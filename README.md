<div align="center">

<img src=".github/assets/jrs-alomary.svg" alt="jrs_core — RedM framework" width="100%">

# JRS Core

**Build your RedM server with one connected framework.**

Free source · 14 JRS resources · English + Arabic · Lua / JavaScript

<a href="docs/TXADMIN.md"><img src=".github/assets/install-txadmin.svg" alt="Install with txAdmin" width="180"></a>
<a href="https://github.com/JrsCoreDev/jrscore/releases/latest/download/jrscore.zip"><img src=".github/assets/download.svg" alt="Download ZIP" width="180"></a>
<a href="docs/INSTALLATION.md"><img src=".github/assets/documentation.svg" alt="Documentation" width="180"></a>
<a href="https://github.com/JrsCoreDev/jrscore/issues"><img src=".github/assets/support.svg" alt="Get Support" width="180"></a>

</div>

## Welcome to JRS Core

JRS Core brings accounts, characters, inventory, appearance, stores and economy
into one RedM resource collection. Shared services keep character state, money,
permissions and language consistent across the pack. Each resource includes an
English setup guide and its own configuration.

Maintained by [JrsCoreDev](https://github.com/JrsCoreDev). Project and component
attributions are listed in [Credits](CREDITS.md).

## Download and install

| Start here | What you receive |
| --- | --- |
| **[Install with txAdmin](docs/TXADMIN.md)** | The versioned pack, database setup and generated server configuration. Recommended for a new server. |
| **[Download ZIP](https://github.com/JrsCoreDev/jrscore/releases/latest/download/jrscore.zip)** | The latest published pack with resources, SQL, configuration template and English guides. |
| [Release notes](https://github.com/JrsCoreDev/jrscore/releases/latest) | Version details and the SHA-256 checksum file. |
| [Latest source](https://github.com/JrsCoreDev/jrscore/archive/refs/heads/main.zip) | The development branch for contributors and manual integration. |

For txAdmin, choose **Remote URL Template** and paste:

```text
https://raw.githubusercontent.com/JrsCoreDev/jrscore/main/recipe/jrscore.yaml
```

Follow the [txAdmin guide](docs/TXADMIN.md) for requirements and setup.
Existing servers should use the [upgrade guide](docs/UPGRADING.md).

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

## Interface previews

<img src=".github/assets/weapons-en.png" alt="JRS weapon store in English" width="440">
<img src=".github/assets/lottery-en.png" alt="JRS lottery in English" width="300">

The previews show interface artwork. The game world is rendered by RedM.

## Documentation and community

- [Installation](docs/INSTALLATION.md) · [txAdmin setup](docs/TXADMIN.md) · [Downloads](docs/DOWNLOADS.md)
- [Resource directory](docs/RESOURCES.md) · [Upgrading](docs/UPGRADING.md) · [Known limits](docs/KNOWN_ISSUES.md)
- [Report a bug or request a feature](https://github.com/JrsCoreDev/jrscore/issues)
- [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [Third-party notices](THIRD_PARTY_NOTICES.md)

## License

JRS project code is distributed under [GNU GPL v3](LICENSE). Third-party code
and artwork retain their original notices and rights. JRS Core is an independent
project and is not endorsed by Rockstar Games.
