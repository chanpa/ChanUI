-- Run from the addon root with lua5.1 tests/allied_blacklist.lua.
local function Noop() end

local function Equal(actual, expected, context)
	assert(actual == expected, ("%s: expected %s, got %s"):format(context, tostring(expected), tostring(actual)))
end

local function Contains(actual, expected, context)
	assert(type(actual) == "string" and actual:find(expected, 1, true), context .. ": expected " .. expected)
end

local function NewClient(name, network, regionalNames, loadSocials)
	local client = {
		messages = {}, units = { player = { name, "HomeRealm" } }, frames = {}, events = {},
		online = true, profile = "Default", menus = {}, sounds = {},
	}
	local addon = {}
	local function Print(_, ...)
		local parts = { ... }
		client.messages[#client.messages + 1] = table.concat(parts, " ")
	end
	local function RegisterEvent(_, event, handler)
		client.events[event] = handler or event
	end
	function addon:UnregisterEvent(event)
		client.events[event] = nil
	end
	addon.RegisterEvent = RegisterEvent
	addon.Print = Print
	addon.RegisterChatCommand = Noop
	addon.RefreshOptionsWindow = Noop
	addon.CreateOptionsWindow = Noop
	addon.SelectOptionsTab = function(_, tab, subtab)
		client.tab, client.subtab = tab, subtab
	end
	addon.KillOnSightEntriesChanged = Noop
	addon.RefreshKillOnSightGuildSyncControls = Noop

	-- The settings schema and Profile lifecycle reference unrelated modules.
	for _, method in ipairs({
		"DiscardOptionsInputFocus", "ResetKillOnSightProfileState",
		"NormalizeStaticPopupDialogs", "EnableFriendlist", "EnableGuildlist", "DisableFriendlist", "DisableGuildlist",
		"EnableGossipAutoclick", "UpdateGossipAutoclick", "EnableStaticPopupAutoAccept", "UpdateMoveFrames",
		"UpdateKillOnSightGuildSync", "UpdateKillOnSightMonitor", "UpdateKillOnSightDeathPrompt",
	}) do
		addon[method] = Noop
	end
	local function CopyDefaults(values)
		local copy = {}
		for key, value in pairs(values) do
			copy[key] = type(value) == "table" and CopyDefaults(value) or value
		end
		return copy
	end
	local libraries = {
		["AceAddon-3.0"] = { NewAddon = function() return addon end },
		["AceDB-3.0"] = { New = function(_, _, defaults)
			local db = {
				profile = CopyDefaults(defaults.profile), char = CopyDefaults(defaults.char),
				GetCurrentProfile = function() return client.profile end,
			}
			local profiles = { Default = db.profile }
			local callbacks = {}
			function db.RegisterCallback(owner, event, method)
				callbacks[event] = function() owner[method](owner) end
			end
			function client:SwitchProfile(nextProfile)
				profiles[nextProfile] = profiles[nextProfile] or CopyDefaults(defaults.profile)
				self.profile, db.profile = nextProfile, profiles[nextProfile]
				callbacks.OnProfileChanged()
			end
			return db
		end },
		["AceDBOptions-3.0"] = { GetOptionsTable = function() return {} end },
		["AceConfig-3.0"] = { RegisterOptionsTable = Noop },
		["AceConfigDialog-3.0"] = { GetStatusTable = function() return {} end },
		["AceConfigRegistry-3.0"] = { NotifyChange = Noop },
		["AceGUI-3.0"] = { GetWidgetVersion = function() return 1 end },
		["LibSharedMedia-3.0"] = {
			HashTable = function() return {} end,
			List = function() return {} end,
			Fetch = function(_, kind, name)
				if kind == "sound" and name == "Test Alert" then return "test-alert.ogg" end
			end,
		},
	}
	local env = setmetatable({
		LibStub = function(key) return assert(libraries[key], key) end,
		StaticPopupDialogs = {},
		StaticPopup_Hide = Noop,
		DEFAULT_CHAT_FRAME = { AddMessage = Print },
		PlaySoundFile = function(path, channel)
			client.sounds[#client.sounds + 1] = { path, channel }
		end,
		RegionalUniqueNamesEnabled = function() return regionalNames end,
		UnitFullName = function(unit)
			if client.units[unit] then return unpack(client.units[unit], 1, 2) end
		end,
		UnitGUID = function(unit) return client.units[unit] and client.units[unit][3] end,
		UnitExists = function(unit) return client.units[unit] ~= nil end,
		UnitIsPlayer = function(unit) return client.units[unit] ~= nil end,
		UnitIsUnit = function(first, second) return first == second end,
		UnitFactionGroup = function(unit) return unit == "player" and "Alliance" or "Horde" end,
		IsInRaid = function() return client.raid == true end,
		IsInGroup = function() return client.units.party1 ~= nil or client.raid == true end,
		GetNumSubgroupMembers = function() return client.units.party1 and 1 or 0 end,
		GetNumGroupMembers = function()
			if client.raid then return client.raidSize or 2 end
			return client.units.party1 and 2 or 0
		end,
		GetNormalizedRealmName = function() return "HomeRealm" end,
		GetRealmName = function() return "HomeRealm" end,
		IsInGuild = function() return client.guild ~= nil end,
		GetGuildInfo = function()
			if client.guild then return client.guild.name, nil, nil, "HomeRealm" end
		end,
		GetNumGuildMembers = function() return client.guild and #(client.roster or client.guild.roster) or 0 end,
		GetGuildRosterInfo = function(index) return (client.roster or client.guild.roster)[index] end,
		GetTime = function() return network and network.time or 0 end,
		GetServerTime = function() return 100000 + (network and network.time or 0) end,
		Menu = { ModifyMenu = function(tag, callback)
			client.menus[tag] = callback
			return { Unregister = function() client.menus[tag] = nil end }
		end },
		Enum = { SendAddonMessageResult = { Success = 0 } },
		C_ChatInfo = {
			RegisterAddonMessagePrefix = function() return true end,
			SendAddonMessageLogged = function(prefix, message, channel)
				Equal(channel, "GUILD", "Share only with the current guild")
				network.packets[#network.packets + 1] = {
					client = client, prefix = prefix, message = message, sender = name .. "-HomeRealm",
				}
				return 0
			end,
		},
		C_Timer = {
			NewTicker = function(_, callback)
				local ticker = { callback = callback }
				function ticker:Cancel() self.cancelled = true end
				network.tickers[#network.tickers + 1] = ticker
				return ticker
			end,
		},
		issecretvalue = function(value) return value == client.secret end,
	}, { __index = _G })
	env._G = env
	client.secret = setmetatable({}, { __tostring = function() error("Formatted a secret identity") end })

	function env.CreateFrame()
		local frame = { events = {}, scripts = {} }
		client.frames[#client.frames + 1] = frame
		function frame:RegisterEvent(event) self.events[event] = true end
		function frame:UnregisterEvent(event) self.events[event] = nil end
		function frame:UnregisterAllEvents() self.events = {} end
		function frame:SetScript(script, handler) self.scripts[script] = handler end
		return frame
	end

	function client:Fire(event, ...)
		local handler = self.events[event]
		if type(handler) == "string" then handler = addon[handler] end
		if handler then handler(addon, event, ...) end
		for _, frame in ipairs(self.frames) do
			if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event, ...) end
		end
	end

	function client:CharacterMenu(unit)
		local buttons = {}
		local description = {
			CreateDivider = Noop,
			CreateButton = function(_, label, callback) buttons[label] = callback end,
		}
		local build = self.menus.MENU_UNIT_PARTY
		if build then build(nil, description, { unit = unit }) end
		return buttons["|cff479bffCUI:|r Add to Allied-player Blacklist"]
	end

	for _, file in ipairs({ "core", "guild_sync", "blacklist", "blacklist_guild_sync", "options", "options_pages" }) do
		setfenv(assert(loadfile("src/" .. file .. ".lua")), env)()
	end
	if loadSocials then
		libraries["LibQTip-2.0"] = {}
		env.BNGetNumFriends = function() return 0 end
		env.C_GuildInfo = { GuildRoster = Noop }
		for _, file in ipairs({ "social_list", "friendlist_view", "guildlist_view", "friendlist", "guildlist" }) do
			setfenv(assert(loadfile("src/" .. file .. ".lua")), env)()
		end
		addon.CreatePopupDialog = Noop
		addon.CreateSocialRoot = function()
			local text = { Show = Noop, Hide = Noop, GetText = function() return "Online" end }
			return { ChanUIHeaderText = text, Show = Noop, Hide = Noop, SetScript = Noop }
		end
		addon.SetFont = function(_, text, _, size) text.size = size end
		addon.CreateSocialListFonts = function(_, _, font) return font.size end
		addon.UpdateSocialRootText = function(_, text, _, header) text.inset = header.border.inset end
		addon.UpdateSocialRootStyle = function(_, root, header) root.texture = header.backdrop.texture end
		addon.UpdateSocialRootPosition = Noop
	end
	addon:OnInitialize()
	addon:OnEnable()
	client.addon = addon
	return client
end

local function SettingsPages()
	local client = NewClient("Reviewer")
	local frameCount = #client.frames
	local addon = client.addon
	local pages = addon.OptionsPages
	local schema = addon.configOptions.args
	local kos = schema.killOnSight.args
	local monitoring = kos.monitoring.args
	monitoring.example = { type = "toggle", name = "Example preference", order = 2.5 }

	local switches = {
		friendlist = schema.socials.args.enableFriendlist,
		guildlist = schema.socials.args.enableGuildlist,
		killOnSight = monitoring.active,
		blacklist = schema.blacklist.args.monitoring.args.active,
		gossip = schema.tweaks.args.gossip.args.selectForAllNPCs,
		staticPopup = schema.tweaks.args.staticPopup.args.enabled,
		moveFrames = schema.tweaks.args.moveFrames.args.enabled,
	}
	local expected = {
		"Friendlist: Shared appearance, Friendlist",
		"Guildlist: Shared appearance, Guildlist",
		"Kill List: Add Character, Add Guild, Entries",
		"Settings: Kill on Sight, Guild Sync, Alerts",
		"Entries: Add personal entry, Blacklist entries",
		"Settings: Monitoring, Guild Sync",
		"Gossip: Gossip",
		"Static Popups: Static Popups",
		"Move Frames: Saved frames",
		"Profile: Profile toolbar",
	}
	local function CheckSwitch(section, row)
		if not row.switch then return end
		local option = pages.Switch(section.key, row.switch)
		Equal(option, switches[row.key], row.label .. " switch identity")
		assert(option.sidebarOnly and not option.hidden, row.label .. " must remain available in AceConfig")
		switches[row.key] = nil
	end
	local index = 0
	for _, section in ipairs(pages.Navigation) do
		CheckSwitch(section, section)
		for _, tab in ipairs(section.tabs) do
			CheckSwitch(section, tab)
			local page = pages.Resolve(section.key, tab.key)
			local names = {}
			for _, group in ipairs(page.groups or page.forms or {}) do
				names[#names + 1] = group.name
			end
			if page.entryForm then names[#names + 1] = page.entryForm.name end
			if page.entries then names[#names + 1] = page.entries.name end
			if page.profiles then names[#names + 1] = "Profile toolbar" end
			index = index + 1
			Equal(tab.label .. ": " .. table.concat(names, ", "), expected[index], "Page " .. index)
			Equal(page.preview == true, index == 4, "Only Kill on Sight Settings previews alerts")
		end
	end
	Equal(index, #expected, "Subtab count")
	Equal(next(switches), nil, "Every master setting has a switch")
	Equal(#client.frames, frameCount, "Page enumeration creates no frames")

	local function CheckChildren(group, expectedNames)
		local names = {}
		for _, child in ipairs(pages.Children(group.args)) do
			names[#names + 1] = child.option.name
		end
		Equal(table.concat(names, ", "), expectedNames, group.name)
	end
	local settings = pages.Resolve("killOnSight", "settings")
	CheckChildren(settings.groups[1], "Alert for nearby list matches, Example preference, Show Add to KOS on death")
	Equal(settings.liveGuildSync, kos.guildSync, "Refresh the rendered Guild Sync controls")
	CheckChildren(pages.Resolve("blacklist", "settings").groups[1], "Alert sound")
	CheckChildren(pages.Resolve("tweaks", "gossip").groups[1], ", Only in instances")
	CheckChildren(pages.Resolve("tweaks", "staticPopup").groups[1], ", Dialog name, DIALOGS")
	for _, list in ipairs({ "friendlist", "guildlist" }) do
		local groups = pages.Resolve("socials", list).groups
		CheckChildren(groups[1], list == "friendlist" and "Match Guildlist appearance" or "Match Friendlist appearance")
		CheckChildren(groups[2], "Positioning, Header settings, List settings")
	end

	local master = pages.Switch("killOnSight", pages.Navigation[2].switch)
	assert(monitoring.deathPrompt.disabled())
	Equal(monitoring.deathPrompt.disabledReason, "Kill on Sight", "Disabled explanation")
	master.set(nil, true)
	assert(not monitoring.deathPrompt.disabled())
	monitoring.deathPrompt.set(nil, true)
	master.set(nil, false)
	assert(monitoring.deathPrompt.disabled() and monitoring.deathPrompt.get())
end

local function MatchAppearance(source, target, label, follower)
	local client = NewClient("Reviewer", { tickers = {} }, false, true)
	local addon = client.addon
	local socials = addon.db.profile.socials
	local options = addon.configOptions.args.socials.args
	local from, to = options[source].args, options[target].args
	local link = options[target .. "Appearance"].args.match
	local view = addon[follower .. "View"]
	local sorting = { { column = "name", direction = "desc" } }
	socials[target].sorting = sorting
	to.positioning.args.anchor.set(nil, "BOTTOM")
	to.positioning.args.relX.set(nil, 47)
	options["enable" .. label].set(nil, true)
	from.header.args.font.args.size.set(nil, 18)
	Equal(addon[label .. "View"].text.size, 18, "Live source header font")
	link.set(nil, true)
	assert(link.get() and to.header.disabled() and to.list.disabled())
	Equal(to.header.disabledReason, "Matches " .. label .. " appearance", "Link explanation")
	Equal(to.header.args.font.args.size.get(), 18, "Immediate copy")
	from.list.args.border.args.size.set(nil, 7)
	from.list.args.font.args.size.set(nil, 15)
	from.list.args.backdrop.args.color.set(nil, 0.2, 0.3, 0.4, 1)
	local color = socials[target].list.backdrop.color
	assert(color ~= socials[source].list.backdrop.color and color[2] == 0.3)
	Equal(view.root, nil, "Disabled follower stays dormant")
	options["enable" .. follower].set(nil, true)
	Equal(view.text.size, 18, "Copied header font on enable")
	Equal(view.normalFont, 15, "Copied list font on enable")
	Equal(to.list.args.border.args.size.get(), 7, "Border follows while disabled")
	from.header.args.border.args.inset.set(nil, 6)
	from.header.args.backdrop.args.texture.set(nil, "Paper")
	Equal(view.text.inset, 6, "Header resized")
	Equal(view.root.texture, "Paper", "Header restyled")
	local renders = 0
	view.tooltip = { IsShown = function() return true end, Hide = Noop, Release = Noop }
	view.renderTooltip = function() renders = renders + 1 end
	from.list.args.font.args.size.set(nil, 17)
	Equal(view.normalFont, 17, "Live list font")
	Equal(renders, 1, "Open tooltip redrawn")
	view.tooltip = { IsShown = function() return false end, Hide = Noop, Release = Noop }
	from.list.args.backdrop.args.texture.set(nil, "Paper")
	Equal(renders, 1, "Hidden tooltip stays hidden")
	Equal(to.positioning.args.anchor.get(), "BOTTOM", "Independent anchor")
	Equal(to.positioning.args.relX.get(), 47, "Independent offset")
	Equal(socials[target].sorting, sorting, "Independent sorting")
	client:SwitchProfile("Other")
	Equal(addon.db.profile.socials.appearanceSource, "", "New Profile starts unlinked")
	client:SwitchProfile("Default")
	options = addon.configOptions.args.socials.args
	Equal(socials.appearanceSource, source, "Restored link")
	options[target .. "Appearance"].args.match.set(nil, false)
	options[source].args.list.args.border.args.size.set(nil, 10)
	Equal(options[target].args.list.args.border.args.size.get(), 7, "Last copy retained after unlink")
	assert(not options[target].args.list.disabled())
	options[target .. "Appearance"].args.match.set(nil, true)
	options[source .. "Appearance"].args.match.set(nil, true)
	assert(options[source].args.header.disabled() and not options[target].args.header.disabled())
end

local function BlacklistSettings(client)
	return assert(client.addon.configOptions.args.blacklist, "Missing blacklist settings").args
end

local function EnableBlacklist(client, enabled)
	BlacklistSettings(client).monitoring.args.active.set(nil, enabled)
end

local function SaveEntry(client, name, reason)
	local form = BlacklistSettings(client).entryForm.args
	form.name.set(nil, name)
	form.reason.set(nil, reason)
	form.save.func()
end

local function FindEntry(client, name)
	for _, entry in ipairs(client.addon:GetBlacklistEntries()) do
		if entry.name == name then return entry end
	end
end

local function PartyWarnings()
	local client = NewClient("Reviewer")
	client.units.party1 = { "Scout", "OtherRealm" }
	client:Fire("GROUP_ROSTER_UPDATE")
	Equal(#client.messages, 0, "Default profile stays quiet")

	EnableBlacklist(client, true)
	Equal(#client.messages, 0, "An empty list does not warn")
	client.units.party1 = nil
	client:Fire("GROUP_ROSTER_UPDATE")
	SaveEntry(client, "Scout-OtherRealm", "Loot theft")
	EnableBlacklist(client, false)
	client.units.party1 = { "Scout", "OtherRealm" }
	EnableBlacklist(client, true)
	Equal(#client.messages, 1, "Enabling scans existing cross-faction group members")
	Contains(client.messages[1], "|cffff2626Allied-player Blacklist:|r", "Only the warning prefix is red")
	local sound = BlacklistSettings(client).monitoring.args.sound
	Equal(sound.get(), "", "Sound defaults to None")
	Equal(#client.sounds, 0, "Default warning is silent")
	sound.set(nil, "Test Alert")
	Contains(client.messages[1], "Scout", "Warning identifies the character")
	Contains(client.messages[1], "Loot theft", "Warning includes the reason")
	client:Fire("GROUP_ROSTER_UPDATE")
	Equal(#client.messages, 1, "Continuous presence warns once")

	client.raid = true
	client.units.party1 = nil
	client.units.raid1 = client.units.player
	client.units.raid2 = { "Scout", "OtherRealm" }
	client:Fire("GROUP_ROSTER_UPDATE")
	Equal(#client.messages, 1, "Moving to a raid slot preserves continuous presence")
	client.units.raid2 = { "Scout", client.secret }
	client:Fire("GROUP_ROSTER_UPDATE")
	client.units.raid2 = { "Scout", "OtherRealm" }
	client:Fire("GROUP_ROSTER_UPDATE")
	Equal(#client.messages, 1, "Temporary unreadability does not repeat the warning")
	client.raid = false

	client.units.party1 = { "Scout", "HomeRealm" }
	client:Fire("GROUP_ROSTER_UPDATE")
	Equal(#client.messages, 1, "Same name on another realm is a different character")
	client.units.party1 = { "Scout", client.secret }
	client:Fire("GROUP_ROSTER_UPDATE")
	Equal(#client.messages, 1, "A secret realm does not match the saved character")
	client.units.party1 = { "Scout", "OtherRealm" }
	client:Fire("GROUP_ROSTER_UPDATE")
	Equal(#client.messages, 2, "A new encounter after rejoining warns again")
	Equal(#client.sounds, 1, "The selected sound plays once for the new encounter")
	Equal(client.sounds[1][1], "test-alert.ogg", "The sound uses the selected SharedMedia asset")
	client:Fire("GROUP_ROSTER_UPDATE")
	Equal(#client.sounds, 1, "Continuous presence does not repeat the sound")

	EnableBlacklist(client, false)
	client.units.party1 = nil
	client:Fire("GROUP_ROSTER_UPDATE")
	client.units.party1 = { "Scout", "OtherRealm" }
	client:Fire("GROUP_ROSTER_UPDATE")
	Equal(#client.messages, 2, "Disabling stops roster warnings")
end

local function PartyWarningsWithAnUnreadableMember()
	local client = NewClient("Reviewer")
	EnableBlacklist(client, true)
	SaveEntry(client, "Scout-OtherRealm", "")
	client.raid, client.raidSize = true, 3
	client.units.raid1 = client.units.player
	client.units.raid2 = { "Scout", "OtherRealm", "Player-1-000001" }
	client.units.raid3 = { client.secret, client.secret, "Player-1-000002" }
	client:Fire("GROUP_ROSTER_UPDATE")
	Equal(#client.messages, 1, "Warn for the readable member")

	client.raidSize = 2
	client.units.raid2, client.units.raid3 = client.units.raid3, nil
	client:Fire("GROUP_ROSTER_UPDATE")
	client.raidSize = 3
	client.units.raid3 = { "Scout", "OtherRealm", "Player-1-000001" }
	client:Fire("GROUP_ROSTER_UPDATE")
	Equal(#client.messages, 2, "An unrelated unreadable member does not hide a departure")
end

local function ContextMenuAndProfiles(regionalNames)
	local client = NewClient("Reviewer", nil, regionalNames)
	local realm = regionalNames and "Surname" or "OtherRealm"
	local identity = regionalNames and "Medic Surname" or "Medic-OtherRealm"
	client.units.party1 = { "Medic", realm }
	Equal(client:CharacterMenu("party1"), nil, "Disabled blacklist has no context action")
	EnableBlacklist(client, true)

	SaveEntry(client, "Scout", "")
	Contains(BlacklistSettings(client).entryForm.args.error.name, regionalNames and "Firstname Lastname" or "Charname-Realm", "Missing separator explains the client format")
	Equal(#client.addon:GetBlacklistEntries(), 0, "Incomplete identity does not save")

	client.units.party1 = { client.secret, realm }
	Equal(client:CharacterMenu("party1"), nil, "Unreadable identities have no add action")
	client.units.party1 = { "Medic", realm }
	assert(client:CharacterMenu("party1"), "Party member context menu offers an add action")()
	Equal(client.tab, "blacklist", "Context action opens the blacklist")
	Equal(client.subtab, "entries", "Context action opens entry review")
	Equal(FindEntry(client, "Medic"), nil, "Opening review does not save an entry")
	local form = BlacklistSettings(client).entryForm.args
	Equal(form.name.get(), identity, "Review prefills the full character name")
	Equal(form.realm, nil, "The form has no separate realm or surname field")
	form.save.func()
	assert(FindEntry(client, "Medic").personal, "Review saves without a reason")

	client:CharacterMenu("party1")()
	form = BlacklistSettings(client).entryForm.args
	form.reason.set(nil, "Corrected reason")
	form.save.func()
	Equal(FindEntry(client, "Medic").personal.reason, "Corrected reason", "Review updates an existing report")

	client:SwitchProfile("Unconfigured")
	Equal(BlacklistSettings(client).monitoring.args.active.get(), false, "New profile has the feature off")
	Equal(FindEntry(client, "Medic"), nil, "Reports stay with the profile")
	Equal(client:CharacterMenu("party1"), nil, "Profile switch removes the menu action")
	client:SwitchProfile("Default")
	Equal(FindEntry(client, "Medic").personal.reason, "Corrected reason", "Returning to the profile restores its report")
end

local function NewGuildNetwork()
	local network = { time = 0, tickers = {}, packets = {}, clients = {}, sent = 0 }
	local guild = { name = "Adventurers", roster = {} }
	function network:AddClient(name)
		local client = NewClient(name, self)
		guild.roster[#guild.roster + 1] = name .. "-HomeRealm"
		self.clients[#self.clients + 1] = client
		client.guild = guild
		client:Fire("PLAYER_GUILD_UPDATE", "player")
		return client
	end

	function network:Advance(seconds)
		for _ = 1, seconds do
			self.time = self.time + 1
			for _, client in ipairs(self.clients) do
				if client.online then client:Fire("GUILD_ROSTER_UPDATE") end
			end
			for _, ticker in ipairs(self.tickers) do
				if not ticker.cancelled then ticker.callback() end
			end
			local packets = self.packets
			self.packets = {}
			for _, packet in ipairs(packets) do
				if packet.client.online then
					self.sent = self.sent + 1
					for _, recipient in ipairs(self.clients) do
						if recipient.online and recipient.guild == packet.client.guild then
							recipient:Fire("CHAT_MSG_ADDON_LOGGED", packet.prefix, packet.message, "GUILD", packet.sender)
						end
					end
				end
			end
		end
	end
	return network
end

local function Share(client, enabled)
	BlacklistSettings(client).guildSync.args.enabled.set(nil, enabled)
end

local function GuildRosterAuthority()
	local network = NewGuildNetwork()
	local recipient = network:AddClient("Reviewer")
	local contributor = network:AddClient("Reporter")
	EnableBlacklist(recipient, true)
	EnableBlacklist(contributor, true)
	SaveEntry(contributor, "Scout-OtherRealm", "Earlier report")
	Share(recipient, true)
	Share(contributor, true)
	network:Advance(20)
	assert(FindEntry(recipient, "Scout"), "A validated guild member can publish")

	recipient.roster = { "Reviewer-HomeRealm", recipient.secret }
	recipient:Fire("GUILD_ROSTER_UPDATE")
	local _, _, _, status = recipient.addon:GetBlacklistGuildSyncSettings()
	Equal(status, "Waiting for the guild roster.", "An unreadable roster revokes sender authority")
	SaveEntry(contributor, "Sentry-OtherRealm", "")
	network:Advance(20)
	Equal(FindEntry(recipient, "Sentry"), nil, "An unreadable roster cannot authorize new reports")
	assert(FindEntry(recipient, "Scout"), "Earlier reports remain visible while roster authority is unavailable")

	recipient.roster = nil
	recipient:Fire("GUILD_ROSTER_UPDATE")
	recipient:Fire("PLAYER_GUILD_UPDATE", "player")
	_, _, _, status = recipient.addon:GetBlacklistGuildSyncSettings()
	Equal(status, "Waiting for the guild roster.", "A player guild update requires a fresh roster")
	recipient:Fire("GUILD_ROSTER_UPDATE")
	_, _, _, status = recipient.addon:GetBlacklistGuildSyncSettings()
	Equal(status, "Guild sync is active.", "A readable roster restores authority")
	network:Advance(70)
	assert(FindEntry(recipient, "Sentry"), "Guild sync recovers after roster validation")
end

local function GuildSnapshots()
	local network = NewGuildNetwork()
	local recipient = network:AddClient("Reviewer")
	local contributor = network:AddClient("Reporter")
	EnableBlacklist(recipient, true)
	EnableBlacklist(contributor, true)
	SaveEntry(recipient, "Scout-OtherRealm", "Personal report")
	SaveEntry(contributor, "Scout-OtherRealm", "Guild report")
	network:Advance(10)
	Equal(network.sent, 0, "Enabling the blacklist alone does not share")

	Share(recipient, true)
	Share(contributor, true)
	network:Advance(20)
	local entry = assert(FindEntry(recipient, "Scout"), "Combined list shows the reported character")
	Equal(entry.personal.reason, "Personal report", "Combined list retains the personal reason")
	Equal(#entry.contributions, 1, "Combined list also shows one guild report")
	Contains(entry.contributions[1].author, "Reporter", "Guild report identifies the contributor")
	Equal(entry.contributions[1].reason, "Guild report", "Guild report retains its reason")

	Share(contributor, false)
	network:Advance(10)
	Equal(#FindEntry(recipient, "Scout").contributions, 1, "A contributor pausing does not withdraw earlier reports")
	contributor.online = false
	network:Advance(70)
	Equal(#FindEntry(recipient, "Scout").contributions, 1, "An offline contributor remains visible")
	Share(recipient, false)
	local sent = network.sent
	network:Advance(70)
	Equal(network.sent, sent, "Pausing stops publishing and fetching")
	Equal(#FindEntry(recipient, "Scout").contributions, 1, "Pause retains earlier guild reports")
	recipient.units.party1 = { "Scout", "OtherRealm" }
	recipient:Fire("GROUP_ROSTER_UPDATE")
	Contains(recipient.messages[1], "Guild report", "Paused cache still supplies warning reasons")

	BlacklistSettings(recipient).guildSync.args.purge.func()
	entry = assert(FindEntry(recipient, "Scout"), "Purging preserves the personal entry")
	Equal(#entry.contributions, 0, "Purging clears received entries")
	Equal(entry.personal.reason, "Personal report", "Purging preserves the personal reason")

	contributor.online = true
	Share(contributor, true)
	Share(recipient, true)
	network:Advance(70)
	Equal(#FindEntry(recipient, "Scout").contributions, 1, "Resume can fetch a purged contribution")

	contributor.addon:RemoveBlacklistEntry(FindEntry(contributor, "Scout").personal)
	network:Advance(20)
	entry = assert(FindEntry(recipient, "Scout"), "A peer's removal preserves the local entry")
	Equal(#entry.contributions, 0, "A complete empty snapshot removes the peer's report")

	SaveEntry(contributor, "Sentry-OtherRealm", "")
	network:Advance(20)
	assert(FindEntry(recipient, "Sentry"), "Resumed sharing publishes new entries with no reason")
	recipient.guild = nil
	recipient:Fire("PLAYER_GUILD_UPDATE", "player")
	Equal(FindEntry(recipient, "Sentry"), nil, "Leaving guild hides former contributions")
	assert(FindEntry(recipient, "Scout").personal, "Leaving guild preserves personal entries")

	recipient.guild = { name = "Another Guild", roster = { "Reviewer-HomeRealm" } }
	recipient:Fire("PLAYER_GUILD_UPDATE", "player")
	assert(not BlacklistSettings(recipient).guildSync.args.enabled.get(), "Another guild needs its own consent")
end

local function KillOnSightGuildSnapshots()
	local network = NewGuildNetwork()
	local recipient = network:AddClient("Reviewer")
	local publisher = network:AddClient("Reporter")
	for _, client in ipairs({ recipient, publisher }) do
		client.addon.db.profile.killOnSight.active = true
		client.addon:SetKillOnSightGuildSync(true)
	end
	publisher.addon.db.profile.killOnSight.entries = {
		{ type = "character", name = "Scout-OtherRealm", reason = "KOS report", author = "Reporter-HomeRealm" },
	}
	publisher.addon:KillOnSightGuildEntriesChanged()
	network:Advance(20)
	local contributions = recipient.addon:GetKillOnSightGuildContributions()
	local snapshot = assert(contributions["reporter-homerealm"], "KOS accepts the current guild member's snapshot")
	Equal(snapshot.entries[1].reason, "KOS report", "KOS preserves its own snapshot format")

	local function InterruptRevision(reason, ticksBeforeLoss, ticksWithoutRoster)
		publisher.addon.db.profile.killOnSight.entries[1].reason = reason
		publisher.addon:KillOnSightGuildEntriesChanged()
		network:Advance(ticksBeforeLoss)
		recipient.roster = { "Reviewer-HomeRealm", recipient.secret }
		recipient:Fire("GUILD_ROSTER_UPDATE")
		network:Advance(ticksWithoutRoster)
		recipient.roster = nil
		recipient:Fire("GUILD_ROSTER_UPDATE")
		network:Advance(70)
		Equal(contributions["reporter-homerealm"].entries[1].reason, reason, "KOS retries after roster recovery")
	end

	-- Recover just before discovery at ticks 61 and 181, first with a
	-- request still queued and then with a response already on its way.
	InterruptRevision("Pending report", 1, 39)
	network:Advance(47)
	InterruptRevision("Requested report", 2, 1)

	recipient.roster = { "Reviewer-HomeRealm", recipient.secret }
	recipient:Fire("GUILD_ROSTER_UPDATE")
	local _, _, _, status = recipient.addon:GetKillOnSightGuildSyncSettings()
	Equal(status, "Waiting for the guild roster.", "KOS waits for a complete roster")
	publisher.addon.db.profile.killOnSight.entries[1].reason = "Revised report"
	publisher.addon:KillOnSightGuildEntriesChanged()
	network:Advance(20)
	Equal(contributions["reporter-homerealm"].entries[1].reason, "Requested report", "KOS keeps the last verified reason")

	recipient.roster = nil
	recipient:Fire("GUILD_ROSTER_UPDATE")
	_, _, _, status = recipient.addon:GetKillOnSightGuildSyncSettings()
	Equal(status, "Guild sync is active.", "KOS resumes after roster validation")
	network:Advance(70)
	Equal(contributions["reporter-homerealm"].entries[1].reason, "Revised report", "KOS receives the revision after recovery")

	-- Interrupt a long revision after the exchange has started.
	local longReason = string.rep("Scout ", 100)
	publisher.addon.db.profile.killOnSight.entries[1].reason = longReason
	publisher.addon:KillOnSightGuildEntriesChanged()
	network:Advance(3)
	recipient.roster = { "Reviewer-HomeRealm", "Reporter-HomeRealm", "Reporter-HomeRealm" }
	recipient:Fire("GUILD_ROSTER_UPDATE")
	_, _, _, status = recipient.addon:GetKillOnSightGuildSyncSettings()
	Equal(status, "Waiting for the guild roster.", "KOS rejects duplicate guild members")
	network:Advance(20)
	Equal(contributions["reporter-homerealm"].entries[1].reason, "Revised report", "Late chunks cannot replace a verified report")
	recipient.roster = nil
	recipient:Fire("GUILD_ROSTER_UPDATE")
	network:Advance(70)
	Equal(contributions["reporter-homerealm"].entries[1].reason, longReason, "KOS retries an interrupted revision after recovery")

	recipient.addon.db.profile.killOnSight.entries = {
		{ type = "character", name = "Target-OtherRealm", reason = string.rep("a", 50000) },
	}
	recipient.addon:KillOnSightGuildEntriesChanged()
	network:Advance(1)
	recipient.roster = { "Reviewer-HomeRealm", "Reporter-HomeRealm", " " }
	recipient:Fire("GUILD_ROSTER_UPDATE")
	_, _, _, status = recipient.addon:GetKillOnSightGuildSyncSettings()
	Equal(status, "Waiting for the guild roster.", "KOS rejects a blank member name")
	recipient.roster = nil
	recipient:Fire("GUILD_ROSTER_UPDATE")

	_, _, _, status = recipient.addon:GetKillOnSightGuildSyncSettings()
	Equal(status, "Your list is too large to share.", "Recovery restores the publication error")
	recipient.roster = { "Reporter-HomeRealm" }
	recipient:Fire("GUILD_ROSTER_UPDATE")
	publisher.addon:SetKillOnSightGuildSync(false)
	network:Advance(2)
	Equal(contributions["reporter-homerealm"].entries[1].reason, longReason, "A roster missing self cannot authorize withdrawal")
	recipient.roster = nil
	recipient:Fire("GUILD_ROSTER_UPDATE")
	publisher.addon:SetKillOnSightGuildSync(true)
	network:Advance(20)
	publisher.addon:SetKillOnSightGuildSync(false)
	network:Advance(2)
	Equal(contributions["reporter-homerealm"], nil, "KOS accepts the publisher's withdrawal")

	publisher.addon:SetKillOnSightGuildSync(true)
	network:Advance(70)
	assert(contributions["reporter-homerealm"], "KOS can publish again after consent resumes")
	publisher.online = false
	table.remove(recipient.guild.roster, 2)
	recipient:Fire("GUILD_ROSTER_UPDATE")
	Equal(contributions["reporter-homerealm"], nil, "KOS removes data from a publisher who left the guild")
end

SettingsPages()
MatchAppearance("friendlist", "guildlist", "Friendlist", "Guildlist")
MatchAppearance("guildlist", "friendlist", "Guildlist", "Friendlist")
PartyWarnings()
PartyWarningsWithAnUnreadableMember()
ContextMenuAndProfiles(false)
ContextMenuAndProfiles(true)
GuildSnapshots()
GuildRosterAuthority()
KillOnSightGuildSnapshots()
print("Allied-player Blacklist regression checks passed")
