-- AzerothLibTest: what the other files share, and the part that needs no client.
-- What ends in the report must be safe to paste in public: fixed texts, numbers and shapes, never a name.
local _, ns = ...

ns.VERSION = 1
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
function ns.scrub(value)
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
	return text:sub(1, 120)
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
