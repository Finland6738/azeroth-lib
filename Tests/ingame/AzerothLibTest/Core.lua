-- AzerothLibTest: what the other files share, and the part that needs no client.
-- What ends in the report must be safe to paste in public: fixed texts, numbers and shapes, never a name.
local _, ns = ...

ns.VERSION = 2
ns.PREFIX = "AzLibTest"
ns.KB = 1024

function ns.say(text) print("|cff66ccffAzLibTest:|r " .. text) end

---------------------------------------------------------------------------------------------------------------------
-- Names that must not leave this client
---------------------------------------------------------------------------------------------------------------------
ns.names = {}   -- name -> true: typed targets and senders seen, kept in memory only

function ns.remember(name)
	if type(name) == "string" and #name > 1 then ns.names[name] = true end
end

-- A text of the client or of an error, short and without the names this client knows.
function ns.scrub(value, limit)
	local text = tostring(value)
	local own = {}
	if UnitName then own[#own + 1] = UnitName("player") end
	if GetRealmName then own[#own + 1] = GetRealmName() end
	if GetNormalizedRealmName then own[#own + 1] = GetNormalizedRealmName() end
	if GetGuildInfo then own[#own + 1] = (GetGuildInfo("player")) end
	for _, name in pairs(own) do ns.remember(name) end
	local found = {}
	for name in pairs(ns.names) do
		found[#found + 1] = name
		for part in name:gmatch("[^%s%-]+") do
			if #part > 2 and part ~= name then found[#found + 1] = part end
		end
	end
	table.sort(found, function(a, b) return #a > #b end)
	for _, name in ipairs(found) do
		text = text:gsub(name:gsub("%p", "%%%0"), "<name>")
	end
	text = text:gsub("[\r\n]+", " ")
	return text:sub(1, limit or 120)
end

-- What a name looks like, and nothing of the name.
function ns.shape(name)
	return (name:find(" ", 1, true) and "with a space" or "no space") .. ", "
		.. (name:find("-", 1, true) and "with a hyphen" or "no hyphen")
end

-- A result of the client with its name in Enum.SendAddonMessageResult.
function ns.codeName(code)
	if type(code) ~= "number" then return ns.scrub(code) end
	local enum = Enum and Enum.SendAddonMessageResult
	if enum then
		for name, value in pairs(enum) do
			if value == code then return code .. " (" .. name .. ")" end
		end
	end
	return tostring(code)
end

---------------------------------------------------------------------------------------------------------------------
-- The messages of the test
---------------------------------------------------------------------------------------------------------------------
-- Adler-32: a byte that changes, goes missing or moves gives another number.
function ns.checksum(text)
	local a, b, byte = 1, 0, string.byte
	for i = 1, #text do
		a = (a + byte(text, i)) % 65521
		b = (b + a) % 65521
	end
	return b * 65536 + a
end

local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"

-- `length` letters and digits, the same for the same seed. Every seed gives another text, so two that mix show.
function ns.body(length, seed)
	local out, x = {}, seed % 65537
	for i = 1, length do
		x = (x * 75 + 74) % 65537
		local at = x % #ALPHABET + 1
		out[i] = ALPHABET:sub(at, at)
	end
	return table.concat(out)
end

-- A checksum is written with %.0f: %d stops at 2^31 where a long has 32 bits.
-- D: a long message.  A: the answer to it.  P: a single piece of a chosen length.  Q: the answer to it.
function ns.dataMessage(run, n, body)
	return ("D:%s:%d:%d:%.0f:%s"):format(run, n, #body, ns.checksum(body), body)
end

function ns.probeMessage(run, n, length)
	local head = ("P:%s:%d:"):format(run, n)
	return head .. ("p"):rep(length - #head)
end

local function numbers(...)
	for i = 1, select("#", ...) do
		if #(select(i, ...)) > 12 then return false end
	end
	return true
end

-- What a received text is, or nil. Strangers may send anything on the prefix: nothing of it is kept but numbers.
function ns.parse(text)
	if type(text) ~= "string" then return nil end
	local kind = text:sub(1, 2)
	if kind == "D:" then
		local run, n, length, sum, body = text:match("^D:(%d+):(%d+):(%d+):(%d+):(.*)$")
		if not run or not numbers(run, n, length, sum) then return nil end
		return { kind = "D", run = run, n = tonumber(n), length = tonumber(length), sum = tonumber(sum), body = body }
	elseif kind == "P:" then
		local run, n = text:match("^P:(%d+):(%d+):")
		if not run or not numbers(run, n) then return nil end
		return { kind = "P", run = run, n = tonumber(n), length = #text }
	elseif kind == "A:" then
		local run, n, verdict, length, sum, engine = text:match("^A:(%d+):(%d+):(%a+):(%d+):(%d+):(%a+)$")
		if not run or not numbers(run, n, length, sum) then return nil end
		if (verdict ~= "ok" and verdict ~= "bad") or (engine ~= "comm" and engine ~= "ace") then return nil end
		return { kind = "A", run = run, n = tonumber(n), ok = verdict == "ok", length = tonumber(length),
			sum = tonumber(sum), engine = engine }
	elseif kind == "Q:" then
		local run, n, length = text:match("^Q:(%d+):(%d+):(%d+)$")
		if not run or not numbers(run, n, length) then return nil end
		return { kind = "Q", run = run, n = tonumber(n), length = tonumber(length) }
	end
end

-- "party" | "guild" | "raid" | "whisper <name>" -> the distribution and the target. A name may hold spaces.
function ns.parseWhere(text)
	local first, rest = (text or ""):match("^%s*(%S*)%s*(.-)%s*$")
	first = first:lower()
	if (first == "party" or first == "guild" or first == "raid") and rest == "" then return first:upper() end
	if first == "whisper" and rest ~= "" then return "WHISPER", rest end
end

---------------------------------------------------------------------------------------------------------------------
-- The saved variable
---------------------------------------------------------------------------------------------------------------------
local loaded = GetTime()

-- What the client loaded may be anything: a file edited by hand, or damaged.
function ns.db()
	if type(AzerothLibTestDB) ~= "table" then AzerothLibTestDB = {} end
	return AzerothLibTestDB
end

-- Seconds since the addon loaded.
function ns.age() return GetTime() - loaded end

-- A text to save, with the build of the client and the seconds since the addon loaded.
function ns.stamp(text)
	local version, build, _, interface
	if GetBuildInfo then version, build, _, interface = GetBuildInfo() end
	return { text = text, build = ("%s %s %s"):format(tostring(version), tostring(build), tostring(interface)),
		seconds = math.floor(ns.age()) }
end

---------------------------------------------------------------------------------------------------------------------
-- The errors of the addon's own code
---------------------------------------------------------------------------------------------------------------------
-- The client hides Lua errors unless the player asked to see them. What the addon's own code raises is caught, said once
-- in the chat and kept without names, at once in the saved variable. The error handler of the game is not touched.
ns.errors = {}            -- of this session
local KEPT = 20

local function cleaned(err)
	if type(err) == "string" then err = err:gsub("Interface[/\\]AddOns[/\\]AzerothLibTest[/\\]", "") end
	local text = ns.scrub(err, 200)
	if issecretvalue and issecretvalue(text) then return "an error with a secret text" end
	return text
end

function ns.caught(where, err)
	local ok, text = pcall(cleaned, err)
	text = where .. ": " .. (ok and text or "an error whose text cannot be read")
	for _, entry in ipairs(ns.errors) do
		if entry.text == text then entry.times = entry.times + 1 return end
	end
	if #ns.errors >= KEPT then return end
	local entry = ns.stamp(text)
	entry.times = 1
	ns.errors[#ns.errors + 1] = entry
	local saved = ns.db()
	local list = type(saved.errors) == "table" and saved.errors or {}
	list[#list + 1] = entry
	while #list > KEPT do table.remove(list, 1) end
	saved.errors = list
	ns.say("an error of the test addon, kept in the saved reports: " .. text)
end

local function after(where, ok, ...)
	if ok then return ... end
	pcall(ns.caught, where, ...)
end

-- fn as it is, with its errors caught. While ns.timed is set (Meter.lua, on a client without a profiler), its time is taken.
function ns.guard(where, fn)
	return function(...)
		local timed = ns.timed
		if timed then return after(where, timed(pcall, fn, ...)) end
		return after(where, pcall(fn, ...))
	end
end

function ns.later(seconds, fn) C_Timer.After(seconds, ns.guard("a timer", fn)) end
