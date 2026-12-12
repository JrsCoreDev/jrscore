-- jrs_clothing: garments domain.
local Runtime = JRSClothing.Client

function Change(id, category, change_type, value)
    if change_type ~= "model" then return false end
    id = tonumber(id)
    if not id or not category or not ClothesCache[category] then return false end
    local ped = PlayerPedId()
    local gender
    if IsPedMale(ped) then gender = "male" else gender = "female" end
    local categoryAssets = ClothingAssets[gender] and ClothingAssets[gender][category]
    if id > 0 and not IsClothingAssetAllowed(gender, category, id) then
        return false
    end
    if id < 1 then
        -- One removal per category hash and ONE commit. The old code also passed
        -- the raw Lua string and a nil/`true` "hex hash" to the native (garbage
        -- arguments), and for cloaks committed + waited three times in a row -
        -- a visible stutter/flicker of the whole ped while scrolling to "none".
        local toRemove = { category }
        if category == "cloaks" or category == "ponchos" or category == "capes" then
            toRemove = { "cloaks", "ponchos", "capes" }
        end
        for _, cat in ipairs(toRemove) do
            local catHash
            if cat == "beard" then
                catHash = 0xF8016BCA
            elseif cat == "hair" then
                catHash = 0x864B03AE
            else
                local hex = tostring(cat):match("^0x%x+$")
                catHash = hex and tonumber(hex) or joaat(cat)
            end
            Citizen.InvokeNative(0xD710A5007C2AC539, ped, catHash, 0)
            if ClothesCache[cat] and cat ~= category then
                ClothesCache[cat].model = 0
                ClothesCache[cat].texture = 0
            end
        end
        NativeUpdatePedVariation(ped)
        ClothesCache[category].model = id
    else
        local asset = categoryAssets and categoryAssets[id]
        if change_type == "model" and not asset then return false end
        if change_type == "model" then
            ClothesCache[category].model = id
            if asset.drawable and asset.variants and asset.variants[1] then
                ClothesCache[category].texture = {}
                local firstVariantIndex = GetFirstAllowedClothingVariantIndex(gender, category, id) or 1
                local firstVariant = asset.variants[firstVariantIndex]
                if not firstVariant then return false end
                local default = JRSClothingFree.DefaultTexture(gender, category, id)
                local drawable = asset.drawable
                local albedo = firstVariant.albedo
                local normal = firstVariant.normal
                local material = firstVariant.material
                local palette = firstVariant.palette
                local tint0 = default.tint0
                local tint1 = default.tint1
                local tint2 = default.tint2
                ClothesCache[category].texture.palette = firstVariantIndex
                ClothesCache[category].texture.tint0 = tint0
                ClothesCache[category].texture.tint1 = tint1
                ClothesCache[category].texture.tint2 = tint2
                UpdateCustomClothes(ped, drawable, albedo, normal, material, palette, tint0, tint1, tint2)
                if ClothingConfig.DevMode then
                    SendClothingNUIMessage({
                        type = 'clipboard',
                        data = "moveAsset " ..
                            gender .. " " .. category .. " " .. asset.drawable
                    })
                end
            elseif asset[1] and asset[1].hash then
                local firstTextureIndex = GetFirstAllowedClothingVariantIndex(gender, category, id)
                if not firstTextureIndex or not asset[firstTextureIndex] then
                    ClothesCache[category].model = 0
                    return false
                end
                ClothesCache[category].texture = firstTextureIndex
                NativeSetPedComponentEnabled(ped, asset[firstTextureIndex].hash, false, true, true)
            else
                ClothesCache[category].model = 0
                return false
            end
        end
    end

    if Runtime.IsWeaponClothingCategory(category) then
        Runtime.QueueWeaponClothingRepair(ped)
    end
    return true
end

