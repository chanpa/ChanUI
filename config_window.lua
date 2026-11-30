local CUI = CUI
local AceGUI = LibStub("AceGUI-3.0")

local ACCENT = { 0.30, 0.68, 1 }
local TAB_ACCENTS = {
	socials = { 0.28, 0.82, 0.70 },
	tweaks = { 0.98, 0.70, 0.34 },
	killOnSight = { 1, 0.43, 0.39 },
	profiles = { 0.69, 0.55, 1 },
}
local PANEL = { 0.075, 0.09, 0.13, 0.98 }
local SURFACE = { 0.105, 0.13, 0.18, 0.98 }
local MUTED = { 0.64, 0.70, 0.79 }
local TEXT = { 0.94, 0.96, 1 }
local SECTION_BOTTOM_PADDING = 10
local SECTION_GAP = 14
local OPTIONS_FONT = "Interface\\AddOns\\ChanUI\\media\\font\\Expressway.ttf"

local function Font(parent, size, color, layer)
	local fs = parent:CreateFontString(nil, layer or "OVERLAY", "GameFontHighlightSmall")
	fs:SetFont(OPTIONS_FONT, size or 13, "")
	fs:SetTextColor(unpack(color or TEXT))
	return fs
end

local function Fill(frame, color)
	local texture = frame:CreateTexture(nil, "BACKGROUND")
	texture:SetAllPoints()
	texture:SetColorTexture(unpack(color))
	return texture
end

local function MakeButton(parent, label, width, height, onClick)
	local button = CreateFrame("Button", nil, parent)
	button:SetSize(width, height)
	button.bg = Fill(button, SURFACE)
	button.text = Font(button, 13, TEXT)
	button.text:SetPoint("CENTER")
	button.text:SetText(label)
	button:SetScript("OnEnter", function() button.bg:SetColorTexture(0.16, 0.23, 0.33, 1) end)
	button:SetScript("OnLeave", function() button.bg:SetColorTexture(unpack(SURFACE)) end)
	button:SetScript("OnClick", onClick)
	return button
end

local LIST_ROW_COLORS = {
	{ 0.14, 0.17, 0.23, 1 },
	{ 0.09, 0.12, 0.18, 1 },
}

local function AddListRow(parent, width, index, options)
	local height = options.height or 36
	local row = CreateFrame("Frame", nil, parent)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(options.y or 0))
	row:SetSize(width, height)
	local active = options.active == true
	local colors = options.rowColors or LIST_ROW_COLORS
	local background = active and options.activeBackground or colors[((index - 1) % #colors) + 1]
	Fill(row, background)
	if active and options.accent then
		local marker = row:CreateTexture(nil, "OVERLAY")
		marker:SetPoint("TOPLEFT")
		marker:SetPoint("BOTTOMLEFT")
		marker:SetWidth(options.accentWidth or 4)
		marker:SetColorTexture(options.accent[1], options.accent[2], options.accent[3], 1)
	end
	local label = Font(row, options.fontSize or 12, active and (options.activeTextColor or TEXT) or (options.textColor or TEXT))
	if active and options.activeFontSize then label:SetFont(OPTIONS_FONT, options.activeFontSize, options.activeFontFlags or "OUTLINE") end
	label:SetPoint("LEFT", row, "LEFT", active and options.accent and 12 or 10, 0)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(false)
	label:SetText(options.text or "")
	local actions = options.actions or {}
	local totalActionWidth = 0
	for index, action in ipairs(actions) do
		totalActionWidth = totalActionWidth + (action.width or 84)
		if index > 1 then totalActionWidth = totalActionWidth + (action.gap or 8) end
	end
	label:SetPoint("RIGHT", row, "RIGHT", -(totalActionWidth > 0 and totalActionWidth + 18 or 8), 0)
	local rightOffset = 6
	for _, action in ipairs(actions) do
		local button = MakeButton(row, action.label, action.width or 84, action.height or 26, action.onClick)
		button:SetPoint("RIGHT", row, "RIGHT", -rightOffset, 0)
		rightOffset = rightOffset + (action.width or 84) + (action.gap or 8)
		if action.baseColor then
			button.bg:SetColorTexture(unpack(action.baseColor))
			button:SetScript("OnEnter", function() button.bg:SetColorTexture(unpack(action.hoverColor or action.baseColor)) end)
			button:SetScript("OnLeave", function() button.bg:SetColorTexture(unpack(action.baseColor)) end)
		end
		if action.disabled then button:SetEnabled(false) end
	end
	return row
end

local function SetCurrentProfile(db, name)
	-- AceDB normally writes this mapping in SetProfile. Keep the saved
	-- character selection in sync here as well, so the custom profile UI
	-- always persists the choice under the same key AceDB reads on startup.
	if db.sv and db.keys and db.keys.char then
		db.sv.profileKeys = db.sv.profileKeys or {}
		db.sv.profileKeys[db.keys.char] = name
	end
	db:SetProfile(name)
	if db.sv and db.keys and db.keys.char then
		db.sv.profileKeys[db.keys.char] = name
	end
	if CUI.RefreshOptionsWindow then CUI:RefreshOptionsWindow() end
end

local function CreateNumberInput(parent, width, initialValue, onCommit, disabled)
	local input = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
	local committedValue = tonumber(initialValue) or 0
	input:SetSize(width, 26)
	input:SetAutoFocus(false)
	input:SetFont(OPTIONS_FONT, 12, "")
	input:SetTextColor(unpack(disabled and MUTED or TEXT))
	input:SetTextInsets(7, 7, 4, 4)
	input:SetJustifyH("CENTER")
	input:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
	input:SetBackdropColor(0.025, 0.035, 0.05, 1)
	input:SetBackdropBorderColor(0.22, 0.27, 0.35, 1)
	input:SetText(tostring(initialValue or 0))
	input.SetValue = function(self, value)
		committedValue = tonumber(value) or committedValue
		self:SetText(tostring(value))
	end
	if disabled then input:Disable() end
	local function Commit(box)
		if disabled then return end
		local value = tonumber(box:GetText())
		if value then
			if value ~= committedValue then onCommit(value) end
			box:SetValue(value)
		else
			box:SetValue(committedValue)
		end
		box:ClearFocus()
	end
	input:SetScript("OnEnterPressed", Commit)
	input:SetScript("OnEditFocusLost", Commit)
	return input
end

local function SortedOptions(args)
	local result = {}
	for key, option in pairs(args or {}) do
		if not option.hidden then
			result[#result + 1] = { key = key, option = option }
		end
	end
	table.sort(result, function(a, b)
		local ao, bo = a.option.order or 100, b.option.order or 100
		if ao == bo then return tostring(a.key) < tostring(b.key) end
		return ao < bo
	end)
	return result
end

local function MakeInfo(key, option)
	return {
		"ChanUI", key, options = CUI.configOptions, appName = "ChanUI",
		[0] = "ChanUI", option = option, type = option.type, uiType = "custom",
	}
end

local function HideOptionsDropdown()
	local window = CUI.optionsWindow
	if window and window.openDropdown then
		local menu = window.openDropdown
		window.openDropdown = nil
		menu:Hide()
	end
end

function CUI:CreateOptionsWindow()
	if self.optionsWindow then
		self.optionsWindow:Show()
		self:RefreshOptionsWindow()
		return
	end

	local window = CreateFrame("Frame", "ChanUIOptionsWindow", UIParent, "BackdropTemplate")
	window:SetSize(1040, 740)
	window:SetPoint("CENTER")
	window:SetFrameStrata("DIALOG")
	window:SetMovable(true)
	window:EnableMouse(true)
	window:RegisterForDrag("LeftButton")
	window:SetScript("OnDragStart", window.StartMoving)
	window:SetScript("OnDragStop", function(frame)
		frame:StopMovingOrSizing()
		local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
		local frameWidth, frameHeight = frame:GetWidth(), frame:GetHeight()
		local left = frame:GetLeft() or 0
		local bottom = frame:GetBottom() or 0
		local visibleWidth, visibleHeader = 160, 62
		left = math.max(-frameWidth + visibleWidth, math.min(left, screenWidth - visibleWidth))
		bottom = math.max(visibleHeader - frameHeight, math.min(bottom, screenHeight - frameHeight))
		frame:ClearAllPoints()
		frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
	end)
	window:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
	window:SetBackdropColor(0.035, 0.045, 0.065, 0.99)
	window:SetBackdropBorderColor(0.22, 0.27, 0.35, 1)
	window:Hide()
	window:SetClampedToScreen(false)
	table.insert(UISpecialFrames, "ChanUIOptionsWindow")
	self.optionsWindow = window
	if ColorPickerFrame and not self.colorPickerRefreshHooked then
		ColorPickerFrame:HookScript("OnHide", function()
			if self.optionsWindow and self.optionsWindow:IsShown() then self:RefreshOptionsWindow() end
		end)
		self.colorPickerRefreshHooked = true
	end

	local header = CreateFrame("Frame", nil, window)
	header:SetPoint("TOPLEFT", 1, -1)
	header:SetPoint("TOPRIGHT", -1, -1)
	header:SetHeight(62)
	Fill(header, { 0.075, 0.105, 0.16, 1 })
	local headerAccent = header:CreateTexture(nil, "OVERLAY")
	headerAccent:SetPoint("BOTTOMLEFT", header, "BOTTOMLEFT", 0, 0)
	headerAccent:SetPoint("BOTTOMRIGHT", header, "BOTTOMRIGHT", 0, 0)
	headerAccent:SetHeight(2)
	headerAccent:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.9)
	local title = Font(header, 19, TEXT)
	title:SetPoint("LEFT", 24, 0)
	title:SetText("ChanUI")
	local subtitle = Font(header, 11, MUTED)
	subtitle:SetPoint("LEFT", title, "RIGHT", 12, 0)
	subtitle:SetText("ADDON SETTINGS")
	local close = MakeButton(header, "×", 38, 38, function() window:Hide() end)
	close:SetPoint("RIGHT", -12, 0)

	local nav = CreateFrame("Frame", nil, window)
	nav:SetPoint("TOPLEFT", 1, -63)
	nav:SetPoint("TOPRIGHT", -1, -63)
	nav:SetHeight(48)
	Fill(nav, { 0.055, 0.067, 0.09, 1 })

	local body = CreateFrame("Frame", nil, window)
	body:SetPoint("TOPLEFT", nav, "BOTTOMLEFT", 0, -1)
	body:SetPoint("BOTTOMRIGHT", -1, 1)

	local pageTitle = Font(body, 20, TEXT)
	pageTitle:SetPoint("TOPLEFT", 24, -20)
	local pageDesc = Font(body, 12, MUTED)
	pageDesc:SetPoint("TOPLEFT", pageTitle, "BOTTOMLEFT", 0, -5)
	local scroll = CreateFrame("ScrollFrame", nil, body, "ScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 16, -62)
	scroll:SetPoint("BOTTOMRIGHT", -28, 18)
	local scrollChild = CreateFrame("Frame", nil, scroll)
	scrollChild:SetSize(760, 1)
	scroll:SetScrollChild(scrollChild)

	window.navButtons = {}
	window.scroll = scroll
	window.scrollChild = scrollChild
	window.pageTitle = pageTitle
	window.pageDesc = pageDesc
	window.activeTab = "socials"
	self.optionsNav = nav

	local tabs = {
		{ key = "socials", label = "Socials", desc = "Friend and guild list appearance." },
		{ key = "tweaks", label = "Tweaks", desc = "Small quality of life options." },
		{ key = "killOnSight", label = "Kill on Sight", desc = "Manage your list and nearby alerts." },
		{ key = "profiles", label = "Profiles", desc = "Choose, copy, and reset saved settings." },
	}
	for index, tab in ipairs(tabs) do
		local button = MakeButton(nav, tab.label, 170, 34, function()
			self:SelectOptionsTab(tab.key)
		end)
		button.activeMark = button:CreateTexture(nil, "OVERLAY")
		local tabAccent = TAB_ACCENTS[tab.key] or ACCENT
		button.tabAccent = tabAccent
		button.activeMark:SetColorTexture(tabAccent[1], tabAccent[2], tabAccent[3], 1)
		button.activeMark:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
		button.activeMark:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
		button.activeMark:SetHeight(3)
		button.activeMark:Hide()
		button:SetPoint("LEFT", nav, "LEFT", 16 + ((index - 1) * 180), 0)
		button.tabKey = tab.key
		button.tabDesc = tab.desc
		button:SetScript("OnEnter", function(owner)
			local accent = owner.tabAccent
			if window.activeTab == owner.tabKey then
				owner.bg:SetColorTexture(accent[1] * 0.20, accent[2] * 0.20, accent[3] * 0.20, 1)
			else
				owner.bg:SetColorTexture(0.16, 0.23, 0.33, 1)
			end
		end)
		button:SetScript("OnLeave", function(owner)
			local active = window.activeTab == owner.tabKey
			local accent = owner.tabAccent
			owner.bg:SetColorTexture(active and accent[1] * 0.20 or 0.10, active and accent[2] * 0.20 or 0.12, active and accent[3] * 0.20 or 0.16, 1)
			owner.text:SetTextColor(active and math.min(accent[1] + 0.24, 1) or TEXT[1], active and math.min(accent[2] + 0.19, 1) or TEXT[2], active and math.min(accent[3] + 0.12, 1) or TEXT[3])
		end)
		window.navButtons[tab.key] = button
	end

	window:SetScript("OnShow", function() self:RefreshOptionsWindow() end)
		window:SetScript("OnHide", function()
			HideOptionsDropdown()
			if self.SetKillOnSightPreview then self:SetKillOnSightPreview(false) end
		end)
	self:SelectOptionsTab("socials")
	window:Show()
	scroll:SetScript("OnSizeChanged", function() self:RefreshOptionsWindow() end)
end

local function AddSectionHeading(parent, label, y, depth, disabled)
	local accent = parent.uiAccent or ACCENT
	local fs = Font(parent, depth == 1 and 16 or 13, disabled and MUTED or (depth == 1 and accent or TEXT))
	fs:SetPoint("TOPLEFT", 12, -y)
	fs:SetText(label)
	local height = depth == 1 and 30 or 25
	return y + height
end

local function AddDisabledOverlay(parent, width, top, height, groupName)
	local overlay = CreateFrame("Frame", nil, parent)
	overlay:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -top)
	overlay:SetSize(width, math.max(height, 1))
	overlay:SetFrameLevel(parent:GetFrameLevel() + 5)
	overlay:EnableMouse(false)
	local tint = overlay:CreateTexture(nil, "BACKGROUND")
	tint:SetAllPoints()
	tint:SetColorTexture(0.015, 0.02, 0.03, 0.46)
	local status = Font(overlay, 10, MUTED)
	status:SetPoint("TOPRIGHT", overlay, "TOPRIGHT", -12, -10)
	status:SetText("Disabled · enable " .. (groupName or "this option") .. " above")
	return overlay
end

local function ControlRowHeight(option)
	if option.multiline then
		local controlTop = option.hideName and 10 or (option.desc and 52 or 31)
		local lineCount = type(option.multiline) == "number" and option.multiline or 4
		return controlTop + (lineCount * 12) + 12
	end
	if option.desc then return option.type == "select" and 98 or 86 end
	if option.type == "select" then return 74 end
	if option.type == "toggle" and option.hideName then return 44 end
	return 68
end

local function CreateSectionPanel(parent, width, top, padding, accent)
	accent = accent or parent.uiAccent
	local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -top)
	panel:SetWidth(width)
	panel:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
	local surfaceAccent = accent or { 0, 0, 0 }
	panel:SetBackdropColor(PANEL[1] + surfaceAccent[1] * 0.025, PANEL[2] + surfaceAccent[2] * 0.025, PANEL[3] + surfaceAccent[3] * 0.025, PANEL[4])
	local border = accent or { 0.18, 0.23, 0.31 }
	panel:SetBackdropBorderColor(border[1] * (accent and 0.45 or 1), border[2] * (accent and 0.45 or 1), border[3] * (accent and 0.45 or 1), 1)
	panel.uiAccent = accent
	panel:SetClipsChildren(false)
	local body = CreateFrame("Frame", nil, panel)
	body:SetSize(width - (padding * 2), 3000)
	body:SetPoint("TOPLEFT", panel, "TOPLEFT", padding, -padding)
	body.uiSection = true
	body.uiAccent = accent
	body:SetFrameLevel(panel:GetFrameLevel() + 1)
	body:SetClipsChildren(false)
	return panel, body
end

local function AddPanelLegend(panel, text, accent)
	local legend = CreateFrame("Frame", nil, panel, "BackdropTemplate")
	legend:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8" })
	legend:SetBackdropColor(unpack(PANEL))
	legend:SetFrameLevel(panel:GetFrameLevel() + 2)
	local title = Font(legend, 13, accent or ACCENT)
	title:SetPoint("LEFT", 7, 0)
	title:SetText(text or "")
	legend:SetSize(title:GetStringWidth() + 14, 20)
	legend:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, 9)
	return legend
end

local function AddControlRow(parent, option, key, y, width, inheritedDisabled)
	local row = CreateFrame("Frame", nil, parent)
	row:SetPoint("TOPLEFT", 0, -y)
	row:SetSize(width, ControlRowHeight(option))
	if not parent.uiSection then Fill(row, SURFACE) end
	local label
	if not option.hideName then
		label = Font(row, 13, TEXT)
		label:SetPoint("TOPLEFT", 12, -8)
		label:SetText(option.name or key)
	end
	local desc
	if option.desc and option.desc ~= "" then
		desc = Font(row, 10, MUTED)
		if label then
			desc:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -3)
		else
			desc:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -8)
		end
		desc:SetPoint("RIGHT", row, "RIGHT", -10, 0)
		desc:SetJustifyH("LEFT")
		desc:SetWordWrap(true)
		desc:SetText(option.desc)
	end
	local info = MakeInfo(key, option)
	local ownDisabled = type(option.disabled) == "function" and option.disabled(info) or option.disabled == true
	local isDisabled = inheritedDisabled or ownDisabled
	if isDisabled then
		if label then label:SetTextColor(unpack(MUTED)) end
		if desc then desc:SetTextColor(0.38, 0.42, 0.49) end
	end
	local function Get()
		if type(option.get) == "function" then return option.get(info) end
		return nil
	end
	local function Set(value, ...)
		if type(option.set) == "function" then option.set(info, value, ...) end
		-- Committing an edit box on focus loss happens before the clicked control
		-- receives its click. Rebuilding the window here destroys that click target.
		-- Text inputs do not change option structure or layout, so refresh other
		-- controls immediately and let input actions refresh when they need it.
		if option.type ~= "input" then CUI:RefreshOptionsWindow() end
	end
	local controlTop = option.hideName and 10 or (option.desc and 52 or 31)
	if option.type == "toggle" then
		local toggle = CreateFrame("Button", nil, row, "BackdropTemplate")
		toggle:SetSize(24, 24)
		toggle:SetPoint("TOPLEFT", 12, -controlTop)
		toggle:SetBackdrop({
			bgFile = "Interface/Buttons/WHITE8X8",
			edgeFile = "Interface/Buttons/WHITE8X8",
			edgeSize = 1,
		})
		toggle:SetScript("OnClick", function() Set(not Get()) end)
		local state = Font(row, 11, MUTED)
		state:SetPoint("LEFT", toggle, "RIGHT", 8, 0)
		state:SetPoint("RIGHT", row, "RIGHT", -12, 0)
		state:SetJustifyH("LEFT")
		local checked = not not Get()
		local accent = parent.uiAccent or { 0.28, 0.72, 0.43 }
		toggle:SetBackdropColor(checked and accent[1] * 0.2 or 0.035, checked and accent[2] * 0.28 or 0.045, checked and accent[3] * 0.2 or 0.06, 1)
		toggle:SetBackdropBorderColor(checked and accent[1] or 0.28, checked and accent[2] or 0.33, checked and accent[3] or 0.42, 1)
		toggle.mark = toggle:CreateTexture(nil, "OVERLAY")
		toggle.mark:SetTexture("Interface\\AddOns\\ChanUI\\media\\checkmark.tga")
		toggle.mark:SetSize(19, 19)
		toggle.mark:SetPoint("CENTER")
		if isDisabled and checked then
			toggle.mark:SetVertexColor(0.48, 0.51, 0.56)
		else
			toggle.mark:SetVertexColor(accent[1] * 0.9 + 0.1, accent[2] * 0.9 + 0.1, accent[3] * 0.9 + 0.1)
		end
		toggle.mark:SetShown(checked)
		if isDisabled and option.disabledReason then
			state:SetText("Requires " .. option.disabledReason)
		else
			state:SetText(checked and "Enabled" or "Disabled")
		end
		if checked and not isDisabled then state:SetTextColor(math.min(accent[1] + 0.48, 1), math.min(accent[2] + 0.2, 1), math.min(accent[3] + 0.34, 1)) end
		toggle:SetScript("OnEnter", function(button)
			if not isDisabled then button:SetBackdropColor(0.15, 0.2, 0.25, 1) end
		end)
		toggle:SetScript("OnLeave", function(button)
			button:SetBackdropColor(checked and accent[1] * 0.2 or 0.035, checked and accent[2] * 0.28 or 0.045, checked and accent[3] * 0.2 or 0.06, isDisabled and 0.5 or 1)
		end)
		if isDisabled then
			toggle:Disable()
			toggle:SetBackdropColor(checked and accent[1] * 0.10 or 0.035, checked and accent[2] * 0.10 or 0.045, checked and accent[3] * 0.10 or 0.06, 1)
			toggle:SetBackdropBorderColor(accent[1] * 0.52, accent[2] * 0.52, accent[3] * 0.52, 0.72)
			if checked then toggle.mark:SetVertexColor(accent[1] * 0.62 + 0.18, accent[2] * 0.62 + 0.18, accent[3] * 0.62 + 0.18) end
			if label then label:SetTextColor(unpack(MUTED)) end
			state:SetTextColor(unpack(MUTED))
		end
	elseif option.type == "input" then
		local scrollFrame
		local editParent = row
		local scrollContent
		if option.multiline then
			scrollFrame = CreateFrame("ScrollFrame", nil, row, "BackdropTemplate")
			scrollFrame:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -controlTop)
			scrollFrame:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -12, 12)
			scrollFrame:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
			scrollFrame:SetBackdropColor(0.035, 0.045, 0.06, 1)
			scrollFrame:SetBackdropBorderColor(0.22, 0.27, 0.35, 1)
			scrollFrame:EnableMouseWheel(true)
			scrollFrame:SetClipsChildren(true)
			scrollContent = CreateFrame("Frame", nil, scrollFrame)
			scrollContent:SetSize(math.max(scrollFrame:GetWidth(), 1), math.max(scrollFrame:GetHeight(), 1))
			scrollFrame:SetScrollChild(scrollContent)
			editParent = scrollContent
		end
		local edit = CreateFrame("EditBox", nil, editParent, "BackdropTemplate")
		if option.multiline then
			edit:SetMultiLine(true)
			edit:SetPoint("TOPLEFT", scrollContent, "TOPLEFT", 8, -4)
			edit:SetPoint("BOTTOMRIGHT", scrollContent, "BOTTOMRIGHT", -8, 4)
			edit:SetWidth(math.max(scrollFrame:GetWidth() - 16, 1))
			scrollFrame:SetScript("OnSizeChanged", function(frame)
				scrollContent:SetWidth(math.max(frame:GetWidth(), 1))
				edit:SetWidth(math.max(frame:GetWidth() - 16, 1))
			end)
		else
			edit:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -controlTop)
			edit:SetPoint("TOPRIGHT", row, "TOPRIGHT", option.addAction and -104 or -12, -controlTop)
			edit:SetHeight(26)
			edit:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
			edit:SetBackdropColor(0.035, 0.045, 0.06, 1)
			edit:SetBackdropBorderColor(0.22, 0.27, 0.35, 1)
		end
		edit:SetAutoFocus(false)
		if isDisabled then edit:Disable() else edit:Enable() end
		edit:SetFont(OPTIONS_FONT, 12, "")
		edit:SetTextColor(unpack(TEXT))
		edit:SetTextInsets(8, 8, 5, 5)
		if option.multiline then
			edit:SetTextInsets(8, 8, 6, 6)
			local lineHeight = 16
			local function UpdateScrollContent()
				local _, newlineCount = (edit:GetText() or ""):gsub("\n", "")
				local requiredHeight = (newlineCount + 1) * lineHeight + 20
				local contentHeight = math.max(scrollFrame:GetHeight(), math.ceil(requiredHeight / lineHeight) * lineHeight)
				if math.abs(scrollContent:GetHeight() - contentHeight) > 0.5 then
					scrollContent:SetHeight(contentHeight)
				end
				scrollFrame:UpdateScrollChildRect()
			end
			edit:SetScript("OnTextChanged", UpdateScrollContent)
			edit:SetScript("OnCursorChanged", function(box, _, y, _, height)
				local previousY = box.lastCursorY
				if previousY and math.abs(y - previousY) > 1 and math.abs(y - previousY) < 40 then
					lineHeight = math.abs(y - previousY)
					UpdateScrollContent()
				end
				box.lastCursorY = y
				box.cursorOffset = 4 - y
				box.cursorHeight = height
			end)
			scrollFrame:SetScript("OnUpdate", function(frame)
				if not edit:HasFocus() or not edit.cursorOffset then return end
				local scroll = frame:GetVerticalScroll()
				local cursorTop = edit.cursorOffset
				local cursorBottom = cursorTop + (edit.cursorHeight or 0)
				if cursorTop < scroll then
					frame:SetVerticalScroll(math.max(math.floor(cursorTop / lineHeight) * lineHeight, 0))
				elseif cursorBottom > scroll + frame:GetHeight() then
					local nextScroll = math.ceil((cursorBottom - frame:GetHeight()) / lineHeight) * lineHeight
					local maxScroll = math.floor(frame:GetVerticalScrollRange() / lineHeight) * lineHeight
					frame:SetVerticalScroll(math.min(nextScroll, maxScroll))
				end
				edit.cursorOffset = nil
			end)
			scrollFrame:SetScript("OnMouseWheel", function(frame, delta)
				local nextScroll = frame:GetVerticalScroll() - (delta * 32)
				frame:SetVerticalScroll(math.max(0, math.min(nextScroll, frame:GetVerticalScrollRange())))
			end)
			edit:EnableMouseWheel(true)
			edit:SetScript("OnMouseWheel", function(_, delta)
				scrollFrame:GetScript("OnMouseWheel")(scrollFrame, delta)
			end)
		else
			edit:SetScript("OnEnterPressed", function(box) Set(box:GetText()); box:ClearFocus() end)
		end
		if option.addAction then
			local add = MakeButton(row, "Add", 82, 26, option.addAction)
			add:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, -controlTop)
			add:SetEnabled(not isDisabled)
		end
		edit:SetText(Get() or "")
		edit:SetScript("OnTextChanged", function(box, userInput)
			if userInput and type(option.set) == "function" then option.set(info, box:GetText()) end
		end)
		edit:SetScript("OnEditFocusLost", function(box)
			if box:GetText() ~= tostring(Get() or "") then Set(box:GetText()) end
		end)
	elseif option.type == "execute" then
		local button = MakeButton(row, option.name or "Run", 180, 28, function()
			if type(option.func) == "function" then option.func(info) end
			CUI:RefreshOptionsWindow()
		end)
		button:SetPoint("TOPLEFT", 12, -controlTop)
		button:SetEnabled(not isDisabled)
	elseif option.type == "select" then
		local button = CreateFrame("Button", nil, row, "BackdropTemplate")
		button:SetPoint("TOPLEFT", 12, -controlTop)
		button:SetPoint("TOPRIGHT", -12, -controlTop)
		button:SetHeight(30)
		button:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
		button:SetBackdropColor(0.035, 0.045, 0.06, 1)
		button:SetBackdropBorderColor(0.22, 0.27, 0.35, 1)
		button.text = Font(button, 12, TEXT)
		button:SetEnabled(not isDisabled)
		if isDisabled then button.text:SetTextColor(unpack(MUTED)) end
		local values = option.values or {}
		local optionsWindow = CUI.optionsWindow
		local current = Get()
		button.text:ClearAllPoints()
		button.text:SetPoint("LEFT", button, "LEFT", 12, 0)
		button.text:SetPoint("RIGHT", button, "RIGHT", -38, 0)
		button.text:SetJustifyH("LEFT")
		button.text:SetWordWrap(false)
		local selectedText = values[current] or current
		if selectedText == nil or selectedText == "" then
			selectedText = "Choose " .. (option.name or "an option"):lower() .. "…"
			button.text:SetTextColor(unpack(MUTED))
		end
		button.text:SetText(tostring(selectedText))
		local arrow = Font(button, 13, MUTED)
		arrow:SetPoint("RIGHT", button, "RIGHT", -12, 0)
		arrow:SetText("v")
		button:SetScript("OnClick", function()
			if row.menu then row.menu:Hide(); row.menu = nil; return end
			HideOptionsDropdown()
			local menu = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
			row.menu = menu
			optionsWindow.openDropdown = menu
			menu:EnableMouse(true)
			menu:SetScript("OnHide", function(frame)
				if row.menu == frame then row.menu = nil end
				if optionsWindow.openDropdown == frame then optionsWindow.openDropdown = nil end
			end)
			menu:SetScript("OnUpdate", function(frame)
				local mouseDown = IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton") or IsMouseButtonDown("MiddleButton")
				if not mouseDown then
					frame.outsideClickArmed = true
				elseif frame.outsideClickArmed and not frame:IsMouseOver() then
					frame:Hide()
				end
			end)
			menu:SetFrameStrata("TOOLTIP")
			local menuWidth = math.min(math.max(width - 24, 480), UIParent:GetWidth() - 40)
			menu:SetWidth(menuWidth)
			menu:SetClampedToScreen(true)
			menu:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
			menu:SetBackdropColor(0.045, 0.055, 0.075, 1)
			menu:SetBackdropBorderColor(0.24, 0.32, 0.43, 1)
			local choices = {}
			for value, text in pairs(values) do choices[#choices + 1] = { value = value, text = text } end
			table.sort(choices, function(a, b) return tostring(a.text) < tostring(b.text) end)
			menu:SetHeight(math.min(#choices, 10) * 34 + 10)
			local choiceScroll = CreateFrame("ScrollFrame", nil, menu, "ScrollFrameTemplate")
			choiceScroll:SetPoint("TOPLEFT", 4, -4)
			choiceScroll:SetPoint("BOTTOMRIGHT", -24, 4)
			local choiceContent = CreateFrame("Frame", nil, choiceScroll)
			local choiceWidth = menuWidth - 32
			choiceContent:SetSize(choiceWidth, math.max(#choices * 34, 1))
			choiceScroll:SetScrollChild(choiceContent)
			for index, choice in ipairs(choices) do
				local choiceText = choice.text ~= "" and choice.text or "None"
				local item = MakeButton(choiceContent, tostring(choiceText), choiceWidth - 4, 30, function()
					if type(option.set) == "function" then option.set(info, choice.value) end
					menu:Hide()
					CUI:RefreshOptionsWindow()
				end)
				item.text:ClearAllPoints()
				item.text:SetPoint("LEFT", item, "LEFT", 12, 0)
				item.text:SetPoint("RIGHT", item, "RIGHT", -8, 0)
				item.text:SetJustifyH("LEFT")
				item.text:SetWordWrap(false)
				item:SetPoint("TOPLEFT", 2, -2 - (index - 1) * 34)
			end
			menu:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
			menu:Show()
		end)
	elseif option.type == "range" then
		local slider = CreateFrame("Slider", nil, row, "BackdropTemplate")
		slider:SetPoint("TOPLEFT", 12, -controlTop)
		slider:SetPoint("RIGHT", row, "RIGHT", -92, -controlTop - 9)
		slider:SetHeight(18)
		slider:SetOrientation("HORIZONTAL")
		local minValue, maxValue = option.min or option.softMin or 0, option.max or option.softMax or 100
		local low, high = option.softMin or minValue, option.softMax or maxValue
		slider:SetMinMaxValues(low, high)
		slider:SetValueStep(option.step or 1)
		slider:SetObeyStepOnDrag(true)
		Fill(slider, { 0.025, 0.035, 0.05, 1 })
		local bar = slider:CreateTexture(nil, "ARTWORK")
		bar:SetColorTexture(unpack(ACCENT))
		bar:SetPoint("LEFT")
		bar:SetPoint("TOP")
		bar:SetPoint("BOTTOM")
		slider:SetThumbTexture("Interface/Buttons/WHITE8X8")
		slider:GetThumbTexture():SetSize(10, 18)
		slider:GetThumbTexture():SetColorTexture(0.9, 0.94, 1, 1)
		local function Normalize(value)
			value = math.max(minValue, math.min(maxValue, value))
			local step = option.step or 1
			value = minValue + math.floor(((value - minValue) / step) + 0.5) * step
			return math.max(minValue, math.min(maxValue, value))
		end
		local numberInput
		local function ApplyRange(value)
			value = Normalize(value)
			if type(option.set) == "function" then option.set(info, value) end
			slider:SetValue(value)
			if numberInput then numberInput:SetValue(value) end
		end
		numberInput = CreateNumberInput(row, 64, Get() or low, function(value)
			ApplyRange(value)
		end, isDisabled)
		numberInput:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, -controlTop)
		local function UpdateValue(_, value)
			bar:SetWidth(math.max(1, slider:GetWidth() * (value - low) / math.max(1, high - low)))
			numberInput:SetValue(math.floor(value + 0.5))
		end
		slider:SetScript("OnValueChanged", function(_, value)
			UpdateValue(nil, value)
		end)
		slider:SetScript("OnSizeChanged", function()
			UpdateValue(nil, slider:GetValue())
		end)
		slider:SetScript("OnMouseUp", function() if not isDisabled then ApplyRange(slider:GetValue()) end end)
		if isDisabled then
			slider:EnableMouse(false)
		end
		slider.loading = true
		slider:SetValue(Get() or low)
		slider.loading = false
		UpdateValue(nil, slider:GetValue())
	elseif option.type == "color" then
		local swatch = MakeButton(row, "", 32, 24, function()
			local r, g, b, a = Get()
			local infoColor = {
				r = r or 1, g = g or 1, b = b or 1, opacity = a or 1,
				hasOpacity = option.hasAlpha,
				swatchFunc = function()
					local nr, ng, nb = ColorPickerFrame:GetColorRGB()
					if type(option.set) == "function" then option.set(info, nr, ng, nb, ColorPickerFrame:GetColorAlpha()) end
				end,
				cancelFunc = function(previous)
					if previous and type(option.set) == "function" then option.set(info, previous.r, previous.g, previous.b, previous.opacity) end
				end,
			}
			ColorPickerFrame:SetupColorPickerAndShow(infoColor)
		end)
		swatch:SetPoint("TOPLEFT", 12, -controlTop)
		swatch:SetEnabled(not isDisabled)
		local r, g, b = Get()
		local swatchColor = { r or 1, g or 1, b or 1, 1 }
		swatch.bg:SetColorTexture(unpack(swatchColor))
		-- MakeButton's standard hover treatment replaces its background. For a
		-- color control that background is the actual color sample, so preserve it.
		swatch:SetScript("OnEnter", function() swatch.bg:SetColorTexture(unpack(swatchColor)) end)
		swatch:SetScript("OnLeave", function() swatch.bg:SetColorTexture(unpack(swatchColor)) end)
	elseif option.type == "description" then
		label:SetText(option.name or "")
		row:SetHeight(40)
	end
	return row:GetHeight()
end

function CUI:SelectOptionsTab(key)
	if not self.optionsWindow then return end
	HideOptionsDropdown()
	local window = self.optionsWindow
	window.scroll:SetVerticalScroll(0)
	window.activeTab = key
	for tabKey, button in pairs(window.navButtons) do
		local active = tabKey == key
		local accent = button.tabAccent or ACCENT
		button.bg:SetColorTexture(active and accent[1] * 0.20 or 0.10, active and accent[2] * 0.20 or 0.12, active and accent[3] * 0.20 or 0.16, 1)
		button.text:SetTextColor(active and math.min(accent[1] + 0.24, 1) or TEXT[1], active and math.min(accent[2] + 0.19, 1) or TEXT[2], active and math.min(accent[3] + 0.12, 1) or TEXT[3])
		button.activeMark:SetShown(active)
	end
	local option = self.configOptions.args[key]
	window.pageTitle:SetText(option.name)
	window.pageDesc:SetText(option.desc or window.navButtons[key].tabDesc or "")
	self:RefreshOptionsWindow()
end

function CUI:RefreshOptionsWindow()
	local window = self.optionsWindow
	if not window or not self.configOptions then return end
	HideOptionsDropdown()
	local scrollOffset = window.scroll:GetVerticalScroll()
	local old = window.content
	if old then
		old:Hide()
		old:SetParent(nil)
	end
	local content = CreateFrame("Frame", nil, window.scroll)
	window.content = content
	content.uiAccent = TAB_ACCENTS[window.activeTab] or ACCENT
	local width = math.max(window.scroll:GetWidth() - 4, 720)
	content:SetWidth(width)
	content:SetPoint("TOPLEFT")
	window.scroll:SetScrollChild(content)
	local page = self.configOptions.args[window.activeTab]
	local function NewContext(parent, contextWidth, startY)
		return { parent = parent, width = contextWidth, y = startY or 0 }
	end
	local RenderGroup
	local function RenderSection(group, depth, inheritedDisabled, context)
		local sectionTop = context.y
		if context.parent == content and context.y == 0 then sectionTop = 10 end
		local card, body = CreateSectionPanel(context.parent, context.width, sectionTop, 0)
		local innerTop = 18
		body:ClearAllPoints()
		body:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -innerTop)
		body:SetWidth(context.width - 24)
		local inner = NewContext(body, context.width - 24, 0)
		RenderGroup(group, depth, inheritedDisabled, inner, true)
		body:SetHeight(math.max(inner.y, 1))
		-- Keep section sizing and spacing consistent across generic and custom layouts.
		local cardHeight = math.max(inner.y + innerTop + SECTION_BOTTOM_PADDING, innerTop)
		card:SetHeight(cardHeight)
		local legend = CreateFrame("Frame", nil, card, "BackdropTemplate")
		legend:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8" })
		legend:SetBackdropColor(unpack(PANEL))
		legend:SetFrameLevel(card:GetFrameLevel() + 2)
		local title = Font(legend, 13, inheritedDisabled and MUTED or (card.uiAccent or ACCENT))
		title:SetPoint("LEFT", 7, 0)
		title:SetText((group.name or "") .. (inheritedDisabled and " · Disabled" or ""))
		legend:SetSize(title:GetStringWidth() + 14, 20)
		legend:SetPoint("TOPLEFT", card, "TOPLEFT", 10, 9)
		context.y = sectionTop + cardHeight + SECTION_GAP
	end
	RenderGroup = function(group, depth, inheritedDisabled, context, omitHeading)
		local startY = context.y
		local groupDisabled = inheritedDisabled or (type(group.disabled) == "function" and group.disabled() or group.disabled == true)
		if not omitHeading and group.name and group.name ~= "" then
			context.y = AddSectionHeading(context.parent, group.name, context.y, depth, groupDisabled)
		end
		local children = SortedOptions(group.args)
		for _, child in ipairs(children) do
			local item = child.option
			if not item.hidden then
				if item.type == "group" then
					local childDisabled = groupDisabled or (type(item.disabled) == "function" and item.disabled() or item.disabled == true)
					local childStart = context.y
					if item.section then
						RenderSection(item, math.min(depth + 1, 3), childDisabled, context)
					else
						RenderGroup(item, math.min(depth + 1, 3), childDisabled, context)
					end
					if childDisabled and not groupDisabled then
						AddDisabledOverlay(context.parent, context.width, childStart, context.y - childStart, item.name)
					end
				elseif item.type == "description" and item.dialogControl == "ChanUIStaticPopupList" then
					local dialogs = CUI.db.profile.staticPopup.dialogs or {}
					if type(dialogs) == "string" then
						local migrated = {}
						for line in dialogs:gmatch("[^\r\n]+") do migrated[#migrated + 1] = line:match("^%s*(.-)%s*$") end
						dialogs = migrated
						CUI.db.profile.staticPopup.dialogs = migrated
					end
					local title = Font(context.parent, 11, MUTED)
					title:SetPoint("TOPLEFT", context.parent, "TOPLEFT", 12, -context.y)
					title:SetText("DIALOGS")
					context.y = context.y + 24
					for index, value in ipairs(dialogs) do
						local dialogIndex = index
						local dialogName = value
						local listWidth = math.min(context.width * 0.68, 760)
						AddListRow(context.parent, listWidth, index, {
							y = context.y,
							height = 32,
							text = dialogName,
							actions = { {
								label = "Remove",
								width = 84,
								baseColor = { 0.30, 0.09, 0.12, 1 },
								hoverColor = { 0.48, 0.12, 0.16, 1 },
								onClick = function()
									table.remove(CUI.db.profile.staticPopup.dialogs, dialogIndex)
									CUI:RefreshOptionsWindow()
								end,
							} },
						})
						context.y = context.y + 36
					end
					if #dialogs == 0 then context.y = context.y + 8 end
				elseif item.type == "description" and item.dialogControl == "ChanUIKillOnSightTable" then
					local widget = self.killOnSightTableWidget or AceGUI:Create("ChanUIKillOnSightTable")
					if widget and widget.frame then
						self.killOnSightTableWidget = widget
						widget.frame:SetParent(context.parent)
						widget.frame:ClearAllPoints()
						widget.frame:SetPoint("TOPLEFT", context.parent, "TOPLEFT", 0, -context.y)
						widget.frame:SetFrameLevel(context.parent:GetFrameLevel() + 1)
						widget.frame:SetWidth(context.width)
						widget:OnWidthSet(context.width)
						widget.frame:Show()
						context.y = context.y + widget.frame:GetHeight() + 16
					else
						local fallback = Font(context.parent, 12, MUTED)
						fallback:SetPoint("TOPLEFT", context.parent, "TOPLEFT", 12, -context.y)
						fallback:SetText("The Kill on Sight list could not be loaded. Reload the UI to try again.")
						context.y = context.y + 34
					end
				else
					local rowHeight = ControlRowHeight(item)
					local row = AddControlRow(context.parent, item, child.key, context.y, context.width, groupDisabled)
					context.y = context.y + math.max(row, rowHeight) + 6
				end
			end
		end
		if context.y == startY then context.y = context.y + 8 end
	end

	if window.activeTab == "profiles" then
		local db = self.db
		local current = db:GetCurrentProfile()
		local controlsPanel, controlsBody = CreateSectionPanel(content, math.min(width, 520), 10, 0)
		controlsBody:ClearAllPoints()
		controlsBody:SetPoint("TOPLEFT", controlsPanel, "TOPLEFT", 12, -18)
		controlsBody:SetWidth(controlsPanel:GetWidth() - 24)
		AddPanelLegend(controlsPanel, "Controls", content.uiAccent)
		local toolbar = CreateFrame("Frame", nil, controlsBody)
		toolbar:SetPoint("TOPLEFT")
		toolbar:SetSize(controlsPanel:GetWidth() - 24, 44)
		local nameInput = CreateFrame("EditBox", nil, toolbar, "BackdropTemplate")
		nameInput:SetSize(260, 30)
		nameInput:SetPoint("LEFT", toolbar, "LEFT", 12, 0)
		nameInput:SetAutoFocus(false)
		nameInput:SetFont(OPTIONS_FONT, 12, "")
		nameInput:SetTextColor(unpack(TEXT))
		nameInput:SetTextInsets(8, 8, 5, 5)
		nameInput:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
		nameInput:SetBackdropColor(0.035, 0.045, 0.06, 1)
		nameInput:SetBackdropBorderColor(0.22, 0.27, 0.35, 1)
		nameInput:SetText(CUI.profileNameInput or "")
		nameInput:SetScript("OnTextChanged", function(box, userInput)
			if userInput then CUI.profileNameInput = box:GetText() end
			if nameInput.placeholder then nameInput.placeholder:SetShown((box:GetText() or ""):match("^%s*$") ~= nil) end
		end)
		nameInput:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
		nameInput.placeholder = Font(nameInput, 11, MUTED)
		nameInput.placeholder:SetPoint("LEFT", nameInput, "LEFT", 8, 0)
		nameInput.placeholder:SetText("New profile name")
		nameInput.placeholder:SetShown((nameInput:GetText() or ""):match("^%s*$") ~= nil)
		local create = MakeButton(toolbar, "New profile", 126, 32, function()
			local name = (CUI.profileNameInput or ""):match("^%s*(.-)%s*$")
			if name == "" then return end
			for _, existing in ipairs(db:GetProfiles({})) do
				if existing == name then return end
			end
			CUI.profileNameInput = ""
			SetCurrentProfile(db, name)
		end)
		create:SetPoint("LEFT", nameInput, "RIGHT", 8, 0)
		local controlsPanelHeight = 18 + toolbar:GetHeight() + SECTION_BOTTOM_PADDING
		controlsPanel:SetHeight(controlsPanelHeight)
		controlsBody:SetHeight(toolbar:GetHeight())
		local profiles = db:GetProfiles({})
		table.sort(profiles)
		local profilesTop = 10 + controlsPanelHeight + SECTION_GAP
		local profilesPanel, profilesBody = CreateSectionPanel(content, width, profilesTop, 0)
		profilesBody:ClearAllPoints()
		profilesBody:SetPoint("TOPLEFT", profilesPanel, "TOPLEFT", 12, -18)
		profilesBody:SetWidth(width - 24)
		AddPanelLegend(profilesPanel, "Profiles", content.uiAccent)
		local yProfile = 0
		local activeBackground = {
			0.10 + content.uiAccent[1] * 0.22,
			0.10 + content.uiAccent[2] * 0.22,
			0.12 + content.uiAccent[3] * 0.22,
			1,
		}
		for index, name in ipairs(profiles) do
			local profileName = name
			local isCurrent = profileName == current
			AddListRow(profilesBody, math.min((width - 24) * 0.90, 1000), index, {
				y = yProfile,
				height = 44,
				fontSize = 13,
				activeFontSize = 15,
				text = profileName,
				active = isCurrent,
				activeBackground = activeBackground,
				activeTextColor = content.uiAccent,
				accent = content.uiAccent,
				actions = {
					{
						label = "Delete", width = 92,
						baseColor = { 0.30, 0.10, 0.12, 1 }, hoverColor = { 0.48, 0.14, 0.16, 1 },
						disabled = isCurrent,
						onClick = function()
							local popup = StaticPopup_Show("CHANUI_DELETE_PROFILE", profileName)
							if popup then popup.profileName = profileName end
						end,
					},
					{
						label = "Reset", width = 82,
						baseColor = { 0.22, 0.16, 0.12, 1 }, hoverColor = { 0.34, 0.23, 0.14, 1 },
						onClick = function()
							local popup = StaticPopup_Show("CHANUI_RESET_PROFILE", profileName)
							if popup then popup.profileName = profileName end
						end,
					},
					{
						label = "Copy into current", width = 154,
						baseColor = { 0.16, 0.19, 0.25, 1 }, hoverColor = { 0.23, 0.29, 0.38, 1 },
						disabled = isCurrent,
						onClick = function() db:CopyProfile(profileName) end,
					},
					{
						label = isCurrent and "Current" or "Make current", width = 130,
						baseColor = isCurrent and { 0.09, 0.25, 0.18, 1 } or { 0.10, 0.21, 0.35, 1 },
						hoverColor = isCurrent and { 0.09, 0.25, 0.18, 1 } or { 0.16, 0.32, 0.5, 1 },
						disabled = isCurrent,
						onClick = function() SetCurrentProfile(db, profileName) end,
					},
				},
			})
			yProfile = yProfile + 50
		end
		profilesBody:SetHeight(math.max(yProfile - 6, 44))
		local profilesPanelHeight = 18 + profilesBody:GetHeight() + SECTION_BOTTOM_PADDING
		profilesPanel:SetHeight(profilesPanelHeight)
		content:SetHeight(profilesTop + profilesPanelHeight + 10)
		if not self.profileDialogsCreated then
			StaticPopupDialogs.CHANUI_RESET_PROFILE = {
				text = "Reset profile %s to its defaults?", button1 = ACCEPT, button2 = CANCEL,
				whileDead = true, hideOnEscape = true, timeout = 0,
				OnAccept = function(popup)
					local profileName = popup.profileName
					if not profileName then return end
					local current = db:GetCurrentProfile()
					if profileName ~= current then db:SetProfile(profileName) end
					db:ResetProfile()
					if profileName ~= current then SetCurrentProfile(db, current) end
				end,
			}
			StaticPopupDialogs.CHANUI_DELETE_PROFILE = {
				text = "Delete profile %s?", button1 = ACCEPT, button2 = CANCEL,
				whileDead = true, hideOnEscape = true, timeout = 0,
				OnAccept = function(popup)
					db:DeleteProfile(popup.profileName)
					CUI:RefreshOptionsWindow()
				end,
			}
			self.profileDialogsCreated = true
		end
	elseif window.activeTab == "socials" then
		local columnGap = 16
		local columnWidth = (width - columnGap) / 2
		local appearanceContext = NewContext(content, width, 0)
		RenderGroup({ args = { appearanceSource = page.args.appearanceSource } }, 0, false, appearanceContext)
		local columnsTop = appearanceContext.y
		local columns = {
		{ toggle = "enableFriendlist", group = "friendlist", x = 0, accent = TAB_ACCENTS.socials },
			{ toggle = "enableGuildlist", group = "guildlist", x = columnWidth + columnGap, accent = { 0.28, 0.72, 0.43 } },
		}
		local tallest = 0
		for _, column in ipairs(columns) do
			local panel, body = CreateSectionPanel(content, columnWidth, columnsTop, 10, column.accent)
			panel:ClearAllPoints()
			panel:SetPoint("TOPLEFT", content, "TOPLEFT", column.x, -columnsTop)
			AddPanelLegend(panel, page.args[column.group].name, column.accent)
			local context = NewContext(body, columnWidth - 20, 0)
			RenderGroup({ args = { [column.toggle] = page.args[column.toggle] } }, 0, false, context)
			RenderGroup(page.args[column.group], 0, false, context, true)
			local columnHeight = context.y + 18
			body:SetHeight(math.max(context.y, 1))
			panel:SetHeight(columnHeight)
			panel:Show()
			body:Show()
			tallest = math.max(tallest, columnHeight)
		end
		content:SetHeight(math.max(columnsTop + tallest + 10, 1))
	elseif window.activeTab == "killOnSight" then
		local alertsContext = NewContext(content, width, 0)
		RenderGroup({ args = { monitoring = page.args.monitoring } }, 1, false, alertsContext)

		local formTop = alertsContext.y
		local gap = 16
		local columnWidth = (width - gap) / 2
		local forms = {
			{ key = "characterEntry", x = 0, accent = ACCENT },
			{ key = "guildEntry", x = columnWidth + gap, accent = { 0.28, 0.72, 0.43 } },
		}
		local formHeight = 0
		for _, form in ipairs(forms) do
			local column = CreateFrame("Frame", nil, content)
			column:SetPoint("TOPLEFT", content, "TOPLEFT", form.x, -formTop)
			column:SetSize(columnWidth, 1)
			column.uiAccent = form.accent
			local formContext = NewContext(column, columnWidth, 0)
			RenderSection(page.args[form.key], 2, false, formContext)
			column:SetHeight(formContext.y)
			formHeight = math.max(formHeight, formContext.y)
		end

		local lower = NewContext(content, width, formTop + formHeight)
		RenderGroup({ args = {
			entriesTable = page.args.entriesTable,
			alerts = page.args.alerts,
		} }, 1, false, lower)
		content:SetHeight(math.max(lower.y + 10, 1))
	else
		local context = NewContext(content, width, 0)
		RenderGroup({ args = page.args }, 1, false, context)
		content:SetHeight(math.max(context.y + 10, 1))
		content:Show()
		window.scroll:SetScrollChild(content)
	end
	window.scroll:SetVerticalScroll(math.min(scrollOffset, window.scroll:GetVerticalScrollRange()))
	if self.SetKillOnSightPreview then
		self:SetKillOnSightPreview(window.activeTab == "killOnSight")
	end
end
