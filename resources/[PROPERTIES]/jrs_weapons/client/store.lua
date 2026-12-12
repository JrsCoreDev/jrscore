local resource=GetCurrentResourceName()
local owner=resource..':store'
local Core,active,loading,focused,lastToken=nil,nil,false,false,nil
local serial,requestCount,generation=0,0,0
local prompt,group=nil,GetRandomIntInRange(1,0x7FFFFFFF)
local peds,blips,failed={}, {}, {}
local stopped=false
local function core()
    if GetResourceState('jrs_core')~='started' then Core=nil return nil end
    if not Core then Core=exports.jrs_core:getCoreApi() end
    return Core
end
local function ready() local api=core(); return api and api.IsCharacterReady()==true end
local function distance(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2) end
local function near(shop)
    return ready() and Config.Shops[shop] and not IsEntityDead(PlayerPedId())
        and distance(GetEntityCoords(PlayerPedId()),Config.Shops[shop].coords)<=Config.ServerDistance
end
local function render()
    if not active then return end
    SendNUIMessage({action='store:open',data=active,locale=JrsLang.Table(JrsLang.Current()),language=JrsLang.Current(),rtl=JrsLang.IsRTL(JrsLang.Current())})
end
local function close()
    serial=serial+1
    local old=active
    active,loading=nil,false
    SendNUIMessage({action='store:close'})
    if focused then
        focused=false
        SetNuiFocus(false,false); SetNuiFocusKeepInput(false)
        if GetResourceState('jrs_core')=='started' then exports.jrs_core:ReleaseUI(owner,{manageFocus=false}) end
    end
    if old then TriggerServerEvent('jrs_weapons:store:close',old.token) end
end
local function open(shop)
    if active or loading or not near(shop) then return end
    if JRSRestraint and JRSRestraint.IsTied() then return end
    local api=core()
    if api.IsUIBusy(owner) then api.NotifyTip(_U('ui_busy'),3000) return end
    TriggerEvent('jrs_inventory:CloseInv')
    serial=serial+1; loading=shop
    local requested=serial
    TriggerServerEvent('jrs_weapons:store:open',shop,requested)
    SetTimeout(10000,function() if loading and serial==requested then close() end end)
end
RegisterNetEvent('jrs_weapons:store:opened',function(data)
    if type(data)~='table' or data.request~=serial or loading~=data.shop or not near(data.shop) then
        if type(data)=='table' and data.token then TriggerServerEvent('jrs_weapons:store:close',data.token) end
        return
    end
    if not exports.jrs_core:AcquireUI(owner,{focus=true,cursor=true,manageFocus=false,kind='store'}) then
        TriggerServerEvent('jrs_weapons:store:close',data.token); close(); return
    end
    active,loading,focused=data,false,true
    lastToken=data.token
    SetNuiFocus(true,true); SetNuiFocusKeepInput(false)
    render()
end)
RegisterNetEvent('jrs_weapons:store:result',function(data)
    if type(data)~='table' then return end
    if active and active.token==data.token then
        active.cash=data.cash
        SendNUIMessage({action='store:result',data=data})
    elseif data.token==lastToken and ready() then core().NotifyTip(data.message,5000) end
end)
RegisterNetEvent('jrs_weapons:store:denied',function(request) if loading and request==serial then close() end end)
RegisterNUICallback('ready',function(_,cb) render(); cb({ok=true}) end)
RegisterNUICallback('close',function(_,cb) close(); cb({ok=true}) end)
RegisterNUICallback('buy',function(data,cb)
    if not active or not near(active.shop) or type(data)~='table' then cb({ok=false}) close() return end
    requestCount=requestCount+1
    local request=('%s:%s'):format(serial,requestCount)
    TriggerServerEvent('jrs_weapons:store:buy',active.token,data.id,data.quantity,request)
    cb({ok=true,request=request})
end)
-- The inventory waits for this local acknowledgement when equipping. The
-- free store does not apply or sell custom weapon components.
AddEventHandler('jrs_weapons:load_components',function(_,token)
    if token then TriggerEvent('jrs_inventory:sendOkLoading',token,true) end
end)
RegisterNetEvent('jrs_weapons:ammo:requestUse',function(token,key)
    if not ready() or IsEntityDead(PlayerPedId()) then return end
    local _,weapon=GetCurrentPedWeapon(PlayerPedId(),true,0,true)
    TriggerServerEvent('jrs_weapons:ammo:completeUse',token,weapon,GetPedAmmoByType(PlayerPedId(),GetHashKey(key)))
end)
local function clearWorld()
    generation=generation+1
    for i,ped in pairs(peds) do if DoesEntityExist(ped) then DeleteEntity(ped) end; peds[i]=nil end
    for i,blip in pairs(blips) do
        if GetResourceState('jrs_core')=='started' then pcall(function() exports.jrs_core:UnregisterBlip(blip) end) end
        if DoesBlipExist(blip) then RemoveBlip(blip) end
        blips[i]=nil
    end
    failed={}
end
local function spawnNpc(id,shop)
    local epoch=generation
    local n=shop.npc
    local hash=GetHashKey(n.model)
    if not IsModelValid(hash) then failed[id]=true return end
    RequestModel(hash)
    local untilTime=GetGameTimer()+5000
    while not HasModelLoaded(hash) and GetGameTimer()<untilTime and generation==epoch and not stopped do Wait(50) end
    if stopped or generation~=epoch or not ready() then SetModelAsNoLongerNeeded(hash) return end
    if not HasModelLoaded(hash) then SetModelAsNoLongerNeeded(hash); failed[id]=true return end
    if distance(GetEntityCoords(PlayerPedId()),shop.coords)>Config.NpcSpawnDistance then SetModelAsNoLongerNeeded(hash) return end
    local ped=CreatePed(hash,n.x,n.y,n.z-1.0,n.h,false,true,true,true)
    SetModelAsNoLongerNeeded(hash)
    if not ped or ped==0 then return end
    Citizen.InvokeNative(0x283978A15512B2FE,ped,true)
    SetEntityAsMissionEntity(ped,true,true); SetEntityVisible(ped,true)
    SetEntityInvincible(ped,true); SetBlockingOfNonTemporaryEvents(ped,true); FreezeEntityPosition(ped,true)
    peds[id]=ped
end
CreateThread(function()
    SendNUIMessage({action='store:close'})
    prompt=PromptRegisterBegin()
    PromptSetControlAction(prompt,Config.InteractionKey)
    PromptSetText(prompt,CreateVarString(10,'LITERAL_STRING',_UE('open')))
    PromptSetEnabled(prompt,true); PromptSetVisible(prompt,true); PromptSetStandardMode(prompt,true)
    PromptSetGroup(prompt,group); PromptRegisterEnd(prompt)
    while not stopped do
        local delay=750
        if ready() then
            if active or loading then
                delay=200
                if not near(active and active.shop or loading) or (JRSRestraint and JRSRestraint.IsTied()) then close() end
            elseif not IsEntityDead(PlayerPedId()) and not IsPauseMenuActive() then
                local coords=GetEntityCoords(PlayerPedId())
                local nearest,best=nil,Config.InteractionDistance
                for id,shop in pairs(Config.Shops) do
                    local d=distance(coords,shop.coords)
                    if d<best then nearest,best=id,d end
                end
                if nearest then
                    delay=0; PromptSetActiveGroupThisFrame(group,CreateVarString(10,'LITERAL_STRING',_UE('title')))
                    if PromptHasStandardModeCompleted(prompt,0) then open(nearest) end
                end
            end
        elseif active or loading then close() end
        Wait(delay)
    end
end)
CreateThread(function()
    while not stopped do
        if ready() then
            local coords,epoch=GetEntityCoords(PlayerPedId()),generation
            for id,shop in pairs(Config.Shops) do
                if epoch~=generation or not ready() then break end
                if Config.ShowBlips and not blips[id] then
                    local c=shop.coords
                    blips[id]=exports.jrs_core:CreateSafeBlip(1664425300,c.x,c.y,c.z,Config.BlipSprite,0.2,_UE('title')..' - '..shop.label)
                end
                if peds[id] and not DoesEntityExist(peds[id]) then peds[id]=nil end
                local d=distance(coords,shop.coords)
                if Config.SpawnNPCs and not peds[id] and not failed[id] and d<Config.NpcSpawnDistance then spawnNpc(id,shop)
                elseif peds[id] and d>Config.NpcDespawnDistance then DeleteEntity(peds[id]); peds[id]=nil end
            end
        else if next(peds) or next(blips) then clearWorld() end end
        Wait(1000)
    end
end)
AddEventHandler('jrs_core:language:changed',render)
RegisterNetEvent('jrs_core:client:characterUnloaded',function() lastToken=nil; close(); clearWorld() end)
AddEventHandler('onClientResourceStart',function(name) if name=='jrs_core' then Core=nil end end)
AddEventHandler('onClientResourceStop',function(name)
    if name==resource then stopped=true; close(); clearWorld(); if prompt then PromptDelete(prompt) end
    elseif name=='jrs_core' or name=='jrs_inventory' then Core=nil; lastToken=nil; close(); clearWorld() end
end)
