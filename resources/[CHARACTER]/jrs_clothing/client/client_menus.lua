-- jrs_clothing client: shop and outfit menus, session open/close, naked toggle exports.
-- Shared globals (read by other files of this resource): AssetModeIndices, BuildClothingItem,
--   ClothesCache, ClothingModifyingId, ClothingRefreshOutfitList, ClothingSessionDirty,
--   ContextualDataOn, CreatorLight, CreatorMode, CurrentShopName, Equipped, GetBodyAssetIndices,
--   GetBodyAssetUiIndex, OldClothesCache, OldWearableCache, OpenOutfitListMenu, OpenShopMenu,
--   OpenWearableMenu, OutfitListCache, OutfitPreviewActive, OutfitPrice, OutfitPriceById,
--   Playerjob, ResolveBodyAssetIndex, RestoreCurrentClothesOnClose, SelectedGender,
--   SingleItemMode, WardrobeMode, baseskin, lamp, lamp2

local BodyAssetIndices, ClothingBuildOutfits, ClothingForceClose, ClothingHotkeyAllowed
local ClothingStartWatchdog, EnsureBodyAssetIndices, PlayerJobGrade, wearablecategories

local menucategories = {
    male = {
        categories = { "head", "upper", "lower", "feets", "accs", "weapons", "admin" },
        head = {
            "hats", "masks", "eyewear", "headwear", "face_props",
            "hat_accessories", "masks_large"
        },

        upper = {
            "coats", "shirts_full", "lduvmjua_0x2b388a05", "vests", "suspenders",
            "unionsuits_full", "overalls_full", "shirts_full_overpants",
            "cloaks", "overalls_modular_uppers", "coats_closed", "outfits",
            "coats_heavy", "ponchos",
        },

        lower = {
            "pants", "overalls_modular_lowers",
            "dresses", "skirts", "unionsuit_legs"
        },

        feets = {
            "boots", "boot_accessories", "spats"
        },

        accs = {
            "neckerchiefs", "neckties", "gloves", "belts", "accessories",
            "badges", "satchels", "neckwear", "jewelry_necklaces",
            "jewelry_rings", "vest_accessories", "hair_accessories",
            "aprons", "coat_accessories", "chaps", "pants_accessories",
            "armor", "jewelry_bracelets", "wrist_bindings", "gauntlets",
            "ankle_bindings", "belt_buckles", "jewelry_rings_right",
            "jewelry_rings_left", "satchel_straps", "jewelry_earrings"
        },

        weapons = {
            "gunbelts", "holsters_right", "holsters_knife", "loadouts",
            "holsters_left", "holsters_crossdraw", "holsters_center",
            "gunbelt_accs", "holsters_quivers", "ammo_pistols"
        },

        admin = {
            "718708483", "1080070465", "tyyeqpea_0x5ad6c8a1",
            "hynnzeba_0x534c424e",
            "1572501618", "xvnliuia_0x625d7b14", "-822935952",
            "idntoqja_0xe85a1a4d", "-1816970959", "rheovufa_0x4a8a0b53",
            "lputhoya_0x7b78114c", "brhyqiua_0x1af71626",
            "sqwapmca_0x5b0f410e", "jjpzgvmc_0x22d33ac2",
            "ondqcrka_0xbc4255e3", "arbhwiba_0x2f725b6c",
            "dlzdyqba_0xd82c8dd3", "jmwhzgaa_0x106fe11f",
            "-801920077", "-363708904", "lvpmxtsa_0xb57244a4",
            "najrjqia_0x37b57629", "bctrhzba_0xcb350942",
            "-87047232", "916904447", "kpmcfucb_0xeb4b82d1",
            "-1373389517", "nrpnskza_0x3cadebb7", "-705203924",
            "cgvqvdaa_0xd4968e65", "wemtvpaa_0xa8fcd30e",
            "vfnqsfba_0x95ad5e2a", "464404356", "-1163401704",
            "2049190526", "118125201", "88372018",
            "upigupqa_0x5a536e23", "-1132439862", "609538240",
            "kqmlmpca_0x294e561e", "kkawrfba_0x202a8054",
            "777116858", "hyohcica_0xa1071d52", "ogdexlma_0xe8b5e43d",
            "-1783753551", "1022160959", "bloiioka_0x1e9e019b"
        }
    },
    female = {
        categories = { "head", "upper", "lower", "feets", "accs", "weapons", "admin" },
        head = {
            "hats", "headwear",
            "hair_accessories", "masks", "eyewear",
            "hat_accessories", "face_props"
        },

        upper = {
            "shirts_full", "lduvmjua_0x2b388a05", "nbtudvja_0x53b67599", "coats", "vests", "suspenders",
            "coats_closed", "overalls_full", "ponchos", "capes", "shawls", "cloaks", "corsets",
            "chemises", "outfits", "cnvfyaba_0xd7ae0d03", "gjrbmoma_0xcb39a6f4", "pnyvpusa_0x44f4c713",
            "ogoolgaa_0xecd61654",
            "gnuusvra_0x7024af8b", "oacpqvda_0x41292b6f", "ywkywwvb_0xe93b9f1b"
        },

        lower = {
            "skirts", "pants", "dresses", "knickers", "stockings"
        },

        feets = {
            "boots", "boot_accessories", "spats"
        },

        accs = {
            "jewelry_necklaces", "gloves", "belts", "neckwear", "neckerchiefs", "neckties",
            "accessories", "jewelry_earrings", "jewelry_bracelets", "aprons",
            "gauntlets", "chaps", "satchels", "jewelry_rings_left",
            "wrist_bindings", "belt_buckles", "badges", "jewelry_rings_right",
            "ankle_bindings", "mbbwboia_0x42e8f927", "pants_accessories", "coat_accessories", "armor"
        },

        weapons = {
            "gunbelts", "loadouts", "holsters_right", "holsters_left",
            "holsters_center", "gunbelt_accs"
        },

        admin = {
            "833267460", "-808505712", "-234263672", "885415775",
            "2101323755", "-818624178", "-343684413", "2099925833",
            "-1783753551", "-272917581", "-1434819954",
            "hynnzeba_0x534c424e", "609538240", "-851097716", "-419539457",
            "-853084561", "-328758153",
            "1038525765", "758729615", "1314832239",
            "1557299516", "-94776482", "-705203924", "-2050673586",
            "-1191653202", "-347650877", "-1690877284", "-1018339117",
            "1356593691", "xvnliuia_0x625d7b14", "1382278837", "118125201",
            "-1680267930", "-1362238266", "-1301348568", "cgvqvdaa_0xd4968e65",
            "bctrhzba_0xcb350942", "najrjqia_0x37b57629", "913841068",
            "870137449", "arbhwiba_0x2f725b6c", "358502875",
            "idntoqja_0xe85a1a4d", "2044677326"
        }
    }
}

wearablecategories = {
    "hairs", "pants", "coats", "vests", "boots", "shirts_full", "neckties", "neckwear", "ponchos", "cloaks", "gloves"
}

Citizen.CreateThread(function()
    Wait(500)

    -- Filter NPC assets if ClothingConfig.FilterNPCAssets is enabled
    if ClothingConfig.FilterNPCAssets then
        for gender, categories in pairs(ClothingAssets) do
            for category, assets in pairs(categories) do
                local filteredAssets = {}
                for i, asset in ipairs(assets) do
                    -- Keep only assets without drawable field (non-NPC assets)
                    if not asset.drawable then
                        table.insert(filteredAssets, asset)
                    end
                end
                ClothingAssets[gender][category] = filteredAssets
            end
        end
    end

    -- Rebuild access maps after any optional NPC filtering. Law filtering keeps
    -- original asset indices intact so saved outfits never shift to another item.
    RefreshJrsClothingAccessIndex()

    AssetModeIndices = {}
    for gender, categories in pairs(ClothingAssets) do
        AssetModeIndices[gender] = {}
        for category in pairs(categories) do
            local access = JrsClothingAssetIndices[gender] and JrsClothingAssetIndices[gender][category] or {}
            AssetModeIndices[gender][category] = {
                mp = access.mp or {},
                npc = access.npc or {},
            }
        end
    end

    -- Asset categories that no menu lists go to the admin (dev) menu.
    for gender, value in pairs(menucategories) do
        for assetCat, _ in pairs(ClothingAssets[gender]) do
            local found = false
            for _, categoryData in pairs(value) do
                for _, menuCat in pairs(categoryData) do
                    if menuCat == assetCat then
                        found = true
                        break
                    end
                end
                if found then break end
            end
            if not found and assetCat ~= "bodies_upper" and assetCat ~= "bodies_lower" then
                table.insert(menucategories[gender].admin, assetCat)
            end
        end
    end

    if ClothingConfig.GoreBodies then
        for gender, _ in pairs(ClothingAssets) do
            if ClothingAssets[gender]["gore_upper"] then
                if not ClothingAssets[gender]["bodies_upper"] then
                    ClothingAssets[gender]["bodies_upper"] = {}
                end

                for index, asset in pairs(ClothingAssets[gender]["gore_upper"]) do
                    table.insert(ClothingAssets[gender]["bodies_upper"], {
                        drawable = asset.drawable,
                        variants = asset.variants,
                        hash = asset.hash
                    })
                end
            end
            if ClothingAssets[gender]["gore_lower"] then
                if not ClothingAssets[gender]["bodies_lower"] then
                    ClothingAssets[gender]["bodies_lower"] = {}
                end

                for index, asset in pairs(ClothingAssets[gender]["gore_lower"]) do
                    table.insert(ClothingAssets[gender]["bodies_lower"], {
                        drawable = asset.drawable,
                        variants = asset.variants,
                        hash = asset.hash
                    })
                end
            end
        end
    end

    -- Some NPC body records only contain a drawable and no usable texture
    -- variant.  They cannot be applied by ChangeSkin, so keep a separate
    -- UI-to-asset map containing only complete body records.
    EnsureBodyAssetIndices()
end)

function EnsureBodyAssetIndices()
    if BodyAssetIndices and BodyAssetIndices.male and #BodyAssetIndices.male.bodies_upper > 0 then
        return BodyAssetIndices
    end
    if not ClothingAssets then return {} end
    BodyAssetIndices = BodyAssetIndices or {}
    for gender, categories in pairs(ClothingAssets) do
        BodyAssetIndices[gender] = BodyAssetIndices[gender] or {}
        for _, category in ipairs({ "bodies_upper", "bodies_lower" }) do
            BodyAssetIndices[gender][category] = {}
            for assetIndex, asset in ipairs(categories[category] or {}) do
                if asset.drawable and asset.variants and asset.variants[1] then
                    table.insert(BodyAssetIndices[gender][category], assetIndex)
                end
            end
        end
    end
    return BodyAssetIndices
end

function GetBodyAssetIndices(gender, category)
    EnsureBodyAssetIndices()
    return BodyAssetIndices and BodyAssetIndices[gender] and BodyAssetIndices[gender][category] or {}
end

function ResolveBodyAssetIndex(gender, category, uiIndex)
    return GetBodyAssetIndices(gender, category)[tonumber(uiIndex)]
end

function GetBodyAssetUiIndex(gender, category, assetIndex)
    for uiIndex, realIndex in ipairs(GetBodyAssetIndices(gender, category)) do
        if realIndex == tonumber(assetIndex) then
            return uiIndex
        end
    end
    return 1
end

-- Build a clothing item entry with the MP/NPC toggle
function BuildClothingItem(cat, key)
    local indices = AssetModeIndices[SelectedGender] and AssetModeIndices[SelectedGender][cat]
    local allIndices = GetAllowedClothingAssetIndices(SelectedGender, cat, "all")
    if #allIndices == 0 then return nil end

    -- Every category gets the MP/NPC switch, not only the ones holding both
    -- kinds. An empty side is sent with a count of 0 and the UI disables it.
    local hasModes = indices and (#indices.mp > 0 or #indices.npc > 0)
    local currentModel = ClothesCache[cat] and ClothesCache[cat].model or 0

    if hasModes and not ClothingConfig.FilterNPCAssets then
        local clothingMode = #indices.mp > 0 and "mp" or "npc"
        local uiValue = 0

        if currentModel > 0 then
            for ui, real in ipairs(indices.npc) do
                if real == currentModel then
                    clothingMode = "npc"
                    uiValue = ui
                    break
                end
            end
            if clothingMode == "mp" then
                for ui, real in ipairs(indices.mp) do
                    if real == currentModel then
                        uiValue = ui
                        break
                    end
                end
            end
        end

        return {
            id = cat,
            name = ClothingLang.Label(cat),
            category = key,
            selectorType = "clothingSelector",
            contextual = "variation",
            mpCount = #indices.mp,
            npcCount = #indices.npc,
            clothingMode = clothingMode,
            value = uiValue,
            price = tonumber(ClothingConfig.Price and ClothingConfig.Price[cat]) or 0,
        }
    end

    return {
        id = cat,
        name = ClothingLang.Label(cat),
        category = key,
        price = tonumber(ClothingConfig.Price and ClothingConfig.Price[cat]) or 0,
        totalAmount = #allIndices,
        selectorType = "slider",
        contextual = "variation",
        value = GetAllowedClothingAssetUiIndex(SelectedGender, cat, currentModel, "all"),
    }
end

SelectedGender = "female"
SingleItemMode = false

if ClothingConfig.MenuCommand then
    RegisterCommand(ClothingConfig.MenuCommand, function()
        OpenOutfitListMenu(true)
    end, false)
end

-- the ONE re-dress when the tailor closes. The close button used to
-- fire GetCurrentClothes -> clotheitem from closeoutfitmenu, OpenShopMenu(false)
-- and OpenOutfitListMenu(false) (preview) at the same time: 2-3 strips +
-- re-dresses, DB writes, smart body fits and ~2 barber reloads each in the same
-- second - the heavy freeze on exit. Now: nothing if the look was never
-- touched, otherwise a single restoreOnly apply (no DB write). The flags are
-- cleared synchronously so a second close path in the same frame is a no-op.
function RestoreCurrentClothesOnClose(force)
    if not force and not ClothingSessionDirty and not OutfitPreviewActive then return false end
    ClothingSessionDirty = false
    OutfitPreviewActive = false
    Callback.triggerServer('jrs_clothing:GetCurrentClothes', function(datatable, id)
        if type(datatable) == 'table' and next(datatable) and id then
            SelectedGender = IsPedMale(PlayerPedId()) and 'male' or 'female'
            TriggerEvent('jrs_clothes:clotheitem', datatable, id, nil, nil, nil, true)
        end
    end)
    return true
end

-- Display settings the NUI reads (no secrets here; this is shared config).
local function UiFields(message)
    local ui = ClothingConfig.UI or {}
    message.tiles = tonumber(ui.TileColumnsPerPage) or 48
    message.toastMs = tonumber(ui.ToastMs) or 3200
    message.nameMin = tonumber(ClothingConfig.OutfitNameMinLength) or 2
    message.nameMax = tonumber(ClothingConfig.OutfitNameMaxLength) or 32
    return message
end

-- Discount rules the NUI may describe to the player (display only).
local function DiscountInfo()
    local cfg = ClothingConfig.Discounts
    if type(cfg) ~= 'table' or cfg.Enabled == false then return { enabled = false } end
    local bulk = {}
    for _, tier in ipairs(cfg.Bulk or {}) do
        bulk[#bulk + 1] = { min = tonumber(tier[1]) or 0, percent = tonumber(tier[2]) or 0 }
    end
    return {
        enabled = true,
        sale = tonumber(cfg.SalePercent) or 0,
        bulk = bulk,
        max = tonumber(cfg.MaxPercent) or 50,
    }
end

-- What the SERVER listed for the player's outfits: modify base price and the
-- clothes used for previews (the NUI never supplies either).
OutfitPriceById = {}
OutfitListCache = {}

function ClothingBuildOutfits(rows)
    local outfits = {}
    OutfitPriceById, OutfitListCache = {}, {}
    if type(rows) ~= 'table' then return outfits end
    for _, row in ipairs(rows) do
        if type(row) == 'table' and row.outfit_id ~= nil then
            local id = tostring(row.outfit_id)
            OutfitPriceById[id] = tonumber(row.price) or 0
            OutfitListCache[id] = { clothes = row.clothes, gender = row.gender }
            outfits[#outfits + 1] = {
                id = id,
                name = tostring(row.name or ''),
                Value = tonumber(row.price) or 0,
                ItemPrice = tonumber(ClothingConfig.OutfitItemPrice) or 0,
                gender = row.gender,
                selected = row.selected == true,
                pieces = (function()
                    local count = 0
                    if type(row.clothes) == 'table' then
                        for _, piece in pairs(row.clothes) do
                            if type(piece) == 'table' and (tonumber(piece.model) or 0) > 0 then count = count + 1 end
                        end
                    end
                    return count
                end)(),
            }
        end
    end
    return outfits
end

--- Re-send the outfit list to an open list screen without touching camera/ped.
function ClothingRefreshOutfitList()
    Callback.triggerServer('jrs_clothing:GetCurrentOutfitList', function(rows)
        if not ClothingUi.list then return end
        SendClothingNUIMessage({
            type = 'refreshOutfitList',
            outfits = ClothingBuildOutfits(rows),
            maxOutfits = math.max(0, math.floor(tonumber(ClothingConfig.MaxSavedOutfits) or 0)),
        })
    end)
end

local ClothingWatchdogRunning = false

--- Closes every tailor screen. Used when the player dies / is cuffed mid-session
--- and by the watchdog; safe to call when nothing is open.
function ClothingForceClose()
    local wasWearable, wasEditor = ClothingUi.wearable, ClothingUi.editor
    if wasWearable then OpenWearableMenu(false) end
    if wasEditor then OpenShopMenu(false) end
    OpenOutfitListMenu(false)
    SendClothingNUIMessage({ type = 'forceClose' })
    SetNuiFocus(false, false)
    ClothingUi.list, ClothingUi.editor, ClothingUi.wearable = false, false, false
end

function ClothingStartWatchdog()
    if ClothingWatchdogRunning then return end
    ClothingWatchdogRunning = true
    CreateThread(function()
        -- Ends as soon as every screen is closed.
        while ClothingUi.list or ClothingUi.editor or ClothingUi.wearable do
            Wait(500)
            local ped = PlayerPedId()
            if not DoesEntityExist(ped) or IsPedDeadOrDying(ped, true) or IsPedCuffed(ped) then
                ClothingForceClose()
                break
            end
        end
        ClothingWatchdogRunning = false
    end)
end

function OpenOutfitListMenu(show, shopName, keepInstance)
    if not show then
        ClothingUi.list = false
        WardrobeMode = false
        -- Eye-button previews are visual only. Restore the persisted outfit when
        -- leaving the outfit list so a preview never becomes the active outfit.
        if OutfitPreviewActive then
            RestoreCurrentClothesOnClose()
        end
        if ClothingConfig.Instance and not keepInstance then
            TriggerServerEvent('jrs_clothing:leaveInstance')
        end
        SendClothingNUIMessage(
            {
                type = "closeOutfitListMenu",

            }
        )
        PlaySound("INFO_HIDE", "HUD_SHOP_SOUNDSET")
        ClearPedTasks(PlayerPedId())
        FreezeEntityPosition(PlayerPedId(), false)
        SetNuiFocus(false, false)
        CreatorLight = false
        ContextualDataOn = false
        KillCamera()
        if lamp or lamp2 then
            DeleteObject(lamp)
            DeleteObject(lamp2)
            lamp = nil
            lamp2 = nil
        end
        if LeaveClothingFittingRoom then
            LeaveClothingFittingRoom()
        end
    elseif show then
        ClothingUi.list = true
        ClothingStartWatchdog()
        -- Nothing on the ped has changed yet in this tailor session.
        if not keepInstance then ClothingSessionDirty = false end
        if ClothingConfig.Instance and not keepInstance then
            TriggerServerEvent('jrs_clothing:enterInstance')
        end
        Callback.triggerServer('jrs_clothing:GetCurrentOutfitList', function(datatable)
            if datatable then
                local outfits = ClothingBuildOutfits(datatable)
                -- Essayer de créer une caméra fixe, sinon utiliser la caméra libre
                if shopName then
                    CurrentShopName = shopName
                    local fixedCamCreated = CreateFixedCamera(shopName)
                    if not fixedCamCreated then
                        camera(2.8, -0.15)
                    end
                else
                    camera(2.8, -0.15)
                end
                Light()
                local hasSingleItems = ClothingConfig.SingleItemCategory and next(ClothingConfig.SingleItemCategory) ~= nil or false
                SendClothingNUIMessage(UiFields(
                    {
                        type = "openOutfitListMenu",
                        outfits = outfits,
                        hasSingleItems = hasSingleItems,
                        maxOutfits = math.max(0, math.floor(tonumber(ClothingConfig.MaxSavedOutfits) or 0)),
                        wardrobe = WardrobeMode == true,
                        shopName = CurrentShopName,
                        discounts = DiscountInfo(),
                    })
                )
                PlaySound("INFO", "HUD_SHOP_SOUNDSET")
                SetNuiFocus(true, true)
                -- Freeze BEFORE the idle anim: IdleAnim() waits 2x the anim
                -- length, so closing during that window used to unfreeze
                -- first and then re-freeze the player out in the world.
                FreezeEntityPosition(PlayerPedId(), true)
                Citizen.CreateThread(IdleAnim)
            end
        end)
    end
end

Playerjob, PlayerJobGrade = nil, nil
function OpenShopMenu(show, outfitid, keepInstance, skipRestore)
    if not show then
        ClothingUi.editor = false
        ClothingModifyingId = nil
        if ClothingConfig.Instance and not keepInstance then
            TriggerServerEvent('jrs_clothing:leaveInstance')
        end
        if lamp or lamp2 then
            DeleteObject(lamp)
            DeleteObject(lamp2)
            lamp = nil
            lamp2 = nil
        end
        -- skipRestore: the caller just applied the saved outfit itself.
        if skipRestore then
            OutfitPreviewActive = false
        else
            RestoreCurrentClothesOnClose()
        end
        ClearPedTasks(PlayerPedId())
        SendClothingNUIMessage(
            {
                type = "closeOutfitMenu",

            }
        )
        SetNuiFocus(false, false)
        PlaySound("INFO_HIDE", "HUD_SHOP_SOUNDSET")
        ClearPedTasks(PlayerPedId())
        FreezeEntityPosition(PlayerPedId(), false)
        CreatorLight = false
        ContextualDataOn = false
        KillCamera()
    elseif show then
        if not outfitid then OutfitPrice = 0 end
        ClothingModifyingId = outfitid and tostring(outfitid) or nil
        local ped = PlayerPedId()
        local job, grade
        Callback.triggerServer('jrs_clothing:GetCharJob', function(playerjob, playergrade)
            job, grade = playerjob, tonumber(playergrade)
        end)
        local jobDeadline = GetGameTimer() + 3000
        while (job == nil or grade == nil) and GetGameTimer() < jobDeadline do
            Wait(10)
        end
        job = job or "unemployed"
        grade = tonumber(grade) or 0
        Playerjob = job
        PlayerJobGrade = grade
        Callback.triggerServer('jrs_clothing:GetCurrentClothes', function(datatable)
            if IsPedMale(ped) then SelectedGender = "male" else SelectedGender = "female" end
            if outfitid then
                if datatable then
                    ClothesCache = datatable
                    for k, v in pairs(ClothesCache) do
                        if v.texture then
                            if type(v.texture) == "table" then
                                if v.texture.model ~= nil then
                                    v.texture.palette = v.texture.model
                                    v.texture.model = nil
                                end
                            end
                        end
                    end
                    for k, v in pairs(ClothingAssets[SelectedGender]) do
                        if ClothesCache[k] == nil then
                            ClothesCache[k] = {}
                            ClothesCache[k].model = 0
                            ClothesCache[k].texture = 0
                        end
                    end
                    OldClothesCache = deepcopy(ClothesCache)
                end
                -- Sauvegarder WearableCache (bodies_upper/lower)
                OldWearableCache = deepcopy(WearableCache)
            else
                -- new outfit = start from the clothes being worn. Single
                -- item mode stays empty: every piece in it is bought as an item.
                if not SingleItemMode and type(datatable) == "table" and next(datatable) ~= nil then
                    ClothesCache = deepcopy(datatable)
                    Equipped = Equipped or {}
                    for k, v in pairs(ClothesCache) do
                        if type(v) == "table" and (tonumber(v.model) or 0) > 0 then
                            Equipped[k] = IsClothingAssetAllowed(SelectedGender, k, v.model) == true
                        end
                    end
                else
                    ClothesCache = {}
                end
                for k, v in pairs(ClothesCache) do
                    if v.texture then
                        if type(v.texture) == "table" then
                            if v.texture.model ~= nil then
                                v.texture.palette = v.texture.model
                                v.texture.model = nil
                            end
                        end
                    end
                end
                for k, v in pairs(ClothingAssets[SelectedGender]) do
                    if ClothesCache[k] == nil then
                        ClothesCache[k] = {}
                        ClothesCache[k].model = 0
                        ClothesCache[k].texture = 0
                    end
                end
                OldClothesCache = deepcopy(ClothesCache)
                -- Sauvegarder WearableCache (bodies_upper/lower)
                OldWearableCache = deepcopy(WearableCache)
            end
            -- Build single item categories lookup for filtering
            local singleItemCats = {}
            if ClothingConfig.SingleItemCategory then
                for _, cats in pairs(ClothingConfig.SingleItemCategory) do
                    for _, cat in ipairs(cats) do
                        singleItemCats[cat] = true
                    end
                end
            end

            -- Build items in the exact same order as the visible tabs.
            -- Never iterate menu groups with pairs(): Lua table order is not stable
            -- and was the root cause of weapons/upper/head rows appearing mixed.
            local items = {}
            local menuDefinition = menucategories[SelectedGender]
            for _, key in ipairs(menuDefinition.categories) do
                if key ~= "admin" or ClothingConfig.DevMode then
                    for _, cat in ipairs(menuDefinition[key] or {}) do
                        -- Single-item categories used to be hidden from the normal
                        -- shop so they could only be bought from the single-item
                        -- menu. That menu has no button in the NUI, so hiding them
                        -- made jewelry_rings_right / coats_heavy impossible to buy
                        -- at all. They now appear in the normal shop as well.
                        local includeCategory = true
                        if SingleItemMode and not singleItemCats[cat] then
                            includeCategory = false
                        end

                        if includeCategory then
                            local assetList = ClothingAssets[SelectedGender][cat]
                            if assetList == nil then
                                JRSClothingDebug("Asset category not found: %s", tostring(cat))
                            elseif next(assetList) ~= nil then
                                local allowed = true
                                if ClothingConfig.JobLocked and ClothingConfig.JobLocked[cat] then
                                    allowed = false
                                    for _, j in ipairs(ClothingConfig.JobLocked[cat]) do
                                        if Playerjob ~= nil and PlayerJobGrade ~= nil and j[1] == Playerjob and tonumber(j[2]) <= tonumber(PlayerJobGrade) then
                                            allowed = true
                                            break
                                        end
                                    end
                                end
                                if allowed then
                                    local entry = BuildClothingItem(cat, key)
                                    if entry then
                                        entry.category = key -- authoritative UI tab; never infer it in NUI
                                        table.insert(items, entry)
                                    end
                                end
                            end
                        end
                    end
                end
            end

            -- Add skin category and body selectors only when not in single item mode
            if not SingleItemMode then
                local wearableUpper = WearableStates[SelectedGender] and WearableStates[SelectedGender]["bodies_upper"] or {}
                local wearableLower = WearableStates[SelectedGender] and WearableStates[SelectedGender]["bodies_lower"] or {}
                local assetsUpper = GetBodyAssetIndices(SelectedGender, "bodies_upper")
                local assetsLower = GetBodyAssetIndices(SelectedGender, "bodies_lower")

                local upperMode = "mp"
                local upperValue = 1
                if WearableCache["bodies_upper"] and WearableCache["bodies_upper"].model and WearableCache["bodies_upper"].model > #wearableUpper then
                    upperMode = "npc"
                    upperValue = GetBodyAssetUiIndex(SelectedGender, "bodies_upper",
                        WearableCache["bodies_upper"].model - #wearableUpper)
                elseif WearableCache["bodies_upper"] and WearableCache["bodies_upper"].model then
                    upperValue = WearableCache["bodies_upper"].model
                end

                local lowerMode = "mp"
                local lowerValue = 1
                if WearableCache["bodies_lower"] and WearableCache["bodies_lower"].model and WearableCache["bodies_lower"].model > #wearableLower then
                    lowerMode = "npc"
                    lowerValue = GetBodyAssetUiIndex(SelectedGender, "bodies_lower",
                        WearableCache["bodies_lower"].model - #wearableLower)
                elseif WearableCache["bodies_lower"] and WearableCache["bodies_lower"].model then
                    lowerValue = WearableCache["bodies_lower"].model
                end

                table.insert(items, {
                    id = "bodies_upper",
                    name = ClothingLang.Label("bodies_upper"),
                    category = "skin",
                    selectorType = "bodySelector",
                    contextual = "variation",
                    wearableCount = #wearableUpper,
                    npcCount = #assetsUpper,
                    bodyMode = upperMode,
                    value = upperValue,
                })
                table.insert(items, {
                    id = "bodies_lower",
                    name = ClothingLang.Label("bodies_lower"),
                    category = "skin",
                    selectorType = "bodySelector",
                    contextual = "variation",
                    wearableCount = #wearableLower,
                    npcCount = #assetsLower,
                    bodyMode = lowerMode,
                    value = lowerValue,
                })
                table.insert(items, { id = "smart_body", category = "skin", selectorType = "smartBody" })
            end

            -- Build categories based on which have items
            local usedCats = {}
            for _, item in ipairs(items) do
                usedCats[item.category] = true
            end
            local categories = {}
            for _, k in ipairs(menucategories[SelectedGender].categories) do
                if usedCats[k] then
                    if k == "admin" then
                        if ClothingConfig.DevMode then
                            table.insert(categories,
                                { id = k, name = k })
                        end
                    else
                        table.insert(categories,
                            { id = k, name = k })
                    end
                end
            end
            if not SingleItemMode then
                table.insert(categories, { id = "skin", name = "skin" })
            end

            -- Send NUI message
            local nuiData = {
                type = "openOutfitMenu",
                categories = categories,
                items = items,
            }
            if SingleItemMode then
                nuiData.singleItemMode = true
            end
            if outfitid then
                nuiData.menu = "modify"
                nuiData.outfitId = outfitid
            end
            nuiData.shopName = CurrentShopName
            nuiData.discounts = DiscountInfo()
            nuiData.maxOutfits = math.max(0, math.floor(tonumber(ClothingConfig.MaxSavedOutfits) or 0))
            ClothingUi.editor = true
            ClothingStartWatchdog()
            SendClothingNUIMessage(UiFields(nuiData))
            CalculatePrice()

            PlaySound("INFO", "HUD_SHOP_SOUNDSET")
            SetNuiFocus(true, true)
            FreezeEntityPosition(PlayerPedId(), true) -- before IdleAnim's long Wait (see list menu)
            Citizen.CreateThread(IdleAnim)
        end)
    end
end

if ClothingConfig.ClothesManagement.Command then
    RegisterCommand(ClothingConfig.ClothesManagement.Command, function()
        OpenWearableMenu(true)
    end, false)
end

-- Raw keys fire regardless of NUI focus, so F1/F2/F3 used to trigger while
-- typing in chat, inside the tailor (F1 killed the shop camera and left the ped
-- frozen in the fitting room), in the barber chair, dead or cuffed.
function ClothingHotkeyAllowed()
    if IsNuiFocused() or IsPauseMenuActive() then return false end
    if CreatorLight == true or CreatorMode == true then return false end
    if type(IsClothingRoomBusy) == 'function' and IsClothingRoomBusy() then return false end
    local ped = PlayerPedId()
    if IsPedDeadOrDying(ped, true) or IsPedCuffed(ped) then return false end
    if LocalPlayer and LocalPlayer.state and LocalPlayer.state.jrs_appearance_paused then return false end
    if GetResourceState('jrs_barber') == 'started' then
        local ok, busy = pcall(function() return exports.jrs_barber:IsBarberBusy() end)
        if ok and busy == true then return false end
    end
    return true
end

-- F1 / F2 are polled by ONE thread further down (single raw-key loop).

-- Get Naked Toggle State
local isNaked = false

-- A newly selected character is always loaded from its canonical outfit.
-- Do not carry the previous character's local F2 toggle state across swaps.
RegisterNetEvent('jrs:SelectedCharacter', function()
    isNaked = false
end)

-- Internal function to handle naked/clothed toggle
local function ToggleNaked(notify)
    local ped = PlayerPedId()
    if IsPedDeadOrDying(ped, true) then
        return false
    end

    if not isNaked then
        -- Remove all clothes and show MP body
        RemoveAllClothesExceptEssentials(ped)
        isNaked = true
        if notify then
            exports.jrs_core:getCoreApi().NotifyRightTip(_U('clothing_clothes_removed_mp_body_displayed'), 5000)
        end
        return true
    else
        -- Reload clothes from server
        Callback.triggerServer('jrs_clothing:GetCurrentClothes', function(datatable, id)
            if IsPedMale(PlayerPedId()) then SelectedGender = "male" else SelectedGender = "female" end
            if datatable then
                TriggerEvent("jrs_clothes:clotheitem", datatable, id)
                isNaked = false
                if notify then
                    exports.jrs_core:getCoreApi().NotifyRightTip(_U('clothing_clothes_reloaded'), 5000)
                end
            end
        end)
        return true
    end
end

-- Internal function to set specific naked state
local function SetNaked(naked, notify)
    local ped = PlayerPedId()
    if IsPedDeadOrDying(ped, true) then
        return false
    end

    if naked and not isNaked then
        -- Get naked
        RemoveAllClothesExceptEssentials(ped)
        isNaked = true
        if notify then
            exports.jrs_core:getCoreApi().NotifyRightTip(_U('clothing_clothes_removed_mp_body_displayed'), 5000)
        end
        return true
    elseif not naked and isNaked then
        -- Get dressed
        Callback.triggerServer('jrs_clothing:GetCurrentClothes', function(datatable, id)
            if IsPedMale(PlayerPedId()) then SelectedGender = "male" else SelectedGender = "female" end
            if datatable then
                TriggerEvent("jrs_clothes:clotheitem", datatable, id)
                isNaked = false
                if notify then
                    exports.jrs_core:getCoreApi().NotifyRightTip(_U('clothing_clothes_reloaded'), 5000)
                end
            end
        end)
        return true
    end
    return false
end

-- Event: Toggle between naked and clothed
-- Usage: TriggerEvent('jrs_clothing:toggleNaked', true) -- true for notification, false or nil to disable
RegisterNetEvent('jrs_clothing:toggleNaked', function(notify)
    ToggleNaked(notify)
end)

-- Event: Set specific naked state
-- Usage: TriggerEvent('jrs_clothing:setNaked', true, true) -- (naked: true/false, notify: true/false)
RegisterNetEvent('jrs_clothing:setNaked', function(naked, notify)
    SetNaked(naked, notify)
end)

-- Event: Get current naked state
-- Usage: local state = exports.jrs_clothing:IsPlayerNaked()
RegisterNetEvent('jrs_clothing:getNakedState', function()
    return isNaked
end)

-- Export for other scripts to check naked state
exports('IsPlayerNaked', function()
    return isNaked
end)

-- Export for other scripts to toggle naked
exports('ToggleNaked', function(notify)
    return ToggleNaked(notify)
end)

-- Export for other scripts to set naked state
exports('SetNaked', function(naked, notify)
    return SetNaked(naked, notify)
end)

-- Get Naked Command: Toggle between naked (MP body only) and clothed
RegisterCommand("getnaked", function()
    local ped = PlayerPedId()
    if not DoesEntityExist(ped) or IsPedDeadOrDying(ped, true) then return end
    ToggleNaked(true)
end, false)

-- One raw-key loop for F1 (wearables) and F2 (get naked). It used to be
-- separate threads polling every frame. There is no F3 character switch: the
-- server only lets an admin open the selector in-game (jrs_character
-- AdminOpenCharacterSelector, token-gated), so a player hotkey cannot work.
do
    local cm = ClothingConfig.ClothesManagement
    local f1, f2 = cm.Keybind, cm.GetNakedKeybind
    if f1 or f2 then
        local nakedCooldownUntil = 0
        CreateThread(function()
            while true do
                Wait(0)
                local now = GetGameTimer()
                if f1 and IsRawKeyPressed(f1) and ClothingHotkeyAllowed() then
                    OpenWearableMenu(true)
                    Wait(250)
                elseif f2 and now >= nakedCooldownUntil and IsRawKeyPressed(f2) and ClothingHotkeyAllowed() then
                    local ped = PlayerPedId()
                    -- Prevent accidental undressing during death, loading, or clothing transitions
                    if not IsPedDeadOrDying(ped, true)
                        and not (LocalPlayer and LocalPlayer.state and LocalPlayer.state.jrs_appearance_paused)
                        and not (type(exports.jrs_clothing.IsClothingBusy) == 'function' and exports.jrs_clothing:IsClothingBusy()) then
                        nakedCooldownUntil = now + 2000
                        ToggleNaked(true)
                    end
                end
            end
        end)
    end
end

local QuickWearableOpenToken = 0
local QuickWearableRemoveOrder = { 'head', 'neck', 'torso', 'shirts', 'legs', 'feet', 'hands', 'weapons', 'accessories' }

local function NormalizeQuickWearableClothes(data)
    if type(data) ~= 'table' then return {} end
    for _, value in pairs(data) do
        if type(value) == 'table' and type(value.texture) == 'table' and value.texture.model ~= nil then
            value.texture.palette = value.texture.model
            value.texture.model = nil
        end
    end
    return data
end

local function HasQuickWearableClothes(data)
    if type(data) ~= 'table' then return false end
    for _, value in pairs(data) do
        if type(value) == 'table' and tonumber(value.model or 0) > 0 then
            return true
        end
    end
    return false
end

local function EnsureQuickWearableCache(data)
    data = NormalizeQuickWearableClothes(type(data) == 'table' and data or {})
    if ClothingAssets and ClothingAssets[SelectedGender] then
        for category in pairs(ClothingAssets[SelectedGender]) do
            if data[category] == nil then
                data[category] = { model = 0, texture = 0 }
            end
        end
    end
    return data
end

local function BuildQuickWearableItems(sourceClothes)
    local ped = PlayerPedId()
    local items = {}
    local clothes = EnsureQuickWearableCache(sourceClothes)
    -- Body adjustment is fully automated to match worn clothes.
    table.insert(items, { id = 'smart_body', category = 2, selectorType = 'smartBody' })

    local equipped = GetCategoriesEquiped(ped)
    for _, category in ipairs(wearablecategories or {}) do
        local categoryHash = joaat(category)
        local data = clothes[category]
        local modelIndex = data and tonumber(data.model or 0) or 0
        if equipped[categoryHash] and modelIndex > 0 then
            local categoryAssets = ClothingAssets[SelectedGender] and ClothingAssets[SelectedGender][category]
            local modelData = categoryAssets and categoryAssets[modelIndex]
            local textureIndex = nil
            if type(data.texture) == 'table' then textureIndex = tonumber(data.texture.palette) else textureIndex = tonumber(data.texture) end
            local variant = modelData and textureIndex and modelData[textureIndex]
            local shopHash = variant and variant.hash
            if shopHash then
                local isFemale = SelectedGender ~= 'male'
                local ok, count = pcall(GetShopItemNumWearableStates, shopHash, isFemale, true)
                count = ok and tonumber(count) or 0
                if count and count > 0 then
                    table.insert(items, {
                        id = category,
                        name = ClothingLang.Label(category),
                        category = 1,
                        selectorType = 'slider',
                        totalAmount = count,
                        value = 1,
                    })
                end
            end
        end
    end

    for _, groupName in ipairs(QuickWearableRemoveOrder) do
        local group = ClothingConfig.Removecategories and ClothingConfig.Removecategories[groupName]
        local canDisplay = false
        if type(group) == 'table' then
            for _, category in ipairs(group) do
                local data = clothes[category]
                if data and tonumber(data.model or 0) > 0 and equipped[joaat(category)] then
                    canDisplay = true
                    break
                end
            end
        end
        if canDisplay then
            table.insert(items, {
                id = groupName,
                name = (ClothingLang.Categories['Remove_' .. groupName] and ClothingLang.Label('Remove_' .. groupName))
                    or _U('clothing_remove_items_of', tostring(groupName)),
                category = 1,
                selectorType = 'button',
                buttonText = _U('clothing_on_off'),
            })
        end
    end

    return items, clothes
end

local function SendQuickWearableRefresh(items, outfitId, loading)
    SendClothingNUIMessage({
        type = 'refreshMyOutfitMenu',
        myItems = items or {},
        outfitId = tonumber(outfitId) or 0,
        quickWearable = true,
        loading = loading == true,
    })
end

function OpenWearableMenu(show)
    QuickWearableOpenToken = QuickWearableOpenToken + 1
    local token = QuickWearableOpenToken

    -- F1 is deliberately independent from the shop camera and contextual panels.
    if type(KillCamera) == 'function' then KillCamera(true) end

    if not show then
        ClothingUi.wearable = false
        SendClothingNUIMessage({ type = 'closeMyOutfitMenu' })
        SetNuiFocus(false, false)
        PlaySound('INFO_HIDE', 'HUD_SHOP_SOUNDSET')
        ClearPedTasks(PlayerPedId())
        return
    end

    local ped = PlayerPedId()
    SelectedGender = IsPedMale(ped) and 'male' or 'female'
    OldWearableCache = deepcopy(WearableCache or {})

    -- Open immediately. Never make the player wait for SQL or a remote callback.
    ClothingUi.wearable = true
    ClothingStartWatchdog()
    SendClothingNUIMessage({
        type = 'openMyOutfitMenu',
        myItems = {},
        outfitId = 0,
        quickWearable = true,
        loading = true,
    })
    PlaySound('INFO', 'HUD_SHOP_SOUNDSET')
    SetNuiFocus(true, true)

    local resolved = false
    Callback.triggerServer('jrs_clothing:GetCurrentClothes', function(datatable, id)
        if token ~= QuickWearableOpenToken then return end
        resolved = true
        SelectedGender = IsPedMale(PlayerPedId()) and 'male' or 'female'

        local source = datatable
        if not HasQuickWearableClothes(source) and HasQuickWearableClothes(ClothesCache) then
            source = deepcopy(ClothesCache)
        end
        if not HasQuickWearableClothes(source) and type(CaptureCurrentJRSClothes) == 'function' then
            source = CaptureCurrentJRSClothes(PlayerPedId())
        end

        ClothesCache = EnsureQuickWearableCache(source)
        OldClothesCache = deepcopy(ClothesCache)
        if ClothingConfig and ClothingConfig.SmartBodyFit ~= false and SmartBodyFit then
            SmartBodyFit(ClothesCache, PlayerPedId(), true)
        end
        local items = BuildQuickWearableItems(ClothesCache)
        OldWearableCache = deepcopy(WearableCache or {})
        SendQuickWearableRefresh(items, id, false)
    end)

    -- Local fallback: if the server is slow/broken, F1 still becomes usable quickly.
    CreateThread(function()
        Wait(650)
        if token ~= QuickWearableOpenToken or resolved then return end

        SelectedGender = IsPedMale(PlayerPedId()) and 'male' or 'female'
        local source = HasQuickWearableClothes(ClothesCache) and deepcopy(ClothesCache) or nil
        if not HasQuickWearableClothes(source) and type(CaptureCurrentJRSClothes) == 'function' then
            source = CaptureCurrentJRSClothes(PlayerPedId())
        end
        ClothesCache = EnsureQuickWearableCache(source)
        if ClothingConfig and ClothingConfig.SmartBodyFit ~= false and SmartBodyFit then
            SmartBodyFit(ClothesCache, PlayerPedId(), true)
        end
        if not HasQuickWearableClothes(OldClothesCache) then OldClothesCache = deepcopy(ClothesCache) end
        local items = BuildQuickWearableItems(ClothesCache)
        OldWearableCache = deepcopy(WearableCache or {})
        SendQuickWearableRefresh(items, 0, false)
    end)
end

local FirstinitCreator = false
RegisterNetEvent('jrs_clothing:ResetClothesMenuCreator', function()
    FirstinitCreator = false
    ClothesCache = {}
end)

RegisterNetEvent('jrs_clothing:OpenClothesMenuCreator', function()
    CreatorMode = true
    TriggerServerEvent('jrs_clothing:onboardingStage', 'clothing')

    Light()
    if IsPedMale(PlayerPedId()) then SelectedGender = "male" else SelectedGender = "female" end
    if FirstinitCreator == false then
        RemoveAllClothesExceptEssentials(PlayerPedId())
        ClothesCache = {}
        FirstinitCreator = true
        for k, v in pairs(ClothesCache) do
            if v.texture then
                if type(v.texture) == "table" then
                    if v.texture.model ~= nil then
                        v.texture.palette = v.texture.model
                        v.texture.model = nil
                    end
                end
            end
        end
        for k, v in pairs(ClothingAssets[SelectedGender]) do
            if ClothesCache[k] == nil then
                ClothesCache[k] = {}
                ClothesCache[k].model = 0
                ClothesCache[k].texture = 0
            end
        end
    end

    OldClothesCache = deepcopy(ClothesCache)
    if type(baseskin) ~= "table" then
        baseskin = {}
    end

    -- Capture base body parts with their original albedo (skin color)
    local ped = PlayerPedId()

    -- only record the base body when none is known. With a smart-fit
    -- NPC body on, "what's equipped now" is the NPC body, and overwriting the
    -- base with it (plus its albedo) is what swapped the player's skin.
    -- Skin albedo is resolved lazily by SmartBodySkinAlbedo from the MP body.
    for _, bodyCat in ipairs({ "bodies_upper", "bodies_lower" }) do
        if not baseskin[bodyCat] or baseskin[bodyCat] == 0 then
            baseskin[bodyCat] = GetComponentEquiped(ped, bodyCat)
        end
    end

    local categories = {}

    for _, k in ipairs(menucategories[SelectedGender].categories) do
        if k == "admin" then
            if ClothingConfig.DevMode then
                table.insert(categories,
                    { id = k, name = k })
            end
        else
            table.insert(categories,
                { id = k, name = k })
        end
    end
    table.insert(categories, { id = "skin", name = "skin" })

    local items = {}
    local menuDefinition = menucategories[SelectedGender]
    for _, key in ipairs(menuDefinition.categories) do
        if key ~= "admin" or ClothingConfig.DevMode then
            for _, cat in ipairs(menuDefinition[key] or {}) do
                local assetList = ClothingAssets[SelectedGender][cat]
                if assetList == nil then
                    JRSClothingDebug("Asset category not found: %s", tostring(cat))
                elseif next(assetList) ~= nil then
                    local allowed = true
                    if ClothingConfig.JobLocked and ClothingConfig.JobLocked[cat] then
                        allowed = false
                        for _, j in ipairs(ClothingConfig.JobLocked[cat]) do
                            if Playerjob ~= nil and PlayerJobGrade ~= nil and j[1] == Playerjob and tonumber(j[2]) <= tonumber(PlayerJobGrade) then
                                allowed = true
                                break
                            end
                        end
                    end
                    if allowed then
                        local entry = BuildClothingItem(cat, key)
                        if entry then
                            entry.category = key
                            table.insert(items, entry)
                        end
                    end
                end
            end
        end
    end

    local wearableUpperC = #WearableStates[SelectedGender]["bodies_upper"]
    local wearableLowerC = #WearableStates[SelectedGender]["bodies_lower"]

    local upperModeC = "mp"
    local upperValueC = 1
    if WearableCache["bodies_upper"] and WearableCache["bodies_upper"].model and WearableCache["bodies_upper"].model > wearableUpperC then
        upperModeC = "npc"
        upperValueC = GetBodyAssetUiIndex(SelectedGender, "bodies_upper",
            WearableCache["bodies_upper"].model - wearableUpperC)
    elseif WearableCache["bodies_upper"] and WearableCache["bodies_upper"].model then
        upperValueC = WearableCache["bodies_upper"].model
    end

    local lowerModeC = "mp"
    local lowerValueC = 1
    if WearableCache["bodies_lower"] and WearableCache["bodies_lower"].model and WearableCache["bodies_lower"].model > wearableLowerC then
        lowerModeC = "npc"
        lowerValueC = GetBodyAssetUiIndex(SelectedGender, "bodies_lower",
            WearableCache["bodies_lower"].model - wearableLowerC)
    elseif WearableCache["bodies_lower"] and WearableCache["bodies_lower"].model then
        lowerValueC = WearableCache["bodies_lower"].model
    end

    table.insert(items, {
        id = "bodies_upper",
        name = ClothingLang.Label("bodies_upper"),
        category = "skin",
        selectorType = "bodySelector",
        contextual = "variation",
        wearableCount = wearableUpperC,
        npcCount = #GetBodyAssetIndices(SelectedGender, "bodies_upper"),
        bodyMode = upperModeC,
        value = upperValueC,
    })
    table.insert(items, {
        id = "bodies_lower",
        name = ClothingLang.Label("bodies_lower"),
        category = "skin",
        selectorType = "bodySelector",
        contextual = "variation",
        wearableCount = wearableLowerC,
        npcCount = #GetBodyAssetIndices(SelectedGender, "bodies_lower"),
        bodyMode = lowerModeC,
        value = lowerValueC,
    })
    table.insert(items, { id = "smart_body", category = "skin", selectorType = "smartBody" })

    -- Creator uses the exact same tab isolation rules as the normal store.
    -- Never show an empty category after job/asset filtering.
    local creatorUsedCats = {}
    for _, item in ipairs(items) do creatorUsedCats[item.category] = true end
    categories = {}
    for _, k in ipairs(menucategories[SelectedGender].categories) do
        if creatorUsedCats[k] and (k ~= "admin" or ClothingConfig.DevMode) then
            table.insert(categories, {
                id = k,
                name = k
            })
        end
    end
    if creatorUsedCats.skin then
        table.insert(categories, { id = "skin", name = "skin" })
    end

    ClothingUi.editor = true
    ClothingStartWatchdog()
    SendClothingNUIMessage(UiFields(
        {
            type = "openOutfitMenu",
            categories = categories,
            items = items,
            menu = "creator",
            discounts = DiscountInfo(),
        })
    )
    CalculatePrice()

    PlaySound("INFO", "HUD_SHOP_SOUNDSET")
    SetNuiFocus(true, true)
end)

RegisterNetEvent('jrs_appearance:startOnboarding', function(stage)
    if stage == 'barber' then
        TriggerEvent('jrs_barber:OpenBarberMenuCreator')
        return
    end
    TriggerEvent('jrs_clothing:ResetClothesMenuCreator')
    TriggerEvent('jrs_clothing:OpenClothesMenuCreator')
end)
