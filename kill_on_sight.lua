local CUI = CUI

local monitor
local alertedUnits = {}
local alertFrame
local alertText
local alertGeneration = 0
local alertTimer
local activeAlertEntry
local activeAlertLabel
local previewActive = false

local function BuildKillOnSightMessage(entry, label, reasonOnNewLine)
	local settings = CUI.db.profile.killOnSight.alert
	local labelHex = CUI:RGBPercToHex(unpack(settings.labelColor))
	local nameHex = CUI:RGBPercToHex(unpack(settings.nameColor))
	local message = string.format("|cff%s%s Kill on Sight:|r |cff%s%s|r", labelHex, label, nameHex, entry.name)
	if entry.reason and entry.reason ~= "" then
		if reasonOnNewLine then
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
		alertText:SetText(BuildKillOnSightMessage(activeAlertEntry, activeAlertLabel, true))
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
	previewActive = enabled and settings.screen.enabled or false
	if not previewActive then
		alertGeneration = alertGeneration + 1
		if alertTimer then alertTimer:Cancel(); alertTimer = nil end
		if alertFrame then alertFrame:Hide() end
		return
	end

	EnsureAlertFrame()
	activeAlertEntry = { name = "Example Character", reason = "Example reason" }
	activeAlertLabel = "Character"
	self:UpdateKillOnSightAlertStyle()
	self:UpdateKillOnSightAlertPosition()
	alertText:SetText(BuildKillOnSightMessage(activeAlertEntry, activeAlertLabel, true))
	alertGeneration = alertGeneration + 1
	alertFrame:Show()
end

local function ShowKillOnSightAlert(entry, label)
	local settings = CUI.db.profile.killOnSight.alert
	if not settings.screen.enabled then
		return
	end
	EnsureAlertFrame()
	CUI:UpdateKillOnSightAlertStyle()
	CUI:UpdateKillOnSightAlertPosition()
	activeAlertEntry, activeAlertLabel = entry, label
	alertText:SetText(BuildKillOnSightMessage(entry, label, true))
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

local function IsReadable(value)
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

local function GetUnitName(unit)
	if type(UnitName) ~= "function" then
		return nil
	end
	local ok, name, surname = pcall(UnitName, unit)
	if ok then
		return name, surname
	end
end

local function GetUnitGuild(unit)
	if type(GetGuildInfo) ~= "function" then
		return nil
	end
	local ok, guild = pcall(GetGuildInfo, unit)
	if ok then
		return guild
	end
end

local function IsOpposingUnit(unit)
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

local function CheckNameplate(unit)
	if not IsOpposingUnit(unit) then
		alertedUnits[unit] = nil
		return
	end

	local name, surname = GetUnitName(unit)
	local guild = GetUnitGuild(unit)
	local entry = FindMatch(name, "character")
	if not entry and IsReadable(name) and IsReadable(surname) and surname ~= "" then
		entry = FindMatch(name .. " " .. surname, "character")
	end
	if not entry then
		entry = FindMatch(guild, "guild")
	end
	if entry then
		if not alertedUnits[unit] then
			alertedUnits[unit] = true
			local label = entry.type == "guild" and "Guild" or "Character"
			local message = BuildKillOnSightMessage(entry, label, false)
			if CUI.db.profile.killOnSight.alert.chat and DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
				DEFAULT_CHAT_FRAME:AddMessage(message)
			end
			ShowKillOnSightAlert(entry, label)
			PlayKillOnSightSound()
		end
	else
		alertedUnits[unit] = nil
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
	if not self.db.profile.killOnSight.enabled then
		if monitor then
			monitor:UnregisterAllEvents()
			monitor:SetScript("OnEvent", nil)
			monitor:Hide()
			monitor = nil
		end
		wipe(alertedUnits)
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
				alertedUnits[unit] = nil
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
	ScanVisibleNameplates()
	CheckNameplate("target")
	CheckNameplate("focus")
	CheckNameplate("mouseover")
end
