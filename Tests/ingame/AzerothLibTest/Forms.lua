-- The part of M2 (Safe, Client, Report), its base: what a value of the client looks like, without its text, and the lines
-- of its report. Everything that part puts in a report goes through here, and not through the module Report, which is
-- one of the things it checks.
local _, ns = ...

local m2 = { asked = 0 }
ns.m2 = m2

---------------------------------------------------------------------------------------------------------------------
-- Values of the client, which may be secret
---------------------------------------------------------------------------------------------------------------------
-- Asked before anything else is done with a value of the client. A check that raises means secret.
function m2.secret(value)
	if type(value) == "nil" or issecretvalue == nil then return false end
	local ok, plain = pcall(function() return issecretvalue(value) == false end)
	return not (ok and plain)
end

-- true only for a plain true
function m2.yes(fn, ...)
	if type(fn) ~= "function" then return false end
	local ok, answer = pcall(fn, ...)
	return ok and not m2.secret(answer) and answer == true
end

function m2.pack(...) return { n = select("#", ...), ... } end

-- A readable text that is not empty, or nil
function m2.text(value)
	if not m2.secret(value) and type(value) == "string" and value ~= "" then return value end
end

---------------------------------------------------------------------------------------------------------------------
-- Names this client knows: kept in memory only, and hidden in every outline
---------------------------------------------------------------------------------------------------------------------
local known = {}   -- word in lower case -> true

function m2.know(value)
	local text = m2.text(value)
	if not text then return end
	for word in text:gmatch("[^%s%-/'|]+") do
		if #word >= 2 then known[word:lower()] = true end
	end
end

---------------------------------------------------------------------------------------------------------------------
-- Forms
---------------------------------------------------------------------------------------------------------------------
local CHARACTER = "[%z\1-\127\194-\244][\128-\191]*"
local SHOWN = 60      -- characters of a form

local function length(text)
	local n = 0
	for _ in text:gmatch(CHARACTER) do n = n + 1 end
	return n
end

-- A name or another text of the client, letter by letter: "A" a capital, "a" a small letter, "9" a digit, "*" a letter
-- outside ASCII; spaces and punctuation as they are.
function m2.form(text)
	local out = {}
	for char in text:gmatch(CHARACTER) do
		if #out >= SHOWN then out[#out + 1] = "..." break end
		if char == "\194\160" then out[#out + 1] = "<nbsp>"
		elseif #char > 1 then out[#out + 1] = "*"
		elseif char:match("^%u") then out[#out + 1] = "A"
		elseif char:match("^%l") then out[#out + 1] = "a"
		elseif char:match("^%d") then out[#out + 1] = "9"
		elseif char:match("^%c") then out[#out + 1] = "<ctl>"
		else out[#out + 1] = char end
	end
	return table.concat(out)
end

local function quoted(text) return ('"%s" (%d bytes)'):format(m2.form(text), #text) end

function m2.value(value)
	if m2.secret(value) then return "secret " .. type(value) end
	local kind = type(value)
	if kind == "nil" or kind == "boolean" then return tostring(value) end
	if kind == "string" then return value == "" and "empty text" or quoted(value) end
	return kind == "number" and "number" or kind
end

-- Words an error or a stack of this addon may hold. Every other word is shown as its length, between "<" and ">".
local WORDS = {}
for word in ([[Interface AddOns AzerothLibTest AzerothLib Libs LibStub Bus Comm Timers Safe Client Report AzLibTest
	Forms M2Safe M2Client M2Report M2 AnErrorRaisedInAFileWhoseNameIsLongEnoughForLuaToShortenItsPath
	lua xml string C in function main chunk tail attempt to index a an nil value global local field upvalue method call
	perform arithmetic on compare concatenate number boolean table userdata secret with line of nbsp raised purpose by
	check]]):gmatch("%S+") do
	WORDS[#WORDS + 1] = word
	WORDS[word] = true
end

-- More words that are no name: those of the invented data of a check.
function m2.allow(words)
	for word in words:gmatch("%S+") do
		if not WORDS[word] then
			WORDS[#WORDS + 1] = word
			WORDS[word] = true
		end
	end
end

-- what is left of a word of a path that was shortened from its start
local function endOfAWord(word)
	if #word < 2 then return false end
	for _, whole in ipairs(WORDS) do
		if whole:sub(-#word) == word then return true end
	end
	return false
end

-- A text of an error or a line of a stack: paths, separators and the words of errors stay, the rest is masked.
function m2.outline(value)
	if m2.secret(value) then return "secret " .. type(value) end
	if type(value) ~= "string" then return "a " .. type(value) end
	local text = value:gsub("\194\160", "<nbsp>"):gsub("[%z\1-\31\127]", " ")
	local out, size, pos = {}, 0, 1
	while pos <= #text do
		if size > 220 then out[#out + 1] = "..." break end
		local word = text:match("^[%w\128-\255]+", pos)
		local piece = word or text:sub(pos, pos)
		if word then
			local plain = WORDS[word] or (word:match("^%d+$") and #word <= 4)
				or (text:sub(pos - 3, pos - 1) == "..." and endOfAWord(word))
			if known[word:lower()] or not plain then piece = "<" .. length(word) .. ">" end
		end
		out[#out + 1] = piece
		size = size + #piece
		pos = pos + #(word or piece)
	end
	return table.concat(out)
end

local LINKS = { player = true, BNplayer = true, playerCommunity = true, BNplayerCommunity = true, playerGM = true,
	unit = true }

-- A link or a code of a Battle.net name: its signs, and the form of what is between them.
function m2.linkForm(text)
	local code = text:match("^|K(.-)|k$")
	if code then return "|K" .. m2.form(code) .. "|k" end
	local kind, data, shown = text:match("|H([^:|]*):?([^|]*)|h(.-)|h")
	if not kind then return m2.form(text) end
	return ("|H%s:%s|h%s|h"):format(LINKS[kind] and kind or "<another>", m2.form(data), m2.form(shown))
end

---------------------------------------------------------------------------------------------------------------------
-- Is a text one of the others, or made of them?
---------------------------------------------------------------------------------------------------------------------
local WITHOUT = { { "spaces", "[ ]" }, { "hyphens", "[%-]" }, { "apostrophes", "[']" }, { "spaces and hyphens", "[ %-]" },
	{ "spaces, hyphens and apostrophes", "[ %-']" } }

local function same(text, refs)
	for _, ref in ipairs(refs) do
		if ref.text == text then return ref.label end
	end
	for _, rule in ipairs(WITHOUT) do
		for _, ref in ipairs(refs) do
			if (ref.text:gsub(rule[2], "")) == text then return ref.label .. " without " .. rule[1] end
		end
	end
	for _, ref in ipairs(refs) do
		if ref.text:lower() == text:lower() then return ref.label .. " in other capitals" end
	end
	for _, ref in ipairs(refs) do
		if ref.text:match("^(%S+)%s") == text then return "the first word of " .. ref.label end
	end
end

local function made(text, refs, depth)
	local found = same(text, refs)
	if found or depth > 2 then return found end
	for i in text:gmatch("()[ %-/]") do
		local left = same(text:sub(1, i - 1), refs)
		local right = left and made(text:sub(i + 1), refs, depth + 1)
		if right then return left .. " + '" .. text:sub(i, i) .. "' + " .. right end
	end
	for _, ref in ipairs(refs) do
		if text:sub(1, #ref.text) == ref.text then
			local right = same(text:sub(#ref.text + 1), refs)
			if right then return ref.label .. " + " .. right end
		end
	end
end

-- refs = { { label, text }, ... }, all readable. A key ends with "-" or starts with "/" on a client without realms.
function m2.relation(text, refs)
	local before, after, body = "", "", text
	if body:sub(1, 1) == "/" then before, body = "'/' + ", body:sub(2) end
	if #body > 1 and body:sub(-1) == "-" then after, body = " + '-'", body:sub(1, -2) end
	local found = made(body, refs, 1)
	return found and before .. found .. after
end

---------------------------------------------------------------------------------------------------------------------
-- The lines of a part of the report. ok: true, false, nil (not run) or "fact".
---------------------------------------------------------------------------------------------------------------------
function m2.newList() return { order = {}, byId = {} } end

-- A later run that could see less does not take back what an earlier one saw.
function m2.set(list, id, title, ok, value)
	local old = list.byId[id]
	if not old then list.order[#list.order + 1] = id
	elseif ok == nil and old.ok ~= nil then return end
	list.byId[id] = { title = title, ok = ok, value = value }
end

function m2.head(list, title) m2.set(list, "head " .. title, title, "head") end

function m2.write(out, list)
	for _, id in ipairs(list.order) do
		local line = list.byId[id]
		if line.ok == "head" then
			out[#out + 1] = "-- " .. line.title
		else
			local status = line.ok == nil and "not run" or line.ok == "fact" and "fact" or line.ok and "passed" or "failed"
			out[#out + 1] = ("[%s] %s: %s"):format(status, line.title, line.value)
		end
	end
end
