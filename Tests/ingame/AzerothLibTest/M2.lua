-- /aztest m2: runs the checks of Safe, Client and Report and shows their report, apart from the one of M1. Nothing in it
-- is a name: every text of the client goes through Forms.lua. Its only message is the short one of M2Client.lua.
local _, ns = ...
local m2 = ns.m2

local SECONDS = 3     -- for the echo of the message, the timers and the roster of the guild
local running = false

local function inFight() return m2.yes(InCombatLockdown) end

-- A check that breaks on this client is listed in the report and stops no other one.
local broken = {}

local function step(name, fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok then broken[name] = ("[failed] module: the checks of %s ran to their end: no: %s"):format(name, m2.outline(err)) end
end

-- The lines that say "module:" are what the library promises; the others are what the client does.
local function counted(body)
	local modules, all = {}, {}
	for _, line in ipairs(body) do
		local status = line:match("^%[([%a ]+)%] ")
		if status then
			all[status] = (all[status] or 0) + 1
			if line:find("^%[[%a ]+%] module: ") then modules[status] = (modules[status] or 0) + 1 end
		end
	end
	return modules, all
end

function m2.counts(out, body)
	local modules, all = counted(ns.plain(body))
	out[#out + 1] = ("== Module checks: %d passed, %d failed, %d not run =="):format(modules.passed or 0, modules.failed or 0,
		modules["not run"] or 0)
	out[#out + 1] = ("With the facts about the client: %d passed, %d failed, %d not run, %d facts"):format(all.passed or 0,
		all.failed or 0, all["not run"] or 0, all.fact or 0)
end

function m2.reportText()
	local out, body = {}, {}
	ns.versions(out)
	out[1] = out[1] .. ", part M2 (Safe, Client, Report)"
	out[#out + 1] = ("Asked %d time(s) since the addon loaded"):format(m2.asked)
	for _, part in ipairs({ { "Safe", m2.write, m2.safe }, { "Client", m2.clientReport }, { "Report", m2.write, m2.report } }) do
		body[#body + 1] = ""
		body[#body + 1] = "== " .. part[1] .. " =="
		step("the report of " .. part[1], part[2], body, part[3])
	end
	for _, line in pairs(broken) do body[#body + 1] = line end
	m2.counts(out, body)
	for _, line in ipairs(body) do out[#out + 1] = line end
	return ns.join(out)
end

local function finish(done)
	running = false
	step("Report", m2.reportLater)
	if done then return done() end
	if inFight() then return ns.say("recorded; type /aztest m2 again after the fight") end
	ns.publish("m2", m2.reportText())
end

-- done: called at the end in place of the window. inCombat: what to say after what is recorded in a fight.
-- false when the checks are already running.
function m2.run(done, inCombat)
	if running and not inFight() then
		ns.say("the checks of M2 are already running")
		return false
	end
	m2.asked = m2.asked + 1
	local fight = inFight()
	step("the guild roster", m2.askRoster)
	step("Client", m2.clientNow)
	step("the test message", m2.ping)
	step("Safe", m2.safeChecks, fight)
	-- in a fight only what needs one: a report takes a while to make
	if fight then return ns.say(inCombat or "recorded in combat; type /aztest m2 again after the fight") end
	running = true
	step("the errors of Report", m2.reportChecks)
	ns.say("checking, a few seconds...")
	if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
		ns.later(SECONDS, function() finish(done) end)
	else
		finish(done)
	end
end

function m2.showText()
	local text = m2.madeText()
	if not text then return ns.say("type /aztest m2 first") end
	ns.show("LOOK ONLY, DO NOT PASTE IN PUBLIC: this is what is being checked, and it may hold your names.\n"
		.. "Search it for your account, character, realm and guild.\n\n" .. text)
end
