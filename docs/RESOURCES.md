# Resource directory

[Pack overview](../README.md) · [Installation](INSTALLATION.md)

Every resource below includes its own English README. Folder names are part of
the integration contract: keep them when copying a resource into your server.

### Core

| Resource | What it does |
| --- | --- |
| [`jrs_chat`](../resources/%5BCORE%5D/jrs_chat/README.md) | Character-aware roleplay chat and server announcements. |
| [`jrs_core`](../resources/%5BCORE%5D/jrs_core/README.md) | Accounts, characters, currency, permissions, shared UI and framework APIs. |
| [`jrs_inventory`](../resources/%5BCORE%5D/jrs_inventory/README.md) | Items, owned weapons, storages, ground drops and inventory services. |
| [`jrs_loadingscreen`](../resources/%5BCORE%5D/jrs_loadingscreen/README.md) | Loading video, player card, server information and character handoff. |

### Characters and appearance

| Resource | What it does |
| --- | --- |
| [`jrs_barber`](../resources/%5BCHARACTER%5D/jrs_barber/README.md) | Free Edition hair, beard and colour services with ped preview. |
| [`jrs_character`](../resources/%5BCHARACTER%5D/jrs_character/README.md) | Character selection, creation, appearance and character switching. |
| [`jrs_clothing`](../resources/%5BCHARACTER%5D/jrs_clothing/README.md) | Free Edition clothing store, individual pieces and colours. |

### HUD

| Resource | What it does |
| --- | --- |
| [`jrs_metabolism`](../resources/%5Bhud%5D/jrs_metabolism/README.md) | Hunger, thirst, consumables and health/stamina/voice indicators. |

### Stores, economy and administration

| Resource | What it does |
| --- | --- |
| [`jrs_admin`](../resources/%5BPROPERTIES%5D/jrs_admin/README.md) | Permission-controlled player administration, reports and world tools. |
| [`jrs_banking`](../resources/%5BPROPERTIES%5D/jrs_banking/README.md) | Cash/gold accounts, branch transfers, vaults and an operation ledger. |
| [`jrs_lottery`](../resources/%5BPROPERTIES%5D/jrs_lottery/README.md) | Persistent tickets, timed draws, jackpots and unclaimed winnings. |
| [`jrs_stables`](../resources/%5BPROPERTIES%5D/jrs_stables/README.md) | Horse and wagon ownership, markets, cargo, care and training. |
| [`jrs_stores`](../resources/%5BPROPERTIES%5D/jrs_stores/README.md) | Buying and selling, baskets, store restrictions and stock. |
| [`jrs_weapons`](../resources/%5BPROPERTIES%5D/jrs_weapons/README.md) | Free Edition store for weapons and ammunition boxes. |

## Configuration map

| System | Start here |
| --- | --- |
| Core, language, owner groups and gameplay | `resources/[CORE]/jrs_core/config/config.lua` |
| Inventory, items and weapons | `resources/[CORE]/jrs_inventory/config/` and the resource README |
| Loading screen appearance and social links | `resources/[CORE]/jrs_loadingscreen/web/config_main.js` |
| Loading screen player count and services | `resources/[CORE]/jrs_loadingscreen/config/server.lua` |
| Character slots, scenes and creation | `resources/[CHARACTER]/jrs_character/config/config.lua` |
| Hair and beard shops | `resources/[CHARACTER]/jrs_barber/config/config.lua` |
| Hunger, thirst and consumables | `resources/[hud]/jrs_metabolism/config.lua` and `consumables.lua` |
| Lottery stations, ticket prices and draws | `resources/[PROPERTIES]/jrs_lottery/config.lua` |
| Weapon and ammunition catalogue | `resources/[PROPERTIES]/jrs_weapons/config/products.lua` |
| Store locations and products | `resources/[PROPERTIES]/jrs_stores/config.lua` and `shared/` |
| Stable locations, horses and wagons | `resources/[PROPERTIES]/jrs_stables/config/` |
| Bank branches and services | `resources/[PROPERTIES]/jrs_banking/config.lua` |
| Administrative limits and commands | `resources/[PROPERTIES]/jrs_admin/config/config.lua` |

Language follows JRS character selection. Native game prompts may intentionally
remain English because their fonts differ from the NUI font. Read each resource
README for its exact translation and optional integration behaviour.
