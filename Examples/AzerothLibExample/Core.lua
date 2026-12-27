-- AzerothLib Example: a small diary of your character (levels, deaths, places, fights, day by day), and who else in the
-- guild runs it. Type /azexample. It is made to be read: the manual walks through it, file by file, at
-- https://github.com/Finland6738/azeroth-lib/wiki/Example-Addon
-- Copyright (c) 2026 Finland6738. MIT License: https://github.com/Finland6738/azeroth-lib/blob/main/LICENSE
--
-- Core.lua: what every other file uses. The other files do not call each other's insides: they say what happened on the bus,
-- and use the few functions they put in `ns`.
local addonName, ns = ...

local Client = LibStub("AzerothLib-Client-1.0")
local Safe = LibStub("AzerothLib-Safe-1.0")

ns.VERSION = Safe.Get("C_AddOns.GetAddOnMetadata", addonName, "Version") or "dev"

---------------------------------------------------------------------------------------------------------------------
-- The report: errors and a log, without names, so that a player can post it in public
---------------------------------------------------------------------------------------------------------------------
local others = {}      -- names the other files learned: your other characters, who sent a version. Never saved from here

function ns.hide(name) others[name] = true end

-- Asked each time a report is made: a name that comes late is hidden too.
local function names()
	local list = {}
	local function add(name) list[#list + 1] = name end      -- adding nil adds nothing
	add((Client.Name()))
	add((Client.Surname()))
	local realm, written = Client.Realm()
	if realm then add(realm) add(written) end
	add((Safe.Get("GetRealmName")))                          -- the realm with its spaces
	local guild, _, guildRealm = Client.Guild()
	if guild then add(guild) add(guildRealm) end
	-- Client says "wait" for a part of the name until the login is over: the plain answer of the client too
	local first, second = Safe.Get("UnitName", "player")
	add(first)
	add(second)
	for name in pairs(others) do add(name) end
	return list
end

ns.report = LibStub("AzerothLib-Report-1.0"):New(addonName, { version = ns.VERSION, names = names })

-- Bus and Timers call it while the stack is still there; Jobs gives the stack of the job.
local function onError(err, _, stack) ns.report:Error(err, stack or debugstack and debugstack()) end

---------------------------------------------------------------------------------------------------------------------
-- The bus, the timers and the jobs of this addon: their errors go to the report
---------------------------------------------------------------------------------------------------------------------
-- Everything that happens, in one list: the bus records an error for a name that is not here, such as a typo.
local EVENTS = {
	-- the game's, as Watch.lua passes them on
	ADDON_LOADED = true, PLAYER_ENTERING_WORLD = true, ZONE_CHANGED_NEW_AREA = true, PLAYER_LEVEL_UP = true,
	PLAYER_DEAD = true,
	-- ours
	LOADED = true,       -- the saved data is there
	CLIENT = true,       -- what, value: a change that Client tells
	KNOWN = true,        -- the diary knows whose page to write
	PLACE = true,        -- zone, inDungeon
	LEVEL = true,        -- the new level, or nil when the client does not say
	DEATH = true,
	FIGHT = true,        -- seconds
	MINUTE = true,       -- one more minute in the game
	MESSAGE = true,      -- text, distribution, sender: from another copy of this addon
	COMMAND = true,      -- what was typed after /azexample
}

ns.bus = LibStub("AzerothLib-Bus-1.0"):New(addonName, { onError = onError, events = EVENTS })
ns.timers = LibStub("AzerothLib-Timers-1.0"):New(addonName, { onError = onError, maxFailures = 3 })
ns.jobs = LibStub("AzerothLib-Jobs-1.0"):New(addonName, { onError = onError })

ns.report:Add("Events", function() return ns.bus:DebugLines() end)
ns.report:Add("Timers", function() return ns.timers:DebugLines() end)
ns.report:Add("Jobs", function() return ns.jobs:DebugLines() end)

-- A line in your chat, only for you. The addon writes there only when you ask it something.
function ns.say(text) print("|cff66ccffAzerothLib Example:|r " .. text) end
