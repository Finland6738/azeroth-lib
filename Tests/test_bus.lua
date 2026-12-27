local FILE = "AzerothLib-Bus-1.0/AzerothLib-Bus-1.0.lua"

local function newBus(opts)
	load(FILE)
	return LibStub("AzerothLib-Bus-1.0"):New("Test", opts)
end

it("delivers the arguments in the order of registering", function()
	local bus, seen = newBus(), {}
	bus:On("E", function(a, b, c) seen[#seen + 1] = "1" .. tostring(a) .. tostring(b) .. c end)
	bus:On("E", function(a) seen[#seen + 1] = "2" .. tostring(a) end)
	eq(bus:Emit("E", nil, false, "x"), 2)
	eq(table.concat(seen, " "), "1nilfalsex 2nil")
	eq(bus:Emit("OTHER"), 0)
end)

it("refuses bad arguments and a second registration of the same listener", function()
	local bus, fn = newBus(), function() end
	eq(bus:On(nil, fn), false)
	eq(bus:On("E", "fn"), false)
	eq(bus:On("E", fn), true)
	eq(bus:On("E", fn), false)
	eq(bus:On("E", fn, "owner"), true)
	eq(bus:Count("E"), 2)
end)

it("keeps two buses apart", function()
	local a = newBus()
	local b, n = LibStub("AzerothLib-Bus-1.0"):New("Other"), 0
	a:On("E", function() n = n + 1 end)
	eq(b:Emit("E"), 0)
	eq(n, 0)
end)

it("does not run a listener removed during the delivery, and runs one added during it from the next", function()
	local bus, seen = newBus(), {}
	local function second() seen[#seen + 1] = "second" end
	local function late() seen[#seen + 1] = "late" end
	bus:On("E", function()
		seen[#seen + 1] = "first"
		bus:Off("E", second)
		bus:On("E", late)
	end)
	bus:On("E", second)
	bus:On("E", function() seen[#seen + 1] = "third" end)
	bus:Emit("E")
	eq(table.concat(seen, " "), "first third")
	bus:Emit("E")
	eq(table.concat(seen, " "), "first third first third late")
end)

it("removes everything of an owner and keeps no empty event", function()
	local bus, owner = newBus(), {}
	bus:On("A", function() end, owner)
	bus:On("B", function() end, owner)
	bus:On("B", function() end)
	eq(bus:OffOwner(owner), 2)
	eq(bus.listeners.A, nil)
	eq(bus:Count("B"), 1)
	eq(bus:OffOwner(nil), 0, "nil must not remove the listeners without an owner")
	eq(bus:Count("B"), 1)
end)

it("goes on after an error, reports each text once and keeps the last ten", function()
	local told = {}
	local bus, ran = newBus({ onError = function(err, event) told[#told + 1] = event end }), 0
	bus:On("E", function() error("boom", 0) end)
	bus:On("E", function() ran = ran + 1 end)
	for _ = 1, 12 do eq(bus:Emit("E"), 1) end
	eq(ran, 12)
	eq(bus.errorCount, 12)
	eq(#bus.errors, 10)
	eq(bus.errors[1].event .. bus.errors[1].message, "Eboom")
	eq(#told, 12)
	eq(#Client.errors, 1)
	Client.errors = {}
end)

it("names the right event after a nested delivery", function()
	local bus = newBus()
	bus:On("INNER", function() end)
	bus:On("OUTER", function() bus:Emit("INNER") error("late", 0) end)
	bus:Emit("OUTER")
	eq(bus.errors[1].event, "OUTER")
	Client.errors = {}
end)

it("survives a broken onError and cleanError", function()
	local bus = newBus({ onError = function() error("worse") end, cleanError = function() error("worst") end })
	bus:On("E", function() error("boom", 0) end)
	bus:Emit("E")
	eq(bus.errors[1].message, "boom")
	Client.errors = {}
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
		local bus = i == 1 and newBus({ onError = function(err) got[#got + 1] = err end }) or newBus({ cleanError = clean[i] })
		bus:On("E", function() error(secret, 0) end)
		eq(bus:Emit("E"), 0, i)
		eq(bus:Emit("E"), 0, i)
		eq(bus.errorCount, 2, i)
		eq(bus.errors[1].message, "<secret>", i)
		eq(bus.errors[2].message, "<secret>", i)
		eq(#Client.errors, 1, "the game gets it once")
		eq(Client.errors[1], realTostring(secret), "and it is the error itself")
		Client.errors = {}
	end
	eq(#got, 2)
	eq(rawequal(got[1], secret), true)
end)

it("passes the event with passEvent and asks accept first", function()
	local open, got = true, nil
	local bus = newBus({ passEvent = true, accept = function(_, v) return open and v ~= "secret" end })
	bus:On("E", function(event, v) got = event .. v end)
	bus:Emit("E", "secret")
	eq(got, nil)
	bus:Emit("E", "1")
	eq(got, "E1")
	open = false
	eq(bus:Emit("E", "2"), 0)
end)

it("quietErrors keeps the errors away from the game, not from the addon", function()
	local told = 0
	local bus = newBus({ quietErrors = true, onError = function() told = told + 1 end })
	bus:On("E", function() error("boom", 0) end)
	eq(bus:Emit("E"), 0)
	eq(#Client.errors, 0)
	eq(told, 1)
	eq(bus.errors[1].message, "boom")
end)

it("says which events are being delivered, through nested ones", function()
	local bus, seen = newBus(), {}
	local function look() seen[#seen + 1] = (bus:Emitting("OUTER") and "o" or "-") .. (bus:Emitting("INNER") and "i" or "-") end
	bus:On("INNER", look)
	bus:On("INNER", function() error("boom", 0) end)
	bus:On("OUTER", function() look() bus:Emit("INNER") look() end)
	look()
	bus:Emit("OUTER")
	look()
	bus:Emit("INNER")
	look()
	eq(table.concat(seen, " "), "-- o- oi o- -- -i --")
	eq(bus:Emitting(nil), false)
	Client.errors = {}
end)

it("an event emitted inside itself is being delivered until the outer one ends", function()
	local bus, depth, after = newBus(), 0, nil
	bus:On("E", function()
		depth = depth + 1
		if depth < 3 then bus:Emit("E") end
		if depth == 3 and after == nil then after = bus:Emitting("E") end
	end)
	bus:On("E", function() after = after and bus:Emitting("E") end)
	bus:Emit("E")
	eq(after, true)
	eq(bus:Emitting("E"), false)
end)

-- A delivery in slices: every call of the result runs one slice and returns true while there is more. `result` is what
-- EmitPaced returned.
local function paced(bus, ...)
	local job, args, n = nil, { ... }, select("#", ...)
	local slices = { step = function(self)
		local ok, result = coroutine.resume(job)
		assert(ok, result)
		if coroutine.status(job) == "dead" then self.result = result return false end
		return true
	end }
	job = coroutine.create(function() return bus:EmitPaced(coroutine.yield, unpack(args, 1, n)) end)
	return slices
end

it("EmitPaced pauses between two listeners only", function()
	local bus, seen = newBus(), {}
	for i = 1, 3 do bus:On("E", function(a, b) seen[#seen + 1] = i .. tostring(a) .. b end) end
	eq(bus:EmitPaced(function(...) seen[#seen + 1] = "pause" .. select("#", ...) end, "E", nil, "x"), 3)
	eq(table.concat(seen, " "), "1nilx pause0 2nilx pause0 3nilx")
	local pauses = 0
	local function pause() pauses = pauses + 1 end
	bus:On("ONE", function() end)
	eq(bus:EmitPaced(pause, "ONE"), 1)
	eq(bus:EmitPaced(pause, "NOBODY"), 0)
	eq(pauses, 0)
	eq(bus:EmitPaced(nil, "E", 1, "y"), 3, "without a function it is Emit")
end)

it("EmitPaced follows passEvent, and asks accept once", function()
	local asked, got = 0, {}
	local bus = newBus({ passEvent = true, accept = function(_, v) asked = asked + 1 return v ~= "no" end })
	bus:On("E", function(event, v) got[#got + 1] = event .. v end)
	bus:On("E", function(event, v) got[#got + 1] = event .. v end)
	eq(bus:EmitPaced(function() end, "E", "1"), 2)
	eq(asked, 1)
	eq(bus:EmitPaced(function() end, "E", "no"), 0)
	eq(table.concat(got, " "), "E1 E1")
end)

it("an error in a slice stops neither the others nor the pauses", function()
	local bus, ran = newBus(), 0
	bus:On("E", function() error("boom", 0) end)
	bus:On("E", function() ran = ran + 1 end)
	local job = paced(bus, "E")
	eq(job:step(), true)
	eq(bus.errors[1].event .. bus.errors[1].message, "Eboom")
	eq(job:step(), false)
	eq(job.result, 1)
	eq(ran, 1)
	Client.errors = {}
end)

it("a listener removed in a pause does not run, one added in it runs from the next Emit", function()
	local bus, seen = newBus(), {}
	local function listener(name) return function() seen[#seen + 1] = name end end
	local b, c, d, late = listener("b"), listener("c"), listener("d"), listener("late")
	bus:On("E", listener("a"))
	bus:On("E", b)
	bus:On("E", c)
	bus:On("E", d)
	local job = paced(bus, "E")
	job:step()
	bus:Off("E", b)
	bus:Off("E", c)
	bus:On("E", c)     -- registered again: a new listener
	bus:On("E", late)
	eq(job:step(), false, "b and c are gone, so no other pause before d")
	eq(table.concat(seen, " "), "a d")
	eq(job.result, 2)
	bus:Emit("E")
	eq(table.concat(seen, " "), "a d a d c late")
end)

it("a listener may remove and add listeners in a delivery in slices", function()
	local bus, seen, pauses = newBus(), {}, 0
	local function last() seen[#seen + 1] = "last" end
	bus:On("E", function()
		seen[#seen + 1] = "first"
		bus:Off("E", last)
		bus:On("E", function() seen[#seen + 1] = "late" end)
	end)
	bus:On("E", last)
	eq(bus:EmitPaced(function() pauses = pauses + 1 end, "E"), 1)
	eq(table.concat(seen, " "), "first")
	eq(pauses, 0)
end)

it("a second Emit in a pause reaches everybody at once, then the first goes on with its own arguments", function()
	local bus, seen = newBus(), {}
	for i = 1, 3 do bus:On("E", function(v) seen[#seen + 1] = i .. v end) end
	local job = paced(bus, "E", "old")
	job:step()
	eq(bus:Emit("E", "new"), 3)
	eq(job:step(), true)
	eq(job:step(), false)
	eq(job.result, 3)
	eq(table.concat(seen, " "), "1old 1new 2new 3new 2old 3old")
end)

it("two deliveries in slices of the same event do not disturb each other", function()
	local bus, seen = newBus(), {}
	for i = 1, 2 do bus:On("E", function(v) seen[#seen + 1] = i .. v end) end
	local a, b = paced(bus, "E", "a"), paced(bus, "E", "b")
	a:step() b:step() a:step() b:step()
	eq(table.concat(seen, " "), "1a 1b 2a 2b")
	eq(a.result + b.result, 4)
	eq(bus:Emitting("E"), false)
end)

it("in a pause nothing is being delivered, wherever the delivery goes on", function()
	local bus, seen = newBus(), {}
	local function look() seen[#seen + 1] = (bus:Emitting("SLICED") and "s" or "-") .. (bus:Emitting("OTHER") and "o" or "-") end
	bus:On("SLICED", look)
	bus:On("SLICED", function() look() error("boom", 0) end)
	bus:On("SLICED", function() look() end)
	local job = paced(bus, "SLICED")
	job:step()
	look()
	bus:On("OTHER", function() job:step() look() error("late", 0) end)   -- the job goes on inside another delivery
	bus:Emit("OTHER")
	look()
	eq(table.concat(seen, " "), "s- -- so -o --")
	eq(bus.errors[1].event .. " " .. bus.errors[2].event, "SLICED OTHER")
	Client.errors = {}
	-- the job is dropped here with one listener to go: nothing stays behind
	eq(bus:Emitting("SLICED"), false)
	eq(bus:Emit("SLICED"), 2)
	Client.errors = {}
end)

it("an error of the pause reaches the caller and leaves the bus in order", function()
	local bus = newBus()
	bus:On("E", function() end)
	bus:On("E", function() end)
	eq(pcall(bus.EmitPaced, bus, function() error("stop", 0) end, "E"), false)
	eq(bus:Emitting("E"), false)
	eq(bus.errorCount, 0)
	eq(bus:Emit("E"), 2)
end)

-- A clock that only the listeners move.
local function clock()
	local now = 0
	getfenv(LibStub.GetLibrary).debugprofilestop = function() return now end
	return function(ms) now = now + ms end
end

it("onMeasure gets the time of each listener, also of one that raises, with what it emits inside", function()
	local work, seen, owner = clock(), {}, {}
	local bus = newBus({ onMeasure = function(ms, event, fn, who)
		seen[#seen + 1] = event .. ms .. type(fn) .. (who == owner and "+" or "")
	end })
	bus:On("INNER", function() work(5) end)
	bus:On("E", function(a, b) work(a + b) bus:Emit("INNER") end, owner)
	bus:On("E", function() work(2) error("boom", 0) end)
	eq(bus:Emit("E", 1, 2), 1)
	eq(table.concat(seen, " "), "INNER5function E8function+ E2function")
	Client.errors = {}
end)

it("onMeasure does not count the pauses", function()
	local work, seen = clock(), {}
	local bus = newBus({ passEvent = true, onMeasure = function(ms) seen[#seen + 1] = ms end })
	bus:On("E", function(event) eq(event, "E") work(1) end)
	bus:On("E", function() work(2) end)
	eq(bus:EmitPaced(function() work(100) end, "E"), 2)
	eq(table.concat(seen, " "), "1 2")
end)

it("a client without a clock and a broken onMeasure stop nobody", function()
	local measured = 0
	local bus = newBus({ onMeasure = function() measured = measured + 1 error("worse") end })
	bus:On("E", function() end)
	eq(bus:Emit("E"), 1)
	eq(measured, 0)
	clock()
	eq(bus:Emit("E"), 1)
	eq(measured, 1)
	eq(bus.errorCount, 0)
end)

it("an event out of the list is recorded and delivered", function()
	local told = {}
	local bus, ran = newBus({ events = { KNOWN = true }, onError = function(err, event) told[#told + 1] = event .. ": " .. err end }), 0
	local function fn() ran = ran + 1 end
	eq(bus:On("KNOWN", fn), true)
	eq(bus:Emit("KNOWN"), 1)
	eq(bus.errorCount, 0)
	eq(bus:On("KNWON", fn), true)
	eq(bus:Emit("KNWON"), 1)
	eq(bus:EmitPaced(function() end, "KNWON"), 1)
	eq(bus:Emit("NOBODY"), 0, "checked without listeners too")
	eq(ran, 3)
	eq(table.concat(told, "; "), "KNWON: On of an unknown event: KNWON; KNWON: Emit of an unknown event: KNWON; "
		.. "KNWON: Emit of an unknown event: KNWON; NOBODY: Emit of an unknown event: NOBODY")
	eq(#Client.errors, 3, "each text once")
	Client.errors = {}
	eq(bus:On("BAD", nil), false)
	eq(bus:Emit(nil), 0)
	eq(bus.errors[5].message, "Emit of an unknown event: nil")
	Client.errors = {}
end)

it("names the unknown event, not the one whose listener emits it", function()
	local bus = newBus({ events = { E = true }, quietErrors = true })
	bus:On("E", function() bus:Emit("TYPO") end)
	eq(bus:Emit("E"), 1)
	eq(bus.errors[1].event, "TYPO")
end)

it("Emit creates no table, nested and in slices too", function()
	-- the xpcall of the mock client makes tables: this one only passes the arguments on, as the client does
	getfenv(LibStub.GetLibrary).xpcall = function(fn, _, ...) return true, fn(...) end
	local bus, n = newBus(), 0
	local function pause() end
	bus:On("INNER", function(a) n = n + a end)
	bus:On("OUTER", function(a, b) bus:Emit("INNER", a + b) end)
	bus:On("OUTER", function(a) n = n + a end)
	local function round()
		for _ = 1, 200 do
			bus:Emit("OUTER", 1, 2)
			bus:EmitPaced(pause, "OUTER", 1, 2)
			bus:Emit("NOBODY", 1)
		end
	end
	-- Declared before the first round: a local declared between the two rounds makes the second run one slot higher in the stack of Lua.
	-- When the tests before have left that stack just full, it grows for this one slot, and about 1.6 KB are counted against Emit.
	local before, after
	collectgarbage("collect")
	collectgarbage("stop")
	round()   -- the stack grows here if it has to: after the collection, which may have made it smaller
	before = collectgarbage("count")
	round()
	after = collectgarbage("count")
	collectgarbage("restart")
	eq(after - before, 0, "KB")
	eq(n, 2 * 200 * 2 * 4)
end)

it("a newer version serves the buses already made", function()
	local bus, n = newBus(), 0
	bus:On("E", function() n = n + 1 end)
	local old = bus.Emit
	load(FILE, 99)
	eq(bus.Emit ~= old, true)
	eq(bus:Emit("E"), 1)
	eq(n, 1)
end)

-- The fields of a bus before EmitPaced, Emitting and the options that came with them.
local FIRST = { "name", "listeners", "errors", "errorCount", "reported", "reportedCount", "emitting", "passEvent", "accept",
	"onError", "cleanError", "trap" }

it("a newer version serves the buses made before the new fields existed", function()
	local bus, seen, first = newBus(), {}, {}
	for _, name in ipairs(FIRST) do first[name] = true end
	for name in pairs(bus) do if not first[name] then bus[name] = nil end end
	local prototype = LibStub("AzerothLib-Bus-1.0").prototype
	prototype.EmitPaced, prototype.Emitting = nil, nil
	eq(bus.EmitPaced, nil)

	bus:On("INNER", function() seen[#seen + 1] = bus:Emitting("OUTER") and "in" or "out" end)
	bus:On("OUTER", function() bus:Emit("INNER") error("boom", 0) end)
	bus:On("OUTER", function() bus:Emit("INNER") end)
	load(FILE, 99)
	eq(bus:Emit("OUTER"), 1)
	eq(bus:EmitPaced(function() bus:Emit("INNER") end, "OUTER"), 1)
	eq(table.concat(seen, " "), "in in in out in")
	eq(bus:Emitting("OUTER"), false)
	eq(bus.errorCount, 2)
	eq(#Client.errors, 1)
	Client.errors = {}
end)

it("a newer version may load in the middle of a delivery", function()
	local bus, seen = newBus(), {}
	bus:On("E", function(v) seen[#seen + 1] = "1" .. v end)
	bus:On("E", function(v) seen[#seen + 1] = "2" .. v end)
	bus:On("LOAD", function()
		load(FILE, 100)
		bus:Emit("E", "nested")
		seen[#seen + 1] = tostring(bus:Emitting("LOAD"))
	end)
	local job = paced(bus, "E", "sliced")
	job:step()
	load(FILE, 99)
	eq(bus:Emit("LOAD"), 1)
	job:step()
	eq(job.result, 2)
	eq(table.concat(seen, " "), "1sliced 1nested 2nested true 2sliced")
	eq(bus:Emitting("LOAD") or bus:Emitting("E"), false)
end)

it("an unknown event is told apart from the error of a listener by a field, not by its text", function()
	local bus = newBus({ events = { E = true }, quietErrors = true })
	bus:On("E", function() error("Emit of an unknown event: E", 0) end)
	bus:Emit("E")
	bus:Emit("TYPO")
	bus:On("TYPO", function() end)
	bus:EmitPaced(function() end, "TYPO")
	eq(#bus.errors, 4)
	eq(bus.errors[1].kind, nil, "the error of a listener")
	for i = 2, 4 do
		eq(bus.errors[i].kind, "unknown")
		eq(bus.errors[i].event, "TYPO")
	end
end)
