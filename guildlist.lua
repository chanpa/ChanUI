local CUI = CUI
local QT = LibStub("LibQTip-2.0")

-- constants
--local POPUP_SET_NOTE_NAME = "CHANUI_SET_GUILD_NOTE"
local GUILDLIST_TT_NAME = "ChanUIGuildlistFrame"
local ROOT_FRAME_NAME = "ChanUIGuildiesRootFrame"

-- locals we will use
local guildiesRoot, guildiesFontString, guildiesOnline, guildiesTable, guildiesList, updateTicker
local ShowGuildlist

local GUILD_SORT_FIELDS = {
	level = "level",
	name = "name",
	zone = "zone",
	realm = "realm",
	rank = "rankIndex",
}

local function IsWowForever()
	return WOW_PROJECT_ID == 18
end

local function GetGuildSorting()
	local sorting = CUI.db.profile.socials.guildlist.sorting
	if not IsWowForever() then
		return sorting
	end
	for index = #sorting, 1, -1 do
		local sort = sorting[index]
		if sort.column == "realm" then
			table.remove(sorting, index)
		end
	end
	return sorting
end

local function EnsureSortArrowReleaseHook(cell)
	if cell.SortArrowReleaseHooked then return end
	local onRelease = cell.OnRelease
	cell.OnRelease = function(self, ...)
		if onRelease then onRelease(self, ...) end
		if self.SortArrowTexture then
			self.SortArrowTexture:Hide()
			self.SortArrowTexture:ClearAllPoints()
		end
		self:SetRightPadding(0)
		self:SetMinWidth(nil)
	end
	cell.SortArrowReleaseHooked = true
end

local function SetSortIndicator(cell, priority, direction)
	EnsureSortArrowReleaseHook(cell)
	if cell.SortArrowTexture then
		cell.SortArrowTexture:Hide()
	end
	local label = cell:GetText():gsub("%s+%[%d+%]$", "")
	if not priority then
		cell:SetRightPadding(0)
		cell:SetMinWidth(nil)
		cell:SetText(label)
		cell:OnContentChanged()
		return
	end
	cell:SetText(label .. " [" .. priority .. "]")
	cell:SetRightPadding(cell:GetJustifyH() == "RIGHT" and 12 or 0)
	local textWidth = cell.FontString:GetStringWidth()
	cell:SetMinWidth(textWidth + 14)
	cell:OnContentChanged()
	local arrow = cell.SortArrowTexture
	if not arrow then
		arrow = cell:CreateTexture(nil, "OVERLAY")
		cell.SortArrowTexture = arrow
		arrow:SetTexture("Interface\\Buttons\\UI-SortArrow")
		arrow:SetSize(9, 8)
	end
	arrow:ClearAllPoints()
	local justification = cell:GetJustifyH()
	if justification == "LEFT" then
		arrow:SetPoint("LEFT", cell, "LEFT", cell:GetLeftPadding() + textWidth, direction == "asc" and 1 or -1)
	elseif justification == "RIGHT" then
		arrow:SetPoint("LEFT", cell, "RIGHT", -cell:GetRightPadding(), direction == "asc" and 1 or -1)
	else
		arrow:SetPoint("LEFT", cell, "CENTER", textWidth / 2, direction == "asc" and 1 or -1)
	end
	if direction == "asc" then
		arrow:SetTexCoord(0, 0.5625, 1, 0)
	else
		arrow:SetTexCoord(0, 0.5625, 0, 1)
	end
	arrow:Show()
end

local function CompareSortValues(a, b, direction)
	local aMissing = a == nil or a == ""
	local bMissing = b == nil or b == ""
	if aMissing ~= bMissing then
		return not aMissing
	elseif aMissing then
		return nil
	end

	if type(a) == "string" and type(b) == "string" then
		a, b = string.lower(a), string.lower(b)
	end
	if a == b then
		return nil
	end
	if direction == "desc" then
		return a > b
	end
	return a < b
end

local function GetSortPriority(sorting, column)
	for index, sort in ipairs(sorting) do
		if sort.column == column then
			return index, sort.direction
		end
	end
end

local function CycleGuildSort(column)
	local sorting = CUI.db.profile.socials.guildlist.sorting
	local index, direction = GetSortPriority(sorting, column)
	if index then
		if direction == "asc" then
			sorting[index].direction = "desc"
		else
			table.remove(sorting, index)
		end
	else
		table.insert(sorting, { column = column, direction = "asc" })
	end
	ShowGuildlist()
end

local function AddGuildSortIndicators(headerRow, columns)
	local sorting = GetGuildSorting()
	for columnIndex, column in pairs(columns) do
		local priority, direction = GetSortPriority(sorting, column)
		SetSortIndicator(headerRow:GetCell(columnIndex), priority, direction)
	end
	headerRow:SetScript("OnMouseDown", function(_, _, button)
		if button ~= "LeftButton" then
			return
		end
		local cursorX = GetCursorPosition() / headerRow:GetEffectiveScale()
		for columnIndex, column in pairs(columns) do
			local cell = headerRow:GetCell(columnIndex)
			if cursorX >= cell:GetLeft() and cursorX <= cell:GetRight() then
				CycleGuildSort(column)
				return
			end
		end
	end)
end

local function GetFaction(guid)
	if not guid then
		return
	end
	local raceID = C_PlayerInfo.GetRace({ guid = guid })
	if not raceID then
		return ""
	end
	local faction = C_CreatureInfo.GetFactionInfo(raceID)
	if not faction then
		return ""
	end
	return faction.name
end

local function ParseGuildMemberName(fullName)
	if IsWowForever() then
		return fullName, nil
	end
	local characterName, realmName = fullName:match("^([^-]+)%-([^-]+)")
	return characterName or fullName, realmName
end

local function DumpDebugValue(value)
	if not DevTools_Dump then
		if C_AddOns and C_AddOns.LoadAddOn then
			C_AddOns.LoadAddOn("Blizzard_DebugTools")
		elseif LoadAddOn then
			LoadAddOn("Blizzard_DebugTools")
		end
	end
	if DevTools_Dump then
		DevTools_Dump(value)
		return
	end

	local function formatValue(item, depth, seen)
		if type(item) ~= "table" then
			return tostring(item)
		end
		if seen[item] then
			return "<recursive table>"
		end
		seen[item] = true
		local parts = {}
		for key, child in pairs(item) do
			table.insert(parts, string.rep("  ", depth + 1) .. tostring(key) .. " = " .. formatValue(child, depth + 1, seen))
		end
		seen[item] = nil
		return "{\n" .. table.concat(parts, "\n") .. "\n" .. string.rep("  ", depth) .. "}"
	end
	CUI:Print(formatValue(value, 0, {}))
end

local function ClickOnGuildie(button, guildie, guildIndex)
	local fullName = IsWowForever() and guildie.name or (guildie.name .. "-" .. (guildie.realm or ""))
	if IsControlKeyDown() then
		if button == "LeftButton" then
			C_PartyInfo.InviteUnit(fullName)
		elseif button == "RightButton" then
			local pck = function(...)
				return { n = select("#", ...), ... }
			end
			CUI:Print("--- Guildie entry ---")
			DumpDebugValue(guildie)
			CUI:Print("--- GetGuildRosterInfo ---")
			DumpDebugValue(pck(GetGuildRosterInfo(guildIndex)))
		end
	else
		if button == "LeftButton" then
			if not IsWowForever() then
				fullName = guildie.name .. "-" .. gsub(guildie.realm or "", " ", "")
			end
			ChatFrame_SendTell(fullName)
		--elseif button == "RightButton" then
		--	local dialog = StaticPopup_Show(POPUP_SET_NOTE_NAME)
		--	if dialog then
		--		guildiesList:Hide()
		--		dialog.data = guildie.guid
		--	end
		end
	end
end

ShowGuildlist = function()
	if guildiesOnline <= 0 then
		CUI:SetGuildiesText(CUI:CreateSocialOnlineString("Guild", 0))
		return
	end

	local cols = 7
	guildiesList =
		QT:AcquireTooltip(GUILDLIST_TT_NAME, cols, "CENTER", "LEFT", "LEFT", "CENTER", "LEFT", "LEFT", "LEFT")
	guildiesList:SmartAnchorTo(guildiesRoot):SetAutoHideDelay(0.05, guildiesRoot):Clear()

	CUI:UpdateFrameLook(
		guildiesList,
		CUI.db.profile.socials.guildlist.list.border.name,
		CUI.db.profile.socials.guildlist.list.border.size,
		CUI.db.profile.socials.guildlist.list.border.inset,
		CUI.db.profile.socials.guildlist.list.border.color,
		CUI.db.profile.socials.guildlist.list.backdrop.color,
		CUI.db.profile.socials.guildlist.list.backdrop.texture
	)

	guildiesList:SetDefaultHeadingFont(CUI.headerGuildiesFont)
	guildiesList:SetDefaultFont(CUI.normalGuildiesFont)
	guildiesList:AddRow(" ")
	guildiesList:AddRow(" ")

	CUI:CreateHelpRow(guildiesList, "Left-Click to whisper", cols, CUI.headerGuildiesFont)
	CUI:CreateHelpRow(guildiesList, "Ctrl-Left-Click to invite", cols, CUI.headerGuildiesFont)
	--CUI:CreateHelpRow(guildiesList, "Right-Click to set note", cols, CUI.headerGuildiesFont)
	CUI:CreateHelpRow(guildiesList, "Ctrl-Right-Click to dump info", cols, CUI.headerGuildiesFont)

	guildiesList:AddRow(" ")
	guildiesList:AddRow(" ")

	local headers = { "", "Lvl", "Name", "Zone", "Realm", "Note", "Rank" }
	local headerColumns = {
		[2] = "level",
		[3] = "name",
		[4] = "zone",
		[5] = "realm",
		[7] = "rank",
	}
	if IsWowForever() then
		headers[5] = ""
		headerColumns[5] = nil
	end
	local headerRow = guildiesList:AddHeadingRow(unpack(headers))
	AddGuildSortIndicators(headerRow, headerColumns)
	guildiesList:AddSeparator()

	-- guildies
	local guildieRows = {}
	for guildIndex, guildie in pairs(guildiesTable) do
		table.insert(guildieRows, { guildIndex = guildIndex, guildie = guildie })
	end
	local sorting = GetGuildSorting()
	table.sort(guildieRows, function(a, b)
		for _, sort in ipairs(sorting) do
			local field = GUILD_SORT_FIELDS[sort.column]
			local result = CompareSortValues(a.guildie[field], b.guildie[field], sort.direction)
			if result ~= nil then
				return result
			end
		end
		return a.guildIndex < b.guildIndex
	end)
	for _, rowData in ipairs(guildieRows) do
		local guildIndex, guildie = rowData.guildIndex, rowData.guildie
		guildiesList
			:AddRow(
				CUI:CreateSocialStatusString(guildie.isAFK, guildie.isDND, guildie.isMobile),
				CUI:CreateSocialLevelString(guildie.level),
				CUI:CreateSocialNameString(guildie.class, guildie.name),
				guildie.zone,
				IsWowForever() and "" or CUI:CreateSocialRealmString(guildie.faction, guildie.realm),
				guildie.note,
				guildie.rank
			)
			:SetScript("OnMouseDown", function(_, _, button)
				ClickOnGuildie(button, guildie, guildIndex)
			end)
	end

	-- finished
	local percOfScreenAllowed = 0.5
	guildiesList:SetMaxHeight(GetScreenHeight() * percOfScreenAllowed)
	guildiesList:UpdateLayout()
	CUI:StyleSlider(guildiesList)

	guildiesList:Show()
end

local function CreateGuildiesRoot()
	guildiesRoot = CUI:CreateSocialRoot(
		ROOT_FRAME_NAME,
		CUI.db.profile.socials.guildlist.header,
		ShowGuildlist,
		function()
			guildiesList:Hide()
			CUI:OpenOptions()
		end
	)
end

function CreateGuildiesOnlineFontString()
	if not guildiesRoot then
		CreateGuildiesRoot()
	end

	guildiesFontString = guildiesRoot.ChanUIHeaderText
	if not guildiesFontString then
		guildiesFontString = guildiesRoot:CreateFontString(nil, "OVERLAY")
		guildiesRoot.ChanUIHeaderText = guildiesFontString
	end
	CUI:SetGuildiesFont()
	CUI:SetGuildiesRootPosition()
end

local function CreateGuildiesTable()
	guildiesTable = {}
	guildiesOnline = 0
	for i = 1, GetNumGuildMembers() do
		local name, rank, rankIndex, level, _, zone, note, officerNote, connected, memberstatus, className, _, _, isMobile, _, _, guid =
			GetGuildRosterInfo(i)
		if name and (connected or isMobile) then
			local characterName, realm = ParseGuildMemberName(name)
			guildiesTable[i] = {
				isAFK = memberstatus == 1,
				isDND = memberstatus == 2,
				isMobile = isMobile,
				name = characterName,
				realm = realm,
				rank = rank,
				level = level,
				zone = zone,
				note = note,
				officerNote = officerNote,
				online = connected,
				class = className,
				rankIndex = rankIndex,
				faction = GetFaction(guid),
				guid = guid
			}
			guildiesOnline = guildiesOnline + 1
		end
	end
end

local function UpdateGuildiesRootText()
	CreateGuildiesTable()
	CUI:SetGuildiesText(CUI:CreateSocialOnlineString("Guild", guildiesOnline))
end

local function CreateGuildlist()
	CreateGuildiesTable()
	CreateGuildiesRoot()
	CreateGuildiesOnlineFontString()
	UpdateGuildiesRootText()
	guildiesRoot:Show()
	guildiesFontString:Show()
end

function CUI:SetGuildiesFont()
	self:SetFont(
		guildiesFontString,
		self.db.profile.socials.guildlist.header.font.name,
		self.db.profile.socials.guildlist.header.font.size,
		self.db.profile.socials.guildlist.header.font.outline,
		"Guildie"
	)
end

function CUI:SetGuildiesText(message)
	if not message then
		message = guildiesFontString:GetText()
	end
	self:UpdateSocialRootText(guildiesFontString, message, self.db.profile.socials.guildlist.header)
end

function CUI:SetGuildiesRootStyle()
	CUI:UpdateSocialRootStyle(guildiesRoot, CUI.db.profile.socials.guildlist.header)
end

function CUI:SetGuildiesRootPosition()
	CUI:UpdateSocialRootPosition(guildiesFontString, CUI.db.profile.socials.guildlist.header.positioning)
end

function CUI:UpdateGuildlist()
	self:SetGuildiesFont()
	self:SetGuildiesText()
	self:SetGuildiesRootStyle()
	self:SetGuildiesRootPosition()
end

function CUI:RefreshGuildlistAppearance()
	if not guildiesRoot then return end
	if guildiesList then
		guildiesList:Hide()
		guildiesList:Release()
		guildiesList = nil
	end
	self:SetGuildlistFont()
	self:UpdateGuildlist()
end

function CUI:DisableGuildlist()
	if guildiesList then
		guildiesList:Hide()
		guildiesList:Release()
		guildiesList = nil
	end
	if guildiesRoot then
		guildiesRoot:Hide()
		guildiesRoot:SetScript("OnEnter", nil)
		guildiesRoot:SetScript("OnMouseDown", nil)
		guildiesRoot = nil
	end
	if guildiesFontString then
		guildiesFontString:Hide()
		guildiesFontString = nil
	end
	guildiesOnline = 0
	guildiesTable = nil
	CUI.normalGuildiesFont = nil
	CUI.headerGuildiesFont = nil
	CUI.headlineGuildiesFont = nil
	if updateTicker then
		updateTicker:Cancel()
		updateTicker = nil
	end
	self:UnregisterEvent("GUILD_ROSTER_UPDATE")
	self:UnregisterEvent("PLAYER_GUILD_UPDATE")
end

function CUI:SetGuildlistFont()
	CUI.normalGuildiesFont, CUI.headerGuildiesFont, CUI.headlineGuildiesFont = CUI:CreateSocialListFonts(
		"ChanUIGuildies",
		CUI.db.profile.socials.guildlist.list.font
	)
end

function CUI:EnableGuildlist()
	if not self.db.profile.socials.enableGuildlist then
		self:DisableGuildlist()
		return
	end
	if guildiesRoot then return end

	C_GuildInfo.GuildRoster()
	self:RegisterEvent("GUILD_ROSTER_UPDATE", UpdateGuildiesRootText)
	self:RegisterEvent("PLAYER_GUILD_UPDATE", UpdateGuildiesRootText)
	-- disabled by blizz, thx
	--self:CreatePopupDialog(POPUP_SET_NOTE_NAME, "Note", "Accept", "Cancel")
	self:SetGuildlistFont()

	CreateGuildlist()
	updateTicker = C_Timer.NewTicker(12, function()
		C_GuildInfo.GuildRoster()
	end)
end
