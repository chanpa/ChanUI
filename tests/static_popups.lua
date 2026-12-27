-- Run from the addon root with lua5.1 tests/static_popups.lua and the AceDB test libraries.
local H = require("tests.allied_blacklist")
local OpenWindow = require("tests.settings_window")
local Equal = H.Equal
local ENCHANT = "REPLACE_TRADESKILL_ENCHANT"
local RESET = "CONFIRM_RESET_INSTANCES"
local CUSTOM = "TEST_DIALOG"

local function InstallPopup(client, env)
	env.STATICPOPUP_NUMDIALOGS = 1
	local popup = env.CreateFrame("Frame")
	env.StaticPopup1 = popup
	function popup:GetName() return "StaticPopup1" end
	function popup:GetScript(script) return self.scripts[script] end
	local clicks
	env.StaticPopup1Button1 = { Click = function() clicks = clicks + 1 end }
	function client:ShowPopup(which)
		popup.which, clicks = which, 0
		local handler = popup:GetScript("OnShow")
		if handler then handler(popup) end
		return clicks
	end
end

if ... == "tests.static_popups" then return InstallPopup end

local function Login(savedVariables)
	return H.NewClient("Reviewer", nil, nil, nil, {
		realAceDB = true, savedVariables = savedVariables, beforeInitialize = InstallPopup,
	})
end

local function Options(client)
	return client.options.args.tweaks.args.staticPopup.args
end

local function RemovedDialogStaysManual()
	local client = Login()
	Options(client).enabled.set(nil, true)
	Options(client).dialogList.removeItem(2)
	local function Check(label)
		Equal(client:ShowPopup(RESET), 0, label .. " leaves instance reset manual")
		Equal(client:ShowPopup(ENCHANT), 1, label .. " still accepts enchant replacement")
	end
	Check("Removal")
	client:SwitchProfile("Other")
	client:SwitchProfile("Default")
	Check("Switch back")
	client:SwitchProfile("Other")
	client:CopyProfile("Default")
	Check("Copy")
	client = Login(client:Logout())
	Check("Reload")
end

local function EditAndReload()
	local client = Login()
	local window = OpenWindow(client)
	client.addon:SelectOptionsTab("tweaks", "staticPopup")
	local function Check(label, expected)
		Equal(Options(client).enabled.get(), true, label .. " keeps the switch on")
		Equal(table.concat(Options(client).dialogList.getItems(), ","), expected or "", label .. " names")
		for _, name in ipairs({ ENCHANT, RESET, CUSTOM }) do
			Equal(window:FindLabel(name) ~= nil, name == expected, label .. " row for " .. name)
			Equal(client:ShowPopup(name), name == expected and 1 or 0, label .. " automatic clicks for " .. name)
		end
	end
	Options(client).enabled.set(nil, true)
	window:Click(window:Sibling(ENCHANT, "Button"))
	Check("First removal", RESET)
	client:SwitchProfile("Empty")
	client:CopyProfile("Default")
	window:Click(window:Sibling(RESET, "Button"))
	Check("Empty selection")
	client:SwitchProfile("Custom")
	client:CopyProfile("Empty")
	local input = window:Sibling("Dialog name", "EditBox")
	input:SetFocus()
	input:SetText(CUSTOM)
	input:ClearFocus()
	window:Click(window:Button("Add"))
	Check("Custom addition", CUSTOM)
	Options(client).enabled.set(nil, false)
	Equal(client:ShowPopup(CUSTOM), 0, "Disabled automation leaves an allowed dialog manual")
	Options(client).enabled.set(nil, true)
	Check("Re-enabled", CUSTOM)
	for pass = 1, 2 do
		client = Login(client:Logout())
		Equal(client:ShowPopup(CUSTOM), 1, "Custom dialog works before opening Settings")
		window = OpenWindow(client)
		client.addon:SelectOptionsTab("tweaks", "staticPopup")
		Check("Custom reload " .. pass, CUSTOM)
		client:SwitchProfile("Default")
		Check("Independent source " .. pass, RESET)
		client:SwitchProfile("Empty")
		Check("Empty reload " .. pass)
		client:SwitchProfile("Custom")
		Check("Switch back " .. pass, CUSTOM)
	end
end

local function NewAndResetProfiles()
	local client = Login()
	local window = OpenWindow(client)
	client.addon:SelectOptionsTab("tweaks", "staticPopup")
	local function Check(label)
		Equal(Options(client).enabled.get(), false, label .. " is off")
		Equal(table.concat(Options(client).dialogList.getItems(), ","), ENCHANT .. "," .. RESET, label .. " suggestions")
		assert(window:FindLabel(ENCHANT) and window:FindLabel(RESET), label .. " shows both suggestions")
		Equal(client:ShowPopup(RESET), 0, label .. " keeps suggestions manual")
	end
	Check("First Profile")
	client:SwitchProfile("Second")
	Check("New Profile")
	Options(client).enabled.set(nil, true)
	window:Click(window:Sibling(ENCHANT, "Button"))
	Equal(window:FindLabel(ENCHANT), nil, "Removed suggestion disappears before reset")
	client:ResetProfile()
	Check("Reset Profile")
end

local function RecoverLegacyDialogs()
	local client = Login({ profiles = {
		Default = { staticPopup = { enabled = true } },
		Paused = {},
		Sparse = { staticPopup = { enabled = true, dialogs = { [8] = "LAST", [2] = "FIRST", [3] = 4 } } },
		Multiline = { staticPopup = { enabled = true, dialogs = "  FIRST  \r\n \nLAST  " } },
	} })
	Equal(client:ShowPopup(RESET), 0, "Ambiguous old Profile asks before reset")
	Equal(client:ShowPopup(ENCHANT), 0, "Ambiguous old Profile asks before replacement")
	client:SwitchProfile("Paused")
	Options(client).enabled.set(nil, true)
	Equal(client:ShowPopup(RESET), 0, "Enabling an existing Profile adds no ambiguous permission")
	client:CopyProfile("Sparse")
	Equal(client:ShowPopup("LAST"), 1, "Recover a dialog after a gap in an inactive source")
	Equal(client:ShowPopup(RESET), 0, "Keep a missing dialog manual")
	local window = OpenWindow(client)
	client.addon:SelectOptionsTab("tweaks", "staticPopup")
	Equal(table.concat(Options(client).dialogList.getItems(), ","), "FIRST,LAST", "Recover in saved order")
	assert(window:FindLabel("FIRST") and window:FindLabel("LAST"), "Both recovered dialogs are visible")
	Equal(window:FindLabel(RESET), nil, "No omitted suggestion appears in Settings")
	client:SwitchProfile("Multiline")
	Equal(table.concat(Options(client).dialogList.getItems(), ","), "FIRST,LAST", "Trim names and skip blank lines")
	Equal(client:ShowPopup("FIRST"), 1, "Recovered multiline name remains allowed")
	for pass = 1, 2 do
		client = Login(client:Logout())
		for _, profile in ipairs({ "Multiline", "Sparse", "Paused" }) do
			client:SwitchProfile(profile)
			Equal(table.concat(Options(client).dialogList.getItems(), ","), "FIRST,LAST", profile .. " reload " .. pass)
			Equal(client:ShowPopup(RESET), 0, profile .. " retains no inferred permission")
		end
		client:SwitchProfile("Default")
		Equal(client:ShowPopup(RESET), 0, "Unrecoverable dialogs stay manual")
	end
end

RemovedDialogStaysManual()
EditAndReload()
NewAndResetProfiles()
RecoverLegacyDialogs()
print("Static Popups checks passed")
