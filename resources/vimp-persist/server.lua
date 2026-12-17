-- vimp-persist, server side: each player's last state, kept by license in the resource's KVP ('p:<license>'):
--   { x, y, z, h, health, model, outfit = { hash, ... }, seen = os.time() }
-- A player's game sends its state (client.lua); the server checks it, keeps it in memory and writes it every
-- Config.SaveEverySeconds and when the player leaves. A player who joins is sent their saved state once, when their
-- game says its world is up; until then nothing they send is kept, so the place they start at never overwrites it.

local PREFIX = 'p:'
local live = {}  -- server id -> { license, restored, state, dirty, wrote }

local function licenseOf(id)
	for _, v in ipairs(GetPlayerIdentifiers(id) or {}) do
		if v:sub(1, 8) == 'license:' then return v end
	end
	return nil
end

local function load(license)
	local ok, s = pcall(json.decode, GetResourceKvpString(PREFIX .. license) or '')
	if ok and type(s) == 'table' then return s end
	return nil
end

local function write(p)
	if not p.license or not p.state then return end
	p.state.seen = os.time()
	SetResourceKvp(PREFIX .. p.license, json.encode(p.state))
	p.dirty = false
	p.wrote = os.time()
end

local function track(id)
	local license = licenseOf(id)
	if not license then return nil end
	live[id] = { license = license, restored = false, state = load(license), dirty = false, wrote = 0 }
	return live[id]
end

-- ---- checks on what a game sends ----------------------------------------------------------------------------------
local function num(v, lo, hi)
	v = tonumber(v)
	if not v or v ~= v or v < lo or v > hi then return nil end
	return v
end

local function cleanOutfit(list)
	if type(list) ~= 'table' then return nil end
	local out = {}
	for i = 1, math.min(#list, 64) do
		local h = tonumber(list[i])
		if h and h > 0 and h <= 0xFFFFFFFF and h == math.floor(h) then out[#out + 1] = h end
	end
	return #out > 0 and out or nil
end

-- A model key is a 64-bit number, sent as a '0x...' string so no precision is lost.
local function cleanModel(m)
	if type(m) == 'string' and m:match('^0x%x+$') and #m <= 18 then return m end
	return nil
end

local function merge(state, s)
	state = state or {}
	if Config.Keep.position and type(s.pos) == 'table' then
		local x, y, z = num(s.pos.x, -20000, 20000), num(s.pos.y, -20000, 20000), num(s.pos.z, -500, 3000)
		local h = num(s.pos.h, -360, 720)
		if x and y and z and h then state.x, state.y, state.z, state.h = x, y, z, h % 360 end
	end
	if Config.Keep.health then
		local hp = num(s.health, 1, 10000)
		if hp then state.health = math.floor(hp) end
	end
	if Config.Keep.model then
		local m = cleanModel(s.model)
		if m then state.model = m end
	end
	if Config.Keep.outfit and s.outfit ~= nil then
		local o = cleanOutfit(s.outfit)
		if o then state.outfit = o end
	end
	return state
end

-- ---- events -------------------------------------------------------------------------------------------------------
AddEventHandler('playerJoining', function()
	track(source)
end)

-- The game's world is up: its saved state, or nothing (a new player, or one already restored this session).
RegisterNetEvent('vimp-persist:ready', function()
	local src = source
	local p = live[src] or track(src)
	if not p then
		TriggerClientEvent('vimp-persist:restore', src, nil)
		return
	end
	if p.restored then
		TriggerClientEvent('vimp-persist:restore', src, nil)
		return
	end
	p.restored = true
	local s = p.state
	if s then
		print(('vimp-persist: %s (%d) back at %.1f %.1f %.1f'):format(GetPlayerName(src) or '?', src, s.x or 0, s.y or 0, s.z or 0))
	end
	TriggerClientEvent('vimp-persist:restore', src, s and {
		x = Config.Keep.position and s.x or nil, y = s.y, z = s.z, h = s.h,
		health = Config.Keep.health and s.health and math.max(s.health, Config.MinHealth) or nil,
		model = Config.Keep.model and s.model or nil,
		outfit = Config.Keep.outfit and s.outfit or nil,
	} or nil)
end)

RegisterNetEvent('vimp-persist:state', function(s)
	local src = source
	local p = live[src]
	if not p or not p.restored or type(s) ~= 'table' then return end
	p.state = merge(p.state, s)
	p.dirty = true
	if os.time() - p.wrote >= (tonumber(Config.SaveEverySeconds) or 30) then write(p) end
end)

AddEventHandler('playerDropped', function()
	local p = live[source]
	live[source] = nil
	if p and p.restored and p.dirty then write(p) end
end)

AddEventHandler('onResourceStop', function(name)
	if name ~= GetCurrentResourceName() then return end
	for _, p in pairs(live) do
		if p.restored and p.dirty then write(p) end
	end
end)

-- ---- start --------------------------------------------------------------------------------------------------------
CreateThread(function()
	-- Players already in the game (the resource was restarted) are not put back: they are where they are.
	for _, id in ipairs(GetPlayers()) do
		local p = track(tonumber(id))
		if p then p.restored = true end
	end
	-- Forget players not seen for Config.ForgetAfterDays.
	local days = tonumber(Config.ForgetAfterDays) or 0
	if days > 0 then
		local old, kept, gone = os.time() - days * 86400, 0, {}
		local h = StartFindKvp(PREFIX)
		while true do
			local key = FindKvp(h)
			if not key then break end
			local ok, s = pcall(json.decode, GetResourceKvpString(key) or '')
			if ok and type(s) == 'table' and (tonumber(s.seen) or 0) >= old then
				kept = kept + 1
			else
				gone[#gone + 1] = key
			end
		end
		EndFindKvp(h)
		for _, key in ipairs(gone) do DeleteResourceKvp(key) end
		print(('vimp-persist: %d players kept, %d not seen for %d days forgotten'):format(kept, #gone, days))
	end
end)

-- For other resources (server): a player's saved state, or forget it (a new character, a wipe).
exports('GetSaved', function(id)
	local p = live[tonumber(id)]
	return p and p.state or nil
end)

exports('Forget', function(id)
	local p = live[tonumber(id)]
	if not p then return false end
	p.state, p.dirty = nil, false
	DeleteResourceKvp(PREFIX .. p.license)
	return true
end)
