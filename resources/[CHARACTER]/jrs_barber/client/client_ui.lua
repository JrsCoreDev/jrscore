-- jrs_barber client: SendBarberNUIMessage and the OpenBarber export; the NUI page is owned directly.
-- Shared globals (read by other files of this resource): SendBarberNUIMessage

function SendBarberNUIMessage(payload)
    if type(payload) == 'table' then SendNUIMessage(payload) end
end

exports('OpenBarber', function()
    if type(OpenBarberSession) == 'function' then
        OpenBarberSession(nil, false)
        return true
    end
    return false
end)
