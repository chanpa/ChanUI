-- Run from the addon root with lua5.1 tests/settings_dialog.lua.
local fixtures = require("tests.allied_blacklist")
local Equal = fixtures.Equal
local client = fixtures.NewClient("Reviewer", { tickers = {} }, false, true, {
	realAceDB = true, beforeLoad = require("tests.ace_config"),
})
local addon, window = client.addon, client.window
local before = client.env.CopyTable(addon.db.profile)
client:ReadDialog()
local function SameSettings(saved, current, path)
	for key, value in pairs(saved) do
		if type(value) == "table" then
			SameSettings(value, assert(current[key]), path .. "." .. key)
		else
			Equal(current[key], value, path .. "." .. key)
		end
	end
	for key in pairs(current) do assert(saved[key] ~= nil, "Browsing added " .. path .. "." .. key) end
end

-- A normal preference added to the shared schema must reach both consumers.
local example = false
addon.configOptions.args.killOnSight.args.monitoring.args.example = {
	type = "toggle", name = "Example preference", order = 2.5,
	get = function() return example end,
	set = function(_, value) example = value end,
}
client:ReadDialog()
assert(not addon.optionsWindow, "First dialog read must work without /cui")
client.dialog:Open("ChanUI")

local function Control(path)
	return client:DialogWidget(path)
end

local masters = {
	"socials.enableFriendlist", "socials.enableGuildlist", "killOnSight.monitoring.active",
	"blacklist.monitoring.active", "tweaks.gossip.selectForAllNPCs", "tweaks.staticPopup.enabled", "tweaks.moveFrames.enabled",
}
for _, path in ipairs(masters) do
	client:SelectDialog(path:match("^[^.]+"))
	assert(not Control(path):GetValue() and not Control(path).disabled, path .. " starts off and available")
end
client:SelectDialog("socials")
assert(Control("socials.friendlist.header.font.size").disabled, "Disabled Friendlist disables its font in AceConfig")
assert(Control("socials.friendlistAppearance.match") and Control("socials.guildlistAppearance.match"))
client:SelectDialog("killOnSight")
Equal(Control("killOnSight.alerts.font.size"):GetValue(), 32, "Kill on Sight font size")
local order = table.concat(client:DialogWidgets(), ",")
fixtures.Contains(order, "killOnSight.monitoring.enabled,killOnSight.monitoring.example,killOnSight.monitoring.deathPrompt",
	"AceConfig orders the inserted monitoring preference")
window:Open()
for _, page in ipairs({
	{ "socials", "friendlist", "Match Guildlist appearance" }, { "socials", "guildlist", "Match Friendlist appearance" },
	{ "killOnSight", "killList", "Characters" }, { "killOnSight", "settings", "Example preference" },
	{ "blacklist", "entries", "Add personal entry" }, { "blacklist", "settings", "Alert sound" },
	{ "tweaks", "gossip", "Only in instances" }, { "tweaks", "staticPopup", "REPLACE_TRADESKILL_ENCHANT" },
	{ "tweaks", "moveFrames", "Add frame" }, { "profiles", "profiles", "New profile" },
}) do
	addon:SelectOptionsTab(page[1], page[2])
	assert(window:FindLabel(page[3]), "Missing " .. page[3])
end
addon:SelectOptionsTab("killOnSight")
SameSettings(before, addon.db.profile, "Profile")
assert(window:FindLabel("Example preference"), "The standalone window remembers Settings")
window:Click(window:Sibling("Example preference", "Button"))
client:UpdateDialog()
assert(Control("killOnSight.monitoring.example"):GetValue(), "Both views use the inserted preference")
local nearby = "Alert for nearby list matches"
local master = "killOnSight.monitoring.active"
local switches = addon.optionsWindow.switches
Equal(#switches, 7, "Exactly one sidebar switch per master")
assert(window:FindLabel("Requires Kill on Sight") and not window:Sibling(nearby, "Button"):IsEnabled())
window:Click(Control(master).frame)
assert(addon.db.profile.killOnSight.active, "AceConfig enabled Kill on Sight")
Equal(switches[3].text:GetText(), "On", "AceConfig edit updates the sidebar")
assert(window:Sibling(nearby, "Button"):IsEnabled(), "AceConfig edit enables standalone monitoring controls")
local nearbyPath = "killOnSight.monitoring.enabled"
window:Click(window:Sibling(nearby, "Button"))
client:UpdateDialog()
assert(Control(nearbyPath):GetValue(), "Standalone edit updates the open AceConfig dialog")
addon:AddKillOnSightEntry("Sentinel", "character")
client.units.target = { "Sentinel", "HomeRealm", "Player-1" }
client:Fire("PLAYER_TARGET_CHANGED")
fixtures.Contains(client.messages[1], "Sentinel", "The live monitor finds a matching target")
window:Click(switches[3])
client:UpdateDialog()
assert(not Control(master):GetValue(), "Sidebar edit updates the open AceConfig dialog")
assert(Control(nearbyPath).disabled and Control(nearbyPath):GetValue(), "Master off retains the disabled preference")

client.units.target = nil
client:Fire("PLAYER_TARGET_CHANGED")
client.units.target = { "Sentinel", "HomeRealm", "Player-1" }
client:Fire("PLAYER_TARGET_CHANGED")
Equal(#client.messages, 1, "The disabled master stops monitoring")
client.units.target = nil

client:SelectDialog("socials")
addon:SelectOptionsTab("socials", "friendlist")
window:Click(Control("socials.enableFriendlist").frame)
local fontSize = "socials.friendlist.header.font.size"
local view = addon.FriendlistView
assert(not Control(fontSize).disabled)
Control(fontSize).slider:SetValue(29)
Equal(view.text.size, 29, "AceConfig updates the live Friendlist font")
local number = window:Sibling("Font Size", "EditBox")
Equal(tonumber(number:GetText()), 29, "AceConfig updates the standalone field")
number:SetFocus()
number:SetText("33")
Control("socials.friendlist.header.border.size").slider:SetValue(6)
Equal(client.env.GetCurrentKeyBoardFocus(), number, "An ordinary AceConfig edit leaves typing in progress")
Equal(number:GetText(), "33", "The draft survives until committed")
number:ClearFocus()
client:RunTimers(0)
Equal(tonumber(window:Sibling("Border size", "EditBox"):GetText()), 6, "The deferred edit appears after typing")
Equal(view.text.size, 33, "Standalone edits update the live Friendlist font")
client:UpdateDialog()
Equal(Control(fontSize):GetValue(), 33, "Standalone edits update the open AceConfig slider")

local backdrop = "socials.friendlist.header.backdrop.texture"
Control(backdrop):Fire("OnValueChanged", "Blizzard Marble")
Equal(view.root.texture, "Blizzard Marble", "AceConfig applies the chosen media")
local dropdown = window:Sibling("Backdrop texture", "Button")
Equal(dropdown.text:GetText(), "Blizzard Marble", "Standalone shows the chosen media name")
window:Click(dropdown)
window:Click(window:Button("Blizzard Parchment"))
Equal(view.root.texture, "Blizzard Parchment", "Standalone applies the chosen media")
client:UpdateDialog()
Equal(Control(backdrop):GetValue(), "Blizzard Parchment", "AceConfig shows the standalone media choice")

local picker = {}
client.env.ColorPickerFrame = picker
function picker:SetupColorPickerAndShow(info) self.info = info end
function picker:GetColorRGB() return 0.4, 0.3, 0.2 end
function picker:GetColorAlpha() return 0.8 end
window:Click(window:Sibling("Backdrop color", "Button"))
picker.info.swatchFunc()
client:UpdateDialog()
local color = "socials.friendlist.header.backdrop.color"
Equal(Control(color).r, 0.4, "AceConfig shows the new standalone color")
picker.info.cancelFunc(picker.info)
client:UpdateDialog()
Equal(Control(color).r, 0, "AceConfig shows the reverted standalone color")

local media = client.env.LibStub("LibSharedMedia-3.0")
assert(media:Register("sound", "Test Alert", "Interface/AddOns/Fixture/test-alert.ogg"))
client:SelectDialog("blacklist")
local sound = "blacklist.monitoring.sound"
Equal(media:HashTable("sound")[""], nil, "Settings must not add an empty sound to SharedMedia")
Equal(Control(sound).text:GetText(), "None", "The default alert sound has a readable name")
addon:SelectOptionsTab("blacklist", "settings")
window:Click(Control("blacklist.monitoring.active").frame)
window:Click(window:Sibling("Alert sound", "Button"))
window:Click(window:Button("Test Alert"))
client:UpdateDialog()
Equal(Control(sound):GetValue(), "Test Alert", "Late media registration is selectable in both views")
fixtures.SaveEntry(client, "Scout-OtherRealm", "Loot theft")
client.units.party1 = { "Scout", "OtherRealm" }
client:Fire("GROUP_ROSTER_UPDATE")
Equal(client.sounds[1][1], "Interface/AddOns/Fixture/test-alert.ogg", "The next group warning uses the selected sound")
Control(sound):Fire("OnValueChanged", "")
Equal(window:Sibling("Alert sound", "Button").text:GetText(), "None", "AceConfig clears the selected sound")

local kosSize = "killOnSight.alerts.font.size"
client:SelectDialog("killOnSight")
addon:SelectOptionsTab("killOnSight", "settings")
Control(kosSize).slider:SetValue(39)
local source = addon.db.profile
local function ChangeProfile(action, expected, size)
	local stale = client:ReadDialog().killOnSight.args.alerts.args.font.args.size
	client:SelectDialog("profiles")
	action()
	client:UpdateDialog()
	local options = client:ReadDialog()
	Equal(Control("profiles.choose"):GetValue(), "Second", "AceDB selected the destination")
	Equal(options.profiles.handler:GetCurrentProfile(), "Second", "Profiles handler survives replacement")
	stale.set(nil, 77)
	Equal(source.killOnSight.alert.font.size, 39, "Late edit cannot change the source")
	client:SelectDialog("killOnSight")
	Equal(Control(kosSize):GetValue(), expected, "AceConfig reads the replacement Profile")
	Equal(tonumber(window:Sibling("Font Size", "EditBox"):GetText()), expected, "Standalone reads the replacement Profile")
	Control(kosSize).slider:SetValue(size)
	Equal(addon.db.profile.killOnSight.alert.font.size, size, "First edit reaches the replacement")
	Equal(tonumber(window:Sibling("Font Size", "EditBox"):GetText()), size, "First edit is visible in both views")
	Equal(source.killOnSight.alert.font.size, 39, "The original Profile is unchanged")
end
ChangeProfile(function() Control("profiles.new"):Fire("OnEnterPressed", "Second") end, 32, 40)
ChangeProfile(function() Control("profiles.copyfrom"):Fire("OnValueChanged", "Default") end, 39, 41)
client:SelectDialog("profiles")
window:Click(Control("profiles.reset").frame)
Equal(addon.db.profile.killOnSight.alert.font.size, 41, "AceConfig reset waits for confirmation")
Equal(client.popupText, "Second", "The reset confirmation names the current Profile")
local oldReset = client.accept
Control("profiles.copyfrom"):Fire("OnValueChanged", "Default")
client:UpdateDialog()
Equal(client.popup, nil, "A copy dismisses the pending AceConfig reset")
oldReset()
Equal(addon.db.profile.killOnSight.alert.font.size, 39, "A stale reset cannot replace the copy")
ChangeProfile(function()
	window:Click(Control("profiles.reset").frame)
	client.accept()
end, 32, 42)
client:SwitchProfile("Default")
client:UpdateDialog()
Equal(Control(kosSize):GetValue(), 39, "Switching back updates the open AceConfig dialog")
client:SelectDialog("profiles")
addon:SelectOptionsTab("profiles")
assert(window:FindLabel("Second"), "The inactive Profile is listed")
Control("profiles.delete"):Fire("OnValueChanged", "Second")
Equal(client.popup, "CHANUI_DELETE_PROFILE", "Both views request the named confirmation")
local pending = client.accept
window:Click(window:RowButton("Second", "Reset"))
client.accept()
client:UpdateDialog()
pending()
client:UpdateDialog()
assert(window:FindLabel("Second"), "An AceConfig delete cannot remove a reset Profile of the same name")
Control("profiles.delete"):Fire("OnValueChanged", "Second")
local oldDelete = client.accept
window:Click(window:RowButton("Second", "Delete"))
client.accept()
client:SwitchProfile("Second")
addon:AddKillOnSightEntry("Sentinel", "character")
client:SwitchProfile("Default")
client:UpdateDialog()
oldDelete()
client:UpdateDialog()
window:Click(window:RowButton("Second", "Make current"))
Equal(addon:GetKillOnSightEntries()[1].name, "Sentinel", "Recreating a Profile invalidates the previous delete")
client:SwitchProfile("Default")
client:UpdateDialog()
Control("profiles.delete"):Fire("OnValueChanged", "Second")
Equal(client.popupText, "Second", "The delete confirmation names the selected Profile")
client.accept()
client:UpdateDialog()
assert(not window:FindLabel("Second"), "AceDB deletion refreshes standalone Profile rows")
client:SwitchProfile("Spare")
client:SwitchProfile("Default")
client:UpdateDialog()
assert(not Control("profiles.copyfrom").disabled, "Spare can be copied")
window:Click(window:RowButton("Spare", "Delete"))
client.accept()
client:UpdateDialog()
assert(Control("profiles.copyfrom").disabled, "Standalone deletion removes the last AceConfig copy source")
client.dialog:Close("ChanUI")
client:UpdateDialog()
assert(not client.dialog.OpenFrames.ChanUI, "AceConfig dialog closes and releases its widgets")

local function HeldSlider()
	client.dialog:Open("ChanUI")
	client:SelectDialog("killOnSight")
	local slider = Control(kosSize).slider
	local release = window:Press(slider)
	slider:SetValue(66, true)
	Equal(addon.db.profile.killOnSight.alert.font.size, 66, "AceConfig applies a current drag")
	client:SwitchProfile("Second")
	client:UpdateDialog()
	slider:SetValue(67, true)
	release()
	Equal(addon.db.profile.killOnSight.alert.font.size, 32, "An old AceConfig drag cannot edit the destination")
	Equal(Control(kosSize).slider:GetValue(), 32, "The thumb stays on the displayed setting")
	local nextSlider = Control(kosSize).slider
	local finish = window:Press(nextSlider)
	nextSlider:SetValue(47, true)
	finish()
	Equal(addon.db.profile.killOnSight.alert.font.size, 47, "A new drag still works")
end
HeldSlider()

local function RecycledPicker()
	local path = "killOnSight.alerts.labelColor"
	local picker = client.env.CreateFrame("Frame")
	client.env.ColorPickerFrame = picker
	function picker:SetupColorPickerAndShow(info) self.info = info self:Show() end
	function picker:GetColorRGB() return 0.4, 0.3, 0.2 end
	function picker:GetColorAlpha() return 0.8 end
	local function OpenPicker()
		window:Click(Control(path).frame)
		assert(picker:IsVisible())
		return picker.info
	end
	local stale = OpenPicker()
	client:SwitchProfile("Default")
	client:UpdateDialog()
	stale.swatchFunc()
	stale.opacityFunc()
	Equal(Control(path).r, 1, "A rebound label swatch ignores the old picker")
	Equal(Control("killOnSight.alerts.nameColor").r, 1, "A different recycled swatch is also protected")
	local current = OpenPicker()
	current.swatchFunc()
	Equal(addon.db.profile.killOnSight.alert.labelColor[1], 0.4, "A fresh picker updates the displayed Profile")
	stale.cancelFunc()
	Equal(addon.db.profile.killOnSight.alert.labelColor[1], 0.4, "An old cancellation cannot undo the new edit")
	client:SelectDialog("profiles")
	client:SelectDialog("killOnSight")
	current.cancelFunc()
	Equal(addon.db.profile.killOnSight.alert.labelColor[1], 0.4, "Closing a tab releases its picker")
	local fresh = OpenPicker()
	function picker:GetColorRGB() return 0.7, 0.6, 0.5 end
	fresh.swatchFunc()
	fresh.cancelFunc()
	Equal(addon.db.profile.killOnSight.alert.labelColor[1], 0.4, "Cancel reverts the current picker")
end
RecycledPicker()

local function FocusedDraft(section, path, text)
	client:SelectDialog(section)
	local box = Control(path).editbox
	box:SetFocus()
	box:SetText(text)
	for _ = 1, 2 do
		client.env.LibStub("AceConfigRegistry-3.0"):NotifyChange("ChanUI")
		client:UpdateDialog()
		box = Control(path).editbox
		Equal(box:GetText(), text, "An ordinary notification keeps the draft for " .. path)
		Equal(client.env.GetCurrentKeyBoardFocus(), box, "An ordinary notification restores focus for " .. path)
	end
	window:Click(switches[3])
	client:UpdateDialog()
	box = Control(path).editbox
	Equal(box:GetText(), text, "Changing an unrelated setting keeps the draft for " .. path)
	Equal(client.env.GetCurrentKeyBoardFocus(), box, "The same option keeps focus after a standalone edit")
	client:ResetProfile()
	client:UpdateDialog()
	Equal(client.env.GetCurrentKeyBoardFocus(), nil, "A replacement Profile drops focus for " .. path)
	assert(Control(path).editbox:GetText() ~= text, "A replacement Profile must discard the draft")
end
FocusedDraft("profiles", "profiles.new", "Uncommitted")
FocusedDraft("killOnSight", kosSize, "47")

local function PendingProfileInput()
	client:SelectDialog("profiles")
	local create = Control("profiles.new")
	create.editbox:SetFocus()
	create.editbox:SetText("Uncommitted")
	client:SwitchProfile("Second")
	-- AceConfig still has its previous widgets until the deferred refresh.
	create:Fire("OnEnterPressed", "Uncommitted")
	Equal(addon.db:GetCurrentProfile(), "Second", "A late Enter cannot select the discarded Profile name")
	client:UpdateDialog()
	Equal(Control("profiles.new").editbox:GetText(), "", "The new Profile starts with an empty editor")
end
PendingProfileInput()

local function CommittedNumber(path, text, accepted)
	client:SelectDialog("killOnSight")
	addon:SelectOptionsTab("killOnSight", "settings")
	local box = Control(path).editbox
	box:SetFocus()
	box:SetText(text)
	box:GetScript("OnEnterPressed")(box)
	client:UpdateDialog()
	Equal(tonumber(Control(path).editbox:GetText()), accepted, "AceConfig shows the accepted value after Enter")
	Equal(Control(path):GetValue(), accepted, "The committed number cannot become a draft on refresh")
end
CommittedNumber("killOnSight.alerts.positioning.relX", "2300", 2300)
CommittedNumber(kosSize, "100", 100)
CommittedNumber(kosSize, "999", 100)
print("AceConfig settings checks passed")
