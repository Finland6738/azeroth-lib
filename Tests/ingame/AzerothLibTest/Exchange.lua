-- The checks with two clients. A client sends long messages only when its player typed a command; the other one, with
-- this addon, compares length and checksum and answers only after its player typed /aztest listen. Of what arrives,
-- nothing is kept but numbers: a stranger can make it answer, and nothing else.
local _, ns = ...

local Comm = LibStub("AzerothLib-Comm-1.0")
local AceComm = LibStub("AceComm-3.0")

local PREFIX, KB = ns.PREFIX, ns.KB
local OPTIONS = { maxBytes = 32 * KB, maxStreams = 8 }   -- what a stranger can make this client keep
local ANSWERS_A_MINUTE = 30
local KEPT = 40           -- messages of others listed in the report
local DIST = { PARTY = true, RAID = true, GUILD = true, WHISPER = true }

local ace = {}            -- the object AceComm knows this addon by
local ex                  -- the state, made by clear()

local function clear()
	local old = ex
	ex = {
		engine = old and old.engine or "comm", listening = old and old.listening or false,
		-- marks the messages of this session: its own echo is told from the others without comparing names
		run = old and old.run or ("%d%04d"):format(math.random(100000, 999999), math.floor(GetTime() * 1000) % 10000),
		n = old and old.n or 0,
		sent = {}, byNumber = {}, received = {}, total = 0, unreadable = 0, unanswered = 0,
		answeredAt = {}, codes = {}, shapes = {}, targets = {},
	}
	ns.exchange = ex
end
clear()
ns.clearExchange = clear

local function noteCode(code)
	local name = ns.codeName(code)
	ex.codes[name] = (ex.codes[name] or 0) + 1
end

---------------------------------------------------------------------------------------------------------------------
-- Sending: the two libraries behind one call
---------------------------------------------------------------------------------------------------------------------
-- done(result) once, when the last piece has left: 0, a code of the client, or a text.
local function transmit(text, dist, target, prio, done, key)
	done = done and ns.guard("a message sent", done)
	if ex.engine == "comm" then
		return Comm:Send(PREFIX, text, dist, target, prio, done, key)
	end
	local refused
	AceComm.SendCommMessage(ace, PREFIX, text, dist, target, prio, function(_, sent, total, didSend)
		if didSend == false then refused = true end
		if sent >= total and done then done(refused and "a piece was refused" or 0) end
	end)
end

---------------------------------------------------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------------------------------------------------
local function mayAnswer()
	local now, list = GetTime(), ex.answeredAt
	while list[1] and now - list[1] >= 60 do table.remove(list, 1) end
	if #list >= ANSWERS_A_MINUTE then return false end
	list[#list + 1] = now
	return true
end

local function answer(text, dist, sender)
	if not ex.listening or not mayAnswer() then
		ex.unanswered = ex.unanswered + 1
		return false
	end
	transmit(text, dist, dist == "WHISPER" and sender or nil, "ALERT", noteCode)
	return true
end

local function note(entry)
	ex.total = ex.total + 1
	ex.received[#ex.received + 1] = entry
	if #ex.received > KEPT then table.remove(ex.received, 1) end
	if not ex.listening and not ex.told then
		ex.told = true
		ns.say("a test message arrived; type /aztest listen to answer the next ones")
	end
end

local function receive(text, dist, sender)
	local msg = ns.parse(text)
	if not msg then
		ex.unreadable = ex.unreadable + 1
		return
	end
	if not DIST[dist] then return end
	ns.remember(sender)
	if msg.kind == "D" or msg.kind == "P" then
		if msg.run == ex.run then return end   -- the echo of its own message
		if msg.kind == "P" then
			note({ probe = true, dist = dist, n = msg.n, length = msg.length })
			answer(("Q:%s:%d:%d"):format(msg.run, msg.n, msg.length), dist, sender)
			return
		end
		local length, sum = #msg.body, ns.checksum(msg.body)
		local good = length == msg.length and sum == msg.sum
		note({ dist = dist, n = msg.n, length = length, expected = msg.length, ok = good, engine = ex.engine })
		answer(("A:%s:%d:%s:%d:%.0f:%s"):format(msg.run, msg.n, good and "ok" or "bad", length, sum, ex.engine), dist, sender)
		return
	end
	if msg.run ~= ex.run then return end   -- an answer to somebody else
	local entry = ex.byNumber[msg.n]
	if not entry then return end
	if msg.kind == "Q" then
		if entry.probe and not entry.arrived then entry.arrived = msg.length end
	elseif not entry.probe and #entry.answers < 5 then
		local good = msg.ok and msg.length == entry.length and msg.sum == entry.sum
		entry.answers[#entry.answers + 1] = { ok = good, length = msg.length, engine = msg.engine }
		ns.say(("message %d (%s): %s"):format(msg.n, entry.label, good and "arrived whole" or "ARRIVED DAMAGED"))
	end
end

local heard = ns.guard("a message received", receive)

local function register()
	local ok, why = Comm:Register(PREFIX, heard, OPTIONS)
	if not ok then ns.say("Comm did not register the prefix: " .. tostring(why)) end
	return ok
end

-- "comm" or "ace": which library sends and receives the messages of the test.
function ns.useEngine(name)
	if name == ex.engine then return true end
	if name == "ace" then
		ex.stats = Comm:Stats(PREFIX)
		Comm:Unregister(PREFIX)
		AceComm.RegisterComm(ace, PREFIX, function(_, text, dist, sender) heard(text, dist, sender) end)
	else
		AceComm.UnregisterComm(ace, PREFIX)
		if not register() then return false end
	end
	ex.engine = name
	return true
end

function ns.listen(on)
	ex.listening = on and true or false
end

function ns.commStats()
	if ex.engine == "comm" then return Comm:Stats(PREFIX), true end
	return ex.stats, false
end

---------------------------------------------------------------------------------------------------------------------
-- The commands that send
---------------------------------------------------------------------------------------------------------------------
local function newEntry(label, dist, target, fields)
	ex.n = ex.n + 1
	fields.n, fields.label, fields.dist, fields.answers = ex.n, label, dist, {}
	fields.engine = ex.engine
	ex.sent[#ex.sent + 1] = fields
	ex.byNumber[ex.n] = fields
	if target then
		ns.remember(target)
		ex.targets[ns.shape(target)] = true
	end
	return fields
end

-- A long message: what is kept of it is its length and checksum.
local function newData(label, dist, target, size, prio, expect)
	local entry = newEntry(label, dist, target, { prio = prio, expect = expect or "arrive" })
	local body = ns.body(size, entry.n)
	entry.length, entry.sum = #body, ns.checksum(body)
	return entry, ns.dataMessage(ex.run, entry.n, body)
end

local function leave(entry, text, target, after, key)
	entry.started, entry.engine = true, ex.engine
	local function done(result)
		entry.result, entry.doneAt = result, GetTime()
		if result ~= "replaced" and result ~= "cancelled" then noteCode(result) end
		if after then after() end
	end
	local ok, handle = pcall(transmit, text, entry.dist, target, entry.prio, done, key)
	if not ok then
		entry.result, entry.doneAt = "raised: " .. ns.scrub(handle), GetTime()
		return
	end
	return handle
end

-- 1, 5 and 20 KB, one of each priority, each one when the one before has left.
function ns.sendSizes(dist, target)
	local list = {}
	for i, step in ipairs({ { 1, "ALERT" }, { 5, "NORMAL" }, { 20, "BULK" } }) do
		local entry, text = newData(step[1] .. " KB " .. step[2], dist, target, step[1] * KB, step[2])
		list[i] = { entry, text }
	end
	local function go(i)
		local item = list[i]
		if item then leave(item[1], item[2], target, function() go(i + 1) end) end
	end
	go(1)
	return true
end

-- Two long messages of two priorities at once: what AceComm can lose when their pieces mix (docs/adr/0001).
function ns.sendTwo(dist, target)
	local first, text = newData("20 KB BULK, with the next", dist, target, 20 * KB, "BULK")
	local second, other = newData("5 KB ALERT, with the one before", dist, target, 5 * KB, "ALERT")
	first.together, second.together = true, true
	leave(first, text, target)
	leave(second, other, target)
	return true
end

-- One message replaced and one cancelled while they wait behind the first.
function ns.sendQueue(dist, target)
	if ex.engine ~= "comm" then return false, "AceComm cannot withdraw a message: type /aztest use comm" end
	local a, textA = newData("5 KB BULK, leaves first", dist, target, 5 * KB, "BULK")
	local b, textB = newData("5 KB BULK, replaced while it waits", dist, target, 5 * KB, "BULK", "replaced")
	local c, textC = newData("5 KB BULK, the replacement", dist, target, 5 * KB, "BULK")
	local d, textD = newData("5 KB BULK, cancelled while it waits", dist, target, 5 * KB, "BULK", "cancelled")
	leave(a, textA, target)
	leave(b, textB, target, nil, "queue")
	leave(c, textC, target, nil, "queue")
	local handle = leave(d, textD, target)
	d.cancelAnswer = Comm:Cancel(handle)
	return true
end

-- Single pieces around the 255 bytes, straight to the client: does the limit count the prefix?
function ns.sendProbe(dist, target)
	if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false, "no C_ChatInfo.SendAddonMessage" end
	local own = 255 - #PREFIX
	for _, size in ipairs({ own - 1, own, own + 1, 254, 255, 256 }) do
		local entry = newEntry("probe", dist, target, { probe = true, size = size })
		local ok, code = pcall(C_ChatInfo.SendAddonMessage, PREFIX, ns.probeMessage(ex.run, entry.n, size), dist, target)
		local result = "raised an error"
		if ok then result = code == nil and "nothing" or code end
		entry.result, entry.doneAt = result, GetTime()
		noteCode(entry.result)
	end
	return true
end

---------------------------------------------------------------------------------------------------------------------
-- The shape of the sender's name, as the event gives it
---------------------------------------------------------------------------------------------------------------------
local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", ns.guard("an event", function(_, _, prefix, _, _, sender)
	if issecretvalue and (issecretvalue(prefix) or issecretvalue(sender)) then return end
	if prefix ~= PREFIX or type(sender) ~= "string" then return end
	ns.remember(sender)
	local short = Ambiguate and Ambiguate(sender, "none") or sender
	ns.remember(short)
	local shape = "as the event gives it: " .. ns.shape(sender) .. "; after Ambiguate: " .. ns.shape(short)
	ex.shapes[shape] = (ex.shapes[shape] or 0) + 1
end))
frame:RegisterEvent("CHAT_MSG_ADDON")

register()
