-- Run from the addon root with lua5.1 tests/blacklist_reminders.lua.
local fixture = require("tests.allied_blacklist")
local Equal, Contains = fixture.Equal, fixture.Contains
local EnableBlacklist, SaveEntry = fixture.EnableBlacklist, fixture.SaveEntry

local function NewClient(regionalNames)
	local client = fixture.NewClient("Reviewer", nil, regionalNames, nil, { realAceDB = true })
	client.options.args.blacklist.args.monitoring.args.sound.set(nil, "Test Alert")
	return client
end

local function CheckReminders(client, expected, context)
	Equal(#client.messages, expected, context .. " (chat)")
	Equal(#client.sounds, expected, context .. " (sound)")
	if expected > 0 then
		Equal(client.sounds[expected][1], "test-alert.ogg", "Use the selected sound")
		Equal(client.sounds[expected][2], "Master", "Use the Master channel")
	end
end

local function RaidPlayerNameGap()
	local client = NewClient()
	client.raid = true
	client.units.raid1 = { "Reviewer", "HomeRealm", "Player-1" }
	client.units.raid2 = { "Scout", "HomeRealm", "Player-2" }
	SaveEntry(client, "Scout-HomeRealm", "Loot theft")
	EnableBlacklist(client, true)
	CheckReminders(client, 1, "Warn for Scout")
	Contains(client.messages[1], "Scout-HomeRealm", "Name the listed raid member")
	client.units.player[1] = client.secret
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 1, "Stay quiet while the player's name is hidden")
	client.units.player[1] = "Reviewer"
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 1, "Restoring the player's name keeps Scout's reminder")
end

local function DeferredRaidArrival()
	local client = NewClient()
	SaveEntry(client, "Reviewer-HomeRealm", "Never warn about me")
	SaveEntry(client, "Scout-OtherRealm", "New arrival")
	client.raid = true
	client.units.raid1 = { "Reviewer", "HomeRealm" }
	client.units.raid2 = { "Scout", "OtherRealm" }
	client.units.player[1] = client.secret
	EnableBlacklist(client, true)
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 0, "Defer new raid matches while self is unknown")
	client.units.player[1] = "Reviewer"
	-- Two slots briefly show the same member during a move.
	client.raidSize, client.units.raid3 = 3, client.units.raid2
	client:Fire("UNIT_NAME_UPDATE", "player")
	CheckReminders(client, 1, "Evaluate the roster on the first readable player update")
	Contains(client.messages[1], "Scout-OtherRealm", "Only the new member gets a reminder")
	client.raidSize, client.units.raid3 = 2, nil
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 1, "The next roster event stays quiet")
end

local function RaidPlayerGUID()
	local client = NewClient()
	SaveEntry(client, "Reviewer-HomeRealm", "Never warn about me")
	SaveEntry(client, "Scout-OtherRealm", "New arrival")
	client.raid = true
	client.units.player = { client.secret, "HomeRealm", "Player-1" }
	client.units.raid1 = { "Reviewer", "HomeRealm", "Player-1" }
	client.units.raid2 = { "Scout", "OtherRealm", "Player-2" }
	EnableBlacklist(client, true)
	CheckReminders(client, 1, "Distinct readable GUIDs identify a new raid member")
	Contains(client.messages[1], "Scout-OtherRealm", "A matching player GUID excludes self")
	client.units.player[1] = "Oldname"
	client:Fire("UNIT_NAME_UPDATE", "player")
	CheckReminders(client, 1, "A conflicting name cannot override the player's GUID")
	client.raid = false
	client.units.party1 = client.units.raid1
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 1, "A slot with the player's GUID stays excluded during a group change")
end

local function ReplacementWithSameName()
	local client = NewClient()
	SaveEntry(client, "Scout-OtherRealm", "First report")
	client.units.party1 = { "Scout", "OtherRealm", "Player-1" }
	EnableBlacklist(client, true)
	client.units.party1[3] = client.secret
	client:Fire("UNIT_NAME_UPDATE", "party1")
	CheckReminders(client, 1, "A GUID gap keeps the existing member")
	client.units.party1[3] = "Player-2"
	client:Fire("UNIT_NAME_UPDATE", "party1")
	CheckReminders(client, 2, "A different GUID replaces the previous member with the same name")
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 2, "The replacement keeps its own reminder")
end

local function PartialReplacement()
	local client = NewClient()
	SaveEntry(client, "Scout-OtherRealm", "First report")
	local scout = { "Scout", "OtherRealm", "Player-1" }
	client.units.party1 = scout
	EnableBlacklist(client, true)
	client.units.party1 = { "Medic", client.secret, client.secret }
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 1, "Do not announce a partial name")
	client.units.party1 = scout
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 2, "A different first name ends the previous slot occupant's stay")
	client.units.party1 = { client.secret, "HomeRealm", "Player-1" }
	client:Fire("GROUP_ROSTER_UPDATE")
	client.units.party1 = scout
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 3, "A conflicting realm rules out continuity even with a matching GUID")
end

local function CrossFactionRaid(regionalNames, hideScoutGUID)
	local client = NewClient(regionalNames)
	local identity = regionalNames and "Scout Watcher" or "Scout-OtherRealm"
	local qualifier = regionalNames and "Watcher" or "OtherRealm"
	SaveEntry(client, identity, "First report")
	local scout = { "Scout", qualifier, "Player-2" }
	client.units.party1 = scout
	EnableBlacklist(client, true)
	CheckReminders(client, 1, "Warn for the cross-faction party member")
	Contains(client.messages[1], identity, "Use the qualified name")
	client.raid, client.raidSize = true, 3
	client.units.party1 = nil
	client.units.raid1 = { "Reviewer", "HomeRealm", "Player-1" }
	client.units.raid2 = { client.secret, client.secret, "Player-3" }
	client.units.raid3 = { client.secret, qualifier, "Player-2" }
	client:Fire("GROUP_ROSTER_UPDATE")
	client.units.raid2, client.units.raid3 = { "Scout", client.secret, "Player-2" }, client.units.raid2
	client:Fire("GROUP_ROSTER_UPDATE")
	client.units.raid2 = { nil, nil, client.secret }
	client:Fire("GROUP_ROSTER_UPDATE")
	client.units.raid2 = scout
	client:Fire("UNIT_NAME_UPDATE", "raid2")
	CheckReminders(client, 1, "Follow Scout through the raid conversion, move and identity gaps")
	if hideScoutGUID then
		EnableBlacklist(client, false)
		scout[3] = client.secret
		EnableBlacklist(client, true)
		CheckReminders(client, 2, "Learn the new roster without Scout's GUID")
	end
	local before = hideScoutGUID and 2 or 1
	client.units.player[1] = client.secret
	client.raidSize = 2
	client.units.raid2, client.units.raid3 = client.units.raid3, nil
	client:Fire("GROUP_ROSTER_UPDATE")
	client.raidSize = 3
	client.units.raid3 = scout
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, before, "Defer the return until the player is identifiable")
	client.units.player[1] = "Reviewer"
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, before + 1, "An unrelated unreadable member cannot hide Scout's departure")
end

local function PartialPartyMove(regionalNames, hideName)
	local client = NewClient(regionalNames)
	local realm = regionalNames and "Watcher" or "OtherRealm"
	SaveEntry(client, regionalNames and "Scout Watcher" or "Scout-OtherRealm", "First report")
	client.units.party1 = { "Scout", realm, client.secret }
	EnableBlacklist(client, true)
	client.raid, client.units.party1 = true, nil
	client.units.raid1 = client.units.player
	client.units.raid2 = { hideName and client.secret or "Scout", hideName and realm or client.secret, "Player-2" }
	client:Fire("GROUP_ROSTER_UPDATE")
	client.units.raid2 = { "Scout", realm, "Player-2" }
	client:Fire("UNIT_NAME_UPDATE", "raid2")
	CheckReminders(client, 1, "Converting to a raid can reveal a GUID while another field is hidden")
	client.units.raid2 = { "Scout", realm, "Player-3" }
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 2, "A later conflicting GUID still identifies a replacement")
end

local function PlayerTakesRaidSlot()
	local client = NewClient()
	SaveEntry(client, "Scout-OtherRealm", "First report")
	client.raid = true
	client.units.player[3] = "Player-1"
	client.units.raid1 = client.units.player
	client.units.raid2 = { "Scout", "OtherRealm", client.secret }
	EnableBlacklist(client, true)
	client.units.raid1 = { "Medic", "HomeRealm", "Player-3" }
	client.units.raid2 = { client.secret, client.secret, "Player-1" }
	client:Fire("GROUP_ROSTER_UPDATE")
	client.units.raid2 = { "Scout", "OtherRealm", client.secret }
	client.units.raid1 = client.units.player
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 2, "The player's GUID in Scout's old slot confirms Scout left")
end

local function ConflictingMove()
	local client = NewClient()
	SaveEntry(client, "Scout-OtherRealm", "First report")
	client.raid, client.raidSize = true, 3
	client.units.raid1 = client.units.player
	client.units.raid2 = { "Scout", "OtherRealm", "Player-2" }
	client.units.raid3 = { client.secret, client.secret, client.secret }
	EnableBlacklist(client, true)
	client.units.raid2, client.units.raid3 = client.units.raid3, { "Medic", "OtherRealm", "Player-2" }
	client:Fire("GROUP_ROSTER_UPDATE")
	client.units.raid3 = { "Scout", "OtherRealm", "Player-2" }
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 2, "A GUID seen under another name cannot keep its old unreadable slot")
end

local function MonitoringContext()
	local client = NewClient()
	SaveEntry(client, "Scout-OtherRealm", "First report")
	SaveEntry(client, "Scout-HomeRealm", "Second report")
	EnableBlacklist(client, true)
	client.units.party1 = { "Scout", "OtherRealm", "Player-1" }
	client:Fire("UNIT_NAME_UPDATE", client.secret)
	CheckReminders(client, 0, "Skip restricted unit tokens")
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 1, "Warn on a readable party update")
	client:CharacterMenu("party1")()
	SaveEntry(client, "Scout-OtherRealm", "Revised report")
	EnableBlacklist(client, true)
	client:Fire("PLAYER_REGEN_ENABLED")
	CheckReminders(client, 1, "Reason edits and repeated updates stay quiet")
	client.units.party1 = { "Scout", "HomeRealm", "Player-2" }
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 2, "A different listed character gets a reminder in the same slot")
	Contains(client.messages[2], "Second report", "Use the replacement's report")
	EnableBlacklist(client, false)
	client.units.party1 = { "Scout", "OtherRealm", "Player-1" }
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 2, "Disable stops all reminders")
	EnableBlacklist(client, true)
	CheckReminders(client, 3, "Re-enable checks the current group")
	Contains(client.messages[3], "Revised report", "Use the edited report")
	client:SwitchProfile("Second")
	client:CopyProfile("Default")
	CheckReminders(client, 4, "A copied Profile evaluates its own list")
	client:SwitchProfile("Default")
	CheckReminders(client, 5, "Switching between enabled Profiles replaces prior history")
	client:CopyProfile("Second")
	CheckReminders(client, 6, "Replacing an enabled Profile evaluates its list afresh")
	client:ResetProfile()
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 6, "Reset returns to disabled monitoring")
end

local function Guildmate(network, name)
	local client = network:AddClient(name, { realAceDB = true })
	client.options.args.blacklist.args.monitoring.args.sound.set(nil, "Test Alert")
	EnableBlacklist(client, true)
	fixture.Share(client, true)
	return client
end

local function OpenEntries(client)
	local window = require("tests.settings_window")(client)
	client.addon:SelectOptionsTab("blacklist", "entries")
	return window
end

local function VisitScout(client, realm, count, details)
	client.units.party1 = nil
	client:Fire("GROUP_ROSTER_UPDATE")
	client.units.party1 = { "Scout", realm }
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, count, "Scout returns from " .. realm)
	if details then
		Equal(client.messages[count], "|cffff2626Allied-player Blacklist:|r Scout-" .. realm .. details,
			"Only current reports appear on return")
	end
end

local function CombinedReports()
	local network = fixture.NewGuildNetwork()
	local client = Guildmate(network, "Reviewer")
	local zoe = Guildmate(network, "Zoe")
	local anna = Guildmate(network, "Anna")
	SaveEntry(zoe, "Scout-OtherRealm", "Last")
	SaveEntry(anna, "Scout-OtherRealm", "First | note")
	SaveEntry(client, "scout-Other Realm", "Personal | note")
	network:Advance(30)

	EnableBlacklist(client, false)
	client.units.party1 = { "Scout", "OtherRealm" }
	EnableBlacklist(client, true)
	CheckReminders(client, 1, "Combine all three reports for one member")
	Equal(client.messages[1], "|cffff2626Allied-player Blacklist:|r scout-Other Realm — Personal || note"
		.. " · Anna-HomeRealm: First || note · Zoe-HomeRealm: Last", "Escape reasons and list the personal report first")
	local window = OpenEntries(client)
	assert(window:FindLabel("Personal entry · Personal || note\nAnna-HomeRealm · First || note\nZoe-HomeRealm · Last"),
		"Entries shows the same reports in order")
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 1, "Opening Entries and rescanning the same member stay quiet")

	window:Click(window:RowButton("scout-Other Realm", "Edit"))
	SaveEntry(client, "Scout-HomeRealm", "Corrected")
	assert(window:FindLabel("Personal entry · Corrected") and window:FindLabel("Anna-HomeRealm · First || note\nZoe-HomeRealm · Last"),
		"Renaming a personal report leaves both contributors on the original character")
	VisitScout(client, "OtherRealm", 2, " · Anna-HomeRealm: First || note · Zoe-HomeRealm: Last")
	VisitScout(client, "HomeRealm", 3, " — Corrected")
	window:Click(window:RowButton("Scout-HomeRealm", "Remove"))
	assert(not window:FindLabel("Scout-HomeRealm"), "Remove clears the personal-only row")
	VisitScout(client, "HomeRealm", 3)

	local author = OpenEntries(anna)
	author:Click(author:RowButton("Scout-OtherRealm", "Edit"))
	SaveEntry(anna, "Scout-OtherRealm", "Updated")
	network:Advance(30)
	assert(window:FindLabel("Anna-HomeRealm · Updated\nZoe-HomeRealm · Last"), "A replacement updates only its author's reason")
	VisitScout(client, "OtherRealm", 4, " · Anna-HomeRealm: Updated · Zoe-HomeRealm: Last")
	author:Click(author:RowButton("Scout-OtherRealm", "Remove"))
	network:Advance(30)
	assert(window:FindLabel("Zoe-HomeRealm · Last"), "An empty replacement preserves the other author")
	VisitScout(client, "OtherRealm", 5, " · Zoe-HomeRealm: Last")
end

local function ReportDuringMove()
	local client = NewClient()
	client.raid = true
	client.units.raid1 = client.units.player
	client.units.raid2 = { "Scout", "HomeRealm", "Player-1" }
	SaveEntry(client, "Scout-HomeRealm", "Personal")
	EnableBlacklist(client, true)
	CheckReminders(client, 1, "Warn for Scout before the slot move")
	local window = OpenEntries(client)
	window:Click(window:RowButton("Scout-HomeRealm", "Remove"))
	-- The old slot briefly still shows Scout's name while Scout moves to raid3.
	client.raidSize, client.units.raid3 = 3, client.units.raid2
	client.units.raid2 = { "Scout", "HomeRealm", "Player-2" }
	client:Fire("GROUP_ROSTER_UPDATE")
	client.units.raid2 = { "Medic", "HomeRealm", "Player-2" }
	client:Fire("GROUP_ROSTER_UPDATE")
	SaveEntry(client, "Scout-HomeRealm", "Updated")
	CheckReminders(client, 1, "Replacing a report during a slot move preserves continuous presence")
end

local function DuplicateMovingName(originalFirst, partial)
	local client = NewClient()
	client.raid = true
	client.units.raid1 = client.units.player
	client.units.raid2 = { "Scout", "HomeRealm", "Player-1" }
	SaveEntry(client, "Scout-HomeRealm", "Personal")
	EnableBlacklist(client, true)
	local original = originalFirst and "raid2" or "raid3"
	local stale = originalFirst and "raid3" or "raid2"
	client.raidSize = 3
	client.units[original] = { "Scout", partial and client.secret or "HomeRealm", "Player-1" }
	client.units[stale] = { "Scout", "HomeRealm", "Player-2" }
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 1, "A stale qualified name must not hide the original GUID elsewhere in the raid")
	client.units[original][2] = "HomeRealm"
	client.units[stale][1] = "Medic"
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 1, "Resolving the duplicate name keeps Scout's original reminder")
	client.units[original] = { "Scout", "HomeRealm", "Player-3" }
	client:Fire("GROUP_ROSTER_UPDATE")
	CheckReminders(client, 2, "A true replacement with a new GUID still warns")
end

local function RetainedReports()
	local network = fixture.NewGuildNetwork()
	local client = Guildmate(network, "Reviewer")
	local reporter = Guildmate(network, "Reporter")
	SaveEntry(client, "Scout-HomeRealm", "Personal")
	SaveEntry(reporter, "Scout-OtherRealm", "Shared")
	network:Advance(30)
	local window = OpenEntries(client)

	fixture.Share(client, false)
	reporter.online = false
	network:Advance(70)
	assert(window:FindLabel("Reporter-HomeRealm · Shared"), "A paused offline report remains visible")
	VisitScout(client, "OtherRealm", 1, " · Reporter-HomeRealm: Shared")
	client.options.args.blacklist.args.guildSync.args.purge.func()
	assert(not window:FindLabel("Scout-OtherRealm") and window:FindLabel("Scout-HomeRealm"), "Purge keeps personal reports")
	VisitScout(client, "OtherRealm", 1)
	VisitScout(client, "HomeRealm", 2, " — Personal")
	reporter.online = true
	fixture.Share(client, true)
	network:Advance(70)
	assert(window:FindLabel("Reporter-HomeRealm · Shared"), "Resume retrieves the current report")
	VisitScout(client, "OtherRealm", 3, " · Reporter-HomeRealm: Shared")

	local original = client.guild
	client.guild = { name = "Another Guild", roster = { "Reviewer-HomeRealm" } }
	client:Fire("PLAYER_GUILD_UPDATE", "player")
	assert(not window:FindLabel("Scout-OtherRealm"), "Former guild reports leave Entries")
	VisitScout(client, "OtherRealm", 3)
	client.guild = original
	client:Fire("PLAYER_GUILD_UPDATE", "player")
	CheckReminders(client, 4, "Returning to the guild restores the relevant match")

	client:SwitchProfile("Another")
	EnableBlacklist(client, true)
	assert(window:FindLabel("No blacklist entries."), "A new Profile starts with neither report")
	VisitScout(client, "OtherRealm", 4)
	client:CopyProfile("Default")
	assert(window:FindLabel("Reporter-HomeRealm · Shared"), "A copied Profile uses its received reports")
	CheckReminders(client, 5, "An in-place copy checks the group against the copied reports")
	Contains(client.messages[5], "Reporter-HomeRealm: Shared", "Use the copied attribution")
	client:ResetProfile()
	EnableBlacklist(client, true)
	assert(window:FindLabel("No blacklist entries."), "Reset removes both reports")
	VisitScout(client, "OtherRealm", 5)
end

CombinedReports()
ReportDuringMove()
DuplicateMovingName(false, false)
DuplicateMovingName(true, false)
DuplicateMovingName(false, true)
DuplicateMovingName(true, true)
RetainedReports()
RaidPlayerNameGap()
DeferredRaidArrival()
RaidPlayerGUID()
ReplacementWithSameName()
PartialReplacement()
CrossFactionRaid(false)
CrossFactionRaid(true)
CrossFactionRaid(false, true)
PartialPartyMove(false, false)
PartialPartyMove(false, true)
PartialPartyMove(true, false)
PartialPartyMove(true, true)
PlayerTakesRaidSlot()
ConflictingMove()
MonitoringContext()
print("Allied-player Blacklist reminder checks passed")
