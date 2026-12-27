-- What can only be seen around a fight. It listens from the moment the addon loads and sends nothing: the player fights
-- anything, and the report says what happened.
local _, ns = ...

local timers = LibStub("AzerothLib-Timers-1.0"):New("AzerothLibTest combat", { quietErrors = true })
local combat
local protected   -- a frame the client protects, made out of combat

local function clear()
	combat = { started = 0, ended = 0, screens = 0, arguments = 0, fight = nil }
end
clear()
ns.clearCombat = clear

local function lockdown()
	if type(InCombatLockdown) ~= "function" then return "missing" end
	local answer = InCombatLockdown()
	if issecretvalue and issecretvalue(answer) then return "secret" end
	return tostring(answer)
end

if not (InCombatLockdown and InCombatLockdown()) then
	local ok, frame = pcall(CreateFrame, "Frame", nil, UIParent, "SecureHandlerBaseTemplate")
	if ok and frame and frame.IsProtected and frame:IsProtected() then protected = frame end
end

local function started(...)
	combat.started = combat.started + 1
	combat.arguments = math.max(combat.arguments, select("#", ...))
	local fight = { atStart = lockdown() }
	combat.fight = fight
	-- asked while the event is delivered, and again one frame later: each must wait for the end
	timers:AfterCombat(function() fight.insideAt = GetTime() end, "inside")
	timers:After(0, function()
		if not fight.endedAt then timers:AfterCombat(function() fight.duringAt = GetTime() end, "during") end
	end)
end

local function ended(...)
	combat.arguments = math.max(combat.arguments, select("#", ...))
	local fight = combat.fight
	if not fight or fight.endedAt then return end
	combat.ended = combat.ended + 1
	fight.endedAt, fight.atEnd = GetTime(), lockdown()
	if protected then
		local shown = protected:IsShown() and true or false
		pcall(shown and protected.Hide or protected.Show, protected)
		fight.changed = (protected:IsShown() and true or false) ~= shown
	end
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", ns.guard("an event", function(_, event, ...)
	if event == "PLAYER_REGEN_DISABLED" then
		started(...)
	elseif event == "PLAYER_REGEN_ENABLED" then
		ended(...)
	else
		combat.screens = combat.screens + 1
	end
end))
for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }) do
	pcall(frame.RegisterEvent, frame, event)
end

-- The lines of the report about the last fight: { title, ok, value }, ok nil when it was not seen.
function ns.combatLines()
	local fight = combat.fight or {}
	local over = fight.endedAt ~= nil
	local waitingFor = combat.fight and "not seen yet: end the fight, then /aztest report"
		or "not seen yet: fight something, then /aztest report"
	local out = {}
	local function line(title, known, ok, value)
		if known then out[#out + 1] = { title, ok and true or false, value }
		else out[#out + 1] = { title, nil, waitingFor } end
	end
	-- work asked in the fight ran when it ended, not before: in the same frame as the event of the end, or later
	local function kept(title, at)
		if not over then return line(title, false) end
		if not at then return line(title, true, false, "did not run") end
		line(title, true, at >= fight.endedAt, at >= fight.endedAt and "ran when the fight ended" or "ran during the fight")
	end

	line("the two combat events carry no arguments", combat.fight ~= nil, combat.arguments == 0,
		combat.arguments .. " argument(s)")
	line("InCombatLockdown answers during PLAYER_REGEN_DISABLED", combat.fight ~= nil,
		fight.atStart == "true" or fight.atStart == "false", "answered " .. tostring(fight.atStart))
	line("InCombatLockdown is off during PLAYER_REGEN_ENABLED", over, fight.atEnd == "false",
		"answered " .. tostring(fight.atEnd))
	if over and not protected then
		out[#out + 1] = { "a protected frame can be changed during PLAYER_REGEN_ENABLED", nil,
			"no protected frame could be made when the addon loaded" }
	else
		line("a protected frame can be changed during PLAYER_REGEN_ENABLED", over, fight.changed,
			fight.changed and "it was shown or hidden" or "the client did not let it change")
	end
	kept("AfterCombat asked inside PLAYER_REGEN_DISABLED waited", fight.insideAt)
	kept("AfterCombat asked during the fight ran when it ended", fight.duringAt)
	line("every fight that began was told to end", over, combat.started == combat.ended,
		("%d began, %d ended, %d loading screen(s)"):format(combat.started, combat.ended, combat.screens))
	return out
end
