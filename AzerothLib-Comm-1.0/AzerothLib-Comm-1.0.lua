-- AzerothLib-Comm-1.0: long addon messages over ChatThrottleLib, in the wire format of AceComm-3.0. Lua 5.1.
-- Copyright (c) 2026 Finland6738. MIT License: https://github.com/Finland6738/azeroth-lib/blob/main/LICENSE
-- It needs LibStub and the global ChatThrottleLib, which every addon of the client shares: this library never replaces it.
--
--   local Comm = LibStub("AzerothLib-Comm-1.0")
--   Comm:Register(prefix, fn [, opts])   -> true, or false and "prefix" | "handler" | "taken" | "client"
--       fn(text, dist, sender) for every whole message
--       opts = { maxBytes (65536), timeout (120 s without a piece), maxStreams (64), wireLimit (255 - #prefix) }
--   Comm:Unregister(prefix)              -> true when it was registered
--   Comm:Send(prefix, text, dist, target, prio, done, key) -> a handle for Cancel; prio = "ALERT" | "NORMAL" | "BULK"
--       done(result) once, when the last piece has left: 0, else the first refusal of the client (a code), or a text
--       when the message did not reach the client ("nolib", "error: ..."), when nothing was answered for STALL seconds
--       ("stalled": it may still leave) or when it was withdrawn while it waited ("replaced", "cancelled")
--       key: a newer message with the same key, prefix, dist and target replaces the one that waits
--   Comm:Cancel(handle)                  -> true when the message was waiting and will not leave, false when too late
--   Comm.Frame(text, limit)              -> the pieces of a text; limit is the wireLimit of its prefix
--   Comm:Stats(prefix)                   -> a copy of the counters of a registered prefix
--
-- What it does that AceComm-3.0 does not (docs/adr/0001):
--   * a receiver puts together one message per prefix, distribution and sender, and the first piece of another one
--     throws the waiting one away. ChatThrottleLib sends the pieces of different priorities in turns, so two long
--     messages could cross and both be lost. Here a lane (prefix, distribution, target) carries one long message at a
--     time and the others wait, the highest priority first. Messages of one piece do not wait: they cross nothing
--     (except one with a key while an older one of that key is leaving: it goes next, so as not to arrive before it);
--   * a message that never ends is forgotten after `timeout`, and one longer than `maxBytes` at once;
--   * AceComm, when any addon loads it, keeps the pieces of every prefix, its own or not, and for ever. Its copies of the
--     prefixes registered here are removed, unless somebody registered the same prefix with AceComm too.
-- The wire format has no message number: a piece lost on the way still gives a wrong text. The codec above must check it.
local MAJOR, MINOR = "AzerothLib-Comm-1.0", 2
local lib = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then return end

local type, pairs, ipairs, pcall, xpcall, tostring, next, rawget = type, pairs, ipairs, pcall, xpcall, tostring, next, rawget
local sub, byte, find, lower, concat = string.sub, string.byte, string.find, string.lower, table.concat
local tinsert, tremove = table.insert, table.remove

local FIRST, NEXT, LAST, ESCAPE = 1, 2, 3, 4                    -- the first byte of a piece; 5 to 9 are reserved
local C_FIRST, C_NEXT, C_LAST, C_ESCAPE = "\001", "\002", "\003", "\004"
local RANK = { ALERT = 1, NORMAL = 2, BULK = 3 }
local GENERAL_ERROR = 9

lib.SWEEP = 15      -- seconds between two looks at what waits; the timer runs only while something does
lib.STALL = 120     -- seconds without an answer of ChatThrottleLib before a message is "stalled"

-- What a newer MINOR finds and goes on with.
lib.prefixes = lib.prefixes or {}     -- prefix -> { fn, maxBytes, timeout, maxStreams, wireLimit, stats }
lib.streams = lib.streams or {}       -- prefix \t dist \t sender -> { prefix, parts, bytes, at }
lib.lanes = lib.lanes or {}           -- prefix \t dist \t target -> { key, active = job, waiting = { job, ... } }
-- A job is also the handle Send returns. job.key is the caller's (lane.key is the name of the lane).
lib.unanswered = lib.unanswered or {} -- job -> true: a message with no lane whose answer has not come yet
lib.frame = lib.frame or CreateFrame("Frame")

local function raise(err)
	geterrorhandler()(err)
	return err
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
	C_ChatInfo.RegisterAddonMessagePrefix(prefix)
	opts = opts or {}
	lib.prefixes[prefix] = {
		fn = fn, maxBytes = opts.maxBytes or 65536, timeout = opts.timeout or 120, maxStreams = opts.maxStreams or 64,
		-- careful on purpose: room for the prefix, in case a client counts it in its 255 bytes
		wireLimit = opts.wireLimit or (255 - #prefix), stats = newStats(),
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
	if type(job.done) == "function" then xpcall(job.done, raise, result) end
	local lane = job.lane
	if lane and lane.active == job then
		lane.active = nil
		pump(lane)
	end
end

-- A lane stays busy until every piece handed over was answered, also after a refusal: the other pieces still leave.
local function settle(job)
	if job.handed and job.answered >= job.handed then finish(job, job.refusal or 0) end
end

function lib._OnPiece(job, didSend, result)
	job.answered, job.at = job.answered + 1, GetTime()
	-- an old ChatThrottleLib answers nothing (taken as sent) or a boolean, a newer one the code too
	if type(result) ~= "number" then result = didSend == false and GENERAL_ERROR or 0 end
	if result ~= 0 and not job.refusal then job.refusal = result end
	settle(job)
end

function lib._Dispatch(job)
	job.at = GetTime()
	local CTL = ChatThrottleLib
	if type(CTL) ~= "table" or type(CTL.SendAddonMessage) ~= "function" then return finish(job, "nolib") end
	local function onPiece(_, didSend, result) lib._OnPiece(job, didSend, result) end
	local handed = 0
	for _, piece in ipairs(job.pieces) do
		local ok, err = pcall(CTL.SendAddonMessage, CTL, job.prio, job.prefix, piece, job.dist, job.target,
			job.prefix .. "\t" .. job.dist, onPiece)
		if not ok then
			job.refusal = job.refusal or "error: " .. sub(tostring(err), 1, 80)
			break
		end
		handed = handed + 1
	end
	job.handed, job.pieces = handed, nil
	settle(job)
end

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
		prio = RANK[prio] and prio or "NORMAL", done = done, key = key, answered = 0 }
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

local function deliver(reg, text, dist, sender)
	reg.stats.received = reg.stats.received + 1
	xpcall(reg.fn, raise, text, dist, sender)   -- the client's xpcall passes the arguments on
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
	if issecretvalue and (issecretvalue(prefix) or issecretvalue(message) or issecretvalue(dist) or issecretvalue(sender)) then
		return
	end
	local reg = lib.prefixes[prefix]
	if not reg then return end
	sender = Ambiguate(sender, "none")
	local control = byte(message, 1)
	if not control or control == 0 or control > 9 then return deliver(reg, message, dist, sender) end
	if control == ESCAPE then return deliver(reg, sub(message, 2), dist, sender) end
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
		return deliver(reg, concat(stream.parts), dist, sender)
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
	for _, lane in pairs(lib.lanes) do
		if lane.active and now - lane.active.at >= lib.STALL then stalled[#stalled + 1] = lane.active end
	end
	for job in pairs(lib.unanswered) do
		if now - job.at >= lib.STALL then stalled[#stalled + 1] = job end
	end
	for _, job in ipairs(stalled) do finish(job, "stalled") end
	lib._Schedule()
end

function lib._Schedule()
	if lib.scheduled or not (next(lib.streams) or next(lib.lanes) or next(lib.unanswered)) then return end
	lib.scheduled = true
	C_Timer.After(lib.SWEEP, function()
		lib.scheduled = nil
		lib._Sweep()
	end)
end

lib.frame:SetScript("OnEvent", function(_, _, prefix, message, dist, sender) lib._OnMessage(prefix, message, dist, sender) end)
lib.frame:RegisterEvent("CHAT_MSG_ADDON")
