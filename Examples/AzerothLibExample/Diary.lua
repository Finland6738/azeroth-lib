-- Diary.lua: the saved data. One page for each day of each of your characters.
--
--   AzerothLibExampleDB = { schema = 2, characters = { [name as Client writes it for files] = { days = { ["2026-12-27"] = page } } } }
--   page = { minutes, levels, level, deaths, fights, combat (seconds), places = { [name] = true }, dungeons = same }
local _, ns = ...

local Client = LibStub("AzerothLib-Client-1.0")
local Store = LibStub("AzerothLib-Store-1.0")
local Safe = LibStub("AzerothLib-Safe-1.0")
local bus = ns.bus

local MAX_DAYS = 365      -- pages kept of a character: a file that only grows is a problem one day
local SURNAME = 10        -- seconds a key with the name alone waits for its surname

-- What brings old data to today's shape. A released step is never changed: add the next one.
local STEPS = {
	function() end,      -- 1: the first shape. Places were a list of names, in the order of the visits
	function(data)       -- 2: a set of names, so that a place is added without a search
		for _, character in pairs(type(data.characters) == "table" and data.characters or {}) do
			for _, page in pairs(type(character) == "table" and type(character.days) == "table" and character.days or {}) do
				if type(page) == "table" and type(page.places) == "table" then
					local set = {}
					for _, name in ipairs(page.places) do
						if type(name) == "string" then set[name] = true end
					end
					page.places = set
				end
			end
		end
	end,
}

local store      -- opened at LOADED: before it the saved data is not there
local key        -- your character, as Client names it; nil while the client has not said

-- Why nothing will be saved, or nil: "newer", "failed" or "damaged".
function ns.readOnly() return store and store.readOnly end

-- The pages of your character, date -> page, or nil when there is none. To read, not to write.
function ns.days()
	local character = store and key and store.data.characters[key]
	return type(character) == "table" and type(character.days) == "table" and character.days or nil
end

-- Today's date, or nil when the client has no date to give.
function ns.date()
	local date = Safe.Get("date", "%Y-%m-%d")
	return type(date) == "string" and date or nil
end

bus:On("LOADED", function()
	-- store.data, never the saved variable: when the data may not be saved, it is a copy
	store = Store:Open("AzerothLibExampleDB", { schema = 2, steps = STEPS })
	store:Fill({ characters = {} })
	for other in pairs(store.data.characters) do ns.hide(other) end      -- the keys hold names
	if store.readOnly then ns.report:Log("the saved data is read-only: " .. store.readOnly) end
	if store.why then ns.report:Error("saved data: " .. store.why) end
	for _, found in ipairs(store.problems) do ns.report:Log("saved data: " .. found.message .. " at " .. found.path) end
end)

-- A new character gets the form for files, "Anna-Bell-Forever". One that has pages under the older form, "Anna Bell-", goes on
-- with them: `older` is that key, and the one a listener is told.
local function use(older)
	local characters = store and store.data.characters
	local found = Client.SavedKey(characters, Client.SavedName() or older, older)
	key = found
	ns.hide(found)
	bus:Emit("KNOWN")
end

bus:On("CLIENT", function(what, value, why)
	if what ~= "player" or not value then return end      -- no key for a moment is a late answer: the one there is stays
	if why ~= "name only" then return use(value) end
	-- The first name alone is the least sure key: a surname may still come, and the diary of one character would be split in two.
	-- So it waits, and then asks again: no change is told of a surname that comes without an event of the game.
	ns.timers:After(SURNAME, function()
		if not key then use(Client.PlayerKey() or value) end
	end, "surname")
end)

ns.report:Add("Diary", function()
	local n = 0
	for _ in pairs(ns.days() or {}) do n = n + 1 end
	return { "days kept: " .. n, "saved: " .. (ns.readOnly() and "no, " .. ns.readOnly() or "yes") }
end)

---------------------------------------------------------------------------------------------------------------------
-- Writing. The file may hold anything: it is looked at, and what is wrong is set aside and not lost.
---------------------------------------------------------------------------------------------------------------------
local function number(value) return type(value) == "number" and value or 0 end

-- The table at store.data[...], made on the way. What is in the way is set aside with its whole path, and not lost.
local function at(...)
	local parent, path = store.data, nil
	for i = 1, select("#", ...) do
		local name = select(i, ...)
		path = path and path .. "." .. name or name
		local value = parent[name]
		if type(value) ~= "table" then
			store:SetAside(path, value)      -- nil is not kept
			value = {}
			parent[name] = value
		end
		parent = value
	end
	return parent
end

local function dropOldest(days)
	local count, oldest = 0, nil
	for date in pairs(days) do
		if type(date) == "string" then
			count = count + 1
			if not oldest or date < oldest then oldest = date end
		end
	end
	if count > MAX_DAYS then days[oldest] = nil end
end

-- Today's page, or the set in it that `list` names; nil when it cannot be known whose page, or which day.
local function today(list)
	local date = ns.date()
	if not (store and key and date) then return nil end
	local days = at("characters", key, "days")
	if days[date] == nil then
		days[date] = {}
		dropOldest(days)
	end
	if list then return at("characters", key, "days", date, list) end
	return at("characters", key, "days", date)
end

local function add(field, amount)
	local page = today()
	if page then page[field] = number(page[field]) + amount end
end

bus:On("MINUTE", function() add("minutes", 1) end)
bus:On("DEATH", function() add("deaths", 1) end)

bus:On("FIGHT", function(seconds)
	add("fights", 1)
	add("combat", seconds)
end)

bus:On("LEVEL", function(level)
	local page = today()
	if not page then return end
	page.levels = number(page.levels) + 1
	if level and level > number(page.level) then page.level = level end
end)

bus:On("PLACE", function(zone, inDungeon)
	local places = today("places")
	if not places then return end
	places[zone] = true
	if inDungeon then today("dungeons")[zone] = true end
end)
