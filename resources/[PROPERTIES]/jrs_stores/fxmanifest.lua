fx_version 'cerulean'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'
game 'rdr3'
name 'JRS Stores'
author 'JRS'
description 'JRS Stores - bilingual storefront, server-validated trade and Barber ink UI'
lua54 'yes'


ui_page 'html/index.html'
files { 'html/**/*' }
dependencies { 'jrs_core', 'jrs_inventory' }

shared_scripts {
    '@jrs_core/shared/jrs_lang.lua',
    'shared/jrs_framework.lua',
    'config.lua',
    'shared/buyitemsCFG.lua',
    'shared/sellitemsCFG.lua',
    'shared/language.lua',
    'shared/ui.lua'
}
client_scripts { '@jrs_core/shared/restraint_guard.lua', 'client/nui.lua', 'client/client.lua' }

server_scripts { 'server/jrs_inventory.lua', 'server/server.lua' }


version '2.5.2'

