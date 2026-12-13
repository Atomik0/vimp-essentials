-- vimp-timeweather, client side: puts the server's clock and weather (GlobalState.vimpWorld) into this game, once
-- a second. The game's own scripts change the weather now and then, so it is said again each time; the clock is set
-- when it is 2 minutes or more off (or stands still), so it runs smoothly in between.

local world = nil
local yielded = false
local appliedWeather = nil

local function trainerOwnsWorld()
	return Config.YieldToTrainer and type(GlobalState.vimpTrainerWorld) == 'table'
end

local function apply(force)
	if not world then return end
	if trainerOwnsWorld() then
		if not yielded then
			yielded = true
			print('timeweather: vimp-trainer set the world: its time and weather win here')
		end
		return
	elseif yielded then
		yielded = false
		force = true
	end
	local h, m = GetClockHours(), GetClockMinutes()
	local diff = math.abs((h * 60 + m) - (world.hour * 60 + world.minute))
	if diff > 720 then diff = 1440 - diff end
	if force or world.frozen or diff >= 2 then
		SetClockTime(world.hour, world.minute, 0, false)
	end
	PauseClock(world.frozen and true or false, false)
	if world.weather then
		SetWeatherType(world.weather, true, false, true, 0.0, false, false)
		if appliedWeather ~= world.weather then
			appliedWeather = world.weather
			print('timeweather: weather ' .. world.weather)
		end
	end
end

AddStateBagChangeHandler('vimpWorld', 'global', function(_, _, value)
	world = type(value) == 'table' and value or nil
	apply(true)
end)

CreateThread(function()
	world = type(GlobalState.vimpWorld) == 'table' and GlobalState.vimpWorld or nil
	apply(true)
	while true do
		Wait(1000)
		apply(false)
	end
end)
