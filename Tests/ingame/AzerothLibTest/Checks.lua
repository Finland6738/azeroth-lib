-- The checks of one client: what the client does (the facts of docs/adr/0005), then Bus, Timers and Comm.
-- Nothing here sends a message.
local _, ns = ...

local SECONDS = 3     -- how long the checks that wait take
local STALL = 500     -- milliseconds the game is held, to make a ticker fall behind

-- The lines of the report, in its order: { id, title }, or { title } for a heading. A line passes when the title is true.
ns.lines = {
	{ "Client" },
	{ "newtimer", "C_Timer.NewTimer returns a userdata" },
	{ "newticker", "C_Timer.NewTicker returns a userdata" },
	{ "canceltimer", "Cancel stops a NewTimer" },
	{ "cancelticker", "Cancel stops a NewTicker" },
	{ "after", "C_Timer.After returns nothing" },
	{ "zero", "a delay of 0 runs later, not inside the call" },
	{ "negative", "a negative delay raises" },
	{ "behind", "a NewTicker that fell behind runs at most once a frame" },
	{ "gettime", "GetTime does not change inside a frame" },
	{ "xpcall", "xpcall passes its arguments on" },
	{ "profile", "debugprofilestop measures time" },
	{ "secret", "issecretvalue, present or missing, calls a plain text not secret" },
	{ "errorhandler", "geterrorhandler gives a function" },
	{ "lockdown", "InCombatLockdown is a global function" },
	{ "register", "RegisterEvent answers true for an event it has" },
	{ "unknownevent", "RegisterEvent refuses an event it does not have" },
	{ "Bus" },
	{ "busorder", "listeners run in order with the arguments" },
	{ "buserror", "an error stops no other listener and is kept" },
	{ "busoff", "Off, OffOwner and a removal during a delivery" },
	{ "buspaced", "EmitPaced pauses between listeners, Emitting says so" },
	{ "busoptions", "passEvent, accept and the known events" },
	{ "busmeasure", "onMeasure gets the time of a listener" },
	{ "Timers" },
	{ "tafter", "After runs once, after its seconds" },
	{ "tcancel", "a cancelled handle does not run" },
	{ "tkey", "a newer After with the same key replaces the older" },
	{ "twithin", "Within keeps the first deadline and runs the newest function" },
	{ "tevery", "Every repeats, and can cancel itself" },
	{ "terror", "an error does not stop a repetition" },
	{ "tzero", "After with 0 or less runs later, not inside the call" },
	{ "tcombat", "AfterCombat out of combat runs inside the call" },
	{ "Comm, inside this client" },
	{ "cprefix", "the client registers a prefix" },
	{ "cregister", "Register answers true, then \"taken\", and \"prefix\" for a long one" },
	{ "cframe", "1, 5 and 20 KB are cut into pieces and put together again" },
	{ "cescape", "a text that begins with a control byte comes out whole" },
}

ns.results = {}   -- id -> { ok = true | false | nil (not run), value = text }

local function set(id, ok, value)
	ns.results[id] = { ok = ok, value = value }
end

local function fmt(...) return string.format(...) end

-- Holds the game for `ms` milliseconds, or for a while when the client has no clock.
local function busy(ms)
	local clock = debugprofilestop
	local started = clock and clock()
	for i = 1, 5e7 do
		if started then
			if clock() - started >= ms then return end
		elseif i >= ms * 1e4 then
			return
		end
	end
end

local frames = 0      -- counted while the checks run

---------------------------------------------------------------------------------------------------------------------
-- The client. A check may return a function: it is called when the waiting is over.
---------------------------------------------------------------------------------------------------------------------
local client = {}

local function check(list, id, fn) list[#list + 1] = { id = id, fn = fn } end

local function hasTimer(name) return type(C_Timer) == "table" and type(C_Timer[name]) == "function" end

check(client, "newtimer", function()
	if not hasTimer("NewTimer") then
		set("canceltimer", nil, "no C_Timer.NewTimer")
		return set("newtimer", nil, "no C_Timer.NewTimer")
	end
	local ran, control = false, false
	C_Timer.NewTimer(0.3, function() control = true end)
	local handle = C_Timer.NewTimer(0.3, function() ran = true end)
	set("newtimer", type(handle) == "userdata", type(handle))
	local ok, err = pcall(function() handle:Cancel() end)
	return function()
		if not ok then return set("canceltimer", false, "Cancel raised: " .. ns.scrub(err)) end
		if not control then return set("canceltimer", nil, "no timer of the client ran") end
		set("canceltimer", not ran, ran and "it ran after Cancel" or "cancelled: did not run; another one ran")
	end
end)

check(client, "newticker", function()
	if not hasTimer("NewTicker") then
		set("cancelticker", nil, "no C_Timer.NewTicker")
		return set("newticker", nil, "no C_Timer.NewTicker")
	end
	local passes, atOnce, inside, handle = 0, 0, nil, nil
	handle = C_Timer.NewTicker(0.1, function()
		passes = passes + 1
		local ok, err = pcall(function() handle:Cancel() end)
		if not ok then inside = err end
	end)
	set("newticker", type(handle) == "userdata", type(handle))
	local other = C_Timer.NewTicker(0.1, function() atOnce = atOnce + 1 end)
	local ok, err = pcall(function() other:Cancel() end)
	return function()
		if not ok or inside then return set("cancelticker", false, "Cancel raised: " .. ns.scrub(err or inside)) end
		set("cancelticker", passes == 1 and atOnce == 0,
			fmt("cancelled in its first pass: %d pass(es); cancelled at once: %d", passes, atOnce))
	end
end)

check(client, "after", function()
	if not hasTimer("After") then return set("after", nil, "no C_Timer.After") end
	local function count(...) return select("#", ...), ... end
	local n, first = count(C_Timer.After(0, function() end))
	set("after", first == nil, fmt("%d value(s), the first a %s", n, type(first)))
end)

-- Asks for one call after `seconds` with `start`, and tells what happened.
local function delayed(start, seconds)
	local seen = { inside = true }
	local at, from = GetTime(), frames
	local ok, err = pcall(start, seconds, function()
		seen.ran, seen.early = true, seen.inside
		seen.frames, seen.elapsed = frames - from, GetTime() - at
	end)
	seen.inside = false
	if not ok then seen.raised = ns.scrub(err) end
	return seen
end

local function said(seen)
	if seen.raised then return "raised: " .. seen.raised end
	if not seen.ran then return "did not run" end
	if seen.early then return "ran inside the call" end
	return fmt("%d OnUpdate(s) and %.3f s later", seen.frames, seen.elapsed)
end

local function delays(id, seconds)
	return function()
		if not hasTimer("After") then return set(id, nil, "no C_Timer.After") end
		local list = { { "After", delayed(C_Timer.After, seconds) } }
		if hasTimer("NewTimer") then list[2] = { "NewTimer", delayed(C_Timer.NewTimer, seconds) } end
		return function()
			local ok, out = true, {}
			for _, item in ipairs(list) do
				local seen = item[2]
				ok = ok and seen.ran and not seen.early and not seen.raised
				out[#out + 1] = item[1] .. ": " .. said(seen)
			end
			set(id, ok and true or false, table.concat(out, "; "))
		end
	end
end

check(client, "zero", delays("zero", 0))

-- WoW Forever raises (docs/adr/0005): that is why the module Timers gives the client 0 instead.
check(client, "negative", function()
	if not hasTimer("After") then return set("negative", nil, "no C_Timer.After") end
	local all, out = true, {}
	for _, name in ipairs({ "After", "NewTimer" }) do
		if hasTimer(name) then
			local accepted, err = pcall(C_Timer[name], -1, function() end)
			all = all and not accepted
			out[#out + 1] = name .. ": " .. (accepted and "accepted" or "raised: " .. ns.scrub(err))
		end
	end
	set("negative", all, table.concat(out, "; "))
end)


-- Late in the run: the stall would distort the times of the others.
check(client, "behind", function()
	if not (hasTimer("NewTicker") and hasTimer("After")) then return set("behind", nil, "no C_Timer.NewTicker") end
	local from, perFrame, passes, early, handle = 0, {}, 0, 0, nil
	ns.later(SECONDS - 1, function()
		from = frames
		handle = C_Timer.NewTicker(0.1, function()
			local at = frames - from
			perFrame[at] = (perFrame[at] or 0) + 1
			passes = passes + 1
			if at <= 2 then early = early + 1 end
		end)
		busy(STALL)
	end)
	return function()
		pcall(function() handle:Cancel() end)
		local most = 0
		for _, n in pairs(perFrame) do most = math.max(most, n) end
		if passes == 0 then return set("behind", false, "it never ran") end
		set("behind", most <= 1, fmt("after a stall of %d ms: %d pass(es) in the first two OnUpdates, at most %d in one; %d in all",
			STALL, early, most, passes))
	end
end)

check(client, "gettime", function()
	local before = GetTime()
	busy(20)
	local after = GetTime()
	set("gettime", before == after, fmt("changed by %.3f s around 20 ms of work", after - before))
end)

check(client, "xpcall", function()
	local n, first, third
	local ok = xpcall(function(...)
		n = select("#", ...)
		first, third = ..., select(3, ...)
	end, function(err) return err end, "a", nil, "c")
	set("xpcall", ok and n == 3 and first == "a" and third == "c", fmt("%s of 3 arguments arrived", tostring(n)))
end)

check(client, "profile", function()
	if type(debugprofilestop) ~= "function" then return set("profile", nil, "missing") end
	local before = debugprofilestop()
	busy(5)
	local took = debugprofilestop() - before
	set("profile", took > 0, fmt("present, %.1f ms around 5 ms of work", took))
end)

check(client, "secret", function()
	if type(issecretvalue) ~= "function" then return set("secret", true, "missing") end
	local plain = issecretvalue("x")
	local lockdown = InCombatLockdown and issecretvalue((InCombatLockdown()))
	set("secret", not plain, "present; a plain text: " .. tostring(plain) .. "; InCombatLockdown's answer: " .. tostring(lockdown))
end)

check(client, "errorhandler", function()
	if type(geterrorhandler) ~= "function" then return set("errorhandler", false, "missing") end
	local handler = geterrorhandler()
	set("errorhandler", type(handler) == "function", "present, gives a " .. type(handler))
end)

check(client, "lockdown", function()
	local other = type(C_RestrictedActions) == "table" and type(C_RestrictedActions.InCombatLockdown) or "missing"
	local answer = "-"
	if type(InCombatLockdown) == "function" then answer = tostring(InCombatLockdown()) end
	set("lockdown", type(InCombatLockdown) == "function",
		"global: " .. type(InCombatLockdown) .. ", answers " .. answer .. " now; in C_RestrictedActions: " .. other)
end)

local function registration(id, event, judge)
	local frame = CreateFrame("Frame")
	local ok, answer = pcall(frame.RegisterEvent, frame, event)
	pcall(frame.UnregisterAllEvents, frame)
	set(id, judge(ok, answer), ok and "answered " .. tostring(answer) or "raised an error")
end

check(client, "register", function()
	registration("register", "PLAYER_REGEN_ENABLED", function(ok, answer) return ok and answer == true end)
end)

check(client, "unknownevent", function()
	registration("unknownevent", "AZEROTHLIBTEST_NO_SUCH_EVENT", function(ok, answer) return not ok or answer == false end)
end)

---------------------------------------------------------------------------------------------------------------------
-- Bus
---------------------------------------------------------------------------------------------------------------------
local function newBus(opts)
	opts = opts or {}
	opts.quietErrors = true
	return LibStub("AzerothLib-Bus-1.0"):New("AzerothLibTest check", opts)
end

check(client, "busorder", function()
	local bus, got = newBus(), {}
	bus:On("E", function(a, b) got[#got + 1] = "1" .. a .. b end)
	bus:On("E", function(a, b) got[#got + 1] = "2" .. a .. b end)
	local ran = bus:Emit("E", "a", "b")
	set("busorder", ran == 2 and table.concat(got, " ") == "1ab 2ab", ran .. " ran: " .. table.concat(got, " "))
end)

check(client, "buserror", function()
	local bus, after = newBus(), false
	bus:On("E", function() error("expected by the test") end)
	bus:On("E", function() after = true end)
	local ran = bus:Emit("E")
	set("buserror", after and ran == 1 and bus.errorCount == 1,
		fmt("%d ran without error, %d error(s) kept", ran, bus.errorCount))
end)

check(client, "busoff", function()
	local bus, n, owner = newBus(), 0, {}
	local function count() n = n + 1 end
	local function late() n = n + 100 end
	bus:On("E", function() bus:Off("E", late) end)
	bus:On("E", late)
	bus:On("E", count, owner)
	bus:Emit("E")
	local off = bus:OffOwner(owner)
	bus:Emit("E")
	set("busoff", n == 1 and off == 1 and bus:Count("E") == 1, fmt("count %d, %d removed by owner", n, off))
end)

check(client, "buspaced", function()
	local bus, seen = newBus(), {}
	local function listener() seen[#seen + 1] = bus:Emitting("E") and "in" or "out" end
	bus:On("E", listener, 1)
	bus:On("E", listener, 2)
	bus:EmitPaced(function() seen[#seen + 1] = bus:Emitting("E") and "in" or "pause" end, "E")
	seen[#seen + 1] = bus:Emitting("E") and "in" or "out"
	local text = table.concat(seen, " ")
	set("buspaced", text == "in pause in out", text)
end)

check(client, "busoptions", function()
	local bus = newBus({ passEvent = true, events = { E = true }, accept = function(_, x) return x ~= "no" end })
	local got = {}
	bus:On("E", function(event, x) got[#got + 1] = event .. x end)
	bus:Emit("E", "yes")
	bus:Emit("E", "no")
	bus:Emit("OTHER")
	local text = table.concat(got, " ")
	set("busoptions", text == "Eyes" and bus.errorCount == 1, fmt("got %s, %d unknown event(s)", text, bus.errorCount))
end)

check(client, "busmeasure", function()
	if type(debugprofilestop) ~= "function" then return set("busmeasure", nil, "no debugprofilestop") end
	local took
	local bus = newBus({ onMeasure = function(ms) took = ms end })
	bus:On("E", function() busy(2) end)
	bus:Emit("E")
	set("busmeasure", took ~= nil and took > 0, took and fmt("%.1f ms", took) or "not called")
end)

---------------------------------------------------------------------------------------------------------------------
-- Timers
---------------------------------------------------------------------------------------------------------------------
local function newTimers()
	return LibStub("AzerothLib-Timers-1.0"):New("AzerothLibTest check", { quietErrors = true })
end

-- A client with no timers is a "not run" for every one of them.
local function timer(id, fn)
	check(client, id, function()
		local timers = newTimers()
		local conclude = fn(timers)
		if conclude then return conclude end
		set(id, nil, "Timers returned nil: the client has no timers")
	end)
end

timer("tafter", function(timers)
	local runs, at, elapsed = 0, GetTime(), nil
	if not timers:After(0.5, function() runs, elapsed = runs + 1, GetTime() - at end) then return end
	return function()
		set("tafter", runs == 1 and elapsed > 0.45, elapsed and fmt("%d run(s), after %.3f s", runs, elapsed) or "did not run")
	end
end)

timer("tcancel", function(timers)
	local ran = false
	local handle = timers:After(0.3, function() ran = true end)
	if not handle then return end
	local cancelled = handle:Cancel()
	return function()
		set("tcancel", cancelled and not ran, fmt("Cancel: %s, ran: %s", tostring(cancelled), tostring(ran)))
	end
end)

timer("tkey", function(timers)
	local got = {}
	if not timers:After(0.3, function() got[#got + 1] = "older" end, "k") then return end
	timers:After(0.3, function() got[#got + 1] = "newer" end, "k")
	return function() set("tkey", table.concat(got, " ") == "newer", "ran: " .. table.concat(got, " ")) end
end)

timer("twithin", function(timers)
	local which, at, elapsed = nil, GetTime(), nil
	if not timers:Within(0.5, function() which = "older" end, "w") then return end
	timers:Within(2.5, function() which, elapsed = "newest", GetTime() - at end, "w")
	return function()
		set("twithin", which == "newest" and elapsed < 1.5,
			elapsed and fmt("the newest ran after %.3f s", elapsed) or "ran: " .. tostring(which))
	end
end)

timer("tevery", function(timers)
	local passes, handle = 0, nil
	handle = timers:Every(0.2, function()
		passes = passes + 1
		if passes == 3 then handle:Cancel() end
	end)
	if not handle then return end
	return function() set("tevery", passes == 3, fmt("%d passes, cancelled at the third", passes)) end
end)

timer("terror", function(timers)
	local passes = 0
	local handle = timers:Every(0.2, function()
		passes = passes + 1
		if passes == 1 then error("expected by the test") end
	end)
	if not handle then return end
	return function()
		handle:Cancel()
		set("terror", passes > 1 and timers.errorCount == 1, fmt("%d passes, %d error(s) kept", passes, timers.errorCount))
	end
end)

timer("tzero", function(timers)
	local inside, runs, early = true, 0, false
	local function fn() runs, early = runs + 1, early or inside end
	if not timers:After(0, fn) then return end
	timers:After(-5, fn)
	inside = false
	return function() set("tzero", runs == 2 and not early, fmt("%d of 2 ran, inside the call: %s", runs, tostring(early))) end
end)

check(client, "tcombat", function()
	if InCombatLockdown and InCombatLockdown() then return set("tcombat", nil, "you are in combat") end
	local ran = false
	local handle = newTimers():AfterCombat(function() ran = true end)
	set("tcombat", handle ~= nil and ran, ran and "ran at once" or "did not run")
end)

---------------------------------------------------------------------------------------------------------------------
-- Comm, without sending
---------------------------------------------------------------------------------------------------------------------
local SELF = "AzLibTestSelf"

check(client, "cprefix", function()
	if not (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) then
		return set("cprefix", false, "no C_ChatInfo.RegisterAddonMessagePrefix")
	end
	local answer = C_ChatInfo.RegisterAddonMessagePrefix("AzLibTestRaw")
	set("cprefix", answer ~= false, "answered " .. tostring(answer))
end)

check(client, "cregister", function()
	local Comm = LibStub("AzerothLib-Comm-1.0")
	Comm:Unregister(SELF)
	local first = Comm:Register(SELF, function() end)
	local _, again = Comm:Register(SELF, function() end)
	local _, long = Comm:Register("AzLibTest-too-long", function() end)
	Comm:Unregister(SELF)
	set("cregister", first == true and again == "taken" and long == "prefix",
		fmt("%s, %s, %s", tostring(first), tostring(again), tostring(long)))
end)

-- Cuts the texts and hands the pieces to the receiving part of the library: nothing goes to the client.
local function loopback(id, texts)
	local Comm = LibStub("AzerothLib-Comm-1.0")
	local got = {}
	Comm:Unregister(SELF)
	if not Comm:Register(SELF, function(text) got[#got + 1] = text end) then return set(id, nil, "no prefix") end
	local limit, pieces, whole, fits = 255 - #SELF, 0, 0, true
	for i, text in ipairs(texts) do
		for _, piece in ipairs(Comm.Frame(text, limit)) do
			pieces = pieces + 1
			fits = fits and #piece <= limit
			Comm._OnMessage(SELF, piece, "GUILD", "Loopback")
		end
		if got[i] == text then whole = whole + 1 end
	end
	Comm:Unregister(SELF)
	set(id, fits and whole == #texts, fmt("%d of %d whole, %d piece(s) of at most %d bytes", whole, #texts, pieces, limit))
end

check(client, "cframe", function()
	loopback("cframe", { ns.body(ns.KB, 1), ns.body(5 * ns.KB, 2), ns.body(20 * ns.KB, 3) })
end)

check(client, "cescape", function()
	loopback("cescape", { "\001short", "\004" .. ns.body(600, 4) })
end)

---------------------------------------------------------------------------------------------------------------------
-- Running them
---------------------------------------------------------------------------------------------------------------------
local ticking

-- Runs every check; onDone() when those that wait have ended.
function ns.runChecks(onDone)
	if ns.checking then return false end
	ns.checking, ns.results, frames = true, {}, 0
	ticking = ticking or CreateFrame("Frame")
	ticking:SetScript("OnUpdate", function() frames = frames + 1 end)
	local waiting = {}
	for _, item in ipairs(client) do
		local ok, conclude = pcall(item.fn)
		if not ok then set(item.id, false, "raised: " .. ns.scrub(conclude))
		elseif conclude then waiting[#waiting + 1] = { id = item.id, fn = conclude } end
	end
	local function finish()
		for _, item in ipairs(waiting) do
			local ok, err = pcall(item.fn)
			if not ok then set(item.id, false, "raised: " .. ns.scrub(err)) end
		end
		ticking:SetScript("OnUpdate", nil)
		ns.checking = false
		if onDone then onDone() end
	end
	if hasTimer("After") then ns.later(SECONDS, finish) else finish() end
	return true
end
