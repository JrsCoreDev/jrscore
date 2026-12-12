-- JRS server runtime; sections execute in manifest order.

-- Source section: server/instance.lua
do
Namedinstances = {}

RegisterServerEvent("jrs_core:instanceplayers")
AddEventHandler("jrs_core:instanceplayers", function(setRoom)
    local src = source
    local instanceSource = nil

    if setRoom == 0 then
        instanceSource = 0
        for k, v in pairs(Namedinstances) do
            for i = #v.people, 1, -1 do
                if v.people[i] == src then
                    table.remove(v.people, i)
                end
            end
            if #v.people == 0 then
                Namedinstances[k] = nil
            end
        end
    else
        for k, v in pairs(Namedinstances) do
            if v.name == setRoom then
                instanceSource = k
                break
            end
        end

        if not instanceSource then
            repeat
                instanceSource = math.random(1, 63)
            until not Namedinstances[instanceSource]
        end
    end

    if instanceSource > 0 then
        if not Namedinstances[instanceSource] then
            Namedinstances[instanceSource] = {
                name = setRoom,
                people = {}
            }
        end
        Namedinstances[instanceSource].people[#Namedinstances[instanceSource].people + 1] = src
    end

    SetPlayerRoutingBucket(src, instanceSource)
    TriggerClientEvent('jrs_core:instanceChanged', src, instanceSource)
end)
end

-- Source section: server/wheel.lua
do
local lastWheelSignature = {}
local pendingSync = {}
local lastUseAt = {}
local CoreAPI = exports.jrs_core:getCoreApi()

local function dbg(...)
    if Config.InputWheel.Debug then
        print('^3[jrs_core WHEEL SERVER]^7', ...)
    end
end

-- ---------------------------------------------------------------------------
-- Which bag items reach the native item wheel
--
-- 1. Items listed in Config.InputWheel.WheelItems (exact key, then a
--    case-insensitive key match: the bag can hold "Bread" while the table has
--    "bread", and the old exact-only lookup silently dropped those rows).
-- 2. Any other food / drink item that the inventory can actually use
--    (usable = 1 AND a usable callback registered) - it is mirrored with a
--    generic native from Config.InputWheel.AutoNative so it still shows up.
--
-- Items with no working use callback never reach the wheel, so a wheel entry
-- always does something when released on.
-- ---------------------------------------------------------------------------
local wheelKeyByLower = {}
for key in pairs(Config.InputWheel.WheelItems or {}) do
    local lower = tostring(key):lower()
    if wheelKeyByLower[lower] == nil then
        wheelKeyByLower[lower] = key
    end
end

-- ---------------------------------------------------------------------------
-- Effect signature: which cores an item really restores (H = health, S = stamina, D = dead eye),
-- read from the jrs_metabolism usable-item config (the values applied when the item is used).
-- The client uses it to choose a substitute native whose wheel description/icons match.
-- ---------------------------------------------------------------------------
local effectSignatures = nil -- lowercase item -> "HS" / "HSD" / ... / "-"

local function loadEffectSignatures()
    local map = {}
    local ok = pcall(function()
        local chunk = LoadResourceFile('jrs_metabolism', 'config/usables.cfg.lua')
        if not chunk then error('usables.cfg.lua not readable') end
        local env = setmetatable({}, { __index = _G })
        local fn = assert(load(chunk, '@usables.cfg.lua', 't', env))
        fn()
        local usable = env.Items and env.Items.RegisteredUsableItems or {}
        for name, data in pairs(usable) do
            local m = data.Metabolism or {}
            local function total(...)
                local sum = 0
                for _, field in ipairs({ ... }) do sum = sum + (tonumber(m[field]) or 0) end
                return sum
            end
            local sig = ''
            if total('InnerCoreHealth', 'InnerCoreHealthGold', 'OuterCoreHealthGold') > 0 then sig = sig .. 'H' end
            if total('InnerCoreStamina', 'InnerCoreStaminaGold', 'OuterCoreStaminaGold') > 0 then sig = sig .. 'S' end
            if total('InnerCoreDeadEye', 'InnerCoreDeadEyeGold', 'OuterCoreDeadEyeGold') > 0 then sig = sig .. 'D' end
            map[tostring(name):lower()] = (sig ~= '') and sig or '-'
        end
    end)
    return ok and map or nil
end

local function getEffectSignature(itemName)
    if effectSignatures == nil then
        effectSignatures = loadEffectSignatures() or false
    end
    if not effectSignatures then
        return nil
    end
    return effectSignatures[tostring(itemName):lower()]
end

local infoCache = {}
local INFO_TTL_MS = 15000

-- returns info table, or false when the inventory export could not be reached,
-- or nil when the item is unknown to the inventory.
local function getItemInfo(itemName)
    local lower = tostring(itemName):lower()
    local now = GetGameTimer()
    local cached = infoCache[lower]
    if cached and (now - cached.at) < INFO_TTL_MS then
        return cached.info
    end
    local ok, info = pcall(function()
        return exports.jrs_inventory:WheelItemInfo(itemName)
    end)
    if not ok then
        info = false
    end
    infoCache[lower] = { at = now, info = info }
    return info
end

local function autoEntryFor(info)
    local auto = Config.InputWheel.AutoNative or {}
    if not info or not info.usable or not info.hasCallback then
        return nil
    end
    local category = tostring(info.category or ''):lower()
    local native = auto.Categories and auto.Categories[category]
    if not native then
        return nil
    end
    local lowerItem = tostring(info.item):lower()
    for _, pattern in ipairs(auto.ExcludePatterns or {}) do
        if lowerItem:find(pattern) then
            return nil
        end
    end
    return { nativeName = native, useAmount = 1, notifyText = info.label, auto = true }
end

-- returns key, entry (entry.nativeName is what the client mirrors) or nil
local function resolveWheelEntry(itemName)
    if type(itemName) ~= 'string' or itemName == '' then
        return nil
    end
    local items = Config.InputWheel.WheelItems or {}
    local key = nil
    if items[itemName] then
        key = itemName
    elseif wheelKeyByLower[itemName:lower()] then
        key = wheelKeyByLower[itemName:lower()]
    end

    local info = getItemInfo(itemName)
    if key then
        -- Mapped item: hide it only when the inventory positively says it cannot be used.
        if info and not (info.usable and info.hasCallback) then
            return nil
        end
        return key, items[key]
    end
    local entry = autoEntryFor(info)
    if entry then
        return info.item, entry
    end
    return nil
end

local function buildWheelStateFromInventory(inventory)
    local counts, extra, sigs = {}, {}, {}
    local items = Config.InputWheel.WheelItems or {}
    for _, invItem in pairs(inventory or {}) do
        local itemName = invItem.item or invItem.name
        local count = tonumber(invItem.count or 0) or 0
        if count > 0 then
            local key, entry = resolveWheelEntry(itemName)
            if key then
                counts[key] = (counts[key] or 0) + count
                if not items[key] then
                    extra[key] = { nativeName = entry.nativeName, notifyText = entry.notifyText }
                end
                sigs[key] = sigs[key] or getEffectSignature(itemName) or getEffectSignature(key)
            end
        end
    end
    return counts, extra, sigs
end

local function buildSnapshotSignature(counts, extra, sigs)
    local keys = {}
    for itemName in pairs(counts) do
        keys[#keys + 1] = itemName
    end
    table.sort(keys)
    local parts = {}
    for i = 1, #keys do
        local itemName = keys[i]
        local native = extra[itemName] and extra[itemName].nativeName or ''
        parts[#parts + 1] = itemName .. ':' .. tostring(counts[itemName]) .. ':' .. native .. ':' .. tostring(sigs[itemName] or '')
    end
    return table.concat(parts, '|')
end

local function readInventory(source, Character)
    local ok, inv = pcall(function()
        return exports.jrs_inventory:getUserInventory(source)
    end)
    if ok and type(inv) == 'table' then
        return inv
    end
    return json.decode(Character.inventory) or {}
end

local function syncPlayerWheel(source, force)
    if not source then
        return
    end
    local User = CoreAPI.GetUser(source)
    if not User then
        return
    end
    local Character = User.getUsedCharacter
    if not Character then
        return
    end

    local counts, extra, sigs = buildWheelStateFromInventory(readInventory(source, Character))
    local signature = buildSnapshotSignature(counts, extra, sigs)
    if force or lastWheelSignature[source] ~= signature then
        lastWheelSignature[source] = signature
        TriggerClientEvent('jrs_core:wheel:applySnapshot', source, counts, extra, sigs)
    end
end

local function queueSync(source)
    if not source then
        return
    end
    pendingSync[source] = true
end

if Config.InputWheel.Enabled then
    RegisterNetEvent('jrs_core:wheel:requestSync', function()
        local source = source
        syncPlayerWheel(source, true)
    end)

    RegisterNetEvent('jrs_core:wheel:useFromWheel', function(jrsItemName)
        local source = source
        local now = GetGameTimer()
        if lastUseAt[source] and (now - lastUseAt[source]) < 400 then
            return
        end
        lastUseAt[source] = now

        local key = resolveWheelEntry(jrsItemName)
        if not key then
            syncPlayerWheel(source, true)
            return
        end

        -- Same path as using the item from the bag: the registered usable callback
        -- plays the animation/props, applies the metabolism effects, removes the
        -- item (or deducts durability) and sends its own notification.
        local ok, used = pcall(function()
            return exports.jrs_inventory:UseItemFromWheel(source, key)
        end)
        dbg(('use %s -> ok=%s used=%s'):format(tostring(key), tostring(ok), tostring(used)))

        SetTimeout(300, function()
            if GetPlayerName(source) then
                syncPlayerWheel(source, true)
            end
        end)
        SetTimeout(1800, function()
            if GetPlayerName(source) then
                syncPlayerWheel(source, true)
            end
        end)
    end)

    CreateThread(function()
        local syncCfg = Config.InputWheel.Sync or {}
        -- perf 2026-10-30: effective poll floor 10s (client requestSync/forceResync and
        -- useFromWheel already force an immediate sync), players are spread across ticks.
        local POLL_FLOOR_MS = 10000
        local PLAYERS_PER_TICK = 2
        local pollMs = math.max(tonumber(syncCfg.ServerPollMs) or 2000, POLL_FLOOR_MS)
        while true do
            Wait(pollMs)
            local processed = 0
            for _, source in ipairs(GetPlayers()) do
                local src = tonumber(source)
                if src then
                    local force = pendingSync[src] and true or false
                    pendingSync[src] = nil
                    pcall(syncPlayerWheel, src, force)
                    processed = processed + 1
                    if processed % PLAYERS_PER_TICK == 0 then
                        Wait(0)
                    end
                end
            end
        end
    end)

    AddEventHandler('playerDropped', function()
        local source = source
        lastWheelSignature[source] = nil
        pendingSync[source] = nil
        lastUseAt[source] = nil
    end)
end
end

-- Source section: server/performance.lua
do
local RESOURCE = GetCurrentResourceName()
local PERF = Config.Performance or {}
local VALID_MODES = { auto = true }
local MODE_NAMES = {}
local debugPlayers = {}

for i = 1, #(PERF.Levels or {}) do
    local level = PERF.Levels[i]
    if type(level) == 'table' and type(level.name) == 'string' then
        VALID_MODES[level.name] = true
        MODE_NAMES[#MODE_NAMES + 1] = level.name
    end
end

local function hasPermission(source)
    if source == 0 then
        return true
    end

    source = tonumber(source)
    local user = source and jrsCore.getUser(source) or nil
    return user ~= nil and Config.CanUseCommand(user.group, 'performance')
end

local function sendMessage(source, message, isError)
    message = tostring(message or '')
    if source == 0 then
        print(('[%s][performance] %s'):format(RESOURCE, message))
        return
    end

    TriggerClientEvent(
        'jrsCore:notify',
        tonumber(source),
        isError and 'PERFORMANCE FAILED' or 'PERFORMANCE',
        message,
        'placeholder',
        5000
    )
end

local function deny(source)
    sendMessage(source, _U('core_you_do_not_have_permission_to_2'), true)
end

local function setGlobalMode(mode)
    mode = string.lower(tostring(mode or 'auto'))
    if not VALID_MODES[mode] then
        return false
    end

    GlobalState.jrsPerformanceMode = mode
    return true
end

CreateThread(function()
    local mode = GlobalState.jrsPerformanceMode
    if not mode or not VALID_MODES[mode] then
        GlobalState.jrsPerformanceMode = 'auto'
    end
end)

local commands = PERF.Commands or {}

RegisterCommand(commands.status or 'jrsperf', function(source)
    if not hasPermission(source) then
        deny(source)
        return
    end

    if source == 0 then
        print(('[%s][performance] Global mode: %s'):format(RESOURCE, GlobalState.jrsPerformanceMode or 'auto'))
        return
    end

    TriggerClientEvent('jrs_core:performance:showStats', source)
end, false)

RegisterCommand(commands.debug or 'jrsperfdebug', function(source)
    if source == 0 then
        print(('[%s][performance] Debug is a player command. Use /%s for console status.')
            :format(RESOURCE, commands.status or 'jrsperf'))
        return
    end

    if not hasPermission(source) then
        deny(source)
        return
    end

    debugPlayers[source] = not debugPlayers[source]
    TriggerClientEvent('jrs_core:performance:setDebug', source, debugPlayers[source])
end, false)

RegisterCommand(commands.mode or 'jrsperfmode', function(source, args)
    if not hasPermission(source) then
        deny(source)
        return
    end

    local mode = string.lower(tostring(args[1] or ''))
    if mode == '' then
        sendMessage(source, (_U('core_current_mode_valid_auto'))
            :format(GlobalState.jrsPerformanceMode or 'auto', table.concat(MODE_NAMES, ', ')))
        return
    end

    if not setGlobalMode(mode) then
        sendMessage(source, (_U('core_invalid_mode_use_auto')):format(table.concat(MODE_NAMES, ', ')), true)
        return
    end

    sendMessage(source, (_U('core_global_performance_mode_changed_to')):format(mode))
end, false)

AddEventHandler('playerDropped', function()
    debugPlayers[source] = nil
end)

local function setEntityProtected(entity, protected)
    if not entity or entity == 0 or not DoesEntityExist(entity) then
        return false
    end

    local stateKey = PERF.ProtectionStateKey or 'jrsProtected'
    local ok = pcall(function()
        Entity(entity).state:set(stateKey, protected == true, true)
    end)
    return ok
end

exports('GetPerformanceMode', function()
    return GlobalState.jrsPerformanceMode or 'auto'
end)

exports('SetPerformanceMode', setGlobalMode)
exports('SetEntityProtected', setEntityProtected)

-- Compatibility aliases for migrated performance integrations.
exports('GetMode', function()
    return GlobalState.jrsPerformanceMode or 'auto'
end)
exports('SetMode', setGlobalMode)
end

-- Source section: server/devtools_guard.lua
do
-- ====================================================================
-- JRS SECURITY: Server NUI DevTools Authorization & Kick Guard
-- ====================================================================

local recentlyProcessed = {}

local function isPlayerAuthorized(source)
    local src = tonumber(source)
    if not src or src <= 0 then return false end

    -- 1. Check jrs_core authoritative core owner identifiers
    if type(jrsCore) == 'table' and type(jrsCore.IsCoreOwnerSource) == 'function' then
        local ok, isOwner = pcall(jrsCore.IsCoreOwnerSource, src)
        if ok and isOwner == true then return true end
    end

    -- 2. Check jrs_admin IsOwnerAdmin export if available
    if GetResourceState('jrs_admin') == 'started' then
        local ok, isOwner = pcall(function()
            return exports['jrs_admin']:IsOwnerAdmin(src)
        end)
        if ok and isOwner == true then return true end
    end

    -- 3. Check ACE Permissions (command / group.admin / jrs.devtools / jrs.owner)
    if IsPlayerAceAllowed(src, 'command') 
        or IsPlayerAceAllowed(src, 'group.admin') 
        or IsPlayerAceAllowed(src, 'jrs.devtools') 
        or IsPlayerAceAllowed(src, 'jrs.owner') then
        return true
    end

    -- 4. Check Config.CoreOwners defined in config/config.lua
    local coreOwners = (Config and Config.CoreOwners) or {}
    for _, identifier in ipairs(GetPlayerIdentifiers(src) or {}) do
        local idLower = string.lower(tostring(identifier or ''))
        if coreOwners[idLower] == true then
            return true
        end
    end

    return false
end

RegisterNetEvent('jrs_security:devtoolsOpened', function(data)
    local src = source
    if not src or src <= 0 then return end

    local now = os.time()
    if recentlyProcessed[src] and (now - recentlyProcessed[src]) < 4 then
        return
    end
    recentlyProcessed[src] = now

    local method = (type(data) == 'table' and tostring(data.method or 'unknown')) or 'unknown'
    local playerName = GetPlayerName(src) or 'Unknown'

    -- Authorization Verification
    if isPlayerAuthorized(src) then
        print(('[^2JRS SECURITY^7] Player ^3%s^7 (ID: %s) triggered %s [^2AUTHORIZED OWNER/ADMIN^7]')
            :format(playerName, src, method))
        return
    end

    -- Trap commands for known cheat injectors
    if method:find('console_trap_') then
        local kickReason = 'Security Disconnect: Blacklisted console command detected.'
        if type(JRSAdminSecurityAlert) == 'function' then
            pcall(JRSAdminSecurityAlert, src, 'cheat-command-detected', 'critical', 90, { method = method }, 1000)
        end
        DropPlayer(src, kickReason)
        return
    end

    -- DevTools events are logged but not kicked to prevent false positives and CEF hiccups
    print(('[^3JRS SECURITY^7] DevTools event logged for player ^3%s^7 (ID: %s) [Method: %s] - Kick bypassed.')
        :format(playerName, src, method))
end)

AddEventHandler('playerDropped', function()
    recentlyProcessed[source] = nil
end)
end

-- Source section: server/player_dropped.lua
do
-- jrs_core - player disconnect marker
-- Stores recent player positions in memory and broadcasts a temporary marker on disconnect.

local lastPlayerData = {}
local activeSigns = {}
local signSequence = 0
local lastUpdateAt = {}

local function cfg()
    return Config and Config.PlayerDropped or nil
end

local function enabled()
    local c = cfg()
    return c and c.Enabled == true
end

local function clampString(value, maxLen)
    value = tostring(value or ''):gsub('[\r\n]', ' ')
    if #value > maxLen then
        value = value:sub(1, maxLen)
    end
    return value
end

local function validCoords(coords)
    if type(coords) ~= 'table' then return nil end
    local x, y, z = tonumber(coords.x), tonumber(coords.y), tonumber(coords.z)
    if not x or not y or not z then return nil end
    if math.abs(x) > 20000.0 or math.abs(y) > 20000.0 or z < -2000.0 or z > 5000.0 then
        return nil
    end
    return { x = x, y = y, z = z }
end

local function getCharacterIdentity(src)
    local data = PlayerData and PlayerData[src] or nil
    local first = data and data.firstname or nil
    local last = data and data.lastname or nil
    local charId = data and data.charIdentifier or nil

    if (not first or first == '') and jrsCore and jrsCore.getUser then
        local user = jrsCore.getUser(src)
        local character = user and user.getUsedCharacter or nil
        if type(character) == 'table' then
            first = character.firstname or first
            last = character.lastname or last
            charId = character.charIdentifier or charId
        end
    end

    local fullName = ((tostring(first or '') .. ' ' .. tostring(last or '')):gsub('^%s+', ''):gsub('%s+$', ''))
    if fullName == '' then
        fullName = GetPlayerName(src) or ('Player %s'):format(src)
    end

    return fullName, charId
end

RegisterNetEvent('jrs_core:playerDropped:update', function(payload)
    if not enabled() or type(payload) ~= 'table' then return end

    local src = tonumber(source)
    if not src or src <= 0 then return end

    local nowMs = GetGameTimer()
    local previous = lastUpdateAt[src] or 0
    if nowMs - previous < 500 then return end
    lastUpdateAt[src] = nowMs

    local coords = validCoords(payload.coords)
    if not coords then return end

    lastPlayerData[src] = {
        coords = coords,
        heading = tonumber(payload.heading) or 0.0,
        model = tonumber(payload.model),
        updatedAt = os.time()
    }
end)

RegisterNetEvent('jrs_core:playerDropped:requestSync', function()
    if not enabled() then return end
    local src = tonumber(source)
    if not src then return end

    local now = os.time()
    local list = {}
    for signId, data in pairs(activeSigns) do
        if tonumber(data.expiresUnix) and data.expiresUnix > now then
            local entry = {}
            for key, value in pairs(data) do entry[key] = value end
            entry.remaining = math.max(1, data.expiresUnix - now)
            list[#list + 1] = entry
        else
            activeSigns[signId] = nil
        end
    end

    TriggerClientEvent('jrs_core:playerDropped:sync', src, list)
end)

AddEventHandler('playerDropped', function(reason)
    if not enabled() then return end

    local src = tonumber(source)
    if not src then return end

    local pData = lastPlayerData[src]
    if not pData or not pData.coords then
        lastPlayerData[src] = nil
        lastUpdateAt[src] = nil
        return
    end

    local c = cfg() or {}
    local lifetime = math.max(5, math.floor(tonumber(c.Lifetime) or 300))
    local name, charId = getCharacterIdentity(src)

    signSequence = signSequence + 1
    if signSequence > 2147483000 then signSequence = 1 end

    local signId = signSequence
    local now = os.time()
    local data = {
        id = signId,
        serverId = src,
        charId = charId,
        name = clampString(name, 80),
        reason = clampString(reason, 90),
        timeText = os.date(c.TimeFormat or '%H:%M', now),
        coords = pData.coords,
        heading = pData.heading,
        model = pData.model,
        createdUnix = now,
        expiresUnix = now + lifetime,
        lifetime = lifetime,
        remaining = lifetime
    }

    activeSigns[signId] = data
    TriggerClientEvent('jrs_core:playerDropped:add', -1, data)

    local maxActive = math.max(1, math.floor(tonumber(c.MaxActiveSigns) or 50))
    local count = 0
    local oldestId, oldestTime
    for id, entry in pairs(activeSigns) do
        count = count + 1
        local created = tonumber(entry.createdUnix) or now
        if not oldestTime or created < oldestTime then
            oldestTime = created
            oldestId = id
        end
    end
    if count > maxActive and oldestId then
        activeSigns[oldestId] = nil
        TriggerClientEvent('jrs_core:playerDropped:remove', -1, oldestId)
    end

    lastPlayerData[src] = nil
    lastUpdateAt[src] = nil
end)

CreateThread(function()
    while true do
        Wait(5000)
        if enabled() then
            local now = os.time()
            for signId, data in pairs(activeSigns) do
                if not data.expiresUnix or data.expiresUnix <= now then
                    activeSigns[signId] = nil
                    TriggerClientEvent('jrs_core:playerDropped:remove', -1, signId)
                end
            end
        elseif next(activeSigns) ~= nil then
            for signId in pairs(activeSigns) do
                TriggerClientEvent('jrs_core:playerDropped:remove', -1, signId)
            end
            activeSigns = {}
        end
    end
end)
end

-- Source section: server/language.lua
do
-- ---------------------------------------------------------------------------
-- Per-player language - server authority
--
-- The player picks a language on the character screen, before spawning. That
-- choice lives on the account (users.language), not on the character, so it is
-- known the moment the player connects and applies to every character.
--
-- The chosen language is published on the player state bag under
-- JrsLang.StateKey ('jrsLanguage'), replicated. Any other resource then reads
-- it with no event round trip:
--
--     server:  JrsLang.Of(src)          -- or exports.jrs_core:GetPlayerLanguage(src)
--     client:  JrsLang.Current()        -- or LocalPlayer.state.jrsLanguage
--
-- shared/jrs_lang.lua is what actually does those reads; this file only decides
-- what the value is and keeps it in the database.
-- ---------------------------------------------------------------------------

local DEFAULT_LANGUAGE = JrsLang.Normalize(Config and Config.defaultlang) or JrsLang.Default

-- identifier -> language code. Survives a player reconnecting within a session.
local languageByIdentifier = {}
-- src -> language code, for the window before the state bag settles.
local languageBySource = {}
-- identifier -> true once the account has an explicit stored choice. A NULL
-- users.language means the player has never been asked, which is what makes
-- the character screen show the language step before anything else.
local hasChosenByIdentifier = {}

local columnReady = false
local columnCheckStarted = false
local columnWaiters = {}

local function coreIdentifier(source)
    local src = tonumber(source)
    if not src or src <= 0 then return nil end
    if jrsCore and type(jrsCore.getUser) == 'function' then
        local user = jrsCore.getUser(src)
        if user and user.identifier then
            return user.identifier
        end
    end
    return GetPlayerIdentifierByType(src, 'steam')
        or GetPlayerIdentifierByType(src, 'license')
        or GetPlayerIdentifier(src)
end

--- Write the language onto the replicated player state bag.
local function publish(source, language)
    local src = tonumber(source)
    if not src or src <= 0 then return end
    local player = Player(src)
    if not player or not player.state then return end
    player.state:set(JrsLang.StateKey, language, true)
end

-- ---------------------------------------------------------------------------
-- Schema
-- ---------------------------------------------------------------------------

-- users.language is added on boot when it is missing, so an existing database
-- does not need the .sql applied by hand. sql/language.sql holds the same
-- statement for a clean install.
local function ensureColumn(done)
    if columnReady then
        if done then done() end
        return
    end

    if done then columnWaiters[#columnWaiters + 1] = done end
    if columnCheckStarted then return end
    columnCheckStarted = true

    local function finishColumnCheck()
        columnReady = true
        local waiters = columnWaiters
        columnWaiters = {}
        for i = 1, #waiters do
            local ok, err = pcall(waiters[i])
            if not ok then
                print(('[jrs_core] language schema waiter failed: %s'):format(tostring(err)))
            end
        end
    end

    exports.oxmysql:execute([[
        SELECT COUNT(*) AS present
        FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE()
          AND TABLE_NAME = 'jrs_users'
          AND COLUMN_NAME = 'language'
    ]], {}, function(result)
        local present = result and result[1] and tonumber(result[1].present) or 0
        if present > 0 then
            finishColumnCheck()
            return
        end

        exports.oxmysql:execute(
            "ALTER TABLE `jrs_users` ADD COLUMN `language` VARCHAR(8) NULL DEFAULT NULL",
            {},
            function()
                print('[jrs_core] users.language column created.')
                finishColumnCheck()
            end
        )
    end)
end

CreateThread(function()
    -- oxmysql is not necessarily up on the first tick.
    while GetResourceState('oxmysql') ~= 'started' do Wait(250) end
    ensureColumn()
end)

-- ---------------------------------------------------------------------------
-- Load / save
-- ---------------------------------------------------------------------------

local function loadLanguage(source, callback)
    local src = tonumber(source)
    local identifier = coreIdentifier(src)

    if not identifier then
        if callback then callback(DEFAULT_LANGUAGE) end
        return
    end

    local cached = languageByIdentifier[identifier]
    if cached then
        languageBySource[src] = cached
        publish(src, cached)
        if callback then callback(cached, hasChosenByIdentifier[identifier] == true) end
        return
    end

    if not columnReady then
        -- Wait for the schema check instead of presenting a returning player
        -- as new or overwriting the language already stored for the account.
        ensureColumn(function()
            loadLanguage(src, callback)
        end)
        return
    end

    exports.oxmysql:execute(
        'SELECT `language` FROM jrs_users WHERE identifier = @identifier LIMIT 1',
        { identifier = identifier },
        function(result)
            local stored = result and result[1] and result[1].language
            local language = JrsLang.Normalize(stored) or DEFAULT_LANGUAGE
            local chosen = JrsLang.Normalize(stored) ~= nil
            languageByIdentifier[identifier] = language
            hasChosenByIdentifier[identifier] = chosen
            languageBySource[src] = language
            publish(src, language)
            if callback then callback(language, chosen) end
        end
    )
end

local function saveLanguage(source, language, onComplete)
    local src = tonumber(source)
    local identifier = coreIdentifier(src)
    local normalized = JrsLang.Normalize(language)

    if not identifier or not normalized then
        if onComplete then onComplete(false) end
        return false
    end

    languageByIdentifier[identifier] = normalized
    hasChosenByIdentifier[identifier] = true
    languageBySource[src] = normalized
    publish(src, normalized)

    local function persist(done)
        exports.oxmysql:execute(
            'UPDATE jrs_users SET `language` = @language WHERE identifier = @identifier',
            { language = normalized, identifier = identifier },
            function(result)
                if done then done(true) end
            end
        )
    end

    local function finish()
        TriggerClientEvent('jrs_core:language:sync', src, normalized, true)
        TriggerEvent('jrs_core:language:serverChanged', src, normalized)
        if onComplete then onComplete(true, normalized) end
    end

    if columnReady then
        persist(finish)
    else
        -- A fast first selection can arrive while the schema check is still
        -- running. Queue the write so the choice is never session-only.
        ensureColumn(function()
            persist(finish)
        end)
    end

    return true
end

-- ---------------------------------------------------------------------------
-- Lifecycle
-- ---------------------------------------------------------------------------

AddEventHandler('playerJoining', function()
    local src = source
    CreateThread(function()
        -- The state bag only exists once the player object does.
        Wait(500)
        loadLanguage(src)
    end)
end)

AddEventHandler('playerDropped', function()
    languageBySource[source] = nil
end)

-- ---------------------------------------------------------------------------
-- Client contract
-- ---------------------------------------------------------------------------

--- The character screen asks for the stored choice while it builds the picker.
RegisterNetEvent('jrs_core:language:request', function()
    local src = source
    loadLanguage(src, function(language, chosen)
        TriggerClientEvent('jrs_core:language:sync', src, language, chosen == true)
    end)
end)

--- The character screen sends the player's pick. Anything not in
--- JrsLang.Supported is dropped - a client can only ever choose from the list
--- the server ships.
RegisterNetEvent('jrs_core:language:set', function(language)
    local src = source
    if not saveLanguage(src, language) then
        TriggerClientEvent('jrs_core:language:sync', src, JrsLang.Of(src), false)
    end
end)

--- Historic name. It used to persist the choice and then DropPlayer() the
--- player so every client resource reloaded in the new language. Switching is
--- live now - every resource re-reads the state bag and repaints in place - so
--- this is kept only so an older client script cannot kick anyone, and does
--- exactly what 'jrs_core:language:set' does.
RegisterNetEvent('jrs_core:language:setAndReset', function(language)
    local src = tonumber(source)
    if not src or src <= 0 then return end

    if not saveLanguage(src, language) then
        TriggerClientEvent('jrs_core:language:sync', src, JrsLang.Of(src), false)
    end
end)

-- ---------------------------------------------------------------------------
-- Exports
-- ---------------------------------------------------------------------------

exports('GetPlayerLanguage', function(playerSource)
    local src = tonumber(playerSource)
    if not src or src <= 0 then return DEFAULT_LANGUAGE end
    return JrsLang.Normalize(languageBySource[src]) or JrsLang.Of(src)
end)

exports('SetPlayerLanguage', function(playerSource, language)
    return saveLanguage(playerSource, language)
end)

exports('GetSupportedLanguages', function()
    return JrsLang.List()
end)

--- True once the account has an explicit stored choice. The character screen
--- uses this to decide whether the language step is mandatory this session.
exports('HasChosenLanguage', function(playerSource)
    local identifier = coreIdentifier(playerSource)
    return identifier ~= nil and hasChosenByIdentifier[identifier] == true
end)

-- ---------------------------------------------------------------------------
-- Admin / player command
-- ---------------------------------------------------------------------------

-- Admin command: change the admin's own stored language.
-- Regular players select their language through the character selection UI;
-- all chat commands are strictly reserved for administrators and console.
local langCmdName = (Config.Commands and Config.Commands.language) or 'language'
RegisterCommand(langCmdName, function(source, args)
    local src = tonumber(source) or 0
    if not isAdminOrConsole(source, 'language') then return end

    local wanted = JrsLang.Normalize(args and args[1])
    if not wanted then
        local codes = {}
        for _, entry in ipairs(JrsLang.Supported) do codes[#codes + 1] = entry.code end
        if src > 0 then
            TriggerClientEvent('chat:addMessage', src, {
                args = { 'Language', (_Up(src, 'core_usage_language') or _U('core_usage_language')):format(table.concat(codes, ' | ')) }
            })
        else
            print('[jrs_core] Usage: /' .. langCmdName .. ' <' .. table.concat(codes, ' | ') .. '>')
        end
        return
    end

    if src > 0 then
        saveLanguage(src, wanted)
        TriggerClientEvent('chat:addMessage', src, {
            args = { 'Language', _Up(src, 'language_changed') }
        })
    else
        print('[jrs_core] Server console should use: /setlang <playerId> <' .. wanted .. '>')
    end
end, false)

--- Admin command: change another player's stored language. Goes through the
--- same saveLanguage() as the player-facing /language command above, so it
--- updates users.language, the replicated state bag, and every resource that
--- reads JrsLang.Of(src) - nothing sees a stale language after this runs.
local function notifySetLang(target, message)
    local dst = tonumber(target) or 0
    if dst <= 0 then
        print('[jrs_core] ' .. tostring(message))
        return
    end
    TriggerClientEvent('chat:addMessage', dst, { args = { 'Language', message } })
end

RegisterCommand(Config.Commands.setlang, function(source, args)
    if not isAdminOrConsole(source, 'setlang') then return end

    local targetId = tonumber(args and args[1])
    if not targetId or not GetPlayerName(targetId) then
        notifySetLang(source, _Up(source, 'player_not_found'))
        return
    end

    local wanted = JrsLang.Normalize(args and args[2])
    if not wanted then
        local codes = {}
        for _, entry in ipairs(JrsLang.Supported) do codes[#codes + 1] = entry.code end
        notifySetLang(source, (_Up(source, 'usage_setlang')):format(table.concat(codes, ' | ')))
        return
    end

    saveLanguage(targetId, wanted)
    notifySetLang(source, _Up(source, 'cmd_set_player_language_to', targetId, wanted))
    notifySetLang(targetId, _Up(targetId, 'cmdt_your_language_was_set_to', wanted))
end, false)
end

