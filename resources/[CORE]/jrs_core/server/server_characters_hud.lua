-- JRS server runtime; sections execute in manifest order.

-- Source section: server/character_ready.lua
do
local characterReady = {}
local characterTransition = {}
local restoreAttemptAt = {}
AddEventHandler('playerDropped', function() restoreAttemptAt[tonumber(source)] = nil end)
local legacyGetUser = jrsCore.getUser
local CHARACTER_API_VERSION = GetResourceMetadata(GetCurrentResourceName(), 'version', 0) or 'unknown'

local function normalizeSource(playerSource)
    local src = tonumber(playerSource)
    if not src or src <= 0 then return nil end
    return src
end

local function setPlayerState(src, key, value)
    local player = Player(src)
    if player and player.state then
        player.state:set(key, value, true)
    end
end

local function findLoadedUser(identifier)
    if identifier == nil then return nil end
    local direct = LoadedUsers[identifier]
    if direct then return direct end

    local wanted = tostring(identifier)
    for loadedIdentifier, user in pairs(LoadedUsers) do
        if tostring(loadedIdentifier) == wanted then
            return user
        end
    end
    return nil
end

local function restoreSelectedCharacter(src, user)
    if not user or type(user.getUsedCharacter) == "table" then
        return user
    end

    local playerData = PlayerData[src]
    if type(playerData) ~= "table" or playerData.charIdentifier == nil then
        return user
    end

    for _, character in ipairs(AllCharacters) do
        if tostring(character.identifier) == tostring(playerData.identifier)
            and tonumber(character.charIdentifier) == tonumber(playerData.charIdentifier) then
            user.getUsedCharacter = character
            break
        end
    end
    return user
end

-- Replace repeated identifier lookups with one connection-scoped association.
-- PlayerData is an authoritative recovery path because it is populated only
-- after User.setUsedCharacter has validated ownership of the character.
function jrsCore.getUser(playerSource)
    local src = normalizeSource(playerSource)
    if not src then return nil end

    local user = UserBySource[src]
    if not user then
        local playerData = PlayerData[src]
        if type(playerData) == "table" then
            user = findLoadedUser(playerData.identifier)
        end
    end

    if not user and type(legacyGetUser) == "function" then
        user = legacyGetUser(src)
    end

    if user then
        UserBySource[src] = user
        return restoreSelectedCharacter(src, user)
    end
    return nil
end

function jrsCore.IsCharacterReady(playerSource)
    local src = normalizeSource(playerSource)
    if not src then return false end

    local user = jrsCore.getUser(src)
    local character = user and user.getUsedCharacter or nil
    local validCharacter = type(character) == "table"
        and character.identifier ~= nil
        and character.charIdentifier ~= nil

    if characterReady[src] == true then
        return validCharacter
    end

    -- PlayerData and getUsedCharacter are cleared synchronously when the
    -- selector opens. If both still describe the same complete character,
    -- they are the authoritative source and a stale transition flag must not
    -- keep the player permanently unready.
    if not validCharacter then
        -- State bag still says the client is playing a character but our
        -- memory lost it (restart race: the boot-time reattach ran before
        -- LoadedUsers had them). Self-heal on demand, throttled, instead of
        -- blocking every callback until the player relogs.
        local now = GetGameTimer()
        if (restoreAttemptAt[src] or 0) <= now then
            restoreAttemptAt[src] = now + 10000
            local player = Player(src)
            if player and player.state and player.state.CharacterReady == true
                and type(jrsCore.RestoreConnectedCharacter) == "function" then
                pcall(jrsCore.RestoreConnectedCharacter, src)
            end
        end
        return false
    end

    local playerData = PlayerData[src]
    if type(playerData) ~= "table"
        or tostring(playerData.identifier) ~= tostring(character.identifier)
        or tostring(playerData.charIdentifier) ~= tostring(character.charIdentifier) then
        return false
    end

    return jrsCore.SetCharacterReady(src, true, "reconciled") == true
end

function jrsCore.GetCharacter(playerSource)
    local src = normalizeSource(playerSource)
    if not src or not jrsCore.IsCharacterReady(src) then return nil end

    local user = jrsCore.getUser(src)
    return user and user.getUsedCharacter or nil
end

function jrsCore.SetCharacterReady(playerSource, ready, reason)
    local src = normalizeSource(playerSource)
    if not src then return false end

    ready = ready == true
    if ready then
        local user = jrsCore.getUser(src)
        local character = user and user.getUsedCharacter or nil
        if type(character) ~= "table" or character.identifier == nil or character.charIdentifier == nil then
            return false
        end

        -- Idempotency guard: if the player is already ready for this exact character,
        -- avoid re-broadcasting characterLoaded and characterReady lifecycle events.
        if characterReady[src] == true
            and PlayerData[src] ~= nil
            and tostring(PlayerData[src].charIdentifier) == tostring(character.charIdentifier) then
            return true
        end

        characterReady[src] = true
        characterTransition[src] = false
        setPlayerState(src, "CharacterIdentifier", tostring(character.identifier))
        setPlayerState(src, "CharacterId", tonumber(character.charIdentifier) or character.charIdentifier)
        setPlayerState(src, "FirstName", tostring(character.firstname or ''))
        setPlayerState(src, "LastName", tostring(character.lastname or ''))
        setPlayerState(src, "Job", tostring(character.job or 'unemployed'))
        setPlayerState(src, "JobGrade", tonumber(character.jobgrade or character.jobGrade) or 0)
        setPlayerState(src, "JobLabel", tostring(character.joblabel or character.job or 'unemployed'))
        setPlayerState(src, "OnDuty", character.onduty == true)
        setPlayerState(src, "Gender", tostring(character.gender or ''))
        setPlayerState(src, "CharacterReady", true)

        TriggerEvent("jrs_core:server:characterLoaded", src, character)
        TriggerEvent("jrs_core:server:characterReady", src, character)
        TriggerClientEvent("jrs_core:client:characterLoaded", src, tonumber(character.charIdentifier) or character.charIdentifier)
        TriggerClientEvent("jrs_core:client:characterReady", src, tonumber(character.charIdentifier) or character.charIdentifier)
        return true
    end

    local previous = nil
    local user = jrsCore.getUser(src)
    if user and type(user.getUsedCharacter) == "table" then
        previous = user.getUsedCharacter
    end

    characterReady[src] = false
    characterTransition[src] = true
    setPlayerState(src, "CharacterReady", false)
    setPlayerState(src, "CharacterId", false)
    setPlayerState(src, "CharacterIdentifier", false)
    setPlayerState(src, "FirstName", false)
    setPlayerState(src, "LastName", false)
    setPlayerState(src, "Job", false)
    setPlayerState(src, "JobGrade", false)
    setPlayerState(src, "JobLabel", false)
    setPlayerState(src, "OnDuty", false)
    setPlayerState(src, "Gender", false)

    TriggerEvent("jrs_core:server:characterUnloaded", src, previous, reason or "unknown")
    TriggerClientEvent("jrs_core:client:characterUnloaded", src, reason or "unknown")
    return true
end

function jrsCore.ClearCharacter(playerSource, reason)
    local src = normalizeSource(playerSource)
    if not src then return false end

    jrsCore.SetCharacterReady(src, false, reason or "clear")
    local user = jrsCore.getUser(src)
    if user then user.getUsedCharacter = nil end
    PlayerTable[src] = nil
    PlayerData[src] = nil
    CanSaveCoords[src] = nil
    return true
end

-- Reattach an already-connected player's character bookkeeping after jrs_core's
-- own resource restart wiped PlayerData/UserBySource/characterReady in memory.
-- The player never disconnected - the client is still walking around with a
-- fully loaded character - while every server-side IsCharacterReady/GetCharacter
-- check now says NO_CHARACTER until they relog. This was the actual root cause
-- behind repeated STATIC_ACCESS_DENIED reason=NO_CHARACTER failures in
-- jrs_stores, surfacing even after jrs_stores itself was fixed three times.
-- State bag keys (CharacterReady/CharacterIdentifier/CharacterId) are server-
-- core state, not script memory, so they survive this resource's restart
-- intact and are the only reliable record of which character to reattach.
-- Deliberately does NOT call SetCharacterReady or fire any characterLoaded/
-- characterReady/SelectedCharacter event - those are consumed by 70+ other
-- resources as "run first-time spawn setup", and re-firing them on an
-- already-playing session risks duplicate initialization (extra starting
-- items, doubled blips/threads) instead of fixing anything. This only repairs
-- jrs_core's own bookkeeping so other resources' access checks see the truth.
-- Async (callback-based, no Citizen.Await) so this is safe to call from
-- inside another resource's oxmysql callback, where coroutine context is not
-- guaranteed. Fire-and-forget: callers don't need the result synchronously.
function jrsCore.RestoreConnectedCharacter(playerSource)
    local src = normalizeSource(playerSource)
    if not src then return end
    if characterReady[src] == true then return end

    local player = Player(src)
    local state = player and player.state
    if not state or state.CharacterReady ~= true then return end

    local identifier = state.CharacterIdentifier
    local charIdentifier = tonumber(state.CharacterId)
    if identifier == nil or identifier == '' or charIdentifier == nil then return end

    local user = findLoadedUser(identifier)
    if not user then return end

    exports.oxmysql:execute(
        'SELECT * FROM jrs_characters WHERE identifier = @identifier AND charidentifier = @charidentifier LIMIT 1',
        { identifier = identifier, charidentifier = charIdentifier },
        function(result)
            local row = result and result[1]
            if not row then return end
            jrsCore.ApplyRestoredCharacter(src, user, row)
        end
    )
end

function jrsCore.ApplyRestoredCharacter(src, user, row)
    -- The player may have dropped, relogged, or already been reattached
    -- (e.g. by their own client re-triggering selection) while this query
    -- was in flight - re-check both before writing anything.
    if characterReady[src] == true then return end
    if GetPlayerName(src) == nil then return end

    local character = jrsCore.CacheCharacterRow(row)
    if type(character) ~= 'table' then return end
    character.source = src
    character.playerSource = src

    user.getUsedCharacter = character
    UserBySource[src] = user
    PlayerTable[src] = {
        sourceData = src,
        firstname = character.firstname,
        lastname = character.lastname,
        charid = character.charIdentifier,
        steamid = character.identifier,
        playerName = GetPlayerName(src)
    }
    PlayerData[src] = {
        identifier = character.identifier,
        charIdentifier = character.charIdentifier,
        firstname = character.firstname,
        lastname = character.lastname,
        job = character.job,
        jobGrade = character.jobgrade,
        account = {
            [0] = character.money or 0,
            [1] = character.gold or 0,
            [2] = character.rol or 0,
            [3] = character.dirtymoney or 0
        },
        coords = character.coords,
        group = user.group or 'user',
        gender = nil,
        dob = nil,
        clan = nil,
        identity_id = nil,
        default_weapon = nil,
        inventory_capacity = nil
    }
    CanSaveCoords[src] = true
    characterReady[src] = true
    characterTransition[src] = false

    print(('^2[jrs_core]^7 Reattached src=%s to identifier=%s charIdentifier=%s after resource restart'):format(src, tostring(character.identifier), tostring(character.charIdentifier)))
end

exports("GetCharacter", function(playerSource)
    return jrsCore.GetCharacter(playerSource)
end)

exports("IsCharacterReady", function(playerSource)
    return jrsCore.IsCharacterReady(playerSource)
end)

-- Identity gate: true only when the player has a character loaded against their
-- account identifier. Scripts should call this (or IsCharacterReady) before any
-- player-bound action so nothing works without a verified identity.
exports("IsIdentityReady", function(playerSource)
    return jrsCore.IsCharacterReady(playerSource)
end)

function jrsCore.getCharacter(playerSource)
    return jrsCore.GetCharacter(playerSource)
end

function jrsCore.isCharacterReady(playerSource)
    return jrsCore.IsCharacterReady(playerSource)
end

function jrsCore.getCharacterState(playerSource)
    local src = normalizeSource(playerSource)
    if not src then return { ready = false, version = CHARACTER_API_VERSION } end

    local character = jrsCore.GetCharacter(src)
    return {
        ready = character ~= nil,
        version = CHARACTER_API_VERSION,
        identifier = character and tostring(character.identifier) or nil,
        charIdentifier = character and (tonumber(character.charIdentifier) or character.charIdentifier) or nil
    }
end

exports("GetCharacterState", function(playerSource)
    return jrsCore.getCharacterState(playerSource)
end)

AddEventHandler("jrs_core:server:clearCharacter", function(playerSource, reason)
    jrsCore.ClearCharacter(playerSource, reason)
end)

AddEventHandler("playerJoining", function()
    local src = tonumber(source)
    if src then jrsCore.SetCharacterReady(src, false, "joining") end
end)

AddEventHandler("playerDropped", function()
    local src = tonumber(source)
    if not src then return end
    -- Mark unavailable immediately, but let older playerDropped handlers save
    -- coordinates/meta from the still-attached character during this tick.
    jrsCore.SetCharacterReady(src, false, "dropped")
    SetTimeout(0, function()
        local user = jrsCore.getUser(src)
        if user then user.getUsedCharacter = nil end
        PlayerTable[src] = nil
        PlayerData[src] = nil
        CanSaveCoords[src] = nil
        UserBySource[src] = nil
        characterReady[src] = nil
        characterTransition[src] = nil
    end)
end)

-- (Startup diagnostic print removed: it only reported Lua types on boot.)
end

-- Source section: server/character_service.lua
do

-- ============================================================================
-- JRS Character Service
-- Unified character lifecycle / state bags / offline API / multijob / skills /
-- duty / appearance facade. Keeps the existing JRS database authoritative.
-- ============================================================================
JRSCharacterService = JRSCharacterService or {}
local Service = JRSCharacterService

local deleteHooks = {}
local starterHooks = {}
local switchCooldown = {}
local schemaReady = false

local function srcOf(value)
    local src = tonumber(value)
    if not src or src <= 0 then return nil end
    return src
end

local function awaitExecute(query, params)
    local p = promise.new()
    exports.oxmysql:execute(query, params or {}, function(result) p:resolve(result) end)
    return Citizen.Await(p)
end

local function firstRow(query, params)
    local rows = awaitExecute(query, params)
    return type(rows) == 'table' and rows[1] or nil
end

local function decode(value, fallback)
    if type(value) == 'table' then return value end
    if type(value) ~= 'string' or value == '' then return fallback end
    local ok, data = pcall(json.decode, value)
    return ok and type(data) == 'table' and data or fallback
end

local function encode(value)
    local ok, data = pcall(json.encode, type(value) == 'table' and value or {})
    return ok and data or '{}'
end

local function liveCharacter(source)
    source = srcOf(source)
    if not source then return nil end
    if jrsCore and type(jrsCore.GetCharacter) == 'function' then
        return jrsCore.GetCharacter(source)
    end
    return nil
end

local function charIdOf(reference)
    -- Numeric values are treated as character ids. This avoids a subtle collision
    -- where character id 5 could be mistaken for online server id 5.
    -- To resolve from a player source, pass { source = src }.
    if type(reference) == 'table' then
        local explicit = tonumber(reference.charIdentifier or reference.charidentifier or reference.characterId)
        if explicit then return explicit end
        local source = srcOf(reference.source or reference.playerSource)
        local character = source and liveCharacter(source) or nil
        return character and tonumber(character.charIdentifier) or nil
    end
    return tonumber(reference)
end

local function charIdFromSource(source)
    local src = srcOf(source)
    local character = src and liveCharacter(src) or nil
    return character and tonumber(character.charIdentifier) or nil
end

local function setState(source, key, value)
    source = srcOf(source)
    if not source then return end
    local player = Player(source)
    if player and player.state then player.state:set(key, value, true) end
end

local function cleanText(value, maxLength)
    local text = tostring(value or ''):gsub('[%c]', ' '):gsub('%s+', ' ')
    text = text:match('^%s*(.-)%s*$') or ''
    maxLength = math.max(1, tonumber(maxLength) or 128)
    if #text > maxLength then text = text:sub(1, maxLength) end
    return text
end

local function normalizeRow(row)
    if type(row) ~= 'table' then return nil end
    row.charIdentifier = tonumber(row.charidentifier or row.charIdentifier)
    row.charidentifier = row.charIdentifier
    row.jobgrade = tonumber(row.jobgrade or row.jobGrade) or 0
    row.onduty = (row.onduty == true or tonumber(row.onduty) == 1)
    row.multijobs = decode(row.multijobs, {})
    row.skills = decode(row.skills, {})
    row.meta = decode(row.meta, {})
    return row
end

local function syncLiveFields(character, row)
    if type(character) ~= 'table' or type(row) ~= 'table' then return character end
    character.multijobs = decode(row.multijobs, type(character.multijobs) == 'table' and character.multijobs or {})
    character.skills = decode(row.skills, type(character.skills) == 'table' and character.skills or {})
    character.onduty = (row.onduty == true or tonumber(row.onduty) == 1)
    character.nickname = row.nickname or character.nickname or ''
    character.occupation = row.occupation or character.occupation or ''
    character.dateofbirth = row.dateofbirth or character.dateofbirth
    character.character_desc = row.character_desc or character.character_desc or ''
    character.gender = row.gender or character.gender
    character.last_played = row.last_played or character.last_played
    character.appearance_version = tonumber(row.appearance_version) or tonumber(character.appearance_version) or 1
    return character
end

local function syncState(source, character, row)
    source = srcOf(source)
    if not source or type(character) ~= 'table' then return end
    row = row or character
    setState(source, 'CharacterId', tonumber(character.charIdentifier) or character.charIdentifier)
    setState(source, 'CharacterIdentifier', tostring(character.identifier or ''))
    setState(source, 'FirstName', tostring(character.firstname or ''))
    setState(source, 'LastName', tostring(character.lastname or ''))
    setState(source, 'Job', tostring(character.job or 'unemployed'))
    setState(source, 'JobGrade', tonumber(character.jobgrade or character.jobGrade) or 0)
    setState(source, 'JobLabel', tostring(character.joblabel or row.joblabel or character.job or 'unemployed'))
    setState(source, 'Group', tostring((jrsCore.GetGroup and jrsCore.GetGroup(source)) or 'user'))
    setState(source, 'OnDuty', character.onduty == true)
    setState(source, 'Gender', tostring(character.gender or row.gender or ''))
    setState(source, 'Nickname', tostring(character.nickname or row.nickname or ''))
end

local function ensureSkill(skillName, data)
    data = type(data) == 'table' and data or {}
    local cfg = Config.CharacterService and Config.CharacterService.Skills
    cfg = type(cfg) == 'table' and cfg[skillName] or nil
    local xpPerLevel = math.max(1, tonumber(cfg and cfg.xpPerLevel) or 100)
    local maxLevel = math.max(1, math.floor(tonumber(cfg and cfg.maxLevel) or 100))
    local xp = math.max(0, math.floor(tonumber(data.xp or data.Exp) or 0))
    local level = math.min(maxLevel, math.floor(xp / xpPerLevel) + 1)
    return {
        xp = xp,
        level = level,
        maxLevel = maxLevel,
        nextLevelXp = level >= maxLevel and xp or (level * xpPerLevel),
        label = data.label or data.Label or tostring(skillName),
    }
end

local function persistJsonColumn(character, column, value)
    if type(character) ~= 'table' or not character.identifier or not character.charIdentifier then return false end
    local encoded = encode(value)
    awaitExecute(
        ('UPDATE jrs_characters SET `%s`=@value WHERE identifier=@identifier AND charidentifier=@charid'):format(column),
        { value = encoded, identifier = character.identifier, charid = character.charIdentifier }
    )
    character[column] = value
    return true
end

local migrations = {
    "ALTER TABLE `jrs_characters` ADD COLUMN IF NOT EXISTS `multijobs` LONGTEXT NULL",
    "ALTER TABLE `jrs_characters` ADD COLUMN IF NOT EXISTS `skills` LONGTEXT NULL",
    "ALTER TABLE `jrs_characters` ADD COLUMN IF NOT EXISTS `onduty` TINYINT(1) NOT NULL DEFAULT 0",
    "ALTER TABLE `jrs_characters` ADD COLUMN IF NOT EXISTS `character_desc` VARCHAR(512) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NOT NULL DEFAULT ''",
    "ALTER TABLE `jrs_characters` ADD COLUMN IF NOT EXISTS `gender` VARCHAR(16) NULL DEFAULT NULL",
    "ALTER TABLE `jrs_characters` ADD COLUMN IF NOT EXISTS `last_played` TIMESTAMP NULL DEFAULT NULL",
    "ALTER TABLE `jrs_characters` ADD COLUMN IF NOT EXISTS `appearance_version` INT NOT NULL DEFAULT 1",
    "ALTER TABLE `jrs_characters` ADD COLUMN IF NOT EXISTS `health_state` LONGTEXT NULL",
}

CreateThread(function()
    for _, query in ipairs(migrations) do
        pcall(awaitExecute, query, {})
    end
    schemaReady = true
    TriggerEvent('jrs_core:server:characterSchemaReady')
end)

function Service.IsSchemaReady() return schemaReady end
function Service.Get(source) return liveCharacter(source) end

function Service.GetData(source)
    local src = srcOf(source)
    local character = src and liveCharacter(src) or nil
    if not character then return nil end
    local row = firstRow('SELECT * FROM jrs_characters WHERE identifier=@identifier AND charidentifier=@charid LIMIT 1', {
        identifier = character.identifier,
        charid = character.charIdentifier,
    })
    if row then syncLiveFields(character, row) end
    local meta = type(character.meta) == 'table' and character.meta or decode(character.meta, {})
    return {
        source = src,
        identifier = character.identifier,
        charIdentifier = tonumber(character.charIdentifier) or character.charIdentifier,
        firstname = character.firstname,
        lastname = character.lastname,
        nickname = character.nickname or '',
        occupation = character.occupation or '',
        dateofbirth = character.dateofbirth,
        gender = character.gender,
        description = character.character_desc or '',
        job = character.job,
        jobGrade = tonumber(character.jobgrade or character.jobGrade) or 0,
        jobLabel = character.joblabel or character.job,
        onDuty = character.onduty == true,
        group = (jrsCore.GetGroup and jrsCore.GetGroup(src)) or 'user',
        multijobs = type(character.multijobs) == 'table' and character.multijobs or decode(character.multijobs, {}),
        skills = type(character.skills) == 'table' and character.skills or decode(character.skills, {}),
        metadata = meta,
        money = tonumber(character.money) or 0,
        gold = tonumber(character.gold) or 0,
        rol = tonumber(character.rol) or 0,
        dirtymoney = tonumber(character.dirtymoney) or 0,
        xp = tonumber(character.xp) or 0,
        lastPlayed = character.last_played,
    }
end

function Service.GetOfflineById(characterId)
    characterId = tonumber(characterId)
    if not characterId then return nil end
    return normalizeRow(firstRow('SELECT * FROM jrs_characters WHERE charidentifier=@charid LIMIT 1', { charid = characterId }))
end

function Service.GetById(characterId)
    characterId = tonumber(characterId)
    if not characterId then return nil end
    for _, raw in ipairs(GetPlayers()) do
        local src = tonumber(raw)
        local character = src and liveCharacter(src)
        if character and tonumber(character.charIdentifier) == characterId then
            return character, src, true
        end
    end
    return Service.GetOfflineById(characterId), nil, false
end

function Service.GetByIdentifier(identifier)
    identifier = tostring(identifier or '')
    if identifier == '' then return {} end
    local limit = math.max(1, math.min(200, tonumber(Config.CharacterService.OfflineLookupLimit) or 50))
    local rows = awaitExecute(('SELECT * FROM jrs_characters WHERE identifier=@identifier ORDER BY charidentifier ASC LIMIT %d'):format(limit), { identifier = identifier })
    local out = {}
    for _, row in ipairs(type(rows) == 'table' and rows or {}) do out[#out + 1] = normalizeRow(row) end
    return out
end

function Service.FindByName(firstname, lastname)
    firstname = cleanText(firstname, 50)
    lastname = cleanText(lastname, 50)
    if firstname == '' then return {} end
    local limit = math.max(1, math.min(200, tonumber(Config.CharacterService.OfflineLookupLimit) or 50))
    local sql, params
    if lastname ~= '' then
        sql = ('SELECT * FROM jrs_characters WHERE firstname=@firstname AND lastname=@lastname ORDER BY last_played DESC LIMIT %d'):format(limit)
        params = { firstname = firstname, lastname = lastname }
    else
        sql = ('SELECT * FROM jrs_characters WHERE firstname=@firstname ORDER BY last_played DESC LIMIT %d'):format(limit)
        params = { firstname = firstname }
    end
    local rows = awaitExecute(sql, params)
    local out = {}
    for _, row in ipairs(type(rows) == 'table' and rows or {}) do out[#out + 1] = normalizeRow(row) end
    return out
end

function Service.GetCount(source)
    local src = srcOf(source)
    if not src then return 0 end
    local identifier = GetPlayerIdentifierByType(src, 'steam') or GetPlayerIdentifier(src)
    if not identifier then return 0 end
    local row = firstRow('SELECT COUNT(*) AS total FROM jrs_characters WHERE identifier=@identifier', { identifier = identifier })
    return tonumber(row and (row.total or row['COUNT(*)'])) or 0
end

function Service.GetMaxCharacters(source)
    local src = srcOf(source)
    if not src then return tonumber(Config.Char_Count) or 1 end
    local user = jrsCore.getUser and jrsCore.getUser(src) or nil
    return math.max(1, tonumber(user and user.chars) or tonumber(Config.Char_Count) or 1)
end

function Service.CanCreate(source)
    return Service.GetCount(source) < Service.GetMaxCharacters(source)
end

function Service.SetMaxCharacters(source, count)
    local src = srcOf(source)
    count = math.max(1, math.floor(tonumber(count) or 1))
    if not src then return false end
    local user = jrsCore.getUser and jrsCore.getUser(src) or nil
    if not user or not user.identifier then return false end
    awaitExecute('UPDATE jrs_users SET chars=@count, chars_override=@count WHERE identifier=@identifier', { count = count, identifier = user.identifier })
    user.chars = count
    if LoadedUsers and LoadedUsers[user.identifier] then
        LoadedUsers[user.identifier].chars = count
    end
    if UserBySource and UserBySource[src] then
        UserBySource[src].chars = count
    end
    return true
end

function Service.GetMetadata(source, key, default)
    local character = liveCharacter(source)
    if not character then return default end
    local meta = type(character.meta) == 'table' and character.meta or decode(character.meta, {})
    if key == nil then return meta end
    local value = meta[tostring(key)]
    return value == nil and default or value
end

function Service.SetMetadata(source, key, value)
    local character = liveCharacter(source)
    if not character then return false end
    local meta = type(character.meta) == 'table' and character.meta or decode(character.meta, {})
    meta[tostring(key)] = value
    character.meta = meta
    awaitExecute('UPDATE jrs_characters SET meta=@meta WHERE identifier=@identifier AND charidentifier=@charid', {
        meta = encode(meta), identifier = character.identifier, charid = character.charIdentifier
    })
    TriggerEvent('jrs_core:server:metadataChanged', tonumber(source), tostring(key), value)
    return true
end

function Service.AddMetadata(source, key, amount)
    local current = tonumber(Service.GetMetadata(source, key, 0)) or 0
    return Service.SetMetadata(source, key, current + (tonumber(amount) or 0))
end

function Service.RemoveMetadata(source, key, amount)
    local current = tonumber(Service.GetMetadata(source, key, 0)) or 0
    return Service.SetMetadata(source, key, current - (tonumber(amount) or 0))
end

function Service.GetJobs(source)
    local character = liveCharacter(source)
    if not character then return {} end
    local jobs = type(character.multijobs) == 'table' and character.multijobs or decode(character.multijobs, {})
    local active = tostring(character.job or 'unemployed')
    if jobs[active] == nil then
        jobs[active] = { grade = tonumber(character.jobgrade) or 0, label = character.joblabel or active }
    end
    character.multijobs = jobs
    return jobs
end

function Service.AddJob(source, job, grade, label)
    local character = liveCharacter(source)
    job = cleanText(job, 64)
    if not character or job == '' then return false, 'invalid_job' end
    local jobs = Service.GetJobs(source)
    local count = 0
    for _ in pairs(jobs) do count = count + 1 end
    local maxJobs = math.floor(tonumber(Config.CharacterService.MaxJobs) or 0)
    if jobs[job] == nil and maxJobs > 0 and count >= maxJobs then
        return false, 'max_jobs'
    end
    jobs[job] = { grade = math.max(0, math.floor(tonumber(grade) or 0)), label = cleanText(label or job, 80) }
    persistJsonColumn(character, 'multijobs', jobs)
    TriggerEvent('jrs_core:server:multiJobChanged', tonumber(source), jobs)
    return true
end

function Service.RemoveJob(source, job)
    local character = liveCharacter(source)
    job = cleanText(job, 64)
    if not character or job == '' then return false end
    if tostring(character.job) == job then return false, 'active_job' end
    local jobs = Service.GetJobs(source)
    if jobs[job] == nil then return false, 'not_found' end
    jobs[job] = nil
    persistJsonColumn(character, 'multijobs', jobs)
    TriggerEvent('jrs_core:server:multiJobChanged', tonumber(source), jobs)
    return true
end

function Service.SwitchJob(source, job)
    local src = srcOf(source)
    local character = src and liveCharacter(src)
    job = cleanText(job, 64)
    if not character or job == '' then return false, 'invalid_job' end
    local jobs = Service.GetJobs(src)
    local entry = jobs[job]
    if not entry then return false, 'job_not_owned' end
    local now = os.time()
    local last = tonumber(switchCooldown[src]) or 0
    local cd = math.max(0, tonumber(Config.CharacterService.JobSwitchCooldownSeconds) or 0)
    if now - last < cd then return false, 'cooldown' end
    local ok, reason = Character.setJob(src, job, tonumber(entry.grade) or 0)
    if ok ~= true then return false, reason or 'set_job_failed' end
    switchCooldown[src] = now
    Service.SetDuty(src, false)
    return true
end

function Service.SetDuty(source, state)
    local src = srcOf(source)
    local character = src and liveCharacter(src)
    if not character then return false end
    state = state == true
    character.onduty = state
    awaitExecute('UPDATE jrs_characters SET onduty=@duty WHERE identifier=@identifier AND charidentifier=@charid', {
        duty = state and 1 or 0, identifier = character.identifier, charid = character.charIdentifier
    })
    setState(src, 'OnDuty', state)
    TriggerEvent('jrs_core:server:dutyChanged', src, state, character.job)
    TriggerClientEvent('jrs_core:client:dutyChanged', src, state, character.job)
    return true
end

function Service.ToggleDuty(source)
    local character = liveCharacter(source)
    if not character then return false end
    local value = character.onduty ~= true
    Service.SetDuty(source, value)
    return value
end

function Service.GetDutyPlayers(job)
    job = tostring(job or '')
    local list = {}
    for _, raw in ipairs(GetPlayers()) do
        local src = tonumber(raw)
        local character = src and liveCharacter(src)
        if character and tostring(character.job) == job and character.onduty == true then
            list[#list + 1] = src
        end
    end
    return list, #list
end

function Service.GetSkills(source)
    local character = liveCharacter(source)
    if not character then return {} end
    local skills = type(character.skills) == 'table' and character.skills or decode(character.skills, {})
    character.skills = skills
    return skills
end

function Service.GetSkill(source, skillName)
    skillName = tostring(skillName or '')
    if skillName == '' then return nil end
    local skills = Service.GetSkills(source)
    local normalized = ensureSkill(skillName, skills[skillName])
    skills[skillName] = normalized
    return normalized
end

function Service.SetSkillXP(source, skillName, xp)
    local character = liveCharacter(source)
    skillName = tostring(skillName or '')
    if not character or skillName == '' then return false end
    local skills = Service.GetSkills(source)
    local before = ensureSkill(skillName, skills[skillName])
    skills[skillName] = ensureSkill(skillName, { xp = math.max(0, math.floor(tonumber(xp) or 0)), label = before.label })
    persistJsonColumn(character, 'skills', skills)
    if skills[skillName].level ~= before.level then
        TriggerEvent('jrs_core:server:skillLevelChanged', tonumber(source), skillName, skills[skillName].level, before.level)
        TriggerClientEvent('jrs_core:client:skillLevelChanged', tonumber(source), skillName, skills[skillName].level, before.level)
    end
    return true, skills[skillName]
end

function Service.AddSkillXP(source, skillName, amount)
    local current = Service.GetSkill(source, skillName)
    if not current then return false end
    return Service.SetSkillXP(source, skillName, current.xp + (tonumber(amount) or 0))
end

function Service.GetAppearance(sourceOrCharId)
    local charid = charIdOf(sourceOrCharId)
    if not charid then return nil end
    local row = firstRow('SELECT skinPlayer, compPlayer, appearance_version FROM jrs_characters WHERE charidentifier=@charid LIMIT 1', { charid = charid })
    if not row then return nil end
    local appearance = {
        charIdentifier = charid,
        skin = decode(row.skinPlayer, {}),
        components = decode(row.compPlayer, {}),
        version = tonumber(row.appearance_version) or 1,
    }
    if GetResourceState('jrs_clothing') == 'started' then
        local ok, clothes, outfit, hidden = pcall(function() return exports.jrs_clothing:GetCharacterClothes(charid) end)
        if ok and type(clothes) == 'table' and next(clothes) ~= nil then
            appearance.components, appearance.outfitId, appearance.hiddenCategories = clothes, outfit, hidden
        end
    end
    if GetResourceState('jrs_barber') == 'started' then
        local ok, barber = pcall(function() return exports.jrs_barber:GetCharacterBarber(charid) end)
        if ok and type(barber) == 'table' then appearance.barber = barber end
    end
    return appearance
end

function Service.SaveAppearance(sourceOrCharId, data)
    if type(data) ~= 'table' then return false, 'invalid_data' end
    local charid = charIdOf(sourceOrCharId)
    if not charid then return false, 'character_not_found' end
    local updates, params = {}, { charid = charid }
    if type(data.skin) == 'table' then
        updates[#updates + 1] = 'skinPlayer=@skin'
        params.skin = encode(data.skin)
    end
    if type(data.components) == 'table' then
        updates[#updates + 1] = 'compPlayer=@components'
        params.components = encode(data.components)
    end
    updates[#updates + 1] = 'appearance_version=appearance_version+1'
    if #updates > 0 then
        awaitExecute('UPDATE jrs_characters SET ' .. table.concat(updates, ', ') .. ' WHERE charidentifier=@charid', params)
    end

    if type(data.components) == 'table' and GetResourceState('jrs_clothing') == 'started' then
        pcall(function() exports.jrs_clothing:SetCharacterClothes(charid, data.components, data.outfitId) end)
    end
    if type(data.barber) == 'table' and GetResourceState('jrs_barber') == 'started' then
        local b = data.barber
        pcall(function()
            exports.jrs_barber:SetCharacterBarber(charid, b.hairstyle or {}, b.overlays or {}, b.permanentoverlay or {}, b.outfit_id or b.outfitId)
        end)
    end

    local character, liveSource = Service.GetById(charid)
    if liveSource and type(character) == 'table' then
        if type(data.skin) == 'table' then character.skin = encode(data.skin) end
        if type(data.components) == 'table' then character.comp = encode(data.components) end
        TriggerEvent('jrs_core:server:appearanceChanged', liveSource, charid, data)
    end
    return true
end

function Service.RefreshAppearanceCache(sourceOrCharId)
    local charid = charIdOf(sourceOrCharId)
    if not charid then return false, 'character_not_found' end
    local appearance = Service.GetAppearance(charid)
    if not appearance then return false, 'appearance_not_found' end
    local character, liveSource = Service.GetById(charid)
    if liveSource and type(character) == 'table' then
        character.skin = encode(appearance.skin or {})
        character.comp = encode(appearance.components or {})
        character.components = character.comp
        character.appearance_version = tonumber(appearance.version) or tonumber(character.appearance_version) or 1
        TriggerEvent('jrs_core:server:appearanceChanged', liveSource, charid, appearance)
        TriggerClientEvent('jrs_core:client:appearanceChanged', liveSource, charid, appearance.version)
    end
    return true, appearance
end

function Service.SaveHealthState(source, healthState)
    local character = liveCharacter(source)
    if not character or type(healthState) ~= 'table' then return false end
    awaitExecute('UPDATE jrs_characters SET health_state=@state WHERE identifier=@identifier AND charidentifier=@charid', {
        state = encode(healthState), identifier = character.identifier, charid = character.charIdentifier
    })
    character.healthState = healthState
    return true
end

function Service.GetHealthState(sourceOrCharId)
    local charid = charIdOf(sourceOrCharId)
    if not charid then return nil end
    local row = firstRow('SELECT health_state FROM jrs_characters WHERE charidentifier=@charid LIMIT 1', { charid = charid })
    return row and decode(row.health_state, {}) or {}
end

function Service.GetAppearanceForSource(source)
    local charid = charIdFromSource(source)
    return charid and Service.GetAppearance(charid) or nil
end

function Service.RefreshAppearanceForSource(source)
    local charid = charIdFromSource(source)
    if not charid then return false, 'character_not_found' end
    return Service.RefreshAppearanceCache(charid)
end

function Service.GetHealthStateForSource(source)
    local charid = charIdFromSource(source)
    return charid and Service.GetHealthState(charid) or nil
end

-- Changes the identity of the character a player is using right now (name,
-- nickname, occupation, story) everywhere at once: the database row, the live
-- character, jrs_core's own caches and the state bags. The caller (jrs_character)
-- validates the text; this only stores it. Without updating the live character,
-- the next Service.Save would write the old name straight back.
function Service.SetIdentity(source, fields)
    local src = srcOf(source)
    local character = src and liveCharacter(src)
    if not character or type(fields) ~= 'table' then return false, 'character_not_ready' end

    local firstname = cleanText(fields.firstname, 100)
    local lastname = cleanText(fields.lastname, 100)
    if firstname == '' or lastname == '' then return false, 'name_required' end

    local old = {
        firstname = character.firstname, lastname = character.lastname,
        nickname = character.nickname, occupation = character.occupation,
        lore = character.character_desc,
    }
    local new = {
        firstname = firstname, lastname = lastname,
        nickname = cleanText(fields.nickname, 100),
        occupation = cleanText(fields.occupation, 100),
        lore = cleanText(fields.lore, 1000),
    }

    local result = awaitExecute([[
        UPDATE jrs_characters
        SET firstname=@firstname, lastname=@lastname, nickname=@nickname,
            occupation=@occupation, character_desc=@lore
        WHERE identifier=@identifier AND charidentifier=@charid
    ]], {
        firstname = new.firstname, lastname = new.lastname, nickname = new.nickname,
        occupation = new.occupation, lore = new.lore,
        identifier = character.identifier, charid = character.charIdentifier,
    })
    local affected = type(result) == 'table' and (result.affectedRows or result.changedRows) or result
    if not affected or tonumber(affected) == 0 then return false, 'db_failed' end

    character.firstname, character.lastname = new.firstname, new.lastname
    character.nickname, character.occupation = new.nickname, new.occupation
    character.character_desc = new.lore
    if PlayerTable and PlayerTable[src] then
        PlayerTable[src].firstname, PlayerTable[src].lastname = new.firstname, new.lastname
    end
    if PlayerData and PlayerData[src] then
        PlayerData[src].firstname, PlayerData[src].lastname = new.firstname, new.lastname
    end
    setState(src, 'FirstName', new.firstname)
    setState(src, 'LastName', new.lastname)
    setState(src, 'Nickname', new.nickname)

    -- Other resources (ID card, ...) keep their own copy of the name: they
    -- listen to this and rewrite it.
    TriggerEvent('jrs_core:server:characterIdentityChanged', src, tonumber(character.charIdentifier), old, new)
    TriggerClientEvent('jrs_core:client:characterIdentityChanged', src, new)
    return true
end

function Service.Save(source)
    local src = srcOf(source)
    local character = src and liveCharacter(src)
    if not character then return false end
    awaitExecute([[
        UPDATE jrs_characters
        SET firstname=@firstname, lastname=@lastname, job=@job, jobgrade=@jobgrade,
            onduty=@onduty, multijobs=@multijobs, skills=@skills, meta=@meta,
            last_played=CURRENT_TIMESTAMP
        WHERE identifier=@identifier AND charidentifier=@charid
    ]], {
        firstname = character.firstname or '',
        lastname = character.lastname or '',
        job = character.job or 'unemployed',
        jobgrade = tonumber(character.jobgrade) or 0,
        onduty = character.onduty == true and 1 or 0,
        multijobs = encode(Service.GetJobs(src)),
        skills = encode(Service.GetSkills(src)),
        meta = encode(type(character.meta) == 'table' and character.meta or decode(character.meta, {})),
        identifier = character.identifier,
        charid = character.charIdentifier,
    })
    TriggerEvent('jrs_core:server:characterSaved', src, character)
    return true
end

function Service.RegisterDeleteHook(name, callback)
    name = tostring(name or '')
    if name == '' or type(callback) ~= 'function' then return false end
    deleteHooks[name] = callback
    return true
end

function Service.RunDeleteHooks(characterId, identifier, phase)
    local okAll = true
    for name, callback in pairs(deleteHooks) do
        local ok, result = pcall(callback, tonumber(characterId), identifier, phase or 'before')
        if not ok or result == false then
            okAll = false
            print(('^1[jrs_core] character delete hook %s failed: %s^0'):format(name, tostring(result)))
        end
    end
    TriggerEvent('jrs_core:server:characterDeleteHook', tonumber(characterId), identifier, phase or 'before')
    return okAll
end

function Service.RegisterStarterHook(name, callback)
    name = tostring(name or '')
    if name == '' or type(callback) ~= 'function' then return false end
    starterHooks[name] = callback
    return true
end

function Service.RunStarterHooks(source, characterId)
    for name, callback in pairs(starterHooks) do
        local ok, err = pcall(callback, tonumber(source), tonumber(characterId))
        if not ok then print(('^1[jrs_core] starter hook %s failed: %s^0'):format(name, tostring(err))) end
    end
    TriggerEvent('jrs_core:server:firstCharacterSetup', tonumber(source), tonumber(characterId))
end

function Service.GetPlayer(source)
    local src = srcOf(source)
    if not src then return nil end
    return {
        source = src,
        PlayerData = Service.GetData(src),
        Character = liveCharacter(src),
        Functions = {
            AddMoney = function(amount) return jrsCore.addAccount(src, 0, amount) end,
            RemoveMoney = function(amount) return jrsCore.removeAccount(src, 0, amount) end,
            GetMoney = function() return jrsCore.getAccount(src, 0) end,
            SetJob = function(job, grade)
                if type(Character) == 'table' and type(Character.setJob) == 'function' then
                    return Character.setJob(src, job, tonumber(grade) or 0)
                end
                return false, 'set_job_unavailable'
            end,
            SetDuty = function(state) return Service.SetDuty(src, state) end,
            ToggleDuty = function() return Service.ToggleDuty(src) end,
            GetMetadata = function(key, default) return Service.GetMetadata(src, key, default) end,
            SetMetadata = function(key, value) return Service.SetMetadata(src, key, value) end,
            AddSkillXP = function(skill, amount) return Service.AddSkillXP(src, skill, amount) end,
            Save = function() return Service.Save(src) end,
        }
    }
end

-- Refresh extended fields and state bags only after the core has accepted the
-- selected character. No fixed Wait() is required by dependent resources.
AddEventHandler('jrs_core:server:characterReady', function(source, character)
    local src = srcOf(source)
    if not src or type(character) ~= 'table' then return end
    local row = firstRow('SELECT * FROM jrs_characters WHERE identifier=@identifier AND charidentifier=@charid LIMIT 1', {
        identifier = character.identifier, charid = character.charIdentifier
    })
    if row then syncLiveFields(character, row) end
    awaitExecute('UPDATE jrs_characters SET last_played=CURRENT_TIMESTAMP WHERE identifier=@identifier AND charidentifier=@charid', {
        identifier = character.identifier, charid = character.charIdentifier
    })
    syncState(src, character, row)
end)

AddEventHandler('jrs_core:server:characterUnloaded', function(source, character)
    local src = srcOf(source)
    if src then
        switchCooldown[src] = nil
        setState(src, 'OnDuty', false)
        setState(src, 'Job', false)
        setState(src, 'JobGrade', false)
        setState(src, 'FirstName', false)
        setState(src, 'LastName', false)
    end
end)

AddEventHandler('playerDropped', function()
    switchCooldown[tonumber(source)] = nil
end)

-- Stable direct exports
exports('GetPlayerObject', Service.GetPlayer)
exports('GetOfflineCharacter', Service.GetOfflineById)
exports('GetCharacterById', Service.GetById)
exports('GetCharactersByIdentifier', Service.GetByIdentifier)
exports('FindCharactersByName', Service.FindByName)
exports('GetCharacterCount', Service.GetCount)
exports('GetMaxCharacters', Service.GetMaxCharacters)
exports('CanCreateCharacter', Service.CanCreate)
exports('SetMaxCharacters', Service.SetMaxCharacters)
exports('SetCharacterIdentity', Service.SetIdentity)
exports('GetMetadata', Service.GetMetadata)
exports('SetMetadata', Service.SetMetadata)
exports('AddMetadata', Service.AddMetadata)
exports('RemoveMetadata', Service.RemoveMetadata)
exports('GetJobs', Service.GetJobs)
exports('AddJob', Service.AddJob)
exports('RemoveJob', Service.RemoveJob)
exports('SwitchJob', Service.SwitchJob)
exports('SetDuty', Service.SetDuty)
exports('ToggleDuty', Service.ToggleDuty)
exports('GetDutyPlayers', Service.GetDutyPlayers)
exports('GetSkill', Service.GetSkill)
exports('GetSkills', Service.GetSkills)
exports('SetSkillXP', Service.SetSkillXP)
exports('AddSkillXP', Service.AddSkillXP)
exports('GetAppearance', Service.GetAppearance)
exports('GetAppearanceForSource', Service.GetAppearanceForSource)
exports('SaveAppearance', Service.SaveAppearance)
exports('RefreshAppearanceCache', Service.RefreshAppearanceCache)
exports('RefreshAppearanceForSource', Service.RefreshAppearanceForSource)
exports('RegisterCharacterDeleteHook', Service.RegisterDeleteHook)
exports('RegisterCharacterStarterHook', Service.RegisterStarterHook)
exports('SaveCharacter', Service.Save)
exports('SaveHealthState', Service.SaveHealthState)
exports('GetHealthState', Service.GetHealthState)
exports('GetHealthStateForSource', Service.GetHealthStateForSource)
exports('RunCharacterDeleteHooks', Service.RunDeleteHooks)
exports('RunStarterHooks', Service.RunStarterHooks)
end

-- Source section: modules/notify/server.lua
do
JRSServerToast = JRSServerToast or {}
local function JRSRegisterServerToast(name, fn) JRSServerToast[name] = fn end
-- ============================================================================
--  jrs_notify / server/server.lua
--  Server-side entry points. Anything server-authoritative (payouts, job
--  results, admin actions) notifies a player through here instead of inventing
--  its own client event.
-- ============================================================================

local function targetOf(source)
    local id = tonumber(source)
    if not id or id <= 0 then return nil end
    return id
end

--- exports.jrs_core:Toast(source, text, notifyType, duration, title)
JRSRegisterServerToast('Notify', function(source, text, notifyType, duration, title)
    local target = targetOf(source)
    if not target then return false end
    if text == nil or tostring(text) == '' then return false end

    TriggerClientEvent('jrs_notify:show', target, {
        text = text,
        type = notifyType,
        duration = duration,
        title = title,
        source = GetInvokingResource(),
    })
    return true
end)

--- exports.jrs_core:ShowNotification(source, payload)
JRSRegisterServerToast('Show', function(source, payload)
    local target = targetOf(source)
    if not target or type(payload) ~= 'table' then return false end
    if payload.source == nil then payload.source = GetInvokingResource() end

    TriggerClientEvent('jrs_notify:show', target, payload)
    return true
end)

--- exports.jrs_notify:NotifyAll(text, notifyType, duration, title)
JRSRegisterServerToast('NotifyAll', function(text, notifyType, duration, title)
    if text == nil or tostring(text) == '' then return false end

    TriggerClientEvent('jrs_notify:show', -1, {
        text = text,
        type = notifyType,
        duration = duration,
        title = title,
        source = GetInvokingResource(),
    })
    return true
end)

-- Event form, for scripts that cannot call an export from where they are.
RegisterNetEvent('jrs_notify:server:notify', function(target, text, notifyType, duration, title)
    -- Only trusted server-side callers may use this. A client triggering it
    -- would arrive with a real source, so refuse those outright: a player must
    -- never be able to push a notification onto another player.
    if source ~= nil and tonumber(source) and tonumber(source) > 0 then return end

    local id = targetOf(target)
    if not id then return end

    TriggerClientEvent('jrs_notify:show', id, {
        text = text,
        type = notifyType,
        duration = duration,
        title = title,
    })
end)
end

-- Source section: server/hud_layout.lua
do
local HUD_LAYOUT_TABLE = 'jrs_core_hud_layouts'
local tableReady = false
local pendingRequests = {}
local lastRequestAt = {}
local lastSaveAt = {}
local loadLayoutForSource
local allowedElements = {
    PlayerGold = true,
    PlayerMoney = true,
    PlayerDirtyMoney = true,
    id = true,
    job = true,
    xp = true,
    town = true,
    pvp = true,
    doubleXpHud = true,
}

-- Matches html/main.js's own CROSSHAIR_COLORS keys - a fixed palette rather
-- than an arbitrary hex, since the reticle is a tinted raster PNG, not text
-- or an SVG path that could just take a plain colour.
local allowedCrosshairColors = {
    white = true, red = true, green = true, blue = true, yellow = true,
    pink = true, purple = true, cyan = true, orange = true, black = true,
}

local function sanitizeCrosshairColor(value)
    if type(value) == 'string' and allowedCrosshairColors[value] then return value end
    return 'white'
end

-- 0 = game default reticle, 1..12 = custom shapes. Saves from before the
-- dedicated default tile carry no v=2 stamp, and there shape 1 meant "game
-- default" - keep it that way so nobody's reticle changes on its own.
local CROSSHAIR_LAYOUT_VERSION = 2

local function sanitizeCrosshairShape(value, version)
    local shape = math.floor(tonumber(value) or 0)
    if shape ~= shape then shape = 0 end
    if tonumber(version) ~= CROSSHAIR_LAYOUT_VERSION and shape == 1 then shape = 0 end
    return math.max(0, math.min(12, shape))
end

local function initializeHudLayoutTable()
    exports.oxmysql:execute(([=[
        CREATE TABLE IF NOT EXISTS `%s` (
            `identifier` VARCHAR(100) NOT NULL,
            `charidentifier` INT NOT NULL,
            `layout` LONGTEXT NOT NULL,
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`identifier`, `charidentifier`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]=]):format(HUD_LAYOUT_TABLE), {}, function()
        tableReady = true
        for src in pairs(pendingRequests) do
            pendingRequests[src] = nil
            if loadLayoutForSource then loadLayoutForSource(src) end
        end
    end)
end

local function getAuthoritativeCharacter(playerSource)
    local src = tonumber(playerSource)
    if not src or src <= 0 or not jrsCore.IsCharacterReady(src) then return nil end
    local character = jrsCore.GetCharacter(src)
    if type(character) ~= 'table' or character.identifier == nil or character.charIdentifier == nil then return nil end
    return character
end

-- #rrggbb only, matching html/main.js's own HEX_COLOR_RE - anything else
-- (missing, malformed, an attempted CSS injection) is dropped rather than
-- saved, same as every other field here.
local function sanitizeHexColor(value)
    if type(value) ~= 'string' then return nil end
    if not value:match('^#%x%x%x%x%x%x$') then return nil end
    return value
end

-- Global on purpose (not `local`) - this file loads before hud_export.lua in
-- fxmanifest.lua's explicit server_scripts list, so the export handler can
-- reuse this exact same validation on the layout it receives from the NUI,
-- rather than trusting client-sent data or duplicating the rules.
function sanitizeLayout(layout)
    if type(layout) ~= 'table' then return nil end
    local clean = {}
    local count = 0
    local hasVisibleElement = false

    if type(layout.crosshair) == 'table' then
        clean.crosshair = {
            shape = sanitizeCrosshairShape(layout.crosshair.shape, layout.crosshair.v),
            color = sanitizeCrosshairColor(layout.crosshair.color),
            v = CROSSHAIR_LAYOUT_VERSION,
        }
    end

    for elementId, point in pairs(layout) do
        if elementId ~= 'crosshair' and allowedElements[elementId] and type(point) == 'table' then
            local x = tonumber(point.x)
            local y = tonumber(point.y)
            if x and y and x == x and y == y then
                local scale = tonumber(point.scale) or 1.0
                if scale ~= scale then scale = 1.0 end
                clean[elementId] = {
                    x = math.max(0.0, math.min(1.0, x)),
                    y = math.max(0.0, math.min(1.0, y)),
                    scale = math.max(0.5, math.min(1.8, scale)),
                    visible = point.visible ~= false,
                    color = sanitizeHexColor(point.color),
                }
                count = count + 1
                if clean[elementId].visible then hasVisibleElement = true end
            end
        end
        if count >= 10 then break end
    end

    -- The previous editor/server forced every compact row to false. Recover
    -- only those complete, unversioned all-hidden layouts. Current layouts
    -- carry a version, so intentionally hiding every row remains supported.
    if layout.visibilityVersion == nil and count >= 8 and not hasVisibleElement then
        local defaults = type(Config.HudDefaultLayout) == 'table' and Config.HudDefaultLayout or {}
        for elementId, point in pairs(clean) do
            if allowedElements[elementId] then
                local default = defaults[elementId]
                point.visible = not (type(default) == 'table' and default.visible == false)
            end
        end
    end
    if next(clean) ~= nil then clean.visibilityVersion = 1 end

    return clean
end

local function sameCharacter(left, right)
    return type(left) == 'table'
        and type(right) == 'table'
        and tostring(left.identifier) == tostring(right.identifier)
        and tostring(left.charIdentifier) == tostring(right.charIdentifier)
end

loadLayoutForSource = function(src)
    local requestedCharacter = getAuthoritativeCharacter(src)
    if not requestedCharacter then return end

    local identifier = tostring(requestedCharacter.identifier)
    local charId = tonumber(requestedCharacter.charIdentifier) or requestedCharacter.charIdentifier
    exports.oxmysql:fetch(
        ('SELECT `layout` FROM `%s` WHERE `identifier` = ? AND `charidentifier` = ? LIMIT 1'):format(HUD_LAYOUT_TABLE),
        { identifier, charId },
        function(rows)
            if GetPlayerPing(src) <= 0 then return end
            local activeCharacter = getAuthoritativeCharacter(src)
            if not sameCharacter(requestedCharacter, activeCharacter) then return end

            local layout = nil
            if rows and rows[1] and type(rows[1].layout) == 'string' then
                local ok, decoded = pcall(json.decode, rows[1].layout)
                if ok then layout = sanitizeLayout(decoded) end
            end

            -- No saved row for this character yet - fall back to the exported/
            -- admin-set house default (server/hud_export.lua) instead of an
            -- empty table, so a fresh character actually sees whatever an
            -- admin exported, not just the NUI's own hardcoded CSS positions.
            if not layout or next(layout) == nil then
                layout = sanitizeLayout(Config.HudDefaultLayout) or {}
            end

            -- isAdmin() is defined (as a global) in hud_export.lua - reused
            -- here so the NUI knows whether to show the Developer/"Export
            -- Defaults" section at all, on top of hud_export.lua's own
            -- server-side enforcement.
            TriggerClientEvent('jrs_core:hud:applyLayout', src, layout, charId, isAdmin(src))
        end
    )
end

RegisterNetEvent('jrs_core:hud:requestLayout', function()
    local src = tonumber(source)
    if not src then return end

    local now = GetGameTimer()
    if lastRequestAt[src] and now - lastRequestAt[src] < 500 then return end
    lastRequestAt[src] = now

    if not tableReady then
        pendingRequests[src] = true
        return
    end
    loadLayoutForSource(src)
end)

RegisterNetEvent('jrs_core:hud:saveLayout', function(layout)
    local src = tonumber(source)
    if not src then return end

    local now = GetGameTimer()
    if lastSaveAt[src] and now - lastSaveAt[src] < 750 then return end
    lastSaveAt[src] = now

    local character = getAuthoritativeCharacter(src)
    local clean = sanitizeLayout(layout)
    if not character or not clean then return end

    exports.oxmysql:execute(
        ('INSERT INTO `%s` (`identifier`, `charidentifier`, `layout`) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE `layout` = VALUES(`layout`)'):format(HUD_LAYOUT_TABLE),
        {
            tostring(character.identifier),
            tonumber(character.charIdentifier) or character.charIdentifier,
            json.encode(clean),
        }
    )
end)

AddEventHandler('playerDropped', function()
    local src = tonumber(source)
    if not src then return end
    pendingRequests[src] = nil
    lastRequestAt[src] = nil
    lastSaveAt[src] = nil
end)

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    initializeHudLayoutTable()
end)
end

-- Source section: server/hud_export.lua
do
-- =====================================================================
-- jrs_core - COMPACT HUD LAYOUT EXPORT (admin)
-- =====================================================================
-- Lets an admin arrange the compact HUD in game, then applies that exact
-- layout straight into Config.HudDefaultLayout in the LIVE config/config.lua
-- (no manual review/paste step - 2026-09-06). That table is what any
-- character with no saved layout row falls back to (see
-- server/hud_layout.lua's loadLayoutForSource).
--
-- The same generated table is also sent back to the client, which copies it
-- to the OS clipboard (see client/hud_layout.lua + html/hud-export-clipboard.js),
-- purely as a convenience - the live file is already updated by the time
-- that happens.
--
-- Applying config.lua's Config.HudDefaultLayout takes effect on the next
-- resource restart, same as any other Config.* edit.
-- =====================================================================

local LIVE_FILE = 'config/config.lua'

-- Global on purpose (not `local`) - hud_layout.lua's loadLayoutForSource and
-- server/api.lua's ApplyHudLayout both call this too, so the NUI knows
-- whether to show the Developer/"Export Defaults" section at all, on top of
-- the enforcement below.
function isAdmin(src)
    src = tonumber(src or 0)
    if not src or src <= 0 then return false end

    local ok, user = pcall(jrsCore.getUser, src)
    if not ok or not user then return false end

    return Config.IsAdminGroup(user.group) == true
end

local function notify(src, text)
    TriggerClientEvent('jrsCore:notify', tonumber(src), 'HUD EXPORT', tostring(text or ''), 'placeholder', 6000)
end

local function quote(value)
    return "'" .. tostring(value):gsub("'", "\\'") .. "'"
end

-- Turns the flat {elementId = {x,y,scale,visible,color}} shape the NUI/
-- sanitizeLayout use into just the `{...}` table literal (no assignment,
-- no header comment) - this is what gets spliced into Config.HudDefaultLayout
-- in the live file, so it must be a bare value, not a statement.
local function serialiseTable(layout)
    local names = {}
    for elementId, point in pairs(layout) do
        if type(point) == 'table' then names[#names + 1] = elementId end
    end
    table.sort(names)

    local out = {}
    out[#out + 1] = '{'

    for _, elementId in ipairs(names) do
        local point = layout[elementId]
        if type(point) == 'table' then
            out[#out + 1] = ('    %s = {'):format(elementId)
            if elementId == 'crosshair' then
                -- Not a positioned element - shape/colour only, no x/y/scale.
                out[#out + 1] = ('        shape = %s,'):format(tostring(math.floor(tonumber(point.shape) or 0)))
                out[#out + 1] = '        v = 2,'
                out[#out + 1] = ('        color = %s,'):format(quote(type(point.color) == 'string' and point.color or 'white'))
            else
                out[#out + 1] = ('        x = %s,'):format(tostring(tonumber(point.x) or 0))
                out[#out + 1] = ('        y = %s,'):format(tostring(tonumber(point.y) or 0))
                out[#out + 1] = ('        scale = %s,'):format(tostring(tonumber(point.scale) or 1.0))
                out[#out + 1] = ('        visible = %s,'):format(point.visible == false and 'false' or 'true')
                if type(point.color) == 'string' then
                    out[#out + 1] = ('        color = %s,'):format(quote(point.color))
                end
            end
            out[#out + 1] = '    },'
        end
    end

    out[#out + 1] = '}'
    return table.concat(out, '\n'), #names
end

-- Splices `assignment` (a full "Config.HudDefaultLayout = { ... }" statement)
-- over whatever Config.HudDefaultLayout currently is in the live config.lua,
-- leaving everything else in the file untouched. %b{} does a balanced-brace
-- match, so this is safe even though the table itself contains nested {}.
local function applyToLiveConfig(assignment)
    local raw = LoadResourceFile(GetCurrentResourceName(), LIVE_FILE)
    if not raw then
        return false, 'could not read ' .. LIVE_FILE
    end

    local newRaw, count = raw:gsub('Config%.HudDefaultLayout%s*=%s*%b{}', function() return assignment end, 1)
    if count == 0 then
        return false, 'could not find Config.HudDefaultLayout in ' .. LIVE_FILE
    end

    if not SaveResourceFile(GetCurrentResourceName(), LIVE_FILE, newRaw, -1) then
        return false, 'could not write ' .. LIVE_FILE
    end

    return true
end

RegisterNetEvent('jrs_core:hud:exportDefaults', function(layout)
    local src = source

    if not isAdmin(src) then
        notify(src, _Up(src, 'core_you_do_not_have_permission_to'))
        return
    end

    local clean = sanitizeLayout(layout)
    if not clean or next(clean) == nil then
        notify(src, _Up(src, 'core_could_not_read_your_current_hud'))
        return
    end

    local tableBody, count = serialiseTable(clean)
    local assignment = 'Config.HudDefaultLayout = ' .. tableBody

    local ok, err = applyToLiveConfig(assignment)
    if not ok then
        notify(src, _Up(src, 'core_export_failed') .. tostring(err))
        print(('^1[jrs_core] HUD export failed: %s^0'):format(tostring(err)))
        return
    end

    notify(src, (_Up(src, 'core_hud_defaults_applied_live_elements_copied')):format(count))
    print(('^2[jrs_core]^7 HUD defaults applied live by ^3%s^7 -> ^2%s^7 (%d elements)')
        :format(GetPlayerName(src) or src, LIVE_FILE, count))

    -- Hand the same table back so the admin also has it on the clipboard
    -- (html/hud-export-clipboard.js does the actual copy, client-side only).
    TriggerClientEvent('jrs_core:client:hudExportReady', src, assignment)
end)
end

