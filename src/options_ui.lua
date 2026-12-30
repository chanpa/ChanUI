local CUI = CUI
local AceGUI = LibStub("AceGUI-3.0")
local UI = {}
local draftInputs = {}
CUI.OptionsUI = UI

local OPTIONS_FONT = "Interface\\AddOns\\ChanUI\\media\\font\\Expressway.ttf"
local MUTED = { 0.66, 0.64, 0.62 }
local TEXT = { 0.95, 0.94, 0.92 }
local SURFACE = { 0.13, 0.12, 0.115, 0.98 }

UI.font = OPTIONS_FONT

-- Rows act on button-up. Keep their bindings through a held press, including
-- a release outside the button, then let OnClick finish before rendering.
function UI.CancelListRefresh(frame)
	if frame.refreshTimer then
		frame.refreshTimer:Cancel()
		frame.refreshTimer = nil
	end
	if frame.waitingForRelease then
		frame:UnregisterEvent("GLOBAL_MOUSE_UP")
		frame:SetScript("OnEvent", nil)
		frame.waitingForRelease = nil
	end
end

function UI.DeferListRefresh(frame, refresh, afterEdit)
	if frame.refreshTimer or frame.waitingForRelease then return true end
	if afterEdit then
		frame.refreshTimer = C_Timer.NewTimer(0, function()
			frame.refreshTimer = nil
			refresh()
		end)
	elseif IsMouseButtonDown() then
		frame.waitingForRelease = true
		frame:SetScript("OnEvent", function()
			UI.CancelListRefresh(frame)
			UI.DeferListRefresh(frame, refresh, true)
		end)
		frame:RegisterEvent("GLOBAL_MOUSE_UP")
	else
		return false
	end
	return true
end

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
			draftInputs[object] = nil
			object:ClearFocus()
			object.rangeBinding = nil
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
		object.actionBinding = nil
		object.colorBinding = nil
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

-- A button can change rows or Profiles during a press. Keep the original
-- binding on the frame through recycling, even when the scripts change.
function UI.BindGesture(button, event, getBinding, activate, onPress)
	UI.SetScript(button, "OnMouseDown", activate and function(...)
		button.pressedBinding, button.pressedProfile = getBinding(), CUI.optionsProfileContext
		if onPress then onPress(...) end
	end)
	UI.SetScript(button, event, activate and function(...)
		local current = getBinding()
		if not current then return end
		local binding, profile = button.pressedBinding, button.pressedProfile
		button.pressedBinding, button.pressedProfile = nil, nil
		-- A keyboard click can arrive without a press. A mouse-up cannot.
		if (event == "OnClick" and not profile) or (binding == current and profile == CUI.optionsProfileContext) then
			return activate(...)
		end
	end)
end

function UI.BindSlider(slider, getBinding, changed, release, restore)
	UI.BindGesture(slider, "OnMouseUp", getBinding, release, slider:GetScript("OnMouseDown"))
	UI.SetScript(slider, "OnValueChanged", function(frame, value, isMouse)
		if isMouse and (not slider.pressedBinding or slider.pressedBinding ~= getBinding()
			or slider.pressedProfile ~= CUI.optionsProfileContext) then
			return restore()
		end
		changed(frame, value, isMouse)
	end)
end

function UI.BindAction(button, onClick, enabled, view)
	local binding = onClick and (view or {})
	button.actionBinding = binding
	UI.BindGesture(button, "OnClick", function()
		if button.actionBinding == binding then return binding end
	end, onClick)
	button:SetEnabled(enabled ~= false)
end

-- ColorPickerFrame can outlive the button that opened it. A new pick or a
-- released control retires every callback, including opacity and Cancel.
local activeColorBinding
function UI.OpenColorPicker(button, hasAlpha, apply, r, g, b, a)
	local context, binding = CUI.optionsProfileContext, {}
	button.colorBinding, activeColorBinding = binding, binding
	local function Current()
		return context == CUI.optionsProfileContext and activeColorBinding == binding and button.colorBinding == binding
	end
	local function Update()
		if not Current() then return end
		local red, green, blue = ColorPickerFrame:GetColorRGB()
		apply(red, green, blue, hasAlpha and ColorPickerFrame:GetColorAlpha() or 1)
	end
	ColorPickerFrame:SetupColorPickerAndShow({
		r = r, g = g, b = b, opacity = a or 1, hasOpacity = hasAlpha,
		swatchFunc = Update, opacityFunc = Update,
		cancelFunc = function()
			if not Current() then return end
			button.colorBinding = nil
			apply(r, g, b, a or 1)
		end,
	})
end

local BUTTON_STYLES = {
	default = {
		background = SURFACE,
		hover = { 0.23, 0.19, 0.16, 1 },
		text = TEXT,
	},
	primary = {
		background = { 0.80, 0.56, 0.37, 1 },
		hover = { 0.92, 0.69, 0.48, 1 },
		text = { 0.10, 0.07, 0.05 },
		hideShadow = true,
	},
}

function UI.MakeButton(parent, label, width, height, onClick, variant)
	local style = BUTTON_STYLES[variant] or BUTTON_STYLES.default
	local role = style.hideShadow and "primaryAction" or "action"
	local button = UI.Frame(parent, "Button", role)
	button:SetSize(width, height)
	button.bg = UI.Fill(button, style.background)
	button.text = UI.Font(button, 13, style.text)
	if style.hideShadow then button.text:SetShadowColor(0, 0, 0, 0) end
	button.text:SetPoint("CENTER")
	button.text:SetText(label)
	UI.SetScript(button, "OnEnter", function() button.bg:SetColorTexture(unpack(style.hover)) end)
	UI.SetScript(button, "OnLeave", function() button.bg:SetColorTexture(unpack(style.background)) end)
	UI.BindAction(button, onClick)
	return button
end

local LIST_ROW_COLORS = {
	{ 0.13, 0.115, 0.10, 0.76 },
	{ 0.09, 0.08, 0.07, 0.70 },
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

function UI.AddListRow(parent, width, index, options)
	local height = options.height or 36
	local row = UI.CreateRow(parent)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(options.y or 0))
	row:SetSize(width, height)
	local active = options.active == true
	UI.SetRowColor(row, index, options.rowColors, active and options.activeBackground)
	if active and options.accent then
		local marker = UI.Texture(row, "OVERLAY")
		marker:SetPoint("TOPLEFT")
		marker:SetPoint("BOTTOMLEFT")
		marker:SetWidth(options.accentWidth or 4)
		marker:SetColorTexture(options.accent[1], options.accent[2], options.accent[3], 1)
	end
	local label = UI.Font(row, options.fontSize or 12, active and (options.activeTextColor or TEXT) or (options.textColor or TEXT))
	if active and options.activeFontSize then label:SetFont(OPTIONS_FONT, options.activeFontSize, options.activeFontFlags or "OUTLINE") end
	label:SetPoint("LEFT", row, "TOPLEFT", active and options.accent and 12 or 10, -height / 2)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(false)
	local function RefreshText()
		label:SetText(options.getText and options.getText() or options.text or "")
	end
	RefreshText()
	local actions = options.actions or {}
	local totalActionWidth = 0
	for index, action in ipairs(actions) do
		totalActionWidth = totalActionWidth + (action.width or 84)
		if index > 1 then totalActionWidth = totalActionWidth + (action.gap or 8) end
	end
	label:SetPoint("RIGHT", row, "TOPRIGHT", -(totalActionWidth > 0 and totalActionWidth + 18 or 8), -height / 2)
	local rightOffset = 6
	for _, action in ipairs(actions) do
		local button = UI.MakeButton(row, action.label, action.width or 84, action.height or 26, action.onClick)
		button:SetPoint("RIGHT", row, "TOPRIGHT", -rightOffset, -height / 2)
		rightOffset = rightOffset + (action.width or 84) + (action.gap or 8)
		if action.baseColor then
			button.bg:SetColorTexture(unpack(action.baseColor))
			UI.SetScript(button, "OnEnter", function() button.bg:SetColorTexture(unpack(action.hoverColor or action.baseColor)) end)
			UI.SetScript(button, "OnLeave", function() button.bg:SetColorTexture(unpack(action.baseColor)) end)
		end
		if action.disabled then button:SetEnabled(false) end
	end
	if options.details and #options.details > 0 then
		local details = UI.Font(row, 12, MUTED)
		details:SetPoint("TOPLEFT", row, "TOPLEFT", 18, -height)
		details:SetWidth(math.max(width - 28, 1))
		details:SetJustifyH("LEFT")
		details:SetText(table.concat(options.details, "\n"))
		row:SetHeight(height + details:GetStringHeight() + 8)
	end
	return row, RefreshText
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

function UI.FocusWhenShown(frame, input)
	frame:SetScript("OnShow", function()
		frame:SetScript("OnShow", nil)
		input:SetFocus()
	end)
end

-- AceConfig's EditBox commits on Enter or OK. A list form needs its current
-- draft even if the player clicks Add while a field still has focus.
function UI.DraftBinding(source, set)
	local binding = draftInputs[GetCurrentKeyBoardFocus()]
	return { source = source, set = set, dialog = true, focused = binding and binding.dialog and binding.source == source }
end

-- Both Add buttons act on the same draft. Keep its fields in sync without
-- rebuilding either form or moving focus while typing.
function UI.BindDraftInput(box, binding)
	draftInputs[box] = binding
	UI.SetScript(box, "OnTextChanged", function(input, userInput)
		if not userInput or draftInputs[box] ~= binding then return end
		local value = input:GetText()
		binding.set(binding.info, value)
		for other, peer in pairs(draftInputs) do
			if other ~= input and peer.source == binding.source then other:SetText(value) end
		end
	end)
end

local DRAFT_INPUT = "ChanUIDraftInput"
if not AceGUI:GetWidgetVersion(DRAFT_INPUT) then
	local function Constructor()
		local frame = CreateFrame("Frame", nil, UIParent)
		frame:Hide()
		local label = UI.Font(frame, 12)
		label:SetPoint("TOPLEFT")
		local box = UI.CreateTextInput(frame, true)
		box:SetPoint("TOPLEFT", 0, -16)
		box:SetPoint("BOTTOMRIGHT")
		local widget = { type = DRAFT_INPUT, frame = frame, editbox = box }
		function widget:OnAcquire()
			self:SetHeight(42)
			self:SetDisabled(false)
		end
		function widget:OnRelease()
			draftInputs[box] = nil
			frame:SetScript("OnShow", nil)
			box:SetScript("OnTextChanged", nil)
			box:ClearFocus()
			box:SetText("")
		end
		function widget:SetLabel(value) label:SetText(value) end
		function widget:SetText(value) box:SetText(value) end
		function widget:GetText() return box:GetText() end
		function widget:SetDisabled(disabled)
			if disabled then box:Disable() else box:Enable() end
		end
		function widget:SetCustomData(binding)
			UI.BindDraftInput(box, binding)
			if binding.focused then UI.FocusWhenShown(frame, box) end
		end
		box:SetScript("OnEnterPressed", box.ClearFocus)
		box:SetScript("OnEscapePressed", box.ClearFocus)
		box:SetScript("OnEnter", function() widget:Fire("OnEnter") end)
		box:SetScript("OnLeave", function() widget:Fire("OnLeave") end)
		return AceGUI:RegisterAsWidget(widget)
	end
	AceGUI:RegisterWidgetType(DRAFT_INPUT, Constructor, 1)
end

-- Refresh only the visible rows when a report arrives. Rebuilding the whole
-- AceConfig dialog releases unrelated editors and clears their focus.
local lists = {}
function UI.RefreshListRows(getRows)
	for list, source in pairs(lists) do
		if source == getRows then list:Refresh() end
	end
end

local LIST_ROWS = "ChanUIListRows"
if not AceGUI:GetWidgetVersion(LIST_ROWS) then
	local function Constructor()
		local frame = CreateFrame("Frame", nil, UIParent)
		frame:Hide()
		UI.InitPool(frame)
		local widget = { type = LIST_ROWS, frame = frame }
		function widget:OnAcquire()
			self:SetHeight(1)
		end
		function widget:OnRelease()
			lists[self], self.renderWidth = nil, nil
			UI.CancelListRefresh(frame)
			UI.ResetPool(frame)
		end
		function widget:SetText() end
		function widget:SetFontObject() end
		function widget:SetCustomData(data)
			lists[self], self.empty = data.getRows, data.empty
		end
		function widget:OnWidthSet(width)
			if self.renderWidth == width then return end
			self.renderWidth = width
			self:Render()
		end
		function widget:Render()
			if not lists[self] then return end
			UI.ResetPool(frame)
			local rows = lists[self]()
			if #rows == 0 then rows = { { text = self.empty } } end
			local height = 0
			for index, options in ipairs(rows) do
				options.y = height
				local row = UI.AddListRow(frame, self.renderWidth, index, options)
				height = height + row:GetHeight() + 4
			end
			self:SetHeight(height)
		end
		function widget:Refresh()
			if UI.DeferListRefresh(frame, function() self:Refresh() end) then return end
			local height = frame:GetHeight()
			self:Render()
			if frame:GetHeight() ~= height then self:GetUserData("rootframe"):DoLayout() end
		end
		return AceGUI:RegisterAsWidget(widget)
	end
	AceGUI:RegisterWidgetType(LIST_ROWS, Constructor, 1)
end

-- Use the same press protection for AceConfig's Add, Save and Clear actions.
local LIST_ACTION = "ChanUIListAction"
if not AceGUI:GetWidgetVersion(LIST_ACTION) then
	local function Constructor()
		local button = UI.MakeButton(UIParent, "", 160, 26)
		button:Hide()
		local widget = { type = LIST_ACTION, frame = button, text = button.text }
		function widget:OnAcquire()
			self:SetHeight(26)
			UI.BindAction(button, function(_, ...) self:Fire("OnClick", ...) end)
		end
		function widget:OnRelease()
			UI.BindAction(button, nil, false)
		end
		function widget:SetText(text) button.text:SetText(text) end
		function widget:SetDisabled(disabled) button:SetEnabled(not disabled) end
		return AceGUI:RegisterAsWidget(widget)
	end
	AceGUI:RegisterWidgetType(LIST_ACTION, Constructor, 1)
end
