local function IsStaticPopupAllowed(which)
	if not CUI.db.profile.staticPopup.enabled then
		return false
	end

	for line in CUI.db.profile.staticPopup.dialogs:gmatch("[^\r\n]+") do
		if line:match("^%s*(.-)%s*$") == which then
			return true
		end
	end
	return false
end

function CUI:EnableStaticPopupAutoAccept()
	hooksecurefunc("StaticPopup_Show", function(which)
		if IsStaticPopupAllowed(which) then
			StaticPopup1Button1:Click()
		end
	end)
end
