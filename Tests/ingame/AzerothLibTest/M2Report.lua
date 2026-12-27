-- The checks of Report (docs/adr/0008): what the texts of real errors and stacks look like, a secret error text, whether
-- the names given are left out of a report made in the game, links, and the time a full report takes.
-- The errors are raised on purpose, caught here, and reach nobody's handler. What the module makes is never put in the
-- report of these checks: it is only searched, and /aztest m2 text shows it to be looked at.
local _, ns = ...
local m2 = ns.m2

local NAME = "AzerothLibTest m2"
local STACK_LINES = 6

local list = m2.newList()
m2.report = list
local function set(id, title, ok, value) m2.set(list, id, title, ok, value) end

local function lib(name) return LibStub("AzerothLib-" .. name .. "-1.0") end

---------------------------------------------------------------------------------------------------------------------
-- The text of errors
---------------------------------------------------------------------------------------------------------------------
local function shortError()
	local nothing
	return nothing.field
end

-- what the report would have to remove
local function form(text)
	if m2.secret(text) or type(text) ~= "string" then return m2.outline(text) end
	local drive = text:find("%a:[\\/]") or text:find("^[\\/]")
	return ("%s   (absolute path: %s, \"...\": %s, backslash: %s, %d bytes)"):format(m2.outline(text), drive and "yes" or "no",
		text:find("...", 1, true) and "yes" or "no", text:find("\\", 1, true) and "yes" or "no", #text)
end

local real = {}      -- the texts, for the report that is made and searched

local function errorText(id, title, fn)
	local ok, err = pcall(fn)
	if ok then return set(id, "client: " .. title, "fact", "it did not raise") end
	real[#real + 1] = err
	set(id, "client: " .. title, "fact", form(err))
end

local function errorTexts()
	errorText("short", "an error from a short path", shortError)
	errorText("long", "an error from a very long path", m2.longError)
	errorText("chunk", "an error from loadstring", function()
		return assert(loadstring("local nothing; return nothing.field"))()
	end)
	errorText("named", "an error from loadstring with a name of its own", function()
		return assert(loadstring("local nothing; return nothing.field", "AzLibTest"))()
	end)
end

---------------------------------------------------------------------------------------------------------------------
-- What debugstack gives from the three places an addon would call it
---------------------------------------------------------------------------------------------------------------------
local stacks = {}

local function take(place)
	if type(debugstack) ~= "function" then return end
	local ok, stack = pcall(debugstack)
	stacks[place] = ok and stack or false
end

local PLACES = { { "xpcall", "an xpcall handler" }, { "bus", "onError of Bus" }, { "timers", "onError of Timers" } }

local function raiseStacks()
	xpcall(function() return m2.longError() end, function(err) take("xpcall") return err end)
	local bus = lib("Bus"):New(NAME, { quietErrors = true, onError = function() take("bus") end })
	bus:On("RAISE", function() m2.longError() end)
	bus:Emit("RAISE")
	local timers = lib("Timers"):New(NAME, { quietErrors = true, onError = function() take("timers") end })
	timers:After(0, function() m2.longError() end)
end

local function describeStack(stack)
	if m2.secret(stack) then return "secret " .. type(stack) end
	if type(stack) ~= "string" then return type(stack) end
	local lines, n = {}, 0
	for line in stack:gmatch("[^\r\n]+") do
		n = n + 1
		if n <= STACK_LINES then lines[#lines + 1] = "\n    " .. m2.outline(line) end
	end
	return ("%d line(s), %d bytes, \"...\": %s%s"):format(n, #stack, stack:find("...", 1, true) and "yes" or "no",
		table.concat(lines))
end

local function stackResults()
	for _, place in ipairs(PLACES) do
		local stack = stacks[place[1]]
		local title = "client: debugstack from " .. place[2]
		if type(debugstack) ~= "function" then set(place[1], title, "fact", "no debugstack")
		elseif stack == nil then set(place[1], title, nil, "the error handler did not run")
		else set(place[1], title, "fact", stack and describeStack(stack) or "it raised") end
	end
end

---------------------------------------------------------------------------------------------------------------------
-- A secret text of an error
---------------------------------------------------------------------------------------------------------------------
local function secretError()
	local secret = m2.secrets.string
	local title = "module: a secret error text is counted as <secret>"
	local others = "module: Bus and Timers keep <secret> for a secret error text"
	if not secret then
		set("secret", title, nil, "no secret text")
		return set("secretbus", others, nil, "no secret text")
	end
	local value = secret.value
	local err, stack
	local ran = pcall(xpcall, function() error(value) end, function(e)
		err = e
		if type(debugstack) == "function" then stack = debugstack() end
		return 0
	end)
	local kind = not ran and "xpcall raised" or (m2.secret(err) and "secret " or "plain ") .. type(err)
	set("raised", "client: the text of an error raised with a secret", "fact", kind)
	if stack ~= nil then set("secretstack", "client: debugstack of that error", "fact", describeStack(stack)) end

	local ok, result, counted = pcall(function()
		local report = lib("Report"):New(NAME .. " secret")
		local first, second = report:Error(err, stack), report:Error(err)
		local shown = report:Text():find("<secret>", 1, true) ~= nil
		return first == 1 and second == 2 and (shown or not m2.secret(err)),
			("count %s then %s, <secret> in the report: %s"):format(tostring(first), tostring(second), shown and "yes" or "no")
	end)
	if not m2.secret(err) then
		set("secret", title, nil, "the client gave a plain text for it")
	else
		set("secret", title, ok and result and true or false, ok and counted or "raised: " .. m2.outline(result))
	end

	local heard = lib("Bus"):New(NAME, { quietErrors = true })
	local timers = lib("Timers"):New(NAME, { quietErrors = true })
	heard:On("RAISE", function() error(value) end)
	local emitted = pcall(function() heard:Emit("RAISE") end)
	timers:After(0, function() error(value) end)
	m2.later(function()
		local function kept(object)
			local entry = object.errors[#object.errors]
			local message = entry and entry.message
			if type(message) == "nil" then return "nothing" end
			if m2.secret(message) then return "a secret" end
			return message == "<secret>" and "<secret>" or "another text"
		end
		local bus, timer = emitted and kept(heard) or "it raised", kept(timers)
		if not m2.secret(err) then return set("secretbus", others, nil, "the client gave a plain text for it") end
		set("secretbus", others, bus == "<secret>" and timer == "<secret>", "Bus kept " .. bus .. ", Timers kept " .. timer)
	end)
end

---------------------------------------------------------------------------------------------------------------------
-- The names: given to the module as docs/wiki/Report.md says, then searched in the report it made
---------------------------------------------------------------------------------------------------------------------
local function names()
	local Client = lib("Client")
	local out = {}
	local function add(name) out[#out + 1] = name end
	add((Client.Name()))
	add((Client.Surname()))
	local realm, written = Client.Realm()
	if realm then add(realm) add(written) end
	local ok, spaced = pcall(GetRealmName)
	if ok then add(spaced) end
	local guild, _, guildRealm = Client.Guild()
	if guild then add(guild) add(guildRealm) end
	return out
end

-- { kind, text }: the pieces the client itself gives, read here and not from the module Client
local function pieces()
	local out = {}
	local function add(kind, fn, position, arg)
		if type(fn) ~= "function" then return end
		local r = m2.pack(pcall(fn, arg))
		local text = r[1] and m2.text(r[position + 1])
		if not text then return end
		m2.know(text)
		for _, piece in ipairs(out) do
			if piece.text == text then return end
		end
		out[#out + 1] = { kind = kind, text = text }
	end
	add("name", UnitName, 1, "player")
	add("second name of UnitName", UnitName, 2, "player")
	add("name of UnitFullName", UnitFullName, 1, "player")
	add("surname or realm of UnitFullName", UnitFullName, 2, "player")
	add("realm", GetRealmName, 1)
	add("normalized realm", GetNormalizedRealmName, 1)
	add("guild", GetGuildInfo, 1, "player")
	add("realm of the guild", GetGuildInfo, 4, "player")
	return out
end

-- Every way the client writes them, together and alone
local function written(found)
	local by = {}
	for _, piece in ipairs(found) do by[piece.kind] = piece.text end
	local out = {}
	for _, piece in ipairs(found) do
		out[#out + 1] = piece.text
		out[#out + 1] = piece.text:lower()
	end
	local name, second = by["name"], by["surname or realm of UnitFullName"]
	if name then
		for _, other in ipairs({ second, by["realm"], by["normalized realm"] }) do
			out[#out + 1] = name .. "-" .. other
			out[#out + 1] = name .. " " .. other
		end
		out[#out + 1] = "|Hplayer:" .. name .. "|h[" .. name .. "]|h"
	end
	if by["guild"] then out[#out + 1] = "<" .. by["guild"] .. "> of " .. (by["realm"] or "nowhere") end
	return out
end

-- whole words only: a name is not looked for inside another word
local function holds(text, name)
	local from = 1
	while true do
		local s, e = text:find(name, from, true)
		if not s then return false end
		if not text:sub(s - 1, s - 1):match("^[%a\128-\255]") or s == 1 then
			if not text:sub(e + 1, e + 1):match("^[%a\128-\255]") then return true end
		end
		from = s + 1
	end
end

local made      -- the report of the module, for /aztest m2 text

-- The list of the errors is given out by the module: it is searched as the report is. And a list of names that cannot be
-- had is told.
local function listCheck(found)
	local given = {}      -- the client's own answers: what Client can say of them is the check above
	for i, piece in ipairs(found) do given[i] = piece.text end
	local report = lib("Report"):New(NAME, { names = given, maxErrors = 100 })
	for i, line in ipairs(written(found)) do report:Error(("%d did not answer: %s ."):format(i, line), "in function of " .. line) end
	local errors, left = report:Errors(), 0
	for _, entry in ipairs(errors) do
		local low = (entry.message .. " " .. tostring(entry.stack)):lower()
		for _, piece in ipairs(found) do
			if #piece.text > 1 and holds(low, piece.text:lower()) then left = left + 1 end
		end
	end
	local ok
	if found[1] then ok = errors[1] ~= nil and left == 0 end      -- nil: the client gave no name yet
	set("list", "module: Report's Errors() holds none of the names given", ok, ("%d error(s), %d name(s) left"):format(#errors, left))
	local why = lib("Report"):New(NAME, { names = function() return "no list" end }):Text()
	set("why", "module: a report withheld for its names says why", why:find("gave no list", 1, true) ~= nil and why:find("<withheld>", 1, true) ~= nil,
		"looked for in its text")
end

local function namesCheck()
	local title = "module: the names given as the manual says are in no report made in the game"
	local found = pieces()
	local ok, text = pcall(function()
		local report = lib("Report"):New(NAME, { names = names, maxLines = 200 })
		for _, line in ipairs(written(found)) do report:Log("seen: " .. line .. " .") end
		for _, err in ipairs(real) do report:Error(err, stacks.bus or nil) end
		report:Error("did not answer: " .. table.concat(written(found), " , "))
		return report:Text()
	end)
	if not ok then return set("names", title, false, "raised: " .. m2.outline(text)) end
	made = text
	if not found[1] then return set("names", title, nil, "the client gave no name yet") end
	-- the first two lines are the name of the addon and the client's
	local body = (text:match("^[^\n]*\n[^\n]*\n(.*)$") or ""):lower()
	local kinds, left = {}, {}
	for _, piece in ipairs(found) do
		kinds[#kinds + 1] = piece.kind
		if #piece.text > 1 and holds(body, piece.text:lower()) then left[#left + 1] = piece.kind end
	end
	local withheld = text:find("<withheld>", 1, true) or not text:find("== Log ==", 1, true)
	set("names", title, not left[1] and not withheld, withheld and "the report was withheld or has no log"
		or left[1] and "left in the report: " .. table.concat(left, ", ")
		or "none left, of: " .. table.concat(kinds, ", "))
end

function m2.madeText() return made end

---------------------------------------------------------------------------------------------------------------------
-- A link to a player and the code of a Battle.net name
---------------------------------------------------------------------------------------------------------------------
local heard = {}      -- the links seen in system messages: form -> true, at most 3
local heardCount = 0

local function cleaned(id, what, text, expect)
	local ok, clean = pcall(function() return lib("Report"):New(NAME, { names = names }):Clean(text) end)
	local good = ok and clean:find(expect, 1, true) ~= nil and not clean:find("|", 1, true)
	set(id, "module: Clean turns " .. what .. " into " .. expect, good and true or false, good and "yes" or "no")
end

local function links()
	local name = m2.text(select(2, pcall(function() return (UnitName("player")) end)))
	local link
	if type(GetPlayerLink) == "function" and name then
		local ok, value = pcall(GetPlayerLink, name, "[" .. name .. "]")
		link = ok and m2.text(value)
	end
	if link then
		m2.know(name)
		set("link", "client: a link to a player", "fact", m2.linkForm(link))
		cleaned("linkclean", "that link", link, "<name>")
	else
		set("link", "client: a link to a player", nil, "no GetPlayerLink")
	end

	local api = C_BattleNet and C_BattleNet.GetFriendAccountInfo
	local ok, account = pcall(function() local info = api(1) return info and info.accountName end)
	if ok and m2.text(account) then
		m2.know(account)
		set("code", "client: a Battle.net name", "fact", m2.linkForm(account))
		if account:find("^|K") then cleaned("codeclean", "it", account, "<name>") end
	else
		set("code", "client: a Battle.net name", nil, "no Battle.net friend, or none could be read")
	end
	local n = 0
	for text in pairs(heard) do
		n = n + 1
		set("heard" .. n, "client: a link in a system message", "fact", text)
	end
end

local ear = CreateFrame("Frame")
ear:SetScript("OnEvent", ns.guard("an event", function(_, _, message)
	if heardCount >= 3 or not m2.text(message) then return end
	-- only the link itself, never the words around it
	for link in message:gmatch("|H[^|]*|h.-|h") do
		local form = m2.linkForm(link)
		if not heard[form] and heardCount < 3 then heard[form], heardCount = true, heardCount + 1 end
	end
end))
pcall(ear.RegisterEvent, ear, "CHAT_MSG_SYSTEM")

---------------------------------------------------------------------------------------------------------------------
-- The time of a full report, with the names of the guild
---------------------------------------------------------------------------------------------------------------------
local function roster()
	local out = {}
	if type(GetNumGuildMembers) ~= "function" or type(GetGuildRosterInfo) ~= "function" then return out end
	local ok, n = pcall(GetNumGuildMembers)
	if not ok or m2.secret(n) or type(n) ~= "number" then return out end
	for i = 1, math.min(n, 1000) do
		local ran, member = pcall(GetGuildRosterInfo, i)
		if ran and m2.text(member) then out[#out + 1] = member end
	end
	return out
end

-- asks the server for the roster: it may take a moment
function m2.askRoster()
	local ask = C_GuildInfo and C_GuildInfo.GuildRoster or GuildRoster
	if type(ask) == "function" then pcall(ask) end
end

local function timing()
	local title = "client: the time of Report's Text() with a full log, 10 errors and the names of the guild"
	local measure = debugprofilestop
	if type(measure) ~= "function" then return set("time", title, nil, "no debugprofilestop") end
	local members = roster()
	local report = lib("Report"):New(NAME .. " time", { names = function() return members end })
	for i = 1, 100 do
		local member = members[(i - 1) % math.max(#members, 1) + 1] or "nobody"
		report:Log(("asked %s for the list of the things that changed since yesterday %d"):format(member, i):sub(1, 80))
	end
	local stack = ("Interface/AddOns/AzerothLibTest/M2Report.lua:1: in function <M2Report.lua:1>\n"):rep(8)
	for i = 1, 10 do
		report:Error(("Interface/AddOns/AzerothLibTest/M2Report.lua:%d: attempt to index a nil value"):format(i), stack)
	end
	local before = measure()
	local text = report:Text()
	local middle = measure()
	report:Clean("Interface/AddOns/AzerothLibTest/M2Report.lua:1: nobody did not answer")
	local after = measure()
	set("time", title, "fact", ("%d name(s) from the guild; Text() %.1f ms for %d bytes; Clean() of one line %.1f ms")
		:format(#members, middle - before, #text, after - middle))
end

---------------------------------------------------------------------------------------------------------------------
-- Running them: the second part waits for the timers and for the roster
---------------------------------------------------------------------------------------------------------------------
local waiting = {}

function m2.later(fn) waiting[#waiting + 1] = fn end

local broken = 0

local function guarded(fn)
	local ok, err = pcall(fn)
	if ok then return end
	broken = broken + 1
	set("broken " .. broken, "module: a check of Report ran", false, "raised: " .. m2.outline(err))
end

-- What M2.6 added to Bus and Timers: a repetition that always raises stops when the addon asked it.
local function additions()
	local bus = lib("Bus"):New(NAME, { events = {}, quietErrors = true })
	bus:Emit("UNKNOWN")
	local runs = 0
	local timers = lib("Timers"):New(NAME, { quietErrors = true, maxFailures = 2 })
	local handle = timers:Every(0.2, function() runs = runs + 1 error("on purpose", 0) end)
	m2.later(function()
		local entry = timers.errors[#timers.errors]
		set("additions", "module: Timers stops a repetition after maxFailures, Bus marks an unknown event",
			handle and runs == 2 and not handle:Waiting() and entry.kind == "stopped" and bus.errors[1].kind == "unknown",
			("%d run(s)"):format(runs))
	end)
end

function m2.reportChecks()
	m2.head(list, "errors")
	real, stacks, waiting = {}, {}, {}
	guarded(errorTexts)
	guarded(raiseStacks)
	guarded(secretError)
	guarded(additions)
end

function m2.reportLater()
	for _, fn in ipairs(waiting) do guarded(fn) end
	waiting = {}
	guarded(stackResults)
	m2.head(list, "names")
	guarded(namesCheck)
	guarded(function() listCheck(pieces()) end)
	guarded(links)
	guarded(timing)
end
