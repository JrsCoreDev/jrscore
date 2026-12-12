# jrs_character

[Pack overview](../../../README.md) · [Installation](../../../docs/INSTALLATION.md) · [Resource directory](../../../docs/RESOURCES.md)


Operations and integration guide for **jrs_character**. Bundled version: `4.4.1-jrs-service`.

Project maintenance, branding and contributions: **jrs_core**. Bundled component notices and licenses are preserved.

Character selection and creation, identity and appearance persistence, scenes/cameras, initial onboarding, character switching, age/scale, soft deletion and appearance history. Integrates with core, inventory, clothing and barber services.

## Setup

Start `oxmysql`, `jrs_core`, `uiprompt`, `jrs_inventory`, `jrs_clothing` and `jrs_barber` first. Shared appearance libraries come from clothing and barber; keep their names and paths stable. Review the base schema and `sql/install.sql` before migrating existing characters.

## Configuration

| Setting | Purpose |
|---|---|
| `Config.Creator` | Creation, identity, scenes and request limits |
| `Creator.CreationScene`, `Creator.CharSelect`, `Config.spawnGroups` | Creation and selection scenes |
| `Creator.Lighting` | Studio lighting |
| `Creator.Slots` | Character slot rules and identifier overrides |
| `Creator.RequireNickname`, `Creator.RequireLore` | Required identity fields |
| `Config.StarterOutfit` | Initial appearance |
| `Config.WorldDate`, `AgingMode`, `HoursPerYear`, `AgingEffects` | World calendar, aging and effects |
| `Creator.SoftDelete` | Grace period before permanent deletion |
| `Creator.AppearanceHistory` | Previous appearance snapshots |
| `Creator.Audit`, `Creator.Limits` | Audit behavior and JSON size/depth limits |
| `Creator.AdminCommands`, `Creator.LegacyCommandAce` | Administrative command names and ACE permissions |

Runtime settings live in `config/config.lua`. `data/` holds appearance data rather than server settings. Preserve saved skin and clothing field names; renaming them requires a data migration.

## Usage and administration

Players select a language and character before entering the world. `/mc` reloads saved appearance by default through `Creator.LoadSkinCommand`. Scale tools include `/fixheight` and `/fixscale`; review their conditions in source before exposing them.

Default administration commands include `/chardeleted`, `/charrestore`, `/charpurge`, `/charhistory`, `/charrollback` and `/charslots`. A restricted command requires both its `command.<name>` grant and the configured feature ACE. Restore example:

```cfg
add_ace group.admin command.charrestore allow
add_ace group.admin jrs_character.restore allow
```

Review the target and backup before permanent deletion. Soft deletion delays final delete hooks until expiry or purge.

## Integration and audit

Client exports include `IsCharacterReady`, `IsCharacterGateActive` and `ReloadCurrentCharacter`. Server services include summaries and administrative identity/appearance operations. Check execution sides below. The `jrsCharacterReady` and `jrsCharacterGate` states coordinate menus and inventory loading.

Set the optional webhook with `set jrs_character_webhook "YOUR_PRIVATE_WEBHOOK"` on the server, then enable the matching audit option. Never replicate a private URL with `setr`.

Test male/female creation, body/face/clothing/hair edits, saving, reconnect, failed saves, returning to selection, switching, soft deletion/restore and permission differences. The old branded loading clip was removed; the optional video remains disabled and the waiting overlay retains its dark backdrop and progress indicator.

## Manifest requirements and startup order

Declared requirements: `oxmysql`, `jrs_core`, `jrs_inventory`, `jrs_clothing`, `jrs_barber`.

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
```

## Configuration files

- [config/config.lua](config/config.lua).

The actual configuration files are authoritative. Keep owner identifiers, private service URLs and credentials out of public deployment templates.

## Bundled SQL

- [sql/install.sql](sql/install.sql).

Review the installation/migration instructions above first. A resource creating its own tables does not imply that it creates the complete framework schema. Back up existing data before upgrades.

## Command registration reference

Quoted names are fixed commands. Configuration expressions and variables resolve at runtime; review their defaults, activation conditions and permissions above or in source. This table does not grant permission to administrative tools.

| Registration expression | Side | Source |
|---|---|---|
| `'fixheight'` | Client | [client/client.lua:2254](client/client.lua#L2254) |
| `'fixscale'` | Client | [client/client.lua:2241](client/client.lua#L2241) |
| `'rc'` | Client | [client/client.lua:1816](client/client.lua#L1816) |
| `'scale'` | Client | [client/client.lua:2258](client/client.lua#L2258) |
| `commandName` | Client | [client/client.lua:1008](client/client.lua#L1008) |
| `CreatorConfig.Commands.deleteCharacter.command` | Server | [server/server.lua:4860](server/server.lua#L4860) |
| `CreatorConfig.Commands.secondChance.command` | Server | [server/server.lua:4892](server/server.lua#L4892) |
| `CreatorConfig.LoadSkinCommand` | Client | [client/client.lua:14534](client/client.lua#L14534) |
| `def.command` | Server | [server/server.lua:5235](server/server.lua#L5235) |
| `sceneCmd` | Client | [client/client.lua:12417](client/client.lua#L12417) |

## Bundled export reference

Names are case-sensitive. The side indicates where to call the export. `...` indicates an alias/wrapper whose contract must be checked in source. Player `source` is distinct from a character ID. Library exports are not unrestricted public client events.

| Export | Side | Source parameters | Definition |
|---|---|---|---|
| `AdminDeleteActiveCharacter` | Server | `playerSource` | [server/server.lua:4718](server/server.lua#L4718) |
| `AdminGetCharacterIdentity` | Server | `playerSource` | [server/server.lua:4666](server/server.lua#L4666) |
| `AdminOpenCharacterEditor` | Server | `playerSource, durationMs` | [server/server.lua:4654](server/server.lua#L4654) |
| `AdminOpenCharacterSelector` | Server | `playerSource, durationMs` | [server/server.lua:4708](server/server.lua#L4708) |
| `AdminSetCharacterIdentity` | Server | `playerSource, data, dryRun` | [server/server.lua:4687](server/server.lua#L4687) |
| `ApplyCachedPlayerScale` | Client | `…` | [client/client.lua:2266](client/client.lua#L2266) |
| `ApplyCharacterExpressions` | Client | `ped, expressions` | [client/client.lua:2308](client/client.lua#L2308) |
| `ApplyNuiFocus` | Client | `hasFocus, hasCursor, centerCursor` | [client/client.lua:804](client/client.lua#L804) |
| `GetCachedExpressions` | Client | `…` | [client/client.lua:3391](client/client.lua#L3391) |
| `GetCachedPlayerScale` | Client | `…` | [client/client.lua:2262](client/client.lua#L2262) |
| `GetCharacterAge` | Server | `playerSource` | [server/server.lua:5023](server/server.lua#L5023) |
| `GetCharacterAgeById` | Server | `characterId` | [server/server.lua:5054](server/server.lua#L5054) |
| `GetCharacterSlots` | Server | `playerSource` | [server/server.lua:5081](server/server.lua#L5081) |
| `GetCharacterSlotsForIdentifier` | Server | `identifier` | [server/server.lua:5092](server/server.lua#L5092) |
| `GetCharacterSummaries` | Server | `playerSource` | [server/server.lua:5100](server/server.lua#L5100) |
| `GetCurrentCharacterAge` | Client | `…` | [client/client.lua:7289](client/client.lua#L7289) |
| `getMaleFromLang` | Client | `…` | [client/client.lua:1017](client/client.lua#L1017) |
| `IsCharacterGateActive` | Client | `…` | [client/client.lua:607](client/client.lua#L607) |
| `IsCharacterReady` | Client | `…` | [client/client.lua:604](client/client.lua#L604) |
| `IsCharacterSoftDeleted` | Server | `charid` | [server/server.lua:5156](server/server.lua#L5156) |
| `IsReloadingCurrentCharacter` | Client | `…` | [client/client.lua:1811](client/client.lua#L1811) |
| `IsSchemaReady` | Server | `…` | [server/server.lua:1752](server/server.lua#L1752) |
| `loading` | Client | `…` | [client/client.lua:603](client/client.lua#L603) |
| `ReloadCurrentCharacter` | Client | `…` | [client/client.lua:1805](client/client.lua#L1805) |
| `RestoreCharacterAppearance` | Client | `ped` | [client/client.lua:2412](client/client.lua#L2412) |
| `RestoreDeletedCharacter` | Server | `charid` | [server/server.lua:5151](server/server.lua#L5151) |

## Execution files

The ordering in [fxmanifest.lua](fxmanifest.lua) is part of resource initialization. Preserve it during maintenance.

**Shared:**

```text
@jrs_core/shared/arabic_catalog.lua
@jrs_core/shared/jrs_lang.lua
locales/*.lua
config/config.lua
data/shared.lua
```

**Client:**

```text
@jrs_core/shared/restraint_guard.lua
@jrs_core/shared/pad_guard.lua
@jrs_core/shared/mount_guard.lua
@jrs_core/shared/jrs_lang_nui.lua
@jrs_clothing/shared/clothing/assets.lua
@jrs_clothing/shared/clothing/builtin_footwear.lua
client/clothing_assets_guard.lua
data/client.lua
client/nui_guard.lua
client/client.lua
client/language.lua
```

**Server:**

```text
@oxmysql/lib/MySQL.lua
server/server.lua
```

## Shared Arabic catalog

Translations extracted from implementation files have one canonical source: [jrs_core/translations/ar.js](../../%5BCORE%5D/jrs_core/translations/ar.js). Edit values inside its marked JSON section, keeping valid JSON. Lua reads the same file through `jrs_core/shared/arabic_catalog.lua`; NUI pages load it before their implementation scripts. Do not recreate per-resource catalog copies. Existing original locale files remain separate and unchanged.

NUI uses the documented [Cfx resource asset URL scheme](https://docs.fivem.net/docs/scripting-manual/nui-development/full-screen-nui/). Keep the core dependency and catalog loading order.

## Verification and maintenance

Lua and JavaScript syntax were checked during the repository review, accounting for Cfx backtick hashes. These are static checks; no live RedM session or database installation was performed. Run the resource-specific acceptance checks above in a development environment before production deployment.

Read the [resource index](../../../README.md) and [third-party notices](../../../THIRD_PARTY_NOTICES.md).
