local CUI = CUI
local QT = LibStub("LibQTip-2.0")

-- constants
--local POPUP_SET_NOTE_NAME = "CHANUI_SET_GUILD_NOTE"
local GUILDLIST_TT_NAME = "ChanUIGuildlistFrame"
local ROOT_FRAME_NAME = "ChanUIGuildiesRootFrame"

-- locals we will use
local guildiesRoot, guildiesFontString, guildiesOnline, guildiesTable, guildiesList, updateTicker

local function CompareGuildies(a, b)
	local aRealm, bRealm = a.guildie.realm, b.guildie.realm
	if aRealm and aRealm ~= "" and bRealm and bRealm ~= "" then
		local aKey, bKey = string.lower(aRealm), string.lower(bRealm)
		if aKey ~= bKey then
			return aKey < bKey
		end
	elseif (aRealm == nil or aRealm == "") ~= (bRealm == nil or bRealm == "") then
		return aRealm ~= nil and aRealm ~= ""
	end

	local aLevel, bLevel = a.guildie.level, b.guildie.level
	if aLevel ~= nil and bLevel ~= nil then
		if aLevel ~= bLevel then
			return aLevel > bLevel
		end
	elseif (aLevel ~= nil) ~= (bLevel ~= nil) then
		return aLevel ~= nil
	end

	local aName, bName = a.guildie.name, b.guildie.name
	if aName and bName then
		local aKey, bKey = string.lower(aName), string.lower(bName)
		if aKey ~= bKey then
			return aKey < bKey
		end
	elseif (aName ~= nil) ~= (bName ~= nil) then
		return aName ~= nil
	end

	return a.guildIndex < b.guildIndex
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
	local characterName, realmName = fullName:match("^([^-]+)%-([^-]+)")
	return characterName or fullName, realmName
end

local function ClickOnGuildie(button, guildie, guildIndex)
	if IsControlKeyDown() then
		if button == "LeftButton" then
			C_PartyInfo.InviteUnit(guildie.name .. "-" .. guildie.realm)
		elseif button == "RightButton" then
			local pck = function(...)
				return { n = select("#", ...), ... }
			end
			CUI:Print("--- Guildie entry ---")
			DevTools_Dump(guildie)
			print(" ")
			CUI:Print("--- GetGuildRosterInfo ---")
			DevTools_Dump(pck(GetGuildRosterInfo(guildIndex)))
		end
	else
		if button == "LeftButton" then
			guildie.realm = gsub(guildie.realm, " ", "")
			ChatFrame_SendTell(guildie.name .. "-" .. guildie.realm)
		--elseif button == "RightButton" then
		--	local dialog = StaticPopup_Show(POPUP_SET_NOTE_NAME)
		--	if dialog then
		--		guildiesList:Hide()
		--		dialog.data = guildie.guid
		--	end
		end
	end
end

local function ShowGuildlist()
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

	guildiesList:AddHeadingRow("", "Lvl", "Name", "Zone", "Realm", "Note", "Rank")
	guildiesList:AddSeparator()

	-- guildies
	local guildieRows = {}
	for guildIndex, guildie in pairs(guildiesTable) do
		table.insert(guildieRows, { guildIndex = guildIndex, guildie = guildie })
	end
	table.sort(guildieRows, CompareGuildies)
	for _, rowData in ipairs(guildieRows) do
		local guildIndex, guildie = rowData.guildIndex, rowData.guildie
		guildiesList
			:AddRow(
				CUI:CreateSocialStatusString(guildie.isAFK, guildie.isDND, guildie.isMobile),
				CUI:CreateSocialLevelString(guildie.level),
				CUI:CreateSocialNameString(guildie.class, guildie.name),
				guildie.zone,
				CUI:CreateSocialRealmString(guildie.faction, guildie.realm),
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
			Settings.OpenToCategory(CUI.categoryID)
		end
	)
end

function CreateGuildiesOnlineFontString()
	if not guildiesRoot then
		CreateGuildiesRoot()
	end

	guildiesFontString = guildiesRoot:CreateFontString(nil, "OVERLAY")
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

function CUI:DisableGuildlist()
	if guildiesRoot then
		guildiesRoot:Release()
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
	updateTicker:Cancel()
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
		return
	end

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
