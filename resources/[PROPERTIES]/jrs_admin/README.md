# jrs_admin

[Pack overview](../../../README.md) · [Installation](../../../docs/INSTALLATION.md) · [Resource directory](../../../docs/RESOURCES.md)


Operations and integration guide for **jrs_admin**. Bundled version: `3.0.0`.

Project maintenance, branding and contributions: **jrs_core**. Bundled component notices and licenses are preserved.

EN/AR administration for players, inventory, currency, groups/jobs, bans, reports, teleportation and world tools. Every server request is authorized through `jrs_core`.

Start after `oxmysql`, core, inventory and character. Startup creates `jrs_admin_bans`, `jrs_admin_reports` and `jrs_admin_audit`; the database user needs schema privileges. Entry uses `CanUseCommand(src, 'adminmenu')`; action grants are configured in core `Config.CommandPermissions`.

`AdminConfig` in `config/config.lua` sets commands/control, session/request timeouts, item/money/entity limits and optional horse/wagon providers. It does not establish a separate owner list.

Default commands are `/adminMenu`, `/report <description>` and `/requeststaff <description>`. Names/cooldowns are configurable; interface language follows the character.

Currency/jobs use core APIs and items use inventory APIs. Permanent horse/wagon grants require the configured stable resource, whose provider contract must match the configured exports; temporary model spawning is separate. Discord compatibility exports currently return empty roles or `not_configured`.

Temporary bans store expiry; permanent bans use 0. Core checks bans on connection. Reports and audit queries require matching permission keys. Inspection sessions are bound to both characters and current staff permission.

Test normal/staff accounts, permission withdrawal while open, higher-rank protection, item transfer, failed weapon grants, switching characters, reports and temporary ban/unban. Test stable integration only after providing a supported implementation.

## Manifest requirements and startup order

Declared requirements: `oxmysql`, `jrs_core`, `jrs_inventory`, `jrs_character`.

Declared game(s): `rdr3`. `common` means a shared runtime resource, not a live compatibility certification.

Startup example respecting declared dependencies. Apply it after configuring the server and database; optional/development resources remain subject to the guidance above.

```cfg
ensure oxmysql
ensure jrs_core
ensure uiprompt
ensure jrs_inventory
ensure jrs_clothing
ensure jrs_barber
ensure jrs_character
ensure jrs_admin
```

## Configuration files

- [config/config.lua](config/config.lua).

The actual configuration files are authoritative. Keep owner identifiers, private service URLs and credentials out of public deployment templates.

## Command registration reference

Quoted names are fixed commands. Configuration expressions and variables resolve at runtime; review their defaults, activation conditions and permissions above or in source. This table does not grant permission to administrative tools.

| Registration expression | Side | Source |
|---|---|---|
| `AdminConfig.Command` | Client | [client/client_interface.lua:141](client/client_interface.lua#L141) |
| `AdminConfig.ReportCommand` | Server | [server/server_main.lua:110](server/server_main.lua#L110) |
| `AdminConfig.StaffCommand` | Server | [server/server_main.lua:115](server/server_main.lua#L115) |

## Bundled export reference

Names are case-sensitive. The side indicates where to call the export. `...` indicates an alias/wrapper whose contract must be checked in source. Player `source` is distinct from a character ID. Library exports are not unrestricted public client events.

| Export | Side | Source parameters | Definition |
|---|---|---|---|
| `GetActiveBan` | Server | `identifier` | [server/server_repository.lua:44](server/server_repository.lua#L44) |
| `GetDiscordServerTag` | Server | `…` | [server/server_repository.lua:72](server/server_repository.lua#L72) |
| `GetPlayerDiscordRoles` | Server | `…` | [server/server_repository.lua:69](server/server_repository.lua#L69) |
| `IsBanStoreReady` | Server | `…` | [server/server_repository.lua:45](server/server_repository.lua#L45) |

## Execution files

The ordering in [fxmanifest.lua](fxmanifest.lua) is part of resource initialization. Preserve it during maintenance.

**Shared:**

```text
@jrs_core/shared/arabic_catalog.lua
config/config.lua
shared/actions.lua
```

**Client:**

```text
data/peds.lua
data/props.lua
client/client_interface.lua
client/client_effects.lua
client/client_movement.lua
client/client_world.lua
```

**Server:**

```text
@oxmysql/lib/MySQL.lua
server/server_access.lua
server/server_repository.lua
server/server_players.lua
server/server_inventory.lua
server/server_actions.lua
server/server_main.lua
```

## Shared Arabic catalog

Translations extracted from implementation files have one canonical source: [jrs_core/translations/ar.js](../../%5BCORE%5D/jrs_core/translations/ar.js). Edit values inside its marked JSON section, keeping valid JSON. Lua reads the same file through `jrs_core/shared/arabic_catalog.lua`; NUI pages load it before their implementation scripts. Do not recreate per-resource catalog copies. Existing original locale files remain separate and unchanged.

NUI uses the documented [Cfx resource asset URL scheme](https://docs.fivem.net/docs/scripting-manual/nui-development/full-screen-nui/). Keep the core dependency and catalog loading order.

## Verification and maintenance

Lua and JavaScript syntax were checked during the repository review, accounting for Cfx backtick hashes. These are static checks; no live RedM session or database installation was performed. Run the resource-specific acceptance checks above in a development environment before production deployment.

Read the [resource index](../../../README.md) and [third-party notices](../../../THIRD_PARTY_NOTICES.md).
