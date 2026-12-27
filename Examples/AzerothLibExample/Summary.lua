-- Summary.lua: the lines of one day, and of all the days together.
local _, ns = ...

local COUNTS = { "minutes", "levels", "deaths", "fights", "combat" }
local SHOWN = 8      -- places named in a line; the others are counted

local function number(value) return type(value) == "number" and value or 0 end

local function empty()
	local total = { level = 0, places = {}, dungeons = {} }
	for _, field in ipairs(COUNTS) do total[field] = 0 end
	return total
end

-- Adds a page of the diary to a total. A page may hold anything: what is no number or no name counts for nothing.
local function add(total, page)
	if type(page) ~= "table" then return end
	for _, field in ipairs(COUNTS) do total[field] = total[field] + number(page[field]) end
	total.level = math.max(total.level, number(page.level))
	for _, set in ipairs({ "places", "dungeons" }) do
		for name in pairs(type(page[set]) == "table" and page[set] or {}) do
			if type(name) == "string" then total[set][name] = true end
		end
	end
end

local function named(set)
	local list = {}
	for name in pairs(set) do list[#list + 1] = name end
	table.sort(list)
	local more = #list - SHOWN
	if more <= 0 then return #list == 0 and "none" or table.concat(list, ", ") end
	return table.concat(list, ", ", 1, SHOWN) .. " and " .. more .. " more"
end

local function lines(total)
	return {
		("minutes in the game: %d"):format(total.minutes),
		("levels gained: %d"):format(total.levels) .. (total.level > 0 and ", up to " .. total.level or ""),
		("deaths: %d"):format(total.deaths),
		("fights: %d, %.0f seconds in combat"):format(total.fights, total.combat),
		"places: " .. named(total.places),
		"dungeons: " .. named(total.dungeons),
	}
end

-- One page is short work: at once.
function ns.dayLines(page)
	local total = empty()
	add(total, page)
	return lines(total)
end

-- All the pages are work that grows with the file, so it is done in slices, one page at a time: no frame waits for it,
-- and in a fight it waits for the end. `done` gets the lines and the number of days. Measure before you need this: a few
-- hundred pages are a few milliseconds.
function ns.totalLines(days, done)
	return ns.jobs:Run(function(yield)
		local dates = {}
		for date in pairs(days) do dates[#dates + 1] = date end      -- the diary changes meanwhile: no yield in here
		yield()
		local total, count = empty(), 0
		for _, date in ipairs(dates) do
			local page = days[date]      -- read again: it may be gone
			if page then
				add(total, page)
				count = count + 1
			end
			yield()
		end
		done(lines(total), count)
	end, "all days")      -- the key: Commands does not ask for a second count while this one waits
end
