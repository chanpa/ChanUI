-- Run from the addon root with lua5.1 tests/guild_sync_actions.lua.
local H = require("tests.allied_blacklist")
local OpenWindow = require("tests.settings_window")
local Equal = H.Equal

local function NewGuildmates()
	local network = H.NewGuildNetwork()
	local player = network:AddClient("Reviewer", { realAceDB = true })
	local peer = network:AddClient("Reporter", { realAceDB = true })
	return network, player, peer
end

local function ChangeGuild(client, guild)
	client.guild = guild
	client:Fire("PLAYER_GUILD_UPDATE", "player")
	client:Fire("GUILD_ROSTER_UPDATE", false)
end

local features = {
	{
		key = "killOnSight", label = "Enable Guild Sync", paused = "Guild sync is off.",
		save = function(player) player.addon:AddKillOnSightEntry("Sentinel", "character", "Private reason") end,
		reason = function(peer)
			local entry = peer.addon:GetKillOnSightEntries()[1]
			return entry and entry.reason
		end,
	},
	{
		key = "blacklist", label = "Share with current guild", paused = "Guild sync is paused.",
		save = function(player) H.SaveEntry(player, "Scout-HomeRealm", "Private reason") end,
		reason = function(peer)
			local entry = H.FindEntry(peer, "Scout")
			return entry and entry.contributions[1].reason
		end,
	},
}

local function Settings(client, feature)
	return client.options.args[feature.key].args
end

local function FirstOptIn(feature)
	local network, player, peer = NewGuildmates()
	local former = network:AddClient("Former", { realAceDB = true })
	local first = player.guild
	local second = { name = "Other", roster = { "Reviewer-HomeRealm", "Reporter-HomeRealm" } }
	ChangeGuild(peer, second)
	for _, client in ipairs(network.clients) do
		Settings(client, feature).monitoring.args.active.set(nil, true)
		if client ~= player then Settings(client, feature).guildSync.args.enabled.set(nil, true) end
	end
	feature.save(player)
	local window = OpenWindow(player)
	player.addon:SelectOptionsTab(feature.key, "settings")
	if feature.key == "killOnSight" then
		assert(not window:Sibling("Alert for nearby list matches", "Button").mark:IsShown())
	end
	local toggle = window:Sibling(feature.label, "Button")
	assert(window:FindLabel("Adventurers · " .. feature.paused))
	local release = window:Press(toggle)
	first.roster = { "Former-HomeRealm" }
	player.guild = second
	player:Fire("PLAYER_GUILD_UPDATE", "player")
	assert(window:FindLabel("Other · " .. feature.paused), "The displayed guild follows membership before first opt-in")
	assert(toggle:IsEnabled() and not toggle.mark:IsShown())
	release()
	network:Advance(20)
	Equal(feature.reason(peer), nil, "A held press cannot opt in the new guild")
	player.roster = { "Reviewer-HomeRealm", player.secret }
	window:Click(toggle)
	assert(toggle.mark:IsShown() and window:FindLabel("Other · Waiting for the guild roster."))
	window:Click(window:Button("×"))
	network:Advance(20)
	Equal(feature.reason(peer), nil, "Closing Settings cannot bypass roster verification")
	player.roster = nil
	network:Advance(20)
	Equal(feature.reason(peer), "Private reason", "Only a fresh opt-in shares with the new guild")
	Equal(feature.reason(former), nil, "The old guild receives no reason")
	player.addon:OpenOptions()
	assert(window:FindLabel("Other · Guild sync is active.") and toggle.mark:IsShown())
end

local function DelayedMembership(feature)
	local network, player = NewGuildmates()
	local guild = player.guild
	Settings(player, feature).monitoring.args.active.set(nil, true)
	local window = OpenWindow(player)
	player.addon:SelectOptionsTab(feature.key, "settings")
	local toggle = window:Sibling(feature.label, "Button")
	local purge = feature.key == "blacklist" and window:Button("Purge received entries")
	local function Waiting()
		assert(window:FindLabel("Waiting for guild information.") and window:FindLabel("Requires guild information"))
		assert(not toggle:IsEnabled() and not toggle.mark:IsShown())
		if purge then assert(not purge:IsEnabled()) end
	end
	local release = window:Press(toggle)
	player.guild = nil
	player:Fire("PLAYER_GUILD_UPDATE", "player")
	Waiting()
	player.guild = { roster = guild.roster }
	player:Fire("PLAYER_GUILD_UPDATE", "player")
	Waiting()
	player.guild.name = player.secret
	player:Fire("GUILD_ROSTER_UPDATE", true)
	Waiting()
	player.guild = guild
	player:Fire("GUILD_ROSTER_UPDATE", false)
	assert(window:FindLabel("Adventurers · " .. feature.paused), "Roster events recover delayed guild information")
	assert(not window:FindLabel("Requires guild information"))
	assert(toggle:IsEnabled() and not toggle.mark:IsShown())
	if purge then assert(purge:IsEnabled()) end
	release()
	network:Advance(20)
	assert(not toggle.mark:IsShown(), "A held press expires even when the same guild returns")

	player:SwitchProfile("Unconfigured")
	assert(not toggle:IsEnabled() and not toggle.mark:IsShown())
	ChangeGuild(player, nil)
	Waiting()
	player:CopyProfile("Default")
	Waiting()
	ChangeGuild(player, guild)
	assert(window:FindLabel("Adventurers · " .. feature.paused))
	assert(toggle:IsEnabled() and not toggle.mark:IsShown(), "Copied settings recover without consent")
	player:ResetProfile()
	ChangeGuild(player, { name = "Other", roster = guild.roster })
	assert(window:FindLabel("Other · " .. feature.paused) and not toggle:IsEnabled())
	if purge then assert(purge:IsEnabled(), "A paused Blacklist leaves purge available after reset") end
	network:Advance(20)
	Equal(player.sent or 0, 0, "Restoring guild information cannot start a transfer")
end

local function EditingDuringRosterUpdates()
	local _, player = NewGuildmates()
	player.options.args.killOnSight.args.monitoring.args.active.set(nil, true)
	local window = OpenWindow(player)
	player.addon:SelectOptionsTab("killOnSight", "settings")
	local offset = window:Sibling("Relative X position", "EditBox")
	local scroll = player.addon.optionsWindow.scroll
	scroll:SetVerticalScroll(150)
	offset:SetFocus()
	offset:SetText("-")
	player.guild = { name = "Other", roster = player.guild.roster }
	player:Fire("PLAYER_GUILD_UPDATE", "party1")
	player:Fire("PLAYER_GUILD_UPDATE", player.secret)
	assert(window:FindLabel("Adventurers · Guild sync is off."), "Ignore other units and unreadable events")
	player:Fire("PLAYER_GUILD_UPDATE", "player")
	player:Fire("GUILD_ROSTER_UPDATE", false)
	assert(window:FindLabel("Other · Guild sync is off."))
	Equal(player.env.GetCurrentKeyBoardFocus(), offset, "Guild updates preserve focus")
	Equal(offset:GetText(), "-", "Guild updates preserve a partial number")
	Equal(scroll:GetVerticalScroll(), 150, "Guild updates preserve the page position")
end

local function StaleOptIn(feature)
	local network, player, peer = NewGuildmates()
	local first = player.guild
	local second = { name = "Other", roster = first.roster }
	ChangeGuild(peer, second)
	for _, client in ipairs(network.clients) do
		Settings(client, feature).monitoring.args.active.set(nil, true)
	end
	Settings(peer, feature).guildSync.args.enabled.set(nil, true)
	feature.save(player)
	local window = OpenWindow(player)
	player.addon:SelectOptionsTab(feature.key, "settings")
	assert(window:FindLabel("Adventurers · " .. feature.paused))
	local toggle = window:Sibling(feature.label, "Button")
	assert(not toggle.mark:IsShown())

	player.guild = second -- The guild event has not arrived yet.
	window:Click(toggle)
	network:Advance(20)
	Equal(feature.reason(peer), nil, "A stale opt-in cannot send a reason to a new guild")
	assert(window:FindLabel("Other · " .. feature.paused))
	assert(not toggle.mark:IsShown())
	player.roster = { "Reviewer-HomeRealm", player.secret }
	window:Click(toggle)
	assert(toggle.mark:IsShown())
	assert(window:FindLabel("Other · Waiting for the guild roster."))
	network:Advance(20)
	Equal(feature.reason(peer), nil, "Even a fresh opt-in waits for roster verification")
	player.roster = nil
	network:Advance(20)
	Equal(feature.reason(peer), "Private reason", "A fresh choice shares with the verified guild")
	assert(window:FindLabel("Other · Guild sync is active."))
	ChangeGuild(player, first)
	assert(not Settings(player, feature).guildSync.args.enabled.get())
end

local function StaleOptOut(feature)
	local network, player, peer = NewGuildmates()
	local first = player.guild
	local second = { name = "Other", roster = first.roster }
	for _, client in ipairs(network.clients) do
		Settings(client, feature).monitoring.args.active.set(nil, true)
		ChangeGuild(client, second)
		Settings(client, feature).guildSync.args.enabled.set(nil, true)
	end
	feature.save(player)
	network:Advance(20)
	Equal(feature.reason(peer), "Private reason", "Second guild was authorized")
	ChangeGuild(player, first)
	Settings(player, feature).guildSync.args.enabled.set(nil, true)
	network:Advance(20)
	local window = OpenWindow(player)
	player.addon:SelectOptionsTab(feature.key, "settings")
	local toggle = window:Sibling(feature.label, "Button")
	assert(window:FindLabel("Adventurers · Guild sync is active."))
	assert(toggle.mark:IsShown())

	player.guild = second
	window:Click(toggle)
	ChangeGuild(player, second)
	network:Advance(20)
	assert(toggle.mark:IsShown(), "A stale opt-out cannot revoke the second guild's consent")
	assert(window:FindLabel("Other · Guild sync is active."))
	Equal(feature.reason(peer), "Private reason", "A stale opt-out leaves the peer's copy intact")
	local release = window:Press(toggle)
	player:Fire("PLAYER_GUILD_UPDATE", "player")
	player:Fire("GUILD_ROSTER_UPDATE")
	release()
	network:Advance(20)
	assert(not toggle.mark:IsShown(), "Roster activity cannot interrupt an unchanged decision")
	Equal(feature.reason(peer), feature.key == "blacklist" and "Private reason" or nil, "Withdrawal respects the list's policy")
	ChangeGuild(player, first)
	assert(Settings(player, feature).guildSync.args.enabled.get(), "The first guild stays authorized")
end

local function ReboundSwitch(feature)
	local network, player, peer = NewGuildmates()
	local first = player.guild
	first.club = "1001"
	local second = { name = first.name, club = "1002", roster = first.roster }
	for _, client in ipairs(network.clients) do
		client.env.C_Club = { GetGuildClubId = function() return client.guild.club end }
		Settings(client, feature).monitoring.args.active.set(nil, true)
	end
	ChangeGuild(peer, second)
	Settings(peer, feature).guildSync.args.enabled.set(nil, true)
	feature.save(player)
	player:SwitchProfile("Copy")
	Settings(player, feature).monitoring.args.active.set(nil, true)
	player:SwitchProfile("Default")
	local window = OpenWindow(player)
	player.addon:SelectOptionsTab(feature.key, "settings")

	-- Identical captions must not turn a late guild event into consent.
	player.guild = second
	window:Click(window:Sibling(feature.label, "Button"))
	network:Advance(20)
	Equal(feature.reason(peer), nil, "The guild ID matters even before a rebind")
	assert(not window:Sibling(feature.label, "Button").mark:IsShown())
	ChangeGuild(player, first)
	player.addon:RefreshOptionsWindow()

	-- A queued handler must also expire on rebind even if membership changes back.
	local original = window:Sibling(feature.label, "Button")
	local delayed = original:GetScript("OnClick")
	ChangeGuild(player, second)
	player.guild = first
	delayed(original, "LeftButton", false)
	assert(not Settings(player, feature).guildSync.args.enabled.get(), "A retired handler cannot revive an earlier decision")
	player.addon:RefreshOptionsWindow()

	local function PressThen(change, why)
		local release = window:Press(window:Sibling(feature.label, "Button"))
		change()
		release()
		network:Advance(20)
		local toggle = window:Sibling(feature.label, "Button")
		assert(toggle:IsEnabled() and not toggle.mark:IsShown(), why)
		Equal(feature.reason(peer), nil, why)
	end
	PressThen(function()
		ChangeGuild(player, second)
		player.addon:RefreshOptionsWindow()
	end, "Matching guild labels cannot authorize a different guild")
	PressThen(function() player:SwitchProfile("Copy") end, "A held press cannot opt in a different Profile")
	PressThen(function() player:CopyProfile("Default") end, "A held press cannot opt in a same-name copy")
	PressThen(function()
		player:ResetProfile()
		Settings(player, feature).monitoring.args.active.set(nil, true)
		player.addon:RefreshOptionsWindow()
	end, "A held press cannot opt in a same-name reset")
end

local function UnavailableActions(feature)
	local network, player, peer = NewGuildmates()
	local guild = player.guild
	for _, client in ipairs(network.clients) do
		Settings(client, feature).monitoring.args.active.set(nil, true)
	end
	Settings(peer, feature).guildSync.args.enabled.set(nil, true)
	feature.save(player)
	local window = OpenWindow(player)
	player.addon:SelectOptionsTab(feature.key, "settings")
	local toggle = window:Sibling(feature.label, "Button")
	local function Unavailable(change, restore)
		change()
		window:Click(toggle)
		assert(window:FindLabel("Waiting for guild information."))
		assert(window:FindLabel("Requires guild information"))
		assert(not toggle:IsEnabled() and not toggle.mark:IsShown())
		if feature.key == "blacklist" then assert(not window:Button("Purge received entries"):IsEnabled()) end
		restore()
		player:Fire("GUILD_ROSTER_UPDATE", false)
		assert(toggle:IsEnabled() and not toggle.mark:IsShown())
	end
	Unavailable(function() player.guild = nil end, function() player.guild = guild end)
	Unavailable(function() guild.name = player.secret end, function() guild.name = "Adventurers" end)
	Unavailable(function()
		player.env.C_Club = { GetGuildClubId = function() return player.secret end }
	end, function() player.env.C_Club = nil end)
	local getGuildInfo = player.env.GetGuildInfo
	Unavailable(function()
		player.env.GetGuildInfo = function() return guild.name, nil, nil, player.secret end
	end, function() player.env.GetGuildInfo = getGuildInfo end)

	Settings(player, feature).monitoring.args.active.set(nil, false)
	window:Click(toggle)
	assert(not toggle:IsEnabled() and not toggle.mark:IsShown(), "A disabled master prevents stale opt-in")
	Settings(player, feature).monitoring.args.active.set(nil, true)
	network:Advance(20)
	Equal(feature.reason(peer), nil, "Unavailable actions never publish a personal reason")
end

local function DisplayLifetime()
	local _, player = NewGuildmates()
	local window = OpenWindow(player)
	local function CheckListeners(expected)
		for _, event in ipairs({ "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE" }) do
			local count = player.events[event] and 1 or 0
			for _, frame in ipairs(player.frames) do
				if frame.events[event] then count = count + 1 end
			end
			Equal(count, expected, event .. " subscriptions with both features off")
		end
	end
	CheckListeners(0)
	player.addon:SelectOptionsTab("killOnSight", "settings")
	CheckListeners(1)
	player.addon:SelectOptionsTab("blacklist", "settings")
	CheckListeners(1)
	player.addon:SelectOptionsTab("blacklist", "entries")
	CheckListeners(0)
	player.addon:SelectOptionsTab("blacklist", "settings")
	window:Click(window:Button("×"))
	CheckListeners(0)
	ChangeGuild(player, { name = "Other", roster = player.guild.roster })
	player.addon:OpenOptions()
	CheckListeners(1)
	assert(window:FindLabel("Other · Guild sync is paused."))
	assert(window:FindLabel("Requires Blacklist"))
	assert(window:Button("Purge received entries"):IsEnabled())
end

local function PausedEntries()
	local network, player, peer = NewGuildmates()
	for _, client in ipairs(network.clients) do
		H.EnableBlacklist(client, true)
		H.Share(client, true)
	end
	H.SaveEntry(peer, "Scout-HomeRealm", "First guild")
	H.SaveEntry(player, "Local-HomeRealm", "Personal")
	network:Advance(30)
	H.Share(player, false)
	H.EnableBlacklist(player, false)
	peer.online = false
	local first = player.guild
	local window = OpenWindow(player)
	player.addon:SelectOptionsTab("blacklist", "entries")
	local reason = "Reporter-HomeRealm · First guild"
	assert(window:FindLabel(reason))
	local draft = window:Sibling("Character name", "EditBox")
	draft:SetFocus()
	draft:SetText("Unfinished")
	local scroll = player.addon.optionsWindow.scroll
	scroll:SetVerticalScroll(10)
	ChangeGuild(player, { name = "Other", roster = first.roster })
	assert(not window:FindLabel(reason) and not window:FindLabel("Scout-HomeRealm"), "A former guild's rows disappear")
	assert(window:FindLabel("Personal entry · Personal"), "Personal reports stay visible during a guild change")
	Equal(player.env.GetCurrentKeyBoardFocus(), draft, "Refreshing reports preserves editor focus")
	Equal(draft:GetText(), "Unfinished", "A guild event leaves the draft alone")
	Equal(scroll:GetVerticalScroll(), 10, "A guild event preserves the list offset")
	player.guild = first
	player:Fire("GUILD_ROSTER_UPDATE", true)
	assert(window:FindLabel(reason), "The paused contribution returns with the original guild")
	ChangeGuild(player, nil)
	assert(not window:FindLabel(reason), "Leaving a guild also hides its reports")
	draft:ClearFocus()
	player.addon:SelectOptionsTab("profiles")
	local getGuildInfo = player.env.GetGuildInfo
	player.env.GetGuildInfo = function() error("Closed Entries should stop reading membership") end
	ChangeGuild(player, first)
	player.env.GetGuildInfo = getGuildInfo
	player.addon:SelectOptionsTab("blacklist", "entries")
	assert(window:FindLabel(reason))
	window:Click(window:Button("×"))
	player.env.GetGuildInfo = function() error("Hidden Entries should stop reading membership") end
	ChangeGuild(player, nil)
end

local function StalePurge()
	local network, player, peer = NewGuildmates()
	local first = player.guild
	local second = { name = "Other", roster = first.roster }
	H.EnableBlacklist(player, true)
	H.EnableBlacklist(peer, true)
	H.SaveEntry(player, "Local-HomeRealm", "Personal report")
	H.SaveEntry(peer, "Scout-HomeRealm", "First guild")
	H.Share(player, true)
	H.Share(peer, true)
	network:Advance(20)
	H.Share(player, false)
	H.Share(peer, false)
	ChangeGuild(player, second)
	ChangeGuild(peer, second)
	assert(peer.addon:SaveBlacklistEntry("Scout-HomeRealm", "Second guild", H.FindEntry(peer, "Scout").personal))
	H.Share(player, true)
	H.Share(peer, true)
	network:Advance(20)
	local window = OpenWindow(player)
	player.addon:SelectOptionsTab("blacklist", "settings")
	local purge = window:Button("Purge received entries")
	local toggle = window:Sibling("Share with current guild", "Button")
	assert(not purge:IsEnabled(), "Purge is unavailable while sharing")
	H.EnableBlacklist(player, false)
	ChangeGuild(player, first)
	assert(not toggle.mark:IsShown() and purge:IsEnabled(), "First guild is paused")
	ChangeGuild(player, second)
	assert(window:FindLabel("Other · Enable the Allied-player Blacklist to sync."))
	assert(toggle.mark:IsShown() and not toggle:IsEnabled() and not purge:IsEnabled(), "Second guild remains opted in")
	H.EnableBlacklist(player, true)
	player:Fire("GUILD_ROSTER_UPDATE", false)
	window:Click(toggle)
	H.EnableBlacklist(player, false)
	ChangeGuild(player, first)
	assert(window:FindLabel("Adventurers · Guild sync is paused."))
	assert(window:FindLabel("Requires Blacklist"))
	assert(purge:IsEnabled(), "The master is optional for purge")
	Equal(H.FindEntry(player, "Scout").contributions[1].reason, "First guild", "First guild retained")

	local release = window:Press(purge)
	ChangeGuild(player, second)
	assert(window:FindLabel("Other · Guild sync is paused.") and window:FindLabel("Requires Blacklist"))
	assert(purge:IsEnabled() and not toggle:IsEnabled() and not toggle.mark:IsShown())
	release()
	Equal(H.FindEntry(player, "Scout").contributions[1].reason, "Second guild", "Membership events cancel a held purge")
	ChangeGuild(player, first)
	player.guild = second
	Equal(H.FindEntry(player, "Scout").contributions[1].reason, "Second guild", "Second guild retained")
	window:Click(purge)
	assert(H.FindEntry(player, "Scout"), "An old purge cannot erase the new guild's report")
	assert(window:FindLabel("Other · Guild sync is paused."))
	release = window:Press(purge)
	player:SwitchProfile("Copy")
	player:CopyProfile("Default")
	release()
	assert(H.FindEntry(player, "Scout"), "A held purge cannot clear a different Profile")
	release = window:Press(purge)
	player:CopyProfile("Default")
	release()
	assert(H.FindEntry(player, "Scout"), "A held purge cannot clear a same-name replacement")
	player:SwitchProfile("Default")

	release = window:Press(purge)
	H.EnableBlacklist(player, true)
	H.Share(player, true)
	release()
	assert(H.FindEntry(player, "Scout") and not purge:IsEnabled(), "Resuming sync cancels a held purge")
	H.Share(player, false)
	H.EnableBlacklist(player, false)
	player.addon:RefreshOptionsWindow()
	window:Click(purge)
	Equal(H.FindEntry(player, "Scout"), nil, "A fresh purge removes the displayed guild's report")
	Equal(H.FindEntry(player, "Local").personal.reason, "Personal report", "Purge preserves personal reports")
	player:SwitchProfile("Copy")
	Equal(H.FindEntry(player, "Scout").contributions[1].reason, "Second guild", "Purge preserves other Profiles")
	player:SwitchProfile("Default")
	ChangeGuild(player, first)
	Equal(H.FindEntry(player, "Scout").contributions[1].reason, "First guild", "Purge preserves other guilds")
end

DisplayLifetime()
PausedEntries()
EditingDuringRosterUpdates()
StalePurge()
for _, feature in ipairs(features) do
	FirstOptIn(feature)
	DelayedMembership(feature)
	StaleOptIn(feature)
	StaleOptOut(feature)
	ReboundSwitch(feature)
	UnavailableActions(feature)
end
print("Guild Sync actions passed")
