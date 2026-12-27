-- AzerothLib-Jobs-1.0: long work cut into slices, so that no frame of the game waits for it. Lua 5.1, no dependency but
-- LibStub.
-- Copyright (c) 2026 Finland6738. MIT License: https://github.com/Finland6738/azeroth-lib/blob/main/LICENSE
--
--   local jobs = LibStub("AzerothLib-Jobs-1.0"):New("MyAddon", opts)
--   jobs:Run(fn [, key [, options]])     runs fn(yield), now when the frame has room, else in the next frames
--       returns a handle, or nil when the client has no frames: fn is then neither kept nor run. Wrong arguments raise.
--   yield()                              inside fn, between two units of work: gives way when the time of the frame is over
--   yield(seconds)                       gives way in any case, for that long at least; 0 is the next frame
--   handle:Cancel()                      -> true when it was not over: nothing of it runs after its next yield
--   handle:Waiting()                     -> true until it has ended
--   jobs:Cancel(key), jobs:Waiting(key)  the same for the jobs with a key: the one that has begun and the one behind it
--   jobs:Count()                         how many have not ended
--   jobs:DebugLines(), jobs.errors, jobs.errorCount
--
--   options (all optional):
--     priority     a number, 0 when not given: the higher goes first, among the jobs of this object
--     combat       true: works in combat too, with a smaller limit. The others wait for its end
--   opts (all optional):
--     hold         fn(key, options) -> true: this job does not work now. Asked again after half a second
--     onError      fn(err, key, stack)
--     cleanError   fn(err) -> the text kept in jobs.errors
--     quietErrors  true: errors never go to the game's error handler, only to jobs.errors and onError
--     onMeasure    fn(ms, key, fn), after each slice; not called where the client has no debugprofilestop
--
-- Rules (docs/adr/0011):
--   * one limit for each frame, shared by all the addons: LIMIT ms, COMBAT ms in a fight. A frame is held for the limit and
--     one unit of work at most, so the units must be small;
--   * the addon that has used the least time goes first, so none waits for ever. Objects with one name are one addon;
--   * one key, one job that waits: a newer one gives it its fn. One that has begun is not replaced, the newer waits behind;
--   * a job that raises stops no other; each distinct error text goes once to the game's error handler;
--   * Lua 5.1 cannot give way from inside a pcall, a metamethod or an iterator in C: that is an error with kind = "yield";
--   * no clock in the client: one unit for each frame.
local MAJOR, MINOR = "AzerothLib-Jobs-1.0", 1
local lib = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then return end

local type, tostring, ipairs, pcall, error, max, min, huge = type, tostring, ipairs, pcall, error, math.max, math.min, math.huge
local setmetatable, getmetatable, tinsert, tremove = setmetatable, getmetatable, table.insert, table.remove
local create, resume, status, running, giveWay = coroutine.create, coroutine.resume, coroutine.status, coroutine.running, coroutine.yield

local LIMIT = 4            -- ms of work in a frame, of all the addons together
local COMBAT = 1           -- the same in combat, for the jobs that ask for it
local LOOK = 0.5           -- seconds until a job that is held is looked at again
local SAME = 50            -- looks at the clock in a frame that may say the same time: it is coarse, or it stands
local LEAST = 0.01         -- ms that a slice counts at least: with a clock that says 0 a frame ends all the same
local MAX_ERRORS = 10      -- errors kept in jobs.errors
local MAX_LENGTH = 160     -- characters kept of each
local MAX_NAME = 48        -- bytes a name may take, in the lines of DebugLines
local MAX_REPORTED = 50    -- distinct texts sent to the game's handler: a text with a changing value cannot flood it

-- What a newer MINOR finds and goes on with. It fills the method tables again, and what has begun calls lib._Yield.
lib.prototype = lib.prototype or {}
lib.meta = lib.meta or { __index = lib.prototype }
lib.handlePrototype = lib.handlePrototype or {}
lib.handleMeta = lib.handleMeta or { __index = lib.handlePrototype }
lib.busy = lib.busy or {}       -- the addons that have jobs
lib.used = lib.used or {}       -- name of an addon -> ms it has used, to share the frames
lib.top = lib.top or 0          -- the highest of them
lib.floor = lib.floor or 0      -- what the addon that worked last had used: who comes back starts from here
lib.time = lib.time or 0        -- seconds of the frames that had something to do
lib.spent = lib.spent or 0      -- ms of work in this frame
lib.limit = lib.limit or 0      -- the limit of this frame
-- lib.at: GetTime of this frame. lib.drawn: its OnUpdate has run. lib.fighting. lib.clock: nil when it cannot be trusted.
-- lib.stood: its reading when the frame began. lib.from: its latest reading. lib.same: how often in this frame it did not
-- rise. lib.working: jobs are chosen or run. lib.current: the job that runs, which
-- goes on until the clock is at lib.til
-- A job, which is its handle: { owner, fn, key, options, priority, combat, waiting, co, yield, after, asked, told, slices }
local Jobs, Handle = lib.prototype, lib.handlePrototype

function lib:New(name, opts)
	if type(name) ~= "string" or name == "" then error(MAJOR .. ": New: the name of the addon must be a text", 2) end
	if opts ~= nil and type(opts) ~= "table" then error(MAJOR .. ": New: the options must be a table", 2) end
	opts = opts or {}
	if opts.hold ~= nil and type(opts.hold) ~= "function" then error(MAJOR .. ": New: hold must be a function", 2) end
	return setmetatable({
		name = name,
		list = {},                   -- the jobs that have not ended, the first to run first
		queued = {}, begun = {},     -- key -> the job that has not begun, and the one that has
		errors = {}, errorCount = 0,
		reported = {}, reportedCount = 0,
		place = nil,                 -- in `list`, the last job looked at when `hold` took all the time of a frame
		hold = opts.hold, onError = opts.onError, cleanError = opts.cleanError, quietErrors = opts.quietErrors,
		onMeasure = opts.onMeasure,
	}, lib.meta)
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

-- Keeps an error and tells whoever wants to know. It never raises. co: the coroutine that holds the stack of the error.
local function record(self, err, key, kind, co)
	local text = textOf(self, err)
	self.errorCount = self.errorCount + 1
	tinsert(self.errors, { key = key, message = text, kind = kind })
	if #self.errors > MAX_ERRORS then tremove(self.errors, 1) end
	if self.onError then
		local had, stack = false, nil
		if co and debugstack then had, stack = pcall(debugstack, co) end
		pcall(self.onError, err, key, had and stack or nil)
	end
	if self.quietErrors or not geterrorhandler then return end
	if not self.reported[text] and self.reportedCount < MAX_REPORTED then
		self.reported[text], self.reportedCount = true, self.reportedCount + 1
		pcall(tell, err)
	end
end

local INSIDE = "yield() was called inside a pcall, a metamethod or an iterator in C: the job could not give way"

local function misuse(job, text)
	if job.told then return end
	job.told = true
	record(job.owner, text, job.key, "yield")
end

---------------------------------------------------------------------------------------------------------------------
-- What waits
---------------------------------------------------------------------------------------------------------------------
local function enter(job)
	local self, list = job.owner, job.owner.list
	local at = #list + 1
	while at > 1 and list[at - 1].priority < job.priority do at = at - 1 end
	if #lib.busy == 0 then lib.floor = lib.top end      -- nobody was waiting: the same as in lib._Update
	if #list == 0 then tinsert(lib.busy, self) end
	tinsert(list, at, job)
	if job.key ~= nil then self.queued[job.key] = job end
	job.waiting = true
	lib.frame:Show()
end

local function take(list, what)
	for at, entry in ipairs(list) do
		if entry == what then tremove(list, at) return end
	end
end

local function leave(job)
	local self, key = job.owner, job.key
	job.waiting = false
	take(self.list, job)
	if key ~= nil then
		if self.queued[key] == job then self.queued[key] = nil end
		if self.begun[key] == job then self.begun[key] = nil end
	end
	if #self.list == 0 then take(lib.busy, self) end
	if #lib.busy == 0 then lib.frame:Hide() end
end

function Handle:Cancel()
	if not self.waiting then return false end
	leave(self)
	if lib.current == self then lib.til = -huge end      -- its next yield does not come back
	return true
end

function Handle:Waiting() return self.waiting end

local function isHandle(what) return type(what) == "table" and getmetatable(what) == lib.handleMeta end

function Jobs:Cancel(key)
	if key == nil then return false end
	if isHandle(key) then return key.owner == self and key:Cancel() end
	local begun, queued = self.begun[key], self.queued[key]
	if queued then queued:Cancel() end
	if begun then begun:Cancel() end
	return begun ~= nil or queued ~= nil
end

function Jobs:Waiting(key)
	if key == nil then return false end
	if isHandle(key) then return key.owner == self and key.waiting end
	return self.begun[key] ~= nil or self.queued[key] ~= nil
end

function Jobs:Count() return #self.list end

---------------------------------------------------------------------------------------------------------------------
-- The frame and its limit
---------------------------------------------------------------------------------------------------------------------
-- What a function of the client answers, or nil when it is missing, raises, or gives a secret value.
local function ask(fn)
	if type(fn) ~= "function" then return nil end
	local ok, answer = pcall(fn)
	if ok and not isSecret(answer) then return answer end
end

-- A clock that says the same as in the frame before stands still: with it a job would never give way.
-- elapsed: of the OnUpdate, for a client without GetTime. What passed before a frame is no part of the wait of its jobs.
local function newFrame(time, elapsed)
	local passed = type(time) == "number" and type(lib.at) == "number" and time - lib.at or 0
	if not (passed > 0 and passed < huge) then passed = type(elapsed) == "number" and elapsed > 0 and elapsed or 0.01 end
	lib.time = lib.time + passed
	local ms = ask(debugprofilestop)
	lib.clock = type(ms) == "number" and ms == ms and ms ~= lib.stood and debugprofilestop or nil
	lib.stood = ms
	lib.fighting = ask(InCombatLockdown) and true or false
	lib.at, lib.spent, lib.limit, lib.same = time, 0, lib.fighting and COMBAT or LIMIT, 0
end

-- False when the clock went back, because somebody started it again, or when it stands.
local function rises(ms)
	if ms > lib.from then lib.from = ms return true end
	if ms == lib.from and lib.same < SAME then lib.same = lib.same + 1 return true end
	return false
end

local function used(self) return max(lib.used[self.name] or 0, lib.floor) end

-- What passed since `before` is taken from this frame and written to the addon. A time that is not known is a whole limit.
local function pay(self, before)
	local now = lib.clock and lib.clock()
	local ms = now and rises(now) and now - before or lib.limit
	if not (ms < huge) then ms = lib.limit end
	lib.used[self.name] = used(self) + max(ms, LEAST)
	lib.top = max(lib.top, lib.used[self.name])
	lib.spent = lib.spent + max(ms, LEAST)
	return now
end

local function isHeld(hold, key, options) return hold(key, options) and true or false end

local function ready(job)
	local self, key = job.owner, job.key
	if job.after and lib.time <= job.after then return false end
	if lib.fighting and not job.combat then return false end
	if key ~= nil and not job.co and self.begun[key] then return false end
	if self.hold then
		local before = lib.from
		local ok, held = pcall(isHeld, self.hold, key, job.options)
		if lib.clock then pay(self, before) end
		if not ok then record(self, held, key)      -- and it works: held for ever would be lost
		elseif held then
			job.after = lib.time + LOOK
			return false
		end
	end
	job.after = nil
	return job.waiting
end

local function toTheEnd(self)
	take(lib.busy, self)
	tinsert(lib.busy, self)
end

-- The job to run now, or nil: of the addon that has used the least time, the first that can work. `hold` may change the
-- lists meanwhile, and when it takes all the time the next frame goes on from there, addon.place. asked: known to be ready.
local function choose(asked)
	local busy, best, least = lib.busy, nil, nil
	for at = 1, #busy do
		local addon = busy[at]
		if not addon then break end
		if not best or used(addon) < least then
			local list, from = addon.list, addon.place or 0
			addon.place = nil
			for place = from + 1, #list do
				local job = list[place]
				if not job then break end
				if job == asked or ready(job) then
					best, least = job, used(addon)
					addon.place = from > 0 and place - 1 or nil      -- another addon may still go before it
					break
				end
				if lib.spent >= lib.limit then
					addon.place = place
					toTheEnd(addon)      -- the others are looked at first the next time
					return best and best.waiting and best or nil
				end
			end
		end
	end
	return best and best.waiting and best or nil
end

-- The yield of a job. In the common case only the clock is read.
function lib._Yield(job, seconds)
	if seconds == nil then
		local clock = lib.clock
		if clock and lib.current == job then
			local ms = clock()
			if ms < lib.til and rises(ms) then return end
		end
	elseif type(seconds) ~= "number" or seconds ~= seconds or seconds == huge then
		error(MAJOR .. ": yield: the seconds must be a finite number", 3)
	end
	if running() ~= job.co then return misuse(job, "yield() was called outside its job, or in a coroutine inside it: it did nothing") end
	if job.asked then misuse(job, INSIDE) end
	job.after = seconds and lib.time + max(seconds, 0) or nil
	job.asked = true
	giveWay()              -- where Lua cannot, this raises, and `asked` stays
	job.asked = nil
end

local function slice(job)
	local self, key, clock = job.owner, job.key, lib.clock
	if not job.co then
		job.co = create(job.fn)
		job.yield = function(seconds) lib._Yield(job, seconds) end
		if key ~= nil then self.queued[key], self.begun[key] = nil, job end
	end
	local from = lib.from
	lib.til, lib.current, self.place = from + lib.limit - lib.spent, job, nil
	local ok, err = resume(job.co, job.yield)
	lib.current, lib.til = nil, -huge
	job.slices = job.slices + 1
	-- paid before anything of the addon runs again
	lib.floor = used(self)
	local now = pay(self, from)
	if now and self.onMeasure then pcall(self.onMeasure, max(now - from, 0), key, job.fn) end
	if not ok or status(job.co) == "dead" then
		leave(job)
		local lua = not ok and not isSecret(err) and type(err) == "string" and err:find("attempt to yield", 1, true)
		if job.asked and not lua then misuse(job, INSIDE) end
		if not ok then record(self, err, key, job.asked and lua and "yield" or nil, job.co) end
	end
	if now and (self.onMeasure or not ok) then pay(self, now) end
	if #self.list > 0 then toTheEnd(self) end      -- objects with the same name take turns
end

-- The next slice, or false when there is none, or `only` is given and another job goes first.
local function step(only)
	lib.from = lib.clock and lib.clock() or 0
	local job
	if not only or ready(only) then job = choose(only) end
	if job and (not only or job == only) then slice(job) return true end
	if lib.clock then lib.spent = lib.spent + max(lib.clock() - lib.from, 0) end
	return false
end

function lib._Update(elapsed)
	local time = ask(GetTime)
	if time == nil or time ~= lib.at or lib.drawn then newFrame(time, elapsed) end
	lib.drawn, lib.working = true, true
	while lib.spent < lib.limit and step() do end
	if lib.spent < lib.limit then lib.floor = lib.top end      -- time was left: what was used before is forgotten
	lib.working = false
end

function Jobs:Run(fn, key, options)
	if type(fn) ~= "function" then error(MAJOR .. ": Run: fn must be a function", 2) end
	if key ~= key or isHandle(key) then error(MAJOR .. ": Run: NaN and a handle cannot be a key", 2) end
	if options ~= nil and type(options) ~= "table" then error(MAJOR .. ": Run: the options must be a table", 2) end
	local priority = options and options.priority or 0
	if type(priority) ~= "number" or priority ~= priority then error(MAJOR .. ": Run: the priority must be a number", 2) end
	local job = key ~= nil and self.queued[key]
	if job then
		job.fn = fn
		return job
	end
	if not lib.frame then return nil end
	job = setmetatable({ owner = self, fn = fn, key = key, options = options, priority = priority,
		combat = options and options.combat, slices = 0 }, lib.handleMeta)
	enter(job)
	if lib.working then return job end
	local time = ask(GetTime)
	if time ~= nil and time ~= lib.at then
		newFrame(time)
		lib.drawn = false
	end
	if lib.spent < lib.limit then
		lib.working = true
		step(job)
		lib.working = false
	end
	return job
end

if type(CreateFrame) == "function" then
	if not lib.frame then
		lib.frame = CreateFrame("Frame")
		lib.frame:Hide()
		lib.stood = ask(debugprofilestop)
	end
	lib.frame:SetScript("OnUpdate", function(_, elapsed) lib._Update(elapsed) end)
end

---------------------------------------------------------------------------------------------------------------------
-- Looking inside
---------------------------------------------------------------------------------------------------------------------
function Jobs:DebugLines()
	local lines = { ("Jobs: %d waiting, %d error(s)"):format(#self.list, self.errorCount) }
	for _, job in ipairs(self.list) do
		lines[#lines + 1] = ("%s: %s%s"):format(job.key == nil and "-" or tostring(job.key),
			job.co and ("begun, %d slice(s)"):format(job.slices) or "not begun",
			job.priority ~= 0 and (", priority %g"):format(job.priority) or "")
	end
	for _, e in ipairs(self.errors) do lines[#lines + 1] = ("  error in %s: %s"):format(tostring(e.key or "-"), shown(e.message)) end
	return lines
end
