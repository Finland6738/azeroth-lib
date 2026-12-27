-- C_EncodingUtil for the mock client. Its functions are those of the dump of WoW Forever; what they do with a wrong text is
-- not in it, so where the standards leave a choice this one is the lax client, and an addon that relies on it finds out here:
-- it reads what is behind the end of a compressed text or of a CBOR value, takes any depth, and believes a length.
--   Warcraft Wiki says more of the real one: no tags, no tables without a length, an error past 100 levels or for a table inside itself.
--   The tests do not count on that.
--   zlib and Base64 are those of Python (Tests/run_tests.py). CBOR is written here, after RFC 8949.
-- Used by a test as  local U = loadEncoding([how])   how = { endless = true: tables that do not say how long they are,
--   handles = true: tag 28 and 29, a table said twice, silent = true: CompressString gives nothing, functions = true: a function is written as nil }
--   U.seen: what the functions were given: { inflated = bytes of the longest result, deepest, claimed, reads, writes }
local zip, unzip, toBase64, fromBase64 = ...
local floor, char, byte, sub, huge = math.floor, string.char, string.byte, string.sub, math.huge

local METHOD = { Deflate = 0, Zlib = 1, Gzip = 2 }
local BITS = { [0] = -15, 15, 31 }

local function head(kind, n)
	if n < 24 then return char(kind * 32 + n) end
	local size = n < 256 and 1 or n < 65536 and 2 or n < 2 ^ 32 and 4 or 8
	local out = { char(kind * 32 + ({ 24, 25, 0, 26, 0, 0, 0, 27 })[size]) }
	for i = size - 1, 0, -1 do out[#out + 1] = char(floor(n / 256 ^ i) % 256) end
	return table.concat(out)
end

local function double(v)
	if v ~= v then return "\251\127\248\0\0\0\0\0\0" end
	local sign = 0
	if v < 0 then sign, v = 128, -v end
	local e, m = 2047, 0
	if v ~= huge then
		m, e = math.frexp(v)
		m, e = (m * 2 - 1) * 2 ^ 52, e + 1022
	end
	local out = { char(251, sign + floor(e / 16), (e % 16) * 16 + floor(m / 2 ^ 48)) }
	for i = 5, 0, -1 do out[#out + 1] = char(floor(m / 2 ^ (8 * i)) % 256) end
	return table.concat(out)
end

local function put(out, v, how, depth)
	if depth > 200 then error("SerializeCBOR: too deep", 0) end
	local kind = type(v)
	if kind == "string" then
		out[#out + 1] = head(3, #v) .. v
	elseif kind == "boolean" then
		out[#out + 1] = v and "\245" or "\244"
	elseif kind == "number" then
		if v == floor(v) and v >= 0 and v < 2 ^ 53 then out[#out + 1] = head(0, v)
		elseif v == floor(v) and v < 0 and v > -2 ^ 53 then out[#out + 1] = head(1, -1 - v)
		else out[#out + 1] = double(v) end
	elseif kind == "table" then
		local n, all, keys = #v, 0, {}
		for key in pairs(v) do all, keys[all + 1] = all + 1, key end
		-- always in the same order, so that a test finds the same text again
		table.sort(keys, function(a, b) return type(a) .. tostring(a) < type(b) .. tostring(b) end)
		local list = n == all and n > 0
		out[#out + 1] = how.endless and (list and "\159" or "\191") or head(list and 4 or 5, all)
		for i = 1, all do
			if not list then put(out, keys[i], how, depth + 1) end
			put(out, v[list and i or keys[i]], how, depth + 1)
		end
		if how.endless then out[#out + 1] = "\255" end
	elseif kind == "function" and how.functions then
		out[#out + 1] = "\247"
	else
		error("SerializeCBOR: cannot serialize a " .. kind, 0)
	end
end

local END = {}
local function get(s, at, how, seen, depth)
	seen.deepest = math.max(seen.deepest, depth)
	local first = byte(s, at) or error("DeserializeCBOR: the end came too soon", 0)
	if first == 255 then return END, at + 1 end
	local kind, n = floor(first / 32), first % 32
	at = at + 1
	local size = ({ [24] = 1, [25] = 2, [26] = 4, [27] = 8 })[n]
	if size then
		if at + size - 1 > #s then error("DeserializeCBOR: the end came too soon", 0) end
		if kind == 7 and size > 1 then
			local a, b = byte(s, at, at + 1)
			local sign, e, m, bits, bias = a > 127 and -1 or 1, nil, nil, nil, nil
			if size == 2 then e, m, bits, bias = floor(a % 128 / 4), a % 4 * 256 + b, 10, 15
			elseif size == 4 then e, m, bits, bias = a % 128 * 2 + floor(b / 128), b % 128, 23, 127
			else e, m, bits, bias = a % 128 * 16 + floor(b / 16), b % 16, 52, 1023 end
			for i = at + 2, at + size - 1 do m = m * 256 + byte(s, i) end
			local v
			if e == bias * 2 + 1 then v = m == 0 and huge or 0 / 0
			elseif e == 0 then v = m * 2 ^ (1 - bias - bits)
			else v = (1 + m / 2 ^ bits) * 2 ^ (e - bias) end
			return sign * v, at + size
		end
		n = 0
		for i = at, at + size - 1 do n = n * 256 + byte(s, i) end
		at = at + size
	elseif n > 27 and n < 31 then
		error("DeserializeCBOR: not a length", 0)
	end
	local endless = n == 31 and not size
	if kind == 0 then return n, at end
	if kind == 1 then return -1 - n, at end
	if kind == 7 then
		if n == 20 then return false, at elseif n == 21 then return true, at end
		return nil, at
	end
	if kind == 6 then
		if how.handles and n == 29 then
			local which
			which, at = get(s, at, how, seen, depth + 1)
			return seen.shared[which + 1], at
		end
		how.share = how.handles and n == 28
		return get(s, at, how, seen, depth + 1)
	end
	if kind == 2 or kind == 3 then
		if not endless then
			if at + n - 1 > #s then error("DeserializeCBOR: the end came too soon", 0) end
			return sub(s, at, at + n - 1), at + n
		end
		local out, piece = {}, nil
		while true do
			piece, at = get(s, at, how, seen, depth + 1)
			if piece == END then return table.concat(out), at end
			out[#out + 1] = piece
		end
	end
	local t = {}
	if how.share then how.share, seen.shared[#seen.shared + 1] = nil, t end
	if not endless then seen.claimed = math.max(seen.claimed, n) end
	local i = 0
	while endless or i < n do
		i = i + 1
		local key, value = i, nil
		if kind == 5 then
			key, at = get(s, at, how, seen, depth + 1)
			if key == END then return t, at end
		end
		value, at = get(s, at, how, seen, depth + 1)
		if value == END then return t, at end
		t[key] = value
	end
	return t, at
end

local function bits(method, name)
	return BITS[method or 0] or error(name .. ": unknown method", 0)
end

local function text(value, name)
	if type(value) ~= "string" then error("bad argument to " .. name, 0) end
	return value
end

return function(E, how)
	how = how or {}
	local U = { seen = { inflated = 0, deepest = 0, claimed = 0, reads = 0, writes = 0, shared = {} } }
	function U.CompressString(source, method)
		if how.silent then return end
		return zip(text(source, "CompressString"), bits(method, "CompressString"))
	end
	function U.DecompressString(source, method)
		local out = unzip(text(source, "DecompressString"), bits(method, "DecompressString")) or error("DecompressString: damaged", 0)
		U.seen.inflated = math.max(U.seen.inflated, #out)
		return out
	end
	function U.EncodeBase64(source) return toBase64(text(source, "EncodeBase64")) end
	function U.DecodeBase64(source) return fromBase64(text(source, "DecodeBase64")) or error("DecodeBase64: damaged", 0) end
	function U.SerializeCBOR(value)
		U.seen.writes = U.seen.writes + 1
		local out = {}
		put(out, value, how, 1)
		return table.concat(out)
	end
	function U.DeserializeCBOR(source)
		U.seen.reads, U.seen.shared = U.seen.reads + 1, {}
		return (get(text(source, "DeserializeCBOR"), 1, how, U.seen, 1))
	end
	E.C_EncodingUtil = U
	E.Enum.CompressionMethod = METHOD
	return U
end
