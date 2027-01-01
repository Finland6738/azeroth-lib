-- The test addon of the game (Tests/ingame/AzerothLibTest), loaded from the folder tools/build_test_addon.py makes,
-- in the order of its TOC and with its own libraries: on one mock client, then on two that talk to each other.
local FOLDER = "built/AzerothLibTest/"
local EXAMPLE = "built/AzerothLibExample/"

-- The Lua files the TOC lists, in the order the client loads them; an XML file stands for what it names.
local function loadOrder(toc, folder)
	folder = folder or FOLDER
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
	ADDON_LOADED = true, PLAYER_LOGOUT = true, ADDONS_UNLOADING = true, ZONE_CHANGED_NEW_AREA = true, PLAYER_LEVEL_UP = true, PLAYER_DEAD = true,
	PLAYER_LEAVING_WORLD = true, LOADING_SCREEN_ENABLED = true, LOADING_SCREEN_DISABLED = true }
local WIDGET = { "SetWidth", "SetHeight", "SetPoint", "SetFrameStrata", "EnableMouse", "SetAllPoints", "SetColorTexture",
	"SetMultiLine", "SetAutoFocus", "SetMaxLetters", "SetFontObject", "SetFocus", "ClearFocus", "HighlightText",
	"SetCursorPosition", "SetVerticalScroll" }

-- What the test addon asks of a client beyond the mock of the libraries. `name` is the player's.
local function furnish(C, name)
	local Client = C.Client
	Client.printed = {}
	C.print = function(text) Client.printed[#Client.printed + 1] = text end
	C.SlashCmdList, C.UIParent, C.ChatFontNormal = {}, {}, {}
	C.GetBuildInfo = function() return "1.60.1", "70170", "Oct 1 2026", 16001 end
	C.GetLocale = function() return "enUS" end
	C.UnitName = function() return name end
	C.GetRealmName = function() return "Testrealm" end
	C.GetGuildInfo = function() return "Testguild" end
	C.UnitClass, C.UnitRace = function() return "Mage", "MAGE" end, function() return "Human", "Human" end      -- for AceDB
	C.UnitFactionGroup, C.GetCurrentRegion = function() return "Alliance" end, function() return 1 end
	local clock = 0
	C.debugprofilestop = function() clock = clock + 1 return clock end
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
	local create = C.CreateFrame
	local function widget(frame)
		for _, method in ipairs(WIDGET) do frame[method] = function() end end
		function frame:SetText(text) self.text = text end
		function frame:IsShown() return self.shown end
		function frame:SetScrollChild(child) self.child = child end
		function frame:GetScrollChild() return self.child end
		function frame:CreateTexture() return widget({}) end
		frame.CreateFontString = frame.CreateTexture
		return frame
	end
	C.CreateFrame = function(kind, frameName, _, template)
		local frame = widget(create())
		if frameName then C[frameName] = frame end      -- as the client does
		if frameName == "AzerothLibTestWindow" then Client.window = frame end
		local register = frame.RegisterEvent
		function frame:RegisterEvent(event)
			if not EVENTS[event] then error("unknown event " .. event) end
			register(self, event)
			return true
		end
		if template == "SecureHandlerBaseTemplate" then
			function frame:IsProtected() return true, true end
		end
		if kind == "EditBox" then
			Client.box = frame
			-- a single "|" starts a code: the game may refuse the whole text of one it cannot read
			function frame:SetText(text)
				self.setWhileShown = Client.window and Client.window.shown
				self.text = text:gsub("||", ""):find("|", 1, true) and "" or text
			end
			function frame:GetText() return self.text end
			function frame:GetNumLetters() return #self.text end
			function frame:GetWidth() return 630 end
			function frame:GetHeight() return 3000.4 end
			function frame:IsVisible() return Client.window.shown end
		end
		return frame
	end
end

-- The table that is the global environment of this test's client (the test file sees it through a proxy).
local function client() return getfenv(LibStub.GetLibrary) end

-- Loads the built addon in the client C, which brings its own LibStub and ChatThrottleLib. Returns the addon's table.
-- edit(path, source) -> source, to load a file with a defect.
local function install(C, name, setup, edit)
	furnish(C, name or "Ann Lee")
	if setup then setup(C) end
	-- as in the game, where LibStub is one for all: the modules an addon loaded before are the ones the next one gets
	if not C.exampleNs then C.LibStub, C.ChatThrottleLib = nil, nil end
	local ns = {}
	for _, path in ipairs(loadOrder("AzerothLibTest.toc")) do
		local source = readFile(path)
		if edit then source = edit(path, source) end
		local ok, err = pcall(setfenv(assert(loadstring(source, "@" .. path)), C), "AzerothLibTest", ns)
		-- a file that raises does not stop the client; AceDB asks for the realm while it loads
		if not ok and not path:find("AceDB", 1, true) then error(err, 0) end
	end
	return ns
end

local function command(C, line) C.SlashCmdList.AZEROTHLIBTEST(line) end

local function has(text, part, note)
	if not text:find(part, 1, true) then error((note or "missing") .. ": " .. part .. "\n" .. text, 2) end
end

local function lacks(text, part)
	if text:find(part, 1, true) then error("should not be there: " .. part .. "\n" .. text, 2) end
end

-- The line of the report that holds `part`.
local function line(text, part)
	for found in text:gmatch("[^\n]+") do
		if found:find(part, 1, true) then return found end
	end
	error("no line with " .. part .. "\n" .. text, 2)
end

local function lineCount(ns)
	local n = 0
	for _, entry in ipairs(ns.lines) do if entry[2] then n = n + 1 end end
	return n
end

local function fight(C, lockdownAtEnd)
	C.Client.fire("PLAYER_REGEN_DISABLED")   -- the lockdown is not on yet
	C.Client.lockdown = true
	C.Client.advance(1)
	C.Client.lockdown = lockdownAtEnd or false
	C.Client.fire("PLAYER_REGEN_ENABLED")
	C.Client.advance(0.5)
end

---------------------------------------------------------------------------------------------------------------------
-- Loading and the pure part
---------------------------------------------------------------------------------------------------------------------
it("loads in the order of its TOC with its own libraries, and sends nothing", function()
	eq(readFile(FOLDER .. "AzerothLibTest.toc"), readFile(FOLDER .. "AzerothLibTest_Camelot.toc"), "the two TOC files")
	has(readFile(FOLDER .. "AzerothLibTest.toc"), "## Interface: 16001")
	local C = client()
	install(C)
	for _, name in ipairs({ "AzerothLib-Bus-1.0", "AzerothLib-Comm-1.0", "AzerothLib-Timers-1.0",
		"AzerothLib-Safe-1.0", "AzerothLib-Client-1.0", "AzerothLib-Report-1.0", "AzerothLib-Store-1.0", "AzerothLib-Jobs-1.0", "AceComm-3.0",
		"AceDB-3.0", "CallbackHandler-1.0" }) do
		eq(C.LibStub:GetLibrary(name, true) ~= nil, true, name)
	end
	eq(type(C.SlashCmdList.AZEROTHLIBTEST), "function")
	eq(Client.registered.AzLibTest, true)
	Client.advance(120)
	eq(#Client.sent, 0)
	has(Client.printed[1], "/aztest")
	command(C, "")
	command(C, "send nowhere")
	eq(#Client.sent, 0, "a command with no place sends nothing")
end)

it("checksum, messages, names and places", function()
	local ns = install(client())
	local body = ns.body(2000, 7)
	eq(#body, 2000)
	eq(body, ns.body(2000, 7))
	eq(body == ns.body(2000, 8), false)
	local sum = ns.checksum(body)
	eq(ns.checksum("x" .. body:sub(2)) == sum, false, "a byte changed")
	eq(ns.checksum(body:sub(2)) == sum, false, "a byte lost")
	eq(ns.checksum(body:sub(101) .. body:sub(1, 100)) == sum, false, "moved")

	local high = ("z"):rep(5000)   -- a checksum above 2^31
	eq(ns.checksum(high) > 2 ^ 31, true)
	eq(ns.parse(ns.dataMessage("123", 4, high)).sum, ns.checksum(high))
	local msg = ns.parse(ns.dataMessage("123", 4, body))
	eq(msg.kind, "D")
	eq(msg.n, 4)
	eq(msg.length, 2000)
	eq(msg.sum, sum)
	eq(msg.body, body)
	eq(ns.parse(ns.probeMessage("123", 5, 246)).length, 246)
	eq(ns.parse("A:123:4:ok:2000:99:ace").engine, "ace")
	eq(ns.parse("Q:123:4:255").length, 255)
	for _, bad in ipairs({ "", "hello", "D:abc:1:1:1:x", "A:1:1:Bob:1:1:comm", "A:1:1:ok:1:1:Bob",
		"Q:1:1:" .. ("9"):rep(400), "Q:1:1:5:Bob" }) do
		eq(ns.parse(bad), nil, bad:sub(1, 40))
	end

	eq(ns.shape("Bea"), "no space, no hyphen")
	eq(ns.shape("Bea Smith-Testrealm"), "with a space, with a hyphen")
	ns.remember("Bea Smith-Testrealm")
	eq(ns.scrub("no player Bea Smith-Testrealm, Bea, Testguild"), "no player <name>, <name>, <name>")

	local dist, target = ns.parseWhere("whisper Bea Smith")
	eq(dist, "WHISPER")
	eq(target, "Bea Smith")
	eq(ns.parseWhere("Party"), "PARTY")
	eq(ns.parseWhere("guild"), "GUILD")
	eq(ns.parseWhere("whisper"), nil)
	eq(ns.parseWhere("party now"), nil)
end)

---------------------------------------------------------------------------------------------------------------------
-- One client
---------------------------------------------------------------------------------------------------------------------
it("the checks of one client all pass on a client as the ADR says, and the fight completes them", function()
	local C = client()
	local ns = install(C)
	command(C, "check")
	Client.advance(5)
	local report = ns.report()
	local n = lineCount(ns)
	has(report, "== Checks of this client: " .. n .. " passed, 0 failed, 7 not run ==")
	has(report, "Client: 1.60.1, build 70170")
	has(report, "AzerothLib-Comm-1.0 " .. select(2, C.LibStub:GetLibrary("AzerothLib-Comm-1.0")))
	has(report, "C_Timer.NewTimer returns a userdata: userdata")
	has(line(report, "a negative delay raises"), "[passed]")
	has(line(report, "a negative delay raises"), "NewTimer(): C_Timer.NewTicker requires a non-negative duration")
	has(report, "fight something")
	eq(Client.box.text, report, "the window opens with the report")
	eq(#Client.sent, 0, "the checks send nothing")

	fight(C)
	report = ns.report()
	has(report, "== Checks of this client: " .. (n + 7) .. " passed, 0 failed, 0 not run ==")
	has(report, "1 began, 1 ended")
	Client.box.text = nil
	command(C, "report")
	eq(Client.box.text, ns.report())
	command(C, "reset")
	has(ns.report(), "0 passed, 0 failed, " .. (n + 7) .. " not run")
end)

it("a client that does otherwise is reported, not hidden", function()
	local C = client()
	C.C_Timer.NewTimer = function(seconds, fn)   -- a table that cannot really be cancelled
		C.C_Timer.After(seconds, fn)
		return { Cancel = function() end }
	end
	local ns = install(C)
	C.C_Timer.NewTicker = nil
	command(C, "check")
	Client.advance(5)
	fight(C, true)
	local report = ns.report()
	has(line(report, "NewTimer returns"), "[failed]")
	has(line(report, "Cancel stops a NewTimer"), "[failed]")
	has(line(report, "NewTicker returns"), "[not run]")
	has(line(report, "off during PLAYER_REGEN_ENABLED"), "[failed]")
	has(line(report, "a cancelled handle does not run"), "[passed]")
end)

it("a client that takes a negative delay is reported", function()
	local C = client()
	local after = C.C_Timer.After
	C.C_Timer.After = function(seconds, fn) after(math.max(seconds, 0), fn) end
	C.C_Timer.NewTimer = nil
	local ns = install(C)
	command(C, "check")
	Client.advance(5)
	has(line(ns.report(), "a negative delay raises"), "[failed]")
	has(line(ns.report(), "a negative delay raises"), "After: accepted")
end)

---------------------------------------------------------------------------------------------------------------------
-- Two clients
---------------------------------------------------------------------------------------------------------------------
-- Delivers to `to` what `from` sends. from.limit: bytes of a piece the server keeps; to.damage(text) -> text | nil.
local function wire(from, to, name)
	local send = from.C_ChatInfo.SendAddonMessage
	from.C_ChatInfo.SendAddonMessage = function(prefix, text, dist, target)
		text = text:sub(1, from.limit or 255)
		local code = send(prefix, text, dist, target)
		if code ~= 0 then return code end
		local echo = table.remove(from.Client.inbox)
		if dist ~= "WHISPER" then   -- guild and party come back to the sender too
			echo[4] = name
			table.insert(from.Client.inbox, echo)
		end
		if to.damage then text = to.damage(text) end
		if text then table.insert(to.Client.inbox, { prefix, text, dist, name }) end
		return code
	end
end

-- Two clients with the addon. Ann is the one of the test, Bea the other.
local function pair()
	local A, B = client(), newClient()
	local a, b = install(A, "Ann Lee"), install(B, "Bea Smith")
	wire(A, B, "Ann Lee-Testrealm")
	wire(B, A, "Bea Smith-Testrealm")
	local function pass(seconds)
		for _ = 1, seconds * 10 do
			A.Client.advance(0.1)
			B.Client.advance(0.1)
		end
		eq(B.Client.errors[1], nil)
	end
	return A, B, a, b, pass
end

local function noNames(text)
	for _, name in ipairs({ "Ann", "Lee", "Bea", "Smith", "Testrealm", "Testguild" }) do lacks(text, name) end
end

it("two clients: every size, two at once, replaced and cancelled", function()
	local A, B, a, b, pass = pair()
	command(B, "listen")
	command(A, "send whisper Bea Smith")
	pass(1)
	has(a.report(), "waiting for the one before")
	pass(60)
	command(A, "two guild")
	pass(60)
	command(A, "queue party")
	pass(40)
	local report = a.report()
	for _, part in ipairs({ "1 KB ALERT to WHISPER", "5 KB NORMAL to WHISPER", "20 KB BULK to WHISPER",
		"20 KB BULK, with the next to GUILD", "5 KB ALERT, with the one before to GUILD", "leaves first to PARTY",
		"replaced while it waits", "the replacement", "cancelled while it waits" }) do
		has(line(report, part), "[passed]")
	end
	has(line(report, "20 KB BULK to WHISPER"), "answer: whole, 20480 bytes, received with Comm")
	has(line(report, "replaced while it waits"), "result replaced, no answer")
	has(line(report, "cancelled while it waits"), "result cancelled, Cancel answered true")
	has(report, "Results seen when sending: 0 (Success) x7")
	has(report, "Sender name as the event gives it: with a space, with a hyphen")
	has(report, "Whisper target typed: with a space, no hyphen")
	noNames(report)

	local other = b.report()
	has(other, "== Received from others: 7 message(s), 0 not answered, 0 unreadable; answering now: yes ==")
	has(line(other, "message 3 on WHISPER"), "20480 bytes, checksum right")
	has(other, "unfinished now 0, expired 0, crossed 0, orphans 0")
	noNames(other)
	eq(#A.Client.sent > 100, true)
end)

it("two clients: a damaged message and a lost piece are found", function()
	local A, B, a, b, pass = pair()
	command(B, "listen")
	local pieces = 0
	B.damage = function(text)
		if text:byte(1) ~= 2 then return text end
		pieces = pieces + 1
		if pieces == 1 then return text:sub(1, 100) .. "!" .. text:sub(102) end   -- in the 1 KB message
		if pieces == 5 then return nil end                                       -- in the 5 KB one
		return text
	end
	command(A, "send guild")
	pass(60)
	local report = a.report()
	has(line(report, "1 KB ALERT"), "[failed]")
	has(line(report, "1 KB ALERT"), "answer: damaged")
	has(line(report, "5 KB NORMAL"), "[failed]")
	has(line(report, "20 KB BULK"), "[passed]")
	has(line(b.report(), "message 2 on GUILD"), "DAMAGED")
end)

it("two clients: nothing is answered before /aztest listen, and a stranger gets answers only", function()
	local A, B, a, b, pass = pair()
	command(A, "send whisper Bea Smith")
	pass(120)
	eq(#B.Client.sent, 0, "not listening: silent")
	has(line(a.report(), "1 KB ALERT"), "no answer in 30 s")
	has(b.report(), "answering now: no")
	has(table.concat(B.Client.printed, " "), "/aztest listen")

	command(B, "listen")
	local hear = B.Client.hear
	for _, text in ipairs({ "rubbish", "A:1:1:ok:1:1:comm", "Q:1:1:5", "D:1:1:x:y:Stranger", "\001D:1:1:9:9:half" }) do
		hear("AzLibTest", text, "GUILD", "Zed-Elsewhere")
	end
	hear("AzLibTest", "P:77:1:pp", "OFFICER", "Zed-Elsewhere")
	pass(5)
	eq(#B.Client.sent, 0, "nothing to answer")
	for i = 1, 50 do hear("AzLibTest", "P:77:" .. i .. ":pp", "WHISPER", "Zed-Elsewhere") end
	pass(5)
	eq(#B.Client.sent, 30, "answers only, and no more than 30 a minute")
	for _, m in ipairs(B.Client.sent) do
		eq(m.text:sub(1, 5), "Q:77:")
		eq(m.target, "Zed-Elsewhere")
	end
	local report = b.report()
	lacks(report, "Zed")
	lacks(report, "Stranger")
	noNames(report)
	command(B, "listen off")
	pass(60)
	hear("AzLibTest", "P:77:99:pp", "WHISPER", "Zed-Elsewhere")
	pass(1)
	eq(#B.Client.sent, 30)
end)

it("two clients: the 255 bytes, with and without the prefix", function()
	local A, B, a, _, pass = pair()
	command(B, "listen")
	command(A, "probe guild")
	pass(15)
	local report = a.report()
	has(line(report, "what the 255 bytes count"), "the prefix is not counted")
	has(line(report, "the longest piece Comm sends"), "[passed]")
	has(line(report, "256 bytes of text"), "arrived with 255 bytes (cut)")

	command(A, "reset")
	A.limit = 255 - #"AzLibTest"
	command(A, "probe whisper Bea Smith")
	pass(15)
	report = a.report()
	has(line(report, "what the 255 bytes count"), "the prefix is counted")
	has(line(report, "255 bytes of text"), "arrived with 246 bytes (cut)")
	noNames(report)
end)

it("two clients: AceComm on either side", function()
	local A, B, a, b, pass = pair()
	command(B, "use ace")
	command(B, "listen")
	command(A, "send whisper Bea Smith")
	pass(60)
	local report = a.report()
	for _, part in ipairs({ "1 KB ALERT", "5 KB NORMAL", "20 KB BULK" }) do
		has(line(report, part), "[passed]")
		has(line(report, part), "received with AceComm")
	end
	has(b.report(), "with: AceComm")

	command(B, "use comm")
	command(A, "use ace")
	command(A, "reset")
	command(A, "send guild")
	pass(60)
	report = a.report()
	for _, part in ipairs({ "1 KB ALERT", "5 KB NORMAL", "20 KB BULK" }) do
		has(line(report, part), "[passed]")
		has(line(report, part), "sent with AceComm")
	end
	command(A, "queue guild")
	has(table.concat(A.Client.printed, " "), "cannot withdraw")

	command(A, "two guild")
	pass(90)
	report = a.report()
	has(report, "[failed]", "with nothing that limits the prefix, AceComm's two priorities mix (docs/adr/0001)")
	noNames(report)
end)

---------------------------------------------------------------------------------------------------------------------
-- The checks of M2: /aztest m2
---------------------------------------------------------------------------------------------------------------------
-- Every name is invented. None of these may be in the report of /aztest m2, in any capitals.
local NAMES = { "Zorvah", "Quillmane", "Ashen", "Tidewardens", "Brannoc", "Sedgewick", "Pemberton", "Grimwald",
	"Velq", "Tharanix", "Hollowmere", "Murkfen", "Ysolde", "q87" }

local function noneOf(report)
	local low = report:lower()
	for _, name in ipairs(NAMES) do lacks(low, name:lower()) end
end

-- Secret values: they say their type, and refuse what an addon may not do with them (docs/adr/0006).
local function withSecrets(C)
	local hidden = setmetatable({}, { __mode = "k" })
	local realType = type
	local function refuse() error("attempt to use a secret value", 2) end
	local function secret(kind)
		local value = newproxy(true)
		local meta = getmetatable(value)
		for _, name in ipairs({ "__index", "__newindex", "__call", "__len", "__unm", "__add", "__sub" }) do
			meta[name] = refuse
		end
		meta.__concat = function() return secret("string") end
		hidden[value] = kind
		return value
	end
	C.type = function(v)
		if hidden[v] then return hidden[v] end
		return realType(v)
	end
	C.issecretvalue = function(v) return hidden[v] ~= nil end
	C.canaccessvalue = function(v) return hidden[v] == nil end
	C.canaccesstable = function(t) return hidden[t] == nil end
	C.secretwrap = function(v) return secret(realType(v)) end
	C.UnitHealth = function() return secret("number") end
	return secret
end

-- A client like WoW Forever, or one with realms when `realm` is given.
local function modern(C, realm)
	local secret = withSecrets(C)
	local normalized = realm and realm:gsub(" ", "") or ""
	local second = realm and normalized or "Quillmane"
	-- without realms, as WoW Forever answered on 2026-12-27: UnitName gives the surname too, and a sender has a space
	local sender = realm and "Zorvah-" .. normalized or "Zorvah Quillmane"
	C.UNKNOWNOBJECT = "Unknown"
	C.UnitName = function() if realm then return "Zorvah" end return "Zorvah", "Quillmane" end
	C.UnitFullName = function() return "Zorvah", second end
	C.GetRealmName = function() return realm or "" end
	C.GetNormalizedRealmName = function() return normalized end
	C.IsInGuild = function() return true end
	C.GetGuildInfo = function() return "Ashen Tidewardens", "Murkfen", 3, nil end
	C.C_Club = { GetGuildClubId = function() return 12 end, GetClubInfo = function() return { name = "Ashen Tidewardens" } end }
	C.IsLoggedIn = function() return false end
	C.IsInInstance = function() return false, "none" end
	C.IsInGroup = function(category) return category ~= 2 end
	C.IsInRaid = function() return false end
	C.RegionalUniqueNamesEnabled = function() return realm == nil end
	C.GetAutoCompleteRealms = function() if realm then return { "Velq'TharanixHollowmere", "Murkfen" } end return {} end
	C.C_RestrictedActions = { GetAddOnRestrictionState = function() return C.Client.lockdown and 2 or 0 end,
		IsAddOnRestrictionActive = function() return false end }
	C.Enum.AddOnRestrictionType = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5 }
	C.C_ChatInfo.InChatMessagingLockdown = function() return false end
	C.C_ChatInfo.AreOutgoingAddonChatMessagesRestricted = function() return realm == nil end
	local send = C.C_ChatInfo.SendAddonMessage
	C.C_ChatInfo.SendAddonMessage = function(prefix, text, dist, target)
		local code = send(prefix, text, dist, target)
		if dist ~= "WHISPER" and code == 0 then C.Client.inbox[#C.Client.inbox][4] = sender end
		return code
	end
	-- a client that writes an absolute path and a name, to see that neither goes through
	C.debugstack = function()
		return "D:/Data/Pemberton/Games/WTF/Account/GRIMWALD#7/SavedVariables/Zorvah.lua:3: in function 'Ysolde'\n"
			.. "...face/AddOns/AzerothLibTest/M2Report.lua:20: in function <Interface/AddOns/AzerothLibTest/M2Report.lua:18>"
	end
	C.GetPlayerLink = function(name, shown) return "|Hplayer:" .. name .. "|h" .. shown .. "|h" end
	C.C_BattleNet = { GetFriendAccountInfo = function() return { accountName = "|Kq87|k" } end }
	C.GetNumGuildMembers = function() return 2 end
	C.GetGuildRosterInfo = function(i) return ({ "Brannoc-Sedgewick", sender })[i] end
	C.C_GuildInfo = { GuildRoster = function() end }
	C.C_Spell = { GetSpellCooldown = function()
		return { startTime = C.Client.lockdown and secret("number") or 0, duration = 0, isEnabled = true, modRate = 1 }
	end }
	C.C_UnitAuras = { GetAuraDataByIndex = function() return { name = "Ysolde", spellId = 1 } end }
	local create = C.CreateFrame
	C.CreateFrame = function(kind, frameName, parent, template)
		local frame = create(kind, frameName, parent, template)
		if template == "SecureHandlerBaseTemplate" then
			local show = frame.Show
			function frame:Show()
				if C.Client.lockdown then return C.Client.fire("ADDON_ACTION_BLOCKED", "AzerothLibTest", "UNKNOWN()") end
				return show(self)
			end
		end
		return frame
	end
	return secret
end

local function enterWorld(C, initial)
	C.Client.fire("PLAYER_LOGIN")
	C.Client.fire("PLAYER_ENTERING_WORLD", initial, not initial)
	C.Client.advance(12)
end

local function m2(C)
	command(C, "m2")
	C.Client.advance(5)
	return (C.Client.box.text:gsub("||", "|"))     -- as the box shows it
end

local function moduleLines(report)
	local n = 0
	for found in report:gmatch("[^\n]+") do
		if found:find("^%[failed%] module") or found:find("^%[not run%] module") then error(found .. "\n" .. report, 2) end
		if found:find("^%[passed%] module") then n = n + 1 end
	end
	return n
end

it("m2: every module line passes through a fight, and the report holds no name", function()
	local C = client()
	local ns = install(C, "Zorvah", modern)
	eq(#Client.sent, 0, "loading sends nothing")
	enterWorld(C, true)
	local first = m2(C)
	has(first, "part M2 (Safe, Client, Report)")
	has(line(first, "a refused protected call"), "[not run]")

	Client.fire("CHAT_MSG_SYSTEM", "|Hplayer:Brannoc-Sedgewick|h[Brannoc]|h has come online.")
	Client.fire("PLAYER_REGEN_DISABLED")
	Client.lockdown = true
	Client.fire("ADDON_RESTRICTION_STATE_CHANGED", 0, 2)
	Client.advance(2)
	Client.box.text = nil
	command(C, "m2")
	eq(Client.box.text, nil, "no window in a fight")
	has(Client.printed[#Client.printed], "in combat")
	Client.advance(2)
	Client.lockdown = false
	Client.fire("PLAYER_REGEN_ENABLED")
	Client.advance(2)

	local report = m2(C)
	eq(moduleLines(report), 23, "the module lines")
	has(report, "== Module checks: 23 passed, 0 failed, 0 not run ==")
	noneOf(report)

	-- what M2.6 added
	has(line(first, "follows the events of a fight"), "[not run]")
	has(line(report, "follows the events of a fight"), "2 event(s), 0 wrong")
	has(line(report, "Safe.Copy says why"), "secret, limit")
	has(line(report, "Client.Identity gives the parts"), "[passed]")
	has(report, "Client.Identity: 4 results: ")
	has(line(report, "Client.SavedName and Client.ShownName give"), "[passed]")
	has(report, "Client.SavedName: ")
	has(line(report, "Client.Listen(fn, true)"), "[passed]")
	has(line(report, "Report's Errors()"), " 0 name(s) left")
	has(line(report, "Timers stops a repetition"), "2 run(s)")
	-- Safe
	has(line(report, "secret values had"), "number from UnitHealth")
	has(line(report, "pcall takes a secret"), "[passed]")
	has(line(report, "select takes secrets"), "[passed]")
	has(line(report, "a secret indexed"), "[passed]")
	has(line(report, "GetSpellCooldown, in combat"), "startTime secret")
	has(line(report, "a refused protected call"), "[passed]")
	has(line(report, "the event of a refused call"), "1 inside the call: ADDON_ACTION_BLOCKED, addon named: this one")
	-- Client: forms and relations, the moments, the events and what Listen told
	has(line(report, "UnitName: "), '"Aaaaaa" (6 bytes)')
	has(report, "= UnitName 1 + ' ' + UnitName 2 + '-'")        -- PlayerKey, once the world is entered
	has(report, "= '/' + GetGuildInfo 1")                        -- GuildKey
	has(report, "at loading:")
	has(report, "at PLAYER_ENTERING_WORLD:")
	has(line(report, "names after PLAYER_ENTERING_WORLD"), "nothing came or changed")
	has(line(report, "own message on GUILD"), "IsPlayer true")
	has(line(report, "own message on PARTY"), "IsPlayer true")
	has(line(report, "IsPlayer does not say false"), "[passed]")
	has(report, "PLAYER_ENTERING_WORLD: a login, instance none")
	has(report, "Listen combat = yes, 0.00 s after PLAYER_REGEN_DISABLED and ADDON_RESTRICTION_STATE_CHANGED")
	has(report, "Listen addon.Combat = yes, 0.00 s after PLAYER_REGEN_DISABLED and ADDON_RESTRICTION_STATE_CHANGED")
	has(report, "PLAYER_REGEN_DISABLED: InCombatLockdown while delivered no, next frame yes, after 1 s yes")
	has(report, "Combat to state 2; while delivered: GetAddOnRestrictionState 2, IsAddOnRestrictionActive no")
	-- Report
	has(line(report, "an error from a short path"), "M2Report.lua:")
	has(line(report, "an error from a very long path"), "attempt to index")
	has(report, "[fact] client: debugstack from onError of Timers: 2 line(s)")
	has(line(report, "a secret error text is counted"), "[passed]")
	has(line(report, "Bus and Timers keep <secret>"), "[passed]")
	has(line(report, "the names given as the manual says"), "[passed]")
	has(line(report, "a link to a player"), "|Hplayer:Aaaaaa|h[Aaaaaa]|h")
	has(line(report, "Clean turns that link"), "[passed]")
	has(line(report, "a Battle.net name"), "|Ka99|k")
	has(line(report, "a link in a system message"), "|Hplayer:Aaaaaaa-Aaaaaaaaa|h[Aaaaaaa]|h")
	has(line(report, "time of Report's Text()"), "2 name(s) from the guild")

	-- the report the module made is only for the owner's eyes. It holds none of the names it was given; a word of a stack
	-- that nobody gave it as a name ("Ysolde") stays in it, as docs/wiki/Report.md says
	command(C, "m2 text")
	has(Client.box.text, "DO NOT PASTE")
	has(Client.box.text, "Ysolde")
	for _, name in ipairs({ "Zorvah", "Quillmane", "Tidewardens", "Pemberton", "Grimwald" }) do
		lacks(Client.box.text:lower(), name:lower())
	end

	for _, message in ipairs(Client.sent) do
		eq(message.prefix, "AzLibTestM2")
		eq(message.dist == "GUILD" or message.dist == "PARTY", true, "addon channels only")
	end
	eq(ns.m2.asked, 3)
end)

it("m2: a fight and then one command, as the checklist asks before v0.2.0", function()
	local C = client()
	install(C, "Zorvah", modern)
	enterWorld(C, true)
	Client.fire("PLAYER_REGEN_DISABLED")
	Client.lockdown = true
	Client.fire("ADDON_RESTRICTION_STATE_CHANGED", 0, 2)
	Client.advance(3)
	Client.lockdown = false
	Client.fire("PLAYER_REGEN_ENABLED")
	Client.advance(2)
	local report = m2(C)
	has(report, "== Module checks: 22 passed, 0 failed, 1 not run ==")
	has(line(report, "a refused protected call"), "[not run]")
end)

it("m2: on a client with realms the forms say what was taken out of the realm", function()
	local C = client()
	install(C, "Zorvah", function(env) modern(env, "Velq'Tharanix Hollowmere") end)
	enterWorld(C, false)
	local report = m2(C)
	noneOf(report)
	moduleLines((report:gsub("%[not run%] module: a refused[^\n]*", ""):gsub("%[not run%] module: Client.Restricted[^\n]*", "")))
	has(report, "PLAYER_ENTERING_WORLD: a /reload")
	has(line(report, "GetNormalizedRealmName against GetRealmName"),
		"= GetRealmName without spaces; apostrophe in GetRealmName yes, in the normalized one yes")
	has(line(report, "Client.Realm: "), "without")
	has(line(report, "connected realms"), "an apostrophe 1")
	has(line(report, "own message on GUILD"), "IsPlayer true")
end)

it("m2: a client that answers late, raises and puts names in its errors is told of, and no name goes through", function()
	local C = client()
	local loaded = false
	install(C, "Zorvah", function(env)
		modern(env)
		local function raise() error("no player Brannoc-Sedgewick in D:\\Data\\Pemberton\\WTF\\Account\\GRIMWALD") end
		local realName, realFullName = env.UnitName, env.UnitFullName
		env.UnitName = function() return loaded and realName() or "Unknown" end
		env.UnitFullName = function() if loaded then return realFullName() end end
		env.GetRealmName, env.GetGuildInfo, env.GetPlayerLink, env.C_Spell.GetSpellCooldown = raise, raise, raise, raise
		env.GetGuildRosterInfo, env.C_BattleNet.GetFriendAccountInfo, env.GetAutoCompleteRealms = raise, raise, raise
		env.C_UnitAuras.GetAuraDataByIndex, env.RegionalUniqueNamesEnabled = raise, raise
		env.debugstack = raise
		env.secretwrap = nil
		env.UnitHealth = function() return 100 end      -- a client with no secret values
	end)
	Client.fire("PLAYER_LOGIN")
	loaded = true
	Client.fire("PLAYER_ENTERING_WORLD", true, false)
	Client.advance(12)
	local report = m2(C)
	noneOf(report)
	has(line(report, "UnitName: "), "UNKNOWNOBJECT")
	has(line(report, "secret values had"), "[not run]")
	has(line(report, "Safe.IsSecret"), "[not run]")
	has(line(report, "GetRealmName: "), "raised:")
	has(line(report, "names after PLAYER_ENTERING_WORLD"), "nothing came or changed")
	-- with a realm it cannot read, Client does not say the surname; its Names gives it all the same, to be hidden
	has(line(report, "the names given as the manual says"),
		"[passed] module: the names given as the manual says are in no report made in the game: none left, of: name, surname or realm of UnitFullName")
	lacks(report, "[failed] module")
	command(C, "m2 text")
	lacks(Client.box.text, "Quillmane")
end)

it("m2: a name that is left in a report is found, and the line says which kind only", function()
	local C = client()
	install(C, "Zorvah", modern, function(path, source)
		if not path:find("AzerothLib-Client-1.0.lua", 1, true) then return source end
		local out, n = source:gsub("addPlayer%(call%(Unit%a+, \"player\"%)%)", "")
		eq(n, 2)
		return (out:gsub("add%(%(lib%.Surname%(%)%)%)", ""))
	end)
	enterWorld(C, true)
	local report = m2(C)
	noneOf(report)
	has(line(report, "the names given as the manual says"),
		"[failed] module: the names given as the manual says are in no report made in the game: left in the report: "
		.. "second name of UnitName")
	local failed = 0
	for _ in report:gmatch("\n%[failed%] module") do failed = failed + 1 end
	eq(failed, 1)
	command(C, "m2 text")
	has(Client.box.text, "Quillmane", "what the module left is there to be seen, and only there")
end)

it("m2: nothing of it changes the report of M1", function()
	local C = client()
	local ns = install(C, "Zorvah", modern)
	enterWorld(C, true)
	local before = ns.report()
	m2(C)
	eq(ns.report(), before)
	has(before, "== Received from others: 0 message(s), 0 not answered, 0 unreadable")
end)

it("m2: two clients see each other's message as another player's, and M1 counts nothing of it", function()
	local A, B, a, b, pass = pair()
	for _, C in ipairs({ A, B }) do
		C.IsInGuild = function() return true end
	end
	command(B, "m2")
	command(A, "m2")
	pass(5)
	local other = B.Client.box.text
	has(line(other, "another's message on GUILD"), "IsPlayer false")
	has(b.report(), "== Received from others: 0 message(s), 0 not answered, 0 unreadable")
	has(a.report(), "== Received from others: 0 message(s), 0 not answered, 0 unreadable")
	noNames(other)
end)

it("m2: a check that breaks on the client is listed, and the report still comes", function()
	local C = client()
	local ns = install(C, "Zorvah", modern)
	enterWorld(C, true)
	ns.m2.safeChecks = function() error("no player Brannoc in D:/Games/Pemberton") end
	local report = m2(C)
	has(line(report, "the checks of Safe ran to their end"), "[failed] module:")
	has(report, "== Client ==")
	has(line(report, "the names given as the manual says"), "[passed]")
	noneOf(report)
end)

---------------------------------------------------------------------------------------------------------------------
-- One client, its own messages back: /aztest solo and /aztest all
---------------------------------------------------------------------------------------------------------------------
local ME = "Zorvah Quillmane-Testrealm"

-- The server of one client: guild and group messages come back to the sender, a whisper only with opts.whisper.
-- opts.silent: nothing comes back. opts.damage(prefix, text) -> text | nil. opts.group: the player is in a party.
local function solo(opts)
	opts = opts or {}
	local C = client()
	local ns = install(C, "Zorvah", function(E)
		E.IsInGuild = function() return opts.noGuild ~= true end
		E.IsInGroup = function(category) return opts.group == true and category == nil end
		E.IsInRaid = function() return false end
		E.GetGuildInfo = function() return "Ashen Tidewardens" end
		if opts.setup then opts.setup(E) end
	end)
	local me = opts.me or ME
	local send = C.C_ChatInfo.SendAddonMessage
	C.C_ChatInfo.SendAddonMessage = function(prefix, text, dist, target)
		text = text:sub(1, 255)
		local code = send(prefix, text, dist, target)
		if code ~= 0 then return code end
		local echo = table.remove(C.Client.inbox)
		if opts.silent or (dist == "WHISPER" and not (opts.whisper and target == me)) then return 0 end
		if opts.damage then text = opts.damage(prefix, text) end
		if text then
			echo[2], echo[4] = text, me
			table.insert(C.Client.inbox, echo)
		end
		return 0
	end
	return C, ns
end

local function noSoloNames(text)
	for _, name in ipairs({ "Zorvah", "Quillmane", "Tidewardens", "Testrealm" }) do lacks(text, name) end
end

local function said(C) return table.concat(C.Client.printed, "\n") end

local function lines(text, status)
	local n = 0
	for _ in text:gmatch("\n%[" .. status .. "%]") do n = n + 1 end
	return n
end

local function section(report)
	local from = report:find("== One client", 1, true)
	local to = report:find("== With a second player", 1, true) or report:find("== Long messages sent by this client ==", 1, true)
	return report:sub(from, to - 1)
end

local function prefixes(C)
	local out = {}
	for _, m in ipairs(C.Client.sent) do out[m.prefix] = (out[m.prefix] or 0) + 1 end
	return out
end

it("solo: from one command to the end, its own messages back, Comm and AceComm apart", function()
	local C, ns = solo({ whisper = true })
	command(C, "solo")
	Client.advance(30)
	has(ns.report(), "== One client, its own messages back (still running)")
	eq(Client.box, nil, "no window while it runs")
	Client.advance(170)
	has(said(C), "one client: finished in ")
	local seconds = tonumber(said(C):match("finished in (%d+) s"))
	eq(seconds >= 137 and seconds < 185, true, "seconds: " .. seconds)
	local report = Client.box.text
	eq(report, ns.report(), "the window opens by itself with the report")
	local own = section(report)
	eq(lines(own, "failed"), 0, "failed lines:\n" .. own)
	eq(lines(own, "not run"), 0, "not run lines:\n" .. own)
	has(own, ", 0 failed, 0 not run ==")
	has(own, "the client gives a sender its own guild messages back: yes (6 of 6 pieces)")
	for _, sentAs in ipairs({ "1 KB ALERT to GUILD, sent with Comm", "5 KB NORMAL to GUILD, sent with Comm",
		"20 KB BULK to GUILD, sent with Comm", "10 KB BULK, with the next to GUILD, sent with Comm",
		"5 KB ALERT, with the one before to GUILD, sent with Comm", "1 KB ALERT to GUILD, sent with AceComm",
		"5 KB NORMAL to GUILD, sent with AceComm", "20 KB BULK to GUILD, sent with AceComm",
		"the replacement to GUILD, sent with Comm" }) do
		for _, reader in ipairs({ "Comm", "AceComm" }) do
			has(line(own, sentAs .. ", read by " .. reader .. ":"), "[passed]")
		end
	end
	has(line(own, "20 KB BULK to GUILD, sent with Comm, read by AceComm"), "20480 bytes, checksum right")
	has(line(own, "20 KB BULK to GUILD, sent with AceComm, read by Comm"), "20480 bytes, checksum right")
	has(line(own, "replaced while it waits"), "result replaced, nothing came")
	has(line(own, "cancelled while it waits"), "result cancelled, Cancel answered true, nothing came")
	has(line(own, "handed over together (docs/adr/0001)"), "[fact]")
	has(line(own, "handed over together (docs/adr/0001)"), "of 2, Comm read 0 whole, AceComm 0")
	has(line(own, "what the 255 bytes count"), "the prefix is not counted")
	has(line(own, "a whisper to yourself"), "with a space, with a hyphen: it came back")
	has(line(own, "your group"), "you were in none")
	has(line(own, "forgotten after the 120 s"), "unfinished now 0, expired 1, after 3 of 3 pieces sent")
	has(line(own, "no copy of it is left in AceComm"), "[passed]")
	has(line(own, "1 KB NORMAL to GUILD, sent with Comm, read by Comm"), "[passed]")
	has(own, "your own name as sender, as the event gives it: with a space, with a hyphen")
	has(own, "results seen when sending: 0 (Success)")
	noSoloNames(report)

	local sent = prefixes(C)
	eq(sent.AzLibTest, nil, "nothing on the prefix of the checks with two clients")
	eq(sent.AzLibHalf <= 3 + 5, true, "three pieces and one short message")
	has(report, "== With a second player (optional): nothing sent to one, nothing received ==")
	lacks(report, "/aztest send, two or queue")
	for i = 1, 9 do has(said(C), ("step %d of 9:"):format(i)) end
	local n = #Client.sent
	Client.advance(600)
	eq(#Client.sent, n, "nothing more after the end")
end)

it("solo: with a limit on each prefix it takes as long as in the game, and AceComm's two messages arrive too", function()
	local C, ns = solo({ whisper = true })
	Client.perPrefix = true
	command(C, "solo")
	Client.advance(600)
	local seconds = tonumber(said(C):match("finished in (%d+) s"))
	eq(seconds >= 340 and seconds <= 380, true, "seconds (the game took 360): " .. tostring(seconds))
	local own = section(ns.report())
	eq(lines(own, "failed"), 0, own)
	has(line(own, "handed over together (docs/adr/0001)"), "of 2, Comm read 2 whole, AceComm 2")
	has(line(own, "Comm counters of this check"), "sent 8, refused 0, waited 6, replaced 1, cancelled 1; received 19, "
		.. "unfinished now 0, expired 0, crossed 0, orphans 0")
end)

it("solo: a whisper to oneself that never comes back is a fact, and a group only when there is one", function()
	local C, ns = solo({ group = true })
	command(C, "solo")
	Client.advance(220)
	local own = section(ns.report())
	eq(lines(own, "failed"), 0, own)
	has(line(own, "a whisper to yourself"), "[fact]")
	has(line(own, "a whisper to yourself"), "nothing came back; the client answered 0 (Success)")
	has(line(own, "5 KB NORMAL to PARTY, sent with Comm, read by Comm"), "[passed]")
end)

it("solo: no echo, it gives up after ten seconds with a clear line", function()
	local C, ns = solo({ silent = true })
	command(C, "solo")
	Client.advance(15)
	has(said(C), "one client: gave up, no message came back in 10 s")
	local own = section(Client.box.text)
	has(own, "(gave up): 0 passed, 1 failed")
	has(line(own, "its own guild messages back"), "[failed]")
	Client.advance(300)
	eq(#Client.sent, 6, "the six short pieces and nothing else")
	noSoloNames(ns.report())
end)

it("solo: a client that refuses every piece is still waited for, and the codes are in the report", function()
	local C, ns = solo()
	C.C_ChatInfo.SendAddonMessage = function() return 3 end
	command(C, "solo")
	Client.advance(5)
	lacks(said(C), "gave up")
	Client.advance(10)
	has(said(C), "one client: gave up, no message came back in 10 s")
	has(line(section(ns.report()), "results seen when sending"), "3")
end)

it("solo: with no guild it sends nothing and says why", function()
	local C, ns = solo({ noGuild = true })
	command(C, "solo")
	has(said(C), "one client: gave up, you are in no guild")
	Client.advance(300)
	eq(#Client.sent, 0)
	local own = section(ns.report())
	has(line(own, "its own guild messages back"), "[not run]")
	has(own, "0 passed, 0 failed, 1 not run")
end)

it("solo: a damaged message is found by both libraries", function()
	local pieces = 0
	local C, ns = solo({ damage = function(prefix, text)
		if prefix ~= "AzLibSolo" or text:byte(1) ~= 2 then return text end
		pieces = pieces + 1
		if pieces == 1 then return text:sub(1, 100) .. "!" .. text:sub(102) end   -- in the 1 KB message
		if pieces == 5 then return nil end                                       -- in the 5 KB one
		return text
	end })
	command(C, "solo")
	Client.advance(220)
	local own = section(ns.report())
	for _, reader in ipairs({ "Comm", "AceComm" }) do
		local first = line(own, "1 KB ALERT to GUILD, sent with Comm, read by " .. reader .. ":")
		has(first, "[failed]")
		has(first, "DAMAGED")
		has(line(own, "5 KB NORMAL to GUILD, sent with Comm, read by " .. reader .. ":"), "[failed]")
		has(line(own, "20 KB BULK to GUILD, sent with Comm, read by " .. reader .. ":"), "[passed]")
	end
end)

it("solo: a message that is not forgotten is found", function()
	local C, ns = solo()
	C.LibStub("AzerothLib-Comm-1.0").SWEEP = 500
	command(C, "solo")
	Client.advance(720)
	has(line(section(ns.report()), "forgotten after the 120 s"), "[failed]")
end)

it("solo: a /reload in the middle raises nothing, and the next start begins again", function()
	local C = solo()
	command(C, "solo")
	Client.advance(15)      -- ChatThrottleLib goes slowly in the first seconds after the start
	local coming = {}
	for _, m in ipairs(C.Client.sent) do coming[#coming + 1] = m end
	eq(#coming > 10, true, "a long message was leaving")

	local B = newClient()                       -- the client after the /reload: nothing is saved
	local ns = install(B, "Zorvah", function(E) E.IsInGuild = function() return true end end)
	for _, m in ipairs(coming) do B.Client.hear(m.prefix, m.text, m.dist, ME) end
	B.Client.advance(5)
	eq(B.Client.errors[1], nil)
	lacks(ns.report(), "== One client")
	command(B, "solo")
	for _, m in ipairs(coming) do B.Client.hear(m.prefix, m.text, m.dist, ME) end   -- also late, during the new run
	B.Client.advance(30)
	eq(B.Client.errors[1], nil)
end)

it("solo: the commands for two clients do as before, and reset forgets the check with one", function()
	local C, ns = solo()
	command(C, "solo")
	command(C, "solo")
	has(said(C), "already running")
	Client.advance(220)
	command(C, "reset")
	lacks(ns.report(), "== One client")
	has(ns.report(), "== Received from others: 0 message(s)")
	has(ns.report(), "/aztest send, two or queue")
end)

it("all: one command, the checks of M1, M2 and the messages, a fight meanwhile, one report", function()
	local C, ns = solo({ whisper = true })
	C.UnitName = function() return "Zorvah" end
	command(C, "all")
	Client.advance(20)
	has(said(C), "now the messages")
	fight(C)
	has(said(C), "the checks of a fight are recorded")
	eq(Client.box and Client.box.text, nil, "no window before the end")
	Client.advance(200)
	local report = Client.box.text
	local n = lineCount(ns)
	has(report, "== Checks of this client: " .. (n + 7) .. " passed, 0 failed, 0 not run ==")
	has(report, "== One client, its own messages back:")
	has(report, ", part M2 (Safe, Client, Report)")
	has(report, "Asked 3 time(s)")      -- at the start, in the fight, and after it
	has(line(report, "a refused protected call is"), "state ")
	has(report, "PLAYER_REGEN_DISABLED")
	has(said(C), "one client: finished")
	noSoloNames(report:gsub("Testrealm", ""))
	Client.box.text = nil
	command(C, "all report")
	has(Client.box.text, "== One client, its own messages back:")
end)

it("all: with no fight yet, the window waits for the first one to end", function()
	local C = solo()
	command(C, "all report")
	has(said(C), "type /aztest all first")
	command(C, "all")
	command(C, "all")
	has(said(C), "already running")
	Client.advance(220)
	has(said(C), "except the fight")
	eq(Client.box and Client.box.text, nil)
	Client.fire("PLAYER_REGEN_DISABLED")     -- a fight of a few seconds
	Client.lockdown = true
	Client.advance(4)
	Client.lockdown = false
	Client.fire("PLAYER_REGEN_ENABLED")
	Client.advance(8)     -- two seconds, then /aztest m2 once more
	has(Client.box.text, "== One client, its own messages back:")
	has(line(Client.box.text, "a refused protected call is"), "state ")
end)

it("all: not typed in a fight, and the window never opens during one", function()
	local C = solo()
	Client.lockdown = true
	command(C, "all")
	has(said(C), "out of combat")
	eq(#Client.sent, 0)
	Client.lockdown = false
	command(C, "solo")
	Client.lockdown = true
	Client.advance(220)
	has(said(C), "one client: finished")
	eq(Client.box, nil, "no window in a fight")
	Client.lockdown = false
	Client.fire("PLAYER_REGEN_ENABLED")
	Client.advance(2)
	has(Client.box.text, "== One client")
end)

it("all: a fight that is on when the checks of M2 are due only makes them wait", function()
	local C = solo()
	command(C, "all")
	Client.advance(1)
	Client.fire("PLAYER_REGEN_DISABLED")
	Client.lockdown = true
	Client.advance(10)
	has(said(C), "the checks of a fight are recorded")
	lacks(said(C), "now the messages")
	Client.lockdown = false
	Client.fire("PLAYER_REGEN_ENABLED")
	Client.advance(230)
	has(said(C), "now the messages")
	has(Client.box.text, "== One client, its own messages back:")
	has(Client.box.text, ", part M2 (Safe, Client, Report)")
end)

it("all: after a login, every module line of M2 passes with this one command, as with /aztest m2 by hand", function()
	local C = solo({ setup = modern, me = "Zorvah Quillmane", whisper = true })
	enterWorld(C, true)
	command(C, "all")
	Client.advance(8)
	Client.fire("PLAYER_REGEN_DISABLED")
	Client.lockdown = true
	Client.fire("ADDON_RESTRICTION_STATE_CHANGED", 0, 2)
	Client.advance(4)
	Client.lockdown = false
	Client.fire("PLAYER_REGEN_ENABLED")
	Client.advance(220)
	local report = Client.box.text
	has(report, "== Module checks: 23 passed, 0 failed, 0 not run ==")
	has(line(report, "a refused protected call"), "[passed]")
	has(line(report, "sender: own message on GUILD"), "[fact]")
	eq(lines(section(report), "failed"), 0, section(report))
end)

---------------------------------------------------------------------------------------------------------------------
-- The window and the saved reports
---------------------------------------------------------------------------------------------------------------------
local function doubled(text) return (text:gsub("|", "||")) end

it("window: a report with codes of the client is shown with the sign doubled, and saved as it is", function()
	local C = client()
	install(C, "Zorvah", modern)
	enterWorld(C, true)
	m2(C)
	local saved = C.AzerothLibTestDB.m2.last
	has(saved.text, "a link to a player: |Hplayer:Aaaaaa|h[Aaaaaa]|h")
	eq(Client.box.text, doubled(saved.text))
	has(Client.box.text, "||Hplayer:Aaaaaa||h[Aaaaaa]||h")
	eq(Client.box.setWhileShown, false, "the box holds its text before the window is shown")
	eq(Client.window.shown, true)
	eq(saved.build, "1.60.1 70170 16001")
	eq(saved.seconds > 0 and saved.seconds < 60, true, "seconds since the load: " .. saved.seconds)
end)

it("window: the chat says the report is ready, with its counts and bytes", function()
	local C = client()
	local ns = install(C, "Zorvah")
	command(C, "check")
	Client.advance(5)
	local text = C.AzerothLibTestDB.check.last.text
	eq(text, ns.report())
	-- seven lines of a fight that has not happened, and two of the checks with two clients
	has(said(C), ("report ready: %d passed, 0 failed, %d not run, %d bytes; saved at the next /reload")
		:format(lineCount(ns), 9, #text))
	lacks(said(C), "the window holds")
	lacks(said(C), "the window failed")
end)

it("window: each command saves under its own key, the latest and the one before", function()
	local C, ns = solo()
	command(C, "check")
	Client.advance(5)
	local first = C.AzerothLibTestDB.check.last
	eq(C.AzerothLibTestDB.check.before, nil)
	command(C, "report")
	Client.advance(1)
	eq(C.AzerothLibTestDB.report.last.text, ns.report())
	command(C, "solo")
	Client.advance(220)
	has(C.AzerothLibTestDB.solo.last.text, "== One client, its own messages back:")
	command(C, "check")
	Client.advance(5)
	eq(C.AzerothLibTestDB.check.before, first)
	local second = C.AzerothLibTestDB.check.last
	ns.publish("check", second.text)        -- the same text once more keeps the one before
	eq(C.AzerothLibTestDB.check.before, first)
	eq(C.AzerothLibTestDB.all, nil)
	noSoloNames(C.AzerothLibTestDB.solo.last.text)
end)

it("window: /aztest all saves both parts, and nothing of /aztest m2 text is saved", function()
	local C = solo({ setup = modern, me = "Zorvah Quillmane" })
	enterWorld(C, true)
	command(C, "all")
	Client.advance(8)
	Client.fire("PLAYER_REGEN_DISABLED")
	Client.lockdown = true
	Client.advance(4)
	Client.lockdown = false
	Client.fire("PLAYER_REGEN_ENABLED")
	Client.advance(220)
	local saved = C.AzerothLibTestDB.all.last
	has(saved.text, "== One client, its own messages back:")
	has(saved.text, ", part M2 (Safe, Client, Report)")
	eq(Client.box.text, doubled(saved.text))
	eq(C.AzerothLibTestDB.m2, nil, "a step of all is saved with all")

	local function everything(value, out)
		if type(value) == "table" then
			for key, v in pairs(value) do out[#out + 1] = tostring(key) everything(v, out) end
		else out[#out + 1] = tostring(value) end
		return out
	end
	local before = table.concat(everything(C.AzerothLibTestDB, {}), "\n")
	command(C, "m2 text")
	has(Client.box.text, "Ysolde")
	local after = table.concat(everything(C.AzerothLibTestDB, {}), "\n")
	eq(after, before, "the saved variable did not change")
	for _, name in ipairs({ "Zorvah", "Quillmane", "Ysolde", "Tidewardens", "Brannoc", "Grimwald", "Pemberton" }) do
		lacks(after, name)
	end
end)

it("window: a damaged saved variable is written anew, and what is good in it is kept", function()
	local C = client()
	local ns = install(C, "Zorvah")
	local old = { text = "an earlier report" }
	for _, damaged in ipairs({ "text", 5, true, { report = "text" }, { report = { last = "text", before = 5 } },
		{ report = { last = { text = 5 }, before = { seconds = 1 } } } }) do
		C.AzerothLibTestDB = damaged
		command(C, "report")
		eq(C.AzerothLibTestDB.report.last.text, ns.report())
		eq(C.AzerothLibTestDB.report.before, nil)
	end
	C.AzerothLibTestDB = { report = { last = { text = 5 }, before = old }, m2 = "kept as it is" }
	command(C, "report")
	eq(C.AzerothLibTestDB.report.before, old)
	eq(C.AzerothLibTestDB.m2, "kept as it is")
	eq(Client.errors[1], nil)
end)

it("window: what the box holds a frame later is saved with the report, and said when it is not the text", function()
	local C = client()
	local ns = install(C, "Zorvah")
	command(C, "report")
	local entry = C.AzerothLibTestDB.report.last
	eq(entry.window, nil, "a frame has not passed yet")
	Client.advance(1)
	local n = #entry.text
	eq(entry.window, ("given %d bytes; the box holds %d, %d letters, 630 x 3000, visible true; the scroll frame ? x ?; "
		.. "the window visible ?"):format(n, n, n))
	lacks(said(C), "the window holds")

	Client.box.GetText = function(self) return self.text:sub(1, 100) end
	command(C, "report")
	Client.advance(1)
	has(said(C), ("the window holds 100 bytes of %d: do not copy it, the saved report is whole"):format(n))
	has(C.AzerothLibTestDB.report.last.window, "the box holds 100, ")

	Client.box.SetText = function() error("no text for this box") end
	C.AzerothLibTestDB = nil
	command(C, "report")
	has(said(C), "an error of the test addon, kept in the saved reports: the window: ")
	eq(C.AzerothLibTestDB.report.last.text, ns.report())
	has(C.AzerothLibTestDB.errors[1].text, "no text for this box")
	eq(Client.errors[1], nil, "nothing reaches the game")
end)

it("errors: what the addon's own code raises is caught, said once, kept without names, and in the reports", function()
	local C = client()
	local ns = install(C, "Zorvah")
	local handler = C.geterrorhandler
	for _ = 1, 2 do ns.later(0, function() error("Zorvah of Testrealm broke\nit") end) end
	Client.advance(1)
	eq(Client.errors[1], nil, "nothing reaches the game")
	eq(C.geterrorhandler, handler, "the handler of the game is not replaced")
	local saved = C.AzerothLibTestDB.errors
	eq(#saved, 1)
	eq(saved[1].times, 2)
	eq(saved[1].build, "1.60.1 70170 16001")
	has(saved[1].text, "a timer: ")
	has(saved[1].text, "<name> of <name> broke it")
	lacks(saved[1].text, "Zorvah")
	lacks(saved[1].text, "Testrealm")
	lacks(saved[1].text, "\n")
	local chat = 0
	for _, text in ipairs(Client.printed) do
		if text:find("an error of the test addon", 1, true) then chat = chat + 1 end
	end
	eq(chat, 1, "one line in the chat")

	command(C, "report")
	local report = C.AzerothLibTestDB.report.last.text
	has(report, "== Errors of the test addon: 1 ==")
	has(line(report, "test addon: a timer"), "(2 time(s))")
	has(said(C), "report ready: 0 passed, 1 failed")
end)

it("errors: a command, an event and a message that raise are caught; the list saved is a short one", function()
	local C, ns = solo()
	ns.report = function() error("no report today") end
	command(C, "report")
	has(said(C), "kept in the saved reports: /aztest report: ")
	command(C, "check")
	ns.runChecks = function() error("no checks today") end
	command(C, "check")
	has(said(C), "kept in the saved reports: /aztest check: ")

	ns.parse = function() error("cannot parse") end
	Client.hear("AzLibTest", "D:1:1:1:1:x", "GUILD", "Brannoc-Testrealm")
	Client.advance(1)
	has(said(C), "cannot parse")
	eq(Client.errors[1], nil)

	C.AzerothLibTestDB.errors = {}
	for i = 1, 25 do C.AzerothLibTestDB.errors[i] = { text = "old " .. i } end
	ns.later(0, function() error("one more") end)
	Client.advance(1)
	eq(#C.AzerothLibTestDB.errors, 20)
	has(C.AzerothLibTestDB.errors[20].text, "one more")
end)

it("errors: a step of solo that raises does not stop the run", function()
	local C, ns = solo()
	command(C, "solo")
	local body, failed = ns.body, false
	ns.body = function(...)
		if not failed then failed = true error("no body") end
		return body(...)
	end
	Client.advance(900)     -- the step that lost a message waits its whole time
	has(said(C), "one client: finished in ")
	has(said(C), "a step of the check with one client: ")
end)

it("errors: a part of the report of all that cannot be made does not take the other with it", function()
	local C, ns = solo()
	ns.report = function() error("no first part") end
	command(C, "all")
	Client.advance(8)
	fight(C)
	Client.advance(220)
	local saved = C.AzerothLibTestDB.all.last.text
	has(saved, "[failed] a part of the report could not be made")
	has(saved, ", part M2 (Safe, Client, Report)")
	has(saved, "no first part")
end)

it("window: no secret line, secret text, control byte or broken character gets through", function()
	local C = client()
	local secret
	local ns = install(C, "Zorvah", function(E) secret = withSecrets(E) end)
	local hidden = secret("string")
	eq(ns.join({ "one", hidden, "three" }), "one\n[a secret line is left out]\nthree")
	ns.publish("report", hidden)
	eq(C.AzerothLibTestDB.report.last.text, "[this report is secret and cannot be shown]")
	eq(Client.box.text, "[this report is secret and cannot be shown]")
	ns.publish("report", "a\0b\1c\tdA \195\168 \195 \168 \226\130\172 \226\130 |")
	eq(C.AzerothLibTestDB.report.last.text, "a?b?c\tdA \195\168 ? ? \226\130\172 ?? |")
end)

---------------------------------------------------------------------------------------------------------------------
-- /aztest session: checks over several starts. The files are written and read as text, as the client does
---------------------------------------------------------------------------------------------------------------------
-- The variables the TOC declares: what it forgets is not saved, here as in the game.
local function declared(field)
	local names = readFile(FOLDER .. "AzerothLibTest.toc"):match("\n## " .. field .. ": ([^\r\n]+)")
	local out = {}
	for name in names:gmatch("[%w_]+") do out[#out + 1] = name end
	return out
end

-- A value as the client may write it: functions and userdata (the secrets of this mock) are left out, a table inside
-- itself too, and a table met twice is written twice. nil: nothing is written.
local function written(value, infinite, inside)
	local kind = type(value)
	if kind == "string" then return ("%q"):format(value) end
	if kind == "boolean" then return tostring(value) end
	if kind == "number" then
		if value ~= value then return "nan" end      -- a global that is not there
		if value == math.huge or value == -math.huge then return infinite end
		return ("%.17g"):format(value)
	end
	if kind ~= "table" or inside[value] then return nil end
	inside[value] = true
	local out = {}
	for k, v in next, value do
		local text = written(v, infinite, inside)
		if text then out[#out + 1] = "[" .. written(k, infinite, inside) .. "] = " .. text .. "," end
	end
	inside[value] = nil
	return "{\n" .. table.concat(out, "\n") .. "\n}"
end

-- The example addon, which the client loads before the test addon: their names are in that order.
local function example(C, edit)
	C.date = function() return "2026-12-27" end
	C.GetRealZoneText = function() return "Testvale" end
	C.C_AddOns = { GetAddOnMetadata = function() return "1.0.0" end }
	C.LibStub, C.ChatThrottleLib = nil, nil
	local ns = {}
	for _, path in ipairs(loadOrder("AzerothLibExample.toc", EXAMPLE)) do
		local source = readFile(path)
		if edit then source = edit(path, source) end
		setfenv(assert(loadstring(source, "@" .. path)), C)("AzerothLibExample", ns)
	end
	C.exampleNs = ns
end

-- A computer with the two files of the test addon. pc.start(how) starts a client and the player waits; pc.stop() closes it
-- in the normal way. opts: example = true for the example addon too, setup(E), edit(path, source), infinite = what the client writes for an infinite number,
-- records = of the large data, members = of the invented guild of M4Texts.
local function computer(opts)
	opts = opts or {}
	local pc = { files = { SavedVariables = "", SavedVariablesPerCharacter = "" }, starts = 0, errors = {}, chat = {} }
	function pc.start(how, seconds)
		local C = newClient()
		pc.C, pc.starts = C, pc.starts + 1
		pc.ns = install(C, "Zorvah", function(E)
			modern(E)
			E.loadEncoding()
			E.loadIntl()
			E.time = function() return 1000 * pc.starts end
			-- a clock that goes with the time of the client, and a little at each look
			local looks = 0
			E.debugprofilestop = function() looks = looks + 1 return E.Client.time * 1000 + looks / 1000 end
			if opts.setup then opts.setup(E, pc) end
			if opts.example then example(E, opts.edit) end
		end, opts.edit)
		pc.ns.storeRecords, pc.ns.jobsUnits = opts.records or 20, opts.units or 8
		pc.ns.textsMembers = opts.members
		pc.readable = {}
		for field, text in pairs(pc.files) do
			local chunk = loadstring(text)      -- nil: a file that cannot be read
			pc.readable[field] = chunk ~= nil and pcall(setfenv(chunk, C))
		end
		C.Client.fire("ADDON_LOADED", "AnotherAddon")
		if opts.example then C.Client.fire("ADDON_LOADED", "AzerothLibExample") end
		C.Client.fire("ADDON_LOADED", "AzerothLibTest")
		C.Client.fire("PLAYER_LOGIN")
		C.Client.fire("PLAYER_ENTERING_WORLD", how == "login", how == "reload")
		C.Client.advance(seconds or 12)
	end
	function pc.kill()
		for _, err in ipairs(pc.C.Client.errors) do pc.errors[#pc.errors + 1] = err end
		for _, text in ipairs(pc.C.Client.printed) do pc.chat[#pc.chat + 1] = text end
		pc.C = nil
	end
	function pc.stop()
		local C = pc.C
		C.Client.fire("PLAYER_LOGOUT")
		if not opts.noUnloading then C.Client.fire("ADDONS_UNLOADING", false) end
		for field in pairs(pc.files) do
			local out = {}
			local names = declared(field)
			if opts.example and field == "SavedVariables" then names[#names + 1] = "AzerothLibExampleDB" end
			for _, name in ipairs(names) do
				local text = written(C[name], opts.infinite or "inf", {})
				if text then out[#out + 1] = name .. " = " .. text end
			end
			pc.files[field] = table.concat(out, "\n") .. "\n"
		end
		pc.kill()
	end
	-- the latest line "NEXT: ..." of the chat of this start
	function pc.next()
		local list = pc.C.Client.printed
		for i = #list, 1, -1 do
			local text = list[i]:match("NEXT: (.*)$")
			if text then return text end
		end
		error("no line NEXT\n" .. table.concat(list, "\n"), 2)
	end
	-- does what NEXT says until the checks are finished; hows gets the starts, such as "reload login"
	function pc.follow(first)
		local hows = {}
		while not said(pc.C):find("the checks are finished", 1, true) do
			assert(#hows < 12, "it never ends")
			local text = pc.next()
			local how = table.remove(first or {}, 1) or (text == "type /reload" and "reload")
				or (text:find("^log out to the list of characters") and "login")
			assert(how, "what is this? " .. text)
			hows[#hows + 1] = how
			pc.stop()
			pc.start(how)
		end
		return table.concat(hows, " ")
	end
	-- the report as it is on the disk after the last exit
	function pc.saved(key)
		local E = {}
		setfenv(assert(loadstring(pc.files.SavedVariables)), E)()
		return E.AzerothLibTestDB[key or "session"].last.text, E
	end
	return pc
end

-- The whole session as the owner plays it: one command, then what NEXT says, then the game is closed.
local function wholeSession(opts, first)
	local pc = computer(opts)
	pc.start("login")
	command(pc.C, "session")
	pc.C.Client.advance(16)
	pc.hows = pc.follow(first)
	pc.stop()
	pc.report = pc.saved()
	return pc
end

local function failures(report)
	local out = {}
	for found in report:gmatch("[^\n]+") do
		if found:find("^%[failed%]") then out[#out + 1] = found end
	end
	return table.concat(out, "\n")
end

-- The only errors that reach the game are those raised on purpose.
local function onPurpose(pc, n)
	eq(#pc.errors, n, table.concat(pc.errors, "\n"))
	for _, err in ipairs(pc.errors) do has(err, "on purpose") end
end

it("session: one command and what NEXT says, over the files, and every check of Store has its line", function()
	local pc = wholeSession({ records = 26000 })
	local report = pc.report
	eq(pc.hows, "reload reload login reload")
	eq(failures(report), "")
	eq(lines(report, "not run"), 1, report)
	has(line(report, "written again after one that could not be read"), "every file could be read")
	has(report, "== Module checks: 39 passed, 0 failed, 0 not run ==")
	has(report, "checks over several starts: session")
	for _, part in ipairs({ "ADDON_LOADED, account, after a /reload", "ADDON_LOADED, account, after a login",
		"ADDON_LOADED, character, after a /reload", "ADDON_LOADED, character, after a login" }) do
		has(line(report, part), "[passed] client:")
	end
	has(line(report, "while the files of the addon run"), "account nil, character nil")
	has(line(report, "PLAYER_LOGOUT is saved, after a login"), ": yes")
	has(line(report, "ADDONS_UNLOADING is saved, after a /reload"), ": yes")
	has(line(report, "what comes back of 1/3"), "the same number")
	has(line(report, "a new line, quotes"), "the same text")
	has(line(report, "one table met twice"), "two tables")
	has(line(report, "a function"), "nothing")
	has(line(report, "a table inside itself"), "a table, and in it nothing")
	has(line(report, "a secret number"), "nothing")
	has(line(report, "time to copy 182,000"), " ms")
	has(line(report, "time to migrate 182,000"), " ms")
	noneOf(report)
	onPurpose(pc, 2)
	-- nothing of the invented data stays in the files, and no name goes in them
	local _, E = pc.saved()
	for name in pairs(E) do eq(name, "AzerothLibTestDB") end
	eq(pc.files.SavedVariablesPerCharacter:gsub("%s", ""), "")
	noneOf(pc.files.SavedVariables)
	-- a later start goes on with nothing
	pc.start("login")
	lacks(said(pc.C), "NEXT")
	command(pc.C, "session report")
	eq((pc.C.Client.box.text:gsub("||", "|")), report)
end)

it("session: another order of starts only takes the starts that are missing", function()
	local pc = wholeSession(nil, { "login", "login" })
	eq(pc.hows, "login login reload reload")
	eq(failures(pc.report), "")
	eq(wholeSession(nil, { "login" }).hows, "login reload login reload")
end)

it("session: a client that does not say how it started is taken at its word", function()
	local pc = wholeSession({ setup = function(E)
		local fire = E.Client.fire
		E.Client.fire = function(event, ...)
			if event == "PLAYER_ENTERING_WORLD" then return fire(event) end
			return fire(event, ...)
		end
	end })
	eq(pc.hows, "reload reload login reload")
	eq(failures(pc.report), "")
end)

it("session: an infinite number that spoils the file of the character is found, and harms no other check", function()
	local pc = wholeSession({ infinite = "1.#INF" })
	eq(pc.hows, "reload reload login reload reload reload reload reload")
	local report = pc.report
	eq(failures(report), "")
	has(report, "== Module checks: 39 passed, 0 failed, 0 not run ==")
	has(line(report, "a file with all of these together"), "no: the variable was not there, another one of the same file was not there either")
	has(line(report, "an infinite number:"), "THE FILE COULD NOT BE READ")
	has(line(report, "an infinite number below 0"), "THE FILE COULD NOT BE READ")
	has(line(report, "NaN"), "nothing")
	has(line(report, "what comes back of 1/3"), "the same number")
	has(line(report, "written again after one that could not be read"), ": yes")
	eq(lines(report, "not run"), 0)
	eq(pc.files.SavedVariablesPerCharacter:gsub("%s", ""), "", "the file is clean at the end")
end)

it("session: a client without secrets, ADDONS_UNLOADING, AceDB and a clock says what was not run, and why", function()
	local pc = wholeSession({ noUnloading = true, setup = function(E)
		E.secretwrap, E.debugprofilestop = nil, nil
		E.UnitHealth = function() return 100 end
		E.UnitFactionGroup = function() error("no faction for Pemberton") end
		local create = E.CreateFrame
		E.CreateFrame = function(...)
			local frame = create(...)
			local register = frame.RegisterEvent
			function frame:RegisterEvent(event)
				if event == "ADDONS_UNLOADING" then error("unknown event") end
				return register(self, event)
			end
			return frame
		end
	end })
	local report = pc.report
	eq(failures(report), "")
	has(line(report, "a secret number"), "[not run] client: what comes back of a secret number: this client gives no such value")
	has(line(report, "ADDONS_UNLOADING is saved, after a login"), "this client does not know the event")
	has(line(report, "time to copy"), "this client has no debugprofilestop")
	has(line(report, "AceDB reads newer data"), "[not run]")
	has(line(report, "with AceDB used it, after a /reload"), "[not run]")
	has(line(report, "with AceDB used it, after a login"), "AceDB-3.0 does not open here")
	has(report, "== Module checks: 29 passed, 0 failed, 10 not run ==")
	noneOf(report)
end)

-- Each defect, put in Store on purpose: a text of the module, what stands in its place, and a check that must fail
local DEFECTS = {
	{ "newer data is not copied", 'if store.readOnly then store.data = isTable and copy(saved, nil, "", {}) or {} end',
		"if store.readOnly then store.data = saved end", "newer data is as it was after an older version used it, account, after a /reload" },
	{ "newer data is taken for data of today", 'elseif from > schema then\n\t\t\tstore.readOnly = "newer"',
		"elseif from > schema then\n\t\t\tstore.data = saved", "an older version gets newer data as a copy, read-only, character" },
	{ "the steps work on the saved table", 'local data = copy(saved, nil, "", {})\n\tstore.data = data',
		"local data = saved\n\tstore.data = data", "the old data is as it was after a step that raised" },
	{ "a failure is not told", 'store.readOnly = "failed"', "store.readOnly = nil", "a step that raises makes the data read-only" },
	{ "the number is not written", "\twriteNumber(store, field, schema)\n\t-- a copy goes",
		"\t-- a copy goes", "data of schema 1 is brought to 2, account" },
	{ "all the steps run each time", "for n = from + 1, schema do", "for n = 1, schema do", "data of schema 1 is brought to 2, character" },
	{ "the result goes nowhere", "if not replace(saved, result) then", "if false then", "data of schema 1 is brought to 2, account" },
	{ "a first start leaves the global alone", "root[global] = store.data", "", "a first start writes the data and its number, account" },
	{ "Fill writes over what is there", 'if kind == "nil" then\n\t\t\tdata', 'if kind ~= "table" then\n\t\t\tdata', "data of schema 1 is brought to 2, account" },
	{ "SetAside writes in the global", "local data = self.data\n\tlocal list",
		"local data = _G.AzerothLibTestNewer or self.data\n\tlocal list", "newer data is as it was after an older version used it, account, after a login" },
	{ "the wrong path of the number", 'local schema, steps, field, unnumbered = options.schema, options.steps, options.field or "schema"',
		'local schema, steps, field, unnumbered = options.schema, options.steps, "schema"', "AceDB reads newer data in the copy" },
	{ "Open raises", "local root = within", 'error("no memory")\n\tlocal root = within', "a corrected step repairs it at the next start" },
}

it("session: a defect put in Store on purpose is caught by its check, and the session still ends", function()
	local caught = {}
	for _, defect in ipairs(DEFECTS) do
		local pc = wholeSession({ edit = function(path, source)
			if not path:find("AzerothLib-Store-1.0.lua", 1, true) then return source end
			local from, to = source:find(defect[2], 1, true)
			assert(from and not source:find(defect[2], to, true), "not once in the module: " .. defect[1])
			return source:sub(1, from - 1) .. defect[3] .. source:sub(to + 1)
		end })
		local found = line(pc.report, defect[4])
		eq(found:match("^%[(.-)%]"), "failed", defect[1] .. ": " .. found)
		has(found, "expected ", defect[1])
		has(found, "; came ", defect[1])
		noneOf(pc.report)
		noneOf(pc.files.SavedVariables)
		eq(pc.hows, "reload reload login reload", defect[1])
		for failed in failures(pc.report):gmatch("(module: [^:]+):") do caught[failed] = true end
	end
	local n = 0
	for _ in pairs(caught) do n = n + 1 end
	eq(n, 20, "every check of the module failed for one of the defects")
end)

it("session: a client that loses a file is told of, and Store is not blamed", function()
	local pc = computer()
	pc.start("login")
	command(pc.C, "session")
	pc.C.Client.advance(8)
	while not said(pc.C):find("the checks are finished", 1, true) do
		local how = pc.next() == "type /reload" and "reload" or "login"
		pc.stop()
		if how == "login" then pc.files.SavedVariablesPerCharacter = "" end      -- another character
		pc.start(how)
	end
	pc.stop()
	local report = pc.saved()
	has(failures(report), "ADDON_LOADED, character, after a login: expected a table; came nothing")
	eq(lines(report, "failed"), 1)
	has(line(report, "used it, character, after a login"), "[not run]")
	has(line(report, "used it, character, after a login"), "another character?")
	has(line(report, "used it, character, after a /reload"), "[passed]")
end)

it("session: a second command, a reset and a fight", function()
	local pc = computer()
	pc.start("login")
	pc.C.Client.lockdown = true
	command(pc.C, "session")
	has(said(pc.C), "out of combat")
	pc.C.Client.lockdown = false
	command(pc.C, "session report")
	has(said(pc.C), "type /aztest session first")
	command(pc.C, "store")
	pc.C.Client.advance(8)
	command(pc.C, "session")
	has(said(pc.C), "already checking. NEXT: type /reload")
	pc.stop()
	-- a fight that is on at the start: the rest waits for its end
	pc.start("reload", 1)
	pc.C.Client.lockdown = true
	pc.C.Client.advance(10)
	lacks(said(pc.C), "NEXT")
	pc.C.Client.lockdown = false
	pc.C.Client.fire("PLAYER_REGEN_ENABLED")
	pc.C.Client.advance(8)
	eq(pc.next(), "type /reload")
	command(pc.C, "reset")
	pc.stop()
	has(pc.files.SavedVariables, "AzerothLibTestDB")
	lacks(pc.files.SavedVariables, "AzerothLibTestNewer")
	pc.start("reload")
	lacks(said(pc.C), "NEXT")
	command(pc.C, "store")
	pc.C.Client.advance(8)
	eq(pc.follow(), "reload reload login reload")
	pc.stop()
	eq(failures((pc.saved("store"))), "")
end)

it("session: a /reload before the line NEXT takes one start more and gives no wrong result", function()
	for _, early in ipairs({ 0, 1, 3 }) do
		local pc = computer()
		pc.start("login")
		command(pc.C, "session")
		pc.stop()
		for _ = 1, 3 do
			pc.start("reload", early)
			pc.stop()
		end
		pc.start("reload")
		pc.follow()
		pc.stop()
		eq(failures((pc.saved())), "", "after " .. early .. " s")
	end
end)

it("session: asked for at every start, the report shows what is known and the checks go on", function()
	local pc = computer()
	pc.start("login")
	command(pc.C, "session")
	pc.C.Client.advance(8)
	for i, how in ipairs({ "reload", "reload", "login", "reload" }) do
		command(pc.C, "session report")
		has(line(pc.C.Client.box.text, "a first start writes the data and its number, account"), "[passed]")
		eq(lines(pc.C.Client.box.text, "not run") > 1, true, "start " .. i)
		eq(pc.next(), how == "reload" and "type /reload" or "log out to the list of characters (/logout), then come back with the same character")
		pc.stop()
		pc.start(how)
	end
	has(pc.next(), "quit the game")
	pc.stop()
	eq(failures((pc.saved())), "")
end)

it("session: a saved state that is damaged is forgotten", function()
	for _, bad in ipairs({ "5", "{}", '{ name = "session", keys = { "store" }, parts = {} }',
		'{ name = "session", keys = { "store" }, parts = { store = { begun = true, lines = 3 } } }' }) do
		local pc = computer()
		pc.files.SavedVariables = "AzerothLibTestDB = { run = " .. bad .. " }"
		pc.start("login")
		lacks(said(pc.C), "NEXT")
		command(pc.C, "session")
		pc.C.Client.advance(8)
		eq(pc.next(), "type /reload")
		pc.kill()
		onPurpose(pc, 1)
	end
	-- begun, and the rest is missing: the part breaks, says so, and the run ends
	local pc = computer()
	pc.files.SavedVariables = 'AzerothLibTestDB = { run = { name = "session", keys = { "store", "gone" }, parts = { '
		.. 'store = { begun = true, lines = {} }, gone = { lines = {} } } } }'
	pc.start("login")
	pc.stop()
	has(failures((pc.saved())), "the checks of Store ran to their end")
end)

-- The part of Jobs, alone, with its real amount of work and a client whose frames take 1/64 s and the work done in them.
local function jobsAlone(opts)
	opts = opts or {}
	local setup = opts.setup
	opts.units = opts.units or 1600
	opts.setup = function(E, pc)
		local C, looks = E.Client, 0
		E.debugprofilestop = function() looks = looks + 1 return C.time * 1000 + looks / 50 end
		if setup then setup(E, pc) end
	end
	local pc = computer(opts)
	pc.start("login")
	command(pc.C, "jobs")
	pc.C.Client.advance(opts.wait or 40)
	pc.hows = pc.follow()
	pc.stop()
	pc.report = pc.saved("jobs")
	return pc
end

it("jobs: alone it takes one login, and every line has an answer", function()
	local pc = jobsAlone()
	local report = pc.report
	eq(pc.hows, "login")
	eq(failures(report), "")
	has(report, "== Module checks: 7 passed, 0 failed, 0 not run ==")
	eq(lines(report, "not run"), 2, "what only a /reload shows")
	has(line(report, "every unit of the work"), "1600 units, 0 out of order")
	-- the frames of this client last 100 ms: the work in one go comes on top, and in slices the limit
	local function ms(title) return tonumber(line(report, title):match(": (%d+) ms, of %d+ frames")) end
	eq(ms("with 0.4 s of work in one go") >= 500, true, line(report, "with 0.4 s of work in one go"))
	eq(ms("with the same work in slices") <= 110, true, line(report, "with the same work in slices"))
	eq(tonumber(line(report, "the same work in slices"):match("of (%d+) frames")) > 100, true)
	has(line(report, "holds no frame longer"), "0 of ")
	local a, b = line(report, "get the same time"):match(": (%d+) and (%d+) ms")
	eq(math.abs(a - b) < 10 and a - 0 > 300, true, a .. " and " .. b)
	has(line(report, "a yield inside a pcall is told"), ": told")
	has(line(report, "what a yield inside a pcall does"), "attempt to yield across metamethod/C-call boundary")
	has(line(report, "the stack of a job"), "[fact] client:")
	has(line(report, "time of a yield"), "millionths of a second")
	has(line(report, "smallest step of the clock"), "0.0200 ms")
	has(line(report, "begun at ADDON_LOADED"), "40 units")
	has(line(report, "drawn between ADDON_LOADED and PLAYER_ENTERING_WORLD, after a login"), ": 0")
	has(line(report, "the first five frames in the world, after a login"), "100, 1")
	noneOf(report)
	onPurpose(pc, 0)
end)

it("jobs: a stack with names and paths of the computer, and a client where a yield inside a pcall works", function()
	local pc = jobsAlone({ units = 8, setup = function(E)
		E.debugstack = function() return "[Interface/AddOns/AzerothLibTest/M4Jobs.lua]:190: in function <D:/Games/Pemberton/Brannoc.lua:1>" end
		-- as a client with a Lua of its own: the function runs as if there was no pcall
		E.pcall = function(fn, ...)
			if coroutine.running() and debug.getinfo(fn, "S").source:find("M4Jobs", 1, true) then return true, fn(...) end
			return pcall(fn, ...)
		end
	end })
	eq(failures(pc.report), "")
	has(line(pc.report, "a yield inside a pcall is told"), ": it works")
	has(line(pc.report, "what a yield inside a pcall does"), "it gives way")
	has(line(pc.report, "the stack of a job"), "AzerothLibTest/M4Jobs.lua")
	noneOf(pc.report)
end)

it("jobs: a defect put in the module on purpose is caught by its check", function()
	local caught = {}
	for _, defect in ipairs({
		{ "if ms < lib.til and rises(ms) then return end", "if ms then return end", "holds no frame longer" },
		{ "lib.spent = lib.spent + ms", "lib.spent = 0", "holds no frame longer" },
		{ "lib.used[self.name] = used(self) + ms", "lib.used[self.name] = used(self) + (self.name == \"Two1\" and 0 or ms)", "get the same time" },
		{ "job.asked = true", "", "a yield inside a pcall is told" },
		{ "if #lib.busy == 0 then lib.frame:Hide() end", "", "its frame is hidden" },
		{ "if self.onError then", "if false then", "stops no other" },
		{ "lib.frame:Show()\n", "\n", "the checks of Jobs ran to their end" },      -- after its 120 s
	}) do
		local pc = jobsAlone({ units = defect[3]:find("same time") and 1600 or 200, wait = 130, edit = function(path, source)
			if not path:find("AzerothLib-Jobs-1.0.lua", 1, true) then return source end
			local from, to = source:find(defect[1], 1, true)
			assert(from and not source:find(defect[1], to, true), "not once in the module: " .. defect[1])
			return source:sub(1, from - 1) .. defect[2] .. source:sub(to + 1)
		end })
		caught[#caught + 1] = failures(pc.report):find(defect[3], 1, true) and "caught" or defect[1] .. "\n" .. pc.report
	end
	for _, text in ipairs(caught) do eq(text, "caught") end
end)

-- The part of the limit of one addon, alone, with a fight. `short`: seconds of a first fight that ends too early.
local function limitAlone(edit, short)
	local pc = computer({ edit = edit, setup = function(E)
		local C, looks = E.Client, 0
		E.debugprofilestop = function() looks = looks + 1 return C.time * 1000 + looks / 50 end
	end })
	pc.start("login")
	command(pc.C, "limit")
	local C = pc.C.Client
	C.advance(1)
	has(pc.next(), "wait, about ten seconds")
	C.advance(12)
	has(pc.next(), "fight anything")
	local function fight(seconds)
		C.lockdown = true
		C.fire("PLAYER_REGEN_DISABLED")
		C.advance(seconds)
		C.lockdown = false
		C.fire("PLAYER_REGEN_ENABLED")
		C.advance(4)
	end
	if short then
		fight(short)
		has(pc.next(), "too short")
	end
	fight(5)
	has(said(pc.C), "the checks are finished")
	eq(#C.sent, 0)
	return pc, pc.ns.session.report()
end

it("limit: one command and one fight, every line has an answer, and nothing is left behind", function()
	for _, short in ipairs({ false, 1, 2 }) do
		local pc, report = limitAlone(nil, short)
		eq(failures(report), "")
		has(report, "== Module checks: 9 passed, 0 failed, 0 not run ==")
		eq(lines(report, "not run"), 0)
		has(line(report, "to stop and let go a group"), " ms")
		has(line(report, "fights that were needed"), short and ": 2" or ": 1")
		has(line(report, "in a fight with 200 jobs waiting"), "ms on average")
		noneOf(report)
		local Jobs = pc.C.LibStub("AzerothLib-Jobs-1.0")
		eq(#Jobs.busy, 0)
		eq(Jobs.frame:IsShown(), false)
	end
end)

it("limit: a fight that begins early spoils no check", function()
	for tenth = 0, 100, 4 do      -- in every step, and at the end of each
		local pc = computer({ setup = function(E)
			local C, looks = E.Client, 0
			E.debugprofilestop = function() looks = looks + 1 return C.time * 1000 + looks / 50 end
		end })
		pc.start("login")
		command(pc.C, "limit")
		local C = pc.C.Client
		C.advance(tenth / 10)
		C.lockdown = true
		C.fire("PLAYER_REGEN_DISABLED")
		C.advance(12)
		C.lockdown = false
		C.fire("PLAYER_REGEN_ENABLED")
		C.advance(30)
		if not said(pc.C):find("the checks are finished", 1, true) then      -- the fight came before it was wanted
			has(said(pc.C), "get out of the fight")
			has(pc.next(), "fight anything")
			C.lockdown = true
			C.fire("PLAYER_REGEN_DISABLED")
			C.advance(5)
			C.lockdown = false
			C.fire("PLAYER_REGEN_ENABLED")
			C.advance(4)
		end
		has(said(pc.C), "the checks are finished")
		local report = pc.ns.session.report()
		eq(failures(report), "", "a fight after " .. tenth / 10 .. " s")
		has(report, "== Module checks: 9 passed, 0 failed, 0 not run ==")
	end
end)

it("limit: a defect put in the module on purpose is caught by its check", function()
	for _, defect in ipairs({
		{ "min(lib.limit - lib.spent, left(self))", "lib.limit - lib.spent", "with maxMs 1 holds no frame" },
		{ "if own then own.max = ms end", "if own then own.max = own.max or ms end", "SetMaxMs(2) gives it more" },
		{ "local LOOK = 0.5", "local LOOK = 5", "jobs that are held work" },
		{ "if lib.fighting and not job.combat then return false end", "", "no job without combat works" },
		{ "lib.fighting and COMBAT or LIMIT", "LIMIT", "no frame of the fight longer" },
		{ "	if inFight() ~= fought then return false end\n", "", "in the first frame after the fight" },
		{ "		if #jobs > 0 then shrunk(self) end\n", "", "the frame of Jobs is hidden" },
		{ "local paused = job.owner.paused\n", "local paused\n", "the jobs of a paused group do not work" },
		{ "for at = #jobs, 1, -1 do", "for at = 1, #jobs do", "by priority and then by age" },
	}) do
		local _, report = limitAlone(function(path, source)
			if not path:find("AzerothLib-Jobs-1.0.lua", 1, true) then return source end
			source = source:gsub("\r", "")
			local from, to = source:find(defect[1], 1, true)
			assert(from and not source:find(defect[1], to, true), "not once in the module: " .. defect[1])
			return source:sub(1, from - 1) .. defect[2] .. source:sub(to + 1)
		end)
		has(failures(report), defect[3])
	end
end)

-- The part of the texts of other players alone: it needs no other start, and sends nothing.
local function textsAlone(setup, edit)
	local pc = computer({ setup = setup, edit = edit })
	pc.start("login")
	command(pc.C, "texts")
	pc.C.Client.advance(5)
	has(said(pc.C), "the checks are finished")
	eq(#pc.C.Client.sent, 0)
	return pc, pc.ns.session.report()
end

it("texts: every line on a lax client, and no name is written", function()
	local pc, report = textsAlone()
	eq(failures(report), "")
	has(report, "== Module checks: 4 passed, 0 failed, 0 not run ==")
	eq(lines(report, "not run"), 0)
	has(line(report, "damaged at any position"), "0 read, 0 raised")
	has(line(report, "how a table begins"), "a list 8301616")
	has(line(report, "Zlib text with a wrong sum"), "raises: DecompressString: ")
	has(line(report, "6 KB that become 6 MB"), "gives a text of 6291456 bytes")
	has(line(report, "a Deflate text with more"), "gives a text of 207 bytes")
	has(line(report, "says a million entries"), "raises: DeserializeCBOR: ")
	has(line(report, "60 tables"), "gives a table of 1")
	has(line(report, "none or infinite"), "none the same, infinite the same, below 0 the same")
	has(line(report, "a list with a hole"), "a hole: the same; a name too: the same")
	noneOf(report)
	pc.kill()
	onPurpose(pc, 0)
end)

it("texts: a client that has not the functions, or has them otherwise, is told of", function()
	local _, report = textsAlone(function(E) E.C_EncodingUtil = nil end)
	eq(failures(report), "")
	has(line(report, "comes back as it left"), "[not run]")
	has(report, "== Module checks: 0 passed, 0 failed, 4 not run ==")
	-- a Gzip that ends otherwise
	_, report = textsAlone(function(E)
		local real = E.C_EncodingUtil.CompressString
		E.C_EncodingUtil.CompressString = function(text, method) return real(text, method) .. (method == 2 and "\0\0\0\0" or "") end
	end)
	has(line(report, "is the CRC-32"), "[failed]")
	-- CBOR that begins with a tag, which the code of the manual does not take
	_, report = textsAlone(function(E)
		local real = E.C_EncodingUtil.SerializeCBOR
		E.C_EncodingUtil.SerializeCBOR = function(value) return "\217\217\247" .. real(value) end
	end)
	has(line(report, "comes back as it left"), "[failed]")
	has(line(report, "how a table begins"), "a list d9d9f7")
	-- a function that raises where nobody expects it: its line fails, and the others go on
	_, report = textsAlone(function(E) E.C_EncodingUtil.EncodeBase64 = function() error("no memory for Pemberton") end end)
	has(line(report, "is the CRC-32"), "[passed]")
	has(line(report, "comes back as it left"), "[failed]")
	noneOf(report)
end)

it("texts: the test addon runs the code of the manual, word for word", function()
	local page = readFile("docs/wiki/Texts-From-Others.md")
	local code = page:match("(local U, METHOD.-)\n\n%-%- What one player")
	eq(#code > 3000, true)
	has(readFile("Tests/ingame/AzerothLibTest/M4Texts.lua"), code)
end)

-- The part of letters and languages alone: it needs no other start, and sends nothing.
local function lettersAlone(setup)
	local pc = computer({ setup = setup })
	pc.start("login")
	command(pc.C, "letters")
	pc.C.Client.advance(5)
	has(said(pc.C), "the checks are finished")
	eq(#pc.C.Client.sent, 0)
	return pc, pc.ns.session.report()
end

it("letters: every line on a client with C_Intl", function()
	local pc, report = lettersAlone()
	eq(failures(report), "")
	has(report, "== Module checks: 4 passed, 0 failed, 0 not run ==")
	eq(lines(report, "not run"), 0, report)
	has(line(report, "the texts for 1, 2, 5 and 21 in Russian"), "[passed]")
	has(line(report, "1, 2, 5, 21 in ru_RU"), "one few many one; one few many one; other other other other; one other other other; other other other other")
	has(line(report, "1000 names"), "1000 found")
	has(line(report, "capitals of istanbul"), "İSTANBUL, ΕΛΛΑΔΑ")
	has(line(report, "strlenutf8 of 7"), ": 7")
	pc.kill()
	onPurpose(pc, 0)
end)

it("letters: a client without C_Intl, or whose functions give nothing or raise, is told of", function()
	local _, report = lettersAlone(function(E) E.C_Intl = nil end)
	eq(failures(report), "")
	has(report, "== Module checks: 1 passed, 0 failed, 3 not run ==")
	has(line(report, "cut at any byte"), "[passed]")
	has(line(report, "ru_RU, ru-RU"), "raises; raises")
	-- functions that give nothing: the letters stay as they were, and the checks say so
	_, report = lettersAlone(function(E) E.loadIntl({ silent = true }) end)
	has(line(report, "looks at no capital and no accent"), "[failed]")
	has(line(report, "small letters and capitals"), "[failed]")
	has(line(report, "cut at any byte"), "[passed]")
	-- plurals that follow another rule than the one the manual counts on
	_, report = lettersAlone(function(E)
		local real = E.C_Intl.CreateLocaleContext
		E.C_Intl.CreateLocaleContext = function() return real("en_US") end
	end)
	has(line(report, "the texts for 1, 2, 5 and 21 in Russian"), "[failed]")
	_, report = lettersAlone(function(E) E.C_Intl.FoldCase = function() error("not for addons") end end)
	has(line(report, "looks at no capital and no accent"), "[failed]")
	has(line(report, "1000 names"), "client:")
end)

it("letters: the test addon runs the code of the manual, word for word", function()
	local code = readFile("docs/wiki/Letters-And-Accents.md"):match("```lua\n(.-)```")
	eq(#code > 1000, true)
	has(readFile("Tests/ingame/AzerothLibTest/M5Letters.lua"), code)
end)

-- The part of Comm alone: it needs no other start.
local function commAlone(opts, seconds)
	local pc = computer(opts)
	pc.start("login")
	command(pc.C, "comm")
	pc.C.Client.advance(seconds or 40)
	has(said(pc.C), "the checks are finished")
	pc.C.report = pc.ns.session.report()
	return pc, pc.C.report
end

it("comm: a short message passes a long one, on a client that limits the prefix, and no name is written", function()
	for _, limited in ipairs({ false, true }) do
		local pc, report = commAlone({ setup = function(E) E.Client.perPrefix = limited end })
		eq(failures(report), "")
		has(report, "== Module checks: 4 passed, 0 failed, 0 not run ==")
		eq(lines(report, "not run"), 0)
		has(line(report, "are sent"), "long 0 (Success), short 0 (Success)")
		has(line(report, "a whisper to yourself while"), "came back after 0.")
		eq(#pc.C.Client.sent, 28)
		local last = tonumber(line(report, "when the long one came back"):match("([%d.]+) s"))
		eq(last > 14, limited, "seconds: " .. last)
		noneOf(report)
		has(line(report, "reaches onError"), "1 time(s)")
		pc.kill()
		onPurpose(pc, 1)
	end
end)

it("comm: with no guild it sends nothing, and with no echo it ends and says so", function()
	local pc, report = commAlone({ setup = function(E) E.IsInGuild = function() return false end end })
	eq(#pc.C.Client.sent, 0)
	eq(lines(report, "not run"), 7)
	has(line(report, "are sent"), "you are in no guild")
	pc, report = commAlone({ setup = function(E)
		E.C_ChatInfo.SendAddonMessage = function() return 0 end
	end })
	has(line(report, "whole and once"), "[failed]")
	has(line(report, "a whisper to yourself while"), "not sent")
	noneOf(report)
	pc, report = commAlone({ setup = function(E)
		E.C_ChatInfo.SendAddonMessage = function() return 3 end
	end }, 70)
	has(line(report, "are sent"), "long none, short none")
end)

it("comm: with the Comm of v0.1.0 the short one can come after the long one, and the check says it", function()
	local late = 0
	for _, swap in ipairs({ false, true }) do
		local _, report = commAlone({ setup = function(E) E.Client.perPrefix = true end, edit = function(path, source)
			if path:find("AzerothLib-Comm-1.0.lua", 1, true) then return readFile("v0.1.0/AzerothLib-Comm-1.0/AzerothLib-Comm-1.0.lua") end
			-- which of two priorities is served first depends on a table of ChatThrottleLib
			if swap and path:find("M4Comm.lua", 1, true) then
				return (source:gsub('"BULK", function', '"X", function'):gsub('"ALERT", function', '"BULK", function'):gsub('"X", function', '"ALERT", function'))
			end
			return source
		end }, 70)
		if line(report, "comes back before"):find("[failed]", 1, true) then late = late + 1 end
	end
	eq(late, 1)
end)

it("session: a later module adds its part from a file of its own, and a broken one stops nothing", function()
	local ran = {}
	local function more(ns)
		local S = ns.session
		S.add({ key = "parcels", title = "Parcels", titles = { "module: parcels go on", "module: never looked at" },
			begin = function(state, done) state.n = 0 ns.later(2, done) end,
			loaded = function(state) state.n = state.n + 1 end,
			work = function(state, done)
				S.check(state, "module: parcels go on", state.n == 1, "1", tostring(state.n))
				ns.later(1, done)
			end,
			needs = function(state) if state.n == 0 then return "any" end end,
			over = function() ran.over = (ran.over or 0) + 1 end })
		S.add({ key = "bad", title = "Bad", begin = function(_, done) done() end,
			loaded = function() error("no player Brannoc in D:/Games/Pemberton") end, needs = function() return "any" end })
		S.add({ key = "slow", title = "Slow", limit = 5, begin = function() end, needs = function() return "any" end })
	end
	local pc = computer({ edit = function(path, source)
		if not path:find("M3Hands.lua", 1, true) then return source end
		getfenv(1).MORE = more
		return source .. "\nMORE(ns)\n"
	end, setup = function(E) E.MORE = more end })
	pc.start("login")
	command(pc.C, "")
	has(said(pc.C), "/aztest parcels - of those only the checks of Parcels")
	command(pc.C, "session")
	pc.C.Client.advance(20)
	eq(pc.follow(), "reload reload login reload", "the same starts serve all")
	pc.stop()
	local report = pc.saved()
	has(line(report, "parcels go on"), "[passed]")
	has(line(report, "never looked at"), "[not run]")
	has(line(report, "the checks of Bad ran to their end"), "[failed]")
	has(line(report, "the checks of Slow ran to their end"), "still working after 5 s")
	eq(lines(report, "failed"), 2)
	eq(ran.over, 1)
	noneOf(report)
	-- alone, by its key
	pc.start("login")
	command(pc.C, "parcels")
	pc.C.Client.advance(8)
	eq(pc.follow(), "reload")
end)

it("session: the example of the README is a part that works", function()
	local code = readFile("Tests/ingame/AzerothLibTest/README.md"):match("```lua\n(.-)```")
	local pc = computer({ edit = function(path, source)
		if not path:find("M3Hands.lua", 1, true) then return source end
		return source .. "\ndo\n" .. code:gsub("^local _, ns = %.%.%.\n", "") .. "\nend\n"
	end })
	pc.start("login")
	command(pc.C, "session")
	pc.C.Client.advance(8)
	eq(pc.follow(), "reload reload login reload")
	pc.stop()
	local report = pc.saved()
	has(line(report, "the work goes on after a /reload"), "[passed] module: the work goes on after a /reload: 1 start(s)")
	eq(failures(report), "")
end)

---------------------------------------------------------------------------------------------------------------------
-- /aztest hands
---------------------------------------------------------------------------------------------------------------------
local function hands(opts)
	local pc = computer(opts)
	pc.start("login")
	command(pc.C, "hands")
	pc.C.Client.advance(5)
	eq(pc.next(), "type /reload")
	pc.stop()
	pc.start("reload")
	has(pc.next(), "Task Manager")
	return pc
end

it("hands: the game ended by force and a broken file, each with what was seen", function()
	local pc = hands()
	pc.kill()
	pc.start("login")
	has(pc.next(), "break the file")
	pc.stop()
	pc.files.SavedVariablesPerCharacter = "this is broken\n" .. pc.files.SavedVariablesPerCharacter
	pc.start("login")
	eq(pc.readable.SavedVariablesPerCharacter, false)
	eq(pc.next(), "type /reload")
	pc.stop()
	pc.start("reload")
	has(pc.next(), "quit the game")
	pc.stop()
	local report = pc.saved("hands")
	has(line(report, "ended by force"), "what was saved at the last /reload")
	has(line(report, "nothing written after it"), "[fact]")
	has(line(report, "its file cannot be read"), "nil, as at a first start")
	has(line(report, "written again after that"), ": yes")
	eq(lines(report, "not run") + lines(report, "failed"), 0)
	eq(pc.files.SavedVariablesPerCharacter:gsub("%s", ""), "")
	onPurpose(pc, 0)
end)

it("hands: closed in the normal way and not broken, it says so and ends", function()
	local pc = hands()
	pc.stop()
	pc.start("login")
	pc.stop()
	pc.start("login")
	pc.stop()
	local report = pc.saved("hands")
	has(line(report, "ended by force"), "closed in the normal way")
	has(line(report, "its file cannot be read"), "it was not broken")
	eq(lines(report, "not run"), 3)
end)

it("hands: an older copy of the file that comes back is told", function()
	local pc = hands()
	local older = pc.files.SavedVariablesPerCharacter
	pc.kill()
	pc.start("login")
	pc.stop()
	pc.files.SavedVariablesPerCharacter = older
	pc.start("login")
	pc.stop()
	pc.start("reload")
	pc.stop()
	has(line((pc.saved("hands")), "its file cannot be read"), "an older copy of the file")
end)

---------------------------------------------------------------------------------------------------------------------
-- /aztest go: the one session in the game (docs/checklists/M6.md), as the owner plays it, with the example addon on
---------------------------------------------------------------------------------------------------------------------
local FIGHT_NEXT = "fight anything for a few seconds"

-- opts as for `computer`. limited: the client limits each prefix, as WoW Forever seems to; the messages then take twice the time.
local function owner(opts)
	opts = opts or {}
	opts.example = opts.example == nil or opts.example
	if not opts.limited then opts.members = 5 end      -- the first test has them all; the others look at what the owner does
	local setup = opts.setup
	opts.setup = function(E, pc)
		E.Client.perPrefix = opts.limited
		-- the handler of the game can be replaced, as in the client
		local handler = E.geterrorhandler()
		E.geterrorhandler = function() return handler end
		E.seterrorhandler = function(fn) handler = fn end
		if setup then setup(E, pc) end
	end
	local pc = computer(opts)
	pc.typed, pc.actions, pc.seconds = {}, {}, 0
	-- what the owner does, counted
	function pc.type(line)
		pc.typed[#pc.typed + 1] = line
		if line:find("^/azexample") then pc.C.SlashCmdList.AZEXAMPLE(line:match(" (.*)$") or "") else command(pc.C, line:match(" (.*)$")) end
	end
	function pc.wait(seconds) pc.seconds = pc.seconds + seconds pc.C.Client.advance(seconds) end
	function pc.fight(seconds)
		pc.actions[#pc.actions + 1] = "fight"
		pc.C.Client.fire("PLAYER_REGEN_DISABLED")
		pc.C.Client.lockdown = true
		pc.wait(seconds or 6)
		pc.C.Client.lockdown = false
		pc.C.Client.fire("PLAYER_REGEN_ENABLED")
		pc.wait(1)
	end
	function pc.again(how, seconds)
		pc.actions[#pc.actions + 1] = how
		pc.stop()
		pc.start(how, 0.1)
		pc.wait(seconds or 1)
	end
	function pc.has(text) return said(pc.C):find(text, 1, true) ~= nil end
	-- waits until the line NEXT is another one, at most `limit` seconds; returns it
	function pc.untilNext(old, limit)
		for _ = 1, limit or 600 do
			local ok, text = pcall(pc.next)
			if ok and text ~= old then return text end
			pc.wait(1)
		end
		error("no other line NEXT than: " .. tostring(old) .. "\n" .. said(pc.C), 2)
	end
	-- does what each line NEXT says, from the present one, until the checks are finished
	function pc.obey()
		local old, tries = nil, 0
		while not pc.has("the checks are finished") do
			tries = tries + 1
			assert(tries < 30, "it never ends")
			local text = pc.untilNext(old)
			old = text
			if text:find(FIGHT_NEXT, 1, true) then pc.wait(15) pc.fight()
			elseif text == "type /reload" then pc.wait(5) pc.again("reload") old = nil
			elseif text:find("^log out to the list") then pc.wait(5) pc.again("login") old = nil
			else assert(text:find("wait", 1, true), "what does the owner do with: " .. text) end
			if old == nil then while not (pcall(pc.next)) do pc.wait(1) end end
		end
	end
	function pc.db()
		local E = {}
		setfenv(assert(loadstring(pc.files.SavedVariables)), E)()
		return E.AzerothLibTestDB
	end
	function pc.report(key) return pc.db()[key].last.text end
	return pc
end

-- The file after a session: nothing failed, and no name in it.
local function allWell(pc, modules)
	local report = pc.report("go")
	eq(failures(report), "")
	has(report, ("== Module checks: %d passed, 0 failed, 0 not run =="):format(modules or 51))
	for _, key in ipairs({ "go", "all", "m2" }) do noneOf(pc.report(key)) end
	-- the text of Report holds real errors: what must not be there is the player, the realm, the guild and the account
	for _, name in ipairs({ "zorvah", "quillmane", "ashen", "tidewardens", "murkfen", "grimwald", "pemberton" }) do lacks(pc.report("made"):lower(), name) end
	return report
end

it("go: one command, a fight, three /reload and one logout; then play, and the file holds it all", function()
	local pc = owner({ limited = true })
	pc.start("login", 1)
	pc.type("/aztest go")
	pc.obey()
	eq(table.concat(pc.actions, " "), "fight reload reload login reload")
	eq(#pc.typed, 1)
	-- the numbers of docs/checklists/M6.md, without the loading screens
	eq(pc.seconds > 7 * 60 and pc.seconds < 9 * 60, true, pc.seconds .. " s")
	has(said(pc.C), "the checks are finished: 51 passed, 0 failed, 0 not run. All is well.")
	has(pc.next(), "play as you like")
	eq(pc.C.Client.window, nil, "no window takes the keyboard")

	-- typed once more, it says where one is and begins nothing
	pc.type("/aztest go")
	has(pc.next(), "play as you like")
	eq(pc.ns.session.running(), false)

	-- play: a fight, a dungeon with a boss, a logout, and the next day
	pc.fight(20)
	pc.C.IsInInstance = function() return true, "party" end
	pc.C.Client.fire("PLAYER_ENTERING_WORLD", false, false)
	pc.wait(25)
	pc.C.Client.fire("ENCOUNTER_START", 1, "x", 1, 5)
	pc.C.Client.lockdown = true
	pc.C.Client.fire("ENCOUNTER_END", 1, "x", 1, 5, 1)
	pc.wait(5)
	pc.C.Client.lockdown = false
	pc.C.Client.fire("PLAYER_REGEN_ENABLED")
	pc.wait(10)
	pc.again("login", 15)
	has(pc.next(), "play as you like")
	pc.wait(600)
	pc.type("/azexample report")
	pc.wait(3)
	has(said(pc.C), "the report of the example is there")
	has(pc.next(), "quit the game")
	pc.stop()

	local report, db = allWell(pc), pc.db()
	has(line(report, "a message was leaving at the /reload"), ": yes")
	has(line(report, "times /aztest all was begun"), ": 1")
	has(line(report, "no error of the library reached the game"), "0 of the library; 1 raised by the checks, 0 of others")
	has(db["instance party"].last.text, "== Module checks:")
	has(db["after a boss"].last.text, "== Module checks:")
	-- one report of the example for each exit since the command
	eq(#db.example, 6)
	for _, entry in ipairs(db.example) do
		has(entry.text, "== Errors: none ==")
		noneOf(entry.text)
	end
	has(db.example[6].text, "days kept: 1")
	eq(#db.game.list, 0)
	for _, name in ipairs({ "Zorvah", "Quillmane", "Tidewardens" }) do lacks(pc.files.SavedVariables:gsub("AzerothLibExampleDB = %b{}", ""), name) end
	eq(#pc.typed, 3)
	onPurpose(pc, 2)
end)

-- A dungeon entered while the owner plays, as on 2026-12-27: for an instant the client says that there is no guild, at the
-- change of the restriction of the map, and the guild is back before PLAYER_ENTERING_WORLD. signs: the events that say that
-- the world is left, which the game did not record.
local function enterDungeon(pc, signs)
	local C = pc.C
	local inGuild, info = C.IsInGuild, C.GetGuildInfo
	for _, sign in ipairs(signs) do C.Client.fire(sign) end
	C.IsInGuild, C.GetGuildInfo = function() return false end, function() end
	C.Client.fire("ADDON_RESTRICTION_STATE_CHANGED", 4, 1)
	pc.wait(0.4)
	C.IsInGuild, C.GetGuildInfo = inGuild, info
	C.Client.fire("PLAYER_GUILD_UPDATE", "player")
	C.Client.fire("INITIAL_CLUBS_LOADED")
	C.Client.fire("PLAYER_ENTERING_WORLD", false, false)
	C.Client.fire("LOADING_SCREEN_DISABLED")
	pc.wait(30)
end

-- the checks done, as the saved file of the owner says
local function played(opts)
	local pc = owner(opts)
	pc.start("login", 1)
	pc.type("/aztest go")
	pc.obey()
	pc.stop()
	pc.start("login", 15)
	return pc
end

it("go: the chat says when the half hour is over, and then that nothing is missing", function()
	local pc = played()
	enterDungeon(pc, {})
	has(pc.next(), "Still missing: ")
	has(pc.next(), "more minute(s)")
	pc.wait(31 * 60)
	has(pc.next(), "nothing is missing any more")
end)

for _, signs in ipairs({ {}, { "PLAYER_LEAVING_WORLD" }, { "LOADING_SCREEN_ENABLED", "PLAYER_LEAVING_WORLD" } }) do
	it(("go: a loading screen while playing is checked by itself, with %d sign(s) of its start"):format(#signs), function()
		local pc = played()
		has(pc.next(), "Still missing: one loading screen")
		has(pc.next(), "more minute(s)")
		eq(pc.db().loading, nil)
		enterDungeon(pc, signs)
		has(said(pc.C), "the loading screen is checked: passed.")
		lacks(pc.next(), "loading screen")
		has(pc.next(), "play as you like")
		pc.stop()
		local db = pc.db()
		eq(db.loading.screens, 1)
		eq(db.loading.failed, 0)
		local report = db.loading.last.text
		has(line(report, "never makes Listen"), "[passed] module:")
		has(report, "PLAYER_GUILD_UPDATE: IsInGuild yes, GetGuildInfo a name")
		has(report, "ADDON_RESTRICTION_STATE_CHANGED: IsInGuild no, GetGuildInfo no name")
		lacks(report, "Listen guild = none")
		if signs[1] then has(report, "first sign " .. signs[1] .. ";") else has(report, "no sign before") end
		noneOf(report)
		for _, name in ipairs({ "Zorvah", "Quillmane", "Tidewardens" }) do lacks(report, name) end
		onPurpose(pc, 2)
	end)
end

it("go: a module that tells \"none\" at a loading screen fails the check, and it stays failed", function()
	local pc = played({ edit = function(path, source)
		if not path:find("AzerothLib-Client-1.0.lua", 1, true) then return source end
		local out, n = source:gsub("local function noGuild%(%)", "local function noGuild()\n\tdo return lib.inWorld end")
		eq(n, 1)
		return out
	end })
	enterDungeon(pc, {})
	has(said(pc.C), "something is wrong, and it is written down")
	enterDungeon(pc, {})
	pc.stop()
	local db = pc.db()
	eq(db.loading.screens, 2)
	eq(db.loading.failed, 2)
	has(line(db.loading.last.text, "never makes Listen"), "[failed] module:")
	has(db.loading.last.text, "-- the first one that failed")
	has(db.loading.last.text, "Listen guild = none")
	noneOf(db.loading.last.text)
end)

it("go: a loading screen of a character with no guild is not counted, and a login is none", function()
	local pc = played()
	-- the guild is left while playing
	pc.C.IsInGuild, pc.C.GetGuildInfo = function() return false end, function() end
	pc.C.Client.fire("PLAYER_GUILD_UPDATE", "player")
	pc.wait(120)
	pc.C.Client.fire("PLAYER_ENTERING_WORLD", false, false)
	pc.wait(30)
	lacks(said(pc.C), "the loading screen is checked")
	pc.stop()
	local db = pc.db()
	eq(db.loading.screens, 0)
	eq(db.loading.unjudged, 1)
	has(line(db.loading.last.text, "never makes Listen"), "[not run] module:")
end)

-- The client's profiler. `last`: what each addon took in the frame before, set by the test.
local function profiler(last, enabled)
	return { setup = function(E)
		local names = { "SessionAverageTime", "RecentAverageTime", "EncounterAverageTime", "LastTime", "PeakTime", "CountTimeOver1Ms",
			"CountTimeOver5Ms", "CountTimeOver10Ms", "CountTimeOver50Ms", "CountTimeOver100Ms" }
		E.Enum.AddOnProfilerMetric = {}
		for i, name in ipairs(names) do E.Enum.AddOnProfilerMetric[name] = i - 1 end
		local function value(of, id) return id == 3 and (last[of] or 0) or id end
		E.C_AddOnProfiler = {
			IsEnabled = function() return enabled ~= false end,
			GetAddOnMetric = function(name, id) return value(name, id) end,
			GetOverallMetric = function(id) return value("all", id) end,
			GetApplicationMetric = function(id) return value("game", id) end,
		}
		E.C_CVar = { GetCVar = function(name) return name == "maxFPSBk" and "30" or "0" end }
		E.UpdateAddOnMemoryUsage = function() end
		E.GetAddOnMemoryUsage = function(name) return name == "AzerothLibTest" and 2048 or 512 end
	end }
end

local function draw(pc, ms, times)
	local frame = pc.ns.meter.frame
	for _ = 1, times or 1 do frame.scripts.OnUpdate(frame, ms / 1000) end
end

it("go: the frames while playing are counted, with the profiler's word after the long ones, and kept at the exit", function()
	local last = {}
	local pc = played(profiler(last))
	pc.wait(20)      -- out of the time after a loading screen
	pc.ns.meter.clear()
	local C = pc.C
	draw(pc, 16, 100)
	draw(pc, 30, 3)
	last.AzerothLibExample, last.AzerothLibTest, last.all = 40, 0.5, 45
	draw(pc, 60)
	last.AzerothLibExample, last.AzerothLibTest, last.all = 6, 0, 20
	draw(pc, 70)
	last.AzerothLibExample, last.all = 0, 0
	C.Client.fire("PLAYER_REGEN_DISABLED")
	draw(pc, 300)
	C.Client.fire("PLAYER_REGEN_ENABLED")
	C.Client.fire("PLAYER_LEAVING_WORLD")
	draw(pc, 4000)
	C.Client.fire("PLAYER_ENTERING_WORLD", false, false)
	draw(pc, 120)
	pc.stop()
	local list = pc.db().meter
	local kept = list[#list]
	eq(kept.how, "profiler")
	eq(kept.frames, 108)
	eq(table.concat(kept.over, " "), "8 5 3 2")
	eq(table.concat(kept.near, " "), "2 2 2 1")
	eq(table.concat(kept.fight, " "), "1 1 1 1")
	eq(kept.worst, 300)
	eq(kept.worstNear, 4000)
	eq(kept.asked.frames, 5)
	eq(kept.asked.part, 2)      -- 40.5 ms of 60, and 6 ms of 70
	eq(kept.asked.most, 1)
	eq(kept.asked.all, 1)
	eq(kept.asked.ours, 40.5)
	eq(kept.addons.AzerothLibExample[1], 0)      -- SessionAverageTime
	eq(kept.addons.AzerothLibTest[6], 9)         -- CountTimeOver100Ms
	has(kept.text, "frames over 50 ms: 5; of those at or near a loading screen 2, in a fight 1")
	has(kept.text, "in the background 30")
	has(kept.text, "half of the frame or more in 1 (most in one: 40.5 ms)")
	has(kept.text, "[fact] profiler: the whole game:")
	has(kept.text, "memory of AzerothLibTest at the exit: 2048 KB")
	has(kept.text, "the example: what their own frames")
	noneOf(kept.text)
end)

for _, case in ipairs({ { "this client has no C_AddOnProfiler" }, { "the profiler is switched off on this client", profiler({}, false) } }) do
	it("go: without the profiler the entry points of the two addons are timed: " .. case[1], function()
		local pc = played(case[2])
		pc.wait(20)
		pc.ns.meter.clear()
		local C = pc.C
		-- the example takes 80 ms at a change of zone
		C.GetRealZoneText = function() C.Client.time = C.Client.time + 0.08 return "Elsewhere" end
		C.Client.fire("ZONE_CHANGED_NEW_AREA")
		draw(pc, 90)
		draw(pc, 90)
		pc.stop()
		local list = pc.db().meter
		local kept = list[#list]
		eq(kept.how, "timed")
		eq(kept.why, case[1])
		eq(kept.asked.frames, 2)
		eq(kept.asked.most, 1, "the frame of the change of zone, and not the next")
		eq(kept.longestCall >= 80, true, kept.longestCall)
		eq(kept.slow[3] >= 1, true)
		has(kept.text, "[fact] profiler: none: " .. case[1])
		noneOf(kept.text)
	end)
end

it("go: the minutes with the example on are those of all the starts, also of the ones that are no longer kept", function()
	local pc = played()
	-- 14 starts of 130 s are 30 minutes, and the checks before them a few more; the 12 that are kept hold only 26
	for _ = 1, 14 do
		pc.wait(130)
		pc.again("login", 1)
	end
	pc.again("login", 15)
	local db = pc.db()
	eq(#db.example, 12)
	eq(db.played > 0, true)
	has(pc.next(), "Still missing: one loading screen")
	lacks(pc.next(), "more minute")
	pc.type("/aztest reset")
	pc.stop()
	eq(pc.db().played, nil)
	eq(pc.db().loading, nil)
	eq(pc.db().meter, nil)
end)

-- while Jobs is measured, among the messages of Comm, and in the middle of /aztest all
for _, case in ipairs({ { "reload", 4 }, { "login", 8 }, { "reload", 120 }, { "killed", 120 } }) do
	local stop, after = case[1], case[2]
	it(("go: stopped after %d s (%s), it goes on and ends well"):format(after, stop), function()
		local pc = owner()
		pc.start("login", 1)
		pc.type("/aztest go")
		pc.wait(after)
		if stop == "killed" then
			-- nothing was written: the command is typed once more
			pc.kill()
			pc.start("login", 5)
			eq(pcall(pc.next), false)
			pc.type("/aztest go")
		else
			pc.again(stop, 5)
		end
		pc.obey()
		pc.stop()
		local report = allWell(pc)
		has(line(report, "times /aztest all was begun"), after == 120 and stop ~= "killed" and ": 2" or ": 1")
	end)
end

it("go: stopped at every start, the messages are left out after three times and it still ends", function()
	local pc = owner()
	pc.start("login", 1)
	pc.type("/aztest go")
	for _ = 1, 4 do
		pc.wait(60)
		pc.again("reload", 5)
	end
	pc.obey()
	pc.stop()
	local report = pc.report("go")
	eq(failures(report), "")
	has(line(report, "what must pass in /aztest all passed"), "[not run]")
	has(table.concat(pc.chat, "\n"), "2 not run. It is written down: go on all the same.")
end)

for _, at in ipairs({ 3, 30 }) do
	it(("go: a fight at a bad moment, after %.1f s, makes it wait, and is no fault"):format(at), function()
		local pc = owner()
		pc.start("login", 1)
		pc.type("/aztest go")
		pc.wait(at)
		pc.fight(8)
		pc.obey()
		pc.stop()
		allWell(pc)
	end)
end

it("go: a fight just after each start, while the checks are due, only makes them wait", function()
	local pc = owner()
	pc.start("login", 1)
	pc.C.Client.lockdown = true
	pc.type("/aztest go")
	has(pc.next(), "end the fight, then type /aztest go again")
	pc.C.Client.lockdown = false
	pc.type("/aztest go")
	local old
	while not pc.has("the checks are finished") do
		local text = pc.untilNext(old)
		old = text
		if text:find(FIGHT_NEXT, 1, true) then pc.fight()
		elseif text == "type /reload" or text:find("^log out") then
			pc.again(text == "type /reload" and "reload" or "login", 1)
			pc.fight(20)
			old = nil
			while not pcall(pc.next) do pc.wait(1) end
		end
	end
	pc.stop()
	allWell(pc)
end)

it("go: no fight, and the command typed again: the line NEXT is said again, and it waits", function()
	local pc = owner()
	pc.start("login", 1)
	pc.type("/aztest go")
	pc.type("/aztest go")
	has(pc.next(), "stand still in a quiet place")
	pc.wait(60)
	pc.type("/aztest go")
	has(pc.next(), FIGHT_NEXT)
	pc.wait(900)
	has(pc.next(), "that is all that is missing here")
	pc.type("/aztest go")
	has(said(pc.C), "already checking. NEXT: fight anything for a few seconds: that is all")
	pc.fight()
	eq(pc.untilNext("fight anything for a few seconds: that is all that is missing here"), "type /reload")
	pc.obey()
	pc.stop()
	allWell(pc)
	eq(select(2, table.concat(pc.chat, "\n"):gsub("the checks have begun", "")), 1)
end)

it("go: a character with no guild is told before anything begins; without the messages it ends too", function()
	local pc = owner({ setup = function(E) E.IsInGuild = function() return false end end })
	pc.start("login", 1)
	pc.type("/aztest go")
	eq(pcall(pc.next), false, "the client may not know the guild yet")
	pc.wait(16)
	has(pc.next(), "log in with a character that is in a guild")
	eq(#pc.C.Client.sent, 0)
	pc.type("/aztest go")
	pc.obey()
	pc.stop()
	local report = pc.report("go")
	eq(failures(report), "")
	for _, part in ipairs({ "both come back from the guild", "nothing that must pass in /aztest all was left out", "in the middle of a message the next one" }) do
		has(line(report, part), "[not run]")
	end
end)

it("go: a check that fails is written down, and the owner goes on all the same", function()
	-- a defect put in Jobs, and an error of the library that reaches nobody but the game
	local pc = owner({ edit = function(path, source)
		if path:find("AzerothLib-Jobs-1.0.lua", 1, true) then return (source:gsub("local LIMIT = 4%f[%D]", "local LIMIT = 40", 1)) end
		return source
	end })
	pc.start("login", 1)
	pc.type("/aztest go")
	pc.wait(5)
	pc.C.geterrorhandler()("Interface/AddOns/AzerothLibTest/Libs/AzerothLib/AzerothLib-Bus-1.0/AzerothLib-Bus-1.0.lua:9: Zorvah is nil")
	local stack = pc.C.debugstack
	pc.C.debugstack = function() return "[Interface/AddOns/Other/Other.lua]:9: in function <Interface/AddOns/Other/Other.lua:1>" end
	pc.C.geterrorhandler()("Interface/AddOns/Other/Other.lua:9: nothing")
	pc.C.debugstack = stack
	pc.obey()
	has(said(pc.C), "failed")
	has(said(pc.C), "It is written down: go on all the same.")
	has(pc.next(), "play as you like")
	pc.stop()
	local report = pc.report("go")
	has(line(report, "no error of the library reached the game"), "[failed]")
	has(line(report, "no error of the library reached the game"), "came 1 of the library, the first: ")
	has(line(report, "no error of the library reached the game"), "1 of others")
	noneOf(report)
	eq(#pc.db().game.list, 1)
	eq(#pc.errors, 4, "the handler of the game got them all")
	pc.errors = {}
end)

it("go: without the example addon, or when it has an error, the report says so", function()
	local pc = owner({ example = false })
	pc.start("login", 1)
	pc.type("/aztest go")
	pc.obey()
	pc.stop()
	has(line(pc.report("go"), "the example addon is on"), "[failed]")
	eq(pc.db().example, nil)

	pc = owner()
	pc.start("login", 1)
	pc.type("/aztest go")
	pc.wait(2)
	pc.C.exampleNs.report:Error("a listener broke")
	pc.obey()
	pc.stop()
	has(line(pc.report("go"), "no error in the report the example addon made before it, after a /reload"), "[failed]")
end)

it("go: reset ends it and the play, and it can begin again", function()
	local pc = owner()
	pc.start("login", 1)
	pc.type("/aztest go")
	pc.obey()
	pc.type("/aztest reset")
	pc.stop()
	eq(pc.db().play, nil)
	pc.start("login", 15)
	eq(pcall(pc.next), false)
	pc.type("/aztest go")
	pc.obey()
	pc.stop()
	allWell(pc)
end)

it("go: the line NEXT is said again each minute while it holds, and a creature that dies at once is not a fight", function()
	local pc = owner()
	pc.start("login", 1)
	pc.type("/aztest go")
	eq(pc.untilNext("stand still in a quiet place and wait, about a minute. The game stops for a moment: that is on purpose"):find("wait", 1, true), 1)
	pc.wait(20)
	local function times(text) return select(2, said(pc.C):gsub(text, "")) end
	local before = times("NEXT: " .. FIGHT_NEXT)
	pc.fight(0.5)
	has(pc.next(), FIGHT_NEXT)
	pc.wait(125)
	eq(times("NEXT: " .. FIGHT_NEXT) - before, 2)
	pc.fight()
	has(pc.next(), "the fight was seen")
	pc.wait(65)
	eq(times("NEXT: " .. FIGHT_NEXT) - before, 2, "an old line is not said again")
	pc.kill()
	onPurpose(pc, 1)
end)
