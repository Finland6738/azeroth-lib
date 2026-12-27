-- What Accord, Threatwarden and Unspoken do today, done with the modules (docs/adr/0009; their main branches of 2026-12-27).
-- The addons are GPL-3.0 and nothing here is their code: Today is what each of them answers, written again from its
-- behaviour, and Moved is the same with Safe, Client, Report and Timers. A line that begins with "differs" says where the two are
-- not the same, on purpose. Above all, a key an addon has already saved must be found.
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
	return C.Find(guilds, (C.GuildKey()), guild and (realm or "Forever") .. "/" .. guild)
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
	local report = lib("Report"):New("Accord", { version = "3.2.1", names = names, keep = { "Forever" }, limit = 60000 })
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
	pass()
	collectgarbage() collectgarbage("stop")
	local before = collectgarbage("count")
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
	local list = report:List()
	eq(#list, 2)
	eq(list[1].text, "tick threat: the repetition stopped: 1 error(s) in a row")
	eq(list[2].text, "tick threat: boom")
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
	eq(C.Find({ ["Anna-Kar'TolPeak"] = { 1 } }, C.PlayerKey(), (own())), "Anna-Kar'TolPeak", "or with Find, over the key of the module")

	LibStub.libs, LibStub.minors = {}, {}
	g = onForever()
	C = lib("Client")
	enter()
	-- today some places give the first name alone, others both names: both keys may be there
	for _, saved in ipairs({ "Anna", "Anna-Bell" }) do
		local key, name = own()
		eq(C.Find({ [saved] = { 1 } }, key, name), saved)
	end
	eq(C.Find({}, (own())), "Anna-Bell", "a new one is Name-Surname, as its keys of other players")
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
	local report = lib("Report"):New("Unspoken", { errors = 30, names = function() return { (C.Name()), (C.Surname()), (C.Guild()) } end })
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
	for i, e in ipairs(report:List()) do lines[i] = ("%dx %s"):format(e.count, e.text:gsub("|", "||")) end
	-- differs, for the better: today the player's own name is in these lines
	eq(table.concat(lines, "; "), "1x [Skies] late; 2x [Relations] no data for <name 1> <name 2>")
	local list = report:List()
	eq(list[1].last - list[2].first > 4.5, true)
	eq(list[1].stack, "a stack")
end)
