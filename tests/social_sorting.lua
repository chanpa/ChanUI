-- Run from the addon root with lua5.1 tests/social_sorting.lua and the AceDB test libraries.
local H = require("tests.allied_blacklist")
local OpenWindow = require("tests.settings_window")
local Record = require("tests.social_tooltip")
local Equal = H.Equal

local roster = {
	{ name = "Zed", realm = "B", level = 10 },
	{ name = "Bob", realm = "A", level = 40 },
	{ name = "Cy", realm = "A", level = 60 },
	{ name = "Amy", realm = "B", level = 20 },
}
local GUILD = { root = "ChanUIGuildiesRootFrame", group = 1, level = 2, name = 3, realm = 5 }
local RETAIL = { root = "ChanUIFriendsRootFrame", group = 1, level = 3, name = 5, realm = 7 }
local FOREVER = { root = RETAIL.root, group = 2, level = 3, name = 5, realm = 7 }
local OTHER = { root = RETAIL.root, group = 3, name = 2 }

local function InstallSocials(client, env, libraries)
	env.GetNumGuildMembers = function() return #roster end
	env.GetGuildRosterInfo = function(index)
		local row = roster[index]
		local name = env.WOW_PROJECT_ID == 18 and row.name or row.name .. "-" .. row.realm
		return name, "Officer", 1, row.level, nil, "Zone", "", "", true
	end
	env.BNGetNumFriends = function() return #roster * 3 end
	env.C_BattleNet = { GetFriendAccountInfo = function(index)
		local row = roster[(index - 1) % #roster + 1]
		if index > #roster * 2 then
			return { accountName = row.name, gameAccountInfo = { isOnline = true, clientProgram = "Fen" } }
		end
		return { accountName = row.name, gameAccountInfo = {
			isOnline = true, clientProgram = "WoW", wowProjectID = index > #roster and 18 or 1, characterName = row.name,
			characterLevel = row.level, realmName = row.realm,
		} }
	end }
	env.GetQuestDifficultyColor = function() return { r = 1, g = 1, b = 1 } end
	env.GetScreenHeight = function() return 768 end
	env.GetCursorPosition = function() return client.cursor, 0 end
	libraries["LibQTip-2.0"].AcquireTooltip = function(_, ...)
		client.tooltip = Record(...)
		return client.tooltip
	end
	function client:Hover(list)
		local root = self[list.root]
		assert(root.shown and root.scripts.OnEnter, "List is disabled")
		root.scripts.OnEnter(root)
		return self.tooltip[list.group]
	end
	function client:Click(list, key)
		local group = self:Hover(list)
		self.cursor = list[key]
		group.heading.click(nil, nil, "LeftButton")
		return self.tooltip[list.group]
	end
end

local function Login(savedVariables, forever)
	return H.NewClient("Reviewer", { tickers = {} }, nil, true, {
		realAceDB = true, savedVariables = savedVariables,
		beforeInitialize = function(client, env, libraries)
			env.WOW_PROJECT_ID = forever and 18 or 1
			InstallSocials(client, env, libraries)
		end,
	})
end

local function Enable(client, enabled)
	local options = client.options.args.socials.args
	options.enableGuildlist.set(nil, enabled)
	options.enableFriendlist.set(nil, enabled)
end

local function CheckRows(group, list, expected, label)
	local names = {}
	for i, row in ipairs(group) do names[i] = row[list.name]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
	Equal(table.concat(names, ","), expected, label .. " row order")
end

local function CheckHeading(group, column, expected, direction)
	local cell = group.heading[column]
	Equal(cell.text, expected, "Heading priority")
	Equal(cell.direction, direction, expected .. " arrow")
end

local function RemoveLevel()
	local client = Login()
	Enable(client, true)
	for _, list in ipairs({ GUILD, RETAIL }) do client:Click(list, "level") end
	local function Check(label)
		for _, list in ipairs({ GUILD, RETAIL }) do
			local group = client:Hover(list)
			CheckHeading(group, list.realm, "Realm [1]", "asc")
			CheckHeading(group, list.name, "Name [2]", "asc")
			CheckHeading(group, list.level, "Lvl", nil)
			CheckRows(group, list, "Bob,Cy,Amy,Zed", label)
			-- A duplicate Name can hide behind its first arrow. A new priority reveals it.
			CheckHeading(client:Click(list, "level"), list.level, "Lvl [3]", "asc")
			client:Click(list, "level")
			client:Click(list, "level")
		end
	end
	Check("After removal")
	client:SwitchProfile("Other")
	client:SwitchProfile("Default")
	Check("Switch back")
	client:SwitchProfile("Other")
	client:CopyProfile("Default")
	Check("Copy")
	client = Login(client:Logout())
	Check("Reload")
end

local function LegacySorting()
	local client = Login({ profiles = {
		Default = {},
		Dormant = { socials = {
			enableGuildlist = true, enableFriendlist = true,
			guildlist = { sorting = {
				[1] = { direction = "desc" },
				[2] = { column = "name" },
				[3] = { column = "name", direction = "asc" },
				[8] = { column = "level", direction = "asc" },
			} },
			friendlist = { sorting = { wow_retail = {
				[1] = { direction = "invalid" },
				[2] = { column = "name" },
				[6] = "invalid",
				[9] = { column = "name", direction = "asc" },
			} } },
		} },
	} })
	local function Check(label)
		local guild = client:Hover(GUILD)
		CheckHeading(guild, GUILD.realm, "Realm [1]", "desc")
		CheckHeading(guild, GUILD.name, "Name [2]", "desc")
		CheckHeading(guild, GUILD.level, "Lvl [3]", "asc")
		CheckRows(guild, GUILD, "Zed,Amy,Cy,Bob", label)
		local friends = client:Hover(RETAIL)
		CheckHeading(friends, RETAIL.realm, "Realm", nil)
		CheckHeading(friends, RETAIL.name, "Name [1]", "desc")
		CheckHeading(friends, RETAIL.level, "Lvl", nil)
		CheckRows(friends, RETAIL, "Zed,Cy,Bob,Amy", label)
	end
	client:CopyProfile("Dormant")
	Check("Inactive legacy copy")
	CheckHeading(client:Click(RETAIL, "name"), RETAIL.name, "Name", nil)
	client:SwitchProfile("Dormant")
	Check("Independent original")
	for pass = 1, 2 do
		client = Login(client:Logout())
		Check("Legacy reload " .. pass)
		client:SwitchProfile("Default")
		CheckRows(client:Hover(RETAIL), RETAIL, "Zed,Bob,Cy,Amy", "Edited copy")
		client:SwitchProfile("Dormant")
	end
end

local function CheckInitial(client, label)
	local settings = client.options.args.socials.args
	Equal(settings.enableGuildlist.get(), false, label .. " Guildlist is off")
	Equal(settings.enableFriendlist.get(), false, label .. " Friendlist is off")
	Enable(client, true)
	for _, list in ipairs({ GUILD, RETAIL }) do
		local group = client:Hover(list)
		CheckHeading(group, list.realm, "Realm [1]", "asc")
		CheckHeading(group, list.level, "Lvl [2]", "desc")
		CheckHeading(group, list.name, "Name [3]", "asc")
		CheckRows(group, list, "Cy,Bob,Amy,Zed", label)
	end
end

local function EmptySorting()
	local client = Login()
	CheckInitial(client, "First Profile")
	for _, list in ipairs({ GUILD, RETAIL }) do
		for _, key in ipairs({ "level", "realm", "realm", "name", "name" }) do client:Click(list, key) end
	end
	local function Check(label)
		for _, list in ipairs({ GUILD, RETAIL }) do
			local group = client:Hover(list)
			CheckHeading(group, list.realm, "Realm", nil)
			CheckHeading(group, list.level, "Lvl", nil)
			CheckHeading(group, list.name, "Name", nil)
			CheckRows(group, list, "Zed,Bob,Cy,Amy", label)
		end
	end
	Check("All off")
	OpenWindow(client)
	client.addon:SelectOptionsTab("socials", "guildlist")
	client.addon:SelectOptionsTab("socials", "friendlist")
	Enable(client, false)
	Enable(client, true)
	Check("Viewed and re-enabled")
	client:SwitchProfile("Second")
	CheckInitial(client, "New Profile")
	client:CopyProfile("Default")
	Check("Copy of empty lists")
	for pass = 1, 2 do
		client = Login(client:Logout())
		Check("Empty reload " .. pass)
	end
	for _, list in ipairs({ GUILD, RETAIL }) do
		local group = client:Click(list, "name")
		CheckHeading(group, list.name, "Name [1]", "asc")
		CheckRows(group, list, "Amy,Bob,Cy,Zed", "Fresh ascending")
		group = client:Click(list, "name")
		CheckHeading(group, list.name, "Name [1]", "desc")
		CheckRows(group, list, "Zed,Cy,Bob,Amy", "Fresh descending")
		client:Click(list, "name")
	end
	Check("Cycled off")
	client:ResetProfile()
	CheckInitial(client, "Reset Profile")
	client:SwitchProfile("Default")
	Check("Original is still empty")
end

local function IndependentLists()
	local client = Login({ profiles = { Default = {}, Old = {} } })
	CheckInitial(client, "Legacy Profile without saved lists")
	client:Click(RETAIL, "level")
	client:Click(RETAIL, "name")
	CheckHeading(client:Hover(GUILD), GUILD.level, "Lvl [2]", "desc")
	CheckHeading(client:Hover(OTHER), OTHER.name, "Real ID", nil)
	client:Click(OTHER, "name")
	client:Click(GUILD, "level")
	local function Check(label, forever)
		local guild = client:Hover(GUILD)
		if forever then
			CheckHeading(guild, GUILD.realm, "", nil)
			CheckHeading(guild, GUILD.name, "Name [1]", "asc")
			CheckRows(guild, GUILD, "Amy,Bob,Cy,Zed", label)
		else
			CheckHeading(guild, GUILD.realm, "Realm [1]", "asc")
			CheckHeading(guild, GUILD.name, "Name [2]", "asc")
			CheckRows(guild, GUILD, "Bob,Cy,Amy,Zed", label)
		end
		local retail = client:Hover(RETAIL)
		CheckHeading(retail, RETAIL.name, "Name [2]", "desc")
		CheckRows(retail, RETAIL, "Cy,Bob,Zed,Amy", label)
		local other = client:Hover(OTHER)
		CheckHeading(other, OTHER.name, "Real ID [1]", "asc")
		CheckRows(other, OTHER, "Amy,Bob,Cy,Zed", label)
		local friends = client:Hover(FOREVER)
		CheckHeading(friends, FOREVER.level, "Lvl [1]", "desc")
		CheckHeading(friends, FOREVER.name, "Name [2]", "asc")
		CheckHeading(friends, FOREVER.realm, "Realm", nil)
		CheckRows(friends, FOREVER, "Cy,Bob,Amy,Zed", label)
	end
	Check("Independent games")
	local options = client.options.args.socials.args
	options.friendlistAppearance.args.match.set(nil, true)
	Check("Match Guildlist")
	options.guildlistAppearance.args.match.set(nil, true)
	Check("Match Friendlist")
	client = Login(client:Logout(), true)
	Check("Forever skips Realm", true)
	client = Login(client:Logout())
	Check("Mainline restores Realm")
	client:SwitchProfile("Second")
	client:CopyProfile("Old")
	CheckInitial(client, "Copy of an uninitialized legacy Profile")
	for pass = 1, 2 do
		client = Login(client:Logout())
		CheckRows(client:Hover(GUILD), GUILD, "Cy,Bob,Amy,Zed", "Legacy defaults " .. pass)
		client:SwitchProfile("Default")
		Check("Independent Profile " .. pass)
		client:SwitchProfile("Second")
	end
end

IndependentLists()
EmptySorting()
RemoveLevel()
LegacySorting()
print("Social sorting checks passed")
