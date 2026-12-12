local C = AdminClient
local E = C.effects
local function invincible(ped, on)
    SetEntityInvincible(ped, on)
    SetPlayerInvincible(PlayerId(), on)
    SetEntityCanBeDamaged(ped, not on)
end
E.god = function(v)
    C.state.god = v.enabled
    invincible(PlayerPedId(), v.enabled or C.state.noclip == true)
end
E.invisible = function(v)
    C.state.invisible = v.enabled
    SetEntityVisible(PlayerPedId(), not (v.enabled or C.state.target_invisible))
end
E.freeze = function(v)
    C.state.freeze = v.enabled
    FreezeEntityPosition(PlayerPedId(), v.enabled or C.state.noclip == true)
end
E.infinite_ammo = function(v)
    if C.state.ammoWeapon then
        SetPedInfiniteAmmo(PlayerPedId(), false, C.state.ammoWeapon)
        C.state.ammoWeapon = nil
    end
    C.state.infinite_ammo = v.enabled
    if v.enabled then
        local _, weapon = GetCurrentPedWeapon(PlayerPedId(), false, 0, false)
        if weapon and weapon ~= -1569615261 then
            C.state.ammoWeapon = weapon
            SetPedInfiniteAmmo(PlayerPedId(), true, weapon)
        end
    end
end
E.golden_cores = function(v)
    C.state.golden_cores = v.enabled
    for core = 0, 2 do
        Citizen.InvokeNative(0x4AF5A4C7B9157D14, PlayerPedId(), core, v.enabled and 5000.0 or 0.0)
        Citizen.InvokeNative(0xF6A7C08DF2E28B28, PlayerPedId(), core, v.enabled and 5000.0 or 0.0)
    end
end
E.coords = function(v)
    C.state.coords = v.enabled
    if not v.enabled then
        SendNUIMessage({ type = "coords", text = "" })
    end
end
E.heal = function()
    local ped = PlayerPedId()
    SetEntityHealth(ped, GetEntityMaxHealth(ped), 0)
    ClearPedBloodDamage(ped)
    for core = 0, 1 do
        Citizen.InvokeNative(0xC6258F41D86676E0, ped, core, 100)
    end
end
E.kill = function()
    SetEntityHealth(PlayerPedId(), 0, 0)
end
E.ragdoll = function()
    SetPedToRagdoll(PlayerPedId(), 5000, 5000, 0, false, false, false)
end
E.lightning = function()
    local p = GetEntityCoords(PlayerPedId())
    ForceLightningFlashAtCoords(p.x, p.y, p.z, -1.0)
end
E.fire = function()
    local ped = PlayerPedId()
    StartEntityFire(ped)
    SetTimeout(5000, function()
        if DoesEntityExist(ped) then
            StopEntityFire(ped)
        end
    end)
end
E.launch = function()
    local p = GetEntityCoords(PlayerPedId())
    SetEntityCoords(PlayerPedId(), p.x, p.y, p.z + 200, false, false, false, false)
end
E.drain_stamina = function()
    Citizen.InvokeNative(0xC3D4B754C0E86B9E, PlayerPedId(), -1000.0)
end
E.cuff = function(v)
    C.state.cuff = v.enabled == nil and not C.state.cuff or v.enabled == true
    SetEnableHandcuffs(PlayerPedId(), C.state.cuff, false)
end
E.target_invisible = function(v)
    C.state.target_invisible = v.enabled == true
    SetEntityVisible(PlayerPedId(), not (C.state.target_invisible or C.state.invisible))
end
E.temperature = function()
    AnimpostfxPlay("MP_BountyLagrasSwamp")
    SetTimeout(15000, function()
        AnimpostfxStop("MP_BountyLagrasSwamp")
    end)
end
function C.reset()
    local ped = PlayerPedId()
    if C.state.noclip then
        E.noclip({ enabled = false })
    end
    if C.state.spectate then
        C.endSpectate()
    end
    if C.state.god then
        invincible(ped, false)
    end
    if C.state.invisible or C.state.target_invisible then
        SetEntityVisible(ped, true)
    end
    if C.state.freeze then
        FreezeEntityPosition(ped, false)
    end
    if C.state.infinite_ammo then
        E.infinite_ammo({ enabled = false })
    end
    if C.state.golden_cores then
        E.golden_cores({ enabled = false })
    end
    if C.state.cuff then
        SetEnableHandcuffs(ped, false, false)
    end
    AnimpostfxStop("MP_BountyLagrasSwamp")
    SendNUIMessage({ type = "coords", text = "" })
    C.state = {}
end
RegisterNetEvent("jrs_admin:client:effect", function(name, payload)
    if source ~= 65535 or not E[name] then
        return
    end
    local ok, err = pcall(E[name], type(payload) == "table" and payload or {})
    if not ok then
        print("[jrs_admin] Client action " .. tostring(name) .. ": " .. tostring(err))
        C.tip("JRS | Action failed")
    end
end)
CreateThread(function()
    while true do
        Wait(500)
        if C.state.infinite_ammo then
            local _, weapon = GetCurrentPedWeapon(PlayerPedId(), false, 0, false)
            if weapon ~= C.state.ammoWeapon then
                E.infinite_ammo({ enabled = true })
            end
        end
        if C.state.god then
            invincible(PlayerPedId(), true)
        end
    end
end)
