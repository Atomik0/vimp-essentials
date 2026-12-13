# vimp-timeweather

The server keeps one clock and one weather and every player's game follows them (`GlobalState.vimpWorld`).

- The clock runs at `Config.SecondsPerMinute` real seconds a game minute (GTA's own pace is 2), or follows the
  real time (`Config.RealTime`, `Config.UtcOffset`).
- The weather changes by itself every `Config.CycleMinutes` to one of `Config.CycleWeathers` (weighted).
  `/weather <id>` stops the cycle, `/weather auto` starts it again.
- Time, weather and whether they run are kept between restarts (`Config.Persist`).

## Staff

| Command | |
| --- | --- |
| `/time <hour> [minute]` | sets the time |
| `/weather <id\|auto\|list>` | sets the weather (ids in `weathers.lua`), back to the cycle, or lists them |
| `/freezetime [on\|off]` | stops or runs the clock |

Restricted: ACE `command.time`, `command.weather`, `command.freezetime`.

## For other resources (server)

```lua
exports['vimp-timeweather']:GetWorld()          -- { hour, minute, frozen, weather, cycle }
exports['vimp-timeweather']:SetTime(20, 0)
exports['vimp-timeweather']:SetWeather('am_thunder')   -- or 'auto'
exports['vimp-timeweather']:Freeze(true)
```

## With vimp-trainer

vimp-trainer keeps a world of its own. Once someone sets the time or the weather in the trainer, the trainer's
wins and this resource stops applying its own (`Config.YieldToTrainer`; each game says so in its log). Run one
of the two for the world, or leave the trainer's world alone.
