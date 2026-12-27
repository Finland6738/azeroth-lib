-- Window.lua: a plain window with a text ready to be copied. Nothing here is protected, so it may open at any time.
local _, ns = ...

local WIDTH, HEIGHT = 600, 400
local window, box

local function build()
	local frame = CreateFrame("Frame", "AzerothLibExampleWindow", UIParent)
	frame:SetWidth(WIDTH)
	frame:SetHeight(HEIGHT)
	frame:SetPoint("CENTER")
	frame:SetFrameStrata("DIALOG")
	frame:EnableMouse(true)      -- so that clicks do not go through it
	local back = frame:CreateTexture(nil, "BACKGROUND")
	back:SetAllPoints()
	back:SetColorTexture(0, 0, 0, 0.92)
	local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	title:SetPoint("TOPLEFT", 12, -10)
	title:SetText("Click in the text: Ctrl+A selects all, Ctrl+C copies, Esc closes")
	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT")
	-- with a name: the template of some clients looks for its scroll bar by it
	local scroll = CreateFrame("ScrollFrame", "AzerothLibExampleScroll", frame, "UIPanelScrollFrameTemplate")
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
	frame:Hide()
	window = frame      -- made once, at the first time it is asked for
end

-- keys: true when the player has just asked. A window that opens later, after a fight, must not take the keyboard: the
-- keys that move your character would write in it.
function ns.show(text, keys)
	if not window then build() end
	box:SetText((text:gsub("|", "||")))      -- "|" starts a code of the client, "||" is the sign itself
	box:SetCursorPosition(0)
	window:Show()
	if keys then
		box:SetFocus()
		box:HighlightText()
	end
end

-- A fight starts: the keys go back to your character.
ns.bus:On("CLIENT", function(what, value)
	if what == "combat" and value == true and box then box:ClearFocus() end
end)
