-- The code of docs/wiki/Texts-From-Others.md (docs/adr/0013), as it is written there: it reads what was written, refuses what
-- was damaged at every position, and gives the client nothing that passes its limits.
local REASONS = { foreign = true, size = true, damaged = true, newer = true, limit = true, data = true }

-- The functions of the page in this client: { read, write, sound, mayRead, sum }, and U, the client's own.
local function page(how)
	local E = getfenv(LibStub.GetLibrary)
	LibStub.libs, LibStub.minors = {}, {}
	for _, name in ipairs({ "Comm", "Safe" }) do load(("AzerothLib-%s-1.0/AzerothLib-%s-1.0.lua"):format(name, name)) end
	local T = { U = loadEncoding(how), printed = {} }
	E.print = function(...) T.printed[#T.printed + 1] = table.concat({ ... }, " ") end
	local code = readFile("docs/wiki/Texts-From-Others.md"):match("```lua\n(.-)```")
	code = code .. "\nreturn read, write, sound, mayRead, sum\n"
	T.read, T.write, T.sound, T.mayRead, T.sum = setfenv(assert(loadstring(code, "@Texts-From-Others")), E)("MyAddon", {})
	Client.advance(1)          -- the message of the page comes back from the guild, and is read
	T.U.seen.reads = 0
	return T
end

local function same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for key, value in pairs(a) do if not same(value, b[key]) then return false end end
	for key in pairs(b) do if a[key] == nil then return false end end
	return true
end

-- A text that somebody made by hand, with a right sum: the data as it is given, or rest as it is.
local function forge(T, data, format, rest)
	rest = rest or T.U.EncodeBase64(T.U.CompressString(data, 0))
	format = format or "1"
	return format .. ":" .. T.sum(format .. ":" .. rest) .. ":" .. rest
end

local function refused(T, text, why, note)
	local ok, data, reason = pcall(T.read, text)
	if not ok then error(("%s: raised %s"):format(note or "read", tostring(data)), 2) end
	if data ~= nil or not REASONS[reason] or (why and reason ~= why) then
		error(("%s: expected %s, got %s and %s"):format(note or "read", why or "a refusal", tostring(data), tostring(reason)), 2)
	end
end

local MEMBERS = { s = "members", list = { { name = "Ann", level = 60, main = true }, { name = "B\195\169a", level = 12, x = -3.25 }, { name = "", level = 0 } } }

it("a table comes back as it left", function()
	local T = page()
	for i, data in ipairs({ MEMBERS, {}, { 1, 2, 3 }, { { { { { { { 8 } } } } } } }, { [3] = "three", yes = true, no = false },
		{ long = ("abc"):rep(3000), big = 2 ^ 52, small = -1e-7, zero = 0, bytes = "\0\255|\r\n" } }) do
		local text, why = T.write(data)
		eq(type(text), "string", i .. ": " .. tostring(why))
		local back, format = T.read(text)
		eq(same(back, data), true, tostring(i))
		eq(format, 1)
		eq(text:find("[^A-Za-z0-9+/=:]"), nil, "nothing that a chat or a box of the game changes")
	end
end)

it("the sum is the CRC-32 of the text", function()
	local T = page()
	eq(T.sum("123456789"), "2639f4cb", "the published value, cbf43926, with its last byte first")
	eq(T.sum(""), "00000000")
end)

it("damage at every position of a short text is found: a byte changed, lost, doubled, swapped, or the rest cut", function()
	local T = page()
	local text = T.write({ s = "1:4f", av = "1.0.1" })
	eq(#text < 60, true, #text .. " bytes")
	for at = 1, #text do
		local before, here, after = text:sub(1, at - 1), text:sub(at, at), text:sub(at + 1)
		for byte = 0, 255 do
			if string.char(byte) ~= here then refused(T, before .. string.char(byte) .. after, nil, at .. " changed to " .. byte) end
		end
		refused(T, before .. after, nil, at .. " lost")
		refused(T, before .. here .. here .. after, nil, at .. " doubled")
		refused(T, before, nil, "cut before " .. at)
		if after ~= "" and after:sub(1, 1) ~= here then
			refused(T, before .. after:sub(1, 1) .. here .. after:sub(2), nil, at .. " swapped with the next")
		end
	end
	eq(T.U.seen.reads, 0, "the client was given nothing")
end)

it("a piece lost, doubled, swapped or of another text is found, at every position and of every length", function()
	local T = page()
	local text, other = T.write(MEMBERS), T.write({ s = "members", list = { { name = "Ann", level = 61, main = true }, { name = "Bea", level = 12, x = 3 } } })
	for _, size in ipairs({ 2, 3, 4, 7, 16, 32 }) do
		for at = 1, #text, size > 4 and 1 or size do
			local before, piece, after = text:sub(1, at - 1), text:sub(at, at + size - 1), text:sub(at + size)
			refused(T, before .. after, nil, size .. " lost at " .. at)
			refused(T, before .. piece .. piece .. after, nil, size .. " doubled at " .. at)
			if before ~= other:sub(1, at - 1) then refused(T, before .. other:sub(at), nil, "ended as another at " .. at) end
			for to = at + size, #text - size + 1, size do
				local moved = text:sub(to, to + size - 1)
				if moved ~= piece then
					refused(T, before .. moved .. text:sub(at + size, to - 1) .. piece .. text:sub(to + size), nil, size .. " swapped " .. at .. " and " .. to)
				end
			end
		end
	end
	eq(T.U.seen.reads, 0)
end)

it("by Comm: with one piece lost, doubled or swapped the handler gets a text, and the addon no table", function()
	local T = page()
	eq(table.concat(T.printed, "; "), "Me is level 42")
	local list = {}
	for i = 1, 90 do list[i] = { id = i * 7919 % 1000003, note = T.sum(tostring(i)) } end
	local pieces = LibStub("AzerothLib-Comm-1.0").Frame(T.write({ level = 7, list = list }), 248)
	eq(#pieces > 4, true)
	local function hear(order)
		for _, i in ipairs(order) do Client.hear("MyAddon", pieces[i], "GUILD", "Bea") end
		Client.advance(61)      -- another minute, another budget
	end
	local all = {}
	for i = 1, #pieces do all[i] = i end
	for i = 2, #pieces - 1 do
		local lost, twice, swapped = {}, {}, {}
		for at = 1, #pieces do
			if at ~= i then lost[#lost + 1] = at end
			twice[#twice + 1], swapped[at] = at, at
			if at == i then twice[#twice + 1] = at end
		end
		swapped[i], swapped[i == 2 and 3 or 2] = swapped[i == 2 and 3 or 2], swapped[i]
		hear(lost) hear(twice) hear(swapped)
		eq(#T.printed, 1, "piece " .. i)
	end
	hear(all)
	eq(T.printed[2], "Bea is level 7")
end)

it("a newer format is told from damage, and an older form of the addon is foreign", function()
	local T = page()
	local newer = forge(T, nil, "2", "anything {} at all")
	refused(T, newer, "newer")
	refused(T, forge(T, nil, "10000000000000000000000", "x"), "newer")
	refused(T, "2" .. T.write(MEMBERS):sub(2), "damaged", "a damaged number is no reason to update")
	refused(T, newer:sub(1, -2), "damaged")
	refused(T, forge(T, nil, "0", ""), "data")
	for _, old in ipairs({ "2|REC|AKFh", "1|OPEN|AKFh", "AZACCORD1:0a1b2c3d:AKFh", "!FDCP:BAK:1:AKFh", "^1^S1^^", "version:1.2.0", "", "1:", ":" }) do
		refused(T, old, "foreign", old)
	end
	for _, value in ipairs({ 1, true, {}, print }) do refused(T, value, "foreign") end
	refused(T, nil, "foreign")
	refused(T, "1:0:" .. ("x"):rep(8189), "size")
	refused(T, "2|REC|" .. ("A"):rep(9000), "foreign", "an old text that is long goes to its reader")
end)

it("a text made by hand never raises, and gives the client nothing past the limits", function()
	local T = page()
	local function hostile(data, why, note)
		T.U.seen.reads = 0
		refused(T, forge(T, data), why, note)
		if why == "limit" then eq(T.U.seen.reads, 0, note .. ": the client was not asked") end
	end
	hostile(("\129"):rep(9) .. "\1", "limit", "nine deep")
	hostile(("\129"):rep(16000) .. "\1", "limit", "16000 deep")
	hostile(("\159"):rep(16000), "limit", "16000 deep, without a length")
	for _, data in ipairs({ "\159\1\255", "\191\1\2\255", "\191\1\255", "\191\1\2\3\255", "\129\127\1\2\255", "\129\127\129\1\255", "\129\95\97\97\255",
		"\129\127\127\97\97\255\255", "\129\248\0", "\129\248\24", "\129\248\255" }) do
		hostile(data, "limit", "what the client never writes: " .. data:gsub(".", function(c) return ("%02x"):format(c:byte()) end))
	end
	hostile("\129" .. ("\193"):rep(16000) .. "\1", "limit", "tags")
	hostile("\129" .. ("\127"):rep(9), "limit", "texts inside texts")
	hostile("\154\255\255\255\255\1", "limit", "a list that says four thousand million")
	hostile("\155" .. ("\255"):rep(8), "limit", "a list that says more than a number holds")
	hostile("\186\255\255\255\255\1\1", "limit", "a map that says it")
	hostile("\162\1\1\2", "limit", "a map with a value missing")
	hostile("\129\122\255\255\255\255a", "limit", "a text that says it")
	hostile("\130\1", "limit", "one missing")
	hostile("\129\1\1", "limit", "one too many")
	hostile("\129\255", "limit", "an end where there is none")
	hostile("\255", "limit", "only an end")
	hostile("", "limit", "nothing")
	hostile("\129\25", "limit", "a number cut")
	for first = 28, 30 do hostile("\129" .. string.char(first), "limit", "no such length") end
	hostile("\129\31", "limit", "a number without an end")
	for name, number in pairs({ ["half, none"] = "\249\126\0", ["half, infinite"] = "\249\124\0", ["half, minus infinite"] = "\249\252\0",
		["single, none"] = "\250\127\192\0\0", ["single, infinite"] = "\250\127\128\0\0", ["single, minus infinite"] = "\250\255\128\0\0",
		["double, none"] = "\251\127\248\0\0\0\0\0\0", ["double, infinite"] = "\251\127\240\0\0\0\0\0\0", ["double, minus infinite"] = "\251\255\240\0\0\0\0\0\0" }) do
		hostile("\129" .. number, "limit", name)
		hostile("\161" .. number .. "\1", "limit", name .. ", as a key")
	end
	hostile("\1", "data", "a number and no table")
	hostile("\97a", "data", "a text and no table")
	hostile("\161\246\1", "data", "nil as a key")
	-- the greatest numbers that are one are read
	eq(T.read(forge(T, "\129\249\123\255"))[1], 65504)
	eq(T.read(forge(T, "\129\250\127\127\255\255"))[1] > 3.4e38, true)
	eq(T.read(forge(T, "\129\251\127\239\255\255\255\255\255\255"))[1] > 1.7e308, true)
	-- what does not come out of Base64 or of Deflate
	for _, rest in ipairs({ "", "*", "AAA", "AKFh", T.U.EncodeBase64("\1\0") }) do refused(T, forge(T, nil, "1", rest), "data") end
end)

it("a text that grows is refused before a table is made, and no more than a thousand times its length was in memory", function()
	local T = page()
	refused(T, forge(T, "\90\0\88\0\0" .. ("\0"):rep(5767168)), "limit")
	eq(T.U.seen.inflated <= 8192 * 3 / 4 * 1032, true, T.U.seen.inflated .. " bytes")
	eq(T.U.seen.reads, 0)
	refused(T, forge(T, ("\0"):rep(20 * 1024 * 1024)), "size")
	eq(T.U.seen.inflated < 6000000, true, "the longer one was not unpacked")
	-- the worst that fits: 16 KB of empty tables
	local most = "\153\63\253" .. ("\128"):rep(16381)
	eq(#T.read(forge(T, most)), 16381)
	refused(T, forge(T, "\153\63\254" .. ("\128"):rep(16382)), "limit")
end)

it("random texts with a right sum never raise and never pass the limits", function()
	math.randomseed(20261227)
	local T = page({ handles = true })
	local good = T.U.SerializeCBOR(MEMBERS)
	local passed = 0
	for round = 1, 6000 do
		local data
		if round % 2 == 0 then
			local out = {}
			for i = 1, math.random(1, 24) do out[i] = string.char(math.random(3) == 1 and math.random(0, 255) or math.random(128, 191)) end
			data = table.concat(out)
		else
			data = good
			for _ = 1, math.random(1, 4) do
				local at = math.random(1, #data)
				data = data:sub(1, at - 1) .. string.char(math.random(0, 255)) .. data:sub(at + math.random(0, 2))
			end
		end
		local ok, back, why = pcall(T.read, forge(T, data))
		if not ok then error(("raised %s for %q"):format(tostring(back), data)) end
		eq(back ~= nil or REASONS[why] == true, true)
		if back then passed = passed + 1 end
	end
	eq(passed > 50, true, passed .. " were tables, and may be")
	eq(T.U.seen.deepest <= 9, true, "a value in the eighth table, not deeper: " .. T.U.seen.deepest)
	eq(T.U.seen.claimed <= 200, true, "no length that is not there: " .. T.U.seen.claimed)
end)

it("a table of others is never inside itself, also with a client that can write one", function()
	local T = page({ handles = true })
	local loop = "\216\28\129\216\29\0"      -- the table 0, whose first value is the table 0
	local made = T.U.DeserializeCBOR(loop)
	eq(made[1], made, "the client would make it")
	T.U.seen.reads = 0
	refused(T, forge(T, loop), "limit")
	eq(T.U.seen.reads, 0)
end)

it("write refuses what cannot be sent, and what the others would refuse", function()
	local T = page()
	local loop = {}
	loop.me = loop
	local deep = 1
	for _ = 1, 9 do deep = { deep } end
	local E = getfenv(LibStub.GetLibrary)
	local secret = "hush"
	E.issecretvalue = function(value) return value == secret end
	-- tables that are there twice, each level of them: written out they would be 2 ^ 60. A list of them hides how deep they are.
	local double, doubles = { 1 }, {}
	for i = 1, 60 do doubles[i], double = double, { double, double } end
	local chain, chained = { 1 }, {}
	for i = 1, 60 do chained[i], chain = chain, { chain } end
	local eight = { { 1 } }
	for _ = 1, 6 do eight = { eight, eight, eight, eight, eight } end
	local many = {}
	for i = 1, 16385 do many[i] = 1 end
	local back = { name = "Ann" }
	back.guild = { members = { back } }
	local asked = T.U.seen.writes
	local function refuses(why, list)
		for name, data in pairs(list) do
			local ok, text, reason = pcall(T.write, data)
			eq(ok, true, name .. ": " .. tostring(text))
			eq(text, nil, name)
			eq(reason, why, name)
		end
	end
	refuses("limit", { loop = loop, deep = deep, doubles = doubles, chained = chained, ["5 ^ 6 tables"] = eight, back = back, many = many })
	refuses("data", { ["a function"] = { f = print }, secret = { secret }, ["no table"] = 5, ["a table as a key"] = { [{}] = 1 }, ["itself as a key"] = (function()
		local t = {} t[t] = 1 return t end)(), ["a function as a key"] = { [print] = 1 }, ["a thread"] = { coroutine.create(print) } })
	eq(T.U.seen.writes, asked, "the client was asked for none of these")
	refuses("data", { ["no number"] = { 0 / 0 }, infinite = { x = math.huge }, ["minus infinite"] = { -math.huge } })
	refuses("limit", { ["17 KB"] = { ("x"):rep(17000) } })
	-- a table that is there twice, and not more, is no mistake
	local shared = { 1, 2 }
	eq(same(T.read(T.write({ a = shared, b = shared })), { a = { 1, 2 }, b = { 1, 2 } }), true)
	math.randomseed(1)
	local noise = {}
	for i = 1, 9000 do noise[i] = string.char(math.random(0, 255)) end
	local text, why = T.write({ table.concat(noise) })
	eq(text, nil)
	eq(why, "size")
end)

it("with the limits of a backup and without compression, as the page says, more than 20000 entries come back", function()
	page()
	local E = getfenv(LibStub.GetLibrary)
	local code = readFile("docs/wiki/Texts-From-Others.md"):match("```lua\n(.-)```")
	for from, to in pairs({ ["MAX_TEXT = 8192"] = "MAX_TEXT = 262144", ["MAX_DATA = 16384"] = "MAX_DATA = 196608", ['"MyAddon"'] = '"MyBackup"',
		["U.CompressString(cbor, METHOD.Deflate)"] = "cbor", ["U.DecompressString(U.DecodeBase64(rest), METHOD.Deflate)"] = "U.DecodeBase64(rest)" }) do
		local n
		code, n = code:gsub(from:gsub("%p", "%%%0"), to)
		eq(n, 1, from)
	end
	local read, write = setfenv(assert(loadstring(code .. "\nreturn read, write")), E)("MyAddon", {})
	local rows = {}
	for i = 1, 4500 do rows[i] = { i, i % 60, i % 7, true } end
	local text, why = write(rows)
	eq(why, nil)
	eq(#text > 40000, true, #text .. " bytes")
	local back, bad = read(text)
	eq(back ~= nil, true, tostring(bad))
	eq(same(back, rows), true)
end)

it("a client that does other things than this one never makes write or read raise", function()
	local text = page().write(MEMBERS)
	for name, how in pairs({ ["tables without a length"] = { endless = true }, ["a CompressString that gives nothing"] = { silent = true } }) do
		local T = page()
		for key, fn in pairs(loadEncoding(how)) do T.U[key] = fn end
		local ok, made, why = pcall(T.write, MEMBERS)
		eq(ok, true, name .. ": " .. tostring(made))
		eq(made, nil, name)
		eq(why, "data", name)
		if how.silent then refused(T, text, "damaged", name) end
	end
	local T = page({ functions = true })
	eq(select(2, T.write({ 1, print })), "data", "a function is found by the page, not by the client")
end)

it("a sender has a budget for each minute, and the others have theirs", function()
	local T = page()
	Client.advance(61)
	local text = ("x"):rep(8192)
	for i = 1, 8 do eq(T.mayRead("Eve", text), true, tostring(i)) end
	eq(T.mayRead("Eve", "x"), false)
	eq(T.mayRead("Ann", text), true)
	Client.advance(59)
	eq(T.mayRead("Eve", "x"), false)
	Client.advance(2)
	eq(T.mayRead("Eve", text), true)
	-- and by Comm: what is over it is not read
	T.U.seen.reads = 0
	local small = T.write({ level = 5 })
	for _ = 1, 3000 do Client.hear("MyAddon", small, "GUILD", "Mallory") end
	eq(T.U.seen.reads, 64, "a short text counts as 1 KB")
	-- the shortest text with the most work in it: 63 bytes, 16381 tables
	Client.advance(61)
	T.U.seen.reads = 0
	local dense = forge(T, "\153\63\253" .. ("\128"):rep(16381))
	eq(#dense < 100, true)
	local allowed = 0
	for _ = 1, 3000 do if T.mayRead("Mallory", dense) then allowed = allowed + 1 end end
	eq(allowed, 64)
end)

it("a text that a mail or a chat has wrapped is read once its spaces are out, as the page says", function()
	local T = page()
	local text = T.write(MEMBERS)
	local wrapped = " " .. text:gsub("(....................)", "%1\r\n") .. "\n"
	eq(T.read(wrapped), nil)
	eq(same(T.read((wrapped:gsub("[^A-Za-z0-9+/=:]", ""))), MEMBERS), true)
	-- the spaces of web pages: one that does not break, and one without a width
	wrapped = "\226\128\139" .. text:sub(1, 30) .. "\194\160" .. text:sub(31)
	eq(same(T.read((wrapped:gsub("[^A-Za-z0-9+/=:]", ""))), MEMBERS), true)
end)
