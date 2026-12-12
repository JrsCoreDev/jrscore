local C = AdminClient
local E = C.effects
local teleportBusy = false
E.teleport = function(p)
    if teleportBusy then
        return
    end
    teleportBusy = true
    C.close()
    local ped = PlayerPedId()
    local ok, err = pcall(function()
        FreezeEntityPosition(ped, true)
        DoScreenFadeOut(250)
        Wait(300)
        RequestCollisionAtCoord(p.x, p.y, p.z)
        SetEntityCoords(ped, p.x + 0.0, p.y + 0.0, p.z + 0.0, false, false, false, false)
        local deadline = GetGameTimer() + 5000
        while
            ped == PlayerPedId()
            and not HasCollisionLoadedAroundEntity(ped)
            and GetGameTimer() < deadline
        do
            Wait(25)
        end
    end)
    if DoesEntityExist(ped) then
        FreezeEntityPosition(ped, C.state.freeze == true or C.state.noclip == true)
    end
    DoScreenFadeIn(300)
    teleportBusy = false
    if not ok then
        error(err)
    end
end
E.waypoint = function()
    if not IsWaypointActive() then
        return C.tip((JRS_AR.text_87a73ab1b8e30e85))
    end
    local p = GetWaypointCoords()
    local ped = PlayerPedId()
    local start = GetEntityCoords(ped)
    FreezeEntityPosition(ped, true)
    DoScreenFadeOut(250)
    Wait(300)
    local found, z = false, nil
    for height = 1000, 0, -50 do
        RequestCollisionAtCoord(p.x, p.y, height + 0.0)
        SetEntityCoords(ped, p.x, p.y, height + 0.0, false, false, false, false)
        Wait(50)
        local ok, ground = GetGroundZFor_3dCoord(p.x, p.y, height + 0.0, true)
        if ok then
            found = true
            z = ground
            break
        end
    end
    SetEntityCoords(
        ped,
        found and p.x or start.x,
        found and p.y or start.y,
        found and z + 1.0 or start.z,
        false,
        false,
        false,
        false
    )
    FreezeEntityPosition(ped, C.state.freeze == true or C.state.noclip == true)
    DoScreenFadeIn(300)
    C.close()
    if not found then
        C.tip((JRS_AR.text_676034348f412ab1))
    end
end
E.guarma = function(v)
    Citizen.InvokeNative(0x74E2261D2A66849A, v.enabled)
    Citizen.InvokeNative(0xE8770EE02AEE45C2, v.enabled and 1 or 0)
    Citizen.InvokeNative(0xA657EC9DBC6CC900, v.enabled and 1935063277 or -1868977180)
    E.teleport(v.position)
end

function C.endSpectate()
    if not C.state.spectate then
        return
    end
    NetworkSetInSpectatorMode(false, PlayerPedId())
    C.state.spectate = nil
    FreezeEntityPosition(PlayerPedId(), C.state.freeze == true or C.state.noclip == true)
    SetEntityCollision(PlayerPedId(), C.state.noclip ~= true, true)
    SetEntityVisible(PlayerPedId(), not (C.state.invisible or C.state.target_invisible))
    if C.spectateOrigin then
        local p = C.spectateOrigin
        C.spectateOrigin = nil
        SetEntityCoords(PlayerPedId(), p.x, p.y, p.z, false, false, false, false)
    end
end
E.spectate = function(v)
    C.close()
    if C.state.spectate then
        C.endSpectate()
        return
    end
    if v.enabled == false then
        return
    end
    if C.state.noclip then
        return C.tip("JRS | Disable noclip first")
    end
    local ped = PlayerPedId()
    C.spectateOrigin = GetEntityCoords(ped)
    FreezeEntityPosition(ped, true)
    SetEntityCollision(ped, false, false)
    SetEntityVisible(ped, false)
    SetEntityCoords(ped, v.position.x, v.position.y, v.position.z - 10, false, false, false, false)
    local deadline = GetGameTimer() + 5000
    local index = GetPlayerFromServerId(v.target)
    while index == -1 and GetGameTimer() < deadline do
        Wait(100)
        index = GetPlayerFromServerId(v.target)
    end
    if index == -1 then
        C.state.spectate = true
        C.endSpectate()
        return C.tip((JRS_AR.text_ca178fce2cdbf96a))
    end
    C.state.spectate = v.target
    NetworkSetInSpectatorMode(true, GetPlayerPed(index))
end
E.noclip = function(v)
    if C.state.spectate then
        C.endSpectate()
    end
    C.close()
    C.state.noclip = v.enabled
    local ped = PlayerPedId()
    SetEntityCollision(ped, not v.enabled, not v.enabled)
    FreezeEntityPosition(ped, v.enabled or C.state.freeze == true)
    SetEntityInvincible(ped, v.enabled or C.state.god == true)
    SetPlayerInvincible(PlayerId(), v.enabled or C.state.god == true)
end
CreateThread(function()
    local speed = 2
    while true do
        if C.state.noclip then
            Wait(0)
            local ped = PlayerPedId()
            local p = GetEntityCoords(ped)
            local rot = GetGameplayCamRot(2)
            local yaw, pitch = math.rad(rot.z), math.rad(rot.x)
            local step = AdminConfig.NoclipSpeeds[speed] * GetFrameTime() * 30
            if IsControlJustPressed(0, 0x8FFC75D6) then
                speed = speed % #AdminConfig.NoclipSpeeds + 1
            end
            local forward = (IsControlPressed(0, 0x8FD015D8) and 1 or 0)
                - (IsControlPressed(0, 0xD27782E3) and 1 or 0)
            local side = (IsControlPressed(0, 0x7065027D) and 1 or 0)
                - (IsControlPressed(0, 0xB4E465B4) and 1 or 0)
            local up = (IsControlPressed(0, 0xD9D0E1C0) and 1 or 0)
                - (IsControlPressed(0, 0xDB096B85) and 1 or 0)
            SetEntityCoordsNoOffset(
                ped,
                p.x + (-math.sin(yaw) * math.cos(pitch) * forward + math.cos(yaw) * side) * step,
                p.y + (math.cos(yaw) * math.cos(pitch) * forward + math.sin(yaw) * side) * step,
                p.z + (math.sin(pitch) * forward + up) * step,
                false,
                false,
                false
            )
        elseif C.state.spectate then
            Wait(0)
            local index = GetPlayerFromServerId(C.state.spectate)
            if index == -1 or IsControlJustReleased(0, 0x156F7119) then
                C.endSpectate()
            end
        else
            Wait(250)
        end
    end
end)
