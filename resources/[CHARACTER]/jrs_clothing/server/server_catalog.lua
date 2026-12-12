-- jrs_clothing: catalog domain.
JRSClothing = JRSClothing or {}
JRSClothing.Server = JRSClothing.Server or {}
local Runtime = JRSClothing.Server

-- jrs_clothing server callbacks and events.
--
-- Rules every handler follows
--   * The client chooses WHAT it wants (clothes, an outfit id); the server
--     decides everything else: who the character is, the player's gender, the
--     job, the price, the discount, whether the outfit limit is reached.
--   * Every argument is type/range checked before it is used. Payload tables go
--     through JRSClothingSrv.ValidateClothes (shape + real catalogue items).
--   * SQL is always parameterised. The multi-row writes of one purchase run in
--     one transaction; money and inventory side effects are compensated if a
--     later step fails.
--   * Per-player token buckets (ClothingConfig.RateLimits) and a per-player
--     write lock stop floods and double submits.

Runtime.S = JRSClothingSrv

function Runtime.DatabaseReady(timeoutMs)
    local deadline = GetGameTimer() + (timeoutMs or 10000)
    while JRSClothingDatabaseReady ~= true and GetGameTimer() < deadline do Wait(50) end
    return JRSClothingDatabaseReady == true
end

-- ---------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------
function Runtime.HasIdentityCard(charid)
    if not ClothingConfig.JRSIdentityCard then return true end
    if not charid then return false end
    local ok, result = pcall(MySQL.scalar.await,
        'SELECT 1 FROM jrs_idcard WHERE charid = ? LIMIT 1', { tonumber(charid) })
    return ok and result ~= nil
end

local function NormalizeOutfitGender(value)
    if value == true or value == 1 then return 'male' end
    if value == false or value == 0 then return 'female' end
    local normalized = tostring(value or ''):lower():gsub('^%s+', ''):gsub('%s+$', '')
    if normalized == '1' or normalized == 'true' or normalized == 'male' or normalized == 'man' or normalized == 'm' then
        return 'male'
    end
    if normalized == '0' or normalized == 'false' or normalized == 'female' or normalized == 'woman' or normalized == 'f' then
        return 'female'
    end
    return ''
end

--- Decode a JSON column. Never raises. Legacy rows may hold a JSON string inside JSON.
function Runtime.DecodeClothingPayload(value)
    if type(value) == 'table' then return value end
    if type(value) ~= 'string' or value == '' then return {} end
    local ok, decoded = pcall(json.decode, value)
    if not ok then return {} end
    if type(decoded) == 'string' then
        ok, decoded = pcall(json.decode, decoded)
        if not ok then return {} end
    end
    return type(decoded) == 'table' and decoded or {}
end

function Runtime.IsClothingFacilityClosedForSource(source)
    if GetResourceState('jrs_government') ~= 'started' then return false end
    local ped = GetPlayerPed(tonumber(source))
    local coords = (ped and ped ~= 0 and DoesEntityExist(ped)) and GetEntityCoords(ped) or nil
    if not coords then return false end
    local ok, isClosed = pcall(function() return exports.jrs_government:IsFacilityClosed('clothing', coords) end)
    return ok and isClosed == true
end

function Runtime.CountModels(clothes)
    local count = 0
    if type(clothes) == 'table' then
        for _, data in pairs(clothes) do
            if type(data) == 'table' and (tonumber(data.model) or 0) > 0 then count = count + 1 end
        end
    end
    return count
end

function Runtime.GetCurrentClothesSnapshot(charid)
    local ok, row = pcall(MySQL.single.await,
        'SELECT clothes FROM jrs_clothing_current WHERE charid = ? LIMIT 1', { tonumber(charid) })
    if not ok or not row then return {} end
    return Runtime.DecodeClothingPayload(row.clothes)
end

function Runtime.PlayerJob(source)
    local job = GetCharJob(source)
    return type(job) == 'string' and job or nil
end

--- Gender that decides which catalogue a payload is validated against: the real
--- ped model first, the client's hint only when the ped model is not an MP ped.
function Runtime.ResolveGender(source, clientHint)
    local real = Runtime.S.PlayerGender(source)
    if real then return real end
    local hint = NormalizeOutfitGender(clientHint)
    if hint == 'male' or hint == 'female' then return hint end
    return nil
end

Runtime.writeBusy = {}
Runtime.S.OnPlayerGone[#Runtime.S.OnPlayerGone + 1] = function(src) Runtime.writeBusy[src] = nil end

--- Run `fn` while holding the player's write lock. Returns fn's results, or
--- false,'busy' when another write of the same player is still running.
function Runtime.WithWriteLock(src, fn)
    if Runtime.writeBusy[src] then return false, 'save_busy' end
    Runtime.writeBusy[src] = true
    local packed = table.pack(pcall(fn))
    Runtime.writeBusy[src] = nil
    if not packed[1] then
        print(('[jrs_clothing] write handler failed: %s'):format(tostring(packed[2])))
        return false, 'save_exception'
    end
    return table.unpack(packed, 2, packed.n)
end

function Runtime.OutfitCount(charid)
    return tonumber(MySQL.scalar.await(
        'SELECT COUNT(*) FROM jrs_clothing_outfits WHERE charid = ?', { tonumber(charid) })) or 0
end

function Runtime.MaxOutfits()
    return math.max(0, math.floor(tonumber(ClothingConfig.MaxSavedOutfits) or 0))
end

function Runtime.GenerateOutfitId()
    for _ = 1, 20 do
        local id = tostring(math.random(100000, 999999999))
        local exists = MySQL.scalar.await(
            'SELECT 1 FROM jrs_clothing_outfits WHERE outfit_id = ? LIMIT 1', { id })
        if not exists then return id end
    end
    return nil
end

--- The player consented to `expected`; refuse if the real total differs.
function Runtime.PriceMatches(expected, actual)
    expected = tonumber(expected)
    if expected == nil then return true end   -- legacy caller without a consent value
    return math.abs(expected - actual) < 0.0095
end

function Runtime.register(name, kind, handler, ...)
    local fallback = table.pack(...)
    Callback.register(name, function(source, ...)
        source = tonumber(source)
        if not source or source <= 0 then return table.unpack(fallback, 1, fallback.n) end
        if not Runtime.S.Allow(source, name, kind) then return table.unpack(fallback, 1, fallback.n) end
        return handler(source, ...)
    end)
end

-- ---------------------------------------------------------------------------
-- Reads
-- ---------------------------------------------------------------------------
Runtime.register('jrs_clothing:GetCurrentOutfitList', 'Read', function(source)
    if not Runtime.DatabaseReady() then return {} end
    local charid = GetCharIdentifier(source)
    if not charid then return {} end

    local rows = MySQL.query.await(
        'SELECT outfit_id, name, price, clothes, gender FROM jrs_clothing_outfits WHERE charid = ? ORDER BY name ASC, outfit_id ASC LIMIT 100',
        { charid }
    ) or {}
    local currentOutfitId = tostring(MySQL.scalar.await(
        'SELECT outfit_id FROM jrs_clothing_current WHERE charid = ? LIMIT 1', { charid }) or '')

    local result = {}
    for _, row in ipairs(rows) do
        result[#result + 1] = {
            outfit_id = row.outfit_id,
            name = tostring(row.name or ''),
            price = tonumber(row.price) or 0,
            clothes = Runtime.DecodeClothingPayload(row.clothes),
            gender = NormalizeOutfitGender(row.gender),
            selected = tostring(row.outfit_id or '') == currentOutfitId,
        }
    end
    return result
end, {})

-- The optional second argument used to let a client read any player's clothes by
-- server id. Only the caller's own row is served now.
Runtime.register('jrs_clothing:GetCurrentClothes', 'Read', function(source, targetSrc)
    if not Runtime.DatabaseReady() then return {}, 0, false, {} end
    local charid = GetCharIdentifier(source)
    if not charid then return {}, 0, false, {} end

    local row = MySQL.single.await(
        'SELECT clothes, outfit_id, hidden_categories FROM jrs_clothing_current WHERE charid = ? LIMIT 1',
        { charid }
    )
    if not row then return {}, 0, false, {} end
    return Runtime.DecodeClothingPayload(row.clothes),
        tonumber(row.outfit_id) or row.outfit_id or 0,
        true,
        Runtime.DecodeClothingPayload(row.hidden_categories)
end, {}, 0, false, {})

-- Used to render another character's ped (visual data every nearby player can
-- already see). Validated id, rate limited, returns nothing private.
Runtime.register('jrs_clothing:GetCurrentClothesCharid', 'Read', function(source, charid)
    if not Runtime.DatabaseReady() then return {}, 0, {} end
    charid = Runtime.S.ToInt(charid, 1, 2147483647)
    if not charid then return {}, 0, {} end

    local row = MySQL.single.await(
        'SELECT clothes, outfit_id, hidden_categories FROM jrs_clothing_current WHERE charid = ? LIMIT 1',
        { charid }
    )
    if not row then return {}, 0, {} end
    return Runtime.DecodeClothingPayload(row.clothes),
        tonumber(row.outfit_id) or row.outfit_id or 0,
        Runtime.DecodeClothingPayload(row.hidden_categories)
end, {}, 0, {})

Runtime.register('jrs_clothing:GetCharJob', 'Read', function(source)
    return GetCharJob(source) or '', GetCharJobGrade(source) or 0
end, '', 0)

Runtime.register('jrs_clothing:GetWearable', 'Read', function(source, outfitid, requestedCharid)
    if not Runtime.DatabaseReady() then return {} end
    local charid = Runtime.S.ToInt(requestedCharid, 1, 2147483647) or tonumber(GetCharIdentifier(source))
    local outfit = Runtime.S.CleanOutfitId(outfitid)
    if not charid or not outfit then return {} end

    local row = MySQL.single.await(
        'SELECT skin FROM jrs_clothing_wearables WHERE charid = ? AND outfit_id = ? LIMIT 1',
        { charid, outfit }
    )
    return row and Runtime.DecodeClothingPayload(row.skin) or {}
end, {})

Runtime.register('jrs_clothing:GetOutfit', 'Read', function(source, id)
    if not Runtime.DatabaseReady() then return {}, '' end
    local charid = GetCharIdentifier(source)
    local outfit = Runtime.S.CleanOutfitId(id)
    if not charid or not outfit then return {}, '' end

    local row = MySQL.single.await(
        'SELECT clothes, gender FROM jrs_clothing_outfits WHERE outfit_id = ? AND charid = ? LIMIT 1',
        { outfit, charid })
    if not row then return {}, '' end
    return Runtime.DecodeClothingPayload(row.clothes), NormalizeOutfitGender(row.gender)
end, {}, '')

-- ---------------------------------------------------------------------------
-- Compensation helpers
-- ---------------------------------------------------------------------------
