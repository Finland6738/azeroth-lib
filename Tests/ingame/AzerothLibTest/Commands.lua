-- /aztest. Every message this addon sends comes from one of these commands, or answers one after /aztest listen.
local _, ns = ...

local HELP = {
	"/aztest go - everything, from one command: type it once, then do what the line NEXT says",
	"/aztest all - everything one client can check, about 6 minutes, in one report; /aztest all report shows it again",
	"/aztest solo - only the messages, sent to your guild and read back by this client",
	"/aztest check - the checks of this client, nothing is sent",
	"/aztest report - the window with the text to copy",
	"/aztest listen [off] - answer the test messages of others",
	"/aztest send <where> - 1, 5 and 20 KB, one of each priority",
	"/aztest two <where> - 20 KB and 5 KB of two priorities at once",
	"/aztest queue <where> - one message replaced and one cancelled while they wait",
	"/aztest probe <where> - single pieces around 255 bytes",
	"/aztest use comm|ace - send and receive the test messages with Comm or with AceComm-3.0",
	"/aztest reset - forget the results, and the checks that go on over a /reload",
	"/aztest m2 - the checks of Safe, Client and Report, and the window with their report",
	"/aztest m2 text - a report made by the module Report: to look at, not to paste",
	"/aztest session - the checks that go on over a /reload and a login: type it once, then do what the line NEXT says",
	"/aztest session report - what they found so far",
	"<where> is: party, guild, raid, or whisper <name>",
}

local SEND = { send = ns.sendSizes, two = ns.sendTwo, queue = ns.sendQueue, probe = ns.sendProbe }

local function help()
	for _, line in ipairs(HELP) do ns.say(line) end
	ns.session.help()
end

local commands = {}

function commands.go() ns.go() end

function commands.check()
	local started = ns.runChecks(function()
		ns.say("checks done; fight something, then type /aztest report for the combat lines")
		ns.publish("check", ns.report())
	end)
	ns.say(started and "checking, a few seconds..." or "the checks are already running")
end

function commands.report() ns.publish("report", ns.report()) end

function commands.solo()
	ns.solo.run(function() ns.outOfCombat(function() ns.publish("solo", ns.report()) end) end)
end

function commands.all(rest)
	if rest:lower() == "report" then return ns.allReport() end
	ns.all()
end

function commands.m2(rest)
	if rest:lower() == "text" then return ns.m2.showText() end
	ns.m2.run()
end

function commands.session(rest)
	if rest:lower() == "report" then return ns.session.show() end
	ns.session.start()
end

function commands.listen(rest)
	ns.listen(rest:lower() ~= "off")
	ns.say(ns.exchange.listening and "answering test messages; /aztest listen off stops" or "not answering any more")
end

function commands.use(rest)
	local name = rest:lower()
	if name ~= "comm" and name ~= "ace" then return help() end
	if ns.useEngine(name) then
		ns.say("test messages now go with " .. (name == "ace" and "AceComm-3.0" or "AzerothLib Comm"))
	end
end

function commands.reset()
	ns.results = {}
	ns.clearCombat()
	ns.clearExchange()
	ns.solo.reset()
	ns.clearAll()
	ns.session.forget()
	ns.play.stop()
	ns.say("results forgotten")
end

local function handle(line)
	local word, rest = (line or ""):match("^%s*(%S*)%s*(.-)%s*$")
	word = word:lower()
	if commands[word] then return commands[word](rest) end
	if ns.session.part(word) then return ns.session.start(word) end      -- one part of the session, by its key
	local send = SEND[word]
	if not send then return help() end
	local dist, target = ns.parseWhere(rest)
	if not dist then return ns.say("where? party, guild, raid, or whisper <name>") end
	local ok, why = send(dist, target)
	if ok then ns.say("sending to " .. dist .. "; /aztest report shows how it went") else ns.say(why) end
end

SLASH_AZEROTHLIBTEST1 = "/aztest"
SlashCmdList.AZEROTHLIBTEST = function(line)
	local word = (line or ""):match("^%s*(%S*)"):lower()
	ns.guard("/aztest " .. ((commands[word] or SEND[word] or ns.session.part(word)) and word or ""), handle)(line)
end

ns.say("loaded: /aztest")
