AdminClient =
    { pending = {}, sequence = 0, open = false, token = nil, effects = {}, state = {}, entities = {} }
local C = AdminClient
-- The character selector stores the player's language in jrs_core.
function C.language()
    local language = LocalPlayer.state.jrsLanguage
    if language ~= "ar" and language ~= "en" then
        local ok, value = pcall(function() return exports.jrs_core:GetLanguage() end)
        language = ok and value or "en"
    end
    return language == "ar" and "ar" or "en"
end
local function syncLanguage(language)
    if language ~= "ar" and language ~= "en" then language = C.language() end
    SendNUIMessage({ type = "language", language = language })
end
AddEventHandler("jrs_core:language:changed", syncLanguage)
AddEventHandler("jrs_core:language:synced", syncLanguage)
function C.tip(text)
    TriggerEvent("jrs_core:sendRightTipNotification", tostring(text), 4000)
end
function C.ready()
    local s = LocalPlayer.state
    return s.jrsCharacterGate ~= true
        and s.jrsCharacterReady ~= false
        and (s.CharacterReady == true or s.jrsCharacterReady == true)
        and (tonumber(s.CharacterId) or 0) > 0
end
function C.request(method, payload)
    C.sequence = C.sequence % 2147483646 + 1
    local id = C.sequence
    local waiter = promise.new()
    C.pending[id] = waiter
    TriggerServerEvent("jrs_admin:request", id, C.token, method, payload or {})
    SetTimeout(AdminConfig.RequestTimeout, function()
        if C.pending[id] then
            C.pending[id] = nil
            waiter:resolve({ ok = false, error = "request_timeout" })
        end
    end)
    return Citizen.Await(waiter)
end
RegisterNetEvent("jrs_admin:response", function(id, response)
    if source ~= 65535 then
        return
    end
    if C.pending[id] then
        local waiter = C.pending[id]
        C.pending[id] = nil
        waiter:resolve(response)
    end
end)
-- Focus natives must run in this resource: calling them through jrs_core focuses its NUI.
function C.applyFocus()
    SetNuiFocus(true, true)
    if type(SetNuiFocusKeepInput) == "function" then
        SetNuiFocusKeepInput(false)
    end
end
function C.close()
    local wasOpen = C.open
    C.open = false
    SendNUIMessage({ type = "close" })
    if wasOpen then
        SetNuiFocus(false, false)
        if type(SetNuiFocusKeepInput) == "function" then
            SetNuiFocusKeepInput(false)
        end
    end
    pcall(function()
        exports.jrs_core:ReleaseUI("jrs_admin", { manageFocus = false })
    end)
end
RegisterNetEvent("jrs_admin:client:close", function()
    if source == 65535 then
        C.close()
    end
end)
function C.show()
    if C.open then
        return C.close()
    end
    if C.opening then
        return
    end
    if not C.ready() then
        return C.tip((JRS_AR.text_20279d45e67a0ffe))
    end
    if not AdminConfig.AllowWhenDead and IsEntityDead(PlayerPedId()) then
        return
    end
    C.opening = true
    local result = C.request("session")
    C.opening = false
    if not result.ok then
        return C.tip("JRS | " .. tostring(result.error))
    end
    if not C.ready() then
        return
    end
    local acquired = exports.jrs_core:AcquireUI(
        "jrs_admin",
        { focus = true, cursor = true, kind = "admin", manageFocus = false }
    )
    if not acquired then
        return C.tip((JRS_AR.text_b3530952a28bf28b))
    end
    C.token = result.data.token
    C.open = true
    C.applyFocus()
    SendNUIMessage({ type = "open", data = result.data, language = C.language() })
end
RegisterNUICallback("close", function(_, cb)
    C.close()
    cb({ ok = true })
end)
RegisterNUICallback("request", function(data, cb)
    if not C.open or type(data) ~= "table" then
        return cb({ ok = false, error = "session_expired" })
    end
    local ok, result = pcall(C.request, data.method, data.payload)
    cb(ok and result or { ok = false, error = "request_failed" })
end)
RegisterNUICallback("catalog", function(data, cb)
    if not C.open then
        return cb({ ok = false })
    end
    local list = data.kind == "props" and AdminCatalogProps or AdminCatalogPeds
    local term = tostring(data.search or ""):lower():sub(1, 60)
    local out = {}
    for _, name in ipairs(list) do
        if name:lower():find(term, 1, true) then
            out[#out + 1] = name
            if #out >= 100 then
                break
            end
        end
    end
    cb({ ok = true, data = out })
end)
RegisterCommand(AdminConfig.Command, function()
    CreateThread(C.show)
end, false)
CreateThread(function()
    while true do
        Wait(0)
        if C.open then
            if type(SetMouseCursorVisible) == "function" then
                SetMouseCursorVisible(true)
            end
            if type(SetMouseCursorThisFrame) == "function" then
                SetMouseCursorThisFrame()
            elseif type(SetMouseCursorActiveThisFrame) == "function" then
                SetMouseCursorActiveThisFrame()
            end
        end
        if IsControlJustReleased(0, AdminConfig.Key) then
            CreateThread(C.show)
        end
        if C.open and IsControlJustReleased(0, 0x156F7119) then
            C.close()
        end
    end
end)
CreateThread(function()
    local identity = nil
    while true do
        Wait(1000)
        local current = C.ready() and tonumber(LocalPlayer.state.CharacterId) or nil
        if identity and current ~= identity then
            C.close()
            C.reset()
        end
        identity = current
        if not C.ready() then
            if C.open then
                C.close()
            end
            if next(C.state) then
                C.reset()
            end
        end
    end
end)
AddEventHandler("onResourceStop", function(name)
    if name == GetCurrentResourceName() then
        C.close()
        C.reset()
        C.cleanupEntities()
    elseif name == "jrs_core" or name == "jrs_character" then
        C.close()
        C.reset()
    end
end)
