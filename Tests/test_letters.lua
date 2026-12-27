-- The code of docs/wiki/Letters-And-Accents.md (docs/adr/0014), as it is written there, with and without the C_Intl of the client.
local function page(how)
	local E = getfenv(LibStub.GetLibrary)
	E.C_Intl = nil
	if how ~= "none" then loadIntl(how) end
	local printed = {}
	E.print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end
	local code, example = readFile("docs/wiki/Letters-And-Accents.md"):match("```lua\n(.-)```.-```lua\n(.-)```")
	local T = {}
	T.lower, T.upper, T.key, T.clip, T.first, T.speak, T.search =
		setfenv(assert(loadstring(code .. example .. "\nreturn lower, upper, key, clip, first, speak, search\n", "@Letters")), E)()
	T.printed = printed
	return T
end

it("the example prints what the page says", function()
	local said = {}
	for wanted in readFile("docs/wiki/Letters-And-Accents.md"):gmatch('print%(table%.concat[^\n]-%-%- ([^\n]+)\n') do said[#said + 1] = wanted end
	eq(#said, 3)
	eq(table.concat(page().printed, "|"), table.concat(said, "|"))
end)

it("a search does not look at capitals and accents: Latin, Greek, Cyrillic, Vietnamese, Turkish", function()
	local key = page().key
	for _, pair in ipairs({ { "Élodie", "elodie" }, { "ÀÈÌÒÙ", "aeiou" }, { "Straße", "strasse" }, { "Łódź", "lodz" }, { "Bjørn", "BJORN" }, { "Œuvre", "oeuvre" },
		{ "Ελλάδα", "ελλαδα" }, { "ΟΔΟΣ", "οδος" }, { "Йод Ёлка", "иод елка" }, { "Đặng", "dang" }, { "İstanbul", "istanbul" }, { "Işık", "isik" },
		{ "Ｆｕｌｌ", "full" }, { "ﬁn", "fin" } }) do
		eq(key(pair[1]), key(pair[2]), pair[1])
	end
	eq(key("Anna-Bell 7%"), "anna-bell 7%")
	eq(key(""), "")
end)

it("Chinese and Korean are found as they are, also a part", function()
	local key = page().key
	eq(key("中文公会"):find(key("公会"), 1, true) ~= nil, true)
	eq(key("한국어 길드"):find(key("길드"), 1, true) ~= nil, true)
	eq(key("中文"):find(key("公"), 1, true), nil)
	eq(key("한국"):find(key("길"), 1, true), nil)
end)

it("two different letters stay different", function()
	local key, seen = page().key, {}
	for _, word in ipairs({ "pero", "però!", "мир", "мор", "中", "文", "가", "나", "ñu", "mu" }) do
		eq(seen[key(word)], nil, word)
		seen[key(word)] = true
	end
end)

it("small letters and capitals", function()
	local T = page()
	eq(T.upper("Attività"), "ATTIVITÀ")
	eq(T.upper("имя"), "ИМЯ")
	eq(T.upper("Straße"), "STRASSE")
	eq(T.lower("ÉLODIE МИР ΩΜ"), "élodie мир ωμ")
end)

it("capitals of the language that the addon speaks, and of the game again", function()
	local T = page()
	eq(T.upper("istanbul"), "ISTANBUL")
	T.speak("tr_TR")
	eq(T.upper("istanbul"), "İSTANBUL")
	eq(T.lower("ISPARTA"), "ısparta")
	T.speak("el_GR")
	eq(T.upper("Ελλάδα"), "ΕΛΛΑΔΑ")
	T.speak(nil)
	eq(T.upper("istanbul"), "ISTANBUL")
	for _, how in ipairs({ "none", { silent = true } }) do
		T = page(how)
		T.speak("tr_TR")
		eq(T.upper("istanbul"), "ISTANBUL")
	end
end)

it("a whole name with an accent, by the pattern of the page", function()
	local from, to = readFile("docs/wiki/Letters-And-Accents.md"):match("Write `(%%f%[A[^`]-)Zoë([^`]-)`")
	local function bytes(set) return (set:gsub("\\(%d+)", function(n) return string.char(tonumber(n)) end)) end
	local pattern = bytes(from) .. "Zoë" .. bytes(to)
	eq(("Zoë, Zoëlle, aZoë, éZoë, (Zoë)"):gsub(pattern, "X"), "X, Zoëlle, aZoë, éZoë, (X)")
	eq(("Zoë"):gsub(pattern, "X"), "X")
end)

it("a client without C_Intl, or one that gives nothing: A to Z, and no letter is broken", function()
	for _, how in ipairs({ "none", { silent = true } }) do
		local T = page(how)
		eq(T.upper("Attività 中"), "ATTIVITà 中")
		eq(T.lower("ÉLODIE"), "Élodie")
		eq(T.key("ÉLODIE Bell"), "Élodie bell")
		eq(#T.search("elo"), 0)
		eq(T.search("rn")[1], "Bjørn")
	end
end)

local MIXED = "aé中😀жz한"
it("a cut at any place leaves whole letters, as many as there is room for", function()
	local T = page()
	local ends = { [0] = true }        -- where a letter ends
	local at = 0
	for letter in MIXED:gmatch("[^\128-\191][\128-\191]*") do at = at + #letter ends[at] = true end
	for bytes = 0, #MIXED + 2 do
		local cut = T.clip(MIXED, bytes)
		eq(MIXED:sub(1, #cut), cut)
		eq(#cut <= bytes and ends[#cut], true, bytes .. " bytes")
		for more = #cut + 1, math.min(bytes, #MIXED) do eq(ends[more], nil, "more letters had room in " .. bytes) end
	end
	for letters = 0, 9 do eq(select(2, T.first(MIXED, letters):gsub("[^\128-\191]", "")), math.min(letters, 7)) end
	eq(T.first(MIXED, 3), "aé中")
	eq(T.first(MIXED, 7), MIXED)
	eq(T.clip("hello", -1) .. T.clip("hello", -2) .. T.clip("", -1), "")
	eq(T.clip("\191\191\191", 2), "", "no letter begins there")
end)

it("bytes that are no letters raise nothing", function()
	math.randomseed(14)
	local T = page()
	for _ = 1, 2000 do
		local out = {}
		for i = 1, math.random(0, 12) do out[i] = string.char(math.random(0, 255)) end
		local text = table.concat(out)
		for _, name in ipairs({ "lower", "upper", "key" }) do eq(type(T[name](text)), "string") end
		eq(#T.clip(text, 5) <= 5, true)
		T.first(text, 3)
	end
end)
