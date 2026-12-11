local CUI = CUI
local moved = {}
local statuses = {}
local listener
local events = { "PLAYER_ENTERING_WORLD", "ADDON_LOADED", "PLAYER_REGEN_ENABLED" }

local function IsSecret(value)
	return issecretvalue and issecretvalue(value)
end

local function Resolve(name)
	local frame = _G[name]
	local restriction = name .. " is restricted"
	if IsSecret(frame) then return "invalid", nil, restriction end
	if frame == nil then return "waiting", nil, "Waiting for " .. name end
	if (type(frame) ~= "table" and type(frame) ~= "userdata") or type(frame.IsObjectType) ~= "function" then
		return "invalid", nil, name .. " is not a frame"
	end

	local isFrame = frame:IsObjectType("Frame")
	if IsSecret(isFrame) then return "invalid", nil, restriction end
	if not isFrame then return "invalid", nil, name .. " is not a frame" end
	local forbidden = frame.IsForbidden and frame:IsForbidden()
	if IsSecret(forbidden) or forbidden then return "invalid", nil, restriction end
	local restricted = frame.IsAnchoringRestricted and frame:IsAnchoringRestricted()
	if IsSecret(restricted) or restricted then return "invalid", nil, restriction end
	return "ready", frame
end

local function IsProtected(frame)
	local protected = frame:IsProtected()
	return IsSecret(protected) or protected
end

local function Capture(frame)
	local points = {}
	for index = 1, frame:GetNumPoints() do
		local point = { n = 5, frame:GetPoint(index) }
		for field = 1, point.n do
			if IsSecret(point[field]) then error("Restricted anchor") end
		end
		points[index] = point
	end
	return points
end

local function SetPoints(frame, points)
	frame:ClearAllPoints()
	for _, point in ipairs(points) do frame:SetPoint(unpack(point, 1, point.n)) end
end

local function ChangePoints(frame, points)
	local before = Capture(frame)
	if pcall(SetPoints, frame, points) then return true end
	pcall(SetPoints, frame, before)
	return false
end

local function DependsOn(frame, source, visited)
	if frame == source then return true end
	if not frame or visited[frame] then return false end
	visited[frame] = true
	if DependsOn(frame:GetParent(), source, visited) then return true end
	for index = 1, frame:GetNumPoints() do
		local _, relative = frame:GetPoint(index)
		if DependsOn(relative, source, visited) then return true end
	end
	return false
end

function CUI:ValidateFramePlacement(draft, previous)
	local name = strtrim(draft.name or "")
	local destination = draft.kind == "named" and strtrim(draft.destination or "") or nil
	local x, y = tonumber(draft.x), tonumber(draft.y)
	local entries = self.db.profile.moveFrames.entries
	if name == "" then return nil, "Enter a frame name." end
	if name == "UIParent" or name == "WorldFrame" then return nil, "Choose a frame other than the screen root." end
	if entries[name] and name ~= previous then return nil, "That frame already has a placement." end
	if destination == "" then return nil, "Enter a destination frame name." end
	if not x or not y or not (math.abs(x) < math.huge and math.abs(y) < math.huge) then
		return nil, "Enter finite numbers for both offsets."
	end
	local visited = { [name] = true }
	local nextName = destination
	while nextName do
		if visited[nextName] then return nil, "Choose a destination that does not create an anchor cycle." end
		visited[nextName] = true
		local entry = nextName ~= previous and entries[nextName]
		nextName = entry and entry.destination
	end
	for _, frameName in ipairs({ name, destination }) do
		local outcome, _, problem = Resolve(frameName)
		if outcome == "invalid" then return nil, problem end
	end
	return {
		name = name, destination = destination, point = draft.point,
		relativePoint = draft.relativePoint, x = x, y = y, enabled = draft.enabled,
	}
end

function CUI:GetFramePlacementStatus(name)
	local settings = self.db.profile.moveFrames
	if not settings.entries[name].enabled then return "Disabled" end
	if not settings.enabled then return "Master switch off" end
	return statuses[name] or "Waiting"
end

function CUI:UpdateMoveFrames()
	local settings = self.db.profile.moveFrames
	local desired = settings.enabled and settings.entries or {}
	local active, pending = {}, false
	for name, entry in pairs(desired) do
		if entry.enabled then active[name] = entry end
	end

	for name, state in pairs(moved) do
		if state.profile ~= settings or not active[name] or _G[name] ~= state.frame then
			if InCombatLockdown() and IsProtected(state.frame) then
				pending = true
			else
				local ok, restored = pcall(ChangePoints, state.frame, state.original)
				if ok and restored then moved[name] = nil end
			end
		end
	end

	wipe(statuses)
	local function Apply(name)
		if statuses[name] then return statuses[name] == "Applied" end
		statuses[name] = "Anchor cycle"
		local entry = active[name]
		if active[entry.destination] and not Apply(entry.destination) then
			statuses[name] = "Destination placement unavailable"
			return false
		end
		local outcome, frame, problem = Resolve(name)
		if outcome ~= "ready" then statuses[name] = problem return false end
		local destinationOutcome, relative, relativeProblem = Resolve(entry.destination or "UIParent")
		if destinationOutcome ~= "ready" then statuses[name] = relativeProblem return false end

		local state = moved[name]
		if state and (state.profile ~= settings or state.frame ~= frame) then
			statuses[name] = pending and "Waiting for combat to end" or "Could not restore previous anchors"
			return false
		end
		if state and state.entry == entry and state.relative == relative then
			statuses[name] = "Applied"
			return true
		end
		if InCombatLockdown() and (IsProtected(frame) or IsProtected(relative)) then
			pending = true
			statuses[name] = "Waiting for combat to end"
			return false
		end

		local ok, applied = pcall(function()
			if DependsOn(relative, frame, {}) then return false end
			local original = state and state.original or Capture(frame)
			if not ChangePoints(frame, { { n = 5, entry.point, relative, entry.relativePoint, entry.x, entry.y } }) then
				return false
			end
			moved[name] = { frame = frame, original = original, profile = settings, entry = entry, relative = relative }
			return true
		end)
		statuses[name] = ok and applied and "Applied" or "Unable to anchor safely"
		return ok and applied
	end

	for name in pairs(active) do Apply(name) end
	if next(active) or pending then
		if not listener then
			listener = CreateFrame("Frame")
			listener:SetScript("OnEvent", function()
				CUI:UpdateMoveFrames()
				CUI:FramePlacementStatusesChanged()
			end)
		end
		for _, event in ipairs(events) do listener:RegisterEvent(event) end
	elseif listener then
		listener:UnregisterAllEvents()
	end
end
