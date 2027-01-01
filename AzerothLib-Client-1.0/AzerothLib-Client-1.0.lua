-- AzerothLib-Client-1.0: who the player is, with keys that also work on a client without realms, and what is restricted.
-- Lua 5.1, no dependency but LibStub.
-- Copyright (c) 2026 Finland6738. MIT License: https://github.com/Finland6738/azeroth-lib/blob/main/LICENSE
--
--   local Client = LibStub("AzerothLib-Client-1.0")      called with a dot
--   Client.Name()               first name
--   Client.Surname()            surname, on a client without realms
--   Client.Realm()              realm without spaces, hyphens, apostrophes; then as the client writes it
--   Client.Guild()              name of the guild, its realm, its realm as the client writes it
--   Client.Identity()           name, surname, realm, realm as the client writes it: of one moment; or nil, "wait"
--   Client.SavedName([name [, second]])   the name for an addon's files: "Name-Realm", or "Name-Surname-Forever" on a client
--                               without realms. Without arguments the player; with them (also nil) another player, as the
--                               client gives them: one text in any form, or the two results of UnitName
--   Client.ShownName([name [, second]])   the same for the screen: "Name-Realm", or "Name Surname"
--       of both, when there is no answer: nil, then "wait", "name only" (a first name alone, which is not enough for another
--       player) or "unclear" (a text that can be read in two ways). The player without a surname: "Name-Forever" or "Name",
--       then "name only"
--   Client.PlayerKey()          the older form of the key, which stays as it is: "Name-Realm", or "Name Surname-" on a client without realms; "Name-" has a second result,
--                               "name only": a surname may still come
--   Client.GuildKey()           "Realm/Guild", or "/Guild" on a client without realms
--       each of them but SavedName and ShownName, when there is no answer: nil, then "none" (the client has none) or "wait" (it has not said yet, or not
--       yet in a way that is believed)
--   Client.Names()              a new list of every name the client gives of the player: first name, surname, realm and guild in each
--                               form, also what is still "wait" above. For the option `names` of AzerothLib-Report-1.0
--   Client.SavedKey(saved, key, ...)   the first of the older keys (...) that has data in `saved`, else `key`
--   Client.IsPlayer(sender)     true, false, or nil when it cannot be sure
--   Client.Restricted(kind)     true, false, or nil when the client cannot say. kind: "combat", "chat", or "addon." and a
--                               name of Enum.AddOnRestrictionType, such as "addon.Encounter"
--   Client.Listen(fn [, now])   fn(what, value, why) at each change; what = "player", "guild" (their keys) or a kind.
--                               now = true: fn is told at once everything as it is
--   Client.Unlisten(fn)
--
-- Rules (docs/adr/0007, 0009, 0017):
--   * no function raises, whatever it is given; a secret value is never compared, and counts as no answer;
--   * a key asked too early is nil. That a realm is missing counts only after PLAYER_ENTERING_WORLD;
--   * at a loading screen the client says for an instant that there is no guild. So its "no guild" is not believed from
--     PLAYER_LEAVING_WORLD to PLAYER_ENTERING_WORLD; and, for one who had a guild, also not before the client has said it
--     at MOMENTS moments, as that event may come late or never. Meanwhile the answer is "wait", and a listener is told
--     nothing of the guild: it keeps what it knew. So too until the client gives the name of the guild again;
--   * the client is asked each time. Kept are only the realm and how it spelled it, that there is a guild, its name (for
--     Names), and what an event said for SETTLE seconds, as the client may not say the same while it delivers the event;
--   * no timer runs without a listener; with one, only while something is restricted or not known yet.
local MAJOR, MINOR = "AzerothLib-Client-1.0", 3
local lib = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then return end

local type, pcall, xpcall, next, select, tostring = type, pcall, xpcall, next, select, tostring
local match, gsub, sub, find, tremove = string.match, string.gsub, string.sub, string.find, table.remove

local SETTLE = 1            -- seconds an event is believed, and between two looks while something is restricted
local WAIT = 5              -- seconds between two looks while a key is not known yet
local MAX_REPORTED = 50     -- distinct texts of errors of one listener sent to the game's handler
local MOMENTS = 3           -- moments at which the client must say "no guild" to one who had a guild, to be believed
local NO_REALM = "Forever"  -- what a saved name has in the place of the realm, on a client without realms
local APART = 0.8           -- seconds between two moments that count: a little less than SETTLE, so that each look counts

-- What a newer MINOR finds and goes on with
lib.listeners = lib.listeners or {}     -- in order: { fn, told = what -> the last answer it knows, gone }
lib.sent = lib.sent or setmetatable({}, { __mode = "k" })      -- function -> { count, texts = its errors already sent }: a listener
                                        -- that goes and comes back does not begin again
lib.words = lib.words or {}             -- "combat" or the value of a restriction type -> { what its event said, when }
lib.pass = lib.pass or 0                -- counts the looks: one inside another ends the outer one
lib.turn = lib.turn or 0                -- counts the timers asked for: only the last one counts
-- lib.inWorld: PLAYER_ENTERING_WORLD came; lib.spelling: the last realm GetNormalizedRealmName gave; lib.frame
-- lib.realm: the last realm Realm() answered with, as written; lib.away: the world was left and not entered again
-- lib.member: the client said that there is a guild, and no "none" was believed since; lib.doubt: { seen, when } of a
-- "no guild" not believed yet; lib.unsure: since such a "no", or since the world was left, no key of a guild was had again
-- lib.guildName: the last name of a guild
-- MINOR 1 kept the words of the events in lib.fighting and lib.announced. A function of it kept by an addon still reads
-- them, and believes them for ever: they stay, always empty.

---------------------------------------------------------------------------------------------------------------------
-- Asking the client
---------------------------------------------------------------------------------------------------------------------
local function says(check, value, wanted) return check(value) == wanted end

-- Written the same in every module (docs/STRUCTURE.md): a check that raises, or answers anything but yes or no, means secret.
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

-- the client's clock, or nil when it has none or does not say
local function clock()
	local ok, time = call(GetTime)
	if ok and not isSecret(time) and type(time) == "number" and time == time then return time end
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

-- GetNormalizedRealmName may take the periods out too.
local function sameRealm(a, b) return gsub(compact(a) or "", "%.", "") == gsub(compact(b) or "", "%.", "") end

function lib.Realm()
	local ok, value = call(GetNormalizedRealmName)
	local written, odd = nil, false
	if ok then written, odd = text(value) end
	local ok2, value2 = call(GetRealmName)
	if written then
		lib.spelling = written
	elseif ok2 then
		local odd2
		written, odd2 = text(value2)
		odd = odd or odd2
		if written and lib.spelling and sameRealm(written, lib.spelling) then
			written = lib.spelling
		elseif written and ok ~= nil and not lib.inWorld then
			return nil, "wait"      -- only late: the names an addon saved have the realm in the other spelling
		end
	end
	-- at a loading screen a client may give neither: the realm it answered with is still the one
	if not written and lib.away then written = lib.realm or lib.spelling end
	local realm = written and compact(written)
	if realm then
		lib.realm = written
		return realm, written
	end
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

-- The client said that there is a guild.
local function member() lib.member, lib.doubt = true, nil end

-- Asked also without a question of the addon, at the login and at a loading screen, so that a first question in the middle of
-- one does not take the "no" of that instant for the truth.
local function remember()
	local ok, answer = call(IsInGuild)
	if ok and yesNo(answer) then member() end
end

-- Whether the client's "no guild" is to be believed now. Not while the world is left. Nor, from one who had a guild, before it
-- was said at MOMENTS moments, each APART from the one before: a loading screen in which little is asked has one or two, also
-- when it is long.
local function noGuild()
	if not lib.inWorld or lib.away then return false end
	if not lib.member then return true end
	local time = clock()
	-- without a clock, or for listeners without a timer, nothing would count the moments: the client is believed at once
	if time and (not lib.listeners[1] or type(field(C_Timer, "After")) == "function") then
		local doubt = lib.doubt or { seen = 0 }
		lib.doubt = doubt
		local passed = doubt.when and time - doubt.when
		if not passed or passed < 0 or passed >= APART then doubt.seen, doubt.when = doubt.seen + 1, time end
		if doubt.seen < MOMENTS then return false end
	end
	lib.member, lib.doubt = nil, nil
	return true
end

function lib.Guild()
	local ok, answer = call(IsInGuild)
	if ok then answer = yesNo(answer) else answer = nil end
	if answer == false then
		if noGuild() then
			lib.unsure = nil
			return nil, "none"
		end
		lib.unsure = true
		return nil, "wait"
	end
	if answer then member() else lib.doubt = nil end      -- an answer that cannot be read ends a count
	local ok2, name, _, _, written = call(GetGuildInfo, "player")
	name = ok2 and text(name) or nil
	local realm, own = lib.Realm()
	if not realm then
		if own == "wait" then return nil, "wait" end
		-- no realms: a realm of the guild would be something else, as the surname is in the answer of UnitFullName
		name = name or (answer and communityName())
		if name then
			lib.guildName, lib.unsure = name, nil
			return name
		end
		return nil, "wait"
	end
	if not name then return nil, "wait" end
	lib.guildName = name
	local odd
	written, odd = text(written)
	if odd then return nil, "wait" end       -- it is on another realm, or not: the client does not say
	lib.unsure = nil
	local other = written and compact(written)
	if other then return name, other, written end
	return name, realm, own
end

function lib.Identity()
	local name = lib.Name()
	if not name then return nil, "wait" end
	local realm, written = lib.Realm()
	if realm then return name, nil, realm, written end
	if written == "wait" then return nil, "wait" end
	local surname, why = lib.Surname()
	if not surname and why == "wait" then return nil, "wait" end
	return name, surname, nil, nil
end

function lib.PlayerKey()
	local name, surname, realm = lib.Identity()
	if not name then return nil, "wait" end
	if realm then return name .. "-" .. realm end
	if surname then return name .. " " .. surname .. "-" end
	return name .. "-", "name only"
end

-- WoW Forever by its number, and not because a realm is missing.
local function isForever()
	local id = WOW_PROJECT_ID
	return type(id) == "number" and not isSecret(id) and not isSecret(WOW_PROJECT_CAMELOT) and id == WOW_PROJECT_CAMELOT
end

-- "Bell" of "Bell-Forever", and of "Bell-", the end of an older key
local function withoutMark(rest)
	return match(rest, "^(.*)%-" .. NO_REALM .. "$") or match(rest, "^(.*)%-$") or rest
end

-- first name, surname, realm of the player; or nil and why
local function ownParts()
	local name, surname, realm = lib.Identity()
	-- WoW Forever with a realm was never seen: nobody knows then where the surname is (docs/adr/0017)
	if not name or realm and isForever() then return nil, "wait" end
	return name, surname, realm
end

-- The same of who is given. That nothing is given is not the same as nil, which UnitName says of a unit that is not there.
local function partsOf(...)
	if select("#", ...) == 0 then return ownParts() end
	local realm, why = lib.Realm()
	if realm and isForever() or not realm and why == "wait" then return nil, "wait" end
	local given, second = ...
	local odd
	given = text(given)
	second, odd = text(second)
	if not given or odd or given == text(UNKNOWNOBJECT) then return nil, "wait" end
	given, second = match(given, "^ *(.-) *$"), second and match(second, "^ *(.-) *$")
	if second == "" or second == "name only" then second = nil end      -- the two results of these functions, given back to them
	local first, mark, rest = match(given, "^([^ %-]+)([ %-]?) *(.*)$")
	if not first or second and rest ~= "" and rest ~= second then return nil, "unclear" end
	if second then mark, rest = realm and "-" or " ", second end
	if realm then
		-- a surname, or a name saved without realms, has no place here
		if mark == " " or match("-" .. rest, "%-" .. NO_REALM .. "$") then return nil, "unclear" end
		realm = compact(rest)
		if realm then return first, nil, realm end
	else
		local surname = withoutMark(rest)
		-- "Anna-Forever" is a first name alone as it is saved, or a surname: not enough to know
		if find(surname, "[^ %-]") and not (mark == "-" and rest == NO_REALM) then
			-- one more hyphen: a realm after the surname, unless it is the player's own surname
			if find(surname, "-", 1, true) and not lib.IsPlayer(first .. " " .. surname) then return nil, "unclear" end
			return first, surname
		end
	end
	if not second and (lib.IsPlayer(given) or lib.IsPlayer(first)) then return ownParts() end
	return nil, "name only"
end

function lib.SavedName(...)
	local name, surname, realm = partsOf(...)
	if not name then return nil, surname end
	if realm then return name .. "-" .. realm end
	if surname then return name .. "-" .. surname .. "-" .. NO_REALM end
	return name .. "-" .. NO_REALM, "name only"
end

function lib.ShownName(...)
	local name, surname, realm = partsOf(...)
	if not name then return nil, surname end
	if realm then return name .. "-" .. realm end
	if surname then return name .. " " .. surname end
	return name, "name only"
end

function lib.GuildKey()
	local name, realm = lib.Guild()
	if not name then return nil, realm end
	return (realm or "") .. "/" .. name
end

-- To hide them, not to know who somebody is: so here a doubt adds a name, where the functions above say "wait".
function lib.Names()
	local list, there, unknown = {}, {}, text(UNKNOWNOBJECT)
	local function add(value)
		local name = text(value)
		if name and name ~= unknown and not there[name] then
			there[name] = true
			list[#list + 1] = name
		end
	end
	local function addAll(ok, first, second)
		if not ok then return end
		add(first)
		add(second)
	end
	add((lib.Name()))
	add((lib.Surname()))
	local realm, written = lib.Realm()
	addAll(realm, realm, written)
	local guild, guildRealm, guildWritten = lib.Guild()
	addAll(guild, guild, guildRealm)
	addAll(guild, guildWritten)
	-- as the client says them, also before the login is over
	local function addPlayer(ok, name, second)
		addAll(ok, name, second)
		-- both names in one text: the surname alone too, which Surname tells only after the login
		name = text(name)
		if ok and name and name ~= unknown then addAll(true, name:match("^(%S+)%s+(.+)$")) end
	end
	addPlayer(call(UnitName, "player"))
	addPlayer(call(UnitFullName, "player"))
	addAll(call(GetRealmName))
	addAll(call(GetNormalizedRealmName))
	add(lib.spelling)
	if lib.member then add(lib.guildName) end      -- the client may not say it for a moment
	local ok, name, _, _, realmOfGuild = call(GetGuildInfo, "player")
	addAll(ok, name, realmOfGuild)
	add(communityName())
	return list
end

local function hasData(saved, key)
	local data = saved[key]
	if type(data) == "table" then return next(data) ~= nil end
	return data ~= nil
end

function lib.SavedKey(saved, key, ...)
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
	if after == surname or withoutMark(after) == surname then return true end      -- also as SavedName and PlayerKey write it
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

-- What the last event said about `what`, while it counts. Without a clock the timer of the listeners ends it.
local function word(what)
	local said = lib.words[what]
	if not said then return nil end
	if said.when then
		local time = clock()
		local passed = time and time - said.when
		if not passed or passed < 0 or passed >= SETTLE then return nil end
	elseif not lib.listeners[1] then
		return nil
	end
	return said.word
end

-- The state of one type of Enum.AddOnRestrictionType: 0 is off, 1 "is about to begin", 2 on.
local function typeState(value)
	local state = word(value)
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
		local fighting = word("combat")
		if fighting ~= nil then return fighting end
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

local function raise(err) geterrorhandler()(err) end

-- An error of a listener: each distinct text goes once to the game's handler. Counted for each listener, or an addon whose text
-- changes each time would hide the errors of the others.
function lib._Trap(listener, err)
	local readable = type(err) == "string" and not isSecret(err) and err or "?"
	local sent = lib.sent[listener.fn] or { count = 0, texts = {} }
	lib.sent[listener.fn] = sent
	if sent.texts[readable] or sent.count >= MAX_REPORTED or type(geterrorhandler) ~= "function" then return end
	sent.texts[readable], sent.count = true, sent.count + 1
	pcall(raise, err)
end

local telling = {}      -- the functions that are running because they are told something

local function tell(listener, what, answer)
	local outer = telling[listener.fn]
	local function trap(err) lib._Trap(listener, err) end
	telling[listener.fn] = true
	if answer == "none" or answer == "wait" then
		xpcall(listener.fn, trap, what, nil, answer)
	elseif answer == "?" then
		xpcall(listener.fn, trap, what, nil)
	elseif what == "player" and match(answer, "^[^ ]+%-$") then      -- no realm after the sign and no surname before it
		xpcall(listener.fn, trap, what, answer, "name only")
	else
		xpcall(listener.fn, trap, what, answer)
	end
	telling[listener.fn] = outer
end

-- Tells each listener what changed since it was last told. Returns the seconds to the next look, or nil. A listener may
-- cause another look, which tells everybody what is newer: then this one stops.
local function check()
	if not lib.listeners[1] then return nil end
	lib.pass = lib.pass + 1
	local pass, now, all = lib.pass, look(), {}
	-- while the client is not believed about the guild, "wait" is no news: a listener that knows something keeps it
	local held = now.guild == "wait" and (lib.away or lib.unsure)
	for i, listener in next, lib.listeners do all[i] = listener end
	for i = 1, #all do
		local listener = all[i]
		for what, answer in next, now do
			if not listener.gone and listener.told[what] ~= answer
				and not (held and what == "guild" and listener.told.guild ~= nil) then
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
	if lib.doubt then lib.again = SETTLE end      -- to count the moments of a "no guild"
	if not lib.again and (now.player == "wait" or now.guild == "wait") then lib.again = WAIT end
	return lib.again
end

-- From now on the client's word counts, not the one of the last events.
local function settle()
	for what in next, lib.words do lib.words[what] = nil end
end

-- One timer at a time: an older one still comes, and does nothing. None without a listener.
local function plan(seconds)
	if not lib.listeners[1] then return end
	lib.turn = lib.turn + 1
	local turn = lib.turn
	call(field(C_Timer, "After"), seconds, function()
		if turn == lib.turn then lib._Wake(seconds) end
	end)
end

function lib._Wake(seconds)
	if seconds > 0 or not lib.listeners[1] then settle() end
	local again = check()
	if seconds == 0 then again = SETTLE end
	if again then plan(again) end
end

-- Without a clock and without a listener nothing would say when it is over.
local function heard(what, said)
	local when = clock()
	lib.words[what] = (when or lib.listeners[1]) and { word = said, when = when } or nil
end

function lib._OnEvent(event, first, second)
	if event == "PLAYER_LOGIN" then
		lib.Realm()      -- for its spelling: GetNormalizedRealmName may be silent later, during a loading screen
		remember()
	elseif event == "PLAYER_LEAVING_WORLD" then
		remember()
		lib.away, lib.unsure = true, true
	elseif event == "PLAYER_ENTERING_WORLD" then
		lib.inWorld, lib.away = true, nil
		-- For listeners the timer counts a "no guild" again from here. Who only asks has its own questions and no other: they
		-- are not forgotten, or one question in each zone would never end the count.
		if lib.listeners[1] then lib.doubt = nil end
		settle()
		lib.Realm()
		-- at the login and at a /reload PLAYER_LOGIN has just asked
		if not (yesNo(first) or yesNo(second)) then remember() end
	elseif event == "PLAYER_GUILD_UPDATE" or lib.doubt and (event == "GUILD_ROSTER_UPDATE" or event == "INITIAL_CLUBS_LOADED") then
		remember()      -- also with no listener: a guild that is there again, or new, ends an old count
	elseif event == "PLAYER_REGEN_DISABLED" then
		heard("combat", true)
	elseif event == "PLAYER_REGEN_ENABLED" then
		heard("combat", false)
	elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
		if type(first) == "number" and type(second) == "number" and not isSecret(first) and not isSecret(second)
			and first == first then
			heard(first, second)
		end
	end
	if not lib.listeners[1] then return end
	-- at once; at the next frame, when what is about to begin has begun; and after SETTLE, with the client's word alone
	check()
	plan(0)
end

local function findListener(fn)
	for i, listener in next, lib.listeners do
		if rawequal(listener.fn, fn) then return i, listener end
	end
end

function lib.Listen(fn, now)
	if type(fn) ~= "function" or isSecret(fn) then return false end
	now = yesNo(now) == true and not telling[fn]      -- not when it asks while it is told
	local _, listener = findListener(fn)
	if listener and not now then return true end
	if not listener then
		listener = { fn = fn, told = not now and look() or nil }
		lib.listeners[#lib.listeners + 1] = listener
	end
	if now then
		listener.told = {}      -- it knows nothing, so everything is a change
		check()
	end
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

-- The words of MINOR 1 that still count
if lib.fighting ~= nil then heard("combat", lib.fighting) end
for value, state in next, lib.announced or {} do heard(value, state) end
lib.fighting, lib.announced = nil, {}

local EVENTS = { "PLAYER_LOGIN", "PLAYER_LEAVING_WORLD", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED",
	"PLAYER_REGEN_ENABLED", "ADDON_RESTRICTION_STATE_CHANGED", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE",
	"INITIAL_CLUBS_LOADED" }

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

-- Nor may the spelling of the realm wait for the next event: that may be a loading screen, when the client is silent.
lib.Realm()
-- A listener that knows the key of a guild is of one who had a guild: an older copy kept only that.
for _, listener in next, lib.listeners do
	local known = listener.told and listener.told.guild
	if type(known) == "string" and match(known, "/") then lib.member = true end
end
if lib.inWorld then remember() end
