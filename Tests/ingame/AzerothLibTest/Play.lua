-- What is kept for the coordinating session while the owner plays with the example addon on: its report at every logout and /reload,
-- the checks of M2 once in each kind of instance and after a boss, and after each loading screen whether Client told that the guild
-- was gone. Meter.lua keeps how long the frames are. Only after /aztest go, until /aztest reset. The example knows nothing of it:
-- its report is asked with its own command, and read from its window.
local _, ns = ...
local m2 = ns.m2
local Client = LibStub("AzerothLib-Client-1.0")

local KEPT = 12         -- reports of the example, one for each start of the game or /reload
local SETTLE = 15       -- seconds in an instance before the checks
local KINDS = { party = true, raid = true, pvp = true, arena = true, scenario = true }
local QUIT = "quit the game (Esc, Exit Game). Then tell the coordinating session that you have done it"
local WANTED = 30       -- minutes with the example addon on, in all (docs/checklists/M6.md)

local play = {}
ns.play = play

local looked, asked = {}, false      -- of this start

local function inFight() return m2.yes(InCombatLockdown) end
local function on() return type(ns.db().play) == "table" end

---------------------------------------------------------------------------------------------------------------------
-- The report of the example
---------------------------------------------------------------------------------------------------------------------
function play.hasExample() return type(SlashCmdList) == "table" and type(SlashCmdList.AZEXAMPLE) == "function" end

local function boxText()
	local scroll = _G.AzerothLibExampleScroll
	local box = scroll and scroll:GetScrollChild()
	local text = box and box:GetText()
	if m2.secret(text) or type(text) ~= "string" or text == "" then return nil end
	return (text:gsub("||", "|"))
end

-- AzerothLibTestDB.example = { { text, build, seconds, fight = true when it is an older one }, ... }, the latest at the end
local function keepExample()
	if not play.hasExample() then return end
	local fight = inFight()
	if not fight then SlashCmdList.AZEXAMPLE("report") end      -- in a fight it would wait for the end, which never comes
	local text = boxText()
	local saved = ns.db()
	if type(saved.example) ~= "table" then saved.example = {} end
	local list = saved.example
	local entry = ns.stamp(text or "none could be read")
	entry.fight = fight or nil
	list[#list + 1] = entry
	while #list > KEPT do
		local old = table.remove(list, 1)
		saved.played = (tonumber(saved.played) or 0) + (tonumber(type(old) == "table" and old.seconds) or 0)
	end
end

-- Seconds the example was on in all: those of each start that was saved, and of this one.
local function played()
	local saved = ns.db()
	local seconds = (tonumber(saved.played) or 0) + (play.hasExample() and ns.age() or 0)
	for _, entry in ipairs(type(saved.example) == "table" and saved.example or {}) do
		seconds = seconds + (tonumber(type(entry) == "table" and entry.seconds) or 0)
	end
	return seconds
end

-- The latest one, as saved at the last exit; nil when there is none.
function play.lastExample()
	local list = ns.db().example
	local last = type(list) == "table" and list[#list]
	return type(last) == "table" and type(last.text) == "string" and last or nil
end

---------------------------------------------------------------------------------------------------------------------
-- The checks of M2 in an instance and after a boss
---------------------------------------------------------------------------------------------------------------------
local function look(key)
	if looked[key] then return end
	looked[key] = true
	ns.outOfCombat(function()
		if not on() then return end
		local ran = m2.run(function() ns.keep(key, m2.reportText()) end)
		if ran == false then looked[key] = nil end
	end)
end

local function kind()
	local ok, inside, what = pcall(IsInInstance)
	if not ok or m2.secret(inside) or m2.secret(what) or inside ~= true then return nil end
	return KINDS[what] and what or "other"
end

---------------------------------------------------------------------------------------------------------------------
-- What the player is asked
---------------------------------------------------------------------------------------------------------------------
local function checked()
	local saved = ns.db().loading
	return type(saved) == "table" and (tonumber(saved.screens) or 0) > 0
end

local function told()
	if not on() then return end
	if asked and checked() then return ns.say("NEXT: " .. QUIT) end
	local missing = {}
	if not checked() then missing[1] = "one loading screen (enter a dungeon, take a boat)" end
	local minutes = math.floor(played() / 60)
	if minutes < WANTED then missing[#missing + 1] = ("%d more minute(s)"):format(WANTED - minutes) end
	if not missing[1] then return ns.say("NEXT: play as you like: nothing is missing any more. When you want, quit the game (Esc, Exit Game)") end
	ns.say("NEXT: play as you like. Still missing: " .. table.concat(missing, ", and ") .. ". Then quit the game (Esc, Exit Game)")
end
play.told = told

---------------------------------------------------------------------------------------------------------------------
-- A loading screen: Listen must not tell who has a guild that there is none
---------------------------------------------------------------------------------------------------------------------
-- WoW Forever answers IsInGuild with no for an instant while the world is left (the game, 2026-12-27). It runs by itself at
-- each change of map, and is kept in AzerothLibTestDB.loading = { screens, failed, unjudged, last, bad }.
local BEFORE = 60      -- seconds before the first sign of a loading screen in which a "none" counts: the sign may come late
local AFTER = 10       -- seconds in the world before it is judged
local TRAIL = 80       -- lines of what came lately
local TITLE = 'module: a loading screen never makes Listen say that the guild is "none"'

local trail = {}       -- { at, text }
local nones = {}       -- the times at which Listen said "none" of the guild, in this start
local hadKey = false   -- Listen told a key of the guild, in this start
local left             -- { at, sign, frames, timer }: a sign of a loading screen came, the world is not entered yet

local function note(text)
	trail[#trail + 1] = { at = ns.age(), text = text }
	while #trail > TRAIL do table.remove(trail, 1) end
end

-- What the client itself says of the guild, without a name. Client is not asked: asking would count for it as a moment.
local function answers()
	local ok, inside = pcall(IsInGuild)
	local first = not ok and "raises" or m2.secret(inside) and "secret" or inside and "yes" or "no"
	local found, name = pcall(GetGuildInfo, "player")
	local second = not found and "raises" or m2.secret(name) and "secret" or type(name) == "string" and name ~= "" and "a name" or "no name"
	return ("IsInGuild %s, GetGuildInfo %s"):format(first, second)
end

pcall(Client.Listen, ns.guard("a change of the guild", function(what, value, why)
	if what ~= "guild" then return end
	if value then hadKey = true elseif why == "none" then nones[#nones + 1] = ns.age() end
	note("Listen guild = " .. (value and "a key" or why == "none" and "none" or "wait"))
end), true)

-- Frames drawn and timers run while the screen is up say how the client goes on meanwhile.
local counter = CreateFrame("Frame")
counter:Hide()
counter:SetScript("OnUpdate", function() if left then left.frames = left.frames + 1 end end)

local function leaving(sign)
	if not left then
		left = { at = ns.age(), sign = sign, frames = 0, timer = false }
		counter:Show()
		local this = left
		ns.later(0, function() if left == this then this.timer = true end end)
	end
	note(sign .. ": " .. answers())
end

local function judge(screen, entered)
	if not on() then return end
	local saved = type(ns.db().loading) == "table" and ns.db().loading or {}
	ns.db().loading = saved
	saved.screens, saved.failed, saved.unjudged = tonumber(saved.screens) or 0, tonumber(saved.failed) or 0, tonumber(saved.unjudged) or 0
	local from = (screen and screen.at or entered) - BEFORE
	local said = 0
	for _, at in ipairs(nones) do
		if at >= from then said = said + 1 end
	end
	local has = hadKey and Client.GuildKey() ~= nil
	local lines = { screen and ("first sign %s; frames drawn until the world was entered %d; a timer ran meanwhile: %s")
		:format(screen.sign, screen.frames, screen.timer and "yes" or "no") or "no sign before PLAYER_ENTERING_WORLD" }
	for _, entry in ipairs(trail) do
		if entry.at >= from then lines[#lines + 1] = ("%.2f %s"):format(entry.at - (screen and screen.at or entered), entry.text) end
	end
	if not has then
		saved.unjudged = saved.unjudged + 1
	else
		saved.screens = saved.screens + 1
		if said > 0 then
			saved.failed = saved.failed + 1
			saved.bad = saved.bad or table.concat(lines, "\n")      -- the first one that failed stays
		end
	end
	local out = { "AzerothLib test report, test addon " .. ns.VERSION .. ", loading screens while playing",
		("== Loading screens: %d checked, %d without a guild before and after =="):format(saved.screens, saved.unjudged),
		("[%s] %s: %d checked, after %d of them it had said so"):format(saved.screens == 0 and "not run" or saved.failed > 0 and "failed"
			or "passed", TITLE, saved.screens, saved.failed),
		"-- the latest one (seconds from its first sign)" }
	out[#out + 1] = table.concat(lines, "\n")
	if saved.bad then out[#out + 1] = "-- the first one that failed\n" .. saved.bad end
	saved.last = ns.stamp(table.concat(out, "\n"))
	if has then
		ns.say("the loading screen is checked: " .. (said > 0 and "something is wrong, and it is written down." or "passed."))
		told()
	end
end

---------------------------------------------------------------------------------------------------------------------
-- When
---------------------------------------------------------------------------------------------------------------------

-- The owner typed /azexample report: its window is open.
local function watch()
	if not on() or asked then return end
	local window = _G.AzerothLibExampleWindow
	if window and window:IsShown() then
		asked = true
		ns.say("the report of the example is there, and it is saved by itself.")
		return told()
	end
	ns.later(1, watch)
end

function play.begin()
	ns.db().play = { began = ns.stamp("").build }
	ns.meter.start()
	told()
	watch()
end

function play.on() return on() end
function play.stop()
	local saved = ns.db()
	saved.play, saved.example, saved.played, saved.loading, saved.meter, looked, asked = nil, nil, nil, nil, nil, {}, false
	ns.meter.stop()
end

-- A run that is not over keeps the report of the example too: its part of the checks reads it at the next start.
local function active()
	local run = ns.db().run
	return on() or type(run) == "table" and run.name == "go" and not run.finished
end

local events, entered = {}, false

function events.PLAYER_LOGOUT()
	if active() then keepExample() end
end

function events.PLAYER_ENTERING_WORLD()
	note("PLAYER_ENTERING_WORLD: " .. answers())
	local screen, first = left, not entered
	left = nil
	counter:Hide()
	-- the first one of a start is the login or the /reload: a change of map comes after it
	if first then nones = {} elseif on() then
		local at = ns.age()
		ns.later(AFTER, function() judge(screen, at) end)
	end
	if first then
		entered = true
		if active() then ns.hearErrors() end
		if on() then
			ns.meter.start()
			ns.later(8, told)
			local left = WANTED * 60 - played()
			if left > 0 then ns.later(left + 1, told) end      -- so that the player knows when the half hour is over
			watch()
		end
	end
	if not on() then return end
	local where = kind()
	if where then
		ns.later(SETTLE, function() if kind() == where then look("instance " .. where) end end)
	end
end

function events.PLAYER_LEAVING_WORLD() leaving("PLAYER_LEAVING_WORLD") end
function events.LOADING_SCREEN_ENABLED() leaving("LOADING_SCREEN_ENABLED") end
function events.LOADING_SCREEN_DISABLED() note("LOADING_SCREEN_DISABLED: " .. answers()) end
function events.ADDON_RESTRICTION_STATE_CHANGED() note("ADDON_RESTRICTION_STATE_CHANGED: " .. answers()) end
function events.PLAYER_GUILD_UPDATE() note("PLAYER_GUILD_UPDATE: " .. answers()) end
function events.INITIAL_CLUBS_LOADED() note("INITIAL_CLUBS_LOADED: " .. answers()) end

function events.ENCOUNTER_END()
	if on() then ns.later(2, function() look("after a boss") end) end
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", ns.guard("an event", function(_, event) events[event]() end))
for event in pairs(events) do pcall(frame.RegisterEvent, frame, event) end
