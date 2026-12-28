fx_version 'cerulean'
game 'common'
lua54 'yes'

name 'vimp-timeweather'
author 'VI:MP Team'
description 'One clock and one weather for every player, kept by the server: commands for staff, a weather cycle, saved between restarts'
version '1.0.1'

shared_scripts { 'config.lua', 'weathers.lua' }
client_script 'client.lua'
server_script 'server.lua'
