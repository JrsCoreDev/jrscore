local W=WeaponStore
local products,sessions,locks,rate={},{},{},{}
local sequence=0
for _,p in ipairs(Config.Products) do
    assert(type(p.id)=='string' and not products[p.id] and (p.kind=='weapon' or p.kind=='ammo'),'Invalid store product')
    assert(W.finite(p.price) and p.price>=0 and p.price<=1000000,'Invalid store price')
    p.price=math.floor(p.price*100+0.5)/100
    products[p.id]=p
end
assert(Config.ServerDistance>=Config.InteractionDistance and Config.InteractionDistance>0,'Invalid shop distances')
assert(Config.MaxAmmoBoxes>=1 and Config.MaxAmmoBoxes%1==0 and Config.PurchaseCooldown>=500,'Invalid shop limits')
local function limited(src,action,delay)
    if not GetPlayerName(src) then return true end
    local key=src..':'..action
    local now,last=GetGameTimer(),rate[key]
    if last and now>=last and now-last<delay then return true end
    rate[key]=now
    return false
end
local function result(src,s,request,key,...)
    if not W.same(src,s.character) then return end
    local c=W.character(src)
    TriggerClientEvent('jrs_weapons:store:result',src,{token=s.token,request=request,ok=key=='bought',message=_Up(src,key,...),cash=c.money})
end
local function catalogue(src)
    local weapons,items={},{}
    for _,row in pairs(W.inventory('GetWeaponTable')) do weapons[tostring(row.item):upper()]=true end
    for _,row in pairs(W.inventory('getItemNames')) do items[tostring(row.item):lower()]=true end
    local list,allowed={},{}
    for _,p in ipairs(Config.Products) do
        if (p.kind=='weapon' and weapons[p.name:upper()]) or (p.kind=='ammo' and items[p.name:lower()]) then
            allowed[p.id]=true
            list[#list+1]={id=p.id,kind=p.kind,label=W.label(src,p),label_en=p.label,label_ar=p.label_ar,price=p.price,image=p.image,rounds=p.rounds}
        end
    end
    return list,allowed
end
RegisterNetEvent('jrs_weapons:store:open',function(shop,request)
    local src=tonumber(source)
    if not src or not W.finite(request) or request%1~=0 or limited(src,'open',1000) then return end
    local function reject(key)
        W.notify(src,key)
        TriggerClientEvent('jrs_weapons:store:denied',src,request)
    end
    local ok,err=xpcall(function()
        local c=W.character(src)
        if not c then reject('not_ready') return end
        if type(shop)~='string' then reject('invalid') return end
        local nearby,reason=W.near(src,shop)
        if not nearby then reject(reason) return end
        if locks[src] then reject('busy') return end
        local held=W.read(W.key(c))
        if held then
            if held.stage~='refund' or not W.finite(held.amount) or held.amount<0 or not W.refund(src,c,held) then
                reject('review'); return
            end
            W.notify(src,'refunded',held.amount)
        end
        local list,allowed=catalogue(src)
        if not W.same(src,c) or not W.near(src,shop) then return end
        if #list==0 then reject('no_products') return end
        sequence=sequence+1
        local s={shop=shop,character=c,token=('%s:%s:%s'):format(src,GetGameTimer(),sequence),used={},allowed=allowed,expires=os.time()+Config.SessionSeconds}
        sessions[src]=s
        TriggerClientEvent('jrs_weapons:store:opened',src,{request=request,token=s.token,shop=shop,label=Config.Shops[shop].label,items=list,cash=W.character(src).money,maxAmmo=Config.MaxAmmoBoxes})
    end,debug.traceback)
    if not ok then print('[jrs_weapons] Store open failed: '..tostring(err)); reject('not_ready') end
end)
RegisterNetEvent('jrs_weapons:store:buy',function(token,id,count,request)
    local src=tonumber(source)
    local s=src and sessions[src]
    if not s or token~=s.token or type(request)~='string' or #request>64 or #request==0 then return end
    if not W.same(src,s.character) then return end
    if s.expires<os.time() then result(src,s,request,'expired') return end
    if s.used[request] then result(src,s,request,'duplicate') return end
    if locks[src] or limited(src,'buy',Config.PurchaseCooldown) then result(src,s,request,'busy') return end
    local p=type(id)=='string' and products[id]
    if not p or not s.allowed[id] or not W.finite(count) or count%1~=0 or count<1
        or (p.kind=='weapon' and count~=1) or count>Config.MaxAmmoBoxes then result(src,s,request,'invalid') return end
    s.used[request],locks[src]=true,true
    local ok,err=xpcall(function()
        local nearby,reason=W.near(src,s.shop)
        if not nearby then result(src,s,request,reason) return end
        if W.read(W.key(s.character)) then result(src,s,request,'review') return end
        local canCarry
        if p.kind=='weapon' then canCarry=W.canCarryWeapon(src)
        else canCarry=W.inventory('canCarryItem',src,p.name,count)==true and W.inventory('canAcquireItem',src,p.name,count)==true end
        if not canCarry then result(src,s,request,'full') return end
        if not W.same(src,s.character) or not W.near(src,s.shop) then return end
        local total=math.floor(p.price*count*100+0.5)/100
        if W.character(src).money<total then result(src,s,request,'no_money') return end
        local key=W.key(s.character)
        local record={stage='debit',amount=total,product=id,count=count,request=request,time=os.time()}
        W.write(key,record)
        if total>0 and W.core().removeMoney(src,0,total)~=true then W.write(key,nil); result(src,s,request,'no_money'); return end
        record.stage='grant'; W.write(key,record)
        if not W.same(src,s.character) or not W.near(src,s.shop) then W.refund(src,s.character,record) return end
        local granted
        if p.kind=='weapon' then
            local reply=W.grantWeapon(src,p)
            if reply.unknown then
                print('[jrs_weapons] Unknown weapon grant outcome; review '..key..' / '..id)
                result(src,s,request,'review'); return
            end
            granted=reply.ok
        else granted=W.inventory('addItem',src,p.name,count,nil,{sourceResource='jrs_weapons'})==true end
        if granted then
            W.write(key,nil)
            s.expires=os.time()+Config.SessionSeconds
            result(src,s,request,'bought',count,W.label(src,p),total)
        else
            local returned=W.refund(src,s.character,record)
            result(src,s,request,returned and 'failed' or 'review')
        end
    end,debug.traceback)
    locks[src]=nil
    if not ok then print('[jrs_weapons] Purchase requires review: '..tostring(err)); result(src,s,request,'review') end
end)
RegisterNetEvent('jrs_weapons:store:close',function(token)
    local s=sessions[tonumber(source)]
    if s and s.token==token then sessions[tonumber(source)]=nil end
end)
AddEventHandler('playerDropped',function()
    local src=tonumber(source)
    sessions[src]=nil
    rate[src..':open'],rate[src..':buy']=nil,nil
end)
-- Inventory still queries this compatibility export when equipping a weapon.
-- The free store has no level gate.
exports('GetWeaponRequiredLevel',function() return 0 end)
