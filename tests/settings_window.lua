-- Open the real standalone renderer on a simulated client from tests.allied_blacklist.
local function Noop() end

local function RunScript(frame, script, ...)
	local handler = frame:GetScript(script)
	if handler then handler(frame, ...) end
end

return function(client, deferOpen)
	local env, addon = client.env, client.addon
	local focus, pressed
	env.GetCurrentKeyBoardFocus = function() return focus end
	env.IsMouseButtonDown = function() return pressed ~= nil end
	env.UISpecialFrames = {}
	local create = env.CreateFrame
	function env.CreateFrame(kind, name, parent)
		local frame = create(kind, name)
		frame.enabled, frame.shown = true, true
		for _, method in ipairs({
			"HookScript", "SetMovable", "EnableMouse", "RegisterForDrag", "SetAllPoints", "SetTexture", "SetVertexColor",
			"SetColorTexture", "SetJustifyH", "SetJustifyV", "SetWordWrap", "SetShadowColor", "SetShadowOffset", "SetDrawLayer",
			"SetFrameLevel", "UpdateScrollChildRect", "SetClipsChildren", "SetOrientation", "SetValueStep", "SetObeyStepOnDrag",
		}) do frame[method] = Noop end
		function frame:CreateTexture(_, layer)
			local texture = env.CreateFrame("Texture", nil, self)
			texture.layer = layer
			return texture
		end
		function frame:SetPoint(...) self.point = { ... } end
		function frame:ClearAllPoints() self.point = nil end
		function frame:CreateFontString() return env.CreateFrame("FontString", nil, self) end
		function frame:GetParent() return parent end
		function frame:SetParent(value) parent = value end
		function frame:IsObjectType(value) return kind == value end
		function frame:GetScript(script) return self.scripts[script] end
		function frame:IsShown() return self.shown end
		function frame:IsVisible() return self.shown and (not parent or parent:IsVisible()) end
		function frame:SetShown(value)
			if self.shown == value then return end
			self.shown = value
			RunScript(self, value and "OnShow" or "OnHide")
		end
		function frame:Show() self:SetShown(true) end
		function frame:Hide() self:SetShown(false) end
		function frame:IsEnabled() return self.enabled end
		function frame:SetEnabled(value) self.enabled = value end
		function frame:Enable() self:SetEnabled(true) end
		function frame:Disable() self:SetEnabled(false) end
		function frame:IsMouseOver() return false end
		function frame:GetFrameLevel() return 1 end
		function frame:GetWidth() return self.width or 800 end
		function frame:SetWidth(width) self.width = width end
		function frame:GetHeight() return self.height or 30 end
		function frame:SetHeight(height) self.height = height end
		function frame:SetSize(width, height) self.width, self.height = width, height end
		function frame:GetStringHeight() return 14 end
		function frame:GetStringWidth() return 100 end
		function frame:GetVerticalScroll() return self.offset or 0 end
		function frame:SetVerticalScroll(offset) self.offset = offset end
		function frame:GetVerticalScrollRange()
			return self.child and math.max(0, self.child:GetHeight() - self:GetHeight()) or 0
		end
		function frame:SetScrollChild(child) self.child = child end
		function frame:SetMinMaxValues(low, high) self.low, self.high = low, high end
		function frame:GetThumbTexture() return self end
		function frame:GetValue() return self.sliderValue end
		function frame:SetValue(value, treatAsMouseEvent)
			local accepted = math.max(self.low or 0, math.min(self.high or 1, value))
			if self.sliderValue == accepted then return end
			self.sliderValue = accepted
			RunScript(self, "OnValueChanged", accepted, treatAsMouseEvent == true)
		end
		function frame:GetText() return self.value end
		function frame:SetText(text) self.value = text end
		function frame:SetFocus()
			if focus then focus:ClearFocus() end
			focus = self
			RunScript(self, "OnEditFocusGained")
		end
		function frame:ClearFocus()
			if focus ~= self then return end
			focus = nil
			RunScript(self, "OnEditFocusLost")
		end
		return frame
	end

	local window = {}
	function window:FindLabel(text, root)
		local target = root or addon.optionsWindow
		if not target then return nil end
		for _, frame in ipairs(client.frames) do
			if frame.IsVisible and frame:IsObjectType("FontString") and frame:IsVisible() and frame:GetText() == text then
				local parent = frame:GetParent()
				while parent do
					if parent == target or (not root and parent == addon.optionsWindow.dropdown) then return frame end
					parent = parent:GetParent()
				end
			end
		end
		return nil
	end

	function window:Sibling(text, kind)
		local label = assert(self:FindLabel(text), "Missing label " .. text)
		for _, frame in ipairs(client.frames) do
			if frame.IsVisible and frame:IsObjectType(kind) and frame:GetParent() == label:GetParent() and frame:IsVisible() then
				return frame
			end
		end
		error("Missing " .. kind .. " beside " .. text)
	end

	function window:Button(text)
		local button = assert(self:FindLabel(text), "Missing label " .. text):GetParent()
		assert(button:IsObjectType("Button"), "Missing button " .. text)
		return button
	end

	function window:RowButton(rowText, action, root)
		local row = assert(self:FindLabel(rowText, root), "Missing row " .. rowText):GetParent()
		for _, label in ipairs(client.frames) do
			if label.IsVisible and label:IsObjectType("FontString") and label:IsVisible() and label:GetText() == action then
				local button = label:GetParent()
				if button:IsObjectType("Button") and button:GetParent() == row then return button end
			end
		end
		error("Missing " .. action .. " on row " .. rowText)
	end

	-- A refresh during a press can replace the script on a recycled button.
	function window:Press(button)
		assert(button:IsVisible() and button:IsEnabled(), "Cannot press a hidden or disabled button")
		pressed = button
		RunScript(button, "OnMouseDown", "LeftButton")
		return function()
			pressed = nil
			RunScript(button, "OnMouseUp", "LeftButton")
			if button:IsVisible() and button:IsEnabled() then RunScript(button, "OnClick", "LeftButton", false) end
			client:Fire("GLOBAL_MOUSE_UP", "LeftButton")
		end
	end

	function window:Click(button)
		self:Press(button)()
	end

	function window:Open()
		if not addon.optionsWindow then setfenv(assert(loadfile("src/config_window.lua")), env)() end
		addon:OpenOptions()
	end
	if not deferOpen then window:Open() end
	return window
end
