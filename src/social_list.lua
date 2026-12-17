local CUI = CUI
local LSM = LibStub("LibSharedMedia-3.0")

function CUI:CreateSocialRoot(frameName, headerSettings, onEnter, onRightClick)
	local root = _G[frameName] or CreateFrame("Frame", frameName, UIParent, "BackdropTemplate")
	root:SetParent(UIParent)
	root:ClearAllPoints()
	self:UpdateSocialRootStyle(root, headerSettings)
	root:SetClampedToScreen(false)
	root:EnableMouse(true)
	root:SetScript("OnEnter", onEnter)
	root:SetScript("OnMouseDown", function(_, button)
		if button == "RightButton" then
			onRightClick()
		end
	end)
	root:Show()

	return root
end

function CUI:CreateSocialListFonts(fontPrefix, fontSettings)
	local fontPath = LSM:Fetch("font", fontSettings.name)
	local fontSize = fontSettings.size
	local fontOutline = fontSettings.outline

	local normalFont = CreateFont(fontPrefix .. "NormalFont")
	normalFont:SetFont(fontPath, fontSize, fontOutline)
	normalFont:SetTextColor(1, 1, 1)

	local headerFont = CreateFont(fontPrefix .. "HeaderFont")
	headerFont:SetFont(fontPath, fontSize, fontOutline)
	headerFont:SetTextColor(1, 0.8, 0)

	local headlineFont = CreateFont(fontPrefix .. "HeadlineFont")
	headlineFont:SetFont(fontPath, fontSize + 4, fontOutline)
	headlineFont:SetTextColor(1, 0.8, 0)

	return normalFont, headerFont, headlineFont
end

function CUI:UpdateSocialRootText(fontString, message, headerSettings)
	self:UpdateListRootText(
		fontString,
		message,
		self:CalculateSocialListPadding(headerSettings.border.inset)
	)
end

function CUI:UpdateSocialRootStyle(root, headerSettings)
	local border = headerSettings.border
	local backdrop = headerSettings.backdrop
	self:UpdateFrameLook(root, border.name, border.size, border.inset, border.color, backdrop.color, backdrop.texture)
end

function CUI:UpdateSocialRootPosition(fontString, positioning)
	self:UpdateSocialFramePosition(
		fontString,
		positioning.anchor,
		positioning.frameAnchor,
		positioning.relX,
		positioning.relY
	)
end

local function EnsureSortArrowReleaseHook(cell)
	if cell.SortArrowReleaseHooked then return end
	local onRelease = cell.OnRelease
	cell.OnRelease = function(self, ...)
		if onRelease then onRelease(self, ...) end
		if self.SortArrowTexture then
			self.SortArrowTexture:Hide()
			self.SortArrowTexture:ClearAllPoints()
		end
		self:SetRightPadding(0)
		self:SetMinWidth(nil)
	end
	cell.SortArrowReleaseHooked = true
end

local function SetSortIndicator(cell, priority, direction)
	EnsureSortArrowReleaseHook(cell)
	if cell.SortArrowTexture then
		cell.SortArrowTexture:Hide()
	end
	local label = cell:GetText():gsub("%s+%[%d+%]$", "")
	if not priority then
		cell:SetRightPadding(0)
		cell:SetMinWidth(nil)
		cell:SetText(label)
		cell:OnContentChanged()
		return
	end
	cell:SetText(label .. " [" .. priority .. "]")
	cell:SetRightPadding(cell:GetJustifyH() == "RIGHT" and 12 or 0)
	local textWidth = cell.FontString:GetStringWidth()
	cell:SetMinWidth(textWidth + 14)
	cell:OnContentChanged()
	local arrow = cell.SortArrowTexture
	if not arrow then
		arrow = cell:CreateTexture(nil, "OVERLAY")
		cell.SortArrowTexture = arrow
		arrow:SetTexture("Interface\\Buttons\\UI-SortArrow")
		arrow:SetSize(9, 8)
	end
	arrow:ClearAllPoints()
	local justification = cell:GetJustifyH()
	if justification == "LEFT" then
		arrow:SetPoint("LEFT", cell, "LEFT", cell:GetLeftPadding() + textWidth, direction == "asc" and 1 or -1)
	elseif justification == "RIGHT" then
		arrow:SetPoint("LEFT", cell, "RIGHT", -cell:GetRightPadding(), direction == "asc" and 1 or -1)
	else
		arrow:SetPoint("LEFT", cell, "CENTER", textWidth / 2, direction == "asc" and 1 or -1)
	end
	if direction == "asc" then
		arrow:SetTexCoord(0, 0.5625, 1, 0)
	else
		arrow:SetTexCoord(0, 0.5625, 0, 1)
	end
	arrow:Show()
end

function CUI:AddSocialSortIndicators(headerRow, columns, sorting, onSort)
	for columnIndex, column in pairs(columns) do
		local priority, direction = self:GetSocialSortPriority(sorting, column)
		SetSortIndicator(headerRow:GetCell(columnIndex), priority, direction)
	end
	headerRow:SetScript("OnMouseDown", function(_, _, button)
		if button ~= "LeftButton" then
			return
		end
		local cursorX = GetCursorPosition() / headerRow:GetEffectiveScale()
		for columnIndex, column in pairs(columns) do
			local cell = headerRow:GetCell(columnIndex)
			if cursorX >= cell:GetLeft() and cursorX <= cell:GetRight() then
				onSort(column)
				return
			end
		end
	end)
end

-- Keep the tables already bound to the follower's settings controls.
local function CopyInto(target, source)
	for key in pairs(target) do
		if source[key] == nil then target[key] = nil end
	end
	for key, value in pairs(source) do
		if type(value) == "table" then
			if type(target[key]) ~= "table" then target[key] = {} end
			CopyInto(target[key], value)
		else
			target[key] = value
		end
	end
end

function CUI:SyncSocialAppearance(source, section, field)
	local socials = self.db.profile.socials
	if socials.appearanceSource ~= source then return end
	local target, view
	if source == "friendlist" then
		target, view = socials.guildlist, self.GuildlistView
	elseif source == "guildlist" then
		target, view = socials.friendlist, self.FriendlistView
	else
		return
	end

	if section then
		CopyInto(target[section][field], socials[source][section][field])
	else
		for _, part in ipairs({ "header", "list" }) do
			for _, key in ipairs({ "font", "border", "backdrop" }) do
				CopyInto(target[part][key], socials[source][part][key])
			end
		end
	end
	view:RefreshAppearance(section, field)
end

local QT = LibStub("LibQTip-2.0")

function CUI:CreateSocialListView(settingsKey, rootName, tooltipName, fontPrefix, headerFontName)
	local view = {}

	function view:Create(onEnter)
		local header = CUI.db.profile.socials[settingsKey].header
		self.root = CUI:CreateSocialRoot(rootName, header, onEnter, function()
			if self.tooltip then
				self.tooltip:Hide()
			end
			CUI:OpenOptions()
		end)
		self.text = self.root.ChanUIHeaderText or self.root:CreateFontString(nil, "OVERLAY")
		self.root.ChanUIHeaderText = self.text
		self.renderTooltip = onEnter
		self:SetListFont()
		self:SetHeaderFont()
		self:SetPosition()
	end

	function view:SetHeaderFont()
		local font = CUI.db.profile.socials[settingsKey].header.font
		CUI:SetFont(self.text, font.name, font.size, font.outline, headerFontName)
	end

	function view:SetText(message)
		CUI:UpdateSocialRootText(self.text, message or self.text:GetText(), CUI.db.profile.socials[settingsKey].header)
	end

	function view:RefreshAppearance(section, field)
		if not self.root then return end
		local settings = CUI.db.profile.socials[settingsKey]
		if not section or section == "header" then
			if not field or field == "font" then self:SetHeaderFont() end
			if field ~= "font" then CUI:UpdateSocialRootStyle(self.root, settings.header) end
			if field ~= "backdrop" then self:SetText() end
		end
		if not section or section == "list" then
			if not field or field == "font" then self:SetListFont() end
			if self.tooltip and self.tooltip:IsShown() then
				self:ReleaseTooltip()
				self.renderTooltip()
			end
		end
	end

	function view:SetPosition()
		if not self.root then return end
		CUI:UpdateSocialRootPosition(self.text, CUI.db.profile.socials[settingsKey].header.positioning)
	end

	function view:SetListFont()
		self.normalFont, self.headerFont, self.headlineFont =
			CUI:CreateSocialListFonts(fontPrefix, CUI.db.profile.socials[settingsKey].list.font)
	end

	function view:BeginTooltip(cols, ...)
		local tooltip = QT:AcquireTooltip(tooltipName, cols, ...)
		self.tooltip = tooltip
		tooltip:SmartAnchorTo(self.root):SetAutoHideDelay(0.05, self.root):Clear()
		CUI:UpdateSocialRootStyle(tooltip, CUI.db.profile.socials[settingsKey].list)
		tooltip:SetDefaultHeadingFont(self.headerFont)
		tooltip:SetDefaultFont(self.normalFont)
		tooltip:AddRow(" ")
		tooltip:AddRow(" ")
		return tooltip
	end

	function view:ShowTooltip()
		local tooltip = self.tooltip
		tooltip:SetMaxHeight(GetScreenHeight() * 0.5)
		tooltip:UpdateLayout()
		CUI:StyleSlider(tooltip)
		tooltip:Show()
	end

	function view:ReleaseTooltip()
		if self.tooltip then
			self.tooltip:Hide()
			self.tooltip:Release()
			self.tooltip = nil
		end
	end

	function view:Destroy()
		self.renderTooltip = nil
		self:ReleaseTooltip()
		if self.root then
			self.root:Hide()
			self.root:SetScript("OnEnter", nil)
			self.root:SetScript("OnMouseDown", nil)
			self.root = nil
		end
		if self.text then
			self.text:Hide()
			self.text = nil
		end
		self.normalFont, self.headerFont, self.headlineFont = nil, nil, nil
	end

	return view
end

function CUI:CreateSocialOnlineString(prefix, number)
	return prefix .. ": " .. self:ColorText("ff00ff00", number)
end

function CUI:CreateSocialStatusString(isAFK, isDND, isMobile)
	if isAFK then
		return self:ColorText("ffff8040", "AFK")
	elseif isDND then
		return self:ColorText("ffff8040", "DND")
	elseif isMobile then
		return self:ColorText("ffff8040", "Mob")
	end
	return ""
end

function CUI:CreateSocialNameString(otherClass, otherName)
	local color = "fdfdfdfd"
	if otherClass then
		local newClass = string.upper(otherClass:gsub("%s+", ""))
		color = C_ClassColor.GetClassColor(newClass):GenerateHexColor()
	end
	return self:ColorText(color, otherName)
end

function CUI:CreateSocialLevelString(otherLevel)
	if otherLevel == nil then
		return "-"
	end
	local c = GetQuestDifficultyColor(otherLevel)
	local color = self:RGBPercToHex(c.r, c.g, c.b)
	return self:ColorText("ff" .. color, otherLevel)
end

function CUI:CreateSocialTimerunnerString(timerunningSeasonID)
	if timerunningSeasonID then
		return CreateAtlasMarkup("timerunning-glues-icon-small", 9, 12)
	end
	return ""
end

function CUI:CreateSocialRealmString(otherFaction, otherRealmName)
	local color = "ffffffff"
	if otherFaction == "Horde" then
		color = "FFFF0400"
	elseif otherFaction == "Alliance" then
		color = "FF002AFF"
	end
	return self:ColorText(color, otherRealmName)
end

-- Compile the ordered cells once. A missing key marks a display-only cell.
function CUI:CreateSocialLayout(columns)
	local layout = { align = {} }
	local headings, keys, fields = {}, {}, {}
	for i, column in ipairs(columns) do
		layout.align[i] = column.align or "LEFT"
		headings[i] = column.label or ""
		if column.key then
			keys[i] = column.key
			fields[column.key] = column.sortField or column.field
		end
	end

	function layout:BeginGroup(tooltip, entries, sorting, onSort)
		local active = {}
		for _, sort in ipairs(sorting) do
			if fields[sort.column] then
				table.insert(active, sort)
			end
		end
		CUI:AddSocialSortIndicators(tooltip:AddHeadingRow(unpack(headings)), keys, active, onSort)
		return CUI:SortSocialRows(entries, active, fields)
	end

	function layout:AddRow(tooltip, entry)
		local cells = {}
		for i, column in ipairs(columns) do
			if column.format then
				cells[i] = column.format(entry[column.field], entry)
			elseif column.field then
				cells[i] = entry[column.field]
			else
				cells[i] = ""
			end
		end
		return tooltip:AddRow(unpack(cells, 1, #columns))
	end

	return layout
end
