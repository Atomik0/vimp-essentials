-- vimp-persist, client side: once the world is up, asks the server for this player's saved state and puts it back
-- (body, clothes, place, health); from then on looks at the state every 5 s and sends it when it changed, and at
-- least every Config.SaveEverySeconds. The place is only sent while the player stands on their own feet (not in a vehicle, not
-- falling, not in the air, not ragdolled), so a player never comes back in mid-air or in a car that is gone.

local T = Config.Text[Config.Lang] or Config.Text.en
local CHECK_MS = 5000   -- how often the state is looked at
local MOVED = 2.0       -- metres the place must change to be sent before Config.SaveEverySeconds

local function notify(text)
	if GetResourceState('vimp-notify') == 'started' then
		exports['vimp-notify']:Notify(text, 'info', 5000)
	else
		print('vimp-persist: ' .. text)
	end
end

local function worldUp()
	local ped = PlayerPedId()
	return ped ~= 0 and not GetIsLoadingScreenActive() and IsScreenFadedIn()
end

local function modelOf(ped)
	local m = GetEntityModel(ped)
	if not m or m == 0 then return nil end
	return ('0x%016X'):format(m)
end

local function outfitHashes()
	local list = GetPlayerOutfit and GetPlayerOutfit() or nil
	if type(list) ~= 'table' or #list == 0 then return nil end
	local out = {}
	for i = 1, math.min(#list, 64) do
		local h = list[i] and tonumber(list[i].hash)
		if h and h ~= 0 then out[#out + 1] = h & 0xFFFFFFFF end
	end
	return #out > 0 and out or nil
end

local function onOwnFeet(ped)
	return not IsPedInAnyVehicle(ped, false, false, false) and not IsPedFalling(ped) and not IsEntityInAir(ped)
		and not IsPedRagdoll(ped)
end

-- ---- putting back -------------------------------------------------------------------------------------------------
-- The body: asked once the game takes it (SetPlayerModel says false while it cannot yet), then waited for, 10 s at most.
local function applyModel(model)
	if modelOf(PlayerPedId()) == model then return true end  -- both written by modelOf
	local giveUp = GetGameTimer() + 10000
	repeat
		if SetPlayerModel(PlayerId(), model) then
			repeat Wait(100) until GetPlayerModelChangeState() ~= 1 or GetGameTimer() > giveUp
			return GetPlayerModelChangeState() == 2
		end
		Wait(250)
	until GetGameTimer() > giveUp
	return false
end

local function restore(s)
	if s.model and Config.Keep.model then
		if not applyModel(s.model) then print(('vimp-persist: could not change the body to %s'):format(s.model)) end
	end
	if s.outfit and Config.Keep.outfit and SetPlayerOutfit then
		Wait(500)
		local ok, why = SetPlayerOutfit(s.outfit)
		if not ok then print(('vimp-persist: the clothes were not put back (%s)'):format(tostring(why))) end
	end
	local ped = PlayerPedId()
	if s.x and s.y and s.z and Config.Keep.position then
		RequestCollisionAtCoord(s.x + 0.0, s.y + 0.0, s.z + 0.0)
		FreezeEntityPosition(ped, true)
		SetEntityCoords(ped, s.x + 0.0, s.y + 0.0, s.z + 0.0)
		SetEntityHeading(ped, (s.h or 0.0) + 0.0)
		Wait(1000)  -- the ground around the place is loaded before the player may fall on it
		FreezeEntityPosition(ped, false)
	end
	if s.health and Config.Keep.health then
		local max = GetEntityMaxHealth(ped)
		SetEntityHealth(ped, math.floor(max and max > 0 and math.min(s.health, max) or s.health))
	end
	notify(T.back)
end

-- ---- sending ------------------------------------------------------------------------------------------------------
local function sameList(a, b)
	if a == b then return true end
	if not a or not b or #a ~= #b then return false end
	for i = 1, #a do
		if a[i] ~= b[i] then return false end
	end
	return true
end

local function keepSending()
	local last = { at = 0 }
	while true do
		Wait(CHECK_MS)
		local ped = PlayerPedId()
		if ped ~= 0 and not IsEntityDead(ped) and not IsPlayerDead(PlayerId()) then
			local s = {}
			local changed = false
			if Config.Keep.position and onOwnFeet(ped) then
				local c = GetEntityCoords(ped)
				s.pos = { x = c.x, y = c.y, z = c.z, h = GetEntityHeading(ped) }
				if not last.pos or #(vector3(c.x, c.y, c.z) - vector3(last.pos.x, last.pos.y, last.pos.z)) > MOVED then changed = true end
			end
			if Config.Keep.health then
				s.health = GetEntityHealth(ped)
				if s.health ~= last.health then changed = true end
			end
			if Config.Keep.model then
				s.model = modelOf(ped)
				if s.model ~= last.model then changed = true end
			end
			if Config.Keep.outfit then
				s.outfit = outfitHashes()
				if not sameList(s.outfit, last.outfit) then changed = true end
			end
			local now = GetGameTimer()
			if changed or now - last.at >= (tonumber(Config.SaveEverySeconds) or 30) * 1000 then
				TriggerServerEvent('vimp-persist:state', s)
				last = { at = now, pos = s.pos or last.pos, health = s.health, model = s.model, outfit = s.outfit }
			end
		end
	end
end

-- ---- start --------------------------------------------------------------------------------------------------------
local answered = false

RegisterNetEvent('vimp-persist:restore', function(s)
	if answered then return end
	answered = true
	CreateThread(function()
		if type(s) == 'table' then restore(s) end
		keepSending()
	end)
end)

CreateThread(function()
	local since = nil
	local wait = (tonumber(Config.RestoreAfterSeconds) or 6) * 1000
	while true do
		if worldUp() then
			since = since or GetGameTimer()
			if GetGameTimer() - since >= wait then break end
		else
			since = nil
		end
		Wait(250)
	end
	TriggerServerEvent('vimp-persist:ready')
end)
