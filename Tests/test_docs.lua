-- The Lua examples of the documentation: all compile, and the addon of "Getting started" runs.
local PAGES = { "README.md", "docs/wiki/Getting-Started.md", "docs/wiki/Bus.md", "docs/wiki/Comm.md", "docs/wiki/Timers.md",
	"docs/wiki/Safe.md", "docs/wiki/Client.md", "docs/wiki/Report.md", "docs/wiki/Store.md", "docs/wiki/Jobs.md",
	"docs/wiki/Send-Queue.md", "docs/wiki/Texts-From-Others.md" }

local function examples(page)
	local out = {}
	for code in readFile(page):gmatch("```lua\n(.-)```") do out[#out + 1] = code end
	return out
end

local function run(code, name)
	setfenv(assert(loadstring(code, "@" .. name)), getfenv(LibStub.GetLibrary))("MyAddon", {})
end

-- What AceDB asks of the client while it loads
local function loadAceDB()
	local E = getfenv(LibStub.GetLibrary)
	E.UnitName, E.GetRealmName = E.UnitName or function() return "Ann" end, E.GetRealmName or function() return "Hill" end
	E.UnitClass, E.UnitRace = function() return "Mage", "MAGE" end, function() return "Human", "Human" end
	E.UnitFactionGroup, E.GetLocale, E.GetCurrentRegion = function() return "Alliance" end, function() return "enUS" end, function() return 1 end
	load("ace3/CallbackHandler-1.0/CallbackHandler-1.0.lua")
	load("ace3/AceDB-3.0/AceDB-3.0.lua")
end

it("every example runs", function()
	for _, page in ipairs(PAGES) do
		local list = examples(page)
		eq(#list > 0, true, page .. " has examples")
		for i, code in ipairs(list) do
			-- each on its own, as a reader would try it
			LibStub.libs, LibStub.minors = {}, {}
			load("AzerothLib-Bus-1.0/AzerothLib-Bus-1.0.lua")
			load("AzerothLib-Comm-1.0/AzerothLib-Comm-1.0.lua")
			load("AzerothLib-Timers-1.0/AzerothLib-Timers-1.0.lua")
			load("AzerothLib-Safe-1.0/AzerothLib-Safe-1.0.lua")
			load("AzerothLib-Client-1.0/AzerothLib-Client-1.0.lua")
			load("AzerothLib-Report-1.0/AzerothLib-Report-1.0.lua")
			load("AzerothLib-Store-1.0/AzerothLib-Store-1.0.lua")
			load("AzerothLib-Jobs-1.0/AzerothLib-Jobs-1.0.lua")
			loadAceDB()
			loadEncoding()
			local E = getfenv(LibStub.GetLibrary)
			E.print, E.SlashCmdList, E.MyAddonDB = function() end, {}, nil
			E.IsInInstance = function() return false, "none" end
			E.GetServerTime = function() return math.floor(E.GetTime()) end
			run(code, page .. " example " .. i)
		end
	end
	Client.advance(60)
end)

it("the addon of Getting started shows the version of everybody in the guild", function()
	load("AzerothLib-Bus-1.0/AzerothLib-Bus-1.0.lua")
	load("AzerothLib-Comm-1.0/AzerothLib-Comm-1.0.lua")
	local E, shown = getfenv(LibStub.GetLibrary), {}
	E.print, E.SlashCmdList = function(...) shown[#shown + 1] = table.concat({ ... }, " ") end, {}
	run(examples("docs/wiki/Getting-Started.md")[1], "Getting-Started")
	E.SlashCmdList.MYADDON()
	Client.hear("MyAddon", "version:2.0", "GUILD", "Ann")
	Client.hear("MyAddon", "version:|cffff0000", "GUILD", "Eve")
	Client.advance(1)
	eq(table.concat(shown, "; "), "Ann has version 2.0; Me has version 1.2.0")
end)

it("the names of the Report manual hide a realm however it is written", function()
	for _, name in ipairs({ "Bus", "Timers", "Safe", "Client", "Report" }) do
		load(("AzerothLib-%s-1.0/AzerothLib-%s-1.0.lua"):format(name, name))
	end
	local E = getfenv(LibStub.GetLibrary)
	E.UnitName = function() return "Zorvah" end
	E.UnitFullName = function() return "Zorvah", "Velq'TharanixHollowmere" end
	E.GetNormalizedRealmName = function() return "Velq'TharanixHollowmere" end
	E.GetRealmName = function() return "Velq'Tharanix Hollowmere" end
	E.IsInGuild = function() return false end
	for _, page in ipairs({ "docs/wiki/Getting-Started.md", "docs/wiki/Report.md" }) do
		local code
		for _, example in ipairs(examples(page)) do
			if example:find("function names()", 1, true) or (not code and example:find("names = Client.Names", 1, true)) then code = example end
		end
		eq(code ~= nil, true, page .. " gives a names function")
		local chunk = setfenv(assert(loadstring(code .. "\nreturn report", "@" .. page)), E)
		local clean = chunk("MyAddon", {}):Clean("Zorvah of Velq'Tharanix Hollowmere, or Velq'TharanixHollowmere")
		eq(clean:find("Hollowmere", 1, true), nil, page .. ": " .. clean)
		eq(clean:find("Zorvah", 1, true), nil, page .. ": " .. clean)
	end
end)

---------------------------------------------------------------------------------------------------------------------
-- The manual of Store: every example does what the page says
---------------------------------------------------------------------------------------------------------------------
-- Runs the n-th example with `saved` in the file, after `more`, a line of the reader. Returns what it printed, and its client.
local function storeExample(n, saved, more)
	local E, shown = getfenv(LibStub.GetLibrary), {}
	LibStub.libs, LibStub.minors = {}, {}
	load("AzerothLib-Store-1.0/AzerothLib-Store-1.0.lua")
	E.print = function(...)
		local out = {}
		for i = 1, select("#", ...) do out[i] = tostring((select(i, ...))) end
		shown[#shown + 1] = table.concat(out, " ")
	end
	E.MyAddonDB = saved
	if n == 5 then loadAceDB() end
	run(examples("docs/wiki/Store.md")[n] .. "\n" .. (more or ""), "Store example " .. n)
	return shown, E
end

it("Store: the first example opens at its own ADDON_LOADED and tells the player once, with the words of each reason", function()
	eq(#examples("docs/wiki/Store.md"), 5)
	local words = {}
	for why, saved in pairs({ newer = { schema = 9, volume = 1 }, damaged = { schema = "x", volume = 1 },
		failed = { schema = 1, volume = {} }, none = { schema = 1, volume = 0.7 } }) do
		Client.frames = {}
		local shown, E = storeExample(1)
		Client.fire("ADDON_LOADED", "Another")
		eq(E.MyAddonDB, nil, "too early")
		E.MyAddonDB = saved                       -- as the client does, before the addon's own event
		Client.fire("ADDON_LOADED", "MyAddon")
		eq(#shown, 0, "not at ADDON_LOADED")
		Client.fire("PLAYER_ENTERING_WORLD", true, false)
		Client.fire("PLAYER_ENTERING_WORLD", false, false)
		eq(#shown, why == "none" and 0 or 1, why)
		if why == "none" then
			eq(E.MyAddonDB.schema, 2)
			eq(E.MyAddonDB.volume, 7)
			eq(E.MyAddonDB.window.shown, true)
		else
			words[shown[1]] = true
			eq(E.MyAddonDB.window, nil, "the file stays")
			eq(shown[1]:find("changes are not saved", 1, true) ~= nil, true)
			eq(shown[1]:find("Update", 1, true) ~= nil, why == "newer")
		end
	end
	local n = 0
	for _ in pairs(words) do n = n + 1 end
	eq(n, 3, "each reason has its own words")
	eq(#Client.errors, 1, "the step that failed")
	Client.errors = {}
end)

it("Store: the other examples of the manual", function()
	local shown, E = storeExample(2)
	eq(shown[1], "true 2 loud")

	shown, E = storeExample(3, { schema = 2, volume = 9, note = "mine" })
	eq(#shown, 0)
	eq(E.MyAddonDB.volume, 5)
	eq(E.MyAddonDB.note, "mine")
	eq(E.MyAddonDB.schema, 2)
	shown, E = storeExample(3, { schema = 3, volume = 9 })
	eq(shown[1], "MyAddon: this reset is not saved either.")
	eq(E.MyAddonDB.volume, 9)
	-- a reset that empties everything: Fill writes the number again, as the page says
	shown, E = storeExample(3, { schema = 2 }, "for key in pairs(store.data) do store.data[key] = nil end store:Fill(DEFAULTS)")
	eq(E.MyAddonDB.schema, 2)

	shown, E = storeExample(4, { schema = 1, people = { schema = 2, count = 4 } })
	eq(#shown, 0)
	eq(E.MyAddonDB.people.schema, 3)
	eq(E.MyAddonDB.people.count, nil)
	eq(E.MyAddonDB.volume, 5)
	shown, E = storeExample(4, { schema = 1, people = { schema = 8, count = 4 } })
	eq(shown[1], "MyAddon: the list of people is not saved: newer")
	eq(E.MyAddonDB.people.count, 4)
	eq(E.MyAddonDB.volume, 5, "the rest is saved")

	shown, E = storeExample(5, { global = { schema = 1 }, profiles = { Default = { old = 1, volume = 5, size = 2 } } }, "resetEverything()")
	eq(E.MyAddonDB.global.schema, 2)
	shown, E = storeExample(5, { global = { schema = 1 }, profiles = { Default = { old = 1, size = 2 } } })
	eq(E.MyAddonDB.profiles.Default.old, nil)
	eq(E.MyAddonDB.profiles.Default.size, 2)
	shown, E = storeExample(5, { global = { schema = 7 }, profiles = { Default = { volume = 5 } } }, "print(db.profile.volume)")
	eq(shown[1], "5")
	Client.fire("PLAYER_LOGOUT")
	eq(E.MyAddonDB.profiles.Default.volume, 5, "AceDB alone would have taken it out")
end)

it("Client: the example that moves saved names", function()
	local E = getfenv(LibStub.GetLibrary)
	local code
	for _, example in ipairs(examples("docs/wiki/Client.md")) do if example:find("moveNames", 1, true) then code = example end end
	E.UnitName = function() return "Anna", "Bell" end
	E.UnitFullName, E.GetRealmName, E.GetNormalizedRealmName = E.UnitName, function() return "" end, function() return "" end
	local function start()
		LibStub.libs, LibStub.minors, Client.frames = {}, {}, {}
		for _, name in ipairs({ "Client", "Store" }) do load(("AzerothLib-%s-1.0/AzerothLib-%s-1.0.lua"):format(name, name)) end
		run(code, "Client example")
	end
	local function kills()
		local out = {}
		for name, count in pairs(E.MyAddonDB.kills) do out[#out + 1] = name .. "=" .. count end
		table.sort(out)
		return table.concat(out, "; ")
	end
	E.MyAddonDB = { schema = 1, kills = { ["Anna Bell-"] = 1, ["Anna Bell"] = 2, ["Zoe-Stone"] = 4, ["Zoe-Stone-Forever"] = 8, Zoe = 16,
		["Zoe Stone-Hill"] = 32, ["Zoe-Forever"] = 64 } }
	local before = kills()
	start()
	eq(kills(), before, "too early: nothing moves")
	-- the game is closed before the names are known: the next start goes on
	start()
	Client.fire("PLAYER_ENTERING_WORLD", true, false)
	local after = "Anna-Bell-Forever=3; Zoe Stone-Hill=32; Zoe-Forever=64; Zoe-Stone-Forever=12; Zoe=16"
	eq(kills(), after)
	eq(E.MyAddonDB.oldNames, nil)
	eq(#E.MyAddonDB.setAside, 1)
	eq(E.MyAddonDB.setAside[1].value["Anna Bell-"], 1, "the copy is the old data")
	eq(E.MyAddonDB.setAside[1].value["Anna-Bell-Forever"], nil)
	E.MyAddonDB.oldNames = true      -- a second time does no harm
	start()
	Client.fire("PLAYER_ENTERING_WORLD", true, false)
	eq(kills(), after)
	E.MyAddonDB = nil                -- a new player
	start()
	Client.fire("PLAYER_ENTERING_WORLD", true, false)
	eq(kills(), "")
	eq(#Client.errors, 0)
end)

---------------------------------------------------------------------------------------------------------------------
-- The manual of Jobs: every example does what the page says
---------------------------------------------------------------------------------------------------------------------
it("Jobs: the examples of the manual", function()
	local E, ms = getfenv(LibStub.GetLibrary), 0
	-- each look at the clock takes a millisecond: every job needs several frames
	E.debugprofilestop = function() ms = ms + 1 return ms end
	local function example(n, inside, more, stays)
		local shown = {}
		LibStub.libs, LibStub.minors, Client.frames = {}, {}, {}
		for _, name in ipairs({ "Bus", "Timers", "Jobs" }) do load(("AzerothLib-%s-1.0/AzerothLib-%s-1.0.lua"):format(name, name)) end
		E.print = function(...)
			local out = {}
			for i = 1, select("#", ...) do out[i] = tostring((select(i, ...))) end
			shown[#shown + 1] = table.concat(out, " ")
		end
		E.IsInInstance = function() return inside end
		run(examples("docs/wiki/Jobs.md")[n] .. (more or ""), "Jobs example " .. n)
		Client.advance(30)
		eq(LibStub("AzerothLib-Jobs-1.0").frame.shown, stays == nil and inside or stays or false, "example " .. n .. " has ended")
		return table.concat(shown, "; ")
	end
	E.SlashCmdList = {}
	eq(#examples("docs/wiki/Jobs.md"), 9)
	eq(example(1, false, "\nC_Timer.After(5, function() print(list[1], list[2]) end)"), "Ann (60) Bea (12)")
	eq(example(2, false, "\nfor _, text in ipairs({ '1.5', 'x', '0' }) do SlashCmdList.MYADDONMS(text) print((jobs:DebugLines()[1]:match('at most.*'))) end"),
		"at most 1.5 ms a frame; at most 1.5 ms a frame; at most 1.5 ms a frame")
	eq(example(3), "The Harbour is ready", "the first area was cancelled")
	eq(example(4, false, "\nC_Timer.After(5, function() print(people.Ann ~= nil, people.Bea) end)"), "true nil")
	eq(example(5), "1 1; 2 left out; 3 3")
	eq(example(6), "500500; 500500")
	eq(example(7), "not in an instance; everywhere")
	eq(example(7, true), "everywhere", "in an instance the other one waits")
	eq(example(8), "not in an instance; everywhere")
	eq(example(8, true, "\nC_Timer.After(5, function() print(jobs:Count(), LibStub('AzerothLib-Jobs-1.0').frame.shown) IsInInstance = function() return false end "
		.. "Client.fire('PLAYER_ENTERING_WORLD') end)", false), "everywhere; 1 false; not in an instance", "it goes on at the event")
	eq(example(9), "40 members", "one job for a burst")
end)

---------------------------------------------------------------------------------------------------------------------
-- The queue of the manual: it does what the page says
---------------------------------------------------------------------------------------------------------------------
-- The queue in a client of its own, with `saved` in the file of the character. Q.send(name, seconds, more) writes in Q.log.
local function sendQueue(saved, guild)
	local E = newClient()
	for _, name in ipairs({ "Comm", "Client", "Timers" }) do E.load(("AzerothLib-%s-1.0/AzerothLib-%s-1.0.lua"):format(name, name)) end
	local Q = { E = E, Client = E.Client, log = {}, guild = guild or "The Lamps", closed = false }
	E.UnitName = function() return "Ann", "Bell" end
	E.UnitFullName, E.GetRealmName, E.GetNormalizedRealmName = E.UnitName, function() return "" end, function() return "" end
	E.IsInGuild = function() return Q.guild ~= "none" end
	E.GetGuildInfo = function() if Q.guild ~= "none" and Q.guild ~= "wait" then return Q.guild end end
	E.GetServerTime = function() return math.floor(E.GetTime()) end
	E.C_ChatInfo.InChatMessagingLockdown = function() return Q.closed end
	E.print, E.MyAddonCharDB = function() end, saved
	local code = examples("docs/wiki/Send-Queue.md")[1]:gsub("\nsend%(.*$", "\nreturn send, waiting, timers\n")
	local send, waiting, timers = setfenv(assert(loadstring(code, "@Send-Queue")), E)("MyAddon", {})
	Q.waiting, Q.timers = waiting, timers
	function Q.send(name, seconds, more)
		more = more or {}
		send(more.text or name, more.dist or "GUILD", more.target, more.prio, seconds, more.key, function(result)
			Q.log[#Q.log + 1] = name .. ":" .. result
			if more.done then more.done(result) end
		end)
	end
	function Q.sent()
		local out = {}
		for i, m in ipairs(E.Client.sent) do out[i] = m.text end
		return table.concat(out, " ")
	end
	function Q.logged() return table.concat(Q.log, " ") end
	E.Client.advance(10)
	E.Client.fire("PLAYER_LOGIN")
	E.Client.fire("PLAYER_ENTERING_WORLD", true, false)
	E.Client.advance(6)
	return Q
end

it("the queue sends at once, in order, and nothing runs while it is empty", function()
	local Q = sendQueue()
	eq(#Q.Client.timers, 0)
	for i = 1, 30 do Q.send("m" .. i, 60) end
	Q.Client.advance(30)
	eq(#Q.log, 30)
	for i = 1, 30 do eq(Q.Client.sent[i].text, "m" .. i) end
	eq(#Q.Client.timers, 0)
	eq(Q.timers:Waiting("again"), false)
end)

it("the queue holds while the chat is closed, and the change wakes it", function()
	local Q = sendQueue()
	Q.closed = true
	Q.send("bulk", 600, { prio = "BULK" })
	Q.send("a", 600, { key = "k" })
	Q.send("b", 600)
	Q.send("c", 600, { key = "k" })            -- takes the place of a
	Q.send("other", 600, { key = "k", dist = "PARTY" })
	Q.send("gone", 20)
	Q.send("now", 600, { prio = "ALERT" })
	Q.Client.advance(60)
	eq(Q.sent(), "")
	eq(Q.logged(), "a:replaced gone:expired")
	Q.closed = false
	Q.Client.advance(6)
	eq(Q.sent(), "now c b other bulk")
	eq(Q.timers:Waiting("again"), false)
	Q.Client.advance(16)      -- the last look of Comm
	eq(#Q.Client.timers, 0)
end)

it("the queue tries again after a refusal that passes, and after no other", function()
	local Q = sendQueue()
	local code = 11
	Q.Client.answer = function() return code end
	Q.send("a", 60)
	Q.send("b", 60)
	eq(Q.logged(), "")
	eq(Q.Client.calls, 1, "one try")
	Q.Client.advance(12)
	eq(Q.Client.calls, 3, "one every five seconds, and b waits behind it")
	code = nil
	Q.Client.advance(6)
	eq(Q.sent(), "a b", "in order")
	code = 10
	Q.send("c", 60)
	Q.Client.advance(20)
	eq(Q.logged(), "a:0 b:0 c:10")
	code = 11
	Q.send("d", 20)
	Q.Client.advance(60)
	eq(Q.logged(), "a:0 b:0 c:10 d:expired")
	eq(#Q.Client.timers, 0)
end)

it("the queue does not send a refused message again when a newer one of its key waits", function()
	local Q = sendQueue()
	local refuse = true
	Q.Client.answer = function() return refuse and 11 or 0 end
	Q.E.ChatThrottleLib.bQueueing = true        -- the answer comes later
	Q.send("old", 60, { key = "k" })
	Q.send("new", 60, { key = "k" })
	eq(#Q.waiting, 1)
	Q.Client.advance(1)
	refuse = false
	Q.Client.advance(10)
	eq(Q.logged(), "old:replaced new:0")
	eq(Q.sent(), "new")
end)

it("the queue is full: the oldest one of the lowest priority goes, and `done` may send again", function()
	local Q = sendQueue()
	Q.closed = true
	for i = 1, 49 do Q.send("n" .. i, 600) end
	Q.send("b1", 600, { prio = "BULK", done = function(result)
		if result == "full" then Q.send("late", 600, { prio = "BULK" }) end
	end })
	eq(#Q.waiting, 50)
	Q.send("x", 600)
	eq(Q.logged(), "b1:full late:full")
	Q.send("y", 600)
	eq(Q.logged(), "b1:full late:full n1:full")
	eq(#Q.waiting, 50)
end)

it("the queue survives a logout: what is old, of another format or of another guild does not leave", function()
	local Q = sendQueue()
	Q.closed = true
	Q.send("a", 600, { key = "k" })
	Q.send("short", 15)
	Q.send("w", 600, { dist = "WHISPER", target = "Ann" })
	Q.Client.fire("PLAYER_LOGOUT")
	local saved = Q.E.MyAddonCharDB
	for _, entry in ipairs(saved.queue.list) do
		for _, value in pairs(entry) do eq(type(value) == "string" or type(value) == "number", true) end
	end
	local function copy(t) if type(t) ~= "table" then return t end local out = {} for k, v in pairs(t) do out[k] = copy(v) end return out end
	-- the clock of a new client starts where that one started, 16 seconds ago
	local again = sendQueue(copy(saved))
	eq(again.sent(), "w a short", "the guild is known a moment after the login")
	eq(again.E.MyAddonCharDB.queue, nil)
	local late = copy(saved)
	for _, entry in ipairs(late.queue.list) do entry.till = entry.till - 30 end
	eq(sendQueue(late).sent(), "w a")
	local older = copy(saved)
	older.queue.format = 0
	eq(sendQueue(older).sent(), "")
	local moved = sendQueue(copy(saved), "Another")
	eq(moved.sent(), "w")
	moved.Client.advance(700)
	eq(moved.sent(), "w", "and it is dropped when its time is over")
	eq(#moved.waiting, 0)
	local slow = sendQueue(copy(saved), "wait")
	eq(slow.sent(), "w")
	slow.Client.advance(20)
	slow.guild = "The Lamps"
	slow.Client.advance(12)
	eq(slow.sent(), "w a", "the guild came late")
end)

it("the queue goes on after a `done` that raises", function()
	local Q = sendQueue()
	Q.send("a", 60, { done = function() error("on purpose", 0) end })
	Q.send("b", 60)
	Q.closed = true
	Q.send("old", 2, { done = function() error("on purpose", 0) end })
	Q.send("c", 600)
	Q.Client.advance(30)
	Q.closed = false
	Q.Client.advance(12)
	eq(Q.logged(), "a:0 b:0 old:expired c:0")
	eq(#Q.Client.errors, 2, "each is told to the game")
end)

it("the queue refuses a text that is not one, and is not blocked by it", function()
	local Q = sendQueue()
	eq(pcall(Q.send, "a", 60, { text = 42 }), false)
	eq(pcall(Q.send, "a", 60, { target = true }), false)
	eq(#Q.waiting, 0)
	Q.send("b", 60)
	eq(Q.logged(), "b:0")
end)

it("the queue: a place that is refused holds only what goes to the same place", function()
	local Q = sendQueue()
	local real = Q.E.C_ChatInfo.SendAddonMessage
	Q.E.C_ChatInfo.SendAddonMessage = function(prefix, text, dist, target)
		if dist == "GUILD" then return 8 end
		return real(prefix, text, dist, target)
	end
	Q.send("g1", 600)
	Q.send("g2", 600)
	Q.send("w1", 600, { dist = "WHISPER", target = "Bea" })
	Q.send("w2", 600, { dist = "WHISPER", target = "Carl", prio = "BULK" })
	eq(Q.logged(), "w1:0 w2:0", "at once")
	Q.Client.advance(20)
	Q.E.C_ChatInfo.SendAddonMessage = real
	Q.Client.advance(6)
	eq(Q.logged(), "w1:0 w2:0 g1:0 g2:0")
end)

it("the queue: when the newer one of a key is thrown out, the older is tried again", function()
	local Q = sendQueue()
	local refuse = true
	Q.Client.answer = function() return refuse and 11 or 0 end
	Q.E.ChatThrottleLib.bQueueing = true
	Q.send("old", 600, { key = "k", prio = "BULK" })
	for i = 1, 50 do Q.send("n" .. i, 600) end
	Q.send("new", 600, { key = "k", prio = "BULK" })
	eq(Q.logged(), "new:full")
	Q.Client.advance(1)
	refuse = false
	Q.Client.advance(60)
	eq(#Q.log, 52)
	eq(Q.log[52], "old:0")
end)
