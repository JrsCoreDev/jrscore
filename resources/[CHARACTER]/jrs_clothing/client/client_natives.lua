-- jrs_clothing: natives domain.
local Runtime = JRSClothing.Client

------- ESSENTIAL ------


-- MetaPed shop-item refresh / commit helpers.
-- 0x59BD177A1A48600A is _REFRESH_META_PED_SHOP_ITEMS and its second argument is
-- the refresh mode (R* uses 1), not a component-category hash. Passing a category
-- hash here caused weapon-clothing meshes (gun belts / holsters / loadouts) to be
-- refreshed with invalid state and could visually deform the surrounding clothes.
function Runtime.RefreshMetaPedShopItems(ped)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return end
    Citizen.InvokeNative(0x59BD177A1A48600A, ped, 1)
end

function NativeSetPedComponentEnabled(ped, componentHash, immediately, isMp)
    if not ped or ped == 0 or not DoesEntityExist(ped) or not componentHash then return false end
    Citizen.InvokeNative(0xD3A7B003ED343FD9, ped, componentHash, immediately == true, isMp ~= false, true)
    Runtime.RefreshMetaPedShopItems(ped)
    NativeUpdatePedVariation(ped)
    return true
end

-- Same shop-item apply without committing immediately. Used when rebuilding a whole
-- outfit so Red Dead resolves all dependent weapon-clothing tags in one variation pass.
function Runtime.NativeSetPedComponentEnabledDeferred(ped, componentHash, isMp)
    if not ped or ped == 0 or not DoesEntityExist(ped) or not componentHash then return false end
    Citizen.InvokeNative(0xD3A7B003ED343FD9, ped, componentHash, false, isMp ~= false, true)
    return true
end

function Runtime.NativeFixMeshIssues(ped, _categoryHash)
    -- The old implementation passed _categoryHash as p1. Cfx/RDR native metadata
    -- identifies p1 as the refresh mode and documents that it is always 1.
    Runtime.RefreshMetaPedShopItems(ped)
end

-- RedM resets the ped to scale 1.0 whenever MetaPed components are
-- re-committed. A short character then grew to full size with the root still
-- at its old height, so the legs went through the floor ("sank into the
-- ground") until jrs_character's 1.2s watchdog put the height back - and every
-- click in the tailor did it again. Re-assert the saved height right after
-- each commit on the player's own ped. jrs_character owns the height; this
-- only asks it to re-apply what it already has cached.
function Runtime.ReassertPlayerScale(ped)
    if not ped or ped ~= PlayerPedId() then return end
    if GetResourceState('jrs_character') ~= 'started' then return end
    pcall(function() exports['jrs_character']:ApplyCachedPlayerScale() end)
end

-- true once the player's look was committed since the tailor list
-- opened. Closing the shop re-dresses from the DB only when it is set (or an
-- eye-button preview is on) - browsing and closing no longer re-dresses.
ClothingSessionDirty = true

function NativeUpdatePedVariation(ped)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return false end
    if ped == PlayerPedId() then ClothingSessionDirty = true end
    Citizen.InvokeNative(0x704C908E9C405136, ped)
    Citizen.InvokeNative(0xAAB86462966168CE, ped, true)
    Runtime.RefreshMetaPedShopItems(ped)
    Citizen.InvokeNative(0xCC8CA3E88256E58F, ped, false, true, true, true, false)
    Runtime.ReassertPlayerScale(ped)
    local deadline = GetGameTimer() + 2000
    while not NativeHasPedComponentLoaded(ped) and GetGameTimer() < deadline do
        Wait(1)
    end
    Runtime.ReassertPlayerScale(ped)
    if ped == PlayerPedId() then TriggerEvent('jrs_animmenu:client:reassertWalk') end
    return NativeHasPedComponentLoaded(ped) == true
end

function NativeHasPedComponentLoaded(ped)
    return Citizen.InvokeNative(0xA0BC8FAED8CFEB3C, ped)
end

function Runtime.SetMetaPedTag(ped, drawable, albedo, normal, material, palette, tint0, tint1, tint2)
    Citizen.InvokeNative(0xBC6DF00D7A4A6819, ped, drawable, albedo, normal, material, palette, tint0, tint1, tint2)
end

function Runtime.UpdatePedVariation(ped)
    if ped == PlayerPedId() then ClothingSessionDirty = true end
    Citizen.InvokeNative(0xAAB86462966168CE, ped, true)                           -- UNKNOWN "Fixes outfit"- always paired with _UPDATE_PED_VARIATION
    Citizen.InvokeNative(0xCC8CA3E88256E58F, ped, false, true, true, true, false) -- _UPDATE_PED_VARIATION
    Runtime.ReassertPlayerScale(ped)
end

function UpdateCustomClothes(playerPed, drawable, albedo, normal, material, palette, tint0, tint1, tint2)
    local deadline = GetGameTimer() + 2000
    while not NativeHasPedComponentLoaded(playerPed) and GetGameTimer() < deadline do
        Wait(0)
    end
    -- Do not bail on timeout: every caller discards the return value, so an
    -- early return here silently skipped SetMetaPedTag/NativeUpdatePedVariation
    -- and the garment the player just picked (or a colour change) never
    -- applied - it looked like the item disappeared. Same fix as jrs_barber's
    -- UpdateCustomhairstyle; NativeUpdatePedVariation below already
    -- tolerates a still-streaming ped.
    local playerPed = playerPed
    local _drawable = drawable
    local _albedo = albedo
    local _normal = normal
    local _material = material
    local _palette = palette
    local _tint0 = tonumber(tint0)
    local _tint1 = tonumber(tint1)
    local _tint2 = tonumber(tint2)

    Runtime.SetMetaPedTag(playerPed, _drawable, _albedo, _normal, _material, _palette, _tint0, _tint1, _tint2)

    -- Full commit, not the two-native short form.
    --
    -- This is the path every NPC / custom drawable asset takes (MP shop items go
    -- through NativeSetPedComponentEnabled instead, which already commits in
    -- full). The short UpdatePedVariation only fires 0xAAB86462966168CE and
    -- 0xCC8CA3E88256E58F: the tag is staged but the pending components are never
    -- applied, the shop items are never refreshed, and nothing waits for the
    -- component data to finish streaming. That is why NPC clothing sat wrong -
    -- pieces clipping through, sitting off the body, or the previous garment
    -- still showing underneath - while the same garment from the MP list was
    -- fine, and why switching the body was the only thing that appeared to
    -- help. NativeUpdatePedVariation does all four steps and then waits.
    NativeUpdatePedVariation(playerPed)
end

function Runtime.UpdateShopItemWearableState(ped, shopItemHash, wearableStateHash, isMultiplayer)
    Citizen.InvokeNative(0x66B957AAC2EAAEAB, ped, shopItemHash, wearableStateHash, 0, isMultiplayer, 1)
end

function Runtime.ReapplyExpressions(ped)
    local ok, expressions = pcall(function()
        return exports['jrs_character']:GetCachedExpressions()
    end)
    if ok and expressions then
        for hash, value in pairs(expressions) do
            Citizen.InvokeNative(0x5653AB26C82938CF, ped, hash, value)
        end
        Runtime.UpdatePedVariation(ped)
    end
end

function Runtime.IsPedReadyToRender(ped)
    local target = ped or PlayerPedId()
    local deadline = GetGameTimer() + 2500
    while not Citizen.InvokeNative(0xA0BC8FAED8CFEB3C, target) and GetGameTimer() < deadline do
        Wait(0)
    end
    return Citizen.InvokeNative(0xA0BC8FAED8CFEB3C, target) == true
end

-- Recursive table duplicate (keys, values and metatables are duplicated; shared
-- and self-referencing tables are duplicated once and re-linked).
function deepcopy(root)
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

function Runtime.GetNumComponentsInPed(ped)
    return Citizen.InvokeNative(0x90403E8107B60E81, ped, Citizen.ResultAsInteger())
end

function Runtime.GetCategoryOfComponentAtIndex(ped, componentIndex)
    return Citizen.InvokeNative(0x9b90842304c938a7, ped, componentIndex, 0, Citizen.ResultAsInteger())
end

function Runtime.GetComponentIndexByCategory(ped, category)
    local numComponents = Runtime.GetNumComponentsInPed(ped)
    for i = 0, numComponents - 1, 1 do
        local componentCategory = Runtime.GetCategoryOfComponentAtIndex(ped, i)
        if componentCategory == category then
            return i
        end
    end
    return -1
end

function GetMetaPedAssetGuids(ped, index)
    return Citizen.InvokeNative(0xA9C28516A6DC9D56, ped, index, Citizen.PointerValueInt(), Citizen.PointerValueInt(),
        Citizen.PointerValueInt(), Citizen.PointerValueInt())
end

function GetMetaPedAssetTint(ped, index)
    return Citizen.InvokeNative(0xE7998FEC53A33BBE, ped, index, Citizen.PointerValueInt(), Citizen.PointerValueInt(),
        Citizen.PointerValueInt(), Citizen.PointerValueInt())
end

-- Fitting-room transition state.
