local CUI = CUI
local moved = {}
local statuses = {}
local watched = {}
local listener

local function IsSecret(value)
	return issecretvalue and issecretvalue(value)
end

-- Keep missing and restricted names distinct without retaining secret values.
local MISSING, RESTRICTED = {}, {}
local function FrameIdentity(name)
	local frame = _G[name]
	if IsSecret(frame) then return RESTRICTED end
	if frame == nil then return MISSING end
	return frame
end

local function NamedFrameChanged()
	for name, previous in pairs(watched) do
		if FrameIdentity(name) ~= previous then return true end
	end
	return false
end

local function IsRestricted(frame)
	local forbidden = frame.IsForbidden and frame:IsForbidden()
	if IsSecret(forbidden) or forbidden then return true end
	local check = frame.IsAnchoringRestricted
	if IsSecret(check) then return true end
	local restricted = check and check(frame)
	return IsSecret(restricted) or restricted
end

local function Resolve(name)
	local frame = FrameIdentity(name)
	local restriction = name .. " is restricted"
	if frame == RESTRICTED then return "invalid", nil, restriction end
	if frame == MISSING then return "waiting", nil, "Waiting for " .. name end
	if (type(frame) ~= "table" and type(frame) ~= "userdata") or type(frame.IsObjectType) ~= "function" then
		return "invalid", nil, name .. " is not a frame"
	end

	local isFrame = frame:IsObjectType("Frame")
	if IsSecret(isFrame) then return "invalid", nil, restriction end
	if not isFrame then return "invalid", nil, name .. " is not a frame" end
	local ok, restricted = pcall(IsRestricted, frame)
	if not ok or restricted then return "invalid", nil, restriction end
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

local function GetReadablePoint(frame, index)
	local point, relative, anchor, x, y = frame:GetPoint(index)
	if IsSecret(point) or not point or IsSecret(relative) or IsSecret(anchor) or IsSecret(x) or IsSecret(y) then
		error("Unavailable anchor")
	end
	return point, relative, anchor, x, y
end

local function Capture(frame)
	local points = {}
	for index = 1, GetReadablePointCount(frame) do
		points[index] = { n = 5, GetReadablePoint(frame, index) }
	end
	return points
end

local function SetPoints(frame, points)
	frame:ClearAllPoints()
	for _, point in ipairs(points) do frame:SetPoint(unpack(point, 1, point.n)) end
end

local function DestinationProblem(points, combat)
	for _, point in ipairs(points) do
		local destination = point[2]
		if destination then
			if combat and IsProtected(destination) then return "combat" end
			if IsRestricted(destination) then return "restricted" end
		end
	end
end

local function DependsOn(frame, source, visited)
	if IsSecret(frame) then error("Restricted anchor dependency") end
	if frame == source then return true end
	if not frame or visited[frame] then return false end
	visited[frame] = true
	if DependsOn(frame:GetParent(), source, visited) then return true end
	for index = 1, GetReadablePointCount(frame) do
		local _, relative = GetReadablePoint(frame, index)
		if DependsOn(relative, source, visited) then return true end
	end
	return false
end

-- Check both sides of the change, including the anchors that would be detached.
local function ChangePoints(frame, points)
	local combat = InCombatLockdown()
	if combat and IsProtected(frame) then return nil, "combat" end
	if IsRestricted(frame) then return nil, "restricted" end
	local before = Capture(frame)
	local problem = DestinationProblem(points, combat) or DestinationProblem(before, combat)
	if problem then return nil, problem end
	local visited = {}
	for _, point in ipairs(points) do
		if DependsOn(point[2], frame, visited) then return nil, "cycle" end
	end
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
	if statuses[name] then return statuses[name] end
	if not settings.entries[name].enabled then return "Disabled" end
	if not settings.enabled then return "Master switch off" end
	return "Waiting"
end

local function OnPlacementEvent(_, event)
	if event == "ADDON_LOADED" and not NamedFrameChanged() then return end
	local changed = CUI:UpdateMoveFrames()
	if next(changed) then CUI:FramePlacementStatusesChanged(changed) end
end

function CUI:UpdateMoveFrames()
	local settings = self.db.profile.moveFrames
	local desired = settings.enabled and settings.entries or {}
	local active, pending = {}, false
	watched = {}
	for name, entry in pairs(desired) do
		if entry.enabled then
			active[name] = entry
			watched[name] = FrameIdentity(name)
			if entry.destination then watched[entry.destination] = FrameIdentity(entry.destination) end
		end
	end

	local previousStatuses = statuses
	statuses = {}
	local progress, retry, blockedRestores

	local function Change(name, frame, points, restoring)
		local ok, before, reason = pcall(ChangePoints, frame, points)
		if ok and before then
			progress = true
			return before
		end
		if reason == "combat" then
			statuses[name] = "Waiting for combat to end"
			pending = true
		elseif reason == "cycle" then
			statuses[name] = restoring and "Restore blocked by anchor cycle" or "Anchor cycle"
			retry[name] = true
			if restoring then blockedRestores[frame] = true end
		elseif restoring and reason == "restricted" then
			statuses[name] = "Restore blocked by restricted frame"
		else
			statuses[name] = restoring and "Could not restore previous anchors" or "Unable to anchor safely"
		end
	end

	local function Restore(name, state)
		if not Change(name, state.frame, state.original, true) then return false end
		moved[name] = nil
		return true
	end

	local function Apply(name)
		if statuses[name] then return statuses[name] == "Applied" end
		statuses[name] = "Anchor cycle"
		local entry, state = active[name], moved[name]
		if active[entry.destination] and not Apply(entry.destination) then
			retry[name] = retry[entry.destination]
			statuses[name] = "Destination placement unavailable"
			return false
		end
		local outcome, frame, problem = Resolve(name)
		if outcome ~= "ready" then
			statuses[name] = problem
			return false
		end
		local destinationOutcome, relative, relativeProblem = Resolve(entry.destination or "UIParent")
		if destinationOutcome ~= "ready" then
			statuses[name] = relativeProblem
			return false
		end

		if state and state.entry == entry and state.relative == relative then
			statuses[name] = "Applied"
			return true
		end
		local points = { { n = 5, entry.point, relative, entry.relativePoint, entry.x, entry.y } }
		local before = Change(name, frame, points)
		if not before then return false end
		moved[name] = {
			frame = frame, original = state and state.original or before,
			profile = settings, entry = entry, relative = relative,
		}
		statuses[name] = "Applied"
		return true
	end

	-- A combat edit can change the desired chain before the old one is
	-- detached. Follow the actual links, independent of application order.
	local function ReleaseBlockedLinks()
		local more
		repeat
			more = false
			for name, state in pairs(moved) do
				if retry[name] and blockedRestores[state.relative] and not blockedRestores[state.frame] then
					retry[name] = nil
					if Restore(name, state) then
						retry[name] = true
					elseif blockedRestores[state.frame] then
						more = true
					end
				end
			end
		until not more
	end

	-- A successful move or restore can break another frame's anchor cycle.
	-- Only reconsider blocked frames, and only after completing a change.
	while true do
		progress, retry, blockedRestores = false, {}, {}
		for name, state in pairs(moved) do
			if not statuses[name] and (not active[name] or state.profile ~= settings or watched[name] ~= state.frame) then
				Restore(name, state)
			end
		end
		for name in pairs(active) do Apply(name) end
		if next(blockedRestores) then ReleaseBlockedLinks() end
		if not progress or not next(retry) then break end
		for name in pairs(retry) do statuses[name] = nil end
	end

	if listener then listener:UnregisterAllEvents() end
	local hasActive = next(active) ~= nil
	-- A failed restoration can outlive the last enabled placement.
	local retryOnWorldEntry = hasActive or (settings.enabled and next(moved) ~= nil)
	if retryOnWorldEntry or pending then
		listener = listener or CreateFrame("Frame")
		listener:SetScript("OnEvent", OnPlacementEvent)
		if retryOnWorldEntry then listener:RegisterEvent("PLAYER_ENTERING_WORLD") end
		-- Loading an addon can replace an already applied frame or its destination.
		if hasActive then listener:RegisterEvent("ADDON_LOADED") end
		if pending then listener:RegisterEvent("PLAYER_REGEN_ENABLED") end
	elseif listener then
		listener:SetScript("OnEvent", nil)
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
