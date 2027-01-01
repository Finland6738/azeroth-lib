-- The checks of Client (docs/adr/0007). From the moment the addon loads it records the form of each answer about the
-- player at loading, PLAYER_LOGIN, PLAYER_ENTERING_WORLD and 10 seconds later, the events of combat and restrictions with
-- the changes Client.Listen told, and what is restricted then. The player only types /aztest m2 to read it.
-- Its own messages have a prefix of their own, so that nothing of the checks of M1 changes.
local _, ns = ...
local m2 = ns.m2

local PREFIX = "AzLibTestM2"
local MOMENT = "PLAYER_ENTERING_WORLD"
local MAX_EVENTS, MAX_OF_ONE, MAX_ROWS = 160, 20, 24

local function Client() return LibStub("AzerothLib-Client-1.0") end

local started = GetTime()
local function clock() return GetTime() - started end
local function after(seconds, fn)
	if type(C_Timer) == "table" and type(C_Timer.After) == "function" then ns.later(seconds, fn) end
end

---------------------------------------------------------------------------------------------------------------------
-- The answers about the player
---------------------------------------------------------------------------------------------------------------------
local function communityName()
	local id = C_Club.GetGuildClubId()
	if type(id) == "nil" or m2.secret(id) then return nil end
	local info = C_Club.GetClubInfo(id)
	return info and info.name
end

-- { label, the function, its argument, which results are names (by position), is it of the module }
local ASKED = {
	{ "UnitName", function() return UnitName end, "player", { true, true } },
	{ "UnitFullName", function() return UnitFullName end, "player", { true, true } },
	{ "GetNormalizedRealmName", function() return GetNormalizedRealmName end, nil, { true } },
	{ "GetRealmName", function() return GetRealmName end, nil, { true } },
	{ "IsInGuild", function() return IsInGuild end, nil, {} },
	{ "GetGuildInfo", function() return GetGuildInfo end, "player", { true, false, false, true } },
	{ "community name", function() return C_Club and C_Club.GetClubInfo and communityName end, nil, { true } },
	{ "Client.Name", function() return Client().Name end, nil, { true }, true },
	{ "Client.Surname", function() return Client().Surname end, nil, { true }, true },
	{ "Client.Realm", function() return Client().Realm end, nil, { true, true }, true },
	{ "Client.Guild", function() return Client().Guild end, nil, { true, true, true }, true },
	{ "Client.Identity", function() return Client().Identity end, nil, { true, true, true, true }, true },
	{ "Client.PlayerKey", function() return Client().PlayerKey end, nil, { true }, true },
	{ "Client.SavedName", function() return Client().SavedName end, nil, { true }, true },
	{ "Client.ShownName", function() return Client().ShownName end, nil, { true }, true },
	{ "Client.GuildKey", function() return Client().GuildKey end, nil, { true }, true },
}

-- The words the module itself gives as a second result
local WORDS = { none = true, wait = true, ["name only"] = true }

-- { lines = label -> description, raw = label and position -> the readable text, kept in memory only, refs }
local function ask()
	local snapshot = { lines = {}, raw = {}, refs = {} }
	local unknown = m2.text(UNKNOWNOBJECT)
	if unknown then snapshot.refs[1] = { label = "UNKNOWNOBJECT", text = unknown } end
	local answers = {}
	-- every name first: a text of one answer is hidden in the errors of all the others
	for i, item in ipairs(ASKED) do
		local found, fn = pcall(item[2])
		if found and type(fn) == "function" then
			-- no argument where none is named: for SavedName a nil is another player
			if item[3] == nil then answers[i] = m2.pack(pcall(fn)) else answers[i] = m2.pack(pcall(fn, item[3])) end
			if answers[i][1] then
				for position, isName in ipairs(item[4]) do
					local value = answers[i][position + 1]
					if isName and value ~= nil and not (item[5] and not m2.secret(value) and WORDS[value]) then
						m2.know(value)
					end
				end
			end
		end
	end
	for i, item in ipairs(ASKED) do
		local label, r = item[1], answers[i]
		local said
		if not r then said = "missing"
		elseif not r[1] then said = "raised: " .. m2.outline(r[2])
		elseif r.n == 1 then said = "no result"
		else
			local parts = {}
			local none = item[5] and type(r[2]) == "nil"
			for position = 1, r.n - 1 do
				local value = r[position + 1]
				local part = m2.value(value)
				local text = m2.text(value)
				if item[5] and position == 2 and (none and WORDS[text] or text == "name only") then
					part = text      -- the module's own word for why
				elseif text then
					local relation = m2.relation(text, snapshot.refs)
					if relation then part = part .. " = " .. relation end
					local name = r.n > 2 and label .. " " .. position or label
					snapshot.raw[name] = text
					snapshot.refs[#snapshot.refs + 1] = { label = name, text = text }
				end
				parts[#parts + 1] = part
			end
			said = table.concat(parts, "; ")
			if r.n > 2 then said = (r.n - 1) .. " results: " .. said end
		end
		snapshot.lines[i] = said
	end
	return snapshot
end

local moments = {}   -- { title, snapshot }, the first of each
local latest = ask()
moments[1] = { "at loading", latest }

local function moment(title, id)
	latest = ask()
	moments[#moments + 1] = { title, latest, id }
end

---------------------------------------------------------------------------------------------------------------------
-- What is restricted, and what came
---------------------------------------------------------------------------------------------------------------------
local encounter = false

local function instance()
	if type(IsInInstance) ~= "function" then return "?" end
	local ok, _, kind = pcall(IsInInstance)
	kind = ok and m2.text(kind)
	local KNOWN = { none = true, party = true, raid = true, pvp = true, arena = true, scenario = true }
	return kind and (KNOWN[kind] and kind or "another") or "?"
end

local function yesNo(fn, ...)
	if type(fn) ~= "function" then return "missing" end
	local ok, answer = pcall(fn, ...)
	if not ok then return "raises" end
	if m2.secret(answer) then return "secret" end
	if type(answer) == "boolean" then return answer and "yes" or "no" end
	return type(answer) == "number" and tostring(answer) or type(answer)
end

-- the names and values of Enum.AddOnRestrictionType, in the order of the values: fixed words of the client
local function restrictionTypes()
	local out = {}
	local types = Enum and Enum.AddOnRestrictionType
	for name, value in pairs(type(types) == "table" and types or {}) do
		if type(name) == "string" and name:match("^%a+$") and type(value) == "number" then out[#out + 1] = { value, name } end
	end
	table.sort(out, function(a, b) return a[1] < b[1] end)
	return out
end

local function restricted(kind)
	local ok, answer = pcall(Client().Restricted, kind)
	if not ok then return "raises" end
	if type(answer) == "nil" then return "cannot say" end
	return answer and "yes" or "no"
end

local rows, rowSeen, rowsDropped, disagreements = {}, {}, 0, 0

local function state(cause)
	local chat = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
	local out = { "instance " .. instance(), "boss " .. (encounter and "yes" or "no"),
		"InCombatLockdown " .. yesNo(InCombatLockdown), "InChatMessagingLockdown " .. yesNo(chat),
		"combat " .. restricted("combat"), "chat " .. restricted("chat") }
	local get = C_RestrictedActions and C_RestrictedActions.GetAddOnRestrictionState
	for _, item in ipairs(restrictionTypes()) do
		local kind = "addon." .. item[2]
		out[#out + 1] = ("%s %s (state %s)"):format(kind, restricted(kind), yesNo(get, item[1]))
		if item[2] == "Chat" and restricted(kind) ~= restricted("chat") then disagreements = disagreements + 1 end
	end
	local text = table.concat(out, ", ")
	if rowSeen[text] then return end
	if #rows >= MAX_ROWS then
		rowsDropped = rowsDropped + 1
		return
	end
	rowSeen[text] = true
	rows[#rows + 1] = ("first at %.1f s, %s: %s"):format(clock(), cause, text)
end

local events, ofOne, dropped = {}, {}, 0

local function log(kind, name, text)
	local key = kind .. name
	ofOne[key] = (ofOne[key] or 0) + 1
	if ofOne[key] > MAX_OF_ONE or #events >= MAX_EVENTS then
		dropped = dropped + 1
		return
	end
	events[#events + 1] = { time = GetTime(), at = clock(), kind = kind, name = name, text = text, n = #events }
end

local function listen(what, value, why)
	local name = "another"
	if type(what) == "string" and (what:match("^addon%.%a+$") or what == "player" or what == "guild"
		or what == "combat" or what == "chat") then
		name = what
	end
	local said
	if name == "player" or name == "guild" then
		said = type(value) == "nil" and (why == "none" or why == "wait") and why or "a key"
	else
		said = type(value) == "nil" and "cannot say" or (value and "yes" or "no")
	end
	log("Listen", name, said)
end

-- InCombatLockdown while each combat event is delivered, at the next frame and after one second
local fights, fightOrder = {}, {}
local atEvent = { heard = 0, wrong = 0 }      -- what Restricted said while a combat event was delivered

local function combat(event)
	local seen = { yesNo(InCombatLockdown), "?", "?" }
	local word = { restricted("combat"), "?", "?" }
	atEvent.heard = atEvent.heard + 1
	if word[1] ~= (event == "PLAYER_REGEN_DISABLED" and "yes" or "no") then atEvent.wrong = atEvent.wrong + 1 end
	after(0, function() seen[2], word[2] = yesNo(InCombatLockdown), restricted("combat") end)
	after(1, function()
		seen[3], word[3] = yesNo(InCombatLockdown), restricted("combat")
		local text = ("%s: InCombatLockdown while delivered %s, next frame %s, after 1 s %s; Client.Restricted(\"combat\") %s, %s, %s")
			:format(event, seen[1], seen[2], seen[3], word[1], word[2], word[3])
		if not fights[text] then fightOrder[#fightOrder + 1] = text end
		fights[text] = (fights[text] or 0) + 1
		state("1 s after " .. event)
	end)
end

local frame = CreateFrame("Frame")
local world = false

local function onEvent(_, event, first, second)
	if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
		log("event", event, "")
		return combat(event)
	elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
		local name = "another type"
		for _, item in ipairs(restrictionTypes()) do
			if not m2.secret(first) and item[1] == first then name = item[2] end
		end
		local api = C_RestrictedActions or {}
		log("event", event, ("%s to state %s; while delivered: GetAddOnRestrictionState %s, IsAddOnRestrictionActive %s")
			:format(name, m2.secret(second) and "secret" or type(second) == "number" and tostring(second) or "?",
				yesNo(api.GetAddOnRestrictionState, first), yesNo(api.IsAddOnRestrictionActive, first)))
		return after(1, function() state("1 s after ADDON_RESTRICTION_STATE_CHANGED") end)
	elseif event == "ENCOUNTER_START" or event == "ENCOUNTER_END" then
		encounter = event == "ENCOUNTER_START"
		log("event", event, "")
		return after(1, function() state("1 s after " .. event) end)
	elseif event == MOMENT then
		log("event", event, (first == true and "a login" or second == true and "a /reload" or "a zone") ..
			", instance " .. instance())
		if not world then
			world = true
			moment("at " .. MOMENT, "world")
			after(10, function() moment("10 s after " .. MOMENT, "later") end)
		end
		return after(1, function() state("1 s after " .. MOMENT) end)
	elseif event == "PLAYER_LOGIN" then
		log("event", event, "")
		return moment("at PLAYER_LOGIN")
	end
	log("event", event, "")
end

frame:SetScript("OnEvent", ns.guard("an event", onEvent))
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_LEAVING_WORLD", MOMENT, "LOADING_SCREEN_ENABLED", "LOADING_SCREEN_DISABLED",
	"PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ADDON_RESTRICTION_STATE_CHANGED", "ENCOUNTER_START", "ENCOUNTER_END",
	"PLAYER_GUILD_UPDATE", "INITIAL_CLUBS_LOADED", "GUILD_ROSTER_UPDATE" }) do
	pcall(frame.RegisterEvent, frame, event)
end

pcall(Client().Listen, listen)
local loggedIn = yesNo(IsLoggedIn)

---------------------------------------------------------------------------------------------------------------------
-- The sender of a message, one's own first of all
---------------------------------------------------------------------------------------------------------------------
local token = ("%d%d"):format(math.random(100000, 999999), math.random(100000, 999999))
local senders, senderOrder, pings = {}, {}, {}

local function codeText(code)
	if type(code) ~= "number" or m2.secret(code) then return m2.value(code) end
	for name, value in pairs(Enum and Enum.SendAddonMessageResult or {}) do
		if value == code then return code .. " (" .. name .. ")" end
	end
	return tostring(code)
end

-- One short message on the addon channel of the guild and of the group: nobody sees it.
function m2.ping()
	if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then
		pings[1] = "no C_ChatInfo.SendAddonMessage"
		return
	end
	local where = {}
	if m2.yes(IsInGuild) then where[#where + 1] = "GUILD" end
	if m2.yes(IsInGroup, 2) then where[#where + 1] = "INSTANCE_CHAT"      -- 2: the group the game made for an instance
	elseif m2.yes(IsInRaid) then where[#where + 1] = "RAID"
	elseif m2.yes(IsInGroup) then where[#where + 1] = "PARTY" end
	pings = {}
	for _, dist in ipairs(where) do
		local ok, code = pcall(C_ChatInfo.SendAddonMessage, PREFIX, token, dist)
		pings[#pings + 1] = ("to %s: %s"):format(dist, ok and codeText(code) or "raises")
	end
	if not where[1] then pings[1] = "you are in no guild and no group" end
end

local function received(text, dist, sender)
	local own = text == token
	local shape
	if m2.secret(sender) then shape = "secret"
	else
		local name = m2.text(sender)
		if not name then shape = m2.value(sender)
		else
			m2.know(name)
			shape = m2.value(name)
			local relation = m2.relation(name, latest.refs)
			if relation then shape = shape .. " = " .. relation end
			local answer
			local ok, is = pcall(Client().IsPlayer, name)
			if ok then answer = tostring(is) else answer = "raises" end
			local short = Ambiguate and select(2, pcall(Ambiguate, name, "none"))
			short = m2.text(short)
			shape = shape .. "; after Ambiguate " .. (short == name and "the same" or short and m2.value(short) or "nothing")
				.. "; IsPlayer " .. answer
		end
	end
	local KNOWN = { GUILD = true, PARTY = true, RAID = true, INSTANCE_CHAT = true }
	local text_ = ("%s message on %s, instance %s: sender %s"):format(own and "own" or "another's",
		KNOWN[dist] and dist or "another channel", instance(), shape)
	if not senders[text_] then
		if #senderOrder >= 12 then return end
		senderOrder[#senderOrder + 1] = text_
		senders[text_] = { own = own, ours = own and shape:match("IsPlayer (%a+)$") }
	end
end

local ear = CreateFrame("Frame")
ear:SetScript("OnEvent", ns.guard("an event", function(_, _, prefix, text, dist, sender)
	if m2.secret(prefix) or prefix ~= PREFIX or m2.secret(text) or m2.secret(dist) then return end
	received(text, dist, sender)
end))
pcall(ear.RegisterEvent, ear, "CHAT_MSG_ADDON")
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end

---------------------------------------------------------------------------------------------------------------------
-- The report
---------------------------------------------------------------------------------------------------------------------
function m2.clientNow()
	latest = ask()
	state("/aztest m2")
end

local function snapshots(out)
	out[#out + 1] = "-- the answers at each moment (\"=\" says which earlier answer a text is, or is made of)"
	local shown = {}
	local list = {}
	for i, item in ipairs(moments) do list[i] = item end
	list[#list + 1] = { "now", latest }
	for _, item in ipairs(list) do
		out[#out + 1] = item[1] .. ":"
		local same = true
		for i, asked in ipairs(ASKED) do
			local said = item[2].lines[i]
			if shown[i] ~= said then
				same, shown[i] = false, said
				out[#out + 1] = "  " .. asked[1] .. ": " .. said
			end
		end
		if same then out[#out + 1] = "  as above" end
	end
end

-- Does a realm or a surname ever come after PLAYER_ENTERING_WORLD?
local function late()
	local at
	for _, item in ipairs(moments) do
		if item[3] == "world" then at = item[2] end
	end
	local title = "client: the names after PLAYER_ENTERING_WORLD"
	if not at then return ("[not run] %s: the event did not come"):format(title) end
	local changed, seen = {}, {}
	local now = { latest }
	for _, item in ipairs(moments) do
		if item[3] == "later" then now[2] = item[2] end
	end
	for _, snapshot in ipairs(now) do
		for _, raw in ipairs({ at.raw, snapshot.raw }) do
			for label in pairs(raw) do
				if not seen[label] and at.raw[label] ~= snapshot.raw[label] then
					seen[label] = true
					changed[#changed + 1] = label
				end
			end
		end
	end
	table.sort(changed)
	return ("[fact] %s: %s"):format(title, changed[1] and "came or changed: " .. table.concat(changed, ", ")
		or "nothing came or changed")
end

local function timeline(out)
	table.sort(events, function(a, b)
		if a.time ~= b.time then return a.time < b.time end
		if (a.kind == "event") ~= (b.kind == "event") then return a.kind == "event" end
		return a.n < b.n
	end)
	out[#out + 1] = "-- events, and what Client.Listen told (seconds since the addon loaded)"
	-- events of one instant cannot be told apart: a change is put after all of them
	local last, lastNames
	for _, entry in ipairs(events) do
		if entry.kind == "event" then
			if last and last.time == entry.time then lastNames = lastNames .. " and " .. entry.name
			else lastNames = entry.name end
			last = entry
			out[#out + 1] = ("%.2f %s%s"):format(entry.at, entry.name, entry.text ~= "" and ": " .. entry.text or "")
		else
			out[#out + 1] = ("%.2f   Listen %s = %s%s"):format(entry.at, entry.name, entry.text,
				last and (", %.2f s after %s"):format(entry.time - last.time, lastNames) or "")
		end
	end
	if dropped > 0 then out[#out + 1] = dropped .. " more, not kept" end
end

-- The parts of the player are those of the key, and a new listener is told everything as it is.
local function moduleLines(out)
	local function line(ok, title, value)
		out[#out + 1] = ("[%s] module: %s: %s"):format(ok == nil and "not run" or ok and "passed" or "failed", title, value)
	end
	local C = Client()
	local name, surname, realm = C.Identity()
	local key = C.PlayerKey()
	local made
	if name then made = realm and name .. "-" .. realm or name .. (surname and " " .. surname or "") .. "-" end
	line(made == key, "Client.Identity gives the parts of the player's key", made and "yes" or "both say wait")

	-- one form for the files and one for the screen, whichever form the name comes in
	local saved, shown = C.SavedName(), C.ShownName()
	local forms = "Client.SavedName and Client.ShownName give one form from every form of the player's name"
	if not saved then line(nil, forms, "the client has not said the name") else
		local bad = {}
		local function expect(label, ...)
			if C.SavedName(...) ~= saved or C.ShownName(...) ~= shown then bad[#bad + 1] = label end
		end
		expect("SavedName", saved)
		expect("ShownName", shown)
		expect("PlayerKey", key)
		expect("UnitName", UnitName("player"))
		if surname then
			expect("a link", name .. "-" .. surname)
			if C.IsPlayer(saved) ~= true then bad[#bad + 1] = "IsPlayer" end
		end
		line(not bad[1], forms, bad[1] and "wrong for " .. table.concat(bad, ", ") or "yes")
	end

	local told, wrong = {}, {}
	local function hear(what, value) told[what] = { value } end
	C.Listen(hear, true)
	C.Unlisten(hear)
	for _, what in ipairs({ "player", "guild", "combat", "chat", "addon.Combat" }) do
		local expected
		if what == "player" then expected = key elseif what == "guild" then expected = C.GuildKey() else expected = C.Restricted(what) end
		-- a client without that type has nothing to tell
		if not told[what] and expected ~= false or told[what] and told[what][1] ~= expected then wrong[#wrong + 1] = what end
	end
	line(not wrong[1], "Client.Listen(fn, true) tells the present state at once", wrong[1] and "wrong for " .. table.concat(wrong, ", ") or "yes")

	local title = "Client.Restricted(\"combat\") follows the events of a fight while they are delivered"
	if atEvent.heard == 0 then line(nil, title, "fight something, then /aztest m2")
	else line(atEvent.wrong == 0, title, ("%d event(s), %d wrong"):format(atEvent.heard, atEvent.wrong)) end
end

local function facts(out)
	local function fact(title, value)
		out[#out + 1] = ("[fact] client: %s: %s"):format(title, value)
	end
	moduleLines(out)
	local ownAnswers, wrong = {}, false
	for _, text in ipairs(senderOrder) do
		local answer = senders[text].ours
		if answer then
			ownAnswers[#ownAnswers + 1] = answer
			wrong = wrong or answer == "false"
		end
	end
	local status = not ownAnswers[1] and "not run" or wrong and "failed" or "passed"
	out[#out + 1] = ("[%s] module: IsPlayer does not say false for the sender of one's own message: %s"):format(status,
		ownAnswers[1] and table.concat(ownAnswers, ", ") or "no own message came back: be in a guild or a group")
	out[#out + 1] = late()
	local spaced, normalized = latest.raw["GetRealmName"], latest.raw["GetNormalizedRealmName"]
	if spaced and normalized then
		local relation = m2.relation(normalized, { { label = "GetRealmName", text = spaced } })
		fact("GetNormalizedRealmName against GetRealmName", ("%s; apostrophe in GetRealmName %s, in the normalized one %s")
			:format(relation and "= " .. relation or "another text", spaced:find("'", 1, true) and "yes" or "no",
				normalized:find("'", 1, true) and "yes" or "no"))
	end
	fact("test message sent", table.concat(pings, "; "))
	for _, text in ipairs(senderOrder) do fact("sender", text) end
	fact("IsLoggedIn at loading", loggedIn)
	fact("RegionalUniqueNamesEnabled", yesNo(RegionalUniqueNamesEnabled))
	fact("AreOutgoingAddonChatMessagesRestricted",
		yesNo(C_ChatInfo and C_ChatInfo.AreOutgoingAddonChatMessagesRestricted))
	local realms = "missing"
	if type(GetAutoCompleteRealms) == "function" then
		local ok, names = pcall(GetAutoCompleteRealms)
		realms = ok and type(names) == "table" and "" or "gives no list"
		if realms == "" then
			local n, spaces, hyphens, apostrophes = 0, 0, 0, 0
			for _, name in pairs(names) do
				if m2.text(name) then
					m2.know(name)
					n = n + 1
					if name:find(" ", 1, true) then spaces = spaces + 1 end
					if name:find("-", 1, true) then hyphens = hyphens + 1 end
					if name:find("'", 1, true) then apostrophes = apostrophes + 1 end
				end
			end
			realms = ("%d, of which with a space %d, a hyphen %d, an apostrophe %d"):format(n, spaces, hyphens, apostrophes)
		end
	end
	fact("connected realms (GetAutoCompleteRealms)", realms)
	local types = {}
	for _, item in ipairs(restrictionTypes()) do types[#types + 1] = item[1] .. " " .. item[2] end
	fact("Enum.AddOnRestrictionType", types[1] and table.concat(types, ", ") or "missing")
	fact("rows below where Restricted(\"chat\") and Restricted(\"addon.Chat\") differ", tostring(disagreements))
end

function m2.clientReport(out)
	facts(out)
	snapshots(out)
	out[#out + 1] = "-- the combat events"
	for _, text in ipairs(fightOrder) do out[#out + 1] = text .. (fights[text] > 1 and "  x" .. fights[text] or "") end
	if not fightOrder[1] then out[#out + 1] = "[not run] fight something, then /aztest m2" end
	out[#out + 1] = "-- what is restricted: each different answer once"
	for _, text in ipairs(rows) do out[#out + 1] = text end
	if rowsDropped > 0 then out[#out + 1] = rowsDropped .. " more, not kept" end
	timeline(out)
end
