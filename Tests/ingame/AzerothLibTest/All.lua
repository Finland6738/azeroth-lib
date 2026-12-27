-- /aztest all: everything of M1 and M2 that one client can check, from one command, in one report. It runs the checks of
-- /aztest check, then those of /aztest m2, then /aztest solo, one after the other so that none is measured while another
-- works. If a fight starts meanwhile, it records what /aztest m2 records in a fight, once.
local _, ns = ...
local m2 = ns.m2

local state      -- of the latest /aztest all: { running, fought, waiting, guide }

local function inFight() return InCombatLockdown and InCombatLockdown() and true or false end

-- Each part on its own: one that cannot be made does not take the other with it.
local function part(make)
	local ok, text = pcall(make)
	if ok then return text end
	ns.caught("the report", text)
	return "[failed] a part of the report could not be made"
end

local function text() return part(ns.report) .. "\n\n" .. part(m2.reportText) end

-- guide: what ns.all was given, by /aztest go
local function show(run)
	if run.guide then return run.guide.done(text()) end
	ns.publish("all", text())
end

-- After the fight and the messages, /aztest m2 once more, as its checklist asks after a fight: then the window.
local function lastLook(run)
	run.waiting = false
	ns.outOfCombat(function()
		if state ~= run then return end
		if m2.run(function() ns.outOfCombat(function() show(run) end) end) == false then show(run) end
	end)
end

local function finished(run)
	if state ~= run then return end
	run.running = false
	if not run.fought then
		run.waiting = true
		if run.guide then return run.guide.ask("fight anything for a few seconds: that is all that is missing here") end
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
			if run.guide and not run.waiting then run.guide.ask("the fight was seen. Now wait for another line, 6 minutes at most: play if you like, without a /reload") end
		end)
	elseif run.waiting and run.fought then
		ns.later(2, function()
			if state == run and run.waiting then lastLook(run) end
		end)
	end
end))
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")

-- guide = { ask = fn(text), what the player does now; fight = its text while the messages leave; done = fn(report) in place of the
-- window }, or nil. true when it began.
function ns.all(guide)
	if inFight() then ns.say("type /aztest all out of combat") return false end
	if state and (state.running or state.waiting and state.guide) then ns.say("/aztest all is already running") return false end
	local run = { running = true, guide = guide }
	local function messages()
		if state ~= run then return end
		if not guide then ns.say("now the messages, about 6 minutes: fight anything for a few seconds, now or later")
		elseif run.fought then guide.ask("wait for another line, about 6 minutes: play if you like, without a /reload")
		else guide.ask(guide.fight) end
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
		ns.say("the checks are already running")
		return false
	end
	ns.say("checking everything one client can check, about 6 minutes; the game stops for half a second")
	return true
end

function ns.allReport()
	if not state then return ns.say("type /aztest all first") end
	ns.outOfCombat(function() show({}) end)
end

function ns.clearAll() state = nil end
