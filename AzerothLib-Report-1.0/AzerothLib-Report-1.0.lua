-- AzerothLib-Report-1.0: the last errors of an addon, a short log and a report in plain text that can be posted in
-- public. It shows no window: the text goes to the addon. Lua 5.1, no dependency but LibStub.
-- Copyright (c) 2026 Finland6738. MIT License: https://github.com/Finland6738/azeroth-lib/blob/main/LICENSE
--
--   local report = LibStub("AzerothLib-Report-1.0"):New("MyAddon", opts)
--   report:Error(err [, stack])   -> how many times this error came
--   report:Log(text)                 one line of the log
--   report:Add(title, fn)         -> true; fn() gives the lines of a section, when the report is made
--   report:Count()                -> how many different errors are kept, how many came in all
--   report:Errors()               -> the errors kept, the latest first, as { message, count, first, last, stack }, cleaned
--   report:Clean(text)            -> the text without paths and names
--   report:Text()                 -> the report
--
--   opts (all optional):
--     version     the version of the addon, a text
--     names       a list of names to hide, or a function that gives one, asked each time a text is cleaned
--     keep        words that are no name where a key has its realm: { "Forever" } for keys such as "Anna-Forever"
--     maxErrors   different errors kept (10; 1 to 100)
--     maxLines    lines of the log kept (100; 0 to 1000)
--     maxBytes    bytes of the whole report (30000; 1000 to 200000)
--
-- Rules (docs/adr/0008, 0009):
--   * no function raises, whatever it is given; a secret value is never read, compared or kept;
--   * texts are stored as they come and cleaned when they are read, so a name learned later is hidden too. No function
--     gives a stored text back without cleaning it;
--   * the game's error handler is not replaced and no event is registered: the addon passes its errors;
--   * between losing a word and showing a name, the word is lost;
--   * no pattern that can take a quadratic time on a long text: a path is looked for only at a slash, and a name only
--     at the start of a word. Lua's classes of letters and spaces follow the locale, so bytes are spelled out.
local MAJOR, MINOR = "AzerothLib-Report-1.0", 2
local lib = LibStub:NewLibrary(MAJOR, MINOR)
if not lib then return end

local type, tostring, tonumber, pcall, next, setmetatable, getmetatable =
	type, tostring, tonumber, pcall, next, setmetatable, getmetatable
local find, sub, gsub, match, gmatch, lower, byte, reverse =
	string.find, string.sub, string.gsub, string.match, string.gmatch, string.lower, string.byte, string.reverse
local concat, sort, floor, max, min = table.concat, table.sort, math.floor, math.max, math.min

local MAX_KEPT = 4000        -- bytes kept of an error, a stack or a line of a section
local MAX_LINE = 1000        -- bytes kept of a line of the log
local TAIL = 128             -- bytes dropped from the end of a text that was cut: it may be half a name
local SHOWN_MESSAGE = 1000   -- bytes of one error in the report
local SHOWN_STACK = 1500     -- bytes of its stack
local MAX_TITLE = 100
local MAX_NAME = 500         -- a longer entry of the list of names is not a name
local MAX_NAMES = 20000      -- a longer list withholds the report: the names past it would be shown
local MAX_ENTRIES = 10000    -- lines read from one section
local LOOK = 300             -- how far a path is looked at before and after a slash, where it needs a look

lib.prototype = lib.prototype or {}
lib.meta = lib.meta or { __index = lib.prototype }
local Report = lib.prototype

---------------------------------------------------------------------------------------------------------------------
-- Values that may be secret, raise or be of any type
---------------------------------------------------------------------------------------------------------------------
local function says(check, value, wanted) return check(value) == wanted end

-- Written the same in every module (docs/STRUCTURE.md): a check that raises, or answers anything but yes or no, means secret.
local function isSecret(value)
	local kind = type(value)
	if kind == "nil" then return false end
	if issecretvalue ~= nil then
		local ok, yes = pcall(says, issecretvalue, value, false)
		if not (ok and yes) then return true end
	end
	if canaccessvalue ~= nil then
		local ok, yes = pcall(says, canaccessvalue, value, true)
		if not (ok and yes) then return true end
	end
	if kind == "table" and canaccesstable ~= nil then
		local ok, yes = pcall(says, canaccesstable, value, true)
		if not (ok and yes) then return true end
	end
	return false
end

-- `text` cut to at most `length` bytes, never in the middle of a UTF-8 letter.
local function head(text, length)
	while length > 0 do
		local b = byte(text, length + 1)
		if not b or b < 128 or b > 191 then break end
		length = length - 1
	end
	return sub(text, 1, length)
end

-- A text for any value, at most `length` bytes of it, and true when it was cut. No metamethod of the value runs.
local function textOf(value, length)
	if isSecret(value) then return "<secret>", false end
	local kind = type(value)
	if kind == "number" or kind == "boolean" then
		value = tostring(value)
	elseif kind ~= "string" then
		value = "<" .. kind .. ">"
	end
	if #value <= length then return value, false end
	return head(value, length), true
end

local function index(t, key) return t[key] end

local function option(opts, key)
	local ok, value = pcall(index, opts, key)
	if ok then return value end
end

local function count(value, default, low, high)
	if isSecret(value) or type(value) ~= "number" or value ~= value then return default end
	return floor(max(low, min(high, value)))
end

-- the client's clock, or nil when it has none or does not say
local function now()
	if type(GetTime) ~= "function" then return nil end
	local ok, time = pcall(GetTime)
	if ok and not isSecret(time) and type(time) == "number" and time == time then return time end
end

---------------------------------------------------------------------------------------------------------------------
-- Cleaning: what the game writes into a text to draw it
---------------------------------------------------------------------------------------------------------------------
-- A link to a player holds the name; the text shown by any other link stays.
local function link(data, shown)
	-- player, BNplayer, playerCommunity..., and the unit of the combat log when it is a player
	if find(match(data, "^[^:]*"), "layer", 1, true) or find(data, "^unit:Player%-") then return "<name>" end
	return shown
end

local function plain(text)
	text = gsub(text, "[%z\1-\8\11-\31\127]", "")   -- control characters but tab and newline; "\1" and "\2" mark names
	if find(text, "|", 1, true) then
		text = gsub(text, "|K[^|]*|k", "<name>")    -- what the game draws as a Battle.net name
		text = gsub(text, "|c%x%x%x%x%x%x%x%x", "")
		text = gsub(text, "|cn[^:|]*:", "")
		text = gsub(text, "|r", "")
		text = gsub(text, "|H([^|]*)|h(.-)|h", link)
	end
	text = gsub(text, "\194\160", " ")              -- a no-break space separates the parts of a name too
	return (gsub(text, "Player%-%d+%-%x+", "<guid>"))
end

---------------------------------------------------------------------------------------------------------------------
-- Cleaning: paths
---------------------------------------------------------------------------------------------------------------------
-- A folder or a file cannot hold these, so a path ends there. "\1" to "\31" are the control characters.
local TERMINATOR = '[:"|<>%*%?%z\1-\31]'
local BEFORE_TERMINATOR = '^[^:"|<>%*%?%z\1-\31]*'
local TWO_FOLDERS = '^[/\\]+[^/\\ :"|<>%*%?%z\1-\31][^/\\:"|<>%*%?%z\1-\31]*[/\\]'   -- slash, name, slash
-- the same for a path that starts at the slash: the first folder of such a path has no space, as in "/Users/", so that
-- "/reload, or /help" stays; after "//" may come the name of a computer in any shape
local ROOT = '^[/\\][^/\\ :"|<>%*%?%z\1-\31]+[/\\]'
local SHARE = '^[/\\][/\\]+[^/\\ :"|<>%*%?%z\1-\31][^/\\:"|<>%*%?%z\1-\31]*[/\\]'
local BEFORE_WORD = "^[^ \t\"'%(%[{=@,;]*"
local OPENERS = " \t\n\"'([{=@,;:<|"
local EXTENSIONS = { lua = true, xml = true, toc = true, txt = true, bak = true, wtf = true, tga = true, blp = true,
	ogg = true, mp3 = true, ttf = true, png = true, jpg = true, json = true, log = true, zip = true, exe = true,
	dll = true }

local function at(text, i) return i > 0 and sub(text, i, i) or "" end

local function opens(c) return c == "" or find(OPENERS, c, 1, true) ~= nil end

local function isFile(name)
	local extension = match(name, "%.([A-Za-z]+)$")
	return extension ~= nil and EXTENSIONS[lower(extension)] == true
end

local function isEnd(whole, part, least)
	return #part >= least and #part <= #whole and sub(whole, -#part) == part
end

-- Where the path starts that holds the slashes at `s`, and how it starts; nil when this is no path to touch. `from` is
-- the first byte that may belong to it.
--   "abs"  a drive, a slash at the start of a word, "~", a home folder
--   "cut"  "..." and the end of a path the game or Lua shortened
--   "rel"  WTF/Account or Account/<name>/ without what comes before
local function startOfPath(text, s, from)
	local before = at(text, s - 1)
	if before == ":" and match(at(text, s - 2), "[A-Za-z]") and not match(at(text, s - 3), "[A-Za-z]") then
		return s - 2, "abs"
	end
	-- a slash at the start of a word: "/home/...", "\\server\share"
	if opens(before) and (find(text, ROOT, s) or find(text, SHARE, s)) and not find(sub(text, max(1, s - 6), s - 1), "https?:$") then
		return s, "abs"
	end
	local first = max(from, s - LOOK)
	local segment = sub(text, first, s - 1)
	local length = #match(reverse(segment), BEFORE_TERMINATOR)
	segment = sub(segment, #segment - length + 1)
	local start = s - length
	if segment == "" then return nil end

	local dots, found = 1, nil
	while true do
		local i = find(segment, "...", dots, true)
		if not i then break end
		if opens(at(text, start + i - 2)) then found = start + i - 1 end
		dots = i + 1
	end
	if found then
		-- "wait... and/or" is no path: after the dots comes the rest of a name, or there is a Lua file further on
		local next_ = at(text, found + 3)
		if next_ ~= " " or find(sub(text, s, s + LOOK), ".lua", 1, true) then return found, "cut" end
	end

	if segment == "~" then
		if opens(at(text, start - 1)) then return start, "abs" end
		return nil
	end
	if lower(sub(segment, -3)) == "wtf" and not match(at(text, s - 4), "[A-Za-z]")
		and find(text, "^[/\\]+[Aa][Cc][Cc][Oo][Uu][Nn][Tt][/\\]", s) then
		return s - 3, "rel"
	end
	local word = reverse(match(reverse(segment), BEFORE_WORD))
	if opens(at(text, s - #word - 1)) and find(text, TWO_FOLDERS, s) then
		if lower(word) == "account" then return s - #word, "rel" end
		if lower(word) == "users" or word == "home" then return s - #word, "abs" end
	end
	return nil
end

-- The stretch of text up to the next character no path can hold, with the ends of file names in it and its last slash.
-- It is worked out once for all the paths that start in it, so a long line with many paths stays linear.
local function stretch(text, e, job)
	if job.limit and job.limit >= e then return end
	local t = find(text, TERMINATOR, e + 1)
	local limit = t and t - 1 or #text
	-- the next drive starts before its ":"
	if t and at(text, t) == ":" and match(at(text, t - 1), "[A-Za-z]") and not match(at(text, t - 2), "[A-Za-z]")
		and match(at(text, t + 1), "[/\\]") then
		limit = t - 2
	end
	local run, ends, lastSlash = sub(text, e + 1, limit), {}, e
	for extension, after in gmatch(run, "%.([A-Za-z]+)()") do
		-- before a slash it is the name of a folder
		if EXTENSIONS[lower(extension)] and not match(sub(run, after, after), "[0-9_/\\]") then
			ends[#ends + 1] = e + after - 1
		end
	end
	for i in gmatch(run, "()[/\\]") do lastSlash = e + i end
	job.limit, job.ends, job.lastSlash, job.i = limit, ends, lastSlash, 1
end

-- The last byte of the path that starts at `a` and has its first slashes up to `e`.
local function endOfPath(text, a, e, job)
	stretch(text, e, job)
	local ends = job.ends
	while ends[job.i] and ends[job.i] <= e do job.i = job.i + 1 end
	-- A file name ends the path, and the text after it stays, when no slash follows: "old.lua files\mine" is one path.
	-- A closing quote or bracket right after it ends the path in any case.
	local stop, named = job.limit, false
	for i = job.i, #ends do
		if ends[i] > job.lastSlash or match(at(text, ends[i] + 1), "^['%)%]]") then
			stop, named = ends[i], true
			break
		end
	end
	if not named and at(text, a - 1) == "'" then      -- a folder in quotes: the closing one, not the one of "O'Neil"
		local window = sub(text, e + 1, min(job.limit, e + LOOK))
		for q in gmatch(window, "()'") do
			if not match(sub(window, q + 1, q + 1), "[A-Za-z0-9]") then
				local other = find(window, "'", q + 1, true)
				if not find(sub(window, q + 1, (other or #window + 1) - 1), "[/\\]") then
					stop, named = e + q - 1, true
					break
				end
			end
		end
	end
	if not named then      -- a folder, then: the rest of the stretch goes with it, but for the closing signs
		while stop > e and find(" .,;)]}'", at(text, stop), 1, true) do stop = stop - 1 end
	end
	return stop
end

-- What a path becomes. `slash` is the one it is written with.
local function rewrite(path, kind, slash)
	local parts, names = {}, {}
	for i, name in gmatch(path, "()([^/\\]+)") do
		parts[#parts + 1], names[#names + 1] = i, name
	end
	local n = #names
	local cut = kind == "cut" and match(names[1] or "", "^%.%.%.(.*)$") or nil   -- what is left of the first name

	for i = 1, n do
		if lower(names[i]) == "addons" or (i == 1 and cut and isEnd("AddOns", cut, 4)) then
			if i > 1 and lower(names[i - 1]) == "interface" then return sub(path, parts[i - 1]) end
			if i == 1 or (i == 2 and cut and isEnd("interface", lower(cut), 1)) then return path end
			return sub(path, parts[i])
		end
	end

	for i = 1, n do
		if lower(names[i]) == "account" or (i == 1 and cut and isEnd("account", lower(cut), 4)) then
			if not names[i + 1] then return path end      -- "WTF/Account/", before "<account>"
			local out = {}
			if i > 1 and (lower(names[i - 1]) == "wtf" or (i == 2 and cut and isEnd("wtf", lower(cut), 2))) then
				out[1] = "WTF"
			end
			out[#out + 1], out[#out + 2] = "Account", "<account>"
			local kept = isFile(names[n]) and n > i + 1 and n or n + 1
			for j = i + 2, n do
				if lower(names[j]) == "savedvariables" then kept = j break end
			end
			-- what lies between the account and the saved variables is the realm and the character
			for j = i + 2, kept - 1 do
				out[#out + 1] = j == i + 2 and "<realm>" or j == i + 3 and "<character>" or "<folder>"
			end
			for j = kept, n do out[#out + 1] = names[j] end
			return concat(out, slash)
		end
	end

	if kind == "cut" then
		for i = 2, n do
			if lower(names[i]) == "savedvariables" then return "..." .. slash .. sub(path, parts[i]) end
		end
		if n > 1 and isFile(names[n]) then return "..." .. slash .. names[n] end
	end
	return "<path>"
end

local function cleanPaths(text)
	if not find(text, "[/\\]") then return text end
	local out, done, pos, previous, job = {}, 1, 1, 0, {}
	while true do
		local s, e = find(text, "[/\\]+", pos)
		if not s then break end
		local a, kind = startOfPath(text, s, max(previous + 1, done))
		if a and a >= done then
			local stop = endOfPath(text, a, e, job)
			out[#out + 1] = sub(text, done, a - 1)
			out[#out + 1] = rewrite(sub(text, a, stop), kind, sub(text, s, s))
			done, pos, previous = stop + 1, stop + 1, stop
		else
			pos, previous = e + 1, e
		end
	end
	if done == 1 then return text end
	out[#out + 1] = sub(text, done)
	return concat(out)
end

---------------------------------------------------------------------------------------------------------------------
-- Cleaning: BattleTags
---------------------------------------------------------------------------------------------------------------------
local function cleanTags(text)
	local out, done, pos = {}, 1, 1
	while true do
		local s, e = find(text, "#%d%d%d%d+", pos)
		if not s then break end
		local length = #match(reverse(sub(text, max(done, s - 60), s - 1)), "^[A-Za-z0-9\128-\255]*")
		if length > 0 then
			out[#out + 1] = sub(text, done, s - length - 1) .. "<battletag>"
			done = e + 1
		end
		pos = e + 1
	end
	if done == 1 then return text end
	out[#out + 1] = sub(text, done)
	return concat(out)
end

---------------------------------------------------------------------------------------------------------------------
-- Cleaning: names
---------------------------------------------------------------------------------------------------------------------
-- Words the module itself writes between "<" and ">": a name is not looked for inside them.
local PLACEHOLDERS = { path = true, account = true, realm = true, character = true, folder = true, name = true,
	battletag = true, guid = true, secret = true, withheld = true, ["nil"] = true, table = true, ["function"] = true,
	userdata = true, thread = true }

local function isLetter(b)
	return b ~= nil and ((b >= 97 and b <= 122) or (b >= 65 and b <= 90))
end

-- The same name however it is written: "Storm Hill", "StormHill" and "storm-hill" are told as one.
local function identity(name) return lower((gsub(name, "[ '%-/\\]", ""))) end

-- A key without the word of `keep` in the place of its realm, or the key as it is.
local function withoutKept(key, keep)
	local first, rest = match(key, "^([^/\\%-]+)[/\\](.*)$")
	if first then
		if keep[lower(first)] and find(rest, "[^/\\%- ]") then return rest end
		return key      -- after "/" comes the name of a guild, whatever it holds
	end
	local before, last = match(key, "^(.*)%-([^/\\%-]+)$")
	if last and keep[lower(last)] and find(before, "[^/\\%- ]") then return before end
	return key
end

-- What the option `keep` holds, one word, a list or a set, as a set in small letters; nil when it holds none.
local function keptWords(option_)
	if type(option_) == "string" and not isSecret(option_) then option_ = { option_ } end
	if type(option_) ~= "table" or isSecret(option_) then return nil end
	local words = {}
	pcall(function()
		for key, value in next, option_ do
			if type(key) == "string" and not isSecret(key) and not isSecret(value) and value == true then value = key end
			if type(value) == "string" and not isSecret(value) and value ~= "" then words[lower(value)] = true end
		end
	end)
	return next(words) and words or nil
end

-- The forms of the names of `source`, filed by how they start; nil when they are too many.
--   * a name is cut at "-" and "/", as in "Name-Realm" and "Realm/Guild"; each part is found in any capitals, also
--     without its spaces and apostrophes, or with "-" for a space;
--   * the words of a name with spaces are found on their own, as written and only when they start with a capital:
--     "The" of a guild must not take every "the" with it;
--   * a word of `keep` is no name in the place of the realm of a key: the last part after "-", the first before "/".
--     Anywhere else, and in a name of one part, it is one. In a text it stays, and the name glued before it goes.
local function buildNames(source, keep)
	local forms, words = {}, {}
	local function add(form, id)
		if #form >= 2 then forms[lower(form)] = { id = id } end
	end

	local function learn(name)
		name = gsub(name, "\194\160", " ")
		local pieces = 0
		local parts = keep and withoutKept(name, keep) or name
		for piece in gmatch(parts, "[^/\\%-]+") do
			piece = match(piece, "^ *(.-) *$")
			local id = identity(piece)
			pieces = pieces + 1
			add(piece, id)
			add((gsub(piece, " ", "")), id)
			add((gsub(piece, "[ ']", "")), id)
			add((gsub(piece, " ", "-")), id)
			local tag = match(piece, "^(.-)#%d+$")
			if tag then add(tag, identity(tag)) end
			if find(piece, " ", 1, true) then
				for word in gmatch(piece, "[^ ]+") do
					word = gsub(gsub(word, "^[%(%[\"']+", ""), "[%)%]\"'.,;:]+$", "")
					local b = byte(word, 1)
					if #word >= 2 and ((b >= 65 and b <= 90) or b >= 195) then
						if words[word] == nil then words[word] = id elseif words[word] ~= id then words[word] = lower(word) end
					end
				end
			end
		end
		if pieces > 1 or parts ~= name then      -- "Name-Realm" written without the sign
			local whole = identity(name)
			add(whole, whole)
		end
	end

	local seen = 0
	for key, value in next, source do
		local name = value
		if type(key) == "string" and not isSecret(key) and not isSecret(value) and value == true then name = key end
		if not isSecret(name) and type(name) == "string" and #name <= MAX_NAME then
			seen = seen + 1
			if seen > MAX_NAMES then return nil end
			learn(name)
		end
	end

	for word, id in next, words do
		local key = lower(word)
		local entry = forms[key]
		if not entry then
			forms[key] = { id = id, exact = { [word] = true } }
		elseif entry.exact then
			entry.exact[word] = true
			if entry.id ~= id then entry.id = key end
		end
	end

	-- A kept word that is no name is looked for as well: it stays, but the name of another player before it goes.
	local all = {}
	for word in next, keep or {} do all[word] = {} end
	for form, entry in next, forms do all[form] = entry end

	local starts = {}
	for form, entry in next, all do
		local b = byte(form, 1)
		local key
		if isLetter(b) then
			key = match(form, "^[A-Za-z]+")
		elseif b >= 128 then
			key = match(form, "^[\192-\255][\128-\191]*") or sub(form, 1, 1)
		else
			key = sub(form, 1, 1)
		end
		starts[key] = starts[key] or {}
		starts[key][#starts[key] + 1] = { form = form, id = entry.id, exact = entry.exact, kept = keep and keep[form] }
	end
	for _, list in next, starts do
		sort(list, function(a, b)
			if #a.form ~= #b.form then return #a.form > #b.form end
			return a.form < b.form
		end)
	end
	return { starts = starts, forms = forms }
end

-- The bytes of a word, the leading bytes of punctuation ("«", "’", "…") left out.
local PART = "[A-Za-z'\128-\193\195-\225\227-\255]*"

-- A word written next to a name, the way a surname or a realm is, is a name the addon did not give. Returns the word and
-- where it ends.
local function besideName(text, i, names)
	local separator = at(text, i)
	if separator ~= "-" and separator ~= " " then return nil end
	local lead = match(text, "^[A-Za-z\195-\225\227-\244]", i + 1)
	if not lead then return nil end
	if separator == " " then
		-- a surname starts with a capital: A to Z, an accented Latin or a Cyrillic letter
		if not (match(text, "^[A-Z\196\197]", i + 1) or match(text, "^\195[\128-\158]", i + 1)
			or match(text, "^\208[\128-\175]", i + 1)) then return nil end
	end
	local word = match(text, "^" .. PART, i + 1)
	word = gsub(gsub(word, "'[sS]$", ""), "'+$", "")
	local after = i + 1 + #word
	if word == "" or names.forms[lower(word)] then return nil end      -- a name that was given is found as itself
	if separator == " " and (match(text, "^[/\\_%(]", after) or match(text, "^%.[A-Za-z]", after)) then return nil end
	return word, after
end

-- Where the word starts that ends at `last`; nil when there is none. It is not looked for before `from`, and no further
-- than a name is long.
local function wordEnding(text, last, from)
	local start = last + 1 - #match(reverse(sub(text, max(from, last - 59), last)), "^[A-Za-z'\128-\255]*")
	while start > from and find(at(text, start), "[\128-\191]") do start = start - 1 end      -- not half a letter
	local word = sub(text, start, last)
	word = gsub(gsub(word, "^.*[\194\226][\128-\191]+", ""), "^'+", "")      -- a quote, or "…", is not part of it
	if word ~= "" then return last + 1 - #word end
end

-- The same for the word glued to the "-" before `p`, as the name of another player is to a realm.
local function wordBefore(text, p, from)
	if at(text, p - 1) == "-" then return wordEnding(text, p - 2, from) end
end

local function capital(text, i)
	return find(text, "^[A-Z]", i) or find(text, "^\195[\128-\158]", i) or find(text, "^\208[\128-\175]", i)
end

-- And for the word before that one, at `start`, when the name of the other player has two: joined by "-", or by a space
-- when both start with a capital.
local function firstName(text, start, from)
	local separator = at(text, start - 1)
	if separator ~= "-" and separator ~= " " then return nil end
	local first = wordEnding(text, start - 2, from)
	if first and (separator == "-" or capital(text, first) and capital(text, start)) then return first end
end

-- `text` with each name replaced by "\1" its identity "\2". The numbers are given when the whole text is there.
local function cleanNames(text, names)
	local starts = names.starts
	if not next(starts) then return text end
	local low = lower(text)
	local out, done, pos = {}, 1, 1
	while true do
		local p = find(low, "[^ \t\n]", pos)
		if not p then break end
		local b, key, step = byte(low, p), nil, 1
		if b == 60 then      -- "<"
			local word, after = match(low, "^<([a-z]+) ?[0-9]*>()", p)
			if word and PLACEHOLDERS[word] then step = after - p end
		elseif isLetter(b) then
			key = match(low, "^[A-Za-z]+", p)
			step = #key
		elseif b >= 48 and b <= 57 then
			key, step = sub(low, p, p), #match(low, "^[0-9]+", p)
		elseif b >= 128 then
			key = match(low, "^[\192-\255][\128-\191]*", p) or sub(low, p, p)
			step = #key
		else
			key = sub(low, p, p)
		end
		local found
		local list = key and starts[key]
		if list and not (b >= 128 and isLetter(byte(low, p - 1))) then
			for i = 1, #list do
				local candidate = list[i]
				local q = p + #candidate.form
				if sub(low, p, q - 1) == candidate.form and not isLetter(byte(low, q))
					and (not candidate.exact or candidate.exact[sub(text, p, q - 1)]) then
					found = candidate
					break
				end
			end
		end
		if found then
			local start = (found.kept or not found.exact) and wordBefore(text, p, done)
			if start then
				local first = found.kept and firstName(text, start, done)      -- "Name Surname-Forever", "Name-Surname-Forever"
				if first then
					out[#out + 1] = sub(text, done, first - 1) .. "\1" .. identity(sub(text, first, start - 2)) .. "\2"
					done = start - 1
				end
				out[#out + 1] = sub(text, done, start - 1) .. "\1" .. identity(sub(text, start, p - 2)) .. "\2"
				done = p - 1
			end
			pos = p + #found.form
			if found.id then      -- else a kept word, which stays
				out[#out + 1] = sub(text, done, p - 1) .. "\1" .. found.id .. "\2"
				done = pos
				for _ = 1, 3 do
					local word, after = besideName(text, done, names)
					if not word then break end
					out[#out + 1] = sub(text, done, done) .. "\1" .. identity(word) .. "\2"
					done = after
				end
				pos = done
			end
		else
			pos = p + step
		end
	end
	if done == 1 then return text end
	out[#out + 1] = sub(text, done)
	return concat(out)
end

-- "<name 1>", "<name 2>", in the order the names first appear. The same name has the same number in the whole text.
local function number(text)
	local n, seen = 0, {}
	for digits in gmatch(text, "<name ([0-9]+)>") do n = max(n, tonumber(digits)) end
	return (gsub(text, "\1([^\2]*)\2", function(id)
		if not seen[id] then
			n = n + 1
			seen[id] = n
		end
		return "<name " .. seen[id] .. ">"
	end))
end

-- The names to hide now; or nil and why, when the addon's list cannot be had: then nothing of the addon is shown.
local function askNames(report)
	local source = report.names
	if type(source) == "function" then
		local ok, list = pcall(source)
		if not ok then return nil, "the function raised an error" end      -- its text may hold a name
		source = list
		if isSecret(source) then return nil, "the list cannot be read" end
		if type(source) ~= "table" then return nil, "the function gave no list" end
	elseif source == nil then
		source = {}
	elseif source == false then
		return nil, "the list cannot be read"
	elseif type(source) ~= "table" then
		return nil, "it is no list and no function"
	end
	local ok, names = pcall(buildNames, source, report.keep)
	if ok and names then return names end
	return nil, ok and ("it has more than %d names"):format(MAX_NAMES) or "the list cannot be read"
end

local function clean(text, names)
	return cleanNames(cleanTags(cleanPaths(plain(text))), names)
end

---------------------------------------------------------------------------------------------------------------------
-- The object of an addon
---------------------------------------------------------------------------------------------------------------------
function lib:New(name, opts)
	if isSecret(opts) or type(opts) ~= "table" then opts = {} end
	local version, names = option(opts, "version"), option(opts, "names")
	if isSecret(names) then names = false end      -- a list that cannot be read: nothing is shown
	return setmetatable({
		name = textOf(name, MAX_TITLE),
		version = not isSecret(version) and version ~= nil and textOf(version, MAX_TITLE) or nil,
		names = names,
		keep = keptWords(option(opts, "keep")),
		maxErrors = count(option(opts, "maxErrors"), 10, 1, 100),
		maxLines = count(option(opts, "maxLines"), 100, 0, 1000),
		limit = count(option(opts, "maxBytes"), 30000, 1000, 200000),
		born = now(),
		list = {},                  -- the errors kept: { key, text, cut, stack, stackCut, count, first, last, seq }
		byKey = {},                 -- text -> its entry; false -> the entry of the secret ones
		total = 0, seq = 0,
		lines = {}, times = {}, cuts = {},      -- the log, a ring: `head` is the newest
		head = 0, written = 0,
		sections = {},              -- { title, fn }, in the order they were added
		building = false,           -- true while its text is made
	}, lib.meta)
end

-- A call with a dot, or on something else, does nothing.
local function isReport(value)
	return type(value) == "table" and getmetatable(value) == lib.meta
end

function Report:Error(err, stack)
	if not isReport(self) then return nil end
	local key, text, cut = false, "<secret>", false
	if not isSecret(err) then
		text, cut = textOf(err, MAX_KEPT)
		key = text
	end
	local time = now()
	self.total, self.seq = self.total + 1, self.seq + 1
	local entry = self.byKey[key]
	if entry then
		entry.count, entry.last, entry.seq = entry.count + 1, time, self.seq
		return entry.count
	end
	entry = { key = key, text = text, cut = cut, count = 1, first = time, last = time, seq = self.seq }
	if type(stack) == "string" then entry.stack, entry.stackCut = textOf(stack, MAX_KEPT) end
	local list, at_ = self.list, #self.list + 1
	if #list >= self.maxErrors then      -- the one that came longest ago makes room
		at_ = 1
		for i = 2, #list do
			if list[i].seq < list[at_].seq then at_ = i end
		end
		self.byKey[list[at_].key] = nil
	end
	list[at_], self.byKey[key] = entry, entry
	return 1
end

-- Nothing is read, cleaned or made here but the line itself: it costs the same whether a report is ever asked.
function Report:Log(text)
	if not isReport(self) or self.maxLines == 0 then return end
	local i = self.head % self.maxLines + 1
	self.lines[i], self.cuts[i] = textOf(text, MAX_LINE)
	self.times[i] = now()
	self.head, self.written = i, self.written + 1
end

function Report:Add(title, fn)
	if not isReport(self) or isSecret(title) or type(title) ~= "string" or title == "" then return false end
	if isSecret(fn) or type(fn) ~= "function" then return false end
	title = textOf(title, MAX_TITLE)
	for _, section in next, self.sections do
		if section.title == title then
			section.fn = fn
			return true
		end
	end
	self.sections[#self.sections + 1] = { title = title, fn = fn }
	return true
end

function Report:Count()
	if not isReport(self) then return 0, 0 end
	return #self.list, self.total
end

function Report:Clean(text)
	if not isReport(self) then return "" end
	local names = askNames(self)
	if names then
		local ok, result = pcall(function() return number(clean((textOf(text, 2 ^ 30)), names)) end)
		if ok then return result end
	end
	return "<withheld>"
end

---------------------------------------------------------------------------------------------------------------------
-- The report
---------------------------------------------------------------------------------------------------------------------
-- A cleaned text as the report shows it: at most `length` bytes; of a text that was cut, the end is dropped first.
local function shown(text, cut, length)
	if not cut and #text <= length then return text end
	if cut then text = head(text, max(0, #text - TAIL)) end
	if #text > length then text = head(text, length) end
	return (gsub(text, "\1[^\2]*$", "")) .. "..."      -- not half a mark of a name
end

-- The lines after the first one of an error are set in from it.
local function setIn(text)
	local last = #text
	while last > 0 and find(" \t\n", sub(text, last, last), 1, true) do last = last - 1 end
	return (gsub(sub(text, 1, last), "\n", "\n    "))
end

local function seconds(report, time)
	if not report.born or not time then return nil end
	local passed = floor(time - report.born + 0.5)
	if passed > -1e9 and passed < 1e9 then return passed end
end

local function clientLine()
	local answers = {}
	if type(GetBuildInfo) == "function" then
		local ok, version, build, _, interface = pcall(GetBuildInfo)
		if ok then answers = { version, build, interface } end
	end
	for i = 1, 3 do
		local value = answers[i]
		if isSecret(value) or (type(value) ~= "string" and type(value) ~= "number") then value = "?" end
		answers[i] = tostring(value)
	end
	return ("client %s, build %s, interface %s"):format(answers[1], answers[2], answers[3])
end

local function byNumber(result)
	local keys, read = {}, 0
	for key in next, result do
		if type(key) == "number" then keys[#keys + 1] = key end
		read = read + 1
		if read >= MAX_ENTRIES then break end
	end
	sort(keys)
	local lines = {}
	for i = 1, #keys do
		lines[i] = isSecret(result[keys[i]]) and "<secret>" or result[keys[i]]
	end
	return lines
end

-- The lines a section gave: a list, or one text. nil when it has nothing to say.
local function linesOf(result)
	if isSecret(result) then return { "<secret>" } end
	if result == nil or result == false then return nil end
	if type(result) == "string" then
		local lines = {}
		for line in gmatch(head(result, 200000) .. "\n", "([^\n]*)\n") do lines[#lines + 1] = line end
		return lines
	end
	if type(result) == "table" then
		local ok, lines = pcall(byNumber, result)
		if ok then return lines end
	end
	return { (textOf(result, MAX_KEPT)) }
end

-- The errors kept, the latest first
local function latestFirst(report)
	local errors = {}
	for i = 1, #report.list do errors[i] = report.list[i] end
	sort(errors, function(a, b) return a.seq > b.seq end)
	return errors
end

local function cleanError(e, names) return shown(clean(e.text, names), e.cut, SHOWN_MESSAGE) end
local function cleanStack(e, names) return shown(clean(e.stack, names), e.stackCut, SHOWN_STACK) end

-- "\3" keeps the texts apart while the names get their numbers: no cleaned text holds one.
local function cleanedErrors(errors, names)
	local texts, cleaned = {}, {}
	for i, e in next, errors do
		texts[2 * i - 1], texts[2 * i] = cleanError(e, names), e.stack and cleanStack(e, names) or ""
	end
	for text in gmatch(number(concat(texts, "\3")) .. "\3", "([^\3]*)\3") do cleaned[#cleaned + 1] = text end
	return cleaned
end

function Report:Errors()
	if not isReport(self) then return {} end
	local errors, names, list = latestFirst(self), askNames(self), {}
	local ok, cleaned = pcall(cleanedErrors, errors, names)
	if not (ok and names) then cleaned = nil end
	for i, e in next, errors do
		list[i] = { message = cleaned and cleaned[2 * i - 1] or "<withheld>", count = e.count, first = e.first, last = e.last,
			stack = e.stack and (cleaned and cleaned[2 * i] or "<withheld>") or nil }
	end
	return list
end

local function build(report)
	local names, why = askNames(report)
	local out, size, limit = {}, 0, report.limit
	local function add(line)
		out[#out + 1] = line
		size = size + #line + 1
	end
	local function cleaned(value, length)
		local text, cut = textOf(value, MAX_KEPT)
		return shown(clean(text, names), cut, length or MAX_KEPT)
	end

	local title = report.version and report.name .. " " .. report.version or report.name
	if not names then
		add(cleanPaths(plain(title)))
		add(clientLine())
		add("")
		add("<withheld>: `names`: " .. why .. ", so no error, section or log is shown.")
		return concat(out, "\n")
	end
	add(cleaned(title))
	add(clientLine())

	local errors = latestFirst(report)
	add("")
	add(#errors == 0 and "== Errors: none ==" or ("== Errors: %d different, %d in all =="):format(#errors, report.total))
	for i = 1, #errors do
		if size > limit then break end
		local e = errors[i]
		local first, last = seconds(report, e.first), seconds(report, e.last)
		local when = ""
		if first and last then
			when = e.count == 1 and (" at %d s"):format(first) or (" from %d s to %d s"):format(first, last)
		end
		add(("x%d%s: %s"):format(e.count, when, setIn(cleanError(e, names))))
		if e.stack then add("    " .. setIn(cleanStack(e, names))) end
	end

	for _, section in next, report.sections do
		if size > limit then break end
		local ok, result = pcall(section.fn)
		local lines
		if ok then
			lines = linesOf(result)
		else
			lines = { "error: " .. textOf(result, MAX_KEPT) }
		end
		if lines then
			add("")
			add("== " .. cleaned(section.title) .. " ==")
			if #lines == 0 then add("(nothing)") end
			for i = 1, #lines do
				if size > limit then break end
				add(cleaned(lines[i]))
			end
		end
	end

	-- The log takes the room that is left, and its newest lines come first to it.
	if report.written > 0 and report.maxLines > 0 then
		local kept, room = {}, limit - size - 60
		local have = min(report.written, report.maxLines)
		for back = 0, have - 1 do
			local i = (report.head - 1 - back) % report.maxLines + 1
			local time = seconds(report, report.times[i])
			local line = (time and ("[%d s] "):format(time) or "") .. setIn(shown(clean(report.lines[i], names), report.cuts[i], MAX_LINE))
			room = room - #line - 1
			if room < 0 then break end
			kept[#kept + 1] = line
		end
		add("")
		add("== Log ==")
		if report.written > #kept then add(("(%d older lines are not here)"):format(report.written - #kept)) end
		for i = #kept, 1, -1 do add(kept[i]) end
	end

	local text = number(concat(out, "\n"))
	if #text > limit then
		local note = ("... report cut at %d bytes"):format(limit)
		text = head(text, limit - #note)
		text = (match(text, "^.*\n") or "") .. note
	end
	return text
end

function Report:Text()
	if not isReport(self) then return "" end
	if self.building then return "<withheld>: the report is being made" end   -- a section asked for it
	self.building = true
	local ok, text = pcall(build, self)
	self.building = false
	if ok then return text end
	return "<withheld>: the report could not be made"
end
