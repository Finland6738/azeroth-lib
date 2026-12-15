-- AzerothLib-Bus-1.0: publish/subscribe inside one addon. Lua 5.1, no dependency but LibStub.
-- Copyright (c) 2026 Finland6738. MIT License: https://github.com/Finland6738/azeroth-lib/blob/main/LICENSE
--
--   local bus = LibStub("AzerothLib-Bus-1.0"):New("MyAddon", opts)
--   bus:On(event, fn [, owner])     -> true, or false (bad arguments, or the same fn and owner already listen)
--   bus:Off(event, fn)              -> true when a listener was removed
--   bus:OffOwner(owner [, event])   -> how many listeners of `owner` were removed (of every event without `event`)
--   bus:Emit(event, ...)            -> how many listeners ran without an error
--   bus:Count(event), bus:DebugLines(), bus.errors, bus.errorCount
--
--   opts (all optional):
--     passEvent    true: listeners get (event, ...) and not (...)
--     accept       fn(event, ...) -> false: the event is not delivered (paused addon, secret values, ...)
--     onError      fn(err, event), called while the stack of the error is still there
--     cleanError   fn(err) -> the text kept in bus.errors
--
-- Rules:
--   * every addon has its own bus: nothing is shared between addons but the code;
--   * a listener that raises never stops the others; each distinct error text goes once to the game's error handler;
--   * a listener removed while an event is being delivered does not run any more, not even in that delivery; one added
--     meanwhile runs from the next Emit;
--   * Emit creates no table: the lists are replaced by On and Off, never changed in place.
local MAJOR, MINOR = "AzerothLib-Bus-1.0", 1
local lib = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then return end

local type, tostring, pairs, ipairs, pcall, xpcall, setmetatable = type, tostring, pairs, ipairs, pcall, xpcall, setmetatable
local sort, tinsert, tremove = table.sort, table.insert, table.remove

local MAX_ERRORS = 10      -- errors kept in bus.errors
local MAX_LENGTH = 160     -- characters kept of each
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
		emitting = nil,              -- the event being delivered
		passEvent = opts.passEvent, accept = opts.accept, onError = opts.onError, cleanError = opts.cleanError,
	}, lib.meta)
	bus.trap = function(err) return bus:Trap(err) end
	return bus
end

function Bus:On(event, fn, owner)
	if type(event) ~= "string" or type(fn) ~= "function" then return false end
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

-- The message handler of every listener. It never raises: an error here would hide the first one.
function Bus:Trap(err)
	local ok, text = true, nil
	if self.cleanError then ok, text = pcall(self.cleanError, err) end
	if not ok or type(text) ~= "string" then text = tostring(err) end
	if #text > MAX_LENGTH then text = text:sub(1, MAX_LENGTH) end
	self.errorCount = self.errorCount + 1
	tinsert(self.errors, { event = self.emitting, message = text })
	if #self.errors > MAX_ERRORS then tremove(self.errors, 1) end
	if self.onError then pcall(self.onError, err, self.emitting) end
	if not self.reported[text] and self.reportedCount < MAX_REPORTED and geterrorhandler then
		self.reported[text], self.reportedCount = true, self.reportedCount + 1
		pcall(geterrorhandler(), err)
	end
	return err
end

function Bus:Emit(event, ...)
	local list = self.listeners[event]
	if not list then return 0 end
	if self.accept and not self.accept(event, ...) then return 0 end
	local outer, trap, passEvent, ran = self.emitting, self.trap, self.passEvent, 0
	self.emitting = event
	for i = 1, #list do
		local entry = list[i]
		if not entry.off then
			local ok
			-- the client's xpcall passes the arguments on
			if passEvent then ok = xpcall(entry.fn, trap, event, ...) else ok = xpcall(entry.fn, trap, ...) end
			if ok then ran = ran + 1 end
		end
	end
	self.emitting = outer
	return ran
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
	tinsert(lines, 1, ("Events: %d with listeners, %d listener error(s)"):format(events, self.errorCount))
	for _, e in ipairs(self.errors) do lines[#lines + 1] = ("  error in %s: %s"):format(tostring(e.event), e.message) end
	return lines
end
