local CUI = CUI
local AceGUI = LibStub("AceGUI-3.0")

local OPTIONS_TEXTURE = "Interface\\AddOns\\ChanUI\\media\\texture\\options-grain.tga"
local ACCENT = { 0.82, 0.59, 0.42 }
local TAB_ACCENTS = {
	socials = { 0.28, 0.82, 0.70 },
	tweaks = { 0.98, 0.70, 0.34 },
	killOnSight = { 1, 0.43, 0.39 },
	blacklist = { 0.53, 0.74, 0.95 },
	profiles = { 0.69, 0.55, 1 },
}
local WINDOW_BORDER = { 0.35, 0.28, 0.23, 1 }
local PANEL = { 0.075, 0.072, 0.071, 0.98 }
local SURFACE = { 0.13, 0.12, 0.115, 0.98 }
local MUTED = { 0.66, 0.64, 0.62 }
local TEXT = { 0.95, 0.94, 0.92 }
local SECTION_BOTTOM_PADDING = 10
local SECTION_SIDE_PADDING = 12
local SECTION_GAP = 14
local UI = CUI.OptionsUI
local OPTIONS_FONT = UI.font
local Font, Fill, MakeButton = UI.Font, UI.Fill, UI.MakeButton
local Frame, Texture, SetScript = UI.Frame, UI.Texture, UI.SetScript

local FRAME_PLACEMENT_ROW_COLORS = {
	{ 0.22, 0.19, 0.16, 1 },
	{ 0.10, 0.095, 0.085, 1 },
}

local function AddListRow(parent, width, index, options)
	local height = options.height or 36
	local row = UI.CreateRow(parent)
	row:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -(options.y or 0))
	row:SetSize(width, height)
	local active = options.active == true
	UI.SetRowColor(row, index, options.rowColors, active and options.activeBackground)
	if active and options.accent then
		local marker = Texture(row, "OVERLAY")
		marker:SetPoint("TOPLEFT")
		marker:SetPoint("BOTTOMLEFT")
		marker:SetWidth(options.accentWidth or 4)
		marker:SetColorTexture(options.accent[1], options.accent[2], options.accent[3], 1)
	end
	local label = Font(row, options.fontSize or 12, active and (options.activeTextColor or TEXT) or (options.textColor or TEXT))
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
		local button = MakeButton(row, action.label, action.width or 84, action.height or 26, action.onClick)
		button:SetPoint("RIGHT", row, "TOPRIGHT", -rightOffset, -height / 2)
		rightOffset = rightOffset + (action.width or 84) + (action.gap or 8)
		if action.baseColor then
			button.bg:SetColorTexture(unpack(action.baseColor))
			SetScript(button, "OnEnter", function() button.bg:SetColorTexture(unpack(action.hoverColor or action.baseColor)) end)
			SetScript(button, "OnLeave", function() button.bg:SetColorTexture(unpack(action.baseColor)) end)
		end
		if action.disabled then button:SetEnabled(false) end
	end
	if options.details and #options.details > 0 then
		local details = Font(row, 12, MUTED)
		details:SetPoint("TOPLEFT", row, "TOPLEFT", 18, -height)
		details:SetWidth(math.max(width - 28, 1))
		details:SetJustifyH("LEFT")
		details:SetText(table.concat(options.details, "\n"))
		row:SetHeight(height + details:GetStringHeight() + 8)
	end
	return row, RefreshText
end

local function CreateNumberInput(parent, width, onCommit, disabled)
	local input = Frame(parent, "EditBox", "numberInput", "BackdropTemplate")
	input:SetSize(width, 26)
	input:SetAutoFocus(false)
	input:SetFont(OPTIONS_FONT, 12, "")
	input:SetTextColor(unpack(disabled and MUTED or TEXT))
	input:SetTextInsets(7, 7, 4, 4)
	input:SetJustifyH("CENTER")
	input:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
	input:SetBackdropColor(0.025, 0.035, 0.05, 1)
	input:SetBackdropBorderColor(0.22, 0.27, 0.35, 1)
	input:SetEnabled(not disabled)
	SetScript(input, "OnEnterPressed", function(box) box:ClearFocus() end)
	SetScript(input, "OnEditFocusLost", function(box)
		if disabled then return end
		local text = box:GetText()
		if issecretvalue and issecretvalue(text) then text = "" end
		onCommit(tonumber(text))
	end)
	return input
end

local function MakeInfo(key, option)
	return {
		"ChanUI", key, options = CUI.configOptions, appName = "ChanUI",
		[0] = "ChanUI", option = option, type = option.type, uiType = "custom",
	}
end

local function SetOption(info, ...)
	if type(info.option.set) ~= "function" then return end
	info.option.set(info, ...)
	if info.type ~= "input" and not info.view then
		LibStub("AceConfigRegistry-3.0"):NotifyChange("ChanUI")
	end
end

local function HideOptionsDropdown()
	local window = CUI.optionsWindow
	if window and window.openDropdown then
		local menu = window.openDropdown
		window.openDropdown = nil
		menu:Hide()
	end
end

local function StyleTab(button, active, hovered)
	local r, g, b = unpack(button.tabAccent)
	if active then
		button.bg:SetColorTexture(0.13, 0.12, 0.115, 1)
		button.text:SetTextColor(math.min(r + 0.24, 1), math.min(g + 0.19, 1), math.min(b + 0.12, 1))
	else
		button.bg:SetColorTexture(hovered and 0.22 or 0.16, hovered and 0.20 or 0.15, hovered and 0.18 or 0.14, 1)
		button.text:SetTextColor(unpack(TEXT))
	end
	button.activeMark:SetShown(active)
end

local Pages = CUI.OptionsPages
local NAVIGATION = Pages.Navigation

local function GetNavigationOption(section, path)
	local option = Pages.Switch(section, path)
	return option, MakeInfo(path[#path], option)
end

local function CreateNavigationButton(parent, label, width, accent, isSelected, onClick)
	local button = MakeButton(parent, label, width, 34, onClick)
	button.tabAccent = accent
	button.activeMark = button:CreateTexture(nil, "OVERLAY")
	button.activeMark:SetColorTexture(accent[1], accent[2], accent[3], 1)
	button.activeMark:SetPoint("BOTTOMLEFT")
	button.activeMark:SetPoint("BOTTOMRIGHT")
	button.activeMark:SetHeight(2)
	button.UpdateSelection = function(owner, hovered)
		StyleTab(owner, isSelected(), hovered)
	end
	button:SetScript("OnEnter", function(owner) owner:UpdateSelection(true) end)
	button:SetScript("OnLeave", function(owner) owner:UpdateSelection(false) end)
	return button
end

local function InvalidateEntries(window)
	local section = window.entries
	if not section then return end
	window.entries = nil
	UI.CancelListRefresh(section.frame)
	if section.editor then section.editor.refreshAfterEdit = nil end
end

local function SetGuildSyncControls(window, controls)
	window.guildSyncControls = controls
	CUI:SetGuildSyncObserver(window, controls and controls.refresh)
end

local function FocusedOptionsInput(window)
	local focus = GetCurrentKeyBoardFocus()
	local parent = focus
	while parent do
		if parent == window.content then return focus end
		parent = parent:GetParent()
	end
end

local function RefreshOptionsAfterInput(window, afterEdit)
	if window.refreshing or not window:IsShown() then return end
	if UI.DeferListRefresh(window, function() RefreshOptionsAfterInput(window) end, afterEdit) then return end
	local focus = FocusedOptionsInput(window)
	-- Range drafts survive a redraw unless the other view disabled or replaced the setting.
	if not focus or focus.rangeOption then
		CUI:RefreshOptionsWindow()
	elseif not window.refreshPending then
		-- Let the editor commit normally and the click finish before recycling controls.
		window.refreshPending = true
		local commit = focus:GetScript("OnEditFocusLost")
		SetScript(focus, "OnEditFocusLost", function(box, ...)
			window.refreshPending = nil
			box:SetScript("OnEditFocusLost", commit)
			if commit then commit(box, ...) end
			RefreshOptionsAfterInput(window, true)
		end)
	end
end

function CUI:RefreshOptionsSection(section, sidebar)
	local window = self.optionsWindow
	if not window or not window:IsShown() then return end
	if (not section or window.activeTab == section) and not window.entries then
		RefreshOptionsAfterInput(window)
	elseif sidebar then
		-- An edit on another tab can still change a sidebar switch.
		for _, switch in ipairs(window.switches) do switch:UpdateValue() end
	end
end

function CUI:CreateOptionsWindow()
	if self.optionsWindow then
		if self.optionsWindow:IsShown() then
			self:RefreshOptionsWindow()
		else
			self.optionsWindow:Show()
		end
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
	window:SetBackdropColor(0.045, 0.042, 0.04, 0.99)
	window:SetBackdropBorderColor(unpack(WINDOW_BORDER))
	local windowTexture = window:CreateTexture(nil, "ARTWORK")
	windowTexture:SetPoint("TOPLEFT", 1, -1)
	windowTexture:SetPoint("BOTTOMRIGHT", -1, 1)
	windowTexture:SetTexture(OPTIONS_TEXTURE)
	windowTexture:SetVertexColor(0.95, 0.87, 0.80, 1)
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
	local headerTexture = header:CreateTexture(nil, "BACKGROUND")
	headerTexture:SetAllPoints()
	headerTexture:SetTexture(OPTIONS_TEXTURE)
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

	local sidebarPanel = CreateFrame("Frame", nil, window)
	sidebarPanel:SetPoint("TOPLEFT", 1, -63)
	sidebarPanel:SetPoint("BOTTOMLEFT", 1, 1)
	sidebarPanel:SetWidth(218)
	local sidebarBackground = Fill(sidebarPanel, { 0.35, 0.29, 0.23, 0.12 })
	sidebarBackground:SetDrawLayer("ARTWORK")
	local divider = sidebarPanel:CreateTexture(nil, "OVERLAY")
	divider:SetPoint("TOPRIGHT")
	divider:SetPoint("BOTTOMRIGHT")
	divider:SetWidth(1)
	divider:SetColorTexture(unpack(WINDOW_BORDER))

	local sidebar = CreateFrame("ScrollFrame", nil, sidebarPanel)
	sidebar:SetPoint("TOPLEFT", 8, -12)
	sidebar:SetPoint("BOTTOMRIGHT", -8, 12)
	sidebar:EnableMouseWheel(true)
	sidebar:SetScript("OnMouseWheel", function(frame, delta)
		local offset = frame:GetVerticalScroll() - delta * 34
		frame:SetVerticalScroll(math.max(0, math.min(offset, frame:GetVerticalScrollRange())))
	end)
	local sidebarContent = CreateFrame("Frame", nil, sidebar)
	sidebar:SetScrollChild(sidebarContent)

	local body = CreateFrame("Frame", nil, window)
	body:SetPoint("TOPLEFT", 220, -63)
	body:SetPoint("BOTTOMRIGHT", -1, 1)

	local titlePadding, titleHeight = 16, 24
	local pageTitle = Font(body, 20, TEXT)
	pageTitle:SetPoint("TOPLEFT", 16, -titlePadding)
	pageTitle:SetHeight(titleHeight)
	local tabTop, tabHeight = titlePadding * 2 + titleHeight, 36
	local tabBottom = tabTop + tabHeight
	local nav = CreateFrame("Frame", nil, body)
	nav:SetPoint("TOPLEFT", 33, -tabTop)
	nav:SetPoint("TOPRIGHT", -28, -tabTop)
	nav:SetHeight(tabHeight)

	for _, offset in ipairs({ tabTop, tabBottom }) do
		local rule = body:CreateTexture(nil, "ARTWORK")
		rule:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -offset)
		rule:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -offset)
		rule:SetHeight(1)
		rule:SetColorTexture(unpack(WINDOW_BORDER))
	end

	local scroll = CreateFrame("ScrollFrame", nil, body, "ScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 16, -(tabBottom + 6))
	scroll:SetPoint("BOTTOMRIGHT", -28, 18)
	local scrollChild = CreateFrame("Frame", nil, scroll)
	scrollChild:SetSize(1, 1)
	scroll:SetScrollChild(scrollChild)

	window.scroll = scroll
	window.scrollChild = scrollChild
	window.pages = {}
	window.pageTitle = pageTitle
	window.navigationButtons = {}
	window.switches = {}
	window.lastTabs = {}
	local sidebarRows = {}
	local collapsed = {}

	local function LayoutSidebar()
		local rowY = 0
		for _, row in ipairs(sidebarRows) do
			local visible = not row.subcategory or not collapsed[row.section]
			row.button:SetShown(visible)
			if row.switch then row.switch:SetShown(visible) end
			if visible then
				if not row.subcategory and rowY > 0 then rowY = rowY + 8 end
				row.button:ClearAllPoints()
				row.button:SetPoint("TOPLEFT", 0, -rowY)
				row.button:UpdateSelection(row.button:IsMouseOver())
				if row.switch then
					row.switch:ClearAllPoints()
					row.switch:SetPoint("TOPRIGHT", 0, -rowY)
				end
				rowY = rowY + 34
			end
		end
		sidebarContent:SetSize(202, rowY)
		sidebar:UpdateScrollChildRect()
		sidebar:SetVerticalScroll(math.min(sidebar:GetVerticalScroll(), sidebar:GetVerticalScrollRange()))
	end

	local function AddSidebarRow(section, label, tabKey, switchPath, accent)
		local labelInset = tabKey and 28 or 14
		local isHeading = tabKey == nil
		local button = CreateNavigationButton(sidebarContent, label, 202 - (switchPath and 48 or 0), accent, function()
			return not isHeading and window.activeTab == section.key and (not tabKey or window.activeSubTab == tabKey)
		end, function()
			if isHeading then
				collapsed[section.key] = not collapsed[section.key]
				LayoutSidebar()
				return
			end
			self:SelectOptionsTab(section.key, tabKey)
		end)
		button.text:ClearAllPoints()
		button.text:SetPoint("LEFT", labelInset, 0)
		button.text:SetJustifyH("LEFT")
		if isHeading then UI.StyleFont(button.text, 14, ACCENT) end
		button.activeMark:ClearAllPoints()
		button.activeMark:SetPoint("TOPLEFT", 0, -2)
		button.activeMark:SetPoint("BOTTOMLEFT", 0, 2)
		button.activeMark:SetWidth(2)
		if switchPath then
			button.bg:ClearAllPoints()
			button.bg:SetPoint("TOPLEFT")
			button.bg:SetPoint("BOTTOMRIGHT", 48, 0)
		end
		local isSelected = button.UpdateSelection
		button.UpdateSelection = function(owner, hovered)
			isSelected(owner, hovered)
			local selected = owner.activeMark:IsShown()
			if isHeading then
				owner.text:SetText(label .. (collapsed[section.key] and "  +" or "  −"))
				owner.text:SetTextColor(unpack(ACCENT))
			end
			if selected or hovered then
				owner.bg:SetColorTexture(0.38, 0.31, 0.25, selected and 0.30 or 0.18)
			else
				owner.bg:SetColorTexture(0, 0, 0, 0)
				if not isHeading then owner.text:SetTextColor(unpack(tabKey and MUTED or TEXT)) end
			end
		end
		table.insert(window.navigationButtons, button)
		local row = { button = button, section = section.key, subcategory = tabKey ~= nil }
		table.insert(sidebarRows, row)
		if switchPath then
			local switch = MakeButton(sidebarContent, "", 48, 34, function()
				local option, info = GetNavigationOption(section.key, switchPath)
				SetOption(info, not option.get(info))
				self:RefreshOptionsWindow()
			end)
			row.switch = switch
			switch.bg:SetColorTexture(0, 0, 0, 0)
			switch:SetScript("OnEnter", function(owner)
				owner.bg:SetColorTexture(0.38, 0.31, 0.25, 0.38)
			end)
			switch:SetScript("OnLeave", function(owner) owner.bg:SetColorTexture(0, 0, 0, 0) end)
			switch.UpdateValue = function(owner)
				local option, info = GetNavigationOption(section.key, switchPath)
				local enabled = option.get(info)
				owner.text:SetText(enabled and "On" or "Off")
				if enabled then
					owner.text:SetTextColor(0.43, 0.84, 0.54)
				else
					owner.text:SetTextColor(1, 0.48, 0.45)
				end
			end
			switch:HookScript("OnEnter", function(owner)
				local option = GetNavigationOption(section.key, switchPath)
				GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
				GameTooltip:SetText(option.name)
				if option.desc then GameTooltip:AddLine(option.desc, 1, 1, 1, true) end
				GameTooltip:Show()
			end)
			switch:HookScript("OnLeave", function() GameTooltip:Hide() end)
			table.insert(window.switches, switch)
		end
	end

	for _, section in ipairs(NAVIGATION) do
		local accent = TAB_ACCENTS[section.key] or ACCENT
		AddSidebarRow(section, section.sidebarLabel or section.label, nil, section.switch, accent)
		local tabX = 0
		for _, tab in ipairs(section.tabs) do
			local tabAccent = tab.accent or accent
			AddSidebarRow(section, tab.label, tab.key, tab.switch, tabAccent)
			local button = CreateNavigationButton(nav, tab.label, 130, tabAccent, function()
				return window.activeTab == section.key and window.activeSubTab == tab.key
			end, function() self:SelectOptionsTab(section.key, tab.key) end)
			button:SetHeight(nav:GetHeight())
			local labelWidth = button.text:GetStringWidth()
			button:SetWidth(labelWidth + 12)
			button:SetPoint("LEFT", tabX - 6, 0)
			tabX = tabX + labelWidth + 28
			button.activeMark:ClearAllPoints()
			button.activeMark:SetWidth(labelWidth + 12)
			button.activeMark:SetPoint("BOTTOM", button, "BOTTOM", 0, 0)
			button.UpdateSelection = function(owner, hovered)
				local selected = window.activeTab == section.key and window.activeSubTab == tab.key
				owner.bg:SetColorTexture(0, 0, 0, 0)
				owner.text:SetTextColor(unpack((selected or hovered) and TEXT or MUTED))
				owner.activeMark:SetShown(selected)
			end
			button.sectionKey = section.key
			table.insert(window.navigationButtons, button)
		end
	end
	LayoutSidebar()

	window:SetScript("OnShow", function() self:RefreshOptionsWindow() end)
	window:SetScript("OnHide", function()
		UI.CancelListRefresh(window)
		InvalidateEntries(window)
		SetGuildSyncControls(window, nil)
		HideOptionsDropdown()
		if self.killOnSightContextMenu then self.killOnSightContextMenu:Hide() end
		if window.showingKillOnSightSettings and self.SetKillOnSightPreview then
			self:SetKillOnSightPreview(false)
			window.showingKillOnSightSettings = nil
		end
	end)
	self:SelectOptionsTab("socials")
	window:Show()
	scroll:SetScript("OnSizeChanged", function() RefreshOptionsAfterInput(window) end)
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
	local overlay = Frame(parent, "Frame", "disabledOverlay")
	overlay:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -top)
	overlay:SetSize(width, math.max(height, 1))
	overlay:SetFrameLevel(parent:GetFrameLevel() + 5)
	overlay:EnableMouse(false)
	local tint = Texture(overlay, "BACKGROUND")
	tint:SetAllPoints()
	tint:SetColorTexture(0.015, 0.02, 0.03, 0.46)
	local status = Font(overlay, 10, MUTED)
	status:SetPoint("TOPRIGHT", overlay, "TOPRIGHT", -12, -10)
	status:SetText("Disabled · enable " .. (groupName or "this option") .. " above")
	return overlay
end

-- Ordinary rows default to the full section width. A fraction narrows the
-- row in the standalone layout without placing another control beside it.
local function ControlRowWidth(option, width)
	if type(option.width) == "number" and option.width > 0 and option.width < 1 then
		return width * option.width
	end
	return width
end

local function ControlRowHeight(option)
	if option.type == "description" then return 40 end
	if option.multiline then
		local controlTop = option.hideName and 10 or (option.desc and 52 or 31)
		local lineCount = type(option.multiline) == "number" and option.multiline or 4
		return controlTop + (lineCount * 12) + 12
	end
	if option.desc then return option.type == "select" and 98 or 86 end
	if option.type == "select" then return 74 end
	if option.hideName and (option.type == "toggle" or option.type == "execute") then return 44 end
	return 68
end

local function CreateSectionPanel(parent, width, top, padding, accent)
	accent = accent or parent.uiAccent
	local panel = Frame(parent, "Frame", "section", "BackdropTemplate")
	panel:SetAlpha(1)
	panel:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -top)
	panel:SetWidth(width)
	panel:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
	local surfaceAccent = accent or { 0, 0, 0 }
	panel:SetBackdropColor(0.24 + surfaceAccent[1] * 0.025, 0.23 + surfaceAccent[2] * 0.025, 0.22 + surfaceAccent[3] * 0.025, 0.32)
	local border = accent or { 0.18, 0.23, 0.31 }
	panel:SetBackdropBorderColor(border[1] * (accent and 0.45 or 1), border[2] * (accent and 0.45 or 1), border[3] * (accent and 0.45 or 1), 1)
	panel.uiAccent = accent
	panel:SetClipsChildren(false)
	local body = Frame(panel, "Frame", "sectionBody")
	body:SetSize(width - (padding * 2), 3000)
	body:SetPoint("TOPLEFT", panel, "TOPLEFT", padding, -padding)
	body.uiSection = true
	body.uiAccent = accent
	body:SetFrameLevel(panel:GetFrameLevel() + 1)
	body:SetClipsChildren(false)
	return panel, body
end

local function AddPanelLegend(panel, text, accent)
	local legend = Frame(panel, "Frame", "legend", "BackdropTemplate")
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

-- A pooled button can be rebound between mouse-down and OnClick. Keep the
-- press on the button so replacing its scripts cannot redirect a held click.
local function BindLiveAction(button, view, action)
	SetScript(button, "OnMouseDown", function(_, key)
		if key == "LeftButton" then button.pressedView = view end
	end)
	SetScript(button, "OnClick", function()
		local window = CUI.optionsWindow
		local controls = window.guildSyncControls
		if not controls or not window:IsShown() then return end
		if view == controls.view then
			local pressed = button.pressedView
			button.pressedView = nil
			if not pressed or pressed == view then action() end
		end
		controls.refresh()
	end)
end

local function AddControlRow(parent, option, key, y, width, inheritedDisabled, refreshControls)
	width = ControlRowWidth(option, width)
	local height = ControlRowHeight(option)
	local row = Frame(parent, "Frame", "control:" .. option.type)
	row:SetPoint("TOPLEFT", 0, -y)
	row:SetSize(width, height)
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
	if refreshControls then info.view = refreshControls.view end
	local function IsDisabled()
		return inheritedDisabled or (type(option.disabled) == "function" and option.disabled(info) or option.disabled == true)
	end
	local isDisabled = IsDisabled()
	local function UpdateLabelColors()
		if label then label:SetTextColor(unpack(isDisabled and MUTED or TEXT)) end
		if desc then
			if isDisabled then desc:SetTextColor(0.38, 0.42, 0.49) else desc:SetTextColor(unpack(MUTED)) end
		end
	end
	UpdateLabelColors()
	local function Get()
		if type(option.get) == "function" then return option.get(info) end
		return nil
	end
	local function Set(value, ...)
		SetOption(info, value, ...)
		-- Committing an edit box on focus loss happens before the clicked control
		-- receives its click. Rebuilding the window here destroys that click target.
		-- Text inputs do not change option structure or layout, so refresh other
		-- controls immediately and let input actions refresh when they need it.
		if not refreshControls and option.type ~= "input" then CUI:RefreshOptionsWindow() end
	end
	local controlTop = option.hideName and 10 or (option.desc and 52 or 31)
	if option.type == "toggle" then
		local toggle = Frame(row, "Button", "toggle", "BackdropTemplate")
		toggle:SetSize(24, 24)
		toggle:SetPoint("TOPLEFT", 12, -controlTop)
		toggle:SetBackdrop({
			bgFile = "Interface/Buttons/WHITE8X8",
			edgeFile = "Interface/Buttons/WHITE8X8",
			edgeSize = 1,
		})
		local function Toggle() Set(not Get()) end
		if not refreshControls then SetScript(toggle, "OnClick", Toggle) end
		local state = Font(row, 11, MUTED)
		state:SetPoint("LEFT", toggle, "RIGHT", 8, 0)
		state:SetPoint("RIGHT", row, "RIGHT", -12, 0)
		state:SetJustifyH("LEFT")
		local accent = parent.uiAccent or { 0.28, 0.72, 0.43 }
		toggle.mark = Texture(toggle, "OVERLAY")
		toggle.mark:SetTexture("Interface\\AddOns\\ChanUI\\media\\checkmark.tga")
		toggle.mark:SetSize(19, 19)
		toggle.mark:SetPoint("CENTER")
		local function RefreshToggle()
			if refreshControls then
				info.view = refreshControls.view
				BindLiveAction(toggle, info.view, Toggle)
			end
			local checked = not not Get()
			isDisabled = IsDisabled()
			UpdateLabelColors()
			toggle:SetEnabled(not isDisabled)
			toggle.mark:SetShown(checked)
			local reason = isDisabled and option.disabledReason
			if type(reason) == "function" then reason = reason(info) end
			state:SetText(reason and ("Requires " .. reason)
				or (checked and "Enabled" or "Disabled"))
			state:SetTextColor(unpack(MUTED))
			if isDisabled then
				toggle:SetBackdropColor(checked and accent[1] * 0.10 or 0.035, checked and accent[2] * 0.10 or 0.045, checked and accent[3] * 0.10 or 0.06, 1)
				toggle:SetBackdropBorderColor(accent[1] * 0.52, accent[2] * 0.52, accent[3] * 0.52, 0.72)
				toggle.mark:SetVertexColor(accent[1] * 0.62 + 0.18, accent[2] * 0.62 + 0.18, accent[3] * 0.62 + 0.18)
			else
				toggle:SetBackdropColor(checked and accent[1] * 0.2 or 0.035, checked and accent[2] * 0.28 or 0.045, checked and accent[3] * 0.2 or 0.06, 1)
				toggle:SetBackdropBorderColor(checked and accent[1] or 0.28, checked and accent[2] or 0.33, checked and accent[3] or 0.42, 1)
				toggle.mark:SetVertexColor(accent[1] * 0.9 + 0.1, accent[2] * 0.9 + 0.1, accent[3] * 0.9 + 0.1)
				if checked then state:SetTextColor(math.min(accent[1] + 0.48, 1), math.min(accent[2] + 0.2, 1), math.min(accent[3] + 0.34, 1)) end
			end
		end
		RefreshToggle()
		if refreshControls then refreshControls[#refreshControls + 1] = RefreshToggle end
		SetScript(toggle, "OnEnter", function(button)
			if not isDisabled then button:SetBackdropColor(0.15, 0.2, 0.25, 1) end
		end)
		SetScript(toggle, "OnLeave", RefreshToggle)
	elseif option.type == "input" then
		local scrollFrame
		local editParent = row
		local scrollContent, updateScrollContent
		if option.multiline then
			scrollFrame = Frame(row, "ScrollFrame", "multilineScroll", "BackdropTemplate")
			scrollFrame:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -controlTop)
			scrollFrame:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -12, 12)
			scrollFrame:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
			scrollFrame:SetBackdropColor(0.035, 0.045, 0.06, 1)
			scrollFrame:SetBackdropBorderColor(0.22, 0.27, 0.35, 1)
			scrollFrame:EnableMouseWheel(true)
			scrollFrame:SetClipsChildren(true)
			scrollContent = Frame(scrollFrame, "Frame", "multilineContent")
			scrollContent:SetSize(math.max(scrollFrame:GetWidth(), 1), math.max(scrollFrame:GetHeight(), 1))
			scrollFrame:SetScrollChild(scrollContent)
			scrollFrame:SetVerticalScroll(0)
			editParent = scrollContent
		end
		local edit = UI.CreateTextInput(editParent, not option.multiline)
		if option.multiline then
			edit:SetMultiLine(true)
			edit:SetPoint("TOPLEFT", scrollContent, "TOPLEFT", 8, -4)
			edit:SetPoint("BOTTOMRIGHT", scrollContent, "BOTTOMRIGHT", -8, 4)
			edit:SetWidth(math.max(scrollFrame:GetWidth() - 16, 1))
			SetScript(scrollFrame, "OnSizeChanged", function(frame)
				scrollContent:SetWidth(math.max(frame:GetWidth(), 1))
				edit:SetWidth(math.max(frame:GetWidth() - 16, 1))
			end)
		else
			edit:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -controlTop)
			edit:SetPoint("TOPRIGHT", row, "TOPRIGHT", option.addAction and -104 or -12, -controlTop)
			edit:SetHeight(26)
		end
		if isDisabled then edit:Disable() else edit:Enable() end
		if option.multiline then
			edit:SetTextInsets(8, 8, 6, 6)
			local lineHeight = 16
			updateScrollContent = function()
				local _, newlineCount = (edit:GetText() or ""):gsub("\n", "")
				local requiredHeight = (newlineCount + 1) * lineHeight + 20
				local contentHeight = math.max(scrollFrame:GetHeight(), math.ceil(requiredHeight / lineHeight) * lineHeight)
				if math.abs(scrollContent:GetHeight() - contentHeight) > 0.5 then
					scrollContent:SetHeight(contentHeight)
				end
				scrollFrame:UpdateScrollChildRect()
			end
			SetScript(edit, "OnCursorChanged", function(box, _, y, _, height)
				local previousY = box.lastCursorY
				if previousY and math.abs(y - previousY) > 1 and math.abs(y - previousY) < 40 then
					lineHeight = math.abs(y - previousY)
					updateScrollContent()
				end
				box.lastCursorY = y
				box.cursorOffset = 4 - y
				box.cursorHeight = height
			end)
			SetScript(scrollFrame, "OnUpdate", function(frame)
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
			SetScript(scrollFrame, "OnMouseWheel", function(frame, delta)
				local nextScroll = frame:GetVerticalScroll() - (delta * 32)
				frame:SetVerticalScroll(math.max(0, math.min(nextScroll, frame:GetVerticalScrollRange())))
			end)
			edit:EnableMouseWheel(true)
			SetScript(edit, "OnMouseWheel", function(_, delta)
				scrollFrame:GetScript("OnMouseWheel")(scrollFrame, delta)
			end)
		else
			SetScript(edit, "OnEnterPressed", function(box) Set(box:GetText()); box:ClearFocus() end)
		end
		if option.addAction then
			local add = MakeButton(row, "Add", 82, 26, option.addAction, not isDisabled and "primary")
			add:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, -controlTop)
			add:SetEnabled(not isDisabled)
		end
		SetScript(edit, "OnTextChanged", function(box, userInput)
			if updateScrollContent then updateScrollContent() end
			if userInput and type(option.set) == "function" then option.set(info, box:GetText()) end
		end)
		edit:SetText(Get() or "")
		SetScript(edit, "OnEditFocusLost", function(box)
			if box:GetText() ~= tostring(Get() or "") then Set(box:GetText()) end
		end)
	elseif option.type == "execute" then
		local function Execute()
			if type(option.func) == "function" then option.func(info) end
			if not refreshControls then CUI:RefreshOptionsWindow() end
		end
		local button = MakeButton(row, option.name or "Run", 180, 28, Execute, not isDisabled and option.buttonStyle)
		if refreshControls then
			local function RefreshAction()
				info.view = refreshControls.view
				BindLiveAction(button, info.view, Execute)
				button:SetEnabled(not IsDisabled())
			end
			RefreshAction()
			refreshControls[#refreshControls + 1] = RefreshAction
		end
		if option.bindButton then option.bindButton(button) end
		button:SetPoint("TOPLEFT", option.buttonInset or 12, -controlTop)
		button:SetEnabled(not isDisabled)
	elseif option.type == "select" then
		local button = Frame(row, "Button", "select", "BackdropTemplate")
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
		if type(values) == "function" then values = values(info) or {} end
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
		SetScript(button, "OnClick", function()
			if row.menu then
				row.menu:Hide()
				return
			end
			HideOptionsDropdown()
			local menu = optionsWindow.dropdown
			if not menu then
				menu = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
				UI.InitPool(menu)
				optionsWindow.dropdown = menu
			end
			menu:ClearAllPoints()
			menu.outsideClickArmed = false
			row.menu = menu
			optionsWindow.openDropdown = menu
			menu:EnableMouse(true)
			SetScript(menu, "OnHide", function(frame)
				if row.menu == frame then row.menu = nil end
				if optionsWindow.openDropdown == frame then optionsWindow.openDropdown = nil end
				UI.ResetPool(frame)
				frame:SetScript("OnUpdate", nil)
				frame:SetScript("OnHide", nil)
			end)
			SetScript(menu, "OnUpdate", function(frame)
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
			local choiceScroll = Frame(menu, "ScrollFrame", "choiceScroll", "ScrollFrameTemplate")
			choiceScroll:SetFrameStrata(menu:GetFrameStrata())
			choiceScroll:SetFrameLevel(menu:GetFrameLevel() + 1)
			choiceScroll:SetPoint("TOPLEFT", 4, -4)
			choiceScroll:SetPoint("BOTTOMRIGHT", -24, 4)
			local choiceContent = Frame(choiceScroll, "Frame", "choiceContent")
			local choiceWidth = menuWidth - 32
			choiceContent:SetSize(choiceWidth, math.max(#choices * 34, 1))
			choiceContent:SetFrameStrata(choiceScroll:GetFrameStrata())
			choiceContent:SetFrameLevel(choiceScroll:GetFrameLevel() + 1)
			choiceScroll:SetScrollChild(choiceContent)
			choiceContent:SetPoint("TOPLEFT", choiceScroll, "TOPLEFT")
			for index, choice in ipairs(choices) do
				local choiceText = choice.text ~= "" and choice.text or "None"
				local item = MakeButton(choiceContent, tostring(choiceText), choiceWidth - 4, 30, function()
					SetOption(info, choice.value)
					menu:Hide()
					CUI:RefreshOptionsWindow()
				end)
				item:SetFrameStrata(choiceContent:GetFrameStrata())
				item:SetFrameLevel(choiceContent:GetFrameLevel() + 1)
				item.text:ClearAllPoints()
				item.text:SetPoint("LEFT", item, "LEFT", 12, 0)
				item.text:SetPoint("RIGHT", item, "RIGHT", -8, 0)
				item.text:SetJustifyH("LEFT")
				item.text:SetWordWrap(false)
				item:SetPoint("TOPLEFT", 2, -2 - (index - 1) * 34)
			end
			menu:SetPoint("TOPLEFT", button, "BOTTOMLEFT", 0, -2)
			menu:Show()
			choiceScroll:UpdateScrollChildRect()
			choiceScroll:SetVerticalScroll(0)
		end)
	elseif option.type == "range" then
		local slider = Frame(row, "Slider", "range", "BackdropTemplate")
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
		local bar = Texture(slider, "ARTWORK")
		bar:SetColorTexture(unpack(ACCENT))
		bar:SetPoint("LEFT")
		bar:SetPoint("TOP")
		bar:SetPoint("BOTTOM")
		if not slider:GetThumbTexture() then
			slider:SetThumbTexture("Interface/Buttons/WHITE8X8")
			slider:GetThumbTexture():SetSize(10, 18)
			slider:GetThumbTexture():SetColorTexture(0.9, 0.94, 1, 1)
		end
		local function Normalize(value)
			if value <= minValue then return minValue end
			if value >= maxValue then return maxValue end
			local step = option.step or 1
			value = minValue + math.floor(((value - minValue) / step) + 0.5) * step
			return math.max(minValue, math.min(maxValue, value))
		end
		local numberInput
		local function UpdateFill()
			local fraction = high > low and (slider:GetValue() - low) / (high - low) or 0
			bar:SetWidth(math.max(1, slider:GetWidth() * fraction))
		end
		local function RefreshRange()
			-- Only the thumb and fill are constrained by the slider's soft limits.
			local accepted = Get() or low
			slider:SetValue(math.max(low, math.min(high, accepted)))
			numberInput:SetText(tostring(accepted))
			UpdateFill()
		end
		local function ApplyRange(value)
			if value and value > -math.huge and value < math.huge then
				value = Normalize(value)
				if value ~= Get() then SetOption(info, value) end
			end
			RefreshRange()
		end
		numberInput = CreateNumberInput(row, 64, ApplyRange, isDisabled)
		numberInput.rangeOption = option
		numberInput:SetPoint("TOPRIGHT", row, "TOPRIGHT", -12, -controlTop)
		local preview
		SetScript(slider, "OnValueChanged", function(_, value, isMouse)
			UpdateFill()
			if isMouse and not isDisabled then
				preview = Normalize(value)
				numberInput:SetText(tostring(preview))
			end
		end)
		SetScript(slider, "OnSizeChanged", UpdateFill)
		SetScript(slider, "OnMouseUp", function()
			if preview then
				ApplyRange(preview)
				preview = nil
			end
		end)
		slider:SetEnabled(not isDisabled)
		slider:EnableMouse(not isDisabled)
		RefreshRange()
	elseif option.type == "color" then
		local swatch = MakeButton(row, "", 32, 24, function()
			local r, g, b, a = Get()
			local context = CUI.optionsProfileContext
			local infoColor = {
				r = r or 1, g = g or 1, b = b or 1, opacity = a or 1,
				hasOpacity = option.hasAlpha,
				swatchFunc = function()
					if context ~= CUI.optionsProfileContext then return end
					local nr, ng, nb = ColorPickerFrame:GetColorRGB()
					SetOption(info, nr, ng, nb, ColorPickerFrame:GetColorAlpha())
				end,
				cancelFunc = function(previous)
					if context ~= CUI.optionsProfileContext then return end
					if previous then SetOption(info, previous.r, previous.g, previous.b, previous.opacity) end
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
		SetScript(swatch, "OnEnter", function() swatch.bg:SetColorTexture(unpack(swatchColor)) end)
		SetScript(swatch, "OnLeave", function() swatch.bg:SetColorTexture(unpack(swatchColor)) end)
	elseif option.type == "description" and label then
		local function RefreshDescription()
			if refreshControls then info.view = refreshControls.view end
			label:SetText(option.getText and option.getText(info) or option.name or "")
		end
		RefreshDescription()
		if refreshControls and option.getText then refreshControls[#refreshControls + 1] = RefreshDescription end
		if option.bindLabel then option.bindLabel(label) end
	end
	return height
end

function CUI:SelectOptionsTab(key, subTab)
	local window = self.optionsWindow
	if not window then return end
	for _, section in ipairs(NAVIGATION) do
		if section.key == key then
			subTab = subTab or window.lastTabs[key] or section.tabs[1].key
			if window.activeTab == key and window.activeSubTab == subTab then return end
			window.activeTab = key
			window.activeSubTab = subTab
			window.lastTabs[key] = subTab
			window.pageTitle:SetText(section.label)
			window.pageAccent = TAB_ACCENTS[key] or ACCENT
			for _, tab in ipairs(section.tabs) do
				if tab.key == subTab and tab.accent then window.pageAccent = tab.accent end
			end
			window.scroll:SetVerticalScroll(0)
			self:RefreshOptionsWindow()
			return
		end
	end
end

local function RenderColumns(parent, width, top, columns, renderColumn)
	local gap = 16
	local stacked = width < 600
	local columnWidth = stacked and width or (width - gap) / 2
	local height = 0
	for index, definition in ipairs(columns) do
		local column = Frame(parent, "Frame", "column")
		column:SetPoint("TOPLEFT", parent, "TOPLEFT", stacked and 0 or (index - 1) * (columnWidth + gap), -(top + (stacked and height or 0)))
		column:SetSize(columnWidth, 1)
		column.uiAccent = definition.accent
		local columnHeight = renderColumn(column, columnWidth, definition)
		column:SetHeight(columnHeight)
		height = stacked and (height + columnHeight) or math.max(height, columnHeight)
	end
	return top + height
end

local function VisibleOptionsPage(tab, subTab)
	local window = CUI.optionsWindow
	if window and window:IsShown() and not window.refreshing and window.activeTab == tab and window.activeSubTab == subTab then
		return window
	end
end

local function RefreshProfileRows(target)
	-- A genuine Profile change has already rebuilt the page.
	if target.context ~= CUI.optionsProfileContext then return end
	local window = VisibleOptionsPage("profiles", "profiles")
	if window then RefreshOptionsAfterInput(window) end
end

function CUI:FramePlacementStatusesChanged(changed)
	local window = VisibleOptionsPage("tweaks", "moveFrames")
	if not window then return end
	for name in pairs(changed) do
		local refresh = window.framePlacementRows[name]
		if refresh then refresh() end
	end
end

function CUI:KillListDataChanged()
	local window = VisibleOptionsPage("killOnSight", "killList")
	if window and window.entries then window.entries.refresh() end
	self:RefreshKillOnSightGuildSyncControls()
end

-- All rows in the section must describe the same guild and Profile.
local function NewLiveControls(group)
	local controls = {}
	function controls.refresh()
		local view, changed = group.getView(controls.view)
		if not changed then return end
		controls.view = view
		for _, refresh in ipairs(controls) do refresh() end
	end
	controls.refresh()
	return controls
end

function CUI:RefreshKillOnSightGuildSyncControls()
	local window = VisibleOptionsPage("killOnSight", "settings")
	if window then
		window.guildSyncControls.refresh()
	end
end

function CUI:RefreshBlacklistOptions(statusOnly)
	local window = VisibleOptionsPage("blacklist", "settings")
	if window then
		window.guildSyncControls.refresh()
	elseif not statusOnly then
		window = VisibleOptionsPage("blacklist", "entries")
		if window and window.entries then window.entries.refresh() end
	end
end

function CUI:DiscardOptionsInputFocus()
	local window = self.optionsWindow
	if not window then return end
	InvalidateEntries(window)
	local focus = FocusedOptionsInput(window)
	if focus then
		focus:SetScript("OnEditFocusLost", nil)
		focus:ClearFocus()
	end
end

local function UpdateOptionsScroll(window, content, scrollOffset)
	window.scrollChild:SetSize(content:GetWidth(), content:GetHeight())
	window.scroll:UpdateScrollChildRect()
	window.scroll:SetVerticalScroll(math.min(scrollOffset, window.scroll:GetVerticalScrollRange()))
end

-- Entries is the final section on both list pages. Only its height affects the page below the forms.
local function BindEntries(window, frame, render, editor)
	local profile, content = CUI.db.profile, window.content
	local section = { editor = editor, frame = editor and editor.frame or frame }
	window.entries = section

	local function AfterEdit()
		UI.DeferListRefresh(section.frame, section.refresh, true)
	end

	function section.refresh()
		if window.entries ~= section or CUI.db.profile ~= profile then return end
		if UI.DeferListRefresh(section.frame, section.refresh) then return end
		if editor and editor:HasActiveEditor() then
			editor.refreshAfterEdit = AfterEdit
			return
		end
		local offset = window.scroll:GetVerticalScroll()
		local height = frame:GetHeight()
		render()
		local delta = frame:GetHeight() - height
		if delta == 0 then return end
		content:SetHeight(content:GetHeight() + delta)
		UpdateOptionsScroll(window, content, offset)
	end
end

function CUI:RefreshOptionsWindow()
	local window = self.optionsWindow
	if not window or not window:IsShown() or not self.configOptions or window.refreshing then return end
	window.refreshing = true
	window.refreshPending = nil
	UI.CancelListRefresh(window)
	InvalidateEntries(window)
	window.framePlacementRows = {}
	local guildSyncControls
	for _, button in ipairs(window.navigationButtons) do
		if button.sectionKey then button:SetShown(button.sectionKey == window.activeTab) end
		button:UpdateSelection(button:IsMouseOver())
	end
	for _, switch in ipairs(window.switches) do switch:UpdateValue() end
	HideOptionsDropdown()
	if self.killOnSightContextMenu then self.killOnSightContextMenu:Hide() end
	local scrollOffset = window.scroll:GetVerticalScroll()
	local pageKey = window.activeTab .. "/" .. window.activeSubTab
	local content = window.pages[pageKey]
	-- A same-page rebuild clears focus while recycling controls. Only restore
	-- a draft if the same field still edits the same enabled option.
	local focus = content and content == window.content and FocusedOptionsInput(window)
	local range = focus and focus.rangeOption
	local draft
	if range then
		draft = focus:GetText()
		if issecretvalue and issecretvalue(draft) then draft = nil end
		focus:SetScript("OnEditFocusLost", nil)
	end
	if window.content then
		if window.content.blacklistEntries then UI.ResetPool(window.content.blacklistEntries) end
		if self.killOnSightTableWidget then self.killOnSightTableWidget.frame:Hide() end
		UI.ResetPool(window.content)
		window.content:Hide()
	end
	if not content then
		content = CreateFrame("Frame", nil, window.scrollChild)
		content:SetPoint("TOPLEFT")
		content.uiAccent = window.pageAccent
		UI.InitPool(content)
		window.pages[pageKey] = content
	end
	window.content = content
	local width = math.max(window.scroll:GetWidth() - 4, 1)
	content:SetWidth(width)
	local page = Pages.Resolve(window.activeTab, window.activeSubTab)
	local function NewContext(parent, contextWidth, startY)
		return { parent = parent, width = contextWidth, y = startY or 0 }
	end
	local RenderGroup
	local function RenderSection(group, depth, inheritedDisabled, context, refreshControls)
		local sectionTop = context.y
		if context.parent == content and context.y == 0 then sectionTop = 10 end
		local card, body = CreateSectionPanel(context.parent, context.width, sectionTop, 0)
		local disabledReason = inheritedDisabled and group.disabledReason
		local innerTop = group.disabledReason and 28 or 18
		body:ClearAllPoints()
		local innerWidth = context.width - SECTION_SIDE_PADDING * 2
		body:SetPoint("TOPLEFT", card, "TOPLEFT", SECTION_SIDE_PADDING, -innerTop)
		body:SetWidth(innerWidth)
		local inner = NewContext(body, innerWidth, 0)
		inner.refreshControls = refreshControls
		RenderGroup(group, depth, inheritedDisabled, inner, true)
		local endsWithSection = inner.sectionEnd and inner.y == inner.sectionEnd + SECTION_GAP
		local bodyHeight = endsWithSection and inner.sectionEnd or inner.y
		local bottomPadding = endsWithSection and SECTION_SIDE_PADDING or SECTION_BOTTOM_PADDING
		body:SetHeight(math.max(bodyHeight, 1))
		local cardHeight = innerTop + bodyHeight + bottomPadding
		card:SetHeight(cardHeight)
		local title = (group.name or "") .. (inheritedDisabled and (" · " .. (disabledReason or "Disabled")) or "")
		AddPanelLegend(card, title, inheritedDisabled and MUTED or card.uiAccent)
		if disabledReason then card:SetAlpha(0.55) end
		context.sectionEnd = sectionTop + cardHeight
		context.y = context.sectionEnd + SECTION_GAP
		return card, body
	end
	RenderGroup = function(group, depth, inheritedDisabled, context, omitHeading)
		local startY = context.y
		local groupDisabled = inheritedDisabled or (type(group.disabled) == "function" and group.disabled() or group.disabled == true)
		if not omitHeading and group.name and group.name ~= "" then
			context.y = AddSectionHeading(context.parent, group.name, context.y, depth, groupDisabled)
		end
		local children = Pages.Children(group.args)
		for _, child in ipairs(children) do
			local item = child.option
			if item.columns then
				context.y = RenderColumns(context.parent, context.width, context.y, item.columns,
					function(column, columnWidth, control)
						column.uiAccent = context.parent.uiAccent
						return AddControlRow(column, control, control.name, 0, columnWidth, groupDisabled)
					end) + 6
			elseif item.type == "group" then
				local childDisabled = groupDisabled or (type(item.disabled) == "function" and item.disabled() or item.disabled == true)
				local childStart = context.y
				if item.section then
					RenderSection(item, math.min(depth + 1, 3), childDisabled, context)
				else
					RenderGroup(item, math.min(depth + 1, 3), childDisabled, context)
				end
				if childDisabled and not groupDisabled and not (item.section and item.disabledReason) then
					AddDisabledOverlay(context.parent, context.width, childStart, context.y - childStart, item.name)
				end
			elseif item.getListRows then
				local rows = item.getListRows()
				if #rows == 0 then
					context.y = context.y + AddControlRow(context.parent, item, child.key, context.y, context.width, groupDisabled)
				end
				for index, options in ipairs(rows) do
					options.y = context.y
					local row = AddListRow(context.parent, context.width, index, options)
					context.y = context.y + row:GetHeight() + 4
				end
			elseif item.framePlacementRows then
				for index, row in ipairs(item.framePlacementRows) do
					local _, refresh = AddListRow(context.parent, context.width, index, {
						y = context.y, height = 32, active = row.active, accent = context.parent.uiAccent,
						getText = function() return CUI:ColorText("ffffbd68", row.name) .. row.getDetail() end,
						rowColors = FRAME_PLACEMENT_ROW_COLORS,
						actions = {
							{ label = "Edit", width = 72, onClick = row.edit },
							{ label = "Remove", width = 84, onClick = row.remove,
								baseColor = { 0.30, 0.09, 0.12, 1 },
								hoverColor = { 0.48, 0.12, 0.16, 1 } },
						},
					})
					window.framePlacementRows[row.name] = refresh
					context.y = context.y + 36
				end
			elseif item.type == "description" and item.dialogControl == "ChanUIRemovableList" then
				local items = item.getItems()
				local title = Font(context.parent, 11, MUTED)
				title:SetPoint("TOPLEFT", context.parent, "TOPLEFT", 12, -context.y)
				title:SetText(item.name)
				context.y = context.y + 24
				for index, value in ipairs(items) do
					local itemIndex = index
					local listWidth = math.min(context.width * 0.68, 760)
					AddListRow(context.parent, listWidth, index, {
						y = context.y,
						height = 32,
						text = value,
						actions = { {
							label = "Remove",
							width = 84,
							baseColor = { 0.30, 0.09, 0.12, 1 },
							hoverColor = { 0.48, 0.12, 0.16, 1 },
							onClick = function()
								item.removeItem(itemIndex)
								CUI:RefreshOptionsWindow()
							end,
						} },
					})
					context.y = context.y + 36
				end
				if #items == 0 then context.y = context.y + 8 end
			elseif item.type == "description" and item.dialogControl == "ChanUIKillOnSightTable" then
				local widget = self.killOnSightTableWidget or AceGUI:Create("ChanUIKillOnSightTable")
				if widget and widget.frame then
					self.killOnSightTableWidget = widget
					widget.frame:SetParent(context.parent)
					widget.frame:ClearAllPoints()
					widget.frame:SetPoint("TOPLEFT", context.parent, "TOPLEFT", 0, -context.y)
					widget.frame:SetFrameLevel(context.parent:GetFrameLevel() + 1)
					widget.frame:SetWidth(context.width)
					widget:Render()
					widget.frame:Show()
					context.y = context.y + widget.frame:GetHeight() + 16
				else
					local fallback = Font(context.parent, 12, MUTED)
					fallback:SetPoint("TOPLEFT", context.parent, "TOPLEFT", 12, -context.y)
					fallback:SetText("The Kill on Sight list could not be loaded. Reload the UI to try again.")
					context.y = context.y + 34
				end
			else
				local rowHeight = AddControlRow(context.parent, item, child.key, context.y, context.width, groupDisabled, context.refreshControls)
				context.y = context.y + rowHeight + 6
			end
		end
		if context.y == startY then context.y = context.y + 8 end
	end

	if page.profiles then
		local db = self.db
		local current = db:GetCurrentProfile()
		local context = CUI.optionsProfileContext
		local function Confirm(dialog, name)
			StaticPopup_Show(dialog, name, nil, { name = name, profile = db.profiles[name], context = context })
		end
		local controlsPanel, controlsBody = CreateSectionPanel(content, math.min(width, 520), 10, 0)
		controlsBody:ClearAllPoints()
		controlsBody:SetPoint("TOPLEFT", controlsPanel, "TOPLEFT", 12, -18)
		controlsBody:SetWidth(controlsPanel:GetWidth() - 24)
		AddPanelLegend(controlsPanel, "Controls", content.uiAccent)
		local toolbar = Frame(controlsBody, "Frame", "toolbar")
		toolbar:SetPoint("TOPLEFT")
		toolbar:SetSize(controlsPanel:GetWidth() - 24, 44)
		local nameInput = UI.CreateTextInput(toolbar, true)
		nameInput:SetSize(260, 30)
		nameInput:SetPoint("LEFT", toolbar, "LEFT", 12, 0)
		nameInput:SetText(CUI.profileNameInput or "")
		SetScript(nameInput, "OnTextChanged", function(box, userInput)
			if userInput then CUI.profileNameInput = box:GetText() end
			if nameInput.placeholder then nameInput.placeholder:SetShown((box:GetText() or ""):match("^%s*$") ~= nil) end
		end)
		SetScript(nameInput, "OnEnterPressed", function(box) box:ClearFocus() end)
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
			db:SetProfile(name)
		end, "primary")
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
						onClick = function() Confirm("CHANUI_DELETE_PROFILE", profileName) end,
					},
					{
						label = "Reset", width = 82,
						baseColor = { 0.22, 0.16, 0.12, 1 }, hoverColor = { 0.34, 0.23, 0.14, 1 },
						onClick = function() Confirm("CHANUI_RESET_PROFILE", profileName) end,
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
						onClick = function() db:SetProfile(profileName) end,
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
				OnAccept = function(_, data)
					CUI:ResetProfile(data)
					RefreshProfileRows(data)
				end,
			}
			StaticPopupDialogs.CHANUI_DELETE_PROFILE = {
				text = "Delete profile %s?", button1 = ACCEPT, button2 = CANCEL,
				whileDead = true, hideOnEscape = true, timeout = 0,
				OnAccept = function(_, data)
					if not CUI:IsCurrentProfileTarget(data) then return RefreshProfileRows(data) end
					db:DeleteProfile(data.name) -- OnProfileDeleted refreshes both views.
				end,
			}
			self.profileDialogsCreated = true
		end
	else
		local context = NewContext(content, width, 0)
		if page.forms then
			local forms = {
				{ group = page.forms[1], accent = ACCENT },
				{ group = page.forms[2], accent = { 0.28, 0.72, 0.43 } },
			}
			context.y = RenderColumns(content, width, 10, forms, function(column, columnWidth, form)
				local formContext = NewContext(column, columnWidth, 0)
				RenderSection(form.group, 2, false, formContext)
				return formContext.y
			end)
			local card, body = RenderSection(page.entries, 1, false, context)
			local widget = self.killOnSightTableWidget
			if widget then
				BindEntries(window, card, function()
					local height = widget.frame:GetHeight()
					widget:Render()
					local delta = widget.frame:GetHeight() - height
					body:SetHeight(body:GetHeight() + delta)
					card:SetHeight(card:GetHeight() + delta)
				end, widget)
			end
		elseif page.entryForm then
			RenderSection(page.entryForm, 1, false, context)
			-- The list has its own pool so incoming reports leave the editor's focus and controls intact.
			local entries = content.blacklistEntries
			if not entries then
				entries = CreateFrame("Frame", nil, content)
				entries.uiAccent = content.uiAccent
				UI.InitPool(entries)
				content.blacklistEntries = entries
			end
			entries:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -context.y)
			entries:SetWidth(width)
			local function RenderEntries()
				local listContext = NewContext(entries, width, 0)
				RenderSection(page.entries, 1, false, listContext)
				entries:SetHeight(listContext.y)
				return listContext.y
			end
			context.y = context.y + RenderEntries()
			BindEntries(window, entries, function()
				UI.ResetPool(entries)
				RenderEntries()
			end)
		else
			for _, group in ipairs(page.groups) do
				if group.section then
					local controls
					if group == page.liveGuildSync then
						controls = NewLiveControls(group)
						guildSyncControls = controls
					end
					RenderSection(group, 1, false, context, controls)
				else
					RenderGroup(group, 0, false, context, true)
				end
			end
		end
		content:SetHeight(math.max(context.y + 10, 1))
	end
	SetGuildSyncControls(window, guildSyncControls)
	content:Show()
	if draft and focus.rangeOption == range and focus:IsEnabled() then
		focus:SetText(draft)
		focus:SetFocus()
	end
	UpdateOptionsScroll(window, content, scrollOffset)
	local showingKillOnSightSettings = page.preview == true
	if self.SetKillOnSightPreview and (showingKillOnSightSettings or window.showingKillOnSightSettings) then
		self:SetKillOnSightPreview(showingKillOnSightSettings)
	end
	window.showingKillOnSightSettings = showingKillOnSightSettings
	window.refreshing = false
end
