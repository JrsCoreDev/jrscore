# jrs_core

[Pack overview](../../../README.md) · [Installation](../../../docs/INSTALLATION.md) · [Resource directory](../../../docs/RESOURCES.md)


Operations and integration guide for **jrs_core**. Bundled version: `2.6.1`.

Project maintenance, branding and contributions: **jrs_core**. Bundled component notices and licenses are preserved.

`jrs_core` manages accounts, active characters, cash, gold, dirty money, jobs, permission groups, XP, levels, notifications, menus, inputs and the HUD. It also provides gameplay controls, population settings, connection monitoring, taxes and daily challenges.

## Installation and database

1. Prepare RedM, OneSync and a UTF-8 database, and configure the private `oxmysql` connection on the server.
2. For a fresh installation, review `../../../sql/jrscore.sql` in the complete package and import it into an empty database. This resource's `sql/` files contain additions and migrations, not the complete base schema.
3. The main tables are `jrs_users` and `jrs_characters`. The XP table is selected by `Config.XpTable`; check its actual value before migrating an existing database.
4. Configure `config/config.lua` and `config/level_perks.lua`. Start `oxmysql` before core and start character/inventory consumers afterwards.
5. Select a character before testing character APIs. A connected player does not necessarily have a ready character.

## Automatic server ownership

With `set jrs_first_player_owner 1` in `server.cfg`, the first accepted account
on a new, empty database is saved as `owner` in `jrs_users.group`. No Steam,
license or Discord account is preloaded into the installation SQL.

The account registration and owner claim use one database transaction. The
singleton `jrs_core_bootstrap` row ensures that simultaneous first connections
cannot claim multiple bootstrap owners. The claim survives resource/server
restarts and character deletion. Existing databases do not automatically grant
ownership to a new account.

The first-account path is independent of txAdmin ownership: a player with the
server-side `jrscore.owner` ACE is also saved as `owner` when connecting.
The template grants this ACE to `group.admin`, which txAdmin can assign to the
deploying administrator. Owner has full JRS command permissions; unavailable
resources and character-readiness requirements still apply.

Join your fresh server before allowing public players when first-account
bootstrap is enabled. Set `jrs_first_player_owner` to `0` to disable that path;
txAdmin / explicit owner access remains available. `Config.CoreOwners` is an
optional empty allowlist, not a requirement for automatic ownership.

The bootstrap schema is installed automatically by Core and is also provided in
`sql/owner_bootstrap.sql`. Account storage must succeed before the player is
accepted; an unavailable database never creates a memory-only owner account.

## Configuration

| Setting | Purpose |
|---|---|
| `Config.defaultlang` | Default language; translation catalogs are in language directories |
| `RequireSteam`, `RequireDiscord`, `Whitelist`, `WhitelistDiscord` | Connection requirements and allowlists |
| `CoreOwners`, `AdminGroups`, `CommandPermissions` | Optional explicit owners, staff groups and per-command grants |
| `Commands` | Actual command names; a permission key can differ from the chat command |
| `StartMoney`, `StartGold`, `StartDirtyMoney`, `StartItems`, `StartWeapons` | Starting assets |
| `Levels`, `JobXP`, `DoubleXP`, `PersonalXP` | General/job XP and multipliers |
| `Hud`, `HudEditor`, `HudGate`, `LevelHud`, `MiniMap`, `JrsCrosshair` | HUD, editor, visibility gates, map and reticle |
| `Gamepad`, `InputWheel`, `PlayerInteractions` | Input devices, item wheel and interactions |
| `Performance`, `Traffic`, `Animals`, `Gameplay` | Population, world behavior and performance |
| `ConnectionGuard`, `NetworkGuard`, `RestartManagement` | Connection checks and restart coordination |
| `Taxes`, `Economy`, `LevelPerks`, `JobPerks` | Taxes, economy and perks; some are defined in `config/level_perks.lua` |

The main settings are consolidated in these two files. Separate `config/levels.lua` and `config/inputwheel.lua` files do not exist in this version. Weekly income tax has a local `Cfg` table in `server/server_income_tax.lua`. Where a configuration group is assigned more than once, the later assignment replaces the earlier table.

**Bank-tax integration requires repair:** income tax queries `jrs_bank_users.status`, while the bundled bank uses `bank_users` without that column. Review and test this integration before relying on bank collection. Documentation and language cleanup do not migrate balances.

## Developer API

Use these examples in a trusted **server** resource. Do not expose unrestricted money or XP grants as client events.

```lua
local JRS = exports.jrs_core:getCoreApi()
local function rewardPlayer(src)
    if not JRS.IsCharacterReady(src) then return false end
    local character = JRS.GetCharacter(src)
    if not character then return false end
    local paid = JRS.AddMoney(src, 25)
    if paid then JRS.NotifyRightTip(src, 'Reward received', 3000) end
    return paid
end
```

| API | Meaning |
|---|---|
| `GetCharacter(src)`, `IsCharacterReady(src)` | Read the active character and check readiness |
| `AddMoney(src, amount)`, `RemoveMoney(src, amount)` | Cash operations; check the result before completing a related reward |
| `addMoney(src, currency, amount)` | Legacy currency API: `0` cash, `1` gold, `3` dirty money; its signature differs from `AddMoney` |
| `AddXP(src, amount, reason, callback)` | Server XP grant with an audit reason |
| `GetGroup(src)`, `SetGroup(src, group, callback)` | Account groups through core cache and persistence |
| `CanUseCommand(src, permissionKey)` | Core command authorization |
| `GetLanguage(src)`, `SetLanguage(...)` | Character language; check the source signature below |

**Client** example:

```lua
local JRS = exports.jrs_core:getCoreApi()
JRS.NotifyRightTip('Ready', 3000)
JRS.SetCustomDestination(vector3(0.0, 0.0, 0.0), 'Destination')
JRS.Rpc('jrs:getPlayerData', function(data)
    print(json.encode(data))
end, {})
```

Client and server `getCoreApi()` objects differ. More examples are in [api_usage_examples.lua](api_usage_examples.lua). Change wallets and groups through core rather than writing SQL behind its cache.

## Commands and permissions

`Config.Commands` maps permission keys to command names. For example, `givemoney` defaults to `/addmoney`, and `setjob` defaults to `/addjob`. `Config.CommandPermissions` uses the logical key. Avoid granting administrative permissions to normal players.

Display and diagnostic commands include `/corehud`, `/cash`, `/gold`, `/daily`, `/challenges` and `/paddiag`. Their conditions and permissions differ; the command source reference below identifies each registration. Read configurable names from configuration rather than assuming defaults in integrations.

## Maintenance and acceptance checks

- Missing export: check startup order, resource version and execution side.
- Connected player without a character: wait for the ready gate rather than creating a replacement wallet/account.
- Permission failure: check `CoreOwners`, `jrs_users.group` and the logical permission key.
- Balance disagreement after direct SQL edits: refresh through core APIs and avoid bypassing its state.
- `versions.json` describes the bundled resources; it is not an online update check.

Test new/existing accounts, character selection and switching, saved balances after reconnect, permission revocation while connected, both languages, HUD/menu behavior, XP rewards and a full restart. Syntax checks do not establish native compatibility or SQL migration correctness.

## Manifest requirements and startup order

Declared requirements: `oxmysql`.

Declared game(s): `rdr3`. `common` means a shared runtime resource, not a live compatibility certification.

Startup example respecting declared dependencies. Apply it after configuring the server and database; optional/development resources remain subject to the guidance above.

```cfg
ensure oxmysql
ensure jrs_core
```

## Configuration files

- [config/config.lua](config/config.lua).
- [config/level_perks.lua](config/level_perks.lua).

The actual configuration files are authoritative. Keep owner identifiers, private service URLs and credentials out of public deployment templates.

## Bundled SQL

- [sql/character_service.sql](sql/character_service.sql).
- [sql/dirty_money.sql](sql/dirty_money.sql).
- [sql/language.sql](sql/language.sql).

Review the installation/migration instructions above first. A resource creating its own tables does not imply that it creates the complete framework schema. Back up existing data before upgrades.

## Command registration reference

Quoted names are fixed commands. Configuration expressions and variables resolve at runtime; review their defaults, activation conditions and permissions above or in source. This table does not grant permission to administrative tools.

| Registration expression | Side | Source |
|---|---|---|
| `'blippool'` | Client | [client/client_hud_blips.lua:197](client/client_hud_blips.lua#L197) |
| `'boost'` | Server | [server/server_api_commands.lua:3505](server/server_api_commands.lua#L3505) |
| `'cash'` | Server | [server/server_api_commands.lua:3452](server/server_api_commands.lua#L3452) |
| `'challenges'` | Server | [server/server_core_permissions.lua:268](server/server_core_permissions.lua#L268) |
| `'corehud'` | Client | [client/client_hud_blips.lua:1191](client/client_hud_blips.lua#L1191) |
| `'crosshair'` | Client | [client/client_hud_blips.lua:1329](client/client_hud_blips.lua#L1329) |
| `'daily'` | Server | [server/server_core_permissions.lua:294](server/server_core_permissions.lua#L294) |
| `'fixmouse'` | Client | [client/client_world_interactions.lua:957](client/client_world_interactions.lua#L957) |
| `'fixwheel'` | Client | [client/client_world_interactions.lua:952](client/client_world_interactions.lua#L952) |
| `'gold'` | Server | [server/server_api_commands.lua:3441](server/server_api_commands.lua#L3441) |
| `'hudgate'` | Client | [client/client_hud_blips.lua:713](client/client_hud_blips.lua#L713) |
| `'hudshow'` | Client | [client/client_hud_blips.lua:748](client/client_hud_blips.lua#L748) |
| `'jrs_crosshair'` | Client | [client/client_hud_blips.lua:1326](client/client_hud_blips.lua#L1326) |
| `'jrs_wheel_additem'` | Client | [client/client_world_interactions.lua:1024](client/client_world_interactions.lua#L1024) |
| `'jrs_wheel_removeitem'` | Client | [client/client_world_interactions.lua:1039](client/client_world_interactions.lua#L1039) |
| `'jrswildlife'` | Client | [client/client_world_interactions.lua:1968](client/client_world_interactions.lua#L1968) |
| `'myboost'` | Server | [server/server_api_commands.lua:3504](server/server_api_commands.lua#L3504) |
| `'paddiag'` | Client | [client/client_gameplay_progression.lua:976](client/client_gameplay_progression.lua#L976) |
| `'showhud'` | Client | [client/client_hud_blips.lua:749](client/client_hud_blips.lua#L749) |
| `'testlevelhud'` | Client | [client/client_menu_map_progress.lua:1696](client/client_menu_map_progress.lua#L1696) |
| `'wheeldiag'` | Client | [client/client_world_interactions.lua:993](client/client_world_interactions.lua#L993) |
| `(Config.HudEditor and Config.HudEditor.command) or 'editcorehud'` | Client | [client/client_hud_blips.lua:1022](client/client_hud_blips.lua#L1022) |
| `cfg.ToggleCommand` | Client | [client/client_session_world.lua:487](client/client_session_world.lua#L487) |
| `cmd` | Client | [client/client_interface_services.lua:169](client/client_interface_services.lua#L169) |
| `commands.debug or 'jrsperfdebug'` | Server | [server/server_session_services.lua:427](server/server_session_services.lua#L427) |
| `commands.mode or 'jrsperfmode'` | Server | [server/server_session_services.lua:443](server/server_session_services.lua#L443) |
| `commands.status or 'jrsperf'` | Server | [server/server_session_services.lua:413](server/server_session_services.lua#L413) |
| `Config.Commands.addlevel or 'addlevel'` | Server | [server/server_api_commands.lua:3245](server/server_api_commands.lua#L3245) |
| `Config.Commands.addwhitelist` | Server | [server/server_api_commands.lua:2595](server/server_api_commands.lua#L2595) |
| `Config.Commands.addxp` | Server | [server/server_api_commands.lua:3141](server/server_api_commands.lua#L3141) |
| `Config.Commands.checkwhitelist` | Server | [server/server_api_commands.lua:2638](server/server_api_commands.lua#L2638) |
| `Config.Commands.delchar` | Server | [server/server_api_commands.lua:2748](server/server_api_commands.lua#L2748) |
| `Config.Commands.doublexp` | Server | [server/server_api_commands.lua:3314](server/server_api_commands.lua#L3314) |
| `Config.Commands.getplayers` | Server | [server/server_api_commands.lua:2830](server/server_api_commands.lua#L2830) |
| `Config.Commands.giveitem` | Server | [server/server_api_commands.lua:2856](server/server_api_commands.lua#L2856) |
| `Config.Commands.givemoney` | Server | [server/server_api_commands.lua:2981](server/server_api_commands.lua#L2981) |
| `Config.Commands.giveweapon` | Server | [server/server_api_commands.lua:2901](server/server_api_commands.lua#L2901) |
| `Config.Commands.listPlayers` | Server | [server/server_api_commands.lua:2842](server/server_api_commands.lua#L2842) |
| `Config.Commands.removewhitelist` | Server | [server/server_api_commands.lua:2617](server/server_api_commands.lua#L2617) |
| `Config.Commands.removexp` | Server | [server/server_api_commands.lua:3145](server/server_api_commands.lua#L3145) |
| `Config.Commands.revive` | Server | [server/server_api_commands.lua:3021](server/server_api_commands.lua#L3021) |
| `Config.Commands.setchar` | Server | [server/server_api_commands.lua:2704](server/server_api_commands.lua#L2704) |
| `Config.Commands.setgroup` | Server | [server/server_api_commands.lua:2805](server/server_api_commands.lua#L2805) |
| `Config.Commands.setjob` | Server | [server/server_api_commands.lua:2659](server/server_api_commands.lua#L2659) |
| `Config.Commands.setlang` | Server | [server/server_session_services.lua:1100](server/server_session_services.lua#L1100) |
| `Config.Commands.setlevel or 'setlevel'` | Server | [server/server_api_commands.lua:3197](server/server_api_commands.lua#L3197) |
| `Config.Commands.setxp` | Server | [server/server_api_commands.lua:3149](server/server_api_commands.lua#L3149) |
| `Config.Commands.tpm` | Server | [server/server_api_commands.lua:3389](server/server_api_commands.lua#L3389) |
| `Config.Waypoint3D.commands.toggle` | Client | [client/client_world_interactions.lua:1154](client/client_world_interactions.lua#L1154) |
| `langCmdName` | Server | [server/server_session_services.lua:1059](server/server_session_services.lua#L1059) |
| `primaryCmd` | Client | [client/client_hud_blips.lua:1323](client/client_hud_blips.lua#L1323) |
| `pvpCommand` | Client | [client/client_gameplay_progression.lua:573](client/client_gameplay_progression.lua#L573) |
| `tostring((Config.LevelPerks and Config.LevelPerks.Command) or 'perks')` | Server | [server/server_progression_rewards.lua:1395](server/server_progression_rewards.lua#L1395) |

## Bundled export reference

Names are case-sensitive. The side indicates where to call the export. `...` indicates an alias/wrapper whose contract must be checked in source. Player `source` is distinct from a character ID. Library exports are not unrestricted public client events.

| Export | Side | Source parameters | Definition |
|---|---|---|---|
| `AcquireUI` | Client | `owner, options` | [client/client_interface_services.lua:129](client/client_interface_services.lua#L129) |
| `AcquireUI` | Client | `...` | [client/client_api_events.lua:598](client/client_api_events.lua#L598) |
| `AddDirtyMoney` | Server | `...` | [server/server_api_commands.lua:1659](server/server_api_commands.lua#L1659) |
| `AddGold` | Server | `...` | [server/server_api_commands.lua:1649](server/server_api_commands.lua#L1649) |
| `AddGoldNuggets` | Server | `playerSource, count` | [server/server_api_commands.lua:1651](server/server_api_commands.lua#L1651) |
| `AddJob` | Server | `source, job, grade, label` | [server/server_characters_hud.lua:1160](server/server_characters_hud.lua#L1160) |
| `AddJobXP` | Server | `source, job, amount, reason` | [server/server_jobs_economy.lua:261](server/server_jobs_economy.lua#L261) |
| `addLevel` | Server | `playerSource, levelDelta, reason, callback` | [server/server_progression_rewards.lua:1124](server/server_progression_rewards.lua#L1124) |
| `AddLevel` | Server | `playerSource, levelDelta, reason, callback` | [server/server_progression_rewards.lua:1121](server/server_progression_rewards.lua#L1121) |
| `AddMetadata` | Server | `source, key, amount` | [server/server_characters_hud.lua:1157](server/server_characters_hud.lua#L1157) |
| `AddMoney` | Server | `...` | [server/server_api_commands.lua:1647](server/server_api_commands.lua#L1647) |
| `AddSkillXP` | Server | `source, skillName, amount` | [server/server_characters_hud.lua:1169](server/server_characters_hud.lua#L1169) |
| `AddXP` | Server | `playerSource, amount, reason, callback` | [server/server_progression_rewards.lua:1055](server/server_progression_rewards.lua#L1055) |
| `addXp` | Server | `playerSource, amount, reason, callback` | [server/server_progression_rewards.lua:1061](server/server_progression_rewards.lua#L1061) |
| `addXP` | Server | `playerSource, amount, reason, callback` | [server/server_progression_rewards.lua:1058](server/server_progression_rewards.lua#L1058) |
| `ApplyBankFeeRate` | Server | `src, rate` | [server/server_progression_rewards.lua:1525](server/server_progression_rewards.lua#L1525) |
| `ApplyDoctorFeeRate` | Server | `src, rate` | [server/server_progression_rewards.lua:1527](server/server_progression_rewards.lua#L1527) |
| `ApplyGameplaySettings` | Client | `…` | [client/client_gameplay_progression.lua:823](client/client_gameplay_progression.lua#L823) |
| `ApplyJobPayBonus` | Server | `playerSource, jobKey, amount` | [server/server_progression_rewards.lua:1712](server/server_progression_rewards.lua#L1712) |
| `ApplyRewardBonus` | Server | `src, amount` | [server/server_progression_rewards.lua:1526](server/server_progression_rewards.lua#L1526) |
| `ApplySellBonus` | Server | `src, amount` | [server/server_progression_rewards.lua:1523](server/server_progression_rewards.lua#L1523) |
| `ApplyShopDiscount` | Server | `src, amount` | [server/server_progression_rewards.lua:1522](server/server_progression_rewards.lua#L1522) |
| `ApplyStableFeeRate` | Server | `src, rate` | [server/server_progression_rewards.lua:1528](server/server_progression_rewards.lua#L1528) |
| `ApplyTax` | Server | `playerSource, categoryName, baseAmount, context` | [server/server_jobs_economy.lua:701](server/server_jobs_economy.lua#L701) |
| `ApplyTaxReduction` | Server | `src, tax` | [server/server_progression_rewards.lua:1524](server/server_progression_rewards.lua#L1524) |
| `ApplyTravelDiscount` | Server | `src, amount` | [server/server_progression_rewards.lua:1529](server/server_progression_rewards.lua#L1529) |
| `ApplyXPBoost` | Server | `amount, reason, playerSource` | [server/server_progression_rewards.lua:338](server/server_progression_rewards.lua#L338) |
| `CalculateTax` | Server | `categoryName, baseAmount, context` | [server/server_jobs_economy.lua:700](server/server_jobs_economy.lua#L700) |
| `CanAssignCharacterJob` | Server | `charId, job` | [server/server_core_permissions.lua:59](server/server_core_permissions.lua#L59) |
| `CancelProgressBar` | Client | `…` | [client/client_api_events.lua:675](client/client_api_events.lua#L675) |
| `CanCreateBlip` | Client | `resName` | [client/client_hud_blips.lua:113](client/client_hud_blips.lua#L113) |
| `CanCreateCharacter` | Server | `source` | [server/server_characters_hud.lua:1152](server/server_characters_hud.lua#L1152) |
| `CanUseCommand` | Server | `playerSource, commandKey` | [server/server_api_commands.lua:1739](server/server_api_commands.lua#L1739) |
| `ClearNotifications` | Client | `…` | [client/client_api_events.lua:662](client/client_api_events.lua#L662) |
| `CloseAllMenus` | Client | `...` | [client/client_api_events.lua:616](client/client_api_events.lua#L616) |
| `CloseInput` | Client | `...` | [client/client_api_events.lua:618](client/client_api_events.lua#L618) |
| `CloseMenu` | Client | `...` | [client/client_api_events.lua:615](client/client_api_events.lua#L615) |
| `ConfirmAwait` | Client | `...` | [client/client_api_events.lua:611](client/client_api_events.lua#L611) |
| `CreateSafeBlip` | Client | `style, x, y, z, sprite, scale, name, color` | [client/client_hud_blips.lua:116](client/client_hud_blips.lua#L116) |
| `DisplayLeftNotification` | Client | `title, subtext, icon, duration` | [client/client_api_events.lua:624](client/client_api_events.lua#L624) |
| `DisplayLocationNotification` | Client | `text, location, duration` | [client/client_api_events.lua:636](client/client_api_events.lua#L636) |
| `DisplayNotification` | Client | `text, duration` | [client/client_api_events.lua:630](client/client_api_events.lua#L630) |
| `DisplayProgressBar` | Client | `time, description, cb, shouldCancel, options` | [client/client_api_events.lua:671](client/client_api_events.lua#L671) |
| `EnsureSafeGround` | Client | `x, y, z, timeoutMs, entity, opts` | [client/client_session_world.lua:3863](client/client_session_world.lua#L3863) |
| `FindCharactersByName` | Server | `firstname, lastname` | [server/server_characters_hud.lua:1149](server/server_characters_hud.lua#L1149) |
| `GetAllJobLevels` | Server | `source` | [server/server_jobs_economy.lua:283](server/server_jobs_economy.lua#L283) |
| `GetAnimalBiome` | Client | `coords` | [client/client_world_interactions.lua:1934](client/client_world_interactions.lua#L1934) |
| `GetAnswer` | Client | `...` | [client/client_api_events.lua:608](client/client_api_events.lua#L608) |
| `GetAppearance` | Server | `sourceOrCharId` | [server/server_characters_hud.lua:1170](server/server_characters_hud.lua#L1170) |
| `GetAppearanceForSource` | Server | `source` | [server/server_characters_hud.lua:1171](server/server_characters_hud.lua#L1171) |
| `GetBalance` | Server | `...` | [server/server_api_commands.lua:1661](server/server_api_commands.lua#L1661) |
| `GetBlipPoolStats` | Client | `…` | [client/client_hud_blips.lua:117](client/client_hud_blips.lua#L117) |
| `GetCarryCapacity` | Server | `src` | [server/server_progression_rewards.lua:1514](server/server_progression_rewards.lua#L1514) |
| `GetCharacter` | Server | `playerSource` | [server/server_characters_hud.lua:312](server/server_characters_hud.lua#L312) |
| `GetCharacterById` | Server | `characterId` | [server/server_characters_hud.lua:1147](server/server_characters_hud.lua#L1147) |
| `GetCharacterCount` | Server | `source` | [server/server_characters_hud.lua:1150](server/server_characters_hud.lua#L1150) |
| `GetCharacterData` | Server | `...` | [server/server_api_commands.lua:1683](server/server_api_commands.lua#L1683) |
| `GetCharacterName` | Server | `...` | [server/server_api_commands.lua:1684](server/server_api_commands.lua#L1684) |
| `GetCharactersByIdentifier` | Server | `identifier` | [server/server_characters_hud.lua:1148](server/server_characters_hud.lua#L1148) |
| `GetCharacterState` | Server | `playerSource` | [server/server_characters_hud.lua:348](server/server_characters_hud.lua#L348) |
| `GetCharacterStateLocal` | Client | `…` | [client/client_gameplay_progression.lua:419](client/client_gameplay_progression.lua#L419) |
| `getCoreApi` | Client | `…` | [client/client_api_events.lua:563](client/client_api_events.lua#L563) |
| `getCoreApi` | Server | `…` | [server/server_api_commands.lua:1643](server/server_api_commands.lua#L1643) |
| `GetCoreObject` | Client | `…` | [client/client_api_events.lua:564](client/client_api_events.lua#L564) |
| `GetCoreObject` | Server | `…` | [server/server_api_commands.lua:1644](server/server_api_commands.lua#L1644) |
| `GetDailyChallenges` | Server | `…` | [server/server_core_permissions.lua:302](server/server_core_permissions.lua#L302) |
| `GetDefaultJobCoreShare` | Server | `…` | [server/server_jobs_economy.lua:293](server/server_jobs_economy.lua#L293) |
| `GetDoubleXPState` | Server | `…` | [server/server_progression_rewards.lua:328](server/server_progression_rewards.lua#L328) |
| `GetDutyPlayers` | Server | `job` | [server/server_characters_hud.lua:1165](server/server_characters_hud.lua#L1165) |
| `GetEffectiveJobCoreShare` | Server | `job` | [server/server_jobs_economy.lua:292](server/server_jobs_economy.lua#L292) |
| `GetGradualPayRate` | Server | `level` | [server/server_progression_rewards.lua:1621](server/server_progression_rewards.lua#L1621) |
| `GetGroup` | Server | `playerSource` | [server/server_api_commands.lua:1733](server/server_api_commands.lua#L1733) |
| `GetHealthState` | Server | `sourceOrCharId` | [server/server_characters_hud.lua:1179](server/server_characters_hud.lua#L1179) |
| `GetHealthStateForSource` | Server | `source` | [server/server_characters_hud.lua:1180](server/server_characters_hud.lua#L1180) |
| `GetInput` | Client | `...` | [client/client_api_events.lua:607](client/client_api_events.lua#L607) |
| `GetInputDevice` | Client | `…` | [client/client_gameplay_progression.lua:970](client/client_gameplay_progression.lua#L970) |
| `GetJobCoreShareOverrides` | Server | `…` | [server/server_jobs_economy.lua:291](server/server_jobs_economy.lua#L291) |
| `GetJobLevel` | Server | `source, job` | [server/server_jobs_economy.lua:271](server/server_jobs_economy.lua#L271) |
| `GetJobLevelData` | Server | `source, job` | [server/server_jobs_economy.lua:277](server/server_jobs_economy.lua#L277) |
| `GetJobPerks` | Server | `jobKey, level` | [server/server_progression_rewards.lua:1711](server/server_progression_rewards.lua#L1711) |
| `GetJobPerksOverview` | Server | `jobKey, level` | [server/server_progression_rewards.lua:1710](server/server_progression_rewards.lua#L1710) |
| `GetJobs` | Server | `source` | [server/server_characters_hud.lua:1159](server/server_characters_hud.lua#L1159) |
| `GetJobXP` | Server | `source, job` | [server/server_jobs_economy.lua:265](server/server_jobs_economy.lua#L265) |
| `GetLanguage` | Client | `…` | [client/client_session_world.lua:531](client/client_session_world.lua#L531) |
| `GetLastHeartbeatAge` | Server | `source` | [server/server_connections_security.lua:190](server/server_connections_security.lua#L190) |
| `GetLastKnownJobLevel` | Client | `job` | [client/client_gameplay_progression.lua:166](client/client_gameplay_progression.lua#L166) |
| `getLevel` | Client | `…` | [client/client_api_events.lua:576](client/client_api_events.lua#L576) |
| `GetLevel` | Client | `…` | [client/client_api_events.lua:565](client/client_api_events.lua#L565) |
| `GetLevel` | Server | `playerSource` | [server/server_progression_rewards.lua:1097](server/server_progression_rewards.lua#L1097) |
| `getLevel` | Server | `playerSource` | [server/server_progression_rewards.lua:1105](server/server_progression_rewards.lua#L1105) |
| `getLevelData` | Server | `totalXp` | [server/server_progression_rewards.lua:1138](server/server_progression_rewards.lua#L1138) |
| `GetLevelData` | Server | `totalXp` | [server/server_progression_rewards.lua:1135](server/server_progression_rewards.lua#L1135) |
| `GetLevelPerks` | Server | `src` | [server/server_progression_rewards.lua:1508](server/server_progression_rewards.lua#L1508) |
| `GetLevelPerksOverview` | Server | `src` | [server/server_progression_rewards.lua:1509](server/server_progression_rewards.lua#L1509) |
| `GetMaxCharacters` | Server | `source` | [server/server_characters_hud.lua:1151](server/server_characters_hud.lua#L1151) |
| `GetMenu` | Client | `...` | [client/client_api_events.lua:613](client/client_api_events.lua#L613) |
| `GetMetadata` | Server | `source, key, default` | [server/server_characters_hud.lua:1155](server/server_characters_hud.lua#L1155) |
| `GetMiniMapMode` | Client | `…` | [client/client_menu_map_progress.lua:865](client/client_menu_map_progress.lua#L865) |
| `GetMode` | Client | `…` | [client/client_world_interactions.lua:2295](client/client_world_interactions.lua#L2295) |
| `GetMode` | Server | `…` | [server/server_session_services.lua:488](server/server_session_services.lua#L488) |
| `GetNearbyPlayerCount` | Client | `…` | [client/client_world_interactions.lua:2281](client/client_world_interactions.lua#L2281) |
| `GetOfflineCharacter` | Server | `characterId` | [server/server_characters_hud.lua:1146](server/server_characters_hud.lua#L1146) |
| `GetOpenUI` | Client | `...` | [client/client_api_events.lua:601](client/client_api_events.lua#L601) |
| `GetOpenUI` | Client | `…` | [client/client_interface_services.lua:138](client/client_interface_services.lua#L138) |
| `GetPadGuardPolicy` | Client | `…` | [client/client_gameplay_progression.lua:971](client/client_gameplay_progression.lua#L971) |
| `GetPerformanceMode` | Client | `…` | [client/client_world_interactions.lua:2277](client/client_world_interactions.lua#L2277) |
| `GetPerformanceMode` | Server | `…` | [server/server_session_services.lua:480](server/server_session_services.lua#L480) |
| `GetPersonalXPMultiplier` | Server | `playerSource` | [server/server_progression_rewards.lua:669](server/server_progression_rewards.lua#L669) |
| `GetPersonalXPState` | Server | `playerSource` | [server/server_progression_rewards.lua:672](server/server_progression_rewards.lua#L672) |
| `GetPlayerIdentity` | Server | `playerSource` | [server/server_api_commands.lua:1637](server/server_api_commands.lua#L1637) |
| `GetPlayerInteractionsConfig` | Client | `…` | [client/client_api_events.lua:667](client/client_api_events.lua#L667) |
| `GetPlayerInteractionsConfig` | Server | `…` | [server/server_api_commands.lua:1764](server/server_api_commands.lua#L1764) |
| `GetPlayerLanguage` | Server | `playerSource` | [server/server_session_services.lua:1030](server/server_session_services.lua#L1030) |
| `GetPlayerObject` | Server | `source` | [server/server_characters_hud.lua:1145](server/server_characters_hud.lua#L1145) |
| `GetPvpState` | Client | `…` | [client/client_gameplay_progression.lua:835](client/client_gameplay_progression.lua#L835) |
| `GetResourceVersion` | Server | `resourceName` | [server/server_api_commands.lua:147](server/server_api_commands.lua#L147) |
| `GetResourceVersions` | Server | `…` | [server/server_api_commands.lua:143](server/server_api_commands.lua#L143) |
| `GetRestartStatus` | Server | `…` | [server/server_connections_security.lua:117](server/server_connections_security.lua#L117) |
| `GetSkill` | Server | `source, skillName` | [server/server_characters_hud.lua:1166](server/server_characters_hud.lua#L1166) |
| `GetSkills` | Server | `source` | [server/server_characters_hud.lua:1167](server/server_characters_hud.lua#L1167) |
| `GetStaminaDrainReduction` | Server | `src` | [server/server_progression_rewards.lua:1530](server/server_progression_rewards.lua#L1530) |
| `GetSupportedLanguages` | Client | `…` | [client/client_session_world.lua:545](client/client_session_world.lua#L545) |
| `GetSupportedLanguages` | Server | `…` | [server/server_session_services.lua:1040](server/server_session_services.lua#L1040) |
| `GetTaxDebt` | Server | `charIdentifier` | [server/server_jobs_economy.lua:702](server/server_jobs_economy.lua#L702) |
| `GetTotalXpForLevel` | Server | `level` | [server/server_progression_rewards.lua:1142](server/server_progression_rewards.lua#L1142) |
| `getTotalXpForLevel` | Server | `level` | [server/server_progression_rewards.lua:1145](server/server_progression_rewards.lua#L1145) |
| `GetUser` | Server | `playerSource` | [server/server_core_permissions.lua:1115](server/server_core_permissions.lua#L1115) |
| `getUser` | Server | `playerSource` | [server/server_core_permissions.lua:1119](server/server_core_permissions.lua#L1119) |
| `GetUtilities` | Client | `…` | [client/client_hud_blips.lua:1659](client/client_hud_blips.lua#L1659) |
| `GetWeaponSlots` | Server | `src` | [server/server_progression_rewards.lua:1518](server/server_progression_rewards.lua#L1518) |
| `getXp` | Server | `playerSource` | [server/server_progression_rewards.lua:1091](server/server_progression_rewards.lua#L1091) |
| `GetXP` | Server | `playerSource` | [server/server_progression_rewards.lua:1085](server/server_progression_rewards.lua#L1085) |
| `getXP` | Server | `playerSource` | [server/server_progression_rewards.lua:1088](server/server_progression_rewards.lua#L1088) |
| `GetXPMultiplier` | Server | `…` | [server/server_progression_rewards.lua:332](server/server_progression_rewards.lua#L332) |
| `GrantPersonalXP` | Server | `playerSource, multiplier, minutes` | [server/server_progression_rewards.lua:675](server/server_progression_rewards.lua#L675) |
| `HasChosenLanguage` | Client | `…` | [client/client_session_world.lua:537](client/client_session_world.lua#L537) |
| `HasChosenLanguage` | Server | `playerSource` | [server/server_session_services.lua:1046](server/server_session_services.lua#L1046) |
| `HideFeedNow` | Client | `…` | [client/client_session_world.lua:470](client/client_session_world.lua#L470) |
| `HideNow` | Client | `…` | [client/client_session_world.lua:481](client/client_session_world.lua#L481) |
| `InputAwait` | Client | `...` | [client/client_api_events.lua:610](client/client_api_events.lua#L610) |
| `InventoryAddItem` | Server | `...` | [server/server_api_commands.lua:1685](server/server_api_commands.lua#L1685) |
| `InventoryCanCarryItem` | Server | `...` | [server/server_api_commands.lua:1689](server/server_api_commands.lua#L1689) |
| `InventoryGet` | Server | `...` | [server/server_api_commands.lua:1690](server/server_api_commands.lua#L1690) |
| `InventoryGetItemById` | Server | `...` | [server/server_api_commands.lua:1691](server/server_api_commands.lua#L1691) |
| `InventoryGetItemCount` | Server | `...` | [server/server_api_commands.lua:1688](server/server_api_commands.lua#L1688) |
| `InventoryRemoveItem` | Server | `...` | [server/server_api_commands.lua:1686](server/server_api_commands.lua#L1686) |
| `InventoryRemoveItemById` | Server | `...` | [server/server_api_commands.lua:1687](server/server_api_commands.lua#L1687) |
| `IsAdmin` | Server | `playerSource` | [server/server_api_commands.lua:1750](server/server_api_commands.lua#L1750) |
| `IsAnimalNativeAt` | Client | `model, coords` | [client/client_world_interactions.lua:1940](client/client_world_interactions.lua#L1940) |
| `IsAnyMenuOpen` | Client | `...` | [client/client_api_events.lua:617](client/client_api_events.lua#L617) |
| `IsCharacterReady` | Client | `…` | [client/client_gameplay_progression.lua:392](client/client_gameplay_progression.lua#L392) |
| `IsCharacterReady` | Server | `playerSource` | [server/server_characters_hud.lua:316](server/server_characters_hud.lua#L316) |
| `IsConnectionStale` | Server | `source` | [server/server_connections_security.lua:186](server/server_connections_security.lua#L186) |
| `IsCoreOwner` | Server | `source` | [server/server_core_permissions.lua:363](server/server_core_permissions.lua#L363) |
| `IsCoreOwnerIdentifier` | Server | `identifier` | [server/server_core_permissions.lua:364](server/server_core_permissions.lua#L364) |
| `IsCoreOwnerSource` | Server | `source` | [server/server_core_permissions.lua:362](server/server_core_permissions.lua#L362) |
| `IsEnabled` | Client | `…` | [client/client_session_world.lua:475](client/client_session_world.lua#L475) |
| `IsEntityProtected` | Client | `entity` | [client/client_world_interactions.lua:2285](client/client_world_interactions.lua#L2285) |
| `IsFeedBlocked` | Client | `…` | [client/client_session_world.lua:464](client/client_session_world.lua#L464) |
| `isHudBlocked` | Client | `…` | [client/client_hud_blips.lua:662](client/client_hud_blips.lua#L662) |
| `IsIdentityReady` | Server | `playerSource` | [server/server_characters_hud.lua:323](server/server_characters_hud.lua#L323) |
| `IsInCombat` | Client | `…` | [client/client_gameplay_progression.lua:838](client/client_gameplay_progression.lua#L838) |
| `IsInputOpen` | Client | `...` | [client/client_api_events.lua:612](client/client_api_events.lua#L612) |
| `IsInventoryReady` | Server | `...` | [server/server_api_commands.lua:1692](server/server_api_commands.lua#L1692) |
| `IsLanguageRTL` | Client | `…` | [client/client_session_world.lua:541](client/client_session_world.lua#L541) |
| `IsPlayerPvpEnabled` | Server | `playerSource` | [server/server_api_commands.lua:1771](server/server_api_commands.lua#L1771) |
| `IsPlayerTied` | Client | `…` | [shared/restraint_guard.lua:224](shared/restraint_guard.lua#L224) |
| `IsPvpEnabled` | Client | `…` | [client/client_gameplay_progression.lua:832](client/client_gameplay_progression.lua#L832) |
| `IsRadarSuppressed` | Client | `…` | [client/client_menu_map_progress.lua:870](client/client_menu_map_progress.lua#L870) |
| `IsUIBusy` | Client | `...` | [client/client_api_events.lua:600](client/client_api_events.lua#L600) |
| `IsUIBusy` | Client | `owner` | [client/client_interface_services.lua:135](client/client_interface_services.lua#L135) |
| `IsUsingGamepad` | Client | `…` | [client/client_gameplay_progression.lua:969](client/client_gameplay_progression.lua#L969) |
| `LogEconomyEvent` | Server | `charIdentifier, actionType, amount, currencyType, metadata` | [server/server_jobs_economy.lua:502](server/server_jobs_economy.lua#L502) |
| `MarkCharacterAsExisting` | Server | `charId` | [server/server_jobs_economy.lua:854](server/server_jobs_economy.lua#L854) |
| `MarkCharacterAsNew` | Server | `charId` | [server/server_jobs_economy.lua:848](server/server_jobs_economy.lua#L848) |
| `Notify` | Client | `...` | [client/client_api_events.lua:604](client/client_api_events.lua#L604) |
| `Notify` | Server | `...` | [server/server_api_commands.lua:1680](server/server_api_commands.lua#L1680) |
| `NotifyAdvanced` | Client | `...` | [client/client_api_events.lua:587](client/client_api_events.lua#L587) |
| `NotifyAdvanced` | Server | `...` | [server/server_api_commands.lua:1670](server/server_api_commands.lua#L1670) |
| `NotifyBasicTop` | Client | `...` | [client/client_api_events.lua:588](client/client_api_events.lua#L588) |
| `NotifyBasicTop` | Server | `...` | [server/server_api_commands.lua:1671](server/server_api_commands.lua#L1671) |
| `NotifyBottomRight` | Client | `...` | [client/client_api_events.lua:590](client/client_api_events.lua#L590) |
| `NotifyBottomRight` | Server | `...` | [server/server_api_commands.lua:1673](server/server_api_commands.lua#L1673) |
| `NotifyCenter` | Client | `...` | [client/client_api_events.lua:589](client/client_api_events.lua#L589) |
| `NotifyCenter` | Server | `...` | [server/server_api_commands.lua:1672](server/server_api_commands.lua#L1672) |
| `NotifyDead` | Client | `...` | [client/client_api_events.lua:592](client/client_api_events.lua#L592) |
| `NotifyDead` | Server | `...` | [server/server_api_commands.lua:1675](server/server_api_commands.lua#L1675) |
| `NotifyFail` | Client | `...` | [client/client_api_events.lua:591](client/client_api_events.lua#L591) |
| `NotifyFail` | Server | `...` | [server/server_api_commands.lua:1674](server/server_api_commands.lua#L1674) |
| `NotifyLeft` | Client | `...` | [client/client_api_events.lua:582](client/client_api_events.lua#L582) |
| `NotifyLeft` | Server | `...` | [server/server_api_commands.lua:1665](server/server_api_commands.lua#L1665) |
| `NotifyLeftRank` | Client | `...` | [client/client_api_events.lua:595](client/client_api_events.lua#L595) |
| `NotifyLeftRank` | Server | `...` | [server/server_api_commands.lua:1678](server/server_api_commands.lua#L1678) |
| `NotifyObjective` | Client | `...` | [client/client_api_events.lua:585](client/client_api_events.lua#L585) |
| `NotifyObjective` | Server | `...` | [server/server_api_commands.lua:1668](server/server_api_commands.lua#L1668) |
| `NotifyPerkSaving` | Server | `src, kind, amount, currency` | [server/server_progression_rewards.lua:1531](server/server_progression_rewards.lua#L1531) |
| `NotifyRightTip` | Client | `...` | [client/client_api_events.lua:581](client/client_api_events.lua#L581) |
| `NotifyRightTip` | Server | `...` | [server/server_api_commands.lua:1664](server/server_api_commands.lua#L1664) |
| `NotifySimpleTop` | Client | `...` | [client/client_api_events.lua:586](client/client_api_events.lua#L586) |
| `NotifySimpleTop` | Server | `...` | [server/server_api_commands.lua:1669](server/server_api_commands.lua#L1669) |
| `NotifyTip` | Client | `...` | [client/client_api_events.lua:583](client/client_api_events.lua#L583) |
| `NotifyTip` | Server | `...` | [server/server_api_commands.lua:1666](server/server_api_commands.lua#L1666) |
| `NotifyTop` | Client | `...` | [client/client_api_events.lua:584](client/client_api_events.lua#L584) |
| `NotifyTop` | Server | `...` | [server/server_api_commands.lua:1667](server/server_api_commands.lua#L1667) |
| `NotifyUpdate` | Client | `...` | [client/client_api_events.lua:593](client/client_api_events.lua#L593) |
| `NotifyUpdate` | Server | `...` | [server/server_api_commands.lua:1676](server/server_api_commands.lua#L1676) |
| `NotifyWarning` | Client | `...` | [client/client_api_events.lua:594](client/client_api_events.lua#L594) |
| `NotifyWarning` | Server | `...` | [server/server_api_commands.lua:1677](server/server_api_commands.lua#L1677) |
| `NumberInput` | Client | `...` | [client/client_api_events.lua:609](client/client_api_events.lua#L609) |
| `OpenMenu` | Client | `...` | [client/client_api_events.lua:614](client/client_api_events.lua#L614) |
| `Progress` | Client | `action, finish` | [client/client_api_events.lua:679](client/client_api_events.lua#L679) |
| `ProgressDailyChallenge` | Server | `playerSource, jobKey, count` | [server/server_core_permissions.lua:298](server/server_core_permissions.lua#L298) |
| `RefreshAppearanceCache` | Server | `sourceOrCharId` | [server/server_characters_hud.lua:1173](server/server_characters_hud.lua#L1173) |
| `RefreshAppearanceForSource` | Server | `source` | [server/server_characters_hud.lua:1174](server/server_characters_hud.lua#L1174) |
| `RefreshGroup` | Server | `playerSource` | [server/server_api_commands.lua:1761](server/server_api_commands.lua#L1761) |
| `RefreshLevelPerks` | Server | `src` | [server/server_progression_rewards.lua:1510](server/server_progression_rewards.lua#L1510) |
| `RegisterBlip` | Client | `resName, handle` | [client/client_hud_blips.lua:114](client/client_hud_blips.lua#L114) |
| `RegisterCharacterDeleteHook` | Server | `name, callback` | [server/server_characters_hud.lua:1175](server/server_characters_hud.lua#L1175) |
| `RegisterCharacterStarterHook` | Server | `name, callback` | [server/server_characters_hud.lua:1176](server/server_characters_hud.lua#L1176) |
| `RegisterClientCallback` | Client | `name, callback` | [client/client_interface_services.lua:246](client/client_interface_services.lua#L246) |
| `RegisterServerCallback` | Server | `name, callback` | [server/server_core_permissions.lua:1680](server/server_core_permissions.lua#L1680) |
| `ReleaseUI` | Client | `...` | [client/client_api_events.lua:599](client/client_api_events.lua#L599) |
| `ReleaseUI` | Client | `owner, options` | [client/client_interface_services.lua:132](client/client_interface_services.lua#L132) |
| `RemoveCustomDestination` | Client | `…` | [client/client_world_interactions.lua:1244](client/client_world_interactions.lua#L1244) |
| `RemoveDirtyMoney` | Server | `...` | [server/server_api_commands.lua:1660](server/server_api_commands.lua#L1660) |
| `RemoveGold` | Server | `...` | [server/server_api_commands.lua:1650](server/server_api_commands.lua#L1650) |
| `RemoveJob` | Server | `source, job` | [server/server_characters_hud.lua:1161](server/server_characters_hud.lua#L1161) |
| `RemoveJobXP` | Server | `source, job, amount, reason` | [server/server_jobs_economy.lua:262](server/server_jobs_economy.lua#L262) |
| `RemoveLevel` | Server | `playerSource, levelDelta, reason, callback` | [server/server_progression_rewards.lua:1128](server/server_progression_rewards.lua#L1128) |
| `removeLevel` | Server | `playerSource, levelDelta, reason, callback` | [server/server_progression_rewards.lua:1131](server/server_progression_rewards.lua#L1131) |
| `RemoveMetadata` | Server | `source, key, amount` | [server/server_characters_hud.lua:1158](server/server_characters_hud.lua#L1158) |
| `RemoveMoney` | Server | `...` | [server/server_api_commands.lua:1648](server/server_api_commands.lua#L1648) |
| `RemoveXP` | Server | `playerSource, amount, reason, callback` | [server/server_progression_rewards.lua:1065](server/server_progression_rewards.lua#L1065) |
| `removeXp` | Server | `playerSource, amount, reason, callback` | [server/server_progression_rewards.lua:1071](server/server_progression_rewards.lua#L1071) |
| `removeXP` | Server | `playerSource, amount, reason, callback` | [server/server_progression_rewards.lua:1068](server/server_progression_rewards.lua#L1068) |
| `RunCharacterDeleteHooks` | Server | `characterId, identifier, phase` | [server/server_characters_hud.lua:1181](server/server_characters_hud.lua#L1181) |
| `RunStarterHooks` | Server | `source, characterId` | [server/server_characters_hud.lua:1182](server/server_characters_hud.lua#L1182) |
| `SaveAppearance` | Server | `sourceOrCharId, data` | [server/server_characters_hud.lua:1172](server/server_characters_hud.lua#L1172) |
| `SaveCharacter` | Server | `source` | [server/server_characters_hud.lua:1177](server/server_characters_hud.lua#L1177) |
| `SaveHealthState` | Server | `source, healthState` | [server/server_characters_hud.lua:1178](server/server_characters_hud.lua#L1178) |
| `SelectCharacterFromRow` | Server | `source, characterRow` | [server/server_core_permissions.lua:1029](server/server_core_permissions.lua#L1029) |
| `SetCharacterIdentity` | Server | `source, fields` | [server/server_characters_hud.lua:1154](server/server_characters_hud.lua#L1154) |
| `SetCustomDestination` | Client | `coords, name, color` | [client/client_world_interactions.lua:1243](client/client_world_interactions.lua#L1243) |
| `SetDuty` | Server | `source, state` | [server/server_characters_hud.lua:1163](server/server_characters_hud.lua#L1163) |
| `SetEnabled` | Client | `state` | [client/client_session_world.lua:479](client/client_session_world.lua#L479) |
| `SetEntityProtected` | Client | `entity, protected` | [client/client_world_interactions.lua:2292](client/client_world_interactions.lua#L2292) |
| `SetEntityProtected` | Server | `entity, protected` | [server/server_session_services.lua:485](server/server_session_services.lua#L485) |
| `SetFeedBlocked` | Client | `state` | [client/client_session_world.lua:468](client/client_session_world.lua#L468) |
| `SetGroundGuardPaused` | Client | `state` | [client/client_session_world.lua:3866](client/client_session_world.lua#L3866) |
| `SetGroup` | Server | `playerSource, group` | [server/server_api_commands.lua:1758](server/server_api_commands.lua#L1758) |
| `setHudBlocked` | Client | `state, name` | [client/client_hud_blips.lua:689](client/client_hud_blips.lua#L689) |
| `setHudBusy` | Client | `state, name, timeout` | [client/client_hud_blips.lua:657](client/client_hud_blips.lua#L657) |
| `setHudEditorOpen` | Client | `state` | [client/client_hud_blips.lua:679](client/client_hud_blips.lua#L679) |
| `SetJob` | Server | `playerSource, job, grade` | [server/server_api_commands.lua:1697](server/server_api_commands.lua#L1697) |
| `setJob` | Server | `playerSource, job, grade` | [server/server_api_commands.lua:1729](server/server_api_commands.lua#L1729) |
| `SetJobCoreShare` | Server | `job, share, callback` | [server/server_jobs_economy.lua:290](server/server_jobs_economy.lua#L290) |
| `SetJobXP` | Server | `source, job, amount, reason` | [server/server_jobs_economy.lua:263](server/server_jobs_economy.lua#L263) |
| `SetLanguage` | Client | `language` | [client/client_session_world.lua:551](client/client_session_world.lua#L551) |
| `SetLanguageAndReset` | Client | `language` | [client/client_session_world.lua:561](client/client_session_world.lua#L561) |
| `setLevel` | Server | `playerSource, level, reason, callback` | [server/server_progression_rewards.lua:1117](server/server_progression_rewards.lua#L1117) |
| `SetLevel` | Server | `playerSource, level, reason, callback` | [server/server_progression_rewards.lua:1114](server/server_progression_rewards.lua#L1114) |
| `SetMaxCharacters` | Server | `source, count` | [server/server_characters_hud.lua:1153](server/server_characters_hud.lua#L1153) |
| `SetMenuOpen` | Client | `state, sourceName` | [client/client_api_events.lua:648](client/client_api_events.lua#L648) |
| `SetMetadata` | Server | `source, key, value` | [server/server_characters_hud.lua:1156](server/server_characters_hud.lua#L1156) |
| `SetMiniMapMode` | Client | `mode` | [client/client_menu_map_progress.lua:857](client/client_menu_map_progress.lua#L857) |
| `SetMode` | Server | `mode` | [server/server_session_services.lua:491](server/server_session_services.lua#L491) |
| `SetPerformanceMode` | Server | `mode` | [server/server_session_services.lua:484](server/server_session_services.lua#L484) |
| `SetPlayerLanguage` | Server | `playerSource, language` | [server/server_session_services.lua:1036](server/server_session_services.lua#L1036) |
| `SetPlayerPvp` | Server | `playerSource, state, silent` | [server/server_api_commands.lua:1779](server/server_api_commands.lua#L1779) |
| `SetPvp` | Client | `state, silent` | [client/client_gameplay_progression.lua:829](client/client_gameplay_progression.lua#L829) |
| `SetPVP` | Client | `state, silent` | [client/client_gameplay_progression.lua:826](client/client_gameplay_progression.lua#L826) |
| `SetRadarSuppressed` | Client | `state` | [client/client_menu_map_progress.lua:869](client/client_menu_map_progress.lua#L869) |
| `SetSkillXP` | Server | `source, skillName, xp` | [server/server_characters_hud.lua:1168](server/server_characters_hud.lua#L1168) |
| `SetToastCapture` | Client | `state` | [client/client_api_events.lua:657](client/client_api_events.lua#L657) |
| `SetXP` | Server | `playerSource, amount, reason, callback` | [server/server_progression_rewards.lua:1075](server/server_progression_rewards.lua#L1075) |
| `setXP` | Server | `playerSource, amount, reason, callback` | [server/server_progression_rewards.lua:1078](server/server_progression_rewards.lua#L1078) |
| `setXp` | Server | `playerSource, amount, reason, callback` | [server/server_progression_rewards.lua:1081](server/server_progression_rewards.lua#L1081) |
| `ShowAdvancedRightNotification` | Client | `text, dict, icon, textColor, duration` | [client/client_api_events.lua:642](client/client_api_events.lua#L642) |
| `ShowNotification` | Client | `...` | [client/client_api_events.lua:606](client/client_api_events.lua#L606) |
| `ShowNotification` | Server | `...` | [server/server_api_commands.lua:1682](server/server_api_commands.lua#L1682) |
| `StartDoubleXP` | Server | `multiplier, minutes, startedBy` | [server/server_progression_rewards.lua:342](server/server_progression_rewards.lua#L342) |
| `StopDoubleXP` | Server | `reason` | [server/server_progression_rewards.lua:346](server/server_progression_rewards.lua#L346) |
| `SwitchJob` | Server | `source, job` | [server/server_characters_hud.lua:1162](server/server_characters_hud.lua#L1162) |
| `Toast` | Client | `...` | [client/client_api_events.lua:605](client/client_api_events.lua#L605) |
| `Toast` | Server | `...` | [server/server_api_commands.lua:1681](server/server_api_commands.lua#L1681) |
| `ToggleDuty` | Server | `source` | [server/server_characters_hud.lua:1164](server/server_characters_hud.lua#L1164) |
| `TogglePlayerPvp` | Server | `playerSource` | [server/server_api_commands.lua:1786](server/server_api_commands.lua#L1786) |
| `TogglePVP` | Client | `…` | [client/client_gameplay_progression.lua:824](client/client_gameplay_progression.lua#L824) |
| `TogglePvp` | Client | `…` | [client/client_gameplay_progression.lua:825](client/client_gameplay_progression.lua#L825) |
| `TriggerClientCallback` | Server | `source, name, ...` | [server/server_core_permissions.lua:1682](server/server_core_permissions.lua#L1682) |
| `TriggerServerCallback` | Client | `name, ...` | [client/client_interface_services.lua:248](client/client_interface_services.lua#L248) |
| `UnregisterBlip` | Client | `handle` | [client/client_hud_blips.lua:115](client/client_hud_blips.lua#L115) |
| `UnregisterClientCallback` | Client | `name` | [client/client_interface_services.lua:247](client/client_interface_services.lua#L247) |
| `UnregisterServerCallback` | Server | `name` | [server/server_core_permissions.lua:1681](server/server_core_permissions.lua#L1681) |
| `WaitForCharacterReady` | Client | `timeoutMs` | [client/client_gameplay_progression.lua:396](client/client_gameplay_progression.lua#L396) |

## Execution files

The ordering in [fxmanifest.lua](fxmanifest.lua) is part of resource initialization. Preserve it during maintenance.

**Shared:**

```text
shared/arabic_catalog.lua
shared/callbacks.lua
shared/jrs_lang.lua
locales/*.lua
config/level_perks.lua
shared/level_math.lua
```

**Client:**

```text
shared/restraint_guard.lua
shared/pad_guard.lua
shared/mount_guard.lua
shared/jrs_lang_nui.lua
config/config.lua
client/client_interface_services.lua
client/client_menu_map_progress.lua
client/client_gameplay_progression.lua
client/client_hud_blips.lua
client/client_api_events.lua
client/client_world_interactions.lua
client/client_session_world.lua
```

**Server:**

```text
@oxmysql/lib/MySQL.lua
config/config.lua
server/server_core_permissions.lua
server/server_characters_hud.lua
server/server_progression_rewards.lua
server/server_jobs_economy.lua
server/server_api_commands.lua
server/server_connections_security.lua
server/server_session_services.lua
server/server_income_tax.lua
```

## Shared Arabic catalog

Translations extracted from implementation files have one canonical source: [jrs_core/translations/ar.js](translations/ar.js). Edit values inside its marked JSON section, keeping valid JSON. Lua reads the same file through `jrs_core/shared/arabic_catalog.lua`; NUI pages load it before their implementation scripts. Do not recreate per-resource catalog copies. Existing original locale files remain separate and unchanged.

NUI uses the documented [Cfx resource asset URL scheme](https://docs.fivem.net/docs/scripting-manual/nui-development/full-screen-nui/). Keep the core dependency and catalog loading order.

## Verification and maintenance

Lua and JavaScript syntax were checked during the repository review, accounting for Cfx backtick hashes. These are static checks; no live RedM session or database installation was performed. Run the resource-specific acceptance checks above in a development environment before production deployment.

Read the [resource index](../../../README.md) and [third-party notices](../../../THIRD_PARTY_NOTICES.md).

A [pre-existing distribution notice](NOTICE.original.txt) remains preserved and needs reconciliation with the package license by the rights holder before public source distribution. Branding changes do not replace licensing terms.
