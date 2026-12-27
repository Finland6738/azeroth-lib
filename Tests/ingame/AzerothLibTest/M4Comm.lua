-- The part of Comm (docs/adr/0012, "To check in the game") in /aztest session: a long BULK message to the guild and, right
-- behind it, a short ALERT one, both read back from the guild; then a whisper to oneself while the long one is still
-- leaving. 28 short addon messages that no player sees, and no start of the game is needed.
local _, ns = ...
local m2, session = ns.m2, ns.session
local Comm = LibStub("AzerothLib-Comm-1.0")

local PREFIX = "AzLibQueue"
local SIZE = 6 * ns.KB
local PATIENCE = 60      -- seconds for all of it; the limit of the client, as the wiki has it, gives 16
local GRACE = 5          -- seconds for a message to come back after its last piece left

m2.allow("Comm M4Comm AzLibQueue ALERT BULK whisper guild")

local titles = {}
local function title(text) titles[#titles + 1] = text return text end
local T = {
	sent = title("module: a long BULK message and a short ALERT one behind it are sent"),
	whole = title("module: both come back from the guild, whole and once"),
	first = title("module: the short one comes back before the long one"),
	short = title("client: when the short one came back"),
	long = title("client: when the long one came back"),
	whisper = title("client: a whisper to yourself while the long one leaves"),
}

-- of this run, in memory only: { long, short, whisper = { text, result, at, n } }
local now, registered

local function heard(text, dist, sender)
	if not now then return end
	for _, one in pairs(now) do
		if one.text == text then
			one.n, one.at = one.n + 1, one.at or GetTime()
			if one == now.short and not now.whisper then
				ns.remember(sender)
				now.whisper = { text = "w" .. text, n = 0, from = GetTime() }
				local whisper = now.whisper
				Comm:Send(PREFIX, whisper.text, "WHISPER", sender, "ALERT", function(result) whisper.result = result end)
			end
			return
		end
	end
end

local function after(one, from) return one.at and ("%.1f s"):format(one.at - from) or "never" end
local function answer(one) return one.result == nil and "none" or ns.codeName(one.result) end

local part = { key = "comm", title = "Comm", titles = titles,
	help = "of those only the checks of Comm: 28 short addon messages to your guild and to yourself, that no player sees" }

function part.begin(state, done)
	local function skip(why)
		for _, name in ipairs(titles) do session.skip(state, name, why) end
		done()
	end
	if not m2.yes(IsInGuild) then return skip("you are in no guild") end
	if not registered then
		local ok, why = Comm:Register(PREFIX, ns.guard("a message received", heard))
		if not ok then return skip("Comm did not register the prefix: " .. why) end
		registered = true
	end
	local run = ("%d:%d:"):format(math.random(100000, 999999), math.floor(GetTime() * 1000) % 10000)
	local from = GetTime()
	local long, short = { text = run .. ns.body(SIZE, 7), n = 0 }, { text = run .. "short", n = 0 }
	now = { long = long, short = short }
	Comm:Send(PREFIX, long.text, "GUILD", nil, "BULK", function(result) long.result, long.left = result, GetTime() end)
	Comm:Send(PREFIX, short.text, "GUILD", nil, "ALERT", function(result) short.result = result end)

	local function look()
		local whisper = now.whisper
		local waits = not (long.at and short.at and whisper and whisper.at)
		if waits and GetTime() - from < PATIENCE and not (long.left and GetTime() - long.left >= GRACE) then return ns.later(0.5, look) end
		now = nil
		session.check(state, T.sent, long.result == 0 and short.result == 0, "0 for both",
			("long %s, short %s"):format(answer(long), answer(short)))
		session.check(state, T.whole, long.n == 1 and short.n == 1, "each once", ("long %d, short %d"):format(long.n, short.n))
		session.check(state, T.first, short.at and long.at and short.at < long.at, "the short one first",
			("short after %s, long after %s"):format(after(short, from), after(long, from)))
		session.fact(state, T.short, after(short, from))
		session.fact(state, T.long, ("%s, %d bytes"):format(after(long, from), #long.text))
		session.fact(state, T.whisper, whisper and ("came back after %s; the answer %s"):format(after(whisper, whisper.from), answer(whisper))
			or "not sent: the short one did not come back")
		done()
	end
	ns.later(0.5, look)
end

-- All of it is done at the command.
function part.needs() return nil end

session.add(part)
