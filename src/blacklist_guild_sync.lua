local CUI = CUI
local Transport = CUI.GuildSyncTransport
local Identity = CUI.BlacklistIdentity
local PREFIX = "ChanUIBL1"

local function Serialize(entries)
	local lines = {}
	for index, entry in ipairs(entries) do
		lines[index] = table.concat({
			Transport.Encode(entry.name), Transport.Encode(entry.realm), Transport.Encode(entry.reason),
		}, "|")
	end
	return table.concat(lines, ";")
end

local function Deserialize(blob)
	local entries, seen = {}, {}
	if blob == "" then return entries end
	for line in (blob .. ";"):gmatch("(.-);") do
		local name, realm, reason = line:match("^([^|]*)|([^|]*)|([^|]*)$")
		if not name then return end
		name, realm, reason = Transport.Decode(name), Transport.Decode(realm), Transport.Decode(reason)
		if not name or not realm or not reason then return end
		local entry = Identity.NormalizeEntry(name, realm, reason)
		if not entry then return end
		local key = Identity.Key(entry.name, entry.realm)
		if seen[key] then return end
		seen[key] = true
		entries[#entries + 1] = entry
	end
	return entries
end

local session = Transport.NewSession({
	prefix = PREFIX, serialize = Serialize, deserialize = Deserialize,
	cache = function(settings, guild)
		settings.guildCache[guild] = settings.guildCache[guild] or {}
		return settings.guildCache[guild]
	end,
	changed = function()
		CUI:BlacklistEntriesChanged(true)
		CUI:RefreshBlacklistOptions()
	end,
	update = function()
		if CUI:UpdateBlacklistGuildSync() then CUI:RefreshBlacklistOptions() end
	end,
	statusChanged = function() CUI:RefreshBlacklistOptions(true) end,
})

local function HasConsent(settings, guild)
	return guild ~= nil and settings.guildSync[guild] == CUI.db:GetCurrentProfile()
end

function CUI:GetBlacklistGuildContributions()
	local guild = Transport.GuildIdentity()
	if guild then return self.db.profile.blacklist.guildCache[guild] end
end

function CUI:GetBlacklistGuildSyncSettings()
	local guild, name = Transport.GuildIdentity()
	local settings = self.db.profile.blacklist
	local consent = HasConsent(settings, guild)
	local status
	if not guild then
		status = "Waiting for guild information."
	elseif not consent then
		status = "Guild sync is paused."
	elseif not settings.active then
		status = "Enable the Allied-player Blacklist to sync."
	else
		status = session.Status()
	end
	return guild, name, consent, status
end

function CUI:SetBlacklistGuildSync(enabled, view)
	local guild = Transport.GuildIdentity()
	local settings = self.db.profile.blacklist
	if not settings.active or not Transport.CanAct(view, guild, HasConsent(settings, guild)) then return end
	settings.guildSync[guild] = enabled and self.db:GetCurrentProfile() or nil
	self:UpdateBlacklist()
end

function CUI:PurgeBlacklistGuildContributions(view)
	local guild = Transport.GuildIdentity()
	local settings = self.db.profile.blacklist
	local consent = HasConsent(settings, guild)
	if consent or not Transport.CanAct(view, guild, consent) then return end
	settings.guildCache[guild] = nil
	self:BlacklistEntriesChanged(true)
	self:RefreshBlacklistOptions()
end

function CUI:BlacklistGuildEntriesChanged()
	session.RequestPublication()
end

function CUI:UpdateBlacklistGuildSync(applyingProfile)
	local settings = self.db.profile.blacklist
	local guild = settings.active and Transport.GuildIdentity() or nil
	return session.Update(settings, guild, HasConsent(settings, guild), applyingProfile)
end
