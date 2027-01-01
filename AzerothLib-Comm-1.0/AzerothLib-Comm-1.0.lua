-- AzerothLib-Comm-1.0: long addon messages over ChatThrottleLib, in the wire format of AceComm-3.0. Lua 5.1.
-- Copyright (c) 2026 Finland6738. MIT License: https://github.com/Finland6738/azeroth-lib/blob/main/LICENSE
-- It needs LibStub and the global ChatThrottleLib, which every addon of the client shares: this library never replaces it.
--
--   local Comm = LibStub("AzerothLib-Comm-1.0")
--   Comm:Register(prefix, fn [, opts])   -> true, or false and "prefix" | "handler" | "taken" | "client" | "refused"
--       fn(text, dist, sender) for every whole message
--       "refused": the client did not take the prefix; the third value is what it answered (2, 3 or false). Nothing is kept,
--       so a later call asks again
--       opts = { maxBytes (65536), timeout (120 s without a piece), maxStreams (64), wireLimit (255 - #prefix),
--                onError = fn(err, prefix), called while the stack of the error is still there, when fn or the `done` of a message
--                of this prefix raises. The error goes to the game's handler too, each time, as without it }
--   Comm:Unregister(prefix)              -> true when it was registered
--   Comm:Send(prefix, text, dist, target, prio, done, key) -> a handle for Cancel; prio = "ALERT" | "NORMAL" | "BULK"
--       done(result) once, when the last piece has left: 0, else the first refusal of the client (a code), or a text
--       when the message did not reach the client ("nolib", "error: ..."), when nothing of it left for STALL seconds
--       after it had begun ("stalled": what was handed over may still leave) or when it was withdrawn while it waited ("replaced", "cancelled")
--       key: a newer message with the same key, prefix, dist and target replaces the one that waits
--   Comm:Cancel(handle)                  -> true when the message was waiting and will not leave, false when too late
--   Comm.Frame(text, limit)              -> the pieces of a text; limit is the wireLimit of its prefix
--   Comm:Stats(prefix)                   -> a copy of the counters of a registered prefix
--
-- What it does that AceComm-3.0 does not (docs/adr/0001):
--   * a receiver puts together one message per prefix, distribution and sender, and the first piece of another one
--     throws the waiting one away. ChatThrottleLib sends the pieces of different priorities in turns, so two long
--     messages could cross and both be lost. Here a lane (prefix, distribution, target) carries one long message at a
--     time and the others wait, the highest priority first. Messages of one piece cross nothing and have no lane
--     (except one with a key while an older one of that key is leaving: it goes next, so as not to arrive before it);
--   * where the client takes few messages of a prefix each second, ChatThrottleLib can leave one of its priorities without
--     any for minutes. Here it gets a few pieces at a time, all of one priority, the most urgent first (docs/adr/0012);
--   * a message that never ends is forgotten after `timeout`, and one longer than `maxBytes` at once;
--   * AceComm, when any addon loads it, keeps the pieces of every prefix, its own or not, and for ever. Its copies of the
--     prefixes registered here are removed, unless somebody registered the same prefix with AceComm too.
-- The wire format has no message number: a piece lost on the way still gives a wrong text. The codec above must check it.
local MAJOR, MINOR = "AzerothLib-Comm-1.0", 4
local lib = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then return end

local type, pairs, ipairs, pcall, xpcall, tostring, next, rawget = type, pairs, ipairs, pcall, xpcall, tostring, next, rawget
local sub, byte, find, lower, upper, concat = string.sub, string.byte, string.find, string.lower, string.upper, table.concat
local max = math.max
local tinsert, tremove = table.insert, table.remove

local FIRST, NEXT, LAST, ESCAPE = 1, 2, 3, 4                    -- the first byte of a piece; 5 to 9 are reserved
local C_FIRST, C_NEXT, C_LAST, C_ESCAPE = "\001", "\002", "\003", "\004"
local RANK = { ALERT = 1, NORMAL = 2, BULK = 3 }
local GENERAL_ERROR = 9
local WINDOW = 4        -- pieces of a feed that ChatThrottleLib holds at most
local PATIENCE = 10     -- seconds after which what waits gets one piece in four, whatever its priority
local REFUSALS = 100    -- refused pieces in one frame, of all the prefixes, after which nothing is handed until the next
-- The answers to RegisterAddonMessagePrefix that mean no: InvalidPrefix, MaxPrefixes, and the false of a client without codes.
local NOT_REGISTERED = { [2] = true, [3] = true, [false] = true }

lib.SWEEP = 15      -- seconds between two looks at what waits; the timer runs only while something does
lib.STALL = 120     -- seconds without an answer of ChatThrottleLib before a message is "stalled"

-- What a newer MINOR finds and goes on with.
lib.prefixes = lib.prefixes or {}     -- prefix -> { fn, maxBytes, timeout, maxStreams, wireLimit, onError, stats }
lib.streams = lib.streams or {}       -- prefix \t dist \t sender -> { prefix, parts, bytes, at }
lib.lanes = lib.lanes or {}           -- prefix \t dist \t target -> { key, active = job, waiting = { job, ... } }
-- A job is also the handle Send returns: { prefix, pieces, dist, target, prio, done, key, answered, handed, at, passed, sentAs, feed,
-- lane, ahead, refusal, finished, leftover, adopted, onError = that of its prefix when it was sent }. job.key is the caller's (lane.key is the name of the lane).
lib.unanswered = lib.unanswered or {} -- job -> true: a message with no lane whose answer has not come yet
-- What is leaving. The client counts the messages of each prefix, and outside instances not the whispers: a feed for each.
-- name -> { name, prefix, out = pieces ChatThrottleLib holds, held = { [job of theirs] = true }, prio = their priority,
--           at = its last answer, turn,
--           pipes = { { rank, dist, at, jobs }, ... } }: a pipe for each priority and distribution, the next one first
lib.feeds = lib.feeds or {}
-- lane.key -> { key, prio, left }: pieces of messages told as "stalled" that ChatThrottleLib still holds
lib.leftovers = lib.leftovers or {}
lib.frame = lib.frame or CreateFrame("Frame")

local function says(check, value, wanted) return check(value) == wanted end

-- Written the same in every module (docs/STRUCTURE.md): a check that raises, or answers anything but yes or no, means secret.
local function isSecret(value)
	local kind = type(value)
	if kind == "nil" then return false end
	if issecretvalue ~= nil then
		local ok, yes = pcall(says, issecretvalue, value, false)
		if not (ok and yes) then return true end
	end
	if canaccessvalue ~= nil then
		local ok, yes = pcall(says, canaccessvalue, value, true)
		if not (ok and yes) then return true end
	end
	if kind == "table" and canaccesstable ~= nil then
		local ok, yes = pcall(says, canaccesstable, value, true)
		if not (ok and yes) then return true end
	end
	return false
end

-- The message handler of `fn` and `done`. Each error goes to the game: v0.1.0 did so, and an addon may listen there.
local function tell(err) geterrorhandler()(err) end
local function raise(err)
	pcall(tell, err)      -- a handler that raises would be called again, for its own error
	return err
end

-- The same with the onError of an addon, which comes first. What it raises is nobody's: the first error is the one to tell.
local function handlerOf(onError, prefix)
	if not onError then return raise end
	return function(err)
		pcall(onError, err, prefix)
		return raise(err)
	end
end

local function newStats()
	return { sent = 0, refused = 0, waited = 0, replaced = 0, cancelled = 0,
		received = 0, expired = 0, oversize = 0, crossed = 0, evicted = 0, orphans = 0 }
end

-- a newer MINOR adds the counters an older one did not have
for _, reg in pairs(lib.prefixes) do
	for name, value in pairs(newStats()) do reg.stats[name] = reg.stats[name] or value end
end

---------------------------------------------------------------------------------------------------------------------
-- Registering
---------------------------------------------------------------------------------------------------------------------
function lib:Register(prefix, fn, opts)
	if type(prefix) ~= "string" or prefix == "" or #prefix > 16 then return false, "prefix" end
	if type(fn) ~= "function" then return false, "handler" end
	if lib.prefixes[prefix] then return false, "taken" end
	if not (C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) then return false, "client" end
	local answer = C_ChatInfo.RegisterAddonMessagePrefix(prefix)
	-- Only a known no is one: 0, 1 (already registered, as by AceComm), true, nothing, a secret value and a code of a later
	-- client are taken as before, when no answer was read. A wrong no would take from an addon a prefix that works.
	if not isSecret(answer) and answer ~= nil and NOT_REGISTERED[answer] then return false, "refused", answer end
	opts = opts or {}
	lib.prefixes[prefix] = {
		fn = fn, maxBytes = opts.maxBytes or 65536, timeout = opts.timeout or 120, maxStreams = opts.maxStreams or 64,
		-- careful on purpose: room for the prefix, in case a client counts it in its 255 bytes
		wireLimit = opts.wireLimit or (255 - #prefix), onError = opts.onError, stats = newStats(),
	}
	return true
end

-- The messages already given to Send still leave, and Cancel still works on those that wait.
function lib:Unregister(prefix)
	if not lib.prefixes[prefix] then return false end
	for key, stream in pairs(lib.streams) do
		if stream.prefix == prefix then lib.streams[key] = nil end
	end
	lib.prefixes[prefix] = nil
	return true
end

function lib:Stats(prefix)
	local reg = lib.prefixes[prefix]
	if not reg then return nil end
	local out = { streams = 0, waiting = 0 }
	for name, value in pairs(reg.stats) do out[name] = value end
	for _, stream in pairs(lib.streams) do if stream.prefix == prefix then out.streams = out.streams + 1 end end
	for _, lane in pairs(lib.lanes) do if lane.prefix == prefix then out.waiting = out.waiting + #lane.waiting end end
	return out
end

local function count(prefix, name)
	local reg = lib.prefixes[prefix]
	if reg then reg.stats[name] = reg.stats[name] + 1 end
end

---------------------------------------------------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------------------------------------------------
function lib.Frame(text, limit)
	local escape = find(text, "^[\001-\009]") ~= nil
	if #text + (escape and 1 or 0) <= limit then return { escape and C_ESCAPE .. text or text } end
	local size, len = limit - 1, #text
	local pieces, pos = { C_FIRST .. sub(text, 1, size) }, size + 1
	while pos + size <= len do
		pieces[#pieces + 1] = C_NEXT .. sub(text, pos, pos + size - 1)
		pos = pos + size
	end
	pieces[#pieces + 1] = C_LAST .. sub(text, pos)
	return pieces
end

-- Gives free lanes their next message. A loop and not a recursion: ChatThrottleLib may answer before Send returns.
local function pump(lane)
	if lane.pumping then return end
	lane.pumping = true
	while not lane.active and lane.waiting[1] do
		lane.active = tremove(lane.waiting, 1)
		lib._Dispatch(lane.active)
	end
	lane.pumping = nil
	if not lane.active and lib.lanes[lane.key] == lane then lib.lanes[lane.key] = nil end
end

-- the results of a message withdrawn before it left, which are also the names of their counters
local WITHDRAWN = { replaced = "replaced", cancelled = "cancelled" }

local function finish(job, result)
	if job.finished then return end
	job.finished = true
	lib.unanswered[job] = nil
	count(job.prefix, result == 0 and "sent" or WITHDRAWN[result] or "refused")
	if type(job.done) == "function" then xpcall(job.done, handlerOf(job.onError, job.prefix), result) end
	local lane = job.lane
	if lane and lane.active == job then
		lane.active = nil
		pump(lane)
	end
end

-- A lane stays busy until every piece handed over was answered, also after a refusal: the other pieces still leave.
local function settle(job)
	if not job.pieces and job.handed and job.answered >= job.handed then finish(job, job.refusal or 0) end
end

local function feedName(prefix, whisper) return prefix .. "\t" .. (whisper and "WHISPER" or "") end

-- In an instance the client counts the whispers with the rest, says Warcraft Wiki: they are in one feed then.
local function inInstance()
	if type(IsInInstance) ~= "function" then return false end
	local ok, inside = pcall(IsInInstance)
	return ok and not isSecret(inside) and inside == true
end

-- The pipe of the feed `name` with the messages of the same priority and distribution as `job`.
local function pipeOf(name, job)
	local feed = lib.feeds[name]
	for _, pipe in ipairs(feed and feed.pipes or {}) do
		if pipe.rank == RANK[job.prio] and pipe.dist == job.dist then return pipe end
	end
end

local function feedOf(job)
	local name = feedName(job.prefix, false)
	if upper(job.dist) == "WHISPER" then
		local apart = feedName(job.prefix, true)
		-- behind those that wait since before the door of an instance, or it would overtake them
		if pipeOf(apart, job) or (not pipeOf(name, job) and not inInstance()) then name = apart end
	end
	local feed = lib.feeds[name]
	if not feed then
		feed = { name = name, prefix = job.prefix, out = 0, held = {}, prio = false, at = GetTime(), turn = 0, pipes = {} }
		lib.feeds[name] = feed
	end
	return feed
end

-- The place of the pipe whose turn it is: the first one of the highest priority. One piece in four goes to the pipe that
-- was served the longest ago, if that is too long: a receiver forgets a message that stops for two minutes.
local function nextPipe(feed, now)
	local best, oldest
	for at, pipe in ipairs(feed.pipes) do
		if not best or pipe.rank < feed.pipes[best].rank then best = at end
		if not oldest or pipe.at < feed.pipes[oldest].at then oldest = at end
	end
	if oldest and feed.turn >= 3 and now - feed.pipes[oldest].at >= PATIENCE then return oldest, true end
	return best, false
end

-- Takes the message at the head of a pipe out of it: nothing of it will be handed any more.
local function leavePipe(feed, pipe)
	tremove(pipe.jobs, 1).pieces = nil
	if pipe.jobs[1] then return end
	for at, other in ipairs(feed.pipes) do
		if other == pipe then return tremove(feed.pipes, at) end
	end
end

-- Refused pieces in this frame. A `done` that sends again after each refusal would never let the frame end.
local frame, refusals = nil, 0
local function refused()
	local now = GetTime()
	if frame ~= now then frame, refusals = now, 0 end
	refusals = refusals + 1
end

-- Gives ChatThrottleLib the next piece of the message at the head of `pipe`.
local function hand(feed, pipe, job, prio, now)
	local CTL, piece = ChatThrottleLib, job.pieces[job.handed + 1]
	if type(CTL) ~= "table" or type(CTL.SendAddonMessage) ~= "function" then
		job.refusal = job.refusal or "nolib"
		refused()
		leavePipe(feed, pipe)
		return settle(job)
	end
	-- all the accounts before the call: it may answer before it returns
	if feed.out == 0 then feed.at = now end
	feed.out, feed.prio, feed.held[job] = feed.out + 1, prio, true
	job.handed, job.at, job.sentAs = job.handed + 1, now, prio
	if not job.pieces[job.handed + 1] then leavePipe(feed, pipe) end
	local answered = false      -- one answer for each piece, or the accounts would be wrong for ever
	local ok, err = pcall(CTL.SendAddonMessage, CTL, prio, job.prefix, piece, job.dist, job.target,
		job.prefix .. "\t" .. job.dist, function(_, didSend, result)
			if answered then return end
			answered = true
			lib._OnPiece(job, didSend, result)
		end)
	if ok then return end
	if not answered then
		answered = true
		feed.out, job.handed = max(0, feed.out - 1), job.handed - 1
		if job.answered >= job.handed then feed.held[job] = nil end
	end
	refused()
	job.refusal = job.refusal or "error: " .. sub(tostring(err), 1, 80)
	if job.pieces then leavePipe(feed, pipe) end
	settle(job)
end

-- True when the other feed of the prefix has waited too long for an answer: if the client counts the whispers with the
-- rest, ChatThrottleLib may be giving every place to this one. If waiting does not help, this one goes on.
local function mustYield(feed, now)
	local whisper = feed.name == feedName(feed.prefix, true)
	local other = lib.feeds[feedName(feed.prefix, not whisper)]
	return other and other.out > 0 and now - other.at >= PATIENCE and now - other.at < 3 * PATIENCE
end

-- After too many refusals in one frame the feed rests until the next one.
local function mustRest(feed, now)
	if frame ~= now or refusals < REFUSALS then return false end
	feed.resting = true
	C_Timer.After(0, function()
		feed.resting = nil
		lib._Feed(feed)
	end)
	return true
end

-- A receiver forgets a message that stops for two minutes: to send the rest of it would be useless.
local function forgotten(job, now)
	return job.answered > 0 and now - (job.passed or job.at) >= lib.STALL
end

-- Hands pieces until ChatThrottleLib holds WINDOW of them. It has no clock: the next piece goes when one is answered.
-- A loop and not a recursion, as in pump. All that ChatThrottleLib holds has one priority: it cannot prefer another one.
function lib._Feed(feed)
	if feed.busy or feed.resting then return end
	feed.busy = true
	while feed.out < WINDOW do
		local now = GetTime()
		local at, late = nextPipe(feed, now)
		if not at or mustYield(feed, now) or mustRest(feed, now) then break end
		local pipe = feed.pipes[at]
		local job = pipe.jobs[1]
		-- behind what is left of a stalled message, in the same queue of ChatThrottleLib: they cannot mix
		local left = job.lane and lib.leftovers[job.lane.key]
		local prio = left and left.prio or job.prio
		if forgotten(job, now) then
			lib._Stall(job)
		elseif feed.out > 0 and feed.prio ~= prio then
			break
		else
			feed.turn = late and 0 or feed.turn + 1
			tinsert(feed.pipes, tremove(feed.pipes, at))
			pipe.at = now
			hand(feed, pipe, job, prio, now)
		end
	end
	feed.busy = nil
	if feed.out == 0 and not feed.pipes[1] and lib.feeds[feed.name] == feed then lib.feeds[feed.name] = nil end
end

-- Both feeds of a prefix: one may have waited for the other.
local function feedAll(prefix)
	for _, whisper in ipairs({ false, true }) do
		local feed = lib.feeds[feedName(prefix, whisper)]
		if feed then lib._Feed(feed) end
	end
end

function lib._OnPiece(job, didSend, result)
	local now = GetTime()
	local late = forgotten(job, now)
	job.answered, job.at, job.passed = job.answered + 1, now, now
	local feed = lib.feeds[job.feed]
	if feed and feed.held[job] then
		feed.out, feed.at = max(0, feed.out - 1), now
		if job.answered >= job.handed then feed.held[job] = nil end
	end
	-- an old ChatThrottleLib answers nothing (taken as sent) or a boolean, a newer one the code too
	if type(result) ~= "number" then result = didSend == false and GENERAL_ERROR or 0 end
	if result ~= 0 then refused() end
	if job.finished then
		local left = job.leftover
		if left then
			left.left = left.left - 1
			if left.left <= 0 and lib.leftovers[left.key] == left then lib.leftovers[left.key] = nil end
		end
	elseif late then
		lib._Stall(job)
	else
		if result ~= 0 and not job.refusal then job.refusal = result end
		settle(job)
	end
	feedAll(job.prefix)
end

-- Puts a message behind those of its priority and distribution that are leaving.
function lib._Dispatch(job)
	local feed, now = feedOf(job), GetTime()
	job.at, job.handed, job.feed = now, 0, feed.name
	local pipe = pipeOf(feed.name, job)
	if not pipe then
		pipe = { rank = RANK[job.prio], dist = job.dist, at = now, jobs = {} }
		tinsert(feed.pipes, pipe)
	end
	tinsert(pipe.jobs, job)
	lib._Feed(feed)
end

-- The feed waits no more for the answers about `job`.
local function release(feed, job)
	feed.held[job] = nil
	feed.out = max(0, feed.out - (job.handed - job.answered))
end

-- No answer for too long: the rest of the message will not leave, what was handed still may.
function lib._Stall(job)
	if job.finished then return end
	local feed, left = lib.feeds[job.feed], (job.handed or 0) - job.answered
	if feed then
		if feed.held[job] then release(feed, job) end
		for _, pipe in ipairs(feed.pipes) do
			if pipe.jobs[1] == job then
				leavePipe(feed, pipe)
				break
			end
		end
	end
	if job.lane and left > 0 then
		local key = job.lane.key
		job.leftover = lib.leftovers[key] or { key = key, prio = job.sentAs or job.prio, left = 0 }
		job.leftover.left = job.leftover.left + left
		lib.leftovers[key] = job.leftover
	end
	finish(job, "stalled")
	feedAll(job.prefix)
end

-- MINOR 2 gave whole messages to ChatThrottleLib. Those it still holds count as handed, and the new ones wait for them.
local function adopt(job)
	if job.finished or job.feed or not job.handed or job.handed <= job.answered then return end
	local feed = feedOf(job)
	feed.out, feed.prio, feed.held[job] = feed.out + job.handed - job.answered, false, true
	job.feed, job.adopted = feed.name, true
end

for _, lane in pairs(lib.lanes) do if lane.active then adopt(lane.active) end end
for job in pairs(lib.unanswered) do adopt(job) end

-- The message of `key` that waits in the lane, taken out of it, and the place it had.
local function takeWaiting(lane, key)
	for at, job in ipairs(lane.waiting) do
		if job.key == key then return tremove(lane.waiting, at), at end
	end
end

-- Puts `job` where it waits. A replacement of the same priority takes the place of `old`; anything else goes behind
-- those of its priority. job.ahead marks a message of one piece that waits only for the older one of its key: it stays
-- at the head, whatever arrives later.
local function enter(lane, job, short, old, place)
	local at
	if short then
		at, job.ahead = 1, true
	elseif old and not old.ahead and old.prio == job.prio then
		at = place
	else
		local head = lane.waiting[1] and lane.waiting[1].ahead and 2 or 1
		at = #lane.waiting + 1
		while at > head and RANK[lane.waiting[at - 1].prio] > RANK[job.prio] do at = at - 1 end
	end
	tinsert(lane.waiting, at, job)
end

function lib:Send(prefix, text, dist, target, prio, done, key)
	local reg = lib.prefixes[prefix]
	if not reg then error(MAJOR .. ": Send: the prefix is not registered", 2) end
	if type(text) ~= "string" or type(dist) ~= "string" then error(MAJOR .. ": Send: text and dist must be strings", 2) end
	if key ~= nil and type(key) ~= "string" then error(MAJOR .. ": Send: the key must be a string or nil", 2) end
	local job = { prefix = prefix, pieces = lib.Frame(text, reg.wireLimit), dist = dist, target = target,
		prio = RANK[prio] and prio or "NORMAL", done = done, key = key, answered = 0, onError = reg.onError }
	local short = #job.pieces == 1
	local name = prefix .. "\t" .. dist .. "\t" .. lower(tostring(target or ""))
	local lane = lib.lanes[name]

	local old, place, leaving
	if lane and key ~= nil then
		old, place = takeWaiting(lane, key)
		local active = lane.active
		leaving = active and not active.finished and active.key == key
	end

	if short and not leaving then
		lib._Dispatch(job)
		-- it has no lane: here is where the sweep finds it, if the answer did not come inside Send
		if not job.finished then
			lib.unanswered[job] = true
			lib._Schedule()
		end
	else
		if not lane then
			lane = { key = name, prefix = prefix, waiting = {} }
			lib.lanes[name] = lane
		end
		job.lane = lane
		if lane.active then reg.stats.waited = reg.stats.waited + 1 end
		enter(lane, job, short, old, place)
		pump(lane)
		lib._Schedule()
	end
	-- last: a `done` that calls Send again must find the newer message already in its place, or gone
	if old then
		old.pieces = nil
		finish(old, "replaced")
	end
	return job
end

-- Withdraws a message that still waits. What was given to ChatThrottleLib is not taken back.
function lib:Cancel(handle)
	local lane = type(handle) == "table" and handle.lane
	if not lane then return false end
	for at, job in ipairs(lane.waiting) do
		if job == handle then
			-- the lane stays: something waits only while another message is active
			tremove(lane.waiting, at)
			job.pieces = nil
			finish(job, "cancelled")
			return true
		end
	end
	return false
end

---------------------------------------------------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------------------------------------------------
-- AceComm's copy of a message of ours. Its spool uses the same key; it ignores the later pieces of a missing one.
local function forgetAceCopy(prefix, key)
	local ace = LibStub:GetLibrary("AceComm-3.0", true)
	local spool = ace and ace.multipart_spool
	if type(spool) ~= "table" or spool[key] == nil then return end
	local events = ace.callbacks and ace.callbacks.events
	local users = type(events) == "table" and rawget(events, prefix)   -- rawget: the table makes what it has not
	if users and next(users) then return end
	spool[key] = nil
end

local function deliver(prefix, reg, text, dist, sender)
	reg.stats.received = reg.stats.received + 1
	xpcall(reg.fn, handlerOf(reg.onError, prefix), text, dist, sender)   -- the client's xpcall passes the arguments on
end

-- Room for one more message of `prefix`: the one silent for the longest time goes.
local function makeRoom(prefix, reg)
	local n, oldest = 0, nil
	for key, stream in pairs(lib.streams) do
		if stream.prefix == prefix then
			n = n + 1
			if not oldest or stream.at < lib.streams[oldest].at then oldest = key end
		end
	end
	if n >= reg.maxStreams then
		lib.streams[oldest] = nil
		reg.stats.evicted = reg.stats.evicted + 1
		forgetAceCopy(prefix, oldest)
	end
end

function lib._OnMessage(prefix, message, dist, sender)
	if isSecret(prefix) then return end
	local reg = lib.prefixes[prefix]
	if not reg or isSecret(message) or isSecret(dist) or isSecret(sender) then return end
	sender = Ambiguate(sender, "none")
	local control = byte(message, 1)
	if not control or control == 0 or control > 9 then return deliver(prefix, reg, message, dist, sender) end
	if control == ESCAPE then return deliver(prefix, reg, sub(message, 2), dist, sender) end
	if control > ESCAPE then return end

	local stats, key, piece = reg.stats, prefix .. "\t" .. dist .. "\t" .. sender, sub(message, 2)
	local stream = lib.streams[key]
	if control == FIRST then
		if stream then stats.crossed = stats.crossed + 1 else makeRoom(prefix, reg) end
		stream = { prefix = prefix, parts = {}, bytes = 0 }
		lib.streams[key] = stream
		lib._Schedule()
	end
	forgetAceCopy(prefix, key)
	if not stream then
		stats.orphans = stats.orphans + 1
		return
	end
	stream.at, stream.bytes = GetTime(), stream.bytes + #piece
	if stream.bytes > reg.maxBytes then
		lib.streams[key] = nil
		stats.oversize = stats.oversize + 1
		return
	end
	if piece ~= "" then stream.parts[#stream.parts + 1] = piece end
	if control == LAST then
		lib.streams[key] = nil
		return deliver(prefix, reg, concat(stream.parts), dist, sender)
	end
end

---------------------------------------------------------------------------------------------------------------------
-- What never ended
---------------------------------------------------------------------------------------------------------------------
function lib._Sweep()
	local now = GetTime()
	for key, stream in pairs(lib.streams) do
		local reg = lib.prefixes[stream.prefix]
		if not reg or now - stream.at >= reg.timeout then
			lib.streams[key] = nil
			count(stream.prefix, "expired")
			forgetAceCopy(stream.prefix, key)
		end
	end
	-- finish() may change lib.lanes and lib.unanswered: first look, then act
	local stalled = {}
	local function look(job)
		-- what waits here for its first turn is not stalled; one with no account was left by an error in the middle
		if job.handed and not forgotten(job, now) and (job.handed <= job.answered or now - job.at < lib.STALL) then return end
		-- MINOR 2 handed a message behind another priority: its turn comes while the others are answered
		local feed = job.adopted and job.answered == 0 and lib.feeds[job.feed]
		if feed and now - feed.at < lib.STALL then return end
		stalled[#stalled + 1] = job
	end
	for _, lane in pairs(lib.lanes) do if lane.active then look(lane.active) end end
	for job in pairs(lib.unanswered) do look(job) end
	-- a sweep runs inside nothing: what says that something is running was left by an error in the middle
	local stopped = {}
	for _, lane in pairs(lib.lanes) do
		lane.pumping = nil
		if not lane.active then stopped[#stopped + 1] = lane end
	end
	for _, lane in ipairs(stopped) do pump(lane) end
	for _, feed in pairs(lib.feeds) do
		feed.busy, feed.resting = nil, nil
		-- ended by the older copy that was running when this one loaded
		for job in pairs(feed.held) do if job.finished then release(feed, job) end end
	end
	for _, job in ipairs(stalled) do lib._Stall(job) end
	local prefixes = {}
	for _, feed in pairs(lib.feeds) do prefixes[feed.prefix] = true end
	for prefix in pairs(prefixes) do feedAll(prefix) end
	lib._Schedule()
end

function lib._Schedule()
	if lib.scheduled or not (next(lib.streams) or next(lib.lanes) or next(lib.unanswered) or next(lib.feeds)) then return end
	lib.scheduled = true
	C_Timer.After(lib.SWEEP, function()
		lib.scheduled = nil
		lib._Sweep()
	end)
end

lib.frame:SetScript("OnEvent", function(_, _, prefix, message, dist, sender) lib._OnMessage(prefix, message, dist, sender) end)
lib.frame:RegisterEvent("CHAT_MSG_ADDON")
