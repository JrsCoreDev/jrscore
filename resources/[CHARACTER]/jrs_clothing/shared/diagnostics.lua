-- Single gated diagnostic helper (client and server). Silent unless ClothingConfig.Debug is true.
function JRSClothingDebug(fmt, ...)
    if not ClothingConfig.Debug then return end
    print(('[jrs_clothing] ' .. tostring(fmt)):format(...))
end
