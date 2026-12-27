local FILE = "AzerothLib-Timers-1.0/AzerothLib-Timers-1.0.lua"

local function newTimers(opts, name)
	if not LibStub("AzerothLib-Timers-1.0", true) then load(FILE) end
	return LibStub("AzerothLib-Timers-1.0"):New(name or "Test", opts)
end

local function env() return getfenv(LibStub.GetLibrary) end

-- a function that writes `text` in `log`
local function say(log, text) return function() log[#log + 1] = text end end
local function said(log) return table.concat(log, " ") end

-- the timers the client still has to run, without the cancelled ones
local function pending()
	local n = 0
	for _, timer in ipairs(Client.timers) do if not timer.off then n = n + 1 end end
	return n
end

local function fight(on)
	Client.lockdown = on
	Client.fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
end

local function takeErrors()
	local errors = Client.errors
	Client.errors = {}
	return errors
end

---------------------------------------------------------------------------------------------------------------------
-- After
---------------------------------------------------------------------------------------------------------------------
it("runs once after the delay, without arguments", function()
	local timers, args = newTimers(), nil
	eq(type(C_Timer.NewTimer(0, function() end)), "userdata", "the mock is as the game")
	local handle = timers:After(0.95, function(...) args = select("#", ...) end)
	eq(type(handle), "table")
	eq(handle:Waiting(), true)
	Client.advance(0.8)
	eq(args, nil)
	Client.advance(0.3)
	eq(args, 0)
	eq(handle:Waiting(), false)
	eq(handle:Cancel(), false)
	eq(pending(), 0)
end)

it("a delay of zero or less runs at the next frame, never inside the call", function()
	local timers, log = newTimers(), {}
	timers:After(0, say(log, "zero"))
	timers:After(-5, say(log, "minus"))
	eq(#log, 0)
	Client.advance(0.1)
	eq(#log, 2)
end)

it("a cancelled call does not run, and leaves no timer", function()
	local timers, log = newTimers(), {}
	local handle = timers:After(1, say(log, "x"))
	eq(handle:Cancel(), true)
	eq(handle:Cancel(), false)
	eq(pending(), 0)
	Client.advance(2)
	eq(#log, 0)
end)

it("a cancelled call does not run when the client cannot cancel, and a repetition leaves at most one wake", function()
	Client.stubborn = true
	local timers, log = newTimers(), {}
	local once, every = timers:After(1, say(log, "once")), timers:Every(0.45, say(log, "every"))
	Client.advance(0.6)
	eq(said(log), "every")
	eq(once:Cancel(), true)
	eq(every:Cancel(), true)
	Client.advance(3)
	eq(said(log), "every")
	eq(#Client.timers, 0)
end)

it("wrong arguments raise in the line of the caller", function()
	local timers, fn = newTimers(), function() end
	local handle = timers:After(1, fn)
	local function bad(name, ...)
		local ok, err = pcall(function(...) local r = timers[name](timers, ...) return r end, ...)
		eq(ok, false, name)
		eq(err:find("^%[?.*test_timers.lua") ~= nil, true, err)
		eq(err:find(name .. ": ", 1, true) ~= nil, true, err)
	end
	for _, seconds in ipairs({ 0 / 0, math.huge, "1", {} }) do
		bad("After", seconds, fn)
		bad("Within", seconds, fn, "k")
		bad("Every", seconds, fn)
	end
	bad("After", nil, fn)
	bad("After", 1)
	bad("After", 1, fn, 0 / 0)
	bad("After", 1, fn, handle)
	bad("Every", 0, fn)
	bad("Every", -1, fn)
	bad("Within", 1, fn)
	bad("AfterCombat")
	bad("AfterCombat", fn, 0 / 0)
	eq(pending(), 1)
end)

---------------------------------------------------------------------------------------------------------------------
-- Keys
---------------------------------------------------------------------------------------------------------------------
it("After with a key starts the wait again, with the newer function", function()
	local timers, log = newTimers(), {}
	local first = timers:After(0.55, say(log, "old"), "k")
	Client.advance(0.4)
	timers:After(0.55, say(log, "new"), "k")
	eq(first:Waiting(), false)
	eq(pending(), 1)
	Client.advance(0.4)
	eq(#log, 0)
	Client.advance(0.3)
	eq(said(log), "new")
	eq(timers:Waiting("k"), false)
end)

it("Within keeps the first deadline and takes the newer function", function()
	local timers, log = newTimers(), {}
	local first = timers:Within(0.55, say(log, "old"), "k")
	Client.advance(0.4)
	eq(timers:Within(0.55, say(log, "new"), "k"), first)
	eq(pending(), 1)
	Client.advance(0.2)
	eq(said(log), "new")
	timers:Within(0.55, say(log, "again"), "k")
	Client.advance(0.7)
	eq(said(log), "new again")
end)

it("Within is never later than it says: a wait that would end later is replaced", function()
	local timers, log = newTimers(), {}
	local slow = timers:After(10, say(log, "slow"), "k")
	timers:Within(0.45, say(log, "fast"), "k")
	eq(slow:Waiting(), false)
	timers:Every(0.35, say(log, "every"), "e")
	timers:Within(0.45, say(log, "once"), "e")
	Client.advance(11)
	table.sort(log)
	eq(said(log), "fast once")
	eq(pending(), 0)
end)

it("keys are any value, cancel and ask, and never meet those of another addon", function()
	local a, b, log = newTimers(), newTimers(nil, "Other"), {}
	local key = {}
	a:After(1, say(log, "a"), key)
	b:After(1, say(log, "b"), key)
	a:After(1, say(log, "false"), false)
	eq(a:Waiting(key), true)
	eq(a:Waiting(false), true)
	eq(a:Cancel(key), true)
	eq(a:Cancel(key), false)
	eq(b:Waiting(key), true)
	eq(a:Waiting("nobody"), false)
	eq(a:Cancel(nil), false, "nil must not touch the calls without a key")
	Client.advance(1.2)
	table.sort(log)
	eq(said(log), "b false")
end)

it("Cancel and Waiting also take a handle, only of the same addon", function()
	local a, b = newTimers(), newTimers(nil, "Other")
	local handle = a:After(1, function() end)
	eq(a:Waiting(handle), true)
	eq(b:Waiting(handle), false)
	eq(b:Cancel(handle), false)
	eq(a:Cancel(handle), true)
	eq(a:Waiting(handle), false)
end)

it("the handle of a replaced call does not cancel the newer one", function()
	local timers, n = newTimers(), 0
	local old = timers:After(1, function() end, "k")
	timers:After(1, function() n = n + 1 end, "k")
	eq(old:Cancel(), false)
	Client.advance(1.2)
	eq(n, 1)
end)

---------------------------------------------------------------------------------------------------------------------
-- Every
---------------------------------------------------------------------------------------------------------------------
it("repeats and keeps its beat, with one timer of the client at a time", function()
	local timers, n = newTimers(), 0
	local handle = timers:Every(0.25, function() n = n + 1 end)
	for _ = 1, 100 do
		Client.advance(0.1)
		eq(pending(), 1)
	end
	-- each pass is up to 0.05 s late: added up, they would leave 33 passes and not about 40
	eq(n >= 39 and n <= 40, true, n)
	eq(handle:Cancel(), true)
	eq(pending(), 0)
	Client.advance(1)
	eq(n <= 40, true)
end)

it("a repetition that falls behind runs once, not many times in a row", function()
	local timers, n = newTimers(), 0
	timers:Every(0.25, function() n = n + 1 end)
	Client.time = Client.time + 60   -- the game froze
	Client.advance(0.1)
	eq(n, 1)
	Client.advance(0.2)
	eq(n, 1)
	Client.advance(0.1)
	eq(n, 2)
end)

it("a repetition can cancel itself, and start itself again with its key", function()
	local timers, log = newTimers(), {}
	local handle
	handle = timers:Every(0.15, function()
		log[#log + 1] = "one"
		eq(handle:Cancel(), true)
	end)
	timers:Every(0.15, function()
		log[#log + 1] = "slow"
		timers:Every(0.95, say(log, "slower"), "k")
	end, "k")
	Client.advance(1)
	table.sort(log)
	eq(said(log), "one slow")
	eq(pending(), 1)
	Client.advance(0.3)
	eq(log[3], "slower")
	eq(timers:Waiting("k"), true)
end)

it("a call may start itself again from inside", function()
	local timers, n = newTimers(), 0
	local function step()
		n = n + 1
		eq(timers:Waiting("k"), false, "it is no longer waiting")
		if n < 5 then timers:After(0, step, "k") end
	end
	timers:After(0, step, "k")
	Client.advance(1)
	eq(n, 5)
	eq(pending(), 0)
	eq(#timers.errors, 0)
end)

it("a call cancelled by another one of the same frame does not run", function()
	local timers, log = newTimers(), {}
	local a, b
	a = timers:After(0.5, function() log[#log + 1] = "ran" b:Cancel() end)
	b = timers:After(0.5, function() log[#log + 1] = "ran" a:Cancel() end)
	Client.advance(1)
	eq(said(log), "ran")
end)

---------------------------------------------------------------------------------------------------------------------
-- Errors and measuring
---------------------------------------------------------------------------------------------------------------------
it("a callback that raises stops neither its repetition nor the others, and is reported once", function()
	local seen = {}
	local timers, n, others = newTimers({ onError = function(err, key) seen[#seen + 1] = key .. ":" .. err end }), 0, 0
	timers:Every(0.25, function() n = n + 1 error("boom", 0) end, "bad")
	timers:Every(0.25, function() others = others + 1 end)
	timers:After(0.25, function() others = others + 100 end)
	Client.advance(3)
	eq(n >= 11, true)
	eq(others, 100 + n)
	eq(timers.errorCount, n)
	eq(#timers.errors, 10)
	eq(timers.errors[1].key, "bad")
	eq(timers.errors[1].message, "boom")
	eq(seen[1], "bad:boom")
	eq(#seen, n)
	eq(table.concat(takeErrors(), " "), "boom")
end)

it("quietErrors, cleanError and hooks that raise", function()
	local timers = newTimers({ quietErrors = true, cleanError = function(err) return (err:gsub("Ann", "?")) end,
		onError = function() error("hook") end, onMeasure = function() error("hook") end })
	env().debugprofilestop = function() return 1 end
	timers:After(0, function() error("Ann left", 0) end)
	Client.advance(0.1)
	eq(timers.errors[1].message, "? left")
	eq(#Client.errors, 0)
end)

it("keeps a secret error text as <secret> and raises no error of its own", function()
	-- as on a client with secrets: the text of this error cannot be measured, joined or compared with itself
	local secret, realType, realTostring = newproxy(true), type, tostring
	for _, name in ipairs({ "__len", "__concat", "__index" }) do
		getmetatable(secret)[name] = function() error("attempt to use a secret value", 2) end
	end
	local E = getfenv(LibStub.GetLibrary)
	E.issecretvalue = function(v) return rawequal(v, secret) end
	E.type = function(v) if rawequal(v, secret) then return "string" end return realType(v) end
	E.tostring = function(v) if rawequal(v, secret) then return secret end return realTostring(v) end
	local got, clean = {}, { nil, function(err) return err:len() end, function(err) return err end }
	for i = 1, 3 do
		local opts = i == 1 and { onError = function(err) got[#got + 1] = err end } or { cleanError = clean[i] }
		local timers = newTimers(opts, "secret" .. i)
		timers:Every(0.45, function() error(secret, 0) end, "k")
		Client.advance(1.1)
		timers:Cancel("k")
		eq(timers.errorCount, 2, i)
		eq(timers.errors[1].message, "<secret>", i)
		eq(timers.errors[2].message, "<secret>", i)
		eq(#Client.errors, 1, "the game gets it once")
		eq(Client.errors[1], realTostring(secret), "and it is the error itself")
		takeErrors()
	end
	eq(#got, 2)
	eq(rawequal(got[1], secret), true)
end)

it("a text that changes cannot flood the error handler", function()
	local timers, n = newTimers(), 0
	timers:Every(0.1, function() n = n + 1 error("number " .. n .. ("x"):rep(500), 0) end)
	Client.advance(20)
	eq(#takeErrors(), 50)
	eq(#timers.errors[1].message, 160)
end)

it("onMeasure gets the time, the key and the function, also of a call that raised", function()
	local clock, seen = 0, {}
	local timers = newTimers({ quietErrors = true, onMeasure = function(ms, key, fn) seen[#seen + 1] = { ms, key, fn } end })
	local function slow() clock = clock + 7 error("boom") end
	timers:After(0, slow, "k")
	Client.advance(0.1)
	eq(#seen, 0, "no clock")
	env().debugprofilestop = function() return clock end
	timers:After(0, slow, "k")
	Client.advance(0.1)
	eq(seen[1][1], 7)
	eq(seen[1][2], "k")
	eq(seen[1][3], slow)
end)

---------------------------------------------------------------------------------------------------------------------
-- The end of combat
---------------------------------------------------------------------------------------------------------------------
it("work runs at once out of combat, and inside the call", function()
	local timers, log = newTimers(), {}
	local handle = timers:AfterCombat(say(log, "now"))
	eq(said(log), "now")
	eq(handle:Waiting(), false)
	eq(handle:Cancel(), false)
	timers:After(1, say(log, "never"), "k")
	timers:AfterCombat(say(log, "k"), "k")
	eq(pending(), 0, "the call that waited with the key was replaced")
	eq(said(log), "now k")
end)

it("work waits for the end of combat, in the order of asking, over all the addons", function()
	local a, b, log = newTimers(), newTimers(nil, "Other"), {}
	fight(true)
	a:AfterCombat(say(log, "a1"), "k")
	b:AfterCombat(say(log, "b1"), "k")
	a:AfterCombat(say(log, "a2"))
	local first = a:AfterCombat(say(log, "a1new"), "k")
	local gone = a:AfterCombat(say(log, "gone"))
	eq(gone:Waiting(), true)
	eq(gone:Cancel(), true)
	eq(pending(), 0, "no timer runs for it")
	Client.advance(5)
	eq(#log, 0)
	fight(false)
	eq(said(log), "a1new b1 a2")
	eq(first:Waiting(), false)
	fight(true)
	fight(false)
	eq(#log, 3)
end)

it("believes the start of a fight before the lockdown says so", function()
	local timers, log = newTimers(), {}
	Client.fire("PLAYER_REGEN_DISABLED")
	eq(InCombatLockdown(), false)
	timers:AfterCombat(say(log, "x"))
	eq(#log, 0)
	Client.fire("PLAYER_REGEN_ENABLED")
	eq(said(log), "x")
end)

it("asks the lockdown when no event was seen, as after a reload in combat", function()
	Client.lockdown = true
	local timers, log = newTimers(), {}
	timers:AfterCombat(say(log, "x"))
	Client.fire("PLAYER_ENTERING_WORLD")
	eq(#log, 0)
	fight(false)
	eq(said(log), "x")
end)

it("a loading screen that hides the end of the fight does not keep the work", function()
	local timers, log = newTimers(), {}
	fight(true)
	timers:AfterCombat(say(log, "x"))
	Client.lockdown = false
	Client.fire("PLAYER_ENTERING_WORLD")
	eq(said(log), "x")
	timers:AfterCombat(say(log, "y"))
	eq(said(log), "x y")
end)

it("when combat starts again the rest keeps its place, and work that raises stops nobody", function()
	local timers, log = newTimers(), {}
	fight(true)
	timers:AfterCombat(function() log[#log + 1] = "one" error("boom", 0) end)
	timers:AfterCombat(function()
		log[#log + 1] = "two"
		fight(true)
		timers:AfterCombat(say(log, "four"))
	end)
	timers:AfterCombat(say(log, "three"))
	fight(false)
	eq(said(log), "one two")
	fight(false)
	eq(said(log), "one two three four")
	eq(table.concat(takeErrors()), "boom")
end)

it("work may ask for more work and cancel what comes after it", function()
	local timers, log = newTimers(), {}
	fight(true)
	timers:AfterCombat(function()
		log[#log + 1] = "one"
		timers:AfterCombat(say(log, "inner"))
		timers:Cancel("k")
	end)
	timers:AfterCombat(say(log, "k"), "k")
	fight(false)
	eq(said(log), "one inner")
end)

it("a key moves between a timer and the end of combat", function()
	local timers, log = newTimers(), {}
	fight(true)
	timers:After(1, say(log, "timer"), "k")
	timers:AfterCombat(say(log, "combat"), "k")
	eq(pending(), 0)
	timers:Within(0.5, say(log, "within"), "k")
	fight(false)
	Client.advance(2)
	eq(said(log), "within")
end)

---------------------------------------------------------------------------------------------------------------------
-- Clients that lack something
---------------------------------------------------------------------------------------------------------------------
it("without timers it loads, returns nil and keeps nothing; combat still works", function()
	env().C_Timer = nil
	local timers, log = newTimers(), {}
	eq(timers:After(1, say(log, "x"), "k"), nil)
	eq(timers:Within(1, say(log, "x"), "k"), nil)
	eq(timers:Every(1, say(log, "x"), "k"), nil)
	eq(timers:Waiting("k"), false)
	eq(timers:Cancel("k"), false)
	fight(true)
	timers:AfterCombat(say(log, "combat"))
	fight(false)
	Client.advance(3)
	eq(said(log), "combat")
	eq(timers:DebugLines()[1], "Timers: 0 waiting, 0 error(s)")
	env().C_Timer = {}
	eq(timers:After(1, say(log, "x")), nil)
	env().C_Timer = { NewTimer = function() error("no") end }
	eq(timers:After(1, say(log, "x")), nil)
end)

it("uses C_Timer.After when it is all there is, and does not mind a client that returns nothing", function()
	env().C_Timer.NewTimer = nil
	local timers, log = newTimers(), {}
	local gone = timers:After(0.5, say(log, "gone"))
	timers:After(0.5, say(log, "once"))
	local every = timers:Every(0.35, say(log, "every"))
	gone:Cancel()
	Client.advance(0.6)
	table.sort(log)
	eq(said(log), "every once")
	every:Cancel()
	Client.advance(1)
	eq(#log, 2)
	eq(#Client.timers, 0)
end)

it("a repetition the client refuses to go on with says so and ends", function()
	local timers, n = newTimers(), 0
	local handle = timers:Every(0.15, function() n = n + 1 end, "k")
	env().C_Timer = nil
	Client.advance(1)
	eq(n, 1)
	eq(handle:Waiting(), false)
	eq(timers.errors[1].key, "k")
	eq(#takeErrors(), 1)
end)

it("without a clock everything still runs", function()
	env().GetTime = nil
	local timers, log = newTimers(), {}
	timers:Every(0.35, say(log, "e"))
	timers:Within(0.45, say(log, "old"), "k")
	timers:Within(0.1, say(log, "w"), "k")
	Client.advance(0.8)
	eq(said(log), "e w e")
end)

it("does without a clock that raises or answers a secret value", function()
	local secret = {}   -- arithmetic on it raises, as on a secret value
	env().issecretvalue = function(v) return v == secret end
	local good = env().GetTime
	local clocks = { raises = function() error("no", 0) end, secret = function() return secret end }
	for name, clock in pairs(clocks) do
		env().GetTime = good
		local timers, log = newTimers(nil, name), {}
		local before = timers:Every(0.45, say(log, "before"))   -- started while the clock answered
		env().GetTime = clock
		eq(timers:After(0.45, say(log, "after")) ~= nil, true, name)
		local every = timers:Every(0.45, say(log, "every"))
		timers:Within(0.45, say(log, "old"), "w")
		timers:Within(0.1, say(log, "within"), "w")
		Client.advance(1.1)
		table.sort(log)
		eq(said(log), "after before before every every within", name)
		eq(before:Cancel(), true, name)
		eq(every:Cancel(), true, name)
		eq(timers.errorCount, 0, name)
	end
end)

it("does not raise when the client cannot say whether an answer is secret", function()
	env().issecretvalue = function() error("no", 0) end
	local timers, log = newTimers(), {}
	eq(timers:After(0.45, say(log, "after")) ~= nil, true)
	timers:AfterCombat(say(log, "now"))   -- out of combat as far as anybody can say
	Client.advance(1)
	eq(said(log), "now after")
	eq(timers.errorCount, 0)
end)

it("loads without frames, and refuses work in combat that it could not keep", function()
	env().CreateFrame = nil
	local timers, log = newTimers(), {}
	timers:AfterCombat(say(log, "now"))
	Client.lockdown = true
	eq(timers:AfterCombat(say(log, "never")), nil)
	eq(said(log), "now")
end)

it("loads when the client refuses the events", function()
	for _, refuse in ipairs({ function() error("unknown event") end, function() return false end }) do
		LibStub.libs, LibStub.minors = {}, {}
		local create = env().CreateFrame
		env().CreateFrame = function() local frame = create() frame.RegisterEvent = refuse return frame end
		local timers = newTimers()
		Client.lockdown = true
		eq(timers:AfterCombat(function() end), nil)
		env().CreateFrame = create
	end
end)

it("an answer about combat that is missing, secret or an error counts as no answer", function()
	local timers, log = newTimers(), {}
	local secret = {}
	env().issecretvalue = function(v) return v == secret end
	for _, ask in ipairs({ false, function() return secret end, function() error("no") end }) do
		env().InCombatLockdown = ask or nil
		timers:AfterCombat(say(log, "now"))
		Client.fire("PLAYER_REGEN_DISABLED")
		timers:AfterCombat(say(log, "later"))
		Client.fire("PLAYER_ENTERING_WORLD")
		Client.fire("PLAYER_REGEN_ENABLED")
	end
	eq(said(log), "now later now later now later")
end)

---------------------------------------------------------------------------------------------------------------------
-- The rest
---------------------------------------------------------------------------------------------------------------------
it("DebugLines says what waits and the last errors", function()
	local timers = newTimers({ quietErrors = true })
	timers:After(0, function() error("boom", 0) end, "bad")
	Client.advance(0.1)
	timers:Every(0.5, function() end, "scan")
	timers:After(3, function() end)
	fight(true)
	timers:AfterCombat(function() end, "bar")
	eq(table.concat(timers:DebugLines(), "\n"), table.concat({ "Timers: 3 waiting, 1 error(s)", "-: after 3 s",
		"bar: after combat", "scan: every 0.5 s", "  error in bad: boom" }, "\n"))
end)

it("a newer version goes on with the timers and the combat work of the older one", function()
	local timers, log = newTimers(), {}
	local once = timers:After(0.95, say(log, "once"), "once")
	local gone = timers:After(0.95, say(log, "gone"))
	local every = timers:Every(0.45, say(log, "every"), "every")
	fight(true)
	timers:AfterCombat(say(log, "old"), "k")
	timers:AfterCombat(say(log, "combat"))
	Client.advance(0.3)

	local cancel, after, wake = once.Cancel, timers.After, LibStub("AzerothLib-Timers-1.0")._Wake
	load(FILE, 99)
	eq(once.Cancel ~= cancel and timers.After ~= after, true, "the new code serves what exists")
	eq(LibStub("AzerothLib-Timers-1.0")._Wake ~= wake, true)
	eq(#Client.frames, 2, "one frame of the library, one of ChatThrottleLib")

	eq(gone:Cancel(), true)
	eq(timers:Waiting("once"), true)
	timers:AfterCombat(say(log, "new"), "k")
	Client.advance(0.8)
	eq(said(log), "every every once")
	eq(every:Cancel(), true)
	eq(pending(), 0)
	fight(false)
	eq(said(log), "every every once new combat")
end)

it("a newer version may load inside a callback and inside the end of combat", function()
	local timers, log = newTimers(), {}
	timers:Every(0.45, function() log[#log + 1] = "every" if #log == 1 then load(FILE, 99) end end)
	Client.advance(1.1)
	eq(said(log), "every every")
	fight(true)
	timers:AfterCombat(function() load(FILE, 100) end)
	timers:AfterCombat(say(log, "after"))
	fight(false)
	eq(log[3], "after")
end)

---------------------------------------------------------------------------------------------------------------------
-- maxFailures
---------------------------------------------------------------------------------------------------------------------
it("maxFailures: a repetition that raises that many times in a row stops, and says so once", function()
	local told, runs = {}, 0
	local timers = newTimers({ quietErrors = true, maxFailures = 3,
		onError = function(err, key) told[#told + 1] = key .. ": " .. tostring(err) end })
	local handle = timers:Every(0.95, function() runs = runs + 1 error("boom", 0) end, "beat")
	Client.advance(10)
	eq(runs, 3)
	eq(table.concat(told, "; "), "beat: boom; beat: boom; beat: boom; beat: the repetition stopped: 3 error(s) in a row")
	eq(handle:Waiting(), false)
	eq(timers:Waiting("beat"), false)
	eq(pending(), 0, "the client's timer is cancelled too")
	eq(#timers.errors, 4)
	eq(timers.errors[3].kind, nil)
	eq(timers.errors[4].kind, "stopped")
	eq(timers.errors[4].key, "beat")
	timers:Every(0.95, function() runs = runs + 1 end, "beat")      -- it may start again
	Client.advance(2.1)
	eq(runs, 5)
end)

it("maxFailures: a beat without an error begins the count again, and each repetition has its own", function()
	local timers, n, always = newTimers({ quietErrors = true, maxFailures = 2 }), 0, 0
	local handle = timers:Every(0.95, function() n = n + 1 if n % 2 == 1 then error("odd", 0) end end)
	timers:Every(0.95, function() always = always + 1 error("always", 0) end)
	Client.advance(10)
	eq(handle:Waiting(), true)
	eq(n >= 9, true, n)
	eq(always, 2)
end)

it("maxFailures: only Every stops, and a callback that cancels or replaces itself is left alone", function()
	local timers = newTimers({ quietErrors = true, maxFailures = 1 })
	timers:After(0.4, function() error("once", 0) end, "k")
	Client.advance(1)
	eq(#timers.errors, 1, "After has nothing to stop")
	local gone
	gone = timers:Every(0.95, function() gone:Cancel() error("gone", 0) end)
	Client.advance(2)
	eq(#timers.errors, 2)
	local new = 0
	timers:Every(0.95, function()
		timers:Every(0.45, function() new = new + 1 end, "same")
		error("replaced", 0)
	end, "same")
	Client.advance(2.2)
	eq(new >= 2, true, "the new repetition with the same key goes on")
	eq(#timers.errors, 3)
end)

it("maxFailures: without it, or with a value that is no number of times, a repetition goes on for ever", function()
	local timers = newTimers({ quietErrors = true })
	for _, max in ipairs({ false, 0, -1, 0 / 0, "3", {}, true }) do
		local other, n = newTimers({ quietErrors = true, maxFailures = max }), 0
		other:Every(0.95, function() n = n + 1 error("x", 0) end)
		Client.advance(5.5)
		eq(n, 5, tostring(max))
	end
	local n = 0
	timers:Every(0.95, function() n = n + 1 error("x", 0) end)
	Client.advance(15)
	eq(n >= 14, true)
end)
