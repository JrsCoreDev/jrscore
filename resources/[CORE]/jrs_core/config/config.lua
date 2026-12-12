-- JRS runtime configuration. Keep secrets in server convars.

-- Source section: config/feed.lua
do
-- Native award/feed suppression merged from jrs_feed.
Config = Config or {}

Config.Feed = {
    Enabled = true,
    HideAwardToasts = true,
    HideAppLinkToasts = true,
    HideFeedToast = true,
    HideFeedLhmToast = true,
    ClearOnChallengeEvents = true,
    KeepHidden = true,
    HideInterval = 0,
    DisableToastChannels = true,
    ToggleCommand = 'toggleawards',
}
end

-- Source section: config/config.lua
do
Config = Config or {}
Config.defaultlang = "en" -- Available: en, ar
-- Fallback only. Each player picks their own language on the character screen
-- and it is stored in users.language; this value is what a brand new account
-- starts on and what server-side console/log text uses.

Config.Onesync = true

Config.Info_print = false

-- Optional: require an issued jrs_idcard for new job assignments (including admins).
-- Unemployed remains available for firing/quitting. Existing jobs are not removed.
Config.JobIdentity = { Required = false } -- Enable after installing an ID-card issuing resource.
-- Character slots every player starts with. This is the default only: a slot
-- count granted to one player with /addchar is stored in users.chars_override
-- and is never touched by this value. On boot, every player WITHOUT such an
-- override is set back to this number, so lowering it applies to existing
-- accounts too, not just new ones. Max 5.
-- Keep this in step with Config.Creator.Slots.default in
-- [character]/jrs_character/config/config.lua, which reads this value.
Config.Char_Count = 1

Config.Eagle_Eye = true
Config.Whitelist = false           -- Enable whitelist checks
Config.WhitelistDiscord = false    -- Discord & Database whitelist check
Config.DiscordInvite = "https://discord.gg/juXXDnUfar"
Config.DiscordWhitelistRole = "1448366257379479674"

-- Connection requirements (kick player if condition not met)
Config.RequireSteam = true    -- Require Steam to be running
Config.RequireDiscord = true  -- Require a Discord identifier from Cfx/RedM

Config.MaxHealth = 10 -- 10 is max value, 0 is empty core for the players.
Config.MaxStamina = 10 -- 10 is max value, 0 is empty core for the players.

Config.StartMoney = 35.00 -- Starter Cash ($35.00)
Config.StartGold = 0.15   -- RDO Exact Starter Gold (0.15 Gold)
Config.StartDirtyMoney = 0 -- Starting illegal/dirty money balance for new characters

-- Currency types used by jrs_core
Config.CurrencyTypes = {
    Money = 0,
    Gold = 1,
    Rol = 2,
    DirtyMoney = 3,
}

-- Official Red Dead Online Starter Kit (Items & Arrows, No Firearm Ammo, No Lasso)
Config.StartItems = {
    Bread = 3,
    consumable_kidneybeans_can = 2,
    water = 3,
    consumable_coffee = 1,
    ammoarrownormal = 5,
}

-- Starter Weapon: ONLY Bow & Loaded Arrows (No firearms, no lasso)
Config.StartWeapons = {
    { name = "WEAPON_BOW", ammo = 5 },
}


-- Legacy static density fallback. Used only when Config.Performance.Enabled = false.
Config.Traffic = {
    enabled = true,
    pedFrequency = 0.05,      -- Humans only. Animals are controlled separately in config/animals.lua.
    trafficFrequency = 0.0,  -- Ambient/random/parked wagons.
}

-- Animals are intentionally separate from traffic/performance so hunting
-- population is not reduced when nearby-player performance levels change.
-- See config/animals.lua.

-- Adaptive human/vehicle density settings are in config/performance.lua.

-- Unlock map discoveries/landmarks for every player.
-- Set enabled = false to keep the normal game discovery behavior.
Config.MapDiscoveries = {
    enabled = true,
    disableOnResourceStop = true, -- Restore discoveries to disabled when jrs_core stops.
    debug = false,
}

-- minimap mode.
-- mode options: "small", "medium", "hidden"
Config.MiniMap = {
    enabled = true,
    -- "hidden": the native map is off; jrs_metabolism's map compass is the minimap.
    mode = "hidden",
    showOnMountOrVehicle = true, -- Always show radar/minimap when riding a horse or wagon/vehicle
    vehicleMode = "small",       -- Radar mode when on horse or in wagon ("small" or "medium")
    lockMode = true, -- Prevent players from opening the native radar-mode selector.
    applyDelay = 1500, -- Delay before applying the mode after the character becomes ready.
    restoreOnResourceStop = true, -- Show the radar again if jrs_core is stopped/restarted.
    debug = false,
}


Config.MapObject        = false -- If true, a map object will be attached to the players hand when opening the map.

Config.NegativeValueOnAccounts = false

-- Discord Rich Presence
Config.DiscordRichPresence = true                      -- Enable Discord Rich Presence through jrs_core.
Config.DiscordID = "1555011150608076851"              -- Application ID from the Discord Developer Portal.
Config.DiscordBigLogo = "logoname"                     -- Large image asset name uploaded to the Discord Developer Portal.
Config.DiscordPText = (JRS_AR.text_c15a64b233c2c01a)      -- Hover text for the large image.
Config.DiscordSmallLogo = "smallboy_name"              -- Small image asset name.
Config.DiscordSText = (JRS_AR.text_80e27f93b103bc13)       -- Hover text for the small image.
Config.DiscordShowNameAndId = true                     -- Show the player name and ID.
Config.DiscordButtons = {                              -- Discord buttons; at most two.
    { text = (JRS_AR.text_c5cabd31d1372d46), url = 'https://discord.gg/1red' },
    { text = (JRS_AR.text_20ddd269412276c6), url = 'https://cfx.re/join/8eeyxqv' }
}
Config.MaxPlayers = nil -- Set nil to read sv_maxclients from server.cfg automatically.

-- Currency display symbols
Config.CurrencyMoneySymbol = "$ "
Config.CurrencyGoldSymbol = "𝕲 "
Config.CurrencyDirtyMoneySymbol = "$ "
Config.CurrencyXpSymbol = "LV " -- HUD now displays the calculated level, not raw XP

-- HUD update settings
Config.HudUpdateInterval = 5000 -- ms between HUD data requests
Config.HudReadyDelay = 9000 -- legacy compatibility only; CharacterReady now controls HUD visibility

-- HUD debug prints (true = show prints in F8 console)
-- Keep this false in normal play: true makes the HUD spam the console every
-- Config.HudUpdateInterval with the money/job/level payload.
Config.HudDebug = false

-- Level / XP presentation copied from alfie_level UI only.
-- The XP system, database and commands still belong entirely to jrs_core.
Config.LevelHud = {
    enabled = true,
    peekControlHash = 0xAC4BD4F1, -- TAB: opens weapon wheel & peeks Level HUD on top left like RDO
    showOnPauseMenu = false, -- Only show on TAB
    pollIdleMs = 100,
    showLevelToast = false, -- Toast disabled so it only shows on TAB
    toastDurationMs = 4000,
    clearChatOnPeek = false,
    autoShowOnUpdate = false, -- Disabled: Level HUD only shows when TAB is pressed
    autoShowDurationMs = 4500,
}

-- Global timed XP multiplier. All global XP and per-script/job XP granted
-- through jrs_core AddXP/AddJobXP/events/API is multiplied while the event is
-- active. RemoveXP, RemoveJobXP, SetXP and SetJobXP are unchanged.
Config.DoubleXP = {
    enabled = true,
    tableName = "jrs_double_xp_state", -- created automatically
    maxMultiplier = 100.0,          -- hard ceiling for ANY boost (admin command, auto event, persisted state)
    maxTotalMultiplier = 100.0,     -- ceiling for boost x server-tag bonus stacked on one award
    maxSingleAward = 25000,       -- one non-admin XP award above this is clamped (runaway/duplicated reward guard)
    maxDurationMinutes = 10080,     -- 3 hours
    announceStart = true,
    announceEnd = true,

    -- Automatic weekly event: a fixed window on set days (see autoEvent below).
    -- Skipped if an admin event is already running.
    -- XP reasons (prefix match, case-insensitive) that are never multiplied.
    exemptReasonPrefixes = { 'admin', 'discord bot', 'gift bundle', 'starter_origin', 'battlepass:' },

    autoEvent = {
        enabled = true,
        everyDays = 2,          -- one window every N days (1-3): 2 = every other day, 3 = max gap
        anchorDate = '2026-10-23', -- a day that has a window; the cycle counts from it
        hour = 20,              -- server local time, start of the window
        minute = 0,
        durationMinutes = 30,   -- 30 minutes per window
        multiplier = 2,         -- double only, never triple
    },
}

-- Per-character XP boost sold in the pause-menu store (x2 / x3 ...). Applies to
-- that character only, on top of nothing: the higher of this and the global
-- event wins. Same exempt reasons as Config.DoubleXP.
Config.PersonalXP = {
    enabled = true,
    tableName = "jrs_personal_xp", -- created automatically
    maxMultiplier = 50.0,           -- hard ceiling for a personal boost (double / triple)
    maxTotalMinutes = 43200,       -- buying more time stacks up to this much remaining (14 days)
}

-- HUD element visibility toggles (master toggles from server)
Config.Hud = {
    enabled = true,      -- master toggle: true allows HUD & editor to work
    PlayerGold = true,   -- gold display
    PlayerMoney = true,  -- money display
    PlayerDirtyMoney = true, -- dirty / illegal money display
    id = true,           -- player ID
    job = true,          -- job/role
    xp = true,           -- LV row on the compact HUD
    town = true,         -- current town
    pvp = true,          -- PVP ON/OFF row
    doubleXpHud = false,  -- timed Double XP event banner
}

-- Default layout for the compact HUD's per-character layout table.
-- Elements start visible unless disabled here or hidden by the player.
-- The HUD editor saves each character's position, scale, color and visibility.
Config.HudDefaultLayout = {
    PlayerGold       = { x = 0.95, y = 0.05, scale = 1.0, visible = true },
    PlayerMoney      = { x = 0.95, y = 0.08, scale = 1.0, visible = true },
    PlayerDirtyMoney = { x = 0.95, y = 0.11, scale = 1.0, visible = true },
    id               = { x = 0.95, y = 0.14, scale = 1.0, visible = true },
    job              = { x = 0.95, y = 0.17, scale = 1.0, visible = true },
    xp               = { x = 0.95, y = 0.20, scale = 1.0, visible = true },
    town             = { x = 0.95, y = 0.23, scale = 1.0, visible = true },
    pvp              = { x = 0.95, y = 0.26, scale = 1.0, visible = true },
    doubleXpHud      = { x = 0.50, y = 0.02, scale = 1.0, visible = true },
}

-- Central HUD gate (client/hud_gate.lua).
-- When a script opens its UI, BOTH the jrs_core compact HUD and the
-- jrs_metabolism status HUD are hidden, and they come back when it is closed.
--
-- UI only, on purpose. Animations and scripted cameras are not detected: they
-- have no dependable "finished" signal, so one script leaving a ped animated
-- would hide the HUD permanently. Scripts whose UI takes no NUI focus report
-- it themselves with TriggerEvent('jrs_hud:busy', '<resource>', true/false).
Config.HudGate = {
    enabled = true,
    checkInterval = 100,   -- ms between detection passes
    releaseDelayMs = 250,  -- wait this long after the UI closes before showing the HUD again

    -- Safety net: a blocker that is never released expires by itself, so the
    -- HUD can never disappear permanently. Long enough that a real menu session
    -- is never cut short; scripts that watch a UI flag also refresh it while
    -- their UI stays open. /hudshow clears every blocker at once.
    maxBlockMs = 60000,

    autoHide = {
        OnDeath        = true, -- player dead / dying
        OnNuiFocus     = true, -- any script UI holding NUI focus
        OnStateBagMenu = true, -- common invOpen / menuOpen / uiOpen state-bag flags
        OnPauseMenu    = true,
        OnMap          = true,
        OnWeaponWheel  = true, -- TAB / weapon wheel hides metabolism only (never core/level HUD - see hud_gate.lua)
    },
}

-- Players can use /editcorehud to move, resize, show or hide compact HUD elements.
-- Position, size and visibility are stored per character in jrs_core_hud_layouts.
Config.HudEditor = {
    enabled = true,
    command = "editcorehud",
    visibilityCheckInterval = 150,

    -- Hand-off button at the bottom of the editor's General tab. Pressing it
    -- saves the layout, closes this editor and opens the OTHER HUD's editor,
    -- so the two can be arranged in one sitting instead of two commands.
    --
    -- Set enabled = false if jrs_metabolism is not on this server: the button
    -- then never appears at all. It is ALSO hidden automatically whenever that
    -- resource is missing or stopped, so a server without it can never end up
    -- showing a button that does nothing.
    link = {
        enabled  = false,
        resource = "jrs_metabolism",
        event    = "jrs_metabolism:hud:openEditor",
        label    = "Metabolism HUD",
        hint     = "Saves this layout, closes this editor and opens the metabolism HUD editor.",
    },
}

-- ============================================================================
-- JRS custom aiming reticle (crosshair).
-- ============================================================================
-- Integrated with core and the HUD editor (/editcorehud).
-- Enabled: master server-side crosshair switch (true / false).
-- EnableCommand: enable or disable the /jrs_crosshair shortcut.
-- Command: shortcut command name (default: "jrs_crosshair").
-- ============================================================================
Config.JrsCrosshair = {
    Enabled       = true,            -- Master switch for the complete crosshair feature.
    EnableCommand = false,           -- Disable the shortcut; allow changes only through the core HUD editor.
    Command       = "jrs_crosshair", -- Primary command name (/jrs_crosshair or /crosshair).
    Debug         = false,           -- Print debug logs to the console.
}
Config.Crosshair = Config.JrsCrosshair

-- Player-to-player interactions used by jrs_inventory.
-- Enabled is the master switch; individual actions can also be disabled.
Config.PlayerInteractions = {
    Enabled = true,
    GiveHand = true,
    GiveSlap = true,
    TakeHostage = true,

    GiveHandControlHash = `INPUT_CONTEXT_X`,
    GiveSlapControlHash = `INPUT_INTERACT_OPTION1`,
    TakeHostageControlHash = `INPUT_PROMPT_PAGE_NEXT`,
    ReleaseControlHash = 0x07CE1E61,

    SocialActionCooldownMs = 2000,
    HostageTakeCooldownMs = 1000,
}

-- Coords save settings
Config.CoordsSaveTimerOnesync = 180000 -- 3 min, interval for onesync mode (reduced from 10 min to ensure coords are fresh on player drop)
Config.CoordsSaveTimerLegacy = 60000  -- 1 min, interval for legacy mode
Config.CoordsSaveDistance = 10.0 -- min distance moved before saving coords
Config.CoordsSaveSkipZones = {
    { x = 1407.43, y = -1139.52, z = 75.35, radius = 5.0 },
    { x = -563.77, y = -3776.49, z = 238.56, radius = 20.0 }
}

-- Heal player values
Config.HealInnerCore = 100
Config.HealOuterHealth = 600
Config.HealStaminaFlag = 1065330373

-- Teleport settings
Config.TeleportFadeOut = 500
Config.TeleportFadeIn = 650
Config.TeleportWait = 1000
Config.TeleportStartHeight = 650.0
Config.TeleportStartPoint = 750.0

-- New character default values
Config.DefaultSpawnCoords = { x = 1240.63, y = -1282.88, z = 75.94 }
Config.DefaultCharacterStatus = '{"Hunger":100.0, "Thirst":100.0}'

-- Dev mode (extra prints)
Config.DevMode = false

-- Player count broadcast interval
Config.PlayerCountInterval = 30000 -- 30 s in ms (Discord presence player count refresh)

-- Command names
Config.Commands = {
    addwhitelist = "addwh",
    removewhitelist = "removewh",
    checkwhitelist = "checkwh",
    setjob = "addjob",
    setchar = "addchar",
    delchar = "delchar",
    setgroup = "addgroup",
    getplayers = "getplayers",
    listPlayers = "listPlayers",
    giveitem = "additem",
    giveweapon = "addweapon",
    givemoney = "addmoney",
    addxp = "addxp",
    removexp = "removexp",
    setxp = "setxp",
    setlevel = "setlevel",
    addlevel = "addlevel",
    doublexp = "doublexp", -- /doublexp 2 60 | /doublexp status | /doublexp stop
    revive = "revive",
    tpm = "tpm", -- teleport to a player: /tpm [id] -- teleport to the map waypoint
    setlang = "setlang", -- set another player's language: /setlang [id] [en|ar]
    language = "language", -- admin self language switch: /language [en|ar]
}

-- Groups allowed to use administrator commands.
-- Keys are case-insensitive; set a value to false to disable that group.
Config.AdminGroups = {
    owner = true,
    admin = true,
    support = true,
}

-- Core owners: identifiers that ALWAYS receive the full "owner" group straight
-- from jrs_core, no matter what the users database row says. The owner group is
-- also written back to the database on connect, so jrs_admin (which maps core
-- owner -> server_owner) and every /command permission sees full access.
-- Add more identifiers as ['steam:...'] = true (license:/discord: also work).
Config.CoreOwners = {
    -- Optional explicit owners. First-account and txAdmin / ACE ownership are automatic.
    -- No personal identifiers are shipped in this list.
}

-- Re-check users.group for connected players with one batched database query.
-- This keeps permission groups correct even after a manual DB edit while a
-- player is online. Set to 0 to disable automatic refresh.
Config.GroupSyncIntervalMs = 15000

-- Config.IsAdminGroup(group) and Config.CanUseCommand(group, commandKey) live in
-- server/permissions.lua (logic moved out of config so this file stays values-only).

-- Per-command permissions.
-- Owner only:       { "owner" }
-- Admin only:       { "admin" }
-- Owner + admin:    { "owner", "admin" }
-- All staff:        { "owner", "admin", "support" }
Config.CommandPermissions = {
    addwhitelist   = { "owner", "admin", "support" },
    removewhitelist = { "owner", "admin", "support" },
    checkwhitelist  = { "owner", "admin", "support" },
    setjob     = { "owner", "admin", "support" },
    setchar    = { "owner", "admin", "support" },
    delchar    = { "owner", "admin", "support" },
    setgroup   = { "owner", "admin", "support" },
    giveitem   = { "owner", "admin", "support" },
    giveweapon = { "owner", "admin", "support" },
    givemoney  = { "owner", "admin", "support" },
    addxp      = { "owner", "admin", "support" },
    removexp   = { "owner", "admin", "support" },
    setxp      = { "owner", "admin", "support" },
    setlevel   = { "owner", "admin", "support" },
    addlevel   = { "owner", "admin", "support" },
    revive     = { "owner", "admin", "support" },
    doublexp   = { "owner", "admin", "support" },
    tpm        = { "owner", "admin", "support" },
    performance = { "owner", "admin", "support" },
    setlang    = { "owner", "admin", "support" },
    language   = { "owner", "admin", "support" },
}

-- Player disconnect marker
-- Integrated replacement for the old standalone jrs_playerDropped resource.
Config.PlayerDropped = {
    Enabled = true,              -- master switch for the entire feature
    Lifetime = 300,              -- seconds a disconnect marker remains active
    UpdateInterval = 10000,      -- client position snapshot interval (ms)
    MaxActiveSigns = 50,         -- safety limit for simultaneous disconnect markers

    UsePed = true,               -- spawn a frozen ped at the last player position
    PedModel = 'mp_male',        -- fallback model if the player's model cannot be loaded
    PedCollision = false,        -- false prevents disconnect peds blocking players
    SpawnDistance = 80.0,        -- only create the local ped/board inside this distance
    DrawDistance = 25.0,         -- 3D text visibility distance
    ManagerInterval = 250,       -- idle manager interval when no text is being drawn (ms)
    ModelLoadTimeout = 5000,

    UseBoard = true,
    BoardModel = 'P_BOARD01X',
    BoardPedBone = 18905,
    BoardBoneIndex = 0x49D9,     -- fallback bone index
    BoardOffset = { x = 0.0, y = 0.0, z = 0.0 },
    BoardRotation = { x = 0.0, y = 0.0, z = 0.0 },

    TextHeight = 1.15,
    TextScale = 0.30,
    TextFont = 25,
    ShowServerId = true,
    ShowCharacterId = true,
    ShowReason = true,
    ShowDisconnectTime = true,
    TimeFormat = '%H:%M',
}

-- Native RDR2 award / toast banners blocker (integrated from jrs_feed)
Config.Feed = {
    Enabled = true,
    HideAwardToasts = true,        -- Hide Survivalist / Collector / Sharpshooter award banners
    HideAppLinkToasts = true,      -- Hide "Hold F1 for details" toast style
    HideFeedToast = true,          -- Extra native toast slot (0xDAABF7FD)
    HideFeedLhmToast = true,       -- Extra native toast slot (0xD211C444)
    ClearOnChallengeEvents = true, -- Clear toast channels when challenge/award event fires
    KeepHidden = true,             -- Keep running a light hide loop
    HideInterval = 0,              -- Hide loop interval in ms (0 = every frame)
    DisableToastChannels = true,   -- Suppress native toast channels (1 and 6)
    ToggleCommand = 'toggleawards',-- Command to toggle award blocker
}
end

if not IsDuplicityVersion() then

-- Source section: config/performance.lua
do
-- jrs_core adaptive human / vehicle population performance controller.
-- This configuration is loaded by both client and server.

Config.Performance = {
    Enabled = true,

    -- How often the local nearby-player count is sampled.
    SampleIntervalMs = 2000,

    -- Radius used to decide how crowded the local area is.
    DensityRadius = 125.0,

    -- A mode must remain the best candidate for this long before it is applied.
    ModeChangeHoldMs = 4000,

    -- How often debug entity counts refresh while debug mode is enabled.
    DebugRefreshMs = 3000,
    DebugEntityRadius = 125.0,

    -- Shared state-bag key for important scripted entities.
    ProtectionStateKey = 'jrsProtected',

    -- Ambient/scenario human ("bot") density used while the local player is
    -- standing inside a jrs_safezone zone flagged isCity = true (the big towns
    -- only). Scripted/job NPCs (store clerks, doctors, sheriffs, etc.) are
    -- created directly by their own resources, not by this ambient population
    -- system, so they are never affected by this.
    CityAmbientHumans = 0.0,
    CityScenarioHumans = 0.0,

    -- Core admin commands. Permissions are controlled by
    -- Config.CommandPermissions.performance in config/config.lua.
    Commands = {
        status = 'jrsperf',
        debug = 'jrsperfdebug',
        mode = 'jrsperfmode',
    },

    -- Areas where adaptive density must remain at normal game density.
    -- Example:
    -- ExcludedAreas = {
    --     { coords = vector3(-276.0, 805.0, 119.0), radius = 60.0 },
    -- },
    ExcludedAreas = {},

    -- Adaptive profiles. minimumPlayers is inclusive.
    -- ULTRA-LOW human/wagon preset. Animal population is intentionally
    -- controlled separately by config/animals.lua and never scales with players.
    -- Values should stay between 0.0 and 1.0.
    Levels = {
        {
            name = 'normal',
            minimumPlayers = 1,
            ambientHumans = 0.05,
            scenarioHumans = 0.05,
            vehicleDensity = 0.00,
            randomVehicleDensity = 0.00,
            parkedVehicleDensity = 0.00,
        },
        {
            name = 'light',
            minimumPlayers = 11,
            ambientHumans = 0.04,
            scenarioHumans = 0.04,
            vehicleDensity = 0.00,
            randomVehicleDensity = 0.00,
            parkedVehicleDensity = 0.00,
        },
        {
            name = 'medium',
            minimumPlayers = 21,
            ambientHumans = 0.03,
            scenarioHumans = 0.03,
            vehicleDensity = 0.00,
            randomVehicleDensity = 0.00,
            parkedVehicleDensity = 0.00,
        },
        {
            name = 'high',
            minimumPlayers = 36,
            ambientHumans = 0.02,
            scenarioHumans = 0.02,
            vehicleDensity = 0.00,
            randomVehicleDensity = 0.00,
            parkedVehicleDensity = 0.00,
        },
        {
            name = 'event',
            minimumPlayers = 51,
            ambientHumans = 0.01,
            scenarioHumans = 0.01,
            vehicleDensity = 0.00,
            randomVehicleDensity = 0.00,
            parkedVehicleDensity = 0.00,
        },
    },
}
end

-- Source section: config/animals.lua
do
-- jrs_core animal population controller.
-- Kept completely separate from human/wagon traffic so hunting is not
-- affected by adaptive performance levels or nearby player counts.

Config.Animals = {
    enabled = true,

    -- Red Dead Online style wildlife: sparse, a few animals near the player.
    -- 1.0 = full story-mode density (far too many). ~0.4 matches RDO free roam.
    ambientFrequency = 0.4,
    scenarioFrequency = 0.4,
    pedRangeMultiplier = 1.0,

    -- Animal density used while the local player is standing inside ANY jrs_safezone
    -- (cities, towns, camps, RP zones, house safezones).
    -- Wildlife and predators should never wander through or spawn inside safezones.
    cityFrequency = 0.0,

    -- Ambient Wildlife Spawner
    -- Ensures wild animals spawn abundantly and naturally across all biomes in the wilderness.
    Spawner = {
        enabled = true,
        checkIntervalMs = 30000, -- RDO-style: slow, sparse top-up
        targetNearbyAnimals = 2, -- RDO-style: a couple of animals around, not herds
        maxNearbyAnimals = 3,    -- Hard cap nearby before halting spawns
        detectionRadius = 90.0,  -- Radius around player to count existing animals
        spawnMinDistance = 45.0, -- Minimum distance from player to spawn an animal
        spawnMaxDistance = 90.0, -- Maximum distance from player to spawn an animal
        despawnDistance = 150.0, -- Cleanup distance when player moves away
        groupSpawnChance = 0.10, -- 10% chance to spawn a pair
        debug = false,
    },

    -- Predator quota. Keeps bears, wolves, cougars, panthers active in the wilderness.
    Predators = {
        enabled = true,
        detectionRadius = 160.0,  -- Radius used to count predators already nearby
        -- RDO-style: predators are a rare encounter, not a constant threat.
        -- Checks run every 30s: 0.02 ~ one every ~25 min by day, 0.05 ~ ~10 min at night.
        targetNearby = 1,         -- Daytime: at most 1 predator around
        targetNearbyNight = 1,    -- Night (20:00-05:00)
        spawnChance = 0.02,       -- Chance per spawner check during the day
        spawnChanceNight = 0.05,  -- Chance per spawner check at night
        spawnMinDistance = 65.0,
        spawnMaxDistance = 115.0, -- Keep below Spawner.despawnDistance (150)
        -- Per-district habitats (RDR2 story/RDO): no cougars in Lemoyne/Heartlands,
        -- panthers only in Bayou Nwa / Bluewater Marsh, grizzlies only in the north/west.
        Pools = {
            -- Panthers live in the Bayou/Bluewater marsh, not around Rhodes.
            swamp       = { 'a_c_alligator_01', 'a_c_alligator_01', 'a_c_panther_01' },
            lemoyne     = { },
            heartlands  = { 'a_c_wolf' },
            cumberland  = { 'a_c_wolf', 'a_c_wolf', 'a_c_bearblack_01' },
            roanoke     = { 'a_c_wolf', 'a_c_bearblack_01', 'a_c_bear_01' },
            mountains   = { 'a_c_wolf', 'a_c_wolf', 'a_c_bear_01', 'a_c_cougar_01' },
            valley      = { 'a_c_wolf', 'a_c_cougar_01', 'a_c_bear_01', 'a_c_bearblack_01' },
            greatplains = { 'a_c_wolf' },
            desert      = { 'a_c_cougar_01', 'a_c_cougar_01', 'a_c_wolf' },
            default     = { 'a_c_wolf' },
        },
    },

    -- Carcass/pelt quality given to spawner animals (0 poor, 1 good, 2 perfect).
    -- Script-created peds have no real kill quality and read back 'Ruined'.
    carcassQuality = 1,

    -- Regional animal pools (aligned 100% with jrs_hunting animal catalog)
    -- Prey only: bears/wolves/cougars/big alligators come ONLY from the rare
    -- Predators quota above, so the normal top-up never spawns extra predators.
    Pools = {
        -- Bayou Nwa / Bluewater Marsh
        swamp = {
            'a_c_alligator_03', 'a_c_boar_01', 'a_c_deer_01',
            'a_c_snakewater_01', 'a_c_muskrat_01', 'a_c_raccoon_01',
            'a_c_possum_01', 'a_c_turtlesnapping_01',
        },
        -- Scarlett Meadows (Rhodes, Bolger Glade, Caliga): wild boar live here
        lemoyne = {
            'a_c_deer_01', 'a_c_buck_01', 'a_c_boar_01', 'a_c_turkey_01',
            'a_c_raccoon_01', 'a_c_skunk_01', 'a_c_possum_01', 'a_c_rabbit_01',
        },
        -- Heartlands (Valentine, Emerald Ranch, oil fields): no boar, no cougar
        heartlands = {
            'a_c_deer_01', 'a_c_buck_01', 'a_c_pronghorn_01', 'a_c_buffalo_01',
            'a_c_coyote_01', 'a_c_fox_01', 'a_c_rabbit_01', 'a_c_badger_01',
            'a_c_skunk_01',
        },
        -- Cumberland Forest (north/east of Valentine)
        cumberland = {
            'a_c_deer_01', 'a_c_buck_01', 'a_c_elk_01', 'a_c_fox_01',
            'a_c_rabbit_01', 'a_c_squirrel_01', 'a_c_beaver_01',
        },
        -- Roanoke Ridge (Annesburg, Van Horn)
        roanoke = {
            'a_c_deer_01', 'a_c_buck_01', 'a_c_boar_01', 'a_c_beaver_01',
            'a_c_fox_01', 'a_c_raccoon_01', 'a_c_rabbit_01',
        },
        -- Grizzlies East & West / Ambarino
        mountains = {
            'a_c_bighornram_01', 'a_c_elk_01', 'a_c_moose_01', 'a_c_deer_01',
            'a_c_buck_01', 'a_c_fox_01', 'a_c_rabbit_01',
        },
        -- Big Valley / Tall Trees (West Elizabeth woods)
        valley = {
            'a_c_elk_01', 'a_c_deer_01', 'a_c_buck_01', 'a_c_fox_01',
            'a_c_rabbit_01', 'a_c_beaver_01', 'a_c_squirrel_01',
        },
        -- Great Plains (Blackwater, Strawberry outskirts)
        greatplains = {
            'a_c_buffalo_01', 'a_c_pronghorn_01', 'a_c_coyote_01',
            'a_c_deer_01', 'a_c_rabbit_01', 'a_c_badger_01', 'a_c_prairiechicken_01',
        },
        -- New Austin (Gaptooth, Cholla, Rio Bravo, Hennigan's): javelina, not boar
        desert = {
            'a_c_armadillo_01', 'a_c_bighornram_01', 'a_c_coyote_01',
            'a_c_pronghorn_01', 'a_c_gilamonster_01', 'a_c_iguanadesert_01',
            'a_c_snakeblacktailrattle_01', 'a_c_javelina_01', 'a_c_rabbit_01',
        },
        -- Unknown spot: animals found almost everywhere
        default = {
            'a_c_deer_01', 'a_c_rabbit_01', 'a_c_fox_01',
        },
    },
}
end

-- Source section: config/gameplay.lua
do
-- jrs_core gameplay controls.
-- These settings are implemented independently for jrs_core and are safe to toggle per feature.

Config.Gameplay = Config.Gameplay or {}

-- JRS PVP & Combat System
Config.Gameplay.PVP = true                      -- Combat is ON everywhere except safe zones (jrs_safezone turns it off inside)
Config.Gameplay.PVPToggle = false               -- Players cannot switch PVP off themselves (/pvp or BaseMenu)
Config.Gameplay.CommandOnOffPVP = 'pvp'         -- Command to toggle PVP status (default: 'pvp')
Config.Gameplay.PVPCooldown = 5                 -- Cooldown in seconds between PVP toggles (anti-spam)
Config.Gameplay.PVPBlockInCombat = true         -- Block disabling PVP while in active combat
Config.Gameplay.PVPCombatDuration = 10          -- Seconds a player remains tagged "in combat" after dealing/taking damage

-- PVP HUD icon: disabled in jrs_core; jrs_metabolism now owns this display
Config.Gameplay.PVPHud = {
    Enabled = false,
    IdleFade = false,       -- Enable the idle fade behaviour
    IdleFadeSeconds = 5,    -- Seconds of no movement before it fades out
}
-- Forces "Free Aim" targeting every frame (no controller aim assist / snap-to-target).
-- The lock-on half (no square-up while holding a gun, no lock-on to players) lives in
-- config/gamepad.lua -> Config.Gamepad.AimAssist.
Config.Gameplay.DisableAutoAim = true
Config.Gameplay.DisableHeadshots = false
Config.Gameplay.DisableGrapples = false
Config.Gameplay.DisableMeleeTakeDowns = false

-- Block only the native F4 key so it cannot open the RDR2 item/quick-select wheel.
-- This does NOT disable TAB / the normal weapon wheel.
Config.Gameplay.DisableF4ItemWheel = true
Config.Gameplay.F4ControlHash = 0x1F6D95E5

-- Player abilities. EagleEye keeps backward compatibility with Config.Eagle_Eye.
Config.Gameplay.EagleEye = Config.Eagle_Eye ~= false
Config.Gameplay.DeadEye = true

-- HUD core visibility.
Config.Gameplay.HidePlayerCores = false
Config.Gameplay.HideHorseCores = false
Config.Gameplay.HideDeadEyeCoreOnly = false

-- jrs_core historically disabled health auto recharge. Override=true preserves that behavior.
-- Set Override=false if another script should control the multiplier.
Config.Gameplay.HealthRecharge = {
    Override = false,
    Multiplier = 1.0,
}

-- Disabled by default so metabolism/stamina resources can keep full control.
Config.Gameplay.StaminaRecharge = {
    Override = false,
    Multiplier = 1.0,
}

-- RDR2 mercy-kill support for downed animals.
Config.Gameplay.MercyKill = {
    Enabled = false,
    RefreshIntervalMs = 30000,
}

-- Disable selected native RDR prompt families. Keep disabled unless needed.
-- Common types: 1 eat/pour/take, 2 open/close container, 3 loot, 5 pickup/drop,
-- 7 lock-on actions, 8 sit, 12 mount.
Config.Gameplay.DisabledPromptTypes = {
    Enabled = false,
    Types = { 1, 2, 3 },
}

-- Replace the native focus prompt name shown when looking at another player.
-- Mode: "TEXT" => Text only, "ID" => Text + server ID.
Config.Gameplay.PlayerFocus = {
    Enabled = false,
    Mode = "TEXT",
    Text = "STRANGER",
    UpdateIntervalMs = 500,
}
end

-- Source section: config/gamepad.lua
do
-- jrs_core controller (gamepad) support.
--
-- Two jobs:
--   1. AimAssist - no aim assist / lock-on for anyone (free aim itself is forced by
--      Config.Gameplay.DisableAutoAim in config/gameplay.lua).
--   2. PadGuard  - keyboard hotkeys that scripts poll with IsControlJustPressed & co.
--      are ALSO bound to controller buttons, so a controller player tapping a normal
--      gameplay button popped inventories / anim menus / hands-up / chat. A resource
--      that lists '@jrs_core/shared/pad_guard.lua' first in client_scripts gets ITS
--      hashes below gated while the last input device is a controller. Keyboard +
--      mouse is never touched, and nothing is gated while a NUI / menu has focus (so
--      menu navigation keeps working on the pad).
--
-- Policies are per resource on purpose: the same hash means different things in
-- different scripts (X is "raise hands" in jrs_animmenu but the melee block while
-- drinking in jrs_metabolism), so a hash is only gated inside the resource listed.
--
-- Modes:
--   'hold'  - on the pad the hotkey only fires after being held HoldMs (a tap does
--             nothing). Keeps the feature reachable from the controller.
--   'block' - never fires from the pad (feature has no sane controller use).
--   'double'- on the pad the hotkey only fires on a quick double tap (two presses
--             within DoubleTapMs). One tap or a long hold does nothing.
-- In both modes the script's own DisableControlAction on that hash is skipped on
-- the pad, because there the hash is a real gameplay button.
--
-- To find other scripts that still react to controller buttons: type /paddiag in F8,
-- press the buttons, and read the "[pad-guard]" lines (resource + hash). Only
-- resources that include the guard can report, so add the guard line first.

Config.Gamepad = Config.Gamepad or {}

Config.Gamepad.AimAssist = {
    DisableLockonWhenArmed = false, -- Disabled: calling SetPlayerLockon(player, false) breaks aim zoom/over-the-shoulder camera on KBM and controller
    DisableFriendlyLockon = true,   -- never lock onto other players
}

Config.Gamepad.PadGuard = {
    Enabled = true,
    HoldMs = 600,
    DoubleTapMs = 350,
    Resources = {
        jrs_inventory = {
            [0xC1989F95] = 'double', -- I   open inventory: double tap on the pad (single tap/hold opened it by accident)
        },
        jrs_animmenu = {
            [0x80F28E95] = 'double', -- L   open animation menu: double tap on the pad
            [0x8CC9CD42] = 'hold',   -- X   raise hands
            [0x4CC0E2FE] = 'hold',   -- B   point
        },
        jrs_chat = {
            [0x9720FCEE] = 'block',  -- T   open chat (no typing on a pad)
        },
        jrs_admin = {
            [0x3C3DD371] = 'block',  -- PgDn admin panel (admins: keyboard or command)
        },
        jrs_pets = {
            [0x80F28E95] = 'hold',   -- L = INPUT_PLAYER_MENU: pet whistle (pad D-pad menu button)
        },
    },
}

-- Controller control of NUI pages (inventory, stores, menus...). Any resource
-- whose page loads nui://jrs_core/html/jrs-pad.js and whose client_scripts start
-- with '@jrs_core/shared/pad_guard.lua' can be driven with the pad while it holds
-- NUI focus: left stick = cursor, A = click/drag, B = back (Escape), X = right
-- click, Y = on-screen keyboard, D-pad = jump between buttons, RS = scroll,
-- LB/RB = tabs, LT/RT = page up/down.
Config.Gamepad.UI = {
    Enabled = true,
    CursorSpeed = 1.0,   -- multiplier
    ScrollSpeed = 1.0,   -- multiplier
}
end

-- Source section: config/server_management.lua
do
-- jrs_core server management and connection protection.

Config.ConnectionGuard = Config.ConnectionGuard or {
    -- Optional grace period after jrs_core starts. Useful when dependent resources/DB need time.
    StartupDelay = {
        Enabled = false,
        Seconds = 20,
        Message = (JRS_AR.text_ffc528d5a97bccff),
    },

    -- Reject obviously unsafe/control-character player names during connection.
    PlayerName = {
        Enabled = true,
        MaxLength = 64,
        RejectPatterns = {
            "<",
            ">",
            "http://",
            "https://",
            "\n",
            "\r",
        },
        Message = (JRS_AR.text_63836ec741d9d589),
    },
}

-- Scheduled restart helper. This does not restart the server itself.
-- It can announce upcoming restarts, block new connections during a window,
-- and optionally kick connected players at a configured time so data can save cleanly.
Config.RestartManagement = Config.RestartManagement or {
    Enabled = false,
    Debug = false,

    -- Server-machine local time, HH:MM 24-hour format.
    BlockJoinWindows = {
        -- { From = "05:50", To = "05:59" },
    },

    KickTimes = {
        -- "05:57",
    },

    Announcements = {
        -- ["05:00"] = { Text = "Server restart in 60 minutes.", DurationMs = 10000 },
        -- ["05:30"] = { Text = "Server restart in 30 minutes.", DurationMs = 10000 },
        -- ["05:45"] = { Text = "Server restart in 15 minutes.", DurationMs = 10000 },
    },

    ConnectBlockedMessage = (JRS_AR.text_c05f28f6a26b4a3a),
    KickMessage = (JRS_AR.text_2672fd3ab6918002),
}

-- Optional heartbeat state useful for anti-dupe / network-loss handling.
-- Disabled by default to avoid kicking players on unstable connections.
Config.NetworkGuard = Config.NetworkGuard or {
    Enabled = false,
    HeartbeatIntervalMs = 5000,
    TimeoutMs = 20000,
    KickOnTimeout = false,
    KickMessage = (JRS_AR.text_41eedd2b6b7e781c),
    Debug = false,
}
end

-- Source section: config/levels.lua
do
-- jrs_core XP / Level configuration
-- Config.Levels[level] is the XP required to advance from that level
-- to the next one. Level 100 is the maximum level and therefore uses 0.

Config.XpTable = "jrs_characters_level" -- Database table used for character XP and calculated level.
Config.MaxLevel = 100

-- Per-script (per-job) levels. Every job/script keeps its OWN level 1..100 using
-- the SAME medium Config.Levels curve below (so all jobs are balanced against
-- each other and share one medium difficulty). On top of its own job level, each
-- award also feeds a balanced fixed share of the XP into the global core level,
-- so every script contributes to the core equally per XP earned.
Config.JobXP = {
    Enabled = true,
    Table = 'jrs_job_levels',       -- charidentifier + job + xp
    MaxLevel = 100,                 -- each job level runs 1..100 (uses Config.Levels)
    CoreShare = 0.25,               -- default: 25% of each job's XP also goes to the global core level
    -- 10-26: XP per action grows with that job's own level, smoothly (every level adds
    -- PerLevel, up to Max), so later levels keep pace with the curve instead of costing
    -- the same number of actions. The core-share above uses the unscaled amount, so the
    -- global level is not sped up.
    LevelScaling = { Enabled = true, PerLevel = 0.004, Max = 0.40 },
    -- Per-job overrides of CoreShare, keyed by normalized job name (lowercase, a-z0-9_).
    -- A job not listed here uses the default CoreShare above. Admins can also set/clear
    -- these live from jrs_admin (SERVER > LEVEL), which persists to `jrs_job_xp_shares`
    -- and takes priority over this static table.
    CoreShareByJob = {
        randomquests = 0.25,
    },
}

-- 1899 / Red Dead Online style economy. Money is meant to be hard to earn, so
-- gameplay money REWARDS are scaled down by RewardMultiplier. Only income routed
-- through getCoreApi().AddReward(...) is scaled - player transfers, refunds,
-- admin gives and banking are NOT affected. Lower RewardMultiplier = harder.
Config.Economy = {
    Enabled = true,
    RewardMultiplier = 0.70,  -- 1899 realism: everyday pay in small cents/dollars (hard to reach wealth, balanced necessities)
    GoldMultiplier = 0.5,     -- gold rewards scale separately (gold is rare and precious)
    MinReward = 0.05,         -- floor minimum for fractional earnings (5 cents)
}
Config.AllowClientXpCallbacks = false -- Keep false. XP should be awarded from server scripts only.
Config.LevelUpNotification = true -- Enable Red Dead Online Rank Up notifications
Config.XpGainNotification = true -- Send a "+XP" top-right toast whenever XP is added by any script
Config.XpNotificationDuration = 4500

Config.Levels = {
    -- Official Red Dead Online XP progression curve (Ranks 1 - 100)
    -- Total XP required to reach Rank 100: 446,525 XP
    [1] = 200,
    [2] = 350,
    [3] = 500,
    [4] = 675,
    [5] = 850,
    [6] = 1050,
    [7] = 1250,
    [8] = 1450,
    [9] = 1650,
    [10] = 1875,
    [11] = 2100,
    [12] = 2325,
    [13] = 2575,
    [14] = 2825,
    [15] = 3050,
    [16] = 3300,
    [17] = 3575,
    [18] = 3825,
    [19] = 4100,
    [20] = 4125,
    [21] = 4150,
    [22] = 4175,
    [23] = 4200,
    [24] = 4225,
    [25] = 4250,
    [26] = 4275,
    [27] = 4300,
    [28] = 4325,
    [29] = 4350,
    [30] = 4375,
    [31] = 4400,
    [32] = 4425,
    [33] = 4450,
    [34] = 4475,
    [35] = 4500,
    [36] = 4525,
    [37] = 4550,
    [38] = 4575,
    [39] = 4600,
    [40] = 4625,
    [41] = 4650,
    [42] = 4675,
    [43] = 4700,
    [44] = 4725,
    [45] = 4750,
    [46] = 4775,
    [47] = 4800,
    [48] = 4825,
    [49] = 4850,
    [50] = 4875,
    [51] = 4900,
    [52] = 4925,
    [53] = 4950,
    [54] = 4975,
    [55] = 5000,
    [56] = 5025,
    [57] = 5050,
    [58] = 5075,
    [59] = 5100,
    [60] = 5125,
    [61] = 5150,
    [62] = 5175,
    [63] = 5200,
    [64] = 5225,
    [65] = 5250,
    [66] = 5275,
    [67] = 5300,
    [68] = 5325,
    [69] = 5350,
    [70] = 5375,
    [71] = 5400,
    [72] = 5425,
    [73] = 5450,
    [74] = 5475,
    [75] = 5500,
    [76] = 5525,
    [77] = 5550,
    [78] = 5575,
    [79] = 5600,
    [80] = 5625,
    [81] = 5650,
    [82] = 5675,
    [83] = 5700,
    [84] = 5725,
    [85] = 5750,
    [86] = 5775,
    [87] = 5800,
    [88] = 5825,
    [89] = 5850,
    [90] = 5875,
    [91] = 5900,
    [92] = 5925,
    [93] = 5950,
    [94] = 5975,
    -- Final stretch 95 -> 100 is deliberately grindy (was ~6000 XP per level).
    [95] = 30000,
    [96] = 50000,
    [97] = 80000,
    [98] = 120000,
    [99] = 180000,
}

-- Official Red Dead Online Role XP progression (Bounty Hunter, Trader, Collector, Naturalist, Moonshiner)
-- 20 Ranks per role, 2,000 XP per rank, with 4 Title Tiers and Role Tokens.
Config.RoleMaxLevel = 20
Config.RoleRankXP = 2000
Config.RoleTiers = {
    { min = 1, max = 5, name = "Novice", tokens = 1 },
    { min = 6, max = 10, name = "Promising", tokens = 2 },
    { min = 11, max = 15, name = "Established", tokens = 2 },
    { min = 16, max = 20, name = "Distinguished", tokens = 3 },
}


-- RED DEAD ONLINE CHARACTER & ROLE PERK TREES

Config.CharacterPerks = {
    [1] = { title = (JRS_AR.text_7839a7f47c4f79db), desc = (JRS_AR.text_9cfa2499fbf3c4f2), icon = "🎒" },
    [5] = { title = (JRS_AR.text_fa4118a81d0844e2), desc = (JRS_AR.text_7e17dbb3c4541ae9), icon = "🏃" },
    [10] = { title = (JRS_AR.text_64d426838e08bfd9), desc = (JRS_AR.text_8b8d7ee8ec18b2a6), icon = "👁️" },
    [15] = { title = (JRS_AR.text_5a8c1d0a97ed2c13), desc = (JRS_AR.text_8fa780aeaad2ccc4), icon = "📦" },
    [20] = { title = (JRS_AR.text_a8e5e021fc240d6f), desc = (JRS_AR.text_5b7ccf6ebac6d20b), icon = "🐎" },
    [25] = { title = (JRS_AR.text_dd115d9476bdfa5a), desc = (JRS_AR.text_b79b23e70f3e7a2f), icon = "📜" },
    [30] = { title = (JRS_AR.text_c61586bac6e35351), desc = (JRS_AR.text_9f73010d912e0e0a), icon = "🛡️" },
    [35] = { title = (JRS_AR.text_62c02748d2935d2f), desc = (JRS_AR.text_6ebae8efec5d8301), icon = "🏷️" },
    [40] = { title = (JRS_AR.text_e7b15fad1a6d811d), desc = (JRS_AR.text_17b416a41b47e3d3), icon = "🎒" },
    [50] = { title = (JRS_AR.text_a79fc178cf864472), desc = (JRS_AR.text_5bfa6722f35e0250), icon = "⭐" },
    [60] = { title = (JRS_AR.text_e7bd6f2f38a470ef), desc = (JRS_AR.text_994a9640c9f689c5), icon = "🎯" },
    [75] = { title = (JRS_AR.text_5fbc58b275f15896), desc = (JRS_AR.text_da5b329ae3ae017e), icon = "👑" },
    [100] = { title = (JRS_AR.text_a5033200a44fa085), desc = (JRS_AR.text_4a882bc91c1ca976), icon = "🏆" }
}

Config.RolePerks = {
    bountyhunter = {
        label = (JRS_AR.text_7165fa6b848827c2),
        [5]  = { name = (JRS_AR.text_a8acd120551b9a56), desc = (JRS_AR.text_279e864a3845d191), tier = "Novice" },
        [10] = { name = (JRS_AR.text_9839aca2a6e43cd2), desc = (JRS_AR.text_a3d001ba1b42c009), tier = "Promising" },
        [15] = { name = (JRS_AR.text_05f847f03389e523), desc = (JRS_AR.text_702fe55eaf228259), tier = "Established" },
        [20] = { name = (JRS_AR.text_0731347360e3bc52), desc = (JRS_AR.text_8fc7bd6f8b875139), tier = "Distinguished" },
    },
    delivery = {
        label = (JRS_AR.text_b88c46aeca1a4c8e),
        [5]  = { name = (JRS_AR.text_807028b48102e750), desc = (JRS_AR.text_4cb2ac7295b4b65d), tier = "Novice" },
        [10] = { name = (JRS_AR.text_e081a91dfa5d3589), desc = (JRS_AR.text_6a7ef562b9955f6b), tier = "Promising" },
        [15] = { name = (JRS_AR.text_4e112190ca335554), desc = (JRS_AR.text_b282dd6405de66a4), tier = "Established" },
        [20] = { name = (JRS_AR.text_a099614d40af8baf), desc = (JRS_AR.text_86499dd889090b6a), tier = "Distinguished" },
    },
    collector = {
        label = (JRS_AR.text_9278b5cc399a5e84),
        [5]  = { name = (JRS_AR.text_497a32d1d57a025e), desc = (JRS_AR.text_5ec192eb70783eda), tier = "Novice" },
        [10] = { name = (JRS_AR.text_fa066cac2d059424), desc = (JRS_AR.text_90d6c5aee227215f), tier = "Promising" },
        [15] = { name = (JRS_AR.text_2f33a8529f34c34d), desc = (JRS_AR.text_c0c8c1a740dffe7a), tier = "Established" },
        [20] = { name = (JRS_AR.text_6fb376f0e49a6c3c), desc = (JRS_AR.text_64679d0d7631ba6d), tier = "Distinguished" },
    },
    moonshine = {
        label = (JRS_AR.text_f9bb0c2b956cb9fa),
        [5]  = { name = (JRS_AR.text_b349588e88f28e94), desc = (JRS_AR.text_f7a45060fd1605f4), tier = "Novice" },
        [10] = { name = (JRS_AR.text_1a1bb2f836daba32), desc = (JRS_AR.text_436827bd3da2b04b), tier = "Promising" },
        [15] = { name = (JRS_AR.text_f1f259ab5e54714a), desc = (JRS_AR.text_4c77162191aa142b), tier = "Established" },
        [20] = { name = (JRS_AR.text_084b23be94c931f5), desc = (JRS_AR.text_e0a6892f813c065d), tier = "Distinguished" },
    },
    hunting = {
        label = (JRS_AR.text_3baa712b0b6609b7),
        [5]  = { name = (JRS_AR.text_40aee8f521b296ec), desc = (JRS_AR.text_5a114394c3a0c5f7), tier = "Novice" },
        [10] = { name = (JRS_AR.text_5b9d86d3454cd053), desc = (JRS_AR.text_4821705e84ee098a), tier = "Promising" },
        [15] = { name = (JRS_AR.text_c9bdb4d0c1b8aea4), desc = (JRS_AR.text_39ff1afccb54eb22), tier = "Established" },
        [20] = { name = (JRS_AR.text_d107c86b56e303db), desc = (JRS_AR.text_f74c4cdf32ddfa0e), tier = "Distinguished" },
    },
    mining = {
        label = (JRS_AR.text_ef2831475bbe872d),
        [5]  = { name = (JRS_AR.text_5189c001e92e0521), desc = (JRS_AR.text_13f119efc7891491), tier = "Novice" },
        [10] = { name = (JRS_AR.text_4b51854ebe3a02a4), desc = (JRS_AR.text_46c71d52aad7ec8e), tier = "Promising" },
        [15] = { name = (JRS_AR.text_9e55d7f9990e332c), desc = (JRS_AR.text_01aad2687c8894fa), tier = "Established" },
        [20] = { name = (JRS_AR.text_fed2d5fa1d56e238), desc = (JRS_AR.text_1f53f85213dc749b), tier = "Distinguished" },
    },
    lumberjack = {
        label = (JRS_AR.text_ede1775688f83011),
        [5]  = { name = (JRS_AR.text_946d5c471f86d11e), desc = (JRS_AR.text_cc74439e1ed3a581), tier = "Novice" },
        [10] = { name = (JRS_AR.text_fb02d740e5e267d0), desc = (JRS_AR.text_770b82128c9d0425), tier = "Promising" },
        [15] = { name = (JRS_AR.text_cf16af580952e789), desc = (JRS_AR.text_8b75e9155280b97d), tier = "Established" },
        [20] = { name = (JRS_AR.text_17153b8142daa0bb), desc = (JRS_AR.text_a45c94fa99cbf602), tier = "Distinguished" },
    },
    farming = {
        label = (JRS_AR.text_af0c41eeb52775ae),
        [5]  = { name = (JRS_AR.text_2e2ec73c05256960), desc = (JRS_AR.text_98cb03f4fa2a03cf), tier = "Novice" },
        [10] = { name = (JRS_AR.text_5692bf6f5b3205ce), desc = (JRS_AR.text_c2c9764503048241), tier = "Promising" },
        [15] = { name = (JRS_AR.text_914044a0da915b74), desc = (JRS_AR.text_84d0c68631829b09), tier = "Established" },
        [20] = { name = (JRS_AR.text_6e7b724a287e8dc0), desc = (JRS_AR.text_e905ee4225c6f998), tier = "Distinguished" },
    },
    doctor = {
        label = (JRS_AR.text_6dbe284996326adb),
        [5]  = { name = (JRS_AR.text_14f26cd7c6acb867), desc = (JRS_AR.text_637cd438d808132d), tier = "Novice" },
        [10] = { name = (JRS_AR.text_6653722bb35033d5), desc = (JRS_AR.text_d18d77d92700421a), tier = "Promising" },
        [15] = { name = (JRS_AR.text_229747fa3f4b0552), desc = (JRS_AR.text_b73af7072d09eb83), tier = "Established" },
        [20] = { name = (JRS_AR.text_ac64710df9f714b0), desc = (JRS_AR.text_1966cbaad4eaa9d7), tier = "Distinguished" },
    },
    police = {
        label = (JRS_AR.text_eb51e123eb5ed2f5),
        [5]  = { name = (JRS_AR.text_28903d3e14ae013d), desc = (JRS_AR.text_4697c7de7046fcc2), tier = "Novice" },
        [10] = { name = (JRS_AR.text_0eccf92963fb32b2), desc = (JRS_AR.text_4145221715d8cb27), tier = "Promising" },
        [15] = { name = (JRS_AR.text_bd8ef6bb6428cecf), desc = (JRS_AR.text_dee078dd1213fa65), tier = "Established" },
        [20] = { name = (JRS_AR.text_78a98fc3e614e5e3), desc = (JRS_AR.text_66c21b6dd376c97e), tier = "Distinguished" },
    },
    blacksmith = {
        label = (JRS_AR.text_2dc1cbe6cad0c1c5),
        [5]  = { name = (JRS_AR.text_9202b416310e5415), desc = (JRS_AR.text_a548e03e5a9757de), tier = "Novice" },
        [10] = { name = (JRS_AR.text_f593e9f93e5fb1b5), desc = (JRS_AR.text_95b0a2cd0e0e837a), tier = "Promising" },
        [15] = { name = (JRS_AR.text_7da31da69809b6a1), desc = (JRS_AR.text_e0b9c215307d8e4a), tier = "Established" },
        [20] = { name = (JRS_AR.text_e28aff5c57a2dcca), desc = (JRS_AR.text_173eb3e1244acafa), tier = "Distinguished" },
    },
    fisherman = {
        label = (JRS_AR.text_8585faac4b0e9927),
        [5]  = { name = (JRS_AR.text_ae795096b739bbfe), desc = (JRS_AR.text_b36a3495aefd5f7c), tier = "Novice" },
        [10] = { name = (JRS_AR.text_79eb7ad162e307c3), desc = (JRS_AR.text_f9b22cc7963c7cc9), tier = "Promising" },
        [15] = { name = (JRS_AR.text_3c505492bc39c4a7), desc = (JRS_AR.text_3a30e073bc1df87d), tier = "Established" },
        [20] = { name = (JRS_AR.text_e4c656dc24513e6a), desc = (JRS_AR.text_1acab24b92304a6d), tier = "Distinguished" },
    },
    train = {
        label = (JRS_AR.text_37e5e3a04b82bd49),
        [5]  = { name = (JRS_AR.text_aa4e4609c940e765), desc = (JRS_AR.text_1a251d094acae74e), tier = "Novice" },
        [10] = { name = (JRS_AR.text_1cd89d0cec16e163), desc = (JRS_AR.text_0dcafb14b8400f27), tier = "Promising" },
        [15] = { name = (JRS_AR.text_c06f9177201f93c4), desc = (JRS_AR.text_93dc822bef9f7dca), tier = "Established" },
        [20] = { name = (JRS_AR.text_c359fd7a79e2f281), desc = (JRS_AR.text_18a785ff461c8457), tier = "Distinguished" },
    },
    boats = {
        label = (JRS_AR.text_4347f65cacc6bdca),
        [5]  = { name = (JRS_AR.text_30d5e20a8d4f1e79), desc = (JRS_AR.text_bd74cd31a5311bd6), tier = "Novice" },
        [10] = { name = (JRS_AR.text_da25f40e62fdf295), desc = (JRS_AR.text_f37a7ad9b84404da), tier = "Promising" },
        [15] = { name = (JRS_AR.text_0aa494044fe0c3bc), desc = (JRS_AR.text_6cc005792d9d3673), tier = "Established" },
        [20] = { name = (JRS_AR.text_b2f9b2204405e487), desc = (JRS_AR.text_cfbac19fd74eadbf), tier = "Distinguished" },
    },
    rancher = {
        label = (JRS_AR.text_d6e827fe94fb6637),
        [5]  = { name = (JRS_AR.text_65f18fd097767920), desc = (JRS_AR.text_d2ecc55c4f261bb2), tier = "Novice" },
        [10] = { name = (JRS_AR.text_79ab1a5d77431903), desc = (JRS_AR.text_1615f0606db4b501), tier = "Promising" },
        [15] = { name = (JRS_AR.text_687cd8b83d0d0711), desc = (JRS_AR.text_f8616c4017d15ebd), tier = "Established" },
        [20] = { name = (JRS_AR.text_8f57cbeb88a49151), desc = (JRS_AR.text_ffffae7bc92a0c27), tier = "Distinguished" },
    },
    crafting = {
        label = (JRS_AR.text_1b9fc700187ad437),
        [5]  = { name = (JRS_AR.text_6d73d2432db36092), desc = (JRS_AR.text_765be3e5aa008327), tier = "Novice" },
        [10] = { name = (JRS_AR.text_2f2531de1a949d30), desc = (JRS_AR.text_7c053af056c30005), tier = "Promising" },
        [15] = { name = (JRS_AR.text_1f4dc72ef6196c52), desc = (JRS_AR.text_5415511d63b7ff72), tier = "Established" },
        [20] = { name = (JRS_AR.text_bc99fa287cb246df), desc = (JRS_AR.text_da2fcefb001e41a8), tier = "Distinguished" },
    },
    fighter = {
        label = (JRS_AR.text_2aeb55ac6518a869),
        [5]  = { name = (JRS_AR.text_5ef7e37323bc8ac6), desc = (JRS_AR.text_e0a5877e23dc6105), tier = "Novice" },
        [10] = { name = (JRS_AR.text_40af64e95a385fa5), desc = (JRS_AR.text_5d82cf44572a15e4), tier = "Promising" },
        [15] = { name = (JRS_AR.text_7d26abe9c8615d73), desc = (JRS_AR.text_e5abb5c5ca08c53e), tier = "Established" },
        [20] = { name = (JRS_AR.text_3ff3e97c51453699), desc = (JRS_AR.text_311e42c7b79d1bc3), tier = "Distinguished" },
    },
    freelance = {
        label = (JRS_AR.text_4f3f3f4da838f526),
        [5]  = { name = (JRS_AR.text_7c16f2190fa8b017), desc = (JRS_AR.text_f18c2bf502d2aa6b), tier = "Novice" },
        [10] = { name = (JRS_AR.text_f50a0931439d3433), desc = (JRS_AR.text_b7e619be0a819bb7), tier = "Promising" },
        [15] = { name = (JRS_AR.text_6e549fb03438f943), desc = (JRS_AR.text_75dc8c8d8c3dfb55), tier = "Established" },
        [20] = { name = (JRS_AR.text_f09f719fcc68a704), desc = (JRS_AR.text_800b69d3c5db435a), tier = "Distinguished" },
    },
}
end

-- Source section: config/economy.lua
do
-- ============================================================================
-- jrs_core — CENTRALIZED MASTER ECONOMY CONFIGURATION
-- ============================================================================
-- All scripts should reference this central matrix for item prices, job base
-- payouts, money sinks, economic tiers, and anti-exploit threshold multipliers.
-- ============================================================================

Config = Config or {}
Config.Economy = Config.Economy or {}

-- Core Economic System Enable Flag
Config.Economy.Enabled = true

-- Master Scarcity Multipliers (1899 Realism & Scarcity Philosophy)
-- Payouts routed through getCoreApi().AddReward(...) or AddJobXP(...) use these multipliers.
-- Everyday activities pay in modest cents; wealth accumulation is deliberate and hard-earned.
Config.Economy.RewardMultiplier = 0.70   -- Gameplay cash payouts scaled to 35%
Config.Economy.GoldMultiplier   = 0.50   -- Gold rewards scaled to 50%
Config.Economy.XpMultiplier     = 1.00   -- XP progression multiplier
Config.Economy.MinReward        = 0.05   -- Floor minimum for fractional earnings (5 cents)

-- Default Store Sell Margin (Prevents Shop Arbitrage)
-- Players selling items back to stores/butchers receive between 35% and 45% of buying value
Config.Economy.DefaultSellMargin = 0.40

-- ============================================================================
-- 1. ECONOMIC TIERS & HOURLY EARNING TARGETS (1899 Cents Scale)
-- ============================================================================
Config.Economy.Tiers = {
    [1] = { name = "Tier 1: Survival",     minHourly = 4.00,   maxHourly = 9.00,   targetPer10Min = 1.00 },
    [2] = { name = "Tier 2: Established",  minHourly = 12.00,  maxHourly = 25.00,  targetPer10Min = 3.00 },
    [3] = { name = "Tier 3: Professional", minHourly = 30.00,  maxHourly = 55.00,  targetPer10Min = 7.00 },
    [4] = { name = "Tier 4: End Game",     minHourly = 65.00,  maxHourly = 120.00, targetPer10Min = 15.00 },
}

-- ============================================================================
-- 2. MASTER ITEM PRICE CATALOG (Centralized Store & Crafting Reference)
-- ============================================================================
-- Everyday survival items cost mere cents, keeping basic needs accessible.
-- Durable weapons and luxury assets remain expensive goals.
Config.Economy.ItemPrices = {
    -- Food & Consumables (Pennies & Cents)
    ["bread"]               = { buy = 0.20,  sell = 0.08, category = "Food" },
    ["stew"]                = { buy = 0.45,  sell = 0.18, category = "Food" },
    ["canned_beans"]        = { buy = 0.25,  sell = 0.10, category = "Food" },
    ["salted_meat"]         = { buy = 0.50,  sell = 0.20, category = "Food" },
    ["cooked_meat"]         = { buy = 0.70,  sell = 0.28, category = "Food" },

    -- Drinks (Accessible Cents)
    ["water"]               = { buy = 0.10,  sell = 0.04, category = "Drinks" },
    ["consumable_coffee"]   = { buy = 0.20,  sell = 0.08, category = "Drinks" },
    ["beer"]                = { buy = 0.35,  sell = 0.12, category = "Drinks" },
    ["wine"]                = { buy = 1.25,  sell = 0.50, category = "Drinks" },
    ["whiskey"]             = { buy = 2.00,  sell = 0.80, category = "Drinks" },
    ["moonshine"]           = { buy = 4.50,  sell = 2.00, category = "Drinks" },

    -- Medical Supplies
    ["bandage"]             = { buy = 0.40,  sell = 0.15, category = "Medical" },
    ["health_tonic"]        = { buy = 1.50,  sell = 0.60, category = "Medical" },
    ["miracle_tonic"]       = { buy = 3.50,  sell = 1.40, category = "Medical" },
    ["snake_oil"]           = { buy = 1.80,  sell = 0.70, category = "Medical" },
    ["revive_medicine"]     = { buy = 5.00,  sell = 2.00, category = "Medical" },

    -- Tools & Equipment (Balanced Initial Investments)
    ["pickaxe"]             = { buy = 5.50,  sell = 2.00, category = "Tools" },
    ["axe"]                 = { buy = 4.50,  sell = 1.60, category = "Tools" },
    ["fishing_rod"]         = { buy = 7.50,  sell = 2.80, category = "Tools" },
    ["bucket"]              = { buy = 1.50,  sell = 0.50, category = "Tools" },
    ["wateringccan"]        = { buy = 2.25,  sell = 0.80, category = "Tools" },
    ["lockpick"]            = { buy = 12.00, sell = 4.00, category = "Tools" },

    -- Ammunition (Cents per Box)
    ["ammo_revolver"]       = { buy = 0.35,  sell = 0.12, category = "Ammunition" },
    ["ammo_pistol"]         = { buy = 0.35,  sell = 0.12, category = "Ammunition" },
    ["ammo_repeater"]       = { buy = 0.35,  sell = 0.12, category = "Ammunition" },
    ["ammo_rifle"]          = { buy = 0.40,  sell = 0.15, category = "Ammunition" },
    ["ammo_shotgun"]        = { buy = 0.40,  sell = 0.15, category = "Ammunition" },

    -- Weapons (Official RDO Catalogue Prices)
    ["weapon_revolver_cattleman"] = { buy = 50.00,  sell = 20.00, category = "Weapons" },
    ["weapon_revolver_schofield"] = { buy = 192.00, sell = 75.00, category = "Weapons" },
    ["weapon_repeater_carbine"]   = { buy = 90.00,  sell = 36.00, category = "Weapons" },
    ["weapon_repeater_winchester"]= { buy = 348.00, sell = 140.00,category = "Weapons" },
    ["weapon_rifle_boltaction"]   = { buy = 216.00, sell = 85.00, category = "Weapons" },
    ["weapon_shotgun_doublebarrel"]= { buy = 185.00,sell = 75.00, category = "Weapons" },

    -- Farming Seeds & Inputs (Cents)
    ["cornseed"]           = { buy = 0.08,  sell = 0.03, category = "Farming" },
    ["wheat_seed"]          = { buy = 0.10,  sell = 0.04, category = "Farming" },
    ["carrot_seed"]         = { buy = 0.12,  sell = 0.05, category = "Farming" },
    ["tobacco_seed"]        = { buy = 0.30,  sell = 0.10, category = "Farming" },
    ["fertilizer"]          = { buy = 0.25,  sell = 0.08, category = "Farming" },

    -- Harvested Crops (Pennies to Cents Earnings)
    ["corn"]                = { buy = 0.35,  sell = 0.18, category = "Farming" },
    ["wheat"]               = { buy = 0.45,  sell = 0.22, category = "Farming" },
    ["carrot"]              = { buy = 0.40,  sell = 0.20, category = "Farming" },
    ["tobacco"]             = { buy = 1.10,  sell = 0.60, category = "Farming" },

    -- Mining Ores & Processed Materials (Modest Cents)
    ["coal"]                = { buy = 0.35,  sell = 0.15, category = "Mining" },
    ["copper_ore"]          = { buy = 0.60,  sell = 0.25, category = "Mining" },
    ["iron_ore"]            = { buy = 0.85,  sell = 0.38, category = "Mining" },
    ["silver_ore"]          = { buy = 2.50,  sell = 1.25, category = "Mining" },
    ["gold_nugget"]         = { buy = 6.00,  sell = 3.00, category = "Mining" },
    ["iron_ingot"]          = { buy = 2.25,  sell = 1.10, category = "Mining" },
    ["gold_bar"]            = { buy = 50.00, sell = 25.00,category = "Mining" },

    -- Animal Pelts & Carcasses (Butcher Trade)
    ["pelt_poor"]           = { buy = 0.75,  sell = 0.35, category = "Hunting" },
    ["pelt_good"]           = { buy = 1.75,  sell = 0.90, category = "Hunting" },
    ["pelt_perfect"]        = { buy = 4.00,  sell = 2.10, category = "Hunting" },
    ["carcass_deer"]        = { buy = 4.50,  sell = 2.25, category = "Hunting" },
    ["carcass_bear"]        = { buy = 15.00, sell = 7.50, category = "Hunting" },
    ["alligator_skin"]      = { buy = 6.50,  sell = 3.50, category = "Hunting" },
}

-- ============================================================================
-- 3. JOB BASE PAYOUT & EXP FORMULAS (Cents Scale)
-- ============================================================================
Config.Economy.JobBaseRates = {
    ["farmer"]      = { basePay = 0.20, levelBonus = 0.02, tier = 1, baseXP = 15 },
    ["miner"]       = { basePay = 0.35, levelBonus = 0.04, tier = 2, baseXP = 25 },
    ["hunter"]      = { basePay = 0.45, levelBonus = 0.05, tier = 2, baseXP = 30 },
    ["lumberjack"]  = { basePay = 0.25, levelBonus = 0.03, tier = 1, baseXP = 20 },
    ["fisher"]      = { basePay = 0.20, levelBonus = 0.03, tier = 1, baseXP = 18 },
    ["bounty"]      = { basePay = 5.00, levelBonus = 0.50, tier = 3, baseXP = 100 },
    ["delivery"]    = { basePay = 3.50, levelBonus = 0.30, tier = 2, baseXP = 50 },
    ["police"]      = { salary  = 12.00,arrestBonus = 3.0, tier = 2, baseXP = 40 },
    ["doctor"]      = { feeShare= 0.70, reviveBonus = 2.0, tier = 2, baseXP = 35 },
    ["blacksmith"]  = { basePay = 1.25, levelBonus = 0.10, tier = 3, baseXP = 45 },
    ["trash"]       = { basePay = 0.25, levelBonus = 0.03, tier = 1, baseXP = 25 },
}

-- ============================================================================
-- 4. MONEY SINKS & ONGOING SYSTEM EXPENSES
-- ============================================================================
Config.Economy.MoneySinks = {
    -- Horse & Stable
    StableFeeDaily          = 1.50,   -- Daily maintenance per owned horse
    HorseReviveFee          = 15.00,  -- Cost to recover fallen horse at stable

    -- Housing & Real Estate
    PropertyTaxWeeklyRate   = 0.015,  -- 1.5% weekly property tax rate based on purchase value
    HousingUpkeepBase       = 5.00,   -- Weekly baseline maintenance fee

    -- Medical & Healthcare
    DoctorReviveBaseFee     = 10.00,  -- Base doctor revive/respawn fee
    DoctorRevivePercentCap  = 0.02,   -- Max 2% of player cash on hand for revive

    -- Banking & Financial
    BankWireTransferFee     = 1.00,   -- Flat fee per wire transaction
    BankWirePercentFee      = 0.01,   -- 1% fee on large transfers

    -- Repair & Maintenance
    ToolDurabilityRepairPer = 0.05,   -- $0.05 per 1% tool durability restored
    WeaponCleaningKitCost   = 3.50,   -- Cost for gun oil / cleaning supplies
}

-- ============================================================================
-- 5. CRIME & OUTLAW BALANCING
-- ============================================================================
Config.Economy.Crime = {
    HouseRobberyRewardMin   = 15.00,
    HouseRobberyRewardMax   = 45.00,
    StoreRobberyRewardMin   = 40.00,
    StoreRobberyRewardMax   = 110.00,
    BankRobberyRewardMin    = 250.00,
    BankRobberyRewardMax    = 600.00,
    TrainRobberyRewardMin   = 200.00,
    TrainRobberyRewardMax   = 500.00,

    -- Crime Cooldowns (Minutes)
    HouseRobberyCooldown    = 20,
    StoreRobberyCooldown    = 30,
    BankRobberyCooldown     = 60,
    TrainRobberyCooldown    = 45,

    -- Outlaw Equipment Costs
    DynamiteCost            = 40.00,
    LockpickCost            = 25.00,
}

-- ============================================================================
-- 6. ANTI-INFLATION & TRANSACTION AUDIT THRESHOLDS
-- ============================================================================
Config.Economy.AntiExploit = {
    MaxTransactionSingleVal = 2000.00, -- Single transaction flag threshold
    MaxCashTransferPerMin   = 500.00,  -- Cash drop/transfer rate limit
    MaxJobPayoutPerMin      = 150.00,  -- Maximum total job payouts permitted per minute
    AuditLogConsoleAlert    = true,    -- Log large transactions to server log
}

-- ============================================================================
-- 7. STARTER ORIGINS & CHARACTER BACKGROUND SELECTION
-- ============================================================================
Config.Economy.StarterOrigins = {
    Enabled = true,
    Origins = {
        ["hunter"] = {
            id = "hunter",
            label = (JRS_AR.text_37357aa3113d67bb),
            description = (JRS_AR.text_b274403807d753fc),
            money = 15.00,
            items = { { item = "Bread", count = 2 }, { item = "water", count = 2 }, { item = "p_crawdad01x", count = 3 } },
            jobXP = { job = "hunter", xp = 100 }
        },
        ["farmer"] = {
            id = "farmer",
            label = (JRS_AR.text_3d0abd1506cad25c),
            description = (JRS_AR.text_cbf68176cc9d579e),
            money = 15.00,
            items = { { item = "Bread", count = 2 }, { item = "water", count = 2 }, { item = "cornseed", count = 5 }, { item = "wateringccan", count = 1 } },
            jobXP = { job = "farmer", xp = 100 }
        },
        ["miner"] = {
            id = "miner",
            label = (JRS_AR.text_fc351fb2213802cf),
            description = (JRS_AR.text_fc969c749b285aa9),
            money = 15.00,
            items = { { item = "Bread", count = 2 }, { item = "water", count = 2 }, { item = "pickaxe", count = 1 } },
            jobXP = { job = "miner", xp = 100 }
        },
        ["outlaw"] = {
            id = "outlaw",
            label = (JRS_AR.text_d293b582e80db046),
            description = (JRS_AR.text_80a011c4eab9971f),
            money = 15.00,
            items = { { item = "Bread", count = 2 }, { item = "water", count = 2 }, { item = "whiskey", count = 1 }, { item = "lockpick", count = 1 } },
            jobXP = { job = "bounty", xp = 100 }
        },
        ["trader"] = {
            id = "trader",
            label = (JRS_AR.text_a8bd21117a485511),
            description = (JRS_AR.text_274c00f61c4df947),
            money = 15.00,
            items = { { item = "Bread", count = 3 }, { item = "water", count = 3 }, { item = "consumable_coffee", count = 1 } },
            jobXP = { job = "delivery", xp = 100 }
        },
        ["laborer"] = {
            id = "laborer",
            label = (JRS_AR.text_80bc4cb93345b904),
            description = (JRS_AR.text_9fe3c6f26433c5f8),
            money = 15.00,
            items = { { item = "Bread", count = 3 }, { item = "water", count = 3 } },
            coreXP = 50
        }
    }
}
end

-- Source section: config/taxes.lua
do
-- ============================================================================
-- jrs_core — CENTRALIZED MASTER TAXATION CONFIGURATION
-- ============================================================================
-- All scripts reference this central matrix for sales tax, property tax,
-- business tax, horse/luxury tax, service tax, transfer tax, and tax debt limits.
-- ============================================================================

Config = Config or {}
Config.Taxes = Config.Taxes or {}

-- Master Taxation System Enable Flag
Config.Taxes.Enabled = true

-- Destination of Tax Revenue:
-- 'sink' = 100% removed/destroyed from economy (Anti-Inflation Default)
-- 'treasury' = Deposited into central government account if enabled
Config.Taxes.Destination = "sink"

-- ============================================================================
-- 1. TAX CATEGORIES & RATES
-- ============================================================================
Config.Taxes.Categories = {
    -- Sales Tax: Consumer store & merchant purchases
    Sales = {
        enabled = true,
        rate = 0.03,            -- 3% Sales Tax on store purchases
        minTax = 0.01,          -- Minimum 1 cent tax
        includeInDisplay = true -- Communicate Base, Tax, and Total in UI
    },

    -- Property Tax: Real estate acquisition & weekly ownership tax
    Property = {
        enabled = true,
        purchaseRate = 0.02,    -- 2% tax on property purchase price
        weeklyRate = 0.015,     -- 1.5% weekly property ownership tax
        gracePeriodDays = 7,    -- 7 days grace period before debt accumulates
        maxDebtCap = 500.00,    -- Maximum unpaid tax debt cap before restriction
        lateFeeRate = 0.02,     -- 2% late fee on unpaid tax debt
    },

    -- Business Tax: Commercial business net profit tax
    Business = {
        enabled = true,
        rate = 0.04,            -- 4% tax on NET profit (operating expenses exempt)
        minProfitThreshold = 100.00, -- Minimum profit required before tax triggers
        deductExpenses = true   -- Deduct wages and supply costs before taxing
    },

    -- Horse & Stable Tax: Mount ownership & luxury animals
    Horse = {
        enabled = true,
        purchaseRate = 0.03,    -- 3% base horse sales tax
        luxuryThreshold = 500.00, -- Purchases above $500 trigger luxury rate
        luxuryRate = 0.05,      -- 5% tax on portion exceeding threshold
    },

    -- Service Tax: Paid services (Doctors, Barbers, Customizations, Repairs)
    Service = {
        enabled = true,
        rate = 0.03,            -- 3% Service Tax on paid services
        minTax = 0.05,
    },

    -- Transfer Tax: Large bank wire and player-to-player transfers
    Transfer = {
        enabled = true,
        threshold = 500.00,     -- Transfers above $500 trigger transfer tax
        rate = 0.01,            -- 1% transfer tax on large wire transactions
        maxTax = 50.00,         -- Maximum $50 transfer tax cap
        payor = "sender"        -- "sender" or "recipient" pays tax
    },

    -- Luxury Tax: General high-value luxury purchases
    Luxury = {
        enabled = true,
        threshold = 1000.00,    -- Purchases above $1,000 trigger general luxury tax
        rate = 0.05,            -- 5% tax on amount exceeding threshold
    }
}

-- ============================================================================
-- 2. TAX EXEMPTIONS (100% EXEMPT FROM TAXATION)
-- ============================================================================
Config.Taxes.Exemptions = {
    -- Job labor payouts are 100% tax exempt to protect beginner progression
    TaxJobSalaries = false,

    -- XP gains and level rewards are non-monetary and 100% tax exempt
    TaxXpRewards = false,

    -- Starter cash and starter equipment are 100% tax exempt
    TaxStarterAssets = false,

    -- System refunds and reversal transactions are 100% tax exempt
    TaxRefunds = false,

    -- Exempt jobs (e.g. Police on duty, Doctors on duty, Government officials)
    ExemptJobs = {
        ["police"] = true,
        ["doctor"] = true,
        ["government"] = true
    }
}

-- ============================================================================
-- 3. AUDIT LEDGER & RECEIPT SETTINGS
-- ============================================================================
Config.Taxes.Ledger = {
    LogToDatabase = true,       -- Record all tax receipts in jrs_tax_ledger
    ReceiptPrefix = "TX-",      -- Receipt ID prefix (e.g. TX-000123)
    ConsoleAuditAlert = false,  -- Console log high-value taxes
}
end

-- Source section: config/inputwheel.lua
do
Config.InputWheel = {
    Enabled = true,
    Debug = false,

    -- The native quick-select wheel maps SPACE to INPUT_QUICK_SHORTCUT_ABILITIES_MENU.
    -- jrs_core does not use Rockstar's shortcut-abilities sub-menu, and opening it can
    -- leave hud_quick_select stuck. Block only that wheel-specific action; normal SPACE
    -- (jump / prompts) remains untouched outside the wheel.
    DisableSpaceAbilitiesShortcut = true,
    SpaceAbilitiesControlHash = 0x9CC7A1A4,
    Notify = {
        Enabled = true,
        Event = 'jrs_core:sendAdvancedRightNotification',
        Title = 'Used:',
        Icon = 'inventory_items',
        Color = 'COLOR_WHITE',
        Duration = 5000,
        ShowAmount = true,
    },
    Sync = {
        RequestOnClientStartDelayMs = 3000,
        UseCooldownMs = 350,
        ServerPollMs = 2000,
        RequestAfterUseMs = 900,
    },
    WheelItems = {
        -- Fresh Water & Non-Alcoholic Drinks (Mapped to single-slot stamina restoratives / provisions, NEVER multi-slot tonics)
        water = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Fresh Water" },
        Water = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Fresh Water" },
        consumable_water = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Fresh Water" },
        clean_water_bottle = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Clean Water Bottle" },
        Clean_Water_Bottle = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Clean Water Bottle" },
        water_bottle = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Water Bottle" },
        Water_Bottle = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Water Bottle" },
        waterbottle = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Water Bottle" },
        WaterBottle = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Water Bottle" },
        consumable_raspberrywater = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Berry Water" },

        -- Coffee, Teas & Milks (Mapped to Stamina slot restoratives and provisions - no multi-slot duplicates)
        consumable_coffee = { nativeName = "consumable_restorative", useAmount = 1, notifyText = "Coffee" },
        coffee = { nativeName = "consumable_restorative", useAmount = 1, notifyText = "Coffee" },
        Coffee = { nativeName = "consumable_restorative", useAmount = 1, notifyText = "Coffee" },
        consumable_chocolatecoffee = { nativeName = "consumable_potent_restorative", useAmount = 1, notifyText = "Chocolate Coffee" },
        consumable_coffeecake = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Coffee Cake" },
        ginsengtea = { nativeName = "consumable_special_medicine", useAmount = 1, notifyText = "Ginseng Tea" },
        milk = { nativeName = "consumable_cheese_wedge", useAmount = 1, notifyText = "Fresh Milk" },
        a_milk = { nativeName = "consumable_cheese_wedge", useAmount = 1, notifyText = "Fresh Milk" },
        consumable_milk = { nativeName = "consumable_cheese_wedge", useAmount = 1, notifyText = "Fresh Milk" },

        -- Authentic RDO Alcohol & Moonshines
        beer = { nativeName = "consumable_rum", useAmount = 1, notifyText = "Beer" },
        consumable_beer = { nativeName = "consumable_rum", useAmount = 1, notifyText = "Beer" },
        whiskey = { nativeName = "consumable_whiskey", useAmount = 1, notifyText = "Whiskey" },
        whisky = { nativeName = "consumable_whiskey", useAmount = 1, notifyText = "Whiskey" },
        consumable_whiskey = { nativeName = "consumable_whiskey", useAmount = 1, notifyText = "Whiskey" },
        consumable_whiskey_used = { nativeName = "consumable_whiskey_used", useAmount = 1, notifyText = "Whiskey" },
        moonshine = { nativeName = "consumable_moonshine", useAmount = 1, notifyText = "Moonshine" },
        consumable_moonshine = { nativeName = "consumable_moonshine", useAmount = 1, notifyText = "Moonshine" },
        moonshineapple = { nativeName = "consumable_moonshine", useAmount = 1, notifyText = "Apple Moonshine" },
        moonshineraspberryp = { nativeName = "consumable_moonshine", useAmount = 1, notifyText = "Raspberry Moonshine" },
        wildCiderMoonshine = { nativeName = "consumable_moonshine", useAmount = 1, notifyText = "Wild Cider Moonshine" },
        tropicalPunchMoonshine = { nativeName = "consumable_moonshine", useAmount = 1, notifyText = "Tropical Punch Moonshine" },
        raspberryale = { nativeName = "consumable_rum", useAmount = 1, notifyText = "Raspberry Ale" },
        gin = { nativeName = "consumable_gin", useAmount = 1, notifyText = "Gin" },
        consumable_gin = { nativeName = "consumable_gin", useAmount = 1, notifyText = "Gin" },
        consumable_gin_used = { nativeName = "consumable_gin_used", useAmount = 1, notifyText = "Gin" },
        rum = { nativeName = "consumable_rum", useAmount = 1, notifyText = "Rum" },
        consumable_rum = { nativeName = "consumable_rum", useAmount = 1, notifyText = "Rum" },
        consumable_rum_used = { nativeName = "consumable_rum_used", useAmount = 1, notifyText = "Rum" },
        brandy = { nativeName = "consumable_brandy", useAmount = 1, notifyText = "Brandy" },
        consumable_brandy = { nativeName = "consumable_brandy", useAmount = 1, notifyText = "Brandy" },
        consumable_brandy_used = { nativeName = "consumable_brandy_used", useAmount = 1, notifyText = "Brandy" },
        wine = { nativeName = "consumable_brandy", useAmount = 1, notifyText = "Wine" },
        consumable_wine = { nativeName = "consumable_brandy", useAmount = 1, notifyText = "Wine" },
        vodka = { nativeName = "consumable_whiskey", useAmount = 1, notifyText = "Vodka" },
        tequila = { nativeName = "consumable_whiskey", useAmount = 1, notifyText = "Tequila" },
        consumable_tequila = { nativeName = "consumable_whiskey", useAmount = 1, notifyText = "Tequila Bottle" },

        -- Apples, Peaches & Fresh Produce
        apple = { nativeName = "consumable_apple", useAmount = 1, notifyText = "Fresh Apple" },
        Applee = { nativeName = "consumable_apple", useAmount = 1, notifyText = "Fresh Apple" },
        golden_apple = { nativeName = "consumable_apple", useAmount = 1, notifyText = "Golden Apple" },
        consumable_apple = { nativeName = "consumable_apple", useAmount = 1, notifyText = "Fresh Apple" },
        peach = { nativeName = "consumable_peach", useAmount = 1, notifyText = "Fresh Peach" },
        consumable_peach = { nativeName = "consumable_peach", useAmount = 1, notifyText = "Fresh Peach" },
        orangees = { nativeName = "consumable_peach", useAmount = 1, notifyText = "Fresh Orange" },
        Creekplum = { nativeName = "consumable_peach", useAmount = 1, notifyText = "Creek Plum" },
        consumable_pear = { nativeName = "consumable_pear", useAmount = 1, notifyText = "Pear" },
        carrot = { nativeName = "consumable_carrot", useAmount = 1, notifyText = "Carrot" },
        carrots = { nativeName = "consumable_carrot", useAmount = 1, notifyText = "Carrot" },
        consumable_carrot = { nativeName = "consumable_carrot", useAmount = 1, notifyText = "Carrot" },
        corn = { nativeName = "consumable_corn", useAmount = 1, notifyText = "Corn" },
        consumable_corn = { nativeName = "consumable_corn", useAmount = 1, notifyText = "Corn" },
        consumable_beets = { nativeName = "consumable_beets", useAmount = 1, notifyText = "Beets" },
        potato = { nativeName = "consumable_beets", useAmount = 1, notifyText = "Potato" },
        consumable_celery = { nativeName = "consumable_celery", useAmount = 1, notifyText = "Celery" },
        consumable_tomato = { nativeName = "consumable_apple", useAmount = 1, notifyText = "Fresh Tomato" },
        grapes = { nativeName = "consumable_herb_black_berry", useAmount = 1, notifyText = "Fresh Grapes" },
        consumable_fruitsalad = { nativeName = "consumable_peaches_can", useAmount = 1, notifyText = "Fruit Salad" },
        consumable_veggies = { nativeName = "consumable_corn", useAmount = 1, notifyText = "Cooked Vegetables" },

        -- RDO Canned Provisions
        consumable_apricots_can = { nativeName = "consumable_apricots_can", useAmount = 1, notifyText = "Canned Apricots" },
        consumable_baked_beans_can = { nativeName = "consumable_baked_beans_can", useAmount = 1, notifyText = "Baked Beans" },
        beans = { nativeName = "consumable_baked_beans_can", useAmount = 1, notifyText = "Baked Beans" },
        canned_beans = { nativeName = "consumable_baked_beans_can", useAmount = 1, notifyText = "Baked Beans" },
        consumable_cornedbeef_can = { nativeName = "consumable_cornedbeef_can", useAmount = 1, notifyText = "Corned Beef" },
        consumable_salmon_can = { nativeName = "consumable_salmon_can", useAmount = 1, notifyText = "Canned Salmon" },
        consumable_peaches_can = { nativeName = "consumable_peaches_can", useAmount = 1, notifyText = "Canned Peaches" },
        consumable_sweet_corn_can = { nativeName = "consumable_sweet_corn_can", useAmount = 1, notifyText = "Canned Sweet Corn" },
        consumable_strawberries_can = { nativeName = "consumable_strawberries_can", useAmount = 1, notifyText = "Canned Strawberries" },
        consumable_pineapples_can = { nativeName = "consumable_pineapples_can", useAmount = 1, notifyText = "Canned Pineapples" },
        consumable_peas_can = { nativeName = "consumable_peas_can", useAmount = 1, notifyText = "Canned Peas" },
        consumable_kidneybeans_can = { nativeName = "consumable_kidneybeans_can", useAmount = 1, notifyText = "Kidney Beans" },
        kidneybeans = { nativeName = "consumable_kidneybeans_can", useAmount = 1, notifyText = "Kidney Beans" },

        -- Dry Goods, Rations, Breads & Sweets
        bread = { nativeName = "consumable_bread_chunk", useAmount = 1, notifyText = "Bread" },
        Bread = { nativeName = "consumable_bread_chunk", useAmount = 1, notifyText = "Bread" },
        consumable_bread = { nativeName = "consumable_bread_chunk", useAmount = 1, notifyText = "Bread" },
        consumable_bread_chunk = { nativeName = "consumable_bread_chunk", useAmount = 1, notifyText = "Bread Chunk" },
        consumable_bread_roll = { nativeName = "consumable_bread_roll", useAmount = 1, notifyText = "Bread Roll" },
        consumable_biscuit_box = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Assorted Biscuits" },
        consumable_poundcake = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Pound Cake" },
        consumable_crumbcake = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Crumb Cake" },
        consumable_cupcake = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Cupcake" },
        consumable_grapejelly = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Grape Jelly" },
        crackers = { nativeName = "consumable_crackers", useAmount = 1, notifyText = "Crackers" },
        consumable_crackers = { nativeName = "consumable_crackers", useAmount = 1, notifyText = "Crackers" },
        cheese = { nativeName = "consumable_cheese_wedge", useAmount = 1, notifyText = "Cheese" },
        consumable_cheese_wedge = { nativeName = "consumable_cheese_wedge", useAmount = 1, notifyText = "Cheese Wedge" },
        butter = { nativeName = "consumable_cheese_wedge", useAmount = 1, notifyText = "Butter" },
        a_egg = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Fresh Egg" },
        egg = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Fresh Egg" },
        boiled_egg = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Boiled Egg" },
        boiledegg = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Boiled Egg" },
        consumable_oat_cakes = { nativeName = "consumable_oat_cakes", useAmount = 1, notifyText = "Oatcakes" },
        jerky = { nativeName = "consumable_jerky", useAmount = 1, notifyText = "Salted Beef Jerky" },
        consumable_jerky = { nativeName = "consumable_jerky", useAmount = 1, notifyText = "Salted Beef Jerky" },
        consumable_jerky_venison = { nativeName = "consumable_jerky_venison", useAmount = 1, notifyText = "Salted Venison Jerky" },
        consumable_game = { nativeName = "consumable_jerky", useAmount = 1, notifyText = "Jerkied Game Meat" },
        consumable_offal = { nativeName = "consumable_offal", useAmount = 1, notifyText = "Offal" },
        Chocolate = { nativeName = "consumable_chocolate_bar", useAmount = 1, notifyText = "Chocolate Bar" },
        consumable_chocolate = { nativeName = "consumable_chocolate_bar", useAmount = 1, notifyText = "Chocolate Bar" },
        consumable_chocolate_bar = { nativeName = "consumable_chocolate_bar", useAmount = 1, notifyText = "Chocolate Bar" },
        consumable_chocolatecake = { nativeName = "consumable_chocolate_bar", useAmount = 1, notifyText = "Chocolate Cake" },
        consumable_candy_bag = { nativeName = "consumable_candy_bag", useAmount = 1, notifyText = "Candy Bag" },
        consumable_caramel = { nativeName = "consumable_candy_bag", useAmount = 1, notifyText = "Caramel" },
        consumable_peppermint = { nativeName = "consumable_peppermint", useAmount = 1, notifyText = "Peppermint" },
        consumable_sugarcube = { nativeName = "consumable_sugarcube", useAmount = 1, notifyText = "Sugar Cube" },
        honey = { nativeName = "consumable_sugarcube", useAmount = 1, notifyText = "Raw Honey" },
        apiary_honey = { nativeName = "consumable_sugarcube", useAmount = 1, notifyText = "Raw Honey" },
        apiary_honey2 = { nativeName = "consumable_sugarcube", useAmount = 1, notifyText = "Quality Honey" },
        apiary_honey3 = { nativeName = "consumable_sugarcube", useAmount = 1, notifyText = "Premium Honey" },

        -- Saloon Meals, Steaks & Prepared Dishes
        steak = { nativeName = "consumable_meat_prime_beef_cooked", useAmount = 1, notifyText = "Steak" },
        steakeggs = { nativeName = "consumable_meat_big_game_cooked", useAmount = 1, notifyText = "Steak and Eggs" },
        steakveg = { nativeName = "consumable_meat_game_cooked", useAmount = 1, notifyText = "Steak with Veggies" },
        sausage = { nativeName = "consumable_meat_tender_pork_cooked", useAmount = 1, notifyText = "Sausage" },
        shrimps = { nativeName = "consumable_meat_crustacean_cooked", useAmount = 1, notifyText = "Deluxe Shrimp Stew" },
        consumable_chickenpie = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Chicken Pie" },
        consumable_steakpie = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Steak Pie" },
        consumable_peachcobbler = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Peach Cobbler" },
        trayoffood = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Saloon Food Tray" },
        vegstew = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Vegetable Stew" },
        consumable_meat_greavy = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Hearty Meat Stew" },
        consumable_crafted_super_meal = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Camp Stew" },
        special_camp_stew = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Camp Stew" },
        cowboy_feast = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Cowboy Feast" },
        consumable_breakfast = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Breakfast" },

        -- Plain Cooked Meats & Fish (Campfire)
        consumable_big_game_meat_cooked = { nativeName = "consumable_big_game_meat_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Big Game Meat" },
        consumable_game_meat_cooked = { nativeName = "consumable_game_meat_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Game Meat" },
        consumable_prime_beef_cooked = { nativeName = "consumable_prime_beef_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Prime Beef" },
        consumable_tender_pork_cooked = { nativeName = "consumable_tender_pork_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Tender Pork" },
        consumable_gristly_mutton_cooked = { nativeName = "consumable_gristly_mutton_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Gristly Mutton" },
        consumable_mature_venison_cooked = { nativeName = "consumable_mature_venison_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Mature Venison" },
        consumable_crustacean_meat_cooked = { nativeName = "consumable_crustacean_meat_mint_cooked", useAmount = 1, notifyText = "Cooked Crustacean Meat" },
        consumable_flakey_fish_cooked = { nativeName = "consumable_flakey_fish_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Flakey Fish" },
        consumable_succulent_fish_cooked = { nativeName = "consumable_succulent_fish_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Succulent Fish" },
        consumable_plump_bird_cooked = { nativeName = "consumable_plump_bird_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Plump Bird" },
        consumable_exotic_bird_cooked = { nativeName = "consumable_exotic_bird_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Exotic Bird" },
        consumable_salmon = { nativeName = "consumable_meat_flakey_fish_cooked", useAmount = 1, notifyText = "Dried Salmon" },
        consumable_trout = { nativeName = "consumable_meat_succulent_fish_cooked", useAmount = 1, notifyText = "Cooked Trout" },
        consumable_bluegil = { nativeName = "consumable_meat_flakey_fish_cooked", useAmount = 1, notifyText = "Dried Bluegill" },
        fishmeat = { nativeName = "consumable_meat_flakey_fish_cooked", useAmount = 1, notifyText = "Cooked Fish" },
        Gamey_Meat = { nativeName = "consumable_meat_game_cooked", useAmount = 1, notifyText = "Gamey Meat" },
        Pork_Meat = { nativeName = "consumable_meat_tender_pork_cooked", useAmount = 1, notifyText = "Pork Meat" },
        pork = { nativeName = "consumable_meat_tender_pork_cooked", useAmount = 1, notifyText = "Pork" },
        Mutton = { nativeName = "consumable_meat_gristly_mutton_cooked", useAmount = 1, notifyText = "Mutton" },
        legendary_onwolf_meat = { nativeName = "consumable_meat_big_game_cooked", useAmount = 1, notifyText = "Wolf Roast" },
        meat = { nativeName = "consumable_game_meat_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Meat" },
        raw_meat = { nativeName = "consumable_game_meat_wild_mint_cooked", useAmount = 1, notifyText = "Meat" },
        cookedpork = { nativeName = "consumable_tender_pork_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Pork" },
        cookedbird = { nativeName = "consumable_plump_bird_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Bird" },
        cookedsmallgame = { nativeName = "consumable_game_meat_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Small Game" },
        cookedbluegil = { nativeName = "consumable_flakey_fish_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Fish" },
        SaltedCookedBigGameMeat = { nativeName = "consumable_big_game_meat_wild_mint_cooked", useAmount = 1, notifyText = "Salted Cooked Big Game Meat" },

        -- Seasoned Cooked Meats (Oregano, Thyme, Wild Mint)
        consumable_big_game_meat_oregano_cooked = { nativeName = "consumable_big_game_meat_oregano_cooked", useAmount = 1, notifyText = "Oregano Big Game Meat" },
        consumable_big_game_meat_thyme_cooked = { nativeName = "consumable_big_game_meat_thyme_cooked", useAmount = 1, notifyText = "Thyme Big Game Meat" },
        consumable_big_game_meat_wild_mint_cooked = { nativeName = "consumable_big_game_meat_wild_mint_cooked", useAmount = 1, notifyText = "Mint Big Game Meat" },
        consumable_game_meat_oregano_cooked = { nativeName = "consumable_game_meat_oregano_cooked", useAmount = 1, notifyText = "Oregano Game Meat" },
        consumable_game_meat_thyme_cooked = { nativeName = "consumable_game_meat_thyme_cooked", useAmount = 1, notifyText = "Thyme Game Meat" },
        consumable_game_meat_wild_mint_cooked = { nativeName = "consumable_game_meat_wild_mint_cooked", useAmount = 1, notifyText = "Mint Game Meat" },
        consumable_prime_beef_oregano_cooked = { nativeName = "consumable_prime_beef_oregano_cooked", useAmount = 1, notifyText = "Oregano Prime Beef" },
        consumable_prime_beef_thyme_cooked = { nativeName = "consumable_prime_beef_thyme_cooked", useAmount = 1, notifyText = "Thyme Prime Beef" },
        consumable_prime_beef_wild_mint_cooked = { nativeName = "consumable_prime_beef_wild_mint_cooked", useAmount = 1, notifyText = "Mint Prime Beef" },
        consumable_tender_pork_oregano_cooked = { nativeName = "consumable_tender_pork_oregano_cooked", useAmount = 1, notifyText = "Oregano Tender Pork" },
        consumable_tender_pork_thyme_cooked = { nativeName = "consumable_tender_pork_thyme_cooked", useAmount = 1, notifyText = "Thyme Tender Pork" },
        consumable_tender_pork_wild_mint_cooked = { nativeName = "consumable_tender_pork_wild_mint_cooked", useAmount = 1, notifyText = "Mint Tender Pork" },
        consumable_gristly_mutton_oregano_cooked = { nativeName = "consumable_gristly_mutton_oregano_cooked", useAmount = 1, notifyText = "Oregano Mutton" },
        consumable_gristly_mutton_thyme_cooked = { nativeName = "consumable_gristly_mutton_thyme_cooked", useAmount = 1, notifyText = "Thyme Mutton" },
        consumable_gristly_mutton_wild_mint_cooked = { nativeName = "consumable_gristly_mutton_wild_mint_cooked", useAmount = 1, notifyText = "Mint Mutton" },
        consumable_mature_venison_oregano_cooked = { nativeName = "consumable_mature_venison_oregano_cooked", useAmount = 1, notifyText = "Oregano Venison" },
        consumable_mature_venison_thyme_cooked = { nativeName = "consumable_mature_venison_thyme_cooked", useAmount = 1, notifyText = "Thyme Venison" },
        consumable_mature_venison_wild_mint_cooked = { nativeName = "consumable_mature_venison_wild_mint_cooked", useAmount = 1, notifyText = "Mint Venison" },
        consumable_crustacean_meat_mint_cooked = { nativeName = "consumable_crustacean_meat_mint_cooked", useAmount = 1, notifyText = "Mint Crustacean" },
        consumable_crustacean_meat_oregano_cooked = { nativeName = "consumable_crustacean_meat_oregano_cooked", useAmount = 1, notifyText = "Oregano Crustacean" },
        consumable_crustacean_meat_thyme_cooked = { nativeName = "consumable_crustacean_meat_thyme_cooked", useAmount = 1, notifyText = "Thyme Crustacean" },
        consumable_flakey_fish_oregano_cooked = { nativeName = "consumable_flakey_fish_oregano_cooked", useAmount = 1, notifyText = "Oregano Fish" },
        consumable_flakey_fish_thyme_cooked = { nativeName = "consumable_flakey_fish_thyme_cooked", useAmount = 1, notifyText = "Thyme Fish" },
        consumable_flakey_fish_wild_mint_cooked = { nativeName = "consumable_flakey_fish_wild_mint_cooked", useAmount = 1, notifyText = "Mint Fish" },
        consumable_succulent_fish_oregano_cooked = { nativeName = "consumable_succulent_fish_oregano_cooked", useAmount = 1, notifyText = "Oregano Succulent Fish" },
        consumable_succulent_fish_thyme_cooked = { nativeName = "consumable_succulent_fish_thyme_cooked", useAmount = 1, notifyText = "Thyme Succulent Fish" },
        consumable_succulent_fish_wild_mint_cooked = { nativeName = "consumable_succulent_fish_wild_mint_cooked", useAmount = 1, notifyText = "Mint Succulent Fish" },
        consumable_plump_bird_oregano_cooked = { nativeName = "consumable_plump_bird_oregano_cooked", useAmount = 1, notifyText = "Oregano Bird" },
        consumable_plump_bird_thyme_cooked = { nativeName = "consumable_plump_bird_thyme_cooked", useAmount = 1, notifyText = "Thyme Bird" },
        consumable_plump_bird_wild_mint_cooked = { nativeName = "consumable_plump_bird_wild_mint_cooked", useAmount = 1, notifyText = "Mint Bird" },
        consumable_exotic_bird_oregano_cooked = { nativeName = "consumable_exotic_bird_oregano_cooked", useAmount = 1, notifyText = "Oregano Exotic Bird" },
        consumable_exotic_bird_thyme_cooked = { nativeName = "consumable_exotic_bird_thyme_cooked", useAmount = 1, notifyText = "Thyme Exotic Bird" },
        consumable_exotic_bird_wild_mint_cooked = { nativeName = "consumable_exotic_bird_wild_mint_cooked", useAmount = 1, notifyText = "Mint Exotic Bird" },

        -- Wild Berries & Foraged Herbs
        Black_Berry = { nativeName = "consumable_herb_black_berry", useAmount = 1, notifyText = "Blackberry" },
        Blackberry = { nativeName = "consumable_herb_black_berry", useAmount = 1, notifyText = "Blackberry" },
        blueberry = { nativeName = "consumable_herb_black_berry", useAmount = 1, notifyText = "Blueberry" },
        Blueberries = { nativeName = "consumable_herb_black_berry", useAmount = 1, notifyText = "Blueberries" },
        Black_Currant = { nativeName = "consumable_herb_black_currant", useAmount = 1, notifyText = "Black Currant" },
        Golden_Currant = { nativeName = "consumable_herb_golden_currant", useAmount = 1, notifyText = "Golden Currant" },
        Red_Raspberry = { nativeName = "consumable_herb_red_raspberry", useAmount = 1, notifyText = "Red Raspberry" },
        Wintergreen_Berry = { nativeName = "consumable_herb_wintergreen_berry", useAmount = 1, notifyText = "Wintergreen Berry" },
        Evergreen_Huckleberry = { nativeName = "consumable_herb_evergreen_huckleberry", useAmount = 1, notifyText = "Evergreen Huckleberry" },
        mulberry = { nativeName = "consumable_herb_black_berry", useAmount = 1, notifyText = "Mulberry" },
        blackmulberry = { nativeName = "consumable_herb_black_berry", useAmount = 1, notifyText = "Black Mulberry" },
        Bay_Bolete = { nativeName = "consumable_herb_bay_bolete", useAmount = 1, notifyText = "Bay Bolete" },
        Chanterelles = { nativeName = "consumable_herb_chanterelles", useAmount = 1, notifyText = "Chanterelles" },
        Parasol_Mushroom = { nativeName = "consumable_herb_parasol_mushroom", useAmount = 1, notifyText = "Parasol Mushroom" },
        Rams_Head = { nativeName = "consumable_herb_rams_head", useAmount = 1, notifyText = "Ram's Head" },
        Wild_Mint = { nativeName = "consumable_herb_wild_mint", useAmount = 1, notifyText = "Wild Mint" },
        Wild_Rhubarb = { nativeName = "consumable_herb_burdock_root", useAmount = 1, notifyText = "Wild Rhubarb" },
        Burdock_Root = { nativeName = "consumable_herb_burdock_root", useAmount = 1, notifyText = "Burdock Root" },
        Crows_Garlic = { nativeName = "consumable_herb_burdock_root", useAmount = 1, notifyText = "Crow's Garlic" },
        aloe_vera = { nativeName = "consumable_herb_burdock_root", useAmount = 1, notifyText = "Aloe Vera" },
        consumable_herb_oregano = { nativeName = "consumable_herb_oregano", useAmount = 1, notifyText = "Oregano" },

        -- Authentic RDO Tonics & Remedies
        consumable_medicine = { nativeName = "consumable_medicine", useAmount = 1, notifyText = "Health Cure" },
        consumable_medicine_used = { nativeName = "consumable_medicine_used", useAmount = 1, notifyText = "Health Cure" },
        consumable_potent_medicine = { nativeName = "consumable_potent_medicine", useAmount = 1, notifyText = "Potent Health Cure" },
        consumable_snake_oil = { nativeName = "consumable_snake_oil", useAmount = 1, notifyText = "Snake Oil" },
        consumable_snake_oil_used = { nativeName = "consumable_snake_oil_used", useAmount = 1, notifyText = "Snake Oil" },
        consumable_potent_snake_oil = { nativeName = "consumable_potent_snake_oil", useAmount = 1, notifyText = "Potent Snake Oil" },
        consumable_restorative = { nativeName = "consumable_restorative", useAmount = 1, notifyText = "Bitters" },
        consumable_restorative_used = { nativeName = "consumable_restorative_used", useAmount = 1, notifyText = "Bitters" },
        consumable_potent_restorative = { nativeName = "consumable_potent_restorative", useAmount = 1, notifyText = "Potent Bitters" },
        consumable_tonic = { nativeName = "consumable_tonic", useAmount = 1, notifyText = "Miracle Tonic" },
        consumable_tonic_used = { nativeName = "consumable_tonic_used", useAmount = 1, notifyText = "Miracle Tonic" },
        consumable_potent_tonic = { nativeName = "consumable_potent_tonic", useAmount = 1, notifyText = "Potent Miracle Tonic" },
        fish_oil = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Pure Fish Oil" },

        -- Tobacco, Cigars & Smokes
        consumable_chewing_tobacco = { nativeName = "consumable_chewing_tobacco", useAmount = 1, notifyText = "Chewing Tobacco" },
        consumable_chewing_tobacco_used = { nativeName = "consumable_chewing_tobacco_used", useAmount = 1, notifyText = "Chewing Tobacco" },
        consumable_cigar = { nativeName = "consumable_cigar", useAmount = 1, notifyText = "Cigar" },
        cigar = { nativeName = "consumable_cigar", useAmount = 1, notifyText = "Cigar" },
        consumable_cigarette_box = { nativeName = "consumable_cigarette_box", useAmount = 1, notifyText = "Cigarettes" },
        cigarette = { nativeName = "consumable_cigarette_box", useAmount = 1, notifyText = "Cigarettes" },
        consumable_cigarette_box_cheap = { nativeName = "consumable_cigarette_box_cheap", useAmount = 1, notifyText = "Cheap Cigarettes" },
        cigarette_indigo = { nativeName = "consumable_cigarette_box_cheap", useAmount = 1, notifyText = "Indigo Cigarettes" },
        joint = { nativeName = "consumable_cigar", useAmount = 1, notifyText = "Joint" },
        desert_chronic = { nativeName = "consumable_cigar", useAmount = 1, notifyText = "Desert Chronic" },
        exoticjoint = { nativeName = "consumable_cigar", useAmount = 1, notifyText = "Exotic Joint" },
        anejocigar = { nativeName = "consumable_cigar", useAmount = 1, notifyText = "Anejo Cigar" },
        corojocigar = { nativeName = "consumable_cigar", useAmount = 1, notifyText = "Corojo Cigar" },
        madurocigar = { nativeName = "consumable_cigar", useAmount = 1, notifyText = "Maduro Cigar" },
        robustocigar = { nativeName = "consumable_cigar", useAmount = 1, notifyText = "Robusto Cigar" },
        consumable_cocaine_chewing_gum = { nativeName = "consumable_cocaine_chewing_gum", useAmount = 1, notifyText = "Cocaine Gum" },
        consumable_cocaine_chewing_gum_used = { nativeName = "consumable_cocaine_chewing_gum_used", useAmount = 1, notifyText = "Cocaine Gum" },

        -- Horse Care & Baits
        consumable_sugarcube = { nativeName = "consumable_sugarcube", useAmount = 1, notifyText = "Sugar Cube" },
        sugarcube = { nativeName = "consumable_sugarcube", useAmount = 1, notifyText = "Sugar Cube" },
        consumable_horse_meal = { nativeName = "consumable_horse_meal", useAmount = 1, notifyText = "Horse Meal" },
        consumable_haycube = { nativeName = "consumable_haycube", useAmount = 1, notifyText = "Haycube" },
        haycube = { nativeName = "consumable_haycube", useAmount = 1, notifyText = "Haycube" },
        consumable_horse_peppermints = { nativeName = "consumable_peppermint", useAmount = 1, notifyText = "Peppermints" },
        consumable_horse_medicine = { nativeName = "consumable_horse_medicine", useAmount = 1, notifyText = "Horse Medicine" },
        consumable_horse_medicine_used = { nativeName = "consumable_horse_medicine_used", useAmount = 1, notifyText = "Horse Medicine" },
        consumable_horse_medicine_potent = { nativeName = "consumable_potent_horse_medicine", useAmount = 1, notifyText = "Potent Horse Medicine" },
        consumable_potent_horse_medicine = { nativeName = "consumable_potent_horse_medicine", useAmount = 1, notifyText = "Potent Horse Medicine" },
        consumable_horse_special_medicine = { nativeName = "consumable_special_horse_medicine", useAmount = 1, notifyText = "Special Horse Medicine" },
        consumable_special_horse_medicine = { nativeName = "consumable_special_horse_medicine", useAmount = 1, notifyText = "Special Horse Medicine" },
        consumable_horse_stimulant = { nativeName = "consumable_horse_stimulant", useAmount = 1, notifyText = "Horse Stimulant" },
        consumable_horse_stimulant_used = { nativeName = "consumable_horse_stimulant_used", useAmount = 1, notifyText = "Horse Stimulant" },
        consumable_horse_stimulant_potent = { nativeName = "consumable_potent_horse_stimulant", useAmount = 1, notifyText = "Potent Horse Stimulant" },
        consumable_potent_horse_stimulant = { nativeName = "consumable_potent_horse_stimulant", useAmount = 1, notifyText = "Potent Horse Stimulant" },
        consumable_horse_special_stimulant_crafted = { nativeName = "consumable_special_horse_stimulant_crafted", useAmount = 1, notifyText = "Special Horse Stimulant" },
        consumable_special_horse_stimulant_crafted = { nativeName = "consumable_special_horse_stimulant_crafted", useAmount = 1, notifyText = "Special Horse Stimulant" },
        consumable_horse_reviver = { nativeName = "consumable_horse_reviver", useAmount = 1, notifyText = "Horse Reviver" },
        consumable_special_horse_reviver_crafted = { nativeName = "consumable_special_horse_reviver_crafted", useAmount = 1, notifyText = "Special Horse Reviver" },
        consumable_predator_bait = { nativeName = "consumable_predator_bait", useAmount = 1, notifyText = "Predator Bait" },
        consumable_potent_predator_bait = { nativeName = "consumable_potent_predator_bait", useAmount = 1, notifyText = "Potent Predator Bait" },
        consumable_herbivore_bait = { nativeName = "consumable_herbivore_bait", useAmount = 1, notifyText = "Herbivore Bait" },
        consumable_potent_herbivore_bait = { nativeName = "consumable_potent_herbivore_bait", useAmount = 1, notifyText = "Potent Herbivore Bait" },
        kit_horse_brush = { nativeName = "kit_horse_brush", useAmount = 1, notifyText = "Horse Brush" },
        provision_hrlm_brush_horse = { nativeName = "kit_horse_brush", useAmount = 1, notifyText = "Horse Brush" },
        kit_camp = { nativeName = "kit_camp", useAmount = 1, notifyText = "Camp" },
        kit_camp_simple = { nativeName = "kit_camp_simple", useAmount = 1, notifyText = "Simple Camp" },
        upgrade_upg_mortar_pestle = { nativeName = "upgrade_upg_mortar_pestle", useAmount = 1, notifyText = "Mortar & Pestle" },
    },
}

-- ---------------------------------------------------------------------------
-- Items that are NOT listed in WheelItems above still reach the wheel when they are
-- food / drink AND the inventory can really use them (usable = 1 with a registered
-- callback). They are mirrored as the generic native below, so every edible/drinkable
-- item in the bag has an entry. Add a proper mapping to WheelItems to pick a nicer icon.
-- ---------------------------------------------------------------------------
Config.InputWheel.AutoNative = {
    Categories = {
        food = 'consumable_bread_chunk',
        provisions = 'consumable_bread_chunk',
        drink = 'consumable_restorative',
    },
    ExcludePatterns = { '^dog_', '^animal_' },
}

-- The native item database silently rejects a name it does not know (the item then never
-- shows on the wheel). The client checks every nativeName with ItemdatabaseIsKeyValid and,
-- when it is rejected, tries these known-good natives in order instead.
local DRINK_FALLBACK = { 'consumable_restorative', 'consumable_potent_restorative', 'consumable_special_restorative', 'consumable_whiskey' }
local FOOD_FALLBACK = { 'consumable_bread_chunk', 'consumable_biscuit_box', 'consumable_crackers', 'consumable_apple' }
local MEAT_FALLBACK = { 'consumable_jerky', 'consumable_cornedbeef_can', 'consumable_bread_chunk' }

Config.InputWheel.FallbackNatives = { generic = FOOD_FALLBACK, drink = DRINK_FALLBACK }

for _, entry in pairs(Config.InputWheel.WheelItems) do
    local native = entry.nativeName
    local cooked = native:match('^consumable_meat_(.+)_cooked$')
    if cooked then
        local list = { 'consumable_' .. cooked .. '_wild_mint_cooked' }
        for i = 1, #MEAT_FALLBACK do list[#list + 1] = MEAT_FALLBACK[i] end
        entry.fallback = list
    elseif native:find('restorative', 1, true) or native:find('medicine', 1, true)
        or native:find('tonic', 1, true) or native:find('whiskey', 1, true)
        or native:find('rum', 1, true) or native:find('gin', 1, true)
        or native:find('brandy', 1, true) or native:find('moonshine', 1, true) then
        entry.fallback = DRINK_FALLBACK
    else
        entry.fallback = FOOD_FALLBACK
    end
end

-- ---------------------------------------------------------------------------
-- Substitution: the native wheel only lists items the game itself files under a wheel slot.
-- Any item whose native is NOT in ShownNatives takes the place of a native from Substitutes instead.
-- Each item gets its own unused entry, mapped strictly to single-slot natives to prevent duplication.
-- ---------------------------------------------------------------------------
Config.InputWheel.SubstituteUnlisted = true

Config.InputWheel.ShownNatives = {
    -- Provisions: Canned Goods
    'consumable_apricots_can', 'consumable_baked_beans_can', 'consumable_cornedbeef_can',
    'consumable_salmon_can', 'consumable_peaches_can', 'consumable_sweet_corn_can',
    'consumable_strawberries_can', 'consumable_pineapples_can', 'consumable_peas_can',
    'consumable_kidneybeans_can',

    -- Provisions: Dry Goods, Biscuits, Sweets, Fruits & Veggies
    'consumable_biscuit_box', 'consumable_crackers', 'consumable_cheese_wedge',
    'consumable_oat_cakes', 'consumable_jerky', 'consumable_chocolate_bar',
    'consumable_candy_bag', 'consumable_apple', 'consumable_peach', 'consumable_pear',
    'consumable_carrot', 'consumable_corn', 'consumable_beets', 'consumable_celery',
    'consumable_peppermint', 'consumable_sugarcube',

    -- Provisions: Alcohol
    'consumable_whiskey', 'consumable_whiskey_used', 'consumable_gin', 'consumable_gin_used',
    'consumable_rum', 'consumable_rum_used', 'consumable_brandy', 'consumable_brandy_used',
    'consumable_moonshine',

    -- Health Tonics / Cures (Health slot only)
    'consumable_medicine', 'consumable_medicine_used', 'consumable_potent_medicine',
    'consumable_special_medicine',

    -- Stamina Tonics / Bitters / Restoratives (Stamina slot only)
    'consumable_restorative', 'consumable_restorative_used', 'consumable_potent_restorative',
    'consumable_special_restorative',

    -- Dead Eye Tonics / Snake Oil (Dead Eye slot only)
    'consumable_snake_oil', 'consumable_snake_oil_used', 'consumable_potent_snake_oil',
    'consumable_special_snake_oil',

    -- Genuine Miracle Tonics (Only for actual player-owned Miracle Tonic items)
    'consumable_tonic', 'consumable_tonic_used', 'consumable_potent_tonic', 'consumable_special_tonic',

    -- Tobacco, Cigars & Smokes (Dead Eye / Tobacco slot)
    'consumable_chewing_tobacco', 'consumable_chewing_tobacco_used', 'consumable_cigar',
    'consumable_cigarette_box', 'consumable_cigarette_box_cheap',
    'consumable_cocaine_chewing_gum', 'consumable_cocaine_chewing_gum_used',

    -- Horse Care, Stimulants, Revivers & Baits (Horse slot)
    'consumable_haycube', 'consumable_sugarcube', 'consumable_horse_meal',
    'consumable_horse_medicine', 'consumable_horse_medicine_used',
    'consumable_potent_horse_medicine', 'consumable_special_horse_medicine',
    'consumable_horse_stimulant', 'consumable_horse_stimulant_used',
    'consumable_potent_horse_stimulant', 'consumable_special_horse_stimulant_crafted',
    'consumable_horse_reviver', 'consumable_special_horse_reviver_crafted',
    'consumable_predator_bait', 'consumable_potent_predator_bait',
    'consumable_herbivore_bait', 'consumable_potent_herbivore_bait',
    'kit_horse_brush',

    -- Camp & Kit (Kit slot)
    'kit_camp', 'kit_camp_simple', 'upgrade_upg_mortar_pestle',
}

Config.InputWheel.Substitutes = {
    food = {
        'consumable_baked_beans_can', 'consumable_cornedbeef_can', 'consumable_peaches_can',
        'consumable_sweet_corn_can', 'consumable_peas_can', 'consumable_pineapples_can',
        'consumable_strawberries_can', 'consumable_apricots_can', 'consumable_salmon_can',
        'consumable_kidneybeans_can', 'consumable_biscuit_box', 'consumable_crackers',
        'consumable_cheese_wedge', 'consumable_oat_cakes', 'consumable_jerky',
    },
    drink = {
        -- Strictly single-slot restoratives and alcohols. NEVER multi-slot miracle tonics!
        'consumable_restorative', 'consumable_potent_restorative', 'consumable_special_restorative',
        'consumable_whiskey', 'consumable_gin', 'consumable_rum', 'consumable_brandy', 'consumable_moonshine',
        'consumable_medicine', 'consumable_potent_medicine', 'consumable_special_medicine',
        'consumable_snake_oil', 'consumable_potent_snake_oil', 'consumable_special_snake_oil',
    },
}

for _, entry in pairs(Config.InputWheel.WheelItems) do
    entry.kind = (entry.fallback == DRINK_FALLBACK) and 'drink' or 'food'
end

-- Effect-matched substitutes.
-- ALL multi-core foods/meals/stews are directed to Provisions (canned goods) so they NEVER duplicate across slots.
-- Stamina restoratives/drinks stay strictly in the Stamina slot.
-- Health remedies stay strictly in the Health slot.
-- Dead Eye tonics stay strictly in the Dead Eye slot.
Config.InputWheel.SubstitutesBySignature = {
    HS = {
        'consumable_baked_beans_can', 'consumable_cornedbeef_can', 'consumable_peaches_can',
        'consumable_sweet_corn_can', 'consumable_peas_can', 'consumable_pineapples_can',
        'consumable_strawberries_can', 'consumable_apricots_can', 'consumable_salmon_can',
        'consumable_kidneybeans_can',
    },
    -- Multi-core meals/stews belong in Provisions (food), NEVER miracle tonics!
    HSD = {
        'consumable_cornedbeef_can', 'consumable_baked_beans_can', 'consumable_salmon_can',
        'consumable_sweet_corn_can', 'consumable_peaches_can', 'consumable_kidneybeans_can',
    },
    SD = { 'consumable_whiskey', 'consumable_brandy', 'consumable_gin', 'consumable_rum', 'consumable_restorative', 'consumable_potent_restorative' },
    D = { 'consumable_snake_oil', 'consumable_potent_snake_oil', 'consumable_special_snake_oil', 'consumable_moonshine' },
    S = { 'consumable_restorative', 'consumable_potent_restorative', 'consumable_special_restorative' },
    H = { 'consumable_medicine', 'consumable_potent_medicine', 'consumable_special_medicine' },
    ['-'] = {
        'consumable_baked_beans_can', 'consumable_cornedbeef_can', 'consumable_peaches_can',
        'consumable_sweet_corn_can', 'consumable_peas_can', 'consumable_pineapples_can',
        'consumable_strawberries_can', 'consumable_apricots_can', 'consumable_salmon_can',
        'consumable_kidneybeans_can',
    },
}
Config.InputWheel.SubstitutesBySignature.HD = Config.InputWheel.SubstitutesBySignature.HSD
end

-- Source section: config/waypoint3d.lua
do
Config.Waypoint3D = {
    Enabled = true,

    defaultBlip = {
        sprite = "blip_poi",
        color = {232, 16, 5},
    },

    display = {
        spriteSize = {0.02, 0.035},
        textScale = 0.25,
        textColor = {255, 255, 255, 255},
        textFont = 4,
        textOffset = 0.025,
        minDistance = 6.0,
        heightOffset = 1.0,
    },

    commands = {
        toggle = "togglewaypoint",
    },
}
end

end

if IsDuplicityVersion() then

-- Source section: config/performance.lua
do
-- jrs_core adaptive human / vehicle population performance controller.
-- This configuration is loaded by both client and server.

Config.Performance = {
    Enabled = true,

    -- How often the local nearby-player count is sampled.
    SampleIntervalMs = 2000,

    -- Radius used to decide how crowded the local area is.
    DensityRadius = 125.0,

    -- A mode must remain the best candidate for this long before it is applied.
    ModeChangeHoldMs = 4000,

    -- How often debug entity counts refresh while debug mode is enabled.
    DebugRefreshMs = 3000,
    DebugEntityRadius = 125.0,

    -- Shared state-bag key for important scripted entities.
    ProtectionStateKey = 'jrsProtected',

    -- Ambient/scenario human ("bot") density used while the local player is
    -- standing inside a jrs_safezone zone flagged isCity = true (the big towns
    -- only). Scripted/job NPCs (store clerks, doctors, sheriffs, etc.) are
    -- created directly by their own resources, not by this ambient population
    -- system, so they are never affected by this.
    CityAmbientHumans = 0.0,
    CityScenarioHumans = 0.0,

    -- Core admin commands. Permissions are controlled by
    -- Config.CommandPermissions.performance in config/config.lua.
    Commands = {
        status = 'jrsperf',
        debug = 'jrsperfdebug',
        mode = 'jrsperfmode',
    },

    -- Areas where adaptive density must remain at normal game density.
    -- Example:
    -- ExcludedAreas = {
    --     { coords = vector3(-276.0, 805.0, 119.0), radius = 60.0 },
    -- },
    ExcludedAreas = {},

    -- Adaptive profiles. minimumPlayers is inclusive.
    -- ULTRA-LOW human/wagon preset. Animal population is intentionally
    -- controlled separately by config/animals.lua and never scales with players.
    -- Values should stay between 0.0 and 1.0.
    Levels = {
        {
            name = 'normal',
            minimumPlayers = 1,
            ambientHumans = 0.05,
            scenarioHumans = 0.05,
            vehicleDensity = 0.00,
            randomVehicleDensity = 0.00,
            parkedVehicleDensity = 0.00,
        },
        {
            name = 'light',
            minimumPlayers = 11,
            ambientHumans = 0.04,
            scenarioHumans = 0.04,
            vehicleDensity = 0.00,
            randomVehicleDensity = 0.00,
            parkedVehicleDensity = 0.00,
        },
        {
            name = 'medium',
            minimumPlayers = 21,
            ambientHumans = 0.03,
            scenarioHumans = 0.03,
            vehicleDensity = 0.00,
            randomVehicleDensity = 0.00,
            parkedVehicleDensity = 0.00,
        },
        {
            name = 'high',
            minimumPlayers = 36,
            ambientHumans = 0.02,
            scenarioHumans = 0.02,
            vehicleDensity = 0.00,
            randomVehicleDensity = 0.00,
            parkedVehicleDensity = 0.00,
        },
        {
            name = 'event',
            minimumPlayers = 51,
            ambientHumans = 0.01,
            scenarioHumans = 0.01,
            vehicleDensity = 0.00,
            randomVehicleDensity = 0.00,
            parkedVehicleDensity = 0.00,
        },
    },
}
end

-- Source section: config/server_management.lua
do
-- jrs_core server management and connection protection.

Config.ConnectionGuard = Config.ConnectionGuard or {
    -- Optional grace period after jrs_core starts. Useful when dependent resources/DB need time.
    StartupDelay = {
        Enabled = false,
        Seconds = 20,
        Message = (JRS_AR.text_ffc528d5a97bccff),
    },

    -- Reject obviously unsafe/control-character player names during connection.
    PlayerName = {
        Enabled = true,
        MaxLength = 64,
        RejectPatterns = {
            "<",
            ">",
            "http://",
            "https://",
            "\n",
            "\r",
        },
        Message = (JRS_AR.text_63836ec741d9d589),
    },
}

-- Scheduled restart helper. This does not restart the server itself.
-- It can announce upcoming restarts, block new connections during a window,
-- and optionally kick connected players at a configured time so data can save cleanly.
Config.RestartManagement = Config.RestartManagement or {
    Enabled = false,
    Debug = false,

    -- Server-machine local time, HH:MM 24-hour format.
    BlockJoinWindows = {
        -- { From = "05:50", To = "05:59" },
    },

    KickTimes = {
        -- "05:57",
    },

    Announcements = {
        -- ["05:00"] = { Text = "Server restart in 60 minutes.", DurationMs = 10000 },
        -- ["05:30"] = { Text = "Server restart in 30 minutes.", DurationMs = 10000 },
        -- ["05:45"] = { Text = "Server restart in 15 minutes.", DurationMs = 10000 },
    },

    ConnectBlockedMessage = (JRS_AR.text_c05f28f6a26b4a3a),
    KickMessage = (JRS_AR.text_2672fd3ab6918002),
}

-- Optional heartbeat state useful for anti-dupe / network-loss handling.
-- Disabled by default to avoid kicking players on unstable connections.
Config.NetworkGuard = Config.NetworkGuard or {
    Enabled = false,
    HeartbeatIntervalMs = 5000,
    TimeoutMs = 20000,
    KickOnTimeout = false,
    KickMessage = (JRS_AR.text_41eedd2b6b7e781c),
    Debug = false,
}
end

-- Source section: config/levels.lua
do
-- jrs_core XP / Level configuration
-- Config.Levels[level] is the XP required to advance from that level
-- to the next one. Level 100 is the maximum level and therefore uses 0.

Config.XpTable = "jrs_characters_level" -- Database table used for character XP and calculated level.
Config.MaxLevel = 100

-- Per-script (per-job) levels. Every job/script keeps its OWN level 1..100 using
-- the SAME medium Config.Levels curve below (so all jobs are balanced against
-- each other and share one medium difficulty). On top of its own job level, each
-- award also feeds a balanced fixed share of the XP into the global core level,
-- so every script contributes to the core equally per XP earned.
Config.JobXP = {
    Enabled = true,
    Table = 'jrs_job_levels',       -- charidentifier + job + xp
    MaxLevel = 100,                 -- each job level runs 1..100 (uses Config.Levels)
    CoreShare = 0.25,               -- default: 25% of each job's XP also goes to the global core level
    -- 10-26: XP per action grows with that job's own level, smoothly (every level adds
    -- PerLevel, up to Max), so later levels keep pace with the curve instead of costing
    -- the same number of actions. The core-share above uses the unscaled amount, so the
    -- global level is not sped up.
    LevelScaling = { Enabled = true, PerLevel = 0.004, Max = 0.40 },
    -- Per-job overrides of CoreShare, keyed by normalized job name (lowercase, a-z0-9_).
    -- A job not listed here uses the default CoreShare above. Admins can also set/clear
    -- these live from jrs_admin (SERVER > LEVEL), which persists to `jrs_job_xp_shares`
    -- and takes priority over this static table.
    CoreShareByJob = {
        randomquests = 0.25,
    },
}

-- 1899 / Red Dead Online style economy. Money is meant to be hard to earn, so
-- gameplay money REWARDS are scaled down by RewardMultiplier. Only income routed
-- through getCoreApi().AddReward(...) is scaled - player transfers, refunds,
-- admin gives and banking are NOT affected. Lower RewardMultiplier = harder.
Config.Economy = {
    Enabled = true,
    RewardMultiplier = 0.70,  -- 1899 realism: everyday pay in small cents/dollars (hard to reach wealth, balanced necessities)
    GoldMultiplier = 0.5,     -- gold rewards scale separately (gold is rare and precious)
    MinReward = 0.05,         -- floor minimum for fractional earnings (5 cents)
}
Config.AllowClientXpCallbacks = false -- Keep false. XP should be awarded from server scripts only.
Config.LevelUpNotification = true -- Enable Red Dead Online Rank Up notifications
Config.XpGainNotification = true -- Send a "+XP" top-right toast whenever XP is added by any script
Config.XpNotificationDuration = 4500

Config.Levels = {
    -- Official Red Dead Online XP progression curve (Ranks 1 - 100)
    -- Total XP required to reach Rank 100: 446,525 XP
    [1] = 200,
    [2] = 350,
    [3] = 500,
    [4] = 675,
    [5] = 850,
    [6] = 1050,
    [7] = 1250,
    [8] = 1450,
    [9] = 1650,
    [10] = 1875,
    [11] = 2100,
    [12] = 2325,
    [13] = 2575,
    [14] = 2825,
    [15] = 3050,
    [16] = 3300,
    [17] = 3575,
    [18] = 3825,
    [19] = 4100,
    [20] = 4125,
    [21] = 4150,
    [22] = 4175,
    [23] = 4200,
    [24] = 4225,
    [25] = 4250,
    [26] = 4275,
    [27] = 4300,
    [28] = 4325,
    [29] = 4350,
    [30] = 4375,
    [31] = 4400,
    [32] = 4425,
    [33] = 4450,
    [34] = 4475,
    [35] = 4500,
    [36] = 4525,
    [37] = 4550,
    [38] = 4575,
    [39] = 4600,
    [40] = 4625,
    [41] = 4650,
    [42] = 4675,
    [43] = 4700,
    [44] = 4725,
    [45] = 4750,
    [46] = 4775,
    [47] = 4800,
    [48] = 4825,
    [49] = 4850,
    [50] = 4875,
    [51] = 4900,
    [52] = 4925,
    [53] = 4950,
    [54] = 4975,
    [55] = 5000,
    [56] = 5025,
    [57] = 5050,
    [58] = 5075,
    [59] = 5100,
    [60] = 5125,
    [61] = 5150,
    [62] = 5175,
    [63] = 5200,
    [64] = 5225,
    [65] = 5250,
    [66] = 5275,
    [67] = 5300,
    [68] = 5325,
    [69] = 5350,
    [70] = 5375,
    [71] = 5400,
    [72] = 5425,
    [73] = 5450,
    [74] = 5475,
    [75] = 5500,
    [76] = 5525,
    [77] = 5550,
    [78] = 5575,
    [79] = 5600,
    [80] = 5625,
    [81] = 5650,
    [82] = 5675,
    [83] = 5700,
    [84] = 5725,
    [85] = 5750,
    [86] = 5775,
    [87] = 5800,
    [88] = 5825,
    [89] = 5850,
    [90] = 5875,
    [91] = 5900,
    [92] = 5925,
    [93] = 5950,
    [94] = 5975,
    -- Final stretch 95 -> 100 is deliberately grindy (was ~6000 XP per level).
    [95] = 30000,
    [96] = 50000,
    [97] = 80000,
    [98] = 120000,
    [99] = 180000,
}

-- Official Red Dead Online Role XP progression (Bounty Hunter, Trader, Collector, Naturalist, Moonshiner)
-- 20 Ranks per role, 2,000 XP per rank, with 4 Title Tiers and Role Tokens.
Config.RoleMaxLevel = 20
Config.RoleRankXP = 2000
Config.RoleTiers = {
    { min = 1, max = 5, name = "Novice", tokens = 1 },
    { min = 6, max = 10, name = "Promising", tokens = 2 },
    { min = 11, max = 15, name = "Established", tokens = 2 },
    { min = 16, max = 20, name = "Distinguished", tokens = 3 },
}


-- RED DEAD ONLINE CHARACTER & ROLE PERK TREES

Config.CharacterPerks = {
    [1] = { title = (JRS_AR.text_7839a7f47c4f79db), desc = (JRS_AR.text_9cfa2499fbf3c4f2), icon = "🎒" },
    [5] = { title = (JRS_AR.text_fa4118a81d0844e2), desc = (JRS_AR.text_7e17dbb3c4541ae9), icon = "🏃" },
    [10] = { title = (JRS_AR.text_64d426838e08bfd9), desc = (JRS_AR.text_8b8d7ee8ec18b2a6), icon = "👁️" },
    [15] = { title = (JRS_AR.text_5a8c1d0a97ed2c13), desc = (JRS_AR.text_8fa780aeaad2ccc4), icon = "📦" },
    [20] = { title = (JRS_AR.text_a8e5e021fc240d6f), desc = (JRS_AR.text_5b7ccf6ebac6d20b), icon = "🐎" },
    [25] = { title = (JRS_AR.text_dd115d9476bdfa5a), desc = (JRS_AR.text_b79b23e70f3e7a2f), icon = "📜" },
    [30] = { title = (JRS_AR.text_c61586bac6e35351), desc = (JRS_AR.text_9f73010d912e0e0a), icon = "🛡️" },
    [35] = { title = (JRS_AR.text_62c02748d2935d2f), desc = (JRS_AR.text_6ebae8efec5d8301), icon = "🏷️" },
    [40] = { title = (JRS_AR.text_e7b15fad1a6d811d), desc = (JRS_AR.text_17b416a41b47e3d3), icon = "🎒" },
    [50] = { title = (JRS_AR.text_a79fc178cf864472), desc = (JRS_AR.text_5bfa6722f35e0250), icon = "⭐" },
    [60] = { title = (JRS_AR.text_e7bd6f2f38a470ef), desc = (JRS_AR.text_994a9640c9f689c5), icon = "🎯" },
    [75] = { title = (JRS_AR.text_5fbc58b275f15896), desc = (JRS_AR.text_da5b329ae3ae017e), icon = "👑" },
    [100] = { title = (JRS_AR.text_a5033200a44fa085), desc = (JRS_AR.text_4a882bc91c1ca976), icon = "🏆" }
}

Config.RolePerks = {
    bountyhunter = {
        label = (JRS_AR.text_7165fa6b848827c2),
        [5]  = { name = (JRS_AR.text_a8acd120551b9a56), desc = (JRS_AR.text_279e864a3845d191), tier = "Novice" },
        [10] = { name = (JRS_AR.text_9839aca2a6e43cd2), desc = (JRS_AR.text_a3d001ba1b42c009), tier = "Promising" },
        [15] = { name = (JRS_AR.text_05f847f03389e523), desc = (JRS_AR.text_702fe55eaf228259), tier = "Established" },
        [20] = { name = (JRS_AR.text_0731347360e3bc52), desc = (JRS_AR.text_8fc7bd6f8b875139), tier = "Distinguished" },
    },
    delivery = {
        label = (JRS_AR.text_b88c46aeca1a4c8e),
        [5]  = { name = (JRS_AR.text_807028b48102e750), desc = (JRS_AR.text_4cb2ac7295b4b65d), tier = "Novice" },
        [10] = { name = (JRS_AR.text_e081a91dfa5d3589), desc = (JRS_AR.text_6a7ef562b9955f6b), tier = "Promising" },
        [15] = { name = (JRS_AR.text_4e112190ca335554), desc = (JRS_AR.text_b282dd6405de66a4), tier = "Established" },
        [20] = { name = (JRS_AR.text_a099614d40af8baf), desc = (JRS_AR.text_86499dd889090b6a), tier = "Distinguished" },
    },
    collector = {
        label = (JRS_AR.text_9278b5cc399a5e84),
        [5]  = { name = (JRS_AR.text_497a32d1d57a025e), desc = (JRS_AR.text_5ec192eb70783eda), tier = "Novice" },
        [10] = { name = (JRS_AR.text_fa066cac2d059424), desc = (JRS_AR.text_90d6c5aee227215f), tier = "Promising" },
        [15] = { name = (JRS_AR.text_2f33a8529f34c34d), desc = (JRS_AR.text_c0c8c1a740dffe7a), tier = "Established" },
        [20] = { name = (JRS_AR.text_6fb376f0e49a6c3c), desc = (JRS_AR.text_64679d0d7631ba6d), tier = "Distinguished" },
    },
    moonshine = {
        label = (JRS_AR.text_f9bb0c2b956cb9fa),
        [5]  = { name = (JRS_AR.text_b349588e88f28e94), desc = (JRS_AR.text_f7a45060fd1605f4), tier = "Novice" },
        [10] = { name = (JRS_AR.text_1a1bb2f836daba32), desc = (JRS_AR.text_436827bd3da2b04b), tier = "Promising" },
        [15] = { name = (JRS_AR.text_f1f259ab5e54714a), desc = (JRS_AR.text_4c77162191aa142b), tier = "Established" },
        [20] = { name = (JRS_AR.text_084b23be94c931f5), desc = (JRS_AR.text_e0a6892f813c065d), tier = "Distinguished" },
    },
    hunting = {
        label = (JRS_AR.text_3baa712b0b6609b7),
        [5]  = { name = (JRS_AR.text_40aee8f521b296ec), desc = (JRS_AR.text_5a114394c3a0c5f7), tier = "Novice" },
        [10] = { name = (JRS_AR.text_5b9d86d3454cd053), desc = (JRS_AR.text_4821705e84ee098a), tier = "Promising" },
        [15] = { name = (JRS_AR.text_c9bdb4d0c1b8aea4), desc = (JRS_AR.text_39ff1afccb54eb22), tier = "Established" },
        [20] = { name = (JRS_AR.text_d107c86b56e303db), desc = (JRS_AR.text_f74c4cdf32ddfa0e), tier = "Distinguished" },
    },
    mining = {
        label = (JRS_AR.text_ef2831475bbe872d),
        [5]  = { name = (JRS_AR.text_5189c001e92e0521), desc = (JRS_AR.text_13f119efc7891491), tier = "Novice" },
        [10] = { name = (JRS_AR.text_4b51854ebe3a02a4), desc = (JRS_AR.text_46c71d52aad7ec8e), tier = "Promising" },
        [15] = { name = (JRS_AR.text_9e55d7f9990e332c), desc = (JRS_AR.text_01aad2687c8894fa), tier = "Established" },
        [20] = { name = (JRS_AR.text_fed2d5fa1d56e238), desc = (JRS_AR.text_1f53f85213dc749b), tier = "Distinguished" },
    },
    lumberjack = {
        label = (JRS_AR.text_ede1775688f83011),
        [5]  = { name = (JRS_AR.text_946d5c471f86d11e), desc = (JRS_AR.text_cc74439e1ed3a581), tier = "Novice" },
        [10] = { name = (JRS_AR.text_fb02d740e5e267d0), desc = (JRS_AR.text_770b82128c9d0425), tier = "Promising" },
        [15] = { name = (JRS_AR.text_cf16af580952e789), desc = (JRS_AR.text_8b75e9155280b97d), tier = "Established" },
        [20] = { name = (JRS_AR.text_17153b8142daa0bb), desc = (JRS_AR.text_a45c94fa99cbf602), tier = "Distinguished" },
    },
    farming = {
        label = (JRS_AR.text_af0c41eeb52775ae),
        [5]  = { name = (JRS_AR.text_2e2ec73c05256960), desc = (JRS_AR.text_98cb03f4fa2a03cf), tier = "Novice" },
        [10] = { name = (JRS_AR.text_5692bf6f5b3205ce), desc = (JRS_AR.text_c2c9764503048241), tier = "Promising" },
        [15] = { name = (JRS_AR.text_914044a0da915b74), desc = (JRS_AR.text_84d0c68631829b09), tier = "Established" },
        [20] = { name = (JRS_AR.text_6e7b724a287e8dc0), desc = (JRS_AR.text_e905ee4225c6f998), tier = "Distinguished" },
    },
    doctor = {
        label = (JRS_AR.text_6dbe284996326adb),
        [5]  = { name = (JRS_AR.text_14f26cd7c6acb867), desc = (JRS_AR.text_637cd438d808132d), tier = "Novice" },
        [10] = { name = (JRS_AR.text_6653722bb35033d5), desc = (JRS_AR.text_d18d77d92700421a), tier = "Promising" },
        [15] = { name = (JRS_AR.text_229747fa3f4b0552), desc = (JRS_AR.text_b73af7072d09eb83), tier = "Established" },
        [20] = { name = (JRS_AR.text_ac64710df9f714b0), desc = (JRS_AR.text_1966cbaad4eaa9d7), tier = "Distinguished" },
    },
    police = {
        label = (JRS_AR.text_eb51e123eb5ed2f5),
        [5]  = { name = (JRS_AR.text_28903d3e14ae013d), desc = (JRS_AR.text_4697c7de7046fcc2), tier = "Novice" },
        [10] = { name = (JRS_AR.text_0eccf92963fb32b2), desc = (JRS_AR.text_4145221715d8cb27), tier = "Promising" },
        [15] = { name = (JRS_AR.text_bd8ef6bb6428cecf), desc = (JRS_AR.text_dee078dd1213fa65), tier = "Established" },
        [20] = { name = (JRS_AR.text_78a98fc3e614e5e3), desc = (JRS_AR.text_66c21b6dd376c97e), tier = "Distinguished" },
    },
    blacksmith = {
        label = (JRS_AR.text_2dc1cbe6cad0c1c5),
        [5]  = { name = (JRS_AR.text_9202b416310e5415), desc = (JRS_AR.text_a548e03e5a9757de), tier = "Novice" },
        [10] = { name = (JRS_AR.text_f593e9f93e5fb1b5), desc = (JRS_AR.text_95b0a2cd0e0e837a), tier = "Promising" },
        [15] = { name = (JRS_AR.text_7da31da69809b6a1), desc = (JRS_AR.text_e0b9c215307d8e4a), tier = "Established" },
        [20] = { name = (JRS_AR.text_e28aff5c57a2dcca), desc = (JRS_AR.text_173eb3e1244acafa), tier = "Distinguished" },
    },
    fisherman = {
        label = (JRS_AR.text_8585faac4b0e9927),
        [5]  = { name = (JRS_AR.text_ae795096b739bbfe), desc = (JRS_AR.text_b36a3495aefd5f7c), tier = "Novice" },
        [10] = { name = (JRS_AR.text_79eb7ad162e307c3), desc = (JRS_AR.text_f9b22cc7963c7cc9), tier = "Promising" },
        [15] = { name = (JRS_AR.text_3c505492bc39c4a7), desc = (JRS_AR.text_3a30e073bc1df87d), tier = "Established" },
        [20] = { name = (JRS_AR.text_e4c656dc24513e6a), desc = (JRS_AR.text_1acab24b92304a6d), tier = "Distinguished" },
    },
    train = {
        label = (JRS_AR.text_37e5e3a04b82bd49),
        [5]  = { name = (JRS_AR.text_aa4e4609c940e765), desc = (JRS_AR.text_1a251d094acae74e), tier = "Novice" },
        [10] = { name = (JRS_AR.text_1cd89d0cec16e163), desc = (JRS_AR.text_0dcafb14b8400f27), tier = "Promising" },
        [15] = { name = (JRS_AR.text_c06f9177201f93c4), desc = (JRS_AR.text_93dc822bef9f7dca), tier = "Established" },
        [20] = { name = (JRS_AR.text_c359fd7a79e2f281), desc = (JRS_AR.text_18a785ff461c8457), tier = "Distinguished" },
    },
    boats = {
        label = (JRS_AR.text_4347f65cacc6bdca),
        [5]  = { name = (JRS_AR.text_30d5e20a8d4f1e79), desc = (JRS_AR.text_bd74cd31a5311bd6), tier = "Novice" },
        [10] = { name = (JRS_AR.text_da25f40e62fdf295), desc = (JRS_AR.text_f37a7ad9b84404da), tier = "Promising" },
        [15] = { name = (JRS_AR.text_0aa494044fe0c3bc), desc = (JRS_AR.text_6cc005792d9d3673), tier = "Established" },
        [20] = { name = (JRS_AR.text_b2f9b2204405e487), desc = (JRS_AR.text_cfbac19fd74eadbf), tier = "Distinguished" },
    },
    rancher = {
        label = (JRS_AR.text_d6e827fe94fb6637),
        [5]  = { name = (JRS_AR.text_65f18fd097767920), desc = (JRS_AR.text_d2ecc55c4f261bb2), tier = "Novice" },
        [10] = { name = (JRS_AR.text_79ab1a5d77431903), desc = (JRS_AR.text_1615f0606db4b501), tier = "Promising" },
        [15] = { name = (JRS_AR.text_687cd8b83d0d0711), desc = (JRS_AR.text_f8616c4017d15ebd), tier = "Established" },
        [20] = { name = (JRS_AR.text_8f57cbeb88a49151), desc = (JRS_AR.text_ffffae7bc92a0c27), tier = "Distinguished" },
    },
    crafting = {
        label = (JRS_AR.text_1b9fc700187ad437),
        [5]  = { name = (JRS_AR.text_6d73d2432db36092), desc = (JRS_AR.text_765be3e5aa008327), tier = "Novice" },
        [10] = { name = (JRS_AR.text_2f2531de1a949d30), desc = (JRS_AR.text_7c053af056c30005), tier = "Promising" },
        [15] = { name = (JRS_AR.text_1f4dc72ef6196c52), desc = (JRS_AR.text_5415511d63b7ff72), tier = "Established" },
        [20] = { name = (JRS_AR.text_bc99fa287cb246df), desc = (JRS_AR.text_da2fcefb001e41a8), tier = "Distinguished" },
    },
    fighter = {
        label = (JRS_AR.text_2aeb55ac6518a869),
        [5]  = { name = (JRS_AR.text_5ef7e37323bc8ac6), desc = (JRS_AR.text_e0a5877e23dc6105), tier = "Novice" },
        [10] = { name = (JRS_AR.text_40af64e95a385fa5), desc = (JRS_AR.text_5d82cf44572a15e4), tier = "Promising" },
        [15] = { name = (JRS_AR.text_7d26abe9c8615d73), desc = (JRS_AR.text_e5abb5c5ca08c53e), tier = "Established" },
        [20] = { name = (JRS_AR.text_3ff3e97c51453699), desc = (JRS_AR.text_311e42c7b79d1bc3), tier = "Distinguished" },
    },
    freelance = {
        label = (JRS_AR.text_4f3f3f4da838f526),
        [5]  = { name = (JRS_AR.text_7c16f2190fa8b017), desc = (JRS_AR.text_f18c2bf502d2aa6b), tier = "Novice" },
        [10] = { name = (JRS_AR.text_f50a0931439d3433), desc = (JRS_AR.text_b7e619be0a819bb7), tier = "Promising" },
        [15] = { name = (JRS_AR.text_6e549fb03438f943), desc = (JRS_AR.text_75dc8c8d8c3dfb55), tier = "Established" },
        [20] = { name = (JRS_AR.text_f09f719fcc68a704), desc = (JRS_AR.text_800b69d3c5db435a), tier = "Distinguished" },
    },
}
end

-- Source section: config/daily_challenges.lua
do
-- jrs_core / Red Dead Online Daily Challenges Configuration
Config = Config or {}

Config.DailyChallenges = {
    Enabled = true,
    SlotsCount = 7, -- 7 challenges per day, matching RDO

    -- Streak multipliers (consecutive days completed)
    -- RDO: Base (1.0x), 7 days (1.5x), 14 days (2.0x), 21+ days (2.5x)
    Streak = {
        Tiers = {
            { minDays = 21, multiplier = 2.5 },
            { minDays = 14, multiplier = 2.0 },
            { minDays = 7,  multiplier = 1.5 },
            { minDays = 1,  multiplier = 1.0 },
        },
        ResetDays = 28, -- in RDO streaks reset at 28 days
    },

    -- Base rewards per completed challenge
    BaseGold = 0.20,  -- 0.20 gold bars per task
    BaseCash = 15.00, -- $15 cash per task
    BaseXp = 200,     -- 200 account XP

    -- Completion bonus (completing all 7 challenges in a day)
    AllCompletedBonusGold = 0.60, -- bonus so total day reaches up to 2.0 - 2.5 Gold
    AllCompletedBonusCash = 50.00,

    -- Available challenge pool mapped to activities & jobs
    ChallengePool = {
        { id = 'bounty_complete',  job = 'bounty',      target = 2, title = 'Turn in 2 Bounty Targets',           desc = 'Complete 2 bounty hunts alive or dead.' },
        { id = 'hunting_skin',     job = 'hunting',     target = 4, title = 'Skin 4 Wild Animals',               desc = 'Hunt and skin wild animals in the frontier.' },
        { id = 'fishing_catch',    job = 'fishing',     target = 3, title = 'Catch 3 Fish',                     desc = 'Cast a line and catch 3 fish from rivers or lakes.' },
        { id = 'mining_gather',    job = 'mining',      target = 5, title = 'Mine 5 Ore Veins',                  desc = 'Extract ore from any active mining shaft.' },
        { id = 'herbs_pick',       job = 'herbs',       target = 5, title = 'Pick 5 Wild Herbs',                 desc = 'Forage wild plants and herbs across the landscape.' },
        { id = 'moonshine_distill',job = 'moonshine',   target = 1, title = 'Complete a Moonshine Operation',    desc = 'Brew or distribute a batch of moonshine.' },
        { id = 'collector_find',   job = 'auction',     target = 2, title = 'Appraise or Find 2 Collectibles',   desc = 'Locate or trade rare collectibles.' },
        { id = 'lumber_chop',      job = 'lumberjack',  target = 5, title = 'Chop 5 Timber Logs',                desc = 'Fell trees and harvest timber.' },
        { id = 'farm_harvest',     job = 'farming',     target = 5, title = 'Harvest 5 Farm Crops',              desc = 'Tend to fields and gather farmed produce.' },
        { id = 'cargo_deliver',    job = 'delivery',    target = 1, title = 'Deliver a Wagon Shipment',          desc = 'Transport trade goods safely to destination.' },
    }
}
end

-- Source section: config/economy.lua
do
-- ============================================================================
-- jrs_core — CENTRALIZED MASTER ECONOMY CONFIGURATION
-- ============================================================================
-- All scripts should reference this central matrix for item prices, job base
-- payouts, money sinks, economic tiers, and anti-exploit threshold multipliers.
-- ============================================================================

Config = Config or {}
Config.Economy = Config.Economy or {}

-- Core Economic System Enable Flag
Config.Economy.Enabled = true

-- Master Scarcity Multipliers (1899 Realism & Scarcity Philosophy)
-- Payouts routed through getCoreApi().AddReward(...) or AddJobXP(...) use these multipliers.
-- Everyday activities pay in modest cents; wealth accumulation is deliberate and hard-earned.
Config.Economy.RewardMultiplier = 0.70   -- Gameplay cash payouts scaled to 35%
Config.Economy.GoldMultiplier   = 0.50   -- Gold rewards scaled to 50%
Config.Economy.XpMultiplier     = 1.00   -- XP progression multiplier
Config.Economy.MinReward        = 0.05   -- Floor minimum for fractional earnings (5 cents)

-- Default Store Sell Margin (Prevents Shop Arbitrage)
-- Players selling items back to stores/butchers receive between 35% and 45% of buying value
Config.Economy.DefaultSellMargin = 0.40

-- ============================================================================
-- 1. ECONOMIC TIERS & HOURLY EARNING TARGETS (1899 Cents Scale)
-- ============================================================================
Config.Economy.Tiers = {
    [1] = { name = "Tier 1: Survival",     minHourly = 4.00,   maxHourly = 9.00,   targetPer10Min = 1.00 },
    [2] = { name = "Tier 2: Established",  minHourly = 12.00,  maxHourly = 25.00,  targetPer10Min = 3.00 },
    [3] = { name = "Tier 3: Professional", minHourly = 30.00,  maxHourly = 55.00,  targetPer10Min = 7.00 },
    [4] = { name = "Tier 4: End Game",     minHourly = 65.00,  maxHourly = 120.00, targetPer10Min = 15.00 },
}

-- ============================================================================
-- 2. MASTER ITEM PRICE CATALOG (Centralized Store & Crafting Reference)
-- ============================================================================
-- Everyday survival items cost mere cents, keeping basic needs accessible.
-- Durable weapons and luxury assets remain expensive goals.
Config.Economy.ItemPrices = {
    -- Food & Consumables (Pennies & Cents)
    ["bread"]               = { buy = 0.20,  sell = 0.08, category = "Food" },
    ["stew"]                = { buy = 0.45,  sell = 0.18, category = "Food" },
    ["canned_beans"]        = { buy = 0.25,  sell = 0.10, category = "Food" },
    ["salted_meat"]         = { buy = 0.50,  sell = 0.20, category = "Food" },
    ["cooked_meat"]         = { buy = 0.70,  sell = 0.28, category = "Food" },

    -- Drinks (Accessible Cents)
    ["water"]               = { buy = 0.10,  sell = 0.04, category = "Drinks" },
    ["consumable_coffee"]   = { buy = 0.20,  sell = 0.08, category = "Drinks" },
    ["beer"]                = { buy = 0.35,  sell = 0.12, category = "Drinks" },
    ["wine"]                = { buy = 1.25,  sell = 0.50, category = "Drinks" },
    ["whiskey"]             = { buy = 2.00,  sell = 0.80, category = "Drinks" },
    ["moonshine"]           = { buy = 4.50,  sell = 2.00, category = "Drinks" },

    -- Medical Supplies
    ["bandage"]             = { buy = 0.40,  sell = 0.15, category = "Medical" },
    ["health_tonic"]        = { buy = 1.50,  sell = 0.60, category = "Medical" },
    ["miracle_tonic"]       = { buy = 3.50,  sell = 1.40, category = "Medical" },
    ["snake_oil"]           = { buy = 1.80,  sell = 0.70, category = "Medical" },
    ["revive_medicine"]     = { buy = 5.00,  sell = 2.00, category = "Medical" },

    -- Tools & Equipment (Balanced Initial Investments)
    ["pickaxe"]             = { buy = 5.50,  sell = 2.00, category = "Tools" },
    ["axe"]                 = { buy = 4.50,  sell = 1.60, category = "Tools" },
    ["fishing_rod"]         = { buy = 7.50,  sell = 2.80, category = "Tools" },
    ["bucket"]              = { buy = 1.50,  sell = 0.50, category = "Tools" },
    ["wateringccan"]        = { buy = 2.25,  sell = 0.80, category = "Tools" },
    ["lockpick"]            = { buy = 12.00, sell = 4.00, category = "Tools" },

    -- Ammunition (Cents per Box)
    ["ammo_revolver"]       = { buy = 0.35,  sell = 0.12, category = "Ammunition" },
    ["ammo_pistol"]         = { buy = 0.35,  sell = 0.12, category = "Ammunition" },
    ["ammo_repeater"]       = { buy = 0.35,  sell = 0.12, category = "Ammunition" },
    ["ammo_rifle"]          = { buy = 0.40,  sell = 0.15, category = "Ammunition" },
    ["ammo_shotgun"]        = { buy = 0.40,  sell = 0.15, category = "Ammunition" },

    -- Weapons (Official RDO Catalogue Prices)
    ["weapon_revolver_cattleman"] = { buy = 50.00,  sell = 20.00, category = "Weapons" },
    ["weapon_revolver_schofield"] = { buy = 192.00, sell = 75.00, category = "Weapons" },
    ["weapon_repeater_carbine"]   = { buy = 90.00,  sell = 36.00, category = "Weapons" },
    ["weapon_repeater_winchester"]= { buy = 348.00, sell = 140.00,category = "Weapons" },
    ["weapon_rifle_boltaction"]   = { buy = 216.00, sell = 85.00, category = "Weapons" },
    ["weapon_shotgun_doublebarrel"]= { buy = 185.00,sell = 75.00, category = "Weapons" },

    -- Farming Seeds & Inputs (Cents)
    ["cornseed"]           = { buy = 0.08,  sell = 0.03, category = "Farming" },
    ["wheat_seed"]          = { buy = 0.10,  sell = 0.04, category = "Farming" },
    ["carrot_seed"]         = { buy = 0.12,  sell = 0.05, category = "Farming" },
    ["tobacco_seed"]        = { buy = 0.30,  sell = 0.10, category = "Farming" },
    ["fertilizer"]          = { buy = 0.25,  sell = 0.08, category = "Farming" },

    -- Harvested Crops (Pennies to Cents Earnings)
    ["corn"]                = { buy = 0.35,  sell = 0.18, category = "Farming" },
    ["wheat"]               = { buy = 0.45,  sell = 0.22, category = "Farming" },
    ["carrot"]              = { buy = 0.40,  sell = 0.20, category = "Farming" },
    ["tobacco"]             = { buy = 1.10,  sell = 0.60, category = "Farming" },

    -- Mining Ores & Processed Materials (Modest Cents)
    ["coal"]                = { buy = 0.35,  sell = 0.15, category = "Mining" },
    ["copper_ore"]          = { buy = 0.60,  sell = 0.25, category = "Mining" },
    ["iron_ore"]            = { buy = 0.85,  sell = 0.38, category = "Mining" },
    ["silver_ore"]          = { buy = 2.50,  sell = 1.25, category = "Mining" },
    ["gold_nugget"]         = { buy = 6.00,  sell = 3.00, category = "Mining" },
    ["iron_ingot"]          = { buy = 2.25,  sell = 1.10, category = "Mining" },
    ["gold_bar"]            = { buy = 50.00, sell = 25.00,category = "Mining" },

    -- Animal Pelts & Carcasses (Butcher Trade)
    ["pelt_poor"]           = { buy = 0.75,  sell = 0.35, category = "Hunting" },
    ["pelt_good"]           = { buy = 1.75,  sell = 0.90, category = "Hunting" },
    ["pelt_perfect"]        = { buy = 4.00,  sell = 2.10, category = "Hunting" },
    ["carcass_deer"]        = { buy = 4.50,  sell = 2.25, category = "Hunting" },
    ["carcass_bear"]        = { buy = 15.00, sell = 7.50, category = "Hunting" },
    ["alligator_skin"]      = { buy = 6.50,  sell = 3.50, category = "Hunting" },
}

-- ============================================================================
-- 3. JOB BASE PAYOUT & EXP FORMULAS (Cents Scale)
-- ============================================================================
Config.Economy.JobBaseRates = {
    ["farmer"]      = { basePay = 0.20, levelBonus = 0.02, tier = 1, baseXP = 15 },
    ["miner"]       = { basePay = 0.35, levelBonus = 0.04, tier = 2, baseXP = 25 },
    ["hunter"]      = { basePay = 0.45, levelBonus = 0.05, tier = 2, baseXP = 30 },
    ["lumberjack"]  = { basePay = 0.25, levelBonus = 0.03, tier = 1, baseXP = 20 },
    ["fisher"]      = { basePay = 0.20, levelBonus = 0.03, tier = 1, baseXP = 18 },
    ["bounty"]      = { basePay = 5.00, levelBonus = 0.50, tier = 3, baseXP = 100 },
    ["delivery"]    = { basePay = 3.50, levelBonus = 0.30, tier = 2, baseXP = 50 },
    ["police"]      = { salary  = 12.00,arrestBonus = 3.0, tier = 2, baseXP = 40 },
    ["doctor"]      = { feeShare= 0.70, reviveBonus = 2.0, tier = 2, baseXP = 35 },
    ["blacksmith"]  = { basePay = 1.25, levelBonus = 0.10, tier = 3, baseXP = 45 },
    ["trash"]       = { basePay = 0.25, levelBonus = 0.03, tier = 1, baseXP = 25 },
}

-- ============================================================================
-- 4. MONEY SINKS & ONGOING SYSTEM EXPENSES
-- ============================================================================
Config.Economy.MoneySinks = {
    -- Horse & Stable
    StableFeeDaily          = 1.50,   -- Daily maintenance per owned horse
    HorseReviveFee          = 15.00,  -- Cost to recover fallen horse at stable

    -- Housing & Real Estate
    PropertyTaxWeeklyRate   = 0.015,  -- 1.5% weekly property tax rate based on purchase value
    HousingUpkeepBase       = 5.00,   -- Weekly baseline maintenance fee

    -- Medical & Healthcare
    DoctorReviveBaseFee     = 10.00,  -- Base doctor revive/respawn fee
    DoctorRevivePercentCap  = 0.02,   -- Max 2% of player cash on hand for revive

    -- Banking & Financial
    BankWireTransferFee     = 1.00,   -- Flat fee per wire transaction
    BankWirePercentFee      = 0.01,   -- 1% fee on large transfers

    -- Repair & Maintenance
    ToolDurabilityRepairPer = 0.05,   -- $0.05 per 1% tool durability restored
    WeaponCleaningKitCost   = 3.50,   -- Cost for gun oil / cleaning supplies
}

-- ============================================================================
-- 5. CRIME & OUTLAW BALANCING
-- ============================================================================
Config.Economy.Crime = {
    HouseRobberyRewardMin   = 15.00,
    HouseRobberyRewardMax   = 45.00,
    StoreRobberyRewardMin   = 40.00,
    StoreRobberyRewardMax   = 110.00,
    BankRobberyRewardMin    = 250.00,
    BankRobberyRewardMax    = 600.00,
    TrainRobberyRewardMin   = 200.00,
    TrainRobberyRewardMax   = 500.00,

    -- Crime Cooldowns (Minutes)
    HouseRobberyCooldown    = 20,
    StoreRobberyCooldown    = 30,
    BankRobberyCooldown     = 60,
    TrainRobberyCooldown    = 45,

    -- Outlaw Equipment Costs
    DynamiteCost            = 40.00,
    LockpickCost            = 25.00,
}

-- ============================================================================
-- 6. ANTI-INFLATION & TRANSACTION AUDIT THRESHOLDS
-- ============================================================================
Config.Economy.AntiExploit = {
    MaxTransactionSingleVal = 2000.00, -- Single transaction flag threshold
    MaxCashTransferPerMin   = 500.00,  -- Cash drop/transfer rate limit
    MaxJobPayoutPerMin      = 150.00,  -- Maximum total job payouts permitted per minute
    AuditLogConsoleAlert    = true,    -- Log large transactions to server log
}

-- ============================================================================
-- 7. STARTER ORIGINS & CHARACTER BACKGROUND SELECTION
-- ============================================================================
Config.Economy.StarterOrigins = {
    Enabled = true,
    Origins = {
        ["hunter"] = {
            id = "hunter",
            label = (JRS_AR.text_37357aa3113d67bb),
            description = (JRS_AR.text_b274403807d753fc),
            money = 15.00,
            items = { { item = "Bread", count = 2 }, { item = "water", count = 2 }, { item = "p_crawdad01x", count = 3 } },
            jobXP = { job = "hunter", xp = 100 }
        },
        ["farmer"] = {
            id = "farmer",
            label = (JRS_AR.text_3d0abd1506cad25c),
            description = (JRS_AR.text_cbf68176cc9d579e),
            money = 15.00,
            items = { { item = "Bread", count = 2 }, { item = "water", count = 2 }, { item = "cornseed", count = 5 }, { item = "wateringccan", count = 1 } },
            jobXP = { job = "farmer", xp = 100 }
        },
        ["miner"] = {
            id = "miner",
            label = (JRS_AR.text_fc351fb2213802cf),
            description = (JRS_AR.text_fc969c749b285aa9),
            money = 15.00,
            items = { { item = "Bread", count = 2 }, { item = "water", count = 2 }, { item = "pickaxe", count = 1 } },
            jobXP = { job = "miner", xp = 100 }
        },
        ["outlaw"] = {
            id = "outlaw",
            label = (JRS_AR.text_d293b582e80db046),
            description = (JRS_AR.text_80a011c4eab9971f),
            money = 15.00,
            items = { { item = "Bread", count = 2 }, { item = "water", count = 2 }, { item = "whiskey", count = 1 }, { item = "lockpick", count = 1 } },
            jobXP = { job = "bounty", xp = 100 }
        },
        ["trader"] = {
            id = "trader",
            label = (JRS_AR.text_a8bd21117a485511),
            description = (JRS_AR.text_274c00f61c4df947),
            money = 15.00,
            items = { { item = "Bread", count = 3 }, { item = "water", count = 3 }, { item = "consumable_coffee", count = 1 } },
            jobXP = { job = "delivery", xp = 100 }
        },
        ["laborer"] = {
            id = "laborer",
            label = (JRS_AR.text_80bc4cb93345b904),
            description = (JRS_AR.text_9fe3c6f26433c5f8),
            money = 15.00,
            items = { { item = "Bread", count = 3 }, { item = "water", count = 3 } },
            coreXP = 50
        }
    }
}
end

-- Source section: config/taxes.lua
do
-- ============================================================================
-- jrs_core — CENTRALIZED MASTER TAXATION CONFIGURATION
-- ============================================================================
-- All scripts reference this central matrix for sales tax, property tax,
-- business tax, horse/luxury tax, service tax, transfer tax, and tax debt limits.
-- ============================================================================

Config = Config or {}
Config.Taxes = Config.Taxes or {}

-- Master Taxation System Enable Flag
Config.Taxes.Enabled = true

-- Destination of Tax Revenue:
-- 'sink' = 100% removed/destroyed from economy (Anti-Inflation Default)
-- 'treasury' = Deposited into central government account if enabled
Config.Taxes.Destination = "sink"

-- ============================================================================
-- 1. TAX CATEGORIES & RATES
-- ============================================================================
Config.Taxes.Categories = {
    -- Sales Tax: Consumer store & merchant purchases
    Sales = {
        enabled = true,
        rate = 0.03,            -- 3% Sales Tax on store purchases
        minTax = 0.01,          -- Minimum 1 cent tax
        includeInDisplay = true -- Communicate Base, Tax, and Total in UI
    },

    -- Property Tax: Real estate acquisition & weekly ownership tax
    Property = {
        enabled = true,
        purchaseRate = 0.02,    -- 2% tax on property purchase price
        weeklyRate = 0.015,     -- 1.5% weekly property ownership tax
        gracePeriodDays = 7,    -- 7 days grace period before debt accumulates
        maxDebtCap = 500.00,    -- Maximum unpaid tax debt cap before restriction
        lateFeeRate = 0.02,     -- 2% late fee on unpaid tax debt
    },

    -- Business Tax: Commercial business net profit tax
    Business = {
        enabled = true,
        rate = 0.04,            -- 4% tax on NET profit (operating expenses exempt)
        minProfitThreshold = 100.00, -- Minimum profit required before tax triggers
        deductExpenses = true   -- Deduct wages and supply costs before taxing
    },

    -- Horse & Stable Tax: Mount ownership & luxury animals
    Horse = {
        enabled = true,
        purchaseRate = 0.03,    -- 3% base horse sales tax
        luxuryThreshold = 500.00, -- Purchases above $500 trigger luxury rate
        luxuryRate = 0.05,      -- 5% tax on portion exceeding threshold
    },

    -- Service Tax: Paid services (Doctors, Barbers, Customizations, Repairs)
    Service = {
        enabled = true,
        rate = 0.03,            -- 3% Service Tax on paid services
        minTax = 0.05,
    },

    -- Transfer Tax: Large bank wire and player-to-player transfers
    Transfer = {
        enabled = true,
        threshold = 500.00,     -- Transfers above $500 trigger transfer tax
        rate = 0.01,            -- 1% transfer tax on large wire transactions
        maxTax = 50.00,         -- Maximum $50 transfer tax cap
        payor = "sender"        -- "sender" or "recipient" pays tax
    },

    -- Luxury Tax: General high-value luxury purchases
    Luxury = {
        enabled = true,
        threshold = 1000.00,    -- Purchases above $1,000 trigger general luxury tax
        rate = 0.05,            -- 5% tax on amount exceeding threshold
    }
}

-- ============================================================================
-- 2. TAX EXEMPTIONS (100% EXEMPT FROM TAXATION)
-- ============================================================================
Config.Taxes.Exemptions = {
    -- Job labor payouts are 100% tax exempt to protect beginner progression
    TaxJobSalaries = false,

    -- XP gains and level rewards are non-monetary and 100% tax exempt
    TaxXpRewards = false,

    -- Starter cash and starter equipment are 100% tax exempt
    TaxStarterAssets = false,

    -- System refunds and reversal transactions are 100% tax exempt
    TaxRefunds = false,

    -- Exempt jobs (e.g. Police on duty, Doctors on duty, Government officials)
    ExemptJobs = {
        ["police"] = true,
        ["doctor"] = true,
        ["government"] = true
    }
}

-- ============================================================================
-- 3. AUDIT LEDGER & RECEIPT SETTINGS
-- ============================================================================
Config.Taxes.Ledger = {
    LogToDatabase = true,       -- Record all tax receipts in jrs_tax_ledger
    ReceiptPrefix = "TX-",      -- Receipt ID prefix (e.g. TX-000123)
    ConsoleAuditAlert = false,  -- Console log high-value taxes
}
end

-- Source section: config/inputwheel.lua
do
Config.InputWheel = {
    Enabled = true,
    Debug = false,

    -- The native quick-select wheel maps SPACE to INPUT_QUICK_SHORTCUT_ABILITIES_MENU.
    -- jrs_core does not use Rockstar's shortcut-abilities sub-menu, and opening it can
    -- leave hud_quick_select stuck. Block only that wheel-specific action; normal SPACE
    -- (jump / prompts) remains untouched outside the wheel.
    DisableSpaceAbilitiesShortcut = true,
    SpaceAbilitiesControlHash = 0x9CC7A1A4,
    Notify = {
        Enabled = true,
        Event = 'jrs_core:sendAdvancedRightNotification',
        Title = 'Used:',
        Icon = 'inventory_items',
        Color = 'COLOR_WHITE',
        Duration = 5000,
        ShowAmount = true,
    },
    Sync = {
        RequestOnClientStartDelayMs = 3000,
        UseCooldownMs = 350,
        ServerPollMs = 2000,
        RequestAfterUseMs = 900,
    },
    WheelItems = {
        -- Fresh Water & Non-Alcoholic Drinks (Mapped to single-slot stamina restoratives / provisions, NEVER multi-slot tonics)
        water = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Fresh Water" },
        Water = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Fresh Water" },
        consumable_water = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Fresh Water" },
        clean_water_bottle = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Clean Water Bottle" },
        Clean_Water_Bottle = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Clean Water Bottle" },
        water_bottle = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Water Bottle" },
        Water_Bottle = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Water Bottle" },
        waterbottle = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Water Bottle" },
        WaterBottle = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Water Bottle" },
        consumable_raspberrywater = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Berry Water" },

        -- Coffee, Teas & Milks (Mapped to Stamina slot restoratives and provisions - no multi-slot duplicates)
        consumable_coffee = { nativeName = "consumable_restorative", useAmount = 1, notifyText = "Coffee" },
        coffee = { nativeName = "consumable_restorative", useAmount = 1, notifyText = "Coffee" },
        Coffee = { nativeName = "consumable_restorative", useAmount = 1, notifyText = "Coffee" },
        consumable_chocolatecoffee = { nativeName = "consumable_potent_restorative", useAmount = 1, notifyText = "Chocolate Coffee" },
        consumable_coffeecake = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Coffee Cake" },
        ginsengtea = { nativeName = "consumable_special_medicine", useAmount = 1, notifyText = "Ginseng Tea" },
        milk = { nativeName = "consumable_cheese_wedge", useAmount = 1, notifyText = "Fresh Milk" },
        a_milk = { nativeName = "consumable_cheese_wedge", useAmount = 1, notifyText = "Fresh Milk" },
        consumable_milk = { nativeName = "consumable_cheese_wedge", useAmount = 1, notifyText = "Fresh Milk" },

        -- Authentic RDO Alcohol & Moonshines
        beer = { nativeName = "consumable_rum", useAmount = 1, notifyText = "Beer" },
        consumable_beer = { nativeName = "consumable_rum", useAmount = 1, notifyText = "Beer" },
        whiskey = { nativeName = "consumable_whiskey", useAmount = 1, notifyText = "Whiskey" },
        whisky = { nativeName = "consumable_whiskey", useAmount = 1, notifyText = "Whiskey" },
        consumable_whiskey = { nativeName = "consumable_whiskey", useAmount = 1, notifyText = "Whiskey" },
        consumable_whiskey_used = { nativeName = "consumable_whiskey_used", useAmount = 1, notifyText = "Whiskey" },
        moonshine = { nativeName = "consumable_moonshine", useAmount = 1, notifyText = "Moonshine" },
        consumable_moonshine = { nativeName = "consumable_moonshine", useAmount = 1, notifyText = "Moonshine" },
        moonshineapple = { nativeName = "consumable_moonshine", useAmount = 1, notifyText = "Apple Moonshine" },
        moonshineraspberryp = { nativeName = "consumable_moonshine", useAmount = 1, notifyText = "Raspberry Moonshine" },
        wildCiderMoonshine = { nativeName = "consumable_moonshine", useAmount = 1, notifyText = "Wild Cider Moonshine" },
        tropicalPunchMoonshine = { nativeName = "consumable_moonshine", useAmount = 1, notifyText = "Tropical Punch Moonshine" },
        raspberryale = { nativeName = "consumable_rum", useAmount = 1, notifyText = "Raspberry Ale" },
        gin = { nativeName = "consumable_gin", useAmount = 1, notifyText = "Gin" },
        consumable_gin = { nativeName = "consumable_gin", useAmount = 1, notifyText = "Gin" },
        consumable_gin_used = { nativeName = "consumable_gin_used", useAmount = 1, notifyText = "Gin" },
        rum = { nativeName = "consumable_rum", useAmount = 1, notifyText = "Rum" },
        consumable_rum = { nativeName = "consumable_rum", useAmount = 1, notifyText = "Rum" },
        consumable_rum_used = { nativeName = "consumable_rum_used", useAmount = 1, notifyText = "Rum" },
        brandy = { nativeName = "consumable_brandy", useAmount = 1, notifyText = "Brandy" },
        consumable_brandy = { nativeName = "consumable_brandy", useAmount = 1, notifyText = "Brandy" },
        consumable_brandy_used = { nativeName = "consumable_brandy_used", useAmount = 1, notifyText = "Brandy" },
        wine = { nativeName = "consumable_brandy", useAmount = 1, notifyText = "Wine" },
        consumable_wine = { nativeName = "consumable_brandy", useAmount = 1, notifyText = "Wine" },
        vodka = { nativeName = "consumable_whiskey", useAmount = 1, notifyText = "Vodka" },
        tequila = { nativeName = "consumable_whiskey", useAmount = 1, notifyText = "Tequila" },
        consumable_tequila = { nativeName = "consumable_whiskey", useAmount = 1, notifyText = "Tequila Bottle" },

        -- Apples, Peaches & Fresh Produce
        apple = { nativeName = "consumable_apple", useAmount = 1, notifyText = "Fresh Apple" },
        Applee = { nativeName = "consumable_apple", useAmount = 1, notifyText = "Fresh Apple" },
        golden_apple = { nativeName = "consumable_apple", useAmount = 1, notifyText = "Golden Apple" },
        consumable_apple = { nativeName = "consumable_apple", useAmount = 1, notifyText = "Fresh Apple" },
        peach = { nativeName = "consumable_peach", useAmount = 1, notifyText = "Fresh Peach" },
        consumable_peach = { nativeName = "consumable_peach", useAmount = 1, notifyText = "Fresh Peach" },
        orangees = { nativeName = "consumable_peach", useAmount = 1, notifyText = "Fresh Orange" },
        Creekplum = { nativeName = "consumable_peach", useAmount = 1, notifyText = "Creek Plum" },
        consumable_pear = { nativeName = "consumable_pear", useAmount = 1, notifyText = "Pear" },
        carrot = { nativeName = "consumable_carrot", useAmount = 1, notifyText = "Carrot" },
        carrots = { nativeName = "consumable_carrot", useAmount = 1, notifyText = "Carrot" },
        consumable_carrot = { nativeName = "consumable_carrot", useAmount = 1, notifyText = "Carrot" },
        corn = { nativeName = "consumable_corn", useAmount = 1, notifyText = "Corn" },
        consumable_corn = { nativeName = "consumable_corn", useAmount = 1, notifyText = "Corn" },
        consumable_beets = { nativeName = "consumable_beets", useAmount = 1, notifyText = "Beets" },
        potato = { nativeName = "consumable_beets", useAmount = 1, notifyText = "Potato" },
        consumable_celery = { nativeName = "consumable_celery", useAmount = 1, notifyText = "Celery" },
        consumable_tomato = { nativeName = "consumable_apple", useAmount = 1, notifyText = "Fresh Tomato" },
        grapes = { nativeName = "consumable_herb_black_berry", useAmount = 1, notifyText = "Fresh Grapes" },
        consumable_fruitsalad = { nativeName = "consumable_peaches_can", useAmount = 1, notifyText = "Fruit Salad" },
        consumable_veggies = { nativeName = "consumable_corn", useAmount = 1, notifyText = "Cooked Vegetables" },

        -- RDO Canned Provisions
        consumable_apricots_can = { nativeName = "consumable_apricots_can", useAmount = 1, notifyText = "Canned Apricots" },
        consumable_baked_beans_can = { nativeName = "consumable_baked_beans_can", useAmount = 1, notifyText = "Baked Beans" },
        beans = { nativeName = "consumable_baked_beans_can", useAmount = 1, notifyText = "Baked Beans" },
        canned_beans = { nativeName = "consumable_baked_beans_can", useAmount = 1, notifyText = "Baked Beans" },
        consumable_cornedbeef_can = { nativeName = "consumable_cornedbeef_can", useAmount = 1, notifyText = "Corned Beef" },
        consumable_salmon_can = { nativeName = "consumable_salmon_can", useAmount = 1, notifyText = "Canned Salmon" },
        consumable_peaches_can = { nativeName = "consumable_peaches_can", useAmount = 1, notifyText = "Canned Peaches" },
        consumable_sweet_corn_can = { nativeName = "consumable_sweet_corn_can", useAmount = 1, notifyText = "Canned Sweet Corn" },
        consumable_strawberries_can = { nativeName = "consumable_strawberries_can", useAmount = 1, notifyText = "Canned Strawberries" },
        consumable_pineapples_can = { nativeName = "consumable_pineapples_can", useAmount = 1, notifyText = "Canned Pineapples" },
        consumable_peas_can = { nativeName = "consumable_peas_can", useAmount = 1, notifyText = "Canned Peas" },
        consumable_kidneybeans_can = { nativeName = "consumable_kidneybeans_can", useAmount = 1, notifyText = "Kidney Beans" },
        kidneybeans = { nativeName = "consumable_kidneybeans_can", useAmount = 1, notifyText = "Kidney Beans" },

        -- Dry Goods, Rations, Breads & Sweets
        bread = { nativeName = "consumable_bread_chunk", useAmount = 1, notifyText = "Bread" },
        Bread = { nativeName = "consumable_bread_chunk", useAmount = 1, notifyText = "Bread" },
        consumable_bread = { nativeName = "consumable_bread_chunk", useAmount = 1, notifyText = "Bread" },
        consumable_bread_chunk = { nativeName = "consumable_bread_chunk", useAmount = 1, notifyText = "Bread Chunk" },
        consumable_bread_roll = { nativeName = "consumable_bread_roll", useAmount = 1, notifyText = "Bread Roll" },
        consumable_biscuit_box = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Assorted Biscuits" },
        consumable_poundcake = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Pound Cake" },
        consumable_crumbcake = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Crumb Cake" },
        consumable_cupcake = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Cupcake" },
        consumable_grapejelly = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Grape Jelly" },
        crackers = { nativeName = "consumable_crackers", useAmount = 1, notifyText = "Crackers" },
        consumable_crackers = { nativeName = "consumable_crackers", useAmount = 1, notifyText = "Crackers" },
        cheese = { nativeName = "consumable_cheese_wedge", useAmount = 1, notifyText = "Cheese" },
        consumable_cheese_wedge = { nativeName = "consumable_cheese_wedge", useAmount = 1, notifyText = "Cheese Wedge" },
        butter = { nativeName = "consumable_cheese_wedge", useAmount = 1, notifyText = "Butter" },
        a_egg = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Fresh Egg" },
        egg = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Fresh Egg" },
        boiled_egg = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Boiled Egg" },
        boiledegg = { nativeName = "consumable_biscuit_box", useAmount = 1, notifyText = "Boiled Egg" },
        consumable_oat_cakes = { nativeName = "consumable_oat_cakes", useAmount = 1, notifyText = "Oatcakes" },
        jerky = { nativeName = "consumable_jerky", useAmount = 1, notifyText = "Salted Beef Jerky" },
        consumable_jerky = { nativeName = "consumable_jerky", useAmount = 1, notifyText = "Salted Beef Jerky" },
        consumable_jerky_venison = { nativeName = "consumable_jerky_venison", useAmount = 1, notifyText = "Salted Venison Jerky" },
        consumable_game = { nativeName = "consumable_jerky", useAmount = 1, notifyText = "Jerkied Game Meat" },
        consumable_offal = { nativeName = "consumable_offal", useAmount = 1, notifyText = "Offal" },
        Chocolate = { nativeName = "consumable_chocolate_bar", useAmount = 1, notifyText = "Chocolate Bar" },
        consumable_chocolate = { nativeName = "consumable_chocolate_bar", useAmount = 1, notifyText = "Chocolate Bar" },
        consumable_chocolate_bar = { nativeName = "consumable_chocolate_bar", useAmount = 1, notifyText = "Chocolate Bar" },
        consumable_chocolatecake = { nativeName = "consumable_chocolate_bar", useAmount = 1, notifyText = "Chocolate Cake" },
        consumable_candy_bag = { nativeName = "consumable_candy_bag", useAmount = 1, notifyText = "Candy Bag" },
        consumable_caramel = { nativeName = "consumable_candy_bag", useAmount = 1, notifyText = "Caramel" },
        consumable_peppermint = { nativeName = "consumable_peppermint", useAmount = 1, notifyText = "Peppermint" },
        consumable_sugarcube = { nativeName = "consumable_sugarcube", useAmount = 1, notifyText = "Sugar Cube" },
        honey = { nativeName = "consumable_sugarcube", useAmount = 1, notifyText = "Raw Honey" },
        apiary_honey = { nativeName = "consumable_sugarcube", useAmount = 1, notifyText = "Raw Honey" },
        apiary_honey2 = { nativeName = "consumable_sugarcube", useAmount = 1, notifyText = "Quality Honey" },
        apiary_honey3 = { nativeName = "consumable_sugarcube", useAmount = 1, notifyText = "Premium Honey" },

        -- Saloon Meals, Steaks & Prepared Dishes
        steak = { nativeName = "consumable_meat_prime_beef_cooked", useAmount = 1, notifyText = "Steak" },
        steakeggs = { nativeName = "consumable_meat_big_game_cooked", useAmount = 1, notifyText = "Steak and Eggs" },
        steakveg = { nativeName = "consumable_meat_game_cooked", useAmount = 1, notifyText = "Steak with Veggies" },
        sausage = { nativeName = "consumable_meat_tender_pork_cooked", useAmount = 1, notifyText = "Sausage" },
        shrimps = { nativeName = "consumable_meat_crustacean_cooked", useAmount = 1, notifyText = "Deluxe Shrimp Stew" },
        consumable_chickenpie = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Chicken Pie" },
        consumable_steakpie = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Steak Pie" },
        consumable_peachcobbler = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Peach Cobbler" },
        trayoffood = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Saloon Food Tray" },
        vegstew = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Vegetable Stew" },
        consumable_meat_greavy = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Hearty Meat Stew" },
        consumable_crafted_super_meal = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Camp Stew" },
        special_camp_stew = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Camp Stew" },
        cowboy_feast = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Cowboy Feast" },
        consumable_breakfast = { nativeName = "consumable_crafted_super_meal", useAmount = 1, notifyText = "Breakfast" },

        -- Plain Cooked Meats & Fish (Campfire)
        consumable_big_game_meat_cooked = { nativeName = "consumable_big_game_meat_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Big Game Meat" },
        consumable_game_meat_cooked = { nativeName = "consumable_game_meat_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Game Meat" },
        consumable_prime_beef_cooked = { nativeName = "consumable_prime_beef_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Prime Beef" },
        consumable_tender_pork_cooked = { nativeName = "consumable_tender_pork_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Tender Pork" },
        consumable_gristly_mutton_cooked = { nativeName = "consumable_gristly_mutton_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Gristly Mutton" },
        consumable_mature_venison_cooked = { nativeName = "consumable_mature_venison_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Mature Venison" },
        consumable_crustacean_meat_cooked = { nativeName = "consumable_crustacean_meat_mint_cooked", useAmount = 1, notifyText = "Cooked Crustacean Meat" },
        consumable_flakey_fish_cooked = { nativeName = "consumable_flakey_fish_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Flakey Fish" },
        consumable_succulent_fish_cooked = { nativeName = "consumable_succulent_fish_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Succulent Fish" },
        consumable_plump_bird_cooked = { nativeName = "consumable_plump_bird_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Plump Bird" },
        consumable_exotic_bird_cooked = { nativeName = "consumable_exotic_bird_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Exotic Bird" },
        consumable_salmon = { nativeName = "consumable_meat_flakey_fish_cooked", useAmount = 1, notifyText = "Dried Salmon" },
        consumable_trout = { nativeName = "consumable_meat_succulent_fish_cooked", useAmount = 1, notifyText = "Cooked Trout" },
        consumable_bluegil = { nativeName = "consumable_meat_flakey_fish_cooked", useAmount = 1, notifyText = "Dried Bluegill" },
        fishmeat = { nativeName = "consumable_meat_flakey_fish_cooked", useAmount = 1, notifyText = "Cooked Fish" },
        Gamey_Meat = { nativeName = "consumable_meat_game_cooked", useAmount = 1, notifyText = "Gamey Meat" },
        Pork_Meat = { nativeName = "consumable_meat_tender_pork_cooked", useAmount = 1, notifyText = "Pork Meat" },
        pork = { nativeName = "consumable_meat_tender_pork_cooked", useAmount = 1, notifyText = "Pork" },
        Mutton = { nativeName = "consumable_meat_gristly_mutton_cooked", useAmount = 1, notifyText = "Mutton" },
        legendary_onwolf_meat = { nativeName = "consumable_meat_big_game_cooked", useAmount = 1, notifyText = "Wolf Roast" },
        meat = { nativeName = "consumable_game_meat_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Meat" },
        raw_meat = { nativeName = "consumable_game_meat_wild_mint_cooked", useAmount = 1, notifyText = "Meat" },
        cookedpork = { nativeName = "consumable_tender_pork_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Pork" },
        cookedbird = { nativeName = "consumable_plump_bird_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Bird" },
        cookedsmallgame = { nativeName = "consumable_game_meat_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Small Game" },
        cookedbluegil = { nativeName = "consumable_flakey_fish_wild_mint_cooked", useAmount = 1, notifyText = "Cooked Fish" },
        SaltedCookedBigGameMeat = { nativeName = "consumable_big_game_meat_wild_mint_cooked", useAmount = 1, notifyText = "Salted Cooked Big Game Meat" },

        -- Seasoned Cooked Meats (Oregano, Thyme, Wild Mint)
        consumable_big_game_meat_oregano_cooked = { nativeName = "consumable_big_game_meat_oregano_cooked", useAmount = 1, notifyText = "Oregano Big Game Meat" },
        consumable_big_game_meat_thyme_cooked = { nativeName = "consumable_big_game_meat_thyme_cooked", useAmount = 1, notifyText = "Thyme Big Game Meat" },
        consumable_big_game_meat_wild_mint_cooked = { nativeName = "consumable_big_game_meat_wild_mint_cooked", useAmount = 1, notifyText = "Mint Big Game Meat" },
        consumable_game_meat_oregano_cooked = { nativeName = "consumable_game_meat_oregano_cooked", useAmount = 1, notifyText = "Oregano Game Meat" },
        consumable_game_meat_thyme_cooked = { nativeName = "consumable_game_meat_thyme_cooked", useAmount = 1, notifyText = "Thyme Game Meat" },
        consumable_game_meat_wild_mint_cooked = { nativeName = "consumable_game_meat_wild_mint_cooked", useAmount = 1, notifyText = "Mint Game Meat" },
        consumable_prime_beef_oregano_cooked = { nativeName = "consumable_prime_beef_oregano_cooked", useAmount = 1, notifyText = "Oregano Prime Beef" },
        consumable_prime_beef_thyme_cooked = { nativeName = "consumable_prime_beef_thyme_cooked", useAmount = 1, notifyText = "Thyme Prime Beef" },
        consumable_prime_beef_wild_mint_cooked = { nativeName = "consumable_prime_beef_wild_mint_cooked", useAmount = 1, notifyText = "Mint Prime Beef" },
        consumable_tender_pork_oregano_cooked = { nativeName = "consumable_tender_pork_oregano_cooked", useAmount = 1, notifyText = "Oregano Tender Pork" },
        consumable_tender_pork_thyme_cooked = { nativeName = "consumable_tender_pork_thyme_cooked", useAmount = 1, notifyText = "Thyme Tender Pork" },
        consumable_tender_pork_wild_mint_cooked = { nativeName = "consumable_tender_pork_wild_mint_cooked", useAmount = 1, notifyText = "Mint Tender Pork" },
        consumable_gristly_mutton_oregano_cooked = { nativeName = "consumable_gristly_mutton_oregano_cooked", useAmount = 1, notifyText = "Oregano Mutton" },
        consumable_gristly_mutton_thyme_cooked = { nativeName = "consumable_gristly_mutton_thyme_cooked", useAmount = 1, notifyText = "Thyme Mutton" },
        consumable_gristly_mutton_wild_mint_cooked = { nativeName = "consumable_gristly_mutton_wild_mint_cooked", useAmount = 1, notifyText = "Mint Mutton" },
        consumable_mature_venison_oregano_cooked = { nativeName = "consumable_mature_venison_oregano_cooked", useAmount = 1, notifyText = "Oregano Venison" },
        consumable_mature_venison_thyme_cooked = { nativeName = "consumable_mature_venison_thyme_cooked", useAmount = 1, notifyText = "Thyme Venison" },
        consumable_mature_venison_wild_mint_cooked = { nativeName = "consumable_mature_venison_wild_mint_cooked", useAmount = 1, notifyText = "Mint Venison" },
        consumable_crustacean_meat_mint_cooked = { nativeName = "consumable_crustacean_meat_mint_cooked", useAmount = 1, notifyText = "Mint Crustacean" },
        consumable_crustacean_meat_oregano_cooked = { nativeName = "consumable_crustacean_meat_oregano_cooked", useAmount = 1, notifyText = "Oregano Crustacean" },
        consumable_crustacean_meat_thyme_cooked = { nativeName = "consumable_crustacean_meat_thyme_cooked", useAmount = 1, notifyText = "Thyme Crustacean" },
        consumable_flakey_fish_oregano_cooked = { nativeName = "consumable_flakey_fish_oregano_cooked", useAmount = 1, notifyText = "Oregano Fish" },
        consumable_flakey_fish_thyme_cooked = { nativeName = "consumable_flakey_fish_thyme_cooked", useAmount = 1, notifyText = "Thyme Fish" },
        consumable_flakey_fish_wild_mint_cooked = { nativeName = "consumable_flakey_fish_wild_mint_cooked", useAmount = 1, notifyText = "Mint Fish" },
        consumable_succulent_fish_oregano_cooked = { nativeName = "consumable_succulent_fish_oregano_cooked", useAmount = 1, notifyText = "Oregano Succulent Fish" },
        consumable_succulent_fish_thyme_cooked = { nativeName = "consumable_succulent_fish_thyme_cooked", useAmount = 1, notifyText = "Thyme Succulent Fish" },
        consumable_succulent_fish_wild_mint_cooked = { nativeName = "consumable_succulent_fish_wild_mint_cooked", useAmount = 1, notifyText = "Mint Succulent Fish" },
        consumable_plump_bird_oregano_cooked = { nativeName = "consumable_plump_bird_oregano_cooked", useAmount = 1, notifyText = "Oregano Bird" },
        consumable_plump_bird_thyme_cooked = { nativeName = "consumable_plump_bird_thyme_cooked", useAmount = 1, notifyText = "Thyme Bird" },
        consumable_plump_bird_wild_mint_cooked = { nativeName = "consumable_plump_bird_wild_mint_cooked", useAmount = 1, notifyText = "Mint Bird" },
        consumable_exotic_bird_oregano_cooked = { nativeName = "consumable_exotic_bird_oregano_cooked", useAmount = 1, notifyText = "Oregano Exotic Bird" },
        consumable_exotic_bird_thyme_cooked = { nativeName = "consumable_exotic_bird_thyme_cooked", useAmount = 1, notifyText = "Thyme Exotic Bird" },
        consumable_exotic_bird_wild_mint_cooked = { nativeName = "consumable_exotic_bird_wild_mint_cooked", useAmount = 1, notifyText = "Mint Exotic Bird" },

        -- Wild Berries & Foraged Herbs
        Black_Berry = { nativeName = "consumable_herb_black_berry", useAmount = 1, notifyText = "Blackberry" },
        Blackberry = { nativeName = "consumable_herb_black_berry", useAmount = 1, notifyText = "Blackberry" },
        blueberry = { nativeName = "consumable_herb_black_berry", useAmount = 1, notifyText = "Blueberry" },
        Blueberries = { nativeName = "consumable_herb_black_berry", useAmount = 1, notifyText = "Blueberries" },
        Black_Currant = { nativeName = "consumable_herb_black_currant", useAmount = 1, notifyText = "Black Currant" },
        Golden_Currant = { nativeName = "consumable_herb_golden_currant", useAmount = 1, notifyText = "Golden Currant" },
        Red_Raspberry = { nativeName = "consumable_herb_red_raspberry", useAmount = 1, notifyText = "Red Raspberry" },
        Wintergreen_Berry = { nativeName = "consumable_herb_wintergreen_berry", useAmount = 1, notifyText = "Wintergreen Berry" },
        Evergreen_Huckleberry = { nativeName = "consumable_herb_evergreen_huckleberry", useAmount = 1, notifyText = "Evergreen Huckleberry" },
        mulberry = { nativeName = "consumable_herb_black_berry", useAmount = 1, notifyText = "Mulberry" },
        blackmulberry = { nativeName = "consumable_herb_black_berry", useAmount = 1, notifyText = "Black Mulberry" },
        Bay_Bolete = { nativeName = "consumable_herb_bay_bolete", useAmount = 1, notifyText = "Bay Bolete" },
        Chanterelles = { nativeName = "consumable_herb_chanterelles", useAmount = 1, notifyText = "Chanterelles" },
        Parasol_Mushroom = { nativeName = "consumable_herb_parasol_mushroom", useAmount = 1, notifyText = "Parasol Mushroom" },
        Rams_Head = { nativeName = "consumable_herb_rams_head", useAmount = 1, notifyText = "Ram's Head" },
        Wild_Mint = { nativeName = "consumable_herb_wild_mint", useAmount = 1, notifyText = "Wild Mint" },
        Wild_Rhubarb = { nativeName = "consumable_herb_burdock_root", useAmount = 1, notifyText = "Wild Rhubarb" },
        Burdock_Root = { nativeName = "consumable_herb_burdock_root", useAmount = 1, notifyText = "Burdock Root" },
        Crows_Garlic = { nativeName = "consumable_herb_burdock_root", useAmount = 1, notifyText = "Crow's Garlic" },
        aloe_vera = { nativeName = "consumable_herb_burdock_root", useAmount = 1, notifyText = "Aloe Vera" },
        consumable_herb_oregano = { nativeName = "consumable_herb_oregano", useAmount = 1, notifyText = "Oregano" },

        -- Authentic RDO Tonics & Remedies
        consumable_medicine = { nativeName = "consumable_medicine", useAmount = 1, notifyText = "Health Cure" },
        consumable_medicine_used = { nativeName = "consumable_medicine_used", useAmount = 1, notifyText = "Health Cure" },
        consumable_potent_medicine = { nativeName = "consumable_potent_medicine", useAmount = 1, notifyText = "Potent Health Cure" },
        consumable_snake_oil = { nativeName = "consumable_snake_oil", useAmount = 1, notifyText = "Snake Oil" },
        consumable_snake_oil_used = { nativeName = "consumable_snake_oil_used", useAmount = 1, notifyText = "Snake Oil" },
        consumable_potent_snake_oil = { nativeName = "consumable_potent_snake_oil", useAmount = 1, notifyText = "Potent Snake Oil" },
        consumable_restorative = { nativeName = "consumable_restorative", useAmount = 1, notifyText = "Bitters" },
        consumable_restorative_used = { nativeName = "consumable_restorative_used", useAmount = 1, notifyText = "Bitters" },
        consumable_potent_restorative = { nativeName = "consumable_potent_restorative", useAmount = 1, notifyText = "Potent Bitters" },
        consumable_tonic = { nativeName = "consumable_tonic", useAmount = 1, notifyText = "Miracle Tonic" },
        consumable_tonic_used = { nativeName = "consumable_tonic_used", useAmount = 1, notifyText = "Miracle Tonic" },
        consumable_potent_tonic = { nativeName = "consumable_potent_tonic", useAmount = 1, notifyText = "Potent Miracle Tonic" },
        fish_oil = { nativeName = "consumable_special_restorative", useAmount = 1, notifyText = "Pure Fish Oil" },

        -- Tobacco, Cigars & Smokes
        consumable_chewing_tobacco = { nativeName = "consumable_chewing_tobacco", useAmount = 1, notifyText = "Chewing Tobacco" },
        consumable_chewing_tobacco_used = { nativeName = "consumable_chewing_tobacco_used", useAmount = 1, notifyText = "Chewing Tobacco" },
        consumable_cigar = { nativeName = "consumable_cigar", useAmount = 1, notifyText = "Cigar" },
        cigar = { nativeName = "consumable_cigar", useAmount = 1, notifyText = "Cigar" },
        consumable_cigarette_box = { nativeName = "consumable_cigarette_box", useAmount = 1, notifyText = "Cigarettes" },
        cigarette = { nativeName = "consumable_cigarette_box", useAmount = 1, notifyText = "Cigarettes" },
        consumable_cigarette_box_cheap = { nativeName = "consumable_cigarette_box_cheap", useAmount = 1, notifyText = "Cheap Cigarettes" },
        cigarette_indigo = { nativeName = "consumable_cigarette_box_cheap", useAmount = 1, notifyText = "Indigo Cigarettes" },
        joint = { nativeName = "consumable_cigar", useAmount = 1, notifyText = "Joint" },
        desert_chronic = { nativeName = "consumable_cigar", useAmount = 1, notifyText = "Desert Chronic" },
        exoticjoint = { nativeName = "consumable_cigar", useAmount = 1, notifyText = "Exotic Joint" },
        anejocigar = { nativeName = "consumable_cigar", useAmount = 1, notifyText = "Anejo Cigar" },
        corojocigar = { nativeName = "consumable_cigar", useAmount = 1, notifyText = "Corojo Cigar" },
        madurocigar = { nativeName = "consumable_cigar", useAmount = 1, notifyText = "Maduro Cigar" },
        robustocigar = { nativeName = "consumable_cigar", useAmount = 1, notifyText = "Robusto Cigar" },
        consumable_cocaine_chewing_gum = { nativeName = "consumable_cocaine_chewing_gum", useAmount = 1, notifyText = "Cocaine Gum" },
        consumable_cocaine_chewing_gum_used = { nativeName = "consumable_cocaine_chewing_gum_used", useAmount = 1, notifyText = "Cocaine Gum" },

        -- Horse Care & Baits
        consumable_sugarcube = { nativeName = "consumable_sugarcube", useAmount = 1, notifyText = "Sugar Cube" },
        sugarcube = { nativeName = "consumable_sugarcube", useAmount = 1, notifyText = "Sugar Cube" },
        consumable_horse_meal = { nativeName = "consumable_horse_meal", useAmount = 1, notifyText = "Horse Meal" },
        consumable_haycube = { nativeName = "consumable_haycube", useAmount = 1, notifyText = "Haycube" },
        haycube = { nativeName = "consumable_haycube", useAmount = 1, notifyText = "Haycube" },
        consumable_horse_peppermints = { nativeName = "consumable_peppermint", useAmount = 1, notifyText = "Peppermints" },
        consumable_horse_medicine = { nativeName = "consumable_horse_medicine", useAmount = 1, notifyText = "Horse Medicine" },
        consumable_horse_medicine_used = { nativeName = "consumable_horse_medicine_used", useAmount = 1, notifyText = "Horse Medicine" },
        consumable_horse_medicine_potent = { nativeName = "consumable_potent_horse_medicine", useAmount = 1, notifyText = "Potent Horse Medicine" },
        consumable_potent_horse_medicine = { nativeName = "consumable_potent_horse_medicine", useAmount = 1, notifyText = "Potent Horse Medicine" },
        consumable_horse_special_medicine = { nativeName = "consumable_special_horse_medicine", useAmount = 1, notifyText = "Special Horse Medicine" },
        consumable_special_horse_medicine = { nativeName = "consumable_special_horse_medicine", useAmount = 1, notifyText = "Special Horse Medicine" },
        consumable_horse_stimulant = { nativeName = "consumable_horse_stimulant", useAmount = 1, notifyText = "Horse Stimulant" },
        consumable_horse_stimulant_used = { nativeName = "consumable_horse_stimulant_used", useAmount = 1, notifyText = "Horse Stimulant" },
        consumable_horse_stimulant_potent = { nativeName = "consumable_potent_horse_stimulant", useAmount = 1, notifyText = "Potent Horse Stimulant" },
        consumable_potent_horse_stimulant = { nativeName = "consumable_potent_horse_stimulant", useAmount = 1, notifyText = "Potent Horse Stimulant" },
        consumable_horse_special_stimulant_crafted = { nativeName = "consumable_special_horse_stimulant_crafted", useAmount = 1, notifyText = "Special Horse Stimulant" },
        consumable_special_horse_stimulant_crafted = { nativeName = "consumable_special_horse_stimulant_crafted", useAmount = 1, notifyText = "Special Horse Stimulant" },
        consumable_horse_reviver = { nativeName = "consumable_horse_reviver", useAmount = 1, notifyText = "Horse Reviver" },
        consumable_special_horse_reviver_crafted = { nativeName = "consumable_special_horse_reviver_crafted", useAmount = 1, notifyText = "Special Horse Reviver" },
        consumable_predator_bait = { nativeName = "consumable_predator_bait", useAmount = 1, notifyText = "Predator Bait" },
        consumable_potent_predator_bait = { nativeName = "consumable_potent_predator_bait", useAmount = 1, notifyText = "Potent Predator Bait" },
        consumable_herbivore_bait = { nativeName = "consumable_herbivore_bait", useAmount = 1, notifyText = "Herbivore Bait" },
        consumable_potent_herbivore_bait = { nativeName = "consumable_potent_herbivore_bait", useAmount = 1, notifyText = "Potent Herbivore Bait" },
        kit_horse_brush = { nativeName = "kit_horse_brush", useAmount = 1, notifyText = "Horse Brush" },
        provision_hrlm_brush_horse = { nativeName = "kit_horse_brush", useAmount = 1, notifyText = "Horse Brush" },
        kit_camp = { nativeName = "kit_camp", useAmount = 1, notifyText = "Camp" },
        kit_camp_simple = { nativeName = "kit_camp_simple", useAmount = 1, notifyText = "Simple Camp" },
        upgrade_upg_mortar_pestle = { nativeName = "upgrade_upg_mortar_pestle", useAmount = 1, notifyText = "Mortar & Pestle" },
    },
}

-- ---------------------------------------------------------------------------
-- Items that are NOT listed in WheelItems above still reach the wheel when they are
-- food / drink AND the inventory can really use them (usable = 1 with a registered
-- callback). They are mirrored as the generic native below, so every edible/drinkable
-- item in the bag has an entry. Add a proper mapping to WheelItems to pick a nicer icon.
-- ---------------------------------------------------------------------------
Config.InputWheel.AutoNative = {
    Categories = {
        food = 'consumable_bread_chunk',
        provisions = 'consumable_bread_chunk',
        drink = 'consumable_restorative',
    },
    ExcludePatterns = { '^dog_', '^animal_' },
}

-- The native item database silently rejects a name it does not know (the item then never
-- shows on the wheel). The client checks every nativeName with ItemdatabaseIsKeyValid and,
-- when it is rejected, tries these known-good natives in order instead.
local DRINK_FALLBACK = { 'consumable_restorative', 'consumable_potent_restorative', 'consumable_special_restorative', 'consumable_whiskey' }
local FOOD_FALLBACK = { 'consumable_bread_chunk', 'consumable_biscuit_box', 'consumable_crackers', 'consumable_apple' }
local MEAT_FALLBACK = { 'consumable_jerky', 'consumable_cornedbeef_can', 'consumable_bread_chunk' }

Config.InputWheel.FallbackNatives = { generic = FOOD_FALLBACK, drink = DRINK_FALLBACK }

for _, entry in pairs(Config.InputWheel.WheelItems) do
    local native = entry.nativeName
    local cooked = native:match('^consumable_meat_(.+)_cooked$')
    if cooked then
        local list = { 'consumable_' .. cooked .. '_wild_mint_cooked' }
        for i = 1, #MEAT_FALLBACK do list[#list + 1] = MEAT_FALLBACK[i] end
        entry.fallback = list
    elseif native:find('restorative', 1, true) or native:find('medicine', 1, true)
        or native:find('tonic', 1, true) or native:find('whiskey', 1, true)
        or native:find('rum', 1, true) or native:find('gin', 1, true)
        or native:find('brandy', 1, true) or native:find('moonshine', 1, true) then
        entry.fallback = DRINK_FALLBACK
    else
        entry.fallback = FOOD_FALLBACK
    end
end

-- ---------------------------------------------------------------------------
-- Substitution: the native wheel only lists items the game itself files under a wheel slot.
-- Any item whose native is NOT in ShownNatives takes the place of a native from Substitutes instead.
-- Each item gets its own unused entry, mapped strictly to single-slot natives to prevent duplication.
-- ---------------------------------------------------------------------------
Config.InputWheel.SubstituteUnlisted = true

Config.InputWheel.ShownNatives = {
    -- Provisions: Canned Goods
    'consumable_apricots_can', 'consumable_baked_beans_can', 'consumable_cornedbeef_can',
    'consumable_salmon_can', 'consumable_peaches_can', 'consumable_sweet_corn_can',
    'consumable_strawberries_can', 'consumable_pineapples_can', 'consumable_peas_can',
    'consumable_kidneybeans_can',

    -- Provisions: Dry Goods, Biscuits, Sweets, Fruits & Veggies
    'consumable_biscuit_box', 'consumable_crackers', 'consumable_cheese_wedge',
    'consumable_oat_cakes', 'consumable_jerky', 'consumable_chocolate_bar',
    'consumable_candy_bag', 'consumable_apple', 'consumable_peach', 'consumable_pear',
    'consumable_carrot', 'consumable_corn', 'consumable_beets', 'consumable_celery',
    'consumable_peppermint', 'consumable_sugarcube',

    -- Provisions: Alcohol
    'consumable_whiskey', 'consumable_whiskey_used', 'consumable_gin', 'consumable_gin_used',
    'consumable_rum', 'consumable_rum_used', 'consumable_brandy', 'consumable_brandy_used',
    'consumable_moonshine',

    -- Health Tonics / Cures (Health slot only)
    'consumable_medicine', 'consumable_medicine_used', 'consumable_potent_medicine',
    'consumable_special_medicine',

    -- Stamina Tonics / Bitters / Restoratives (Stamina slot only)
    'consumable_restorative', 'consumable_restorative_used', 'consumable_potent_restorative',
    'consumable_special_restorative',

    -- Dead Eye Tonics / Snake Oil (Dead Eye slot only)
    'consumable_snake_oil', 'consumable_snake_oil_used', 'consumable_potent_snake_oil',
    'consumable_special_snake_oil',

    -- Genuine Miracle Tonics (Only for actual player-owned Miracle Tonic items)
    'consumable_tonic', 'consumable_tonic_used', 'consumable_potent_tonic', 'consumable_special_tonic',

    -- Tobacco, Cigars & Smokes (Dead Eye / Tobacco slot)
    'consumable_chewing_tobacco', 'consumable_chewing_tobacco_used', 'consumable_cigar',
    'consumable_cigarette_box', 'consumable_cigarette_box_cheap',
    'consumable_cocaine_chewing_gum', 'consumable_cocaine_chewing_gum_used',

    -- Horse Care, Stimulants, Revivers & Baits (Horse slot)
    'consumable_haycube', 'consumable_sugarcube', 'consumable_horse_meal',
    'consumable_horse_medicine', 'consumable_horse_medicine_used',
    'consumable_potent_horse_medicine', 'consumable_special_horse_medicine',
    'consumable_horse_stimulant', 'consumable_horse_stimulant_used',
    'consumable_potent_horse_stimulant', 'consumable_special_horse_stimulant_crafted',
    'consumable_horse_reviver', 'consumable_special_horse_reviver_crafted',
    'consumable_predator_bait', 'consumable_potent_predator_bait',
    'consumable_herbivore_bait', 'consumable_potent_herbivore_bait',
    'kit_horse_brush',

    -- Camp & Kit (Kit slot)
    'kit_camp', 'kit_camp_simple', 'upgrade_upg_mortar_pestle',
}

Config.InputWheel.Substitutes = {
    food = {
        'consumable_baked_beans_can', 'consumable_cornedbeef_can', 'consumable_peaches_can',
        'consumable_sweet_corn_can', 'consumable_peas_can', 'consumable_pineapples_can',
        'consumable_strawberries_can', 'consumable_apricots_can', 'consumable_salmon_can',
        'consumable_kidneybeans_can', 'consumable_biscuit_box', 'consumable_crackers',
        'consumable_cheese_wedge', 'consumable_oat_cakes', 'consumable_jerky',
    },
    drink = {
        -- Strictly single-slot restoratives and alcohols. NEVER multi-slot miracle tonics!
        'consumable_restorative', 'consumable_potent_restorative', 'consumable_special_restorative',
        'consumable_whiskey', 'consumable_gin', 'consumable_rum', 'consumable_brandy', 'consumable_moonshine',
        'consumable_medicine', 'consumable_potent_medicine', 'consumable_special_medicine',
        'consumable_snake_oil', 'consumable_potent_snake_oil', 'consumable_special_snake_oil',
    },
}

for _, entry in pairs(Config.InputWheel.WheelItems) do
    entry.kind = (entry.fallback == DRINK_FALLBACK) and 'drink' or 'food'
end

-- Effect-matched substitutes.
-- ALL multi-core foods/meals/stews are directed to Provisions (canned goods) so they NEVER duplicate across slots.
-- Stamina restoratives/drinks stay strictly in the Stamina slot.
-- Health remedies stay strictly in the Health slot.
-- Dead Eye tonics stay strictly in the Dead Eye slot.
Config.InputWheel.SubstitutesBySignature = {
    HS = {
        'consumable_baked_beans_can', 'consumable_cornedbeef_can', 'consumable_peaches_can',
        'consumable_sweet_corn_can', 'consumable_peas_can', 'consumable_pineapples_can',
        'consumable_strawberries_can', 'consumable_apricots_can', 'consumable_salmon_can',
        'consumable_kidneybeans_can',
    },
    -- Multi-core meals/stews belong in Provisions (food), NEVER miracle tonics!
    HSD = {
        'consumable_cornedbeef_can', 'consumable_baked_beans_can', 'consumable_salmon_can',
        'consumable_sweet_corn_can', 'consumable_peaches_can', 'consumable_kidneybeans_can',
    },
    SD = { 'consumable_whiskey', 'consumable_brandy', 'consumable_gin', 'consumable_rum', 'consumable_restorative', 'consumable_potent_restorative' },
    D = { 'consumable_snake_oil', 'consumable_potent_snake_oil', 'consumable_special_snake_oil', 'consumable_moonshine' },
    S = { 'consumable_restorative', 'consumable_potent_restorative', 'consumable_special_restorative' },
    H = { 'consumable_medicine', 'consumable_potent_medicine', 'consumable_special_medicine' },
    ['-'] = {
        'consumable_baked_beans_can', 'consumable_cornedbeef_can', 'consumable_peaches_can',
        'consumable_sweet_corn_can', 'consumable_peas_can', 'consumable_pineapples_can',
        'consumable_strawberries_can', 'consumable_apricots_can', 'consumable_salmon_can',
        'consumable_kidneybeans_can',
    },
}
Config.InputWheel.SubstitutesBySignature.HD = Config.InputWheel.SubstitutesBySignature.HSD
end

end
