-- The text to copy. Everything in it is a fixed text, a number, a shape of a name, or a scrubbed message of the client.
local _, ns = ...

local NO_ANSWER = 30     -- seconds after the last piece left
local PROBE_WAIT = 10

local function fmt(...) return string.format(...) end

local function status(ok)
	if ok == nil then return "[not run]" end
	return ok and "[passed]" or "[failed]"
end

local function row(out, ok, title, value)
	out[#out + 1] = fmt("%s %s: %s", status(ok), title, value)
end

local function versions(out)
	out[#out + 1] = fmt("AzerothLib test report, test addon %d", ns.VERSION)
	if GetBuildInfo then
		local version, build, date, interface = GetBuildInfo()
		out[#out + 1] = fmt("Client: %s, build %s of %s, interface %s, locale %s", tostring(version), tostring(build),
			tostring(date), tostring(interface), GetLocale and tostring(GetLocale()) or "?")
	end
	local parts = {}
	for _, name in ipairs({ "AzerothLib-Bus-1.0", "AzerothLib-Comm-1.0", "AzerothLib-Timers-1.0",
		"AzerothLib-Safe-1.0", "AzerothLib-Client-1.0", "AzerothLib-Report-1.0", "AzerothLib-Store-1.0", "AzerothLib-Jobs-1.0", "AceComm-3.0", "AceDB-3.0",
		"CallbackHandler-1.0" }) do
		local lib, minor = LibStub:GetLibrary(name, true)
		parts[#parts + 1] = name .. " " .. (lib and tostring(minor) or "missing")
	end
	parts[#parts + 1] = "ChatThrottleLib " .. tostring(ChatThrottleLib and ChatThrottleLib.version or "missing")
	parts[#parts + 1] = "LibStub " .. tostring(LibStub.minor)
	out[#out + 1] = "Modules: " .. table.concat(parts, ", ")
end
ns.versions = versions   -- the report of M2 has the same first lines

local function checks(out)
	local passed, failed, missing = 0, 0, 0
	local body = {}
	local function line(ok, title, value)
		if ok == nil then missing = missing + 1 elseif ok then passed = passed + 1 else failed = failed + 1 end
		row(body, ok, title, value)
	end
	for _, entry in ipairs(ns.lines) do
		if not entry[2] then
			body[#body + 1] = "-- " .. entry[1]
		else
			local result = ns.results[entry[1]]
			if result then line(result.ok, entry[2], result.value)
			else line(nil, entry[2], ns.checking and "still running" or "type /aztest check") end
		end
	end
	body[#body + 1] = "-- Combat"
	for _, item in ipairs(ns.combatLines()) do line(item[2], item[1], item[3]) end
	out[#out + 1] = ""
	out[#out + 1] = fmt("== Checks of this client: %d passed, %d failed, %d not run ==", passed, failed, missing)
	for _, text in ipairs(body) do out[#out + 1] = text end
end

---------------------------------------------------------------------------------------------------------------------
-- What this client sent
---------------------------------------------------------------------------------------------------------------------
local function judge(entry, now)
	if entry.expect ~= "arrive" then
		if entry.answers[1] then return false, "it arrived all the same" end
		if entry.result == nil then return nil, "still waiting" end
		local said = "result " .. ns.codeName(entry.result)
		if entry.cancelAnswer ~= nil then said = said .. ", Cancel answered " .. tostring(entry.cancelAnswer) end
		return entry.result == entry.expect, said .. ", no answer"
	end
	local sent = entry.result ~= nil and "sent: " .. ns.codeName(entry.result) or "leaving"
	local crossed = entry.together and entry.engine == "ace"
		and " (AceComm sends both at once, and they can cross: docs/adr/0001)" or ""
	if entry.answers[1] then
		local good, parts = true, {}
		for _, answer in ipairs(entry.answers) do
			good = good and answer.ok
			parts[#parts + 1] = fmt("%s, %d bytes, received with %s", answer.ok and "whole" or "damaged", answer.length,
				answer.engine == "ace" and "AceComm" or "Comm")
		end
		return good, sent .. "; answer: " .. table.concat(parts, " | ") .. (good and "" or crossed)
	end
	if not entry.started then return nil, "waiting for the one before" end
	if entry.result == nil then return nil, "leaving" end
	if entry.result ~= 0 then return false, "not sent: " .. ns.codeName(entry.result) end
	if now - entry.doneAt >= NO_ANSWER then
		return false, sent .. fmt("; no answer in %d s (is the other side there, with /aztest listen?)", NO_ANSWER) .. crossed
	end
	return nil, sent .. "; waiting for the answer"
end

local function sent(out)
	local now, any = GetTime(), false
	out[#out + 1] = ""
	out[#out + 1] = "== Long messages sent by this client =="
	for _, entry in ipairs(ns.exchange.sent) do
		if not entry.probe then
			any = true
			local ok, value = judge(entry, now)
			row(out, ok, fmt("message %d, %s to %s, sent with %s", entry.n, entry.label, entry.dist,
				entry.engine == "ace" and "AceComm" or "Comm"), value)
		end
	end
	if not any then out[#out + 1] = "[not run] none yet: /aztest send, two or queue" end
end

---------------------------------------------------------------------------------------------------------------------
-- The 255 bytes
---------------------------------------------------------------------------------------------------------------------
-- The lines about the pieces of `list` that are probes; false when there is none.
local function probeLines(out, list)
	local latest, sizes, now = {}, {}, GetTime()
	for _, entry in ipairs(list) do
		if entry.probe then
			if not latest[entry.size] then sizes[#sizes + 1] = entry.size end
			latest[entry.size] = entry
		end
	end
	table.sort(sizes)
	if not sizes[1] then return false end
	local prefix = #ns.PREFIX
	local longest, waiting, details = 0, false, {}
	for _, size in ipairs(sizes) do
		local entry = latest[size]
		local arrived
		if entry.arrived then
			arrived = fmt("arrived with %d bytes%s", entry.arrived, entry.arrived == size and "" or " (cut)")
			if entry.arrived == size then longest = math.max(longest, size) end
		else
			arrived = "no answer"
			waiting = waiting or now - entry.doneAt < PROBE_WAIT
		end
		details[#details + 1] = fmt("  %d bytes of text + %d of prefix = %d, to %s: the client answered %s; %s", size, prefix,
			size + prefix, entry.dist, ns.codeName(entry.result), arrived)
	end
	local own = latest[255 - prefix]
	local whole, known, meaning = nil, nil, "no answer yet"
	if longest > 0 and not waiting then
		whole = own.arrived == own.size
		known = longest == 255 - prefix or longest == 254 - prefix or longest == 255 or longest > 255
		if longest > 255 then meaning = fmt("more than 255 bytes arrive: %d of text", longest)
		elseif longest == 255 then meaning = "the prefix is not counted: 255 bytes of text arrive whole"
		elseif longest == 255 - prefix then meaning = "the prefix is counted: text and prefix stop at 255"
		elseif longest == 254 - prefix then meaning = "the prefix and one byte more are counted in the 255"
		else meaning = fmt("unclear: the longest that arrived whole has %d bytes of text", longest) end
	end
	row(out, whole, fmt("the longest piece Comm sends, %d bytes, arrives whole", 255 - prefix),
		whole == nil and "no answer yet" or (whole and "yes" or "no"))
	row(out, known, "what the 255 bytes count", meaning)
	for _, text in ipairs(details) do out[#out + 1] = text end
	return true
end
ns.probeLines = probeLines

local function probes(out)
	out[#out + 1] = ""
	out[#out + 1] = "== The 255 bytes of one piece =="
	if not probeLines(out, ns.exchange.sent) then out[#out + 1] = "[not run] /aztest probe" end
end

---------------------------------------------------------------------------------------------------------------------
-- What this client received, and the facts of the two
---------------------------------------------------------------------------------------------------------------------
local function received(out)
	local ex = ns.exchange
	out[#out + 1] = ""
	out[#out + 1] = fmt("== Received from others: %d message(s), %d not answered, %d unreadable; answering now: %s ==",
		ex.total, ex.unanswered, ex.unreadable, ex.listening and "yes" or "no")
	for _, entry in ipairs(ex.received) do
		if entry.probe then
			out[#out + 1] = fmt("  probe %d on %s: %d bytes", entry.n, entry.dist, entry.length)
		else
			row(out, entry.ok, fmt("message %d on %s, received with %s", entry.n, entry.dist,
				entry.engine == "ace" and "AceComm" or "Comm"),
				entry.ok and fmt("%d bytes, checksum right", entry.length)
					or fmt("DAMAGED: %d bytes of %d, or a wrong checksum", entry.length, entry.expected))
		end
	end
end

local function facts(out)
	local ex = ns.exchange
	local stats, now = ns.commStats()
	out[#out + 1] = ""
	out[#out + 1] = "== Counters, codes and names =="
	if stats then
		out[#out + 1] = fmt("Comm counters%s: sent %d, refused %d, waited %d, replaced %d, cancelled %d; received %d, "
			.. "unfinished now %d, expired %d, crossed %d, orphans %d, oversize %d, evicted %d",
			now and "" or " (before AceComm took over)", stats.sent, stats.refused, stats.waited, stats.replaced,
			stats.cancelled, stats.received, stats.streams, stats.expired, stats.crossed, stats.orphans, stats.oversize,
			stats.evicted)
	end
	local codes = {}
	for name, n in pairs(ex.codes) do codes[#codes + 1] = fmt("%s x%d", name, n) end
	table.sort(codes)
	out[#out + 1] = "Results seen when sending: " .. (codes[1] and table.concat(codes, ", ") or "none yet")
	local enum = {}
	for name, value in pairs(Enum and Enum.SendAddonMessageResult or {}) do enum[#enum + 1] = { value, name } end
	table.sort(enum, function(a, b) return a[1] < b[1] end)
	for i, item in ipairs(enum) do enum[i] = item[1] .. " " .. item[2] end
	out[#out + 1] = "Enum.SendAddonMessageResult: " .. (enum[1] and table.concat(enum, ", ") or "missing")
	local shapes = {}
	for shape, n in pairs(ex.shapes) do shapes[#shapes + 1] = fmt("Sender name %s (%d event(s))", shape, n) end
	table.sort(shapes)
	for _, text in ipairs(shapes) do out[#out + 1] = text end
	if not shapes[1] then out[#out + 1] = "Sender name: none seen yet" end
	for shape in pairs(ex.targets) do out[#out + 1] = "Whisper target typed: " .. shape end
end

function ns.report()
	local out = {}
	versions(out)
	out[#out + 1] = "Sending and receiving test messages with: " .. (ns.exchange.engine == "ace" and "AceComm" or "Comm")
	checks(out)
	ns.solo.report(out)
	local ex = ns.exchange
	-- after the check with one client, empty sections of the checks with two would look like lines still to run
	if ns.solo.used() and not (ex.listening or ex.sent[1] or ex.total > 0 or ex.unreadable > 0) then
		out[#out + 1] = ""
		out[#out + 1] = "== With a second player (optional): nothing sent to one, nothing received =="
	else
		sent(out)
		probes(out)
		received(out)
	end
	facts(out)
	return ns.join(out)
end
