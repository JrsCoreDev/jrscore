-- jrs_barber: overlays domain.
local Runtime = JRSBarber.Client

-------- OVERLAYS --------
Runtime.textureId = -1

function Runtime.RemoveOverlays(ped)
    Callback.triggerServer("jrs_barber:GetCurrentOverlays", function(makeup, permanent)
        permanent = type(permanent) == "table" and permanent or {}
        BarberOverlayLayers = BarberDeepcopy(BarberBaseOverlay)
        for k, v in pairs(BarberOverlayLayers) do
            for key, value in pairs(permanent) do
                if v.name == value.name then
                    -- Replace direct assignment with field updates
                    for field, val in pairs(value) do
                        BarberOverlayLayers[k][field] = val
                    end
                end
            end
        end
        Wait(200)
        UpdateOverlay(ped)
    end)
end

local BarberOverlayUpdateRunning = false
local BarberOverlayUpdateQueued = false
local BarberOverlayUpdatePed = nil
local BarberOverlayUpdateLayers = nil

local function ApplyBarberOverlayTexture(ped)
    if IsPedMale(ped) then
        Runtime.activeSkinTexture = BarberTextureTypes["male"]
    else
        Runtime.activeSkinTexture = BarberTextureTypes["female"]
    end
    local albedo = WaitForBarberAlbedo(ped, 5000)
    Runtime.activeSkinTexture.albedo = albedo
    if Runtime.textureId ~= -1 then
        Citizen.InvokeNative(0xB63B9178D0F58D82, Runtime.textureId) -- reset texture
        Citizen.InvokeNative(0x6BEFAA907B076859, Runtime.textureId) -- remove texture
    end
    Runtime.textureId = Citizen.InvokeNative(0xC5E7204F322E49EB, Runtime.activeSkinTexture.albedo,
        Runtime.activeSkinTexture.normal, Runtime.activeSkinTexture.material)
    local attempts = 0
    repeat
        attempts = attempts + 1
        Citizen.InvokeNative(0xB63B9178D0F58D82, Runtime.textureId)
        Citizen.InvokeNative(0x6BEFAA907B076859, Runtime.textureId)
        Runtime.textureId = Citizen.InvokeNative(0xC5E7204F322E49EB, Runtime.activeSkinTexture.albedo,
            Runtime.activeSkinTexture.normal, Runtime.activeSkinTexture.material)
        Citizen.Wait(10)
    until Runtime.textureId ~= -1 or attempts > 20

    if Runtime.textureId == -1 then return false end

    for _, v in pairs(BarberOverlayUpdateLayers or BarberOverlayLayers or {}) do
        if v.visibility and tonumber(v.visibility) ~= 0 then
            local tx_id = v.tx_id
            local tx_normal = v.tx_normal or 0
            local tx_material = v.tx_material or 0

            if BarberOverlaysInfo and BarberOverlaysInfo[v.name] then
                local info = nil
                if v.tx_id_index and BarberOverlaysInfo[v.name][v.tx_id_index] then
                    info = BarberOverlaysInfo[v.name][v.tx_id_index]
                elseif type(tx_id) == "number" and tx_id > 0 and tx_id <= #BarberOverlaysInfo[v.name] then
                    info = BarberOverlaysInfo[v.name][tx_id]
                else
                    for _, entry in ipairs(BarberOverlaysInfo[v.name]) do
                        if entry.id == tx_id then
                            info = entry
                            break
                        end
                    end
                end

                if info then
                    if info.id and (not tx_id or tx_id == 0 or (type(tx_id) == "number" and tx_id <= #BarberOverlaysInfo[v.name] and tx_id > 0)) then
                        tx_id = info.id
                    end
                    if (tx_normal == 0 or not tx_normal) and info.normal then
                        tx_normal = info.normal
                    end
                    if (tx_material == 0 or not tx_material) and (info.ma or info.material) then
                        tx_material = info.ma or info.material
                    end
                end
            end

            local tx_opacity = tonumber(v.tx_opacity)
            if not tx_opacity or tx_opacity <= 0.0 then tx_opacity = 1.0 end
            local opacity = tonumber(v.opacity)
            if not opacity or opacity <= 0.0 then opacity = 1.0 end

            local overlay_id = Citizen.InvokeNative(0x86BB5FF45F193A02, Runtime.textureId, tx_id, tx_normal,
                tx_material, v.tx_color_type or 0, tx_opacity, v.tx_unk or 0)
            if (v.tx_color_type or 0) == 0 then
                Citizen.InvokeNative(0x1ED8588524AC9BE1, Runtime.textureId, overlay_id, v.palette or 0)
                Citizen.InvokeNative(0x2DF59FFE6FFD6044, Runtime.textureId, overlay_id, v.palette_color_primary or 0,
                    v.palette_color_secondary or 0, v.palette_color_tertiary or 0)
            end
            Citizen.InvokeNative(0x3329AAE2882FC8E4, Runtime.textureId, overlay_id, v.var or 0)
            Citizen.InvokeNative(0x6C76BC24F8BB709A, Runtime.textureId, overlay_id, opacity)
        end
    end

    -- Bake head/neck tattoos from jrs_tattoo onto the exact same composite texture
    if GetResourceState('jrs_tattoo') == 'started' and exports['jrs_tattoo'] and exports['jrs_tattoo'].GetHeadTattoos then
        local ok, headTattoos = pcall(function() return exports['jrs_tattoo']:GetHeadTattoos() end)
        if ok and type(headTattoos) == 'table' then
            for _, tattoo in ipairs(headTattoos) do
                local option = tattoo.option
                if option and option.id then
                    local overlayId = Citizen.InvokeNative(
                        0x86BB5FF45F193A02,
                        Runtime.textureId,
                        option.id,
                        option.normal or 0,
                        option.material or 0,
                        1,
                        1.0,
                        0
                    )
                    if overlayId then
                        Citizen.InvokeNative(0x3329AAE2882FC8E4, Runtime.textureId, overlayId, 0)
                        Citizen.InvokeNative(0x6C76BC24F8BB709A, Runtime.textureId, overlayId, 1.0)
                    end
                end
            end
        end
    end

    local textureDeadline = GetGameTimer() + 2500
    while not Citizen.InvokeNative(0x31DC8D3F216D8509, Runtime.textureId) and GetGameTimer() < textureDeadline do
        Citizen.Wait(0)
    end
    if not Citizen.InvokeNative(0x31DC8D3F216D8509, Runtime.textureId) then
        Citizen.InvokeNative(0x6BEFAA907B076859, Runtime.textureId)
        Runtime.textureId = -1
        return false
    end

    Citizen.InvokeNative(0x0B46E25761519058, ped, `heads`, Runtime.textureId)
    Citizen.InvokeNative(0x92DAABA2C1C10B0E, Runtime.textureId)
    Citizen.InvokeNative(0xCC8CA3E88256E58F, ped, 0, 1, 1, 1, false)
    -- Texture handle must be kept active on the ped; do NOT delete it here.
    -- Reapply facial expressions after ped variation update
    TriggerEvent('jrs_character:reapplyExpressions', ped)
    return true
end

function UpdateOverlay(ped, layers)
    BarberOverlayUpdatePed = ped or PlayerPedId()
    BarberOverlayUpdateLayers = layers
    if BarberOverlayUpdateRunning then
        -- Several colour/opacity sliders can fire while a metaped texture is
        -- still being built. Keep only one extra pass with the newest state.
        BarberOverlayUpdateQueued = true
        return true
    end

    BarberOverlayUpdateRunning = true
    local result = true
    repeat
        BarberOverlayUpdateQueued = false
        local ok, applied = pcall(ApplyBarberOverlayTexture, BarberOverlayUpdatePed)
        if not ok then
            print(('[jrs_barber] barber overlay update failed: %s'):format(tostring(applied)))
            result = false
            break
        end
        if applied == false then result = false end
        Citizen.Wait(0)
    until not BarberOverlayUpdateQueued

    BarberOverlayUpdateRunning = false
    return result
end

