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
	client:Fire("GUILD_ROSTER_UPDATE")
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
	player.addon:RefreshOptionsWindow()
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
		player.addon:RefreshOptionsWindow()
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
	assert(not purge:IsEnabled(), "Purge is unavailable while sharing")
	window:Click(window:Sibling("Share with current guild", "Button"))
	H.EnableBlacklist(player, false)
	ChangeGuild(player, first)
	player.addon:RefreshOptionsWindow()
	assert(window:FindLabel("Adventurers · Guild sync is paused."))
	assert(window:FindLabel("Requires Blacklist"))
	assert(purge:IsEnabled(), "The master is optional for purge")
	Equal(H.FindEntry(player, "Scout").contributions[1].reason, "First guild", "First guild retained")

	player.guild = second
	Equal(H.FindEntry(player, "Scout").contributions[1].reason, "Second guild", "Second guild retained")
	window:Click(purge)
	assert(H.FindEntry(player, "Scout"), "An old purge cannot erase the new guild's report")
	assert(window:FindLabel("Other · Guild sync is paused."))
	local release = window:Press(purge)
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

StalePurge()
for _, feature in ipairs(features) do
	StaleOptIn(feature)
	StaleOptOut(feature)
	ReboundSwitch(feature)
	UnavailableActions(feature)
end
print("Guild Sync actions passed")
