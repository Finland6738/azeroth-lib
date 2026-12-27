-- /aztest hands: the two questions of docs/adr/0010 that need a hand outside the game, 9 (the client ended by force) and
-- 8 (a saved file that cannot be read). Optional, so not in /aztest session. Only the file of the character is touched.
local _, ns = ...
local session = ns.session

local HAND = "AzerothLibTestCharHand"      -- { word = ... }: which of the files the client gave back
local END = "end the game by force: Ctrl+Shift+Esc, find the game in the Task Manager, End task. Then start it and log in with the same character"
local BREAK = "quit the game, break the file of this character as line 2.3 of docs/checklists/M3.md says, start the game and log in with the same character"

local T = { ended = "client: what is left after the game was ended by force",
	broken = "client: what an addon gets when its file cannot be read",
	again = "client: the file is written again after that" }

local part = { key = "hands", title = "By hand", optional = true, titles = { T.ended, T.broken, T.again },
	help = "optional: the game ended by force, and a saved file that cannot be read; docs/checklists/M3.md says what to do" }

local came                   -- the word this start found, false for none
local function write(word) _G[HAND] = { word = word } end
local function clock() return type(time) == "function" and time() or 0 end

function part.begin(state, done)
	state.phase, state.exits = "first", 0
	write("first")
	done()
end

function part.loaded()
	local hand = _G[HAND]
	came = type(hand) == "table" and hand.word or type(hand) ~= "nil" and "a " .. type(hand) or false
end

local arrive = {}

-- The state on the disk is that of the last normal exit: after an end by force it says "first" once more.
function arrive.first(state, how)
	if how == "reload" and state.exits == 1 then
		return write("second")      -- only in memory: is it there after the game was ended?
	end
	if came == "second" then
		if state.exits > 1 then
			session.skip(state, T.ended, "the game was closed in the normal way: /aztest hands again, if you like")
		else
			session.fact(state, T.ended, "also what was written after the last /reload, without a PLAYER_LOGOUT")
		end
	elseif came == "first" then
		session.fact(state, T.ended, ("what was saved at the last /reload, %d s before; nothing written after it")
			:format(clock() - (state.at or 0)))
	else
		session.fact(state, T.ended, "nothing: the file of the character gave " .. (came or "no variable"))
	end
	state.phase = "second"
	write("third")
end

function arrive.second(state)
	if came == "third" then
		session.skip(state, T.broken, "the file could be read: it was not broken, or not that one")
		session.skip(state, T.again, "the file could be read")
		state.phase = "end"
		return
	end
	local older = came == "first" or came == "second"
	session.fact(state, T.broken, not came and "nil, as at a first start" or older and "an older copy of the file" or came)
	state.phase = "third"
	write("fourth")
end

function arrive.third(state)
	session.fact(state, T.again, came == "fourth" and "yes" or "no: what was written did not come back")
	state.phase = "end"
end

function part.arrived(state, how) arrive[state.phase](state, how) end

function part.needs(state)
	if state.phase == "first" then
		if state.exits == 0 then return "reload" end
		return "login", END
	elseif state.phase == "second" then return "login", BREAK
	elseif state.phase == "third" then return "reload" end
end

function part.leaving(state, event)
	if event == "PLAYER_LOGOUT" then state.exits, state.at = state.exits + 1, clock() end
end

function part.over() _G[HAND] = nil end

session.add(part)
