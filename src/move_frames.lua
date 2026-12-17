local CUI = CUI
local moved = {}
local statuses = {}
local listener

local function IsSecret(value)
	return issecretvalue and issecretvalue(value)
end

local function GetAnchoringRestriction(frame)
	local check = frame.IsAnchoringRestricted
	if IsSecret(check) then return true end
	return check and check(frame)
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
	local ok, restricted = pcall(GetAnchoringRestriction, frame)
	if not ok or IsSecret(restricted) or restricted then return "invalid", nil, restriction end
	return "ready", frame
end

local function IsProtected(frame)
	local protected = frame:IsProtected()
	return IsSecret(protected) or protected
end

local function GetReadablePointCount(frame)
	local count = frame:GetNumPoints()
	if IsSecret(count) then error("Restricted anchor count") end
	return count
end

local function Capture(frame)
	local points = {}
	for index = 1, GetReadablePointCount(frame) do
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

local function HasProtectedDestination(points)
	for _, point in ipairs(points) do
		if point[2] and IsProtected(point[2]) then return true end
	end
	return false
end

local function DependsOn(frame, source, visited)
	if IsSecret(frame) then error("Restricted anchor dependency") end
	if frame == source then return true end
	if not frame or visited[frame] then return false end
	visited[frame] = true
	if DependsOn(frame:GetParent(), source, visited) then return true end
	for index = 1, GetReadablePointCount(frame) do
		local _, relative = frame:GetPoint(index)
		if DependsOn(relative, source, visited) then return true end
	end
	return false
end

-- Check both sides of the change, including the anchors that would be detached.
local function ChangePoints(frame, points, destination)
	local combat = InCombatLockdown()
	if combat and (IsProtected(frame) or HasProtectedDestination(points)) then return nil, true end
	local before = Capture(frame)
	if combat and HasProtectedDestination(before) then return nil, true end
	if destination and DependsOn(destination, frame, {}) then return end
	if pcall(SetPoints, frame, points) then return before end
	pcall(SetPoints, frame, before)
end

local function ValidateFramePlacement(entries, draft, previous)
	local name = strtrim(draft.name or "")
	local destination = draft.kind == "named" and strtrim(draft.destination or "") or nil
	local x, y = tonumber(draft.x), tonumber(draft.y)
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
	local outcome, frame, problem = Resolve(name)
	if outcome == "invalid" then return nil, problem end
	local destinationOutcome, relative, destinationProblem = Resolve(destination or "UIParent")
	if destinationOutcome == "invalid" then return nil, destinationProblem end
	if frame and relative then
		local ok, cycle = pcall(DependsOn, relative, frame, {})
		if not ok then return nil, "Could not verify the destination's anchors." end
		if cycle then return nil, "Choose a destination that does not create an anchor cycle." end
	end
	return {
		name = name, destination = destination, point = draft.point,
		relativePoint = draft.relativePoint, x = x, y = y, enabled = draft.enabled,
	}
end

-- Each accepted edit replaces the entry, even when the name stays the same.
function CUI:IsCurrentFramePlacement(target)
	return self.db.profile.moveFrames == target.settings and
		(not target.name or (target.entry and target.settings.entries[target.name] == target.entry))
end

function CUI:SaveFramePlacement(target, draft)
	if not self:IsCurrentFramePlacement(target) then return nil, "Placement changed. Reopen the editor." end
	local entries = target.settings.entries
	local entry, problem = ValidateFramePlacement(entries, draft, target.name)
	if not entry then return nil, problem end
	if target.name then entries[target.name] = nil end
	entries[entry.name] = entry
	self:UpdateMoveFrames()
	return entry
end

function CUI:RemoveFramePlacement(target)
	if not target.name or not self:IsCurrentFramePlacement(target) then return false end
	target.settings.entries[target.name] = nil
	self:UpdateMoveFrames()
	return true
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
	local active, pending, waiting = {}, false, false
	for name, entry in pairs(desired) do
		if entry.enabled then active[name] = entry end
	end

	-- Restoring one frame can break a temporary cycle blocking another's original anchor.
	repeat
		local progress, failed = false, false
		for name, state in pairs(moved) do
			local current = _G[name]
			if state.profile ~= settings or not active[name] or IsSecret(current) or current ~= state.frame then
				local ok, restored, deferred = pcall(ChangePoints, state.frame, state.original)
				if ok and restored then
					moved[name] = nil
					progress = true
				elseif deferred then
					pending = true
				else
					failed = true
				end
			end
		end
	until not progress or not failed

	local previousStatuses = statuses
	statuses = {}
	local function Apply(name)
		if statuses[name] then return statuses[name] == "Applied" end
		statuses[name] = "Anchor cycle"
		local entry = active[name]
		if active[entry.destination] and not Apply(entry.destination) then
			statuses[name] = "Destination placement unavailable"
			return false
		end
		local outcome, frame, problem = Resolve(name)
		if outcome ~= "ready" then
			waiting = waiting or outcome == "waiting"
			statuses[name] = problem
			return false
		end
		local destinationOutcome, relative, relativeProblem = Resolve(entry.destination or "UIParent")
		if destinationOutcome ~= "ready" then
			waiting = waiting or destinationOutcome == "waiting"
			statuses[name] = relativeProblem
			return false
		end

		local state = moved[name]
		if state and (state.profile ~= settings or state.frame ~= frame) then
			statuses[name] = pending and "Waiting for combat to end" or "Could not restore previous anchors"
			return false
		end
		if state and state.entry == entry and state.relative == relative then
			statuses[name] = "Applied"
			return true
		end
		local points = { { n = 5, entry.point, relative, entry.relativePoint, entry.x, entry.y } }
		local ok, before, deferred = pcall(ChangePoints, frame, points, relative)
		if deferred then
			pending = true
			statuses[name] = "Waiting for combat to end"
			return false
		end
		if not ok or not before then
			statuses[name] = "Unable to anchor safely"
			return false
		end
		moved[name] = {
			frame = frame, original = state and state.original or before,
			profile = settings, entry = entry, relative = relative,
		}
		statuses[name] = "Applied"
		return true
	end

	for name in pairs(active) do Apply(name) end
	if listener then listener:UnregisterAllEvents() end
	local hasActive = next(active) ~= nil
	if hasActive or pending then
		if not listener then
			listener = CreateFrame("Frame")
			listener:SetScript("OnEvent", function()
				local changed = CUI:UpdateMoveFrames()
				if next(changed) then CUI:FramePlacementStatusesChanged(changed) end
			end)
		end
		if hasActive then listener:RegisterEvent("PLAYER_ENTERING_WORLD") end
		if waiting then listener:RegisterEvent("ADDON_LOADED") end
		if pending then listener:RegisterEvent("PLAYER_REGEN_ENABLED") end
	end

	local changed = {}
	for name, status in pairs(statuses) do
		if previousStatuses[name] ~= status then changed[name] = true end
	end
	for name in pairs(previousStatuses) do
		if not statuses[name] then changed[name] = true end
	end
	return changed
end
