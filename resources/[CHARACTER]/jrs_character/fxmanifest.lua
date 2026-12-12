-- Load the shared Arabic catalog before localized implementation files.
shared_script '@jrs_core/shared/arabic_catalog.lua'

-- jrs_character - character creator, selector and spawn flow for RedM (jrs_core).
-- Author: jrs team
-- Version history and notes: kept by the jrs team outside this resource.
-- Escrow: config, locales, data, ui locales and SQL stay open (escrow_ignore below).

fx_version 'cerulean'
rdr3_warning 'I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships.'
game 'rdr3'

lua54 'yes'

author 'jrs_core'
description 'jrs core Character System'
version '4.4.1-jrs-service'

dependencies {
    'oxmysql',
    'jrs_core',
    'jrs_inventory',
    'jrs_clothing',
    'jrs_barber'
}

client_script '@jrs_core/shared/restraint_guard.lua' -- tied players: no keys/menus (11-04)
shared_scripts {
    '@jrs_core/shared/jrs_lang.lua',
    'locales/*.lua',
    'config/config.lua',
    'data/shared.lua'
}

client_scripts {
    '@jrs_core/shared/pad_guard.lua',
    '@jrs_core/shared/mount_guard.lua',
    '@jrs_core/shared/jrs_lang_nui.lua',
    '@jrs_clothing/shared/clothing/assets.lua',
    '@jrs_clothing/shared/clothing/builtin_footwear.lua',
    'client/clothing_assets_guard.lua',
    'data/client.lua',
    'client/nui_guard.lua',
    'client/client.lua',
    'client/language.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/server.lua'
}

ui_page 'ui/index.html'

files {
    'ui/**/*'
}

exports {
    'loading',
    'IsCharacterReady',
    'IsCharacterGateActive'
}

export 'getMaleFromLang'

escrow_ignore {
    'config/*.lua',
    'locales/*.lua',
    'data/*.lua',
    'ui/locales/*.js',
    'sql/*.sql',
    '*.sql',
}
