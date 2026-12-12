// Character selector - "roster" layout.
//
// A compact card list (one card per character, with its name only),
// and a dossier for the character the camera is on. The whole screen
// is built here with DOM calls (no HTML strings, no inline handlers) into
// #JrsSel. It is the only selector (the old pins mode and #ChooseCharacterMenu
// were removed); Play / Language / Delete are this file's own buttons.
//
// NUI contract (unchanged):
//   in : openSelectCharMenu / updateElemSelectCharMenu (via script.js -> onPins),
//        openSelectedCharMenu (-> onSelected), hideSelectCharMenu,
//        hideSelectedCharMenu, selectorConfig, setLanguage / jrsLanguage,
//        showCharacterLoading / hideCharacterLoading
//   out: selectedChar {pinId, pinName, panelSide}, createNewChar,
//        PlaySelectedChar, DeleteSelectedChar
//
// Also owns the character loading overlay shown after Play: an ink panel with
// the character's name and a progress bar, until the character spawns. It uses
// only this resource's own files (no cross-resource paths).
(function () {
    'use strict';

    const MAX_PIN_ID = 1000;       // pin ids are indexes into the account's character list
    const MAX_SLOTS_SHOWN = 8;
    const MAX_PICTURE_BYTES = 200 * 1024;

    const state = {
        open: false,
        pins: [],
        signature: '',
        activeId: null,         // pin id the camera is on (confirmed by Lua)
        pendingId: null,        // pin id requested, waiting for Lua
        autoSelectFailed: false,
        canCreate: false,
        current: 0,
        max: 0,
        hideTimer: null,
        lastData: null,         // last openSelectedCharMenu payload
        cache: Object.create(null),   // `${id}:${name}` -> payload, fills card stats once visited
        del: null,              // delete dialog: { id, name, phrase, step }
    };

    const refs = {};
    const $ = id => document.getElementById(id);

    // ---- helpers ----------------------------------------------------------

    const tr = (key, fallback) => (typeof JrsI18n !== 'undefined' && JrsI18n.t) ? JrsI18n.t(key, fallback) : fallback;
    // printf-lite: replaces each %s in order.
    const trf = (key, fallback, ...args) => {
        let i = 0;
        return String(tr(key, fallback)).replace(/%s/g, () => (args[i] === undefined ? '' : String(args[i++])));
    };
    const isAr = () => {
        if (typeof isSelectedCharUiArabic === 'function') return isSelectedCharUiArabic();
        return typeof JrsI18n !== 'undefined' && JrsI18n.language === 'ar';
    };

    function el(tag, cls, text, attrs) {
        const node = document.createElement(tag);
        if (cls) node.className = cls;
        if (text !== undefined && text !== null && text !== '') node.textContent = String(text);
        if (attrs) {
            Object.keys(attrs).forEach(key => {
                if (attrs[key] !== undefined && attrs[key] !== null) node.setAttribute(key, String(attrs[key]));
            });
        }
        return node;
    }

    function svgIcon(pathData, cls) {
        const ns = 'http://www.w3.org/2000/svg';
        const svg = document.createElementNS(ns, 'svg');
        svg.setAttribute('viewBox', '0 0 24 24');
        svg.setAttribute('aria-hidden', 'true');
        if (cls) svg.setAttribute('class', cls);
        const path = document.createElementNS(ns, 'path');
        path.setAttribute('d', pathData);
        svg.appendChild(path);
        return svg;
    }

    const ICON = {
        play: 'M8 5.2v13.6L19 12 8 5.2z',
        globe: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zm0 0c2.5 2.4 3.7 5.4 3.7 9s-1.2 6.6-3.7 9c-2.5-2.4-3.7-5.4-3.7-9S9.5 5.4 12 3zM3.5 9h17M3.5 15h17',
        trash: 'M5 7h14M9 7V4.5h6V7M7 7l1 13h8l1-13M10 11v6M14 11v6',
        left: 'M15 5l-7 7 7 7',
        right: 'M9 5l7 7-7 7',
        plus: 'M12 5v14M5 12h14',
        lock: 'M7 11V8a5 5 0 0 1 10 0v3M6 11h12v9H6z',
    };

    const fmtNumber = value => {
        if (typeof formatSelectedNumber === 'function') return formatSelectedNumber(value);
        const n = Number(value);
        return Number.isFinite(n) ? new Intl.NumberFormat('en-US', { maximumFractionDigits: 2 }).format(n) : '0';
    };
    const money = value => `$${fmtNumber(value)}`;
    const whole = value => String(Math.max(0, Math.floor(Number(value) || 0)));

    function setBodyMode(on) {
        document.body.classList.toggle('jsel-on', on === true);
    }

    function cancelHide() {
        if (state.hideTimer) {
            clearTimeout(state.hideTimer);
            state.hideTimer = null;
        }
    }

    function pinName(pin) {
        const fallback = tr('character_pin_fallback', 'Character');
        return String(pin && pin.name || fallback).trim() || fallback;
    }

    function safePinId(id) {
        const n = Number(id);
        if (!Number.isInteger(n) || n < 1 || n > MAX_PIN_ID) return null;
        return n;
    }

    function findPin(id) {
        return state.pins.find(p => String(p.id) === String(id)) || null;
    }

    function cacheKey(pin) {
        return `${pin.id}:${pinName(pin)}`;
    }

    function initials(name) {
        const words = String(name || '').trim().split(/\s+/).filter(Boolean);
        if (!words.length) return '?';
        const first = Array.from(words[0])[0] || '?';
        const last = words.length > 1 ? (Array.from(words[words.length - 1])[0] || '') : '';
        return (first + last).toUpperCase();
    }

    function listSignature(pins) {
        return pins.map(p => [p.id, pinName(p), p.job, p.grade, p.money, p.location, p.picture ? p.picture.length : 0, p.isDead ? 1 : 0, p.pending ? 1 : 0].join(':')).join('|')
            + `#${state.canCreate ? 1 : 0}:${state.current}:${state.max}:${isAr() ? 'ar' : 'en'}`;
    }

    function canCreateNow() {
        const current = Number(state.current);
        const maximum = Number(state.max);
        const exact = Number.isFinite(current) && Number.isFinite(maximum) && maximum > 0;
        return state.canCreate === true && (!exact || current < maximum);
    }

    // ---- dates ------------------------------------------------------------

    function parsePlayedDate(value) {
        if (value === undefined || value === null || value === '') return null;
        let date;
        const numeric = Number(value);
        if (Number.isFinite(numeric) && numeric > 0) date = new Date(numeric < 1e12 ? numeric * 1000 : numeric);
        else date = new Date(String(value).replace(' ', 'T'));
        return (date && !Number.isNaN(date.getTime())) ? date : null;
    }

    function absoluteDate(date) {
        const dd = String(date.getDate()).padStart(2, '0');
        const mm = String(date.getMonth() + 1).padStart(2, '0');
        return `${dd}/${mm}/${date.getFullYear()}`;
    }

    function relativeDate(date) {
        const days = Math.max(0, Math.floor((Date.now() - date.getTime()) / 86400000));
        if (days === 0) return tr('jsel.today', 'Today');
        if (days === 1) return tr('jsel.yesterday', 'Yesterday');
        if (days < 31) return trf('jsel.daysAgo', '%s days ago', days);
        if (days < 365) return trf('jsel.monthsAgo', '%s months ago', Math.floor(days / 30));
        return trf('jsel.yearsAgo', '%s years ago', Math.floor(days / 365));
    }

    function playtimeLabel(hours) {
        const h = Number(hours);
        if (!Number.isFinite(h) || h < 0) return '';
        const shown = h >= 10 ? Math.round(h) : Math.round(h * 10) / 10;
        return trf('jsel.hoursShort', '%s h', shown);
    }

    // ---- skeleton ---------------------------------------------------------

    function button(cls, id, label) {
        const b = el('button', cls, '', { type: 'button' });
        if (id) b.id = id;
        if (label) b.setAttribute('aria-label', label);
        return b;
    }

    function buildRoot() {
        if (refs.root || !document.body) return refs.root || null;

        const root = el('div', 'jsel hidden', '', { id: 'JrsSel', role: 'region' });
        const panel = el('section', 'jsel-panel');

        // header plate: brand, title, slot counter
        const head = el('header', 'jsel-head');
        const headText = el('div', 'jsel-head-text');
        refs.title = el('h2', 'jsel-title');
        headText.appendChild(refs.title);
        const counter = el('div', 'jsel-counter');
        refs.count = el('span', 'jsel-count', '', { 'aria-live': 'polite' });
        refs.slotLabel = el('span', 'jsel-count-label');
        counter.appendChild(refs.count);
        counter.appendChild(refs.slotLabel);
        head.appendChild(headText);
        head.appendChild(counter);
        panel.appendChild(head);

        // split: vertical roster (one row per slot) + dossier of the active character
        const split = el('div', 'jsel-split');
        const roster = el('div', 'jsel-roster');
        refs.list = el('div', 'jsel-cards', '', { role: 'listbox', 'aria-orientation': 'vertical' });
        roster.appendChild(refs.list);
        refs.body = el('div', 'jsel-body');
        split.appendChild(roster);
        split.appendChild(refs.body);
        panel.appendChild(split);

        // actions + key hints
        const foot = el('footer', 'jsel-foot');
        refs.play = button('jsel-btn jsel-play', 'JselPlay');
        refs.play.appendChild(svgIcon(ICON.play, 'jsel-btn-icon'));
        refs.playText = el('span');
        refs.play.appendChild(refs.playText);
        const second = el('div', 'jsel-foot-row');
        refs.lang = button('jsel-btn jsel-ghost', 'JselLang');
        refs.lang.appendChild(svgIcon(ICON.globe, 'jsel-btn-icon'));
        refs.langText = el('span');
        refs.lang.appendChild(refs.langText);
        refs.del = button('jsel-btn jsel-ghost jsel-danger', 'JselDelete');
        refs.del.appendChild(svgIcon(ICON.trash, 'jsel-btn-icon'));
        refs.delText = el('span');
        refs.del.appendChild(refs.delText);
        second.appendChild(refs.lang);
        second.appendChild(refs.del);
        foot.appendChild(refs.play);
        foot.appendChild(second);
        panel.appendChild(foot);
        root.appendChild(panel);

        // two-step delete dialog
        const modal = el('div', 'jsel-modal hidden', '', { id: 'JselDelModal', role: 'dialog', 'aria-modal': 'true', 'aria-labelledby': 'JselDelTitle' });
        const box = el('div', 'jsel-modal-box');
        refs.delStep = el('div', 'jsel-modal-step');
        refs.delTitle = el('h3', 'jsel-modal-title', '', { id: 'JselDelTitle' });
        refs.delBody = el('p', 'jsel-modal-body');
        refs.delPhrase = el('div', 'jsel-modal-phrase', '', { dir: 'auto' });
        refs.delInput = el('input', 'jsel-modal-input', '', {
            id: 'JselDelInput', type: 'text', autocomplete: 'off', spellcheck: 'false', maxlength: '80', dir: 'auto',
        });
        refs.delHint = el('p', 'jsel-modal-hint', '', { 'aria-live': 'polite' });
        const actions = el('div', 'jsel-modal-actions');
        refs.delCancel = button('jsel-btn jsel-ghost', 'JselDelCancel');
        refs.delGo = button('jsel-btn jsel-danger-solid', 'JselDelGo');
        actions.appendChild(refs.delCancel);
        actions.appendChild(refs.delGo);
        [refs.delStep, refs.delTitle, refs.delBody, refs.delPhrase, refs.delInput, refs.delHint, actions].forEach(n => box.appendChild(n));
        modal.appendChild(box);
        root.appendChild(modal);
        refs.modal = modal;

        document.body.appendChild(root);
        refs.root = root;
        refs.panel = panel;
        wireRoot();
        relabel();
        return root;
    }

    function wireRoot() {
        refs.play.addEventListener('click', () => playActive());
        refs.lang.addEventListener('click', () => {
            if (typeof showLanguageMenu === 'function') showLanguageMenu(false);
        });
        refs.del.addEventListener('click', () => openDelete());
        refs.delCancel.addEventListener('click', () => closeDelete());
        refs.delGo.addEventListener('click', () => advanceDelete());
        refs.delInput.addEventListener('input', () => updateDeleteState());
        refs.modal.addEventListener('mousedown', event => {
            if (event.target === refs.modal) closeDelete();     // click on the backdrop
        });

        // The selector sits over the ped-preview surface, whose wheel gesture
        // controls the camera. Keep wheel input over either selector scroller
        // local, so a mouse user can always reach every character/detail row.
        const bindWheelScroll = scroller => {
            scroller.addEventListener('wheel', event => {
                const unit = event.deltaMode === 1 ? 18 : event.deltaMode === 2 ? scroller.clientHeight : 1;
                event.preventDefault();
                event.stopPropagation();
                scroller.scrollTop += event.deltaY * unit;
            }, { passive: false });
        };
        bindWheelScroll(refs.list);
        bindWheelScroll(refs.body);
        if (window.JrsInkScroll) {
            window.JrsInkScroll.attach(refs.list);
            window.JrsInkScroll.attach(refs.body);
        }
    }

    // Static text; also re-run on a language change.
    function relabel() {
        if (!refs.root) return;
        refs.root.setAttribute('aria-label', tr('jsel.title', 'Select Character'));
        refs.title.textContent = tr('jsel.title', 'Select Character');
        refs.slotLabel.textContent = tr('jsel.slots', 'Slots');
        refs.playText.textContent = tr('jsel.play', 'Play');
        refs.langText.textContent = tr('jsel.language', 'Language');
        refs.delText.textContent = tr('jsel.delete', 'Delete');
        refs.list.setAttribute('aria-label', tr('jsel.roster', 'Characters'));

        if (state.del) paintDelete();
    }

    // ---- roster -----------------------------------------------------------

    // ID photo: only http(s) URLs or small png/jpeg/webp data URLs are ever used.
    function safePicture(value) {
        if (typeof value !== 'string') return '';
        const v = value.trim();
        if (!v || v.length > MAX_PICTURE_BYTES * 1.4 + 64) return '';
        if (/^data:image\/(png|jpeg|webp);base64,[A-Za-z0-9+/]+={0,2}$/.test(v)) {
            // base64 length -> decoded bytes
            return (v.length - v.indexOf(',') - 1) * 0.75 <= MAX_PICTURE_BYTES ? v : '';
        }
        if (v.length > 2048 || /\s/.test(v)) return '';
        try {
            const u = new URL(v);
            return (u.protocol === 'https:' || u.protocol === 'http:') ? u.href : '';
        } catch (_) { return ''; }
    }

    // Avatar square: initials always (fallback + text), photo layered on top when it loads.
    function makeAvatar(name, picture, cls) {
        const box = el('span', 'jsel-mono' + (cls ? ' ' + cls : ''), '', { role: 'img', 'aria-label': name });
        box.appendChild(el('span', 'jsel-mono-letters', initials(name), { 'aria-hidden': 'true' }));
        const src = safePicture(picture);
        if (src) {
            const img = document.createElement('img');
            img.className = 'jsel-photo';
            img.alt = '';
            img.decoding = 'async';
            img.loading = 'lazy';
            img.referrerPolicy = 'no-referrer';
            img.draggable = false;
            img.addEventListener('load', () => {
                if (img.naturalWidth > 0 && img.isConnected) box.classList.add('has-photo');
                else { box.classList.remove('has-photo'); img.remove(); }
            });
            img.addEventListener('error', () => { box.classList.remove('has-photo'); img.remove(); });
            img.src = src;
            box.appendChild(img);
        }
        return box;
    }

    function cardInfo(pin) {
        const cached = state.cache[cacheKey(pin)] || {};
        const pick = (a, b) => (a !== undefined && a !== null ? a : b);
        return {
            name: pinName(pin),
            job: pick(pin.job, cached.job),
            grade: pick(pin.grade, cached.grade),
            money: pick(pin.money, cached.money),
            location: pick(pin.location, cached.lastLocation),
            playtime: pick(pin.playtimeHours, cached.playtimeHours),
            lastPlayed: pick(pin.lastPlayed, cached.lastPlayed),
            dead: pick(pin.isDead, cached.isDead) === true,
            picture: pick(pin.picture, cached.picture),
        };
    }

    function buildCard(pin, index) {
        const info = cardInfo(pin);
        const card = button('jsel-card', '');
        card.dataset.pinId = String(pin.id);
        card.setAttribute('role', 'option');
        card.setAttribute('aria-label', info.name);
        if (pin.pending === true) card.classList.add('ped-loading');     // ped still streaming: usable, camera joins when it lands
        if (info.dead) card.classList.add('is-hurt');

        card.appendChild(makeAvatar(info.name, info.picture));

        const main = el('span', 'jsel-card-main');
        main.appendChild(el('span', 'jsel-card-name', info.name, { dir: 'auto' }));
        card.appendChild(main);

        card.addEventListener('click', event => {
            event.preventDefault();
            selectPin(pin.id);
        });
        return card;
    }

    // One row per free slot. Rows are real buttons; only the first carries the
    // id the create action posts from, the rest forward to it.
    function buildSlotRow(first, open) {
        const card = button('jsel-card jsel-card-new' + (open ? '' : ' is-locked'), first && open ? 'SelectorCharCreate' : '');
        const mono = el('span', 'jsel-mono');
        mono.appendChild(svgIcon(open ? ICON.plus : ICON.lock, 'jsel-new-icon'));
        card.appendChild(mono);
        const main = el('span', 'jsel-card-main');
        main.appendChild(el('span', 'jsel-card-name', open ? tr('character_create_new_character', 'Create New Character') : tr('jsel.slotLocked', 'Locked slot'), { dir: 'auto' }));
        main.appendChild(el('span', 'jsel-card-job', open ? tr('jsel.emptySlot', 'Empty slot') : tr('jsel.slotLockedHint', 'Not available'), { dir: 'auto' }));
        card.appendChild(main);
        if (!open) {
            card.disabled = true;
            card.setAttribute('aria-disabled', 'true');
        } else {
            card.addEventListener('click', event => {
                event.preventDefault();
                createNew();
            });
        }
        return card;
    }

    function slotModel() {
        const filled = state.pins.length;
        const max = Number(state.max) > 0 ? Math.floor(Number(state.max)) : 0;
        const create = canCreateNow();
        const total = Math.min(MAX_SLOTS_SHOWN, max > 0 ? Math.max(max, filled) : filled + (create ? 1 : 0));
        return { filled, total, create, max };
    }

    function renderCards() {
        buildRoot();
        const model = slotModel();
        refs.list.textContent = '';
        state.pins.forEach((pin, index) => refs.list.appendChild(buildCard(pin, index)));
        for (let i = model.filled; i < model.total; i++) {
            refs.list.appendChild(buildSlotRow(i === model.filled, model.create));
        }
        refs.root.style.setProperty('--jsel-n', String(Math.max(1, model.total)));
        const shown = Math.max(model.filled, Number(state.current) || 0);
        refs.count.textContent = `${shown} / ${model.max > 0 ? model.max : model.total}`;
        markRows();
    }

    function markRows() {
        if (!refs.root) return;
        const active = String(state.activeId);
        const pending = String(state.pendingId);
        let activeCard = null;
        refs.list.querySelectorAll('.jsel-card[data-pin-id]').forEach(card => {
            const id = card.dataset.pinId;
            const isActive = id === active;
            card.classList.toggle('active', isActive);
            card.classList.toggle('pending', id === pending && !isActive);
            card.setAttribute('aria-selected', isActive ? 'true' : 'false');
            if (isActive) activeCard = card;
        });
        if (activeCard) {
            if (typeof activeCard.scrollIntoView === 'function') activeCard.scrollIntoView({ block: 'nearest' });
            const focused = document.activeElement;
            if (!focused || focused === document.body || refs.root.contains(focused)) {
                if (!state.del && !(focused && focused !== activeCard && refs.root.contains(focused) && focused.matches('.jsel-btn, input'))) {
                    try { activeCard.focus({ preventScroll: true }); } catch (_) { /* ignore */ }
                }
            }
        }
        const ready = state.activeId != null && state.pendingId == null && findPin(state.activeId) !== null;
        refs.play.disabled = !ready;
        refs.del.disabled = !ready;
    }

    function activeIndex() {
        const id = state.activeId != null ? state.activeId : state.pendingId;
        return state.pins.findIndex(p => String(p.id) === String(id));
    }

    // ---- dossier ----------------------------------------------------------

    function row(dl, label, value, tone) {
        if (value === undefined || value === null || value === '') return;
        const r = el('div', 'jsel-row');
        r.appendChild(el('dt', 'jsel-dt', label));
        r.appendChild(el('dd', 'jsel-dd' + (tone ? ' ' + tone : ''), value, { dir: 'auto' }));
        dl.appendChild(r);
    }

    // Only: Name, Age, Job (grade), Cash, Gold (if > 0), Last location. Any other
    // field in the Lua payload is ignored on purpose.
    function renderDossier() {
        buildRoot();
        const body = refs.body;
        body.textContent = '';

        const pin = findPin(state.activeId);
        let data = state.lastData && String(state.lastData.pinId) === String(state.activeId) ? state.lastData : null;
        if (!pin && !data) {
            body.appendChild(el('p', 'jsel-empty', tr('jsel.pickHint', 'Pick a character to see their file.')));
            return;
        }
        const info = pin ? cardInfo(pin) : { name: data.name };
        if (!data) data = (pin && state.cache[cacheKey(pin)]) || {};
        const unknown = tr('jsel.unknown', 'Unknown');

        const head = el('div', 'jsel-id');
        head.appendChild(makeAvatar(info.name, data.picture || info.picture, 'jsel-mono-big'));
        const text = el('div', 'jsel-id-text');
        text.appendChild(el('span', 'jsel-dt', tr('jsel.name', 'Name')));
        text.appendChild(el('h3', 'jsel-name', info.name, { dir: 'auto' }));
        head.appendChild(text);
        body.appendChild(head);

        const dl = el('dl', 'jsel-dl');
        const age = Number(data.age);
        row(dl, tr('jsel.age', 'Age'), Number.isFinite(age) ? trf('jsel.years', '%s yrs', Math.max(0, Math.trunc(age))) : unknown);
        const jobSrc = data.job !== undefined ? data.job : info.job;
        const gradeSrc = data.grade !== undefined ? data.grade : info.grade;
        const jobText = typeof formatSelectedJob === 'function' ? formatSelectedJob(jobSrc, gradeSrc) : (jobSrc || '');
        row(dl, tr('jsel.job', 'Job'), jobText || tr('character_unemployed', 'Unemployed'));
        const cash = data.money !== undefined ? data.money : info.money;
        row(dl, tr('jsel.cash', 'Cash'), money(cash || 0), 'is-good');
        if (Number(data.gold) > 0) row(dl, tr('jsel.gold', 'Gold'), fmtNumber(data.gold), 'is-gold');
        const loc = data.lastLocation || info.location;
        row(dl, tr('jsel.location', 'Last location'), loc && typeof formatSelectedLocation === 'function' ? formatSelectedLocation(loc) : (loc || unknown));
        const hours = data.playtimeHours !== undefined ? data.playtimeHours : info.playtime;
        const playtime = playtimeLabel(hours);
        if (playtime) row(dl, tr('jsel.playtime', 'Playtime'), playtime);
        const lastPlayed = data.lastPlayed !== undefined ? data.lastPlayed : info.lastPlayed;
        const playedDate = parsePlayedDate(lastPlayed);
        if (playedDate) row(dl, tr('jsel.lastPlayed', 'Last played'), relativeDate(playedDate));
        body.appendChild(dl);
    }

    // ---- selection --------------------------------------------------------

    let selectBusyUntil = 0;
    function selectPin(id, auto) {
        const pinId = safePinId(id);
        if (pinId === null || !findPin(pinId)) return;
        if (String(pinId) === String(state.activeId) && !auto) return;
        const now = Date.now();
        if (now < selectBusyUntil) return;
        selectBusyUntil = now + 500;   // just above the Lua 450 ms lock, so a switch is never answered "busy"

        state.pendingId = pinId;
        markRows();
        const pin = findPin(pinId);
        if (typeof creatorPost !== 'function') {
            state.pendingId = null;
            if (auto) state.autoSelectFailed = true;
            markRows();
            return;
        }
        // The roster panel is flush on the physical left in English AND Arabic
        // (owner rule), so Lua must always frame the character on the right.
        const panelSide = 'left';
        let request;
        const recover = () => {
            // A lost NUI response must not leave every card looking disabled.
            // Lua has its own short selection lock, so releasing this visual
            // state is safe even if the old request eventually arrives.
            if (String(state.pendingId) === String(pinId)) {
                state.pendingId = null;
                if (auto) state.autoSelectFailed = true;
                markRows();
            }
        };
        try {
            request = creatorPost('selectedChar', { pinId, pinName: pin ? pinName(pin) : '', panelSide }, response => {
            let result = response;
            if (typeof result === 'string') {
                try { result = JSON.parse(result); } catch (_) { /* plain string answer */ }
            }
            if (result === 'invalid') {
                state.pendingId = null;
                if (auto) state.autoSelectFailed = true;
                markRows();
            } else if (result === 'busy') {
                state.pendingId = state.activeId;
                markRows();
            }
            });
        } catch (_) {
            recover();
            return;
        }
        if (request && typeof request.fail === 'function') request.fail(recover);
        // NUI's own ajax timeout is a last line of defence.  This shorter
        // visual timeout keeps the roster usable if CEF loses a response.
        window.setTimeout(recover, 2500);
    }

    // +1 = toward the end of the list. The arrow keys / buttons are visual, and
    // in RTL the cards run right to left, so "visual right" is the previous card.
    function visualStep(direction) {
        return isAr() ? -direction : direction;
    }

    function step(delta) {
        if (!state.pins.length) return;
        let index = activeIndex();
        if (index < 0) index = 0;
        else index = (index + delta + state.pins.length) % state.pins.length;
        selectPin(state.pins[index].id);
    }

    function jumpTo(index) {
        const pin = state.pins[index];
        if (pin) selectPin(pin.id);
    }

    function createNew() {
        if (!canCreateNow()) return;
        const card = $('SelectorCharCreate');
        if (!card || typeof creatorPostAction !== 'function') return;
        if (card.dataset.creatorBusy === '1') return;
        creatorPostAction(card, 'createNewChar', {});
    }

    let playBusyUntil = 0;
    function playActive() {
        if (state.activeId == null || state.pendingId != null || state.del) return;
        const now = Date.now();
        if (now < playBusyUntil) return;
        playBusyUntil = now + 1200;
        if (typeof hidePedListMenu === 'function') hidePedListMenu();
        if (typeof creatorPostAction === 'function') creatorPostAction(refs.play, 'PlaySelectedChar', {});
    }

    // ---- delete dialog (two steps, type the name) -------------------------

    function normalizePhrase(value) {
        return String(value || '').normalize('NFC').replace(/\s+/g, ' ').trim().toLowerCase();
    }

    function openDelete() {
        if (state.del) return;
        if (state.activeId == null || state.pendingId != null) return;
        const pin = findPin(state.activeId);
        if (!pin) return;
        const name = pinName(pin);
        state.del = { id: pin.id, name, phrase: name, step: 1 };
        buildRoot();
        refs.modal.classList.remove('hidden');
        refs.panel.classList.add('is-blocked');
        paintDelete();
        refs.delCancel.focus({ preventScroll: true });
    }

    function closeDelete() {
        if (!state.del) return;
        state.del = null;
        refs.delInput.value = '';
        refs.modal.classList.add('hidden');
        refs.panel.classList.remove('is-blocked');
        markRows();
        try { refs.del.focus({ preventScroll: true }); } catch (_) { /* ignore */ }
    }

    function paintDelete() {
        const d = state.del;
        if (!d) return;
        refs.delStep.textContent = trf('jsel.delStep', 'Step %s of 2', d.step);
        refs.delCancel.textContent = tr('jsel.delCancel', 'Cancel');
        if (d.step === 1) {
            refs.delTitle.textContent = tr('jsel.delTitle', 'Delete this character?');
            refs.delBody.textContent = trf('jsel.delWarn', 'This permanently removes %s and everything tied to them. This cannot be undone.', d.name);
            refs.delPhrase.classList.add('hidden');
            refs.delInput.classList.add('hidden');
            refs.delHint.classList.add('hidden');
            refs.delGo.textContent = tr('jsel.delContinue', 'Continue');
            refs.delGo.disabled = false;
        } else {
            refs.delTitle.textContent = tr('jsel.delConfirmTitle', 'Confirm deletion');
            refs.delBody.textContent = tr('jsel.delType', 'Type the name below exactly to confirm.');
            refs.delPhrase.textContent = d.phrase;
            refs.delPhrase.classList.remove('hidden');
            refs.delInput.classList.remove('hidden');
            refs.delInput.placeholder = tr('jsel.delPlaceholder', 'Type the name here');
            refs.delHint.classList.remove('hidden');
            refs.delGo.textContent = tr('jsel.delForever', 'Delete forever');
            updateDeleteState();
        }
    }

    function deleteMatches() {
        const d = state.del;
        return !!d && d.step === 2 && normalizePhrase(refs.delInput.value) === normalizePhrase(d.phrase);
    }

    function updateDeleteState() {
        const d = state.del;
        if (!d || d.step !== 2) return;
        const typed = refs.delInput.value;
        const ok = deleteMatches();
        refs.delGo.disabled = !ok;
        refs.delInput.classList.toggle('is-ok', ok);
        refs.delInput.classList.toggle('is-bad', typed !== '' && !ok);
        refs.delHint.textContent = typed === '' ? '' : (ok ? tr('jsel.delMatch', 'Name matches.') : tr('jsel.delMismatch', 'The name does not match yet.'));
    }

    function advanceDelete() {
        const d = state.del;
        if (!d) return;
        if (d.step === 1) {
            d.step = 2;
            refs.delInput.value = '';
            paintDelete();
            refs.delInput.focus({ preventScroll: true });
            return;
        }
        if (!deleteMatches()) return;
        // The row must still be the one the player confirmed.
        const stillThere = String(state.activeId) === String(d.id) && state.pendingId == null;
        closeDelete();
        if (!stillThere) return;
        if (typeof hidePedListMenu === 'function') hidePedListMenu();
        if (typeof creatorPost === 'function') creatorPost('DeleteSelectedChar', {});
    }

    // ---- chrome -----------------------------------------------------------

    function showChrome(show) {
        buildRoot();
        if (!refs.root) return;
        refs.root.classList.toggle('hidden', !show);
        if (!show && state.del) closeDelete();
    }

    function repaintAll() {
        if (!refs.root) return;
        relabel();
        renderCards();
        renderDossier();
    }

    // ---- hooks called from script.js -------------------------------------

    function onConfig(data) {
        loadingOverlay.enabled = !(data && data.loadingScreen === false);
        loadingOverlay.useVideo = !(data && data.loadingVideo === false);
    }

    // Pin-style messages from Lua (openSelectCharMenu / updateElemSelectCharMenu) feed the roster.
    function onPins(pins, info) {
        buildRoot();
        cancelHide();
        setBodyMode(true);
        loadingOverlay.hide(true);
        const list = (Array.isArray(pins) ? pins : []).filter(p => p && p.ExistingChar === true && safePinId(p.id) !== null);
        if (info) {
            state.canCreate = info.canCreate === true;
            if (info.currentCharacters !== undefined) state.current = Number(info.currentCharacters) || 0;
            if (info.maxCharacters !== undefined) state.max = Number(info.maxCharacters) || 0;
        }
        const wasOpen = state.open;
        state.open = true;
        state.pins = list;

        const signature = listSignature(list);
        if (signature !== state.signature || !wasOpen) {
            state.signature = signature;
            if (state.activeId != null && !list.some(p => String(p.id) === String(state.activeId))) {
                state.activeId = null;
                state.lastData = null;
            }
            // Ids are list positions: after a delete they point at other characters.
            Object.keys(state.cache).forEach(key => {
                if (!list.some(p => cacheKey(p) === key)) delete state.cache[key];
            });
            // A throw here used to skip showChrome(true): cursor and scene
            // with no panel. Log it and still reveal the menu.
            try {
                relabel();
                renderCards();
                renderDossier();
            } catch (error) {
                console.error('[jrs_character] selector render error:', error);
            }
        }
        if (info) {
            showChrome(true);
            if (typeof updateTranslations === 'function') updateTranslations(refs.root);
            // Lua replays openSelectCharMenu (dispatch retries, the slow-PC
            // early menu sends it up to 5 times). Only a real open picks a
            // row; a replay while the menu is up must not drag the player back
            // to the previous character mid-switch.
            const freshOpen = !wasOpen || (state.activeId == null && state.pendingId == null);
            if (freshOpen) {
                if (state.activeId == null && list.length) {
                    if (!state.autoSelectFailed) selectPin(list[0].id, true);
                } else if (state.activeId != null) {
                    // Camera went back to the room overview: aim it at the row again.
                    selectPin(state.activeId, true);
                }
            }
        }
        return true;
    }

    function onSelected(charData) {
        if (!charData) return;
        buildRoot();
        cancelHide();
        const pinId = safePinId(charData.pinId);
        if (pinId !== null) {
            state.activeId = pinId;
            state.pendingId = null;
            const pin = findPin(pinId);
            if (pin) state.cache[cacheKey(pin)] = charData;
        }
        const cur = Number(charData.currentCharacters);
        const max = Number(charData.maxCharacters);
        if (Number.isFinite(max) && max > 0) { state.max = max; state.current = Number.isFinite(cur) ? cur : state.current; }
        state.lastData = charData;
        renderCards();         // refreshes the card stats from the payload too
        renderDossier();
        showChrome(true);
    }

    function onHideSelect() {
        // 'selectedChar' sends hideSelectCharMenu and then openSelectedCharMenu
        // straight away; only a hide that is not followed by a new selection
        // (Play, Create, Delete) closes the menu.
        cancelHide();
        state.hideTimer = setTimeout(() => {
            state.hideTimer = null;
            state.open = false;
            showChrome(false);
        }, 220);
    }

    function onHideSelected() {
        cancelHide();
        // activeId is kept: if Play fails the selector reopens on the same row.
        state.open = false;
        state.pendingId = null;
        state.signature = '';
        showChrome(false);
    }

    function onLanguage() {
        if (!state.open) return;
        state.signature = '';
        onPins(state.pins, null);
        repaintAll();
    }

    // ---- keyboard / gamepad -----------------------------------------------
    // jrs-pad.js turns the pad into a cursor plus synthetic clicks and key
    // events: A clicks, B sends Escape, Y sends Enter, LB / RB send q / e, the
    // d-pad moves the cursor between the real <button>s built above.

    function overlayOpen(id) {
        const node = $(id);
        return !!(node && !node.classList.contains('hidden'));
    }

    function trapTab(event) {
        const items = Array.from(refs.modal.querySelectorAll('button:not([disabled]), input:not(.hidden)'));
        if (!items.length) return;
        const first = items[0];
        const last = items[items.length - 1];
        if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus(); }
        else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
    }

    window.addEventListener('keydown', event => {
        if (!state.open || !refs.root || refs.root.classList.contains('hidden')) return;

        if (state.del) {
            if (event.key === 'Escape') {
                event.preventDefault();
                event.stopPropagation();
                closeDelete();
            } else if (event.key === 'Tab') {
                trapTab(event);
            } else if (event.key === 'Enter' && document.activeElement === refs.delInput) {
                event.preventDefault();
                advanceDelete();
            }
            return;
        }

        if (overlayOpen('LanguageMenu') || overlayOpen('DeletionConfirmation')) return;
        const target = event.target;
        if (typeof isCreatorTextField === 'function' && isCreatorTextField(document.activeElement)) return;
        if (event.ctrlKey || event.altKey || event.metaKey) return;

        const onButton = target && target.tagName === 'BUTTON' && !target.classList.contains('jsel-card');
        const key = event.key;

        // The roster is operated with the mouse only (cards, Play, New, Delete buttons): no navigation / action shortcuts.
    });

    // ---- loading overlay (same look as jrs_loadingscreen) -----------------

    // Local loading assets live in ui/loading/ (a cross-resource
    // cfx-nui-jrs_loadingscreen URL is not reachable from this page). If a file
    // is missing the plain dark backdrop + progress bar stay.
    const LOADING_DIR = 'loading/';
    const LOADING_VIDEO = LOADING_DIR + 'jrs_loading.mp4';
    const LOADING_BORDER = LOADING_DIR + 'border_1.png';

    // SelectorLoadingVideo is the explicit opt-out for low-powered PCs.

    const loadingOverlay = {
        enabled: true,
        useVideo: false,
        visible: false,
        progress: 0,
        timer: null,
        failsafe: null,
        startedAt: 0,
        slow: false,

        el() { return $('CharacterLoadingOverlay'); },

        show(label) {
            const root = this.el();
            if (!root || !this.enabled) return;
            const video = this.useVideo ? $('CharacterLoadingVideo') : null;
            if (video && !this.videoBound) {
                this.videoBound = true;
                video.addEventListener('playing', () => video.classList.add('ready'));
                // Missing file / decoder trouble: fall back to the dark frame.
                video.addEventListener('error', () => video.classList.remove('ready'));
                // Slow disks / PCs: the clip may only become playable after
                // play() was already called; start it as soon as it can.
                video.addEventListener('canplay', () => {
                    if (this.visible && video.paused) {
                        const retry = video.play();
                        if (retry && typeof retry.catch === 'function') retry.catch(() => {});
                    }
                });
            }
            if (video) {
                video.muted = true;
                video.preload = 'auto';
                video.src = LOADING_VIDEO;
            }
            const border = $('CharacterLoadingBorder');
            if (border && !this.borderBound) {
                this.borderBound = true;
                // A missing frame must not leave a broken-image box on screen.
                border.addEventListener('error', () => { border.removeAttribute('src'); });
            }
            if (border && !border.getAttribute('src')) border.src = LOADING_BORDER;
            this.relabel();
            const name = $('CharacterLoadingName');
            if (name) name.textContent = label ? String(label) : '';

            this.visible = true;
            this.progress = 0;
            this.paint();
            root.classList.remove('hidden', 'leaving');
            root.setAttribute('aria-hidden', 'false');
            if (video) {
                const played = video.play();
                if (played && typeof played.catch === 'function') played.catch(() => {});
            }

            clearInterval(this.timer);
            this.startedAt = Date.now();
            this.slow = false;
            const hint = $('CharacterLoadingHint');
            if (hint) hint.classList.add('hidden');
            // Fast at first, then slower and slower so the bar never stops on
            // slow PCs/connections and never reaches 100% on its own: the last
            // stretch fills when the spawn is done (hide()).
            this.timer = setInterval(() => {
                const cap = this.progress < 85 ? 85 : 99;
                const speed = this.progress < 85 ? 0.04 : 0.004;
                this.progress = Math.min(cap, this.progress + Math.max(0.02, (cap - this.progress) * speed));
                if (!this.slow && Date.now() - this.startedAt > 20000) {
                    this.slow = true;
                    this.relabel();
                    if (hint) hint.classList.remove('hidden');
                }
                this.paint();
            }, 120);
            // Lua hides it on spawn, failure and selector reopen; this 90s cap is the
            // last guard against a lost message leaving a black cover behind.
            clearTimeout(this.failsafe);
            this.failsafe = setTimeout(() => this.hide(true), 90 * 1000);
        },

        relabel() {
            const text = $('CharacterLoadingText');
            if (text) text.textContent = isAr() ? (globalThis.JRS_AR.text_ceac78d7f5d39fa1) : 'LOADING...';
            const hint = $('CharacterLoadingHint');
            if (hint) {
                hint.textContent = isAr()
                    ? (globalThis.JRS_AR.text_f1bc51ddb6cf7487)
                    : 'This is taking longer than usual. Please wait.';
            }
        },

        paint() {
            const pct = Math.round(this.progress);
            const fill = $('CharacterLoadingFill');
            const pctEl = $('CharacterLoadingPercent');
            const glyph = $('CharacterLoadingGlyph');
            if (fill) fill.style.width = `${pct}%`;
            if (pctEl) pctEl.textContent = `${pct}%`;
            if (glyph) glyph.style.transform = `rotate(${pct * 1.8}deg)`;
        },

        hide(instant) {
            const root = this.el();
            clearInterval(this.timer);
            clearTimeout(this.failsafe);
            this.timer = null;
            if (!root || !this.visible) return;
            this.visible = false;
            const video = $('CharacterLoadingVideo');
            const finish = () => {
                root.classList.add('hidden');
                root.classList.remove('leaving');
                root.setAttribute('aria-hidden', 'true');
                // Unload the clip completely: a paused <video> keeps its
                // decoded frames in memory for the whole play session.
                if (video) {
                    try { video.pause(); } catch (_) { /* ignore */ }
                    video.classList.remove('ready');
                    video.removeAttribute('src');
                    try { video.load(); } catch (_) { /* ignore */ }
                }
            };
            if (instant) { finish(); return; }
            this.progress = 100;
            this.paint();
            setTimeout(() => {
                root.classList.add('leaving');
                setTimeout(finish, 650);
            }, 250);
        },
    };

    window.addEventListener('message', event => {
        const data = event.data || {};
        if (data.type === 'selectorConfig') onConfig(data);
        else if (data.type === 'setLanguage' || data.type === 'jrsLanguage' || data.action === 'jrsLanguage') {
            setTimeout(() => { onLanguage(); loadingOverlay.relabel(); }, 60);
        }
        else if (data.type === 'showCharacterLoading') loadingOverlay.show(data.name);
        else if (data.type === 'hideCharacterLoading') loadingOverlay.hide(data.instant === true);
    });

    window.JRSSelectorMenu = {
        onPins,
        onSelected,
        onHideSelect,
        onHideSelected,
        onLanguage,
        loading: loadingOverlay,
    };
})();
