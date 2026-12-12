-- Run from the resource directory: lua tests/server_spec.lua [path-to-jrs_lang.lua]
-- Loads the real Core language runtime; game and inventory APIs are mocked.
local function copy(v)
    if type(v)~='table' then return v end
    local out={} for k,value in pairs(v) do out[k]=copy(value) end return out
end
local function world(saved)
    local w={time=0,events={},handlers={},threads={},timers={},clients={},notices={},registered={},granted={},owned={},items={},calls={debit=0,credit=0,grant=0,add=0,sub=0,sync=0},state=saved or {kvp={},encoded={},sequence=0}}
    w.character={identifier='license:test',charIdentifier=11,money=1000}
    w.original=w.character
    local e=setmetatable({},{__index=_G}); w.env=e
    e.IsDuplicityVersion=function() return true end
    e.Player=function()
        local state={jrsLanguage=w.language or 'en',isDead=w.dead==true}
        for key,value in pairs(w.status or {}) do state[key]=value end
        return {state=state}
    end
    e.AddStateBagChangeHandler=function() end
    e.GetCurrentResourceName=function() return 'jrs_weapons' end
    e.GetResourceState=function(name) return w.stopped==name and 'stopped' or 'started' end
    e.GetPlayerName=function() return not w.disconnected and 'Tester' or nil end
    e.GetGameTimer=function() return w.time end
    e.GetPlayerPed=function() return 1 end
    e.DoesEntityExist=function() return not w.noPed end
    e.GetEntityHealth=function() if w.serverHealth~=nil then return w.serverHealth end return w.dead and 0 or 100 end
    e.GetEntityMaxHealth=function() return w.serverMaxHealth or 100 end
    e.GetPlayerRoutingBucket=function() return w.bucket or 0 end
    e.GetEntityCoords=function() return w.coords or e.Config.Shops.Valentine.coords end
    e.GetHashKey=function() return 42 end
    e.print=function(message) w.log=tostring(message) end
    e.json={encode=function(value) w.state.sequence=w.state.sequence+1;local key='json'..w.state.sequence;w.state.encoded[key]=copy(value);return key end,
        decode=function(value) if value=='{}' then return {} end return copy(w.state.encoded[value]) end}
    e.SetResourceKvp=function(key,value) w.state.kvp[key]=value end
    e.GetResourceKvpString=function(key) return w.state.kvp[key] end
    e.DeleteResourceKvp=function(key) w.state.kvp[key]=nil end
    e.RegisterNetEvent=function(name,fn) assert(not w.events[name]);w.events[name]=fn end
    e.AddEventHandler=function(name,fn) w.handlers[name]=w.handlers[name] or {};table.insert(w.handlers[name],fn) end
    e.CreateThread=function(fn) table.insert(w.threads,fn) end
    e.SetTimeout=function(_,fn) table.insert(w.timers,fn) end
    e.TriggerClientEvent=function(name,src,...) table.insert(w.clients,{name=name,src=src,args={...}}) end
    e.TriggerEvent=function(name,src,amount,cb)
        assert(name=='jrsCore:canCarryWeapons');cb(w.full~=true)
    end
    e.promise={new=function() return {resolve=function(self,value) self.done=true;self.value=value end} end}
    e.Citizen={Await=function(p) if not p.done then coroutine.yield('await') end;assert(p.done,'Promise still pending');return p.value end}
    local api={}
    api.IsCharacterReady=function() return not w.unready and not w.disconnected end
    api.GetCharacter=function() return w.character end
    api.NotifyTip=function(_,message) table.insert(w.notices,message) end
    api.removeMoney=function(_,currency,amount)
        assert(currency==0);w.calls.debit=w.calls.debit+1
        if w.rejectDebit then return false end
        w.character.money=w.character.money-amount
        if w.throwDebit then error('ambiguous debit') end
        if w.afterDebit then w.afterDebit() end
        return true
    end
    api.addMoney=function(_,currency,amount)
        assert(currency==0);w.calls.credit=w.calls.credit+1
        if w.rejectRefund then return false end
        w.character.money=w.character.money+amount
        if w.throwRefund then error('ambiguous refund') end
        return true
    end
    local inv={}
    inv.GetWeaponTable=function()
        local list={} for _,p in ipairs(e.Config.Products) do if p.kind=='weapon' and p.id~=w.missing then list[#list+1]={item=p.name} end end
        return list
    end
    inv.getItemNames=function()
        local list={} for _,p in ipairs(e.Config.Products) do if p.kind=='ammo' and p.id~=w.missing then list[#list+1]={item=p.name} end end
        if w.afterCatalogue then w.afterCatalogue() end
        return list
    end
    inv.canCarryItem=function() return not w.full end
    inv.canAcquireItem=function() return not w.ownershipCap end
    inv.createWeaponOwned=function(_,src,name,ammo,components,callback,context)
        assert(src==1 and context.sourceResource=='jrs_weapons' and context.noBreak==nil and next(components)==nil)
        w.calls.grant=w.calls.grant+1
        if w.throwGrant then error('uncertain grant') end
        local owner=w.character.charIdentifier
        local function done(success)
            if success then w.granted[#w.granted+1]={name=name,charId=owner} end
            callback(success,success and 'success' or 'full',{target=src,weapon=name})
        end
        if w.delayGrant then w.weaponCallback=done else done(not w.failGrant) end
        return true
    end
    inv.addItem=function(_,src,name,count)
        assert(src==1);w.calls.add=w.calls.add+1
        if w.throwAdd then error('uncertain item grant') end
        if w.failGrant then return false end
        w.items[name]=(w.items[name] or 0)+count;return true
    end
    inv.RegisterUsableItem=function(_,name,callback) w.registered[name]=callback end
    inv.getWeaponsMe=function() if w.afterWeaponsRead then w.afterWeaponsRead() end return copy(w.owned) end
    inv.subItem=function(_,src,name,count)
        assert(src==1);w.calls.sub=w.calls.sub+1
        if (w.items[name] or 0)<count then return false end
        w.items[name]=w.items[name]-count;return true
    end
    inv.syncWeaponAmmo=function(_,src,id,ammo,key,total)
        assert(src==1);w.calls.sync=w.calls.sync+1
        if w.failSync then return false end
        w.synced={id=id,ammo=copy(ammo),key=key,total=total};return true
    end
    w.exported={}
    e.exports=setmetatable({jrs_core={getCoreApi=function() return api end},jrs_inventory=inv},{__call=function(_,name,fn) w.exported[name]=fn end})
    assert(loadfile((arg and arg[1]) or '../../[CORE]/jrs_core/shared/jrs_lang.lua','t',e))()
    for _,file in ipairs({'locales/en.lua','locales/ar.lua','config/config.lua','config/products.lua','server/bridge.lua','server/store.lua','server/ammo.lua'}) do assert(loadfile(file,'t',e))() end
    for _,fn in ipairs(w.threads) do fn() end
    function w:last(name,after)
        name='jrs_weapons:'..name
        for i=#self.clients,(after or 0)+1,-1 do if self.clients[i].name==name then return self.clients[i].args[1],self.clients[i] end end
    end
    function w:fire(event,...)
        self.time=self.time+2000;e.source=1
        local args={...};local co=coroutine.create(function() assert(self.events['jrs_weapons:'..event])(table.unpack(args)) end)
        local ok,why=coroutine.resume(co);assert(ok,why);return co
    end
    function w:open()
        local before=#self.clients
        self:fire('store:open','Valentine',1)
        self.session=self:last('store:opened',before);return self.session
    end
    function w:buy(id,count,request) return self:fire('store:buy',self.session.token,id or 'WEAPON_REVOLVER_CATTLEMAN',count or 1,request or 'request1') end
    function w:resume(co) e.source=1;local ok,err=coroutine.resume(co);assert(ok,err) end
    function w:use(id)
        self.registered[id]({source=1})
        local token=self:last('ammo:requestUse')
        return token
    end
    function w:finishAmmo(token,live) self:fire('ammo:completeUse',token,42,live or 0) end
    return w
end
local n=0
local function eq(a,b) assert(a==b,('Expected %s, got %s'):format(tostring(b),tostring(a))) end
local function test(name,fn) fn();n=n+1;print('PASS '..name) end
test('catalogue has only inventory-defined weapons and ammunition',function()
    local w=world();w.missing='WEAPON_REVOLVER_NAVY';local data=w:open();eq(#data.items,37)
    for _,p in ipairs(data.items) do assert(p.kind=='weapon' or p.kind=='ammo');assert(p.id~=w.missing) end
    eq(w.exported.GetWeaponRequiredLevel('WEAPON_REVOLVER_NAVY'),0)
end)
test('unready, distant, dead and instanced players cannot open',function()
    for _,mode in ipairs({'unready','dead','noPed'}) do local w=world();w[mode]=true;eq(w:open(),nil) end
    local w=world();w.coords={x=0,y=0,z=0};eq(w:open(),nil)
    w=world();w.bucket=10;eq(w:open(),nil)
end)
test('weapon purchase uses server price, actual create result and ordinary ownership',function()
    local w=world();w:open();w:buy();eq(w.original.money,950);eq(#w.granted,1);eq(w.granted[1].charId,11)
    eq(w:last('store:result').ok,true);eq(next(w.state.kvp),nil)
end)
test('ammunition purchase grants box quantities and charges correctly',function()
    local w=world();w:open();w:buy('ammorevolvernormal',3);eq(w.items.ammorevolvernormal,3);eq(w.original.money,998.8)
end)
test('forged products, quantities and unknown tokens never debit',function()
    local w=world();w:open()
    for i,value in ipairs({0,-1,1.5,math.huge,0/0,'1',{}}) do w:buy('ammorevolvernormal',value,'bad'..i) end
    w:buy('gun_oil',1,'not-ammo');w:buy('WEAPON_REVOLVER_CATTLEMAN',2,'two-weapons')
    w:fire('store:buy','unknown','WEAPON_REVOLVER_CATTLEMAN',1,'forged')
    eq(w.calls.debit,0);eq(w.calls.grant,0)
end)
test('cash, inventory and ownership limits fail before debit',function()
    for _,mode in ipairs({'full','ownershipCap'}) do local w=world();w:open();w[mode]=true;w:buy('ammorevolvernormal',1);eq(w.calls.debit,0) end
    local w=world();w:open();w.original.money=0;w:buy();eq(w.calls.debit,0)
    w=world();w:open();w.full=true;w:buy();eq(w.calls.debit,0)
end)
test('duplicate request cannot charge or grant twice',function()
    local w=world();w:open();w:buy();w:buy();eq(w.calls.debit,1);eq(#w.granted,1)
end)
test('same-frame requests and overlapping asynchronous grants are blocked',function()
    local w=world();w:open();w.delayGrant=true;local co=w:buy()
    eq(coroutine.status(co),'suspended');w:buy(nil,1,'second');eq(w.calls.debit,1)
    w.weaponCallback(true);w:resume(co);eq(#w.granted,1)
    local v=world();v:open();v:buy();v.env.source=1
    v.events['jrs_weapons:store:buy'](v.session.token,'WEAPON_REVOLVER_CATTLEMAN',1,'same-frame')
    eq(v.calls.debit,1)
end)
test('known failed grants refund once',function()
    for _,id in ipairs({'WEAPON_REVOLVER_CATTLEMAN','ammorevolvernormal'}) do
        local w=world();w:open();w.failGrant=true;w:buy(id,1);eq(w.original.money,1000);eq(w.calls.credit,1);eq(next(w.state.kvp),nil)
    end
end)
test('uncertain debit and grant are held across resource restarts',function()
    for _,mode in ipairs({'throwDebit','throwGrant','throwAdd'}) do
        local w=world();w:open();w[mode]=true;w:buy(mode=='throwAdd' and 'ammorevolvernormal' or nil,1)
        assert(next(w.state.kvp));local again=world(w.state);eq(again:open(),nil);eq(again.calls.debit,0);eq(again.calls.credit,0)
    end
end)
test('weapon grant timeout does not guess success or refund',function()
    local w=world();w:open();w.delayGrant=true;local co=w:buy()
    for _,fn in ipairs(w.timers) do fn() end
    w:resume(co);eq(w.calls.credit,0);assert(next(w.state.kvp));eq(w:last('store:result').ok,false)
end)
test('failed refund remains payable without replaying the original purchase',function()
    local w=world();w:open();w.failGrant=true;w.rejectRefund=true;w:buy();eq(w.original.money,950)
    w.rejectRefund=false;assert(w:open());eq(w.original.money,1000);eq(w.calls.credit,2);assert(w:open());eq(w.calls.credit,2)
end)
test('ambiguous refund is held and never automatically paid again',function()
    local w=world();w:open();w.failGrant=true;w.throwRefund=true;w:buy();eq(w.original.money,1000)
    eq(w:open(),nil);eq(w.calls.credit,1)
end)
test('character switch invalidates session and cannot debit replacement character',function()
    local w=world();w:open();w.character={identifier='license:test',charIdentifier=12,money=800};w:buy()
    eq(w.calls.debit,0);eq(w.character.money,800)
end)
test('character switch during asynchronous grant keeps refund with original character',function()
    local w=world();w:open();w.delayGrant=true;local co=w:buy()
    w.character={identifier='license:test',charIdentifier=12,money=800};w.weaponCallback(false);w:resume(co)
    eq(w.calls.credit,0);eq(w.character.money,800);eq(w.original.money,950)
    w.character=w.original;assert(w:open());eq(w.original.money,1000);eq(w.calls.credit,1)
end)
test('moving or dying after debit returns a known debit without granting',function()
    local w=world();w:open();w.afterDebit=function() w.dead=true end;w:buy()
    eq(w.original.money,1000);eq(w.calls.grant,0);eq(w.calls.credit,1)
end)
test('zero-price products do not call the Core money API',function()
    local w=world();w.env.Config.Products[1].price=0;w:open();w:buy(w.env.Config.Products[1].id,1)
    eq(w.calls.debit,0);eq(w.original.money,1000);eq(#w.granted,1)
end)
test('expired sessions cannot purchase',function()
    local w=world();w:open();w.env.os=setmetatable({time=function() return 9999999999 end},{__index=os});w:buy();eq(w.calls.debit,0)
end)
test('Arabic catalogue and results use the player language',function()
    local w=world();w.language='ar';local data=w:open();assert(data.items[1].label:find('مسدس',1,true));w:buy()
    assert(w:last('store:result').message:find('اشتريت',1,true))
end)
test('only store and ammunition network handlers remain',function()
    local w=world();local count=0
    for name in pairs(w.events) do assert(name:find('jrs_weapons:store:',1,true) or name=='jrs_weapons:ammo:completeUse');count=count+1 end
    eq(count,4)
end)
test('ammo boxes load into an owned compatible weapon and cannot replay',function()
    local w=world();w.owned={{id=7,name='WEAPON_REVOLVER_CATTLEMAN',used=1,ammo={AMMO_REVOLVER=0}}};w.items.ammorevolvernormal=2
    local token=w:use('ammorevolvernormal');w:finishAmmo(token,10)
    eq(w.synced.total,110);eq(w.synced.id,7);eq(w.items.ammorevolvernormal,1)
    w:finishAmmo(token,0);eq(w.calls.sub,1)
end)
test('missing box, wrong weapon and full ammunition never grant ammo',function()
    local w=world();w.owned={{id=1,name='WEAPON_REVOLVER_CATTLEMAN',used=1,ammo={}}}
    local token=w:use('ammorevolvernormal');w:finishAmmo(token,0);eq(w.calls.sync,0)
    w.items.ammorevolvernormal=1;token=w:use('ammorevolvernormal');w:finishAmmo(token,200);eq(w.calls.sync,0);eq(w.items.ammorevolvernormal,1)
    w.owned={{id=2,name='WEAPON_BOW',used=1,ammo={}}};token=w:use('ammorevolvernormal');w:finishAmmo(token,0);eq(w.items.ammorevolvernormal,1)
end)
test('invalid ammo response, forged token and character change cannot consume a box',function()
    local w=world();w.owned={{id=1,name='WEAPON_REVOLVER_CATTLEMAN',used=1,ammo={}}};w.items.ammorevolvernormal=1
    local token=w:use('ammorevolvernormal');w:finishAmmo('forged',0);w:finishAmmo(token,0/0);eq(w.calls.sub,0)
    w.character={identifier='license:test',charIdentifier=12,money=0};w:finishAmmo(token,0);eq(w.calls.sub,0)
end)
test('failed ammo synchronization returns the consumed box',function()
    local w=world();w.owned={{id=1,name='WEAPON_REVOLVER_CATTLEMAN',used=1,ammo={}}};w.items.ammorevolvernormal=1;w.failSync=true
    w:finishAmmo(w:use('ammorevolvernormal'),0);eq(w.items.ammorevolvernormal,1);eq(w.calls.add,1)
end)
test('RedM zero server health without a health sync node does not block a living buyer',function()
    local w=world();w.serverHealth=0;w.serverMaxHealth=0
    assert(w:open(),'A living RedM player was rejected as dead');w:buy();eq(#w.granted,1)
    w.owned={{id=1,name='WEAPON_REVOLVER_CATTLEMAN',used=1,ammo={}}};w.items.ammorevolvernormal=1
    w:finishAmmo(w:use('ammorevolvernormal'),0);eq(w.calls.sync,1)
end)
test('JRS dead and incapacitated states block purchases when native health is unavailable',function()
    for _,flag in ipairs({'jrsIncapacitated','isDead','dead','downed'}) do
        for _,value in ipairs({true,1}) do
            local w=world();w.serverHealth=0;w.serverMaxHealth=0;w.status={[flag]=value}
            eq(w:open(),nil);eq(w.calls.debit,0)
        end
    end
end)
test('available native health still rejects a dead player without a framework death flag',function()
    local w=world();w.serverHealth=0;w.serverMaxHealth=100;eq(w:open(),nil)
end)
print(('All %d server behavioral tests passed.'):format(n))
