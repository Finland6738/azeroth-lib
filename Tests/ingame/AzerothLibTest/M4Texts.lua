-- The part of the texts from other players (docs/adr/0013, "To check in the game") in /aztest session: the code of
-- docs/wiki/Texts-From-Others.md on the real C_EncodingUtil, and what that does with texts that are damaged or made to do harm. It
-- sends nothing and needs no start of the game. A table inside itself is not given to the client: it might not come back.
local _, ns = ...
local m2, session = ns.m2, ns.session
local Safe = LibStub("AzerothLib-Safe-1.0")

---------------------------------------------------------------------------------------------------------------------
-- As the page has it, word for word: a test compares the two
---------------------------------------------------------------------------------------------------------------------
local U, METHOD = C_EncodingUtil, Enum.CompressionMethod
local FORMAT = 1            -- raise it when an older version of your addon would misunderstand the new texts
local MAX_TEXT = 8192       -- bytes of a text
local MAX_DATA = 16384      -- bytes of the data inside it
local MAX_DEPTH = 8         -- tables inside tables, the outer one included; Safe.Copy follows no more

-- Eight digits that change when the text does: the CRC-32 that Gzip writes near the end of what it makes.
local function sum(text)
    return ("%02x%02x%02x%02x"):format(U.CompressString(text, METHOD.Gzip):byte(-8, -5))
end

-- Reads only the lengths in the data (CBOR), before the client makes tables of it. False when it is too long or too deep, says more
-- than it holds, has a number that is infinite or none, or something that the client never writes.
local SIZE = { [24] = 1, [25] = 2, [26] = 4, [27] = 8 }      -- bytes of a number that does not fit in the first byte
local function sound(s)
    if #s > MAX_DATA then return false end
    local at, depth, left = 1, 1, { 1 }      -- left: the values each open table still waits for
    while depth > 0 do
        if left[depth] == 0 then
            depth = depth - 1
        else
            local first = s:byte(at)
            if not first then return false end
            local kind, n = math.floor(first / 32), first % 32
            local size = SIZE[n]
            at, left[depth] = at + 1, left[depth] - 1
            if kind == 6 or n > 27 then return false end
            if size then
                if at + size - 1 > #s then return false end
                local a, b = s:byte(at, at + 1)
                if kind == 7 and (n == 24 or (n == 25 and a % 128 > 123) or (n == 26 and a % 128 == 127 and b > 127)
                    or (n == 27 and a % 128 == 127 and b > 239)) then return false end
                n = 0
                for i = at, at + size - 1 do n = n * 256 + s:byte(i) end
                at = at + size
            end
            if kind > 1 and kind < 6 and n > #s - at + 1 then return false end
            if kind == 2 or kind == 3 then
                at = at + n                  -- a text
            elseif kind == 4 or kind == 5 then
                depth = depth + 1
                if depth > MAX_DEPTH + 1 then return false end
                left[depth] = kind == 5 and n * 2 or n
            end
        end
    end
    return at == #s + 1
end

-- How many entries may still follow those of t, or nil and why t cannot be sent. A table that is there twice counts twice, because
-- the client writes it twice; one inside itself comes to the limit.
local PLAIN = { string = true, number = true, boolean = true }
local function room(t, depth, left)
    for key, value in next, t do
        left = left - 1
        if left < 0 then return nil, "limit" end
        if type(value) == "table" and PLAIN[type(key)] then
            if depth == MAX_DEPTH then return nil, "limit" end
            local why
            left, why = room(value, depth + 1, left)
            if not left then return nil, why end
        elseif not (PLAIN[type(key)] and PLAIN[type(value)]) then
            return nil, "data"
        end
    end
    return left
end

local function pack(cbor)
    local rest = U.EncodeBase64(U.CompressString(cbor, METHOD.Deflate))
    return FORMAT .. ":" .. sum(FORMAT .. ":" .. rest) .. ":" .. rest
end

local function write(data)
    local _, whole, why = Safe.Copy(data, MAX_DATA)      -- it finds the secret values
    if not whole then return nil, why == "limit" and "limit" or "data" end
    local left
    left, why = room(data, 1, MAX_DATA)
    if not left then return nil, why end
    local ok, cbor = pcall(U.SerializeCBOR, data)
    if not ok or type(cbor) ~= "string" then return nil, "data" end
    if #cbor > MAX_DATA then return nil, "limit" end
    if not sound(cbor) then return nil, "data" end
    local done, text = pcall(pack, cbor)
    if not done then return nil, "data" end
    if #text > MAX_TEXT then return nil, "size" end
    return text
end

local function unpackText(rest)
    return U.DecompressString(U.DecodeBase64(rest), METHOD.Deflate)
end

-- The table, and the format it was written in.
local function read(text)
    if type(text) ~= "string" or not text:find("^%d+:%x+:") then return nil, "foreign" end
    if #text > MAX_TEXT then return nil, "size" end
    local format, check, rest = text:match("^(%d+):(%x+):(.*)$")
    local summed, right = pcall(sum, format .. ":" .. rest)
    if not summed or check ~= right then return nil, "damaged" end
    if tonumber(format) > FORMAT then return nil, "newer" end
    local ok, cbor = pcall(unpackText, rest)
    if not ok or type(cbor) ~= "string" then return nil, "data" end
    if not sound(cbor) then return nil, "limit" end
    local fine, data = pcall(U.DeserializeCBOR, cbor)
    if not fine or type(data) ~= "table" then return nil, "data" end
    return data, tonumber(format)
end

---------------------------------------------------------------------------------------------------------------------
-- The checks
---------------------------------------------------------------------------------------------------------------------
m2.allow("CompressString DecompressString EncodeBase64 DecodeBase64 SerializeCBOR DeserializeCBOR C_EncodingUtil CBOR Base64 Deflate Zlib "
	.. "M4Texts invalid data string expected got error failed input length depth nested unsupported type value function")

local titles = {}
local function title(text) titles[#titles + 1] = text return text end
local T = {
	back = title("module: a table comes back as it left, with the code of the manual"),
	sum = title("module: the sum in a text is the CRC-32"),
	damage = title("module: a text damaged at any position is refused, without an error"),
	limits = title("module: a text too deep, or that lies about its length, does not reach the client"),
	form = title("client: how a table begins in CBOR"),
	size = title("client: the bytes of 120 invented members"),
	write = title("client: time to write them: CBOR, Deflate, Base64"),
	read = title("client: time to read them: Base64, Deflate, CBOR"),
	check = title("client: time of what the manual adds: the sum, the look at the lengths"),
	grow = title("client: 6 KB that become 6 MB"),
	base64 = title("client: Base64 that is damaged"),
	deflate = title("client: a Deflate text cut short"),
	behind = title("client: a Deflate text with more behind its end"),
	zlib = title("client: a Zlib text with a wrong sum"),
	cut = title("client: CBOR cut short"),
	more = title("client: CBOR with more behind its end"),
	claim = title("client: CBOR of a list that says a million entries and has none"),
	deep = title("client: CBOR of 60 tables inside tables"),
	shared = title("client: CBOR with a table said twice (tags 28 and 29)"),
	fn = title("client: a function given to SerializeCBOR"),
	odd = title("client: numbers that are none or infinite, there and back"),
	holes = title("client: a list with a hole, and one with a name too, there and back"),
}

local function members(n)
	local list = {}
	for i = 1, n do
		list[i] = { id = ("Player-1-%08X"):format(i * 7919), level = i % 60 + 1, main = i % 4 == 0, part = i / 8, note = i % 5 == 0 and "raids on Tuesday" or nil }
	end
	return { s = "members", list = list }
end

local function same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for key, value in pairs(a) do if not same(value, b[key]) then return false end end
	for key in pairs(b) do if a[key] == nil then return false end end
	return true
end

-- What the client does with it, in words with no name in them
local function does(fn, ...)
	local ok, value = pcall(fn, ...)
	if not ok then return "raises: " .. m2.outline(value) end
	if type(value) == "string" then return ("gives a text of %d bytes"):format(#value) end
	if type(value) == "table" then
		local n = 0
		for _ in pairs(value) do n = n + 1 end
		return ("gives a table of %d"):format(n)
	end
	return "gives " .. (value == nil and "nil" or "a " .. type(value))
end

-- ms of one call, over many
local function time(fn, ...)
	if not debugprofilestop then return "no clock" end
	local from, n = debugprofilestop(), 0
	repeat n = n + 1 fn(...) until debugprofilestop() - from >= 5 or n >= 200
	return ("%.3f ms"):format((debugprofilestop() - from) / n)
end

local function hex(text)
	return (text:sub(1, 12):gsub(".", function(c) return ("%02x"):format(c:byte()) end))
end

-- A whole text of data made by hand
local function forge(cbor)
	local rest = U.EncodeBase64(U.CompressString(cbor, METHOD.Deflate))
	return "1:" .. sum("1:" .. rest) .. ":" .. rest
end

local steps = {}

steps[#steps + 1] = { T.back, function(state)
	local wrong = {}
	for i, data in ipairs({ members(ns.textsMembers or 40), {}, { 1, 2, 3 }, { { { { { { { 8 } } } } } } }, { a = -1, b = 0.1, c = 2 ^ 40, d = "\0\255|", e = false } }) do
		local text, why = write(data)
		local back, whyNot = read(text)
		if not same(back, data) then wrong[#wrong + 1] = ("%d (%s, %s)"):format(i, tostring(why), tostring(whyNot)) end
	end
	session.check(state, T.back, not wrong[1], "5 of 5 tables", wrong[1] and "not " .. table.concat(wrong, ", ") or "5 of 5 tables")
end }

steps[#steps + 1] = { T.sum, function(state)
	local came = sum("123456789")
	session.check(state, T.sum, came == "2639f4cb", "2639f4cb", came)
end }

steps[#steps + 1] = { T.damage, function(state)
	local text = write({ s = "1:4f", av = "1.0.1" })
	local tried, passed, raised = 0, 0, 0
	local function try(bad)
		if bad == text then return end
		local ok, data = pcall(read, bad)
		tried = tried + 1
		if not ok then raised = raised + 1 elseif data ~= nil then passed = passed + 1 end
	end
	for at = 1, #text do
		local before, here, after = text:sub(1, at - 1), text:sub(at, at), text:sub(at + 1)
		for _, other in ipairs({ "0", "1", "A", "b", "/", "=", ":", " " }) do try(before .. other .. after) end
		try(before .. after)
		try(before .. here .. here .. after)
		try(before)
	end
	session.check(state, T.damage, tried > 300 and passed == 0 and raised == 0, "none of them read",
		("%d tried, %d read, %d raised"):format(tried, passed, raised))
end }

steps[#steps + 1] = { T.limits, function(state)
	local real, asked, list = U.DeserializeCBOR, 0, {}
	-- on a copy of the functions: those of the client are not touched
	local kept = U
	U = setmetatable({ DeserializeCBOR = function(...) asked = asked + 1 return real(...) end }, { __index = kept })
	local ok, err = pcall(function()
		for i, cbor in ipairs({ ("\129"):rep(16000) .. "\1", "\154\255\255\255\255\1", "\129\1\1", "\129\250\127\128\0\0" }) do
			local data, why = read(forge(cbor))
			list[i] = data == nil and why or "read"
		end
	end)
	U = kept
	if not ok then error(err, 0) end
	local came = table.concat(list, ", ") .. "; asked " .. asked .. " times"
	session.check(state, T.limits, came == "limit, limit, limit, limit; asked 0 times", "limit four times, asked 0 times", came)
end }

steps[#steps + 1] = { T.form, function(state)
	session.fact(state, T.form, ("a list %s, names %s, empty %s"):format(hex(U.SerializeCBOR({ 1, "a", 0.5 })), hex(U.SerializeCBOR({ x = 1.5 })),
		hex(U.SerializeCBOR({}))))
end }

steps[#steps + 1] = { T.size, function(state)
	local data = members(ns.textsMembers or 120)
	local cbor = U.SerializeCBOR(data)
	local small = U.CompressString(cbor, METHOD.Deflate)
	local rest = U.EncodeBase64(small)
	session.fact(state, T.size, ("CBOR %d, Deflate %d, the text %d"):format(#cbor, #small, #rest + 11))
	session.fact(state, T.write, ("%s, %s, %s"):format(time(U.SerializeCBOR, data), time(U.CompressString, cbor, METHOD.Deflate), time(U.EncodeBase64, small)))
	session.fact(state, T.read, ("%s, %s, %s"):format(time(U.DecodeBase64, rest), time(U.DecompressString, small, METHOD.Deflate), time(U.DeserializeCBOR, cbor)))
	session.fact(state, T.check, ("%s, %s"):format(time(sum, rest), time(sound, cbor)))
end }

steps[#steps + 1] = { T.grow, function(state)
	local small = U.CompressString(("\0"):rep(6 * 1024 * 1024), METHOD.Deflate)
	local from = debugprofilestop and debugprofilestop() or 0
	local what = does(U.DecompressString, small, METHOD.Deflate)
	session.fact(state, T.grow, ("%d bytes: %s, in %.1f ms"):format(#small, what, (debugprofilestop and debugprofilestop() or 0) - from))
end }

steps[#steps + 1] = { T.base64, function(state)
	session.fact(state, T.base64, ("a letter missing: %s; a star in it: %s; spaces in it: %s"):format(does(U.DecodeBase64, "AAA"), does(U.DecodeBase64, "AA*A"),
		does(U.DecodeBase64, "AA AA")))
end }

steps[#steps + 1] = { T.deflate, function(state)
	local text = ("a text of some length, "):rep(9)
	local small, zlib = U.CompressString(text, METHOD.Deflate), U.CompressString(text, METHOD.Zlib)
	session.fact(state, T.deflate, does(U.DecompressString, small:sub(1, -4), METHOD.Deflate))
	session.fact(state, T.behind, does(U.DecompressString, small .. "more", METHOD.Deflate))
	local last = zlib:byte(-1)
	session.fact(state, T.zlib, does(U.DecompressString, zlib:sub(1, -2) .. string.char((last + 1) % 256), METHOD.Zlib))
end }

steps[#steps + 1] = { T.cut, function(state)
	session.fact(state, T.cut, does(U.DeserializeCBOR, "\131\1\2"))
	session.fact(state, T.more, does(U.DeserializeCBOR, "\129\1\1"))
	local kb, from = collectgarbage("count"), debugprofilestop and debugprofilestop() or 0
	local what = does(U.DeserializeCBOR, "\154\0\15\66\64\1")
	session.fact(state, T.claim, ("%s, in %.1f ms, with %.0f KB"):format(what, (debugprofilestop and debugprofilestop() or 0) - from, collectgarbage("count") - kb))
	session.fact(state, T.deep, ("%s; of 101: %s"):format(does(U.DeserializeCBOR, ("\129"):rep(60) .. "\1"), does(U.DeserializeCBOR, ("\129"):rep(101) .. "\1")))
	session.fact(state, T.shared, does(U.DeserializeCBOR, "\130\216\28\129\1\216\29\0"))
end }

steps[#steps + 1] = { T.fn, function(state)
	session.fact(state, T.fn, does(U.SerializeCBOR, { fn = print }))
	local out = {}
	for i, number in ipairs({ 0 / 0, math.huge, -math.huge }) do
		local ok, back = pcall(function() return U.DeserializeCBOR(U.SerializeCBOR({ number }))[1] end)
		out[i] = not ok and "raises" or type(back) ~= "number" and "a " .. type(back) or (back == number or back ~= back) and "the same" or "another number"
	end
	session.fact(state, T.odd, ("none %s, infinite %s, below 0 %s"):format(unpack(out)))
	for i, list in ipairs({ { 1, nil, 3 }, { 1, 2, name = 3 } }) do
		local ok, back = pcall(function() return U.DeserializeCBOR(U.SerializeCBOR(list)) end)
		out[i] = not ok and "raises" or same(back, list) and "the same" or "another table"
	end
	session.fact(state, T.holes, ("a hole: %s; a name too: %s"):format(out[1], out[2]))
end }

local part = { key = "texts", title = "Texts from other players", titles = titles, help = "of those only the checks of C_EncodingUtil: nothing is sent" }

function part.begin(state, done)
	if type(U) ~= "table" or not METHOD then
		for _, name in ipairs(titles) do session.skip(state, name, "this client has no C_EncodingUtil") end
		return done()
	end
	local at = 0
	local function go()
		at = at + 1
		local one = steps[at]
		if not one then return done() end
		session.try(state, one[1], function() one[2](state) end)
		if one[1] == T.damage or one[1] == T.size then return ns.later(0, go) end      -- the longest ones: the rest is for the next frame
		go()
	end
	go()
end

-- All of it is done at the command.
function part.needs() return nil end

session.add(part)
