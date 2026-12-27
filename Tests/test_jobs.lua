-- AzerothLib-Jobs-1.0 with a clock under control: work(ms) is the only thing that takes time, and every frame says how
-- long it was held.
local FILE = "AzerothLib-Jobs-1.0/AzerothLib-Jobs-1.0.lua"
local LIMIT, COMBAT = 4, 1      -- as the module has them (docs/adr/0011)

local function env() return getfenv(LibStub.GetLibrary) end

-- The clock of a client. It never stands between two frames.
local function clock()
	local E = env()
	if not Client.ms then
		Client.ms = 5000
		E.debugprofilestop = function() return Client.ms end
	end
end
local function work(ms) Client.ms = Client.ms + ms end

local function newJobs(name, opts)
	clock()
	if not LibStub("AzerothLib-Jobs-1.0", true) then
		load(FILE)
		Client.ms = Client.ms + 0.5      -- the other files of the addon
	end
	return LibStub("AzerothLib-Jobs-1.0"):New(name or "Test", opts)
end

local function driver() return LibStub("AzerothLib-Jobs-1.0").frame end

-- One frame: `before` plays the events of it. Returns the ms it was held.
local function frame(before)
	clock()
	Client.ms = Client.ms + 0.5      -- the game's own work
	Client.time = Client.time + 1 / 64
	local from = Client.ms
	if before then before() end
	for _, f in ipairs(Client.frames) do
		if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f, 1 / 64) end
	end
	return Client.ms - from
end

-- Frames until nothing waits. Returns how many, and the longest.
local function drain(most)
	local n, longest = 0, 0
	while driver().shown do
		n, longest = n + 1, math.max(longest, frame())
		assert(n <= (most or 5000), "still working")
	end
	return n, longest
end

local function units(n, ms, each)
	return function(yield)
		for i = 1, n do
			work(ms)
			if each then each(i) end
			yield()
		end
	end
end

local function say(log, text) return function() log[#log + 1] = text end end
local function said(log) return table.concat(log, " ") end

-- fills the frame, so that what is asked next waits
local function fill() newJobs("Filler"):Run(function() work(LIMIT) end) end

local function near(actual, expected, note)
	if math.abs(actual - expected) > 1e-6 then error((note or "") .. ": expected " .. expected .. ", got " .. actual, 2) end
end

---------------------------------------------------------------------------------------------------------------------
-- The limit
---------------------------------------------------------------------------------------------------------------------
it("one second of small units never holds a frame longer than the limit and one unit", function()
	for _, unit in ipairs({ 0.0625, 0.25, 0.75, 3 }) do
		local jobs, done = newJobs(), 0
		local handle
		local first = frame(function() handle = jobs:Run(units(1000 / unit, unit, function() done = done + 1 end)) end)
		eq(handle:Waiting(), true)
		local n, longest = drain()
		eq(math.max(first, longest) <= LIMIT + unit, true, "a frame of " .. math.max(first, longest))
		eq(done, math.floor(1000 / unit))
		eq(handle:Waiting(), false)
		eq(n <= 1000 / LIMIT + 2, true, n .. " frames: no time is wasted")
	end
end)

it("one heavy unit holds its own frame, and no other", function()
	local jobs, held = newJobs(), {}
	jobs:Run(function(yield)
		for i = 1, 100 do
			work(i == 50 and 40 or 0.5)
			yield()
		end
	end)
	while driver().shown do held[#held + 1] = frame() end
	table.sort(held)
	eq(held[#held] >= 40 and held[#held] <= LIMIT + 40, true, held[#held])
	eq(held[#held - 1] <= LIMIT + 0.5, true, held[#held - 1])
end)

it("work asked in the events of a frame and the work of its OnUpdate share one limit", function()
	local jobs = newJobs()
	local held = frame(function()
		for _ = 1, 40 do jobs:Run(function() work(0.5) end) end
	end)
	eq(held <= LIMIT + 0.5, true, held)
	for i = 1, 30 do
		held = frame(function() jobs:Run(units(20, 0.5)) end)
		eq(held <= LIMIT + 0.5, true, "frame " .. i .. ": " .. held)
	end
end)

it("many jobs that do nothing do not go past the limit either", function()
	local jobs, n = newJobs(), 0
	fill()
	for _ = 1, 3000 do jobs:Run(function() n = n + 1 work(0.01) end) end
	local frames, longest = drain()
	eq(n, 3000)
	eq(longest <= LIMIT + 0.02, true, longest)
	eq(frames >= 7, true)
end)

it("a job that asks for itself again and again does not hold a frame", function()
	local jobs, n = newJobs(), 0
	local function again() n = n + 1 work(0.25) if n < 100 then jobs:Run(again) end end
	jobs:Run(again)
	local _, longest = drain()
	eq(n, 100)
	eq(longest <= LIMIT + 0.25, true, longest)
end)

---------------------------------------------------------------------------------------------------------------------
-- At once
---------------------------------------------------------------------------------------------------------------------
it("runs at once when there is room, inside the call, and leaves no frame shown", function()
	local jobs, log = newJobs(), {}
	eq(driver().shown, false, "nothing is shown before the first job")
	local handle = jobs:Run(function(yield) log[1] = type(yield) yield() log[2] = "end" end)
	eq(said(log), "function end")
	eq(handle:Waiting(), false)
	eq(handle:Cancel(), false)
	eq(driver().shown, false)
	eq(jobs:Count(), 0)
	eq(#Client.timers, 0)
end)

it("waits when the frame is full, and runs at the next one", function()
	local jobs, log = newJobs(), {}
	fill()
	local handle = jobs:Run(say(log, "x"))
	eq(#log, 0)
	eq(handle:Waiting(), true)
	eq(jobs:Count(), 1)
	eq(driver().shown, true)
	frame()
	eq(said(log), "x")
	eq(driver().shown, false)
end)

it("a job started inside another one waits for its turn", function()
	local jobs, log = newJobs(), {}
	jobs:Run(function() jobs:Run(say(log, "inner")) log[#log + 1] = "outer" end)
	eq(said(log), "outer")
	frame()
	eq(said(log), "outer inner")
end)

---------------------------------------------------------------------------------------------------------------------
-- Order
---------------------------------------------------------------------------------------------------------------------
it("the higher priority first, then the older; a job goes on until its end before the next one", function()
	local jobs, log = newJobs(), {}
	local function job(name) return function(yield) for i = 1, 2 do work(3) log[#log + 1] = name .. i yield() end end end
	fill()
	jobs:Run(job("a"))
	jobs:Run(job("low"), nil, { priority = -1 })
	jobs:Run(job("b"))
	jobs:Run(job("high"), nil, { priority = 2.5 })
	jobs:Run(job("c"))
	drain()
	eq(said(log), "high1 high2 a1 a2 b1 b2 c1 c2 low1 low2")
end)

it("a job of higher priority goes in front of one that has begun", function()
	local jobs, log = newJobs(), {}
	jobs:Run(units(8, 3, function(i) log[#log + 1] = i end))
	frame()
	jobs:Run(say(log, "now"), nil, { priority = 1 })
	drain()
	eq(said(log), "1 2 3 4 now 5 6 7 8")
end)

---------------------------------------------------------------------------------------------------------------------
-- Several addons
---------------------------------------------------------------------------------------------------------------------
it("three addons that start together share one limit, and end within a frame's work of each other", function()
	local left, ended = { 300, 300, 300 }, {}
	local n = 0
	for i = 1, 3 do
		newJobs("Addon" .. i):Run(units(300, 1, function() left[i] = left[i] - 1 end))
	end
	while driver().shown do
		local held = frame()
		n = n + 1
		eq(held <= LIMIT + 1, true, held)
		for i = 1, 3 do
			if left[i] == 0 then ended[i] = ended[i] or n end
			for j = 1, 3 do
				if left[i] > 0 and left[j] > 0 then eq(math.abs(left[i] - left[j]) <= 2 * LIMIT, true, "together") end
			end
		end
	end
	eq(math.max(ended[1], ended[2], ended[3]) - math.min(ended[1], ended[2], ended[3]) <= 4, true)
end)

it("an addon with heavy units pays for them: the others get as much time as it does", function()
	local heavy, light = 0, 0
	newJobs("Heavy"):Run(units(1000, 30, function() heavy = heavy + 30 end))
	newJobs("Light"):Run(units(100000, 0.25, function() light = light + 0.25 end))
	for _ = 1, 400 do frame() end
	eq(light > 300, true)
	eq(math.abs(heavy - light) <= 35, true, heavy .. " and " .. light)
end)

it("an addon that asks without end starves nobody, whatever its priority", function()
	local greedy, small = newJobs("Greedy"), newJobs("Small")
	local at
	local function more() work(1) greedy:Run(more, nil, { priority = 100 }) greedy:Run(more, nil, { priority = 100 }) end
	greedy:Run(more)
	for _ = 1, 10 do frame() end
	small:Run(function() at = Client.time end)
	local asked = Client.time
	for _ = 1, 3 do frame() end
	eq(at ~= nil and at - asked < 0.05, true)
end)

it("an addon that was held for long gets no credit for it", function()
	local held, other, held_, other_ = true, 0, 0, 0
	other = newJobs("Other")
	newJobs("Held", { hold = function() return held end }):Run(units(100000, 1, function() held_ = held_ + 1 end))
	other:Run(units(100000, 1, function() other_ = other_ + 1 end))
	for _ = 1, 300 do frame() end
	eq(held_, 0)
	held = false
	for _ = 1, 40 do frame() end      -- it looks again within half a second
	held_, other_ = 0, 0
	for _ = 1, 40 do frame() end
	eq(math.abs(held_ - other_) <= 2 * LIMIT, true, held_ .. " and " .. other_)
end)

---------------------------------------------------------------------------------------------------------------------
-- Keys
---------------------------------------------------------------------------------------------------------------------
it("a newer job takes the place of the one that waits with its key", function()
	local jobs, log = newJobs(), {}
	fill()
	local first = jobs:Run(say(log, "old"), "k")
	jobs:Run(say(log, "other"))
	eq(jobs:Run(say(log, "new"), "k"), first, "the same handle")
	eq(jobs:Count(), 2)
	eq(jobs:Waiting("k"), true)
	drain()
	eq(said(log), "new other")
	eq(jobs:Waiting("k"), false)
end)

it("one that has begun is not replaced: the newer waits until it has ended, whatever its priority", function()
	local jobs, log = newJobs(), {}
	jobs:Run(units(3, 3, function(i) log[#log + 1] = "old" .. i end), "k")
	eq(log[1], "old1")
	jobs:Run(say(log, "never"), "k", { priority = 9 })
	jobs:Run(say(log, "new"), "k")
	eq(jobs:Count(), 2)
	drain()
	eq(said(log), "old1 old2 old3 new")
end)

it("the same while the older one waits some seconds", function()
	local jobs, log = newJobs(), {}
	jobs:Run(function(yield) log[1] = "a" yield(1) log[#log + 1] = "b" end, "k")
	jobs:Run(say(log, "new"), "k")
	frame() frame()
	eq(said(log), "a")
	drain()
	eq(said(log), "a b new")
end)

it("two addons may use the same key", function()
	local one, two, log = newJobs("One"), newJobs("Two"), {}
	fill()
	one:Run(say(log, "one"), "k")
	two:Run(say(log, "two"), "k")
	eq(two:Cancel("k"), true)
	drain()
	eq(said(log), "one")
	eq(two:Waiting(one:Run(function() end)), false, "nor may one use the handle of the other")
end)

it("a job may ask for itself again with its key", function()
	local jobs, n = newJobs(), 0
	local function redraw() n = n + 1 if n < 3 then jobs:Run(redraw, "draw") end end
	jobs:Run(redraw, "draw")
	drain()
	eq(n, 3)
end)

---------------------------------------------------------------------------------------------------------------------
-- Waiting inside a job
---------------------------------------------------------------------------------------------------------------------
it("yield(0) gives the frame back also when there is room", function()
	local jobs, n = newJobs(), 0
	jobs:Run(function(yield) for i = 1, 3 do n = n + 1 yield(i == 2 and -5 or 0) end end)      -- less than 0 is 0
	eq(n, 1)
	frame()
	eq(n, 2)
	frame()
	eq(n, 3)
	frame()
	eq(driver().shown, false)
end)

it("yield(seconds) waits that long at least, and the others work meanwhile", function()
	local jobs, log = newJobs(), {}
	local from, at = Client.time, nil
	jobs:Run(function(yield) yield(2) at = Client.time end, nil, { priority = 5 })
	jobs:Run(say(log, "other"))
	eq(said(log), "other")
	drain()
	eq(at - from >= 2 and at - from < 2.1, true, at - from)
	jobs:Run(function(yield) yield(-3) log[2] = "minus" end)
	frame()
	eq(log[2], "minus")
end)

---------------------------------------------------------------------------------------------------------------------
-- Cancelling
---------------------------------------------------------------------------------------------------------------------
it("cancelled before its start, between two slices, while it waits and by its key", function()
	local jobs, log = newJobs(), {}
	fill()
	local handle = jobs:Run(say(log, "never"))
	eq(handle:Cancel(), true)
	eq(handle:Cancel(), false)
	eq(driver().shown, false, "nothing waits")
	handle = jobs:Run(units(10, 3, say(log, "u")), "k")
	frame()
	eq(#log, 2)
	jobs:Run(say(log, "never"), "k")
	eq(jobs:Cancel("k"), true, "the one that has begun and the one behind it")
	eq(jobs:Cancel("k"), false)
	eq(handle:Waiting(), false)
	eq(driver().shown, false)
	frame()
	handle = jobs:Run(function(yield) yield(1) log[#log + 1] = "never" end)
	eq(jobs:Cancel(handle), true)
	frame() frame()
	eq(#log, 2)
	eq(jobs:Count(), 0)
end)

it("cancelled from inside: nothing runs after the next yield, also when there is room", function()
	local jobs, log = newJobs(), {}
	fill()
	local handle
	handle = jobs:Run(function(yield)
		log[1] = tostring(handle:Cancel())
		log[2] = "goes on until yield"
		yield()
		log[3] = "never"
	end, "k")
	frame()
	eq(said(log), "true goes on until yield")
	eq(driver().shown, false)
	eq(jobs:Waiting("k"), false)
	-- with a new one of the same key, asked in the same slice
	fill()
	jobs:Run(function(yield) jobs:Cancel("k") jobs:Run(say(log, "new"), "k") yield() log[#log + 1] = "never" end, "k")
	drain()
	eq(said(log), "true goes on until yield new")
end)

it("one job cancels another, before it and after it in the line", function()
	local jobs, log = newJobs(), {}
	fill()
	local before = jobs:Run(function(yield) yield(5) log[#log + 1] = "never" end)
	local after
	jobs:Run(function() log[#log + 1] = tostring(before:Cancel()) .. tostring(after:Cancel()) end)
	after = jobs:Run(say(log, "never"))
	jobs:Run(say(log, "last"))
	frame()
	eq(said(log), "truetrue last")
	eq(driver().shown, false)
end)

---------------------------------------------------------------------------------------------------------------------
-- Errors
---------------------------------------------------------------------------------------------------------------------
it("a job that raises stops no other, and its error is kept and told once", function()
	local told = {}
	local jobs, log = newJobs(nil, { onError = function(err, key, stack) told[#told + 1] = key .. ": " .. err .. " | " .. tostring(stack) end }), {}
	env().debugstack = function(co) return type(co) end
	fill()
	jobs:Run(function(yield) work(9) yield() error("boom", 0) end, "bad")
	jobs:Run(say(log, "good"))
	for _ = 1, 2 do drain() jobs:Run(function() error("boom", 0) end, "bad") end
	eq(said(log), "good")
	eq(jobs.errorCount, 3)
	eq(jobs.errors[1].key, "bad")
	eq(jobs.errors[1].message, "boom")
	eq(jobs.errors[1].kind, nil)
	eq(told[1], "bad: boom | thread")
	eq(#told, 3)
	eq(#Client.errors, 1, "the game's handler gets each text once")
	Client.errors = {}
	eq(jobs:Waiting("bad"), false)
end)

it("quietErrors, cleanError, a list of ten, and an onError that raises", function()
	local jobs = newJobs(nil, { quietErrors = true, cleanError = function(e) return (e:gsub("Anna", "<name>")) end,
		onError = function() error("in onError") end })
	for i = 1, 12 do jobs:Run(function() error("Anna " .. i, 0) end) end
	eq(jobs.errorCount, 12)
	eq(#jobs.errors, 10)
	eq(jobs.errors[10].message, "<name> 12")
end)

it("a secret error text is kept as <secret>", function()
	local secret = newproxy()
	env().issecretvalue = function(v) return v == secret end
	local jobs = newJobs(nil, { quietErrors = true })
	jobs:Run(function() error(secret) end)
	eq(jobs.errors[1].message, "<secret>")
end)

it("wrong arguments raise in the line of the caller", function()
	local jobs, fn = newJobs(), function() end
	local handle = jobs:Run(fn)
	local function bad(...)
		local ok, err = pcall(function(...) local r = jobs:Run(...) return r end, ...)
		eq(ok, false)
		eq(err:find("^%[?.*test_jobs.lua") ~= nil, true, err)
		eq(err:find("Run: ", 1, true) ~= nil, true, err)
	end
	bad()
	bad("x")
	bad(fn, 0 / 0)
	bad(fn, handle)
	bad(fn, nil, true)
	bad(fn, nil, { priority = "1" })
	bad(fn, nil, { priority = 0 / 0 })
	eq(pcall(function() newJobs(nil, { hold = true }) end), false)
	-- two addons without a name would share one part of the frames
	for i = 1, 4 do
		local name = ({ "", 5, {} })[i]
		local ok, err = pcall(function() local made = LibStub("AzerothLib-Jobs-1.0"):New(name) return made end)
		eq(ok, false, i)
		eq(err:find("^%[?.*test_jobs.lua") ~= nil and err:find("New: the name", 1, true) ~= nil, true, err)
	end
	for _, opts in ipairs({ 5, "x", true }) do
		local ok, err = pcall(function() local made = LibStub("AzerothLib-Jobs-1.0"):New("Test", opts) return made end)
		eq(ok, false)
		eq(err:find("^%[?.*test_jobs.lua") ~= nil and err:find("New: the options", 1, true) ~= nil, true, err)
	end
	local quiet = newJobs(nil, { quietErrors = true })
	for _, seconds in ipairs({ "1", 0 / 0, math.huge, {} }) do quiet:Run(function(yield) yield(seconds) end) end
	eq(quiet.errorCount, 4)
	eq(quiet.errors[1].message:find("test_jobs.lua", 1, true) ~= nil, true, quiet.errors[1].message)
	eq(driver().shown, false)
end)

---------------------------------------------------------------------------------------------------------------------
-- What Lua 5.1 does not allow
---------------------------------------------------------------------------------------------------------------------
it("yield inside a pcall, a metamethod or an iterator in C is told, even when a pcall hides it", function()
	local cases = {
		pcall = function(yield) for _ = 1, 9 do pcall(function() work(3) yield() end) end end,
		metamethod = function(yield) local t = setmetatable({}, { __index = function() work(9) yield() end }) return t.x end,
		gsub = function(yield) return (("abc"):gsub(".", function() work(3) yield() end)) end,
		sort = function(yield) table.sort({ 3, 2, 1 }, function(a, b) work(3) yield() return a < b end) end,
	}
	for name, fn in pairs(cases) do
		local jobs, log = newJobs(name, { quietErrors = true }), {}
		frame()
		jobs:Run(fn, name)
		jobs:Run(say(log, "next"))
		drain()
		eq(jobs.errorCount, 1, name)
		eq(jobs.errors[1].kind, "yield", name)
		eq(said(log), "next")
	end
end)

it("after a yield that failed inside a pcall the job can give way again", function()
	local jobs, n = newJobs(nil, { quietErrors = true }), 0
	jobs:Run(function(yield)
		pcall(function() work(9) yield() end)
		for _ = 1, 20 do n = n + 1 work(3) yield() end
	end)
	local _, longest = drain()
	eq(n, 20)
	eq(longest <= LIMIT + 3, true)
	eq(jobs.errorCount, 1)
end)

it("yield of another job, or kept after the end, is told once and does nothing", function()
	local jobs = newJobs(nil, { quietErrors = true })
	local kept
	jobs:Run(function(yield) kept = yield end, "one")
	kept(0) kept(0)
	eq(jobs.errorCount, 1)
	eq(jobs.errors[1].kind, "yield")
	eq(jobs.errors[1].key, "one")
	frame()
	local log = {}
	jobs:Run(function(yield)
		local inner = coroutine.wrap(function() work(9) yield() log[1] = "inner" end)
		inner()
		yield()
		log[2] = "outer"
	end, "two")
	drain()
	eq(said(log), "inner outer")
	eq(jobs.errorCount, 2)
	eq(jobs.errors[2].key, "two")
end)

it("coroutine.yield by itself gives way too", function()
	local jobs, n = newJobs(), 0
	jobs:Run(function() for _ = 1, 20 do n = n + 1 work(1) coroutine.yield() end end)
	local _, longest = drain()
	eq(n, 20)
	eq(longest <= LIMIT + 1, true)
end)

---------------------------------------------------------------------------------------------------------------------
-- Combat and hold
---------------------------------------------------------------------------------------------------------------------
it("a fight that starts in the middle holds the job, and its end lets it go on", function()
	local jobs, n = newJobs(), 0
	jobs:Run(units(10, 3, function() n = n + 1 end))
	frame()
	local before = n
	Client.lockdown = true
	for _ = 1, 50 do eq(frame(), 0) end
	eq(n, before)
	jobs:Run(function() n = 99 end)
	eq(n, before, "nor does a new one begin")
	Client.lockdown = false
	frame()
	eq(n > before, true, "at the first frame after it")
	drain()
	eq(n, 99)
end)

it("a job marked combat works in a fight too, with a smaller limit", function()
	local jobs, n = newJobs(), 0
	Client.lockdown = true
	jobs:Run(function() n = 99 end)
	local held = frame(function() jobs:Run(units(20, 0.25, function() n = n + 1 end), nil, { combat = true }) end)
	eq(n < 8, true, "not in one frame")
	for _ = 1, 10 do held = math.max(held, frame()) end
	eq(n, 20)
	eq(held <= COMBAT + 0.25, true, held)
	Client.lockdown = false
	frame()
	eq(n, 99)
end)

it("an answer about combat that is missing, secret or an error counts as no fight", function()
	local secret = newproxy()
	env().issecretvalue = function(v) return v == secret end
	for _, ask in ipairs({ false, function() return secret end, function() error("no") end }) do
		env().InCombatLockdown = ask or nil
		local n = 0
		frame()
		newJobs():Run(function() n = 1 end)
		eq(n, 1)
	end
end)

it("hold keeps the jobs it names, with their options, and is asked twice a second", function()
	local on, asked, log = true, 0, {}
	local jobs = newJobs(nil, { hold = function(key, options)
		asked = asked + 1
		return on and not (options and options.raid) and key ~= "free"
	end })
	jobs:Run(say(log, "held"))
	jobs:Run(say(log, "raid"), nil, { raid = true })
	jobs:Run(say(log, "free"), "free")
	eq(said(log), "raid free")
	asked = 0
	for _ = 1, 64 do frame() end
	eq(asked >= 1 and asked <= 3, true, asked)
	on = false
	for _ = 1, 33 do frame() end
	eq(said(log), "raid free held")
end)

it("a hold that raises, or asks for a job itself, loses nothing", function()
	local jobs, log
	jobs, log = newJobs(nil, { quietErrors = true, hold = function(key)
		if key == "a" then jobs:Run(say(log, "from hold"), "b") end
		error("no", 0)
	end }), {}
	jobs:Run(say(log, "a"), "a")
	drain()
	eq(said(log), "a from hold")
	eq(jobs.errors[1].message, "no")
end)

---------------------------------------------------------------------------------------------------------------------
-- A clock that is missing or broken
---------------------------------------------------------------------------------------------------------------------
it("without a clock, or with one that is broken, one unit for each frame", function()
	local broken = { missing = false, raises = function() error("no") end, text = function() return "5" end,
		nan = function() return 0 / 0 end, stands = function() return 5000 end }
	for name, fn in pairs(broken) do
		local jobs, log, n = newJobs(), {}, 0
		local one, two = newJobs("One"), newJobs("Two")
		env().debugprofilestop = fn or nil
		frame() frame()
		jobs:Run(function() end)      -- the first reading of a clock that stands
		frame()
		one:Run(function(yield) for _ = 1, 5 do n = n + 1 log[#log + 1] = 1 yield() end end)
		two:Run(function(yield) for _ = 1, 5 do n = n + 1 log[#log + 1] = 2 yield() end end)
		while driver().shown do
			local before = n
			frame()
			eq(n - before <= 1, true, name)
		end
		eq(n, 10, name)
		eq(log[3] ~= log[4] or log[4] ~= log[5], true, name .. ": they take turns")
		clock()
		Client.ms = Client.ms + 1
		env().debugprofilestop = function() return Client.ms end
		LibStub("AzerothLib-Jobs-1.0").busy = {}
		frame()
	end
end)

it("another addon that starts the clock again does not give more time", function()
	local jobs, n = newJobs(), 0
	jobs:Run(function(yield)
		for i = 1, 100 do
			n = n + 1
			work(1)
			if i % 3 == 0 then Client.ms = 0 end
			yield()
		end
	end)
	local most = 0
	while driver().shown do
		local before = n
		frame()
		most = math.max(most, n - before)
	end
	eq(n, 100)
	eq(most <= LIMIT + 1, true, most)
end)

it("without GetTime, or with one that stands, everything still ends, and no frame is longer", function()
	for _, fn in ipairs({ false, function() return 7 end, function() error("no") end }) do
		local jobs, n = newJobs(), 0
		env().GetTime = fn or nil
		for _ = 1, 3 do jobs:Run(function(yield) for _ = 1, 10 do n = n + 1 work(1) yield() end yield(0.5) end) end
		local _, longest = drain()
		eq(n, 30)
		eq(longest <= LIMIT + 1, true, longest)
	end
end)

it("without frames Run returns nil and keeps nothing", function()
	local create = env().CreateFrame
	env().CreateFrame = nil
	local jobs, n = newJobs(), 0
	eq(jobs:Run(function() n = 1 end), nil)
	eq(n, 0)
	eq(jobs:Count(), 0)
	env().CreateFrame = create
end)

---------------------------------------------------------------------------------------------------------------------
-- The rest
---------------------------------------------------------------------------------------------------------------------
it("onMeasure gets the time of each slice", function()
	local all, slices = 0, 0
	local jobs = newJobs(nil, { onMeasure = function(ms, key) eq(key, "k") all, slices = all + ms, slices + 1 end })
	jobs:Run(units(10, 1), "k")
	drain()
	near(all, 10)
	eq(slices, 3)
end)

it("DebugLines says what waits and the last errors", function()
	local jobs = newJobs(nil, { quietErrors = true })
	jobs:Run(function() error("boom", 0) end, "bad")
	jobs:Run(units(9, 3), "roster")
	jobs:Run(function() end, nil, { priority = -1 })
	eq(table.concat(jobs:DebugLines(), "\n"), table.concat({ "Jobs: 2 waiting, 1 error(s)", "roster: begun, 1 slice(s)",
		"-: not begun, priority -1", "  error in bad: boom" }, "\n"))
end)

it("bus:EmitPaced takes the yield of a job", function()
	load("AzerothLib-Bus-1.0/AzerothLib-Bus-1.0.lua")
	local jobs, bus, n = newJobs(), LibStub("AzerothLib-Bus-1.0"):New("Test"), 0
	for _ = 1, 20 do bus:On("CHANGED", function() work(1) n = n + 1 end) end
	jobs:Run(function(yield) bus:EmitPaced(yield, "CHANGED") end)
	local _, longest = drain()
	eq(n, 20)
	eq(longest <= LIMIT + 1, true)
end)

it("a newer version goes on with the jobs of the older one", function()
	local jobs, log = newJobs(), {}
	local first = jobs:Run(units(5, 3, function(i) log[#log + 1] = i end), "k")
	jobs:Run(function(yield) yield(0.1) log[#log + 1] = "waited" end)
	jobs:Run(say(log, "old"), "k")
	local cancelled = jobs:Run(say(log, "never"), "gone")
	local run, update = jobs.Run, LibStub("AzerothLib-Jobs-1.0")._Update
	load(FILE, 99)
	eq(jobs.Run ~= run and LibStub("AzerothLib-Jobs-1.0")._Update ~= update, true, "the new code serves what exists")
	eq(#Client.frames, 2, "one frame of the library, one of ChatThrottleLib")
	eq(cancelled:Cancel(), true)
	eq(jobs:Run(say(log, "new"), "k") ~= first, true)
	eq(jobs:Count(), 3)
	local _, longest = drain()
	eq(longest <= LIMIT + 3, true)
	eq(log[1] == 1 and log[5] == 5, true, said(log))
	eq(said(log):find("never", 1, true) or said(log):find("old", 1, true), nil)
	eq(said(log):find("new", 1, true) ~= nil and said(log):find("waited", 1, true) ~= nil, true)
	eq(#jobs.errors, 0)
end)

it("a newer version may load inside a job, and in a hold", function()
	local jobs, n, loaded = nil, 0, false
	jobs = newJobs(nil, { hold = function(key) if key == "h" and not loaded then loaded = true load(FILE, 100) end end })
	jobs:Run(function(yield)
		for i = 1, 10 do n = n + 1 work(1) if i == 2 then load(FILE, 99) end yield() end
	end)
	jobs:Run(function() n = n + 100 end, "h")
	local _, longest = drain()
	eq(n, 110)
	eq(longest <= LIMIT + 1, true)
	jobs:Run(function() n = 0 end)
	eq(n, 0)
end)

---------------------------------------------------------------------------------------------------------------------
-- What an independent reading of the module found (docs/adr/0011, "The second look")
---------------------------------------------------------------------------------------------------------------------
it("a clock started again just before a slice and in every unit does not freeze a frame", function()
	for _, before in ipairs({ 0, 0.1 }) do
		local jobs, n = newJobs(), 0
		Client.ms = before
		jobs:Run(function(yield)
			for _ = 1, 2000 do
				Client.ms = 0           -- debugprofilestart()
				work(1)
				n = n + 1
				yield()
			end
		end)
		local most = n
		for _ = 1, 20 do
			local had = n
			frame(function() Client.ms = before end)
			most = math.max(most, n - had)
		end
		eq(most <= 60, true, most .. " units in one frame")
		eq(n > 20, true, "and it goes on")
		jobs.list[1]:Cancel()
	end
end)

it("a clock that moves only between two frames does not freeze one", function()
	local jobs, n, most = newJobs(), 0, 0
	env().debugprofilestop = function() return Client.time * 1000 end
	frame()
	jobs:Run(function(yield) for _ = 1, 5000 do n = n + 1 yield() end end)
	most = n
	while jobs:Count() > 0 do
		local had = n
		frame()
		most = math.max(most, n - had)
	end
	eq(n, 5000)
	eq(most <= 60, true, most .. " units in one frame")
end)

it("a coarse clock still gives a frame its work", function()
	local jobs = newJobs()
	env().debugprofilestop = function() return math.floor(Client.ms) end
	jobs:Run(units(400, 0.1))
	local n, longest = drain()
	eq(longest <= LIMIT + 1.2, true, longest)
	eq(n <= 14, true, n .. " frames for 40 ms")
end)

it("New called again and again with one name gives no more than one addon's part", function()
	local other, mine, theirs = newJobs("V"), 0, 0
	other:Run(function(yield) while true do work(1) mine = mine + 1 yield() end end)
	for _ = 1, 500 do
		newJobs("X"):Run(function() work(5) theirs = theirs + 5 end)
		frame()
	end
	eq(mine > 800, true, mine .. " ms against " .. theirs)
	eq(theirs > 800, true, theirs .. " ms against " .. mine)
end)

it("two objects with one name take turns", function()
	local a, b, n = newJobs("X"), newJobs("X"), { 0, 0 }
	for i, jobs in ipairs({ a, b }) do jobs:Run(function(yield) while true do work(1) n[i] = n[i] + 1 yield() end end) end
	for _ = 1, 100 do frame() end
	eq(math.abs(n[1] - n[2]) <= 8, true, n[1] .. " and " .. n[2])
end)

it("a hold that cancels the job just chosen: it does not run, and its key is free", function()
	local target, ran = nil, 0
	local a = newJobs("A")
	local b = newJobs("B", { hold = function() if target then target:Cancel() end return target ~= nil end })
	Client.lockdown = true
	frame()
	local mine = a:Run(function(yield) ran = ran + 1 yield(0) end, "k")
	b:Run(function() end, "b")
	a:Run(function() work(1.5) end, nil, { combat = true })
	b:Run(function() work(0.1) end, nil, { combat = true })      -- a is looked at first, and b has the better right
	target = mine
	Client.lockdown = false
	for _ = 1, 5 do frame() end
	eq(ran, 0)
	eq(a:Waiting("k"), false)
	target = nil
	a:Run(function() ran = ran + 1 end, "k")
	for _ = 1, 5 do frame() end
	eq(ran, 1)
end)

it("a hold that takes its time is counted, asked for a few jobs in each frame, and starves nobody", function()
	local asked, other = 0, 0
	local jobs = newJobs("Slow", { hold = function() asked = asked + 1 work(0.5) return true end })
	local held = frame(function() for i = 1, 300 do jobs:Run(function() end, i) end end)
	eq(held <= LIMIT + 1, true, held .. " ms in one frame")
	newJobs("Other"):Run(function(yield) while true do work(1) other = other + 1 yield() end end)
	for i = 1, 200 do
		held = frame()
		eq(held <= LIMIT + 1.5, true, "frame " .. i .. ": " .. held)
	end
	eq(other >= 80, true, other .. -- asking alone would take more than all the time there is
		 " units of the other addon")
	eq(asked > 300, true, asked)
end)

it("asking for many jobs in a fight looks only at each of them", function()
	local jobs = newJobs("Many")
	Client.lockdown = true
	frame()
	local count = 0
	debug.sethook(function() count = count + 1 end, "", 1)
	for _ = 1, 100 do jobs:Run(function() end) end
	local first = count
	for _ = 1, 1800 do jobs:Run(function() end) end
	count = 0
	for _ = 1, 100 do jobs:Run(function() end) end
	debug.sethook()
	eq(count < first * 1.5, true, first .. " instructions for the first hundred, " .. count .. " for the last")
end)

it("a hold that asks for a job without a key each time it is asked ends", function()
	local jobs, asked
	asked = 0
	jobs = newJobs("Echo", { hold = function()
		asked = asked + 1
		assert(asked < 1000, "it never ends")
		jobs:Run(function() end)
		return true
	end })
	jobs:Run(function() end)
	frame()
	eq(asked < 10, true, asked)
end)

it("yield(0) and yield(seconds) never come back in the same frame, also when the frame before was long", function()
	for _, seconds in ipairs({ 0, 5 }) do
		local jobs, times = newJobs(), {}
		Client.time = Client.time + 30
		Client.ms = Client.ms + 1
		jobs:Run(function(yield)
			times[1] = Client.time
			yield(seconds)
			times[2] = Client.time
		end)
		driver().scripts.OnUpdate(driver(), 30)      -- the OnUpdate of the same frame
		eq(times[2], nil, "the same frame")
		for _ = 1, 400 do frame() end
		eq(times[2] - times[1] >= math.max(seconds, 1 / 64), true, times[2] - times[1])
		eq(times[2] - times[1] <= seconds + 0.1, true, times[2] - times[1])
	end
end)

it("a job that waits some seconds comes back also when every frame begins with another job", function()
	local jobs, back = newJobs(), nil
	jobs:Run(function(yield) yield(1) back = Client.time end)
	local from = Client.time
	for _ = 1, 100 do frame(function() jobs:Run(function() end) end) end
	eq(back ~= nil, true, "it never comes back")
	eq(back - from >= 1 and back - from < 1.1, true, back - from)
end)

it("an addon that did something heavy before a pause owes nothing after it", function()
	local x, y, waited = newJobs("X"), newJobs("Y"), 0
	x:Run(function() work(2000) end)
	for _ = 1, 100 do frame() end
	y:Run(function(yield) while true do work(1) yield() end end)
	local small = x:Run(function() end)
	while small:Waiting() do waited = waited + 1 frame() end
	eq(waited <= 3, true, waited .. " frames")
end)

it("an error that cannot be made a text stops nothing, and its addon pays for it", function()
	local jobs, other = newJobs("X", { quietErrors = true }), 0
	local odd = { function() error("no") end, function() return nil end }
	newJobs("V"):Run(function(yield) while true do work(1) other = other + 1 yield() end end)
	for i = 1, 100 do
		frame(function() jobs:Run(function() work(5) error(setmetatable({}, { __tostring = odd[i % 2 + 1] }), 0) end) end)
	end
	eq(jobs.errorCount > 20, true, jobs.errorCount)
	eq(other > 100, true, other)
	eq(type(jobs.errors[1].message), "string")
end)

it("a yield kept after the end is told also in the frame of its job, and an error of the job keeps its own kind", function()
	local jobs, kept = newJobs("X", { quietErrors = true }), nil
	jobs:Run(function(yield) kept = yield end)
	kept()
	eq(jobs.errorCount, 1)
	eq(jobs.errors[1].kind, "yield")
	jobs:Run(function(yield)
		pcall(function() yield(0) end)
		error("my own mistake", 0)
	end, "mine")
	eq(jobs.errorCount, 3)
	eq(jobs.errors[2].kind, "yield")
	eq(jobs.errors[3].message, "my own mistake")
	eq(jobs.errors[3].kind, nil)
end)

it("the time of onError and onMeasure counts, for the frame and for the addon", function()
	for i, opts in ipairs({ { quietErrors = true, onError = function() work(0.5) end }, { onMeasure = function() work(0.5) end } }) do
		local jobs, other = newJobs("A" .. i, opts), 0
		fill()
		for _ = 1, 400 do jobs:Run(function() work(0.01) if i == 1 then error("boom", 0) end end) end
		newJobs("V" .. i):Run(function(yield) for _ = 1, 100 do work(1) other = other + 1 yield() end end)
		for _ = 1, 30 do
			local held = frame()
			eq(held <= LIMIT + 1.1, true, held)
		end
		eq(other > 40, true, other .. " ms for the other addon")
		drain()
	end
end)

it("short jobs, and a hold, that start the clock again do not go past the limit unseen", function()
	local jobs, n = newJobs(), 0
	Client.ms = 0.5
	local function restart() Client.ms = 0 work(1) n = n + 1 end
	for _ = 1, 1000 do jobs:Run(restart) end
	eq(n <= 60, true, n .. " jobs in the event")
	local had = n
	frame(function() Client.ms = 0.5 end)
	eq(n - had <= 60, true, n - had .. " jobs in the frame")
	for i = #jobs.list, 1, -1 do jobs.list[i]:Cancel() end
	n = 0
	local held = newJobs("Held", { hold = function() restart() return true end })
	frame()
	for _ = 1, 300 do held:Run(function() end) end
	eq(n <= 60, true, n .. " times in the event")
	had = n
	Client.ms = 7
	frame()
	eq(n - had <= 60, true, n - had .. " times in the frame")
end)

it("a slow hold over many jobs starves neither the other addons nor the jobs behind", function()
	local free, other = nil, 0
	local jobs = newJobs("A", { hold = function(key) work(0.1) return key ~= "free" end })
	Client.lockdown = true
	frame()
	for i = 1, 1500 do jobs:Run(function() end, i) end
	free = jobs:Run(function() end, "free")
	newJobs("V"):Run(function(yield) while true do work(0.5) other = other + 0.5 yield() end end)
	Client.lockdown = false
	local n = 0
	while free:Waiting() do
		n = n + 1
		assert(n < 400, "the job behind the held ones never runs")
		frame()
	end
	for _ = 1, 400 - n do frame() end
	eq(other > 700, true, other .. " ms of 1600")
end)

it("something heavy is forgotten after an idle frame, also while a job is held", function()
	newJobs("Z", { hold = function() return true end }):Run(function() end)
	local x, waited = newJobs("X"), 0
	x:Run(function() work(2000) end)
	for _ = 1, 100 do frame() end
	newJobs("Y"):Run(function(yield) while true do work(1) yield() end end)
	local small = x:Run(function() end)
	while small:Waiting() do waited = waited + 1 frame() end
	eq(waited <= 3, true, waited .. " frames")
end)

it("a yield kept after the end is told also inside the job of another addon", function()
	local jobs, kept = newJobs("X", { quietErrors = true }), nil
	jobs:Run(function(yield) kept = yield end)
	newJobs("Y"):Run(function() kept() end)
	eq(jobs.errorCount, 1)
end)

it("a job behind the held ones does not keep back one that is no longer held", function()
	local open, back, n = { free = true }, false, 0
	local jobs = newJobs("A", { hold = function(key) work(0.1) return not open[key] end })
	Client.lockdown = true
	frame()
	for i = 1, 100 do jobs:Run(function() back = back or i == 1 end, i) end
	jobs:Run(function(yield) while true do work(1) n = n + 1 yield() end end, "free")
	Client.lockdown = false
	for _ = 1, 50 do frame() end
	eq(n > 0, true, "the free one works")
	open[1] = true
	for _ = 1, 100 do frame() end
	eq(back, true)
end)

it("the time spent to choose counts, also when nothing can work", function()
	local jobs, looks = newJobs(), 0
	env().debugprofilestop = function() looks = looks + 1 work(0.05) return Client.ms end
	Client.lockdown = true
	frame()
	looks = 0
	for _ = 1, 1000 do jobs:Run(function() end) end
	eq(looks <= 50, true, looks .. " looks at a clock that takes 0.05 ms")
end)
