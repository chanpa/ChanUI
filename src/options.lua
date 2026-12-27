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
local editors = {}

-- AceConfig reads the replacement schema before releasing its controls.
-- Preserve an uncommitted reason only for the same personal entry.
local function FocusedReason()
	local focus = GetCurrentKeyBoardFocus()
	if not focus then return end
	for editor in pairs(editors) do
		if editor ~= CUI.killOnSightTableWidget and editor.reasonInput == focus then
			return { personal = editor.personal, text = focus:GetText() }
		end
	end
end

local function ResetKillListEditors()
	for editor in pairs(editors) do
		if editor ~= CUI.killOnSightTableWidget then editor:Render() end
	end
end

do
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
				local function Refresh(resizing)
					if editors[self] ~= Refresh then return end
					if UI.DeferListRefresh(frame, Refresh) then return end
					if self:HasActiveEditor() then
						self.refreshAfterEdit = function()
							UI.DeferListRefresh(frame, Refresh, true)
						end
					else
						local height = frame:GetHeight()
						self:Render()
						if not resizing and self.parent and frame:GetHeight() ~= height then self.parent:DoLayout() end
					end
				end
				editors[self] = Refresh
				self:Render()
			end
			widget.OnRelease = function(self)
				editors[self] = nil
				self:ResetRows()
			end
			widget.SetCustomData = function(self, draft)
				if self.personal and self.personal == draft.personal then
					self.reasonInput:SetText(draft.text)
					UI.FocusWhenShown(frame, self.reasonInput)
				end
			end
			widget.SetText = function() end
			widget.SetFontObject = function() end
			widget.SetDisabled = function() end
			widget.OnWidthSet = function(self, width)
				self.frame:SetWidth(width)
				if editors[self] and self.renderWidth ~= width then editors[self](true) end
			end
			widget.HasActiveEditor = function(self)
				return self.committing or (self.reasonInput and self.reasonInput == GetCurrentKeyBoardFocus())
			end
			widget.ResetRows = function(self)
				UI.CancelListRefresh(frame)
				self.binding, self.personal, self.reasonInput = nil, nil, nil
				frame:SetScript("OnShow", nil)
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
				local binding = {}
				self.binding = binding
				local entries = CUI:GetKillOnSightEntries()
				self.renderWidth = self.frame:GetWidth()
				local width = math.max(self.renderWidth, 300)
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
					if self.binding ~= binding then return end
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
					if personal then self.personal, self.reasonInput = personal, detail.input end
					detail.input:SetText(personal and personal.reason or "")
					detail.input:SetScript("OnEnterPressed", detail.input.ClearFocus)
					detail.input:SetScript("OnEditFocusLost", function(input)
						if self.binding ~= binding or (AceGUI.IsReleasing and AceGUI:IsReleasing(self)) then return end
						-- Defer redraw through the same path as an incoming report so a pending click can complete.
						self.committing = true
						CUI:SetKillOnSightEntryReason(personal, input:GetText())
						self.committing = nil
						if self.refreshAfterEdit then
							local refresh = self.refreshAfterEdit
							self.refreshAfterEdit = nil
							refresh()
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

-- SharedMedia's hash values are file paths or IDs. Both renderers need
-- display names, including media registered after ChanUI initialized.
local function MediaChoices(kind)
	return function()
		local choices = {}
		for name in pairs(LSM:HashTable(kind)) do choices[name] = name end
		if kind == "sound" then
			choices.None, choices[""] = nil, "None"
		end
		return choices
	end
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
		values = MediaChoices("border"),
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
				values = MediaChoices("background"),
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

local function GetSocialListOptions(listKey, view, source, label)
	local settings = CUI.db.profile.socials[listKey]
	local function Linked()
		return CUI.db.profile.socials.appearanceSource == source
	end

	local function AppearanceSection(section, name, order)
		local style = settings[section]
		local function Changed(field)
			return function()
				view:RefreshAppearance(section, field)
				CUI:SyncSocialAppearance(listKey, section, field)
			end
		end
		return {
			type = "group",
			name = name,
			section = true,
			order = order,
			inline = true,
			disabled = Linked,
			disabledReason = "Matches " .. label .. " appearance",
			args = {
				font = GetFontWidget(style.font, Changed("font")),
				border = GetBorderWidget(style.border, Changed("border")),
				backdrop = GetTextureWidget(style.backdrop, Changed("backdrop")),
			},
		}
	end

	return {
		positioning = GetPositionWidget(settings.header.positioning, function() view:SetPosition() end, nil, 1),
		header = AppearanceSection("header", "Header settings", 2),
		list = AppearanceSection("list", "List settings", 3),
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
			args = GetSocialListOptions("friendlist", CUI.FriendlistView, "guildlist", "Guildlist"),
		},
		guildlist = {
			type = "group",
			name = "Guildlist",
			order = 6,
			inline = true,
			disabled = function()
				return not CUI.db.profile.socials.enableGuildlist
			end,
			args = GetSocialListOptions("guildlist", CUI.GuildlistView, "friendlist", "Friendlist"),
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
			desc = "Automatically select gossip options only while inside an instance. Enable automatic gossip selection to use this setting.",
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

-- AceDB can reuse a profile table on copy/reset, or return to it after a switch.
CUI.optionsProfileContext = {}

local function NotifyOptionsChanged()
	LibStub("AceConfigRegistry-3.0"):NotifyChange("ChanUI")
	if CUI.RefreshOptionsWindow then CUI:RefreshOptionsWindow() end
end

local function RemoveAction(onClick)
	return {
		label = "Remove", width = 84, onClick = onClick,
		baseColor = { 0.30, 0.09, 0.12, 1 },
		hoverColor = { 0.48, 0.12, 0.16, 1 },
	}
end

local function GetStaticPopupOptions()
	local context, dialogInput = CUI.optionsProfileContext, ""
	local function AddDialog()
		if context ~= CUI.optionsProfileContext or not CUI:AddStaticPopupDialog(dialogInput) then return end
		dialogInput = ""
		NotifyOptionsChanged()
	end
	local function GetItems() return CUI.db.profile.staticPopup.dialogs end
	local function RemoveDialog(index, expected)
		if context ~= CUI.optionsProfileContext or (expected and GetItems()[index] ~= expected) then return end
		table.remove(GetItems(), index)
		NotifyOptionsChanged()
	end
	local function DialogRows()
		local rows = {}
		for index, name in ipairs(GetItems()) do
			rows[index] = {
				text = name, height = 32,
				actions = { RemoveAction(function() RemoveDialog(index, name) end) },
			}
		end
		return rows
	end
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
			desc = "Click Accept only for the dialogs on your list.",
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
			dialogControl = "ChanUIDraftInput",
			type = "input",
			name = "Dialog name",
			desc = "Enter one StaticPopup dialog name, such as CONFIRM_RESET_INSTANCES.",
			width = 0.75,
			order = 2,
			get = function() return dialogInput end,
			set = function(_, value) dialogInput = value end,
			addAction = AddDialog,
		},
		add = {
			type = "execute", dialogControl = "ChanUIListAction", name = "Add",
			order = 3, dialogOnly = true, func = AddDialog,
		},
		dialogList = {
			type = "description", name = "DIALOGS", order = 4, getText = function() return "No dialogs." end,
			getItems = GetItems, removeItem = RemoveDialog, getListRows = DialogRows,
			listHeading = true, width = 0.68,
		},
	}
end

local placementDraft, placementTarget, placementError, placementDirty
local initialPlacementDraft

StaticPopupDialogs.CHANUI_DISCARD_FRAME_PLACEMENT = {
	text = "Discard unsaved frame placement edits?",
	button1 = "Discard",
	button2 = CANCEL,
	OnAccept = function(_, data)
		if data.draft == placementDraft then data.open() end
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
}

StaticPopupDialogs.CHANUI_REMOVE_FRAME_PLACEMENT = {
	text = "Remove the placement for %s?",
	button1 = "Remove",
	button2 = CANCEL,
	OnAccept = function(_, data)
		if data.context ~= CUI.optionsProfileContext or not CUI:RemoveFramePlacement(data) then return end
		if placementTarget and placementTarget.entry == data.entry then CUI:ResetFramePlacementEditor() end
		CUI:RefreshOptionsWindow()
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
}

function CUI:ResetFramePlacementEditor()
	placementDraft, placementTarget, placementError, placementDirty = nil, nil, nil, nil
	initialPlacementDraft = nil
end

local function EditFramePlacement(target)
	if target.context ~= CUI.optionsProfileContext then return end
	local function Open()
		local entry = target.entry
		if not CUI:IsCurrentFramePlacement(target) then return end
		CUI:ResetFramePlacementEditor()
		placementTarget = target
		placementDraft = entry and CopyTable(entry) or {
			name = "", point = "CENTER", relativePoint = "CENTER", x = 0, y = 0, enabled = true,
		}
		placementDraft.kind = placementDraft.destination and "named" or "screen"
		initialPlacementDraft = CopyTable(placementDraft)
		CUI:RefreshOptionsWindow()
	end
	if placementDirty then
		StaticPopup_Show("CHANUI_DISCARD_FRAME_PLACEMENT", nil, nil, { draft = placementDraft, open = Open })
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

local function ConfirmRemoveFramePlacement(target)
	if target.context ~= CUI.optionsProfileContext then return end
	StaticPopup_Show("CHANUI_REMOVE_FRAME_PLACEMENT", target.name, nil, target)
end

function CUI:GetMoveFramesPage()
	local settings, context = self.db.profile.moveFrames, CUI.optionsProfileContext
	local rows = {}
	for name, entry in pairs(settings.entries) do
		local target = { context = context, settings = settings, name = name, entry = entry }
		rows[#rows + 1] = {
			name = name, active = placementTarget and entry == placementTarget.entry,
			getDetail = function()
				return " to " .. (entry.destination or "Screen") .. " · " .. self:GetFramePlacementStatus(name)
			end,
			edit = function() EditFramePlacement(target) end,
			remove = function() ConfirmRemoveFramePlacement(target) end,
		}
	end
	table.sort(rows, function(a, b) return a.name < b.name end)
	local saved = {
		add = { type = "execute", name = "Add frame", order = 1, hideName = true, buttonInset = 0, buttonStyle = "primary",
			func = function() EditFramePlacement({ context = context, settings = settings }) end },
		rows = { type = "description", order = 2, framePlacementRows = rows },
	}
	if #rows == 0 then
		saved.hint = { type = "description", name = "Use /fstack in WoW to find frame names.", order = 3 }
	end
	if not placementDraft then return saved end
	local draft, target = placementDraft, placementTarget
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
				if draft ~= placementDraft then return end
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
			if draft ~= placementDraft then return end
			local entry, problem = CUI:SaveFramePlacement(target, draft)
			placementError = problem
			if not entry then return end
			placementDirty = nil
			EditFramePlacement({ context = context, settings = settings, name = entry.name, entry = entry })
		end },
		cancel = { type = "execute", name = CancelLabel(), order = 11, hideName = true,
			bindButton = function(button) cancelButton = button end,
			func = function() if draft == placementDraft then CUI:ResetFramePlacementEditor() end end },
	}
	if draft.kind == "named" then editor.destination = Field("destination", "Destination frame name", 4, "input") end
	if placementError then editor.error = { type = "description", order = 9.5, name = placementError } end
	if target.name then
		editor.remove = { type = "execute", name = "Remove", order = 12, hideName = true, func = function()
			ConfirmRemoveFramePlacement(target)
		end }
	end
	return saved, editor
end

local function GetTweaksOptions()
	return {
		moveFrames = { type = "group", name = "Move Frames", inline = true, order = 3, args = GetMoveFramesOptions() },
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

local function GetAlertSoundOption(getSettings, order)
	return {
		type = "select",
		name = "Alert sound",
		desc = "Choose a SharedMedia sound, or None to disable sound alerts.",
		width = "full",
		itemControl = "DDI-Sound",
		values = MediaChoices("sound"),
		order = order,
		get = function() return getSettings().sound end,
		set = function(_, value) getSettings().sound = value end,
	}
end

local function GetGuildSyncOptions(config)
	-- Keep the same decision while only the roster status changes.
	local function ReadView(previous)
		local guild, name, enabled, status = config.read(CUI)
		local profile, active = CUI.optionsProfileContext, CUI.db.profile[config.feature].active
		local view = previous
		if not view or view.profile ~= profile or view.guild ~= guild or view.enabled ~= enabled or view.active ~= active then
			view = { profile = profile, guild = guild, enabled = enabled, active = active }
		end
		local text = name and (name .. " · " .. status) or status
		local changed = view.status ~= text
		view.status = text
		return view, changed
	end
	local function View(info)
		if not info then return ReadView() end
		if not info.view then info.view = ReadView() end
		return info.view
	end
	local args = {
		enabled = {
			type = "toggle", name = config.label, desc = config.desc, order = 1,
			get = function(info) return View(info).enabled end,
			set = function(info, enabled)
				config.set(CUI, enabled, View(info))
				CUI:RefreshGuildSyncDisplays()
			end,
			disabledReason = function(info) return View(info).guild and config.master or "guild information" end,
			disabled = function(info)
				local view = View(info)
				return not view.guild or not view.active
			end,
		},
		status = {
			type = "description", order = 2,
			getText = function(info) return View(info).status end,
		},
	}
	if config.purge then
		args.purge = {
			type = "execute", name = "Purge received entries", order = 3, hideName = true,
			disabled = function(info)
				local view = View(info)
				return not view.guild or view.enabled
			end,
			func = function(info)
				config.purge(CUI, View(info))
				CUI:RefreshGuildSyncDisplays()
			end,
		}
	end
	return {
		type = "group", name = "Guild Sync", section = true, order = config.order,
		getView = ReadView, guildChanged = config.guildChanged, args = args,
	}
end

local function BindDialogButton(widget, event, getBinding)
	local frame = widget.frame
	UI.BindGesture(frame, event, getBinding, frame:GetScript(event), frame:GetScript("OnMouseDown"))
end

-- AceConfig asks for the new options before releasing the old controls.
-- Carry only the focused field through that refresh, keyed by its schema
-- entry and Profile. Neither text nor focus belongs to the pooled widget.
local dialogInputs = {}
local function DialogInputBinding(option)
	local binding = { source = option, context = CUI.optionsProfileContext }
	local focus = GetCurrentKeyBoardFocus()
	local previous = dialogInputs[focus]
	if previous and previous.source == option and previous.context == binding.context then
		local text = focus:GetText()
		if not issecretvalue or not issecretvalue(text) then binding.text = text end
	end
	return binding
end

local function BindDialogInput(widget)
	local box, release = widget.editbox, widget.OnRelease
	function widget:SetCustomData(binding)
		dialogInputs[box] = binding
		if not self.disabled and binding.text and binding.context == CUI.optionsProfileContext then
			box:SetText(binding.text)
			UI.FocusWhenShown(self.frame, box)
			binding.text = nil
		end
	end
	function widget:OnRelease()
		dialogInputs[box] = nil
		self.frame:SetScript("OnShow", nil)
		box:ClearFocus()
		if release then release(self) end
	end
end

-- Use ChanUI's own pools so no other addon's controls inherit our scripts.
local function RegisterDialogControl(kind)
	local widgetType = "ChanUI" .. kind
	if not AceGUI:GetWidgetVersion(widgetType) then
		AceGUI:RegisterWidgetType(widgetType, function()
			local widget = AceGUI:Create(kind)
			widget.type = widgetType
			local function Binding()
				return widget:GetUserData("option")
			end
			if kind == "Slider" then
				BindDialogInput(widget)
				-- AceGUI updates the bounded thumb, then submits the typed value.
				-- End the draft before its synchronous dialog rebuild.
				local enter = widget.editbox:GetScript("OnEnterPressed")
				widget.editbox:SetScript("OnEnterPressed", function(box, ...)
					box:ClearFocus()
					enter(box, ...)
				end)
				local slider = widget.slider
				UI.BindSlider(slider, Binding, slider:GetScript("OnValueChanged"), slider:GetScript("OnMouseUp"),
					function() widget:SetValue(widget:GetValue()) end)
			elseif kind == "EditBox" then
				BindDialogInput(widget)
				local button = widget.button
				UI.BindGesture(button, "OnClick", Binding, button:GetScript("OnClick"))
			elseif kind == "ColorPicker" then
				UI.BindGesture(widget.frame, "OnClick", Binding, function(button)
					if widget.disabled then return end
					ColorPickerFrame:Hide()
					ColorPickerFrame:SetFrameStrata("FULLSCREEN_DIALOG")
					ColorPickerFrame:SetFrameLevel(button:GetFrameLevel() + 10)
					ColorPickerFrame:SetClampedToScreen(true)
					UI.OpenColorPicker(button, widget.HasAlpha, function(...)
						widget:SetColor(...)
						widget:Fire(ColorPickerFrame:IsVisible() and "OnValueChanged" or "OnValueConfirmed", ...)
					end, widget.r, widget.g, widget.b, widget.a)
					AceGUI:ClearFocus()
				end)
				function widget:OnRelease() self.frame.colorBinding = nil end
			else
				BindDialogButton(widget, kind == "CheckBox" and "OnMouseUp" or "OnClick", Binding)
			end
			return widget
		end, 1)
	end
	return widgetType
end
local DIALOG_CONTROLS = {
	toggle = RegisterDialogControl("CheckBox"),
	execute = RegisterDialogControl("Button"),
	range = RegisterDialogControl("Slider"),
	input = RegisterDialogControl("EditBox"),
	color = RegisterDialogControl("ColorPicker"),
}

-- Keep these controls in a separate AceGUI pool. A guild event can refresh
-- them in place without releasing the other controls or their focused drafts.
local function RegisterGuildSyncWidget(kind)
	local widgetType = "ChanUIGuildSync" .. kind
	if not AceGUI:GetWidgetVersion(widgetType) then
		AceGUI:RegisterWidgetType(widgetType, function()
			local widget = AceGUI:Create(kind)
			widget.type = widgetType
			-- AceGUI toggles on mouse-up and activates a button on click. Only
			-- forward the gesture if the original decision is still on screen.
			if kind ~= "Label" then
				local action = kind == "CheckBox" and "OnMouseUp" or "OnClick"
				BindDialogButton(widget, action, function()
					return widget.info and widget.info.view
				end)
			end
			function widget:SetCustomData(info)
				local first = not next(info.widgets)
				self.info = info
				info.widgets[self] = true
				if first then
					-- Tab selection can reuse an earlier options table.
					info.refresh(true)
					CUI:SetGuildSyncObserver(info, info.refresh)
				end
			end
			function widget:OnRelease()
				local info = self.info
				if not info then return end
				self.info = nil
				info.widgets[self] = nil
				if not next(info.widgets) then CUI:SetGuildSyncObserver(info, nil) end
			end
			return widget
		end, 1)
	end
	return widgetType
end

local SYNC_TOGGLE = RegisterGuildSyncWidget("CheckBox")
local SYNC_STATUS = RegisterGuildSyncWidget("Label")
local SYNC_PURGE = RegisterGuildSyncWidget("Button")

local function AceGuildSyncOptions(group)
	-- AceConfig projects every tab, including hidden ones. Read the guild
	-- only on first display and never invent a view for an unread action.
	local info = { widgets = {} }
	function info.refresh(binding)
		local view, changed = group.getView(info.view)
		if not changed then return end
		local previous = info.view
		info.view = view
		-- AceConfig also shows retained reports while the list's master is off.
		if not binding and previous and previous.guild ~= view.guild and group.guildChanged then group.guildChanged() end
		local resize
		for widget in pairs(info.widgets) do
			local height = widget.frame:GetHeight()
			local option = widget:GetUserData("option")
			if option.type == "description" then
				widget:SetText(option.name())
			else
				if option.type == "toggle" then
					widget:SetValue(option.get())
					widget:SetDescription(option.desc())
				end
				widget:SetDisabled(option.disabled())
			end
			if widget.frame:GetHeight() ~= height and widget.parent then
				-- Lay out the inline group and the following sections in its scroll frame.
				resize = widget.parent.parent or widget.parent
			end
		end
		if resize and not binding then resize:DoLayout() end
	end
	local enabled, status, purge = group.args.enabled, group.args.status, group.args.purge
	local args = {
		enabled = {
			type = enabled.type, name = enabled.name, order = enabled.order, width = "full", descStyle = "inline",
			dialogControl = SYNC_TOGGLE, arg = info,
			desc = function()
				if enabled.disabled(info) then return enabled.desc .. "\nRequires " .. enabled.disabledReason(info) end
				return enabled.desc
			end,
			get = function() return enabled.get(info) end,
			set = function(_, value) if info.view then enabled.set(info, value) end end,
			disabled = function() return enabled.disabled(info) end,
		},
		status = {
			type = status.type, order = status.order, dialogControl = SYNC_STATUS, arg = info,
			name = function() return status.getText(info) end,
		},
	}
	if purge then
		args.purge = {
			type = purge.type, name = purge.name, order = purge.order, width = "double",
			dialogControl = SYNC_PURGE, arg = info,
			disabled = function() return purge.disabled(info) end,
			func = function() if info.view then purge.func(info) end end,
		}
	end
	return { type = group.type, name = group.name, order = group.order, inline = true, args = args }
end

local function GetKillOnSightOptions()
	local context = CUI.optionsProfileContext
	local alertSettings = CUI.db.profile.killOnSight.alert
	local function EntryForm(kind, label, order)
		local name, reason = "", nil
		local function AddEntry()
			if context ~= CUI.optionsProfileContext then return end
			local entryName = name
			if kind == "character" then
				entryName = name:gsub("^[^-]+", function(characterName)
					return (characterName:gsub("%f[^%s%z][a-z]", string.upper))
				end)
			end
			if CUI:AddKillOnSightEntry(entryName, kind, reason) then
				name, reason = "", nil
				NotifyOptionsChanged()
			end
		end
		return {
			type = "group",
			name = "Add " .. label,
			section = true,
			order = order,
			args = {
				name = {
					type = "input", dialogControl = "ChanUIDraftInput", name = label .. " name",
					desc = "Name of the " .. kind .. " to add.", order = 1,
					get = function() return name end,
					set = function(_, value) name = value end,
				},
				reason = {
					type = "input", dialogControl = "ChanUIDraftInput", name = "Reason",
					desc = "Why this " .. kind .. " is on your list.", order = 2,
					get = function() return reason or "" end,
					set = function(_, value) reason = value end,
				},
				add = {
					type = "execute", dialogControl = "ChanUIListAction", name = "Add " .. label,
					order = 3, hideName = true, buttonStyle = "primary",
					func = AddEntry,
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
					desc = "Turn off to hide enemy menu actions and pause nearby alerts, death prompts and Guild Sync.",
					order = 1,
					get = function() return CUI.db.profile.killOnSight.active end,
					set = function(_, value)
						CUI.db.profile.killOnSight.active = value
						CUI:UpdateKillOnSight()
					end,
				},
				enabled = {
					type = "toggle",
					name = "Alert for nearby list matches",
					desc = "Checks opposing player nameplates, your target, focus, and mouseover. Names hidden by the game are skipped. Enable Kill on Sight to use this setting.",
					order = 2,
					disabled = function() return not CUI.db.profile.killOnSight.active end,
					disabledReason = "Kill on Sight",
					get = function() return CUI.db.profile.killOnSight.enabled end,
					set = function(_, value)
						CUI.db.profile.killOnSight.enabled = value
						CUI:UpdateKillOnSight()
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
						CUI:UpdateKillOnSight()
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
					set = function(_, value)
						alertSettings.screen.enabled = value
						CUI:UpdateKillOnSightAlert()
					end,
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
	args.guildSync = GetGuildSyncOptions({
		order = 1, master = "Kill on Sight", feature = "killOnSight", label = "Enable Guild Sync",
		desc = "Share all personal Kill on Sight entries, author names, and reasons with your current guild. Offline guildmates may retain their last copy after you turn this off.",
		read = CUI.GetKillOnSightGuildSyncSettings, set = CUI.SetKillOnSightGuildSync,
	})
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
	local form
	local function IsCurrent()
		return CUI.configOptions.args.blacklist.args.entryForm == form
	end
	local function Field(key, label, order)
		return {
			type = "input", dialogControl = "ChanUIDraftInput", name = label, order = order,
			get = function() return draft[key] or "" end,
			set = function(_, value) draft[key] = value end,
		}
	end
	local feedback = { type = "description", order = 3, name = "", hidden = true }
	local name = Field("name", "Character name", 1)
	name.desc = "Enter Firstname Lastname on WoW: Forever or Charname-Realm on Retail."
	form = {
		type = "group",
		name = draft.original and "Edit personal entry" or "Add personal entry",
		section = true, order = 1,
		args = {
			name = name,
			reason = Field("reason", "Reason (optional)", 2),
			error = feedback,
			save = {
				type = "execute", dialogControl = "ChanUIListAction", name = "Save entry",
				order = 4, hideName = true, buttonStyle = "primary",
				func = function()
					if not IsCurrent() then return end
					local saved, message = CUI:SaveBlacklistEntry(draft.name or "", draft.reason or "", draft.original)
					if saved then
						SetBlacklistEntryDraft({})
					else
						feedback.name, feedback.hidden = message or "Unable to save entry.", nil
					end
					NotifyOptionsChanged()
				end,
			},
			clear = {
				type = "execute", dialogControl = "ChanUIListAction", name = draft.original and "Cancel edit" or "Clear form",
				order = 5, hideName = true,
				func = function()
					if not IsCurrent() then return end
					SetBlacklistEntryDraft({})
					NotifyOptionsChanged()
				end,
			},
		},
	}
	return form
end

SetBlacklistEntryDraft = function(draft)
	CUI.configOptions.args.blacklist.args.entryForm = GetBlacklistEntryForm(draft)
end

local function EditBlacklistEntry(name, realm, original)
	SetBlacklistEntryDraft({
		name = CUI:FormatBlacklistIdentity(name, realm), reason = original and original.reason, original = original,
	})
	local window = CUI.optionsWindow
	if window and window.activeTab == "blacklist" and window.activeSubTab == "entries" then
		window.scroll:SetVerticalScroll(0)
	end
	LibStub("AceConfigDialog-3.0"):GetStatusTable("ChanUI", { "blacklist" }).scroll = nil
	NotifyOptionsChanged()
end

function CUI:PromptBlacklistEntry(name, realm, original)
	EditBlacklistEntry(name, realm, original)
	self:OpenOptions()
	self:SelectOptionsTab("blacklist", "entries")
end

local function GetBlacklistListRows()
	local context = CUI.optionsProfileContext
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
				RemoveAction(function()
					if context == CUI.optionsProfileContext then CUI:RemoveBlacklistEntry(personal) end
				end),
				{
					label = "Edit", width = 72,
					onClick = function()
						if context == CUI.optionsProfileContext then EditBlacklistEntry(name, realm, personal) end
					end,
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
				rows = {
					type = "description", order = 1, name = "Blacklist entries", getListRows = GetBlacklistListRows,
					getText = function() return "No blacklist entries." end,
				},
			},
		},
		guildSync = GetGuildSyncOptions({
			order = 3, master = "Blacklist", feature = "blacklist", label = "Share with current guild",
			desc = "Share all personal blacklist entries, your character name, and reasons with your current guild. Pausing keeps the last received entries available.",
			read = CUI.GetBlacklistGuildSyncSettings, set = CUI.SetBlacklistGuildSync,
			purge = CUI.PurgeBlacklistGuildContributions,
			guildChanged = function() UI.RefreshListRows(GetBlacklistListRows) end,
		}),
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

local function DefaultSocialSort(includeRealm)
	local sorting = {
		{ column = "level", direction = "desc" },
		{ column = "name", direction = "asc" },
	}
	if includeRealm then table.insert(sorting, 1, { column = "realm", direction = "asc" }) end
	return sorting
end

local function DefaultFriendSorts()
	return {
		wow_retail = DefaultSocialSort(true),
		wow_forever = DefaultSocialSort(false),
		wow_classic_mop = DefaultSocialSort(true),
		wow_classic_anniversary = DefaultSocialSort(true),
		wow_classic_anniversary_tbc = DefaultSocialSort(true),
		wow_unknown = DefaultSocialSort(true),
	}
end

-- AceDB fills missing numeric defaults on every switch and copy. Seed complete
-- lists only on creation and reset so an empty selection survives logout.
local function InitializeProfileLists(profile)
	profile.staticPopup = profile.staticPopup or {}
	profile.staticPopup.dialogs = { "REPLACE_TRADESKILL_ENCHANT", "CONFIRM_RESET_INSTANCES" }

	profile.socials = profile.socials or {}
	local socials = profile.socials
	socials.guildlist = socials.guildlist or {}
	socials.friendlist = socials.friendlist or {}
	socials.guildlist.sorting = DefaultSocialSort(true)
	socials.friendlist.sorting = DefaultFriendSorts()
end

function CUI:NormalizeSocialSorting()
	local socials = self.db.profile.socials
	socials.guildlist.sorting = self:RecoverSocialSort(socials.guildlist.sorting, DefaultSocialSort(true))
	local games = DefaultFriendSorts()
	if type(socials.friendlist.sorting) == "table" then
		for client, saved in pairs(socials.friendlist.sorting) do
			games[client] = self:RecoverSocialSort(saved, games[client])
		end
	end
	socials.friendlist.sorting = games
end

local defaultOptions = {
	global = { guildSync = { killOnSight = {}, blacklist = {} } },
	char = { kosGuildCache = {}, kosWithdrawals = {} },
	profile = {
		killOnSight = {
			active = false,
			enabled = false,
			entries = {},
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
		blacklist = { active = false, sound = "", entries = {}, guildCache = {} },
		moveFrames = { enabled = false, entries = {} },
		staticPopup = { enabled = false },
		gossip = {
			selectForAllNPCs = false,
			instancesOnly = false,
		},
		socials = {
			appearanceSource = "",
			enableFriendlist = false,
			enableGuildlist = false,
			friendlist = {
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

local function BuildProfileOptions(profiles)
	return {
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
		profiles = profiles,
	}
end

-- AceConfig validates every field, including hidden groups. Project only the
-- settings it can render and keep the live bindings from the current Profile.
local WINDOW_FIELDS = {
	section = true, sidebarOnly = true, hideName = true, disabledReason = true,
	buttonStyle = true, dialogOnly = true, addAction = true,
}

local function AceOption(option, parentDisabled)
	if option.getView then return AceGuildSyncOptions(option) end
	if option.standaloneOnly then return end
	if option.getListRows then
		return {
			type = "description", name = option.name, order = option.order, width = "full",
			dialogControl = "ChanUIListRows", arg = { getRows = option.getListRows, empty = option.getText() },
		}
	end
	local result = {}
	local disabled = option.disabled
	-- AceConfig uses the nearest disabled condition. ChanUI also disables
	-- nested appearance sections when the parent list is turned off.
	if parentDisabled and disabled ~= nil then
		local own = disabled
		disabled = function(info)
			return parentDisabled == true or (type(parentDisabled) == "function" and parentDisabled(info))
				or own == true or (type(own) == "function" and own(info))
		end
	end
	for key, value in pairs(option) do
		if key == "args" then
			result.args = {}
			for name, child in pairs(value) do result.args[name] = AceOption(child, disabled or parentDisabled) end
		elseif not WINDOW_FIELDS[key] then
			result[key] = value
		end
	end
	result.disabled = disabled
	if not option.dialogControl and not option.multiline then
		result.dialogControl = DIALOG_CONTROLS[option.type]
		if (option.type == "input" or option.type == "range") and not option.arg then
			result.arg = DialogInputBinding(option)
		end
	end
	if type(option.set) == "function" then
		local context = CUI.optionsProfileContext
		result.set = function(info, ...)
			if context ~= CUI.optionsProfileContext then return end
			option.set(info, ...)
			if CUI.optionsWindow and option.dialogControl ~= "ChanUIDraftInput" then
				CUI:RefreshOptionsSection(info and info[1], option.sidebarOnly)
			end
		end
	end
	if option.dialogControl == "ChanUIDraftInput" then result.arg = UI.DraftBinding(option.set, result.set) end
	if option.dialogControl == "ChanUIKillOnSightTable" then result.arg = FocusedReason() end
	if option == CUI.configOptions.args.profiles and result.args then
		-- AceDBOptions shares its original args across addons. Override only
		-- this projection, before AceConfig can confirm a deletion by name.
		local context, delete = CUI.optionsProfileContext, result.args.delete
		delete.confirm, delete.confirmText = nil, nil
		delete.set = function(_, name) CUI:ConfirmProfileAction("CHANUI_DELETE_PROFILE", name, context) end
		result.args.reset.func = function()
			CUI:ConfirmProfileAction("CHANUI_RESET_PROFILE", CUI.db:GetCurrentProfile(), context)
		end
		for _, name in ipairs({ "new", "choose", "copyfrom" }) do
			local control = result.args[name]
			local method = result.handler[control.set]
			control.set = function(info, value)
				if context == CUI.optionsProfileContext then method(result.handler, info, value) end
			end
		end
	end
	-- Keep the complete tab in AceConfigDialog's scroll frame. Mixing inline
	-- controls and tree nodes leaves the inline controls above that frame.
	if option.section then result.inline = true end
	if result.type == "description" and result.name == "" and result.desc then result.name = result.desc end
	return result
end

function CUI:InitializeAce()
	self.db = LibStub("AceDB-3.0"):New("ChanUIDB", defaultOptions, true)
	self.db.RegisterCallback(self, "OnNewProfile", function(_, db)
		InitializeProfileLists(db.profile)
	end)
	local profiles = LibStub("AceDBOptions-3.0"):GetOptionsTable(self.db, true)

	-- config
	self.configOptions = {
		name = "Chan UI",
		handler = CUI,
		type = "group",
		childGroups = "tab",
		args = BuildProfileOptions({
			type = "group",
			name = "Profiles",
			handler = profiles.handler,
			order = 5,
			args = profiles.args,
		}),
	}
	LibStub("AceConfig-3.0"):RegisterOptionsTable("ChanUI", function()
		return AceOption(self.configOptions)
	end)
	self:RegisterChatCommand("cui", "SlashCommand")
	self:RegisterChatCommand("chanui", "SlashCommand")

	local dialog = LibStub("AceConfigDialog-3.0")
	local status = dialog:GetStatusTable("ChanUI")
	status.width = status.width or 900
	status.height = status.height or 700

	self.db.RegisterCallback(self, "OnProfileChanged", "ProfileChanged")
	self.db.RegisterCallback(self, "OnProfileCopied", "ProfileChanged")
	self.db.RegisterCallback(self, "OnProfileReset", "ProfileChanged")
	self.db.RegisterCallback(self, "OnProfileDeleted", function(_, _, name)
		self:ClearGuildSyncConsent(name)
		LibStub("AceConfigRegistry-3.0"):NotifyChange("ChanUI")
		if self.optionsWindow then self:RefreshOptionsSection("profiles") end
	end)
end

-- A switch, copy or active reset replaces the context. Resetting an inactive
-- Profile replaces just its saved table, even though its name stays the same.
local function IsCurrentProfileTarget(target)
	return target.context == CUI.optionsProfileContext and type(target.profile) == "table"
		and CUI.db.profiles[target.name] == target.profile
end

function CUI:ConfirmProfileAction(dialog, name, context)
	local target = { name = name, profile = self.db.profiles[name], context = context }
	if IsCurrentProfileTarget(target) then StaticPopup_Show(dialog, name, nil, target) end
end

local function ResetProfile(_, target)
	if not IsCurrentProfileTarget(target) then return end
	local db, name = CUI.db, target.name
	if name == db:GetCurrentProfile() then
		db:ResetProfile()
	else
		-- AceDB only resets the current Profile. Leave all character selections
		-- intact and let AceDB supply its defaults on the next activation.
		local profile = {}
		InitializeProfileLists(profile)
		CUI:ClearGuildSyncConsent(name)
		db.profiles[name] = profile
		if CUI.optionsWindow then CUI:RefreshOptionsSection("profiles") end
	end
end

StaticPopupDialogs.CHANUI_RESET_PROFILE = {
	text = "Reset profile %s to its defaults?", button1 = ACCEPT, button2 = CANCEL,
	whileDead = true, hideOnEscape = true, timeout = 0,
	OnAccept = ResetProfile,
}

StaticPopupDialogs.CHANUI_DELETE_PROFILE = {
	text = "Delete profile %s?", button1 = ACCEPT, button2 = CANCEL,
	whileDead = true, hideOnEscape = true, timeout = 0,
	OnAccept = function(_, target)
		if not IsCurrentProfileTarget(target) or target.name == CUI.db:GetCurrentProfile() then return end
		CUI.db:DeleteProfile(target.name) -- OnProfileDeleted refreshes both views.
	end,
}

function CUI:ProfileChanged(event)
	if event == "OnProfileCopied" or event == "OnProfileReset" then
		-- OnProfileCopied supplies the source name. Revoke the active destination.
		self:ClearGuildSyncConsent(self.db:GetCurrentProfile())
	end
	if event == "OnProfileReset" then InitializeProfileLists(self.db.profile) end
	self:DiscardOptionsInputFocus()
	CUI.optionsProfileContext = {}
	self:ResetFramePlacementEditor()
	StaticPopup_Hide("CHANUI_DISCARD_FRAME_PLACEMENT")
	StaticPopup_Hide("CHANUI_REMOVE_FRAME_PLACEMENT")
	StaticPopup_Hide("CHANUI_RESET_PROFILE")
	StaticPopup_Hide("CHANUI_DELETE_PROFILE")
	self.profileNameInput = nil
	self.killOnSightExpandedEntry = nil
	self:DisableFriendlist()
	self:DisableGuildlist()
	self:ApplyCurrentProfile()
	ResetKillListEditors()
	self.configOptions.args = BuildProfileOptions(self.configOptions.args.profiles)
	NotifyOptionsChanged()
end

function CUI:SlashCommand(msg)
	if msg == nil or msg:trim() == "" then
		self:OpenOptions()
	end
end

function CUI:OpenOptions()
	self:CreateOptionsWindow()
end
