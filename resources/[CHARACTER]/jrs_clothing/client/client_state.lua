-- jrs_clothing: state domain.
JRSClothing = JRSClothing or {}
JRSClothing.Client = JRSClothing.Client or {}
local Runtime = JRSClothing.Client

-- jrs_clothing client core: MetaPed natives, clothes cache, fitting-room camera, outfit apply and exports.
-- Shared globals (read by other files of this resource): CancelClothingEdits,
--   CaptureCurrentJRSClothes, Change, ChangeClothesAnim, ChangeSkin, ChangeWearable, ClothesCache,
--   ClothingSessionDirty, ClothingUi, CreateFixedCamera, CreatorLight, CurrentShopName, Equipped,
--   FocusClothingCameraCategory, GetCategoriesEquiped, GetComponentEquiped, GetMetaPedAssetGuids,
--   GetMetaPedAssetTint, HandleClothingViewControl, IdleAnim, IsClothingRoomBusy, KillCamera,
--   LeaveClothingFittingRoom, Light, NativeHasPedComponentLoaded, NativeSetPedComponentEnabled,
--   NativeUpdatePedVariation, OldClothesCache, OldWearableCache, OpenClothingShopWithTransition,
--   OutfitPreviewActive, PlaySound, QueueClothingEdit, ReapplyBaseSkin,
--   RemoveAllClothesExceptEssentials, SelectedGender, SetHiddenClothingCategories, SingleItemMode,
--   UpdateCustomClothes, WardrobeMode, WearableCache, baseskin, camera, clotheitemBusyUntil,
--   deepcopy, lamp, lamp2


OldClothesCache = {}
ClothesCache = {}

-- Which NUI screens are open. NUI callbacks check these so a stale or forged
-- post cannot edit the ped while no tailor screen is showing.
ClothingUi = ClothingUi or { list = false, editor = false, wearable = false }

-- Controls via UI only: while a tailor shop screen (outfit list / editor) is open and holds NUI
-- focus, no keyboard / mouse / controller input may rotate the ped, move or zoom the camera or
-- change the pose; the NUI buttons (creatorViewControl) are the only way. The block lasts only
-- while the screen is open and focused (per frame, nothing persistent to release on close).
CreateThread(function()
    while true do
        if ClothingUi and (ClothingUi.editor == true or ClothingUi.list == true) then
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


Runtime.ComponentsMale = {}
Runtime.ComponentsFemale = {}

Citizen.CreateThread(function()
    for i, v in pairs(ComponentsBody) do
        if v.category_hashname == "BODIES_LOWER" or v.category_hashname == "BODIES_UPPER" or v.category_hashname ==
            "heads" or v.category_hashname == "hair" or v.category_hashname == "teeth" or v.category_hashname == "eyes" then
            if v.ped_type == "female" and v.is_multiplayer and v.hashname ~= "" then
                if Runtime.ComponentsFemale[v.category_hashname] == nil then
                    Runtime.ComponentsFemale[v.category_hashname] = {}
                end
                table.insert(Runtime.ComponentsFemale[v.category_hashname], v.hash)
            elseif v.ped_type == "male" and v.is_multiplayer and v.hashname ~= "" then
                if Runtime.ComponentsMale[v.category_hashname] == nil then
                    Runtime.ComponentsMale[v.category_hashname] = {}
                end
                table.insert(Runtime.ComponentsMale[v.category_hashname], v.hash)
            end
        end
    end
end)

