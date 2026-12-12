const CONFIG = {
    SERVER_NAME: "jrs_core",
    SERVER_DESCRIPTION: "",
    SERVER_WARNING: "YOUR STORY BEGINS ON THE AMERICAN FRONTIER",
    SERVER_WARNING_AR: "قصتك تبدأ على حدود الغرب الأمريكي",
    ENABLE_SERVER_LOGO: false,
    // false = no big jrs_core in the centre at start (the video has the logo burned in).
    SHOW_INTRO_NAME: false,
    SERVER_LOGO: "logo.png",

    INITIAL_REVEAL_DURATION: 5000,

    MUSIC: {
        ENABLE: false,
        // Master audio controls stay available even when music itself is disabled.
        ENABLE_CONTROLS: true,
        // Starting volume (0-100) for music and video audio; players change it with the slider.
        VOLUME: 40,
        AUTO_PLAY: true,
        MUSIC_LIST: [
            {
                TITLE: "",
                NAME: "rdrmusic.mp3",
            },
        ],
    },

    VIDEO: {
        ENABLE: true,
        // Video filename relative to assets/videos/.
        VIDEO: "jrs_loading.mp4",
        MUTE_VIDEO: false,
        // Title cards shown while the video time is inside [START, END) seconds.
        // STYLE: "center" or "lower". Cues are placed on the clip's scene cuts.
        TITLES: {
            ENABLE: false, // logo is burned into jrs_loading.mp4; cues were timed for season4.mp4
            CUES: [
                { START: 2.05, END: 4.4, STYLE: "center", TITLE: "jrs_core" },
                { START: 6.55, END: 9.2, STYLE: "center", KICKER: "THE FRONTIER RETURNS", TITLE: "SEASON 4", SUB_AR: "الموسم الرابع" },
                { START: 14.0, END: 19.6, STYLE: "center", KICKER: "WELCOME TO", TITLE: "jrs_core", SUB: "SEASON IV", SUB_AR: "jrs_core · الموسم الرابع" },
                { START: 20.0, END: 24.6, STYLE: "lower", TITLE: "jrs_core", SUB: "SEASON 4" },
            ],
        },
    },

    IMAGES: {
        ENABLE_SLIDER: false,
        SLIDER_DURATION: 10000,
        ENABLE_OVERLAY: true,
        OVERLAY_FRAME_DURATION: 80,
        ENABLE_BORDER_IMAGE: true,
        IMAGE_LIST: [
            { NAME: "jrs_golden_trail.jpg" },
            { NAME: "jrs_lantern_rider.jpg" },
            { NAME: "jrs_moonlit_bridge.jpg" },
            { NAME: "jrs_snowbound_rider.jpg" },
            { NAME: "jrs_night_traveler.jpg" },
            { NAME: "jrs_sunset_ride.jpg" },
            { NAME: "jrs_frontier_portrait.jpg" },
            { NAME: "jrs_open_frontier.jpg" },
        ],
    },

    USER_CARD: {
        ENABLE: true,
    },

    SOCIALS: {
        DISCORD: {
            ENABLE: true,
            LABEL: "DISCORD",
            URL: "https://discord.gg/AXaxWN5S",
            GLYPH: "D",
        },
        YOUTUBE: {
            ENABLE: true,
            LABEL: "YOUTUBE",
            URL: "https://www.youtube.com/@Jrs799",
            GLYPH: "▶",
        },
        WEBSITE: {
            ENABLE: true,
            LABEL: "WEBSITE",
            URL: "https://www.youtube.com/@Jrs799",
            GLYPH: "◎",
        },
    },

    TRANSLATIONS: {
        MUSIC_CONTROLS: {
            BTN_PREVIOUS: '<span class="control-glyph">⏮</span>',
            BTN_NEXT: '<span class="control-glyph">⏭</span>',
            BTN_PLAY: '<svg class="ctl-icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M8 5.5v13a1 1 0 0 0 1.5.86l10.2-6.5a1 1 0 0 0 0-1.72L9.5 4.64A1 1 0 0 0 8 5.5z"/></svg>',
            BTN_PAUSE: '<svg class="ctl-icon" viewBox="0 0 24 24" aria-hidden="true"><rect x="6" y="5" width="4.2" height="14" rx="1.4"/><rect x="13.8" y="5" width="4.2" height="14" rx="1.4"/></svg>',
            BTN_MUTE: '<svg class="ctl-icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M4 9.5h3.2L12 5.6v12.8L7.2 14.5H4z"/><path class="ctl-stroke" d="M15.5 9.2a4 4 0 0 1 0 5.6M18 6.8a7.4 7.4 0 0 1 0 10.4"/></svg>',
            BTN_UNMUTE: '<svg class="ctl-icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M4 9.5h3.2L12 5.6v12.8L7.2 14.5H4z"/><path class="ctl-stroke" d="M16 9.5l5 5M21 9.5l-5 5"/></svg>',
            BTN_FAVORITE_ADD: '<span class="control-glyph">☆</span>',
            BTN_FAVORITE_REMOVE: '<span class="control-glyph">★</span>',
        },
        INFO_BUTTONS: {
            BTN_TEAM: '<span class="info-symbol">♟</span><span>TEAM</span>',
            BTN_HINTS: '<span class="info-symbol">✦</span><span>HINTS</span>',
            BTN_NEWS: '<span class="info-symbol">▤</span><span>NEWS</span>',
            BTN_RULES: '<span class="info-symbol">★</span><span>RULES</span>',
        },
        INFO_BUTTONS_AR: {
            BTN_TEAM: '<span class="info-symbol">♟</span><span>الفريق</span>',
            BTN_HINTS: '<span class="info-symbol">✦</span><span>إرشادات</span>',
            BTN_NEWS: '<span class="info-symbol">▤</span><span>الأخبار</span>',
            BTN_RULES: '<span class="info-symbol">★</span><span>القوانين</span>',
        },
    },
};

export default CONFIG;
