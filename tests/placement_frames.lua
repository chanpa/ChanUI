-- Simulated WoW frames shared by the Move Frames editor and event checks.
local function Frame(relative)
	local frame = { point = relative and { "TOP", relative, "BOTTOM", 1, 2 }, extra = {}, changes = 0 }
	function frame:IsObjectType(kind) return kind == "Frame" end
	function frame:IsProtected() return self.protected or false end
	function frame:IsAnchoringRestricted() return self.restricted or false end
	function frame:GetParent() return nil end
	function frame:GetNumPoints() return self.point and 1 + #self.extra or 0 end
	function frame:GetPoint(index)
		index = index or 1
		local anchor = index == 1 and self.point or self.extra[index - 1]
		if anchor then return unpack(anchor, 1, 5) end
	end
	function frame:ClearAllPoints()
		self.changes = self.changes + 1
		self.point, self.extra = nil, {}
	end
	function frame:SetPoint(point, destination, ...)
		self.changes = self.changes + 1
		if destination and destination.point and destination.point[2] == self then
			error("Anchor cycle")
		end
		if not self.point or self.point[1] == point then
			self.point = { point, destination, ... }
		else
			self.extra[#self.extra + 1] = { point, destination, ... }
		end
	end
	return frame
end

local function CheckAnchor(frame, index, point, relative, relativePoint, x, y)
	local actual, destination, anchor, offsetX, offsetY = frame:GetPoint(index)
	assert(actual == point and destination == relative and anchor == relativePoint and offsetX == x and offsetY == y,
		"Wrong point, destination or offsets for anchor " .. index)
end

return { Frame = Frame, CheckAnchor = CheckAnchor }
