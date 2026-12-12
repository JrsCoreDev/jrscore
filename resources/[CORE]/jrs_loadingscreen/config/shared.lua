-- jrs_loadingscreen / shared settings (character handoff events, watchdogs).
Config = Config or {}

Config.Debug = false

Config.JRS = {
    coreResource = 'jrs_core',
    characterResource = 'jrs_character',

    -- Primary handoff: jrs_character fires selectionReady only after the
    -- Character Selector NUI confirms it has been painted, and close for the
    -- Character Creator path / forced recovery.
    characterCloseEvent = 'jrs_loadingscreen:client:close',
    characterSelectionReadyEvent = 'jrs_loadingscreen:client:characterSelectionReady',
    characterDismissedEvent = 'jrs_character:client:loadingDismissed',
    characterSkipShowEvent = 'jrs_character:client:loadingSkipAvailable',
    characterSkipEvent = 'jrs_loadingscreen:client:skip',

    -- Backup signals (world is up, nothing left to wait for).
    coreReadyEvent = 'jrs_core:client:characterReady',
    selectedCharacterEvent = 'jrs:SelectedCharacter',
    finalReadyEvent = 'jrs_character:isPlayerReady',
    legacyReadyEvent = 'jrs:isPlayerReady',
    legacyReadyEventLower = 'jrs:isPlayerready',

    -- No jrs_character resource: close shortly after the first spawn, with a
    -- watchdog in case the spawn never comes.
    closeAfterInitialSpawnMs = 450,
    standaloneWatchdogMs = 30000,

    -- jrs_character present: wait for its explicit UI-ready event. This is only
    -- the last-resort recovery for a stalled selector (never below 15s).
    characterUiFallbackMs = 75000,

    readyBackupDelayMs = 100,
}

-- Optional hold flow: keep the page up after the selector painted and offer a
-- SKIP control in jrs_character. Off by default - the normal flow closes the
-- page immediately and jrs_character owns the cursor.
Config.CharacterSkip = {
    holdAfterSelectorReady = false,
    enabled = true,
    buttonText = _U('skip_button'),
    autoCloseSeconds = 60,
}

Config.Dev = {
    enabled = false,
    forceCloseCommand = 'jrs_loading_close',
}
