-- Load the shared Arabic catalog before localized implementation files.
shared_script '@jrs_core/shared/arabic_catalog.lua'

fx_version("cerulean")
game("rdr3")
rdr3_warning(
	"I acknowledge that this is a prerelease build of RedM, and I am aware my resources *will* become incompatible once RedM ships."
)
lua54("yes")
author 'jrs_core'
description("JRS Banking — character accounts and personal vaults")
version("3.0.0")
shared_scripts({ "config.lua",   "DoorSystemSet.lua", "shared/banking_rules.lua" })
client_scripts({ "client/client_interface.lua", "client/client_branches.lua" })
server_scripts({
	"@oxmysql/lib/MySQL.lua",
	"server/server_access.lua",
	"server/server_repository.lua",
	"server/server_banking.lua",
	"server/server_main.lua",
})
ui_page("html/index.html")
files({ "html/index.html", "html/banking.css", "html/banking.js", "html/theme/*.png" })
dependencies({ "oxmysql", "jrs_core", "jrs_character", "jrs_inventory" })
