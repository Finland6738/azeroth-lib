local FILE = "AzerothLib-Client-1.0/AzerothLib-Client-1.0.lua"
local realType, unpack = type, unpack      -- read before any test: `type` of a client may be a fake one

local function env() return getfenv(LibStub.GetLibrary) end

---------------------------------------------------------------------------------------------------------------------
-- The fake client (all names are invented)
---------------------------------------------------------------------------------------------------------------------
-- What docs/adr/0007 tells of the client. The fields of `c` may change while a test runs:
--   name, surname, realm (as GetRealmName gives it), normalized (GetNormalizedRealmName), guild, guildRealm, inGuild,
--   community (the name in C_Club), chat (InChatMessagingLockdown), states (type -> 0, 1, 2), calls (functions called)
local TYPES = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5 }

local function newGame(c)
	local E = env()
	c.states, c.calls = {}, 0
	local function counted(fn) return function(...) c.calls = c.calls + 1 return fn(...) end end
	E.UNKNOWNOBJECT = "Unknown Entity"
	E.UnitName = counted(function() return c.name, nil end)
	E.UnitFullName = counted(function() return c.name, c.surname or c.normalized end)
	E.GetNormalizedRealmName = counted(function() return c.normalized end)
	E.GetRealmName = counted(function() return c.realm end)
	E.IsInGuild = counted(function() if c.inGuild == nil then return c.guild ~= nil end return c.inGuild end)
	E.GetGuildInfo = counted(function()
		if c.guild then return c.guild, "Member", 3, c.guildRealm end
	end)
	E.C_Club = {
		GetGuildClubId = counted(function() return c.community and "77" or nil end),
		GetClubInfo = counted(function(id) assert(id == "77") return { name = c.community } end),
	}
	E.IsLoggedIn = function() return c.loggedIn or false end
	E.Enum.AddOnRestrictionType = TYPES
	E.C_RestrictedActions = { GetAddOnRestrictionState = counted(function(t) return c.states[t] or 0 end) }
	E.C_ChatInfo.InChatMessagingLockdown = counted(function() return c.chat or false end)
	return c
end

local function realmGame()
	return newGame({ name = "Anna", realm = "Storm Hill", normalized = "StormHill", guild = "The Lamps" })
end
-- WoW Forever: no realm, a surname
local function foreverGame()
	return newGame({ name = "Anna", surname = "Bell", realm = "", normalized = "", guild = "The Lamps" })
end

local function newClient(early)
	load(FILE)
	if not early then Client.fire("PLAYER_ENTERING_WORLD", true, false) end
	return LibStub("AzerothLib-Client-1.0")
end

-- Every result, `nil` included, as one text
local function all(...)
	local out = {}
	for i = 1, select("#", ...) do out[i] = tostring((select(i, ...))) end
	return table.concat(out, ", ")
end

local function lacks(text, part, note)
	if text:find(part, 1, true) then error((note or "") .. " should not be there: " .. part .. " in " .. text, 2) end
end

-- A listener that writes what it hears
local function hearing(C)
	local log = {}
	local function fn(what, value, why) log[#log + 1] = what .. "=" .. tostring(value) .. (why and " " .. why or "") end
	eq(C.Listen(fn), true)
	return log, fn
end
local function said(log)
	table.sort(log)      -- the order of what changes together is not promised
	local text = table.concat(log, "; ")
	for i = #log, 1, -1 do log[i] = nil end
	return text
end

-- Secret values: comparing two of them, joining, indexing, calling, measuring raise; type() gives the hidden type.
local function newSecrets()
	local E = env()
	local hidden = setmetatable({}, { __mode = "k" })
	local meta = {}
	for _, name in ipairs({ "__eq", "__lt", "__le", "__concat", "__index", "__newindex", "__call", "__len", "__unm" }) do
		meta[name] = function() error("attempt to use a secret value", 2) end
	end
	E.type = function(v) return hidden[v] or realType(v) end
	E.issecretvalue = function(v) return hidden[v] ~= nil end
	E.canaccessvalue = function(v) return hidden[v] == nil end
	E.canaccesstable = function(v) return hidden[v] == nil end
	return function(kind)
		local value = newproxy(true)
		for name, fn in pairs(meta) do getmetatable(value)[name] = fn end
		hidden[value] = kind or "string"
		return value
	end, function(v) return hidden[v] ~= nil end
end

---------------------------------------------------------------------------------------------------------------------
-- Who: with realms
---------------------------------------------------------------------------------------------------------------------
it("with a realm: the parts and the two keys", function()
	realmGame()
	local C = newClient()
	eq(all(C.Name()), "Anna")
	eq(all(C.Surname()), "nil, none", "the second result of UnitFullName is the realm here")
	eq(all(C.Realm()), "StormHill, StormHill")
	eq(all(C.Guild()), "The Lamps, StormHill, StormHill")
	eq(all(C.PlayerKey()), "Anna-StormHill")
	eq(all(C.GuildKey()), "StormHill/The Lamps")
end)

it("one form for every way a realm is written", function()
	local g = realmGame()
	local C = newClient()
	for _, way in ipairs({ { "Kar'Tol Peak", "Kar'TolPeak" }, { "Kar'Tol Peak", nil }, { "Kar-Tol Peak", "KarTolPeak" },
		{ nil, "KarTolPeak" }, { "", "Kar'Tol-Peak" } }) do
		g.realm, g.normalized = way[1], way[2]
		eq(C.PlayerKey(), "Anna-KarTolPeak")
		eq(C.GuildKey(), "KarTolPeak/The Lamps")
	end
	g.realm, g.normalized = "Kar'Tol Peak", "Kar'TolPeak"
	eq(all(C.Realm()), "KarTolPeak, Kar'TolPeak")
	g.normalized = nil
	LibStub.libs, LibStub.minors = {}, {}      -- a client that never gave the other spelling: that one is remembered
	C = newClient()
	eq(all(C.Realm()), "KarTolPeak, Kar'Tol Peak")
	g.realm = "Città à Mare"      -- bytes that some systems take for a space
	eq(C.Realm(), "CittààMare")
end)

it("connected realms: the guild keeps its own realm, the player theirs", function()
	local g = realmGame()
	g.guildRealm = "Kar'TolPeak"
	local C = newClient()
	eq(all(C.Guild()), "The Lamps, KarTolPeak, Kar'TolPeak")
	eq(C.GuildKey(), "KarTolPeak/The Lamps")
	eq(C.PlayerKey(), "Anna-StormHill")
	-- a character of the guild's realm, for whom the client leaves the guild's realm out, has the same key
	g.guildRealm, g.realm, g.normalized = nil, "Kar'Tol Peak", "Kar'TolPeak"
	eq(C.GuildKey(), "KarTolPeak/The Lamps")
	g.guildRealm = ""
	eq(C.GuildKey(), "KarTolPeak/The Lamps")
end)

---------------------------------------------------------------------------------------------------------------------
-- Who: without realms
---------------------------------------------------------------------------------------------------------------------
it("without a realm: the surname, and keys that say there is no realm", function()
	local g = foreverGame()
	local C = newClient()
	eq(all(C.Name()), "Anna")
	eq(all(C.Surname()), "Bell")
	eq(all(C.Realm()), "nil, none")
	eq(all(C.Guild()), "The Lamps")
	eq(all(C.PlayerKey()), "Anna Bell-")
	eq(all(C.GuildKey()), "/The Lamps")
	g.surname = nil
	eq(all(C.Surname()), "nil, none")
	eq(C.PlayerKey(), "Anna-")
	g.realm, g.normalized = nil, nil      -- nil instead of an empty text
	eq(C.PlayerKey(), "Anna-")
end)

it("without a realm: name and surname given together are the same character", function()
	local g = foreverGame()
	local C = newClient()
	for _, way in ipairs({ { "Anna Bell", nil }, { "Anna Bell", "Bell" }, { "Anna", "Bell" } }) do
		g.name, g.surname = way[1], way[2]
		eq(C.Name(), "Anna")
		eq(C.Surname(), "Bell")
		eq(C.PlayerKey(), "Anna Bell-")
		eq(C.IsPlayer("Anna Bell"), true)
	end
end)

it("without a realm: the guild's name from its community when GetGuildInfo gives none", function()
	local g = foreverGame()
	g.guild, g.inGuild, g.community = nil, true, "The Lamps"
	local C = newClient()
	eq(C.GuildKey(), "/The Lamps")
	g.community = nil
	eq(all(C.GuildKey()), "nil, wait")
	-- with realms a missing name is a late one, and the community does not know the guild's realm
	g.community, g.realm, g.normalized, g.surname = "The Lamps", "Storm Hill", "StormHill", nil
	eq(all(C.GuildKey()), "nil, wait")
end)

it("without a realm: a realm of the guild is not used", function()
	local g = foreverGame()
	g.guildRealm = "Bell"
	eq(newClient().GuildKey(), "/The Lamps")
end)

it("a key without a realm is never one with a realm", function()
	local g = newGame({})
	local C = newClient()
	local parts = { "A", "B", "A-B", "A B", "Forever", "A/B", "/", "-", "A-", "/A", "'" }
	local with, without = {}, {}
	for _, name in ipairs(parts) do
		for _, other in ipairs(parts) do
			g.name, g.guild, g.surname, g.realm, g.normalized = name, name, nil, other, other
			if C.Realm() then with["player " .. C.PlayerKey()], with["guild " .. C.GuildKey()] = true, true end
			g.surname, g.realm, g.normalized = other, "", ""
			without["player " .. C.PlayerKey()], without["guild " .. C.GuildKey()] = true, true
		end
	end
	local n = 0
	for key in pairs(with) do n = n + 1 eq(without[key], nil, key) end
	eq(n, 84)
end)

---------------------------------------------------------------------------------------------------------------------
-- Late, missing, raising, secret
---------------------------------------------------------------------------------------------------------------------
it("asked too early a key is nil, not a wrong one, and a listener hears when it is ready", function()
	local g = realmGame()
	g.name, g.realm, g.normalized, g.guild, g.inGuild = "Unknown Entity", "", nil, nil, false
	local C = newClient(true)
	eq(all(C.Name()), "nil, wait")
	eq(all(C.Realm()), "nil, wait", "an empty realm before the login is no answer")
	eq(all(C.Surname()), "nil, wait")
	eq(all(C.PlayerKey()), "nil, wait")
	eq(all(C.GuildKey()), "nil, wait")
	local log = hearing(C)
	g.name = "Anna"
	eq(all(C.PlayerKey()), "nil, wait")
	g.realm, g.normalized = "Storm Hill", "StormHill"
	eq(C.PlayerKey(), "Anna-StormHill", "with a realm there is nothing to wait for")
	Client.fire("PLAYER_LOGIN")
	eq(said(log), "player=Anna-StormHill")
	g.inGuild = true
	Client.fire("PLAYER_ENTERING_WORLD", true, false)
	eq(said(log), "", "in a guild whose name is not known")
	g.guild = "The Lamps"
	Client.fire("GUILD_ROSTER_UPDATE", false)
	eq(said(log), "guild=StormHill/The Lamps")
end)

it("without a realm the keys wait for PLAYER_ENTERING_WORLD", function()
	foreverGame()
	local C = newClient(true)
	eq(all(C.PlayerKey()), "nil, wait")
	eq(all(C.GuildKey()), "nil, wait")
	local log = hearing(C)
	Client.fire("PLAYER_LOGIN")
	eq(said(log), "")
	Client.fire("PLAYER_ENTERING_WORLD", true, false)
	eq(said(log), "guild=/The Lamps; player=Anna Bell-")
end)

it("an addon loaded on demand after the login has its keys at once", function()
	foreverGame().loggedIn = true
	eq(newClient(true).PlayerKey(), "Anna Bell-")
end)

it("a name that comes without any event is found by looking again", function()
	local g = foreverGame()
	g.guild, g.inGuild = nil, true
	local C = newClient()
	local log = hearing(C)
	Client.advance(20)
	eq(said(log), "")
	g.guild = "The Lamps"
	Client.advance(5.2)
	eq(said(log), "guild=/The Lamps")
	Client.advance(2)
	eq(#Client.timers, 0, "nothing is left to wait for")
end)

it("joining, leaving and losing a guild for a moment", function()
	local g = realmGame()
	g.guild = nil
	local C = newClient()
	eq(all(C.GuildKey()), "nil, none")
	local log = hearing(C)
	g.guild = "The Lamps"
	Client.fire("PLAYER_GUILD_UPDATE", "player")
	eq(said(log), "guild=StormHill/The Lamps")
	g.guild, g.inGuild = nil, true
	Client.fire("GUILD_ROSTER_UPDATE", false)
	eq(said(log), "guild=nil wait")
	g.inGuild = false
	Client.fire("PLAYER_GUILD_UPDATE", "player")
	eq(said(log), "", "not believed at once from who had a guild")
	eq(all(C.GuildKey()), "nil, wait")
	Client.advance(3)
	eq(said(log), "guild=nil none")
	eq(all(C.GuildKey()), "nil, none")
end)

---------------------------------------------------------------------------------------------------------------------
-- "No guild" at a loading screen
---------------------------------------------------------------------------------------------------------------------
-- What WoW Forever did on 2026-12-27 as a player in a guild entered a dungeon (seconds since the addon loaded):
--   653.22 ADDON_RESTRICTION_STATE_CHANGED (Map to 1): IsInGuild says no, and Listen told "none"
--   653.64 PLAYER_GUILD_UPDATE: the guild is there again
--   653.66 INITIAL_CLUBS_LOADED, PLAYER_ENTERING_WORLD
-- The game did not say whether PLAYER_LEAVING_WORLD came, or when: `leaving` is "before" or "after" the client stops saying
-- that there is a guild, or "never". during() runs while the client says that there is none. after: the guild that is there
-- afterwards, false for none; without it the same one.
local LEAVING = { "never", "before", "after" }

local function loadingScreen(g, leaving, during, after)
	local guild = g.guild
	if after == false then guild = nil else guild = after or guild end
	if leaving == "before" then Client.fire("PLAYER_LEAVING_WORLD") end
	g.guild, g.inGuild = nil, false
	g.states[TYPES.Map] = 1
	Client.fire("ADDON_RESTRICTION_STATE_CHANGED", TYPES.Map, 1)
	if leaving == "after" then Client.fire("PLAYER_LEAVING_WORLD") end
	if during then during() end
	Client.advance(0.4)
	g.guild = guild
	g.inGuild = guild and true or false
	Client.fire("PLAYER_GUILD_UPDATE", "player")
	g.states[TYPES.Map] = 2
	Client.fire("INITIAL_CLUBS_LOADED")
	Client.fire("PLAYER_ENTERING_WORLD", false, false)
	Client.advance(5)
end

-- The client as it is after a login, with its guild. Returns the module.
local function loggedIn()
	local C = newClient(true)
	Client.fire("PLAYER_LOGIN")
	Client.fire("PLAYER_ENTERING_WORLD", true, false)
	return C
end

for _, leaving in ipairs(LEAVING) do
	it("a loading screen never tells who has a guild that there is none: PLAYER_LEAVING_WORLD " .. leaving, function()
		for _, game in ipairs({ foreverGame, realmGame }) do
			LibStub.libs, LibStub.minors = {}, {}
			local g = game()
			local C = loggedIn()
			local key, player = C.GuildKey(), C.PlayerKey()
			local log, fn = hearing(C)
			local late = {}
			loadingScreen(g, leaving, function()
				eq(all(C.Guild()), "nil, wait")
				eq(all(C.GuildKey()), "nil, wait")
				eq(C.PlayerKey(), player, "the player's key stays")
				eq(C.IsPlayer("Zoe"), false)
				C.Listen(function(what, value, why) if what == "guild" then late[#late + 1] = value or why end end, true)
			end)
			eq(said(log), "addon.Map=true", "nothing of the guild, nothing of the player")
			eq(C.GuildKey(), key)
			eq(table.concat(late, ", "), "wait, " .. key, "one that began to listen in the middle")
			C.Unlisten(fn)
		end
	end)

	it("a loading screen for who has no guild: the listener hears nothing, PLAYER_LEAVING_WORLD " .. leaving, function()
		local g = foreverGame()
		g.guild = nil
		local C = loggedIn()
		local log = hearing(C)
		eq(all(C.GuildKey()), "nil, none")
		loadingScreen(g, leaving, function()
			eq(all(C.GuildKey()), leaving == "never" and "nil, none" or "nil, wait")
		end)
		eq(said(log), "addon.Map=true")
		eq(all(C.GuildKey()), "nil, none")
	end)

	it("a loading screen that changes the guild: only the new one, or none after a moment, PLAYER_LEAVING_WORLD " .. leaving, function()
		local g = foreverGame()
		local C = loggedIn()
		local log = hearing(C)
		loadingScreen(g, leaving, nil, "The Owls")
		eq(said(log), "addon.Map=true; guild=/The Owls")
		g.states[TYPES.Map] = 0
		Client.fire("ADDON_RESTRICTION_STATE_CHANGED", TYPES.Map, 0)
		loadingScreen(g, leaving, nil, false)
		eq(said(log), "addon.Map=false; addon.Map=true; guild=nil none", "removed from the guild while the screen was up")
		eq(all(C.GuildKey()), "nil, none")
	end)
end

it("a long loading screen in which little is asked is not a moment, also without PLAYER_LEAVING_WORLD", function()
	local g = foreverGame()
	local C = loggedIn()
	local log = hearing(C)
	loadingScreen(g, "never", function()
		Client.time = Client.time + 30      -- no timer runs while the screen is up
		Client.fire("GUILD_ROSTER_UPDATE", false)
		eq(all(C.GuildKey()), "nil, wait")
		eq(all(C.GuildKey()), "nil, wait", "asked twice at one time: one moment")
	end)
	eq(said(log), "addon.Map=true")
end)

it("a long loading screen with PLAYER_LEAVING_WORLD: nothing is believed, however often it is asked", function()
	local g = foreverGame()
	local C = loggedIn()
	local log = hearing(C)
	loadingScreen(g, "before", function()
		for _ = 1, 10 do
			Client.advance(3)
			eq(all(C.GuildKey()), "nil, wait")
		end
	end)
	eq(said(log), "addon.Map=true")
end)

-- The login of the same day: IsInGuild says no while the addons load, yes at PLAYER_LOGIN, and the name comes later.
it("a login: no \"none\" for who is in a guild", function()
	local g = foreverGame()
	g.guild, g.inGuild = nil, false
	local C = newClient(true)
	local log = hearing(C)
	Client.fire("PLAYER_GUILD_UPDATE", "player")
	g.inGuild = true
	Client.fire("PLAYER_LOGIN")
	Client.fire("PLAYER_ENTERING_WORLD", true, false)
	g.inGuild = false                       -- also just after entering it
	Client.fire("GUILD_ROSTER_UPDATE", false)
	eq(all(C.GuildKey()), "nil, wait")
	Client.advance(0.4)
	g.guild, g.inGuild = "The Lamps", nil
	Client.fire("PLAYER_GUILD_UPDATE", "player")
	Client.advance(5)
	eq(said(log), "guild=/The Lamps; player=Anna Bell-")
end)

it("a login with no guild: \"none\" at PLAYER_ENTERING_WORLD", function()
	foreverGame().guild = nil
	local C = newClient(true)
	local log = hearing(C)
	Client.fire("PLAYER_LOGIN")
	Client.fire("PLAYER_ENTERING_WORLD", true, false)
	eq(said(log), "guild=nil none; player=Anna Bell-")
end)

it("a /reload: nothing about the guild but its key", function()
	local g = foreverGame()
	local C = newClient(true)
	local log = hearing(C)
	Client.fire("PLAYER_LOGIN")
	Client.fire("PLAYER_ENTERING_WORLD", false, true)
	Client.advance(5)
	eq(said(log), "guild=/The Lamps; player=Anna Bell-")
	-- and the guild is known: a loading screen right after is believed no more than a later one
	loadingScreen(g, "never")
	eq(said(log), "addon.Map=true")
	eq(C.GuildKey(), "/The Lamps")
end)

it("a first question in the middle of a loading screen is answered \"wait\": the module had asked already", function()
	for _, start in ipairs({ "login", "on demand", "a loading screen" }) do
		LibStub.libs, LibStub.minors = {}, {}
		local g = foreverGame()
		local C
		if start == "login" then
			C = loggedIn()
		elseif start == "on demand" then
			g.loggedIn = true
			C = newClient(true)
		else
			C = newClient(true)
			Client.fire("PLAYER_ENTERING_WORLD", false, false)
		end
		g.guild = nil
		eq(all(C.GuildKey()), "nil, wait", start)
	end
end)

it("leaving a guild: \"none\" within three seconds, and then nothing runs", function()
	local g = foreverGame()
	local C = loggedIn()
	local log = hearing(C)
	g.guild = nil
	Client.fire("PLAYER_GUILD_UPDATE", "player")
	Client.advance(1.5)
	eq(said(log), "", "not yet")
	Client.advance(1.5)
	eq(said(log), "guild=nil none")
	Client.advance(3)
	eq(#Client.timers, 0)
	g.guild = "The Owls"
	Client.fire("PLAYER_GUILD_UPDATE", "player")
	eq(said(log), "guild=/The Owls", "a new one is told at once")
end)

it("leaving a guild and joining another before the moment is over: no \"none\" between", function()
	local g = foreverGame()
	local C = loggedIn()
	local log = hearing(C)
	g.guild = nil
	Client.fire("PLAYER_GUILD_UPDATE", "player")
	Client.advance(1)
	g.guild = "The Owls"
	Client.fire("PLAYER_GUILD_UPDATE", "player")
	eq(said(log), "guild=/The Owls")
	eq(C.GuildKey(), "/The Owls")
end)

it("leaving a guild just before a loading screen: \"none\" is told after it", function()
	local g = foreverGame()
	local C = loggedIn()
	local log = hearing(C)
	g.guild = nil
	Client.fire("PLAYER_GUILD_UPDATE", "player")
	loadingScreen(g, "before", nil, false)
	eq(said(log), "addon.Map=true; guild=nil none")
end)

it("leaving a guild, asked without a listener: \"wait\" at two moments, then \"none\"", function()
	local g = foreverGame()
	local C = loggedIn()
	eq(C.GuildKey(), "/The Lamps")
	g.guild = nil
	eq(all(C.GuildKey()), "nil, wait")
	Client.advance(60)
	eq(all(C.GuildKey()), "nil, wait")
	Client.advance(1)
	eq(all(C.GuildKey()), "nil, none")
	eq(all(C.GuildKey()), "nil, none")
	eq(#Client.timers, 0)
end)

it("leaving a guild on a client without a clock, or without timers for the listeners: \"none\" at once", function()
	for _, missing in ipairs({ "GetTime", "C_Timer" }) do
		LibStub.libs, LibStub.minors = {}, {}
		local g = foreverGame()
		local real = env()[missing]
		env()[missing] = nil
		local C = loggedIn()
		local log, fn = hearing(C)
		g.guild = nil
		Client.fire("PLAYER_GUILD_UPDATE", "player")
		eq(said(log), "guild=nil none", missing)
		C.Unlisten(fn)
		env()[missing] = real
	end
end)

it("a loading screen on a client with realms that gives neither form of the realm: the keys stay", function()
	local g = realmGame()
	local C = loggedIn()
	local key, guild = C.PlayerKey(), C.GuildKey()
	Client.fire("PLAYER_LEAVING_WORLD")
	g.realm, g.normalized = "", nil
	eq(C.PlayerKey(), key)
	eq(C.GuildKey(), guild)
	eq(C.IsPlayer("Anna-StormHill"), true)
	Client.fire("PLAYER_ENTERING_WORLD", false, false)
	eq(all(C.Realm()), "nil, none", "in the world the client is believed, as before")
end)

it("Names: the guild's name is there while the world is left and the client does not say it", function()
	local g = foreverGame()
	local C = loggedIn()
	eq(C.GuildKey(), "/The Lamps")
	Client.fire("PLAYER_LEAVING_WORLD")
	g.guild = nil
	local list = C.Names()
	table.sort(list)
	eq(table.concat(list, ", "), "Anna, Bell, The Lamps")
end)

it("the guild back before its name: a listener keeps the key it knows, and is told only of another", function()
	for _, leaving in ipairs(LEAVING) do
		LibStub.libs, LibStub.minors = {}, {}
		local g = foreverGame()
		local C = loggedIn()
		local log = hearing(C)
		if leaving == "before" then Client.fire("PLAYER_LEAVING_WORLD") end
		g.guild, g.inGuild = nil, false
		Client.fire("PLAYER_GUILD_UPDATE", "player")
		if leaving == "after" then Client.fire("PLAYER_LEAVING_WORLD") end
		g.inGuild = true
		Client.fire("PLAYER_GUILD_UPDATE", "player")
		Client.fire("PLAYER_ENTERING_WORLD", false, false)
		Client.advance(3)
		eq(said(log), "", leaving)
		eq(all(C.GuildKey()), "nil, wait", leaving)
		g.guild = "The Owls"
		Client.advance(6)
		eq(said(log), "guild=/The Owls", leaving)
	end
end)

it("leaving a guild, asked once in each zone and without a listener: \"none\" at the third", function()
	local g = foreverGame()
	local C = loggedIn()
	eq(C.GuildKey(), "/The Lamps")
	g.guild = nil
	local answers = {}
	for i = 1, 3 do
		Client.advance(60)
		answers[i] = select(2, C.GuildKey())
		Client.fire("PLAYER_LEAVING_WORLD")
		Client.fire("PLAYER_ENTERING_WORLD", false, false)
	end
	eq(table.concat(answers, " "), "wait wait none")
end)

it("without a listener, a guild that is there again, or new, ends an old count", function()
	local g = foreverGame()
	local C = loggedIn()
	for _ = 1, 3 do
		g.guild = nil
		eq(all(C.GuildKey()), "nil, wait")
		g.guild = "The Lamps"
		Client.fire("PLAYER_GUILD_UPDATE", "player")
		Client.advance(100)
	end
	-- joined while nobody asked anything
	LibStub.libs, LibStub.minors = {}, {}
	g = foreverGame()
	g.guild = nil
	C = loggedIn()
	g.guild = "The Owls"
	Client.fire("PLAYER_GUILD_UPDATE", "player")
	g.guild = nil
	eq(all(C.GuildKey()), "nil, wait")
end)

it("a count of \"no guild\" ends with an answer that cannot be read", function()
	local g = foreverGame()
	local C = loggedIn()
	local real = env().IsInGuild
	g.guild = nil
	eq(all(C.GuildKey()), "nil, wait")
	env().IsInGuild = function() return nil end
	Client.advance(1)
	C.GuildKey()
	env().IsInGuild = real
	for _ = 1, 2 do
		Client.advance(1)
		eq(all(C.GuildKey()), "nil, wait", "counted from the first again")
	end
	Client.advance(1)
	eq(all(C.GuildKey()), "nil, none")
end)

it("a function that is missing, raises or gives a secret or odd value is no answer", function()
	local secret = newSecrets()
	local odd = {
		missing = false,
		raising = function() error("no", 0) end,
		secret = function() return secret(), secret(), secret(), secret() end,
		number = function() return 5, 5, 5, 5 end,
	}
	for how, fn in pairs(odd) do
		local function broken(name, game)
			LibStub.libs, LibStub.minors = {}, {}
			local g, E = game(), env()
			E[name] = fn or nil
			return newClient(), g
		end
		eq(all(broken("UnitName", realmGame).PlayerKey()), "nil, wait", how)
		local C, g = broken("UnitFullName", foreverGame)
		eq(all(C.PlayerKey()), "nil, wait", how)
		eq(C.GuildKey(), "/The Lamps", how)
		C, g = broken("GetNormalizedRealmName", realmGame)
		eq(C.PlayerKey(), "Anna-StormHill", how)
		g.realm = ""
		eq(all(C.Realm()), how == "missing" and "nil, none" or "nil, wait", how)
		C = broken("GetGuildInfo", realmGame)
		eq(all(C.GuildKey()), "nil, wait", how)
		C, g = broken("IsInGuild", realmGame)
		eq(C.GuildKey(), "StormHill/The Lamps", how)
		g.guild = nil
		eq(all(C.GuildKey()), "nil, wait", how)
		C, g = broken("C_Club", foreverGame)
		g.guild, g.inGuild = nil, true
		eq(all(C.GuildKey()), "nil, wait", how)
	end
	-- a realm of the guild that cannot be read: the guild may be of another realm than the player
	LibStub.libs, LibStub.minors = {}, {}
	realmGame().guildRealm = secret()
	eq(all(newClient().GuildKey()), "nil, wait")
	-- neither function of the realm
	LibStub.libs, LibStub.minors = {}, {}
	foreverGame()
	env().GetRealmName, env().GetNormalizedRealmName = nil, nil
	eq(all(newClient().PlayerKey()), "nil, wait")
end)

---------------------------------------------------------------------------------------------------------------------
-- Names
---------------------------------------------------------------------------------------------------------------------
local function listed(C)
	local list = C.Names()
	table.sort(list)
	return table.concat(list, ", ")
end

it("Names: every form of every name, once, with realms and without", function()
	local g = realmGame()
	g.guildRealm = "Kar'TolPeak"
	local C = newClient()
	eq(listed(C), "Anna, Kar'TolPeak, KarTolPeak, Storm Hill, StormHill, The Lamps")
	g.guild, g.guildRealm = nil, nil
	eq(listed(C), "Anna, Storm Hill, StormHill, The Lamps", "a \"no guild\" not believed yet: one name more is hidden")
	for _ = 1, 2 do
		Client.advance(1)
		C.Names()
	end
	eq(listed(C), "Anna, Storm Hill, StormHill")
	LibStub.libs, LibStub.minors = {}, {}
	g = foreverGame()
	C = newClient()
	eq(listed(C), "Anna, Bell, The Lamps")
	g.guild, g.inGuild, g.community = nil, true, "The Lamps"
	eq(listed(C), "Anna, Bell, The Lamps", "from the community")
	env().UnitName = function() return "Anna Bell" end      -- both in one text: the parts too
	eq(listed(C), "Anna, Anna Bell, Bell, The Lamps")
	LibStub.libs, LibStub.minors = {}, {}
	C = newClient(true)
	eq(all(C.Surname()), "nil, wait")
	eq(listed(C), "Anna, Anna Bell, Bell, The Lamps", "before the login is over")
end)

it("Names: also what is still \"wait\", and not the text for a unit that is not loaded", function()
	local g = foreverGame()
	env().UnitName = function() return "Anna", "Bell" end
	env().UnitFullName = nil
	local C = newClient(true)
	eq(all(C.Surname()), "nil, wait")
	eq(all(C.Guild()), "nil, wait")
	eq(listed(C), "Anna, Bell, The Lamps")
	LibStub.libs, LibStub.minors = {}, {}
	g = realmGame()
	g.normalized = nil
	C = newClient(true)
	eq(all(C.Realm()), "nil, wait")
	eq(listed(C), "Anna, Storm Hill, The Lamps")
	g.name = "Unknown Entity"
	g.realm, g.guild = "", nil
	eq(listed(C), "")
end)

it("Names: the spelling of the realm is there while the client is silent", function()
	local g = realmGame()
	local C = newClient()
	g.normalized, g.realm, g.guild = nil, nil, nil
	eq(listed(C), "Anna, StormHill")
end)

it("Names: a new list each time, and an error of the client is no name", function()
	realmGame()
	local C = newClient()
	local list = C.Names()
	list[#list + 1] = "Zoe"
	eq(C.Names() == list, false)
	eq(listed(C), "Anna, Storm Hill, StormHill, The Lamps")
	for _, name in ipairs({ "UnitName", "UnitFullName", "GetRealmName", "GetNormalizedRealmName", "GetGuildInfo", "IsInGuild" }) do
		local real = env()[name]
		env()[name] = function() error("Zoe refused", 0) end
		lacks(listed(C), "refused", name)
		env()[name] = real
	end
end)

it("Names: given to Report as it is, no form of a name is left", function()
	realmGame().guildRealm = "Kar'TolPeak"
	local C = newClient()
	load("AzerothLib-Report-1.0/AzerothLib-Report-1.0.lua")
	local report = LibStub("AzerothLib-Report-1.0"):New("T", { names = C.Names })
	local clean = report:Clean("Anna-StormHill of The Lamps from Storm Hill, on Kar'TolPeak and KarTolPeak"):lower()
	for _, name in ipairs({ "anna", "storm", "hill", "lamps", "kar", "tol", "peak" }) do lacks(clean, name) end
end)

---------------------------------------------------------------------------------------------------------------------
-- SavedKey
---------------------------------------------------------------------------------------------------------------------
it("SavedKey: the first of the older keys that has data, else the new one", function()
	local C = newClient()
	local saved = { old = { 1 }, older = { 2 }, empty = {}, new = { 3 }, flag = false, text = "x" }
	eq(C.SavedKey(saved, "new", "old", "older"), "old")
	eq(C.SavedKey(saved, "new", "older", "old"), "older")
	eq(C.SavedKey(saved, "new", nil, "empty", nil, "old"), "old", "nil among them, and an empty table is no data")
	eq(C.SavedKey(saved, "new", "empty", "nobody"), "new")
	eq(C.SavedKey(saved, "nobody", "empty"), "nobody")
	eq(C.SavedKey(saved, "new", "flag"), "flag")
	eq(C.SavedKey(saved, "new"), "new")
	eq(C.SavedKey(nil, "new", "old"), "new")
	eq(C.SavedKey(saved, nil, "old"), nil, "not ready is not ready")
	eq(next(saved.empty), nil)
end)

it("PlayerKey: a key of the name only says so, a full one says nothing more", function()
	local g = foreverGame()
	local C = newClient()
	eq(all(C.PlayerKey()), "Anna Bell-")
	g.surname = nil
	eq(all(C.PlayerKey()), "Anna-, name only")
	g.surname = "Bell"
	local log = hearing(C)
	g.surname = nil
	Client.fire("GUILD_ROSTER_UPDATE", false)
	eq(said(log), "player=Anna- name only", "a listener learns it too")
	g.surname = "Bell"
	Client.fire("GUILD_ROSTER_UPDATE", false)
	eq(said(log), "player=Anna Bell-")
	realmGame()
	LibStub.libs, LibStub.minors = {}, {}
	eq(all(newClient().PlayerKey()), "Anna-StormHill")
end)

it("Identity: the parts of the name in one answer, or none", function()
	local g = realmGame()
	g.realm, g.normalized = "Kar'Tol Peak", "Kar'TolPeak"
	local C = newClient(true)
	eq(all(C.Identity()), "Anna, nil, KarTolPeak, Kar'TolPeak")
	g.name = nil
	eq(all(C.Identity()), "nil, wait")
	g = foreverGame()
	LibStub.libs, LibStub.minors = {}, {}
	C = newClient(true)
	eq(all(C.Identity()), "nil, wait", "that there is no realm counts only after the login")
	Client.fire("PLAYER_ENTERING_WORLD", true, false)
	eq(all(C.Identity()), "Anna, Bell, nil, nil")
	g.surname = nil
	eq(all(C.Identity()), "Anna, nil, nil, nil")
	g.name = "Unknown Entity"
	eq(all(C.Identity()), "nil, wait")
	-- the parts are those of the key
	g.name, g.surname = "Anna", "Bell"
	local name, surname = C.Identity()
	eq(name .. " " .. surname .. "-", (C.PlayerKey()))
end)

---------------------------------------------------------------------------------------------------------------------
-- SavedName and ShownName
---------------------------------------------------------------------------------------------------------------------
-- { what is given, for the files, for the screen }, each answer whole
local function forms(C, list)
	for _, row in ipairs(list) do
		local n = row.n or #row - 2
		eq(all(C.SavedName(unpack(row, 1, n))), row[n + 1], "saved: " .. all(unpack(row, 1, n)))
		eq(all(C.ShownName(unpack(row, 1, n))), row[n + 2], "shown: " .. all(unpack(row, 1, n)))
	end
end

it("SavedName and ShownName: the player, without realms and with", function()
	local g = foreverGame()
	local C = newClient()
	eq(all(C.SavedName()), "Anna-Bell-Forever")
	eq(all(C.ShownName()), "Anna Bell")
	g.surname = nil
	eq(all(C.SavedName()), "Anna-Forever, name only")
	eq(all(C.ShownName()), "Anna, name only")
	LibStub.libs, LibStub.minors = {}, {}
	g = realmGame()
	g.realm, g.normalized = "Kar'Tol Peak", "Kar'TolPeak"
	C = newClient(true)
	eq(all(C.SavedName()), "Anna-KarTolPeak", "the key of today, also before the login is over")
	eq(all(C.ShownName()), "Anna-KarTolPeak")
	eq(C.SavedName(), C.PlayerKey())
end)

it("SavedName and ShownName: another player, in every form the client and the addons write", function()
	foreverGame()
	local saved, shown = "Zoe-Stone-Forever", "Zoe Stone"
	forms(newClient(), {
		{ "Zoe Stone", saved, shown }, { "Zoe-Stone", saved, shown }, { "Zoe-Stone-Forever", saved, shown },
		{ "Zoe Stone-Forever", saved, shown }, { "Zoe Stone-", saved, shown }, { "Zoe", "Stone", saved, shown },
		{ "Zoe Stone", "Stone", saved, shown },
		{ "Zoe", "Stone Hill", "Zoe-Stone Hill-Forever", "Zoe Stone Hill" },
		{ "Zoe", "nil, name only", "nil, name only" }, { "Zoe-", "nil, name only", "nil, name only" },
		{ "Zoe", nil, "nil, name only", "nil, name only", n = 2 }, { "Zoe", "", "nil, name only", "nil, name only" },
		{ "Anna", "nil, name only", "nil, name only" },      -- the player's first name: another one may have it too
		{ "Anna Bell", "Anna-Bell-Forever", "Anna Bell" }, { "Anna Stone", "Anna-Stone-Forever", "Anna Stone" },
	})
end)

-- The texts that the addons' own code gives for a whole name, run on 2027-01-01 (docs/adr/0017): Unspoken 5ddb9fe and Finland Dragon
-- Credit Points for the files, Threatwarden b277be0 for both, Accord c5cf0f71 for the screen
it("SavedName and ShownName: the same text as the addons that have the rule already", function()
	foreverGame()
	forms(newClient(), {
		{ "Zoe Stone", "Zoe-Stone-Forever", "Zoe Stone" }, { "Élodie Ørsted", "Élodie-Ørsted-Forever", "Élodie Ørsted" },
		{ "Zoe Van Stone", "Zoe-Van Stone-Forever", "Zoe Van Stone" }, { "Zoe O'Stone", "Zoe-O'Stone-Forever", "Zoe O'Stone" },
		{ "Zoe Stone ", "Zoe-Stone-Forever", "Zoe Stone" }, { "Zoe  Stone", "Zoe-Stone-Forever", "Zoe Stone" },
		{ " Zoe", " Stone ", "Zoe-Stone-Forever", "Zoe Stone" }, { "Zoe ", " ", "nil, name only", "nil, name only" },
	})
end)

it("SavedName and ShownName: a surname that is the word Forever", function()
	local g = foreverGame()
	local C = newClient()
	local saved, shown = "Zoe-Forever-Forever", "Zoe Forever"
	forms(C, {
		{ "Zoe Forever", saved, shown }, { "Zoe", "Forever", saved, shown }, { saved, saved, shown }, { "Zoe Forever-", saved, shown },
		{ "Zoe-Forever", "nil, name only", "nil, name only" },      -- a first name alone as it is saved, or a link
	})
	g.surname = "Forever"
	forms(C, { { "Anna-Forever", "Anna-Forever-Forever", "Anna Forever" } })
	eq(C.IsPlayer("Anna-Forever-Forever"), true)
end)

it("SavedName and ShownName: what is not sure is nil, with why", function()
	foreverGame()
	local wait, unclear = "nil, wait", "nil, unclear"
	local C = newClient()
	forms(C, {
		{ nil, wait, wait, n = 1 }, { nil, nil, wait, wait, n = 2 },      -- UnitName of nobody: never the player
		{ "", wait, wait }, { 5, wait, wait }, { {}, wait, wait }, { "Zoe", 5, wait, wait }, { "Unknown Entity", wait, wait },
		{ "Zoe Stone-Hill", unclear, unclear }, { "Zoe-Stone-Hill", unclear, unclear },      -- a realm after the surname?
		{ "Zoe-Stone-Hill-Forever", unclear, unclear }, { "Zoe", "Stone-Hill", unclear, unclear },
		{ "Zoe Stone", "Hill", unclear, unclear }, { "-Stone", unclear, unclear }, { " ", unclear, unclear },
	})
	local secret = newSecrets()
	for _, kind in ipairs({ "string", "number", "nil", "table" }) do
		forms(C, { { secret(kind), wait, wait }, { secret(kind), "Stone", wait, wait } })
		if kind ~= "nil" then forms(C, { { "Zoe", secret(kind), wait, wait } }) end
	end
end)

it("SavedName and ShownName: too early is \"wait\", for the player and for others", function()
	local g = foreverGame()
	local C = newClient(true)
	local wait = "nil, wait"
	local early = { { wait, wait }, { "Zoe Stone", wait, wait }, { "Zoe", "Stone", wait, wait }, { "Zoe", wait, wait } }
	forms(C, early)
	Client.fire("PLAYER_ENTERING_WORLD", true, false)
	eq(C.SavedName("Zoe Stone"), "Zoe-Stone-Forever")
	g.name = "Unknown Entity"
	eq(all(C.SavedName()), wait)
	eq(C.SavedName("Zoe Stone"), "Zoe-Stone-Forever", "others do not need the player's own name")
end)

it("SavedName and ShownName with realms", function()
	realmGame()
	local kar, unclear = "Zoe-KarTolPeak", "nil, unclear"
	forms(newClient(), {
		{ "Zoe-Kar'TolPeak", kar, kar }, { "Zoe-Kar-Tol Peak", kar, kar }, { kar, kar, kar }, { "Zoe", "Kar'TolPeak", kar, kar },
		{ "Zoe", "nil, name only", "nil, name only" }, { "Zoe", "'", "nil, name only", "nil, name only" },
		{ "Anna", "Anna-StormHill", "Anna-StormHill" }, { "Anna-Storm Hill", "Anna-StormHill", "Anna-StormHill" },
		{ "Anna", "KarTolPeak", "Anna-KarTolPeak", "Anna-KarTolPeak" },
		{ "Zoe Stone", unclear, unclear }, { "Zoe-Stone-Forever", unclear, unclear }, { "Zoe-Forever", unclear, unclear },
	})
end)

it("SavedName and ShownName: each over its own answer and over the other's, also with both results", function()
	local function around(C, ...)
		local saved, shown = all(C.SavedName(...)), all(C.ShownName(...))
		for _, name in ipairs({ "SavedName", "ShownName" }) do
			eq(all(C.SavedName(C[name](...))), saved, name)
			eq(all(C.ShownName(C[name](...))), shown, name)
			eq(all(C.SavedName((C[name](...)))), saved, name)
			eq(all(C.ShownName((C[name](...)))), shown, name)
		end
	end
	local g = foreverGame()
	local C = newClient()
	for _, surname in ipairs({ "Bell", "Forever", "Bell-Hill", "Bell Hill" }) do
		g.surname = surname
		around(C)
		if surname ~= "Forever" then eq(C.SavedName((C.PlayerKey())), C.SavedName(), surname) end
	end
	g.surname = "Bell"
	around(C, "Zoe Stone")
	around(C, "Zoe", "Forever")
	g.surname = nil
	around(C)
	eq(all(C.SavedName((C.PlayerKey()))), "Anna-Forever, name only")
	LibStub.libs, LibStub.minors = {}, {}
	realmGame()
	C = newClient()
	around(C)
	around(C, "Zoe-Kar'TolPeak")
end)

it("SavedName: the older key finds what was saved before", function()
	foreverGame()
	local C = newClient()
	eq(C.SavedKey({ ["Anna Bell-"] = { 1 } }, C.SavedName(), (C.PlayerKey())), "Anna Bell-")
	eq(C.SavedKey({}, C.SavedName(), (C.PlayerKey())), "Anna-Bell-Forever")
end)

-- Foreseen, never seen in the game (docs/adr/0017)
it("SavedName on WoW Forever with a realm is nil and not a guess; the number alone changes nothing", function()
	local E = env()
	E.WOW_PROJECT_CAMELOT, E.WOW_PROJECT_ID = 18, 18
	foreverGame()
	local C = newClient()
	eq(C.SavedName(), "Anna-Bell-Forever")
	LibStub.libs, LibStub.minors = {}, {}
	realmGame()
	C = newClient()
	for _, name in ipairs({ "SavedName", "ShownName" }) do
		eq(all(C[name]()), "nil, wait")
		eq(all(C[name]("Zoe Stone")), "nil, wait")
		eq(all(C[name]("Zoe-Stone-Forever")), "nil, wait")
	end
	eq(C.PlayerKey(), "Anna-StormHill", "as released")
	E.WOW_PROJECT_ID = 1
	eq(C.SavedName(), "Anna-StormHill")
end)

-- The names an addon has saved have the realm as GetNormalizedRealmName writes it. It is silent before PLAYER_LOGIN and during a loading
-- screen (docs/adr/0009): the other spelling given meanwhile would miss what is saved.
it("Realm: the other spelling is not given while the first one is only late", function()
	local g = realmGame()
	g.realm, g.normalized = "Kar'Tol Peak", nil
	local C = newClient(true)
	eq(all(C.Realm()), "nil, wait")
	eq(all(C.PlayerKey()), "nil, wait")
	local log = hearing(C)
	g.normalized = "Kar'TolPeak"
	Client.fire("PLAYER_LOGIN")
	eq(all(C.Realm()), "KarTolPeak, Kar'TolPeak")
	eq(said(log), "guild=KarTolPeak/The Lamps; player=Anna-KarTolPeak")
	Client.fire("PLAYER_ENTERING_WORLD", true, false)
	g.normalized = nil                             -- a later loading screen
	eq(all(C.Realm()), "KarTolPeak, Kar'TolPeak", "the spelling it had is remembered")
	eq(all(C.Guild()), "The Lamps, KarTolPeak, Kar'TolPeak")
	Client.fire("PLAYER_ENTERING_WORLD", false, false)
	eq(said(log), "", "and nothing changes")
	g.realm = "Storm Hill"
	eq(all(C.Realm()), "StormHill, Storm Hill", "never for another realm")
	g.realm = ""
	eq(all(C.Realm()), "nil, none")
end)

it("Realm: the spelling is remembered from the login, also when nobody asked before", function()
	local g = realmGame()
	g.realm, g.normalized = "St. Kar'Tol", "StKar'Tol"
	local C = newClient(true)
	Client.fire("PLAYER_LOGIN")
	eq(#Client.timers, 0, "one question, and no timer")
	g.normalized = nil
	Client.fire("PLAYER_ENTERING_WORLD", true, false)
	eq(all(C.Realm()), "StKarTol, StKar'Tol")
	LibStub.libs, LibStub.minors = {}, {}
	g.normalized = "StKar'Tol"
	env().IsLoggedIn = function() return true end      -- loaded on demand, after the login
	C = newClient(true)
	g.normalized = nil
	eq(all(C.Realm()), "StKarTol, StKar'Tol")
	LibStub.libs, LibStub.minors = {}, {}
	env().GetNormalizedRealmName = nil             -- a client that has no such function is not waited for
	eq(all(newClient(true).Realm()), "St.KarTol, St. Kar'Tol")
end)

it("SavedKey: the keys the addons have today, found and left as they are", function()
	local function use(g, saved)
		LibStub.libs, LibStub.minors = {}, {}
		local C = newClient()
		local guild, realm, written = C.Guild()
		return C.SavedKey(saved, (C.GuildKey()), written and written .. "/" .. guild, (realm or "Forever") .. "/" .. guild)
	end
	local g = realmGame()
	g.guildRealm = "Kar'TolPeak"
	eq(use(g, { ["Kar'TolPeak/The Lamps"] = { 1 } }), "Kar'TolPeak/The Lamps")
	eq(use(g, { ["KarTolPeak/The Lamps"] = { 1 } }), "KarTolPeak/The Lamps")
	eq(use(g, { ["Kar'TolPeak/The Lamps"] = {}, ["Forever/The Lamps"] = { 1 } }), "KarTolPeak/The Lamps")
	g = foreverGame()
	eq(use(g, { ["Forever/The Lamps"] = { 1 } }), "Forever/The Lamps")
	eq(use(g, {}), "/The Lamps")
	local C = LibStub("AzerothLib-Client-1.0")
	eq(C.SavedKey({ ["Anna-Bell-Forever"] = { 1 } }, C.PlayerKey(), C.Name() .. "-" .. C.Surname() .. "-Forever"), "Anna-Bell-Forever")
end)

---------------------------------------------------------------------------------------------------------------------
-- IsPlayer
---------------------------------------------------------------------------------------------------------------------
local function answers(C, list)
	for sender, expected in pairs(list) do eq(all(C.IsPlayer(sender)), expected, sender) end
end

it("IsPlayer with a realm, written in any way", function()
	local g = realmGame()
	g.realm, g.normalized = "Kar'Tol Peak", "Kar'TolPeak"
	local C = newClient()
	answers(C, {
		["Anna"] = "true", ["Anna-Kar'TolPeak"] = "true", ["Anna-KarTolPeak"] = "true", ["Anna-Kar'Tol Peak"] = "true",
		["Anna-Kar-Tol-Peak"] = "true",
		["Anna-StormHill"] = "false", ["Annabel"] = "false", ["Annabel-KarTolPeak"] = "false", ["Ann-KarTolPeak"] = "false",
		["Zoe-KarTolPeak"] = "false", ["Anna Bell"] = "false", ["anna"] = "false",
		["Anna-"] = "nil",
	})
end)

it("IsPlayer without a realm, with a surname", function()
	foreverGame()
	answers(newClient(), {
		["Anna Bell"] = "true", ["Anna-Bell"] = "true",
		["Anna Stone"] = "false", ["Anna Bellamy"] = "false", ["Zoe Bell"] = "false", ["Zoe"] = "false", ["Anna Stone-Hill"] = "false",
		["Anna"] = "nil",             -- another Anna, or a sender without the surname
		["Anna-Stone"] = "nil",       -- Anna Stone, or this Anna with a realm
		["Anna Bell-Hill"] = "nil", ["Anna-Bell-Hill"] = "nil",
		-- as SavedName and PlayerKey write it, and as an addon does
		["Anna-Bell-Forever"] = "true", ["Anna Bell-"] = "true", ["Anna Bell-Forever"] = "true",
		["Anna Stone-Forever"] = "false", ["Zoe-Bell-Forever"] = "false", ["Anna-Stone-Forever"] = "nil",
		["Anna-Forever"] = "nil", ["Anna-Bell-Hill-Forever"] = "nil",
	})
end)

it("IsPlayer without a realm and without a surname", function()
	foreverGame().surname = nil
	answers(newClient(), { ["Anna"] = "true", ["Anna Stone"] = "false", ["Anna-Stone"] = "nil", ["Zoe-Stone"] = "false" })
end)

it("IsPlayer before the client is ready, and for what is no name", function()
	local secret = newSecrets()
	local g = foreverGame()
	local C = newClient(true)
	answers(C, { ["Zoe"] = "false", ["Anna"] = "nil", ["Anna Bell"] = "nil" })
	g.name = nil
	eq(C.IsPlayer("Zoe"), nil)
	g.name = "Anna"
	for _, v in ipairs({ secret(), 5, true, "", {} }) do eq(all(C.IsPlayer(v)), "nil") end
	eq(C.IsPlayer(), nil)
end)

---------------------------------------------------------------------------------------------------------------------
-- What is restricted
---------------------------------------------------------------------------------------------------------------------
it("Restricted: the three kinds, true, false or nil", function()
	local g = realmGame()
	local C = newClient()
	Client.advance(2)
	local kinds = { "combat", "chat", "addon.Combat", "addon.Encounter", "addon.Map", "addon.Chat" }
	for _, kind in ipairs(kinds) do eq(C.Restricted(kind), false, kind) end
	Client.lockdown, g.chat, g.states[TYPES.Combat], g.states[TYPES.Map] = true, true, 2, 1
	for _, kind in ipairs(kinds) do
		eq(C.Restricted(kind), kind ~= "addon.Encounter" and kind ~= "addon.Chat", kind)
	end
	eq(C.Restricted("addon.Nobody"), false, "a type this client does not have")
	for _, kind in ipairs({ "Combat", "encounter", "addon.", "addon", "" }) do eq(C.Restricted(kind), nil, kind) end
end)

it("Restricted: a client without these functions restricts nothing; one that cannot say gives nil", function()
	realmGame()
	local E, secret = env(), newSecrets()
	E.C_RestrictedActions, E.C_ChatInfo.InChatMessagingLockdown, E.InCombatLockdown = nil, nil, nil
	local C = newClient()
	for _, kind in ipairs({ "combat", "chat", "addon.Encounter" }) do eq(C.Restricted(kind), false, kind) end
	E.Enum = nil
	eq(C.Restricted("addon.Encounter"), false)
	E.Enum = { AddOnRestrictionType = TYPES }
	for _, fn in ipairs({ function() error("no", 0) end, function() return secret("boolean") end, function() return secret("number") end,
		function() return "yes" end, function() end }) do
		E.C_RestrictedActions = { GetAddOnRestrictionState = fn }
		E.C_ChatInfo.InChatMessagingLockdown, E.InCombatLockdown = fn, fn
		for _, kind in ipairs({ "combat", "chat", "addon.Encounter" }) do eq(all(C.Restricted(kind)), "nil", kind) end
	end
end)

it("a fight: what the event says counts while the client is late", function()
	local g = realmGame()
	local C = newClient()
	Client.advance(2)
	local log = hearing(C)
	Client.fire("PLAYER_REGEN_DISABLED")           -- InCombatLockdown still answers false
	eq(C.Restricted("combat"), true)
	eq(said(log), "combat=true")
	Client.lockdown = true
	Client.fire("ADDON_RESTRICTION_STATE_CHANGED", TYPES.Encounter, 1)      -- the function still answers 0
	eq(C.Restricted("addon.Encounter"), true)
	eq(said(log), "addon.Encounter=true")
	g.states[TYPES.Encounter] = 2
	g.chat = true                                  -- begins when the event has been delivered
	Client.advance(0.1)
	eq(said(log), "chat=true")
	Client.advance(5)
	eq(said(log), "")
	g.states[TYPES.Encounter] = 0
	Client.fire("ADDON_RESTRICTION_STATE_CHANGED", TYPES.Encounter, 0)
	eq(said(log), "addon.Encounter=false")
	Client.lockdown = false
	Client.fire("PLAYER_REGEN_ENABLED")
	eq(said(log), "combat=false")
	g.chat = false                                 -- no event says it
	Client.advance(1.2)
	eq(said(log), "chat=false")
	Client.advance(2)
	eq(#Client.timers, 0, "nothing runs when nothing is restricted")
end)

it("a restriction that ended without an event is noticed", function()
	realmGame()
	local C = newClient()
	Client.advance(2)
	Client.fire("PLAYER_REGEN_DISABLED")
	Client.fire("ADDON_RESTRICTION_STATE_CHANGED", TYPES.Map, 1)
	eq(C.Restricted("combat"), true)
	Client.advance(1.3)
	eq(C.Restricted("combat"), false, "also without a listener")
	eq(C.Restricted("addon.Map"), false)
	eq(#Client.timers, 0)
	Client.fire("PLAYER_REGEN_DISABLED")
	Client.fire("PLAYER_ENTERING_WORLD", false, false)
	eq(C.Restricted("combat"), false, "a loading screen asks again")
end)

it("without C_Timer the events are enough for combat", function()
	realmGame()
	env().C_Timer = nil
	local C = newClient()
	local log = hearing(C)
	Client.fire("PLAYER_REGEN_DISABLED")
	Client.fire("PLAYER_REGEN_ENABLED")
	eq(said(log), "combat=false; combat=true")
end)

it("without frames, and with events that cannot be registered, it loads and answers", function()
	realmGame()
	local E = env()
	local create = E.CreateFrame
	E.CreateFrame = nil
	local C = newClient(true)
	eq(C.PlayerKey(), "Anna-StormHill")
	eq(C.Restricted("combat"), false)
	LibStub.libs, LibStub.minors = {}, {}
	E.CreateFrame = function()
		local frame = create()
		local register = frame.RegisterEvent
		function frame:RegisterEvent(event)
			if event == "ADDON_RESTRICTION_STATE_CHANGED" then error("unknown event") end
			return register(self, event)
		end
		return frame
	end
	C = newClient(true)
	local log = hearing(C)
	Client.fire("PLAYER_REGEN_DISABLED")
	eq(said(log), "combat=true")
end)

---------------------------------------------------------------------------------------------------------------------
-- Listeners
---------------------------------------------------------------------------------------------------------------------
it("nothing runs without a listener: no timer after any event, and what an event said ends by the clock", function()
	local g = realmGame()
	local C = newClient(true)
	local function quiet(note) eq(#Client.timers, 0, note) end
	quiet("at loading")
	for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE", "INITIAL_CLUBS_LOADED" }) do
		Client.fire(event)
		quiet(event)
	end
	Client.fire("PLAYER_REGEN_DISABLED")
	Client.fire("ADDON_RESTRICTION_STATE_CHANGED", TYPES.Encounter, 1)
	quiet("a fight")
	eq(C.Restricted("combat"), true, "the client is late, the event counts")
	eq(C.Restricted("addon.Encounter"), true)
	Client.advance(0.5)
	eq(C.Restricted("combat"), true)
	Client.advance(0.6)
	eq(C.Restricted("combat"), false, "from then on the client's own word")
	eq(C.Restricted("addon.Encounter"), false)
	Client.lockdown = true
	Client.fire("PLAYER_REGEN_ENABLED")
	eq(C.Restricted("combat"), false)
	Client.advance(1.1)
	eq(C.Restricted("combat"), true)
	quiet("the end")
	Client.lockdown = false
	local log, fn = hearing(C)
	Client.advance(3)
	quiet("a listener with nothing to wait for")
	g.guild = nil
	Client.fire("PLAYER_REGEN_DISABLED")
	eq(#Client.timers > 0, true, "with a listener it looks again")
	C.Unlisten(fn)
	Client.advance(1.2)
	quiet("after the last listener went")
	eq(C.Restricted("combat"), false)
end)

it("without a clock and without a listener an event is not believed for ever", function()
	realmGame()
	env().GetTime = function() error("no", 0) end
	local C = newClient()
	Client.fire("PLAYER_REGEN_DISABLED")
	eq(C.Restricted("combat"), false, "nothing could say when it is over: the client is asked")
	Client.fire("ADDON_RESTRICTION_STATE_CHANGED", TYPES.Map, 2)
	eq(C.Restricted("addon.Map"), false)
	local log = hearing(C)
	Client.fire("PLAYER_REGEN_DISABLED")
	eq(said(log), "combat=true", "with one, its timer says it")
	Client.advance(1.3)
	eq(said(log), "combat=false")
end)

it("Listen(fn, true): fn hears the present state at once, then the changes", function()
	local g = realmGame()
	local C = newClient()
	Client.lockdown, g.guild = true, nil
	local other = hearing(C)
	local log = {}
	local function fn(what, value, why) log[#log + 1] = what .. "=" .. tostring(value) .. (why and " " .. why or "") end
	eq(C.Listen(fn, true), true)
	eq(said(log), "addon.ChallengeMode=false; addon.Chat=false; addon.Combat=false; addon.Encounter=false; addon.Map=false; "
		.. "addon.PvPMatch=false; chat=false; combat=true; guild=nil none; player=Anna-StormHill")
	eq(said(other), "", "nobody else is told")
	Client.lockdown = false
	Client.fire("PLAYER_REGEN_ENABLED")
	eq(said(log), "combat=false")
	eq(C.Listen(fn), true)
	eq(said(log), "", "listening already, and not asked")
	eq(C.Listen(fn, true), true)
	eq(#log, 10, "asked: told again")
	said(log)
	Client.fire("PLAYER_REGEN_DISABLED")
	eq(said(log), "combat=true", "and still heard once")
end)

it("Listen(fn, true): one that raises, one that asks again from inside, and what is not true", function()
	local g = foreverGame()
	g.name = nil
	local C = newClient()
	eq(C.Listen(function() error("boom", 0) end, true), true)
	eq(table.concat(Client.errors, ","), "boom")
	Client.errors[1] = nil
	local n, seen = 0, {}
	local function again(what, _, why) n = n + 1 seen[what] = why or true eq(C.Listen(again, true), true) end
	eq(C.Listen(again, true), true)
	eq(n, 10, "it does not go round")
	eq(seen.player, "wait")
	n = 0
	local function anew() n = n + 1 C.Unlisten(anew) C.Listen(anew, true) end
	eq(C.Listen(anew, true), true)
	eq(n < 30, true, "nor when it leaves and comes back")
	eq(#Client.errors, 0)
	C.Unlisten(anew)
	local secret = newSecrets()
	for _, now in ipairs({ false, 1, "yes", {}, secret("boolean") }) do
		local told = 0
		eq(C.Listen(function() told = told + 1 end, now), true)
		eq(told, 0)
	end
end)

it("Listen and Unlisten: once each, and wrong arguments give false", function()
	realmGame()
	local C = newClient()
	local log, fn = hearing(C)
	eq(C.Listen(fn), true)
	Client.fire("PLAYER_REGEN_DISABLED")
	eq(said(log), "combat=true", "heard once")
	eq(C.Unlisten(fn), true)
	eq(C.Unlisten(fn), false)
	Client.fire("PLAYER_REGEN_ENABLED")
	eq(said(log), "")
	for _, v in ipairs({ 5, "x", {}, true }) do eq(C.Listen(v), false) eq(C.Unlisten(v), false) end
	eq(C.Listen(), false)
	eq(C.Unlisten(), false)
end)

it("a listener that raises stops nobody, and each text reaches the game once", function()
	realmGame()
	local C = newClient()
	C.Listen(function() error("boom", 0) end)
	local log = hearing(C)
	for _ = 1, 3 do Client.fire("PLAYER_REGEN_DISABLED") Client.fire("PLAYER_REGEN_ENABLED") end
	eq(#log, 6)
	eq(table.concat(Client.errors, ","), "boom")
	Client.errors[1] = nil
end)

it("listeners that add, remove and cause changes while they run", function()
	realmGame()
	local C = newClient()
	local log, order = {}, {}
	local late = function(what) log[#log + 1] = "late " .. what end
	local gone = function() log[#log + 1] = "gone" end
	C.Listen(function(what, on)
		order[#order + 1] = "first " .. tostring(on)
		C.Unlisten(gone)
		C.Listen(late)
		if on then Client.fire("PLAYER_REGEN_ENABLED") end      -- a change inside the change
	end)
	C.Listen(gone)
	C.Listen(function(what, on) order[#order + 1] = "last " .. tostring(on) end)
	Client.fire("PLAYER_REGEN_DISABLED")
	-- the last listener was never told of a fight that had already ended when its turn came
	eq(table.concat(order, ", "), "first true, first false")
	eq(table.concat(log, ", "), "late combat")
end)

it("a listener removed by another one while they are told hears nothing", function()
	realmGame()
	local C = newClient()
	local heard = 0
	local function second() heard = heard + 1 end
	C.Listen(function() C.Unlisten(second) end)
	C.Listen(second)
	Client.fire("PLAYER_REGEN_DISABLED")
	eq(heard, 0)
end)

it("a newer version goes on with the listeners, the login and the fight of the older one", function()
	foreverGame()
	local C = newClient()
	local log = hearing(C)
	Client.fire("PLAYER_REGEN_DISABLED")
	Client.lockdown = true
	local wake = C._Wake
	load(FILE, 99)
	local new = LibStub("AzerothLib-Client-1.0")
	eq(new == C and C._Wake ~= wake, true)
	eq(#Client.frames, 2, "one frame of the library, one of ChatThrottleLib")
	eq(C.PlayerKey(), "Anna Bell-", "it remembers that the login is over")
	eq(C.Restricted("combat"), true)
	eq(said(log), "combat=true")
	Client.lockdown = false
	Client.advance(1.3)      -- the timer of the older one
	eq(said(log), "combat=false")
	Client.fire("PLAYER_REGEN_DISABLED")
	eq(said(log), "combat=true")
end)

it("many events do not add up to many looks", function()
	local g = realmGame()
	local C = newClient()
	hearing(C)
	Client.lockdown = true
	for _ = 1, 20 do Client.fire("GUILD_ROSTER_UPDATE", false) end
	Client.advance(1)
	g.calls = 0
	C.PlayerKey()
	C.GuildKey()
	local once = g.calls
	g.calls = 0
	Client.advance(5)
	eq(g.calls <= 5 * (once + 7), true, "one look each second: the keys, the chat and the six types")
	eq(#Client.timers, 1)
end)

it("without a listener an event costs no question about the player", function()
	local g = realmGame()
	newClient()
	Client.advance(2)
	g.calls = 0
	Client.fire("GUILD_ROSTER_UPDATE", false)
	Client.fire("PLAYER_REGEN_DISABLED")
	Client.advance(3)
	eq(g.calls, 0)
	eq(#Client.timers, 0)
end)

---------------------------------------------------------------------------------------------------------------------
-- No function raises
---------------------------------------------------------------------------------------------------------------------
it("no function raises, whatever it and the client are given, and no secret comes out", function()
	local g = realmGame()
	local E, C = env(), newClient()
	local secret, isHidden = newSecrets()
	local angry = setmetatable({}, { __index = function() error("no", 0) end, __eq = function() error("no", 0) end })
	local values = { true, false, 0, -1, 0 / 0, math.huge, "", " ", "-", "/", "Anna", "Anna-", "Anna ", "%s", "\0", ("x"):rep(5000),
		"combat", "chat", "addon.Combat", "addon.%", {}, angry, setmetatable({}, { __metatable = 1 }), function() end, error,
		newproxy(), coroutine.create(function() end) }
	for _, kind in ipairs({ "string", "number", "boolean", "table", "function", "nil", "userdata" }) do values[#values + 1] = secret(kind) end
	local function safe(where, fn, ...)
		local out = { pcall(fn, ...) }
		if not out[1] then error(where .. ": " .. tostring(out[2]), 0) end
		for i = 2, 5 do eq(isHidden(out[i]), false, where .. " gave a secret") end
	end
	local function askAll(where)
		for _, name in ipairs({ "Name", "Surname", "Realm", "Guild", "Identity", "PlayerKey", "SavedName", "ShownName", "GuildKey" }) do safe(where .. " " .. name, C[name]) end
		for _, sender in ipairs({ "Anna", "Anna-x", "Anna Bell" }) do
			safe(where .. " IsPlayer", C.IsPlayer, sender)
			safe(where .. " SavedName", C.SavedName, sender)
		end
		for _, kind in ipairs({ "combat", "chat", "addon.Combat" }) do safe(where .. " Restricted", C.Restricted, kind) end
		safe(where .. " look", Client.fire, "GUILD_ROSTER_UPDATE")
	end
	C.Listen(function(_, value, why) eq(isHidden(value) or isHidden(why), false) end)
	for i = 1, #values + 1 do
		local v = values[i]      -- the last one is nil
		for _, name in ipairs({ "IsPlayer", "Restricted", "Unlisten" }) do safe(name .. " " .. i, C[name], v) end
		if realType(v) ~= "function" then safe("Listen " .. i, C.Listen, v) end
		local function listener() end
		safe("Listen now " .. i, C.Listen, listener, v)
		C.Unlisten(listener)
		for _, name in ipairs({ "SavedName", "ShownName" }) do
			safe(name .. " " .. i, C[name], v)
			safe(name .. " " .. i, C[name], v, v)
			safe(name .. " " .. i, C[name], "Zoe", v)
		end
		safe("SavedKey " .. i, C.SavedKey, v, "a", "b")
		safe("SavedKey " .. i, C.SavedKey, { a = v }, v, v, "a")
		safe("SavedKey " .. i, C.SavedKey, { a = v }, "b", v, nil, "a")
		for _, event in ipairs({ "ADDON_RESTRICTION_STATE_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_GUILD_UPDATE" }) do
			safe(event .. " " .. i, Client.fire, event, v, v)
			safe(event .. " " .. i, Client.fire, event, 0, v)
		end
		safe("wake " .. i, Client.advance, 1.2)
		-- the same value as a function of the client, and as what each function gives
		for _, name in ipairs({ "UnitName", "UnitFullName", "GetNormalizedRealmName", "GetRealmName", "IsInGuild", "GetGuildInfo", "C_Club",
			"InCombatLockdown", "C_RestrictedActions", "C_ChatInfo", "Enum", "UNKNOWNOBJECT", "C_Timer", "geterrorhandler", "WOW_PROJECT_ID" }) do
			for _, realms in ipairs({ true, false }) do
				g.realm, g.normalized = realms and "Storm Hill" or "", realms and "StormHill" or ""
				local real = E[name]
				if v ~= error or name ~= "geterrorhandler" then
					E[name] = v
					askAll(name .. " is value " .. i)
				end
				if realType(real) == "function" then
					E[name] = function() return v, v, v, v end
					askAll(name .. " gives value " .. i)
				end
				E[name] = real
			end
		end
	end
	for name, value in pairs({ issecretvalue = 1, canaccessvalue = 1, canaccesstable = 1 }) do
		for _, check in ipairs({ function() error("no", 0) end, function() end, function() return secret("boolean") end, value }) do
			local real = E[name]
			E[name] = check
			askAll(name)
			eq(C.PlayerKey(), name == "canaccesstable" and "Anna-" or nil, name)
			E[name] = real
		end
	end
end)

it("loads alone, without the other modules", function()
	newClient()
	for _, name in ipairs({ "AzerothLib-Bus-1.0", "AzerothLib-Comm-1.0", "AzerothLib-Timers-1.0", "AzerothLib-Safe-1.0" }) do
		eq(LibStub(name, true), nil)
	end
end)
