-- jrs_barber: purchases domain.
local Runtime = JRSBarber.Server

function Runtime.Fail(reason, extra)
    local out = { ok = false, reason = reason }
    if extra then for k, v in pairs(extra) do out[k] = v end end
    return out
end

Callback.register('jrs_barber:Purchase', function(source, hairIn, overlaysIn, expectedTotal, lookId, wantCreator)
    if not JRSBarberGuard.Throttle(source, 'purchase', 1500) then return Runtime.Fail('busy') end
    if type(hairIn) ~= 'table' or type(overlaysIn) ~= 'table' then return Runtime.Fail('invalid') end
    if Runtime.JsonSize(hairIn) > Runtime.MAX_PAYLOAD_JSON or Runtime.JsonSize(overlaysIn) > Runtime.MAX_PAYLOAD_JSON then return Runtime.Fail('invalid') end
    if not Runtime.DatabaseReady() then return Runtime.Fail('unavailable') end
    if not JRSBarberGuard.Lock(source) then return Runtime.Fail('busy') end

    local ok, result = pcall(function()
        local charid = GetCharIdentifier(source)
        if not charid then return Runtime.Fail('no_character') end

        local creator = wantCreator == true and Runtime.OnboardingStage(charid) == 'barber'
        if not creator then
            if not Runtime.HasIdentityCard(charid) then return Runtime.Fail('no_id') end
            if Runtime.IsBarberFacilityClosedForSource(source) then return Runtime.Fail('closed') end
        end

        local gender, skin = Runtime.ResolveGender(source, charid)
        local oldHair, oldOverlays, exists = Runtime.FreeBaseline(source, charid, gender, skin)
        local newHair = BarberCore.FreeHair(gender, hairIn, oldHair)
        local newOverlays = oldOverlays

        local total, items = 0.0, {}
        -- The very first stored look (migration of a pre-barber character) and
        -- the free creator flow are not charged.
        if exists and not creator then
            total, items = BarberCore.Price(gender, oldHair, newHair, oldOverlays, newOverlays)
        end

        local expected = tonumber(expectedTotal)
        if expected and math.abs(expected - total) > 0.005 then
            return Runtime.Fail('price_changed', { total = total })
        end

        local shopName
        if total > 0 then
            if BarberConfig.RequireShopProximity ~= false then
                local near, unknown = Runtime.NearestShop(source)
                if not near and not unknown then return Runtime.Fail('too_far') end
                shopName = near
            end
            if (tonumber(GetCharMoney(source)) or 0) + 0.001 < total then return Runtime.Fail('no_funds', { total = total }) end
        end

        if BarberCore.Fingerprint(oldHair, oldOverlays) == BarberCore.Fingerprint(newHair, newOverlays) and exists and not creator then
            return { ok = true, total = 0, items = {}, hair = newHair, overlays = newOverlays, unchanged = true }
        end

        if total > 0 and RemoveCurrency(source, total) ~= true then
            return Runtime.Fail('no_funds', { total = total })
        end

        local outfit = '0'

        if not JRSBarberPersist(charid, newHair, newOverlays, outfit) then
            if total > 0 then AddCurrency(source, total) end
            return Runtime.Fail('save_failed')
        end

        if creator then
            pcall(MySQL.prepare.await, [[
                INSERT INTO jrs_appearance_onboarding (charid, stage) VALUES (?, 'complete')
                ON DUPLICATE KEY UPDATE stage = 'complete', updated_at = CURRENT_TIMESTAMP
            ]], { charid })
        end

        if total > 0 or creator then
            JRSBarberAudit(source, charid, creator and 'creator' or 'purchase', total, items, shopName)
        end
        return { ok = true, total = total, items = items, hair = newHair, overlays = newOverlays }
    end)

    JRSBarberGuard.Unlock(source)
    if not ok then
        print(('[jrs_barber] Purchase error: %s'):format(tostring(result)))
        return Runtime.Fail('error')
    end
    return result
end)

-- ---------------------------------------------------------------------------
-- saved looks
-- ---------------------------------------------------------------------------

