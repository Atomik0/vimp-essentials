# vimp-guard

Protections for a VI:MP server. Everything runs on the server: a player can change their game, not the server.

| Check | What it does |
| --- | --- |
| Connection flood | More than `PerIpPerMinute` tries to join from one address in a minute: that address waits `BlockMinutes` |
| Players per address | At most `MaxPerIp` online from one address (players still joining count too) |
| License | A client that sends no license is refused |
| Lockdown | `Joins` tries within `Seconds` (a flood of bots): for `Minutes`, only players who already played `KnownAfterMinutes` here get in |
| Names | Length, invisible characters, staff names (`Reserved`), blocked words, a name someone online already has |
| Chat flood | More than `Lines` lines in `Seconds`: muted, twice as long each time |
| Chat repeats | The same line `Repeats` times in 30 s: the copies are not sent |
| Chat links | Links, invites, addresses and domains are not sent (`AllowedLinks` lets yours through), 1 strike |
| Teleports | Farther than `TeleportMeters` in a second, or outside the map |
| Hits | More than `MaxDamage` in one hit (VI:MP already caps hits at 250, 20 a second, 1000 m) |

Every finding is printed on the console, kept for `/guard log`, and told to online staff (ACE `vimp.guard.alerts`,
through vimp-notify when it runs). A finding can give strikes (`Points`); one strike goes every `DecayMinutes`;
`KickAt` strikes kick, `BanAt` strikes ban for `BanMinutes` with VI:MP's own bans (`bans.json`, `banlist`,
`unban`). Strikes follow the player's license, so coming back after a kick does not wipe them.

Teleports and hits only log by default (`Points = 0`): admin teleports, the trainer's and respawns are teleports
too, and weapons differ. Give them points once you know your server's normal.

## Setup

```cfg
ensure vimp-guard
add_ace resource.vimp-guard command.ban allow     # to ban; without it, kicks instead
add_ace group.admin command.guard allow
add_ace group.admin vimp.guard.alerts allow
add_ace group.admin vimp.guard.bypass allow        # staff are never checked
```

## Staff

| Command | |
| --- | --- |
| `/guard status` | lockdown, blocked addresses, players with strikes |
| `/guard log [n]` | the last findings |
| `/guard lockdown on\|off\|auto` | |
| `/guard exempt <id> [minutes]` | no teleport checks for a while (before you move someone far) |
| `/guard strikes <id>`, `/guard clear <id>` | a player's strikes; clear also lifts a chat mute |
| `/guard unblock <address\|all>` | |

## For other resources (server)

```lua
exports['vimp-guard']:Exempt(playerId, ms)          -- before your resource teleports a player
exports['vimp-guard']:Strike(playerId, reason, points)
exports['vimp-guard']:IsMuted(playerId)
exports['vimp-guard']:IsLockdown()
exports['vimp-guard']:GetLog(n)
```

vimp-death's deaths and respawns are forgiven by themselves.

## What it cannot see

Health, god mode, what a player drives, spawned objects and floods below the game's own protocol: the server does
not get them, so no resource can check them. VI:MP itself limits network events (FiveM's limits), chat lines,
hits and weapon drops.
