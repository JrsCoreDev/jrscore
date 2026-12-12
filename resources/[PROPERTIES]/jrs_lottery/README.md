# jrs_lottery 2.2.0

[Pack overview](../../../README.md) · [Installation](../../../docs/INSTALLATION.md) · [Resource directory](../../../docs/RESOURCES.md)


RedM lottery converted from mms-lottery 1.1.2 to the actual JRS Core API.
Original author: Markus Mueller / RetryR1v2. JRS conversion and fixes: JRS.

## Installation

1. Stop `mms-lottery` and remove its `ensure` line if it was installed.
2. The resource creates missing lottery tables in the database used by oxmysql
   on startup. The database account needs `CREATE` permission for automatic
   installation. Alternatively, import `installation/jrs_lottery.sql` manually
   before starting the resource.
3. Place this folder in your server resources under the exact name `jrs_lottery`.
4. Start it after your framework and character resources:

```cfg
ensure oxmysql
ensure jrs_core
ensure jrs_character
ensure jrs_inventory
ensure jrs_lottery
```

OneSync is required for server-side station distance checks. Use one running copy
of this resource against a given database.

The resource uses the JRS Core API: `getCoreApi()`,
`IsCharacterReady`, `GetCharacter`, `removeMoney(source, 0, amount)`,
`addMoney(source, 0, amount)`, `NotifyTip`, Core UI ownership, and the Core
`IsAdmin` export. Tickets are database entries, as in the original resource;
no inventory item SQL or images are required. Cash changes pass through Core,
which updates the inventory balance. The inventory closes when opening the menu.
There are no external menu, utility or inventory framework dependencies.

Add the startup lines above to your server configuration. Keep
`installation/jrs_lottery.sql` in the resource; it is the schema source used
for automatic installation. Existing tables, tickets, prizes and saved draw
deadlines are retained. Startup does not migrate columns in older schemas.

## Use and configuration

- Go to a station and press **E**. Use the mouse, or navigate with arrow keys and
  confirm with Enter. Escape, Backspace, the close button or the title close icon
  closes the menu.
- The standalone NUI uses a black panel image and gray slot/button images without
  box borders. Theme assets are in `html/theme`; layout and behavior are in
  `html/lottery.css` and `html/lottery.js`. The page starts hidden with a transparent
  background. Core UI ownership prevents opening over another active interface.
- Default stations: Blackwater, Valentine, Rhodes, Saint Denis.
- Default ticket price: **$5**. Maximum **3 tickets per character per draw**.
- Default interval: **100 minutes**. Starting contribution: **$10**, added only
  with the first purchased ticket of the round.
- Each purchased ticket has an equal chance. Winners may be offline; prizes
  remain until that same character visits a station and collects them.
- Claim collects all pending prizes for that character in one payment.
- `config.lua` contains timing, prices, stations, NPC and blip options.
- `locales/en.lua` and `locales/ar.lua` contain English and Arabic text. The menu,
  purchase/claim notifications and draw announcements use the player's language
  from JRS Core (`jrsLanguage`). Changing language updates an open menu.
  Native interaction prompts and map blip titles stay English through `_UE`,
  matching the Core's native-font policy. Console logs and webhooks use English.
- Discord webhook settings are in `server/config.lua` only, disabled by default.
  Only draw results are sent when explicitly enabled.
- Changing the interval affects future rounds. An existing saved deadline remains
  in effect. An overdue round is drawn once after startup, followed by a full new
  interval; downtime does not generate repeated empty draws.
- Purchases and claims require a loaded character, a living server-side player
  ped, routing bucket zero and station proximity. These conditions are rechecked
  after a payment reservation, before any cash call.
- When RedM server ped-health synchronization is unavailable, a zero maximum
  health value is treated as missing data. Server checks use the JRS death and
  incapacity states; native health is also enforced when it is available.
- Core export references are refreshed after a Core restart. Menus, NPCs and
  blips are cleared during character unload or Core stop. A model request that
  finishes after that cleanup cannot restore the previous character's NPCs.
- The NUI countdown and status update within the current session. Callbacks from
  an older session cannot purchase tickets or close a newly opened menu. Payment
  buttons wait for initial server status and respect the action cooldown.
- Invalid timing or saved round data keeps the lottery unavailable and logs the
  startup problem instead of accepting payment requests.

## Administration

`/jrs_lottery_draw` runs a draw now. `/jrs_lottery_review` prints unresolved payment
rows to the server console. Both check administrator permission through JRS Core;
both also work from the server console without `/`.

The four tables are `jrs_lottery_state`, `jrs_lottery_tickets`,
`jrs_lottery_draws` and `jrs_lottery_rewards`. Tickets and paid prizes are kept
for audit rather than deleted after every round.

If upgrading an already running MMS lottery, the original `mms_*` tables are
left intact. Existing MMS tickets/prizes are **not automatically migrated**:
the old rows contain an account identifier without a character ID, so automatically
assigning them to a character could pay the wrong character. Settle/reconcile those
old entries before switching systems. Never run both lotteries simultaneously.

## Interrupted payments

Normal repeated and concurrent requests cannot double-pay. Cash changes and
lottery writes cross two separate resources, so they cannot share one SQL
transaction. Core currency persistence is separate from the lottery records. A process
crash or database failure at that boundary therefore needs reconciliation.

- `preparing` tickets are held if the cash result or final transaction is uncertain;
  they are not eligible for a draw and block further purchases by that character.
- `processing` prizes are held if payment may have succeeded but final recording
  failed. They are not automatically paid again, including after restart.
- The server logs affected ticket IDs or claim tokens. Run `jrs_lottery_review`
  and compare Core/server logs and the player's actual balance before resolving.
- Do not blindly reset `processing` to `pending`: that can duplicate a payment.
  If confirmed paid, mark the affected claim-token rows `paid`; if confirmed
  unpaid, restore those rows to `pending` and clear `claim_token`.
- For an unresolved purchase, return any confirmed debit through the normal JRS
  admin money tools, then mark the ticket `cancelled`. If no debit occurred, simply
  mark it `cancelled`. Do not edit the jackpot for a cancelled reservation.

These states deliberately preserve evidence instead of guessing whether to
retry/refund. Exactly-once persistence across a hard server crash requires a
transactional, idempotent money API in JRS Core; this resource does not modify Core.

## Validation

From this resource directory, run with Lua 5.4:

```sh
lua tests/server_spec.lua
lua tests/client_spec.lua
```

The tests load the JRS Core shared translation runtime from
`../../[CORE]/jrs_core/shared/jrs_lang.lua`; both suites also accept an explicit
path to that file as their first command-line argument. Run them from the
resource directory. The remaining RedM/JRS/SQL interfaces are mocked.

The suites contain 51 behavioral tests (34 server, 17 client). They cover payment
checks, character ownership, draws, interrupted operations, language selection
and Core restart handling, NUI session isolation and focus ownership, automatic
table installation, partial installation recovery and existing-data preservation.
Mocked tests do not replace live MySQL and in-game
verification. Test purchasing, collecting, NPC ground placement and menu behavior
on a test server before enabling the resource for players.
