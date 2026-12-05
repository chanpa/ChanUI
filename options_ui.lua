local CUI = CUI
local UI = {}
CUI.OptionsUI = UI

local OPTIONS_FONT = "Interface\\AddOns\\ChanUI\\media\\font\\Expressway.ttf"
local TEXT = { 0.94, 0.96, 1 }
local SURFACE = { 0.105, 0.13, 0.18, 0.98 }

UI.font = OPTIONS_FONT

-- Each page keeps its own controls. An element stays with its original
-- parent and role, even when the page renders a different set of options.
function UI.InitPool(root)
	root.optionsPool = { used = {} }
end

local function Acquire(parent, key, create)
	local pool = parent.optionsPool
	if not pool then return create() end
	parent.optionsChildren = parent.optionsChildren or {}
	local slots = parent.optionsChildren[key]
	if not slots then
		slots = { count = 0 }
		parent.optionsChildren[key] = slots
	end
	slots.count = slots.count + 1
	local object = slots[slots.count]
	if not object then
		object = create()
		object.optionsPool = pool
		object.optionsSlots = slots
		slots[slots.count] = object
	end
	pool.used[#pool.used + 1] = object
	object:Show()
	return object
end

function UI.Frame(parent, kind, role, template)
	return Acquire(parent, "frame:" .. role, function()
		return CreateFrame(kind, nil, parent, template)
	end)
end

function UI.Texture(parent, layer)
	return Acquire(parent, "texture:" .. layer, function()
		return parent:CreateTexture(nil, layer)
	end)
end

function UI.SetScript(frame, script, handler)
	if frame.optionsSlots then
		frame.optionsScripts = frame.optionsScripts or {}
		if frame.optionsScripts[script] == nil then
			frame.optionsScripts[script] = frame:GetScript(script) or false
		end
	end
	frame:SetScript(script, handler)
end

function UI.ResetPool(root)
	local used = root.optionsPool.used
	for index = #used, 1, -1 do
		local object = used[index]
		if object:IsObjectType("EditBox") then
			object:ClearFocus()
			object.lastCursorY, object.cursorOffset, object.cursorHeight = nil, nil, nil
		end
		if object.optionsScripts then
			for script, original in pairs(object.optionsScripts) do
				object:SetScript(script, original or nil)
			end
			wipe(object.optionsScripts)
		end
		object:Hide()
		object:ClearAllPoints()
		object.optionsSlots.count = 0
		used[index] = nil
	end
end

function UI.StyleFont(fontString, size, color, flags)
	fontString:SetFont(OPTIONS_FONT, size or 13, flags or "")
	fontString:SetTextColor(unpack(color or TEXT))
end

function UI.Font(parent, size, color, layer)
	layer = layer or "OVERLAY"
	local fs = Acquire(parent, "font:" .. layer, function()
		return parent:CreateFontString(nil, layer, "GameFontHighlightSmall")
	end)
	UI.StyleFont(fs, size, color)
	fs:SetJustifyH("CENTER")
	fs:SetWordWrap(true)
	return fs
end

function UI.Fill(frame, color)
	local texture = UI.Texture(frame, "BACKGROUND")
	texture:SetAllPoints()
	texture:SetColorTexture(unpack(color))
	return texture
end

function UI.BindAction(button, onClick, enabled)
	UI.SetScript(button, "OnClick", onClick)
	button:SetEnabled(enabled ~= false)
end

function UI.MakeButton(parent, label, width, height, onClick)
	local button = UI.Frame(parent, "Button", "action")
	button:SetSize(width, height)
	button.bg = UI.Fill(button, SURFACE)
	button.text = UI.Font(button, 13, TEXT)
	button.text:SetPoint("CENTER")
	button.text:SetText(label)
	UI.SetScript(button, "OnEnter", function() button.bg:SetColorTexture(0.16, 0.23, 0.33, 1) end)
	UI.SetScript(button, "OnLeave", function() button.bg:SetColorTexture(unpack(SURFACE)) end)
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
	local row = UI.Frame(parent, "Frame", "listRow")
	row.bg = UI.Fill(row, LIST_ROW_COLORS[1])
	return row
end

function UI.CreateTextInput(parent, bordered)
	local input = UI.Frame(parent, "EditBox", "textInput", "BackdropTemplate")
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
