-- The modules of today loaded over those of v0.1.0, as in the game when two addons embed different versions, while an
-- addon written for v0.1.0 is using them. The old files are read from the tag (Tests/run_tests.py).
local function path(name) return ("AzerothLib-%s-1.0/AzerothLib-%s-1.0.lua"):format(name, name) end

-- The module of v0.1.0, and a function that loads the one of today over it.
local function old(name)
	load("v0.1.0/" .. path(name))
	local MAJOR = "AzerothLib-" .. name .. "-1.0"
	local module, minor = LibStub(MAJOR)
	return module, function()
		load(path(name))
		local new, newer = LibStub(MAJOR)
		eq(new, module, "the same table")
		eq(newer > minor, true, name .. " has a higher MINOR than in v0.1.0")
	end
end

local function env() return getfenv(LibStub.GetLibrary) end

-- a client without realms, whose combat lockdown is late
local function forever()
	local E = env()
	E.UnitName = function() return "Anna", "Bell" end
	E.UnitFullName = E.UnitName
	E.GetNormalizedRealmName, E.GetRealmName = function() return "" end, function() return "" end
	E.IsInGuild = function() return true end
	E.GetGuildInfo = function() return "The Lamps", "Member", 3 end
	E.IsLoggedIn = function() return false end
	E.C_ChatInfo.InChatMessagingLockdown = function() return false end
	E.Enum.AddOnRestrictionType = { Combat = 0, Map = 4 }
	E.C_RestrictedActions = { GetAddOnRestrictionState = function() return 0 end }
end

local function pending()
	local n = 0
	for _, timer in ipairs(Client.timers) do if not timer.off then n = n + 1 end end
	return n
end

it("every module that changed since v0.1.0 has a higher MINOR", function()
	for _, name in ipairs({ "Bus", "Comm", "Timers", "Safe", "Client", "Report" }) do
		local before, now = readFile("v0.1.0/" .. path(name)), readFile(path(name))
		local function minor(source) return tonumber(source:match('local MAJOR, MINOR = "[^"]+", (%d+)')) end
		if before ~= now then eq(minor(now) > minor(before), true, name) end
	end
end)

it("Bus: buses, listeners and a delivery in progress go on", function()
	local Bus, renew = old("Bus")
	local seen = {}
	local bus = Bus:New("Old", { events = { E = true }, quietErrors = true })
	local emit = bus.Emit
	bus:On("TYPO", function() end)
	bus:On("E", function(a) seen[#seen + 1] = "first " .. a if a == 1 then renew() end end)
	bus:On("E", function(a) seen[#seen + 1] = "second " .. a end)
	eq(bus:Emit("E", 1), 2)
	eq(bus:Emit("E", 2), 2)
	eq(emit(bus, "E", 3), 2, "a method kept in a local")
	eq(table.concat(seen, ", "), "first 1, second 1, first 2, second 2, first 3, second 3")
	bus:Emit("TYPO")
	eq(#bus.errors, 2)
	eq(bus.errors[1].kind, nil, "kept by the old one")
	eq(bus.errors[2].kind, "unknown")
	eq(bus.errors[2].message, "Emit of an unknown event: TYPO", "the text is the one of v0.1.0")
end)

it("Timers: what waits goes on, a repetition that raises never stops by itself, a new object may ask it", function()
	local Timers, renew = old("Timers")
	local told, runs, once, combat = 0, 0, 0, 0
	local timers = Timers:New("Old", { quietErrors = true, onError = function() told = told + 1 end })
	local every = timers:Every(0.95, function() runs = runs + 1 error("boom", 0) end, "beat")
	timers:After(2.95, function() once = once + 1 end)
	Client.lockdown = true
	Client.fire("PLAYER_REGEN_DISABLED")
	timers:AfterCombat(function() combat = combat + 1 end)
	Client.advance(1)
	eq(runs, 1)
	renew()
	Client.advance(12)
	eq(runs >= 12, true, runs)
	eq(told, runs)
	eq(once, 1)
	eq(combat, 0)
	Client.lockdown = false
	Client.fire("PLAYER_REGEN_ENABLED")
	eq(combat, 1)
	eq(every:Cancel(), true)
	local n = 0
	Timers:New("New", { quietErrors = true, maxFailures = 2 }):Every(0.95, function() n = n + 1 error("x", 0) end)
	Client.advance(6)
	eq(n, 2)
	eq(pending(), 0)
end)

it("Safe: functions kept in a local answer as before, refusals included", function()
	local Safe, renew = old("Safe")
	local call, copy = Safe.Call, Safe.Copy
	eq(call("UnitNobody"), "missing")
	renew()
	eq(#Client.frames, 2, "one frame of the library, one of ChatThrottleLib")
	env().Refused = function() Client.fire("ADDON_ACTION_BLOCKED", "Old", "Refused()") end
	for _, fn in ipairs({ call, Safe.Call }) do eq(fn("Refused"), "blocked") end
	local deep = { { { { { { { { { 1 } } } } } } } } }
	eq(select("#", copy(deep)), 2)
	eq(select(2, copy(deep)), false)
	eq(select(3, Safe.Copy(deep)), "limit")
	eq(select(2, Safe.Copy({ 1 })), true)
end)

it("Client: listeners, the login and a fight go on; functions kept in a local are not left with an old word", function()
	forever()
	local C, renew = old("Client")
	local restricted, key, listen, unlisten = C.Restricted, C.PlayerKey, C.Listen, C.Unlisten
	local log = {}
	local function fn(what, value, why) log[#log + 1] = what .. "=" .. tostring(value) .. (why and " " .. why or "") end
	local function said()
		table.sort(log)
		local text = table.concat(log, "; ")
		for i = #log, 1, -1 do log[i] = nil end
		return text
	end
	eq(C.PlayerKey(), nil)
	C.Listen(fn)
	Client.fire("PLAYER_ENTERING_WORLD", true, false)
	eq(said(), "guild=/The Lamps; player=Anna Bell-")
	Client.fire("PLAYER_REGEN_DISABLED")                 -- the lockdown is still off
	Client.fire("ADDON_RESTRICTION_STATE_CHANGED", 4, 1)
	eq(said(), "addon.Map=true; combat=true")

	renew()
	eq(#Client.frames, 2, "one frame of the library, one of ChatThrottleLib")
	eq(C.PlayerKey(), "Anna Bell-", "the login is not forgotten")
	eq(key(), "Anna Bell-")
	eq(C.Restricted("combat"), true, "nor the fight")
	eq(C.Restricted("addon.Map"), true)
	Client.lockdown = true
	Client.advance(1.3)                                  -- the timers of the old one
	eq(said(), "addon.Map=false")
	eq(C.Restricted("combat"), true)
	Client.lockdown = false
	Client.fire("PLAYER_REGEN_ENABLED")
	eq(said(), "combat=false")

	eq(unlisten(fn), true)
	Client.advance(3)
	eq(pending(), 0)
	-- with no listener nothing settles what an event said: the old function must not find it there
	Client.fire("PLAYER_REGEN_DISABLED")
	Client.advance(3)
	eq(restricted("combat"), false)
	eq(C.Restricted("combat"), false)
	eq(restricted("addon.Map"), false)
	eq(listen(fn), true, "an old Listen works too")
	Client.fire("PLAYER_REGEN_DISABLED")
	eq(said(), "combat=true")
	Client.advance(1.3)
	eq(said(), "combat=false")
end)

it("Client: over the one of v0.1.0, a loading screen never tells its listeners that the guild is none", function()
	forever()
	local C, renew = old("Client")
	Client.fire("PLAYER_ENTERING_WORLD", true, false)
	local told = {}
	C.Listen(function(what, value, why) if what == "guild" then told[#told + 1] = value or why end end)
	renew()
	local E = env()
	Client.fire("PLAYER_LEAVING_WORLD")
	E.IsInGuild = function() return false end
	Client.fire("ADDON_RESTRICTION_STATE_CHANGED", 4, 1)
	eq(select(2, C.GuildKey()), "wait")
	Client.advance(5)
	E.IsInGuild = function() return true end
	Client.fire("PLAYER_GUILD_UPDATE", "player")
	Client.fire("PLAYER_ENTERING_WORLD", false, false)
	Client.advance(5)
	eq(table.concat(told, ", "), "")
	-- and a guild that is really left is still told
	E.IsInGuild = function() return false end
	Client.fire("PLAYER_GUILD_UPDATE", "player")
	Client.advance(3)
	eq(table.concat(told, ", "), "none")
end)

it("Client: loaded over the one of v0.1.0 in the middle of a loading screen, its listeners are not told none", function()
	forever()
	local C, renew = old("Client")
	Client.fire("PLAYER_ENTERING_WORLD", true, false)
	local told = {}
	C.Listen(function(what, value, why) if what == "guild" then told[#told + 1] = value or why end end)
	local E = env()
	local real = E.IsInGuild
	E.IsInGuild = function() return false end
	renew()
	Client.fire("ADDON_RESTRICTION_STATE_CHANGED", 4, 1)
	E.IsInGuild = real
	Client.fire("PLAYER_GUILD_UPDATE", "player")
	Client.advance(5)
	eq(table.concat(told, ", "), "")
end)

it("Client: loaded over one that nobody listens to, in a fight, it does not keep the fight for ever", function()
	forever()
	local C, renew = old("Client")
	local restricted = C.Restricted
	Client.fire("PLAYER_ENTERING_WORLD", true, false)
	Client.fire("PLAYER_REGEN_DISABLED")
	eq(C.Restricted("combat"), true)
	renew()
	eq(C.Restricted("combat"), true)
	eq(restricted("combat"), false, "the old one asks the client")
	Client.advance(3)
	eq(C.Restricted("combat"), false)
	eq(pending(), 0)
end)

it("Client: loaded over one that is in the world already, it has the spelling of the realm for a loading screen", function()
	forever()
	env().GetRealmName = function() return "St. Mary" end
	local normalized = "StMary"
	env().GetNormalizedRealmName = function() return normalized end
	local C, renew = old("Client")
	Client.fire("PLAYER_ENTERING_WORLD", true, false)
	renew()
	normalized = nil
	eq((C.PlayerKey()), "Anna-StMary")
end)

it("Report: errors, log and sections stay, and the old object has the new functions", function()
	local Report, renew = old("Report")
	local names = { "Anna", "Storm Hill" }
	local report = Report:New("Old", { names = function() return names end })
	local clean = report.Clean
	report:Error("boom Anna", "stack Anna")
	report:Log("Zoe-StormHill came")
	report:Add("S", function() return "WoW Forever" end)
	renew()
	eq(report:Error("boom Anna"), 2)
	eq(report:Errors()[1].message, "boom <name 1>")
	eq(report:Errors()[1].stack, "stack <name 1>")
	local text = report:Text()
	for _, shown in ipairs({ "x2 ", "boom <name 1>", "WoW Forever", "<name 2>-<name 3> came" }) do
		eq(text:find(shown, 1, true) ~= nil, true, shown .. " in " .. text)
	end
	eq(clean(report, "Anna"), "<name 1>", "a method kept in a local")
	names = nil
	eq(report:Errors()[1].message, "<withheld>")
	eq(report:Text():find("the function gave no list", 1, true) ~= nil, true)
end)

---------------------------------------------------------------------------------------------------------------------
-- Comm: v0.1.0 gave whole messages to ChatThrottleLib (docs/adr/0012)
---------------------------------------------------------------------------------------------------------------------
-- 40 KB of v0.1.0 are leaving, on a client that limits the prefix, when the module of today loads over it.
local function commInUse(first, second)
	local Comm, renew = old("Comm")
	local got, log = {}, {}
	local function long(letter, n) return letter:rep(n) end
	local function done(name) return function(result) log[#log + 1] = name .. ":" .. tostring(result) end end
	eq(Comm:Register("AzTest", function(text) got[#got + 1] = text:sub(1, 1) .. #text end), true)
	Client.advance(10)
	Client.perPrefix = true
	Comm:Send("AzTest", long("a", 40000), "GUILD", nil, first, done("a"))
	Comm:Send("AzTest", long("b", 3000), "PARTY", nil, second, done("b"))      -- all of it is in ChatThrottleLib too
	Comm:Send("AzTest", "short", "RAID", nil, second, done("s"))
	Comm:Send("AzTest", long("c", 3000), "GUILD", nil, second, done("c"))      -- waits in the lane
	return Comm, renew, got, log, done, long
end

local PAIRS = { { "BULK", "ALERT" }, { "ALERT", "BULK" }, { "NORMAL", "ALERT" }, { "ALERT", "NORMAL" }, { "BULK", "NORMAL" }, { "NORMAL", "BULK" } }

for _, pair in ipairs(PAIRS) do
	it("Comm: what was leaving, what waited and what comes after all arrive, " .. pair[1] .. " and " .. pair[2], function()
		local Comm, renew, got, log, done, long = commInUse(pair[1], pair[2])
		local send = Comm.Send                                                   -- kept in a local by an addon
		Client.advance(5)
		renew()
		Comm:Send("AzTest", long("d", 3000), "RAID", nil, "BULK", done("d"))
		send(Comm, "AzTest", long("e", 3000), "OFFICER", nil, "NORMAL", done("e"))
		send(Comm, "AzTest", "tiny", "GUILD", nil, "ALERT", done("t"))
		Client.advance(400)
		table.sort(log)
		eq(table.concat(log, " "), "a:0 b:0 c:0 d:0 e:0 s:0 t:0")
		table.sort(got)
		eq(table.concat(got, " "), "a40000 b3000 c3000 d3000 e3000 s5 t4")
		eq(Comm:Stats("AzTest").crossed, 0)
		eq(next(Comm.lanes), nil)
		eq(next(Comm.feeds), nil)
		eq(next(Comm.unanswered), nil)
		eq(pending(), 0)
	end)
end

it("Comm: messages that wait can still be cancelled and replaced after the change of copy", function()
	local Comm, renew, _, log, done, long = commInUse("BULK", "NORMAL")
	local handle = Comm:Send("AzTest", long("x", 3000), "GUILD", nil, "NORMAL", done("x"))
	Comm:Send("AzTest", long("y", 3000), "GUILD", nil, "NORMAL", done("y"), "k")
	renew()
	eq(Comm:Cancel(handle), true)
	Comm:Send("AzTest", long("z", 3000), "GUILD", nil, "NORMAL", done("z"), "k")
	eq(table.concat(log, " "), "x:cancelled y:replaced")
	Client.advance(400)
	table.sort(log)
	eq(table.concat(log, " "), "a:0 b:0 c:0 s:0 x:cancelled y:replaced z:0")
end)

for _, lost in ipairs({ false, true }) do
	it("Comm: the newer copy loads inside a `done` of messages that stalled, and the prefix goes on" .. (lost and ", never answered" or ""), function()
		local Comm, renew = old("Comm")
		Comm:Register("AzTest", function() end)
		local log, shut = {}, true
		Client.advance(10)
		Client.answer = function() return shut and 3 or 0 end
		local real = ChatThrottleLib.SendAddonMessage
		if lost then ChatThrottleLib.SendAddonMessage = function() end end
		for i = 1, 3 do
			Comm:Send("AzTest", "n" .. i, "GUILD", nil, "NORMAL", function(result)
				log[#log + 1] = result
				if #log == 1 then renew() end
			end)
		end
		Client.advance(140)
		ChatThrottleLib.SendAddonMessage = real
		eq(table.concat(log, " "), "stalled stalled stalled")
		local answer
		Comm:Send("AzTest", "later", "GUILD", nil, "ALERT", function(result) answer = result end)
		Client.advance(20)
		shut = false
		Client.advance(20)
		eq(answer, 0)
		eq(next(Comm.feeds), nil)
		eq(pending(), 0)
	end)
end

for _, size in ipairs({ 5, 600 }) do
	it("Comm: a `Send` of v0.1.0 kept in a local, used again at each refusal, lets the frame end, " .. size .. " bytes", function()
		local Comm, renew = old("Comm")
		Comm:Register("AzTest", function() end)
		local send, n = Comm.Send, 0
		renew()
		Client.answer = function() return 5 end
		local function again()
			n = n + 1
			if n < 100000 then send(Comm, "AzTest", ("x"):rep(size), "GUILD", nil, "NORMAL", again) end
		end
		again()
		eq(n < 200, true, n)
		Client.advance(1)
		eq(n < 5000, true, n)
	end)
end

it("Comm: `onError` given to the copy of v0.1.0 is ignored, and given to that of today it works, whichever came first", function()
	local Comm, renew = old("Comm")
	local heard = {}
	local opts = { onError = function(err, prefix) heard[#heard + 1] = prefix .. " " .. err end }
	local function boom() error("boom", 0) end
	Comm:Register("AzOld", boom, opts)
	Comm:Send("AzOld", ("x"):rep(2000), "GUILD", nil, "NORMAL", boom)      -- sent by the old copy, ended by the new one
	Client.hear("AzOld", "x", "GUILD", "Ann")
	renew()
	Comm:Register("AzNew", boom, opts)
	Client.hear("AzOld", "x", "GUILD", "Ann")
	Client.hear("AzNew", "x", "GUILD", "Ann")
	load("v0.1.0/" .. path("Comm"))      -- an older file after it changes nothing
	Client.hear("AzNew", "x", "GUILD", "Ann")
	Comm:Unregister("AzOld")
	Comm:Send("AzNew", "x", "GUILD", nil, "NORMAL", boom)
	Client.advance(20)
	eq(table.concat(heard, ", "), "AzNew boom, AzNew boom, AzNew boom, AzNew boom")      -- the last two: what was sent, and its echo
	eq(table.concat(Client.errors, " "), "boom boom boom boom boom boom boom", "the game hears each of them, those of the old copy too")
	Client.errors = {}
end)
