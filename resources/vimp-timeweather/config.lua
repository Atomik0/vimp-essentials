Config = {}

-- The time when nothing was saved yet (or Config.Persist is false).
Config.StartHour = 12
Config.StartMinute = 0
-- Real seconds a game minute lasts (GTA's own clock: 2). 0 or less: the clock stands still (as /freezetime).
Config.SecondsPerMinute = 2
-- The real time instead: the server's clock (UTC) plus this many hours (e.g. -5 for Miami in winter, -4 in summer).
Config.RealTime = false
Config.UtcOffset = -5

-- The weather when nothing was saved yet: an id of weathers.lua.
Config.StartWeather = 'am_sunny'
-- The weather changes by itself every CycleMinutes real minutes, to one of these (weight: how often).
-- /weather <id> stops the cycle; /weather auto starts it again.
Config.Cycle = true
Config.CycleMinutes = 30
Config.CycleWeathers = {
	{ 'am_sunny', 30 }, { 'am_clear', 20 }, { 'am_scattered_clouds', 15 }, { 'am_clouds', 10 },
	{ 'am_mixed', 8 }, { 'am_overcast', 6 }, { 'am_haze', 5 }, { 'am_drizzle', 3 }, { 'am_rain', 2 },
	{ 'am_thunder', 1 },
}

-- The time, the weather and whether they run are kept between restarts (the resource's KVP).
Config.Persist = true

-- vimp-trainer keeps a world of its own: once someone sets the time or the weather there, it wins and this
-- resource stops applying its own in the games (each said in the log). false: this one always applies.
Config.YieldToTrainer = true

-- Commands (restricted: ACE command.<name>, e.g. `add_ace group.admin command.time allow`):
--   /time <hour> [minute]   /weather <id|auto|list>   /freezetime [on|off]
Config.Commands = true
