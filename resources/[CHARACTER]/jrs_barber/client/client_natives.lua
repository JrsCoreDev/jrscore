-- jrs_barber: natives domain.
local Runtime = JRSBarber.Client

------------ NATIVE AND BASICS ----------------

function ReequipAllhairstyle(ped, hairstyleComponents)
    local gender
    if IsPedMale(ped) then gender = "male" else gender = "female" end

    -- Selector preview peds can be loaded at the same time.  Use the supplied
    -- character data when present instead of the shared player editor cache.
    local components = hairstyleComponents or BarberHairCache
    if type(components) ~= "table" then return end

    for category, data in pairs(components) do
        -- Categories that are not barber assets (eye colour, or a stale entry
        -- from an older save) must be skipped instead of indexing nil and
        -- aborting the whole re-equip.
        local categoryAssets = BarberAssets[gender] and BarberAssets[gender][category]
        local modelIndex = type(data) == "table" and tonumber(data.model) or 0
        if modelIndex > 0 and type(categoryAssets) == "table" and categoryAssets[modelIndex] then
            local asset = categoryAssets[modelIndex]
            local drawable = asset.drawable
            if drawable then
                local varIdx = 1
                if type(data.texture) == "table" then
                    varIdx = tonumber(data.texture.palette or data.texture.model) or 1
                else
                    varIdx = tonumber(data.texture) or 1
                end
                if varIdx < 1 then varIdx = 1 end

                local variants = type(asset.variants) == "table" and asset.variants or {}
                local selectedVariant = variants[varIdx] or variants[1]
                if selectedVariant then
                    local albedo = selectedVariant.albedo
                    local normal = selectedVariant.normal
                    local material = selectedVariant.material
                    local palette = selectedVariant.palette
                    local vt = type(selectedVariant.tint) == "table" and selectedVariant.tint or {}
                    local tint0 = 0
                    local tint1 = 0
                    local tint2 = 0

                    if Runtime.BarberUsesHairTintPalette(category) then
                        palette = `metaped_tint_hair`
                        if type(data.texture) == "table" then
                            -- No saved colour = black, exactly like jrs_character's
                            -- loader, so the barber never shows a different colour.
                            local baseTint = tonumber(data.texture.tint0) or BARBER_DEFAULT_HAIR_TINT
                            tint0 = baseTint
                            tint1 = tonumber(data.texture.tint1) or baseTint
                            tint2 = tonumber(data.texture.tint2) or baseTint
                        else
                            local baseTint = BARBER_DEFAULT_HAIR_TINT
                            tint0 = baseTint
                            tint1 = baseTint
                            tint2 = baseTint
                        end
                    else
                        tint0 = tonumber(type(data.texture) == "table" and (data.texture.tint0 or vt[1]) or vt[1]) or 0
                        tint1 = tonumber(type(data.texture) == "table" and (data.texture.tint1 or vt[2]) or vt[2]) or 0
                        tint2 = tonumber(type(data.texture) == "table" and (data.texture.tint2 or vt[3]) or vt[3]) or 0
                    end

                    UpdateCustomhairstyle(ped, drawable, albedo, normal, material, palette, tint0, tint1, tint2)
                end
            else
                -- Non-drawable component (e.g. beard hashes)
                local varIdx = 1
                if type(data.texture) == "table" then
                    varIdx = tonumber(data.texture.model or data.texture.palette) or 1
                else
                    varIdx = tonumber(data.texture) or 1
                end
                if varIdx < 1 then varIdx = 1 end

                local selectedVariant = asset[varIdx] or asset[1]
                if selectedVariant and selectedVariant.hash then
                    Runtime.BarberNativeSetPedComponentEnabled(ped, selectedVariant.hash, false, true, true)
                    Runtime.BarberNativeUpdatePedVariation(ped)

                    if type(data.texture) == "table" and (data.texture.tint0 or data.texture.tint1 or data.texture.tint2) then
                        local catHash = (category == "beard") and -134124598 or (type(category) == "number" and category or joaat(category))
                        local componentDeadline = GetGameTimer() + 1500
                        local componentIndex = BarberGetComponentIndexByCategory(ped, catHash)
                        while componentIndex == -1 and GetGameTimer() < componentDeadline do
                            Wait(0)
                            componentIndex = BarberGetComponentIndexByCategory(ped, catHash)
                        end
                        if componentIndex ~= -1 then
                            local d, albedo, normal, material = BarberGetMetaPedAssetGuids(ped, componentIndex)
                            local palette = `metaped_tint_hair`
                            local baseTint = tonumber(data.texture.tint0) or 0
                            local tint0 = baseTint
                            local tint1 = tonumber(data.texture.tint1) or baseTint
                            local tint2 = tonumber(data.texture.tint2) or baseTint
                            UpdateCustomhairstyle(ped, d, albedo, normal, material, palette, tint0, tint1, tint2)
                        end
                    end
                end
            end
        end
    end
end

function BarberGetComponentIndexByCategory(ped, category)
    local numComponents = Runtime.BarberGetNumComponentsInPed(ped)
    for i = 0, numComponents - 1, 1 do
        local componentCategory = Runtime.BarberGetCategoryOfComponentAtIndex(ped, i)
        if componentCategory == category then
            return i
        end
    end
    return -1
end

function Runtime.BarberNativeSetPedComponentEnabled(ped, componentHash, immediately, isMp)
    if not ped or ped == 0 or not DoesEntityExist(ped) or not componentHash then return false end
    Citizen.InvokeNative(0xD3A7B003ED343FD9, ped, componentHash, immediately == true, isMp ~= false, true)
    Runtime.BarberNativeFixMeshIssues(ped)
    Runtime.BarberNativeUpdatePedVariation(ped)
    return true
end

function Runtime.BarberNativeFixMeshIssues(ped, categoryHash)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return end
    Citizen.InvokeNative(0x59BD177A1A48600A, ped, 1)
end

function Runtime.BarberSetMetaPedTag(ped, drawable, albedo, normal, material, palette, tint0, tint1, tint2)
    Citizen.InvokeNative(0xBC6DF00D7A4A6819, ped, drawable, albedo, normal, material, palette, tint0, tint1, tint2)
end

function Runtime.BarberUpdatePedVariation(ped)
    Citizen.InvokeNative(0xAAB86462966168CE, ped, true)                           -- UNKNOWN "Fixes outfit"- always paired with _UPDATE_PED_VARIATION
    Citizen.InvokeNative(0xCC8CA3E88256E58F, ped, false, true, true, true, false) -- _UPDATE_PED_VARIATION
end

function BarberGetMetaPedAssetGuids(ped, index)
    return Citizen.InvokeNative(0xA9C28516A6DC9D56, ped, index, Citizen.PointerValueInt(), Citizen.PointerValueInt(),
        Citizen.PointerValueInt(), Citizen.PointerValueInt())
end

function Runtime.BarberGetMetaPedAssetTint(ped, index)
    return Citizen.InvokeNative(0xE7998FEC53A33BBE, ped, index, Citizen.PointerValueInt(), Citizen.PointerValueInt(),
        Citizen.PointerValueInt(), Citizen.PointerValueInt())
end


-- ---------------------------------------------------------------------------
-- Eye colour
-- The eye colour is a MetaPed shop item hash, not a barber asset, so it does
-- not live in BarberAssets. It is applied with _APPLY_SHOP_ITEM_TO_PED, exactly
-- as jrs_character's creator does, and is carried through BarberHairCache.eyes
-- as a 1-based index into the shared Eyes table so it saves, prices and
-- restores with the rest of the barber data.
-- ---------------------------------------------------------------------------

function Runtime.BarberEyeList(ped)
    local key = IsPedMale(ped or PlayerPedId()) and "Male" or "Female"
    local list = type(Eyes) == "table" and Eyes[key] or nil
    return type(list) == "table" and list or {}, key
end

function BarberEyeCount(ped)
    return #(Runtime.BarberEyeList(ped))
end

function BarberClampEyeIndex(value, ped)
    local count = BarberEyeCount(ped)
    if count <= 0 then return 0 end
    value = math.floor(tonumber(value) or 0)
    if value < 1 then return 1 end
    if value > count then return count end
    return value
end

function BarberApplyEyeColour(ped, index)
    ped = ped or PlayerPedId()
    if not ped or ped == 0 or not DoesEntityExist(ped) then return false end

    -- Index 0 means "this character has no stored eye colour". Clamping it up
    -- to 1 here would silently repaint every ped that never chose one.
    if (tonumber(index) or 0) < 1 then return false end

    local list = Runtime.BarberEyeList(ped)
    local hash = tonumber(list[BarberClampEyeIndex(index, ped)])
    if not hash then return false end

    -- Both passes are required: the first registers the item, the second
    -- commits it to the rendered head.
    Citizen.InvokeNative(0xD3A7B003ED343FD9, ped, hash, false, false, false)
    Citizen.InvokeNative(0xD3A7B003ED343FD9, ped, hash, false, true, false)
    Runtime.BarberUpdatePedVariation(ped)
    return true
end

-- Reads the index the player currently has stored, falling back to whatever
-- characters.skinPlayer holds so an existing character keeps their eyes.
function BarberResolveEyeIndex(cache, ped)
    local stored = type(cache) == "table" and type(cache.eyes) == "table"
        and tonumber(cache.eyes.model) or nil
    if stored and stored > 0 then return BarberClampEyeIndex(stored, ped) end
    return 0
end

function BarberSetEyeCache(cache, index)
    if type(cache) ~= "table" then return cache end
    index = BarberClampEyeIndex(index)
    if index <= 0 then
        cache.eyes = nil
    else
        cache.eyes = { model = index, texture = 0 }
    end
    return cache
end

function UpdateCustomhairstyle(playerPed, drawable, albedo, normal, material, palette, tint0, tint1, tint2)
    local deadline = GetGameTimer() + 2000
    while not Runtime.BarberNativeHasPedComponentLoaded(playerPed) and GetGameTimer() < deadline do
        Wait(0)
    end
    -- This only waits for the PREVIOUS component change (if any) to finish
    -- streaming before touching the ped again - it is not a check on whether
    -- THIS drawable can be applied. Bailing out here on a slow/cold cache used
    -- to skip BarberSetMetaPedTag/BarberUpdatePedVariation entirely and just
    -- return false (which every caller discards), so the moustache/beard the
    -- player picked would silently never appear. Proceed regardless, same as
    -- BarberNativeUpdatePedVariation below already does after its own
    -- identical bounded wait.
    local playerPed = playerPed
    local _drawable = tonumber(drawable)
    local _albedo = tonumber(albedo)
    local _normal = tonumber(normal)
    local _material = tonumber(material)
    local _palette = tonumber(palette)
    local _tint0 = tonumber(tint0)
    local _tint1 = tonumber(tint1)
    local _tint2 = tonumber(tint2)
    Runtime.BarberSetMetaPedTag(playerPed, _drawable, _albedo, _normal, _material, _palette, _tint0, _tint1, _tint2)
    Runtime.BarberUpdatePedVariation(playerPed)
end

function Runtime.BarberNativeUpdatePedVariation(ped)
    Citizen.InvokeNative(0x704C908E9C405136, ped)
    Citizen.InvokeNative(0xAAB86462966168CE, ped, true) -- UNKNOWN "Fixes outfit"- always paired with _UPDATE_PED_VARIATION
    Citizen.InvokeNative(0xCC8CA3E88256E58F, ped, false, true, true, true, false)
    local deadline = GetGameTimer() + 2000
    while not Runtime.BarberNativeHasPedComponentLoaded(ped) and GetGameTimer() < deadline do
        Wait(1)
    end
end

function Runtime.BarberGetNumComponentsInPed(ped)
    return Citizen.InvokeNative(0x90403E8107B60E81, ped, Citizen.ResultAsInteger())
end

function Runtime.BarberGetCategoryOfComponentAtIndex(ped, componentIndex)
    return Citizen.InvokeNative(0x9b90842304c938a7, ped, componentIndex, 0, Citizen.ResultAsInteger())
end

function Runtime.BarberNativeHasPedComponentLoaded(ped)
    return Citizen.InvokeNative(0xA0BC8FAED8CFEB3C, ped)
end

function Runtime.BarberGetCategoriesEquipped(ped)
    local equiped = {}
    local numComponent = Runtime.BarberGetNumComponentsInPed(ped) or 0
    for index = 0, numComponent - 1 do
        --Get current component
        local category = Runtime.BarberGetCategoryOfComponentAtIndex(ped, index)
        equiped[category] = {
            index = index,
        }
        if category == `neckwear` then
            equiped[`neckerchiefs`] = equiped[category]
            equiped[`neckerchiefs`].category = "neckerchiefs"
        elseif category == `neckerchiefs` then
            equiped[`neckwear`] = equiped[category]
            equiped[`neckwear`].category = "neckwear"
        end
    end
    --clear cached value
    local component = equiped
    return component
end

function Runtime.BarberGetHashFromString(value)
    if type(value) == "string" then
        local number = tonumber(value)
        if number then return number end
        return joaat(value)
    end
    return value
end

-- Recursive table duplicate (keys, values and metatables are duplicated; shared
-- and self-referencing tables are duplicated once and re-linked).
function BarberDeepcopy(root)
    local done = {}
    local function clone(value)
        if type(value) ~= 'table' then return value end
        local existing = done[value]
        if existing then return existing end
        local out = {}
        done[value] = out
        for k, v in next, value, nil do
            out[clone(k)] = clone(v)
        end
        local meta = getmetatable(value)
        if meta ~= nil then setmetatable(out, clone(meta)) end
        return out
    end
    return clone(root)
end

function GetHead(ped)
    local numComponents = Runtime.BarberGetNumComponentsInPed(ped)
    for i = 0, numComponents - 1, 1 do
        local componentCategory = Runtime.BarberGetCategoryOfComponentAtIndex(ped, i)
        if componentCategory == `heads` then
            local shopitem = GetShopItemComponentAtIndex(ped, i, true)
            return shopitem
        end
    end
end

function CaptureCurrentJRSBarber(ped)
    ped = ped or PlayerPedId()
    local gender = IsPedMale(ped) and 'male' or 'female'
    local assets = BarberAssets and BarberAssets[gender]
    if type(assets) ~= 'table' then return {} end

    local captured = {}
    for category, models in pairs(assets) do
        if type(models) == 'table' then
            local categoryHash = category == 'beard' and -134124598 or joaat(category)
            local componentIndex = BarberGetComponentIndexByCategory(ped, categoryHash)
            if componentIndex and componentIndex >= 0 then
                local equippedHash = GetShopItemComponentAtIndex(ped, componentIndex, true)
                local drawable, albedo, normal, material = BarberGetMetaPedAssetGuids(ped, componentIndex)
                for modelIndex, modelData in pairs(models) do
                    if type(modelIndex) == 'number' and type(modelData) == 'table' then
                        if modelData.drawable and tonumber(modelData.drawable) == tonumber(drawable) then
                            for variantIndex, variant in pairs(modelData.variants or {}) do
                                if type(variantIndex) == 'number' and type(variant) == 'table'
                                    and tonumber(variant.albedo) == tonumber(albedo)
                                    and tonumber(variant.normal) == tonumber(normal)
                                    and tonumber(variant.material) == tonumber(material) then
                                    local _, tint0, tint1, tint2 = Runtime.BarberGetMetaPedAssetTint(ped, componentIndex)
                                    captured[category] = {
                                        model = modelIndex,
                                        texture = { palette = variantIndex, model = variantIndex, tint0 = tint0 or 0, tint1 = tint1 or 0, tint2 = tint2 or 0 }
                                    }
                                    break
                                end
                            end
                        else
                            for textureIndex, variant in pairs(modelData) do
                                if type(textureIndex) == 'number' and type(variant) == 'table'
                                    and tonumber(variant.hash) == tonumber(equippedHash) then
                                    captured[category] = { model = modelIndex, texture = textureIndex }
                                    break
                                end
                            end
                        end
                    end
                    if captured[category] then break end
                end
            end
        end
    end
    return captured
end

function Runtime.ConvertLegacyJRSOverlays(skin)
    return BarberCore.ConvertLegacyOverlays(skin)
end

