-- The Lua examples of the documentation: all compile, and the addon of "Getting started" runs.
local PAGES = { "README.md", "docs/wiki/Getting-Started.md", "docs/wiki/Bus.md", "docs/wiki/Comm.md", "docs/wiki/Timers.md",
	"docs/wiki/Safe.md", "docs/wiki/Client.md", "docs/wiki/Report.md", "docs/wiki/Store.md", "docs/wiki/Jobs.md" }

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
			local E = getfenv(LibStub.GetLibrary)
			E.print, E.SlashCmdList, E.MyAddonDB = function() end, {}, nil
			E.IsInInstance = function() return false, "none" end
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
			if example:find("function names()", 1, true) then code = example end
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

---------------------------------------------------------------------------------------------------------------------
-- The manual of Jobs: every example does what the page says
---------------------------------------------------------------------------------------------------------------------
it("Jobs: the examples of the manual", function()
	local E, ms = getfenv(LibStub.GetLibrary), 0
	-- each look at the clock takes a millisecond: every job needs several frames
	E.debugprofilestop = function() ms = ms + 1 return ms end
	local function example(n, inside, more)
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
		eq(LibStub("AzerothLib-Jobs-1.0").frame.shown, inside or false, "example " .. n .. " has ended")
		return table.concat(shown, "; ")
	end
	eq(#examples("docs/wiki/Jobs.md"), 7)
	eq(example(1, false, "\nC_Timer.After(5, function() print(list[1], list[2]) end)"), "Ann (60) Bea (12)")
	eq(example(2), "The Harbour is ready", "the first area was cancelled")
	eq(example(3, false, "\nC_Timer.After(5, function() print(people.Ann ~= nil, people.Bea) end)"), "true nil")
	eq(example(4), "1 1; 2 left out; 3 3")
	eq(example(5), "500500; 500500")
	eq(example(6), "not in an instance; everywhere")
	eq(example(6, true), "everywhere", "in an instance the other one waits")
	eq(example(7), "40 members", "one job for a burst")
end)
