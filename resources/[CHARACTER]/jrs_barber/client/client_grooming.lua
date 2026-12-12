-- jrs_barber: grooming domain.
local Runtime = JRSBarber.Client

local BarberLamp = nil
local BarberLamp2 = nil
local BarberLightToken = 0
local BarberCreatorLight = false

local function DeleteBarberLamps()
    if BarberLamp and DoesEntityExist(BarberLamp) then DeleteObject(BarberLamp) end
    if BarberLamp2 and DoesEntityExist(BarberLamp2) then DeleteObject(BarberLamp2) end
    BarberLamp, BarberLamp2 = nil, nil
end

local function CreateBarberLamp(model, ped, lightCoords, offset)
    local lamp = CreateObject(model, lightCoords.x, lightCoords.y, lightCoords.z, false, true, true)
    if not lamp or lamp == 0 then return nil end
    SetEntityLightsEnabled(lamp, true)
    SetLightsTypeForEntity(lamp, 20)
    SetLightsColorForEntity(lamp, 255, 200, 170)
    SetLightsIntensityForEntity(lamp, 0.0)
    AttachEntityToEntity(lamp, ped, GetEntityBoneIndexByName(ped, 'skel_head'),
        offset[1], offset[2], offset[3], offset[4], offset[5], offset[6], false, false, false, false, 0, false)
    SetEntityAlpha(lamp, 0, false)
    return lamp
end

-- Two invisible light emitters follow the head while the editor is open.
-- BarberCreatorLight is the "on" flag; every exit path (turned off mid-setup,
-- resource stop, session end) deletes the objects through the token check.
function BarberLight()
    if BarberLamp ~= nil or BarberLamp2 ~= nil or BarberCreatorLight then return end
    BarberLightToken = BarberLightToken + 1
    local token = BarberLightToken
    BarberCreatorLight = true

    CreateThread(function()
        local ped = PlayerPedId()
        Wait(1000)
        if token ~= BarberLightToken or not BarberCreatorLight then return end

        local lampModel = GetHashKey("p_lamphanging06x")
        RequestModel(lampModel)
        local modelDeadline = GetGameTimer() + 4000
        while not HasModelLoaded(lampModel) and GetGameTimer() < modelDeadline do Wait(0) end
        if not HasModelLoaded(lampModel) or token ~= BarberLightToken or not BarberCreatorLight then
            if token == BarberLightToken then BarberCreatorLight = false end
            return
        end

        local lightCoords = GetOffsetFromEntityInWorldCoords(ped, 1.2, 1.2, 0.5)
        BarberLamp = CreateBarberLamp(lampModel, ped, lightCoords, { -1.4, 1.3, 1.5, -36.0, -29.0, 21.0 })
        BarberLamp2 = CreateBarberLamp(lampModel, ped, lightCoords, { 1.0, -1.1, 1.3, 22.0, 39.0, -10.0 })
        SetModelAsNoLongerNeeded(lampModel)

        local function intensities()
            local hour = GetClockHours()
            if hour >= 6 and hour <= 20 then return 800.0, 700.0 end
            return 100.0, 60.0
        end

        -- fade in over ~500 ms
        local f1, f2 = intensities()
        for i = 1, 10 do
            if token ~= BarberLightToken or not BarberCreatorLight then break end
            if BarberLamp then SetLightsIntensityForEntity(BarberLamp, (i / 10) * f1) end
            if BarberLamp2 then SetLightsIntensityForEntity(BarberLamp2, (i / 10) * f2) end
            Wait(50)
        end

        while token == BarberLightToken and BarberCreatorLight do
            f1, f2 = intensities()
            if BarberLamp and DoesEntityExist(BarberLamp) then
                SetLightsIntensityForEntity(BarberLamp, f1)
                UpdateLightsOnEntity(BarberLamp)
            end
            if BarberLamp2 and DoesEntityExist(BarberLamp2) then
                SetLightsIntensityForEntity(BarberLamp2, f2)
                UpdateLightsOnEntity(BarberLamp2)
            end
            Wait(250)
        end

        if token == BarberLightToken then DeleteBarberLamps() end
    end)
end

function BarberLightOff()
    BarberCreatorLight = false
    BarberLightToken = BarberLightToken + 1
    DeleteBarberLamps()
end

function BarberPlaySound(action, soundset)
    PlaySoundFrontend(action, soundset, true, 0)
end

function CaptureBarberHeadwear(ped)
    ped = ped or PlayerPedId()
    local snapshot = {}
    local categories = { 'hats', 'hat_accessories' }
    for _, name in ipairs(categories) do
        local categoryHash = Runtime.BarberGetHashFromString(name)
        local index = BarberGetComponentIndexByCategory(ped, categoryHash)
        if index and index >= 0 then
            local shopHash = GetShopItemComponentAtIndex(ped, index, true)
            local drawable, albedo, normal, material = BarberGetMetaPedAssetGuids(ped, index)
            local palette, tint0, tint1, tint2 = Runtime.BarberGetMetaPedAssetTint(ped, index)
            snapshot[#snapshot + 1] = {
                category = name,
                shopHash = tonumber(shopHash) or 0,
                drawable = tonumber(drawable) or 0,
                albedo = tonumber(albedo) or 0,
                normal = tonumber(normal) or 0,
                material = tonumber(material) or 0,
                palette = tonumber(palette) or 0,
                tint0 = tonumber(tint0) or 0,
                tint1 = tonumber(tint1) or 0,
                tint2 = tonumber(tint2) or 0,
            }
        end
    end
    return snapshot
end

function RestoreBarberHeadwear(ped, snapshot)
    ped = ped or PlayerPedId()
    if type(snapshot) ~= 'table' or #snapshot == 0 then return true end
    for _, item in ipairs(snapshot) do
        if tonumber(item.shopHash) and tonumber(item.shopHash) ~= 0 then
            Runtime.BarberNativeSetPedComponentEnabled(ped, tonumber(item.shopHash), false, true)
        elseif tonumber(item.drawable) and tonumber(item.drawable) ~= 0 then
            Runtime.BarberSetMetaPedTag(
                ped,
                tonumber(item.drawable) or 0,
                tonumber(item.albedo) or 0,
                tonumber(item.normal) or 0,
                tonumber(item.material) or 0,
                tonumber(item.palette) or 0,
                tonumber(item.tint0) or 0,
                tonumber(item.tint1) or 0,
                tonumber(item.tint2) or 0
            )
        end
    end
    Runtime.BarberNativeUpdatePedVariation(ped)
    return true
end

function RemoveAllBarber(ped, removeHeadwear)
    local equipped = Runtime.BarberGetCategoriesEquipped(ped)
    local toremove = {
        hair = true,
        beard = true,
        beards_chin = true,
        beards_chops = true,
        beards_mustache = true,
        beards_complete = true,
        hair_bonnet = true,
    }
    if removeHeadwear == true then
        toremove.hats = true
        toremove.hat_accessories = true
    end

    for category in pairs(equipped) do
        for name in pairs(toremove) do
            if category == Runtime.BarberGetHashFromString(name) then
                Citizen.InvokeNative(0xD710A5007C2AC539, ped, category, 0)
                break
            end
        end
    end

    Runtime.BarberNativeUpdatePedVariation(ped)
end

function Runtime.BarberUsesHairTintPalette(category)
    category = tostring(category or "")
    return category == "hair" or category == "hairstabble" or category == "hair_bonnet"
        or category == "beard" or category == "beardstabble" or category == "beards_complete"
        or category == "beards_chin" or category == "beards_chops" or category == "beards_mustache"
end

-- Tint 0 of metaped_tint_hair = Jet Black, the same fallback jrs_character uses.
-- An asset variant's own tint values belong to that variant's palette; read
-- through metaped_tint_hair they land on random greys and whites.
BARBER_DEFAULT_HAIR_TINT = 0

local function BarberKeptTint(category)
    local entry = BarberHairCache and BarberHairCache[category]
    local tex = type(entry) == "table" and entry.texture
    return type(tex) == "table" and tonumber(tex.tint0) or nil
end

function BarberChange(id, category, change_type, value)
    if change_type ~= "model" or (category ~= "hair" and category ~= "beard") then return false end
    id = tonumber(id) or 0
    local ped = BarberMannequinPed or PlayerPedId()
    local gender = IsPedMale(ped) and "male" or "female"

    if not BarberHairCache then BarberHairCache = {} end
    if type(BarberHairCache[category]) ~= "table" then
        BarberHairCache[category] = { model = 0, texture = 0 }
    end

    if id < 1 then
        if category == "cloaks" or category == "ponchos" or category == "capes" then
            local categories = { "cloaks", "ponchos", "capes" }
            for k, v in pairs(categories) do
                Citizen.InvokeNative(0xD710A5007C2AC539, ped, v, 0)
                Citizen.InvokeNative(0xD710A5007C2AC539, ped, GetHashKey(v), 0)
                local hexHash = tostring(v):match("0x[%x]+")
                local decimalHash = tonumber(hexHash)
                if decimalHash then Citizen.InvokeNative(0xD710A5007C2AC539, ped, decimalHash, 0) end
                if hexHash then Citizen.InvokeNative(0xD710A5007C2AC539, ped, hexHash, true) end
                Runtime.BarberNativeUpdatePedVariation(ped)
            end
        elseif category == "beard" then
            Citizen.InvokeNative(0xD710A5007C2AC539, ped, 0xF8016BCA, 0)
            Citizen.InvokeNative(0xD710A5007C2AC539, ped, 0xF7FE5F2A, 0)
            Runtime.BarberNativeUpdatePedVariation(ped)
        elseif category == "hair" then
            Citizen.InvokeNative(0xD710A5007C2AC539, ped, 0x864B03AE, 0)
            Runtime.BarberNativeUpdatePedVariation(ped)
        else
            Citizen.InvokeNative(0xD710A5007C2AC539, ped, category, 0)
            Citizen.InvokeNative(0xD710A5007C2AC539, ped, GetHashKey(category), 0)
            local hexHash = tostring(category):match("0x[%x]+")
            local decimalHash = tonumber(hexHash)
            if decimalHash then Citizen.InvokeNative(0xD710A5007C2AC539, ped, decimalHash, 0) end
            if hexHash then Citizen.InvokeNative(0xD710A5007C2AC539, ped, hexHash, true) end
            Runtime.BarberNativeUpdatePedVariation(ped)
        end
        BarberHairCache[category].model = 0
        BarberHairCache[category].texture = 0
        return true
    end

    local genderAssets = BarberAssets and BarberAssets[gender]
    local categoryAssets = genderAssets and genderAssets[category]
    local asset = categoryAssets and categoryAssets[id]
    if not asset then return false end

    if change_type == "model" then
        local keptTint = BarberKeptTint(category)
        BarberHairCache[category].model = id
        if asset.drawable then
            if category == "beard" then
                Citizen.InvokeNative(0xD710A5007C2AC539, ped, 0xF7FE5F2A, 0)
            end
            local variants = type(asset.variants) == "table" and asset.variants or {}
            local firstVariant = variants[1] or {}
            local drawable = asset.drawable
            local albedo = firstVariant.albedo
            local normal = firstVariant.normal
            local material = firstVariant.material
            local palette = firstVariant.palette
            local vt = type(firstVariant.tint) == "table" and firstVariant.tint or {}
            local tint0 = tonumber(firstVariant.tint0 or vt[1]) or 0
            local tint1 = tonumber(firstVariant.tint1 or vt[2]) or 0
            local tint2 = tonumber(firstVariant.tint2 or vt[3]) or 0

            if Runtime.BarberUsesHairTintPalette(category) then
                palette = `metaped_tint_hair`
                -- Keep the colour already chosen for this category, else black.
                tint0 = keptTint or BARBER_DEFAULT_HAIR_TINT
                tint1 = tint0
                tint2 = tint0
            end

            BarberHairCache[category].texture = {
                palette = 1,
                tint0 = tint0,
                tint1 = tint1,
                tint2 = tint2,
            }

            UpdateCustomhairstyle(ped, drawable, albedo, normal, material, palette, tint0, tint1, tint2)
        else
            if category == "beard" then
                Citizen.InvokeNative(0xD710A5007C2AC539, ped, 0xF8016BCA, 0)
            end
            local tint = keptTint or BARBER_DEFAULT_HAIR_TINT
            BarberHairCache[category].texture = { model = 1, tint0 = tint, tint1 = tint, tint2 = tint }
            local firstVariant = asset[1]
            if firstVariant and firstVariant.hash then
                Runtime.BarberNativeSetPedComponentEnabled(ped, firstVariant.hash, false, true, true)
                Runtime.BarberNativeUpdatePedVariation(ped)
            end
        end
    end
    return true
end

RegisterNetEvent('jrs_barber:clotheitem')
AddEventHandler('jrs_barber:clotheitem', function(hairstyleComponents, outfitid, overlay, target, charid, previewOnly)
    if type(hairstyleComponents) ~= 'table' then return end
    if target ~= nil and (type(target) ~= 'number' or not DoesEntityExist(target)) then return end
    charid = tonumber(charid)
    Citizen.CreateThread(function()
        local _Target = target or PlayerPedId()
        local gender
        if IsPedMale(_Target) then gender = "male" else gender = "female" end
        BarberHairCache = type(hairstyleComponents) == "table" and BarberDeepcopy(hairstyleComponents) or {}
        for k, v in pairs(BarberAssets[gender] or {}) do
            if BarberHairCache[k] == nil then
                BarberHairCache[k] = { model = 0, texture = 0 }
            end
        end
        Callback.triggerServer("jrs_barber:GetCurrentOverlays", function(makeup, permanent)
            makeup = type(makeup) == "table" and makeup or {}
            permanent = type(permanent) == "table" and permanent or {}
            BarberActualAlbedo = nil
            Callback.triggerServer("jrs_barber:GetCharSkinTone", function(result)
                BarberActualAlbedo = result
            end, IsPedMale(_Target), charid)
            WaitForBarberAlbedo(_Target, 5000)
            if GetHead(_Target) ~= 0 then
                if overlay == false then
                    Runtime.RemoveOverlays(_Target)
                    BarberOverlayLayers = BarberDeepcopy(BarberBaseOverlay)
                    for k, v in pairs(BarberOverlayLayers) do
                        for key, value in pairs(makeup) do
                            if v.name == value.name then
                                -- Replace direct assignment with field updates
                                for field, val in pairs(value) do
                                    BarberOverlayLayers[k][field] = val
                                end
                            end
                        end
                        for key, value in pairs(permanent) do
                            if v.name == value.name then
                                -- Replace direct assignment with field updates
                                for field, val in pairs(value) do
                                    BarberOverlayLayers[k][field] = val
                                end
                            end
                        end
                    end
                end
            end
            local canloadhair = false
            for k, v in pairs(BarberHairCache) do
                if type(v) == "table" and (tonumber(v.model) or 0) > 0 then
                    canloadhair = true
                    break
                end
            end
            if canloadhair then
                RemoveAllBarber(_Target)
                ReequipAllhairstyle(_Target, BarberHairCache)
            end

            -- Eye colour is independent of hair: a bald character must still get
            -- their saved eyes back, so this sits outside the canloadhair gate.
            local eyeIndex = BarberResolveEyeIndex(BarberHairCache, _Target)
            if eyeIndex > 0 then BarberApplyEyeColour(_Target, eyeIndex) end

            if GetHead(_Target) ~= 0 then
                for k, v in pairs(BarberOverlayLayers) do
                    if v.visibility > 0 then
                        UpdateOverlay(_Target)
                        break
                    end
                end
            end

            -- Nothing is written back from here any more: purchases persist on
            -- the server (jrs_barber:Purchase), so applying a look is cosmetic.
        end, charid)
    end)
end)




