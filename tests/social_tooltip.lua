-- Record LibQTip cells, arrow directions and mouse handlers for both social suites.
local function Noop() end
local function Chain(self) return self end

local function Cell(text, position)
	return {
		text = text, SetText = function(self, value) self.text = value end,
		GetText = function(self) return self.text end,
		GetLeft = function() return position - 0.5 end,
		GetRight = function() return position + 0.5 end,
		GetJustifyH = function() return "CENTER" end,
		SetColSpan = Chain, SetFontObject = Chain, SetJustifyH = Chain,
		SetLeftPadding = Chain, SetRightPadding = Noop, SetMinWidth = Noop, OnContentChanged = Noop,
		FontString = { GetStringWidth = function() return 20 end },
		CreateTexture = function(self)
			return {
				SetTexture = Noop, SetSize = Noop, ClearAllPoints = Noop, SetPoint = Noop,
				Show = Noop, Hide = Noop,
				SetTexCoord = function(_, _, _, top) self.direction = top == 1 and "asc" or "desc" end,
			}
		end,
	}
end

local function Row(...)
	local row = { ... }
	function row:GetCell(i)
		self[i] = self[i] or Cell("", i)
		return self[i]
	end
	function row:GetEffectiveScale() return 1 end
	function row:SetScript(_, handler) self.click = handler end
	return row
end

local function Record(_, count, ...)
	local tooltip = {
		align = { ... }, AddSeparator = Noop, SmartAnchorTo = Chain, SetAutoHideDelay = Chain,
		Clear = Noop, SetDefaultHeadingFont = Noop, SetDefaultFont = Noop, SetMaxHeight = Noop,
		UpdateLayout = Noop, Release = Noop,
	}
	assert(count == #tooltip.align)
	function tooltip:Show() self.shown = true end
	function tooltip:Hide() self.shown = false end
	function tooltip:IsShown() return self.shown end
	function tooltip:AddHeadingRow(...)
		local heading = Row()
		for i, text in ipairs({ ... }) do heading[i] = Cell(text, i) end
		self.group = { heading = heading }
		table.insert(self, self.group)
		return heading
	end
	function tooltip:AddRow(...)
		local row = Row(...)
		if select("#", ...) == count then table.insert(self.group, row) end
		return row
	end
	return tooltip
end

return Record
