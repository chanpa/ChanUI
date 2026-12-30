-- Run from the addon root with lua5.1 tests/nearby_alerts.lua.
local fixtures = require("tests.allied_blacklist")
local Equal, Contains = fixtures.Equal, fixtures.Contains
local NewClient = require("tests.nearby_client")

local function Monitor(client)
	local options = client.options.args.killOnSight.args
	options.alerts.args.sound.set(nil, "Test Alert")
	options.monitoring.args.active.set(nil, true)
	options.monitoring.args.enabled.set(nil, true)
	return options.monitoring.args
end

local function GuidChanges()
	local client = NewClient()
	client.units.target = { "Scout", "HomeRealm", "Player-1" }
	assert(client.addon:AddKillOnSightEntry("Scout HomeRealm", "character", "Ambush"))
	Monitor(client)
	Contains(client:AlertText(), "Scout HomeRealm", "Initial screen alert")
	client.units.target[3] = client.secret
	client:Fire("UNIT_NAME_UPDATE", "target")
	client.units.target[3] = "Player-1"
	client:Fire("UNIT_NAME_UPDATE", "target")
	Equal(#client.messages, 1, "One chat through a restricted GUID")
	Contains(client.messages[1], "Ambush", "Character match reason")
	Equal(#client.sounds, 1, "One sound through a restricted GUID")
	client:Advance(5)
	client.units.target[3] = client.secret
	client:Fire("UNIT_NAME_UPDATE", "target")
	Equal(client:AlertText(), nil, "An unchanged target cannot restart the screen alert")
end

local function ReturnWithGuid()
	local client = NewClient()
	local scout = { "Scout", "HomeRealm", client.secret }
	client.units.target = scout
	assert(client.addon:AddKillOnSightEntry("Scout HomeRealm", "character"))
	Monitor(client)
	scout[3] = "Player-1"
	client:Fire("UNIT_NAME_UPDATE", "target")
	Equal(#client.messages, 1, "Learning a GUID keeps the original sighting")
	Equal(#client.sounds, 1, "Learning a GUID keeps the original sound")

	local function ReturnAfter(seconds)
		client.units.target = nil
		client:Fire("PLAYER_TARGET_CHANGED")
		client:Advance(seconds)
		client.units.target = scout
		client:Fire("PLAYER_TARGET_CHANGED")
	end
	ReturnAfter(4.99)
	Equal(#client.messages, 2, "A new sighting before the sound deadline")
	Equal(#client.sounds, 1, "The original deadline follows a newly learned GUID")
	ReturnAfter(0.01)
	Equal(#client.messages, 3, "A new sighting at the deadline")
	Equal(#client.sounds, 2, "The return at five seconds can sound")
end

local function OverlappingViews()
	local client = NewClient()
	assert(client.addon:AddKillOnSightEntry("Sentinels", "guild", "First report"))
	local settings = Monitor(client)
	local events = {
		target = "PLAYER_TARGET_CHANGED", focus = "PLAYER_FOCUS_CHANGED",
		mouseover = "UPDATE_MOUSEOVER_UNIT", nameplate1 = "NAME_PLATE_UNIT_ADDED",
	}
	local function Observe(unit, guid)
		client.units[unit] = { "Scout", "HomeRealm", guid, guild = "Sentinels" }
		if unit == "nameplate1" then client:Fire(events[unit], unit) else client:Fire(events[unit]) end
	end
	local function Drop(unit)
		client.units[unit] = nil
		if unit == "nameplate1" then client:Fire("NAME_PLATE_UNIT_REMOVED", unit) else client:Fire(events[unit]) end
	end
	Observe("target", "Player-1")
	Observe("focus", client.secret)
	Observe("mouseover", "Player-1")
	Observe("nameplate1", client.secret)
	Contains(client.messages[1], "Scout HomeRealm", "The guild match identifies the opponent")
	Contains(client:AlertText(), "Sentinels", "Guild match on screen")
	Equal(#client.messages, 1, "Four views count as one sighting")
	local entry = client.addon:GetKillOnSightEntries()[1].personal
	assert(client.addon:SetKillOnSightEntryReason(entry, "Updated report"))
	settings.enabled.set(nil, true)
	settings.active.set(nil, true)
	for _, unit in ipairs({ "target", "focus", "mouseover", "nameplate1" }) do
		Drop(unit)
		Observe(unit, "Player-1")
		Equal(#client.messages, 1, "Continuous sighting while dropping " .. unit)
	end
	Equal(#client.sounds, 1, "One sound for overlapping views")
	Contains(client:AlertText(), "First report", "A reason edit does not replay the screen alert")
	for unit in pairs(events) do Drop(unit) end
	Observe("mouseover", client.secret)
	Equal(#client.messages, 2, "A new alert after the final view leaves")
	Contains(client:AlertText(), "Updated report", "A real return uses the latest reason")
	Equal(#client.sounds, 1, "The same player returned within five seconds")
end

local function IncompleteReads()
	local client = NewClient()
	local hidden = client.secret
	assert(client.addon:AddKillOnSightEntry("Scout North", "character", "Scout only"))
	assert(client.addon:AddKillOnSightEntry("Sentinels", "guild", "Guild match"))
	Monitor(client)
	local function Update(player)
		client.units.target = player
		client:Fire("UNIT_NAME_UPDATE", "target")
	end
	-- Simulate strings marked secret as well as an unformattable sentinel.
	client.secret = "Scout"
	Update({ "Scout", "North", "Player-1" })
	client.secret = "North"
	Update({ "Scout", "North", "Player-1" })
	client.secret = "Sentinels"
	Update({ "Patrol", "North", "Player-1", guild = "Sentinels" })
	client.secret = "Player-1"
	Update({ nil, nil, "Player-1", guild = "Sentinels" })
	client.secret = hidden
	Update({ hidden, hidden, hidden, guild = "Sentinels" })
	Update({ "Scout", hidden, hidden, guild = hidden })
	Update({ "Scout", nil, "Player-1", guild = hidden })
	Update({ hidden, "North", "Player-1", guild = hidden })
	Equal(#client.messages, 0, "A new warning needs readable evidence for a specific match")
	Update({ "Scout", "North", "Player-1", guild = hidden })
	Contains(client:AlertText(), "Scout only", "Readable character with a restricted guild")
	client:Advance(5)
	Update({ hidden, hidden, hidden, guild = hidden })
	Update({ "Scout", "North", "Player-1" })
	Equal(#client.messages, 1, "An inconclusive name update does not end a sighting")
	Update({ "Scout", hidden, "Player-1" })
	Update({ "Scout", "North", hidden })
	Update({ "Scout", nil, nil })
	Update({ "Scout", "North" })
	Equal(#client.sounds, 1, "Changing the readable fields cannot replay a continuous sound")
	Equal(client:AlertText(), nil, "No hidden text or replay while recovering the identity")
end

local function UnknownEligibility()
	local client = NewClient()
	local env = client.env
	local Enemy = env.UnitIsEnemy
	client.units.target = { "Scout", "North", "Player-1" }
	assert(client.addon:AddKillOnSightEntry("Scout", "character"))
	env.UnitIsEnemy = function() return client.secret end
	Monitor(client)
	Equal(#client.messages, 0, "A new warning needs a confirmed opposing player")
	env.UnitIsEnemy = Enemy
	client:Fire("PLAYER_TARGET_CHANGED")
	env.UnitIsEnemy = function() return client.secret end
	client:Fire("UNIT_NAME_UPDATE", "target")
	env.UnitIsEnemy = Enemy
	client:Fire("UNIT_NAME_UPDATE", "target")
	Equal(#client.messages, 1, "An uncertain reaction is not a departure")
	client.units.target = nil
	client:Fire("PLAYER_TARGET_CHANGED")
	client.units.target = { "Scout", "North", "Player-1" }
	client:Fire("PLAYER_TARGET_CHANGED")
	Equal(#client.messages, 2, "A confirmed absence ends the sighting")
	env.UnitIsEnemy = function() return client.secret end
	client.units.target = { "Patrol", "North", "Player-2" }
	client:Fire("PLAYER_TARGET_CHANGED")
	env.UnitIsEnemy = Enemy
	client.units.target = { "Scout", "North", "Player-1" }
	client:Fire("PLAYER_TARGET_CHANGED")
	Equal(#client.messages, 3, "A readable replacement ends the previous sighting even if its reaction is unknown")
end

local function ReplacedTarget()
	local client = NewClient()
	assert(client.addon:AddKillOnSightEntry("Sentinels", "guild"))
	Monitor(client)
	local function Target(name, realm, guid)
		client.units.target = { name, realm, guid, guild = "Sentinels" }
		client:Fire("PLAYER_TARGET_CHANGED")
	end
	Target("Scout", "North", "Player-1")
	Target("Scout", "North", client.secret)
	Target("Scout", "North", "Player-2")
	Equal(#client.sounds, 2, "A different GUID overrides a matching name")
	Target("Scout", nil, client.secret)
	Target("Scout", "South", client.secret)
	Equal(#client.sounds, 3, "The known qualifier survives a gap and distinguishes a namesake")
	Target("Patrol", "South", "Player-3")
	Target("Patrol", "East", "Player-3")
	Equal(#client.sounds, 5, "A matching GUID cannot erase a contradictory name")
	Contains(client:AlertText(), "Patrol East", "The replacement owns the screen warning")
	local IsPlayer = client.env.UnitIsPlayer
	client.env.UnitIsPlayer = function() return false end
	Target("Vendor")
	client.env.UnitIsPlayer = IsPlayer
	Target("Patrol", "East", "Player-3")
	Equal(#client.messages, 6, "A non-player occupant ends the prior sighting")
	Equal(#client.sounds, 5, "A non-player occupant does not erase the sound deadline")
end

local function ReturnWithNewEvidence()
	local client = NewClient()
	assert(client.addon:AddKillOnSightEntry("Sentinels", "guild"))
	Monitor(client)
	local function Target(name, guid)
		client.units.target = name and { name, "North", guid, guild = "Sentinels" }
		client:Fire("PLAYER_TARGET_CHANGED")
	end
	Target("Scout", client.secret)
	Target(nil)
	client:Advance(1)
	Target("Scout", "Player-1")
	Equal(#client.sounds, 1, "The returning player inherits the name-only sound deadline")
	Target(nil)
	Target(client.secret, "Player-1")
	Contains(client.messages[3], "Sentinels", "A readable guild and GUID allow a guild-only warning")
	Equal(#client.sounds, 1, "A GUID learned on return also identifies the player for a guild match")
	Target("Scout", "Player-2")
	Equal(#client.sounds, 2, "The learned GUID distinguishes a different player with the same name")
end

local function PartialReplacement()
	local client = NewClient()
	assert(client.addon:AddKillOnSightEntry("Scout North", "character"))
	assert(client.addon:AddKillOnSightEntry("Sentinels", "guild"))
	Monitor(client)
	local hidden = client.secret
	local function Update(name, realm, guid, guild)
		client.units.target = { name, realm, guid, guild = guild }
		client:Fire("UNIT_NAME_UPDATE", "target")
	end
	Update("", "", "", "Sentinels")
	Equal(#client.messages, 0, "Empty identity fields cannot identify a guild member")
	Update("Scout", "North", "Player-1")
	Update("Patrol", hidden, hidden)
	Update("Scout", "North", "Player-1")
	Equal(#client.messages, 2, "A readable different first name ends the previous sighting")
	Update(hidden, "South", hidden)
	Update("Scout", "North", "Player-1")
	Equal(#client.messages, 3, "A readable different qualifier also ends the sighting")
	Equal(#client.sounds, 1, "The returning Scout keeps the original sound deadline")
end

local function AmbiguousNamesake()
	local client = NewClient()
	assert(client.addon:AddKillOnSightEntry("Sentinels", "guild"))
	Monitor(client)
	local function Update(unit, player)
		client.units[unit] = player
		client:Fire("UNIT_NAME_UPDATE", unit)
	end
	local north = { "Scout", "North", "Player-1", guild = "Sentinels" }
	local south = { "Scout", "South", "Player-2", guild = "Sentinels" }
	Update("target", north)
	Update("focus", south)
	Update("mouseover", { "Scout", nil, client.secret, guild = "Sentinels" })
	Equal(#client.messages, 2, "An ambiguous view cannot identify a third opponent")
	Update("target", nil)
	Update("focus", nil)
	Update("target", north)
	Update("focus", south)
	Equal(#client.messages, 4, "An ambiguous view cannot keep an arbitrary namesake present")
	Equal(#client.sounds, 2, "Both namesakes keep their own sound deadlines")
	Update("target", nil)
	Update("focus", nil)
	Update("mouseover", { "Scout", nil, client.secret, guild = "Sentinels" })
	Equal(#client.messages, 4, "The same ambiguity persists across a short absence")
	Update("mouseover", south)
	Equal(#client.messages, 5, "A readable qualifier confirms the return")
	Equal(#client.sounds, 2, "The return still uses the South deadline")
end

local function ConflictingViews()
	local client = NewClient()
	assert(client.addon:AddKillOnSightEntry("Sentinels", "guild"))
	Monitor(client)
	local function Update(unit, name, realm, guid)
		client.units[unit] = name and { name, realm, guid, guild = "Sentinels" }
		client:Fire("UNIT_NAME_UPDATE", unit)
	end
	Update("target", "Scout", "North", client.secret)
	Update("focus", "Patrol", "South", "Player-2")
	Update("target", client.secret, client.secret, "Player-2")
	Update("focus")
	Update("target", "Patrol", "South", "Player-2")
	Equal(#client.messages, 2, "A readable GUID from another view overrides slot continuity")
	Update("target", "Scout", "North", "Player-1")
	Equal(#client.messages, 3, "The original occupant can return")
	Equal(#client.sounds, 2, "The original deadline was not assigned to a different GUID")
end

local function RestrictedTokens()
	local client = NewClient()
	local scout = { "Scout", "North", "Player-1" }
	assert(client.addon:AddKillOnSightEntry("Scout North", "character"))
	Monitor(client)
	client.units.nameplate1 = scout
	for _, event in ipairs({ "UNIT_NAME_UPDATE", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED" }) do
		client:Fire(event, client.secret)
	end
	Equal(#client.messages, 0, "Restricted tokens are skipped")
	client:Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
	client.secret = "nameplate1"
	client:Fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
	client.secret = {}
	client:Fire("UNIT_NAME_UPDATE", "nameplate1")
	Equal(#client.messages, 1, "A restricted token cannot identify a departing view")
	client.units.nameplate1 = nil
	client:Fire("PLAYER_GUILD_UPDATE", "player")
	client.units.nameplate1 = scout
	client:Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
	Equal(#client.messages, 2, "A later scan can confirm the nameplate left")
end

local function ConvergingViews(guidFirst, revealEarly)
	local client = NewClient()
	assert(client.addon:AddKillOnSightEntry("Sentinels", "guild"))
	Monitor(client)
	local function Update(unit, player)
		client.units[unit] = player
		client:Fire("UNIT_NAME_UPDATE", unit)
	end
	local byName = { "Scout", "North", client.secret, guild = "Sentinels" }
	local byGuid = { client.secret, client.secret, "Player-1", guild = "Sentinels" }
	local full = { "Scout", "North", "Player-1", guild = "Sentinels" }
	Update("target", guidFirst and byGuid or byName)
	client:Advance(1)
	Update("focus", guidFirst and byName or byGuid)
	if revealEarly then
		Update("target", full)
		Update("focus", full)
	end
	Equal(#client.messages, 2, "Revealing the same identity does not replay either view")
	Update("target")
	Update("focus")
	client:Advance(1)
	Update("target", full)
	Equal(#client.messages, 3, "The confirmed opponent can return before the sound deadline")
	Contains(client:AlertText(), "Scout North", "A fresh sighting restores the visual warning")
	Equal(#client.sounds, 2, "Converging identities retain the original sounds")
	Update("target")
	client:Advance(3)
	Update("target", full)
	Equal(#client.sounds, 2, "The later of the two deadlines is retained")
	Update("target")
	client:Advance(1)
	Update("target", full)
	Equal(#client.sounds, 3, "The player can sound again when the later deadline expires")
end

local function NamesakeAcrossViews()
	local client = NewClient()
	assert(client.addon:AddKillOnSightEntry("Sentinels", "guild"))
	Monitor(client)
	local function Update(unit, realm, guid)
		client.units[unit] = realm and { "Scout", realm, guid, guild = "Sentinels" }
		client:Fire("UNIT_NAME_UPDATE", unit)
	end
	Update("target", "North", client.secret)
	Update("focus", "South", "Player-2")
	client:Advance(5)
	Update("target", client.secret, "Player-2")
	Update("focus")
	Update("target", "South", "Player-2")
	Equal(#client.messages, 2, "A GUID on focus identifies South despite the target's matching first name")
	Equal(#client.sounds, 2, "A continuously visible namesake does not replay the sound")
	Equal(client:AlertText(), nil, "Revealing South's qualifier does not restart the visual alert")
	Update("target", "North", "Player-1")
	Equal(#client.messages, 3, "The original North can return independently")
end

local function ReturningNamesakeBesideLiveTarget(northFirst, eastVisible)
	local client = NewClient()
	assert(client.addon:AddKillOnSightEntry("Sentinels", "guild"))
	Monitor(client)
	local function Update(unit, realm, guid)
		client.units[unit] = realm and { "Scout", realm, guid, guild = "Sentinels" }
		client:Fire("UNIT_NAME_UPDATE", unit)
	end
	if northFirst then Update("target", "North", client.secret) end
	Update("focus", "South", "Player-2")
	if not northFirst then Update("target", "North", client.secret) end
	if eastVisible then Update("mouseover", "East", client.secret) end
	Update("focus")
	client:Advance(1)
	Update("focus", client.secret, "Player-2")
	local opponents = eastVisible and 3 or 2
	Equal(#client.messages, opponents + 1, "The returning South GUID outweighs all live first names")
	client:Advance(5)
	Update("focus", "South", "Player-2")
	Update("target", "North", "Player-1")
	if eastVisible then Update("mouseover", "East", "Player-3") end
	Equal(#client.messages, opponents + 1, "Revealing the full identities does not restart the warning")
	Equal(#client.sounds, opponents, "All namesakes keep independent sound histories")
end

local function ReturningNamesake()
	local client = NewClient()
	assert(client.addon:AddKillOnSightEntry("Sentinels", "guild"))
	Monitor(client)
	local function Target(realm, guid)
		client.units.target = realm and { "Scout", realm, guid, guild = "Sentinels" }
		client:Fire("PLAYER_TARGET_CHANGED")
	end
	Target("North", client.secret)
	Target("South", "Player-2")
	Target()
	Target(client.secret, "Player-2")
	Equal(#client.messages, 3, "A confirmed returning GUID outweighs a compatible first-name cooldown")
	Equal(#client.sounds, 2, "The returning namesake keeps the correct deadline")
	Target("North", "Player-1")
	Equal(#client.sounds, 2, "The other namesake keeps its own deadline")
end

local function Activation()
	local client = NewClient()
	client.units.target = { "Scout", "North", "Player-1", guild = "Sentinels" }
	assert(client.addon:AddKillOnSightEntry("Scout North", "character", "Personal"))
	local settings = Monitor(client)
	local function Check(count, text)
		client.units.target[3] = client.secret
		client:Fire("UNIT_NAME_UPDATE", "target")
		client.units.target[3] = "Player-1"
		client:Fire("UNIT_NAME_UPDATE", "target")
		Equal(#client.messages, count, "Only the current monitor sends a message")
		Equal(#client.sounds, count, "Each activation has its own sound history")
		if text then
			Contains(client.messages[count], text, "Current Profile reason")
		else
			Equal(client:AlertText(), nil, "Inactive monitor has no warning")
		end
	end
	Check(1, "Personal")
	settings.enabled.set(nil, false)
	Check(1)
	settings.enabled.set(nil, true)
	Check(2, "Personal")
	settings.active.set(nil, false)
	assert(settings.enabled.get(), "Disabling Kill on Sight preserves Nearby Alerts")
	Check(2)
	settings.active.set(nil, true)
	Check(3, "Personal")
	client:SwitchProfile("Guild")
	Check(3)
	assert(client.addon:AddKillOnSightEntry("Sentinels", "guild", "Guild only"))
	Monitor(client)
	Check(4, "Guild only")
	client:CopyProfile("Default")
	Check(5, "Personal")
	client:SwitchProfile("Default")
	Check(6, "Personal")
	client:ResetProfile()
	Check(6)
end

GuidChanges()
ReturnWithGuid()
OverlappingViews()
IncompleteReads()
UnknownEligibility()
ReplacedTarget()
ReturnWithNewEvidence()
PartialReplacement()
AmbiguousNamesake()
ConflictingViews()
NamesakeAcrossViews()
ReturningNamesake()
ReturningNamesakeBesideLiveTarget(true)
ReturningNamesakeBesideLiveTarget(false)
ReturningNamesakeBesideLiveTarget(true, true)
ConvergingViews(true, true)
ConvergingViews(false, true)
ConvergingViews(true, false)
RestrictedTokens()
Activation()
print("Nearby Alerts regression checks passed")
