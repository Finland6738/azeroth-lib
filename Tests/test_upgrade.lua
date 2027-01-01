-- The modules of today loaded over those of a release, as in the game when two addons embed different versions, while an
-- addon written for the release is using them. The old files are read from the tag (Tests/run_tests.py).
local function path(name) return ("AzerothLib-%s-1.0/AzerothLib-%s-1.0.lua"):format(name, name) end

-- The module of a release, v0.1.0 when it is not said, and a function that loads the one of today over it.
local function old(name, tag)
	tag = tag or "v0.1.0"
	load(tag .. "/" .. path(name))
	local MAJOR = "AzerothLib-" .. name .. "-1.0"
	local module, minor = LibStub(MAJOR)
	return module, function()
		load(path(name))
		local new, newer = LibStub(MAJOR)
		eq(new, module, "the same table")
		eq(newer > minor, true, name .. " has a higher MINOR than in " .. tag)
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

it("every module that changed since a release has a higher MINOR", function()
	local released = { ["v0.1.0"] = { "Bus", "Comm", "Timers", "Safe", "Client", "Report" },
		["v0.5.0"] = { "Bus", "Comm", "Timers", "Safe", "Client", "Report", "Store", "Jobs" },
		["v0.6.0"] = { "Bus", "Comm", "Timers", "Safe", "Client", "Report", "Store", "Jobs" } }
	for tag, names in pairs(released) do
		for _, name in ipairs(names) do
			local before, now = readFile(tag .. "/" .. path(name)):gsub("\r", ""), readFile(path(name)):gsub("\r", "")
			local function minor(source) return tonumber(source:match('local MAJOR, MINOR = "[^"]+", (%d+)')) end
			if before ~= now then eq(minor(now) > minor(before), true, name .. ", " .. tag) end
		end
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

it("Client: over the one of v0.6.0, the keys stay as they were and the names for files are there", function()
	local E, answers = env(), {}
	local first, second, realm = nil, nil, nil
	forever()
	E.UnitName = function() return first, second end
	E.UnitFullName = E.UnitName
	E.GetNormalizedRealmName, E.GetRealmName = function() return realm end, function() return realm end
	local C, renew = old("Client", "v0.6.0")
	eq(C.SavedName, nil)
	local playerKey = C.PlayerKey                        -- an addon may have kept it
	local function askAll(note)
		local n = 0
		for _, entered in ipairs({ false, true }) do
			C.inWorld = entered
			for _, r in ipairs({ "", "Kar'TolPeak", "Forever" }) do
				for _, name in ipairs({ "Anna", "Anna Bell", "Unknown Entity", "" }) do
					for _, other in ipairs({ "", "Bell", "Bell-Hill", "Forever" }) do
						first, second, realm = name, other, r
						C.spelling, C.realm = nil, nil
						n = n + 1
						local said = {}
						for _, ask in ipairs({ C.PlayerKey, C.GuildKey, C.Identity }) do
							local a, b, c, d = ask()
							said[#said + 1] = table.concat({ tostring(a), tostring(b), tostring(c), tostring(d) }, ",")
						end
						local text = table.concat(said, ";")
						answers[n] = answers[n] or text
						eq(text, answers[n], note)
						eq((playerKey()), (C.PlayerKey()))
					end
				end
			end
		end
		eq(n, 96)
	end
	askAll("the released one")
	local told = {}
	C.Listen(function(what, value) if what == "player" then told[#told + 1] = tostring(value) end end)
	renew()
	askAll("the one of today")
	first, second, realm, C.spelling, C.realm = "Anna", "Bell", "", nil, nil
	Client.fire("PLAYER_ENTERING_WORLD", false, true)
	eq(C.SavedName(), "Anna-Bell-Forever")
	eq(told[#told], "Anna Bell-", "a listener is told the key it knows")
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

---------------------------------------------------------------------------------------------------------------------
-- Jobs: MINOR 1, of v0.5.0, is in a released addon (docs/adr/0015)
---------------------------------------------------------------------------------------------------------------------
local JOBS = path("Jobs")

-- One frame of the module: `before` plays its events. Returns the ms it was held.
local function frame(before)
	Client.ms, Client.time = Client.ms + 0.5, Client.time + 1 / 64
	local from, driver = Client.ms, LibStub("AzerothLib-Jobs-1.0").frame
	if before then before() end
	if driver.shown then driver.scripts.OnUpdate(driver, 1 / 64) end
	return Client.ms - from
end

local function oldJobs()
	Client.ms = 5000
	env().debugprofilestop = function() return Client.ms end
	local Jobs, renew = old("Jobs", "v0.5.0")
	eq(select(2, LibStub("AzerothLib-Jobs-1.0")), 1, "the MINOR of v0.5.0")
	Client.ms = Client.ms + 0.5
	return Jobs, renew
end

local function endless(jobs, ms, options)
	local did = 0
	jobs:Run(function(yield) while true do Client.ms = Client.ms + ms did = did + ms yield() end end, nil, options)
	return function()
		local since = did
		did = 0
		return since
	end
end

for _, fight in ipairs({ false, true }) do
	it("Jobs: jobs that wait, have begun, are held or wait some seconds go on under the new copy" .. (fight and ", in a fight" or ""), function()
		local Jobs, renew = oldJobs()
		local on, log = true, {}
		local function say(text) return function() log[#log + 1] = text end end
		local jobs = Jobs:New("Old", { hold = function(key) return on and key == "held" end })
		local begun = jobs:Run(function(yield) for _ = 1, 6 do Client.ms = Client.ms + 3 yield() end log[#log + 1] = "begun" end, "k")
		jobs:Run(function(yield) yield(1) log[#log + 1] = "seconds" end, nil, { combat = true, priority = 5 })
		jobs:Run(say("behind"), "k")
		jobs:Run(say("held"), "held")
		local gone = jobs:Run(say("never"), "gone")
		frame()
		Client.lockdown = fight
		frame()
		renew()
		eq(#Client.frames, 2, "one frame of the library, one of ChatThrottleLib")
		eq(gone:Cancel(), true)
		eq(jobs:Waiting("k"), true)
		local held = 0
		for _ = 1, 70 do held = math.max(held, frame()) end
		eq(held <= 4 + 3, true, held)
		if fight then
			eq(table.concat(log, " "), "seconds")
			Client.lockdown = false
			frame() frame() frame() frame()
		end
		on = false
		for _ = 1, 40 do frame() end
		eq(begun:Waiting(), false)
		eq(table.concat(log, " "), fight and "seconds begun behind held" or "begun behind seconds held")
		eq(jobs:Count(), 0)
		eq(#jobs.errors, 0)
	end)
end

it("Jobs: an object made by the old copy rests in a fight, and takes a limit of its own", function()
	local Jobs, renew = oldJobs()
	local jobs = Jobs:New("Old")
	local did = endless(jobs, 0.25)
	frame()
	renew()
	did()
	frame()
	eq(did(), 4)
	jobs:SetMaxMs(1)
	frame()
	eq(did(), 1)
	Jobs:New("Old", { maxMs = 2 })      -- the same addon
	frame()
	eq(did(), 2)
	Client.lockdown = true
	for i = 1, 200 do jobs:Run(function() end, i) end
	frame() frame()
	local n = 0
	debug.sethook(function() n = n + 1 end, "", 1)
	frame()
	debug.sethook()
	eq(n < 130, true, n)      -- with those of this test
	Client.lockdown = false
	did()
	frame()
	eq(did() > 0, true)
end)

it("Jobs: the new copy loads inside a job and inside a hold of the old one", function()
	local Jobs, renew = oldJobs()
	local jobs, n, loaded = nil, 0, false
	jobs = Jobs:New("Old", { hold = function(key) if key == "h" and not loaded then loaded = true renew() end return key == "h" and n < 30 end })
	jobs:Run(function(yield)
		for i = 1, 30 do
			n = n + 1
			Client.ms = Client.ms + 1
			if i == 6 then jobs:Run(function() n = n + 100 end, "h") end
			yield()
		end
	end)
	local held = 0
	for _ = 1, 60 do held = math.max(held, frame()) end
	eq(loaded, true)
	eq(n, 130)
	eq(held <= 5, true, held)

	local second = newClient()
	setfenv(1, setmetatable({}, { __index = second }))
	second.Client.ms = 5000
	second.debugprofilestop = function() return second.Client.ms end
	second.load("v0.5.0/" .. JOBS)
	second.Client.ms = 5001
	local other, m = second.LibStub("AzerothLib-Jobs-1.0"):New("Old"), 0
	other:Run(function(yield)
		for i = 1, 30 do
			m = m + 1
			second.Client.ms = second.Client.ms + 1
			if i == 2 then second.load(JOBS) other:SetMaxMs(2) end
			yield()
		end
	end)
	eq(m, 4, "the slice that ran ends as it began")
	second.Client.ms, second.Client.time = second.Client.ms + 0.5, second.Client.time + 1
	local driver = second.LibStub("AzerothLib-Jobs-1.0").frame
	driver.scripts.OnUpdate(driver, 1)
	eq(m, 6, "and the next one has the new limit")
end)

it("Jobs: the old copy loaded after the new one does nothing, while jobs wait and work", function()
	Client.ms = 5000
	env().debugprofilestop = function() return Client.ms end
	load(JOBS)
	local Jobs, minor = LibStub("AzerothLib-Jobs-1.0")
	Client.ms = Client.ms + 0.5
	local jobs = Jobs:New("New", { maxMs = 2 })
	local did = endless(jobs, 0.25)
	local before, update = {}, Jobs.frame.scripts.OnUpdate
	for _, t in ipairs({ Jobs, Jobs.prototype, Jobs.handlePrototype }) do
		for key, value in pairs(t) do if type(value) == "function" then before[#before + 1] = { t, key, value } end end
	end
	load("v0.5.0/" .. JOBS)
	eq(select(2, LibStub("AzerothLib-Jobs-1.0")), minor)
	for _, one in ipairs(before) do eq(one[1][one[2]], one[3], one[2]) end
	eq(Jobs.frame.scripts.OnUpdate, update)
	eq(#Client.frames, 2)
	did()
	frame()
	eq(did(), 2)
end)

it("Jobs: a `Run` of the old copy kept in a local loses no job while its addon rests, and stops nobody", function()
	local Jobs, renew = oldJobs()
	local jobs, log = Jobs:New("Old"), {}
	local run = jobs.Run
	renew()
	Client.lockdown = true
	frame()
	for i = 1, 20 do jobs:Run(function() log[#log + 1] = "after" end, i) end
	for _ = 1, 10 do frame() end
	frame(function()
		Jobs:New("Other"):Run(function() Client.ms = Client.ms + 9 end, nil, { combat = true })      -- the frame is full
		run(jobs, function() log[#log + 1] = "fight" end, nil, { combat = true })
	end)
	eq(#log, 0)
	frame()
	eq(table.concat(log, " "), "fight")
	Client.lockdown = false
	frame()
	eq(#log, 21)
	-- begins each frame by the old copy, which knows of no limit of an addon
	local slow = Jobs:New("Slow", { maxMs = 1 })
	local did, all = endless(slow, 0.25), 0
	did()
	for _ = 1, 50 do
		frame(function() run(jobs, function() end) end)
		all = all + did()
	end
	eq(all >= 40 and all <= 60, true, all)
end)

it("Jobs: an object made by the old copy, with jobs that wait and have begun, stops and lets go the groups of its new ones", function()
	local Jobs, renew = oldJobs()
	local jobs, log = Jobs:New("Old"), {}
	local function say(text) return function() log[#log + 1] = text end end
	local begun = jobs:Run(function(yield) yield(0) log[#log + 1] = "begun" yield(0) log[#log + 1] = "ended" end, "k")
	Client.lockdown = true
	frame()
	for _, name in ipairs({ "a", "b" }) do jobs:Run(say(name), name) end
	jobs:Run(say("never"), "gone")
	renew()
	-- nothing of it knows of groups until the first call
	eq(jobs:Count(), 4)
	eq(#jobs:DebugLines(), 5)
	eq(jobs:Cancel("gone"), true)
	for _, name in ipairs({ "c", "d", "e" }) do jobs:Run(say(name), name, { group = name < "e" and "out" or nil }) end
	jobs:SetPaused("out", false)
	jobs:SetPaused("out", true)
	eq(jobs:Count(), 6)
	eq(#jobs.list, 4)
	jobs:SetPaused("out", false)
	Client.lockdown = false
	frame() frame()
	eq(begun:Waiting(), false)
	eq(table.concat(log, " "), "begun a b c d e ended", "the old ones are older")
	jobs:SetPaused("out", true)
	jobs:Run(say("f"), nil, { group = "out" })
	frame()
	eq(Jobs.frame.shown, false)
	eq(#log, 7)
	jobs:SetPaused("out", false)
	frame()
	eq(log[8], "f")
	eq(#jobs.errors, 0)
end)

it("Jobs: a `Run` of the old copy kept in a local loses no job while a group is paused, and the old copy loaded after it changes nothing", function()
	local Jobs, renew = oldJobs()
	local jobs, log = Jobs:New("Old"), {}
	local function say(text) return function() log[#log + 1] = text end end
	local run = jobs.Run
	renew()
	Client.lockdown = true
	frame()
	for _, name in ipairs({ "a", "b", "c" }) do jobs:Run(say(name), nil, { group = "out" }) end
	jobs:SetPaused("out", true)
	eq(Jobs.frame.shown, false)
	run(jobs, say("old"))
	load("v0.5.0/" .. JOBS)
	eq(jobs:Count(), 4)
	eq(Jobs.frame.shown, true)
	Client.lockdown = false
	frame()
	eq(table.concat(log, " "), "old")
	run(jobs, say("again"), "k", { combat = true })
	jobs:SetPaused("out", false)
	frame()
	eq(#log, 5)
	eq(table.concat(log, " ", 3), "a b c")
	eq(jobs:Count(), 0)
	eq(Jobs.frame.shown, false)
end)
