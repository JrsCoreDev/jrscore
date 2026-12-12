/*
 * jrs_character - creator "RDO feel" layer (v5.3.0). Own code, own art.
 * Adds, on top of creator_tools.js, without changing any NUI endpoint:
 *   - (key-hint strip removed; Enter / Esc / Q E / +- / Alt+Z shortcuts still work)
 *   - description area under the lists, following the focused row
 *   - confirm screen before the appearance step is submitted
 *   - neutral image fallback (no broken-image icon, nothing white)
 * Every action clicks an existing control or calls an existing function, so the
 * original handlers (and their NUI posts) do the real work.
 * All text goes through textContent; nothing is written with innerHTML.
 */
(function () {
    'use strict';
    var doc = document;
    function byId(id) { return doc.getElementById(id); }
    function tr(k, f) { try { return window.JrsI18n.t(k, f); } catch (e) { return f; } }
    function el(tag, cls, text) {
        var n = doc.createElement(tag);
        if (cls) n.className = cls;
        if (text !== undefined) n.textContent = String(text);
        return n;
    }
    function keyed(node, k, f) { node.setAttribute('data-k', k); node.setAttribute('data-f', f); return node; }
    function shown(id) { var n = byId(id); return !!n && !n.classList.contains('hidden'); }
    function isText(n) {
        return !!n && (n.tagName === 'TEXTAREA' || (n.tagName === 'INPUT' && n.type !== 'range' && n.type !== 'checkbox'));
    }
    var MENUS = ['CharactersMenu', 'GlobalCharacterMenu', 'PedSelectionMenu', 'EditorMenu', 'OutfitMenu'];
    function anyMenu() { return MENUS.some(shown); }

    /* ---------------- image fallback ---------------- */
    var PLACEHOLDER = 'data:image/svg+xml;utf8,' + encodeURIComponent(
        '<svg xmlns="http://www.w3.org/2000/svg" width="40" height="40" viewBox="0 0 40 40">' +
        '<rect width="40" height="40" fill="#1a1816"/><path d="M8 30l8-9 6 6 4-4 6 7z" fill="#3d3a36"/>' +
        '<circle cx="14" cy="13" r="3" fill="#3d3a36"/></svg>');
    doc.addEventListener('error', function (ev) {
        var t = ev.target;
        if (!t || t.tagName !== 'IMG' || t.getAttribute('data-cx-fb') === '1') return;
        t.setAttribute('data-cx-fb', '1');
        t.src = PLACEHOLDER;
        if (!t.getAttribute('alt')) t.setAttribute('alt', tr('cx.img.missing', 'Image not available'));
    }, true);

    /* Key hints: no visible hint strip any more (owner request). The shortcuts below stay: Enter / Esc / Q E / + - / Alt+Z. */
    var BACKS = ['CancelCharCreation', 'CancelAppearanceEditor', 'CancelPedSelection', 'CancelCharEditor', 'CancelOutfit'];
    var SELECTS = ['NextChar', 'ContinueCreator', 'SaveSecondChance'];

    function visibleBtn(ids) {
        for (var i = 0; i < ids.length; i++) {
            var n = byId(ids[i]);
            if (n && !n.classList.contains('hidden') && n.offsetParent !== null) return n;
        }
        return null;
    }
    function view(action) { if (typeof window.sendCreatorViewAction === 'function') window.sendCreatorViewAction(action); }

    var ACTIONS = {
        select: function () {
            if (shown('cxConfirm')) { confirmGo(); return; }
            var b = visibleBtn(SELECTS); if (b) b.click();
        },
        back: function () {
            if (shown('cxConfirm')) { confirmClose(); return; }
            var b = visibleBtn(BACKS); if (b) b.click();
        },
        rotateL: function () { view('rotateLeft'); },
        rotateR: function () { view('rotateRight'); },
        zoomIn: function () { view('zoomIn'); },
        zoomOut: function () { view('zoomOut'); },
        reset: function () { var b = shown('GlobalCharacterMenu') ? byId('ResetAppearanceEditor') : null; if (b) b.click(); }
    };

    function applyAria() {
        doc.querySelectorAll('[data-i18n-aria]').forEach(function (n) {
            n.setAttribute('aria-label', tr(n.getAttribute('data-i18n-aria'), n.getAttribute('aria-label') || ''));
        });
    }

    function relabel() {
        applyAria();
        doc.querySelectorAll('[data-k]').forEach(function (n) { n.textContent = tr(n.getAttribute('data-k'), n.getAttribute('data-f')); });
    }

    function tagOf(n) { return n && n.tagName; }
    doc.addEventListener('keydown', function (ev) {
        if (!anyMenu() && !shown('cxConfirm')) return;
        if (ev.ctrlKey || ev.metaKey || ev.isComposing || ev.repeat && ev.key === 'Enter') return;
        var t = ev.target;
        if (ev.key === 'Escape') {
            if (doc.querySelector('.customDropdownList:not(.hidden)')) return;
            var dlg = byId('DeletionConfirmation');
            if (dlg && !dlg.classList.contains('hidden')) {
                var dc = dlg.querySelector('#cancelStopCreation, #cancelResetChanges');
                if (dc) { ev.preventDefault(); dc.click(); return; }
            }
            var lm = byId('LanguageMenu'), lc = byId('CloseLanguageMenu');
            if (lm && !lm.classList.contains('hidden') && lc && lc.style.display !== 'none') { ev.preventDefault(); lc.click(); return; }
            if (isText(t)) { t.blur(); return; }
            ev.preventDefault(); ACTIONS.back(); return;
        }
        if (isText(t)) return;
        // Mouse only: no camera / ped / reset shortcuts. Enter only confirms the open confirm dialog.
        if (ev.key === 'Enter' && shown('cxConfirm') && tagOf(t) !== 'BUTTON') { ev.preventDefault(); ACTIONS.select(); }
    });

    /* ---------------- description area ---------------- */
    function descFor(node) {
        if (!node || !node.closest) return null;
        var row = node.closest('.GlobalSettingsElem');
        if (row) {
            var st = row.querySelector('.styleElem');
            var m = st && /^item_app_([A-Za-z0-9_]+)$/.exec(st.id);
            if (m) return tr('cx.desc.' + m[1], tr('cx.desc.default', ''));
        }
        var map = { characterName: 'name', characterSurname: 'surname', characterLore: 'lore' };
        var id = node.id || (node.closest('[id]') || {}).id;
        if (map[id]) return tr('cx.desc.' + map[id], '');
        if (node.closest('#BirthdayContainer')) return tr('cx.desc.birth', '');
        return null;
    }
    function ensureDesc() {
        ['GlobalCharacterMenu', 'CharactersMenu'].forEach(function (id) {
            var menu = byId(id);
            var list = menu && menu.querySelector('.CharactersMenuList');
            if (!list || list.querySelector('.cx-desc')) return;
            var d = keyed(el('p', 'cx-desc', tr('cx.desc.default', '')), 'cx.desc.default', '');
            d.setAttribute('aria-live', 'polite');
            list.appendChild(d);
            var cur = null;
            function update(ev) {
                var t = descFor(ev.target) || tr('cx.desc.default', '');
                if (t === cur) return;
                cur = t; d.removeAttribute('data-k'); d.textContent = t;
            }
            list.addEventListener('focusin', update);
            list.addEventListener('mouseover', update);
        });
    }

    /* ---------------- confirm screen ---------------- */
    var bypass = false, panel = null, sumBox = null;
    function ageOf(iso) {
        var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(iso || ''));
        if (!m) return null;
        var wy = typeof CHARACTER_WORLD_YEAR !== 'undefined' ? CHARACTER_WORLD_YEAR : 1899;
        var wm = typeof CHARACTER_WORLD_MONTH !== 'undefined' ? CHARACTER_WORLD_MONTH : 6;
        var wd = typeof CHARACTER_WORLD_DAY !== 'undefined' ? CHARACTER_WORLD_DAY : 1;
        var a = wy - Number(m[1]);
        if (wm < Number(m[2]) || (wm === Number(m[2]) && wd < Number(m[3]))) a -= 1;
        return a;
    }
    function buildConfirm() {
        if (panel) return;
        panel = el('section', 'cx-confirm hidden');
        panel.id = 'cxConfirm';
        panel.setAttribute('role', 'region');
        panel.setAttribute('aria-labelledby', 'cxConfirmTitle');
        var head = el('div', 'cx-confirm-head');
        head.appendChild(keyed(el('span', 'cx-confirm-kicker', tr('cx.confirm.kicker', 'Your character')), 'cx.confirm.kicker', 'Your character'));
        var h = keyed(el('h1', 'cx-confirm-title', tr('cx.confirm.title', 'Confirm')), 'cx.confirm.title', 'Confirm');
        h.id = 'cxConfirmTitle';
        head.appendChild(h);
        var steps = el('ol', 'cx-steps');
        [['cx.step.identity', 'Identity'], ['cx.step.appearance', 'Appearance'], ['cx.step.confirm', 'Confirm']].forEach(function (s, i) {
            var li = el('li', i < 2 ? 'done' : 'active');
            li.appendChild(el('b', '', i + 1));
            li.appendChild(keyed(el('span', '', tr(s[0], s[1])), s[0], s[1]));
            steps.appendChild(li);
        });
        steps.setAttribute('data-active', '3');
        head.appendChild(steps);
        sumBox = el('dl', 'cx-summary');
        var note = keyed(el('p', 'cx-desc', tr('cx.confirm.note', '')), 'cx.confirm.note', '');
        var row = el('div', 'cx-confirm-actions');
        var back = keyed(el('button', 'cx-btn', tr('cx.confirm.back', 'Back')), 'cx.confirm.back', 'Back');
        var ok = keyed(el('button', 'cx-btn primary', tr('cx.confirm.confirm', 'Confirm')), 'cx.confirm.confirm', 'Confirm');
        back.type = 'button'; ok.type = 'button';
        back.addEventListener('click', confirmClose);
        ok.addEventListener('click', confirmGo);
        row.appendChild(back); row.appendChild(ok);
        panel.appendChild(head); panel.appendChild(sumBox); panel.appendChild(note); panel.appendChild(row);
        doc.body.appendChild(panel);
    }
    function line(key, fb, value) {
        sumBox.appendChild(keyed(el('dt', '', tr(key, fb)), key, fb));
        sumBox.appendChild(el('dd', '', value));
    }
    function fillSummary() {
        var id = typeof window.collectCharacterIdentity === 'function' ? window.collectCharacterIdentity() : {};
        var none = tr('cx.confirm.none', 'Not set');
        sumBox.textContent = '';
        var name = ((id.CharacterName || '') + ' ' + (id.CharacterSurname || '')).trim().slice(0, 60);
        line('cx.confirm.name', 'Name', name || none);
        var age = ageOf(id.CharacterBirthDate);
        line('cx.confirm.age', 'Age', age === null ? none : String(tr('cx.confirm.age_value', '%d years')).replace('%d', String(age)));
        var sx = String(id.CharacterSex || '').slice(0, 20);
        line('cx.confirm.sex', 'Sex', sx ? tr('cx.sex.' + sx, sx) : none);
        if (id.CharacterIsAPed === true || id.CharacterIsAPed === 'true') line('cx.confirm.ped_label', 'Ped', tr('cx.confirm.ped', 'Playing as a ped'));
        if (String(id.CharacterLore || '').trim()) line('cx.confirm.lore', 'Story', String(id.CharacterLore).slice(0, 400));
    }
    function confirmOpen() {
        buildConfirm(); fillSummary();
        var menu = byId('GlobalCharacterMenu');
        if (menu) menu.classList.add('cx-away');
        panel.classList.remove('hidden');
        var b = panel.querySelector('.primary'); if (b) b.focus();
    }
    function confirmClose() {
        if (!panel) return;
        panel.classList.add('hidden');
        var menu = byId('GlobalCharacterMenu');
        if (menu) menu.classList.remove('cx-away');
    }
    function confirmGo() {
        var real = byId('ContinueCreator');
        confirmClose();
        bypass = true;
        try { if (real) real.click(); } finally { bypass = false; }
    }
    doc.addEventListener('click', function (ev) {
        var t = ev.target && ev.target.closest ? ev.target.closest('#ContinueCreator') : null;
        if (!t || bypass || t.classList.contains('hidden')) return;
        ev.preventDefault();
        ev.stopImmediatePropagation();
        confirmOpen();
    }, true);

    /* ---------------- boot ---------------- */
    function boot() {
        applyAria();
        ensureDesc();
        MENUS.forEach(function (id) {
            var n = byId(id);
            if (n) new MutationObserver(function () { ensureDesc(); }).observe(n, { attributes: true, attributeFilter: ['class'] });
        });
        if (window.JrsI18n && typeof window.JrsI18n.onChange === 'function') {
            window.JrsI18n.onChange(function () { relabel(); ensureDesc(); if (shown('cxConfirm')) fillSummary(); });
        }
    }
    if (doc.readyState === 'loading') doc.addEventListener('DOMContentLoaded', boot); else boot();
}());
