# jrs_banking

[Pack overview](../../../README.md) · [Installation](../../../docs/INSTALLATION.md) · [Resource directory](../../../docs/RESOURCES.md)


Operations and integration guide for **jrs_banking**. Bundled version: `3.0.0`.

Project maintenance, branding and contributions: **jrs_core**. Bundled component notices and licenses are preserved.

Per-character/per-branch cash and gold accounts, deposits, withdrawals, transfers between the same character's branches, personal vaults, capacity upgrades and an operation ledger. Language follows the character.

Start after `oxmysql`, core, inventory and character. Time-restricted branches use `weathersync:getTime()`; when no authoritative time is available, they deny service until it returns or their opening-hour requirement is disabled.

| `BankConfig` setting | Purpose |
|---|---|
| `Key`, `banks` | Default G interaction, branches, locations, NPCs and blips |
| Per-branch `StoreHoursAllowed`, `StoreOpen`, `StoreClose` | Opening hours |
| Per-branch `gold`, `items`, `upgrade`, `canStoreWeapons` | Available services |
| `feeamount` | Fraction received; `0.9` means 90% before fee-reduction perks |
| `costslot`, `maxslots`, `StartingSlots` | Vault price and capacity |
| `MaxAmount`, `MaxBalance` | Operation/balance limits |
| `SessionSeconds`, `RequestInterval`, `ServerDistanceMargin` | Session/rate/proximity rules |

`sql/db.sql` defines `bank_users` and `jrs_bank_ledger` and is imported at startup. Duplicate accounts stop operations for manual review rather than merging balances. Preserve existing `jrs_banking_<branch>_<characterId>` vault IDs.

Requests validate character, session, distance, hours, amount and balance. Bank SQL and the core wallet are separate persistence systems; uncertain failures may become `needs_review` or `refund_due` rather than replaying a payment:

```sql
SELECT * FROM jrs_bank_ledger
WHERE status IN ('needs_review', 'refund_due') ORDER BY id;
```

Vault access uses the server-local `jrsCore:openstorage` event and inventory permission hooks. Do not bypass bank accounts by enabling currency storage in the vault.

Test small cash/gold deposits and withdrawals, branch transfers/fees, insufficient funds, vault expansion, item/weapon storage, reconnect, closed branches, character changes, concurrent requests and SQL failure.

## Manifest requirements and startup order

Declared requirements: `oxmysql`, `jrs_core`, `jrs_character`, `jrs_inventory`.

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
ensure jrs_banking
```

## Configuration files

- [config.lua](config.lua).

The actual configuration files are authoritative. Keep owner identifiers, private service URLs and credentials out of public deployment templates.

## Bundled SQL

- [sql/db.sql](sql/db.sql).

Review the installation/migration instructions above first. A resource creating its own tables does not imply that it creates the complete framework schema. Back up existing data before upgrades.

## Execution files

The ordering in [fxmanifest.lua](fxmanifest.lua) is part of resource initialization. Preserve it during maintenance.

**Shared:**

```text
@jrs_core/shared/arabic_catalog.lua
config.lua
shared/banking_rules.lua
```

**Client:**

```text
client/client_interface.lua
client/client_branches.lua
```

**Server:**

```text
@oxmysql/lib/MySQL.lua
server/server_access.lua
server/server_repository.lua
server/server_banking.lua
server/server_main.lua
```

## Shared Arabic catalog

Translations extracted from implementation files have one canonical source: [jrs_core/translations/ar.js](../../%5BCORE%5D/jrs_core/translations/ar.js). Edit values inside its marked JSON section, keeping valid JSON. Lua reads the same file through `jrs_core/shared/arabic_catalog.lua`; NUI pages load it before their implementation scripts. Do not recreate per-resource catalog copies. Existing original locale files remain separate and unchanged.

NUI uses the documented [Cfx resource asset URL scheme](https://docs.fivem.net/docs/scripting-manual/nui-development/full-screen-nui/). Keep the core dependency and catalog loading order.

## Verification and maintenance

Lua and JavaScript syntax were checked during the repository review, accounting for Cfx backtick hashes. These are static checks; no live RedM session or database installation was performed. Run the resource-specific acceptance checks above in a development environment before production deployment.

Read the [resource index](../../../README.md) and [third-party notices](../../../THIRD_PARTY_NOTICES.md).
