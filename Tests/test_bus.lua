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

it("a newer version serves the buses already made", function()
	local bus, n = newBus(), 0
	bus:On("E", function() n = n + 1 end)
	local old = bus.Emit
	load(FILE, 2)
	eq(bus.Emit ~= old, true)
	eq(bus:Emit("E"), 1)
	eq(n, 1)
end)
