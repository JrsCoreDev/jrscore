local W=WeaponStore
local pending,sequence={},0
local function compatible(name,p)
    name=tostring(name):upper()
    if p.family=='RIFLE' then
        return (name:find('RIFLE',1,true) or name:find('SNIPER',1,true))
            and not name:find('VARMINT',1,true) and not name:find('ELEPHANT',1,true)
    end
    return name:find(p.family,1,true)~=nil
end
local function registerAmmo()
    if GetResourceState('jrs_inventory')~='started' then return end
    for _,p in ipairs(Config.Products) do
        if p.kind=='ammo' then
            assert(type(p.ammo)=='string' and p.rounds>0 and p.maxAmmo>=p.rounds,'Invalid ammunition configuration')
            W.inventory('RegisterUsableItem',p.name,function(data)
                local src=tonumber(data and data.source)
                if not src or pending[src] then return end
                local c=W.character(src)
                if not c or not W.alive(src) then return end
                sequence=sequence+1
                local use={token=('%s:%s:%s'):format(src,GetGameTimer(),sequence),product=p,character=c,working=false}
                pending[src]=use
                TriggerClientEvent('jrs_weapons:ammo:requestUse',src,use.token,p.ammo)
                SetTimeout(5000,function() if pending[src]==use and not use.working then pending[src]=nil end end)
            end)
        end
    end
end
RegisterNetEvent('jrs_weapons:ammo:completeUse',function(token,heldHash,liveAmmo)
    local src=tonumber(source)
    local use=src and pending[src]
    if not use or use.token~=token or use.working then return end
    if not W.finite(heldHash) or not W.finite(liveAmmo) or liveAmmo<0 or liveAmmo%1~=0 then return end
    use.working=true
    local p=use.product
    local ok,err=xpcall(function()
        if not W.same(src,use.character) or not W.alive(src) then return end
        local rows=W.inventory('getWeaponsMe',src)
        if pending[src]~=use or not W.same(src,use.character) or not W.alive(src) then return end
        local selected,score=nil,-1
        for _,row in ipairs(rows) do
            if compatible(row.name,p) then
                local rank=tonumber(row.used)==1 and 1 or 0
                if rank==1 and GetHashKey(row.name)%4294967296==heldHash%4294967296 then rank=2 end
                if rank>score then selected,score=row,rank end
            end
        end
        if not selected then W.notify(src,'wrong_weapon'); return end
        local ammo=type(selected.ammo)=='table' and selected.ammo or json.decode(selected.ammo or '{}')
        if type(ammo)~='table' then ammo={} end
        local current=tonumber(ammo[p.ammo]) or 0
        if score==2 then current=liveAmmo end
        if not W.finite(current) then W.notify(src,'ammo_failed'); return end
        current=math.max(0,math.min(p.maxAmmo,math.floor(current)))
        if current>=p.maxAmmo then W.notify(src,'weapon_full'); return end
        if not W.same(src,use.character) or not W.alive(src) then return end
        if W.inventory('subItem',src,p.name,1,{sourceResource='jrs_weapons'})~=true then W.notify(src,'ammo_missing'); return end
        if not W.same(src,use.character) then
            print(('[jrs_weapons] Ammo box %s removed during character unload; administrator review required for %s.'):format(p.name,W.key(use.character)))
            return
        end
        ammo[p.ammo]=math.min(p.maxAmmo,current+p.rounds)
        if W.inventory('syncWeaponAmmo',src,tonumber(selected.id),ammo,p.ammo,ammo[p.ammo],GetHashKey(selected.name))~=true then
            local returned=W.inventory('addItem',src,p.name,1,nil,{sourceResource='jrs_weapons'})
            if returned~=true then print('[jrs_weapons] Failed ammunition refund for '..W.key(use.character)) end
            W.notify(src,'ammo_failed'); return
        end
        W.notify(src,'ammo_loaded')
    end,debug.traceback)
    if pending[src]==use then pending[src]=nil end
    if not ok then print('[jrs_weapons] Ammunition operation requires review: '..tostring(err)); W.notify(src,'ammo_failed') end
end)
CreateThread(registerAmmo)
AddEventHandler('onResourceStart',function(name) if name=='jrs_inventory' then pending={} registerAmmo() end end)
AddEventHandler('playerDropped',function() pending[tonumber(source)]=nil end)
