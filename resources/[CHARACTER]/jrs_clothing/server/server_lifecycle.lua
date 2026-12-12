-- jrs_clothing server-side logic: onboarding stage, fitting-room routing
-- buckets, current-clothes sync, hidden categories and the public exports.

local S = JRSClothingSrv
local Runtime = JRSClothing.Server

local function waitForDatabaseReady(timeoutMs)
    local deadline = GetGameTimer() + (timeoutMs or 10000)
    while JRSClothingDatabaseReady ~= true and GetGameTimer() < deadline do Wait(50) end
    return JRSClothingDatabaseReady == true
end

local function decodeColumn(value)
    if type(value) == 'table' then return value end
    if type(value) ~= 'string' or value == '' then return {} end
    local ok, decoded = pcall(json.decode, value)
    return (ok and type(decoded) == 'table') and decoded or {}
end

-- ---------------------------------------------------------------------------
-- Onboarding stage
-- ---------------------------------------------------------------------------
local function saveOnboardingStage(source, stage)
    local allowed = { clothing = true, barber = true, complete = true }
    stage = tostring(stage or '')
    if not allowed[stage] then return false end
    local charid = tonumber(GetCharIdentifier(source))
    if not charid then return false end
    if not waitForDatabaseReady(5000) then return false end

    -- The stage unlocks creatorMode (free outfit / free barber save), so a
    -- client must not be able to rewind it. Stages only move forward, and a
    -- character may only enter onboarding while it has no saved appearance.
    local rank = { clothing = 1, barber = 2, complete = 3 }
    local current = MySQL.scalar.await(
        'SELECT stage FROM jrs_appearance_onboarding WHERE charid = ? LIMIT 1', { charid })
    if current then
        if (rank[tostring(current)] or 3) > rank[stage] then return false end
    elseif stage ~= 'complete' then
        local _, hasClothes = pcall(MySQL.scalar.await,
            'SELECT 1 FROM jrs_clothing_outfits WHERE charid = ? LIMIT 1', { charid })
        local _, hasBarber = pcall(MySQL.scalar.await,
            'SELECT 1 FROM jrs_barber WHERE charid = ? LIMIT 1', { charid })
        if hasClothes or hasBarber then stage = 'complete' end
    end

    MySQL.prepare.await([[
        INSERT INTO jrs_appearance_onboarding (charid, stage)
        VALUES (?, ?)
        ON DUPLICATE KEY UPDATE stage = VALUES(stage), updated_at = CURRENT_TIMESTAMP
    ]], { charid, stage })
    return true
end

RegisterNetEvent('jrs_clothing:onboardingStage', function(stage)
    local src = tonumber(source)
    if not src or not S.Allow(src, 'onboardingStage', 'Event') then return end
    saveOnboardingStage(src, stage)
end)

-- Compatibility event used by older character resources. jrs_clothing owns the
-- legacy event so jrs_barber does not register a duplicate handler.
RegisterNetEvent('jrs_appearance:onboardingStage', function(stage)
    local src = tonumber(source)
    if not src or not S.Allow(src, 'onboardingStage', 'Event') then return end
    saveOnboardingStage(src, stage)
end)

-- ---------------------------------------------------------------------------
-- Fitting-room instancing
-- ---------------------------------------------------------------------------
-- A shopper gets a private routing bucket. Buckets are unique, remembered per
-- server id, and always released on leave / drop / join / resource stop.
local ShopBuckets = {}
local UsedBuckets = {}
local OriginBuckets = {}
local MAX_ROOM_MS = 30 * 60 * 1000   -- hard ceiling for one visit

local function ReleaseShopBucket(src)
    src = tonumber(src)
    if not src then return end
    local bucket = ShopBuckets[src]
    if not bucket then return end
    UsedBuckets[bucket] = nil
    ShopBuckets[src] = nil
    local origin = tonumber(OriginBuckets[src]) or 0
    OriginBuckets[src] = nil
    if GetPlayerName(src) then pcall(SetPlayerRoutingBucket, src, origin) end
end

S.OnPlayerGone[#S.OnPlayerGone + 1] = ReleaseShopBucket

RegisterNetEvent('jrs_clothing:enterInstance', function()
    local src = tonumber(source)
    if not src or src <= 0 or not S.Allow(src, 'enterInstance', 'Event') then return end
    if ShopBuckets[src] then return end

    -- Range comes from ClothingServerConfig.ShopBucketRange (server_config.lua);
    -- default 90000-99999 overlaps no other resource's bucket range.
    local range = type(ClothingServerConfig) == 'table' and ClothingServerConfig.ShopBucketRange or nil
    local lo = math.floor(tonumber(range and range.min) or 90000)
    local hi = math.floor(tonumber(range and range.max) or 99999)
    if hi < lo then lo, hi = 90000, 99999 end
    local bucket
    for _ = 1, 50 do
        local candidate = math.random(lo, hi)
        if not UsedBuckets[candidate] then bucket = candidate break end
    end
    if not bucket then return end

    OriginBuckets[src] = tonumber(GetPlayerRoutingBucket(src)) or 0
    UsedBuckets[bucket] = src
    ShopBuckets[src] = bucket
    SetPlayerRoutingBucket(src, bucket)

    -- The menu freezes the ped, so a real shopper never walks away while in the
    -- private bucket. A client that fires this event on its own to roam the map
    -- invisible gets pulled back to the shared world as soon as it moves off.
    local ped = GetPlayerPed(src)
    local origin = (ped and ped ~= 0) and GetEntityCoords(ped) or nil
    if not origin then ReleaseShopBucket(src) return end
    CreateThread(function()
        local deadline = GetGameTimer() + MAX_ROOM_MS
        while ShopBuckets[src] == bucket and GetGameTimer() < deadline do
            Wait(2000)
            if ShopBuckets[src] ~= bucket then return end
            local p = GetPlayerPed(src)
            if not p or p == 0 or not DoesEntityExist(p) then ReleaseShopBucket(src) return end
            if #(GetEntityCoords(p) - origin) > 10.0 then
                ReleaseShopBucket(src)
                return
            end
        end
        if ShopBuckets[src] == bucket then ReleaseShopBucket(src) end
    end)
end)

RegisterNetEvent('jrs_clothing:leaveInstance', function()
    local src = tonumber(source)
    if not src or src <= 0 then return end
    ReleaseShopBucket(src)
end)

AddEventHandler('playerJoining', function()
    local src = tonumber(source)
    if not src then return end
    local bucket = ShopBuckets[src]
    if bucket then UsedBuckets[bucket] = nil end
    ShopBuckets[src], OriginBuckets[src] = nil, nil
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    for src in pairs(ShopBuckets) do
        pcall(SetPlayerRoutingBucket, src, tonumber(OriginBuckets[src]) or 0)
    end
    ShopBuckets, UsedBuckets, OriginBuckets = {}, {}, {}
end)

-- ---------------------------------------------------------------------------
-- Current clothes sync (called by the client after every whole-outfit apply)
-- ---------------------------------------------------------------------------
-- The old compPlayer column is retired at most once per character every five
-- minutes instead of on every sync.
local legacyRetired = {}

local function retireLegacyAppearance(charid)
    local now = GetGameTimer()
    if legacyRetired[charid] and now - legacyRetired[charid] < 300000 then return end
    legacyRetired[charid] = now
    MySQL.query.await([[
        INSERT IGNORE INTO jrs_appearance_legacy_backup (charid, compPlayer, skinPlayer)
        SELECT charidentifier, compPlayer, skinPlayer FROM jrs_characters WHERE charidentifier = ?
    ]], { charid })
    MySQL.update.await('UPDATE jrs_characters SET compPlayer = ? WHERE charidentifier = ?', { '{}', charid })
    pcall(function() exports.jrs_core:RefreshAppearanceCache(charid) end)
end

RegisterNetEvent('jrs_clothes:updateclothes', function(ClothesCache, outfitid)
    local src = tonumber(source)
    if not src or src <= 0 or type(ClothesCache) ~= 'table' or not S.Allow(src, 'updateclothes', 'Sync') then return end
    local charid = tonumber(GetCharIdentifier(src))
    if not charid then return end

    -- Shape + catalogue check (no law filter: uniforms must persist). Unknown
    -- or out-of-range items are dropped instead of being stored.
    local clean, dropped = S.ValidateClothes(ClothesCache, S.PlayerGender(src))
    if not clean then return end
    if dropped > 0 then S.Audit(src, charid, 'invalid_pieces', 0, nil, { dropped = dropped, where = 'sync' }) end
    local outfitKey = S.CleanOutfitId(outfitid) or '0'
    local baseline = Runtime.GetCurrentClothesSnapshot(charid)
    if outfitKey ~= '0' then
        local owned = MySQL.single.await(
            'SELECT clothes FROM jrs_clothing_outfits WHERE outfit_id = ? AND charid = ? LIMIT 1',
            { outfitKey, charid })
        if owned then baseline = Runtime.DecodeClothingPayload(owned.clothes) end
    end
    baseline = S.ValidateClothes(baseline or {}, S.PlayerGender(src))
    clean = JRSClothingFree.Selection(S.PlayerGender(src), clean, baseline)
    local okEncode, clothesJson = pcall(json.encode, clean)
    if not okEncode or type(clothesJson) ~= 'string' or #clothesJson > 262144 then return end

    CreateThread(function()
        if not waitForDatabaseReady(10000) then return end
        if JRSClothingSrv.SetCurrent(charid, clothesJson, outfitKey) ~= true then return end
        local ok, err = pcall(retireLegacyAppearance, charid)
        if not ok then print(('[jrs_clothing] legacy appearance retire failed: %s'):format(tostring(err))) end
    end)
end)

RegisterNetEvent('jrs_clothing:saveHiddenCategories', function(hiddenCategories)
    local src = tonumber(source)
    local charid = src and tonumber(GetCharIdentifier(src)) or nil
    if not charid or type(hiddenCategories) ~= 'table' or not S.Allow(src, 'hidden', 'Event') then return end

    local known = {}
    for _, gender in ipairs({ 'male', 'female' }) do
        for category in pairs(ClothingAssets and ClothingAssets[gender] or {}) do known[category] = true end
    end

    local clean, count = {}, 0
    for category, hidden in pairs(hiddenCategories) do
        local catName = tostring(category or '')
        if hidden == true and known[catName] then
            clean[catName] = true
            count = count + 1
            if count >= 128 then break end
        end
    end

    CreateThread(function()
        if not waitForDatabaseReady(10000) then return end
        MySQL.update.await(
            'UPDATE jrs_clothing_current SET hidden_categories = ? WHERE charid = ?',
            { json.encode(clean), charid })
    end)
end)

-- ---------------------------------------------------------------------------
-- Exports used by jrs_core (server) - signatures unchanged
-- ---------------------------------------------------------------------------
exports('GetCharacterClothes', function(charid)
    charid = S.ToInt(charid, 1, 2147483647)
    if not charid or not waitForDatabaseReady(10000) then return nil end
    local row = MySQL.single.await(
        'SELECT clothes, outfit_id, hidden_categories FROM jrs_clothing_current WHERE charid = ? LIMIT 1',
        { charid })
    if not row then return nil end
    return decodeColumn(row.clothes), row.outfit_id, decodeColumn(row.hidden_categories)
end)

-- Every caller in the core passes 0 for the outfit id because it only wants to
-- change the clothes. When no usable id is given the character keeps the one it
-- already had, so the wardrobe still marks its real outfit as worn.
exports('SetCharacterClothes', function(charid, clothes, outfitid)
    charid = S.ToInt(charid, 1, 2147483647)
    if not charid or type(clothes) ~= 'table' or not waitForDatabaseReady(10000) then return false end

    local okEncode, encoded = pcall(json.encode, clothes)
    if not okEncode or type(encoded) ~= 'string' or #encoded > 262144 then return false end

    local requestedId = tostring(outfitid or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if requestedId == '' or requestedId == '0' or not S.CleanOutfitId(requestedId) then
        local existingId = MySQL.scalar.await(
            'SELECT outfit_id FROM jrs_clothing_current WHERE charid = ? LIMIT 1', { charid })
        requestedId = tostring(existingId or '0')
    end

    if S.SetCurrent(charid, encoded, requestedId) ~= true then return false end
    local ok, err = pcall(function()
        MySQL.query.await([[
            INSERT IGNORE INTO jrs_appearance_legacy_backup (charid, compPlayer, skinPlayer)
            SELECT charidentifier, compPlayer, skinPlayer FROM jrs_characters WHERE charidentifier = ?
        ]], { charid })
        MySQL.update.await('UPDATE jrs_characters SET compPlayer = ? WHERE charidentifier = ?', { '{}', charid })
        pcall(function() exports.jrs_core:RefreshAppearanceCache(charid) end)
    end)
    if not ok then print(('[jrs_clothing] SetCharacterClothes legacy retire failed: %s'):format(tostring(err))) end
    return true
end)

-- Local (server-side) compatibility event for resources that use the legacy
-- event API. AddEventHandler only: a client cannot trigger it.
AddEventHandler('jrs_clothes:retrieveClothes', function(charid, callback)
    if type(callback) ~= 'function' then return end
    charid = S.ToInt(charid, 1, 2147483647)
    if not charid then callback(false) return end

    CreateThread(function()
        if not waitForDatabaseReady(10000) then callback(false) return end
        local row = MySQL.single.await(
            'SELECT clothes, outfit_id, hidden_categories FROM jrs_clothing_current WHERE charid = ? LIMIT 1',
            { charid })
        callback(row or false)
    end)
end)
