-- /aztest go: everything one client can check, from one command, over the starts it needs. It is /aztest session with four parts more:
-- /aztest all with its fight, /aztest m2 again after a /reload, a /reload in the middle of a message, and the example addon.
-- Then the owner plays, and Play.lua keeps what the example says. docs/checklists/M6.md is the page the owner has.
local _, ns = ...
local m2, session, play = ns.m2, ns.session, ns.play
local Comm = LibStub("AzerothLib-Comm-1.0")

local TRIES = 3          -- times /aztest all is begun again when a /reload stops it
local FIGHT = "fight anything for a few seconds, until the chat says that the fight was seen"
local GUILD_WAIT = 15    -- seconds after the login in which the client may not know the guild yet

---------------------------------------------------------------------------------------------------------------------
-- What must pass in a report of /aztest all or /aztest m2. The other lines are about the client: they correct a document
---------------------------------------------------------------------------------------------------------------------
local function musts(text)
	local failed, left, passed, other = {}, {}, 0, 0
	local every, only, second = false, nil, false      -- second: in the report of M2, where a line that must pass says "module:"
	for line in (text .. "\n"):gmatch("([^\n]*)\n") do
		local heading, title = line:match("^%-%- (.*)$"), line:match("^== (.*)$")
		second = second or line:find("^== Module checks") ~= nil
		if second then every = false
		elseif heading then every, only = heading ~= "Client", heading == "Combat" and "AfterCombat" or nil
		elseif title then every, only = title:find("^One client") ~= nil, nil end
		local status, rest = line:match("^%[([%a ]+)%] (.*)$")
		if status and status ~= "fact" then
			local must = rest:find("^module: ") or every and (not only or rest:find(only, 1, true) == 1)
			if not must then other = other + (status == "failed" and 1 or 0)
			elseif status == "passed" then passed = passed + 1
			else
				local list = status == "failed" and failed or left
				list[#list + 1] = rest:sub(1, 90)
			end
		end
	end
	return { failed = failed, left = left, passed = passed, other = other }
end

local function named(list) return #list == 0 and "none" or #list .. ": " .. table.concat(list, " | ", 1, math.min(3, #list)) end

---------------------------------------------------------------------------------------------------------------------
-- /aztest all
---------------------------------------------------------------------------------------------------------------------
local W = { failed = "module: what must pass in /aztest all passed", left = "module: nothing that must pass in /aztest all was left out",
	client = "client: lines of /aztest all that are not as the documents say", tries = "client: times /aztest all was begun" }

session.add({
	key = "whole", title = "Everything of /aztest all", titles = { W.failed, W.left, W.client, W.tries }, guided = true,
	limit = false,      -- it waits for a fight: when, only the player knows
	help = "of /aztest go only /aztest all",
	begin = function(state, done)
		state.tries = (state.tries or 0) + 1
		if state.tries > TRIES then
			for _, title in ipairs({ W.failed, W.left }) do session.skip(state, title, "stopped by a /reload " .. TRIES .. " times") end
			return done()
		end
		session.tell("wait, about 10 seconds")
		local function try()
			local ran = ns.all({ ask = session.tell, fight = FIGHT, done = function(text)
				ns.keep("all", text)
				local found = musts(text)
				session.check(state, W.failed, #found.failed == 0 and found.passed > 0, "no line failed", found.passed .. " passed, failed: " .. named(found.failed))
				if #found.left == 0 then session.check(state, W.left, true, "", "none was left out")
				else session.skip(state, W.left, named(found.left)) end
				session.fact(state, W.client, found.other)
				session.fact(state, W.tries, state.tries)
				done()
			end })
			if not ran then ns.later(10, try) end      -- one typed by hand is still running
		end
		try()
	end,
	needs = function() return nil end,
})

---------------------------------------------------------------------------------------------------------------------
-- The example addon
---------------------------------------------------------------------------------------------------------------------
local E = { on = "module: the example addon is on", back = {}, errors = {} }
local exampleTitles = { E.on }
for _, how in ipairs({ "reload", "login" }) do
	local after = how == "reload" and ", after a /reload" or ", after a login"
	E.back[how] = "module: the example addon finds its diary again" .. after
	E.errors[how] = "module: no error in the report the example addon made before it" .. after
	exampleTitles[#exampleTitles + 1], exampleTitles[#exampleTitles + 2] = E.back[how], E.errors[how]
end

-- Pages in its saved data, and what is counted in them: both only grow.
local function diary()
	local pages, sum = 0, 0
	local data = _G.AzerothLibExampleDB
	for _, character in pairs(type(data) == "table" and type(data.characters) == "table" and data.characters or {}) do
		for _, page in pairs(type(character) == "table" and type(character.days) == "table" and character.days or {}) do
			pages = pages + 1
			for _, field in ipairs({ "minutes", "fights", "deaths" }) do
				if type(page) == "table" and type(page[field]) == "number" then sum = sum + page[field] end
			end
		end
	end
	return pages, sum
end

session.add({
	key = "example", title = "The example addon", titles = exampleTitles, guided = true,
	help = "of /aztest go only the checks of the example addon",
	begin = function(state, done)
		session.check(state, E.on, play.hasExample(), "its command /azexample", play.hasExample() and "yes" or "it is not: it was not copied, or it is switched off")
		state.off, state.seen = not play.hasExample(), {}
		done()
	end,
	leaving = function(state, event)
		if event == "PLAYER_LOGOUT" then state.pages, state.sum = diary() end
	end,
	arrived = function(state, how) state.how = how end,
	work = function(state, done)
		local how = state.how
		if state.off or not how or not E.back[how] then return done() end
		state.seen[how] = true
		local pages, sum = diary()
		session.check(state, E.back[how], pages > 0 and pages >= (state.pages or 0) and sum >= (state.sum or 0),
			("%s page(s), %s things counted"):format(tostring(state.pages), tostring(state.sum)), ("%d page(s), %d things counted"):format(pages, sum))
		local last = play.lastExample()
		local clean = last ~= nil and last.text:find("== Errors: none ==", 1, true) ~= nil
		if last and last.fight then session.skip(state, E.errors[how], "the game was left in a fight")
		else session.check(state, E.errors[how], clean, "Errors: none", clean and "none" or last and (last.text:match("== Errors[^\n]*") or "no such line") or "no report") end
		done()
	end,
	needs = function(state)
		if state.off then return nil end
		return not state.seen.reload and "reload" or not state.seen.login and "login" or nil
	end,
})

---------------------------------------------------------------------------------------------------------------------
-- /aztest m2 once more, after a /reload
---------------------------------------------------------------------------------------------------------------------
local A = { failed = "module: what must pass in /aztest m2 passed again, after a /reload", left = "client: what it could not look at without a fight",
	made = "module: the text made by Report is saved, to be searched for the names of the folders" }

session.add({
	key = "again", title = "/aztest m2 after a /reload", titles = { A.failed, A.left, A.made }, guided = true,
	help = "of /aztest go only /aztest m2 after a /reload",
	begin = function(_, done) done() end,
	work = function(state, done)
		-- what the client says of the player just after the start is recorded first
		ns.later(12, function()
			ns.outOfCombat(function()
				local ran = m2.run(function()
					local text = m2.reportText()
					ns.keep("m2", text)
					local found = musts(text)
					state.over = true
					session.check(state, A.failed, #found.failed == 0 and found.passed > 0, "no line failed", found.passed .. " passed, failed: " .. named(found.failed))
					session.fact(state, A.left, named(found.left))
					-- it is saved only when the checks found no name of the player in it. The client does not know how the folder of the
					-- account is called: tools/read_game_report.py looks for that, after the game
					local made = #found.failed == 0 and m2.madeText()
					if made then ns.keep("made", made) end
					session.check(state, A.made, made, "a text", made and "yes" or "not saved: a check failed, or there is none")
					done()
				end)
				if ran == false then done() end      -- one typed by hand: at the next start
			end)
		end)
	end,
	needs = function(state) return not state.over and "any" or nil end,
})

---------------------------------------------------------------------------------------------------------------------
-- A /reload in the middle of a message. The last part: what it sends goes on leaving while the player types /reload
---------------------------------------------------------------------------------------------------------------------
local CUT = "AzLibCut"
local LONG, SHORT = 20 * ns.KB, ns.KB
local TIMES = 3          -- long messages, one after the other: a player who waits a little still cuts one
local BACK = 30          -- seconds for the later message to come back

local C = { cut = "client: a message was leaving at the /reload", whole = "module: after a /reload in the middle of a message the next one arrives whole, once" }
local leaves = false     -- a long message is leaving
local heard              -- texts that came back, of this start

local function register()
	return Comm:Register(CUT, ns.guard("a message received", function(text)
		if heard then heard[#heard + 1] = text end
	end), { maxBytes = 32 * ns.KB, onError = function(err) ns.caught("a message of the part cut", err) end })
end

session.add({
	key = "cut", title = "A /reload in the middle of a message", titles = { C.cut, C.whole }, guided = true,
	help = "of /aztest go only a /reload in the middle of a message, 20 to 60 KB to your guild",
	begin = function(state, done)
		local ok, why = m2.yes(IsInGuild), "you are in no guild"
		if ok then ok, why = register() end
		if not ok then
			for _, title in ipairs({ C.cut, C.whole }) do session.skip(state, title, tostring(why)) end
			state.over = true
			return done()
		end
		local function send(n)
			leaves = true
			Comm:Send(CUT, ns.body(LONG, n), "GUILD", nil, "BULK", function()
				leaves = false
				if n < TIMES then send(n + 1) end
			end)
		end
		send(1)
		ns.later(3, done)
	end,
	leaving = function(state)
		if state.cut == nil then state.cut = leaves end
	end,
	work = function(state, done)
		if state.over then return done() end
		state.over = true
		session.fact(state, C.cut, state.cut and "yes" or "no: it had left already")
		local ok, why = register()
		if not ok then
			session.check(state, C.whole, false, "the prefix", tostring(why))
			return done()
		end
		heard = {}
		local text = ("%d:"):format(math.random(100000, 999999)) .. ns.body(SHORT, 11)
		Comm:Send(CUT, text, "GUILD", nil, "NORMAL")
		local from = GetTime()
		local function look()
			if not heard[1] and GetTime() - from < BACK then return ns.later(0.5, look) end
			-- a moment more, for one that comes twice
			ns.later(2, function()
				local list = heard
				heard = nil
				session.check(state, C.whole, #list == 1 and list[1] == text, "it alone",
					#list == 1 and list[1] == text and "whole, once" or #list .. " message(s), the first " .. (list[1] == text and "whole" or "missing or another"))
				done()
			end)
		end
		look()
	end,
	needs = function(state) return not state.over and "reload" or nil end,
})

---------------------------------------------------------------------------------------------------------------------
-- The end: the errors that reached the game, the count, and the play
---------------------------------------------------------------------------------------------------------------------
local X = { game = "module: no error of the library reached the game", own = "module: no error of the test addon itself" }

session.add({
	key = "errors", title = "Errors", titles = { X.game, X.own }, guided = true, hidden = true,
	begin = function(_, done) done() end,
	needs = function() return nil end,
})

-- Called when no part needs a start any more, before the report is made.
local function errorLines(state)
	local n, text, hears = ns.heardErrors()
	if n == 0 and not hears then session.skip(state, X.game, "this client lets no addon hear them")
	else session.check(state, X.game, n == 0, "none", text) end
	local saved = ns.db().errors
	local own = type(saved) == "table" and #saved or 0
	session.check(state, X.own, own == 0, "none", own == 0 and "none" or own .. ", the first: " .. tostring(saved[1].text))
end

session.ended.go = function(run)
	errorLines(run.parts.errors)
	local text = session.report()
	ns.keep("go", text)
	local passed, failed, left = text:match("== Module checks: (%d+) passed, (%d+) failed, (%d+) not run ==")
	ns.say(("the checks are finished: %s passed, %s failed, %s not run. %s"):format(passed, failed, left,
		failed == "0" and left == "0" and "All is well." or "It is written down: go on all the same."))
	play.begin()
end

---------------------------------------------------------------------------------------------------------------------
-- The command
---------------------------------------------------------------------------------------------------------------------
local alone = false      -- the player was told that this character has no guild

function ns.go()
	if session.running() then return session.again() end
	if play.on() then
		ns.say("the checks are finished already.")
		return play.told()
	end
	if m2.yes(InCombatLockdown) then return ns.say("NEXT: end the fight, then type /aztest go again") end
	if not m2.yes(IsInGuild) and not alone then
		if ns.age() < GUILD_WAIT then
			ns.say("wait a moment, the game has just begun")
			return ns.later(GUILD_WAIT, function() if not session.running() then ns.go() end end)
		end
		alone = true
		ns.say("this character is in no guild: the messages cannot be checked with it.")
		return ns.say("NEXT: log in with a character that is in a guild and type /aztest go there. If you have none, type /aztest go once more here")
	end
	ns.db().errors, ns.errors = nil, {}
	ns.db().example = nil
	ns.hearErrors(true)
	session.start("go")
end
