/* jrs_clothing 4.0 NUI. Original code, no third-party UI library.
 *
 * Contract with Lua (client/clothing/*.lua):
 *   in : openOutfitMenu / closeOutfitMenu, openOutfitListMenu / refreshOutfitList / closeOutfitListMenu,
 *        openMyOutfitMenu / refreshMyOutfitMenu / closeMyOutfitMenu, contextualDatas / hidecontextualDatas,
 *        smartBodySync, itemsSync, cartUpdate, outfitSaveResult, forceClose, clipboard (dev), jrsLanguage
 *   out: POST https://<resource>/<callback>   (every callback is registered in NUICallbacks.lua)
 * Rules: every dynamic string reaches the DOM through textContent / setAttribute (never innerHTML);
 *        every user-visible string goes through JrsI18n (en + ar packs in locales/).
 */
(() => {
    'use strict';

    // ------------------------------------------------------------------ bridge
    const RES = (() => {
        try {
            if (typeof GetParentResourceName === 'function') return GetParentResourceName();
            if (window.parent && typeof window.parent.GetParentResourceName === 'function') return window.parent.GetParentResourceName();
        } catch (_) { /* fall through */ }
        return 'jrs_clothing';
    })();

    const transport = JrsAppearanceTransport.create({resource:RES,delay:60});
    const coalesced = transport.pending;
    const post = transport.request;
    const postLatest = transport.latest;
    const dropCoalesced = transport.clear;

    // -------------------------------------------------------------------- i18n
    const t = (key, fallback) => (window.JrsI18n ? window.JrsI18n.t(key, fallback) : (fallback !== undefined ? fallback : key));
    function tf(key, fallback, ...args) {
        let i = 0;
        return String(t(key, fallback)).replace(/%([sd%])/g, (all, kind) => (kind === '%' ? '%' : (args[i] === undefined ? '' : String(args[i++]))));
    }
    const money = value => '$' + (Number(value) || 0).toFixed(2);

    // ----------------------------------------------------------------- helpers
    const $ = id => document.getElementById(id);
    const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
    const toInt = (v, d = 0) => { const n = Math.floor(Number(v)); return Number.isFinite(n) ? n : d; };
    const arr = v => (Array.isArray(v) ? v : []);

    function h(tag, props, ...kids) {
        const el = document.createElement(tag);
        if (props) {
            for (const [key, val] of Object.entries(props)) {
                if (val === undefined || val === null || val === false) continue;
                if (key === 'class') el.className = val;
                else if (key === 'text') el.textContent = val;
                else if (key === 'dataset') Object.assign(el.dataset, val);
                else if (key.startsWith('on') && typeof val === 'function') el.addEventListener(key.slice(2), val);
                else el.setAttribute(key, val === true ? '' : String(val));
            }
        }
        for (const kid of kids.flat()) {
            if (kid === undefined || kid === null || kid === false) continue;
            el.append(kid.nodeType ? kid : document.createTextNode(String(kid)));
        }
        return el;
    }

    // Static, hand-drawn line icons (constants only - never built from data).
    const ICONS = {
        head: '<path d="M5 15h14"/><path d="M7 15c0-5 2-8 5-8s5 3 5 8"/><path d="M3 18h18"/>',
        upper: '<path d="M8 4 4 7l2 4 2-1v10h8V10l2 1 2-4-4-3"/><path d="M8 4c1 2 7 2 8 0"/>',
        lower: '<path d="M7 3h10l1 18h-4l-2-10-2 10H6z"/>',
        feets: '<path d="M9 3h6v8l5 3.5V19H5v-4l4-2z"/>',
        accs: '<circle cx="12" cy="14.5" r="5"/><path d="M9 5h6l2 3H7z"/>',
        weapons: '<path d="M4 9h12l3 2v3h-5v-2H9l-1 5H5z"/>',
        skin: '<circle cx="12" cy="7.5" r="3.5"/><path d="M5 21c0-4 3-7 7-7s7 3 7 7"/>',
        admin: '<circle cx="12" cy="12" r="3"/><path d="M12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.1 2.1M16.3 16.3l2.1 2.1M18.4 5.6l-2.1 2.1M7.7 16.3l-2.1 2.1"/>',
        cart: '<path d="M3 4h2l2 12h11l2-8H6"/><circle cx="9" cy="20" r="1.3"/><circle cx="17" cy="20" r="1.3"/>',
        search: '<circle cx="11" cy="11" r="6"/><path d="m16 16 4.5 4.5"/>',
        close: '<path d="M6 6l12 12M18 6 6 18"/>',
        help: '<circle cx="12" cy="12" r="9"/><path d="M9.5 9.5a2.5 2.5 0 1 1 3.5 2.3c-.7.4-1 1-1 1.7M12 17h.01"/>',
        left: '<path d="m15 6-6 6 6 6"/>',
        right: '<path d="m9 6 6 6-6 6"/>',
        up: '<path d="m6 15 6-6 6 6"/>',
        down: '<path d="m6 9 6 6 6-6"/>',
        eye: '<path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>',
        check: '<path d="m5 12 5 5 9-10"/>',
        pencil: '<path d="M4 20l1-4L16 5l3 3L8 19z"/>',
        tag: '<path d="M3 12V4h8l9 9-8 8z"/><circle cx="7.5" cy="8.5" r="1"/>',
        bag: '<path d="M5 8h14l-1 12H6z"/><path d="M9 8V6a3 3 0 0 1 6 0v2"/>',
        trash: '<path d="M5 7h14M10 7V4h4v3M7 7l1 13h8l1-13"/>',
        rotl: '<path d="M4 12a8 8 0 1 0 3-6.2"/><path d="M4 3v5h5"/>',
        rotr: '<path d="M20 12a8 8 0 1 1-3-6.2"/><path d="M20 3v5h-5"/>',
        plus: '<path d="M12 5v14M5 12h14"/>',
        minus: '<path d="M5 12h14"/>',
        target: '<circle cx="12" cy="12" r="8"/><circle cx="12" cy="12" r="2"/>',
        mouse: '<rect x="7" y="3" width="10" height="18" rx="5"/><path d="M12 3v6"/>',
        dot: '<circle cx="12" cy="12" r="3"/>',
    };
    function icon(name, extraClass) {
        const span = h('span', { class: 'ico' + (extraClass ? ' ' + extraClass : '') });
        span.innerHTML = `<svg viewBox="0 0 24 24" aria-hidden="true">${ICONS[name] || ICONS.dot}</svg>`; // constant markup
        return span;
    }
    function setIcon(host, name, extraClass) { host.replaceChildren(icon(name, extraClass)); }

    function syncCardPickers() {
        el.cards.querySelectorAll('.card[data-id]').forEach(card => {
            const it = itemOf(card.dataset.id); if (!it) return;
            const range = card.querySelector('.garment-range'); if (!range) return;
            const max = Math.max(0, itemMax(it)), min = it.selectorType === 'bodySelector' && max > 0 ? 1 : 0;
            const value = clamp(toInt(it.value), min, max);
            range.min = min; range.max = max; range.value = value; range.disabled = max <= min;
            range.style.setProperty('--fill', ((value - min) / Math.max(1, max - min) * 100) + '%');
            card.querySelector('.garment-count').textContent = value + ' / ' + max;
            card.querySelector('.garment-prev').disabled = value <= min;
            card.querySelector('.garment-next').disabled = value >= max;
            card.classList.toggle('is-on', it.id === S.activeId);
        });
    }

    function garmentPicker(it) {
        const range = h('input', { type:'range', class:'garment-range', step:1,
            'aria-label': itemTitle(it) + ' — ' + t('clothing_style', 'Style') });
        const stop = ev => ev.stopPropagation();
        const activate = () => {
            if (S.activeId !== it.id) { S.activeId = it.id; S.ctx = null; refreshCardMarks(); renderDetail(); requestCamera(it.id, it.category); }
        };
        range.addEventListener('pointerdown', ev => { stop(ev); S.cardDragging = it.id; activate(); });
        range.addEventListener('click', stop);
        range.addEventListener('keydown', stop);
        range.addEventListener('input', () => { const value = range.value; activate(); setItemValue(it, value); });
        const release = () => { if (S.cardDragging === it.id) { S.cardDragging = null; syncCardPickers(); } };
        ['change','pointerup','pointercancel','blur'].forEach(name => range.addEventListener(name, release));
        const prev = h('button', { type:'button', class:'garment-prev', 'aria-label':t('clothing_prev','Previous'),
            onclick:ev => { stop(ev); activate(); stepItem(it,-1); } }, icon('left'));
        const next = h('button', { type:'button', class:'garment-next', 'aria-label':t('clothing_next','Next'),
            onclick:ev => { stop(ev); activate(); stepItem(it,1); } }, icon('right'));
        return h('div', {class:'garment-picker'},
            h('output', {class:'garment-count num','aria-live':'off'}),
            h('div', {class:'garment-track'},prev,range,next));
    }

    // ------------------------------------------------------------------- state
    const S = {
        screen: 'none',                       // none | editor | outfits | wearable
        mode: 'default',                      // default | modify | creator | single
        outfitId: null,
        categories: [], items: [], byId: new Map(),
        activeCat: null, activeId: null,
        filter: 'all', search: '',
        page: 0,
        ui: { tiles: 48, toastMs: 3200, nameMin: 2, nameMax: 32 },
        cart: { lines: [], count: 0, subtotal: 0, percent: 0, discount: 0, base: 0, total: 0, free: false },
        ctx: null,
        discounts: { enabled: false, sale: 0, bulk: [], max: 50 },
        maxOutfits: 0, shopName: '',
        pendingBuy: false, acceptTotal: null, buyTimer: 0,
        autoCam: true,
        outfits: [], outfitFilter: '', previewId: null, wardrobe: false, hasSingle: false, lastListOpen: 0,
        w: { items: [], tab: 1, outfitId: 0, quick: false, loading: false, naked: false },
    };

    const CATEGORY_ICON = { head: 'head', upper: 'upper', lower: 'lower', feets: 'feets', accs: 'accs', weapons: 'weapons', skin: 'skin', admin: 'admin' };
    const CATEGORY_LABEL = {
        head: ['clothing_tab_head', 'Head'], upper: ['clothing_tab_upper', 'Upper'], lower: ['clothing_tab_lower', 'Lower'],
        feets: ['clothing_tab_feets', 'Footwear'], accs: ['clothing_tab_accs', 'Accessories'], weapons: ['clothing_tab_weapons', 'Weapons'],
        skin: ['clothing_tab_skin', 'Body'], admin: ['clothing_tab_admin', 'Admin'],
    };
    const catLabel = id => { const e = CATEGORY_LABEL[id]; return e ? t(e[0], e[1]) : String(id || t('clothing_tab_category', 'Category')); };

    // Reason codes the Lua/server side can return. Each has clothing_err_<code> in both locale packs.
    const ERROR_CODES = [
        'invalid_name', 'invalid_clothes', 'character_not_loaded', 'database_not_ready', 'not_enough_money', 'full',
        'inventory_full', 'inventory_not_loaded', 'inventory_not_ready', 'outfit_item_missing', 'invalid_item',
        'currency_remove_failed', 'outfit_insert_failed', 'current_outfit_failed', 'save_busy', 'save_timeout',
        'save_exception', 'empty_outfit', 'invalid_price', 'outfit_id_failed', 'encode_failed', 'item_add_failed',
        'identity_required', 'player_not_found', 'owned_limit', 'inventory_error', 'outfit_limit', 'price_changed',
        'facility_closed', 'outfit_not_found', 'invalid_outfit', 'no_selected_item', 'rate_limited', 'not_open',
        'no_changes', 'save_failed', 'generic',
    ];
    function errText(code) {
        const key = String(code || '');
        if (ERROR_CODES.includes(key)) return t('clothing_err_' + key, t('clothing_err_generic', 'Could not complete the action. Try again.'));
        return t('clothing_err_generic', 'Could not complete the action. Try again.');
    }

    // -------------------------------------------------------------- toasts / modal
    const overlays = $('overlays');

    function toast(text, kind) {
        const host = $('toasts');
        const el = h('div', { class: 'toast' + (kind ? ' ' + kind : ''), role: 'status', text: String(text || '') });
        host.append(el);
        while (host.children.length > 3) host.firstChild.remove();
        setTimeout(() => el.remove(), clamp(toInt(S.ui.toastMs, 3200), 1200, 10000));
    }

    let modal = null;
    function closeModal() {
        if (!modal) return;
        const m = modal;
        modal = null;
        m.back.remove();
        if (m.cfg.onClose) m.cfg.onClose();
    }
    /** cfg: { title, text, nodes[], actions:[{label, kind, onClick, id}], onEnter, onClose, dismiss } */
    function openModal(cfg) {
        closeModal();
        const back = h('div', { class: 'modal-back' });
        const box = h('div', { class: 'panel modal', role: 'dialog', 'aria-modal': 'true' },
            h('h2', { text: cfg.title || '' }),
            cfg.text ? h('p', { text: cfg.text }) : null,
            arr(cfg.nodes),
            h('div', { class: 'actions' }, arr(cfg.actions).map(a => h('button', {
                type: 'button', class: 'btn ' + (a.kind || ''), id: a.id || null, text: a.label,
                onclick: () => a.onClick && a.onClick(),
            }))));
        back.addEventListener('mousedown', e => { if (e.target === back && cfg.dismiss !== false) closeModal(); });
        back.append(box);
        overlays.append(back);
        modal = { back, box, cfg };
        const focusTarget = box.querySelector('input') || box.querySelector('.btn.primary') || box.querySelector('.btn');
        if (focusTarget) setTimeout(() => focusTarget.focus(), 0);
        return modal;
    }
    function modalError(text, kind) {
        if (!modal) return;
        const el = modal.box.querySelector('.err');
        if (el) { el.textContent = text || ''; el.style.color = kind === 'warn' ? 'var(--ob-warn)' : ''; }
    }
    function confirmDialog(title, text, confirmLabel, danger, onYes) {
        openModal({
            title, text,
            actions: [
                { label: t('clothing_cancel', 'Cancel'), kind: danger ? 'primary' : '', onClick: closeModal },
                { label: confirmLabel, kind: danger ? '' : 'primary', onClick: () => { closeModal(); onYes(); } },
            ],
            onEnter: () => { closeModal(); onYes(); },
        });
    }

    // ------------------------------------------------------------ view controls
    const VIEW_ACTIONS = [
        ['rotateLeft', 'rotl', 'clothing_rotate_left', 'Rotate Left'], ['rotateRight', 'rotr', 'clothing_rotate_right', 'Rotate Right'],
        ['zoomIn', 'plus', 'clothing_zoom_in', 'Zoom In'], ['zoomOut', 'minus', 'clothing_zoom_out', 'Zoom Out'],
        ['moveUp', 'up', 'clothing_move_up', 'Move Up'], ['moveDown', 'down', 'clothing_move_down', 'Move Down'],
        ['panLeft', 'left', 'clothing_pan_left', 'Move Left'], ['panRight', 'right', 'clothing_pan_right', 'Move Right'],
    ];
    const VIEW_FOCUS = [
        ['head', 'clothing_focus_head', 'Head'], ['torso', 'clothing_focus_torso', 'Torso'], ['hands', 'clothing_focus_hands', 'Hands'],
        ['waist', 'clothing_focus_waist', 'Waist'], ['legs', 'clothing_focus_legs', 'Legs'], ['boots', 'clothing_focus_boots', 'Boots'],
    ];
    // Mouse-only view model. Every button posts the eased callbacks (clothingRotateStart/Stop, clothingZoom,
    // clothingCameraMove) on a bounded timer while it is held; reset / focus use creatorViewControl.
    const HOLD_EVERY = { rotate: 110, zoom: 60, move: 60 };
    const HOLD_MAX_MS = 8000;
    const VIEW_FIRE = {
        rotateLeft: ['rotate', () => post('clothingRotateStart', { dir: 1, speed: 1 })],
        rotateRight: ['rotate', () => post('clothingRotateStart', { dir: -1, speed: 1 })],
        zoomIn: ['zoom', () => post('clothingZoom', { step: 1 })],
        zoomOut: ['zoom', () => post('clothingZoom', { step: -1 })],
        moveUp: ['move', () => post('clothingCameraMove', { dx: 0, dy: 1 })],
        moveDown: ['move', () => post('clothingCameraMove', { dx: 0, dy: -1 })],
        panLeft: ['move', () => post('clothingCameraMove', { dx: -1, dy: 0 })],
        panRight: ['move', () => post('clothingCameraMove', { dx: 1, dy: 0 })],
    };
    let hold = null;
    function stopHold() {
        if (!hold) return;
        const hd = hold; hold = null;
        clearInterval(hd.timer); clearTimeout(hd.safety);
        if (hd.btn) hd.btn.classList.remove('is-held');
        if (hd.kind === 'rotate') post('clothingRotateStop', {});
    }
    function startHold(btn, action) {
        const spec = VIEW_FIRE[action]; if (!spec) return;
        stopHold();
        const [kind, fire] = spec;
        fire();
        hold = { kind, btn, timer: setInterval(fire, HOLD_EVERY[kind]), safety: setTimeout(stopHold, HOLD_MAX_MS) };
        btn.classList.add('is-held');
    }
    function viewPost(action, extra) {
        postLatest('view:' + action, 'creatorViewControl', Object.assign({ action }, extra || {}), 24);
    }
    // Pose: the shop's Lua supports one pose (hands up, a toggle). Reset to "default" whenever every screen is closed.
    S.handsUp = false;
    function setPose(up) {
        if (up === S.handsUp) return;
        S.handsUp = up;
        post('handsup', {});
        document.querySelectorAll('.jcam-pose .jcam-chip').forEach(c => {
            const on = (c.dataset.pose === 'handsup') === S.handsUp;
            c.classList.toggle('is-on', on); c.setAttribute('aria-pressed', on ? 'true' : 'false');
        });
    }
    // Shared camera strip (.jcam): icon buttons, quick-focus chips, pose row, auto-camera toggle, mouse hint.
    // Same classes/markup as jrs_barber (see _dev/CAMERA_CONTROLS_SPEC.md).
    function buildViewControls(host) {
        host.replaceChildren();
        const icons = h('div', { class: 'jcam-icons' });
        VIEW_ACTIONS.forEach(([action, ic, key, fallback]) => {
            const b = h('button', { type: 'button', class: 'jcam-btn', title: t(key, fallback), 'aria-label': t(key, fallback), dataset: { act: action } }, icon(ic));
            b.addEventListener('pointerdown', e => {
                if (e.button !== 0) return;
                e.preventDefault();
                try { b.setPointerCapture(e.pointerId); } catch (_) { /* ignore */ }
                startHold(b, action);
            });
            b.addEventListener('pointerup', stopHold);
            b.addEventListener('pointercancel', stopHold);
            b.addEventListener('lostpointercapture', stopHold);
            icons.append(b);
        });
        const reset = h('button', { type: 'button', class: 'jcam-btn jcam-reset', title: t('clothing_reset_view', 'Reset View'), 'aria-label': t('clothing_reset_view', 'Reset View') }, icon('target'));
        reset.addEventListener('click', () => viewPost('reset'));
        icons.append(reset);
        const focus = h('div', { class: 'jcam-focus' });
        VIEW_FOCUS.forEach(([target, key, fallback]) => {
            const b = h('button', { type: 'button', class: 'jcam-chip', text: t(key, fallback) });
            b.addEventListener('click', () => post('creatorViewControl', { action: 'focus', target }));
            focus.append(b);
        });
        const full = h('button', { type: 'button', class: 'jcam-chip', text: t('clothing_full_body', 'Full Body') });
        full.addEventListener('click', () => post('creatorViewControl', { action: 'focus', target: 'fullbody' }));
        focus.append(full);
        const auto = h('button', { type: 'button', class: 'jcam-chip jcam-auto' + (S.autoCam ? ' is-on' : ''), 'aria-pressed': S.autoCam ? 'true' : 'false', text: t('clothing_auto_camera', 'Auto camera') });
        auto.addEventListener('click', () => { S.autoCam = !S.autoCam; auto.classList.toggle('is-on', S.autoCam); auto.setAttribute('aria-pressed', S.autoCam ? 'true' : 'false'); });
        focus.append(auto);
        const poseBtn = (id, key, fallback) => {
            const on = (id === 'handsup') === S.handsUp;
            const c = h('button', { type: 'button', class: 'jcam-chip' + (on ? ' is-on' : ''), 'aria-pressed': on ? 'true' : 'false', text: t(key, fallback), dataset: { pose: id } });
            c.addEventListener('click', () => setPose(id === 'handsup'));
            return c;
        };
        const pose = h('div', { class: 'jcam-pose', role: 'group', 'aria-label': t('clothing_pose', 'Pose') },
            h('span', { class: 'jcam-pose-l', text: t('clothing_pose', 'Pose') }),
            poseBtn('default', 'clothing_pose_default', 'Default'), poseBtn('handsup', 'clothing_pose_handsup', 'Hands up'));
        const hint = h('p', { class: 'jcam-hint' }, icon('mouse'), h('span', { text: t('clothing_view_hint', 'Drag to rotate, wheel to zoom, right-drag to move') }));
        host.append(icons, focus, pose, hint);
    }
    window.addEventListener('blur', stopHold);
    window.addEventListener('pointerup', stopHold);
    document.addEventListener('visibilitychange', stopHold);

    // ============================================================ EDITOR (shop)
    const el = {
        app: $('app'), rail: $('rail'), cards: $('cards'), cardsEmpty: $('cardsEmpty'), stageTitle: $('stageTitle'),
        stageCount: $('stageCount'), filters: $('filters'), detail: $('detail'), detailTitle: $('detailTitle'),
        modeSeg: $('modeSeg'), gridTools: $('gridTools'), slotNone: $('slotNone'), pager: $('pager'), pageLabel: $('pageLabel'),
        grid: $('grid'), gridEmpty: $('gridEmpty'), jump: $('jumpInput'), search: $('searchInput'), summaryLead: $('sumLead'),
        figures: $('sumFigures'), drawer: $('drawer'), cartLines: $('cartLines'), cartTotals: $('cartTotals'), cartPromo: $('cartPromo'),
        cartCount: $('cartCount'), cartMini: $('cartMini'), shop: $('shopName'),
        btnBuy: $('btnBuy'), btnCancel: $('btnCancel'),
    };

    // accordion: Details and Camera never open together (keeps the panel free of scroll)
    function setDock(which) {
        $('dockbox').dataset.tab = which;
        $('dkDet').classList.toggle('is-on', which === 'det'); $('dkCam').classList.toggle('is-on', which === 'cam');
        $('dkDet').setAttribute('aria-selected', which === 'det' ? 'true' : 'false'); $('dkCam').setAttribute('aria-selected', which === 'cam' ? 'true' : 'false');
        if (S.screen === 'editor') { renderCards(); renderGrid(); }
    }
    $('dkDet').addEventListener('click', () => setDock('det'));
    $('dkCam').addEventListener('click', () => setDock('cam'));
    // static icons
    $('cPrev').addEventListener('click', () => stepCardPage(-1)); $('cNext').addEventListener('click', () => stepCardPage(1));
    setIcon($('searchIcon'), 'search'); setIcon($('oSearchIcon'), 'search');
    setIcon($('btnClose'), 'close'); setIcon($('cartIcon'), 'cart');
    setIcon($('drawerClose'), 'close'); setIcon($('oClose'), 'close'); setIcon($('wClose'), 'close');
    setIcon($('pagePrev'), 'left', 'flip'); setIcon($('pageNext'), 'right', 'flip');
    // every tablist gets an accessible name (localised)
    function labelTablists() {
        [['rail', 'clothing_aria_categories', 'Categories'], ['filters', 'clothing_aria_filters', 'Filters'],
         ['modeSeg', 'clothing_aria_modes', 'Style mode'], ['wTabs', 'clothing_aria_outfit_tabs', 'Outfit sections']]
            .forEach(([id, key, fb]) => $(id).setAttribute('aria-label', t(key, fb)));
        document.querySelector('.dock-tabs').setAttribute('aria-label', t('clothing_aria_panel_tabs', 'Panel view'));
    }
    labelTablists();
    // detail panel always carries the view controls
    const detailHint = h('p', { class: 'empty hidden', id: 'detailHint', text: t('clothing_pick_item', 'Pick an item on the left to browse its styles.') });
    detailHint.setAttribute('data-i18n', 'clothing_pick_item');
    el.gridTools.parentNode.insertBefore(detailHint, el.gridTools);

    // Resolve localized shop names through the Arabic catalog.
    const SHOP_TOWNS_AR = { 'Saint Denis': (globalThis.JRS_AR.text_5686c8b94c0caee4), 'Blackwater': (globalThis.JRS_AR.text_f03ad637a657f469), 'Tumbleweed': (globalThis.JRS_AR.text_26c3158c320fbc4b), 'Rhodes': (globalThis.JRS_AR.text_ed60870aa50dc62b), 'Valentine': (globalThis.JRS_AR.text_67c59815cb3de0f6), 'Strawberry': (globalThis.JRS_AR.text_7e875ed2d856301e), 'Guarma': (globalThis.JRS_AR.text_796ab7835797e8cb), 'Annesburg': (globalThis.JRS_AR.text_05256957a2e5b398), 'Armadillo': (globalThis.JRS_AR.text_f4351fca26d2221f), 'Van Horn': (globalThis.JRS_AR.text_b27a9638a7d4142e), 'Lagras': (globalThis.JRS_AR.text_6acdda1739e06d20), 'Emerald Ranch': (globalThis.JRS_AR.text_e334e7b3e6361033) };
    function shopLabel(raw) {
        const name = String(raw || '').trim();
        const lang = (window.JrsI18n && window.JrsI18n.language) || document.documentElement.lang;
        if (!name || lang !== 'ar') return name;
        const m = name.match(/^(.*?)\s*tailor$/i);
        const town = m ? m[1].trim() : name;
        const ar = SHOP_TOWNS_AR[town] || town;
        return m ? (globalThis.JRS_AR.text_9f667be691e5849a) + ar : ar;
    }
    const itemOf = id => S.byId.get(String(id));
    const activeItem = () => (S.activeId ? itemOf(S.activeId) : null);
    function itemMax(it) {
        if (!it) return 0;
        if (it.selectorType === 'clothingSelector') return toInt(it.clothingMode === 'npc' ? it.npcCount : it.mpCount);
        if (it.selectorType === 'bodySelector') return toInt(it.bodyMode === 'npc' ? it.npcCount : it.wearableCount);
        return toInt(it.totalAmount);
    }
    function modeFields(it) {
        if (it.selectorType === 'clothingSelector') return { clothingMode: it.clothingMode === 'npc' ? 'npc' : 'mp' };
        if (it.selectorType === 'bodySelector') return { bodyMode: it.bodyMode === 'npc' ? 'npc' : 'mp' };
        return {};
    }
    function itemTitle(it) {
        const raw = String(it.name || it.id || '').trim();
        if (!raw || /^-?\d+$/.test(raw)) return t('clothing_extra_accessory', 'Extra accessory');
        return raw;
    }
    function itemState(it) {
        const v = toInt(it.value);
        if (v <= 0) {
            if (it.id === 'bodies_upper') return t('clothing_body_upper_erased', 'Erased / Hidden');
            if (it.id === 'bodies_lower') return t('clothing_body_lower_erased', 'Erased / Hidden');
            return t('clothing_none', 'None');
        }
        const npc = (it.selectorType === 'bodySelector' && it.bodyMode === 'npc') || (it.selectorType === 'clothingSelector' && it.clothingMode === 'npc');
        if (it.selectorType === 'bodySelector' && !npc) return `${t('clothing_state', 'State')} ${v}`;
        return `${npc ? t('clothing_model', 'Model') : t('clothing_style', 'Style')} ${v}`;
    }
    const inCart = id => S.cart.lines.some(l => l.category === id);
    const catHasChange = cat => S.items.some(i => i.category === cat && inCart(i.id));
    const isSelectable = it => it.selectorType === 'slider' || it.selectorType === 'clothingSelector' || it.selectorType === 'bodySelector';

    function openEditor(m) {
        S.screen = 'editor';
        S.mode = m.menu === 'creator' ? 'creator' : (m.menu === 'modify' ? 'modify' : (m.singleItemMode === true ? 'single' : 'default'));
        S.outfitId = m.outfitId;
        S.categories = arr(m.categories).filter(c => c && c.id !== undefined);
        S.items = arr(m.items).filter(i => i && i.id !== undefined);
        S.byId = new Map(); S.catModes = {}; S.cardDragging = null;
        S.items.forEach(i => {
            i.id = String(i.id);
            i.value = toInt(i.value);
            i.ownedValue = i.value;
            i.ownedMode = i.clothingMode || i.bodyMode || '';
            S.byId.set(i.id, i);
        });
        S.discounts = Object.assign({ enabled: false, sale: 0, bulk: [], max: 50 }, m.discounts || {});
        S.maxOutfits = toInt(m.maxOutfits);
        S.shopName = String(m.shopName || '');
        applyUiConfig(m);
        S.activeCat = S.categories.length ? String(S.categories[0].id) : null;
        S.activeId = null; S.filter = 'all'; S.search = ''; S.page = 0; S.ctx = null;
        S.cart = { lines: [], count: 0, subtotal: 0, percent: 0, discount: 0, base: 0, total: 0, free: S.mode === 'creator' };
        S.pendingBuy = false; S.acceptTotal = null;
        el.search.value = '';
        closeModal();
        hideAllScreensExcept('editor');
        el.app.classList.remove('hidden');
        el.drawer.classList.add('hidden');
        buildViewControls($('viewBox'));
        setDock('cam');
        el.shop.textContent = shopLabel(S.shopName);
        renderAll();
        if (S.activeCat) requestCamera(S.activeCat, S.activeCat);
    }

    function applyUiConfig(m) {
        if (m.tiles) S.ui.tiles = clamp(toInt(m.tiles, 48), 12, 120);
        if (m.toastMs) S.ui.toastMs = toInt(m.toastMs, 3200);
        if (m.nameMin) S.ui.nameMin = clamp(toInt(m.nameMin, 2), 1, 20);
        if (m.nameMax) S.ui.nameMax = clamp(toInt(m.nameMax, 32), 4, 80);
    }

    function closeEditor() {
        if (S.screen === 'editor') S.screen = 'none';
        closeModal();
        el.app.classList.add('hidden');
        el.drawer.classList.add('hidden');
        stopHold();
        S.cardDragging = null;
        dropCoalesced();
        S.activeId = null; S.ctx = null;
        S.pendingBuy = false;
        if (S.buyTimer) { clearTimeout(S.buyTimer); S.buyTimer = 0; }
    }

    function hideAllScreensExcept(name) {
        if (name !== 'editor') el.app.classList.add('hidden');
        if (name !== 'outfits') $('outfits').classList.add('hidden');
        if (name !== 'wearable') $('wearable').classList.add('hidden');
        if (name !== 'editor') el.drawer.classList.add('hidden');
    }

    function requestCamera(category, group) {
        if (!S.autoCam) return;
        post('focusOutfitCategory', { mode: 'clothing', category, group });
    }

    // ---- rendering
    function renderAll() {
        renderRail(); renderFilters(); renderDetail(); renderCart(); renderSummary(); renderCards();
    }

    function renderRail() {
        { const n = S.categories.length; const cols = n <= 5 ? Math.max(1, n) : Math.ceil(n / 2); el.rail.style.setProperty('--cols', String(cols)); }
        el.rail.replaceChildren(...S.categories.map(c => {
            const id = String(c.id);
            const b = h('button', {
                type: 'button', role: 'tab', class: 'tab jtab' + (id === S.activeCat && !S.search ? ' is-on' : ''), title: catLabel(id),
                'aria-selected': id === S.activeCat && !S.search ? 'true' : 'false', tabindex: id === S.activeCat ? '0' : '-1', dataset: { cat: id },
                onclick: () => selectCategory(id),
            }, h('span', { text: catLabel(id) }), catHasChange(id) ? h('i', { class: 'dot' }) : null);
            return b;
        }));
        { const n = el.rail.children.length, cols = n <= 5 ? n : Math.ceil(n / 2), rem = n % cols; if (n && rem && n > cols) el.rail.lastElementChild.style.gridColumn = 'span ' + (cols - rem + 1); }
    }

    const FILTERS = [
        ['all', 'clothing_filter_all', 'All'], ['worn', 'clothing_filter_worn', 'Worn'],
        ['empty', 'clothing_filter_empty', 'Not worn'],
    ];
    function renderFilters() {
        const chips = FILTERS.map(([id, key, fallback]) => h('button', {
            type: 'button', role: 'tab', class: 'tab jtab' + (S.filter === id ? ' is-on' : ''), text: t(key, fallback),
            'aria-selected': S.filter === id ? 'true' : 'false',
            onclick: () => { S.filter = id; S.cardPage = 0; renderFilters(); renderCards(); },
        }));
        if (S.mode !== 'single') {
            chips.push(h('button', {
                type: 'button', class: 'btn ghost small', text: t('clothing_clear_all', 'Clear all'),
                title: t('clothing_clear_all_title', 'Take everything off'),
                onclick: askClearAll,
            }));
        }
        el.filters.replaceChildren(...chips);
    }

    // NPC / MP catalogue switch for the whole section (sits above the filters)
    const isModeItem = i => i && (i.selectorType === 'clothingSelector' || i.selectorType === 'bodySelector');
    const itemMode = i => (i.selectorType === 'clothingSelector' ? i.clothingMode : i.bodyMode) === 'npc' ? 'npc' : 'mp';
    function renderCatMode() {
        const box = $('catMode');
        const q = S.search.trim();
        const list = (q && !/^\d+$/.test(q)) ? [] : S.items.filter(i => i.category === S.activeCat && isModeItem(i));
        box.classList.toggle('hidden', list.length === 0);
        if (!list.length) { box.replaceChildren(); return; }
        S.catModes = S.catModes || {};
        const npcShare = list.filter(i => itemMode(i) === 'npc').length;
        const current = S.catModes[S.activeCat] || (npcShare * 2 > list.length ? 'npc' : 'mp');
        const avail = mode => list.some(i => toInt(mode === 'npc' ? i.npcCount : (i.selectorType === 'clothingSelector' ? i.mpCount : i.wearableCount)) > 0);
        box.replaceChildren(...[['mp', 'clothing_mp', 'Player clothes'], ['npc', 'clothing_npc', 'Townsfolk clothes']].map(([mode, key, fb]) => h('button', {
            type: 'button', role: 'tab', class: 'tab jtab' + (current === mode ? ' is-on' : ''), text: t(key, fb),
            'aria-selected': current === mode ? 'true' : 'false', disabled: !avail(mode),
            onclick: () => setCatMode(mode),
        })));
    }
    // selected piece switches; otherwise every piece of the section that is not being worn switches (worn pieces stay on)
    function setCatMode(mode) {
        S.catModes = S.catModes || {};
        S.catModes[S.activeCat] = mode;
        const act = activeItem();
        S.items.filter(i => i.category === S.activeCat && isModeItem(i) && itemMode(i) !== mode
                && ((act && act.id === i.id) || (i.selectorType === 'clothingSelector' && toInt(i.value) <= 0)))
            .forEach(i => setMode(i, mode));
        renderCatMode();
    }

    function visibleItems() {
        const q = S.search.trim().toLowerCase();
        const textual = q && !/^\d+$/.test(q);
        let list = textual ? S.items.slice() : S.items.filter(i => i.category === S.activeCat);
        if (textual) list = list.filter(i => itemTitle(i).toLowerCase().includes(q));
        if (S.filter === 'changed') S.filter = 'all';
        if (S.filter === 'worn') list = list.filter(i => isSelectable(i) && toInt(i.value) > 0);
        else if (S.filter === 'changed') list = list.filter(i => inCart(i.id));
        else if (S.filter === 'empty') list = list.filter(i => isSelectable(i) && toInt(i.value) <= 0);
        return list;
    }

    function priceNode(it) {
        const base = Number(it.price) || 0;
        if (!isSelectable(it) || base <= 0 || S.mode === 'creator' || S.cart.free) return null;
        const pct = S.discounts.enabled ? clamp(Number(S.cart.percent) || 0, 0, 100) : 0;
        if (pct > 0) {
            return h('span', { class: 'c-price num' }, h('s', { text: money(base) }), h('b', { text: money(Math.round(base * (100 - pct)) / 100) }));
        }
        return h('span', { class: 'c-price num' }, h('b', { text: money(base) }));
    }

    function renderCards() {
        if (S.cardDragging || (document.activeElement && document.activeElement.classList.contains('garment-range'))) { syncCardPickers(); return; }
        const scroller = el.cards.parentNode;
        const q = S.search.trim();
        const textual = q && !/^\d+$/.test(q);
        renderCatMode();
        el.stageTitle.textContent = textual ? t('clothing_search_results', 'Search results') : catLabel(S.activeCat);
        const list = visibleItems();
        el.stageCount.textContent = String(list.length);
        el.cardsEmpty.classList.toggle('hidden', list.length > 0);

        const buildCard = it => {
            if (it.selectorType === 'smartBody') {
                return h('div', { class: 'card row-action', role: 'group' },
                    h('div', { class: 'c-name' }, h('span', { class: 't', text: t('clothing_smart_body_title', 'Body fit') })),
                    h('div', { class: 'c-state', text: t('clothing_smart_body_hint', 'Match the body to the clothes you are trying on.') }),
                    h('button', { type: 'button', class: 'btn small', id: 'smartBodyBtn', text: t('clothing_smart_body_button', 'Auto-fit body'),
                        onclick: ev => { ev.stopPropagation(); smartBodyFit(ev.currentTarget); } }));
            }
            const changed = inCart(it.id);
            const worn = isSelectable(it) && toInt(it.value) > 0;
            const card = h('div', {
                class: 'card' + (it.id === S.activeId ? ' is-on' : '') + (changed ? ' changed' : ''),
                role: 'button', tabindex: '0', dataset: { id: it.id },
                onclick: () => selectItem(it.id),
            },
                h('div', { class: 'c-name' }, h('span', { class: 't', text: itemTitle(it) }),
                    changed ? h('span', { class: 'tag hot', text: t('clothing_tag_cart', 'In cart') }) : (worn ? h('span', { class: 'tag', text: t('clothing_tag_worn', 'Worn') }) : null)),
                h('div', { class: 'c-state' }, h('span', { text: itemState(it) }),
                    (it.selectorType === 'clothingSelector' || it.selectorType === 'bodySelector')
                        ? h('span', { class: 'tag', text: (it.clothingMode === 'npc' || it.bodyMode === 'npc') ? t('clothing_npc', 'NPC') : t('clothing_mp', 'MP') }) : null,
                    textual ? h('span', { class: 'dim', text: catLabel(it.category) }) : null),
                priceNode(it),
                isSelectable(it) ? garmentPicker(it) : null);
            card.addEventListener('keydown', ev => {
                if ((ev.key === 'Enter' || ev.key === ' ') && ev.target === card) { ev.preventDefault(); selectItem(it.id); }
            });
            return card;
        };
        S.cardList = list;
        const sel = list.findIndex(i => i.id === S.activeId);
        if (S.cardFollow && sel >= 0 && S.cardPer) S.cardPage = Math.floor(sel / S.cardPer);
        S.cardFollow = false;
        const draw = per => {
            const pages = Math.max(1, Math.ceil(list.length / per));
            S.cardPage = clamp(S.cardPage || 0, 0, pages - 1);
            el.cards.replaceChildren(...list.slice(S.cardPage * per, S.cardPage * per + per).map(buildCard));
            const cp = $('cPager');
            cp.classList.toggle('hidden', pages <= 1);
            $('cPageLabel').textContent = `${S.cardPage + 1} / ${pages}`;
            $('cPrev').disabled = S.cardPage <= 0; $('cNext').disabled = S.cardPage >= pages - 1;
        };
        let per = Math.max(1, list.length);
        S.cardPer = per; draw(per);
        let guard = 40;
        while (scroller.clientHeight > 0 && scroller.scrollHeight > scroller.clientHeight + 1 && per > 1 && guard-- > 0) {
            per--; S.cardPer = per; draw(per);
        }
        syncCardPickers();
        scroller.scrollTop = 0;
    }
    // the Details block changes height with the selection: refit the list only when needed
    function refitCards() {
        const sc = el.cards.parentNode;
        if (sc.scrollHeight > sc.clientHeight + 1 || (S.cardList && S.cardPer < S.cardList.length)) {
            const had = document.activeElement && document.activeElement.dataset && document.activeElement.dataset.id;
            renderCards();
            if (had) { const c = el.cards.querySelector(`.card[data-id="${CSS.escape(had)}"]`); if (c) c.focus(); }
        }
    }
    function stepCardPage(d) { S.cardPage = (S.cardPage || 0) + d; renderCards(); }

    function refreshCardMarks() {
        el.cards.querySelectorAll('.card[data-id]').forEach(c => c.classList.toggle('is-on', c.dataset.id === S.activeId));
    }

    function selectCategory(id) {
        S.cardDragging = null;
        S.cardPage = 0;
        S.activeCat = String(id);
        S.activeId = null; S.page = 0; S.ctx = null; S.search = ''; el.search.value = '';
        renderRail(); renderCards(); renderDetail();
        requestCamera(S.activeCat, S.activeCat);
    }

    function selectItem(id) {
        const it = itemOf(id);
        if (!it || !isSelectable(it)) return;
        S.activeId = it.id;
        setDock('det');
        S.page = Math.floor(Math.max(0, toInt(it.value) - 1) / tilesPer());
        S.ctx = null;
        refreshCardMarks(); renderDetail(); refitCards();
        post('itemValue', Object.assign({ category: it.id, menu: it.category }, modeFields(it)));
        requestCamera(it.id, it.category);
    }

    function setItemValue(it, value) {
        const max = itemMax(it);
        const min = it.selectorType === 'bodySelector' && max > 0 ? 1 : 0;
        const v = clamp(toInt(value), min, max);
        if (v === toInt(it.value)) return;
        it.value = v;
        if (S.activeId === it.id) S.page = v > 0 ? Math.floor((v - 1) / tilesPer()) : S.page;
        postLatest('item:' + it.id, 'itemValue', Object.assign({ category: it.id, menu: it.category, item: v }, modeFields(it)));
        syncCardPickers(); if (S.activeId === it.id) renderGrid();
    }
    function stepItem(it, delta) {
        const max = itemMax(it);
        if (max <= 0) return;
        if (S.activeId !== it.id) { S.activeId = it.id; refreshCardMarks(); renderDetail(); }
        setItemValue(it, clamp(toInt(it.value) + delta, 0, max));
    }

    function setMode(it, mode) {
        if (!it || (it.selectorType !== 'clothingSelector' && it.selectorType !== 'bodySelector')) return;
        const current = it.selectorType === 'clothingSelector' ? it.clothingMode : it.bodyMode;
        if (current === mode) return;
        const available = it.selectorType === 'clothingSelector'
            ? (mode === 'npc' ? toInt(it.npcCount) : toInt(it.mpCount))
            : (mode === 'npc' ? toInt(it.npcCount) : toInt(it.wearableCount));
        if (available <= 0) return;
        if (it.selectorType === 'clothingSelector') it.clothingMode = mode; else it.bodyMode = mode;
        it.value = it.selectorType === 'bodySelector' ? 1 : 0;
        S.page = 0; S.ctx = null;
        post('itemValue', Object.assign({ category: it.id, menu: it.category, item: it.value }, modeFields(it)));
        renderCards(); renderDetail();
    }

    // ---- detail dock
    function renderDetail() {
        const it = activeItem();
        const has = !!it;
        detailHint.classList.toggle('hidden', has);
        el.gridTools.classList.toggle('hidden', !has);
        el.grid.classList.toggle('hidden', !has);
        el.modeSeg.classList.toggle('hidden', !has);
        el.detailTitle.textContent = has ? itemTitle(it) : t('clothing_details', 'Details');
        if (!has) { el.gridEmpty.classList.add('hidden'); renderCatMode(); return; }
        renderModeSeg(it);
        renderGrid();
        renderVariants();
        renderCatMode();
    }

    function renderModeSeg(it) {
        el.modeSeg.replaceChildren();
        if (it.selectorType !== 'clothingSelector' && it.selectorType !== 'bodySelector') return;
        const current = it.selectorType === 'clothingSelector' ? it.clothingMode : it.bodyMode;
        const mpCount = it.selectorType === 'clothingSelector' ? toInt(it.mpCount) : toInt(it.wearableCount);
        [['mp', 'clothing_mp', 'MP', mpCount], ['npc', 'clothing_npc', 'NPC', toInt(it.npcCount)]].forEach(([mode, key, fallback, count]) => {
            el.modeSeg.append(h('button', {
                type: 'button', role: 'tab', 'aria-selected': current === mode ? 'true' : 'false', class: 'tab jtab' + (current === mode ? ' is-on' : ''), text: t(key, fallback),
                disabled: count <= 0, onclick: () => setMode(it, mode),
            }));
        });
    }

    // tiles per page: the configured count, shrunk until the Details area needs no scrolling
    let tilesFit = 0;
    function tilesPer() { return tilesFit > 0 ? Math.min(tilesFit, S.ui.tiles) : S.ui.tiles; }
    function renderGrid() {
        const sc = el.grid.parentNode;
        if (S.picking) return;
        renderGridOnce();
    }
    const CHEV = { left: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M14 5l-7 7 7 7"/></svg>', right: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M10 5l7 7-7 7"/></svg>' };
    function arrowBtn(side) {
        const b = h('button', { type: 'button', class: 'btn jpick-arrow jpick-' + side, 'aria-label': side === 'left' ? t('clothing_prev', 'Previous') : t('clothing_next', 'Next') });
        b.innerHTML = CHEV[side]; // constant markup
        return b;
    }
    function holdRepeat(btn, fn) {
        let d = 0, iv = 0;
        const stop = () => { clearTimeout(d); clearInterval(iv); d = 0; iv = 0; };
        btn.addEventListener('pointerdown', e => { if (btn.disabled) return; e.preventDefault(); stop(); fn(); d = setTimeout(() => { iv = setInterval(() => { if (btn.disabled) stop(); else fn(); }, 80); }, 350); });
        ['pointerup', 'pointerleave', 'pointercancel', 'blur'].forEach(n => btn.addEventListener(n, stop));
        btn.addEventListener('keydown', e => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); fn(); } });
    }
    // ---- ONE style picker: '< label >' + segmented slider + caption (no numbered tiles, no pager)
    function makePicker(o) {
        const wrap = h('div', { class: 'jpick' });
        const left = arrowBtn('left'), right = arrowBtn('right');
        const lab = h('output', { class: 'jpick-label' });
        const cap = h('div', { class: 'jpick-cap' });
        const slider = h('div', { class: 'jpick-slider' });
        const inp = h('input', { type: 'range', class: 'jpick-range', min: '0', max: String(Math.max(0, o.count - 1)), step: '1', value: String(o.index) });
        const knob = h('div', { class: 'jpick-knob' });
        const n = Math.max(1, o.count);
        let cur = clamp(o.index, 0, n - 1), applied = cur, timer = 0, dragging = false, moved = false, startX = 0;
        inp.style.setProperty('--segs', String(Math.max(2, Math.min(10, n))));
        // Owner rule: LEFT = lowest, RIGHT = highest in BOTH languages: left arrow/key decreases, right increases.
        const rtl = () => document.body.classList.contains('jrs-rtl');
        const dirOf = side => (side === 'left' ? -1 : 1);
        const frac = i => (n > 1 ? i / (n - 1) : 0);
        const setF = f => slider.style.setProperty('--f', f.toFixed(4));
        const show = i => {
            lab.textContent = o.label(i); cap.textContent = o.caption(i); inp.value = String(i);
            left.disabled = cur + dirOf('left') < 0 || cur + dirOf('left') > n - 1;
            right.disabled = cur + dirOf('right') < 0 || cur + dirOf('right') > n - 1;
        };
        const schedule = () => {
            pickHold(500);
            clearTimeout(timer);
            timer = setTimeout(() => { if (cur !== applied) { applied = cur; o.apply(cur); } }, 60);
        };
        const go = i => { i = clamp(i, 0, n - 1); if (i === cur && !dragging) { setF(frac(i)); return; } cur = i; show(i); setF(frac(i)); schedule(); };
        const fracAt = e => {
            const r = slider.getBoundingClientRect(), kr = knob.offsetWidth / 2 || 12;
            let x = (e.clientX - r.left - kr) / Math.max(1, r.width - 2 * kr);
            return clamp(x, 0, 1);
        };
        slider.addEventListener('pointerdown', e => {
            if (e.button > 0) return;
            try { slider.setPointerCapture(e.pointerId); } catch (_) { /* ignore */ }
            dragging = true; moved = false; startX = e.clientX;
            go(Math.round(fracAt(e) * (n - 1)));
            inp.focus();
        });
        slider.addEventListener('pointermove', e => {
            if (!dragging) return;
            if (!moved && Math.abs(e.clientX - startX) > 3) { moved = true; slider.classList.add('drag'); }
            if (!moved) return;
            const f = fracAt(e); setF(f);
            const i = Math.round(f * (n - 1));
            if (i !== cur) { cur = i; show(i); schedule(); }
        });
        const release = () => {
            if (!dragging) return;
            dragging = false; slider.classList.remove('drag'); setF(frac(cur));
            clearTimeout(timer); if (cur !== applied) { applied = cur; o.apply(cur); }
            pickHold(500);
        };
        slider.addEventListener('pointerup', release);
        slider.addEventListener('pointercancel', release);
        holdRepeat(left, () => go(cur + dirOf('left')));
        holdRepeat(right, () => go(cur + dirOf('right')));
        inp.addEventListener('keydown', e => {
            e.stopPropagation();
            if (e.key === 'ArrowLeft') { e.preventDefault(); go(cur + dirOf('left')); }
            else if (e.key === 'ArrowRight') { e.preventDefault(); go(cur + dirOf('right')); }
            else if (e.key === 'Home') { e.preventDefault(); go(0); }
            else if (e.key === 'End') { e.preventDefault(); go(n - 1); }
        });
        wrap.addEventListener('wheel', e => { e.preventDefault(); go(cur + (e.deltaY < 0 ? 1 : -1)); }, { passive: false });
        show(cur); setF(frac(cur));
        slider.append(inp, knob);
        wrap.append(h('div', { class: 'jpick-row' }, left, lab, right), slider, h('div', { class: 'jpick-ends' }, h('span', { text: o.label(0) }), h('span', { text: o.label(n - 1) })), cap);
        return wrap;
    }
    // keep the detail pane (and the picker that is gliding) alive until the interaction has settled
    function pickHold(ms) {
        S.picking = true; clearTimeout(S.pickT);
        S.pickT = setTimeout(() => { S.picking = false; if (S.screen === 'editor') { renderGrid(); renderVariants(); } }, ms || 400);
    }
    function renderGridOnce() {
        const it = activeItem();
        if (!it) return;
        const max = itemMax(it);
        const min = it.selectorType === 'bodySelector' ? 1 : 0;
        el.gridTools.classList.add('hidden');
        el.gridEmpty.classList.toggle('hidden', max > 0);
        if (max <= 0) { el.grid.replaceChildren(); return; }
        const total = max - min + 1;
        const had = document.activeElement && document.activeElement.classList && document.activeElement.classList.contains('jpick-range');
        el.grid.replaceChildren(makePicker({
            count: total, index: clamp(toInt(it.value) - min, 0, total - 1),
            label: i => (i + min === 0 ? t('clothing_none_slot', 'None') : String(i + min)),
            caption: i => (i + min === 0 ? t('clothing_none_slot', 'None') : `${t('clothing_style', 'Style')} \u2066${i + min} / ${max}\u2069`),
            apply: i => setItemValue(it, i + min),
        }));
        if (had) { const f = el.grid.querySelector('.jpick-range'); if (f) f.focus(); }
    }
    function stepPage(delta) {
        const it = activeItem(); if (!it) return;
        const pages = Math.max(1, Math.ceil(itemMax(it) / tilesPer()));
        S.page = clamp(S.page + delta, 0, pages - 1);
        renderGrid();
    }
    function jumpToNumber(n, select) {
        const it = activeItem(); if (!it) return;
        const max = itemMax(it);
        const v = clamp(toInt(n), 1, Math.max(1, max));
        if (max <= 0) return;
        S.page = Math.floor((v - 1) / tilesPer());
        if (select) setItemValue(it, v); else renderGrid();
    }

    function renderVariants() { syncCardPickers(); }

    function smartBodyFit(button) {
        post('smartBodyFit', {}).then(res => {
            if (!button || !res || res.ok === false) return;
            const original = button.textContent;
            button.textContent = t('clothing_smart_body_success', 'Body auto-fitted');
            setTimeout(() => { if (button.isConnected) button.textContent = original; }, 2200);
        });
    }

    // ---- cart + summary
    function renderCart() {
        const c = S.cart;
        el.cartCount.textContent = String(c.count);
        el.cartMini.textContent = c.free ? t('clothing_free', 'Free') : money(c.total);
        el.cartLines.replaceChildren(...(c.lines.length ? c.lines.map(l => {
            const it = itemOf(l.category);
            return h('div', { class: 'line' },
                h('div', {}, h('div', { class: 'l-name', text: String(l.label || l.category) }),
                    h('div', { class: 'l-sub', text: it ? itemState(it) : '' })),
                h('span', { class: 'l-price num', text: c.free ? t('clothing_free', 'Free') : money(l.price) }),
                h('button', {
                    type: 'button', class: 'icon-btn', title: t('clothing_remove_line', 'Remove from cart (reverts this piece)'),
                    'aria-label': t('clothing_remove_line', 'Remove from cart (reverts this piece)'),
                    onclick: () => post('cartRemove', { category: l.category }),
                }, icon('close')));
        }) : [h('p', { class: 'empty', text: t('clothing_cart_empty', 'Your cart is empty. Try something on to add it here.') })]));

        const rows = [];
        if (!c.free) {
            rows.push(totalRow(t('clothing_subtotal', 'Subtotal'), money(c.subtotal)));
            if (c.percent > 0) rows.push(totalRow(tf('clothing_discount_pct', 'Discount (%d%%)', c.percent), '-' + money(c.discount)));
            if (c.base > 0) rows.push(totalRow(t('clothing_outfit_base', 'Outfit base price'), money(c.base)));
        }
        rows.push(totalRow(t('clothing_total', 'Total'), c.free ? t('clothing_free', 'Free') : money(c.total), true));
        el.cartTotals.replaceChildren(...rows);
        el.cartPromo.textContent = promoText();
        $('drawerBuy').disabled = c.count === 0 && S.mode !== 'creator';
        $('drawerRevert').disabled = c.count === 0;
    }
    const totalRow = (label, value, strong) => h('div', { class: 'row' + (strong ? ' t' : '') }, h('span', { text: label }), h('span', { class: 'num', text: value }));

    function promoText() {
        const d = S.discounts;
        if (!d || !d.enabled || S.cart.free) return '';
        const parts = [];
        if (d.sale > 0) parts.push(tf('clothing_promo_sale', 'Store sale: %d%% off.', d.sale));
        const tiers = arr(d.bulk).filter(b => b && b.percent > 0).sort((a, b) => a.min - b.min);
        const next = tiers.find(b => S.cart.count < b.min);
        if (next) parts.push(tf('clothing_promo_bulk', 'Add %d more piece(s) for %d%% off.', next.min - S.cart.count, next.percent));
        return parts.join(' ');
    }

    function renderSummary() {
        const c = S.cart;
        const count = c.count;
        const lead = S.mode === 'creator' ? t('clothing_lead_creator', 'Your first outfit is free')
            : (count === 0 ? t('clothing_lead_none', 'Nothing in the cart yet')
                : tf(count === 1 ? 'clothing_lead_one' : 'clothing_lead_many', count === 1 ? '%d piece in the cart' : '%d pieces in the cart', count));
        el.summaryLead.textContent = lead;
        const figs = [];
        if (c.free) {
            figs.push(fig(t('clothing_total', 'Total'), t('clothing_free', 'Free'), 'total'));
        } else {
            if (c.percent > 0 || c.base > 0) figs.push(fig(t('clothing_subtotal', 'Subtotal'), money(c.subtotal), c.percent > 0 ? 'strike' : ''));
            if (c.percent > 0) figs.push(fig(tf('clothing_discount_pct', 'Discount (%d%%)', c.percent), '-' + money(c.discount), 'disc'));
            if (c.base > 0) figs.push(fig(t('clothing_outfit_base', 'Outfit base price'), money(c.base), ''));
            figs.push(fig(t('clothing_total', 'Total'), money(c.total), 'total'));
        }
        el.figures.replaceChildren(...figs);
        el.btnBuy.disabled = S.pendingBuy || (count === 0 && S.mode !== 'creator');
        el.btnBuy.textContent = S.mode === 'creator' ? t('clothing_save_continue', 'Save & continue')
            : (S.mode === 'single' ? t('clothing_buy', 'Buy') : (S.mode === 'modify' ? t('clothing_review_save', 'Review & save') : t('clothing_review_buy', 'Review & buy')));
    }
    function fig(label, value, kind) {
        const f = h('div', { class: 'fig ' + (kind || '') }, h('small', { text: label }));
        const b = h('b', { class: 'num', text: value });
        f.append(kind === 'strike' ? h('s', { class: 'num', text: value }) : b);
        return f;
    }

    function onCartUpdate(m) {
        const prevCount = S.cart.count;
        S.cart = {
            lines: arr(m.lines).map(l => ({ category: String(l.category), label: String(l.label || l.category), model: toInt(l.model), price: Number(l.price) || 0 })),
            count: toInt(m.count), subtotal: Number(m.subtotal) || 0, percent: Number(m.percent) || 0,
            discount: Number(m.discount) || 0, base: Number(m.base) || 0, total: Number(m.total) || 0, free: m.free === true,
        };
        if (S.screen !== 'editor') return;
        renderRail(); renderCards(); renderCart(); renderSummary();
        if (S.cart.count !== prevCount) {
            el.cartCount.classList.remove('bump'); void el.cartCount.offsetWidth; el.cartCount.classList.add('bump');
        }
    }

    function onItemsSync(m) {
        arr(m.items).forEach(n => {
            const it = itemOf(n.id);
            if (!it) return;
            if (S.cardDragging !== it.id && !coalesced.has('item:' + it.id)) it.value = toInt(n.value);
            if (n.clothingMode) it.clothingMode = n.clothingMode;
            if (n.mpCount !== undefined) it.mpCount = n.mpCount;
            if (n.npcCount !== undefined) it.npcCount = n.npcCount;
            if (n.totalAmount !== undefined) it.totalAmount = n.totalAmount;
        });
        renderCards();
        const it = activeItem();
        if (it) { renderModeSeg(it); renderGrid(); }
    }

    function onSmartBodySync(m) {
        const bodies = m.bodies || {};
        Object.keys(bodies).forEach(id => {
            const it = itemOf(id), b = bodies[id] || {};
            if (!it || it.selectorType !== 'bodySelector') return;
            it.bodyMode = b.mode === 'npc' ? 'npc' : 'mp';
            it.value = Math.max(1, toInt(b.value, 1));
        });
        renderCards();
        const it = activeItem();
        if (it && it.selectorType === 'bodySelector') { renderModeSeg(it); renderGrid(); }
    }

    // ---- actions: cart / revert / cancel / buy
    function revertAll() {
        if (S.cart.count === 0) return;
        post('revertTryOn', {});
    }
    function askClearAll() {
        confirmDialog(t('clothing_warning', 'Warning!'), t('clothing_clear_all_confirm', 'Take every piece off? Nothing is bought until you confirm.'),
            t('clothing_clear_all', 'Clear all'), true, () => post('resetOutfit', {}));
    }
    function requestCancel() {
        if (S.mode === 'creator') { post('backToOutfitList', {}); return; }
        if (S.cart.count > 0) {
            confirmDialog(t('clothing_discard_title', 'Discard these changes?'),
                t('clothing_discard_text', 'The pieces in your cart will not be bought and your clothes go back to normal.'),
                t('clothing_discard', 'Discard'), true, () => post('backToOutfitList', {}));
        } else {
            post('backToOutfitList', {});
        }
    }
    function requestCloseAll() {
        if (S.mode === 'creator') return;
        if (S.cart.count > 0) {
            confirmDialog(t('clothing_discard_title', 'Discard these changes?'),
                t('clothing_discard_text', 'The pieces in your cart will not be bought and your clothes go back to normal.'),
                t('clothing_discard', 'Discard'), true, () => post('closeoutfitmenu', {}));
        } else {
            post('closeoutfitmenu', {});
        }
    }

    function startPurchase() {
        if (S.pendingBuy || S.screen !== 'editor') return;
        if (S.mode === 'creator') { submitPurchase('Default'); return; }
        if (S.cart.count === 0) { toast(t('clothing_err_no_changes', 'Nothing changed yet.'), 'err'); return; }
        openReview();
    }

    function openReview() {
        const c = S.cart;
        S.acceptTotal = null;
        const lines = h('div', { class: 'scroll review' }, c.lines.map(l => h('div', { class: 'line', style: 'grid-template-columns:1fr auto' },
            h('div', { class: 'l-name', text: l.label }), h('span', { class: 'l-price num', text: money(l.price) }))));
        const totals = h('div', { class: 'totals', id: 'reviewTotals' });
        const fillTotals = () => {
            const rows = [totalRow(t('clothing_subtotal', 'Subtotal'), money(c.subtotal))];
            if (c.percent > 0) rows.push(totalRow(tf('clothing_discount_pct', 'Discount (%d%%)', c.percent), '-' + money(c.discount)));
            if (c.base > 0) rows.push(totalRow(t('clothing_outfit_base', 'Outfit base price'), money(c.base)));
            rows.push(totalRow(t('clothing_total', 'Total'), S.acceptTotal !== null ? money(S.acceptTotal) : money(c.total), true));
            totals.replaceChildren(...rows);
        };
        fillTotals();
        const nodes = [lines, totals];
        let nameInput = null;
        if (S.mode === 'default') {
            nameInput = h('input', { type: 'text', id: 'outfitName', maxlength: String(S.ui.nameMax), autocomplete: 'off', placeholder: t('clothing_name_placeholder', 'Name this outfit') });
            const counter = h('span', { class: 'num dim', text: `0 / ${S.ui.nameMax}` });
            nameInput.addEventListener('input', () => { nameInput.classList.remove('bad'); counter.textContent = `${[...nameInput.value].length} / ${S.ui.nameMax}`; });
            nodes.push(h('div', { class: 'field' }, h('label', { for: 'outfitName' }, h('span', { text: t('clothing_outfit_name', 'Outfit name') }), counter), nameInput));
        }
        nodes.push(h('div', { class: 'err', id: 'modalErr' }));
        const confirmBtn = { id: 'reviewConfirm', label: c.total > 0 ? tf('clothing_pay', 'Pay %s', money(c.total)) : t('clothing_confirm', 'Confirm'), kind: 'primary', onClick: () => go() };
        const go = () => {
            if (S.pendingBuy) return;
            let name = '';
            if (nameInput) {
                name = nameInput.value.replace(/\s+/g, ' ').trim();
                const len = [...name].length;
                if (len < S.ui.nameMin || len > S.ui.nameMax) {
                    nameInput.classList.add('bad');
                    modalError(tf('clothing_name_rule', 'Use %d to %d characters.', S.ui.nameMin, S.ui.nameMax));
                    nameInput.focus();
                    return;
                }
            }
            submitPurchase(name);
        };
        openModal({
            title: S.mode === 'modify' ? t('clothing_review_modify', 'Review changes') : (S.mode === 'single' ? t('clothing_review_single', 'Review purchase') : t('clothing_review_title', 'Review your purchase')),
            text: S.mode === 'default' ? t('clothing_review_text', 'You are still only trying these on. Confirm to buy and save them as an outfit.') : null,
            nodes,
            actions: [{ label: t('clothing_back_to_try', 'Keep trying'), onClick: closeModal }, confirmBtn],
            onEnter: go,
            onClose: () => { if (!S.pendingBuy) S.acceptTotal = null; },
        });
        modal.refreshTotals = fillTotals;
    }

    function submitPurchase(name) {
        S.pendingBuy = true;
        renderSummary();
        const confirm = $('reviewConfirm');
        if (confirm) { confirm.disabled = true; confirm.textContent = t('clothing_working', 'Working...'); }
        const accept = S.acceptTotal !== null ? { acceptTotal: S.acceptTotal } : {};
        let request;
        if (S.mode === 'single') request = post('buySingleItem', accept);
        else if (S.mode === 'modify') request = post('saveOutfit', accept);
        else request = post('createOutfit', Object.assign({ outfitName: name }, accept));
        if (S.buyTimer) clearTimeout(S.buyTimer);
        S.buyTimer = setTimeout(() => unlockPurchase('save_timeout'), 24000);
        request.then(res => {
            if (res && res.ok === false) unlockPurchase(res.error || 'save_failed');
            else if (res === null && S.pendingBuy) unlockPurchase('save_failed');
        });
    }

    function unlockPurchase(reason, total) {
        if (S.buyTimer) { clearTimeout(S.buyTimer); S.buyTimer = 0; }
        S.pendingBuy = false;
        renderSummary();
        const confirm = $('reviewConfirm');
        const message = errText(reason);
        if (reason === 'price_changed' && Number(total) >= 0 && modal) {
            S.acceptTotal = Number(total);
            if (modal.refreshTotals) modal.refreshTotals();
            if (confirm) confirm.textContent = tf('clothing_pay', 'Pay %s', money(S.acceptTotal));
            modalError(tf('clothing_price_changed_to', 'The price is now %s. Press the button again to accept it.', money(S.acceptTotal)), 'warn');
        } else {
            modalError(message);
            if (confirm) confirm.textContent = t('clothing_try_again', 'Try again');
            toast(message, 'err');
        }
        if (confirm) confirm.disabled = false;
    }

    function onSaveResult(m) {
        if (m.ok === true) {
            if (S.buyTimer) { clearTimeout(S.buyTimer); S.buyTimer = 0; }
            S.pendingBuy = false;
            closeModal();
            return;
        }
        unlockPurchase(m.error || 'save_failed', m.total);
    }

    // ============================================================== OUTFITS
    const oEl = { root: $('outfits'), grid: $('oGrid'), empty: $('oEmpty'), count: $('oCount'), bar: $('oBar'), meter: $('oMeter'), shop: $('oShop'), search: $('oSearch'), stop: $('oStopPreview') };

    function openOutfits(m) {
        const now = Date.now();
        if (now - S.lastListOpen < 250 && S.screen === 'outfits') return;
        S.lastListOpen = now;
        S.screen = 'outfits';
        S.outfits = arr(m.outfits);
        S.maxOutfits = toInt(m.maxOutfits);
        S.hasSingle = m.hasSingleItems === true;
        S.wardrobe = m.wardrobe === true;
        S.shopName = String(m.shopName || '');
        S.discounts = Object.assign({ enabled: false, sale: 0, bulk: [], max: 50 }, m.discounts || {});
        S.previewId = null; S.outfitFilter = ''; oEl.search.value = '';
        applyUiConfig(m);
        closeModal();
        hideAllScreensExcept('outfits');
        oEl.root.classList.remove('hidden');
        buildViewControls($('oView'));
        oEl.shop.textContent = S.wardrobe ? t('clothing_wardrobe', 'Wardrobe') : shopLabel(S.shopName);
        renderOutfits();
    }
    function closeOutfits() {
        if (S.screen === 'outfits') S.screen = 'none';
        closeModal();
        oEl.root.classList.add('hidden');
        stopHold();
        dropCoalesced();
    }

    function renderOutfits() {
        const total = S.outfits.length;
        const max = S.maxOutfits;
        oEl.count.textContent = max > 0 ? tf('clothing_outfit_count', '%d of %d outfits', total, max) : tf('clothing_outfit_count_unlimited', '%d outfits', total);
        oEl.meter.classList.toggle('full', max > 0 && total >= max);
        oEl.bar.parentNode.classList.toggle('hidden', max <= 0);
        oEl.bar.style.transform = `scaleX(${max > 0 ? clamp(total / max, 0, 1) : 0})`;
        oEl.stop.classList.toggle('hidden', !S.previewId);

        const q = S.outfitFilter.trim().toLowerCase();
        const list = S.outfits.filter(o => !q || String(o.name || '').toLowerCase().includes(q));
        const full = max > 0 && total >= max;

        const nodes = [];
        const add = h('button', {
            type: 'button', class: 'oslot add' + (full ? ' locked' : ''), disabled: full ? true : null, id: 'oNew',
            title: full ? t('clothing_err_outfit_limit', 'You have reached the maximum number of saved outfits') : t('clothing_create_new_outfit', 'Create New Outfit'),
            onclick: () => { if (!full) post('createNewOutfit', {}); },
        }, h('span', { class: 'plus', text: '+' }), h('span', { text: t('clothing_create_new_outfit', 'Create New Outfit') }),
            full ? h('span', { class: 'chip danger', text: t('clothing_limit_reached', 'Limit reached') }) : null);
        nodes.push(add);
        if (S.hasSingle) {
            nodes.push(h('button', { type: 'button', class: 'oslot add', id: 'oSingle', onclick: () => post('openSingleItemMenu', {}) },
                h('span', { class: 'plus', text: '+' }), h('span', { text: t('clothing_buy_single_item', 'Buy single item') })));
        }
        list.forEach(o => nodes.push(outfitSlot(o)));
        oEl.grid.replaceChildren(...nodes);
        oEl.empty.classList.toggle('hidden', total > 0 || q !== '');
    }

    function outfitSlot(o) {
        const id = String(o.id);
        const previewing = S.previewId === id;
        const act = (iconName, key, fallback, fn, cls) => h('button', {
            type: 'button', class: 'icon-btn ' + (cls || ''), title: t(key, fallback), 'aria-label': t(key, fallback), onclick: fn,
        }, icon(iconName));
        return h('div', { class: 'oslot' + (o.selected ? ' worn' : '') + (previewing ? ' previewing' : ''), dataset: { id } },
            h('div', { class: 'o-name', title: String(o.name || ''), text: String(o.name || '') || t('clothing_unnamed', 'Outfit') }),
            h('div', { class: 'o-meta' },
                h('span', { text: tf('clothing_pieces', '%d pieces', toInt(o.pieces)) }),
                o.selected ? h('span', { class: 'chip ok', text: t('clothing_tag_worn', 'Worn') }) : null,
                previewing ? h('span', { class: 'chip on', text: t('clothing_tag_preview', 'Previewing') }) : null),
            h('div', { class: 'o-actions' },
                act('eye', 'clothing_preview_outfit', 'Preview outfit', () => { S.previewId = id; post('showOutfit', { outfit: id }); renderOutfits(); }),
                act('check', 'clothing_equip_outfit', 'Wear outfit', () => post('equipOutfit', { outfit: id }), 'go'),
                act('pencil', 'clothing_modify_outfit', 'Modify outfit', () => post('modifyOutfit', { outfit: id })),
                act('tag', 'clothing_rename_outfit', 'Rename outfit', () => askRename(o)),
                h('button', {
                    type: 'button', class: 'icon-btn', title: `${t('clothing_buy_outfit_item', 'Buy outfit item')} - ${money(o.ItemPrice)}`,
                    'aria-label': t('clothing_buy_outfit_item', 'Buy outfit item'), onclick: () => post('recoverOutfit', { outfit: id }),
                }, icon('bag')),
                act('trash', 'clothing_delete_outfit', 'Delete outfit', () => askDelete(o), 'del')));
    }

    function askDelete(o) {
        confirmDialog(t('clothing_warning', 'Warning!'), `${t('clothing_delete_confirm', 'Are you sure you want to delete')} "${String(o.name || '')}"?`,
            t('clothing_delete', 'Delete'), true, () => post('deleteOutfit', { outfit: String(o.id) }));
    }

    function askRename(o) {
        const input = h('input', { type: 'text', id: 'renameInput', maxlength: String(S.ui.nameMax), autocomplete: 'off' });
        input.value = String(o.name || '');
        const go = () => {
            const name = input.value.replace(/\s+/g, ' ').trim();
            const len = [...name].length;
            if (len < S.ui.nameMin || len > S.ui.nameMax) {
                input.classList.add('bad');
                modalError(tf('clothing_name_rule', 'Use %d to %d characters.', S.ui.nameMin, S.ui.nameMax));
                return;
            }
            post('renameOutfit', { outfit: String(o.id), name }).then(res => {
                if (res && res.ok) { closeModal(); }
                else modalError(errText(res && res.error));
            });
        };
        input.addEventListener('input', () => input.classList.remove('bad'));
        openModal({
            title: t('clothing_rename_outfit', 'Rename outfit'),
            nodes: [h('div', { class: 'field' }, h('label', { for: 'renameInput' }, h('span', { text: t('clothing_outfit_name', 'Outfit name') })), input), h('div', { class: 'err', id: 'modalErr' })],
            actions: [{ label: t('clothing_cancel', 'Cancel'), onClick: closeModal }, { label: t('clothing_save', 'Save'), kind: 'primary', onClick: go }],
            onEnter: go,
        });
    }

    // ================================================================= F1 panel
    const wEl = { root: $('wearable'), rows: $('wRows'), naked: $('wNaked'), nakedBtn: $('wNakedBtn') };

    function openWearable(m) {
        S.screen = 'wearable';
        S.w.quick = m.quickWearable === true;
        S.w.items = arr(m.myItems);
        S.w.outfitId = m.outfitId || 0;
        S.w.tab = 1;
        S.w.loading = m.loading === true;
        S.w.naked = false;
        closeModal();
        hideAllScreensExcept('wearable');
        wEl.root.classList.remove('hidden');
        buildViewControls($('wView'));
        wEl.naked.classList.toggle('hidden', S.w.quick);
        $('wTabClothes').classList.add('is-on'); $('wTabSkin').classList.remove('is-on');
        renderNakedBtn();
        renderWearable();
    }
    function refreshWearable(m) {
        if (S.screen !== 'wearable') return;
        S.w.items = arr(m.myItems);
        if (m.outfitId !== undefined && m.outfitId !== null) S.w.outfitId = m.outfitId;
        S.w.loading = m.loading === true;
        renderWearable();
    }
    function closeWearable() {
        if (S.screen === 'wearable') S.screen = 'none';
        wEl.root.classList.add('hidden');
    }
    function renderNakedBtn() {
        wEl.nakedBtn.textContent = S.w.naked ? t('clothing_yes', 'Yes') : t('clothing_no', 'No');
        wEl.nakedBtn.classList.toggle('is-on', S.w.naked);
    }
    function renderWearable() {
        if (S.w.loading) { wEl.rows.replaceChildren(h('p', { class: 'empty', text: t('clothing_loading_equipped', 'Loading equipped clothing...') })); return; }
        const visible = S.w.items.filter(i => toInt(i.category) === S.w.tab);
        if (!visible.length) {
            wEl.rows.replaceChildren(h('p', { class: 'empty', text: S.w.quick ? t('clothing_no_options_equipped', 'No options available for the equipped clothing.') : t('clothing_no_options', 'No options available.') }));
            return;
        }
        wEl.rows.replaceChildren(...visible.map(item => {
            const id = String(item.id);
            if (item.selectorType === 'smartBody') {
                return h('div', { class: 'wrow' }, h('span', { class: 'w-name', text: t('clothing_smart_body_title', 'Body fit') }),
                    h('button', { type: 'button', class: 'btn small', text: t('clothing_smart_body_button', 'Auto-fit body'), onclick: ev => smartBodyFit(ev.currentTarget) }));
            }
            if (item.selectorType === 'button') {
                return h('div', { class: 'wrow' }, h('span', { class: 'w-name', text: String(item.name || id) }),
                    h('button', { type: 'button', class: 'btn small', text: String(item.buttonText || t('clothing_on_off', 'On / Off')), onclick: () => post('invertActiveCategory', { category: id }) }));
            }
            const max = toInt(item.totalAmount || item.wearableCount, 10);
            const min = item.selectorType === 'bodySelector' ? 1 : 0;
            const val = h('span', { class: 'w-val num', text: String(toInt(item.value)) });
            const set = v => {
                item.value = clamp(toInt(v), min, max);
                val.textContent = String(item.value);
                postLatest('my:' + id, 'changeMyOutfitVar', { category: id, menu: item.category, item: item.value });
            };
            return h('div', { class: 'wrow' },
                h('div', {}, h('div', { class: 'w-name', text: String(item.name || id) }), val),
                h('div', { class: 'c-step' },
                    h('button', { type: 'button', 'aria-label': t('clothing_prev', 'Previous'), onclick: () => set(toInt(item.value) - 1) }, icon('left', 'flip')),
                    h('button', { type: 'button', 'aria-label': t('clothing_next', 'Next'), onclick: () => set(toInt(item.value) + 1) }, icon('right', 'flip'))));
        }));
    }

    // ============================================================ message router
    window.addEventListener('message', event => {
        const m = event.data;
        if (!m || typeof m !== 'object') return;
        if (m.language && window.JrsI18n && (m.language === 'en' || m.language === 'ar')) window.JrsI18n.setLanguage(m.language);
        switch (m.type) {
            case 'openOutfitMenu': openEditor(m); break;
            case 'closeOutfitMenu': closeEditor(); break;
            case 'openOutfitListMenu': openOutfits(m); break;
            case 'refreshOutfitList':
                if (S.screen === 'outfits') { S.outfits = arr(m.outfits); S.maxOutfits = toInt(m.maxOutfits); if (S.previewId && !S.outfits.some(o => String(o.id) === S.previewId)) S.previewId = null; renderOutfits(); }
                break;
            case 'closeOutfitListMenu': closeOutfits(); break;
            case 'openMyOutfitMenu': openWearable(m); break;
            case 'refreshMyOutfitMenu': refreshWearable(m); break;
            case 'closeMyOutfitMenu': closeWearable(); break;
            case 'smartBodySync': onSmartBodySync(m); break;
            case 'itemsSync': onItemsSync(m); break;
            case 'cartUpdate': onCartUpdate(m); break;
            case 'outfitSaveResult': onSaveResult(m); break;
            case 'forceClose':
                closeEditor(); closeOutfits(); closeWearable(); closeModal(); S.screen = 'none';
                break;
            case 'clipboard':
                if (typeof m.data === 'string' && m.data.length < 300) {
                    const ta = h('textarea', {}); ta.value = m.data; document.body.append(ta); ta.select();
                    try { document.execCommand('copy'); } catch (_) { /* ignore */ }
                    ta.remove();
                }
                break;
            default: break;
        }
    });

    // ================================================================== wiring
    $('btnClose').addEventListener('click', requestCloseAll);
    $('btnCancel').addEventListener('click', requestCancel);
    $('btnBuy').addEventListener('click', startPurchase);
    $('btnCart').addEventListener('click', toggleCart);
    $('drawerClose').addEventListener('click', toggleCart);
    $('drawerBuy').addEventListener('click', () => { toggleCart(); startPurchase(); });
    $('drawerRevert').addEventListener('click', revertAll);
    el.slotNone.addEventListener('click', () => { const it = activeItem(); if (it) setItemValue(it, 0); });
    $('pagePrev').addEventListener('click', () => stepPage(-1));
    $('pageNext').addEventListener('click', () => stepPage(1));
    el.jump.addEventListener('keydown', e => { if (e.key === 'Enter') { e.preventDefault(); jumpToNumber(el.jump.value, true); el.jump.value = ''; } });
    el.search.addEventListener('input', () => {
        S.search = el.search.value;
        const q = S.search.trim();
        if (/^\d+$/.test(q)) jumpToNumber(q, false);
        renderRail(); renderCards();
    });
    el.search.addEventListener('keydown', e => {
        if (e.key === 'Enter' && /^\d+$/.test(el.search.value.trim())) { e.preventDefault(); jumpToNumber(el.search.value.trim(), true); }
    });
    oEl.search.addEventListener('input', () => { S.outfitFilter = oEl.search.value; renderOutfits(); });
    $('oClose').addEventListener('click', () => post('closeoutfitmenu', {}));
    oEl.stop.addEventListener('click', () => { S.previewId = null; post('stopPreview', {}); renderOutfits(); });
    $('wClose').addEventListener('click', () => post('closeMyOutfitMenu', {}));
    $('wTabClothes').addEventListener('click', () => { S.w.tab = 1; $('wTabClothes').classList.add('is-on'); $('wTabSkin').classList.remove('is-on'); renderWearable(); });
    $('wTabSkin').addEventListener('click', () => { S.w.tab = 2; $('wTabSkin').classList.add('is-on'); $('wTabClothes').classList.remove('is-on'); renderWearable(); post('smartBodyFit', {}); });
    $('wSave').addEventListener('click', () => post('saveMyOutfit', { outfitId: S.w.outfitId }));
    $('wReset').addEventListener('click', () => post('resetMyOutfit', { outfitId: S.w.outfitId }));
    $('wNakedBtn').addEventListener('click', () => {
        S.w.naked = !S.w.naked; renderNakedBtn();
        post('isNaked', { naked: S.w.naked ? 'true' : 'false' });
    });

    // single focused layer: while the cart drawer is open the editor panel (footer, totals) is hidden behind it
    new MutationObserver(() => el.app.classList.toggle('cart-open', !el.drawer.classList.contains('hidden'))).observe(el.drawer, { attributes: true, attributeFilter: ['class'] });
    function toggleCart() {
        if (S.screen !== 'editor' || true) { el.drawer.classList.add('hidden'); return; } // cart removed: totals live in the footer
        el.drawer.classList.toggle('hidden');
        if (!el.drawer.classList.contains('hidden')) renderCart();
    }


    document.addEventListener('contextmenu', e => e.preventDefault());

    // ============================================================ ped zone (mouse only)
    // A transparent layer under every panel: left-drag = rotate, wheel = zoom, right/middle-drag = move the camera.
    // Inert (and hidden) while any dialog is open or no tailor screen is showing. Nothing keeps running after release:
    // pointerup / cancel / blur / visibilitychange stop it, and a 400 ms no-move watchdog ends a stuck drag.
    const ZONE = { ROTATE_MS: 110, ROTATE_IDLE_MS: 230, WHEEL_MS: 60, PAN_MS: 70, SAFETY_MS: 400 };
    const zone = { el: null, drag: null, safety: 0, rot: { on: false, last: 0, idle: 0, acc: 0, accT: 0 }, wheel: { acc: 0, t: 0 } };
    function screenShown() { return ['app', 'outfits', 'wearable'].some(id => { const n = $(id); return !!n && !n.classList.contains('hidden'); }); }
    function dialogOpen() {
        return !!modal || !!document.querySelector('#overlays .modal-back, #overlays [role="dialog"], [aria-modal="true"]:not(.hidden)');
    }
    function zoneRotStop() {
        clearTimeout(zone.rot.idle);
        if (!zone.rot.on) return;
        zone.rot.on = false;
        post('clothingRotateStop', {});
    }
    function zoneRotStart(dir, speed) {
        const now = performance.now();
        if (zone.rot.on && now - zone.rot.last < ZONE.ROTATE_MS - 10) return;
        zone.rot.on = true; zone.rot.last = now;
        post('clothingRotateStart', { dir, speed: clamp(speed, 0.1, 4) });
        clearTimeout(zone.rot.idle);
        zone.rot.idle = setTimeout(zoneRotStop, ZONE.ROTATE_IDLE_MS);
    }
    function zoneStopDrag() {
        clearTimeout(zone.safety);
        zone.rot.acc = 0;
        if (zone.drag) { zone.drag = null; if (zone.el) zone.el.classList.remove('is-grab'); }
        zoneRotStop();
    }
    function zoneArmSafety() {
        clearTimeout(zone.safety);
        zone.safety = setTimeout(() => { if (zone.drag && Date.now() - zone.drag.lastMove > ZONE.SAFETY_MS - 20) zoneStopDrag(); }, ZONE.SAFETY_MS);
    }
    function buildZone() {
        const layer = h('div', { id: 'pedZone', class: 'ped-zone hidden', 'aria-hidden': 'true' });
        layer.addEventListener('contextmenu', e => e.preventDefault());
        layer.addEventListener('pointerdown', e => {
            if (dialogOpen() || ![0, 1, 2].includes(e.button)) return;
            zone.drag = { id: e.pointerId, mode: e.button === 0 ? 'rotate' : 'move', ax: 0, ay: 0, x: e.clientX, y: e.clientY, lastPan: 0, lastMove: Date.now() };
            try { layer.setPointerCapture(e.pointerId); } catch (_) { /* ignore */ }
            layer.classList.add('is-grab'); zoneArmSafety(); e.preventDefault();
        });
        layer.addEventListener('pointermove', e => {
            const d = zone.drag; if (!d || e.pointerId !== d.id) return;
            if (dialogOpen() || e.buttons === 0) { zoneStopDrag(); return; }
            const dx = e.clientX - d.x, dy = e.clientY - d.y; d.x = e.clientX; d.y = e.clientY; d.lastMove = Date.now();
            if (d.mode === 'rotate') {
                const now = performance.now(); zone.rot.acc += dx;
                if (now - zone.rot.accT > ZONE.ROTATE_MS) { const dist = zone.rot.acc; zone.rot.acc = 0; zone.rot.accT = now; if (dist) zoneRotStart(dist > 0 ? -1 : 1, Math.abs(dist) / 30); }
            } else {
                const now = performance.now(); d.ax += dx; d.ay += dy;
                if (now - d.lastPan >= ZONE.PAN_MS && (Math.abs(d.ax) >= 3 || Math.abs(d.ay) >= 3)) {
                    post('clothingCameraMove', { dx: clamp(d.ax / 60, -1, 1), dy: clamp(-d.ay / 60, -1, 1) });
                    d.ax = 0; d.ay = 0; d.lastPan = now;
                }
            }
            zoneArmSafety();
        });
        ['pointerup', 'pointercancel', 'lostpointercapture'].forEach(n => layer.addEventListener(n, zoneStopDrag));
        layer.addEventListener('wheel', e => {
            e.preventDefault();
            if (dialogOpen()) return;
            zone.wheel.acc += e.deltaY < 0 ? 1 : -1;
            if (!zone.wheel.t) zone.wheel.t = setTimeout(() => {
                const step = clamp(zone.wheel.acc, -3, 3); zone.wheel.acc = 0; zone.wheel.t = 0;
                if (step) post('clothingZoom', { step });
            }, ZONE.WHEEL_MS);
        }, { passive: false });
        document.body.insertBefore(layer, document.body.firstChild);
        zone.el = layer;
    }
    function syncZone() {
        if (!zone.el) return;
        const on = screenShown() && !dialogOpen();
        zone.el.classList.toggle('hidden', !on);
        if (!on) zoneStopDrag();
        if (!screenShown() && S.handsUp) {            // every screen closed: Lua ends the pose with the camera
            S.handsUp = false;
            document.querySelectorAll('.jcam-pose .jcam-chip').forEach(c => { const isOn = c.dataset.pose !== 'handsup'; c.classList.toggle('is-on', isOn); c.setAttribute('aria-pressed', isOn ? 'true' : 'false'); });
        }
        if (!screenShown()) stopHold();
    }
    window.addEventListener('blur', zoneStopDrag);
    document.addEventListener('visibilitychange', zoneStopDrag);
    buildZone();
    {
        const mo = new MutationObserver(syncZone);
        ['app', 'outfits', 'wearable'].forEach(id => mo.observe($(id), { attributes: true, attributeFilter: ['class'] }));
        mo.observe($('overlays'), { childList: true, subtree: true, attributes: true, attributeFilter: ['class', 'aria-modal'] });
        syncZone();
    }

    // ================================================================ keyboard
    // Mouse-only shop: keys never rotate, zoom, move, pose or change category / style. What stays: typing in the
    // search boxes, Esc (closes a dialog, clears a field, goes back) and Enter (confirms a dialog).
    document.addEventListener('keydown', e => {
        if (e.ctrlKey || e.altKey || e.metaKey) return;
        const tag = e.target && e.target.tagName;
        const typing = tag === 'INPUT' || tag === 'TEXTAREA';

        if (modal) {
            if (e.key === 'Escape') { e.preventDefault(); if (!S.pendingBuy) closeModal(); }
            else if (e.key === 'Enter' && tag !== 'BUTTON') { e.preventDefault(); if (modal.cfg.onEnter) modal.cfg.onEnter(); }
            return;
        }

        if (e.key === 'Escape') {
            e.preventDefault();
            if (typing) { if (e.target.value) e.target.value = ''; e.target.blur(); if (e.target === el.search) { S.search = ''; renderRail(); renderCards(); } if (e.target === oEl.search) { S.outfitFilter = ''; renderOutfits(); } return; }
            if (S.screen === 'editor') { if (!el.drawer.classList.contains('hidden')) toggleCart(); else requestCloseAll(); }
            else if (S.screen === 'outfits') post('closeoutfitmenu', {});
            else if (S.screen === 'wearable') post('closeMyOutfitMenu', {});
        }
    });

    // Keep dir attribute in sync with the language so logical CSS flips.
    function syncDir() { document.documentElement.dir = window.JrsI18n && window.JrsI18n.isRTL() ? 'rtl' : 'ltr'; }
    if (window.JrsI18n) {
        window.JrsI18n.onChange(() => {
            syncDir(); labelTablists();
            if (S.screen === 'editor') { renderAll(); buildViewControls($('viewBox')); const it = activeItem(); if (it) renderModeSeg(it); }
            else if (S.screen === 'outfits') { renderOutfits(); buildViewControls($('oView')); }
            else if (S.screen === 'wearable') { renderWearable(); buildViewControls($('wView')); }
        });
        syncDir();
    }
})();
