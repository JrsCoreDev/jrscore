-- jrs_clothing client: shop prompts, the loadclothes event and resource cleanup.
-- Shared globals (read by other files of this resource): SelectedGender, baseskin

local clothstoreprompt

local promptkey = 0x760A9C6F -- G / INPUT_INTERACT_OPTION1
-- A small random int here can collide with the engine's own reserved prompt
-- groups (e.g. the built-in horse/satchel ownership group, which renders its
-- "Mine" label under the divider instead of our shop name). A hash of a
-- resource-unique string lands far outside that low range.
local PromptGroup = GetHashKey('jrs_clothing:shopPromptGroup')
local promptDescription = ClothingLang.Prompt.interact or ClothingLang.Prompt.open or "Open the tailor's store"
promptDescription = JrsLang.SanitizeNativeText(promptDescription, "Open tailor")
local promptTitle = ClothingLang.Prompt.title or "Tailor"
local shopPromptLabels = {}
local clothingShopBlips = {}

if ClothingConfig.NativePrompt == false and GetResourceState('jrs_interactions') ~= 'started' then
    ClothingConfig.NativePrompt = true
end

Citizen.CreateThread(function()
        Citizen.Wait(0)
        if ClothingConfig.NativePrompt == true then

            clothstoreprompt = PromptRegisterBegin()
            PromptSetControlAction(clothstoreprompt, promptkey)
            local promptText = CreateVarString(10, 'LITERAL_STRING', promptDescription)
            PromptSetText(clothstoreprompt, promptText)
            PromptSetEnabled(clothstoreprompt, true)
            PromptSetVisible(clothstoreprompt, true)
            -- G is a normal press. The previous Hold mode conflicted with
            -- IsControlJustPressed and made the prompt feel unreliable.
            PromptSetStandardMode(clothstoreprompt, true)
            PromptSetGroup(clothstoreprompt, PromptGroup)
            PromptRegisterEnd(clothstoreprompt)
        end
        local function toVector3(c)
            if not c then return vector3(0, 0, 0) end
            return vector3(tonumber(c.x) or 0.0, tonumber(c.y) or 0.0, tonumber(c.z) or 0.0)
        end

        for k,v in pairs(ClothingConfig.Shops) do
            local rawCoords = v
            if type(v) == "table" then
                rawCoords = v.shopCoords
            end
            local shopCoords = toVector3(rawCoords)
            -- Keep the text, not a VarString: see the prompt loop below.
            shopPromptLabels[k] = JrsLang.SanitizeNativeText(tostring(k or promptTitle), 'Tailor')
            local blip = Citizen.InvokeNative(0x554D9D53F696D002, 1664425300, shopCoords.x, shopCoords.y, shopCoords.z)
            if blip and blip ~= 0 then
                SetBlipSprite(blip, 1195729388)
                SetBlipScale(blip, 0.2)
                Citizen.InvokeNative(0x9CB1A1623062F402, blip, tostring(k))
                table.insert(clothingShopBlips, blip)
            end
            if ClothingConfig.NativePrompt == false and GetResourceState('jrs_interactions') == 'started' then
                exports.jrs_interactions:AddInteraction({
                    coords = shopCoords,
                    distance = 8.0, -- optional
                    interactDst = 4.0, -- optional
                    id = k, -- needed for removing interactions
                    options = {
                        {
                            label = ClothingLang.Prompt.interact,
                            action = function(entity, coords, args)
                                OpenClothingShopWithTransition(k)
                            end,
                        },
                    }
                })
            end

        end
end)

if ClothingConfig.NativePrompt == true then
    Citizen.CreateThread(function()
        while true do
            local sleep = 750
            local ped = PlayerPedId()
            local coords = GetEntityCoords(ped)
            for k, v in pairs(ClothingConfig.Shops) do
                local rawCoords = type(v) == "table" and v.shopCoords or v
                local shopCoords = vector3(rawCoords.x, rawCoords.y, rawCoords.z)
                local distance = #(coords - shopCoords)
                if distance < 12.0 then sleep = 0 end
                if distance < 2.0 and not CreatorLight then
                    -- A VarString points into the engine's short-lived string scratch
                    -- buffer, so it is made in the frame it is drawn. A handle cached at
                    -- startup can show another script's text, or nothing, once reused.
                    local label = CreateVarString(10, 'LITERAL_STRING', shopPromptLabels[k] or promptTitle)
                    PromptSetActiveGroupThisFrame(PromptGroup, label)
                    if IsControlJustPressed(0, promptkey) then
                        if not CreatorLight and GetResourceState('jrs_government') == 'started' then
                            local isClosed, reason, cityName = exports.jrs_government:IsFacilityClosed('clothing', shopCoords or k)
                            if isClosed then
                                local msg = _U('clothing_closed_notice', cityName or _U('clothing_closed_city'),
                                    (reason and reason ~= '') and (' (' .. reason .. ')') or '')
                                TriggerEvent('jrs_core:sendRightTipNotification', msg, 4500)
                                Wait(400)
                            else
                                OpenClothingShopWithTransition(k)
                                Wait(350)
                            end
                        else
                            OpenClothingShopWithTransition(k)
                            Wait(350)
                        end
                    end
                end
            end
            Citizen.Wait(sleep)
        end
    end)
end

if ClothingConfig.LoadClothesCommand then
    RegisterCommand(ClothingConfig.LoadClothesCommand, function (source, args, raw)
        Callback.triggerServer('jrs_clothing:GetCurrentClothes', function(datatable, id, _, hiddenCategories)
            if SetHiddenClothingCategories then SetHiddenClothingCategories(hiddenCategories) end
            if IsPedMale(PlayerPedId()) then SelectedGender = "male" else SelectedGender = "female" end
            if datatable then
                local loadclothes = false
                for k, v in pairs(datatable) do
                    if type(v) == "table" and (tonumber(v.model) or 0) > 0 then
                        loadclothes = true
                        break
                    end
                end
                if loadclothes then
                    TriggerEvent("jrs_clothes:clotheitem",datatable, id)
                end
            end
        end)
    end)

end

RegisterNetEvent('jrs_clothing:loadclothes', function()
    Callback.triggerServer('jrs_clothing:GetCurrentClothes', function(datatable, id, _, hiddenCategories)
        if SetHiddenClothingCategories then SetHiddenClothingCategories(hiddenCategories) end
        if IsPedMale(PlayerPedId()) then SelectedGender = "male" else SelectedGender = "female" end
        if type(baseskin) ~= 'table' then baseskin = {} end
        local ped = PlayerPedId()
        if not baseskin.bodies_upper or baseskin.bodies_upper == 0 then
            baseskin.bodies_upper = GetComponentEquiped(ped, 'bodies_upper')
        end
        if not baseskin.bodies_lower or baseskin.bodies_lower == 0 then
            baseskin.bodies_lower = GetComponentEquiped(ped, 'bodies_lower')
        end
        if datatable then
            local loadclothes = false
            for k, v in pairs(datatable) do
                if type(v) == "table" and (tonumber(v.model) or 0) > 0 then
                    loadclothes = true
                    break
                end
            end
            if loadclothes then
                TriggerEvent("jrs_clothes:clotheitem",datatable, id)
            end
        end
    end)
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName == GetCurrentResourceName() then
        for _, blip in ipairs(clothingShopBlips) do
            if DoesBlipExist(blip) then
                RemoveBlip(blip)
            end
        end
        clothingShopBlips = {}
    end
end)
