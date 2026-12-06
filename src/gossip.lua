local CUI = CUI
local gossipFrame

local function HandleGossipShow()
	local settings = CUI.db.profile.gossip
	if not settings.selectForAllNPCs then
		return
	end
	if settings.instancesOnly and not IsInInstance() then
		return
	end

	local options = C_GossipInfo.GetOptions()
	if options and options[1] then
		C_GossipInfo.SelectOption(options[1].gossipOptionID)
	end
end

function CUI:UpdateGossipAutoclick()
	if not self.db.profile.gossip.selectForAllNPCs then
		if gossipFrame then
			gossipFrame:UnregisterAllEvents()
			gossipFrame:SetScript("OnEvent", nil)
			gossipFrame:Hide()
			gossipFrame = nil
		end
		return
	end
	if not gossipFrame then
		gossipFrame = CreateFrame("Frame")
		gossipFrame:SetScript("OnEvent", HandleGossipShow)
	end
	gossipFrame:RegisterEvent("GOSSIP_SHOW")
end

function CUI:EnableGossipAutoclick()
	self:UpdateGossipAutoclick()
end
