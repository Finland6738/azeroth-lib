-- The errors that reach the game's error handler while /aztest go runs, or the play after it: the client hides them, and an error in a
-- frame or a timer of the library is told nowhere else. Those of the library and of its two addons are kept without names in the
-- saved variable, and the handler there was still gets every one. Nothing is touched before /aztest go.
local _, ns = ...
local m2 = ns.m2

local KEPT = 20
local PLANNED = { "on purpose", "expected by the test" }      -- what the checks raise themselves
local hears = false

local function planned(text)
	for _, words in ipairs(PLANNED) do
		if text:find(words, 1, true) then return true end
	end
	return false
end

-- AzerothLibTestDB.game = { list = { { text, times, build, seconds } }, others = errors of other addons, planned }
local function kept()
	local saved = ns.db()
	if type(saved.game) ~= "table" or type(saved.game.list) ~= "table" then saved.game = { list = {}, others = 0, planned = 0 } end
	return saved.game
end

local function note(err)
	local game = kept()
	local stack = type(debugstack) == "function" and debugstack(3) or ""
	if m2.secret(stack) or type(stack) ~= "string" then stack = "" end
	local text = m2.secret(err) and "an error with a secret text" or tostring(err)
	if planned(text) then game.planned = game.planned + 1 return end
	if not (text .. stack):find("AzerothLib", 1, true) then game.others = game.others + 1 return end
	text = ns.scrub(text, 300)
	for _, entry in ipairs(game.list) do
		if entry.text == text then entry.times = entry.times + 1 return end
	end
	if #game.list >= KEPT then return end
	local entry = ns.stamp(text)
	entry.times, entry.stack = 1, ns.scrub(stack, 600)
	game.list[#game.list + 1] = entry
end

-- From now to the next /reload. new: those of an earlier run are forgotten.
function ns.hearErrors(new)
	if new then ns.db().game = nil end
	kept()
	if hears or type(seterrorhandler) ~= "function" or type(geterrorhandler) ~= "function" then return end
	hears = true
	local before = geterrorhandler()
	seterrorhandler(function(err, ...)
		pcall(note, err)
		if before then return before(err, ...) end
	end)
end

-- How many were kept, a text about them, and false when this client lets nobody hear them.
function ns.heardErrors()
	local game = kept()
	local n = #game.list
	local text = n .. " of the library" .. (n > 0 and ", the first: " .. game.list[1].text or "")
	return n, ("%s; %d raised by the checks, %d of others"):format(text, game.planned, game.others), hears
end
