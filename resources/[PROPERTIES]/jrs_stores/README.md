# JRS Stores

[Pack overview](../../../README.md) · [Installation](../../../docs/INSTALLATION.md) · [Resource directory](../../../docs/RESOURCES.md)


**Version: 2.5.2**  
JRS project code is distributed under the pack's [GPL-3.0 license](../../../LICENSE). Bundled third-party notices remain in their respective files.

A RedM storefront for JRS Core and JRS Inventory. Supports buying and selling, English and Arabic, quantities and baskets, job and grade restrictions, limited stock, cash and gold.

## Dependencies and startup

Start the database, core and inventory before this resource:

```cfg
ensure oxmysql
ensure jrs_core
ensure jrs_inventory
ensure jrs_stores
```

The resource requires JRS Core's `getCoreApi()` export to resolve the loaded character and access framework services.

`jrs_character` controls character and language selection; the store follows the state and language published by `jrs_core`. No changes to the core, character or inventory resources are required.

Start `weathersync` if opening hours are enabled for a store. The server reads `exports.weathersync:getTime()`; a scheduled store remains closed when the authoritative clock is unavailable.

Add the startup lines above to your server configuration. After updating this resource, run `restart jrs_stores` in the server console.

## Interface and Barber artwork

The interface uses the **same seven image files** as `jrs_barber/ui/barber/ink-theme/`:

```text
fx-panel-plain.png
tab.png / tab-active.png
card.png / card-active.png
fx-slot.png / fx-slot-active.png
```

The files were copied unchanged to `html/ink-theme/`, and their SHA-256 hashes were verified. The store serves its own copies, so Barber does not need to be running to display the interface.

- Styles: `html/css/jrs-stores.css`, using Barber's backgrounds, edges and warm palette.
- Interface behavior: `html/index.js`.
- Product artwork: `html/products/`; item-to-image mapping: `html/product-images.js`.
- Previous admin interface assets remain in the resource, but their stylesheets are no longer loaded by `index.html`.

The interface follows the character's language, using RTL for Arabic and LTR for English. Quantity input accepts Arabic digits. Drag the header to move the panel, use Center to reset its position, or press Escape to close it.

## Configuration

| File | Purpose |
| --- | --- |
| `config.lua` | Store locations, jobs, grades, hours, stock and sale settings |
| `shared/buyitemsCFG.lua` | Products the store sells to players |
| `shared/sellitemsCFG.lua` | Products the store buys from players |
| `shared/language.lua`, `shared/ui.lua` | Text, language helpers and store conditions |
| `shared/jrs_framework.lua` | JRS callbacks, character, currency and clock integration |
| `server/jrs_inventory.lua` | Native `item/itemId/metaData` normalization and item-definition checks |

Item identifiers must match your JRS Inventory definitions in `jrs_items`, including capitalization. Default identifiers include:

```text
Bandage
boarmusk
TurtleShell
```

The sale configuration also includes these optional identifiers:

```text
birdfeather, feathers, kcondorb, kcondorf, ratboobyf_c
```

The store checks the inventory's actual item definitions and hides undefined products. Define optional products in your inventory database or adjust the store configuration to use your existing items.

Sales use the actual stack `itemId` and case-insensitive item-name matching. Metadata is preserved when returning an item after a failed sale credit.

## Transaction behavior

- The server validates location, job, grade, currency, price, quantity and stock.
- The client submits product keys and quantities; client-supplied prices are not trusted.
- Store sessions belong to the player and current character and are refreshed while the interface is open.
- Character changes and expired sessions invalidate old requests. Currency methods include the player source, and stale financial references cannot act on a replacement character.
- Repeated `requestId` values are rejected. A basket may contain up to 50 product rows and 500 units per row, subject to lower stock limits.
- A failed item grant triggers a refund attempt. A failed credit for a sold item triggers an item-return attempt.
- Basket rows can succeed or fail independently; unsuccessful rows remain available for review.
- Dynamic stock is held in resource memory and resets from configuration after a restart. It is not persistent SQL stock.
- Fishing rods use the inventory's actual `createWeaponOwned` API. Other weapon-store functionality is outside this resource.

## Integration

Open a store from another client resource while retaining server validation:

```lua
TriggerEvent('jrs_stores:Client:OpenShop', 'Valentine')
```

Use an existing key from `Config.Stores`. The player must be near that store's interaction point.

`GetShopLinkState` and `IsWeaponShopRented` remain as compatibility exports returning an empty result and `false`, respectively. They do not manage weapon-store rentals.

## Optional logging

When `Config.UseWebhook = true`, configure the URL through a **private server convar**:

```cfg
set jrs_stores_webhook "YOUR_PRIVATE_WEBHOOK_URL"
```

Do not use `setr` or place the URL in shared files. No request is sent when logging is disabled or the URL is empty.

## Validation and limitations

Before deployment, verify cash and gold purchases/sales, refunds, item returns, fishing-rod purchases, a full inventory, job restrictions, opening hours and undefined-product filtering on a test server.

Check English and Arabic, Arabic quantity input, search, baskets, closing and reopening, reconnecting and character switching. Mocked framework and browser checks do not replace real RedM and database verification.

## Transparent startup and closing

The NUI document must keep `color-scheme: normal` on `:root` and transparent `html`/`body` backgrounds. Applying `color-scheme: dark` to the document root makes Chromium paint an opaque `#121212` viewport even when `#panel` is hidden. The store artwork and palette are defined separately in `html/css/jrs-stores.css`.

Version 2.5.2 fixes that startup overlay. Run `restart jrs_stores` to reload the updated stylesheet. Browser regression checks cover hidden startup, opening, closing, repeated opens, and transparent space around the panel.
