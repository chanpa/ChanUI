CUI = LibStub("AceAddon-3.0"):NewAddon("ChanUI", "AceConsole-3.0", "AceEvent-3.0", "AceHook-3.0")
local LSM = LibStub("LibSharedMedia-3.0")

function CUI:OnInitialize()
	self:InitializeAce()
end

function CUI:OnEnable()
	self:ApplyCurrentProfile()
end

function CUI:ApplyCurrentProfile()
	self:NormalizeStaticPopupDialogs()
	local appearanceSource = self.db.profile.socials.appearanceSource
	if appearanceSource and appearanceSource ~= "" then
		self:SyncSocialAppearance(appearanceSource)
	end
	self:EnableFriendlist()
	self:EnableGuildlist()
	self:UpdateGossipAutoclick()
	self:EnableStaticPopupAutoAccept()
	self:UpdateMoveFrames()
	self:UpdateKillOnSightGuildSync(true)
	self:UpdateKillOnSightMonitor()
	self:UpdateKillOnSightDeathPrompt()
	self:UpdateBlacklist(true)
end

---@param fs FontString
function CUI:SetFont(fs, fontName, fontSize, fontOutline, context)
	local font = LSM:Fetch("font", fontName)
	if font then
		local objectName = "ChanUI-Font-" .. context
		local fontObject = _G[objectName] or CreateFont(objectName)
		fontObject:SetFont(font, fontSize, fontOutline)
		fs:SetFontObject(fontObject)
	end
end

function CUI:ColorText(hex, message)
	if not message then
		return
	end
	return "|c" .. hex .. tostring(message) .. "|r"
end

function CUI:FormatContextMenuLabel(label)
	return self:ColorText("ff479bff", "CUI:") .. " " .. label
end

function CUI:RGBPercToHex(r, g, b)
	r = r <= 1 and r >= 0 and r or 0
	g = g <= 1 and g >= 0 and g or 0
	b = b <= 1 and b >= 0 and b or 0
	return string.format("%02x%02x%02x", r * 255, g * 255, b * 255)
end
