# jrs_clothing — Free Edition

[Pack overview](../../../README.md) · [Installation](../../../docs/INSTALLATION.md) · [Resource directory](../../../docs/RESOURCES.md)


Basic clothing shops and outfit management for **jrs_core**, bundled version `4.1.0`.

## Included features

- Text categories and numbered garment model selectors, with an in-game ped preview.
- Shop purchases, server-calculated prices, saved outfits and inventory clothing items.
- Existing outfit management, fitting rooms, body fitting and character-creator integration.
- English and Arabic localization.

This edition does not include clothing images, colour selectors, texture-variant selectors or custom garment dyes. Selecting a garment uses its first allowed catalogue appearance. These editing controls and their NUI handlers have been removed from the distributed source.

## Installation

Use RedM with the required asset packs and the existing jrs_core database. Start `oxmysql`, `jrs_core`, `uiprompt` and `jrs_inventory` before this resource. `/assetpacks` and `/assetpacks-redm` in the manifest are runtime constraints, not resource folder names.

The schema in [sql/install.sql](sql/install.sql) is a reference for manual installation. [server/server_repository.lua](server/server_repository.lua) also initializes and upgrades the clothing tables. It does not install the complete framework database. Keep an existing database backup when upgrading.

## Configuration

| File or setting | Purpose |
|---|---|
| `config/config.lua` / `ClothingConfig` | Shops, categories, prices, discounts, lighting and outfit limits |
| `MenuCommand` | Optional menu command; `nil` disables it |
| `LoadClothesCommand` | Reload current clothing; default `/loadclothes` |
| `ClothesManagement.Command` | Outfit management; default `/ClothesManagement` |
| `OutfitItem`, `SingleItemCategory` | Inventory items used for outfits and individual garments |
| `config/server.lua` | Server-only audit settings and fitting-room routing buckets |
| `shared/pricing.lua` | Shared price quote rules; the server authorizes payment |
| `shared/free_edition.lua` | Fixed garment appearance and saved-texture preservation rules |

There is no configuration switch to enable the removed colour editor or artwork. Changing a shop, price or category does not restore those features.

## Using the shop

Approach an enabled shop, select a text category and use the style arrows or slider to choose a model. Model zero removes the garment where supported. Review the total, confirm the purchase and name the outfit when prompted. Cancel returns the previous appearance.

Saved outfits and clothing items continue to work through `jrs_inventory`. Their ownership, gender restrictions, payment and refund handling stay in the server services. An interface quote never authorizes a purchase by itself.

## Appearance compatibility

Existing saved outfits keep their recorded colours when restored. The Free Edition does not delete or rewrite those stored outfits during installation. A newly selected model uses its fixed default appearance; re-selecting a model can return it to that default. Purchase and client-sync paths accept the fixed default or the owner's stored appearance, preventing arbitrary new garment tints from being saved through those paths.

Keep `shared/clothing/assets.lua` and `shared/clothing/builtin_footwear.lua` at their current paths: `jrs_character` imports them. Catalogue ordering is preserved so saved model indices remain valid. Texture data and low-level appearance restoration remain available for existing records and trusted server integrations.

Client integration uses `OpenClothing` and `CaptureCurrentClothes`. Server appearance integration uses `GetCharacterClothes` and `SetCharacterClothes`. Trusted server exports are intended for framework persistence; access to them must remain on the server.

## Free Edition validation

Automated checks cover catalogue defaults, stored-colour preservation, invalid choices, Lua/JavaScript syntax and browser model-selection controls in English and Arabic. The interface is checked at 1920 × 1080 and 1280 × 720.

Before a release, verify real garment rendering, shop purchases and cancellation, outfit save/wear, reconnect, fitting-room routing and the full character-creation flow on a RedM server with a test database. Browser previews do not execute game natives or live SQL.

## Manifest requirements and startup order

Declared requirements: `oxmysql`, `/assetpacks`, `/assetpacks-redm`, `jrs_core`, `jrs_inventory`.

Declared game(s): `rdr3`. `common` means a shared runtime resource, not a live compatibility certification.

Startup example respecting declared dependencies. Apply it after configuring the server and database; optional/development resources remain subject to the guidance above.

```cfg
ensure oxmysql
ensure jrs_core
ensure uiprompt
ensure jrs_inventory
ensure jrs_clothing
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
| `"bodyfitdebug"` | Client | [client/client_body_fit.lua](client/client_body_fit.lua) |
| `"getnaked"` | Client | [client/client_menus.lua](client/client_menus.lua) |
| `"temptest"` | Client | [client/client_wardrobe.lua](client/client_wardrobe.lua) |
| `"undress"` | Client | [client/client_wardrobe.lua](client/client_wardrobe.lua) |
| `'testclothes'` | Client | [client/client_assets.lua](client/client_assets.lua) |
| `ClothingConfig.ClothesManagement.Command` | Client | [client/client_menus.lua](client/client_menus.lua) |
| `ClothingConfig.LoadClothesCommand` | Client | [client/client_shops.lua](client/client_shops.lua) |
| `ClothingConfig.MenuCommand` | Client | [client/client_menus.lua](client/client_menus.lua) |

## Bundled export reference

Names are case-sensitive. The side indicates where to call the export. `...` indicates an alias/wrapper whose contract must be checked in source. Player `source` is distinct from a character ID. Library exports are not unrestricted public client events.

| Export | Side | Source parameters | Definition |
|---|---|---|---|
| `ApplyFallbackOutfit` | Client | `ped` | [client/client_assets.lua](client/client_assets.lua) |
| `CaptureCurrentClothes` | Client | `ped` | [client/client_snapshot.lua](client/client_snapshot.lua) |
| `EquipMultipleClothes` | Client | `clothesData, ped` | [client/client_wardrobe.lua](client/client_wardrobe.lua) |
| `GetCharacterClothes` | Server | `charid` | [server/server_lifecycle.lua](server/server_lifecycle.lua) |
| `GetClothingInfo` | Client | `category` | [client/client_wardrobe.lua](client/client_wardrobe.lua) |
| `GetEquippedCategories` | Client | `…` | [client/client_wardrobe.lua](client/client_wardrobe.lua) |
| `GetEquippedClothing` | Client | `…` | [client/client_wardrobe.lua](client/client_wardrobe.lua) |
| `GetInventoryClothingState` | Client | `slotDefinitions` | [client/client_wardrobe.lua](client/client_wardrobe.lua) |
| `GetTemperatureProtection` | Client | `…` | [client/client_wardrobe.lua](client/client_wardrobe.lua) |
| `IsBandanaEquipped` | Client | `…` | [client/client_wardrobe.lua](client/client_wardrobe.lua) |
| `IsClothingBusy` | Client | `…` | [client/client_wardrobe.lua](client/client_wardrobe.lua) |
| `IsClothingCategoryEquipped` | Client | `category` | [client/client_wardrobe.lua](client/client_wardrobe.lua) |
| `IsPlayerNaked` | Client | `…` | [client/client_menus.lua](client/client_menus.lua) |
| `IsSchemaReady` | Server | `…` | [server/server_repository.lua](server/server_repository.lua) |
| `NativeHasPedComponentLoaded` | Client | `ped` | [client/client_wardrobe.lua](client/client_wardrobe.lua) |
| `NativeUpdatePedVariation` | Client | `ped` | [client/client_wardrobe.lua](client/client_wardrobe.lua) |
| `OpenClothing` | Client | `…` | [client/client_ui.lua](client/client_ui.lua) |
| `RemoveAllClothesExceptEssentials` | Client | `ped` | [client/client_wardrobe.lua](client/client_wardrobe.lua) |
| `RepairWeaponClothing` | Client | `ped` | [client/client_wardrobe.lua](client/client_wardrobe.lua) |
| `ResolveUniformClothes` | Client | `gender, definition, source` | [client/client_uniforms.lua](client/client_uniforms.lua) |
| `RestorePlayerBodyMeshes` | Client | `ped` | [client/client_wardrobe.lua](client/client_wardrobe.lua) |
| `SetCharacterClothes` | Server | `charid, clothes, outfitid` | [server/server_lifecycle.lua](server/server_lifecycle.lua) |
| `SetDoorLocksEnabled` | Client | `enabled` | [client/client_doors.lua](client/client_doors.lua) |
| `SetMetaPedTag` | Client | `ped, drawable, albedo, normal, material, palette, tint0, tint1, tint2` | [client/client_wardrobe.lua](client/client_wardrobe.lua) |
| `SetNaked` | Client | `naked, notify` | [client/client_menus.lua](client/client_menus.lua) |
| `SmartBodyFitPed` | Client | `ped, clothes` | [client/client_body_fit.lua](client/client_body_fit.lua) |
| `ToggleDoorLock` | Client | `doorName, state` | [client/client_doors.lua](client/client_doors.lua) |
| `ToggleInventoryClothing` | Client | `categories` | [client/client_wardrobe.lua](client/client_wardrobe.lua) |
| `ToggleNaked` | Client | `notify` | [client/client_menus.lua](client/client_menus.lua) |
| `UpdateCustomClothes` | Client | `playerPed, drawable, albedo, normal, material, palette, tint0, tint1, tint2` | [client/client_wardrobe.lua](client/client_wardrobe.lua) |

## Execution files

The ordering in [fxmanifest.lua](fxmanifest.lua) is part of resource initialization. Preserve it during maintenance.

**Shared:**

```text
@jrs_core/shared/arabic_catalog.lua
@jrs_core/shared/jrs_lang.lua
@jrs_core/shared/jrs_lang_nui.lua
locales/*.lua
shared/rpc.lua
config/config.lua
shared/diagnostics.lua
shared/pricing.lua
shared/labels.lua
shared/clothing/componentsbody.lua
shared/clothing/albedo_data.lua
shared/clothing/wearablestates.lua
shared/clothing/assets.lua
shared/clothing/builtin_footwear.lua
shared/clothing/law_filter.lua
shared/free_edition.lua
```

**Client:**

```text
@jrs_core/shared/restraint_guard.lua
@jrs_core/shared/pad_guard.lua
@jrs_core/shared/mount_guard.lua
client/client_assets.lua
client/client_ui.lua
shared/edit_queue.lua
client/client_state.lua
client/client_garments.lua
client/client_edit_queue.lua
client/client_natives.lua
client/client_fitting_room.lua
client/client_camera.lua
client/client_body.lua
client/client_snapshot.lua
client/client_wardrobe.lua
client/client_uniforms.lua
client/client_cart.lua
client/client_menus.lua
client/client_body_fit.lua
client/client_callbacks.lua
client/client_integration.lua
client/client_doors.lua
client/client_shops.lua
```

**Server:**

```text
@oxmysql/lib/MySQL.lua
config/server.lua
server/server_framework.lua
server/server_access.lua
server/server_repository.lua
server/server_catalog.lua
server/server_purchases.lua
server/server_outfits.lua
server/server_lifecycle.lua
```

## Shared Arabic catalog

Translations extracted from implementation files have one canonical source: [jrs_core/translations/ar.js](../../%5BCORE%5D/jrs_core/translations/ar.js). Edit values inside its marked JSON section, keeping valid JSON. Lua reads the same file through `jrs_core/shared/arabic_catalog.lua`; NUI pages load it before their implementation scripts. Do not recreate per-resource catalog copies. Existing original locale files remain separate and unchanged.

NUI uses the documented [Cfx resource asset URL scheme](https://docs.fivem.net/docs/scripting-manual/nui-development/full-screen-nui/). Keep the core dependency and catalog loading order.

## Verification and maintenance

Lua and JavaScript syntax were checked during the repository review, accounting for Cfx backtick hashes. These are static checks; no live RedM session or database installation was performed. Run the resource-specific acceptance checks above in a development environment before production deployment.

Preserve the dependency order in [fxmanifest.lua](fxmanifest.lua) and the shared translation catalog when packaging this resource.
