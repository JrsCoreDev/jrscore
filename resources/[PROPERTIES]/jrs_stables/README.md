# JRS Stables

[Pack overview](../../../README.md) · [Installation](../../../docs/INSTALLATION.md) · [Resource directory](../../../docs/RESOURCES.md)


**Version: 2.2.3**  
JRS project code is distributed under the pack's [GPL-3.0 license](../../../LICENSE). Bundled third-party notices remain in their respective files.

JRS horse and wagon management for RedM: purchases, sales, naming, ownership transfers, tack, cargo, care, training and revival. Integrates with `jrs_core` and `jrs_inventory`.

## Dependencies and startup

```cfg
ensure oxmysql
ensure jrs_core
ensure jrs_inventory
ensure jrs_stables
```

`jrs_character` selects the character and language; `jrs_core` publishes their state. This resource follows `IsCharacterReady` and character-unload events and checks both `identifier` and `charIdentifier` for ownership.

Start `weathersync` when stable opening hours are enabled; market operations read the authoritative server clock. Add the startup lines above to your server configuration. After updating the resource, run `restart jrs_stables`.

Wagons do not require a separate resource. Keep JRS event names and manifest paths consistent with the resources that call them.

## Configuration

| File | Purpose |
| --- | --- |
| `config/main.lua` | Currencies, horse limits, jobs, controls, care items and inventory settings |
| `config/stables.lua` | Stable locations, hours, jobs and cameras |
| `config/trainers.lua` | Tamed-horse registration and sale locations |
| `config/horses.lua` | Breeds, coats, prices and model-specific cargo capacity |
| `config/comps.lua` | Tack components and prices |
| `config/horse_training.lua` | Training, ability ceilings, duration, XP and revival |
| `config/wagon_settings.lua` | Wagon limits, commands, purchase currency and repair items |
| `config/wagons.lua`, `config/wagon_sites.lua` | Wagon models, capacity, properties and locations |

## Core, character and language integration

`shared/jrs_framework.lua` uses `exports.jrs_core:getCoreApi()` and adapts the current callback API for this resource. Currency calls pass **source, currency type, then amount**. Job grades use the canonical `jobgrade` field, and stale financial references cannot act on a replacement character.

Callbacks are registered again when the core restarts. Interface ownership and active horse/wagon state are released on character unload. Avoid running another resource that registers the same event names.

`languages/en_lang.lua` and `languages/ar_lang.lua` are registered as `en` and `ar` packs for the shared JRS language engine. `locale.lua` no longer clears `Locales` or replaces the core's `_U` and `_Up` functions. `shared/wagon_locale.lua` and `shared/horse_training.lua` provide horse/wagon interface text, following the character's selected language. `Config.defaultlang` remains as a legacy configuration name; the character's language is authoritative.

## Horse market

`server/horse_market.lua` handles purchases, tamed registration, sales, naming and ownership transfers:

- The server checks prices, currency, jobs, grades, ownership limits and location.
- Trainer status comes from the character's job and grade, not `data.isTrainer`.
- Purchase preflight creates a temporary quote tied to the character, model and currency. Saving consumes it once.
- Saving rechecks ownership limits and sets `captured` from the operation type rather than trusting the client.
- A failed horse-row insert after payment triggers a refund attempt.
- A tamed horse must be a real, nearby network entity matching the configured model. A registered horse cannot be sold as a newly tamed horse.
- Tamed sales use a callback result; the client deletes the horse only after server approval. The legacy hash-only sale event no longer pays money.
- Owned-horse sales use the origin stored in SQL and reject nonempty cargo. A failed sale credit triggers restoration of the horse row.
- Ownership transfers check the owner, recipient, proximity and recipient's limit, then update both account and character identifiers.

## Horse and wagon storage

Cargo uses `jrs_inventory_storage` and the native `openstorage` API. Storage identifiers are:

```text
jrs:horse_<HORSE_ID>
jrs:wagonID_<WAGON_ID>
```

`server/stable_storage.lua` initializes storage rows and capacity while preserving contents. `server/horse_storage.lua` registers the horse entity against actual SQL ownership; the model and capacity do not come from the client. Native inventory hooks check ownership, proximity, sharing, jobs, blacklists and allowlists when opening storage and transferring its contents.

Allowlist limits track contents after each transaction. Entity registrations become invalid on character changes or disconnects. `Config.useSaddlebags` controls the client's saddlebag interaction check. `invLimit`/`inventory.limit` is passed as native JRS storage capacity; final weight, slot and stacking rules are those of the installed `jrs_inventory`.

Sales reject nonempty storage to protect its contents. Wagon cargo stays with the wagon ID when ownership changes; the transfer dialog includes a warning.

## Care items

The current configuration uses:

```text
horsebrush
oil_lantern
consumable_haycube
consumable_carrots
consumable_apple
consumable_horse_reviver
hammer  -- wagon repair
```

These identifiers must exist in your JRS Inventory definitions. Adjust the configuration if your server uses different item names.

`server/jrs_inventory.lua` normalizes `item/itemId/metaData`. `server/horse_items.lua` uses the exact stack that was activated. Durability updates retain other metadata and do not affect a different stack of the same item. Consumption acknowledgements are single-use and tied to the character and nearby horse; the food-removal event cannot remove arbitrary items. Flaming hooves remain disabled by default in the supplied configuration.

## Database

| Table | Source |
| --- | --- |
| `player_horses` | `sql/horses.sql` |
| `player_wagons` | `sql/wagons.sql` |
| `jrs_horse_training` | `sql/horse_training.sql` |
| `jrs_inventory_storage` | Owned by JRS Inventory; install its schema first |

Horse initialization uses `CREATE TABLE IF NOT EXISTS` and does not drop existing tables. Wagon initialization checks for the `condition` column and adds it when missing. Review any other differences in older schemas before startup: creating an existing table does not automatically repair its columns.

## Commands and integration

Default command names can be changed in configuration:

| Command | Purpose |
| --- | --- |
| `/horseRespawn` | Retry calling the horse |
| `/wagonEnter` | Call the selected wagon |
| `/wagonReturn` | Return the wagon |
| `/wagoncargo` | Open nearby wagon cargo |

`horseSetWild` and `horseWrithe` are development commands controlled by `devMode`; leave it disabled for ordinary use. Stable, horse and wagon controls are configured in `Config.keys` and `Config.Wagons.keys`.

The server export `GrantWagon(target, model, name)` is restricted to resources listed in `Config.Wagons.trustedGrantResources`; the default allows `jrs_admin`.

## Validation and limitations

Before deployment, verify purchases, sales, refunds after SQL failure, ownership transfers, character changes, storage permissions and quotas, care items and durability on a test server.

Check English and Arabic, horse/wagon selection, models, tack, network entities, cameras, training, riding and wagon controls. Mocked framework and browser checks do not replace real RedM, SQL and inventory verification.
