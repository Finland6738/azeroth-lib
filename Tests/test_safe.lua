local FILE = "AzerothLib-Safe-1.0/AzerothLib-Safe-1.0.lua"
local realType = type      -- the file is read before any test: `type` of a client may be a fake one

local function env() return getfenv(LibStub.GetLibrary) end

---------------------------------------------------------------------------------------------------------------------
-- The fake client
---------------------------------------------------------------------------------------------------------------------
-- Secret values as docs/adr/0006 tells them: comparing two of them, joining, indexing, calling, measuring and calculating
-- raise, and type() gives the hidden type. Lua cannot stop `==` with a text or nil, nor a userdata used as a key: for
-- these the tests look at what comes out. WoW Forever does not raise for `== nil` either, and raises for a secret string
-- compared with a text (docs/adr/0006).
-- client.secret(type)      a new secret value that says it is of that type
-- client.isHidden(v)       true for a secret
-- client.lock(t)           canaccesstable(t) answers false
-- client.breakAfter(t, n)  going through t raises after n entries
local function newSecrets()
	local E = env()
	local hidden, locked, broken = setmetatable({}, { __mode = "k" }), {}, {}
	local function refuse() error("attempt to use a secret value", 2) end
	local meta = {}
	for _, name in ipairs({ "__eq", "__lt", "__le", "__concat", "__index", "__newindex", "__call", "__len", "__unm",
		"__add", "__sub", "__mul", "__div", "__mod", "__pow" }) do
		meta[name] = refuse
	end
	local client = {}
	function client.secret(kind)
		local value = newproxy(true)
		for name, fn in pairs(meta) do getmetatable(value)[name] = fn end
		hidden[value] = kind or "string"
		return value
	end
	function client.isHidden(v) return hidden[v] ~= nil end
	function client.lock(t) locked[t] = true return t end
	function client.breakAfter(t, n) broken[t] = n return t end

	E.type = function(v)
		if hidden[v] then return hidden[v] end
		return realType(v)
	end
	local realNext, position = next, {}
	E.next = function(t, key)
		if broken[t] then
			if key == nil then position[t] = 0 end
			if position[t] >= broken[t] then error("this table cannot be gone through", 0) end
			position[t] = position[t] + 1
		end
		return realNext(t, key)
	end
	client.checks = {
		issecretvalue = function(v) return hidden[v] ~= nil end,
		canaccessvalue = function(v) return hidden[v] == nil end,
		canaccesstable = function(t) return hidden[t] == nil and not locked[t] end,
	}
	for name, check in pairs(client.checks) do E[name] = check end
	return client
end

-- A client with secrets and the module loaded in it.
local function newSafe()
	local client = newSecrets()
	load(FILE)
	return LibStub("AzerothLib-Safe-1.0"), client
end

local function pack(...) return { n = select("#", ...), ... } end

local function blockedEvent(name, addon, event)
	Client.fire(event or "ADDON_ACTION_BLOCKED", addon or "Test", name)
end

local function same(actual, expected, note)
	eq(actual.n, expected.n, (note or "") .. " count")
	for i = 1, expected.n do
		-- rawequal: `==` of two secrets raises on this client
		eq(rawequal(actual[i], expected[i]), true, (note or "") .. " value " .. i)
	end
end

---------------------------------------------------------------------------------------------------------------------
-- 1. Find
---------------------------------------------------------------------------------------------------------------------
it("Find: one, two and three names, and what is there as it is", function()
	local Safe = newSafe()
	local E = env()
	local fn = function() end
	E.One, E.C_Two, E.C_Three, E.Flag = fn, { Fn = fn, Zero = 0 }, { Inner = { Fn = fn } }, false
	eq(Safe.Find("One"), fn)
	eq(Safe.Find("C_Two.Fn"), fn)
	eq(Safe.Find("C_Two.Zero"), 0)
	eq(Safe.Find("C_Two"), E.C_Two)
	eq(Safe.Find("C_Three.Inner.Fn"), fn)
	eq(Safe.Find("Flag"), false)
	eq(Safe.Find("C_Two..Fn."), fn, "empty parts are skipped")
end)

it("Find: nil for a missing part, a value that is not a table, an index that raises and a path without a name", function()
	local Safe = newSafe()
	local E = env()
	E.C_Two = { Fn = function() end, Number = 1, Text = "abc" }
	E.Angry = setmetatable({}, { __index = function() error("no", 0) end })
	for _, path in ipairs({ "Nobody", "Nobody.Fn", "C_Two.Nobody", "C_Two.Nobody.Fn", "C_Two.Fn.x", "C_Two.Number.x",
		"C_Two.Text.upper", "Angry.Fn", "Angry.Fn.more", "", ".", "..." }) do
		eq(Safe.Find(path), nil, path)
	end
	eq(Safe.Find(), nil)
	eq(Safe.Find(nil), nil)
	eq(Safe.Find(5), nil)
	eq(Safe.Find({}), nil)
	eq(Safe.Find(true), nil)
end)

it("Find: a secret path is not used, and a secret value or a table that cannot be read gives nil", function()
	local Safe, client = newSafe()
	local E = env()
	local used = false
	setmetatable(Safe.paths, { __index = function(_, key) used = used or client.isHidden(key) end })
	eq(Safe.Find(client.secret("string")), nil)
	eq(used, false, "a secret was used as a key")
	for path in pairs(Safe.paths) do eq(client.isHidden(path), false, "a secret was kept as a path") end
	E.Number = client.secret("number")
	E.Holder = { Fn = client.secret("function"), Table = client.secret("table") }
	E.Locked = client.lock({ Fn = function() end })
	E.SecretHolder = client.secret("table")
	eq(Safe.Find("Number"), nil)
	eq(Safe.Find("Holder.Fn"), nil)
	eq(Safe.Find("Holder.Table"), nil)
	eq(Safe.Find("Holder.Table.x"), nil)
	eq(Safe.Find("Locked"), nil)
	eq(Safe.Find("Locked.Fn"), nil)
	eq(Safe.Find("SecretHolder.Fn"), nil)
end)

it("Find: what appears, is replaced or goes away between two calls is seen", function()
	local Safe = newSafe()
	local E = env()
	local a, b = function() end, function() end
	eq(Safe.Find("C_Late.Fn"), nil)
	E.C_Late = { Fn = a }
	eq(Safe.Find("C_Late.Fn"), a)
	E.C_Late.Fn = b
	eq(Safe.Find("C_Late.Fn"), b)
	E.C_Late = nil
	eq(Safe.Find("C_Late.Fn"), nil)
end)

it("Find: 600 paths, of which 500 are remembered and the rest split each time", function()
	local Safe = newSafe()
	local E = env()
	E.C_Many = {}
	for i = 1, 600 do E.C_Many["f" .. i] = i end
	for _ = 1, 2 do
		for i = 1, 600 do eq(Safe.Find("C_Many.f" .. i), i) end
	end
	eq(Safe.pathCount, 500)
	local n = 0
	for _ in pairs(Safe.paths) do n = n + 1 end
	eq(n, 500)
end)

---------------------------------------------------------------------------------------------------------------------
-- 2. Call
---------------------------------------------------------------------------------------------------------------------
it("Call: each of the five states, by path and by function", function()
	local Safe, client = newSafe()
	local E = env()
	local secret = client.secret("string")
	local cases = {
		ok = function(a) return a + 1, "two" end,
		secret = function() return secret end,
		error = function() error("boom", 0) end,
		blocked = function() blockedEvent("Frame:Show()") end,
	}
	E.C_Cases = cases
	for _, what in ipairs({ "path", "function" }) do
		local function w(name) if what == "path" then return "C_Cases." .. name end return cases[name] end
		same(pack(Safe.Call(w("ok"), 1)), pack("ok", 2, "two"), what)
		same(pack(Safe.Call(w("secret"))), pack("secret", nil), what)
		same(pack(Safe.Call(w("error"))), pack("error", "boom"), what)
		same(pack(Safe.Call(w("blocked"))), pack("blocked", "Frame:Show()"), what)
	end
	same(pack(Safe.Call("C_Cases.nobody")), pack("missing"))
	same(pack(Safe.Call("Nobody.Fn", 1, 2)), pack("missing"))
	same(pack(Safe.Call()), pack("missing"))
end)

it("Call: what is not a path or a function is missing, and a secret is never called", function()
	local Safe, client = newSafe()
	local E = env()
	local called = 0
	local callable = setmetatable({}, { __call = function() called = called + 1 end })
	E.Callable = callable
	E.NotAFunction = 5
	for name, what in pairs({ number = 5, boolean = true, table = {}, callable = callable,
		text = client.secret("string"), fn = client.secret("function"), tbl = client.secret("table") }) do
		same(pack(Safe.Call(what)), pack("missing"), name)
	end
	same(pack(Safe.Call(nil)), pack("missing"), "nil")
	same(pack(Safe.Call("Callable")), pack("missing"))
	same(pack(Safe.Call("NotAFunction")), pack("missing"))
	eq(called, 0)
end)

it("Call: arguments keep nil in the middle and at the end, and secrets are passed on", function()
	local Safe, client = newSafe()
	local seen
	local function take(...) seen = pack(...) end
	Safe.Call(take, 1, nil, 3, nil, nil)
	same(seen, pack(1, nil, 3, nil, nil))
	Safe.Call(take)
	same(seen, pack())
	local secret = client.secret("string")
	Safe.Get(take, nil, secret)
	same(seen, pack(nil, secret))
end)

---------------------------------------------------------------------------------------------------------------------
-- 3. Results
---------------------------------------------------------------------------------------------------------------------
-- checks Call and Get of a function that returns the n values of `list`, where `hidden` are the secret positions
local function checkResults(Safe, client, n, hidden, note)
	local list, expected = {}, {}
	for i = 1, n do
		if i % 3 == 0 then list[i] = nil else list[i] = i end
		expected[i] = list[i]
		if hidden[i] then list[i], expected[i] = client.secret("number"), nil end
	end
	local function fn() return unpack(list, 1, n) end
	expected.n = n
	local called = pack(Safe.Call(fn))
	eq(called.n, n + 1, note)
	eq(called[1], next(hidden) and "secret" or "ok", note)
	local got = pack(Safe.Get(fn))
	eq(got.n, n, note .. " (Get)")
	for i = 1, n do
		eq(rawequal(called[i + 1], expected[i]), true, note .. " at " .. i)
		eq(rawequal(got[i], expected[i]), true, note .. " at " .. i .. " (Get)")
	end
end

it("Results: none, one nil, nil in the middle and at the end, false and every secret", function()
	local Safe, client = newSafe()
	same(pack(Safe.Call(function() end)), pack("ok"))
	same(pack(Safe.Get(function() end)), pack())
	same(pack(Safe.Call(function() return nil end)), pack("ok", nil))
	same(pack(Safe.Get(function() return nil end)), pack(nil))
	same(pack(Safe.Call(function() return 1, nil, 3, nil, nil end)), pack("ok", 1, nil, 3, nil, nil))
	same(pack(Safe.Call(function() return false, nil end)), pack("ok", false, nil))
	local a, b, c = client.secret("boolean"), client.secret("string"), client.secret("table")
	same(pack(Safe.Call(function() return a, 2, 3 end)), pack("secret", nil, 2, 3))
	same(pack(Safe.Call(function() return 1, b, 3 end)), pack("secret", 1, nil, 3))
	same(pack(Safe.Call(function() return 1, 2, c end)), pack("secret", 1, 2, nil))
	same(pack(Safe.Call(function() return a, b, c end)), pack("secret", nil, nil, nil))
	same(pack(Safe.Get(function() return a, b, c end)), pack(nil, nil, nil))
	same(pack(Safe.Call(function() return nil, c, nil, false end)), pack("secret", nil, nil, nil, false))
end)

it("Results: 1, 40, 41 and 300 of them, with and without a secret", function()
	local Safe, client = newSafe()
	for _, n in ipairs({ 1, 2, 39, 40, 41, 300 }) do
		checkResults(Safe, client, n, {}, n .. " plain")
		for _, at in ipairs({ 1, math.ceil(n / 2), n }) do
			checkResults(Safe, client, n, { [at] = true }, n .. ", secret at " .. at)
		end
		local all = {}
		for i = 1, n do all[i] = true end
		checkResults(Safe, client, n, all, n .. " all secret")
	end
end)

it("Results: more than unpack can give back still raise nothing; with a secret among them none comes", function()
	local Safe, client = newSafe()
	local list = {}
	for i = 1, 7995 do list[i] = i end
	local secret = client.secret("number")
	local function plain() return 1, 2, 3, 4, 5, 6, 7, 8, unpack(list) end
	local function hidden() return secret, 2, 3, 4, 5, 6, 7, 8, unpack(list) end
	eq(pcall(unpack, { plain() }, 1, 8003), false, "unpack cannot")
	eq(select("#", Safe.Call(plain)), 8004)
	eq(select("#", Safe.Get(plain)), 8003)
	same(pack(Safe.Call(hidden)), pack("secret"))
	same(pack(Safe.Get(hidden)), pack())
end)

---------------------------------------------------------------------------------------------------------------------
-- 4. Errors
---------------------------------------------------------------------------------------------------------------------
it("Errors: the text when it is a readable string, else nil, and the game's error handler hears nothing", function()
	local Safe, client = newSafe()
	local function raise(value) return function() error(value, 0) end end
	same(pack(Safe.Call(raise("boom"))), pack("error", "boom"))
	same(pack(Safe.Call(raise(""))), pack("error", ""))
	same(pack(Safe.Call(raise({}))), pack("error", nil))
	same(pack(Safe.Call(raise(5))), pack("error", nil))
	same(pack(Safe.Call(raise(nil))), pack("error", nil))
	same(pack(Safe.Call(raise(false))), pack("error", nil))
	same(pack(Safe.Call(raise(client.secret("string")))), pack("error", nil))
	eq(pack(Safe.Call(function() local t t.x = 1 end)).n, 2)
	eq(#Client.errors, 0)
end)

---------------------------------------------------------------------------------------------------------------------
-- 5. Get
---------------------------------------------------------------------------------------------------------------------
it("Get: the results of ok and secret, and exactly one nil for the other states", function()
	local Safe, client = newSafe()
	local secret = client.secret("string")
	same(pack(Safe.Get(function() return 1, nil, "x" end)), pack(1, nil, "x"))
	same(pack(Safe.Get(function(a, b) return b, a end, 1, 2)), pack(2, 1))
	same(pack(Safe.Get(function() return secret, 2 end)), pack(nil, 2))
	same(pack(Safe.Get("Nobody")), pack(nil))
	same(pack(Safe.Get()), pack(nil))
	same(pack(Safe.Get(secret)), pack(nil))
	same(pack(Safe.Get(function() error("a text", 0) end)), pack(nil))
	same(pack(Safe.Get(function() blockedEvent("f") return 1, 2 end)), pack(nil))
	same(pack(Safe.Get(function() blockedEvent("f") error("x") end)), pack(nil))
end)

---------------------------------------------------------------------------------------------------------------------
-- 6. IsSecret, Value
---------------------------------------------------------------------------------------------------------------------
local CHECKS = { "issecretvalue", "canaccessvalue", "canaccesstable" }

it("IsSecret and Value with every check, one alone and none", function()
	local Safe, client = newSafe()
	local E = env()
	local s, st, locked = client.secret("string"), client.secret("table"), client.lock({})
	local plain = { "x", 1, false, true, {}, print }
	local function all()
		for _, v in ipairs(plain) do
			eq(Safe.IsSecret(v), false)
			eq(Safe.Value(v), v)
		end
		eq(Safe.IsSecret(nil), false)
		eq(Safe.IsSecret(), false)
		eq(Safe.Value(nil), nil)
		eq(Safe.Value(false), false)
	end
	all()
	eq(Safe.IsSecret(s), true)
	eq(Safe.IsSecret(st), true)
	eq(Safe.IsSecret(locked), true)
	eq(rawequal(Safe.Value(s), nil), true)
	eq(rawequal(Safe.Value(st), nil), true)
	eq(Safe.Value(locked), nil)
	eq(select("#", Safe.Value(s)), 1)

	for _, only in ipairs(CHECKS) do
		for _, name in ipairs(CHECKS) do E[name] = name == only and client.checks[name] or nil end
		all()
		if only == "canaccesstable" then
			eq(Safe.IsSecret(st), true)
			eq(Safe.IsSecret(locked), true)
			eq(Safe.IsSecret(s), false, "nothing is asked of what is not a table")
		else
			eq(Safe.IsSecret(s), true, only)
			eq(Safe.IsSecret(st), true, only)
			eq(Safe.IsSecret(locked), false, only)
		end
	end

	for _, name in ipairs(CHECKS) do E[name] = nil end
	all()
	eq(Safe.IsSecret(locked), false)
	eq(Safe.IsSecret(s), false, "a client without the checks has no secrets")
end)

it("IsSecret: a check that raises or answers anything but yes or no means secret, and nil is not asked", function()
	local Safe, client = newSafe()
	local E = env()
	local nonsense = {
		raises = function() error("no", 0) end,
		["answers nothing"] = function() end,
		["answers nil"] = function() return nil end,
		["answers 1"] = function() return 1 end,
		["answers a text"] = function() return "false" end,
		["answers a table"] = function() return {} end,
		["answers a secret"] = function() return client.secret("boolean") end,
		["is not a function"] = 5,
	}
	for _, name in ipairs(CHECKS) do
		for what, check in pairs(nonsense) do
			for _, each in ipairs(CHECKS) do E[each] = client.checks[each] end
			E[name] = check
			local note = name .. " " .. what
			eq(Safe.IsSecret({}), true, note)
			eq(Safe.IsSecret("x"), name ~= "canaccesstable", note)
			eq(Safe.IsSecret(false), name ~= "canaccesstable", note)
			eq(Safe.IsSecret(nil), false, note)
			eq(Safe.Value(nil), nil, note)
		end
	end
end)

it("the checks are looked up at each call, and nil never reaches them", function()
	local Safe = newSafe()
	local E = env()
	E.issecretvalue = function(v) if v == nil then error("no nil", 0) end return true end
	eq(Safe.IsSecret(nil), false)
	eq(Safe.IsSecret(1), true)
	E.issecretvalue = function() return false end
	eq(Safe.IsSecret(1), false)
end)

---------------------------------------------------------------------------------------------------------------------
-- 7. Field
---------------------------------------------------------------------------------------------------------------------
it("Field: what can be read of a table, and nil for the rest", function()
	local Safe, client = newSafe()
	local asked = 0
	local t = { x = 1, no = false, secret = client.secret("string"), sub = {}, locked = client.lock({}) }
	eq(Safe.Field(t, "x"), 1)
	eq(Safe.Field(t, "no"), false)
	eq(Safe.Field(t, "sub"), t.sub)
	eq(Safe.Field(t, "nobody"), nil)
	eq(Safe.Field(t, nil), nil)
	eq(Safe.Field(t, 0 / 0), nil)
	eq(rawequal(Safe.Field(t, "secret"), nil), true)
	eq(Safe.Field(t, "locked"), nil)
	eq(Safe.Field({ [1] = "one" }, 1), "one")
	local watched = setmetatable({}, { __index = function(_, key) asked = asked + 1 return "from index" end })
	eq(Safe.Field(watched, "x"), "from index")
	eq(Safe.Field(watched, client.secret("string")), nil)
	eq(asked, 1, "a secret key reached the table")
	eq(Safe.Field(setmetatable({}, { __index = function() error("no", 0) end }), "x"), nil)
	eq(Safe.Field(client.lock({ x = 1 }), "x"), nil)
	eq(rawequal(Safe.Field(client.secret("table"), "x"), nil), true)
	for _, odd in ipairs({ 1, "abc", true, print, newproxy(true), client.secret("string") }) do
		eq(rawequal(Safe.Field(odd, "len"), nil), true)
	end
	eq(Safe.Field(nil, "x"), nil)
	eq(Safe.Field(), nil)
end)

---------------------------------------------------------------------------------------------------------------------
-- 8. Copy
---------------------------------------------------------------------------------------------------------------------
it("Copy: nested tables, a list with a hole, keys and values, and the original is not changed", function()
	local Safe = newSafe()
	local original = { "a", nil, "c", name = "n", [false] = 1, [2.5] = { deep = { true, false } } }
	local copy, whole = Safe.Copy(original)
	eq(whole, true)
	eq(copy ~= original, true)
	eq(copy[1], "a") eq(copy[2], nil) eq(copy[3], "c") eq(copy.name, "n") eq(copy[false], 1)
	eq(copy[2.5] ~= original[2.5], true)
	eq(copy[2.5].deep[1], true)
	eq(copy[2.5].deep[2], false)
	copy[2.5].deep[1] = "changed"
	eq(original[2.5].deep[1], true)
	eq(original.name, "n")
end)

it("Copy: functions, userdata and odd keys are skipped, and that is not something left out", function()
	local Safe = newSafe()
	local ud = newproxy(true)
	local copy, whole = Safe.Copy({ 1, fn = print, ud = ud, co = coroutine.create(function() end), [print] = 2, [ud] = 3, [{}] = 4 })
	eq(whole, true)
	local n = 0
	for _ in pairs(copy) do n = n + 1 end
	eq(n, 1)
end)

it("Copy: a secret value or key is left out, and the second result says so", function()
	local Safe, client = newSafe()
	local key = client.secret("string")
	for what, original in pairs({
		value = { 1, client.secret("number"), 3 },
		key = { 1, nil, 3, [key] = 2 },
		tbl = { 1, client.secret("table"), 3 },
		locked = { 1, client.lock({}), 3 },
		boolean = { 1, client.secret("boolean"), 3 },
		fn = { 1, client.secret("function"), 3 },
	}) do
		local copy, whole = Safe.Copy(original)
		eq(whole, false, what)
		eq(copy[1], 1, what)
		eq(copy[3], 3, what)
		local n = 0
		for k, v in pairs(copy) do
			n = n + 1
			eq(client.isHidden(k) or client.isHidden(v), false, what)
		end
		eq(n, 2, what)
	end
end)

it("Copy: what is not a table or cannot be read gives nil, false; metatables are not copied or followed", function()
	local Safe, client = newSafe()
	for _, odd in ipairs({ 1, "x", true, print, newproxy(true), client.secret("table"), client.lock({ 1 }) }) do
		same(pack(Safe.Copy(odd)), pack(nil, false))
	end
	same(pack(Safe.Copy()), pack(nil, false))
	local asked = 0
	local original = setmetatable({ 1 }, { __index = function() asked = asked + 1 return 2 end, __len = error })
	local copy, whole = Safe.Copy(original)
	eq(whole, true)
	eq(getmetatable(copy), nil)
	eq(copy[2], nil)
	eq(asked, 0)
end)

local function nested(levels)
	local top = {}
	local t = top
	for _ = 2, levels do t.in_ = {} t = t.in_ end
	t.leaf = true
	return top
end

local function depth(copy)
	local n = 1
	while copy.in_ do copy, n = copy.in_, n + 1 end
	return n, copy.leaf
end

it("Copy: 8 levels of tables are copied, the 9th is left out", function()
	local Safe = newSafe()
	local copy, whole = Safe.Copy(nested(8))
	eq(whole, true)
	eq(select(1, depth(copy)), 8)
	eq(select(2, depth(copy)), true)
	copy, whole = Safe.Copy(nested(9))
	eq(whole, false)
	eq(select(1, depth(copy)), 8)
	eq(select(2, depth(copy)), nil)
end)

it("Copy: 20,000 entries in all, then the rest is left out; what is skipped is counted too", function()
	local Safe = newSafe()
	local function count(t)
		local n = 0
		for _, v in pairs(t) do
			n = n + 1
			if type(v) == "table" then n = n + count(v) end
		end
		return n
	end
	local function filled(n, value)
		local t = {}
		for i = 1, n do t[i] = value or i end
		return t
	end
	local copy, whole = Safe.Copy(filled(20000))
	eq(whole, true)
	eq(count(copy), 20000)
	copy, whole = Safe.Copy(filled(20001))
	eq(whole, false)
	eq(count(copy), 20000)
	copy, whole = Safe.Copy({ filled(19999) })
	eq(whole, true)
	eq(count(copy), 20000)
	copy, whole = Safe.Copy({ filled(20000) })
	eq(whole, false)
	eq(count(copy), 20000)
	copy, whole = Safe.Copy(filled(20001, print))
	eq(whole, false)
	eq(count(copy), 0)
end)

it("Copy: the third result says why something is not in the copy", function()
	local Safe, client = newSafe()
	local function why(t, max) return select(3, Safe.Copy(t, max)) end
	eq(select("#", Safe.Copy({ 1 })), 2, "nothing left out, nothing more to say")
	eq(why({ 1, client.secret() }), "secret")
	eq(why({ [client.secret()] = 1 }), "secret")
	eq(why({ inner = { client.secret() } }), "secret")
	eq(why({ inner = client.lock({ 1 }) }), "secret", "a table that cannot be read")
	eq(why(nested(9)), "limit")
	eq(why({ 1, 2, 3 }, 2), "limit")
	eq(why(client.breakAfter({ 1, 2, 3 }, 1)), "error")
	eq(why({ client.breakAfter({ 1, 2 }, 1), client.secret() }), "error", "the worse of the two")
	eq(why({ client.secret(), 2, 3 }, 2), "limit", "too much hides what else is missing")
	eq(why({ { client.secret() }, nested(9) }), "limit")
end)

it("Copy: the caller sets how many entries, more or fewer than 20,000", function()
	local Safe, client = newSafe()
	local big = {}
	for i = 1, 30000 do big[i] = i end
	local copy, whole = Safe.Copy(big, 30000)
	eq(whole, true)
	eq(#copy, 30000)
	copy, whole = Safe.Copy(big, 1 / 0)
	eq(whole, true)
	eq(#copy, 30000)
	copy, whole = Safe.Copy(big, 10)
	eq(whole, false)
	eq(#copy, 10)
	copy, whole = Safe.Copy({ 1 }, 0)
	eq(whole, false)
	eq(next(copy), nil)
	eq(select(2, Safe.Copy({}, 0)), true)
	for _, max in ipairs({ "10", false, true, {}, -1, 0 / 0, client.secret("number") }) do
		copy, whole = Safe.Copy(big, max)
		eq(whole, false)
		eq(#copy, 20000, "what is no number of entries is not used")
	end
end)

it("Copy: a table met twice or inside itself is copied once and stays shared", function()
	local Safe = newSafe()
	local shared = { 1 }
	local original = { a = shared, b = shared, list = { shared } }
	original.me = original
	shared.back = original
	local copy, whole = Safe.Copy(original)
	eq(whole, true)
	eq(copy.me, copy)
	eq(copy.a, copy.b)
	eq(copy.a, copy.list[1])
	eq(copy.a.back, copy)
	eq(copy.a ~= shared, true)
end)

it("Copy: a table that raises half way gives what was read before", function()
	local Safe, client = newSafe()
	local list = client.breakAfter({ 1, 2, 3, 4, 5 }, 2)
	local copy, whole = Safe.Copy(list)
	eq(whole, false)
	eq(copy[1], 1) eq(copy[2], 2) eq(copy[3], nil)
	copy, whole = Safe.Copy(client.breakAfter({ 1 }, 0))
	eq(whole, false)
	eq(next(copy), nil)
	copy, whole = Safe.Copy({ list, "kept" })
	eq(whole, false)
	eq(copy[2], "kept")
	eq(copy[1][2], 2)
end)

---------------------------------------------------------------------------------------------------------------------
-- 9. Blocked
---------------------------------------------------------------------------------------------------------------------
it("Blocked: either event during the call, whatever addon it names, and with an error too", function()
	local Safe = newSafe()
	for _, event in ipairs({ "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do
		for _, addon in ipairs({ "Test", "OtherAddon", false }) do
			local note = event .. " " .. tostring(addon)
			local function fn() Client.fire(event, addon or nil, "Frame:Show()") return 1 end
			same(pack(Safe.Call(fn)), pack("blocked", "Frame:Show()"), note)
		end
		same(pack(Safe.Call(function() Client.fire(event, "Test", "f") error("x") end)), pack("blocked", "f"), event)
		same(pack(Safe.Call(function() Client.fire(event) end)), pack("blocked", nil), event)
		same(pack(Safe.Call(function() Client.fire(event, "Test", 5) end)), pack("blocked", nil), event)
	end
	same(pack(Safe.Call(function() Client.fire("ADDON_ACTION_BLOCKED", "Test", "a")
		Client.fire("ADDON_ACTION_FORBIDDEN", "Test", "b") end)), pack("blocked", "b"), "the last name")
end)

it("Blocked: an event before or after the call does not count", function()
	local Safe = newSafe()
	blockedEvent("before")
	same(pack(Safe.Call(function() return 1 end)), pack("ok", 1))
	blockedEvent("after")
	same(pack(Safe.Call(function() end)), pack("ok"))
	eq(Safe.Get(function() return 2 end), 2)
end)

it("Blocked: a call inside another, with an error or a refusal in either", function()
	local Safe = newSafe()
	local inner
	same(pack(Safe.Call(function()
		inner = pack(Safe.Call(function() blockedEvent("in") end))
		return 1
	end)), pack("blocked", "in"), "the outer one hears the inner one")
	same(inner, pack("blocked", "in"))
	same(pack(Safe.Call(function()
		blockedEvent("out")
		inner = pack(Safe.Call(function() return 2 end))
	end)), pack("blocked", "out"))
	same(inner, pack("ok", 2), "the inner one does not hear what came before")
	same(pack(Safe.Call(function()
		inner = pack(Safe.Call(function() error("in", 0) end))
		return 3
	end)), pack("ok", 3))
	same(inner, pack("error", "in"))
	same(pack(Safe.Call(function()
		inner = pack(Safe.Call(function() return 4 end))
		error("out", 0)
	end)), pack("error", "out"))
	same(inner, pack("ok", 4))
end)

it("Blocked: a secret name of the function is not kept", function()
	local Safe, client = newSafe()
	same(pack(Safe.Call(function() blockedEvent(client.secret("string")) end)), pack("blocked", nil))
	eq(Safe.refusedName, nil)
end)

it("Blocked: without frames or without the events the module loads and never says blocked", function()
	local E = env()
	local create = E.CreateFrame
	local broken = {
		["no CreateFrame"] = false,
		["CreateFrame raises"] = function() error("no", 0) end,
		["RegisterEvent raises"] = function()
			local frame = create()
			frame.RegisterEvent = function() error("unknown event", 0) end
			return frame
		end,
		["no SetScript"] = function() return {} end,
	}
	for what, fn in pairs(broken) do
		LibStub.libs, LibStub.minors = {}, {}
		E.CreateFrame = fn or nil
		load(FILE)
		local Safe = LibStub("AzerothLib-Safe-1.0")
		same(pack(Safe.Call(function() blockedEvent("f") return 1 end)), pack("ok", 1), what)
		E.CreateFrame = create
	end
end)

---------------------------------------------------------------------------------------------------------------------
-- 10. No new table
---------------------------------------------------------------------------------------------------------------------
-- The KB that `fn` leaves behind after a warm-up, with the collector stopped.
local function garbage(fn)
	local before, after   -- declared before the warm-up: one more local would run fn one slot higher, and Lua's stack may grow for it
	collectgarbage("collect")
	collectgarbage("stop")
	fn()
	before = collectgarbage("count")
	fn()
	after = collectgarbage("count")
	collectgarbage("restart")
	return after - before
end

it("Call and Get make no table and no garbage up to 40 results", function()
	local Safe, client = newSafe()
	local E = env()
	local secret = client.secret("number")
	E.C_Five = { Fn = function() return 1, 2, secret, 4, 5 end, Plain = function() return 1, 2, 3, 4, 5 end }
	local list = {}
	for i = 1, 40 do list[i] = i end
	local withSecret = {}
	for i = 1, 40 do withSecret[i] = i end
	withSecret[40] = secret
	local function forty() return unpack(list) end
	local function fortySecret() return unpack(withSecret) end
	local path, plain = "C_Five.Fn", "C_Five.Plain"
	local Call, Get = Safe.Call, Safe.Get
	eq(Call(path), "secret")
	eq(garbage(function()
		for _ = 1, 1000 do
			local a, b, c, d, e, f = Call(path)
			a, b, c, d, e = Get(path)
			a, b, c = Call(plain)
			a, b, c = Call(forty)
			a, b, c = Call(fortySecret)
			a, b, c = Get(fortySecret)
			a, b = Call("C_Five.Nobody")
		end
	end), 0)
	-- the measure sees a table: above 40 results one is made
	list[41] = 41
	local function more() return secret, unpack(list) end
	eq(garbage(function() for _ = 1, 10 do Get(more) end end) > 0, true)
end)

---------------------------------------------------------------------------------------------------------------------
-- 11. A newer MINOR
---------------------------------------------------------------------------------------------------------------------
it("a newer version goes on with the frame, the count and the paths of the older one", function()
	local Safe = newSafe()
	local E = env()
	E.C_Late = { Fn = function() return 1 end }
	local Call, Find = Safe.Call, Safe.Find
	eq(Call("C_Late.Fn"), "ok")
	eq(Call(function() blockedEvent("f") end), "blocked")
	local frames, paths, refusals = #Client.frames, Safe.pathCount, Safe.refusals

	load(FILE, 99)
	eq(LibStub("AzerothLib-Safe-1.0"), Safe)
	eq(Safe.Call ~= Call and Safe.Find ~= Find, true, "the new code is there")
	eq(#Client.frames, frames, "no second frame")
	eq(Safe.pathCount, paths)
	eq(Safe.refusals, refusals)
	eq(Find("C_Late.Fn"), E.C_Late.Fn)
	same(pack(Call(function() blockedEvent("g") end)), pack("blocked", "g"), "a Call kept in a local")
	same(pack(Safe.Call(function() blockedEvent("h") end)), pack("blocked", "h"))
	same(pack(Call("C_Late.Fn")), pack("ok", 1))
	eq(Safe.refusals, refusals + 2, "each refusal is counted once")
end)

it("a newer version may load inside a call", function()
	local Safe = newSafe()
	same(pack(Safe.Call(function() load(FILE, 99) blockedEvent("f") return 1 end)), pack("blocked", "f"))
end)

it("an older version does not replace a newer one", function()
	local Safe = newSafe()
	load(FILE, 99)
	local call = Safe.Call
	load(FILE, 1)
	eq(Safe.Call, call)
end)

---------------------------------------------------------------------------------------------------------------------
-- No function raises, whatever it is given
---------------------------------------------------------------------------------------------------------------------
local function oddValues(client)
	local E = env()
	local no = function() error("this value raises", 0) end
	local angry = setmetatable({ 1 }, { __index = no, __newindex = no, __eq = no, __lt = no, __le = no, __len = no,
		__call = no, __concat = no, __tostring = no, __unm = no, __add = no })
	local ud = newproxy(true)
	for _, name in ipairs({ "__index", "__eq", "__len", "__call", "__tostring", "__lt" }) do getmetatable(ud)[name] = no end
	E.OddHolder = { Fn = function() end, Angry = angry, Secret = client.secret("function") }
	local values = {
		true, false, 0, 1, -1, 0 / 0, math.huge, -math.huge, 1e308,
		"", ".", "..", "a..b", ".a", "a.", "\0", "a\0b.c\0", "%s", "[^.]", "_G", "_G._G.type", "type", "error",
		"OddHolder.Fn", "OddHolder.Angry.x", "OddHolder.Secret", "OddHolder.Fn.x", ("x"):rep(10000), ("a."):rep(2000),
		math.abs, type, error, function() return nil, false end, coroutine.create(function() end), newproxy(), ud,
		{}, angry, setmetatable({}, { __index = function() return angry end }), setmetatable({}, { __metatable = 1 }),
		E.OddHolder, E, client.lock({ x = 1 }), client.breakAfter({ 1, 2, 3 }, 1),
		{ client.secret("string"), { client.secret("table"), [client.secret("string")] = 1 } },
	}
	for _, kind in ipairs({ "string", "number", "boolean", "table", "function", "userdata", "thread" }) do
		values[#values + 1] = client.secret(kind)
	end
	return values
end

-- the modes of the checks: all of them, or one, as the client has them, missing, raising or answering nonsense
local function modes(client)
	local nonsense = {
		missing = false,
		raising = function() error("no", 0) end,
		["answering nothing"] = function() end,
		["answering 1"] = function() return 1 end,
		["answering a table"] = function() return {} end,
		["answering a secret"] = function() return client.secret("boolean") end,
	}
	local out = { { name = "present", checks = client.checks } }
	for what, check in pairs(nonsense) do
		local all = {}
		for _, name in ipairs(CHECKS) do
			all[name] = check
			local one = {}
			for _, each in ipairs(CHECKS) do one[each] = client.checks[each] end
			one[name] = check
			out[#out + 1] = { name = name .. " " .. what, checks = one }
		end
		out[#out + 1] = { name = "all " .. what, checks = all }
	end
	return out
end

it("no function raises, whatever it is given, with every state of the checks", function()
	local Safe, client = newSafe()
	local E = env()
	local values = oddValues(client)
	local mode
	-- what comes out of the module, when the client can tell, holds no secret
	local function readable(...)
		if mode ~= "present" then return end
		for i = 1, select("#", ...) do
			local v = select(i, ...)
			eq(client.isHidden(v), false, "a secret came out")
		end
	end
	local function deep(t, seen)
		if seen[t] then return end
		seen[t] = true
		for k, v in next, t do
			readable(k, v)
			if realType(v) == "table" then deep(v, seen) end
		end
	end
	local function run(where, fn)
		local ok, err = pcall(fn)
		if not ok then error(mode .. ": " .. where .. ": " .. tostring(err), 0) end
	end
	local function gives(v, w) return function() return v, w end end
	local function raises(v) return function() error(v, 0) end end
	local function refused(v) return function() Client.fire("ADDON_ACTION_BLOCKED", v, v) return v end end

	local list = modes(client)
	eq(#list > 20, true)
	for _, current in ipairs(list) do
		mode = current.name
		for _, name in ipairs(CHECKS) do E[name] = current.checks[name] or nil end
		for i = 1, #values + 1 do
			local v = values[i]   -- the last one is nil
			local at = "value " .. i
			run(at, function()
				readable(Safe.Find(v))
				readable(Safe.Call(v))
				readable(Safe.Get(v))
				readable(Safe.Value(v))
				eq(realType(Safe.IsSecret(v)), "boolean")
				readable(Safe.Call(gives(v, v)))
				readable(Safe.Get(gives(v, v)))
				readable(Safe.Call(raises(v)))
				readable(Safe.Get(raises(v)))
				readable(Safe.Call(refused(v)))
				readable(Safe.Get(refused(v)))
				readable(Safe.Field(v, 1))
				readable(Safe.Field(v, "x"))
				readable(Safe.Field(E.OddHolder, v))
				local copy = Safe.Copy(v)
				if copy then deep(copy, {}) end
				copy = Safe.Copy({ v, { v }, a = v })
				if copy then deep(copy, {}) end
				if realType(v) ~= "nil" and v == v then Safe.Copy({ [v] = v }) end
			end)
			if i <= #values then
				for j = 1, #values, 7 do
					local w = values[j]
					run(at .. " with " .. j, function()
						readable(Safe.Field(v, w))
						readable(Safe.Call(gives(v, w), w, nil, v))
						readable(Safe.Get(v, w))
					end)
				end
			end
		end
	end
	-- no secret was kept as a path
	for path in next, Safe.paths do eq(client.isHidden(path), false) end
end)

it("loads alone, without the other modules", function()
	local Safe = newSafe()
	eq(Safe ~= nil, true)
	for _, name in ipairs({ "AzerothLib-Bus-1.0", "AzerothLib-Comm-1.0", "AzerothLib-Timers-1.0" }) do
		eq(LibStub(name, true), nil)
	end
end)
