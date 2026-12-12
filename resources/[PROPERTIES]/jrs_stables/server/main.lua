local Core = JRSFramework
local DevModeActive = Config.devMode

local function DebugPrint(message)
    if DevModeActive then
        print('^1[DEV MODE] ^4' .. message)
    end
end


local function LogToDiscord() end -- no Discord log in the light edition

local TackLocks = {}
Core.Callback.Register('jrs_stables:BuyTack', function(source, cb, data)
    local src = source
    local user = Core.getUser(src)
    if not user or type(data) ~= 'table' then return cb(false) end
    local character = user.getUsedCharacter
    local key = character.identifier .. ':' .. tostring(character.charIdentifier)
    if TackLocks[key] then return cb(false) end
    TackLocks[key] = true
    local charged, currencyType = 0, tonumber(data.currencyType)
    local ok, saved = pcall(function()
        local id = tonumber(data.horseId)
        local site = type(data.site)=='string' and Stables[data.site]
        local ped = GetPlayerPed(src)
        if not id or id%1~=0 or id<=0 or not site or not ped or ped==0 or not DoesEntityExist(ped) then return false end
        if #(GetEntityCoords(ped)-site.npc.coords)>8 then return false end
        if currencyType~=0 and currencyType~=1 then return false end
        if Config.currencyType~=2 and currencyType~=Config.currencyType then return false end
        local row = MySQL.single.await('SELECT * FROM player_horses WHERE id = ? AND identifier = ? AND charid = ? LIMIT 1',
            {id,character.identifier,character.charIdentifier})
        if not row or tonumber(row.dead)==1 or tonumber(row.writhe)==1 or type(data.components)~='table' then return false end
        local owned = {}
        for _, hash in ipairs(StableTack.List(row.components)) do owned[StableTack.Hash(hash)]=true end
        local count = 0
        for _, value in pairs(data.components) do
            count=count+1
            local hash=StableTack.Hash(value)
            if count>64 or not hash or not StableTack.items[hash] and not owned[hash] then return false end
        end
        local components = StableTack.List(data.components)
        local price = 0
        for _, hash in ipairs(components) do
            local value=StableTack.Hash(hash)
            if not owned[value] then
                local item=StableTack.items[value].item
                price=price+(tonumber(item[currencyType==0 and 'cashPrice' or 'goldPrice']) or 0)
            end
        end
        local balance=currencyType==0 and character.money or character.gold
        if price>0 and balance<price then
            Core.NotifyRightTip(src,_Up(src,currencyType==0 and 'shortCash' or 'shortGold'),4000)
            return false
        end
        local encoded=json.encode(components)
        if encoded==row.components then return true end
        if price>0 then
            if character.removeCurrency(src,currencyType,price)==false then return false end
            charged=price
        end
        -- A concurrent sale/transfer/edit cannot charge for a horse that no longer matches.
        local changed=MySQL.update.await('UPDATE player_horses SET components = ? WHERE id = ? AND identifier = ? AND charid = ? AND components = ?',
            {encoded,id,character.identifier,character.charIdentifier,row.components})
        if changed~=1 then return false end
        charged=0
        Core.NotifyRightTip(src,_Up(src,price>0 and 'purchaseSuccessful' or 'tackSaved'),4000)
        return true
    end)
    if charged>0 then character.addCurrency(src,currencyType,charged) end
    TackLocks[key]=nil
    if not ok or not saved then Core.NotifyRightTip(src,_Up(src,'tackSaveFailed'),4000) end
    cb(ok and saved==true)
end)

RegisterNetEvent('jrs_stables:UpdateHorseXp', function(Xp, horseId)
    if Config.HorseTraining.enabled then return end -- Ability XP is awarded by the server training course.
    local src = source
    local user = Core.getUser(src)
    if not user then return end

    local character = user.getUsedCharacter
    local identifier = character.identifier
    local charid = character.charIdentifier

    Xp = math.floor(tonumber(Xp) or -1)
    if Xp < 0 or Xp > 100000 then return end
    MySQL.query.await('UPDATE `player_horses` SET `xp` = ? WHERE `id` = ? AND `identifier` = ? AND `charid` = ?',
    { Xp, horseId, identifier, charid })

    LogToDiscord(charid, _U('discordHorseXPGain'))
end)

RegisterNetEvent('jrs_stables:SaveHorseStatsToDb', function(health, stamina, id)
    local src = source
    local user = Core.getUser(src)
    if not user then return end

    local character = user.getUsedCharacter
    local identifier = character.identifier
    local charid = character.charIdentifier
    local horseHealth = math.max(0, math.min(100, tonumber(health) or 100))
    local horseStamina = math.max(0, math.min(100, tonumber(stamina) or 100))
    local horseId = tonumber(id)

    DebugPrint(('Saving horse stats: %s'):format(tostring(horseId)))
    MySQL.query.await('UPDATE `player_horses` SET `health` = ?, `stamina` = ? WHERE id = ? AND `identifier` = ? AND `charid` = ?',
    { horseHealth, horseStamina, horseId, identifier, charid })
end)

RegisterNetEvent('jrs_stables:SelectHorse', function(data)
    if Config.HorseTraining.enabled then return end -- Use the validated horse:select callback.
    local src = source
    local user = Core.getUser(src)
    if not user then return end

    local character = user.getUsedCharacter
    local identifier = character.identifier
    local charid = character.charIdentifier
    local selectedHorseId = data.horseId

    -- Deselect all horses for the character
    MySQL.query.await('UPDATE `player_horses` SET `selected` = ? WHERE `charid` = ? AND `identifier` = ? AND `dead` = ?',
    { 0, charid, identifier, 0 })

    -- Select the specified horse
    MySQL.query.await('UPDATE `player_horses` SET `selected` = ? WHERE `id` = ? AND `charid` = ? AND `identifier` = ?',
    { 1, selectedHorseId, charid, identifier })
end)

RegisterNetEvent('jrs_stables:SetHorseWrithe', function(horseId)
    local src = source
    local user = Core.getUser(src)
    if not user then return end

    local character = user.getUsedCharacter
    local identifier = character.identifier
    local charid = character.charIdentifier

    MySQL.query.await('UPDATE `player_horses` SET `writhe` = ? WHERE `id` = ? AND `identifier` = ? AND `charid` = ?',
    { 1, horseId, identifier, charid })
end)

-- Update Horse Selected and Dead Status After Death Event
RegisterNetEvent('jrs_stables:UpdateHorseStatus', function(horseId, action)
    local src = source
    local user = Core.getUser(src)
    if not user then return end

    local character = user.getUsedCharacter
    local identifier = character.identifier
    local charid = character.charIdentifier

    local current = MySQL.single.await('SELECT selected, dead, writhe FROM player_horses WHERE id = ? AND identifier = ? AND charid = ?', {horseId,identifier,charid})
    if not current then return end
    if action~=nil and action~='dead' and action~='deselect' then return end
    if Config.HorseTraining.enabled and action == nil then
        if tonumber(current.dead) == 1 then return end
        if tonumber(current.writhe) == 1 and not HorseCare.CanClearWrithe(src, horseId) then return end
    end
    local selected = (action == 'dead' or action == 'deselect') and 0 or tonumber(current.selected) or 0
    local dead = action == 'dead' and 1 or tonumber(current.dead) or 0
    local writhe = tonumber(current.writhe) or 0
    if action=='dead' or action==nil then writhe=0 end

    MySQL.query.await('UPDATE `player_horses` SET `selected` = ?, `writhe` = ?, `dead` = ? WHERE `id` = ? AND `identifier` = ? AND `charid` = ?',
    { selected, writhe, dead, horseId, identifier, charid })
end)

Core.Callback.Register('jrs_stables:GetHorseData', function(source, cb)
    local src = source
    local user = Core.getUser(src)

    if not user then
        DebugPrint('User not found for source: ' .. tostring(src))
        return cb(false)
    end

    local character = user.getUsedCharacter

    local horses = MySQL.query.await('SELECT * FROM `player_horses` WHERE `charid` = ? AND `identifier` = ? AND `dead` = ?',
    { character.charIdentifier, character.identifier, 0 })

    if #horses == 0 then
        Core.NotifyRightTip(src, _Up(src, 'noHorses'), 4000)
        return cb(false)
    end

    local selectedHorse = nil
    for _, horse in ipairs(horses) do
        if horse.selected == 1 then
            selectedHorse = horse
            break
        end
    end

    if selectedHorse and (tonumber(selectedHorse.dead)==1 or tonumber(selectedHorse.writhe)==1) then
        Core.NotifyRightTip(src, HorseText('horseNeedRevive',src),4000)
        return cb(false)
    end
    if not selectedHorse then
        Core.NotifyRightTip(src, _Up(src, 'noSelectedHorse'), 4000)
        return cb(false)
    end

    cb({
        model = selectedHorse.model,
        name = selectedHorse.name,
        components = json.encode(StableTack.List(selectedHorse.components)),
        id = selectedHorse.id,
        gender = selectedHorse.gender,
        xp = selectedHorse.xp,
        captured = selectedHorse.captured,
        health = selectedHorse.health,
        stamina = selectedHorse.stamina,
        writhe = selectedHorse.writhe,
        training = HorseCare.Decorate(selectedHorse).training
    })
end)

Core.Callback.Register('jrs_stables:GetMyHorses', function(source, cb)
    local src = source
    local user = Core.getUser(src)

    -- Check if the user exists
    if not user then
        DebugPrint('User not found for source: ' .. tostring(src))
        return cb(false)
    end

    local character = user.getUsedCharacter
    local identifier = character.identifier
    local charid = character.charIdentifier

    local horses = MySQL.query.await('SELECT * FROM `player_horses` WHERE `charid` = ? AND `identifier` = ? ORDER BY id', { charid, identifier }) or {}
    for _, horse in ipairs(horses) do HorseCare.Decorate(horse) end
    cb(horses)
end)

-- Tack changes use BuyTack so payment and persistence cannot get separated.
Core.Callback.Register('jrs_stables:UpdateComponents', function(source, cb)
    cb(false)
end)

-- Horse storage and item use are implemented through the canonical JRS inventory modules.

Core.Callback.Register('jrs_stables:HorseReviveItem', function(source, cb)
    local src = source
    local user = Core.getUser(src)
    if not user then return cb(false) end

    local reviveItem = Config.reviver
    local hasItem = JRSInventory.Item(src, reviveItem)

    if not hasItem then
        return cb(false)
    end

    if Config.HorseTraining.enabled and not HorseCare.AuthorizeItemRevive(src) then return cb(false) end
    if exports.jrs_inventory:subItem(src, reviveItem, 1) ~= true then
        HorseCare.RevokeItemRevive(src)
        return cb(false)
    end
    cb(true)
end)

Core.Callback.Register('jrs_stables:CheckJob', function(source, cb, trainer, site)
    local src = source
    local user = Core.getUser(src)
    if not user then return cb(false) end

    local character = user.getUsedCharacter
    local cfg=type(site)=='string' and Stables[site]
    if not trainer and not cfg then return cb({false,character.job}) end
    local jobConfig = trainer and Config.trainerJob or cfg.shop.jobs

    local hasJob = false
    for _, job in pairs(jobConfig) do
        if (character.job == job.name) and (tonumber(character.jobGrade) >= tonumber(job.grade)) then
            hasJob = true
            break
        end
    end

    cb({hasJob, character.job})
end)

RegisterNetEvent('jrs_core:instanceplayers', function(setRoom)
    local src = source
    local user = Core.getUser(src)
    if not user then return end

    if setRoom == 0 then
        Wait(3000)
        TriggerClientEvent('jrs_stables:UpdateMyHorseEntity', src)
    end
end)

--- Check if properly downloaded
function file_exists(name)
    local f = LoadResourceFile(GetCurrentResourceName(), name)
    return f ~= nil
end


