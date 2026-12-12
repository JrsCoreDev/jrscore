/*
 * jrs_clothing - ONE fluid scale for the whole NUI (this resource's own copy).
 *
 * Everything responsive here derives from the values written on <html>
 * (css/responsive.css consumes them):
 *
 *   --ui-scale        unitless factor  (1 = the 1920x1080 design)
 *   --ui-u            the same factor as a length: 1 design px at this size
 *   --ui-fs           root font size of every screen (15 design px * scale, never below 12px)
 *   --ui-vw/--ui-vh   viewport in px (visualViewport when available)
 *   --ui-aspect       vw / vh
 *   --ui-stage-w      width of the centred "stage" the screen chrome lives in
 *   --ui-stage-inset  distance from the screen edge to the stage edge (>= 0)
 *
 * The scale is min(vh / 1080, vw / 1280) * k, clamped to [0.75, 2].
 *   - k : optional user/server multiplier (JrsUi.setUserScale, a `uiScale`
 *         field in an `openOutfitMenu` / `openOutfitListMenu` / `openMyOutfitMenu`
 *         / `setUiScale` message, or localStorage 'jrs_ui_scale'), clamped 0.6-1.6.
 *   - 0.75 floor: below that the 15 px base drops under ~11 px. Panels are
 *         height-capped to the viewport and scroll inside, so a floor never
 *         pushes a control off screen.
 *   - the stage is at most 2:1, so 21:9 / 32:9 screens keep the panels
 *         together around the character instead of at the far screen edges.
 *
 * Also here: tooltips for text that is actually truncated. The NUI paints no
 * backdrop of its own: the live game view stays fully visible.
 */
(function (global) {
    'use strict';

    var DESIGN_H = 1080;
    var DESIGN_W = 1280;
    var MIN_SCALE = 0.75;
    var MAX_SCALE = 2.0;
    var STAGE_ASPECT = 2.0;
    var USER_MIN = 0.6;
    var USER_MAX = 1.6;
    var BASE_FS = 15;

    var userScale = 1;
    var last = null;
    var timer = null;
    var listeners = [];

    try {
        var stored = parseFloat(global.localStorage && global.localStorage.getItem('jrs_ui_scale'));
        if (isFinite(stored) && stored > 0) userScale = stored;
    } catch (_) { /* storage can be blocked in CEF; the default is fine */ }
    userScale = Math.max(USER_MIN, Math.min(USER_MAX, userScale));

    function viewport() {
        var vv = global.visualViewport;
        var doc = document.documentElement;
        var w = Number(vv && vv.width) || global.innerWidth || (doc && doc.clientWidth) || 1920;
        var h = Number(vv && vv.height) || global.innerHeight || (doc && doc.clientHeight) || 1080;
        return { w: Math.max(1, w), h: Math.max(1, h) };
    }

    function measure() {
        var v = viewport();
        var raw = Math.min(v.h / DESIGN_H, v.w / DESIGN_W) * userScale;
        var scale = Math.max(MIN_SCALE, Math.min(MAX_SCALE, raw));
        var stageW = Math.min(v.w, v.h * STAGE_ASPECT);
        return {
            w: v.w,
            h: v.h,
            scale: scale,
            aspect: v.w / v.h,
            stageW: stageW,
            stageInset: 0,   // panels hug the physical left edge (max(14px, 1.4vw))
        };
    }

    function apply() {
        var m = measure();
        var root = document.documentElement;
        if (!root) return m;
        var s = root.style;
        var f4 = m.scale.toFixed(4);
        s.setProperty('--ui-scale', f4);
        s.setProperty('--ui-u', f4 + 'px');
        s.setProperty('--ui-fs', Math.max(12, m.scale * BASE_FS).toFixed(3) + 'px');
        s.setProperty('--ui-vw', m.w + 'px');
        s.setProperty('--ui-vh', m.h + 'px');
        s.setProperty('--ui-aspect', m.aspect.toFixed(4));
        s.setProperty('--ui-stage-w', m.stageW.toFixed(2) + 'px');
        s.setProperty('--ui-stage-inset', m.stageInset.toFixed(2) + 'px');
        last = m;
        return m;
    }

    function emit() {
        for (var i = 0; i < listeners.length; i += 1) {
            try { listeners[i](last); } catch (_) { /* a bad listener must not stop the others */ }
        }
    }

    // Debounced: a drag-resize or a CEF resolution change produces bursts.
    function schedule() {
        apply();                       // keep CSS in step immediately ...
        if (timer) global.clearTimeout(timer);
        timer = global.setTimeout(function () {   // ... and re-measure + notify once settled
            timer = null;
            apply();
            emit();
        }, 120);
    }

    function setUserScale(value, persist) {
        var n = Number(value);
        if (!isFinite(n) || n <= 0) return userScale;
        userScale = Math.max(USER_MIN, Math.min(USER_MAX, n));
        if (persist) {
            try { global.localStorage.setItem('jrs_ui_scale', String(userScale)); } catch (_) { /* ignore */ }
        }
        schedule();
        return userScale;
    }

    apply();

    global.addEventListener('resize', schedule, { passive: true });
    global.addEventListener('load', schedule, { passive: true });
    if (global.visualViewport) global.visualViewport.addEventListener('resize', schedule, { passive: true });

    // CEF may not deliver resize when the game resolution changes under the
    // NUI surface; a cheap size comparison catches that.
    var lastKey = Math.round(global.innerWidth) + 'x' + Math.round(global.innerHeight);
    function sizeChanged() {
        var key = Math.round(global.innerWidth) + 'x' + Math.round(global.innerHeight);
        if (key === lastKey) return false;
        lastKey = key;
        return true;
    }
    if (typeof global.ResizeObserver === 'function') {
        new global.ResizeObserver(function () { if (sizeChanged()) schedule(); }).observe(document.documentElement);
    }
    global.setInterval(function () { if (sizeChanged()) schedule(); }, 1000);

    // Optional scale pushed by the client.
    global.addEventListener('message', function (event) {
        var d = event && event.data;
        if (!d || typeof d !== 'object') return;
        if (d.uiScale !== undefined && (d.type === 'setUiScale' || d.type === 'openOutfitMenu' ||
            d.type === 'openOutfitListMenu' || d.type === 'openMyOutfitMenu')) {
            setUserScale(d.uiScale, false);
        }
    });

    // ---- tooltips for text that is actually cut off -------------------------
    var ELLIPSIS = [
        '.ui-ell', '.brand-sub', '.stage-head h2', '.detail-head h2', '.c-name span.t', '.rail .tab span',
        '.line .l-name', '.wrow .w-name', '.sum-status .lead', '.sum-status .sub', '.o-head .sub'
    ].join(',');
    var ellTimer = null;
    function refreshTitles() {
        ellTimer = null;
        var nodes;
        try { nodes = document.querySelectorAll(ELLIPSIS); } catch (_) { return; }
        for (var i = 0; i < nodes.length; i += 1) {
            var el = nodes[i];
            if (!el.textContent) continue;
            var clipped = el.scrollWidth > el.clientWidth + 1;
            if (clipped) { if (el.title !== el.textContent) el.title = el.textContent; }
            else if (el.title && el.title === el.textContent) el.removeAttribute('title');
        }
    }
    function scheduleTitles() {
        if (ellTimer) return;
        ellTimer = global.setTimeout(refreshTitles, 150);
    }
    function watchTitles() {
        if (typeof global.MutationObserver !== 'function' || !document.body) return;
        new global.MutationObserver(scheduleTitles).observe(document.body, {
            childList: true, subtree: true, characterData: true,
        });
        scheduleTitles();
    }
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', watchTitles);
    else watchTitles();
    listeners.push(scheduleTitles);

    global.JrsUi = {
        apply: apply,
        measure: measure,
        setUserScale: setUserScale,
        get scale() { return last ? last.scale : 1; },
        get state() { return last; },
        onChange: function (fn) { if (typeof fn === 'function') listeners.push(fn); },
        titleIfClipped: function (el) {
            if (!el) return;
            var clipped = el.scrollWidth > el.clientWidth + 1 || el.scrollHeight > el.clientHeight + 1;
            if (clipped) el.title = el.textContent; else el.removeAttribute('title');
        },
    };
})(window);
