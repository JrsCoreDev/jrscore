# jrs_metabolism

[Pack overview](../../../README.md) · [Installation](../../../docs/INSTALLATION.md) · [Resource directory](../../../docs/RESOURCES.md)


Operations and integration guide for **jrs_metabolism**. Bundled version: `1.2.0`.

Project maintenance, branding and contributions: **jrs_core**. Bundled component notices and licenses are preserved.

Hunger/thirst, health/stamina/voice indicators, per-character need persistence and inventory/item-wheel consumption, coordinated with the core HUD gate.

Start after `oxmysql`, core and inventory. `config.lua` sets position, drain rates/interval, saving, damage and `ConsumableCooldown`. `consumables.lua` defines food/drink effects; `lifecycle.lua` checks character readiness.

Need values are **deficits**: `0` is full and `100` is empty. `varyHunger(src, -10)` restores hunger; positive variation increases the deficit. Server APIs include `GetStatus` and `RestoreNeeds`; `GetConsumableEffects` supplies wheel descriptions.

Default positions are `/hud1` right, `/hud2` left and `/hud3` center, configurable in the resource. Drain starts only for a ready character and pauses on death/unconsciousness. Health and stamina are read from the game rather than overwriting medical/core state.

`db.sql` describes persistence; startup initializes and upgrades numeric precision. Consumption removes one item from the selected inventory slot before granting effects. Administrative restoration uses the server-local `jrs_metabolism:server:restore` event.

Test switching/reconnect, exact-slot food/water consumption, empty inventory, rapid repeats, death/revival, chat/menu visibility, stale HUD blockers and fractional need persistence on a test database.

## Manifest requirements and startup order

Declared requirements: `jrs_core`, `jrs_inventory`, `oxmysql`.

Declared game(s): `rdr3`. `common` means a shared runtime resource, not a live compatibility certification.

Startup example respecting declared dependencies. Apply it after configuring the server and database; optional/development resources remain subject to the guidance above.

```cfg
ensure oxmysql
ensure jrs_core
ensure uiprompt
ensure jrs_inventory
ensure jrs_metabolism
```

## Configuration files

- [config.lua](config.lua).
- [consumables.lua](consumables.lua).
- [lifecycle.lua](lifecycle.lua).

The actual configuration files are authoritative. Keep owner identifiers, private service URLs and credentials out of public deployment templates.

## Bundled SQL

- [db.sql](db.sql).

Review the installation/migration instructions above first. A resource creating its own tables does not imply that it creates the complete framework schema. Back up existing data before upgrades.

## Command registration reference

Quoted names are fixed commands. Configuration expressions and variables resolve at runtime; review their defaults, activation conditions and permissions above or in source. This table does not grant permission to administrative tools.

| Registration expression | Side | Source |
|---|---|---|
| `command` | Client | [client/main.lua:137](client/main.lua#L137) |

## Bundled export reference

Names are case-sensitive. The side indicates where to call the export. `...` indicates an alias/wrapper whose contract must be checked in source. Player `source` is distinct from a character ID. Library exports are not unrestricted public client events.

| Export | Side | Source parameters | Definition |
|---|---|---|---|
| `GetConsumableEffects` | Server | `…` | [server/functions.lua:94](server/functions.lua#L94) |
| `GetStatus` | Server | `src` | [server/functions.lua:88](server/functions.lua#L88) |
| `RestoreNeeds` | Server | `src` | [server/main.lua:100](server/main.lua#L100) |
| `varyHunger` | Server | `src, amount` | [server/functions.lua:86](server/functions.lua#L86) |
| `varyThirst` | Server | `src, amount` | [server/functions.lua:87](server/functions.lua#L87) |

## Execution files

The ordering in [fxmanifest.lua](fxmanifest.lua) is part of resource initialization. Preserve it during maintenance.

**Shared:**

```text
@jrs_core/shared/arabic_catalog.lua
@jrs_core/shared/jrs_lang.lua
config.lua
lifecycle.lua
consumables.lua
```

**Client:**

```text
client/main.lua
client/voice.lua
client/utils.lua
client/drain_status/movement.lua
client/consumable.lua
```

**Server:**

```text
@oxmysql/lib/MySQL.lua
server/functions.lua
server/main.lua
server/consumable.lua
```

## Shared Arabic catalog

Translations extracted from implementation files have one canonical source: [jrs_core/translations/ar.js](../../%5BCORE%5D/jrs_core/translations/ar.js). Edit values inside its marked JSON section, keeping valid JSON. Lua reads the same file through `jrs_core/shared/arabic_catalog.lua`; NUI pages load it before their implementation scripts. Do not recreate per-resource catalog copies. Existing original locale files remain separate and unchanged.

NUI uses the documented [Cfx resource asset URL scheme](https://docs.fivem.net/docs/scripting-manual/nui-development/full-screen-nui/). Keep the core dependency and catalog loading order.

## Verification and maintenance

Lua and JavaScript syntax were checked during the repository review, accounting for Cfx backtick hashes. These are static checks; no live RedM session or database installation was performed. Run the resource-specific acceptance checks above in a development environment before production deployment.

Read the [resource index](../../../README.md) and [third-party notices](../../../THIRD_PARTY_NOTICES.md).
