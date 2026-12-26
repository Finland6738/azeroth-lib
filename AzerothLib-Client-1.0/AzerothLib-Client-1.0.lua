-- AzerothLib-Client-1.0: who the player is, with keys that also work on a client without realms, and what is restricted.
-- Lua 5.1, no dependency but LibStub.
-- Copyright (c) 2026 Finland6738. MIT License: https://github.com/Finland6738/azeroth-lib/blob/main/LICENSE
--
--   local Client = LibStub("AzerothLib-Client-1.0")      called with a dot
--   Client.Name()               first name
--   Client.Surname()            surname, on a client without realms
--   Client.Realm()              realm without spaces, hyphens, apostrophes; then as the client writes it
--   Client.Guild()              name of the guild, its realm, its realm as the client writes it
--   Client.PlayerKey()          "Name-Realm", or "Name Surname-" on a client without realms
--   Client.GuildKey()           "Realm/Guild", or "/Guild" on a client without realms
--       each of them, when there is no answer: nil, then "none" (the client has none) or "wait" (it has not said yet)
--   Client.Find(saved, key, ...)   the first of the older keys (...) that has data in `saved`, else `key`
--   Client.IsPlayer(sender)     true, false, or nil when it cannot be sure
--   Client.Restricted(kind)     true, false, or nil when the client cannot say. kind: "combat", "chat", or "addon." and a
--                               name of Enum.AddOnRestrictionType, such as "addon.Encounter"
--   Client.Listen(fn)           fn(what, value, why) at each change; what = "player", "guild" (their keys) or a kind
--   Client.Unlisten(fn)
--
-- Rules (docs/adr/0007):
--   * no function raises, whatever it is given; a secret value is never compared, and counts as no answer;
--   * a key asked too early is nil. That a realm is missing counts only after PLAYER_ENTERING_WORLD;
--   * nothing is kept of the answers: the client is asked each time. What an event said counts for SETTLE seconds, as the
--     client may not say the same while it delivers the event;
--   * nothing runs by itself without a listener; with one, only while something is restricted or not known yet.
local MAJOR, MINOR = "AzerothLib-Client-1.0", 1
local lib = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then return end

local type, pcall, xpcall, next, select, tostring = type, pcall, xpcall, next, select, tostring
local match, gsub, sub, tremove = string.match, string.gsub, string.sub, table.remove

local SETTLE = 1            -- seconds an event is believed, and between two looks while something is restricted
local WAIT = 5              -- seconds between two looks while a key is not known yet
local MAX_REPORTED = 50     -- distinct texts of errors sent to the game's handler

-- What a newer MINOR finds and goes on with
lib.listeners = lib.listeners or {}     -- { fn, told = what -> the last answer it knows, gone }, in order
lib.announced = lib.announced or {}     -- value of a restriction type -> the state its last event gave
lib.reported = lib.reported or {}       -- texts of errors already sent
lib.reportedCount = lib.reportedCount or 0
lib.pass = lib.pass or 0                -- counts the looks: one inside another ends the outer one
lib.turn = lib.turn or 0                -- counts the timers asked for: only the last one counts
-- lib.fighting: what the last combat event said, or nil; lib.inWorld: PLAYER_ENTERING_WORLD came; lib.frame

---------------------------------------------------------------------------------------------------------------------
-- Asking the client
---------------------------------------------------------------------------------------------------------------------
local function says(check, value, wanted) return check(value) == wanted end

-- As in AzerothLib-Safe-1.0: a check that raises, or answers anything but yes or no, means secret.
local function isSecret(value)
	local kind = type(value)
	if kind == "nil" then return false end
	if issecretvalue ~= nil then
		local ok, yes = pcall(says, issecretvalue, value, false)
		if not (ok and yes) then return true end
	end
	if canaccessvalue ~= nil then
		local ok, yes = pcall(says, canaccessvalue, value, true)
		if not (ok and yes) then return true end
	end
	if kind == "table" and canaccesstable ~= nil then
		local ok, yes = pcall(says, canaccesstable, value, true)
		if not (ok and yes) then return true end
	end
	return false
end

local function index(t, key) return t[key] end

-- t[key], or nil when it cannot be read
local function field(t, key)
	if type(t) ~= "table" or isSecret(t) then return nil end
	local ok, value = pcall(index, t, key)
	if not ok or isSecret(value) then return nil end
	return value
end

-- true and the results; false when it raised; nil when there is no function
local function call(fn, ...)
	if type(fn) ~= "function" then return nil end
	return pcall(fn, ...)
end

-- A text that is not empty, or nil; the second result is true when there was something that is not a readable text.
local function text(value)
	if isSecret(value) then return nil, true end
	if type(value) == "string" then return value ~= "" and value or nil, false end
	return nil, value ~= nil
end

-- true, false, or nil when it is neither
local function yesNo(value)
	if type(value) ~= "boolean" or isSecret(value) then return nil end
	return value
end

---------------------------------------------------------------------------------------------------------------------
-- Who
---------------------------------------------------------------------------------------------------------------------
-- One form for all the ways a realm is written. "/" goes too, so that it cannot be mistaken for the one of a key.
local function compact(realm)
	realm = gsub(realm, "[ %-'/]", "")
	return realm ~= "" and realm or nil
end

-- What UnitName gives, or nil: the text for a unit that is not loaded yet is no name.
local function givenName()
	local ok, name = call(UnitName, "player")
	name = ok and text(name) or nil
	if name == nil or name == text(UNKNOWNOBJECT) then return nil end
	return name
end

function lib.Name()
	local name = givenName()
	name = name and match(name, "^[^ ]+")      -- the client may give name and surname together
	if not name then return nil, "wait" end
	return name
end

function lib.Realm()
	local ok, value = call(GetNormalizedRealmName)
	local written, odd = nil, false
	if ok then written, odd = text(value) end
	local ok2, value2 = call(GetRealmName)
	if not written and ok2 then
		local odd2
		written, odd2 = text(value2)
		odd = odd or odd2
	end
	local realm = written and compact(written)
	if realm then return realm, written end
	-- none: the client was asked and gave an empty answer, after the login. Anything else may still change.
	local asked = (ok or ok2) and ok ~= false and ok2 ~= false
	return nil, asked and not odd and lib.inWorld and "none" or "wait"
end

function lib.Surname()
	local realm, why = lib.Realm()
	if realm then return nil, "none" end
	if why == "wait" then return nil, "wait" end
	local ok, _, second = call(UnitFullName, "player")
	if not ok then return nil, "wait" end
	local surname, odd = text(second)
	if surname then return surname end
	local name = givenName()
	surname = name and match(name, "^[^ ]+ +(.+)$")
	if surname then return surname end
	return nil, (odd or not name) and "wait" or "none"
end

-- The name the guild's community has, for a client whose GetGuildInfo gives none.
local function communityName()
	local ok, id = call(field(C_Club, "GetGuildClubId"))
	if not ok or type(id) == "nil" or isSecret(id) then return nil end
	local ok2, info = call(field(C_Club, "GetClubInfo"), id)
	return ok2 and text(field(info, "name")) or nil
end

function lib.Guild()
	local ok, answer = call(IsInGuild)
	if ok then answer = yesNo(answer) else answer = nil end
	if answer == false then return nil, lib.inWorld and "none" or "wait" end
	local ok2, name, _, _, written = call(GetGuildInfo, "player")
	name = ok2 and text(name) or nil
	local realm, own = lib.Realm()
	if not realm then
		if own == "wait" then return nil, "wait" end
		-- no realms: a realm of the guild would be something else, as the surname is in the answer of UnitFullName
		name = name or (answer and communityName())
		if name then return name end
		return nil, "wait"
	end
	if not name then return nil, "wait" end
	local odd
	written, odd = text(written)
	if odd then return nil, "wait" end       -- it is on another realm, or not: the client does not say
	local other = written and compact(written)
	if other then return name, other, written end
	return name, realm, own
end

function lib.PlayerKey()
	local name = lib.Name()
	if not name then return nil, "wait" end
	local realm, why = lib.Realm()
	if realm then return name .. "-" .. realm end
	if why == "wait" then return nil, "wait" end
	local surname
	surname, why = lib.Surname()
	if surname then return name .. " " .. surname .. "-" end
	if why == "wait" then return nil, "wait" end
	return name .. "-"
end

function lib.GuildKey()
	local name, realm = lib.Guild()
	if not name then return nil, realm end
	return (realm or "") .. "/" .. name
end

local function hasData(saved, key)
	local data = saved[key]
	if type(data) == "table" then return next(data) ~= nil end
	return data ~= nil
end

function lib.Find(saved, key, ...)
	if type(key) ~= "string" or isSecret(key) then return nil end
	if type(saved) ~= "table" or isSecret(saved) then return key end
	for i = 1, select("#", ...) do
		local old = select(i, ...)
		if type(old) == "string" and not isSecret(old) then
			local ok, found = pcall(hasData, saved, old)
			if ok and found then return old end
		end
	end
	return key
end

function lib.IsPlayer(sender)
	if type(sender) ~= "string" or isSecret(sender) or sender == "" then return nil end
	local name = lib.Name()
	if not name then return nil end
	if sub(sender, 1, #name) ~= name then return false end
	local rest = sub(sender, #name + 1)
	local mark, after = sub(rest, 1, 1), sub(rest, 2)
	if rest ~= "" and mark ~= "-" and mark ~= " " then return false end      -- a longer name
	local realm, why = lib.Realm()
	if realm then
		if rest == "" then return true end      -- without a realm: the player's own
		if mark == " " then return false end
		local other = compact(after)
		if not other then return nil end
		return other == realm
	end
	if why == "wait" then return nil end
	local surname
	surname, why = lib.Surname()
	if not surname then
		if why == "wait" then return nil end
		if rest == "" then return true end
		if mark == " " then return false end
		return nil                              -- a surname, or a realm the client added
	end
	if after == surname then return true end
	if mark == " " and sub(after, 1, #surname + 1) ~= surname .. "-" then return false end
	return nil      -- the first name alone, or something after a hyphen that may be a realm
end

---------------------------------------------------------------------------------------------------------------------
-- What is restricted
---------------------------------------------------------------------------------------------------------------------
-- The answer of a function that says yes or no. One that is not there means a client without this restriction.
local function flag(fn)
	local ok, answer = call(fn)
	if ok == nil then return false end
	if not ok then return nil end
	return yesNo(answer)
end

-- The state of one type of Enum.AddOnRestrictionType: 0 is off, 1 "is about to begin", 2 on.
local function typeState(value)
	local state = lib.announced[value]
	if state == nil then
		local ok
		ok, state = call(field(C_RestrictedActions, "GetAddOnRestrictionState"), value)
		if ok == nil then return false end
		if not ok or isSecret(state) or type(state) ~= "number" then return nil end
	end
	return state ~= 0
end

local function restrictionTypes() return field(Enum, "AddOnRestrictionType") end

function lib.Restricted(kind)
	if type(kind) ~= "string" or isSecret(kind) then return nil end
	if kind == "combat" then
		if lib.fighting ~= nil then return lib.fighting end
		return flag(InCombatLockdown)
	elseif kind == "chat" then
		return flag(field(C_ChatInfo, "InChatMessagingLockdown"))
	end
	local name = match(kind, "^addon%.(.+)$")
	if not name then return nil end
	local value = field(restrictionTypes(), name)
	if type(value) ~= "number" then return false end
	return typeState(value)
end

---------------------------------------------------------------------------------------------------------------------
-- Changes
---------------------------------------------------------------------------------------------------------------------
-- Everything as it is now: what -> true, false, a key, or "?" (cannot say), "none", "wait". A key is never one of these
-- words: it holds "-" or "/".
local function addTypes(now, types)
	for name, value in next, types do
		if type(name) == "string" and not isSecret(name) and type(value) == "number" and not isSecret(value) then
			local on = typeState(value)
			if on == nil then on = "?" end
			now["addon." .. name] = on
		end
	end
end

local function look()
	local now = {}
	local key, why = lib.PlayerKey()
	now.player = key or why
	key, why = lib.GuildKey()
	now.guild = key or why
	for _, kind in next, { "combat", "chat" } do
		local on = lib.Restricted(kind)
		if on == nil then on = "?" end
		now[kind] = on
	end
	local types = restrictionTypes()
	if type(types) == "table" then pcall(addTypes, now, types) end
	return now
end

-- The message handler of the listeners: each distinct text goes once to the game's handler.
local function trap(err)
	local readable = type(err) == "string" and not isSecret(err) and err or "?"
	if lib.reported[readable] or lib.reportedCount >= MAX_REPORTED or type(geterrorhandler) ~= "function" then return end
	lib.reported[readable], lib.reportedCount = true, lib.reportedCount + 1
	pcall(function() geterrorhandler()(err) end)
end

local function tell(listener, what, answer)
	if answer == "none" or answer == "wait" then
		xpcall(listener.fn, trap, what, nil, answer)
	elseif answer == "?" then
		xpcall(listener.fn, trap, what, nil)
	else
		xpcall(listener.fn, trap, what, answer)
	end
end

-- Tells each listener what changed since it was last told. Returns the seconds to the next look, or nil. A listener may
-- cause another look, which tells everybody what is newer: then this one stops.
local function check()
	if not lib.listeners[1] then return nil end
	lib.pass = lib.pass + 1
	local pass, now, all = lib.pass, look(), {}
	for i, listener in next, lib.listeners do all[i] = listener end
	for i = 1, #all do
		local listener = all[i]
		for what, answer in next, now do
			if not listener.gone and listener.told[what] ~= answer then
				listener.told[what] = answer
				tell(listener, what, answer)
				if lib.pass ~= pass then return lib.again end
			end
		end
	end
	lib.again = nil
	for what, answer in next, now do
		if what ~= "player" and what ~= "guild" and answer ~= false then
			lib.again = SETTLE
			break
		end
	end
	if not lib.again and (now.player == "wait" or now.guild == "wait") then lib.again = WAIT end
	return lib.again
end

-- From now on the client's word counts, not the one of the last events.
local function settle()
	lib.fighting = nil
	for value in next, lib.announced do lib.announced[value] = nil end
end

-- One timer at a time: an older one still comes, and does nothing.
local function plan(seconds)
	lib.turn = lib.turn + 1
	local turn = lib.turn
	call(field(C_Timer, "After"), seconds, function()
		if turn == lib.turn then lib._Wake(seconds) end
	end)
end

function lib._Wake(seconds)
	if seconds > 0 then settle() end
	local again = check()
	if seconds == 0 then again = SETTLE end
	if again then plan(again) end
end

function lib._OnEvent(event, first, second)
	if event == "PLAYER_ENTERING_WORLD" then
		lib.inWorld = true
		settle()
	elseif event == "PLAYER_REGEN_DISABLED" then
		lib.fighting = true
	elseif event == "PLAYER_REGEN_ENABLED" then
		lib.fighting = false
	elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
		if type(first) == "number" and type(second) == "number" and not isSecret(first) and not isSecret(second)
			and first == first then
			lib.announced[first] = second
		end
	elseif not lib.listeners[1] then
		return      -- the guild: nobody wants to know
	end
	-- at once; at the next frame, when what is about to begin has begun; and after SETTLE, with the client's word alone
	check()
	plan(0)
end

local function findListener(fn)
	for i, listener in next, lib.listeners do
		if rawequal(listener.fn, fn) then return i, listener end
	end
end

function lib.Listen(fn)
	if type(fn) ~= "function" or isSecret(fn) then return false end
	if findListener(fn) then return true end
	lib.listeners[#lib.listeners + 1] = { fn = fn, told = look() }
	plan(0)      -- to go on looking, if something is restricted or not known yet
	return true
end

function lib.Unlisten(fn)
	local at, listener = findListener(fn)
	if not at then return false end
	listener.gone = true
	tremove(lib.listeners, at)
	return true
end

local EVENTS = { "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
	"ADDON_RESTRICTION_STATE_CHANGED", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE", "INITIAL_CLUBS_LOADED" }

local function hear()
	lib.frame = lib.frame or CreateFrame("Frame")
	lib.frame:SetScript("OnEvent", function(_, ...) lib._OnEvent(...) end)
	for _, event in next, EVENTS do pcall(lib.frame.RegisterEvent, lib.frame, event) end
end

-- Without frames, or without some of the events, the module loads: it answers, and hears less.
pcall(hear)

-- An addon loaded on demand comes after the event.
if not lib.inWorld then
	local ok, answer = call(IsLoggedIn)
	lib.inWorld = ok and yesNo(answer) or false
end
