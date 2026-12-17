# vimp-discord

A player's Discord, put to use on your server:

- **Roles as groups.** A Discord role gives an ACE group (`group.admin`, `group.vip`...) while the player is on the
  server. When the role is taken away in Discord, the group goes too, within `Config.CacheSeconds` or at once with
  `/discord refresh`.
- **Who may join.** Everybody, only players who linked their Discord, only members of your Discord, or only
  members with a given role (`Config.Join`).
- **A log in a Discord channel.** Who joined, who left and why, and who was turned away (`Config.Webhook`).

It needs VI:MP 0.3.5-beta.5 or later. The player links their Discord once in the launcher (**Settings > Discord
account > Link Discord**). Then every server they join gets `discord:<id>`, checked by resources.vimp.app, so
nobody can claim someone else's account. A player who has not linked has no `discord:` identifier.

## Setting it up

1. **The bot** (for roles and for `Config.Join` `member` or `role`). At discord.com/developers, create an
   application, then go to **Bot > Reset Token** and copy the token into `Config.BotToken`. To invite the bot to your
   Discord, go to **OAuth2 > URL Generator**, pick the `bot` scope with no permissions, and open the URL. The bot
   needs no privileged intent: it reads one member at a time.
2. **Your Discord's id.** Turn on Discord settings > Advanced > Developer mode, then right-click your server and
   choose **Copy Server ID**. Put it in `Config.GuildId`.
3. **The roles.** Right-click a role in Server settings > Roles and choose **Copy Role ID**. Add it to
   `Config.Roles`:

   ```lua
   Config.Roles = {
       ['123456789012345678'] = 'group.admin',
       ['234567890123456789'] = { 'group.mod', 'group.vip' },
   }
   ```

4. **server.cfg.** Let the resource give groups:

   ```cfg
   ensure vimp-discord
   add_ace resource.vimp-discord command.add_principal allow
   add_ace resource.vimp-discord command.remove_principal allow
   add_ace group.admin command.discord allow
   ```

   Ensure it before the resources that check groups while a player joins (`vimp-whitelist`, queues). Then a Discord
   role can, for example, give `vimp.whitelist.bypass`.

`config.lua` holds the bot token. It is loaded by the server only and never sent to players. Do not publish your
copy.

## Staff

| Command | |
| --- | --- |
| `/discord status` | the join rule, whether the bot and the two ACEs are set, and how many players linked |
| `/discord who <id>` | a player's Discord id, whether they are a member, and the groups they got |
| `/discord refresh [id]` | asks Discord again, for one player or everyone |

Restricted: ACE `command.discord`. The console may always.

## For other resources (server)

```lua
exports['vimp-discord']:GetDiscordId(source)           -- '123...' or nil
exports['vimp-discord']:IsDiscordMember(source)        -- true / false
exports['vimp-discord']:GetDiscordRoles(source)        -- { '123...', ... } or nil
exports['vimp-discord']:HasDiscordRole(source, '123...')
exports['vimp-discord']:RefreshDiscord(source)         -- asks Discord again (in a thread)
```

Without this resource, `GetPlayerIdentifierByType(source, 'discord')` still gives `discord:<id>`, and
`add_principal identifier.discord:<id> group.admin` in `server.cfg` still works.
