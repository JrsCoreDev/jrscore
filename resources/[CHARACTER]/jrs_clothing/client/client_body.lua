-- jrs_clothing: body domain.
local Runtime = JRSClothing.Client

function ChangeSkin(cat, value, change_type, variant_value, target)
    local category = cat
    local gender = "female"
    local ped = target or PlayerPedId()
    if IsPedMale(ped) then gender = "male" end

    local valNum = tonumber(value)
    if not valNum or not WearableStates[gender] or not WearableStates[gender][category] then return end
    value = valNum
    if valNum == 0 then
        if not WearableCache[category] then
            WearableCache[category] = {}
        end
        WearableCache[category].model = 0
        WearableCache[category].texture = nil
        ClothesCache[category] = { model = 0 }
        local catHash = (category == "bodies_upper" and 0x0B3966C9 or 0x823687F5)
        Citizen.InvokeNative(0xD710A5007C2AC539, ped, catHash, 0)
        NativeUpdatePedVariation(ped)
        return
    end

    -- Gestion du modèle de base et des variantes
    if value > #WearableStates[gender][category] then
        local drawable, albedo, normal, material, palette, tint0, tint1, tint2

        -- Initialisation de la texture si pas de change_type spécifié
        if not change_type then
            if not WearableCache[category] then
                WearableCache[category] = {}
            end
            WearableCache[category].model = value
            WearableCache[category].texture = nil
            value = value - #WearableStates[gender][category]
            -- ClothesCache[category].texture = {}
            -- ClothesCache[category].texture.palette = 1
            -- Vérifier que l'item existe dans ClothingAssets
            if not ClothingAssets[gender][category] or not ClothingAssets[gender][category][value] then
                return
            end
            drawable = ClothingAssets[gender][category][value].drawable
            local variantAlbedo = ClothingAssets[gender][category][value].variants
                and ClothingAssets[gender][category][value].variants[1]
                and ClothingAssets[gender][category][value].variants[1].albedo
            local trusted = Runtime.TrustedSkinAlbedo(ped, category)
                or (baseskin and baseskin[category .. "_albedo"] ~= 0 and baseskin[category .. "_albedo"])
            if trusted then
                albedo = trusted
            elseif ped == PlayerPedId() then
                -- never paint the player's body with the NPC's own skin
                -- (corpse/dirty textures) - keep the MP body instead.
                Runtime.RestorePlayerBaseBody(ped, category)
                return
            elseif variantAlbedo and variantAlbedo ~= 0 then
                albedo = variantAlbedo
            else
                albedo = AlbedoData[gender] and AlbedoData[gender][category] and AlbedoData[gender][category][1] or 0
            end
            if not ClothingAssets[gender][category][value].variants or not ClothingAssets[gender][category][value].variants[1] then
                local fallbackIndex = ResolveBodyAssetIndex and ResolveBodyAssetIndex(gender, category, 1)
                if not fallbackIndex or not ClothingAssets[gender][category][fallbackIndex] then
                    return
                end
                value = fallbackIndex
                WearableCache[category].model = #WearableStates[gender][category] + fallbackIndex
                drawable = ClothingAssets[gender][category][value].drawable
            end
            normal = ClothingAssets[gender][category][value].variants[1].normal
            material = ClothingAssets[gender][category][value].variants[1].material
        else
            -- Gestion des variations de texture
            value = value - #WearableStates[gender][category]
            -- Vérifier que l'item existe dans ClothingAssets
            if not ClothingAssets[gender][category] or not ClothingAssets[gender][category][value] then
                return
            end
            drawable = ClothingAssets[gender][category][value].drawable
            WearableCache[category] = WearableCache[category] or { model = value + #WearableStates[gender][category] }
            if type(WearableCache[category].texture) ~= "table" then
                WearableCache[category].texture = {}
            end
            if not ClothingAssets[gender][category][value].variants or not ClothingAssets[gender][category][value].variants[1] then
                local fallbackIndex = ResolveBodyAssetIndex and ResolveBodyAssetIndex(gender, category, 1)
                if not fallbackIndex or not ClothingAssets[gender][category][fallbackIndex] then
                    return
                end
                value = fallbackIndex
                WearableCache[category].model = #WearableStates[gender][category] + fallbackIndex
                drawable = ClothingAssets[gender][category][value].drawable
            end
            if change_type == "variants" then
                albedo = AlbedoData[gender][category][variant_value]
                -- AlbedoData is all 0x0, which fell through to the HEAD
                -- texture below - a face texture on the body = blotchy arms/legs.
                if not albedo or albedo == 0 then
                    albedo = Runtime.TrustedSkinAlbedo(ped, category)
                    if not albedo and ped == PlayerPedId() then
                        Runtime.RestorePlayerBaseBody(ped, category)
                        return
                    end
                end
                -- albedo = ClothingAssets[gender][category][value].variants[variant_value].albedo
                normal = ClothingAssets[gender][category][value].variants[1].normal
                material = ClothingAssets[gender][category][value].variants[1]
                    .material
                palette = ClothingAssets[gender][category][value].variants[1].palette
                tint0 = ClothingAssets[gender][category][value].variants[1].tint0
                tint1 = ClothingAssets[gender][category][value].variants[1].tint1
                tint2 = ClothingAssets[gender][category][value].variants[1].tint2

                WearableCache[category].texture.palette = variant_value
                WearableCache[category].texture.tint0 = tint0 or 0
                WearableCache[category].texture.tint1 = tint1 or 0
                WearableCache[category].texture.tint2 = tint2 or 0
            elseif change_type == 1 then
                -- Gestion tint0
                WearableCache[category].texture.tint0 = variant_value
                tint0 = variant_value
                tint1 = WearableCache[category].texture.tint1
                tint2 = WearableCache[category].texture.tint2
            elseif change_type == 2 then
                -- Gestion tint1
                WearableCache[category].texture.tint1 = variant_value
                tint0 = WearableCache[category].texture.tint0
                tint1 = variant_value
                tint2 = WearableCache[category].texture.tint2
            elseif change_type == 3 then
                -- Gestion tint2
                WearableCache[category].texture.tint2 = variant_value
                tint0 = WearableCache[category].texture.tint0
                tint1 = WearableCache[category].texture.tint1
                tint2 = variant_value
            end
        end
        local equiped = GetCategoriesEquiped(ped)
        if equiped[`heads`] then
            local headIndex = equiped[`heads`].index
            if albedo == 0 or not albedo then
                albedo = Runtime.TrustedSkinAlbedo(ped, category)
            end
            if (albedo == 0 or not albedo) and ped == PlayerPedId() then
                Runtime.RestorePlayerBaseBody(ped, category)
                return
            end
            if albedo == 0 or not albedo then
                -- Other peds (previews): old behaviour, better than no texture.
                local _, hAlb = GetMetaPedAssetGuids(ped, headIndex)
                if hAlb and hAlb ~= 0 then albedo = hAlb end
            end
            palette, tint0, tint1, tint2 = GetMetaPedAssetTint(ped, headIndex)
        end
        UpdateCustomClothes(ped, drawable, albedo, normal, material, palette, tint0, tint1, tint2)
    else
        if WearableCache[category] == nil then
            WearableCache[category] = {}
        end
        WearableCache[category].model = value
        WearableCache[category].texture = nil
        if value == 0 then
            value = 1
        end
        if baseskin then
            local hash = baseskin[category]
            if not hash then
                return
            end
            local state = WearableStates[gender][category][value]

            Runtime.UpdateShopItemWearableState(ped, hash, joaat(state), true)
            NativeUpdatePedVariation(ped)
        end
    end
end

function ChangeWearable(cat, value, target)
    local category = cat
    local gender = "female"
    local data = ClothesCache[cat]
    if not data or not data.model then return end
    local modelNum = tonumber(data.model) or 0
    if modelNum <= 0 then return end

    local ped = target or PlayerPedId()
    if IsPedMale(ped) then gender = "male" end

    local female = (gender ~= "male")
    if type(value) == "table" then
        value = value.model
    end
    value = tonumber(value) or 1
    if value == 0 then
        value = 1
    end

    local catAssets = ClothingAssets[gender] and ClothingAssets[gender][category]
    local modelData = catAssets and catAssets[modelNum]
    if not modelData then return end

    local hash = nil
    if modelData.drawable then
        hash = modelData.drawable
    else
        local textureIdx = 1
        if type(data.texture) == "table" then
            textureIdx = tonumber(data.texture.palette) or 1
        else
            textureIdx = tonumber(data.texture) or 1
        end
        local varData = modelData[textureIdx] or modelData[1]
        if varData then
            hash = varData.hash
        end
    end

    if not hash then return end

    NativeSetPedComponentEnabled(ped, tonumber(hash), false, true, true)
    NativeUpdatePedVariation(ped)

    local state = nil
    if type(GetShopItemWearableStateByIndex) == "function" then
        local ok, res = pcall(GetShopItemWearableStateByIndex, hash, value, female, true)
        if ok and res then state = res end
    end
    if not state then
        local ok, res = pcall(function()
            return Citizen.InvokeNative(0x5563D405786E783B, hash, value, female, true)
        end)
        if ok and res then state = res end
    end

    if state then
        pcall(Runtime.UpdateShopItemWearableState, ped, hash, state, true)
        NativeUpdatePedVariation(ped)
    end

    if type(data.texture) == "table" then
        local catHash = (type(category) ~= "number") and joaat(category) or category
        local componentDeadline = GetGameTimer() + 1500
        local componentIndex = Runtime.GetComponentIndexByCategory(ped, catHash)
        while componentIndex == -1 and GetGameTimer() < componentDeadline do
            Wait(0)
            componentIndex = Runtime.GetComponentIndexByCategory(ped, catHash)
        end
        if componentIndex ~= -1 then
            local drawable, albedo, normal, material = GetMetaPedAssetGuids(ped, componentIndex)
            local palette = GetMetaPedAssetTint(ped, componentIndex)
            local tint0 = tonumber(data.texture.tint0) or 0
            local tint1 = tonumber(data.texture.tint1) or 0
            local tint2 = tonumber(data.texture.tint2) or 0
            UpdateCustomClothes(ped, drawable, albedo, normal, material, palette, tint0, tint1, tint2)
        end
    end
    NativeUpdatePedVariation(ped)
    if Runtime.Wearable[category] == nil then
        Runtime.Wearable[category] = 1
    end
end

function Runtime.GetHashFromString(value)
    if type(value) == "string" then
        local number = tonumber(value)
        if number then return number end
        return joaat(value)
    end
    return value
end

function GetComponentEquiped(ped, category)
    local categoryHash = Runtime.GetHashFromString(category)
    local equiped = GetCategoriesEquiped(ped)
    if equiped[categoryHash] then
        local index = equiped[categoryHash].index
        return GetShopItemComponentAtIndex(ped, index, true)
    else
        return false
    end
end

function GetCategoriesEquiped(ped)
    local equiped = {}
    local numComponent = Runtime.GetNumComponentsInPed(ped) or 0
    for index = 0, numComponent - 1 do
        --Get current component
        local category = Runtime.GetCategoryOfComponentAtIndex(ped, index)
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

-- Convert the components currently worn by a ped into jrs_clothing's native
-- { category = { model, texture } } representation. This is used once for
-- legacy characters and also provides a stable integration point.
