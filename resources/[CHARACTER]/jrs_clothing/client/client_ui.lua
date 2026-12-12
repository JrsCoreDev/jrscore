-- jrs_clothing client: SendClothingNUIMessage (adds the active language to every NUI message).
-- Shared globals (read by other files of this resource): SendClothingNUIMessage

function SendClothingNUIMessage(payload)
    if type(payload) == 'table' and payload.language == nil then
        pcall(function()
            payload.language = exports.jrs_core:GetLanguage()
        end)
    end
    SendNUIMessage(payload)
end

exports('OpenClothing', function()
    if OpenOutfitListMenu then
        OpenOutfitListMenu(true)
        return true
    end
    return false
end)
