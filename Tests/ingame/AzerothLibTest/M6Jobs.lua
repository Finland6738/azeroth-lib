-- /aztest limit: what Jobs has since MINOR 2 (docs/adr/0015, 0016), the limit of one addon, the frames in which no job may run,
-- and the groups that stop and go on.
-- Optional, so not in /aztest session. About ten seconds out of combat, then one fight: docs/checklists/M6-jobs.md.
local _, ns = ...
local m2, session = ns.m2, ns.session
local Jobs = LibStub("AzerothLib-Jobs-1.0")
local clock = debugprofilestop

local LIMIT, COMBAT = 4, 1      -- ms, as the module has them
local UNIT = 0.25               -- ms of one unit of work
local SPARE = 1                 -- ms a frame may take more, for what is not a unit
local MANY = 200                -- jobs that wait
local QUIET, WORK = 1.5, 1      -- seconds of a fight in which jobs only wait, then with one that works
local CALM = 1                  -- seconds without a fight before a step that must have none
local FIGHT = "fight anything for at least five seconds, until it is dead"

m2.allow("Jobs M6Jobs AzerothLibTest limit")

local T, titles = {}, {}
local function title(key, text) titles[#titles + 1], T[key] = text, text end
title("own", "module: an addon with maxMs 1 holds no frame longer than that and one unit")
title("rest", "module: what it leaves of a frame is for another addon")
title("change", "module: SetMaxMs(2) gives it more while its work goes on")
title("held", "module: jobs that are held work within half a second when hold lets them go")
title("heldCost", "client: time of a frame of Jobs with 200 jobs held")
title("paused", "module: the jobs of a paused group do not work, also one that has begun, and the frame of Jobs is hidden")
title("back", "module: when the group goes on they work, by priority and then by age, and the begun one ends")
title("pauseCost", "client: time to stop and let go a group of 200 jobs")
title("waited", "module: no job without combat works in the fight")
title("fightCost", "client: time of a frame of Jobs in a fight with 200 jobs waiting")
title("fight", "module: a job with combat holds no frame of the fight longer than 1 ms and one unit, with maxMs 2")
title("after", "module: the jobs that waited work in the first frame after the fight")
title("tries", "client: fights that were needed")

-- Holds the game for UNIT ms. With a clock that stands it still ends.
local longest = 0
local function unit()
	local from, n = clock(), 0
	repeat n = n + 1 until clock() - from >= UNIT or n >= 100000
	longest = math.max(longest, clock() - from)
end
local function endless(yield) while true do unit() yield() end end

-- An object of Jobs that counts the ms of each frame
local function measured(name, opts)
	local m, at = { held = {} }, nil
	opts.onMeasure = function(ms)
		local time, held = GetTime(), m.held
		if time ~= at then at, held[#held + 1] = time, 0 end
		held[#held] = held[#held] + ms
	end
	m.jobs = Jobs:New(name, opts)
	-- the mean, and whether it and the single frames keep to `limit`: one frame in fifty is forgiven, the computer may stop the game
	function m.read(limit)
		local sum, top, over, n = 0, 0, 0, #m.held
		for _, ms in ipairs(m.held) do
			sum, top = sum + ms, math.max(top, ms)
			if ms > limit + longest + SPARE then over = over + 1 end
		end
		m.held, at = {}, nil
		local mean = n > 0 and sum / n or 0
		return mean, n > 0 and mean <= limit + longest + SPARE / 2 and over <= n / 50,
			("%.1f ms on average, the longest %.1f, %d of %d frames over it"):format(mean, top, over, n)
	end
	return m
end

-- Measures the OnUpdate of the module until the function it returns is called: that puts it back and gives a text.
local function watch()
	local frame, sum, top, n = Jobs.frame, 0, 0, 0
	local real = frame:GetScript("OnUpdate")
	local function timed(...)
		local from = clock()
		real(...)
		local ms = clock() - from
		sum, top, n = sum + ms, math.max(top, ms), n + 1
	end
	frame:SetScript("OnUpdate", timed)
	return function()
		if frame:GetScript("OnUpdate") == timed then frame:SetScript("OnUpdate", real) end
		return n == 0 and "no frame was seen" or ("%.4f ms on average, the longest %.3f, of %d frames"):format(sum / n, top, n)
	end
end

local function fighting() return m2.yes(InCombatLockdown) end

-- Runs a step that a fight would spoil: outside a fight, jobs without `combat` do not work in one. When a fight touched it, what it
-- found is thrown away and it runs again. A creature may attack before the player is asked to fight: seen in the game, 2026-12-29.
local function outside(step, state, go)
	local tried, fought = { lines = {} }, false
	local watcher = CreateFrame("Frame")
	watcher:SetScript("OnUpdate", function() fought = fought or fighting() end)
	local function again()
		session.tell("get out of the fight and stand still. The checks go on by themselves")
		local function look()
			if fighting() then return ns.later(0.1, look) end
			ns.later(CALM, function()
				if fighting() then return look() end
				outside(step, state, go)
			end)
		end
		look()
	end
	step(tried, function()
		watcher:Hide()
		if fought or fighting() then return again() end
		session.keep(state, tried)
		go()
	end)
end

local steps = {}

function steps.limit(state, go)
	local slow, other = measured("Slow", { maxMs = 1 }), measured("Other", {})
	local first, second = slow.jobs:Run(endless), other.jobs:Run(endless)
	ns.later(2, function()
		local mean, ok, text = slow.read(1)
		session.check(state, T.own, ok, "no frame over it", text)
		local theirs = other.read(LIMIT)
		session.check(state, T.rest, theirs > mean * 1.5, "more than the first", ("%.1f ms, and the first %.1f"):format(theirs, mean))
		slow.jobs:SetMaxMs(2)
		ns.later(2, function()
			local more, fits = slow.read(2)
			session.check(state, T.change, fits and more > mean * 1.3, "more than before, and no frame over it", ("%.1f ms, before %.1f"):format(more, mean))
			first:Cancel()
			second:Cancel()
			go()
		end)
	end)
end

function steps.held(state, go)
	local on, ran, freed, last = true, 0, nil, nil
	local jobs = Jobs:New("Held", { hold = function() return on end })
	for _ = 1, MANY do jobs:Run(function() ran, last = ran + 1, GetTime() end) end
	local stop = watch()
	ns.later(2, function()
		session.fact(state, T.heldCost, stop())
		on, freed = false, GetTime()
		ns.later(1.5, function()
			session.check(state, T.held, ran == MANY and last - freed <= 0.8, MANY .. " within 0.8 s", ("%d, the last after %.2f s"):format(ran, (last or freed) - freed))
			go()
		end)
	end)
end

function steps.groups(state, go)
	local jobs, units, order = Jobs:New("Groups"), 0, {}
	jobs:Run(function(yield)
		for _ = 1, 3 do
			units = units + 1
			yield(0)
		end
	end, "begun", { group = "out" })
	jobs:SetPaused("out", true)
	local function goAndStop()
		jobs:SetPaused("out", false)
		jobs:SetPaused("out", true)
	end
	for i = 1, MANY do
		jobs:Run(function() order[#order + 1] = i end, nil, { group = "out", priority = i % 2 })
		if i == MANY / 2 then goAndStop() end      -- some have been moved more often than others
	end
	local from = clock()
	goAndStop()
	session.fact(state, T.pauseCost, ("%.3f ms"):format(clock() - from))
	ns.later(1, function()
		local shown = m2.yes(function() return Jobs.frame:IsShown() end)
		session.check(state, T.paused, units <= 1 and #order == 0 and not shown, "none, and hidden",
			("%d worked, the begun one did %d of 3, the frame is %s"):format(#order, units, shown and "shown" or "hidden"))
		jobs:SetPaused("out", false)
		ns.later(0.5, function()
			local wrong = 0
			for at, i in ipairs(order) do      -- the odd ones have the higher priority
				if i ~= (at <= MANY / 2 and 2 * at - 1 or 2 * at - MANY) then wrong = wrong + 1 end
			end
			session.check(state, T.back, #order == MANY and wrong == 0 and units == 3 and jobs:Count() == 0, MANY .. " in their order",
				("%d, out of their place %d, the begun one did %d of 3"):format(#order, wrong, units))
			go()
		end)
	end)
end

function steps.fight(state, go)
	local fight = {}      -- a new one when a fight was too short
	local watcher = CreateFrame("Frame")
	watcher:SetScript("OnUpdate", function()
		if fight.began and not fight.freed and not fighting() then fight.freed = GetTime() end
	end)
	local tries, begin = 0, nil
	local function again()      -- the fight ended too early
		if fight.stop then fight.stop() end
		fight.waiting:Cancel("all")
		for i = 1, MANY do fight.waiting:Cancel(i) end
		if fight.handle then fight.handle:Cancel() end
		session.tell(FIGHT .. ". The last one was too short")
		begin()
	end
	local function look()
		if not fighting() then return ns.later(0.1, look) end
		local this = fight
		tries = tries + 1
		this.began, this.ran, this.wrong = true, 0, 0
		this.waiting = Jobs:New("Waiting")
		for i = 1, MANY do
			this.waiting:Run(function()
				this.ran = this.ran + 1
				if not this.freed and fighting() then this.wrong = this.wrong + 1 end
				this.first = this.first or GetTime()
			end, i)
		end
		this.stop = watch()
		ns.later(QUIET, function()
			local cost = this.stop()
			this.stop = nil
			if this.freed then return again() end
			local worker = measured("Fighter", { maxMs = 2 })
			this.handle = worker.jobs:Run(endless, nil, { combat = true })
			ns.later(WORK, function()
				if this.freed then return again() end
				this.handle:Cancel()
				local _, ok, text = worker.read(COMBAT)
				session.check(state, T.fight, ok, "no frame over it", text)
				session.fact(state, T.fightCost, cost)
				session.tell("end the fight, then wait two seconds")
				local function over()
					if not this.freed then return ns.later(0.1, over) end
					ns.later(1, function()
						watcher:Hide()
						session.check(state, T.waited, this.wrong == 0, "none", this.wrong .. " of " .. MANY)
						local late = this.first and math.max(this.first - this.freed, 0)
						session.check(state, T.after, this.ran == MANY and late <= 0.1, MANY .. ", the first within 0.1 s",
							("%d, the first after %.3f s"):format(this.ran, late or 0))
						session.fact(state, T.tries, tries)
						go()
					end)
				end
				over()
			end)
		end)
	end
	function begin()
		fight = {}
		look()
	end
	session.tell(FIGHT)
	begin()
end

session.add({
	key = "limit", title = "The limit of one addon, jobs that wait and groups that stop", titles = titles, optional = true,
	limit = false,      -- it waits for a fight: when, only the player knows
	help = "optional: the limit of one addon, a group of jobs that stops, and 200 jobs that wait in a fight; docs/checklists/M6-jobs.md says what to do",
	begin = function(state, done)
		if type(clock) ~= "function" then
			for _, name in ipairs(titles) do session.skip(state, name, "this client has no debugprofilestop") end
			return done()
		end
		session.tell("wait, about ten seconds. The game may stutter: that is on purpose")
		local order, at = { "limit", "held", "groups", "fight" }, 0
		local function go()
			at = at + 1
			if not order[at] then return done() end
			ns.later(0.1, function()
				local step, ok, err = steps[order[at]], nil, nil
				if step == steps.fight then ok, err = pcall(step, state, go) else ok, err = pcall(outside, step, state, go) end
				if ok then return end
				session.check(state, "module: the step " .. order[at] .. " of these checks", false, "no error", m2.outline(err))
				go()
			end)
		end
		go()
	end,
	needs = function() return nil end,
})
