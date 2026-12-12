-- jrs_barber shared: category and preset labels (BarberLang).
-- Shared globals (read by other files of this resource): BarberLang

-- If BarberLang variable is not defined, define it as an empty table
BarberLang = BarberLang or {}

-- Define categories for barber and makeup
BarberLang.Categories = {
    -- Barber
    ["hair"] = (JRS_AR.text_c1aa08d330ce8ec6),
    ["hair_bonnet"] = (JRS_AR.text_9a51e83165ecac1a),
    ["beard"] = (JRS_AR.text_cdb238506239092e),
    ["beards_complete"] = (JRS_AR.text_d056f55ea295ad7d),
    ["beards_mustache"] = (JRS_AR.text_52a5318938812d39),
    ["beards_chops"] = (JRS_AR.text_b8435f38fb4029a9),
    ["beards_chin"] = (JRS_AR.text_37ae101043406a55),
    ["eyes"] = (JRS_AR.text_74092bfdaca1f35f),

    -- Makeup
    ["eyeliners"] = (JRS_AR.text_b15c9fd4ca3d082b),
    ["eyebrows"] = (JRS_AR.text_d4e320c0ef6e528b),
    ["scars"] = (JRS_AR.text_57d1c3c56a443f35),
    ["scars2"] = (JRS_AR.text_3e963ff9e2566b3a),
    ["scars3"] = (JRS_AR.text_ffab71daad3712f1),
    ["lipsticks"] = (JRS_AR.text_a3f82856d7fd12d1),
    ["acne"] = (JRS_AR.text_5caf2263b561e59a),
    ["shadows"] = (JRS_AR.text_09d719b0439fe3bd),
    ["beardstabble"] = (JRS_AR.text_24587f96dd51cc25),
    ["paintedmasks"] = (JRS_AR.text_089b0b2b39b55cf1),
    ["ageing"] = (JRS_AR.text_cffecf8240654121),
    ["blush"] = (JRS_AR.text_32c3c450a5fa05d0),
    ["blush2"] = (JRS_AR.text_cc8f0eaae7087c3e),
    ["complex"] = (JRS_AR.text_defa31b8907ae46e),
    ["disc"] = (JRS_AR.text_faaa9dde45880a4f),
    ["foundation"] = (JRS_AR.text_f2a9ddf5553e4b5b),
    ["freckles"] = (JRS_AR.text_72c4e529484756ef),
    ["grime"] = (JRS_AR.text_8133ce69f7763ce1),
    ["hairstabble"] = (JRS_AR.text_31df34445ea9029a),
    ["moles"] = (JRS_AR.text_c9aecec43739c04b),
    ["spots"] = (JRS_AR.text_e608be1edc59d7f1),
}

-- Category names follow the reader's language at the moment a menu is built
-- (client _U resolves against the local player's current language). The table
-- above stays as the English source and fallback.
function BarberLang.Label(cat)
    local id = tostring(cat)
    local key = 'barber_cat_' .. id
    local text = _U(key)
    if text ~= key then return text end
    return BarberLang.Categories[cat] or BarberLang.Categories[id] or id
end

-- Value label used by the eye-colour selector ("Colour 1", "Colour 2", ...).
BarberLang.EyeColourLabel = _U("barber_eye_colour")
