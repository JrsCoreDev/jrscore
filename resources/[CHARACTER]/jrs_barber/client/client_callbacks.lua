-- jrs_barber client: NUI -> Lua endpoints of the barber editor.
--
-- Every endpoint: the body is forced to a table, strings are length-limited and
-- matched against the live category catalogue, numbers are clamped inside
-- BarberEditor, and the handler is wrapped in pcall so a bad payload can never
-- leave the NUI request hanging or raise inside the game thread. Endpoints are
-- ignored unless an editor session is active.

local E = BarberEditor

local VIEW_ACTIONS = {
    rotateLeft = true, rotateRight = true, zoomIn = true, zoomOut = true,
    moveUp = true, moveDown = true, panLeft = true, panRight = true,
    centerView = true, reset = true, focus = true,
}

local function str(value, maxLen)
    if type(value) ~= 'string' then return nil end
    if #value > (maxLen or 64) then return nil end
    return value
end

local function num(value)
    value = tonumber(value)
    if value == nil or value ~= value or value == math.huge or value == -math.huge then return nil end
    return value
end

local function register(name, handler, needsSession)
    RegisterNUICallback(name, function(body, cb)
        body = type(body) == 'table' and body or {}
        if needsSession ~= false and not E.active then
            cb({ ok = false, reason = 'no_session' })
            return
        end
        local ok, res = pcall(handler, body)
        if not ok then
            print(('[jrs_barber] NUI %s failed: %s'):format(name, tostring(res)))
            res = { ok = false, reason = 'error' }
        end
        cb(type(res) == 'table' and res or { ok = true })
    end)
end

register('barber_selectCategory', function(body)
    local cat = str(body.category, 32)
    if not cat or not E.KindOf(cat) then return { ok = false } end
    FocusBarberCameraCategory(cat, E.GroupOf(cat))
    return { ok = true, detail = E.Detail(cat), status = E.StatusPayload() }
end)

register('barber_setStyle', function(body)
    local cat, index = str(body.category, 32), num(body.index)
    if not cat or not index then return { ok = false } end
    return E.SetStyle(cat, index)
end)

register('barber_setDye', function(body)
    local cat, t0 = str(body.category, 32), num(body.tint0)
    if not cat or not t0 then return { ok = false } end
    return E.SetDye(cat, t0, num(body.tint1) or t0, num(body.tint2) or t0)
end)

register('barber_resetCategory', function(body)
    local cat = str(body.category, 32)
    if not cat then return { ok = false } end
    return E.ResetCategory(cat)
end)

register('barber_resetAll', function() return E.ResetAll() end)

register('barber_clearGroup', function(body)
    local group = str(body.group, 16)
    if not group then return { ok = false } end
    return E.ClearGroup(group)
end)


register('barber_view', function(body)
    local action = str(body.action, 16)
    if not action or not VIEW_ACTIONS[action] then return { ok = false } end
    return HandleBarberViewControl({ action = action, target = str(body.target, 16) })
end)

-- Eased mouse camera control (see BarberView in function.lua). Payloads are validated here: numbers must be
-- finite, the hold direction must be non-zero; magnitudes are clamped inside BarberView.
local function badPayload(field) return { ok = false, reason = 'invalid_payload', field = field } end

register('barberRotateStart', function(body)
    local dir = num(body.dir)
    if not dir or dir == 0 then return badPayload('dir') end
    local speed = body.speed == nil and 1.0 or num(body.speed)
    if not speed then return badPayload('speed') end
    return BarberView.rotateStart(dir, speed)
end)

register('barberRotateStop', function() return BarberView.rotateStop() end)

register('barberZoom', function(body)
    local step = num(body.step)
    if not step then return badPayload('step') end
    return BarberView.zoomCall(step)
end)

register('barberCameraMove', function(body)
    local dx = body.dx == nil and 0.0 or num(body.dx)
    local dy = body.dy == nil and 0.0 or num(body.dy)
    if not dx then return badPayload('dx') end
    if not dy then return badPayload('dy') end
    return BarberView.moveCall(dx, dy)
end)

register('barber_purchase', function()
    local res = E.Purchase()
    if res.ok then
        CreateThread(function()
            Wait(200)
            BarberCloseSession(false)
        end)
    end
    return res
end)

register('barber_close', function()
    CreateThread(function()
        Wait(50)
        BarberCloseSession(true)
    end)
    return { ok = true }
end)
