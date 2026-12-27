-- What is kept for the coordinating session while the owner plays with the example addon on: its report at every logout and /reload,
-- and the checks of M2 once in each kind of instance and after a boss. Only after /aztest go, until /aztest reset. The example knows
-- nothing of it: its report is asked with its own command, and read from its window.
local _, ns = ...
local m2 = ns.m2

local KEPT = 12         -- reports of the example, one for each start of the game or /reload
local SETTLE = 15       -- seconds in an instance before the checks
local KINDS = { party = true, raid = true, pvp = true, arena = true, scenario = true }
local QUIT = "quit the game (Esc, Exit Game). Then tell the coordinating session that you have done it"

local play = { NEXT = "play as you like, a dungeon too if one happens. When you have had enough, type /azexample report" }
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
	while #list > KEPT do table.remove(list, 1) end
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
-- When
---------------------------------------------------------------------------------------------------------------------
local function told() if on() then ns.say("NEXT: " .. (asked and QUIT or play.NEXT)) end end
play.told = told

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
	told()
	watch()
end

function play.on() return on() end
function play.stop() ns.db().play, ns.db().example, looked, asked = nil, nil, {}, false end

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
	if not entered then
		entered = true
		if active() then ns.hearErrors() end
		if on() then
			ns.later(8, told)
			watch()
		end
	end
	if not on() then return end
	local where = kind()
	if where then
		ns.later(SETTLE, function() if kind() == where then look("instance " .. where) end end)
	end
end

function events.ENCOUNTER_END()
	if on() then ns.later(2, function() look("after a boss") end) end
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", ns.guard("an event", function(_, event) events[event]() end))
for event in pairs(events) do pcall(frame.RegisterEvent, frame, event) end
