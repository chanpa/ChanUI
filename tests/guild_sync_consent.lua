-- Run from the addon root with lua5.1 tests/guild_sync_consent.lua and the Ace3 libraries in Libs/.
local H = require("tests.allied_blacklist")
local Equal = H.Equal

local function EnableLists(client, active)
	client.options.args.killOnSight.args.monitoring.args.active.set(nil, active)
	H.EnableBlacklist(client, active)
end

local function ShareKillList(client, enabled)
	client.options.args.killOnSight.args.guildSync.args.enabled.set(nil, enabled)
end

local function CheckConsent(client, killList, blacklist, context)
	Equal(client.options.args.killOnSight.args.guildSync.args.enabled.get(), killList, context .. " (Kill List)")
	Equal(client.options.args.blacklist.args.guildSync.args.enabled.get(), blacklist, context .. " (Blacklist)")
end

local function OptIn(client)
	EnableLists(client, true)
	ShareKillList(client, true)
	H.Share(client, true)
end

local function Guildmates()
	local network = H.NewGuildNetwork()
	local reporter = network:AddClient("Reporter", { realAceDB = true })
	local peer = network:AddClient("Reviewer", { realAceDB = true })
	OptIn(reporter)
	OptIn(peer)
	network:Advance(20)
	return network, reporter, peer
end

local function CheckPrivate(peer)
	Equal(#peer.addon:GetKillOnSightEntries(), 0, "No private Kill List entry reaches the peer")
	Equal(H.FindEntry(peer, "Scout"), nil, "No private Blacklist entry reaches the peer")
end

local function RevokedConsentCannotReturnByCopy(killList, blacklist)
	local network, reporter, peer = Guildmates()
	local db = reporter.addon.db
	if not killList then ShareKillList(reporter, false) end
	if not blacklist then H.Share(reporter, false) end
	db:SetProfile("Private")
	db:CopyProfile("Default")
	CheckConsent(reporter, false, false, "Copy of consenting source")
	reporter.addon:AddKillOnSightEntry("Sentinel", "character", "Private target")
	H.SaveEntry(reporter, "Scout-HomeRealm", "Private report")
	network:Advance(20)
	CheckPrivate(peer)

	db:SetProfile("Default")
	CheckConsent(reporter, killList, blacklist, "Untouched source")
	ShareKillList(reporter, false)
	H.Share(reporter, false)
	network:Advance(20)
	db:CopyProfile("Private")
	CheckConsent(reporter, false, false, "Copy back into opted-out Default")
	network:Advance(20)
	CheckPrivate(peer)
	network:Advance(120)
	CheckPrivate(peer)
end

local function FreshConsentSharesOnlyOnePersonalList()
	local network, reporter, peer = Guildmates()
	local db = reporter.addon.db
	db:SetProfile("Private")
	EnableLists(reporter, true)
	reporter.addon:AddKillOnSightEntry("Sentinel", "guild", "Guild reason")
	H.SaveEntry(reporter, "Scout-HomeRealm", "Incident")
	db:SetProfile("Default")
	db:CopyProfile("Private")
	local target = reporter.addon:GetKillOnSightEntries()[1].personal
	Equal(target.author, "Reporter-HomeRealm", "Copy retains author")
	Equal(target.reason, "Guild reason", "Copy retains guild target reason")
	Equal(H.FindEntry(reporter, "Scout").personal.reason, "Incident", "Copy retains personal report")

	reporter.roster = { "Reporter-HomeRealm", reporter.secret }
	ShareKillList(reporter, true)
	network:Advance(20)
	CheckPrivate(peer)
	reporter.roster = nil
	network:Advance(80)
	CheckConsent(reporter, true, false, "Only the Kill List opted in")
	local received = peer.addon:GetKillOnSightEntries()[1]
	Equal(received.name, "Sentinel", "Verified peer receives guild target")
	Equal(received.reason, "Guild reason", "Verified peer receives reason")
	H.Contains(received.attribution, "Reporter-HomeRealm", "Original author reaches peer")
	Equal(H.FindEntry(peer, "Scout"), nil, "Blacklist remains private")

	peer.addon:AddKillOnSightEntry("Witness", "character", "Peer target")
	network:Advance(20)
	Equal(#reporter.addon:GetKillOnSightEntries(), 2, "Kill List includes a Guild Contribution")
	ShareKillList(reporter, false)
	Equal(#reporter.addon:GetKillOnSightEntries(), 1, "Opt-out hides Guild Contributions")
	network:Advance(10)
	Equal(#peer.addon:GetKillOnSightEntries(), 1, "Withdrawal removes published target")

	H.SaveEntry(peer, "Witness-HomeRealm", "Peer report")
	H.Share(reporter, true)
	network:Advance(80)
	CheckConsent(reporter, false, true, "Only the Blacklist opted in")
	local report = H.FindEntry(peer, "Scout").contributions[1]
	Equal(report.author, "Reporter-HomeRealm", "Report identifies publisher")
	Equal(report.reason, "Incident", "Fresh opt-in shares the personal reason")
	Equal(#H.FindEntry(peer, "Witness").contributions, 0, "Received reports are never published onward")
	H.Share(reporter, false)
	Equal(H.FindEntry(reporter, "Witness").contributions[1].reason, "Peer report", "Pause retains received reports")
	peer.online = false
	reporter.addon:RemoveBlacklistEntry(H.FindEntry(reporter, "Scout").personal)
	H.Share(reporter, true)
	network:Advance(20)
	peer.online = true
	network:Advance(120)
	Equal(H.FindEntry(peer, "Scout"), nil, "Returning peer receives empty replacement")
	db:SetProfile("Private")
	CheckConsent(reporter, false, false, "Source remains private")
	Equal(H.FindEntry(reporter, "Scout").personal.reason, "Incident", "Removing a copy preserves its source")
end

local function CopyStopsPendingTransfersInEveryGuild()
	local network, reporter, peer = Guildmates()
	local db = reporter.addon.db
	local first = reporter.guild
	local second = { name = "Explorers", roster = first.roster }
	local function Join(guild)
		for _, client in ipairs({ reporter, peer }) do
			client.guild = guild
			client:Fire("PLAYER_GUILD_UPDATE", "player")
		end
	end

	Join(second)
	CheckConsent(reporter, false, false, "Different guild needs consent")
	for _, client in ipairs({ reporter, peer }) do
		ShareKillList(client, true)
		H.Share(client, true)
	end
	network:Advance(20)
	db:SetProfile("Private")
	EnableLists(reporter, true)
	reporter.addon:AddKillOnSightEntry("Sentinel", "guild", "Private guild")
	H.SaveEntry(reporter, "Scout-HomeRealm", "Private report")
	assert(not pcall(db.CopyProfile, db, "Missing"), "Copying a missing Profile must fail")
	CheckConsent(reporter, false, false, "Failed copy grants nothing")

	Join(first)
	db:SetProfile("Default")
	network:Advance(20)
	CheckConsent(reporter, true, true, "Already sharing destination")
	local before = reporter.sent
	local longReason = string.rep("x", 500)
	reporter.addon:AddKillOnSightEntry("Old", "character", longReason)
	H.SaveEntry(reporter, "Old-HomeRealm", longReason)
	network:Advance(3) -- Both transfers have another chunk to send.
	assert(reporter.sent > before, "Publisher started the transfers")
	CheckPrivate(peer)
	local sent = reporter.sent
	db:CopyProfile("Private")
	CheckConsent(reporter, false, false, "Sharing destination after copy")
	for _, ticker in ipairs(network.tickers) do
		if ticker.cancelled then ticker.callback() end -- Deliver a late callback after cancellation.
	end
	network:Advance(80)
	CheckPrivate(peer)
	Equal(H.FindEntry(peer, "Old"), nil, "Obsolete Blacklist transfer never finishes")
	Equal(reporter.sent, sent, "Copy discards pending sends")
	Join(second)
	CheckConsent(reporter, false, false, "Other guild after copy")
	network:Advance(80)
	CheckPrivate(peer)
end

local function ResetClearsConsentAfterReload()
	local _, reporter = Guildmates()
	reporter.addon:AddKillOnSightEntry("Sentinel", "character", "Saved target")
	H.SaveEntry(reporter, "Scout-HomeRealm", "Saved report")
	EnableLists(reporter, false)
	CheckConsent(reporter, true, true, "Master switches preserve approvals")
	local network = H.NewGuildNetwork()
	reporter = network:AddClient("Reporter", { realAceDB = true, savedVariables = reporter:Logout() })
	CheckConsent(reporter, true, true, "Reload while paused")
	local peer = network:AddClient("Reviewer", { realAceDB = true })
	OptIn(peer)
	network:Advance(20)
	CheckPrivate(peer)
	EnableLists(reporter, true)
	CheckConsent(reporter, true, true, "Master switches resume approvals")
	network:Advance(20)
	Equal(peer.addon:GetKillOnSightEntries()[1].reason, "Saved target", "Approved Kill List resumes")
	Equal(H.FindEntry(peer, "Scout").contributions[1].reason, "Saved report", "Approved Blacklist resumes")

	reporter:ResetProfile()
	EnableLists(reporter, true)
	CheckConsent(reporter, false, false, "Reset clears both approvals")
end

local function ReusingADeletedNameStartsPrivate()
	local _, reporter = Guildmates()
	local db = reporter.addon.db
	db:SetProfile("Other")
	EnableLists(reporter, true)
	CheckConsent(reporter, false, false, "New Profile")
	ShareKillList(reporter, true)
	db:DeleteProfile("Default")
	CheckConsent(reporter, true, false, "Deleting an inactive Profile preserves the current choice")
	db:SetProfile("Default")
	EnableLists(reporter, true)
	CheckConsent(reporter, false, false, "Recreated Profile")
end

local function LegacyApprovalsRequireConfirmation()
	local guild = "guild:adventurers:homerealm"
	local saved = { profiles = { Default = {
		killOnSight = {
			active = true, guildSync = { [guild] = "Default" },
			entries = { { name = "Sentinel", type = "guild", reason = "Old target", author = "Original-HomeRealm" } },
		},
		blacklist = {
			active = true, guildSync = { [guild] = "Default" },
			entries = { { name = "Scout", realm = "HomeRealm", reason = "Old report" } },
		},
	} } }
	for _ = 1, 2 do
		local network = H.NewGuildNetwork()
		local reporter = network:AddClient("Reporter", { realAceDB = true, savedVariables = saved })
		local peer = network:AddClient("Reviewer", { realAceDB = true })
		OptIn(peer)
		CheckConsent(reporter, false, false, "Cannot verify legacy approval")
		network:Advance(80)
		CheckPrivate(peer)
		local target = reporter.addon:GetKillOnSightEntries()[1]
		Equal(target.personal.author, "Original-HomeRealm", "Upgrade retains original author")
		Equal(target.personal.reason, "Old target", "Upgrade retains Kill List reason")
		Equal(H.FindEntry(reporter, "Scout").personal.reason, "Old report", "Upgrade retains personal report")
		saved = reporter:Logout()
		Equal(saved.profiles.Default.killOnSight.guildSync, nil, "Discard ambiguous legacy Kill List grants")
		Equal(saved.profiles.Default.blacklist.guildSync, nil, "Discard ambiguous legacy Blacklist grants")
	end
end

-- Simulate delivery of an old responder without assuming the client keeps
-- an enemy menu open during a Profile change.
local function EnemyMenuActions(tag)
	local network, reporter, peer = Guildmates()
	reporter.units.target = { "Scout", "HomeRealm" }
	reporter.targetGuild = "Watch"
	local function Capture()
		local actions = {}
		reporter.menus[tag](nil, {
			CreateDivider = H.Noop,
			CreateButton = function(_, _, callback) actions[#actions + 1] = callback end,
		}, { unit = "target" })
		Equal(#actions, 2, "Both enemy menu actions are available")
		return function() for _, add in ipairs(actions) do add() end end
	end
	reporter:SwitchProfile("Second")
	OptIn(reporter)
	for _, replace in ipairs({
		function() reporter:SwitchProfile("Default") end,
		function() reporter:CopyProfile("Second") end,
		function() reporter:ResetProfile() end,
		function() reporter:SwitchProfile("Second") reporter:SwitchProfile("Default") end,
	}) do
		local stale = Capture()
		replace()
		OptIn(reporter)
		stale()
		network:Advance(30)
		CheckPrivate(peer)
		Equal(#reporter.addon:GetKillOnSightEntries(), 0, "A stale enemy action must not add either entry")
	end
	Capture()()
	network:Advance(30)
	Equal(#peer.addon:GetKillOnSightEntries(), 2, "Fresh character and guild actions reach the authorized peer")
end

EnemyMenuActions("MENU_UNIT_ENEMY_PLAYER")
EnemyMenuActions("MENU_UNIT_TARGET")
RevokedConsentCannotReturnByCopy(true, true)
RevokedConsentCannotReturnByCopy(true, false)
RevokedConsentCannotReturnByCopy(false, true)
FreshConsentSharesOnlyOnePersonalList()
CopyStopsPendingTransfersInEveryGuild()
ResetClearsConsentAfterReload()
ReusingADeletedNameStartsPrivate()
LegacyApprovalsRequireConfirmation()
print("Guild Sync consent regression checks passed")
