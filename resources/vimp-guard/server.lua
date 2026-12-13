-- vimp-guard: protections for a VI:MP server, all on the server side (a client can be changed; the server cannot).
--   connections: tries per address (a flood waits), players per address, no license, a lockdown when many join at
--                once (only players seen before), names (length, impersonation, blocked words, duplicates)
--   chat:        flood (muted, longer each time), repeats, links and ads, blocked words
--   movement:    teleports and places outside the map, from the positions the server has
--   hits:        more damage in one hit than allowed
-- Findings are logged (console, /guard log), told to staff (ACE vimp.guard.alerts) and may give strikes; strikes
-- go away with time, and enough of them kick, then ban (with VI:MP's own bans).
-- Exports: Exempt(id, ms), Strike(id, reason, points), IsMuted(id), IsLockdown(), GetLog(n)

local C = Config
local log = {}             -- the last findings, newest last
local LOG_KEEP = 200

-- ---- helpers ---------------------------------------------------------------------------------------------------
local function nowMs() return GetGameTimer() end

local function ipOf(endpoint)
	endpoint = tostring(endpoint or '')
	local v6 = endpoint:match('^%[(.-)%]')
	if v6 then return v6 end
	local v4 = endpoint:match('^([%d%.]+):%d+$')
	return v4 or endpoint
end

local function maskIp(ip)
	local a, b = ip:match('^(%d+)%.(%d+)%.')
	if a then return a .. '.' .. b .. '.x.x' end
	return (ip:sub(1, 6)) .. '...'
end

local function licenseOf(id)
	for _, v in ipairs(GetPlayerIdentifiers(id) or {}) do
		if v:sub(1, 8) == 'license:' then return v end
	end
	return nil
end

local function bypass(id)
	return C.BypassAce and IsPlayerAceAllowed(id, C.BypassAce) or false
end

local trusted = {}
for _, ip in ipairs(C.Connections.TrustedIps or {}) do trusted[ip] = true end

local function tell(id, text, kind)
	if GetResourceState('vimp-notify') == 'started' then
		exports['vimp-notify']:Notify(id, text, kind or 'warning', 7000, 'Guard')
	else
		TriggerClientEvent('chat:addMessage', id, { args = { 'Guard', text } })
	end
end

local function staff()
	local list = {}
	for _, s in ipairs(GetPlayers()) do
		local id = tonumber(s)
		if id and C.AlertAce and IsPlayerAceAllowed(id, C.AlertAce) then list[#list + 1] = id end
	end
	return list
end

-- One alert of a kind about one player every 30 s (the log keeps every one).
local alerted = {}
local function alert(key, text)
	local t = nowMs()
	if alerted[key] and t - alerted[key] < 30000 then return end
	alerted[key] = t
	for _, id in ipairs(staff()) do tell(id, text, 'error') end
end

local function record(id, name, kind, detail)
	local e = { at = os.date('%Y-%m-%d %H:%M:%S'), id = id, name = name, kind = kind, detail = detail }
	log[#log + 1] = e
	if #log > LOG_KEEP then table.remove(log, 1) end
	print(('guard: [%s] %s%s: %s'):format(kind, name or '?', id and (' (' .. id .. ')') or '', detail))
	return e
end

-- ---- strikes ---------------------------------------------------------------------------------------------------
-- By license, so a kick does not wipe them: a player back from a kick keeps theirs until they go with time.
local strikes = {}         -- license (or 'id:<n>') -> count
local exemptUntil = {}     -- id -> ms

local function who(id) return licenseOf(id) or ('id:' .. tostring(id)) end

local function punish(id, reason)
	local n = strikes[who(id)] or 0
	local name = GetPlayerName(id) or '?'
	if C.Strikes.BanAt > 0 and n >= C.Strikes.BanAt then
		if IsPrincipalAceAllowed('resource.' .. GetCurrentResourceName(), 'command.ban') then
			record(id, name, 'ban', ('%d strikes, last: %s'):format(n, reason))
			ExecuteCommand(('ban %d %d vimp-guard: %s'):format(id, C.Strikes.BanMinutes, reason))
		else
			record(id, name, 'kick', ('%d strikes (would ban: give the resource ACE command.ban), last: %s'):format(n, reason))
		end
		DropPlayer(id, 'vimp-guard: ' .. reason)
		strikes[who(id)] = nil
	elseif n >= C.Strikes.KickAt then
		record(id, name, 'kick', ('%d strikes, last: %s'):format(n, reason))
		DropPlayer(id, 'vimp-guard: ' .. reason)
	end
end

local function finding(id, kind, detail, points)
	if not id then return end
	local name = GetPlayerName(id) or '?'
	record(id, name, kind, detail)
	alert(id .. ':' .. kind, ('%s (%d): %s'):format(name, id, detail))
	points = tonumber(points) or 0
	if points > 0 and GetPlayerName(id) and not bypass(id) then
		local k = who(id)
		strikes[k] = (strikes[k] or 0) + points
		punish(id, detail)
	end
end

CreateThread(function()
	while true do
		Wait(math.max(1, C.Strikes.DecayMinutes) * 60000)
		for k, n in pairs(strikes) do strikes[k] = n > 1 and n - 1 or nil end
	end
end)

-- ---- known players (for the lockdown) --------------------------------------------------------------------------
local function playedMinutes(license)
	return license and GetResourceKvpInt('played:' .. license) or 0
end

CreateThread(function()
	while true do
		Wait(60000)
		for _, s in ipairs(GetPlayers()) do
			local l = licenseOf(tonumber(s))
			if l then
				local m = GetResourceKvpInt('played:' .. l)
				if m < 100000 then SetResourceKvpInt('played:' .. l, m + 1) end
			end
		end
	end
end)

-- ---- connections -----------------------------------------------------------------------------------------------
local tries = {}           -- ip -> { ms, ... }
local blocked = {}         -- ip -> ms until
local joins = {}           -- ms of every try, for the lockdown
local admitted = {}       -- ip -> { license -> ms }: let in here, maybe still joining (not in GetPlayers yet)
local lockdownMode = 'auto' -- 'auto', 'on' or 'off'
local lockdownUntil = 0

local function lockdown()
	if lockdownMode == 'on' then return true end
	if lockdownMode == 'off' or not C.Lockdown.Auto then return false end
	return nowMs() < lockdownUntil
end

local function nameProblem(name, license, src)
	local N = C.Names
	local len = utf8.len(name) or #name
	if len < N.Min then return 'too short' end
	if len > N.Max then return 'too long' end
	if name:find('%c') or not name:find('%S') then return 'invisible characters' end
	local low = name:lower()
	for _, w in ipairs(N.Blocked or {}) do
		if w ~= '' and low:find(w:lower(), 1, true) then return 'a blocked word' end
	end
	if not bypass(src) then
		for _, w in ipairs(N.Reserved or {}) do
			if w ~= '' and low:find(w:lower(), 1, true) then return ('"%s" is kept for the staff'):format(w) end
		end
	end
	if N.NoDuplicates then
		for _, s in ipairs(GetPlayers()) do
			local id = tonumber(s)
			local other = GetPlayerName(id)
			if other and other:lower() == low and licenseOf(id) ~= license then return 'someone online has it' end
		end
	end
	return nil
end

AddEventHandler('playerConnecting', function(name, setKickReason, deferrals)
	local src = source
	local t = nowMs()
	local ip = ipOf(GetPlayerEndpoint(src))
	local license = licenseOf(src)
	local M = C.Connections.Message
	local function refuse(kind, detail, text)
		record(nil, name, kind, detail .. ' from ' .. ip)
		alert('conn:' .. kind, ('%s refused: %s (%s)'):format(name, detail, maskIp(ip)))
		setKickReason(text)
		CancelEvent()
	end

	-- The lockdown counts every try, the staff's too.
	joins[#joins + 1] = t
	local since = t - C.Lockdown.Seconds * 1000
	while joins[1] and joins[1] < since do table.remove(joins, 1) end
	if C.Lockdown.Auto and lockdownMode == 'auto' and #joins >= C.Lockdown.Joins then
		if t >= lockdownUntil then
			record(nil, nil, 'lockdown', ('%d tries to join in %d s: only known players for %d minutes'):format(#joins, C.Lockdown.Seconds, C.Lockdown.Minutes))
			for _, id in ipairs(staff()) do tell(id, 'Lockdown: too many joins at once, only known players get in', 'error') end
		end
		lockdownUntil = t + C.Lockdown.Minutes * 60000
	end

	if bypass(src) or trusted[ip] then return end

	if blocked[ip] and t < blocked[ip] then
		local mins = math.max(1, math.ceil((blocked[ip] - t) / 60000))
		setKickReason(M.flood:format(mins))
		return CancelEvent()
	end
	local list = tries[ip] or {}
	while list[1] and list[1] < t - 60000 do table.remove(list, 1) end
	list[#list + 1] = t
	tries[ip] = list
	if #list > C.Connections.PerIpPerMinute then
		blocked[ip] = t + C.Connections.BlockMinutes * 60000
		tries[ip] = nil
		return refuse('flood', ('%d tries in a minute, blocked %d min'):format(#list, C.Connections.BlockMinutes), M.flood:format(C.Connections.BlockMinutes))
	end

	if C.Connections.RequireLicense and not license then
		return refuse('license', 'no license', M.license)
	end
	if lockdown() and playedMinutes(license) < C.Lockdown.KnownAfterMinutes then
		return refuse('lockdown', 'not known during the lockdown', M.lockdown)
	end
	if C.Connections.MaxPerIp > 0 then
		-- Online from this address, and let in during the last 30 s but not in yet (players who join at the same
		-- moment are all still connecting, so GetPlayers alone would let each of them in).
		local here, online = 0, {}
		for _, s in ipairs(GetPlayers()) do
			local id = tonumber(s)
			local l = licenseOf(id) or ('id:' .. s)
			online[l] = true
			if ipOf(GetPlayerEndpoint(id)) == ip and l ~= license then here = here + 1 end
		end
		local mine = admitted[ip] or {}
		for l, at in pairs(mine) do
			if t - at > 30000 or online[l] then mine[l] = nil  -- in now: counted above
			elseif l ~= license then here = here + 1 end
		end
		if here >= C.Connections.MaxPerIp then
			return refuse('per-ip', ('%d players online from the same address'):format(here), M.perIp)
		end
	end
	local why = nameProblem(name, license, src)
	if why then
		return refuse('name', ('name "%s": %s'):format(name, why), C.Names.Message:format(name, why))
	end
	if license then
		admitted[ip] = admitted[ip] or {}
		admitted[ip][license] = t
	end
end)

-- ---- chat ------------------------------------------------------------------------------------------------------
local chat = {}            -- id -> { times = {}, muteUntil, mutes, last, lastAt, repeats }

local TLDS = { 'com', 'net', 'org', 'gg', 'io', 'xyz', 'ru', 'me', 'tv', 'app', 'link', 'shop', 'store', 'site', 'online', 'es', 'cl', 'ar', 'mx' }

local function hasLink(line)
	local low = line:lower()
	for _, ok in ipairs(C.Chat.AllowedLinks or {}) do
		if ok ~= '' and low:find(ok:lower(), 1, true) then return false end
	end
	if low:find('https?://') or low:find('www%.') or low:find('discord%.gg') or low:find('discord%.com/invite')
		or low:find('%d+%.%d+%.%d+%.%d+') then
		return true
	end
	for _, tld in ipairs(TLDS) do
		if low:find('[%w%-]+%.' .. tld .. '%f[^%w]') then return true end
	end
	return false
end

AddEventHandler('chatMessage', function(src, name, line)
	src = tonumber(src) or source
	if bypass(src) then return end
	local t = nowMs()
	local s = chat[src] or { times = {}, mutes = 0, muteUntil = 0, repeats = 0, lastAt = 0 }
	chat[src] = s
	line = tostring(line or '')

	if t < s.muteUntil then
		CancelEvent()
		return tell(src, ('You are muted for %d s (spam)'):format(math.ceil((s.muteUntil - t) / 1000)))
	end

	while s.times[1] and s.times[1] < t - C.Chat.Seconds * 1000 do table.remove(s.times, 1) end
	s.times[#s.times + 1] = t
	if #s.times > C.Chat.Lines then
		local secs = C.Chat.MuteSeconds * (2 ^ s.mutes)
		s.mutes = s.mutes + 1
		s.muteUntil = t + secs * 1000
		s.times = {}
		CancelEvent()
		finding(src, 'chat-flood', ('%d lines in %d s: muted %d s'):format(C.Chat.Lines + 1, C.Chat.Seconds, secs), 1)
		return tell(src, ('Too many lines: muted for %d s'):format(secs))
	end

	local norm = line:lower():gsub('%s+', ' ')
	if norm == s.last and t - s.lastAt < 30000 then
		s.repeats = s.repeats + 1
	else
		s.last, s.repeats = norm, 1
	end
	s.lastAt = t
	if s.repeats >= C.Chat.Repeats then
		CancelEvent()
		return tell(src, 'You said that already')
	end

	if C.Chat.BlockLinks and hasLink(line) then
		CancelEvent()
		finding(src, 'chat-link', ('a link or address: "%s"'):format(line:sub(1, 80)), 1)
		return tell(src, 'Links and addresses are not allowed in the chat')
	end
	local low = line:lower()
	for _, w in ipairs(C.Chat.BlockedWords or {}) do
		if w ~= '' and low:find(w:lower(), 1, true) then
			CancelEvent()
			finding(src, 'chat-word', ('a blocked word: "%s"'):format(line:sub(1, 80)), 0)
			return tell(src, 'That line has a word not allowed here')
		end
	end
end)

-- ---- movement --------------------------------------------------------------------------------------------------
local last = {}            -- id -> { x, y, z, t }
local outSaid = {}         -- id -> ms: out of the map, said once every 30 s

local function exempt(id, ms)
	id = tonumber(id)
	if not id then return end
	exemptUntil[id] = math.max(exemptUntil[id] or 0, nowMs() + (tonumber(ms) or 10000))
	last[id] = nil
end

-- vimp-death moves players to a hospital, and the game respawns them: not teleports.
AddEventHandler('vimp-death:playerDied', function(id) exempt(id, 60000) end)
AddEventHandler('vimp-death:playerRespawned', function(id) exempt(id, 15000) end)

CreateThread(function()
	local M = C.Movement
	if not M.Enabled then return end
	while true do
		Wait(1000)
		local t = nowMs()
		for _, s in ipairs(GetPlayers()) do
			local id = tonumber(s)
			local p = GetEntityCoords(GetPlayerPed(id))
			local x, y, z = p.x, p.y, p.z
			if (x ~= 0.0 or y ~= 0.0 or z ~= 0.0) and not bypass(id) then
				local l = last[id]
				local free = exemptUntil[id] and t < exemptUntil[id]
				if l and not free then
					local secs = math.max(1.0, (t - l.t) / 1000)
					local d = math.sqrt((x - l.x) ^ 2 + (y - l.y) ^ 2 + (z - l.z) ^ 2)
					if d > M.TeleportMeters * secs then
						finding(id, 'teleport', ('%.0f m in %.1f s (%.0f %.0f %.0f to %.0f %.0f %.0f)'):format(d, secs, l.x, l.y, l.z, x, y, z), M.Points)
					end
				end
				if not free and (math.sqrt(x * x + y * y) > M.MaxDistance or z < M.MinZ) and t - (outSaid[id] or -30000) >= 30000 then
					outSaid[id] = t
					finding(id, 'out-of-map', ('at %.0f %.0f %.0f'):format(x, y, z), M.Points)
				end
				last[id] = { x = x, y = y, z = z, t = t }
			end
		end
	end
end)

-- ---- hits ------------------------------------------------------------------------------------------------------
AddEventHandler('weaponDamageEvent', function(sender, data)
	local K = C.Combat
	if not K.Enabled or type(data) ~= 'table' then return end
	local from = tonumber(sender) or tonumber(source)
	if not from or not GetPlayerName(from) then return end
	local dmg = tonumber(data.weaponDamage) or 0
	if dmg > K.MaxDamage and not bypass(from) then
		if K.Cancel then CancelEvent() end
		finding(from, 'damage', ('%d damage in one hit on %s (weapon %s)%s'):format(dmg, tostring(data.hitGlobalId),
			tostring(data.weaponType), K.Cancel and ', stopped' or ''), K.Points)
	end
end)

AddEventHandler('playerDropped', function()
	local id = source
	chat[id], last[id], exemptUntil[id], outSaid[id] = nil, nil, nil, nil
	local l = licenseOf(id)
	if l then for _, mine in pairs(admitted) do mine[l] = nil end end
end)

-- ---- exports ---------------------------------------------------------------------------------------------------
exports('Exempt', exempt)
exports('Strike', function(id, reason, points)
	id = tonumber(id)
	if not id or not GetPlayerName(id) then return false end
	finding(id, 'resource', ('%s (from %s)'):format(tostring(reason or 'reported'), GetInvokingResource() or '?'), tonumber(points) or 1)
	return true
end)
exports('IsMuted', function(id) local s = chat[tonumber(id)] return s ~= nil and nowMs() < s.muteUntil end)
exports('IsLockdown', lockdown)
exports('GetLog', function(n)
	local out = {}
	for i = math.max(1, #log - (tonumber(n) or 20) + 1), #log do out[#out + 1] = log[i] end
	return out
end)

-- ---- /guard ----------------------------------------------------------------------------------------------------
local function reply(src, text)
	if src == 0 then
		for l in tostring(text):gmatch('[^\n]+') do print('guard: ' .. l) end
	else
		tell(src, text, 'info')
	end
end

RegisterCommand('guard', function(src, args)
	local cmd = (args[1] or 'status'):lower()
	if cmd == 'status' then
		local nb, ns = 0, 0
		for _, u in pairs(blocked) do if u > nowMs() then nb = nb + 1 end end
		for _ in pairs(strikes) do ns = ns + 1 end
		return reply(src, ('lockdown %s%s, %d address(es) blocked, %d player(s) with strikes, %d finding(s) logged'):format(
			lockdownMode, lockdown() and ' (active)' or '', nb, ns, #log))
	elseif cmd == 'log' then
		local n = math.max(1, math.min(50, tonumber(args[2]) or 10))
		if #log == 0 then return reply(src, 'nothing logged') end
		local lines = {}
		for i = math.max(1, #log - n + 1), #log do
			local e = log[i]
			lines[#lines + 1] = ('%s [%s] %s%s: %s'):format(e.at:sub(12), e.kind, e.name or '?', e.id and (' (' .. e.id .. ')') or '', e.detail)
		end
		return reply(src, table.concat(lines, '\n'))
	elseif cmd == 'lockdown' then
		local m = (args[2] or ''):lower()
		if m ~= 'on' and m ~= 'off' and m ~= 'auto' then return reply(src, 'usage: guard lockdown on|off|auto') end
		lockdownMode = m
		if m == 'auto' then lockdownUntil = 0 end
		record(nil, src == 0 and 'console' or GetPlayerName(src), 'lockdown', 'set ' .. m)
		return reply(src, 'lockdown ' .. m)
	elseif cmd == 'exempt' then
		local id, mins = tonumber(args[2]), tonumber(args[3]) or 1
		if not id or not GetPlayerName(id) then return reply(src, 'usage: guard exempt <id> [minutes]') end
		exempt(id, mins * 60000)
		return reply(src, ('%s is not checked for teleports for %d min'):format(GetPlayerName(id), mins))
	elseif cmd == 'strikes' then
		local id = tonumber(args[2])
		if not id then return reply(src, 'usage: guard strikes <id>') end
		return reply(src, ('%s: %d strike(s)'):format(GetPlayerName(id) or '?', strikes[who(id)] or 0))
	elseif cmd == 'clear' then
		local id = tonumber(args[2])
		if not id then return reply(src, 'usage: guard clear <id>') end
		strikes[who(id)] = nil
		if chat[id] then chat[id].muteUntil, chat[id].mutes = 0, 0 end
		return reply(src, ('%s: strikes and mute cleared'):format(GetPlayerName(id) or '?'))
	elseif cmd == 'unblock' then
		local what = args[2]
		if not what then return reply(src, 'usage: guard unblock <address|all>') end
		if what == 'all' then blocked, tries = {}, {} else blocked[what], tries[what] = nil, nil end
		return reply(src, 'unblocked ' .. what)
	end
	reply(src, 'usage: guard status|log [n]|lockdown on|off|auto|exempt <id> [min]|strikes <id>|clear <id>|unblock <address|all>')
end, true)

CreateThread(function()
	print(('guard: on (connections %d/min per address, %d per address, lockdown %s; chat %d lines/%d s; teleport %d m/s; hits over %d)'):format(
		C.Connections.PerIpPerMinute, C.Connections.MaxPerIp, C.Lockdown.Auto and 'auto' or 'off', C.Chat.Lines, C.Chat.Seconds,
		C.Movement.TeleportMeters, C.Combat.MaxDamage))
	if not IsPrincipalAceAllowed('resource.' .. GetCurrentResourceName(), 'command.ban') then
		print('guard: no ACE command.ban for this resource: strikes past BanAt kick instead of ban (add_ace resource.' .. GetCurrentResourceName() .. ' command.ban allow)')
	end
end)
