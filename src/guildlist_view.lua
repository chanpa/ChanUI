local CUI = CUI
local view = CUI:CreateSocialListView("guildlist", "ChanUIGuildiesRootFrame", "ChanUIGuildlistFrame", "ChanUIGuildies", "Guildie")

function view:Render(rows, sorting, isForever, onSort, onClick)
	local cols = 7
	local tooltip = self:BeginTooltip(cols, "CENTER", "LEFT", "LEFT", "CENTER", "LEFT", "LEFT", "LEFT")

	CUI:CreateHelpRow(tooltip, "Left-Click to whisper", cols, self.headerFont)
	CUI:CreateHelpRow(tooltip, "Ctrl-Left-Click to invite", cols, self.headerFont)
	CUI:CreateHelpRow(tooltip, "Ctrl-Right-Click to dump info", cols, self.headerFont)

	tooltip:AddRow(" ")
	tooltip:AddRow(" ")

	local headers = { "", "Lvl", "Name", "Zone", "Realm", "Note", "Rank" }
	local headerColumns = {
		[2] = "level",
		[3] = "name",
		[4] = "zone",
		[5] = "realm",
		[7] = "rank",
	}
	if isForever then
		headers[5] = ""
		headerColumns[5] = nil
	end
	local headerRow = tooltip:AddHeadingRow(unpack(headers))
	CUI:AddSocialSortIndicators(headerRow, headerColumns, sorting, onSort)
	tooltip:AddSeparator()

	for _, rowData in ipairs(rows) do
		local guildIndex, guildie = rowData.index, rowData.entry
		tooltip
			:AddRow(
				CUI:CreateSocialStatusString(guildie.isAFK, guildie.isDND, guildie.isMobile),
				CUI:CreateSocialLevelString(guildie.level),
				CUI:CreateSocialNameString(guildie.class, guildie.name),
				guildie.zone,
				isForever and "" or CUI:CreateSocialRealmString(guildie.faction, guildie.realm),
				guildie.note,
				guildie.rank
			)
			:SetScript("OnMouseDown", function(_, _, button)
				onClick(button, guildie, guildIndex)
			end)
	end

	self:ShowTooltip()
end

CUI.GuildlistView = view
