local CUI = CUI

function CUI:EnableGossipAutoclick()
	local frame = CreateFrame("Frame")
	frame:RegisterEvent("GOSSIP_SHOW")
	frame:SetScript("OnEvent", function()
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
	end)
end
