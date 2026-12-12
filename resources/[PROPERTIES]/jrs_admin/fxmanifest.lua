-- Load the shared Arabic catalog before localized implementation files.
shared_script '@jrs_core/shared/arabic_catalog.lua'

fx_version("cerulean")
game("rdr3")
rdr3_warning(
    "I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships."
)
lua54("yes")
author 'jrs_core'
description("JRS Control Room: core-authorized administration")
version("3.0.0")

shared_scripts({
    "config/config.lua",
    "shared/actions.lua",
})
client_scripts({
    "data/peds.lua",
    "data/props.lua",
    "client/client_interface.lua",
    "client/client_effects.lua",
    "client/client_movement.lua",
    "client/client_world.lua",
})
server_scripts({
    "@oxmysql/lib/MySQL.lua",
    "server/server_access.lua",
    "server/server_repository.lua",
    "server/server_players.lua",
    "server/server_inventory.lua",
    "server/server_actions.lua",
    "server/server_main.lua",
})
ui_page("html/index.html")
files({
    "html/index.html",
    "html/css/console.css",
    "html/js/console.js",
    "html/theme/*.png",
})
dependencies({ "oxmysql", "jrs_core", "jrs_inventory", "jrs_character" })
