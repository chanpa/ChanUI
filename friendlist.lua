local CUI = CUI
local QT = LibStub:GetLibrary("LibQTip-2.0")

-- constants
local POPUP_SET_NOTE_NAME = "CHANUI_SET_FRIEND_NOTE"
local FRIENDLIST_TT_NAME = "ChanUIFriendListFrame"
local ROOT_FRAME_NAME = "ChanUIFriendsRootFrame"
local CLIENT_TRANSLATIONS = {
	wow_retail = "The War Within",
	wow_forever = "WoW: Forever",
	wow_classic_mop = "Mists of Pandaria Classic",
	wow_classic_anniversary = "WoW Classic Anniversary",
	wow_classic_anniversary_tbc = "WoW Classic Anniversary TBC",
	wow_unknown = "Unknown WoW version",
	Fen = "Diablo IV",
	OSI = "Diablo II: Resurrected",
	WTCG = "Hearthstone",
	S2 = "StarCraft II",
	Pro = "Overwatch II",
	App = "Battle.net",
	BSAp = "Mobile",
}
local CLIENT_ORDER = {
	"wow_retail",
	"wow_forever",
	"wow_classic_mop",
	"wow_classic_anniversary",
	"wow_classic_anniversary_tbc",
	"wow_unknown",
	"Fen",
	"OSI",
	"WTCG",
	"S2",
	"Pro",
	"App",
	"BSAp",
}

local friendsRoot, friendsFontString, friendsTable, friendsOnline, friendsList
local ShowFriendlist

local FRIEND_SORT_FIELDS = {
	wow = { id = "accountName", level = "characterLevel", name = "characterName", zone = "characterZone", realm = "realmName" },
	other = { id = "accountName", activity = "richPresence", note = "note" },
}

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

local function GetFriendSortValue(friend, column, fields)
	return friend[fields[column]]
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

local function CycleFriendSort(client, column)
	local sorting = CUI.db.profile.socials.friendlist.sorting
	sorting[client] = sorting[client] or {}
	local sectionSort = sorting[client]
	local index, direction = GetSortPriority(sectionSort, column)
	if index then
		if direction == "asc" then
			sectionSort[index].direction = "desc"
		else
			table.remove(sectionSort, index)
		end
	else
		table.insert(sectionSort, { column = column, direction = "asc" })
	end
	ShowFriendlist()
end

local function AddFriendSortIndicators(headerRow, client, headerColumns)
	local sorting = CUI.db.profile.socials.friendlist.sorting[client] or {}
	for columnIndex, column in pairs(headerColumns) do
		if column then
		local priority, direction = GetSortPriority(sorting, column)
			SetSortIndicator(headerRow:GetCell(columnIndex), priority, direction)
		end
	end
	headerRow:SetScript("OnMouseDown", function(_, _, button)
		if button ~= "LeftButton" then
			return
		end
		local cursorX = GetCursorPosition() / headerRow:GetEffectiveScale()
		for columnIndex, column in pairs(headerColumns) do
			if column then
				local cell = headerRow:GetCell(columnIndex)
				if cursorX >= cell:GetLeft() and cursorX <= cell:GetRight() then
					CycleFriendSort(client, column)
					return
				end
			end
		end
	end)
end

local function GetWowForeverRuleset(richPresence)
	local presence = " " .. string.lower(richPresence or ""):gsub("[^%w]+", " ") .. " "
	if presence:find(" rppvp ", 1, true) or presence:find(" rp pvp ", 1, true) then
		return "RPPvP"
	elseif presence:find(" pvp ", 1, true) then
		return "PvP"
	elseif presence:find(" pve ", 1, true) or presence:find(" normal ", 1, true) then
		return "PvE"
	elseif presence:find(" rp ", 1, true) then
		return "RP"
	end
end

local function GetRealmName(client, gameAccountInfo)
	if client == "wow_forever" then
		return GetWowForeverRuleset(gameAccountInfo.richPresence)
	end

	local realmName = gameAccountInfo.realmDisplayName
	if not realmName or realmName == "" then
		realmName = gameAccountInfo.realmName
	end
	if realmName and realmName ~= "" then
		return realmName
	end

	return CUI:GetRealmName(gameAccountInfo, "en_GB")
end

local function GetWowFriendZone(gameAccountInfo)
	if gameAccountInfo.areaName and gameAccountInfo.areaName ~= "" then
		return gameAccountInfo.areaName
	end
	local presenceZone = gameAccountInfo.richPresence and gameAccountInfo.richPresence:match("^(.-)%s+%-%s+.-$")
	if presenceZone and presenceZone ~= "" then
		return presenceZone
	end
	return gameAccountInfo.zoneName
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

local function ClickOnFriend(button, friend)
	if IsControlKeyDown() then
		if button == "LeftButton" then
			if not friend.characterName or not friend.realmName then
				return
			end
			if friend.client == "wow_forever" then
				C_PartyInfo.InviteUnit(friend.characterName)
			else
				C_PartyInfo.InviteUnit(friend.characterName .. "-" .. friend.realmName)
			end
		elseif button == "RightButton" then
			local pack = function(...)
				return { n = select("#", ...), ... }
			end
			local accountInfo = pack(C_BattleNet.GetFriendAccountInfo(friend.bnetIndex))
			CUI:Print("--- Friend entry ---")
			DumpDebugValue(friend)
			CUI:Print("--- GetFriendAccountInfo ---")
			DumpDebugValue(accountInfo)
		end
	else
		if button == "LeftButton" then
			ChatFrameUtil.SendBNetTell(friend.accountName)
		elseif button == "RightButton" then
			local dialog = StaticPopup_Show(POPUP_SET_NOTE_NAME)
			if dialog then
				friendsList:Hide()
				dialog.data = friend.bnetAccountID
			end
		end
	end
end

ShowFriendlist = function()
	if friendsOnline <= 0 then
		CUI:SetFriendText(CUI:CreateSocialOnlineString("Friends", 0))
		return
	end

	local cols = 8
	friendsList =
		QT:AcquireTooltip(FRIENDLIST_TT_NAME, cols, "LEFT", "LEFT", "LEFT", "LEFT", "LEFT", "CENTER", "CENTER", "LEFT")
	friendsList:SmartAnchorTo(friendsRoot):SetAutoHideDelay(0.05, friendsRoot):Clear()

	CUI:UpdateFrameLook(
		friendsList,
		CUI.db.profile.socials.friendlist.list.border.name,
		CUI.db.profile.socials.friendlist.list.border.size,
		CUI.db.profile.socials.friendlist.list.border.inset,
		CUI.db.profile.socials.friendlist.list.border.color,
		CUI.db.profile.socials.friendlist.list.backdrop.color,
		CUI.db.profile.socials.friendlist.list.backdrop.texture
	)

	friendsList:SetDefaultHeadingFont(CUI.headerFriendsFont)
	friendsList:SetDefaultFont(CUI.normalFriendsFont)
	friendsList:AddRow(" ")
	friendsList:AddRow(" ")

	CUI:CreateHelpRow(friendsList, "Left-Click to whisper", cols, CUI.headerFriendsFont)
	CUI:CreateHelpRow(friendsList, "Ctrl-Left-Click to invite", cols, CUI.headerFriendsFont)
	CUI:CreateHelpRow(friendsList, "Right-Click to set note", cols, CUI.headerFriendsFont)
	CUI:CreateHelpRow(friendsList, "Ctrl-Right-Click to dump info", cols, CUI.headerFriendsFont)

	for _, client in pairs(CLIENT_ORDER) do
		local friends = friendsTable[client]
		if friends then
			friendsList:AddRow(" ")
			friendsList:AddRow(" ")

			-- Game title
			friendsList
				:AddRow()
				:GetCell(1)
				:SetColSpan(cols)
				:SetFontObject(CUI.headlineFriendsFont)
				:SetJustifyH("LEFT")
				:SetText(CLIENT_TRANSLATIONS[client])
			friendsList:AddSeparator()

			-- Column headers
			local headers, headerColumns
			if client:find("^wow") then
				headers = { "", "Real ID", "Lvl", "", "Name", "Zone", "Realm", "Note" }
				headerColumns = { [2] = "id", [3] = "level", [5] = "name", [6] = "zone", [7] = "realm" }
			else
				headers = { "", "Real ID", "", "", "", "Activity", "", "Note" }
				headerColumns = { [2] = "id", [6] = "activity", [8] = "note" }
			end
			local headerRow = friendsList:AddHeadingRow(unpack(headers))
			AddFriendSortIndicators(headerRow, client, headerColumns)

			-- Friend info
			local fields = client:find("^wow") and FRIEND_SORT_FIELDS.wow or FRIEND_SORT_FIELDS.other
			local sectionSort = CUI.db.profile.socials.friendlist.sorting[client] or {}
			local friendRows = {}
			for sourceIndex, friend in pairs(friends) do
				table.insert(friendRows, { sourceIndex = sourceIndex, friend = friend })
			end
			table.sort(friendRows, function(a, b)
				for _, sort in ipairs(sectionSort) do
					local result = CompareSortValues(
						GetFriendSortValue(a.friend, sort.column, fields),
						GetFriendSortValue(b.friend, sort.column, fields),
						sort.direction
					)
					if result ~= nil then
						return result
					end
				end
				return a.sourceIndex < b.sourceIndex
			end)
			for _, rowData in ipairs(friendRows) do
				local friend = rowData.friend
				local row
				if client:find("^wow") then
					row = friendsList:AddRow(
						CUI:CreateSocialStatusString(friend.isAFK, friend.isDND),
						friend.accountName,
						CUI:CreateSocialLevelString(friend.characterLevel),
						CUI:CreateSocialTimerunnerString(friend.timerunningSeasonID),
						CUI:CreateSocialNameString(friend.characterClass, friend.characterName),
						friend.characterZone,
						CUI:CreateSocialRealmString(friend.characterFaction, friend.realmName),
						friend.note
					)
				else
					row = friendsList:AddRow(
						CUI:CreateSocialStatusString(friend.isAFK, friend.isDND),
						friend.accountName,
						"",
						"",
						"",
						friend.richPresence,
						"",
						friend.note
					)
				end
				row:SetScript("OnMouseDown", function(_, _, button)
					ClickOnFriend(button, friend)
				end)
			end
		end
	end

	local percOfScreenAllowed = 0.5
	friendsList:SetMaxHeight(GetScreenHeight() * percOfScreenAllowed)
	friendsList:UpdateLayout()
	CUI:StyleSlider(friendsList)

	friendsList:Show()
end

local function CreateFriendsRoot()
	friendsRoot = CUI:CreateSocialRoot(
		ROOT_FRAME_NAME,
		CUI.db.profile.socials.friendlist.header,
		ShowFriendlist,
		function()
			friendsList:Hide()
			CUI:OpenOptions()
		end
	)
end

local function CreateFriendsOnlineFontString()
	if not friendsRoot then
		CreateFriendsRoot()
	end

	friendsFontString = friendsRoot.ChanUIHeaderText
	if not friendsFontString then
		friendsFontString = friendsRoot:CreateFontString(nil, "OVERLAY")
		friendsRoot.ChanUIHeaderText = friendsFontString
	end
	CUI:SetFriendsFont()
	CUI:SetFriendsRootPosition()
end

---@param gameAccountInfo BNetGameAccountInfo
local function ParseWowFriend(friend, gameAccountInfo)
	friend.guid = gameAccountInfo.playerGuid
	local wowProj = gameAccountInfo.wowProjectID
	if wowProj == 1 then
		friend.client = "wow_retail"
	elseif wowProj == 2 then
		friend.client = "wow_classic_anniversary"
	elseif wowProj == 5 then
		friend.client = "wow_classic_anniversary_tbc"
	elseif wowProj == 18 then
		friend.client = "wow_forever"
	elseif wowProj == 19 then
		friend.client = "wow_classic_mop"
	else
		friend.client = "wow_unknown"
	end

	friend.realmName = GetRealmName(friend.client, gameAccountInfo)
	friend.realmID = gameAccountInfo.realmID
	friend.characterFaction = gameAccountInfo.factionName
	friend.characterName = gameAccountInfo.characterName
	friend.characterLevel = gameAccountInfo.characterLevel
	friend.characterClass = gameAccountInfo.className
	friend.characterZone = GetWowFriendZone(gameAccountInfo)
	friend.timerunningSeasonID = gameAccountInfo.timerunningSeasonID or nil
end

---@param bnetInfo BNetAccountInfo
local function ParseBnetInfo(bnetInfo, bnetIndex)
	local friend = {
		bnetIndex = bnetIndex,
		bnetAccountID = bnetInfo.bnetAccountID,
		accountName = bnetInfo.accountName,
		isAFK = bnetInfo.isAFK or bnetInfo.gameAccountInfo.isGameAFK,
		isDND = bnetInfo.isDND or bnetInfo.gameAccountInfo.isGameBusy,
		isFavorite = bnetInfo.isFavorite,
		battleTag = bnetInfo.battleTag,
		message = bnetInfo.customMessage,
		note = bnetInfo.note,
		richPresence = bnetInfo.gameAccountInfo.richPresence,
	}
	local client = bnetInfo.gameAccountInfo.clientProgram
	if client == "WoW" then
		ParseWowFriend(friend, bnetInfo.gameAccountInfo)
	else
		friend.client = client
	end

	return friend
end

local function CreateFriendsTable()
	friendsTable = {}
	friendsOnline = 0
	for bnetIndex = 1, BNGetNumFriends() do
		local bnetInfo = C_BattleNet.GetFriendAccountInfo(bnetIndex)
		if bnetInfo and bnetInfo.gameAccountInfo and bnetInfo.gameAccountInfo.isOnline then
			local friendInfo = ParseBnetInfo(bnetInfo, bnetIndex)
			if friendsTable[friendInfo.client] == nil then
				friendsTable[friendInfo.client] = {}
			end
			friendsTable[friendInfo.client][bnetIndex] = friendInfo
			friendsOnline = friendsOnline + 1
		end
		bnetIndex = bnetIndex + 1
	end
end

local function UpdateFriendsRootText()
	CreateFriendsTable()
	CUI:SetFriendsText(CUI:CreateSocialOnlineString("Friends", friendsOnline))
end

local function CreateFriendlist()
	CreateFriendsTable()
	CreateFriendsRoot()
	CreateFriendsOnlineFontString()
	UpdateFriendsRootText()
	friendsRoot:Show()
	friendsFontString:Show()
end

function CUI:SetFriendsFont()
	self:SetFont(
		friendsFontString,
		self.db.profile.socials.friendlist.header.font.name,
		self.db.profile.socials.friendlist.header.font.size,
		self.db.profile.socials.friendlist.header.font.outline,
		"Friend"
	)
end

function CUI:SetFriendsText(message)
	if not message then
		message = friendsFontString:GetText()
	end
	self:UpdateSocialRootText(friendsFontString, message, self.db.profile.socials.friendlist.header)
end

function CUI:SetFriendsRootStyle()
	CUI:UpdateSocialRootStyle(friendsRoot, CUI.db.profile.socials.friendlist.header)
end

function CUI:SetFriendsRootPosition()
	CUI:UpdateSocialRootPosition(friendsFontString, CUI.db.profile.socials.friendlist.header.positioning)
end

function CUI:UpdateFriendlist()
	self:SetFriendsFont()
	self:SetFriendsText()
	self:SetFriendsRootStyle()
	self:SetFriendsRootPosition()
end

function CUI:RefreshFriendlistAppearance()
	if not friendsRoot then return end
	if friendsList then
		friendsList:Hide()
		friendsList:Release()
		friendsList = nil
	end
	self:SetFriendlistFont()
	self:UpdateFriendlist()
end

function CUI:DisableFriendlist()
	if friendsList then
		friendsList:Hide()
		friendsList:Release()
		friendsList = nil
	end
	if friendsRoot then
		friendsRoot:Hide()
		friendsRoot:SetScript("OnEnter", nil)
		friendsRoot:SetScript("OnMouseDown", nil)
		friendsRoot = nil
	end
	if friendsFontString then
		friendsFontString:Hide()
		friendsFontString = nil
	end
	friendsOnline = 0
	friendsTable = nil
	CUI.normalFriendsFont = nil
	CUI.headerFriendsFont = nil
	CUI.headlineFriendsFont = nil
	self:UnregisterEvent("FRIENDLIST_UPDATE")
	self:UnregisterEvent("BN_FRIEND_ACCOUNT_ONLINE")
	self:UnregisterEvent("BN_FRIEND_ACCOUNT_OFFLINE")
	self:UnregisterEvent("BN_FRIEND_INFO_CHANGED")
	self:UnregisterEvent("BN_INFO_CHANGED")
end

function CUI:SetFriendlistFont()
	CUI.normalFriendsFont, CUI.headerFriendsFont, CUI.headlineFriendsFont = CUI:CreateSocialListFonts(
		"ChanUIFriends",
		CUI.db.profile.socials.friendlist.list.font
	)
end

function CUI:EnableFriendlist()
	if not self.db.profile.socials.enableFriendlist then
		self:DisableFriendlist()
		return
	end
	if friendsRoot then return end

	self:RegisterEvent("FRIENDLIST_UPDATE", UpdateFriendsRootText)
	self:RegisterEvent("BN_FRIEND_ACCOUNT_ONLINE", UpdateFriendsRootText)
	self:RegisterEvent("BN_FRIEND_ACCOUNT_OFFLINE", UpdateFriendsRootText)
	self:RegisterEvent("BN_FRIEND_INFO_CHANGED", CreateFriendsTable)
	self:RegisterEvent("BN_INFO_CHANGED", CreateFriendsTable)
	self:CreatePopupDialog(POPUP_SET_NOTE_NAME, "Note", "Accept", "Cancel", BNSetFriendNote)
	self:SetFriendlistFont()

	CreateFriendlist()
end
