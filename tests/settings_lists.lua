-- Run from the addon root with lua5.1 tests/settings_lists.lua.
local fixtures = require("tests.allied_blacklist")
local Equal, Contains = fixtures.Equal, fixtures.Contains
local network = fixtures.NewGuildNetwork()
local client = network:AddClient("Reviewer", {
	realAceDB = true, beforeLoad = require("tests.ace_config"), beforeInitialize = require("tests.static_popups"),
})
local reporter = network:AddClient("Reporter")
local window, addon = client.window, client.addon

local function Control(path)
	return client:DialogWidget(path)
end

local function Type(box, text)
	box:SetFocus()
	box:SetText(text)
	local changed = box:GetScript("OnTextChanged")
	if changed then changed(box, true) end
end

local function Click(button)
	local release = window:Press(button)
	local focus = client.env.GetCurrentKeyBoardFocus()
	if focus then focus:ClearFocus() end
	release()
	client:RunTimers(0)
	client:UpdateDialog()
end

local function Open(section, page)
	client:ReadDialog()
	client.dialog:Open("ChanUI")
	client:SelectDialog(section)
	window:Open()
	addon:SelectOptionsTab(section, page)
end

local function AddKillEntry(kind, name, reason)
	local path = "killOnSight." .. kind .. "Entry."
	Type(Control(path .. "name").editbox, name)
	Type(Control(path .. "reason").editbox, reason)
	Click(Control(path .. "add").frame)
	Equal(Control(path .. "name"):GetText(), "", "Add clears the name field")
end

local function KillList()
	Open("killOnSight", "killList")
	local function Editor() return Control("killOnSight.entriesTable") end
	Equal(Editor().rows[2].name:GetText(), "No character entries", "Empty Kill List in AceConfig")
	assert(window:FindLabel("No character entries"), "Empty Kill List in /cui")
	AddKillEntry("character", "scout", "At the bridge")
	Equal(Editor().rows[2].name:GetText(), "Scout", "First click adds a character")
	assert(window:FindLabel("Scout") and window:FindLabel("At the bridge"), "Character reaches /cui")
	AddKillEntry("guild", "River Guards", "Enemy guild")
	Equal(Editor().rows[4].name:GetText(), "River Guards", "First click adds a guild")
	assert(window:FindLabel("River Guards") and window:FindLabel("Enemy guild"), "Guild reaches /cui")
	Click(Control("killOnSight.monitoring.active").frame)
	reporter.addon.db.profile.killOnSight.active = true
	for _, peer in ipairs(network.clients) do peer.addon:SetKillOnSightGuildSync(true) end
	Click(Editor().rows[2].editHit)
	local reason = Editor().rows[3].input
	Type(reason, "Crossing the river")
	reporter.addon:AddKillOnSightEntry("Scout", "character", "At the gate")
	network:Advance(30)
	client:UpdateDialog()
	Equal(client.env.GetCurrentKeyBoardFocus(), reason, "Incoming Kill List report preserves focus")
	Equal(reason:GetText(), "Crossing the river", "Incoming Kill List report preserves draft")
	client.env.LibStub("AceConfigRegistry-3.0"):NotifyChange("ChanUI")
	client:UpdateDialog()
	reason = Editor().rows[3].input
	Equal(reason:GetText(), "Crossing the river", "Ordinary registry refresh preserves the focused reason")
	Equal(client.env.GetCurrentKeyBoardFocus(), reason, "Registry refresh restores focus to the same personal entry")
	reason:ClearFocus()
	client:RunTimers(0)
	local detail = Editor().rows[3]
	Contains(detail.reason:GetText(), "you · Crossing the river", "Edited personal reason")
	Contains(detail.reason:GetText(), "Reporter-HomeRealm · At the gate", "Guild Contribution")
	assert(window:FindLabel(detail.reason:GetText()), "Both editors display both reasons")
	Type(detail.input, "")
	detail.input:ClearFocus()
	client:RunTimers(0)
	Equal(Editor().rows[3].reason:GetText(), "you\nReporter-HomeRealm · At the gate", "Clear only the personal reason")
	local stale = Editor().rows[3].input:GetScript("OnEditFocusLost")
	client.dialog:Close("ChanUI")
	client:UpdateDialog()
	Open("killOnSight", "killList")
	Type(Editor().rows[3].input, "Not committed")
	stale(Editor().rows[3].input)
	assert(not window:FindLabel("Not committed"), "A released editor cannot save a draft from another binding")
	Click(Editor().rows[3].remove)
	Click(Editor().rows[2].editHit)
	local received = Editor().rows[3]
	Equal(received.reason:GetText(), "Reporter-HomeRealm · At the gate", "Remove preserves attribution")
	assert(not received.input:IsVisible() and not received.remove:IsVisible(), "Received reports are read-only")
	assert(window:FindLabel("Reporter-HomeRealm · At the gate"), "Standalone shows the remaining report")
	local content = Editor().frame:GetParent()
	local height = content:GetHeight()
	reporter.addon:AddKillOnSightEntry("Sentinel", "character")
	network:Advance(30)
	Equal(Editor().rows[4].name:GetText(), "Sentinel", "Incoming character reaches the open editor")
	assert(content:GetHeight() > height, "The scroll area grows to fit the new entry")
end

local function Blacklist()
	Open("blacklist", "entries")
	local function Field(key) return Control("blacklist.entryForm." .. key) end
	local function Rows() return Control("blacklist.entries.rows").frame end
	local function Has(text) return window:FindLabel(text, Rows()) end
	local name = "Scout-OtherRealm"
	assert(Has("No blacklist entries.") and window:FindLabel("No blacklist entries."), "Empty Blacklist in both views")
	Type(Field("name").editbox, "Scout")
	Type(Field("reason").editbox, "Personal")
	Click(Field("save").frame)
	local errorText = "Enter a character name as Charname-Realm."
	Equal(Field("error").label:GetText(), errorText, "Invalid name explains the expected format")
	assert(window:FindLabel(errorText), "Validation feedback reaches /cui")
	Equal(Field("reason"):GetText(), "Personal", "Invalid input preserves the draft")
	Type(Field("name").editbox, name)
	Click(Field("save").frame)
	assert(window:FindLabel("Personal entry · Personal"), "AceConfig save reaches /cui")
	assert(client:ReadDialog().blacklist.args.entries.args.rows.name ~= "No blacklist entries.", "Registered label describes a populated list")
	assert(Has(name) and Has("Personal entry · Personal") and not Has("No blacklist entries."), "Actual personal report in AceConfig")
	Click(Control("blacklist.monitoring.active").frame)
	fixtures.EnableBlacklist(reporter, true)
	for _, peer in ipairs(network.clients) do fixtures.Share(peer, true) end
	addon.optionsWindow:Hide()
	Click(window:RowButton(name, "Edit", Rows()))
	assert(not addon.optionsWindow:IsShown(), "AceConfig Edit leaves /cui closed")
	window:Open()
	Equal(Field("reason"):GetText(), "Personal", "Edit loads the personal reason")
	local reason = Field("reason").editbox
	Type(reason, "Corrected")
	fixtures.SaveEntry(reporter, name, "Guild report")
	network:Advance(30)
	client:UpdateDialog()
	Equal(client.env.GetCurrentKeyBoardFocus(), reason, "Incoming Blacklist report preserves focus")
	Equal(reason:GetText(), "Corrected", "Incoming Blacklist report preserves the draft")
	local guild = "Reporter-HomeRealm · Guild report"
	assert(Has("Personal entry · Personal\n" .. guild), "The incoming report is visible while editing")
	client.env.LibStub("AceConfigRegistry-3.0"):NotifyChange("ChanUI")
	client:UpdateDialog()
	Equal(client.env.GetCurrentKeyBoardFocus(), Field("reason").editbox, "Registry refresh keeps the same draft focused")
	Click(Field("save").frame)
	local details = "Personal entry · Corrected\n" .. guild
	assert(window:FindLabel(details) and Has(details), "Editing from AceConfig updates both views")
	addon.optionsWindow.scroll:SetVerticalScroll(100)
	Click(window:RowButton(name, "Edit"))
	Equal(addon.optionsWindow.scroll:GetVerticalScroll(), 0, "Standalone Edit scrolls back to the form")
	local edit = window:Sibling("Reason (optional)", "EditBox")
	Type(edit, "In the window")
	Click(window:Button("Save entry"))
	assert(Has("Personal entry · In the window\n" .. guild), "Standalone edit reaches AceConfig")
	Click(window:RowButton(name, "Remove", Rows()))
	assert(Has(guild) and window:FindLabel(guild), "Removing a personal report preserves the guild report")
	assert(not Has("Edit") and not Has("Remove"), "No actions on received reports")
end

local function StaticPopups()
	Open("tweaks", "staticPopup")
	local function Field(key) return Control("tweaks.staticPopup." .. key) end
	local function Rows() return Field("dialogList").frame end
	local function Has(text) return window:FindLabel(text, Rows()) end
	local enchant, reset = "REPLACE_TRADESKILL_ENCHANT", "CONFIRM_RESET_INSTANCES"
	assert(Has(enchant) and Has(reset), "Both suggested dialogs are visible")
	Equal(client:ShowPopup(reset), 0, "Disabled automation asks before resetting instances")
	Click(Field("enabled").frame)
	local custom = "MY_TEST_DIALOG"
	Type(Field("dialogInput").editbox, custom)
	Equal(window:Sibling("Dialog name", "EditBox"):GetText(), custom, "The standalone Add action shows the same draft")
	Click(Field("add").frame)
	assert(Has(custom) and window:FindLabel(custom), "AceConfig adds a dialog on the first click")
	Equal(client:ShowPopup(custom), 1, "The added dialog gets one automatic click")
	Click(window:RowButton(custom, "Remove", Rows()))
	assert(not Has(custom) and not window:FindLabel(custom), "AceConfig removes a dialog from both views")
	Equal(client:ShowPopup(custom), 0, "The removed dialog gets no automatic clicks")
	Click(window:RowButton(enchant, "Remove"))
	assert(not Has(enchant) and Has(reset), "Standalone removal reaches AceConfig")
	Click(window:RowButton(reset, "Remove", Rows()))
	client.dialog:Close("ChanUI")
	client:UpdateDialog()
	addon.optionsWindow:Hide()
	Open("tweaks", "staticPopup")
	assert(Has("No dialogs.") and window:FindLabel("No dialogs.") and not Has("Remove"), "Reopened empty dialog list shows no actions")
	Type(window:Sibling("Dialog name", "EditBox"), custom)
	Equal(Field("dialogInput"):GetText(), custom, "The AceConfig Add action shows the same draft")
	Click(window:Button("Add"))
	assert(Has(custom), "Standalone addition reaches AceConfig")
	Click(Field("enabled").frame)
	Equal(client:ShowPopup(custom), 0, "Turning the master off stops automatic clicks")
	Click(Field("enabled").frame)
	Equal(client:ShowPopup(custom), 1, "Turning the master back on uses the chosen list")
end

local function ProfileChanges()
	Open("tweaks", "staticPopup")
	local function Field(key) return Control("tweaks.staticPopup." .. key) end
	local function Rows() return Field("dialogList").frame end
	local function Has(text) return window:FindLabel(text, Rows()) end
	local enchant, custom = "REPLACE_TRADESKILL_ENCHANT", "MY_TEST_DIALOG"
	local function Replace(change, original, expected)
		local old = client:ReadDialog().tweaks.args.staticPopup.args
		local button = window:RowButton(original, "Remove", Rows())
		Type(Field("dialogInput").editbox, "STALE_DIALOG")
		local release = window:Press(button)
		change()
		client:UpdateDialog()
		release()
		client:RunTimers(0)
		client:UpdateDialog()
		client:ReadDialog()
		assert(Has(expected) and window:FindLabel(expected), "A held click cannot remove a replacement Profile's first row")
		Equal(Field("dialogInput"):GetText(), "", "Discard the previous Profile's dialog draft")
		Equal(client.env.GetCurrentKeyBoardFocus(), nil, "Release the previous editor's focus")
		old.dialogInput.set(nil, "OBSOLETE")
		old.add.func()
		client:UpdateDialog()
		assert(not Has("STALE_DIALOG") and not Has("OBSOLETE"), "Obsolete callbacks cannot add to the replacement")
	end
	Replace(function() client:SwitchProfile("Second") end, custom, enchant)
	Replace(function() client:CopyProfile("Default") end, enchant, custom)
	Replace(function() client:ResetProfile() end, custom, enchant)
	client:SwitchProfile("Default")
	client:UpdateDialog()
	assert(Has(custom), "The source Profile retains its dialog")

	Open("blacklist", "entries")
	local function Name() return Control("blacklist.entryForm.name").editbox end
	local function Save() return Control("blacklist.entryForm.save").frame end
	local obsolete = client:ReadDialog().blacklist.args.entryForm.args
	Type(Name(), "Old-Realm")
	local release = window:Press(Save())
	client:SwitchProfile("Second")
	client:UpdateDialog()
	Equal(Name():GetText(), "", "Discard the previous Blacklist draft")
	Type(Name(), "Current-Realm")
	release()
	obsolete.save.func()
	client:UpdateDialog()
	assert(window:FindLabel("No blacklist entries."), "Holding Save cannot accept a replacement draft")
	Click(Save())
	assert(window:FindLabel("Current-Realm"), "A fresh Save accepts the current draft")
	local edit = window:RowButton("Current-Realm", "Edit", Control("blacklist.entries.rows").frame)
	local finish = window:Press(edit)
	client:CopyProfile("Default")
	finish()
	client:UpdateDialog()
	Equal(Name():GetText(), "", "A late Edit cannot restore a previous report during a Profile copy")

	Open("killOnSight", "killList")
	local function Guild() return Control("killOnSight.entriesTable").rows[4] end
	Click(Guild().editHit)
	local input = Control("killOnSight.entriesTable").rows[5].input
	Type(input, "Do not save")
	client:ResetProfile()
	client:UpdateDialog()
	client:ReadDialog()
	Equal(client.env.GetCurrentKeyBoardFocus(), nil, "Profile reset drops reason focus")
	assert(window:FindLabel("No guild entries"), "Reset removes the copied guild")
	client:SwitchProfile("Default")
	client:UpdateDialog()
	assert(window:FindLabel("Enemy guild") and not window:FindLabel("Do not save"), "Original reason survives")
	client.dialog:Close("ChanUI")
	client:UpdateDialog()
	addon.optionsWindow:Hide()
	assert(not client.dialog.OpenFrames.ChanUI, "The dialog closes with no active editors")
end

local function HeldPopupSwitch(standalone)
	local player = network:AddClient("Tester", {
		realAceDB = true, beforeLoad = require("tests.ace_config"), beforeInitialize = require("tests.static_popups"),
	})
	player.dialog:Open("ChanUI")
	player:SelectDialog("tweaks")
	player.window:Open()
	player.addon:SelectOptionsTab("tweaks", "staticPopup")
	local function Master()
		if standalone then return player.addon.optionsWindow.switches[6] end
		return player:DialogWidget("tweaks.staticPopup.enabled").frame
	end
	player.window:Click(player.window:RowButton("CONFIRM_RESET_INSTANCES", "Remove"))
	player:UpdateDialog()
	for _, replace in ipairs({
		function() player:SwitchProfile("Second") end,
		function() player:CopyProfile("Default") end,
		function() player:ResetProfile() end,
	}) do
		local release = player.window:Press(Master())
		replace()
		player:UpdateDialog()
		release()
		Equal(player:ShowPopup("CONFIRM_RESET_INSTANCES"), 0, "A stale press must never enable automatic acceptance")
		assert(not player:DialogWidget("tweaks.staticPopup.enabled"):GetValue(), "Both masters stay off")
	end
	player.window:Click(Master())
	Equal(player:ShowPopup("CONFIRM_RESET_INSTANCES"), 1, "A fresh click enables the reset Profile's dialogs")
end

KillList()
Blacklist()
StaticPopups()
ProfileChanges()
HeldPopupSwitch(true)
HeldPopupSwitch(false)
print("AceConfig list checks passed")
