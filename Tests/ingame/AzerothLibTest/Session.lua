-- /aztest session: checks that go on over a /reload and a login, from one command. After each start the addon does its part
-- by itself and says in one line, "NEXT: ...", what the player does. What it knows is in the saved variable of the reports.
-- The checks are in parts, one for each module: M3Store.lua, M4Jobs.lua, M4Comm.lua, M4Texts.lua and M5Letters.lua. /aztest go is a session
-- with the parts of Go.lua too. A new part calls ns.session.add and changes nothing here; README.md says how ("A new part of the session").
local ADDON, ns = ...
local m2 = ns.m2

local WAIT = 3          -- seconds after the player is in the world
local LIMIT = 120       -- seconds a part may take for one step, when it does not say another number
local NEXT = {
	reload = "type /reload",
	login = "log out to the list of characters (/logout), then come back with the same character",
}
local URGENT = { any = 1, login = 2, reload = 3 }      -- which wish comes first

-- missing: events this client does not know. ended: name of a run -> fn(run), in place of the window at its end
local session = { missing = {}, ended = {} }
ns.session = session

local parts, byKey = {}, {}
local current            -- AzerothLibTestDB.run: { name, keys, asked, finished, parts = { [key] = the state of a part } }
local busy = false       -- a step is running, or about to
local wish               -- the latest "NEXT: ..."

function session.add(part)
	parts[#parts + 1], byKey[part.key] = part, part
end

function session.part(key) return byKey[key] end

function session.help()
	for _, part in ipairs(parts) do
		if not part.hidden then ns.say(("/aztest %s - %s"):format(part.key, part.help or "of those only the checks of " .. part.title)) end
	end
end

-- What the player does now: the line NEXT of the chat, and the answer when the command is typed again.
-- /aztest go says it again each minute while it holds: the chat scrolls, and a fight or the guild hides it.
local AGAIN = 60
local told = 0           -- how many were said: an older one is not repeated
function session.tell(text)
	wish, told = text, told + 1
	local this, run = told, current
	local function say()
		if this ~= told or wish ~= text or current ~= run or run and run.finished then return end
		ns.say("NEXT: " .. text)
		if run and run.name == "go" then ns.later(AGAIN, say) end
	end
	say()
end

function session.running() return current ~= nil and not current.finished end

function session.again() ns.say("already checking" .. (wish and ". NEXT: " .. wish or ", wait")) end

---------------------------------------------------------------------------------------------------------------------
-- The lines of a part, kept in its state: { title, status, value }. The value holds no name: use m2.outline when unsure.
---------------------------------------------------------------------------------------------------------------------
local function put(state, status, title, value)
	if m2.secret(value) then value = "a secret value" end
	value = tostring(value)
	for _, line in ipairs(state.lines) do
		if line.title == title then
			-- a failure stays, and what was seen is not taken back by a later start that could not look
			if line.status ~= "failed" and (status ~= "not run" or line.status == "not run") then
				line.status, line.value = status, value
			end
			return
		end
	end
	state.lines[#state.lines + 1] = { title = title, status = status, value = value }
end

function session.check(state, title, ok, expected, got)
	if ok then return put(state, "passed", title, got) end
	put(state, "failed", title, ("expected %s; came %s"):format(expected, got))
end
function session.fact(state, title, value) put(state, "fact", title, value) end
function session.skip(state, title, why) put(state, "not run", title, why) end
-- The lines of a state that was only tried go into the one that counts.
function session.keep(state, tried)
	for _, line in ipairs(tried.lines) do put(state, line.status, line.title, line.value) end
end

-- fn() as a check: when it raises, the line `title` fails and the others go on.
function session.try(state, title, fn)
	local ok, err = pcall(fn)
	if not ok then put(state, "failed", title, "expected no error; came " .. m2.outline(err)) end
end

---------------------------------------------------------------------------------------------------------------------
-- The parts, each on its own: one that breaks stops no other
---------------------------------------------------------------------------------------------------------------------
local function over(part, state)
	if state.done then return end
	state.done = true
	if part.over then pcall(part.over, state) end
end

local function broke(part, state, what)
	put(state, "failed", ("module: the checks of %s ran to their end"):format(part.title), what)
	over(part, state)
end

local function call(part, state, name, ...)
	if not part[name] then return true end
	local ok, a, b = pcall(part[name], state, ...)
	if ok then return true, a, b end
	broke(part, state, "no: " .. m2.outline(a))
	return false
end

-- fn(part, state) for the parts of this run that are not over
local function eachPart(run, fn)
	for _, key in ipairs(run.keys) do
		local part, state = byKey[key], run.parts[key]
		if part and state and not state.done then fn(part, state) end
	end
end

local function finish(run)
	run.finished = true
	ns.outOfCombat(function()
		if current ~= run then return end
		if session.ended[run.name] then return session.ended[run.name](run) end
		ns.publish(run.name, session.report())
		wish = "quit the game, or type /reload: only then is the report on the disk"
		ns.say("the checks are finished. NEXT: " .. wish)
	end)
end

local function ask(run)
	local kind, text
	eachPart(run, function(part, state)
		local ok, needs, how = call(part, state, "needs")
		if not ok then return end
		if not needs then return over(part, state) end
		if not kind or URGENT[needs] > URGENT[kind] then kind, text = needs, how end
	end)
	if not kind then return finish(run) end
	if kind == "any" then kind = "reload" end
	run.asked = kind
	session.tell(text or NEXT[kind])
end

-- One after the other: begin(state, done) for a part that has not begun, else work(state, done).
local function step(run)
	busy, wish = true, nil
	local at = 0
	local function nextPart()
		at = at + 1
		local key = run.keys[at]
		if not key then
			busy = false
			return ask(run)
		end
		local part, state = byKey[key], run.parts[key]
		local name = state and (state.begun and "work" or "begin")
		if not part or not state or state.done or not part[name] then return nextPart() end
		local ended = false
		local function done()
			if ended or current ~= run then return end
			ended = true
			state.begun = true
			nextPart()
		end
		-- a fight that began meanwhile ends first: it is no fault of the part
		ns.outOfCombat(function()
			if current ~= run then return end
			local limit = part.limit == nil and LIMIT or part.limit
			if limit then
				ns.later(limit, function()
					if ended or current ~= run then return end
					broke(part, state, ("no: still working after %d s"):format(limit))
					done()
				end)
			end
			if not call(part, state, name, done) then done() end
		end)
	end
	nextPart()
end

---------------------------------------------------------------------------------------------------------------------
-- The start of a run, and of the addon
---------------------------------------------------------------------------------------------------------------------
-- key: only that part, nil for all of them but the optional and the guided ones, "go" for these last too
function session.start(key)
	if current and not current.finished then
		return ns.say("already checking" .. (busy and ", wait" or ". NEXT: " .. tostring(wish)) .. " (/aztest reset forgets it)")
	end
	if m2.yes(InCombatLockdown) then return ns.say("type it again out of combat") end
	local run = { name = key or "session", keys = {}, parts = {} }
	for _, part in ipairs(parts) do
		if part.key == key or (not part.optional and (key == "go" or not key and not part.guided)) then
			run.keys[#run.keys + 1] = part.key
			run.parts[part.key] = { lines = {} }
		end
	end
	current, ns.db().run = run, run
	ns.say("the checks have begun: " .. (key == "go" and "about a minute" or "a few seconds") .. ", then do what the line NEXT says")
	step(run)
	if key == "go" and not wish then session.tell("stand still in a quiet place and wait, about a minute. The game stops for a moment: that is on purpose") end
end

function session.forget()
	if current and not current.finished then
		eachPart(current, over)
	end
	current, busy, wish, ns.db().run = nil, false, nil, nil
end

-- What was saved may be anything.
local function usable(run)
	if type(run) ~= "table" or type(run.name) ~= "string" or type(run.keys) ~= "table" or type(run.parts) ~= "table" then
		return false
	end
	for _, key in ipairs(run.keys) do
		local state = run.parts[key]
		if type(state) ~= "table" or type(state.lines) ~= "table" then return false end
	end
	return true
end

local events, entered = {}, false

function events.ADDON_LOADED(name)
	if name ~= ADDON then return end
	local run = ns.db().run
	if not usable(run) then return end
	current = run
	if run.finished then return end
	busy = true
	eachPart(run, function(part, state)
		if state.begun then call(part, state, "loaded") end
	end)
end

function events.PLAYER_ENTERING_WORLD(login, reload)
	if entered then return end
	entered = true
	local run = current
	if not run or run.finished then return end
	-- a client that does not say how it started: as it was asked
	local how = login == true and "login" or reload == true and "reload" or run.asked or "reload"
	eachPart(run, function(part, state)
		if state.begun then call(part, state, "arrived", how) end
	end)
	ns.say("the checks go on: wait " .. (run.name == "go" and "for the next line NEXT, up to a minute" or "a few seconds"))
	ns.later(WAIT, function()
		ns.outOfCombat(function()
			if current == run then step(run) end
		end)
	end)
end

local function leaving(event)
	return function()
		if not current or current.finished then return end
		eachPart(current, function(part, state)
			if state.begun then call(part, state, "leaving", event) end
		end)
	end
end
events.PLAYER_LOGOUT, events.ADDONS_UNLOADING = leaving("PLAYER_LOGOUT"), leaving("ADDONS_UNLOADING")

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", ns.guard("an event", function(_, event, ...) events[event](...) end))
for event in pairs(events) do
	if not pcall(frame.RegisterEvent, frame, event) then session.missing[event] = true end
end

---------------------------------------------------------------------------------------------------------------------
-- The report
---------------------------------------------------------------------------------------------------------------------
local function write(out, state, title, missing)
	for _, line in ipairs(state.lines) do
		if line.title == title then
			out[#out + 1] = ("[%s] %s: %s"):format(line.status, title, line.value)
			return
		end
	end
	if missing then out[#out + 1] = ("[not run] %s: %s"):format(title, missing) end
end

-- The titles a part names come in its order, each with a line even when nothing was recorded for it; then the others.
function session.report()
	local run = current
	if not run then return nil end
	local out, body = {}, {}
	ns.versions(out)
	out[1] = out[1] .. ", checks over several starts: " .. run.name
	for _, key in ipairs(run.keys) do
		local part, state = byKey[key], run.parts[key]
		body[#body + 1] = ""
		body[#body + 1] = "== " .. (part and part.title or "a part this addon does not have") .. " =="
		local listed = {}
		for _, title in ipairs(part and part.titles or {}) do
			listed[title] = true
			write(body, state, title, "the checks ended, or were read, before it")
		end
		for _, line in ipairs(state.lines) do
			if not listed[line.title] then write(body, state, line.title) end
		end
	end
	m2.counts(out, body)
	for _, line in ipairs(body) do out[#out + 1] = line end
	return ns.join(out)
end

function session.show()
	local text = session.report()
	if not text then return ns.say("type /aztest session first") end
	ns.outOfCombat(function() ns.publish(current and current.name or "session", text) end)
end
