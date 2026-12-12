-- jrs_barber: camera domain.
local Runtime = JRSBarber.Client

---- CAMERA ----
local BarberCamHeight = 0.0
local BarberCamDistance = 0.7
Runtime.BarberCamFov = 30.0
-- jrs_barber head framing: 0.7m from the skel_head bone, 40 degree FOV.
local BarberHeadCamFov = 40.0
Runtime.BarberCamera = nil

BarberActiveCam = 0
Runtime.BarberCam1 = nil
Runtime.BarberCam2 = nil
Runtime.BarberCurrentCamDestination = ""
Runtime.BarberCamCoords = {}
Runtime.BarberViewBaseHeading = nil
Runtime.BarberViewFov = nil
Runtime.BarberViewPedHandle = nil
Runtime.BarberBaseCamFov = 30.0
Runtime.BarberCurrentTargetCoords = nil

local function GetBarberCameraPed()
    local ped = BarberMannequinPed or PlayerPedId()
    if not ped or ped == 0 or not DoesEntityExist(ped) then ped = PlayerPedId() end
    return ped
end

local function BarberGetActiveCamera()
    if Runtime.BarberCamera and DoesCamExist(Runtime.BarberCamera) then return Runtime.BarberCamera end
    if BarberActiveCam == 1 and Runtime.BarberCam1 and DoesCamExist(Runtime.BarberCam1) then return Runtime.BarberCam1 end
    if BarberActiveCam == 2 and Runtime.BarberCam2 and DoesCamExist(Runtime.BarberCam2) then return Runtime.BarberCam2 end
    return nil
end

local barberViewTouched = false
local barberFramingToken = 0
local barberLastFocus, barberLastFocusAt = nil, 0
local DEFAULT_BARBER_LATERAL_RATIO = 0.065
local barberViewPanRatio = 0.0
local barberViewLiftRatio = 0.0 -- vertical camera shift as a fraction of the camera-to-target distance
local barberCurrentRawCamCoords = nil
local barberCurrentRawCamTarget = nil

local function ApplyBarberCameraLateralOffset(rawCoords, rawTarget)
    if not rawCoords or not rawTarget then return rawCoords, rawTarget end
    local fwd = rawTarget - rawCoords
    local fwdLen = math.sqrt(fwd.x * fwd.x + fwd.y * fwd.y)
    if fwdLen < 0.001 then return rawCoords, rawTarget end
    local dist = #(rawCoords - rawTarget)
    local totalRatio = DEFAULT_BARBER_LATERAL_RATIO + barberViewPanRatio
    local lateralDist = dist * totalRatio
    local ux = fwd.x / fwdLen
    local uy = fwd.y / fwdLen
    local shiftX = -uy * lateralDist
    local shiftY = ux * lateralDist
    local shiftZ = dist * barberViewLiftRatio
    local newCoords = vector3(rawCoords.x + shiftX, rawCoords.y + shiftY, rawCoords.z + shiftZ)
    local newTarget = vector3(rawTarget.x + shiftX, rawTarget.y + shiftY, rawTarget.z + shiftZ)
    return newCoords, newTarget
end

local function UpdateBarberActiveCameraPosition()
    local cam = BarberGetActiveCamera()
    if not cam or not barberCurrentRawCamCoords or not barberCurrentRawCamTarget then return end
    local coords, target = ApplyBarberCameraLateralOffset(barberCurrentRawCamCoords, barberCurrentRawCamTarget)
    SetCamCoord(cam, coords)
    PointCamAtCoord(cam, target)
    Runtime.BarberCurrentTargetCoords = target -- keep the orbit pivot on the shifted target
end

local barberCamBuiltAt = {}
local function BarberBuildCameraDestinations(ped)
    -- Rebuild when the ped moved after the first build (chair settle, teleport),
    -- otherwise the presets keep framing the old standing position.
    if Runtime.BarberCamCoords[ped] then
        local at = barberCamBuiltAt[ped]
        if not at or #(GetEntityCoords(ped) - at) <= 0.25 then return end
        Runtime.BarberCamCoords[ped] = nil
    end
    barberCamBuiltAt[ped] = GetEntityCoords(ped)
    Runtime.BarberCamCoords[ped] = {
        default = {
            coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 5.0, 0.3),
            target = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, 0.0), fov = 30.0,
        },
        Body = {
            coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 4.0, 0.5),
            target = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, 0.3), fov = 30.0,
        },
        upperbody = {
            coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 2.0, 0.2),
            target = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, 0.2), fov = 30.0,
        },
        lowerbody = {
            coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 2.0, -0.4),
            target = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, -0.4), fov = 30.0,
        },
        waist = {
            coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 1.75, -0.05),
            target = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, -0.05), fov = 28.0,
        },
        feet = {
            coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 1.6, -0.82),
            target = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, -0.82), fov = 27.0,
        },
        hands = {
            coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 1.8, 0.0),
            target = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, 0.0), fov = 31.0,
        },
    }
end

-- Every head destination uses jrs_barber's framing: the camera sits in front
-- of the real skel_head bone (BarberCamDistance, raised by BarberCamHeight) and
-- looks straight at it with a 40 degree FOV. The previous per-category framings
-- (0.82-1.02m at 24-29 FOV, anchored on the entity instead of the bone) were
-- too tight to see a whole hairstyle, and zooming could not fully undo it.
local function BarberBuildHeadDestination(ped, destination)
    local head
    local boneIndex = GetEntityBoneIndexByName(ped, "skel_head")
    if boneIndex and boneIndex ~= -1 then
        head = GetWorldPositionOfEntityBone(ped, boneIndex)
    else
        head = GetPedBoneCoords(ped, 21030, 0.0, 0.0, 0.0)
    end
    local forward = GetEntityForwardVector(ped)
    local distance = tonumber(BarberCamDistance) or 0.7
    local height = tonumber(BarberCamHeight) or 0.0

    Runtime.BarberCamCoords[ped][destination] = {
        coords = vector3(head.x + forward.x * distance, head.y + forward.y * distance, head.z + height),
        target = vector3(head.x, head.y, head.z),
        fov = BarberHeadCamFov
    }
end

function BarberMoveCam(destination, data, tpcam)
    local ped = GetBarberCameraPed()
    if not ped or ped == 0 or not DoesEntityExist(ped) then return false end
    destination = tostring(destination or "head")
    BarberBuildCameraDestinations(ped)

    if destination == "head" or destination == "hair" or destination == "beard"
        or destination == "eyesandbrows" or destination == "facial" or destination == "mouth" then
        BarberBuildHeadDestination(ped, destination)
    end

    if destination == Runtime.BarberCurrentCamDestination and BarberGetActiveCamera() then return true end
    Runtime.BarberCurrentCamDestination = destination

    local destinationData = Runtime.BarberCamCoords[ped][destination]
    local coords, target, fov
    if destinationData then
        coords, target, fov = destinationData.coords, destinationData.target, destinationData.fov
    elseif type(data) == "table" and data.coords and data.target then
        coords, target, fov = data.coords, data.target, tonumber(data.fov) or 30.0
    else
        local fallback = Runtime.BarberCamCoords[ped].default
        coords, target, fov = fallback.coords, fallback.target, fallback.fov
    end

    barberCurrentRawCamCoords = coords
    barberCurrentRawCamTarget = target
    if BarberView then BarberView.orbit = 0.0 end -- camera was rebuilt in front of the head: no orbit offset left
    coords, target = ApplyBarberCameraLateralOffset(coords, target)

    Runtime.BarberCurrentTargetCoords = target
    Runtime.BarberCamFov = tonumber(fov) or 30.0
    Runtime.BarberBaseCamFov = Runtime.BarberCamFov
    Runtime.BarberViewFov = Runtime.BarberCamFov

    if BarberActiveCam == 0 then
        Runtime.BarberCam1 = CreateCam("DEFAULT_SCRIPTED_CAMERA", true)
        SetCamCoord(Runtime.BarberCam1, coords)
        PointCamAtCoord(Runtime.BarberCam1, target)
        SetCamFov(Runtime.BarberCam1, Runtime.BarberCamFov)
        SetCamActive(Runtime.BarberCam1, true)
        if not tpcam then
            RenderScriptCams(true, true, 1000, true, true)
        else
            RenderScriptCams(true, false, 0, true, true)
        end
        SetCamFocusDistance(Runtime.BarberCam1, #(GetCamCoord(Runtime.BarberCam1) - GetEntityCoords(ped)))
        BarberActiveCam = 1
        Runtime.BarberCamera = Runtime.BarberCam1
    else
        local from, to
        if BarberActiveCam == 1 then
            if not Runtime.BarberCam2 or not DoesCamExist(Runtime.BarberCam2) then Runtime.BarberCam2 = CreateCam("DEFAULT_SCRIPTED_CAMERA", true) end
            from, to = Runtime.BarberCam1, Runtime.BarberCam2
            BarberActiveCam = 2
        else
            if not Runtime.BarberCam1 or not DoesCamExist(Runtime.BarberCam1) then Runtime.BarberCam1 = CreateCam("DEFAULT_SCRIPTED_CAMERA", true) end
            from, to = Runtime.BarberCam2, Runtime.BarberCam1
            BarberActiveCam = 1
        end
        SetCamCoord(to, coords)
        PointCamAtCoord(to, target)
        SetCamFov(to, Runtime.BarberCamFov)
        if not tpcam then SetCamActiveWithInterp(to, from, 1000, true, true) else SetCamActive(to, true) end
        SetCamFocusDistance(to, #(GetCamCoord(to) - GetEntityCoords(ped)))
        Runtime.BarberCamera = to
    end

    TriggerEvent('jrs_hud:busy', 'jrs_barber', true)
    DisplayRadar(false)
    return true
end

local HEAD_DESTINATIONS = { head = true, hair = true, beard = true, eyesandbrows = true, facial = true, mouth = true }

--- Re-aims the current head-class framing at the live head bone for a bounded
--- time. The seat scenario keeps lowering/rotating the head for a second or two
--- after the session opens; a camera built from the first bone sample then looks
--- at the ceiling/mirror above the seated head. Stops as soon as the player
--- touches a camera control, the camera is gone, or the time is up.
function BarberRefreshHeadFraming(durationMs)
    barberFramingToken = (barberFramingToken or 0) + 1
    local mine = barberFramingToken
    barberViewTouched = false
    CreateThread(function()
        -- At most 4 passes, 350ms apart; stops when the head has settled (< 0.05m) or the player takes over.
        for _ = 1, 4 do
            Wait(350)
            if mine ~= barberFramingToken or barberViewTouched or BarberActiveCam == 0 then return end
            local ped = GetBarberCameraPed()
            local dest = Runtime.BarberCurrentCamDestination
            if ped and ped ~= 0 and DoesEntityExist(ped) and HEAD_DESTINATIONS[dest] and Runtime.BarberCamCoords[ped] then
                BarberBuildHeadDestination(ped, dest)
                local d = Runtime.BarberCamCoords[ped][dest]
                if d and barberCurrentRawCamTarget then
                    if #(d.target - barberCurrentRawCamTarget) < 0.05 then return end
                    barberCurrentRawCamCoords, barberCurrentRawCamTarget = d.coords, d.target
                    local c, t = ApplyBarberCameraLateralOffset(d.coords, d.target)
                    Runtime.BarberCurrentTargetCoords = t
                    local cam = BarberGetActiveCamera()
                    if cam then SetCamCoord(cam, c); PointCamAtCoord(cam, t) end
                end
            end
        end
    end)
end

function BarberKillCamera()
    barberFramingToken = (barberFramingToken or 0) + 1
    if BarberViewStopAll then BarberViewStopAll('camera_killed') end
    barberCamBuiltAt = {}
    RenderScriptCams(false, true, 350, true, true)
    if Runtime.BarberCam1 and DoesCamExist(Runtime.BarberCam1) then DestroyCam(Runtime.BarberCam1, true) end
    if Runtime.BarberCam2 and DoesCamExist(Runtime.BarberCam2) then DestroyCam(Runtime.BarberCam2, true) end
    if Runtime.BarberCamera and DoesCamExist(Runtime.BarberCamera)
        and Runtime.BarberCamera ~= Runtime.BarberCam1 and Runtime.BarberCamera ~= Runtime.BarberCam2 then
        DestroyCam(Runtime.BarberCamera, true)
    end
    TriggerEvent('jrs_hud:busy', 'jrs_barber', false)
    pcall(DisplayHud, true)
    DisplayRadar(true)
    BarberActiveCam = 0
    Runtime.BarberCam1 = nil
    Runtime.BarberCam2 = nil
    Runtime.BarberCamera = nil
    Runtime.BarberCurrentCamDestination = ""
    Runtime.BarberCurrentTargetCoords = nil
    Runtime.BarberCamCoords = {}
    Runtime.BarberViewBaseHeading = nil
    Runtime.BarberViewFov = nil
    Runtime.BarberViewPedHandle = nil
    barberCurrentRawCamCoords = nil
    barberCurrentRawCamTarget = nil
    barberViewPanRatio = 0.0
    barberViewLiftRatio = 0.0
    BarberCamHeight = 0.0
    BarberCamDistance = 0.7
    Runtime.BarberCamFov = 30.0
    Runtime.BarberBaseCamFov = 30.0
end

function Runtime.GetBarberCameraDestination(category, group)
    category = tostring(category or "")
    group = tostring(group or "")
    local hairCategories = { hairstabble = true, hair = true, hair_bonnet = true, hair_stubble = true }
    local beardCategories = {
        beardstabble = true, beard = true, beards_complete = true, beards_chin = true,
        beards_chops = true, beards_mustache = true, stubble = true, full_beard = true,
        chin_hair = true, sideburns = true, mustache = true
    }
    local eyeCategories = { eyes = true, eyebrows = true, eyeliners = true, shadows = true }
    local mouthCategories = { lipsticks = true, lipstick = true }

    if hairCategories[category] or group == "hair" or category == "hair" then return "hair" end
    if beardCategories[category] or group == "beard" or category == "beard" then return "beard" end
    if eyeCategories[category] then return "eyesandbrows" end
    if mouthCategories[category] then return "mouth" end
    if group == "makeup" or group == "lifestyle" or group == "skin" then return "facial" end
    return "head"
end

function FocusBarberCameraCategory(category, group)
    local dest = Runtime.GetBarberCameraDestination(category, group)
    -- Same framing as the one already shown: nothing to do (no cam rebuild/interp).
    if dest == Runtime.BarberCurrentCamDestination and BarberGetActiveCamera() then return true end
    Runtime.BarberCurrentCamDestination = ""
    return BarberMoveCam(dest)
end

local function BarberOrbitActiveCamera(deltaDegrees)
    local cam = BarberGetActiveCamera()
    local target = Runtime.BarberCurrentTargetCoords
    if not cam or not DoesCamExist(cam) or not target then return false end

    local camCoords = GetCamCoord(cam)
    local dx = camCoords.x - target.x
    local dy = camCoords.y - target.y
    local radius = math.sqrt((dx * dx) + (dy * dy))
    if radius < 0.05 then return false end

    local angle = math.atan(dy, dx) + math.rad(tonumber(deltaDegrees) or 0.0)
    local nextX = target.x + math.cos(angle) * radius
    local nextY = target.y + math.sin(angle) * radius
    SetCamCoord(cam, nextX, nextY, camCoords.z)
    PointCamAtCoord(cam, target)
    SetCamFocusDistance(cam, #(vector3(nextX, nextY, camCoords.z) - GetEntityCoords(GetBarberCameraPed())))
    -- Orbit the un-panned base too, otherwise the next pan press rebuilds the
    -- camera from the pre-orbit spot and snaps the view back.
    local rawC, rawT = barberCurrentRawCamCoords, barberCurrentRawCamTarget
    if rawC and rawT then
        local rdx, rdy = rawC.x - rawT.x, rawC.y - rawT.y
        local rr = math.sqrt((rdx * rdx) + (rdy * rdy))
        local ra = math.atan(rdy, rdx) + math.rad(tonumber(deltaDegrees) or 0.0)
        barberCurrentRawCamCoords = vector3(rawT.x + math.cos(ra) * rr, rawT.y + math.sin(ra) * rr, rawC.z)
    end
    return true
end

function HandleBarberViewControl(data)
    data = type(data) == "table" and data or {}
    local action = tostring(data.action or "")
    barberViewTouched = true
    local focusTarget = tostring(data.target or "")
    local ped = GetBarberCameraPed()
    if not ped or ped == 0 or not DoesEntityExist(ped) then return { ok = false, reason = "invalid_ped" } end

    if Runtime.BarberViewPedHandle ~= ped then
        Runtime.BarberViewPedHandle = ped
        Runtime.BarberViewBaseHeading = GetEntityHeading(ped)
        Runtime.BarberViewFov = nil
    elseif Runtime.BarberViewBaseHeading == nil then
        Runtime.BarberViewBaseHeading = GetEntityHeading(ped)
    end

    local function applyFocus(destination)
        if not destination or destination == "" then return false end
        -- Rapid repeats of the same framing must not recreate/interpolate cameras again.
        local now = GetGameTimer()
        if destination == barberLastFocus and (now - barberLastFocusAt) < 400 then return true end
        barberLastFocus, barberLastFocusAt = destination, now
        Runtime.BarberCurrentCamDestination = ""
        BarberMoveCam(destination)
        local cam = BarberGetActiveCamera()
        if cam then
            Runtime.BarberViewFov = tonumber(GetCamFov(cam)) or Runtime.BarberViewFov
            Runtime.BarberCamFov = Runtime.BarberViewFov or Runtime.BarberCamFov
        end
        return true
    end

    local focusMap = {
        fullbody = "Body", body = "Body", head = "head", face = "facial", torso = "upperbody",
        upperbody = "upperbody", hands = "hands", waist = "waist", legs = "lowerbody",
        lowerbody = "lowerbody", boots = "feet", feet = "feet"
    }
    local downSequence = {
        head = "upperbody", hair = "upperbody", beard = "upperbody", eyesandbrows = "upperbody", mouth = "upperbody",
        facial = "upperbody", upperbody = "hands", hands = "waist", waist = "lowerbody",
        lowerbody = "feet", feet = "Body", Body = "lowerbody", [""] = "lowerbody"
    }
    local upSequence = {
        feet = "lowerbody", lowerbody = "waist", waist = "hands", hands = "upperbody",
        upperbody = "head", facial = "head", mouth = "head", eyesandbrows = "head",
        beard = "head", hair = "head", Body = "head", [""] = "head"
    }

    if action == "rotateLeft" or action == "rotateRight" then
        local step = 7.5
        if type(BarberIsSeatActive) == "function" and BarberIsSeatActive() then
            -- A seated barber client must never rotate the ped itself: changing
            -- entity heading breaks PROP_PLAYER_BARBER_SEAT and makes them stand.
            BarberOrbitActiveCamera(action == "rotateLeft" and step or -step)
        else
            local heading = GetEntityHeading(ped)
            heading = heading + (action == "rotateLeft" and step or -step)
            SetEntityHeading(ped, heading % 360.0)
        end
    elseif action == "zoomIn" or action == "zoomOut" then
        local cam = BarberGetActiveCamera()
        if cam then
            local current = tonumber(GetCamFov(cam)) or tonumber(Runtime.BarberViewFov) or tonumber(Runtime.BarberBaseCamFov) or 30.0
            local nextFov = current + (action == "zoomIn" and -1.25 or 1.25)
            nextFov = math.max(16.0, math.min(55.0, nextFov))
            Runtime.BarberViewFov = nextFov
            Runtime.BarberCamFov = nextFov
            SetCamFov(cam, nextFov)
        end
    elseif action == "moveDown" then
        applyFocus(downSequence[Runtime.BarberCurrentCamDestination or ""] or "lowerbody")
    elseif action == "moveUp" then
        applyFocus(upSequence[Runtime.BarberCurrentCamDestination or ""] or "head")
    elseif action == "focus" then
        local mapped = focusMap[string.lower(focusTarget)]
        if not mapped or not applyFocus(mapped) then return { ok = false, reason = "invalid_focus_target" } end
    elseif action == "panRight" then
        -- 0.007 per press was sub-centimetre on the head cam: buttons looked dead.
        barberViewPanRatio = math.min(0.35, barberViewPanRatio + 0.035)
        UpdateBarberActiveCameraPosition()
    elseif action == "panLeft" then
        barberViewPanRatio = math.max(-0.35, barberViewPanRatio - 0.035)
        UpdateBarberActiveCameraPosition()
    elseif action == "centerView" then
        barberViewPanRatio = 0.0
        barberViewLiftRatio = 0.0
        if BarberView then BarberView.resetMotion() end
        UpdateBarberActiveCameraPosition()
    elseif action == "reset" then
        barberViewPanRatio = 0.0
        barberViewLiftRatio = 0.0
        if BarberView then BarberView.resetMotion() end
        if not (type(BarberIsSeatActive) == "function" and BarberIsSeatActive()) then
            if Runtime.BarberViewBaseHeading ~= nil then SetEntityHeading(ped, Runtime.BarberViewBaseHeading) end
        end
        applyFocus("head")
        local cam = BarberGetActiveCamera()
        if cam then
            local resetFov = tonumber(Runtime.BarberBaseCamFov) or 29.0
            Runtime.BarberViewFov = resetFov
            Runtime.BarberCamFov = resetFov
            SetCamFov(cam, resetFov)
        end
    else
        return { ok = false, reason = "invalid_action" }
    end

    return { ok = true, heading = GetEntityHeading(ped), fov = Runtime.BarberViewFov, current = Runtime.BarberCurrentCamDestination }
end

-- BARBER VIEW INPUT BEGIN
-- Mouse-only camera control (owner decision 2026-10-28). While the barber editor is open the gate loop in
-- menubuilder.lua disables every game control, so the camera / ped can only change through these NUI
-- callbacks (docked buttons AND the ped-zone mouse layer in the UI). There is no keyboard path.
--   barberRotateStart { dir = -1|1, speed = 0.1..4 }  press / drag hold; send again every ~100-150 ms
--                                                     (refresh + new speed); stops by itself 400 ms after the last one
--   barberRotateStop  {}
--   barberZoom        { step = -3..3 (integer) }      >0 zoom in, <0 zoom out; eased, clamped to the FOV limits
--   barberCameraMove  { dx = -1..1, dy = -1..1 }      dx>0 = like panRight, dy>0 = camera up; eased, clamped
-- Seated (barber chair): the ped is never rotated (that would break the seat scenario); the camera orbits around
-- the seated head, limited to +-SEAT_ORBIT_MAX degrees from the front view, and every frame the camera is pulled in
-- by a line-of-sight probe so it can never end up inside the chair or the wall. Standing: the ped turns.
-- Calls arriving faster than 50 ms apart are coalesced (state still updated, answered with throttled = true).
-- Everything is released by BarberViewStopAll (camera kill, resource stop).
BarberView = BarberView or {}
local V = BarberView
V.WATCHDOG_MS = 400
V.MIN_INTERVAL_MS = 50
V.DEG_PER_SEC = 60.0
V.MIN_SPEED, V.MAX_SPEED = 0.1, 4.0
V.FOV_MIN, V.FOV_MAX = 16.0, 55.0
V.FOV_PER_STEP = 1.5
V.PAN_PER_UNIT, V.PAN_MAX = 0.03, 0.35
V.LIFT_PER_UNIT, V.LIFT_MAX = 0.03, 0.40
V.SEAT_ORBIT_MAX = 80.0
V.MIN_CAM_DIST = 0.35
V.WALL_PAD = 0.12
V.hold = { active = false, dir = 1, speed = 1.0, beat = 0, vel = 0.0 }
V.zoom = { target = nil }
V.move = { pan = nil, lift = nil, panCur = 0.0, liftCur = 0.0 }
V.lastCall = {}
V.orbit = V.orbit or 0.0

function V.clamp(v, lo, hi)
    v = tonumber(v) or lo
    if v ~= v then return lo end
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

-- true when this call is inside the coalescing window of the previous accepted one
function V.coalesced(name, now)
    local last = V.lastCall[name]
    if last and now - last < V.MIN_INTERVAL_MS then return true end
    V.lastCall[name] = now
    return false
end

function V.holdStart(dir, speed, now)
    local h = V.hold
    h.dir = (tonumber(dir) or 1) < 0 and -1 or 1
    h.speed = V.clamp(speed or 1.0, V.MIN_SPEED, V.MAX_SPEED)
    h.beat = now
    h.active = true
    h.timedOut = false
end

function V.holdStop() V.hold.active = false end

-- Advances the rotation by dt seconds. Returns degrees to add and whether it is still running.
-- The speed eases in/out (no jump) and the watchdog ends a hold whose refresh stopped coming.
function V.holdAdvance(dt, now)
    local h = V.hold
    if h.active and now - h.beat > V.WATCHDOG_MS then
        h.active = false
        h.timedOut = true
    end
    local target = h.active and (h.dir * h.speed * V.DEG_PER_SEC) or 0.0
    h.vel = h.vel + (target - h.vel) * math.min(1.0, dt * 10.0)
    if not h.active and math.abs(h.vel) < 0.5 then h.vel = 0.0 end
    return h.vel * dt, (h.active or h.vel ~= 0.0)
end

-- Accumulated camera orbit (degrees from the front view). limit = nil: unlimited. Returns the degrees to apply.
function V.orbitApply(delta, limit)
    if not limit then
        V.orbit = V.orbit + delta
        return delta
    end
    local nextOrbit = V.clamp(V.orbit + delta, -limit, limit)
    local applied = nextOrbit - V.orbit
    V.orbit = nextOrbit
    return applied
end

-- Wheel / button zoom: moves the TARGET fov; the thread eases the camera to it.
function V.zoomStep(step, currentFov)
    step = math.floor(V.clamp(step, -3, 3) + 0.5)
    local base = V.zoom.target or tonumber(currentFov) or 30.0
    V.zoom.target = V.clamp(base - step * V.FOV_PER_STEP, V.FOV_MIN, V.FOV_MAX)
    return V.zoom.target
end

function V.zoomAdvance(dt, currentFov)
    local target = V.zoom.target
    if not target then return currentFov, false end
    local nextFov = currentFov + (target - currentFov) * math.min(1.0, dt * 12.0)
    if math.abs(target - nextFov) < 0.05 then
        V.zoom.target = nil
        return target, false
    end
    return nextFov, true
end

function V.moveStep(dx, dy, curPan, curLift)
    local m = V.move
    dx = V.clamp(dx, -1.0, 1.0)
    dy = V.clamp(dy, -1.0, 1.0)
    if m.pan == nil then m.pan = tonumber(curPan) or 0.0; m.panCur = m.pan end
    if m.lift == nil then m.lift = tonumber(curLift) or 0.0; m.liftCur = m.lift end
    m.pan = V.clamp(m.pan + dx * V.PAN_PER_UNIT, -V.PAN_MAX, V.PAN_MAX)
    m.lift = V.clamp(m.lift + dy * V.LIFT_PER_UNIT, -V.LIFT_MAX, V.LIFT_MAX)
end

function V.moveAdvance(dt)
    local m = V.move
    if m.pan == nil then return nil, nil, false end
    local k = math.min(1.0, dt * 12.0)
    m.panCur = m.panCur + (m.pan - m.panCur) * k
    m.liftCur = m.liftCur + (m.lift - m.liftCur) * k
    if math.abs(m.pan - m.panCur) < 0.0005 and math.abs(m.lift - m.liftCur) < 0.0005 then
        local p, l = m.pan, m.lift
        m.pan, m.lift, m.panCur, m.liftCur = nil, nil, p, l
        return p, l, false
    end
    return m.panCur, m.liftCur, true
end

-- Forget eased targets (reset / centre actions) so a stale target cannot undo them.
function V.resetMotion()
    V.zoom.target = nil
    V.move.pan, V.move.lift = nil, nil
    V.move.panCur, V.move.liftCur = 0.0, 0.0
    V.orbit = 0.0
end

local function barberSeated()
    return type(BarberIsSeatActive) == "function" and BarberIsSeatActive() == true
end

-- Pulls the camera towards the look-at point when the line from the point to the camera hits the world
-- (chair back, wall, mirror). Never closer than MIN_CAM_DIST. Returns true when it moved the camera.
function V.clampWorld()
    if type(StartExpensiveSynchronousShapeTestLosProbe) ~= "function" or type(GetShapeTestResult) ~= "function" then return false end
    local cam = BarberGetActiveCamera()
    local target = Runtime.BarberCurrentTargetCoords
    if not cam or not target then return false end
    local c = GetCamCoord(cam)
    local dx, dy, dz = c.x - target.x, c.y - target.y, c.z - target.z
    local len = math.sqrt(dx * dx + dy * dy + dz * dz)
    if len < 0.05 then return false end
    local ok, hit, ex, ey, ez = pcall(function()
        local handle = StartExpensiveSynchronousShapeTestLosProbe(target.x, target.y, target.z, c.x, c.y, c.z, 17, GetBarberCameraPed(), 7)
        local _, didHit, endCoords = GetShapeTestResult(handle)
        if not endCoords then return didHit end
        return didHit, endCoords.x, endCoords.y, endCoords.z
    end)
    if not ok or not (hit == true or hit == 1) or ex == nil then return false end
    local hx, hy, hz = ex - target.x, ey - target.y, ez - target.z
    local hitDist = math.sqrt(hx * hx + hy * hy + hz * hz)
    local safe = math.max(V.MIN_CAM_DIST, hitDist - V.WALL_PAD)
    if safe >= len then return false end
    local k = safe / len
    SetCamCoord(cam, target.x + dx * k, target.y + dy * k, target.z + dz * k)
    return true
end

V.threadRunning = false
function V.ensureThread()
    if V.threadRunning then return end
    V.threadRunning = true
    CreateThread(function()
        local last = GetGameTimer()
        while true do
            Wait(0)
            local now = GetGameTimer()
            local dt = V.clamp((now - last) / 1000.0, 0.0, 0.1)
            last = now
            local busy, camMoved = false, false
            local cam = BarberGetActiveCamera()
            if BarberActiveCam == 0 or not cam then
                V.stopAll('no_camera')
                break
            end

            local delta, rotating = V.holdAdvance(dt, now)
            if rotating then
                busy = true
                if delta ~= 0.0 then
                    if barberSeated() then
                        local applied = V.orbitApply(delta, V.SEAT_ORBIT_MAX)
                        if applied ~= 0.0 then
                            BarberOrbitActiveCamera(applied)
                            camMoved = true
                        else
                            V.hold.vel = 0.0 -- end of the allowed arc
                        end
                    else
                        local ped = GetBarberCameraPed()
                        if ped and ped ~= 0 and DoesEntityExist(ped) then
                            SetEntityHeading(ped, (GetEntityHeading(ped) + delta) % 360.0)
                        else
                            V.holdStop()
                            V.hold.vel = 0.0
                        end
                    end
                end
            end

            if V.zoom.target then
                local nextFov, zooming = V.zoomAdvance(dt, tonumber(GetCamFov(cam)) or V.zoom.target)
                nextFov = V.clamp(nextFov, V.FOV_MIN, V.FOV_MAX)
                Runtime.BarberViewFov, BarberCamFov = nextFov, nextFov
                SetCamFov(cam, nextFov)
                busy = busy or zooming
            end

            if V.move.pan ~= nil then
                local pan, lift, moving = V.moveAdvance(dt)
                if pan then
                    barberViewPanRatio = pan
                    barberViewLiftRatio = lift
                    camMoved = true
                end
                busy = busy or moving
            end

            if camMoved then
                -- rebuild from the (orbited) base so a pulled-in camera does not shrink the orbit radius for good
                UpdateBarberActiveCameraPosition()
                V.clampWorld()
            end

            if not busy then break end
        end
        V.threadRunning = false
    end)
end

local function ensureViewBase(ped)
    if Runtime.BarberViewPedHandle ~= ped then
        Runtime.BarberViewPedHandle = ped
        Runtime.BarberViewBaseHeading = GetEntityHeading(ped)
        Runtime.BarberViewFov = nil
    elseif Runtime.BarberViewBaseHeading == nil then
        Runtime.BarberViewBaseHeading = GetEntityHeading(ped)
    end
end

local function viewPed()
    local ped = GetBarberCameraPed()
    if not ped or ped == 0 or not DoesEntityExist(ped) then return nil end
    return ped
end

function V.rotateStart(dir, speed)
    local now = GetGameTimer()
    local coalesced = V.coalesced('rotate', now)
    local ped = viewPed()
    if not ped then return { ok = false, reason = "invalid_ped" } end
    if not BarberGetActiveCamera() then return { ok = false, reason = "no_camera" } end
    if (tonumber(dir) or 0) == 0 then return { ok = false, reason = "invalid_payload", field = "dir" } end
    barberViewTouched = true
    ensureViewBase(ped)
    V.holdStart(dir, speed, now)
    V.ensureThread()
    return { ok = true, throttled = coalesced or nil, speed = V.hold.speed, dir = V.hold.dir }
end

function V.rotateStop()
    V.holdStop()
    local ped = viewPed()
    return { ok = true, heading = ped and GetEntityHeading(ped) or nil }
end

function V.zoomCall(step)
    local cam = BarberGetActiveCamera()
    if not cam then return { ok = false, reason = "no_camera" } end
    barberViewTouched = true
    local coalesced = V.coalesced('zoom', GetGameTimer())
    local target = V.zoomStep(step, tonumber(GetCamFov(cam)) or Runtime.BarberViewFov)
    V.ensureThread()
    return { ok = true, throttled = coalesced or nil, fov = target, min = V.FOV_MIN, max = V.FOV_MAX }
end

function V.moveCall(dx, dy)
    if not BarberGetActiveCamera() then return { ok = false, reason = "no_camera" } end
    barberViewTouched = true
    local coalesced = V.coalesced('move', GetGameTimer())
    V.moveStep(dx, dy, barberViewPanRatio, barberViewLiftRatio)
    V.ensureThread()
    return { ok = true, throttled = coalesced or nil, pan = V.move.pan, lift = V.move.lift }
end

-- Releases every hold / eased target. Safe to call at any time (idempotent).
function BarberViewStopAll(reason)
    V.holdStop()
    V.hold.vel = 0.0
    V.zoom.target = nil
    V.move.pan, V.move.lift = nil, nil
    V.lastCall = {}
    V.orbit = 0.0
end
V.stopAll = BarberViewStopAll
-- BARBER VIEW INPUT END
