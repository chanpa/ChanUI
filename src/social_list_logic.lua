local CUI = CUI

local function CompareSortValues(a, b, direction)
	local aMissing = a == nil or a == ""
	local bMissing = b == nil or b == ""
	if aMissing ~= bMissing then
		return not aMissing
	elseif aMissing then
		return nil
	end

	if type(a) == "string" and type(b) == "string" then
		a, b = string.lower(a), string.lower(b)
	end
	if a == b then
		return nil
	end
	if direction == "desc" then
		return a > b
	end
	return a < b
end

function CUI:GetSocialSortPriority(sorting, column)
	for index, sort in ipairs(sorting) do
		if sort.column == column then
			return index, sort.direction
		end
	end
end

function CUI:CycleSocialSort(sorting, column)
	local index, direction = self:GetSocialSortPriority(sorting, column)
	if not index then
		table.insert(sorting, { column = column, direction = "asc" })
	elseif direction == "asc" then
		sorting[index].direction = "desc"
	else
		table.remove(sorting, index)
	end
end

function CUI:SortSocialRows(entries, sorting, fields)
	local rows = {}
	for index, entry in pairs(entries) do
		table.insert(rows, { index = index, entry = entry })
	end
	table.sort(rows, function(a, b)
		for _, sort in ipairs(sorting) do
			local field = fields[sort.column]
			local result = CompareSortValues(a.entry[field], b.entry[field], sort.direction)
			if result ~= nil then
				return result
			end
		end
		return a.index < b.index
	end)
	return rows
end

function CUI:DumpSocialDebugValue(value)
	if not DevTools_Dump then
		if C_AddOns and C_AddOns.LoadAddOn then
			C_AddOns.LoadAddOn("Blizzard_DebugTools")
		elseif LoadAddOn then
			LoadAddOn("Blizzard_DebugTools")
		end
	end
	if DevTools_Dump then
		DevTools_Dump(value)
		return
	end

	local function formatValue(item, depth, seen)
		if type(item) ~= "table" then
			return tostring(item)
		end
		if seen[item] then
			return "<recursive table>"
		end
		seen[item] = true
		local parts = {}
		for key, child in pairs(item) do
			table.insert(parts, string.rep("  ", depth + 1) .. tostring(key) .. " = " .. formatValue(child, depth + 1, seen))
		end
		seen[item] = nil
		return "{\n" .. table.concat(parts, "\n") .. "\n" .. string.rep("  ", depth) .. "}"
	end
	CUI:Print(formatValue(value, 0, {}))
end
