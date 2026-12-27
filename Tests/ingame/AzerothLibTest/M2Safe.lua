-- The checks of Safe (docs/adr/0006): what the client does with a secret value, pcall and select first, then the module,
-- then a protected call that is refused. A secret is never shown, and never used where it could raise outside a pcall.
local _, ns = ...
local m2 = ns.m2

local ADDON = "AzerothLibTest"
local KINDS = { "number", "string", "boolean", "table" }

local list = m2.newList()
m2.safe = list
local function set(id, title, ok, value) m2.set(list, id, title, ok, value) end

local function Safe() return LibStub("AzerothLib-Safe-1.0") end

---------------------------------------------------------------------------------------------------------------------
-- Secret values: kind -> { value = the secret, from = where it came from }
---------------------------------------------------------------------------------------------------------------------
local secrets = {}
m2.secrets = secrets

local function keep(kind, from, make)
	if secrets[kind] then return end
	pcall(function()
		local value = make()
		if m2.secret(value) then secrets[kind] = { value = value, from = from } end
	end)
end

-- Those of the client first: UnitHealth is documented as always secret. secretwrap makes the others, where it may.
function m2.findSecrets()
	keep("number", "UnitHealth(\"player\")", function() return UnitHealth("player") end)
	keep("string", "a text joined to the secret number", function() return "x" .. secrets.number.value end)
	keep("number", "secretwrap", function() return secretwrap(12345) end)
	keep("string", "secretwrap", function() return secretwrap("sample") end)
	keep("boolean", "secretwrap", function() return secretwrap(true) end)
	keep("table", "secretwrap", function() return secretwrap({}) end)
	local had = {}
	for _, kind in ipairs(KINDS) do
		if secrets[kind] then had[#had + 1] = kind .. " from " .. secrets[kind].from end
	end
	set("had", "secret values had", had[1] and "fact" or nil, had[1] and table.concat(had, "; ")
		or "none: see \"If something fails\" in docs/checklists/M2.md")
end

local function presence()
	local out = {}
	for _, name in ipairs({ "issecretvalue", "canaccessvalue", "canaccesstable", "issecrettable", "secretwrap",
		"scrubsecretvalues", "hasanysecretvalues" }) do
		out[#out + 1] = name .. " " .. type(_G[name])
	end
	out[#out + 1] = "C_Secrets " .. type(C_Secrets)
	set("presence", "functions for secrets", "fact", table.concat(out, ", "))
end

---------------------------------------------------------------------------------------------------------------------
-- pcall and select: every wrapper relies on them
---------------------------------------------------------------------------------------------------------------------
local function passing()
	local one = secrets.number or secrets.string
	local function judge(id, title, fn)
		if not one then return set(id, title, nil, "no secret value") end
		local ok, good = pcall(fn, one)
		set(id, title, ok and good and true or false, ok and (good and "yes" or "no: the secret did not come back") or
			"no: it raised")
	end
	judge("pcall", "client: pcall takes a secret and gives it back", function(secret)
		return (function(ran, back) return ran and m2.secret(back) end)(pcall(function(...) return ... end, secret.value))
	end)
	judge("select", "client: select takes secrets", function(secret)
		local n = select("#", secret.value, nil, secret.value)
		return n == 3 and m2.secret((select(3, secret.value, nil, secret.value)))
	end)
end

---------------------------------------------------------------------------------------------------------------------
-- What an addon may do with a secret. `expect`: what the documents say for each kind, and for the comparisons what WoW
-- Forever answered (docs/adr/0006); without it, the line is a fact.
---------------------------------------------------------------------------------------------------------------------
local ALL = { number = "raises", string = "raises", boolean = "raises", table = "raises" }

local OPERATIONS = {
	{ "type()", function(s) return type(s) end, answer = true },
	{ "kept in a table", function(s) local t = { s } return t[1] end,
		expect = { number = "works", string = "works", boolean = "works", table = "works" } },
	{ "joined to a text", function(s) return "x" .. s end, expect = { number = "works", string = "works" } },
	{ "string.format", function(s) return ("%s"):format(s) end, expect = { number = "works", string = "works" } },
	{ "tostring", function(s) return tostring(s) end },
	{ "== a text", function(s) return s == "x" end,
		expect = { number = "works: false", string = "raises", boolean = "works: false", table = "works: false" } },
	{ "== nil", function(s) return s == nil end,
		expect = { number = "works: false", string = "works: false", boolean = "works: false", table = "works: false" } },
	{ "~= nil", function(s) return s ~= nil end,
		expect = { number = "works: true", string = "works: true", boolean = "works: true", table = "works: true" } },
	{ "in a boolean test", function(s) if s then return true end return false end,
		expect = { number = "works", string = "works", boolean = "raises", table = "works" } },
	{ "arithmetic", function(s) return s + 1 end, expect = ALL },
	{ "length (#)", function(s) return #s end, expect = ALL },
	{ "indexed", function(s) return s.x end, expect = ALL },
	{ "called", function(s) return s() end, expect = ALL },
	{ "used as a key", function(s) local t = {} t[s] = true return true end, expect = ALL },
}

local function operations()
	for _, operation in ipairs(OPERATIONS) do
		local title, fn = "client: a secret " .. operation[1], operation[2]
		local words, ok, judged = {}, true, false
		for _, kind in ipairs(KINDS) do
			local secret = secrets[kind]
			if secret then
				-- the result is looked at inside the pcall: no secret goes through it
				local ran, word = pcall(function()
					local result = fn(secret.value)
					if m2.secret(result) then return "works, secret result" end
					if operation.answer then return "works: " .. tostring(result) end
					if type(result) == "boolean" then return "works: " .. tostring(result) end
					return "works, plain " .. type(result)
				end)
				if not ran then word = "raises" end
				words[#words + 1] = kind .. " " .. word
				local expected = operation.expect and operation.expect[kind]
				if expected then
					judged = true
					ok = ok and (word:sub(1, #expected) == expected)
				end
			end
		end
		if not words[1] then set(title, title, nil, "no secret value")
		else
			if not judged then ok = "fact" end
			set(title, title, ok, table.concat(words, "; "))
		end
	end
	for _, name in ipairs({ "issecretvalue", "canaccessvalue", "canaccesstable", "issecrettable" }) do
		local title, words = "client: " .. name .. " on a secret", {}
		for _, kind in ipairs(KINDS) do
			local tables = name == "canaccesstable" or name == "issecrettable"
			if secrets[kind] and (not tables or kind == "table") then
				local ran, word = pcall(function() return m2.value(_G[name](secrets[kind].value)) end)
				words[#words + 1] = kind .. " " .. (ran and word or "raises")
			end
		end
		set(title, title, words[1] and "fact" or nil, words[1] and table.concat(words, "; ") or "no secret value of that kind")
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Tables of the client that may hold secrets: in a fight their fields may be secret
---------------------------------------------------------------------------------------------------------------------
local TABLES = {
	{ "C_Spell.GetSpellCooldown", function(fn) return fn(61304) end,
		{ "startTime", "duration", "isEnabled", "modRate" } },
	{ "C_UnitAuras.GetAuraDataByIndex", function(fn) return fn("player", 1, "HELPFUL") end,
		{ "name", "spellId", "duration", "expirationTime", "applications" } },
}

local function answered(name, t)
	if type(_G[name]) ~= "function" then return name .. " missing" end
	local ok, word = pcall(function() return m2.value(_G[name](t)) end)
	return name .. " " .. (ok and word or "raises")
end

local function clientTables(where)
	for _, item in ipairs(TABLES) do
		-- the two places of a table in the report, so that the one looked at later keeps its order
		for _, other in ipairs({ "out of combat", "in combat" }) do
			if other ~= where then
				set(item[1] .. " " .. other, "client: " .. item[1] .. ", " .. other, nil, "not looked at yet")
			end
		end
		local id = item[1] .. " " .. where
		local title = "client: " .. item[1] .. ", " .. where
		local fn = Safe().Find(item[1])
		local ran, t = pcall(function() return fn and item[2](fn) end)
		if not fn then set(id, title, nil, "missing")
		elseif not ran then set(id, title, "fact", "it raised")
		elseif type(t) ~= "table" or m2.secret(t) then set(id, title, "fact", "gives " .. m2.value(t))
		else
			local out = { answered("issecrettable", t), answered("canaccesstable", t) }
			for _, field in ipairs(item[3]) do
				local ok, word = pcall(function()
					local value = t[field]
					if m2.secret(value) then return "secret" end
					return type(value) == "nil" and "nil" or "plain"
				end)
				out[#out + 1] = field .. " " .. (ok and word or "raises")
			end
			out[#out + 1] = "pairs " .. (pcall(function() for _ in pairs(t) do end end) and "works" or "raises")
			local copied, _, whole = pcall(Safe().Copy, t)
			out[#out + 1] = copied and "Safe.Copy left out: " .. (whole and "nothing" or "something") or "Safe.Copy raises"
			set(id, title, "fact", table.concat(out, ", "))
		end
	end
end

---------------------------------------------------------------------------------------------------------------------
-- The module with those secrets
---------------------------------------------------------------------------------------------------------------------
local function module(id, title, needs, fn)
	title = "module: " .. title
	if not needs then return set(id, title, nil, "no secret value") end
	local done, ok, value = pcall(fn)
	if not done then return set(id, title, false, "raised: " .. m2.outline(ok)) end
	set(id, title, ok and true or false, value or (ok and "yes" or "no"))
end

local function moduleChecks()
	local S = Safe()
	local one = secrets.number or secrets.string
	local every = {}
	for _, kind in ipairs(KINDS) do if secrets[kind] then every[#every + 1] = kind end end

	module("issecret", "Safe.IsSecret is true for each secret, false for a plain value", one, function()
		local wrong = {}
		for _, kind in ipairs(every) do
			if S.IsSecret(secrets[kind].value) ~= true then wrong[#wrong + 1] = kind end
		end
		if S.IsSecret("x") ~= false or S.IsSecret(1) ~= false or S.IsSecret(nil) ~= false then wrong[#wrong + 1] = "plain" end
		return not wrong[1], wrong[1] and "wrong for: " .. table.concat(wrong, ", ") or "yes: " .. table.concat(every, ", ")
	end)
	module("value", "Safe.Value gives nil for a secret, a plain value as it is", one, function()
		return type(S.Value(one.value)) == "nil" and S.Value(false) == false and S.Value("x") == "x"
	end)
	local function give() return 1, one.value, nil, 3 end
	module("call", "Safe.Call answers \"secret\", keeps the count and puts nil for the secret", one, function()
		local r = m2.pack(S.Call(give))
		return r.n == 5 and r[1] == "secret" and r[2] == 1 and type(r[3]) == "nil" and type(r[4]) == "nil" and r[5] == 3,
			("state %s, %d result(s)"):format(tostring(r[1]), r.n - 1)
	end)
	module("get", "Safe.Get gives the same results without the state", one, function()
		local r = m2.pack(S.Get(give))
		return r.n == 4 and r[1] == 1 and type(r[2]) == "nil" and r[4] == 3
	end)
	module("field", "Safe.Field and Safe.Copy leave the secret out", one, function()
		local t = { plain = 1, hidden = one.value }
		local copy, whole = S.Copy(t)
		return type(S.Field(t, "hidden")) == "nil" and S.Field(t, "plain") == 1 and copy.plain == 1
			and type(copy.hidden) == "nil" and whole == false
	end)
	module("copywhy", "Safe.Copy says why something is left out: a secret, a limit", one, function()
		local why = select(3, S.Copy({ 1, one.value }))
		local limit = select(3, S.Copy({ 1, 2, 3 }, 2))
		return why == "secret" and limit == "limit" and select("#", S.Copy({ 1 })) == 2,
			("%s, %s"):format(tostring(why), tostring(limit))
	end)
	module("odd", "a secret as function, path, key or table raises nothing", one, function()
		for _, kind in ipairs(every) do
			local secret = secrets[kind].value
			if S.Call(secret) ~= "missing" or type(S.Find(secret)) ~= "nil" or type(S.Field({}, secret)) ~= "nil" then
				return false, "wrong for a " .. kind
			end
			S.Get(secret)
			S.Copy(secret)
			S.Field(secret, "x")
		end
		return true
	end)
	module("error", "an error with a secret text is \"error\" without a text", secrets.string, function()
		local state, text = S.Call(error, secrets.string.value)
		return state == "error" and type(text) == "nil", "state " .. state .. ", text " .. type(text)
	end)
	module("health", "Safe.Call answers \"secret\" for UnitHealth", secrets.number
		and secrets.number.from ~= "secretwrap", function()
			local state, health = S.Call("UnitHealth", "player")
			return state == "secret" and type(health) == "nil", "state " .. state
		end)
end

---------------------------------------------------------------------------------------------------------------------
-- A protected call that is refused. The frame is this check's own, empty and unseen.
---------------------------------------------------------------------------------------------------------------------
local refusals = { count = 0 }
local protected

local function makeFrame()
	if protected or m2.yes(InCombatLockdown) then return end
	local ok, frame = pcall(CreateFrame, "Frame", nil, UIParent, "SecureHandlerBaseTemplate")
	if not (ok and frame and m2.yes(frame.IsProtected, frame)) then return end
	pcall(frame.Hide, frame)
	protected = frame
end

local listener = CreateFrame("Frame")
listener:SetScript("OnEvent", ns.guard("an event", function(_, event, addon, name)
	refusals.count = refusals.count + 1
	local who = "none"
	if m2.secret(addon) then who = "secret" elseif addon == ADDON then who = "this one" elseif addon then who = "another" end
	refusals.last = ("%s, addon named: %s, function: %s"):format(event, who, m2.outline(name))
end))
pcall(listener.RegisterEvent, listener, "ADDON_ACTION_BLOCKED")
pcall(listener.RegisterEvent, listener, "ADDON_ACTION_FORBIDDEN")

local function refused(fight)
	makeFrame()
	local title = "module: a refused protected call is \"blocked\""
	local fact = "client: the event of a refused call"
	if not fight or not protected then
		local why = fight and "no protected frame: /reload out of combat" or "type /aztest m2 during a fight"
		set("blocked", title, nil, why)
		return set("event", fact, nil, why)
	end
	local before = refusals.count
	local state, name = Safe().Call(protected.Show, protected)
	local inside = refusals.count - before
	local shown = m2.yes(protected.IsShown, protected)
	set("blocked", title, state == "blocked",
		("state %s, name %s; the frame %s"):format(state, m2.outline(name), shown and "was shown" or "stayed hidden"))
	set("event", fact, "fact", inside > 0 and ("%d inside the call: %s"):format(inside, refusals.last)
		or "none inside the call")
	if type(C_Timer) == "table" then
		ns.later(1, function()
			local after = refusals.count - before - inside
			set("late", "client: events that came after the refused call", "fact",
				after == 0 and "none in 1 s" or ("%d: %s"):format(after, refusals.last))
		end)
	end
end

function m2.safeChecks(fight)
	m2.head(list, "the client")
	presence()
	m2.findSecrets()
	passing()
	operations()
	clientTables(fight and "in combat" or "out of combat")
	m2.head(list, "the module")
	moduleChecks()
	m2.head(list, "a refused call")
	refused(fight)
end

makeFrame()
