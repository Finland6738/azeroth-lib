-- /aztest all: everything of M1 and M2 that one client can check, from one command, in one report. It runs the checks of
-- /aztest check, then those of /aztest m2, then /aztest solo, one after the other so that none is measured while another
-- works. If a fight starts meanwhile, it records what /aztest m2 records in a fight, once.
local _, ns = ...
local m2 = ns.m2

local state      -- of the latest /aztest all: { running, fought, waiting }

local function inFight() return InCombatLockdown and InCombatLockdown() and true or false end

-- Each part on its own: one that cannot be made does not take the other with it.
local function part(make)
	local ok, text = pcall(make)
	if ok then return text end
	ns.caught("the report", text)
	return "[failed] a part of the report could not be made"
end

local function text() return part(ns.report) .. "\n\n" .. part(m2.reportText) end

local function show() ns.publish("all", text()) end

-- After the fight and the messages, /aztest m2 once more, as its checklist asks after a fight: then the window.
local function lastLook(run)
	run.waiting = false
	ns.outOfCombat(function()
		if state ~= run then return end
		if m2.run(function() ns.outOfCombat(show) end) == false then show() end
	end)
end

local function finished(run)
	if state ~= run then return end
	run.running = false
	if not run.fought then
		run.waiting = true
		ns.say("all checks done except the fight: fight anything for a few seconds, the window opens when it ends")
		return
	end
	lastLook(run)
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", ns.guard("an event", function(_, event)
	local run = state
	if not run then return end
	if event == "PLAYER_REGEN_DISABLED" then
		if run.fought then return end
		-- the lockdown comes after the event
		ns.later(1, function()
			if state ~= run or run.fought or not inFight() then return end
			run.fought = true
			m2.run(nil, "the checks of a fight are recorded; nothing to type")
		end)
	elseif run.waiting and run.fought then
		ns.later(2, function()
			if state == run and run.waiting then lastLook(run) end
		end)
	end
end))
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")

function ns.all()
	if inFight() then return ns.say("type /aztest all out of combat") end
	if state and state.running then return ns.say("/aztest all is already running") end
	local run = { running = true }
	local function messages()
		if state ~= run then return end
		ns.say("now the messages, about 3 minutes: fight anything for a few seconds, now or later")
		if not ns.solo.run(function() finished(run) end) then run.running = false end
	end
	local function client()
		if state ~= run then return end
		-- in a fight /aztest m2 only records and goes no further: the whole of it waits for the end
		ns.outOfCombat(function()
			if state == run and m2.run(messages) == false then run.running = false end
		end)
	end
	state = run
	if not ns.runChecks(client) then
		run.running = false
		return ns.say("the checks are already running")
	end
	ns.say("checking everything one client can check, about 3 minutes; the game stops for half a second")
end

function ns.allReport()
	if not state then return ns.say("type /aztest all first") end
	ns.outOfCombat(show)
end

function ns.clearAll() state = nil end
