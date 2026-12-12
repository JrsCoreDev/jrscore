-- Copyright (c) JRS. Server-authoritative horse purchases, registration, sale and transfer.
local Core = JRSFramework
local pending, locks, soldEntities, cooldowns = {}, {}, {}, {}
local function identity(c) return tostring(c.identifier) .. ':' .. tostring(c.charIdentifier) end
local function character(src) local u=Core.getUser(src); return u and u.getUsedCharacter end
local function integer(n) n=tonumber(n);return n and n>0 and n%1==0 and n<2147483647 and n end
local function trainer(c)
    for _,job in ipairs(Config.trainerJob or {}) do if c.job==job.name and c.jobGrade>=(tonumber(job.grade) or 0) then return true end end
    return false
end
local function matches(c,jobs)
    for _,job in pairs(jobs or {}) do if c.job==job.name and c.jobGrade>=(tonumber(job.grade) or 0) then return true end end
    return false
end
local function near(src,coords,distance)
    local ped=GetPlayerPed(src)
    return ped and ped~=0 and DoesEntityExist(ped) and #(GetEntityCoords(ped)-coords)<=distance
end
local function site(src,c,tamed)
    for id,cfg in pairs(tamed and Trainers or Stables) do
        if near(src,cfg.npc.coords,math.max(4,(tonumber(cfg.shop.distance) or 2)+2)) then
            if tamed then return not Config.trainerOnly or trainer(c) end
            local hours=cfg.shop.hours
            if hours and hours.active then
                local hour=Core.Hour()
                if not hour or (hours.close<hours.open and not(hour>=hours.open or hour<hours.close)) or (hours.close>=hours.open and not(hour>=hours.open and hour<hours.close)) then return false end
            end
            if cfg.shop.jobsEnabled and not matches(c,cfg.shop.jobs) then return false end
            if cfg.trainerBuy and not trainer(c) then return false end
            return id
        end
    end
    return false
end
local function horseConfig(model)
    if type(model)~='string' then return nil end
    for _,breed in pairs(Horses) do if breed.colors[model] then return breed.colors[model] end end
end
local function cap(c) return tonumber(trainer(c) and Config.maxTrainerHorses or Config.maxPlayerHorses) or 5 end
local function count(c)
    return tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM player_horses WHERE identifier = ? AND charid = ? AND dead = 0',{c.identifier,c.charIdentifier})) or 0
end
local function money(value)
    value=tonumber(value)
    return value and value==value and value>=0 and value<=100000000 and math.floor(value*100+0.000001)/100 or nil
end
local function name(value)
    if type(value)~='string' or value:find('[%c<>]') then return nil end
    value=value:match('^%s*(.-)%s*$')
    local n=utf8.len(value)
    return n and n>0 and n<=30 and value or nil
end
local function liveTamed(src,netId,model)
    netId=integer(netId)
    if not netId or StableHorseStorage.IsOwned(netId) then return nil end
    local entity=NetworkGetEntityFromNetworkId(netId)
    if entity==0 or not DoesEntityExist(entity) or NetworkGetEntityOwner(entity)~=src or GetEntityHealth(entity)<=0
        or GetEntityModel(entity)~=joaat(model) or not near(src,GetEntityCoords(entity),8) then return nil end
    local state=Entity(entity).state
    if state and state.myHorseId then return nil end
    return entity
end
local function same(src,c)
    local current=character(src)
    return current and identity(current)==identity(c)
end
local function exclusive(src,fn)
    local c=character(src)
    if not c then return false end
    local key=identity(c)
    if locks[key] then return false end
    locks[key]=true
    local ok,result=pcall(fn,c)
    locks[key]=nil
    if not ok then print('[jrs_stables] Horse market operation failed: '..tostring(result)) end
    return ok and result==true
end
local function preflight(src,data,tamed)
    if type(data)~='table' or type(data.IsCash)~='boolean' then return false end
    return exclusive(src,function(c)
        local cfg=horseConfig(data.ModelH)
        if not cfg or not site(src,c,tamed) or count(c)>=cap(c) then return false end
        local currency=data.IsCash and 0 or 1
        if not tamed and Config.currencyType~=2 and Config.currencyType~=currency then return false end
        if tamed and (not Config.allowKeep or not data.IsCash or data.origin~='tameHorse'
            or not liveTamed(src,data.mountNetId,data.ModelH)) then return false end
        local price=money(tamed and Config.regCost or cfg[data.IsCash and 'cashPrice' or 'goldPrice'])
        if not price or (tonumber(currency==0 and c.money or c.gold) or 0)<price then
            Core.NotifyRightTip(src,_Up(src,currency==0 and 'shortCash' or 'shortGold'),4000);return false
        end
        pending[src]={owner=identity(c),model=data.ModelH,currency=currency,price=price,tamed=tamed,netId=data.mountNetId,expires=GetGameTimer()+180000}
        return true
    end)
end
local function save(src,data,tamed)
    if type(data)~='table' then return false end
    return exclusive(src,function(c)
        local quote=pending[src]
        if not quote or quote.expires<GetGameTimer() or quote.owner~=identity(c) or quote.tamed~=tamed
            or quote.model~=data.ModelH or quote.currency~=(data.IsCash and 0 or 1) then return false end
        local horseName=name(data.name)
        if not horseName or (data.gender~='male' and data.gender~='female') or not site(src,c,tamed) then return false end
        if tamed and not liveTamed(src,quote.netId,quote.model) then return false end
        if count(c)>=cap(c) or not same(src,c) then return false end
        pending[src]=nil -- one quote cannot create two horses, including simultaneous requests.
        if quote.price>0 and c.removeCurrency(src,quote.currency,quote.price)~=true then return false end
        local ok,id=pcall(MySQL.insert.await,'INSERT INTO player_horses (identifier,charid,name,model,gender,captured) VALUES (?,?,?,?,?,?)',
            {c.identifier,c.charIdentifier,horseName,quote.model,data.gender,tamed and 1 or 0})
        if not ok or not tonumber(id) then
            if quote.price>0 then c.addCurrency(src,quote.currency,quote.price) end
            return false
        end
        return true
    end)
end
Core.Callback.Register('jrs_stables:BuyHorse',function(src,cb,data) cb(preflight(src,data,false)) end)
Core.Callback.Register('jrs_stables:RegisterHorse',function(src,cb,data) cb(preflight(src,data,true)) end)
Core.Callback.Register('jrs_stables:SaveNewHorse',function(src,cb,data) cb(save(src,data,false)) end)
Core.Callback.Register('jrs_stables:SaveTamedHorse',function(src,cb,data) cb(save(src,data,true)) end)
Core.Callback.Register('jrs_stables:UpdateHorseName',function(src,cb,data)
    cb(exclusive(src,function(c)
        local id=type(data)=='table' and integer(data.horseId)
        local value=id and name(data.name)
        if not value or not site(src,c,false) then return false end
        local row=MySQL.single.await('SELECT name FROM player_horses WHERE id=? AND identifier=? AND charid=?',{id,c.identifier,c.charIdentifier})
        if not row then return false end
        if row.name==value then return true end
        return MySQL.update.await('UPDATE player_horses SET name=? WHERE id=? AND identifier=? AND charid=?',{value,id,c.identifier,c.charIdentifier})==1
    end))
end)
local function emptyCargo(id)
    local counts=StableStorage.Counts('horse_'..id)
    if not counts then return false end
    for _,n in pairs(counts) do if n>0 then return false end end
    return true
end
Core.Callback.Register('jrs_stables:SellMyHorse',function(src,cb,data)
    cb(exclusive(src,function(c)
        local id=type(data)=='table' and integer(data.horseId)
        if not id or not site(src,c,false) or not emptyCargo(id) then return false end
        local row=MySQL.single.await('SELECT * FROM player_horses WHERE id=? AND identifier=? AND charid=? AND dead=0',{id,c.identifier,c.charIdentifier})
        local cfg=row and horseConfig(row.model)
        local price=cfg and money(cfg.cashPrice*(tonumber(row.captured)==1 and Config.tamedSellPrice or Config.sellPrice))
        if not price or not same(src,c) then return false end
        if MySQL.update.await('DELETE FROM player_horses WHERE id=? AND identifier=? AND charid=?',{id,c.identifier,c.charIdentifier})~=1 then return false end
        if price>0 and c.addCurrency(src,0,price)~=true then
            local fields={'id','identifier','charid','selected','name','model','components','gender','xp','captured','born','health','stamina','writhe','dead'}
            local values,quoted,placeholders={},{},{}
            for _,field in ipairs(fields) do if row[field]~=nil then values[#values+1]=row[field];quoted[#quoted+1]='`'..field..'`';placeholders[#placeholders+1]='?' end end
            MySQL.insert.await('INSERT INTO player_horses ('..table.concat(quoted,',')..') VALUES ('..table.concat(placeholders,',')..')',values)
            return false
        end
        StableHorseStorage.Forget(id);HorseCare.Cleanup(src);HorseCare.Forget(id);StableStorage.DeleteEmpty('horse_'..id)
        TriggerClientEvent('jrs_stables:horse:ownershipChanged',src,id)
        Core.NotifyRightTip(src,_Up(src,'soldHorse')..price,4000)
        return true
    end))
end)
local function sellTamed(src,data)
    return exclusive(src,function(c)
        if not Config.allowSale or type(data)~='table' or not site(src,c,true) then return false end
        local cfg=horseConfig(data.model)
        local netId=integer(data.netId)
        if not cfg or not netId or soldEntities[netId] or not liveTamed(src,netId,data.model) then return false end
        local key=identity(c)
        if (cooldowns[key] or 0)>GetGameTimer() then return false end
        local price=money(math.ceil(cfg.cashPrice*Config.tamedSellPrice))
        if not price or price>0 and c.addCurrency(src,0,price)~=true then return false end
        soldEntities[netId]=true
        cooldowns[key]=GetGameTimer()+(tonumber(Config.cooldown.sellTame) or 15)*60000
        SetTimeout(300000,function() soldEntities[netId]=nil end)
        Core.NotifyRightTip(src,_Up(src,'soldHorse')..price,4000)
        return true
    end)
end
Core.Callback.Register('jrs_stables:SellTamedHorse',function(src,cb,data) cb(sellTamed(src,data)) end)
-- Legacy fire-and-forget sale events cannot attest to a networked horse; use the callback.
RegisterNetEvent('jrs_stables:SellTamedHorse',function() end)
Core.Callback.Register('jrs_stables:CheckPlayerCooldown',function(src,cb,kind)
    local c=character(src)
    cb(c and kind=='sellTame' and (cooldowns[identity(c)] or 0)>GetGameTimer() or false)
end)
RegisterNetEvent('jrs_stables:SaveHorseTrade',function(target,id)
    local src=tonumber(source)
    target,id=integer(target),integer(id)
    if not target or not id or target==src then return end
    exclusive(src,function(c)
        local recipient=character(target)
        if not recipient or locks[identity(recipient)] then return false end
        local targetPed=GetPlayerPed(target)
        if not targetPed or targetPed==0 or not near(src,GetEntityCoords(targetPed),6) then return false end
        local key=identity(recipient);locks[key]=true
        local ok,changed=pcall(function()
            if count(recipient)>=cap(recipient) or not same(target,recipient) or not same(src,c) then return false end
            return MySQL.update.await('UPDATE player_horses SET identifier=?,charid=?,selected=0 WHERE id=? AND identifier=? AND charid=? AND dead=0',
                {recipient.identifier,recipient.charIdentifier,id,c.identifier,c.charIdentifier})==1
        end)
        locks[key]=nil
        if not ok or not changed then return false end
        StableHorseStorage.Forget(id);HorseCare.Cleanup(src)
        TriggerClientEvent('jrs_stables:horse:ownershipChanged',src,id)
        Core.NotifyRightTip(src,_Up(src,'youGave')..recipient.firstname.._Up(src,'aHorse'),4000)
        Core.NotifyRightTip(target,c.firstname.._Up(target,'gaveHorse'),4000)
        return true
    end)
end)
local function cleanup(src) pending[tonumber(src)]=nil end
AddEventHandler('playerDropped',function() cleanup(source) end)
AddEventHandler('jrs_core:server:characterUnloaded',cleanup)
