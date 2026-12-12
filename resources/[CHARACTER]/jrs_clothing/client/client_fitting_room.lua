-- jrs_clothing: fitting room domain.
local Runtime = JRSClothing.Client

Runtime.ClothingRoomState = {
    active = false,
    transition = false,
    shopName = nil,
    originalCoords = nil,
    originalHeading = nil,
}

Runtime.ClothingRoomResourceStopping = false

local function waitForScreenFade(fadedOut, timeout)
    local started = GetGameTimer()
    while GetGameTimer() - started < (timeout or 2000) do
        if fadedOut and IsScreenFadedOut() then
            return
        end
        if not fadedOut and IsScreenFadedIn() then
            return
        end
        Wait(0)
    end
end

local function isValentineShop(shopName, shop)
    local name = string.lower(tostring(shopName or ""))
    if string.find(name, "valentine") then
        return true
    end
    if type(shop) == "table" then
        if shop.isValentine == true then
            return true
        end
        local shopCoords = shop.shopCoords or (type(shop) == "vector3" and shop)
        if shopCoords then
            local dist = #(vector3(shopCoords.x, shopCoords.y, shopCoords.z) - vector3(-328.16, 774.82, 117.64))
            if dist < 25.0 then
                return true
            end
        end
    end
    return false
end

-- Read by the F1/F2/F3 hotkey guard in menubuilder.lua (ClothingRoomState is local).
function IsClothingRoomBusy()
    return Runtime.ClothingRoomState.active == true or Runtime.ClothingRoomState.transition == true
end

local function resolveClothingFittingRoom(shopName, shop)
    -- Support both resolveClothingFittingRoom(shopName, shop) and resolveClothingFittingRoom(shop)
    if type(shopName) == "table" and shop == nil then
        shop = shopName
        shopName = nil
    end

    if type(shop) ~= "table" then
        if type(shopName) == "string" and ClothingConfig.Shops then
            shop = ClothingConfig.Shops[shopName]
        end
    end

    if type(shop) ~= "table" then
        return nil
    end

    if shop.teleport == false then
        return nil
    end

    local teleportOnlyValentine = ClothingConfig.TeleportOnlyValentine
    if teleportOnlyValentine == nil then teleportOnlyValentine = true end

    -- When teleportOnlyValentine is active: only Valentine teleports to a fitting room.
    -- All other shops customize in-place right where the player is standing.
    if teleportOnlyValentine and not isValentineShop(shopName, shop) and shop.teleport ~= true then
        return nil
    end

    local destination = shop.fittingRoom or ClothingConfig.ValentineFittingRoom or ClothingConfig.DefaultFittingRoom
    if not destination and isValentineShop(shopName, shop) then
        destination = vector4(-329.31, 775.11, 120.63, 294.79)
    end

    return destination
end

local function teleportClothingPlayer(destination)
    if not destination then
        return false
    end

    local ped = PlayerPedId()
    ClearPedTasksImmediately(ped)

    -- During onResourceStop nothing after a Wait() ever resumes: freezing here
    -- and then waiting for collision left the player frozen until relog.
    if Runtime.ClothingRoomResourceStopping then
        FreezeEntityPosition(ped, false)
        SetEntityCoords(ped, destination.x, destination.y, destination.z, false, false, false, false)
        if destination.w then SetEntityHeading(ped, destination.w) end
        return true
    end

    FreezeEntityPosition(ped, true)

    local x, y, z = destination.x, destination.y, destination.z
    SetEntityCoords(ped, x, y, z, false, false, false, false)
    if destination.w then
        SetEntityHeading(ped, destination.w)
    end

    -- Stay frozen until the floor under the target really exists. The old loop
    -- only checked HasCollisionLoadedAroundEntity once per frame and unfroze
    -- after 3s regardless, so on a slow stream (or right after the routing
    -- bucket switch) the ped was released over missing collision and dropped
    -- through the floor.
    local groundZ
    local started = GetGameTimer()
    while GetGameTimer() - started < 6000 do
        RequestCollisionAtCoord(x, y, z)
        local collisionReady = HasCollisionLoadedAroundEntity(ped)
        if collisionReady then
            local found, gz = GetGroundZFor_3dCoord(x, y, z + 1.0, false)
            if found and gz and gz ~= 0.0 and gz <= z + 1.0 and gz >= z - 4.0 then
                groundZ = gz
                break
            end
            -- Collision is in but nothing within reach below: stop waiting.
            if GetGameTimer() - started > 2500 then break end
        end
        Wait(0)
    end

    -- A target at or below the floor (bad config / saved coords) would leave
    -- the legs inside it; lift to standing height above the floor found.
    if groundZ and z < groundZ + 0.3 then
        z = groundZ + 1.0
        SetEntityCoords(ped, x, y, z, false, false, false, false)
        if destination.w then SetEntityHeading(ped, destination.w) end
    end

    FreezeEntityPosition(ped, false)
    Runtime.ReassertPlayerScale(ped)

    -- Let the ped drop onto the real floor before the menu builds its camera.
    -- Rhodes' fitting room target sits above the floor, so the camera was built
    -- at the pre-drop height and ended up above the head staring at the ceiling.
    local lastZ = GetEntityCoords(ped).z
    local stableFrames = 0
    local settleUntil = GetGameTimer() + 1500
    while GetGameTimer() < settleUntil and stableFrames < 8 do
        Wait(0)
        local nowZ = GetEntityCoords(ped).z
        if math.abs(nowZ - lastZ) < 0.005 then
            stableFrames = stableFrames + 1
        else
            stableFrames = 0
        end
        lastZ = nowZ
    end

    -- Safety net for the first seconds after release: nothing in a tailor can
    -- legitimately drop the player 3m. If it happens the floor was not really
    -- there yet - put them back, hold them briefly, and let collision catch up.
    Citizen.CreateThread(function()
        local watchUntil = GetGameTimer() + 4000
        local rescues = 0
        while GetGameTimer() < watchUntil and rescues < 3 do
            Wait(100)
            if PlayerPedId() ~= ped or not DoesEntityExist(ped) or IsEntityDead(ped) then return end
            local now = GetEntityCoords(ped)
            if #(vector2(now.x, now.y) - vector2(x, y)) > 15.0 then return end -- moved on normally
            if now.z < z - 3.0 then
                rescues = rescues + 1
                FreezeEntityPosition(ped, true)
                SetEntityCoords(ped, x, y, z, false, false, false, false)
                local holdUntil = GetGameTimer() + 1500
                while GetGameTimer() < holdUntil and not HasCollisionLoadedAroundEntity(ped) do
                    RequestCollisionAtCoord(x, y, z)
                    Wait(0)
                end
                Wait(250)
                -- The tailor menu keeps the ped frozen while it is open (it has
                -- NUI focus); only release when the player is back in the world.
                -- IsNuiFocused() is global, so any other resource's focus (chat,
                -- HUD) used to leave the player frozen after leaving the tailor.
                if CreatorLight ~= true then
                    FreezeEntityPosition(ped, false)
                end
                watchUntil = GetGameTimer() + 2000
            end
        end
    end)
    return true
end

function OpenClothingShopWithTransition(shopName)
    if Runtime.ClothingRoomState.transition or Runtime.ClothingRoomState.active then
        return
    end

    if not CreatorLight and GetResourceState('jrs_government') == 'started' then
        local ped = PlayerPedId()
        local coords = (ped and ped ~= 0 and DoesEntityExist(ped)) and GetEntityCoords(ped) or nil
        local isClosed, reason, cityName = exports.jrs_government:IsFacilityClosed('clothing', coords or shopName)
        if isClosed then
            local msg = _U('clothing_closed_notice', cityName or _U('clothing_closed_city'),
                (reason and reason ~= '') and (' (' .. reason .. ')') or '')
            TriggerEvent('jrs_core:sendRightTipNotification', msg, 4500)
            return
        end
    end

    local shop = ClothingConfig.Shops and ClothingConfig.Shops[shopName]
    if type(shop) ~= "table" then
        OpenOutfitListMenu(true, shopName)
        return
    end

    local ped = PlayerPedId()
    -- Freezing/teleporting a mounted, seated or cuffed ped strands the horse or
    -- wagon and lets a cuffed player slip into a private bucket.
    if IsEntityDead(ped) or IsPedOnMount(ped) or IsPedInAnyVehicle(ped, false) or IsPedCuffed(ped) then
        return
    end

    local destination = resolveClothingFittingRoom(shopName, shop)

    -- If this shop does not teleport (all shops except Valentine):
    -- open the clothing menu directly in the player's current place without teleportation or black screen.
    if not destination then
        Runtime.ClothingRoomState.active = false
        Runtime.ClothingRoomState.transition = false
        Runtime.ClothingRoomState.shopName = shopName
        Runtime.ClothingRoomState.originalCoords = nil
        Runtime.ClothingRoomState.originalHeading = nil
        Runtime.ClothingCamCoords = {}
        Runtime.ClothingViewBaseHeading = GetEntityHeading(ped)
        ClearPedTasks(ped)
        OpenOutfitListMenu(true, shopName)
        return
    end

    Runtime.ClothingRoomState.transition = true
    Runtime.ClothingRoomState.shopName = shopName
    Runtime.ClothingRoomState.originalCoords = GetEntityCoords(ped)
    Runtime.ClothingRoomState.originalHeading = GetEntityHeading(ped)

    Citizen.CreateThread(function()
        -- Direct G flow: fade, move to the correct fitting location, then open
        -- the clothing UI.

        if Runtime.ClothingRoomResourceStopping then
            Runtime.ClothingRoomState.transition = false
            return
        end

        local transitionSettings = ClothingConfig.BookAnimation or {}
        local fadeDuration = tonumber(transitionSettings.FadeDuration) or 420
        DoScreenFadeOut(fadeDuration)
        waitForScreenFade(true, fadeDuration + 900)

        ClearPedTasksImmediately(ped)
        local moved = teleportClothingPlayer(destination)
        Runtime.ClothingRoomState.active = moved == true
        Runtime.ClothingCamCoords = {}
        Runtime.ClothingViewBaseHeading = (destination and destination.w) or GetEntityHeading(ped)

        OpenOutfitListMenu(true, shopName)
        Wait(tonumber(transitionSettings.RoomSettleDelay) or 180)

        DoScreenFadeIn(fadeDuration)
        waitForScreenFade(false, fadeDuration + 1500)
        Runtime.ClothingRoomState.transition = false
    end)
end

function LeaveClothingFittingRoom()
    if not Runtime.ClothingRoomState.active then
        Runtime.ClothingRoomState.shopName = nil
        Runtime.ClothingRoomState.originalCoords = nil
        Runtime.ClothingRoomState.originalHeading = nil
        return
    end

    -- Mark inactive immediately so duplicate NUI close callbacks cannot run the
    -- exit teleport twice.
    Runtime.ClothingRoomState.active = false
    Runtime.ClothingRoomState.transition = true

    local shop = ClothingConfig.Shops and ClothingConfig.Shops[Runtime.ClothingRoomState.shopName]
    -- Return to the exact point where the player pressed G to enter the tailor.
    -- The old flow preferred a configured exitCoords, which made SAVE feel like
    -- the legacy clothing system and could move the player away from the entry point.
    local destination = nil
    if Runtime.ClothingRoomState.originalCoords then
        destination = vector4(
            Runtime.ClothingRoomState.originalCoords.x,
            Runtime.ClothingRoomState.originalCoords.y,
            Runtime.ClothingRoomState.originalCoords.z,
            Runtime.ClothingRoomState.originalHeading or 0.0
        )
    elseif type(shop) == "table" then
        destination = shop.exitCoords
    end

    local fadeDuration = (ClothingConfig.BookAnimation and ClothingConfig.BookAnimation.FadeDuration) or 500
    if not Runtime.ClothingRoomResourceStopping then
        DoScreenFadeOut(fadeDuration)
        waitForScreenFade(true, fadeDuration + 1500)
    end

    teleportClothingPlayer(destination)

    if not Runtime.ClothingRoomResourceStopping then
        DoScreenFadeIn(fadeDuration)
        waitForScreenFade(false, fadeDuration + 1500)
    end

    Runtime.ClothingRoomState.transition = false
    Runtime.ClothingRoomState.shopName = nil
    Runtime.ClothingRoomState.originalCoords = nil
    Runtime.ClothingRoomState.originalHeading = nil
end

