local CUI = CUI
local MENU_TAGS = { "MENU_UNIT_TARGET", "MENU_UNIT_PLAYER", "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER", "MENU_UNIT_RAID" }
local menuRegistrations = {}
local monitor, activeSettings
local warned, previousUnitsByGUID = {}, {}

local function IsSecret(value)
	return issecretvalue and issecretvalue(value)
end

local function Trim(value)
	return not IsSecret(value) and type(value) == "string" and value:match("^%s*(.-)%s*$") or ""
end

local function UsesRegionalNames()
	return RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled()
end

local function IdentityKey(name, realm)
	local lower = strlower or string.lower
	return lower(name) .. "-" .. lower((realm:gsub("%s", "")))
end

local function IdentitySeparator()
	return UsesRegionalNames() and (CHARACTERNAME_SURNAME_SEPARATOR or " ") or "-"
end

function CUI:FormatBlacklistIdentity(name, realm)
	return name .. IdentitySeparator() .. realm
end

local function ValidName(name)
	return name ~= "" and #name <= 64 and not name:find("[%s%c|%-]") and name ~= UNKNOWNOBJECT
end

local function ValidRealm(realm)
	return realm ~= "" and #realm <= 96 and not realm:find("[%c|]")
end

local function NormalizeEntry(name, realm, reason)
	name, realm, reason = Trim(name), Trim(realm), Trim(reason)
	if not ValidName(name) then return nil, "Enter a valid character name." end
	if not ValidRealm(realm) then
		return nil, UsesRegionalNames() and "Enter a surname." or "Enter a realm."
	end
	if #reason > 512 or reason:find("%c") then
		return nil, "Enter a reason of up to 512 bytes on one line."
	end
	return { name = name, realm = realm, reason = reason }
end

local function UnitNameParts(unit)
	local ok, name, realm = pcall(UnitFullName, unit)
	if not ok then return end
	if not IsSecret(realm) and realm == "" and not UsesRegionalNames() then realm = GetNormalizedRealmName() end
	name, realm = Trim(name), Trim(realm)
	return ValidName(name) and name or nil, ValidRealm(realm) and realm or nil
end

local function ReadUnitGUID(unit)
	if not UnitGUID then return end
	local ok, guid = pcall(UnitGUID, unit)
	if ok and not IsSecret(guid) and type(guid) == "string" and guid ~= "" then return guid end
end

local function PlainText(value)
	return (value:gsub("|", "||"))
end

local function ReportsByKey(memberKeys)
	local byKey = {}
	local function Add(entry, author)
		local key = IdentityKey(entry.name, entry.realm)
		if memberKeys and not memberKeys[key] then return end
		local row = byKey[key]
		if not row then
			row = { key = key, name = entry.name, realm = entry.realm, contributions = {} }
			byKey[key] = row
		end
		if author then
			row.contributions[#row.contributions + 1] = { author = author, reason = entry.reason }
		else
			row.personal = entry
		end
	end
	for _, entry in ipairs(CUI.db.profile.blacklist.entries) do Add(entry) end
	for _, snapshot in pairs(CUI:GetBlacklistGuildContributions() or {}) do
		for _, entry in ipairs(snapshot.entries) do Add(entry, snapshot.publisher) end
	end
	return byKey
end

local function OrderContributions(row)
	if #row.contributions > 1 then
		table.sort(row.contributions, function(first, second) return first.author < second.author end)
	end
end

function CUI:GetBlacklistEntries()
	local rows = {}
	for _, row in pairs(ReportsByKey()) do
		OrderContributions(row)
		rows[#rows + 1] = row
	end
	table.sort(rows, function(first, second) return first.key < second.key end)
	return rows
end

local function Warn(row)
	if DEFAULT_CHAT_FRAME then
		local message = CUI:ColorText("ffff2626", "Allied-player Blacklist:")
			.. " " .. PlainText(CUI:FormatBlacklistIdentity(row.name, row.realm))
		if row.personal and row.personal.reason ~= "" then message = message .. " — " .. PlainText(row.personal.reason) end
		OrderContributions(row)
		for _, contribution in ipairs(row.contributions) do
			message = message .. " · " .. PlainText(contribution.author)
			if contribution.reason ~= "" then message = message .. ": " .. PlainText(contribution.reason) end
		end
		DEFAULT_CHAT_FRAME:AddMessage(message)
	end
	local sound = CUI.db.profile.blacklist.sound
	if sound and sound ~= "" then
		local path = LibStub("LibSharedMedia-3.0"):Fetch("sound", sound, true)
		if path then PlaySoundFile(path, "Master") end
	end
end

local function IsReplacement(previous, guid)
	if not guid then return false end
	if previous.guid then return previous.guid ~= guid end
	-- This GUID already belonged to another member when the listed member's GUID was hidden.
	return previousUnitsByGUID[guid] ~= nil
end

local function MemberPriority(previous, guid)
	if previous then
		if guid and previous.guid == guid then return 3 end
		if IsReplacement(previous, guid) then return 0 end
	end
	return guid and 2 or 1
end

-- A partial identity can keep an existing reminder only if every readable part agrees.
local function Compatible(previous, key, member)
	return member and not IsReplacement(previous, member.guid)
		and IdentityKey(member.name or previous.name, member.realm or previous.realm) == key
end

local function KeepReminder(present, key, previous, member)
	if not Compatible(previous, key, member) then return end
	previous.unit, previous.guid = member.unit, member.guid or previous.guid
	present[key] = previous
end

-- A party-to-raid move can change the slot and reveal a GUID while hiding
-- another field. Accept a partial move only when both sides are unique.
local function KeepPartialMoves(present, unitsByGUID, slots)
	if not next(slots) then return end
	local candidates, claims = {}, {}
	for key, previous in pairs(warned) do
		if not present[key] and not unitsByGUID[previous.guid] then
			for unit, member in pairs(slots) do
				if (member.name or member.realm) and Compatible(previous, key, member) then
					candidates[key] = candidates[key] == nil and unit or false
					claims[unit] = claims[unit] == nil and key or false
				end
			end
		end
	end
	for key, unit in pairs(candidates) do
		if unit and claims[unit] == key then
			KeepReminder(present, key, warned[key], slots[unit])
			slots[unit] = nil
		end
	end
	-- With no stronger evidence a slot can keep its own compatible occupant.
	for key, previous in pairs(warned) do
		if not present[key] and not unitsByGUID[previous.guid] then
			KeepReminder(present, key, previous, slots[previous.unit])
		end
	end
end

local function ScanRoster()
	local raid = IsInRaid()
	if IsSecret(raid) or type(raid) ~= "boolean" then return end
	local count = GetNumGroupMembers()
	if IsSecret(count) or type(count) ~= "number" then return end
	if not raid then count = count - 1 end
	if count <= 0 then
		warned, previousUnitsByGUID = {}, {}
		return
	end
	local playerName, playerRealm = UnitNameParts("player")
	local playerKey = playerName and playerRealm and IdentityKey(playerName, playerRealm)
	local playerGUID = ReadUnitGUID("player")
	local order, members, unitsByGUID, unreadableSlots = {}, {}, {}, {}
	for index = 1, count do
		local unit = (raid and "raid" or "party") .. index
		local name, realm = UnitNameParts(unit)
		local key = name and realm and IdentityKey(name, realm)
		local guid = ReadUnitGUID(unit)
		if guid then unitsByGUID[guid] = unit end
		local isPlayer = (key and key == playerKey) or (guid and guid == playerGUID)
		if not isPlayer and key then
			-- A moving member's old slot can briefly show the same name.
			-- Choose one representative, favoring the known GUID in either slot.
			local selected = members[key]
			if not selected then order[#order + 1] = key end
			if not selected or MemberPriority(warned[key], guid) > MemberPriority(warned[key], selected.guid) then
				members[key] = { unit = unit, guid = guid, name = name, realm = realm }
			end
		elseif not isPlayer then
			unreadableSlots[unit] = { unit = unit, guid = guid, name = name, realm = realm }
		end
	end
	-- A partial name with the original GUID also outranks a stale duplicate.
	local present, matches = {}
	for key, previous in pairs(warned) do
		local unit = unitsByGUID[previous.guid]
		if unit then
			KeepReminder(present, key, previous, unreadableSlots[unit])
			unreadableSlots[unit] = nil
		end
	end
	-- Read current reports once, only if a member needs checking. Preserve roster order during moves.
	for _, key in ipairs(order) do
		if not present[key] then
			local member, previous = members[key], warned[key]
			if previous and not IsReplacement(previous, member.guid) then
				member.guid = member.guid or previous.guid
				present[key] = member
			elseif not raid or playerKey or (playerGUID and member.guid) then
				-- Raid slots include the player. Defer uncertain new matches.
				matches = matches or ReportsByKey(members)
				if matches[key] then
					Warn(matches[key])
					present[key] = member
				end
			end
		end
	end
	KeepPartialMoves(present, unitsByGUID, unreadableSlots)
	warned, previousUnitsByGUID = present, unitsByGUID
end

function CUI:BlacklistEntriesChanged(fromGuild)
	if not fromGuild then self:BlacklistGuildEntriesChanged() end
	if activeSettings then ScanRoster() end
end

function CUI:SaveBlacklistEntry(identity, reason, original)
	identity = Trim(identity)
	local first, last = identity:find(IdentitySeparator(), 1, true)
	if not first then
		return false, UsesRegionalNames() and "Enter a character name as Firstname Lastname."
			or "Enter a character name as Charname-Realm."
	end
	local entry, errorMessage = NormalizeEntry(identity:sub(1, first - 1), identity:sub(last + 1), reason)
	if not entry then return false, errorMessage end
	local entries = self.db.profile.blacklist.entries
	local key = IdentityKey(entry.name, entry.realm)
	local originalIndex
	for index, current in ipairs(entries) do
		if current == original then
			originalIndex = index
		elseif IdentityKey(current.name, current.realm) == key then
			return false, "That character already has a personal entry."
		end
	end
	if original and not originalIndex then return false, "That entry is no longer in this profile." end
	entries[originalIndex or (#entries + 1)] = entry
	self:BlacklistEntriesChanged()
	return true
end

function CUI:RemoveBlacklistEntry(entry)
	for index, current in ipairs(self.db.profile.blacklist.entries) do
		if current == entry then
			table.remove(self.db.profile.blacklist.entries, index)
			self:BlacklistEntriesChanged()
			self:RefreshBlacklistOptions()
			return
		end
	end
end

local function AddMenuItem(_, rootDescription, context)
	if not activeSettings or IsSecret(context) or type(context) ~= "table" then return end
	local unit = context.unit
	if IsSecret(unit) then return end
	if unit == nil then unit = context.unitToken end
	if CUI:IsOpposingPlayer(unit) ~= false then return end
	local name, realm = UnitNameParts(unit)
	if not name or not realm then return end
	local playerName, playerRealm = UnitNameParts("player")
	if playerName and playerRealm and IdentityKey(name, realm) == IdentityKey(playerName, playerRealm) then return end
	local profile = activeSettings
	rootDescription:CreateDivider()
	rootDescription:CreateButton(CUI:FormatContextMenuLabel("Add to Allied-player Blacklist"), function()
		if activeSettings == profile then
			local key = IdentityKey(name, realm)
			for _, entry in ipairs(profile.entries) do
				if IdentityKey(entry.name, entry.realm) == key then
					CUI:PromptBlacklistEntry(name, realm, entry)
					return
				end
			end
			CUI:PromptBlacklistEntry(name, realm)
		end
	end)
end

local function UpdateMenu(active)
	for _, tag in ipairs(MENU_TAGS) do
		local registration = menuRegistrations[tag]
		if active and not registration and Menu and Menu.ModifyMenu then
			menuRegistrations[tag] = Menu.ModifyMenu(tag, AddMenuItem) or true
		elseif not active and type(registration) == "table" and registration.Unregister then
			registration:Unregister()
			menuRegistrations[tag] = nil
		end
	end
end

local function OnRosterEvent(_, event, unit)
	if event == "UNIT_NAME_UPDATE" then
		if IsSecret(unit) or type(unit) ~= "string" then return end
		if unit ~= "player" and not unit:match("^party%d+$") and not unit:match("^raid%d+$") then return end
	end
	if event == "PLAYER_GUILD_UPDATE" and (IsSecret(unit) or (unit and unit ~= "player")) then return end
	if event == "PLAYER_GUILD_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
		CUI:RefreshBlacklistOptions()
	end
	ScanRoster()
end

function CUI:UpdateBlacklist(applyingProfile)
	local settings = self.db.profile.blacklist
	local wasActive = activeSettings ~= nil
	local desiredSettings = settings.active and settings or nil
	if activeSettings ~= desiredSettings then warned, previousUnitsByGUID = {}, {} end
	activeSettings = desiredSettings
	UpdateMenu(activeSettings)
	if not activeSettings then
		if monitor then
			monitor:UnregisterAllEvents()
			monitor:SetScript("OnEvent", nil)
		end
		self:UpdateBlacklistGuildSync(applyingProfile)
		return
	end
	if not wasActive then
		monitor = monitor or CreateFrame("Frame")
		monitor:SetScript("OnEvent", OnRosterEvent)
		monitor:RegisterEvent("GROUP_ROSTER_UPDATE")
		monitor:RegisterEvent("PLAYER_ENTERING_WORLD")
		monitor:RegisterEvent("PLAYER_GUILD_UPDATE")
		monitor:RegisterEvent("UNIT_NAME_UPDATE")
		monitor:RegisterEvent("PLAYER_REGEN_ENABLED")
	end
	self:UpdateBlacklistGuildSync(applyingProfile)
	ScanRoster()
end

-- Use the same identity validation for local and received entries.
CUI.BlacklistIdentity = { NormalizeEntry = NormalizeEntry, Key = IdentityKey }
