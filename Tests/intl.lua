-- C_Intl for the mock client: what the pages Letters-And-Accents and Languages use of it, with the names of the documentation of
-- WoW Forever. Capitals, folding and normal forms are those of the Unicode of Python (Tests/run_tests.py); the real client may have
-- another version of Unicode, and what it does was not seen. Turkish and Greek capitals follow the rules of those languages. A text that is not UTF-8 gives nothing, as "may return nothing" allows.
--   strlenutf8 and strcmputf8i, which are not in C_Intl, are put in too: the second one is only near to the order of the client.
--   A locale is written it_IT or it-IT. Another form, itIT too, is not known, and gets the rules of no language.
-- Used by a test as  local Intl = loadIntl([how])   how = { silent = true: every function gives nothing }
local lower, upper, fold, normal = ...

local function slavic(n)
	if n % 1 ~= 0 then return "other" end
	local ten, hundred = n % 10, n % 100
	if ten == 1 and hundred ~= 11 then return "one" end
	return ten >= 2 and ten <= 4 and (hundred < 12 or hundred > 14) and "few" or "many"
end
local function two(n) return n == 1 and "one" or "other" end
local function none() return "other" end
local PLURAL = { en = two, it = two, ru = slavic, ko = none, zh = none }
local SIGNS = { en = { ",", "." }, it = { ".", "," }, ru = { "\194\160", "," }, ko = { ",", "." }, zh = { ",", "." } }

local function number(n, signs)
	local whole, part = ("%.3f"):format(n):match("^(%-?%d+)%.(%d-)0*$")
	whole = whole:reverse():gsub("(%d%d%d)", "%1\0"):reverse():gsub("^(%-?)%z", "%1"):gsub("%z", signs[1])
	return whole .. (part ~= "" and signs[2] .. part or "")
end

return function(E, how)
	how = how or {}
	E.Enum = E.Enum or {}
	E.Enum.NormalizationForm = { Nfc = 0, Nfd = 1, Nfkc = 2, Nfkd = 3 }
	E.Enum.PluralType = { Cardinal = 0, Ordinal = 1 }
	E.Enum.NumberStyle = { Decimal = 0, Integer = 1, Percent = 2, Currency = 3 }
	E.Enum.CollationStrength = { Primary = 0, Secondary = 1, Tertiary = 2, Quaternary = 3, Identical = 4 }
	local FORMS = { [0] = "NFC", "NFD", "NFKC", "NFKD" }
	local function text(value) if type(value) ~= "string" then error("C_Intl: a text is needed", 0) end return value end
	local function plain(value) return (normal(fold(normal(value, "NFKD") or "") or "", "NFKD") or ""):gsub("\204[\128-\191]", ""):gsub("\205[\128-\175]", "") end
	local function context(locale)
		local language = locale:match("^(%l%l)[_-]%u%u$")
		local C = {}
		function C.ToLower(s) return lower(language == "tr" and text(s):gsub("I", "ı"):gsub("İ", "i") or text(s)) end
		function C.ToUpper(s)
			if language == "tr" then return upper((text(s):gsub("i", "İ"))) end
			if language == "el" then return upper(normal((normal(text(s), "NFD") or ""):gsub("\204\129", ""), "NFC") or "") end
			return upper(text(s))
		end
		function C.FoldCase(s) return fold(text(s)) end
		function C.SelectPlural(n) return (PLURAL[language] or none)(n) end
		function C.FormatNumber(n) return number(n, SIGNS[language] or SIGNS.en) end
		function C.CompareStrings(a, b)
			a, b = plain(text(a)), plain(text(b))
			return a < b and -1 or a > b and 1 or 0
		end
		return C
	end
	local Intl = context("en_US")
	function Intl.Normalize(s, form) return normal(text(s), FORMS[form]) end
	function Intl.GetCurrentLocale() return "en_US" end
	function Intl.CreateLocaleContext(locale)
		local made = {}
		for name, fn in pairs(context(text(locale))) do
			made[name] = function(self, ...)
				assert(self == made, "called with a point and not with a colon")
				if not how.silent then return fn(...) end
			end
		end
		return made
	end
	if how.silent then for name in pairs(Intl) do if name ~= "CreateLocaleContext" then Intl[name] = function() end end end end
	E.C_Intl = Intl
	function E.strlenutf8(s) return select(2, text(s):gsub("[^\128-\191]", "")) end
	function E.strcmputf8i(a, b)
		a, b = plain(text(a)), plain(text(b))
		return a < b and -1 or a > b and 1 or 0
	end
	return Intl
end
