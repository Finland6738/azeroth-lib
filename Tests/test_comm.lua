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

-- Comm, and what Register says when the client answers `answer` to the prefix.
local function answered(answer)
	load(FILE)
	local Comm = LibStub("AzerothLib-Comm-1.0")
	Client.prefixAnswer = function() return answer end
	return Comm, { Comm:Register(P, function() end) }
end

-- Enum.RegisterAddonMessagePrefixResult: 2 invalid, 3 no more prefixes. A client without the codes answered false.
for name, code in pairs({ ["a prefix it calls invalid"] = 2, ["one prefix too many"] = 3, ["false, as a boolean"] = false }) do
	it("says that the client refused " .. name .. ", and keeps nothing of it", function()
		local Comm, said = answered(code)
		eq(said[1], false)
		eq(said[2], "refused")
		eq(said[3], code)
		eq(next(Comm.prefixes), nil)
		eq(Comm:Stats(P), nil)
		eq(Comm:Unregister(P), false)
		eq(pcall(Comm.Send, Comm, P, "x", "GUILD"), false)
	end)
end

it("registers a prefix after the client refused it once", function()
	local Comm = answered(3)
	Client.prefixAnswer = nil
	local got = 0
	eq(Comm:Register(P, function() got = got + 1 end), true)
	Client.hear(P, "x", "GUILD", "Ann")
	eq(got, 1)
end)

-- 1 is "already registered", by AceComm or before an Unregister. What is not known changes nothing.
for name, answer in pairs({ ["0"] = 0, ["1, already registered"] = 1, ["true"] = true, ["nothing"] = "nil",
	["a code nobody knows"] = 4, ["a text"] = "yes" }) do
	it("takes the prefix when the client answers " .. name, function()
		local value = answer
		if value == "nil" then value = nil end
		local Comm, said = answered(value)
		eq(said[1], true)
		eq(said[2], nil)
		eq(Comm:Stats(P) ~= nil, true)
	end)
end

it("takes the prefix when the answer of the client is secret, and does not look at it", function()
	load(FILE)
	local Comm = LibStub("AzerothLib-Comm-1.0")
	-- 3 would be a refusal if it could be read
	getfenv(Comm.Register).issecretvalue = function(v) return v == 3 end
	Client.prefixAnswer = function() return 3 end
	eq(Comm:Register(P, function() end), true)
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

---------------------------------------------------------------------------------------------------------------------
-- Much to send on one prefix, on a client that limits it (docs/adr/0012)
---------------------------------------------------------------------------------------------------------------------
local OLD = "v0.1.0/" .. FILE

-- A client that limits the prefix, with the module of `file`. at: seconds since the start of the test.
local function limited(file, opts)
	local E = newClient()
	E.load(file or FILE)
	local Comm, C, arrived = E.LibStub("AzerothLib-Comm-1.0"), E.Client, {}
	C.advance(10)
	local start = C.time
	local function at() return C.time - start end
	eq(Comm:Register(P, function(text, dist) arrived[#arrived + 1] = { text = text, dist = dist, at = at() } end, opts), true)
	C.perPrefix = true
	return { E = E, Comm = Comm, Client = C, arrived = arrived, results = {}, at = at }
end

-- Sends `text` and keeps its result, and when it came, under `name`.
local function give(T, name, text, dist, prio, target, key)
	return T.Comm:Send(P, text, dist, target, prio, function(result)
		eq(T.results[name], nil, name .. " is answered once")
		T.results[name] = { result = result, at = T.at() }
	end, key)
end

local function arrival(T, text)
	local found, n = nil, 0
	for _, m in ipairs(T.arrived) do if m.text == text then found, n = m, n + 1 end end
	return found and found.at, n
end

-- Every result is 0, and every message arrived whole, once.
local function assertWhole(T, count)
	local n = 0
	for name, r in pairs(T.results) do
		n = n + 1
		eq(r.result, 0, name)
	end
	eq(n, count, "answered")
	eq(#T.arrived, count, "arrived")
	local stats = T.Comm:Stats(P)
	eq(stats.crossed + stats.expired + stats.orphans + stats.refused, 0)
	eq(next(T.Comm.lanes), nil)
	eq(next(T.Comm.feeds), nil)
	eq(next(T.Comm.unanswered), nil)
	T.Client.advance(T.Comm.SWEEP + 1)
	eq(#T.Client.timers, 0, "a timer stayed")
end

-- The pieces of the prefix that ChatThrottleLib holds, and how many priorities they have
local function held(T)
	local n, prios = 0, 0
	for _, prio in pairs(T.E.ChatThrottleLib.Prio) do
		local before = n
		for name, pipe in pairs(prio.ByName) do if name:sub(1, #P) == P then n = n + #pipe end end
		if n > before then prios = prios + 1 end
	end
	return n, prios
end

local ORDERS = { { "BULK", "ALERT" }, { "ALERT", "BULK" }, { "NORMAL", "ALERT" }, { "ALERT", "NORMAL" }, { "BULK", "NORMAL" }, { "NORMAL", "BULK" } }

it("v0.1.0: behind 40 KB a message of one piece waits minutes, is told as stalled, and leaves all the same", function()
	local stalled = 0
	for _, order in ipairs(ORDERS) do
		local T = limited(OLD)
		give(T, "long", long("a", 40960), "GUILD", order[1])
		give(T, "short", "now", "GUILD", order[2])
		T.Client.advance(240)
		eq(select(2, arrival(T, "now")), 1)
		if T.results.short.result == "stalled" then stalled = stalled + 1 end
	end
	eq(stalled, 3, "in one of the two orders of each pair")     -- which one, the order of `pairs` says
end)

it("behind 40 KB a message of one piece leaves in seconds, whatever the priorities", function()
	for _, order in ipairs(ORDERS) do
		local T = limited()
		local urgent = order[2] == "ALERT" or order[1] == "BULK"
		give(T, "long", long("a", 40960), "GUILD", order[1])
		give(T, "short", "now", "GUILD", order[2])
		T.Client.advance(240)
		assertWhole(T, 2)
		-- a lower priority waits too, but not for all of the other
		eq(arrival(T, "now") < (urgent and 7 or 25), true, order[1] .. " then " .. order[2] .. ": " .. arrival(T, "now"))
	end
end)

it("two long messages to two destinations: the urgent one goes first, the other goes on and is not forgotten", function()
	for _, order in ipairs(ORDERS) do
		local T = limited()
		give(T, "first", long("a", 40960), "GUILD", order[1])
		give(T, "second", long("b", 10240), "PARTY", order[2])
		T.Client.advance(320)
		assertWhole(T, 2)
		local a, b = arrival(T, long("a", 40960)), arrival(T, long("b", 10240))
		eq(b < a, order[2] == "ALERT" or order[1] == "BULK", order[1] .. " then " .. order[2])
	end
end)

it("60 KB in messages of a few KB, whispers too and counted: nothing is stalled and nothing is lost", function()
	local T = limited()
	T.Client.countWhispers = true
	give(T, "long", long("L", 9000), "RAID", "BULK")
	for i = 1, 20 do
		local letter = string.char(96 + i)
		-- the mock hears its own whispers, as if one player were every target: of one priority, so that they do not cross
		give(T, "m" .. i, long(letter, 3000 + i), i % 2 == 0 and "GUILD" or "WHISPER", i % 6 == 0 and "ALERT" or "NORMAL",
			i % 2 == 1 and "P" .. i or nil)
	end
	give(T, "short", "now", "GUILD", "ALERT")
	T.Client.advance(420)
	assertWhole(T, 22)
	eq(arrival(T, "now") < 60, true, arrival(T, "now"))
end)

it("two hundred messages of one piece at once: each arrives once, in order, and none is told as stalled", function()
	local T = limited()
	for i = 1, 200 do give(T, i, "n" .. i, "GUILD", "NORMAL") end
	give(T, "long", long("a", 3000), "PARTY", "BULK")
	T.Client.advance(260)
	assertWhole(T, 201)
	local last = 0
	for _, m in ipairs(T.arrived) do
		local i = tonumber(m.text:match("^n(%d+)$"))
		if i then
			eq(i, last + 1)
			last = i
		end
	end
end)

it("ChatThrottleLib holds at most four pieces of a prefix and destination kind, of one priority", function()
	local T = limited()
	give(T, "a", long("a", 9000), "GUILD", "BULK")
	give(T, "b", long("b", 9000), "PARTY", "NORMAL")
	give(T, "c", long("c", 9000), "RAID", "ALERT")
	for i = 1, 20 do give(T, i, "n" .. i, "GUILD", ({ "ALERT", "NORMAL", "BULK" })[i % 3 + 1]) end
	local most = 0
	for _ = 1, 1500 do
		T.Client.advance(0.1)
		local n, prios = held(T)
		most = math.max(most, n)
		eq(prios <= 1, true, "two priorities at once")
	end
	eq(most, 4)
	assertWhole(T, 23)
end)

it("a long message that has begun goes on under more urgent traffic than the client takes", function()
	local T = limited()
	give(T, "long", long("a", 5000), "GUILD", "BULK")
	T.Client.advance(3)
	-- more than one piece a second, for four minutes
	for i = 1, 300 do
		give(T, i, "n" .. i, "GUILD", "ALERT")
		T.Client.advance(0.8)
	end
	eq(T.results.long.result, 0)
	eq(select(2, arrival(T, long("a", 5000))), 1)
	T.Client.advance(200)
	assertWhole(T, 301)
end)

it("destinations of one priority take turns, as in ChatThrottleLib", function()
	local T = limited()
	give(T, "a", long("a", 20000), "GUILD", "NORMAL")
	give(T, "b", "now", "PARTY", "NORMAL")
	give(T, "c", long("c", 1000), "RAID", "NORMAL")
	T.Client.advance(200)
	assertWhole(T, 3)
	eq(arrival(T, "now") < 5, true, arrival(T, "now"))
	eq(arrival(T, long("c", 1000)) < 20, true, arrival(T, long("c", 1000)))
end)

it("a whisper does not wait for the pieces to the guild that the client holds back", function()
	local T = limited()
	give(T, "a", long("a", 30000), "GUILD", "ALERT")
	T.Client.advance(12)
	give(T, "w", long("w", 5000), "WHISPER", "BULK", "Ann")
	T.Client.advance(20)
	eq(T.results.w and T.results.w.result, 0)
	T.Client.advance(200)
	assertWhole(T, 2)
end)

it("where whispers count, neither they nor the others keep every place", function()
	for _, order in ipairs(ORDERS) do
		local T = limited()
		T.Client.countWhispers = true
		give(T, "a", long("a", 40960), "GUILD", order[1])
		give(T, "w", long("w", 40960), "WHISPER", order[2], "Ann")
		T.Client.advance(420)
		assertWhole(T, 2)
	end
end)

it("the pieces are those of v0.1.0, byte for byte, and take no longer", function()
	local function run(file)
		local T = limited(file)
		give(T, "a", long("a", 20000), "GUILD", "BULK")
		give(T, "b", "\001" .. long("b", 700), "GUILD", "BULK")
		T.Client.advance(200)
		local out = {}
		for i, m in ipairs(T.Client.sent) do out[i] = m.dist .. m.text end
		return out, T.results.b.at
	end
	local old, oldTime = run(OLD)
	local new, newTime = run(FILE)
	eq(#new, #old)
	for i, piece in ipairs(old) do eq(new[i], piece, "piece " .. i) end
	eq(newTime <= oldTime + 0.5, true, newTime .. " s, and " .. oldTime)
end)

it("with nothing but the pace of ChatThrottleLib it takes no longer either, also next to another addon", function()
	local function run(file)
		local E = newClient()
		E.load(file)
		local Comm, C, ended = E.LibStub("AzerothLib-Comm-1.0"), E.Client, nil
		Comm:Register(P, function() end)
		C.advance(10)
		for _ = 1, 200 do E.ChatThrottleLib:SendAddonMessage("BULK", "Other", long("o", 200), "GUILD") end
		Comm:Send(P, long("a", 30000), "GUILD", nil, "BULK", function() ended = C.time end)
		C.advance(200)
		return ended
	end
	local old, new = run(OLD), run(FILE)
	eq(math.abs(new - old) <= 1, true, new .. " and " .. old)
end)

it("the rest of a stalled message never leaves, and what ChatThrottleLib still has does not mix with the next one", function()
	for _, prio in ipairs({ "ALERT", "NORMAL", "BULK" }) do
		local E = newClient()
		E.load(FILE)
		local Comm, C, arrived, log = E.LibStub("AzerothLib-Comm-1.0"), E.Client, {}, {}
		Comm:Register(P, function(text) arrived[#arrived + 1] = text end, { timeout = 1000 })
		C.advance(10)
		local shut = true
		C.answer = function() return shut and 3 or 0 end      -- it refuses every piece as too many: ChatThrottleLib waits
		local a, b = long("a", 5000), long("b", 5000)
		Comm:Send(P, a, "GUILD", nil, "NORMAL", into(log, "a"))
		C.advance(Comm.STALL + Comm.SWEEP + 1)
		eq(table.concat(log, " "), "a:stalled")
		Comm:Send(P, b, "GUILD", nil, prio, into(log, "b"))
		shut = false
		C.advance(60)
		eq(table.concat(log, " "), "a:stalled b:0")
		eq(#arrived, 1, prio)
		eq(arrived[1], b, "whole")
		local n = 0
		for _, m in ipairs(C.sent) do if m.text:find("a", 1, true) then n = n + 1 end end
		eq(n, 4, "only what it had been given")
		eq(next(Comm.leftovers), nil)
		eq(next(Comm.feeds), nil)
	end
end)

it("a ChatThrottleLib that answers nothing holds no message for ever", function()
	local Comm = newComm()
	local log, taken = {}, silence()
	for i = 1, 10 do Comm:Send(P, "n" .. i, "GUILD", nil, nil, into(log, i)) end
	sendLong(Comm, log, "a", "BULK")
	eq(#taken, 4)
	Client.advance(4 * (Comm.STALL + Comm.SWEEP))
	eq(#log, 11)
	for _, result in ipairs(log) do eq(result:match(":(.*)"), "stalled") end
	assertIdle(Comm)
	eq(next(Comm.feeds), nil)
end)

it("a refused message sent again at once, for ever, does not stop the game", function()
	for _, size in ipairs({ 10, 600 }) do
		for _, busy in ipairs({ false, true }) do
			local T = limited()
			local n, max = 0, 100000
			T.Client.answer = function() return 11 end
			local function again()
				n = n + 1
				if n > max then return end
				T.Comm:Send(P, long("x", size), "GUILD", nil, "NORMAL", again)
			end
			if busy then T.E.ChatThrottleLib.bQueueing = true end    -- the pieces go through its queue
			again()
			eq(n < 200, true, "one frame: " .. n)
			T.Client.advance(2)
			eq(n > 100 and n < 5000, true, "it goes on: " .. n)
			max = 0
			T.Client.advance(T.Comm.SWEEP + 1)
			eq(next(T.Comm.feeds), nil)
			eq(#T.Client.timers, 0)
			eq(T.Client.errors[1], nil)
		end
	end
end)

-- Puts together what the server accepted, for each destination and target, as a receiver of v0.1.0 does, silence included.
local function received(sent)
	local open, out = {}, {}
	for _, m in ipairs(sent) do
		local key, control, rest = m.dist .. "\t" .. (m.target or ""), m.text:byte(1), m.text:sub(2)
		local stream = open[key]
		if control == 1 then
			open[key] = { text = rest, at = m.at }
		elseif control == 2 or control == 3 then
			if stream and m.at - stream.at < 120 then
				stream.text, stream.at = stream.text .. rest, m.at
				if control == 3 then out[#out + 1], open[key] = stream.text, nil end
			end
		else
			out[#out + 1] = m.text
		end
	end
	return out
end

-- Traffic of every kind, drawn by a fixed seed: whatever happens, each message has one answer; "0" is whole and arrived
-- once, "cancelled" and "replaced" never arrived, and at the end nothing is left.
for _, case in ipairs({
	{ name = "the client limits the prefix", limit = true },
	{ name = "it counts whispers too", limit = true, whispers = true },
	{ name = "nothing limits it", limit = false },
	{ name = "it refuses some for good", limit = true, refuse = 11 },
	{ name = "a newer copy loads over v0.1.0 in the middle", limit = true, from = OLD },
}) do
	it("random traffic, " .. case.name, function()
		for seed = 1, 4 do
			local x = seed * 7919
			local function random(n)
				x = (x * 1103515245 + 12345) % 2147483648
				return math.floor(x / 65536) % n + 1
			end
			local T = limited(case.from)
			T.Client.perPrefix, T.Client.countWhispers = case.limit, case.whispers
			if case.refuse then T.Client.answer = function() return random(8) == 1 and case.refuse or 0 end end
			local real = T.E.C_ChatInfo.SendAddonMessage
			T.E.C_ChatInfo.SendAddonMessage = function(...)
				local n = #T.Client.sent
				local code = real(...)
				if #T.Client.sent > n then T.Client.sent[n + 1].at = T.Client.time end
				return code
			end
			local n, results, handles = 0, {}, {}
			local dists, prios = { "GUILD", "PARTY", "WHISPER", "WHISPER" }, { "ALERT", "NORMAL", "BULK" }
			local function send()
				n = n + 1
				local id, dist = n, dists[random(4)]
				local text = "<" .. id .. ">" .. long("x", random(2) == 1 and random(100) or random(3000))
				handles[id] = T.Comm:Send(P, text, dist, dist == "WHISPER" and "P" .. random(3) or nil, prios[random(3)], function(result)
					eq(results[id], nil, "a second answer")
					results[id] = result
					if n < 70 and random(3) == 1 then send() end
				end, random(4) == 1 and "k" .. random(2) or nil)
			end
			for step = 1, 40 do
				send()
				T.Client.advance(random(30) / 10)
				if random(4) == 1 then T.Comm:Cancel(handles[random(n)]) end
				if step == 20 and case.from then T.E.load(FILE) end
			end
			T.Client.advance(600)
			local copies = {}
			for _, text in ipairs(received(T.Client.sent)) do
				local id = tonumber(text:match("^<(%d+)>x*$"))
				if id then copies[id] = (copies[id] or 0) + 1 end
			end
			for id = 1, n do
				local note = "seed " .. seed .. ", message " .. id .. " " .. tostring(results[id])
				if results[id] == 0 then eq(copies[id], 1, note)
				elseif results[id] == case.refuse then eq((copies[id] or 0) <= 1, true, note)
				else
					eq(results[id] == "cancelled" or results[id] == "replaced", true, note)
					eq(copies[id], nil, note)
				end
			end
			for _, name in ipairs({ "lanes", "feeds", "unanswered", "leftovers", "streams" }) do eq(next(T.Comm[name]), nil, name) end
			eq(#T.Client.timers, 0)
			eq(T.Client.errors[1], nil)
		end
	end)
end

---------------------------------------------------------------------------------------------------------------------
-- What the second look found (docs/adr/0012)
---------------------------------------------------------------------------------------------------------------------
it("in an instance, where whispers count, an urgent message passes a long one of the other kind too", function()
	for _, dists in ipairs({ { "GUILD", "WHISPER" }, { "WHISPER", "GUILD" } }) do
		local T = limited()
		T.Client.countWhispers = true
		T.E.IsInInstance = function() return true, "raid" end
		give(T, "long", long("a", 40960), dists[1], "BULK", dists[1] == "WHISPER" and "Ann" or nil)
		give(T, "short", "now", dists[2], "ALERT", dists[2] == "WHISPER" and "Bob" or nil)
		give(T, "second", long("b", 5120), dists[2], "ALERT", dists[2] == "WHISPER" and "Bob" or nil)
		T.Client.advance(320)
		assertWhole(T, 3)
		eq(arrival(T, "now") < 7, true, arrival(T, "now"))
		eq(arrival(T, long("b", 5120)) < 35, true, arrival(T, long("b", 5120)))
	end
end)

it("an IsInInstance that raises or answers something else is no instance", function()
	for _, answer in ipairs({ function() error("no") end, function() return 1 end, function() end }) do
		local T = limited()
		T.E.IsInInstance = answer
		give(T, "w", "now", "WHISPER", "ALERT", "Ann")
		eq(T.results.w.result, 0)
	end
end)

it("a message that stopped for two minutes is told as stalled, and its rest does not leave", function()
	local T = limited()
	give(T, "bulk", long("b", 8000), "GUILD", "BULK")
	T.Client.advance(3)
	for i = 1, 20 do give(T, i, "n" .. i, "GUILD", "ALERT") end
	T.Client.advance(6)      -- the urgent ones have all the places: nothing of the long one is at ChatThrottleLib
	eq(T.results[1].result, 0)
	local shut, orphans = true, T.Comm:Stats(P).orphans
	T.Client.answer = function() return shut and 3 or 0 end
	T.Client.advance(140)
	shut = false
	T.Client.advance(60)
	eq(T.results.bulk.result, "stalled", "the receiver has forgotten it")
	eq(select(2, arrival(T, long("b", 8000))), 0)
	eq(T.Comm:Stats(P).orphans, orphans, "none of its pieces after that")
	eq(next(T.Comm.feeds), nil)
end)

it("a piece answered twice counts once", function()
	local T = limited()
	local CTL = T.E.ChatThrottleLib
	local real = CTL.SendAddonMessage
	CTL.SendAddonMessage = function(self, prio, prefix, text, dist, target, queue, fn)
		return real(self, prio, prefix, text, dist, target, queue, function(...) fn(...) fn(...) end)
	end
	give(T, "a", long("a", 9000), "GUILD", "BULK")
	give(T, "b", "now", "GUILD", "ALERT")
	T.Client.advance(120)
	assertWhole(T, 2)
end)

it("whispers that the client keeps refusing do not hold the guild for minutes", function()
	local T = limited()
	local real = T.E.C_ChatInfo.SendAddonMessage
	T.E.C_ChatInfo.SendAddonMessage = function(prefix, text, dist, target)
		if dist == "WHISPER" then return 3 end
		return real(prefix, text, dist, target)
	end
	for i = 1, 8 do give(T, i, "w" .. i, "WHISPER", "NORMAL", "Ann") end
	T.Client.advance(12)
	give(T, "g", "now", "GUILD", "ALERT")
	T.Client.advance(40)
	eq(T.results.g and T.results.g.result, 0)
end)

it("an error in the middle of the feed blocks the prefix only until the next look", function()
	local T = limited()
	give(T, "a", long("a", 9000), "GUILD", "BULK")
	for _, feed in pairs(T.Comm.feeds) do feed.busy = true end
	T.Client.advance(200)
	assertWhole(T, 1)
end)

it("whispers to one player keep their order at the door of an instance", function()
	for _, inside in ipairs({ true, false }) do
		local T = limited()
		T.Client.countWhispers = true
		T.E.IsInInstance = function() return inside end
		for i = 1, 20 do give(T, i, "n" .. i, "WHISPER", "NORMAL", "Ann") end
		T.Client.advance(3)
		inside = not inside
		give(T, 21, "n21", "WHISPER", "NORMAL", "Ann")
		T.Client.advance(120)
		assertWhole(T, 21)
		for i, m in ipairs(T.arrived) do eq(m.text, "n" .. i) end
	end
end)

it("an error in the middle of a lane blocks it only until the next look", function()
	local T = limited()
	give(T, "a", long("a", 3000), "GUILD", "BULK")
	give(T, "b", long("b", 3000), "GUILD", "BULK")
	local feed, broken = T.Comm._Dispatch, false
	T.Comm._Dispatch = function(job)
		T.Comm._Dispatch, broken = feed, true
		error("on purpose", 0)
	end
	T.Client.advance(100)
	eq(broken, true)
	T.Client.errors = {}
	give(T, "c", long("c", 3000), "GUILD", "BULK")
	T.Client.advance(200)
	eq(T.results.a.result, 0)
	eq(T.results.b.result, "stalled", "it never left")
	eq(T.results.c and T.results.c.result, 0)
	eq(next(T.Comm.lanes), nil)
end)

---------------------------------------------------------------------------------------------------------------------
-- onError
---------------------------------------------------------------------------------------------------------------------
-- Takes what reached the game's handler, so that the test does not fail for it
local function told()
	local list = Client.errors
	Client.errors = {}
	return table.concat(list, ", ")
end

it("onError: an error of the callback, with the prefix, first here and then to the game, each time", function()
	load(FILE)
	local Comm, order = LibStub("AzerothLib-Comm-1.0"), {}
	getfenv(LibStub.GetLibrary).geterrorhandler = function() return function(err) order[#order + 1] = "game " .. err end end
	local function fn(text) error("boom " .. #text, 0) end
	eq(Comm:Register(P, fn, { onError = function(err, prefix) order[#order + 1] = prefix .. " " .. err end }), true)
	Client.hear(P, "x", "GUILD", "Ann")
	Client.hear(P, "x", "GUILD", "Ann")
	Client.hear(P, "\004\001x", "GUILD", "Ann")
	for _, piece in ipairs(Comm.Frame(long("a"), 249)) do Client.hear(P, piece, "GUILD", "Ann") end
	eq(table.concat(order, ", "), "AzTest boom 1, game boom 1, AzTest boom 1, game boom 1, AzTest boom 2, game boom 2, AzTest boom 3000, game boom 3000")
	eq(Comm:Stats(P).received, 4)
end)

it("onError: an error of `done`, whatever the result, and the messages after it leave", function()
	local heard = {}
	local Comm, got = newComm({ onError = function(err, prefix) heard[#heard + 1] = prefix .. " " .. err end })
	local function done(result) error("done " .. tostring(result), 0) end
	Comm:Send(P, "short", "GUILD", nil, "NORMAL", done)
	Comm:Send(P, long("a"), "GUILD", nil, "NORMAL", done)
	Comm:Send(P, long("b"), "GUILD", nil, "NORMAL", done, "k")
	Comm:Send(P, long("c"), "GUILD", nil, "NORMAL", done, "k")
	Comm:Cancel(Comm:Send(P, long("d"), "GUILD", nil, "NORMAL", done))
	Client.advance(60)
	eq(table.concat(heard, ", "), "AzTest done replaced, AzTest done cancelled, AzTest done 0, AzTest done 0, AzTest done 0")
	eq(told(), "done replaced, done cancelled, done 0, done 0, done 0")
	eq(texts(got), "s5 a3000 c3000")
	eq(next(Comm.lanes), nil)
end)

for name, onError in pairs({ none = false, raises = function() error("the hook", 0) end, ["a number"] = 5, ["a text"] = "print" }) do
	it("onError: the game hears each error, once and as it is, with this one: " .. name, function()
		load(FILE)
		local Comm, runs = LibStub("AzerothLib-Comm-1.0"), 0
		Client.advance(5)      -- ChatThrottleLib sends little at its start
		Comm:Register(P, function() runs = runs + 1 error("boom", 0) end, { onError = onError or nil })
		Client.hear(P, "x", "GUILD", "Ann")
		Client.hear(P, "x", "GUILD", "Ann")
		eq(told(), "boom, boom")
		eq(runs, 2)
		Comm:Send(P, "x", "GUILD", nil, "NORMAL", function() error("done", 0) end)
		Client.advance(5)
		eq(told(), "done, boom", "what was sent, and its echo")
	end)
end

it("onError: the stack is still there, and each prefix has its own", function()
	load(FILE)
	local Comm, stack, second = LibStub("AzerothLib-Comm-1.0"), nil, 0
	local function thisOneRaises() error("boom", 0) end
	Comm:Register(P, function() thisOneRaises() end, { onError = function() stack = debug.traceback() end })
	Comm:Register("Other", function() end, { onError = function() second = second + 1 end })
	Client.hear(P, "x", "GUILD", "Ann")
	eq(stack:find("thisOneRaises", 1, true) ~= nil, true, stack)
	eq(second, 0)
	told()
end)

it("onError: it stays with a message sent before Unregister, also when another addon takes the prefix", function()
	local mine, theirs = 0, 0
	local Comm = newComm({ onError = function() mine = mine + 1 end })
	Comm:Send(P, long("a"), "GUILD", nil, "NORMAL", function() error("done", 0) end)
	Comm:Unregister(P)
	Comm:Register(P, function() end, { onError = function() theirs = theirs + 1 end })
	Client.advance(30)
	eq(mine .. " " .. theirs, "1 0")
	eq(told(), "done")
end)

it("onError: it may send, cancel and unregister", function()
	load(FILE)
	local Comm, results = LibStub("AzerothLib-Comm-1.0"), {}
	Comm:Register(P, function() error("boom", 0) end, { onError = function()
		Comm:Send(P, long("a"), "WHISPER", "Zoe", "NORMAL", function(result) results[#results + 1] = result end)
		Comm:Unregister(P)
	end })
	Client.hear(P, "x", "GUILD", "Ann")
	Client.advance(30)
	eq(told(), "boom")
	eq(table.concat(results, " "), "0")
end)

it("onError: a newer copy goes on with those that are registered and with the messages that leave", function()
	local heard = {}
	local Comm = newComm({ onError = function(err) heard[#heard + 1] = err end })
	Comm:Send(P, long("a"), "GUILD", nil, "NORMAL", function() error("done", 0) end)
	load(FILE, 99)
	Client.advance(30)
	Comm:Unregister(P)
	eq(table.concat(heard, " "), "done")
	eq(told(), "done")
end)
