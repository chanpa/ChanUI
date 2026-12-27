local CUI = CUI

local function TrimDialogName(value)
	return value:match("^%s*(.-)%s*$")
end

function CUI:NormalizeStaticPopupDialogs()
	local settings = self.db.profile.staticPopup
	local saved = settings.dialogs
	local dialogs = {}
	local function Recover(value)
		local name = TrimDialogName(value)
		if name ~= "" then dialogs[#dialogs + 1] = name end
	end
	if type(saved) == "table" then
		-- Old AceDB defaults could erase individual positions. Never infer a
		-- permission from a gap, even if the Profile already has automation on.
		local indices = {}
		for index, name in pairs(saved) do
			if type(index) == "number" and index > 0 and index % 1 == 0 and type(name) == "string" then
				indices[#indices + 1] = index
			end
		end
		table.sort(indices)
		for _, index in ipairs(indices) do
			Recover(saved[index])
		end
	elseif type(saved) == "string" then
		for line in saved:gmatch("[^\r\n]+") do
			Recover(line)
		end
	end
	settings.dialogs = dialogs
end

function CUI:AddStaticPopupDialog(input)
	local name = TrimDialogName(input or "")
	if name == "" then return false end
	local dialogs = self.db.profile.staticPopup.dialogs
	for _, dialog in ipairs(dialogs) do
		if dialog:upper() == name:upper() then return false end
	end
	dialogs[#dialogs + 1] = name
	return true
end

local function IsStaticPopupAllowed(which)
	for _, name in ipairs(CUI.db.profile.staticPopup.dialogs) do
		if name == which then return true end
	end
	return false
end

local function RemovePopupShowHandlers(self)
	for _, hook in ipairs(self.staticPopupShowHandlers or {}) do
		if hook.frame:GetScript("OnShow") == hook.handler then
			hook.frame:SetScript("OnShow", hook.original)
		end
	end
	self.staticPopupShowHandlers = nil
end

function CUI:EnableStaticPopupAutoAccept()
	if not self.db.profile.staticPopup.enabled then
		RemovePopupShowHandlers(self)
		return
	end
	if self.staticPopupShowHandlers then return end

	local handlers = {}
	local popupCount = STATICPOPUP_NUMDIALOGS or 4
	for index = 1, popupCount do
		local frame = _G["StaticPopup" .. index]
		if frame then
			local original = frame:GetScript("OnShow")
			local handler = function(popup, ...)
				if original then original(popup, ...) end
				if CUI.db.profile.staticPopup.enabled and IsStaticPopupAllowed(popup.which) then
					local accept = _G[popup:GetName() .. "Button1"]
					if accept then accept:Click() end
				end
			end
			frame:SetScript("OnShow", handler)
			handlers[#handlers + 1] = { frame = frame, original = original, handler = handler }
		end
	end
	self.staticPopupShowHandlers = handlers
end
