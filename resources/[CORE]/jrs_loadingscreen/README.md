# JRS Loading Screen

[Pack overview](../../../README.md) · [Installation](../../../docs/INSTALLATION.md) · [Resource directory](../../../docs/RESOURCES.md)


Loading screen for RedM and JRS Core. Version **3.1.0**.

The page includes video/slideshow backgrounds, audio controls, a player card,
staff information and English/Arabic text. Character selection controls the
handoff so the page closes when the selector or creator is ready.

## Installation

Keep the folder name `jrs_loadingscreen`. Start `jrs_core` and this resource
before `jrs_character`. The complete pack startup order is in
[the installation guide](../../../docs/INSTALLATION.md).

## Configuration

| File | Purpose |
| --- | --- |
| [config/shared.lua](config/shared.lua) | Core/character handoff, watchdogs and optional skip behaviour |
| [config/server.lua](config/server.lua) | Player count, Steam avatar lookup and optional Discord integration |
| [web/config_main.js](web/config_main.js) | Server title, social links, music, video and slideshow |
| [web/config_staff.js](web/config_staff.js) | Team cards and information |
| [web/locales/en.js](web/locales/en.js), [web/locales/ar.js](web/locales/ar.js) | Page translations |

The displayed player count is configured in `Config.PlayerCount` in
`config/server.lua`. `includeBots` selects whether supported server-list
counts may include bots; `false` shows real connected players. The capacity
comes from the server's maximum-player setting. The configured count sources
include the Cfx server list and local `dynamic.json`.

Keep Steam API keys and Discord bot tokens in private server convars:

```cfg
set jrs_loadingscreen_steam_api_key "YOUR_STEAM_WEB_API_KEY"
set jrs_loadingscreen_discord_token "YOUR_DISCORD_BOT_TOKEN"
```

Discord guild and role IDs are blank in the public configuration. Configure
your own IDs if using that integration. Missing credentials use the configured
fallback behaviour. Do not publish a filled server configuration.

## Media and handoff

Video files are under `web/assets/videos`; music and images are under the
corresponding asset folders. Change social links and staff content for your
server. Keep event names consistent with `jrs_character` when changing the
loading flow. Development close commands are disabled by default.

Verify first connection, returning characters, creator entry, selector handoff,
audio controls and both languages in RedM after changing media or timing.
