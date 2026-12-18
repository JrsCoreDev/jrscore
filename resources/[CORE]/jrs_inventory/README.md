# jrs_inventory

[Pack overview](../../../README.md) · [Installation](../../../docs/INSTALLATION.md) · [Resource directory](../../../docs/RESOURCES.md)


Operations and integration guide for **jrs_inventory**. Bundled version: `2.4.10`.

Project maintenance, branding and contributions: **jrs_core**. Bundled component notices and licenses are preserved.

Character items, weapons, ammunition, storages, ground drops, transfers, search/robbery and player trading. Ownership and quantities are validated on the server. The local NUI includes five quick slots.

## Setup and persistence

Start `oxmysql`, `jrs_core` and `uiprompt` first. Prepare the base schema and `jrs_items` catalog. Persistence uses tables including `jrs_inventory`, `jrs_weaponloadout`, `jrs_inventory_storage` and `jrs_drops`. Files in `sql/` and `modules/trade/sql/` extend the base installation.

| File or setting | Purpose |
|---|---|
| `config/config.lua` | Weight, capacity, weapons, slots, distance and performance limits |
| `Config.OpenInventoryCommand`, `Config.openinv` | Command and native RedM control used to open inventory |
| `Config.NoTransferItems`, `Config.PersonalItems` | Restricted and personal items |
| `Config.Security`, `Config.AntiDupe` | Request validation and duplication controls |
| `Config.WeaponSerials` | New serial prefix and maintenance; existing serials are preserved |
| `config/weapons.lua` | Weapon definitions |
| `config/robbery.lua` | Search and robbery conditions |
| `config/config_logs.lua` | Server-side Discord logging; keep private URLs out of published files |
| `modules/trade/config.lua` | Trade commands, range, prices, expiry and offer limits |
| `html/config.js` | Interface settings |

## Usage and integration

Open inventory with the configured control or command. Drag items to slots 1–5 for quick access. Transfers to/from storage pass server validation. `/trade <player id>` proposes a nearby trade; `/tradeopen` reopens an active offer. Names and limits come from `TradeConfig`.

```lua
-- Trusted server-side read.
local count = exports.jrs_inventory:getItemCount(source, 'water')
print(('water count: %s'):format(tostring(count)))
```

Main APIs include `addItem`, `addItemSync`, `subItem`, `subItemByID`, `canCarryItem`, `canAcquireItem` and `getUserInventoryItems`. Storage uses `createstorage`, `openstorage`, `updatestorage`, `cleanstorage` and `deletestorage`. Locks, `InventoryTransaction`, hooks and trade escrow APIs support advanced integrations. Callback and synchronous variants have different contracts; check signatures below.

Validate capacity and operation results. Do not trust an item name or quantity supplied by NUI without validating the gameplay action. Preserve item IDs, weapon serials, storage IDs and table names during branding/language updates. Server-local storage events are distinct from network events. Two operations across separate resources do not automatically form one SQL transaction.

Test a specific item slot, partial stacks, removal, capacity limits, ground drops/pickup, duplicate weapon models, accepted/cancelled trades, a disconnected participant and reconnect persistence.

### Storage cleanup and deletion

Call these operations only from trusted server code. Use the exact persistent storage identifier. The player-relative ID `0` and temporary admin search windows are rejected. Never forward arbitrary client IDs.

- `cleanstorage` empties the storage, including currency and weapons, preserves its identifier and capacity, and refreshes the open view.
- `deletestorage` removes the storage and its contents and closes the open view. A later `openstorage` or `createstorage` can recreate it.
- Both operations remove matching unowned weapon records by ID and serial. Legacy records without a valid serial are left untouched.

```lua
-- Choose one operation.
local success, reason = exports.jrs_inventory:cleanstorage(storageId)
-- local success, reason = exports.jrs_inventory:deletestorage(storageId)
```

Server-local events accept an optional callback. The `jrs_inventory:` prefix also works in place of `jrsCore:`.

```lua
local function onResult(success, reason)
    if not success then print(reason) end
end
TriggerEvent('jrsCore:cleanstorage', storageId, onResult)
-- TriggerEvent('jrsCore:deletestorage', storageId, onResult)
```

Success returns `true, nil`, including cleaning an already empty storage. Failures return `false` with `invalid_request`, `busy`, `storage_not_found`, `duplicate_storage`, `invalid_contents` or `database_failed`. Requires oxmysql with `MySQL.startTransaction`.

## Manifest requirements and startup order

Declared requirements: `jrs_core`, `oxmysql`, `uiprompt`.

Declared game(s): `rdr3`. `common` means a shared runtime resource, not a live compatibility certification.

Startup example respecting declared dependencies. Apply it after configuring the server and database; optional/development resources remain subject to the guidance above.

```cfg
ensure oxmysql
ensure jrs_core
ensure uiprompt
ensure jrs_inventory
```

## Configuration files

- [config/config.lua](config/config.lua).
- [config/config_logs.lua](config/config_logs.lua).
- [html/config.js](html/config.js).
- [modules/trade/config.lua](modules/trade/config.lua).

The actual configuration files are authoritative. Keep owner identifiers, private service URLs and credentials out of public deployment templates.

## Bundled SQL

- [modules/trade/sql/jrs_trade.sql](modules/trade/sql/jrs_trade.sql).
- [sql/stolen_weapons.sql](sql/stolen_weapons.sql).
- [sql/weapon_serials.sql](sql/weapon_serials.sql).

Review the installation/migration instructions above first. A resource creating its own tables does not imply that it creates the complete framework schema. Back up existing data before upgrades.

## Command registration reference

Quoted names are fixed commands. Configuration expressions and variables resolve at runtime; review their defaults, activation conditions and permissions above or in source. This table does not grant permission to administrative tools.

| Registration expression | Side | Source |
|---|---|---|
| `'reloaditems'` | Server | [server/main.lua:937](server/main.lua#L937) |
| `'useboost'` | Server | [server/main.lua:1781](server/main.lua#L1781) |
| `Config.DevCommand` | Client | [client/main.lua:160](client/main.lua#L160) |
| `Config.OpenInventoryCommand` | Client | [client/main.lua:150](client/main.lua#L150) |
| `TradeConfig.Command` | Client | [modules/trade/client.lua:130](modules/trade/client.lua#L130) |
| `TradeConfig.ReopenCommand` | Client | [modules/trade/client.lua:139](modules/trade/client.lua#L139) |

## Bundled export reference

Names are case-sensitive. The side indicates where to call the export. `...` indicates an alias/wrapper whose contract must be checked in source. Player `source` is distinct from a character ID. Library exports are not unrestricted public client events.

| Export | Side | Source parameters | Definition |
|---|---|---|---|
| `AcquireInventoryLock` | Server | `source, key, ttlMs, owner` | [server/transactions.lua:198](server/transactions.lua#L198) |
| `addItem` | Server | `source, itemName, count, metaData, context` | [server/jrsInventoryAPI.lua:270](server/jrsInventoryAPI.lua#L270) |
| `addItemSync` | Server | `target, name, count, metadata, sourceResource` | [server/items.lua:1013](server/items.lua#L1013) |
| `canAcquireItem` | Server | `source, name, amount` | [server/jrsInventoryAPI.lua:358](server/jrsInventoryAPI.lua#L358) |
| `canCarryItem` | Server | `source, name, amount` | [server/jrsInventoryAPI.lua:328](server/jrsInventoryAPI.lua#L328) |
| `CancelTrade` | Client | `…` | [modules/trade/client.lua:110](modules/trade/client.lua#L110) |
| `CanTradeWith` | Client | `target` | [modules/trade/client.lua:114](modules/trade/client.lua#L114) |
| `check_itemtable` | Server | `…` | [server/jrsInventoryAPI.lua:188](server/jrsInventoryAPI.lua#L188) |
| `CloseInv` | Server | `source` | [server/jrsInventoryAPI.lua:495](server/jrsInventoryAPI.lua#L495) |
| `cleanstorage` | Server | `storageId` | [server/storage.lua](server/storage.lua) |
| `deletestorage` | Server | `storageId` | [server/storage.lua](server/storage.lua) |
| `createstorage` | Server | `source, id, tosize` | [server/jrsInventoryAPI.lua:504](server/jrsInventoryAPI.lua#L504) |
| `createWeapon` | Server | `source, weaponName, ammoaux, compaux, context` | [server/jrsInventoryAPI.lua:385](server/jrsInventoryAPI.lua#L385) |
| `createWeaponOwned` | Server | `target, name, ammo, comps, callback, context` | [server/weapons.lua:328](server/weapons.lua#L328) |
| `damageItem` | Server | `source, itemId, amount` | [server/jrsInventoryAPI.lua:476](server/jrsInventoryAPI.lua#L476) |
| `getCarryInfo` | Server | `source, name, amount` | [server/jrsInventoryAPI.lua:347](server/jrsInventoryAPI.lua#L347) |
| `GetFreeWeight` | Server | `source` | [server/transactions.lua:203](server/transactions.lua#L203) |
| `getInventoryTotalWeight` | Server | `source` | [server/jrsInventoryAPI.lua:490](server/jrsInventoryAPI.lua#L490) |
| `getItemById` | Server | `source, itemId` | [server/jrsInventoryAPI.lua:430](server/jrsInventoryAPI.lua#L430) |
| `getItemCount` | Server | `source, item` | [server/jrsInventoryAPI.lua:318](server/jrsInventoryAPI.lua#L318) |
| `GetItemDescription` | Server | `playerSource, itemName` | [server/item_labels.lua:137](server/item_labels.lua#L137) |
| `getItemLabel` | Server | `itemName` | [server/jrsInventoryAPI.lua:260](server/jrsInventoryAPI.lua#L260) |
| `GetItemLabel` | Server | `playerSource, itemName` | [server/item_labels.lua:123](server/item_labels.lua#L123) |
| `GetItemLabelEnglish` | Server | `itemName` | [server/item_labels.lua:131](server/item_labels.lua#L131) |
| `getItemNames` | Server | `…` | [server/jrsInventoryAPI.lua:169](server/jrsInventoryAPI.lua#L169) |
| `GetMaxWeapons` | Server | `source` | [server/main.lua:263](server/main.lua#L263) |
| `GetMaxWeight` | Server | `source` | [server/transactions.lua:204](server/transactions.lua#L204) |
| `GetMaxWeight` | Server | `source` | [server/main.lua:214](server/main.lua#L214) |
| `getMetadata` | Server | `source, itemId` | [server/jrsInventoryAPI.lua:445](server/jrsInventoryAPI.lua#L445) |
| `getMetaTypeById` | Server | `source, id, value` | [server/jrsInventoryAPI.lua:438](server/jrsInventoryAPI.lua#L438) |
| `GetStorageItemCounts` | Server | `id` | [server/storage.lua:1464](server/storage.lua#L1464) |
| `GetTradeSession` | Client | `…` | [modules/trade/client.lua:109](modules/trade/client.lua#L109) |
| `GetTradeSession` | Server | `source` | [modules/trade/server.lua:224](modules/trade/server.lua#L224) |
| `getUserInventory` | Server | `source` | [server/jrsInventoryAPI.lua:413](server/jrsInventoryAPI.lua#L413) |
| `getUserInventoryItems` | Server | `source` | [server/jrsInventoryAPI.lua:414](server/jrsInventoryAPI.lua#L414) |
| `getWeaponsMe` | Server | `source` | [server/jrsInventoryAPI.lua:373](server/jrsInventoryAPI.lua#L373) |
| `GetWeaponTable` | Server | `…` | [server/jrsInventoryAPI.lua:379](server/jrsInventoryAPI.lua#L379) |
| `GiveStorageItems` | Server | `id, list, actorId` | [server/storage.lua:1534](server/storage.lua#L1534) |
| `giveWeapon` | Server | `source, weaponid, target` | [server/jrsInventoryAPI.lua:397](server/jrsInventoryAPI.lua#L397) |
| `InventoryTransaction` | Server | `source, operations, context` | [server/transactions.lua:201](server/transactions.lua#L201) |
| `IsBagWeaponHash` | Client | `hash` | [client/weapons.lua:1037](client/weapons.lua#L1037) |
| `IsInventoryLocked` | Server | `source, key` | [server/transactions.lua:200](server/transactions.lua#L200) |
| `IsInventoryOpen` | Client | `…` | [client/inventory.lua:233](client/inventory.lua#L233) |
| `isNoTransferItem` | Server | `itemName` | [server/items.lua:1350](server/items.lua#L1350) |
| `IsTradeOpen` | Client | `…` | [modules/trade/client.lua:107](modules/trade/client.lua#L107) |
| `IsTrading` | Client | `…` | [modules/trade/client.lua:108](modules/trade/client.lua#L108) |
| `IsTrading` | Server | `source` | [modules/trade/server.lua:229](modules/trade/server.lua#L229) |
| `jrs_inventoryApi` | Server | `…` | [server/jrsInventoryAPI.lua:143](server/jrsInventoryAPI.lua#L143) |
| `OpenPlayerInventoryAdmin` | Server | `adminSource, targetPlayerId` | [server/admin_search.lua:215](server/admin_search.lua#L215) |
| `openstorage` | Server | `source, id, label` | [server/jrsInventoryAPI.lua:515](server/jrsInventoryAPI.lua#L515) |
| `preload_itemtable` | Server | `force` | [server/jrsInventoryAPI.lua:175](server/jrsInventoryAPI.lua#L175) |
| `preload_weapontable` | Server | `…` | [server/jrsInventoryAPI.lua:182](server/jrsInventoryAPI.lua#L182) |
| `RegisterInventoryHook` | Server | `eventName, name, callback` | [server/transactions.lua:202](server/transactions.lua#L202) |
| `RegisterTradeValidator` | Server | `name, callback` | [modules/trade/server.lua:42](modules/trade/server.lua#L42) |
| `RegisterUsableItem` | Server | `itemName, cb` | [server/jrsInventoryAPI.lua:520](server/jrsInventoryAPI.lua#L520) |
| `ReleaseInventoryLock` | Server | `source, key, owner, force` | [server/transactions.lua:199](server/transactions.lua#L199) |
| `reloadItemDefinitions` | Server | `…` | [server/main.lua:931](server/main.lua#L931) |
| `reloadItemTable` | Server | `…` | [server/jrsInventoryAPI.lua:238](server/jrsInventoryAPI.lua#L238) |
| `removeMetadataValue` | Server | `source, itemId, key` | [server/jrsInventoryAPI.lua:464](server/jrsInventoryAPI.lua#L464) |
| `ReopenTrade` | Client | `…` | [modules/trade/client.lua:125](modules/trade/client.lua#L125) |
| `repairItem` | Server | `source, itemId, amount` | [server/jrsInventoryAPI.lua:482](server/jrsInventoryAPI.lua#L482) |
| `sendInventoryLog` | Server | `category, title, playerId, fields, options` | [server/logger.lua:249](server/logger.lua#L249) |
| `setDurability` | Server | `source, itemId, durability` | [server/jrsInventoryAPI.lua:470](server/jrsInventoryAPI.lua#L470) |
| `setMetadata` | Server | `source, itemId, metadata, replace` | [server/jrsInventoryAPI.lua:452](server/jrsInventoryAPI.lua#L452) |
| `setMetadataValue` | Server | `source, itemId, key, value` | [server/jrsInventoryAPI.lua:458](server/jrsInventoryAPI.lua#L458) |
| `setWeaponCondition` | Server | `playerId, weaponId, condition` | [server/weapons.lua:1111](server/weapons.lua#L1111) |
| `StartTrade` | Client | `target` | [modules/trade/client.lua:106](modules/trade/client.lua#L106) |
| `subItem` | Server | `source, itemName, count, context` | [server/jrsInventoryAPI.lua:280](server/jrsInventoryAPI.lua#L280) |
| `subItemByID` | Server | `source, itemId, count, context` | [server/jrsInventoryAPI.lua:305](server/jrsInventoryAPI.lua#L305) |
| `subItemSync` | Server | `target, name, count, sourceResource` | [server/items.lua:1012](server/items.lua#L1012) |
| `subWeapon` | Server | `source, weaponid, callback, context` | [server/jrsInventoryAPI.lua:392](server/jrsInventoryAPI.lua#L392) |
| `syncWeaponAmmo` | Server | `src, weaponId, ammoTable, ammoKey, exactTotal, weaponHash` | [server/weapons.lua:930](server/weapons.lua#L930) |
| `TakeStorageItems` | Server | `id, list, actorId` | [server/storage.lua:1533](server/storage.lua#L1533) |
| `tradeCanReceive` | Server | `source, escrow` | [server/trade_api.lua:265](server/trade_api.lua#L265) |
| `tradeDeliverEscrow` | Server | `source, escrow, tradeKey` | [server/trade_api.lua:502](server/trade_api.lua#L502) |
| `tradeGetSnapshot` | Server | `source` | [server/trade_api.lua:220](server/trade_api.lua#L220) |
| `tradeReserveOffer` | Server | `source, itemSelections, weaponSelections, orderContext` | [server/trade_api.lua:270](server/trade_api.lua#L270) |
| `tradeReturnEscrow` | Server | `source, escrow, tradeContext` | [server/trade_api.lua:433](server/trade_api.lua#L433) |
| `UnequipAllWeapons` | Client | `syncServer` | [client/weapons.lua:1047](client/weapons.lua#L1047) |
| `updatestorage` | Server | `source, id, tosize` | [server/jrsInventoryAPI.lua:509](server/jrsInventoryAPI.lua#L509) |
| `UseItemFromWheel` | Server | `source, name` | [server/main.lua:2124](server/main.lua#L2124) |
| `WheelItemInfo` | Server | `name` | [server/main.lua:2111](server/main.lua#L2111) |

## Execution files

The ordering in [fxmanifest.lua](fxmanifest.lua) is part of resource initialization. Preserve it during maintenance.

**Shared:**

```text
@jrs_core/shared/arabic_catalog.lua
@jrs_core/shared/jrs_lang.lua
locales/*.lua
config/config.lua
shared/personal_items.lua
shared/player_interactions.lua
config/robbery.lua
config/weapons.lua
modules/trade/config.lua
```

**Client:**

```text
@jrs_core/shared/restraint_guard.lua
@jrs_core/shared/pad_guard.lua
@jrs_core/shared/mount_guard.lua
@jrs_core/shared/jrs_lang_nui.lua
@uiprompt/uiprompt.lua
@jrs_core/config/level_perks.lua
client/main.lua
client/utils.lua
client/weapons.lua
client/ground.lua
client/social.lua
client/inventory.lua
client/robbery.lua
modules/trade/client.lua
```

**Server:**

```text
server/item_translations.lua
server/item_labels.lua
@oxmysql/lib/MySQL.lua
config/config_logs.lua
server/logger.lua
server/weapon_serials.lua
server/jrsInventoryAPI.lua
server/main.lua
server/metadata.lua
server/items.lua
server/weapons.lua
server/trade_api.lua
server/transactions.lua
server/storage.lua
server/admin_search.lua
server/ground.lua
server/social.lua
server/robbery.lua
modules/trade/server.lua
```

## Shared Arabic catalog

Translations extracted from implementation files have one canonical source: [jrs_core/translations/ar.js](../jrs_core/translations/ar.js). Edit values inside its marked JSON section, keeping valid JSON. Lua reads the same file through `jrs_core/shared/arabic_catalog.lua`; NUI pages load it before their implementation scripts. Do not recreate per-resource catalog copies. Existing original locale files remain separate and unchanged.

NUI uses the documented [Cfx resource asset URL scheme](https://docs.fivem.net/docs/scripting-manual/nui-development/full-screen-nui/). Keep the core dependency and catalog loading order.

## Verification and maintenance

Lua and JavaScript syntax were checked during the repository review, accounting for Cfx backtick hashes. These are static checks; no live RedM session or database installation was performed. Run the resource-specific acceptance checks above in a development environment before production deployment.

Read the [resource index](../../../README.md) and [third-party notices](../../../THIRD_PARTY_NOTICES.md).
