local CUI = CUI
local view = CUI:CreateSocialListView("friendlist", "ChanUIFriendsRootFrame", "ChanUIFriendListFrame", "ChanUIFriends", "Friend")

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

function view:Render(groups, onSort, onClick)
	local cols = 8
	local tooltip = self:BeginTooltip(cols, "LEFT", "LEFT", "LEFT", "LEFT", "LEFT", "CENTER", "CENTER", "LEFT")

	CUI:CreateHelpRow(tooltip, "Left-Click to whisper", cols, self.headerFont)
	CUI:CreateHelpRow(tooltip, "Ctrl-Left-Click to invite", cols, self.headerFont)
	CUI:CreateHelpRow(tooltip, "Right-Click to set note", cols, self.headerFont)
	CUI:CreateHelpRow(tooltip, "Ctrl-Right-Click to dump info", cols, self.headerFont)

	for _, client in pairs(CLIENT_ORDER) do
		local group = groups[client]
		if group then
			tooltip:AddRow(" ")
			tooltip:AddRow(" ")

			-- Game title
			tooltip
				:AddRow()
				:GetCell(1)
				:SetColSpan(cols)
				:SetFontObject(self.headlineFont)
				:SetJustifyH("LEFT")
				:SetText(CLIENT_TRANSLATIONS[client])
			tooltip:AddSeparator()

			-- Column headers
			local headers, headerColumns
			if client:find("^wow") then
				headers = { "", "Real ID", "Lvl", "", "Name", "Zone", "Realm", "Note" }
				headerColumns = { [2] = "id", [3] = "level", [5] = "name", [6] = "zone", [7] = "realm" }
			else
				headers = { "", "Real ID", "", "", "", "Activity", "", "Note" }
				headerColumns = { [2] = "id", [6] = "activity", [8] = "note" }
			end
			local headerRow = tooltip:AddHeadingRow(unpack(headers))
			CUI:AddSocialSortIndicators(headerRow, headerColumns, group.sorting, function(column)
				onSort(client, column)
			end)

			for _, rowData in ipairs(group.rows) do
				local friend = rowData.entry
				local row
				if client:find("^wow") then
					row = tooltip:AddRow(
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
					row = tooltip:AddRow(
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
					onClick(button, friend)
				end)
			end
		end
	end

	self:ShowTooltip()
end

CUI.FriendlistView = view
