local CUI = CUI

local monitor
local alertedUnits = {}
local alertedIdentityCounts = {}
local alertFrame
local alertText
local alertGeneration = 0
local alertTimer
local activeAlertEntry
local activeAlertLabel
local activeAlertCharacterName
local previewActive = false
local IsReadable, GetUnitName, GetUnitGuild, IsOpposingUnit

local function Trim(value)
	return type(value) == "string" and value:match("^%s*(.-)%s*$") or ""
end

function CUI:AddKillOnSightEntry(name, entryType)
	name = Trim(name)
	if name == "" or (entryType ~= "character" and entryType ~= "guild") then
		return false
	end
	local entries = self.db.profile.killOnSight.entries
	for _, entry in ipairs(entries) do
		if (entry.type or "character") == entryType and entry.name:lower() == name:lower() then
			return false
		end
	end
	table.insert(entries, { type = entryType, name = name, reason = "" })
	self:UpdateKillOnSightMonitor()
	if self.configOptions then
		LibStub("AceConfigRegistry-3.0"):NotifyChange("ChanUI")
	end
	if self.RefreshOptionsWindow then self:RefreshOptionsWindow() end
	return true
end

local function AddKillOnSightMenuItems(_, rootDescription, contextData)
	if not CUI.db.profile.killOnSight.active then
		return
	end
	local unit = contextData and (contextData.unit or contextData.unitToken) or "target"
	if type(unit) ~= "string" or not IsOpposingUnit or not IsOpposingUnit(unit) then
		return
	end

	local name, surname = GetUnitName(unit)
	local guild = GetUnitGuild(unit)
	local hasCharacter = IsReadable(name) and Trim(name) ~= ""
	local hasGuild = IsReadable(guild) and Trim(guild) ~= ""
	if not hasCharacter and not hasGuild then
		return
	end

	local classColorHex = "ffffff"
	if type(UnitClass) == "function" then
		local ok, _, classFile = pcall(UnitClass, unit)
		if ok and IsReadable(classFile) and RAID_CLASS_COLORS then
			local color = RAID_CLASS_COLORS[classFile]
			if color and color.r and color.g and color.b then
				classColorHex = CUI:RGBPercToHex(color.r, color.g, color.b)
			end
		end
	end

	rootDescription:CreateDivider()
	if hasCharacter then
		local characterName = name
		if IsReadable(surname) and Trim(surname) ~= "" then
			characterName = name .. " " .. surname
		end
		local characterLabel = string.format("|cff479bffCUI:|r Add |cff%s%s|r to Kill on Sight", classColorHex, name)
		rootDescription:CreateButton(characterLabel, function()
			CUI:AddKillOnSightEntry(characterName, "character")
		end)
	end
	if hasGuild then
		rootDescription:CreateButton("|cff479bffCUI:|r Add Guild to Kill on Sight", function()
			CUI:AddKillOnSightEntry(guild, "guild")
		end)
	end
end

local function RegisterKillOnSightMenu()
	if Menu and Menu.ModifyMenu then
		for _, menuTag in ipairs({ "MENU_UNIT_TARGET", "MENU_UNIT_ENEMY_PLAYER", "MENU_UNIT_PLAYER" }) do
			Menu.ModifyMenu(menuTag, AddKillOnSightMenuItems)
		end
	end
end

local function BuildKillOnSightMessage(entry, label, reasonOnNewLine, characterName)
	local settings = CUI.db.profile.killOnSight.alert
	local labelHex = CUI:RGBPercToHex(unpack(settings.labelColor))
	local nameHex = CUI:RGBPercToHex(unpack(settings.nameColor))
	local message
	if entry.type == "guild" and IsReadable(characterName) and characterName ~= "" then
		local separator = reasonOnNewLine and "\n" or " "
		message = string.format(
			"|cff%sKill on Sight:|r |cff%s%s|r%s|cff%sIn guild:|r |cff%s%s|r",
			labelHex, nameHex, characterName, separator, labelHex, nameHex, entry.name
		)
	else
		message = string.format("|cff%s%s Kill on Sight:|r |cff%s%s|r", labelHex, label, nameHex, entry.name)
	end
	if entry.reason and entry.reason ~= "" then
		if reasonOnNewLine and entry.type ~= "guild" then
			message = message .. "\n|cff" .. labelHex .. entry.reason .. "|r"
		else
			message = message .. " |cff" .. labelHex .. "(" .. entry.reason .. ")|r"
		end
	end
	return message
end

local function EnsureAlertFrame()
	if alertFrame then
		return
	end
	alertFrame = CreateFrame("Frame", "ChanUIKillOnSightAlert", UIParent)
	alertFrame:SetSize(1000, 180)
	alertFrame:SetFrameStrata("HIGH")
	alertFrame:Hide()
	alertText = alertFrame:CreateFontString(nil, "OVERLAY")
	alertText:SetAllPoints(alertFrame)
	alertText:SetJustifyH("CENTER")
	alertText:SetJustifyV("MIDDLE")
	alertText:SetWordWrap(true)
end

function CUI:UpdateKillOnSightAlertStyle()
	if not alertText then
		return
	end
	local settings = self.db.profile.killOnSight.alert.font
	self:SetFont(alertText, settings.name, settings.size, settings.outline, "KillOnSightAlert")
	alertText:SetTextColor(1, 1, 1)
	alertText:SetShadowColor(0, 0, 0, 1)
	alertText:SetShadowOffset(2, -2)
end

function CUI:UpdateKillOnSightAlertColors()
	if alertText and activeAlertEntry and activeAlertLabel and alertFrame:IsShown() then
		alertText:SetText(BuildKillOnSightMessage(activeAlertEntry, activeAlertLabel, true, activeAlertCharacterName))
	end
end

function CUI:UpdateKillOnSightAlertPosition()
	if not alertFrame then
		return
	end
	local position = self.db.profile.killOnSight.alert.positioning
	alertFrame:ClearAllPoints()
	alertFrame:SetPoint(position.frameAnchor, UIParent, position.anchor, position.relX, position.relY)
end

function CUI:SetKillOnSightPreview(enabled)
	local settings = self.db.profile.killOnSight.alert
	previewActive = enabled and self.db.profile.killOnSight.active and settings.screen.enabled or false
	-- A real alert may have started its five-second timer while the options
	-- preview was visible. Own the timer here so it cannot resurrect a preview
	-- after the options window has closed.
	alertGeneration = alertGeneration + 1
	if alertTimer then alertTimer:Cancel(); alertTimer = nil end
	if not previewActive then
		if alertFrame then alertFrame:Hide() end
		activeAlertEntry, activeAlertLabel, activeAlertCharacterName = nil, nil, nil
		return
	end

	EnsureAlertFrame()
	activeAlertEntry = { name = "Example Character", reason = "Example reason" }
	activeAlertLabel = "Character"
	activeAlertCharacterName = nil
	self:UpdateKillOnSightAlertStyle()
	self:UpdateKillOnSightAlertPosition()
	alertText:SetText(BuildKillOnSightMessage(activeAlertEntry, activeAlertLabel, true))
	alertFrame:Show()
end

local function ShowKillOnSightAlert(entry, label, characterName)
	local settings = CUI.db.profile.killOnSight.alert
	if not settings.screen.enabled then
		return
	end
	EnsureAlertFrame()
	CUI:UpdateKillOnSightAlertStyle()
	CUI:UpdateKillOnSightAlertPosition()
	activeAlertEntry, activeAlertLabel, activeAlertCharacterName = entry, label, characterName
	alertText:SetText(BuildKillOnSightMessage(entry, label, true, characterName))
	alertGeneration = alertGeneration + 1
	local generation = alertGeneration
	alertFrame:Show()
	if alertTimer then alertTimer:Cancel() end
	alertTimer = C_Timer.NewTimer(5, function()
		alertTimer = nil
		if alertGeneration == generation and alertFrame then
			if previewActive then
				CUI:SetKillOnSightPreview(true)
			else
				alertFrame:Hide()
			end
		end
	end)
end

local function PlayKillOnSightSound()
	local soundName = CUI.db.profile.killOnSight.alert.sound
	if not soundName or soundName == "" then
		return
	end
	local soundPath = LibStub("LibSharedMedia-3.0"):Fetch("sound", soundName)
	if soundPath then
		PlaySoundFile(soundPath, "Master")
	end
end

IsReadable = function(value)
	return value ~= nil and type(value) == "string" and (not issecretvalue or not issecretvalue(value))
end

local function FindMatch(value, entryType)
	if not IsReadable(value) then
		return nil
	end
	local normalized = value:lower()
	for _, entry in ipairs(CUI.db.profile.killOnSight.entries) do
		local currentType = entry.type or "character"
		if currentType == entryType and entry.name:lower() == normalized then
			return entry
		end
	end
	return nil
end

GetUnitName = function(unit)
	if type(UnitName) ~= "function" then
		return nil
	end
	local ok, name, surname = pcall(UnitName, unit)
	if ok then
		return name, surname
	end
end

GetUnitGuild = function(unit)
	if type(GetGuildInfo) ~= "function" then
		return nil
	end
	local ok, guild = pcall(GetGuildInfo, unit)
	if ok then
		return guild
	end
end

IsOpposingUnit = function(unit)
	if type(UnitIsPlayer) ~= "function" then
		return false
	end
	local ok, isPlayer = pcall(UnitIsPlayer, unit)
	if not ok or (issecretvalue and issecretvalue(isPlayer)) or isPlayer ~= true then
		return false
	end

	local function PredicateIsTrue(predicate)
		if type(predicate) ~= "function" then
			return false
		end
		local success, result = pcall(predicate, "player", unit)
		return success and not (issecretvalue and issecretvalue(result)) and result == true
	end
	return PredicateIsTrue(UnitIsEnemy) or PredicateIsTrue(UnitCanAttack)
end

local function ClearUnitAlert(unit)
	local identity = alertedUnits[unit]
	if not identity then return end
	alertedUnits[unit] = nil
	local count = (alertedIdentityCounts[identity] or 1) - 1
	if count <= 0 then
		alertedIdentityCounts[identity] = nil
	else
		alertedIdentityCounts[identity] = count
	end
end

local function CheckNameplate(unit)
	local settings = CUI.db.profile.killOnSight
	if not settings.active or not settings.enabled then
		ClearUnitAlert(unit)
		return
	end
	if not IsOpposingUnit(unit) then
		ClearUnitAlert(unit)
		return
	end

	local name, surname = GetUnitName(unit)
	local guild = GetUnitGuild(unit)
	local characterName = name
	if IsReadable(name) and IsReadable(surname) and Trim(surname) ~= "" then
		characterName = name .. " " .. surname
	end
	local entry = FindMatch(name, "character")
	if not entry and IsReadable(name) and IsReadable(surname) and surname ~= "" then
		entry = FindMatch(name .. " " .. surname, "character")
	end
	if not entry then
		entry = FindMatch(guild, "guild")
	end
	if entry then
		local identity
		if type(UnitGUID) == "function" then
			local ok, guid = pcall(UnitGUID, unit)
			if ok and IsReadable(guid) then identity = "guid:" .. guid end
		end
		if not identity and IsReadable(name) then
			local realm = IsReadable(surname) and surname or ""
			identity = "name:" .. name:lower() .. "-" .. realm:lower()
		end
		if not identity then
			ClearUnitAlert(unit)
			return
		end

		if alertedUnits[unit] ~= identity then
			ClearUnitAlert(unit)
			alertedUnits[unit] = identity
			alertedIdentityCounts[identity] = (alertedIdentityCounts[identity] or 0) + 1
			if alertedIdentityCounts[identity] == 1 then
				local label = entry.type == "guild" and "Guild" or "Character"
				local message = BuildKillOnSightMessage(entry, label, false, characterName)
				if CUI.db.profile.killOnSight.alert.chat and DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
					DEFAULT_CHAT_FRAME:AddMessage(message)
				end
				ShowKillOnSightAlert(entry, label, characterName)
				PlayKillOnSightSound()
			end
		end
	else
		ClearUnitAlert(unit)
	end
end

local function ScanVisibleNameplates()
	if not UnitExists then
		return
	end
	for index = 1, 40 do
		local unit = "nameplate" .. index
		if UnitExists(unit) then
			CheckNameplate(unit)
		end
	end
end

function CUI:UpdateKillOnSightMonitor()
	local settings = self.db.profile.killOnSight
	if not settings.active or not settings.enabled then
		if monitor then
			monitor:UnregisterAllEvents()
			monitor:SetScript("OnEvent", nil)
			monitor:Hide()
			monitor = nil
		end
		wipe(alertedUnits)
		wipe(alertedIdentityCounts)
		if not settings.active then
			previewActive = false
		end
		alertGeneration = alertGeneration + 1
		if alertTimer then alertTimer:Cancel(); alertTimer = nil end
		if not previewActive then
			if alertFrame then alertFrame:Hide() end
		end
		return
	end

	if not monitor then
		monitor = CreateFrame("Frame")
		monitor:SetScript("OnEvent", function(_, event, unit)
			if event == "NAME_PLATE_UNIT_ADDED" then
				CheckNameplate(unit)
			elseif event == "NAME_PLATE_UNIT_REMOVED" then
				ClearUnitAlert(unit)
			elseif event == "PLAYER_GUILD_UPDATE" then
				ScanVisibleNameplates()
				CheckNameplate("target")
				CheckNameplate("focus")
				CheckNameplate("mouseover")
			elseif event == "PLAYER_TARGET_CHANGED" then
				CheckNameplate("target")
			elseif event == "PLAYER_FOCUS_CHANGED" then
				CheckNameplate("focus")
			elseif event == "UPDATE_MOUSEOVER_UNIT" then
				CheckNameplate("mouseover")
			elseif unit then
				CheckNameplate(unit)
			end
		end)
	end

	monitor:UnregisterAllEvents()
	monitor:RegisterEvent("NAME_PLATE_UNIT_ADDED")
	monitor:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
	monitor:RegisterEvent("UNIT_NAME_UPDATE")
	monitor:RegisterEvent("PLAYER_GUILD_UPDATE")
	monitor:RegisterEvent("PLAYER_TARGET_CHANGED")
	monitor:RegisterEvent("PLAYER_FOCUS_CHANGED")
	monitor:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
	wipe(alertedUnits)
	wipe(alertedIdentityCounts)
	ScanVisibleNameplates()
	CheckNameplate("target")
	CheckNameplate("focus")
	CheckNameplate("mouseover")
end

RegisterKillOnSightMenu()
