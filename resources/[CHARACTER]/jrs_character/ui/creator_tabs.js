/*
 * jrs_character - 11-04 Look screen as a tab rail (same layout as jrs_barber / jrs_clothing).
 * Only presentation: it reuses the existing region tabs and pages of creator_simple.js
 * (clicks go through the same handlers, nothing new is posted to Lua).
 *  - the region tabs stay visible as a grid rail on top, one tab is always open
 *  - the "take off clothes" bar moves to the bottom, right above Back / Reset / Next
 */
(function () {
    'use strict';
    var doc = document, queued = false;
    function byId(id) { return doc.getElementById(id); }
    function menu() { return byId('GlobalCharacterMenu'); }
    function isShown() { var m = menu(); return !!m && !m.classList.contains('hidden') && m.classList.contains('cx-pages'); }

    function moveClothesBar(m) {
        var bar = byId('cxSimpleBar'), inter = m.querySelector('.CharactersMenuInteraction');
        if (!bar || !inter) return;
        var row = byId('AppearanceActionRow');
        if (bar.parentNode === inter && bar.nextSibling === row) return;
        inter.insertBefore(bar, row || inter.firstChild);
    }
    function firstHead(m) {
        return m.querySelector('#cxRegions .cx-region[data-region="body"] > .cx-region-head')
            || m.querySelector('#cxRegions .cx-region > .cx-region-head');
    }
    // 11-04 fixed order, matching picture and clear name for every tab (was: random order, face = full body picture,
    // body = same jacket as chest, mouth = scissors)
    var TAB = {
        body:         { o: 1, icon: './img/categories/skin.png',       key: 'cx.page.body',       en: 'Body & height' },
        head:         { o: 2, icon: './img/categories/lifestyle.png', z: 2.2, key: 'cx.tab.head',        en: 'Head & hair' },
        facial:       { o: 3, icon: './img/categories/admin_male.png', key: 'cx.tab.facial',      en: 'Face features' },
        eyesandbrows: { o: 4, icon: './img/icons/eye.png',             key: 'cx.tab.eyesandbrows', en: 'Eyes & brows' },
        mouth:        { o: 5, icon: './img/categories/makeup.png', z: 1.8, key: 'cx.tab.mouth',       en: 'Mouth & lips' },
        upperbody:    { o: 6, icon: './img/categories/upper_male.png', key: 'cx.tab.upperbody',   en: 'Chest & arms' },
        lowerbody:    { o: 7, icon: './img/categories/lower_male.png', key: 'cx.tab.lowerbody',   en: 'Legs & waist' },
        colours:      { o: 8, icon: './img/icons/variation_icon.png',  key: 'cx.page.colours',    en: 'Skin & colours' },
        clothes:      { o: 9, icon: './img/categories/shirt.png',      key: 'cx.tab.clothes',     en: 'Clothes' }
    };
    function t(key, fb) { try { if (window.JrsI18n && typeof JrsI18n.t === 'function') return JrsI18n.t(key, fb); } catch (e) {} return fb; }
    function fixTab(r) {
        var d = TAB[r.getAttribute('data-region')]; if (!d) return;
        // .cx-region is display:contents, the head button is the real grid cell
        var hd = r.querySelector(':scope > .cx-region-head');
        if (hd && hd.style.getPropertyValue('order') !== String(d.o)) hd.style.setProperty('order', String(d.o), 'important');
        var ic = r.querySelector('.cx-region-icon');
        if (ic && ic.getAttribute('src') !== d.icon) ic.setAttribute('src', d.icon);
        // lifestyle/makeup pictures have wide empty margins: zoom them so they match the others
        var z = d.z ? 'scale(' + d.z + ')' : '';
        if (ic && ic.style.transform !== z) ic.style.transform = z;
        var lb = r.querySelector('.cx-region-label'), txt = t(d.key, d.en);
        if (lb && txt && lb.textContent !== txt) lb.textContent = txt;
    }
    function paintTabs(m) {
        var n = 0;
        m.querySelectorAll('#cxRegions .cx-region').forEach(function (r) {
            var h = r.querySelector(':scope > .cx-region-head'); if (!h) return;
            n++;
            fixTab(r);
            var on = r.classList.contains('cx-pg-cur');
            h.setAttribute('role', 'tab');
            h.setAttribute('aria-selected', on ? 'true' : 'false');
        });
        var host = byId('cxRegions');
        var rtl = false; try { rtl = !!(window.JrsI18n && JrsI18n.isRTL && JrsI18n.isRTL()); } catch (e) {}
        if (host && host.style.direction !== (rtl ? 'rtl' : 'ltr')) host.style.direction = rtl ? 'rtl' : 'ltr';
        if (host) host.style.setProperty('--cx-cols', String(n <= 4 ? Math.max(1, n) : Math.ceil(n / 2) > 5 ? 5 : Math.ceil(n / 2)));
    }
    // barber card head: big icon + name of the open tab, between the rail and the page
    function paintCardHead(m) {
        var host = byId('cxRegions'); if (!host) return;
        var cur = host.querySelector('.cx-region.cx-pg-cur'); if (!cur) return;
        var head = byId('cxCardHead');
        if (!head || head.parentNode !== host) {
            head = doc.createElement('div'); head.id = 'cxCardHead'; head.className = 'cx-card-head'; head.setAttribute('aria-hidden', 'true');
            var im = doc.createElement('img'); im.alt = ''; head.appendChild(im);
            head.appendChild(doc.createElement('h2'));
            host.appendChild(head);
        }
        var ic = cur.querySelector('.cx-region-icon'), lb = cur.querySelector('.cx-region-label');
        var img = head.querySelector('img'), h2 = head.querySelector('h2');
        var src = ic ? ic.getAttribute('src') : '';
        if (img.getAttribute('src') !== src) img.setAttribute('src', src);
        var zt = ic ? ic.style.transform : '';
        if (img.style.transform !== zt) img.style.transform = zt;
        var txt = lb ? lb.textContent : '';
        if (h2.textContent !== txt) h2.textContent = txt;
    }
    function sync() {
        queued = false;
        if (!isShown()) return;
        var m = menu();
        m.classList.add('cx-tabsrail');
        moveClothesBar(m);
        if (!m.getAttribute('data-page')) {
            var h = firstHead(m);
            if (h) h.click();
        }
        paintTabs(m);
        paintCardHead(m);
    }
    function queue() { if (!queued) { queued = true; requestAnimationFrame(sync); } }

    // the open tab is not a toggle: a click on it does nothing (no fold / no expand)
    doc.addEventListener('click', function (e) {
        var h = e.target.closest && e.target.closest('#GlobalCharacterMenu.cx-tabsrail #cxRegions .cx-region-head');
        if (!h) return;
        if (h.parentNode.classList.contains('cx-pg-cur')) { e.preventDefault(); e.stopImmediatePropagation(); }
    }, true);

    function start() {
        new MutationObserver(queue).observe(doc.body, { attributes: true, attributeFilter: ['class', 'data-page'], subtree: true, childList: true });
        window.addEventListener('message', function () { setTimeout(queue, 80); });
        queue();
    }
    if (doc.readyState === 'loading') doc.addEventListener('DOMContentLoaded', start); else start();
})();
