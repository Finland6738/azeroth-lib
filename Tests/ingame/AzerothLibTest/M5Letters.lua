-- The part of letters and languages (docs/adr/0014, "To check in the game") in /aztest session: the code of docs/wiki/Letters-And-Accents.md
-- on the real C_Intl, and what the client says of the plurals and the numbers of another language, which docs/wiki/Languages.md relies on.
-- It sends nothing, shows nothing and needs no start of the game. Every text is invented.
local _, ns = ...
local m2, session = ns.m2, ns.session

---------------------------------------------------------------------------------------------------------------------
-- As the page has it, word for word: a test compares the two
---------------------------------------------------------------------------------------------------------------------
local Intl = C_Intl      -- nil on a client without it: then only A to Z change

-- A to Z only, by hand: string.lower follows the settings of the computer.
local function low(text) return (text:gsub("[A-Z]", function(c) return string.char(c:byte() + 32) end)) end
local function high(text) return (text:gsub("[a-z]", function(c) return string.char(c:byte() - 32) end)) end

-- Capitals belong to a language: i becomes İ in Turkish, and in Greek the accent goes. Until speak("tr_TR") it is that of the game.
local context
local function speak(locale)
    local ok, made = pcall(function() return Intl.CreateLocaleContext(locale) end)
    context = ok and made or nil
end
local function lower(text) return context and context:ToLower(text) or Intl and Intl.ToLower(text) or low(text) end
local function upper(text) return context and context:ToUpper(text) or Intl and Intl.ToUpper(text) or high(text) end

-- What a text looks like to a search: no capitals, no accents. Never show it to the player.
local OTHERS = { ["ø"] = "o", ["đ"] = "d", ["ł"] = "l", ["ı"] = "i", ["æ"] = "ae", ["œ"] = "oe" }      -- letters of their own, with no accent to take away
local function key(text)
    local open = Intl and Intl.Normalize(text, Enum.NormalizationForm.Nfkd)      -- é becomes e and an accent behind it
    open = open and Intl.FoldCase(open)
    if not open then return low(text) end
    open = open:gsub("\204[\128-\191]", ""):gsub("\205[\128-\175]", "")          -- the accents, U+0300 to U+036F
    return (open:gsub("[\195-\197][\128-\191]", OTHERS))
end

-- At most so many bytes, and only whole letters.
local function clip(text, bytes)
    if #text <= bytes then return text end
    if bytes < 1 then return "" end
    local at = bytes + 1
    while at > 1 and text:byte(at) >= 128 and text:byte(at) < 192 do at = at - 1 end
    return text:sub(1, at - 1)
end

-- At most so many letters.
local function first(text, letters)
    local n = 0
    for at in text:gmatch("()[^\128-\191]") do
        n = n + 1
        if n > letters then return text:sub(1, at - 1) end
    end
    return text
end
---------------------------------------------------------------------------------------------------------------------
-- The checks
---------------------------------------------------------------------------------------------------------------------
m2.allow("C_Intl CreateLocaleContext SelectPlural FormatNumber FoldCase Normalize ToLower ToUpper CompareStrings M5Letters invalid locale string expected got")

local titles = {}
local function title(text) titles[#titles + 1] = text return text end
local T = {
	search = title("module: a search looks at no capital and no accent, with the code of the manual"),
	case = title("module: small letters and capitals of Latin, Greek and Cyrillic"),
	cut = title("module: a text cut at any byte holds whole letters"),
	plural = title("module: the texts for 1, 2, 5 and 21 in Russian, whatever the client speaks"),
	locale = title("client: the language of C_Intl, and how the client writes its own"),
	forms = title("client: 1, 2, 5, 21 in ru_RU, ru-RU, ruRU, it_IT, ko_KR"),
	other = title("client: capitals of istanbul in tr_TR, of Ελλάδα in el_GR"),
	numbers = title("client: 1234567.5 in en_US, it_IT, ru_RU"),
	lua = title("client: what string.upper and string.lower do to accented letters"),
	length = title("client: strlenutf8 of 7 letters in 15 bytes"),
	order = title("client: the order of strcmputf8i, and of CompareStrings"),
	time = title("client: time of the keys of 1000 names, and of a search among them"),
	bit = title("client: the functions of bit"),
}

local function has(name) return type(C_Intl) == "table" and type(C_Intl[name]) == "function" end

local function forms(locale)
	local ok, text = pcall(function()
		local context, out = C_Intl.CreateLocaleContext(locale), {}
		for i, n in ipairs({ 1, 2, 5, 21 }) do out[i] = tostring(context:SelectPlural(n, Enum.PluralType.Cardinal)) end
		return table.concat(out, " ")
	end)
	return ok and text or "raises"
end

local function number(locale)
	local ok, text = pcall(function() return C_Intl.CreateLocaleContext(locale):FormatNumber(1234567.5, Enum.NumberStyle.Decimal) end)
	-- the sign between the thousands may be a space that does not show: its bytes say which
	return ok and type(text) == "string" and (text:gsub("[^0-9.,]", function(c) return ("<%02x>"):format(c:byte()) end)) or ok and "nothing" or "raises"
end

local WORDS = { "zeta", "Émile", "emil", "Ärger", "apple", "Жук", "мир", "Ωμέγα" }
local function order(less)
	local list = {}
	for i, word in ipairs(WORDS) do list[i] = word end
	local ok = pcall(table.sort, list, less)
	return ok and table.concat(list, " ") or "raises"
end

local steps = {}

steps[#steps + 1] = { T.search, function(state)
	if not has("Normalize") or not has("FoldCase") then return session.skip(state, T.search, "this client has no C_Intl: A to Z only") end
	local wrong = {}
	for _, pair in ipairs({ { "Élodie", "elodie" }, { "Straße", "STRASSE" }, { "Łódź", "lodz" }, { "Ελλάδα", "ελλαδα" }, { "Ёлка", "елка" }, { "Đặng", "dang" } }) do
		if key(pair[1]) ~= key(pair[2]) then wrong[#wrong + 1] = pair[1] .. " " .. key(pair[1]) end
	end
	if not key("中文公会"):find(key("公会"), 1, true) then wrong[#wrong + 1] = "公会" end
	if not key("한국어 길드"):find(key("길드"), 1, true) then wrong[#wrong + 1] = "길드" end
	session.check(state, T.search, not wrong[1], "8 of 8 found", wrong[1] and "not " .. table.concat(wrong, ", ") or "8 of 8 found")
end }

steps[#steps + 1] = { T.case, function(state)
	if not has("ToUpper") or not has("ToLower") then return session.skip(state, T.case, "this client has no C_Intl: A to Z only") end
	local came = upper("Attività имя") .. ", " .. lower("ÉLODIE МИР ΩΜ")
	session.check(state, T.case, came == "ATTIVITÀ ИМЯ, élodie мир ωμ", "ATTIVITÀ ИМЯ, élodie мир ωμ", came)
end }

steps[#steps + 1] = { T.cut, function(state)
	local text, wrong = "aé中😀жz한", 0
	for bytes = 0, #text do
		local cut = clip(text, bytes)
		local nextOne = text:byte(#cut + 1)
		if #cut > bytes or (nextOne and nextOne >= 128 and nextOne < 192) then wrong = wrong + 1 end
	end
	local three = first(text, 3)
	session.check(state, T.cut, wrong == 0 and three == "aé中", "0 wrong, aé中", wrong .. " wrong, " .. three)
end }

steps[#steps + 1] = { T.plural, function(state)
	if not has("CreateLocaleContext") then return session.skip(state, T.plural, "this client has no C_Intl: 1 and the rest only") end
	local came = forms("ru_RU")
	session.check(state, T.plural, came == "one few many one", "one few many one", came)
end }

steps[#steps + 1] = { T.locale, function(state)
	session.fact(state, T.locale, ("%s, %s"):format(has("GetCurrentLocale") and tostring(C_Intl.GetCurrentLocale()) or "no C_Intl", tostring(GetLocale())))
end }

steps[#steps + 1] = { T.forms, function(state)
	local out = {}
	for i, locale in ipairs({ "ru_RU", "ru-RU", "ruRU", "it_IT", "ko_KR" }) do out[i] = forms(locale) end
	session.fact(state, T.forms, table.concat(out, "; "))
end }

steps[#steps + 1] = { T.other, function(state)
	speak("tr_TR")
	local turkish = upper("istanbul")
	speak("el_GR")
	local greek = upper("Ελλάδα")
	speak(nil)
	session.fact(state, T.other, turkish .. ", " .. greek)
end }

steps[#steps + 1] = { T.numbers, function(state)
	session.fact(state, T.numbers, ("%s; %s; %s"):format(number("en_US"), number("it_IT"), number("ru_RU")))
end }

steps[#steps + 1] = { T.lua, function(state)
	local up, down = ("è ж"):upper(), ("È Ж"):lower()
	session.fact(state, T.lua, ("upper %s, lower %s"):format(up == "è ж" and "leaves them" or up == "È Ж" and "changes them well" or "breaks them",
		down == "È Ж" and "leaves them" or down == "è ж" and "changes them well" or "breaks them"))
end }

steps[#steps + 1] = { T.length, function(state)
	session.fact(state, T.length, strlenutf8 and tostring(strlenutf8("aé中😀жzю")) or "missing")
end }

steps[#steps + 1] = { T.order, function(state)
	session.fact(state, T.order, ("%s; %s"):format(strcmputf8i and order(function(a, b) return strcmputf8i(a, b) < 0 end) or "missing",
		has("CompareStrings") and order(function(a, b) return (C_Intl.CompareStrings(a, b, Enum.CollationStrength.Tertiary) or 0) < 0 end) or "missing"))
end }

steps[#steps + 1] = { T.time, function(state)
	if not debugprofilestop then return session.skip(state, T.time, "no clock") end
	local names, keys = {}, {}
	for i = 1, 1000 do names[i] = "Élodie Brün мир " .. i end
	local from = debugprofilestop()
	for i, name in ipairs(names) do keys[i] = key(name) end
	local made = debugprofilestop()
	local n, wanted = 0, key("BRUN")
	for _, text in ipairs(keys) do if text:find(wanted, 1, true) then n = n + 1 end end
	session.fact(state, T.time, ("%.2f ms, %.2f ms, %d found"):format(made - from, debugprofilestop() - made, n))
end }

steps[#steps + 1] = { T.bit, function(state)
	local list = {}
	for name, fn in pairs(type(bit) == "table" and bit or {}) do if type(fn) == "function" then list[#list + 1] = name end end
	table.sort(list)
	session.fact(state, T.bit, list[1] and table.concat(list, " ") or "missing")
end }

local part = { key = "letters", title = "Letters and languages", titles = titles, help = "of those only the checks of C_Intl: nothing is sent" }

function part.begin(state, done)
	for _, one in ipairs(steps) do session.try(state, one[1], function() one[2](state) end) end
	done()
end

-- All of it is done at the command.
function part.needs() return nil end

session.add(part)
