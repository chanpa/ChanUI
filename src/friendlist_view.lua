local CUI = CUI
local view = CUI:CreateSocialListView("friendlist", "ChanUIFriendsRootFrame", "ChanUIFriendListFrame", "ChanUIFriends", "Friend")
local GRID_ALIGNMENT = { "LEFT", "LEFT", "LEFT", "LEFT", "LEFT", "CENTER", "CENTER", "LEFT" }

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

local STATUS = { format = function(_, friend)
	return CUI:CreateSocialStatusString(friend.isAFK, friend.isDND)
end }
local REAL_ID = { label = "Real ID", key = "id", field = "accountName" }

local WOW = CUI:CreateSocialLayout({
	STATUS,
	REAL_ID,
	{ label = "Lvl", key = "level", field = "characterLevel", format = function(level)
		return CUI:CreateSocialLevelString(level)
	end },
	{ field = "timerunningSeasonID", format = function(season) return CUI:CreateSocialTimerunnerString(season) end },
	{ label = "Name", key = "name", field = "characterName", format = function(name, friend)
		return CUI:CreateSocialNameString(friend.characterClass, name)
	end },
	{ label = "Zone", key = "zone", field = "characterZone" },
	{ label = "Realm", key = "realm", field = "realmName", format = function(realm, friend)
		return CUI:CreateSocialRealmString(friend.characterFaction, realm)
	end },
	{ label = "Note", field = "note" },
})

local OTHER = CUI:CreateSocialLayout({
	STATUS,
	REAL_ID,
	{}, {}, {},
	{ label = "Activity", key = "activity", field = "richPresence" },
	{},
	{ label = "Note", key = "note", field = "note" },
})

function view:Render(groups, sortingByClient, onSort, onClick)
	-- All games share the same tooltip grid.
	local cols = #GRID_ALIGNMENT
	local tooltip = self:BeginTooltip(cols, unpack(GRID_ALIGNMENT))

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

			local layout = client:find("^wow") and WOW or OTHER
			local rows = layout:BeginGroup(tooltip, group, sortingByClient[client] or {}, function(column)
				onSort(client, column)
			end)

			for _, rowData in ipairs(rows) do
				local friend = rowData.entry
				layout:AddRow(tooltip, friend):SetScript("OnMouseDown", function(_, _, button)
					onClick(button, friend)
				end)
			end
		end
	end

	self:ShowTooltip()
end

CUI.FriendlistView = view
