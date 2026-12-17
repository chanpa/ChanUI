local CUI = CUI
local view = CUI:CreateSocialListView("guildlist", "ChanUIGuildiesRootFrame", "ChanUIGuildlistFrame", "ChanUIGuildies", "Guildie")
local GRID_ALIGNMENT = { "CENTER", "LEFT", "LEFT", "CENTER", "LEFT", "LEFT", "LEFT" }

local function GuildLayout(realm)
	return CUI:CreateSocialLayout({
		{ format = function(_, member)
			return CUI:CreateSocialStatusString(member.isAFK, member.isDND, member.isMobile)
		end },
		{ label = "Lvl", key = "level", field = "level", format = function(level) return CUI:CreateSocialLevelString(level) end },
		{ label = "Name", key = "name", field = "name", format = function(name, member)
			return CUI:CreateSocialNameString(member.class, name)
		end },
		{ label = "Zone", key = "zone", field = "zone" },
		realm,
		{ label = "Note", field = "note" },
		{ label = "Rank", key = "rank", field = "rank", sortField = "rankIndex" },
	})
end

local MAINLINE = GuildLayout({ label = "Realm", key = "realm", field = "realm", format = function(realm, member)
	return CUI:CreateSocialRealmString(member.faction, realm)
end })
local FOREVER = GuildLayout({})

function view:Render(roster, sorting, isForever, onSort, onClick)
	local layout = isForever and FOREVER or MAINLINE
	local cols = #GRID_ALIGNMENT
	local tooltip = self:BeginTooltip(cols, unpack(GRID_ALIGNMENT))

	CUI:CreateHelpRow(tooltip, "Left-Click to whisper", cols, self.headerFont)
	CUI:CreateHelpRow(tooltip, "Ctrl-Left-Click to invite", cols, self.headerFont)
	CUI:CreateHelpRow(tooltip, "Ctrl-Right-Click to dump info", cols, self.headerFont)

	tooltip:AddRow(" ")
	tooltip:AddRow(" ")

	local rows = layout:BeginGroup(tooltip, roster, sorting, onSort)
	tooltip:AddSeparator()

	for _, rowData in ipairs(rows) do
		local guildIndex, guildie = rowData.index, rowData.entry
		layout:AddRow(tooltip, guildie):SetScript("OnMouseDown", function(_, _, button)
			onClick(button, guildie, guildIndex)
		end)
	end

	self:ShowTooltip()
end

CUI.GuildlistView = view
