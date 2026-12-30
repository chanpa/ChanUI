-- Run from the addon root with lua5.1 tests/deferred_placements.lua and the AceDB test libraries.
local H = require("tests.allied_blacklist")
local OpenWindow = require("tests.settings_window")
local frames = require("tests.placement_frames")
local Frame, CheckAnchor = frames.Frame, frames.CheckAnchor

local function SetMaster(client, value)
	client.options.args.tweaks.args.moveFrames.args.enabled.set(nil, value)
	client.addon:RefreshOptionsWindow()
end

local function NewEditor()
	local client = H.NewClient("Reviewer", nil, nil, nil, { realAceDB = true })
	local env = client.env
	env.UIParent = Frame()
	function env.UIParent:GetHeight() return 1080 end
	function env.UIParent:IsVisible() return true end
	function env.InCombatLockdown() return client.combat end
	function env.strtrim(text) return text:match("^%s*(.-)%s*$") end
	local window = OpenWindow(client)
	SetMaster(client, true)
	client.addon:SelectOptionsTab("tweaks", "moveFrames")
	return client, env, window
end

local function Save(client, name, destination, enabled)
	local page = client.addon:GetMoveFramesPage()
	local action = page.add.func
	for _, row in ipairs(page.rows.framePlacementRows) do
		if row.name == name then action = row.edit end
	end
	action()
	local _, editor = client.addon:GetMoveFramesPage()
	editor.name.set(nil, name)
	editor.kind.set(nil, destination and "named" or "screen")
	_, editor = client.addon:GetMoveFramesPage()
	if destination then editor.destination.set(nil, destination) end
	editor.enabled.set(nil, enabled ~= false)
	editor.apply.func()
end

local function CheckRow(window, name, destination, status)
	local label = "|cffffbd68" .. name .. "|r to " .. (destination or "Screen") .. " · " .. status
	assert(window:FindLabel(label), "Missing saved row " .. label)
end

local function LinkedFrames()
	local client, env, window = NewEditor()
	env.Base = Frame(env.UIParent)
	env.Child = Frame(env.Base)
	env.Original = Frame(env.UIParent)
	env.Child:SetPoint("RIGHT", env.Original, "LEFT", -18, 19)
	env.Current = Frame(env.UIParent)
	Save(client, "Child", "Current")
	Save(client, "Base", "Child")
	return client, env, window
end

local function CheckRestored(env)
	CheckAnchor(env.Child, 1, "TOP", env.Base, "BOTTOM", 1, 2)
	CheckAnchor(env.Child, 2, "RIGHT", env.Original, "LEFT", -18, 19)
end

local function ProtectedAnchor(protected)
	local client, env, window = LinkedFrames()
	env.Target = Frame(env.UIParent)
	env[protected].protected = true
	client.combat = true
	local childChanges, baseChanges = env.Child.changes, env.Base.changes
	Save(client, "Child", "Current", false)
	Save(client, "Base", "Target")
	CheckRow(window, "Child", "Current", protected == "Target" and "Restore blocked by anchor cycle" or "Waiting for combat to end")
	CheckAnchor(env.Child, 1, "CENTER", env.Current, "CENTER", 0, 0)
	assert(env.Child.changes == childChanges, "Disturbed Child during combat with protected " .. protected)
	if protected == "Child" or protected == "Target" then
		CheckRow(window, "Base", "Target", "Waiting for combat to end")
		CheckAnchor(env.Base, 1, "CENTER", env.Child, "CENTER", 0, 0)
		assert(env.Base.changes == baseChanges, "Disturbed Base during combat with protected " .. protected)
	else
		CheckRow(window, "Base", "Target", "Applied")
	end
	client.combat = false
	client:Fire("PLAYER_REGEN_ENABLED")
	CheckAnchor(env.Base, 1, "CENTER", env.Target, "CENTER", 0, 0)
	CheckRestored(env)
	CheckRow(window, "Child", "Current", "Disabled")
	CheckRow(window, "Base", "Target", "Applied")
end

local function SupersededInCombat(action)
	local client, env, window = LinkedFrames()
	env.Latest, env.Obsolete = Frame(env.UIParent), Frame(env.UIParent)
	if action == "switch" or action == "copy" then
		client:SwitchProfile("Second")
		SetMaster(client, true)
		Save(client, "Base", "Latest")
		client:SwitchProfile("Default")
	end

	local usedObsolete = false
	local place = env.Base.SetPoint
	function env.Base:SetPoint(point, relative, ...)
		if relative == env.Obsolete then usedObsolete = true end
		place(self, point, relative, ...)
	end
	env.Base.protected = true
	client.combat = true
	Save(client, "Child", "Current", false)
	Save(client, "Base", "Obsolete")
	CheckRow(window, "Base", "Obsolete", "Waiting for combat to end")
	if action == "edit" then
		Save(client, "Base", "Latest")
	elseif action == "remove" then
		local _, editor = client.addon:GetMoveFramesPage()
		editor.remove.func()
		client.accept()
	elseif action == "disable" then
		SetMaster(client, false)
	elseif action == "switch" then
		client:SwitchProfile("Second")
	elseif action == "copy" then
		client:CopyProfile("Second")
	elseif action == "reset" then
		client:ResetProfile()
	end
	CheckAnchor(env.Base, 1, "CENTER", env.Child, "CENTER", 0, 0)
	CheckAnchor(env.Child, 1, "CENTER", env.Current, "CENTER", 0, 0)
	client.combat = false
	client:Fire("PLAYER_REGEN_ENABLED")
	CheckRestored(env)
	if action == "edit" or action == "switch" or action == "copy" then
		CheckAnchor(env.Base, 1, "CENTER", env.Latest, "CENTER", 0, 0)
		CheckRow(window, "Base", "Latest", "Applied")
	else
		CheckAnchor(env.Base, 1, "TOP", env.UIParent, "BOTTOM", 1, 2)
	end
	client:Fire("PLAYER_REGEN_ENABLED")
	client:Fire("ADDON_LOADED", "Unrelated")
	assert(not usedObsolete, "Applied an obsolete placement after " .. action)
	if action == "disable" then
		CheckRow(window, "Base", "Obsolete", "Master switch off")
		SetMaster(client, true)
		CheckAnchor(env.Base, 1, "CENTER", env.Obsolete, "CENTER", 0, 0)
		CheckRow(window, "Child", "Current", "Disabled")
	end
end

local function MissingDestination()
	local client, env, window = LinkedFrames()
	Save(client, "Child", "Current", false)
	Save(client, "Base", "Late")
	CheckRow(window, "Base", "Late", "Waiting for Late")
	env.Late = client.secret
	client:Fire("ADDON_LOADED", "Restricted")
	CheckRow(window, "Base", "Late", "Late is restricted")
	CheckAnchor(env.Base, 1, "CENTER", env.Child, "CENTER", 0, 0)
	env.Late = nil
	client:Fire("ADDON_LOADED", "Removed")
	CheckRow(window, "Base", "Late", "Waiting for Late")
	env.Late = Frame(env.UIParent)
	client:Fire("ADDON_LOADED", "LatePanel")
	CheckAnchor(env.Base, 1, "CENTER", env.Late, "CENTER", 0, 0)
	CheckRestored(env)
	CheckRow(window, "Base", "Late", "Applied")
	CheckRow(window, "Child", "Current", "Disabled")
end

local function RejectedDestination()
	local client, env, window = LinkedFrames()
	Save(client, "Child", "Current", false)
	Save(client, "Base", "Obsolete")
	Save(client, "Base", "Late")
	CheckRow(window, "Base", "Late", "Waiting for Late")
	window:Click(window:Button("Add frame"))
	local input = window:Sibling("Frame to move", "EditBox")
	input:SetFocus()
	input:SetText("Unfinished")

	local rejected = Frame(env.UIParent)
	local place = env.Base.SetPoint
	function env.Base:SetPoint(point, relative, ...)
		if relative == rejected then error("Rejected new destination") end
		place(self, point, relative, ...)
	end
	env.Late = rejected
	client:Fire("ADDON_LOADED", "LatePanel")
	CheckRow(window, "Base", "Late", "Unable to anchor safely")
	CheckRow(window, "Child", "Current", "Restore blocked by anchor cycle")
	CheckAnchor(env.Base, 1, "CENTER", env.Child, "CENTER", 0, 0)
	CheckAnchor(env.Child, 1, "CENTER", env.Current, "CENTER", 0, 0)
	local changes = env.Base.changes
	env.Obsolete = Frame(env.UIParent)
	client:Fire("ADDON_LOADED", "ObsoletePanel")
	assert(env.Base.changes == changes, "An unrelated load disturbed a failed placement")
	env.Late = Frame(env.UIParent)
	client:Fire("ADDON_LOADED", "Replacement")
	CheckAnchor(env.Base, 1, "CENTER", env.Late, "CENTER", 0, 0)
	CheckRestored(env)
	CheckRow(window, "Base", "Late", "Applied")
	CheckRow(window, "Child", "Current", "Disabled")
	changes = env.Base.changes + env.Child.changes
	client:Fire("ADDON_LOADED", "Other")
	client:Fire("PLAYER_REGEN_ENABLED")
	client:Fire("PLAYER_ENTERING_WORLD")
	assert(env.Base.changes + env.Child.changes == changes, "Repeated events moved a settled layout")
	assert(env.GetCurrentKeyBoardFocus() == input and input:GetText() == "Unfinished")
end

local function RejectedRestoreAfterCombat()
	local client, env, window = LinkedFrames()
	env.Child.protected = true
	client.combat = true
	Save(client, "Child", "Current", false)
	Save(client, "Base", "Child", false)
	local place = env.Child.SetPoint
	function env.Child:SetPoint(point, ...)
		if point == "RIGHT" then error("Rejected second original anchor") end
		place(self, point, ...)
	end
	client.combat = false
	client:Fire("PLAYER_REGEN_ENABLED")
	CheckAnchor(env.Base, 1, "TOP", env.UIParent, "BOTTOM", 1, 2)
	CheckAnchor(env.Child, 1, "CENTER", env.Current, "CENTER", 0, 0)
	CheckRow(window, "Child", "Current", "Could not restore previous anchors")

	-- No other placement is active to keep listening for recovery.
	env.Child.SetPoint = place
	client:Fire("PLAYER_ENTERING_WORLD")
	CheckRestored(env)
	CheckRow(window, "Child", "Current", "Disabled")
end

local function LinkedReplacement()
	local client, env, window = LinkedFrames()
	local first, replacement = env.Child, Frame(env.Base)
	replacement:SetPoint("LEFT", env.Original, "RIGHT", 12, 8)
	client.combat = true
	env.Original.protected = true
	env.Child = replacement
	client:Fire("ADDON_LOADED", "Replacement")
	CheckRow(window, "Child", "Current", "Waiting for combat to end")
	CheckAnchor(first, 1, "CENTER", env.Current, "CENTER", 0, 0)
	CheckAnchor(env.Base, 1, "CENTER", first, "CENTER", 0, 0)
	CheckAnchor(env.Child, 2, "LEFT", env.Original, "RIGHT", 12, 8)

	client.combat = false
	client:Fire("PLAYER_REGEN_ENABLED")
	CheckRow(window, "Base", "Child", "Applied")
	CheckRow(window, "Child", "Current", "Applied")
	CheckAnchor(first, 1, "TOP", env.Base, "BOTTOM", 1, 2)
	CheckAnchor(first, 2, "RIGHT", env.Original, "LEFT", -18, 19)
	CheckAnchor(env.Base, 1, "CENTER", env.Child, "CENTER", 0, 0)
	CheckAnchor(env.Child, 1, "CENTER", env.Current, "CENTER", 0, 0)
	SetMaster(client, false)
	CheckAnchor(env.Child, 1, "TOP", env.Base, "BOTTOM", 1, 2)
	CheckAnchor(env.Child, 2, "LEFT", env.Original, "RIGHT", 12, 8)
end

local function ReplacementChain(block)
	local client, env, window = NewEditor()
	env.Base, env.Current = Frame(env.UIParent), Frame(env.UIParent)
	env.Middle = Frame(env.Base)
	local first = Frame(env.Middle)
	env.Child = first
	Save(client, "Child", "Current")
	Save(client, "Middle", "Child")
	Save(client, "Base", "Middle")

	env.Child = Frame(env.Middle)
	env.Child:SetPoint("RIGHT", env.UIParent, "LEFT", -9, 8)
	if block == "combat" then client.combat, env.UIParent.protected = true, true end
	if block == "restricted" then env.UIParent.restricted = true end
	client:Fire("ADDON_LOADED", "Replacement")
	if block then
		CheckAnchor(first, 1, "CENTER", env.Current, "CENTER", 0, 0)
		CheckAnchor(env.Middle, 1, "CENTER", first, "CENTER", 0, 0)
		CheckAnchor(env.Base, 1, "CENTER", env.Middle, "CENTER", 0, 0)
		CheckRow(window, "Base", "Middle", block == "combat" and "Waiting for combat to end"
			or "Restore blocked by restricted frame")
		client.combat, env.UIParent.restricted = false, false
		client:Fire(block == "combat" and "PLAYER_REGEN_ENABLED" or "PLAYER_ENTERING_WORLD")
	end
	CheckAnchor(first, 1, "TOP", env.Middle, "BOTTOM", 1, 2)
	CheckAnchor(env.Child, 1, "CENTER", env.Current, "CENTER", 0, 0)
	CheckAnchor(env.Middle, 1, "CENTER", env.Child, "CENTER", 0, 0)
	CheckAnchor(env.Base, 1, "CENTER", env.Middle, "CENTER", 0, 0)
	CheckRow(window, "Child", "Current", "Applied")
	CheckRow(window, "Middle", "Child", "Applied")
	CheckRow(window, "Base", "Middle", "Applied")
	SetMaster(client, false)
	CheckAnchor(env.Child, 1, "TOP", env.Middle, "BOTTOM", 1, 2)
	CheckAnchor(env.Child, 2, "RIGHT", env.UIParent, "LEFT", -9, 8)
	CheckAnchor(env.Middle, 1, "TOP", env.Base, "BOTTOM", 1, 2)
	CheckAnchor(env.Base, 1, "TOP", env.UIParent, "BOTTOM", 1, 2)
end

local function EditedChain(base, middle)
	local client, env, window = NewEditor()
	env.Current, env[base] = Frame(env.UIParent), Frame(env.UIParent)
	env[middle] = Frame(env[base])
	local old = Frame(env[middle])
	env.Child = old
	Save(client, "Child", "Current")
	Save(client, middle, "Child")
	Save(client, base, middle)
	client.combat, env[base].protected = true, true
	Save(client, base, "Child")
	CheckRow(window, base, "Child", "Waiting for combat to end")
	env.Child = Frame(env[middle])
	client:Fire("ADDON_LOADED", "ChildReplacement")
	CheckAnchor(env[base], 1, "CENTER", env[middle], "CENTER", 0, 0)
	client.combat = false
	client:Fire("PLAYER_REGEN_ENABLED")
	CheckAnchor(old, 1, "TOP", env[middle], "BOTTOM", 1, 2)
	CheckAnchor(env.Child, 1, "CENTER", env.Current, "CENTER", 0, 0)
	for _, name in ipairs({ base, middle }) do
		CheckAnchor(env[name], 1, "CENTER", env.Child, "CENTER", 0, 0)
		CheckRow(window, name, "Child", "Applied")
	end
end

EditedChain("Panel", "Parent")
EditedChain("Parent", "Panel")
ReplacementChain()
ReplacementChain("combat")
ReplacementChain("restricted")
for _, action in ipairs({ "edit", "remove", "disable", "switch", "copy", "reset" }) do SupersededInCombat(action) end
for _, protected in ipairs({ "Child", "Current", "Original", "Target" }) do ProtectedAnchor(protected) end
LinkedReplacement()
MissingDestination()
RejectedDestination()
RejectedRestoreAfterCombat()
print("Deferred Frame Placement tests passed")
