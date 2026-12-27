-- The part of Jobs (docs/adr/0011, "To check in the game") in /aztest session. At the command: the longest frame of the
-- same work done in one go and in slices, two addons that share a frame, and what Lua and the client do with a job. At the
-- later starts: a job begun while the addon loads, and the frames of a loading screen.
local _, ns = ...
local m2, session = ns.m2, ns.session
local Jobs = LibStub("AzerothLib-Jobs-1.0")

local LIMIT = 4          -- ms, as the module has it out of combat
local UNIT = 0.25        -- ms of one unit of work
local UNITS = 1600       -- 0.4 s: in one go it holds the game for that long, on purpose
local PAIR = 2000        -- units of each of two addons at once: one second for both
local SPARE = 1          -- ms a frame may take more, for what is not a unit
local HOWS = { "reload", "login" }

m2.allow("Jobs M4Jobs AzerothLibTest yield across metamethod C-call boundary coroutine resume job on purpose raises")

local T = { drawn = {}, first = {} }
local titles = {}
local function title(text) titles[#titles + 1] = text return text end
T.quiet = title("client: the longest frame of a second with no work")
T.whole = title("client: the longest frame with 0.4 s of work in one go")
T.sliced = title("client: the longest frame with the same work in slices")
T.all = title("module: every unit of the work was done, once")
T.limit = title("module: a second of work of two addons holds no frame longer than the limit and one unit")
T.share = title("module: two addons with the same work get the same time")
T.told = title("module: a yield inside a pcall is told, or it works")
T.words = title("client: what a yield inside a pcall does")
T.next = title("module: a job that raises stops no other")
T.stack = title("client: the stack of a job that raised")
T.cost = title("client: time of a yield when there is room")
T.grain = title("client: the smallest step of the clock")
T.hidden = title("module: its frame is hidden when nothing is left to do")
T.early = title("module: a job begun at ADDON_LOADED ends")
for _, how in ipairs(HOWS) do
	local after = how == "reload" and ", after a /reload" or ", after a login"
	T.drawn[how] = title("client: frames drawn between ADDON_LOADED and PLAYER_ENTERING_WORLD" .. after)
	T.first[how] = title("client: the first five frames in the world" .. after)
end

---------------------------------------------------------------------------------------------------------------------
-- The clock, a unit of work and the frames
---------------------------------------------------------------------------------------------------------------------
local clock = debugprofilestop

-- Holds the game for UNIT ms. With a clock that stands it still ends.
local function unit()
	local from, n = clock(), 0
	repeat n = n + 1 until clock() - from >= UNIT or n >= 100000
	return clock() - from
end

-- The length of the frames, from one OnUpdate to the next: all that the client does, and not only the addon.
local watcher = CreateFrame("Frame")
watcher:Hide()
local last, each
watcher:SetScript("OnUpdate", function()
	local now = clock()
	if last then each(now - last) end
	last = now
end)
local function watch(fn)
	last, each = nil, fn
	if fn then watcher:Show() else watcher:Hide() end
end

-- start(finish) under the eyes of the watcher; then after(the longest frame, how many)
local function longest(start, after)
	local most, n = 0, 0
	watch(function(ms) most, n = math.max(most, ms), n + 1 end)
	-- the first frame gives the watcher its start, and the last ones are seen whole
	ns.later(0.1, function()
		start(function()
			ns.later(0.1, function()
				watch(nil)
				after(("%.0f ms, of %d frames"):format(most, n))
			end)
		end)
	end)
end

---------------------------------------------------------------------------------------------------------------------
-- What is done at the command, one after the other: each calls go() when it has ended
---------------------------------------------------------------------------------------------------------------------
local steps = {}

steps[#steps + 1] = function(state, go)
	longest(function(finish) ns.later(1, finish) end, function(text)
		session.fact(state, T.quiet, text)
		go()
	end)
end

steps[#steps + 1] = function(state, go)
	longest(function(finish)
		for _ = 1, ns.jobsUnits or UNITS do unit() end
		finish()
	end, function(text)
		session.fact(state, T.whole, text)
		go()
	end)
end

steps[#steps + 1] = function(state, go)
	local units, n, wrong = ns.jobsUnits or UNITS, 0, 0
	longest(function(finish)
		Jobs:New("One"):Run(function(yield)
			for i = 1, units do
				unit()
				n = n + 1
				if n ~= i then wrong = wrong + 1 end
				yield()
			end
			finish()
		end)
	end, function(text)
		session.fact(state, T.sliced, text)
		session.check(state, T.all, n == units and wrong == 0, units .. " units", n .. " units, " .. wrong .. " out of order")
		go()
	end)
end

steps[#steps + 1] = function(state, go)
	local units = ns.jobsUnits or PAIR
	local at, frames, held, most = nil, 0, {}, 0      -- held: ms of work in each frame
	local used, ended = { 0, 0 }, 0
	local function finish()
		ended = ended + 1
		if ended == 1 then
			-- the slice of the one that has ended is not counted yet: a frame of work more or less
			local a, b = used[1], used[2]
			session.check(state, T.share, math.abs(a - b) <= 3 * LIMIT + most, "nearly the same time",
				("%.0f and %.0f ms when the first had ended"):format(a, b))
			return
		end
		ns.later(0.1, function()
			local over, top = 0, 0
			for i = 1, frames do
				top = math.max(top, held[i])
				if held[i] > LIMIT + most + SPARE then over = over + 1 end
			end
			-- the computer may stop the game for a moment, also between two units: one frame in fifty is forgiven
			session.check(state, T.limit, frames > 0 and over <= frames / 50, "no frame over the limit",
				("the longest %.1f ms, with a limit of %d and a unit of %.1f; %d of %d frames over it"):format(top, LIMIT, most, over, frames))
			go()
		end)
	end
	for i = 1, 2 do
		Jobs:New("Two" .. i, { onMeasure = function(ms)
			local time = GetTime()
			if time ~= at then at, frames = time, frames + 1 end
			held[frames] = (held[frames] or 0) + ms
			used[i] = used[i] + ms
		end }):Run(function(yield)
			for _ = 1, units do
				most = math.max(most, unit())
				yield()
			end
			finish()
		end)
	end
end

steps[#steps + 1] = function(state, go)
	local jobs, stack, ok, err = nil, nil, nil, nil
	jobs = Jobs:New("Three", { quietErrors = true, onError = function(_, key, text) if key == "raises" then stack = text or "none" end end })
	jobs:Run(function(yield)
		ok, err = pcall(function() yield(0) end)
	end)
	jobs:Run(function(yield)
		yield(0)
		error("on purpose: a job raises", 0)
	end, "raises")
	jobs:Run(function(yield)
		yield(0)
		local kind = jobs.errors[1] and jobs.errors[1].kind
		session.check(state, T.told, ok or kind == "yield", "an error of the kind yield", ok and "it works" or kind == "yield" and "told" or "nothing")
		session.fact(state, T.words, ok and "it gives way" or "it raises: " .. m2.outline(err))
		session.check(state, T.next, stack ~= nil, "the error before this one", "the next one worked")
		session.fact(state, T.stack, stack == "none" and "the client gives none" or m2.outline(stack))
		go()
	end)
end

steps[#steps + 1] = function(state, go)
	Jobs:New("Four"):Run(function(yield)
		yield(0)
		local n = 100
		local from = clock()
		for _ = 1, n do yield() end
		local ms = clock() - from
		session.fact(state, T.cost, ms < LIMIT and ("%.2f millionths of a second"):format(ms) or "more than can be measured so")
		-- a coarse clock would end the slices too early: the module allows fifty looks at the same time
		local least = math.huge
		for _ = 1, 50 do
			local before, now, looks = clock(), nil, 0
			repeat now, looks = clock(), looks + 1 until now ~= before or looks >= 100000
			if now > before then least = math.min(least, now - before) end
		end
		session.fact(state, T.grain, least < math.huge and ("%.4f ms"):format(least) or "it stands")
		-- out of the job, which has ended then
		ns.later(0.1, function()
			local shown = Jobs.frame and Jobs.frame:IsShown()
			session.check(state, T.hidden, not shown, "hidden", shown and "shown" or "hidden")
			go()
		end)
	end)
end

---------------------------------------------------------------------------------------------------------------------
-- The part
---------------------------------------------------------------------------------------------------------------------
local early          -- of this start: { units, before, ended, drawn, first }

local part = { key = "jobs", title = "Jobs", titles = titles,
	help = "of those only the checks of Jobs: long work in slices; it holds the game for half a second, on purpose" }

function part.begin(state, done)
	state.seen = {}
	if type(clock) ~= "function" then
		state.noClock = true
		for _, name in ipairs(titles) do session.skip(state, name, "this client has no debugprofilestop") end
		return done()
	end
	local at = 0
	local function go()
		at = at + 1
		if not steps[at] then return done() end
		-- each in a frame of its own. What raises in it is a line, and the others go on
		ns.later(0.1, function()
			local ok, err = pcall(steps[at], state, go)
			if ok then return end
			watch(nil)
			session.check(state, "module: the step " .. at .. " of these checks", false, "no error", m2.outline(err))
			go()
		end)
	end
	go()
end

function part.loaded(state)
	if state.noClock then return end
	early = { units = 0, drawn = 0, first = {} }
	watch(function(ms)
		if not early.before then early.drawn = early.drawn + 1
		elseif #early.first < 5 then early.first[#early.first + 1] = ("%.0f"):format(ms)
		else watch(nil) end
	end)
	last = clock()
	Jobs:New("Early"):Run(function(yield)
		for _ = 1, 40 do
			unit()
			early.units = early.units + 1
			yield()
		end
		early.ended = true
	end)
end

function part.arrived(state, how)
	state.seen[how] = true
	if not early then return end
	early.how, early.before = how, early.units
	last = clock()
end

function part.work(state, done)
	if not early then return done() end
	local tries = 0
	local function look()
		tries = tries + 1
		if tries < 40 and not (early.ended and #early.first == 5) then return ns.later(0.5, look) end
		watch(nil)
		session.check(state, T.early, early.ended, "40 units", ("%d units, %d of them before PLAYER_ENTERING_WORLD"):format(early.units, early.before))
		session.fact(state, T.drawn[early.how], early.drawn)
		session.fact(state, T.first[early.how], table.concat(early.first, ", ") .. " ms")
		done()
	end
	look()
end

-- Both kinds of start are seen in the whole session; alone, a login is enough.
function part.needs(state) return not state.noClock and not state.seen.login and "login" or nil end

session.add(part)
