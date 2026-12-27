-- AzerothLib-Bus-1.0: publish/subscribe inside one addon. Lua 5.1, no dependency but LibStub.
-- Copyright (c) 2026 Finland6738. MIT License: https://github.com/Finland6738/azeroth-lib/blob/main/LICENSE
--
--   local bus = LibStub("AzerothLib-Bus-1.0"):New("MyAddon", opts)
--   bus:On(event, fn [, owner])     -> true, or false (bad arguments, or the same fn and owner already listen)
--   bus:Off(event, fn)              -> true when a listener was removed
--   bus:OffOwner(owner [, event])   -> how many listeners of `owner` were removed (of every event without `event`)
--   bus:Emit(event, ...)            -> how many listeners ran without an error
--   bus:EmitPaced(pause, event, ...)   the same, calling pause() between two listeners (Emit when pause is no function)
--   bus:Emitting(event)             -> true while a listener of `event` runs, also through the events it emits itself
--   bus:Count(event), bus:DebugLines(), bus.errors, bus.errorCount
--
--   opts (all optional):
--     passEvent    true: listeners get (event, ...) and not (...)
--     accept       fn(event, ...) -> false: the event is not delivered (paused addon, secret values, ...)
--     onError      fn(err, event), called while the stack of the error is still there
--     cleanError   fn(err) -> the text kept in bus.errors
--     quietErrors  true: errors never go to the game's error handler, only to bus.errors and onError
--     onMeasure    fn(ms, event, fn, owner), after each listener; not called where the client has no debugprofilestop
--     events       { NAME = true, ... }: On and Emit of another name work, and are recorded as an error; its entry in
--                  bus.errors has kind = "unknown"
--
-- Rules:
--   * every addon has its own bus: nothing is shared between addons but the code;
--   * a listener that raises never stops the others; each distinct error text goes once to the game's error handler
--     (never with quietErrors);
--   * a listener removed while an event is being delivered does not run any more, not even in that delivery; one added
--     meanwhile runs from the next Emit. The same holds during the pauses of EmitPaced;
--   * a paused delivery holds nothing: the same event may be emitted meanwhile, to every listener, and the first
--     delivery then goes on with its own arguments. One that is never resumed leaves nothing behind;
--   * Emit creates no table: the lists are replaced by On and Off, never changed in place.
local MAJOR, MINOR = "AzerothLib-Bus-1.0", 3
local lib = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then return end

local type, tostring, pairs, ipairs, pcall, xpcall, setmetatable = type, tostring, pairs, ipairs, pcall, xpcall, setmetatable
local sort, tinsert, tremove, min = table.sort, table.insert, table.remove, math.min

local MAX_ERRORS = 10      -- errors kept in bus.errors
local MAX_LENGTH = 160     -- characters kept of each
local MAX_NAME = 48        -- bytes a name may take, in the lines of DebugLines
local MAX_REPORTED = 50    -- distinct texts sent to the game's handler: a text with a changing value cannot flood it

-- A newer MINOR fills the same two tables again, so the buses already made get the new methods.
lib.prototype = lib.prototype or {}
lib.meta = lib.meta or { __index = lib.prototype }
local Bus = lib.prototype

function lib:New(name, opts)
	opts = opts or {}
	local bus = setmetatable({
		name = tostring(name),
		listeners = {},              -- event -> array of { fn, owner, off }, never changed in place
		errors = {}, errorCount = 0,
		reported = {}, reportedCount = 0,
		emitting = nil,              -- the event being delivered, the innermost one
		waiting = {},                -- event -> how many deliveries of it wait for the end of one nested in them
		passEvent = opts.passEvent, accept = opts.accept, onError = opts.onError, cleanError = opts.cleanError,
		quietErrors = opts.quietErrors, onMeasure = opts.onMeasure, events = opts.events,
	}, lib.meta)
	bus.trap = function(err) return bus:Trap(err) end
	return bus
end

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
local function record(self, err, event, kind)
	local text = textOf(self, err)
	self.errorCount = self.errorCount + 1
	tinsert(self.errors, { event = event, message = text, kind = kind })
	if #self.errors > MAX_ERRORS then tremove(self.errors, 1) end
	if self.onError then pcall(self.onError, err, event) end
	if self.quietErrors or not geterrorhandler then return end
	if not self.reported[text] and self.reportedCount < MAX_REPORTED then
		self.reported[text], self.reportedCount = true, self.reportedCount + 1
		pcall(tell, err)
	end
end

-- The message handler of every listener.
function Bus:Trap(err)
	record(self, err, self.emitting)
	return err
end

local function checkName(self, event, where)
	if not self.events[event] then record(self, where .. " of an unknown event: " .. tostring(event), event, "unknown") end
end

function Bus:On(event, fn, owner)
	if type(event) ~= "string" or type(fn) ~= "function" then return false end
	if self.events then checkName(self, event, "On") end
	local new = {}
	for i, entry in ipairs(self.listeners[event] or new) do
		if entry.fn == fn and entry.owner == owner then return false end
		new[i] = entry
	end
	new[#new + 1] = { fn = fn, owner = owner }
	self.listeners[event] = new
	return true
end

-- Removes the entries of `event` whose `field` is `value`.
local function remove(self, event, field, value)
	local list, new, removed = self.listeners[event], {}, 0
	if not list then return 0 end
	for _, entry in ipairs(list) do
		if entry[field] == value then
			entry.off, removed = true, removed + 1
		else
			new[#new + 1] = entry
		end
	end
	if removed > 0 then self.listeners[event] = #new > 0 and new or nil end
	return removed
end

function Bus:Off(event, fn)
	if event == nil or fn == nil then return false end
	return remove(self, event, "fn", fn) > 0
end

function Bus:OffOwner(owner, event)
	if owner == nil then return 0 end
	if event ~= nil then return remove(self, event, "owner", owner) end
	local events, removed = {}, 0
	for name in pairs(self.listeners) do events[#events + 1] = name end
	for _, name in ipairs(events) do removed = removed + remove(self, name, "owner", owner) end
	return removed
end

-- One more (1) or one less (-1) delivery of `event` waits for a nested one. A count of 0 stays in the table: a key that
-- comes and goes costs memory.
local function wait(self, event, change)
	local waiting = self.waiting
	if not waiting then waiting = {} self.waiting = waiting end   -- a bus made by an older copy
	waiting[event] = (waiting[event] or 0) + change
end

-- Runs one listener, with its time for onMeasure. Returns true when it did not raise. Emit calls it only when it has to:
-- without onMeasure it runs the listener itself, which costs half.
local function runOne(self, entry, event, ...)
	local clock, ok = self.onMeasure and debugprofilestop, nil
	local started = clock and clock()
	if self.passEvent then ok = xpcall(entry.fn, self.trap, event, ...) else ok = xpcall(entry.fn, self.trap, ...) end
	if started then pcall(self.onMeasure, clock() - started, event, entry.fn, entry.owner) end
	return ok
end

function Bus:Emit(event, ...)
	if self.events then checkName(self, event, "Emit") end
	local list = self.listeners[event]
	if not list then return 0 end
	if self.accept and not self.accept(event, ...) then return 0 end
	local outer, trap, passEvent, measure, ran = self.emitting, self.trap, self.passEvent, self.onMeasure, 0
	if outer then wait(self, outer, 1) end
	self.emitting = event
	for i = 1, #list do
		local entry = list[i]
		if not entry.off then
			local ok
			-- the client's xpcall passes the arguments on
			if measure then ok = runOne(self, entry, event, ...)
			elseif passEvent then ok = xpcall(entry.fn, trap, event, ...)
			else ok = xpcall(entry.fn, trap, ...) end
			if ok then ran = ran + 1 end
		end
	end
	self.emitting = outer
	if outer then wait(self, outer, -1) end
	return ran
end

function Bus:EmitPaced(pause, event, ...)
	if type(pause) ~= "function" then return self:Emit(event, ...) end
	if self.events then checkName(self, event, "Emit") end
	local list = self.listeners[event]
	if not list then return 0 end
	if self.accept and not self.accept(event, ...) then return 0 end
	local ran, due = 0, false   -- due: a listener ran since the last pause
	for i = 1, #list do
		local entry = list[i]
		if due and not entry.off then
			due = false
			pause()
		end
		if not entry.off then   -- it may have been removed during the pause
			-- set for each listener: what runs in a pause is not inside this delivery
			local outer = self.emitting
			if outer then wait(self, outer, 1) end
			self.emitting = event
			if runOne(self, entry, event, ...) then ran = ran + 1 end
			self.emitting = outer
			if outer then wait(self, outer, -1) end
			due = true
		end
	end
	return ran
end

function Bus:Emitting(event)
	if event == nil then return false end
	local waiting = self.waiting
	return self.emitting == event or (waiting ~= nil and (waiting[event] or 0) > 0)
end

function Bus:Count(event)
	local list = self.listeners[event]
	return list and #list or 0
end

function Bus:DebugLines()
	local lines, events = {}, 0
	for event, list in pairs(self.listeners) do
		events = events + 1
		lines[#lines + 1] = ("%s: %d listener(s)"):format(event, #list)
	end
	sort(lines)
	tinsert(lines, 1, ("Events: %d with listeners, %d error(s)"):format(events, self.errorCount))
	for _, e in ipairs(self.errors) do lines[#lines + 1] = ("  error in %s: %s"):format(tostring(e.event), shown(e.message)) end
	return lines
end
