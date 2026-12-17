local CUI = CUI
local PREFIX = "ChanUIKOS1"
local CHUNK_SIZE = 190
local MAX_CHUNKS = 256
local TRANSFER_TIMEOUT = 600
local TRANSFER_INTERVAL = 5
local session
local watcher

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
	if Readable(club) and club ~= "" then return "club:" .. club, name end
	if not Readable(realm) or realm == "" then realm = GetNormalizedRealmName() end
	return "guild:" .. name:lower() .. ":" .. (Readable(realm) and realm:gsub("%s", ""):lower() or ""), name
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
	if GuildIdentity() ~= state.guild then
		state.update()
		return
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

local function PrepareSession(state)
	state.queue, state.incoming, state.lastTransfer, state.nextRequest = {}, {}, {}, {}
	state.request, state.nextReply, state.nextHello = 0, 0, 0
	state.token = tostring(GetServerTime()) .. "-" .. math.random(10000, 99999)
	return state
end

local function StartSession(state)
	Publish(state)
	if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
	state.ticker = C_Timer.NewTicker(1, function()
		if state.publish then
			state.publish = nil
			Publish(state)
		end
		Tick(state)
	end)
end

function CUI:GetKillOnSightGuildContributions()
	return session and session.cache
end

local function HasConsent(settings, guild)
	return guild and settings.guildSync[guild] == CUI.db:GetCurrentProfile()
end

local function SessionStatus(state)
	if not state.roster then return "Waiting for the guild roster." end
	return state.status or "Guild sync is active."
end

function CUI:GetKillOnSightGuildSyncSettings()
	local guild, name = GuildIdentity()
	local settings = self.db.profile.killOnSight
	local status = "Waiting for guild information."
	if guild then status = "Guild sync is off." end
	if session then status = SessionStatus(session) end
	if HasConsent(settings, guild) and not session then status = "Guild sync is unavailable." end
	return guild, name, HasConsent(settings, guild) == true, status
end

function CUI:SetKillOnSightGuildSync(enabled)
	local guild = GuildIdentity()
	if not guild then return end
	local settings = self.db.profile.killOnSight
	local withdrawals = self.db.char.kosWithdrawals
	if not enabled and HasConsent(settings, guild) then
		withdrawals[guild] = not (session and session.guild == guild and Send("W", PREFIX)) or nil
	end
	settings.guildSync[guild] = enabled and self.db:GetCurrentProfile() or nil
	self:UpdateKillOnSightGuildSync()
end

function CUI:KillOnSightGuildEntriesChanged()
	if session then session.publish = true end
end

function CUI:UpdateKillOnSightGuildSync(applyingProfile)
	local settings = self.db.profile.killOnSight
	local guild = GuildIdentity()
	local player = PlayerKey(self:GetKillOnSightPlayer())
	if session and session.guild == guild and session.settings == settings and settings.active and HasConsent(settings, guild) then return end
	local hadSession = session ~= nil
	if session then session.ticker:Cancel() end
	session = nil
	if watcher then watcher:UnregisterAllEvents() end
	if not settings.active or not next(settings.guildSync) then
		if hadSession and not applyingProfile then UpdateView() end
		return
	end

	if not watcher then
		watcher = CreateFrame("Frame")
		watcher:SetScript("OnEvent", function(_, event, prefix, message, channel, sender)
			if event == "CHAT_MSG_ADDON_LOGGED" then
				if session and Readable(prefix) and prefix == PREFIX and Readable(channel) and channel == "GUILD"
					and GuildIdentity() == session.guild then Receive(session, message, sender) end
				return
			end
			CUI:UpdateKillOnSightGuildSync()
			if session and event == "PLAYER_GUILD_UPDATE" then
				if session.roster then
					InvalidateRoster(session)
					CUI:RefreshKillOnSightGuildSyncControls()
				end
				if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
			end
			if session and event == "GUILD_ROSTER_UPDATE" then
				local hadRoster = session.roster ~= nil
				RefreshRoster(session)
				if hadRoster ~= (session.roster ~= nil) then CUI:RefreshKillOnSightGuildSyncControls() end
			end
		end)
	end
	watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
	watcher:RegisterEvent("PLAYER_GUILD_UPDATE")
	watcher:RegisterEvent("GUILD_ROSTER_UPDATE")
	if guild and player and HasConsent(settings, guild) and RegisterPrefix(PREFIX) then
		local caches = self.db.char.kosGuildCache
		caches[guild] = caches[guild] or {}
		local state = PrepareSession({
			guild = guild, settings = settings, player = player, cache = caches[guild],
			prefix = PREFIX, evictDepartedPublishers = true, acceptWithdrawals = true,
			serialize = Serialize, deserialize = Deserialize, changed = UpdateView,
			update = function() CUI:UpdateKillOnSightGuildSync() end,
		})
		session = state
		local withdrawals = self.db.char.kosWithdrawals
		if withdrawals[guild] then
			Queue(state, "W", function() withdrawals[guild] = nil end)
		end
		watcher:RegisterEvent("CHAT_MSG_ADDON_LOGGED")
		StartSession(state)
	end
	if not applyingProfile and (hadSession or session) then UpdateView() end
end

-- Both features use the same chunk transport with distinct consent and storage.
CUI.GuildSyncTransport = {
	GuildIdentity = GuildIdentity,
	SessionStatus = SessionStatus,
	PlayerKey = PlayerKey,
	PlayerName = PlayerName,
	Readable = Readable,
	Encode = Encode,
	Decode = Decode,
	InvalidateRoster = InvalidateRoster,
	RefreshRoster = RefreshRoster,
	Receive = Receive,
	RegisterPrefix = RegisterPrefix,
	PrepareSession = PrepareSession,
	StartSession = StartSession,
}
