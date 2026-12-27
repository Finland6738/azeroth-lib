-- AzerothLib-Timers-1.0: delayed and repeated calls that can always be cancelled, and work kept until combat ends.
-- Lua 5.1, no dependency but LibStub.
-- Copyright (c) 2026 Finland6738. MIT License: https://github.com/Finland6738/azeroth-lib/blob/main/LICENSE
--
--   local timers = LibStub("AzerothLib-Timers-1.0"):New("MyAddon", opts)
--   timers:After(seconds, fn [, key])    fn() once; what waits with the same key is cancelled, so the wait starts again
--   timers:Within(seconds, fn, key)      fn() once, at most `seconds` after the first of the calls with this key
--   timers:Every(seconds, fn [, key])    fn() again and again; what waits with the same key is cancelled
--   timers:AfterCombat(fn [, key])       fn() now when out of combat, else when combat ends
--       all return a handle, or nil when the client cannot do it: fn is then neither kept nor run. Wrong arguments raise.
--   handle:Cancel()                      -> true when it waited: fn will not run (any more)
--   handle:Waiting()                     -> true while fn will still run
--   timers:Cancel(key), timers:Waiting(key)   the same for what waits with a key
--   timers:DebugLines(), timers.errors, timers.errorCount
--
--   opts (all optional):
--     onError      fn(err, key), called while the stack of the error is still there
--     cleanError   fn(err) -> the text kept in timers.errors
--     quietErrors  true: errors never go to the game's error handler, only to timers.errors and onError
--     onMeasure    fn(ms, key, fn), after each call; not called where the client has no debugprofilestop
--     maxFailures  a repetition that raises this many times in a row stops, which is one more error, with kind = "stopped"
--                  in timers.errors. Without it a repetition never stops by itself
--
-- Rules (docs/adr/0005):
--   * every addon has its own timers and its own keys: nothing is shared between addons but the code;
--   * the client's own handle is never looked at: on WoW Forever it is a userdata. A cancelled call does not run, also
--     when the client goes on with its timer;
--   * a repetition is a chain of single timers of the client, so nothing goes on after Cancel. It keeps its beat, and one
--     that falls behind runs once and not many times in a row;
--   * a callback that raises stops neither its own repetition (but for maxFailures) nor anything else; each distinct
--     error text goes once to the game's error handler (never with quietErrors).
local MAJOR, MINOR = "AzerothLib-Timers-1.0", 3
local lib = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then return end

local type, tostring, pairs, ipairs, pcall, xpcall, error = type, tostring, pairs, ipairs, pcall, xpcall, error
local setmetatable, getmetatable = setmetatable, getmetatable
local sort, tinsert, tremove, min, huge = table.sort, table.insert, table.remove, math.min, math.huge

local MAX_ERRORS = 10      -- errors kept in timers.errors
local MAX_LENGTH = 160     -- characters kept of each
local MAX_NAME = 48        -- bytes a name may take, in the lines of DebugLines
local MAX_REPORTED = 50    -- distinct texts sent to the game's handler: a text with a changing value cannot flood it

-- What a newer MINOR finds and goes on with. It fills the method tables again, so what already waits gets its code.
lib.prototype = lib.prototype or {}
lib.meta = lib.meta or { __index = lib.prototype }
lib.handlePrototype = lib.handlePrototype or {}
lib.handleMeta = lib.handleMeta or { __index = lib.handlePrototype }
lib.combat = lib.combat or {}     -- the handles that wait for the end of combat, of every addon, the oldest first
-- lib.fighting: what the last combat event said, nil before the first one
-- A handle: { owner = timers, kind = "after" | "every" | "combat", fn, key, seconds, due, waiting, native, wake, failures }
local Timers, Handle = lib.prototype, lib.handlePrototype

function lib:New(name, opts)
	opts = opts or {}
	local maxFailures = opts.maxFailures
	if type(maxFailures) ~= "number" or not (maxFailures >= 1) then maxFailures = nil end
	local timers = setmetatable({
		name = tostring(name),
		handles = {},                -- handle -> true, everything that waits
		keys = {},                   -- key -> the handle that waits with it
		errors = {}, errorCount = 0,
		reported = {}, reportedCount = 0,
		running = nil,               -- the handle whose fn runs, the innermost one
		onError = opts.onError, cleanError = opts.cleanError, quietErrors = opts.quietErrors, onMeasure = opts.onMeasure,
		maxFailures = maxFailures,
	}, lib.meta)
	timers.trap = function(err) return timers:Trap(err) end
	return timers
end

---------------------------------------------------------------------------------------------------------------------
-- Errors
---------------------------------------------------------------------------------------------------------------------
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

-- The text kept of an error, never more than MAX_LENGTH. A secret one is neither measured nor used as a key.
local function textOf(self, err)
	local ok, text = true, nil
	if self.cleanError then ok, text = pcall(self.cleanError, err) end
	if not ok or type(text) ~= "string" then
		if isSecret(err) then return "<secret>" end
		ok, text = pcall(tostring, err)
		if not ok or type(text) ~= "string" then return "<an error without a text>" end
	end
	if isSecret(text) then return "<secret>" end
	return text:sub(1, MAX_LENGTH)
end

-- A message as DebugLines shows it. One that was cut may end in half a name or half a link: a report made of these lines could not hide
-- it, so the last word goes, or the last bytes of a word too long to be a name, and a link without its end.
local function shown(text)
	if #text < MAX_LENGTH then return text end
	local word = #text:match("[^ \t\n]*$")
	if word > MAX_NAME then word = #text:match("[A-Za-z0-9#'\128-\255-]*$") end
	text = text:sub(1, #text - min(word, MAX_NAME)):gsub("[\192-\255][\128-\191]*$", "")
	local link = text:match("^.*()|H")
	if link and not text:find("|h.-|h", link) then text = text:sub(1, link - 1) end
	return (text:gsub("[ \t\n]+$", ""))
end

local function tell(err) geterrorhandler()(err) end

-- Keeps an error and tells whoever wants to know. It never raises: an error here would hide the first one.
local function record(self, err, key, kind)
	local text = textOf(self, err)
	self.errorCount = self.errorCount + 1
	tinsert(self.errors, { key = key, message = text, kind = kind })
	if #self.errors > MAX_ERRORS then tremove(self.errors, 1) end
	if self.onError then pcall(self.onError, err, key) end
	if self.quietErrors or not geterrorhandler then return end
	if not self.reported[text] and self.reportedCount < MAX_REPORTED then
		self.reported[text], self.reportedCount = true, self.reportedCount + 1
		pcall(tell, err)
	end
end

-- The message handler of every callback.
function Timers:Trap(err)
	record(self, err, self.running and self.running.key)
	return err
end

local function run(handle)
	local self, fn = handle.owner, handle.fn
	local clock, outer = self.onMeasure and debugprofilestop, self.running
	self.running = handle
	local started = clock and clock()
	local ok = xpcall(fn, self.trap)
	if started then pcall(self.onMeasure, clock() - started, handle.key, fn) end
	self.running = outer
	return ok
end

---------------------------------------------------------------------------------------------------------------------
-- What waits
---------------------------------------------------------------------------------------------------------------------
local function newHandle(self, kind, fn, key, seconds)
	return setmetatable({ owner = self, kind = kind, fn = fn, key = key, seconds = seconds, waiting = false }, lib.handleMeta)
end

local function enter(handle)
	local self, key = handle.owner, handle.key
	handle.waiting, self.handles[handle] = true, true
	if key ~= nil then self.keys[key] = handle end
end

local function leave(handle)
	local self, key = handle.owner, handle.key
	handle.waiting, handle.native, self.handles[handle] = false, nil, nil
	if key ~= nil then self.keys[key] = nil end   -- a handle that waits is always the one of its key
end

local function cancelNative(native) native:Cancel() end

function Handle:Cancel()
	if not self.waiting then return false end
	local native = self.native
	leave(self)
	if self.kind == "combat" then
		for at, handle in ipairs(lib.combat) do
			if handle == self then tremove(lib.combat, at) break end
		end
	elseif native ~= nil then
		pcall(cancelNative, native)   -- it may have no Cancel: the wake of a handle that left does nothing
	end
	return true
end

function Handle:Waiting() return self.waiting end

-- What `what` stands for: a handle of this addon, or the one that waits with a key.
local function find(self, what)
	if what == nil then return nil end
	if type(what) == "table" and getmetatable(what) == lib.handleMeta then return what.owner == self and what or nil end
	return self.keys[what]
end

function Timers:Cancel(key)
	local handle = find(self, key)
	return handle ~= nil and handle:Cancel()
end

function Timers:Waiting(key)
	local handle = find(self, key)
	return handle ~= nil and handle.waiting
end

---------------------------------------------------------------------------------------------------------------------
-- Timers
---------------------------------------------------------------------------------------------------------------------
-- level 3: the error names the line that called the public function
local function check(where, seconds, fn, key)
	if type(seconds) ~= "number" or seconds ~= seconds or seconds == huge then
		error(MAJOR .. ": " .. where .. ": the seconds must be a finite number", 3)
	end
	if type(fn) ~= "function" then error(MAJOR .. ": " .. where .. ": fn must be a function", 3) end
	if key ~= key or (type(key) == "table" and getmetatable(key) == lib.handleMeta) then
		error(MAJOR .. ": " .. where .. ": NaN and a handle cannot be a key", 3)
	end
end

-- What a function of the client answers: true and the answer, or false when it raises or the answer is secret.
local function ask(fn)
	local ok, answer = pcall(fn)
	return ok and not isSecret(answer), answer
end

-- the client's clock, or nil when it has none or does not say
local function now()
	if type(GetTime) ~= "function" then return nil end
	local ok, time = ask(GetTime)
	if ok and type(time) == "number" and time == time then return time end
end

-- Asks the client for one call of handle.wake. True when the client did not refuse: what it returns says nothing, and
-- taking a userdata for "no timer" once started a new ticker at every pass.
local function arm(handle, seconds)
	local client = C_Timer
	local start = type(client) == "table" and (client.NewTimer or client.After)
	if type(start) ~= "function" then return false end
	if not handle.wake then handle.wake = function() lib._Wake(handle) end end
	local ok, native = pcall(start, seconds > 0 and seconds or 0, handle.wake)
	if ok then handle.native = native end
	return ok
end

-- The client's timer of a handle is over. The next one of a repetition is asked for before fn runs, so whatever
-- happens in fn the repetition goes on, and fn can cancel it.
function lib._Wake(handle)
	if not handle.waiting then return end
	if handle.kind == "every" then
		local time, wait = now(), handle.seconds
		if time and handle.due then
			handle.due = handle.due + handle.seconds
			if handle.due <= time then handle.due = time + handle.seconds end   -- behind: the passes missed are not made up
			wait = handle.due - time
		end
		if not arm(handle, wait) then
			leave(handle)
			record(handle.owner, "the client refused the next timer of a repetition", handle.key)
		end
	else
		leave(handle)
	end
	local ok, most = run(handle), handle.owner.maxFailures
	if handle.kind ~= "every" or not most then return end
	handle.failures = not ok and (handle.failures or 0) + 1 or nil
	if not ok and handle.failures >= most and handle:Cancel() then      -- not when fn already cancelled it
		record(handle.owner, ("the repetition stopped: %d error(s) in a row"):format(handle.failures), handle.key, "stopped")
	end
end

local function start(self, kind, seconds, fn, key)
	local handle, time = newHandle(self, kind, fn, key, seconds), now()
	if not arm(handle, seconds) then return nil end
	handle.due = time and time + seconds
	self:Cancel(key)
	enter(handle)
	return handle
end

function Timers:After(seconds, fn, key)
	check("After", seconds, fn, key)
	return start(self, "after", seconds, fn, key)
end

function Timers:Every(seconds, fn, key)
	check("Every", seconds, fn, key)
	if seconds <= 0 then error(MAJOR .. ": Every: the seconds must be more than 0", 2) end
	return start(self, "every", seconds, fn, key)
end

function Timers:Within(seconds, fn, key)
	check("Within", seconds, fn, key)
	if key == nil then error(MAJOR .. ": Within: it needs a key", 2) end
	local waiting, time = self.keys[key], now()
	if waiting and waiting.kind == "after" and not (time and waiting.due and waiting.due > time + seconds) then
		waiting.fn = fn
		return waiting
	end
	return start(self, "after", seconds, fn, key)
end

---------------------------------------------------------------------------------------------------------------------
-- The end of combat
---------------------------------------------------------------------------------------------------------------------
-- true, false, or nil when the client does not say
local function lockdown()
	if type(InCombatLockdown) ~= "function" then return nil end
	local ok, answer = ask(InCombatLockdown)
	if not ok then return nil end
	return answer and true or false
end

-- The event is asked first: the lockdown may still be off while PLAYER_REGEN_DISABLED is delivered. The lockdown answers
-- after a /reload in combat, when no event was seen.
local function inCombat() return lib.fighting or lockdown() or false end

function Timers:AfterCombat(fn, key)
	check("AfterCombat", 0, fn, key)
	if not inCombat() then
		self:Cancel(key)
		local handle = newHandle(self, "combat", fn, key)
		run(handle)
		return handle
	end
	if not lib.listening then return nil end
	local waiting = key ~= nil and self.keys[key]
	if waiting and waiting.kind == "combat" then
		waiting.fn = fn
		return waiting
	end
	self:Cancel(key)
	local handle = newHandle(self, "combat", fn, key)
	enter(handle)
	tinsert(lib.combat, handle)
	return handle
end

function lib._OnEvent(event)
	if event == "PLAYER_REGEN_DISABLED" then
		lib.fighting = true
		return
	end
	-- a loading screen: only in case the end of the fight was not told
	if event == "PLAYER_ENTERING_WORLD" and lockdown() ~= false then return end
	lib.fighting = false
	-- combat may start again meanwhile: the others keep their place for the next end
	while lib.combat[1] and not lib.fighting do
		local handle = tremove(lib.combat, 1)
		leave(handle)
		run(handle)
	end
end

-- Here and not at the first AfterCombat: the start of a fight must be heard. A client that lacks any of this still loads.
if type(CreateFrame) == "function" then
	lib.frame = lib.frame or CreateFrame("Frame")
	lib.frame:SetScript("OnEvent", function(_, event) lib._OnEvent(event) end)
	for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED" }) do
		local ok, registered = pcall(lib.frame.RegisterEvent, lib.frame, event)
		if event == "PLAYER_REGEN_ENABLED" then lib.listening = ok and registered ~= false end
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Looking inside
---------------------------------------------------------------------------------------------------------------------
function Timers:DebugLines()
	local lines, waiting = {}, 0
	for handle in pairs(self.handles) do
		waiting = waiting + 1
		local how = handle.kind == "combat" and "after combat" or ("%s %g s"):format(handle.kind, handle.seconds)
		lines[#lines + 1] = ("%s: %s"):format(handle.key == nil and "-" or tostring(handle.key), how)
	end
	sort(lines)
	tinsert(lines, 1, ("Timers: %d waiting, %d error(s)"):format(waiting, self.errorCount))
	for _, e in ipairs(self.errors) do lines[#lines + 1] = ("  error in %s: %s"):format(tostring(e.key or "-"), shown(e.message)) end
	return lines
end
