-- vimp-timeweather, server side: the world's clock and weather, which every player gets in GlobalState.vimpWorld:
--   { hour, minute, frozen, weather }
-- The clock runs here (Config.SecondsPerMinute a minute) and is said again every 10 s, so every game agrees; the
-- weather changes by itself (Config.Cycle) until staff pick one. Kept between restarts in the resource's KVP.

local KVP = 'world'

local function clampInt(v, lo, hi, def)
	local n = tonumber(v)
	if not n then return def end
	return math.max(lo, math.min(hi, math.floor(n)))
end

local function validWeather(id) return type(id) == 'string' and WeatherById[id] ~= nil end

local world = {
	hour = clampInt(Config.StartHour, 0, 23, 12),
	minute = clampInt(Config.StartMinute, 0, 59, 0),
	frozen = (tonumber(Config.SecondsPerMinute) or 2) <= 0,
	weather = validWeather(Config.StartWeather) and Config.StartWeather or 'am_sunny',
	cycle = Config.Cycle and true or false,
}

if Config.Persist then
	local saved = GetResourceKvpString(KVP)
	local ok, s = pcall(json.decode, saved or '')
	if ok and type(s) == 'table' then
		world.hour = clampInt(s.hour, 0, 23, world.hour)
		world.minute = clampInt(s.minute, 0, 59, world.minute)
		if s.frozen ~= nil then world.frozen = s.frozen and true or false end
		if validWeather(s.weather) then world.weather = s.weather end
		if s.cycle ~= nil then world.cycle = s.cycle and true or false end
	end
end

local function save()
	if Config.Persist then SetResourceKvp(KVP, json.encode(world)) end
end

local function realTime()
	local t = os.time() + math.floor((tonumber(Config.UtcOffset) or 0) * 3600)
	local d = os.date('!*t', t)
	return d.hour, d.min
end

local function publish()
	if Config.RealTime then world.hour, world.minute = realTime() end
	GlobalState:set('vimpWorld', { hour = world.hour, minute = world.minute, frozen = world.frozen, weather = world.weather }, true)
end

local function notify(src, text, kind)
	if src == 0 then return print('timeweather: ' .. text) end
	if GetResourceState('vimp-notify') == 'started' then
		exports['vimp-notify']:Notify(src, text, kind or 'info', nil, 'World')
	else
		TriggerClientEvent('chat:addMessage', src, { args = { 'World', text } })
	end
end

local function everyone(text)
	print('timeweather: ' .. text)
	if GetResourceState('vimp-notify') == 'started' then exports['vimp-notify']:Notify(-1, text, 'info', 4000, 'World') end
end

CreateThread(function()
	publish()
	print(('timeweather: %02d:%02d, %s, %s, weather %s%s'):format(world.hour, world.minute,
		Config.RealTime and ('real time UTC%+d'):format(tonumber(Config.UtcOffset) or 0) or (world.frozen and 'frozen' or 'running'),
		Config.Persist and 'saved' or 'not saved', world.weather, world.cycle and ' (cycling)' or ''))
	if GetResourceState('vimp-trainer') == 'started' then
		print('timeweather: vimp-trainer runs too: once someone sets its world, it wins in the games (Config.YieldToTrainer)')
	end
end)

-- The clock.
CreateThread(function()
	local spm = tonumber(Config.SecondsPerMinute) or 2
	local step = math.max(250, math.floor((spm > 0 and spm or 2) * 1000))
	local sinceSaid, sinceSaved = 0, 0
	while true do
		Wait(step)
		if not world.frozen and not Config.RealTime and spm > 0 then
			world.minute = world.minute + 1
			if world.minute >= 60 then
				world.minute = 0
				world.hour = (world.hour + 1) % 24
			end
		end
		sinceSaid, sinceSaved = sinceSaid + step, sinceSaved + step
		if sinceSaid >= 10000 then
			sinceSaid = 0
			publish()
		end
		if sinceSaved >= 60000 then
			sinceSaved = 0
			save()
		end
	end
end)

-- The weather cycle: a weighted pick, never the one it has now.
local function pickNext()
	local total, list = 0, {}
	for _, w in ipairs(Config.CycleWeathers or {}) do
		local id, weight = w[1], tonumber(w[2]) or 1
		if validWeather(id) and id ~= world.weather and weight > 0 then
			list[#list + 1] = { id, weight }
			total = total + weight
		end
	end
	if total <= 0 then return nil end
	local r = math.random() * total
	for _, w in ipairs(list) do
		r = r - w[2]
		if r <= 0 then return w[1] end
	end
	return list[#list][1]
end

CreateThread(function()
	local every = math.max(1, tonumber(Config.CycleMinutes) or 30) * 60000
	while true do
		Wait(every)
		if world.cycle then
			local nxt = pickNext()
			if nxt then
				world.weather = nxt
				publish()
				save()
				print('timeweather: the weather turns ' .. nxt)
			end
		end
	end
end)

AddEventHandler('onResourceStop', function(res)
	if res == GetCurrentResourceName() then save() end
end)

-- What other resources may ask: exports['vimp-timeweather']:GetWorld() / SetTime(h, m) / SetWeather(id|'auto') / Freeze(bool)
exports('GetWorld', function() return { hour = world.hour, minute = world.minute, frozen = world.frozen, weather = world.weather, cycle = world.cycle } end)
local function setTime(h, m)
	world.hour, world.minute = clampInt(h, 0, 23, world.hour), clampInt(m, 0, 59, 0)
	publish()
	save()
end
local function setWeather(id)
	if id == 'auto' then world.cycle = true
	elseif validWeather(id) then world.weather, world.cycle = id, false
	else return false end
	publish()
	save()
	return true
end
local function freeze(on)
	world.frozen = on and true or false
	publish()
	save()
end
exports('SetTime', setTime)
exports('SetWeather', setWeather)
exports('Freeze', freeze)

if Config.Commands then
	RegisterCommand('time', function(src, args)
		local h, m = tonumber(args[1]), tonumber(args[2] or 0)
		if not h or h < 0 or h > 23 or not m or m < 0 or m > 59 then
			return notify(src, ('It is %02d:%02d. Usage: /time <hour 0-23> [minute]'):format(world.hour, world.minute), 'warning')
		end
		if Config.RealTime then return notify(src, 'This server follows the real time (Config.RealTime).', 'error') end
		setTime(h, m)
		everyone(('The time is now %02d:%02d'):format(world.hour, world.minute))
	end, true)

	RegisterCommand('weather', function(src, args)
		local id = args[1] and args[1]:lower() or nil
		if id == 'list' then
			local ids = {}
			for _, w in ipairs(Weathers) do ids[#ids + 1] = w.id end
			return notify(src, table.concat(ids, ', '), 'info')
		end
		if not id or not setWeather(id) then
			return notify(src, ('Weather %s%s. Usage: /weather <id|auto|list>'):format(world.weather, world.cycle and ' (cycling)' or ''), 'warning')
		end
		everyone(id == 'auto' and 'The weather changes by itself again' or ('The weather is now ' .. WeatherById[id].name))
	end, true)

	RegisterCommand('freezetime', function(src, args)
		local a = args[1] and args[1]:lower()
		local on = a == 'on' or a == '1' or (a == nil and not world.frozen)
		if a == 'off' or a == '0' then on = false end
		freeze(on)
		everyone(on and ('The time stands at %02d:%02d'):format(world.hour, world.minute) or 'The time runs again')
	end, true)
end
