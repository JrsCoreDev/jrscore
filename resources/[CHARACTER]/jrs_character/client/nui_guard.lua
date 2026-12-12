-- jrs_character NUI guard.
--
-- Every NUI callback in this resource is routed through the wrapper below:
--   1. the payload is normalised to a table and bounded (depth, node count,
--      string length) before any handler sees it;
--   2. the payload is checked against a per-callback schema (type, range,
--      string length, whitelisted values). A violation answers the page with
--      { ok = false, reason = 'invalid_payload', field = <name> } and the
--      handler is NOT run, so nothing malformed reaches game natives or the
--      server;
--   3. handlers run inside pcall (yield-safe on lua54) and the page is answered
--      exactly once, even when the handler errors, answers twice or never
--      answers (a 45 s safety net answers with reason = 'timeout');
--   4. a small set of state-changing callbacks is single-flight, so a double
--      click cannot start the same multi-second transition twice;
--   5. a global flood guard drops absurd call rates.
--
-- Shared diagnostics helpers (JRSCfg / JRSDiag) are defined here because this
-- file loads before client.lua.

-- ---------------------------------------------------------------------------
-- Optional configuration: Config.Hardening = { Debug = false, ... }.
-- Every value has a default so a missing table changes nothing.
-- ---------------------------------------------------------------------------
function JRSCfg(key, default)
    local cfg = type(Config) == 'table' and Config.Hardening or nil
    if type(cfg) == 'table' and cfg[key] ~= nil then return cfg[key] end
    return default
end

function JRSDebugEnabled()
    return JRSCfg('Debug', false) == true
end

-- Structured diagnostics: one line, key=value pairs, only when the debug flag
-- is on. Never prints player data, only state names and numbers.
function JRSDiag(tag, fields)
    if not JRSDebugEnabled() then return end
    local parts = {}
    if type(fields) == 'table' then
        local keys = {}
        for k in pairs(fields) do keys[#keys + 1] = tostring(k) end
        table.sort(keys)
        for _, k in ipairs(keys) do
            parts[#parts + 1] = ('%s=%s'):format(k, tostring(fields[k]))
        end
    end
    print(('^5[jrs_character][diag]^7 t=%d %s %s'):format(GetGameTimer(), tostring(tag), table.concat(parts, ' ')))
end

-- Creation pipeline trace (F8): one line per hop, only with Config.Debug or
-- Config.Hardening.Debug. Shared by every client file of this resource.
function JRSCreateHop(step, ...)
    if not JRSDebugEnabled() and not (type(Config) == 'table' and Config.Debug == true) then return end
    local parts = {}
    for i = 1, select('#', ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    print(('^5[jrs_character][create-hop]^7 t=%d %s %s'):format(GetGameTimer(), tostring(step), table.concat(parts, ' ')))
end

-- Server-only events must not be triggered by another client script. Net events
-- from the server have no invoking resource; a local TriggerEvent from this
-- resource itself is allowed (some flows use it as a fallback).
function JRSIsTrustedEventOrigin()
    -- Escape hatch: Config.Hardening.EventOriginCheck = false turns the check off.
    if JRSCfg('EventOriginCheck', true) ~= true then return true end
    local invoking = GetInvokingResource()
    return invoking == nil or invoking == GetCurrentResourceName()
end

-- ---------------------------------------------------------------------------
-- Payload bounds
-- ---------------------------------------------------------------------------
local MAX_STRING = 16384
local MAX_NODES = 5000
local MAX_DEPTH = 8

local function boundedPayload(value, depth, budget)
    local t = type(value)
    if t == 'string' then
        return #value <= MAX_STRING
    elseif t == 'number' then
        return value == value and value ~= math.huge and value ~= -math.huge
    elseif t == 'boolean' or t == 'nil' then
        return true
    elseif t == 'table' then
        if depth > MAX_DEPTH then return false end
        for k, v in pairs(value) do
            budget.n = budget.n + 1
            if budget.n > MAX_NODES then return false end
            local kt = type(k)
            if kt ~= 'string' and kt ~= 'number' then return false end
            if kt == 'string' and #k > 128 then return false end
            if not boundedPayload(v, depth + 1, budget) then return false end
        end
        return true
    end
    return false
end

-- ---------------------------------------------------------------------------
-- Schemas. Fields are optional unless req = true. Unknown fields are left
-- alone (they already passed the bounds check above).
--   t: 'n' number or numeric string, 's' string, 'b' boolean,
--      'bs' boolean or "true"/"false", 'ns' number or string
-- ---------------------------------------------------------------------------
local function N(min, max, req) return { t = 'n', min = min, max = max, req = req } end
local function S(len, enum, req) return { t = 's', len = len, enum = enum, req = req } end
local B = { t = 'b' }
local BS = { t = 'bs' }
local function NS(len) return { t = 'ns', len = len } end

local BIG = 1000000

local identity = {
    CharacterName = S(400), CharacterSurname = S(400), CharacterTitle = S(400),
    CharacterOccupation = S(800), CharacterLore = S(16000),
    CharacterBirthDate = S(32), CharacterBirthDay = NS(16),
    CharacterBirthMonth = NS(16), CharacterBirthYear = NS(16),
    CharacterIsAPed = BS, CharacterSex = NS(16),
}

local spawnPick = {
    SpawnLocationId = N(0, 1000), SpawnLocationKey = S(64), SpawnLocationName = S(128),
}

local SCHEMAS = {
    -- The page builds some ids from config data, so id/name fields accept a
    -- number or a string (NS); a strict string type rejected legitimate clicks.
    showEditorMenu = { pinId = NS(64), pinName = NS(256), elemId = NS(64), subElemName = NS(256) },
    creatorViewControl = { action = NS(32), target = NS(32), delta = N(-BIG, BIG) },
    -- Controls via UI only: hold rotation / eased zoom / camera move / pose (see CREATION_FLOW.md).
    creatorRotateStart = { dir = N(-1, 1, true), speed = N(0.1, 4.0) },
    creatorRotateStop = {},
    creatorZoom = { step = N(-3, 3, true) },
    creatorCameraMove = { dx = N(-1, 1), dy = N(-1, 1) },
    creatorGetPoses = {},
    creatorSetPose = { pose = S(32, nil, true) },
    cameraChange = { cameraName = S(16, { Z = true, R = true }), value = N(-BIG, BIG) },
    sliderCharChange = { value = N(-BIG, BIG), ElementID = NS(64) },
    NextChar = identity,
    CharValues = identity,
    spawnPreview = spawnPick,
    spawnCharacter = spawnPick,
    sexStatusChanged = { currentSex = S(8, { Male = true, Female = true }, true) },
    pedValue = { id = NS(64), item = NS(16) },
    PedTrueFalse = { userPed = BS },
    globalAppearance = { item = N(-BIG, BIG), elem = NS(64) },
    SkinColourValue = { item = N(0, 1000) },
    EyeColourValue = { item = N(0, 1000), skipCameraFocus = B },
    CancelAppearanceEditor = { secondChanceMode = B },
    -- Names are display text: bound the length at 256 instead of rejecting the
    -- click of a character with a long name (the handler ignores pinName anyway).
    selectedChar = { pinId = N(0, 1000), pinName = NS(256), panelSide = NS(16) },
    focusOutfitCategory = { category = NS(64), group = NS(64), mode = NS(32) },
    itemValue = { item = N(-BIG, BIG), category = NS(64), clothingMode = NS(16) },
    resetOutfitItem = { category = NS(64), mode = NS(32) },
    varValue = { item = N(-BIG, BIG), category = NS(64), advancedValue = NS(32), itemValue = N(-BIG, BIG) },
    tintValue = { value = N(-BIG, BIG), tintId = N(0, 64), category = NS(64) },
    selectLanguage = { language = S(16) },
    creatorToggleClothes = { show = B },
    creatorSetHair = { index = N(0, 5000) },
    creatorSetBeard = { index = N(0, 5000) },
    creatorSetMustache = { index = N(0, 5000) },
    creatorSetHairTint = { tint = N(0, 255) },
    characterPresentationReady ={ mode = S(32), token = N(0, 2147483647) },
    loadingScreenProxyPointer = { x = N(-10, 10), y = N(-10, 10), action = S(16), button = N(0, 10) },
}

-- Callbacks that start a long, state-changing transition. A second call while
-- the first is still unanswered gets { ok = false, reason = 'busy' }.
local SINGLE_FLIGHT = {
    NextChar = true, ContinueCreator = true, CreateChar = true,
    BackToAppearanceFromSpawn = true, EditChart = true, cancelCharEditor = true,
    backToOutfitList = true, CancelAppearanceEditor = true,
    DeleteSelectedChar = true, createNewChar = true, PlaySelectedChar = true,
}

local function validateField(spec, v)
    local t = spec.t
    if t == 'n' then
        v = tonumber(v)
        if v == nil or v ~= v or v == math.huge or v == -math.huge then return false end
        if spec.min and v < spec.min then return false end
        if spec.max and v > spec.max then return false end
        return true
    elseif t == 's' then
        if type(v) ~= 'string' then return false end
        if spec.len and #v > spec.len then return false end
        if spec.enum and not spec.enum[v] then return false end
        return true
    elseif t == 'b' then
        return type(v) == 'boolean'
    elseif t == 'bs' then
        return type(v) == 'boolean' or v == 'true' or v == 'false'
    elseif t == 'ns' then
        if type(v) == 'number' then return v == v and v ~= math.huge and v ~= -math.huge end
        return type(v) == 'string' and #v <= (spec.len or 64)
    end
    return true
end

local function validatePayload(name, data)
    local schema = SCHEMAS[name]
    if not schema then return true end
    for field, spec in pairs(schema) do
        local v = data[field]
        if v == nil then
            if spec.req then return false, field end
        elseif not validateField(spec, v) then
            return false, field
        end
    end
    return true
end

-- ---------------------------------------------------------------------------
-- Wrapper
-- ---------------------------------------------------------------------------
local rawRegisterNUICallback = RegisterNUICallback
local inFlight = {}
local floodWindowStart, floodCount = 0, 0
local FLOOD_LIMIT = 600 -- calls per second across all callbacks
local ANSWER_TIMEOUT_MS = 45000

-- Registry of the raw handlers so Lua can reuse a creator callback (e.g. the
-- initial random look re-uses SkinColourValue) without posting through NUI.
JRSNuiHandlers = JRSNuiHandlers or {}

RegisterNUICallback = function(name, handler)
    if type(handler) ~= 'function' and type(handler) ~= 'table' then
        return rawRegisterNUICallback(name, handler)
    end
    JRSNuiHandlers[name] = handler

    return rawRegisterNUICallback(name, function(data, cb)
        local answered = false
        local singleFlight = SINGLE_FLIGHT[name] == true

        local function reply(...)
            if answered then return end
            answered = true
            if singleFlight then inFlight[name] = nil end
            if type(cb) == 'function' then cb(...) end
        end

        -- Flood guard.
        local now = GetGameTimer()
        if now - floodWindowStart >= 1000 then
            floodWindowStart, floodCount = now, 0
        end
        floodCount = floodCount + 1
        if floodCount > FLOOD_LIMIT then
            JRSDiag('nui.flood', { cb = name })
            return reply({ ok = false, reason = 'rate_limited' })
        end

        -- Normalise and bound the payload.
        if type(data) ~= 'table' then data = {} end
        if not boundedPayload(data, 1, { n = 0 }) then
            JRSDiag('nui.rejected', { cb = name, reason = 'oversize' })
            return reply({ ok = false, reason = 'invalid_payload' })
        end

        local valid, field = validatePayload(name, data)
        if not valid then
            JRSDiag('nui.rejected', { cb = name, field = field })
            return reply({ ok = false, reason = 'invalid_payload', field = field })
        end

        if singleFlight then
            if inFlight[name] and now - inFlight[name] < ANSWER_TIMEOUT_MS then
                JRSDiag('nui.busy', { cb = name })
                return reply({ ok = false, reason = 'busy' })
            end
            inFlight[name] = now
        end

        -- Safety net: the page must always get an answer.
        SetTimeout(ANSWER_TIMEOUT_MS, function()
            if not answered then
                JRSDiag('nui.timeout', { cb = name })
                reply({ ok = false, reason = 'timeout' })
            end
        end)

        local ok, err = pcall(handler, data, reply)
        if not ok then
            print(('^1[jrs_character] NUI callback "%s" failed: %s^7'):format(tostring(name), tostring(err)))
            reply({ ok = false, reason = 'error' })
        end
    end)
end
