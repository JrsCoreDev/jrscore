-- jrs_barber client: barber session lifecycle (seat, open, close) and NUI hand-off.
-- Shared globals (read by other files of this resource): BarberActualAlbedo, BarberCloseSession,
--   BarberCreatorMode, BarberIsSeatActive, BarberNuiActive, BarberOverlayLayers,
--   BarberSelectedGender, BarberSession, BarberSessionIsBusy, OpenBarberSession

local BarberReasonText, BarberReleaseSeat, BarberSeatState

BarberSelectedGender = BarberSelectedGender or "male"
BarberActualAlbedo = nil
BarberCreatorMode = false
BarberNuiActive = BarberNuiActive or false

-- Controls via UI only: while the barber editor is open and holds NUI focus, no keyboard / mouse /
-- controller input may rotate the ped, move or zoom the camera or change the pose; the NUI
-- buttons (creatorViewControl) are the only way. Per frame only; nothing persistent to release.
CreateThread(function()
    while true do
        if BarberNuiActive == true then
            local focused = true
            if type(IsNuiFocused) == 'function' then
                local okFocus, hasFocus = pcall(IsNuiFocused)
                focused = not okFocus or hasFocus == true
            end
            if focused then
                DisableAllControlActions(0)
                DisableAllControlActions(1)
                DisableAllControlActions(2)
            end
            Wait(0)
        else
            Wait(250)
        end
    end
end)

-- One state machine owns the whole barber interaction.  Nothing else is allowed
-- to open a second chair/menu flow while this state is active.
BarberSession = BarberSession or {
    phase = "idle", -- idle / entering / editor / closing
    token = 0,
    shopName = nil,
    openedAt = 0,
    promptCooldownUntil = 0,
}

BarberSeatState = BarberSeatState or {
    active = false,
    entering = false,
    ped = nil,
    scenario = nil,
    coords = nil,
    lastRetask = 0,
}

local BarberPresetOpening = false

local function SetBarberPhase(phase)
    BarberSession.phase = tostring(phase or "idle")
    if BarberSession.phase == "idle" then
        BarberSession.shopName = nil
        BarberSession.promptCooldownUntil = GetGameTimer() + 1200
    end
end

function BarberSessionIsBusy()
    return BarberSession.phase ~= "idle" or BarberPresetOpening or BarberNuiActive
end

function BarberIsSeatActive()
    local ped = PlayerPedId()
    return BarberSeatState.active == true
        and BarberSeatState.ped == ped
        and ped ~= 0
        and DoesEntityExist(ped)
        and not IsEntityDead(ped)
end

local function PedUsingAnyScenario(ped)
    if type(IsPedUsingAnyScenario) == "function" then
        local ok, result = pcall(IsPedUsingAnyScenario, ped)
        if ok then return result == true end
    end
    -- Some RedM artifacts do not expose the named wrapper, so use the native
    -- only as a secondary check.  Failure is treated as unknown, not false.
    local ok, result = pcall(function()
        return Citizen.InvokeNative(0x57AB4A3080F85143, ped, Citizen.ResultAsInteger())
    end)
    if ok then return tonumber(result) == 1 end
    return nil
end

function BarberReleaseSeat(clearTasks, immediate)
    local ped = BarberSeatState.ped or PlayerPedId()
    BarberSeatState.active = false
    BarberSeatState.entering = false
    BarberSeatState.ped = nil
    BarberSeatState.scenario = nil
    BarberSeatState.coords = nil
    BarberSeatState.lastRetask = 0

    if clearTasks ~= false and ped and ped ~= 0 and DoesEntityExist(ped) then
        if immediate then
            ClearPedTasksImmediately(ped)
        else
            ClearPedTasks(ped)
            -- The chair's stand-up exit can hang (MLO collision / scenario
            -- re-queued mid-close) and leave the player seated with no menu.
            -- If they are still in a scenario after the exit had time to play,
            -- snap them out.
            local releaseId = (BarberSeatState.releaseId or 0) + 1
            BarberSeatState.releaseId = releaseId
            CreateThread(function()
                Wait(3500)
                if BarberSeatState.releaseId ~= releaseId or BarberSessionIsBusy() then return end
                if PlayerPedId() ~= ped or not DoesEntityExist(ped) or IsEntityDead(ped) then return end
                if PedUsingAnyScenario(ped) == true then
                    ClearPedTasksImmediately(ped)
                end
            end)
        end
    end
end

local function GetNearestBarberShop(maxDistance)
    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    local bestName, bestData, bestDistance
    for name, data in pairs(BarberConfig.Shops or {}) do
        if data and data.coords then
            local dist = #(coords - data.coords)
            if (not bestDistance or dist < bestDistance) then
                bestName, bestData, bestDistance = name, data, dist
            end
        end
    end
    if maxDistance and (not bestDistance or bestDistance > maxDistance) then return nil, nil, bestDistance end
    return bestName, bestData, bestDistance
end

local function FindExistingBarberScenario(searchCoords, radius)
    local bestScenario, bestCoords, bestDistance
    local ok = pcall(function()
        -- The native fills a caller-supplied buffer: count first, then one
        -- 8-byte entry per scenario point whose first int32 is the handle.
        local buffer = string.rep("\0", 1024)
        local found = Citizen.InvokeNative(0x345EC3B7EBDE1CB5, searchCoords, radius or 5.0, buffer, 32)
        local foundCount = math.min(tonumber(found) or 0, 32)
        for i = 1, foundCount do
            local candidate = string.unpack("<i4", buffer, 1 + 8 * i)
            if candidate and candidate ~= 0 and GetScenarioPointType(candidate) == `PROP_PLAYER_BARBER_SEAT` then
                local candidateCoords = GetScenarioPointCoords(candidate, true)
                if candidateCoords then
                    local dist = #(searchCoords - candidateCoords)
                    if not bestDistance or dist < bestDistance then
                        bestScenario, bestCoords, bestDistance = candidate, candidateCoords, dist
                    end
                end
            end
        end
    end)
    if not ok then return nil, nil end
    return bestScenario, bestCoords
end

local function FindClosestBarberChairObject(searchCoords, radius)
    local chairModels = {
        [GetHashKey('p_barberchair01x')] = true,
        [GetHashKey('p_barberchair02x')] = true,
        [GetHashKey('p_barberchair03x')] = true,
    }
    local closest, closestDistance

    if type(GetClosestObjectOfType) == "function" then
        for model in pairs(chairModels) do
            local ok, obj = pcall(GetClosestObjectOfType,
                searchCoords.x, searchCoords.y, searchCoords.z, radius or 6.0, model, false, false, false)
            if ok and obj and obj ~= 0 and DoesEntityExist(obj) then
                local dist = #(searchCoords - GetEntityCoords(obj))
                if not closestDistance or dist < closestDistance then
                    closest, closestDistance = obj, dist
                end
            end
        end
    end

    -- RedM builds where GetClosestObjectOfType is unavailable use the entity
    -- itemset scan as a safe fallback.
    if not closest then
        local itemSet = CreateItemset(true)
        if itemSet and IsItemsetValid(itemSet) then
            local ok, size = pcall(function()
                return tonumber(Citizen.InvokeNative(
                    0x59B57C4B06531E1E, searchCoords, radius or 7.5, itemSet, 3, Citizen.ResultAsInteger()
                )) or 0
            end)
            if ok then
                for index = 0, size - 1 do
                    local obj = GetIndexedItemInItemset(index, itemSet)
                    if obj and obj ~= 0 and DoesEntityExist(obj) and chairModels[GetEntityModel(obj)] then
                        local dist = #(searchCoords - GetEntityCoords(obj))
                        if not closestDistance or dist < closestDistance then
                            closest, closestDistance = obj, dist
                        end
                    end
                end
            end
            DestroyItemset(itemSet)
        end
    end
    return closest
end

local function CreateBarberScenarioOnChair(chair)
    if not chair or chair == 0 or not DoesEntityExist(chair) then return nil, nil end
    local ok, scenario = pcall(function()
        return Citizen.InvokeNative(
            0x794AB1379A74064D,
            chair,
            GetHashKey('PROP_PLAYER_BARBER_SEAT'),
            0.0, 0.12, 0.75423, 180.0, 1, 1, true
        )
    end)
    if not ok or not scenario or scenario == 0 then return nil, nil end
    pcall(function() Citizen.InvokeNative(0x5AF19B6CC2115D34, scenario, 23, true) end)
    pcall(function() Citizen.InvokeNative(0x5AF19B6CC2115D34, scenario, 25, true) end)
    return scenario, GetScenarioPointCoords(scenario, true)
end

local function TrySeatAtNearbyBarberChair(shopName)
    if BarberConfig.ChairAnimation == false or BarberCreatorMode then return true end

    local ped = PlayerPedId()
    if not ped or ped == 0 or IsEntityDead(ped) then return false end

    local playerCoords = GetEntityCoords(ped)
    local shop = shopName and BarberConfig.Shops and BarberConfig.Shops[shopName] or nil
    local searchCoords = (shop and shop.coords) or playerCoords

    BarberSeatState.entering = true
    BarberSeatState.active = false
    BarberSeatState.ped = ped

    -- Existing Rockstar scenario is always preferred because MLO chairs usually
    -- already have the correct offset/heading authored into the map.
    local scenario, scenarioCoords = FindExistingBarberScenario(playerCoords, 6.0)
    if not scenario then
        scenario, scenarioCoords = FindExistingBarberScenario(searchCoords, 7.5)
    end

    -- If the map chair has no scenario point, attach the exact Rockstar barber
    -- seat scenario to the closest supported barber-chair prop.
    if not scenario then
        local chair = FindClosestBarberChairObject(searchCoords, 7.5)
        if not chair then chair = FindClosestBarberChairObject(playerCoords, 7.5) end
        scenario, scenarioCoords = CreateBarberScenarioOnChair(chair)
    end

    if not scenario or not scenarioCoords then
        BarberReleaseSeat(false)
        return false
    end

    ClearPedTasks(ped)
    Wait(50)
    -- Closed during that Wait: seating now would leave the player in the chair
    -- with no session left to release them.
    if BarberSession.phase == "idle" or BarberSession.phase == "closing" then
        BarberReleaseSeat(false)
        return false
    end
    TaskUseScenarioPoint(ped, scenario, 0, -1, true)

    BarberSeatState.scenario = scenario
    BarberSeatState.coords = scenarioCoords
    BarberSeatState.lastRetask = GetGameTimer()

    local started = GetGameTimer()
    local deadline = started + (tonumber(BarberConfig.ChairTimeout) or 8000)
    local stableSince = nil

    while GetGameTimer() < deadline do
        if IsEntityDead(ped) or BarberSession.phase == "idle" or BarberSession.phase == "closing" then
            -- The chair task is already queued here: clear it, otherwise the
            -- ped keeps walking to / sits in the chair after the session ended.
            BarberReleaseSeat(not IsEntityDead(ped))
            return false
        end

        local now = GetGameTimer()
        local dist = #(GetEntityCoords(ped) - scenarioCoords)
        local usingScenario = PedUsingAnyScenario(ped)
        local speed = tonumber(GetEntitySpeed(ped)) or 0.0

        -- The old 0.30 distance check rejected valid seats because a seated
        -- ped's entity origin is offset from the scenario point.  Accept the
        -- actual scenario state, or a stable correctly-positioned ped.
        local looksSeated = usingScenario == true
            or ((now - started) > 700 and dist <= 1.15 and speed <= 0.20)

        if looksSeated then
            stableSince = stableSince or now
            if now - stableSince >= 350 then
                Wait(math.max(250, tonumber(BarberConfig.ChairSettleDelay) or 900))
                if IsEntityDead(ped) then
                    BarberReleaseSeat(false)
                    return false
                end
                BarberSeatState.entering = false
                BarberSeatState.active = true
                return true
            end
        else
            stableSince = nil
        end
        Wait(50)
    end

    BarberReleaseSeat(true)
    return false
end

-- Keep the chair scenario authoritative for the whole open barber session.
-- This only re-tasks after a grace period if another resource actually clears
-- the scenario; it never spams TaskUseScenarioPoint each frame.
CreateThread(function()
    local missingSince = nil
    while true do
        if BarberSessionIsBusy() and not BarberCreatorMode then
            local ped = PlayerPedId()
            if not ped or ped == 0 or IsEntityDead(ped) then
                BarberCloseSession(true)
                missingSince = nil
                Wait(500)
            elseif BarberIsSeatActive() then
                local usingScenario = PedUsingAnyScenario(ped)
                local seatCoords = BarberSeatState.coords
                local distance = seatCoords and #(GetEntityCoords(ped) - seatCoords) or 0.0
                if distance > 3.0 then
                    -- The ped has actually left the barber chair: do not leave a
                    -- floating NUI/focus session behind.
                    BarberCloseSession(true)
                    missingSince = nil
                    Wait(500)
                elseif usingScenario == false then
                    missingSince = missingSince or GetGameTimer()
                    if GetGameTimer() - missingSince > 900
                        and BarberSeatState.scenario
                        and GetGameTimer() - (BarberSeatState.lastRetask or 0) > 1500 then
                        BarberSeatState.lastRetask = GetGameTimer()
                        TaskUseScenarioPoint(ped, BarberSeatState.scenario, 0, -1, true)
                        missingSince = nil
                    end
                    Wait(200)
                else
                    missingSince = nil
                    Wait(200)
                end
            else
                missingSince = nil
                Wait(250)
            end
        else
            missingSince = nil
            Wait(500)
        end
    end
end)

-- ---------------------------------------------------------------------------
-- session: open / close
-- ---------------------------------------------------------------------------

local function ClosedNotice(cityName, reason)
    local msg = _U('barber_closed_notice', cityName or _U('barber_closed_city'),
        (reason and reason ~= '') and (' (' .. reason .. ')') or '')
    TriggerEvent('jrs_core:sendRightTipNotification', msg, 4500)
end

local REASON_KEYS = {
    no_id = 'barber_err_no_id', closed = 'barber_err_closed', no_funds = 'barber_err_funds',
    too_far = 'barber_err_far', price_changed = 'barber_err_price', busy = 'barber_err_busy',
}

--- Localised text for a server failure reason (used for in-game notices).
function BarberReasonText(reason)
    local key = REASON_KEYS[tostring(reason)] or 'barber_err_generic'
    return _U(key)
end

local function Notify(text)
    TriggerEvent('jrs_core:sendRightTipNotification', text, 4000)
end

local function ReleaseEverything()
    BarberEditor.End()
    BarberNuiActive = false
    BarberPresetOpening = false
    SetNuiFocus(false, false)
    SendBarberNUIMessage({ type = "barber:close" })
    BarberLightOff()
    BarberKillCamera()
    BarberReleaseSeat(true)
    if BarberSession.headwearCaptured == true then
        RestoreBarberHeadwear(PlayerPedId(), BarberSession.headwear or {})
    end
    BarberSession.headwear = nil
    BarberSession.headwearCaptured = false
end

--- Ends the session. revert=true (cancel) puts the stored look back first.
function BarberCloseSession(revert)
    if BarberSession.phase == "idle" or BarberSession.phase == "closing" then return end
    BarberSession.token = BarberSession.token + 1
    SetBarberPhase("closing")
    local wasCreator = BarberCreatorMode == true

    if revert and BarberEditor.active then
        BarberEditor.RevertToStored()
        BarberOverlayLayers = BarberDeepcopy(BarberEditor.oldOverlays)
    end
    BarberPlaySound('INFO_HIDE', 'HUD_SHOP_SOUNDSET')
    ReleaseEverything()

    if wasCreator then
        BarberCreatorMode = false
        TriggerServerEvent('jrs_barber:onboardingStage', 'complete')
    end
    SetBarberPhase("idle")
end

local function PrepareAndShow(session, shopName, token)
    local ped = PlayerPedId()
    BarberEditor.Begin(session)

    -- Only after all data is ready do we remove hats/current hair, immediately
    -- re-equipping the valid cache, so a failed callback can never leave the
    -- player bald with only the world prompt visible.
    if BarberCreatorMode ~= true then
        if BarberSession.headwearCaptured ~= true then
            BarberSession.headwear = CaptureBarberHeadwear(ped) or {}
            BarberSession.headwearCaptured = true
        end
        RemoveAllBarber(ped, true)
    end
    ReequipAllhairstyle(ped, BarberHairCache)
    local eye = BarberResolveEyeIndex(BarberHairCache, ped)
    if eye > 0 then BarberApplyEyeColour(ped, eye) end
    if BarberEditor.showOverlays then UpdateOverlay(ped) end

    if token ~= BarberSession.token then
        BarberEditor.End()
        return false
    end

    BarberMoveCam("head")
    BarberRefreshHeadFraming(2500)
    BarberLight()
    BarberPresetOpening = false
    BarberNuiActive = true
    SetBarberPhase("editor")
    SendBarberNUIMessage({ type = "barber:open", data = BarberEditor.OpenPayload(shopName) })
    BarberPlaySound("INFO", "HUD_SHOP_SOUNDSET")
    SetNuiFocus(true, true)
    return true
end

--- Opens the barber (chair first, then the editor). creator=true is the free
--- onboarding flow started by jrs_clothing / jrs_character.
function OpenBarberSession(requestedShopName, creator)
    if BarberPresetOpening or BarberSessionIsBusy() then return end
    local ped = PlayerPedId()
    -- jrs_character's gate covers character select / creation: no shop barber then.
    if not creator and LocalPlayer.state.jrsCharacterGate == true then return end
    if not creator then
        -- Seating a mounted/seated/cuffed/dead ped in the chair strands the
        -- horse or wagon and lets a cuffed player escape into the menu.
        if IsEntityDead(ped) or IsPedOnMount(ped) or IsPedInAnyVehicle(ped, false) or IsPedCuffed(ped) then
            return
        end
    end

    BarberSession.token = BarberSession.token + 1
    local token = BarberSession.token
    BarberPresetOpening = true
    BarberNuiActive = false
    BarberSession.openedAt = GetGameTimer()
    BarberCreatorMode = creator == true

    local shopName = requestedShopName or select(1, GetNearestBarberShop(8.0))
    BarberSession.shopName = shopName

    if not BarberCreatorMode and GetResourceState('jrs_government') == 'started' then
        local coords = (ped and ped ~= 0 and DoesEntityExist(ped)) and GetEntityCoords(ped) or nil
        local okCall, isClosed, reason, cityName = pcall(function()
            return exports.jrs_government:IsFacilityClosed('barber', coords or shopName)
        end)
        if okCall and isClosed then
            BarberPresetOpening = false
            BarberCreatorMode = false
            ClosedNotice(cityName, reason)
            return
        end
    end

    SetBarberPhase(BarberCreatorMode and "editor" or "entering")

    local chairReady = BarberConfig.ChairAnimation == false or BarberCreatorMode
    local session = nil
    local sessionFailed = false
    local opened = false

    local function Abort(reasonText)
        if opened then return end
        opened = true
        BarberPresetOpening = false
        BarberCreatorMode = false
        if token == BarberSession.token then
            BarberSession.token = BarberSession.token + 1
            ReleaseEverything()
            SetBarberPhase("idle")
        end
        if reasonText then Notify(reasonText) end
    end

    local function MaybeOpen()
        if opened or token ~= BarberSession.token then return end
        if sessionFailed or not chairReady or not session then return end
        opened = true
        CreateThread(function()
            if not PrepareAndShow(session, shopName, token) then
                opened = false
                Abort()
            end
        end)
    end

    Callback.triggerServer('jrs_barber:Session', function(data)
        if token ~= BarberSession.token then return end
        if type(data) ~= 'table' or data.ok ~= true then
            sessionFailed = true
            Abort(BarberReasonText(type(data) == 'table' and data.reason or 'error'))
            return
        end
        session = data
        MaybeOpen()
    end, BarberCreatorMode == true)

    -- A broken/slow DB response must not trap the player in a chair.
    CreateThread(function()
        Wait(6000)
        if token == BarberSession.token and not session and not sessionFailed and not opened then
            sessionFailed = true
            Abort(BarberReasonText('error'))
        end
    end)

    if not chairReady then
        CreateThread(function()
            local seated = TrySeatAtNearbyBarberChair(shopName)
            if token ~= BarberSession.token then return end
            if not seated then
                Abort()
                return
            end
            chairReady = true
            MaybeOpen()
        end)
    else
        MaybeOpen()
    end
end

if BarberConfig.MenuCommand then
    RegisterCommand(BarberConfig.MenuCommand, function()
        if not BarberSessionIsBusy() then OpenBarberSession() end
    end, false)
end

RegisterNetEvent('jrs_barber:OpenBarberMenuCreator', function()
    if BarberSessionIsBusy() then return end
    TriggerServerEvent('jrs_barber:onboardingStage', 'barber')
    CreateThread(function()
        Wait(400) -- let the server record the stage before the session asks for it
        OpenBarberSession(nil, true)
    end)
end)

local function shopArg(shopName)
    if type(shopName) == 'string' and #shopName <= 64 and BarberConfig.Shops[shopName] then return shopName end
    return nil
end

RegisterNetEvent('jrs_barber:OpenBarberMenu', function(shopName)
    OpenBarberSession(shopArg(shopName), false)
end)

RegisterNetEvent('jrs_barber:open', function(shopName)
    OpenBarberSession(shopArg(shopName), false)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    SetNuiFocus(false, false)
    -- Only players actually in a barber session get cleaned up; for everyone
    -- else this used to clear tasks (knocking riders off horses) and tear down
    -- whatever script camera another resource was using.
    local inSession = BarberSessionIsBusy() or (BarberActiveCam or 0) ~= 0 or BarberSeatState.active
    BarberLightOff()
    if not inSession then return end
    BarberSession.token = BarberSession.token + 1
    BarberEditor.End()
    BarberNuiActive = false
    BarberPresetOpening = false
    BarberKillCamera()
    BarberReleaseSeat(true, true)
    if BarberSession.headwearCaptured == true and type(RestoreBarberHeadwear) == "function" then
        RestoreBarberHeadwear(PlayerPedId(), BarberSession.headwear or {})
    end
    BarberSession.headwear = nil
    BarberSession.headwearCaptured = false
    TaskClearLookAt(PlayerPedId())
    SetBarberPhase("idle")
end)
