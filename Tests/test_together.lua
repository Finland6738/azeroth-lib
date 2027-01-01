-- The modules side by side and used together (docs/STRUCTURE.md, "Side by side"): what must be the same in every module, two modules
-- that work on the same thing, three addons that share the shared services, and copies that load in any order.
local ALL = { "Bus", "Comm", "Timers", "Safe", "Client", "Report", "Store", "Jobs" }
local RELEASED = { "Bus", "Comm", "Timers", "Safe", "Client", "Report" }      -- the files of v0.1.0

local function path(name) return ("AzerothLib-%s-1.0/AzerothLib-%s-1.0.lua"):format(name, name) end
local function env() return getfenv(LibStub.GetLibrary) end
local function lib(name) return LibStub("AzerothLib-" .. name .. "-1.0") end
local function loadAll(minor) for _, name in ipairs(ALL) do load(path(name), minor) end end

---------------------------------------------------------------------------------------------------------------------
-- The check for secret values: a copy in each module, and one answer
---------------------------------------------------------------------------------------------------------------------
it("secret values: the check is written the same in every module", function()
	local first
	for _, name in ipairs(ALL) do
		local source, n = readFile(path(name)), 0
		for _ in source:gmatch("issecretvalue") do n = n + 1 end
		local check = source:match("local function says.-\n\treturn false\nend\n")
		eq(check ~= nil, true, name .. " has the check")
		first = first or check
		eq(check, first, name)
		local _, inside = check:gsub("issecretvalue", "")
		eq(n, inside, name .. " asks the client nowhere else")
	end
end)

-- What each module makes of a value: true when it takes it for one that can be read. `made`: the modules, in use.
local function onError(field, run)
	return function(value)
		local object = field()
		local before = object.errorCount
		run(object, function() error(value, 0) end)
		eq(object.errorCount, before + 1)
		return object.errors[#object.errors].message ~= "<secret>"
	end
end

local function probes()
	loadAll()
	local E, opts = env(), { quietErrors = true }
	local bus, timers, jobs = lib("Bus"):New("T", opts), lib("Timers"):New("T", opts), lib("Jobs"):New("T", opts)
	local report, got = lib("Report"):New("T"), nil
	lib("Comm"):Register("AzTest", function(text) got = text end)
	E.TogetherDB = nil
	local store = lib("Store"):Open("TogetherDB", { schema = 1 })
	return {
		Bus = onError(function() return bus end, function(_, fn) bus:On("E", fn) bus:Emit("E") bus:Off("E", fn) end),
		Timers = onError(function() return timers end, function(_, fn) timers:AfterCombat(fn) end),
		Jobs = onError(function() return jobs end, function(_, fn) jobs:Run(fn) Client.advance(0.3) end),
		Comm = function(value)
			if type(value) ~= "string" then return nil end      -- a message is always a text
			got = nil
			Client.hear("AzTest", value, "GUILD", "Ann")
			return got ~= nil
		end,
		Safe = function(value) return not lib("Safe").IsSecret(value) end,
		Client = function(value)
			if type(value) == "table" then
				local real = E.C_ChatInfo
				E.C_ChatInfo = value
				local readable = lib("Client").Restricted("chat") == true
				E.C_ChatInfo = real
				return readable
			end
			E.UnitName = function() return value end
			return lib("Client").Name() ~= nil
		end,
		Report = function(value) return report:Clean(value) ~= "<secret>" end,
		Store = function(value)
			store.data.setAside = nil
			store:SetAside("x", value)
			local kept = store.data.setAside[1].value
			return kept ~= type(value)      -- what cannot be read is kept as the name of its type
		end,
	}
end

-- What a function of the client may do; `plain` is its answer for a value that can be read.
local function answers(plain)
	return {
		{ "missing", nil, true },
		{ "readable", function() return plain end, true },
		{ "secret", function() return not plain end, false },
		{ "raises", function() error("refused") end, false },
		{ "nil", function() return nil end, false },
		{ "nothing", function() end, false },
		{ "a text", function() return "yes" end, false },
		{ "a number", function() return 0 end, false },
		{ "no function", {}, false },
	}
end

it("secret values: every module says the same of the same value, whatever the checks of the client do", function()
	local probe, E, asked = probes(), env(), 0
	local values = { "Annabel", { InChatMessagingLockdown = function() return true end } }
	for _, value in ipairs(values) do
		for _, a in ipairs(answers(false)) do
			for _, b in ipairs(answers(true)) do
				for _, c in ipairs(type(value) == "table" and answers(true) or { { "any", function() error("not for a text") end, true } }) do
					local wanted = a[3] and b[3] and c[3]
					E.issecretvalue, E.canaccessvalue, E.canaccesstable = a[2], b[2], c[2]
					for _, name in ipairs(ALL) do
						local readable = probe[name](value)
						if readable ~= nil then
							asked = asked + 1
							if readable ~= wanted then
								error(("%s takes a %s for %s; issecretvalue: %s, canaccessvalue: %s, canaccesstable: %s"):format(name, type(value),
									readable and "readable" or "secret", a[1], b[1], c[1]))
							end
						end
					end
				end
			end
		end
	end
	eq(asked, 81 * 8 + 729 * 7)
end)

---------------------------------------------------------------------------------------------------------------------
-- Bus, Timers and Jobs keep an error in the same way
---------------------------------------------------------------------------------------------------------------------
-- The three with `opts`, and how each runs a function that may raise
local function three(opts)
	loadAll()
	local function options()
		local copy = {}
		for key, value in pairs(opts or {}) do copy[key] = value end
		return copy
	end
	local bus, timers, jobs = lib("Bus"):New("T", options()), lib("Timers"):New("T", options()), lib("Jobs"):New("T", options())
	return {
		{ "Bus", bus, function(fn) bus:On("work", fn) bus:Emit("work") bus:Off("work", fn) end },
		{ "Timers", timers, function(fn) timers:AfterCombat(fn, "work") end },
		{ "Jobs", jobs, function(fn) jobs:Run(fn, "work") Client.advance(0.3) end },
	}
end

it("errors: whatever is raised, the three keep the same text, count it and tell the game once", function()
	local odd = setmetatable({}, { __tostring = function() error("no text") end })
	local number = setmetatable({}, { __tostring = function() return 5 end })
	local own = setmetatable({}, { __tostring = function() return "an error of its own" end })
	local plain = {}
	local raised = { "boom", 7, false, plain, own, odd, number, "x" .. (" word"):rep(100), ("x"):rep(500) }
	local wanted = { "boom", "7", "false", tostring(plain), "an error of its own", "<an error without a text>",
		"<an error without a text>", "x" .. (" word"):rep(31) .. " wor", ("x"):rep(160) }
	local list, told = three(), 0
	env().geterrorhandler = function() return function() told = told + 1 end end
	for _, one in ipairs(list) do
		local name, object, run = one[1], one[2], one[3]
		for i, err in ipairs(raised) do
			for _ = 1, 2 do run(function() error(err, 0) end) end
			eq(object.errorCount, 2 * i, name .. " counts it, " .. i)
			eq(object.errors[#object.errors].message, wanted[i], name .. ", " .. i)
			eq(told, i == 7 and 0 or 1, name .. " tells it once, " .. i)      -- the seventh is kept with the words of the sixth
			told = 0
		end
		eq(#object.errors, 10, name)
		eq(object:DebugLines()[2]:find("error in work: ", 1, true) ~= nil, true, name .. ": " .. object:DebugLines()[2])
	end
end)

it("errors: long texts that differ before the cut are different errors, as in v0.1.0", function()
	local told = 0
	env().geterrorhandler = function() return function() told = told + 1 end end
	for _, one in ipairs(three()) do
		for i = 1, 5 do
			one[3](function() error(("a "):rep(60) .. "was read: record/" .. i .. "/of-the-guild-roster/notes is broken", 0) end)
			eq(one[2].errors[i].message:find("record/" .. i, 1, true) ~= nil, true, one[1])
		end
		eq(told, 5, one[1])
		told = 0
	end
end)

it("errors: hooks that raise, and a game without an error handler, change nothing in the three", function()
	local function boom() error("a hook") end
	for _, handler in ipairs({ "missing", "raises", "none" }) do
		env().geterrorhandler = handler == "raises" and boom or handler == "none" and function() end or nil
		for _, one in ipairs(three({ onError = boom, cleanError = boom, onMeasure = boom })) do
			one[3](function() error("boom", 0) end)
			eq(one[2].errorCount, 1, one[1] .. ", " .. handler)
			eq(one[2].errors[1].message, "boom", one[1] .. ", " .. handler)
		end
	end
end)

---------------------------------------------------------------------------------------------------------------------
-- What the manual promises is what the code has
---------------------------------------------------------------------------------------------------------------------
-- The words in backticks of a row of "What is promised", as a set
local function promised(name, row)
	local page = readFile("docs/wiki/" .. name .. ".md")
	local part = page:sub(page:find("\n## What is promised\n", 1, true), -1)
	local words, line = {}, part:match("\n| " .. row .. " | ([^\n]*) |\n")
	for word in (line or ""):gmatch("`([^`]+)`") do words[word] = not word:find("^v%d") or nil end      -- not "from v0.2.0"
	return words
end

local function sorted(set)
	local list = {}
	for word in pairs(set) do list[#list + 1] = word end
	table.sort(list)
	return table.concat(list, " ")
end

it("the manual: the functions and options it promises are all those of the code, and no other", function()
	loadAll()
	for _, name in ipairs(ALL) do
		local module, functions = lib(name), {}
		for _, t in ipairs({ module, module.prototype or {}, module.handlePrototype or {} }) do
			for field, value in pairs(t) do
				if type(value) == "function" and field:sub(1, 1) ~= "_" then functions[field] = true end
			end
		end
		-- the message handler of Bus and Timers: in v0.1.0 without "_", in no manual
		if name == "Bus" or name == "Timers" then functions.Trap = nil end
		if name == "Jobs" then functions.yield = true end      -- given to the work as an argument
		eq(sorted(promised(name, "Functions")), sorted(functions), name)

		local options, source = {}, readFile(path(name))
		for option in source:gmatch("[^%w]opts%.(%w+)") do options[option] = true end
		for option in source:gmatch("[^%w]options%.(%w+)") do options[option] = true end
		for option in source:gmatch('option%(opts, "(%w+)"%)') do options[option] = true end
		local words = promised(name, "Options")
		words.New, words.Run = nil, nil      -- those of Jobs say of which function they are
		eq(sorted(words), sorted(options), name .. ", options")
		local header = source:match("^(.-)\nlocal MAJOR")
		for option in pairs(options) do eq(header:find(option, 1, true) ~= nil, true, name .. ": the header names " .. option) end
	end
end)

it("the manual: the fixed words are in the code, and the fields that may be read are there", function()
	local count = 0
	for _, name in ipairs(ALL) do
		local source = readFile(path(name))
		for word in pairs(promised(name, "Fixed words")) do
			if word:sub(1, 1) == '"' then
				count = count + 1
				eq(source:find("\n[^%-\n][^\n]*" .. word:gsub("%p", "%%%0")) ~= nil, true, name .. " says " .. word)
			end
		end
	end
	eq(count, 33)
	local function same(name, ...)
		local fields = {}
		for i = 1, select("#", ...) do fields[(select(i, ...))] = true end
		eq(sorted(promised(name, "Fields you may read")), sorted(fields), name)
	end
	for _, one in ipairs(three({ quietErrors = true })) do
		local name, object, run = one[1], one[2], one[3]
		run(function() error("boom", 0) end)
		eq(object.errorCount, 1)
		local entry, field, of = object.errors[1], name == "Bus" and "event" or "key", name:lower()
		eq(entry[field], "work")
		eq(entry.message, "boom")
		same(name, of .. ".errorCount", of .. ".errors", field, "message", "kind")
	end
	local Comm, stats = lib("Comm"), {}
	Comm:Register("AzPromise", function() end)
	for field in pairs(Comm:Stats("AzPromise")) do stats[#stats + 1] = field end
	same("Comm", "Stats", unpack(stats))
	local report = lib("Report"):New("T")
	report:Error("boom", "stack")
	local entry = {}
	for field in pairs(report:Errors()[1]) do entry[#entry + 1] = field end
	same("Report", "Errors", unpack(entry))
	env().PromiseDB = { schema = 1, a = "x" }
	local store = lib("Store"):Open("PromiseDB", { schema = 1 })
	store:Fill({ a = 1 })
	local p = store.problems[1]
	eq(p.kind .. " " .. p.path .. " " .. type(p.message), "type a string")
	eq(store.data.a .. " " .. store.found .. " " .. store.schema .. " " .. tostring(store.fresh), "1 1 1 false")
	same("Store", "store.data", "store.readOnly", "store.why", "store.found", "store.schema", "store.fresh", "store.problems", "kind", "path", "message")
end)

---------------------------------------------------------------------------------------------------------------------
-- Report with the others
---------------------------------------------------------------------------------------------------------------------
it("Report: the errors that Bus, Timers and Jobs cut show no name by half in a section of their lines", function()
	-- the names begin at each place around the length at which the three cut a text
	local texts = { "Zorvahmir is not there", "Quillmane-StormHollow is not there", "in D:/Games/Zed Quux/WTF/Account/ZORBLAX/x.lua",
		"by |Hplayer:Vexandria-StormHollow:12|h[Vexandria]|h is not there", "by Tharanix#12345 is not there",
		"by |Hplayer:Vexandria-StormHollow:12:WHISPER:VEXANDRIA|h[|cffc79c6eVexandria|r]|h is not there",
		"in " .. ("Saved/Records/"):rep(5) .. "Quill'mane is not there" }
	local secrets = { "zorv", "quill", "storm", "zed", "quux", "zorb", "vex", "thara" }
	for _, one in ipairs(three({ quietErrors = true })) do
		local name, object, run = one[1], one[2], one[3]
		local report = lib("Report"):New("T", { names = { "Zorvahmir", "Quillmane", "Quill'mane", "Storm Hollow" } })
		report:Add("Lines", function() return object:DebugLines() end)
		for _, text in ipairs(texts) do
			for before = 90, 164 do
				run(function() error(("a "):rep(before / 2) .. (before % 2 == 1 and "" or ".") .. " " .. text, 0) end)
				if before % 10 == 4 then
					local shown = report:Text():lower()
					for _, secret in ipairs(secrets) do eq(shown:find(secret, 1, true), nil, name .. ": " .. secret .. " in " .. shown) end
				end
			end
		end
	end
end)

it("errors: the lines of a text without spaces hold whole letters", function()
	for _, one in ipairs(three({ quietErrors = true })) do
		for before = 0, 3 do one[3](function() error(("a"):rep(before) .. ("\230\152\165"):rep(100), 0) end) end
		for _, line in ipairs(one[2]:DebugLines()) do
			eq((line:gsub("\230\152\165", "")):find("[\128-\255]"), nil, one[1])
			if line:find("error in", 1, true) then eq(#line > 100, true, one[1]) end
		end
	end
end)

it("errors: a game's handler that raises is called once for each error by every module", function()
	loadAll()
	local calls = 0
	env().geterrorhandler = function() return function() calls = calls + 1 error("the handler") end end
	local function boom() error("boom", 0) end
	local Comm = lib("Comm")
	Comm:Register("AzTest", boom)
	Client.hear("AzTest", "x", "GUILD", "Ann")
	eq(calls, 1, "Comm")
	for i, one in ipairs(three()) do
		one[3](boom)
		eq(calls, 1 + i, one[1])
	end
	lib("Client").Listen(function(what) if what == "combat" then boom() end end)
	Client.fire("PLAYER_REGEN_DISABLED")
	eq(calls, 5, "Client")
	env().TogetherDB = { schema = 1 }
	eq(lib("Store"):Open("TogetherDB", { schema = 2, steps = { [2] = boom } }).why, "step 2: boom")
	eq(calls, 6, "Store")
	env().geterrorhandler = function() error("no handler") end
	env().TogetherDB = { schema = 1 }
	eq(lib("Store"):Open("TogetherDB", { schema = 2, steps = { [2] = boom } }).why, "step 2: boom")
end)

it("Report: one onError for Bus, Timers and Jobs gives it every error whole, with the stack of a job", function()
	env().debugstack = function(co) return type(co) == "thread" and "the stack of the job" or "the stack of here" end
	loadAll()
	local report = lib("Report"):New("T")
	-- as in the manual
	local function onError(err, _, stack) report:Error(err, stack or debugstack and debugstack()) end
	local long = "boom" .. (" word"):rep(60)
	for _, one in ipairs(three({ onError = onError, quietErrors = true })) do
		one[3](function() error(one[1] .. " " .. long, 0) end)
	end
	local kept, all = report:Count()
	eq(kept .. " " .. all, "3 3")
	local list = report:Errors()
	eq(list[1].message, "Jobs " .. long)
	eq(list[1].stack, "the stack of the job")
	eq(list[3].message, "Bus " .. long)
	eq(list[3].stack, "the stack of here")
end)

it("Report: the onError of Comm is that of the others, and Client's Names hide the player in what it gives", function()
	loadAll()
	local E = env()
	E.UnitName, E.GetNormalizedRealmName, E.GetRealmName = function() return "Zorvah", "Quillmane" end, function() return "" end, function() return "" end
	local report = lib("Report"):New("T", { names = lib("Client").Names })
	local function onError(err, _, stack) report:Error(err, stack or debugstack and debugstack()) end
	Client.advance(5)
	eq(lib("Comm"):Register("AzTest", function() error("Zorvah Quillmane said too much", 0) end, { onError = onError }), true)
	lib("Comm"):Send("AzTest", "x", "GUILD", nil, "NORMAL", function() error("nothing for Quillmane", 0) end)
	Client.advance(5)
	eq(#Client.errors, 2, "and the game hears them too")
	Client.errors = {}
	local list = report:Errors()
	eq(#list, 2)
	for _, entry in ipairs(list) do
		eq(entry.message:find("Zorvah", 1, true), nil, entry.message)
		eq(entry.message:find("Quillmane", 1, true), nil, entry.message)
	end
end)

it("Report: what Store found and why it failed go through it without names", function()
	loadAll()
	local E = env()
	E.TogetherDB = { schema = 1, people = { ["Zorvah-StormHollow"] = { level = "x" } } }
	local Store = lib("Store")
	local report = lib("Report"):New("T", { names = { "Zorvah-StormHollow" } })
	local failed = Store:Open("TogetherDB", { schema = 2, steps = { function() end, function() error("Zorvah has no level", 0) end } })
	Client.errors = {}
	eq(report:Clean(failed.why), "step 2: <name 1> has no level")
	local store = Store:Open("TogetherDB", { schema = 1 })
	store:Fill({ people = { ["Zorvah-StormHollow"] = { level = 1 } } })
	local p = store.problems[1]
	eq(p.kind, "type")
	eq(report:Clean(p.path .. ": " .. p.message), "people.<name 1>-<name 2>.level: a string that cannot be used, where a number was expected")
end)

---------------------------------------------------------------------------------------------------------------------
-- Three addons, one shared service
---------------------------------------------------------------------------------------------------------------------
it("Client: an addon whose listener raises a new text each time does not hide the errors of another", function()
	loadAll()
	local C, n = lib("Client"), 0
	C.Listen(function() n = n + 1 error("first " .. n, 0) end)
	local function fight()
		Client.fire("PLAYER_REGEN_DISABLED")
		Client.fire("PLAYER_REGEN_ENABLED")
	end
	for _ = 1, 100 do fight() end
	eq(#Client.errors, 50, "no more than so many of one listener")
	Client.errors = {}
	C.Listen(function() error("second", 0) end)
	C.Listen(function() error("second", 0) end)
	fight()
	fight()
	eq(table.concat(Client.errors, ", "), "second, second", "each of the others once")
	Client.errors = {}
end)

it("Client: a listener that goes and comes back does not send its errors again", function()
	loadAll()
	local C = lib("Client")
	local function window() error("a window", 0) end
	for _ = 1, 20 do
		C.Listen(window, true)
		C.Unlisten(window)
	end
	eq(#Client.errors, 1)
	Client.errors = {}
end)

-- Three addons that use everything at once: what each of them saw, in its order. They call only what v0.1.0 has too, so the same
-- scene runs on its files; Store and Jobs are always those of today. `middle` runs while everything is at work.
local function scene(middle)
	local E, addons = env(), {}
	Client.advance(5)      -- ChatThrottleLib sends little at its start
	E.UnitName = function() return "Zorvah", nil end
	for i, name in ipairs({ "One", "Two", "Three" }) do
		local log, fight = {}, {}
		local function say(line) log[#log + 1] = line end
		local report = lib("Report"):New(name, { names = { "Zorvah" } })
		local opts = { quietErrors = true, onError = function(err) report:Error(err) end }
		local bus, timers, jobs = lib("Bus"):New(name, opts), lib("Timers"):New(name, opts), lib("Jobs"):New(name, opts)
		E[name .. "DB"] = { schema = 1, old = i }
		local store = lib("Store"):Open(name .. "DB", { schema = 2, steps = { [2] = function(data) data.new, data.old = data.old, nil end } })
		store:Fill({ beats = 0 })
		bus:On("HEARD", function(text)
			jobs:Run(function(yield)
				for _ = 1, 3 do yield(0.2) end
				say("read " .. #text)
			end, "read " .. #text)
		end)
		bus:On("HEARD", function(text) if i == 2 and #text == 6000 then error("Zorvah said too much", 0) end end)
		lib("Comm"):Register("Az" .. i, function(text) bus:Emit("HEARD", text) end)
		lib("Client").Listen(function(what) if what == "combat" then fight[#fight + 1] = tostring((lib("Client").Restricted("combat"))) end end)
		timers:Every(1, function()
			store.data.beats = store.data.beats + 1
			if i == 1 and store.data.beats % 5 == 0 then error("a beat of Zorvah", 0) end
		end, "beat")
		local function done(what) return function(result) say(what .. " " .. tostring(result)) end end
		lib("Comm"):Send("Az" .. i, ("a"):rep(6000), "GUILD", nil, "NORMAL", done("long"))
		lib("Comm"):Send("Az" .. i, ("b"):rep(2000), "GUILD", nil, "NORMAL", done("older"), "k")
		addons[i] = { log = log, fight = fight, report = report, timers = timers, jobs = jobs, store = store, say = say, done = done, bus = bus }
	end
	Client.lockdown = true
	Client.fire("PLAYER_REGEN_DISABLED")
	for _, addon in ipairs(addons) do addon.timers:AfterCombat(function() addon.free = not Client.lockdown end, "after") end
	Client.advance(1.5)
	local frames = #Client.frames
	if middle then middle() end
	eq(#Client.frames, frames, "the copies take the frames that are there")
	for i, addon in ipairs(addons) do
		lib("Comm"):Send("Az" .. i, ("c"):rep(1000), "GUILD", nil, "NORMAL", addon.done("newer"), "k")
	end
	Client.advance(1)
	Client.lockdown = false
	Client.fire("PLAYER_REGEN_ENABLED")
	Client.advance(58)
	local seen = {}
	for i, addon in ipairs(addons) do
		eq(addon.timers:Cancel("beat"), true)
		eq(addon.jobs:Count(), 0)
		eq(addon.free, true)
		eq(table.concat(addon.fight, " "), "true false")
		local kept = {}
		for err in addon.report:Text():gmatch("(x%d+)[^\n]-: [^\n]*<name 1>") do kept[#kept + 1] = err end
		seen[i] = ("%s; %d %d; %s; errors %s"):format(addon.store.found .. ">" .. addon.store.schema .. tostring(addon.store.readOnly), addon.store.data.new, addon.store.data.beats,
			table.concat(addon.log, ", "), table.concat(kept, " "))
	end
	Client.advance(130)
	eq(next(lib("Comm").lanes), nil, "no lane is left")
	local waiting = 0
	for _, timer in ipairs(Client.timers) do if not timer.off then waiting = waiting + 1 end end
	return seen, waiting
end

local LOG = "older replaced, long 0, read 6000, newer 0, read 1000"
local function check(middle)
	local seen = scene(middle)
	eq(seen[1], "1>2nil; 1 60; " .. LOG .. "; errors x12")
	eq(seen[2], "1>2nil; 2 60; " .. LOG .. "; errors x1")
	eq(seen[3], "1>2nil; 3 60; " .. LOG .. "; errors ")
end

local function each(names, first, minor)      -- first: "v0.1.0/" or ""; from the last to the first with a negative step
	return function(step)
		for i = step > 0 and 1 or #names, step > 0 and #names or 1, step do load(first .. path(names[i]), minor) end
	end
end
local today, released, newer = each(ALL, ""), each(RELEASED, "v0.1.0/"), each(ALL, "", 99)
local second = each(ALL, "v0.5.0/")
local ORDERS = {
	{ "alone", function(step) today(step) check() end },
	{ "after those of v0.1.0", function(step) released(step) today(-step) check() end },
	{ "before those of v0.1.0", function(step) today(step) released(-step) check() end },
	{ "those of v0.1.0 loaded while all work", function(step) today(step) check(function() released(step) end) end },
	{ "after those of v0.5.0", function(step) second(step) today(-step) check() end },
	{ "those of v0.5.0 loaded while all work", function(step) today(step) check(function() second(step) end) end },
	{ "loaded over those of v0.5.0 while all work", function(step) second(step) check(function() today(step) end) end },
	{ "newer copies loaded while all work", function(step) today(step) check(function() newer(step) end) end },
	{ "loaded over those of v0.1.0 while all work", function(step)
		released(1)
		load(path("Store"))
		load(path("Jobs"))
		check(function() today(step) end)
	end },
}
for _, order in ipairs(ORDERS) do
	local name, run = order[1], order[2]
	for _, step in ipairs({ 1, -1 }) do
		it("three addons and every module: " .. name .. (step == 1 and "" or ", in the other order"), function() run(step) end)
	end
end
