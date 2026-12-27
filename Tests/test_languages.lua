-- The code of docs/wiki/Languages.md (docs/adr/0014), as it is written there: the files of an addon loaded in the order of its TOC.
local function blocks()
	local list = {}
	for code in readFile("docs/wiki/Languages.md"):gmatch("```lua\n(.-)```") do list[#list + 1] = code end
	eq(#list, 4)
	return list
end

local ITALIAN = [[local _, ns = ...
ns.Language("itIT", "Italiano", function() made("itIT") return { HELLO = "Ciao!", WOLVES_one = "%s lupo", WOLVES_other = "%s lupi" } end)]]

-- opts: locale = the client's, saved = the choice, intl = false or an option of loadIntl, more = other files, early = code before Main.lua
local function addon(opts)
	opts = opts or {}
	local E = getfenv(LibStub.GetLibrary)
	local A = { ns = {}, printed = {}, made = {} }
	Client.frames = {}          -- an addon of before in this client hears no event any more
	E.C_Intl = nil
	if opts.intl ~= false then loadIntl(opts.intl) end
	E.GetLocale = function() return opts.locale or "enUS" end
	E.made = function(code) A.made[#A.made + 1] = code end
	E.print = function(...) A.printed[#A.printed + 1] = table.concat({ ... }, " ") end
	E.MyAddonDB = opts.saved and { language = opts.saved } or nil
	local list = blocks()
	local files = { list[1], list[2], list[3], ITALIAN }
	for _, code in ipairs(opts.more or {}) do files[#files + 1] = code end
	files[#files + 1] = opts.early
	files[#files + 1] = list[4]
	for i, code in ipairs(files) do setfenv(assert(loadstring(code, "@file" .. i)), E)("MyAddon", A.ns) end
	Client.fire("ADDON_LOADED", "Another")
	eq(#A.printed, 0, "it waits for its own name")
	Client.fire("ADDON_LOADED", "MyAddon")
	A.said, A.saved = A.printed[1], E.MyAddonDB.language
	return A
end

it("the language of the client, the one the player chose, and English when there is none", function()
	eq(addon().said, "My addon Hello! 3 wolves")
	eq(addon({ locale = "ruRU" }).said, "My addon Привет! 3 волка")
	eq(addon({ locale = "ruRU", saved = "itIT" }).said, "My addon Ciao! 3 lupi")
	eq(addon({ locale = "itIT", saved = "enUS" }).said, "My addon Hello! 3 wolves")
	eq(addon({ locale = "koKR" }).said, "My addon Hello! 3 wolves")
	eq(addon({ locale = "enGB" }).said, "My addon Hello! 3 wolves")
end)

it("a client that reads the texts of another", function()
	local spanish = 'local _, ns = ... ns.Language("esES", "Español", function() return { HELLO = "¡Hola!" } end)'
	eq(addon({ locale = "esMX", more = { spanish } }).ns.L.HELLO, "¡Hola!")
end)

it("a language that is not there today takes that of the client, and what is saved stays", function()
	local A = addon({ locale = "itIT", saved = "deDE" })
	eq(A.said, "My addon Ciao! 3 lupi")
	eq(A.saved, "deDE")
	local german = 'local _, ns = ... ns.Language("deDE", "Deutsch", function() return { HELLO = "Hallo!" } end)'
	eq(addon({ locale = "itIT", saved = A.saved, more = { german } }).ns.L.HELLO, "Hallo!")
end)

it("only the language in use is made, and the others are let go", function()
	eq(#addon({ locale = "ruRU" }).made, 0)
	eq(#addon({ locale = "itIT" }).made, 1)
	local kept = setmetatable({}, { __mode = "k" })
	getfenv(LibStub.GetLibrary).keep = function(fn) kept[fn] = true return fn end
	local A = addon({ more = { 'local _, ns = ... local text = "x" ns.Language("frFR", "Français", keep(function() return { HELLO = text } end))' } })
	collectgarbage() collectgarbage()
	eq(next(kept), nil, "nobody holds the function of French any more")
	eq(#A.ns.Languages, 4)
	eq(A.ns.Languages[4].name, "Français")
end)

it("a text that is missing: English, then the key", function()
	local A = addon({ locale = "ruRU" })
	eq(A.ns.L.TITLE, "My addon")
	eq(A.ns.L.NOBODY, "NOBODY")
	eq(A.ns.Count("NOBODY", 2), "NOBODY")
end)

it("asked while the files load it answers in English", function()
	local A = addon({ locale = "itIT", early = "local _, ns = ... ns.early = ns.L.HELLO" })
	eq(A.ns.early, "Hello!")
	eq(addon({ locale = "itIT", early = 'local _, ns = ... ns.early = ns.Count("WOLVES", 2)' }).ns.early, "2 wolves")
	eq(A.ns.L.HELLO, "Ciao!")
end)

it("counts: the rule of the language in use, and English for a count that is not translated", function()
	local A = addon({ locale = "ruRU" })
	for n, text in pairs({ [1] = "1 волк", [2] = "2 волка", [5] = "5 волков", [11] = "11 волков", [21] = "21 волк", [112] = "112 волков", [1.5] = "1,5 волка" }) do
		eq(A.ns.Count("WOLVES", n), text)
	end
	local none = 'local _, ns = ... ns.Language("ukUA", "Українська", function() return { HELLO = "Привіт!" } end)'
	A = addon({ saved = "ukUA", more = { none } })
	eq(A.ns.Count("WOLVES", 1), "1 wolf")
	eq(A.ns.Count("WOLVES", 2), "2 wolves")
	eq(A.ns.Count("WOLVES", 1200), "1200 wolves", "no signs of another language in an English sentence")
	eq(addon().ns.Count("WOLVES", 1200), "1,200 wolves")
end)

it("numbers as the language in use writes them, whatever the client speaks", function()
	eq(addon({ saved = "itIT" }).ns.Number(1234567.5), "1.234.567,5")
	eq(addon({ locale = "itIT", saved = "enUS" }).ns.Number(1234567.5), "1,234,567.5")
	eq(addon({ saved = "itIT" }).ns.Count("WOLVES", 1200), "1.200 lupi")
	eq(addon().ns.Number(-5), "-5")
end)

it("without C_Intl, or with one that gives nothing: 1 and the rest, and plain numbers", function()
	for _, intl in ipairs({ false, { silent = true } }) do
		local A = addon({ saved = "ruRU", intl = intl })
		eq(A.ns.Count("WOLVES", 1), "1 волк")
		eq(A.ns.Count("WOLVES", 5), "5 волка")
		eq(A.ns.Number(1234.5), "1234.5")
	end
end)

it("a broken file of a language: English, and the error is seen", function()
	local broken = 'local _, ns = ... ns.Language("deDE", "Deutsch", function() error("no texts") end)'
	local A = addon({ saved = "deDE", more = { broken } })
	eq(A.said, "My addon Hello! 3 wolves")
	eq(A.saved, "deDE")
	eq(#Client.errors, 1)
	eq(Client.errors[1]:find("no texts", 1, true) ~= nil, true)
	Client.errors = {}
end)

it("a file that returns no texts, and a client that refuses the locale", function()
	local A = addon({ saved = "deDE", more = { 'local _, ns = ... ns.Language("deDE", "Deutsch", function() local texts = {} end)' } })
	eq(A.said, "My addon Hello! 3 wolves")
	eq(#Client.errors, 1)
	eq(Client.errors[1]:find("returns no texts", 1, true) ~= nil, true)
	Client.errors = {}
	A = addon({ saved = "ruRU", early = 'C_Intl.CreateLocaleContext = function() error("no such locale") end' })
	eq(A.said, "My addon Привет! 3 волка")
	eq(#Client.errors, 0)
end)
