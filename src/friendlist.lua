local CUI = CUI
local view = CUI.FriendlistView

local POPUP_SET_NOTE_NAME = "CHANUI_SET_FRIEND_NOTE"
local roster, online

local FRIEND_SORT_FIELDS = {
	wow = { id = "accountName", level = "characterLevel", name = "characterName", zone = "characterZone", realm = "realmName" },
	other = { id = "accountName", activity = "richPresence", note = "note" },
}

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
			CUI:DumpSocialDebugValue(friend)
			CUI:Print("--- GetFriendAccountInfo ---")
			CUI:DumpSocialDebugValue(accountInfo)
		end
	else
		if button == "LeftButton" then
			ChatFrameUtil.SendBNetTell(friend.accountName)
		elseif button == "RightButton" then
			local dialog = StaticPopup_Show(POPUP_SET_NOTE_NAME)
			if dialog then
				view.tooltip:Hide()
				dialog.data = friend.bnetAccountID
			end
		end
	end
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
	roster = {}
	online = 0
	for bnetIndex = 1, BNGetNumFriends() do
		local bnetInfo = C_BattleNet.GetFriendAccountInfo(bnetIndex)
		if bnetInfo and bnetInfo.gameAccountInfo and bnetInfo.gameAccountInfo.isOnline then
			local friendInfo = ParseBnetInfo(bnetInfo, bnetIndex)
			if roster[friendInfo.client] == nil then
				roster[friendInfo.client] = {}
			end
			roster[friendInfo.client][bnetIndex] = friendInfo
			online = online + 1
		end
	end
end

local function UpdateFriendsRootText()
	CreateFriendsTable()
	CUI:SetFriendsText(CUI:CreateSocialOnlineString("Friends", online))
end

local function ShowFriendlist()
	if online <= 0 then
		CUI:SetFriendsText(CUI:CreateSocialOnlineString("Friends", 0))
		return
	end

	local groups = {}
	local sortingByClient = CUI.db.profile.socials.friendlist.sorting
	for client, entries in pairs(roster) do
		local fields = client:find("^wow") and FRIEND_SORT_FIELDS.wow or FRIEND_SORT_FIELDS.other
		local sorting = sortingByClient[client] or {}
		groups[client] = { sorting = sorting, rows = CUI:SortSocialRows(entries, sorting, fields) }
	end
	view:Render(groups, function(client, column)
		sortingByClient[client] = sortingByClient[client] or {}
		CUI:CycleSocialSort(sortingByClient[client], column)
		ShowFriendlist()
	end, ClickOnFriend)
end

function CUI:SetFriendsFont()
	view:SetHeaderFont()
end

function CUI:SetFriendsText(message)
	view:SetText(message)
end

function CUI:SetFriendsRootStyle()
	view:SetStyle()
end

function CUI:SetFriendsRootPosition()
	view:SetPosition()
end

function CUI:UpdateFriendlist()
	self:SetFriendsFont()
	self:SetFriendsText()
	self:SetFriendsRootStyle()
	self:SetFriendsRootPosition()
end

function CUI:RefreshFriendlistAppearance()
	if not view.root then return end
	view:ReleaseTooltip()
	self:SetFriendlistFont()
	self:UpdateFriendlist()
end

function CUI:DisableFriendlist()
	view:Destroy()
	online = 0
	roster = nil
	self:UnregisterEvent("FRIENDLIST_UPDATE")
	self:UnregisterEvent("BN_FRIEND_ACCOUNT_ONLINE")
	self:UnregisterEvent("BN_FRIEND_ACCOUNT_OFFLINE")
	self:UnregisterEvent("BN_FRIEND_INFO_CHANGED")
	self:UnregisterEvent("BN_INFO_CHANGED")
end

function CUI:SetFriendlistFont()
	view:SetListFont()
end

function CUI:EnableFriendlist()
	if not self.db.profile.socials.enableFriendlist then
		self:DisableFriendlist()
		return
	end
	if view.root then return end

	self:RegisterEvent("FRIENDLIST_UPDATE", UpdateFriendsRootText)
	self:RegisterEvent("BN_FRIEND_ACCOUNT_ONLINE", UpdateFriendsRootText)
	self:RegisterEvent("BN_FRIEND_ACCOUNT_OFFLINE", UpdateFriendsRootText)
	self:RegisterEvent("BN_FRIEND_INFO_CHANGED", CreateFriendsTable)
	self:RegisterEvent("BN_INFO_CHANGED", CreateFriendsTable)
	self:CreatePopupDialog(POPUP_SET_NOTE_NAME, "Note", "Accept", "Cancel", BNSetFriendNote)
	self:SetFriendlistFont()

	CreateFriendsTable()
	view:Create(ShowFriendlist)
	UpdateFriendsRootText()
	view.root:Show()
	view.text:Show()
end
