-- The part of Store (docs/adr/0010, "To check in the game", questions 1 to 7 and 10) in /aztest session. The addon plays
-- three versions of an invented addon, whose data has the schemas 1, 2 and 3: the version in use is the second.
-- What every variable must hold is kept as text next to the reports, so it does not come from the module that is checked.
-- The values that may spoil a file are only in the file of the character, and come after everything else.
local _, ns = ...
local m2, session = ns.m2, ns.session

local BIG = 26000        -- records of 7 values: 182,000, a guild of 1,000 in Accord
local HOWS = { "reload", "login" }
local AFTER = { reload = "after a /reload", login = "after a login" }

-- The variables of each file. "plain" is never opened with Store: it says what the client does by itself.
local ACCOUNT = { name = "account", plain = "AzerothLibTestPlain", up = "AzerothLibTestUp", newer = "AzerothLibTestNewer" }
local CHARACTER = { name = "character", plain = "AzerothLibTestCharPlain", up = "AzerothLibTestCharUp",
	newer = "AzerothLibTestCharNewer" }
local PLACES = { ACCOUNT, CHARACTER }
local FAILS, ACE, ODD, LARGE = "AzerothLibTestFails", "AzerothLibTestAce", "AzerothLibTestCharOdd", "AzerothLibTestBig"

local early = {}         -- what is there while the files of the addon run
for _, place in ipairs(PLACES) do early[#early + 1] = place.name .. " " .. type(_G[place.plain]) end

m2.allow([[schema volume window x y shown old sound list one two three four five mode loud changed future deep global
	profiles Default rollSeconds theme dark light setAside path plain text words number half below yes no true false
	nothing on purpose step Store M3Store Session AceDB DB]])

---------------------------------------------------------------------------------------------------------------------
-- The invented data
---------------------------------------------------------------------------------------------------------------------
local function plain()
	return { text = "words", number = 12, half = 0.5, below = -3, yes = true, no = false, deep = { list = { "one", "two" } } }
end

local function first()      -- what the first version writes, but its number
	return { volume = 0.5, x = 10, y = 20, old = "old", sound = true, list = { "one", "two", "three" } }
end

local function newer()      -- schema 3: "mode" was "sound", "future" is not known to the second version
	return { schema = 3, mode = "loud", volume = 7, window = { x = 1, y = 2, shown = false }, list = { "one" },
		future = { deep = { 1, 2 } } }
end

local function newerAce()   -- rollSeconds is the default of the older version: AceDB would take it out at the logout
	return { global = { schema = 3, list = { "one" } }, profiles = { Default = { rollSeconds = 30, future = "words" } } }
end

local DEFAULTS = { volume = 5, sound = false, mode = 1, window = { x = 0, y = 0, shown = true }, list = { "four", "five" } }

local ran = 0               -- steps run since the last Open
local function toFirst() ran = ran + 1 end
local function toSecond(data)
	ran = ran + 1
	data.volume, data.old = data.volume * 10, nil
	data.window = { x = data.x, y = data.y }
	data.x, data.y = nil, nil
end
local function toSecondBroken(data)
	toSecond(data)
	error("on purpose: a step of the checks of Store", 0)
end
local STEPS, BROKEN = { toFirst, toSecond }, { toFirst, toSecondBroken }

-- What the second version must have made of first(), before and after the player moved the window
local function second(x)
	return { schema = 2, volume = 5, window = { x = x, y = 20, shown = true }, sound = true, mode = 1,
		list = { "one", "two", "three" } }
end

---------------------------------------------------------------------------------------------------------------------
-- Data as text, one line for each value, and the first difference
---------------------------------------------------------------------------------------------------------------------
local function flat(value, path, out, inside)
	local kind = type(value)
	if m2.secret(value) then out[path] = "a secret value"
	elseif kind == "string" then out[path] = '"' .. value .. '"'
	elseif kind == "number" then out[path] = ("%.17g"):format(value)
	elseif kind ~= "table" then out[path] = tostring(value)
	elseif inside[value] then out[path] = "a table inside itself"
	else
		inside[value] = true
		out[path] = "a table"
		for k, v in next, value do
			local key = type(k) == "string" and k or "[" .. tostring(k) .. "]"
			flat(v, path == "" and key or path .. "." .. key, out, inside)
		end
		inside[value] = nil
	end
	return out
end
local function lines(value)
	if type(value) == "nil" then return {} end
	return flat(value, "", {}, {})
end

-- nil when both are the same; else what was expected and what came at the first path where they are not
local function differs(expected, value)
	if type(expected) ~= "table" then return "what was kept apart", "nothing" end
	local got, paths = lines(value), {}
	for path, text in next, expected do if got[path] ~= text then paths[#paths + 1] = path end end
	for path in next, got do if expected[path] == nil then paths[#paths + 1] = path end end
	if not paths[1] then return nil end
	table.sort(paths)
	local path = paths[1]
	local function words(text) return m2.outline((path == "" and "" or path .. " = ") .. (text or "nothing")) end
	return words(expected[path]), ("%s (%d different)"):format(words(got[path]), #paths)
end

---------------------------------------------------------------------------------------------------------------------
-- The titles, in the order of the report
---------------------------------------------------------------------------------------------------------------------
local T = { early = "client: the saved variables while the files of the addon run", odd = {} }
local titles = { T.early }
local function title(text)
	titles[#titles + 1] = text
	return text
end
local function eachHow(text)
	local out = {}
	for _, how in ipairs(HOWS) do out[how] = title(text .. ", " .. AFTER[how]) end
	return out
end
for _, place in ipairs(PLACES) do
	place.there = eachHow("client: what was saved is there at ADDON_LOADED, " .. place.name)
end
for _, place in ipairs(PLACES) do
	local where = ", " .. place.name
	place.fresh = title("module: a first start writes the data and its number" .. where)
	place.rises = title("module: data of schema 1 is brought to 2" .. where)
	place.stays = title("module: it is still at 2 at the next start, and no step runs" .. where)
	place.copy = title("module: an older version gets newer data as a copy, read-only" .. where)
	place.kept = eachHow("module: newer data is as it was after an older version used it" .. where)
	place.finds = title("module: the newer version finds its data again" .. where)
end
T.fails = title("module: a step that raises makes the data read-only")
T.failsKept = title("module: the old data is as it was after a step that raised, at the next start")
T.repaired = title("module: a corrected step repairs it at the next start")
T.ace = title("module: AceDB reads newer data in the copy")
T.aceKept = eachHow("module: newer data is as it was after an older version with AceDB used it")
T.exit = {}
for _, event in ipairs({ "PLAYER_LOGOUT", "ADDONS_UNLOADING" }) do
	T.exit[event] = eachHow("client: a value written at " .. event .. " is saved")
end
T.copyTime = title("client: time to copy 182,000 values, as at each start with newer data")
T.stepTime = title("client: time to migrate 182,000 values")

---------------------------------------------------------------------------------------------------------------------
-- The versions of the invented addon
---------------------------------------------------------------------------------------------------------------------
local function open(name, schema, steps, field)
	ran = 0
	return LibStub("AzerothLib-Store-1.0"):Open(name, { schema = schema, steps = steps, field = field })
end

local function said(store) return ("readOnly %s, found %s, %d step(s)"):format(tostring(store.readOnly), tostring(store.found), ran) end

-- One check on the store and on what the global holds.
local function judge(state, name, store, wanted, expected, global)
	local expectedText, got = differs(expected, _G[global])
	local now = said(store)
	session.check(state, name, now == wanted and not expectedText, wanted .. (expectedText and ", " .. expectedText or ""),
		now .. (got and ", " .. got or ", the data as expected"))
end

-- A session of the second version and its player on data it must not save
local function use(data)
	data.volume, data.future, data.added = 1, nil, { 1 }
	if type(data.window) == "table" then data.window.x = 99 end
	if type(data.list) == "table" then data.list[1] = "changed" end
end

local function older(state, place)
	session.try(state, place.copy, function()
		local store = open(place.newer, 2, STEPS)
		store:Fill(DEFAULTS)
		store:SetAside("mode", "changed")
		use(store.data)
		judge(state, place.copy, store, "readOnly newer, found 3, 0 step(s)", state.keep[place.newer], place.newer)
	end)
end

local function olderAce(state)
	if state.noAce then return end
	local AceDB = LibStub("AceDB-3.0", true)
	session.try(state, T.ace, function()
		local store = open(ACE, 2, { toFirst, toFirst }, "global.schema")
		local ok, db = pcall(function()
			local made = AceDB:New(store.data, { profile = { rollSeconds = 30, theme = "dark" }, global = { list = {} } }, true)
			return made.profile and made
		end)
		if not ok or not db then
			state.noAce = "AceDB-3.0 does not open here: " .. m2.outline(db)
			return
		end
		local seconds = db.profile.rollSeconds      -- read: what AceDB never saw it does not clean
		db.profile.theme, db.global.added = "light", 1
		local expected, got = differs(state.keep[ACE], _G[ACE])
		local now = said(store) .. ", rollSeconds " .. tostring(seconds)
		local wanted = "readOnly newer, found 3, 0 step(s), rollSeconds 30"
		session.check(state, T.ace, now == wanted and not expected, wanted .. (expected and ", " .. expected or ""),
			now .. (got and ", " .. got or ""))
	end)
end

---------------------------------------------------------------------------------------------------------------------
-- The values that may spoil a file
---------------------------------------------------------------------------------------------------------------------
local NAN = 0 / 0
local ODDS = {
	{ "third", "1/3", function() return 1 / 3 end },
	{ "large", "2^53", function() return 2 ^ 53 end },
	{ "signs", "a text with a new line, quotes, |, \\ and an accent", function() return "a\nb\"c'd|e\\f\195\168" end },
	{ "twice", "one table met twice", function() local t = { 1 } return { t, t } end },
	{ "code", "a function", function() return function() end end },
	{ "inside", "a table inside itself", function() local t = { n = 1 } t.me = t return t end },
	{ "nan", "NaN", function() return NAN end },
	{ "infinite", "an infinite number", function() return math.huge end },
	{ "minus", "an infinite number below 0", function() return -math.huge end },
	{ "secret", "a secret number", function()
		m2.findSecrets()
		return m2.secrets.number and m2.secrets.number.value
	end },
}
for _, odd in ipairs(ODDS) do T.odd[odd[1]] = title("client: what comes back of " .. odd[2]) end
T.group = title("client: a file with all of these together can be read")
T.again = title("client: the file of the character is written again after one that could not be read")
local ALL = {}
for _, odd in ipairs(ODDS) do ALL[#ALL + 1] = odd[1] end
-- asked only when the file with all of them could not be read
local SINGLES = { { "third", "large", "signs", "twice", "code", "inside" }, { "nan" }, { "infinite", "minus" }, { "secret" } }

local function describe(id, value)
	if type(value) == "nil" then return "nothing" end
	if m2.secret(value) then return "a secret " .. type(value) end
	if id == "third" or id == "large" then
		local was = id == "third" and 1 / 3 or 2 ^ 53
		return value == was and "the same number" or type(value) == "number" and ("%.17g"):format(value) or type(value)
	elseif id == "signs" then
		return value == ODDS[3][3]() and "the same text" or "a different " .. type(value)
	elseif id == "twice" and type(value) == "table" then
		return type(value[1]) == "table" and type(value[2]) == "table"
			and (value[1] == value[2] and "one table, still met twice" or "two tables") or "a part of it"
	elseif id == "inside" and type(value) == "table" then
		return "a table, and in it " .. (value.me == value and "itself" or type(value.me) == "table" and "another table" or "nothing")
	elseif type(value) == "number" then
		if value ~= value then return "NaN" end
		return value == math.huge and "infinite" or value == -math.huge and "infinite below 0" or ("the number %.17g"):format(value)
	end
	return "a " .. type(value) .. (type(value) == "string" and ": " .. m2.outline(value) or "")
end

-- Puts the next group of values in the file. What this client cannot make is left out, and a group of nothing else too.
local function writeOdd(state)
	state.group = nil
	while state.queue[1] and not state.group do
		local group, out, have = table.remove(state.queue, 1), { here = true }, {}
		for _, odd in ipairs(ODDS) do
			for _, id in ipairs(group) do
				local value
				if id == odd[1] then value = odd[3]() end
				if type(value) ~= "nil" then out[id], have[#have + 1] = value, id
				elseif id == odd[1] then session.skip(state, T.odd[id], "this client gives no such value") end
			end
		end
		if have[1] then
			state.group, state.all = have, group == ALL
			_G[CHARACTER.plain], _G[ODD] = plain(), out
		end
	end
	if not state.group then session.skip(state, T.again, "every file could be read") end
end

local function readOdd(state)
	local group, value = state.group, _G[ODD]
	if not group then return end
	local before = _G[CHARACTER.plain] ~= nil
	if state.spoiled then
		session.fact(state, T.again, before and "yes" or "no, or the next one could not be read either")
		state.spoiled = nil
	end
	if type(value) == "table" and value.here == true then
		if state.all then session.fact(state, T.group, "yes") end
		for _, id in ipairs(group) do session.fact(state, T.odd[id], describe(id, value[id])) end
	else
		state.spoiled = true
		local how = ("the variable was %s, another one of the same file was %s"):format(
			type(value) == "nil" and "not there" or "a " .. type(value), before and "there" or "not there either")
		if state.all then
			session.fact(state, T.group, "no: " .. how)
			for i, single in ipairs(SINGLES) do state.queue[i] = single end
			ns.say("one of the values spoils the file of the character, which holds nothing else: a few more /reload tell which")
		else
			for _, id in ipairs(group) do session.fact(state, T.odd[id], "THE FILE COULD NOT BE READ: " .. how) end
		end
	end
	_G[ODD] = nil
end

-----------------------------------------------------------------------------------------------------------------
-- How long a large copy takes. LARGE is no saved variable.
---------------------------------------------------------------------------------------------------------------------
local function measure(state, name, schema, steps, wanted)
	if type(debugprofilestop) ~= "function" then return session.skip(state, name, "this client has no debugprofilestop") end
	local ok, text = pcall(function()
		local before = debugprofilestop()
		local store = open(LARGE, schema, steps)
		local after = debugprofilestop()
		return ("%.0f ms"):format(after - before) .. (store.readOnly == wanted and "" or ", but readOnly " .. tostring(store.readOnly))
	end)
	session.fact(state, name, ok and text or "it could not be done: " .. m2.outline(text))
end

local function timing(state, done)
	local people = {}
	for i = 1, ns.storeRecords or BIG do people[i] = { a = i, b = 2, c = "words", d = true, e = 5, f = 0.5 } end
	_G[LARGE] = { schema = 3, people = people }
	-- each in a frame of its own
	ns.later(0, function()
		measure(state, T.copyTime, 2, STEPS, "newer")
		ns.later(0, function()
			measure(state, T.stepTime, 4, { [4] = toFirst }, nil)
			_G[LARGE] = nil
			done()
		end)
	end)
end

---------------------------------------------------------------------------------------------------------------------
-- The part
---------------------------------------------------------------------------------------------------------------------
local pending = {}       -- what loaded() saw and arrived() writes, once it is known how the client started
local function later(fn) pending[#pending + 1] = fn end

local function keptAs(state, name, byHow)
	local expected, got = differs(state.keep[name], _G[name])
	later(function(how) session.check(state, byHow[how], not expected, expected, got or "the same") end)
end

local part = { key = "store", title = "Store", titles = titles,
	help = "of those only the checks of Store: saved data of an older and a newer version of an addon" }

function part.begin(state, done)
	state.n, state.seen, state.lost, state.exit, state.keep = 0, {}, {}, {}, {}
	local function put(name, value)
		_G[name], state.keep[name] = value, lines(value)
	end
	for _, place in ipairs(PLACES) do
		put(place.plain, plain())
		put(place.newer, newer())
		_G[place.up] = nil
		local expected = first()
		expected.schema = 1
		state.keep[place.up] = lines(expected)
		session.try(state, place.fresh, function()
			local store = open(place.up, 1, { toFirst })
			store:Fill(first())
			judge(state, place.fresh, store, "readOnly nil, found nil, 0 step(s)", state.keep[place.up], place.up)
		end)
		-- whatever the module wrote, the next start finds what it should have written
		if differs(state.keep[place.up], _G[place.up]) then _G[place.up] = expected end
	end
	local old = first()
	old.schema = 1
	put(FAILS, old)
	put(ACE, newerAce())
	_G[ODD] = nil
	done()
end

local function up(state, place)
	if state.n == 1 then
		session.try(state, place.rises, function()
			local before = _G[place.up]
			local store = open(place.up, 2, STEPS)
			-- before the defaults: Fill writes the number too, and would hide a migration that does not
			local bare = second(10)
			bare.mode, bare.window.shown = nil, nil
			judge(state, place.rises, store, "readOnly nil, found 1, 1 step(s)", lines(bare), place.up)
			store:Fill(DEFAULTS)
			judge(state, place.rises, store, "readOnly nil, found 1, 1 step(s)", lines(second(10)), place.up)
			if store.data ~= before or _G[place.up] ~= before then
				session.check(state, place.rises, false, "the same table as before", "another table")
			end
			store.data.window.x = 30      -- the player moves the window
		end)
		state.keep[place.up] = lines(second(30))
	elseif state.n == 2 then
		session.try(state, place.stays, function()
			local expected, got = differs(state.keep[place.up], _G[place.up])
			if expected then return session.check(state, place.stays, false, expected, got) end
			local store = open(place.up, 2, STEPS)
			store:Fill(DEFAULTS)
			judge(state, place.stays, store, "readOnly nil, found 2, 0 step(s)", state.keep[place.up], place.up)
		end)
	end
end

local function fails(state)
	if state.n == 1 then
		session.try(state, T.fails, function()
			local store = open(FAILS, 2, BROKEN)
			store:Fill(DEFAULTS)
			use(store.data)
			judge(state, T.fails, store, "readOnly failed, found 1, 1 step(s)", state.keep[FAILS], FAILS)
		end)
	elseif state.n == 2 then
		local expected, got = differs(state.keep[FAILS], _G[FAILS])
		session.check(state, T.failsKept, not expected, expected, got or "the same")
		session.try(state, T.repaired, function()
			local store = open(FAILS, 2, STEPS)
			store:Fill(DEFAULTS)
			judge(state, T.repaired, store, "readOnly nil, found 1, 1 step(s)", lines(second(10)), FAILS)
		end)
	end
end

function part.loaded(state)
	pending = {}
	if state.closed then return readOdd(state) end
	state.n = state.n + 1
	session.fact(state, T.early, table.concat(early, ", "))
	for _, event in ipairs({ "PLAYER_LOGOUT", "ADDONS_UNLOADING" }) do
		local saved = state.exit[event] == state.n - 1
		later(function(how)
			local name = T.exit[event][how]
			if session.missing[event] then return session.skip(state, name, "this client does not know the event") end
			session.fact(state, name, saved and "yes" or "no, or the event did not come")
		end)
	end
	for _, place in ipairs(PLACES) do
		local there, got = differs(state.keep[place.plain], _G[place.plain])
		if there then state.lost[place.name] = true end
		later(function(how)
			session.check(state, place.there[how], not there, there, got or "the same")
		end)
		-- without what the client should have given back, nothing can be said of the module
		if not state.lost[place.name] then
			up(state, place)
			if state.n > 1 then keptAs(state, place.newer, place.kept) end
			older(state, place)
		end
	end
	if state.lost.account then return end
	fails(state)
	if state.n > 1 then keptAs(state, ACE, T.aceKept) end
	olderAce(state)
end

function part.arrived(state, how)
	for _, fn in ipairs(pending) do fn(how) end
	pending = {}
	if state.n > 1 then state.seen[how] = true end
end

-- Lines that could not be looked at say why.
local function explain(state)
	for _, place in ipairs(PLACES) do
		if state.lost[place.name] then
			local why = "the saved data of the " .. place.name .. " did not come back (another character?)"
			for _, name in ipairs({ place.rises, place.stays, place.copy, place.kept.reload, place.kept.login, place.finds }) do
				session.skip(state, name, why)
			end
		end
	end
	if state.lost.account then
		for _, name in ipairs({ T.fails, T.failsKept, T.repaired, T.ace, T.aceKept.reload, T.aceKept.login }) do
			session.skip(state, name, "the saved data of the account did not come back")
		end
	end
	if state.noAce then
		-- nobody used that data: that it did not change says nothing
		for i = #state.lines, 1, -1 do
			local name = state.lines[i].title
			if name == T.aceKept.reload or name == T.aceKept.login or name == T.ace then table.remove(state.lines, i) end
		end
		for _, name in ipairs({ T.ace, T.aceKept.reload, T.aceKept.login }) do session.skip(state, name, state.noAce) end
	end
end

function part.work(state, done)
	if state.closed then
		writeOdd(state)
		return done()
	end
	if not (state.seen.reload and state.seen.login) then return done() end
	for _, place in ipairs(PLACES) do
		if not state.lost[place.name] then
			session.try(state, place.finds, function()
				local store = open(place.newer, 3)
				judge(state, place.finds, store, "readOnly nil, found 3, 0 step(s)", state.keep[place.newer], place.newer)
			end)
		end
	end
	explain(state)
	timing(state, function()
		state.closed, state.queue = true, { ALL }
		writeOdd(state)
		done()
	end)
end

function part.needs(state)
	if state.closed then return state.group and "reload" or nil end
	if not state.seen.reload then return "reload" end
	return "login"
end

function part.leaving(state, event)
	if not state.closed then state.exit[event] = state.n end
end

function part.over(state)
	for _, place in ipairs(PLACES) do _G[place.plain], _G[place.up], _G[place.newer] = nil, nil, nil end
	_G[FAILS], _G[ACE], _G[ODD], _G[LARGE] = nil, nil, nil, nil
	state.keep = nil
end

session.add(part)
