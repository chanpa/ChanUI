-- Run from the addon root with lua5.1 tests/move_frames.lua.
local function Noop() end
local function Profile()
	return { moveFrames = { enabled = true, entries = {} } }
end
local settings = Profile().moveFrames
CUI = {
	db = { profile = { moveFrames = settings } },
	RefreshOptionsWindow = Noop, FramePlacementStatusesChanged = Noop,
}
function LibStub() return { GetWidgetVersion = function() return 1 end } end
function strtrim(value) return value:match("^%s*(.-)%s*$") end
function CopyTable(value)
	local result = {}
	for key, item in pairs(value) do result[key] = item end
	return result
end
StaticPopupDialogs = {}
local accept
function StaticPopup_Show(id, _, _, data)
	accept = function() StaticPopupDialogs[id].OnAccept(nil, data) end
end

dofile("src/move_frames.lua")
dofile("src/options.lua")

local function Cancel()
	accept = nil
end

local function Editor()
	local _, editor = CUI:GetMoveFramesPage()
	return assert(editor)
end
local function Add(name)
	CUI:GetMoveFramesPage().add.func()
	local editor = Editor()
	editor.name.set(nil, name)
	editor.apply.func()
end

-- A confirmation for the previous version must leave the edited placement intact.
settings.enabled = false
Add("Panel")
Editor().remove.func()
local edit = Editor()
edit.offsets.columns[1].set(nil, "20")
edit.apply.func()
accept()
assert(settings.entries.Panel and settings.entries.Panel.x == 20, "removed the replacement placement")

local combat, listener = false
function InCombatLockdown() return combat end
function CreateFrame()
	listener = {
		SetScript = function(self, _, handler) self.dispatch = handler end,
		RegisterEvent = function(self, event) self.events[event] = true end,
		UnregisterAllEvents = function(self) self.events = {} end,
		events = {},
	}
	return listener
end
local function Fire(event)
	assert(listener.events[event], "Missing subscription for " .. event)
	listener:dispatch(event)
end

local function Frame(relative)
	local frame = { point = relative and { "TOP", relative, "BOTTOM", 1, 2 }, extra = {} }
	function frame:IsObjectType(kind) return kind == "Frame" end
	function frame:IsProtected() return self.protected or false end
	function frame:IsAnchoringRestricted() return self.restricted or false end
	function frame:GetParent() return nil end
	function frame:GetNumPoints() return self.point and 1 + #self.extra or 0 end
	function frame:GetPoint(index)
		index = index or 1
		local anchor = index == 1 and self.point or self.extra[index - 1]
		if anchor then return unpack(anchor, 1, 5) end
	end
	function frame:ClearAllPoints()
		self.point, self.extra = nil, {}
	end
	function frame:SetPoint(point, destination, ...)
		if destination and destination.point and destination.point[2] == self then
			error("Anchor cycle")
		end
		if not self.point or self.point[1] == point then
			self.point = { point, destination, ... }
		else
			self.extra[#self.extra + 1] = { point, destination, ... }
		end
	end
	return frame
end

-- A protected original destination defers restoration. A Profile switch supersedes the removal.
UIParent = Frame()
function UIParent:GetHeight() return 1080 end
function UIParent:IsVisible() return true end
local original = Frame(UIParent)
original.protected = true
Panel = Frame(original)
settings.enabled = true
CUI:UpdateMoveFrames()
assert(Panel.point[4] == 20)
combat = true
Editor().remove.func()
accept()
assert(not settings.entries.Panel)
assert(Panel.point[4] == 20, "restored a protected anchor in combat")
CUI.db.profile = Profile()
Add("Panel")
assert(CUI:GetFramePlacementStatus("Panel") == "Waiting for combat to end")
combat = false
Fire("PLAYER_REGEN_ENABLED")
assert(Panel.point[4] == 0)
assert(CUI:GetFramePlacementStatus("Panel") == "Applied")

-- Replacing an anchor to a protected frame must also wait for combat to end.
local function AnchorTo(name)
	local editor = Editor()
	editor.kind.set(nil, "named")
	editor = Editor()
	editor.destination.set(nil, name)
	editor.apply.func()
end
Target = Frame(UIParent)
Target.protected = true
AnchorTo("Target")
assert(Panel.point[2] == Target)
combat = true
Editor().kind.set(nil, "screen")
Editor().apply.func()
assert(Panel.point[2] == Target, "detached a protected destination during combat")
combat = false
Fire("PLAYER_REGEN_ENABLED")
assert(Panel.point[2] == UIParent)

-- Renaming restores the old frame while the new placement waits for its destination.
local current = CUI.db.profile.moveFrames
Renamed = Frame(UIParent)
Editor().name.set(nil, "Renamed")
AnchorTo("Late")
assert(not current.entries.Panel and current.entries.Renamed)
assert(Panel.point[2] == original)
assert(CUI:GetFramePlacementStatus("Renamed") == "Waiting for Late")
Late = Frame(UIParent)
Fire("ADDON_LOADED")
assert(Renamed.point[2] == Late)
assert(CUI:GetFramePlacementStatus("Renamed") == "Applied")

-- A failed SetPoint rolls back the live frame without losing the saved edit.
local setPoint = Renamed.SetPoint
function Renamed:SetPoint(point, relative, ...)
	if relative == Target then error("Cannot anchor") end
	setPoint(self, point, relative, ...)
end
AnchorTo("Target")
assert(CUI:GetFramePlacementStatus("Renamed") == "Unable to anchor safely")
assert(current.entries.Renamed.destination == "Target" and Renamed.point[2] == Late)
Renamed.SetPoint = setPoint
Fire("PLAYER_ENTERING_WORLD")
assert(Renamed.point[2] == Target)

-- The destination is itself moved. Invalid edits leave both placements intact.
Add("Target")
local prior = current.entries.Target
AnchorTo("Renamed")
assert(Editor().error.name:find("cycle"))
assert(current.entries.Target == prior)
Editor().kind.set(nil, "screen")
Editor().name.set(nil, "Renamed")
Editor().apply.func()
assert(Editor().error.name:find("already"))
assert(current.entries.Target == prior)
Editor().name.set(nil, "Target")
Editor().offsets.columns[1].set(nil, "1e999")
Editor().apply.func()
assert(Editor().error.name:find("finite"))
assert(Editor().offsets.columns[1].get() == "1e999" and current.entries.Target == prior)
Editor().cancel.func()

-- A delayed list removal cannot delete the matching name in a different Profile.
local row = CUI:GetMoveFramesPage().rows.framePlacementRows[2]
row.remove()
Cancel()
assert(current.entries.Target == prior)
row.remove()
local stale = accept
CUI.db.profile = Profile()
CUI:UpdateMoveFrames()
assert(Renamed.point[1] == "TOP" and Target.point[1] == "TOP")
Add("Target")
stale()
assert(CUI.db.profile.moveFrames.entries.Target and current.entries.Target == prior)
CUI.db.profile.moveFrames.enabled = false
CUI:UpdateMoveFrames()
assert(Target.point[1] == "TOP" and not next(listener.events))

-- First enable must also avoid detaching protected original anchors.
combat = true
CUI.db.profile.moveFrames.enabled = true
Add("Panel")
assert(Panel.point[2] == original)
combat = false
Fire("PLAYER_REGEN_ENABLED")
assert(Panel.point[2] == UIParent)
Restricted = Frame(UIParent)
Restricted.restricted = true
AnchorTo("Restricted")
assert(Editor().error.name == "Restricted is restricted")
assert(Panel.point[2] == UIParent)
Editor().cancel.func()

-- Reverse a pair of linked anchors in both directions so restoration order cannot matter.
for _, child in ipairs({ "LeftPanel", "RightPanel" }) do
	CUI.db.profile = Profile()
	CUI:UpdateMoveFrames()
	LeftPanel, RightPanel = Frame(UIParent), Frame(UIParent)
	local base = child == "LeftPanel" and "RightPanel" or "LeftPanel"
	_G[child]:SetPoint("TOP", _G[base], "BOTTOM", 1, 2)
	Add(child)
	Add(base)
	AnchorTo(child)
	assert(_G[base].point[2] == _G[child] and _G[child].point[2] == UIParent)
	CUI.db.profile.moveFrames.enabled = false
	CUI:UpdateMoveFrames()
	assert(_G[base].point[2] == UIParent)
	assert(_G[child].point[2] == _G[base], "disable left " .. child .. " on the screen root")
end

local function Row(name)
	for _, row in ipairs(CUI:GetMoveFramesPage().rows.framePlacementRows) do
		if row.name == name then return row end
	end
	error("Missing placement for " .. name)
end

local function Disable(name)
	Row(name).edit()
	Editor().enabled.set(nil, false)
	Editor().apply.func()
end

local function MoveToScreen(name, x, y)
	Row(name).edit()
	Editor().kind.set(nil, "screen")
	Editor().offsets.columns[1].set(nil, tostring(x))
	Editor().offsets.columns[2].set(nil, tostring(y))
	Editor().apply.func()
end

local function CheckAnchor(frame, index, point, relative, relativePoint, x, y)
	local actual, destination, anchor, offsetX, offsetY = frame:GetPoint(index)
	assert(actual == point and destination == relative and anchor == relativePoint and offsetX == x and offsetY == y,
		"Wrong point, destination or offsets for anchor " .. index)
end

-- Child's original anchors would create a cycle until Base moves away.
CUI.db.profile = Profile()
Base = Frame(UIParent)
Child = Frame(Base)
Add("Child")
Add("Base")
AnchorTo("Child")
Disable("Child")
assert(Child.point[2] == UIParent and Base.point[2] == Child)
assert(Row("Child").getDetail():find("Restore blocked by anchor cycle"), Row("Child").getDetail())
MoveToScreen("Base", 30, -45)
CheckAnchor(Base, 1, "CENTER", UIParent, "CENTER", 30, -45)
CheckAnchor(Child, 1, "TOP", Base, "BOTTOM", 1, 2)
assert(Row("Child").getDetail():find("Disabled"))

-- A restricted original destination must not replace the usable placement.
Child:SetPoint("RIGHT", Base, "LEFT", -14, 8)
Row("Child").edit()
Editor().enabled.set(nil, true)
Editor().apply.func()
Base.restricted = true
Disable("Child")
CheckAnchor(Child, 1, "CENTER", UIParent, "CENTER", 0, 0)
assert(Row("Child").getDetail():find("Restore blocked by restricted frame"))
Base.restricted = false
MoveToScreen("Base", -10, 15)
assert(Child:GetNumPoints() == 2)
CheckAnchor(Child, 1, "TOP", Base, "BOTTOM", 1, 2)
CheckAnchor(Child, 2, "RIGHT", Base, "LEFT", -14, 8)

-- A missing point during capture must not cost the frame its original anchors.
local readPoint = Child.GetPoint
function Child:GetPoint(index)
	if index ~= 2 then return readPoint(self, index) end
end
Row("Child").edit()
Editor().enabled.set(nil, true)
Editor().apply.func()
assert(Child:GetNumPoints() == 2, "moved a frame without a complete original layout")
assert(Row("Child").getDetail():find("Unable to anchor safely"))
Child.GetPoint = readPoint

-- Both restorations depend on the same edit in a reversed three-frame chain.
local function ReverseChain(order)
	CUI.db.profile = Profile()
	CUI:UpdateMoveFrames()
	Base = Frame(UIParent)
	Middle = Frame(Base)
	Child = Frame(Middle)
	Child:SetPoint("RIGHT", Middle, "LEFT", -14, 8)
	for _, name in ipairs(order) do Add(name) end
	MoveToScreen("Child", 10, 20)
	MoveToScreen("Child", 25, -5)
	Row("Middle").edit()
	AnchorTo("Child")
	Row("Base").edit()
	AnchorTo("Middle")
	Disable("Middle")
end

local function CheckRestoredChain()
	CheckAnchor(Middle, 1, "TOP", Base, "BOTTOM", 1, 2)
	assert(Child:GetNumPoints() == 2)
	CheckAnchor(Child, 1, "TOP", Middle, "BOTTOM", 1, 2)
	CheckAnchor(Child, 2, "RIGHT", Middle, "LEFT", -14, 8)
end

for _, order in ipairs({ { "Base", "Middle", "Child" }, { "Child", "Middle", "Base" } }) do
	ReverseChain(order)
	Disable("Child")
	Unrelated = Frame(UIParent)
	Add("Unrelated")
	MoveToScreen("Unrelated", 14, 30)
	CheckAnchor(Unrelated, 1, "CENTER", UIParent, "CENTER", 14, 30)
	CheckAnchor(Child, 1, "CENTER", UIParent, "CENTER", 25, -5)
	assert(Row("Middle").getDetail():find("Restore blocked by anchor cycle"))
	assert(Row("Child").getDetail():find("Restore blocked by anchor cycle"))
	MoveToScreen("Base", -50, 20)
	CheckRestoredChain()
	assert(Row("Middle").getDetail():find("Disabled") and Row("Child").getDetail():find("Disabled"))
end

-- Even a placement that no longer has a row must keep its pending originals.
for _, action in ipairs({ "remove", "rename", "disable master" }) do
	ReverseChain({ "Base", "Middle", "Child" })
	if action == "disable master" then
		CUI.db.profile.moveFrames.enabled = false
		CUI:UpdateMoveFrames()
		CheckAnchor(Base, 1, "TOP", UIParent, "BOTTOM", 1, 2)
		assert(not next(listener.events))
	else
		if action == "remove" then
			Row("Child").remove()
			accept()
		else
			NewChild = Frame(UIParent)
			Row("Child").edit()
			Editor().name.set(nil, "NewChild")
			Editor().apply.func()
			CheckAnchor(NewChild, 1, "CENTER", UIParent, "CENTER", 25, -5)
		end
		assert(not CUI.db.profile.moveFrames.entries.Child)
		CheckAnchor(Child, 1, "CENTER", UIParent, "CENTER", 25, -5)
		MoveToScreen("Base", 4, 9)
	end
	CheckRestoredChain()
end

-- Rejecting the second original anchor rolls back the first. A status refresh
-- after recovery updates the rendered row without disturbing an unrelated draft.
local client = require("tests.allied_blacklist").NewClient("Tester")
local env = client.env
env.Window = Frame(UIParent)
env.Window:SetPoint("RIGHT", UIParent, "LEFT", -14, 8)
env.Other = Frame(UIParent)
local window = require("tests.settings_window")(client)
client.options.args.tweaks.args.moveFrames.args.enabled.set(nil, true)
client.addon:SelectOptionsTab("tweaks", "moveFrames")
local function AddFrame(name)
	window:Click(window:Button("Add frame"))
	local input = window:Sibling("Frame to move", "EditBox")
	input:SetFocus()
	input:SetText(name)
	input:ClearFocus()
	window:Click(window:Button("Apply"))
end
AddFrame("Other")
AddFrame("Window")
local place = env.Window.SetPoint
function env.Window:SetPoint(point, ...)
	if point == "RIGHT" then error("Rejected second original anchor") end
	place(self, point, ...)
end
window:Click(window:Sibling("Enable this placement", "Button"))
window:Click(window:Button("Apply"))
assert(env.Window:GetNumPoints() == 1)
CheckAnchor(env.Window, 1, "CENTER", UIParent, "CENTER", 0, 0)
local label = client.addon:ColorText("ffffbd68", "Window") .. " to Screen · "
assert(window:FindLabel(label .. "Could not restore previous anchors"))
window:Click(window:Button("Add frame"))
local input = window:Sibling("Frame to move", "EditBox")
input:SetFocus()
input:SetText("Unfinished")
env.Window.SetPoint = place
client:Fire("PLAYER_ENTERING_WORLD")
assert(window:FindLabel(label .. "Disabled"))
assert(env.GetCurrentKeyBoardFocus() == input and input:GetText() == "Unfinished")
CheckAnchor(env.Window, 1, "TOP", UIParent, "BOTTOM", 1, 2)
CheckAnchor(env.Window, 2, "RIGHT", UIParent, "LEFT", -14, 8)

print("Move Frames tests passed")
