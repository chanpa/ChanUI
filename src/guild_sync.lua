local CUI = CUI
local PREFIX = "ChanUIKOS1"
local CHUNK_SIZE = 190
local MAX_CHUNKS = 256
local TRANSFER_TIMEOUT = 600
local TRANSFER_INTERVAL = 5

-- H discovers peers, V advertises a revision, R requests it, D carries a chunk, and W withdraws it.
-- All packets stay on GUILD, with R addressed to one publisher and D tied to a request token.

local function Readable(value)
	return not (issecretvalue and issecretvalue(value)) and type(value) == "string"
end

local function UsesRegionalNames()
	return RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled()
end

local function PlayerKey(name)
	if not Readable(name) or not name:find("%S") then return end
	if UsesRegionalNames() then
		local qualifiedName = name:match("^(.+ .+)%-[^%-]+$")
		return (qualifiedName or name):lower()
	end
	if not name:find("-", 1, true) then
		local realm = GetNormalizedRealmName()
		if not Readable(realm) or realm == "" then return end
		name = name .. "-" .. realm
	end
	return name:gsub("%s", ""):lower()
end

local function PlayerName()
	local name, realm = UnitFullName("player")
	if not Readable(name) or name == "" then return end
	if UsesRegionalNames() then
		if not Readable(realm) or realm == "" then return name end
		return name .. (CHARACTERNAME_SURNAME_SEPARATOR or " ") .. realm
	end
	if not Readable(realm) or realm == "" then realm = GetNormalizedRealmName() end
	return Readable(realm) and realm ~= "" and (name .. "-" .. realm) or name
end

function CUI:GetKillOnSightPlayer()
	return PlayerName()
end

local function GuildIdentity()
	if not IsInGuild() then return end
	local name, _, _, realm = GetGuildInfo("player")
	if not Readable(name) or name == "" then return end
	local club = C_Club and C_Club.GetGuildClubId and C_Club.GetGuildClubId()
	if issecretvalue and issecretvalue(club) then return end
	if Readable(club) and club ~= "" then return "club:" .. club, name end
	if issecretvalue and issecretvalue(realm) then return end
	if not realm or realm == "" then realm = GetNormalizedRealmName() end
	if not Readable(realm) or realm == "" then return end
	return "guild:" .. name:lower() .. ":" .. realm:gsub("%s", ""):lower(), name
end

local function Encode(value)
	return (value:gsub("[%%|;%z\1-\31\127-\255]", function(char)
		return string.format("%%%02X", char:byte())
	end))
end

local function Decode(value)
	if value:gsub("%%[%x][%x]", ""):find("%%") then return end
	return (value:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

local function Serialize(entries)
	local lines = {}
	for index, entry in ipairs(entries) do
		lines[index] = table.concat({
			entry.type == "guild" and "g" or "c",
			Encode(entry.name), Encode(entry.reason or ""), Encode(entry.author or ""),
		}, "|")
	end
	return table.concat(lines, ";")
end

local function Deserialize(blob)
	local entries, seen = {}, {}
	for line in (blob .. ";"):gmatch("(.-);") do
		if blob == "" then break end
		local kind, name, reason, author = line:match("^([cg])|([^|]*)|([^|]*)|([^|]*)$")
		if not kind then return end
		name, reason, author = Decode(name), Decode(reason), Decode(author)
		if not name or not reason or not author or not name:find("%S") or name:find("%c") or author:find("%c") then return end
		local key = kind .. name:lower()
		if seen[key] then return end
		seen[key] = true
		entries[#entries + 1] = {
			type = kind == "g" and "guild" or "character", name = name,
			reason = reason, author = author ~= "" and author or nil,
		}
	end
	return entries
end

local function Revision(blob)
	local first, second = 0, 0
	for i = 1, #blob do
		local byte = blob:byte(i)
		first = (first * 131 + byte) % 2147483647
		second = (second * 257 + byte) % 2147483629
	end
	return string.format("%x-%x-%x", #blob, first, second)
end

local function Send(message, prefix)
	local ok, result = pcall(C_ChatInfo.SendAddonMessageLogged, prefix, message, "GUILD")
	if not ok then return end
	local results = Enum.SendAddonMessageResult
	if result == results.Success then return true end
	if result == results.AddonMessageThrottle or result == results.ChannelThrottle or result == results.AddOnMessageLockdown then return false end
end

local function Queue(state, message, onSent, requestTarget)
	if #state.queue >= MAX_CHUNKS * 2 then return end
	state.queue[#state.queue + 1] = { message = message, onSent = onSent, requestTarget = requestTarget, expires = GetTime() + TRANSFER_TIMEOUT }
end

local function Publish(state)
	local blob = state.serialize(state.settings.entries)
	if blob == state.blob and not state.status then return end
	-- A throttled or interrupted transfer must not advertise or send stale edits.
	for index = #state.queue, 1, -1 do
		if state.queue[index].message:match("^[VD]:") then table.remove(state.queue, index) end
	end
	if #blob > CHUNK_SIZE * MAX_CHUNKS then
		state.status = "Your list is too large to share."
		state.blob, state.revision = nil, nil
		return
	end
	state.blob, state.revision = blob, Revision(blob)
	state.status = nil
	Queue(state, "V:" .. state.revision)
end

local function UpdateView()
	CUI:KillOnSightEntriesChanged(true)
end

local function ReadRoster(player)
	local count = GetNumGuildMembers()
	if (issecretvalue and issecretvalue(count)) or type(count) ~= "number" or count < 1 or count % 1 ~= 0 then return end
	local roster = {}
	for index = 1, count do
		local name = GetGuildRosterInfo(index)
		local key = PlayerKey(name)
		if not key or roster[key] then return end
		roster[key] = name
	end
	if roster[player] then return roster end
end

local function InvalidateRoster(state)
	state.roster = nil
	-- A missed chunk must not prevent requesting the same revision after recovery.
	if next(state.incoming) then state.incoming = {} end
	for index = #state.queue, 1, -1 do
		if state.queue[index].requestTarget then table.remove(state.queue, index) end
	end
end

local function RefreshRoster(state)
	state.roster = nil
	local roster = ReadRoster(state.player)
	if not roster then
		InvalidateRoster(state)
		return
	end
	state.roster = roster
	for sender in pairs(state.incoming) do
		if not roster[sender] then state.incoming[sender] = nil end
	end
	if not state.evictDepartedPublishers then return end
	local changed
	for sender in pairs(state.cache) do
		if not roster[sender] then
			state.cache[sender], state.incoming[sender] = nil, nil
			changed = true
		end
	end
	if changed then state.changed() end
end

local function Receive(state, message, sender)
	if not Readable(message) or #message > 255 or not Readable(sender) then return end
	sender = PlayerKey(sender)
	if not sender then return end
	if sender == state.player or not state.roster or not state.roster[sender] then return end
	if message == "H" then
		if state.revision and GetTime() >= state.nextReply then
			state.nextReply = GetTime() + 5
			Queue(state, "V:" .. state.revision)
		end
		return
	elseif message == "W" and state.acceptWithdrawals then
		state.cache[sender], state.incoming[sender] = nil, nil
		state.changed()
		return
	end

	local revision = message:match("^V:([%x]+%-[%x]+%-[%x]+)$")
	if revision then
		if state.cache[sender] and state.cache[sender].revision == revision then
			state.incoming[sender] = nil
			return
		end
		if state.incoming[sender] and state.incoming[sender].revision == revision then return end
		state.request = state.request + 1
		local token = state.token .. "-" .. state.request
		state.incoming[sender] = { revision = revision, token = token, chunks = {}, count = 0, expires = GetTime() + TRANSFER_TIMEOUT }
		Queue(state, "R:" .. sender .. ":" .. revision .. ":" .. token, nil, sender)
		return
	end

	local target, requested, token = message:match("^R:([^:]+):([%x]+%-[%x]+%-[%x]+):([%d%-]+)$")
	if target then
		if target ~= state.player or requested ~= state.revision or #token > 30 then return end
		local now = GetTime()
		if state.lastTransfer[sender] and now - state.lastTransfer[sender] < TRANSFER_INTERVAL then return end
		state.lastTransfer[sender] = now
		local total = math.max(1, math.ceil(#state.blob / CHUNK_SIZE))
		if #state.queue + total > MAX_CHUNKS * 2 then return end
		for index = 1, total do
			local chunk = state.blob:sub((index - 1) * CHUNK_SIZE + 1, index * CHUNK_SIZE)
			Queue(state, string.format("D:%s:%d:%d:%s", token, index, total, chunk))
		end
		return
	end

	local receivedToken, index, total, chunk = message:match("^D:([%d%-]+):(%d+):(%d+):(.*)$")
	local transfer = state.incoming[sender]
	index, total = tonumber(index), tonumber(total)
	if not transfer or receivedToken ~= transfer.token or not index or total < 1 or total > MAX_CHUNKS
		or index < 1 or index > total or #chunk > CHUNK_SIZE or (transfer.total and transfer.total ~= total) then return end
	if transfer.chunks[index] then return end
	transfer.total = total
	transfer.chunks[index] = chunk
	transfer.count = transfer.count + 1
	if transfer.count ~= total then return end
	state.incoming[sender] = nil
	local blob = table.concat(transfer.chunks)
	local entries = Revision(blob) == transfer.revision and state.deserialize(blob)
	if entries then
		state.cache[sender] = { revision = transfer.revision, publisher = state.roster[sender], entries = entries }
		state.changed()
	end
end

local function Tick(state)
	if state.publish then
		state.publish = nil
		Publish(state)
	end
	local now = GetTime()
	for sender, transfer in pairs(state.incoming) do
		if transfer.expires <= now then state.incoming[sender] = nil end
	end
	if now >= state.nextHello then
		state.nextHello = now + 60
		Queue(state, "H")
	end
	local packet = state.queue[1]
	if not packet or not state.roster then return end
	if packet.requestTarget and not state.roster[packet.requestTarget] then
		table.remove(state.queue, 1)
		return
	end
	-- A discarded request may already have reached the publisher. Respect its
	-- per-peer limit while letting unrelated packets through.
	if packet.requestTarget and now < (state.nextRequest[packet.requestTarget] or 0) then
		table.insert(state.queue, table.remove(state.queue, 1))
		return
	end
	local result
	if packet.expires > now then result = Send(packet.message, state.prefix) end
	if result == false then return end
	table.remove(state.queue, 1)
	if result and packet.requestTarget then state.nextRequest[packet.requestTarget] = now + TRANSFER_INTERVAL end
	if result and packet.onSent then packet.onSent() end
	if result == nil and packet.expires > now and not state.status then
		state.status = "The client rejected a guild sync message."
		state.changed()
	end
end

local function RegisterPrefix(prefix)
	if not C_ChatInfo or not C_ChatInfo.RegisterAddonMessagePrefix or not C_ChatInfo.SendAddonMessageLogged
		or not Enum or not Enum.SendAddonMessageResult then return false end
	local registered = C_ChatInfo.RegisterAddonMessagePrefix(prefix)
	local results = Enum.RegisterAddonMessagePrefixResult
	return registered == true or (results and (registered == results.Success or registered == results.DuplicatePrefix))
end

local function RequestRoster()
	if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
end

function CUI:ClearGuildSyncConsent(profileName)
	for _, profiles in pairs(self.db.global.guildSync) do
		profiles[profileName] = nil
	end
end

local function IgnoreGuildUpdate(event, unit)
	return event == "PLAYER_GUILD_UPDATE" and ((issecretvalue and issecretvalue(unit)) or (unit and unit ~= "player"))
end

-- Settings may be visible before the first opt-in, with no transfer session.
local observers, displayWatcher = {}
function CUI:RefreshGuildSyncDisplays()
	for _, refresh in pairs(observers) do refresh() end
end

local function OnGuildDisplayEvent(_, event, unit)
	if not IgnoreGuildUpdate(event, unit) then CUI:RefreshGuildSyncDisplays() end
end

function CUI:SetGuildSyncObserver(owner, refresh)
	local watching = next(observers) ~= nil
	observers[owner] = refresh
	if not watching and refresh then
		displayWatcher = displayWatcher or CreateFrame("Frame")
		displayWatcher:SetScript("OnEvent", OnGuildDisplayEvent)
		displayWatcher:RegisterEvent("PLAYER_GUILD_UPDATE")
		displayWatcher:RegisterEvent("GUILD_ROSTER_UPDATE")
	elseif watching and not next(observers) then
		displayWatcher:UnregisterAllEvents()
		displayWatcher:SetScript("OnEvent", nil)
	end
end

-- Keep one reusable event frame per feature. A transfer belongs to exactly
-- one active Profile, player and guild, even if the Profile is copied in place.
local function NewSession(config)
	local session = {}
	local state, watcher

	-- AceDB copies the entire Profile, including any old grants bearing a
	-- different Profile's name. Only explicit choices outside it are trusted.
	local function ApprovedGuilds()
		return CUI.db.global.guildSync[config.feature][CUI.db:GetCurrentProfile()]
	end

	function session.HasConsent(guild)
		local guilds = guild and ApprovedGuilds()
		return guilds ~= nil and guilds[guild] == true
	end

	-- A click can precede the guild event. Check the identity again before
	-- changing consent, sending a withdrawal or clearing received reports.
	function session.GuildForAction(view)
		local guild = GuildIdentity()
		if not guild then return end
		local consent = session.HasConsent(guild)
		if view and (view.guild ~= guild or view.profile ~= CUI.optionsProfileContext or view.enabled ~= consent) then return end
		return guild, consent
	end

	function session.SetConsent(guild, enabled)
		local profiles = CUI.db.global.guildSync[config.feature]
		local profile = CUI.db:GetCurrentProfile()
		local guilds = profiles[profile]
		if enabled then
			guilds = guilds or {}
			guilds[guild] = true
			profiles[profile] = guilds
		elseif guilds then
			guilds[guild] = nil
			if not next(guilds) then profiles[profile] = nil end
		end
	end

	local function Current()
		return state and state.profile == CUI.db.profile and state.profileName == CUI.db:GetCurrentProfile()
			and state.settings == CUI.db.profile[config.feature] and session.HasConsent(state.guild)
			and state.guild == GuildIdentity() and state.player == PlayerKey(PlayerName())
	end

	local function OnEvent(_, event, prefix, message, channel, sender)
		if event == "CHAT_MSG_ADDON_LOGGED" then
			if Readable(prefix) and prefix == config.prefix and Readable(channel) and channel == "GUILD" and Current() then
				Receive(state, message, sender)
			end
			return
		end
		if IgnoreGuildUpdate(event, prefix) then return end
		local previous = state
		if not Current() then config.update() end
		if not state then return end
		local hadRoster = state.roster ~= nil
		if event == "PLAYER_GUILD_UPDATE" and previous == state then
			InvalidateRoster(state)
			RequestRoster()
		elseif event == "GUILD_ROSTER_UPDATE" then
			RefreshRoster(state)
		end
		if state and (state ~= previous or hadRoster ~= (state.roster ~= nil)) then CUI:RefreshGuildSyncDisplays() end
	end

	local function Stop()
		if state then state.ticker:Cancel() end
		state = nil
		if watcher then
			watcher:UnregisterAllEvents()
			watcher:SetScript("OnEvent", nil)
		end
	end

	function session.Update(applyingProfile)
		local settings = CUI.db.profile[config.feature]
		if applyingProfile then settings.guildSync = nil end -- Discard ambiguous legacy grants.
		local guild = settings.active and GuildIdentity() or nil
		local consent = session.HasConsent(guild)
		if not applyingProfile and consent and Current() then return false end
		local wasRunning = state ~= nil
		Stop()
		if not settings.active or not ApprovedGuilds() then return wasRunning end

		-- Listen for guild information even if it isn't available at login.
		watcher = watcher or CreateFrame("Frame")
		watcher:SetScript("OnEvent", OnEvent)
		watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
		watcher:RegisterEvent("PLAYER_GUILD_UPDATE")
		watcher:RegisterEvent("GUILD_ROSTER_UPDATE")
		if not guild or not consent then return wasRunning end
		local player = PlayerKey(PlayerName())
		if not player or not RegisterPrefix(config.prefix) then return wasRunning end

		state = {
			profile = CUI.db.profile, profileName = CUI.db:GetCurrentProfile(),
			guild = guild, player = player, settings = settings, cache = config.cache(settings, guild),
			prefix = config.prefix, serialize = config.serialize, deserialize = config.deserialize,
			evictDepartedPublishers = config.evictDepartedPublishers, acceptWithdrawals = config.acceptWithdrawals,
			changed = config.changed, queue = {}, incoming = {}, lastTransfer = {}, nextRequest = {},
			request = 0, nextReply = 0, nextHello = 0,
			token = tostring(GetServerTime()) .. "-" .. math.random(10000, 99999),
		}
		if config.pendingWithdrawal then
			local clear = config.pendingWithdrawal(guild)
			if clear then Queue(state, "W", clear) end
		end
		Publish(state)
		watcher:RegisterEvent("CHAT_MSG_ADDON_LOGGED")
		local running = state
		state.ticker = C_Timer.NewTicker(1, function()
			if running ~= state then return end
			if not Current() then config.update() return end
			local status = state.status
			Tick(state)
			if state == running and status ~= state.status then CUI:RefreshGuildSyncDisplays() end
		end)
		RequestRoster()
		return true
	end

	function session.RequestPublication()
		if state then state.publish = true end
	end

	function session.Status()
		if not Current() then return "Guild sync is unavailable." end
		if not state.roster then return "Waiting for the guild roster." end
		return state.status or "Guild sync is active."
	end

	function session.Contributions()
		if Current() then return state.cache end
	end

	function session.Withdraw()
		return Current() and Send("W", config.prefix)
	end

	return session
end

local session = NewSession({
	feature = "killOnSight", prefix = PREFIX, evictDepartedPublishers = true, acceptWithdrawals = true,
	serialize = Serialize, deserialize = Deserialize, changed = UpdateView,
	update = function() CUI:UpdateKillOnSightGuildSync() end,
	cache = function(_, guild)
		local caches = CUI.db.char.kosGuildCache
		caches[guild] = caches[guild] or {}
		return caches[guild]
	end,
	pendingWithdrawal = function(guild)
		local withdrawals = CUI.db.char.kosWithdrawals
		if withdrawals[guild] then return function() withdrawals[guild] = nil end end
	end,
})

function CUI:GetKillOnSightGuildContributions()
	return session.Contributions()
end

function CUI:GetKillOnSightGuildSyncSettings()
	local guild, name = GuildIdentity()
	local consent = session.HasConsent(guild)
	local status = "Waiting for guild information."
	if guild then status = "Guild sync is off." end
	if consent then status = session.Status() end
	return guild, name, consent, status
end

function CUI:SetKillOnSightGuildSync(enabled, view)
	local guild, consent = session.GuildForAction(view)
	if not guild or not self.db.profile.killOnSight.active then return end
	local withdrawals = self.db.char.kosWithdrawals
	if not enabled and consent then
		withdrawals[guild] = not session.Withdraw() or nil
	end
	session.SetConsent(guild, enabled)
	self:UpdateKillOnSightGuildSync()
end

function CUI:KillOnSightGuildEntriesChanged()
	session.RequestPublication()
end

function CUI:UpdateKillOnSightGuildSync(applyingProfile)
	local changed = session.Update(applyingProfile)
	if changed and not applyingProfile then UpdateView() end
end

CUI.GuildSyncTransport = {
	GuildIdentity = GuildIdentity,
	Encode = Encode,
	Decode = Decode,
	NewSession = NewSession,
}
