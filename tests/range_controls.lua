-- Run from the addon root with lua5.1 tests/range_controls.lua.
local fixtures = require("tests.allied_blacklist")
local Equal = fixtures.Equal
local client = fixtures.NewClient("Reviewer", { tickers = {} }, false, true, {
	realAceDB = true, beforeLoad = require("tests.ace_config"),
})
local addon, window = client.addon, client.window
window:Open()
addon:SelectOptionsTab("killOnSight", "settings")
window:Click(addon.optionsWindow.switches[3])
local changes = 0
client.env.LibStub("AceConfigRegistry-3.0").RegisterCallback(client, "ConfigTableChange", function(_, name)
	if name == "ChanUI" then changes = changes + 1 end
end)

local function Range(label)
	return window:Sibling(label, "EditBox"), window:Sibling(label, "Slider")
end

local function Type(box, text, enter)
	box:SetFocus()
	box:SetText(text)
	if enter then
		box:GetScript("OnEnterPressed")(box)
		Equal(client.env.GetCurrentKeyBoardFocus(), nil, "Enter leaves the field")
	end
	box:ClearFocus()
end

local function CheckFont(size)
	local box, slider = Range("Font Size")
	Equal(addon.db.profile.killOnSight.alert.font.size, size, "Saved alert font")
	Equal(box:GetText(), tostring(size), "Font Size field")
	Equal(slider:GetValue(), size, "Font Size thumb")
	local alert = client.ChanUIKillOnSightAlert
	for _, frame in ipairs(client.frames) do
		if frame.GetParent and frame:GetParent() == alert and frame:IsObjectType("FontString") and frame:IsVisible() then
			Equal(frame.size, size, "Visible alert preview")
			return
		end
	end
	error("Missing alert preview")
end

Type(Range("Font Size"), "999")
CheckFont(100)
addon.optionsWindow:Hide()
window:Open()
CheckFont(100)
Type(Range("Font Size"), "-10", true)
CheckFont(6)
Type(Range("Font Size"), "999", true)
CheckFont(100)
Type(Range("Font Size"), "23.5", true)
CheckFont(24)
Equal(changes, 4, "One change per edit including Enter followed by blur")
for _, text in ipairs({ "", "oops", "NaN", "1e999", "-1e999", "24.2", client.secret }) do
	Type(Range("Font Size"), text)
	CheckFont(24)
end
Equal(changes, 4, "Invalid or equivalent input does not save")

local xLabel, yLabel = "Relative X position", "Relative Y position"
local function Resize(frame, width)
	frame:SetWidth(width)
	frame:GetScript("OnSizeChanged")(frame, width, frame:GetHeight())
end

local function CheckPosition(label, saved, thumb)
	local field, slider = Range(label)
	local position = addon.db.profile.killOnSight.alert.positioning
	Equal(label == xLabel and position.relX or position.relY, saved, "Saved " .. label)
	Equal(client.ChanUIKillOnSightAlert.point[label == xLabel and 4 or 5], saved, "Preview " .. label)
	Equal(field:GetText(), tostring(saved), "Number field for " .. label)
	Equal(slider:GetValue(), thumb, "Thumb for " .. label)
	for _, frame in ipairs(client.frames) do
		if frame.layer == "ARTWORK" and frame:GetParent() == slider and frame:IsVisible() then
			if thumb == 1500 then Equal(frame:GetWidth(), slider:GetWidth(), "Full position bar") end
			if thumb == -1500 then assert(frame:GetWidth() <= 1, "Empty position bar") end
			return
		end
	end
	error("Missing position bar")
end

Type(Range(xLabel), "2300")
Type(Range(yLabel), "-2300", true)
local function CheckOffsets()
	CheckPosition(xLabel, 2300, 1500)
	CheckPosition(yLabel, -2300, -1500)
end
CheckOffsets()
addon:RefreshOptionsWindow()
CheckOffsets()
Resize(window:Sibling(xLabel, "Slider"), 425)
Resize(window:Sibling(yLabel, "Slider"), 425)
CheckOffsets()
Resize(addon.optionsWindow.scroll, 680)
addon.optionsWindow:Hide()
window:Open()
CheckOffsets()
Equal(changes, 6, "Resizing and reopening do not save offsets")
Type(Range(xLabel), "5800")
Type(Range(yLabel), "-5800")
CheckPosition(xLabel, 3000, 1500)
CheckPosition(yLabel, -3000, -1500)

local x, thumb = Range(xLabel)
window:Click(thumb)
CheckPosition(xLabel, 3000, 1500)
thumb:SetValue(260)
Equal(x:GetText(), "3000", "Programmatic thumb movement leaves the accepted number alone")
addon:RefreshOptionsWindow()
CheckPosition(xLabel, 3000, 1500)
local release = window:Press(thumb)
thumb:SetValue(1100, true)
Equal(x:GetText(), "1100", "Drag updates the number field")
thumb:SetValue(475, true)
Equal(x:GetText(), "475", "Drag previews the latest number")
Equal(changes, 8, "No save before release")
Equal(client.ChanUIKillOnSightAlert.point[4], 3000, "Drag keeps the preview at the saved offset until release")
release()
CheckPosition(xLabel, 475, 475)
Equal(changes, 9, "One change at release")
addon.optionsWindow:Hide()
window:Open()
CheckPosition(xLabel, 475, 475)

-- Insert a fractional range before X to exercise the same pooled controls with
-- a different binding, a minimum-relative step and an off-step endpoint.
x:SetFocus()
x:SetText("800")
local oldBlur = x:GetScript("OnEditFocusLost")
local positions = addon.configOptions.args.killOnSight.args.alerts.args.positioning.args
local accepted = 0.125
positions.example = {
	type = "range", name = "Example size", order = 2.5,
	min = 0.125, max = 1.1875, step = 0.25,
	get = function() return accepted end,
	set = function(_, value)
		-- The option can accept a different value from the requested step.
		accepted = value == 0.875 and 0.625 or value
	end,
}
addon:RefreshOptionsWindow()
local example, slider = Range("Example size")
Equal(example, x, "Exercise a recycled position field")
Equal(client.env.GetCurrentKeyBoardFocus(), nil, "Rebinding a different option discards the old draft")
Equal(example:GetText(), "0.125", "The recycled field shows the new option")
oldBlur(example)
CheckPosition(xLabel, 475, 475)
Type(example, "5")
Equal(accepted, 1.1875, "Out-of-bounds input reaches the exact endpoint")
Equal(example:GetText(), "1.1875", "Fractional endpoint shown")
Type(example, "0.29")
Equal(accepted, 0.375, "Round relative to the configured minimum")
Type(example, "0.75")
Equal(accepted, 0.625, "Setting accepted a different step")
Equal(example:GetText(), "0.625", "Field reads back the accepted setting")
Equal(slider:GetValue(), 0.625, "Thumb reads back the accepted setting")
local finish = window:Press(slider)
slider:SetValue(0.375, true)
Equal(example:GetText(), "0.375", "Drag previews fractional steps")
finish()
Equal(accepted, 0.375, "Release saves a fractional step")
CheckPosition(xLabel, 475, 475)

positions.example = nil
addon:RefreshOptionsWindow()
local before = changes
local input, track = Range(xLabel)
input:SetFocus()
input:SetText("-23")
Resize(track, 500)
Resize(addon.optionsWindow.scroll, 720)
Equal(client.env.GetCurrentKeyBoardFocus(), input, "Resize retains focus")
Equal(input:GetText(), "-23", "Resize retains the draft")
Equal(changes, before, "Resize never commits a draft")
input:SetText("-2300")
local click = window:Press(window:Sibling("Print match in chat", "Button"))
input:ClearFocus()
click()
client:RunTimers(0)
CheckPosition(xLabel, -2300, -1500)
Equal(addon.db.profile.killOnSight.alert.chat, false, "The first click after editing toggles chat")

addon:SelectOptionsTab("socials", "friendlist")
window:Click(addon.optionsWindow.switches[1])
window:Click(addon.optionsWindow.switches[2])
local match = "Match Guildlist appearance"
window:Click(window:Sibling(match, "Button"))
local font, fontSlider = Range("Font Size")
assert(not font:IsEnabled() and not fontSlider:IsEnabled(), "Linked appearance is read-only")
local friends = addon.db.profile.socials.friendlist.header
local guild = addon.db.profile.socials.guildlist.header
local guildX = guild.positioning.relX
local friendX, friendSlider = Range(xLabel)
assert(friendX:IsEnabled() and friendSlider:IsEnabled(), "Linked lists keep independent positions")
Type(friendX, "2300", true)
Equal(friendX:GetText(), "2300", "Friendlist keeps the full offset")
Equal(friendSlider:GetValue(), 1500, "Friendlist pins the thumb")
Equal(friends.positioning.relX, 2300, "Saved Friendlist position")
Equal(addon.FriendlistView.root.point[4], 2300, "Visible Friendlist position")
Equal(addon.GuildlistView.root.point[4], guildX, "Guildlist position stays independent")
window:Click(window:Sibling(match, "Button"))
Equal(Range("Font Size"), font, "The disabled row is reused")
assert(font:IsEnabled() and fontSlider:IsEnabled(), "Unlinking re-enables both controls")
Type(font, "50.8")
Equal(friends.font.size, 51, "Edits reach the rebound Friendlist field")
Equal(addon.FriendlistView.text.size, 51, "Friendlist shows the accepted size")
Equal(guild.font.size, 24, "Editing the unlinked Friendlist keeps the source unchanged")

-- A change in the other window can disable a standalone field mid-edit.
client.dialog:Open("ChanUI")
client:SelectDialog("socials")
font:SetFocus()
font:SetText("97")
window:Click(client:DialogWidget("socials.friendlistAppearance.match").frame)
font:ClearFocus()
client:RunTimers(0)
Equal(friends.font.size, 24, "A draft cannot override Match Appearance enabled in AceConfig")
Equal(font:GetText(), "24", "The disabled field shows the source font")
assert(not font:IsEnabled(), "The linked field is disabled in both windows")
client.dialog:Close("ChanUI")

addon:SelectOptionsTab("killOnSight", "settings")
local source = addon.db.profile
local function ReplaceProfile(action, expected)
	local field, bar = Range("Font Size")
	field:SetFocus()
	field:SetText("91")
	Resize(addon.optionsWindow.scroll, 710)
	action()
	client:RunTimers(0)
	Equal(client.env.GetCurrentKeyBoardFocus(), nil, "Replacing a Profile discards focus")
	Equal(field:GetText(), tostring(expected), "Rebound field shows the replacement setting")
	Equal(bar:GetValue(), expected, "Rebound thumb shows the replacement setting")
	Equal(addon.db.profile.killOnSight.alert.font.size, expected, "The draft cannot change the destination")
	Equal(source.killOnSight.alert.font.size, 24, "The draft cannot change the source")
end
ReplaceProfile(function() client:SwitchProfile("Second") end, 32)
ReplaceProfile(function() client:CopyProfile("Default") end, 24)
ReplaceProfile(function() client:ResetProfile() end, 32)
Type(Range("Font Size"), "40")
Equal(addon.db.profile.killOnSight.alert.font.size, 40, "First edit after a reset reaches the new Profile")
local size, drag = Range("Font Size")
local up = window:Press(drag)
local oldRelease = drag:GetScript("OnMouseUp")
drag:SetValue(66, true)
Equal(size:GetText(), "66", "A drag is in progress")
client:SwitchProfile("Default")
drag:SetValue(67, true)
Equal(size:GetText(), "24", "A continued drag cannot preview a value in another Profile")
up()
oldRelease(drag, "LeftButton")
CheckFont(24)
client:SwitchProfile("Second")
Equal(addon.db.profile.killOnSight.alert.font.size, 40, "A stale release did not commit the preview")
client:SwitchProfile("Default")
CheckFont(24)

local draft = Range(xLabel)
draft:SetFocus()
draft:SetText("-12")
addon:RefreshOptionsWindow()
Equal(client.env.GetCurrentKeyBoardFocus(), draft, "An ordinary redraw keeps the number field focused")
Equal(draft:GetText(), "-12", "An ordinary redraw preserves the text")
Equal(addon.db.profile.killOnSight.alert.positioning.relX, -2300, "Redrawing never saves a draft")
draft:ClearFocus()
CheckPosition(xLabel, -12, -12)
print("Standalone range control checks passed")
