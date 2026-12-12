# JRS Free Weapon Store 2.0.3

[Pack overview](../../../README.md) · [Installation](../../../docs/INSTALLATION.md) · [Resource directory](../../../docs/RESOURCES.md)


A free, editable RedM weapon and ammunition store for JRS Core and JRS Inventory.
The interface has two tabs: **Weapons** and **Ammunition**. In-game purchases use
cash prices configured by the server owner; set a price to `0` to give that
product away without a money call.

## Installation

1. Install JRS Core, JRS Inventory and their normal database schemas.
2. Place this resource in a folder named `jrs_weapons`.
3. Add the startup order below to your server configuration. OneSync is required
   for server-side player position checks.

```cfg
ensure oxmysql
ensure jrs_core
ensure jrs_inventory
ensure jrs_clothing
ensure jrs_barber
ensure jrs_character
ensure jrs_weapons
```

The store uses the existing inventory item and weapon definitions. It needs no
separate shop SQL or optional logging, government, licensing or streamed-prop
resource. JRS Inventory creates and owns weapon records and serial numbers.

When upgrading from the full edition, stop the old resource and replace its
folder with the free edition. Do not overlay the old scripts or run both
editions together. Keep a backup of the old resource and its optional data.
Existing inventory and weapon records are retained; the free edition does not
delete, migrate or apply older customizations and optional system tables.

## Use

- Visit a weapon store and press **E**. Select a weapon or enter an ammunition
  box quantity, then press **Buy**. Escape or the close button closes the store.
- Each weapon purchase grants one ordinary inventory-owned weapon with no
  starter ammunition. Weapon limits remain controlled by JRS Inventory.
- Ammunition purchases grant inventory boxes. Use a box from the inventory to
  load a compatible owned weapon. The box is consumed only when loading can
  proceed. Ammunition synchronization and persistence use the inventory API.
- English and Arabic follow the character's selected JRS language, including
  changes while the store is open. Native interaction prompts and blip titles
  use English through the Core translation helper.

Default locations are Valentine, Tumbleweed, Strawberry, Blackwater, Rhodes,
Guarma and Saint Denis. The default catalogue has 31 weapons and seven regular
ammunition types. Products absent from the inventory definitions are hidden.

## Configuration

| File | Settings |
| --- | --- |
| `config/config.lua` | Locations, NPCs, blips, interaction distances, purchase cooldown, session lifetime and ammunition quantity limit |
| `config/products.lua` | Weapon/item identifiers, prices, English/Arabic labels, artwork, rounds per ammunition box and ammunition capacity |
| `locales/en.lua`, `locales/ar.lua` | Interface and notification text |
| `html/store.css` | Gray card interface and responsive layout |
| `html/theme.css` | Black panel artwork and gray image cards/buttons without rectangular frames |

Product IDs must be unique. Weapons use `kind = 'weapon'` and a name recognized
by the inventory weapon registry. Ammunition uses `kind = 'ammo'`, its actual
inventory item name, ammo type, weapon family, rounds per box and maximum ammo.
Prices are per weapon or per ammunition box. Artwork paths are relative to
`html/`; bundled product images are in `html/images/`.

## Scope and integration

This edition provides buying weapons and ammunition, plus the inventory
handshakes needed to equip weapons and use purchased boxes. It contains no
gunsmith customization, crafting, inspection, cleaning, repair, durability
system, license desk, level/job unlocks, paid packages, personal stores,
government revenue, belt attachments, scope toggles or streamed ornaments.

Cash changes use `getCoreApi().removeMoney(source, 0, amount)` and
`addMoney(source, 0, amount)`. Weapons use the inventory's actual
`createWeaponOwned` result and retain ordinary limits. Ammunition uses
`canCarryItem`, `canAcquireItem`, `addItem`, `subItem` and `syncWeaponAmmo`.
UI focus uses the Core's `AcquireUI`/`ReleaseUI` ownership service.

`GetWeaponRequiredLevel` returns `0` for the inventory's equipment check.
The local `jrs_weapons:load_components` handler acknowledges equipment loading
without applying customizations. No old full-edition network endpoints are
registered.

## Payments and interrupted operations

The server verifies the loaded character, living player, routing bucket,
location, catalogue entry, price, quantity, cash and inventory capacity. Sessions
belong to one character; duplicate requests and overlapping purchases are
rejected. An explicit failed grant triggers a refund attempt.

RedM may not expose server-side ped health data. A zero maximum-health reading
is treated as unavailable data instead of proof of death. JRS death/incapacity
state flags are checked on the server, with native health checks when supported;
the client also rejects native dead peds. Distance, character and routing-bucket
checks remain active. Distance, death/incapacity and activity restrictions have
separate player messages.

A small per-character resource KVP journal records in-progress payments. Known
unpaid refunds are returned when the same character next opens a store. Unknown
debit/grant/refund results remain held for administrator review rather than
being repeated. Preserve the resource's KVP data across updates. Reconcile held
records against Core/inventory logs before resolving them.

Core cash persistence, inventory delivery and the KVP journal are separate
systems. A hard process crash cannot be made atomic across them by this resource.
The same limitation applies to ammunition consumption and inventory ammo writes.

## Validation

Run from the resource directory with Lua 5.4:

```sh
lua tests/server_spec.lua
lua tests/client_spec.lua
```

The suites load `../../[CORE]/jrs_core/shared/jrs_lang.lua` by default. Pass an
explicit path to that file as the first argument when using another layout.
The remaining game and inventory interfaces are mocked. Coverage includes
purchases, invalid requests, limits, refunds, timeouts, character switching,
restarts, translations, UI ownership, equipment acknowledgement and ammo use.

Validate actual purchasing, serial-number creation, weapon equipping,
ammunition use, inventory limits, NPC placement and reconnecting on a RedM test
server before deployment. Mocked and browser checks do not replace gameplay
and live database verification.
