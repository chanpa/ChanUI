local CUI = CUI
local UI = {}
CUI.OptionsUI = UI

local OPTIONS_FONT = "Interface\\AddOns\\ChanUI\\media\\font\\Expressway.ttf"
local TEXT = { 0.94, 0.96, 1 }
local SURFACE = { 0.105, 0.13, 0.18, 0.98 }

UI.font = OPTIONS_FONT

function UI.StyleFont(fontString, size, color, flags)
	fontString:SetFont(OPTIONS_FONT, size or 13, flags or "")
	fontString:SetTextColor(unpack(color or TEXT))
end

function UI.Font(parent, size, color, layer)
	local fs = parent:CreateFontString(nil, layer or "OVERLAY", "GameFontHighlightSmall")
	UI.StyleFont(fs, size, color)
	return fs
end

function UI.Fill(frame, color)
	local texture = frame:CreateTexture(nil, "BACKGROUND")
	texture:SetAllPoints()
	texture:SetColorTexture(unpack(color))
	return texture
end

function UI.BindAction(button, onClick, enabled)
	button:SetScript("OnClick", onClick)
	button:SetEnabled(enabled ~= false)
end

function UI.MakeButton(parent, label, width, height, onClick)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(width, height)
	button.bg = UI.Fill(button, SURFACE)
	button.text = UI.Font(button, 13, TEXT)
	button.text:SetPoint("CENTER")
	button.text:SetText(label)
	button:SetScript("OnEnter", function() button.bg:SetColorTexture(0.16, 0.23, 0.33, 1) end)
	button:SetScript("OnLeave", function() button.bg:SetColorTexture(unpack(SURFACE)) end)
	UI.BindAction(button, onClick)
	return button
end

local LIST_ROW_COLORS = {
	{ 0.14, 0.17, 0.23, 1 },
	{ 0.09, 0.12, 0.18, 1 },
}

function UI.SetRowColor(row, index, colors, activeColor)
	local stripes = colors or LIST_ROW_COLORS
	row.bg:SetColorTexture(unpack(activeColor or stripes[(index - 1) % #stripes + 1]))
end

function UI.CreateRow(parent)
	local row = CreateFrame("Frame", nil, parent)
	row.bg = UI.Fill(row, LIST_ROW_COLORS[1])
	return row
end

function UI.CreateTextInput(parent, bordered)
	local input = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
	input:SetAutoFocus(false)
	UI.StyleFont(input, 12)
	input:SetTextInsets(8, 8, 5, 5)
	if bordered then
		input:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
		input:SetBackdropColor(0.035, 0.045, 0.06, 1)
		input:SetBackdropBorderColor(0.22, 0.27, 0.35, 1)
	end
	return input
end
