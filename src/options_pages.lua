local CUI = CUI
local Pages = {}
CUI.OptionsPages = Pages

function Pages.Children(args)
	local result = {}
	for key, option in pairs(args or {}) do
		if not option.hidden and not option.sidebarOnly and not option.dialogOnly then
			result[#result + 1] = { key = key, option = option }
		end
	end
	table.sort(result, function(a, b)
		local ao, bo = a.option.order or 100, b.option.order or 100
		if ao == bo then return tostring(a.key) < tostring(b.key) end
		return ao < bo
	end)
	return result
end

function Pages.Switch(section, path)
	local option = CUI.configOptions.args[section]
	for _, key in ipairs(path) do
		option = option.args[key]
	end
	return option
end

local function MoveFrames()
	local saved, editor = CUI:GetMoveFramesPage()
	local groups = { { name = "Saved frames", section = true, args = saved } }
	if editor then
		groups[2] = { name = "Frame placement", section = true, args = editor }
	end
	return { groups = groups }
end

-- Resolve against the live schema each time. Profile changes and entry edits replace groups.
Pages.Navigation = {
	{ key = "socials", label = "Socials", tabs = {
		{ key = "friendlist", label = "Friendlist", switch = { "enableFriendlist" },
			page = function(args) return { groups = { args.friendlistAppearance, args.friendlist } } end },
		{ key = "guildlist", label = "Guildlist", switch = { "enableGuildlist" }, accent = { 0.28, 0.72, 0.43 },
			page = function(args) return { groups = { args.guildlistAppearance, args.guildlist } } end },
	} },
	{ key = "killOnSight", label = "Kill on Sight", switch = { "monitoring", "active" }, tabs = {
		{ key = "killList", label = "Kill List", page = function(args)
			return {
				forms = { args.characterEntry, args.guildEntry },
				entries = { name = "Entries", args = { entriesTable = args.entriesTable } },
			}
		end },
		{ key = "settings", label = "Settings", page = function(args)
			return {
				groups = { args.monitoring, args.guildSync, args.alerts },
				liveGuildSync = args.guildSync, preview = true,
			}
		end },
	} },
	{ key = "blacklist", label = "Allied-player Blacklist", sidebarLabel = "Blacklist", switch = { "monitoring", "active" }, tabs = {
		{ key = "entries", label = "Entries", page = function(args)
			return { entryForm = args.entryForm, entries = args.entries }
		end },
		{ key = "settings", label = "Settings", page = function(args)
			return { groups = { args.monitoring, args.guildSync }, liveGuildSync = args.guildSync }
		end },
	} },
	{ key = "tweaks", label = "Tweaks", tabs = {
		{ key = "gossip", label = "Gossip", switch = { "gossip", "selectForAllNPCs" },
			page = function(args) return { groups = { args.gossip } } end },
		{ key = "staticPopup", label = "Static Popups", switch = { "staticPopup", "enabled" },
			page = function(args) return { groups = { args.staticPopup } } end },
		{ key = "moveFrames", label = "Move Frames", switch = { "moveFrames", "enabled" }, page = MoveFrames },
	} },
	{ key = "profiles", label = "Profiles", tabs = {
		{ key = "profiles", label = "Profile", page = function() return { profiles = true } end },
	} },
}

function Pages.Resolve(sectionKey, tabKey)
	for _, section in ipairs(Pages.Navigation) do
		if section.key == sectionKey then
			for _, tab in ipairs(section.tabs) do
				if tab.key == tabKey then
					return tab.page(CUI.configOptions.args[sectionKey].args)
				end
			end
		end
	end
end
