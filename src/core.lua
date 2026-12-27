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
	self:NormalizeSocialSorting()
	local appearanceSource = self.db.profile.socials.appearanceSource
	if appearanceSource and appearanceSource ~= "" then
		self:SyncSocialAppearance(appearanceSource)
	end
	self:EnableFriendlist()
	self:EnableGuildlist()
	self:UpdateGossipAutoclick()
	self:EnableStaticPopupAutoAccept()
	self:UpdateMoveFrames()
	self:UpdateKillOnSight(true)
	self:UpdateBlacklist(true)
end

-- Positional defaults in old Profiles could leave sparse arrays. Preserve
-- original positions so each feature can recover just its surviving values.
function CUI:SavedListIndices(saved, valueType)
	local indices = {}
	for index, value in pairs(saved) do
		if type(index) == "number" and index > 0 and index % 1 == 0 and type(value) == valueType then
			indices[#indices + 1] = index
		end
	end
	table.sort(indices)
	return indices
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

local function UnitPredicate(predicate, ...)
	if type(predicate) ~= "function" then return nil end
	local ok, result = pcall(predicate, ...)
	if not ok or (issecretvalue and issecretvalue(result)) or type(result) ~= "boolean" then return nil end
	return result
end

-- Only a confirmed non-hostile player returns false. The second result
-- distinguishes a missing unit or NPC from an inconclusive player check.
function CUI:IsOpposingPlayer(unit)
	if (issecretvalue and issecretvalue(unit)) or type(unit) ~= "string" then return nil end
	local player = UnitPredicate(UnitIsPlayer, unit)
	if not player then return nil, player end
	local enemy = UnitPredicate(UnitIsEnemy, "player", unit)
	if enemy then return true, player end
	local attackable = UnitPredicate(UnitCanAttack, "player", unit)
	if attackable then return true, player end
	if enemy == false and attackable == false then return false, player end
	return nil, player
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
