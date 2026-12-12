-- jrs_clothing client: empty-catalogue fallback and fallback outfit (ApplyFallbackOutfit export).
-- Shared globals (read by other files of this resource): ClothingAssets

-- Keep the UI and event handlers alive if an asset pack is briefly unavailable
-- during a resource restart.  The normal shared assets.lua load replaces this
-- fallback before any clothing menu is opened.
local usingFallbackCatalog = type(ClothingAssets) ~= "table"

if usingFallbackCatalog then
    ClothingAssets = {
        male = {},
        female = {},
    }

    print("^3[jrs_clothing] ClothingAssets was unavailable; using an empty fallback until the resource is restarted.^7")
end

ClothingAssets.male = type(ClothingAssets.male) == "table" and ClothingAssets.male or {}
ClothingAssets.female = type(ClothingAssets.female) == "table" and ClothingAssets.female or {}

-- RedM's built-in multiplayer presets are safe on the MP player models and
-- give the player a complete, visible outfit.  They are only a temporary
-- visual fallback; saved JRS outfits are never overwritten.
local function applyFallbackOutfit(ped)
    ped = ped or PlayerPedId()
    if not ped or ped == 0 or not DoesEntityExist(ped) then return false end

    local model = GetEntityModel(ped)
    local preset
    if model == GetHashKey("mp_male") then
        preset = 0
    elseif model == GetHashKey("mp_female") then
        preset = 2
    else
        return false
    end

    Citizen.InvokeNative(0x77FF8D35EEC6BBC4, ped, preset, false) -- SetPedOutfitPreset
    Citizen.InvokeNative(0xCC8CA3E88256E58F, ped, false, true, true, true, false) -- UpdatePedVariation
    return true
end

exports('ApplyFallbackOutfit', applyFallbackOutfit)

-- Useful for testing from chat; it does not save or replace the player's
-- actual outfit in the database.
RegisterCommand('testclothes', function()
    if applyFallbackOutfit() then
        JRSClothingDebug('Default test outfit applied.')
    end
end, false)

if usingFallbackCatalog then
    AddEventHandler('playerSpawned', function()
        Wait(1500)
        applyFallbackOutfit()
    end)

    CreateThread(function()
        Wait(1500)
        applyFallbackOutfit()
    end)
end
