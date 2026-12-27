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

RaidPlayerNameGap()
DeferredRaidArrival()
RaidPlayerGUID()
ReplacementWithSameName()
PartialReplacement()
CrossFactionRaid(false)
CrossFactionRaid(true)
CrossFactionRaid(false, true)
PlayerTakesRaidSlot()
ConflictingMove()
MonitoringContext()
print("Allied-player Blacklist reminder checks passed")
