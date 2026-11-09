local CUI = CUI
local LSM = LibStub("LibSharedMedia-3.0")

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
			return unpack(dbentry.color)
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
					return unpack(dbentry.color)
				end,
				set = function(_, r, g, b, a)
					dbentry.color = { r, g, b, a }
					updater()
				end,
			},
		},
	}
end

local function GetPositionWidget(dbentry, updater, name)
	return {
		type = "group",
		name = name or "Positioning",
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

local function GetTweakOptions()
	local options = {
		hideExpansionSummaryButton = {
			type = "toggle",
			name = "Hide Expansion Summary",
			desc = "Hides the Expansion Summary Button from the minimap",
			get = function()
				return CUI.db.profile.tweaks.hideExpansionSummaryButton
			end,
			set = function(_, value)
				CUI.db.profile.tweaks.hideExpansionSummaryButton = value
				if value then
					ExpansionLandingPageMinimapButton:Hide()
				else
					ExpansionLandingPageMinimapButton:Show()
				end
			end,
		},
		housingControlsFrame = {
			type = "group",
			name = "Housing Control Frame",
			args = {
				enable = {
					type = "toggle",
					name = "Move Housing Control Frame",
					desc = "Enable respositioning of the Housing Control Frame",
					get = function()
						return CUI.db.profile.tweaks.housingControlsFrame.enable
					end,
					set = function(_, value)
						if value then
							CUI.db.profile.tweaks.housingControlsFrame.enable = value
							CUI:MoveHousingControlsFrame()
						else
							CUI.db.profile.tweaks.housingControlsFrame.positioning.frameAnchor = "TOP"
							CUI.db.profile.tweaks.housingControlsFrame.positioning.anchor = "TOP"
							CUI.db.profile.tweaks.housingControlsFrame.positioning.relX = 0
							CUI.db.profile.tweaks.housingControlsFrame.positioning.relY = -30
							CUI:MoveHousingControlsFrame()
							CUI.db.profile.tweaks.housingControlsFrame.enable = value
						end
					end,
				},
				positioning = GetPositionWidget(
					CUI.db.profile.tweaks.housingControlsFrame.positioning,
					CUI.MoveHousingControlsFrame
				),
			},
		},
		topCenterWidget = {
			type = "group",
			name = "Top Center Widget",
			args = {
				enable = {
					type = "toggle",
					name = "Move Top Center Widget",
					desc = "Enable respositioning of the Top Center Widget",
					get = function()
						return CUI.db.profile.tweaks.topCenterWidget.enable
					end,
					set = function(_, value)
						if value then
							CUI.db.profile.tweaks.topCenterWidget.enable = value
							CUI:MoveTopCenterWidget()
						else
							CUI.db.profile.tweaks.topCenterWidget.positioning.frameAnchor = "TOP"
							CUI.db.profile.tweaks.topCenterWidget.positioning.anchor = "TOP"
							CUI.db.profile.tweaks.topCenterWidget.positioning.relX = 0
							CUI.db.profile.tweaks.topCenterWidget.positioning.relY = -30
							CUI:MoveTopCenterWidget()
							CUI.db.profile.tweaks.topCenterWidget.enable = value
						end
					end,
				},
				positioning = GetPositionWidget(
					CUI.db.profile.tweaks.topCenterWidget.positioning,
					CUI.MoveTopCenterWidget
				),
			},
		},
	}

	options.housingControlsFrame.args.positioning.disabled = function()
		return not CUI.db.profile.tweaks.housingControlsFrame.enable
	end
	options.topCenterWidget.args.positioning.disabled = function()
		return not CUI.db.profile.tweaks.topCenterWidget.enable
	end

	return options
end

local function GetGuildlistOptions()
	return {
		header = {
			type = "group",
			name = "Header settings",
			args = {
				font = GetFontWidget(CUI.db.profile.socials.guildlist.header.font, function()
					CUI:SetGuildiesFont()
					CUI:SetGuildiesText()
				end),
				border = GetBorderWidget(CUI.db.profile.socials.guildlist.header.border, function()
					CUI:SetGuildiesRootStyle()
					CUI:SetGuildiesText()
				end),
				backdrop = GetTextureWidget(CUI.db.profile.socials.guildlist.header.backdrop, CUI.SetGuildiesRootStyle),
				positioning = GetPositionWidget(
					CUI.db.profile.socials.guildlist.header.positioning,
					CUI.SetGuildiesRootPosition
				),
			},
		},
		list = {
			type = "group",
			name = "List settings",
			args = {
				font = GetFontWidget(CUI.db.profile.socials.guildlist.list.font, CUI.SetGuildlistFont),
				border = GetBorderWidget(CUI.db.profile.socials.guildlist.list.border, function()
					CUI:SetGuildiesRootStyle()
					CUI:SetGuildiesText()
				end),
				backdrop = GetTextureWidget(CUI.db.profile.socials.guildlist.list.backdrop, CUI.SetGuildiesRootStyle),
			},
		},
	}
end

local function GetFriendlistOptions()
	return {
		header = {
			type = "group",
			name = "Header settings",
			args = {
				font = GetFontWidget(CUI.db.profile.socials.friendlist.header.font, function()
					CUI:SetFriendsFont()
					CUI:SetFriendsText()
				end),
				border = GetBorderWidget(CUI.db.profile.socials.friendlist.header.border, function()
					CUI:SetFriendsRootStyle()
					CUI:SetFriendsText()
				end),
				backdrop = GetTextureWidget(CUI.db.profile.socials.friendlist.header.backdrop, CUI.SetFriendsRootStyle),
				positioning = GetPositionWidget(
					CUI.db.profile.socials.friendlist.header.positioning,
					CUI.SetFriendsRootPosition
				),
			},
		},
		list = {
			type = "group",
			name = "List settings",
			args = {
				font = GetFontWidget(CUI.db.profile.socials.friendlist.list.font, CUI.SetFriendlistFont),
				border = GetBorderWidget(CUI.db.profile.socials.friendlist.list.border, function()
					CUI:SetFriendsRootStyle()
					CUI:SetFriendsText()
				end),
				backdrop = GetTextureWidget(CUI.db.profile.socials.friendlist.list.backdrop, CUI.SetFriendsRootStyle),
			},
		},
	}
end

local function GetSocialOptions()
	return {
		enableFriendlist = {
			type = "toggle",
			name = "Enable  Friendlist",
			get = function()
				return CUI.db.profile.socials.enableFriendlist
			end,
			set = function(_, value)
				CUI.db.profile.socials.enableFriendlist = value
				if value then
					CUI:ShowFriends()
				else
					CUI:HideFriends()
				end
			end,
		},
		enableGuildlist = {
			type = "toggle",
			name = "Enable  Guildlist",
			get = function()
				return CUI.db.profile.socials.enableGuildlist
			end,
			set = function(_, value)
				CUI.db.profile.socials.enableGuildlist = value
			end,
		},
		friendlist = {
			type = "group",
			name = "Friendlist",
			childGroups = "tab",
			disabled = function()
				return not CUI.db.profile.socials.enableFriendlist
			end,
			args = GetFriendlistOptions(),
		},
		guildlist = {
			type = "group",
			name = "Guildlist",
			childGroups = "tab",
			disabled = function()
				return not CUI.db.profile.socials.enableGuildlist
			end,
			args = GetGuildlistOptions(),
		},
	}
end

local function DefaultPosition(frameAnchor, relY)
	return {
		anchor = "TOP",
		frameAnchor = frameAnchor,
		relX = 0,
		relY = relY,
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
	profile = {
		tweaks = {
			hideExpansionSummaryButton = false,
			housingControlsFrame = {
				enable = false,
				positioning = DefaultPosition("TOP", -30),
			},
			topCenterWidget = {
				enable = false,
				positioning = DefaultPosition("TOP", -30),
			},
		},
		socials = {
			enableFriendlist = true,
			enableGuildlist = true,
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

	-- config
	LibStub("AceConfig-3.0"):RegisterOptionsTable("ChanUI", {
		name = "Chan UI",
		handler = CUI,
		type = "group",
		args = {
			tweaks = {
				type = "group",
				name = "Tweaks",
				childGroups = "tab",
				args = GetTweakOptions(),
			},
			socials = {
				type = "group",
				name = "Socials",
				args = GetSocialOptions(),
			},
		},
	})
	_, self.categoryID = LibStub("AceConfigDialog-3.0"):AddToBlizOptions("ChanUI", "Chan UI")
	self:RegisterChatCommand("cui", "SlashCommand")
	self:RegisterChatCommand("chanui", "SlashCommand")

	-- profiles
	local profiles = LibStub("AceDBOptions-3.0"):GetOptionsTable(self.db, true)
	LibStub("AceConfig-3.0"):RegisterOptionsTable("ChanUIProfiles", profiles)
	LibStub("AceConfigDialog-3.0"):AddToBlizOptions("ChanUIProfiles", "Profiles", "Chan UI")

	self.db.RegisterCallback(self, "OnProfileChanged", "ProfileChanged")
	self.db.RegisterCallback(self, "OnProfileCopied", "ProfileChanged")
	self.db.RegisterCallback(self, "OnProfileReset", "ProfileChanged")
	self:RegisterEvent("PLAYER_LOGIN")
end

function CUI:ProfileChanged()
	self:UpdateTweaks()
	self:UpdateFriendlist()
	self:UpdateGuildlist()
end

function CUI:SlashCommand(msg)
	if msg == nil or msg:trim() == "" then
		Settings.OpenToCategory(self.categoryID)
	end
end
