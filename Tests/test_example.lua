-- The example addon (Examples/AzerothLibExample), loaded from the folder tools/build_test_addon.py makes, in the order of
-- its TOC and with its own libraries, on a mock client like WoW Forever: days of play, its saved file written and read as
-- text, two copies that talk to each other, and next to the test addon and the modules of v0.1.0.
local FOLDER = "built/AzerothLibExample/"
local TEST_ADDON = "built/AzerothLibTest/"
local KEY = "Zorvah-Quillmane-Forever"
local SENDER = "Zorvah Quillmane"
local GUILD = "Ashen Tidewardens"
local TODAY = "2026-12-27"
local RELEASED = { "Bus", "Comm", "Timers", "Safe", "Client", "Report" }

-- The Lua files a TOC lists, in the order the client loads them; an XML file stands for what it names.
local function loadOrder(folder, toc)
	local out = {}
	local function add(path)
		if not path:match("%.xml$") then
			out[#out + 1] = path
			return
		end
		local base = path:match("^(.*/)")
		for file in readFile(path):gmatch('file="([^"]+)"') do add(base .. file:gsub("\\", "/")) end
	end
	for line in readFile(folder .. toc):gmatch("[^\r\n]+") do
		if not line:match("^%s*#") then add(folder .. line:gsub("\\", "/")) end
	end
	return out
end

local EVENTS = { CHAT_MSG_ADDON = true, PLAYER_REGEN_DISABLED = true, PLAYER_REGEN_ENABLED = true,
	PLAYER_ENTERING_WORLD = true, ADDON_ACTION_BLOCKED = true, ADDON_ACTION_FORBIDDEN = true,
	PLAYER_LOGIN = true, ADDON_RESTRICTION_STATE_CHANGED = true, PLAYER_GUILD_UPDATE = true, GUILD_ROSTER_UPDATE = true,
	INITIAL_CLUBS_LOADED = true, ENCOUNTER_START = true, ENCOUNTER_END = true, CHAT_MSG_SYSTEM = true,
	ADDON_LOADED = true, PLAYER_LOGOUT = true, ADDONS_UNLOADING = true, ZONE_CHANGED_NEW_AREA = true,
	PLAYER_LEVEL_UP = true, PLAYER_DEAD = true }
local WIDGET = { "SetWidth", "SetHeight", "SetPoint", "SetFrameStrata", "EnableMouse", "SetAllPoints", "SetColorTexture",
	"SetMultiLine", "SetAutoFocus", "SetMaxLetters", "SetFontObject", "SetScrollChild", "HighlightText",
	"SetCursorPosition", "SetVerticalScroll" }

-- Secret values: they say their type, and refuse what an addon may not do with them (docs/adr/0006).
local function secrets(C)
	local hidden = setmetatable({}, { __mode = "k" })
	local realType = type
	local function refuse() error("attempt to use a secret value", 2) end
	C.type = function(v) return hidden[v] or realType(v) end
	C.issecretvalue = function(v) return hidden[v] ~= nil end
	C.canaccessvalue = function(v) return hidden[v] == nil end
	C.canaccesstable = function(t) return hidden[t] == nil end
	return function(kind)
		local value = newproxy(true)
		local meta = getmetatable(value)
		for _, name in ipairs({ "__index", "__newindex", "__call", "__len", "__unm", "__add", "__sub", "__concat", "__lt", "__le" }) do
			meta[name] = refuse
		end
		hidden[value] = kind
		return value
	end
end

-- What the addon asks of a client beyond the mock of the libraries. `who` changes what the client says of the player.
local function furnish(C, who)
	who = who or {}
	local Client = C.Client
	local first, surname = who.first or "Zorvah", who.surname or "Quillmane"
	Client.printed, Client.day, Client.zone, Client.instance = {}, TODAY, "Testvale", "none"
	C.print = function(text) Client.printed[#Client.printed + 1] = text end
	C.SlashCmdList, C.UIParent, C.ChatFontNormal = {}, {}, {}
	C.date = function(form) eq(form, "%Y-%m-%d") return Client.day end
	C.GetBuildInfo = function() return "1.60.1", "71619", "Oct 1 2026", 16001 end
	C.GetLocale = function() return "enUS" end
	C.C_AddOns = { GetAddOnMetadata = function(addon, field) eq(addon .. " " .. field, "AzerothLibExample Version") return "1.0.0" end }
	C.UNKNOWNOBJECT = "Unknown"
	C.UnitName = function() return first, surname end
	C.UnitFullName = function() return first, surname end
	C.GetRealmName = function() return "" end
	C.GetNormalizedRealmName = function() return "" end
	C.IsLoggedIn = function() return false end
	C.IsInGuild = function() return not who.noGuild end
	C.GetGuildInfo = function() if not who.noGuild then return GUILD, "Member", 3 end end
	C.GetRealZoneText = function() return Client.zone end
	C.IsInInstance = function() return Client.instance ~= "none", Client.instance end
	C.C_ChatInfo.InChatMessagingLockdown = function() return Client.chatClosed == true end
	C.UnitClass, C.UnitRace = function() return "Mage", "MAGE" end, function() return "Human", "Human" end      -- for AceDB
	C.UnitFactionGroup, C.GetCurrentRegion = function() return "Alliance" end, function() return 1 end
	C.debugstack = function() return "[Interface/AddOns/AzerothLibExample/Diary.lua]:1: in a test" end
	Client.ms = 0
	C.debugprofilestop = function() Client.ms = Client.ms + 0.01 return Client.ms end
	C.C_Timer.NewTicker = function(seconds, fn)
		local off, handle = false, newproxy(true)
		local function tick()
			if off then return end
			C.C_Timer.After(seconds, tick)
			fn()
		end
		C.C_Timer.After(seconds, tick)
		getmetatable(handle).__index = { Cancel = function() off = true end }
		return handle
	end
	-- a message of its own comes back with the player's name
	local send = C.C_ChatInfo.SendAddonMessage
	C.C_ChatInfo.SendAddonMessage = function(prefix, text, dist, target)
		local code = send(prefix, text, dist, target)
		if code == 0 then C.Client.inbox[#C.Client.inbox][4] = first .. " " .. surname end
		return code
	end
	local create = C.CreateFrame
	local function widget(frame)
		for _, method in ipairs(WIDGET) do frame[method] = function() end end
		function frame:SetText(text) self.text = text end
		function frame:GetText() return self.text end
		function frame:IsShown() return self.shown end
		function frame:SetFocus() self.focused = true end
		function frame:ClearFocus() self.focused = false end
		function frame:CreateTexture() return widget({}) end
		frame.CreateFontString = frame.CreateTexture
		return frame
	end
	C.CreateFrame = function(kind, frameName, _, template)
		local frame = widget(create())
		local register = frame.RegisterEvent
		function frame:RegisterEvent(event)
			if not EVENTS[event] then error("unknown event " .. event) end
			register(self, event)
			return true
		end
		if frameName == "AzerothLibExampleWindow" then Client.window = frame end
		if kind == "EditBox" then
			Client.box = frame      -- the last one made: of the window that was just built
			if Client.window then Client.window.box = Client.window.box or frame end
		end
		if template == "SecureHandlerBaseTemplate" then
			function frame:IsProtected() return true, true end
		end
		return frame
	end
end

local function client() return getfenv(LibStub.GetLibrary) end

local function loadFiles(C, folder, toc, addon)
	local ns = {}
	for _, path in ipairs(loadOrder(folder, toc)) do
		local ok, err = pcall(setfenv(assert(loadstring(readFile(path), "@" .. path)), C), addon, ns)
		-- AceDB asks the client for more than the mock has; a file that raises does not stop the client
		if not ok and not path:find("AceDB", 1, true) then error(err, 0) end
	end
	return ns
end

-- Loads the built addon in the client C, with its own LibStub and ChatThrottleLib unless `keep`. Returns its table.
local function install(C, who, setup, keep)
	furnish(C, who)
	if setup then setup(C) end
	if not keep then C.LibStub, C.ChatThrottleLib = nil, nil end
	return loadFiles(C, FOLDER, "AzerothLibExample.toc", "AzerothLibExample")
end

local function login(C, initial)
	C.Client.fire("ADDON_LOADED", "AnotherAddon")
	C.Client.fire("ADDON_LOADED", "AzerothLibExample")
	C.Client.fire("PLAYER_LOGIN")
	C.Client.fire("PLAYER_ENTERING_WORLD", initial ~= false, initial == false)
end

local function start(C, who, setup)
	local ns = install(C, who, setup)
	login(C)
	return ns
end

local function command(C, line)
	local before = #C.Client.printed
	C.SlashCmdList.AZEXAMPLE(line or "")
	return table.concat(C.Client.printed, "\n", before + 1)
end

local function has(text, part)
	if not text:find(part, 1, true) then error("missing: " .. part .. "\n" .. text, 2) end
end

local function lacks(text, part)
	if text:lower():find(part:lower(), 1, true) then error("should not be there: " .. part .. "\n" .. text, 2) end
end

local function fight(C, seconds, during)
	C.Client.fire("PLAYER_REGEN_DISABLED")
	C.Client.lockdown = true
	C.Client.advance(seconds)
	if during then during() end
	C.Client.lockdown = false
	C.Client.fire("PLAYER_REGEN_ENABLED")
	C.Client.advance(0.5)
end

local function sentBy(C)
	local out = {}
	for _, m in ipairs(C.Client.sent) do
		if m.prefix == "AzLibExample" then out[#out + 1] = m.dist .. " " .. m.text end
	end
	return table.concat(out, ", ")
end

local function page(C, date, key)
	return C.AzerothLibExampleDB.characters[key or KEY].days[date or TODAY]
end

local function set(t)
	local list = {}
	for k in pairs(t or {}) do list[#list + 1] = k end
	table.sort(list)
	return table.concat(list, ", ")
end

---------------------------------------------------------------------------------------------------------------------
-- The saved file, written and read as text
---------------------------------------------------------------------------------------------------------------------
local function written(value)
	local kind = type(value)
	if kind == "string" then return ("%q"):format(value) end
	if kind == "number" or kind == "boolean" then return tostring(value) end
	assert(kind == "table", "the client cannot save a " .. kind)
	local keys, out = {}, {}
	for k in next, value do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	for _, k in ipairs(keys) do out[#out + 1] = "[" .. written(k) .. "] = " .. written(value[k]) .. "," end
	return "{\n" .. table.concat(out, "\n") .. "\n}"
end

local function logout(C)
	C.Client.fire("PLAYER_LOGOUT")
	return C.AzerothLibExampleDB and "AzerothLibExampleDB = " .. written(C.AzerothLibExampleDB) or ""
end

-- A client that starts with `file` on the disk: the saved data is there at ADDON_LOADED, not while the files load.
local function startWith(file, who, setup)
	local C = newClient()
	local ns = install(C, who, setup)
	setfenv(assert(loadstring(file)), C)()
	login(C)
	return C, ns
end

---------------------------------------------------------------------------------------------------------------------
-- Loading
---------------------------------------------------------------------------------------------------------------------
it("loads in the order of its TOC with its own libraries, logs in, and says nothing by itself", function()
	eq(readFile(FOLDER .. "AzerothLibExample.toc"), readFile(FOLDER .. "AzerothLibExample_Camelot.toc"), "the two TOC files")
	local toc = readFile(FOLDER .. "AzerothLibExample.toc")
	has(toc, "## Interface: 16001")
	eq(toc:match("## Interface: ([^\r\n]+)"), readFile(TEST_ADDON .. "AzerothLibTest.toc"):match("## Interface: ([^\r\n]+)"))
	local C = client()
	local before = {}
	install(C, nil, function(E) for name in pairs(E) do before[name] = true end end)
	for _, name in ipairs({ "Bus", "Comm", "Timers", "Safe", "Client", "Report", "Store", "Jobs" }) do
		eq(C.LibStub:GetLibrary("AzerothLib-" .. name .. "-1.0", true) ~= nil, true, name)
	end
	eq(C.LibStub:GetLibrary("AceComm-3.0", true), nil)
	login(C)
	Client.advance(301)
	eq(#Client.printed, 0, "nothing in the chat that was not asked for")
	eq(sentBy(C), "GUILD hello:1.0.0", "one message at the login, and no other")
	eq(page(C).minutes, 5)
	eq(set(page(C).places), "Testvale")
	eq(Client.window, nil, "no window until it is asked for")
	local globals = {}
	for name in pairs(C) do
		if not before[name] then globals[#globals + 1] = name end
	end
	table.sort(globals)
	-- beside the two libraries, which every addon shares: the saved variable and the word of the command
	eq(table.concat(globals, " "), "AzerothLibExampleDB SLASH_AZEXAMPLE1")
end)

it("with no guild it sends nothing", function()
	local C = client()
	start(C, { noGuild = true })
	Client.advance(600)
	eq(sentBy(C), "")
	eq(C.AzerothLibExampleDB.characters[KEY] ~= nil, true)
end)

---------------------------------------------------------------------------------------------------------------------
-- A day of play
---------------------------------------------------------------------------------------------------------------------
it("a day of play: levels, deaths, fights, a dungeon, a chat that is closed and secret values", function()
	local C, secret = client(), nil
	start(C, nil, function(E) secret = secrets(E) Client.chatClosed = true end)
	Client.chatClosed = true
	Client.advance(60)
	eq(sentBy(C), "", "the chat is closed: the message waits")
	C.Client.fire("PLAYER_LEVEL_UP", 11)
	C.Client.fire("PLAYER_DEAD")
	fight(C, 30, function() C.Client.fire("PLAYER_DEAD") end)
	Client.chatClosed = false
	Client.advance(20)
	eq(sentBy(C), "GUILD hello:1.0.0", "once the chat is open")

	Client.zone, Client.instance = "Oldmine", "party"
	C.Client.fire("PLAYER_ENTERING_WORLD")
	Client.zone = secret("string")
	C.Client.fire("ZONE_CHANGED_NEW_AREA")
	C.Client.fire("PLAYER_LEVEL_UP", secret("number"))
	fight(C, 10)
	Client.zone, Client.instance = "Testvale", "none"
	C.Client.fire("ZONE_CHANGED_NEW_AREA")
	C.Client.fire("ZONE_CHANGED_NEW_AREA")
	Client.advance(188)

	local day = page(C)
	eq(day.levels, 2)
	eq(day.level, 11)
	eq(day.deaths, 2)
	eq(day.fights, 2)
	eq(math.floor(day.combat + 0.5), 40)
	eq(day.minutes, 5)
	eq(set(day.places), "Oldmine, Testvale")
	eq(set(day.dungeons), "Oldmine")
	eq(#Client.printed, 0)

	local said = command(C)
	for _, line in ipairs({ "today", "minutes in the game: 5", "levels gained: 2, up to 11", "deaths: 2",
		"fights: 2, 40 seconds in combat", "places: Oldmine, Testvale", "dungeons: Oldmine" }) do
		has(said, line)
	end
	eq(sentBy(C), "GUILD hello:1.0.0")
end)

it("a fight that was going on when the addon loaded is counted from there, and messages wait for its end", function()
	local C = client()
	start(C, nil, function() Client.lockdown = true end)
	Client.advance(60)
	eq(sentBy(C), "", "not in a fight")
	Client.lockdown = false
	Client.fire("PLAYER_REGEN_ENABLED")
	Client.advance(1)
	eq(sentBy(C), "GUILD hello:1.0.0")
	eq(page(C).fights, 1)
	eq(math.floor(page(C).combat + 0.5), 60)
end)

it("a new day has a new page, and no more than 365 pages are kept", function()
	local days = {}
	for i = 1, 365 do days[#days + 1] = ('["2025-%02d-%02d"] = { deaths = 1 },'):format(math.floor((i - 1) / 31) + 1, (i - 1) % 31 + 1) end
	local C = startWith('AzerothLibExampleDB = { schema = 2, characters = { ["' .. KEY .. '"] = { days = { '
		.. table.concat(days, " ") .. " } } } }")
	local function count()
		local n = 0
		for _ in pairs(C.AzerothLibExampleDB.characters[KEY].days) do n = n + 1 end
		return n
	end
	eq(count(), 365, "today made room for itself")
	eq(C.AzerothLibExampleDB.characters[KEY].days["2025-01-01"], nil, "the oldest went")
	C.Client.day = "2026-12-28"
	C.Client.fire("PLAYER_DEAD")
	eq(page(C, "2026-12-28").deaths, 1)
	eq(count(), 365)
	eq(C.AzerothLibExampleDB.characters[KEY].days["2025-01-02"], nil)
	eq(#C.Client.errors, 0)
end)

---------------------------------------------------------------------------------------------------------------------
-- The key of the character
---------------------------------------------------------------------------------------------------------------------
local function keys(C)
	local list = {}
	for key in pairs(C.AzerothLibExampleDB.characters) do list[#list + 1] = key end
	table.sort(list)
	return table.concat(list, "; ")
end

-- A client that gives the first name alone, until `surname` says more.
local function firstNameOnly(who)
	return function(E)
		E.UnitName = function() return "Zorvah", who.surname end
		E.UnitFullName = E.UnitName
	end
end

it("a diary saved under the older key goes on, and no second one begins", function()
	local old = "Zorvah Quillmane-"
	local C = startWith('AzerothLibExampleDB = { schema = 2, characters = { ["' .. old .. '"] = { days = { ["2026-01-01"] = { deaths = 3 } } } } }')
	C.Client.fire("PLAYER_DEAD")
	eq(keys(C), old)
	eq(page(C, "2026-01-01", old).deaths, 3)
	eq(page(C, TODAY, old).deaths, 1)
	eq(#C.Client.errors, 0)
end)

it("a surname that comes late: the diary of one character is not split in two", function()
	for _, event in ipairs({ "GUILD_ROSTER_UPDATE", false }) do
		local C, who = newClient(), {}
		start(C, nil, firstNameOnly(who))
		C.Client.advance(3)
		eq(keys(C), "", "the name alone waits")
		who.surname = "Quillmane"
		if event then C.Client.fire(event) end      -- or it comes without an event
		C.Client.advance(20)
		C.Client.fire("PLAYER_DEAD")
		eq(keys(C), KEY, tostring(event))
		eq(page(C).deaths, 1)
		eq(set(page(C).places), "Testvale")
		eq(#C.Client.errors, 0)
	end
end)

it("a character without a surname has its diary too, after a moment", function()
	local C = client()
	start(C, nil, firstNameOnly({}))
	Client.advance(15)
	C.Client.fire("PLAYER_DEAD")
	eq(keys(C), "Zorvah-Forever")
	eq(page(C, TODAY, "Zorvah-Forever").deaths, 1)
	eq(set(page(C, TODAY, "Zorvah-Forever").places), "Testvale")
end)

---------------------------------------------------------------------------------------------------------------------
-- The saved file
---------------------------------------------------------------------------------------------------------------------
it("a logout and a login: the file, written and read as text, holds the same, and no name of another player", function()
	local C = client()
	start(C)
	C.Client.hear("AzLibExample", "hello:0.9.0", "GUILD", "Brannoc Sedgewick")
	C.Client.fire("PLAYER_DEAD")
	Client.advance(65)
	local file = logout(C)
	lacks(file, "Brannoc")
	lacks(file, "Sedgewick")
	has(file, KEY)

	local C2 = startWith(file)
	eq(page(C2).deaths, 1)
	eq(page(C2).minutes, 1)
	eq(set(page(C2).places), "Testvale")
	C2.Client.fire("PLAYER_DEAD")
	eq(page(C2).deaths, 2)
	eq(C2.AzerothLibExampleDB.schema, 2)
	has(command(C2), "deaths: 2")
	eq(#C2.Client.errors, 0)
end)

it("data of schema 1 is brought to 2", function()
	local C, ns = startWith('AzerothLibExampleDB = { schema = 1, characters = {\n' ..
		'["' .. KEY .. '"] = { days = { ["2026-12-26"] = { deaths = 3, places = { "Testvale", "Oldmine", "Testvale", 7 } },\n' ..
		'["2026-12-25"] = "no page" } },\n ["Brannoc-"] = "no character" } }')
	eq(C.AzerothLibExampleDB.schema, 2)
	eq(set(page(C, "2026-12-26").places), "Oldmine, Testvale")
	eq(page(C, "2026-12-26").deaths, 3)
	eq(set(page(C).places), "Testvale", "and the day goes on")
	eq(ns.readOnly(), nil)
	eq(#C.Client.errors, 0)
end)

it("data of a newer version is left as it was, and the player is told when they ask", function()
	local file = "AzerothLibExampleDB = " .. written({ schema = 3, extra = { "kept" }, characters = { [KEY] = {
		days = { [TODAY] = { deaths = 7, places = { "a new shape" }, level = "eleven" } } } } })
	local C = startWith(file)
	eq(#C.Client.printed, 0)
	C.Client.fire("PLAYER_DEAD")
	C.Client.fire("PLAYER_LEVEL_UP", 12)
	fight(C, 5)
	C.Client.advance(130)
	local said = command(C)
	has(said, "saved by a newer version")
	has(said, "deaths: 8")      -- this session, on a copy
	eq(logout(C), file)
	eq(#C.Client.errors, 0)
end)

it("a damaged file: nothing raises, and what was in the way is set aside", function()
	for _, bad in ipairs({ 'AzerothLibExampleDB = "broken"', "AzerothLibExampleDB = { schema = 2, characters = 5 }",
		'AzerothLibExampleDB = { schema = 2, characters = { ["' .. KEY .. '"] = { days = { ["' .. TODAY .. '"] = 4 } } } }',
		'AzerothLibExampleDB = { schema = "two" }' }) do
		local C = startWith(bad)
		C.Client.fire("PLAYER_DEAD")
		C.Client.advance(70)
		has(command(C), "deaths: 1")
		command(C, "all")
		C.Client.advance(1)
		eq(#C.Client.errors, 0, bad)
	end
	local C = startWith('AzerothLibExampleDB = { schema = 2, characters = { ["' .. KEY .. '"] = 5 } }')
	eq(C.AzerothLibExampleDB.setAside[1].value, 5)
	eq(C.AzerothLibExampleDB.setAside[1].path, "characters." .. KEY)
end)

---------------------------------------------------------------------------------------------------------------------
-- All the days, in slices
---------------------------------------------------------------------------------------------------------------------
it("the total of all the days is made in slices: no frame is held longer than the limit and one page", function()
	local C = client()
	local pages = setmetatable({}, { __mode = "k" })
	local ns = start(C, nil, function(E)
		local realType = E.type or type
		-- reading a page costs 1 ms of the clock of the client, and nothing else moves it in a frame
		E.type = function(v)
			if pages[v] then Client.ms = Client.ms + 1 end
			return realType(v)
		end
		E.debugprofilestop = function() return Client.ms end
	end)
	local days = C.AzerothLibExampleDB.characters[KEY].days
	for i = 1, 364 do days[("2025-%02d-%02d"):format(math.floor((i - 1) / 31) + 1, (i - 1) % 31 + 1)] = { deaths = 1, minutes = 2 } end
	for _, p in pairs(days) do pages[p] = true end

	local function frame(fn)
		Client.ms = Client.ms + 16      -- the game's own work
		local from = Client.ms
		fn()
		return Client.ms - from
	end
	local said
	local longest = frame(function() said = command(C, "all") end)
	has(said, "counting")
	has(command(C, "all"), "still counting")      -- asked twice, counted once
	eq(ns.jobs:Count(), 1)
	local frames = 0
	while ns.jobs:Count() > 0 do
		frames = frames + 1
		assert(frames < 2000, "still working")
		longest = math.max(longest, frame(function() Client.advance(0.1) end))
	end
	eq(longest <= 4 + 1, true, "a frame of " .. longest .. " ms")
	eq(frames >= 80, true, frames .. " frames")
	local all = table.concat(Client.printed, "\n")
	has(all, "365 day(s)")
	has(all, "deaths: 364")
	has(all, "minutes in the game: 728")
	has(all, "places: Testvale")
end)

it("the total waits for the end of a fight", function()
	local C = client()
	start(C)
	local said
	fight(C, 5, function()
		said = command(C, "all")
		Client.advance(5)
		eq(#Client.printed, 1)
	end)
	has(said, "after the fight")
	has(table.concat(Client.printed, "\n"), "1 day(s)")
end)

---------------------------------------------------------------------------------------------------------------------
-- The guild
---------------------------------------------------------------------------------------------------------------------
-- Two clients of one guild. Returns them and a function that lets `seconds` pass for both, with the messages between.
local function two()
	local a, b = newClient(), newClient()
	local zorvah, brannoc = { first = "Zorvah", surname = "Quillmane" }, { first = "Brannoc", surname = "Sedgewick" }
	start(a, zorvah)
	start(b, brannoc)
	local seen = { [a] = 0, [b] = 0 }
	local function carry(from, to, name)
		for i = seen[from] + 1, #from.Client.sent do
			local m = from.Client.sent[i]
			if m.dist == "GUILD" then to.Client.hear(m.prefix, m.text, m.dist, name) end
		end
		seen[from] = #from.Client.sent
	end
	local function pass(seconds)
		for _ = 1, seconds do
			a.Client.advance(1)
			b.Client.advance(1)
			carry(a, b, "Zorvah Quillmane")
			carry(b, a, "Brannoc Sedgewick")
		end
		eq(#a.Client.errors + #b.Client.errors, 0)
	end
	return a, b, pass, seen
end

it("two copies learn each other's version: one hello and one answer each, and then nothing", function()
	local a, b, pass = two()
	pass(600)
	eq(sentBy(a), "GUILD hello:1.0.0, GUILD here:1.0.0")
	eq(sentBy(b), "GUILD hello:1.0.0, GUILD here:1.0.0")
	has(command(a, "guild"), "Brannoc Sedgewick: 1.0.0")
	has(command(b, "guild"), "Zorvah Quillmane: 1.0.0")
	lacks(command(a, "guild"), "Zorvah")
end)

it("who comes later is answered, several of one moment by one message, and never more than once a minute", function()
	local C = client()
	start(C)
	Client.advance(30)
	eq(sentBy(C), "GUILD hello:1.0.0")
	C.Client.hear("AzLibExample", "hello:1.1.0", "GUILD", "Brannoc Sedgewick")
	Client.advance(2)
	C.Client.hear("AzLibExample", "hello:1.0.0", "GUILD", "Ysolde Murkfen")
	Client.advance(9)
	eq(sentBy(C), "GUILD hello:1.0.0, GUILD here:1.0.0")
	-- a /reload right after the answer: the hello is not dropped, its answer waits for the minute to be over
	C.Client.hear("AzLibExample", "hello:1.1.0", "GUILD", "Brannoc Sedgewick")
	Client.advance(45)
	eq(sentBy(C), "GUILD hello:1.0.0, GUILD here:1.0.0", "not within a minute")
	Client.advance(20)
	eq(sentBy(C), "GUILD hello:1.0.0, GUILD here:1.0.0, GUILD here:1.0.0")
	-- a hello every second for five minutes
	for _ = 1, 300 do
		C.Client.hear("AzLibExample", "hello:1.1.0", "GUILD", "Brannoc Sedgewick")
		Client.advance(1)
	end
	local _, answers = sentBy(C):gsub("here", "")
	eq(answers >= 5 and answers <= 8, true, answers .. " answers in seven minutes")
	Client.advance(120)
	local _, after = sentBy(C):gsub("here", "")
	eq(after - answers <= 1, true, "and then nothing")
end)

it("in another guild: it greets that one, and forgets who was heard in the one you left", function()
	local C, guild = client(), GUILD
	start(C, nil, function(E)
		E.GetGuildInfo = function() if guild then return guild, "Member", 3 end end
		E.IsInGuild = function() return guild ~= nil end
	end)
	Client.advance(30)
	C.Client.hear("AzLibExample", "here:1.0.0", "GUILD", "Brannoc Sedgewick")
	has(command(C, "guild"), "Brannoc")
	guild = "Another Company"
	C.Client.fire("PLAYER_GUILD_UPDATE", "player")
	Client.advance(30)
	eq(sentBy(C), "GUILD hello:1.0.0, GUILD hello:1.0.0")
	has(command(C, "guild"), "Nobody else")
	guild = nil
	C.Client.fire("PLAYER_GUILD_UPDATE", "player")
	Client.advance(30)
	guild = "Another Company"      -- back to one that was greeted since the load
	C.Client.fire("PLAYER_GUILD_UPDATE", "player")
	Client.advance(120)
	eq(sentBy(C), "GUILD hello:1.0.0, GUILD hello:1.0.0")
end)

it("what others send is not trusted", function()
	local C = client()
	start(C)
	Client.advance(30)
	for _, m in ipairs({ { "hello:1.0.0", "WHISPER" }, { "hello:" .. ("1"):rep(33), "GUILD" }, { "hello:1 0", "GUILD" },
		{ "hallo:1.0.0", "GUILD" }, { "hello:Ysolde", "GUILD" }, { "hello:v", "GUILD" }, { "hello:", "GUILD" }, { "|cff000000", "GUILD" }, { ("x"):rep(200), "GUILD" },
		{ "here:2.0.0", "PARTY" } }) do
		C.Client.hear("AzLibExample", m[1], m[2], "Ysolde Murkfen")
	end
	C.Client.hear("AzLibExample", "hello:1.0.0", "GUILD", SENDER)      -- your own
	Client.advance(120)
	eq(sentBy(C), "GUILD hello:1.0.0")
	has(command(C, "guild"), "Nobody else")
	for _, version in ipairs({ "v1.0.0-beta.1-12-gabc1234", "dev", "2" }) do
		C.Client.hear("AzLibExample", "here:" .. version, "GUILD", "Ysolde Murkfen")
		has(command(C, "guild"), "Ysolde Murkfen: " .. version)
	end
end)

---------------------------------------------------------------------------------------------------------------------
-- The report
---------------------------------------------------------------------------------------------------------------------
it("the report holds no name, also of who sent a version and of your other characters", function()
	local C, ns = startWith('AzerothLibExampleDB = { schema = 2, characters = { ["Grimwald Velq-"] = { days = {} } } }')
	C.Client.advance(30)
	C.Client.hear("AzLibExample", "hello:1.0.0", "GUILD", "Brannoc Sedgewick")
	C.Client.advance(30)
	ns.bus:On("DEATH", function()
		error("Zorvah Quillmane, Brannoc Sedgewick and Grimwald of " .. GUILD .. " are | dead", 0)
	end)
	C.Client.fire("PLAYER_DEAD")
	eq(#C.Client.errors, 1, "the game hears it once")
	C.Client.errors = {}
	command(C, "report")
	local text = C.Client.window.box.text
	eq(C.Client.window.shown, true)
	for _, name in ipairs({ "Zorvah", "Quillmane", "Brannoc", "Sedgewick", "Grimwald", "Velq", "Ashen", "Tidewardens" }) do
		lacks(text, name)
	end
	for _, part in ipairs({ "AzerothLibExample 1.0.0", "client 1.60.1", "== Errors: 1 different, 1 in all ==", "<name 1>",
		"== Events ==", "== Timers ==", "== Jobs ==", "== Diary ==", "days kept: 1", "== Guild ==", "version 1.0.0: 1 heard",
		"hello sent" }) do
		has(text, part)
	end
	has(text, "are || dead")      -- the box would read a single "|" as a code
end)

it("an error in what others send, and in the answer to a message sent, is in the report", function()
	local C = client()
	local ns = start(C)
	local log = ns.report.Log
	ns.report.Log = function(self, text) if text:find("hello", 1, true) then error("no log of " .. SENDER, 0) end return log(self, text) end
	C.Client.advance(30)
	ns.report.Log = nil
	local emit = ns.bus.Emit
	ns.bus.Emit = function(self, event, ...) if event == "MESSAGE" then error("no bus", 0) end return emit(self, event, ...) end
	C.Client.hear("AzLibExample", "hello:1.0.0", "GUILD", "Brannoc Sedgewick")
	ns.bus.Emit = nil
	C.Client.errors = {}
	command(C, "report")
	has(C.Client.window.box.text, "== Errors: 2 different, 2 in all ==")
	has(C.Client.window.box.text, "no log of <name 1>")
	has(C.Client.window.box.text, "no bus")
end)

it("the report waits for the end of a fight", function()
	local C = client()
	start(C)
	local said
	fight(C, 5, function()
		said = command(C, "report")
		eq(Client.window, nil)
	end)
	has(said, "when the fight ends")
	eq(Client.window.shown, true)
	has(Client.window.box.text, "== Errors: none ==")
	eq(Client.window.box.focused, nil, "opened by itself: the keys stay with the character")
	command(C, "report")
	eq(Client.window.box.focused, true, "asked out of combat: ready to be copied")
	C.Client.fire("PLAYER_REGEN_DISABLED")
	eq(Client.window.box.focused, false, "a fight starts: the keys go back")
end)

it("a word it does not know gets the help", function()
	local C = client()
	start(C)
	for _, line in ipairs({ "help", "REPORTS", "today please" }) do has(command(C, line), "/azexample report") end
	has(command(C, "  GUILD "), "you have 1.0.0")
end)

---------------------------------------------------------------------------------------------------------------------
-- A client that has less
---------------------------------------------------------------------------------------------------------------------
it("a client where functions are missing: nothing raises, and what can be written is", function()
	local C = client()
	start(C, nil, function(E)
		E.C_AddOns, E.GetRealZoneText, E.IsInInstance, E.debugstack, E.debugprofilestop = nil, nil, nil, nil, nil
		E.C_ChatInfo.InChatMessagingLockdown, E.GetRealmName, E.GetGuildInfo, E.IsInGuild = nil, nil, nil, nil
		E.GetBuildInfo = nil
	end)
	Client.advance(120)
	C.Client.fire("PLAYER_DEAD")
	fight(C, 3)
	has(command(C), "deaths: 1")
	has(command(C), "places: none")
	command(C, "all")
	Client.advance(2)
	command(C, "guild")
	command(C, "report")
	has(Client.window.box.text, "== Diary ==")
end)

it("a client that gives no date, or no name of the player: nothing is written and nothing raises", function()
	for _, missing in ipairs({ "date", "UnitName" }) do
		local C = newClient()
		start(C, nil, function(E) E[missing] = nil end)
		C.Client.advance(120)
		C.Client.fire("PLAYER_DEAD")
		fight(C, 3)
		has(command(C), "deaths: 0")
		command(C, "all")
		C.Client.advance(2)
		command(C, "report")
		eq(set(C.AzerothLibExampleDB.characters[KEY] and C.AzerothLibExampleDB.characters[KEY].days), "", missing)
		eq(#C.Client.errors, 0, missing)
	end
end)

---------------------------------------------------------------------------------------------------------------------
-- Next to others
---------------------------------------------------------------------------------------------------------------------
local function released(C)
	for _, name in ipairs(RELEASED) do
		C.load(("v0.1.0/AzerothLib-%s-1.0/AzerothLib-%s-1.0.lua"):format(name, name))
	end
end

local function minor(C, name)
	return select(2, C.LibStub:GetLibrary("AzerothLib-" .. name .. "-1.0"))
end

local function testAddon(C)
	loadFiles(C, TEST_ADDON, "AzerothLibTest.toc", "AzerothLibTest")
	C.Client.fire("ADDON_LOADED", "AzerothLibTest")
end

local function works(C)
	C.Client.advance(30)
	C.Client.fire("PLAYER_DEAD")
	fight(C, 3)
	C.Client.advance(65)
	eq(page(C).deaths, 1)
	eq(page(C).minutes, 1)
	eq(sentBy(C), "GUILD hello:1.0.0")
	has(command(C), "deaths: 1")
	command(C, "report")
	has(C.Client.window.box.text, "== Errors: none ==")
	eq(#C.Client.errors, 0)
end

it("with the modules of v0.1.0 loaded before it, and by another addon after it", function()
	for _, order in ipairs({ "before", "after" }) do
		local C = newClient()
		if order == "before" then released(C) end
		install(C, nil, nil, true)
		if order == "after" then released(C) end
		login(C)
		eq(minor(C, "Bus"), 3, order)
		eq(minor(C, "Client"), 3, order)
		works(C)
	end
end)

it("with the test addon, loaded before and after it", function()
	for _, order in ipairs({ "before", "after" }) do
		local C = newClient()
		furnish(C)
		C.LibStub, C.ChatThrottleLib = nil, nil
		local function example()
			loadFiles(C, FOLDER, "AzerothLibExample.toc", "AzerothLibExample")
			C.Client.fire("ADDON_LOADED", "AzerothLibExample")
		end
		if order == "before" then testAddon(C) example() else example() testAddon(C) end
		C.Client.fire("PLAYER_LOGIN")
		C.Client.fire("PLAYER_ENTERING_WORLD", true, false)
		works(C)
		C.SlashCmdList.AZEROTHLIBTEST("check")
		C.Client.advance(30)
		print = log or print
		for line in (C.Client.box.text):gmatch("[^\n]+") do if line:find("%[failed%]") then error(line, 0) end end
		has(C.Client.printed[#C.Client.printed], "report ready")
		has(C.Client.printed[#C.Client.printed], "0 failed")
		eq(#C.Client.errors, 0)
	end
end)
