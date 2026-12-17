-- Run from the addon root with lua5.1 tests/social_columns.lua.
local function Noop() end
local function Chain(self) return self end
local cursor
function GetCursorPosition() return cursor, 0 end
function GetQuestDifficultyColor() return { r = 1, g = 1, b = 1 } end
LibStub = Noop
CUI = {
	CreateHelpRow = Noop,
	ColorText = function(_, _, text) return text end,
	RGBPercToHex = function() return "ffffff" end,
}
dofile("src/social_list.lua")
dofile("src/social_list_logic.lua")
dofile("src/friendlist_view.lua")
dofile("src/guildlist_view.lua")

local function Cell(text, position)
	return {
		text = text, SetText = function(self, value) self.text = value end,
		GetText = function(self) return self.text end,
		GetLeft = function() return position - 0.5 end,
		GetRight = function() return position + 0.5 end,
		GetJustifyH = function() return "CENTER" end,
		SetColSpan = Chain, SetFontObject = Chain, SetJustifyH = Chain,
		SetRightPadding = Noop, SetMinWidth = Noop, OnContentChanged = Noop,
		FontString = { GetStringWidth = function() return 20 end },
		CreateTexture = function(self)
			return {
				SetTexture = Noop, SetSize = Noop, ClearAllPoints = Noop, SetPoint = Noop,
				Show = Noop, Hide = Noop,
				SetTexCoord = function(_, _, _, top) self.direction = top == 1 and "asc" or "desc" end,
			}
		end,
	}
end

local function Row(...)
	local row = { ... }
	function row:GetCell(i)
		self[i] = self[i] or Cell("", i)
		return self[i]
	end
	function row:GetEffectiveScale() return 1 end
	function row:SetScript(_, handler) self.click = handler end
	return row
end

local function Record(_, count, ...)
	local tooltip = { align = { ... }, AddSeparator = Noop }
	assert(count == #tooltip.align)
	function tooltip:AddHeadingRow(...)
		local heading = Row()
		for i, text in ipairs({ ... }) do heading[i] = Cell(text, i) end
		self.group = { heading = heading }
		table.insert(self, self.group)
		return heading
	end
	function tooltip:AddRow(...)
		local row = Row(...)
		if select("#", ...) == count then table.insert(self.group, row) end
		return row
	end
	return tooltip
end

local result
for _, view in ipairs({ CUI.FriendlistView, CUI.GuildlistView }) do
	function view:BeginTooltip(...)
		result = Record(self, ...)
		return result
	end
	view.ShowTooltip = Noop
end

local guild = {
	[4] = { name = "Zed", level = 10, zone = "Beach", realm = "A", rank = "Apprentice", rankIndex = 5, note = "one" },
	[9] = { name = "amy", level = 20, zone = "ash", realm = "B", rank = "Veteran", rankIndex = 0, note = "two" },
}
local sorting = { { column = "realm", direction = "asc" }, { column = "rank", direction = "asc" } }
local function Guild(forever)
	CUI.GuildlistView:Render(guild, sorting, forever, function(key)
		CUI:CycleSocialSort(sorting, key)
		Guild(forever)
	end, function(_, member, index)
		assert(member == guild[9] and index == 9)
	end)
end
Guild(true)
assert(result[1].heading[5].text == "" and result[1].heading[7].text == "Rank [1]")
assert(result[1][1][3] == "amy" and result[1][1][5] == "" and result[1][1][7] == "Veteran")
result[1][1].click(nil, nil, "LeftButton")
Guild(false)
assert(result[1].heading[5].text == "Realm [1]" and result[1].heading[7].text == "Rank [2]")
assert(result[1][1][3] == "Zed" and result[1][1][5] == "A")

local function Click(group, column)
	cursor = column
	result[group].heading.click(nil, nil, "LeftButton")
end

local function Cycle(group, column, label, identity, ascending, descending, original)
	local function Check(direction, first)
		local cell = result[group].heading[column]
		assert(cell.text == label .. (direction and " [1]" or ""), label)
		assert(cell.direction == direction, label)
		assert(result[group][1][identity] == first, label)
	end
	Click(group, column)
	Check("asc", ascending)
	Click(group, column)
	Check("desc", descending)
	Click(group, column)
	Check(nil, original)
end

for _, forever in ipairs({ true, false }) do
	sorting = {}
	Guild(forever)
	assert(table.concat(result.align, ",") == "CENTER,LEFT,LEFT,CENTER,LEFT,LEFT,LEFT")
	Click(1, 1)
	Click(1, 6)
	if forever then Click(1, 5) end
	assert(#sorting == 0)
	Cycle(1, 2, "Lvl", 3, "Zed", "amy", "Zed")
	for column, label in pairs({ [3] = "Name", [4] = "Zone", [7] = "Rank" }) do
		Cycle(1, column, label, 3, "amy", "Zed", "Zed")
	end
	if not forever then Cycle(1, 5, "Realm", 3, "Zed", "amy", "Zed") end
end

local friends = {
	wow_forever = {
		{ accountName = "Z", characterName = "Bob", characterLevel = 1, characterZone = "Zoo", realmName = "A", note = "aa" },
		{ accountName = "a", characterName = "alice", characterLevel = 2, characterZone = "ash", realmName = "C", note = "zz" },
	},
	Fen = {
		{ accountName = "Z", richPresence = "Arena", note = "Test" },
		{ accountName = "a", richPresence = "brawl", note = "abc" },
		{ accountName = "B", note = "" },
		{ accountName = "C", richPresence = "ARENA", note = "test" },
	},
}
local byClient = { wow_forever = {}, Fen = {} }
local clicked
local function Friends()
	CUI.FriendlistView:Render(friends, byClient, function(client, key)
		CUI:CycleSocialSort(byClient[client], key)
		Friends()
	end, function(_, friend) clicked = friend end)
end
local friendAlignment = "LEFT,LEFT,LEFT,LEFT,LEFT,CENTER,CENTER,LEFT"
CUI.FriendlistView:Render({ Fen = friends.Fen }, byClient, Noop, Noop)
assert(table.concat(result.align, ",") == friendAlignment)
assert(result[1].heading[6].text == "Activity" and result[1][1][6] == "Arena")

Friends()
assert(table.concat(result.align, ",") == friendAlignment)
assert(table.concat(result[1][1], "|") == "|Z|1||Bob|Zoo|A|aa")
assert(table.concat(result[2][1], "|") == "|Z||||Arena||Test")
Click(1, 8)
Click(2, 5)
assert(#byClient.wow_forever == 0 and #byClient.Fen == 0)
Cycle(1, 3, "Lvl", 2, "Z", "a", "Z")
Cycle(1, 7, "Realm", 2, "Z", "a", "Z")
for column, label in pairs({ [2] = "Real ID", [5] = "Name", [6] = "Zone" }) do
	Cycle(1, column, label, 2, "a", "Z", "Z")
end
Click(1, 7)
Click(1, 7)
Cycle(2, 2, "Real ID", 2, "a", "Z", "Z")
Cycle(2, 6, "Activity", 2, "Z", "a", "Z")
Cycle(2, 8, "Note", 2, "a", "Z", "Z")
assert(result[1].heading[7].text == "Realm [1]")
result[1][1].click(nil, nil, "RightButton")
assert(clicked == friends.wow_forever[2])
Click(2, 6)
assert(result[2][2][2] == "C" and result[2][4][2] == "B")
Click(2, 6)
assert(result[2][2][2] == "Z" and result[2][3][2] == "C" and result[2][4][2] == "B")
Click(2, 2)
assert(result[2].heading[2].text == "Real ID [2]" and result[2][2][2] == "C")
result[2][2].click(nil, nil, "LeftButton")
assert(clicked == friends.Fen[4])
print("Social column checks passed")
