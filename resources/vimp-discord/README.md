# vimp-discord

A player's Discord account, put to use on your VI:MP server:

- **Roles as groups.** A Discord role gives one or more ACE groups (`group.admin`, `group.vip`...) while the player
  is on the server. Take the role away in Discord and the group goes too.
- **Who may join.** Everybody, only players who linked their Discord, only members of your Discord, or only members
  with a given role.
- **A log in a Discord channel.** Who joined, who left and why, and who was turned away.
- **Commands for staff** (`/discord`) and **exports** for your other resources.

Needs **VI:MP 0.3.5-beta.5 or later**, on the server and in the players' games.

## How it works

1. A player links their Discord **once**, in the VI:MP launcher: **Settings > Discord account > Link Discord**. The
   browser opens resources.vimp.app, where they sign in with Discord and press **Link**.
2. From then on, every server they join gets the identifier `discord:<id>`. resources.vimp.app checks it before
   `playerConnecting`, so nobody can pass off someone else's account as their own.
3. vimp-discord reads that id, asks your Discord bot for the player's roles, and does the rest.

A player who has not linked has no `discord:` identifier. With `Config.Join = 'anyone'` they still join, without
Discord roles. With any other rule they are told how to link.

## Quick start

1. Put the `vimp-discord` folder in your server's `resources` folder (the launcher's Resources tab does it for you).
2. Fill in `config.lua`, as described in the next section.
3. Add this to `server.cfg`:

   ```cfg
   ensure vimp-discord
   # Let the resource give and take groups:
   add_ace resource.vimp-discord command.add_principal allow
   add_ace resource.vimp-discord command.remove_principal allow
   # Who may use /discord:
   add_ace group.admin command.discord allow
   ```

4. Start the server. The console says, for example, `discord: join member, bot set, log on`. `/discord status`
   tells you whether everything is in place.

Put `ensure vimp-discord` **before** the resources that check groups while a player joins (`vimp-whitelist`,
queues). That way the groups are already given when those resources look.

## Setting up the bot

The bot is only needed for roles and for `Config.Join` `'member'` or `'role'`. For `'anyone'` or `'linked'` with no
roles, leave it empty.

1. Go to [discord.com/developers/applications](https://discord.com/developers/applications) and choose **New
   Application**, with any name.
2. Open **Bot > Reset Token** and copy the token into `Config.BotToken`. The bot needs **no privileged intent**: it
   reads one member at a time.
3. Invite the bot to your Discord. Open **OAuth2 > URL Generator**, tick the `bot` scope, leave every permission
   unticked, open the URL it makes and pick your server.
4. Turn on **Developer mode** in Discord (Settings > Advanced). Then right-click your server and choose **Copy Server
   ID**, and put it in `Config.GuildId`.
5. Right-click each role you want to use (Server settings > Roles) and choose **Copy Role ID**.

`config.lua` holds the bot token. It is loaded by the server only (`server_scripts`) and never sent to players.
Keep your copy private, and do not publish it in a repository. If the token leaks, reset it in the Developer
Portal.

## config.lua

| Setting | Default | What it does |
| --- | --- | --- |
| `Config.BotToken` | `''` | The bot's token |
| `Config.GuildId` | `''` | Your Discord server's id |
| `Config.Roles` | `{}` | Discord role id to one group or a list of groups (below) |
| `Config.Join` | `'anyone'` | `'anyone'`, `'linked'`, `'member'` or `'role'` (below) |
| `Config.JoinRoles` | `{}` | With `'role'`: the role ids that may join, any one of them |
| `Config.Messages` | | What a turned-away player reads: `notLinked`, `notMember`, `noRole`, `unavailable` |
| `Config.KickWhenAccessLost` | `true` | A player on the server who left your Discord or lost every joining role is put out at the next check |
| `Config.BypassAce` | `'vimp.discord.bypass'` | Players with this ACE always get in (your staff); empty for nobody |
| `Config.WhitelistLetsIn` | `false` | Also let in the players on vimp-whitelist's list (below) |
| `Config.LetInWhenDiscordDown` | `false` | When Discord cannot be reached: `true` lets players in (without roles); `false` turns them away when `Config.Join` is `'member'` or `'role'` |
| `Config.Webhook` | `''` | A channel's webhook URL for the log; empty for no log |
| `Config.Log` | all `true` | Which events go to the log: `join`, `leave`, `refused` |
| `Config.CacheSeconds` | `300` | How often the players' roles are read again, in seconds (30 at least) |

### Roles

```lua
Config.Roles = {
    ['123456789012345678'] = 'group.admin',                 -- Staff
    ['234567890123456789'] = 'group.mod',                   -- Moderator
    ['345678901234567890'] = { 'group.vip', 'group.donor' }, -- VIP: two groups
}
```

A group's permissions are set in `server.cfg` as usual. For example:

```cfg
add_ace group.admin command allow                   # every command
add_ace group.mod command.kick allow
add_ace group.wl vimp.whitelist.bypass allow        # with vimp-whitelist: a Discord role lets them in
```

- **When groups are given:** when the player joins.
- **When groups are taken back:**
  - when the player leaves;
  - when the role is removed in Discord (the roles are read again every `Config.CacheSeconds`, or at once with
    `/discord refresh`);
  - when the resource stops.
- **Group names** may hold only letters, digits, `.`, `_` and `-`. Any other name is skipped, with a warning in the
  console.

### Who may join

| `Config.Join` | Who gets in | Needs the bot |
| --- | --- | --- |
| `'anyone'` | Everybody. Discord only gives roles | Only for roles |
| `'linked'` | Players who linked their Discord in the launcher | Only for roles |
| `'member'` | Members of your Discord | Yes |
| `'role'` | Members with one of `Config.JoinRoles` | Yes |

A turned-away player reads the matching `Config.Messages` line, so they know what to do.

**Losing access while playing.** The roles are read again every `Config.CacheSeconds` (and with `/discord
refresh`). A player who left your Discord, or lost every role of `Config.JoinRoles`, is put out then with the same
message, unless `Config.KickWhenAccessLost` is `false`. Only Discord's answer does that: when Discord cannot be
reached, nobody is put out.

**Who always gets in.**
- Players with `Config.BypassAce` (`vimp.discord.bypass`). Give it to your staff, so an unlinked account or a
  Discord outage never locks them out:

  ```cfg
  add_ace group.admin vimp.discord.bypass allow
  add_principal identifier.license:abc123... group.admin
  ```

- With `Config.WhitelistLetsIn = true` and vimp-whitelist running: the players on its list (`/wl add`). That is
  "a Discord role **or** the list", for players who cannot link Discord, or whose connection the server cannot
  check (a VPN such as Radmin, or a host that dials out from another address). vimp-whitelist still turns away
  everyone who is not listed while its own check is on: turn it off with `/wl off` to use the list only this way.

**Discord's rate limit.** When many players join at once (after a restart), Discord may ask the server to slow
down. The resource then waits as long as Discord asks, up to 20 seconds, and tries again, instead of turning the
player away.

### The log

1. In your Discord, open the channel's settings and go to **Integrations > Webhooks > New Webhook**.
2. Choose **Copy Webhook URL** and paste it into `Config.Webhook`.

Each join, leave and refusal is posted with:
- the player's name;
- the server id;
- their Discord, as a mention, which pings nobody;
- their license.

Posts go out at most one a second, and Discord's rate limit is respected. Player names are escaped, so a name
cannot break the formatting.

## Staff commands

| Command | What it shows or does |
| --- | --- |
| `/discord status` | The join rule; whether the bot, the two ACEs and the log are set; how many players linked |
| `/discord who <id>` | A player's Discord id, whether they are a member, and the groups they got |
| `/discord refresh [id]` | Reads the roles again now, for one player or everyone |

Restricted to ACE `command.discord`. The console may always use it.

## For other resources (server)

```lua
exports['vimp-discord']:GetDiscordId(source)              -- '123456789012345678' or nil
exports['vimp-discord']:IsDiscordMember(source)           -- true / false
exports['vimp-discord']:GetDiscordRoles(source)           -- { '123...', '234...' } or nil
exports['vimp-discord']:HasDiscordRole(source, '123...')  -- true / false
exports['vimp-discord']:RefreshDiscord(source)            -- reads the roles again (call it in a thread)
```

Without this resource, `GetPlayerIdentifierByType(source, 'discord')` still gives `discord:<id>`. The
`add_principal identifier.discord:<id> group.admin` line in `server.cfg` still works too.

## Troubleshooting

| The console says | What to do |
| --- | --- |
| `cannot give Discord roles: add to server.cfg ...` | Add the two `add_ace resource.vimp-discord ...` lines, then restart the server |
| `Discord refused the bot token` | Reset the token in the Developer Portal and paste the new one |
| `the bot cannot read members of Discord server ...` | Invite the bot to that server, and check `Config.GuildId` |
| `Config.Join needs the bot` / `Config.Roles needs the bot` | Set `Config.BotToken` and `Config.GuildId` |
| `Config.Webhook is not a Discord webhook URL` | Copy the URL again from the channel's Webhooks |
| `the log webhook answered 404` | The webhook was deleted: make a new one |
| `... turned away (Discord unreachable: Discord rate limit)` | Discord kept asking to wait for more than 20 seconds; the player can try again |
| `... put out: no joining role` | The player lost the joining role in Discord (`Config.KickWhenAccessLost`) |

If players never get `discord:`, check three things:
- they linked their Discord in the launcher;
- they play VI:MP 0.3.5-beta.5 or later;
- the server can reach `https://resources.vimp.app`.

## Licence

MIT. By VI:MP Team, part of [vimp-essentials](https://github.com/Atomik0/vimp-essentials).
