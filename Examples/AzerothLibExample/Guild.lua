-- Guild.lua: tells the other copies of this addon in your guild which version you have, and learns theirs. Addon
-- messages only: no player sees them. One at the login ("hello"), and one in answer to the "hello" of others ("here"),
-- at most one a minute. Only "hello" is answered, so nothing goes round. What is learned stays in memory: no name of
-- another player is saved.
local _, ns = ...

local Comm = LibStub("AzerothLib-Comm-1.0")
local Client = LibStub("AzerothLib-Client-1.0")
local Safe = LibStub("AzerothLib-Safe-1.0")
local bus, timers = ns.bus, ns.timers

local PREFIX = "AzLibExample"      -- at most 16 characters, the same for everybody who runs the addon
local DELAY = 10                   -- seconds: the login is busy enough, and newcomers of one moment share one answer
local AGAIN = 60                   -- seconds at least between two answers, however many ask and whatever one sends
local MAX_VERSION = 32             -- characters
local versions = {}                -- sender -> version, in the guild you are in
local due = {}                     -- "hello", "here": what waits to be sent
local greeted = {}                 -- guild key -> true: one hello to a guild for each load of the interface
local guild                        -- the key of your guild, nil without one
local answeredAt                   -- when the last answer left

-- A version starts with a number, as 1.2.0 or v1.2.0-beta ("dev" is a copy without one). Nothing else is kept: any other
-- word could be a name, and the versions go into the report.
local function isVersion(text) return #text <= MAX_VERSION and (text == "dev" or text:match("^v?%d[%w%.%-]*$") ~= nil) end
if not isVersion(ns.VERSION) then ns.report:Log("the others will not keep this version: " .. ns.VERSION) end

local function onMessage(text, dist, sender) bus:Emit("MESSAGE", text, dist, sender) end
-- maxBytes and maxStreams bound what a stranger can make you keep of a message in pieces. One that fits in one piece
-- arrives whatever they say, so what arrives is checked below.
local ready, why = Comm:Register(PREFIX, onMessage, { maxBytes = 64, maxStreams = 8, onError = ns.onError })
if not ready then ns.report:Log("no version messages: " .. why) end

local trySend

-- After a while, and not in a fight: it can wait.
local function sendSoon(seconds)
	timers:Within(seconds or DELAY, function() timers:AfterCombat(trySend, "send after combat") end, "send")
end

function trySend()
	if not (ready and guild and next(due)) then return end
	-- While the chat is closed to addons, look again later. Client.Listen tells an opening only if it saw the closing,
	-- which is not sure: asking is.
	if Client.Restricted("chat") ~= false then return sendSoon() end
	local now = Safe.Get("GetTime")
	if not due.hello and now and answeredAt and now - answeredAt < AGAIN then return sendSoon(AGAIN - (now - answeredAt)) end
	local word = due.hello and "hello" or "here"      -- a hello carries the version too: one message does both
	if due.here then answeredAt = now end
	due.hello, due.here = nil, nil
	Comm:Send(PREFIX, word .. ":" .. ns.VERSION, "GUILD", nil, "NORMAL", function(result)
		-- no second try: a message about a version is not worth a loop
		ns.report:Log(word .. (result == 0 and " sent" or " not sent: " .. tostring(result)))
	end)
end

bus:On("CLIENT", function(what, value, reason)
	if what ~= "guild" then return end
	if value then
		ns.report:Log("the guild is known")
		if guild and guild ~= value then versions, due.here = {}, nil end      -- heard in the guild you left
		guild = value
		if not greeted[value] then
			greeted[value], due.hello = true, true
			sendSoon()
		end
	elseif reason == "none" then
		guild, versions, due.here = nil, {}, nil
	end
end)

bus:On("MESSAGE", function(text, dist, sender)
	if dist ~= "GUILD" or Client.IsPlayer(sender) == true then return end      -- your own comes back to you
	-- never trust what another client sends: the word, and the form and length of what is kept
	local word, version = text:match("^(%a+):(.+)$")
	if (word ~= "hello" and word ~= "here") or not isVersion(version) then return end
	ns.hide(sender)
	versions[sender] = version
	if word == "hello" then
		due.here = true
		sendSoon()
	end
end)

-- For your own chat: who was heard since the addon loaded.
function ns.guildLines()
	local lines = {}
	for sender, version in pairs(versions) do lines[#lines + 1] = sender .. ": " .. version end
	table.sort(lines)
	return lines
end

-- For the report: how many have which version, and no name.
ns.report:Add("Guild", function()
	local counts, lines = {}, {}
	for _, version in pairs(versions) do counts[version] = (counts[version] or 0) + 1 end
	for version, count in pairs(counts) do lines[#lines + 1] = ("version %s: %d heard"):format(version, count) end
	table.sort(lines)
	return lines
end)
