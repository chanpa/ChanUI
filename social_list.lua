local CUI = CUI
local LSM = LibStub("LibSharedMedia-3.0")

function CUI:CreateSocialRoot(frameName, headerSettings, onEnter, onRightClick)
	local root = _G[frameName] or CreateFrame("Frame", frameName, UIParent, "BackdropTemplate")
	root:SetParent(UIParent)
	root:ClearAllPoints()
	local border = headerSettings.border
	local backdrop = headerSettings.backdrop

	root:SetBackdrop({
		bgFile = LSM:Fetch("background", backdrop.texture),
		edgeFile = LSM:Fetch("border", border.name),
		tile = false,
		edgeSize = border.size,
		tileSize = 32,
		insets = {
			left = border.inset,
			right = border.inset,
			top = border.inset,
			bottom = border.inset,
		},
	})
	local r, g, b, a = unpack(backdrop.color)
	root:SetBackdropColor(r, g, b, a)
	r, g, b, a = unpack(border.color)
	root:SetBackdropBorderColor(r, g, b, a)
	root:SetClampedToScreen(false)
	root:EnableMouse(true)
	root:SetScript("OnEnter", onEnter)
	root:SetScript("OnMouseDown", function(_, button)
		if button == "RightButton" then
			onRightClick()
		end
	end)
	root:Show()

	return root
end

function CUI:CreateSocialListFonts(fontPrefix, fontSettings)
	local fontPath = LSM:Fetch("font", fontSettings.name)
	local fontSize = fontSettings.size
	local fontOutline = fontSettings.outline

	local normalFont = CreateFont(fontPrefix .. "NormalFont")
	normalFont:SetFont(fontPath, fontSize, fontOutline)
	normalFont:SetTextColor(1, 1, 1)

	local headerFont = CreateFont(fontPrefix .. "HeaderFont")
	headerFont:SetFont(fontPath, fontSize, fontOutline)
	headerFont:SetTextColor(1, 0.8, 0)

	local headlineFont = CreateFont(fontPrefix .. "HeadlineFont")
	headlineFont:SetFont(fontPath, fontSize + 4, fontOutline)
	headlineFont:SetTextColor(1, 0.8, 0)

	return normalFont, headerFont, headlineFont
end

function CUI:UpdateSocialRootText(fontString, message, headerSettings)
	self:UpdateListRootText(
		fontString,
		message,
		self:CalculateSocialListPadding(headerSettings.border.inset)
	)
end

function CUI:UpdateSocialRootStyle(root, headerSettings)
	local border = headerSettings.border
	local backdrop = headerSettings.backdrop
	self:UpdateFrameLook(root, border.name, border.size, border.inset, border.color, backdrop.color, backdrop.texture)
end

function CUI:UpdateSocialRootPosition(fontString, positioning)
	self:UpdateSocialFramePosition(
		fontString,
		positioning.anchor,
		positioning.frameAnchor,
		positioning.relX,
		positioning.relY
	)
end
