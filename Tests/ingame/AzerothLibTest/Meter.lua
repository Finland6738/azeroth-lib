-- How long the frames are while the owner plays, and how much of that the two addons take (docs/checklists/M6.md).
-- A frame only adds to numbers that are there already: no table and no text is made in it. The client is asked about the
-- addons only after a frame of more than 50 ms. Kept at each logout and /reload in AzerothLibTestDB.meter.
local _, ns = ...
local m2 = ns.m2
local Safe = LibStub("AzerothLib-Safe-1.0")

local EXAMPLE, TEST = "AzerothLibExample", "AzerothLibTest"
local KEPT = 12                      -- one for each start of the game or /reload
local NEAR = 15                      -- seconds after a loading screen
local LONG = 50                      -- ms: a frame after which the addons are asked about
local LIMITS = { 20, 50, 100, 250 }  -- ms
local COUNTS = { 5, 10, 50, 100 }    -- ms: the frames the profiler counts for an addon
local METRICS = { "SessionAverageTime", "PeakTime", "CountTimeOver5Ms", "CountTimeOver10Ms", "CountTimeOver50Ms",
	"CountTimeOver100Ms" }

local meter = {}
ns.meter = meter

local frame = CreateFrame("Frame")
frame:Hide()
meter.frame = frame

local running, loading, fighting, instance, nearUntil = false, false, false, false, 0
local frames, seconds, over, near, fight, inside, worst, worstNear, asked

local function clear()
	frames, seconds = 0, 0
	over, near, fight, inside = { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }
	worst, worstNear = { ms = 0, at = 0 }, { ms = 0, at = 0 }
	-- of the frames over LONG: how many were asked about, and in how many the two addons had 5 ms or more, or half
	asked = { frames = 0, part = 0, most = 0, all = 0, ours = 0 }
end
meter.clear = clear      -- also for Tests/test_ingame.lua
clear()

---------------------------------------------------------------------------------------------------------------------
-- The client's profiler, or the time of the addons' own entry points where it says nothing
---------------------------------------------------------------------------------------------------------------------
local profiler     -- { own = GetAddOnMetric, all = GetOverallMetric, game = GetApplicationMetric, ids = name -> number }
local without      -- why there is none

local function lookForProfiler()
	local state, enabled = Safe.Call("C_AddOnProfiler.IsEnabled")
	if state == "ok" and not enabled then return nil, "the profiler is switched off on this client" end
	local found = { own = Safe.Find("C_AddOnProfiler.GetAddOnMetric"), all = Safe.Find("C_AddOnProfiler.GetOverallMetric"),
		game = Safe.Find("C_AddOnProfiler.GetApplicationMetric"), ids = {} }
	if type(found.own) ~= "function" then return nil, "this client has no C_AddOnProfiler" end
	for _, name in ipairs({ "LastTime", unpack(METRICS) }) do
		local id = Safe.Find("Enum.AddOnProfilerMetric." .. name)
		if type(id) ~= "number" then return nil, "this client has no Enum.AddOnProfilerMetric." .. name end
		found.ids[name] = id
	end
	local answered, value = Safe.Call(found.own, TEST, found.ids.LastTime)
	if answered ~= "ok" or type(value) ~= "number" then return nil, "GetAddOnMetric answered " .. answered end
	return found
end

-- Without a profiler: the handlers of the test addon (ns.guard), the events of the example (Bus:Emit) and the scripts of
-- the frames of the modules. What a module does from a timer of its own, before it tells anybody, is not seen.
local clock = debugprofilestop
local depth, from, spent = 0, 0, 0
local calls, total, longestCall, slow = 0, 0, 0, { 0, 0, 0, 0 }

local function leave(...)
	depth = depth - 1
	if depth == 0 then
		local ms = clock() - from
		calls, total, spent = calls + 1, total + ms, spent + ms
		if ms > longestCall then longestCall = ms end
		for i = 1, #COUNTS do
			if ms <= COUNTS[i] then break end
			slow[i] = slow[i] + 1
		end
	end
	return ...
end

local function timed(run, ...)
	if depth == 0 then from = clock() end
	depth = depth + 1
	return leave(run(...))
end

local wrapped = false
local function wrap()
	if wrapped then return end
	wrapped = true
	local function around(old)
		return function(...)
			if ns.timed then return timed(old, ...) end
			return old(...)
		end
	end
	for _, name in ipairs({ "Client", "Comm", "Jobs", "Safe", "Timers" }) do
		local lib = LibStub("AzerothLib-" .. name .. "-1.0", true)
		for _, script in ipairs({ "OnEvent", "OnUpdate" }) do
			local old = lib and lib.frame and lib.frame:GetScript(script)
			if old then lib.frame:SetScript(script, around(old)) end
		end
	end
	local bus = LibStub("AzerothLib-Bus-1.0").prototype
	bus.Emit = around(bus.Emit)
end

---------------------------------------------------------------------------------------------------------------------
-- Each frame
---------------------------------------------------------------------------------------------------------------------
local function ask(ms)
	local ours, all
	if profiler then
		local last = profiler.ids.LastTime
		local ok, a = pcall(profiler.own, EXAMPLE, last)
		local ok2, b = pcall(profiler.own, TEST, last)
		if ok and ok2 and not m2.secret(a) and not m2.secret(b) and type(a) == "number" and type(b) == "number" then ours = a + b end
		local ok3, c = pcall(profiler.all, last)
		if ok3 and not m2.secret(c) and type(c) == "number" then all = c end
	elseif clock then
		ours = spent
	end
	if not ours then return end
	asked.frames = asked.frames + 1
	if ours >= 5 then asked.part = asked.part + 1 end
	if ours >= ms / 2 then asked.most = asked.most + 1 end
	if all and all >= ms / 2 then asked.all = asked.all + 1 end
	if ours > asked.ours then asked.ours = ours end
end

local function seen(elapsed)
	local ms = elapsed * 1000
	local close = loading or GetTime() < nearUntil
	frames, seconds = frames + 1, seconds + elapsed
	local longest = close and worstNear or worst
	if ms > longest.ms then longest.ms, longest.at, longest.fight, longest.instance = ms, ns.age(), fighting, instance end
	if ms > LIMITS[1] then
		for i = 1, #LIMITS do
			if ms <= LIMITS[i] then break end
			over[i] = over[i] + 1
			if close then near[i] = near[i] + 1 end
			if fighting then fight[i] = fight[i] + 1 end
			if instance then inside[i] = inside[i] + 1 end
		end
		if ms > LONG then ask(ms) end
	end
	depth, spent = 0, 0      -- an entry point that raised would else count for ever
end

frame:SetScript("OnUpdate", function(_, elapsed)
	local ok, err = pcall(seen, elapsed)
	if not ok then
		frame:Hide()
		ns.caught("the meter of the frames", err)
	end
end)

---------------------------------------------------------------------------------------------------------------------
-- What is kept
---------------------------------------------------------------------------------------------------------------------
local function number(value) return type(value) == "number" and value or nil end

local function share(read, ...)
	local out = {}
	for _, name in ipairs(METRICS) do
		local arguments = { ... }
		arguments[#arguments + 1] = profiler.ids[name]
		out[#out + 1] = number(Safe.Get(read, unpack(arguments))) or -1
	end
	return out
end

local function yesNo(value) return value and "yes" or "no" end

local function write(out, label, values)
	out[#out + 1] = ("[fact] profiler: %s: average %.3f ms, peak %.1f ms; frames over %s ms: %.0f, %.0f, %.0f, %.0f")
		:format(label, values[1], values[2], table.concat(COUNTS, ", "), values[3], values[4], values[5], values[6])
end

local function entry()
	local kept = { frames = frames, measured = seconds, over = over, near = near, fight = fight, inside = inside,
		worst = worst.ms, worstNear = worstNear.ms, asked = asked, how = profiler and "profiler" or "timed" }
	local out = { "AzerothLib test report, test addon " .. ns.VERSION .. ", frames while playing",
		("== Frames: %d in %.0f s of play =="):format(frames, seconds) }
	local function fact(text, ...) out[#out + 1] = "[fact] client: " .. text:format(...) end
	for i, limit in ipairs(LIMITS) do
		fact("frames over %d ms: %d; of those at or near a loading screen %d, in a fight %d, in an instance %d", limit, over[i],
			near[i], fight[i], inside[i])
	end
	for _, item in ipairs({ { "away from loading screens", worst }, { "at or near a loading screen", worstNear } }) do
		fact("longest frame %s: %.0f ms, %.0f s after the start, in a fight %s, in an instance %s", item[1], item[2].ms, item[2].at,
			yesNo(item[2].fight), yesNo(item[2].instance))
	end
	fact("limit of frames a second: maxFPS %s, in the background %s, targetFPS %s", tostring(Safe.Get("C_CVar.GetCVar", "maxFPS")),
		tostring(Safe.Get("C_CVar.GetCVar", "maxFPSBk")), tostring(Safe.Get("C_CVar.GetCVar", "targetFPS")))
	fact("frames over %d ms after which the two addons were asked: %d; they had 5 ms or more in %d, half of the frame or more in %d"
		.. " (most in one: %.1f ms); all addons had half or more in %d", LONG, asked.frames, asked.part, asked.most, asked.ours, asked.all)
	Safe.Call("UpdateAddOnMemoryUsage")
	for _, addon in ipairs({ EXAMPLE, TEST }) do
		local memory = number(Safe.Get("GetAddOnMemoryUsage", addon))
		if memory then fact("memory of %s at the exit: %.0f KB", addon, memory) end
	end
	fact("the modules in use are those of %s: what their own frames and timers do is counted to that addon, also when they call"
		.. " the other", ns.loadedBefore and "an addon that loaded before this one, the example" or TEST)
	if profiler then
		kept.addons = { [EXAMPLE] = share(profiler.own, EXAMPLE), [TEST] = share(profiler.own, TEST) }
		kept.all, kept.game = share(profiler.all), share(profiler.game)
		write(out, EXAMPLE, kept.addons[EXAMPLE])
		write(out, TEST, kept.addons[TEST])
		write(out, "all addons", kept.all)
		write(out, "the whole game", kept.game)
	else
		kept.why, kept.calls, kept.total, kept.longestCall, kept.slow = without, calls, total, longestCall, slow
		out[#out + 1] = "[fact] profiler: none: " .. tostring(without)
		out[#out + 1] = ("[fact] the two addons, their entry points timed by the test addon: %d call(s), %.0f ms in all, the longest %.1f ms;"
			.. " over %s ms: %d, %d, %d, %d"):format(calls, total, longestCall, table.concat(COUNTS, ", "), slow[1], slow[2], slow[3], slow[4])
	end
	local stamped = ns.stamp(ns.join(out))
	for key, value in pairs(kept) do stamped[key] = value end
	return stamped
end

local function keep()
	if not running or frames == 0 then return end
	local saved = ns.db()
	if type(saved.meter) ~= "table" then saved.meter = {} end
	local list = saved.meter
	list[#list + 1] = entry()
	while #list > KEPT do table.remove(list, 1) end
end

---------------------------------------------------------------------------------------------------------------------
-- When
---------------------------------------------------------------------------------------------------------------------
-- From the first time the owner plays in this start. Play.lua says when.
function meter.start()
	if running then return end
	running = true
	clear()
	profiler, without = lookForProfiler()
	if not profiler and clock then
		wrap()
		ns.timed = timed
	end
	fighting, instance = m2.yes(InCombatLockdown), m2.yes(IsInInstance)
	frame:Show()
end

function meter.stop()
	running, ns.timed = false, nil
	frame:Hide()
end

local events = {}
function events.PLAYER_LOGOUT() keep() end
function events.PLAYER_REGEN_DISABLED() fighting = true end
function events.PLAYER_REGEN_ENABLED() fighting = false end
function events.PLAYER_LEAVING_WORLD() loading = true end
events.LOADING_SCREEN_ENABLED = events.PLAYER_LEAVING_WORLD
function events.LOADING_SCREEN_DISABLED() loading, nearUntil = false, GetTime() + NEAR end
function events.PLAYER_ENTERING_WORLD()
	events.LOADING_SCREEN_DISABLED()
	instance = m2.yes(IsInInstance)
end

local ear = CreateFrame("Frame")
ear:SetScript("OnEvent", ns.guard("an event", function(_, event) events[event]() end))
for event in pairs(events) do pcall(ear.RegisterEvent, ear, event) end
