-- Run from the resource directory with Lua 5.4; pass the Core language file as arg 1 if needed.
local function world()
    local w={ready=false,time=0,events={},net={},threads={},server={},localEvents={},messages={},notices={},peds={},blips={},removed={},focus=false,promptDeleted=0,apiReads=0,releases=0,acquires=0}
    local e=setmetatable({},{__index=_G});w.env=e
    e.vector3=function(x,y,z) return {x=x,y=y,z=z} end
    e.GetCurrentResourceName=function() return 'jrs_lottery' end
    e.GetResourceState=function(name) return name=='jrs_core' and (w.coreState or 'started') or 'started' end
    e.IsDuplicityVersion=function() return false end
    e.LocalPlayer={state={jrsLanguage='en'}}
    e.LocalPlayer.state.set=function(self,key,value) self[key]=value end
    e.AddStateBagChangeHandler=function() end
    e.GetGameTimer=function() return w.time end
    e.GetRandomIntInRange=function() return 42 end
    e.PlayerPedId=function() return 100 end
    e.GetEntityCoords=function() return w.coords or e.Config.LotteryStations[1].coords end
    e.GetHashKey=function() return 99 end
    e.IsModelValid=function() return true end
    e.RequestModel=function() end
    e.HasModelLoaded=function() return not w.modelPending end
    e.SetModelAsNoLongerNeeded=function() end
    e.CreatePed=function() local id=200+#w.peds+1;w.peds[#w.peds+1]=id;return id end
    e.DoesEntityExist=function(ped) return not w.removed[ped] end
    e.DeleteEntity=function(ped) w.removed[ped]=true end
    e.IsEntityDead=function() return w.dead==true end
    e.IsPauseMenuActive=function() return false end
    e.JRSRestraint={IsTied=function() return w.tied==true end}
    e.CreateVarString=function(_,_,value) return value end
    e.Citizen={InvokeNative=function() end}
    e.Wait=function() coroutine.yield() end
    e.CreateThread=function(fn) w.threads[#w.threads+1]=coroutine.create(fn) end
    e.SetNuiFocus=function(value) w.focus=value end
    e.SetNuiFocusKeepInput=function() end
    e.SendNUIMessage=function(data) w.messages[#w.messages+1]=data end
    e.RegisterNUICallback=function(name,fn) w.events['nui:'..name]=fn end
    e.RegisterNetEvent=function(name,fn) w.net[name]=true;if fn then w.events[name]=fn end end
    e.AddEventHandler=function(name,fn)
        local previous=w.events[name]
        w.events[name]=function(...) if previous then previous(...) end;return fn(...) end
    end
    e.TriggerServerEvent=function(name,index) w.server[#w.server+1]={name,index} end
    e.TriggerEvent=function(name) w.localEvents[#w.localEvents+1]=name end
    e.DoesBlipExist=function(id) return w.blips[id]==true end
    e.RemoveBlip=function(id) w.blips[id]=false end
    e.PromptRegisterBegin=function() return 1 end
    for _,name in ipairs({'PromptRegisterEnd','PromptSetControlAction','PromptSetEnabled','PromptSetVisible','PromptSetStandardMode','PromptSetGroup','PromptSetActiveGroupThisFrame',
        'SetEntityAsMissionEntity','SetEntityVisible','SetEntityInvincible','SetBlockingOfNonTemporaryEvents','FreezeEntityPosition'}) do e[name]=function() end end
    e.PromptSetText=function(_,label) w.promptText=label end
    e.PromptHasStandardModeCompleted=function(_,mode) assert(mode==0);local pressed=w.pressed;w.pressed=false;return pressed end
    e.PromptDelete=function() w.promptDeleted=w.promptDeleted+1 end
    local core={IsCharacterReady=function() return w.ready end,IsUIBusy=function(owner) assert(owner=='jrs_lottery:lottery');return w.uiBusy end,
        NotifyTip=function(message) w.notices[#w.notices+1]=message end,
        OpenMenu=function() error('Lottery NUI must not open a Core menu') end,
        GetMenu=function() error('Lottery NUI must not depend on Core menu handles') end}
    e.exports={jrs_core={
        getCoreApi=function()
            assert(e.GetResourceState('jrs_core')=='started');w.apiReads=w.apiReads+1
            local api,generation={},w.coreGeneration
            for name,fn in pairs(core) do api[name]=function(...) assert(generation==w.coreGeneration,'Stale Core API');return fn(...) end end
            return api
        end,
        AcquireUI=function(_,owner,options)
            assert(owner=='jrs_lottery:lottery' and options.focus and options.cursor and options.manageFocus==false)
            w.acquires=w.acquires+1;return not w.denyLease
        end,
        ReleaseUI=function(_,owner) assert(owner=='jrs_lottery:lottery');w.releases=w.releases+1 end,
        CreateSafeBlip=function() local id=300+(w.blipCount or 0);w.blipCount=(w.blipCount or 0)+1;w.blips[id]=true;return id end,
        UnregisterBlip=function() end
    }}
    assert(loadfile((arg and arg[1]) or '../../[CORE]/jrs_core/shared/jrs_lang.lua','t',e))()
    for _,file in ipairs({'config.lua','locales/en.lua','locales/ar.lua','client/client.lua'}) do assert(loadfile(file,'t',e))() end
    function w:step(index) self.time=self.time+1000;local ok,err=coroutine.resume(self.threads[index]);assert(ok,err) end
    function w:ui()
        for i=#self.messages,1,-1 do
            local data=self.messages[i]
            if data.action=='lottery:close' then return nil end
            if data.action=='lottery:open' or data.action=='lottery:update' then return data end
        end
    end
    function w:open() self.ready=true;self.pressed=true;self:step(1);assert(self.focus and self:ui()) end
    function w:status(station)
        self.events['jrs_lottery:client:status']({station=station or 1,round=1,seconds=600,jackpot=15,tickets=1,winnings=20,price=5})
    end
    function w:action(action,session)
        local reply
        self.events['nui:lotteryAction']({action=action,session=session or (self:ui() and self:ui().session)},function(value) reply=value end)
        return reply
    end
    return w
end
local n=0
local function eq(a,b) assert(a==b,('Expected %s, got %s'):format(tostring(b),tostring(a))) end
local function test(name,fn) fn();n=n+1;print('PASS '..name) end
test('no UI focus or world is created before character readiness',function()
    local w=world();w.pressed=true;w:step(1);w:step(2);eq(w.focus,false);eq(w:ui(),nil);eq(#w.peds,0)
end)
test('NUI opens under its own Core UI owner and closes inventory',function()
    local w=world();w:open();eq(w.acquires,1);eq(w:ui().ready,false)
    eq(w.server[1][1],'jrs_lottery:server:status');eq(w.server[1][2],1);eq(w.localEvents[1],'jrs_inventory:CloseInv')
end)
test('purchase waits for status and payment cooldown blocks repeat actions',function()
    local w=world();w:open();eq(w:action('buy').ok,false);eq(#w.server,1)
    w:status();eq(w:action('decorative').ok,false);eq(w:action('buy').ok,true)
    eq(w.server[2][1],'jrs_lottery:server:buy');eq(w:ui().busy,true)
    eq(w:action('claim').ok,false);eq(#w.server,2)
    w:step(3);w:step(3);eq(w:ui().busy,false);eq(w:action('claim').ok,true)
    eq(w.server[#w.server][1],'jrs_lottery:server:claim')
end)
test('refresh is available before first status and does not buy tickets',function()
    local w=world();w:open();eq(w:action('refresh').ok,true);eq(w.server[2][1],'jrs_lottery:server:status')
end)
test('close releases focus and UI ownership exactly once',function()
    local w=world();w:open();local session=w:ui().session;eq(w:action('close').ok,true)
    eq(w.focus,false);eq(w:ui(),nil);eq(w.releases,1);eq(w:action('close',session).ok,false);eq(w.releases,1)
end)
test('moving away, death and restraint close the UI',function()
    for _,reason in ipairs({'move','dead','tied'}) do
        local w=world();w:open()
        if reason=='move' then w.coords={x=0,y=0,z=0} else w[reason]=true end
        w:step(1);eq(w.focus,false);eq(w:ui(),nil)
    end
end)
test('Core UI busy or denied acquisition cannot open NUI or steal focus',function()
    local w=world();w.ready=true;w.uiBusy=true;w.focus=true;w.pressed=true;w:step(1)
    eq(w.acquires,0);eq(w.focus,true);eq(w:ui(),nil);eq(#w.server,0)
    w=world();w.ready=true;w.denyLease=true;w.pressed=true;w:step(1);eq(w.focus,false);eq(#w.server,0)
end)
test('NUI status and countdown update without reopening or losing the session',function()
    local w=world();w:open();w:status();local session=w:ui().session
    eq(w:ui().stats.jackpot,w.env._UL('en','jackpot',15))
    w:step(3);w:step(3);eq(w:ui().session,session);eq(w:ui().action,'lottery:update')
    eq(w:ui().stats.timer,w.env._UL('en','timer',9,58));eq(w.focus,true)
end)
test('status from a different station is ignored',function()
    local w=world();w:open();local before=#w.messages;w:status(2);eq(#w.messages,before)
end)
test('Arabic and English update the open UI while native prompt stays English',function()
    local w=world();w:open();w:status();local session=w:ui().session
    w.env.LocalPlayer.state.jrsLanguage='ar';w.events['jrs_core:language:changed']('ar')
    eq(w:ui().rtl,true);eq(w:ui().title,'اليانصيب');eq(w:ui().buttons.claim,'استلام الأرباح');eq(w.promptText,'Open lottery')
    w.env.LocalPlayer.state.jrsLanguage='en';w.events['jrs_core:language:changed']('en')
    eq(w:ui().title,'Lottery');eq(w:ui().session,session);eq(w.focus,true)
end)
test('stale NUI callbacks cannot close or purchase in a newer session',function()
    local w=world();w:open();local old=w:ui().session;w:action('close');w:open();w:status()
    local current,requests=w:ui().session,#w.server
    eq(w:action('buy',old).ok,false);eq(w:action('close',old).ok,false)
    eq(w:ui().session,current);eq(#w.server,requests);eq(w.focus,true)
end)
test('NUI-ready hydration preserves the current session without reacquiring focus',function()
    local w=world();w:open();local session=w:ui().session
    w.events['nui:lotteryReady']({},function(reply) eq(reply.ok,true) end)
    eq(w:ui().session,session);eq(w.acquires,1)
end)
test('server-origin character unload releases UI and cleans world state',function()
    local w=world();w:open();w:step(2);assert(w.net['jrs_core:client:characterUnloaded'])
    w.ready=false;w.events['jrs_core:client:characterUnloaded']()
    eq(w.focus,false);eq(w:ui(),nil);eq(w.removed[w.peds[1]],true)
    for _,visible in pairs(w.blips) do eq(visible,false) end
end)
test('NPC streaming and resource-stop cleanup stay scoped to this resource',function()
    local w=world();w:open();w:step(2);eq(#w.peds,1);eq(w.blipCount,4)
    w.events.onClientResourceStop('unrelated');eq(w.focus,true);eq(w.promptDeleted,0)
    w.events.onClientResourceStop('jrs_lottery');eq(w.focus,false);eq(w.promptDeleted,1);eq(w.removed[w.peds[1]],true)
end)
test('Core stop clears UI and restart obtains fresh API references',function()
    local w=world();w:open();w:step(2);local reads=w.apiReads
    w.coreState='stopped';w.coreGeneration=1;w.events.onClientResourceStop('jrs_core');eq(w.focus,false)
    w:step(1);w:step(2);w:step(3);w:step(3)
    w.coreState='started';w.events.onClientResourceStart('jrs_core');w:open();assert(w.apiReads>reads)
end)
test('character switch during model loading cancels the stale NPC request',function()
    local w=world();w.ready=true;w.modelPending=true;w:step(2)
    w.events['jrs_core:client:characterUnloaded']();w.modelPending=false
    w:step(2);eq(#w.peds,0);w:step(2);eq(#w.peds,1)
end)
test('periodic refresh keeps NUI open and requests status only at its interval',function()
    local w=world();w:open();w:status();local session=w:ui().session
    for _=1,12 do w:step(3) end
    eq(w.focus,true);eq(w:ui().session,session);eq(#w.server,2)
end)
print(('All %d client behavioral tests passed.'):format(n))
