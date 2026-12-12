-- jrs_clothing: snapshot domain.
local Runtime = JRSClothing.Client

function CaptureCurrentJRSClothes(ped)
    ped = ped or PlayerPedId()
    local gender = IsPedMale(ped) and 'male' or 'female'
    local assets = ClothingAssets and ClothingAssets[gender]
    if type(assets) ~= 'table' then return {} end

    local captured = {}
    for category, models in pairs(assets) do
        if type(models) == 'table' and category ~= 'bodies_upper' and category ~= 'bodies_lower'
            and category ~= 'hair' and not string.find(category, 'beard', 1, true) then
            local componentIndex = Runtime.GetComponentIndexByCategory(ped, joaat(category))
            if componentIndex and componentIndex >= 0 then
                local equippedHash = GetShopItemComponentAtIndex(ped, componentIndex, true)
                local drawable, albedo, normal, material = GetMetaPedAssetGuids(ped, componentIndex)

                for modelIndex, modelData in pairs(models) do
                    if type(modelIndex) == 'number' and type(modelData) == 'table' then
                        if modelData.drawable and tonumber(modelData.drawable) == tonumber(drawable) then
                            local texture = nil
                            for variantIndex, variant in pairs(modelData.variants or {}) do
                                if type(variantIndex) == 'number' and type(variant) == 'table'
                                    and tonumber(variant.albedo) == tonumber(albedo)
                                    and tonumber(variant.normal) == tonumber(normal)
                                    and tonumber(variant.material) == tonumber(material) then
                                    local _, tint0, tint1, tint2 = GetMetaPedAssetTint(ped, componentIndex)
                                    texture = { palette = variantIndex, tint0 = tint0 or 0, tint1 = tint1 or 0, tint2 = tint2 or 0 }
                                    break
                                end
                            end
                            if texture then captured[category] = { model = modelIndex, texture = texture } end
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

exports('CaptureCurrentClothes', CaptureCurrentJRSClothes)

function Runtime.GetBuggedCategories(ped)
    local returntable = {}
    local buggedcategories = {
        `hair`,
        `hair_bonnet`,
        `beard`,
        `teeth`,
        `eyes`,
        `beards_chin`,
        `beards_chops`,
        `beards_mustache`,
        `beards_complete`,
    }
    local numComponent = Runtime.GetNumComponentsInPed(ped) or 0
    for index = 0, numComponent - 1 do
        --Get current component
        local category = Runtime.GetCategoryOfComponentAtIndex(ped, index)
        if Runtime.contains(buggedcategories, category) then
            local drawable, albedo, normal, material = GetMetaPedAssetGuids(ped, index)
            if drawable and tonumber(drawable) ~= 0 then
                local palette, tint0, tint1, tint2 = GetMetaPedAssetTint(ped, index)
                if category == `hair` or category == `hair_bonnet` or category == `beard`
                    or category == `beards_chin` or category == `beards_chops`
                    or category == `beards_mustache` or category == `beards_complete` then
                    if not palette or tonumber(palette) == 0 or tonumber(palette) == 1 then
                        palette = `metaped_tint_hair`
                    end
                end
                returntable[category] = {
                    index = index,
                    drawable = drawable,
                    albedo = albedo,
                    normal = normal,
                    material = material,
                    palette = palette,
                    tint0 = tint0 or 0,
                    tint1 = tint1 or 0,
                    tint2 = tint2 or 0
                }
            end
        end
    end
    return returntable
end

