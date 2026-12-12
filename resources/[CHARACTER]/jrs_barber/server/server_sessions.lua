-- jrs_barber: sessions domain.
JRSBarber = JRSBarber or {}
JRSBarber.Server = JRSBarber.Server or {}
local Runtime = JRSBarber.Server

-- jrs_barber server callbacks.
--
-- Trust model: the client is cosmetic only. Every payload is re-cleaned with
-- BarberCore (whitelisted categories, ranges, texture hashes derived from the
-- shared tables), the price is recomputed here from the STORED look, money is
-- verified before and after, and persistence is one SQL transaction with a
-- refund if it fails. Per-player throttles and a purchase lock stop floods and
-- double-spends.

Runtime.MAX_PAYLOAD_JSON = 65536

function Runtime.DatabaseReady()
    return JRSBarberDatabaseWait(10000)
end

function Runtime.HasIdentityCard(charid)
    if not BarberConfig.JRSIdentityCard then return true end
    if not charid then return false end
    local ok, result = pcall(MySQL.scalar.await,
        'SELECT 1 FROM jrs_idcard WHERE charid = ? LIMIT 1', { tonumber(charid) })
    return ok and result ~= nil
end

local function PlayerCoords(source)
    local ped = GetPlayerPed(tonumber(source))
    if not ped or ped == 0 or not DoesEntityExist(ped) then return nil end
    local coords = GetEntityCoords(ped)
    if not coords or (coords.x == 0.0 and coords.y == 0.0 and coords.z == 0.0) then return nil end
    return coords
end

function Runtime.IsBarberFacilityClosedForSource(source)
    if GetResourceState('jrs_government') ~= 'started' then return false end
    local coords = PlayerCoords(source)
    if not coords then return false end
    local ok, isClosed = pcall(function()
        return exports.jrs_government:IsFacilityClosed('barber', coords)
    end)
    return ok and isClosed == true
end

--- Name of the configured shop within ShopProximity of the player, or nil.
--- Unknown coordinates (ped not streamed) are treated as "unknown", not "far".
function Runtime.NearestShop(source)
    local coords = PlayerCoords(source)
    if not coords then return nil, true end
    local limit = tonumber(BarberConfig.ShopProximity) or 40.0
    local bestName, bestDist
    for name, shop in pairs(BarberConfig.Shops or {}) do
        if shop and shop.coords then
            local dist = #(coords - shop.coords)
            if dist <= limit and (not bestDist or dist < bestDist) then bestName, bestDist = name, dist end
        end
    end
    return bestName, false
end

function Runtime.JsonSize(value)
    local ok, encoded = pcall(json.encode, value)
    return ok and #encoded or math.huge
end

--- Active gender of a character ('male' | 'female') plus its decoded skin.
function Runtime.ResolveGender(source, charid)
    local ok, row = pcall(MySQL.single.await,
        'SELECT skinPlayer FROM jrs_characters WHERE charidentifier = ? LIMIT 1', { charid })
    local skin = ok and row and JRSBarberDecode(row.skinPlayer) or {}
    local gender = BarberCore.GenderFromSex(skin.sex)
    if not gender then
        local ped = GetPlayerPed(tonumber(source))
        if ped and ped ~= 0 and DoesEntityExist(ped) then
            gender = GetEntityModel(ped) == GetHashKey('mp_female') and 'female' or 'male'
        end
    end
    return gender or 'male', skin
end

function Runtime.OnboardingStage(charid)
    local ok, stage = pcall(MySQL.scalar.await,
        'SELECT stage FROM jrs_appearance_onboarding WHERE charid = ? LIMIT 1', { charid })
    return ok and stage or nil
end

-- Resolve the same baseline for sessions and purchases, including legacy skin.
function Runtime.FreeBaseline(source, charid, gender, skin)
    local hair, overlays, exists = JRSBarberReadLook(charid)
    if not exists then overlays = BarberCore.ConvertLegacyOverlays(skin) end
    hair = BarberCore.CleanHair(gender, hair)
    if not hair.eyes and type(JRSBarberEyeIndexFromSkin) == 'function' then
        local index = JRSBarberEyeIndexFromSkin(skin, gender == 'female' and 'Female' or 'Male')
        if index > 0 then hair.eyes = { model = index, texture = 0 } end
    end
    return hair, BarberCore.CleanOverlays(overlays), exists
end

-- ---------------------------------------------------------------------------
-- editor session
-- ---------------------------------------------------------------------------

--- One round trip that returns everything the editor needs.
Callback.register('jrs_barber:Session', function(source, wantCreator)
    if not JRSBarberGuard.Throttle(source, 'session', 1200) then return { ok = false, reason = 'busy' } end
    if not Runtime.DatabaseReady() then return { ok = false, reason = 'unavailable' } end
    local charid = GetCharIdentifier(source)
    if not charid then return { ok = false, reason = 'no_character' } end

    local creator = wantCreator == true and Runtime.OnboardingStage(charid) == 'barber'
    if not creator then
        if not Runtime.HasIdentityCard(charid) then return { ok = false, reason = 'no_id' } end
        if Runtime.IsBarberFacilityClosedForSource(source) then return { ok = false, reason = 'closed' } end
    end

    local gender, skin = Runtime.ResolveGender(source, charid)
    local cleanHair, cleanOverlays, exists = Runtime.FreeBaseline(source, charid, gender, skin)

    return {
        ok = true,
        gender = gender,
        creator = creator,
        exists = exists,
        hair = cleanHair,
        overlays = cleanOverlays,
        money = tonumber(GetCharMoney(source)) or 0,
    }
end)

-- ---------------------------------------------------------------------------
-- purchase
-- ---------------------------------------------------------------------------

