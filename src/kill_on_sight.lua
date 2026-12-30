local CUI = CUI
local UI = CUI.OptionsUI

local SOUND_COOLDOWN = 5
local ALERT_DURATION = 5
local PREVIEW_ALERT = { entry = { name = "Example Character", reason = "Example reason" }, label = "Character" }

local monitor, RescanUnits
local monitoring = false
local alertedUnits = {}
local soundCooldowns = {}
local alertFrame
local alertText
local liveAlert
local previewRequested = false
local IsReadable, GetUnitName, GetUnitGuild

local deathPrompt
local RefreshDeathActions

local function Trim(value)
	return type(value) == "string" and value:match("^%s*(.-)%s*$") or ""
end

local killList

local function EntryKey(kind, name)
	return kind .. ":" .. Trim(name):lower()
end

local function GetClassColorHex(lookup, identity)
	if type(lookup) ~= "function" or not RAID_CLASS_COLORS then return end
	local ok, _, classFile = pcall(lookup, identity)
	local color = ok and IsReadable(classFile) and RAID_CLASS_COLORS[classFile]
	if color and color.r and color.g and color.b then
		return CUI:RGBPercToHex(color.r, color.g, color.b)
	end
end

local function PlainText(text)
	return (text:gsub("|", "||"))
end

local function GetKillList()
	local settings = CUI.db.profile.killOnSight
	if killList and killList.settings == settings then return killList end
	local list = { settings = settings, targets = {}, byKey = {} }
	local function Add(entry, publisher)
		local kind = entry.type or "character"
		local key = EntryKey(kind, entry.name)
		local target = list.byKey[key]
		if not target then
			target = { key = key, type = kind, name = Trim(entry.name), reason = "", reports = {} }
			list.byKey[key] = target
			list.targets[#list.targets + 1] = target
		end
		if not publisher then target.personal = entry end
		if target.reason == "" then target.reason = Trim(entry.reason) end
		target.reports[#target.reports + 1] = { entry = entry, publisher = publisher }
	end
	for _, entry in ipairs(settings.entries) do Add(entry) end
	local cache = CUI:GetKillOnSightGuildContributions() or {}
	local publishers = {}
	for sender in pairs(cache) do publishers[#publishers + 1] = sender end
	table.sort(publishers)
	for _, sender in ipairs(publishers) do
		local snapshot = cache[sender]
		for _, entry in ipairs(snapshot.entries) do Add(entry, snapshot.publisher) end
	end
	killList = list
	return list
end

local function FindMatch(value, entryType)
	if IsReadable(value) then return GetKillList().byKey[EntryKey(entryType, value)] end
end

function CUI:GetKillOnSightEntries()
	local list = GetKillList()
	if list.rows then return list.rows end
	local player = self:GetKillOnSightPlayer()
	local rows = {}
	for _, target in ipairs(list.targets) do
		local row = {
			key = target.key, type = target.type, personal = target.personal,
			name = PlainText(target.name), reason = PlainText(target.reason), details = {},
		}
		rows[#rows + 1] = row
		local authors = {}
		for _, report in ipairs(target.reports) do
			local author, publisher = report.entry.author, report.publisher
			local label = author and ((player and author:lower() == player:lower()) and "you" or PlainText(author))
				or (publisher and ("Original author unknown · Shared by " .. PlainText(publisher)) or "Original author unknown")
			authors[label] = author ~= nil
			local reason = PlainText(report.entry.reason or "")
			row.details[#row.details + 1] = label .. (reason ~= "" and (" · " .. reason) or "")
		end
		local known, unknown = {}, {}
		for author, isKnown in pairs(authors) do
			local labels = isKnown and known or unknown
			labels[#labels + 1] = author
		end
		table.sort(known)
		table.sort(unknown)
		if known[1] then table.insert(unknown, 1, "Added by " .. table.concat(known, ", ")) end
		row.attribution = table.concat(unknown, "\n")
	end
	list.rows = rows
	return rows
end

function CUI:KillOnSightEntriesChanged(fromGuild)
	killList = nil
	if not fromGuild then self:KillOnSightGuildEntriesChanged() end
	RescanUnits()
	RefreshDeathActions()
	self:NotifyKillListEditors()
end

function CUI:AddKillOnSightEntry(name, entryType, reason)
	name = Trim(name)
	if name == "" or (entryType ~= "character" and entryType ~= "guild") then return false end
	local entries = self.db.profile.killOnSight.entries
	local target = FindMatch(name, entryType)
	if target and target.personal then
		return self:SetKillOnSightEntryReason(target.personal, reason)
	end
	entries[#entries + 1] = { type = entryType, name = name, reason = Trim(reason), author = self:GetKillOnSightPlayer() }
	self:KillOnSightEntriesChanged(false)
	return true
end

function CUI:SetKillOnSightEntryReason(entry, reason)
	if reason == nil then return false end
	reason = Trim(reason)
	for _, current in ipairs(self.db.profile.killOnSight.entries) do
		if current == entry and (entry.reason or "") ~= reason then
			entry.reason = reason
			self:KillOnSightEntriesChanged(false)
			return true
		end
	end
	return false
end

function CUI:RemoveKillOnSightEntry(entry)
	for index, current in ipairs(self.db.profile.killOnSight.entries) do
		if current == entry then
			table.remove(self.db.profile.killOnSight.entries, index)
			self:KillOnSightEntriesChanged(false)
			return true
		end
	end
	return false
end

local function AddKillOnSightMenuItems(_, rootDescription, contextData)
	if not CUI.db.profile.killOnSight.active then
		return
	end
	local unit = contextData and (contextData.unit or contextData.unitToken) or "target"
	if not CUI:IsOpposingPlayer(unit) then
		return
	end

	local name, surname, restrictedSurname = GetUnitName(unit)
	local guild = GetUnitGuild(unit)
	local characterName = not restrictedSurname and name or ""
	if characterName ~= "" and surname then
		characterName = characterName .. " " .. surname
	end
	local characterEntry = FindMatch(characterName, "character")
	local guildEntry = FindMatch(guild, "guild")
	local hasCharacter = characterName ~= "" and not (characterEntry and characterEntry.personal)
	local hasGuild = IsReadable(guild) and Trim(guild) ~= "" and not (guildEntry and guildEntry.personal)
	if not hasCharacter and not hasGuild then return end

	local context = CUI.optionsProfileContext
	local function Add(name, kind)
		if context == CUI.optionsProfileContext and CUI.db.profile.killOnSight.active then
			CUI:AddKillOnSightEntry(name, kind)
		end
	end
	rootDescription:CreateDivider()
	if hasCharacter then
		local classColorHex = GetClassColorHex(UnitClass, unit) or "ffffff"
		local characterLabel = CUI:FormatContextMenuLabel(string.format("Add |cff%s%s|r to Kill on Sight", classColorHex, name))
		rootDescription:CreateButton(characterLabel, function()
			Add(characterName, "character")
		end)
	end
	if hasGuild then
		rootDescription:CreateButton(CUI:FormatContextMenuLabel("Add Guild to Kill on Sight"), function()
			Add(guild, "guild")
		end)
	end
end

local MENU_TAGS = { "MENU_UNIT_TARGET", "MENU_UNIT_ENEMY_PLAYER", "MENU_UNIT_PLAYER" }
local menuRegistrations = {}

local function UpdateKillOnSightMenu(active)
	for _, tag in ipairs(MENU_TAGS) do
		local registration = menuRegistrations[tag]
		if active and not registration and Menu and Menu.ModifyMenu then
			-- Forever 1.60.1's Blizzard_Menu returns a CallbackRegistry handle.
			-- On clients without a handle, keep one registration with the active guard.
			menuRegistrations[tag] = Menu.ModifyMenu(tag, AddKillOnSightMenuItems) or true
		elseif not active and type(registration) == "table" and registration.Unregister then
			registration:Unregister()
			menuRegistrations[tag] = nil
		end
	end
end

local function BuildKillOnSightMessage(entry, label, reasonOnNewLine, characterName)
	local settings = CUI.db.profile.killOnSight.alert
	local labelHex = CUI:RGBPercToHex(unpack(settings.labelColor))
	local nameHex = CUI:RGBPercToHex(unpack(settings.nameColor))
	local name, reason = PlainText(entry.name), PlainText(entry.reason or "")
	local message
	if entry.type == "guild" and IsReadable(characterName) and characterName ~= "" then
		local separator = reasonOnNewLine and "\n" or " "
		message = string.format(
			"|cff%sKill on Sight:|r |cff%s%s|r%s|cff%sIn guild:|r |cff%s%s|r",
			labelHex, nameHex, characterName, separator, labelHex, nameHex, name
		)
	else
		message = string.format("|cff%s%s Kill on Sight:|r |cff%s%s|r", labelHex, label, nameHex, name)
	end
	if reason ~= "" then
		if reasonOnNewLine and entry.type ~= "guild" then
			message = message .. "\n|cff" .. labelHex .. reason .. "|r"
		else
			message = message .. " |cff" .. labelHex .. "(" .. reason .. ")|r"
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

local function CurrentAlert()
	if liveAlert then return liveAlert end
	local settings = CUI.db.profile.killOnSight
	if previewRequested and settings.active and settings.alert.screen.enabled then return PREVIEW_ALERT end
end

function CUI:UpdateKillOnSightAlertColors()
	local alert = CurrentAlert()
	if alert then alertText:SetText(BuildKillOnSightMessage(alert.entry, alert.label, true, alert.characterName)) end
end

function CUI:UpdateKillOnSightAlertPosition()
	if not alertFrame then
		return
	end
	local position = self.db.profile.killOnSight.alert.positioning
	alertFrame:ClearAllPoints()
	alertFrame:SetPoint(position.frameAnchor, UIParent, position.anchor, position.relX, position.relY)
end

local function RenderAlert()
	if not CurrentAlert() then
		if alertFrame then alertFrame:Hide() end
		return
	end
	EnsureAlertFrame()
	CUI:UpdateKillOnSightAlertStyle()
	CUI:UpdateKillOnSightAlertPosition()
	CUI:UpdateKillOnSightAlertColors()
	alertFrame:Show()
end

function CUI:SetKillOnSightPreview(visible)
	-- Settings controls what follows a live warning. Only the match owns its timer.
	if previewRequested == visible then return end
	previewRequested = visible
	if not liveAlert then RenderAlert() end
end

local function CancelLiveAlert()
	if not liveAlert then return end
	liveAlert.timer:Cancel()
	liveAlert = nil
end

function CUI:UpdateKillOnSightAlert()
	if not self.db.profile.killOnSight.alert.screen.enabled then CancelLiveAlert() end
	if not liveAlert then RenderAlert() end
end

local function ShowKillOnSightAlert(entry, label, characterName)
	if not CUI.db.profile.killOnSight.alert.screen.enabled then return end
	CancelLiveAlert()
	local alert = { entry = entry, label = label, characterName = characterName }
	liveAlert = alert
	alert.timer = C_Timer.NewTimer(ALERT_DURATION, function()
		if liveAlert ~= alert then return end
		liveAlert = nil
		RenderAlert()
	end)
	RenderAlert()
end

local function Compatible(sighting, identity)
	return (not identity.guid or not sighting.guid or identity.guid == sighting.guid)
		and (not identity.name or not sighting.name or identity.name == sighting.name)
		and (not identity.realm or not sighting.realm or identity.realm == sighting.realm)
end

local FIRST_NAME, QUALIFIED_NAME, GUID = 1, 2, 3
local function MatchStrength(sighting, identity)
	if not Compatible(sighting, identity) then return end
	if identity.guid and identity.guid == sighting.guid then return GUID end
	if identity.name and identity.name == sighting.name then
		return identity.realm and identity.realm == sighting.realm and QUALIFIED_NAME or FIRST_NAME
	end
end

-- Disjoint name-only and GUID-only views can later prove to be one
-- opponent. Coalesce only confirmed histories, preserving the later sound.
local function MergeSightings(sighting)
	for unit, other in pairs(alertedUnits) do
		if other ~= sighting and (MatchStrength(other, sighting) or 0) >= QUALIFIED_NAME then
			alertedUnits[unit] = sighting
		end
	end
	local latest = soundCooldowns[sighting]
	for other, expires in pairs(soundCooldowns) do
		if other ~= sighting and (MatchStrength(other, sighting) or 0) >= QUALIFIED_NAME then
			latest = math.max(latest or 0, expires)
			soundCooldowns[other] = nil
		end
	end
	soundCooldowns[sighting] = latest
end

local function PlayKillOnSightSound(sighting)
	local soundName = CUI.db.profile.killOnSight.alert.sound
	if not soundName or soundName == "" then
		return
	end
	local soundPath = LibStub("LibSharedMedia-3.0"):Fetch("sound", soundName)
	if not soundPath then
		return
	end

	PlaySoundFile(soundPath, "Master")
	soundCooldowns[sighting] = GetTime() + SOUND_COOLDOWN
end

IsReadable = function(value)
	return not (issecretvalue and issecretvalue(value)) and type(value) == "string"
end

local function ReadIdentity(value)
	if not IsReadable(value) then return nil end
	local text = Trim(value)
	if text ~= "" then return text end
end

GetUnitName = function(unit)
	if type(UnitName) ~= "function" then
		return nil
	end
	local ok, name, surname = pcall(UnitName, unit)
	if ok then
		return ReadIdentity(name), ReadIdentity(surname), issecretvalue and issecretvalue(surname)
	end
end

GetUnitGuild = function(unit)
	if type(GetGuildInfo) ~= "function" then
		return nil
	end
	local ok, guild = pcall(GetGuildInfo, unit)
	if ok then return ReadIdentity(guild) end
end

-- Rank evidence the same way for active views and recent sounds. A GUID
-- outweighs a first name. Only an existing view can break a tie.
local function BestSighting(identity, active)
	local match, best, ambiguous = nil, 0, false
	local function Consider(sighting)
		local strength = MatchStrength(sighting, identity)
		if strength and strength > best then
			match, best, ambiguous = sighting, strength, false
		elseif strength == best and sighting ~= match then
			ambiguous = true
		end
	end
	if active then
		for _, sighting in pairs(alertedUnits) do Consider(sighting) end
	else
		local now = GetTime()
		for sighting, expires in pairs(soundCooldowns) do
			if expires <= now then soundCooldowns[sighting] = nil else Consider(sighting) end
		end
	end
	return match, best, ambiguous
end

local function CurrentSighting(identity, unit)
	local previous = alertedUnits[unit]
	local match, best, ambiguous = BestSighting(identity, true)
	-- Before breaking a tie between live first names, check whether a
	-- recent sound already identifies this opponent by GUID or full name.
	if (match or previous) and best < QUALIFIED_NAME and (identity.guid or identity.realm) then
		local recent, strength, tied = BestSighting(identity, false)
		if strength >= QUALIFIED_NAME then
			if tied then return nil, true end
			identity = {
				guid = identity.guid or recent.guid,
				name = identity.name or recent.name,
				realm = identity.realm or recent.realm,
			}
			match, best, ambiguous = BestSighting(identity, true)
		end
	end
	if ambiguous then
		if not previous or MatchStrength(previous, identity) ~= best then return nil, true end
		match = previous
	end
	if not match and previous and Compatible(previous, identity) then match = previous end
	return match
end

local function Observe(unit, sighting, identity)
	local complete = sighting.guid and sighting.name and sighting.realm
	sighting.guid = identity.guid or sighting.guid
	sighting.name = identity.name or sighting.name
	sighting.realm = identity.realm or sighting.realm
	alertedUnits[unit] = sighting
	if not complete and sighting.guid and sighting.name and sighting.realm then MergeSightings(sighting) end
end

local function CheckNameplate(unit)
	local settings = CUI.db.profile.killOnSight
	if not settings.active or not settings.enabled then
		alertedUnits[unit] = nil
		return
	end
	local opposing, player = CUI:IsOpposingPlayer(unit)
	if opposing == false or player == false then
		alertedUnits[unit] = nil
		return
	end
	if not opposing and not alertedUnits[unit] then return end

	local name, surname, restrictedSurname = GetUnitName(unit)
	local realm = surname and surname:lower()
	local guid
	if type(UnitGUID) == "function" then
		local ok, value = pcall(UnitGUID, unit)
		if ok then guid = ReadIdentity(value) end
	end
	local identity = { guid = guid, name = name and name:lower(), realm = realm }
	if not opposing then
		if not Compatible(alertedUnits[unit], identity) then alertedUnits[unit] = nil end
		return
	end
	local sighting, ambiguous = CurrentSighting(identity, unit)
	if sighting then
		Observe(unit, sighting, identity)
		return
	end
	alertedUnits[unit] = nil

	-- A partial name can contradict the previous occupant without being a
	-- complete name to match or display.
	if restrictedSurname then name = nil end
	if ambiguous or (not guid and not name) then return end
	local characterName = name and realm and (name .. " " .. surname) or name
	local entry = FindMatch(name, "character")
		or (realm and FindMatch(characterName, "character"))
		or FindMatch(GetUnitGuild(unit), "guild")
	if not entry then return end

	-- A conclusive read can also arrive after both views disappeared.
	if identity.guid and identity.name and identity.realm then MergeSightings(identity) end
	local recent, _, tied = BestSighting(identity, false)
	if tied then return end
	sighting = recent or identity
	Observe(unit, sighting, identity)
	local label = entry.type == "guild" and "Guild" or "Character"
	if settings.alert.chat and DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
		DEFAULT_CHAT_FRAME:AddMessage(BuildKillOnSightMessage(entry, label, false, characterName))
	end
	ShowKillOnSightAlert(entry, label, characterName)
	if not soundCooldowns[sighting] then PlayKillOnSightSound(sighting) end
end

RescanUnits = function()
	if not monitoring then return end
	if UnitExists then
		for index = 1, 40 do
			local unit = "nameplate" .. index
			if alertedUnits[unit] or UnitExists(unit) then CheckNameplate(unit) end
		end
	end
	CheckNameplate("target")
	CheckNameplate("focus")
	CheckNameplate("mouseover")
end

local function OnMonitorEvent(_, event, unit)
	if event == "PLAYER_GUILD_UPDATE" then
		RescanUnits()
	elseif event == "PLAYER_TARGET_CHANGED" then
		CheckNameplate("target")
	elseif event == "PLAYER_FOCUS_CHANGED" then
		CheckNameplate("focus")
	elseif event == "UPDATE_MOUSEOVER_UNIT" then
		CheckNameplate("mouseover")
	elseif not IsReadable(unit) then
		return
	elseif event == "NAME_PLATE_UNIT_ADDED" then
		CheckNameplate(unit)
	elseif event == "NAME_PLATE_UNIT_REMOVED" then
		alertedUnits[unit] = nil
	elseif event == "UNIT_NAME_UPDATE" and (unit == "target" or unit == "focus"
		or unit == "mouseover" or unit:match("^nameplate%d+$")) then
		CheckNameplate(unit)
	end
end

local function StopMonitoring()
	if not monitoring then return end
	monitoring = false
	monitor:UnregisterAllEvents()
	monitor:SetScript("OnEvent", nil)
	monitor:Hide()
	wipe(alertedUnits)
	wipe(soundCooldowns)
end

local function StartMonitoring()
	if monitoring then return end
	monitoring = true
	monitor = monitor or CreateFrame("Frame")
	monitor:SetScript("OnEvent", OnMonitorEvent)
	monitor:RegisterEvent("NAME_PLATE_UNIT_ADDED")
	monitor:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
	monitor:RegisterEvent("UNIT_NAME_UPDATE")
	monitor:RegisterEvent("PLAYER_GUILD_UPDATE")
	monitor:RegisterEvent("PLAYER_TARGET_CHANGED")
	monitor:RegisterEvent("PLAYER_FOCUS_CHANGED")
	monitor:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
	RescanUnits()
end

local DEATH_ACCENT = { 1, 0.43, 0.39 }
local DEATH_MUTED = { 0.66, 0.64, 0.62 }
local DEATH_ROW_HEIGHT = 24

local deathEvents, deathTimer
local deathAttackers, selectedAttacker, addedAfterDeath

local function Readable(value, kind)
	return not (issecretvalue and issecretvalue(value)) and type(value) == kind
end

local function InBattleground()
	local _, instanceType = IsInInstance()
	return instanceType == "pvp"
end

local function ClearDeathPrompt()
	if deathTimer then
		deathTimer:Cancel()
		deathTimer = nil
	end
	deathAttackers, selectedAttacker, addedAfterDeath = nil, nil, nil
	if deathPrompt then
		deathPrompt.reason:ClearFocus()
		deathPrompt.reason:SetText("")
		for _, button in ipairs(deathPrompt.buttons) do
			button:SetScript("OnClick", nil)
		end
		deathPrompt:Hide()
	end
end

local function GetDeathAttackerGuild(guid)
	if type(UnitTokenFromGUID) ~= "function" then return end
	local ok, unit = pcall(UnitTokenFromGUID, guid)
	if not ok or not IsReadable(unit) or unit == "" then return end
	local guild = GetUnitGuild(unit)
	if IsReadable(guild) and guild ~= "" then return guild end
end

local function GetDeathAttackers()
	local ok, events = pcall(C_DeathRecap.GetRecapEvents)
	local attackers, seen = {}, {}
	if not ok or not Readable(events, "table") then return attackers end

	for _, event in ipairs(events) do
		if Readable(event, "table") then
			local guid, name, amount = event.sourceGUID, event.sourceName, event.amount
			if IsReadable(guid) and guid:match("^Player%-") and IsReadable(name) and name ~= ""
				and Readable(amount, "number") and amount > 0 then
				local attacker = seen[guid]
				if not attacker then
					attacker = {
						name = name, reason = "",
						guild = GetDeathAttackerGuild(guid),
						classColor = GetClassColorHex(UnitClassFromGUID, guid),
					}
					seen[guid] = attacker
					attackers[#attackers + 1] = attacker
				end
				local overkill = event.overkill
				if Readable(overkill, "number") and overkill > 0 then attacker.killer = true end
			end
		end
	end
	table.sort(attackers, function(a, b)
		if a.killer ~= b.killer then return a.killer == true end
		return a.name < b.name
	end)
	return attackers
end

local function DeathAttackerName(attacker)
	local name = PlainText(attacker.name)
	return attacker.classColor and CUI:ColorText("ff" .. attacker.classColor, name) or name
end

RefreshDeathActions = function()
	if not selectedAttacker then return end
	local prompt = deathPrompt
	local attacker = selectedAttacker
	prompt.identity:SetText(DeathAttackerName(attacker) .. (attacker.guild and (" · " .. PlainText(attacker.guild)) or ""))
	prompt.killer:SetShown(attacker.killer == true)
	prompt.identity:SetPoint("BOTTOMRIGHT", prompt, "BOTTOMRIGHT", attacker.killer and -101 or -14, 76)
	for kind, button in pairs(prompt.actions) do
		local name = kind == "guild" and attacker.guild or (kind == "character" and attacker.name)
		local listed = name and FindMatch(name, kind)
		button:SetShown(not not name)
		button:SetEnabled(not listed)
		button:SetAlpha(listed and 0.65 or 1)
		local label = kind == "guild" and "Guild" or "Character"
		button.text:SetText(listed and (label .. " already listed") or ("Add " .. kind))
	end
	for index, button in ipairs(prompt.buttons) do
		button.marker:SetShown(deathAttackers[index] == attacker)
	end
	prompt.dismiss.text:SetText(addedAfterDeath and "Done" or "Clean kill")
end

local function CreateDeathPrompt()
	local prompt = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
	prompt:SetFrameStrata("DIALOG")
	prompt:SetWidth(470)
	prompt:SetClampedToScreen(true)
	prompt:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
	prompt:SetBackdropColor(0.075, 0.072, 0.071, 0.98)
	prompt:SetBackdropBorderColor(0.35, 0.28, 0.23, 1)
	local grain = prompt:CreateTexture(nil, "ARTWORK")
	grain:SetPoint("TOPLEFT", 1, -1)
	grain:SetPoint("BOTTOMRIGHT", -1, 1)
	grain:SetTexture("Interface\\AddOns\\ChanUI\\media\\texture\\options-grain.tga")
	grain:SetVertexColor(0.95, 0.87, 0.80, 0.5)
	prompt:Hide()

	local title = UI.Font(prompt, 16, DEATH_ACCENT)
	title:SetPoint("TOPLEFT", 14, -12)
	title:SetText("Add to Kill on Sight")
	local scroll = CreateFrame("ScrollFrame", nil, prompt, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", 14, -38)
	scroll:SetWidth(416)
	local rows = CreateFrame("Frame", nil, scroll)
	rows:SetWidth(416)
	scroll:SetScrollChild(rows)
	prompt.scroll, prompt.rows, prompt.buttons = scroll, rows, {}

	local identity = UI.Font(prompt, 15)
	identity:SetPoint("BOTTOMLEFT", 14, 76)
	identity:SetJustifyH("LEFT")
	identity:SetWordWrap(false)
	prompt.identity = identity

	local killer = UI.Font(prompt, 12, DEATH_ACCENT)
	killer:SetPoint("BOTTOMRIGHT", -14, 76)
	killer:SetText("Killing blow")
	prompt.killer = killer

	local label = UI.Font(prompt, 12, DEATH_MUTED)
	label:SetPoint("BOTTOMLEFT", 14, 51)
	label:SetText("Reason (optional)")
	local reason = UI.CreateTextInput(prompt, true)
	reason:SetPoint("LEFT", label, "RIGHT", 12, 0)
	reason:SetPoint("RIGHT", -14, 0)
	reason:SetHeight(26)
	reason:SetBackdropColor(0.10, 0.095, 0.09, 1)
	reason:SetBackdropBorderColor(0.35, 0.28, 0.23, 1)
	reason:SetScript("OnEscapePressed", reason.ClearFocus)
	reason:SetScript("OnEnterPressed", reason.ClearFocus)
	reason:SetScript("OnTextChanged", function(self, userInput)
		if userInput and selectedAttacker then selectedAttacker.reason = self:GetText() end
	end)
	prompt.reason = reason

	prompt.actions = {}
	for index, kind in ipairs({ "character", "guild" }) do
		local button = UI.MakeButton(prompt, "", 156, 26, function()
			local attacker = selectedAttacker
			if not attacker or not UnitIsDeadOrGhost("player") then return end
			local name = kind == "character" and attacker.name or attacker.guild
			if name and not FindMatch(name, kind) and CUI:AddKillOnSightEntry(name, kind, attacker.reason) then
				addedAfterDeath = true
				prompt.dismiss.text:SetText("Done")
			end
		end, kind == "character" and "primary" or nil)
		button:SetPoint("BOTTOMLEFT", 14 + (index - 1) * 164, 12)
		prompt.actions[kind] = button
	end
	local dismiss = UI.MakeButton(prompt, "Clean kill", 100, 26, ClearDeathPrompt)
	dismiss:SetPoint("BOTTOMRIGHT", -14, 12)
	prompt.dismiss = dismiss
	return prompt
end

local function PositionDeathPrompt()
	local release = not UnitIsGhost("player") and StaticPopup_FindVisible and StaticPopup_FindVisible("DEATH")
	deathPrompt:ClearAllPoints()
	if release then
		deathPrompt:SetPoint("TOP", release, "BOTTOM", 0, -12)
	else
		deathPrompt:SetPoint("TOP", UIParent, "TOP", 0, -140)
	end
end

local function CreateDeathAttackerRow(parent, index)
	local button = CreateFrame("Button", nil, parent)
	button:SetPoint("TOPLEFT", 0, -(index - 1) * DEATH_ROW_HEIGHT)
	button:SetPoint("TOPRIGHT", 0, -(index - 1) * DEATH_ROW_HEIGHT)
	button:SetHeight(DEATH_ROW_HEIGHT)
	button.bg = UI.Fill(button, { 0, 0, 0, 1 })
	UI.SetRowColor(button, index)
	button:SetHighlightTexture("Interface/Buttons/WHITE8X8")
	button:GetHighlightTexture():SetVertexColor(1, 0.43, 0.39, 0.12)

	local marker = button:CreateTexture(nil, "ARTWORK")
	marker:SetPoint("TOPLEFT")
	marker:SetPoint("BOTTOMLEFT")
	marker:SetWidth(3)
	marker:SetColorTexture(unpack(DEATH_ACCENT))
	button.marker = marker

	local name = UI.Font(button, 13)
	name:SetPoint("LEFT", 12, 0)
	name:SetJustifyH("LEFT")
	name:SetWordWrap(false)
	button.nameLabel = name

	local killer = UI.Font(button, 12, DEATH_ACCENT)
	killer:SetPoint("RIGHT", -10, 0)
	killer:SetText("Killing blow")
	button.killer = killer
	return button
end

local function ShowDeathPrompt()
	deathPrompt = deathPrompt or CreateDeathPrompt()
	local multiple = #deathAttackers > 1
	local listHeight = multiple and math.min(#deathAttackers, 4.5) * DEATH_ROW_HEIGHT or 0
	deathPrompt:SetHeight(138 + listHeight)
	deathPrompt.scroll:SetShown(multiple)
	deathPrompt.scroll:SetHeight(math.max(1, listHeight))
	deathPrompt.rows:SetHeight(#deathAttackers * DEATH_ROW_HEIGHT)
	deathPrompt.scroll:EnableMouseWheel(#deathAttackers >= 5)
	for index = 1, math.max(#deathPrompt.buttons, #deathAttackers) do
		local button = deathPrompt.buttons[index]
		local attacker = multiple and deathAttackers[index]
		if attacker then
			if not button then
				button = CreateDeathAttackerRow(deathPrompt.rows, index)
				deathPrompt.buttons[index] = button
			end
			button.nameLabel:SetText(DeathAttackerName(attacker))
			button.nameLabel:SetPoint("RIGHT", button, "RIGHT", attacker.killer and -97 or -10, 0)
			button.killer:SetShown(attacker.killer == true)
			button:SetScript("OnClick", function()
				selectedAttacker = attacker
				deathPrompt.reason:SetText(attacker.reason)
				RefreshDeathActions()
			end)
			button:Show()
		elseif button then
			button:SetScript("OnClick", nil)
			button:Hide()
		end
	end
	local scrollBar = deathPrompt.scroll.ScrollBar
	if scrollBar then scrollBar:SetShown(#deathAttackers >= 5) end
	deathPrompt.scroll:SetVerticalScroll(0)
	selectedAttacker = deathAttackers[1]
	RefreshDeathActions()
	PositionDeathPrompt()
	deathPrompt:Show()
end

local function OnDeathEvent(_, event)
	if event == "PLAYER_DEAD" then
		ClearDeathPrompt()
		if InBattleground() then return end
		deathTimer = C_Timer.NewTimer(0, function()
			deathTimer = nil
			if not UnitIsDeadOrGhost("player") or InBattleground() then return end
			deathAttackers = GetDeathAttackers()
			if #deathAttackers > 0 then ShowDeathPrompt() end
		end)
	elseif not UnitIsDeadOrGhost("player") or InBattleground() then
		ClearDeathPrompt()
	elseif selectedAttacker then
		PositionDeathPrompt()
	end
end

local watchingDeaths = false

local function WatchDeaths(enabled)
	if enabled == watchingDeaths then return end
	watchingDeaths = enabled
	if not enabled then
		deathEvents:UnregisterAllEvents()
		deathEvents:SetScript("OnEvent", nil)
		deathEvents:Hide()
		ClearDeathPrompt()
		return
	end
	deathEvents = deathEvents or CreateFrame("Frame")
	deathEvents:SetScript("OnEvent", OnDeathEvent)
	deathEvents:RegisterEvent("PLAYER_DEAD")
	deathEvents:RegisterEvent("PLAYER_ALIVE")
	deathEvents:RegisterEvent("PLAYER_UNGHOST")
	deathEvents:RegisterEvent("PLAYER_ENTERING_WORLD")
end

function CUI:UpdateKillOnSight(applyingProfile)
	local settings = self.db.profile.killOnSight
	local nearby = settings.active and settings.enabled
	local deaths = settings.active and settings.deathPrompt and C_DeathRecap and type(C_DeathRecap.GetRecapEvents) == "function"

	if applyingProfile then killList = nil end
	if applyingProfile or not deaths then WatchDeaths(false) end
	if applyingProfile or not nearby then
		StopMonitoring()
		CancelLiveAlert()
	end
	self:UpdateKillOnSightAlert()

	UpdateKillOnSightMenu(settings.active)
	-- An initial scan needs contributions for the current Profile and guild.
	self:UpdateKillOnSightGuildSync(applyingProfile)
	if nearby then StartMonitoring() end
	if deaths then WatchDeaths(true) end
end
