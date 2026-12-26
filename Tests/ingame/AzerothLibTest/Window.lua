-- A window with a box that holds the report, selected and ready to be copied.
local _, ns = ...

local WIDTH, HEIGHT = 680, 480
local window, box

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
	local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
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
	window = frame
end

function ns.show(text)
	if not window then build() end
	window:Show()
	box:SetText(text)
	box:SetFocus()
	box:HighlightText()
end
