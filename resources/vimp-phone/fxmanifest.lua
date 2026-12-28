fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'vimp-phone'
description 'VI:MP Phone: contactos, llamadas con voz, mensajes, videos, radio FM, anuncios, servicios, mapas GPS, cartera y notas'
author 'VI:MP Team'
version '1.4.0'

dependency 'oxmysql'

shared_script 'config.lua'

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server.lua',
}

client_script 'client.lua'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}
