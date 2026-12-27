-- Run from the addon root with lua5.1 tests/profile_reset.lua and the AceDB test libraries.
local H = require("tests.allied_blacklist")
local OpenWindow = require("tests.settings_window")
local Equal = H.Equal

local function Profiles(client)
	local window = OpenWindow(client)
	client.addon:SelectOptionsTab("profiles")
	return window
end

local function RequestReset(client, window, name)
	window:Click(window:RowButton(name, "Reset"))
	Equal(client.popup, "CHANUI_RESET_PROFILE", "Profile reset requires confirmation")
	Equal(client.popupText, name, "Confirmation names the selected Profile")
	return client.accept
end

local function InactiveResetStaysQuiet()
	local client = H.NewClient("Reviewer", nil, nil, nil, { realAceDB = true })
	local db = client.addon.db
	client:SwitchProfile("Dormant")
	H.EnableBlacklist(client, true)
	client.options.args.blacklist.args.monitoring.args.sound.set(nil, "Test Alert")
	H.SaveEntry(client, "Scout-HomeRealm", "Inactive reason")
	client:SwitchProfile("Default")
	client.units.party1 = { "Scout", "HomeRealm" }
	local window = Profiles(client)
	local changes = {}
	db.RegisterCallback(changes, "OnProfileChanged", function(_, _, name)
		changes[#changes + 1] = name
	end)
	RequestReset(client, window, "Dormant")()
	Equal(#client.messages, 0, "Dormant must never print its party reminder")
	Equal(#client.sounds, 0, "Dormant must never sound its alert")
	Equal(table.concat(changes, ", "), "", "No temporary Profile switch")
	Equal(db:GetCurrentProfile(), "Default", "Default remains selected")
	assert(not window:RowButton("Default", "Current"):IsEnabled())
	window:Click(window:RowButton("Dormant", "Make current"))
	Equal(db:GetCurrentProfile(), "Dormant", "Reset Profile is selectable")
	Equal(H.FindEntry(client, "Scout"), nil, "Inactive report was removed")
	Equal(client.options.args.blacklist.args.monitoring.args.active.get(), false, "Blacklist starts off")
end

local function EachCharacterKeepsItsProfile()
	local function Login(name, saved)
		return H.NewClient(name, nil, nil, nil, { realAceDB = true, savedVariables = saved })
	end
	local alt = Login("Alt")
	alt:SwitchProfile("Dormant")
	alt.options.args.tweaks.args.staticPopup.args.dialogList.removeItem(1)
	H.EnableBlacklist(alt, true)
	local main = Login("Reviewer", alt:Logout())
	local window = Profiles(main)
	local input = window:FindLabel("New profile name"):GetParent()
	input:SetText("Main")
	input:GetScript("OnTextChanged")(input, true)
	window:Click(window:Button("New profile"))
	H.SaveEntry(main, "Sentinel-HomeRealm", "Keep this")
	local accept = RequestReset(main, window, "Dormant")
	input = window:FindLabel("New profile name"):GetParent()
	input:SetFocus()
	input:SetText("Work in progress")
	input:GetScript("OnTextChanged")(input, true)
	accept()
	Equal(main.env.GetCurrentKeyBoardFocus(), input, "Keep editing a new Profile name")
	Equal(input:GetText(), "Work in progress", "Keep the new Profile draft")
	input:ClearFocus()
	main:RunTimers(0)
	Equal(input:GetText(), "Work in progress", "Refreshing the rows leaves the draft intact")
	main = Login("Reviewer", main:Logout())
	Equal(main.addon.db:GetCurrentProfile(), "Main", "Creator keeps the new Profile after reload")
	Equal(H.FindEntry(main, "Sentinel").personal.reason, "Keep this", "Current report survives")
	alt = Login("Alt", main:Logout())
	Equal(alt.addon.db:GetCurrentProfile(), "Dormant", "Another character still selects the reset Profile")
	Equal(alt.options.args.blacklist.args.monitoring.args.active.get(), false, "Reset applies on the next login")
	local dialogs = alt.options.args.tweaks.args.staticPopup.args.dialogList.getItems()
	Equal(table.concat(dialogs, ","), "REPLACE_TRADESKILL_ENCHANT,CONFIRM_RESET_INSTANCES", "Reset restores initial suggestions")
	window = Profiles(alt)
	window:Click(window:RowButton("Main", "Make current"))
	alt = Login("Alt", alt:Logout())
	Equal(alt.addon.db:GetCurrentProfile(), "Main", "An explicit switch also survives reload")
end

local function OnlyTheResetProfileLosesSharing()
	local network = H.NewGuildNetwork()
	local reporter = network:AddClient("Reporter", { realAceDB = true })
	local peer = network:AddClient("Peer", { realAceDB = true })
	local function ShareBoth(client)
		H.EnableBlacklist(client, true)
		H.Share(client, true)
		local options = client.options.args.killOnSight.args
		options.monitoring.args.active.set(nil, true)
		options.guildSync.args.enabled.set(nil, true)
	end
	ShareBoth(peer)
	reporter:SwitchProfile("Dormant")
	ShareBoth(reporter)
	reporter.addon:AddKillOnSightEntry("Secret", "character", "Private target")
	H.SaveEntry(reporter, "Scout-HomeRealm", "Private report")
	reporter:SwitchProfile("Default")
	ShareBoth(reporter)
	network:Advance(20)
	reporter.addon:AddKillOnSightEntry("Sentinel", "character", "Current target")
	H.SaveEntry(reporter, "Medic-HomeRealm", "Current report")
	reporter.units.party1 = { "Medic", "HomeRealm" }
	reporter:Fire("GROUP_ROSTER_UPDATE")
	Equal(#reporter.messages, 1, "Default issues one reminder")
	local window = Profiles(reporter)
	RequestReset(reporter, window, "Dormant")()
	reporter:Fire("GROUP_ROSTER_UPDATE")
	Equal(#reporter.messages, 1, "Reset preserves continuous presence")
	for tick = 1, 80 do
		network:Advance(1)
		Equal(H.FindEntry(peer, "Scout"), nil, "No private report at tick " .. tick)
		for _, target in ipairs(peer.addon:GetKillOnSightEntries()) do
			Equal(target.reason, "Current target", "Only the current Kill List can reach the peer")
		end
	end
	Equal(peer.addon:GetKillOnSightEntries()[1].reason, "Current target", "Current Kill List still publishes")
	Equal(H.FindEntry(peer, "Medic").contributions[1].reason, "Current report", "Current Blacklist still publishes")
	window:Click(window:RowButton("Dormant", "Make current"))
	Equal(reporter.options.args.killOnSight.args.monitoring.args.active.get(), false, "Kill on Sight starts off")
	Equal(#reporter.addon:GetKillOnSightEntries(), 0, "Dormant's Kill List is empty")
	Equal(reporter.options.args.killOnSight.args.guildSync.args.enabled.get(), false, "Reset clears Kill List approval")
	Equal(reporter.options.args.blacklist.args.guildSync.args.enabled.get(), false, "Reset clears Blacklist approval")
end

local function StaleConfirmationsCannotAffectOtherProfiles()
	local client = H.NewClient("Reviewer", nil, nil, nil, { realAceDB = true })
	local db = client.addon.db
	client:SwitchProfile("Dormant")
	H.SaveEntry(client, "Scout-HomeRealm", "Source")
	client:SwitchProfile("Default")
	local window = Profiles(client)
	RequestReset(client, window, "Dormant")
	client.env.StaticPopup_Hide(client.popup) -- Cancel.
	local obsolete = RequestReset(client, window, "Dormant")
	window:Click(window:RowButton("Dormant", "Make current"))
	Equal(client.popup, nil, "Switch dismisses the reset confirmation")
	obsolete()
	Equal(H.FindEntry(client, "Scout").personal.reason, "Source", "Cancel and stale reset leave the Profile untouched")
	window:Click(window:RowButton("Default", "Make current"))
	local oldReset = RequestReset(client, window, "Dormant")
	window:Click(window:RowButton("Dormant", "Delete"))
	local oldDelete = client.accept
	RequestReset(client, window, "Dormant")()
	oldDelete()
	assert(window:FindLabel("Dormant"), "Old deletion cannot remove a reset Profile with the same name")

	window:Click(window:RowButton("Dormant", "Delete"))
	local freshDelete = client.accept
	oldReset()
	freshDelete()
	Equal(window:FindLabel("Dormant"), nil, "Old reset cannot replace the target of a fresh deletion")

	client:SwitchProfile("Dormant")
	client:SwitchProfile("Default")
	local missing = RequestReset(client, window, "Dormant")
	db:DeleteProfile("Dormant")
	missing()
	Equal(window:FindLabel("Dormant"), nil, "Confirmation cannot recreate an unavailable target")
	Equal(db:GetCurrentProfile(), "Default", "A removed target leaves the current selection alone")
	H.EnableBlacklist(client, true)
	RequestReset(client, window, "Default")()
	Equal(client.options.args.blacklist.args.monitoring.args.active.get(), false, "A fresh active reset still works")
end

local function LivePanelsAndPlacements(combat)
	local frames = require("tests.placement_frames")
	local client = H.NewClient("Reviewer", H.NewGuildNetwork(), nil, true, { realAceDB = true })
	local addon, env = client.addon, client.env
	env.UIParent = frames.Frame()
	function env.UIParent:GetHeight() return 1080 end
	function env.UIParent:IsVisible() return true end
	function env.InCombatLockdown() return client.combat end
	function env.strtrim(text) return text:match("^%s*(.-)%s*$") end
	env.Panel = frames.Frame(env.UIParent)
	env.Panel.protected = true
	local function Place(offset)
		client.options.args.tweaks.args.moveFrames.args.enabled.set(nil, true)
		addon:GetMoveFramesPage().add.func()
		local _, editor = addon:GetMoveFramesPage()
		editor.name.set(nil, "Panel")
		editor.offsets.columns[1].set(nil, offset)
		editor.apply.func()
	end

	client:SwitchProfile("Dormant")
	client.options.args.socials.args.enableGuildlist.set(nil, true)
	Place("55")
	frames.CheckAnchor(env.Panel, 1, "CENTER", env.UIParent, "CENTER", 55, 0)
	client:SwitchProfile("Default")
	client.options.args.socials.args.enableFriendlist.set(nil, true)
	local friends, guild = client.ChanUIFriendsRootFrame, client.ChanUIGuildiesRootFrame
	client.combat = combat
	Place("22")
	local _, editor = addon:GetMoveFramesPage()
	editor.offsets.columns[1].set(nil, "87")
	local changes = env.Panel.changes
	local window = Profiles(client)
	RequestReset(client, window, "Dormant")()
	Equal(env.Panel.changes, changes, "No temporary moves or restores")
	assert(friends.shown and not guild.shown, "Default keeps its panels")
	Equal(client.ChanUIGuildiesRootFrame, guild, "Dormant's Guildlist never reopens")
	if combat then
		frames.CheckAnchor(env.Panel, 1, "TOP", env.UIParent, "BOTTOM", 1, 2)
		client.combat = false
		client:Fire("PLAYER_REGEN_ENABLED")
	end
	frames.CheckAnchor(env.Panel, 1, "CENTER", env.UIParent, "CENTER", 22, 0)
	local _, draft = addon:GetMoveFramesPage()
	Equal(draft.offsets.columns[1].get(), "87", "Current placement draft remains open")
	window:Click(window:RowButton("Dormant", "Make current"))
	frames.CheckAnchor(env.Panel, 1, "TOP", env.UIParent, "BOTTOM", 1, 2)
	Equal(#addon:GetMoveFramesPage().rows.framePlacementRows, 0, "Dormant no longer has a placement")
end

local function EditsFollowTheDisplayedProfile()
	local client = H.NewClient("Reviewer", nil, nil, nil, { realAceDB = true })
	local function FontSize()
		return client.options.args.killOnSight.args.alerts.args.font.args.size
	end
	local function Draft()
		return client.options.args.tweaks.args.staticPopup.args.dialogInput
	end
	client:SwitchProfile("Dormant")
	client:SwitchProfile("Source")
	FontSize().set(nil, 39)
	client:SwitchProfile("Default")
	local window = Profiles(client)
	local accept = RequestReset(client, window, "Dormant")
	client.addon:SelectOptionsTab("tweaks", "staticPopup")
	local input = window:Sibling("Dialog name", "EditBox")
	input:SetFocus()
	input:SetText("UNSAVED")
	accept()
	Equal(client.env.GetCurrentKeyBoardFocus(), input, "An unrelated reset leaves the editor focused")
	Equal(input:GetText(), "UNSAVED", "An unrelated reset preserves uncommitted text")
	input:ClearFocus()
	client.addon:SelectOptionsTab("profiles")

	local stale = RequestReset(client, window, "Default")
	window:Click(window:RowButton("Source", "Copy into current"))
	Equal(client.popup, nil, "Copy dismisses obsolete confirmations")
	stale()
	Equal(Draft().get(), "", "Copy clears the old draft")
	Equal(FontSize().get(), 39, "A stale reset cannot overwrite the copy")
	FontSize().set(nil, 41)
	Draft().set(nil, "DISCARD")
	window:Click(window:RowButton("Source", "Make current"))
	Equal(Draft().get(), "", "Switch clears the old draft")
	Equal(FontSize().get(), 39, "First edit to the copy leaves its source untouched")
	window:Click(window:RowButton("Default", "Make current"))
	Equal(FontSize().get(), 41, "First edit went to the displayed Profile")
	Draft().set(nil, "OLD")
	local reset = RequestReset(client, window, "Default")
	reset()
	Equal(Draft().get(), "", "Active reset discards drafts")
	Equal(FontSize().get(), 32, "Active defaults apply immediately")
	FontSize().set(nil, 42)
	reset()
	Equal(FontSize().get(), 42, "An obsolete confirmation cannot repeat an active reset")
	window:Click(window:RowButton("Source", "Make current"))
	Equal(FontSize().get(), 39, "Active reset and first edit leave the source alone")
end

InactiveResetStaysQuiet()
EachCharacterKeepsItsProfile()
OnlyTheResetProfileLosesSharing()
StaleConfirmationsCannotAffectOtherProfiles()
LivePanelsAndPlacements(false)
LivePanelsAndPlacements(true)
EditsFollowTheDisplayedProfile()
print("Profile reset checks passed")
