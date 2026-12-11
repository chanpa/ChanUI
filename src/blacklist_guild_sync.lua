local CUI = CUI
local Transport = CUI.GuildSyncTransport
local Identity = CUI.BlacklistIdentity
local PREFIX = "ChanUIBL1"
local session, watcher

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
	elseif session and session.settings == settings and session.guild == guild then
		status = session.status or (session.roster and "Guild sync is active." or "Waiting for the guild roster.")
	else
		status = "Guild sync is unavailable."
	end
	return guild, name, consent, status
end

function CUI:SetBlacklistGuildSync(enabled)
	local guild = Transport.GuildIdentity()
	if not guild then return end
	self.db.profile.blacklist.guildSync[guild] = enabled and self.db:GetCurrentProfile() or nil
	self:UpdateBlacklist()
end

function CUI:PurgeBlacklistGuildContributions()
	local guild = Transport.GuildIdentity()
	local settings = self.db.profile.blacklist
	if not guild or HasConsent(settings, guild) then return end
	settings.guildCache[guild] = nil
	self:BlacklistEntriesChanged(true)
end

function CUI:BlacklistGuildEntriesChanged()
	if session then session.publish = true end
end

local function OnSyncEvent(_, event, prefix, message, channel, sender)
	if not session or Transport.GuildIdentity() ~= session.guild then return end
	if event == "GUILD_ROSTER_UPDATE" then
		local hadRoster = session.roster ~= nil
		session.roster = nil
		Transport.RefreshRoster(session)
		if hadRoster ~= (session.roster ~= nil) then CUI:RefreshBlacklistOptions(true) end
		return
	end
	if Transport.Readable(prefix) and prefix == PREFIX and Transport.Readable(channel) and channel == "GUILD" then
		Transport.Receive(session, message, sender)
	end
end

local function GuildSyncChanged()
	CUI:BlacklistEntriesChanged(true)
	CUI:RefreshBlacklistOptions()
end

local function UpdateGuildSync()
	CUI:UpdateBlacklist()
	CUI:RefreshBlacklistOptions()
end

function CUI:InvalidateBlacklistGuildRoster()
	if not session then return end
	session.roster = nil
	if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
end

function CUI:UpdateBlacklistGuildSync()
	local settings = self.db.profile.blacklist
	local guild = settings.active and Transport.GuildIdentity()
	local canSync = settings.active and HasConsent(settings, guild)
	if session and canSync and session.settings == settings and session.guild == guild then return end
	if session then session.ticker:Cancel() end
	session = nil
	if watcher then
		watcher:UnregisterAllEvents()
		watcher:SetScript("OnEvent", nil)
	end
	if not canSync then return end
	local player = Transport.PlayerKey(Transport.PlayerName())
	if not player or not Transport.RegisterPrefix(PREFIX) then return end

	settings.guildCache[guild] = settings.guildCache[guild] or {}
	session = Transport.PrepareSession({
		guild = guild, settings = settings, player = player, cache = settings.guildCache[guild],
		prefix = PREFIX, serialize = Serialize, deserialize = Deserialize,
		changed = GuildSyncChanged, update = UpdateGuildSync,
	})
	watcher = watcher or CreateFrame("Frame")
	watcher:SetScript("OnEvent", OnSyncEvent)
	watcher:RegisterEvent("CHAT_MSG_ADDON_LOGGED")
	watcher:RegisterEvent("GUILD_ROSTER_UPDATE")
	Transport.StartSession(session)
end
