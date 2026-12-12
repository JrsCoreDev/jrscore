<div align="center">

<img src=".github/assets/jrs-alomary.svg" alt="JRS Core" width="100%">

# JRS Core

**RedM roleplay resources. One core, one visual style.**

English and Arabic interfaces · Shared character and inventory services · Editable source

[Install](docs/INSTALLATION.md) · [Browse resources](docs/RESOURCES.md) · [Download ZIP](https://github.com/JrsCoreDev/jrscore/archive/refs/heads/main.zip) · [Issues](https://github.com/JrsCoreDev/jrscore/issues)

</div>

## About the pack

Resource collection maintained by **JRS-Alomary** ([JrsCoreDev](https://github.com/JrsCoreDev)), built around [JRS Core](https://github.com/JRS-CORE/jrscore).

JRS Core brings the framework, character flow, inventory and supporting gameplay
resources into one repository. Each resource keeps its own configuration,
manifest and English README so you can understand what it needs before using it.

- Shared core services for character state, money, permissions, UI and language.
- English and Arabic interfaces, with RTL layouts where supported.
- A matching dark image-based interface across the updated stores and menus.
- Free Editions of the clothing, barber and weapon stores with their scope explained in each README.
- A consolidated base SQL file for fresh installations; resource-specific schemas remain alongside their scripts.

## Included JRS resources

The main collection contains **14 resources**, grouped by their folder names.
Follow a resource link for its features, setup, configuration and integrations.

### Core

| Resource | What it does |
| --- | --- |
| [`jrs_chat`](resources/%5BCORE%5D/jrs_chat/README.md) | Character-aware roleplay chat and server announcements. |
| [`jrs_core`](resources/%5BCORE%5D/jrs_core/README.md) | Accounts, characters, currency, permissions, shared UI and framework APIs. |
| [`jrs_inventory`](resources/%5BCORE%5D/jrs_inventory/README.md) | Items, owned weapons, storages, ground drops and inventory services. |
| [`jrs_loadingscreen`](resources/%5BCORE%5D/jrs_loadingscreen/README.md) | Loading video, player card, server information and character handoff. |

### Characters and appearance

| Resource | What it does |
| --- | --- |
| [`jrs_barber`](resources/%5BCHARACTER%5D/jrs_barber/README.md) | Free Edition hair, beard and colour services with ped preview. |
| [`jrs_character`](resources/%5BCHARACTER%5D/jrs_character/README.md) | Character selection, creation, appearance and character switching. |
| [`jrs_clothing`](resources/%5BCHARACTER%5D/jrs_clothing/README.md) | Free Edition clothing store, individual pieces and colours. |

### HUD

| Resource | What it does |
| --- | --- |
| [`jrs_metabolism`](resources/%5Bhud%5D/jrs_metabolism/README.md) | Hunger, thirst, consumables and health/stamina/voice indicators. |

### Stores, economy and administration

| Resource | What it does |
| --- | --- |
| [`jrs_admin`](resources/%5BPROPERTIES%5D/jrs_admin/README.md) | Permission-controlled player administration, reports and world tools. |
| [`jrs_banking`](resources/%5BPROPERTIES%5D/jrs_banking/README.md) | Cash/gold accounts, branch transfers, vaults and an operation ledger. |
| [`jrs_lottery`](resources/%5BPROPERTIES%5D/jrs_lottery/README.md) | Persistent tickets, timed draws, jackpots and unclaimed winnings. |
| [`jrs_stables`](resources/%5BPROPERTIES%5D/jrs_stables/README.md) | Horse and wagon ownership, markets, cargo, care and training. |
| [`jrs_stores`](resources/%5BPROPERTIES%5D/jrs_stores/README.md) | Buying and selling, baskets, store restrictions and stock. |
| [`jrs_weapons`](resources/%5BPROPERTIES%5D/jrs_weapons/README.md) | Free Edition store for weapons and ammunition boxes. |

The existing optional `jrs_updater` resource is also retained. Dependencies and
CFX base resources live alongside the JRS collection; they are not included in
the count above. Their own notices and licenses are preserved.

## Get started

1. Download the repository or clone `https://github.com/JrsCoreDev/jrscore.git`.
2. Set up RedM/OneSync and a UTF-8 MySQL/MariaDB database.
3. For a fresh server, import [sql/jrscore.sql](sql/jrscore.sql), then configure
   your private server settings and use the documented startup order.
4. Configure the resources for your server and test character creation,
   inventory and one purchase before opening to players.

The [installation guide](docs/INSTALLATION.md) explains the full order, database
setup and the difference between the latest source and the version-pinned
txAdmin recipe. Existing servers should follow [the upgrade notes](docs/UPGRADING.md).

## Interface previews

<img src=".github/assets/weapons-en.png" alt="JRS weapon store in English" width="440">
<img src=".github/assets/lottery-en.png" alt="JRS lottery in English" width="300">

These previews show the interface artwork; the game world is rendered by RedM.

## Documentation and support

- [Installation and startup](docs/INSTALLATION.md)
- [Resource and configuration directory](docs/RESOURCES.md)
- [Upgrading and existing data](docs/UPGRADING.md)
- [Known integration limits](docs/KNOWN_ISSUES.md)
- [Contributing](CONTRIBUTING.md) · [Credits](CREDITS.md) · [Security](SECURITY.md)
- [Report an issue](https://github.com/JrsCoreDev/jrscore/issues)

## License

JRS project code is distributed under [GNU GPL v3](LICENSE). Keep the license
and original component attributions when sharing changes. Third-party libraries
and assets retain their own notices and rights. JRS Core is an independent
project and is not endorsed by Rockstar Games.
