-- jrs_clothing: camera domain.
local Runtime = JRSClothing.Client

---- CAMERA ----
-- Dual-camera interpolation and body-focus destinations, matching the
-- character creator. Keep ClothingCamera as an alias to the active camera so
-- legacy clothing code can continue to use it safely.
Runtime.CamFov = 30.0
Runtime.BaseCamFov = 30.0
Runtime.ClothingCamera = nil
CurrentShopName = nil

local ClothingActiveCam = 0
Runtime.ClothingCam1 = nil
Runtime.ClothingCam2 = nil
Runtime.ClothingCurrentCamDestination = ""
Runtime.ClothingCamCoords = {}
Runtime.ClothingViewBaseHeading = nil
Runtime.ClothingViewFov = nil
Runtime.ClothingViewPedHandle = nil

local function GetClothingCameraPed()
    local ped = PlayerPedId()
    if not ped or ped == 0 or not DoesEntityExist(ped) then
        ped = PlayerPedId()
    end
    return ped
end

local function ClothingGetActiveCamera()
    if Runtime.ClothingCamera and DoesCamExist(Runtime.ClothingCamera) then return Runtime.ClothingCamera end
    if ClothingActiveCam == 1 and Runtime.ClothingCam1 and DoesCamExist(Runtime.ClothingCam1) then return Runtime.ClothingCam1 end
    if ClothingActiveCam == 2 and Runtime.ClothingCam2 and DoesCamExist(Runtime.ClothingCam2) then return Runtime.ClothingCam2 end
    return nil
end

local DEFAULT_CLOTHING_LATERAL_RATIO = 0.065
local clothingViewPanRatio = 0.0
local clothingViewLiftRatio = 0.0 -- eased camera move up/down (ratio of the camera distance)
local clothingCurrentRawCamCoords = nil
local clothingCurrentRawCamTarget = nil

local function ApplyClothingCameraLateralOffset(rawCoords, rawTarget)
    if not rawCoords or not rawTarget then return rawCoords, rawTarget end
    local fwd = rawTarget - rawCoords
    local fwdLen = math.sqrt(fwd.x * fwd.x + fwd.y * fwd.y)
    if fwdLen < 0.001 then return rawCoords, rawTarget end
    local dist = #(rawCoords - rawTarget)
    local totalRatio = DEFAULT_CLOTHING_LATERAL_RATIO + clothingViewPanRatio
    local lateralDist = dist * totalRatio
    local ux = fwd.x / fwdLen
    local uy = fwd.y / fwdLen
    local shiftX = -uy * lateralDist
    local shiftY = ux * lateralDist
    local shiftZ = dist * clothingViewLiftRatio
    local newCoords = vector3(rawCoords.x + shiftX, rawCoords.y + shiftY, rawCoords.z + shiftZ)
    local newTarget = vector3(rawTarget.x + shiftX, rawTarget.y + shiftY, rawTarget.z + shiftZ)
    return newCoords, newTarget
end

local function ResolveObstructionFreeCameraCoords(target, desiredCoords, ped, baseFov)
    if not target or not desiredCoords or not ped or ped == 0 or not DoesEntityExist(ped) then
        return desiredCoords, baseFov
    end

    -- Raycast flags: 1 = World/Map geometry, 16 = Objects/Props
    local ray = StartShapeTestRay(target.x, target.y, target.z, desiredCoords.x, desiredCoords.y, desiredCoords.z, 17, ped, 7)
    local _, hit, hitCoords, _, entityHit = GetShapeTestResult(ray)

    if hit ~= 0 and entityHit ~= ped then
        local dir = desiredCoords - target
        local totalDist = #(dir)
        local hitDist = #(hitCoords - target)

        if totalDist > 0.1 and hitDist < totalDist then
            local normDir = dir / totalDist
            -- Position camera 0.25 meters in front of the obstacle towards target
            local safeDist = math.max(0.65, hitDist - 0.25)
            local newCoords = target + (normDir * safeDist)

            -- Widen FOV proportionally so player is still completely in view
            local ratio = safeDist / totalDist
            local adjustedFov = math.min(65.0, (baseFov or 30.0) / math.max(0.65, ratio))
            return newCoords, adjustedFov
        end
    end

    return desiredCoords, baseFov
end

local function UpdateClothingActiveCameraPosition()
    local cam = ClothingGetActiveCamera()
    if not cam or not clothingCurrentRawCamCoords or not clothingCurrentRawCamTarget then return end
    local coords, target = ApplyClothingCameraLateralOffset(clothingCurrentRawCamCoords, clothingCurrentRawCamTarget)
    local ped = GetClothingCameraPed()
    coords, CamFov = ResolveObstructionFreeCameraCoords(target, coords, ped, Runtime.CamFov)
    SetCamCoord(cam, coords)
    PointCamAtCoord(cam, target)
    SetCamFov(cam, Runtime.CamFov)
end

-- Height the destinations were built at, per ped. Destinations are world
-- coords, so if the ped drops/rises after the build (teleport settle, fall
-- rescue) they must be rebuilt or the camera frames empty air.
local clothingCamBuiltZ = {}

local function ClothingBuildCameraDestinations(ped)
    if Runtime.ClothingCamCoords[ped] then
        local builtZ = clothingCamBuiltZ[ped]
        if not builtZ or math.abs(GetEntityCoords(ped).z - builtZ) <= 0.2 then return end
        Runtime.ClothingCamCoords[ped] = nil
    end
    clothingCamBuiltZ[ped] = GetEntityCoords(ped).z
    Runtime.ClothingCamCoords[ped] = {
        default = {
            -- Full body incl. boots and a strip of floor: the ped origin sits ~1m above the
            -- ground, so the old 0.15 target / 38 fov cut the feet off (looked 'floating').
            coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 2.7, 0.0),
            target = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, -0.12),
            fov = 44.0,
        },
        edit = {
            -- Full body incl. boots and a strip of floor: the ped origin sits ~1m above the
            -- ground, so the old 0.15 target / 38 fov cut the feet off (looked 'floating').
            coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 2.7, 0.0),
            target = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, -0.12),
            fov = 44.0,
        },
        Body = {
            -- Full body incl. boots and a strip of floor: the ped origin sits ~1m above the
            -- ground, so the old 0.15 target / 38 fov cut the feet off (looked 'floating').
            coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 2.7, 0.0),
            target = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, -0.12),
            fov = 44.0,
        },
        head = {
            coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 1.35, 0.68),
            target = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, 0.68),
            fov = 32.0,
        },
        facial = {
            coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.95, 0.62),
            target = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, 0.62),
            fov = 28.0,
        },
        upperbody = {
            coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 1.75, 0.2),
            target = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, 0.2),
            fov = 30.0,
        },
        lowerbody = {
            coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 1.75, -0.4),
            target = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, -0.4),
            fov = 30.0,
        },
        waist = {
            coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 1.6, -0.05),
            target = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, -0.05),
            fov = 28.0,
        },
        feet = {
            coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 1.5, -0.75),
            target = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, -0.75),
            fov = 28.0,
        },
        hands = {
            coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 1.6, 0.0),
            target = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, 0.0),
            fov = 30.0,
        },
    }
end

function Runtime.ClothingMoveCam(destination, data, tpcam)
    local ped = GetClothingCameraPed()
    if not ped or ped == 0 or not DoesEntityExist(ped) then return false end
    destination = tostring(destination or "Body")

    ClothingBuildCameraDestinations(ped)
    if destination == Runtime.ClothingCurrentCamDestination and ClothingGetActiveCamera() then
        return true
    end
    Runtime.ClothingCurrentCamDestination = destination

    local destinationData = Runtime.ClothingCamCoords[ped][destination]
    local coords, target, fov
    if destinationData then
        coords, target, fov = destinationData.coords, destinationData.target, destinationData.fov
    elseif type(data) == "table" and data.coords and data.target then
        coords, target, fov = data.coords, data.target, tonumber(data.fov) or 30.0
    else
        local fallback = Runtime.ClothingCamCoords[ped].default
        coords, target, fov = fallback.coords, fallback.target, fallback.fov
    end

    clothingCurrentRawCamCoords = coords
    clothingCurrentRawCamTarget = target
    coords, target = ApplyClothingCameraLateralOffset(coords, target)
    coords, fov = ResolveObstructionFreeCameraCoords(target, coords, ped, fov)

    Runtime.CamFov = tonumber(fov) or 30.0
    Runtime.BaseCamFov = Runtime.CamFov
    Runtime.ClothingViewFov = Runtime.CamFov

    if ClothingActiveCam == 0 then
        Runtime.ClothingCam1 = CreateCam("DEFAULT_SCRIPTED_CAMERA", true)
        SetCamCoord(Runtime.ClothingCam1, coords)
        PointCamAtCoord(Runtime.ClothingCam1, target)
        SetCamFov(Runtime.ClothingCam1, Runtime.CamFov)
        SetCamActive(Runtime.ClothingCam1, true)
        if not tpcam then
            RenderScriptCams(true, true, 1000, true, true)
        else
            RenderScriptCams(true, false, 0, true, true)
        end
        SetCamFocusDistance(Runtime.ClothingCam1, #(GetCamCoord(Runtime.ClothingCam1) - target))
        ClothingActiveCam = 1
        Runtime.ClothingCamera = Runtime.ClothingCam1
    else
        local from, to
        if ClothingActiveCam == 1 then
            if not Runtime.ClothingCam2 or not DoesCamExist(Runtime.ClothingCam2) then
                Runtime.ClothingCam2 = CreateCam("DEFAULT_SCRIPTED_CAMERA", true)
            end
            from, to = Runtime.ClothingCam1, Runtime.ClothingCam2
            ClothingActiveCam = 2
        else
            if not Runtime.ClothingCam1 or not DoesCamExist(Runtime.ClothingCam1) then
                Runtime.ClothingCam1 = CreateCam("DEFAULT_SCRIPTED_CAMERA", true)
            end
            from, to = Runtime.ClothingCam2, Runtime.ClothingCam1
            ClothingActiveCam = 1
        end

        SetCamCoord(to, coords)
        PointCamAtCoord(to, target)
        SetCamFov(to, Runtime.CamFov)
        if not tpcam then
            SetCamActiveWithInterp(to, from, 1000, true, true)
        else
            SetCamActive(to, true)
        end
        SetCamFocusDistance(to, #(GetCamCoord(to) - target))
        Runtime.ClothingCamera = to
    end

    TriggerEvent('jrs_hud:busy', 'jrs_clothing', true)
    DisplayRadar(false)
    return true
end

-- Legacy entry point used by the clothing menu builder. The character-style
-- camera owns positioning, so zoom/offset are intentionally ignored.
function camera(zoom, offset)
    return Runtime.ClothingMoveCam("Body")
end

function KillCamera(immediate)
    local ease = immediate ~= true
    local duration = immediate == true and 0 or 500
    RenderScriptCams(false, ease, duration, true, true)
    if Runtime.ClothingCam1 and DoesCamExist(Runtime.ClothingCam1) then DestroyCam(Runtime.ClothingCam1, true) end
    if Runtime.ClothingCam2 and DoesCamExist(Runtime.ClothingCam2) then DestroyCam(Runtime.ClothingCam2, true) end
    if Runtime.ClothingCamera and DoesCamExist(Runtime.ClothingCamera)
        and Runtime.ClothingCamera ~= Runtime.ClothingCam1 and Runtime.ClothingCamera ~= Runtime.ClothingCam2 then
        DestroyCam(Runtime.ClothingCamera, true)
    end
    TriggerEvent('jrs_hud:busy', 'jrs_clothing', false)
    pcall(DisplayHud, true)
    DisplayRadar(true)
    local ped = PlayerPedId()
    if ped and ped ~= 0 and DoesEntityExist(ped) then
        FreezeEntityPosition(ped, false)
    end
    ClothingActiveCam = 0
    Runtime.ClothingCam1 = nil
    Runtime.ClothingCam2 = nil
    Runtime.ClothingCamera = nil
    Runtime.ClothingCurrentCamDestination = ""
    Runtime.ClothingCamCoords = {}
    Runtime.ClothingViewBaseHeading = nil
    Runtime.ClothingViewFov = nil
    Runtime.ClothingViewPedHandle = nil
    clothingCurrentRawCamCoords = nil
    clothingCurrentRawCamTarget = nil
    clothingViewPanRatio = 0.0
    clothingViewLiftRatio = 0.0
    if type(ClothingViewStopAll) == 'function' then pcall(ClothingViewStopAll, 'kill_camera') end
    if type(ClothingPoseClear) == 'function' then pcall(ClothingPoseClear) end
    Runtime.CamFov = 30.0
    Runtime.BaseCamFov = 30.0
    CurrentShopName = nil
end

-- Fixed shop cameras are deliberately replaced by the same camera used by
-- jrs_character so every tailor behaves identically to the character creator.
function CreateFixedCamera(shopName)
    CurrentShopName = shopName
    return Runtime.ClothingMoveCam("Body")
end

local clothingCameraGroups = {
    head = "head", upper = "upperbody", lower = "lowerbody", feets = "feet",
    footwear = "feet", accs = "Body", accessories = "Body", weapons = "waist",
    skin = "Body", body = "Body"
}

local clothingFaceCategories = {
    masks = true, eyewear = true, face_props = true
}
local clothingHeadCategories = {
    hats = true, headwear = true, hat_accessories = true, masks_large = true,
    hair_accessories = true, jewelry_earrings = true
}
local clothingUpperCategories = {
    coats = true, shirts_full = true, lduvmjua_0x2b388a05 = true, nbtudvja_0x53b67599 = true,
    vests = true, suspenders = true, unionsuits_full = true, overalls_full = true,
    shirts_full_overpants = true, cloaks = true, overalls_modular_uppers = true,
    coats_closed = true, coats_heavy = true, ponchos = true, capes = true, shawls = true,
    corsets = true, chemises = true, armor = true, cnvfyaba_0xd7ae0d03 = true,
    gjrbmoma_0xcb39a6f4 = true, pnyvpusa_0x44f4c713 = true, ogoolgaa_0xecd61654 = true,
    gnuusvra_0x7024af8b = true, oacpqvda_0x41292b6f = true, ywkywwvb_0xe93b9f1b = true
}
local clothingLowerCategories = {
    pants = true, overalls_modular_lowers = true, dresses = true, skirts = true,
    unionsuit_legs = true, knickers = true, stockings = true, chaps = true,
    pants_accessories = true, aprons = true
}
local clothingFeetCategories = {
    boots = true, boot_accessories = true, spats = true, ankle_bindings = true
}
local clothingWaistCategories = {
    belts = true, belt_buckles = true, gunbelts = true, loadouts = true,
    holsters_right = true, holsters_left = true, holsters_center = true,
    holsters_crossdraw = true, holsters_knife = true, gunbelt_accs = true,
    holsters_quivers = true, ammo_pistols = true, coat_accessories = true, vest_accessories = true
}
local clothingHandCategories = {
    gloves = true, jewelry_rings = true, jewelry_rings_right = true, jewelry_rings_left = true,
    jewelry_bracelets = true, wrist_bindings = true, gauntlets = true
}

function Runtime.GetClothingCameraDestination(category, group)
    category = tostring(category or "")
    group = tostring(group or "")
    if clothingFaceCategories[category] then return "facial" end
    if clothingHeadCategories[category] then return "head" end
    if clothingFeetCategories[category] then return "feet" end
    if clothingWaistCategories[category] then return "waist" end
    if clothingHandCategories[category] then return "hands" end
    if clothingLowerCategories[category] then return "lowerbody" end
    if clothingUpperCategories[category] then return "upperbody" end
    if category == "outfits" or category == "satchels" or category == "satchel_straps" or category == "accessories" then
        return "Body"
    end
    return clothingCameraGroups[group] or clothingCameraGroups[category] or "Body"
end

function FocusClothingCameraCategory(category, group)
    Runtime.ClothingCurrentCamDestination = ""
    return Runtime.ClothingMoveCam(Runtime.GetClothingCameraDestination(category, group))
end

function HandleClothingViewControl(data)
    data = type(data) == "table" and data or {}
    local action = tostring(data.action or "")
    local focusTarget = tostring(data.target or "")
    local ped = GetClothingCameraPed()
    if not ped or ped == 0 or not DoesEntityExist(ped) then
        return { ok = false, reason = "invalid_ped" }
    end

    if Runtime.ClothingViewPedHandle ~= ped then
        Runtime.ClothingViewPedHandle = ped
        Runtime.ClothingViewBaseHeading = GetEntityHeading(ped)
        Runtime.ClothingViewFov = nil
    elseif Runtime.ClothingViewBaseHeading == nil then
        Runtime.ClothingViewBaseHeading = GetEntityHeading(ped)
    end

    local function applyFocus(destination)
        if not destination or destination == "" then return false end
        if ClothingView then ClothingView.dropTargets() end
        clothingViewLiftRatio = 0.0
        Runtime.ClothingCurrentCamDestination = ""
        Runtime.ClothingMoveCam(destination)
        local cam = ClothingGetActiveCamera()
        if cam then
            Runtime.ClothingViewFov = tonumber(GetCamFov(cam)) or Runtime.ClothingViewFov
            Runtime.CamFov = Runtime.ClothingViewFov or Runtime.CamFov
        end
        return true
    end

    local focusMap = {
        fullbody = "Body", body = "Body", head = "head", face = "facial",
        torso = "upperbody", upperbody = "upperbody", hands = "hands", waist = "waist",
        legs = "lowerbody", lowerbody = "lowerbody", boots = "feet", feet = "feet"
    }
    local downSequence = {
        head = "facial", facial = "upperbody", upperbody = "hands", hands = "waist",
        waist = "lowerbody", lowerbody = "feet", feet = "Body", Body = "lowerbody", [""] = "lowerbody"
    }
    local upSequence = {
        feet = "lowerbody", lowerbody = "waist", waist = "hands", hands = "upperbody",
        upperbody = "facial", facial = "head", head = "head", Body = "upperbody", [""] = "head"
    }

    if ClothingView and action ~= "focus" then ClothingView.dropTargets() end

    if action == "rotateLeft" or action == "rotateRight" then
        local step = 7.5
        local heading = GetEntityHeading(ped)
        heading = heading + (action == "rotateLeft" and step or -step)
        SetEntityHeading(ped, heading % 360.0)
    elseif action == "zoomIn" or action == "zoomOut" then
        local cam = ClothingGetActiveCamera()
        if cam then
            local current = tonumber(GetCamFov(cam)) or tonumber(Runtime.ClothingViewFov) or tonumber(Runtime.BaseCamFov) or 30.0
            local nextFov = current + (action == "zoomIn" and -1.5 or 1.5)
            nextFov = math.max(12.0, math.min(75.0, nextFov))
            Runtime.ClothingViewFov = nextFov
            Runtime.CamFov = nextFov
            SetCamFov(cam, nextFov)
            if Runtime.ClothingCam1 and DoesCamExist(Runtime.ClothingCam1) and cam ~= Runtime.ClothingCam1 then SetCamFov(Runtime.ClothingCam1, nextFov) end
            if Runtime.ClothingCam2 and DoesCamExist(Runtime.ClothingCam2) and cam ~= Runtime.ClothingCam2 then SetCamFov(Runtime.ClothingCam2, nextFov) end
        end
    elseif action == "moveDown" then
        applyFocus(downSequence[Runtime.ClothingCurrentCamDestination or ""] or "lowerbody")
    elseif action == "moveUp" then
        applyFocus(upSequence[Runtime.ClothingCurrentCamDestination or ""] or "head")
    elseif action == "focus" then
        local mapped = focusMap[string.lower(focusTarget)]
        if not mapped or not applyFocus(mapped) then
            return { ok = false, reason = "invalid_focus_target" }
        end
    elseif action == "panRight" then
        -- 0.007 per press was ~3cm on the body cam: buttons looked dead.
        clothingViewPanRatio = math.min(0.35, clothingViewPanRatio + 0.035)
        UpdateClothingActiveCameraPosition()
    elseif action == "panLeft" then
        clothingViewPanRatio = math.max(-0.35, clothingViewPanRatio - 0.035)
        UpdateClothingActiveCameraPosition()
    elseif action == "centerView" then
        clothingViewPanRatio = 0.0
        UpdateClothingActiveCameraPosition()
    elseif action == "reset" then
        clothingViewPanRatio = 0.0
        clothingViewLiftRatio = 0.0
        if Runtime.ClothingViewBaseHeading ~= nil then SetEntityHeading(ped, Runtime.ClothingViewBaseHeading) end
        applyFocus("Body")
        local cam = ClothingGetActiveCamera()
        if cam then
            local resetFov = tonumber(Runtime.BaseCamFov) or 30.0
            Runtime.ClothingViewFov = resetFov
            Runtime.CamFov = resetFov
            SetCamFov(cam, resetFov)
        end
    else
        return { ok = false, reason = "invalid_action" }
    end

    return {
        ok = true,
        heading = GetEntityHeading(ped),
        fov = Runtime.ClothingViewFov,
        current = Runtime.ClothingCurrentCamDestination
    }
end

-- ---------------------------------------------------------------------------
-- Eased hold-rotate / zoom / move (mouse-only controls, modelled on jrs_character's
-- creatorRotateStart / creatorZoom / creatorCameraMove).
--   ClothingView.holdStart(dir, speed, now)   rotate while refreshed; the 400 ms watchdog stops it
--   ClothingView.zoomStep(step, currentFov)   eased FOV target, clamped to FOV_MIN..FOV_MAX
--   ClothingView.moveStep(dx, dy, pan, lift)  eased pan (sideways) / lift (up-down), clamped
--   ClothingViewStopAll(reason)               releases everything (screen closed, camera killed, resource stop)
-- Driven by the NUI callbacks clothingRotateStart / clothingRotateStop / clothingZoom / clothingCameraMove.
-- ---------------------------------------------------------------------------
ClothingView = ClothingView or {}
do
    local V = ClothingView
    V.WATCHDOG_MS = 400
    V.MIN_INTERVAL_MS = 50
    V.DEG_PER_SEC = 90.0
    V.MIN_SPEED, V.MAX_SPEED = 0.1, 4.0
    V.FOV_MIN, V.FOV_MAX = 12.0, 75.0
    V.FOV_PER_STEP = 1.5
    V.PAN_PER_UNIT, V.PAN_MAX = 0.02, 0.35
    V.LIFT_PER_UNIT, V.LIFT_MAX = 0.02, 0.25
    V.hold = { active = false, dir = 1, speed = 1.0, beat = 0, vel = 0.0 }
    V.zoom = { target = nil }
    V.move = { pan = nil, lift = nil, panCur = 0.0, liftCur = 0.0 }
    V.lastCall = {}

    function V.clamp(v, lo, hi)
        v = tonumber(v) or lo
        if v ~= v then return lo end
        if v < lo then return lo end
        if v > hi then return hi end
        return v
    end

    function V.clampFov(fov) return V.clamp(fov, V.FOV_MIN, V.FOV_MAX) end

    -- true when this call is inside the coalescing window of the previous accepted one
    function V.coalesced(name, now, interval)
        local last = V.lastCall[name]
        if last and now - last < (interval or V.MIN_INTERVAL_MS) then return true end
        V.lastCall[name] = now
        return false
    end

    function V.holdStart(dir, speed, now)
        local h = V.hold
        h.dir = (tonumber(dir) or 1) < 0 and -1 or 1
        h.speed = V.clamp(speed or 1.0, V.MIN_SPEED, V.MAX_SPEED)
        h.beat = now
        h.active = true
        h.timedOut = nil
    end

    function V.holdStop() V.hold.active = false end

    -- Advances the rotation by dt seconds. Returns degrees to add and whether it is still running.
    -- The speed eases in/out (no jump); the watchdog ends a hold whose refresh stopped coming.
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

    function V.zoomStep(step, currentFov)
        step = math.floor(V.clamp(step, -3, 3) + 0.5)
        local base = V.zoom.target or tonumber(currentFov) or 30.0
        V.zoom.target = V.clampFov(base - step * V.FOV_PER_STEP)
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

    -- Forget eased zoom / move targets (a step-based view action or a focus change must not be undone by a stale target).
    function V.dropTargets()
        V.zoom.target = nil
        V.move.pan, V.move.lift = nil, nil
    end

    local function viewPed()
        local ped = GetClothingCameraPed()
        if not ped or ped == 0 or not DoesEntityExist(ped) then return nil end
        if Runtime.ClothingViewPedHandle ~= ped then
            Runtime.ClothingViewPedHandle = ped
            Runtime.ClothingViewBaseHeading = GetEntityHeading(ped)
            Runtime.ClothingViewFov = nil
        elseif Runtime.ClothingViewBaseHeading == nil then
            Runtime.ClothingViewBaseHeading = GetEntityHeading(ped)
        end
        return ped
    end
    V.ped = viewPed

    function V.hasCamera() return ClothingGetActiveCamera() ~= nil end
    function V.currentFov(cam) return tonumber(GetCamFov(cam)) or tonumber(Runtime.ClothingViewFov) or tonumber(Runtime.BaseCamFov) or 30.0 end
    function V.activeFov() local cam = ClothingGetActiveCamera(); return cam and V.currentFov(cam) or nil end
    function V.currentPan() return clothingViewPanRatio end
    function V.currentLift() return clothingViewLiftRatio end

    local function applyFov(cam, fov)
        Runtime.ClothingViewFov = fov
        Runtime.CamFov = fov
        SetCamFov(cam, fov)
        if Runtime.ClothingCam1 and DoesCamExist(Runtime.ClothingCam1) and cam ~= Runtime.ClothingCam1 then SetCamFov(Runtime.ClothingCam1, fov) end
        if Runtime.ClothingCam2 and DoesCamExist(Runtime.ClothingCam2) and cam ~= Runtime.ClothingCam2 then SetCamFov(Runtime.ClothingCam2, fov) end
    end

    local function screenOpen()
        return type(ClothingUi) == 'table' and (ClothingUi.list == true or ClothingUi.editor == true or ClothingUi.wearable == true)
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
                local busy = false
                if not screenOpen() then
                    V.stopAll('screen_closed')
                    break
                end

                local delta, rotating = V.holdAdvance(dt, now)
                if rotating then
                    busy = true
                    local ped = viewPed()
                    if ped then
                        if delta ~= 0.0 then SetEntityHeading(ped, (GetEntityHeading(ped) + delta) % 360.0) end
                    else
                        V.holdStop()
                        V.hold.vel = 0.0
                    end
                end

                if V.zoom.target then
                    local cam = ClothingGetActiveCamera()
                    if cam then
                        local nextFov, zooming = V.zoomAdvance(dt, V.currentFov(cam))
                        applyFov(cam, V.clampFov(nextFov))
                        busy = busy or zooming
                    else
                        V.zoom.target = nil
                    end
                end

                if V.move.pan ~= nil then
                    local pan, lift, moving = V.moveAdvance(dt)
                    if pan then
                        clothingViewPanRatio = pan
                        clothingViewLiftRatio = lift
                        UpdateClothingActiveCameraPosition()
                    end
                    busy = busy or moving
                end

                if not busy then break end
            end
            V.threadRunning = false
        end)
    end

    -- Releases every hold / eased target. Idempotent; the camera itself is left where it is.
    function V.stopAll(reason)
        V.holdStop()
        V.hold.vel = 0.0
        V.dropTargets()
        V.lastCall = {}
    end
end

function ClothingViewStopAll(reason)
    ClothingView.stopAll(reason)
end

function PlaySound(action, soundset)
    PlaySoundFrontend(action, soundset, true, 0)
end

local lastanim = 0
function ChangeClothesAnim()
    RequestAnimDict("script_common@tailor_shop@camp")
    local animDeadline = GetGameTimer() + 3000
    while not HasAnimDictLoaded("script_common@tailor_shop@camp") and GetGameTimer() < animDeadline do
        Citizen.Wait(0)
    end
    if not HasAnimDictLoaded("script_common@tailor_shop@camp") then return false end
    local anim = { "shoulder_roll_double", "adjust", "checkout_boot_left", "checkout_boot_right", "checkout_gloves_both",
        "checkout_pants_v1", "checkout_v3", "checkout_side", "shoulder_roll", "checkout_v2", "new_look",
        "checkout_right_glove", "new_look_v1", "checkout_v1", "different_fit" }
    local selectedanim = math.random(1, #anim)
    lastanim = selectedanim
    repeat selectedanim = math.random(1, #anim) until selectedanim ~= lastanim
    local timer = GetAnimDuration("script_common@tailor_shop@camp", anim[selectedanim])
    if CreatorLight == false then
        return
    end
    TaskPlayAnim(PlayerPedId(), "script_common@tailor_shop@camp", anim[selectedanim], 1.0, 1.0, -1, 0, 0, 0, 0, 0)
    Wait(timer * 1000 * 2)
    return true
end

local lastidle = 0
function IdleAnim()
    local ped = PlayerPedId()
    if OutfitMenuOpen == false then return end
    RequestAnimDict("script_common@tailor_shop@camp")
    local animDeadline = GetGameTimer() + 3000
    while not HasAnimDictLoaded("script_common@tailor_shop@camp") and GetGameTimer() < animDeadline do
        Citizen.Wait(0)
    end
    if not HasAnimDictLoaded("script_common@tailor_shop@camp") then return false end
    local idle = { "idle_v1", "idle_v2", "idle" }
    local selectedidle = math.random(1, #idle)
    lastidle = selectedidle
    repeat selectedidle = math.random(1, #idle) until selectedidle ~= lastidle
    local timer = GetAnimDuration("script_common@tailor_shop@camp", idle[selectedidle])
    if CreatorLight == false then
        return
    end
    TaskPlayAnim(ped, "script_common@tailor_shop@camp", idle[selectedidle], 1.0, 1.0, -1, 0, 0, 0, 0, 0)
    Wait(timer * 1000 * 2)
    return true
end

lamp = nil
lamp2 = nil
CreatorLight = false

-- Direct dynamic player lighting matching jrs_pets / jrs_pedmenu showcase preview.
-- Draws omnidirectional and front-key light directly on the player ped every tick
-- without attaching physical prop objects or casting harsh downward shadows.
local function drawClothingPetsStyleLight(ped)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return end
    local cfg = ClothingConfig and ClothingConfig.Lighting or {}
    if cfg.enabled == false then return end

    local color = cfg.color or { r = 255, g = 248, b = 240 }
    local r = tonumber(color.r) or 255
    local g = tonumber(color.g) or 248
    local b = tonumber(color.b) or 240
    local intensity = tonumber(cfg.intensity) or 7.5
    local frontIntensity = tonumber(cfg.frontIntensity) or 6.5
    local lowerIntensity = tonumber(cfg.lowerIntensity) or 5.5
    local range = tonumber(cfg.range) or 6.5
    local heightOffset = tonumber(cfg.heightOffset) or 0.85
    local frontOffset = tonumber(cfg.frontOffset) or 0.9

    local coords = GetEntityCoords(ped)

    -- 1. Main dynamic studio light on player (ambient fill)
    if intensity and intensity > 0.0 then
        if type(DrawLightWithRange) == "function" then
            DrawLightWithRange(coords.x, coords.y, coords.z + heightOffset, r, g, b, range, intensity)
        elseif type(DrawSpotLight) == "function" then
            DrawSpotLight(coords.x, coords.y, coords.z + heightOffset + 1.2, 0.0, 0.0, -1.0, r, g, b, range + 1.0, intensity, 8.0, range, 1.0)
        else
            Citizen.InvokeNative(0xD2D9E04C0DF927F4, coords.x, coords.y, coords.z + heightOffset, r, g, b, range, intensity)
        end
    end

    -- 2. Direct front key light: illuminates face, hat, chest, vest, and coat
    if frontIntensity and frontIntensity > 0.0 and frontOffset and frontOffset > 0.0 then
        local frontCoords = GetOffsetFromEntityInWorldCoords(ped, 0.0, frontOffset, heightOffset + 0.15)
        if type(DrawLightWithRange) == "function" then
            DrawLightWithRange(frontCoords.x, frontCoords.y, frontCoords.z, r, g, b, range, frontIntensity)
        elseif type(DrawSpotLight) == "function" then
            DrawSpotLight(frontCoords.x, frontCoords.y, frontCoords.z + 0.5, 0.0, 0.0, -1.0, r, g, b, range + 1.0, frontIntensity, 8.0, range, 1.0)
        else
            Citizen.InvokeNative(0xD2D9E04C0DF927F4, frontCoords.x, frontCoords.y, frontCoords.z, r, g, b, range, frontIntensity)
        end
    end

    -- 3. Lower body fill light: illuminates waist, chaps, pants, skirts, holsters, and boots
    if lowerIntensity and lowerIntensity > 0.0 and frontOffset and frontOffset > 0.0 then
        local lowerCoords = GetOffsetFromEntityInWorldCoords(ped, 0.0, frontOffset, -0.25)
        if type(DrawLightWithRange) == "function" then
            DrawLightWithRange(lowerCoords.x, lowerCoords.y, lowerCoords.z, r, g, b, range, lowerIntensity)
        elseif type(DrawSpotLight) == "function" then
            DrawSpotLight(lowerCoords.x, lowerCoords.y, lowerCoords.z + 0.5, 0.0, 0.0, -1.0, r, g, b, range + 1.0, lowerIntensity, 8.0, range, 1.0)
        else
            Citizen.InvokeNative(0xD2D9E04C0DF927F4, lowerCoords.x, lowerCoords.y, lowerCoords.z, r, g, b, range, lowerIntensity)
        end
    end
end

function Light()
    Citizen.CreateThread(function()
        if CreatorLight == true then return end
        CreatorLight = true

        local nextCamCheck = 0
        while CreatorLight == true do
            local ped = PlayerPedId()
            drawClothingPetsStyleLight(ped)
            if GetGameTimer() >= nextCamCheck then
                nextCamCheck = GetGameTimer() + 500
                local builtZ = clothingCamBuiltZ[ped]
                if builtZ and ClothingGetActiveCamera()
                    and math.abs(GetEntityCoords(ped).z - builtZ) > 0.2 then
                    local current = Runtime.ClothingCurrentCamDestination ~= "" and Runtime.ClothingCurrentCamDestination or "Body"
                    Runtime.ClothingCurrentCamDestination = ""
                    Runtime.ClothingMoveCam(current, nil, true)
                end
            end
            Wait(0)
        end
    end)
end

AddEventHandler("onResourceStop", function(resource)
    if resource ~= GetCurrentResourceName() then return end
    Runtime.ClothingRoomResourceStopping = true
    SetNuiFocus(false, false) -- per-resource focus: always safe (covers the F1 menu)
    SetNuiFocusKeepInput(false)
    pcall(function() SendNUIMessage({ type = 'forceClose' }) end)
    -- Only undo what this resource did. Doing it for every player knocked
    -- riders off horses and unfroze peds held by other scripts (jail, cuffs).
    local inClothingSession = CreatorLight == true or ClothingActiveCam ~= 0
        or ClothingUi.list or ClothingUi.editor or ClothingUi.wearable
        or Runtime.ClothingRoomState.active or Runtime.ClothingRoomState.transition
    ClothingUi.list, ClothingUi.editor, ClothingUi.wearable = false, false, false
    CancelClothingEdits()
    if not inClothingSession then return end
    KillCamera()
    ClearPedTasksImmediately(PlayerPedId())
    if lamp and DoesEntityExist(lamp) then DeleteObject(lamp) end
    if lamp2 and DoesEntityExist(lamp2) then DeleteObject(lamp2) end
    lamp, lamp2 = nil, nil
    if LeaveClothingFittingRoom then LeaveClothingFittingRoom() end
end)

Runtime.Wearable = {}


