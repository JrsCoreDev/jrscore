-- @jrs_clothing assets are imported above in the manifest.  A restart of that
-- dependency can otherwise leave this resource with a nil catalog until the
-- next full server restart.
if type(ClothingAssets) ~= "table" then
    ClothingAssets = { male = {}, female = {} }
    print("^3[jrs_character] ClothingAssets was unavailable; using an empty fallback until the resource is restarted.^7")
end

ClothingAssets.male = type(ClothingAssets.male) == "table" and ClothingAssets.male or {}
ClothingAssets.female = type(ClothingAssets.female) == "table" and ClothingAssets.female or {}
