local FILE = "AzerothLib-Comm-1.0/AzerothLib-Comm-1.0.lua"
local P = "AzTest"

-- Comm with the prefix registered; `got` collects "dist sender text".
local function newComm(opts)
	load(FILE)
	local Comm, got = LibStub("AzerothLib-Comm-1.0"), {}
	eq(Comm:Register(P, function(text, dist, sender) got[#got + 1] = { text = text, dist = dist, sender = sender } end, opts), true)
	return Comm, got
end

local function long(letter, n) return (letter:rep(n or 3000)) end
local function size(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local function texts(got)
	local out = {}
	for i, m in ipairs(got) do out[i] = m.text:sub(1, 1) .. #m.text end
	return table.concat(out, " ")
end

it("cuts and joins texts of every length near the limits", function()
	local Comm, got = newComm()
	for _, n in ipairs({ 0, 1, 247, 248, 249, 250, 496, 497, 498, 745 }) do
		for _, head in ipairs({ "x", "\001", "\004", "\009" }) do
			local text = n == 0 and "" or head .. ("y"):rep(n - 1)
			for _, piece in ipairs(Comm.Frame(text, 249)) do
				eq(#piece <= 249, true, "length")
				Client.hear(P, piece, "GUILD", "Ann")
			end
			eq(got[#got].text, text, "length " .. n)
		end
	end
	eq(next(Comm.streams), nil)
end)

it("refuses bad registrations", function()
	local Comm = newComm()
	eq(select(2, Comm:Register(("p"):rep(17), print)), "prefix")
	eq(select(2, Comm:Register("Other")), "handler")
	eq(select(2, Comm:Register(P, print)), "taken")
	eq(pcall(Comm.Send, Comm, "Unknown", "x", "GUILD"), false)
end)

-- The defect this library exists for: shown with ChatThrottleLib used as the addons did, then gone with Send.
it("pieces of two priorities cross without lanes", function()
	local Comm, got = newComm()
	for _, m in ipairs({ { "BULK", "b" }, { "NORMAL", "n" } }) do
		for _, piece in ipairs(Comm.Frame(long(m[2], 6000), 249)) do
			ChatThrottleLib:SendAddonMessage(m[1], P, piece, "GUILD", nil, P .. "\tGUILD")
		end
	end
	Client.advance(60)
	local whole = 0
	for _, m in ipairs(got) do if m.text == long("b", 6000) or m.text == long("n", 6000) then whole = whole + 1 end end
	eq(whole < 2, true, "the test must show the defect")
end)

it("two long messages of two priorities both arrive, and a short one does not wait", function()
	local Comm, got = newComm()
	local results = {}
	local function done(r) results[#results + 1] = r end
	Comm:Send(P, long("b", 6000), "GUILD", nil, "BULK", done)
	Comm:Send(P, long("c", 6000), "GUILD", nil, "BULK", done)
	Comm:Send(P, long("a", 6000), "GUILD", nil, "ALERT", done)
	Comm:Send(P, "short", "GUILD", nil, "ALERT", done)
	eq(Comm:Stats(P).waiting, 2)
	Client.advance(120)
	eq(texts(got), "s5 b6000 a6000 c6000", "the highest priority leaves first when the lane is free")
	eq(table.concat(results, ","), "0,0,0,0")
	eq(next(Comm.lanes), nil, "no lane is kept")
	eq(Comm:Stats(P).crossed, 0)
end)

it("whisper targets have a lane each", function()
	local Comm = newComm()
	Comm:Send(P, long("a"), "WHISPER", "Ann", "BULK")
	Comm:Send(P, long("b"), "WHISPER", "Bob", "BULK")
	Comm:Send(P, long("c"), "WHISPER", "ann", "BULK")
	eq(Comm:Stats(P).waiting + Comm:Stats(P).waited, 2, "only the second one to Ann waits")
	Client.advance(60)
	eq(next(Comm.lanes), nil)
end)

it("many waiting messages leave without a deep recursion", function()
	local Comm, got = newComm()
	local real, free = ChatThrottleLib.SendAddonMessage, {}
	ChatThrottleLib.SendAddonMessage = function(_, _, _, _, _, _, _, fn) free[#free + 1] = fn end
	for _ = 1, 8000 do Comm:Send(P, long("x", 300), "GUILD") end
	ChatThrottleLib.SendAddonMessage = function(_, _, _, _, _, _, _, fn) fn(nil, true, 0) end
	for _, fn in ipairs(free) do fn(nil, true, 0) end
	eq(Comm:Stats(P).sent, 8000)
	eq(next(Comm.lanes), nil)
	ChatThrottleLib.SendAddonMessage = real
	eq(#got, 0)
end)

it("a refusal is told once, after all the pieces, and frees the lane", function()
	local Comm = newComm()
	local results = {}
	Client.answer = function(n) return n == 2 and 5 or 0 end
	Comm:Send(P, long("a", 1000), "GUILD", nil, "NORMAL", function(r) results[#results + 1] = r .. "@" .. Client.calls end)
	Client.advance(20)
	eq(table.concat(results, " "), "5@5")
	eq(next(Comm.lanes), nil)
	eq(Comm:Stats(P).refused, 1)
end)

it("answers when ChatThrottleLib is missing, raises or never answers", function()
	local Comm = newComm()
	local results = {}
	local function done(r) results[#results + 1] = tostring(r) end
	local real = ChatThrottleLib
	ChatThrottleLib = nil
	getfenv(real.OnUpdate).ChatThrottleLib = nil
	Comm:Send(P, long("a"), "GUILD", nil, "NORMAL", done)
	local fake = { SendAddonMessage = function() error("no", 0) end }
	getfenv(real.OnUpdate).ChatThrottleLib = fake
	Comm:Send(P, long("a"), "GUILD", nil, "NORMAL", done)
	local late = {}
	fake.SendAddonMessage = function(_, _, _, _, _, _, _, fn) late[#late + 1] = fn end
	Comm:Send(P, long("a"), "GUILD", nil, "NORMAL", done)
	getfenv(real.OnUpdate).ChatThrottleLib = real
	Client.advance(150)
	eq(table.concat(results, "|"), "nolib|error: no|stalled")
	for _, fn in ipairs(late) do fn(nil, true, 0) end
	eq(#results, 3, "a late answer is ignored")
	eq(next(Comm.lanes), nil)
end)

it("forgets a message that never ends, and the timer stops", function()
	local Comm, got = newComm({ timeout = 30 })
	Client.hear(P, "\001start", "GUILD", "Ann")
	Client.advance(20)
	Client.hear(P, "\002more", "GUILD", "Ann")
	Client.advance(20)
	eq(Comm:Stats(P).streams, 1, "a piece starts the wait again")
	Client.advance(40)
	eq(Comm:Stats(P).streams, 0)
	eq(Comm:Stats(P).expired, 1)
	Client.hear(P, "\003end", "GUILD", "Ann")
	eq(#got, 0)
	eq(Comm:Stats(P).orphans, 1)
	eq(#Client.timers, 0)
end)

it("stops at maxBytes and at maxStreams", function()
	local Comm, got = newComm({ maxBytes = 1000, maxStreams = 3 })
	Client.hear(P, "\001", "GUILD", "Eve")
	for _ = 1, 100 do Client.hear(P, "\002" .. long("x", 254), "GUILD", "Eve") end
	eq(Comm:Stats(P).oversize, 1)
	eq(Comm:Stats(P).streams, 0)
	for i = 1, 10 do
		Client.hear(P, "\001" .. i, "WHISPER", "Eve" .. i)
		Client.advance(0.1)
	end
	eq(Comm:Stats(P).streams, 3)
	eq(Comm:Stats(P).evicted, 7)
	Client.hear(P, "\003!", "WHISPER", "Eve10")
	eq(got[1].text, "10!")
end)

it("reads AceComm, and AceComm reads it", function()
	local Ace = loadAce()
	local Comm, got = newComm()
	local aceGot = {}
	Ace.RegisterComm({}, "AceOnly", function(_, text) aceGot[#aceGot + 1] = text end)
	Ace:SendCommMessage(P, long("a", 2000), "GUILD")
	eq(Comm:Register("ToAce", function() end), true)
	Client.advance(20)
	eq(texts(got), "a2000")
	eq(got[1].sender, "Me", "the sender is spelled as AceComm does")
	for _, piece in ipairs(Comm.Frame("\001" .. long("z", 1999), 249)) do Client.hear("AceOnly", piece, "GUILD", "Ann") end
	eq(aceGot[1], "\001" .. long("z", 1999))
end)

for _, aceFirst in ipairs({ true, false }) do
	it("leaves nothing in the spool of AceComm, loaded " .. (aceFirst and "before" or "after"), function()
		local Ace = aceFirst and loadAce()
		local Comm = newComm({ timeout = 30 })
		Ace = Ace or loadAce()
		Client.hear(P, "\001start", "GUILD", "Ann-Home")
		for _ = 1, 50 do Client.hear(P, "\002" .. long("x", 254), "GUILD", "Ann-Home") end
		local held = Ace.multipart_spool[P .. "\tGUILD\tAnn"]
		eq(held == nil or held == "start", true, "never more than the first piece")
		Client.advance(60)
		eq(size(Ace.multipart_spool), 0)
		eq(Comm:Stats(P).streams, 0)
	end)
end

it("leaves AceComm alone for a prefix registered there too, and for the prefixes of others", function()
	local Ace = loadAce()
	local _, got = newComm()
	local aceGot = 0
	Ace.RegisterComm({}, P, function() aceGot = aceGot + 1 end)
	Ace.RegisterComm({}, "Other", function() end)
	Client.hear("Other", "\001start", "GUILD", "Ann")
	Client.hear(P, "\001a", "GUILD", "Ann")
	Client.hear(P, "\003b", "GUILD", "Ann")
	eq(#got, 1)
	eq(aceGot, 1)
	eq(Ace.multipart_spool["Other\tGUILD\tAnn"], "start")
end)

it("drops secret values and ignores reserved control bytes", function()
	local Comm, got = newComm()
	local secret = "the secret"
	getfenv(Comm.Send).issecretvalue = function(v) return v == secret end
	Client.hear(P, secret, "GUILD", "Ann")
	Client.hear(P, "\007x", "GUILD", "Ann")
	eq(#got, 0)
end)

it("an error of the handler or of done reaches the game and blocks nothing", function()
	load(FILE)
	local Comm, n = LibStub("AzerothLib-Comm-1.0"), 0
	Comm:Register(P, function() n = n + 1 error("handler", 0) end)
	Comm:Send(P, long("a"), "GUILD", nil, "NORMAL", function() error("done", 0) end)
	Comm:Send(P, long("b"), "GUILD", nil, "BULK")
	Client.advance(60)
	eq(n, 2)
	eq(next(Comm.lanes), nil)
	eq(#Client.errors, 3)
	Client.errors = {}
end)

it("unregistering drops what was arriving and lets the prefix be registered again", function()
	local Comm, got = newComm()
	Client.hear(P, "\001a", "GUILD", "Ann")
	eq(Comm:Unregister(P), true)
	eq(next(Comm.streams), nil)
	Client.hear(P, "x", "GUILD", "Ann")
	eq(#got, 0)
	eq(Comm:Register(P, function() end), true)
end)

it("a newer version goes on with the messages on their way", function()
	local Comm, got = newComm()
	Client.hear(P, "\001from ", "GUILD", "Ann")
	local result
	Comm:Send(P, long("a", 6000), "GUILD", nil, "BULK")
	Comm:Send(P, long("b", 6000), "GUILD", nil, "ALERT", function(r) result = r end)
	load(FILE, 99)
	eq(LibStub("AzerothLib-Comm-1.0"), Comm)
	Client.hear(P, "\003Ann", "GUILD", "Ann")
	eq(got[1].text, "from Ann")
	Client.advance(60)
	eq(texts(got), "f8 a6000 b6000")
	eq(result, 0)
end)

---------------------------------------------------------------------------------------------------------------------
-- What waits can be cancelled or replaced
---------------------------------------------------------------------------------------------------------------------
-- A `done` that writes "name:result" in `log`.
local function into(log, name) return function(result) log[#log + 1] = name .. ":" .. tostring(result) end end

-- Sends a long message of `letter`, of `n` bytes.
local function sendLong(Comm, log, letter, prio, key, n)
	return Comm:Send(P, long(letter, n), "GUILD", nil, prio, into(log, letter), key)
end

-- No lane stays, and after the next sweep no timer either.
local function assertIdle(Comm)
	eq(next(Comm.lanes), nil, "a lane stayed")
	Client.advance(Comm.SWEEP + 1)
	eq(#Client.timers, 0, "a timer stayed")
end

it("cancels a message that waits, once, and the order of the others does not change", function()
	local Comm, got = newComm()
	local log = {}
	local a = sendLong(Comm, log, "a", "BULK")
	local b = sendLong(Comm, log, "b", "BULK")
	local c = sendLong(Comm, log, "c", "BULK")
	local d = sendLong(Comm, log, "d", "BULK")
	eq(Comm:Cancel(c), true)
	eq(table.concat(log, " "), "c:cancelled", "told at once")
	eq(Comm:Cancel(c), false, "a second time")
	eq(Comm:Cancel(a), false, "what is leaving is not taken back")
	eq(Comm:Stats(P).waiting, 2)
	Client.advance(60)
	eq(texts(got), "a3000 b3000 d3000")
	eq(table.concat(log, " "), "c:cancelled a:0 b:0 d:0")
	for _, handle in ipairs({ a, b, c, d }) do eq(Comm:Cancel(handle), false, "after the end") end
	eq(#log, 4)
	local stats = Comm:Stats(P)
	eq(stats.cancelled, 1)
	eq(stats.sent, 3)
	eq(stats.refused, 0)
	eq(stats.replaced, 0)
	assertIdle(Comm)
end)

it("gives a handle for a message of one piece too, which is always too late to cancel", function()
	local Comm, got = newComm()
	local log = {}
	local handle = Comm:Send(P, "short", "GUILD", nil, "NORMAL", into(log, "s"))
	eq(type(handle), "table")
	eq(Comm:Cancel(handle), false)
	eq(Comm:Cancel(nil), false)
	eq(Comm:Cancel({}), false)
	eq(Comm:Cancel("x"), false)
	Client.advance(2)
	eq(texts(got), "s5")
	eq(table.concat(log, " "), "s:0")
	eq(Comm:Stats(P).cancelled, 0)
end)

it("cancelling the only waiting message leaves no lane and no timer behind", function()
	local Comm, got = newComm()
	local log = {}
	sendLong(Comm, log, "a", "BULK")
	eq(Comm:Cancel(sendLong(Comm, log, "b", "BULK")), true)
	Client.advance(30)
	eq(texts(got), "a3000")
	assertIdle(Comm)
end)

it("a newer message of the same key and priority takes the place of the one that waits", function()
	local Comm, got = newComm()
	local log = {}
	sendLong(Comm, log, "a", "BULK", "k")       -- leaving: the one below does not touch it
	sendLong(Comm, log, "b", "BULK", "k")
	sendLong(Comm, log, "c", "BULK")
	sendLong(Comm, log, "d", "BULK", "other")
	local e = sendLong(Comm, log, "e", "BULK", "k")
	eq(table.concat(log, " "), "b:replaced")
	eq(type(e), "table")
	eq(Comm:Stats(P).waiting, 3)
	Client.advance(60)
	eq(texts(got), "a3000 e3000 c3000 d3000")
	eq(table.concat(log, " "), "b:replaced a:0 e:0 c:0 d:0")
	eq(Comm:Stats(P).replaced, 1)
	eq(Comm:Stats(P).sent, 4)
	eq(Comm:Stats(P).refused, 0)
	assertIdle(Comm)
end)

for _, case in ipairs({
	{ from = "BULK", to = "NORMAL", order = "a3000 n3000 x3000 b3000 c3000" },   -- behind n, a newcomer of NORMAL
	{ from = "NORMAL", to = "BULK", order = "a3000 n3000 b3000 x3000 c3000" },   -- behind b, a newcomer of BULK
}) do
	it("a replacement that goes from " .. case.from .. " to " .. case.to .. " goes where its priority puts it", function()
		local Comm, got = newComm()
		local log = {}
		sendLong(Comm, log, "a", "BULK")
		sendLong(Comm, log, "k", case.from, "k")
		sendLong(Comm, log, "n", "NORMAL")
		sendLong(Comm, log, "b", "BULK")
		sendLong(Comm, log, "x", case.to, "k")
		sendLong(Comm, log, "c", "BULK")
		Client.advance(90)
		eq(texts(got), case.order)
		eq(Comm:Stats(P).replaced, 1)
		assertIdle(Comm)
	end)
end

it("a key counts only with the same prefix, distribution and target", function()
	local Comm = newComm()
	eq(Comm:Register("Other", function() end), true)
	local log = {}
	local function send(prefix, dist, target, name, key)
		Comm:Send(prefix, long("x"), dist, target, "BULK", into(log, name), key)
	end
	for _, m in ipairs({ { P, "GUILD" }, { "Other", "GUILD" }, { P, "PARTY" }, { P, "WHISPER", "Ann" }, { P, "WHISPER", "Bob" } }) do
		send(m[1], m[2], m[3], "active")
		send(m[1], m[2], m[3], "plain")
		send(m[1], m[2], m[3], "keyed", "k")
	end
	eq(#log, 0, "none replaced another")
	send(P, "WHISPER", "ann", "newer", "k")   -- names do not differ by their case, as for the lanes
	eq(table.concat(log, " "), "keyed:replaced")
	eq(Comm:Stats(P).replaced, 1)
	eq(Comm:Stats("Other").replaced, 0)
	Client.advance(200)
	eq(#log, 16)
	assertIdle(Comm)
end)

it("a message of one piece replaces the long one that waits, and leaves at once", function()
	local Comm, got = newComm()
	local log = {}
	sendLong(Comm, log, "a", "BULK")
	sendLong(Comm, log, "o", "BULK", "k")
	sendLong(Comm, log, "b", "BULK")
	Comm:Send(P, "new", "GUILD", nil, "BULK", into(log, "s"), "k")
	eq(Comm:Stats(P).waiting, 1)
	Client.advance(60)
	eq(texts(got), "a3000 n3 b3000", "the older text never leaves")
	table.sort(log)
	eq(table.concat(log, " "), "a:0 b:0 o:replaced s:0")
	eq(Comm:Stats(P).replaced, 1)
	eq(Comm:Stats(P).sent, 3)
	assertIdle(Comm)
end)

it("a message of one piece does not arrive before an older one of its key that is leaving", function()
	local Comm, got = newComm()
	local log = {}
	sendLong(Comm, log, "o", "BULK", "k", 6000)
	sendLong(Comm, log, "b", "BULK")
	local first = Comm:Send(P, "one", "GUILD", nil, "ALERT", into(log, "one"), "k")
	eq(Comm:Stats(P).waiting, 2, "it waits for the older text")
	Comm:Send(P, "two", "GUILD", nil, "ALERT", into(log, "two"), "k")
	eq(Comm:Cancel(first), false, "replaced already")
	sendLong(Comm, log, "c", "ALERT")   -- a later message of a higher priority does not push in front of it
	Comm:Send(P, "plain", "GUILD", nil, "ALERT")
	Comm:Send(P, "free", "GUILD", nil, "ALERT", nil, "other")
	Client.advance(60)
	eq(texts(got), "p5 f4 o6000 t3 c3000 b3000")
	eq(table.concat(log, " "), "one:replaced o:0 two:0 c:0 b:0")
	assertIdle(Comm)
end)

it("a waiting message of one piece can be cancelled, or replaced by a long one in its own turn", function()
	local Comm, got = newComm()
	local log = {}
	sendLong(Comm, log, "o", "BULK", "k")
	eq(Comm:Cancel(Comm:Send(P, "short", "GUILD", nil, "NORMAL", into(log, "s"), "k")), true)
	eq(Comm:Stats(P).waiting, 0)
	Comm:Send(P, "short", "GUILD", nil, "BULK", into(log, "s"), "k")
	sendLong(Comm, log, "n", "NORMAL")
	sendLong(Comm, log, "l", "BULK", "k")   -- long: it has no claim to the head of the queue
	Client.advance(60)
	eq(texts(got), "o3000 n3000 l3000")
	eq(table.concat(log, " "), "s:cancelled s:replaced o:0 n:0 l:0")
	assertIdle(Comm)
end)

it("`done` may send again with the same key", function()
	local Comm, got = newComm()
	local log = {}
	sendLong(Comm, log, "a", "BULK", "k")
	Comm:Send(P, long("b"), "GUILD", nil, "BULK", function(result)
		log[#log + 1] = "b:" .. result
		sendLong(Comm, log, "d", "BULK", "k")   -- the latest one wins: it replaces c, which is just in its place
	end, "k")
	sendLong(Comm, log, "c", "BULK", "k")
	eq(table.concat(log, " "), "b:replaced c:replaced")
	eq(Comm:Stats(P).waiting, 1)
	Client.advance(60)
	eq(texts(got), "a3000 d3000")
	assertIdle(Comm)
end)

it("`done` of a cancelled message may cancel again and send again", function()
	local Comm, got = newComm()
	local log, first, other = {}, nil, nil
	sendLong(Comm, log, "a", "BULK")
	first = Comm:Send(P, long("b"), "GUILD", nil, "BULK", function(result)
		log[#log + 1] = "b:" .. result
		eq(Comm:Cancel(first), false)
		eq(Comm:Cancel(other), true)
		sendLong(Comm, log, "d", "BULK", "k")
	end, "k")
	other = sendLong(Comm, log, "c", "BULK")
	eq(Comm:Cancel(first), true)
	eq(table.concat(log, " "), "b:cancelled c:cancelled")
	Client.advance(60)
	eq(texts(got), "a3000 d3000")
	eq(Comm:Stats(P).cancelled, 2)
	eq(Comm:Stats(P).replaced, 0)
	assertIdle(Comm)
end)

it("`done` of a message that has left may cancel and replace what waits on its lane", function()
	local Comm, got = newComm()
	local log, waiting = {}, {}
	Comm:Send(P, long("a"), "GUILD", nil, "BULK", function()
		eq(Comm:Cancel(waiting.b), true)
		sendLong(Comm, log, "e", "BULK", "k")            -- replaces c
		Comm:Send(P, "now", "GUILD", nil, "BULK", nil, "a")   -- its own key: the older text has left, no wait
		eq(Comm:Stats(P).waiting, 1)
	end, "a")
	waiting.b = sendLong(Comm, log, "b", "BULK")
	sendLong(Comm, log, "c", "BULK", "k")
	Client.advance(60)
	eq(texts(got), "a3000 n3 e3000")
	eq(table.concat(log, " "), "b:cancelled c:replaced e:0")
	assertIdle(Comm)
end)

it("`done` of a message that has left may cancel the last one that waits", function()
	local Comm, got = newComm()
	local log, waiting = {}, nil
	Comm:Send(P, long("a"), "GUILD", nil, "BULK", function() eq(Comm:Cancel(waiting), true) end)
	waiting = sendLong(Comm, log, "b", "BULK")
	Client.advance(30)
	eq(texts(got), "a3000")
	eq(table.concat(log, " "), "b:cancelled")
	assertIdle(Comm)
end)

it("cancels and replaces while ChatThrottleLib answers inside Send", function()
	local Comm = newComm()
	local log, handles = {}, {}
	local real, held = ChatThrottleLib.SendAddonMessage, {}
	ChatThrottleLib.SendAddonMessage = function(_, _, _, _, _, _, _, fn) held[#held + 1] = fn end
	sendLong(Comm, log, "a", "BULK", nil, 300)
	for _, name in ipairs({ "b", "c", "d" }) do handles[name] = sendLong(Comm, log, name, "BULK", name, 300) end
	ChatThrottleLib.SendAddonMessage = function(_, _, _, _, _, _, _, fn)
		if Comm:Cancel(handles.d) then sendLong(Comm, log, "e", "BULK", "c", 300) end   -- from inside a dispatch
		fn(nil, true, 0)
	end
	for _, fn in ipairs(held) do fn(nil, true, 0) end
	eq(table.concat(log, " "), "a:0 d:cancelled c:replaced b:0 e:0")
	eq(next(Comm.lanes), nil)
	ChatThrottleLib.SendAddonMessage = real
end)

it("unregistering leaves what waits, which can still be cancelled", function()
	local Comm, got = newComm()
	local log = {}
	sendLong(Comm, log, "a", "BULK")
	sendLong(Comm, log, "b", "BULK")
	local c = sendLong(Comm, log, "c", "BULK")
	eq(Comm:Unregister(P), true)
	eq(Comm:Cancel(c), true)
	eq(Comm:Register("Again", function() end), true)
	Client.advance(60)
	eq(table.concat(log, " "), "c:cancelled a:0 b:0")
	eq(#got, 0, "nobody listens")
	eq(#Client.sent > 0, true)
	assertIdle(Comm)
end)

it("refuses a key that is not a text", function()
	local Comm = newComm()
	eq(pcall(Comm.Send, Comm, P, "x", "GUILD", nil, nil, nil, 5), false)
	eq(pcall(Comm.Send, Comm, P, "x", "GUILD", nil, nil, nil, {}), false)
	eq(#Client.sent, 0)
end)

it("a newer version goes on with messages that lack the new fields", function()
	local Comm, got = newComm()
	local log = {}
	sendLong(Comm, log, "a", "BULK", nil, 6000)
	sendLong(Comm, log, "b", "BULK", nil, 6000)
	-- what a copy before cancel and replace left behind: no counters of theirs, no key on its jobs
	local stats = Comm.prefixes[P].stats
	stats.replaced, stats.cancelled = nil, nil
	load(FILE, 99)
	eq(Comm:Stats(P).replaced, 0)
	eq(Comm:Stats(P).cancelled, 0)
	sendLong(Comm, log, "c", "BULK", "k")
	sendLong(Comm, log, "d", "BULK", "k")
	eq(Comm:Cancel(sendLong(Comm, log, "e", "BULK")), true)
	local old
	for _, lane in pairs(Comm.lanes) do old = lane.waiting[1] end
	eq(old.done ~= nil and old.key == nil, true)
	eq(Comm:Cancel(old), true, "a job of the older copy")
	Client.advance(90)
	eq(texts(got), "a6000 d3000")
	eq(table.concat(log, " "), "c:replaced e:cancelled b:cancelled a:0 d:0")
	eq(Comm:Stats(P).replaced, 1)
	eq(Comm:Stats(P).cancelled, 2)
	assertIdle(Comm)
end)

---------------------------------------------------------------------------------------------------------------------
-- A message of one piece that is never answered
---------------------------------------------------------------------------------------------------------------------
-- From now on ChatThrottleLib takes every piece and keeps the answer: returns the callbacks, one for each piece.
local function silence()
	local held = {}
	ChatThrottleLib.SendAddonMessage = function(_, _, _, _, _, _, _, fn) held[#held + 1] = fn end
	return held
end

it("a message of one piece that is never answered ends as stalled, once", function()
	local Comm = newComm()
	local log, held = {}, silence()
	Comm:Send(P, "short", "GUILD", nil, "NORMAL", into(log, "s"))
	Client.advance(Comm.STALL - 1)
	eq(#log, 0, "not before its time")
	Client.advance(Comm.SWEEP + 1)
	eq(table.concat(log, " "), "s:stalled")
	held[1](nil, true, 0)
	eq(#log, 1, "a late answer does nothing")
	eq(Comm:Stats(P).refused, 1)
	eq(Comm:Stats(P).sent, 0)
	assertIdle(Comm)
end)

it("one timer looks after every message not answered, and an answered one is left alone", function()
	local Comm = newComm()
	local log = {}
	Client.advance(10)   -- ChatThrottleLib holds back for its first seconds
	Comm:Send(P, "at once", "GUILD", nil, nil, into(log, "now"))
	eq(#Client.timers, 0, "no timer for what is answered inside Send")
	local held = silence()
	Comm:Send(P, "late", "GUILD", nil, nil, into(log, "late"))
	Comm:Send(P, "never", "GUILD", nil, nil, function(result)
		log[#log + 1] = "never:" .. result
		Comm:Send(P, "again", "GUILD", nil, nil, into(log, "again"))   -- from inside a look at what waits
	end)
	eq(#Client.timers, 1)
	Client.advance(Comm.STALL / 2)
	held[1](nil, true, 0)
	Client.advance(Comm.STALL / 2 + Comm.SWEEP)
	eq(table.concat(log, " "), "now:0 late:0 never:stalled")
	Client.advance(Comm.STALL + Comm.SWEEP)
	eq(table.concat(log, " "), "now:0 late:0 never:stalled again:stalled")
	assertIdle(Comm)
end)

it("a newer version looks after its messages over a copy that watched no short one", function()
	local Comm = newComm()
	local log, held = {}, silence()
	Comm:Send(P, "old", "GUILD", nil, nil, into(log, "old"))
	-- what a copy of MINOR 1 leaves behind: no list of what is not answered, and no timer for it
	Comm.unanswered, Comm.scheduled, Client.timers = nil, nil, {}
	load(FILE, 99)
	Comm:Send(P, "new", "GUILD", nil, nil, into(log, "new"))
	held[1](nil, true, 0)
	eq(table.concat(log, " "), "old:0", "the answer to the older copy reaches the newer code")
	Client.advance(Comm.STALL + Comm.SWEEP)
	eq(table.concat(log, " "), "old:0 new:stalled")
	assertIdle(Comm)
end)

---------------------------------------------------------------------------------------------------------------------
-- Two long messages of AceComm, and what a limit on each prefix does to them (docs/adr/0001, "In the game")
---------------------------------------------------------------------------------------------------------------------
-- A client of its own, where AceComm sends 10 KB and, `gap` seconds later, 5 KB to the guild. With perPrefix, nothing is
-- left of the allowance of the prefix when the first one is handed over. Returns which of the two arrived whole.
local function aceTwo(first, second, gap, perPrefix)
	local E = newClient()
	local Ace, Client = E.loadAce(), E.Client
	local a, b, gotA, gotB = ("a"):rep(10240), ("b"):rep(5120), false, false
	Ace.RegisterComm({}, P, function(_, text) gotA, gotB = gotA or text == a, gotB or text == b end)
	Client.advance(10)
	Client.perPrefix = perPrefix
	for _ = 1, perPrefix and 10 or 0 do Ace.SendCommMessage({}, P, "x", "GUILD", nil, "ALERT") end
	Ace.SendCommMessage({}, P, a, "GUILD", nil, first)
	Client.advance(gap)
	Ace.SendCommMessage({}, P, b, "GUILD", nil, second)
	Client.advance(200)
	eq(Client.errors[1], nil)
	return gotA, gotB
end

local PAIRS = { { "ALERT", "NORMAL" }, { "ALERT", "BULK" }, { "NORMAL", "BULK" } }

it("AceComm, two priorities at once, nothing limits the prefix: both are lost", function()
	for _, pair in ipairs(PAIRS) do
		for _, order in ipairs({ { pair[1], pair[2] }, { pair[2], pair[1] } }) do
			local a, b = aceTwo(order[1], order[2], 0, false)
			eq(a or b, false, order[1] .. " then " .. order[2])
		end
	end
end)

it("AceComm, two priorities at once, the prefix limited: the pieces do not alternate and both arrive", function()
	for _, pair in ipairs(PAIRS) do
		for _, order in ipairs({ { pair[1], pair[2] }, { pair[2], pair[1] } }) do
			local a, b = aceTwo(order[1], order[2], 0, true)
			eq(a and b, true, order[1] .. " then " .. order[2])
		end
	end
end)

it("AceComm, the prefix limited, the second handed over later: in one of the two orders the first is lost", function()
	-- which of the two orders depends on the order `pairs` walks the priorities of ChatThrottleLib: not asserted
	for _, pair in ipairs(PAIRS) do
		local a1, b1 = aceTwo(pair[1], pair[2], 20, true)
		local a2, b2 = aceTwo(pair[2], pair[1], 20, true)
		eq(b1 and b2, true, "the later one arrives")
		eq(a1 ~= a2, true, pair[1] .. " and " .. pair[2] .. ": one order loses the first, the other does not")
	end
end)

it("AceComm, one priority, never mixes", function()
	for _, prio in ipairs({ "ALERT", "NORMAL", "BULK" }) do
		for _, perPrefix in ipairs({ false, true }) do
			local a, b = aceTwo(prio, prio, 0, perPrefix)
			eq(a and b, true, prio)
		end
	end
end)

it("with the prefix limited, two long messages of Comm arrive in both orders of priority", function()
	for _, order in ipairs({ { "BULK", "ALERT" }, { "ALERT", "BULK" } }) do
		local E = newClient()
		E.load(FILE)
		local Comm, Client, got = E.LibStub("AzerothLib-Comm-1.0"), E.Client, 0
		Comm:Register(P, function() got = got + 1 end)
		Client.advance(10)
		Client.perPrefix = true
		Comm:Send(P, ("a"):rep(10240), "GUILD", nil, order[1])
		Comm:Send(P, ("b"):rep(5120), "GUILD", nil, order[2])
		Client.advance(200)
		eq(got, 2, order[1] .. " then " .. order[2])
		eq(Comm:Stats(P).crossed, 0)
	end
end)
