local CUI = CUI
local view = CUI.GuildlistView

local roster, online
local updateTicker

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
			CUI:DumpSocialDebugValue(guildie)
			CUI:Print("--- GetGuildRosterInfo ---")
			CUI:DumpSocialDebugValue(pck(GetGuildRosterInfo(guildIndex)))
		end
	else
		if button == "LeftButton" then
			if not IsWowForever() then
				fullName = guildie.name .. "-" .. gsub(guildie.realm or "", " ", "")
			end
			ChatFrame_SendTell(fullName)
		end
	end
end

local function CreateGuildiesTable()
	roster = {}
	online = 0
	for i = 1, GetNumGuildMembers() do
		local name, rank, rankIndex, level, _, zone, note, officerNote, connected, memberstatus, className, _, _, isMobile, _, _, guid =
			GetGuildRosterInfo(i)
		if name and (connected or isMobile) then
			local characterName, realm = ParseGuildMemberName(name)
			roster[i] = {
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
			online = online + 1
		end
	end
end

local function UpdateGuildiesRootText()
	CreateGuildiesTable()
	CUI:SetGuildiesText(CUI:CreateSocialOnlineString("Guild", online))
end

local function ShowGuildlist()
	if online <= 0 then
		CUI:SetGuildiesText(CUI:CreateSocialOnlineString("Guild", 0))
		return
	end

	local sorting = GetGuildSorting()
	view:Render(CUI:SortSocialRows(roster, sorting, GUILD_SORT_FIELDS), sorting, IsWowForever(), function(column)
		CUI:CycleSocialSort(sorting, column)
		ShowGuildlist()
	end, ClickOnGuildie)
end

function CUI:SetGuildiesFont()
	view:SetHeaderFont()
end

function CUI:SetGuildiesText(message)
	view:SetText(message)
end

function CUI:SetGuildiesRootStyle()
	view:SetStyle()
end

function CUI:SetGuildiesRootPosition()
	view:SetPosition()
end

function CUI:UpdateGuildlist()
	self:SetGuildiesFont()
	self:SetGuildiesText()
	self:SetGuildiesRootStyle()
	self:SetGuildiesRootPosition()
end

function CUI:RefreshGuildlistAppearance()
	if not view.root then return end
	view:ReleaseTooltip()
	self:SetGuildlistFont()
	self:UpdateGuildlist()
end

function CUI:DisableGuildlist()
	view:Destroy()
	online = 0
	roster = nil
	if updateTicker then
		updateTicker:Cancel()
		updateTicker = nil
	end
	self:UnregisterEvent("GUILD_ROSTER_UPDATE")
	self:UnregisterEvent("PLAYER_GUILD_UPDATE")
end

function CUI:SetGuildlistFont()
	view:SetListFont()
end

function CUI:EnableGuildlist()
	if not self.db.profile.socials.enableGuildlist then
		self:DisableGuildlist()
		return
	end
	if view.root then return end

	C_GuildInfo.GuildRoster()
	self:RegisterEvent("GUILD_ROSTER_UPDATE", UpdateGuildiesRootText)
	self:RegisterEvent("PLAYER_GUILD_UPDATE", UpdateGuildiesRootText)
	self:SetGuildlistFont()

	CreateGuildiesTable()
	view:Create(ShowGuildlist)
	UpdateGuildiesRootText()
	view.root:Show()
	view.text:Show()
	updateTicker = C_Timer.NewTicker(12, function()
		C_GuildInfo.GuildRoster()
	end)
end
