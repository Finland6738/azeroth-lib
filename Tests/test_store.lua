-- AzerothLib-Store-1.0, with the groups of docs/adr/0010 ("Tests of step M3.2"). Whole tables are compared, as text: what the
-- client would write. All data is invented.
local FILE = "AzerothLib-Store-1.0/AzerothLib-Store-1.0.lua"
local realType, realRawset = type, rawset

local function env() return getfenv(LibStub.GetLibrary) end
local function store() load(FILE) return LibStub("AzerothLib-Store-1.0") end

---------------------------------------------------------------------------------------------------------------------
-- The saved file
---------------------------------------------------------------------------------------------------------------------
local function number(n)
	if n ~= n then return "0/0" end
	if n == math.huge then return "1/0" elseif n == -math.huge then return "-1/0" end
	return ("%.17g"):format(n)
end

-- Any value as text, the keys in one order. Functions, userdata and cycles are named: no difference is hidden.
local function text(v, inside)
	local kind = realType(v)
	if kind == "string" then return ("%q"):format(v) end
	if kind == "number" then return number(v) end
	if kind ~= "table" then return kind == "boolean" and tostring(v) or "<" .. tostring(v) .. ">" end
	inside = inside or {}
	if inside[v] then return "<cycle>" end
	inside[v] = true
	local lines = {}
	for k, x in next, v do lines[#lines + 1] = "[" .. text(k, inside) .. "]=" .. text(x, inside) end
	table.sort(lines)
	inside[v] = nil
	return "{" .. table.concat(lines, ",") .. "}"
end

local function clone(v)
	if realType(v) ~= "table" then return v end
	local out = {}
	for k, x in next, v do out[k] = clone(x) end
	return out
end

-- The client at logout and at the next login: the global is written, and read again as new tables.
local function relog(name)
	local E = env()
	name = name or "DB"
	E[name] = assert(loadstring("return " .. text(E[name])))()
	return text(E[name])
end

-- Every table that can be reached from v, v included.
local function tables(v, out)
	out = out or {}
	if realType(v) == "table" and not out[v] then
		out[v] = true
		for k, x in next, v do tables(k, out) tables(x, out) end
	end
	return out
end

local function shares(a, b)
	local inA = tables(a)
	for t in next, tables(b) do if inA[t] then return true end end
	return false
end

-- A session of an addon and its player: every value changed, a key added and one taken out in every table.
local function play(t, seen)
	seen = seen or {}
	if seen[t] then return end
	seen[t] = true
	local keys = {}
	for k in next, t do keys[#keys + 1] = k end
	for i, k in ipairs(keys) do
		local v = t[k]
		if realType(v) == "table" then play(v, seen)
		elseif i == 1 then t[k] = nil
		elseif realType(v) == "number" then t[k] = 12345
		elseif realType(v) == "boolean" then t[k] = not v
		else t[k] = "changed" end
	end
	t.added, t[1] = { 1 }, "first"
end

-- Opens DB, whose data must not be saved, plays a session and logs out: the same content, in the same table.
local function untouched(Store, saved, options, why, after)
	local E = env()
	E.DB = saved
	local before = text(saved)
	local loaded = {}
	for t in next, tables(saved) do loaded[t] = text(t) end
	local s = Store:Open("DB", options)
	eq(s.readOnly, why)
	eq(text(E.DB), before, "after Open")
	eq(rawequal(E.DB, saved), true, "the same table")
	eq(shares(s.data, saved), false, "nothing of the file is in store.data")
	if after then after(s) end
	s:Fill({ a = "x", new = 1, window = { shown = true, deep = { 1 } }, list = { 1, 2 } })
	s:SetAside("a", s.data)
	play(s.data)
	s:Fill({ a = {}, window = 5, list = "text", other = { x = { y = 1 } } })
	eq(text(E.DB), before, "after the session")
	for t, was in next, loaded do eq(text(t), was, "a table inside") end
	eq(relog(), before, "after the logout")
	return s
end

local function count(t) local n = 0 for _ in next, t do n = n + 1 end return n end

local function kinds(s)
	local out = {}
	for i, p in ipairs(s.problems) do out[i] = p.kind .. ":" .. p.path end
	return table.concat(out, " ")
end

-- The errors that reached the game, taken away so that the test does not fail for them
local function errors()
	local list = Client.errors
	Client.errors = {}
	return list
end

-- Old data of schema 1 with a bit of everything, and three steps
local function old()
	return { schema = 1, a = 5, gone = "x", keep = { 1, 2, { deep = true } }, window = { x = 1.5, shown = false },
		[7] = "seven", [2.5] = "half", [true] = "yes", [false] = "no", big = 1e300, unknown = { ["a b.c"] = { "z" } } }
end
local function steps()
	return {
		function(d) d.a = (d.a or 0) + 1 end,
		function(d) d.b, d.gone = d.a * 2, nil d.window.y = 3 table.remove(d.keep, 1) end,
		function(d) d.c = { new = true } end,
	}
end

---------------------------------------------------------------------------------------------------------------------
-- 1. Open
---------------------------------------------------------------------------------------------------------------------
it("Open: nothing saved, and an empty table", function()
	local Store, E = store(), env()
	local ran = 0
	local options = { schema = 3, steps = { function() ran = ran + 1 end } }
	for _, saved in ipairs({ "nothing", "empty" }) do
		local empty = {}
		E.DB = saved == "empty" and empty or nil
		local s = Store:Open("DB", options)
		eq(text(E.DB), text({ schema = 3 }), saved)
		eq(s.data, E.DB)
		if saved == "empty" then eq(E.DB, empty, "who holds the table keeps it") end
		eq(s.fresh, true)
		eq(s.found, nil)
		eq(s.schema, 3)
		eq(s.readOnly, nil)
		eq(#s.problems, 0)
		s.data.x = 1
		relog()
		s = Store:Open("DB", options)
		eq(s.fresh, false)
		eq(s.found, 3)
		eq(text(s.data), text({ schema = 3, x = 1 }))
	end
	eq(ran, 0, "no step")
end)

it("Open: data of today is used as it is, not copied and not written", function()
	local Store, E = store(), env()
	local saved = old()
	E.DB = saved
	local before = text(saved)
	local s = Store:Open("DB", { schema = 1, steps = { function() error("must not run") end }, check = function() error("nor this") end })
	eq(s.data, saved)
	eq(E.DB, saved)
	eq(text(saved), before)
	eq(s.found, 1)
	eq(s.readOnly, nil)
end)

it("Open: the number under another name and at the end of a path", function()
	local Store, E = store(), env()
	for _, field in ipairs({ "schema", "schemaVersion", "global.schema", "a.b.c" }) do
		-- nothing saved
		E.DB = nil
		Store:Open("DB", { schema = 2, field = field })
		local saved = relog()
		local s = Store:Open("DB", { schema = 2, field = field })
		eq(s.found, 2, field)
		eq(text(E.DB), saved, field)
		-- one older, one newer
		s = Store:Open("DB", { schema = 3, field = field, steps = { [3] = function(d) d.moved = true end } })
		eq(s.found, 2, field)
		eq(s.readOnly, nil, field)
		eq(s.data.moved, true, field)
		saved = relog()
		eq(Store:Open("DB", { schema = 2, field = field }).readOnly, "newer", field)
		eq(text(E.DB), saved, field)
	end
	E.DB = nil
	Store:Open("DB", { schema = 4, field = "a.b.c" })
	eq(text(E.DB), text({ a = { b = { c = 4 } } }))
end)

it("Open: a table missing on the path is made, and what stands in its place is kept", function()
	local Store, E = store(), env()
	local step = { function(d) d.moved = true end }
	E.DB = { x = 1 }
	local s = Store:Open("DB", { schema = 1, field = "global.schema", steps = step })
	eq(s.found, nil)
	eq(text(E.DB), text({ x = 1, moved = true, global = { schema = 1 } }))
	-- a value where the table should be: the number is damaged, also when that value is a number itself
	for _, value in ipairs({ "text", 1, false }) do
		untouched(Store, { x = 1, global = value }, { schema = 1, field = "global.schema", steps = step }, "damaged")
		E.DB = { x = 1, global = value }
		s = Store:Open("DB", { schema = 1, field = "global.schema", steps = step, unnumbered = 0 })
		eq(s.readOnly, nil)
		eq(kinds(s), "number:global.schema")
		eq(text(E.DB), text({ x = 1, moved = true, global = { schema = 1 }, setAside = { { path = "global", value = value } } }))
	end
end)

it("Open: a variable that is no table is not touched, or with unnumbered is kept whole", function()
	local Store, E = store(), env()
	for _, saved in ipairs({ "a text", "", 5, 0, 0 / 0, false, true }) do
		local before = text(saved)
		-- it could be of a newer version: nothing is saved
		E.DB = saved
		local s = Store:Open("DB", { schema = 2 })
		eq(s.readOnly, "damaged", before)
		eq(s.fresh, false)
		eq(s.found, nil)
		eq(kinds(s), "type:")
		eq(text(s.data), "{}")
		s:Fill({ a = 1 })
		s:SetAside("x", 5)
		eq(s.data.a, 1, "the addon works on its defaults")
		eq(text(E.DB), before)
		eq(relog(), before)
		-- the addon says what data without a number is: a new table, with the value in it
		s = Store:Open("DB", { schema = 2, unnumbered = 0, steps = { function() error("no step") end } })
		eq(s.readOnly, nil)
		eq(s.fresh, false)
		eq(kinds(s), "type:")
		eq(s.data, E.DB)
		local kept = saved
		if saved ~= saved then kept = tostring(saved) end
		eq(text(E.DB), text({ schema = 2, setAside = { { path = "", value = kept } } }))
		-- once: the next login finds a table
		local file = relog()
		s = Store:Open("DB", { schema = 2, unnumbered = 0 })
		eq(#s.problems, 0)
		eq(relog(), file)
	end
end)

---------------------------------------------------------------------------------------------------------------------
-- 2. Steps
---------------------------------------------------------------------------------------------------------------------
it("Steps: from each number to the last, in the same saved table", function()
	local Store, E = store(), env()
	for from = 0, 3 do
		local expected, list = old(), steps()
		expected.schema = from
		for n = from + 1, 3 do list[n](expected) end
		expected.schema = 3
		local saved, ran = old(), {}
		saved.schema = from
		E.DB = saved
		for n, step in ipairs(list) do list[n] = function(...) ran[#ran + 1] = n return step(...) end end
		local s = Store:Open("DB", { schema = 3, steps = list })
		eq(s.readOnly, nil)
		eq(s.why, nil)
		eq(s.found, from)
		eq(#ran, 3 - from)
		for i, n in ipairs(ran) do eq(n, from + i, "in order") end
		eq(E.DB, saved, "the same table")
		eq(s.data, saved)
		eq(text(saved), text(expected))
		eq(relog(), text(expected))
	end
end)

it("Steps: a step gets the copy and the store, and can fill and set aside", function()
	local Store, E = store(), env()
	local saved = { schema = 1, sound = "loud" }
	E.DB = saved
	local s = Store:Open("DB", { schema = 2, steps = { [2] = function(data, given)
		eq(data ~= saved, true)
		eq(given.data, data)
		eq(E.DB, saved)
		eq(text(saved), text({ schema = 1, sound = "loud" }))
		given:SetAside("sound", data.sound)
		data.sound = nil
		given:Fill({ sound = true, volume = 5 })
	end } })
	eq(text(E.DB), text({ schema = 2, sound = true, volume = 5, setAside = { { path = "sound", value = "loud" } } }))
	eq(#s.problems, 0)
end)

it("Steps: a missing step, and one that raises anywhere, leave the file as it was", function()
	local Store = store()
	local function only(n, fn) local list = steps() list[n] = fn return list end
	untouched(Store, old(), { schema = 3 }, "failed")
	eq(#errors(), 0, "nothing raised")
	eq(untouched(Store, old(), { schema = 3, steps = only(3, nil) }, "failed").why, "step 3: missing")
	eq(untouched(Store, old(), { schema = 3, steps = only(2, "text") }, "failed").why, "step 2: missing")
	eq(untouched(Store, old(), { schema = 3, steps = only(2, function() error("at the start", 0) end) }, "failed").why, "step 2: at the start")
	eq(#errors(), 1, "once to the game")
	local s = untouched(Store, old(), { schema = 3, steps = only(3, function(d, st)
		st:SetAside("a", d.a)
		st:SetAside("window", d.window)
		play(d)
		error("half way", 0)
	end) }, "failed", function(st)
		-- of what was loaded, not of the half-done step
		eq(text(st.data), text(old()))
	end)
	eq(s.why, "step 3: half way")
	eq(errors()[1], "half way")
	eq(s.found, 1)
	eq(s.schema, 3)
end)

it("Steps: errors of every kind", function()
	local Store = store()
	local angry = setmetatable({}, { __tostring = function() error("again") end })
	for i, step in ipairs({
		function() error() end,
		function() error({ 1 }) end,
		function() error(angry) end,
		function() error(5, 0) end,
		function(d) return d.nothing.here end,
		function() local function deep() return 1 + deep() end deep() end,
		function() coroutine.yield() end,
	}) do
		env().geterrorhandler = function() return function() end end
		local s = untouched(Store, old(), { schema = 2, steps = { [2] = step } }, "failed")
		eq(realType(s.why), "string", i)
		eq(s.why:sub(1, 8), "step 2: ", i)
	end
	-- a client whose handler raises, and one without it
	env().geterrorhandler = function() return function() error("handler") end end
	untouched(Store, old(), { schema = 2, steps = { [2] = function() error("x") end } }, "failed")
	env().geterrorhandler = nil
	untouched(Store, old(), { schema = 2, steps = { [2] = function() error("x") end } }, "failed")
end)

it("Steps: what a step puts in the place of store.data is a failure, not lost in silence", function()
	local Store = store()
	local s = untouched(Store, old(), { schema = 2, steps = { [2] = function(_, st) st.data = { schema = 2 } end } }, "failed")
	eq(s.why, "step 2: store.data was replaced; change the table in place")
end)

it("Steps: the problems a failed migration noted go away with its copy", function()
	local Store = store()
	untouched(Store, old(), { schema = 2, steps = { [2] = function(_, st) st:Fill({ a = "text" }) error("x", 0) end } }, "failed", function(st)
		eq(#st.problems, 0)
	end)
	errors()
end)

it("Steps: a step that does not work is tried again, and a corrected one repairs", function()
	local Store, E = store(), env()
	E.DB = old()
	local before = text(E.DB)
	for _ = 1, 5 do
		local s = Store:Open("DB", { schema = 2, steps = { [2] = function(d) d.a = nil error("x", 0) end } })
		eq(s.readOnly, "failed")
		s:SetAside("a", s.data)
		eq(relog(), before)
	end
	eq(#errors(), 5)
	local s = Store:Open("DB", { schema = 2, steps = steps() })
	eq(s.readOnly, nil)
	local expected = old()
	steps()[2](expected)
	expected.schema = 2
	eq(text(E.DB), text(expected))
end)

it("Steps: nothing a step, a check or the defaults hold is shared with the data afterwards", function()
	local Store, E = store(), env()
	local DEFAULTS = { window = { size = { 1, 2 } }, list = { "a" } }
	local kept, checked = {}, {}
	E.DB = { schema = 1, mine = { 1 }, deep = { deeper = { x = 1 } } }
	local s = Store:Open("DB", {
		schema = 2,
		steps = { [2] = function(d)
			kept.data, kept.mine = d, d.mine
			d.window = DEFAULTS.window      -- a table of the addon, not a copy of it
			d.again = d.mine                -- one table in two places
			d.deep.made = kept
			d.deep.made = { own = DEFAULTS.list }
		end },
		check = function(new, before) checked[1], checked[2] = new, before return true end,
	})
	eq(s.readOnly, nil)
	eq(shares(s.data, kept.data), false, "what the step got")
	eq(shares(s.data, kept.mine), false)
	eq(shares(s.data, DEFAULTS), false, "the defaults")
	eq(shares(s.data, checked), false, "what the check got")
	eq(s.data.again ~= s.data.mine, true, "one table in two places is two, as after a login")
	s:Fill(DEFAULTS)
	eq(shares(s.data, DEFAULTS), false)
	local defaults = text(DEFAULTS)
	play(s.data)
	eq(text(DEFAULTS), defaults, "a change of the player does not reach the defaults")
	local saved = text(E.DB)
	play(kept.data)
	play(checked[2])
	eq(text(E.DB), saved, "a table kept in a local is no longer the data")
end)

---------------------------------------------------------------------------------------------------------------------
-- The write-back
---------------------------------------------------------------------------------------------------------------------
it("Write-back: every kind of key comes and goes", function()
	local Store, E = store(), env()
	local saved = { schema = 1, [true] = 1, [false] = 2, [1] = 3, [-1] = 4, [0.5] = 5, [1 / 0] = 6, [-1 / 0] = 7, [1e300] = 8, [""] = 9,
		["a.b"] = 10, ["\0\r\n"] = 11, stays = 12 }
	local gone = clone(saved)
	E.DB = saved
	Store:Open("DB", { schema = 2, steps = { [2] = function(d)
		for k in pairs(d) do if k ~= "stays" then d[k] = nil end end
		d.new = true
	end } })
	eq(text(E.DB), text({ schema = 2, stays = 12, new = true }))
	eq(E.DB, saved)
	Store:Open("DB", { schema = 3, steps = { [3] = function(d) for k, v in pairs(gone) do d[k] = v end d.new = false end } })
	gone.schema, gone.new = 3, false
	eq(text(E.DB), text(gone))
end)

it("Write-back: when the client has no memory left half way, all is as before", function()
	local E = env()
	-- only a key that was not there can need memory: the k-th of them raises
	local fail, seen
	E.rawset = function(t, k, v)
		if fail and rawget(t, k) == nil then
			seen = seen + 1
			if seen == fail then error("not enough memory", 0) end
		end
		return realRawset(t, k, v)
	end
	local Store = store()
	local function big(d) for i = 1, 6 do d["new" .. i] = { i } end d.a, d.gone, d[7] = "other", nil, nil end
	local refused = 0
	for n = 1, 6 do
		E.DB = old()
		local saved, before = E.DB, text(E.DB)
		fail, seen = n, 0
		local s = Store:Open("DB", { schema = 2, steps = { [2] = big } })
		fail = nil
		eq(s.readOnly, "failed", n)
		refused = refused + 1
		eq(E.DB, saved)
		eq(text(E.DB), before, n)
		eq(text(s.data), before)
		eq(shares(s.data, saved), false)
	end
	eq(refused, 6)
	E.DB = old()
	eq(Store:Open("DB", { schema = 2, steps = { [2] = big } }).readOnly, nil)
end)

it("Write-back: metatables set by a step neither run nor stay", function()
	local Store, E = store(), env()
	local function no() error("a metamethod ran") end
	E.DB = { schema = 1, gone = 1, inner = { x = 1 } }
	local s = Store:Open("DB", { schema = 2, steps = { [2] = function(d)
		d.gone = nil
		setmetatable(d.inner, { __index = no, __newindex = no, __len = no, __metatable = "locked" })
		setmetatable(d, { __index = function() return "always" end })
	end } })
	eq(s.readOnly, nil)
	eq(text(E.DB), text({ schema = 2, inner = { x = 1 } }))
	eq(getmetatable(s.data.inner), nil)
end)

---------------------------------------------------------------------------------------------------------------------
-- 3. Results that cannot be saved
---------------------------------------------------------------------------------------------------------------------
-- A client with secret values: secret(kind) gives one that type() calls `kind`, and that raises when it is used
local function secrets()
	local E, hidden = env(), setmetatable({}, { __mode = "k" })
	local function refuse() error("attempt to use a secret value", 2) end
	E.type = function(v) return hidden[v] or realType(v) end
	E.issecretvalue = function(v) return hidden[v] ~= nil end
	E.canaccessvalue = function(v) return hidden[v] == nil end
	E.canaccesstable = function(v) return hidden[v] == nil end
	return function(kind)
		local value = newproxy(true)
		for _, name in ipairs({ "__eq", "__lt", "__le", "__concat", "__index", "__newindex", "__call", "__len", "__unm", "__add", "__tostring" }) do
			getmetatable(value)[name] = refuse
		end
		hidden[value] = kind
		return value
	end
end

it("Results: what the client cannot save is a failure, however deep", function()
	local secret = secrets()
	local Store = store()
	local loop = {}
	loop.inner = { loop }
	for what, bad in pairs({ ["a function"] = print, ["a userdata"] = newproxy(), ["a thread"] = coroutine.create(function() end),
		["a table inside itself"] = loop, ["a secret value"] = secret("string") }) do
		for _, put in ipairs({
			function(d) d.x = bad end,
			function(d) d.keep[3].deep = { { x = bad } } end,
		}) do
			local s = untouched(Store, old(), { schema = 2, steps = { [2] = put } }, "failed")
			eq(s.why:sub(1, 8), "result: ", what)
			eq(s.why:find(what, 1, true) ~= nil, true, s.why)
		end
	end
	for what, bad in pairs({ ["a table"] = {}, ["a function"] = print, ["a userdata"] = newproxy(), ["a secret value"] = secret("string") }) do
		local s = untouched(Store, old(), { schema = 2, steps = { [2] = function(d) d.keep[3][bad] = 1 end } }, "failed")
		eq(s.why, "result: keep.3: a key that is " .. what)
	end
	local s = untouched(Store, old(), { schema = 2, steps = { [2] = function(d) local t = d for _ = 1, 50000 do t.t = {} t = t.t end end } }, "failed")
	eq(s.why:sub(1, 8), "result: ")
	eq(#errors(), 0)
	s = untouched(Store, old(), { schema = 2, steps = { [2] = function(d) d.window.f = print end } }, "failed")
	eq(s.why, "result: window.f: a function")
end)

it("Results: a table met twice passes, and so does a number that is not finite", function()
	local Store, E = store(), env()
	E.DB = { schema = 1, n = { 1 / 0, 0 / 0, -1 / 0 } }
	local s = Store:Open("DB", { schema = 2, steps = { [2] = function(d) local t = { 1 } d.a, d.b = t, { t } end } })
	eq(s.readOnly, nil)
	eq(text(E.DB), text({ schema = 2, n = { 1 / 0, 0 / 0, -1 / 0 }, a = { 1 }, b = { { 1 } } }))
end)

---------------------------------------------------------------------------------------------------------------------
-- 4. check
---------------------------------------------------------------------------------------------------------------------
it("check: only true lets the result in", function()
	local Store, E = store(), env()
	local function with(check) return { schema = 2, steps = steps(), check = check } end
	local why = function(...) local out = { ... } return untouched(Store, old(), with(function() return unpack(out, 1, 2) end), "failed").why end
	eq(why(false, "a went down"), "check: a went down")
	eq(why(false), "check: the answer was not true")
	eq(why(nil), "check: the answer was not true")
	eq(why(1), "check: the answer was not true")
	eq(why("yes", "text"), "check: text")
	eq(why(false, {}):sub(1, 7), "check: ")
	eq(#errors(), 0)
	eq(untouched(Store, old(), with(function() error("boom", 0) end), "failed").why, "check: boom")
	eq(errors()[1], "boom")
	E.DB = old()
	local s = Store:Open("DB", with(function(new, before)
		eq(text(before), text(old()))
		eq(new.b, 10)
		return true
	end))
	eq(s.readOnly, nil)
	eq(s.data.b, 10)
end)

it("check: one that writes in the tables it gets does not reach the file", function()
	local Store = store()
	local options = { schema = 2, steps = steps(), check = function(new, before) play(before) play(new) return false end }
	untouched(Store, old(), options, "failed", function(s) eq(text(s.data), text(old())) end)
	options.check = function(_, before) play(before) error("x", 0) end
	untouched(Store, old(), options, "failed")
	errors()
	env().DB = old()
	local expected = old()
	steps()[2](expected)
	expected.schema = 2
	-- one that ticks off what it compared: the result is not what it left
	options.check = function(new, before)
		eq(text(new), text(expected), "with the number")
		for k in pairs(before) do new[k] = nil end
		return true
	end
	local s = Store:Open("DB", options)
	eq(s.readOnly, nil)
	eq(relog(), text(expected))
end)

---------------------------------------------------------------------------------------------------------------------
-- 5. Data that is not to be touched
---------------------------------------------------------------------------------------------------------------------
it("Newer data has the same content after any session", function()
	local Store = store()
	for _, n in ipairs({ 4, 99, 1e300 }) do
		local saved = old()
		saved.schema, saved.window.deep, saved.setAside = n, "FUTURE", { { path = "a", value = { 1 } }, extra = "form of the future" }
		local s = untouched(Store, saved, { schema = 3, steps = steps(), check = function() error("no") end }, "newer", function(st)
			eq(text(st.data), text(saved), "all of it can be read")
		end)
		eq(s.found, n)
		eq(s.why, nil)
	end
end)

it("Damaged and failed data have the same content after any session", function()
	local Store = store()
	local saved = old()
	saved.schema = "2"
	untouched(Store, saved, { schema = 3, steps = steps() }, "damaged")
	untouched(Store, old(), { schema = 3, steps = { [2] = play } }, "failed")
end)

it("Any data, any step that fails at any moment: the file is the same", function()
	local Store, E = store(), env()
	E.geterrorhandler = function() return function() end end
	local seed = 20261227
	local function rnd(n) seed = (seed * 16807) % 2147483647 return seed % n + 1 end
	local function any(level)
		local kind = rnd(level > 3 and 6 or 9)
		if kind == 1 then return rnd(2) == 1 elseif kind == 2 then return rnd(1000) / 8 elseif kind == 3 then return "t" .. rnd(99)
		elseif kind == 4 then return 1 / 0 elseif kind == 5 then return "" elseif kind == 6 then return -rnd(50) end
		local t = {}
		for i = 1, rnd(6) do
			local k = rnd(5)
			k = k == 1 and i or k == 2 and "k" .. rnd(20) or k == 3 and rnd(20) + 0.5 or k == 4 and (rnd(2) == 1) or "a.b" .. i
			t[k] = any(level + 1)
		end
		return t
	end
	local function harm(t, left)      -- changes `left` places, then raises, or puts in what cannot be saved
		local function one()
			local all = {}
			for x in next, tables(t) do all[#all + 1] = x end
			table.sort(all, function(a, b) return text(a) < text(b) end)
			return all[rnd(#all)]
		end
		for _ = 1, left do
			local x = one()
			local k = next(x)
			if k ~= nil and rnd(2) == 1 then x[k] = nil else x["new" .. rnd(9)] = any(3) end
		end
		if rnd(2) == 1 then error("stopped") end
		one().bad = print
	end
	local failed = 0
	for i = 1, 400 do
		local saved = any(0)
		if realType(saved) ~= "table" then saved = { x = saved } end
		saved.schema = ({ 1, 2, 9, "x", -1 })[rnd(5)]
		E.DB = saved
		local before = text(saved)
		local s = Store:Open("DB", { schema = 3, steps = { [2] = function(d) harm(d, rnd(3)) end, [3] = function(d) harm(d, rnd(5)) end } })
		if s.readOnly == "failed" then failed = failed + 1 end
		eq(s.readOnly ~= nil, true, i)
		eq(text(E.DB), before, i)
		eq(text(s.data), before, i)
		s:Fill(realType(any(0)) == "table" and { a = any(1), k1 = any(1), k2 = {} } or {})
		play(s.data)
		eq(relog(), before, i)
	end
	eq(failed > 100, true, failed)
end)

---------------------------------------------------------------------------------------------------------------------
-- 6. The number
---------------------------------------------------------------------------------------------------------------------
it("The number: missing, and every kind of damaged one", function()
	local Store, E = store(), env()
	local list = { function(d) d.one = true end, function(d) d.two = true end }
	E.DB = { x = 1 }
	local s = Store:Open("DB", { schema = 2, steps = list })
	eq(text(E.DB), text({ schema = 2, x = 1, one = true, two = true }), "none counts as 0")
	eq(s.found, nil)
	eq(#s.problems, 0)
	E.DB = { x = 1 }
	s = Store:Open("DB", { schema = 2, steps = list, unnumbered = 1 })
	eq(text(E.DB), text({ schema = 2, x = 1, two = true }))
	E.DB = { x = 1 }
	s = Store:Open("DB", { schema = 2, unnumbered = 2 })
	eq(text(E.DB), text({ schema = 2, x = 1 }), "today's data that never had one")
	eq(s.readOnly, nil)
	for _, bad in ipairs({ "3", "x", -1, 2.5, 0 / 0, 1 / 0, -1 / 0, true, {}, "2", false }) do
		s = untouched(Store, { schema = bad, x = 1 }, { schema = 2, steps = list }, "damaged")
		eq(s.found, nil)
		E.DB = { schema = bad, x = 1 }
		s = Store:Open("DB", { schema = 2, steps = list, unnumbered = 0 })
		eq(s.readOnly, nil)
		eq(kinds(s), "number:schema")
		local kept = realType(bad) == "number" and (bad ~= bad or bad * 0 ~= 0) and tostring(bad) or bad
		eq(text(E.DB), text({ schema = 2, x = 1, one = true, two = true, setAside = { { path = "schema", value = kept } } }), text(bad))
	end
end)

it("The number stays after a reset that empties the data, and Fill never writes another one", function()
	local Store, E = store(), env()
	for _, field in ipairs({ "schema", "global.schema" }) do
		local runs = 0
		local options = { schema = 2, field = field, steps = { [2] = function(d) runs = runs + 1 d.scale = d.scale * 100 end } }
		-- defaults that hold the number, today's or an old one, do not count
		local defaults = { scale = 100, schema = field == "schema" and 1 or nil, global = field ~= "schema" and { schema = 1, x = 1 } or nil }
		E.DB = field == "schema" and { schema = 1, scale = 1 } or { global = { schema = 1 }, scale = 1 }
		local s = Store:Open("DB", options)
		for _ = 1, 3 do
			wipe(s.data)
			s:Fill(defaults)
			s.data.scale = 130
			local saved = relog()
			s = Store:Open("DB", options)
			eq(s.found, 2, field)
			eq(s.data.scale, 130)
			eq(text(E.DB), saved)
		end
		eq(runs, 1)
	end
	-- a default that would take the place of the number is the author's mistake, whatever the file holds
	for _, case in ipairs({ { "version", { version = "1.4.0", v = 5 } }, { "global.schema", { global = { schema = "v2" } } }, { "global.schema", { global = 5 } }, { "schema", { schema = {} } } }) do
		E.DB = nil
		local s = Store:Open("DB", { schema = 1, field = case[1] })
		local before = text(E.DB)
		local ok, err = pcall(function() s:Fill(case[2]) end)
		eq(ok, false)
		eq(err:find("test_store.lua", 1, true) ~= nil and err:find(case[1], 1, true) ~= nil, true, err)
		eq(text(E.DB), before)
	end
end)

it("The number in a step and in a copy is the one that was loaded, also after Fill", function()
	local Store, E = store(), env()
	local seen = {}
	E.DB = { schema = 1, a = 1 }
	Store:Open("DB", { schema = 3, steps = {
		[2] = function(d, s) s:Fill({ schema = 3, b = 2 }) seen[1] = d.schema end,
		[3] = function(d) seen[2] = d.schema end,
	} })
	eq(text(seen), text({ 1, 1 }))
	eq(text(E.DB), text({ schema = 3, a = 1, b = 2 }))
	-- newer, and damaged: nothing is mended and nothing more is noted, as nothing will be saved
	for _, number in ipairs({ 9, "x" }) do
		E.DB = { schema = number }
		local s = Store:Open("DB", { schema = 3 })
		local noted = #s.problems
		s:Fill({ schema = 3, b = 2 })
		eq(text(s.data), text({ schema = number, b = 2 }))
		eq(#s.problems, noted)
	end
end)

it("setAside: the whole data goes in without the list, whatever the list holds", function()
	local Store, E = store(), env()
	E.DB = { schema = 1, a = 1, setAside = { { path = "x", value = math.huge } } }
	local s = Store:Open("DB", { schema = 1 })
	s:SetAside("all", s.data)
	eq(text(s.data.setAside[2]), text({ path = "all", value = { schema = 1, a = 1 } }))
end)

it("Steps: one that changes the fields of the store does not change what is written", function()
	local Store, E = store(), env()
	E.DB = { schema = 0, n = 0 }
	local s = Store:Open("DB", { schema = 2, steps = { function(d, st) st.schema = 1 d.n = d.n + 1 end, function(d, st) st.readOnly = "newer" d.n = d.n + 1 end } })
	eq(text(E.DB), text({ schema = 2, n = 2 }))
	eq(s.schema, 2)
	eq(s.readOnly, nil)
	eq(s.data, E.DB)
end)

---------------------------------------------------------------------------------------------------------------------
-- 7. Fill
---------------------------------------------------------------------------------------------------------------------
local function opened(Store, data)
	data.schema = 1
	env().DB = data
	return Store:Open("DB", { schema = 1 })
end

it("Fill: each type against each other", function()
	local Store = store()
	local values = { "text", 5, true, { k = 1 }, "" , 0, false, {} }
	for _, v in ipairs(values) do
		for _, default in ipairs(values) do
			local s = opened(Store, { v = v })
			local before = text(v)
			s:Fill({ v = default })
			if type(v) == type(default) then
				if type(v) == "table" and default.k then eq(s.data.v.k, 1) else eq(text(s.data.v), before) end
				eq(s.data.setAside, nil)
				eq(#s.problems, 0)
			else
				eq(text(s.data.v), text(default))
				eq(text(s.data.setAside), text({ { path = "v", value = v } }))
				eq(kinds(s), "type:v")
			end
		end
	end
	for _, bad in ipairs({ 0 / 0, 1 / 0, -1 / 0 }) do
		local s = opened(Store, { v = bad })
		s:Fill({ v = 4 })
		eq(s.data.v, 4)
		eq(text(s.data.setAside), text({ { path = "v", value = tostring(bad) } }))
	end
end)

it("Fill: an infinite default is not taken for a wrong value", function()
	local s = opened(store(), {})
	s:Fill({ v = 1 / 0 })
	s:Fill({ v = 1 / 0 })
	eq(#s.problems, 0)
	eq(s.data.v, 1 / 0)
end)

it("Fill: what is there stays, at every level, and the defaults are never shared", function()
	local Store = store()
	local DEFAULTS = { a = 1, on = true, window = { x = 1, size = { w = 5, h = 6 } }, list = { 1, 2, 3 }, map = {}, [5] = "five" }
	local before = text(DEFAULTS)
	local s = opened(Store, { a = 2, on = false, unknown = 1, window = { x = 9, mine = "m", size = { h = 7, odd = {} } }, list = { 3 } })
	s:Fill(DEFAULTS)
	eq(text(s.data), text({ schema = 1, a = 2, on = false, unknown = 1, window = { x = 9, mine = "m", size = { h = 7, w = 5, odd = {} } },
		list = { 3 }, map = {}, [5] = "five" }))
	eq(shares(s.data, DEFAULTS), false)
	local once = text(s.data)
	s:Fill(DEFAULTS)
	eq(text(s.data), once, "twice is as once")
	eq(#s.problems, 0)
	local other = opened(Store, {})
	other:Fill(DEFAULTS)
	eq(shares(s.data, other.data), false)
	eq(shares(other.data, DEFAULTS), false)
	play(other.data)
	eq(text(DEFAULTS), before)
end)

it("Fill: a list is given whole or not at all", function()
	local Store = store()
	local s = opened(Store, { short = { "a" }, empty = {}, inside = { list = {} } })
	s:Fill({ short = { "a", "b" }, empty = { 1 }, new = { 1, 2 }, inside = { list = { 1 }, more = { 2 } } })
	eq(text(s.data), text({ schema = 1, short = { "a" }, empty = {}, new = { 1, 2 }, inside = { list = {}, more = { 2 } } }))
end)

---------------------------------------------------------------------------------------------------------------------
-- 8. setAside
---------------------------------------------------------------------------------------------------------------------
it("setAside: ten are kept, the oldest goes out", function()
	local Store = store()
	local s = opened(Store, {})
	for i = 1, 10 do s:SetAside("p" .. i, i) end
	eq(#s.data.setAside, 10)
	eq(#s.problems, 0)
	s:SetAside("p11", 11)
	eq(#s.data.setAside, 10)
	eq(s.data.setAside[1].path, "p2")
	eq(s.data.setAside[10].value, 11)
	eq(kinds(s), "dropped:p1")
end)

it("setAside: nil is not kept, and what cannot be saved is kept as its type", function()
	local secret = secrets()
	local Store = store()
	local s = opened(Store, {})
	s:SetAside("x", nil)
	eq(s.data.setAside, nil)
	local loop = { a = 1 }
	loop.loop = loop
	local mixed = { ok = 1, fn = print, secret = secret("number"), [print] = 2, deep = { newproxy() } }
	s:SetAside("f", print)
	s:SetAside("s", secret("string"))
	s:SetAside("t", secret("table"))
	s:SetAside("loop", loop)
	s:SetAside("mixed", mixed)
	s:SetAside("numbers", { 1 / 0, { 0 / 0 } })
	eq(text(s.data.setAside), text({ { path = "f", value = "function" }, { path = "s", value = "string" }, { path = "t", value = "table" },
		{ path = "loop", value = { a = 1, loop = "table" } },
		{ path = "mixed", value = { ok = 1, fn = "function", secret = "number", deep = { "userdata" } } },
		{ path = "numbers", value = { tostring(1 / 0), { tostring(0 / 0) } } } }))
	-- a secret in the data, where a default is
	s = opened(Store, { v = secret("number"), w = secret("string") })
	s:Fill({ v = 1, w = 2 })
	eq(s.data.v, 1)
	eq(s.data.w, 2)
	eq(count(s.data.setAside), 2)
end)

it("setAside: the value is the data's own: emptying the table afterwards does not lose it", function()
	local Store = store()
	local s = opened(Store, { friends = { "Ann", "Bea" } })
	local friends = s.data.friends
	s:SetAside("friends", friends)
	wipe(friends)
	eq(text(s.data.setAside), text({ { path = "friends", value = { "Ann", "Bea" } } }))
end)

it("setAside: something else under that name is kept too", function()
	local Store = store()
	for _, other in ipairs({ "text", 5, false, { a = 1 }, { 1, 2 }, { { path = "x" }, { 1 } }, { [2] = { path = "x" } },
		{ { path = "x", value = 1 }, extra = true }, { { path = 5 } } }) do
		local s = opened(Store, { setAside = clone(other) })
		s:SetAside("p", 1)
		eq(text(s.data.setAside), text({ { path = "setAside", value = other }, { path = "p", value = 1 } }), text(other))
		relog()
		s = Store:Open("DB", { schema = 1 })
		s:SetAside("q", 2)
		eq(#s.data.setAside, 3)
	end
	-- not looked at when nothing is set aside
	local s = opened(Store, { setAside = "text" })
	s:Fill({ a = 1 })
	eq(s.data.setAside, "text")
	s = opened(Store, { setAside = {} })
	s:SetAside("p", 1)
	eq(#s.data.setAside, 1)
end)

it("setAside: the file does not grow at every login", function()
	local Store, E = store(), env()
	local function large(i) local t = {} for n = 1, 200 do t["k" .. n] = { i, ("x"):rep(20) } end return t end
	-- ten large values of the wrong type
	local data, defaults = { schema = 1 }, {}
	for i = 1, 10 do data["v" .. i], defaults["v" .. i] = large(i), true end
	E.DB = data
	local size = #text(data)
	local first
	for login = 1, 20 do
		local s = Store:Open("DB", { schema = 1 })
		s:Fill(defaults)
		eq(#s.problems, login == 1 and 10 or 0)
		first = first or relog()
		eq(relog(), first, "login " .. login)
	end
	eq(#first < size + 1000, true, "moved, not copied")
	-- an addon that writes the wrong type again in every session: the same value is kept once
	E.DB = { schema = 1 }
	local sizes = {}
	for login = 1, 20 do
		local s = Store:Open("DB", { schema = 1 })
		s.data.v = large(1)
		s:Fill({ v = true })
		sizes[login] = #relog()
	end
	eq(sizes[20], sizes[1])
	-- two versions that do not agree, one after the other: what the player had is not pushed out
	E.DB = { schema = 1, v = { "of the player" } }
	for _ = 1, 20 do
		Store:Open("DB", { schema = 1 }):Fill({ v = true })
		relog()
		Store:Open("DB", { schema = 1 }):Fill({ v = {} })
		relog()
	end
	eq(text(E.DB.setAside[1]), text({ path = "v", value = { "of the player" } }))
	eq(#E.DB.setAside, 3)
	-- the whole data, as it is or copied by the addon: without the list, which is already there
	for _, how in ipairs({ function(d) return d end, clone }) do
		E.DB = { schema = 1, v = { 1 }, setAside = { { path = "old", value = "x" } } }
		for login = 1, 15 do
			local s = Store:Open("DB", { schema = 1 })
			s:SetAside("before", how(s.data))
			sizes[login] = #relog()
		end
		eq(text(E.DB.setAside), text({ { path = "old", value = "x" }, { path = "before", value = { schema = 1, v = { 1 } } } }))
		eq(sizes[15], sizes[1])
	end
	-- a different one every time: ten, and no more
	E.DB = { schema = 1 }
	for login = 1, 30 do
		local s = Store:Open("DB", { schema = 1 })
		s.data.v = large(100 + login)
		s:Fill({ v = true })
		sizes[login] = #relog()
	end
	eq(#E.DB.setAside, 10)
	eq(sizes[30], sizes[10])
end)

it("problems: at most 50, in words that hold no value", function()
	local Store = store()
	local data, defaults = {}, {}
	for i = 1, 60 do data["v" .. i], defaults["v" .. i] = "SECRET" .. i, i end
	local s = opened(Store, data)
	s:Fill(defaults)
	eq(#s.problems, 50)
	for _, p in ipairs(s.problems) do
		eq(p.message:find("SECRET", 1, true), nil)
		eq(p.kind == "type" or p.kind == "dropped", true)
		eq(type(p.path), "string")
	end
	eq(#s.data.setAside, 10)
	for i = 1, 60 do eq(s.data["v" .. i], i) end
end)

---------------------------------------------------------------------------------------------------------------------
-- 9. Parts
---------------------------------------------------------------------------------------------------------------------
local function part(Store, outer, extra)
	local options = { within = outer, schema = 2, field = "version", steps = { function() end, function(d) d.moved = true end } }
	for k, v in pairs(extra or {}) do options[k] = v end
	return Store:Open("people", options)
end

it("Parts: a newer part inside data that can be written is left alone, all the rest is saved", function()
	local Store, E = store(), env()
	local people = { version = 7, future = { 1 } }
	E.DB = { schema = 1, people = people, other = 1 }
	local before = text(people)
	local outer = Store:Open("DB", { schema = 1 })
	local s = part(Store, outer)
	eq(s.readOnly, "newer")
	eq(outer.readOnly, nil)
	eq(s.found, 7)
	outer:Fill({ other = 2, new = 3, people = { version = 2, list = {}, future = "text" } })
	s:Fill({ list = {}, future = "text" })
	s:SetAside("x", 1)
	play(s.data)
	outer.data.other = 9
	eq(text(E.DB), text({ schema = 1, other = 9, new = 3, people = { version = 7, future = { 1 } } }))
	eq(E.DB.people, people)
	eq(text(people), before)
end)

it("Parts: a part goes up by itself, in the same table", function()
	local Store, E = store(), env()
	local people = { version = 1 }
	E.DB = { schema = 1, people = people }
	local s = part(Store, Store:Open("DB", { schema = 1 }))
	eq(s.readOnly, nil)
	eq(s.data, people)
	eq(text(E.DB), text({ schema = 1, people = { version = 2, moved = true } }))
	-- a part that is not there, one that fails, one that is no table
	E.DB = { schema = 1 }
	s = part(Store, Store:Open("DB", { schema = 1 }))
	eq(s.fresh, true)
	eq(text(E.DB), text({ schema = 1, people = { version = 2 } }))
	E.DB = { schema = 1, people = { version = 1 } }
	s = part(Store, Store:Open("DB", { schema = 1 }), { steps = {} })
	eq(s.readOnly, "failed")
	play(s.data)
	eq(text(E.DB), text({ schema = 1, people = { version = 1 } }))
	E.DB = { schema = 1, people = "text" }
	local outer = Store:Open("DB", { schema = 1 })
	s = part(Store, outer)
	eq(s.readOnly, "damaged")
	outer:Fill({ people = {} })
	eq(text(E.DB), text({ schema = 1, people = "text" }))
end)

it("Parts: inside data that is read-only everything stays in the copy", function()
	local Store, E = store(), env()
	for _, case in ipairs({ { 9, 1, "newer" }, { 9, 2, "newer" }, { 9, 7, "newer" }, { 9, nil, "newer" }, { "x", 1, "damaged" }, { "x", 7, "newer" }, { 0, 2, "failed" } }) do
		E.DB = { schema = case[1], people = case[2] and { version = case[2], list = { 1 } } }
		local before = text(E.DB)
		local outer = Store:Open("DB", { schema = 1 })
		local s = part(Store, outer)
		eq(s.readOnly, case[3], text(case))
		if case[3] == "failed" then eq(s.why, outer.why) end
		if case[2] == 1 then eq(s.data.moved, true, "it has today's shape for this session") end
		outer:Fill({ people = { x = 1 }, y = 2 })
		s:Fill({ list = {}, z = 1 })
		play(s.data)
		play(outer.data)
		eq(relog(), before)
	end
	-- the addon is too old for the outer data: that is the reason, also when a step of the part fails on it
	E.DB = { schema = 9, people = { version = 1 } }
	eq(part(Store, Store:Open("DB", { schema = 1 }), { steps = {} }).readOnly, "newer")
end)

it("Parts: filled before it is opened, a part raises in the caller's line and nothing is written in it", function()
	local Store, E = store(), env()
	E.DB = { schema = 1 }
	local outer = Store:Open("DB", { schema = 1 })
	outer:Fill({ people = { version = 2 } })
	local ok, err = pcall(function() part(Store, outer) end)
	eq(ok, false)
	eq(err:find("before Fill", 1, true) ~= nil, true, err)
	-- opened first, it can be opened again after
	E.DB = { schema = 1 }
	outer = Store:Open("DB", { schema = 1 })
	part(Store, outer)
	outer:Fill({ people = { version = 5, x = 1 } })
	eq(text(E.DB), text({ schema = 1, people = { version = 2 } }))
	eq(part(Store, outer).readOnly, nil)
	-- a part inside a part
	local inner = Store:Open("inner", { within = part(Store, outer), schema = 1 })
	inner.data.x = 1
	eq(text(E.DB), text({ schema = 1, people = { version = 2, inner = { schema = 1, x = 1 } } }))
end)

it("Parts: not inside a step, whose data is a copy; and a Fill in a step does not stop a part later", function()
	local Store, E = store(), env()
	E.DB = { schema = 1, people = { version = 2, n = 1 } }
	local before = text(E.DB)
	local s = Store:Open("DB", { schema = 2, steps = { [2] = function(_, st) part(Store, st).data.n = 5 end } })
	eq(s.readOnly, "failed")
	eq(s.why:find("inside a step", 1, true) ~= nil, true, s.why)
	eq(#errors(), 1)
	eq(relog(), before)
	for _, fails in ipairs({ true, false }) do
		s = Store:Open("DB", { schema = 2, steps = { [2] = function(_, st) st:Fill({ people = { x = 1 } }) if fails then error("x", 0) end end } })
		eq(s.readOnly, fails and "failed" or nil)
		eq(part(Store, s).readOnly, s.readOnly)
	end
	errors()
	eq(text(E.DB), text({ schema = 2, people = { version = 2, n = 1, x = 1 } }))
end)

---------------------------------------------------------------------------------------------------------------------
-- 10. AceDB, the real one
---------------------------------------------------------------------------------------------------------------------
local ACE = { global = { guilds = {} }, profile = { rollSeconds = 30, theme = "dark" } }

local function withAce(options)
	local E = env()
	E.UnitName, E.GetRealmName = function() return "Ann" end, function() return "Hill" end
	E.UnitClass, E.UnitRace = function() return "Mage", "MAGE" end, function() return "Human", "Human" end
	E.UnitFactionGroup, E.GetLocale, E.GetCurrentRegion = function() return "Alliance" end, function() return "enUS" end, function() return 1 end
	if not LibStub("AceDB-3.0", true) then
		load("ace3/CallbackHandler-1.0/CallbackHandler-1.0.lua")
		load("ace3/AceDB-3.0/AceDB-3.0.lua")
	end
	local s = LibStub("AzerothLib-Store-1.0"):Open("DB", options)
	return s, LibStub("AceDB-3.0"):New(s.data, clone(ACE), true)
end

local ACE_OPTIONS = { schema = 2, field = "global.schema", steps = {
	function(d) d.global = d.global or {} end,
	function(d) for _, p in pairs(d.profiles or {}) do p.old = nil end end,
} }

it("AceDB: it changes newer data by itself, and not when it gets the copy", function()
	store()
	local function newer() return { global = { schema = 9, guilds = {} }, profileKeys = { ["Bea - Hill"] = "Default" },
		profiles = { Default = { rollSeconds = 30, newThing = "x" }, Empty = {} } } end
	local E = env()
	local before = text(newer())
	E.DB = newer()
	local s, db = withAce(ACE_OPTIONS)
	eq(s.readOnly, "newer")
	eq(db.profile.rollSeconds, 30)
	db.profile.theme, db.global.guilds.x = "light", { 1 }
	db:SetProfile("Other")
	Client.fire("PLAYER_LOGOUT")
	eq(relog(), before)
	-- the control: AceDB alone, where the addon only reads, takes the player's choice out
	E.DB = newer()
	eq(LibStub("AceDB-3.0"):New("DB", clone(ACE), true).profile.rollSeconds, 30)
	Client.fire("PLAYER_LOGOUT")
	eq(E.DB.profiles.Default.rollSeconds, nil)
	eq(text(E.DB) ~= before, true)
end)

it("AceDB: failed and damaged data, data of today, older data and nothing saved", function()
	store()
	local E = env()
	for _, number in ipairs({ 0, "x" }) do
		E.DB = { global = { schema = number }, profiles = { Default = { rollSeconds = 30 } }, profileKeys = {} }
		local before = text(E.DB)
		local s = withAce({ schema = 2, field = "global.schema" })
		eq(s.readOnly, number == 0 and "failed" or "damaged")
		Client.fire("PLAYER_LOGOUT")
		eq(relog(), before)
	end
	E.DB = nil
	local s, db = withAce(ACE_OPTIONS)
	eq(s.fresh, true)
	db.profile.rollSeconds = 45
	Client.fire("PLAYER_LOGOUT")
	relog()
	eq(E.DB.global.schema, 2, "the number stays in the file")
	s, db = withAce(ACE_OPTIONS)
	eq(s.found, 2)
	eq(s.readOnly, nil)
	eq(db.profile.rollSeconds, 45)
	Client.fire("PLAYER_LOGOUT")
	relog()
	-- ResetDB takes the number out with all the rest: the addon writes it again
	s, db = withAce(ACE_OPTIONS)
	db:ResetDB("Default")
	eq(s.data.global and s.data.global.schema, nil)
	db.global.schema, db.profile.rollSeconds = s.schema, 45
	Client.fire("PLAYER_LOGOUT")
	relog()
	eq(withAce(ACE_OPTIONS).found, 2)
	Client.fire("PLAYER_LOGOUT")
	relog()
	E.DB.global.schema, E.DB.profiles.Default.old = 1, "x"
	s, db = withAce(ACE_OPTIONS)
	eq(s.found, 1)
	eq(db.profile.old, nil)
	eq(db.profile.rollSeconds, 45)
	Client.fire("PLAYER_LOGOUT")
	relog()
	eq(E.DB.global.schema, 2)
end)

---------------------------------------------------------------------------------------------------------------------
-- 11. Wrong arguments, odd values
---------------------------------------------------------------------------------------------------------------------
it("Wrong arguments raise in the caller's line and touch nothing", function()
	local Store, E = store(), env()
	E.DB, E.fn, E.ud = old(), print, newproxy()
	local before = text(E.DB)
	local outer = Store:Open("DB", { schema = 1 })
	local function refused(fn, what)
		local ok, err = pcall(fn)
		eq(ok, false, what)
		eq(tostring(err):find("test_store.lua", 1, true) ~= nil, true, tostring(err))
		eq(tostring(err):find("AzerothLib-Store-1.0: ", 1, true) ~= nil, true, tostring(err))
	end
	for _, name in ipairs({ "", 5, false, {} }) do refused(function() Store:Open(name, { schema = 1 }) end, text(name)) end
	refused(function() Store:Open(nil, { schema = 1 }) end)
	refused(function() Store.Open("DB", { schema = 1 }) end, "a dot")
	refused(function() Store:Open("DB") end)
	refused(function() Store:Open("DB", 5) end)
	for _, options in ipairs({ {}, { schema = 0 }, { schema = -1 }, { schema = 1.5 }, { schema = "1" }, { schema = 0 / 0 }, { schema = 1 / 0 },
		{ schema = 1, steps = print }, { schema = 1, field = 5 }, { schema = 1, field = "" }, { schema = 1, field = "a..b" }, { schema = 1, field = ".a" },
		{ schema = 1, field = "a." }, { schema = 1, unnumbered = -1 }, { schema = 1, unnumbered = "0" }, { schema = 1, unnumbered = 2 },
		{ schema = 1, check = true }, { schema = 1, within = {} }, { schema = 1, within = "DB" }, { schema = 1, within = E.DB } }) do
		refused(function() Store:Open("DB", options) end, text(options))
	end
	refused(function() Store:Open("fn", { schema = 1 }) end, "a function is no saved variable")
	refused(function() Store:Open("ud", { schema = 1 }) end)
	eq(E.fn, print)
	refused(function() Store:Open("setAside", { schema = 1, within = outer }) end)
	refused(function() Store:Open("schema", { schema = 1, within = outer }) end, "the name of the outer number")
	refused(function() Store:Open("DB", { schema = 1, field = "setAside" }) end)
	refused(function() Store:Open("DB", { schema = 1, field = "setAside.schema" }) end)
	for _, defaults in ipairs({ 5, "x", false, { f = print }, { a = { [{}] = 1 } }, { setAside = {} } }) do
		refused(function() outer:Fill(defaults) end, text(defaults))
	end
	refused(function() outer:Fill() end)
	for _, path in ipairs({ 5, false, {} }) do refused(function() outer:SetAside(path, 1) end) end
	refused(function() outer:SetAside(nil, 1) end)
	eq(text(E.DB), before)
end)

it("Nothing in a file raises: an odd value in every place", function()
	local Store, E = store(), env()
	local odd = { "", "x", 0, -1, 0 / 0, 1 / 0, true, false, {}, { 1 }, { { { {} } } }, { [true] = { [0.5] = "x" } }, ("y"):rep(5000) }
	local function shape() return { schema = 1, global = { schema = 1, x = { 1 } }, list = { 1, 2 }, window = { size = { w = 1 } }, setAside = { { path = "a", value = 1 } },
		people = { version = 1, list = {} } } end
	local places = { { "schema" }, { "global" }, { "global", "schema" }, { "global", "x" }, { "list" }, { "list", 1 }, { "window" }, { "window", "size" }, { "window", "size", "w" },
		{ "setAside" }, { "setAside", 1 }, { "setAside", 1, "path" }, { "people" }, { "people", "version" }, { "people", "list" }, { "unknown" }, { true }, { 5.5 } }
	for _, place in ipairs(places) do
		for _, value in ipairs(odd) do
			for _, field in ipairs({ "schema", "global.schema" }) do
				for _, unnumbered in ipairs({ 0, false }) do
					local data = shape()
					local at = data
					for i = 1, #place - 1 do at = at[place[i]] end
					at[place[#place]] = clone(value)
					E.DB = data
					local before = text(data)
					local s = Store:Open("DB", { schema = 2, field = field, unnumbered = unnumbered or nil, steps = { function() end, function() end } })
					local p = part(Store, s, { unnumbered = unnumbered or nil })
					p:Fill({ list = {}, x = 1 })
					s:Fill({ list = { 1 }, window = { size = { w = 1, h = 2 } }, global = { x = {} }, unknown = 5 })
					s:SetAside("odd", clone(value))
					if s.readOnly then eq(text(E.DB), before) end
					relog()
				end
			end
		end
	end
end)

it("Large and deep data comes through", function()
	local Store, E = store(), env()
	local data, t = { schema = 1 }, nil
	t = data
	for _ = 1, 150 do t.deep = { x = 1 } t = t.deep end      -- the client reads no file with more than about 200 levels
	for i = 1, 5000 do data["r" .. i] = { i, tostring(i), { i } } end
	E.DB = data
	local expected = clone(data)
	expected.schema, expected.new = 2, true
	local s = Store:Open("DB", { schema = 2, steps = { [2] = function(d) d.new = true end } })
	eq(s.readOnly, nil)
	eq(text(E.DB), text(expected))
end)

---------------------------------------------------------------------------------------------------------------------
-- 12. A newer MINOR
---------------------------------------------------------------------------------------------------------------------
it("A newer MINOR goes on with open stores", function()
	local Store, E = store(), env()
	E.DB, E.NEW = { schema = 1, a = 1 }, { schema = 9, a = "future" }
	local before = text(E.NEW)
	local mine, newer = Store:Open("DB", { schema = 1 }), Store:Open("NEW", { schema = 1 })
	local data, copy, fill = mine.data, newer.data, mine.Fill
	local called = 0
	load(FILE, 99)
	eq(LibStub("AzerothLib-Store-1.0"), Store)
	eq(select(2, LibStub("AzerothLib-Store-1.0")), 99)
	eq(mine.Fill ~= fill, true, "the newer code")
	eq(mine.data, data)
	eq(newer.data, copy)
	eq(newer.readOnly, "newer")
	for _, s in ipairs({ mine, newer }) do
		s:Fill({ a = true, b = { 1 } })
		s:SetAside("x", 1)
		fill(s, { c = 1 })
		called = called + 1
	end
	eq(called, 2)
	eq(text(E.DB), text({ schema = 1, a = true, b = { 1 }, c = 1, setAside = { { path = "a", value = 1 }, { path = "x", value = 1 } } }))
	eq(text(E.NEW), before)
	-- a part inside a store of the older copy
	local s = part(Store, mine)
	eq(s.readOnly, nil)
	eq(E.DB.people, s.data)
	load(FILE, 1)
	eq(select(2, LibStub("AzerothLib-Store-1.0")), 99, "an older one changes nothing")
end)

it("The module registers nothing: no frame, no timer, no hook", function()
	local frames, timers = #Client.frames, #Client.timers
	local Store = store()
	opened(Store, { a = 1 }):Fill({ a = 2 })
	eq(#Client.frames, frames)
	eq(#Client.timers, timers)
end)

---------------------------------------------------------------------------------------------------------------------
-- The example of the ADR
---------------------------------------------------------------------------------------------------------------------
it("The example of ADR 0010 does what it says", function()
	store()
	local E = env()
	local code = readFile("docs/adr/0010-saved-data-that-survives-the-versions-of-its-addon.md"):match("\n## Example\n\n```lua\n(.-)```")
	local function login(saved)
		E.MyAddonDB = saved
		Client.frames = {}
		local said = {}
		E.print = function(line) said[#said + 1] = line end
		setfenv(assert(loadstring(code)), E)()
		for _, event in ipairs({ "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "PLAYER_ENTERING_WORLD" }) do Client.fire(event, "MyAddon") end
		return text(E.MyAddonDB), table.concat(said, "|")
	end
	local full = { schema = 2, sound = true, volume = 5, window = { shown = true } }
	eq(login(nil), text(full))
	full.sound, full.mine = false, 3
	eq(login({ schema = 1, sound = "off", mine = 3 }), text(full))
	full.sound, full.mine, full.setAside = true, nil, { { path = "sound", value = 7 } }
	eq(login({ schema = 1, sound = 7 }), text(full))
	local file, said = login({ schema = 3, sound = "loud" })
	eq(file, text({ schema = 3, sound = "loud" }))
	eq(said, "MyAddon: these settings come from a newer version. Update it: changes are not saved.")
	file, said = login({ schema = "x", sound = "on" })
	eq(file, text({ schema = "x", sound = "on" }))
	eq(said:find("Please report it", 1, true) ~= nil, true)
end)
