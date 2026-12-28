fx_version 'cerulean'
game 'common'
lua54 'yes'

name 'vimp-notify'
author 'VI:MP Team'
description 'Notifications on screen, for players and for other resources (exports and an event)'
version '1.0.2'

shared_script 'config.lua'
client_script 'client.lua'
server_script 'server.lua'

ui_page 'html/index.html'
files {
	'html/index.html',
	'html/style.css',
	'html/app.js',
	'html/fonts/*.ttf',
}
