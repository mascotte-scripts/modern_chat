fx_version 'cerulean'
game 'gta5'

author 'Mascotte45'
description 'ModernChat - a framework-compatible theme for FiveM chat'
version '1.0.0'

dependency 'chat'
shared_script 'config.lua'
client_script 'client.lua'
server_scripts {
    'exports.lua',
    'server.lua'
}

files {
    'html/style.css',
    'html/app.js'
}

chat_theme 'modern_chat' {
    styleSheet = 'html/style.css',
    script = 'html/app.js'
}
