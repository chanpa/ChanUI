-- Load the real Ace dialog and widgets on a client from tests.allied_blacklist.
local Noop = require("tests.allied_blacklist").Noop

local function InstallFrames(client, env)
	client.window = require("tests.settings_window")(client, true)
	env.NORMAL_FONT_COLOR_CODE, env.FONT_COLOR_CODE_CLOSE = "|cffffd100", "|r"
	env.SetDesaturation = Noop
	env.CreateFont = function(name) return env.CreateFrame("Font", name) end
	env.GetCursorPosition = function() return 0, 0 end
	env.GameTooltip = { IsOwned = function() return false end }
	env.CloseSpecialWindows, env.PlaySound, env.hooksecurefunc = Noop, Noop, Noop
	for i = 1, 8 do env["RAID_TARGET_" .. i] = tostring(i) end
	env.table = setmetatable({ wipe = env.wipe }, { __index = table })
	-- WoW forwards varargs through xpcall. Fail the fixture on any UI error.
	env.xpcall = function(callback, _, ...) return true, callback(...) end
	env.geterrorhandler = function() return error end
	string.split = string.split or function(separator, value)
		local parts = {}
		for part in value:gmatch("[^" .. separator .. "]+") do parts[#parts + 1] = part end
		return unpack(parts)
	end

	local create = env.CreateFrame
	function env.CreateFrame(kind, name, parent, template)
		local frame = create(kind, name, parent)
		for _, method in ipairs({
			"SetFixedFrameStrata", "SetFixedFrameLevel", "SetNormalFontObject", "SetDisabledFontObject",
			"SetHighlightFontObject", "SetNormalTexture", "SetPushedTexture", "SetHighlightTexture",
			"SetDisabledTexture", "SetTexCoord", "SetResizeBounds", "SetResizable", "SetToplevel",
			"GetChildren", "SetBlendMode", "SetDesaturated", "SetCursorPosition", "SetMaxLetters", "SetUserPlaced",
			"LockHighlight", "UnlockHighlight", "HighlightText", "SetHitRectInsets", "SetThumbTexture", "RegisterForClicks",
		}) do frame[method] = Noop end
		function frame:GetTexture() return self.texture end
		function frame:SetTexture(texture) self.texture = texture end
		function frame:GetTextWidth() return self:GetStringWidth() end
		function frame:GetMinMaxValues() return self.low, self.high end
		function frame:SetFontObject(font) self.fontObject = font end
		function frame:SetFont(path, size, flags) self.font = { path, size, flags } end
		function frame:GetFont()
			if type(self.fontObject) == "table" then return self.fontObject:GetFont() end
			if self.font then return unpack(self.font) end
			return "font.ttf", 12, ""
		end
		function frame:GetName() return name end
		function frame:GetNormalTexture() return self end
		frame.GetPushedTexture, frame.GetHighlightTexture = frame.GetNormalTexture, frame.GetNormalTexture
		function frame:SetFontString(label) self.Text = label end
		function frame:GetFontString() return self.Text end
		function frame:SetFormattedText(format, ...) self:SetText(format:format(...)) end
		function frame:GetFrameStrata() return "DIALOG" end
		if name then env[name] = frame end
		if template == "UIDropDownMenuTemplate" then
			for _, part in ipairs({ "Left", "Middle", "Right", "Button", "Text" }) do
				local role = part == "Button" and "Button" or part == "Text" and "FontString" or "Texture"
				env.CreateFrame(role, name .. part, frame)
			end
		elseif template == "OptionsListButtonTemplate" then
			frame.toggle = env.CreateFrame("Button", nil, frame)
			frame.text = frame:CreateFontString()
		elseif template == "UIPanelButtonTemplate" then
			frame.Text = frame:CreateFontString()
		end
		return frame
	end
	env.UIParent = env.CreateFrame("Frame")
	env.UIParent:SetSize(1920, 1080)
end

local function Install(client, env, libraries)
	InstallFrames(client, env)
	local function Load(path)
		libraries[path:match("[^/]+$")] = nil
		-- Development media downloads can wrap the packager's directory in an extra folder.
		local chunk, message = loadfile("Libs/" .. path .. ".lua")
		if not chunk and message:find("No such file") then
			chunk, message = loadfile("Libs/" .. path:match("^[^/]+") .. "/" .. path .. ".lua")
		end
		setfenv(assert(chunk, message), env)()
	end
	Load("AceDBOptions-3.0/AceDBOptions-3.0")
	Load("AceGUI-3.0/AceGUI-3.0")
	for _, widget in ipairs({
		"Container-Frame", "Container-InlineGroup", "Container-ScrollFrame", "Container-TabGroup", "Container-TreeGroup",
		"Widget-Button", "Widget-CheckBox", "Widget-ColorPicker", "Widget-DropDown", "Widget-DropDown-Items",
		"Widget-EditBox", "Widget-Label", "Widget-Slider",
	}) do Load("AceGUI-3.0/widgets/AceGUI" .. widget) end
	Load("AceConfig-3.0/AceConfigRegistry-3.0/AceConfigRegistry-3.0")
	Load("AceConfig-3.0/AceConfigDialog-3.0/AceConfigDialog-3.0")
	libraries["AceConfigCmd-3.0"] = {} -- No AceConfig slash command is registered.
	Load("AceConfig-3.0/AceConfig-3.0")
	env.getfenv = function() return env end
	env.bit = {}
	Load("LibSharedMedia-3.0/LibSharedMedia-3.0")
	env.getfenv = nil
	for _, widget in ipairs({ "prototypes", "SoundWidget", "BorderWidget", "BackgroundWidget" }) do
		Load("AceGUI-3.0-SharedMediaWidgets/" .. widget)
	end
	Load("LibDDI-1.0/lib")

	client.dialog = env.LibStub("AceConfigDialog-3.0")
	function client:UpdateDialog()
		local frame = self.dialog.frame
		local update = frame:GetScript("OnUpdate")
		if update then update(frame) end
	end
	function client:SelectDialog(section)
		self.dialog:SelectGroup("ChanUI", section)
		self:UpdateDialog()
	end
	function client:DialogWidgets()
		local result = {}
		local function Visit(widget)
			local path = widget:GetUserData("path")
			if path and #path > 0 then
				local key = table.concat(path, ".")
				assert(not result[key], "Duplicate AceConfig control " .. key)
				result[key] = widget
				result[#result + 1] = key
			end
			for _, child in ipairs(widget.children or {}) do Visit(child) end
		end
		Visit(assert(self.dialog.OpenFrames.ChanUI))
		return result
	end
	function client:DialogWidget(path)
		return assert(self:DialogWidgets()[path], "Missing AceConfig control " .. path)
	end
	function client:ReadDialog()
		local registry = env.LibStub("AceConfigRegistry-3.0")
		local root = registry:GetOptionsTable("ChanUI", "dialog", "AceConfigDialog-3.0")
		-- Automatic validation is cached by app and UI type, even after a Profile replacement.
		registry:ValidateOptionsTable(root, "ChanUI")
		for _, key in ipairs({ "socials", "killOnSight", "blacklist", "tweaks", "profiles" }) do
			registry:ValidateOptionsTable(assert(root.args[key]), key)
		end
		return root.args
	end
end

return Install
