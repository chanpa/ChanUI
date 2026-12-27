-- Run from the addon root with lua5.1 tests/guild_sync_dialog.lua.
local H = require("tests.allied_blacklist")
local Equal = H.Equal

local function NewGuildmates()
	local network = H.NewGuildNetwork()
	local player = network:AddClient("Reviewer", { realAceDB = true, beforeLoad = require("tests.ace_config") })
	local peer = network:AddClient("Reporter", { realAceDB = true })
	return network, player, peer
end

local function OpenSettings(player, key)
	player:ReadDialog()
	player.dialog:Open("ChanUI")
	player:SelectDialog(key)
	player.window:Open()
	player.addon:SelectOptionsTab(key, "settings")
end

local function InitialSettings()
	local _, player = NewGuildmates()
	OpenSettings(player, "blacklist")
	local toggle = player:DialogWidget("blacklist.guildSync.enabled")
	assert(toggle.disabled and not toggle:GetValue(), "Sharing starts off while the Blacklist is disabled")
	H.Contains(toggle.desc:GetText(), "Requires Blacklist", "AceConfig names the required master")
	assert(player.window:FindLabel("Requires Blacklist"))
	local status = "Adventurers · Guild sync is paused."
	Equal(player:DialogWidget("blacklist.guildSync.status").label:GetText(), status, "AceConfig shows the current guild")
	assert(player.window:FindLabel(status))
	assert(player:DialogWidget("blacklist.guildSync.purge").frame:IsEnabled(), "A paused guild allows purge")
end

local function DisplayLifetime()
	local network, player = NewGuildmates()
	local window, guild = player.window, player.guild
	local function CheckListeners(expected)
		for _, event in ipairs({ "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE" }) do
			local count = 0
			for _, frame in ipairs(player.frames) do
				if frame.events[event] then count = count + 1 end
			end
			Equal(count, expected, event .. " subscriptions with both masters off")
		end
	end
	local getGuildInfo = player.env.GetGuildInfo
	player.env.GetGuildInfo = function() error("Hidden Guild Sync settings should not query the player's guild") end
	player:ReadDialog()
	player.dialog:Open("ChanUI")
	player:SelectDialog("profiles")
	player.env.LibStub("AceConfigRegistry-3.0"):NotifyChange("ChanUI")
	player:UpdateDialog()
	player.env.GetGuildInfo = getGuildInfo
	CheckListeners(0)
	OpenSettings(player, "blacklist")
	CheckListeners(1)
	local function Waiting()
		local toggle = player:DialogWidget("blacklist.guildSync.enabled")
		H.Contains(toggle.desc:GetText(), "Requires guild information", "Missing guild disables the AceConfig switch")
		assert(toggle.disabled and not toggle:GetValue())
		Equal(player:DialogWidget("blacklist.guildSync.status").label:GetText(), "Waiting for guild information.", "Waiting")
		assert(player:DialogWidget("blacklist.guildSync.purge").disabled, "Purge needs a readable guild")
		assert(window:FindLabel("Requires guild information") and window:FindLabel("Waiting for guild information."))
		assert(not window:Button("Purge received entries"):IsEnabled())
	end
	player.guild = nil
	player:Fire("PLAYER_GUILD_UPDATE", "player")
	Waiting()
	player.guild = { name = player.secret, roster = guild.roster }
	player:Fire("GUILD_ROSTER_UPDATE", false)
	Waiting()
	window:Click(window:Button("×"))
	CheckListeners(1)
	player.guild = guild
	player:Fire("GUILD_ROSTER_UPDATE", true)
	Equal(player:DialogWidget("blacklist.guildSync.status").label:GetText(), "Adventurers · Guild sync is paused.", "Roster recovery")
	assert(not player:DialogWidget("blacklist.guildSync.purge").disabled)
	local tabs = player.dialog.OpenFrames.ChanUI.children[1]
	tabs:SelectTab("socials")
	CheckListeners(0)
	player.guild = { name = "Other", roster = guild.roster }
	player:Fire("PLAYER_GUILD_UPDATE", "player")
	tabs:SelectTab("killOnSight")
	CheckListeners(1)
	Equal(player:DialogWidget("killOnSight.guildSync.status").label:GetText(), "Other · Guild sync is off.", "Newly visible tab")
	window:Open()
	player.dialog:Close("ChanUI")
	player:UpdateDialog()
	CheckListeners(1)
	player.guild = guild
	player:Fire("PLAYER_GUILD_UPDATE", "player")
	assert(window:FindLabel("Adventurers · Guild sync is paused."))
	window:Click(window:Button("×"))
	CheckListeners(0)
	network:Advance(20)
	Equal(network.sent, 0, "Opening, refreshing and closing either view never starts a transfer")
end

local function EnableLists(client)
	for _, key in ipairs({ "killOnSight", "blacklist" }) do
		client.options.args[key].args.monitoring.args.active.set(nil, true)
	end
end

local function PreparePeers(player, peer)
	EnableLists(player)
	EnableLists(peer)
	peer.options.args.killOnSight.args.guildSync.args.enabled.set(nil, true)
	H.Share(peer, true)
	player.addon:AddKillOnSightEntry("Sentinel", "character", "Private target")
	H.SaveEntry(player, "Scout-HomeRealm", "Private report")
end

local function HeldOptIn(key)
	local network, player, peer = NewGuildmates()
	local first = player.guild
	first.club = "1001"
	local second = { name = first.name, club = "1002", roster = first.roster }
	for _, client in ipairs(network.clients) do
		client.env.C_Club = { GetGuildClubId = function() return client.guild.club end }
	end
	peer.guild = second
	PreparePeers(player, peer)
	player:SwitchProfile("Second")
	player:CopyProfile("Default")
	player:SwitchProfile("Default")
	OpenSettings(player, key)
	local path = key .. ".guildSync.enabled"
	local function PressThen(change, why)
		local control = player:DialogWidget(path)
		local release = player.window:Press(control.frame)
		change()
		player:UpdateDialog()
		Equal(player:DialogWidget(path).frame, control.frame, "Exercise the same pooled AceGUI button")
		release()
		network:Advance(20)
		Equal(#peer.addon:GetKillOnSightEntries(), 0, why .. " (Kill List)")
		Equal(H.FindEntry(peer, "Scout"), nil, why .. " (Blacklist)")
		local toggle = player:DialogWidget(path)
		assert(not toggle.disabled and not toggle:GetValue(), why)
	end
	PressThen(function()
		player.guild = second
		player:Fire("PLAYER_GUILD_UPDATE", "player")
	end, "A new club with the same guild name needs a fresh opt-in")
	PressThen(function() player:SwitchProfile("Second") end, "A held press cannot opt in a different Profile")
	PressThen(function() player:CopyProfile("Default") end, "A held press cannot opt in a same-name copy")
	PressThen(function()
		player:ResetProfile()
		EnableLists(player)
	end, "A held press cannot opt in a same-name reset")
end

local function HeldMaster(key, standalone)
	local network, player, peer = NewGuildmates()
	player:SwitchProfile("Second")
	for _, client in ipairs({ player, peer }) do
		local args = client.options.args[key].args
		args.monitoring.args.active.set(nil, true)
		args.guildSync.args.enabled.set(nil, true)
	end
	network:Advance(30)
	player.options.args[key].args.monitoring.args.active.set(nil, false)
	if key == "blacklist" then
		H.SaveEntry(player, "Scout-HomeRealm", "While disabled")
	else
		player.addon:AddKillOnSightEntry("Scout", "character", "While disabled")
	end
	local function PeerReport()
		if key == "blacklist" then return H.FindEntry(peer, "Scout") end
		return peer.addon:GetKillOnSightEntries()[1]
	end
	player:SwitchProfile("Default")
	OpenSettings(player, key)
	local function Master()
		if standalone then return player.addon.optionsWindow.switches[key == "blacklist" and 4 or 3] end
		return player:DialogWidget(key .. ".monitoring.active").frame
	end
	local release = player.window:Press(Master())
	player:SwitchProfile("Second")
	player:UpdateDialog()
	release()
	network:Advance(40)
	Equal(PeerReport(), nil, "A held " .. key .. " master cannot resume another Profile's sharing")
	assert(not player.options.args[key].args.monitoring.args.active.get(), "The destination remains disabled")
	player.window:Click(Master())
	network:Advance(40)
	assert(PeerReport(), "A fresh master click resumes the destination's existing consent")
end

local function StaleClick(key)
	local network, player, peer = NewGuildmates()
	local first = player.guild
	peer.guild = { name = "Other", roster = first.roster }
	PreparePeers(player, peer)
	OpenSettings(player, key)
	local path = key .. ".guildSync.enabled"
	local old = player:ReadDialog()[key].args.guildSync.args.enabled
	player.guild = peer.guild -- The click arrives before PLAYER_GUILD_UPDATE.
	player.window:Click(player:DialogWidget(path).frame)
	old.set(nil, true)
	network:Advance(20)
	Equal(#peer.addon:GetKillOnSightEntries(), 0, "A stale opt-in cannot send a private target")
	Equal(H.FindEntry(peer, "Scout"), nil, "A stale opt-in cannot send a private report")
	local toggle = player:DialogWidget(path)
	assert(not toggle:GetValue(), "A stale click cannot opt in the new guild")
	local status = "Other · " .. (key == "blacklist" and "Guild sync is paused." or "Guild sync is off.")
	Equal(player:DialogWidget(key .. ".guildSync.status").label:GetText(), status, "AceConfig refreshes on a rejected click")
	assert(player.window:FindLabel(status), "Both views show the new guild")

	player.guild = { name = player.secret, roster = first.roster }
	player.window:Click(toggle.frame)
	assert(player:DialogWidget(path).disabled, "An unreadable name prevents action")
	assert(player.window:FindLabel("Requires guild information"), "Both views explain the rejected action")
end

local function ShareAndPause(key)
	local network, player, peer = NewGuildmates()
	PreparePeers(player, peer)
	peer.addon:AddKillOnSightEntry("Witness", "character", "Peer target")
	H.SaveEntry(peer, "Witness-HomeRealm", "Peer report")
	OpenSettings(player, key)
	local window = player.window
	local path = key .. ".guildSync.enabled"
	local blacklist = key == "blacklist"
	local label = blacklist and "Share with current guild" or "Enable Guild Sync"
	local function CheckStatus(checked, status)
		status = "Adventurers · " .. status
		local registered = player:ReadDialog()[key].args.guildSync.args
		Equal(registered.status.name(), status, "Registered status")
		Equal(registered.enabled.get(), checked, "Registered sharing")
		Equal(player:DialogWidget(key .. ".guildSync.status").label:GetText(), status, "AceConfig status")
		Equal(player:DialogWidget(path):GetValue(), checked, "AceConfig sharing")
		assert(window:FindLabel(status), "Standalone status " .. status)
		Equal(window:Sibling(label, "Button").mark:IsShown(), checked, "Standalone sharing")
		if blacklist then
			Equal(registered.purge.disabled(), checked, "Registered purge availability")
			Equal(player:DialogWidget("blacklist.guildSync.purge").frame:IsEnabled(), not checked, "AceConfig purge")
			Equal(window:Button("Purge received entries"):IsEnabled(), not checked, "Standalone purge")
		end
	end
	player.roster = { "Reviewer-HomeRealm", player.secret }
	window:Click(player:DialogWidget(path).frame)
	CheckStatus(true, "Waiting for the guild roster.")
	network:Advance(20)
	Equal(#peer.addon:GetKillOnSightEntries(), 1, "The roster must be readable before sending a target")
	Equal(H.FindEntry(peer, "Scout"), nil, "The roster must be readable before sending a report")
	player.roster = nil
	player:Fire("GUILD_ROSTER_UPDATE", true)
	CheckStatus(true, "Guild sync is active.")
	network:Advance(80)
	if blacklist then
		Equal(#peer.addon:GetKillOnSightEntries(), 1, "The Kill List remains private")
		Equal(H.FindEntry(peer, "Scout").contributions[1].reason, "Private report", "Opt-in shares a personal report")
		Equal(#H.FindEntry(peer, "Witness").contributions, 0, "The reporter's own entry is never sent back")
	else
		Equal(H.FindEntry(peer, "Scout"), nil, "The Blacklist remains private")
		Equal(peer.addon:GetKillOnSightEntries()[2].reason, "Private target", "Opt-in shares a personal target")
		Equal(player.addon:GetKillOnSightEntries()[2].reason, "Peer target", "Guild Contributions appear")
	end
	local release = window:Press(player:DialogWidget(path).frame)
	player:Fire("PLAYER_GUILD_UPDATE", "player")
	player:Fire("GUILD_ROSTER_UPDATE", false)
	release()
	CheckStatus(false, blacklist and "Guild sync is paused." or "Guild sync is off.")
	network:Advance(20)
	if blacklist then
		Equal(H.FindEntry(player, "Witness").contributions[1].reason, "Peer report", "Pause retains received reports")
		Equal(H.FindEntry(peer, "Scout").contributions[1].reason, "Private report", "Pause retains the peer copy")
	else
		Equal(#player.addon:GetKillOnSightEntries(), 1, "Opt-out hides Guild Contributions")
		Equal(#peer.addon:GetKillOnSightEntries(), 1, "Opt-out withdraws the target from an online peer")
	end
	window:Click(window:Sibling(label, "Button"))
	CheckStatus(true, "Waiting for the guild roster.")
end

local function Purge()
	local network, player, peer = NewGuildmates()
	local first, window = player.guild, player.window
	local second = { name = "Other", roster = first.roster }
	H.EnableBlacklist(player, true)
	H.EnableBlacklist(peer, true)
	H.SaveEntry(player, "Local-HomeRealm", "Personal report")
	H.SaveEntry(peer, "Scout-HomeRealm", "First guild")
	local function ChangeGuild(guild)
		player.guild = guild
		player:Fire("PLAYER_GUILD_UPDATE", "player")
	end
	local function CheckReason(expected, why)
		local entry = H.FindEntry(player, "Scout")
		Equal(entry and entry.contributions[1].reason, expected, why)
		player:RunTimers(0)
		player:UpdateDialog()
		local rows = player:DialogWidget("blacklist.entries.rows").frame
		assert(window:FindLabel("Personal entry · Personal report", rows), "The displayed Blacklist retains personal reports")
		if expected then
			assert(window:FindLabel("Reporter-HomeRealm · " .. expected, rows), "The displayed reports must match the displayed guild")
		else
			assert(not window:FindLabel("Scout-HomeRealm", rows), "The purged report disappears from AceConfig")
		end
	end
	local function Button()
		return player:DialogWidget("blacklist.guildSync.purge").frame
	end
	OpenSettings(player, "blacklist")
	for _, guild in ipairs({ first, second }) do
		ChangeGuild(guild)
		peer.guild = guild
		if guild == second then
			assert(peer.addon:SaveBlacklistEntry("Scout-HomeRealm", "Second guild", H.FindEntry(peer, "Scout").personal))
		end
		H.Share(peer, true)
		window:Click(player:DialogWidget("blacklist.guildSync.enabled").frame)
		network:Advance(20)
		assert(not Button():IsEnabled(), "A sharing guild cannot be purged")
		window:Click(player:DialogWidget("blacklist.guildSync.enabled").frame)
		H.Share(peer, false)
	end
	window:Click(player:DialogWidget("blacklist.monitoring.active").frame)
	ChangeGuild(first)
	CheckReason("First guild", "First guild retained with master off")
	local release = window:Press(Button())
	ChangeGuild(second)
	release()
	CheckReason("Second guild", "A held purge cannot clear a different guild")
	ChangeGuild(first)
	player.guild = second
	window:Click(Button())
	CheckReason("Second guild", "Purge checks membership before a delayed event")
	assert(window:FindLabel("Other · Guild sync is paused."), "Rejected purge updates both views")
	release = window:Press(Button())
	player:SwitchProfile("Second")
	player:CopyProfile("Default")
	player:UpdateDialog()
	release()
	CheckReason("Second guild", "A held purge cannot clear a different Profile")
	release = window:Press(Button())
	player:CopyProfile("Default")
	player:UpdateDialog()
	release()
	CheckReason("Second guild", "A held purge cannot clear a same-name replacement")
	assert(player:DialogWidget("blacklist.guildSync.enabled").disabled, "Master remains disabled")
	window:Click(Button())
	CheckReason(nil, "A fresh purge removes the displayed guild's received reports")
	Equal(H.FindEntry(player, "Local").personal.reason, "Personal report", "A purge leaves personal reports intact")
	ChangeGuild(first)
	CheckReason("First guild", "A purge leaves other guilds alone")
	player:SwitchProfile("Default")
	ChangeGuild(second)
	CheckReason("Second guild", "A purge leaves other Profiles alone")
end

local function HeldPause(key)
	local network, player, peer = NewGuildmates()
	local first, window = player.guild, player.window
	local second = { name = "Other", roster = first.roster }
	peer.guild = second
	PreparePeers(player, peer)
	OpenSettings(player, key)
	local path = key .. ".guildSync.enabled"
	local function Join(guild)
		player.guild = guild
		player:Fire("PLAYER_GUILD_UPDATE", "player")
	end
	window:Click(player:DialogWidget(path).frame)
	Join(second)
	window:Click(player:DialogWidget(path).frame)
	network:Advance(20)
	Join(first)
	local waiting = "Adventurers · Waiting for the guild roster."
	Equal(player:DialogWidget(key .. ".guildSync.status").label:GetText(), waiting, "Rejoining a consenting guild awaits the roster")
	assert(window:FindLabel(waiting))
	local release = window:Press(player:DialogWidget(path).frame)
	Join(second)
	release()
	assert(player:DialogWidget(path):GetValue(), "A held pause cannot revoke another guild's consent")
	player:SwitchProfile("Second")
	EnableLists(player)
	player:UpdateDialog()
	window:Click(player:DialogWidget(path).frame)
	release = window:Press(player:DialogWidget(path).frame)
	player:SwitchProfile("Default")
	player:UpdateDialog()
	release()
	assert(player:DialogWidget(path):GetValue(), "A held pause cannot revoke another Profile's consent")
	window:Click(window:Button("×"))
	player.dialog:Close("ChanUI")
	player:UpdateDialog()
	if key == "blacklist" then
		H.SaveEntry(player, "New-HomeRealm", "Later report")
		network:Advance(80)
		Equal(H.FindEntry(peer, "New").contributions[1].reason, "Later report", "Closed views leave Blacklist exchange running")
	else
		player.addon:AddKillOnSightEntry("New", "character", "Later target")
		network:Advance(80)
		Equal(peer.addon:GetKillOnSightEntries()[2].reason, "Later target", "Closed views leave Kill List exchange running")
	end
end

local function EditingDuringGuildChanges()
	local _, player = NewGuildmates()
	EnableLists(player)
	OpenSettings(player, "killOnSight")
	local toggle = player:DialogWidget("killOnSight.guildSync.enabled")
	local panel, guild = toggle.parent.frame, player.guild
	local height = panel:GetHeight()
	-- Simulate one extra line of font height for the disabled explanation.
	function toggle.desc:GetStringHeight()
		return (self:GetText() or ""):find("\n") and 28 or 14
	end
	local field = player:DialogWidget("killOnSight.alerts.font.size").editbox
	field:SetFocus()
	field:SetText("-")
	player.guild = nil
	player:Fire("PLAYER_GUILD_UPDATE", "player")
	assert(panel:GetHeight() > height, "The panel must fit a new disabled explanation")
	assert(toggle.disabled and not toggle:GetValue())
	player.guild = guild
	player:Fire("GUILD_ROSTER_UPDATE", false)
	assert(not toggle.disabled and not toggle:GetValue(), "Roster recovery enables a fresh decision")
	Equal(panel:GetHeight(), height, "The panel returns to its original height")
	Equal(player.env.GetCurrentKeyBoardFocus(), field, "Guild Sync changes preserve focus in AceConfig")
	Equal(field:GetText(), "-", "Guild Sync changes preserve partial input")
end

local function PublicationStatus()
	local network, player = NewGuildmates()
	EnableLists(player)
	OpenSettings(player, "killOnSight")
	player.window:Click(player:DialogWidget("killOnSight.guildSync.enabled").frame)
	local function CheckStatus(status)
		network:Advance(1)
		Equal(player:DialogWidget("killOnSight.guildSync.status").label:GetText(), status, "AceConfig publication status")
		assert(player.window:FindLabel(status), "Both views show the latest publication status")
	end
	CheckStatus("Adventurers · Guild sync is active.")
	player.addon:AddKillOnSightEntry("Sentinel", "character", string.rep("a", 50000))
	CheckStatus("Adventurers · Your list is too large to share.")
	player.addon:AddKillOnSightEntry("Sentinel", "character", "Short reason")
	CheckStatus("Adventurers · Guild sync is active.")
end

InitialSettings()
DisplayLifetime()
EditingDuringGuildChanges()
PublicationStatus()
Purge()
for _, key in ipairs({ "killOnSight", "blacklist" }) do
	HeldMaster(key, true)
	HeldMaster(key, false)
	StaleClick(key)
	HeldOptIn(key)
	ShareAndPause(key)
	HeldPause(key)
end
print("AceConfig Guild Sync actions passed")
