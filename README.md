# VI:MP essentials

Resources most GTA VI servers on [VI:MP](https://github.com/bcortezf/VI-MP) want, by VI:MP Team. Each folder in
`resources/` is one resource: copy it into your server's `resources` folder and `ensure` it in `server.cfg`.
They work alone; when `vimp-notify` runs, the others use it for their messages.

| Resource | What it does |
| --- | --- |
| [vimp-notify](resources/vimp-notify) | Notifications on screen: an export and an event for other resources, `/notify` for staff |
| [vimp-timeweather](resources/vimp-timeweather) | One clock and one weather for every player, a weather cycle, `/time`, `/weather`, `/freezetime`, kept between restarts |
| [vimp-death](resources/vimp-death) | A death screen with a countdown, then back healed at the nearest hospital; `/revive` for staff |
| [vimp-whitelist](resources/vimp-whitelist) | Only listed players join; `/wl add`, `/wl last` (who was turned away), `/wl accept` |
| [vimp-guard](resources/vimp-guard) | Protections: connection floods, players per address, a lockdown, names, chat spam and links, teleports, hits; strikes, kicks and bans |
| [vimp-phone](resources/vimp-phone) | VI:MP Phone: persistent phone numbers (oxmysql), contacts, voice calls over VI:MP's own voice, messages, videos, FM radio, ads, emergency services, GPS places, a wallet and notes. |
| [vimp-persist](resources/vimp-persist) | A player comes back where they left: place, heading, health, body and clothes, kept by license |
| [vimp-discord](resources/vimp-discord) | Discord roles as ACE groups, who may join by Discord (linked, member, a role), and a join and leave log in a channel |

```cfg
ensure oxmysql
ensure vimp-notify
ensure vimp-timeweather
ensure vimp-death
ensure vimp-whitelist
ensure vimp-guard
ensure vimp-phone
ensure vimp-persist
ensure vimp-discord

# Staff: the commands are restricted (ACE command.<name>). The console may always.
add_ace group.admin command.notify allow
add_ace group.admin command.time allow
add_ace group.admin command.weather allow
add_ace group.admin command.freezetime allow
add_ace group.admin command.revive allow
add_ace group.admin command.wl allow
add_ace group.admin vimp.whitelist.bypass allow
add_ace group.admin command.guard allow
add_ace group.admin vimp.guard.alerts allow
add_ace group.admin vimp.guard.bypass allow
add_ace resource.vimp-guard command.ban allow
add_ace group.admin command.discord allow
add_ace resource.vimp-discord command.add_principal allow
add_ace resource.vimp-discord command.remove_principal allow
add_principal identifier.license:<your license> group.admin
```

A player's `license:` is in the message a whitelisted server shows them, in `/wl last`, and in the first line of
their uploaded client log (`vimp_client_logs`).

Each resource has its settings in `config.lua` and its own README. Needs VI:MP 0.2.9 or newer.

## Tested

On a VI:MP 0.3.0-beta.1 server with bots: the commands, the exports, the events a client sends and what is kept
after a restart; the client scripts are compiled by the client's own Lua. In the game: see each README.

## License

MIT (`LICENSE`). Third-party material (fonts, map positions, weather ids) is listed in each resource's
`THIRD_PARTY.md`.
