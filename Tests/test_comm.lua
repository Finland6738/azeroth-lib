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
	load(FILE, 2)
	eq(LibStub("AzerothLib-Comm-1.0"), Comm)
	Client.hear(P, "\003Ann", "GUILD", "Ann")
	eq(got[1].text, "from Ann")
	Client.advance(60)
	eq(texts(got), "f8 a6000 b6000")
	eq(result, 0)
end)
