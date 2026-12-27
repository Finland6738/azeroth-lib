-- Commands.lua: /azexample and the few words after it. The only place that writes in your chat.
local _, ns = ...

local HELP = "/azexample: today. /azexample all: all the days. /azexample guild: who else has it. /azexample report: a report to copy."
-- Said when you ask something, not by itself at the login: the addon stays quiet. Your addon should rather tell its player
-- at once, as the manual of Store shows.
local NOT_SAVED = {
	newer = "your diary was saved by a newer version of this addon: update it. Until then nothing new is saved.",
	failed = "your diary could not be brought to this version. It is safe, but nothing new is saved. Please report it.",
	damaged = "your saved diary is damaged. It was left as it is, and nothing new is saved. Please report it.",
}

local function sayAll(title, lines)
	ns.say(title)
	for _, line in ipairs(lines) do print("  " .. line) end
end

local commands = {}

commands[""] = function()
	local days, date = ns.days(), ns.date()
	sayAll("today", ns.dayLines(days and date and days[date]))
end

commands.all = function()
	local days = ns.days()
	if not days then return ns.say("nothing is written yet.") end
	if ns.jobs:Waiting("all days") then return ns.say("still counting.") end
	local job = ns.totalLines(days, function(lines, count) sayAll(count .. " day(s)", lines) end)
	if job and job:Waiting() then ns.say("counting: the total comes in a moment, after the fight if you are in one.") end
end

commands.guild = function()
	local lines = ns.guildLines()
	if not lines[1] then return ns.say("you have " .. ns.VERSION .. ". Nobody else was heard since the addon loaded.") end
	sayAll("you have " .. ns.VERSION .. ". Heard in the guild:", lines)
end

commands.report = function()
	-- making the report takes some milliseconds: not in a fight
	local later = false
	local function open() ns.show(ns.report:Text(), not later) end
	local waiting = ns.timers:AfterCombat(open, "report")
	if not waiting then
		open()      -- the client cannot say when the fight ends
	elseif waiting:Waiting() then
		later = true
		ns.say("the report opens when the fight ends.")
	end
end

ns.bus:On("COMMAND", function(line)
	local word = (line or ""):lower():match("^%s*(.-)%s*$")
	local command = commands[word]
	if not command then return ns.say(HELP) end
	local why = ns.readOnly()
	if why then ns.say(NOT_SAVED[why]) end
	command()
end)

SLASH_AZEXAMPLE1 = "/azexample"
SlashCmdList.AZEXAMPLE = function(line) ns.bus:Emit("COMMAND", line) end
