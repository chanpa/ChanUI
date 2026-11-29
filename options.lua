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

local function GetGossipOptions()
	return {
		selectForAllNPCs = {
			type = "toggle",
			name = "Automatically select first option for any NPC",
			desc = "Current WoW clients hide NPC names and IDs from addon code, so selective matching is unavailable.",
			order = 1,
			get = function()
				return CUI.db.profile.gossip.selectForAllNPCs
			end,
			set = function(_, value)
				CUI.db.profile.gossip.selectForAllNPCs = value
			end,
		},
		instancesOnly = {
			type = "toggle",
			name = "Only in instances",
			desc = "Automatically select gossip options only while inside an instance.",
			order = 2,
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
		enabled = {
			type = "toggle",
			name = "Automatically accept selected dialogs",
			desc = "Click Accept for static popups whose dialog names are listed below.",
			order = 1,
			get = function()
				return CUI.db.profile.staticPopup.enabled
			end,
			set = function(_, value)
				CUI.db.profile.staticPopup.enabled = value
			end,
		},
		dialogs = {
			type = "input",
			name = "Dialog names",
			desc = "Enter one StaticPopup dialog name per line, such as CONFIRM_RESET_INSTANCES.",
			multiline = 8,
			width = "full",
			order = 2,
			get = function()
				return CUI.db.profile.staticPopup.dialogs
			end,
			set = function(_, value)
				CUI.db.profile.staticPopup.dialogs = value
			end,
		},
	}
end

local GetKillOnSightOptions

local function RefreshKillOnSightOptions()
	if CUI.configOptions then
		CUI.configOptions.args.killOnSight.args = GetKillOnSightOptions()
	end
	LibStub("AceConfigRegistry-3.0"):NotifyChange("ChanUI")
end

GetKillOnSightOptions = function()
	local alertSettings = CUI.db.profile.killOnSight.alert
	local sounds = LSM:HashTable("sound")
	sounds[""] = "None"
	local args = {
		monitoring = {
			type = "group",
			name = "Nearby alerts",
			inline = true,
			order = 0,
			args = {
				enabled = {
					type = "toggle",
					name = "Alert for nearby list matches",
					desc = "Checks opposing player nameplates, your target, focus, and mouseover. Names hidden by the game are skipped.",
					order = 1,
					get = function() return CUI.db.profile.killOnSight.enabled end,
					set = function(_, value)
						CUI.db.profile.killOnSight.enabled = value
						CUI:UpdateKillOnSightMonitor()
					end,
				},
			},
		},
		targetType = {
			type = "select",
			name = "Entry type",
			order = 1,
			values = { character = "Character", guild = "Guild" },
			get = function() return CUI.killOnSightType or "character" end,
			set = function(_, value) CUI.killOnSightType = value end,
		},
		name = {
			type = "input",
			name = "Name",
			desc = "Character or guild name to add.",
			order = 2,
			get = function() return CUI.killOnSightName or "" end,
			set = function(_, value) CUI.killOnSightName = value end,
		},
		reason = {
			type = "input",
			name = "Reason",
			desc = "Why this character is on your list.",
			order = 3,
			get = function() return CUI.killOnSightReason or "" end,
			set = function(_, value) CUI.killOnSightReason = value end,
		},
		add = {
			type = "execute",
			name = "Add to list",
			order = 4,
			disabled = function() return (CUI.killOnSightName or ""):match("^%s*$") ~= nil end,
			func = function()
				local name = (CUI.killOnSightName or ""):match("^%s*(.-)%s*$")
				local reason = (CUI.killOnSightReason or ""):match("^%s*(.-)%s*$")
				local entryType = CUI.killOnSightType or "character"
				local entries = CUI.db.profile.killOnSight.entries
				for _, entry in ipairs(entries) do
					if entry.type == entryType and entry.name:lower() == name:lower() then
						entry.reason = reason
						CUI.killOnSightName, CUI.killOnSightReason = "", ""
						CUI:UpdateKillOnSightMonitor()
						RefreshKillOnSightOptions()
						return
					end
				end
				table.insert(entries, { type = entryType, name = name, reason = reason })
				CUI.killOnSightName, CUI.killOnSightReason = "", ""
				CUI:UpdateKillOnSightMonitor()
				RefreshKillOnSightOptions()
			end,
		},
		alerts = {
			type = "group",
			name = "Alerts",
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
				sound = {
					type = "select",
					name = "Alert sound",
					desc = "Choose a SharedMedia sound, or None to disable sound alerts.",
					width = "full",
					dialogControl = "LSM30_Sound",
					values = sounds,
					order = 3,
					get = function() return alertSettings.sound end,
					set = function(_, value) alertSettings.sound = value end,
				},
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
	local entries = CUI.db.profile.killOnSight.entries
	for i, entry in ipairs(entries) do
		local index = i
		args["entry" .. i] = {
			type = "group",
			name = (entry.type == "guild" and "Guild: " or "Character: ") .. entry.name,
			inline = true,
			order = 10 + i,
			args = {
				details = { type = "description", name = entry.reason ~= "" and entry.reason or "(no reason provided)", order = 1, width = "double" },
				remove = {
					type = "execute",
					name = "Remove",
					order = 2,
					func = function()
						table.remove(CUI.db.profile.killOnSight.entries, index)
						RefreshKillOnSightOptions()
					end,
				},
			},
		}
	end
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
	profile = {
		killOnSight = {
			enabled = false,
			entries = {},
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
		staticPopup = {
			enabled = true,
			dialogs = "REPLACE_TRADESKILL_ENCHANT\nCONFIRM_RESET_INSTANCES",
		},
		gossip = {
			selectForAllNPCs = false,
			instancesOnly = false,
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
	self.configOptions = {
		name = "Chan UI",
		handler = CUI,
		type = "group",
		args = {
			staticPopup = {
				type = "group",
				name = "Static Popups",
				args = GetStaticPopupOptions(),
			},
			gossip = {
				type = "group",
				name = "Gossip",
				args = GetGossipOptions(),
			},
			killOnSight = {
				type = "group",
				name = "Kill on Sight",
				desc = "Keep a personal list of characters and why they are on it.",
				args = GetKillOnSightOptions(),
			},
			socials = {
				type = "group",
				name = "Socials",
				args = GetSocialOptions(),
			},
		},
	}
	LibStub("AceConfig-3.0"):RegisterOptionsTable("ChanUI", self.configOptions)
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
end

function CUI:ProfileChanged()
	self:UpdateFriendlist()
	self:UpdateGuildlist()
	self:UpdateKillOnSightMonitor()
	RefreshKillOnSightOptions()
end

function CUI:SlashCommand(msg)
	if msg == nil or msg:trim() == "" then
		Settings.OpenToCategory(self.categoryID)
	end
end
