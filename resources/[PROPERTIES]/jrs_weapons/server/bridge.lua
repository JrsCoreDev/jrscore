WeaponStore = {}
local W = WeaponStore
function W.finite(n) return type(n)=='number' and n==n and n~=math.huge and n~=-math.huge end
function W.core()
    if GetResourceState('jrs_core')~='started' then return nil end
    return exports.jrs_core:getCoreApi()
end
function W.inventory(method,...)
    assert(GetResourceState('jrs_inventory')=='started','JRS Inventory is unavailable')
    return exports.jrs_inventory[method](exports.jrs_inventory,...)
end
function W.character(src)
    local api=W.core()
    if not api or not GetPlayerName(src) or not api.IsCharacterReady(src) then return nil end
    local c=api.GetCharacter(src)
    if type(c)~='table' then return nil end
    local id=tonumber(c.charIdentifier or c.charidentifier)
    local cash=tonumber(c.money)
    if not W.finite(id) or id<1 or id%1~=0 or type(c.identifier)~='string' or c.identifier=='' or not W.finite(cash) then return nil end
    return {identifier=c.identifier,charId=id,money=cash}
end
function W.same(src,c)
    local current=W.character(src)
    return current and c and current.identifier==c.identifier and current.charId==c.charId
end
function W.key(c) return ('order:%s:%s'):format(c.identifier,c.charId) end
function W.alive(src)
    local ped=GetPlayerPed(src)
    if not ped or ped==0 or not DoesEntityExist(ped) then return false end
    local player=Player(src)
    local state=player and player.state
    if not state then return false end
    for _,key in ipairs({'jrsIncapacitated','isDead','dead','downed'}) do
        if state[key]==true or state[key]==1 then return false end
    end
    -- RedM's server sync tree may have no ped-health node: both health and
    -- maximum health then read as zero. That is unavailable data, not death.
    local hasMaximum,maximum=pcall(GetEntityMaxHealth,ped)
    if hasMaximum and W.finite(maximum) and maximum>0 then
        local hasHealth,health=pcall(GetEntityHealth,ped)
        return hasHealth and W.finite(health) and health>0
    end
    return true
end
function W.near(src,shop)
    local s=Config.Shops[shop]
    if not s then return false,'invalid' end
    if GetPlayerRoutingBucket(src)~=0 then return false,'wrong_instance' end
    if not W.alive(src) then return false,'not_alive' end
    local a,b=GetEntityCoords(GetPlayerPed(src)),s.coords
    if (a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2<=Config.ServerDistance^2 then return true end
    return false,'too_far'
end
function W.notify(src,key,...)
    local api=W.core()
    if api then api.NotifyTip(src,_Up(src,key,...),5000) end
end
function W.label(src,p) return JrsLang.Of(src)=='ar' and p.label_ar or p.label end
function W.write(key,value)
    if value then SetResourceKvp(key,json.encode(value)) else DeleteResourceKvp(key) end
end
function W.read(key)
    local encoded=GetResourceKvpString(key)
    if not encoded then return nil end
    local ok,value=pcall(json.decode,encoded)
    if not ok or type(value)~='table' then return {stage='review'} end
    return value
end
function W.refund(src,c,record)
    local key=W.key(c)
    if record.amount==0 then W.write(key,nil) return true end
    record.stage='refund'; W.write(key,record)
    if not W.same(src,c) then return false end
    record.stage='refunding'; W.write(key,record)
    local ok,added=pcall(function() return W.core().addMoney(src,0,record.amount) end)
    if ok and added==true then W.write(key,nil) return true end
    if ok then record.stage='refund'; W.write(key,record) end
    print('[jrs_weapons] Refund remains held for '..key..' / '..tostring(record.amount))
    return false
end
function W.canCarryWeapon(src)
    local p,done=promise.new(),false
    local function finish(value) if not done then done=true p:resolve(value==true) end end
    TriggerEvent('jrsCore:canCarryWeapons',src,1,finish)
    SetTimeout(Config.GrantTimeout,function() finish(false) end)
    return Citizen.Await(p)
end
function W.grantWeapon(src,p)
    local waiting,done=promise.new(),false
    local function finish(value) if not done then done=true waiting:resolve(value) end end
    local accepted=W.inventory('createWeaponOwned',src,p.name,{}, {},function(success,reason)
        finish({ok=success==true,reason=reason})
    end,{sourceResource='jrs_weapons'})
    if accepted==false then finish({ok=false}) end
    SetTimeout(Config.GrantTimeout,function() finish({unknown=true}) end)
    return Citizen.Await(waiting)
end
