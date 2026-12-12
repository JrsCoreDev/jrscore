-- jrs_clothing shared: body component definitions used across client and server (ComponentsBody).
-- Each entry defines a component with category, ped type, multiplayer flag, hash name, and hash value
-- Shared globals (read by other files of this resource): ComponentsBody

ComponentsBody = {
    -- Male BODIES_UPPER
    { category_hashname = "BODIES_UPPER", ped_type = "male", is_multiplayer = true,  hashname = "CLOTHING_ITEM_M_TORSO_001", hash = 0x10000001 },
    { category_hashname = "BODIES_UPPER", ped_type = "male", is_multiplayer = true,  hashname = "CLOTHING_ITEM_M_TORSO_002", hash = 0x10000002 },
    { category_hashname = "BODIES_UPPER", ped_type = "male", is_multiplayer = true,  hashname = "CLOTHING_ITEM_M_TORSO_003", hash = 0x10000003 },
    { category_hashname = "BODIES_UPPER", ped_type = "male", is_multiplayer = true,  hashname = "CLOTHING_ITEM_M_TORSO_004", hash = 0x10000004 },
    { category_hashname = "BODIES_UPPER", ped_type = "male", is_multiplayer = true,  hashname = "CLOTHING_ITEM_M_TORSO_005", hash = 0x10000005 },
    { category_hashname = "BODIES_UPPER", ped_type = "male", is_multiplayer = false, hashname = "NPC_M_BODY_UPPER_01", hash = 0x20000001 },
    { category_hashname = "BODIES_UPPER", ped_type = "male", is_multiplayer = false, hashname = "NPC_M_BODY_UPPER_02", hash = 0x20000002 },

    -- Male BODIES_LOWER
    { category_hashname = "BODIES_LOWER", ped_type = "male", is_multiplayer = true,  hashname = "CLOTHING_ITEM_M_LEGS_001", hash = 0x11000001 },
    { category_hashname = "BODIES_LOWER", ped_type = "male", is_multiplayer = true,  hashname = "CLOTHING_ITEM_M_LEGS_002", hash = 0x11000002 },
    { category_hashname = "BODIES_LOWER", ped_type = "male", is_multiplayer = true,  hashname = "CLOTHING_ITEM_M_LEGS_003", hash = 0x11000003 },
    { category_hashname = "BODIES_LOWER", ped_type = "male", is_multiplayer = true,  hashname = "CLOTHING_ITEM_M_LEGS_004", hash = 0x11000004 },
    { category_hashname = "BODIES_LOWER", ped_type = "male", is_multiplayer = false, hashname = "NPC_M_BODY_LOWER_01", hash = 0x21000001 },

    -- Male heads
    { category_hashname = "heads", ped_type = "male", is_multiplayer = true, hashname = "HEAD_MALE_MP_001", hash = 0x12000001 },

    -- Male hair
    { category_hashname = "hair", ped_type = "male", is_multiplayer = true, hashname = "HAIR_MALE_MP_001", hash = 0x13000001 },

    -- Male teeth
    { category_hashname = "teeth", ped_type = "male", is_multiplayer = true, hashname = "TEETH_MALE_MP_001", hash = 0x14000001 },

    -- Male eyes
    { category_hashname = "eyes", ped_type = "male", is_multiplayer = true, hashname = "EYES_MALE_MP_001", hash = 0x15000001 },

    -- Female BODIES_UPPER
    { category_hashname = "BODIES_UPPER", ped_type = "female", is_multiplayer = true,  hashname = "CLOTHING_ITEM_F_TORSO_001", hash = 0x30000001 },
    { category_hashname = "BODIES_UPPER", ped_type = "female", is_multiplayer = true,  hashname = "CLOTHING_ITEM_F_TORSO_002", hash = 0x30000002 },
    { category_hashname = "BODIES_UPPER", ped_type = "female", is_multiplayer = true,  hashname = "CLOTHING_ITEM_F_TORSO_003", hash = 0x30000003 },
    { category_hashname = "BODIES_UPPER", ped_type = "female", is_multiplayer = true,  hashname = "CLOTHING_ITEM_F_TORSO_004", hash = 0x30000004 },
    { category_hashname = "BODIES_UPPER", ped_type = "female", is_multiplayer = true,  hashname = "CLOTHING_ITEM_F_TORSO_005", hash = 0x30000005 },
    { category_hashname = "BODIES_UPPER", ped_type = "female", is_multiplayer = false, hashname = "NPC_F_BODY_UPPER_01", hash = 0x40000001 },
    { category_hashname = "BODIES_UPPER", ped_type = "female", is_multiplayer = false, hashname = "NPC_F_BODY_UPPER_02", hash = 0x40000002 },

    -- Female BODIES_LOWER
    { category_hashname = "BODIES_LOWER", ped_type = "female", is_multiplayer = true,  hashname = "CLOTHING_ITEM_F_LEGS_001", hash = 0x31000001 },
    { category_hashname = "BODIES_LOWER", ped_type = "female", is_multiplayer = true,  hashname = "CLOTHING_ITEM_F_LEGS_002", hash = 0x31000002 },
    { category_hashname = "BODIES_LOWER", ped_type = "female", is_multiplayer = true,  hashname = "CLOTHING_ITEM_F_LEGS_003", hash = 0x31000003 },
    { category_hashname = "BODIES_LOWER", ped_type = "female", is_multiplayer = true,  hashname = "CLOTHING_ITEM_F_LEGS_004", hash = 0x31000004 },
    { category_hashname = "BODIES_LOWER", ped_type = "female", is_multiplayer = false, hashname = "NPC_F_BODY_LOWER_01", hash = 0x41000001 },

    -- Female heads
    { category_hashname = "heads", ped_type = "female", is_multiplayer = true, hashname = "HEAD_FEMALE_MP_001", hash = 0x32000001 },

    -- Female hair
    { category_hashname = "hair", ped_type = "female", is_multiplayer = true, hashname = "HAIR_FEMALE_MP_001", hash = 0x33000001 },

    -- Female teeth
    { category_hashname = "teeth", ped_type = "female", is_multiplayer = true, hashname = "TEETH_FEMALE_MP_001", hash = 0x34000001 },

    -- Female eyes
    { category_hashname = "eyes", ped_type = "female", is_multiplayer = true, hashname = "EYES_FEMALE_MP_001", hash = 0x35000001 },
}
