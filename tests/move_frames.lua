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
	local frame = { point = { "TOP", relative, "BOTTOM", 1, 2 } }
	function frame:IsObjectType(kind) return kind == "Frame" end
	function frame:IsProtected() return self.protected or false end
	function frame:GetParent() return nil end
	function frame:GetNumPoints() return self.point and 1 or 0 end
	function frame:GetPoint() return unpack(self.point, 1, 5) end
	function frame:ClearAllPoints() self.point = nil end
	function frame:SetPoint(point, destination, ...)
		if destination and destination.point and destination.point[2] == self then
			error("Anchor cycle")
		end
		self.point = { point, destination, ... }
	end
	return frame
end

-- A protected original destination defers restoration. A Profile switch supersedes the removal.
UIParent = Frame()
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
function Restricted:IsAnchoringRestricted() return true end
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
print("Move Frames tests passed")
