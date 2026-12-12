// jrs_barber swatch data: display colour (hex) for each engine tint / palette index.
// name / name_ar are tooltips only; tint and paletteId are what is sent to the game.
var BARBER_HAIR_COLOURS = [
    { id: 1,  name: "Jet Black",            name_ar: (globalThis.JRS_AR.text_ebd54cbce58c8c92),          hex: "#151515", tint0: 0,   tint1: 0,   tint2: 0 },
    { id: 2,  name: "Raven Black",          name_ar: (globalThis.JRS_AR.text_e8e351283b598ea0),         hex: "#211f1f", tint0: 1,   tint1: 1,   tint2: 1 },
    { id: 3,  name: "Dark Espresso",        name_ar: (globalThis.JRS_AR.text_8621f40eae2f42ca),       hex: "#2c1f19", tint0: 2,   tint1: 2,   tint2: 2 },
    { id: 4,  name: "Dark Chocolate",       name_ar: (globalThis.JRS_AR.text_3fa0cbd6d3d37e1b),     hex: "#38241a", tint0: 3,   tint1: 3,   tint2: 3 },
    { id: 5,  name: "Rich Chestnut",        name_ar: (globalThis.JRS_AR.text_10e80db916f84dd9),       hex: "#442b1d", tint0: 4,   tint1: 4,   tint2: 4 },
    { id: 6,  name: "Medium Brown",         name_ar: (globalThis.JRS_AR.text_510d8b84a6b67c46),          hex: "#533524", tint0: 5,   tint1: 5,   tint2: 5 },
    { id: 7,  name: "Cinnamon Brown",       name_ar: (globalThis.JRS_AR.text_baf6651068ff8b04),           hex: "#613c27", tint0: 6,   tint1: 6,   tint2: 6 },
    { id: 8,  name: "Light Ash Brown",      name_ar: (globalThis.JRS_AR.text_c3a0d8fad9aad6e4),     hex: "#6b4b35", tint0: 7,   tint1: 7,   tint2: 7 },
    { id: 9,  name: "Sandy Brown",          name_ar: (globalThis.JRS_AR.text_856c28ae84d79907),           hex: "#7a583e", tint0: 8,   tint1: 8,   tint2: 8 },
    { id: 16, name: "Deep Auburn",          name_ar: (globalThis.JRS_AR.text_e705cfea1ad980f0),        hex: "#491d15", tint0: 15,  tint1: 15,  tint2: 15 },
    { id: 17, name: "Dark Chestnut Red",    name_ar: (globalThis.JRS_AR.text_aaa6f206f4aaae6c),       hex: "#592217", tint0: 16,  tint1: 16,  tint2: 16 },
    { id: 18, name: "Irish Ginger",         name_ar: (globalThis.JRS_AR.text_88d7efcfe73680f7), hex: "#772d19", tint0: 17, tint1: 17, tint2: 17 },
    { id: 19, name: "Bright Copper",        name_ar: (globalThis.JRS_AR.text_ded7477339298e92),         hex: "#8c361b", tint0: 18,  tint1: 18,  tint2: 18 },
    { id: 20, name: "Strawberry Blonde",    name_ar: (globalThis.JRS_AR.text_94792955589881c8),        hex: "#a25336", tint0: 19,  tint1: 19,  tint2: 19 },
    { id: 10, name: "Dirty Blonde",         name_ar: (globalThis.JRS_AR.text_5aa517d3022dceaa),    hex: "#886948", tint0: 9,   tint1: 9,   tint2: 9 },
    { id: 11, name: "Honey Blonde",         name_ar: (globalThis.JRS_AR.text_665f8081d709c8c0),          hex: "#9c7a50", tint0: 10,  tint1: 10,  tint2: 10 },
    { id: 12, name: "Golden Blonde",        name_ar: (globalThis.JRS_AR.text_9a22986d900921b5),          hex: "#b4935e", tint0: 11,  tint1: 11,  tint2: 11 },
    { id: 13, name: "Sandy Blonde",         name_ar: (globalThis.JRS_AR.text_be7f4c7bea1fe270),          hex: "#c1a06c", tint0: 12,  tint1: 12,  tint2: 12 },
    { id: 14, name: "Light Natural Blonde", name_ar: (globalThis.JRS_AR.text_0d0fda49fcae4aa7),    hex: "#d3b47f", tint0: 13,  tint1: 13,  tint2: 13 },
    { id: 15, name: "Platinum Ash Blonde",  name_ar: (globalThis.JRS_AR.text_b374f835e032d812),       hex: "#ded0a5", tint0: 14,  tint1: 14,  tint2: 14 },
    { id: 22, name: "Charcoal Gray",        name_ar: (globalThis.JRS_AR.text_ba185c3ff12eb22d),         hex: "#363638", tint0: 148, tint1: 148, tint2: 148 },
    { id: 21, name: "Salt & Pepper",        name_ar: (globalThis.JRS_AR.text_0374abee0af38ec1), hex: "#444341", tint0: 145, tint1: 145, tint2: 145 },
    { id: 23, name: "Steel Gray",           name_ar: (globalThis.JRS_AR.text_c66092ae9ac084fa),       hex: "#5f5e63", tint0: 152, tint1: 152, tint2: 152 },
    { id: 24, name: "Silver Fox",           name_ar: (globalThis.JRS_AR.text_93cb2672544aff5f),           hex: "#858488", tint0: 156, tint1: 156, tint2: 156 },
    { id: 25, name: "Aged Gray",            name_ar: (globalThis.JRS_AR.text_98f45c77c44d1c77),         hex: "#ababaf", tint0: 160, tint1: 160, tint2: 160 },
    { id: 26, name: "Pure White",           name_ar: (globalThis.JRS_AR.text_8dc3d45ed6908661),          hex: "#dedee2", tint0: 161, tint1: 161, tint2: 161 }
];

