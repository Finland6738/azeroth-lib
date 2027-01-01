-- The Lua side of the tests. Every test runs in a new mock client: a table that is the global environment of the
-- libraries and of the test. The "server" of the client echoes the addon messages it accepts, as GUILD does.
-- Where WoW Forever was seen to do something (docs/checklists/M1.md, 2026-12-27), the mock does the same: a timer with a
-- negative delay raises, and a text of more than 255 bytes is cut and answered as accepted. A test with a cut text fails.
--
-- A test file calls it(name, fn). In fn these are global: the client API below, plus
--   load(file [, minor])    runs a library file; `minor` replaces its MINOR, to play a newer version
--   loadAce()               the real AceComm-3.0 (ChatThrottleLib and LibStub are always loaded)
--   Client.advance(s)       lets s seconds pass: timers, OnUpdate, messages of the server
--   Client.hear(prefix, text, dist, sender)      a message from somebody else
--   Client.fire(event, ...) an event of the game
--   Client.lockdown         what InCombatLockdown answers
--   Client.stubborn         true: the handles of C_Timer.NewTimer raise when they are cancelled
--   Client.sent             what the server accepted: { prefix, text, dist, target }
--   Client.answer           fn(n, prefix, text) -> result code of the n-th call (nil: accepted)
--   Client.errors           what reached the game's error handler (a test that leaves any there fails)
--   Client.perPrefix        true: a prefix takes 10 pieces at once, then 1 a second, else the client answers 3
--                           (AddonMessageThrottle); whispers are free. The limit as Warcraft Wiki says it: the check in
--                           the game saw no refusal, ChatThrottleLib tries again by itself
--   Client.countWhispers    true: with perPrefix, whispers count too, as Warcraft Wiki says of instances
--   loadEncoding([how])     gives the client C_EncodingUtil, which it does not have by itself, and returns it (Tests/encoding.lua)
--   loadIntl([how])         the same for C_Intl (Tests/intl.lua)
--   eq(actual, expected [, note])
local readFile, log, files, filter, encoding, intl = ...
local realXpcall, realUnpack = xpcall, unpack

local function newClient()
	local E = {}
	for name, value in pairs(getfenv(0)) do E[name] = value end
	E._G = E
	local Client = { time = 1000, sent = {}, errors = {}, calls = 0, inbox = {}, frames = {}, timers = {}, registered = {}, lockdown = false }
	E.Client = Client

	E.strsub, E.strlen, E.strmatch, E.strlower, E.format = string.sub, string.len, string.match, string.lower, string.format
	E.tinsert, E.tremove = table.insert, table.remove
	E.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
	E.table = setmetatable({ wipe = E.wipe }, { __index = table })
	E.GetTime = function() return Client.time end
	E.GetFramerate = function() return 60 end
	E.Ambiguate = function(name) return (name:gsub("%-Home$", "")) end
	E.geterrorhandler = function() return function(err) Client.errors[#Client.errors + 1] = tostring(err) end end
	-- as in the client: xpcall passes the arguments on
	E.xpcall = function(fn, handler, ...)
		local n, args = select("#", ...), { ... }
		return realXpcall(function() return fn(realUnpack(args, 1, n)) end, handler)
	end
	E.securecallfunction = function(fn, ...) return select(2, E.xpcall(fn, E.geterrorhandler(), ...)) end
	E.hooksecurefunc = function(t, name, hook)
		if type(t) == "string" then t, name, hook = E, t, name end
		local original = t[name]
		t[name] = function(...)
			local result = { original(...) }
			hook(...)
			return realUnpack(result)
		end
	end
	E.CreateFrame = function()
		local frame = { shown = true, scripts = {}, events = {} }
		function frame:Show() self.shown = true end
		function frame:Hide() self.shown = false end
		function frame:SetScript(name, fn) self.scripts[name] = fn end
		function frame:GetScript(name) return self.scripts[name] end
		function frame:RegisterEvent(event) self.events[event] = true return true end
		function frame:UnregisterAllEvents() self.events = {} end
		Client.frames[#Client.frames + 1] = frame
		return frame
	end
	local function addTimer(seconds, fn, call)
		-- the words of the client; its NewTimer names NewTicker
		if seconds < 0 then error(call .. " requires a non-negative duration", 3) end
		local timer = { at = Client.time + seconds, fn = fn }
		Client.timers[#Client.timers + 1] = timer
		return timer
	end
	E.C_Timer = {
		After = function(seconds, fn) addTimer(seconds, fn, "After(): C_Timer.After") end,
		-- a userdata and not a table, as on WoW Forever (docs/adr/0005)
		NewTimer = function(seconds, fn)
			local timer, handle = addTimer(seconds, fn, "NewTimer(): C_Timer.NewTicker"), newproxy(true)
			getmetatable(handle).__index = { Cancel = function()
				if Client.stubborn then error("this timer cannot be cancelled") end
				timer.off = true
			end }
			return handle
		end,
	}
	E.InCombatLockdown = function() return Client.lockdown end
	E.SendChatMessage, E.BNSendGameData = function() end, function() end
	E.Enum = { SendAddonMessageResult = { Success = 0, InvalidPrefix = 1, InvalidMessage = 2, AddonMessageThrottle = 3,
		InvalidChatType = 4, NotInGroup = 5, TargetRequired = 6, InvalidChannel = 7, ChannelThrottle = 8, GeneralError = 9,
		NotInGuild = 10, AddOnMessageLockdown = 11, TargetOffline = 12 } }
	local allowance = {}      -- prefix -> { left, at }, for Client.perPrefix
	local function refusedByPrefix(prefix, dist)
		if not Client.perPrefix or (dist == "WHISPER" and not Client.countWhispers) then return false end
		local a = allowance[prefix] or { left = 10, at = Client.time }
		allowance[prefix] = a
		a.left, a.at = math.min(10, a.left + (Client.time - a.at)), Client.time
		if a.left < 0.999 then return true end      -- the clock of the mock adds tenths
		a.left = a.left - 1
		return false
	end
	E.C_ChatInfo = {
		-- Client.prefixAnswer(prefix) gives what the client answers in place of 0: only 0, 1 and true register the prefix
		RegisterAddonMessagePrefix = function(prefix)
			local answer = 0
			if Client.prefixAnswer then answer = Client.prefixAnswer(prefix) end
			if answer == 0 or answer == 1 or answer == true then Client.registered[prefix] = true end
			return answer
		end,
		SendAddonMessage = function(prefix, text, dist, target)
			if #text > 255 then Client.cut, text = (Client.cut or 0) + 1, text:sub(1, 255) end
			Client.calls = Client.calls + 1
			local code = Client.answer and Client.answer(Client.calls, prefix, text) or 0
			if code == 0 and refusedByPrefix(prefix, dist) then code = 3 end
			if code == 0 then
				Client.sent[#Client.sent + 1] = { prefix = prefix, text = text, dist = dist, target = target }
				Client.inbox[#Client.inbox + 1] = { prefix, text, dist, "Me-Home" }
			end
			return code
		end,
		SendAddonMessageLogged = function() return 0 end,
	}

	function Client.fire(event, ...)
		for _, frame in ipairs(Client.frames) do
			if frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
		end
	end
	function Client.hear(prefix, text, dist, sender)
		if Client.registered[prefix] then Client.fire("CHAT_MSG_ADDON", prefix, text, dist, sender) end
	end
	function Client.advance(seconds)
		for _ = 1, math.floor(seconds / 0.1 + 0.5) do
			Client.time = Client.time + 0.1
			for i = #Client.timers, 1, -1 do
				local timer = Client.timers[i]
				if timer.at <= Client.time then table.remove(Client.timers, i) if not timer.off then timer.fn() end end
			end
			for _, frame in ipairs(Client.frames) do
				if frame.shown and frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, 0.1) end
			end
			local inbox = Client.inbox
			Client.inbox = {}
			for _, m in ipairs(inbox) do Client.hear(m[1], m[2], m[3], m[4]) end
		end
	end

	function E.load(file, minor)
		local source = readFile(file)
		if minor then
			local n
			source, n = source:gsub('(local MAJOR, MINOR = "[^"]+", )%d+', "%1" .. minor)
			assert(n == 1, "no MINOR in " .. file)
		end
		setfenv(assert(loadstring(source, "@" .. file)), E)()
	end
	function E.loadAce()
		E.load("ace3/CallbackHandler-1.0/CallbackHandler-1.0.lua")
		E.load("ace3/AceComm-3.0/AceComm-3.0.lua")
		return E.LibStub("AceComm-3.0")
	end
	E.loadEncoding = function(how) return encoding(E, how) end
	E.loadIntl = function(how) return intl(E, how) end
	E.readFile = readFile
	E.newClient = newClient      -- another client, for a test with two
	function E.eq(actual, expected, note)
		if actual ~= expected then
			local a, e = tostring(actual), tostring(expected)
			error((note and note .. ": " or "") .. "expected " .. e:sub(1, 120) .. ", got " .. a:sub(1, 120), 2)
		end
	end
	E.load("ace3/LibStub/LibStub.lua")
	E.load("ace3/AceComm-3.0/ChatThrottleLib.lua")
	return E
end

-- The tests are collected here and run one at a time by Tests/run_tests.py, which shares them among processes: so the list has the
-- same order in each of them, and a test must not need one that ran before it.
local names, run = {}, {}
for _, file in ipairs(files) do
	local env = setmetatable({}, { __index = _G })
	env.it = function(name, fn)
		name = file .. " > " .. name
		if not name:lower():find(filter:lower(), 1, true) then return end
		names[#names + 1] = name
		run[#run + 1] = function()
			local E = newClient()
			setmetatable(env, { __index = E })   -- the test and the helpers of its file see this client
			local ok, err = realXpcall(fn, function(e) return debug.traceback(tostring(e), 2) end)
			if ok and E.Client.errors[1] then ok, err = false, "an error reached the game: " .. E.Client.errors[1] end
			if ok and E.Client.cut then ok, err = false, "a piece of more than 255 bytes was given to the client" end
			if not ok then log("FAIL " .. name .. "\n  " .. tostring(err)) end
			return ok
		end
	end
	setfenv(assert(loadstring(readFile("Tests/" .. file), "@Tests/" .. file)), env)()
end
return names, function(i) return run[i]() end
