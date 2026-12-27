local FILE = "AzerothLib-Report-1.0/AzerothLib-Report-1.0.lua"
local realType = type      -- the file is read before any test: `type` of a client may be a fake one

local function env() return getfenv(LibStub.GetLibrary) end

---------------------------------------------------------------------------------------------------------------------
-- The fake client
---------------------------------------------------------------------------------------------------------------------
local function newReport(opts, name)
	local E = env()
	E.GetBuildInfo = function() return "1.60.1", "70170", "Oct  1 2026", 16001 end
	load(FILE)
	return LibStub("AzerothLib-Report-1.0"):New(name or "MyAddon", opts)
end

-- Secret values, as in test_safe.lua: comparing, joining, indexing, calling and measuring them raise, type() gives the
-- hidden type. Returns a function that makes one.
local function newSecrets()
	local E = env()
	local hidden = setmetatable({}, { __mode = "k" })
	local function refuse() error("attempt to use a secret value", 2) end
	E.type = function(v)
		if hidden[v] then return hidden[v] end
		return realType(v)
	end
	E.issecretvalue = function(v) return hidden[v] ~= nil end
	E.canaccessvalue = function(v) return hidden[v] == nil end
	E.canaccesstable = function(t) return hidden[t] == nil end
	return function(kind)
		local value = newproxy(true)
		for _, name in ipairs({ "__eq", "__lt", "__le", "__concat", "__index", "__newindex", "__call", "__len", "__tostring" }) do
			getmetatable(value)[name] = refuse
		end
		hidden[value] = kind or "string"
		return value
	end
end

local function has(text, needle, note)
	eq(text:find(needle, 1, true) ~= nil, true, (note or "") .. " missing '" .. needle .. "' in: " .. text)
end

local function hasNot(text, needle, note)
	eq(text:lower():find(needle:lower(), 1, true), nil, (note or "") .. " '" .. needle .. "' is in: " .. text)
end

-- The log lines, the errors and the sections of a report, without the header.
local function body(report)
	return (report:Text():gsub("^[^\n]*\n[^\n]*\n", ""))
end

---------------------------------------------------------------------------------------------------------------------
-- 1. Paths: every form, crossed with invented names, and none given to the module
---------------------------------------------------------------------------------------------------------------------
-- In pieces: tools/check_docs.py takes a whole one for a real path.
local USERS, HOME = "Us" .. "ers", "ho" .. "me"
local MESSAGE = "attempt to index a nil value"

-- Folders a person named, with what must not stay of them.
local PEOPLE = {
	{ user = "Jane Quibble", account = "ZORBLAX7", realm = "Stone Hollow", character = "Thornwick",
		never = { "Jane", "Quibble", "ZORBLAX", "Stone Hollow", "Thornwick" } },
	{ user = "O'Wibble", account = "Zorblax Quimby", realm = "Quel'Vash", character = "Éloïse Duskmantle",
		never = { "Wibble", "Zorblax", "Quimby", "Quel", "Vash", "Éloïse", "Duskmantle" } },
	{ user = "Wim de Vries' Games", account = "12345678#1", realm = "Grand Éclat (FR)", character = "Ørsted-Vale",
		never = { "Wim", "Vries", "12345678", "Éclat", "Ørsted", "Vale" } },
	{ user = "a.b+c[d] (100%)", account = "Kimber-Lee Ôzo", realm = "Вельмир", character = "Sólveig",
		never = { "a.b+c", "100%", "Kimber", "Ôzo", "Вельмир", "Sólveig" } },
}

-- "{u}" user of the computer, "{a}" account, "{r}" realm, "{c}" character, "{m}" the message. Each form is also tried
-- with "\" for "/".
local FORMS = {
	"Interface/AddOns/MyAddon/Core.lua:12: {m}",
	"C:/Games/{u}/_forever_/Interface/AddOns/MyAddon/Core.lua:12: {m}",
	"d:/" .. USERS .. "/{u}/World of Warcraft/_forever_/Interface/AddOns/MyAddon/Core.lua:12: {m}",
	"/" .. USERS .. "/{u}/Applications/World of Warcraft/_forever_/Interface/AddOns/MyAddon/Core.lua:12: {m}",
	"/" .. HOME .. "/{u}/.wine/drive_c/Program Files (x86)/Interface/AddOns/MyAddon/Core.lua:12: {m}",
	"C:/" .. USERS .. "/{u}/My Games/notes.lua:7: {m}",
	"C:/" .. USERS .. "/{u}/file.txt {m}",
	"cannot open D:/{u}/My Folder/file.txt {m}",
	"cannot open D:/{u}/file.txt: {m}",
	"cannot open D:/{u}: {m}",
	"/" .. USERS .. "/{u}/Documents/x.lua:3: {m}",
	"/" .. HOME .. "/{u}/x.lua:3: {m}",
	"/Volumes/{u}/x.lua:3: {m}",
	"~/{u}/x.lua:3: {m}",
	"//{u}/share/x.lua:3: {m}",
	"{m} (file:///C:/" .. USERS .. "/{u}/x.lua)",
	"...es/{u}/World of Warcraft/_forever_/Interface/AddOns/MyAddon/Core.lua:12: {m}",
	"...ers/{u}/Desktop/x.lua:3: {m}",
	"... {u}/x.lua:3: {m}",
	"...{u}/Desktop/x.lua:3: {m}",
	"...ace/AddOns/MyAddon/Core.lua:3: {m}",
	"...dOns/MyAddon/Core.lua:3: {m}",
	"C:/" .. USERS .. "/{u}/Ga...es/Interface/AddOns/MyAddon/Core.lua:3: {m}",
	"C:/" .. USERS .. "/{u}/Games/...ibs/x.lua:3: {m}",
	"C:/" .. USERS .. "/{u}/Ga...es/x.lua:3: {m}",
	"cannot read 'C:/" .. USERS .. "/{u}/My Games/x.lua' for reading: {m}",
	"cannot read 'D:/Big Disk/{u}' ({m})",
	"cannot read \"D:/{u}/save\" ({m})",
	"error loading [string \"@C:/{u}/Interface/AddOns/MyAddon/a.lua\"]:5: {m}",
	"[string \"C:/{u}/a.lua\"]:5: {m}",
	"{m}\nin function <C:/{u}/x.lua:12>\n[C]: ?",
	"{m}\n[C:/{u}/x.lua]:12: in function 'Paint'",
	"{m} in \"D:/{u}/a.lua\" and D:/{u}/b.lua:2: done",
	"WTF/Account/{a}/SavedVariables/MyAddon.lua:3: {m}",
	"WTF/Account/{a}/{r}/{c}/SavedVariables/MyAddon.lua:3: {m}",
	"WTF/Account/{a}/{r}/{c}/AddOns.txt: {m}",
	"WTF/Account/{a}/config-cache.wtf: {m}",
	"WTF/Account/{a}: {m}",
	"WTF/Account/{a}/{r}/{c}: {m}",
	"C:/{u}/WoW/WTF/Account/{a}/{r}/{c}/SavedVariables/MyAddon.lua:3: {m}",
	"C:/{u}/WoW/WTF/Account/{a}/SavedVariables/MyAddon.lua:3: {m}",
	"/" .. HOME .. "/{u}/wow/WTF/Account/{a}/{r}/{c}/SavedVariables/MyAddon.lua:3: {m}",
	"...gram Files/WoW/WTF/Account/{a}/SavedVariables/MyAddon.lua:3: {m}",
	"...TF/Account/{a}/{r}/{c}/SavedVariables/MyAddon.lua:3: {m}",
	"...count/{a}/SavedVariables/MyAddon.lua:3: {m}",
	"...{a}/SavedVariables/MyAddon.lua:3: {m}",
	"Account/{a}/SavedVariables/MyAddon.lua:3: {m}",
	"cannot read 'WTF/Account/{a}' ({m})",
	"cannot read \"WTF/Account/{a}\": {m}",
	"{m}: WTF/Account/{a}/{r}/{c}/SavedVariables",
	USERS .. "/{u}/x/y.lua:3: {m}",
}

local function fill(form, person)
	return (form:gsub("{(%a)}", { u = person.user, a = person.account, r = person.realm, c = person.character, m = MESSAGE }))
end

it("paths: every form, with each set of names, leaves no name and keeps the message", function()
	local report = newReport()
	local tried = 0
	for _, person in ipairs(PEOPLE) do
		for _, form in ipairs(FORMS) do
			for _, slashed in ipairs({ form, (form:gsub("/", "\\")) }) do
				local text = fill(slashed, person)
				local out = report:Clean(text)
				for _, name in ipairs(person.never) do hasNot(out, name, "[" .. text .. "]") end
				has(out, MESSAGE, "[" .. text .. "]")
				eq(report:Clean(out), out, "cleaned twice: " .. text)
				tried = tried + 1
			end
		end
	end
	eq(tried, #PEOPLE * #FORMS * 2)
end)

it("paths: what each form becomes", function()
	local report = newReport()
	local cases = {
		{ "Interface\\AddOns\\MyAddon\\Core.lua:12: boom", "Interface\\AddOns\\MyAddon\\Core.lua:12: boom" },
		{ "C:\\Games\\World of Warcraft\\_forever_\\Interface\\AddOns\\MyAddon\\Core\\Init.lua:9: boom",
			"Interface\\AddOns\\MyAddon\\Core\\Init.lua:9: boom" },
		{ "D:/" .. USERS .. "/Jane/Desktop/AddOns/old.lua:1: x", "AddOns/old.lua:1: x" },
		{ "...ace/AddOns/MyAddon/x.lua:1: y", "...ace/AddOns/MyAddon/x.lua:1: y" },
		{ "...ceAddon-3.0/AceAddon-3.0.lua:70: y", ".../AceAddon-3.0.lua:70: y" },
		{ "...Libs\\AceAddon-3.0\\AceAddon-3.0.lua:70: y", "...\\AceAddon-3.0.lua:70: y" },
		{ "see D:\\Data\\file.txt now", "see <path> now" },
		{ "cannot open D:\\Games\\file.lua because it is locked", "cannot open <path> because it is locked" },
		{ "cannot open D:\\Games\\file.lua (error 5)", "cannot open <path> (error 5)" },
		-- a folder with no ':' or quote after it takes the rest of the line with it
		{ "cannot open D:\\Games\\WoW because it is locked\nnext line", "cannot open <path>\nnext line" },
		{ "(see D:/Games/WoW).", "(see <path>)." },
		{ "cannot read 'D:/Big Disk/Jane' for writing", "cannot read '<path>' for writing" },
		{ "cannot read 'D:/Jones' Smith/x.lua' twice", "cannot read '<path>' twice" },
		-- a folder named like a file is a folder
		{ "cannot open D:/tim.log/My Stuff", "cannot open <path>" },
		{ "cannot open D:/old.lua files/Jane Doe", "cannot open <path>" },
		-- a slash after a file name: more of the path, or words that are lost with it
		{ "D:/a.lua used 3/4 of it", "<path>" },
		{ "(see D:/a.lua) 3/4 of it", "(see <path>) 3/4 of it" },
		{ "cannot read 'D:/My Games/WTF/Account/ZORBLAX/x.lua' for read/write",
			"cannot read 'WTF/Account/<account>/x.lua' for read/write" },
		{ "WTF\\Account\\Made Up\\Storm Hill\\Anna Bell\\SavedVariables\\X.lua:7: boom",
			"WTF\\Account\\<account>\\<realm>\\<character>\\SavedVariables\\X.lua:7: boom" },
		{ "C:/Zorblax Quimby/a.lua:3: first\nD:/Wibble/b.lua:4: second", "<path>:3: first\n<path>:4: second" },
		{ "C:/Zorblax/a.txt and C:/Wibble/Interface/AddOns/MyAddon/x.lua:4: second",
			"<path> and Interface/AddOns/MyAddon/x.lua:4: second" },
		{ "Core/Compat.lua:168 in function <Core/Compat.lua:168>", "Core/Compat.lua:168 in function <Core/Compat.lua:168>" },
		-- a line of a stack and the folders of the saved variables, in the forms seen on WoW Forever (docs/adr/0008)
		{ "[Interface/AddOns/MyAddon/Core.lua]:40: in function <Interface/AddOns/MyAddon/Core.lua:38>",
			"[Interface/AddOns/MyAddon/Core.lua]:40: in function <Interface/AddOns/MyAddon/Core.lua:38>" },
		{ "WTF/Account/ZORBLAX/12/Vex-Marsh/SavedVariables/X.lua:7: boom",
			"WTF/Account/<account>/<realm>/<character>/SavedVariables/X.lua:7: boom" },
		{ "Blizzard_SharedXML/Shared/Scroll/ScrollBar.lua:178: x", "Blizzard_SharedXML/Shared/Scroll/ScrollBar.lua:178: x" },
		{ "Interface/AddOns/MyAddon/Account/Core.lua:1: x", "Interface/AddOns/MyAddon/Account/Core.lua:1: x" },
		{ "Interface/AddOns/MyAddon/Li...ry/Core.lua:1: x", "Interface/AddOns/MyAddon/Li...ry/Core.lua:1: x" },
		{ "use /reload, or /atw debug and/or wait... then 4/5 of it", "use /reload, or /atw debug and/or wait... then 4/5 of it" },
		{ "see https://example.com/issues/1 now", "see https://example.com/issues/1 now" },
		{ "attempt to index field 'x' (a nil value)", "attempt to index field 'x' (a nil value)" },
		{ "Interface/AddOns/MyAddon/Core.lua:12: while execution tainted by 'MyAddon'",
			"Interface/AddOns/MyAddon/Core.lua:12: while execution tainted by 'MyAddon'" },
	}
	for _, case in ipairs(cases) do
		eq(report:Clean(case[1]), case[2], case[1])
		eq(report:Clean(case[2]), case[2], "twice: " .. case[1])
	end
end)

-- The cases the addons test today, with invented names.
it("paths: the cases of the addons' own tests", function()
	local report = newReport()
	local never = { "Zorblax", "Quimby", "12345678", "Wibble", "Neil", "SomeOne", "Jane", "Invented", "Made Up" }
	local function check(text, expected)
		local out = report:Clean(text)
		for _, name in ipairs(never) do hasNot(out, name, "[" .. text .. "]") end
		eq(out, expected, text)
		eq(report:Clean(out), out, "twice: " .. text)
	end
	check("see D:\\Data\\file.txt now", "see <path> now")
	check("cannot open D:\\My Folder\\Jane Doe\\file.txt: denied", "cannot open <path>: denied")
	check("D:\\" .. USERS .. "\\SomeOne\\Documents\\x.lua:3: bad", "<path>:3: bad")
	check("/" .. HOME .. "/someone/wow/Interface/AddOns/MyAddon/UI/Main.lua:9: bad", "Interface/AddOns/MyAddon/UI/Main.lua:9: bad")
	check("C:\\" .. USERS .. "\\Jane\\WoW\\file.lua:1: boom", "<path>:1: boom")
	check("WTF\\Account\\12345#1\\SavedVariables\\X.lua:3: y", "WTF\\Account\\<account>\\SavedVariables\\X.lua:3: y")
	check("D:\\My Games\\Old Stuff\\x.lua:3: bad thing", "<path>:3: bad thing")
	check("/" .. USERS .. "/Zorblax Quimby: denied", "<path>: denied")
	check("/" .. HOME .. "/Wibble O'Neil/World of Warcraft/Interface/AddOns/MyAddon/Core/Bus.lua:7: boom",
		"Interface/AddOns/MyAddon/Core/Bus.lua:7: boom")
	check("see C:/" .. USERS .. "/O'Neil/file.txt now", "see <path> now")
	check("...gram Files/WoW/WTF/Account/Zorblax Quimby/SavedVariables/X.lua:3: bad thing",
		"WTF/Account/<account>/SavedVariables/X.lua:3: bad thing")
	check("C:/" .. "Program Files (x86)/World of Warcraft/_forever_/WTF/Account/12345678#1/SavedVariables/X.lua:3: bad thing",
		"WTF/Account/<account>/SavedVariables/X.lua:3: bad thing")
	check("cannot read \"WTF/Account/Made Up Name\": denied", "cannot read \"WTF/Account/<account>\": denied")
	check("cannot read 'WTF/Account/INVENTED' (denied)", "cannot read 'WTF/Account/<account>' (denied)")
	for _, root in ipairs({ "D:\\Games\\WoW\\", "D:\\My Games\\Some Folder\\", "/" .. USERS .. "/someone/My Games/",
		"/" .. HOME .. "/someone else/my games/" }) do
		for _, account in ipairs({ "INVENTED", "Made Up Name" }) do
			local slash = root:find("/", 1, true) and "/" or "\\"
			check("cannot read " .. root .. table.concat({ "WTF", "Account", account, "SavedVariables", "x.lua:7: boom" }, slash),
				"cannot read " .. table.concat({ "WTF", "Account", "<account>", "SavedVariables", "x.lua:7: boom" }, slash))
		end
	end
end)

---------------------------------------------------------------------------------------------------------------------
-- 2. Names
---------------------------------------------------------------------------------------------------------------------
local function cleaner(names)
	local report = newReport({ names = names })
	return function(text) return report:Clean(text) end, report
end

it("names: with and without realm and surname, in any capitals, with and without spaces", function()
	local clean = cleaner({ "Thornwick", "Stone Hollow", "Duskmantle", "The Brass Lanterns" })
	eq(clean("Thornwick-StoneHollow did it"), "<name 1>-<name 2> did it")
	eq(clean("Thornwick Duskmantle and THORNWICK and thornwick"), "<name 1> <name 2> and <name 1> and <name 1>")
	eq(clean("Thornwick-Duskmantle-Forever"), "<name 1>-<name 2>-<name 3>")
	eq(clean("on Stone Hollow, StoneHollow, stonehollow, Stone-Hollow."), "on <name 1>, <name 1>, <name 1>, <name 1>.")
	eq(clean("guild The Brass Lanterns"), "guild <name 1>")
	eq(clean("guild TheBrassLanterns"), "guild <name 1>")
	eq(clean("the lanterns of Brass"), "the lanterns of <name 1>", "a word of a name with spaces, as written")
end)

it("names: keys as Client writes them", function()
	local clean = cleaner({ "Anna-StormHill", "Stina Bell-", "Ashen/The Lamps", "/Night Owls" })
	eq(clean("Anna, StormHill, Anna-StormHill and AnnaStormHill"), "<name 1>, <name 2>, <name 1>-<name 2> and <name 3>")
	eq(clean("Stina Bell, Stina-Bell, StinaBell, Stina and Bell"), "<name 1>, <name 1>, <name 1>, <name 1> and <name 1>")
	eq(clean("Ashen/The Lamps; /Night Owls"), "<name 1>/<name 2>; /<name 3>")
end)

it("names: letters outside ASCII, next to any punctuation", function()
	local clean = cleaner({ "Éloïse", "Ørsted", "Вельмир", "Zoë", "Quel'Vash" })
	eq(clean("«Éloïse» on Ørsted… and Éloïse’s pet"), "«<name 1>» on <name 2>… and <name 1>’s pet")
	eq(clean("Вельмир и Zoë"), "<name 1> и <name 2>")
	eq(clean("field 'Zoë' (a nil value)"), "field '<name 1>' (a nil value)")
	eq(clean("QuelVash and Quel'Vash"), "<name 1> and <name 1>")
	eq(clean("Éloïse\194\160Quel'Vash"), "<name 1> <name 2>", "a no-break space")
end)

it("names: magic characters of Lua patterns are only characters", function()
	local clean = cleaner({ "a.b+c[d]%e^f$g?(h)*", "%a+", "(x)", ".*" })
	eq(clean("see a.b+c[d]%e^f$g?(h)* here"), "see <name 1> here")
	eq(clean("axb+c and %a+ and (x) and .* stay apart"), "axb+c and <name 1> and <name 2> and <name 3> stay apart")
end)

it("names: part of a longer word, a common word, very short ones", function()
	local clean = cleaner({ "Anna", "Zoë", "Value", "Bo", "B" })
	eq(clean("Annalisa and bananna and Boat, aboard"), "Annalisa and bananna and Boat, aboard")
	eq(clean("Zoëtrope spins"), "Zoëtrope spins")
	eq(clean("Anna_data, Anna2, x.Anna"), "<name 1>_data, <name 1>2, x.<name 1>")
	eq(clean("attempt to index field 'value'"), "attempt to index field '<name 1>'", "the word is lost, not the name shown")
	eq(clean("Bo is here, B too"), "<name 1> is here, B too", "one byte is no name")
end)

it("names: a word written next to a name is taken as a name too", function()
	local clean = cleaner({ "Thornwick" })
	eq(clean("Thornwick-Farshore: not found"), "<name 1>-<name 2>: not found")
	eq(clean("Thornwick-farshore not found"), "<name 1>-<name 2> not found")
	eq(clean("Thornwick Farshore said no"), "<name 1> <name 2> said no")
	eq(clean("Thornwick Farshore-Gull's Rest"), "<name 1> <name 2>-<name 3>'s Rest")
	eq(clean("Thornwick said no"), "<name 1> said no", "a lowercase word is left")
	eq(clean("Thornwick Frame.lua failed"), "<name 1> Frame.lua failed")
	eq(clean("Thornwick Frame:Show()"), "<name 1> <name 2>:Show()")
	eq(clean("Thornwick Interface/AddOns/x.lua"), "<name 1> Interface/AddOns/x.lua")
	eq(clean("Thornwick <path>"), "<name 1> <path>")
end)

it("names: two names are told apart, the same name keeps its number, in any order of the list", function()
	local lists = { { "Anna", "Bruna", "Carla" }, { "Carla", "Anna", "Bruna" }, { "Bruna", "Carla", "Anna", "Anna" } }
	for _, list in ipairs(lists) do
		local clean = cleaner(list)
		eq(clean("Carla told anna; Bruna told CARLA"), "<name 1> told <name 2>; <name 3> told <name 1>")
	end
end)

it("names: a list, a set and a function, asked when the text is read, with holes and secrets", function()
	local secret = newSecrets()
	local list = { nil, "Anna", nil, nil, "Bruna" }
	local asked = 0
	local clean, report = cleaner(function() asked = asked + 1 return list end)
	report:Error("boom Anna Bruna Carla")
	eq(asked, 0, "nothing is asked when an error comes")
	eq(clean("Anna Bruna"), "<name 1> <name 2>")
	list[#list + 1] = "Carla"
	has(report:Text(), "boom <name 1> <name 2> <name 3>", "a name learned after the error")
	list = { Anna = true, Bruna = true, Gone = false }
	eq(clean("Anna Bruna"), "<name 1> <name 2>")
	list = { secret(), "Anna", secret("table"), 5, true, {} }
	eq(clean("Anna 5"), "<name 1> 5")
	list = {}
	eq(clean("Anna"), "Anna")
end)

it("names: when the list cannot be had, nothing of the addon is shown", function()
	local secret = newSecrets()
	for _, names in ipairs({ function() error("Anna broke it") end, function() return nil end,
		function() return "Anna" end, function() return secret("table") end, "Anna", 5, secret("table") }) do
		local clean, report = cleaner(names)
		report:Error("boom Anna")
		report:Log("Anna logged in")
		report:Add("Section Anna", function() return { "Anna" } end)
		eq(clean("Anna"), "<withheld>")
		local text = report:Text()
		hasNot(text, "Anna")
		hasNot(text, "boom")
		has(text, "<withheld>")
		has(text, "client 1.60.1, build 70170, interface 16001")
	end
end)

it("names: when the list cannot be had, the report says why, and nothing of what went wrong", function()
	local secret = newSecrets()
	for _, case in ipairs({
		{ function() error("Anna broke it") end, "the function raised an error" },
		{ function() return nil end, "the function gave no list" },
		{ function() return "Anna", "Zoe" end, "the function gave no list" },
		{ function() return secret("table") end, "the list cannot be read" },
		{ function() return secret() end, "the list cannot be read" },
		{ "Anna", "it is no list and no function" },
		{ 5, "it is no list and no function" },
		{ secret("table"), "the list cannot be read" },
	}) do
		local clean, report = cleaner(case[1])
		report:Error("boom Anna")
		local text = report:Text()
		has(text, "<withheld>: `names`: " .. case[2] .. ", so no error, section or log is shown")
		hasNot(text, "Anna")
		hasNot(text, "Zoe")
		hasNot(text, "boom")
		eq(clean("Anna"), "<withheld>")
	end
end)

it("keep: the word of the addon for no realm stays, where a key has its realm", function()
	local names = { "Anna Bell-Forever", "Zoe-forever", "Forever/The Lamps" }
	local report = newReport({ names = names, keep = { "Forever" } })
	eq(report:Clean("WoW Forever: Anna Bell-Forever, Zoe, The Lamps"), "WoW Forever: <name 1>-<name 2>, <name 3>, <name 4>",
		"what is glued to a name goes with it all the same")
	eq(newReport({ names = names }):Clean("WoW Forever"), "WoW <name 1>", "without it, as before")
	eq(newReport({ names = names, keep = { Forever = true } }):Clean("WoW Forever"), "WoW Forever", "a set")
	eq(newReport({ names = names, keep = "Forever" }):Clean("WoW Forever"), "WoW Forever", "one word")
end)

it("keep: never lets a name through that has the same word", function()
	local function clean(names, text) return newReport({ names = names, keep = { "Forever" } }):Clean(text) end
	for _, names in ipairs({
		{ "Forever" },                                -- a character, a guild or a realm of its own
		{ "Anna-Forever", "Forever" },
		{ "Forever-Forever" },                        -- a character called so
		{ "Forever-StormHill" },
		{ "Forever/Forever" },                        -- a guild called so
		{ "StormHill/Forever" },
		{ "/Forever" }, { "Forever-" }, { "Forever Bell-Forever" },
	}) do
		hasNot(clean(names, "seen: Forever."), "Forever", table.concat(names, ", "))
	end
	hasNot(clean({ "Anna-Forever", "Forevers-Forever" }, "seen: Forevers."), "Forevers")
	hasNot(clean({ "Anna Forever-Forever" }, "seen: Anna."), "Anna")
end)

it("keep: another player's name before the kept word goes, the word stays", function()
	local clean = newReport({ names = { "Anna-Forever", "Forever/The Lamps" }, keep = { "Forever" } })
	eq(clean:Clean("sync from Carl-Forever refused, Anna-Forever"), "sync from <name 1>-Forever refused, <name 2>-<name 3>")
	eq(clean:Clean("Carl-Stone-forever, Élodie Stone-Forever"), "<name 1>-<name 2>-forever, <name 3> <name 2>-Forever")
	eq(clean:Clean("from Carl-Forever, Carl-Forever"), "from <name 1>-Forever, <name 1>-Forever")
	eq(clean:Clean("Forever/x, 5-Forever, - Forever, WoW Forever, Forever-young"),
		"Forever/x, 5-Forever, - Forever, WoW Forever, Forever-young")
	eq(newReport({ keep = "Forever" }):Clean("Carl-Forever"), "<name 1>-Forever", "also with no name given")
	hasNot(newReport({ names = { "Forever Bell" }, keep = "Forever" }):Clean("Carl-Forever"), "Carl")
end)

it("keep: what is no word keeps nothing, and raises nothing", function()
	local secret = newSecrets()
	local angry = setmetatable({}, { __index = function() error("no") end })
	for _, keep in ipairs({ 5, true, {}, { 5, true, {}, "" }, angry, secret("table"), secret(), { secret() }, print }) do
		local report = newReport({ names = { "Anna-Forever" }, keep = keep })
		eq(report:Clean("Forever"), "<name 1>")
		has(report:Text(), "== Errors: none ==")
	end
end)

it("names: a word glued before a name with a hyphen, as the name of another player before a realm, goes with it", function()
	local clean = cleaner({ "Thornwick", "Stone Hollow", "Kar'Tol Peak", "Duskmantle" })
	eq(clean("asked Bruna-StoneHollow twice"), "asked <name 1>-<name 2> twice")
	eq(clean("asked Éloïse-stonehollow, O'Vex-KarTolPeak"), "asked <name 1>-<name 2>, <name 3>-<name 4>")
	eq(clean("Bruna-StoneHollow and Bruna-Stone Hollow"), "<name 1>-<name 2> and <name 1>-<name 2>")
	eq(clean("Thornwick-StoneHollow"), "<name 1>-<name 2>", "a name that was given is found as itself")
	eq(clean("at 12-StoneHollow, - StoneHollow"), "at 12-<name 1>, - <name 1>", "no word, nothing to take")
	eq(clean("(Bruna-StoneHollow)"), "(<name 1>-<name 2>)")
	eq(clean("no field 'Bruna-StoneHollow', «Bruna-StoneHollow», x…Bruna-StoneHollow, Bruna-StoneHollow"),
		"no field '<name 1>-<name 2>', «<name 1>-<name 2>», x…<name 1>-<name 2>, <name 1>-<name 2>", "without what stands before it")
	eq(clean("«-StoneHollow"), "«-<name 1>")
	-- the single words of a name are common ones: they take nothing with them
	eq(clean("a long-Hollow sound"), "a long-<name 1> sound")
end)

it("BattleTags: nothing that looks like one is let through as an id", function()
	local clean = newReport()
	for _, text in ipairs({ "quest#55012", "Zoë#1234", "Вельмир#21234", "玩家#51234", "Hero12#12345", "12345#6789" }) do
		eq(clean:Clean("seen " .. text .. " now"), "seen <battletag> now", text)
	end
	eq(clean:Clean("quest 55012, quest:55012, quest #55012"), "quest 55012, quest:55012, quest #55012", "how to write an id")
end)

it("names: BattleTags, player GUIDs, links to players and what the game draws as a name", function()
	local clean = cleaner({ "Thornwick" })
	eq(clean("Hero#1234 and Éloïse#21234 invited"), "<battletag> and <battletag> invited")
	eq(clean("item #1234 of 5"), "item #1234 of 5")
	eq(clean("guid Player-1-0000A001 seen"), "guid <guid> seen")
	eq(clean("|cffffffff|Hplayer:Anna-Farshore:12:WHISPER|h[Anna]|h|r whispers"), "<name> whispers")
	eq(clean("|HBNplayer:|Kq7|k:12|h[|Kq7|k]|h: hi"), "<name>: hi")
	eq(clean("friend |Kp12|k is on"), "friend <name> is on")
	eq(clean("|cnGREEN:Thorn|rwick joined |cff00ff00Thorn|rwick"), "<name 1> joined <name 1>")
	eq(clean("got |Hitem:19019|h[Thunder]|h|r"), "got [Thunder]")
	-- the combat log links a unit; a chat addon may draw an icon inside a link
	eq(clean("|Hunit:Player-1096-06DF65C1:Anna|hAnna|h fell"), "<name> fell")
	eq(clean("|Hunit:Creature-0-2083-0-7-299-00005A0F91:Young Wolf|hYoung Wolf|h fell"), "Young Wolf fell")
	eq(clean("|Hplayer:Anna-Farshore|h[|TInterface\\Icons\\x:0|t Anna]|h: hi"), "<name>: hi")
	eq(clean("a\1annabell\2b\r\n\tc"), "aannabellb\n\tc", "control characters go")
end)

---------------------------------------------------------------------------------------------------------------------
-- 3. Errors
---------------------------------------------------------------------------------------------------------------------
it("errors: the same text counts once, with the first and the last time, the latest first", function()
	local report = newReport()
	eq(report:Error("a.lua:1: first", "a.lua:1: in function 'x'\n[C]: ?\n"), 1)
	Client.advance(10)
	eq(report:Error("b.lua:2: second"), 1)
	Client.advance(30)
	eq(report:Error("a.lua:1: first", "another stack is not kept"), 2)
	local text = body(report)
	has(text, "== Errors: 2 different, 3 in all ==\nx2 from 0 s to 40 s: a.lua:1: first\n    a.lua:1: in function 'x'\n    [C]: ?\nx1 at 10 s: b.lua:2: second")
	hasNot(text, "another stack")
	local different, total = report:Count()
	eq(different, 2)
	eq(total, 3)
end)

it("errors: none, and without a clock", function()
	local report = newReport()
	has(report:Text(), "== Errors: none ==")
	env().GetTime = nil
	local timeless = newReport()
	timeless:Error("boom")
	timeless:Log("line")
	has(timeless:Text(), "x1: boom")
	has(timeless:Text(), "== Log ==\nline")
	env().GetTime = function() error("no") end
	eq(newReport():Error("boom"), 1)
end)

it("errors: as many as asked are kept, the one seen longest ago goes", function()
	local report = newReport({ maxErrors = 3 })
	for _, message in ipairs({ "one", "two", "three", "one", "four" }) do report:Error("error " .. message) end
	local text = body(report)
	has(text, "3 different, 5 in all")
	hasNot(text, "error two")
	for _, message in ipairs({ "one", "three", "four" }) do has(text, "error " .. message) end
	eq(report:Error("error two"), 1, "it counts again from one")
	for given, kept in pairs({ [0] = 1, [-5] = 1, [1000] = 100 }) do
		local other = newReport({ maxErrors = given })
		for i = 1, 120 do other:Error("e" .. i) end
		eq((other:Count()), kept, given)
	end
	eq((newReport():Count()), 0)
end)

it("errors: a secret text is counted, and neither read nor kept", function()
	local secret = newSecrets()
	local report = newReport()
	eq(report:Error(secret(), "Interface/AddOns/MyAddon/x.lua:1: in function 'y'"), 1)
	eq(report:Error(secret()), 2)
	eq(report:Error("readable", secret()), 1)
	for _, entry in ipairs(report.list) do
		eq(realType(entry.text), "string")
		eq(realType(entry.stack), "string")
	end
	local text = report:Text()
	has(text, "x2 from 0 s to 0 s: <secret>")
	has(text, "Interface/AddOns/MyAddon/x.lua:1: in function 'y'")
	has(text, "readable\n    <secret>")
end)

it("errors: what is not a text", function()
	local report = newReport()
	local angry = setmetatable({}, { __tostring = function() error("no") end })
	for _, value in ipairs({ 5, true, false, angry, {}, function() end, newproxy(true), coroutine.create(function() end) }) do
		report:Error(value, value)
	end
	report:Error(nil)
	report:Error()
	local text = report:Text()
	for _, shown in ipairs({ ": 5", ": true", ": false", ": <table>", ": <function>", ": <userdata>", ": <thread>", ": <nil>" }) do
		has(text, shown)
	end
end)

it("errors: a huge text is cut, and a name is not shown by half", function()
	local report = newReport({ names = { "Thornwick Duskmantle" } })
	report:Error("start " .. ("x"):rep(100000), ("y"):rep(100000))
	local text = report:Text()
	has(text, "start xxx")
	eq(#text < 3000, true, "shown: " .. #text)
	eq(#report.list[1].text <= 4000, true)
	eq(#report.list[1].stack <= 4000, true)
	-- paths that shrink bring the end of what was kept into what is shown
	local path = "C:/" .. ("a"):rep(300) .. "/b.lua "
	local filler = path:rep(12)
	for gap = 0, 20 do
		local cut = newReport({ names = { "Thornwick Duskmantle" } })
		cut:Error(filler .. ("z"):rep(4000 - #filler - gap) .. " Thornwick Duskmantle")
		cut:Log(path:rep(3) .. ("z"):rep(1000 - 3 * #path - gap) .. " Thornwick Duskmantle")
		hasNot(cut:Text(), "Thorn", "gap " .. gap)
		hasNot(cut:Text(), "Dusk", "gap " .. gap)
	end
end)

it("Errors: the errors kept, the latest first, cleaned, with their count, times and stack", function()
	local names = {}
	local report = newReport({ names = function() return names end })
	local began = Client.time
	eq(#report:Errors(), 0)
	report:Error("first of Anna", "[Interface/AddOns/MyAddon/Core.lua]:4: in function of Anna")
	Client.advance(10)
	report:Error("second of Bruna and Anna")
	Client.advance(5)
	report:Error("first of Anna")
	names = { "Anna", "Bruna" }                -- learned later
	local list = report:Errors()
	eq(#list, 2)
	eq(list[1].message, "first of <name 1>")
	eq(list[1].stack, "[Interface/AddOns/MyAddon/Core.lua]:4: in function of <name 1>")
	eq(list[1].count, 2)
	eq(list[1].first, began, "the client's clock, as GetTime gives it")
	eq(math.floor(list[1].last - began + 0.5), 15)
	eq(list[2].message, "second of <name 2> and <name 1>", "one number for each name in the whole list")
	eq(list[2].stack, nil)
	eq(list[2].count, 1)
	-- a list of the addon's own: changing it changes nothing here
	list[1].message, list[1].count, list[2] = "x", 99, nil
	eq(report:Errors()[1].message, "first of <name 1>")
	eq(report:Errors()[1].count, 2)
	eq((report:Count()), 2)
end)

it("names: more than the module looks for withhold the report and say so, instead of showing the others", function()
	local names = {}
	for i = 1, 20000 do names[i] = "Zorvah" .. ("x"):rep(i % 7) .. string.char(97 + i % 26, 97 + math.floor(i / 26) % 26, 97 + math.floor(i / 676) % 26) end
	names[20000] = "Quillmane"
	local report = newReport({ names = function() return names end })
	report:Error("Quillmane is not there")
	eq(report:Clean("Quillmane is not there"), "<name 1> is not there")
	names[20001] = "Thornwick"
	eq(report:Clean("Thornwick is not there"), "<withheld>")
	local text = report:Text()
	has(text, "it has more than 20000 names")
	hasNot(text, "Quillmane")
end)

it("Errors: a name is not given out when the names cannot be had, a secret is told, a long text is cut", function()
	local secret = newSecrets()
	local report = newReport({ names = function() error("Anna") end })
	report:Error("boom Anna", "stack of Anna")
	local list = report:Errors()
	eq(#list, 1)
	eq(list[1].message, "<withheld>")
	eq(list[1].stack, "<withheld>")
	eq(list[1].count, 1)
	report = newReport({ names = { "Thornwick" } })
	report:Error(secret(), secret())
	report:Error(("x"):rep(5000) .. " Thornwick")
	list = report:Errors()
	eq(list[2].message, "<secret>")
	eq(#list[1].message <= 1003, true, #list[1].message)
	eq(realType(newReport().Errors()), "table", "called with a dot")
end)

it("Errors: without a clock there are no times", function()
	local E = env()
	E.GetTime = nil
	local report = newReport()
	report:Error("boom")
	eq(report:Errors()[1].first, nil)
	eq(report:Errors()[1].last, nil)
end)

it("errors: from Bus, from Timers and from an xpcall of the addon; the game's handler stays", function()
	local report = newReport()
	local E = env()
	local handler = E.geterrorhandler
	load("AzerothLib-Bus-1.0/AzerothLib-Bus-1.0.lua")
	load("AzerothLib-Timers-1.0/AzerothLib-Timers-1.0.lua")
	local function pass(err) report:Error(err, debug.traceback()) end
	local bus = LibStub("AzerothLib-Bus-1.0"):New("MyAddon", { onError = pass, quietErrors = true })
	local timers = LibStub("AzerothLib-Timers-1.0"):New("MyAddon", { onError = pass, quietErrors = true })
	bus:On("X", function() error("from the bus") end)
	bus:Emit("X")
	timers:After(1, function() error("from a timer") end)
	Client.advance(2)
	xpcall(function() error("from xpcall") end, pass)
	for _, message in ipairs({ "from the bus", "from a timer", "from xpcall" }) do has(report:Text(), message) end
	eq((report:Count()), 3)
	eq(E.geterrorhandler, handler)
	eq(E.seterrorhandler, nil)
	for _, frame in ipairs(Client.frames) do
		eq(frame.events.ADDON_ACTION_BLOCKED, nil)
		eq(frame.events.LUA_WARNING, nil)
	end
end)

it("loads without any function of the client, and makes no frame", function()
	local E = env()
	local frames = #Client.frames      -- ChatThrottleLib has its own
	E.GetTime, E.GetBuildInfo, E.CreateFrame, E.geterrorhandler = nil, nil, nil, nil
	load(FILE)
	local report = LibStub("AzerothLib-Report-1.0"):New("MyAddon", { version = "1.2.3" })
	report:Error("boom")
	has(report:Text(), "MyAddon 1.2.3\nclient ?, build ?, interface ?\n\n== Errors: 1 different, 1 in all ==\nx1: boom")
	eq(#Client.frames, frames)
end)

---------------------------------------------------------------------------------------------------------------------
-- 4. Log
---------------------------------------------------------------------------------------------------------------------
it("log: a ring of the newest lines, the oldest first", function()
	local report = newReport({ maxLines = 3 })
	for i = 1, 5 do
		report:Log("line " .. i)
		Client.advance(1)
	end
	has(body(report), "== Log ==\n(2 older lines are not here)\n[2 s] line 3\n[3 s] line 4\n[4 s] line 5")
end)

it("log: none kept when asked, and no section without lines", function()
	local report = newReport({ maxLines = 0 })
	report:Log("line")
	hasNot(report:Text(), "== Log ==")
	hasNot(newReport():Text(), "== Log ==")
end)

it("log: any value, several lines, secrets", function()
	local secret = newSecrets()
	local report = newReport()
	report:Log(secret())
	report:Log(5)
	report:Log({})
	report:Log()
	report:Log("two\nlines\n")
	report:Log(("x"):rep(5000))
	local text = report:Text()
	for _, shown in ipairs({ "] <secret>", "] 5\n", "] <table>", "] <nil>", "] two\n    lines\n", "xxx..." }) do has(text, shown) end
end)

it("log: a full ring makes no table", function()
	local report = newReport({ maxLines = 50 })
	for _ = 1, 100 do report:Log("warm") end
	local before   -- declared before the warm-up: one more local would run Log one slot higher, and Lua's stack may grow for it
	collectgarbage("collect")
	collectgarbage("stop")
	for _ = 1, 100 do report:Log("the same line") end      -- the collection may have made the stack of Lua smaller
	before = collectgarbage("count")
	for _ = 1, 2000 do report:Log("the same line") end
	local grown = collectgarbage("count") - before
	collectgarbage("restart")
	eq(grown < 1, true, ("%.1f KB for 2000 lines"):format(grown))
end)

---------------------------------------------------------------------------------------------------------------------
-- 5. Sections and the report
---------------------------------------------------------------------------------------------------------------------
it("sections: in the order they were added, the same title replaced in its place", function()
	local report = newReport({ version = "1.2.3", names = { "Anna" } })
	eq(report:Add("Client", function() return { "one" } end), true)
	eq(report:Add("Anna's things", function() return "for Anna\nand more" end), true)
	eq(report:Add("Client", function() return { "two", "three" } end), true)
	eq(report:Text(), "MyAddon 1.2.3\nclient 1.60.1, build 70170, interface 16001\n\n== Errors: none ==\n\n== Client ==\ntwo\nthree\n\n== <name 1>'s things ==\nfor <name 1>\nand more")
end)

it("sections: raising, secret, empty, silent and of odd types", function()
	local secret = newSecrets()
	local report = newReport({ names = { "Anna" } })
	report:Add("Raises", function() error("no Anna here") end)
	report:Add("Raises secret", function() error(secret()) end)
	report:Add("Secret", function() return secret("table") end)
	report:Add("Secret line", function() return { "a", secret(), "b" } end)
	report:Add("Empty", function() return {} end)
	report:Add("Silent", function() return nil end)
	report:Add("Also silent", function() return false end)
	report:Add("Holes", function() return { [5] = "five", [2] = "two", [1e9] = "far", x = "not a line" } end)
	report:Add("Number", function() return 7 end)
	report:Add("Odd lines", function() return { {}, true, print } end)
	local text = report:Text()
	has(text, "== Raises ==\nerror: ")
	has(text, "no <name 1> here")
	has(text, "== Raises secret ==\nerror: <secret>")
	has(text, "== Secret ==\n<secret>")
	has(text, "== Secret line ==\na\n<secret>\nb")
	has(text, "== Empty ==\n(nothing)")
	hasNot(text, "Silent")
	hasNot(text, "silent")
	has(text, "== Holes ==\ntwo\nfive\nfar")
	has(text, "== Number ==\n7")
	has(text, "== Odd lines ==\n<table>\ntrue\n<function>")
end)

it("sections: a section that asks for the report does not go round", function()
	local report = newReport()
	report:Add("Again", function() return report:Text() end)
	has(report:Text(), "== Again ==\n<withheld>: the report is being made")
	has(report:Text(), "== Again ==", "and the next report is whole")
end)

it("report: nothing about the player goes in by itself", function()
	local E = env()
	for _, name in ipairs({ "UnitName", "UnitFullName", "GetRealmName", "GetNormalizedRealmName", "GetGuildInfo",
		"UnitGUID", "BNGetInfo", "GetLocale", "date" }) do
		E[name] = function() error("asked for " .. name) end
	end
	local report = newReport()
	report:Error("boom")
	eq((report:Text():gsub("at %d+ s", "at 0 s")), "MyAddon\nclient 1.60.1, build 70170, interface 16001\n\n== Errors: 1 different, 1 in all ==\nx1 at 0 s: boom")
end)

it("report: the same input gives the same text", function()
	local function make(order)
		local report = newReport({ names = order, version = "1" })
		for i = 1, 8 do report:Error("error " .. i .. " of Anna and Bruna") report:Log("log " .. i .. " Bruna") end
		report:Add("S", function() return { "Carla, Anna, Bruna" } end)
		return report:Text()
	end
	eq(make({ "Anna", "Bruna", "Carla" }), make({ "Carla", "Bruna", "Anna" }))
end)

it("report: the limit cuts at a line, and the newest lines of the log stay", function()
	local report = newReport({ maxBytes = 1000 })
	report:Error("boom")
	for i = 1, 100 do report:Log("line " .. i .. " " .. ("x"):rep(50)) end
	local text = report:Text()
	eq(#text <= 1000, true, #text)
	has(text, "line 100 ")
	hasNot(text, "line 1 x")
	has(text, "older lines are not here")

	report:Add("Big", function() local t = {} for i = 1, 1000 do t[i] = "row " .. i end return t end)
	text = report:Text()
	eq(#text <= 1000, true, #text)
	has(text, "... report cut at 1000 bytes")
	has(text, "x1 at 0 s: boom")
	eq(text:match("\n(row %d+)\n%.%.%. report cut") ~= nil, true, "cut at the end of a line")
	for _, limit in ipairs({ 0, -1, 1e9 }) do newReport({ maxBytes = limit }):Text() end
end)

---------------------------------------------------------------------------------------------------------------------
-- 6. Nothing raises
---------------------------------------------------------------------------------------------------------------------
it("no function raises, whatever it is given", function()
	local secret = newSecrets()
	load(FILE)
	local Report = LibStub("AzerothLib-Report-1.0")
	local angry = setmetatable({}, { __index = function() error("no") end, __tostring = function() error("no") end })
	local values = { 0, -1, 0 / 0, 1 / 0, "", "x", "/", "\\", "...", "C:", "C:/", "WTF/Account/", "|", "|H", true, false,
		{}, angry, print, newproxy(true), coroutine.create(function() end), secret(), secret("table"), secret("number"),
		secret("function") }
	local n = #values
	for i = 0, n do
		local value = values[i]      -- values[0] is nil
		local report = Report:New(value, value)
		Report:New("a", { version = value, names = value, maxErrors = value, maxLines = value, maxBytes = value })
		local other = Report:New(value, { version = value, names = function() return { value } end, maxErrors = value,
			maxLines = value, maxBytes = value })
		for _, object in ipairs({ report, other }) do
			object:Error(value, value)
			object:Log(value)
			object:Add(value, value)
			object:Add("t", function() return value end)
			object:Add("u", function() return { value } end)
			eq(realType(object:Clean(value)), "string")
			eq(realType(object:Text()), "string")
			object:Count()
		end
		-- called with a dot, on the value
		report.Error(value, value)
		report.Log(value, value)
		report.Add(value, "t", print)
		report.Errors(value)
		report.Clean(value, value)
		report.Text(value)
	end
end)

it("no function raises with a check for secrets that raises or answers nonsense", function()
	local E = env()
	load(FILE)
	for _, check in ipairs({ function() error("no") end, function() return "maybe" end }) do
		E.issecretvalue, E.canaccessvalue, E.canaccesstable = check, check, check
		local report = LibStub("AzerothLib-Report-1.0"):New("MyAddon")
		report:Error("Anna")
		report:Log("Anna")
		report:Add("Anna", print)
		hasNot(report:Text(), "Anna")
		eq(report:Clean("Anna"), "<secret>")
	end
end)

---------------------------------------------------------------------------------------------------------------------
-- 7. Time: long texts and many names
---------------------------------------------------------------------------------------------------------------------
it("time: texts of 100 kB made to be slow", function()
	local names = {}
	for i = 1, 2000 do names[i] = "Name" .. ("abcdefghij"):sub(i % 10 + 1, i % 10 + 1) .. ("x"):rep(i % 7) .. i end
	for i = 1, 26 do names[#names + 1] = "a" .. string.char(96 + i) .. " Bb" end
	local report = newReport({ names = names })
	local shapes = { "/", "\\", ".", "a", " ", "...", "a/", "/a/b ", "C:/", "C:", "x/a.lua ", ".../x ", "a.lua/", "'/a/'", "'",
		"(", "#", "#12345", "a#", "Player-1", "|", "|H", "|K", "|c", "\194\160", "é", "«", "WTF/Account/", "Users/", "Anna-",
		"aa Bb ", "name ", "<", "<name ", "\1", "\226\128\153", "~/", "1 ", "... ", "/Users/" }
	for _, shape in ipairs(shapes) do
		local text = shape:rep(math.ceil(100000 / #shape))
		for _, start in ipairs({ "", "C:/", "...", "'C:/" }) do
			local before = os.clock()
			report:Clean(start .. text)
			local took = os.clock() - before
			eq(took < 2, true, ("%q after %q took %.1f s"):format(shape, start, took))
		end
	end
end)

---------------------------------------------------------------------------------------------------------------------
-- 8. A newer MINOR
---------------------------------------------------------------------------------------------------------------------
it("a newer MINOR takes over the objects of an older one", function()
	local report = newReport({ names = { "Anna" } })
	report:Error("boom Anna")
	report:Log("before")
	report:Add("S", function() return "section" end)
	local old = report.Text
	load(FILE, 99)
	eq(select(2, LibStub:GetLibrary("AzerothLib-Report-1.0")), 99)
	eq(report.Text == old, false)
	eq(report:Error("boom Anna"), 2)
	report:Log("after")
	local text = report:Text()
	for _, shown in ipairs({ "boom <name 1>", "before", "after", "section", "x2" }) do has(text, shown) end
	load(FILE, 1)
	eq(select(2, LibStub:GetLibrary("AzerothLib-Report-1.0")), 99)
end)
