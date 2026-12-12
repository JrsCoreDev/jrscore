-- jrs_barber: state domain.
JRSBarber = JRSBarber or {}
JRSBarber.Client = JRSBarber.Client or {}
local Runtime = JRSBarber.Client

-- jrs_barber client core: MetaPed and overlay natives, barber camera, look capture and apply.
-- Shared globals (read by other files of this resource): BarberActiveCam, BarberActualAlbedo,
--   BarberApplyEyeColour, BarberChange, BarberClampEyeIndex, BarberDeepcopy, BarberEyeCount,
--   BarberGetComponentIndexByCategory, BarberGetMetaPedAssetGuids, BarberHairCache,
--   BarberKillCamera, BarberLight, BarberLightOff, BarberMoveCam, BarberOverlayLayers,
--   BarberPlaySound, BarberRefreshHeadFraming, BarberResolveEyeIndex, BarberSetEyeCache,
--   CaptureBarberHeadwear, CaptureCurrentJRSBarber, FocusBarberCameraCategory, GetHead,
--   HandleBarberViewControl, ReequipAllhairstyle, RemoveAllBarber, RestoreBarberHeadwear,
--   UpdateCustomhairstyle, UpdateOverlay, WaitForBarberAlbedo


-- Wait for the authoritative skin tone without allowing a failed callback to
-- freeze the barber forever. The fallback matches the server adapter defaults.
function WaitForBarberAlbedo(ped, timeoutMs)
    local deadline = GetGameTimer() + (tonumber(timeoutMs) or 5000)

    while BarberActualAlbedo == nil and GetGameTimer() < deadline do
        Wait(50)
    end

    local albedo = tonumber(BarberActualAlbedo)
    if not albedo or albedo == 0 then
        albedo = GetHashKey(IsPedMale(ped)
            and "mp_head_mr1_sc08_c0_000_ab"
            or "mp_head_fr1_sc08_c0_000_ab")
        BarberActualAlbedo = albedo
    end

    return albedo
end

