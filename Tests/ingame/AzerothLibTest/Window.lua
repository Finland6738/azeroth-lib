-- How a report gets out: a saved variable, written to disk at the next /reload or logout, a line in the chat, and a
-- window with a box that holds the report, selected and ready to be copied. The window is the second way: a report is
-- not lost when the box shows nothing.
local _, ns = ...

local WIDTH, HEIGHT = 680, 480
local window, scroll, box

local function fmt(...) return string.format(...) end
local function secret(value) return issecretvalue ~= nil and issecretvalue(value) == true end

---------------------------------------------------------------------------------------------------------------------
-- Nothing secret and nothing an edit box cannot read
---------------------------------------------------------------------------------------------------------------------
-- The lines of a report, in place: a secret one is left out, as a secret text could not be shown or saved.
function ns.plain(lines)
	for i = 1, #lines do
		if secret(lines[i]) then lines[i] = "[a secret line is left out]" end
	end
	return lines
end

function ns.join(lines) return table.concat(ns.plain(lines), "\n") end

-- A run of bytes outside ASCII, with "?" for each one that is not part of a UTF-8 character.
local function utf8Only(run)
	local out, i = {}, 1
	while i <= #run do
		local first = run:byte(i)
		local n = first >= 194 and first <= 223 and 2 or first >= 224 and first <= 239 and 3
			or first >= 240 and first <= 244 and 4
		local char = n and run:match("^.[\128-\191]*", i)
		if char and #char >= n then
			out[#out + 1] = char:sub(1, n)
			i = i + n
		else
			out[#out + 1] = "?"
			i = i + 1
		end
	end
	return table.concat(out)
end

local function readable(text)
	if secret(text) then return "[this report is secret and cannot be shown]" end
	text = text:gsub("[%z\1-\8\11-\31\127]", "?")
	return (text:gsub("[\128-\255]+", utf8Only))
end

---------------------------------------------------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------------------------------------------------
local function build()
	local frame = CreateFrame("Frame", "AzerothLibTestWindow", UIParent)
	frame:SetWidth(WIDTH)
	frame:SetHeight(HEIGHT)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:EnableMouse(true)
	local back = frame:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(0, 0, 0, 0.92)
	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPLEFT", 12, -10)
	title:SetText("AzerothLib test: Ctrl+A selects all, Ctrl+C copies, Esc closes")
	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT")
	-- with a name: the template of some clients looks for its scroll bar by it
	scroll = CreateFrame("ScrollFrame", "AzerothLibTestScroll", frame, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 12, -34)
	scroll:SetPoint("BOTTOMRIGHT", -32, 12)
	box = CreateFrame("EditBox", nil, scroll)
	box:SetMultiLine(true)
	box:SetAutoFocus(false)
	box:SetMaxLetters(0)
	box:SetFontObject(ChatFontNormal)
	box:SetWidth(WIDTH - 50)
	box:SetScript("OnEscapePressed", function() frame:Hide() end)
	scroll:SetScrollChild(box)
	frame:Hide()      -- a new frame is shown: it is shown again once the box holds its text
	window = frame
end

-- What a method of a frame answers, as a text; "?" when it cannot be asked.
local function ask(frame, method)
	local ok, answer = pcall(function() return frame[method](frame) end)
	if not ok then return "?" end
	if method == "GetText" then answer = type(answer) == "string" and #answer or type(answer) end
	local text = type(answer) == "number" and fmt("%d", answer) or tostring(answer)
	return secret(text) and "secret" or text
end

-- What the box really holds, a frame after it was given its text: should the window be empty, the file says why.
-- given: the bytes of the text; plain: the same with "|" once, as a client may give it back. entry: the saved report.
local function measure(given, plain, entry)
	if not box then return end
	local held = ask(box, "GetText")
	if entry then
		entry.window = fmt("given %d bytes; the box holds %s, %s letters, %s x %s, visible %s; the scroll frame %s x %s; "
			.. "the window visible %s", given, held, ask(box, "GetNumLetters"), ask(box, "GetWidth"), ask(box, "GetHeight"),
			ask(box, "IsVisible"), ask(scroll, "GetWidth"), ask(scroll, "GetHeight"), ask(window, "IsVisible"))
	end
	if tonumber(held) ~= given and tonumber(held) ~= plain then
		ns.say(fmt("the window holds %s bytes of %d: do not copy it, the saved report is whole", held, given))
	end
end

ns.show = ns.guard("the window", function(text, entry)
	-- "|" starts a code in a text of the client, and "||" is the sign itself
	text = readable(text)
	local shown = text:gsub("|", "||")
	if not window then build() end
	box:SetText(shown)
	box:SetCursorPosition(0)
	scroll:SetVerticalScroll(0)
	window:Show()
	box:SetFocus()
	box:HighlightText()
	ns.later(0, function() measure(#shown, #text, entry) end)
end)

---------------------------------------------------------------------------------------------------------------------
-- The saved reports: AzerothLibTestDB[key] = { last = { text, build, seconds }, before = the one before }
---------------------------------------------------------------------------------------------------------------------
local function report(value) return type(value) == "table" and type(value.text) == "string" end

-- Keeps the text as the latest report of its key, and the one before. Returns the new entry.
local function save(key, text)
	local saved = ns.db()
	local kept = saved[key]
	if type(kept) ~= "table" then kept = {} end
	local before, last = kept.before, kept.last
	if report(last) and last.text ~= text then before = last end
	local entry = ns.stamp(text)
	saved[key] = { before = report(before) and before or nil, last = entry }
	return entry
end

local function count(text, status)
	local n = 0
	for _ in ("\n" .. text):gmatch("\n%[" .. status .. "%]") do n = n + 1 end
	return n
end

-- Saves a report without a word, for /aztest go. Returns its text, and as pcall does whether it was saved, and the entry.
function ns.keep(key, text)
	text = readable(text)
	if ns.errors[1] then
		local lines = { text, "", fmt("== Errors of the test addon: %d ==", #ns.errors) }
		for _, entry in ipairs(ns.errors) do
			lines[#lines + 1] = fmt("[failed] test addon: %s (%d time(s))", entry.text, entry.times)
		end
		text = table.concat(lines, "\n")
	end
	return text, pcall(save, key, text)
end

-- A report is ready: saved, said in the chat, and shown. key: "all", "solo", "check", "report" or "m2".
function ns.publish(key, given)
	local text, saved, entry = ns.keep(key, given)
	ns.say(fmt("report ready: %d passed, %d failed, %d not run, %d bytes; %s", count(text, "passed"),
		count(text, "failed"), count(text, "not run"), #text,
		saved and "saved at the next /reload" or "NOT SAVED: " .. ns.scrub(entry)))
	ns.show(text, saved and entry or nil)
end
