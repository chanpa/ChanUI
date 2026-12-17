local CUI = CUI
local LSM = LibStub("LibSharedMedia-3.0")
local UI = CUI.OptionsUI
local KOS_EXPANDED_COLOR = { 0.23, 0.18, 0.14, 0.88 }
local KOS_HOVER_COLOR = { 0.28, 0.225, 0.18, 0.90 }
local KOS_MUTED = { 0.69, 0.65, 0.61 }
local KOS_COLUMN_ACCENTS = {
	character = { 0.82, 0.59, 0.42 },
	guild = { 0.48, 0.72, 0.54 },
}

local AceGUI = LibStub("AceGUI-3.0")
do
	local editors = {}
	function CUI:NotifyKillListEditors()
		self:KillListDataChanged()
		for editor, refresh in pairs(editors) do
			-- The standalone window owns its editor's layout and deferred refresh.
			if editor ~= self.killOnSightTableWidget then refresh() end
		end
	end

	local widgetType = "ChanUIKillOnSightTable"
	if not AceGUI:GetWidgetVersion(widgetType) then
		local function RefreshOptions()
			LibStub("AceConfigRegistry-3.0"):NotifyChange("ChanUI")
			CUI:NotifyKillListEditors()
		end

		local function Constructor()
			local frame = CreateFrame("Frame", nil, UIParent)
			frame:Hide()
			local widget = { frame = frame, type = widgetType, rows = {} }
			widget.OnAcquire = function(self)
				local function Refresh()
					if editors[self] ~= Refresh then return end
					if self:HasActiveEditor() then
						self.refreshAfterEdit = Refresh
					else
						self:Render()
					end
				end
				editors[self] = Refresh
				self:Render()
			end
			widget.OnRelease = function(self)
				editors[self] = nil
				self:ResetRows()
			end
			widget.SetText = function() end
			widget.SetFontObject = function() end
			widget.SetDisabled = function() end
			widget.OnWidthSet = function(self, width)
				self.frame:SetWidth(width)
				if editors[self] then editors[self]() end
			end
			widget.HasActiveEditor = function(self)
				if self.committing then return true end
				local focus = GetCurrentKeyBoardFocus()
				for _, row in ipairs(self.rows) do
					if row.input == focus then return true end
				end
				return false
			end
			widget.ResetRows = function(self)
				self.refreshAfterEdit = nil
				if self.contextMenu then self.contextMenu:Hide() end
				for _, row in ipairs(self.rows) do
					row.input:SetScript("OnEnterPressed", nil)
					row.input:SetScript("OnEditFocusLost", nil)
					row.input:ClearFocus()
					row.input:SetText("")
					UI.BindAction(row.editHit, nil, false)
					UI.BindAction(row.remove, nil, false)
				end
			end
			widget.Render = function(self)
				self:ResetRows()
				local entries = CUI:GetKillOnSightEntries()
				local width = math.max(self.frame:GetWidth(), 300)
				local y = 0
				local x = 0
				local columnWidth = (width - 12) / 2
				local columnHeights = {}
				local rowIndex = 0
				local function GetRow(index)
					local row = self.rows[index]
					if row then return row end
					row = UI.CreateRow(self.frame)
					row.name = UI.Font(row)
					row.attribution = UI.Font(row)
					row.reason = UI.Font(row)
					row.disclosure = UI.Font(row)
					row.accent = row:CreateTexture(nil, "OVERLAY")
					row.input = UI.CreateTextInput(row, true)
					row.input:SetHeight(22)
					row.remove = UI.MakeButton(row, "Remove", 72, 24)
					row.remove.text:SetTextColor(1, 0.38, 0.38)
					row.remove:SetPoint("RIGHT", -10, 0)
					row.editHit = CreateFrame("Button", nil, row)
					self.rows[index] = row
					return row
				end
			local function AddHeader(label, kind)
				local header = GetRow(rowIndex + 1)
				rowIndex = rowIndex + 1
				local accent = KOS_COLUMN_ACCENTS[kind]
				header:ClearAllPoints()
				header:SetPoint("TOPLEFT", self.frame, "TOPLEFT", x, -y)
				header:SetSize(columnWidth, 30)
				header.bg:SetColorTexture(0.13, 0.11, 0.095, 0.55)
				header.accent:ClearAllPoints()
				header.accent:SetPoint("BOTTOMLEFT")
				header.accent:SetPoint("BOTTOMRIGHT")
				header.accent:SetHeight(1)
				header.accent:SetColorTexture(accent[1], accent[2], accent[3], 0.55)
				header.accent:Show()
				header.name:ClearAllPoints()
				header.name:SetPoint("LEFT", 10, 0)
				header.name:SetWidth(columnWidth * 0.48)
				header.name:SetJustifyH("LEFT")
				UI.StyleFont(header.name, 14, accent)
				header.name:SetText(label)
				header.name:Show()
				header.attribution:Hide()
				header.reason:ClearAllPoints()
				header.reason:SetPoint("LEFT", header, "LEFT", columnWidth * 0.48 + 18, 0)
				header.reason:SetPoint("RIGHT", header, "RIGHT", -28, 0)
				UI.StyleFont(header.reason, 11, KOS_MUTED)
				header.reason:SetWordWrap(false)
				header.reason:SetJustifyH("LEFT")
				header.reason:SetText("Reason")
				header.reason:Show()
				header.disclosure:Hide()
				header.input:Hide()
				header.editHit:Hide()
				header.remove:Hide()
				y = y + 32
			end
			local function AddEntry(entry, stripeIndex)
				local row = GetRow(rowIndex + 1)
				rowIndex = rowIndex + 1
				local expanded = CUI.killOnSightExpandedEntry == entry.key
				local personal = entry.personal
				row:ClearAllPoints()
				row.accent:Hide()
				row:SetPoint("TOPLEFT", self.frame, "TOPLEFT", x, -y)
				row:SetSize(columnWidth, 32)
				local activeColor = expanded and KOS_EXPANDED_COLOR
				UI.SetRowColor(row, stripeIndex, nil, activeColor)
				row.name:ClearAllPoints()
				row.name:SetPoint("TOPLEFT", 10, -8)
				UI.StyleFont(row.name, 13)
				row.name:SetWidth(columnWidth * 0.48)
				row.name:SetJustifyH("LEFT")
				row.name:SetText(entry.name)
				row.name:Show()
				row.attribution:ClearAllPoints()
				row.attribution:SetPoint("TOPLEFT", row, "TOPLEFT", 10, -29)
				row.attribution:SetWidth(columnWidth - 38)
				row.attribution:SetJustifyH("LEFT")
				row.attribution:SetWordWrap(true)
				UI.StyleFont(row.attribution, 11, KOS_MUTED)
				row.attribution:SetText(entry.attribution)
				row.attribution:Show()
				local rowHeight = math.max(38, row.attribution:GetStringHeight() + 37)
				row:SetHeight(rowHeight)
				row.reason:ClearAllPoints()
				UI.StyleFont(row.reason, 12, KOS_MUTED)
				row.reason:SetPoint("LEFT", row.name, "RIGHT", 8, 0)
				row.reason:SetPoint("RIGHT", row, "RIGHT", -28, 0)
				row.reason:SetWordWrap(false)
				row.reason:SetJustifyH("LEFT")
				row.reason:SetText(entry.reason or "")
				row.reason:Show()
				row.disclosure:ClearAllPoints()
				row.disclosure:SetPoint("RIGHT", row, "RIGHT", -10, 0)
				UI.StyleFont(row.disclosure, 14, KOS_MUTED)
				row.disclosure:SetText(expanded and "−" or "+")
				row.disclosure:Show()
				row.input:Hide()
				row.remove:Hide()
				row.editHit:ClearAllPoints()
				row.editHit:SetAllPoints(row)
				row.editHit:RegisterForClicks("LeftButtonUp", "RightButtonUp")
				row.editHit:Show()
				row.editHit:SetScript("OnEnter", function()
					row.bg:SetColorTexture(unpack(KOS_HOVER_COLOR))
				end)
				row.editHit:SetScript("OnLeave", function() UI.SetRowColor(row, stripeIndex, nil, activeColor) end)
				local function RemoveEntry()
					CUI.killOnSightExpandedEntry = nil
					CUI:RemoveKillOnSightEntry(personal)
					LibStub("AceConfigRegistry-3.0"):NotifyChange("ChanUI")
				end
				UI.BindAction(row.editHit, function(owner, button)
					if button == "RightButton" then
						if not personal then return end
						if CUI.killOnSightContextMenu then CUI.killOnSightContextMenu:Hide() end
						local menu = self.contextMenu
						if not menu then
							menu = CreateFrame("Button", nil, UIParent, "BackdropTemplate")
							self.contextMenu = menu
							local text = UI.Font(menu, 12, { 0.96, 0.92, 0.92 })
							text:SetPoint("CENTER")
							text:SetText("Remove entry")
						end
						CUI.killOnSightContextMenu = menu
						menu:ClearAllPoints()
						menu.outsideTime = 0
						menu:SetSize(180, 40)
						menu:SetFrameStrata("TOOLTIP")
						menu:SetClampedToScreen(true)
						menu:SetBackdrop({ bgFile = "Interface/Buttons/WHITE8X8", edgeFile = "Interface/Buttons/WHITE8X8", edgeSize = 1 })
						menu:SetBackdropColor(0.075, 0.065, 0.06, 1)
						menu:SetBackdropBorderColor(0.32, 0.15, 0.17, 1)
						local cursorX, cursorY = GetCursorPosition()
						local scale = UIParent:GetEffectiveScale()
						local menuWidth, menuHeight = menu:GetSize()
						local left = math.max(0, math.min(cursorX / scale + 8, UIParent:GetWidth() - menuWidth))
						local cursorBottom = cursorY / scale
						if cursorBottom + menuHeight + 8 <= UIParent:GetHeight() then
							menu:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, cursorBottom + 8)
						else
							local top = math.max(menuHeight, math.min(cursorBottom - 8, UIParent:GetHeight()))
							menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
						end
						menu:SetScript("OnEnter", function(frame) frame:SetBackdropColor(0.24, 0.10, 0.12, 1) end)
						menu:SetScript("OnLeave", function(frame) frame:SetBackdropColor(0.075, 0.065, 0.06, 1) end)
						menu:SetScript("OnClick", function(frame)
							frame:Hide()
							RemoveEntry()
						end)
						menu:SetScript("OnUpdate", function(frame, elapsed)
							if frame:IsMouseOver() or owner:IsMouseOver() then
								frame.outsideTime = 0
							else
								frame.outsideTime = (frame.outsideTime or 0) + elapsed
								if frame.outsideTime > 0.18 then frame:Hide() end
							end
						end)
						menu:SetScript("OnHide", function(frame)
							if CUI.killOnSightContextMenu == frame then CUI.killOnSightContextMenu = nil end
							frame:SetScript("OnClick", nil)
							frame:SetScript("OnUpdate", nil)
						end)
						menu:Show()
						return
					end
					if expanded then
						CUI.killOnSightExpandedEntry = nil
					else
						CUI.killOnSightExpandedEntry = entry.key
					end
					RefreshOptions()
				end)
				y = y + rowHeight + 2
				if expanded then
					rowIndex = rowIndex + 1
					local detail = GetRow(rowIndex)
					detail:ClearAllPoints()
				detail:SetPoint("TOPLEFT", self.frame, "TOPLEFT", x, -y)
				detail:SetSize(columnWidth, 48)
					detail.bg:SetColorTexture(unpack(KOS_EXPANDED_COLOR))
					detail.name:Hide()
					detail.attribution:Hide()
					detail.reason:Hide()
					detail.disclosure:Hide()
					detail.accent:Hide()
					detail.editHit:Hide()
					detail.input:ClearAllPoints()
					local detailPadding = 10
					detail.input:SetPoint("TOPLEFT", detail, "TOPLEFT", 12, -detailPadding)
					detail.remove:ClearAllPoints()
					detail.remove:SetPoint("TOPRIGHT", detail, "TOPRIGHT", -10,
						-detailPadding + (detail.remove:GetHeight() - detail.input:GetHeight()) / 2)
				detail.input:SetWidth(math.min(columnWidth * 0.62, columnWidth - 102))
					detail.input:SetText(personal and personal.reason or "")
					detail.input:SetScript("OnEnterPressed", detail.input.ClearFocus)
					detail.input:SetScript("OnEditFocusLost", function(input)
						-- Defer redraw through the same path as an incoming report so a pending click can complete.
						self.committing = true
						local changed = CUI:SetKillOnSightEntryReason(personal, input:GetText())
						self.committing = nil
						if changed then LibStub("AceConfigRegistry-3.0"):NotifyChange("ChanUI") end
						if self.refreshAfterEdit then
							local refresh = self.refreshAfterEdit
							self.refreshAfterEdit = nil
							C_Timer.After(0, refresh)
						end
					end)
					detail.input:SetShown(personal ~= nil)
					UI.BindAction(detail.remove, RemoveEntry, personal ~= nil)
					detail.remove:SetShown(personal ~= nil)
					detail.reason:ClearAllPoints()
					if personal then
						detail.reason:SetPoint("TOPLEFT", detail.input, "BOTTOMLEFT", 0, -detailPadding)
					else
						detail.reason:SetPoint("TOPLEFT", detail, "TOPLEFT", 12, -detailPadding)
					end
					detail.reason:SetWidth(columnWidth - 24)
					UI.StyleFont(detail.reason, 12, KOS_MUTED)
					detail.reason:SetJustifyH("LEFT")
					detail.reason:SetWordWrap(true)
					detail.reason:SetText(table.concat(entry.details, "\n"))
					detail.reason:Show()
					local editorHeight = personal and (detail.input:GetHeight() + detailPadding) or 0
					local detailHeight = detail.reason:GetStringHeight() + detailPadding * 2 + editorHeight
					detail:SetHeight(detailHeight)
					y = y + detailHeight + 2
				end
			end
			for _, kind in ipairs({ "character", "guild" }) do
				y = 8
				x = kind == "character" and 0 or (columnWidth + 12)
				AddHeader(kind == "character" and "Characters" or "Guilds", kind)
				local count = 0
				local stripeIndex = 0
				for _, entry in ipairs(entries) do
					if (entry.type or "character") == kind then
						stripeIndex = stripeIndex + 1
						AddEntry(entry, stripeIndex)
						count = count + 1
					end
				end
				if count == 0 then
					local empty = GetRow(rowIndex + 1)
					rowIndex = rowIndex + 1
					empty:ClearAllPoints()
					empty.accent:Hide()
						empty:SetPoint("TOPLEFT", self.frame, "TOPLEFT", x, -y)
						empty:SetSize(columnWidth, 28)
					UI.SetRowColor(empty, 1)
					empty.name:ClearAllPoints()
					empty.name:SetPoint("LEFT", empty, "LEFT", 10, 0)
					empty.name:SetWidth(columnWidth - 20)
					UI.StyleFont(empty.name, 12, KOS_MUTED)
					empty.attribution:Hide()
					empty.name:SetText("No " .. kind .. " entries")
					empty.name:Show()
					empty.reason:Hide()
					empty.disclosure:Hide()
					empty.input:Hide()
					empty.editHit:Hide()
					empty.remove:Hide()
					y = y + 30
				end
				columnHeights[kind] = y
			end
			for index = rowIndex + 1, #self.rows do self.rows[index]:Hide() end
			for index = 1, rowIndex do self.rows[index]:Show() end
			self.frame:SetHeight(math.max(columnHeights.character or 0, columnHeights.guild or 0, 1))
		end
		return AceGUI:RegisterAsWidget(widget)
	end
	AceGUI:RegisterWidgetType(widgetType, Constructor, 1)
end
end

local POSITION_ANCHORS = {
	["TOP"] = "TOP",
	["RIGHT"] = "RIGHT",
	["BOTTOM"] = "BOTTOM",
	["LEFT"] = "LEFT",
	["TOPRIGHT"] = "TOPRIGHT",
	["TOPLEFT"] = "TOPLEFT",
	["BOTTOMLEFT"] = "BOTTOMLEFT",
	["BOTTOMRIGHT"] = "BOTTOMRIGHT",
	["CENTER"] = "CENTER",
}

local function GetFontWidget(dbentry, updater)
	local settings = {
		type = "group",
		name = "Font Settings",
		section = true,
		args = {},
	}

	local fonts = LSM:List("font")
	settings.args.name = {
		type = "select",
		name = "Font",
		itemControl = "DDI-Font",
		desc = "The font to use.",
		values = fonts,
		order = 1,
		get = function()
			for i, v in next, fonts do
				if v == dbentry.name then
					return i
				end
			end
		end,
		set = function(_, value)
			dbentry.name = fonts[value]
			updater()
		end,
	}

	settings.args.outline = {
		type = "select",
		name = "Outline",
		style = "dropdown",
		desc = "Outline mode of the text",
		values = {
			[""] = "None",
			["OUTLINE"] = "Outline",
			["THICKOUTLINE"] = "Thick Outline",
			["MONOCHROME,OUTLINE"] = "Monochrome Outline",
			["MONOCHROME,THICKOUTLINE"] = "Monochrome Thick Outline",
		},
		order = 2,
		get = function()
			return dbentry.outline
		end,
		set = function(_, value)
			dbentry.outline = value
			updater()
		end,
	}

	settings.args.size = {
		type = "range",
		name = "Font Size",
		desc = "Set the font size",
		min = 6,
		max = 100,
		step = 1,
		order = 3,
		get = function()
			return dbentry.size
		end,
		set = function(_, value)
			dbentry.size = value
			updater()
		end,
	}

	return settings
end

local function GetBorderWidget(dbentry, updater)
	local settings = {
		type = "group",
		name = "Border",
		section = true,
		args = {},
	}

	settings.args.name = {
		type = "select",
		name = "Frame borders",
		width = "full",
		dialogControl = "LSM30_Border",
		values = LSM:HashTable("border"),
		order = 1,
		get = function()
			return dbentry.name
		end,
		set = function(_, value)
			dbentry.name = value
			updater()
		end,
	}

	settings.args.size = {
		type = "range",
		name = "Border size",
		width = "full",
		min = 0,
		max = 30,
		step = 1,
		order = 2,
		get = function()
			return dbentry.size
		end,
		set = function(_, value)
			dbentry.size = value
			updater()
		end,
	}

	settings.args.inset = {
		type = "range",
		name = "Border inset",
		width = "full",
		min = 0,
		max = 30,
		step = 1,
		order = 3,
		get = function()
			return dbentry.inset
		end,
		set = function(_, value)
			dbentry.inset = value
			updater()
		end,
	}

	settings.args.color = {
		type = "color",
		name = "Border color",
		width = "full",
		hasAlpha = true,
		order = 4,
		get = function()
			return unpack(dbentry.color or { 0, 0, 0, 1 })
		end,
		set = function(_, r, g, b, a)
			dbentry.color = { r, g, b, a }
			updater()
		end,
	}

	return settings
end

local function GetTextureWidget(dbentry, updater)
	return {
		type = "group",
		name = "Backdrop Settings",
		section = true,
		args = {
			texture = {
				type = "select",
				name = "Backdrop texture",
				width = "full",
				order = 1,
				values = LSM:HashTable("background"),
				dialogControl = "LSM30_Background",
				get = function()
					return dbentry.texture
				end,
				set = function(_, value)
					dbentry.texture = value
					updater()
				end,
			},
			color = {
				type = "color",
				name = "Backdrop color",
				width = "full",
				hasAlpha = true,
				order = 2,
				get = function()
					return unpack(dbentry.color or { 0, 0, 0, 1 })
				end,
				set = function(_, r, g, b, a)
					dbentry.color = { r, g, b, a }
					updater()
				end,
			},
		},
	}
end

local function GetPositionWidget(dbentry, updater, name, order)
	return {
		type = "group",
		name = name or "Positioning",
		order = order,
		section = true,
		args = {
			anchor = {
				type = "select",
				name = "Anchor TO",
				desc = "Where on the screen to anchor the frame",
				width = "full",
				order = 1,
				values = POSITION_ANCHORS,
				get = function()
					return dbentry.anchor
				end,
				set = function(_, value)
					dbentry.anchor = value
					updater()
				end,
			},
			frameAnchor = {
				type = "select",
				name = "Anchor FROM",
				desc = "Which part of the frame to attach to the screen anchor",
				width = "full",
				order = 2,
				values = POSITION_ANCHORS,
				get = function()
					return dbentry.frameAnchor
				end,
				set = function(_, value)
					dbentry.frameAnchor = value
					updater()
				end,
			},
			relX = {
				type = "range",
				name = "Relative X position",
				width = "full",
				order = 3,
				softMin = -1500,
				min = -3000,
				max = 3000,
				softMax = 1500,
				step = 1,
				get = function()
					return dbentry.relX
				end,
				set = function(_, value)
					dbentry.relX = value
					updater()
				end,
			},
			relY = {
				type = "range",
				name = "Relative Y position",
				width = "full",
				order = 4,
				softMin = -1500,
				min = -3000,
				max = 3000,
				softMax = 1500,
				step = 1,
				get = function()
					return dbentry.relY
				end,
				set = function(_, value)
					dbentry.relY = value
					updater()
				end,
			},
		},
	}
end

local function CopyInto(target, source, excludedKey)
	for key in pairs(target) do
		if key ~= excludedKey and source[key] == nil then target[key] = nil end
	end
	for key, value in pairs(source) do
		if key ~= excludedKey and type(value) == "table" then
			if type(target[key]) ~= "table" then target[key] = {} end
			CopyInto(target[key], value, excludedKey)
		elseif key ~= excludedKey then
			target[key] = value
		end
	end
end

function CUI:SyncSocialAppearance(sourceList)
	local socials = self.db.profile.socials
	if socials.appearanceSource ~= sourceList then return end
	local targetList = sourceList == "friendlist" and "guildlist" or "friendlist"
	for _, section in ipairs({ "header", "list" }) do
		CopyInto(socials[targetList][section], socials[sourceList][section], "positioning")
	end
	if targetList == "friendlist" and socials.enableFriendlist then
		self:RefreshFriendlistAppearance()
	elseif targetList == "guildlist" and socials.enableGuildlist then
		self:RefreshGuildlistAppearance()
	end
end

local function AppearanceSync(listKey, updater)
	return function()
		CUI:SyncSocialAppearance(listKey)
		updater()
	end
end

local function GetGuildlistOptions()
	local linkedFromFriendlist = function() return CUI.db.profile.socials.appearanceSource == "friendlist" end
	return {
		positioning = GetPositionWidget(
			CUI.db.profile.socials.guildlist.header.positioning,
			function() CUI:SetGuildiesRootPosition() end,
			nil,
			1
		),
		header = {
			type = "group",
			name = "Header settings",
			section = true,
			order = 2,
			inline = true,
			disabled = linkedFromFriendlist,
			disabledReason = "Matches Friendlist appearance",
			args = {
				font = GetFontWidget(CUI.db.profile.socials.guildlist.header.font, AppearanceSync("guildlist", function()
					CUI:SetGuildiesFont()
					CUI:SetGuildiesText()
				end)),
				border = GetBorderWidget(CUI.db.profile.socials.guildlist.header.border, AppearanceSync("guildlist", function()
					CUI:SetGuildiesRootStyle()
					CUI:SetGuildiesText()
				end)),
				backdrop = GetTextureWidget(CUI.db.profile.socials.guildlist.header.backdrop, AppearanceSync("guildlist", function() CUI:SetGuildiesRootStyle() end)),
			},
		},
		list = {
			type = "group",
			name = "List settings",
			section = true,
			order = 3,
			inline = true,
			disabled = linkedFromFriendlist,
			disabledReason = "Matches Friendlist appearance",
			args = {
				font = GetFontWidget(CUI.db.profile.socials.guildlist.list.font, AppearanceSync("guildlist", function() CUI:SetGuildlistFont() end)),
				border = GetBorderWidget(CUI.db.profile.socials.guildlist.list.border, AppearanceSync("guildlist", function()
					CUI:SetGuildiesRootStyle()
					CUI:SetGuildiesText()
				end)),
				backdrop = GetTextureWidget(CUI.db.profile.socials.guildlist.list.backdrop, AppearanceSync("guildlist", function() CUI:SetGuildiesRootStyle() end)),
			},
		},
	}
end

local function GetFriendlistOptions()
	local linkedFromGuildlist = function() return CUI.db.profile.socials.appearanceSource == "guildlist" end
	return {
		positioning = GetPositionWidget(
			CUI.db.profile.socials.friendlist.header.positioning,
			function() CUI:SetFriendsRootPosition() end,
			nil,
			1
		),
		header = {
			type = "group",
			name = "Header settings",
			section = true,
			order = 2,
			inline = true,
			disabled = linkedFromGuildlist,
			disabledReason = "Matches Guildlist appearance",
			args = {
				font = GetFontWidget(CUI.db.profile.socials.friendlist.header.font, AppearanceSync("friendlist", function()
					CUI:SetFriendsFont()
					CUI:SetFriendsText()
				end)),
				border = GetBorderWidget(CUI.db.profile.socials.friendlist.header.border, AppearanceSync("friendlist", function()
					CUI:SetFriendsRootStyle()
					CUI:SetFriendsText()
				end)),
				backdrop = GetTextureWidget(CUI.db.profile.socials.friendlist.header.backdrop, AppearanceSync("friendlist", function() CUI:SetFriendsRootStyle() end)),
			},
		},
		list = {
			type = "group",
			name = "List settings",
			section = true,
			order = 3,
			inline = true,
			disabled = linkedFromGuildlist,
			disabledReason = "Matches Guildlist appearance",
			args = {
				font = GetFontWidget(CUI.db.profile.socials.friendlist.list.font, AppearanceSync("friendlist", function() CUI:SetFriendlistFont() end)),
				border = GetBorderWidget(CUI.db.profile.socials.friendlist.list.border, AppearanceSync("friendlist", function()
					CUI:SetFriendsRootStyle()
					CUI:SetFriendsText()
				end)),
				backdrop = GetTextureWidget(CUI.db.profile.socials.friendlist.list.backdrop, AppearanceSync("friendlist", function() CUI:SetFriendsRootStyle() end)),
			},
		},
	}
end

local function GetMatchAppearanceOptions(source, label, order)
	return {
		type = "group",
		name = "Shared appearance",
		section = true,
		order = order,
		args = {
			match = {
				type = "toggle",
				name = "Match " .. label .. " appearance",
				desc = "Copy the appearance from " .. label .. " and follow future edits. Sorting and position stay independent.",
				order = 1,
				get = function() return CUI.db.profile.socials.appearanceSource == source end,
				set = function(_, value)
					local socials = CUI.db.profile.socials
					if value then
						socials.appearanceSource = source
						CUI:SyncSocialAppearance(source)
					elseif socials.appearanceSource == source then
						socials.appearanceSource = ""
					end
				end,
			},
		},
	}
end

local function GetSocialOptions()
	return {
		friendlistAppearance = GetMatchAppearanceOptions("guildlist", "Guildlist", 3),
		guildlistAppearance = GetMatchAppearanceOptions("friendlist", "Friendlist", 5),
		enableFriendlist = {
			type = "toggle",
			name = "Enable Friendlist",
			sidebarOnly = true,
			order = 1,
			hideName = true,
			get = function()
				return CUI.db.profile.socials.enableFriendlist
			end,
			set = function(_, value)
				CUI.db.profile.socials.enableFriendlist = value
				if value then CUI:EnableFriendlist() else CUI:DisableFriendlist() end
			end,
		},
		enableGuildlist = {
			type = "toggle",
			name = "Enable Guildlist",
			sidebarOnly = true,
			order = 2,
			hideName = true,
			get = function()
				return CUI.db.profile.socials.enableGuildlist
			end,
			set = function(_, value)
				CUI.db.profile.socials.enableGuildlist = value
				if value then CUI:EnableGuildlist() else CUI:DisableGuildlist() end
			end,
		},
		friendlist = {
			type = "group",
			name = "Friendlist",
			order = 4,
			inline = true,
			disabled = function()
				return not CUI.db.profile.socials.enableFriendlist
			end,
			args = GetFriendlistOptions(),
		},
		guildlist = {
			type = "group",
			name = "Guildlist",
			order = 6,
			inline = true,
			disabled = function()
				return not CUI.db.profile.socials.enableGuildlist
			end,
			args = GetGuildlistOptions(),
		},
	}
end

local function GetGossipOptions()
	return {
		description = {
			type = "description",
			name = "",
			hideName = true,
			desc = "Gossip is the dialogue menu you see when talking to some NPCs. ChanUI can automatically choose the first option.",
			order = 0,
		},
		selectForAllNPCs = {
			type = "toggle",
			sidebarOnly = true,
			name = "Automatically select first option for any NPC",
			desc = "Current WoW clients hide NPC names and IDs from addon code, so selective matching is unavailable.",
			width = "full",
			order = 1,
			get = function()
				return CUI.db.profile.gossip.selectForAllNPCs
			end,
			set = function(_, value)
				CUI.db.profile.gossip.selectForAllNPCs = value
				CUI:UpdateGossipAutoclick()
			end,
		},
		instancesOnly = {
			type = "toggle",
			name = "Only in instances",
			desc = "Automatically select gossip options only while inside an instance. Enable Gossip in the sidebar to use this setting.",
			width = "full",
			order = 2,
			disabledReason = "automatic gossip selection",
			disabled = function()
				return not CUI.db.profile.gossip.selectForAllNPCs
			end,
			get = function()
				return CUI.db.profile.gossip.instancesOnly
			end,
			set = function(_, value)
				CUI.db.profile.gossip.instancesOnly = value
			end,
		},
	}
end

local function GetStaticPopupOptions()
	return {
		description = {
			type = "description",
			name = "",
			hideName = true,
			desc = "Static popups are confirmation dialogs, such as the prompt to reset instances. ChanUI can automatically accept the dialogs you list here.",
			order = 0,
		},
		enabled = {
			type = "toggle",
			sidebarOnly = true,
			name = "Automatically accept selected dialogs",
			desc = "Click Accept for static popups whose dialog names are listed below.",
			width = "full",
			order = 1,
			get = function()
				return CUI.db.profile.staticPopup.enabled
			end,
			set = function(_, value)
				CUI.db.profile.staticPopup.enabled = value
				CUI:EnableStaticPopupAutoAccept()
			end,
		},
		dialogInput = {
			type = "input",
			name = "Dialog name",
			desc = "Enter one StaticPopup dialog name, such as CONFIRM_RESET_INSTANCES.",
			width = 0.75,
			order = 2,
			get = function() return CUI.staticPopupDialogInput or "" end,
			set = function(_, value) CUI.staticPopupDialogInput = value end,
			addAction = function()
				if not CUI:AddStaticPopupDialog(CUI.staticPopupDialogInput) then return end
				CUI.staticPopupDialogInput = ""
				CUI:RefreshOptionsWindow()
			end,
		},
		dialogList = {
			type = "description",
			name = "DIALOGS",
			dialogControl = "ChanUIRemovableList",
			getItems = function() return CUI.db.profile.staticPopup.dialogs end,
			removeItem = function(index) table.remove(CUI.db.profile.staticPopup.dialogs, index) end,
			width = "full",
			order = 3,
		},
	}
end

local placementDraft, selectedPlacement, placementError, placementDirty
local pendingPlacementAction
local initialPlacementDraft

StaticPopupDialogs.CHANUI_DISCARD_FRAME_PLACEMENT = {
	text = "Discard unsaved frame placement edits?",
	button1 = "Discard",
	button2 = CANCEL,
	OnAccept = function() if pendingPlacementAction then pendingPlacementAction() end end,
	OnHide = function() pendingPlacementAction = nil end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
}

StaticPopupDialogs.CHANUI_REMOVE_FRAME_PLACEMENT = {
	text = "Remove the placement for %s?",
	button1 = "Remove",
	button2 = CANCEL,
	OnAccept = function(_, data)
		if CUI.db.profile.moveFrames ~= data.settings then return end
		data.settings.entries[data.name] = nil
		if selectedPlacement == data.name then CUI:ResetFramePlacementEditor() end
		CUI:UpdateMoveFrames()
		CUI:RefreshOptionsWindow()
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
}

function CUI:ResetFramePlacementEditor()
	placementDraft, selectedPlacement, placementError, placementDirty = nil, nil, nil, nil
	pendingPlacementAction = nil
	initialPlacementDraft = nil
end

local function EditFramePlacement(name)
	local function Open()
		CUI:ResetFramePlacementEditor()
		selectedPlacement = name
		local entry = name and CUI.db.profile.moveFrames.entries[name]
		placementDraft = entry and CopyTable(entry) or {
			name = "", point = "CENTER", relativePoint = "CENTER", x = 0, y = 0, enabled = true,
		}
		placementDraft.kind = placementDraft.destination and "named" or "screen"
		initialPlacementDraft = CopyTable(placementDraft)
		CUI:RefreshOptionsWindow()
	end
	if placementDirty then
		pendingPlacementAction = Open
		StaticPopup_Show("CHANUI_DISCARD_FRAME_PLACEMENT")
	else
		Open()
	end
end

local function GetMoveFramesOptions()
	return {
		enabled = {
			type = "toggle", sidebarOnly = true, name = "Enable Move Frames", order = 1,
			get = function() return CUI.db.profile.moveFrames.enabled end,
			set = function(_, value)
				CUI.db.profile.moveFrames.enabled = value
				CUI:UpdateMoveFrames()
			end,
		},
	}
end

local function ConfirmRemoveFramePlacement(settings, name)
	StaticPopup_Show("CHANUI_REMOVE_FRAME_PLACEMENT", name, nil, { settings = settings, name = name })
end

function CUI:GetMoveFramesPage()
	local settings = self.db.profile.moveFrames
	local rows = {}
	for name, entry in pairs(settings.entries) do
		rows[#rows + 1] = {
			name = name, active = name == selectedPlacement,
			getDetail = function()
				return " to " .. (entry.destination or "Screen") .. " · " .. self:GetFramePlacementStatus(name)
			end,
			edit = function() EditFramePlacement(name) end,
			remove = function() ConfirmRemoveFramePlacement(settings, name) end,
		}
	end
	table.sort(rows, function(a, b) return a.name < b.name end)
	local saved = {
		add = { type = "execute", name = "Add frame", order = 1, hideName = true, buttonInset = 0, buttonStyle = "primary",
			func = function() EditFramePlacement() end },
		rows = { type = "description", order = 2, framePlacementRows = rows },
	}
	if #rows == 0 then
		saved.hint = { type = "description", name = "Use /fstack in WoW to find frame names.", order = 3 }
	end
	if not placementDraft then return saved end
	local draft = placementDraft
	local summaryLabel, cancelButton
	local function CancelLabel()
		return placementDirty and "Cancel" or "Close"
	end
	local function Summary()
		local destination = draft.kind == "named" and (draft.destination or "") or "Screen"
		local x, y = tonumber(draft.x), tonumber(draft.y)
		if draft.name == "" or destination == "" or not x or not y then
			return "Enter frame names and numeric offsets to complete the placement."
		end
		return ("%s of %s to %s of %s   (%+g X, %+g Y)"):format(
			POSITION_ANCHORS[draft.point], draft.name, POSITION_ANCHORS[draft.relativePoint], destination, x, y)
	end
	local function Field(key, label, order, kind, values)
		return {
			type = kind, name = label, order = order, values = values,
			get = function() return kind == "input" and tostring(draft[key] or "") or draft[key] end,
			set = function(_, value)
				draft[key] = value
				placementDirty = false
				for _, field in ipairs({ "name", "point", "kind", "destination", "relativePoint", "x", "y", "enabled" }) do
					if (field ~= "destination" or draft.kind == "named") and
						tostring(draft[field] or "") ~= tostring(initialPlacementDraft[field] or "") then
						placementDirty = true
						break
					end
				end
				if cancelButton then cancelButton.text:SetText(CancelLabel()) end
				placementError = nil
				if summaryLabel then summaryLabel:SetText(Summary()) end
			end,
		}
	end
	local editor = {
		name = Field("name", "Frame to move", 1, "input"),
		point = Field("point", "Point on this frame", 2, "select", POSITION_ANCHORS),
		kind = Field("kind", "Anchor to", 3, "select", { screen = "Screen", named = "Named frame" }),
		relativePoint = Field("relativePoint", "Point on destination", 5, "select", POSITION_ANCHORS),
		offsets = { order = 6, columns = {
			Field("x", "X offset (+ right)", 1, "input"),
			Field("y", "Y offset (+ up)", 2, "input"),
		} },
		summary = { type = "description", order = 9, getText = Summary,
			bindLabel = function(label) summaryLabel = label end },

		enabled = Field("enabled", "Enable this placement", 8, "toggle"),
		apply = { type = "execute", name = "Apply", order = 10, hideName = true, buttonStyle = "primary", func = function()
			local entry, problem = CUI:ValidateFramePlacement(draft, selectedPlacement)
			placementError = problem
			if not entry then return end
			if selectedPlacement then settings.entries[selectedPlacement] = nil end
			settings.entries[entry.name] = entry
			CUI:UpdateMoveFrames()
			placementDirty = nil
			EditFramePlacement(entry.name)
		end },
		cancel = { type = "execute", name = CancelLabel(), order = 11, hideName = true,
			bindButton = function(button) cancelButton = button end,
			func = function() CUI:ResetFramePlacementEditor() end },
	}
	if draft.kind == "named" then editor.destination = Field("destination", "Destination frame name", 4, "input") end
	if placementError then editor.error = { type = "description", order = 9.5, name = placementError } end
	if selectedPlacement then
		editor.remove = { type = "execute", name = "Remove", order = 12, hideName = true, func = function()
			ConfirmRemoveFramePlacement(settings, selectedPlacement)
		end }
	end
	return saved, editor
end

local function GetTweaksOptions()
	return {
		moveFrames = { type = "group", name = "Move Frames", order = 3, args = GetMoveFramesOptions() },
		gossip = {
			type = "group",
			name = "Gossip",
			section = true,
			inline = true,
			order = 1,
			args = GetGossipOptions(),
		},
		staticPopup = {
			type = "group",
			name = "Static Popups",
			section = true,
			inline = true,
			order = 2,
			args = GetStaticPopupOptions(),
		},
	}
end

local GetKillOnSightOptions

local function RefreshKillOnSightOptions()
	if CUI.configOptions then
		CUI.configOptions.args.killOnSight.args = GetKillOnSightOptions()
	end
	LibStub("AceConfigRegistry-3.0"):NotifyChange("ChanUI")
	if CUI.RefreshOptionsWindow then CUI:RefreshOptionsWindow() end
end

local function GetAlertSoundOption(getSettings, order)
	local sounds = LSM:HashTable("sound")
	sounds[""] = "None"
	return {
		type = "select",
		name = "Alert sound",
		desc = "Choose a SharedMedia sound, or None to disable sound alerts.",
		width = "full",
		dialogControl = "LSM30_Sound",
		values = sounds,
		order = order,
		get = function() return getSettings().sound end,
		set = function(_, value) getSettings().sound = value end,
	}
end

GetKillOnSightOptions = function()
	local alertSettings = CUI.db.profile.killOnSight.alert
	local function AddEntry(kind)
		local nameKey = kind == "character" and "killOnSightCharacterName" or "killOnSightGuildName"
		local reasonKey = kind == "character" and "killOnSightCharacterReason" or "killOnSightGuildReason"
		local name = CUI[nameKey] or ""
		if kind == "character" then
			name = name:gsub("^[^-]+", function(characterName)
				return (characterName:gsub("%f[^%s%z][a-z]", string.upper))
			end)
		end
		if CUI:AddKillOnSightEntry(name, kind, CUI[reasonKey]) then
			CUI[nameKey], CUI[reasonKey] = nil, nil
			RefreshKillOnSightOptions()
		end
	end
	local function EntryForm(kind, label, order)
		local nameKey = kind == "character" and "killOnSightCharacterName" or "killOnSightGuildName"
		local reasonKey = kind == "character" and "killOnSightCharacterReason" or "killOnSightGuildReason"
		return {
			type = "group",
			name = "Add " .. label,
			section = true,
			order = order,
			args = {
				name = {
					type = "input", name = label .. " name", desc = "Name of the " .. kind .. " to add.", order = 1,
					get = function() return CUI[nameKey] or "" end,
					set = function(_, value) CUI[nameKey] = value end,
				},
				reason = {
					type = "input", name = "Reason", desc = "Why this " .. kind .. " is on your list.", order = 2,
					get = function() return CUI[reasonKey] or "" end,
					set = function(_, value) CUI[reasonKey] = value end,
				},
				add = {
					type = "execute", name = "Add " .. label, order = 3, hideName = true, buttonStyle = "primary",
					func = function() AddEntry(kind) end,
				},
			},
		}
	end
	local args = {
		monitoring = {
			type = "group",
			name = "Kill on Sight",
			section = true,
			inline = true,
			order = 0,
			args = {
				active = {
					type = "toggle",
					name = "Enable Kill on Sight",
					sidebarOnly = true,
					desc = "Turn off to hide the enemy-player KOS menu actions and stop nearby-match alerts.",
					order = 1,
					get = function() return CUI.db.profile.killOnSight.active end,
					set = function(_, value)
						CUI.db.profile.killOnSight.active = value
						CUI:UpdateKillOnSightGuildSync()
						CUI:UpdateKillOnSightMonitor()
						CUI:UpdateKillOnSightDeathPrompt()
					end,
				},
				enabled = {
					type = "toggle",
					name = "Alert for nearby list matches",
					desc = "Checks opposing player nameplates, your target, focus, and mouseover. Names hidden by the game are skipped. Enable Kill on Sight in the sidebar to use this setting.",
					order = 2,
					disabled = function() return not CUI.db.profile.killOnSight.active end,
					disabledReason = "Kill on Sight",
					get = function() return CUI.db.profile.killOnSight.enabled end,
					set = function(_, value)
						CUI.db.profile.killOnSight.enabled = value
						CUI:UpdateKillOnSightMonitor()
					end,
				},
				deathPrompt = {
					type = "toggle",
					name = "Show Add to KOS on death",
					desc = "Offer to add players identified in your death recap. Disabled in battlegrounds.",
					order = 3,
					disabled = function() return not CUI.db.profile.killOnSight.active end,
					disabledReason = "Kill on Sight",
					get = function() return CUI.db.profile.killOnSight.deathPrompt end,
					set = function(_, value)
						CUI.db.profile.killOnSight.deathPrompt = value
						CUI:UpdateKillOnSightDeathPrompt()
					end,
				},
			},
		},
		characterEntry = EntryForm("character", "Character", 2),
		guildEntry = EntryForm("guild", "Guild", 3),
		alerts = {
			type = "group",
			name = "Alerts",
			section = true,
			order = 5,
			args = {
				chat = {
					type = "toggle",
					name = "Print match in chat",
					desc = "Enabled by default when Kill on Sight alerts are turned on.",
					order = 1,
					get = function() return alertSettings.chat end,
					set = function(_, value) alertSettings.chat = value end,
				},
				screen = {
					type = "toggle",
					name = "Show center-screen text alert",
					order = 2,
					get = function() return alertSettings.screen.enabled end,
					set = function(_, value) alertSettings.screen.enabled = value end,
				},
				sound = GetAlertSoundOption(function() return alertSettings end, 3),
				font = GetFontWidget(alertSettings.font, function()
					CUI:UpdateKillOnSightAlertStyle()
				end),
				labelColor = {
					type = "color",
					name = "Label color",
					desc = "Color for Character/Guild Kill on Sight and the reason text.",
					order = 4,
					get = function() return unpack(alertSettings.labelColor) end,
					set = function(_, r, g, b)
						alertSettings.labelColor = { r, g, b }
						CUI:UpdateKillOnSightAlertColors()
					end,
				},
				nameColor = {
					type = "color",
					name = "Name color",
					desc = "Color used to highlight the matched character or guild.",
					order = 5,
					get = function() return unpack(alertSettings.nameColor) end,
					set = function(_, r, g, b)
						alertSettings.nameColor = { r, g, b }
						CUI:UpdateKillOnSightAlertColors()
					end,
				},
				positioning = GetPositionWidget(alertSettings.positioning, function()
					CUI:UpdateKillOnSightAlertPosition()
				end, "Position"),
			},
		},
	}
	args.guildSync = {
		type = "group", name = "Guild Sync", section = true, order = 1,
		args = {
			enabled = {
				type = "toggle", name = "Enable Guild Sync", order = 1,
				desc = "Share all personal Kill on Sight entries, author names, and reasons with your current guild. Offline guildmates may retain their last copy after you turn this off.",
				get = function()
					local _, _, enabled = CUI:GetKillOnSightGuildSyncSettings()
					return enabled
				end,
				set = function(_, enabled) CUI:SetKillOnSightGuildSync(enabled) end,
				disabledReason = function()
					return CUI:GetKillOnSightGuildSyncSettings() and "Kill on Sight" or "guild information"
				end,
				disabled = function()
					local guild = CUI:GetKillOnSightGuildSyncSettings()
					return not guild or not CUI.db.profile.killOnSight.active
				end,
			},
			status = {
				type = "description", order = 2,
				getText = function()
					local _, name, _, status = CUI:GetKillOnSightGuildSyncSettings()
					return name and (name .. " · " .. status) or status
				end,
			},
		},
	}
	args.entriesTable = {
		type = "description",
		name = " ",
		dialogControl = "ChanUIKillOnSightTable",
		width = "full",
		order = 4,
	}
	return args
end

local function DefaultPosition(frameAnchor, relY)
	return {
		anchor = "TOP",
		frameAnchor = frameAnchor,
		relX = 0,
		relY = relY,
	}
end

local SetBlacklistEntryDraft

local function GetBlacklistEntryForm(draft)
	local function Field(key, label, order)
		return {
			type = "input", name = label, order = order,
			get = function() return draft[key] or "" end,
			set = function(_, value) draft[key] = value end,
		}
	end
	local feedback = { type = "description", order = 3, name = "", hidden = true }
	local name = Field("name", "Character name", 1)
	name.desc = "Enter Firstname Lastname on WoW: Forever or Charname-Realm on Retail."
	return {
		type = "group",
		name = draft.original and "Edit personal entry" or "Add personal entry",
		section = true, order = 1,
		args = {
			name = name,
			reason = Field("reason", "Reason (optional)", 2),
			error = feedback,
			save = {
				type = "execute", name = "Save entry", order = 4, hideName = true, buttonStyle = "primary",
				func = function()
					local saved, message = CUI:SaveBlacklistEntry(draft.name or "", draft.reason or "", draft.original)
					if saved then
						SetBlacklistEntryDraft({})
					else
						feedback.name, feedback.hidden = message or "Unable to save entry.", nil
					end
				end,
			},
			clear = {
				type = "execute", name = draft.original and "Cancel edit" or "Clear form", order = 5, hideName = true,
				func = function() SetBlacklistEntryDraft({}) end,
			},
		},
	}
end

SetBlacklistEntryDraft = function(draft)
	CUI.configOptions.args.blacklist.args.entryForm = GetBlacklistEntryForm(draft)
end

function CUI:PromptBlacklistEntry(name, realm, original)
	SetBlacklistEntryDraft({ name = self:FormatBlacklistIdentity(name, realm), reason = original and original.reason, original = original })
	self:OpenOptions()
	self:SelectOptionsTab("blacklist", "entries")
	if self.optionsWindow then self.optionsWindow.scroll:SetVerticalScroll(0) end
end

function CUI:RefreshBlacklistOptions(statusOnly)
	local window = self.optionsWindow
	if not window or window.activeTab ~= "blacklist" or not window:IsShown() then return end
	if window.activeSubTab ~= "entries" then
		self:RefreshOptionsWindow()
	elseif not statusOnly and window.refreshBlacklistEntries then
		window.refreshBlacklistEntries()
	end
end

local function GetBlacklistListRows()
	local function Attribution(author, reason)
		author = author:gsub("|", "||")
		if not reason or reason == "" then return author end
		return author .. " · " .. reason:gsub("|", "||")
	end
	local rows = {}
	for index, entry in ipairs(CUI:GetBlacklistEntries()) do
		local details, actions = {}, {}
		local name, realm, personal = entry.name, entry.realm, entry.personal
		if personal then
			details[1] = Attribution("Personal entry", personal.reason)
			actions = {
				{
					label = "Remove", width = 84,
					baseColor = { 0.30, 0.09, 0.12, 1 },
					hoverColor = { 0.48, 0.12, 0.16, 1 },
					onClick = function() CUI:RemoveBlacklistEntry(personal) end,
				},
				{
					label = "Edit", width = 72,
					onClick = function() CUI:PromptBlacklistEntry(name, realm, personal) end,
				},
			}
		end
		for _, contribution in ipairs(entry.contributions) do
			details[#details + 1] = Attribution(contribution.author, contribution.reason)
		end
		rows[index] = {
			text = CUI:FormatBlacklistIdentity(name, realm),
			height = 32,
			details = details,
			actions = actions,
		}
	end
	return rows
end

local function GetBlacklistOptions()
	return {
		monitoring = {
			type = "group", name = "Monitoring", section = true, inline = true, order = 0,
			args = {
				sound = GetAlertSoundOption(function() return CUI.db.profile.blacklist end, 2),
				active = {
					type = "toggle", sidebarOnly = true, name = "Enable Allied-player Blacklist", order = 1,
					desc = "Show chat warnings for listed players in your party or raid and add a character menu action.",
					get = function() return CUI.db.profile.blacklist.active end,
					set = function(_, value)
						CUI.db.profile.blacklist.active = value
						CUI:UpdateBlacklist()
					end,
				},
			},
		},
		entryForm = GetBlacklistEntryForm({}),
		entries = {
			type = "group", name = "Blacklist entries", section = true, order = 2,
			args = {
				rows = { type = "description", order = 1, name = "No blacklist entries.", getListRows = GetBlacklistListRows },
			},
		},
		guildSync = {
			type = "group", name = "Guild Sync", section = true, order = 3,
			args = {
				enabled = {
					type = "toggle", name = "Share with current guild", order = 1,
					desc = "Share all personal blacklist entries, your character name, and reasons with your current guild. Pausing keeps the last received entries available.",
					get = function()
						local _, _, enabled = CUI:GetBlacklistGuildSyncSettings()
						return enabled
					end,
					set = function(_, enabled) CUI:SetBlacklistGuildSync(enabled) end,
					disabledReason = function()
						return CUI:GetBlacklistGuildSyncSettings() and "Blacklist" or "guild information"
					end,
					disabled = function()
						local guild = CUI:GetBlacklistGuildSyncSettings()
						return not guild or not CUI.db.profile.blacklist.active
					end,
				},
				status = {
					type = "description", order = 2,
					getText = function()
						local _, name, _, status = CUI:GetBlacklistGuildSyncSettings()
						return name and (name .. " · " .. status) or status
					end,
				},
				purge = {
					type = "execute", name = "Purge received entries", order = 3, hideName = true,
					disabled = function()
						local guild, _, enabled = CUI:GetBlacklistGuildSyncSettings()
						return not guild or enabled
					end,
					func = function() CUI:PurgeBlacklistGuildContributions() end,
				},
			},
		},
	}
end

local function DefaultKillOnSightAlertPosition()
	local screenHeight = UIParent and UIParent:GetHeight() or 768
	return {
		anchor = "CENTER",
		frameAnchor = "CENTER",
		relX = 0,
		relY = math.floor(screenHeight * 0.25 + 0.5),
	}
end

local function DefaultFont(size)
	return {
		name = "Arial Narrow",
		size = size,
		outline = "THICKOUTLINE",
	}
end

local function DefaultBorder()
	return {
		name = "",
		size = 0,
		inset = 0,
		color = { 0, 0, 0, 1 },
	}
end

local function DefaultBackdrop()
	return {
		color = { 0, 0, 0, 1 },
		texture = "Solid",
	}
end

local defaultOptions = {
	char = { kosGuildCache = {}, kosWithdrawals = {} },
	profile = {
		killOnSight = {
			active = false,
			enabled = false,
			entries = {},
			guildSync = {},
			deathPrompt = false,
			alert = {
				chat = true,
				sound = "",
				labelColor = { 1, 1, 1 },
				nameColor = { 1, 0.15, 0.15 },
				screen = { enabled = true },
				font = DefaultFont(32),
				positioning = DefaultKillOnSightAlertPosition(),
			},
		},
		blacklist = { active = false, sound = "", entries = {}, guildSync = {}, guildCache = {} },
		moveFrames = { enabled = false, entries = {} },
		staticPopup = {
			enabled = false,
			dialogs = { "REPLACE_TRADESKILL_ENCHANT", "CONFIRM_RESET_INSTANCES" },
		},
		gossip = {
			selectForAllNPCs = false,
			instancesOnly = false,
		},
		socials = {
			appearanceSource = "",
			enableFriendlist = false,
			enableGuildlist = false,
			friendlist = {
				sorting = {
					wow_retail = {
						{ column = "realm", direction = "asc" },
						{ column = "level", direction = "desc" },
						{ column = "name", direction = "asc" },
					},
					wow_forever = {
						{ column = "level", direction = "desc" },
						{ column = "name", direction = "asc" },
					},
					wow_classic_mop = {
						{ column = "realm", direction = "asc" },
						{ column = "level", direction = "desc" },
						{ column = "name", direction = "asc" },
					},
					wow_classic_anniversary = {
						{ column = "realm", direction = "asc" },
						{ column = "level", direction = "desc" },
						{ column = "name", direction = "asc" },
					},
					wow_classic_anniversary_tbc = {
						{ column = "realm", direction = "asc" },
						{ column = "level", direction = "desc" },
						{ column = "name", direction = "asc" },
					},
					wow_unknown = {
						{ column = "realm", direction = "asc" },
						{ column = "level", direction = "desc" },
						{ column = "name", direction = "asc" },
					},
				},
				header = {
					positioning = DefaultPosition("TOPRIGHT", 0),
					font = DefaultFont(24),
					border = DefaultBorder(),
					backdrop = DefaultBackdrop(),
				},
				list = {
					font = DefaultFont(12),
					border = DefaultBorder(),
					backdrop = DefaultBackdrop(),
				},
			},
			guildlist = {
				sorting = {
					{ column = "realm", direction = "asc" },
					{ column = "level", direction = "desc" },
					{ column = "name", direction = "asc" },
				},
				header = {
					positioning = DefaultPosition("TOPLEFT", 0),
					font = DefaultFont(24),
					border = DefaultBorder(),
					backdrop = DefaultBackdrop(),
				},
				list = {
					font = DefaultFont(12),
					border = DefaultBorder(),
					backdrop = DefaultBackdrop(),
				},
			},
		},
	},
}

function CUI:InitializeAce()
	self.db = LibStub("AceDB-3.0"):New("ChanUIDB", defaultOptions, true)
	local profiles = LibStub("AceDBOptions-3.0"):GetOptionsTable(self.db, true)

	-- config
	self.configOptions = {
		name = "Chan UI",
		handler = CUI,
		type = "group",
		childGroups = "tab",
		args = {
			killOnSight = {
				type = "group",
				name = "Kill on Sight",
				desc = "Keep a personal list of characters and why they are on it.",
				order = 3,
				args = GetKillOnSightOptions(),
			},
			blacklist = {
				type = "group",
				name = "Allied-player Blacklist",
				order = 4,
				args = GetBlacklistOptions(),
			},
			socials = {
				type = "group",
				name = "Socials",
				order = 1,
				args = GetSocialOptions(),
			},
			tweaks = {
				type = "group",
				name = "Tweaks",
				order = 2,
				args = GetTweaksOptions(),
			},
			profiles = {
				type = "group",
				name = "Profiles",
				handler = profiles.handler,
				order = 5,
				args = profiles.args,
			},
		},
	}
	LibStub("AceConfig-3.0"):RegisterOptionsTable("ChanUI", self.configOptions)
	self:RegisterChatCommand("cui", "SlashCommand")
	self:RegisterChatCommand("chanui", "SlashCommand")

	local dialog = LibStub("AceConfigDialog-3.0")
	local status = dialog:GetStatusTable("ChanUI")
	status.width = status.width or 900
	status.height = status.height or 700

	self.db.RegisterCallback(self, "OnProfileChanged", "ProfileChanged")
	self.db.RegisterCallback(self, "OnProfileCopied", "ProfileChanged")
	self.db.RegisterCallback(self, "OnProfileReset", "ProfileChanged")
end

function CUI:ProfileChanged()
	self:DiscardOptionsInputFocus()
	SetBlacklistEntryDraft({})
	self:ResetFramePlacementEditor()
	StaticPopup_Hide("CHANUI_DISCARD_FRAME_PLACEMENT")
	StaticPopup_Hide("CHANUI_REMOVE_FRAME_PLACEMENT")
	self.staticPopupDialogInput = nil
	self.killOnSightExpandedEntry = nil
	self.killOnSightCharacterName, self.killOnSightCharacterReason = nil, nil
	self.killOnSightGuildName, self.killOnSightGuildReason = nil, nil
	self:DisableFriendlist()
	self:DisableGuildlist()
	self:ResetKillOnSightProfileState()
	self:ApplyCurrentProfile()
	self.configOptions.args.socials.args = GetSocialOptions()
	self.configOptions.args.tweaks.args = GetTweaksOptions()
	RefreshKillOnSightOptions()
end

function CUI:SlashCommand(msg)
	if msg == nil or msg:trim() == "" then
		self:OpenOptions()
	end
end

function CUI:OpenOptions()
	self:CreateOptionsWindow()
end
