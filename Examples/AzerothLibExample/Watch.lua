-- Watch.lua: what happens in the game, said on the bus. It writes nothing and shows nothing.
local addonName, ns = ...

local Client = LibStub("AzerothLib-Client-1.0")
local Safe = LibStub("AzerothLib-Safe-1.0")
local bus = ns.bus

-- The game's events go straight to the bus. A listener that raises then stops nobody, and its error is in the report.
local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, ...) bus:Emit(event, ...) end)

local function on(event, fn)
	bus:On(event, fn)
	-- a client without this event raises: the diary then misses that line, and nothing else
	pcall(frame.RegisterEvent, frame, event)
end

local function changed(what, value, why) bus:Emit("CLIENT", what, value, why) end

on("ADDON_LOADED", function(name)
	if name ~= addonName then return end
	bus:Emit("LOADED")                -- first: what follows needs the saved data
	Client.Listen(changed, true)      -- true: tell me also what is so already
	ns.timers:Every(60, function() bus:Emit("MINUTE") end, "minute")
end)

---------------------------------------------------------------------------------------------------------------------
-- Where you are. Safe gives nil for what the client does not say, or says in secret, as it may inside a dungeon.
---------------------------------------------------------------------------------------------------------------------
local DUNGEONS = { party = true, raid = true, scenario = true }

local function place()
	local zone = Safe.Get("GetRealZoneText")
	if type(zone) ~= "string" or zone == "" then return end
	local inside, kind = Safe.Get("IsInInstance")
	bus:Emit("PLACE", zone, inside == true and DUNGEONS[kind] == true)
end

on("PLAYER_ENTERING_WORLD", place)
on("ZONE_CHANGED_NEW_AREA", place)
bus:On("KNOWN", place)      -- where you were when the diary could not write yet

on("PLAYER_LEVEL_UP", function(level) bus:Emit("LEVEL", Safe.Value(level)) end)
on("PLAYER_DEAD", function() bus:Emit("DEATH") end)

---------------------------------------------------------------------------------------------------------------------
-- Fights. Client tells their start and end, also the start of one that was going on when the addon loaded.
---------------------------------------------------------------------------------------------------------------------
local since

bus:On("CLIENT", function(what, value)
	if what ~= "combat" then return end
	local now = Safe.Get("GetTime")
	if value == true then
		since = since or now
	elseif value == false and since then
		if now then bus:Emit("FIGHT", now - since) end
		since = nil
	end
end)
