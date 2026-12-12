# jrs_chat

[Pack overview](../../../README.md) · [Installation](../../../docs/INSTALLATION.md) · [Resource directory](../../../docs/RESOURCES.md)


Operations and integration guide for **jrs_chat**. Bundled version: `1.0.0`.

Project maintenance, branding and contributions: **jrs_core**. Bundled component notices and licenses are preserved.

Character-name chat, OOC messages, announcements and command suggestions with message length and rate limits.

Start after `jrs_core` and use one active chat resource. `config.lua` configures `Language`, `MaxMessageLength` and `MessageCooldown` in milliseconds. `html/js/config.js` controls presentation.

Use `/ooc <message>` for out-of-character chat and `/clearchat` according to source conditions. `chat:*` events are compatibility interfaces used for messages and command suggestions. Client-originated `chat:server:ServerPSA` requires a core staff group. `isChatOpen` reads client interface state.

Test both languages, character names, long/repeated messages, suggestions and announcements with normal/staff accounts. The bundled Vue library retains its original license notice.

## Manifest requirements and startup order

Declared requirements: `jrs_core`.

Declared game(s): `rdr3`. `common` means a shared runtime resource, not a live compatibility certification.

Startup example respecting declared dependencies. Apply it after configuring the server and database; optional/development resources remain subject to the guidance above.

```cfg
ensure oxmysql
ensure jrs_core
ensure jrs_chat
```

## Configuration files

- [config.lua](config.lua).
- [html/js/config.js](html/js/config.js).

The actual configuration files are authoritative. Keep owner identifiers, private service URLs and credentials out of public deployment templates.

## Command registration reference

Quoted names are fixed commands. Configuration expressions and variables resolve at runtime; review their defaults, activation conditions and permissions above or in source. This table does not grant permission to administrative tools.

| Registration expression | Side | Source |
|---|---|---|
| `'clearchat'` | Server | [server/main.lua:78](server/main.lua#L78) |
| `'ooc'` | Server | [server/main.lua:82](server/main.lua#L82) |

## Bundled export reference

Names are case-sensitive. The side indicates where to call the export. `...` indicates an alias/wrapper whose contract must be checked in source. Player `source` is distinct from a character ID. Library exports are not unrestricted public client events.

| Export | Side | Source parameters | Definition |
|---|---|---|---|
| `isChatOpen` | Client | `…` | [client/main.lua:233](client/main.lua#L233) |

## Execution files

The ordering in [fxmanifest.lua](fxmanifest.lua) is part of resource initialization. Preserve it during maintenance.

**Shared:**

```text
shared/locale.lua
shared/jrs_kit.lua
config.lua
```

**Client:**

```text
client/main.lua
```

**Server:**

```text
server/main.lua
```

## Verification and maintenance

Lua and JavaScript syntax were checked during the repository review, accounting for Cfx backtick hashes. These are static checks; no live RedM session or database installation was performed. Run the resource-specific acceptance checks above in a development environment before production deployment.

Read the [resource index](../../../README.md) and [third-party notices](../../../THIRD_PARTY_NOTICES.md).
