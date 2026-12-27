-- What Accord, Threatwarden and Unspoken do today, done with the modules (docs/adr/0009; their main branches of 2026-12-27).
-- The addons are GPL-3.0 and nothing here is their code: Today is what each of them answers, written again from its
-- behaviour, and Moved is the same with the modules. A line that begins with "differs" says where the two are
-- not the same, on purpose. Above all, what an addon has already saved must be found, and not lost.
local realType = type      -- read before any test: `type` of a client may be a fake one

local function env() return getfenv(LibStub.GetLibrary) end
local function lib(name) return LibStub("AzerothLib-" .. name .. "-1.0") end

-- Every result, `nil` included, as one text
local function all(...)
	local out = {}
	for i = 1, select("#", ...) do out[i] = tostring((select(i, ...))) end
	return table.concat(out, ", ")
end

---------------------------------------------------------------------------------------------------------------------
-- The fake client (all names are invented)
---------------------------------------------------------------------------------------------------------------------
local TYPES = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4 }

-- c: name, surname, realm (GetRealmName), normalized (GetNormalizedRealmName), guild, guildRealm, community, chat, states
local function game(c)
	local E = env()
	c.states = {}
	E.UNKNOWNOBJECT = "Unknown Entity"
	E.UnitName = function() return c.name, c.surname end
	E.UnitFullName = function() return c.name, c.surname or c.normalized end
	E.GetNormalizedRealmName = function() return c.normalized end
	E.GetRealmName = function() return c.realm end
	E.IsInGuild = function() return c.guild ~= nil or c.community ~= nil end
	E.GetGuildInfo = function() if c.guild then return c.guild, "Member", 3, c.guildRealm end end
	E.C_Club = { GetGuildClubId = function() return c.community and "77" end, GetClubInfo = function() return { name = c.community } end }
	E.IsLoggedIn = function() return false end
	E.Enum.AddOnRestrictionType = TYPES
	E.C_RestrictedActions = { GetAddOnRestrictionState = function(t) return c.states[t] or 0 end }
	E.C_ChatInfo.InChatMessagingLockdown = function() return c.chat or false end
	for _, name in ipairs({ "Bus", "Timers", "Safe", "Client", "Report" }) do
		load(("AzerothLib-%s-1.0/AzerothLib-%s-1.0.lua"):format(name, name))
	end
	return c
end

-- `late`: GetNormalizedRealmName does not answer yet
local function onRealm(late)
	return game({ name = "Anna", realm = "Kar'Tol Peak", normalized = not late and "Kar'TolPeak" or nil, guild = "The Lamps" })
end
local function onForever() return game({ name = "Anna", surname = "Bell", realm = "", normalized = "", guild = "The Lamps" }) end
local function enter() Client.fire("PLAYER_LOGIN") Client.fire("PLAYER_ENTERING_WORLD", true, false) end

-- Secret values: comparing two of them, joining, indexing, calling, measuring raise; type() gives the hidden type.
local function secrets()
	local E, hidden = env(), setmetatable({}, { __mode = "k" })
	E.type = function(v) return hidden[v] or realType(v) end
	E.issecretvalue = function(v) return hidden[v] ~= nil end
	E.canaccessvalue = function(v) return hidden[v] == nil end
	return function(kind)
		local value = newproxy(true)
		for _, name in ipairs({ "__eq", "__lt", "__le", "__concat", "__index", "__call", "__len" }) do
			getmetatable(value)[name] = function() error("attempt to use a secret value", 2) end
		end
		hidden[value] = kind or "string"
		return value
	end
end

-- The functions the addons ask, in the cases that matter
local function strange(secret)
	local E = env()
	E.C_Test = {
		Fine = function(a) return a, false, nil, 4 end,
		Nothing = function() end,
		Raises = function() error("boom", 0) end,
		Refuses = function() error("this is restricted in combat", 0) end,
		Hidden = function() return secret("number") end,
		HalfHidden = function() return "seen", secret(), 3 end,
	}
end

local function realmKey(text) return (text:gsub("[ %-']", "")) end
local function filled(text) return realType(text) == "string" and text ~= "" and text or nil end

---------------------------------------------------------------------------------------------------------------------
-- Accord
---------------------------------------------------------------------------------------------------------------------
-- Calls: one state of four and the values; the first value only when every result can be read.
local ACCORD_STATE = { ok = "available", secret = "restricted", missing = "missing", error = "error", blocked = "restricted" }

local accordMoved = {}

function accordMoved.First(path, ...)
	local state, value = lib("Safe").Call(path, ...)
	if state ~= "ok" then return nil, ACCORD_STATE[state] end
	return value, "available"
end

-- The realm its saved data is under: as GetNormalizedRealmName writes it, or "Forever". nil: not known yet.
function accordMoved.RealmKey()
	local realm, written = lib("Client").Realm()
	if realm then return written end
	return written == "none" and "Forever" or nil
end

-- The guild's key it has saved, else the one of the module
function accordMoved.GuildKey(guilds)
	local C = lib("Client")
	local guild, realm = C.Guild()
	return C.SavedKey(guilds, (C.GuildKey()), guild and (realm or "Forever") .. "/" .. guild)
end

function accordMoved.IsSelf(sender) return lib("Client").IsPlayer(sender) == true end

local accordToday = {}

function accordToday.Realm()
	return filled(env().GetNormalizedRealmName()) or filled(realmKey(env().GetRealmName() or ""))
end
function accordToday.RealmKey() return accordToday.Realm() or "Forever" end
function accordToday.GuildKey()
	local guild, _, _, realm = env().GetGuildInfo()
	guild = guild or env().C_Club.GetClubInfo().name
	return guild and realmKey(filled(realm) or accordToday.RealmKey()) .. "/" .. guild
end
function accordToday.IsSelf(sender)
	local name, surname = env().UnitName()
	local realm = accordToday.Realm()
	local low = sender:lower()
	if low == name:lower() then return true end
	if not realm then return surname ~= nil and (low == (name .. " " .. surname):lower() or low == (name .. "-" .. surname):lower()) end
	return sender == name .. "-" .. realm
end

it("Accord: guarded calls give the same value and the same state", function()
	onRealm()
	strange(secrets())
	local First = accordMoved.First
	eq(all(First("C_Test.Fine", "x")), "x, available")
	eq(all(First("C_Test.Fine", false)), "false, available", "false is a value")
	eq(all(First("C_Test.Nothing")), "nil, available")
	eq(all(First("C_Test.Nobody")), "nil, missing")
	eq(all(First("C_Nobody.Fine")), "nil, missing")
	eq(all(First("C_Test.Raises")), "nil, error")
	eq(all(First("C_Test.Hidden")), "nil, restricted")
	eq(all(First("C_Test.HalfHidden")), "nil, restricted", "one hidden result hides the first one too")
	eq(all(lib("Safe").Get("C_Test.HalfHidden")), "seen, nil, 3", "its other form, for rows: what can be read")
	-- differs: an error whose words speak of a restriction is "restricted" for Accord. Its text is there to look at.
	eq(all(First("C_Test.Refuses")), "nil, error")
	eq(all(lib("Safe").Call("C_Test.Refuses")), "error, this is restricted in combat")
end)

it("Accord: a protected call that is refused is restricted", function()
	onRealm()
	env().C_Test = { Invite = function() Client.fire("ADDON_ACTION_BLOCKED", "Accord", "Invite()") end }
	eq(ACCORD_STATE[(lib("Safe").Call("C_Test.Invite"))], "restricted")
	-- differs: a refusal that names another addon counts too; Accord counts only its own
	env().C_Test.Invite = function() Client.fire("ADDON_ACTION_BLOCKED", "SomebodyElse", "Invite()") end
	eq(ACCORD_STATE[(lib("Safe").Call("C_Test.Invite"))], "restricted")
end)

it("Accord: its characters, saved under the realm, are found on a realm and on Forever", function()
	for _, start in ipairs({ onRealm, onForever }) do
		LibStub.libs, LibStub.minors = {}, {}
		local g = start()
		enter()
		eq(accordMoved.RealmKey(), accordToday.RealmKey())
		eq(accordMoved.RealmKey(), g.realm == "" and "Forever" or "Kar'TolPeak", "the apostrophe is in its keys")
	end
end)

it("Accord: asked before the client is ready it waits, where today it uses another table for a moment", function()
	local g = onRealm(true)      -- the client is silent since before the module was loaded
	eq(accordMoved.RealmKey(), nil)
	-- differs, for the better: these are the tables of nobody
	eq(accordToday.RealmKey(), "KarTolPeak")
	g.realm = nil
	eq(accordMoved.RealmKey(), nil)
	eq(accordToday.RealmKey(), "Forever")
	g.realm, g.normalized = "Kar'Tol Peak", "Kar'TolPeak"
	enter()
	eq(accordMoved.RealmKey(), "Kar'TolPeak")
	g.normalized = nil      -- a loading screen
	eq(accordMoved.RealmKey(), "Kar'TolPeak")
	eq(accordToday.RealmKey(), "KarTolPeak")
end)

it("Accord: the guild's saved table is found in every case", function()
	local g = onRealm()
	enter()
	local function found(key) return accordMoved.GuildKey({ [key] = { 1 } }) == key and accordToday.GuildKey() == key end
	eq(found("KarTolPeak/The Lamps"), true)
	g.guildRealm = "Storm-Hill"      -- connected realms
	eq(found("StormHill/The Lamps"), true)
	g = onForever()
	LibStub.libs, LibStub.minors = {}, {}
	g = onForever()
	enter()
	eq(found("Forever/The Lamps"), true)
	g.guild, g.community = nil, "The Lamps"
	eq(found("Forever/The Lamps"), true, "GetGuildInfo is late, the community has the name")
	-- differs: a guild met for the first time gets the key of the module, unless the addon builds its own
	eq(accordMoved.GuildKey({}), "/The Lamps")
	eq(accordToday.GuildKey(), "Forever/The Lamps")
end)

it("Accord: with a realm the name of the guild is waited for, not taken from the community", function()
	local g = onRealm()
	g.guild, g.community = nil, "The Lamps"
	enter()
	-- differs: the community does not tell the guild's realm, so the key could be the one of another guild
	eq(accordToday.GuildKey(), "KarTolPeak/The Lamps")
	eq(accordMoved.GuildKey({ ["KarTolPeak/The Lamps"] = { 1 } }), nil)
	g.guild = "The Lamps"
	eq(accordMoved.GuildKey({ ["KarTolPeak/The Lamps"] = { 1 } }), "KarTolPeak/The Lamps")
end)

it("Accord: whose message it is", function()
	local function check(senders)
		for sender, answers in pairs(senders) do
			eq(accordToday.IsSelf(sender), answers[1], sender .. " today")
			eq(accordMoved.IsSelf(sender), answers[2], sender .. " moved")
		end
	end
	onRealm()
	enter()
	check({ ["Anna"] = { true, true }, ["Anna-Kar'TolPeak"] = { true, true }, ["Anna-StormHill"] = { false, false }, ["Zoe"] = { false, false },
		["Zoe-Kar'TolPeak"] = { false, false }, ["Annabel"] = { false, false },
		["Anna-KarTolPeak"] = { false, true } })      -- differs, for the better: the same realm written otherwise
	LibStub.libs, LibStub.minors = {}, {}
	onForever()
	enter()
	check({ ["Anna Bell"] = { true, true }, ["Anna-Bell"] = { true, true }, ["Anna Stone"] = { false, false }, ["Zoe Bell"] = { false, false },
		["Anna"] = { true, false },            -- differs: it may be another Anna; `~= false` is Accord's answer
		["anna bell"] = { true, false } })     -- differs: capitals count. The client gave the name as it is (M2.5)
	eq(lib("Client").IsPlayer("Anna") ~= false, true)
end)

it("Accord: what is restricted, and what it takes for restricted when the client cannot say", function()
	local g = onRealm()
	enter()
	Client.advance(2)
	local C = lib("Client")
	local function any()      -- the first one, in its order
		for _, kind in ipairs({ "Combat", "Encounter", "ChallengeMode", "PvPMatch", "Map" }) do
			if C.Restricted("addon." .. kind) ~= false then return kind end
		end
	end
	eq(any(), nil)
	eq(C.Restricted("chat") ~= false, false)
	g.states[TYPES.Map], g.states[TYPES.Encounter], g.chat = 2, 1, true
	eq(any(), "Encounter")
	eq(C.Restricted("chat") ~= false, true)
	local secret = secrets()
	for _, fn in ipairs({ function() error("no", 0) end, function() return secret("number") end }) do
		env().C_RestrictedActions.GetAddOnRestrictionState = fn
		env().C_ChatInfo.InChatMessagingLockdown = fn
		env().InCombatLockdown = fn
		eq(any(), "Combat", "in doubt it is restricted")
		eq(C.Restricted("chat") ~= false, true)
		eq(C.Restricted("combat") == true, false, "and in no fight")
	end
	env().C_RestrictedActions, env().C_ChatInfo.InChatMessagingLockdown = nil, nil
	eq(any(), nil, "a client without them restricts nothing")
	eq(C.Restricted("chat") ~= false, false)
end)

it("Accord: its report, with the names it gives today", function()
	onForever()
	enter()
	local C = lib("Client")
	local function names()
		local name, surname, realm, written = C.Identity()
		local list = { "Bruna Stone", "Zoe Hill-Forever" }      -- the members it knows
		for _, text in pairs({ name, surname or false, realm or false, written or false, (C.Guild()) or false }) do
			if text then list[#list + 1] = text end
		end
		return list
	end
	local report = lib("Report"):New("Accord", { version = "3.2.1", names = names, keep = { "Forever" }, maxBytes = 60000 })
	for _ = 1, 3 do report:Error("Interface/AddOns/Accord/Core.lua:4: Anna Bell of The Lamps did not answer Bruna Stone") end
	report:Add("Empty", function() return false end)
	report:Add("Sync", function() return { "WoW Forever, asked Zoe Hill, |cffff0000red|r" } end)
	report:Add("Broken", function() error("Interface/AddOns/Accord/Sync.lua:9: Anna") end)
	local text = report:Text()
	for _, name in ipairs({ "Anna", "Bell", "Lamps", "Bruna", "Stone", "Zoe", "Hill", "Empty", "cffff" }) do
		eq(text:find(name, 1, true), nil, name)
	end
	for _, shown in ipairs({ "x3 ", "Interface/AddOns/Accord/Core.lua:4: ", "WoW Forever, asked ", ", red", "== Broken ==\nerror: " }) do
		eq(text:find(shown, 1, true) ~= nil, true, shown)
	end
	eq(report:Clean("no answer from Anna Bell"), "no answer from <name 1> <name 2>", "one line, for its own log")
end)

---------------------------------------------------------------------------------------------------------------------
-- Threatwarden
---------------------------------------------------------------------------------------------------------------------
it("Threatwarden: a read gives the value or nothing, and says why", function()
	onRealm()
	strange(secrets())
	local Safe = lib("Safe")
	local function read(path, ...)      -- value, or nil and why
		local state, value = Safe.Call(path, ...)
		if state == "ok" and value == nil then return nil, "nil" end
		if state ~= "ok" then return nil, state end
		return value, nil
	end
	eq(all(read("C_Test.Fine", 5)), "5, nil")
	eq(all(read("C_Test.Nothing")), "nil, nil")
	eq(all(read("C_Test.Nobody")), "nil, missing")
	eq(all(read("C_Test.Raises")), "nil, error")
	eq(all(read("C_Test.Hidden")), "nil, secret")
	-- differs: when the check itself raises, Threatwarden takes the value for readable, the module for secret
	env().issecretvalue = function() error("no", 0) end
	eq(all(read("C_Test.Fine", 5)), "nil, missing", "nothing on the path can be read")
	eq(all(read(env().C_Test.Fine, 5)), "nil, missing")
end)

it("Threatwarden: reading in a fight makes no garbage", function()
	onRealm()
	env().UnitThreat = function() return true, 3, 100, 90, 5000 end
	local Safe = lib("Safe")
	local function pass()
		for _ = 1, 500 do
			local state, tanking, status, scaled, raw, value = Safe.Call("UnitThreat", "player", "target")
			assert(state == "ok" and tanking and status == 3 and scaled == 100 and raw == 90 and value == 5000)
		end
	end
	local before   -- declared before the warm-up: one more local would run pass one slot higher, and Lua's stack may grow for it
	pass()
	collectgarbage() collectgarbage("stop")
	pass()          -- the collection may have made the stack of Lua smaller: this makes it as large as it needs
	before = collectgarbage("count")
	pass()
	local made = collectgarbage("count") - before
	collectgarbage("restart")
	eq(made < 1, true, ("%.1f kB"):format(made))
end)

it("Threatwarden: combat, and the list of what is restricted", function()
	local g = onRealm()
	enter()
	Client.advance(2)
	local C, Safe = lib("Client"), lib("Safe")
	-- its answer has two parts: in combat, and whether the client could say
	local function lockdown() local on = C.Restricted("combat") return on == true, on ~= nil end
	eq(all(lockdown()), "false, true")
	Client.lockdown = true
	eq(all(lockdown()), "true, true")
	env().InCombatLockdown = function() error("no", 0) end
	eq(all(lockdown()), "false, false")
	env().InCombatLockdown = nil
	eq(all(lockdown()), "false, true")      -- differs: without the function there is no lockdown; Threatwarden says that it does not know
	local function active()
		local out = {}
		for name in pairs(Safe.Copy(Safe.Find("Enum.AddOnRestrictionType")) or {}) do
			if C.Restricted("addon." .. name) then out[#out + 1] = name end
		end
		table.sort(out)
		return table.concat(out, " ")
	end
	eq(active(), "")
	g.states[TYPES.Combat], g.states[TYPES.Map] = 2, 1
	eq(active(), "Combat Map")
end)

it("Threatwarden: no form of the player's name, surname and realm that it hides today is left", function()
	local secret
	for _, start in ipairs({ onRealm, onForever }) do
		LibStub.libs, LibStub.minors = {}, {}
		start()
		enter()
		local E = env()
		-- as today: the raw answers of the client too, which may come before Client says that they are sure
		local function names()
			local list = {}
			local function add(...) for i = 1, select("#", ...) do list[#list + 1] = (select(i, ...)) end end
			local Safe = lib("Safe")
			add((Safe.Get("UnitName", "player")))
			add((select(2, Safe.Get("UnitName", "player"))))
			add((select(2, Safe.Get("UnitFullName", "player"))))
			add((Safe.Get("GetRealmName")))
			add((Safe.Get("GetNormalizedRealmName")))
			return list
		end
		local report = lib("Report"):New("Threatwarden", { names = names })
		local texts = { "Anna did it", "ANNA and anna's pet", "Anna Bell-Kar'TolPeak", "Anna-Bell", "Anna-Kar'TolPeak", "Anna Unknownsurname",
			"Player-4455-0A1B2C3D of Anna" }
		if E.GetRealmName() ~= "" then
			for _, text in ipairs({ "on Kar'Tol Peak", "on Kar'TolPeak", "on KarTolPeak", "on Kar'Tol-Peak", "Someone-Kar'TolPeak" }) do texts[#texts + 1] = text end
		else
			texts[#texts + 1] = "the Bell of Anna"
		end
		for _, text in ipairs(texts) do
			local clean = report:Clean(text):lower()
			for _, name in ipairs({ "anna", "bell", "kar'tol", "kartol", "peak", "someone", "unknownsurname", "0a1b2c3d" }) do
				eq(clean:find(name, 1, true), nil, name .. " in " .. clean .. " from " .. text)
			end
		end
		eq(report:Clean("threat 90% of Annabel's target"), "threat 90% of Annabel's target")
		secret = secret or secrets()
		eq(report:Clean(secret()), "<secret>")
	end
end)

it("Threatwarden: before the login the names are hidden too, when the raw answers are given", function()
	onForever()
	local Safe, C = lib("Safe"), lib("Client")
	eq(all(C.Surname()), "nil, wait", "not sure yet that it is a surname")
	local report = lib("Report"):New("Threatwarden", { names = function() return { (Safe.Get("UnitName", "player")), (select(2, Safe.Get("UnitName", "player"))) } end })
	eq(report:Clean("Anna Bell, Bell"), "<name 1> <name 2>, <name 2>")
end)

it("Threatwarden: a tick stops at its first error, which is kept once with the tick's name", function()
	onRealm()
	local report = lib("Report"):New("Threatwarden")
	local timers = lib("Timers"):New("Threatwarden", { maxFailures = 1, quietErrors = true,
		onError = function(err, key) report:Error("tick " .. tostring(key) .. ": " .. tostring(err)) end })
	local bad, good = 0, 0
	timers:Every(0.25, function() bad = bad + 1 error("boom", 0) end, "threat")
	timers:Every(0.25, function() good = good + 1 end, "sound")
	Client.advance(3)
	eq(bad, 1)
	eq(good > 5, true)
	eq(timers:Waiting("threat"), false)
	-- differs: two entries, the error and that the tick stopped; Threatwarden writes one
	local list = report:Errors()
	eq(#list, 2)
	eq(list[1].message, "tick threat: the repetition stopped: 1 error(s) in a row")
	eq(list[2].message, "tick threat: boom")
end)

---------------------------------------------------------------------------------------------------------------------
-- Unspoken
---------------------------------------------------------------------------------------------------------------------
-- The key of a player it keeps relations with. With a second name it is other players' too: the addon's own rule.
local function unspokenKey(name, second, own)
	if name:find("-", 1, true) then return name end
	if second and second ~= "" then return name .. "-" .. second:gsub(" ", "") end
	return own and own ~= "" and name .. "-" .. own or name
end

it("Unspoken: calls with three states and up to four values", function()
	onRealm()
	strange(secrets())
	local STATE = { ok = "AVAILABLE", missing = "MISSING", secret = "RESTRICTED", error = "RESTRICTED", blocked = "RESTRICTED" }
	local function query(path, ...)
		local state, a, b, c, d = lib("Safe").Call(path, ...)
		if state == "error" or state == "blocked" then a = nil end      -- the text of the error is no value
		return STATE[state], a, b, c, d
	end
	eq(all(query("C_Test.Fine", "x")), "AVAILABLE, x, false, nil, 4")
	eq(all(query("C_Test.Nobody")), "MISSING, nil, nil, nil, nil")
	eq(all(query("C_Test.Raises")), "RESTRICTED, nil, nil, nil, nil")
	eq(all(query("C_Test.HalfHidden")), "RESTRICTED, seen, nil, 3, nil")
end)

it("Unspoken: the relations of a character are found, on a realm and on Forever", function()
	local g = onRealm(true)      -- the client is silent since before the module was loaded
	local C = lib("Client")
	-- its own key, with the realm as the client writes it; nil while it is not known
	local function own()
		local name, surname, realm, written = C.Identity()
		if not name then return nil end
		return unspokenKey(name, surname, realm and written), name
	end
	eq(own(), nil)      -- differs, for the better: today the key is "Anna" for a moment
	eq(unspokenKey("Anna", nil, g.normalized), "Anna")
	g.normalized = "Kar'TolPeak"
	enter()
	eq((own()), "Anna-Kar'TolPeak")
	eq((own()), unspokenKey("Anna", nil, "Kar'TolPeak"))
	eq(C.SavedKey({ ["Anna-Kar'TolPeak"] = { 1 } }, C.PlayerKey(), (own())), "Anna-Kar'TolPeak", "or with SavedKey, over the key of the module")

	LibStub.libs, LibStub.minors = {}, {}
	g = onForever()
	C = lib("Client")
	enter()
	-- today some places give the first name alone, others both names: both keys may be there
	for _, saved in ipairs({ "Anna", "Anna-Bell" }) do
		local key, name = own()
		eq(C.SavedKey({ [saved] = { 1 } }, key, name), saved)
	end
	eq(C.SavedKey({}, (own())), "Anna-Bell", "a new one is Name-Surname, as its keys of other players")
	g.surname = nil
	eq((own()), "Anna")
end)

it("Unspoken: the keys of other players stay the addon's, with the realm of the module", function()
	local g = onRealm()
	enter()
	local _, written = lib("Client").Realm()
	eq(unspokenKey("Zoe", nil, written), "Zoe-Kar'TolPeak")
	eq(unspokenKey("Zoe", "", written), "Zoe-Kar'TolPeak")
	eq(unspokenKey("Zoe", "Storm Hill", written), "Zoe-StormHill")
	eq(unspokenKey("Zoe-StormHill", nil, written), "Zoe-StormHill")
	g.normalized = nil
	_, written = lib("Client").Realm()
	eq(unspokenKey("Zoe", nil, written), "Zoe-Kar'TolPeak", "also during a loading screen")
end)

it("Unspoken: what is restricted, where in doubt it is not", function()
	local g = onRealm()
	enter()
	Client.advance(2)
	local C = lib("Client")
	local function any()
		for _, kind in ipairs({ "Combat", "Encounter", "ChallengeMode", "PvPMatch", "Map" }) do
			if C.Restricted("addon." .. kind) == true then return kind end
		end
	end
	eq(any(), nil)
	g.states[TYPES.PvPMatch], g.chat = 2, true
	eq(any(), "PvPMatch")
	eq(C.Restricted("chat") == true, true)
	env().C_RestrictedActions.GetAddOnRestrictionState = function() error("no", 0) end
	env().C_ChatInfo.InChatMessagingLockdown = function() error("no", 0) end
	eq(any(), nil)
	eq(C.Restricted("chat") == true, false)
end)

it("Unspoken: its errors, by module, in lines for the chat", function()
	onForever()
	enter()
	local C = lib("Client")
	local report = lib("Report"):New("Unspoken", { maxErrors = 30, names = function() return { (C.Name()), (C.Surname()), (C.Guild()) } end })
	-- its Guard: runs a function for a module and keeps what it raises
	local function guard(module, fn, ...)
		local args, n = { ... }, select("#", ...)
		return xpcall(function() return fn(unpack(args, 1, n)) end, function(err) report:Error("[" .. module .. "] " .. tostring(err), "a stack") end)
	end
	for _ = 1, 2 do guard("Relations", function(who) error("no data for " .. who, 0) end, "Anna Bell") end
	Client.advance(5)
	guard("Skies", function() error("late", 0) end)
	eq(guard("Skies", function(a) return a end, 1), true)
	local lines = {}
	for i, e in ipairs(report:Errors()) do lines[i] = ("%dx %s"):format(e.count, e.message:gsub("|", "||")) end
	-- differs, for the better: today the player's own name is in these lines
	eq(table.concat(lines, "; "), "1x [Skies] late; 2x [Relations] no data for <name 1> <name 2>")
	local list = report:Errors()
	eq(list[1].last - list[2].first > 4.5, true)
	eq(list[1].stack, "a stack")
end)

---------------------------------------------------------------------------------------------------------------------
-- Store: their saved variables, opened as the table of docs/adr/0010 says. The shapes are those of the released versions;
-- the values, and the steps, which do what each addon's own do, are written for these tests
---------------------------------------------------------------------------------------------------------------------
local function store()
	load("AzerothLib-Store-1.0/AzerothLib-Store-1.0.lua")
	return lib("Store")
end

-- What the client would write, the keys in one order
local function text(v)
	if realType(v) ~= "table" then return realType(v) == "string" and ("%q"):format(v) or tostring(v) end
	local lines = {}
	for k, x in pairs(v) do lines[#lines + 1] = "[" .. text(k) .. "]=" .. text(x) end
	table.sort(lines)
	return "{" .. table.concat(lines, ",") .. "}"
end

local function relog(name)
	local E = env()
	E[name] = assert(loadstring("return " .. text(E[name])))()
	return text(E[name])
end

local function nothing() end

local ACCORD = { account = "AzerothAccordDB", char = "AzerothAccordCharDB", personal = "AzerothAccordPersonalDB" }
local ACCORD_DEFAULTS = {
	account = { schemaVersion = 6, token = "", chars = {}, mains = {}, guilds = {}, seenPages = {}, settings = { theme = "nebula", effects = true,
		railLabels = false, windowScale = 100, notify = { bank = { chat = true, toast = true, sound = false, off = {} } }, minimap = {} } },
	char = { schemaVersion = 6, ui = { lastView = "roster", columns = {}, byAccount = true }, outbox = {}, groups = { next = 0, apps = {}, mine = {} } },
	personal = { schemaVersion = 6, chars = {}, hidden = { guilds = {}, realms = {} } },
}
local ACCORD_STEPS = {
	account = { nothing, function(db) db.settings = db.settings or {} db.settings.theme = db.settings.theme or "nebula" end, nothing, nothing,
		function(db)      -- the box on screen of the bank, unless every output was off
			local bank = db.settings.notify and db.settings.notify.bank
			if bank and (bank.chat or bank.sound) then bank.toast = true end
		end,
		function(db) db.settings.railLabels = false end },
	char = { nothing, nothing, nothing, function(db) db.groups = db.groups or { next = 0, apps = {}, mine = {} } end, nothing, nothing },
	personal = { nothing, nothing, nothing, nothing, nothing, nothing },      -- the addon has none today, and nobody notices
}

local function accordFile(n)
	return {
		account = { schemaVersion = n, token = "AAAAAAAAAAAAAAAAAAAAAA==", mains = { StormHill = "Player-1-01" },
			chars = { StormHill = { ["Player-1-01"] = { name = "Anna", level = 60, seen = 1.7e9 } } },
			guilds = { ["StormHill/The Lamps"] = { log = { "a;b;c", "d;e;f" }, bank = { [1] = { 4, 5 } } } },
			settings = { theme = "aurora", effects = false, railLabels = true, discord = "anna", notify = { bank = { chat = true, toast = false, sound = false, off = {} } } } },
		char = { schemaVersion = n, ui = { lastView = "bank", columns = { a = 1 }, windowPos = { point = "TOP", x = 1.25, y = -3 } }, outbox = { "message" } },
		personal = { schemaVersion = n, chars = { ["Player-1-01"] = { name = "Anna", parts = { gear = { 1, 2 } } } }, seeded = true },
	}
end

local function openAccord(Store, scope, more)
	local options = { schema = 6, field = "schemaVersion", unnumbered = 0, steps = ACCORD_STEPS[scope] }
	for k, v in pairs(more or {}) do options[k] = v end
	return Store:Open(ACCORD[scope], options)
end

it("Accord: its three saved variables, from every number, without conversion and without loss", function()
	local Store, E = store(), env()
	for n = 0, 6 do
		for scope, name in pairs(ACCORD) do
			local file, expected = accordFile(n ~= 0 and n or nil)[scope], accordFile(6)[scope]
			E[name] = file
			local s = openAccord(Store, scope)
			eq(s.readOnly, nil, s.why)
			s:Fill(ACCORD_DEFAULTS[scope])
			if scope == "account" then
				if n < 5 then expected.settings.notify.bank.toast = true end
				if n < 6 then expected.settings.railLabels = false end
				expected.seenPages, expected.settings.windowScale, expected.settings.minimap = {}, 100, {}
			elseif scope == "char" then
				expected.groups, expected.ui.byAccount = { next = 0, apps = {}, mine = {} }, true
			else
				expected.hidden = { guilds = {}, realms = {} }
			end
			eq(text(E[name]), text(expected), scope .. " " .. n)
			eq(#s.problems, 0)
			-- the next login changes nothing
			local saved = relog(name)
			openAccord(Store, scope):Fill(ACCORD_DEFAULTS[scope])
			eq(relog(name), saved)
		end
	end
	-- the personal data opened without the six empty steps: noticed, and nothing is lost
	E.AzerothAccordPersonalDB = accordFile(3).personal
	eq(openAccord(Store, "personal", { steps = {} }).why, "step 4: missing")
	eq(relog("AzerothAccordPersonalDB"), text(accordFile(3).personal))
end)

it("Accord: a newer file is left as it is, also under its own rules", function()
	local Store = store()
	for scope, name in pairs(ACCORD) do
		local file = accordFile(7)[scope]
		file.future = { { "x" } }
		env()[name] = file
		local before = text(file)
		local s = openAccord(Store, scope)
		eq(s.readOnly, "newer")
		s:Fill(ACCORD_DEFAULTS[scope])
		s.data.token, s.data.chars, s.data.future = "another", {}, nil
		if s.data.settings then s.data.settings.theme = "accord" end
		eq(relog(name), before)
	end
end)

it("Accord: a wrong value goes back to its default and is kept; the token is its own rule", function()
	local Store, E = store(), env()
	local file = accordFile(6)
	file.char.groups = { next = "three", apps = true, mine = {} }
	file.account.token, file.account.guilds = 5, "lost"
	E.AzerothAccordCharDB, E.AzerothAccordDB = file.char, file.account
	local s = openAccord(Store, "char")
	s:Fill(ACCORD_DEFAULTS.char)
	eq(text(s.data.groups), text({ next = 0, apps = {}, mine = {} }))
	eq(#s.data.setAside, 2)      -- differs, for the better: today the two wrong values stay
	s = openAccord(Store, "account")
	s:Fill(ACCORD_DEFAULTS.account)
	eq(s.data.token, "")
	if #s.data.token ~= 24 then s.data.token = ("B"):rep(22) .. "==" end
	eq(#s.data.setAside, 2)      -- differs, for the better: today "lost" is gone
	eq(relog("AzerothAccordDB"):find("lost", 1, true) ~= nil, true)
end)

local WARDEN_DEFAULTS = { schema = 9, settings = { theme = "nebula", monitor = { warning = 82, danger = 91 }, plates = { enabled = true, scale = 1 } },
	profiles = { tank = { monitor = { warning = 82 } } }, sessions = {}, corrupt = {} }

-- the size of the plates was a word: done at every load, before the defaults
local function plates(data)
	local p = type(data.settings) == "table" and data.settings.plates
	if type(p) ~= "table" or p.size == nil then return end
	p.scale, p.size = p.scale or ({ small = 0.8, medium = 1, large = 1.25 })[p.size], nil
end

local function openWarden(Store)
	return Store:Open("AzerothThreatwardenDB", { schema = 9, unnumbered = 0, steps = { nothing, nothing, nothing, nothing,
		function(db)      -- the pair of the old defaults becomes the new one; any other is a choice
			local m = db.settings and db.settings.monitor
			if m and m.warning == 70 and m.danger == 90 then m.warning, m.danger = 82, 91 end
		end,
		nothing, function(db) db.profiles = db.profiles or { tank = { monitor = { warning = db.settings.monitor.warning } } } end, nothing, nothing } })
end

it("Threatwarden: its account data goes up, with the recordings and the size of the plates", function()
	local Store, E = store(), env()
	local sessions = { { id = 1, cols = ("z"):rep(8000), mobs = { { 1, 2 } } }, { id = 2, cols = "short" } }
	for _, order in ipairs({ "right", "wrong" }) do
		E.AzerothThreatwardenDB = { schema = 4, settings = { theme = "warden", monitor = { warning = 70, danger = 90 }, plates = { size = "large" } }, sessions = sessions, unknown = 1 }
		local s = openWarden(Store)
		eq(s.readOnly, nil, s.why)
		eq(s.found, 4)
		if order == "right" then plates(s.data) end
		s:Fill(WARDEN_DEFAULTS)
		plates(s.data)
		eq(s.data.settings.plates.scale, order == "right" and 1.25 or 1, "Fill comes after the addon's own conversion")
		if order == "right" then
			eq(text(E.AzerothThreatwardenDB), text({ schema = 9, settings = { theme = "warden", monitor = { warning = 82, danger = 91 }, plates = { enabled = true, scale = 1.25 } },
				profiles = { tank = { monitor = { warning = 82 } } }, sessions = sessions, corrupt = {}, unknown = 1 }))
		end
	end
	E.AzerothThreatwardenDB = { schema = 10, settings = { plates = { size = "huge" } }, sessions = sessions }
	local before = text(E.AzerothThreatwardenDB)
	local s = openWarden(Store)
	plates(s.data)
	s:Fill(WARDEN_DEFAULTS)
	s.data.sessions[1] = nil
	eq(s.readOnly, "newer")
	eq(relog("AzerothThreatwardenDB"), before)
end)

it("Threatwarden: a wrong table is kept whole", function()
	local Store, E = store(), env()
	local long = {}
	for i = 1, 80 do long["key" .. i] = i end
	E.AzerothThreatwardenDB = { schema = 9, settings = { theme = long } }
	openWarden(Store):Fill(WARDEN_DEFAULTS)
	eq(text(E.AzerothThreatwardenDB.setAside), text({ { path = "settings.theme", value = long } }))      -- differs, for the better: today it is cut to 50 keys
	eq(E.AzerothThreatwardenDB.settings.theme, "nebula")
end)

local UNSPOKEN = { schema = 7, field = "schemaVersion", unnumbered = 0 }
local function openUnspoken(Store, steps)
	local options = { steps = steps }
	for k, v in pairs(UNSPOKEN) do options[k] = v end
	return Store:Open("AzerothUnspokenCharacterDB", options)
end

local function unspokenFile(n)
	return { schemaVersion = n, memory = { uses = { hello = 3 }, recent = {} }, personality = { version = 2, archetype = "sage", traits = { calm = 70 } },
		memories = { version = 3, nextId = 9, entries = { { id = 8, t = 1.7e9, text = "a place" } }, places = {} },
		relationships = { version = 13, npcs = { [1234] = { a = 12, b = -3 } }, players = { ["Zoe-StormHill"] = { user = true } } }, windows = {} }
end

it("Unspoken: a step that raises leaves the data of the character whole", function()
	local Store, E = store(), env()
	E.AzerothUnspokenCharacterDB = unspokenFile(6)
	local steps = { nothing, nothing, nothing, nothing, nothing, nothing, function(db) db.memory.uses = {} db.relationships = nil error("no engine", 0) end }
	local s = openUnspoken(Store, steps)
	Client.errors = {}
	eq(s.readOnly, "failed")
	eq(s.why, "step 7: no engine")
	eq(s.data.memory.uses.hello, 3)
	s.data.relationships = {}
	eq(relog("AzerothUnspokenCharacterDB"), text(unspokenFile(6)))      -- differs, for the better: today half of it is saved
	steps[7] = nothing
	s = openUnspoken(Store, steps)
	eq(s.readOnly, nil)
	eq(relog("AzerothUnspokenCharacterDB"), text(unspokenFile(7)))
end)

it("Unspoken: a part of a newer version is left alone while the rest is saved", function()
	local Store, E = store(), env()
	local file = unspokenFile(7)
	file.relationships.version, file.relationships.npcs[1234].fate = 14, { "new", 1 }
	E.AzerothUnspokenCharacterDB = file
	local before = text(file.relationships)
	local character = openUnspoken(Store)
	local function part(name, schema) return Store:Open(name, { within = character, field = "version", schema = schema, unnumbered = schema }) end
	local relationships, memories = part("relationships", 13), part("memories", 3)
	eq(relationships.readOnly, "newer")
	eq(memories.readOnly, nil)
	character:Fill({ memory = { uses = {}, last = {} }, windows = {}, ui = { page = "" }, relationships = { version = 13, npcs = {}, players = {}, towns = {} } })
	relationships:Fill({ npcs = {}, players = {}, towns = {} })
	relationships.data.npcs[1234].a = 99
	memories.data.nextId = 10
	character.data.memory.uses.hello = 4
	relog("AzerothUnspokenCharacterDB")
	eq(text(E.AzerothUnspokenCharacterDB.relationships), before)
	eq(E.AzerothUnspokenCharacterDB.memories.nextId, 10)
	eq(E.AzerothUnspokenCharacterDB.memory.uses.hello, 4)
	eq(E.AzerothUnspokenCharacterDB.schemaVersion, 7, "the number does not rise because of the module")
end)

it("Unspoken: its settings, with what it converts at every load before the defaults", function()
	local Store, E = store(), env()
	E.AzerothUnspokenDB = { schemaVersion = 7, settings = { locale = "it", chat = { mode = "PREVIEW" },
		ui = { narrator = { reduceMotion = true, alpha = 0.6 }, wheel = { sets = { default = { "WAVE", "BOW" }, mine = { "DANCE" } } } } } }
	local s = Store:Open("AzerothUnspokenDB", { schema = 7, field = "schemaVersion", unnumbered = 0 })
	local ui = s.data.settings.ui
	if ui.animations == nil and ui.narrator.reduceMotion then ui.animations = false end
	s:Fill({ settings = { locale = "en", chat = { mode = "PRIVATE", floodSeconds = 4 }, ui = { animations = true, narrator = { alpha = 0.8, fontSize = 14 },
		wheel = { slices = 8, sets = { default = { "WAVE", "DANCE", "BOW" } } } } } })
	eq(text(E.AzerothUnspokenDB), text({ schemaVersion = 7, settings = { locale = "it", chat = { mode = "PREVIEW", floodSeconds = 4 },
		ui = { animations = false, narrator = { reduceMotion = true, alpha = 0.6, fontSize = 14 },
			-- differs, for the better: today the player's shorter list gets the third emote of the default
			wheel = { slices = 8, sets = { default = { "WAVE", "BOW" }, mine = { "DANCE" } } } } } }))
end)

---------------------------------------------------------------------------------------------------------------------
-- Jobs: the long work of the three addons (docs/adr/0011)
---------------------------------------------------------------------------------------------------------------------
-- work(ms) is the only thing that takes time; frame() is one frame of the game and says how long it was held.
local function work(ms) Client.ms = Client.ms + ms end
local function frame()
	Client.ms, Client.time = Client.ms + 0.5, Client.time + 1 / 64
	local from = Client.ms
	for i = #Client.timers, 1, -1 do
		local timer = Client.timers[i]
		if timer.at <= Client.time then table.remove(Client.timers, i) timer.fn() end
	end
	for _, f in ipairs(Client.frames) do
		if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f, 1 / 64) end
	end
	return Client.ms - from
end
local function frames(n) for _ = 1, n do frame() end end
local function drain()
	local n, longest = 0, 0
	while lib("Jobs").frame.shown do
		n, longest = n + 1, math.max(longest, frame())
		assert(n < 5000, "still working")
	end
	return n, longest
end
local function longWork(opts)
	Client.ms = 5000
	env().debugprofilestop = env().debugprofilestop or function() return Client.ms end
	load("AzerothLib-Jobs-1.0/AzerothLib-Jobs-1.0.lua")
	Client.ms = Client.ms + 0.5
	return lib("Jobs"):New("Addon", opts)
end
-- n units of `ms`, each said in the log
local function part(log, name, n, ms)
	return function(yield)
		for i = 1, n do work(ms) log[#log + 1] = name .. i yield() end
	end
end
local WRITE, CHECK, RECEIVE = 2, 1, 0      -- Accord's three queues as priorities

it("Accord: writing goes before checking and receiving, and a newer job takes the place of the one that waits", function()
	local jobs, log = longWork(), {}
	jobs:Run(part(log, "first", 1, 4), "first", { priority = WRITE })      -- the frame is full
	jobs:Run(part(log, "receive", 2, 1), "receive", { priority = RECEIVE })
	jobs:Run(part(log, "check", 2, 1), "check", { priority = CHECK })
	jobs:Run(part(log, "old", 1, 1), "area", { priority = WRITE })
	jobs:Run(part(log, "new", 1, 1), "area", { priority = WRITE })
	drain()
	eq(table.concat(log, " "), "first1 new1 check1 check2 receive1 receive2")
end)

it("Accord: nothing in combat, in an instance only what a raid needs, and a pause refuses new work", function()
	local inside, paused, log = true, false, {}
	local jobs = longWork({ hold = function(_, options) return paused or (inside and not (options and options.instance)) end })
	local function ask(fn, key, options)      -- its guard against overload, and its 300 jobs at most
		if paused or jobs:Count() >= 300 then return nil end
		return jobs:Run(fn, key, options)
	end
	ask(part(log, "roster", 1, 1), "roster")
	ask(part(log, "raid", 1, 1), "raid", { instance = true })
	eq(table.concat(log, " "), "raid1")
	inside = false
	frames(40)
	eq(table.concat(log, " "), "raid1 roster1", "looked at again after half a second")

	Client.lockdown = true
	ask(part(log, "fight", 1, 1), "fight", { instance = true })
	frames(200)
	eq(#log, 2, "nothing in combat, however long it lasts")
	Client.lockdown = false
	frame()
	eq(log[3], "fight1", "differs, for the better: at the first frame after it")

	paused = true
	eq(ask(part(log, "x", 1, 1), "x"), nil)
	paused, Client.lockdown = false, true
	frame()
	local kept = 0
	for i = 1, 400 do if ask(function() end, i) then kept = kept + 1 end end
	eq(kept, 300)
	Client.lockdown = false
	drain()
	eq(jobs:Count(), 0)
end)

it("Accord: a provider that raises is left out and the others go on, each giving way inside its own part", function()
	local jobs, log = longWork(), {}
	local providers = {
		{ "bags", part(log, "bags", 6, 1) },
		{ "bank", function(yield) work(1) yield() work(5) yield() error("no bank", 0) end },
		{ "mail", part(log, "mail", 6, 1) },
	}
	jobs:Run(function(yield)
		for _, provider in ipairs(providers) do
			local co = coroutine.create(provider[2])
			while coroutine.status(co) ~= "dead" do
				local ok, err = coroutine.resume(co, coroutine.yield)      -- the inner one gives way to this one ...
				if not ok then log[#log + 1] = provider[1] .. " raised: " .. err end
				yield()                                                    -- ... which asks if the frame has room
			end
		end
	end, "collect")
	local _, longest = drain()
	eq(table.concat(log, " "), "bags1 bags2 bags3 bags4 bags5 bags6 bank raised: no bank mail1 mail2 mail3 mail4 mail5 mail6")
	eq(longest <= 4 + 5, true, longest)
	eq(jobs.errorCount, 0)
end)

it("Accord: work that must be done now is the same function, called whole, also inside another job", function()
	local jobs, log = longWork(), {}
	jobs:Run(function(yield)
		part(log, "urgent", 6, 1)(function() end)
		log[#log + 1] = "goes on"
		yield()
	end)
	eq(table.concat(log, " "), "urgent1 urgent2 urgent3 urgent4 urgent5 urgent6 goes on")
end)

it("Threatwarden: slices the same at every run, with a clock that counts instructions", function()
	local count, real, slices = 0, coroutine, {}
	env().debugprofilestop = function() return count / 1000 end      -- a thousand instructions are "a millisecond"
	env().coroutine = setmetatable({ create = function(fn)
		local co = real.create(fn)
		debug.sethook(co, function() count = count + 100 end, "", 100)
		return co
	end }, { __index = real })
	local function build()
		LibStub.libs, LibStub.minors, Client.frames, count = {}, {}, {}, 0
		local jobs, sum, list = longWork({ onMeasure = function(ms) slices[#slices + 1] = ms end }), 0, {}
		count = count + 500
		jobs:Run(function(yield)
			for i = 1, 20000 do
				sum = (sum + i * 7) % 1000
				if i % 50 == 0 then yield() end      -- rows: some fifty at a time, and no more 5,000
			end
			list.sum = sum
		end, "report")
		local n = 0
		while lib("Jobs").frame.shown do count, n = count + 500, n + 1 frame() end
		return list.sum, n
	end
	local sum, n = build()
	eq(sum ~= nil, true)
	eq(n > 5, true, "in many frames: " .. n)
	for i, ms in ipairs(slices) do eq(ms <= 4 + 2, true, "slice " .. i .. ": " .. ms) end
	local again, m = build()
	eq(again .. " in " .. m, sum .. " in " .. n)
end)

it("Threatwarden: a report goes on in a fight, slower, while the summaries wait", function()
	local jobs, log = longWork(), {}
	Client.lockdown = true
	jobs:Run(part(log, "summary", 2, 0.5), "summary")
	jobs:Run(part(log, "report", 8, 0.5), "report", { combat = true })
	local n = 0
	while jobs:Waiting("report") do n = n + 1 eq(frame() <= 1 + 0.5, true) assert(n < 50, "it does not go on") end
	eq(#log, 8, "differs: 1 ms for each frame, and not up to 5,000 rows")
	eq(log[8], "report8")
	Client.lockdown = false
	frame()
	eq(table.concat(log, " ", 9), "summary1 summary2")
end)

it("Threatwarden: what is heavy has a frame of its own, and the caller learns how the build ended", function()
	local answers, waiting, recording = {}, {}, { rows = 40 }
	local function answer(key, ...)
		local done = waiting[key]
		waiting[key] = nil
		if done then answers[#answers + 1] = key .. " " .. all(...) end
	end
	local jobs = longWork({ quietErrors = true, onError = function(_, key) answer(key, nil, "error") end })
	local function build(key, unit)
		waiting[key] = true
		jobs:Run(function(yield)
			for _ = 1, 3 do
				if recording.gone then return answer(key, nil, "deleted") end
				unit()
				yield()
			end
			yield(0)
			work(3)      -- the heavy unit, alone in its frame
			yield(0)
			answer(key, "ready")
		end, key)
	end
	build("fine", function() work(1) end)
	local held = {}
	while jobs:Waiting("fine") do held[#held + 1] = frame() end
	eq(answers[1], "fine ready")
	eq(table.concat(held, " "), "3 0", "alone, though the three units before it left room")
	build("raises", function() work(1) error("no rows", 0) end)
	eq(answers[2], "raises nil, error")
	build("deleted", function() work(3) end)
	recording.gone = true
	drain()
	eq(answers[3], "deleted nil, deleted")
	eq(next(waiting), nil, "nobody waits for ever")
end)

it("Threatwarden: the message of a control effect does not wait behind a report", function()
	onForever()      -- loads Timers
	local jobs, timers, log = longWork(), lib("Timers"):New("Addon"), {}
	jobs:Run(part(log, "report", 40, 1), "report")
	local before = #log
	timers:After(0, function() log[#log + 1] = "message" end)
	frame()
	eq(log[before + 1], "message", "differs, for the better: today it is one more job of the queue")
	eq(jobs:Waiting("report"), true)
end)

it("Unspoken: a change of area drops the one in progress and goes before the encoding", function()
	local jobs, log, live = longWork(), {}, {}
	local function encode()
		jobs:Run(part(log, "text", 12, 1), "encode", { priority = -1 })
	end
	local function change(area)
		jobs:Cancel("area")
		jobs:Run(function(yield)
			live.half = area                       -- what a dropped change left is replaced
			for i = 1, 6 do work(1) log[#log + 1] = area .. i yield() end
			live.area, live.half = area, nil
		end, "area")
	end
	encode()                                       -- at the end of the login: four of its units in this frame
	change("hill")
	frame()
	eq(table.concat(log, " ", 5), "hill1 hill2 hill3 hill4")
	change("wood")
	drain()
	eq(live.area, "wood")
	eq(live.half, nil)
	eq(table.concat(log, " ", 9), "wood1 wood2 wood3 wood4 wood5 wood6 text5 text6 text7 text8 text9 text10 text11 text12")
end)

it("Unspoken: a folder is loaded whole, and what comes after it has a frame of its own", function()
	local jobs, log = longWork(), {}
	local refused
	env().LoadAddOn = function(yield)              -- the files of the folder run inside a call of the client
		work(6)
		refused = not pcall(yield, 0)
		log[#log + 1] = "loaded"
	end
	jobs.quietErrors = true
	jobs:Run(function(yield)
		env().LoadAddOn(yield)
		yield(0)
		work(1)
		log[#log + 1] = "ready"
	end, "area")
	eq(refused, true, "never inside: Lua raises")
	eq(table.concat(log, " "), "loaded")
	eq(jobs.errors[1].kind, "yield", "and the module says it")
	frame()
	eq(table.concat(log, " "), "loaded ready")
end)

it("Unspoken: without frames it works whole, at once", function()
	env().CreateFrame = nil
	local jobs, log = longWork(), {}
	local function change(yield) for i = 1, 3 do log[#log + 1] = i yield() end end
	if not jobs:Run(change, "area") then change(function() end) end
	eq(table.concat(log, " "), "1 2 3")
end)

---------------------------------------------------------------------------------------------------------------------
-- Messages: Accord's, by the queue of the manual (docs/adr/0012). Threatwarden and Unspoken send none to other addons.
---------------------------------------------------------------------------------------------------------------------
-- The queue of docs/wiki/Send-Queue.md for Accord. Returns its `send` and the messages that wait.
local function queue(guild)
	local c = onRealm()
	c.guild = guild or c.guild
	enter()
	env().GetServerTime = function() return math.floor(GetTime()) end
	env().print, env().MyAddonCharDB = function() end, nil
	load("AzerothLib-Comm-1.0/AzerothLib-Comm-1.0.lua")
	local code = readFile("docs/wiki/Send-Queue.md"):match("```lua\n(.-)```"):gsub("\nsend%(.*$", "\nreturn send, waiting\n")
	local send, waiting = setfenv(assert(loadstring(code, "@Send-Queue")), env())("MyAddon", {})
	Client.advance(12)
	return c, send, waiting
end
local DAY = 86400

it("Accord: an application by whisper arrives while the guild's history leaves, also at an addon with AceComm or v0.1.0", function()
	local _, send = queue()
	Client.perPrefix = true
	local results = {}
	local function done(name) return function(result) results[name] = result end end
	local application, history = ("ap"):rep(3000), ("h"):rep(40000)
	lib("Comm"):Send("MyAddon", history, "GUILD", nil, "BULK", done("history"))      -- its sync has a sending of its own
	send(application, "WHISPER", "Bea", "NORMAL", DAY, nil, done("application"))
	send("ballot", "GUILD", nil, "ALERT", DAY, "ballot:7", done("ballot"))
	Client.advance(30)
	eq(results.application, 0)
	eq(results.ballot, 0, "today it waits for the history, or not, as the order of a table has it")
	Client.advance(200)
	eq(results.history, 0)
	-- the same pieces, read by clients of older versions
	for _, reader in ipairs({ "AceComm", "v0.1.0" }) do
		local E, heard = newClient(), {}
		local function hear(text) heard[#heard + 1] = text end
		if reader == "AceComm" then
			E.loadAce().RegisterComm({}, "MyAddon", function(_, text) hear(text) end)
		else
			E.load("v0.1.0/AzerothLib-Comm-1.0/AzerothLib-Comm-1.0.lua")
			E.LibStub("AzerothLib-Comm-1.0"):Register("MyAddon", hear)
		end
		for _, m in ipairs(Client.sent) do E.Client.hear("MyAddon", m.text, m.dist, "Anna") end
		table.sort(heard)
		eq(#heard, 3, reader)
		eq(heard[1], application, reader)
		eq(heard[2], "ballot", reader)
		eq(heard[3], history, reader)
	end
end)

it("Accord: a vote given while the chat is closed leaves once when it opens, the latest one of its key", function()
	local c, send, waiting = queue()
	local log = {}
	local function done(name) return function(result) log[#log + 1] = name .. ":" .. result end end
	c.chat = true
	send("vote yes", "WHISPER", "Bea", "NORMAL", DAY, "vote:12", done("yes"))
	send("kudos", "WHISPER", "Carl", "BULK", DAY, nil, done("kudos"))
	send("vote no", "WHISPER", "Bea", "NORMAL", DAY, "vote:12", done("no"))
	Client.advance(300)
	eq(#Client.sent, 0)
	eq(#waiting, 2)
	c.chat = false
	Client.advance(6)
	eq(table.concat(log, " "), "yes:replaced no:0 kudos:0")
	eq(#Client.sent, 2)
	eq(Client.sent[1].text, "vote no")
end)

it("Accord: a queue of the last release is brought over by the addon, field by field", function()
	-- differs: today up to 200 messages wait and an ack or a lifetime is of each type; here MAX and the seconds are the addon's to set
	local _, send, waiting = queue()
	local before = { { kind = "KUDOS", dist = "WHISPER", target = "Bea", payload = "k1", at = GetTime() - 100 },
		{ kind = "QUIZ", dist = "WHISPER", target = "Bea", payload = "q1", at = GetTime() - 2 * DAY } }
	for _, m in ipairs(before) do
		local left = m.at + DAY - GetTime()
		if left > 0 then send(m.payload, m.dist, m.target, "NORMAL", left) end
	end
	Client.advance(5)
	eq(#Client.sent, 1)
	eq(Client.sent[1].text, "k1")
	eq(#waiting, 0)
end)

it("Threatwarden and Unspoken: with the modules they take, nothing is sent and no prefix is registered", function()
	onRealm()
	enter()
	for _, name in ipairs({ "Store", "Jobs" }) do load(("AzerothLib-%s-1.0/AzerothLib-%s-1.0.lua"):format(name, name)) end
	Client.advance(30)
	eq(next(Client.registered), nil)
	eq(Client.calls, 0)
end)

---------------------------------------------------------------------------------------------------------------------
-- Texts of other players: Accord's, by the code of the manual (docs/adr/0013). Threatwarden and Unspoken read none.
---------------------------------------------------------------------------------------------------------------------
-- The `read` and `write` of docs/wiki/Texts-From-Others.md, and the client's functions.
local function texts()
	onRealm()
	enter()
	local U = loadEncoding()
	env().print = function() end
	for _, name in ipairs({ "Comm", "Safe" }) do load(("AzerothLib-%s-1.0/AzerothLib-%s-1.0.lua"):format(name, name)) end
	local code = readFile("docs/wiki/Texts-From-Others.md"):match("```lua\n(.-)```") .. "\nreturn read, write\n"
	local read, write = setfenv(assert(loadstring(code, "@Texts-From-Others")), env())("MyAddon", {})
	return read, write, U
end

-- A message as the released versions write it, from its description: <version>|<TYPE>|Base64(flag, CBOR), the flag 1 when it is
-- compressed. `old` reads it, as an addon keeps its own reader next to the new one.
local function oldText(U, version, kind, body)
	local cbor = U.SerializeCBOR(body)
	local small = U.CompressString(cbor, 0)
	if #cbor > 120 and #small < #cbor then return version .. "|" .. kind .. "|" .. U.EncodeBase64("\1" .. small) end
	return version .. "|" .. kind .. "|" .. U.EncodeBase64("\0" .. cbor)
end
local function old(U, text, version)
	local v, kind, body = text:match("^(%d+)|([A-Z][A-Z0-9]*)|(.*)$")
	if not v then return nil, "shape" end
	if tonumber(v) ~= version then return nil, tonumber(v) > version and "newer" or "version" end
	local ok, raw = pcall(U.DecodeBase64, body)
	if not ok then return nil, "base64" end
	local cbor = raw:sub(2)
	if raw:byte(1) == 1 then ok, cbor = pcall(U.DecompressString, cbor, 0) if not ok then return nil, "inflate" end end
	local fine, data = pcall(U.DeserializeCBOR, cbor)
	if not fine then return nil, "cbor" end
	return data, kind
end

it("Accord: its texts of today are foreign to the code of the manual, and its own reader goes on reading them", function()
	local read, write, U = texts()
	local list = {}
	for i = 1, 30 do list[i] = { id = ("Player-1-%08X"):format(i), name = "Member" .. i, level = i } end
	for _, body in ipairs({ { s = "1:4f:2", av = "1.0.1" }, { s = "accounts", r = list } }) do
		local text = oldText(U, 2, "REC", body)
		local data, why = read(text)
		eq(data, nil)
		eq(why, "foreign")
		data, why = old(U, text, 2)
		eq(why, "REC")
		eq(data.s, body.s)
		eq(#(data.r or {}), #(body.r or {}))
	end
	-- and the other way round: a released version drops a new text without an error
	eq(select(2, old(U, write({ s = "1:4f:2" }), 2)), "shape")
	-- the texts a player copied out of the released versions
	eq(select(2, read("AZACCORD3:0a1b2c3d:AKFhAQ==")), "foreign")
	eq(select(2, read("ACL2:eNpjYGRiZmFlAwAAKQAW")), "foreign")
end)

it("Accord: what differs with the code of the manual, on a damaged text and on a deep one", function()
	local read, write, U = texts()
	-- differs: a character changed in a message that is not compressed is another table today, and refused by the new code
	local body = { s = "1:4f:2", av = "1.0.1" }
	local text, wrong = oldText(U, 2, "HELLO", body), 0
	for at = 9, #text do
		for _, other in ipairs({ "A", "b", "7", "/" }) do
			local ok, data = pcall(old, U, text:sub(1, at - 1) .. other .. text:sub(at + 1), 2)
			if ok and type(data) == "table" and (data.s ~= body.s or data.av ~= body.av) then wrong = wrong + 1 end
		end
	end
	eq(wrong > 20, true, wrong .. " wrong tables")
	text = write(body)
	for at = 1, #text do
		for _, other in ipairs({ "A", "b", "7", "/" }) do
			if text:sub(at, at) ~= other then eq(read(text:sub(1, at - 1) .. other .. text:sub(at + 1)), nil, tostring(at)) end
		end
	end
	-- its limits, 16 KB and 8 tables, are those of the page: what it sends today can be written
	local deep = { s = "x", r = { { { { { { { 1 } } } } } } } }
	eq(type(write(deep)), "string")
	eq(write({ deep }), nil)
end)
