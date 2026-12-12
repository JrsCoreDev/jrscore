/*
 * jrs_character - SIMPLE creator flow layer. Own code. No endpoint or payload changes: it only
 *   - fills sensible defaults for what it hides (age 25 -> birth date, nickname/lore empty),
 *   - re-presents the existing controls (sex buttons, age stepper, 6-row look screen, Advanced toggle),
 *   - drives the existing camera endpoint (full body on step 1, face focus while editing face/skin/hair/eyes).
 * All text via textContent. See _dev/CREATOR_SIMPLE_FLOW.md.
 */
(function () {
    'use strict';
    var doc = document;
    function byId(id) { return doc.getElementById(id); }
    function tr(k, f) { try { return window.JrsI18n.t(k, f); } catch (e) { return f; } }
    function el(tag, cls, text) { var n = doc.createElement(tag); if (cls) n.className = cls; if (text !== undefined) n.textContent = String(text); return n; }
    function keyed(n, k, f) { n.setAttribute('data-sk', k); n.setAttribute('data-sf', f); return n; }
    function shown(id) { var n = byId(id); return !!n && !n.classList.contains('hidden'); }
    function cam(target) { if (typeof window.sendCreatorViewAction === 'function') window.sendCreatorViewAction('focus', { target: target }); }
    function relabel() { doc.querySelectorAll('[data-sk]').forEach(function (n) { n.textContent = tr(n.getAttribute('data-sk'), n.getAttribute('data-sf')); }); }
    function isRtl() { return doc.body.classList.contains('jrs-rtl') || doc.body.classList.contains('lang-rtl'); }

    var DEFAULT_AGE = 25, MIN_AGE = 18, MAX_AGE = 80;
    var dt = null;                       // { d, m, y } = the chosen birth date (world calendar)
    var age = DEFAULT_AGE;
    var built1 = false, built2 = false;
    var MONTHS = {
        en: ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'],
        ar: [(globalThis.JRS_AR.text_bc40bf9bf5db288f), (globalThis.JRS_AR.text_4c9195d55893ea80), (globalThis.JRS_AR.text_121f3712ae7c2f02), (globalThis.JRS_AR.text_b5021be42c23b9a0), (globalThis.JRS_AR.text_e490a80977c55b97), (globalThis.JRS_AR.text_f6c57592aa1d2217), (globalThis.JRS_AR.text_7f5c6765af3637c8), (globalThis.JRS_AR.text_47bea73f4ca8539b), (globalThis.JRS_AR.text_339eb2be71718ca2), (globalThis.JRS_AR.text_128ed0f7c9249594), (globalThis.JRS_AR.text_0b699e61fe99a3c1), (globalThis.JRS_AR.text_c22ea1f7f1562aec)]
    };
    function lang() { try { return window.JrsI18n && window.JrsI18n.language === 'ar' ? 'ar' : 'en'; } catch (e) { return 'en'; } }
    function world() {
        return {
            y: typeof CHARACTER_WORLD_YEAR !== 'undefined' ? CHARACTER_WORLD_YEAR : 1899,
            m: typeof CHARACTER_WORLD_MONTH !== 'undefined' ? CHARACTER_WORLD_MONTH : 6,
            d: typeof CHARACTER_WORLD_DAY !== 'undefined' ? CHARACTER_WORLD_DAY : 1
        };
    }
    function minAge() { return typeof CHARACTER_MINIMUM_AGE !== 'undefined' ? Math.max(MIN_AGE, CHARACTER_MINIMUM_AGE) : MIN_AGE; }
    function earliestYear() { return typeof CHARACTER_EARLIEST_BIRTH_YEAR !== 'undefined' ? CHARACTER_EARLIEST_BIRTH_YEAR : 1790; }
    function daysIn(y, m) { return new Date(Date.UTC(2000, m, 0)).getUTCDate() + ((m === 2 && ((y % 4 === 0 && y % 100 !== 0) || y % 400 === 0)) ? 1 : 0) - (m === 2 ? 1 : 0); }
    function ageOfDate(x) { var w = world(); var a = w.y - x.y; if (w.m < x.m || (w.m === x.m && w.d < x.d)) a -= 1; return a; }
    function yearBounds() { var w = world(); return [Math.max(earliestYear(), w.y - MAX_AGE - 1), w.y - minAge()]; }
    function fixDate() {
        var w = world();
        dt.m = Math.max(1, Math.min(12, dt.m));
        var yb = yearBounds(); dt.y = Math.max(yb[0], Math.min(yb[1], dt.y));
        dt.d = Math.max(1, Math.min(daysIn(dt.y, dt.m), dt.d));
        var a = ageOfDate(dt);
        if (a < minAge()) { dt = { y: w.y - minAge(), m: w.m, d: w.d }; }
        else if (a > MAX_AGE) { dt = { y: w.y - MAX_AGE, m: w.m, d: w.d }; }
        age = ageOfDate(dt);
    }
    var DATE_ROWS = [['d', 'cx.simple.day', 'Day'], ['m', 'cx.simple.month', 'Month'], ['y', 'cx.simple.year', 'Year']];
    function num(v, d) { v = Number(v); return isFinite(v) ? v : d; }
    /* ONE option row, the markup every creator row uses (script.js rows, hair / beard / mustache, birth date):
       title + brush arrows + segmented slider + knob + caption. creator_tools.js (JrsPick) adds the .jrow layout, track, knob and caption. */
    function mkRow(idBase, titleKey, titleFb) {
        var st = el('div', 'styleElem unselectable');
        st.appendChild(keyed(el('p', 'elemTitle', tr(titleKey, titleFb)), titleKey, titleFb));
        var sd = el('div', 'sliderDiv'), chip = el('p', 'sliderValue'); sd.appendChild(chip);
        var se = el('div', 'sliderElem');
        var mkA = function (right) {
            var a = el('a', 'arrow'); a.id = (right ? 'right_' : 'left_') + 'arrow_' + idBase;
            var im = doc.createElement('img'); im.src = './img/arrow.png'; im.alt = '';
            if (right) im.style.transform = 'rotate(180deg)';
            a.appendChild(im); return a;
        };
        var rng = doc.createElement('input'); rng.type = 'range'; rng.className = 'slider'; rng.min = '0'; rng.max = '1'; rng.value = '0';
        var left = mkA(false), right = mkA(true);
        se.appendChild(left); se.appendChild(rng); se.appendChild(right); sd.appendChild(se); st.appendChild(sd);
        return { st: st, chip: chip, rng: rng, left: left, right: right };
    }
    function isoT(t) { return '\u2066' + t + '\u2069'; }
    var dateSig = '';
    function renderDate() {
        if (!dt) return;
        var mons = MONTHS[lang()], yb = yearBounds(), n = daysIn(dt.y, dt.m);
        var spec = {
            // The visible date controls are arrow selectors. Keep the ranges
            // behind them for the existing validation/state contract, but show
            // clean values instead of slider progress counts.
            d: [1, n, dt.d, isoT(String(dt.d))],
            m: [1, 12, dt.m, mons[dt.m - 1]],
            y: [yb[0], yb[1], dt.y, String(dt.y)]
        };
        var sig = JSON.stringify(spec);
        if (sig !== dateSig) {
            dateSig = sig;
            Object.keys(spec).forEach(function (k) {
                var r = byId('rangeCxDate_' + k); if (!r) return; var v = spec[k];
                r.min = String(v[0]); r.max = String(v[1]); r.value = String(v[2]);
                var chip = r.closest('.styleElem').querySelector('.sliderValue'); if (chip) chip.textContent = v[3];
            });
            if (window.JrsPick) window.JrsPick.scan();
        }
        var line = byId('cxAgeLine');
        if (line) { var t = tr('cx.simple.age', 'Age') + ': ' + String(tr('cx.confirm.age_value', '%d years')).replace('%d', String(age)); if (line.textContent !== t) line.textContent = t; }
    }
    function setDateField(f, v) {
        touchedDate = true;
        if (!dt) applyAge();
        dt[f] = v; applyAge(); tick();
    }
    function applyAge() {
        // birthDateState / refreshBirthDropdowns / CHARACTER_* live in script.js (global lexical scope)
        if (!dt) { var w = world(); dt = { y: w.y - DEFAULT_AGE, m: w.m, d: w.d }; }
        fixDate();
        try {
            birthDateState.year = dt.y; birthDateState.month = dt.m; birthDateState.day = dt.d;
            if (typeof setBirthDateInvalid === 'function') setBirthDateInvalid(false);
            if (typeof refreshBirthDropdowns === 'function') refreshBirthDropdowns();
        } catch (e) { /* script.js not ready yet */ }
        renderDate();
    }
    function setAge(n) { var w = world(); dt = { y: w.y - Math.max(minAge(), Math.min(MAX_AGE, n)), m: w.m, d: w.d }; applyAge(); }
    var touchedDate = false;
    function stepDate(field, delta) {
        touchedDate = true;
        if (!dt) applyAge();
        if (field === 'd') { var n = daysIn(dt.y, dt.m); dt.d = ((dt.d - 1 + delta + n) % n) + 1; }
        else if (field === 'm') { dt.m = ((dt.m - 1 + delta + 12) % 12) + 1; }
        else { var yb = yearBounds(), span = yb[1] - yb[0] + 1; dt.y = yb[0] + ((dt.y - yb[0] + delta + span) % span); }
        applyAge();
    }
    function currentSex() { try { return userSex === 'Female' ? 'Female' : 'Male'; } catch (e) { return 'Male'; } }
    function refreshSex() {
        renderDate();
        var s = currentSex();
        doc.querySelectorAll('#cxSex .cx-seg').forEach(function (b) { var on = b.getAttribute('data-sex') === s; b.classList.toggle('is-on', on); b.setAttribute('aria-pressed', on ? 'true' : 'false'); });
        refreshLookRows();
    }
    function chooseSex(s) {
        if (currentSex() === s) return;
        var a = byId('right_arrow_sex_selector'); if (a) a.click();   // same handler / payload as the old stepper
        setTimeout(refreshSex, 150); setTimeout(refreshSex, 600);
    }
    var RULES = { nameMin: 2, nameMax: 25, nickMin: 2, nickMax: 25, loreMin: 10, loreMax: 400 };
    var NAME_BAD = /[\d<>{}\[\]\\\/@#$%^*_=+|~`]/;
    var NICK_BAD = /[<>{}\[\]\\\/|~`]/;
    var touchedF = {};
    var FIELDS = {
        characterName: { msg: 'cxMsgName', kind: 'name' },
        characterSurname: { msg: 'cxMsgSurname', kind: 'name' },
        characterTitle: { msg: 'cxMsgNick', kind: 'nick' },
        characterLore: { msg: 'cxMsgLore', kind: 'lore' }
    };
    function len(v) { return Array.from(String(v || '').trim()).length; }
    // -> { ok, key, fb, args } ; ok=false carries the friendly message
    function fieldState(id) {
        var i = byId(id), v = i ? i.value : '', n = len(v), f = FIELDS[id];
        if (i && i.closest('.hidden')) return { ok: true };
        if (!n) return { ok: false, key: 'cx.v.required', fb: 'This field is required' };
        if (f.kind === 'name') {
            if (n < RULES.nameMin || n > RULES.nameMax) return { ok: false, key: 'cx.v.name_range', fb: 'Use 2 to 25 characters' };
            if (NAME_BAD.test(v)) return { ok: false, key: 'cx.val.symbols', fb: 'Remove digits and symbols' };
        } else if (f.kind === 'nick') {
            if (n < RULES.nickMin || n > RULES.nickMax) return { ok: false, key: 'cx.v.nick_range', fb: 'Use 2 to 25 characters' };
            if (NICK_BAD.test(v)) return { ok: false, key: 'cx.val.symbols', fb: 'Remove digits and symbols' };
        } else if (n < RULES.loreMin) {
            return { ok: false, key: 'cx.v.story_short', fb: 'Write at least %d characters (%d to go)', args: [RULES.loreMin, RULES.loreMin - n] };
        }
        return { ok: true };
    }
    function birthOk() {
        try {
            var iso = typeof getCharacterBirthDateISO === 'function' ? getCharacterBirthDateISO() : '';
            return /^\d{4}-\d{2}-\d{2}$/.test(iso) && (typeof isBirthDateOldEnough !== 'function' || isBirthDateOldEnough(iso));
        } catch (e) { return false; }
    }
    function formOk() { return Object.keys(FIELDS).every(function (id) { return fieldState(id).ok; }) && birthOk(); }
    function fmtMsg(st) {
        var a = (st.args || []).slice();
        return String(tr(st.key, st.fb)).replace(/%d/g, function () { return String(a.shift()); });
    }
    function paintField(id) {
        var i = byId(id), f = FIELDS[id]; if (!i) return;
        var st = fieldState(id), m = byId(f.msg), shownNow = !!touchedF[id];
        i.classList.toggle('cx-ok', st.ok);
        i.classList.toggle('cx-bad', shownNow && !st.ok);
        i.setAttribute('aria-invalid', shownNow && !st.ok ? 'true' : 'false');
        if (st.ok) i.classList.remove('creator-input-invalid');
        if (m) m.textContent = shownNow && !st.ok ? fmtMsg(st) : '';
        var c = byId('cxCount_' + id);
        if (c) c.textContent = isoText(len(i.value) + ' / ' + (f.kind === 'lore' ? RULES.loreMax : RULES.nickMax));
    }
    function isoText(t) { return '⁦' + t + '⁩'; }
    function paintNext() {
        var n = byId('NextChar'); if (!n) return;
        var ok = formOk();
        n.classList.toggle('is-disabled', !ok);
        n.setAttribute('aria-disabled', ok ? 'false' : 'true');
        var msg = byId('cxFormMsg'); if (msg && ok) msg.hidden = true;
        if (msg && !ok && !msg.hidden) { var nm = { characterName: tr('cx.f.first', 'First name'), characterSurname: tr('cx.f.last', 'Last name'), characterTitle: tr('cx.f.nick', 'Nickname'), characterLore: tr('cx.f.story', 'Story') }; var l2 = Object.keys(FIELDS).filter(function (id) { return !fieldState(id).ok; }).map(function (id) { return nm[id]; }); if (!birthOk()) l2.push(tr('character_date_of_birth', 'Date of Birth')); msg.textContent = tr('cx.v.missing', 'Still missing') + ': ' + l2.join(', '); }
    }
    function tick() { Object.keys(FIELDS).forEach(paintField); paintNext(); }
    function touchAll() { Object.keys(FIELDS).forEach(function (id) { touchedF[id] = true; }); tick(); }
    function buildStep1() {
        var menu = byId('CharactersMenu'), list = menu && menu.querySelector('.CharactersMenuElem');
        if (!list || built1) return;
        built1 = true;
        menu.classList.add('cx-simple');
        var nameBox = byId('NameContainer'), anchor = byId('LoreContainer') || byId('characterLore').parentNode;
        // sex (segmented) with its own caption, in the same field grid as everything else
        var sexF = el('div', 'cx-field cx-field-sex'); sexF.id = 'cxSexField';
        var sexL = keyed(el('span', 'cx-flabel', tr('cx.f.sex', 'Sex')), 'cx.f.sex', 'Sex');
        var sex = el('div', 'cx-seg-row'); sex.id = 'cxSex'; sex.setAttribute('role', 'group');
        [['Male', 'cx.simple.male'], ['Female', 'cx.simple.female']].forEach(function (d) {
            var b = el('button', 'cx-seg'); b.type = 'button'; b.setAttribute('data-sex', d[0]);
            keyed(b, d[1], d[0]); b.textContent = tr(d[1], d[0]);
            b.addEventListener('click', function () { chooseSex(d[0]); });
            sex.appendChild(b);
        });
        sexF.appendChild(sexL); sexF.appendChild(sex);
        // Birth date uses the established in-page dropdowns (not native
        // selects, which can trap RedM's cursor). They retain day/month/year
        // validation while giving the player a familiar selector UI.
        var row = byId('BirthdayContainer');
        if (!row) return;
        row.classList.add('cx-date', 'cx-date-dropdown');
        row.setAttribute('role', 'group');
        row.setAttribute('aria-label', tr('character_date_of_birth', 'Date of Birth'));
        var msg = el('p', 'cx-form-msg'); msg.id = 'cxFormMsg'; msg.setAttribute('role', 'alert'); msg.hidden = true;
        keyed(msg, 'cx.v.fill_all', 'Fill in every field to continue.'); msg.textContent = tr('cx.v.fill_all', 'Fill in every field to continue.');
        // order: names, nickname (HTML) | sex, birth date | story | message
        anchor.parentNode.insertBefore(sexF, anchor.nextSibling);          // anchor = the story field, which sits right under the nickname
        sexF.parentNode.insertBefore(row, sexF.nextSibling);
        row.parentNode.insertBefore(msg, row.nextSibling);
        // counters live in each label row
        [['characterTitle'], ['characterLore']].forEach(function (d) {
            var i = byId(d[0]), lab = i && i.parentNode.querySelector('.cx-flabel');
            if (!lab) return;
            var c = el('span', 'cx-fcount'); c.id = 'cxCount_' + d[0]; c.setAttribute('aria-hidden', 'true');
            lab.parentNode.insertBefore(c, lab.nextSibling);
        });
        var lore = byId('characterLore'); if (lore) { lore.maxLength = RULES.loreMax; lore.rows = 4; }
        var nk = byId('characterTitle'); if (nk) nk.maxLength = RULES.nickMax;
        Object.keys(FIELDS).forEach(function (id) {
            var i = byId(id); if (!i) return;
            i.addEventListener('input', function () { paintField(id); paintNext(); });
            i.addEventListener('blur', function () { if (len(i.value) || touchedF[id]) { touchedF[id] = true; paintField(id); paintNext(); } });
            i.addEventListener('focus', function () { if (len(i.value)) { touchedF[id] = true; } });
        });
        // Next: disabled until every field is valid; a click on the disabled button explains what is missing (nothing is sent)
        doc.addEventListener('click', function (e) {
            var t = e.target.closest && e.target.closest('#NextChar'); if (!t || formOk()) return;
            e.preventDefault(); e.stopImmediatePropagation();
            // ONE concise summary near Next (what is missing); only the first field in error gets its own hint
            var badIds = Object.keys(FIELDS).filter(function (id) { return !fieldState(id).ok; });
            var names = { characterName: tr('cx.f.first', 'First name'), characterSurname: tr('cx.f.last', 'Last name'), characterTitle: tr('cx.f.nick', 'Nickname'), characterLore: tr('cx.f.story', 'Story') };
            var list = badIds.map(function (id) { return names[id]; });
            if (!birthOk()) list.push(tr('character_date_of_birth', 'Date of Birth'));
            var m = byId('cxFormMsg'); if (m) { m.textContent = tr('cx.v.missing', 'Still missing') + ': ' + list.join(', '); m.hidden = false; }
            if (badIds[0]) { touchedF[badIds[0]] = true; paintField(badIds[0]); var bi = byId(badIds[0]); if (bi) bi.focus(); }
        }, true);
        // resetCharData (script.js) clears the form programmatically: forget what was touched
        var origReset = window.resetCharData;
        if (typeof origReset === 'function') {
            window.resetCharData = function () { var out = origReset.apply(this, arguments); touchedF = {}; touchedDate = false; dt = null; applyAge(); tick(); return out; };
        }
        applyAge(); refreshSex(); tick();
    }

    /* ---------------- step 2: your look ---------------- */
    /* Step 2 = ONE advanced screen made of TABS under each other; every tab opens its own dedicated page inside the same panel.
       Pages reuse the existing rows / region sub-items (same handlers, callbacks, payloads); only visibility changes. */
    var PAGE_OF_ROW = { item_app_head: ['facial'], item_app_height: ['body'], item_app_body: ['body'], item_app_waist: ['body'], item_app_legs: ['body'], item_app_upper: ['body'],
        item_app_skin_tone: ['colours'], item_app_eye_colour: ['colours', 'eyesandbrows'] };
    var EXTRA_TABS = [['body', 'cx.page.body', 'Body'], ['colours', 'cx.page.colours', 'Colours']];
    var curPage = '';
    var PAGE_TITLE = {};
    function tagRows() {
        doc.querySelectorAll('#GlobalSettingsContainer .GlobalSettingsElem').forEach(function (row) {
            var st = row.querySelector('.styleElem'); var id = st && st.id;
            var pages = PAGE_OF_ROW[id] || ['body'];
            row.setAttribute('data-pages', pages.join(' '));
            ['head', 'height', 'body', 'skin_tone', 'eye_colour'].forEach(function (n) { row.classList.toggle('cx-r-' + n, id === 'item_app_' + n); });
        });
        applyPage();
    }
    function pageLabel(key) {
        var h = doc.querySelector('#cxRegions .cx-region[data-region="' + key + '"] .cx-region-label');
        return h ? h.textContent : (PAGE_TITLE[key] ? tr(PAGE_TITLE[key][0], PAGE_TITLE[key][1]) : key);
    }
    function applyPage() {
        var menu = byId('GlobalCharacterMenu'); if (!menu) return;
        menu.setAttribute('data-page', curPage);
        doc.querySelectorAll('#GlobalCharacterMenu [data-pages]').forEach(function (n) { n.classList.toggle('cx-pg-on', !!curPage && (' ' + n.getAttribute('data-pages') + ' ').indexOf(' ' + curPage + ' ') >= 0); });
        doc.querySelectorAll('#cxRegions .cx-region').forEach(function (r) { r.classList.toggle('cx-pg-cur', r.getAttribute('data-region') === curPage); });
        var head = byId('cxPageHead');
        if (head) { head.hidden = !curPage; var t = head.querySelector('.cx-page-crumb'); if (t) t.textContent = tr('cx.page.root', 'Look') + '  \u203A  ' + pageLabel(curPage); }
    }
    function openPage(key) {
        curPage = key; applyPage();
        var focus = { head: 'head', eyesandbrows: 'face', facial: 'face', mouth: 'face', upperbody: 'torso', lowerbody: 'legs', clothes: 'fullbody', body: 'fullbody', colours: 'face' };
        cam(focus[key] || 'fullbody');
        var box = doc.querySelector('#GlobalCharacterMenu .CharactersMenuElem'); if (box) box.scrollTop = 0;
        var first = doc.querySelector('#GlobalCharacterMenu .cx-page-back'); if (first) first.focus();
    }
    function closePage() {
        var was = curPage; curPage = ''; applyPage(); cam('fullbody');
        var t = was && doc.querySelector('#cxRegions .cx-region[data-region="' + was + '"] .cx-region-head'); if (t) t.focus();
    }
    function ensureTabs() {
        var host = byId('cxRegions'); if (!host) return;
        host.hidden = false;
        EXTRA_TABS.forEach(function (d) {
            PAGE_TITLE[d[0]] = [d[1], d[2]];
            if (host.querySelector('.cx-region[data-region="' + d[0] + '"]')) return;
            var row = el('div', 'cx-region cx-region-extra'); row.setAttribute('data-region', d[0]);
            var hb = el('button', 'cx-region-head'); hb.type = 'button';
            var ic = doc.createElement('img'); ic.className = 'cx-region-icon'; ic.alt = ''; ic.src = d[0] === 'body' ? './img/categories/upper_male.png' : './img/icons/variation_icon.png';
            var lb = keyed(el('span', 'cx-region-label', tr(d[1], d[2])), d[1], d[2]);
            hb.appendChild(ic); hb.appendChild(lb); hb.appendChild(el('span', 'cx-region-chev'));
            row.appendChild(hb); host.appendChild(row);
        });
    }
    function buildStep2() {
        var menu = byId('GlobalCharacterMenu'), box = menu && menu.querySelector('.CharactersMenuElem'), cont = byId('GlobalSettingsContainer');
        if (!box || !cont || built2) return;
        built2 = true;
        menu.classList.add('cx-simple', 'cx-adv', 'cx-pages');
        var bar = el('div', 'cx-simple-bar'); bar.id = 'cxSimpleBar';
        var head = el('div', 'cx-page-head'); head.id = 'cxPageHead'; head.hidden = true;
        var back = el('button', 'cx-page-back'); back.type = 'button'; back.setAttribute('aria-label', tr('ui.back', 'Back')); back.title = tr('ui.back', 'Back');
        back.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M15 5l-7 7 7 7"/></svg>';
        back.addEventListener('click', function (e) { e.preventDefault(); closePage(); });
        head.appendChild(back); head.appendChild(el('span', 'cx-page-crumb'));
        box.insertBefore(head, box.firstChild); box.insertBefore(bar, box.firstChild);
        new MutationObserver(tagRows).observe(cont, { childList: true });
        new MutationObserver(function () { ensureTabs(); applyPage(); }).observe(byId('cxRegions'), { childList: true });
        // region tab = open its page (instead of expanding sub-rows); the sub-items live on the page
        byId('cxRegions').addEventListener('click', function (e) {
            var h = e.target.closest && e.target.closest('.cx-region-head'); if (!h) return;
            var row = h.parentNode; if (!row.classList.contains('cx-region') || row.classList.contains('cx-pg-cur')) return;
            e.preventDefault(); e.stopImmediatePropagation(); openPage(row.getAttribute('data-region'));
        }, true);
        var cont2 = byId('GlobalSettingsContainer');
        cont2.addEventListener('focusin', camForRow); cont2.addEventListener('click', camForRow);
        var rs = byId('ResetAppearanceEditor');
        if (rs) rs.addEventListener('click', function (e) { /* keeps the original confirm dialog */ }, true);
        ensureTabs(); tagRows(); buildClothesButton();
    }
    function camForRow(e) {
        var r = e.target.closest && e.target.closest('.GlobalSettingsElem'); if (!r) return;
        cam(r.classList.contains('cx-r-height') || r.classList.contains('cx-r-body') ? 'fullbody' : 'face');
    }
    // Esc: close the open page first (before the generic Back handler), arrows move between tabs
    doc.addEventListener('keydown', function (e) {
        if (e.key !== 'Escape' || !curPage || !shown('GlobalCharacterMenu')) return;
        var dlg = byId('DeletionConfirmation'); if (dlg && !dlg.classList.contains('hidden')) return;
        e.preventDefault(); e.stopImmediatePropagation(); closePage();
    }, true);
    function refreshLookRows() { /* legacy no-op (rows are now pages) */ }
    function setAdvanced() { /* legacy no-op: Step 2 is always the full screen */ }

    /* ---------------- wiring ---------------- */
    var lastStep = '';
    // The reset / cancel confirmation (and its dim) belongs to one creator step: drop it when the step changes,
    // when the creator menus are hidden, or when Lua closes the creator. The selector's delete dialog is left alone.
    function closeCreatorDialog() {
        var dlg = byId('DeletionConfirmation');
        if (!dlg || dlg.classList.contains('hidden')) return;
        if (!dlg.querySelector('#cancelResetChanges, #cancelStopCreation')) return;
        dlg.classList.add('hidden'); dlg.innerHTML = '';
    }
    function tickState() {
        var step = shown('CharactersMenu') ? '1' : shown('GlobalCharacterMenu') ? '2' : '';
        if (step !== lastStep || !step) closeCreatorDialog();
        if (step === '1') buildStep1();
        if (step === '2') { buildStep2(); tagRows(); }
        if (step !== lastStep) {
            lastStep = step;
            if (step === '1') { if (byId('cxDate') && !(typeof birthDateState !== 'undefined' && birthDateState.year)) applyAge(); refreshSex(); tick(); cam('fullbody'); }
            if (step === '2') { curPage = ''; applyPage(); cam('fullbody'); applyLook(); }
            if (step === '1') resetClothes();
            relabel();
        }
        renderDate(); updateSwatchCaps(); if (step === '1') paintNext();
    }
    function start() {
        new MutationObserver(tickState).observe(doc.body, { attributes: true, attributeFilter: ['class'], subtree: true });
        tickState();
    }
    if (doc.readyState === 'loading') doc.addEventListener('DOMContentLoaded', start); else start();
    window.addEventListener('message', function (ev) {
        setTimeout(tickState, 60);
        if (ev && ev.data && /^(hideEditAppearanceMenu|hideGlobalCharacterMenu|hideCharGlobalMenu|hideBodyPartsMenu|openSpawnMenu|openSelectCharMenu|showCharGlobalMenu|openEditAppearanceMenu|showPedsList)$/.test(ev.data.type)) setTimeout(function () { if (!shown('CharactersMenu') && !shown('GlobalCharacterMenu')) closeCreatorDialog(); }, 0);
        // Lua pushes the sex (changeuserSex): script.js has already stored it, so repaint the buttons and the look rows.
        if (ev && ev.data && ev.data.type === 'changeuserSex') { setTimeout(function () { refreshSex(); try { applyLook(); } catch (e) {} }, 0); setTimeout(refreshSex, 80); }
    });

    /* ---------------- close buttons (same square brush button in the top corner of every panel / dialog) ---------------- */
    var CLOSES = [['#CharactersMenu .CharactersMenuContent', '#CancelCharCreation'],
        ['#GlobalCharacterMenu .CharactersMenuContent', '#CancelAppearanceEditor'],
        ['#EditorMenuContent', '#CancelCharEditor'],
        ['#PedSelectionMenuContent', '#CancelPedSelection'],
        ['#OutfitMenuContent', '#CancelOutfit'],
        ['#cxConfirm', '#cxConfirm .cx-btn:not(.primary)'],
        ['#DeletionConfirmationContent', '#cancelStopCreation, #cancelResetChanges'],
        ['#LanguageMenuContent', '#CloseLanguageMenu']];
    function addCloseButtons() {
        CLOSES.forEach(function (c) {
            var host = doc.querySelector(c[0]);
            if (!host || host.querySelector('.cx-close')) return;
            var b = el('button', 'cx-close'); b.type = 'button';
            b.setAttribute('aria-label', tr('ui.close', 'Close')); b.title = tr('ui.close', 'Close');
            b.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18"/></svg>';
            b.addEventListener('click', function (e) { e.preventDefault(); var t = doc.querySelector(c[1]); if (t) t.click(); });
            // the title row: h1 + close button in one flex row inside the header plate
            var h1 = host.querySelector('h1');
            if (h1 && !h1.parentNode.classList.contains('cx-headrow')) {
                var row = el('div', 'cx-headrow');
                h1.parentNode.insertBefore(row, h1); row.appendChild(h1);
            }
            var row2 = h1 && h1.parentNode.classList.contains('cx-headrow') ? h1.parentNode : null;
            if (row2) row2.appendChild(b); else host.appendChild(b);
        });
    }

    function startCityObserver() {
        new MutationObserver(function () { addCloseButtons(); }).observe(doc.body, { attributes: true, attributeFilter: ['class'], subtree: true, childList: true });
    }
    if (doc.readyState === 'loading') doc.addEventListener('DOMContentLoaded', startCityObserver); else startCityObserver();


    /* ---------------- look info from Lua (creatorLookInfo) + hair / beard pickers ---------------- */
    var look = null;
    function updateSwatchCaps() {
        doc.querySelectorAll('#GlobalSettingsContainer .GlobalSettingsElem.cx-r-skin_tone, #GlobalSettingsContainer .GlobalSettingsElem.cx-r-eye_colour').forEach(function (row) {
            var st = row.querySelector('.styleElem'), r = row.querySelector('input[type="range"]'); if (!st || !r) return;
            var cap = st.querySelector(':scope > .cx-swcap');
            if (!cap) { cap = el('span', 'cx-swcap'); cap.setAttribute('aria-hidden', 'true'); st.appendChild(cap); }
            var lo = num(r.min, 1), hi = num(r.max, 1), v = Math.max(lo, Math.min(hi, num(r.value, lo)));
            var t = isoT((v - lo + 1) + ' / ' + (hi - lo + 1));
            if (cap.textContent !== t) cap.textContent = t;
        });
    }
    ['input', 'change', 'click'].forEach(function (n) { doc.addEventListener(n, function () { setTimeout(updateSwatchCaps, 30); }, true); });
    function pickVal(o) { if (o && typeof o === 'object') return num(o.index !== undefined ? o.index : o.value, null); return num(o, null); }
    function setRowSilently(id, value) {
        var r = byId('rangeGlobalApp_' + id); if (!r || value === null) return;
        var v = Math.max(num(r.min, 0), Math.min(num(r.max, 100), value));
        r.value = String(v);
        var chip = byId('sliderValue_app_' + id);
        if (chip) {
            if (id === 'height' || id === 'body') chip.textContent = typeof formatBodyOrStyleValue === 'function' ? formatBodyOrStyleValue(id, v) : String(v);
            else if (id === 'head') chip.textContent = tr('character_style', 'Style') + ' ' + v + ' / ' + r.max;
            else if (id === 'skin_tone') chip.textContent = tr('character_tone', 'Tone') + ' ' + v + ' / ' + r.max;
            else if (id === 'eye_colour') chip.textContent = tr('character_colour', 'Colour') + ' ' + v + ' / ' + r.max;
        }
        var map = { skin_tone: 'SkinToneGlobal_', eye_colour: 'EyeColourGlobal_' };
        if (map[id]) doc.querySelectorAll('[id^="' + map[id] + '"]').forEach(function (n) { n.classList.toggle('selected', n.id === map[id] + v); });
    }
    var HAIR = { hair: { post: 'creatorSetHair', title: ['cx.simple.hair', 'Hair'], id: 'cxRowHair2' }, beard: { post: 'creatorSetBeard', title: ['cx.simple.beard', 'Beard'], id: 'cxRowBeard' }, mustache: { post: 'creatorSetMustache', title: ['cx.simple.mustache', 'Mustache'], id: 'cxRowMustache' } };
    var hairTint = 0;
    function lookCaption(kind) {
        var o = look && look[kind]; if (!o) return '';
        var i = pickVal(o) || 0, c = num(o.count, 0);
        return i <= 0 ? tr('cx.pick.none', 'None') : tr('character_style', 'Style') + ' ' + i + ' / ' + c;
    }
    function buildPicker(kind) {
        var h = HAIR[kind], wrap = el('div', 'GlobalSettingsElem cx-hairwrap'); wrap.id = h.id; wrap.setAttribute('data-cx-section', 'colour'); wrap.setAttribute('data-pages', 'head'); wrap.hidden = true;
        var r = mkRow('cxlook_' + kind, h.title[0], h.title[1]), st = r.st, chip = r.chip, rng = r.rng, left = r.left, right = r.right;
        chip.id = 'cxChip_' + kind; rng.id = 'rangeCxLook_' + kind; wrap.appendChild(st);
        var apply = function () {
            var v = num(rng.value, 0);
            creatorPost(h.post, { index: v }, function (res) {
                if (res && typeof res === 'object' && res.ok === true && !res.deferred && num(res.index, null) !== null && num(res.index, null) !== v) {
                    rng.value = String(res.index); look[kind].index = num(res.index, 0); chip.textContent = lookCaption(kind); if (window.JrsPick) window.JrsPick.scan();
                }
            });
        };
        var timer = null;
        rng.addEventListener('input', function () { look[kind].index = num(rng.value, 0); chip.textContent = lookCaption(kind); clearTimeout(timer); timer = setTimeout(apply, 60); });
        var step = function (d) { var v = Math.max(num(rng.min, 0), Math.min(num(rng.max, 0), num(rng.value, 0) + d)); if (v === num(rng.value, 0)) return; rng.value = String(v); rng.dispatchEvent(new Event('input', { bubbles: true })); };
        left.addEventListener('click', function (e) { e.preventDefault(); step(-1); });
        right.addEventListener('click', function (e) { e.preventDefault(); step(1); });
        if (kind === 'hair') {
            var hd = el('div', 'cx-swhead');
            hd.appendChild(keyed(el('span', 'cx-swlabel', tr('cx.simple.hair_colour', 'Hair colour')), 'cx.simple.hair_colour', 'Hair colour'));
            var cp = el('span', 'cx-swcap'); cp.id = 'cxHairTintCap'; hd.appendChild(cp);
            wrap.appendChild(hd);
        }
        var sw = el('div', 'coloursDiv'); sw.id = 'cxSw_' + kind;
        wrap.appendChild(sw);
        return wrap;
    }
    function buildSwatches(kind) {
        var sw = byId('cxSw_' + kind); if (!sw || sw.childNodes.length) return;
        (window.RDO_HAIR_COLORS || []).forEach(function (c) {
            var a = el('a'); a.href = '#'; a.setAttribute('role', 'button'); a.setAttribute('aria-label', lang() === 'ar' && c.name_ar ? c.name_ar : c.name);
            var sp = el('span', 'Colour'); sp.style.display = 'block'; sp.style.background = String(c.hex).replace(/[^#0-9a-fA-F]/g, '').slice(0, 7); sp.setAttribute('data-tint', String(c.tint0));
            a.appendChild(sp);
            a.addEventListener('click', function (e) { e.preventDefault(); chooseTint(num(c.tint0, 0)); });
            sw.appendChild(a);
        });
        markTint();
    }
    function markTint() {
        var list = window.RDO_HAIR_COLORS || [], at = -1;
        doc.querySelectorAll('.cx-hairwrap .Colour').forEach(function (n) { var on = num(n.getAttribute('data-tint'), -1) === hairTint; n.classList.toggle('selected', on); });
        list.forEach(function (c, i) { if (num(c.tint0, -1) === hairTint) at = i; });
        var cap = byId('cxHairTintCap'); if (cap) { var t = at < 0 ? '' : isoT((at + 1) + ' / ' + list.length); if (cap.textContent !== t) cap.textContent = t; }
    }
    function chooseTint(t) { hairTint = t; markTint(); creatorPost('creatorSetHairTint', { tint: t }); }
    function pickTint(o) { return o && o.tint !== undefined ? num(o.tint, null) : null; }
    function ensureLookRows() {
        var host = doc.querySelector('#GlobalCharacterMenu .CharactersMenuElem'); if (!host) return;
        ['hair', 'beard', 'mustache'].forEach(function (k) { if (!byId(HAIR[k].id)) { host.appendChild(buildPicker(k)); if (k === 'hair') buildSwatches(k); else { var sw = byId('cxSw_' + k); if (sw) sw.remove(); } } });
    }
    function applyLook() {
        if (!look) return;
        var menu = byId('GlobalCharacterMenu'); if (menu) menu.classList.add('cx-has-look');
        ensureLookRows();
        var male = look.gender ? look.gender !== 'Female' : currentSex() !== 'Female';
        ['hair', 'beard', 'mustache'].forEach(function (k) {
            var wrap = byId(HAIR[k].id), o = look[k]; if (!wrap) return;
            var show = !!o && num(o.count, 0) > 0 && (k === 'hair' || male);
            wrap.hidden = !show; if (!show) return;
            var r = byId('rangeCxLook_' + k); r.max = String(num(o.count, 0)); r.value = String(Math.max(0, Math.min(num(o.count, 0), pickVal(o) || 0)));
            byId('cxChip_' + k).textContent = lookCaption(k);
            if (k === 'hair' && pickTint(o) !== null) hairTint = pickTint(o);
        });
        markTint();
        if (look.head) setRowSilently('head', pickVal(look.head));
        setRowSilently('skin_tone', pickVal(look.skin)); setRowSilently('eye_colour', pickVal(look.eyes));
        setRowSilently('body', pickVal(look.body !== undefined ? look.body : look.build));
        if (look.height && typeof look.height === 'object') {
            var hv = num(look.height.value, null), hl = num(look.height.min, 0), hh = num(look.height.max, 1);
            if (hv !== null && hh > hl) setRowSilently('height', Math.round((hv - hl) / (hh - hl) * 100));
        }
        if (window.JrsPick) window.JrsPick.scan();
    }
    var lastUser = 0;
    ['pointerdown', 'keydown', 'input'].forEach(function (n) { doc.addEventListener(n, function (e) { if (e.isTrusted) lastUser = Date.now(); }, true); });
    window.addEventListener('message', function (ev) {
        var d = ev.data || {};
        if (d && d.type === 'creatorLookInfo') {
            look = d; var stamp = Date.now(); applyLook();
            setTimeout(function () { if (look === d && lastUser < stamp) applyLook(); }, 300);   // rows built a moment later: apply again unless the player already touched something
        }
    });
    /* ---------------- step tabs: visited steps go back (data stays: the Lua/UI state is kept by the Back buttons) ---------------- */
    function curStep() { return shown('cxConfirm') ? 3 : shown('GlobalCharacterMenu') ? 2 : shown('CharactersMenu') ? 1 : 0; }
    function goStep(n) {
        var c = curStep();
        if (n >= c || n < 1) return;
        if (c === 3) { var b = doc.querySelector('#cxConfirm .cx-btn:not(.primary)'); if (b) b.click(); c = 2; }
        if (n === 1) setTimeout(function () { var bb = byId('CancelAppearanceEditor'); if (bb) bb.click(); }, c === 2 && curStep() === 2 ? 60 : 0);
    }
    function markTabs() {
        doc.querySelectorAll('.cx-steps').forEach(function (list) {
            list.setAttribute('role', 'tablist');
            [].forEach.call(list.querySelectorAll('li:not(.cx-adv-li)'), function (li) {
                var done = li.classList.contains('done'), on = li.classList.contains('active');
                li.setAttribute('role', 'tab');
                var sel = on ? 'true' : 'false', dis = (done || on) ? 'false' : 'true', ti = (done || on) ? 0 : -1;
                if (li.getAttribute('aria-selected') !== sel) li.setAttribute('aria-selected', sel);
                if (li.getAttribute('aria-disabled') !== dis) li.setAttribute('aria-disabled', dis);
                if (li.tabIndex !== ti) li.tabIndex = ti;
            });
        });
    }
    doc.addEventListener('click', function (e) {
        var li = e.target.closest && e.target.closest('.cx-steps li.done'); if (!li) return;
        var idx = [].indexOf.call(li.parentNode.querySelectorAll('li:not(.cx-adv-li)'), li) + 1;
        goStep(idx);
    });
    new MutationObserver(markTabs).observe(doc.documentElement, { attributes: true, attributeFilter: ['class'], subtree: true });

    /* ---------------- take clothes off / put on (Lua callback creatorToggleClothes {show}) ---------------- */
    var clothesHidden = false, clothesBusy = false;
    function paintClothes() {
        doc.querySelectorAll('.cx-clothes').forEach(function (b) {
            var k = clothesHidden ? 'cx.clothes.on' : 'cx.clothes.off', f = clothesHidden ? 'Put on clothes' : 'Take off clothes';
            b.setAttribute('aria-pressed', clothesHidden ? 'true' : 'false');
            var sp = b.querySelector('span'); sp.textContent = tr(k, f); sp.setAttribute('data-sk', k); sp.setAttribute('data-sf', f);
        });
    }
    function toggleClothes() {
        if (clothesBusy) return; clothesBusy = true;
        var want = clothesHidden;            // hidden now -> show = true
        var done = function (res) {
            clothesBusy = false;
            if (res && typeof res === 'object' && typeof res.hidden === 'boolean') clothesHidden = res.hidden; else clothesHidden = !want ? true : false;
            paintClothes();
        };
        try { creatorPost('creatorToggleClothes', { show: want }, done).fail(function () { clothesBusy = false; }); } catch (e) { clothesBusy = false; }
    }
    /* ---------------- change sex while editing in game (Lua callback sexStatusChanged {currentSex}) ----------------
       Editing an existing character offers the same choice as creating one. The ped is rebuilt, so the button asks for a
       second click before it posts, and it only exists while the in-game editor is open. */
    var editMode = false, sexNow = null, sexArmed = 0, sexTimer = null, sexBusy = false;
    function sexOther() { return (sexNow === 'Female') ? 'Male' : 'Female'; }
    function paintSex() {
        doc.querySelectorAll('.cx-sex').forEach(function (b) {
            b.hidden = !editMode;
            var sp = b.querySelector('span'); if (!sp) return;
            var k, f;
            if (sexArmed) { k = 'cx.sex.confirm'; f = 'Click again to confirm'; }
            else if (sexOther() === 'Female') { k = 'cx.sex.toFemale'; f = 'Change to female'; }
            else { k = 'cx.sex.toMale'; f = 'Change to male'; }
            sp.textContent = tr(k, f); sp.setAttribute('data-sk', k); sp.setAttribute('data-sf', f);
            b.setAttribute('aria-pressed', sexArmed ? 'true' : 'false');
        });
    }
    function disarmSex() { sexArmed = 0; if (sexTimer) { clearTimeout(sexTimer); sexTimer = null; } paintSex(); }
    function clickSex() {
        if (sexBusy || !editMode) return;
        if (!sexArmed) {
            sexArmed = 1; paintSex();
            sexTimer = setTimeout(function () { sexTimer = null; disarmSex(); }, 5000);
            return;
        }
        disarmSex();
        sexBusy = true;
        var want = sexOther();
        try {
            creatorPost('sexStatusChanged', { currentSex: want }, function () { sexBusy = false; })
                .fail(function () { sexBusy = false; });
        } catch (e) { sexBusy = false; }
    }
    function buildSexButton() {
        var bar = byId('cxSimpleBar');
        if (!bar || bar.querySelector('.cx-sex')) return;
        var b = el('button', 'cx-sex'); b.type = 'button'; b.id = 'cxSex';
        b.setAttribute('title', tr('cx.sex.hint', 'Rebuild this character as male or female'));
        b.setAttribute('aria-pressed', 'false');
        b.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M15 3h6v6h-2V6.4l-3.3 3.3a5.5 5.5 0 1 1-1.4-1.4L17.6 5H15V3zM9.5 11a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7z"/></svg><span></span>';
        b.addEventListener('click', clickSex);
        bar.appendChild(b); paintSex();
    }
    function resetSex() { editMode = false; sexBusy = false; disarmSex(); }

    function resetClothes() { clothesHidden = false; paintClothes(); }
    function buildClothesButton() {
        var bar = byId('cxSimpleBar');
        if (!bar || bar.querySelector('.cx-clothes')) return;
        var b = el('button', 'cx-clothes'); b.type = 'button'; b.setAttribute('title', tr('cx.clothes.hint', 'Preview your character without clothes')); b.setAttribute('aria-pressed', 'false'); b.id = 'cxClothes';
        b.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9 4l-5 3 2 4 2-1v10h8V10l2 1 2-4-5-3a3 3 0 0 1-6 0z"/></svg><span></span>';
        b.addEventListener('click', toggleClothes);
        bar.appendChild(b); paintClothes();
        buildSexButton();
    }
    window.addEventListener('message', function (ev) {
        var d = ev.data || {};
        if (d.type === 'creatorClothesState' && typeof d.hidden === 'boolean') { clothesHidden = d.hidden; clothesBusy = false; paintClothes(); }
        if (d.type === 'showCharGlobalMenu' || d.type === 'hideEditAppearanceMenu' || d.type === 'hideGlobalCharacterMenu') { resetClothes(); resetSex(); }
        if (d.type === 'showSecondChanceMenu') { editMode = true; buildSexButton(); paintSex(); }
        if (d.type === 'changeuserSex' && d.userSex) { sexNow = d.userSex; sexBusy = false; disarmSex(); }
        if (d.type === 'creatorLookInfo' && d.gender) { sexNow = (String(d.gender).toLowerCase() === 'female') ? 'Female' : 'Male'; paintSex(); }
    });
    function setBirthDateField(field, value) {
        touchedDate = true;
        if (!dt) applyAge();
        if (field === 'd') dt.d = num(value, dt.d);
        else if (field === 'm') dt.m = num(value, dt.m);
        else if (field === 'y') dt.y = num(value, dt.y);
        applyAge(); tick();
    }
    window.CreatorSimple = { mkRow: mkRow, applyLook: applyLook, openPage: openPage, closePage: closePage, page: function () { return curPage; }, setAge: setAge, stepDate: stepDate, setBirthDateField: setBirthDateField, date: function () { return dt && { d: dt.d, m: dt.m, y: dt.y }; }, setAdvanced: setAdvanced, age: function () { return age; }, worldChanged: function () { if (!touchedDate) { dt = null; applyAge(); } } };
}());
