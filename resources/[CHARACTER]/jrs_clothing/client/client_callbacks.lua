-- jrs_clothing client: NUI callbacks for the tailor UI.
--
-- Every callback:
--   * answers its NUI request exactly once (a missing answer would leave the
--     page waiting),
--   * validates the payload (types, ranges, whitelisted category / mode names),
--   * refuses to act when the screen it belongs to is not open (ClothingUi),
--   * never takes a price, a piece list or a body-part list from the page:
--     prices are computed by the server, previews use the server's own list.
-- Shared globals (read by other files of this resource): ContextualDataOn, CreatorLight,
--   CreatorMode, OldWearableCache, OutfitPreviewActive, OutfitPrice, SelectedGender,
--   SingleItemMode, WardrobeMode, WearableCache, lamp, lamp2

local SendItemsSyncAll

local ClothingSaveExitBusy = false
local OutfitSaveRequestSerial = 0
local OutfitSaveRequestPending = false
local PendingOutfitSave = nil

-- ---------------------------------------------------------------------------
-- Validation helpers
-- ---------------------------------------------------------------------------
local function reply(cb, payload)
    if cb then cb(payload or { ok = true }) end
end

local function asBody(body)
    return type(body) == 'table' and body or {}
end

local function asInt(value, minimum, maximum)
    local number = tonumber(value)
    if not number or number ~= number or number == math.huge or number == -math.huge then return nil end
    number = math.floor(number)
    if minimum and number < minimum then return nil end
    if maximum and number > maximum then return nil end
    return number
end

local function isBodyCategory(category)
    return category == 'bodies_upper' or category == 'bodies_lower'
end

--- A category string that exists in the current gender's catalogue.
local function validCategory(category, allowBody)
    if type(category) ~= 'string' or category == '' or #category > 64 then return false end
    if isBodyCategory(category) then return allowBody ~= false end
    local assets = ClothingAssets and ClothingAssets[SelectedGender]
    return type(assets) == 'table' and assets[category] ~= nil
end

local function anyScreenOpen()
    return ClothingUi.list == true or ClothingUi.editor == true or ClothingUi.wearable == true
end

local function editorOrWearableOpen()
    return ClothingUi.editor == true or ClothingUi.wearable == true
end

--- The tailor camera only exists while the outfit list or the editor is open. The F1 quick menu is
--- deliberately independent from it (OpenWearableMenu kills the shop camera), so every camera / ped
--- view callback below refuses to run for F1 alone: a stray post must never create the shop camera
--- over the open world.
local function shopViewOpen()
    return ClothingUi.list == true or ClothingUi.editor == true
end

local function validOutfitId(value)
    if type(value) == 'number' then
        if value ~= value or value < 0 or value > 2147483647 or value ~= math.floor(value) then return nil end
        return tostring(math.floor(value))
    end
    if type(value) ~= 'string' or value == '' or #value > 32 or not value:match('^[%w_%-]+$') then return nil end
    return value
end

local function cleanName(value)
    if type(value) ~= 'string' or #value > 256 then return nil end
    local text = value:gsub('%c', ' '):gsub('[<>`]', ''):gsub('%s+', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    local length = utf8.len(text)
    if not length then return nil end
    local minimum = tonumber(ClothingConfig.OutfitNameMinLength) or 2
    local maximum = tonumber(ClothingConfig.OutfitNameMaxLength) or 32
    if length < minimum or length > maximum then return nil end
    return text
end

--- The total the player just confirmed in the review dialog (after the server
--- reported a different price). It only counts as consent: the server still
--- computes what is charged.
local function acceptedTotal(body)
    local value = tonumber(body.acceptTotal)
    if not value or value ~= value or value < 0 or value > 100000 then return nil end
    return math.floor(value * 100 + 0.5) / 100
end

-- Cheap per-callback throttle for the ones that start network traffic or
-- re-dress the ped. Returns true when the call may proceed.
local lastCall = {}
local function throttle(name, intervalMs)
    local now = GetGameTimer()
    if now - (lastCall[name] or 0) < intervalMs then return false end
    lastCall[name] = now
    return true
end

-- ---------------------------------------------------------------------------
-- Notifications
-- ---------------------------------------------------------------------------
-- Success is shown by the UI itself (cart empties / panel closes): no toast.

local function NotifyClothingSaveFailed(reason)
    -- One locale key per reason code (locales/*.lua clothing_save_failed_*);
    -- an unknown code falls back to the generic message.
    local key = 'clothing_save_failed_' .. tostring(reason or '')
    local text = _U(key)
    if text == key then text = _U('clothing_save_failed_generic') end
    pcall(function()
        local core = exports.jrs_core:getCoreApi()
        if core and core.NotifyRightTip then
            core.NotifyRightTip(text, 4000)
        end
    end)
end

-- Normal store saves finish the complete flow:
-- persist -> apply -> close editor/list -> return to the shop-entry position.
-- Character creator is excluded because it continues to barber.
local function FinishSavedClothingSession(savedClothes, outfitId)
    if ClothingSaveExitBusy then return end
    ClothingSaveExitBusy = true

    Citizen.CreateThread(function()
        if type(savedClothes) == 'table' then
            TriggerEvent("jrs_clothes:clotheitem", savedClothes, outfitId)
        end

        -- Allow component application to settle before destroying the editor camera.
        Wait(120)
        -- The list close below owns the final session exit/return teleport. The
        -- saved outfit was applied just above - no second re-dress from the DB.
        OpenShopMenu(false, nil, true, true)
        Wait(60)
        OpenOutfitListMenu(false)
        OutfitPrice = 0
        SingleItemMode = false
        WardrobeMode = false
        SetNuiFocus(false, false)

        -- Keep jrs_inventory clothing slots in sync immediately after a save.
        TriggerEvent("jrs_clothes:OnInventoryStateChanged")
        ClothingSaveExitBusy = false
    end)
end

local function DeleteStudioLamps()
    if lamp or lamp2 then
        if lamp then DeleteObject(lamp) end
        if lamp2 then DeleteObject(lamp2) end
        lamp = nil
        lamp2 = nil
    end
end

RegisterNUICallback("closeoutfitmenu", function(body, resultCallback)
    reply(resultCallback)
    -- Close is always allowed (it is the cleanup path), but it only acts once
    -- per screen: the flags are cleared by the Open* functions below.
    WardrobeMode = false
    SingleItemMode = false
    if OldWearableCache then
        WearableCache = deepcopy(OldWearableCache)
        OldWearableCache = nil
    end
    ClearPedTasks(PlayerPedId())
    -- Tear down the editor first, but leave the session/instance exactly once.
    -- OpenShopMenu(false) owns the single re-dress (RestoreCurrentClothesOnClose).
    OpenShopMenu(false, nil, true)
    OpenOutfitListMenu(false)
    OutfitPrice = 0
    DeleteStudioLamps()
end)

local playinganim = false
local currentcategory = nil

-- ---------------------------------------------------------------------------
-- Garment model selection
-- ---------------------------------------------------------------------------
RegisterNUICallback("itemValue", function(body, resultCallback)
    reply(resultCallback)
    body = asBody(body)
    if not editorOrWearableOpen() then return end

    local category = body.category
    if not validCategory(category, true) then return end
    local value = body.item ~= nil and asInt(body.item, 0, 20000) or nil
    if body.item ~= nil and value == nil then return end
    local clothingMode = body.clothingMode
    local bodyMode = body.bodyMode
    if clothingMode ~= nil and clothingMode ~= 'mp' and clothingMode ~= 'npc' then return end
    if bodyMode ~= nil and bodyMode ~= 'mp' and bodyMode ~= 'npc' then return end

    if isBodyCategory(category) then
        if not value then
            -- Item selected (no value change), update contextual based on current mode
            local states = WearableStates[SelectedGender] and WearableStates[SelectedGender][category]
            local cached = WearableCache and WearableCache[category]
            if states and cached and cached.model and cached.model > #states then
                UpdateContextualDatas(cached.model, category)
            else
                UpdateContextualDatas(0)
            end
            return
        end
        QueueClothingEdit("body:" .. category, function()
            if not WearableStates[SelectedGender] or not WearableStates[SelectedGender][category] then return end
            local stateCount = #WearableStates[SelectedGender][category]
            if value == 0 then
                local ped = PlayerPedId()
                WearableCache[category] = { model = 0 }
                ClothesCache[category] = { model = 0 }
                local catHash = (category == "bodies_upper" and 0x0B3966C9 or 0x823687F5)
                Citizen.InvokeNative(0xD710A5007C2AC539, ped, catHash, 0)
                NativeUpdatePedVariation(ped)
                UpdateContextualDatas(0)
            elseif bodyMode == "mp" then
                ChangeSkin(category, value)
                UpdateContextualDatas(0)
            elseif bodyMode == "npc" then
                local assetIndex = ResolveBodyAssetIndex(SelectedGender, category, value)
                if assetIndex then
                    ChangeSkin(category, assetIndex + stateCount)
                    UpdateContextualDatas(WearableCache[category].model, category)
                end
            else
                -- Unified slider mode (1 = base body, >1 = custom body model)
                local ped = PlayerPedId()
                if value <= 1 then
                    WearableCache[category] = { model = 1 }
                    ReapplyBaseSkin(ped)
                    UpdateContextualDatas(0)
                else
                    local assetIndex = ResolveBodyAssetIndex(SelectedGender, category, value - 1)
                    if assetIndex then
                        local combinedValue = assetIndex + stateCount
                        WearableCache[category] = { model = combinedValue }
                        ChangeSkin(category, combinedValue)
                        UpdateContextualDatas(combinedValue, category)
                    end
                end
            end
        end)
        return
    end

    if type(ClothesCache[category]) ~= "table" then return end

    -- Map UI index to real ClothingAssets index if clothingMode is present
    if value and value > 0 then
        if clothingMode and AssetModeIndices[SelectedGender] and AssetModeIndices[SelectedGender][category] then
            local indices = AssetModeIndices[SelectedGender][category]
            if clothingMode == "npc" then
                value = indices.npc and indices.npc[value]
            else
                value = indices.mp and indices.mp[value]
            end
        else
            value = ResolveAllowedClothingAssetIndex(SelectedGender, category, value, "all")
        end
        if not value then return end
    end

    if value then
        if (tonumber(ClothesCache[category].model) or 0) > value then
            PlaySound("Amount_Decrease", "HUD_Donate_Sounds")
        else
            PlaySound("Amount_Increase", "HUD_Donate_Sounds")
        end
        currentcategory = category
        -- Fast arrow clicks only keep the last pick for this category.
        QueueClothingEdit("model:" .. category, function()
            if type(ClothesCache[category]) ~= "table" then return end
            Change(value, category, "model")
            UpdateContextualDatas(value, category)
            SmartBodyAfterGarmentChange(category)
            CalculatePrice()
        end)
        if not playinganim then
            playinganim = true
            ChangeClothesAnim()
            playinganim = false
            IdleAnim()
        end
    else
        if (tonumber(ClothesCache[category].model) or 0) == 0 then
            if ContextualDataOn then
                ContextualDataOn = false
                PlaySound("SELECT", "HUD_PLAYER_MENU")
                SendClothingNUIMessage({ type = "hidecontextualDatas" })
            end
        else
            UpdateContextualDatas(ClothesCache[category].model, category)
        end
        if currentcategory ~= category then
            PlaySound("Amount_Increase", "HUD_Donate_Sounds")
        end
        currentcategory = category
        CalculatePrice()
    end
end)

-- ---------------------------------------------------------------------------
-- Camera
-- ---------------------------------------------------------------------------
local viewActions = {
    rotateLeft = true, rotateRight = true, zoomIn = true, zoomOut = true, moveDown = true, moveUp = true,
    focus = true, panLeft = true, panRight = true, centerView = true, reset = true,
}
local viewTargets = {
    fullbody = true, body = true, head = true, face = true, torso = true, upperbody = true,
    hands = true, waist = true, legs = true, lowerbody = true, boots = true, feet = true,
}

RegisterNUICallback("focusOutfitCategory", function(body, resultCallback)
    body = asBody(body)
    if not shopViewOpen() then return reply(resultCallback, { ok = false }) end
    local category = type(body.category) == 'string' and #body.category <= 64 and body.category or nil
    local group = type(body.group) == 'string' and #body.group <= 64 and body.group or nil
    if category or group then
        FocusClothingCameraCategory(category, group)
        PlaySound("SELECT", "HUD_SHOP_SOUNDSET")
    end
    reply(resultCallback)
end)

RegisterNUICallback("creatorViewControl", function(body, resultCallback)
    body = asBody(body)
    if not shopViewOpen() or type(body.action) ~= 'string' or not viewActions[body.action] then
        return reply(resultCallback, { ok = false, reason = "invalid_action" })
    end
    local payload = { action = body.action }
    if body.action == 'focus' then
        if type(body.target) ~= 'string' or not viewTargets[body.target:lower()] then
            return reply(resultCallback, { ok = false, reason = "invalid_focus_target" })
        end
        payload.target = body.target
    end
    local result = HandleClothingViewControl(payload)
    reply(resultCallback, result or { ok = true })
end)

-- ---------------------------------------------------------------------------
-- Mouse-only eased view controls (button hold + ped-zone drag / wheel / right-drag).
--   clothingRotateStart { dir = -1|1, speed = 0.1..4 }  refresh every ~100-150 ms; stops by itself 400 ms after the last one
--   clothingRotateStop  {}
--   clothingZoom        { step = -3..3 }                >0 zoom in, <0 zoom out; eased and clamped to the FOV limits
--   clothingCameraMove  { dx = -1..1, dy = -1..1 }      dx>0 = like panRight, dy>0 = camera up; eased and clamped
-- Payloads are validated like jrs_character's nui_guard: a wrong type / out-of-range number answers
-- { ok = false, reason = 'invalid_payload', field = <name> } and nothing reaches the game natives.
-- Calls faster than 50 ms apart are coalesced (state updated, answered with throttled = true).
-- ---------------------------------------------------------------------------
local function guardNumber(body, field, minimum, maximum, required)
    local raw = body[field]
    if raw == nil then
        if required then return nil, false end
        return 0, true
    end
    if type(raw) ~= 'number' and type(raw) ~= 'string' then return nil, false end
    if type(raw) == 'string' and #raw > 24 then return nil, false end
    local number = tonumber(raw)
    if not number or number ~= number or number == math.huge or number == -math.huge then return nil, false end
    if number < minimum or number > maximum then return nil, false end
    return number, true
end

local function invalidPayload(cb, field)
    return reply(cb, { ok = false, reason = 'invalid_payload', field = field })
end

--- The eased view block lives in function.lua (global ClothingView); never index it blindly.
local function viewApi()
    local V = ClothingView
    if type(V) ~= 'table' or type(V.holdStart) ~= 'function' then return nil end
    return V
end

RegisterNUICallback("clothingRotateStart", function(body, resultCallback)
    body = asBody(body)
    local V = viewApi()
    if not V then return reply(resultCallback, { ok = false, reason = 'unavailable' }) end
    if not shopViewOpen() then return reply(resultCallback, { ok = false, reason = 'not_open' }) end
    local dir = guardNumber(body, 'dir', -1, 1, true)
    if dir ~= 1 and dir ~= -1 then return invalidPayload(resultCallback, 'dir') end
    local speed, okSpeed = guardNumber(body, 'speed', 0.1, V.MAX_SPEED or 4.0, false)
    if not okSpeed then return invalidPayload(resultCallback, 'speed') end
    if speed == 0 then speed = 1.0 end
    if not V.ped() then return reply(resultCallback, { ok = false, reason = 'invalid_ped' }) end
    local now = GetGameTimer()
    local coalesced = V.coalesced('rotate', now)
    V.holdStart(dir, speed, now)
    V.ensureThread()
    reply(resultCallback, { ok = true, throttled = coalesced or nil, speed = V.hold.speed, dir = V.hold.dir })
end)

-- Stop is always honoured (even when the screen just closed) and answers once.
RegisterNUICallback("clothingRotateStop", function(_, resultCallback)
    local V = viewApi()
    if V then V.holdStop() end
    local ped = V and V.ped and V.ped() or nil
    reply(resultCallback, { ok = true, heading = ped and GetEntityHeading(ped) or nil })
end)

RegisterNUICallback("clothingZoom", function(body, resultCallback)
    body = asBody(body)
    local V = viewApi()
    if not V then return reply(resultCallback, { ok = false, reason = 'unavailable' }) end
    if not shopViewOpen() then return reply(resultCallback, { ok = false, reason = 'not_open' }) end
    local step = guardNumber(body, 'step', -3, 3, true)
    if not step then return invalidPayload(resultCallback, 'step') end
    if not V.hasCamera() then return reply(resultCallback, { ok = false, reason = 'no_camera' }) end
    local coalesced = V.coalesced('zoom', GetGameTimer())
    local target = V.zoomStep(step, V.activeFov())
    V.ensureThread()
    reply(resultCallback, { ok = true, throttled = coalesced or nil, fov = target, min = V.FOV_MIN, max = V.FOV_MAX })
end)

RegisterNUICallback("clothingCameraMove", function(body, resultCallback)
    body = asBody(body)
    local V = viewApi()
    if not V then return reply(resultCallback, { ok = false, reason = 'unavailable' }) end
    if not shopViewOpen() then return reply(resultCallback, { ok = false, reason = 'not_open' }) end
    local dx, okX = guardNumber(body, 'dx', -1, 1, false)
    if not okX then return invalidPayload(resultCallback, 'dx') end
    local dy, okY = guardNumber(body, 'dy', -1, 1, false)
    if not okY then return invalidPayload(resultCallback, 'dy') end
    if not V.hasCamera() then return reply(resultCallback, { ok = false, reason = 'no_camera' }) end
    local coalesced = V.coalesced('move', GetGameTimer())
    V.moveStep(dx, dy, V.currentPan(), V.currentLift())
    V.ensureThread()
    reply(resultCallback, { ok = true, throttled = coalesced or nil, pan = V.move.pan, lift = V.move.lift })
end)

-- ---------------------------------------------------------------------------
-- Saving / buying
-- ---------------------------------------------------------------------------
local function CountPositiveClothingModels(clothes)
    local count = 0
    if type(clothes) == 'table' then
        for _, data in pairs(clothes) do
            if type(data) == 'table' and (tonumber(data.model) or 0) > 0 then
                count = count + 1
            end
        end
    end
    return count
end

local function SendPurchaseFailure(reason, total)
    SendClothingNUIMessage({ type = "outfitSaveResult", ok = false, error = reason, total = total })
    PlaySound("UNAFFORDABLE", "Ledger_Sounds")
    NotifyClothingSaveFailed(reason)
end

RegisterNUICallback("createOutfit", function(body, resultCallback)
    body = asBody(body)
    if not ClothingUi.editor then return reply(resultCallback, { ok = false, error = "not_open" }) end
    local creatorSave = CreatorMode == true
    local name = creatorSave and "Default" or cleanName(body.outfitName)

    if not creatorSave and not name then
        reply(resultCallback, { ok = false, error = "invalid_name" })
        NotifyClothingSaveFailed("invalid_name")
        return
    end

    if OutfitSaveRequestPending then
        return reply(resultCallback, { ok = false, error = "save_busy" })
    end

    -- Held outfit count is enforced by the server; this only avoids a pointless trip.
    OutfitSaveRequestPending = true
    OutfitSaveRequestSerial = OutfitSaveRequestSerial + 1
    local requestSerial = OutfitSaveRequestSerial
    local requestId = tostring(GetGameTimer()) .. ":" .. tostring(requestSerial)

    -- The player agrees to this number; the server recomputes the real price
    -- and refuses the purchase if it differs.
    local expected = creatorSave and 0 or (acceptedTotal(body) or CalculatePrice())
    local ped = PlayerPedId()
    local maleResult = IsPedMale(ped)
    local gender = maleResult == true or maleResult == 1
    local clothesToSave = deepcopy(ClothesCache or {})
    if ClothingConfig and ClothingConfig.SmartBodyFit ~= false and SmartBodyFit then
        SmartBodyFit(clothesToSave, ped, true)
    end
    local wearableToSave = deepcopy(WearableCache or {})

    -- Wardrobe/list sessions can hold a zero-filled cache. Capture the actual
    -- MetaPed components before saving so a named outfit contains real clothes.
    if CountPositiveClothingModels(clothesToSave) == 0 and type(CaptureCurrentJRSClothes) == 'function' then
        local captured = CaptureCurrentJRSClothes(ped)
        if CountPositiveClothingModels(captured) > 0 then
            clothesToSave = captured
        end
    end

    if CountPositiveClothingModels(clothesToSave) == 0 and not creatorSave then
        OutfitSaveRequestPending = false
        reply(resultCallback, { ok = false, error = 'empty_outfit' })
        NotifyClothingSaveFailed('empty_outfit')
        return
    end
    local okJson, clothesJson = pcall(json.encode, clothesToSave)
    if not okJson or type(clothesJson) ~= "string" or clothesJson == "" or #clothesJson > 60000 then
        OutfitSaveRequestPending = false
        reply(resultCallback, { ok = false, error = "encode_failed" })
        NotifyClothingSaveFailed("encode_failed")
        return
    end

    PendingOutfitSave = {
        requestId = requestId,
        serial = requestSerial,
        creatorSave = creatorSave,
        clothes = clothesToSave,
        wearable = wearableToSave,
        nuiCallback = resultCallback,
        callbackSent = false,
    }

    -- Recovery hint only: the server verifies ownership before using it.
    local clientCharId = nil
    if LocalPlayer and LocalPlayer.state then
        clientCharId = tonumber(LocalPlayer.state.CharacterId)
    end

    -- A JSON string keeps the critical save event deterministic even when an
    -- outfit contains many drawable/tint entries.
    if type(TriggerLatentServerEvent) == "function" and #clothesJson > 12000 then
        TriggerLatentServerEvent('jrs_clothing:saveOutfitRequest', 500000, requestId, clothesJson, name, expected, gender, creatorSave, clientCharId, expected)
    else
        TriggerServerEvent('jrs_clothing:saveOutfitRequest', requestId, clothesJson, name, expected, gender, creatorSave, clientCharId, expected)
    end

    -- No time limit: the page waits for jrs_clothing:saveOutfitResult, which
    -- the server always sends (success or failure).
end)

RegisterNetEvent('jrs_clothing:saveOutfitResult', function(requestId, result, outfitid, reason, serverTotal)
    requestId = tostring(requestId or '')
    local pending = PendingOutfitSave
    if not OutfitSaveRequestPending or not pending or pending.requestId ~= requestId then
        return
    end

    OutfitSaveRequestPending = false
    PendingOutfitSave = nil

    if result == true and outfitid then
        if pending.nuiCallback and not pending.callbackSent then
            pending.callbackSent = true
            pcall(pending.nuiCallback, { ok = true, outfitId = outfitid })
        end
        SendClothingNUIMessage({ type = "outfitSaveResult", ok = true, outfitId = outfitid, total = tonumber(serverTotal) })
        PlaySound("PURCHASE", "Ledger_Sounds")

        local wearableToSave = pending.wearable or {}
        if wearableToSave["bodies_upper"] or wearableToSave["bodies_lower"] then
            Callback.triggerServer('jrs_clothing:SaveWearable', function(_) end, outfitid, wearableToSave)
        end
        OldWearableCache = deepcopy(wearableToSave)

        if pending.creatorSave == true then
            TriggerEvent("jrs_clothes:clotheitem", pending.clothes or {}, outfitid)
            Wait(200)
            OpenShopMenu(false, nil, nil, true)
            CreatorMode = false
            TriggerServerEvent('jrs_clothing:onboardingStage', 'barber')
            TriggerEvent('jrs_barber:OpenBarberMenuCreator')
        else
            FinishSavedClothingSession(pending.clothes or {}, outfitid)
        end
        return
    end

    local finalReason = type(reason) == 'string' and reason ~= '' and reason or "save_failed"
    if pending.nuiCallback and not pending.callbackSent then
        pending.callbackSent = true
        pcall(pending.nuiCallback, { ok = false, error = finalReason })
    end
    SendPurchaseFailure(finalReason, tonumber(serverTotal))
end)

RegisterNetEvent('jrs_clothing:SaveClothesCreator', function()
    -- Only meaningful during first-time creation.
    if CreatorMode ~= true then return end
    local ped = PlayerPedId()
    local gender = IsPedMale(ped) and true or false
    Callback.triggerServer('jrs_clothing:SaveOutfit', function(result, outfitid)
        if result then
            TriggerEvent("jrs_clothes:clotheitem", ClothesCache, outfitid)
            PlaySound("PURCHASE", "Ledger_Sounds")
            if WearableCache["bodies_upper"] or WearableCache["bodies_lower"] then
                Callback.triggerServer('jrs_clothing:SaveWearable', function(_) end, outfitid, WearableCache)
            end
            Wait(200)
        else
            PlaySound("UNAFFORDABLE", "Ledger_Sounds")
        end
    end, ClothesCache, "Default", 0, gender, true)
end)

-- Modify an existing outfit. The id is the one the editor was opened with.
RegisterNUICallback("saveOutfit", function(body, resultCallback)
    body = asBody(body)
    if not ClothingUi.editor or not ClothingModifyingId then
        return reply(resultCallback, { ok = false, error = "not_open" })
    end
    if not throttle('saveOutfit', 800) then return reply(resultCallback, { ok = false, error = "save_busy" }) end
    local outfitid = ClothingModifyingId
    local changes = false
    local oldCache = type(OldClothesCache) == "table" and OldClothesCache or {}
    local newCache = type(ClothesCache) == "table" and ClothesCache or {}
    for k in pairs(ClothingAssets[SelectedGender] or {}) do
        if not isBodyCategory(k) then
            local oldModel = tonumber(type(oldCache[k]) == "table" and oldCache[k].model or nil) or 0
            local newModel = tonumber(type(newCache[k]) == "table" and newCache[k].model or nil) or 0
            if oldModel ~= newModel then
                changes = true
                break
            end
        end
    end
    if not changes then
        reply(resultCallback, { ok = false, error = "no_changes" })
        PlaySound("UNAFFORDABLE", "Ledger_Sounds")
        return
    end

    -- Shown total = what the player agrees to; the server prices it again.
    local expected = acceptedTotal(body) or CalculatePrice()
    Callback.triggerServer('jrs_clothing:ModifyOutfit', function(result, data, reason, serverTotal)
        if result then
            reply(resultCallback, { ok = true, outfitId = outfitid })
            if ClothingConfig and ClothingConfig.SmartBodyFit ~= false and SmartBodyFit then
                SmartBodyFit(newCache, PlayerPedId(), true)
            end
            -- Save wearable data (bodies_upper/bodies_lower) along with the outfit
            if WearableCache["bodies_upper"] or WearableCache["bodies_lower"] then
                Callback.triggerServer('jrs_clothing:SaveWearable', function(_) end, outfitid, WearableCache)
            end
            OldWearableCache = deepcopy(WearableCache)
            PlaySound("PURCHASE", "Ledger_Sounds")
            SendClothingNUIMessage({ type = "outfitSaveResult", ok = true, outfitId = outfitid, total = tonumber(serverTotal) })
            FinishSavedClothingSession(data or ClothesCache, outfitid)
        else
            reply(resultCallback, { ok = false, error = tostring(data or "save_failed") })
            SendPurchaseFailure(type(data) == 'string' and data or "save_failed", tonumber(reason))
        end
    end, ClothesCache, outfitid, expected)
end)

RegisterNUICallback("createNewOutfit", function(body, resultCallback)
    reply(resultCallback)
    if not ClothingUi.list then return end
    CancelClothingEdits()
    -- A new outfit starts from what the player is wearing (OpenShopMenu seeds
    -- ClothesCache with it); only the pieces they change are charged. Re-dress in
    -- the current clothes in case an outfit preview is still showing.
    SingleItemMode = false
    CreateThread(function()
        local fetched = false
        Callback.triggerServer('jrs_clothing:GetCurrentClothes', function(datatable, id)
            if datatable then
                TriggerEvent("jrs_clothes:clotheitem", datatable, id)
            end
            fetched = true
        end)
        -- Open the editor only once the re-dress is done, or a quick first pick
        -- would be overwritten by it. Both waits are bounded.
        local deadline = GetGameTimer() + 4000
        while not fetched and GetGameTimer() < deadline do Wait(25) end
        Wait(50)
        while GetGameTimer() < clotheitemBusyUntil and GetGameTimer() < deadline do Wait(25) end
        OpenShopMenu(true)
    end)
end)

RegisterNUICallback("openSingleItemMenu", function(body, resultCallback)
    reply(resultCallback)
    if not ClothingUi.list then return end
    SingleItemMode = true
    OpenShopMenu(true)
end)

RegisterNUICallback("buySingleItem", function(body, resultCallback)
    body = asBody(body)
    if not ClothingUi.editor or not SingleItemMode then
        return reply(resultCallback, { ok = false, error = "not_open" })
    end
    if not throttle('buySingleItem', 800) then return reply(resultCallback, { ok = false, error = "save_busy" }) end
    reply(resultCallback)
    local expected = acceptedTotal(body) or CalculatePrice()
    local ped = PlayerPedId()
    local maleResult = IsPedMale(ped)
    local gender = maleResult == true or maleResult == 1
    Callback.triggerServer('jrs_clothing:BuySingleItem', function(result, reason, _, serverTotal)
        if result then
            PlaySound("PURCHASE", "Ledger_Sounds")
            SendClothingNUIMessage({ type = "outfitSaveResult", ok = true, total = tonumber(serverTotal) })
            SingleItemMode = false
            OpenShopMenu(false)
        else
            SendPurchaseFailure(type(reason) == 'string' and reason or "save_failed",
                tonumber(type(_) == 'number' and _ or nil))
        end
    end, ClothesCache, expected, gender)
end)

-- ---------------------------------------------------------------------------
-- Outfit list
-- ---------------------------------------------------------------------------
RegisterNUICallback("showOutfit", function(body, resultCallback)
    reply(resultCallback)
    body = asBody(body)
    if not ClothingUi.list then return end
    local id = validOutfitId(body.outfit)
    if not id then return end
    if not throttle('showOutfit', 250) then return end

    PlaySound("SELECT", "HUD_PLAYER_MENU")
    local playergender = IsPedMale(PlayerPedId()) and "male" or "female"

    local function applyPreview(datatable)
        if type(datatable) ~= "table" or not next(datatable) then return false end
        if CountPositiveClothingModels(datatable) == 0 then
            PlaySound("UNAFFORDABLE", "Ledger_Sounds")
            return false
        end
        -- Preview is non-persistent. The asset resolver validates every
        -- component for this ped, so an old gender flag is not a blocker.
        SelectedGender = playergender
        TriggerEvent("jrs_clothes:clotheitem", datatable, id, nil, nil, true)
        return true
    end

    -- The clothes come from the server's own list, never from the page.
    local cached = OutfitListCache and OutfitListCache[id]
    if cached and applyPreview(cached.clothes) then return end

    Callback.triggerServer('jrs_clothing:GetOutfit', function(datatable)
        applyPreview(datatable)
    end, id)
end)

-- Stop an eye-button preview: put the saved outfit back on (no DB write).
RegisterNUICallback("stopPreview", function(body, resultCallback)
    reply(resultCallback)
    if not ClothingUi.list or not throttle('stopPreview', 400) then return end
    RestoreCurrentClothesOnClose(true)
end)

RegisterNUICallback("equipOutfit", function(body, resultCallback)
    reply(resultCallback)
    body = asBody(body)
    if not ClothingUi.list then return end
    local id = validOutfitId(body.outfit)
    if not id or not throttle('equipOutfit', 600) then return end

    Callback.triggerServer('jrs_clothing:EquipOutfit', function(result, datatable, equippedId)
        if result == true and type(datatable) == 'table' and next(datatable) then
            OutfitPreviewActive = false
            TriggerEvent('jrs_clothes:clotheitem', datatable, equippedId or id)
            OpenOutfitListMenu(false)
            PlaySound('PURCHASE', 'Ledger_Sounds')
        else
            PlaySound('UNAFFORDABLE', 'Ledger_Sounds')
        end
    end, id)
end)

RegisterNUICallback("modifyOutfit", function(body, resultCallback)
    reply(resultCallback)
    body = asBody(body)
    if not ClothingUi.list then return end
    local id = validOutfitId(body.outfit)
    -- Price base comes from the server's own list, not from the page.
    if not id or OutfitPriceById[id] == nil or not throttle('modifyOutfit', 1500) then return end
    local price = OutfitPriceById[id]

    local playergender = IsPedMale(PlayerPedId()) and "male" or "female"
    Callback.triggerServer('jrs_clothing:GetOutfit', function(datatable, gender)
        if type(datatable) ~= "table" or not next(datatable) then
            PlaySound("UNAFFORDABLE", "Ledger_Sounds")
            return
        end
        if gender ~= "" and gender ~= playergender then
            PlaySound("UNAFFORDABLE", "Ledger_Sounds")
            return
        end
        if not ClothingUi.list then return end

        OutfitPrice = price
        SelectedGender = playergender
        TriggerEvent("jrs_clothes:clotheitem", datatable, id)
        Wait(500)
        OpenShopMenu(true, id)
    end, id)
end)

RegisterNUICallback("recoverOutfit", function(body, resultCallback)
    reply(resultCallback)
    body = asBody(body)
    if not ClothingUi.list then return end
    local id = validOutfitId(body.outfit)
    if not id or not throttle('recoverOutfit', 1200) then return end
    -- Price and name are decided by the server.
    Callback.triggerServer('jrs_clothing:GiveOutfit', function(result, clothes, appliedOutfitId)
        if result then
            if type(clothes) == 'table' then
                TriggerEvent("jrs_clothes:clotheitem", clothes, appliedOutfitId or id)
            end
            OpenOutfitListMenu(false)
            PlaySound("PURCHASE", "Ledger_Sounds")
        else
            PlaySound("UNAFFORDABLE", "Ledger_Sounds")
            if type(clothes) == 'string' then NotifyClothingSaveFailed(clothes) end
        end
    end, id)
end)

RegisterNUICallback("deleteOutfit", function(body, resultCallback)
    reply(resultCallback)
    body = asBody(body)
    if not ClothingUi.list then return end
    local id = validOutfitId(body.outfit)
    if not id or not throttle('deleteOutfit', 800) then return end
    Callback.triggerServer('jrs_clothing:DeleteOutfit', function(result)
        if result then
            ClothingRefreshOutfitList()
        else
            PlaySound("UNAFFORDABLE", "Ledger_Sounds")
        end
    end, id)
end)

RegisterNUICallback("renameOutfit", function(body, resultCallback)
    body = asBody(body)
    if not ClothingUi.list then return reply(resultCallback, { ok = false, error = "not_open" }) end
    local id = validOutfitId(body.outfit)
    local name = cleanName(body.name)
    if not id then return reply(resultCallback, { ok = false, error = "outfit_not_found" }) end
    if not name then return reply(resultCallback, { ok = false, error = "invalid_name" }) end
    if not throttle('renameOutfit', 800) then return reply(resultCallback, { ok = false, error = "save_busy" }) end
    Callback.triggerServer('jrs_clothing:RenameOutfit', function(ok, result)
        if ok then
            PlaySound("SELECT", "HUD_SHOP_SOUNDSET")
            reply(resultCallback, { ok = true, name = result })
            ClothingRefreshOutfitList()
        else
            PlaySound("UNAFFORDABLE", "Ledger_Sounds")
            reply(resultCallback, { ok = false, error = type(result) == 'string' and result or "save_failed" })
        end
    end, id, name)
end)

RegisterNUICallback("backToOutfitList", function(body, resultCallback)
    reply(resultCallback)
    if not ClothingUi.editor then return end
    SingleItemMode = false
    if CreatorMode == true then
        DeleteStudioLamps()
        CreatorLight = false
        ClothingUi.editor = false
        SendClothingNUIMessage({ type = "closeOutfitMenu" })
        PlaySound("INFO_HIDE", "HUD_SHOP_SOUNDSET")
        ContextualDataOn = false
        -- Release the clothing focus before opening barber so it cannot steal
        -- mouse focus back from the newly opened barber UI.
        SetNuiFocus(false, false)
        Wait(100)
        TriggerServerEvent('jrs_clothing:onboardingStage', 'barber')
        TriggerEvent('jrs_barber:OpenBarberMenuCreator')
    else
        -- Cancel/back from the item editor returns to the outfit list in the
        -- same fitting-room session instead of closing the whole shop.
        local shopName = CurrentShopName
        OpenShopMenu(false, nil, true)
        Wait(80)
        OpenOutfitListMenu(true, shopName, true)
    end
    CreatorMode = false
    PlaySound("BACK", "HUD_SHOP_SOUNDSET")
end)

-- ---------------------------------------------------------------------------
-- Live fitting-room helpers: clear everything / revert to owned / remove one cart line
-- ---------------------------------------------------------------------------
RegisterNUICallback("resetOutfit", function(body, resultCallback)
    reply(resultCallback)
    if not ClothingUi.editor then return end
    CancelClothingEdits()
    QueueClothingEdit("reset", function()
        local ped = PlayerPedId()

        -- Restore the original body state (bodies_upper/lower).
        if OldWearableCache then
            WearableCache = deepcopy(OldWearableCache)
            for category, value in pairs(WearableCache) do
                if isBodyCategory(category) and type(value) == 'table' and value.model then
                    if value.model == 0 then
                        local catHash = (category == "bodies_upper" and 0x0B3966C9 or 0x823687F5)
                        Citizen.InvokeNative(0xD710A5007C2AC539, ped, catHash, 0)
                        NativeUpdatePedVariation(ped)
                    elseif value.model > 0 then
                        if value.texture and value.texture.palette then
                            ChangeSkin(category, value.model, "variants", value.texture.palette, ped)
                        else
                            ChangeSkin(category, value.model, nil, nil, ped)
                        end
                    end
                end
            end
        end

        RemoveAllClothesExceptEssentials(ped)
        local gender = IsPedMale(ped) and "male" or "female"
        for k in pairs(ClothingAssets[gender]) do
            ClothesCache[k] = { model = 0, texture = 0 }
        end
        SendItemsSyncAll()
        CalculatePrice()
    end)
    PlaySound("UNAFFORDABLE", "Ledger_Sounds")
end)

function SendItemsSyncAll()
    local categories = {}
    for category in pairs(ClothingAssets[SelectedGender] or {}) do categories[#categories + 1] = category end
    SendItemsSync(categories)
end

-- Revert every changed piece to what the player already owns (nothing charged).
RegisterNUICallback("revertPreview", function(body, resultCallback)
    reply(resultCallback)
    if not ClothingUi.editor or not throttle('revertPreview', 400) then return end
    RevertPreviewChanges(nil)
    PlaySound("BACK", "HUD_SHOP_SOUNDSET")
end)

-- Take one line out of the cart: that category goes back to the owned piece.
RegisterNUICallback("cartRemove", function(body, resultCallback)
    reply(resultCallback)
    body = asBody(body)
    if not ClothingUi.editor then return end
    local category = body.category
    if not validCategory(category, false) or not throttle('cartRemove', 150) then return end
    RevertPreviewChanges({ category })
    PlaySound("BACK", "HUD_SHOP_SOUNDSET")
end)

-- ---------------------------------------------------------------------------
-- F1 wearable screen
-- ---------------------------------------------------------------------------
RegisterNUICallback("changeMyOutfitVar", function(body, resultCallback)
    reply(resultCallback)
    body = asBody(body)
    if not ClothingUi.wearable then return end
    local category = body.category
    local value = asInt(body.item, 0, 20000)
    if not validCategory(category, true) then return end
    QueueClothingEdit("mine:" .. category, function()
        if not WearableCache[category] then
            WearableCache[category] = { model = 0 }
        end
        if isBodyCategory(category) then
            if value then
                local ped = PlayerPedId()
                if value <= 1 then
                    WearableCache[category] = { model = 1 }
                    ReapplyBaseSkin(ped)
                    UpdateContextualDatas(0)
                else
                    local assetIndex = ResolveBodyAssetIndex(SelectedGender, category, value - 1)
                    if assetIndex then
                        local combinedValue = assetIndex + #WearableStates[SelectedGender][category]
                        WearableCache[category] = { model = combinedValue }
                        ChangeSkin(category, combinedValue)
                        UpdateContextualDatas(combinedValue, category)
                    end
                end
            end
        else
            ChangeWearable(category, value)
        end
    end)
end)

RegisterNUICallback("invertActiveCategory", function(body, resultCallback)
    reply(resultCallback)
    body = asBody(body)
    if not ClothingUi.wearable then return end
    local category = body.category
    if type(category) ~= 'string' or not ClothingConfig.Removecategories[category] then return end
    if not throttle('invertActiveCategory', 200) then return end
    for _, v in pairs(ClothingConfig.Removecategories[category]) do
        if ClothesCache[v] then
            TriggerEvent("jrs_clothes:itemclothes", v, ClothesCache[v].model, ClothesCache[v].texture)
        end
    end
    -- Dynamically refit body when garments are toggled in My Outfits.
    if ClothingConfig and ClothingConfig.SmartBodyFit ~= false and SmartBodyFit then
        CreateThread(function()
            Wait(150)
            SmartBodyFit(ClothesCache, PlayerPedId(), true)
        end)
    end
end)

RegisterNUICallback("saveMyOutfit", function(body, resultCallback)
    reply(resultCallback)
    body = asBody(body)
    if not ClothingUi.wearable or not throttle('saveMyOutfit', 800) then return end
    local outfitid = validOutfitId(body.outfitId) or '0'
    PlaySound("SELECT", "HUD_SHOP_SOUNDSET")
    if ClothingConfig and ClothingConfig.SmartBodyFit ~= false and SmartBodyFit then
        SmartBodyFit(ClothesCache, PlayerPedId(), true)
    end
    Callback.triggerServer('jrs_clothing:SaveWearable', function(result)
        if result then
            OldWearableCache = deepcopy(WearableCache)
        end
    end, outfitid, WearableCache)
end)

local function RestoreBodies(restore)
    local ped = PlayerPedId()
    for category, value in pairs(restore) do
        if isBodyCategory(category) and type(value) == 'table' then
            local gender = IsPedMale(ped) and "male" or "female"
            local stateCount = WearableStates[gender] and WearableStates[gender][category] and #WearableStates[gender][category] or 6
            if value.model and value.model == 0 then
                local catHash = (category == "bodies_upper" and 0x0B3966C9 or 0x823687F5)
                Citizen.InvokeNative(0xD710A5007C2AC539, ped, catHash, 0)
                NativeUpdatePedVariation(ped)
            elseif value.model and value.model > stateCount then
                if value.texture and value.texture.palette then
                    ChangeSkin(category, value.model, "variants", value.texture.palette, ped)
                else
                    ChangeSkin(category, value.model, nil, nil, ped)
                end
            else
                ReapplyBaseSkin(ped)
            end
        end
    end
end

RegisterNUICallback("resetMyOutfit", function(body, resultCallback)
    reply(resultCallback)
    if not ClothingUi.wearable or not throttle('resetMyOutfit', 800) then return end
    PlaySound("SELECT", "HUD_SHOP_SOUNDSET")
    CancelClothingEdits()
    QueueClothingEdit("reset", function()
        if OldWearableCache then
            WearableCache = deepcopy(OldWearableCache)
            RestoreBodies(WearableCache)
        else
            ReapplyBaseSkin(PlayerPedId())
        end
    end)
    Callback.triggerServer('jrs_clothing:GetCurrentClothes', function(datatable, id)
        if IsPedMale(PlayerPedId()) then SelectedGender = "male" else SelectedGender = "female" end
        if datatable then
            TriggerEvent("jrs_clothes:clotheitem", datatable, id)
        end
    end)
end)

RegisterNUICallback("isNaked", function(body, resultCallback)
    reply(resultCallback)
    body = asBody(body)
    if not editorOrWearableOpen() or not throttle('isNaked', 500) then return end
    local naked = body.naked
    if naked == "true" or naked == true then
        CancelClothingEdits()
        QueueClothingEdit("reset", function()
            RemoveAllClothesExceptEssentials(PlayerPedId())
        end)
        PlaySound("Amount_Increase", "HUD_Donate_Sounds")
    elseif naked == "false" or naked == false then
        Callback.triggerServer('jrs_clothing:GetCurrentClothes', function(datatable, id)
            if datatable then
                TriggerEvent("jrs_clothes:clotheitem", datatable, id)
            end
        end)
        PlaySound("Amount_Decrease", "HUD_Donate_Sounds")
    end
end)

RegisterNUICallback("closeMyOutfitMenu", function(body, resultCallback)
    reply(resultCallback)
    if OldWearableCache then
        -- Only re-apply bodies if there are unsaved changes to revert.
        local hasUnsavedChanges = false
        for category, value in pairs(OldWearableCache) do
            if isBodyCategory(category) and type(value) == 'table' and WearableCache[category] then
                if WearableCache[category].model ~= value.model then
                    hasUnsavedChanges = true
                    break
                end
                local currentTex = WearableCache[category].texture
                local oldTex = value.texture
                if type(currentTex) == "table" and type(oldTex) == "table" then
                    if currentTex.palette ~= oldTex.palette then hasUnsavedChanges = true break end
                elseif currentTex ~= oldTex then
                    hasUnsavedChanges = true
                    break
                end
            end
        end

        WearableCache = deepcopy(OldWearableCache)
        if hasUnsavedChanges then
            CancelClothingEdits()
            local restore = deepcopy(WearableCache)
            QueueClothingEdit("reset", function() RestoreBodies(restore) end)
        end
        OldWearableCache = nil
    end
    OpenWearableMenu(false)
end)

-- ---------------------------------------------------------------------------
-- Hands up pose (toggled by the Pose button of the view controls)
-- ---------------------------------------------------------------------------
local handsup = false
local handsupAnims = {
    { dict = "mech_loco_f@generic@reaction@handsup@unarmed@normal", anim = "loop" },
    { dict = "mech_loco_f@generic@reaction@handsup@unarmed@tough", anim = "loop" },
    { dict = "mech_loco_m@generic@reaction@handsup@unarmed@normal", anim = "loop" },
    { dict = "mech_loco_m@generic@reaction@handsup@unarmed@tough", anim = "loop" },
    { dict = "script_common@other@unapproved", anim = "guard_handsup_loop" },
    { dict = "script_proc@robberies@shop@strgen", anim = "handsup_register" },
}

RegisterNUICallback("handsup", function(body, resultCallback)
    reply(resultCallback)
    if not anyScreenOpen() or not throttle('handsup', 600) then return end
    if not handsup then
        handsup = true
        local pick = handsupAnims[math.random(1, #handsupAnims)]
        RequestAnimDict(pick.dict)
        local animDeadline = GetGameTimer() + 3000
        while not HasAnimDictLoaded(pick.dict) and GetGameTimer() < animDeadline do
            Citizen.Wait(0)
        end
        if not HasAnimDictLoaded(pick.dict) then
            handsup = false
            return
        end
        TaskPlayAnim(PlayerPedId(), pick.dict, pick.anim, 1.0, -1.0, -1, 25, 0, true, 0, false, 0, false)
    else
        handsup = false
        ClearPedTasks(PlayerPedId())
    end
end)

-- Called when the camera is killed (every screen closed): ends the pose and every eased view motion.
function ClothingPoseClear()
    if handsup then
        handsup = false
        ClearPedTasks(PlayerPedId())
    end
end

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    if type(ClothingViewStopAll) == 'function' then ClothingViewStopAll('resource_stop') end
    if handsup then ClearPedTasks(PlayerPedId()) end
    OutfitSaveRequestPending = false
    PendingOutfitSave = nil
end)
