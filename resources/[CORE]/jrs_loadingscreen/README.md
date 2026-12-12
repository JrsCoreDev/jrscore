# JRS Loading Screen

[Pack overview](../../../README.md) · [Installation](../../../docs/INSTALLATION.md) · [Resource directory](../../../docs/RESOURCES.md)


Loading screen for RedM and JRS Core. Version **3.1.1**.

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

## Cfx player count and automatic fallback

Set `Config.PlayerCount.cfxServerUrl` in `config/server.lua` to the server's
complete join link, for example `https://cfx.re/join/YOUR_CODE`.
The public default is empty, which displays real connected players.

When the Cfx link returns valid data, the existing server-list counting and
configured smoothing remain active. Empty/invalid links, request errors,
malformed data, request timeouts and expired readings fall back to
`GetPlayers()` and the local `sv_maxclients`. Old cached/synthetic counts and
capacities are ignored during fallback. A later successful poll restores Cfx
counting automatically.

`listRefreshMs` controls the Cfx polling interval and `requestTimeoutMs` bounds
each attempt. `includeBots` still controls the supported listed-count mode.
The `jrs_cfx_join_id` server convar takes precedence when explicitly set.
The legacy `cfxJoinId` option is used only if `cfxServerUrl` is omitted; the
resource no longer copies a hidden join link from Core.

After changing the link, restart `jrs_loadingscreen`. The loading page receives
its initial count through connection handover; this update does not add a new
browser-side live counter.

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
