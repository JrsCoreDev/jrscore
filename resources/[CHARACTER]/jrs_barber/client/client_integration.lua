-- jrs_barber: integration domain.
local Runtime = JRSBarber.Client

exports('CaptureCurrentBarber', CaptureCurrentJRSBarber)

RegisterNetEvent('jrs_barber:captureCurrent', function(skin)
    CreateThread(function()
        Wait(750)
        TriggerServerEvent(
            'jrs_barber:updatehairstyle',
            CaptureCurrentJRSBarber(PlayerPedId()),
            Runtime.ConvertLegacyJRSOverlays(skin),
            0
        )
    end)
end)

RegisterNetEvent('jrs_barber:loadbarberoverlay', function()
    Callback.triggerServer('jrs_barber:GetCurrentHairs', function(datatable, outfitid, makeup, permanent, exists, legacySkin)
        if exists ~= true then
            CreateThread(function()
                Wait(2500)
                local captured = CaptureCurrentJRSBarber(PlayerPedId())
                local convertedOverlays = Runtime.ConvertLegacyJRSOverlays(legacySkin)
                TriggerServerEvent('jrs_barber:updatehairstyle', captured, convertedOverlays, 0)
            end)
            return
        end
        if datatable then
            makeup = type(makeup) == "table" and makeup or {}
            permanent = type(permanent) == "table" and permanent or {}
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
            TriggerEvent("jrs_barber:clotheitem", datatable, outfitid, true, nil, nil, true)
        end
    end)
end)

RegisterNetEvent('jrs_barber:loadbarberoverlayOnCharacter', function(charid, ped)
    Callback.triggerServer('jrs_barber:GetCurrentHairsOnCharacter', function(datatable, outfitid, makeup, permanent)
        if type(datatable) == 'table' and next(datatable) ~= nil and ped and DoesEntityExist(ped) then
            -- Do not route selector previews through jrs_barber:clotheitem.
            -- That event owns the live player's shared editor cache, so several
            -- preview peds loading together could inherit another character's
            -- hair. Apply this character's saved hair/beard data directly.
            RemoveAllBarber(ped)
            local previewCache = BarberDeepcopy(datatable)
            ReequipAllhairstyle(ped, previewCache)
            BarberApplyEyeColour(ped, BarberResolveEyeIndex(previewCache, ped))
        end
    end, charid)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        if BarberViewStopAll then BarberViewStopAll('resource_stop') end
        BarberLightOff()
        if Runtime.textureId ~= -1 then
            Citizen.InvokeNative(0x6BEFAA907B076859, Runtime.textureId)
            Runtime.textureId = -1
        end
    end
end)
