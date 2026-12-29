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

---------------------------------------------------------------------------------------------------------------------
-- maxMs: a limit of one addon (docs/adr/0015)
---------------------------------------------------------------------------------------------------------------------
local function lib() return LibStub("AzerothLib-Jobs-1.0") end

-- A job without end of units of `ms`. Returns a function that says how many ms it did since it was last asked.
local function worker(jobs, ms, options)
	local did = 0
	jobs:Run(function(yield) while true do work(ms) did = did + ms yield() end end, nil, options)
	return function()
		local since = did
		did = 0
		return since
	end
end

it("maxMs: an addon with 2 ms never holds a frame longer than that and one unit, and wastes none of it", function()
	for _, unit in ipairs({ 0.0625, 0.25, 0.75, 3 }) do
		local jobs = newJobs("Slow " .. unit, { maxMs = 2 })
		local first = frame(function() jobs:Run(units(200 / unit, unit)) end)
		local n, longest = drain()
		eq(math.max(first, longest) <= 2 + unit, true, "a frame of " .. math.max(first, longest))
		eq(n <= 200 / 2 + 2, true, n .. " frames")
	end
end)

it("maxMs: it can be changed while the work goes on, and taken away", function()
	local jobs = newJobs("Slow", { maxMs = 2 })
	local did = worker(jobs, 0.25)
	did()
	for _, step in ipairs({ { 2, 2 }, { 1, 1 }, { 3.5, 3.5 }, { 0.5, 0.5 }, { nil, LIMIT }, { 1, 1 }, { math.huge, LIMIT } }) do
		if step[1] ~= 2 then jobs:SetMaxMs(step[1]) end
		for _ = 1, 3 do
			frame()
			near(did(), step[2], tostring(step[1]))
		end
	end
end)

it("maxMs: one changed inside a job counts from the next slice", function()
	local jobs, did = newJobs("Slow"), {}
	jobs:Run(function(yield)
		for i = 1, 40 do
			if i == 2 then jobs:SetMaxMs(1) end
			work(0.5)
			did[#did + 1] = Client.time
			yield()
		end
	end)
	local first = Client.time
	local n = 0
	for _, at in ipairs(did) do if at == first then n = n + 1 end end
	eq(n, LIMIT / 0.5, "the slice that ran keeps its time")
	local before = #did
	frame()
	eq(#did - before, 2)
end)

it("maxMs: it belongs to the name of the addon, and the last one set counts for all its objects", function()
	local a = newJobs("X", { maxMs = 2 })
	local b, other = newJobs("X"), newJobs("Y")
	local didA, didB = worker(a, 0.25), worker(b, 0.25)
	local function both(wanted, note)
		didA() didB()
		for _ = 1, 10 do
			frame()
			near(didA() + didB(), wanted, note)
		end
	end
	both(2, "an object made without it has that of its name")
	newJobs("X", { maxMs = 1 })
	both(1, "made later")
	b:SetMaxMs(3)
	both(3, "by another object")
	a:SetMaxMs(nil)
	both(LIMIT, "taken away")
	a:SetMaxMs(1)
	local did = worker(other, 0.25)
	did() didA() didB()
	for _ = 1, 20 do frame() end
	local mine, theirs = didA() + didB(), did()
	eq(mine >= 18 and mine <= 20, true, mine .. ": the other addon has none")
	near(mine + theirs, 20 * LIMIT)
end)

it("maxMs: in a fight the smaller of the two counts, and above the common limit it changes nothing", function()
	for _, case in ipairs({ { 2, 2, 1 }, { 0.5, 0.5, 0.5 }, { 16, LIMIT, 1 } }) do
		local jobs = newJobs("Slow " .. case[1], { maxMs = case[1] })
		local handle
		local did = 0
		handle = jobs:Run(function(yield) while true do work(0.25) did = did + 0.25 yield() end end, nil, { combat = true })
		for _, lockdown in ipairs({ false, true, false }) do
			Client.lockdown = lockdown
			for _ = 1, 3 do
				did = 0
				frame()
				near(did, lockdown and case[3] or case[2], case[1] .. (lockdown and " in a fight" or ""))
			end
		end
		handle:Cancel()
	end
end)

it("maxMs: wrong values raise in the line of the caller and change nothing", function()
	local jobs = newJobs("Slow", { maxMs = 2 })
	for _, ms in ipairs({ 0, -1, 0 / 0, "2", false, {} }) do
		for what, call in pairs({ ["New: maxMs"] = function() local made = lib():New("Slow", { maxMs = ms }) return made end,
			["SetMaxMs: the ms"] = function() jobs:SetMaxMs(ms) end }) do
			local ok, err = pcall(call)
			eq(ok, false, what .. " " .. tostring(ms))
			eq(err:find("^%[?.*test_jobs.lua") ~= nil and err:find(what, 1, true) ~= nil, true, err)
		end
	end
	local did = worker(jobs, 0.25)
	did()
	frame()
	near(did(), 2)
end)

it("maxMs: Run works at once only in what is left of it, and another addon still works at once in that frame", function()
	local jobs, other, log = newJobs("Slow", { maxMs = 2 }), newJobs("Other"), {}
	local held = frame(function()
		for i = 1, 5 do jobs:Run(function() work(1) log[#log + 1] = i end) end
		eq(said(log), "1 2", "two of one ms, and the others wait")
		other:Run(function() work(1) log[#log + 1] = "other" end)
		eq(said(log), "1 2 other")
	end)
	eq(held, 3, "the OnUpdate of the same frame adds nothing")
	frame()
	eq(said(log), "1 2 other 3 4")
	frame()
	eq(said(log), "1 2 other 3 4 5")
	eq(driver().shown, false)
end)

it("maxMs: what an addon may not use of a frame is for the others, in the same frame", function()
	local slow, other = newJobs("Slow", { maxMs = 1 }), newJobs("Other")
	fill()
	local a, b = worker(slow, 0.25, { priority = 9 }), worker(other, 0.25)
	for _ = 1, 100 do near(frame(), LIMIT, "no frame is wasted") end
	a, b = a(), b()
	near(a + b, 100 * LIMIT)
	eq(a >= 95, true, "its part, in nearly each frame: " .. a)
	eq(b >= 295, true, b)
end)

it("maxMs: nobody waits for ever, however small it is and whatever the others do", function()
	local tiny, hog, heavy = newJobs("Tiny", { maxMs = 0.001 }), newJobs("Hog"), newJobs("Heavy", { maxMs = 0.5 })
	fill()
	local a, b, c = worker(tiny, 0.25), worker(hog, 0.25, { priority = 100 }), worker(heavy, 6)
	for _ = 1, 400 do frame() end
	a, b, c = a(), b(), c()
	eq(a >= 40, true, "Tiny " .. a)
	eq(b >= 400, true, "Hog " .. b)
	eq(c >= 400, true, "Heavy " .. c)
end)

it("maxMs: the time of hold is taken from it, the others work in the same frame, and no job is lost", function()
	local ran, asked = 0, 0
	local jobs = newJobs("Slow", { maxMs = 1, hold = function(key) asked = asked + 1 work(0.25) return key ~= "free" end })
	fill()
	for i = 1, 60 do jobs:Run(function() end, i) end
	jobs:Run(function() ran = ran + 1 end, "free")
	local did = worker(newJobs("Other"), 0.25)
	for i = 1, 40 do
		local before = asked
		local held = frame()
		eq(held <= LIMIT + 0.25, true, held)
		eq((asked - before) * 0.25 <= 1, true, "frame " .. i .. ": hold was asked " .. asked - before .. " times")
	end
	eq(ran, 1, "the job behind sixty that are held")
	eq(did() >= 115, true)
end)

it("maxMs: the time of onMeasure is taken from it", function()
	local measured = newJobs("Measured", { maxMs = 1, onMeasure = function() work(1) end })
	fill()
	for _ = 1, 4 do measured:Run(function() work(0.25) end) end
	for i = 3, 0, -1 do
		frame()
		eq(measured:Count(), i, "one in each frame")
	end
end)

it("maxMs: without a clock, or without GetTime, the work ends all the same", function()
	for _, gone in ipairs({ "debugprofilestop", "GetTime" }) do
		local jobs, n = newJobs("Slow " .. gone, { maxMs = 1 }), 0
		frame()
		env()[gone] = nil
		frame()
		local longest = 0
		for _ = 1, 3 do jobs:Run(function(yield) for _ = 1, 10 do n = n + 1 work(0.5) yield() end end) end
		for _ = 1, 100 do longest = math.max(longest, frame()) end
		eq(driver().shown, false, gone)
		eq(n, 30, gone)
		eq(longest <= 1.5, true, gone .. ": " .. longest)
		env().GetTime = env().GetTime or function() return Client.time end
	end
end)

it("maxMs: setting it again gives no more time in the same frame, and hold is not asked when none is left", function()
	local asked, log = 0, {}
	local jobs = newJobs("Slow", { maxMs = 2, hold = function() asked = asked + 1 return false end })
	frame(function()
		jobs:Run(function() work(2) end)
		jobs:SetMaxMs(1.5)
		jobs:SetMaxMs(2)
		asked = 0
		for i = 1, 50 do jobs:Run(say(log, i)) end
		eq(asked, 0)
	end)
	eq(#log, 0)
	drain()
	eq(#log, 50)
end)

it("maxMs: DebugLines says it", function()
	local jobs = newJobs("Slow", { maxMs = 2.5 })
	eq(jobs:DebugLines()[1], "Jobs: 0 waiting, 0 error(s), at most 2.5 ms a frame")
	jobs:SetMaxMs()
	eq(jobs:DebugLines()[1], "Jobs: 0 waiting, 0 error(s)")
end)

---------------------------------------------------------------------------------------------------------------------
-- Rest: the frames in which no job may run (docs/adr/0015)
---------------------------------------------------------------------------------------------------------------------
-- The instructions of Lua in one frame of the module
local function cost()
	Client.ms = Client.ms + 0.5
	Client.time = Client.time + 1 / 64
	if not driver().shown then return 0 end
	local n, update, frame_ = 0, driver().scripts.OnUpdate, driver()
	debug.sethook(function() n = n + 1 end, "", 1)
	update(frame_, 1 / 64)
	debug.sethook()
	return n
end

-- Of so many frames: how many cost more than `most`, and the sum of all
local function costs(frames, most)
	local over, sum = 0, 0
	for _ = 1, frames do
		local n = cost()
		sum = sum + n
		if n > most then over = over + 1 end
	end
	return over, sum
end
local REST = 170      -- instructions of a frame in which all rest, when somebody waits for a time

it("rest: a frame of a fight costs less than 100 instructions, with one job that waits or two hundred", function()
	local jobs = newJobs("Many")
	for _, already in ipairs({ true, false }) do      -- asked in the fight, or before it
		Client.lockdown = already
		frame()
		if not already then fill() end
		for i = 1, 200 do jobs:Run(function() end, i) end
		Client.lockdown = true
		cost() cost()
		local over, sum = costs(300, 100)
		eq(over, 0, sum / 300 .. " a frame")
		for i = 1, 199 do jobs:Cancel(i) end
		cost()
		eq((costs(50, 100)), 0)
		Client.lockdown = false
		frame()
		eq(jobs:Count(), 0)
	end
end)

it("rest: a job asked in a fight that must wait too is looked at alone, not the others again", function()
	local jobs = newJobs("Many")
	Client.lockdown = true
	for i = 1, 200 do jobs:Run(function() end, i) end
	cost() cost()
	for i = 201, 220 do
		Client.time = Client.time + 1 / 64
		jobs:Run(function() end, i)
		eq((costs(1, 100)), 0)
	end
end)

it("rest: the first job of an addon, asked in a fight, is looked at once and not again", function()
	local jobs = newJobs("One")
	fill()
	Client.lockdown = true
	frame() frame()
	jobs:Run(function() end)
	eq((costs(5, 120)), 0)
end)

it("rest: a job seen in a fight as short as one frame is not forgotten after it", function()
	local jobs, other, log = newJobs("A"), newJobs("Other"), {}
	local function wait(yield) yield(60) end
	fill()
	other:Run(wait)      -- the module comes to this addon first
	jobs:Run(wait)
	for _ = 1, 5 do frame() end
	Client.lockdown = true
	frame(function()
		jobs:Run(say(log, "x"))
		other:Run(function() work(9) end, nil, { combat = true })      -- no time left to look at the others
	end)
	Client.lockdown = false
	frame()
	eq(said(log), "x")
end)

it("rest: jobs that are held cost a look twice a second, also when they came one by one", function()
	local asked = 0
	local jobs = newJobs("Many", { hold = function() asked = asked + 1 work(0.001) return true end })
	for i = 1, 200 do
		jobs:Run(function() end, i)
		if i % 3 == 0 then cost() end
	end
	cost()
	asked = 0
	local over = costs(64, REST)
	eq(over >= 1 and over <= 3, true, over .. " frames with a look")
	eq(asked >= 200 and asked <= 600, true, asked)
end)

it("rest: jobs that wait for a yield(seconds) cost nothing until then", function()
	local jobs, back = newJobs("Many"), {}
	for i = 1, 100 do jobs:Run(function(yield) yield(i <= 50 and 1 or 2) back[#back + 1] = Client.time end) end
	local from = Client.time
	eq(costs(140, REST) <= 6, true)
	drain()
	eq(#back, 100)
	eq(back[1] - from >= 1 and back[1] - from <= 1 + 2 / 64, true, back[1] - from)
	eq(back[100] - from >= 2 and back[100] - from <= 2 + 2 / 64, true, back[100] - from)
end)

it("rest: one addon that works does not make the module look at the jobs of another that rests", function()
	local jobs, other = newJobs("Many"), newJobs("Other")
	Client.lockdown = true
	frame()
	for i = 1, 200 do jobs:Run(function() end, i) end
	other:Run(function(yield) while true do yield(0) end end, nil, { combat = true })
	cost()
	eq((costs(50, 1200)), 0)
end)

it("rest: the first frame after the fight works, and so does the first of a fight for a combat job", function()
	local jobs, log = newJobs("A"), {}
	Client.lockdown = true
	frame()
	jobs:Run(say(log, "after"))
	jobs:Run(function(yield) yield(3) log[#log + 1] = "waited" end, nil, { combat = true })
	for _ = 1, 100 do frame() end
	eq(said(log), "")
	Client.lockdown = false
	frame()
	eq(said(log), "after")
	Client.lockdown = true
	for _ = 1, 100 do frame() end
	eq(said(log), "after waited", "its seconds were counted in the fight")
end)

it("rest: a new job works at once, or in the next frame when there was no room", function()
	local jobs, other, log = newJobs("A"), newJobs("B"), {}
	Client.lockdown = true
	frame()
	for i = 1, 5 do jobs:Run(say(log, "never"), i) end
	for _ = 1, 10 do frame() end
	frame(function() jobs:Run(say(log, "now"), nil, { combat = true }) eq(said(log), "now") end)
	for _ = 1, 10 do frame() end
	frame(function()
		other:Run(function() work(9) end, nil, { combat = true })
		jobs:Run(say(log, "next"), nil, { combat = true })
		eq(said(log), "now")
	end)
	eq(said(log), "now")
	frame()
	eq(said(log), "now next")
	-- asked inside a job of another addon
	for _ = 1, 10 do frame() end
	frame(function() other:Run(function() jobs:Run(say(log, "inside"), nil, { combat = true }) end, nil, { combat = true }) end)
	eq(said(log), "now next inside")
end)

it("rest: a hold that lets go is seen within half a second, and the jobs go in their order, also when they came one by one", function()
	local on, log = true, {}
	local jobs = newJobs("A", { hold = function() return on end })
	for i = 1, 30 do
		jobs:Run(say(log, i), i, { priority = -i })
		frame()
	end
	for wait = 1, 20 do frame() if wait == 20 then on = false end end
	local n = 0
	while #log == 0 do n = n + 1 frame() end
	eq(n <= 33, true, n .. " frames")
	drain()
	for i = 1, 30 do eq(log[i], i, "the order") end
end)

it("rest: an addon that was not looked at when the fight ended is not taken for one that rests", function()
	local first, second, third, log = newJobs("First"), newJobs("Second"), newJobs("Third", { hold = function() return true end }), {}
	Client.lockdown = true
	frame()
	first:Run(function() work(9) end)
	second:Run(say(log, "x"))
	for _ = 1, 10 do frame() end
	Client.lockdown = false
	frame()
	eq(#log, 0, "the first took all of the frame")
	frame(function() third:Run(function() end) end)      -- it rests, in peace; the second did in the fight
	eq(said(log), "x")
end)

it("rest: a list looked at in several frames, because of a slow hold, hides no job that waits for less", function()
	local jobs, back = newJobs("A", { hold = function(key) if key == "free" then return false end work(0.25) return true end }), nil
	local from = Client.time
	frame(function() jobs:Run(function(yield) yield(0.8) back = Client.time end, "free") end)
	for i = 1, 60 do jobs:Run(function() end, i) end
	for _ = 1, 80 do frame() end
	eq(back ~= nil and back - from <= 0.8 + 3 / 64, true, back and back - from)
end)

it("rest: the seconds of a fight count without GetTime too, and one that stops loses nothing", function()
	local jobs, log = newJobs("A"), {}
	local real = env().GetTime
	frame()
	fill()
	frame()
	env().GetTime = nil
	jobs:Run(function(yield) yield(1) log[#log + 1] = "waited" end)
	frame()      -- it begins
	Client.lockdown = true
	for _ = 1, 100 do frame() end
	Client.lockdown = false
	frame()
	eq(said(log), "waited", "at the end of the fight, which was longer")
	env().GetTime = real
	for _ = 1, 3 do frame() end
	jobs:Run(function(yield) yield(1) log[#log + 1] = "again" end)
	for _ = 1, 5 do frame() end
	local stopped = Client.time
	env().GetTime = function() return stopped end
	for _ = 1, 70 do frame() end
	eq(said(log), "waited again")
end)

it("rest: the job behind one with its key begins when that one is cancelled", function()
	local jobs, log = newJobs("A"), {}
	local first = jobs:Run(function(yield) yield(60) end, "k")
	jobs:Run(say(log, "second"), "k")
	for _ = 1, 10 do frame() end
	eq(said(log), "")
	first:Cancel()
	frame()
	eq(said(log), "second")
end)

it("rest: a hold that asks for jobs and cancels them while it is asked loses none", function()
	local jobs, log, n = nil, {}, 0
	local victims = {}
	jobs = newJobs("A", { hold = function(key)
		if type(key) == "number" and key % 5 == 0 and victims[key] then
			victims[key]:Cancel()
			victims[key] = nil
			n = n + 1
			jobs:Run(say(log, "x"), "new " .. n)
		end
		return type(key) == "number"
	end })
	fill()
	for i = 1, 40 do
		local handle = jobs:Run(say(log, "never"), i)
		if i > 1 then victims[i - 1] = handle end      -- the one after it: the same number of jobs, and other places
	end
	for _ = 1, 60 do frame() end
	eq(#log, n)
	eq(n >= 5, true, n)
	eq(jobs:Count(), 40 - n)
end)

it("rest: without GetTime, with one that stands or a clock that is missing, a fight and a wait end as before", function()
	for name, break_ in pairs({ missing = function(E) E.GetTime = nil end, stands = function(E) E.GetTime = function() return 7 end end,
		raises = function(E) E.GetTime = function() error("no") end end, ["no clock"] = function(E) E.debugprofilestop = nil end,
		["never a fight"] = function(E) E.InCombatLockdown = nil end }) do
		local jobs, log = newJobs(name), {}
		local E = env()
		local time, clock_, lockdown = E.GetTime, E.debugprofilestop, E.InCombatLockdown
		frame()
		break_(E)
		Client.lockdown = true
		local function pass(n)
			for _ = 1, n do
				Client.ms, Client.time = Client.ms + 0.5, Client.time + 1 / 64
				driver().scripts.OnUpdate(driver(), 1 / 64)
			end
		end
		pass(2)
		jobs:Run(function(yield) yield(1) log[#log + 1] = "waited" end, nil, { combat = true })
		jobs:Run(say(log, "after"))
		pass(40)
		eq(said(log), name == "never a fight" and "after" or "", name)
		pass(40)
		eq(said(log), name == "never a fight" and "after waited" or "waited", name)
		Client.lockdown = false
		pass(3)
		eq(#log, 2, name)
		eq(driver().shown, false, name)
		E.GetTime, E.debugprofilestop, E.InCombatLockdown = time, clock_, lockdown
	end
end)

---------------------------------------------------------------------------------------------------------------------
-- An addon that sets no limit: the same as in v0.5.0, frame by frame
---------------------------------------------------------------------------------------------------------------------
-- A scene made of chance, always the same for one seed, played with one file of the module. Returns what ran, and in which frame.
local function chance(file, seed)
	local E, log = newClient(), {}
	local C = E.Client
	C.ms = 5000
	E.debugprofilestop = function() return C.ms end
	E.load(file)
	local Jobs = E.LibStub("AzerothLib-Jobs-1.0")
	C.ms = C.ms + 0.5
	local state = seed
	local function dice(n)
		state = (state * 16807) % 2147483647
		return state % n + 1
	end
	local at, handles, objects = 0, {}, {}
	for i = 1, 3 do objects[i] = Jobs:New(i == 3 and "Two" or i == 2 and "Two" or "One", { quietErrors = true }) end
	local id = 0
	local function ask(depth)
		id = id + 1
		local mine, n, ms, wait, kind = id, dice(8), dice(12) / 4, dice(60) / 20, dice(10)
		local key = dice(3) == 1 and "k" .. dice(4) or nil
		local handle = objects[dice(3)]:Run(function(yield)
			for i = 1, n do
				C.ms = C.ms + ms
				log[#log + 1] = at .. ":" .. mine .. "." .. i
				if kind == 1 and i == 2 then error("on purpose", 0) end
				if kind == 2 and i == 1 and depth < 3 then ask(depth + 1) end
				if kind <= 4 and i == 2 then yield(kind == 3 and 0 or wait) else yield() end
			end
		end, key, { priority = dice(4) == 1 and dice(5) - 3 or nil, combat = dice(3) == 1 })
		handles[#handles + 1] = handle
	end
	for f = 1, 400 do
		at = f
		C.time, C.ms = C.time + dice(4) / 128, C.ms + 0.5
		if dice(60) == 1 then C.lockdown = not C.lockdown end
		if dice(100) == 1 then C.time = C.time + 20 end      -- a loading screen
		local burst = dice(40) == 1 and 12 or dice(6) == 1 and 1 or 0
		if f < 300 then for _ = 1, burst do ask(1) end end
		if dice(15) == 1 and #handles > 0 then log[#log + 1] = at .. ":cancel " .. tostring(handles[dice(#handles)]:Cancel()) end
		local driver_ = Jobs.frame
		if driver_.shown then driver_.scripts.OnUpdate(driver_, 1 / 64) end
		if dice(20) == 1 then ask(1) end      -- after the OnUpdate of the frame
	end
	for i = 1, 3 do log[#log + 1] = table.concat(objects[i]:DebugLines(), "; ") end
	return log
end

it("an addon without maxMs: a hundred scenes of chance run each unit in the same frame as v0.5.0", function()
	local all = 0
	for seed = 1, 100 do
		local old, new = chance("v0.5.0/" .. FILE, seed * 7919), chance(FILE, seed * 7919)
		for i = 1, math.max(#old, #new) do eq(new[i], old[i], "seed " .. seed .. ", line " .. i) end
		all = all + #old
	end
	eq(all > 20000, true, all)
end)

---------------------------------------------------------------------------------------------------------------------
-- Groups: jobs that an addon stops and lets go on (docs/adr/0016)
---------------------------------------------------------------------------------------------------------------------
local OUT = { group = "out" }
local function frames(n) for _ = 1, n do frame() end end

it("groups: paused jobs do nothing, the others work, and they come back to their place: priority, then age", function()
	local jobs, log = newJobs(), {}
	fill()
	jobs:Run(say(log, "a"), nil, OUT)
	jobs:Run(say(log, "b"))
	jobs:Run(say(log, "c"), nil, { group = "out", priority = 2 })
	jobs:Run(say(log, "d"), nil, { priority = 1 })
	jobs:Run(say(log, "e"), nil, OUT)
	jobs:SetPaused("out", true)
	jobs:Run(say(log, "f"), nil, { group = "out", priority = 1 })      -- asked while it is paused
	jobs:Run(say(log, "g"))
	jobs:Run(say(log, "h"), nil, OUT)
	eq(jobs:Count(), 8)
	jobs:SetPaused("out", false)
	drain()
	eq(said(log), "c d f a b e g h", "as if there had been no pause")
	log = {}
	jobs:SetPaused("out", true)
	for _, name in ipairs({ "a", "b", "c", "d" }) do jobs:Run(say(log, name), nil, name < "c" and OUT or nil) end
	frames(5)
	eq(said(log), "c d")
	jobs:SetPaused("out", false)
	eq(said(log), "c d", "the call runs nothing itself")
	frame()
	eq(said(log), "c d a b")
end)

it("groups: with only paused jobs the frame of the module is hidden, and it is shown again when they go on", function()
	local jobs, log = newJobs(), {}
	fill()
	jobs:Run(say(log, "a"), nil, OUT)
	jobs:Run(say(log, "b"), nil, { group = "other" })
	jobs:SetPaused("out", true)
	eq(driver().shown, true)
	jobs:SetPaused("other", true)
	eq(driver().shown, false)
	eq(#lib().busy, 0)
	jobs:Run(say(log, "c"), nil, OUT)
	eq(driver().shown, false, "one more that is paused does not show it")
	jobs:SetPaused("nobody", true)
	jobs:SetPaused("nobody", false)
	eq(driver().shown, false, "a group without jobs neither")
	jobs:SetPaused("out", false)
	eq(driver().shown, true)
	drain()
	eq(said(log), "a c")
	jobs:SetPaused("other", false)
	drain()
	eq(said(log), "a c b")
	eq(#lib().busy, 0)
end)

it("groups: Run into a paused group does not work at once and asks no hold; without a pause a group changes nothing", function()
	local asked, log = 0, {}
	local jobs = newJobs("A", { hold = function() asked = asked + 1 return false end })
	jobs:SetPaused("out", true)      -- before any job of it exists
	local handle = jobs:Run(say(log, "a"), nil, OUT)
	eq(handle:Waiting(), true)
	frames(5)
	eq(#log + asked, 0)
	jobs:Run(say(log, "b"), nil, { group = "other" })
	eq(said(log), "b", "at once")
	jobs:SetPaused("out", false)
	jobs:Run(say(log, "c"), nil, OUT)
	eq(said(log), "b", "the older goes first")
	frame()
	eq(said(log), "b a c")
	jobs:Run(say(log, "d"), nil, OUT)
	eq(said(log), "b a c d")
end)

it("groups: a group is of one object, and any value but NaN names it", function()
	local a, b, log = newJobs("X"), newJobs("X"), {}
	local t = {}
	for _, group in ipairs({ "g", 5, true, false, t }) do
		a:SetPaused(group, true)
		a:Run(say(log, "a"), nil, { group = group })
		eq(#log, 0, tostring(group))
		b:Run(say(log, "b"), nil, { group = group })
		eq(said(log), "b", tostring(group))
		a:SetPaused(group, false)
		frame()
		eq(said(log), "b a", tostring(group))
		log = {}
	end
	for what, call in pairs({ ["SetPaused: the group"] = function() a:SetPaused(nil, true) end, ["not NaN"] = function() a:SetPaused(0 / 0, true) end,
		["nor NaN a group"] = function() local made = a:Run(say(log, "never"), nil, { group = 0 / 0 }) return made end }) do
		local ok, err = pcall(call)
		eq(ok, false, what)
		eq(err:find("^%[?.*test_jobs.lua") ~= nil and err:find(what, 1, true) ~= nil, true, err)
	end
	eq(a:Count() + #log, 0)
	a:Run(say(log, "plain"))
	eq(said(log), "plain", "and what raised changed nothing")
end)

it("groups: called twice with one value it changes nothing, and `paused` counts as true or false", function()
	local jobs, log = newJobs(), {}
	fill()
	jobs:Run(say(log, "a"), nil, OUT)
	jobs:SetPaused("out", 1)
	jobs:SetPaused("out", true)
	eq(jobs:Count(), 1)
	frames(3)
	eq(#log, 0)
	jobs:SetPaused("out")
	jobs:SetPaused("out", false)
	eq(jobs:Count(), 1)
	drain()
	eq(said(log), "a")
end)

it("groups: a job that pauses its own group gives way at its next yield, and goes on from there", function()
	local jobs, log = newJobs(), {}
	fill()
	jobs:Run(function(yield)
		log[#log + 1] = 1
		jobs:SetPaused("out", true)
		log[#log + 1] = 2
		yield()
		log[#log + 1] = 3
		-- off and on again, and off and on without a yield: nothing is lost
		jobs:SetPaused("out", true)
		jobs:SetPaused("out", false)
		yield()
		log[#log + 1] = 4
	end, "k", OUT)
	jobs:Run(say(log, "next"), nil, OUT)
	jobs:Run(say(log, "free"))
	frame()
	eq(said(log), "1 2 free")
	eq(driver().shown, false)
	eq(jobs:Waiting("k"), true)
	jobs:SetPaused("out", false)
	drain()
	eq(said(log), "1 2 free 3 4 next")
end)

it("groups: a job that pauses its own group and ends, or raises, is over", function()
	local jobs, log = newJobs("A", { quietErrors = true }), {}
	for i = 1, 2 do
		jobs:SetPaused("out", false)
		local handle = jobs:Run(function() jobs:SetPaused("out", true) if i == 2 then error("no", 0) end end, "k", OUT)
		eq(handle:Waiting(), false)
		eq(jobs:Count(), 0)
		eq(jobs:Waiting("k"), false)
		eq(driver().shown, false)
	end
	eq(jobs.errorCount, 1)
	jobs:SetPaused("out", false)
	jobs:Run(say(log, "k"), "k", OUT)
	eq(said(log), "k")
end)

it("groups: a job stops and lets go another group: its slice goes on, and the next ones follow", function()
	local slices, log = 0, {}
	local jobs = newJobs("A", { onMeasure = function() slices = slices + 1 end })
	fill()
	jobs:Run(function(yield)
		jobs:SetPaused("out", true)
		yield()
		log[#log + 1] = "first"
		yield(0)
		jobs:SetPaused("out", false)
		log[#log + 1] = "second"
		yield(0)
		log[#log + 1] = "third"
	end, nil, { priority = 1 })
	jobs:Run(say(log, "a"), nil, OUT)
	frame()
	eq(said(log), "first")
	eq(slices, 1)
	frame()
	eq(said(log), "first second a", "in the same frame")
	frame()
	eq(said(log), "first second a third")
end)

it("groups: onError, cleanError and onMeasure may stop and let go", function()
	local jobs, log = nil, {}
	jobs = newJobs("A", { quietErrors = true, onError = function() jobs:SetPaused("out", true) end,
		onMeasure = function(_, key) if key == "go" then jobs:SetPaused("out", false) elseif key == "stop" then jobs:SetPaused("out", true) end end })
	fill()
	jobs:Run(function() error("no", 0) end)
	jobs:Run(say(log, "a"), nil, OUT)
	frame()
	eq(#log, 0)
	eq(driver().shown, false)
	jobs:Run(say(log, "go"), "go")
	drain()
	eq(said(log), "go a")
	-- the job that was measured is of the group: begun, then over
	fill()
	jobs:Run(function(yield) yield(0) log[#log + 1] = "b" end, "stop", OUT)
	frame()
	eq(driver().shown, false)
	eq(jobs:Count(), 1)
	jobs:SetPaused("out", false)
	drain()
	eq(said(log), "go a b")
	eq(jobs:Count(), 0)
	eq(#lib().busy, 0)
end)

it("groups: a hold that stops the group of the job it is asked about, or cancels it: it does not run, and the others do in that frame", function()
	for _, how in ipairs({ "SetPaused", "Cancel" }) do
		local jobs, log, stop = nil, {}, true
		jobs = newJobs(how, { hold = function(key)
			if key == "k" and stop then
				if how == "Cancel" then jobs:Cancel("k") else jobs:SetPaused("out", true) end
			end
			return false
		end })
		jobs:Run(say(log, "k"), "k", OUT)
		eq(#log, 0)
		eq(driver().shown, false)
		jobs:Cancel("k")
		jobs:SetPaused("out", false)
		fill()
		jobs:Run(say(log, "k"), "k", OUT)
		jobs:Run(say(log, "free"))
		jobs:Run(say(log, "free"))
		frame()
		eq(said(log), "free free")
		stop = false
		jobs:SetPaused("out", false)
		drain()
		eq(said(log), how == "Cancel" and "free free" or "free free k")
	end
end)

it("groups: a hold that stops or cancels the job just chosen, of another object: it does not run, and nothing is lost", function()
	for _, how in ipairs({ "SetPaused", "Cancel" }) do
		local log, stop = {}, false
		local first = newJobs("First " .. how)
		local second = newJobs("Second " .. how, { hold = function()
			if not stop then return false end
			if how == "Cancel" then first:Cancel("k") else first:SetPaused("out", true) end
			return true
		end })
		fill()
		first:Run(say(log, "chosen"), "k", OUT)
		second:Run(say(log, "other"))
		lib().used["First " .. how] = lib().top + 9      -- it is looked at first, and the second has a better right
		stop = true
		frame()
		eq(#log, 0)
		eq(first:Count(), how == "Cancel" and 0 or 1)
		stop = false
		first:SetPaused("out", false)
		drain()
		eq(said(log), how == "Cancel" and "other" or "chosen other")
	end
end)

it("groups: a hold that stops all the jobs, or cancels them, and takes the whole frame leaves no frame shown", function()
	for _, how in ipairs({ "SetPaused", "Cancel" }) do
		local jobs
		jobs = newJobs(how, { hold = function()
			if how == "Cancel" then jobs:Cancel("k") else jobs:SetPaused("out", true) end
			work(9)
			return false
		end })
		fill()
		jobs:Run(function() end, "k", OUT)
		frames(3)
		eq(#lib().busy, 0, how)
		eq(driver().shown, false, how)
		jobs:SetPaused("out", false)
		jobs:Cancel("k")
	end
end)

it("groups: Cancel, Waiting, Count and DebugLines know the paused jobs, waiting and begun", function()
	local jobs, log = newJobs(), {}
	fill()
	local begun = jobs:Run(function(yield) yield(0) log[#log + 1] = "never" end, "begun", { group = "out", priority = 1 })
	frame()
	fill()
	local byKey, byHandle = jobs:Run(say(log, "never"), "key", OUT), jobs:Run(say(log, "never"), nil, OUT)
	jobs:Run(say(log, "kept"), "kept", OUT)
	jobs:SetPaused("out", true)
	eq(table.concat(jobs:DebugLines(), "; "), "Jobs: 4 waiting, 0 error(s); begun: begun, 1 slice(s), priority 1, paused with out; key: not begun, paused with out; "
		.. "-: not begun, paused with out; kept: not begun, paused with out")
	eq(jobs:Count(), 4)
	eq(jobs:Waiting("key") and jobs:Waiting("begun") and jobs:Waiting(byHandle) and byHandle:Waiting() and begun:Waiting(), true)
	eq(jobs:Cancel("key"), true)
	eq(jobs:Cancel("key"), false)
	eq(byKey:Waiting(), false)
	eq(byHandle:Cancel(), true)
	eq(jobs:Cancel(begun), true)
	eq(begun:Cancel(), false)
	eq(jobs:Count(), 1)
	eq(driver().shown, false)
	jobs:SetPaused("out", false)
	drain()
	eq(said(log), "kept")
	eq(jobs:Count(), 0)
end)

it("groups: one key, one job: the group of the one that waits counts, and a newer function does not change it", function()
	local jobs, log = newJobs(), {}
	jobs:SetPaused("out", true)
	local handle = jobs:Run(say(log, "old"), "k", OUT)
	eq(jobs:Run(say(log, "new"), "k"), handle)
	eq(jobs:Run(say(log, "newer"), "k", { group = "other" }), handle)
	frames(3)
	eq(#log, 0)
	eq(jobs:Count(), 1)
	jobs:SetPaused("out", false)
	drain()
	eq(said(log), "newer")
	fill()
	log = {}
	jobs:SetPaused("out", true)
	jobs:Run(say(log, "old"), "k")
	jobs:Run(say(log, "new"), "k", OUT)
	drain()
	eq(said(log), "new", "it waits in no group")
end)

it("groups: behind a begun job that is paused the newer one with its key waits, also of no group, and costs no look", function()
	local jobs, log = newJobs(), {}
	local first = jobs:Run(function(yield) yield(0) log[#log + 1] = "first" end, "k", OUT)
	jobs:SetPaused("out", true)
	jobs:Run(say(log, "second"), "k")
	jobs:Run(say(log, "other"))
	frames(3)
	eq(said(log), "other")
	eq(jobs:Count(), 2)
	jobs:SetPaused("out", false)
	drain()
	eq(said(log), "other first second")
	-- the first is cancelled while it is paused: the second begins
	log = {}
	first = jobs:Run(function(yield) yield(0) log[#log + 1] = "first" end, "k", OUT)
	jobs:SetPaused("out", true)
	jobs:Run(say(log, "second"), "k")
	frames(3)
	first:Cancel()
	frame()
	eq(said(log), "second")
	-- and the newer one of a paused group waits also after the first has ended
	log = {}
	jobs:Run(function(yield) yield(0) log[#log + 1] = "first" end, "k")
	jobs:Run(say(log, "second"), "k", OUT)
	frames(3)
	eq(said(log), "first")
	eq(driver().shown, false)
	jobs:SetPaused("out", false)
	drain()
	eq(said(log), "first second")
end)

it("groups: with a fight, a group that goes on in it waits for its end, and one with combat works", function()
	local jobs, log = newJobs(), {}
	jobs:SetPaused("out", true)
	jobs:Run(say(log, "after"), nil, OUT)
	jobs:Run(say(log, "fight"), nil, { group = "out", combat = true })
	Client.lockdown = true
	frames(3)
	jobs:SetPaused("out", false)
	frames(3)
	eq(said(log), "fight")
	jobs:SetPaused("out", true)
	Client.lockdown = false
	frames(3)
	eq(said(log), "fight", "the end of the fight lets go no paused job")
	jobs:SetPaused("out", false)
	frame()
	eq(said(log), "fight after")
end)

it("groups: the seconds of a yield go on while its group is paused", function()
	for _, pause in ipairs({ 1, 3 }) do
		local jobs, back = newJobs(), nil
		local from = Client.time
		jobs:Run(function(yield) yield(2) back = Client.time end, nil, OUT)
		frame()
		jobs:SetPaused("out", true)
		eq(driver().shown, false)
		frames(pause * 64)
		eq(back, nil)
		jobs:SetPaused("out", false)
		drain()
		eq(back - from >= 2 and back - from <= math.max(2, pause) + 3 / 64, true, back - from)
	end
end)

it("groups: hold is not asked for a paused job, and decides again when its group goes on", function()
	local asked, on, log = 0, true, {}
	local jobs = newJobs("A", { hold = function() asked = asked + 1 return on end })
	jobs:Run(say(log, "a"), nil, OUT)
	eq(asked, 1)
	jobs:SetPaused("out", true)
	frames(100)
	eq(asked, 1)
	jobs:SetPaused("out", false)
	frames(3)
	eq(asked, 2)
	eq(#log, 0, "still held")
	on = false
	frames(40)
	eq(said(log), "a")
end)

it("groups: maxMs counts for a group that goes on, and a paused addon gets no credit for the time it stood still", function()
	local slow, other = newJobs("Slow", { maxMs = 1 }), newJobs("Other")
	local free = newJobs("Free")
	fill()
	local a, b, c = worker(slow, 0.25, OUT), worker(other, 0.25), worker(free, 0.25, OUT)
	slow:SetPaused("out", true)
	free:SetPaused("out", true)
	a() b() c()
	frames(200)
	eq(a() + c(), 0)
	near(b(), 200 * LIMIT)
	slow:SetPaused("out", false)
	free:SetPaused("out", false)
	for _ = 1, 20 do
		frame()
		local mine = a()
		eq(mine <= 1, true, mine)
	end
	eq(b() >= 20, true, "the one that worked meanwhile goes on")
	eq(c() <= 20 * LIMIT * 0.6, true)
end)

it("groups: a job of another group asked for as the first is paused is seen, also when the frame had no room", function()
	local jobs, log = newJobs(), {}
	Client.lockdown = true
	frame()
	jobs:Run(say(log, "never"), nil, { group = "out" })
	jobs:Run(say(log, "never"))
	frames(3)      -- it rests, with two jobs
	frame(function()
		newJobs("Filler"):Run(function() work(9) end, nil, { combat = true })
		jobs:SetPaused("out", true)
		jobs:Run(say(log, "x"), nil, { combat = true })      -- two again
	end)
	frame()
	eq(said(log), "x")
end)

it("groups: stopped or let go while a slow hold is asked over many frames, no frame is lost and the order stays", function()
	local log = {}
	local jobs = newJobs("A", { hold = function(key) if type(key) == "number" then work(0.5) return true end return false end })
	fill()
	for i = 1, 40 do jobs:Run(function() end, i, i > 4 and OUT or nil) end
	jobs:Run(say(log, "low"), "low", { priority = -1 })
	frames(3)
	eq(#log, 0)
	jobs:SetPaused("out", true)
	frame()
	eq(said(log), "low", "with four that are held the next look comes to it at once")
	local second = newJobs("B", { hold = function(key) if key then work(0.5) return true end return false end })
	log = {}
	fill()
	for i = 1, 40 do second:Run(function() end, i) end
	second:SetPaused("late", true)
	second:Run(say(log, "high"), nil, { priority = 1, group = "late" })
	frames(3)
	second:SetPaused("late", false)
	frame()
	eq(said(log), "high", "at once, and not after the rest of the forty")
end)

it("groups: without a clock, without GetTime, and without frames", function()
	for _, gone in ipairs({ "debugprofilestop", "GetTime" }) do
		local jobs, log = newJobs("Without " .. gone), {}
		local real = env()[gone]
		frame()
		env()[gone] = nil
		frame()
		jobs:SetPaused("out", true)
		jobs:Run(function(yield) yield(0.1) log[#log + 1] = "a" end, nil, OUT)
		jobs:Run(say(log, "b"))
		frames(20)
		eq(said(log), "b", gone)
		eq(driver().shown, false, gone)
		jobs:SetPaused("out", false)
		frames(20)
		eq(said(log), "b a", gone)
		eq(driver().shown, false, gone)
		env()[gone] = real
	end
	local other = newClient()
	other.CreateFrame = nil
	other.load(FILE)
	local jobs = other.LibStub("AzerothLib-Jobs-1.0"):New("None")
	jobs:SetPaused("out", true)
	eq(jobs:Run(function() error("never") end, nil, OUT), nil)
	jobs:SetPaused("out", false)
	eq(jobs:Count(), 0)
end)

it("groups: paused jobs cost a frame nothing, and to stop and let go two hundred is one walk over the list", function()
	local function instructions(fn)
		local n = 0
		debug.sethook(function() n = n + 1 end, "", 1)
		fn()
		debug.sethook()
		return n
	end
	local seen = {}
	for i, paused in ipairs({ 0, 200 }) do
		local jobs = newJobs("Many " .. paused)
		jobs:SetPaused("out", true)
		for _ = 1, paused do jobs:Run(function() end, nil, OUT) end
		frames(3)
		eq(cost(), 0, "the frame is hidden")
		jobs:Run(function(yield) while true do yield(0) end end)
		frames(3)
		seen[i] = cost()
		jobs:Cancel("x")
		for _, job in ipairs({ unpack(jobs.list) }) do job:Cancel() end
	end
	eq(seen[1], seen[2], "one that works, among none and among two hundred")
	local jobs = newJobs("Both")
	Client.lockdown = true
	frame()
	for i = 1, 400 do jobs:Run(function() end, nil, i % 2 == 0 and OUT or nil) end
	local stop = instructions(function() jobs:SetPaused("out", true) end)
	local go = instructions(function() jobs:SetPaused("out", false) end)
	eq(stop < 400 * 30 and go < 400 * 40, true, stop .. " and " .. go)
	for i, job in ipairs(jobs.list) do eq(job.number, i, "each in its place") end
end)

it("groups: a job that waits takes no more memory for its group", function()
	local jobs = newJobs("A")
	local function kb(options)
		local function ask() for i = 1, 1024 do jobs:Run(work, i, options) end end
		local function cancel() for i = 1, 1024 do jobs:Cancel(i) end end
		Client.lockdown = true
		ask() cancel() ask() cancel()      -- the lists have their size
		collectgarbage() collectgarbage()
		local before = collectgarbage("count")
		ask()
		collectgarbage() collectgarbage()
		local took = collectgarbage("count") - before
		cancel()
		return took
	end
	frame()
	local with, without = kb({ priority = 1, group = "out" }), kb({ priority = 1 })
	eq(with <= without * 1.1, true, with .. " KB against " .. without)
	jobs:SetPaused("out", true)
	with = kb({ priority = 1, group = "out" })
	eq(with <= without * 1.1, true, with .. " KB while it is paused, against " .. without)
end)

-- A scene made of chance with three groups: jobs, keys, priorities, fights, waits, cancels and pauses, from events and from inside
-- jobs. Its own small model says which jobs may run: at each slice no job that may run goes before the one that does.
-- inHold: `hold` and `onMeasure` stop and let go too. Then only what is lost or run twice is looked at.
local function groupScene(seed, inHold)
	local E = newClient()
	local C = E.Client
	C.ms = 5000
	E.debugprofilestop = function() return C.ms end
	E.load(FILE)
	local Jobs = E.LibStub("AzerothLib-Jobs-1.0")
	C.ms = C.ms + 0.5
	local state = seed
	local function dice(n)
		state = (state * 16807) % 2147483647
		return state % n + 1
	end
	local live, paused, byHandle, count, slices, jobs = {}, {}, {}, 0, 0, nil
	local running, wrong = nil, nil
	local function toggle()
		local group, on = "g" .. dice(3), dice(2) == 1
		paused[group] = on or nil
		jobs:SetPaused(group, on)
	end
	local function mayRun(m)
		if m.group and paused[m.group] or C.lockdown and not m.combat or m.after and C.time <= m.after then return false end
		if m.key and not m.begun then
			for other in pairs(live) do if other.key == m.key and other.begun then return false end end
		end
		return true
	end
	local function look(m)
		if not live[m] then wrong = "one that is over" end
		if running == m or inHold then return end
		running, slices = m, slices + 1
		if not mayRun(m) then wrong = "one that may not" end
		for other in pairs(live) do
			if other ~= m and (other.priority > m.priority or other.priority == m.priority and other.number < m.number) and mayRun(other) then
				wrong = ("%d before %d"):format(m.number, other.number)
			end
		end
	end
	jobs = Jobs:New("One", { onMeasure = function() running = nil if inHold and dice(20) == 1 then toggle() end end,
		hold = inHold and function() if dice(20) == 1 then toggle() end C.ms = C.ms + dice(3) / 8 return dice(4) == 1 end or nil })
	local function ask(depth)
		count = count + 1
		local m = { number = count, priority = dice(4) == 1 and dice(5) - 3 or 0, group = dice(4) > 1 and "g" .. dice(3) or nil,
			key = dice(3) == 1 and "k" .. dice(4) or nil, combat = dice(3) == 1, units = dice(6), did = 0 }
		live[m] = true
		local ms, wait, what = dice(12) / 4, dice(60) / 20, dice(10)
		local handle = jobs:Run(function(yield)
			for i = 1, m.units do
				m.after = nil
				look(m)
				m.begun = true
				C.ms = C.ms + ms
				m.did = m.did + 1
				if what == 1 and i == 1 and depth < 3 then ask(depth + 1) end
				if what == 2 then toggle() end
				if what == 3 and i == 1 then m.after = C.time + wait yield(wait) else yield() end
			end
			live[m] = nil
		end, m.key, { priority = m.priority, group = m.group, combat = m.combat })
		local before = byHandle[handle]
		if before then      -- the place, the priority and the group stay
			live[before] = nil
			m.number, m.priority, m.group, m.combat = before.number, before.priority, before.group, before.combat
		end
		byHandle[handle], m.handle = m, handle
	end
	local function step(events)
		C.time, C.ms = C.time + dice(4) / 128, C.ms + 0.5
		events()
		if Jobs.frame.shown then Jobs.frame.scripts.OnUpdate(Jobs.frame, 1 / 64) end
	end
	local all = {}
	for f = 1, 300 do
		step(function()
			if dice(60) == 1 then C.lockdown = not C.lockdown end
			if dice(8) == 1 then toggle() end
			for _ = 1, dice(30) == 1 and 12 or dice(4) == 1 and 1 or 0 do ask(1) end
			if dice(12) == 1 then
				for handle, m in pairs(byHandle) do if live[m] and m.number % 7 == f % 7 then all[#all + 1] = { m, handle } end end
				table.sort(all, function(a, b) return a[1].number < b[1].number end)
				if all[1] then live[all[1][1]] = nil eq(all[1][2]:Cancel(), true) all[1][1].units = all[1][1].did end
				all = {}
			end
		end)
		eq(wrong, nil, "seed " .. seed .. ", frame " .. f)
		local n = 0
		for _ in pairs(live) do n = n + 1 end
		eq(jobs:Count(), n, "seed " .. seed .. ", frame " .. f)
	end
	C.lockdown = false
	for _ = 1, 3000 do
		step(function() for i = 1, 3 do paused["g" .. i] = nil jobs:SetPaused("g" .. i, false) end end)
		if jobs:Count() == 0 then break end
	end
	eq(wrong, nil, "seed " .. seed .. ", at the end")
	eq(jobs:Count(), 0, "seed " .. seed)
	eq(#Jobs.busy, 0, "seed " .. seed)
	eq(Jobs.frame.shown, false, "seed " .. seed)
	for _, m in pairs(byHandle) do eq(m.did, m.units, "seed " .. seed .. ", job " .. m.number) end
	eq(#C.errors, 0)
	return count, slices
end

it("groups: a hundred scenes of chance, no job goes before one that may run and goes first, none is lost and none runs twice", function()
	local jobs, slices = 0, 0
	for seed = 1, 100 do
		local n, s = groupScene(seed * 7919)
		jobs, slices = jobs + n, slices + s
	end
	eq(jobs > 10000 and slices > 20000, true, jobs .. " jobs, " .. slices .. " slices")
end)

it("groups: the same when hold and onMeasure stop and let go: none is lost and none runs twice", function()
	for seed = 1, 60 do groupScene(seed * 104729, true) end
end)
