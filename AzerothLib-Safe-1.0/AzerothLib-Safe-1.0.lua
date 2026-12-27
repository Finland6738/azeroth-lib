-- AzerothLib-Safe-1.0: calls to functions of the client that may be missing, raise, be refused or give secret values.
-- Lua 5.1, no dependency but LibStub.
-- Copyright (c) 2026 Finland6738. MIT License: https://github.com/Finland6738/azeroth-lib/blob/main/LICENSE
--
--   local Safe = LibStub("AzerothLib-Safe-1.0")      called with a dot; what = a path ("C_Some.Function") or a function
--   Safe.Find(path)          what is at the path, or nil
--   Safe.Call(what, ...)     "ok", results | "secret", results with each secret one as nil | "missing"
--                            | "error", text or nil | "blocked", name of the function or nil
--   Safe.Get(what, ...)      the results of "ok" and "secret"; one nil in every other state
--   Safe.IsSecret(value)     true when the addon cannot read it
--   Safe.Value(value)        the value, or nil when it is secret
--   Safe.Field(t, key)       t[key], or nil when it cannot be read
--   Safe.Copy(t [, max])     a new table with what can be read, then true when nothing was left out, else false and why:
--                            "limit" | "error" | "secret"; or nil, false. max: entries read in all (20000)
--
-- Rules (docs/adr/0006, 0009):
--   * no function of the module raises, whatever it is given;
--   * a value is compared, tested or used as a key only after isSecret said it can be read; type() is asked first, as it
--     answers for a secret too. A check that raises, or answers anything but yes or no, means secret;
--   * the functions of the client, the checks included, are looked up at every call;
--   * up to MANY results Call and Get make no table.
local MAJOR, MINOR = "AzerothLib-Safe-1.0", 2
local lib = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then return end

local type, pcall, next, select, unpack, gmatch = type, pcall, next, select, unpack, string.gmatch

local MANY = 40             -- results gone through as arguments; above, through a table
local MAX_PATHS = 500       -- split paths remembered
local MAX_LEVELS = 8        -- tables inside each other that Copy follows, the one given included
local MAX_ENTRIES = 20000   -- entries Copy reads in all, when the caller does not say
local KEYS = { string = true, number = true, boolean = true }
local VALUES = { string = true, number = true, boolean = true, table = true }

-- What a newer MINOR finds and goes on with: the functions kept by an addon use the same fields.
lib.paths = lib.paths or {}             -- path -> its names
lib.pathCount = lib.pathCount or 0
lib.refusals = lib.refusals or 0        -- protected calls the client said it refused
-- lib.refusedName: the name of the last one, when it can be read; lib.frame: hears them

---------------------------------------------------------------------------------------------------------------------
-- Secret values
---------------------------------------------------------------------------------------------------------------------
-- The comparison is made under pcall: an answer that is not a plain yes or no must not raise in the caller. type() is asked
-- first, and not `value == nil`, which may raise on a secret.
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

lib.IsSecret = isSecret

function lib.Value(value)
	if isSecret(value) then return nil end
	return value
end

local function index(t, key) return t[key] end

function lib.Field(t, key)
	if type(t) ~= "table" or isSecret(t) or isSecret(key) then return nil end
	local ok, value = pcall(index, t, key)
	if not ok or isSecret(value) then return nil end
	return value
end

---------------------------------------------------------------------------------------------------------------------
-- Paths
---------------------------------------------------------------------------------------------------------------------
local function split(path)
	local names = {}
	for name in gmatch(path, "[^.]+") do names[#names + 1] = name end
	return names
end

local function find(path)
	if type(path) ~= "string" or isSecret(path) then return nil end
	local names = lib.paths[path]
	if not names then
		local ok, parts = pcall(split, path)
		if not ok then return nil end
		names = parts
		if lib.pathCount < MAX_PATHS then
			lib.paths[path], lib.pathCount = names, lib.pathCount + 1
		end
	end
	if not names[1] then return nil end
	-- the global table is the addon's own to read: the checks are for what comes out of it
	local ok, value = pcall(index, _G, names[1])
	if not ok then return nil end
	for i = 2, #names do
		if type(value) ~= "table" or isSecret(value) then return nil end
		ok, value = pcall(index, value, names[i])
		if not ok then return nil end
	end
	if isSecret(value) then return nil end
	return value
end

lib.Find = find

---------------------------------------------------------------------------------------------------------------------
-- Calls
---------------------------------------------------------------------------------------------------------------------
-- The function `what` stands for, or nothing.
local function resolve(what)
	local kind = type(what)
	if kind == "string" then
		local found = find(what)
		if type(found) == "function" then return found end
	elseif kind == "function" and not isSecret(what) then
		return what
	end
end

-- The n results (1 or more) with each secret one as nil, without a table.
local function hide(n, first, ...)
	if isSecret(first) then first = nil end
	if n == 1 then return first end
	return first, hide(n - 1, ...)
end

-- unpack refuses a list of about 8000: then there are no results, and no error.
local function spread(ok, ...)
	if ok then return true, ... end
	return true
end

-- true when a result was secret, then the results, each secret one as nil. Their number stays.
local function sift(...)
	local n = select("#", ...)
	if n <= MANY then
		for i = 1, n do
			if isSecret((select(i, ...))) then return true, hide(n, ...) end
		end
		return false, ...
	end
	local list, hidden = { ... }, false
	for i = 1, n do
		if isSecret(list[i]) then list[i], hidden = nil, true end
	end
	if not hidden then return false, ... end
	return spread(pcall(unpack, list, 1, n))
end

local function named(hidden, ...)
	if hidden then return "secret", ... end
	return "ok", ...
end

-- `before`: the refusals counted when the call began. What follows is what pcall returned.
local function finish(before, ok, ...)
	if lib.refusals ~= before then return "blocked", lib.refusedName end
	if not ok then
		local text = ...
		if type(text) ~= "string" or isSecret(text) then text = nil end
		return "error", text
	end
	return named(sift(...))
end

local function results(before, ok, ...)
	if lib.refusals ~= before or not ok then return nil end
	return select(2, sift(...))
end

function lib.Call(what, ...)
	local fn = resolve(what)
	if not fn then return "missing" end
	local before = lib.refusals
	return finish(before, pcall(fn, ...))
end

function lib.Get(what, ...)
	local fn = resolve(what)
	if not fn then return nil end
	local before = lib.refusals
	return results(before, pcall(fn, ...))
end

---------------------------------------------------------------------------------------------------------------------
-- Copies
---------------------------------------------------------------------------------------------------------------------
-- Why something is left out. The first one hides the others: after a limit nobody knows what else was there.
local WEIGHT = { secret = 1, error = 2, limit = 3 }

local function leaveOut(job, why)
	if not job.why or WEIGHT[why] > WEIGHT[job.why] then job.why = why end
end

-- Fills `into` with what can be read of `source`. job = { entries, max, why, seen = source -> copy }. It may raise half
-- way, on a table that cannot be gone through: what it wrote stays.
local function walk(source, into, level, job)
	for key, value in next, source do
		if job.entries >= job.max then
			leaveOut(job, "limit")
			return
		end
		job.entries = job.entries + 1
		if isSecret(key) or isSecret(value) then
			leaveOut(job, "secret")
		elseif KEYS[type(key)] and VALUES[type(value)] then
			if type(value) ~= "table" then
				into[key] = value
			elseif job.seen[value] then
				into[key] = job.seen[value]
			elseif level < MAX_LEVELS then
				local copy = {}
				job.seen[value], into[key] = copy, copy
				if not pcall(walk, value, copy, level + 1, job) then leaveOut(job, "error") end
			else
				leaveOut(job, "limit")
			end
		end
	end
end

function lib.Copy(t, max)
	if type(t) ~= "table" or isSecret(t) then return nil, false end
	if type(max) ~= "number" or isSecret(max) or not (max >= 0) then max = MAX_ENTRIES end
	local copy = {}
	local job = { entries = 0, max = max, seen = { [t] = copy } }
	if not pcall(walk, t, copy, 1, job) then leaveOut(job, "error") end
	if job.why then return copy, false, job.why end
	return copy, true
end

---------------------------------------------------------------------------------------------------------------------
-- Refused calls
---------------------------------------------------------------------------------------------------------------------
-- The name of the addon the client gives is not looked at: it can name another one.
function lib._OnRefused(name)
	if type(name) ~= "string" or isSecret(name) then name = nil end
	lib.refusedName, lib.refusals = name, lib.refusals + 1
end

local function listen()
	lib.frame = lib.frame or CreateFrame("Frame")
	lib.frame:SetScript("OnEvent", function(_, _, _, name) lib._OnRefused(name) end)
	for _, event in next, { "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" } do
		pcall(lib.frame.RegisterEvent, lib.frame, event)
	end
end

-- Without frames or without the events the module loads and never answers "blocked".
pcall(listen)
