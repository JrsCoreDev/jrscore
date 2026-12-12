-- JRS client runtime; sections execute in manifest order.

-- Source section: modules/menu/client.lua
do
local Menu = {}
local resourceName = GetCurrentResourceName()
local UI_OWNER = 'jrs_core:menu'

local function moduleMessage(payload)
    SendNUIMessage({ __jrsModule = 'menu', payload = payload })
end

Menu.Opened = {}
Menu.RegisteredTypes = {}

local function updateUiState()
    local open = #Menu.Opened > 0
    if JRSUI then
        if open then
            local ok = JRSUI.Acquire(UI_OWNER, { focus = false, cursor = false, kind = 'menu' })
            if ok ~= true then return false end
        else
            JRSUI.Release(UI_OWNER)
        end
    else
        TriggerEvent('jrs_hud:busy', resourceName, open)
    end
    return true
end

Menu.RegisteredTypes['default'] = {
    open = function(_, namespace, name, data)
        moduleMessage({ ac = 'open', ns = namespace, id = name, dt = data })
    end,
    close = function(_, namespace, name)
        moduleMessage({ ac = 'close', ns = namespace, id = name })
    end
}

function Menu.Open(typeName, namespace, name, data, submit, cancel, change, close)
    typeName = tostring(typeName or 'default')
    namespace = tostring(namespace or GetInvokingResource() or resourceName)
    name = tostring(name or 'menu')
    data = type(data) == 'table' and data or {}
    data.elements = type(data.elements) == 'table' and data.elements or {}

    local renderer = Menu.RegisteredTypes[typeName]
    if not renderer then return nil, 'unknown_menu_type' end
    if JRSUI then
        local busy, owner = JRSUI.IsBusy(UI_OWNER)
        if busy then return nil, 'ui_busy:' .. tostring(owner) end
    end

    -- Avoid duplicate instances with the same identity.
    Menu.Close(typeName, namespace, name)

    local inst = {
        type = typeName,
        namespace = namespace,
        name = name,
        data = data,
        submit = submit,
        cancel = cancel,
        change = change,
    }

    inst.close = function()
        renderer.close(typeName, namespace, name)
        for i = #Menu.Opened, 1, -1 do
            local item = Menu.Opened[i]
            if item == inst or (item.type == typeName and item.namespace == namespace and item.name == name) then
                table.remove(Menu.Opened, i)
            end
        end
        updateUiState()
        if close then pcall(close) end
    end

    inst.update = function(query, newData)
        query = type(query) == 'table' and query or {}
        newData = type(newData) == 'table' and newData or {}
        for i = 1, #inst.data.elements do
            local matched = true
            for k, v in pairs(query) do
                if inst.data.elements[i][k] ~= v then matched = false break end
            end
            if matched then
                for k, v in pairs(newData) do inst.data.elements[i][k] = v end
            end
        end
    end

    inst.refresh = function()
        renderer.open(typeName, namespace, name, inst.data)
    end
    inst.setElement = function(i, key, val)
        if inst.data.elements[i] then inst.data.elements[i][key] = val end
    end
    inst.setElements = function(newElements)
        inst.data.elements = type(newElements) == 'table' and newElements or {}
    end
    inst.setTitle = function(val) inst.data.title = val end
    inst.removeElement = function(query)
        query = type(query) == 'table' and query or {}
        for i = #inst.data.elements, 1, -1 do
            local matched = true
            for k, v in pairs(query) do
                if not inst.data.elements[i] or inst.data.elements[i][k] ~= v then matched = false break end
            end
            if matched then table.remove(inst.data.elements, i) end
        end
    end

    Menu.Opened[#Menu.Opened + 1] = inst
    renderer.open(typeName, namespace, name, data)
    updateUiState()
    PlaySoundFrontend('SELECT', 'RDRO_Character_Creator_Sounds', true, 0)
    return inst
end

function Menu.Close(typeName, namespace, name)
    for i = #Menu.Opened, 1, -1 do
        local item = Menu.Opened[i]
        if item and item.type == typeName and item.namespace == namespace and item.name == name then
            item.close()
            return true
        end
    end
    return false
end

function Menu.CloseAll()
    while #Menu.Opened > 0 do
        local item = Menu.Opened[#Menu.Opened]
        if item and item.close then item.close() else table.remove(Menu.Opened) end
    end
    updateUiState()
end

function Menu.GetOpened(typeName, namespace, name)
    for i = #Menu.Opened, 1, -1 do
        local item = Menu.Opened[i]
        if item and item.type == typeName and item.namespace == namespace and item.name == name then
            return item
        end
    end
end

function Menu.GetOpenedMenus() return Menu.Opened end
function Menu.IsOpen(typeName, namespace, name) return Menu.GetOpened(typeName, namespace, name) ~= nil end
function Menu.IsAnyOpen() return #Menu.Opened > 0 end
function Menu.ReOpen(old)
    if not old then return nil end
    return Menu.Open(old.type, old.namespace, old.name, old.data, old.submit, old.cancel, old.change, old.close)
end

RegisterNUICallback('jrs:select', function(data, cb)
    PlaySoundFrontend('SELECT', 'RDRO_Character_Creator_Sounds', true, 0)
    local inst = Menu.GetOpened('default', data and data._ns, data and data._id)
    if inst and inst.submit then pcall(inst.submit, data, inst) end
    if cb then cb('ok') end
end)

RegisterNUICallback('jrs:sfx', function(_, cb)
    PlaySoundFrontend('NAV_LEFT', 'PAUSE_MENU_SOUNDSET', true, 0)
    if cb then cb('ok') end
end)

RegisterNUICallback('jrs:back', function(data, cb)
    PlaySoundFrontend('SELECT', 'RDRO_Character_Creator_Sounds', true, 0)
    local inst = Menu.GetOpened('default', data and data._ns, data and data._id)
    if inst and inst.cancel then pcall(inst.cancel, data, inst) end
    if cb then cb('ok') end
end)

RegisterNUICallback('jrs:sync', function(data, cb)
    local inst = Menu.GetOpened('default', data and data._ns, data and data._id)
    if inst and type(data.elements) == 'table' then
        for i = 1, #data.elements do
            inst.setElement(i, 'value', data.elements[i].value)
            inst.setElement(i, 'selected', data.elements[i].selected == true)
        end
        if inst.change then pcall(inst.change, data, inst) end
    end
    if cb then cb('ok') end
end)

Citizen.CreateThread(function()
    local paused = false
    local queue = {}
    while true do
        Citizen.Wait(#Menu.Opened > 0 and 0 or 150)

        if #Menu.Opened > 0 then
            if IsControlJustReleased(0, 0x43DBF61F) or IsDisabledControlJustReleased(0, 0x43DBF61F) then
                moduleMessage({ ac = 'key', key = 'ENTER' })
            end
            if IsControlJustReleased(0, 0x308588E6) or IsDisabledControlJustReleased(0, 0x308588E6) then
                moduleMessage({ ac = 'key', key = 'BACKSPACE' })
            end
            if IsControlJustReleased(0, 0x911CB09E) or IsDisabledControlJustReleased(0, 0x911CB09E) then
                moduleMessage({ ac = 'key', key = 'TOP' })
            end
            if IsControlJustReleased(0, 0x4403F97F) or IsDisabledControlJustReleased(0, 0x4403F97F) then
                moduleMessage({ ac = 'key', key = 'DOWN' })
            end
            if IsControlJustReleased(0, 0xAD7FCC5B) or IsDisabledControlJustReleased(0, 0xAD7FCC5B) then
                moduleMessage({ ac = 'key', key = 'LEFT' })
            end
            if IsControlJustReleased(0, 0x65F9EC5B) or IsDisabledControlJustReleased(0, 0x65F9EC5B) then
                moduleMessage({ ac = 'key', key = 'RIGHT' })
            end

            if IsPauseMenuActive() and not paused then
                paused = true
                queue = {}
                for i = 1, #Menu.Opened do queue[#queue + 1] = Menu.Opened[i] end
                Menu.CloseAll()
            end
        elseif paused and not IsPauseMenuActive() then
            paused = false
            Citizen.Wait(250)
            local reopen = queue
            queue = {}
            for _, item in ipairs(reopen) do Menu.ReOpen(item) end
        end
    end
end)

-- Legacy event plus unified core API.
AddEventHandler('jrs_menu:getmenu', function(cb)
    if type(cb) == 'function' then cb(Menu) end
end)
JRSMenuAPI = Menu

AddEventHandler('onClientResourceStop', function(stopped)
    if stopped ~= resourceName then return end
    Menu.CloseAll()
    if JRSUI then JRSUI.Release(UI_OWNER) else TriggerEvent('jrs_hud:busy', resourceName, false) end
end)
end

-- Source section: client/map_discoveries_data.lua
do

JRSMapDiscoveryData = {
    {hashname = "MAP_ANIMAL_FISH_BASS_LARGE_MOUTH", hash = 0x485F8025},
    {hashname = "MAP_ANIMAL_FISH_BASS_LARGE_MOUTH_CROSS", hash = 0x46428A0E},
    {hashname = "MAP_ANIMAL_FISH_BASS_ROCK", hash = 0x1E27E01A},
    {hashname = "MAP_ANIMAL_FISH_BASS_ROCK_CROSS", hash = 0x2D109D7B},
    {hashname = "MAP_ANIMAL_FISH_BASS_SMALL_MOUTH", hash = 0xED66162F},
    {hashname = "MAP_ANIMAL_FISH_BASS_SMALL_MOUTH_CROSS", hash = 0x3DBD4681},
    {hashname = "MAP_ANIMAL_FISH_BLUEGILL", hash = 0xBBE7B206},
    {hashname = "MAP_ANIMAL_FISH_BLUEGILL_CROSS", hash = 0x50108630},
    {hashname = "MAP_ANIMAL_FISH_CATFISH_BULLHEAD", hash = 0x6ACB9287},
    {hashname = "MAP_ANIMAL_FISH_CATFISH_BULLHEAD_CROSS", hash = 0xD68748A9},
    {hashname = "MAP_ANIMAL_FISH_GAR_LONG_NOSE", hash = 0xAB12229D},
    {hashname = "MAP_ANIMAL_FISH_GAR_LONG_NOSE_CROSS", hash = 0xAD698EFE},
    {hashname = "MAP_ANIMAL_FISH_MUSKIE", hash = 0xE74533FE},
    {hashname = "MAP_ANIMAL_FISH_MUSKIE_CROSS", hash = 0xA6146018},
    {hashname = "MAP_ANIMAL_FISH_PERCH", hash = 0xA2FFCAA5},
    {hashname = "MAP_ANIMAL_FISH_PERCH_CROSS", hash = 0xF912DB43},
    {hashname = "MAP_ANIMAL_FISH_PICKERAL_CHAIN", hash = 0xA36676CE},
    {hashname = "MAP_ANIMAL_FISH_PICKERAL_CHAIN_CROSS", hash = 0x63A5E624},
    {hashname = "MAP_ANIMAL_FISH_PICKERAL_REDFIN", hash = 0x73837F9E},
    {hashname = "MAP_ANIMAL_FISH_PICKERAL_REDFIN_CROSS", hash = 0x3E141D12},
    {hashname = "MAP_ANIMAL_FISH_SALMON_SOCKEYE", hash = 0x0E08A5E7},
    {hashname = "MAP_ANIMAL_FISH_SALMON_SOCKEYE_CROSS", hash = 0xC140D1EB},
    {hashname = "MAP_ANIMAL_FISH_STURGEON_LAKE", hash = 0xE08647D0},
    {hashname = "MAP_ANIMAL_FISH_STURGEON_LAKE_CROSS", hash = 0x577127B6},
    {hashname = "MAP_ANIMAL_FISH_TROUT_STEELHEAD", hash = 0x6AE2A8FD},
    {hashname = "MAP_ANIMAL_FISH_TROUT_STEELHEAD_CROSS", hash = 0x4B6E0F5F},
    {hashname = "MAP_ANIMAL_LEGENDARY_BEAR", hash = 0xE9CC0C66},
    {hashname = "MAP_ANIMAL_LEGENDARY_BEAR_CROSS", hash = 0x00C7A35C},
    {hashname = "MAP_ANIMAL_LEGENDARY_BEAVER", hash = 0x5AD14E6A},
    {hashname = "MAP_ANIMAL_LEGENDARY_BEAVER_CROSS", hash = 0x13D9E0AB},
    {hashname = "MAP_ANIMAL_LEGENDARY_BIG_HORN", hash = 0x004B8F29},
    {hashname = "MAP_ANIMAL_LEGENDARY_BIG_HORN_CROSS", hash = 0x715F624E},
    {hashname = "MAP_ANIMAL_LEGENDARY_BOAR", hash = 0xA66426B4},
    {hashname = "MAP_ANIMAL_LEGENDARY_BOAR_CROSS", hash = 0x35EDB31C},
    {hashname = "MAP_ANIMAL_LEGENDARY_BUCK", hash = 0x05323D05},
    {hashname = "MAP_ANIMAL_LEGENDARY_BUCK_CROSS", hash = 0x53E36E45},
    {hashname = "MAP_ANIMAL_LEGENDARY_BUFFALO", hash = 0xF4BFDDA6},
    {hashname = "MAP_ANIMAL_LEGENDARY_BUFFALO_CROSS", hash = 0x02B1B0DC},
    {hashname = "MAP_ANIMAL_LEGENDARY_BULLGATOR", hash = 0xEB302281},
    {hashname = "MAP_ANIMAL_LEGENDARY_BULLGATOR_CROSS", hash = 0xF7A1D053},
    {hashname = "MAP_ANIMAL_LEGENDARY_COUGAR", hash = 0xB30E00E1},
    {hashname = "MAP_ANIMAL_LEGENDARY_COUGAR_CROSS", hash = 0x54591377},
    {hashname = "MAP_ANIMAL_LEGENDARY_COYOTE", hash = 0x2600729E},
    {hashname = "MAP_ANIMAL_LEGENDARY_COYOTE_CROSS", hash = 0x6AA92CF1},
    {hashname = "MAP_ANIMAL_LEGENDARY_ELK", hash = 0x57F0254E},
    {hashname = "MAP_ANIMAL_LEGENDARY_ELK_CROSS", hash = 0x88BE9FFF},
    {hashname = "MAP_ANIMAL_LEGENDARY_FOX", hash = 0x66C8EC47},
    {hashname = "MAP_ANIMAL_LEGENDARY_FOX_CROSS", hash = 0x0143DCC3},
    {hashname = "MAP_ANIMAL_LEGENDARY_MOOSE", hash = 0x3E9D73CF},
    {hashname = "MAP_ANIMAL_LEGENDARY_MOOSE_CROSS", hash = 0xC2D09989},
    {hashname = "MAP_ANIMAL_LEGENDARY_PANTHER", hash = 0x60C5A67B},
    {hashname = "MAP_ANIMAL_LEGENDARY_PANTHER_CROSS", hash = 0xC2D77645},
    {hashname = "MAP_ANIMAL_LEGENDARY_PRONGHORN", hash = 0x8B0A32FA},
    {hashname = "MAP_ANIMAL_LEGENDARY_PRONGHORN_CROSS", hash = 0xA4639C03},
    {hashname = "MAP_ANIMAL_LEGENDARY_WHITE_BUFFALO", hash = 0x9DFF8861},
    {hashname = "MAP_ANIMAL_LEGENDARY_WHITE_BUFFALO_CROSS", hash = 0xE4FB4652},
    {hashname = "MAP_ANIMAL_LEGENDARY_WOLF", hash = 0x5AF8040F},
    {hashname = "MAP_ANIMAL_LEGENDARY_WOLF_CROSS", hash = 0xE76A373E},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_01", hash = 0x16FF3E1B},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_02", hash = 0x054C9AB6},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_03", hash = 0x17DA3FB5},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_04", hash = 0x05939B28},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_05", hash = 0x3C468891},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_06", hash = 0x2AEA65D5},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_07", hash = 0x6094512C},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_08", hash = 0x4F5B2EBA},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_09", hash = 0x85121A27},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_10", hash = 0x17AF529F},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_11", hash = 0x4DE1BF0B},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_12", hash = 0x3C241B90},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_13", hash = 0x455DADFF},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_14", hash = 0x331E0980},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_15", hash = 0x596F5622},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_16", hash = 0x87B332A9},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_17", hash = 0x785893F4},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_18", hash = 0xAD97FE72},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_19", hash = 0x9064C40C},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_20", hash = 0x3A809981},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_21", hash = 0x90F34665},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_22", hash = 0x9F34E2E8},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_23", hash = 0x98DD5635},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_24", hash = 0xA71EF2B8},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_25", hash = 0x7D439F02},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_26", hash = 0x8BA23BBF},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_27", hash = 0xD9D75828},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_28", hash = 0xB02004BA},
    {hashname = "MAP_COLLECTABLE_DINO_BONES_29", hash = 0xBF2BA2D1},
    {hashname = "MAP_COLLECTABLE_ROCK_CARVING_00", hash = 0xD0E7E450},
    {hashname = "MAP_COLLECTABLE_ROCK_CARVING_01", hash = 0x9FB201E5},
    {hashname = "MAP_COLLECTABLE_ROCK_CARVING_02", hash = 0xFD84BD99},
    {hashname = "MAP_COLLECTABLE_ROCK_CARVING_03", hash = 0xCC3DDAFC},
    {hashname = "MAP_COLLECTABLE_ROCK_CARVING_04", hash = 0x19FB7686},
    {hashname = "MAP_COLLECTABLE_ROCK_CARVING_05", hash = 0xE8B193F3},
    {hashname = "MAP_COLLECTABLE_ROCK_CARVING_06", hash = 0x029747B2},
    {hashname = "MAP_COLLECTABLE_ROCK_CARVING_07", hash = 0x1055E32F},
    {hashname = "MAP_COLLECTABLE_ROCK_CARVING_08", hash = 0x2B821987},
    {hashname = "MAP_COLLECTABLE_ROCK_CARVING_09", hash = 0x30C32409},
    {hashname = "MAP_DISCOVERABLE_ABANDONED_CHURCH", hash = 0xF1655865},
    {hashname = "MAP_DISCOVERABLE_ABANDONED_OIL_WELL", hash = 0x5B31667B},
    {hashname = "MAP_DISCOVERABLE_ABANDONED_TRADING_POST", hash = 0x13688515},
    {hashname = "MAP_DISCOVERABLE_BARREL_RIDER", hash = 0xDB2BDD0B},
    {hashname = "MAP_DISCOVERABLE_BRAITHWAITES_SECRET", hash = 0x3F9D301D},
    {hashname = "MAP_DISCOVERABLE_BRUSH_FIRE", hash = 0x4D02F3A6},
    {hashname = "MAP_DISCOVERABLE_CIRCUS_WAGONS", hash = 0x995FFD7F},
    {hashname = "MAP_DISCOVERABLE_CIVIL_WAR_BATTLEFIELD", hash = 0xE504F0B8},
    {hashname = "MAP_DISCOVERABLE_CRASHED_AIRSHIP", hash = 0x2A7931D4},
    {hashname = "MAP_DISCOVERABLE_DEAD_TOWN", hash = 0xA9808D44},
    {hashname = "MAP_DISCOVERABLE_DEFACED_GRAVES", hash = 0x603D1C1E},
    {hashname = "MAP_DISCOVERABLE_DONKEY_LADY", hash = 0x5F56ECC9},
    {hashname = "MAP_DISCOVERABLE_FACE_IN_CLIFF", hash = 0xE5B9C597},
    {hashname = "MAP_DISCOVERABLE_FACE_TREES", hash = 0xA7A6075B},
    {hashname = "MAP_DISCOVERABLE_FLYING_MACHINE", hash = 0xA204EDEE},
    {hashname = "MAP_DISCOVERABLE_FOSSILISED_MAN", hash = 0xFC1AB7A1},
    {hashname = "MAP_DISCOVERABLE_FRANKENSTEIN_MONSTER", hash = 0xB5C7E647},
    {hashname = "MAP_DISCOVERABLE_FROZEN_SETTLER", hash = 0x777D88B9},
    {hashname = "MAP_DISCOVERABLE_GIANT_REMAINS", hash = 0x19315DAC},
    {hashname = "MAP_DISCOVERABLE_GRAYS_SECRET", hash = 0xFA4E1E28},
    {hashname = "MAP_DISCOVERABLE_HAND_IN_SWAMP", hash = 0xD610A7ED},
    {hashname = "MAP_DISCOVERABLE_HERMIT_WOMAN", hash = 0xBA0E29BA},
    {hashname = "MAP_DISCOVERABLE_HIDDEN_TUNNEL", hash = 0x5C96DFB6},
    {hashname = "MAP_DISCOVERABLE_INDIAN_BURIAL", hash = 0x7D06A955},
    {hashname = "MAP_DISCOVERABLE_JESUIT_MISSIONARY", hash = 0xF6772525},
    {hashname = "MAP_DISCOVERABLE_MAMMOTH", hash = 0xBB24D8DD},
    {hashname = "MAP_DISCOVERABLE_MEDITATING_MONK", hash = 0x3A60E516},
    {hashname = "MAP_DISCOVERABLE_METEOR_HOUSE", hash = 0xD50B2893},
    {hashname = "MAP_DISCOVERABLE_METEORITE", hash = 0x12EF0EEB},
    {hashname = "MAP_DISCOVERABLE_OBELISK", hash = 0x1B9D3C44},
    {hashname = "MAP_DISCOVERABLE_OLD_WORLD_SCRIPT", hash = 0x71DB2E90},
    {hashname = "MAP_DISCOVERABLE_ONE_ROOM_CHURCH", hash = 0x2B999B1E},
    {hashname = "MAP_DISCOVERABLE_PAINTING_IN_CABIN", hash = 0x072A1BCC},
    {hashname = "MAP_DISCOVERABLE_PHONOGRAPH", hash = 0x9A5AB82C},
    {hashname = "MAP_DISCOVERABLE_REGISTER_ROCK", hash = 0x10259802},
    {hashname = "MAP_DISCOVERABLE_SERPENT_MOUND", hash = 0x3554A3BD},
    {hashname = "MAP_DISCOVERABLE_SPERM_WHALE", hash = 0x8203E514},
    {hashname = "MAP_DISCOVERABLE_STONEHENGE", hash = 0xF876F70F},
    {hashname = "MAP_DISCOVERABLE_STRANGE_STATUES", hash = 0xCC5350AB},
    {hashname = "MAP_DISCOVERABLE_STRANGE_STATUES_PAINTING", hash = 0xDB48AE86},
    {hashname = "MAP_DISCOVERABLE_TRADING_POST", hash = 0xD0C688A7},
    {hashname = "MAP_DISCOVERABLE_TRAIL_TREES", hash = 0x1D6DA251},
    {hashname = "MAP_DISCOVERABLE_TRAIL_TREES2", hash = 0x52309BD3},
    {hashname = "MAP_DISCOVERABLE_TRAIL_TREES3", hash = 0xB47A6065},
    {hashname = "MAP_DISCOVERABLE_TRAIL_TREES4", hash = 0x6DB152D4},
    {hashname = "MAP_DISCOVERABLE_UTE_WICKIUP", hash = 0xD00D85C7},
    {hashname = "MAP_DISCOVERABLE_UTOPIAN_COLONY_BUILDING", hash = 0x6829C4C1},
    {hashname = "MAP_DISCOVERABLE_WARPED_TREE", hash = 0x171C11FE},
    {hashname = "MAP_DISCOVERABLE_WHALE_BONE", hash = 0x8EF3580E},
    {hashname = "MAP_DISCOVERABLETEXT_ABANDONED_MISSION", hash = 0x3B33BE0E},
    {hashname = "MAP_DISCOVERABLETEXT_ABANDONED_OIL_WELL", hash = 0xB7B4E571},
    {hashname = "MAP_DISCOVERABLETEXT_ABANDONED_TRADING_POST", hash = 0x509E15D8},
    {hashname = "MAP_DISCOVERABLETEXT_BURNED_SETTLEMENT", hash = 0x787C6E45},
    {hashname = "MAP_DISCOVERABLETEXT_CIVIL_WAR_FORT", hash = 0x1B6E4073},
    {hashname = "MAP_DISCOVERABLETEXT_DEAD_TOWN", hash = 0x881DB0BB},
    {hashname = "MAP_DISCOVERABLETEXT_DESERTED_FARM", hash = 0x20293A86},
    {hashname = "MAP_DISCOVERABLETEXT_FIRE_LOOKOUT_TOWER", hash = 0xB4BB130E},
    {hashname = "MAP_DISCOVERABLETEXT_FLATTENED_CABIN", hash = 0x5E5263F5},
    {hashname = "MAP_DISCOVERABLETEXT_METEOR_HOUSE", hash = 0x473D4A40},
    {hashname = "MAP_DISCOVERABLETEXT_OLD_DIRTY_CABIN", hash = 0x7A920442},
    {hashname = "MAP_DISCOVERABLETEXT_ROADSIDE_BROTHEL", hash = 0x897496A7},
    {hashname = "MAP_DISCOVERABLETEXT_TRADING_POST", hash = 0xC7D374B6},
    {hashname = "MAP_DISCOVERABLETEXT_UTOPIAN_COLONY_BUILDING", hash = 0x03F183CB},
    {hashname = "MAP_DISCOVERABLETEXT_WITCHES_CAULDRON", hash = 0x171E6A56},
    {hashname = "MAP_EVENTAREA_APPLESEED_TIMBER_COMPANY", hash = 0xE26BEA66},
    {hashname = "MAP_EVENTAREA_CASTORS_POND", hash = 0xF1CE93E5},
    {hashname = "MAP_EVENTAREA_FORT_RIGGS", hash = 0xD45A6281},
    {hashname = "MAP_FLOW_ADLER", hash = 0x97757211},
    {hashname = "MAP_HIDEOUT_BEAVER_HOLLOW", hash = 0xAE6BA8E7},
    {hashname = "MAP_HIDEOUT_CLEMENS_POINT", hash = 0x2D423719},
    {hashname = "MAP_HIDEOUT_COLTER", hash = 0x6CDE3DAF},
    {hashname = "MAP_HIDEOUT_GAPTOOTH_BREACH", hash = 0x6705FDBA},
    {hashname = "MAP_HIDEOUT_HANGING_DOG_RANCH", hash = 0xFF45990C},
    {hashname = "MAP_HIDEOUT_HORSESHOE_OVERLOOK", hash = 0xE64802DB},
    {hashname = "MAP_HIDEOUT_PIKES_BASIN", hash = 0x57DD14DD},
    {hashname = "MAP_HIDEOUT_SHADY_BELLE", hash = 0xEAE6DE26},
    {hashname = "MAP_HIDEOUT_SIX_POINT_CABIN", hash = 0xC946F51F},
    {hashname = "MAP_HIDEOUT_SOLOMONS_FOLLY", hash = 0x75FA55E4},
    {hashname = "MAP_HOMESTEAD_ABERDEEN_PIG_FARM", hash = 0x57C07D75},
    {hashname = "MAP_HOMESTEAD_ADLER_RANCH", hash = 0x1B8F43D5},
    {hashname = "MAP_HOMESTEAD_CARMODY_DELL", hash = 0x928BD0A6},
    {hashname = "MAP_HOMESTEAD_CATFISH_JACKSONS", hash = 0xBB70AB0C},
    {hashname = "MAP_HOMESTEAD_CHEZ_PORTER", hash = 0x99026716},
    {hashname = "MAP_HOMESTEAD_LARNED_SOD", hash = 0xBE53B5EA},
    {hashname = "MAP_HOMESTEAD_LONNIES_SHACK", hash = 0x7FC06901},
    {hashname = "MAP_HOMESTEAD_MACLEANS_HOUSE", hash = 0x07377458},
    {hashname = "MAP_HOMESTEAD_PAINTED_SKY", hash = 0x83A1901E},
    {hashname = "MAP_HOMESTEAD_RIDGEWOOD_FARM", hash = 0xB0911204},
    {hashname = "MAP_HOMESTEAD_VAN_HORN_MANSION", hash = 0x05159111},
    {hashname = "MAP_HOMESTEAD_WATSONS_CABIN", hash = 0x93EBBD48},
    {hashname = "MAP_HOMESTEAD_WILLARDS_REST", hash = 0x1B53D5AF},
    {hashname = "MAP_LANDMARK_BERYLS_DREAM", hash = 0xD78C3794},
    {hashname = "MAP_LANDMARK_BLACK_BALSAM_RISE", hash = 0x5F7F0A20},
    {hashname = "MAP_LANDMARK_BLACK_BONE_FOREST", hash = 0xD8D91879},
    {hashname = "MAP_LANDMARK_BRITTLEBRUSH_TRAWL", hash = 0x676CED93},
    {hashname = "MAP_LANDMARK_BROKEN_TREE", hash = 0x7B8FD2DE},
    {hashname = "MAP_LANDMARK_CANEBREAK_MANOR", hash = 0x8C45F4C4},
    {hashname = "MAP_LANDMARK_CHADWICK_FARM", hash = 0x0CD7F90B},
    {hashname = "MAP_LANDMARK_CLINGMAN", hash = 0x2083A447},
    {hashname = "MAP_LANDMARK_COCHINAY", hash = 0x30E25721},
    {hashname = "MAP_LANDMARK_COMPSONS_STEAD", hash = 0x7AFDDB12},
    {hashname = "MAP_LANDMARK_COPPERHEAD_LANDING", hash = 0x3BF773E5},
    {hashname = "MAP_LANDMARK_CUEVO_SECO", hash = 0x198C1F5D},
    {hashname = "MAP_LANDMARK_DOVERHILL", hash = 0xF66544F1},
    {hashname = "MAP_LANDMARK_DOWNES_RANCH", hash = 0xB3E80E34},
    {hashname = "MAP_LANDMARK_FACE_ROCK", hash = 0x1FBBCC86},
    {hashname = "MAP_LANDMARK_FIRWOOD_RISE", hash = 0xAFAAD433},
    {hashname = "MAP_LANDMARK_FISHING_SPOT", hash = 0x5BECD08B},
    {hashname = "MAP_LANDMARK_GREENHOLLOW", hash = 0x67B8155B},
    {hashname = "MAP_LANDMARK_GUTHRIE_FARM", hash = 0x2DE66947},
    {hashname = "MAP_LANDMARK_HAGEN_ORCHARDS", hash = 0xF1DC82B3},
    {hashname = "MAP_LANDMARK_HILL_HAVEN_RANCH", hash = 0x6FEC9721},
    {hashname = "MAP_LANDMARK_HOUSEBOAT", hash = 0x6D846701},
    {hashname = "MAP_LANDMARK_LAKE_DON_JULIO_HOUSE", hash = 0x5F94B042},
    {hashname = "MAP_LANDMARK_LONE_MULE_STEAD", hash = 0xA92C09E3},
    {hashname = "MAP_LANDMARK_LUCKYS_CABIN", hash = 0xAFD87BA6},
    {hashname = "MAP_LANDMARK_MACOMBS_END", hash = 0x4119E9BB},
    {hashname = "MAP_LANDMARK_MERKINS_WALLER", hash = 0x6E996E4F},
    {hashname = "MAP_LANDMARK_MICAHS_HIDEOUT", hash = 0xCBCDF011},
    {hashname = "MAP_LANDMARK_MILLESANI_CLAIM", hash = 0xFA930D68},
    {hashname = "MAP_LANDMARK_MOSSY_FLATS", hash = 0x6FD44CD4},
    {hashname = "MAP_LANDMARK_NEKOTI_ROCK", hash = 0xCBBD6962},
    {hashname = "MAP_LANDMARK_ODDFELLOWS_REST", hash = 0xBD6FED91},
    {hashname = "MAP_LANDMARK_OLD_GREENBANK_MILL", hash = 0x18C997FD},
    {hashname = "MAP_LANDMARK_OLD_TOMS_BLIND", hash = 0xAC097246},
    {hashname = "MAP_LANDMARK_PLEASANCE_HOUSE", hash = 0x98DBDE30},
    {hashname = "MAP_LANDMARK_PRINZ_CO", hash = 0x51F4C3A5},
    {hashname = "MAP_LANDMARK_RADLEYS_HOUSE", hash = 0xACF7139F},
    {hashname = "MAP_LANDMARK_RADLEYS_PASTURE", hash = 0x9F3F7017},
    {hashname = "MAP_LANDMARK_RATTLESNAKE_HOLLOW", hash = 0xACDF1DB8},
    {hashname = "MAP_LANDMARK_REPENTANCE", hash = 0xEC94DD00},
    {hashname = "MAP_LANDMARK_RILEYS_CHARGE", hash = 0x9448220B},
    {hashname = "MAP_LANDMARK_RIO_DEL_LOBO_HOUSE", hash = 0xD0C264E2},
    {hashname = "MAP_LANDMARK_SCRATCHING_POST", hash = 0x83758BA7},
    {hashname = "MAP_LANDMARK_SILENT_STEAD", hash = 0x04EB4559},
    {hashname = "MAP_LANDMARK_SILTWATER_STRAND", hash = 0xAF3DD76F},
    {hashname = "MAP_LANDMARK_STILLWATER_CABIN", hash = 0xA178C3E3},
    {hashname = "MAP_LANDMARK_STILT_SHACK", hash = 0x0D3F8184},
    {hashname = "MAP_LANDMARK_TANNERS_REACH", hash = 0x5D0B1517},
    {hashname = "MAP_LANDMARK_TAXIDERMIST_HOUSE", hash = 0x41DC952D},
    {hashname = "MAP_LANDMARK_THE_HANGING_ROCK", hash = 0x5A586C33},
    {hashname = "MAP_LANDMARK_THE_LOFT", hash = 0x35472658},
    {hashname = "MAP_LANDMARK_VALLEY_VIEW", hash = 0x0E09057F},
    {hashname = "MAP_LANDMARK_VENTERS_PLACE", hash = 0xBA14CD12},
    {hashname = "MAP_LANDMARK_VETERANS_HOMESTEAD", hash = 0x13792FFC},
    {hashname = "MAP_LANDMARK_WALLACE_OVERLOOK", hash = 0xB0419062},
    {hashname = "MAP_SETTLEMENT_BEECHERS_HOPE", hash = 0xE1C6A5DB},
    {hashname = "MAP_SETTLEMENT_BUTCHER_CREEK", hash = 0x08C6F412},
    {hashname = "MAP_SETTLEMENT_COOTS_CHAPEL", hash = 0x37693142},
    {hashname = "MAP_SETTLEMENT_CORNWALL_KEROSENE_TAR", hash = 0x26A0CF6D},
    {hashname = "MAP_SETTLEMENT_EWING_BASIN", hash = 0x26F83116},
    {hashname = "MAP_SHACK_29", hash = 0x78DC14B5},
    {hashname = "MAP_SHACK_ANGRY_ISOLATIONIST", hash = 0x60DBA813},
    {hashname = "MAP_SHACK_AURORA_BASIN", hash = 0xAAB6750F},
    {hashname = "MAP_SHACK_BEAR_CLAW", hash = 0x21889801},
    {hashname = "MAP_SHACK_CIVIL_WAR_BRIDE", hash = 0xD4A52C6C},
    {hashname = "MAP_SHACK_CRAWDAD_WILLIES", hash = 0x6CA6E215},
    {hashname = "MAP_SHACK_DEAD_RIVALS", hash = 0x1FBD5AB4},
    {hashname = "MAP_SHACK_FROZEN_EXPLORERS", hash = 0x66320756},
    {hashname = "MAP_SHACK_GRANGERS_HOGGERY", hash = 0x26FA9C2A},
    {hashname = "MAP_SHACK_GRIZZLIES3", hash = 0x822F6016},
    {hashname = "MAP_SHACK_GUN_FIGHT", hash = 0x600085B8},
    {hashname = "MAP_SHACK_HAPPY_FAMILY", hash = 0xB5895AB8},
    {hashname = "MAP_SHACK_HUNGRY_BEAR", hash = 0xE1B76631},
    {hashname = "MAP_SHACK_IDENTICAL_TWINS_01", hash = 0xE595309D},
    {hashname = "MAP_SHACK_IDENTICAL_TWINS_02", hash = 0xD7499406},
    {hashname = "MAP_SHACK_LOONEY_CULT", hash = 0x8DBAE1F5},
    {hashname = "MAP_SHACK_LOVE_TRIANGLE", hash = 0xD28165F0},
    {hashname = "MAP_SHACK_MISSING_HUSBAND", hash = 0x4289842C},
    {hashname = "MAP_SHACK_MISSING_MOUNTAIN_MAN", hash = 0x16A4319D},
    {hashname = "MAP_SHACK_POISON_LEAK", hash = 0xF7F70DC5},
    {hashname = "MAP_SHACK_RARE_FISH_SHACK", hash = 0x4B942C78},
    {hashname = "MAP_SHACK_SERIAL_KILLER", hash = 0x1081045C},
    {hashname = "MAP_SHACK_SLAVE_PEN", hash = 0x50B8BD68},
    {hashname = "MAP_SHACK_STARVING_CHILDREN", hash = 0x029A8785},
    {hashname = "MAP_SHACK_TRAPPERS_CABIN", hash = 0x7F306477},
    {hashname = "MAP_SHACK_UNDERGROUND_RAILROAD", hash = 0x6F8A57E9},
    {hashname = "MAP_SPECIAL_EVENTAREA_CENTRAL_UNION_RAILROAD_1", hash = 0x3D49727B},
    {hashname = "MAP_SPECIAL_EVENTAREA_CENTRAL_UNION_RAILROAD_2", hash = 0x2B864EF5},
    {hashname = "MAP_SPECIAL_EVENTAREA_CENTRAL_UNION_RAILROAD_3", hash = 0xDC5BB0B1},
    {hashname = "MAP_SPECIAL_LANDMARK_EVELYN_MILLER_CAMP", hash = 0xC6C11030},
    {hashname = "MAP_SPECIAL_SETTLEMENT_PRONGHORN_RANCH", hash = 0x0D364984},
    {hashname = "MAP_SPECIAL_SETTLEMENT_THE_GRAND_KORRIGAN_DOCKED", hash = 0xEE4EF497},
    {hashname = "MAP_SPECIAL_SETTLEMENT_THE_GRAND_KORRIGAN_SEA", hash = 0x73EB4DA2},
    {hashname = "MAP_SPECIAL_SHACK_BEECHERS_B", hash = 0x0C40BBA1},
    {hashname = "MAP_SPECIAL_SHACK_BEECHERS_C", hash = 0xFDFE1F1C},
    {hashname = "MAP_SPECIAL_SHACK_SHEPHERDS_RISE", hash = 0xA77DC51C}
}
end

-- Source section: client/map_discoveries.lua
do
-- jrs_core integrated map discoveries feature.

local discoveriesApplied = false

local function getMapDiscoveriesConfig()
    if type(Config) ~= "table" or type(Config.MapDiscoveries) ~= "table" then
        return nil
    end

    return Config.MapDiscoveries
end

local function debugPrint(message)
    local settings = getMapDiscoveriesConfig()
    if settings and settings.debug then
        print(("[jrs_core:map_discoveries] %s"):format(message))
    end
end

local function toggleAllMapDiscoveries(enable)
    if type(JRSMapDiscoveryData) ~= "table" then
        print("[jrs_core:map_discoveries] Discovery data is missing; feature was not applied.")
        return false
    end

    for _, discovery in ipairs(JRSMapDiscoveryData) do
        if enable then
            MapDiscoverRegion(discovery.hash)
        else
            MapDiscoverySetEnabled(discovery.hash, false)
        end
    end

    discoveriesApplied = enable == true
    debugPrint(("%d map discoveries %s."):format(
        #JRSMapDiscoveryData,
        enable and "enabled" or "disabled"
    ))

    return true
end

Citizen.CreateThread(function()
    local settings = getMapDiscoveriesConfig()
    if not settings or settings.enabled ~= true then
        debugPrint("Feature is disabled in config/config.lua.")
        return
    end

    toggleAllMapDiscoveries(true)
end)

AddEventHandler("onResourceStop", function(resourceName)
    if resourceName ~= GetCurrentResourceName() then
        return
    end

    local settings = getMapDiscoveriesConfig()
    if discoveriesApplied and settings and settings.disableOnResourceStop ~= false then
        toggleAllMapDiscoveries(false)
    end
end)
end

-- Source section: client/minimap.lua
do
-- jrs_core - native RedM minimap mode controller

local INPUT_SELECT_RADAR_MODE = 0x0F39B3D4
local INPUT_REGULAR_RADAR     = 0x51AA7A35
local INPUT_EXPAND_RADAR      = 0xCF0B11DE
local INPUT_DISABLE_RADAR     = 0x70CBD78D

local NATIVE_SET_CONTROL_VALUE_NEXT_FRAME = 0xE8A25867FBA3B05E
local NATIVE_DISPLAY_RADAR                 = 0x1B3DA717B9AFF828
local NATIVE_DISABLE_CONTROL_ACTION         = 0xFE99B66D079CF6BC

local MODE_CONTROLS = {
    small = INPUT_REGULAR_RADAR,
    medium = INPUT_EXPAND_RADAR,
    hidden = INPUT_DISABLE_RADAR,
}

local applyingMode = false
local lastAppliedMode = nil
local applyGeneration = 0
local isRadarSuppressed = false

local function debugPrint(message)
    if Config.MiniMap and Config.MiniMap.debug then
        print(("^3[jrs_core:minimap]^7 %s"):format(message))
    end
end

local function getSettings()
    local settings = Config.MiniMap
    if type(settings) ~= "table" then
        return nil
    end
    return settings
end

local function normalizeMode(mode)
    mode = string.lower(tostring(mode or "small"))
    if MODE_CONTROLS[mode] then
        return mode
    end

    debugPrint(("Invalid mode '%s'; falling back to 'small'."):format(mode))
    return "small"
end

local function displayRadar(toggle)
    Citizen.InvokeNative(NATIVE_DISPLAY_RADAR, toggle == true)
end

local function pressControl(action, frames)
    frames = tonumber(frames) or 4
    if frames < 1 then frames = 1 end

    for _ = 1, frames do
        Citizen.InvokeNative(NATIVE_SET_CONTROL_VALUE_NEXT_FRAME, 0, action, 1.0)
        Wait(0)
    end
end

local function applyMiniMapMode(mode, force)
    if isRadarSuppressed then
        displayRadar(false)
        return false
    end

    local settings = getSettings()
    if not settings or settings.enabled ~= true then
        return false
    end

    mode = normalizeMode(mode or settings.mode)
    if not force and lastAppliedMode == mode then
        return true
    end

    applyingMode = true

    -- DISPLAY_RADAR is kept separate so the hidden option remains reliable
    -- even if another script previously changed radar visibility.
    if mode == "hidden" then
        displayRadar(true)
        Wait(0)
        pressControl(INPUT_SELECT_RADAR_MODE, 3)
        Wait(50)
        pressControl(INPUT_DISABLE_RADAR, 4)
        Wait(0)
        displayRadar(false)
    else
        displayRadar(true)
        Wait(0)
        pressControl(INPUT_SELECT_RADAR_MODE, 3)
        Wait(50)
        pressControl(MODE_CONTROLS[mode], 4)
    end

    lastAppliedMode = mode
    applyingMode = false
    debugPrint(("Applied mode: %s"):format(mode))
    return true
end

local function scheduleApply(delay)
    local settings = getSettings()
    if not settings or settings.enabled ~= true then
        return
    end

    applyGeneration = applyGeneration + 1
    local generation = applyGeneration

    CreateThread(function()
        Wait(math.max(0, tonumber(delay) or tonumber(settings.applyDelay) or 1500))
        if generation ~= applyGeneration then return end
        if isRadarSuppressed then return end
        applyMiniMapMode(settings.mode, true)
    end)
end

-- Apply on core/resource start for reconnects and resource restarts.
AddEventHandler('onClientResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    scheduleApply(tonumber((Config.MiniMap or {}).applyDelay) or 1500)
end)

-- Re-apply after the character is actually ready/spawned.
RegisterNetEvent('jrs_core:client:characterReady', function()
    scheduleApply()
end)

RegisterNetEvent('jrs:isPlayerReady', function()
    scheduleApply()
end)

RegisterNetEvent('jrs:isPlayerready', function()
    scheduleApply()
end)

-- If requested, block only the radar-mode selector itself. We intentionally
-- do not disable the individual C/X/Z/V actions globally because they may be
-- used by normal gameplay outside the radar selector context.
CreateThread(function()
    while true do
        local settings = getSettings()
        if settings and settings.enabled == true and settings.lockMode == true and not applyingMode then
            Citizen.InvokeNative(NATIVE_DISABLE_CONTROL_ACTION, 0, INPUT_SELECT_RADAR_MODE, false)
            Wait(0)
        else
            Wait(500)
        end
    end
end)

local function setRadarSuppressed(state)
    local suppressed = state == true
    if isRadarSuppressed == suppressed then return end
    isRadarSuppressed = suppressed

    if isRadarSuppressed then
        displayRadar(false)
        debugPrint("Radar suppressed due to active UI / HUD gate")
    else
        debugPrint("Radar restored after UI closed")
        displayRadar(true)
        local settings = getSettings()
        if settings and settings.enabled == true then
            if normalizeMode(settings.mode) ~= "hidden" then
                if lastAppliedMode ~= normalizeMode(settings.mode) then
                    applyMiniMapMode(settings.mode, false)
                end
            else
                displayRadar(false)
            end
        end
    end
end

RegisterNetEvent('jrs_hud:gateChanged')
AddEventHandler('jrs_hud:gateChanged', function(blocked)
    setRadarSuppressed(blocked == true)
end)

AddStateBagChangeHandler('jrsHudBlocked', nil, function(bagName, key, value)
    if bagName == ('player:%s'):format(GetPlayerServerId(PlayerId())) then
        setRadarSuppressed(value == true)
    end
end)

AddStateBagChangeHandler('uiOpen', nil, function(bagName, key, value)
    if bagName == ('player:%s'):format(GetPlayerServerId(PlayerId())) then
        setRadarSuppressed(value == true)
    end
end)

local function isMountedOrInVehicle()
    local ped = PlayerPedId()
    if not ped or ped == 0 or not DoesEntityExist(ped) then return false end
    if IsPedOnMount(ped) then return true end
    if IsPedInAnyVehicle(ped, false) then return true end
    return false
end

-- Hidden mode is enforced at a low frequency so another resource cannot
-- permanently re-enable the radar, without running a heavy per-frame loop.
-- Also ensures radar remains hidden while any UI is open, but automatically
-- stays active whenever the player is riding a horse or inside a vehicle/wagon.
CreateThread(function()
    local wasMounted = false
    while true do
        local settings = getSettings()
        local allowVehicleRadar = settings and (settings.showOnMountOrVehicle ~= false)
        local mounted = allowVehicleRadar and isMountedOrInVehicle()

        if isRadarSuppressed then
            displayRadar(false)
            Wait(100)
        elseif mounted then
            if not wasMounted or lastAppliedMode == "hidden" then
                wasMounted = true
                displayRadar(true)
                local vMode = (settings and settings.vehicleMode) or "small"
                applyMiniMapMode(vMode, true)
            else
                displayRadar(true)
            end
            Wait(400)
        else
            if wasMounted then
                wasMounted = false
                local targetMode = (settings and settings.mode) or "hidden"
                if normalizeMode(targetMode) == "hidden" then
                    applyMiniMapMode("hidden", true)
                else
                    applyMiniMapMode(targetMode, true)
                end
            elseif (settings and settings.enabled == true and normalizeMode(settings.mode) == "hidden") then
                displayRadar(false)
                Wait(500)
            else
                Wait(1000)
            end
        end
    end
end)

AddEventHandler('onClientResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end

    local settings = getSettings()
    if settings and settings.restoreOnResourceStop == true then
        displayRadar(true)
    end
end)

-- Other jrs_core resources can request a mode at runtime without editing this file.
exports('SetMiniMapMode', function(mode)
    local settings = getSettings()
    if not settings then return false end

    settings.mode = normalizeMode(mode)
    return applyMiniMapMode(settings.mode, true)
end)

exports('GetMiniMapMode', function()
    return lastAppliedMode or normalizeMode((Config.MiniMap or {}).mode)
end)

exports('SetRadarSuppressed', setRadarSuppressed)
exports('IsRadarSuppressed', function()
    return isRadarSuppressed == true
end)
end

-- Source section: client/client.lua
do
AddEventHandler('onClientResourceStart', function (resourceName)
    -- Network pings only for our own start: every resource start used to fire
    -- them (20/s during a join, seen in the server netmeter).
    if resourceName == GetCurrentResourceName() then
        TriggerServerEvent("jrs:selectcharacter")
        TriggerServerEvent("jrs_core:checkPlayersOnline")
    end
    Citizen.InvokeNative(0x4B8F743A4A6D2FF8, true)
end)

local CutCoordsx = 0.0
local CutCoordsy = 0.0
local CutCoordsz = 0.0

RegisterNetEvent("jrs:isPlayerReady")
AddEventHandler("jrs:isPlayerReady", function()

    Citizen.CreateThread(function()
        while true do
            local timer = Config.CoordsSaveTimerOnesync
            if Config.Onesync ~= true then
                timer = Config.CoordsSaveTimerLegacy
            end 
	        TriggerServerEvent("jrs_core:checkPlayersOnline")
            Citizen.Wait(timer)
            local GetCoords = GetEntityCoords(PlayerPedId())
            local GetHeading = GetEntityHeading(PlayerPedId())
            local skipSave = false
            for _, zone in ipairs(Config.CoordsSaveSkipZones) do
                if GetDistanceBetweenCoords(GetCoords.x, GetCoords.y, GetCoords.z, zone.x, zone.y, zone.z) <= zone.radius then
                    skipSave = true
                    break
                end
            end
            
            if not skipSave then
                if GetDistanceBetweenCoords(GetCoords.x, GetCoords.y, GetCoords.z, CutCoordsx, CutCoordsy, CutCoordsz, false) > Config.CoordsSaveDistance then
                    CutCoordsx = tonumber(string.format("%.2f", GetCoords.x))
                    CutCoordsy = tonumber(string.format("%.2f", GetCoords.y))
                    CutCoordsz = tonumber(string.format("%.2f", GetCoords.z))
                    local CutHeading = tonumber(string.format("%.2f", GetHeading))
                    local coords_save = {x=CutCoordsx, y=CutCoordsy, z=CutCoordsz, heading=CutHeading}
                    TriggerServerEvent("jrsCore:save_coords", coords_save)
                end
            end
        end
    end)
end)

RegisterNetEvent('jrs_core:refreshPlayerVisibility')
AddEventHandler('jrs_core:refreshPlayerVisibility', function(serverId)
    local playerId = GetPlayerFromServerId(serverId)
    if playerId < 0 or playerId == PlayerId() then return end
    local ped = GetPlayerPed(playerId)
    if ped ~= 0 then
        NetworkConcealPlayer(playerId, true)
        Citizen.Wait(50)
        NetworkConcealPlayer(playerId, false)
    end
end)

local cachedMaxPlayers = Config.MaxPlayers or 48

RegisterNetEvent("jrs_core:sendBack")
AddEventHandler("jrs_core:sendBack", function(countchar, maxPlayersReceived)
    if maxPlayersReceived and tonumber(maxPlayersReceived) and tonumber(maxPlayersReceived) > 0 then
        cachedMaxPlayers = tonumber(maxPlayersReceived)
    end

    if Config.DiscordRichPresence == false then return end -- handled by the jrs_rich resource

    if Config.DiscordID and Config.DiscordID ~= "" then
        SetDiscordAppId(tostring(Config.DiscordID))
    end
    if Config.DiscordBigLogo then
        SetDiscordRichPresenceAsset(Config.DiscordBigLogo)
    end
    if Config.DiscordPText then
        SetDiscordRichPresenceAssetText(Config.DiscordPText)
    end
    if Config.DiscordSmallLogo then
        SetDiscordRichPresenceAssetSmall(Config.DiscordSmallLogo)
    end
    if Config.DiscordSText then
        SetDiscordRichPresenceAssetSmallText(Config.DiscordSText)
    end

    if Config.DiscordButtons and type(Config.DiscordButtons) == "table" then
        for k, v in ipairs(Config.DiscordButtons) do
            if k <= 2 and v.text and v.url then
                SetDiscordRichPresenceAction(k - 1, v.text, v.url)
            end
        end
    elseif Config.DiscordButton and Config.DiscordButton ~= "" then
        SetDiscordRichPresenceAction(0, "Discord", Config.DiscordButton)
    end

    local maxPlayers = cachedMaxPlayers or Config.MaxPlayers or 48
    if Config.DiscordShowNameAndId then
        local pId = GetPlayerServerId(PlayerId())
        local pName = GetPlayerName(PlayerId())
        SetRichPresence(string.format("%s/%s - ID: %s | %s", countchar, maxPlayers, pId, pName))
    else
        SetRichPresence(string.format("%s/%s", countchar, maxPlayers))
    end
end)

RegisterNetEvent("jrs:endcallback", function(callbackName, ticket, ...)
	local fn = getCallbackResolution(callbackName, ticket)
	if fn then
		fn(...)
	end
end)

RegisterNetEvent("jrs_core:ExecuteServerCallBack")
AddEventHandler("jrs_core:ExecuteServerCallBack", function(callbackName, cb, ...)
    local ticket = generateTicket()
	addCallbackResolution(callbackName, ticket, function(...)
		cb(...)
		removeCallbackResolution(callbackName, ticket)
	end)

	TriggerServerEvent("jrs:triggercallback", callbackName, ticket, ...)
end)


local Keys = {
	["ESC"] = 322
}

local hud = false

local function updatePvpHud()
    local gameplay = Config.Gameplay or {}
    local pvpHud = gameplay.PVPHud or {}
    if Config.Hud and Config.Hud.pvp == false then return end
    if pvpHud.Enabled == false then return end
    local enabled = gameplay.PVP ~= false
    local ok, pvp = pcall(function() return exports['jrs_core']:IsPvpEnabled() end)
    if ok and type(pvp) == 'boolean' then enabled = pvp end
    SendNUIMessage({ action = "setPvpState", enabled = enabled })
end

local function applyHudVisibilityConfig()
    for key, visible in pairs(Config.Hud) do
        if key ~= "enabled" then
            SendNUIMessage({action = "toggleVisibility", key = key, visible = visible})
            if Config.HudDebug then
                print("^2[jrs_core:HUD] toggleVisibility: "..key.." = "..tostring(visible))
            end
        end
    end
    updatePvpHud()
end

local commandSuggestionsReady = false

local function requestCommandSuggestions()
    CreateThread(function()
        local retryDelays = { 0, 1500, 3500, 5000 }

        for _, delay in ipairs(retryDelays) do
            Wait(delay)
            if not commandSuggestionsReady then return end
            TriggerServerEvent('jrs_core:requestCommandSuggestions')
        end
    end)
end

-- Re-send staff suggestions after either supported chat resource restarts.
AddEventHandler('onClientResourceStart', function(resourceName)
    local normalizedName = string.lower(tostring(resourceName))
    local coreResourceName = string.lower(GetCurrentResourceName())

    if normalizedName == coreResourceName then
        CreateThread(function()
            Wait(3000)
            TriggerServerEvent('jrs_core:requestCommandSuggestions')
        end)
        return
    end

    if normalizedName ~= 'chat' and normalizedName ~= 'jrs-chat' then return end

    CreateThread(function()
        Wait(1500)
        if commandSuggestionsReady then
            TriggerServerEvent('jrs_core:requestCommandSuggestions')
        end
    end)
end)

RegisterNetEvent('jrs:isPlayerready')
AddEventHandler('jrs:isPlayerready', function()
    commandSuggestionsReady = true
    requestCommandSuggestions()
   if Config.HudDebug then print("^2[jrs_core:HUD] jrs:isPlayerready received") end
   applyHudVisibilityConfig()
end)

RegisterNetEvent('jrs_core:client:characterReady', function()
    hud = true
    applyHudVisibilityConfig()
end)

RegisterNetEvent('jrs_core:client:characterUnloaded', function()
    hud = false
end)

RegisterNetEvent('jrs:isPlayerready')
AddEventHandler('jrs:isPlayerready', function()
    Wait(3000)
    -- CONFLICT FIX CA-06: do not force the ped visible while the character gate (spawn book /
    -- fade finalizer) is still active; wait (bounded 30 s) for it to release.
    do
        local gateWaitUntil = GetGameTimer() + 30000
        while LocalPlayer and LocalPlayer.state and LocalPlayer.state.jrsCharacterGate == true
            and GetGameTimer() < gateWaitUntil do
            Wait(250)
        end
        if LocalPlayer and LocalPlayer.state and LocalPlayer.state.jrsCharacterGate == true then return end
    end
    local ped = PlayerPedId()
    NetworkSetEntityInvisibleToNetwork(ped, false)
    SetEntityVisible(ped, true, false)
    NetworkConcealPlayer(PlayerId(), false)
end)

CreateThread(function()
	while true do
        Wait(250)
        local menuOpen = IsPauseMenuActive()
        local dead = IsEntityDead(PlayerPedId())
        local characterReady = LocalPlayer
            and LocalPlayer.state
            and (LocalPlayer.state.CharacterReady == true or LocalPlayer.state.jrsCharacterReady == true)
        if characterReady and not hud then
            hud = true
            applyHudVisibilityConfig()
        elseif not characterReady then
            hud = false
        end
        if Config.Hud.enabled and characterReady and not dead and not menuOpen then
           if Config.HudDebug then 
            print("^2[jrs_core:HUD] HUD visible - triggering jrscore:getFrom") 
           end
			TriggerServerEvent('jrscore:getFrom')
			Wait(Config.HudUpdateInterval)
        else
           -- hud_layout.lua owns the actual hud:setSuppressed NUI message (it
           -- also factors in the central HUD gate); sending it from here too
           -- raced with that owner's change-only cache and could leave the
           -- HUD stuck hidden after the two disagreed once.
           if Config.HudDebug and hud then
              local reason = ""
              if not Config.Hud.enabled then reason = "Hud.enabled=false "
              elseif not hud then reason = "not ready "
              elseif dead then reason = "dead "
              elseif menuOpen then reason = "menu open "
              end
              print("^1[jrs_core:HUD] HUD hidden - "..reason)
           end
        end
	end
end)

local function updateXpHud(levelData)
    if not levelData then return end

    local level = tonumber(levelData.level) or 1
    local totalXp = tonumber(levelData.totalXp) or 0
    local currentXp = tonumber(levelData.currentXp) or 0
    local requiredXp = tonumber(levelData.requiredXp) or 0
    local isMaxLevel = levelData.isMaxLevel == true

    local tooltip
    if isMaxLevel then
        tooltip = ("MAX LEVEL | Total XP: %s"):format(totalXp)
    else
        tooltip = ("XP: %s / %s | Total XP: %s"):format(currentXp, requiredXp, totalXp)
    end

    SendNUIMessage({
        action = "setValuejrscore",
        key = "xp",
        value = (Config.CurrencyXpSymbol or "LV ") .. level,
        level = level,
        tooltip = tooltip,
        progress = tonumber(levelData.progress) or 0,
    })
end

RegisterNetEvent('jrscore:sett')
AddEventHandler('jrscore:sett', function(PlayerMoney, PlayerGold, PlayerDirtyMoney, job, jobGrade, levelData)
    levelData = type(levelData) == "table" and levelData or Config.GetLevelData(levelData or 0)

    if Config.HudDebug then
        print(("^2[jrs_core:HUD] received - Gold=%s Money=%s job=%s grade=%s level=%s totalXP=%s"):format(
            tostring(PlayerGold),
            tostring(PlayerMoney),
            tostring(job),
            tostring(jobGrade),
            tostring(levelData.level),
            tostring(levelData.totalXp)
        ))
    end

    if Config.Hud.PlayerMoney then
        SendNUIMessage({ action = "setValuejrscore", key = "PlayerMoney", value = Config.CurrencyMoneySymbol .. PlayerMoney })
    end
    if Config.Hud.PlayerGold then
        local formattedGold = string.format("%.2f", tonumber(PlayerGold) or 0.0)
        SendNUIMessage({ action = "setValuejrscore", key = "PlayerGold", value = Config.CurrencyGoldSymbol .. formattedGold })
    end
    if Config.Hud.PlayerDirtyMoney then
        SendNUIMessage({ action = "setValuejrscore", key = "PlayerDirtyMoney", value = Config.CurrencyDirtyMoneySymbol .. (PlayerDirtyMoney or 0) })
    end
    if Config.Hud.id then
        SendNUIMessage({ action = "setValuejrscore", key = "id", value = GetPlayerServerId(PlayerId()) })
    end
    if Config.Hud.job then
        SendNUIMessage({ action = "setValuejrscore", key = "job", value = job, icon = job })
    end

    updateXpHud(levelData)

    if Config.Hud.town then
        SendNUIMessage({ action = "setValuejrscore", key = "town", value = GetCurentTownName() })
    end
    updatePvpHud()
end)

RegisterNetEvent('jrs_core:hud:updateCurrencies')
AddEventHandler('jrs_core:hud:updateCurrencies', function(PlayerMoney, PlayerGold, PlayerDirtyMoney)
    if Config.Hud.PlayerMoney then
        SendNUIMessage({ action = "setValuejrscore", key = "PlayerMoney", value = Config.CurrencyMoneySymbol .. (PlayerMoney or 0) })
    end
    if Config.Hud.PlayerGold then
        local formattedGold = string.format("%.2f", tonumber(PlayerGold) or 0.0)
        SendNUIMessage({ action = "setValuejrscore", key = "PlayerGold", value = Config.CurrencyGoldSymbol .. formattedGold })
    end
    if Config.Hud.PlayerDirtyMoney then
        SendNUIMessage({ action = "setValuejrscore", key = "PlayerDirtyMoney", value = Config.CurrencyDirtyMoneySymbol .. (PlayerDirtyMoney or 0) })
    end
end)

RegisterNetEvent('jrs_core:xpUpdated')
AddEventHandler('jrs_core:xpUpdated', function(levelData, changedAmount, previousLevel, reason, baseAmount)
    if type(levelData) ~= "table" then return end

    updateXpHud(levelData)

    changedAmount = tonumber(changedAmount) or 0
    baseAmount = tonumber(baseAmount) or 0
    previousLevel = tonumber(previousLevel) or levelData.level

    -- Per-job quests report the full amount through jrs_core:jobXpUpdated, so
    -- don't also toast the small core-share it feeds into the core level.
    if tostring(reason or ''):match('core%-share$') then return end

    -- XP gain card (top-right toast): the amount the script awarded, the bonus the
    -- boost added, and the total the player actually received.
    if Config.XpGainNotification and changedAmount > 0 then
        local title = _U and _U('core_xp_gained') or 'XP GAINED'
        local bonus = changedAmount - baseAmount
        local msg
        if baseAmount > 0 and bonus > 0 then
            local mult = string.format('%.2f', changedAmount / baseAmount):gsub('0+$', ''):gsub('%.$', '')
            msg = _U and _U('core_xp_gain_boosted', changedAmount, baseAmount, bonus, mult)
            if not msg or msg == 'core_xp_gain_boosted' then
                msg = ("+%d XP\nBase %d + Bonus %d (x%s)"):format(changedAmount, baseAmount, bonus, mult)
            end
        else
            msg = _U and _U('core_xp_gain_msg', changedAmount)
            if not msg or msg == 'core_xp_gain_msg' then
                msg = ("+%s XP"):format(changedAmount)
            end
        end
        pcall(function()
            exports.jrs_core:Toast(msg, 'reward', Config.XpNotificationDuration, title, true)
        end)
    end

    -- level_ui.lua owns the level-up toast when Config.LevelHud.showLevelToast is
    -- on; only fall back to a top-right toast here when it is off.
    local levelUiToast = Config.LevelHud and Config.LevelHud.showLevelToast == true
    if Config.LevelUpNotification and not levelUiToast and tonumber(levelData.level) > previousLevel then
        local title = _U and _U('core_level_up') or 'LEVEL UP'
        local msg = _U and _U('core_level_reached') and _U('core_level_reached'):format(levelData.level) or ("You reached Level %s"):format(levelData.level)
        pcall(function()
            exports.jrs_core:Toast(msg, 'reward', Config.XpNotificationDuration, title, true)
        end)
    end
end)

RegisterNetEvent('jrs_core:giveWeapon')
AddEventHandler('jrs_core:giveWeapon', function(weaponName, ammo)
    local weaponHash = GetHashKey(weaponName)
    Citizen.InvokeNative(0x5E3BDDBCB83F3D84, PlayerPedId(), weaponHash, ammo or 100, true, 0, 0, 0)
end)

local currentInstance = 0

RegisterNetEvent('jrs:setInstancePlayer')
AddEventHandler('jrs:setInstancePlayer', function(active)
    currentInstance = active and 1 or 0
end)

RegisterNetEvent('jrs_core:instanceChanged')
AddEventHandler('jrs_core:instanceChanged', function(instanceId)
    currentInstance = instanceId or 0
end)

RegisterNetEvent('jrs_core:getPlayerJob')
AddEventHandler('jrs_core:getPlayerJob', function(data)
    if data and data.job then
        SendNUIMessage({action = "setValuejrscore", key = "job", value = data.job, icon = data.job})
    end
end)

RegisterNetEvent('jrs_core:removeWeapon')
AddEventHandler('jrs_core:removeWeapon', function(weaponHash)
    Citizen.InvokeNative(0x4899D7B8CCBF5F80, PlayerPedId(), weaponHash, true, 0)
end)

RegisterNetEvent('jrs_core:adminTeleportToWaypoint')
AddEventHandler('jrs_core:adminTeleportToWaypoint', function()
    if not IsWaypointActive() then
        TriggerEvent('jrsCore:notify', 'COMMAND FAILED', _U('teleport_no_waypoint'), 'placeholder', 4000)
        return
    end
    if CoreFunctions.TeleportToWaypoint() then
        TriggerEvent('jrsCore:notify', 'COMMAND SUCCESS', _U('teleport_success'), 'placeholder', 3000)
    else
        TriggerEvent('jrsCore:notify', 'COMMAND FAILED', _U('teleport_failed'), 'placeholder', 4000)
    end
end)

RegisterNetEvent('jrs_core:teleportToCoords')
AddEventHandler('jrs_core:teleportToCoords', function(x, y, z, heading)
    local ped = PlayerPedId()
    SetEntityCoords(ped, x, y, z, false, false, false, true)
    if heading then SetEntityHeading(ped, heading) end
end)

RegisterNetEvent('jrs_core:getCoords')
AddEventHandler('jrs_core:getCoords', function()
    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)
    TriggerServerEvent('jrs_core:returnCoords', { x = coords.x, y = coords.y, z = coords.z, heading = heading })
end)
function GetCurentTownName()
    local pedCoords = GetEntityCoords(PlayerPedId())
    local town_hash = Citizen.InvokeNative(0x43AD8FC02B429D33, pedCoords.x, pedCoords.y, pedCoords.z, 1)
    if town_hash == GetHashKey("Annesburg") then
        return _U('town_annesburg')
    elseif town_hash == GetHashKey("Armadillo") then
        return _U('town_armadillo')
    elseif town_hash == GetHashKey("Blackwater") then
        return _U('town_blackwater')
    elseif town_hash == GetHashKey("BeechersHope") then
        return _U('town_beechers_hope')
    elseif town_hash == GetHashKey("Braithwaite") then
        return _U('town_braithwaite')
    elseif town_hash == GetHashKey("Butcher") then
        return _U('town_butcher')
    elseif town_hash == GetHashKey("Caliga") then
        return _U('town_caliga')
    elseif town_hash == GetHashKey("cornwall") then
        return _U('town_cornwall')
    elseif town_hash == GetHashKey("Emerald") then
        return _U('town_emerald')
    elseif town_hash == GetHashKey("lagras") then
        return _U('town_lagras')
    elseif town_hash == GetHashKey("Manzanita") then
        return _U('town_manzanita')
    elseif town_hash == GetHashKey("Rhodes") then
        return _U('town_rhodes')
    elseif town_hash == GetHashKey("Siska") then
        return _U('town_siska')
    elseif town_hash == GetHashKey("StDenis") then
        return _U('town_saint_denis')
    elseif town_hash == GetHashKey("Strawberry") then
        return _U('town_strawberry')
    elseif town_hash == GetHashKey("Tumbleweed") then
        return _U('town_tumbleweed')
    elseif town_hash == GetHashKey("valentine") then
        return _U('town_valentine')
    elseif town_hash == GetHashKey("VANHORN") then
        return _U('town_vanhorn')
    elseif town_hash == GetHashKey("Wallace") then
        return _U('town_wallace')
    elseif town_hash == GetHashKey("wapiti") then
        return _U('town_wapiti')
    elseif town_hash == GetHashKey("AguasdulcesFarm") then
        return _U('town_aguasdulces_farm')
    elseif town_hash == GetHashKey("AguasdulcesRuins") then
        return _U('town_aguasdulces_ruins')
    elseif town_hash == GetHashKey("AguasdulcesVilla") then
        return _U('town_aguasdulces_villa')
    elseif town_hash == GetHashKey("Manicato") then
        return _U('town_manicato')
    else
        return _U('town_out_of_town')
    end
end

RegisterNetEvent('jrs_core:removePlayerPed')
AddEventHandler('jrs_core:removePlayerPed', function(serverId)
    local playerId = GetPlayerFromServerId(serverId)
    if playerId >= 0 and playerId ~= PlayerId() then
        local ped = GetPlayerPed(playerId)
        if ped ~= 0 then
            SetEntityVisible(ped, false, false)
            SetEntityAsNoLongerNeeded(ped)
        end
    end
end)
end

-- Source section: client/level_ui.lua
do
local levelHudState = {
    level = 1,
    progress = 0,
    currentXp = 0,
    requiredXp = tonumber(Config.Levels and Config.Levels[1]) or 200,
    isMaxLevel = false,
}

local levelHudVisible = false
local levelPeekHeld = false
local levelPlayerReady = false
local levelHudHasData = false

local function levelHudEnabled()
    return Config.LevelHud and Config.LevelHud.enabled ~= false
end

local function normalizeLevelData(levelData)
    if type(levelData) ~= "table" then return false end

    levelHudState.level = math.max(1, math.floor(tonumber(levelData.level) or levelHudState.level or 1))
    levelHudState.progress = math.max(0, math.min(100, tonumber(levelData.progress) or 0))
    levelHudState.currentXp = math.max(0, math.floor(tonumber(levelData.currentXp) or 0))
    levelHudState.requiredXp = math.max(0, math.floor(tonumber(levelData.requiredXp) or 0))
    levelHudState.isMaxLevel = levelData.isMaxLevel == true
    return true
end

local function buildLevelPayload(action)
    return {
        action = action,
        level = levelHudState.level,
        progress = levelHudState.progress,
        currentXp = levelHudState.currentXp,
        requiredXp = levelHudState.requiredXp,
        isMaxLevel = levelHudState.isMaxLevel,
    }
end

local function isCharacterReady()
    if levelPlayerReady then return true end
    if LocalPlayer and LocalPlayer.state then
        if LocalPlayer.state.jrsCharacterReady == true or LocalPlayer.state.CharacterReady == true then
            return true
        end
    end
    local ped = PlayerPedId()
    if DoesEntityExist(ped) and not IsEntityDead(ped) and not IsScreenFadedOut() then
        return true
    end
    return false
end

local function showLevelHud()
    if not levelHudEnabled() or not isCharacterReady() then return end
    SendNUIMessage(buildLevelPayload('jrsLevel:show'))
    levelHudVisible = true
end

local function updateLevelHud()
    if not levelHudVisible then return end
    SendNUIMessage(buildLevelPayload('jrsLevel:update'))
end

local function hideLevelHud()
    if not levelHudVisible then return end
    levelHudVisible = false
    SendNUIMessage({ action = 'jrsLevel:hide' })
end

local autoShowTimer = 0

local function showLevelHudTemporarily(durationMs)
    if not levelHudEnabled() or not isCharacterReady() then return end
    showLevelHud()
    autoShowTimer = autoShowTimer + 1
    local currentTimer = autoShowTimer
    local waitTime = tonumber(durationMs) or (Config.LevelHud and tonumber(Config.LevelHud.autoShowDurationMs)) or 4500

    SetTimeout(waitTime, function()
        if autoShowTimer == currentTimer and not levelPeekHeld then
            hideLevelHud()
        end
    end)
end

-- This used to also push a bespoke NUI card (SendNUIMessage 'jrsLevel:toast',
-- the shield/arrow banner defined in ui.html/level.js/style.css) alongside the
-- call below, so every level change showed two different notifications at
-- once. The bespoke card is retired; the unified Core Notification below is
-- now the only surface for a level change.
local function showLevelToast(kind, oldLevel, newLevel)
    if not Config.LevelHud or Config.LevelHud.showLevelToast ~= true then return end

    if kind == 'up' then
        pcall(function()
            PlaySoundFrontend("MP_RANK_UP", "HUD_AWARDS", true, 0)
        end)
    end

    -- Trigger authentic Red Dead Online Rank Up banner
    SendNUIMessage({
        action = 'jrsLevel:toast',
        toastType = kind,
        oldLevel = oldLevel,
        newLevel = newLevel,
        duration = tonumber(Config.LevelHud.toastDurationMs) or 4000
    })

    if Config.LevelHud and Config.LevelHud.autoShowOnUpdate == true then
        showLevelHudTemporarily(5000)
    end

    local text = kind == 'down'
        and ('Level decreased: %s -> %s'):format(tostring(oldLevel), tostring(newLevel))
        or ('Level up! %s -> %s'):format(tostring(oldLevel), tostring(newLevel))
    pcall(function()
        exports.jrs_core:Toast(text, kind == 'down' and 'warning' or 'reward',
            tonumber(Config.LevelHud.toastDurationMs) or 3500, 'LEVEL')
    end)
end

-- Fires once, the moment the character crosses into max level, instead of the
-- generic "Level up!" text (XP is already hard-capped server-side, so this
-- never repeats afterward: level stays at Config.MaxLevel with no further change).
local function showLevelMaxToast()
    if not Config.LevelHud or Config.LevelHud.showLevelToast ~= true then return end

    pcall(function()
        PlaySoundFrontend("MP_RANK_UP", "HUD_AWARDS", true, 0)
    end)

    SendNUIMessage({
        action = 'jrsLevel:toast',
        toastType = 'up',
        oldLevel = Config.MaxLevel - 1,
        newLevel = Config.MaxLevel,
        duration = tonumber(Config.LevelHud.toastDurationMs) or 4000
    })

    if Config.LevelHud and Config.LevelHud.autoShowOnUpdate == true then
        showLevelHudTemporarily(5000)
    end

    local text = (type(_U) == 'function' and _U('core_level_max_reached')) or "You've reached the maximum level!"
    pcall(function()
        exports.jrs_core:Toast(text, 'reward', tonumber(Config.LevelHud.toastDurationMs) or 3500, 'LEVEL')
    end)
end

local function requestLevelHudData()
    if not levelHudEnabled() or not isCharacterReady() then return end
    TriggerServerEvent('jrscore:getFrom')
end

local function markLevelPlayerReady()
    levelPlayerReady = true
    SendNUIMessage({ action = 'jrsLevel:init' })
    requestLevelHudData()
end

RegisterNetEvent('jrs:isPlayerready')
AddEventHandler('jrs:isPlayerready', markLevelPlayerReady)

-- Compatibility with resources that use the alternate Ready event casing.
RegisterNetEvent('jrs:isPlayerReady')
AddEventHandler('jrs:isPlayerReady', markLevelPlayerReady)

RegisterNetEvent('jrs_core:client:characterReady', function()
    markLevelPlayerReady()
end)

RegisterNetEvent('jrs_core:client:characterUnloaded', function()
    levelPlayerReady = false
    levelHudHasData = false
    levelPeekHeld = false
    autoShowTimer = autoShowTimer + 1
    hideLevelHud()
end)

RegisterNetEvent('jrscore:sett')
AddEventHandler('jrscore:sett', function(_, _, _, _, _, levelData)
    levelPlayerReady = true
    if normalizeLevelData(levelData) then
        levelHudHasData = true
        if levelPeekHeld then
            if levelHudVisible then
                updateLevelHud()
            else
                showLevelHud()
            end
        end
    end
end)

RegisterNetEvent('jrs_core:xpUpdated')
AddEventHandler('jrs_core:xpUpdated', function(levelData, changedAmount, previousLevel, reason)
    local oldLevel = math.max(1, math.floor(tonumber(previousLevel) or levelHudState.level or 1))
    if not normalizeLevelData(levelData) then return end
    levelHudHasData = true

    -- Show Level HUD smoothly when XP or level changes
    if Config.LevelHud and Config.LevelHud.autoShowOnUpdate == true then
        showLevelHudTemporarily(Config.LevelHud and Config.LevelHud.autoShowDurationMs or 4500)
    end
    updateLevelHud()

    if levelHudState.level > oldLevel then
        if levelHudState.isMaxLevel then
            showLevelMaxToast()
        else
            showLevelToast('up', oldLevel, levelHudState.level)
        end
    elseif levelHudState.level < oldLevel then
        showLevelToast('down', oldLevel, levelHudState.level)
    end
end)

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    Wait(500)
    SendNUIMessage({ action = 'jrsLevel:init' })
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    hideLevelHud()
end)

local function isTabHeld()
    local peekHash = Config.LevelHud and Config.LevelHud.peekControlHash
    local ctrl = (type(peekHash) == 'number' and peekHash ~= 0) and peekHash or 0xAC4BD4F1

    return IsControlPressed(0, ctrl)
        or IsDisabledControlPressed(0, ctrl)
        or IsControlPressed(2, ctrl)
        or IsDisabledControlPressed(2, ctrl)
end

local function canShowLevelHud()
    if not levelHudEnabled() then return false end
    if not isCharacterReady() then return false end
    local ped = PlayerPedId()
    if not ped or ped == 0 or not DoesEntityExist(ped) or IsEntityDead(ped) then return false end
    if GetResourceState('jrs_doctors') == 'started' then
        local okDoc, dead = pcall(function()
            return exports['jrs_doctors']:IsDeathScreenActive() or exports['jrs_doctors']:IsDead()
        end)
        if okDoc and dead == true then return false end
    end
    return true
end

-- Exclusive TAB watcher thread: shows Level HUD while TAB is held, hides immediately when released
CreateThread(function()
    local isHeld = false

    -- Ensure Level HUD starts hidden
    Wait(500)
    hideLevelHud()

    while true do
        if levelHudEnabled() and isCharacterReady() then
            local held = isTabHeld()

            if held then
                if not isHeld and canShowLevelHud() then
                    isHeld = true
                    levelPeekHeld = true
                    if Config.LevelHud and Config.LevelHud.clearChatOnPeek == true then
                        TriggerEvent('chat:clear')
                    end
                    requestLevelHudData()
                    TriggerEvent('jrs_core:client:requestDoubleXp')
                    showLevelHud()
                end
            else
                if isHeld or levelHudVisible or levelPeekHeld then
                    isHeld = false
                    levelPeekHeld = false
                    hideLevelHud()
                end
            end
            Wait(0)
        else
            if isHeld or levelHudVisible or levelPeekHeld then
                isHeld = false
                levelPeekHeld = false
                hideLevelHud()
            end
            Wait(250)
        end
    end
end)

-- Test / Debug command: /testlevelhud (shows level HUD on top right for 5s & prints diagnostics in F8)
RegisterCommand('testlevelhud', function()
    print('^3[jrs_core:levelHud]^7 Diagnostics:')
    print(('  - enabled: %s'):format(tostring(levelHudEnabled())))
    print(('  - characterReady: %s'):format(tostring(isCharacterReady())))
    print(('  - canShow: %s'):format(tostring(canShowLevelHud())))
    print(('  - isTabHeld: %s'):format(tostring(isTabHeld())))
    print(('  - level: %s | XP: %s / %s | progress: %s%%'):format(
        tostring(levelHudState.level), tostring(levelHudState.currentXp),
        tostring(levelHudState.requiredXp), tostring(levelHudState.progress)
    ))
    requestLevelHudData()
    TriggerEvent('jrs_core:client:requestDoubleXp')
    showLevelHudTemporarily(5000)
    print('^2[jrs_core:levelHud]^7 Display command triggered successfully (5s preview).')
end, false)

-- jrs_core: Apply stamina drain reduction perk to native sprint depletion
CreateThread(function()
    local lastMultiplier = 1.0
    while true do
        Wait(2500)
        local perks = LocalPlayer and LocalPlayer.state and LocalPlayer.state.jrsPerks
        local reduction = (type(perks) == 'table' and tonumber(perks.staminaDrainReduction)) or 0
        local multiplier = math.max(0.5, math.min(1.0, 1.0 - reduction))
        if multiplier ~= lastMultiplier then
            lastMultiplier = multiplier
            local playerId = PlayerId()
            if playerId and playerId ~= -1 then
                Citizen.InvokeNative(0xBBADFB5E5E5766FB, playerId, multiplier)
            end
        end
    end
end)
end

