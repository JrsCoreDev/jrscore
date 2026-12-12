-- Run from the resource directory: lua tests/client_spec.lua [path-to-jrs_lang.lua]
local function world()
    local w={ready=false,time=0,events={},net={},threads={},server={},messages={},localEvents={},peds={},blips={},removed={},focus=false,notices={}}
    local e=setmetatable({},{__index=_G});w.env=e
    e.IsDuplicityVersion=function() return false end
    e.LocalPlayer={state={jrsLanguage='en'}}
    e.LocalPlayer.state.set=function(self,key,value) self[key]=value end
    e.AddStateBagChangeHandler=function() end
    e.GetCurrentResourceName=function() return 'jrs_weapons' end
    e.GetResourceState=function(name) return w.stopped==name and 'stopped' or 'started' end
    e.GetGameTimer=function() return w.time end
    e.GetRandomIntInRange=function() return 42 end
    e.GetHashKey=function() return 99 end
    e.PlayerPedId=function() return 1 end
    e.GetEntityCoords=function() return w.coords or e.Config.Shops.Valentine.coords end
    e.IsEntityDead=function() return w.dead==true end
    e.GetCurrentPedWeapon=function() return true,42 end
    e.GetPedAmmoByType=function() return 10 end
    e.IsPauseMenuActive=function() return false end
    e.CreateVarString=function(_,_,value) return value end
    e.SendNUIMessage=function(message) table.insert(w.messages,message) end
    e.SetNuiFocus=function(focus) w.focus=focus end
    e.SetNuiFocusKeepInput=function() end
    e.SetTimeout=function() end
    e.RegisterNUICallback=function(name,fn) w.events['nui:'..name]=fn end
    e.RegisterNetEvent=function(name,fn) w.net[name]=true;if fn then w.events[name]=fn end end
    e.AddEventHandler=function(name,fn)
        local previous=w.events[name]
        w.events[name]=function(...) if previous then previous(...) end;return fn(...) end
    end
    e.TriggerEvent=function(name,...)
        table.insert(w.localEvents,name)
        if w.events[name] then w.events[name](...) end
    end
    e.TriggerServerEvent=function(name,...) table.insert(w.server,{name=name,args={...}}) end
    e.CreateThread=function(fn) table.insert(w.threads,coroutine.create(fn)) end
    e.Wait=function() coroutine.yield() end
    e.IsModelValid=function() return true end
    e.RequestModel=function() end
    e.HasModelLoaded=function() return not w.modelPending end
    e.SetModelAsNoLongerNeeded=function() end
    e.CreatePed=function() local id=#w.peds+10;w.peds[#w.peds+1]=id;return id end
    e.DoesEntityExist=function(ped) return not w.removed[ped] end
    e.DeleteEntity=function(ped) w.removed[ped]=true end
    for _,name in ipairs({'SetEntityAsMissionEntity','SetEntityVisible','SetEntityInvincible','SetBlockingOfNonTemporaryEvents','FreezeEntityPosition',
        'PromptSetControlAction','PromptSetEnabled','PromptSetVisible','PromptSetStandardMode','PromptSetGroup','PromptRegisterEnd','PromptSetActiveGroupThisFrame','PromptDelete'}) do e[name]=function() end end
    e.DoesBlipExist=function(id) return w.blips[id]==true end
    e.RemoveBlip=function(id) w.blips[id]=false end
    e.Citizen={InvokeNative=function() end}
    e.PromptRegisterBegin=function() return 7 end
    e.PromptSetText=function(_,value) w.promptText=value end
    e.PromptHasStandardModeCompleted=function() local value=w.pressed;w.pressed=false;return value end
    local api={IsCharacterReady=function() return w.ready end,IsUIBusy=function() return w.busy end,NotifyTip=function(text) table.insert(w.notices,text) end}
    e.exports={jrs_core={
        getCoreApi=function() return api end,
        AcquireUI=function() w.acquired=(w.acquired or 0)+1;return not w.denied end,
        ReleaseUI=function() w.released=(w.released or 0)+1 end,
        UnregisterBlip=function() assert(w.stopped~='jrs_core') end,
        CreateSafeBlip=function() local id=(w.blipCount or 0)+100;w.blipCount=(w.blipCount or 0)+1;w.blips[id]=true;return id end
    }}
    assert(loadfile((arg and arg[1]) or '../../[CORE]/jrs_core/shared/jrs_lang.lua','t',e))()
    for _,file in ipairs({'locales/en.lua','locales/ar.lua','config/config.lua','config/products.lua','client/store.lua'}) do assert(loadfile(file,'t',e))() end
    function w:step(index) self.time=self.time+1000;local ok,err=coroutine.resume(self.threads[index]);assert(ok,err) end
    function w:open()
        self.ready=true;self.pressed=true;self:step(1)
        local request=self.server[#self.server]
        assert(request and request.name=='jrs_weapons:store:open')
        self.data={request=request.args[2],shop=request.args[1],token='test-session',label='Valentine',items={},cash=100,maxAmmo=20}
        self.events['jrs_weapons:store:opened'](self.data)
    end
    return w
end
local n=0
local function eq(a,b) assert(a==b,('Expected %s, got %s'):format(tostring(b),tostring(a))) end
local function test(name,fn) fn();n=n+1;print('PASS '..name) end
test('no UI focus or world before character readiness',function()
    local w=world();w.pressed=true;w:step(1);w:step(2);eq(w.focus,false);eq(#w.server,0);eq(#w.peds,0)
end)
test('store acquires Core UI and closes inventory',function()
    local w=world();w:open();eq(w.focus,true);eq(w.acquired,1)
    eq(w.localEvents[1],'jrs_inventory:CloseInv');eq(w.messages[#w.messages].action,'store:open')
end)
test('escape callback releases focus and server session',function()
    local w=world();w:open();local replied=false;w.events['nui:close']({},function() replied=true end)
    eq(replied,true);eq(w.focus,false);eq(w.released,1);eq(w.server[#w.server].name,'jrs_weapons:store:close')
end)
test('movement, death and character unload close the store',function()
    for _,mode in ipairs({'move','death','unload'}) do
        local w=world();w:open()
        if mode=='move' then w.coords={x=0,y=0,z=0};w:step(1)
        elseif mode=='death' then w.dead=true;w:step(1)
        else w.events['jrs_core:client:characterUnloaded']() end
        eq(w.focus,false)
    end
end)
test('language changes update NUI while native prompt remains English',function()
    local w=world();w:open();w.env.LocalPlayer.state.jrsLanguage='ar';w.events['jrs_core:language:changed']('ar')
    local msg=w.messages[#w.messages];eq(msg.language,'ar');eq(msg.rtl,true);eq(msg.locale.buy,'شراء');eq(w.promptText,'Open weapon store')
end)
test('inventory component handshake acknowledges without customization',function()
    local w=world();local replied=false
    w.events['jrs_inventory:sendOkLoading']=function(token,ok) eq(token,'equip-1');eq(ok,true);replied=true end
    w.events['jrs_weapons:load_components']({fake='component'},'equip-1');eq(replied,true)
end)
test('Core stop releases UI and allows fresh open after restart',function()
    local w=world();w:open();w:step(2);w.stopped='jrs_core';w.events.onClientResourceStop('jrs_core')
    eq(w.focus,false);w:step(1);w:step(2)
    w.stopped=nil;w.events.onClientResourceStart('jrs_core');w:open();eq(w.focus,true)
end)
test('late reply after character unload cannot reopen UI',function()
    local w=world();w:open();local old=w.data;w.events['jrs_core:client:characterUnloaded']()
    w.events['jrs_weapons:store:opened'](old);eq(w.focus,false)
end)
test('rejected UI lease closes the newly created server session',function()
    local w=world();w.denied=true;w:open();eq(w.focus,false)
    eq(w.server[#w.server].name,'jrs_weapons:store:close')
end)
test('server-origin character unload is network-registered and clears UI and world',function()
    local w=world();w:open();w:step(2)
    local event='jrs_core:client:characterUnloaded'
    assert(w.net[event],event..' was not safe for net')
    w.ready=false;w.events[event]('character_switch')
    eq(w.focus,false);eq(w.released,1);eq(w.removed[w.peds[1]],true)
    for _,visible in pairs(w.blips) do eq(visible,false) end
end)
test('native dead client cannot approve ammunition loading',function()
    local w=world();w.ready=true;w.dead=true
    w.events['jrs_weapons:ammo:requestUse']('ammo-test','AMMO_REVOLVER');eq(#w.server,0)
    w.dead=false;w.events['jrs_weapons:ammo:requestUse']('ammo-test','AMMO_REVOLVER')
    eq(w.server[1].name,'jrs_weapons:ammo:completeUse');eq(w.server[1].args[1],'ammo-test')
end)
print(('All %d client behavioral tests passed.'):format(n))
