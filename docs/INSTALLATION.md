# Installation

[Pack overview](../README.md) · [Resource directory](RESOURCES.md) · [Upgrading](UPGRADING.md)

## Requirements

- RedM server artifacts with OneSync enabled.
- MySQL/MariaDB and a UTF-8 database.
- A Cfx server license key, Steam Web API key and the bundled framework dependencies.
- Steam and Discord running for players, as required by the default Core settings.
- The asset-pack runtime requirements declared by the appearance resources.

## Install the latest source

1. Download [the main branch ZIP](https://github.com/JrsCoreDev/jrscore/archive/refs/heads/main.zip)
   or clone the repository. Extract it before copying files.
2. Copy `resources` into your server data folder. Keep bracketed category
   folders and exact resource names. Use one copy of each resource.
3. Create an empty UTF-8 database and import [sql/jrscore.sql](../sql/jrscore.sql).
   This base schema contains item/catalogue seeds, not player accounts or balances.
4. Configure a private `server.cfg`: endpoints, maximum players, server name,
   database connection, license key and owner permissions. The root template
   uses txAdmin placeholders; resolve them using your setup process before starting.
5. Keep the CFX base resources and bundled dependencies enabled. Start the JRS
   resources in the order below, then configure each resource from its README.

```cfg
ensure oxmysql
ensure uiprompt
ensure weathersync
ensure jrs_core
ensure jrs_inventory
ensure jrs_chat
ensure jrs_loadingscreen
ensure jrs_clothing
ensure jrs_barber
ensure jrs_character
ensure jrs_metabolism
ensure jrs_stables
ensure jrs_stores
ensure jrs_weapons
ensure jrs_banking
ensure jrs_lottery
ensure jrs_admin
```

`weathersync` supplies authoritative opening hours. `pma-voice` and other
bundled dependencies retain their own setup. The optional `jrs_updater` can be
started after Core when its configured update source is appropriate for your server.

## Owners and private configuration

The public copy has no hardcoded Core owner identifiers or account-specific
height overrides. Configure your own identifiers in `Config.CoreOwners`, or use
the supported Core/ACE owner flow documented in the Core README. Discord guild
and role IDs in the loading screen must be configured for your own community.

Keep database passwords, Steam API keys, Discord tokens and webhook URLs in
private server settings. Resource READMEs show the supported convar names.
Public source defaults should be copied before adding private credentials.

## Database behaviour

The consolidated file is the fresh-install base. Some resources create or
extend their own tables at startup; their SQL files remain included for reference
and standalone integration. Use a database account with the required schema
privileges during installation. Existing databases need the upgrade procedure,
not a fresh-schema import as a substitute for migration.

## txAdmin installation

Use the [stable txAdmin recipe](TXADMIN.md) for a new server. It downloads the
published JrsCoreDev release and prepares the database and configuration from
your setup values. The [download guide](DOWNLOADS.md) explains release ZIPs
and the development source.

## Verify the setup

Start the server and check the console for missing dependencies/schema errors.
Create a character, reconnect, open the inventory and test a small purchase.
Check Arabic and English, appearance restoration and administrative permissions.
Use the resource READMEs for their full acceptance checks and known limits.
