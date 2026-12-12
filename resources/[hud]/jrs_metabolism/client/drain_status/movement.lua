function startNeeds()
    needs = true
    TriggerEvent("BasicNeeds.startUI")    
    return needs
end

function isStartedNeeds()
    return needs
end

Citizen.CreateThread(
    function()
        while true do
            Citizen.Wait(5000)
            
            if MetabolismCanAct() then
                local ped = PlayerPedId()

                local vthirst = 0

                local vhunger = 0

                local factor = 0.02

                --[[if IsPedOnFoot(ped) and not Citizen.InvokeNative(0x857ACB0AB4BD0D55, ped) then
                    factor = math.min(math.max(getSpeed(), factor), 10)
                end]]

                if Citizen.InvokeNative(0x857ACB0AB4BD0D55, ped) then
                    factor = 0
                end

                if not IsPedOnFoot(ped) then
                    factor = 0
                end

                vthirst = vthirst + 0.2 * factor
                vhunger = vhunger + 0.2 * factor

                if IsPedInMeleeCombat(ped) then
                    vthirst = vthirst + 3
                    vhunger = vhunger + 2
                end

                if IsPedInjured(ped) then
                    vthirst = vthirst + 2
                    vhunger = vhunger + 1
                end

                if vthirst ~= 0 then
                    TriggerServerEvent("metabolism.vary", 'thirst', vthirst)
                end
                
                if vhunger ~= 0 then
                    TriggerServerEvent("metabolism.vary", 'hunger', vhunger)
                end

            end
        end
    end
)

-- Legacy effect helpers are bounded to the current character and ped.
local function vary(ped, value, seconds, apply)
    local amount = tonumber(value)
    if not amount or amount ~= amount or amount == math.huge or amount == -math.huge or not DoesEntityExist(ped) then return end
    local charId, playerPed = MetabolismCharacterId(), PlayerPedId()
    local function valid()
        return DoesEntityExist(ped) and not IsEntityDead(ped)
            and (ped ~= playerPed or (MetabolismCanAct() and PlayerPedId() == playerPed and MetabolismCharacterId() == charId))
    end
    if not valid() then return end
    local duration = math.max(1, math.min(300, math.floor(tonumber(seconds) or 1)))
    local delta = amount / duration
    if duration == 1 then apply(delta); return end
    CreateThread(function()
        for _ = 1, duration do
            if not valid() then return end
            apply(delta)
            Wait(1000)
        end
    end)
end
function VaryPedHealth(ped, amount, seconds)
    vary(ped, amount, seconds, function(delta)
        SetEntityHealth(ped, math.max(0, math.min(GetPedMaxHealth(ped), GetEntityHealth(ped) + delta)))
    end)
end
function VaryPedStamina(ped, amount, seconds)
    vary(ped, amount, seconds, function(delta) Citizen.InvokeNative(0x675680D089BFA21F, ped, delta) end)
end
function VaryPedCore(ped, core, amount, seconds, goldenEffect)
    if core ~= 0 and core ~= 1 and core ~= 2 then return end
    vary(ped, amount, seconds, function(delta)
        Citizen.InvokeNative(0xC6258F41D86676E0, ped, core, math.max(0, math.min(100, GetAttributeCoreValue(ped, core) + delta)))
    end)
end
function VaryPlayerHealth(amount, seconds) VaryPedHealth(PlayerPedId(), amount, seconds) end
function VaryPlayerStamina(amount, seconds) VaryPedStamina(PlayerPedId(), amount, seconds) end
function VaryPlayerCore(core, amount, seconds, goldenEffect) VaryPedCore(PlayerPedId(), core, amount, seconds, goldenEffect) end
RegisterNetEvent('metabolism.varyHealth', VaryPlayerHealth)
function getSpeed()
    local velocity = GetEntityVelocity(PlayerPedId())
    return math.sqrt(velocity.x * velocity.x + velocity.y * velocity.y + velocity.z * velocity.z)
end
