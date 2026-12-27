-- Run from the addon root with lua5.1 tests/allied_blacklist.lua.
local function Noop() end

local function Equal(actual, expected, context)
	assert(actual == expected, ("%s: expected %s, got %s"):format(context, tostring(expected), tostring(actual)))
end

local function Contains(actual, expected, context)
	assert(type(actual) == "string" and actual:find(expected, 1, true), context .. ": expected " .. expected)
end

local function InstallAceDB(env, libraries)
	env.GetCurrentRegion = function() return 1 end
	env.UnitRace = function() return "Human", "Human" end
	env.UnitClass = function() return "Mage", "MAGE" end
	env.GetLocale = function() return "enUS" end
	env.securecallfunction = function(callback, ...) return callback(...) end
	env.LibStub = nil
	setfenv(assert(loadfile("Libs/LibStub/LibStub.lua")), env)()
	env.LibStub.libs = libraries
	libraries["AceDB-3.0"] = nil
	setfenv(assert(loadfile("Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua")), env)()
	setfenv(assert(loadfile("Libs/AceDB-3.0/AceDB-3.0.lua")), env)()
end

local function NewClient(name, network, regionalNames, loadSocials, options)
	options = options or {}
	local client = {
		messages = {}, units = { player = { name, "HomeRealm" } }, frames = {}, events = {},
		online = true, profile = "Default", menus = {}, menuCallbacks = {}, sounds = {}, timers = {},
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
	addon.RefreshBlacklistOptions = Noop
	addon.CreateOptionsWindow = Noop
	addon.SelectOptionsTab = function(_, tab, subtab)
		client.tab, client.subtab = tab, subtab
	end
	addon.KillListDataChanged = function() client.listChanges = (client.listChanges or 0) + 1 end
	addon.RefreshKillOnSightGuildSyncControls = Noop

	-- The settings schema and Profile lifecycle reference unrelated modules.
	for _, method in ipairs({
		"DiscardOptionsInputFocus",
		"NormalizeStaticPopupDialogs", "EnableFriendlist", "EnableGuildlist", "DisableFriendlist", "DisableGuildlist",
		"EnableGossipAutoclick", "UpdateGossipAutoclick", "EnableStaticPopupAutoAccept", "UpdateMoveFrames",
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
				global = CopyDefaults(defaults.global or {}),
				GetCurrentProfile = function() return client.profile end,
			}
			local profiles = { Default = db.profile }
			local callbacks = {}
			function db.RegisterCallback(owner, event, method)
				callbacks[event] = function(...) owner[method](owner, event, db, ...) end
			end
			function client:SwitchProfile(nextProfile)
				profiles[nextProfile] = profiles[nextProfile] or CopyDefaults(defaults.profile)
				self.profile, db.profile = nextProfile, profiles[nextProfile]
				callbacks.OnProfileChanged(nextProfile)
			end
			local function ReplaceProfile(source, event)
				local values = CopyDefaults(source)
				for key in pairs(db.profile) do db.profile[key] = nil end
				for key, value in pairs(values) do db.profile[key] = value end
				callbacks[event]()
			end
			function client:CopyProfile(source) ReplaceProfile(profiles[source], "OnProfileCopied") end
			function client:ResetProfile() ReplaceProfile(defaults.profile, "OnProfileReset") end
			return db
		end },
		["AceDBOptions-3.0"] = { GetOptionsTable = function() return {} end },
		["AceConfig-3.0"] = { RegisterOptionsTable = function(_, _, root) client.options = root end },
		["AceConfigDialog-3.0"] = { GetStatusTable = function() return {} end },
		["AceConfigRegistry-3.0"] = { NotifyChange = Noop },
		["AceGUI-3.0"] = {
			GetWidgetVersion = Noop,
			RegisterWidgetType = function(_, kind, constructor) client[kind] = constructor end,
			RegisterAsWidget = function(_, widget) return widget end,
		},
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
		ChanUIDB = options.savedVariables,
		StaticPopupDialogs = {},
		CopyTable = CopyDefaults,
		StaticPopup_Show = function(id, _, _, data)
			client.popup = id
			client.accept = function() client.dialogs[id].OnAccept(nil, data) end
		end,
		StaticPopup_Hide = function(id)
			if client.popup == id then client.popup = nil end
		end,
		DEFAULT_CHAT_FRAME = { AddMessage = Print },
		PlaySoundFile = function(path, channel)
			client.sounds[#client.sounds + 1] = { path, channel }
		end,
		RegionalUniqueNamesEnabled = function() return regionalNames end,
		wipe = function(values) for key in pairs(values) do values[key] = nil end end,
		UnitName = function(unit)
			if client.units[unit] then return unpack(client.units[unit], 1, 2) end
		end,
		UnitCanAttack = function() return false end,
		UnitIsEnemy = function(_, unit) return unit == "target" end,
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
		GetGuildInfo = function(unit)
			if unit == "target" then return client.targetGuild end
			if client.guild then return client.guild.name, nil, nil, "HomeRealm" end
		end,
		GetNumGuildMembers = function() return client.guild and #(client.roster or client.guild.roster) or 0 end,
		GetGuildRosterInfo = function(index) return (client.roster or client.guild.roster)[index] end,
		GetTime = function() return network and network.time or 0 end,
		GetServerTime = function() return 100000 + (network and network.time or 0) end,
		Menu = { ModifyMenu = function(tag, callback)
			local callbacks = client.menuCallbacks[tag] or {}
			client.menuCallbacks[tag] = callbacks
			callbacks[callback] = true
			client.menus[tag] = function(...)
				for build in pairs(callbacks) do build(...) end
			end
			return { Unregister = function()
				callbacks[callback] = nil
				if not next(callbacks) then client.menus[tag] = nil end
			end }
		end },
		Enum = { SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 1 } },
		C_ChatInfo = {
			RegisterAddonMessagePrefix = function() return true end,
			SendAddonMessageLogged = function(prefix, message, channel)
				Equal(channel, "GUILD", "Share only with the current guild")
				if client.throttled then return 1 end
				client.sent = (client.sent or 0) + 1
				network.packets[#network.packets + 1] = {
					client = client, prefix = prefix, message = message, sender = name .. "-HomeRealm",
				}
				return 0
			end,
		},
		UnitIsDeadOrGhost = function() return client.dead end,
		UnitIsGhost = function() return false end,
		IsInInstance = function() return client.pvp, client.pvp and "pvp" or "none" end,
		C_DeathRecap = { GetRecapEvents = function()
			return { { sourceGUID = "Player-1", sourceName = "Attacker", amount = 5 } }
		end },
		C_Timer = {
			NewTimer = function(delay, callback)
				local timer = { delay = delay, callback = callback }
				function timer:Cancel() self.cancelled = true end
				table.insert(client.timers, timer)
				return timer
			end,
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
	client.dialogs = env.StaticPopupDialogs
	client.secret = setmetatable({}, { __tostring = function() error("Formatted a secret identity") end })

	function client:RunTimers(delay)
		local count = 0
		for _, timer in ipairs(self.timers) do
			if timer.delay == delay and not timer.cancelled then
				timer:Cancel()
				timer.callback()
				count = count + 1
			end
		end
		return count
	end

	local function Widget()
		return {
			SetFont = Noop, SetColorTexture = Noop, SetPoint = Noop, SetTexture = Noop, SetVertexColor = Noop, SetAllPoints = Noop,
			SetJustifyH = Noop, SetJustifyV = Noop, SetWordWrap = Noop, SetTextColor = Noop,
			SetShadowColor = Noop, SetShadowOffset = Noop, SetShown = Noop,
			SetText = function(self, text) self.text = text end,
		}
	end
	function env.CreateFrame(_, frameName)
		local frame = { events = {}, scripts = {} }
		client.frames[#client.frames + 1] = frame
		if frameName then client[frameName] = frame end
		for _, method in ipairs({
			"SetSize", "SetWidth", "SetHeight", "SetAutoFocus", "SetTextInsets", "SetFont", "SetTextColor", "SetClampedToScreen", "SetBackdrop",
			"SetBackdropColor", "SetBackdropBorderColor", "ClearAllPoints", "SetPoint", "SetScrollChild",
			"EnableMouseWheel", "SetVerticalScroll", "ClearFocus", "SetText", "SetAlpha", "SetEnabled",
		}) do frame[method] = Noop end
		function frame:SetFrameStrata(strata)
			if strata == "DIALOG" then client.prompt = self end
		end
		frame.CreateTexture, frame.CreateFontString = Widget, Widget
		function frame:SetShown(value) self.shown = value end
		function frame:Show() self.shown = true end
		function frame:Hide() self.shown = false end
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

	for _, file in ipairs({ "core", "move_frames", "options_ui", "guild_sync", "kill_on_sight", "blacklist", "blacklist_guild_sync", "options", "options_pages" }) do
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
	client.addon, client.env = addon, env
	if options.realAceDB then
		InstallAceDB(env, libraries)
		function client:SwitchProfile(name) addon.db:SetProfile(name) end
		function client:CopyProfile(name) addon.db:CopyProfile(name) end
		function client:ResetProfile() addon.db:ResetProfile() end
		function client:Logout()
			self:Fire("PLAYER_LOGOUT")
			self.online = false
			return CopyDefaults(env.ChanUIDB)
		end
	end
	if options.beforeInitialize then options.beforeInitialize(client, env, libraries) end
	addon:OnInitialize()
	client.options = addon.configOptions
	addon:OnEnable()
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
	local blacklist = pages.Resolve("blacklist", "settings")
	CheckChildren(blacklist.groups[1], "Alert sound")
	Equal(blacklist.liveGuildSync, blacklist.groups[2], "Refresh Blacklist Guild Sync controls in place")
	CheckChildren(pages.Resolve("tweaks", "gossip").groups[1], ", Only in instances")
	CheckChildren(pages.Resolve("tweaks", "staticPopup").groups[1], ", Dialog name, DIALOGS")
	for _, list in ipairs({ "friendlist", "guildlist" }) do
		local groups = pages.Resolve("socials", list).groups
		CheckChildren(groups[1], list == "friendlist" and "Match Guildlist appearance" or "Match Friendlist appearance")
		CheckChildren(groups[2], "Positioning, Header settings, List settings")
	end

	local function CheckGuildSync(section, label)
		local sync = pages.Resolve(section.key, "settings").groups[2].args
		local switch = pages.Switch(section.key, section.switch)
		client.guild = { name = "Adventurers", roster = {} }
		assert(sync.enabled.disabled() and not sync.enabled.get())
		Equal(sync.enabled.disabledReason(), label, "Guild Sync names its sidebar switch")
		switch.set(nil, true)
		assert(not sync.enabled.disabled())
		client.guild = nil
		assert(sync.enabled.disabled())
		Equal(sync.enabled.disabledReason(), "guild information", "Missing guild requirement")
		Equal(sync.status.getText(), "Waiting for guild information.", "Missing guild status")
		switch.set(nil, false)
	end
	CheckGuildSync(pages.Navigation[2], "Kill on Sight")
	CheckGuildSync(pages.Navigation[3], "Blacklist")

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

local function TargetMenu(regionalNames)
	local client = NewClient("Reviewer", nil, regionalNames)
	client.units.target = { "Scout", regionalNames and "Surname" or "OtherRealm" }
	EnableBlacklist(client, true)
	local function CheckMenu(expected, message)
		local actions, dividers = {}, 0
		client.menus.MENU_UNIT_TARGET(nil, {
			CreateDivider = function() dividers = dividers + 1 end,
			CreateButton = function(_, label)
				actions[#actions + 1] = label:find("Allied-player Blacklist", 1, true) and "Blacklist" or "KOS"
			end,
		}, { unit = "target" })
		Equal(table.concat(actions), expected, message)
		Equal(dividers, #actions, "No stray divider")
	end
	CheckMenu("", "Hostile target with KOS disabled")
	client.addon.db.profile.killOnSight.active = true
	client.addon:UpdateKillOnSight()
	CheckMenu("KOS", "Hostile target with both features enabled")
	client.env.UnitIsEnemy = function() return false end
	CheckMenu("Blacklist", "Friendly cross-faction target")
	client.env.UnitCanAttack = function() return true end
	CheckMenu("KOS", "Attackable target")
	client.env.UnitCanAttack = function() return client.secret end
	CheckMenu("", "Restricted attackability")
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

local function ProfileWindow()
	local client = NewClient("Reviewer")
	local env, addon = client.env, client.addon
	local focus, input
	env.GetCurrentKeyBoardFocus = function() return focus end
	env.IsMouseButtonDown = function() return false end
	env.UISpecialFrames = {}
	local create = env.CreateFrame
	function env.CreateFrame(kind, name, parent)
		local frame = create(kind, name)
		for _, method in ipairs({
			"HookScript", "SetMovable", "EnableMouse", "RegisterForDrag", "SetAllPoints", "SetTexture", "SetVertexColor",
			"SetColorTexture", "SetJustifyH", "SetWordWrap", "SetShadowColor", "SetShadowOffset", "SetDrawLayer",
			"SetFrameLevel", "UpdateScrollChildRect", "SetClipsChildren", "Enable", "Disable",
		}) do frame[method] = Noop end
		function frame:CreateTexture() return env.CreateFrame("Texture", nil, self) end
		frame.CreateFontString = frame.CreateTexture
		function frame:GetParent() return parent end
		function frame:IsObjectType(value) return kind == value end
		function frame:GetScript(script) return self.scripts[script] end
		function frame:IsShown() return self.shown end
		function frame:IsMouseOver() return false end
		function frame:GetFrameLevel() return 1 end
		function frame:GetWidth() return self.width or 800 end
		function frame:SetWidth(width) self.width = width end
		function frame:GetHeight() return 30 end
		function frame:GetStringHeight() return 14 end
		function frame:GetStringWidth() return 100 end
		function frame:GetVerticalScroll() return 0 end
		frame.GetVerticalScrollRange = frame.GetVerticalScroll
		function frame:GetText() return self.value end
		function frame:SetText(text) self.value = text end
		function frame:ClearFocus()
			if focus ~= self then return end
			focus = nil
			if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
		end
		if kind == "EditBox" then input = frame end
		return frame
	end
	setfenv(assert(loadfile("src/config_window.lua")), env)()
	addon:OpenOptions()
	addon:SelectOptionsTab("tweaks", "staticPopup")
	local scroll = addon.optionsWindow.scroll
	local function Resize()
		scroll:SetWidth(scroll:GetWidth() - 40)
		scroll:GetScript("OnSizeChanged")(scroll)
	end
	for _, change in ipairs({
		function() client:SwitchProfile("Second") end,
		function() client:CopyProfile("Default") end,
		function() client:ResetProfile() end,
	}) do
		local draft = client.options.args.tweaks.args.staticPopup.args.dialogInput
		focus = input
		focus:SetText("UNCOMMITTED")
		Resize()
		Equal(focus, input, "Resize preserves focus")
		Equal(input:GetText(), "UNCOMMITTED", "Resize preserves typing")
		change()
		Equal(focus, nil, "Profile change drops focus")
		Equal(draft.get(), "", "Discard skips blur commit")
		Equal(input:GetText(), "", "Profile change clears editor")
	end
	local width = addon.optionsWindow.content:GetWidth()
	focus = input
	input:SetText("CONFIRM_RESET_INSTANCES")
	Resize()
	Resize()
	input:ClearFocus()
	client:RunTimers(0)
	Equal(client.options.args.tweaks.args.staticPopup.args.dialogInput.get(), "CONFIRM_RESET_INSTANCES", "Blur commits draft")
	Equal(addon.optionsWindow.content:GetWidth(), width - 80, "Blur applies the latest size")

	function addon.db:GetProfiles() return { self:GetCurrentProfile() } end
	function addon.db:ResetProfile() client:ResetProfile() end
	addon:SelectOptionsTab("profiles")
	local function RequestReset()
		for _, frame in ipairs(client.frames) do
			if frame.text and frame.text.value == "Reset" then
				frame:GetScript("OnClick")(frame)
				return client.accept
			end
		end
		error("Missing reset button")
	end
	local staleReset = RequestReset()
	client:CopyProfile("Default")
	addon.db.profile.killOnSight.alert.font.size = 41
	staleReset()
	Equal(addon.db.profile.killOnSight.alert.font.size, 41, "Copy invalidates pending same-name reset")
	RequestReset()()
	Equal(addon.db.profile.killOnSight.alert.font.size, 32, "A fresh confirmation resets the Profile")
end

local function ProfileBindings()
	local client = NewClient("Reviewer")
	local db, root = client.addon.db, client.options
	local profiles = root.args.profiles
	local function FontSize()
		return root.args.killOnSight.args.alerts.args.font.args.size
	end
	EnableBlacklist(client, true)
	FontSize().set(nil, 39)
	local source = db.profile
	local function Transition(change, expected, size, enabled)
		local form = root.args.blacklist.args.entryForm.args
		form.name.set(nil, "Medic-OtherRealm")
		form.reason.set(nil, "Unsaved")
		local page = client.addon.OptionsPages.Resolve("blacklist", "entries")
		Equal(page.entryForm.args.reason.get(), "Unsaved", "Reading the page preserves the draft")
		local input = root.args.tweaks.args.staticPopup.args.dialogInput
		local reason = root.args.killOnSight.args.characterEntry.args.reason
		input.set(nil, "OLD_DIALOG")
		reason.set(nil, "Old reason")
		change()
		input.set(nil, "LATE_EDIT")
		reason.set(nil, "Late edit")
		Equal(root.args.tweaks.args.staticPopup.args.dialogInput.get(), "", "Old dialog draft discarded")
		Equal(root.args.killOnSight.args.characterEntry.args.reason.get(), "", "Old reason discarded")
		Equal(root.args.profiles, profiles, "Profile operations remain registered")
		Equal(FontSize().get(), expected, "Font reads current Profile")
		FontSize().set(nil, size)
		Equal(db.profile.killOnSight.alert.font.size, size, "First edit reaches current Profile")
		Equal(source.killOnSight.alert.font.size, 39, "Original font is untouched")
		Equal(client:CharacterMenu("party1") ~= nil, enabled, "Runtime follows current Profile")
		Equal(root.args.blacklist.args.entryForm.args.name.get(), "", "Draft discarded")
		form.save.func()
		Equal(FindEntry(client, "Medic"), nil, "Old draft cannot be submitted")
	end
	client.units.party1 = { "Medic", "OtherRealm" }
	Transition(function() client:SwitchProfile("Second") end, 32, 40, false)
	Transition(function() client:CopyProfile("Default") end, 39, 41, true)
	Transition(function() client:ResetProfile() end, 32, 42, false)
end

local function PendingPlacement()
	local client = NewClient("Reviewer")
	local addon = client.addon
	local entries = addon.db.profile.moveFrames.entries
	entries.Panel = { name = "Panel", x = 10, y = 0, point = "CENTER", relativePoint = "CENTER" }
	local row = addon:GetMoveFramesPage().rows.framePlacementRows[1]
	row.edit()
	row.remove()
	local accept = client.accept
	client:SwitchProfile("Second")
	Equal(client.popup, nil, "Removal dialog dismissed")
	client:SwitchProfile("Default")
	local _, editor = addon:GetMoveFramesPage()
	Equal(editor, nil, "Editor remains closed")
	accept()
	assert(entries.Panel, "Returning to the original Profile revived a stale removal")

	local function RequestDiscard()
		local page = addon:GetMoveFramesPage()
		page.add.func()
		local _, draft = addon:GetMoveFramesPage()
		draft.name.set(nil, "Unsaved")
		page.rows.framePlacementRows[1].edit()
		Equal(client.popup, "CHANUI_DISCARD_FRAME_PLACEMENT", "Dirty draft needs confirmation")
		return client.accept
	end
	local discard = RequestDiscard()
	client:SwitchProfile("Second")
	Equal(client.popup, nil, "Discard dialog dismissed")
	client:SwitchProfile("Default")
	local current = RequestDiscard()
	discard()
	local _, draft = addon:GetMoveFramesPage()
	Equal(draft.name.get(), "Unsaved", "Old confirmation cannot discard a new draft")
	current()
	local _, selected = addon:GetMoveFramesPage()
	Equal(selected.name.get(), "Panel", "Current confirmation opens the saved placement")
end

local function NewGuildNetwork()
	local network = { time = 0, tickers = {}, packets = {}, clients = {}, sent = 0 }
	local guild = { name = "Adventurers", roster = {} }
	function network:AddClient(name, options)
		local client = NewClient(name, self, nil, nil, options)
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

local function NearbyNameUpdates()
	local client = NewGuildNetwork():AddClient("Reviewer")
	local addon = client.addon
	local monitoring = addon.configOptions.args.killOnSight.args.monitoring.args
	monitoring.active.set(nil, true)
	monitoring.enabled.set(nil, true)
	assert(addon:AddKillOnSightEntry("Scout", "character"))
	client.env.UnitIsEnemy = function() return true end
	client.units.arena1 = { "Scout" }
	client:Fire("UNIT_NAME_UPDATE", "arena1")
	Equal(#client.messages, 0, "Arena opponent outside Nearby Alerts scope")
	client.secret = "nameplate1"
	client.units.nameplate1 = { "Scout" }
	client:Fire("UNIT_NAME_UPDATE", "nameplate1")
	Equal(#client.messages, 0, "Restricted unit token cannot trigger an alert")
	client:Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
	Equal(#client.messages, 0, "Restricted nameplate token cannot trigger an alert")
	client.secret = {}
	for index, unit in ipairs({ "nameplate1", "target", "focus", "mouseover" }) do
		client.units[unit] = { "Scout" }
		client:Fire("UNIT_NAME_UPDATE", unit)
		Equal(#client.messages, index, "Readable name update on " .. unit)
		client.units[unit] = nil
		client:Fire("UNIT_NAME_UPDATE", unit)
	end
end

local function KillOnSightActivation()
	local network = NewGuildNetwork()
	local client = network:AddClient("Reviewer")
	local addon = client.addon
	local function Set(key, value)
		addon.configOptions.args.killOnSight.args.monitoring.args[key].set(nil, value)
	end
	local function Die(expected)
		client.dead = true
		client:Fire("PLAYER_DEAD")
		Equal(client:RunTimers(0), expected, "Death recap callbacks")
	end

	client.units.target = { "Scout" }
	assert(not client.menus.MENU_UNIT_TARGET)
	Die(0)
	Set("active", true)
	local actions = {}
	client.menus.MENU_UNIT_TARGET(nil, {
		CreateDivider = Noop,
		CreateButton = function(_, _, click) table.insert(actions, click) end,
	}, { unit = "target" })
	Equal(#actions, 1, "Menu without Nearby Alerts")
	actions[1]()
	Equal(#client.messages, 0, "Menu edits while monitoring is disabled")
	Set("deathPrompt", true)
	client.pvp = true
	Die(0)
	client.pvp = false
	Die(1)
	assert(client.prompt.shown)
	Equal(client.prompt.identity.text, "Attacker", "Death prompt without Nearby Alerts")
	Set("deathPrompt", false)
	assert(not client.prompt.shown)
	Equal(#network.tickers, 0, "Master does not grant consent")
	addon.configOptions.args.killOnSight.args.guildSync.args.enabled.set(nil, true)
	network:Advance(3)
	assert(network.sent > 0)
	Die(0)

	local settings = addon.db.profile.killOnSight
	settings.alert.sound = "Test Alert"
	addon.configOptions.args.killOnSight.args.guildSync.args.enabled.set(nil, false)
	network:Advance(1) -- Deliver the explicit withdrawal before checking master suspension.
	Set("enabled", true)
	Die(0)
	Set("enabled", true)
	Set("active", true)
	assert(addon:SetKillOnSightEntryReason(settings.entries[1], "New reason"))
	Equal(#client.messages, 1, "Setting reapplication and edits preserve alert history")
	client.units.target = nil
	client:Fire("PLAYER_TARGET_CHANGED")
	client.units.target = { "Scout" }
	client:Fire("PLAYER_TARGET_CHANGED")
	Equal(#client.messages, 2, "Returning target alerts once")
	Equal(#client.sounds, 1, "Edit preserves sound cooldown")
	Set("deathPrompt", true)
	addon.configOptions.args.killOnSight.args.guildSync.args.enabled.set(nil, true)
	local frameCount = #client.frames
	for cycle = 1, 2 do
		client:Fire("PLAYER_DEAD")
		Set("active", false)
		assert(not client.menus.MENU_UNIT_TARGET and not client.ChanUIKillOnSightAlert.shown)
		assert(settings.enabled and settings.deathPrompt)
		Equal(addon.configOptions.args.killOnSight.args.guildSync.args.enabled.get(), true, "Master keeps consent")
		client:Fire("PLAYER_TARGET_CHANGED")
		Die(0)
		Equal(client:RunTimers(5), 0, "Screen alert cancelled")
		local sent = network.sent
		network:Advance(8)
		Equal(network.sent, sent, "Master pauses sharing")
		Set("active", true)
		Equal(#client.frames, frameCount, "Re-enable reuses frames")
		Equal(#client.sounds, cycle + 1, "One sound on re-enable")
		Equal(#client.messages, cycle + 2, "One chat alert on re-enable")
		Die(1)
		Set("active", true)
		assert(client.prompt.shown)
	end

	client:SwitchProfile("Other")
	assert(not client.prompt.shown)
	client.prompt.actions.character.scripts.OnClick()
	Equal(#addon.db.profile.killOnSight.entries, 0, "Old prompt cannot write into new Profile")
	client:CopyProfile("Default")
	Die(1)
	client:CopyProfile("Default")
	assert(not client.prompt.shown)
	client:Fire("PLAYER_DEAD")
	client:ResetProfile()
	Die(0)
	assert(not client.menus.MENU_UNIT_TARGET and not client.ChanUIKillOnSightAlert.shown)
end

local function KillListEdits()
	local network = NewGuildNetwork()
	local reviewer = network:AddClient("Reviewer")
	local second = network:AddClient("Second")
	local first = network:AddClient("First")
	-- An old character entry has neither type nor author.
	first.addon.db.profile.killOnSight.entries[1] = { name = " Scout ", reason = "First report" }
	for _, client in ipairs(network.clients) do
		client.addon.db.profile.killOnSight.active = true
		client.addon:SetKillOnSightGuildSync(true)
	end
	local addon = reviewer.addon
	local settings = addon.db.profile.killOnSight
	settings.enabled, settings.alert.chat, settings.alert.screen.enabled = true, true, false
	settings.alert.sound = ""
	reviewer.units.target = { "Scout" }
	addon:UpdateKillOnSight()
	local function MenuActions()
		local buttons = {}
		reviewer.menus.MENU_UNIT_TARGET(nil, {
			CreateDivider = Noop,
			CreateButton = function(_, _, callback) buttons[#buttons + 1] = callback end,
		}, { unit = "target" })
		return buttons
	end
	reviewer.units.target[2] = reviewer.secret
	reviewer.targetGuild = "Watch"
	Equal(#MenuActions(), 1, "Restricted surname leaves only the readable guild action")
	reviewer.targetGuild, reviewer.units.target[2] = nil, nil
	local add = assert(MenuActions()[1])
	local rows = addon.GetKillOnSightEntries
	addon.GetKillOnSightEntries = function() error("Matching requested display rows") end
	reviewer.units.target[2] = reviewer.secret
	add()
	Equal(#reviewer.messages, 0, "Restricted surname prevents first-name matches")
	reviewer.units.target[2] = nil
	reviewer:Fire("PLAYER_TARGET_CHANGED")
	Equal(#reviewer.messages, 1, "Adding a visible target triggers a match")
	assert(addon:AddKillOnSightEntry("  SCOUT ", "character", "Personal"))
	local personal = settings.entries[1]
	local changes = reviewer.listChanges
	add()
	local form = addon.configOptions.args.killOnSight.args.characterEntry.args
	form.name.set(nil, "Scout")
	form.add.func()
	assert(not addon:AddKillOnSightEntry("Scout", "character", "Personal"))
	Equal(reviewer.listChanges, changes, "Repeated actions do not notify observers")
	Equal(personal.reason, "Personal", "Repeated menu add preserves reason")
	Equal(#MenuActions(), 0, "Menu hides an existing personal action")
	assert(addon:AddKillOnSightEntry("Scout", "guild", "Guild"))
	assert(second.addon:AddKillOnSightEntry("scout", "character", "Second report"))
	network:Advance(30)
	local function PeerEntries()
		return second.addon:GetKillOnSightGuildContributions()["reviewer-homerealm"].entries
	end
	Equal(#PeerEntries(), 2, "Only personal entries reach peers")
	Equal(PeerEntries()[1].reason, "Personal", "Peer sees personal reason")
	addon.GetKillOnSightEntries = rows
	local entries = addon:GetKillOnSightEntries()
	Equal(#entries, 2, "Character and guild remain distinct")
	local row = entries[1]
	Equal(row.details[1], "you · Personal", "Personal report first")
	Contains(row.details[2], "Original author unknown · Shared by First-HomeRealm · First report", "Legacy attribution")
	Contains(row.details[3], "Second-HomeRealm · Second report", "Independent author and reason")
	assert(addon:SetKillOnSightEntryReason(personal, ""))
	network:Advance(20)
	Equal(PeerEntries()[1].reason, "", "Explicit clearing reaches peers")
	local function CheckMatch(reason)
		reviewer.units.target = nil
		reviewer:Fire("PLAYER_TARGET_CHANGED")
		local count = #reviewer.messages
		reviewer.units.target = { "SCOUT" }
		reviewer:Fire("PLAYER_TARGET_CHANGED")
		Equal(#reviewer.messages, count + (reason and 1 or 0), "Match follows current reports")
		if reason then Contains(reviewer.messages[count + 1], reason, "Preferred available reason") end
	end
	CheckMatch("First report")
	assert(addon:RemoveKillOnSightEntry(personal))
	network:Advance(20)
	Equal(#PeerEntries(), 1, "Removing personal entry never echoes guild reports")
	Equal(PeerEntries()[1].type, "guild", "Only the guild remains personal")
	CheckMatch("First report")
	first.addon:SetKillOnSightGuildSync(false)
	network:Advance(20)
	CheckMatch("Second report")
	second.addon:SetKillOnSightGuildSync(false)
	network:Advance(20)
	CheckMatch(nil)
	local stale = settings.entries[1]
	reviewer:SwitchProfile("Other")
	assert(not addon:SetKillOnSightEntryReason(stale, "Stale"))
	assert(not addon:RemoveKillOnSightEntry(stale))
	Equal(stale.reason, "Guild", "Stale edits leave prior profile intact")
	Equal(#addon:GetKillOnSightEntries(), 0, "Profile change discards merged data")
end

local function KillListEditor()
	local network = NewGuildNetwork()
	local reviewer = network:AddClient("Reviewer")
	local publisher = network:AddClient("Publisher")
	for _, client in ipairs(network.clients) do
		client.addon.db.profile.killOnSight.active = true
		client.addon:SetKillOnSightGuildSync(true)
	end
	local env = reviewer.env
	local focus, pending
	env.GetCurrentKeyBoardFocus = function() return focus end
	local held = false
	env.IsMouseButtonDown = function() return held end
	env.C_Timer.NewTimer = function(_, callback)
		assert(not pending, "Only one redraw should be queued")
		pending = callback
		return { Cancel = function() pending = nil end }
	end
	local function Tick()
		local callback = pending
		pending = nil
		if callback then callback() end
	end
	local methods = {
		SetText = function(self, text) self.value = text end,
		GetText = function(self) return self.value end,
		GetWidth = function() return 800 end,
		GetHeight = function() return 22 end,
		GetStringHeight = function() return 14 end,
		ClearFocus = function(self)
			if focus ~= self then return end
			focus = nil
			if self.scripts.OnEditFocusLost then self.scripts.OnEditFocusLost(self) end
		end,
	}
	for _, method in ipairs({
		"SetPoint", "ClearAllPoints", "SetAllPoints", "SetSize", "SetWidth", "SetHeight", "SetColorTexture",
		"SetFont", "SetTextColor", "SetJustifyH", "SetWordWrap", "Show", "SetShown", "SetEnabled",
		"SetAutoFocus", "SetTextInsets", "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor", "RegisterForClicks",
	}) do methods[method] = Noop end
	local create = env.CreateFrame
	function env.CreateFrame()
		local frame = create()
		for key, method in pairs(methods) do frame[key] = method end
		return frame
	end
	methods.CreateTexture, methods.CreateFontString = env.CreateFrame, env.CreateFrame

	reviewer.addon:AddKillOnSightEntry("Scout", "character", "Personal")
	local editor = reviewer.ChanUIKillOnSightTable()
	editor:OnAcquire()
	editor.rows[2].editHit.scripts.OnClick()
	local detail = editor.rows[3]
	focus = detail.input
	focus:SetText("Draft")
	publisher.addon:AddKillOnSightEntry("Scout", "character", "Report")
	network:Advance(30)
	Equal(detail.input:GetText(), "Draft", "A report preserves the focused reason")
	focus:SetText("Personal")
	focus:ClearFocus()
	Tick()
	Contains(detail.reason:GetText(), "Report", "An unchanged blur displays the incoming report")
	focus = detail.input
	focus:SetText("Committed")
	held = true
	focus:ClearFocus()
	reviewer.addon:AddKillOnSightEntry("Archer", "character", "Other")
	Tick()
	Equal(editor.rows[2].reason:GetText(), "Personal", "Blur does not rebind the held row")
	Equal(editor.rows[2].name:GetText(), "Scout", "A held action keeps its target through the next frame")
	Equal(reviewer.addon.db.profile.killOnSight.entries[1].reason, "Committed", "Blur saves before release")
	held = false
	reviewer:Fire("GLOBAL_MOUSE_UP", "LeftButton")
	detail.remove.scripts.OnClick()
	Tick()
	Equal(editor.rows[2].name:GetText(), "Archer", "The first click removes Scout and shows the latest rows")
	Equal(#reviewer.addon.db.profile.killOnSight.entries, 1, "Only the pressed personal entry was removed")
	editor.rows[2].editHit.scripts.OnClick()
	focus = detail.input
	focus:SetText("Old Profile draft")
	reviewer:SwitchProfile("Another")
	Equal(focus, nil, "A Profile switch discards the separate editor's focus")
	Equal(editor.rows[2].name:GetText(), "No character entries", "An acquired editor follows the Profile")
	reviewer:SwitchProfile("Default")
	Equal(editor.rows[2].reason:GetText(), "Other", "Discarding the draft preserves the original reason")
	held = true
	reviewer.addon:AddKillOnSightEntry("Archer", "character", "Cancelled press")
	held = false
	reviewer:Fire("GLOBAL_MOUSE_UP", "LeftButton")
	Tick()
	Equal(editor.rows[2].reason:GetText(), "Cancelled press", "Releasing outside the action still refreshes")
	editor:OnRelease()
	reviewer.addon:AddKillOnSightEntry("Scout", "character", "Replacement")
	Equal(detail.input:GetText(), "", "Released editors stay unbound")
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

local function IndependentGuildSessions()
	local network = NewGuildNetwork()
	local recipient = network:AddClient("Reviewer")
	local publisher = network:AddClient("Reporter")
	for _, client in ipairs({ recipient, publisher }) do
		EnableBlacklist(client, true)
		Share(client, true)
		client.addon.db.profile.killOnSight.active = true
		client.addon:SetKillOnSightGuildSync(true)
	end

	local function Publish(reason)
		local existing = FindEntry(publisher, "Scout")
		assert(publisher.addon:SaveBlacklistEntry("Scout-OtherRealm", reason, existing and existing.personal))
		publisher.addon.db.profile.killOnSight.entries = {
			{ type = "character", name = "Enemy", reason = reason },
		}
		publisher.addon:KillOnSightGuildEntriesChanged()
	end
	local function CheckReports(reason)
		Equal(FindEntry(recipient, "Scout").contributions[1].reason, reason, "Blacklist snapshot")
		local cache = recipient.addon:GetKillOnSightGuildContributions()
		Equal(cache["reporter-homerealm"].entries[1].reason, reason, "Kill List snapshot")
	end
	Publish("Initial")
	network:Advance(20)
	recipient:Fire("CHAT_MSG_ADDON_LOGGED", "ChanUIKOS1", "W", "PARTY", "Reporter-HomeRealm")
	recipient:Fire("CHAT_MSG_ADDON_LOGGED", "ChanUIBL1", "W", "GUILD", "Reporter-HomeRealm")
	CheckReports("Initial")
	Publish(string.rep("x", 500))
	network:Advance(3)
	recipient.roster = { "Reviewer-HomeRealm", recipient.secret }
	network:Advance(10)
	CheckReports("Initial")
	Equal(select(4, recipient.addon:GetBlacklistGuildSyncSettings()), "Waiting for the guild roster.", "Blacklist waits")
	Equal(select(4, recipient.addon:GetKillOnSightGuildSyncSettings()), "Waiting for the guild roster.", "KOS waits")
	Publish("Latest")
	network:Advance(5)
	CheckReports("Initial")
	recipient.roster = nil
	network:Advance(70)
	CheckReports("Latest")

	Share(publisher, false)
	Publish("Kill List only")
	network:Advance(20)
	local cache = recipient.addon:GetKillOnSightGuildContributions()
	Equal(cache["reporter-homerealm"].entries[1].reason, "Kill List only", "KOS continues while Blacklist is paused")
	Equal(FindEntry(recipient, "Scout").contributions[1].reason, "Latest", "Pause retains earlier reports")
	publisher.addon:RemoveBlacklistEntry(FindEntry(publisher, "Scout").personal)
	Share(publisher, true)
	publisher.throttled = true
	publisher.addon:SetKillOnSightGuildSync(false)
	network:Advance(2)
	assert(cache["reporter-homerealm"], "Throttled withdrawal has not reached peers")
	publisher.addon:SetKillOnSightGuildSync(true)
	network:Advance(2)
	publisher.throttled = false
	network:Advance(1)
	Equal(cache["reporter-homerealm"], nil, "Retry withdraws before sharing again")
	network:Advance(20)
	Equal(FindEntry(recipient, "Scout"), nil, "Resume publishes a replacement empty Blacklist")
	publisher.addon:SetKillOnSightGuildSync(false)
	Publish("Blacklist only")
	network:Advance(20)
	Equal(cache["reporter-homerealm"], nil, "KOS remains off")
	Equal(FindEntry(recipient, "Scout").contributions[1].reason, "Blacklist only", "Blacklist continues without KOS")

	publisher.addon:SetKillOnSightGuildSync(true)
	local function StopDuringRetry(changeContext)
		publisher.throttled = true
		Publish("Pending")
		network:Advance(3)
		local sent = publisher.sent
		changeContext()
		publisher.throttled = false
		network:Advance(70)
		Equal(publisher.sent, sent, "Pending sends cannot cross contexts")
	end
	StopDuringRetry(function() publisher:SwitchProfile("Unconfigured") end)
	publisher:SwitchProfile("Default")
	StopDuringRetry(function()
		publisher.guild = { name = "Another Guild", roster = { "Reporter-HomeRealm" } }
		publisher:Fire("PLAYER_GUILD_UPDATE", "player")
	end)
end

if ... == "tests.allied_blacklist" then
	return {
		NewClient = NewClient, NewGuildNetwork = NewGuildNetwork, Noop = Noop,
		Equal = Equal, Contains = Contains, EnableBlacklist = EnableBlacklist,
		SaveEntry = SaveEntry, Share = Share, FindEntry = FindEntry,
	}
end

SettingsPages()
MatchAppearance("friendlist", "guildlist", "Friendlist", "Guildlist")
MatchAppearance("guildlist", "friendlist", "Guildlist", "Friendlist")
PartyWarnings()
PartyWarningsWithAnUnreadableMember()
PendingPlacement()
ProfileWindow()
ProfileBindings()
TargetMenu(false)
TargetMenu(true)
ContextMenuAndProfiles(false)
ContextMenuAndProfiles(true)
GuildSnapshots()
GuildRosterAuthority()
NearbyNameUpdates()
KillOnSightActivation()
KillListEdits()
KillListEditor()
KillOnSightGuildSnapshots()
IndependentGuildSessions()
print("Allied-player Blacklist regression checks passed")
