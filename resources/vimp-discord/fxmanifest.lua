fx_version 'cerulean'
game 'common'
lua54 'yes'

name 'vimp-discord'
author 'VI:MP Team'
description 'Discord roles as ACE groups, who may join by Discord, and a join and leave log in a Discord channel'
version '1.0.1'

-- config.lua holds the bot token: server only, never a shared_script.
server_scripts { 'config.lua', 'server.lua' }
