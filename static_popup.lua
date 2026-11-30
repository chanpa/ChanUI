local function IsStaticPopupAllowed(which)
	local dialogs = CUI.db.profile.staticPopup.dialogs or {}
	if type(dialogs) == "string" then
		local migrated = {}
		for line in dialogs:gmatch("[^\r\n]+") do migrated[#migrated + 1] = line:match("^%s*(.-)%s*$") end
		dialogs = migrated
		CUI.db.profile.staticPopup.dialogs = migrated
	end
	for _, line in ipairs(dialogs) do if line == which then return true end end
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
