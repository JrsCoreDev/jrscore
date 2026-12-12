/*
 * jrs_character - creator tools (v5.0.0)
 *
 * Client-only additions to the creator UI. Loaded after script.js and kept in
 * its own file so it never touches the shared script. Everything here talks to
 * the game only through the existing controls: values are applied by setting a
 * slider and firing its own input/change events, so the original handlers post
 * the original NUI endpoints (globalAppearance, SkinColourValue, EyeColourValue).
 *
 *   - step track in the identity / appearance headers
 *   - side rail on the appearance screen, per-row reset
 *   - live name / birth date / lore validation
 *   - focus + aria pass for arrows, swatches, sliders and inputs
 *
 * No user or server text is ever written with innerHTML: labels go through
 * textContent, attributes through setAttribute. The only markup strings are
 * the constant SVG icon paths below.
 */
(function () {
    'use strict';

    var doc = document;
    function byId(id) { return doc.getElementById(id); }

    /* ------------------------------------------------------------------ */
    /* helpers                                                             */
    /* ------------------------------------------------------------------ */
    function tr(key, fallback) {
        try {
            if (window.JrsI18n && typeof window.JrsI18n.t === 'function') return window.JrsI18n.t(key, fallback);
        } catch (e) { /* fall through */ }
        return fallback;
    }

    function fmt(key, fallback) {
        var args = Array.prototype.slice.call(arguments, 2);
        var i = 0;
        return String(tr(key, fallback)).replace(/%[ds]/g, function () {
            var v = args[i++];
            return v === undefined ? '' : String(v);
        });
    }

    function el(tag, attrs, text) {
        var node = doc.createElement(tag);
        if (attrs) {
            Object.keys(attrs).forEach(function (k) { node.setAttribute(k, String(attrs[k])); });
        }
        if (text !== undefined && text !== null) node.textContent = String(text);
        return node;
    }

    var SVG_NS = 'http://www.w3.org/2000/svg';
    function icon(path, vb) {
        var svg = doc.createElementNS(SVG_NS, 'svg');
        svg.setAttribute('viewBox', vb || '0 0 24 24');
        svg.setAttribute('aria-hidden', 'true');
        svg.setAttribute('focusable', 'false');
        var p = doc.createElementNS(SVG_NS, 'path');
        p.setAttribute('d', path);
        svg.appendChild(p);
        return svg;
    }

    var ICON = {
        body: 'M12 3a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM7 21v-6l-2-5h14l-2 5v6',
        regions: 'M12 4a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM10.5 8h.01M13.5 8h.01M10 10.2c1.2.8 2.8.8 4 0M5 21c0-4 3-6 7-6s7 2 7 6',
        colour: 'M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11z',
        reset: 'M3 8a5 5 0 1 0 2-4M3 3v4h4'
    };

    function isTextField(node) {
        if (typeof window.isCreatorTextField === 'function') return window.isCreatorTextField(node);
        return !!node && (node.tagName === 'TEXTAREA' || (node.tagName === 'INPUT' && node.type !== 'range'));
    }

    function visible(id) {
        var n = byId(id);
        return !!n && !n.classList.contains('hidden');
    }

    function clampInt(v, lo, hi) {
        var n = Math.round(Number(v));
        if (!isFinite(n)) n = lo;
        return Math.max(lo, Math.min(hi, n));
    }

    /* ------------------------------------------------------------------ */
    /* relabel: every static string made here carries its i18n key         */
    /* ------------------------------------------------------------------ */
    function label(node, key, fallback) {
        node.setAttribute('data-cxk', key);
        node.setAttribute('data-cxf', fallback);
        node.textContent = tr(key, fallback);
        return node;
    }

    function relabel() {
        doc.querySelectorAll('[data-cxk]').forEach(function (n) {
            n.textContent = tr(n.getAttribute('data-cxk'), n.getAttribute('data-cxf') || '');
        });
        doc.querySelectorAll('[data-cxk-aria]').forEach(function (n) {
            n.setAttribute('aria-label', tr(n.getAttribute('data-cxk-aria'), n.getAttribute('data-cxf-aria') || ''));
        });
        doc.querySelectorAll('[data-cxk-title]').forEach(function (n) {
            var t = tr(n.getAttribute('data-cxk-title'), n.getAttribute('data-cxf-title') || '');
            n.setAttribute('title', t);
            n.setAttribute('aria-label', t);
        });
        doc.querySelectorAll('[data-cxk-ph]').forEach(function (n) {
            n.setAttribute('placeholder', tr(n.getAttribute('data-cxk-ph'), n.getAttribute('data-cxf-ph') || ''));
        });
        updateStepLabels();
        renderRailLabels();
        updateUi();
        validateAllIdentity();
        a11yPass(doc);
    }

    function titled(node, key, fallback) {
        node.setAttribute('data-cxk-title', key);
        node.setAttribute('data-cxf-title', fallback);
        node.setAttribute('title', tr(key, fallback));
        node.setAttribute('aria-label', tr(key, fallback));
        return node;
    }

    /* ------------------------------------------------------------------ */
    /* toast                                                               */
    /* ------------------------------------------------------------------ */
    var toastEl = null;
    var toastTimer = null;
    function toast(text, kind) {
        if (!toastEl) {
            toastEl = el('div', { 'class': 'cx-toast', role: 'status', 'aria-live': 'polite' });
            doc.body.appendChild(toastEl);
        }
        toastEl.textContent = String(text || '').slice(0, 160);
        toastEl.className = 'cx-toast show' + (kind ? ' ' + kind : '');
        if (toastTimer) clearTimeout(toastTimer);
        toastTimer = setTimeout(function () { toastEl.classList.remove('show'); }, 2300);
    }

    /* ------------------------------------------------------------------ */
    /* step track                                                          */
    /* ------------------------------------------------------------------ */
    var STEPS = [
        ['cx.step.identity', 'Identity'],
        ['cx.step.appearance', 'Appearance'],
        ['cx.step.confirm', 'Confirm']
    ];

    function buildSteps(titleBox, active) {
        if (!titleBox || titleBox.querySelector('.cx-steps')) return;
        var list = el('ol', { 'class': 'cx-steps', 'aria-label': 'Progress', role: 'tablist' });
        STEPS.forEach(function (s, i) {
            var li = el('li', { 'data-step': String(i + 1) });
            li.appendChild(el('b', null, String(i + 1)));
            var span = el('span');
            label(span, s[0], s[1]);
            li.appendChild(span);
            list.appendChild(li);
        });
        titleBox.appendChild(list);
        list.setAttribute('data-active', String(active));
    }

    function updateStepLabels() {
        doc.querySelectorAll('.cx-steps').forEach(function (list) {
            var active = Number(list.getAttribute('data-active')) || 1;
            list.querySelectorAll('li').forEach(function (li, i) {
                li.classList.toggle('done', i + 1 < active);
                li.classList.toggle('active', i + 1 === active);
                if (i + 1 === active) li.setAttribute('aria-current', 'step');
                else li.removeAttribute('aria-current');
            });
            var second = false;
            try { second = (typeof isSecondChanceMode !== 'undefined') && isSecondChanceMode === true; } catch (e) { /* ignore */ }
            list.style.display = second ? 'none' : '';
        });
    }

    /* ------------------------------------------------------------------ */
    /* appearance state                                                    */
    /* ------------------------------------------------------------------ */
    var rows = [];              // {id, section, row, range, title, lockBtn, resetBtn}
    var opening = {};           // id -> value at menu open
    var applying = false;
    var currentSection = 'appearance';
    var rowKey = '';

    var UI = {};                // cached nodes

    function sectionOf(id) {
        return (id === 'skin_tone' || id === 'eye_colour') ? 'colour' : 'body';
    }

    function snapshot() {
        var s = {};
        rows.forEach(function (r) { s[r.id] = Number(r.range.value); });
        return s;
    }

    function sameSnap(a, b) {
        if (!a || !b) return false;
        var ka = Object.keys(a);
        if (ka.length !== Object.keys(b).length) return false;
        return ka.every(function (k) { return a[k] === b[k]; });
    }

    function rowById(id) {
        for (var i = 0; i < rows.length; i++) if (rows[i].id === id) return rows[i];
        return null;
    }

    // Set a row's slider and let the original handlers do the rest.
    function setRowValue(r, value) {
        var min = Number(r.range.min);
        var max = Number(r.range.max);
        if (!isFinite(min)) min = 0;
        if (!isFinite(max)) max = 100;
        var v = clampInt(value, min, max);
        if (Number(r.range.value) === v) return false;
        r.range.value = String(v);
        r.range.dispatchEvent(new Event('input', { bubbles: true }));
        r.range.dispatchEvent(new Event('change', { bubbles: true }));
        return true;
    }

    function applySnapshot(snap, onlySection) {
        var changed = 0;
        applying = true;
        try {
            rows.forEach(function (r) {
                if (onlySection && r.section !== onlySection) return;
                if (Object.prototype.hasOwnProperty.call(snap, r.id)) {
                    if (setRowValue(r, snap[r.id])) changed++;
                }
            });
        } finally {
            applying = false;
        }
        return changed;
    }

    /* ------------------------------------------------------------------ */
    /* appearance screen: rail, head, tools, row decoration                */
    /* ------------------------------------------------------------------ */
    var RAIL = [
        ['appearance', 'cx.rail.appearance', 'Appearance', ICON.body]
    ];

    function buildChrome() {
        var menu = byId('GlobalCharacterMenu');
        var container = byId('GlobalSettingsContainer');
        if (!menu || !container || UI.built) return;
        var content = menu.querySelector('.CharactersMenuContent');
        var elemBox = menu.querySelector('.CharactersMenuElem');
        if (!content || !elemBox) return;
        UI.built = true;

        buildSteps(menu.querySelector('.title'), 2);

        // rail
        var rail = el('div', { 'class': 'cx-rail', role: 'tablist', 'aria-orientation': 'vertical' });
        rail.setAttribute('data-cxk-aria', 'cx.rail.label');
        rail.setAttribute('data-cxf-aria', 'Appearance sections');
        rail.setAttribute('aria-label', tr('cx.rail.label', 'Appearance sections'));
        UI.railBtns = {};
        RAIL.forEach(function (r) {
            var b = el('button', { type: 'button', 'class': 'cx-rail-btn', role: 'tab', 'data-section': r[0], 'aria-selected': 'false' });
            b.appendChild(icon(r[3]));
            var t = el('span');
            label(t, r[1], r[2]);
            b.appendChild(t);
            b.appendChild(el('span', { 'class': 'cx-badge', 'aria-hidden': 'true' }));
            b.addEventListener('click', function () { showSection(r[0]); });
            rail.appendChild(b);
            UI.railBtns[r[0]] = b;
        });
        // horizontal tab strip right under the header (title + step track), above the content
        var titleBox = menu.querySelector('.title');
        if (titleBox && titleBox.parentNode) titleBox.parentNode.insertBefore(rail, titleBox.nextSibling); else content.insertBefore(rail, content.firstChild);
        rail.setAttribute('aria-orientation', 'horizontal');
        menu.classList.add('cx-has-tabs');
        // ONE real tab -> no strip (the header tools row was removed on request).
        rail.hidden = RAIL.length < 2;
        if (typeof window.scheduleCreatorViewControlsSync === 'function') window.scheduleCreatorViewControlsSync();

        // section head
        var head = el('div', { 'class': 'cx-section-head' });
        UI.headTitle = el('h2');
        UI.headCount = el('span');
        var headTools = el('div', { 'class': 'cx-tool-row' });
        headTools.appendChild(UI.headCount);
        head.appendChild(UI.headTitle);
        head.appendChild(headTools);
        elemBox.insertBefore(head, container);
        UI.head = head;

        // camera panel: the shared .jcam strip is parked here by script.js (mountCreatorCamera)
        var camBox = el('div', { 'class': 'cx-camera-slot cx-camera-tab', id: 'cxCameraBox', role: 'group' });
        camBox.setAttribute('data-caption', tr('cx.camera.title', 'Camera'));
        // docked at the bottom of the panel, above the hint line and the action buttons; always visible
        var inter = content.querySelector('.CharactersMenuInteraction');
        if (inter) content.insertBefore(camBox, inter); else content.appendChild(camBox);

        container.addEventListener('input', onRowActivity, true);
        container.addEventListener('change', onRowActivity, true);

        new MutationObserver(scheduleDecorate).observe(container, { childList: true });
    }

    function onRowActivity(ev) {
        if (applying) return;
        if (ev && ev.target && ev.target.type === 'range') syncFill(ev.target);
        updateModified();
    }

    function renderRailLabels() {
        if (!UI.headTitle) return;
        var map = {
            appearance: ['cx.section.appearance', 'Appearance'],
            camera: ['cx.section.camera', 'Camera']
        };
        var m = map[currentSection] || map.appearance;
        UI.headTitle.textContent = tr(m[0], m[1]);
    }

    function showSection(name) {
        if (!UI.railBtns || !UI.railBtns[name]) return;
        currentSection = name;
        Object.keys(UI.railBtns).forEach(function (k) {
            var on = k === name;
            UI.railBtns[k].setAttribute('aria-selected', on ? 'true' : 'false');
            UI.railBtns[k].setAttribute('tabindex', on ? '0' : '-1');
        });
        var camera = name === 'camera';
        var app = name === 'appearance';
        var container = byId('GlobalSettingsContainer');
        if (container) container.style.display = app ? '' : 'none';
        var regBox = byId('cxRegions');
        if (regBox) regBox.hidden = !(app && regBox.children.length);
        var camBox = byId('cxCameraBox');
        rows.forEach(function (r) {
            if (app) r.row.removeAttribute('data-cx-hidden');
            else r.row.setAttribute('data-cx-hidden', '1');
        });
        if (UI.headCount) UI.headCount.style.display = app ? '' : 'none';
        renderRailLabels();
        updateUi();
    }

    function updateModified() {
        if (!rows.length) return;
        var counts = { appearance: 0 };
        rows.forEach(function (r) {
            if (Object.prototype.hasOwnProperty.call(opening, r.id) && Number(r.range.value) !== opening[r.id]) counts.appearance++;
        });
        ['appearance'].forEach(function (k) {
            var b = UI.railBtns && UI.railBtns[k];
            if (!b) return;
            var badge = b.querySelector('.cx-badge');
            if (badge) badge.textContent = counts[k] ? String(counts[k]) : '';
        });
    }

    function updateUi() {
        if (!UI.built) return;
        if (UI.headCount) {
            UI.headCount.textContent = currentSection === 'appearance' ? fmt('cx.count', '%d settings', rows.length) : '';
        }
        var regionBox = byId('cxRegions');
        if (regionBox && currentSection === 'appearance') regionBox.hidden = !regionBox.children.length;
        updateModified();
    }

    /* ---- decorate the rows script.js builds ---- */
    var decorateTimer = null;
    function scheduleDecorate() {
        if (decorateTimer) return;
        decorateTimer = setTimeout(function () { decorateTimer = null; decorateRows(); }, 30);
    }

    function decorateRows() {
        var container = byId('GlobalSettingsContainer');
        if (!container) return;
        var fresh = false;
        var found = [];
        container.querySelectorAll('.GlobalSettingsElem').forEach(function (rowEl) {
            var style = rowEl.querySelector('.styleElem');
            var range = rowEl.querySelector('input[type="range"]');
            if (!style || !range || !style.id) return;
            var m = /^item_app_([A-Za-z0-9_]{1,40})$/.exec(style.id);
            if (!m) return;
            var id = m[1];
            var existing = rowById(id);
            if (existing && existing.row === rowEl) { found.push(existing); return; }
            fresh = true;
            var titleEl = rowEl.querySelector('.elemTitle');
            var r = { id: id, section: sectionOf(id), row: rowEl, range: range, title: titleEl ? titleEl.textContent : id };
            rowEl.setAttribute('data-cx-section', r.section);
            rowEl.setAttribute('data-cx', '1');
            addRowTools(r, style);
            range.setAttribute('aria-label', r.title);
            syncFill(range);
            found.push(r);
        });
        var key = found.map(function (r) { return r.id; }).join('|');
        if (fresh || key !== rowKey) {
            // A freshly built menu: new opening values.
            rows = found;
            rowKey = key;
            opening = snapshot();
            showSection(currentSection);
        }
        a11yPass(container);
    }

    function addRowTools(r, style) {
        var tools = el('div', { 'class': 'cx-row-tools' });
        var reset = el('button', { type: 'button', 'class': 'cx-mini' });
        reset.appendChild(icon(ICON.reset, '0 0 16 16'));
        titled(reset, 'cx.row.reset', 'Reset to opening value');
        reset.addEventListener('click', function (ev) {
            ev.preventDefault();
            if (Object.prototype.hasOwnProperty.call(opening, r.id)) {
                applying = true;
                try { setRowValue(r, opening[r.id]); } finally { applying = false; }
            }
            updateModified();
        });
        tools.appendChild(reset);
        style.appendChild(tools);
        r.resetBtn = reset;
    }

    /* ------------------------------------------------------------------ */
    /* a11y + range fill                                                   */
    /* ------------------------------------------------------------------ */
    function syncFill(range) {
        if (!range || range.type !== 'range') return;
        var min = Number(range.min || 0);
        var max = Number(range.max || 100);
        var pct = Math.max(0, Math.min(100, ((Number(range.value) - min) / Math.max(max - min, 1)) * 100));
        range.style.setProperty('--cx-fill', pct.toFixed(2) + '%');
    }

    function a11yPass(root) {
        if (!root || !root.querySelectorAll) return;
        root.querySelectorAll('a.arrow').forEach(function (a) {
            if (a.getAttribute('data-cxa')) return;
            a.setAttribute('data-cxa', '1');
            a.setAttribute('role', 'button');
            a.setAttribute('tabindex', '0');
            var img = a.querySelector('img');
            var name = img ? img.getAttribute('alt') : '';
            if (!name) {
                var aid = String(a.id || '');
                if (/left|prev/i.test(aid)) name = tr('character_arrow_left', 'Arrow left');
                else if (/right|next/i.test(aid)) name = tr('character_arrow_right', 'Arrow right');
            }
            if (name) a.setAttribute('aria-label', name);
        });
        root.querySelectorAll('.coloursDiv a').forEach(function (a) {
            if (!a.hasAttribute('data-cxa')) {
                a.setAttribute('data-cxa', '1');
                a.setAttribute('role', 'button');
                var img = a.querySelector('img');
                if (img && img.getAttribute('alt')) a.setAttribute('aria-label', img.getAttribute('alt'));
            }
            a.setAttribute('aria-pressed', a.querySelector('.Colour.selected') ? 'true' : 'false');
        });
        root.querySelectorAll('input[type="range"]').forEach(function (r) {
            if (!r.hasAttribute('data-cxr')) {
                r.setAttribute('data-cxr', '1');
                syncFill(r);
            }
        });
        root.querySelectorAll('input[placeholder], textarea[placeholder]').forEach(function (n) {
            if (!n.getAttribute('aria-label') && n.type !== 'range') n.setAttribute('aria-label', n.getAttribute('placeholder'));
        });
    }

    doc.addEventListener('keydown', function (ev) {
        var t = ev.target;
        if (t && t.matches && t.matches('a.arrow[role="button"], .coloursDiv a[role="button"]') && (ev.key === 'Enter' || ev.key === ' ')) {
            ev.preventDefault();
            t.click();
            setTimeout(function () { a11yPass(t.closest('.GlobalSettingsElem') || doc); }, 0);
        }
    });

    doc.addEventListener('click', function (ev) {
        var t = ev.target && ev.target.closest ? ev.target.closest('.coloursDiv a') : null;
        if (t) setTimeout(function () { a11yPass(t.parentNode || doc); }, 0);
    }, true);

    doc.addEventListener('input', function (ev) {
        if (ev.target && ev.target.type === 'range') syncFill(ev.target);
    }, true);

    /* ------------------------------------------------------------------ */
    /* identity screen: live validation                                    */
    /* ------------------------------------------------------------------ */
    var rules = { nameMin: 2, nameMax: 25, loreMax: 400 };
    var touched = {};
    var NAME_BAD = /[\d<>{}\[\]\\\/@#$%^*_=+|~`]/;

    function hintLine(kind, text) {
        var p = el('p', { 'class': 'cx-hint ' + kind }, text);
        return p;
    }

    function nameState(value) {
        var v = String(value || '').trim();
        if (!v) return { kind: 'bad', key: 'cx.val.required', fb: 'This field is required', cls: '' };
        if (v.length < rules.nameMin) return { kind: 'warn', key: 'cx.val.short', fb: 'Use at least 2 characters', cls: 'cx-warn' };
        if (NAME_BAD.test(v)) return { kind: 'warn', key: 'cx.val.symbols', fb: 'Remove digits and symbols', cls: 'cx-warn' };
        return { kind: 'ok', key: 'cx.val.ok', fb: 'Looks good', cls: 'cx-valid' };
    }

    function validateNames() {
        var box = byId('cxNameHints');
        if (!box) return;
        box.textContent = '';
        [['characterName', 'cx.a11y.name', 'First name'], ['characterSurname', 'cx.a11y.surname', 'Last name']].forEach(function (f) {
            var input = byId(f[0]);
            if (!input) return;
            input.classList.remove('cx-valid', 'cx-warn');
            if (!touched[f[0]]) return;
            var st = nameState(input.value);
            if (st.cls) input.classList.add(st.cls);
            if (st.kind !== 'bad' && input.classList.contains('creator-input-invalid')) input.classList.remove('creator-input-invalid');
            if (st.kind !== 'ok') box.appendChild(hintLine(st.kind, tr(f[1], f[2]) + ': ' + tr(st.key, st.fb)));
        });
    }

    function ageOf(iso) {
        var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(iso || ''));
        if (!m) return null;
        var y = Number(m[1]), mo = Number(m[2]), d = Number(m[3]);
        var wy = typeof CHARACTER_WORLD_YEAR !== 'undefined' ? CHARACTER_WORLD_YEAR : 1899;
        var wm = typeof CHARACTER_WORLD_MONTH !== 'undefined' ? CHARACTER_WORLD_MONTH : 6;
        var wd = typeof CHARACTER_WORLD_DAY !== 'undefined' ? CHARACTER_WORLD_DAY : 1;
        var age = wy - y;
        if (wm < mo || (wm === mo && wd < d)) age -= 1;
        return age;
    }

    function validateBirth() {
        var box = byId('cxBirthHints');
        if (!box) return;
        box.textContent = '';
        var iso = '';
        try { iso = typeof getCharacterBirthDateISO === 'function' ? getCharacterBirthDateISO() : ''; } catch (e) { iso = ''; }
        var anyPicked = false;
        try { anyPicked = !!(birthDateState && (birthDateState.day || birthDateState.month || birthDateState.year)); } catch (e) { anyPicked = false; }
        var flagged = !!doc.querySelector('#BirthdayContainer .creator-input-invalid');
        if (!anyPicked && !flagged) return;
        var minAge = typeof CHARACTER_MINIMUM_AGE !== 'undefined' ? CHARACTER_MINIMUM_AGE : 18;
        if (!iso) {
            box.appendChild(hintLine(anyPicked ? 'warn' : 'bad', tr('cx.val.birth_missing', 'Pick day, month and year')));
            return;
        }
        if (!/^\d{4}-\d{2}-\d{2}$/.test(iso)) {
            box.appendChild(hintLine('bad', tr('cx.val.birth_invalid', 'This date does not exist')));
            return;
        }
        var age = ageOf(iso);
        var old = true;
        try { old = typeof isBirthDateOldEnough === 'function' ? isBirthDateOldEnough(iso) : (age >= minAge); } catch (e) { old = age >= minAge; }
        if (!old) box.appendChild(hintLine('bad', fmt('cx.val.birth_young', 'Your character must be at least %d years old', minAge)));
        else box.appendChild(hintLine('ok', fmt('cx.val.birth_ok', 'Age: %d years', age)));
    }

    function validateLore() {
        var lore = byId('characterLore');
        if (!lore) return;
        lore.classList.remove('cx-valid');
        if (touched.characterLore && lore.value.trim().length >= 10 && lore.classList.contains('creator-input-invalid')) lore.classList.remove('creator-input-invalid');
    }

    function validateAllIdentity() { validateNames(); validateBirth(); validateLore(); }

    function buildIdentity() {
        var menu = byId('CharactersMenu');
        if (!menu || menu.getAttribute('data-cx')) return;
        menu.setAttribute('data-cx', '1');
        buildSteps(menu.querySelector('.title'), 1);

        var nameBox = byId('NameContainer');
        if (nameBox) {
            var hints = el('div', { 'class': 'cx-hints', id: 'cxNameHints', role: 'status', 'aria-live': 'polite' });
            nameBox.parentNode.insertBefore(hints, nameBox.nextSibling);
        }
        var birth = byId('BirthdayContainer');
        if (birth) {
            var bh = el('div', { 'class': 'cx-hints', id: 'cxBirthHints', role: 'status', 'aria-live': 'polite' });
            birth.parentNode.insertBefore(bh, birth.nextSibling);
            // The dropdown buttons change text when a value is picked.
            new MutationObserver(function () { touched.birth = true; validateBirth(); })
                .observe(birth, { childList: true, characterData: true, subtree: true, attributes: true, attributeFilter: ['class'] });
        }
        var lore = byId('characterLore');
        if (lore) {
            lore.setAttribute('maxlength', String(rules.loreMax));
            lore.addEventListener('input', function () { touched.characterLore = true; validateLore(); });
            lore.addEventListener('blur', function () { touched.characterLore = true; validateLore(); });
        }
        ['characterName', 'characterSurname'].forEach(function (id) {
            var input = byId(id);
            if (!input) return;
            input.addEventListener('input', function () { touched[id] = true; validateNames(); });
            input.addEventListener('blur', function () { touched[id] = true; validateNames(); });
        });
        validateAllIdentity();
        probeRules();
    }

    var probed = false;
    function probeRules() {
        if (probed || typeof creatorPost !== 'function') return;
        probed = true;
        try {
            var req = creatorPost('getCreatorRules', {}, function (res) {
                if (!res || typeof res !== 'object') return;
                if (isFinite(Number(res.nameMin))) rules.nameMin = clampInt(res.nameMin, 1, 10);
                if (isFinite(Number(res.nameMax))) rules.nameMax = clampInt(res.nameMax, 5, 50);
                if (isFinite(Number(res.loreMax))) rules.loreMax = clampInt(Math.min(400, res.loreMax), 100, 400);
                var lore = byId('characterLore');
                if (lore) lore.setAttribute('maxlength', String(rules.loreMax));
                ['characterName', 'characterSurname'].forEach(function (id) {
                    var n = byId(id);
                    if (n) n.setAttribute('maxlength', String(rules.nameMax));
                });
                validateAllIdentity();
            });
            if (req && typeof req.fail === 'function') req.fail(function () { /* callback not registered: defaults stay */ });
        } catch (e) { /* standalone preview */ }
    }

    // After the form is cleared by script.js the touched flags must reset too.
    var origReset = null;
    function wrapReset() {
        if (typeof window.resetCharData !== 'function' || origReset) return;
        origReset = window.resetCharData;
        window.resetCharData = function () {
            var out = origReset.apply(this, arguments);
            touched = {};
            validateAllIdentity();
            return out;
        };
    }

    /* ------------------------------------------------------------------ */
    /* step tracking + boot                                                */
    /* ------------------------------------------------------------------ */
    function watchMenus() {
        ['GlobalCharacterMenu', 'CharactersMenu'].forEach(function (id) {
            var n = byId(id);
            if (!n) return;
            new MutationObserver(function () {
                if (!n.classList.contains('hidden')) {
                    if (id === 'GlobalCharacterMenu') { buildChrome(); scheduleDecorate(); }
                    else buildIdentity();
                    updateStepLabels();
                }
            }).observe(n, { attributes: true, attributeFilter: ['class'] });
        });
    }

    function boot() {
        wrapReset();
        buildIdentity();
        buildChrome();
        watchMenus();
        a11yPass(doc);
        updateStepLabels();
        if (window.JrsI18n && typeof window.JrsI18n.onChange === 'function') window.JrsI18n.onChange(relabel);
        if (visible('GlobalCharacterMenu')) scheduleDecorate();
    }

    if (doc.readyState === 'loading') doc.addEventListener('DOMContentLoaded', boot);
    else boot();

    // Small surface for manual testing in the browser console / preview.
    // Slider cells: one visible cell per option when small, 6 when large, never more than 10.
    function segmentSliders() {
        doc.querySelectorAll('input[type="range"]').forEach(function (r) {
            var span = Math.abs((Number(r.max) || 0) - (Number(r.min) || 0));
            var segs = 6;                      // one tick pattern for every picker (owner: identical component)
            if (r.getAttribute('data-cx-segs') !== String(segs)) {
                r.setAttribute('data-cx-segs', String(segs));
                r.style.setProperty('--cx-segs', String(segs));
            }
        });
    }
    var segTimer = null;
    new MutationObserver(function () { if (!segTimer) segTimer = setTimeout(function () { segTimer = null; segmentSliders(); }, 40); })
        .observe(doc.documentElement, { childList: true, subtree: true });
    segmentSliders();

    /* ------------------------------------------------------------------ */
    /* shared style picker (.jrow): '< label >' brush arrows + segmented   */
    /* slider (round knob) + a short caption such as "Style 7 / 17".       */
    /* Layout is CSS (responsive.css "STYLE PICKER"); this only adds the    */
    /* caption node and keeps it in sync. Handlers, ids and payloads of the */
    /* rows script.js builds are untouched.                                 */
    /* ------------------------------------------------------------------ */
    var PICK_HOSTS = '.styleElem, .ContextElem, .TintElem .sliderElemTypeTwo';
    var NUM_TAIL = /^(.*?)(-?\d+)\s*$/;
    function isolate(txt) { return '⁦' + txt + '⁩'; }
    function pickChip(host) { return host.querySelector('.sliderValue, .sliderValueTypeTwo'); }
    function pickText(host, range) {
        var chip = pickChip(host);
        var t = chip ? String(chip.textContent || '').replace(/\s+/g, ' ').trim() : '';
        if (host.hasAttribute('data-cap-raw')) return String(chip ? chip.textContent : '').trim();   // caption written by its owner (birth date)
        var min = Number(range.min), max = Number(range.max), v = Number(range.value);
        if (!isFinite(min)) min = 0;
        if (!isFinite(max) || max < min) max = min;
        if (!isFinite(v)) v = min;
        v = Math.max(min, Math.min(max, v));                      // never "20 / 15"
        if (t.indexOf('/') >= 0) return t.replace(/(\d+)\s*\/\s*(\d+)/, function (a, x, y) { var nx = Math.min(Number(x), Number(y)); return isolate(nx + ' / ' + y); });
        var m = NUM_TAIL.exec(t);
        if (!m) return t;                              // "180 cm": already a short caption
        if (min === 0 && v === 0) return tr('cx.pick.none', 'None');
        var prefix = m[1].trim() || tr('character_style', 'Style');
        var count = min === 0 ? max : max - min + 1;          // 1-based index within 1..count (0 = None when the list starts at 0)
        var idx = min === 0 ? v : v - min + 1;
        return prefix + ' ' + isolate(idx + ' / ' + count);
    }
    function pickUpdate(host) {
        var range = host.querySelector('input[type="range"]');
        var cap = host.querySelector(':scope > .jrow-cap');
        if (!range || !cap) return;
        var txt = pickText(host, range);
        if (cap.textContent !== txt) cap.textContent = txt;
    }
    function pickScan() {
        knobSyncAll();
        doc.querySelectorAll(PICK_HOSTS).forEach(function (host) {
            if (host.id === 'sex_selector' || host.id === 'ped_selector') return;
            var range = host.querySelector('input[type="range"]');
            if (!range) return;
            if (!host.classList.contains('jrow')) {
                host.classList.add('jrow');
                if (!host.classList.contains('styleElem') && !host.classList.contains('ContextElem')) host.classList.add('jrow-bare');
            }
            arrowState(host); knobSync(host);
            if (host.classList.contains('ContextElem')) return;      // its caption is written by the handlers (script.js)
            if (!host.querySelector(':scope > .jrow-cap')) {
                var cap = el('div', { 'class': 'jrow-cap', 'aria-hidden': 'true' });
                host.appendChild(cap);
            }
            pickUpdate(host);
        });
    }
    /* end-of-list state on the two arrows of a row (first = previous, last = next; RTL only moves them) */
    function arrowState(host) {
        var range = host.querySelector('input[type="range"]'); if (!range) return;
        var arrows = host.querySelectorAll('a.arrow'); if (arrows.length < 2) return;
        var v = Number(range.value), lo = Number(range.min), hi = Number(range.max);
        var a = arrows[0], b = arrows[arrows.length - 1];
        a.classList.toggle('is-end', v <= lo); a.setAttribute('aria-disabled', v <= lo ? 'true' : 'false');
        b.classList.toggle('is-end', v >= hi); b.setAttribute('aria-disabled', v >= hi ? 'true' : 'false');
    }
    /* smooth knob: the native thumb is invisible (it still does pointer, keys, RTL, payloads); a .jrow-knob follows value as a CONTINUOUS
       fraction of the track and glides (CSS transition). While the pointer drags, the knob follows the pointer itself and snaps to the
       option on release. */
    function knobFraction(range) {
        var lo = Number(range.min), hi = Number(range.max), v = Number(range.value);
        if (!isFinite(lo)) lo = 0; if (!isFinite(hi) || hi <= lo) return 0;
        return Math.max(0, Math.min(1, (v - lo) / (hi - lo)));
    }
    var trackRO = (typeof ResizeObserver === 'function') ? new ResizeObserver(function (list) {
        list.forEach(function (en) { en.target.__w = en.contentRect.width; var h = en.target.parentNode; if (h) knobSync(h); });
    }) : null;
    function knobEnsure(host) {
        var range = host.querySelector('input[type="range"]'); if (!range) return null;
        var tr_ = host.querySelector(':scope > .jrow-track');
        if (!tr_) {
            tr_ = el('span', { 'class': 'jrow-track', 'aria-hidden': 'true' }); tr_.appendChild(el('i', { 'class': 'jrow-fill' })); tr_.appendChild(el('i', { 'class': 'jrow-knob' })); host.appendChild(tr_);
            if (trackRO) trackRO.observe(tr_);
        }
        return range;
    }
    function knobSync(host) {
        var range = knobEnsure(host); if (!range || host.classList.contains('is-drag')) return;
        var f = knobFraction(range);
        var tr_ = host.querySelector(':scope > .jrow-track'), w = tr_ ? (tr_.__w || 0) : 0;
        var fs_ = f.toFixed(4);
        if (host.style.getPropertyValue('--jp') !== fs_) host.style.setProperty('--jp', fs_);
        if (tr_ && w) { var px = (f * w).toFixed(1) + 'px'; if (host.style.getPropertyValue('--jx') !== px) host.style.setProperty('--jx', px); }
    }
    function knobSyncAll() { doc.querySelectorAll('.jrow').forEach(knobSync); }
    function hostOf(node) { return node && node.closest ? node.closest('.jrow') : null; }
    var dragHost = null, dragRange = null, dragRect = null, dragRaf = 0, dragF = 0, dragChanged = false;
    var dragLastX = 0, dragCarryX = 0;
    function dragPaint() {
        dragRaf = 0; if (!dragHost) return;
        var w = dragRect ? dragRect.width : 0;
        if (!w) { var tr_ = dragHost.querySelector(':scope > .jrow-track'); w = tr_ && tr_.__w ? tr_.__w : 0; }
        dragHost.style.setProperty('--jp', dragF.toFixed(4)); dragHost.style.setProperty('--jx', (dragF * w).toFixed(1) + 'px');
    }
    function trackRect(host) {
        var tr_ = host && host.querySelector ? host.querySelector(':scope > .jrow-track') : null;
        if (!tr_) return null;
        var r = tr_.getBoundingClientRect();
        return (r && r.width > 1) ? r : null;
    }
    function dragMove(ev) {
        if (!dragHost || !dragRange || !dragRect) return;
        var dx = ev.clientX - dragLastX;
        dragLastX = ev.clientX;
        dragCarryX += dx;
        var lo = Number(dragRange.min), hi = Number(dragRange.max), step = Number(dragRange.step);
        if (!isFinite(lo)) lo = 0;
        if (!isFinite(hi) || hi < lo) hi = lo;
        if (!isFinite(step) || step <= 0) step = 1;
        // Fine drag: one crossed distance changes exactly one option. CEF's
        // native range maps a fast cursor move to a far-away value; this keeps
        // the control deliberate, while the arrows still provide quick steps.
        var optionCount = Math.max(1, Math.round((hi - lo) / step));
        var pixelsPerStep = Math.max(8, Math.min(18, dragRect.width / optionCount * 2));
        if (Math.abs(dragCarryX) < pixelsPerStep) return;
        var direction = dragCarryX > 0 ? 1 : -1;
        dragCarryX -= direction * pixelsPerStep;
        var next = Number(dragRange.value) + direction * step;
        next = Math.max(lo, Math.min(hi, next));
        if (Number(dragRange.value) !== next) {
            dragRange.value = String(next);
            dragChanged = true;
            dragRange.dispatchEvent(new Event('input', { bubbles: true }));
        }
        dragF = knobFraction(dragRange);
        if (!dragRaf) dragRaf = requestAnimationFrame(dragPaint);
    }
    function dragEnd() {
        if (!dragHost) return;
        var h = dragHost, r = dragRange, changed = dragChanged;
        dragHost = null; dragRange = null; dragRect = null; dragChanged = false; dragLastX = 0; dragCarryX = 0; h.classList.remove('is-drag');
        if (changed && r) r.dispatchEvent(new Event('change', { bubbles: true }));
        knobSync(h);                                   // snap to the nearest option with the CSS ease
    }
    function knobStart() {
        doc.addEventListener('pointerdown', function (ev) {
            var t = ev.target; if (!t || t.type !== 'range') return;
            var h = hostOf(t); if (!h) return;
            // These pickers are discrete. Own their drag so the hidden native
            // thumb cannot skip several values on a fast pointer update.
            t.step = '1';
            ev.preventDefault();
            dragHost = h; dragRange = t; dragRect = trackRect(h) || t.getBoundingClientRect(); dragChanged = false;
            dragLastX = ev.clientX; dragCarryX = 0; dragF = knobFraction(t); h.classList.add('is-drag');
            try { t.setPointerCapture(ev.pointerId); } catch (_) { /* ignore */ }
            try { t.focus({ preventScroll: true }); } catch (_) { /* ignore */ }
        }, true);
        doc.addEventListener('pointermove', dragMove, true);
        ['pointerup', 'pointercancel'].forEach(function (n) { doc.addEventListener(n, dragEnd, true); });
        window.addEventListener('blur', function (e) { if (e.target === window) dragEnd(); }, true);
        /* The wheel belongs to the list: it scrolls the page even when the cursor sits on a slider,
           and it never changes a value by accident. Values move by dragging the knob or by the arrows. */
        doc.addEventListener('input', function (ev) { var h = ev.target && ev.target.type === 'range' ? hostOf(ev.target) : null; if (h) knobSync(h); }, true);
        ['click', 'keydown', 'change'].forEach(function (n) { doc.addEventListener(n, function () { setTimeout(knobSyncAll, 0); }, true); });
    }
    var pickTimer = null;
    function pickSoon() { if (!pickTimer) pickTimer = setTimeout(function () { pickTimer = null; pickScan(); }, 30); }
    function pickStart() {
        knobStart();
        pickScan();
        new MutationObserver(function (list) {
            for (var i = 0; i < list.length; i++) {
                var t = list[i].target;
                var node = t && t.nodeType === 3 ? t.parentNode : t;
                if (node && node.closest && node.closest('.jrow-cap')) continue;   // our own writes
                pickSoon();
                return;
            }
        }).observe(doc.body, { childList: true, subtree: true, characterData: true });
        ['input', 'change', 'click'].forEach(function (n) { doc.addEventListener(n, pickSoon, true); });
        /* hold an arrow: after 350 ms repeat every 80 ms (the arrow's own click handler does the stepping, payloads unchanged) */
        var holdT = null, holdI = null, held = null, swallow = false;
        function stopHold() { clearTimeout(holdT); clearInterval(holdI); holdT = holdI = null; held = null; }
        doc.addEventListener('pointerdown', function (ev) {
            var a = ev.target && ev.target.closest ? ev.target.closest('a.arrow, .cx-age-btn') : null;
            if (!a || ev.button !== 0) return;
            stopHold(); held = a;
            holdT = setTimeout(function () {
                swallow = true;
                holdI = setInterval(function () {
                    if (!held || held.classList.contains('is-end') || !doc.body.contains(held)) { stopHold(); return; }
                    held.click();
                }, 80);
            }, 350);
        }, true);
        ['pointerup', 'pointercancel', 'blur'].forEach(function (n) { (n === 'blur' ? window : doc).addEventListener(n, function (e) { if (n === 'blur' && e.target !== window) return; setTimeout(stopHold, 0); }, true); });
        doc.addEventListener('click', function (ev) {
            if (swallow && ev.isTrusted && ev.target.closest && ev.target.closest('a.arrow, .cx-age-btn')) { swallow = false; ev.stopImmediatePropagation(); ev.preventDefault(); }
        }, true);
    }
    if (doc.readyState === 'loading') doc.addEventListener('DOMContentLoaded', pickStart); else pickStart();

    window.JrsPick = { scan: pickScan, update: pickUpdate };

    window.CreatorTools = {
        snapshot: snapshot, showSection: showSection,
        regionsChanged: function () { if (UI.built) updateUi(); }
    };
}());
