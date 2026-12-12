// jrs_core Character Creator - Arabic translation
// Same shape as en.js. Anything missing here falls back to English through
// locale-helper.js, so a key added to en.js never shows as a raw path.
const Locale_ar = {
    // Language step (character screen)
    language: {
        title: "اختر لغتك",
        change: "اللغة",
        confirm: "متابعة",
    },

    // General UI
    ui: {
        cancel: "إلغاء",
        accept: "موافق",
        save: "حفظ",
        back: "رجوع",
        continue: "متابعة",
        delete: "حذف",
        create: "إنشاء",
        edit: "تعديل",
        close: "إغلاق",
        reset: "إعادة ضبط",
        confirm: "تأكيد",
        yes: "نعم",
        no: "لا",
        play: "العب",
        spawn: "دخول",
        loading: "جارٍ التحميل...",
        style: "النمط",
        colour: "اللون",
        variation: "التنويع",
        advanced: "خيارات متقدمة",
    },

    // Character Selection
    charSelect: {
        title: "قائمة اختيار الشخصية",
        createNew: "إنشاء شخصية جديدة",
        selectCharacter: "اختيار الشخصية",
        deleteWarning: "تحذير!",
        deleteMessage: "هل أنت متأكد من حذف هذه الشخصية؟",
        cancelDeletion: "إلغاء",
        confirmDeletion: "حذف",
        characterInfo: "معلومات الشخصية",
        sex: "الجنس",
        male: "ذكر",
        female: "أنثى",
        lore: "قصة الشخصية",
        birthday: "تاريخ الميلاد",
        day: "اليوم",
        month: "الشهر",
        year: "السنة",
        noLore: "لا توجد قصة",
    },

    // Flat character selection details & UI keys
    character_money: "نقود",
    character_gold: "ذهب",
    character_dirty_money: "أموال قذرة",
    character_characters: "الشخصيات",
    character_job: "الوظيفة",
    character_last_location: "آخر موقع",
    character_date_of_birth: "تاريخ الميلاد",
    character_age: "العمر",
    character_height: "الطول",
    character_unemployed: "عاطـل",
    character_unknown: "غير معروف",
    character_char_name: "اسم الشخصية",
    character_character: "الشخصية",
    character_edit_appearance: "تعديل المظهر",
    character_view_controls: "أزرار العرض",
    character_next: "التالي",
    character_back: "رجوع",

    // Character Creation
    charCreation: {
        title: "إنشاء شخصية",
        editTitle: "تعديل الشخصية",
        firstname: "الاسم الأول",
        lastname: "اسم العائلة",
        characterLore: "قصة الشخصية...",
        playAsAPed: "اللعب بشخصية جاهزة",
        selectPed: "اختيار الشخصية الجاهزة",
        cancelCreation: "إلغاء الإنشاء",
        cancelWarning: "ستفقد كل التغييرات، هل أنت متأكد؟",
        cancelStop: "إلغاء",
        confirmStop: "متابعة",
        birthDay: "اليوم...",
        birthMonth: "الشهر...",
        birthYear: "السنة...",
    },

    // Appearance Editor
    appearance: {
        title: "تعديل المظهر",
        globalSettings: "الإعدادات العامة",
        skinSettings: "إعدادات البشرة",
        eyeSettings: "إعدادات العينين",
        height: "الطول",
        headSize: "حجم الرأس",
        body: "الجسم",
        waist: "الخصر",
        legs: "الساقان",
        upperBody: "الجزء العلوي",
        lowerBody: "الجزء السفلي",
        teeth: "الأسنان",
        eyes: "العينان",
        skinColour: "لون البشرة",
        eyeColour: "لون العينين",
        cancel: "إلغاء",
        undress: "خلع الملابس",
        reset: "إعادة ضبط",
        resetWarning: "هل أنت متأكد من إعادة ضبط كل التغييرات؟",
        resetConfirm: "إعادة ضبط",
        resetCancel: "إلغاء",
    },

    // Outfit Menu
    outfit: {
        title: "الزي",
        myOutfit: "زيّي",
        createOutfit: "إنشاء زي جديد",
        mannequinOutfit: "إنشاء زي باستخدام المجسّم",
        clothes: "الملابس",
        skin: "البشرة",
        saveOutfit: "حفظ",
        backToList: "العودة للقائمة",
    },

    // Variation Menu
    variation: {
        title: "إعدادات التنويع",
        cameraTitle: "موضع الكاميرا",
        tintSettings: "إعدادات الصبغة/اللون",
        opacity: "الشفافية",
        palette: "لوحة الألوان",
    },

    // Spawn Menu
    spawn: {
        title: "اختر مكان الظهور",
        spawn: "دخول",
    },

    // Camera
    camera: {
        title: "موضع الكاميرا",
        zoom: "التقريب (Z)",
        rotation: "الدوران (R)",
    },

    // Body Parts and Facial Features
    bodyParts: {
        head: "الرأس",
        headShape: "شكل الرأس",
        headWidth: "عرض الرأس",
        faceWidth: "عرض الوجه",
        faceDepth: "عمق الوجه",
        foreheadSize: "حجم الجبهة",

        neck: "الرقبة",
        neckWidth: "عرض الرقبة",
        neckDepth: "عمق الرقبة",

        eyes: "العينان",
        eyesDepth: "عمق العينين",
        eyesAngle: "زاوية العينين",
        eyesDistance: "المسافة بين العينين",
        eyesHeight: "ارتفاع العينين",

        eyebrows: "الحاجبان",
        browsHeight: "ارتفاع الحاجبين",
        browsWidth: "عرض الحاجبين",
        browsDepth: "عمق الحاجبين",

        eyelid: "الجفن",
        eyelidHeight: "ارتفاع الجفن",
        eyelidWidth: "عرض الجفن",
        eyelidLeftOpen: "فتح/إغلاق الجفن الأيسر",
        eyelidRightOpen: "فتح/إغلاق الجفن الأيمن",

        ears: "الأذنان",
        earsWidth: "عرض الأذنين",
        earsAngle: "زاوية الأذنين",
        earsHeight: "ارتفاع الأذنين",
        earsDepth: "عمق الأذنين",

        cheekbone: "عظمة الخد",
        cheekboneHeight: "ارتفاع عظمة الخد",
        cheekboneWidth: "عرض عظمة الخد",
        cheekboneDepth: "عمق عظمة الخد",

        jaw: "الفك",
        jawHeight: "ارتفاع الفك",
        jawWidth: "عرض الفك",
        jawDepth: "عمق الفك",

        chin: "الذقن",
        chinHeight: "ارتفاع الذقن",
        chinWidth: "عرض الذقن",
        chinDepth: "عمق الذقن",

        nose: "الأنف",
        noseWidth: "عرض الأنف",
        noseSize: "حجم الأنف",
        noseHeight: "ارتفاع الأنف",
        noseAngle: "زاوية الأنف",
        noseCurvature: "انحناء الأنف",
        noseDistance: "بروز الأنف",

        mouth: "الفم",
        mouthWidth: "عرض الفم",
        mouthDepth: "عمق الفم",
        mouthX: "موضع الفم الأفقي",
        mouthY: "موضع الفم العمودي",

        lips: "الشفتان",
        lipUpperHeight: "ارتفاع الشفة العليا",
        lipUpperWidth: "عرض الشفة العليا",
        lipUpperDepth: "عمق الشفة العليا",
        lipLowerHeight: "ارتفاع الشفة السفلى",
        lipLowerWidth: "عرض الشفة السفلى",
        lipLowerDepth: "عمق الشفة السفلى",

        mouthCorner: "زوايا الفم",
        mouthCornerLeftWidth: "عرض الزاوية اليسرى",
        mouthCornerRightWidth: "عرض الزاوية اليمنى",
        mouthCornerLeftDepth: "عمق الزاوية اليسرى",
        mouthCornerRightDepth: "عمق الزاوية اليمنى",
        mouthCornerLeftHeight: "ارتفاع الزاوية اليسرى",
        mouthCornerRightHeight: "ارتفاع الزاوية اليمنى",

        shoulders: "الكتفان",
        shouldersSize: "حجم الكتفين",
        shouldersThickness: "سماكة الكتفين",
        backMuscles: "عضلات الظهر",

        arms: "الذراعان",
        armsSize: "حجم الذراعين",

        chest: "الصدر",
        chestSize: "حجم الصدر",

        waist: "الخصر",
        waistWidth: "عرض الخصر",

        hips: "الوركان",
        hipsSize: "حجم الوركين",

        legs: "الساقان",
        thightsSize: "حجم الفخذين",
        calvesSize: "حجم الساقين",
    },

    // Measurement Descriptors
    descriptors: {
        narrow: "ضيّق",
        wide: "واسع",
        large: "كبير",
        small: "صغير",
        high: "مرتفع",
        low: "منخفض",
        left: "يسار",
        right: "يمين",
        up: "أعلى",
        down: "أسفل",
        open: "مفتوح",
        close: "مغلق",
        far: "بعيد",
        near: "قريب",
        extruded: "بارز",
        retracted: "غائر",
        raised: "مرفوع",
        lowered: "منخفض",
        detached: "منفصل",
        stuck: "ملتصق",
    },

    // Categories (Barber and Makeup)
    categories: {
        hair: "الشعر",
        hairBonnet: "غطاء الشعر",
        beard: "اللحية",
        beardComplete: "لحية كاملة",
        beardMustache: "الشارب",
        beardChops: "السوالف",
        beardChin: "شعر الذقن",
        eyeliners: "كحل العينين",
        eyebrows: "الحاجبان",
        scars: "ندوب 1",
        scars2: "ندوب 2",
        scars3: "ندوب 3",
        lipsticks: "أحمر الشفاه",
        acne: "حبّ الشباب",
        shadows: "ظلال العيون",
        beardStabble: "لحية خفيفة",
        paintedMasks: "أقنعة مرسومة",
        ageing: "علامات التقدّم في السن",
        blush: "أحمر الخدود",
        blush2: "أحمر الخدود 2",
        complex: "لون البشرة",
        disc: "تصبّغات",
        foundation: "كريم الأساس",
        freckles: "النمش",
        grime: "الأوساخ",
        hairStabble: "شعر خفيف",
        moles: "الشامات",
        spots: "البقع",
    },

    // Notifications and Warnings
    notifications: {
        pedWarning: "أنت تستخدم شخصية جاهزة، وستحتاج إلى تخصيص تسريحة الشعر والملابس بشكل منفصل. لن تتوفر تفاصيل المكياج والبشرة.",
        characterCreated: "تم إنشاء الشخصية بنجاح!",
        characterUpdated: "تم تحديث الشخصية بنجاح!",
        characterDeleted: "تم حذف الشخصية بنجاح!",
        actionInProgress: "الإجراء قيد التنفيذ، يرجى الانتظار...",
        dataNotLoaded: "لم يتم تحميل البيانات بعد، جارٍ إعادة المحاولة...",
        errorOccurred: "حدث خطأ، يرجى المحاولة مرة أخرى.",
        selectionInProgress: "جارٍ اختيار الشخصية، يرجى الانتظار...",
    },

    // Ped Selection
    pedSelection: {
        title: "اختيار الشخصية الجاهزة",
        search: "بحث...",
        cancel: "إلغاء",
        select: "اختيار",
    },

    // Placeholders
    placeholders: {
        name: "الاسم...",
        surname: "اسم العائلة...",
        characterLore: "قصة الشخصية...",
        day: "اليوم...",
        month: "الشهر...",
        year: "السنة...",
        searchPed: "ابحث عن شخصية جاهزة...",
    },
};

// Export for global use
if (typeof window !== 'undefined') {
    window.LocaleTables = window.LocaleTables || {};
    window.LocaleTables.ar = Locale_ar;
}


// ---- selector roster + spawn atlas strings (jsel.*) -------------------------
if (typeof window !== 'undefined' && window.JrsI18n && typeof window.JrsI18n.register === 'function') {
    window.JrsI18n.register('ar', {
        'jsel.title': 'اختيار الشخصية', 'jsel.slots': 'الخانات', 'jsel.roster': 'الشخصيات',
        'jsel.prev': 'الشخصية السابقة', 'jsel.next': 'الشخصية التالية',
        'jsel.play': 'العب', 'jsel.language': 'اللغة', 'jsel.delete': 'حذف',
        'jsel.newChar': 'شخصية جديدة', 'jsel.slotLocked': 'خانة مقفلة',
        'jsel.pickHint': 'اختر شخصية لعرض ملفها.',
        'jsel.cash': 'النقد', 'jsel.gold': 'الذهب', 'jsel.dirty': 'المال القذر', 'jsel.bank': 'البنك',
        'jsel.secOverview': 'نظرة عامة', 'jsel.secPerson': 'الشخص', 'jsel.secAssets': 'الممتلكات', 'jsel.secStanding': 'الانتماء',
        'jsel.job': 'الوظيفة', 'jsel.playtime': 'ساعات اللعب', 'jsel.lastPlayed': 'آخر دخول', 'jsel.location': 'آخر موقع',
        'jsel.age': 'العمر', 'jsel.born': 'تاريخ الميلاد', 'jsel.height': 'الطول', 'jsel.gender': 'الجنس',
        'jsel.male': 'ذكر', 'jsel.female': 'أنثى', 'jsel.level': 'المستوى',
        'jsel.horses': 'الخيول', 'jsel.houses': 'البيوت', 'jsel.businesses': 'الأعمال التجارية',
        'jsel.gang': 'العصابة', 'jsel.none': 'بدون', 'jsel.extraJobs': 'وظائف إضافية', 'jsel.charId': 'رقم الشخصية',
        'jsel.healthy': 'سليم', 'jsel.injured': 'مصاب', 'jsel.onDuty': 'في الخدمة',
        'jsel.unknown': 'غير معروف', 'jsel.never': 'أبداً',
        'jsel.today': 'اليوم', 'jsel.yesterday': 'أمس', 'jsel.daysAgo': 'قبل %s يوم',
        'jsel.monthsAgo': 'قبل %s شهر', 'jsel.yearsAgo': 'قبل %s سنة',
        'jsel.hoursShort': '%s ساعة', 'jsel.years': '%s سنة',
        'jsel.delStep': 'الخطوة %s من 2', 'jsel.delTitle': 'حذف هذه الشخصية؟',
        'jsel.delWarn': 'سيتم حذف %s وكل ما يتعلق بها نهائياً، ولا يمكن التراجع.',
        'jsel.delContinue': 'متابعة', 'jsel.delCancel': 'إلغاء', 'jsel.delConfirmTitle': 'تأكيد الحذف',
        'jsel.delType': 'اكتب الاسم أدناه كما هو لتأكيد الحذف.', 'jsel.delPlaceholder': 'اكتب الاسم هنا',
        'jsel.delForever': 'حذف نهائي', 'jsel.delMatch': 'الاسم مطابق.', 'jsel.delMismatch': 'الاسم غير مطابق بعد.',
        'jsel.sp.cities': 'الوجهات', 'jsel.sp.recommended': 'بداية موصى بها',
        'jsel.sp.climate': 'المناخ', 'jsel.sp.danger': 'الخطورة', 'jsel.sp.services': 'الخدمات',
        'jsel.sp.region': 'المنطقة', 'jsel.sp.economy': 'الاقتصاد', 'jsel.sp.about': 'نبذة',
        'jsel.sp.back': 'رجوع', 'jsel.sp.cityOf': '%s / %s', 'jsel.sp.noImage': 'لا توجد صورة',
        'jsel.sp.keyBrowse': 'تصفح', 'jsel.sp.keyBegin': 'ابدأ', 'jsel.sp.keyBack': 'رجوع',
        'jsel.sp.risk1': 'خطورة منخفضة', 'jsel.sp.risk2': 'خطورة متوسطة', 'jsel.sp.risk3': 'خطورة عالية', 'jsel.sp.risk0': 'غير مصنفة',
        'jsel.sp.cl.hot': 'حار وجاف', 'jsel.sp.cl.cold': 'بارد', 'jsel.sp.cl.humid': 'رطب',
        'jsel.sp.cl.mild': 'معتدل', 'jsel.sp.cl.warm': 'دافئ',
        'jsel.svc.bank': 'بنك', 'jsel.svc.doctor': 'طبيب', 'jsel.svc.sheriff': 'مكتب الشريف', 'jsel.svc.stable': 'إسطبل',
        'jsel.svc.general_store': 'متجر عام', 'jsel.svc.saloon': 'حانة', 'jsel.svc.gunsmith': 'متجر الأسلحة',
        'jsel.svc.tailor': 'خياط', 'jsel.svc.barber': 'حلاق', 'jsel.svc.train': 'محطة قطار',
        'jsel.svc.docks': 'أرصفة الميناء', 'jsel.svc.telegraph': 'تلغراف', 'jsel.svc.butcher': 'جزار',
        'jsel.svc.hotel': 'فندق', 'jsel.svc.post_office': 'مكتب بريد'
    });
}

if (typeof window !== 'undefined' && window.JrsI18n && typeof window.JrsI18n.register === 'function') {
    window.JrsI18n.register('ar', { 'jsel.emptySlot': 'خانة فارغة', 'jsel.slotLockedHint': 'غير متاحة' });
}

if (typeof window !== 'undefined' && window.JrsI18n && typeof window.JrsI18n.register === 'function') {
    window.JrsI18n.register('ar', { 'jsel.name': 'اسم الشخصية' });
}
