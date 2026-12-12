/*
 * jrs_character - ink scroll indicator (own code, no libraries).
 *
 * The native scrollbars are hidden everywhere (scrollbar-width:none). Panels that can still scroll get a
 * slim indicator on their PHYSICAL right edge (also in RTL): a 3px ink track and a rounded #4a4a4a thumb with a
 * small notch (hover #c4c0b8). Thumb height is proportional, the bar fades 1.2 s after scrolling stops and shows on
 * hover / scroll. The thumb drags, a click on the track jumps. Wheel, touch and keyboard scrolling stay native.
 *
 * Applied to every element with [data-ink-scroll] and to the known panel lists below.
 * Public: window.JrsInkScroll.attach(el), .scan(), .update().
 */
(function () {
    'use strict';
    var doc = document;
    var SELECTORS = [
        '[data-ink-scroll]',
        '#CharactersMenu .CharactersMenuElem', '#GlobalCharacterMenu .CharactersMenuElem',
        '#EditorMenuElemList', '#PedListContainer', '#StyleProperties', '#OutfitMenuList',
        '#JrsSel .jsel-body', '#SpawnMenu .sf-list', '#cxConfirm'
    ].join(',');
    var HIDE_MS = 1200;
    var items = [];              // { el, bar, thumb, timer, ro }
    var rafId = 0, scanTimer = 0;

    function find(el) { for (var i = 0; i < items.length; i++) if (items[i].el === el) return items[i]; return null; }

    function make(el) {
        var parent = el.parentNode; if (!parent || parent.nodeType !== 1) return null;
        if (getComputedStyle(parent).position === 'static') parent.style.position = 'relative';
        var bar = doc.createElement('div'); bar.className = 'ink-sb'; bar.setAttribute('aria-hidden', 'true');
        var thumb = doc.createElement('i'); thumb.className = 'ink-sb-thumb'; bar.appendChild(thumb);
        parent.appendChild(bar);
        var it = { el: el, bar: bar, thumb: thumb, timer: 0, ro: null, drag: null };
        function reveal() { bar.classList.add('is-on'); clearTimeout(it.timer); if (!it.hover && !it.drag) it.timer = setTimeout(function () { bar.classList.remove('is-on'); }, HIDE_MS); }
        it.reveal = reveal;
        el.addEventListener('scroll', function () { schedule(); reveal(); }, { passive: true });
        el.addEventListener('mouseenter', function () { it.hover = true; if (bar.style.display !== 'none') bar.classList.add('is-on'); clearTimeout(it.timer); });
        el.addEventListener('mouseleave', function () { it.hover = false; reveal(); });
        bar.addEventListener('mouseenter', function () { it.hover = true; bar.classList.add('is-on'); clearTimeout(it.timer); });
        bar.addEventListener('mouseleave', function () { it.hover = false; reveal(); });
        thumb.addEventListener('pointerdown', function (ev) {
            if (ev.button !== 0) return;
            var track = bar.getBoundingClientRect(), th = thumb.getBoundingClientRect();
            it.drag = { y: ev.clientY, top: el.scrollTop, room: Math.max(1, track.height - th.height), range: el.scrollHeight - el.clientHeight };
            thumb.classList.add('is-drag'); try { thumb.setPointerCapture(ev.pointerId); } catch (_) { /* ignore */ }
            ev.preventDefault(); ev.stopPropagation();
        });
        thumb.addEventListener('pointermove', function (ev) {
            if (!it.drag) return;
            el.scrollTop = it.drag.top + (ev.clientY - it.drag.y) / it.drag.room * it.drag.range;
        });
        var end = function () { it.drag = null; thumb.classList.remove('is-drag'); reveal(); };
        thumb.addEventListener('pointerup', end); thumb.addEventListener('pointercancel', end);
        bar.addEventListener('pointerdown', function (ev) {
            if (ev.target === thumb || ev.button !== 0) return;
            var track = bar.getBoundingClientRect(), th = thumb.getBoundingClientRect();
            var f = (ev.clientY - track.top - th.height / 2) / Math.max(1, track.height - th.height);
            el.scrollTop = Math.max(0, Math.min(1, f)) * (el.scrollHeight - el.clientHeight);
            ev.preventDefault();
        });
        if (typeof ResizeObserver === 'function') { it.ro = new ResizeObserver(schedule); it.ro.observe(el); }
        if (typeof MutationObserver === 'function') new MutationObserver(schedule).observe(el, { childList: true, subtree: true });
        items.push(it);
        return it;
    }

    function layout(it) {
        var el = it.el, bar = it.bar;
        if (!el.isConnected) { bar.remove(); return false; }
        var ch = el.clientHeight, sh = el.scrollHeight;
        if (!el.offsetParent || ch < 20 || sh <= ch + 1) { bar.style.display = 'none'; bar.classList.remove('is-on'); return true; }
        bar.style.display = '';
        if (bar.parentNode !== el.parentNode) el.parentNode.appendChild(bar);
        var th = Math.max(28, Math.round(ch * ch / sh)), room = Math.max(0, ch - th);
        var top = sh - ch > 0 ? el.scrollTop / (sh - ch) * room : 0;
        bar.style.top = el.offsetTop + 'px'; bar.style.height = ch + 'px';
        bar.style.left = (el.offsetLeft + el.offsetWidth - 10) + 'px';        // physical right edge, LTR and RTL alike
        it.thumb.style.height = th + 'px';
        it.thumb.style.transform = 'translateY(' + top.toFixed(1) + 'px)';
        return true;
    }

    function update() { rafId = 0; items = items.filter(layout); }
    function schedule() { if (!rafId) rafId = requestAnimationFrame(update); }
    function attach(el) { if (!el || find(el)) return; make(el); schedule(); }
    function scan() { try { doc.querySelectorAll(SELECTORS).forEach(attach); } catch (_) { /* ignore */ } schedule(); }
    function soon() { if (!scanTimer) scanTimer = setTimeout(function () { scanTimer = 0; scan(); }, 120); }

    function start() {
        scan();
        if (typeof MutationObserver === 'function') new MutationObserver(soon).observe(doc.body || doc.documentElement, { childList: true, subtree: true, attributes: true, attributeFilter: ['class', 'hidden'] });
        window.addEventListener('resize', schedule, { passive: true });
    }
    if (doc.body) start(); else doc.addEventListener('DOMContentLoaded', start);

    window.JrsInkScroll = { attach: attach, scan: scan, update: schedule };
}());
