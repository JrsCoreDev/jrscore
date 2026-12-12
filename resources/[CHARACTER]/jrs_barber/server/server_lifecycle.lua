-- jrs_barber server-side events and exports.

local ONBOARDING_RANK = { clothing = 1, barber = 2, complete = 3 }

local function saveOnboardingStage(source, stage)
    stage = tostring(stage or '')
    if not ONBOARDING_RANK[stage] then return false end
    local charid = tonumber(GetCharIdentifier(source))
    if not charid then return false end
    if not JRSBarberDatabaseWait(5000) then return false end

    -- The stage unlocks the free creator flow, so a client must not be able to
    -- rewind it. Stages only move forward, and a character may only enter
    -- onboarding while it has no saved appearance.
    local current = MySQL.scalar.await(
        'SELECT stage FROM jrs_appearance_onboarding WHERE charid = ? LIMIT 1', { charid })
    if current then
        if (ONBOARDING_RANK[tostring(current)] or 3) > ONBOARDING_RANK[stage] then return false end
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

RegisterNetEvent('jrs_barber:onboardingStage', function(stage)
    local src = source
    if type(stage) ~= 'string' or #stage > 16 then return end
    if not JRSBarberGuard.Throttle(src, 'onboarding', 500) then return end
    saveOnboardingStage(src, stage)
end)

-- jrs_barber:updatehairstyle is the raw persistence event the client fires for
-- the one-time migration of a character that has no stored look yet
-- (loadbarberoverlay / captureCurrent). It can NEVER be used to buy anything:
-- once a look exists, a write is accepted only when it costs nothing under the
-- server price rules (dye changes, removals, no-ops).
RegisterNetEvent('jrs_barber:updatehairstyle', function(hairIn, overlaysIn, outfitId)
    local src = source
    if type(hairIn) ~= 'table' or type(overlaysIn) ~= 'table' then return end
    if not JRSBarberGuard.Throttle(src, 'update', 1000) then return end

    CreateThread(function()
        if not JRSBarberDatabaseWait(10000) then return end
        local charid = tonumber(GetCharIdentifier(src))
        if not charid then return end
        if not JRSBarberGuard.Lock(src) then return end

        local ok, err = pcall(function()
            local skinRow = MySQL.single.await(
                'SELECT skinPlayer FROM jrs_characters WHERE charidentifier = ? LIMIT 1', { charid })
            local skin = skinRow and JRSBarberDecode(skinRow.skinPlayer) or {}
            local gender = BarberCore.GenderFromSex(skin.sex)
            if not gender then
                local ped = GetPlayerPed(src)
                gender = (ped and ped ~= 0 and GetEntityModel(ped) == GetHashKey('mp_female')) and 'female' or 'male'
            end

            local oldHair, oldOverlays, exists = JRSBarber.Server.FreeBaseline(src, charid, gender, skin)
            local newHair = BarberCore.FreeHair(gender, hairIn, oldHair)
            local newOverlays = oldOverlays

            if exists then
                if BarberCore.Fingerprint(oldHair, oldOverlays) == BarberCore.Fingerprint(newHair, newOverlays) then
                    return
                end
                local due = BarberCore.Price(gender, oldHair, newHair, oldOverlays, newOverlays)
                if due > 0 then return end
            end
            JRSBarberPersist(charid, newHair, newOverlays, 0)
        end)
        JRSBarberGuard.Unlock(src)
        if not ok then print(('[jrs_barber] updatehairstyle error: %s'):format(tostring(err))) end
    end)
end)

exports('GetCharacterBarber', function(charid)
    charid = tonumber(charid)
    if not charid or not JRSBarberDatabaseWait(10000) then return nil end
    local ok, row = pcall(MySQL.single.await,
        'SELECT hairstyle, overlays, permanentoverlay, outfit_id FROM jrs_barber WHERE charid = ? LIMIT 1',
        { charid })
    if not ok or not row then return nil end
    return {
        hairstyle = JRSBarberDecode(row.hairstyle),
        overlays = JRSBarberDecode(row.overlays),
        permanentoverlay = JRSBarberDecode(row.permanentoverlay),
        outfit_id = row.outfit_id
    }
end)

-- Trusted server-to-server export (jrs_core appearance save). Bounded and
-- type-checked, but not price-gated: the caller is another server resource.
exports('SetCharacterBarber', function(charid, hairstyle, overlays, permanentoverlay, outfitid)
    charid = tonumber(charid)
    if not charid or type(hairstyle) ~= 'table' or not JRSBarberDatabaseWait(10000) then return false end
    overlays = type(overlays) == 'table' and overlays or {}
    permanentoverlay = type(permanentoverlay) == 'table' and permanentoverlay or {}

    local hairJson, overlayJson, permJson =
        json.encode(hairstyle), json.encode(overlays), json.encode(permanentoverlay)
    if #hairJson > 262144 or #overlayJson > 262144 or #permJson > 262144 then return false end

    local ok, result = pcall(MySQL.prepare.await, [[
        INSERT INTO jrs_barber (charid, hairstyle, overlays, permanentoverlay, outfit_id)
        VALUES (?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE hairstyle = VALUES(hairstyle), overlays = VALUES(overlays),
            permanentoverlay = VALUES(permanentoverlay), outfit_id = VALUES(outfit_id)
    ]], { charid, hairJson, overlayJson, permJson, tostring(outfitid or 0):sub(1, 50) })
    if ok and result ~= nil then
        pcall(function() exports.jrs_core:RefreshAppearanceCache(charid) end)
        return true
    end
    return false
end)
