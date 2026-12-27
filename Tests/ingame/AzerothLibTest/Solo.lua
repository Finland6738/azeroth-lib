-- /aztest solo: the messages checked with one client. The client gives a sender its own guild messages back, so the
-- echo is the receiving side: what comes back is compared with what left, through client, server and client.
-- Comm and AceComm-3.0 both listen to the same prefix, and what each of them read is kept apart. The prefixes are its
-- own: nothing of the checks with two clients changes. It runs from one command to the end, and keeps no name.
local _, ns = ...

local Comm = LibStub("AzerothLib-Comm-1.0")
local AceComm = LibStub("AceComm-3.0")

local PREFIX = "AzLibSolo"      -- as long as "AzLibTest": the pieces around 255 bytes count the same
local HALF = "AzLibHalf"        -- the message that never ends waits on its own, while the rest goes on
local KB = ns.KB
local TIMEOUT = 120             -- of Comm, when Register is given none
local NO_ECHO = 10              -- seconds for the first messages to come back, else it gives up
local GRACE = 10                -- seconds for a message to come back after its last piece left
local LIMIT = 240               -- no step waits longer
local TICK = 0.5

local ace = {}                  -- the object AceComm knows this check by
local solo = {}
ns.solo = solo

local s                         -- the state of the latest run
local registered

local function fmt(...) return string.format(...) end
local function after(seconds, fn) ns.later(seconds, fn) end
local function secret(value) return issecretvalue and issecretvalue(value) end
local function inFight() return InCombatLockdown and InCombatLockdown() and true or false end

---------------------------------------------------------------------------------------------------------------------
-- The window never takes the keyboard in a fight
---------------------------------------------------------------------------------------------------------------------
local later = {}
local quiet = CreateFrame("Frame")
quiet:SetScript("OnEvent", ns.guard("an event", function()
	local list = later
	later = {}
	for _, fn in ipairs(list) do after(1, fn) end
end))
quiet:RegisterEvent("PLAYER_REGEN_ENABLED")

function ns.outOfCombat(fn)
	if inFight() then later[#later + 1] = fn else fn() end
end

---------------------------------------------------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------------------------------------------------
local function receive(library, text)
	local msg = s and ns.parse(text)
	if not msg or msg.run ~= s.run then return end
	local entry = s.byNumber[msg.n]
	if not entry then return end
	s.echo = true
	if msg.kind == "P" then
		if library == "comm" and entry.probe then entry.arrived = msg.length end
		return
	end
	if msg.kind ~= "D" or entry.probe then return end
	local length = #msg.body
	local good = length == entry.length and msg.length == entry.length and ns.checksum(msg.body) == entry.sum
		and msg.sum == entry.sum
	local got = entry.got[library]
	if got then got.good = got.good and good return end
	entry.got[library] = { good = good, length = length }
end

local heard = ns.guard("a message received", receive)

local function register()
	if registered then return true end
	local options = { maxBytes = 32 * KB, maxStreams = 8 }
	local ok, why = Comm:Register(PREFIX, function(text) heard("comm", text) end, options)
	if ok then ok, why = Comm:Register(HALF, function(text) heard("comm", text) end, options) end
	if not ok then return false, "Comm did not register the prefix: " .. tostring(why) end
	AceComm.RegisterComm(ace, PREFIX, function(_, text) heard("ace", text) end)
	registered = true
	return true
end

-- The sender as the event gives it: a form for the report, and in memory only the name to whisper to.
local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", ns.guard("an event", function(_, _, prefix, text, _, sender)
	if not s or secret(prefix) or secret(sender) or secret(text) then return end
	if (prefix ~= PREFIX and prefix ~= HALF) or type(sender) ~= "string" then return end
	-- the first piece of a long message has the header behind its control byte; the later ones have none
	local msg = ns.parse((text:gsub("^\001", "")))
	if not (msg and msg.run == s.run) then return end
	ns.remember(sender)
	local short = Ambiguate and Ambiguate(sender, "none") or sender
	ns.remember(short)
	s.me = sender
	local shape = "as the event gives it: " .. ns.shape(sender) .. "; after Ambiguate: " .. ns.shape(short)
	s.shapes[shape] = (s.shapes[shape] or 0) + 1
end))
frame:RegisterEvent("CHAT_MSG_ADDON")

---------------------------------------------------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------------------------------------------------
local function noteCode(result)
	local name = ns.codeName(result)
	s.codes[name] = (s.codes[name] or 0) + 1
end

local function newEntry(group, label, fields)
	s.n = s.n + 1
	fields.n, fields.group, fields.label, fields.got = s.n, group, label, {}
	s.sent[#s.sent + 1] = fields
	s.byNumber[s.n] = fields
	return fields
end

local function data(group, label, size, prio, engine, fields)
	fields = fields or {}
	fields.prio, fields.engine = prio, engine or "comm"
	fields.dist = fields.dist or "GUILD"
	local entry = newEntry(group, label, fields)
	local body = ns.body(size, entry.n)
	entry.length, entry.sum = #body, ns.checksum(body)
	return entry, ns.dataMessage(s.run, entry.n, body)
end

local function leave(entry, text, key, thenDo)
	local run = s
	local prefix = entry.prefix or PREFIX
	local done = ns.guard("a message sent", function(result)
		if s ~= run or entry.result ~= nil then return end
		entry.result, entry.doneAt = result, GetTime()
		if result ~= "replaced" and result ~= "cancelled" then noteCode(result) end
		if thenDo then thenDo() end
	end)
	local ok, handle
	if entry.engine == "comm" then
		ok, handle = pcall(Comm.Send, Comm, prefix, text, entry.dist, entry.target, entry.prio, done, key)
	else
		local refused
		ok, handle = pcall(AceComm.SendCommMessage, ace, prefix, text, entry.dist, entry.target, entry.prio,
			function(_, sent, total, didSend)
				if didSend == false then refused = true end
				if sent >= total then done(refused and "a piece was refused" or 0) end
			end)
	end
	if not ok then
		done("raised: " .. ns.scrub(handle))
		return
	end
	return handle
end

local function send(group, label, size, prio, engine, fields, key)
	local entry, text = data(group, label, size, prio, engine, fields)
	return leave(entry, text, key), entry
end

-- Single pieces straight to the client, as with two clients.
local function probes()
	local own = 255 - #PREFIX
	for _, size in ipairs({ own - 1, own, own + 1, 254, 255, 256 }) do
		local entry = newEntry("probe", "probe", { probe = true, size = size, dist = "GUILD" })
		local ok, code = pcall(C_ChatInfo.SendAddonMessage, PREFIX, ns.probeMessage(s.run, entry.n, size), "GUILD")
		entry.result, entry.doneAt = ok and (code == nil and "nothing" or code) or "raised an error", GetTime()
		noteCode(entry.result)
	end
end

-- The first three pieces of a message, and never the rest: what a /reload or a logout of the sender leaves behind.
local function half()
	local run = s
	local text = ns.dataMessage(s.run, 0, ns.body(2 * KB, 99))
	local pieces = Comm.Frame(text, 255 - #HALF)
	s.half = { handed = 3, answered = 0 }
	for i = 1, 3 do
		local ok = pcall(ChatThrottleLib.SendAddonMessage, ChatThrottleLib, "NORMAL", HALF, pieces[i], "GUILD", nil,
			HALF .. "\tGUILD", ns.guard("a message sent", function()
				if s ~= run then return end
				s.half.answered = s.half.answered + 1
				s.half.at = GetTime()
			end))
		if not ok then s.half.handed = s.half.handed - 1 end
	end
end

local function aceCopies()
	local n = 0
	for key in pairs(AceComm.multipart_spool or {}) do
		if type(key) == "string" and key:sub(1, #HALF + 1) == HALF .. "\t" then n = n + 1 end
	end
	return n
end

---------------------------------------------------------------------------------------------------------------------
-- The steps
---------------------------------------------------------------------------------------------------------------------
-- Every message of a group has left and came back to whoever should read it, or its time is over.
local function settled(group)
	local now, any = GetTime(), false
	for _, entry in ipairs(s.sent) do
		if entry.group == group then
			any = true
			if entry.result == nil then return false end
			local withdrawn = entry.result == "replaced" or entry.result == "cancelled"
			local both = entry.got.comm and (entry.got.ace or entry.prefix == HALF)
			if not withdrawn and not both and now - entry.doneAt < GRACE then return false end
		end
	end
	return any
end

local function groupChannel()
	if IsInGroup and IsInGroup(2) then return "INSTANCE_CHAT" end      -- 2: the group the game made for an instance
	if IsInRaid and IsInRaid() then return "RAID" end
	if IsInGroup and IsInGroup() then return "PARTY" end
end

local STEPS = {
	{ "do your own guild messages come back, and the pieces around 255 bytes", limit = NO_ECHO,
		start = probes,
		done = function()
			if not s.echo then return false end       -- the whole time, also when the client refuses every piece
			for _, entry in ipairs(s.sent) do
				if entry.probe and entry.result == 0 and not entry.arrived then return false end
			end
			return true
		end,
		after = function()
			if not s.echo then s.gaveUp = fmt("no message came back in %d s", NO_ECHO) end
		end },
	{ "1, 5 and 20 KB with Comm, read by Comm and by AceComm",
		start = function()
			half()
			send("comm", "1 KB ALERT", KB, "ALERT")
			send("comm", "5 KB NORMAL", 5 * KB, "NORMAL")
			send("comm", "20 KB BULK", 20 * KB, "BULK")
		end,
		done = function() return settled("comm") end },
	{ "two long messages at once with Comm",
		start = function()
			send("two", "10 KB BULK, with the next", 10 * KB, "BULK")
			send("two", "5 KB ALERT, with the one before", 5 * KB, "ALERT")
		end,
		done = function() return settled("two") end },
	{ "one message replaced and one cancelled while they wait",
		start = function()
			send("queue", "2 KB BULK, leaves first", 2 * KB, "BULK")
			send("queue", "2 KB BULK, replaced while it waits", 2 * KB, "BULK", nil, { expect = "replaced" }, "queue")
			send("queue", "2 KB BULK, the replacement", 2 * KB, "BULK", nil, nil, "queue")
			local handle, entry = send("queue", "2 KB BULK, cancelled while it waits", 2 * KB, "BULK", nil,
				{ expect = "cancelled" })
			entry.cancelAnswer = Comm:Cancel(handle)
		end,
		done = function() return settled("queue") end },
	{ "1, 5 and 20 KB with AceComm, read by Comm and by AceComm",
		start = function()
			-- one after the other: two at once of AceComm are the next step
			local list = {}
			for i, item in ipairs({ { 1, "ALERT" }, { 5, "NORMAL" }, { 20, "BULK" } }) do
				list[i] = { data("ace", item[1] .. " KB " .. item[2], item[1] * KB, item[2], "ace") }
			end
			local function go(i)
				if list[i] then leave(list[i][1], list[i][2], nil, function() go(i + 1) end) end
			end
			go(1)
		end,
		done = function() return settled("ace") end },
	{ "two long messages at once with AceComm: one is expected to be lost",
		start = function()
			send("acetwo", "10 KB BULK", 10 * KB, "BULK", "ace")
			send("acetwo", "5 KB ALERT", 5 * KB, "ALERT", "ace")
		end,
		done = function() return settled("acetwo") end },
	{ "a whisper to yourself",
		start = function()
			s.targetShape = ns.shape(s.me or "")
			send("whisper", "1 KB ALERT", KB, "ALERT", "comm", { dist = "WHISPER", target = s.me })
		end,
		done = function() return settled("whisper") end },
	{ "your group", when = function() return groupChannel() ~= nil end,
		start = function() send("group", "5 KB NORMAL", 5 * KB, "NORMAL", "comm", { dist = groupChannel() }) end,
		done = function() return settled("group") end },
	{ "waiting for Comm to forget the message that never ended", limit = TIMEOUT + 60,
		start = function() end,
		done = function()
			return GetTime() - (s.half.at or s.stepAt) >= TIMEOUT + Comm.SWEEP + 2
		end,
		after = function()
			local stats = Comm:Stats(HALF)
			s.half.streams, s.half.expired, s.half.copies = stats.streams, stats.expired, aceCopies()
			s.half.looked = true
		end },
	{ "a whole message after it",
		start = function() send("later", "1 KB NORMAL", KB, "NORMAL", "comm", { prefix = HALF }) end,
		done = function() return settled("later") end },
}

local function applies(step) return not step.when or step.when() end

local function announce(step, more)
	s.shown = s.shown + 1
	ns.say(fmt("one client, step %d of %d: %s%s", s.shown, math.max(s.shown, s.total), step[1], more or ""))
end

-- A part of a step that raises must not stop the run.
local function try(fn) if fn then return ns.guard("a step of the check with one client", fn)() end end

local function finish(run)
	s.running, s.finished = false, true
	s.seconds = GetTime() - s.startedAt
	if s.gaveUp then ns.say("one client: gave up, " .. s.gaveUp)
	else ns.say(fmt("one client: finished in %d s", s.seconds)) end
	if run.onEnd then run.onEnd() end
end

local function tick(run)
	if s ~= run or not s.running then return end
	local step = STEPS[s.at]
	if try(step.done) or GetTime() - s.stepAt >= (step.limit or LIMIT) then
		try(step.after)
		repeat s.at = s.at + 1 until not STEPS[s.at] or applies(STEPS[s.at])
		step = STEPS[s.at]
		if not step or s.gaveUp then return finish(run) end
		s.stepAt = GetTime()
		announce(step)
		try(step.start)
	end
	after(TICK, function() tick(run) end)
end

-- onEnd is called when it is over, also when it gave up. false when it is already running.
function solo.run(onEnd)
	if s and s.running then
		ns.say("the check with one client is already running")
		return false
	end
	s = { onEnd = onEnd, run = fmt("%d%04d", math.random(100000, 999999), math.floor(GetTime() * 1000) % 10000),
		n = 0, at = 1, sent = {}, byNumber = {}, codes = {}, shapes = {}, startedAt = GetTime(), stepAt = GetTime() }
	local why
	if not (C_ChatInfo and C_ChatInfo.SendAddonMessage and C_Timer) then why = "this client cannot send addon messages"
	elseif not (IsInGuild and IsInGuild() == true) then why = "you are in no guild, and only a guild message comes back"
	else
		local ok, problem = register()
		if not ok then why = problem end
	end
	if why then
		s.gaveUp, s.notRun = why, true
		finish(s)
		return true
	end
	s.running, s.shown, s.total = true, 0, 0
	for _, step in ipairs(STEPS) do
		if applies(step) then s.total = s.total + 1 end
	end
	announce(STEPS[1], ". The whole check takes about 3 minutes")
	try(STEPS[1].start)
	local run = s
	after(TICK, function() tick(run) end)
	return true
end

function solo.reset() s = nil end

function solo.used() return s ~= nil end

---------------------------------------------------------------------------------------------------------------------
-- The report
---------------------------------------------------------------------------------------------------------------------
local function row(out, ok, title, value)
	local status = ok == "fact" and "fact" or ok == nil and "not run" or ok and "passed" or "failed"
	out[#out + 1] = fmt("[%s] %s: %s", status, title, value)
end

local function ofGroup(group)
	local list = {}
	for _, entry in ipairs(s.sent) do
		if entry.group == group then list[#list + 1] = entry end
	end
	return list
end

local function engine(entry) return entry.engine == "ace" and "AceComm" or "Comm" end

local function result(entry)
	if entry.result == nil then return "leaving" end
	if entry.result == "replaced" or entry.result == "cancelled" then return "result " .. entry.result end
	return "the client answered " .. ns.codeName(entry.result)
end

-- One line for each library that should read the message.
local function arrivals(out, entry, readers)
	local now = GetTime()
	for _, library in ipairs(readers) do
		local got = entry.got[library]
		local title = fmt("%s to %s, sent with %s, read by %s", entry.label, entry.dist, engine(entry),
			library == "ace" and "AceComm" or "Comm")
		if got then
			row(out, got.good, title, got.good and fmt("%d bytes, checksum right", got.length)
				or fmt("DAMAGED: %d bytes of %d, or a wrong checksum", got.length, entry.length))
		elseif entry.result == nil or (s.running and now - entry.doneAt < GRACE) then
			row(out, nil, title, "not back yet")
		else
			row(out, false, title, "nothing came back; " .. result(entry))
		end
	end
end

local BOTH = { "comm", "ace" }

local function messages(out)
	for _, group in ipairs({ "comm", "two", "ace" }) do
		for _, entry in ipairs(ofGroup(group)) do arrivals(out, entry, BOTH) end
	end
	for _, entry in ipairs(ofGroup("queue")) do
		if entry.expect then
			local came = entry.got.comm or entry.got.ace
			local said = result(entry)
			if entry.cancelAnswer ~= nil then said = said .. ", Cancel answered " .. tostring(entry.cancelAnswer) end
			local ok
			if entry.result ~= nil then ok = entry.result == entry.expect and not came end
			row(out, ok, entry.label, said .. (came and ", it arrived all the same" or ", nothing came"))
		else
			arrivals(out, entry, BOTH)
		end
	end
	local two = ofGroup("acetwo")
	if two[1] then
		local whole = { comm = 0, ace = 0 }
		for _, entry in ipairs(two) do
			for library, got in pairs(entry.got) do
				if got.good then whole[library] = whole[library] + 1 end
			end
		end
		row(out, "fact", "AceComm, 10 KB BULK and 5 KB ALERT at once (docs/adr/0001 expects a loss)",
			fmt("of %d, Comm read %d whole, AceComm %d", #two, whole.comm, whole.ace))
	end
	for _, entry in ipairs(ofGroup("whisper")) do
		local title = "a whisper to yourself, a target " .. tostring(s.targetShape)
		if entry.got.comm or entry.got.ace then
			arrivals(out, entry, BOTH)
			row(out, "fact", title, "it came back")
		else
			row(out, "fact", title, "nothing came back; " .. result(entry))
		end
	end
	local group = ofGroup("group")
	for _, entry in ipairs(group) do arrivals(out, entry, BOTH) end
	if not group[1] then row(out, "fact", "your group", "you were in none") end
end

local function neverEnded(out)
	local h = s.half
	local title = fmt("a message that never ends is forgotten after the %d s of Comm", TIMEOUT)
	local copy = "no copy of it is left in AceComm"
	if not (h and h.looked) then
		row(out, nil, title, "not looked at yet")
		row(out, nil, copy, "not looked at yet")
	else
		row(out, h.streams == 0 and h.expired >= 1, title,
			fmt("unfinished now %d, expired %d, after %d of 3 pieces sent", h.streams, h.expired, h.answered))
		row(out, h.copies == 0, copy, fmt("%d copies", h.copies))
	end
	local entry = ofGroup("later")[1]
	if entry then arrivals(out, entry, { "comm" })
	else row(out, nil, "a whole message after it", "not sent yet") end
end

local function facts(out)
	local shapes = {}
	for shape, n in pairs(s.shapes) do shapes[#shapes + 1] = fmt("[fact] your own name as sender, %s (%d event(s))", shape, n) end
	table.sort(shapes)
	for _, text in ipairs(shapes) do out[#out + 1] = text end
	local codes = {}
	for name, n in pairs(s.codes) do codes[#codes + 1] = fmt("%s x%d", name, n) end
	table.sort(codes)
	row(out, "fact", "results seen when sending", codes[1] and table.concat(codes, ", ") or "none yet")
	local stats = registered and Comm:Stats(PREFIX)
	if stats then
		row(out, "fact", "Comm counters of this check", fmt("sent %d, refused %d, waited %d, replaced %d, cancelled %d; "
			.. "received %d, unfinished now %d, expired %d, crossed %d, orphans %d", stats.sent, stats.refused, stats.waited,
			stats.replaced, stats.cancelled, stats.received, stats.streams, stats.expired, stats.crossed, stats.orphans))
	end
	if s.seconds then row(out, "fact", "seconds it took", fmt("%d", s.seconds)) end
end

-- The section of the report of /aztest report; nothing when the check was never run.
function solo.report(out)
	if not s then return end
	local body = {}
	local back = 0
	for _, entry in ipairs(s.sent) do
		if entry.probe and entry.arrived then back = back + 1 end
	end
	local title = "the client gives a sender its own guild messages back"
	if s.notRun then row(body, nil, title, s.gaveUp)
	elseif s.echo then row(body, true, title, fmt("yes (%d of 6 pieces)", back))
	elseif s.gaveUp then row(body, false, title, s.gaveUp)
	else row(body, nil, title, "waiting") end
	if s.echo then
		ns.probeLines(body, s.sent)
		messages(body)
		neverEnded(body)
	end
	facts(body)
	ns.plain(body)
	local count = {}
	for _, text in ipairs(body) do
		local status = text:match("^%[([%a ]+)%] ")
		if status then count[status] = (count[status] or 0) + 1 end
	end
	out[#out + 1] = ""
	out[#out + 1] = fmt("== One client, its own messages back%s: %d passed, %d failed, %d not run ==",
		s.running and " (still running)" or s.gaveUp and " (gave up)" or "", count.passed or 0, count.failed or 0,
		count["not run"] or 0)
	for _, text in ipairs(body) do out[#out + 1] = text end
end
