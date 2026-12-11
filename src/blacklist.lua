local CUI = CUI
local MENU_TAGS = { "MENU_UNIT_TARGET", "MENU_UNIT_PLAYER", "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER", "MENU_UNIT_RAID" }
local menuRegistrations = {}
local monitor, activeSettings
local warned = {}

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

local function NormalizeEntry(name, realm, reason)
	name, realm, reason = Trim(name), Trim(realm), Trim(reason)
	if name == "" or #name > 64 or name:find("[%s%c|%-]") or name == UNKNOWNOBJECT then
		return nil, "Enter a valid character name."
	end
	if realm == "" or #realm > 96 or realm:find("[%c|]") then
		return nil, UsesRegionalNames() and "Enter a surname." or "Enter a realm."
	end
	if #reason > 512 or reason:find("%c") then
		return nil, "Enter a reason of up to 512 bytes on one line."
	end
	return { name = name, realm = realm, reason = reason }
end

local function UnitIdentity(unit)
	local ok, name, realm = pcall(UnitFullName, unit)
	if not ok or IsSecret(name) or IsSecret(realm) or Trim(name) == "" then return end
	if not UsesRegionalNames() and Trim(realm) == "" then realm = GetNormalizedRealmName() end
	local entry = NormalizeEntry(name, realm)
	if entry then return entry.name, entry.realm end
end

local function ReadUnitGUID(unit)
	if not UnitGUID then return end
	local ok, guid = pcall(UnitGUID, unit)
	if ok and not IsSecret(guid) and type(guid) == "string" and guid ~= "" then return guid end
end

local function PlainText(value)
	return (value:gsub("|", "||"))
end

function CUI:GetBlacklistEntries()
	local byKey, rows = {}, {}
	local function Add(entry, author)
		local key = IdentityKey(entry.name, entry.realm)
		local row = byKey[key]
		if not row then
			row = { key = key, name = entry.name, realm = entry.realm, contributions = {} }
			byKey[key] = row
			rows[#rows + 1] = row
		end
		if author then
			row.contributions[#row.contributions + 1] = { author = author, reason = entry.reason }
		else
			row.personal = entry
		end
	end
	for _, entry in ipairs(self.db.profile.blacklist.entries) do Add(entry) end
	for _, snapshot in pairs(self:GetBlacklistGuildContributions() or {}) do
		for _, entry in ipairs(snapshot.entries) do Add(entry, snapshot.publisher) end
	end
	table.sort(rows, function(first, second) return first.key < second.key end)
	for _, row in ipairs(rows) do
		table.sort(row.contributions, function(first, second) return first.author < second.author end)
	end
	return rows
end

local function Warn(row)
	if DEFAULT_CHAT_FRAME then
		local message = CUI:ColorText("ffff2626", "Allied-player Blacklist:")
			.. " " .. PlainText(CUI:FormatBlacklistIdentity(row.name, row.realm))
		if row.personal and row.personal.reason ~= "" then message = message .. " — " .. PlainText(row.personal.reason) end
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

local function ScanRoster()
	local raid = IsInRaid()
	if IsSecret(raid) or type(raid) ~= "boolean" then return end
	local count = GetNumGroupMembers()
	if IsSecret(count) or type(count) ~= "number" then return end
	if not raid then count = count - 1 end
	if count <= 0 then
		warned = {}
		return
	end
	local matches = {}
	for _, row in ipairs(CUI:GetBlacklistEntries()) do matches[row.key] = row end
	local playerName, playerRealm = UnitIdentity("player")
	local playerKey = playerName and IdentityKey(playerName, playerRealm)
	local present, unreadableByGUID, unreadableSlots = {}, {}, {}
	for index = 1, count do
		local unit = (raid and "raid" or "party") .. index
		local name, realm = UnitIdentity(unit)
		if name then
			local key = IdentityKey(name, realm)
			if not raid or (playerKey and key ~= playerKey) then
				local previous = warned[key]
				if matches[key] or previous then
					if not previous then Warn(matches[key]) end
					present[key] = { unit = unit, guid = ReadUnitGUID(unit) or (previous and previous.guid) }
				end
			end
		else
			local guid = ReadUnitGUID(unit)
			if guid then unreadableByGUID[guid] = unit end
			unreadableSlots[unit] = guid or false
		end
	end
	-- Follow a member whose name became unreadable by GUID, or by their last slot when the GUID is unavailable.
	for key, previous in pairs(warned) do
		if not present[key] and previous.guid then
			local unit = unreadableByGUID[previous.guid]
			if unit then
				present[key] = { unit = unit, guid = previous.guid }
				unreadableSlots[unit] = nil
			end
		end
	end
	for key, previous in pairs(warned) do
		local guid = unreadableSlots[previous.unit]
		if not present[key] and (guid == false or (guid and not previous.guid)) then
			present[key] = { unit = previous.unit, guid = guid or previous.guid }
			unreadableSlots[previous.unit] = nil
		end
	end
	warned = present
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
	if IsSecret(unit) or type(unit) ~= "string" then return end
	local ok, isPlayer = pcall(UnitIsPlayer, unit)
	if not ok or IsSecret(isPlayer) or not isPlayer then return end
	local name, realm = UnitIdentity(unit)
	if not name then return end
	local playerName, playerRealm = UnitIdentity("player")
	if playerName and IdentityKey(name, realm) == IdentityKey(playerName, playerRealm) then return end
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
	if event == "UNIT_NAME_UPDATE" and not IsSecret(unit) and type(unit) == "string"
		and not unit:match("^party%d+$") and not unit:match("^raid%d+$") then return end
	if event == "PLAYER_GUILD_UPDATE" then
		if IsSecret(unit) or (unit and unit ~= "player") then return end
		CUI:InvalidateBlacklistGuildRoster()
		CUI:UpdateBlacklistGuildSync()
		CUI:RefreshBlacklistOptions()
	elseif event == "PLAYER_ENTERING_WORLD" then
		CUI:UpdateBlacklistGuildSync()
		CUI:RefreshBlacklistOptions()
	end
	ScanRoster()
end

function CUI:UpdateBlacklist()
	local settings = self.db.profile.blacklist
	local wasActive = activeSettings ~= nil
	local desiredSettings = settings.active and settings or nil
	if activeSettings ~= desiredSettings then warned = {} end
	activeSettings = desiredSettings
	UpdateMenu(activeSettings)
	if not activeSettings then
		if monitor then
			monitor:UnregisterAllEvents()
			monitor:SetScript("OnEvent", nil)
		end
		self:UpdateBlacklistGuildSync()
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
	self:UpdateBlacklistGuildSync()
	ScanRoster()
end

-- Use the same identity validation for local and received entries.
CUI.BlacklistIdentity = { NormalizeEntry = NormalizeEntry, Key = IdentityKey }
