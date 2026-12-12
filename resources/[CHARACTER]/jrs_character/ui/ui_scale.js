/*
 * jrs_character - ONE fluid scale for the whole NUI.
 *
 * Everything responsive in this resource derives from the values written here
 * (see css/responsive.css for how they are consumed):
 *
 *   --ui-scale        unitless factor  (1 = the 1920x1080 design)
 *   --ui-u            the same factor as a length: 1 design px at this size.
 *                     Use calc(N * var(--ui-u)) for anything that is NOT inside
 *                     a zoomed legacy panel.
 *   --ui-vw/--ui-vh   viewport in px (visualViewport when available)
 *   --ui-aspect       vw / vh
 *   --ui-stage-w      width of the centred "stage" the screen chrome lives in
 *   --ui-stage-inset  distance from the screen edge to the stage edge (>= 0)
 *   --ui-layout-w/h   viewport expressed in zoomed-panel (layout) px, i.e. /scale
 *
 * The scale is min(vh / 1080, vw / 1280) * k, clamped to [0.75, 2].
 *   - vh / 1080 : the creator panels are tall side columns; height is the
 *                 binding constraint. 1280 wide is the width one column needs.
 *   - k         : optional user/server multiplier (JrsUi.setUserScale, or a
 *                 `uiScale` field in a `selectorConfig` / `setUiScale` message,
 *                 or localStorage 'jrs_ui_scale'). Clamped to [0.6, 1.6].
 *   - 0.75 floor: below that 14px design text drops under ~10.5px. Panels are
 *                 height-capped to the viewport and scroll inside, so a floor
 *                 never pushes a button off screen.
 *
 * Legacy aliases (--creator-scale, --creator-layout-*, --creator-viewport-*,
 * --creator-aspect, --jrs-pin-u inputs) are written too so older rules keep
 * working while they are migrated.
 *
 * The CSS in responsive.css defines the same variables with pure-CSS fallbacks
 * (vh/vw based) so the page is already sensible before this script runs.
 */
(function (global) {
    'use strict';

    var DESIGN_H = 1080;
    var DESIGN_W = 1280;
    var MIN_SCALE = 0.75;
    var MAX_SCALE = 2.0;
    var STAGE_ASPECT = 2.0;       // widest the screen chrome may spread (>= 21:9 gets centred)
    var USER_MIN = 0.6;
    var USER_MAX = 1.6;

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
            stageInset: 0,                 // panels hug the physical left edge (max(14px, 1.4vw)); no centred stage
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
        s.setProperty('--ui-vw', m.w + 'px');
        s.setProperty('--ui-vh', m.h + 'px');
        s.setProperty('--ui-aspect', m.aspect.toFixed(4));
        s.setProperty('--ui-stage-w', m.stageW.toFixed(2) + 'px');
        s.setProperty('--ui-stage-inset', m.stageInset.toFixed(2) + 'px');
        s.setProperty('--ui-layout-w', (m.w / m.scale).toFixed(2) + 'px');
        s.setProperty('--ui-layout-h', (m.h / m.scale).toFixed(2) + 'px');
        // legacy names still read by older rules / script.js
        s.setProperty('--creator-scale', f4);
        s.setProperty('--creator-viewport-width', m.w + 'px');
        s.setProperty('--creator-viewport-height', m.h + 'px');
        s.setProperty('--creator-layout-width', (m.w / m.scale).toFixed(2) + 'px');
        s.setProperty('--creator-layout-height', (m.h / m.scale).toFixed(2) + 'px');
        s.setProperty('--creator-aspect', m.aspect.toFixed(4));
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

    // Optional scale pushed by the client (Config.Creator.UiScale -> selectorConfig).
    global.addEventListener('message', function (event) {
        var d = event && event.data;
        if (!d || typeof d !== 'object') return;
        if ((d.type === 'selectorConfig' || d.type === 'setUiScale') && d.uiScale !== undefined) {
            setUserScale(d.uiScale, false);
        }
    });

    // The bottom key-prompt bar (.cx-prompts, built by creator_rdo.js) sits over the
    // bottom of every side column. Publish its real height so panels stop above it.
    var promptEl = null;
    var promptRo = null;
    function publishPromptHeight() {
        var h = 0;
        if (promptEl && !promptEl.classList.contains('hidden') && promptEl.isConnected) {
            h = Math.ceil(promptEl.getBoundingClientRect().height);
        }
        var cur = document.documentElement.style.getPropertyValue('--ui-prompt-h');
        var next = h + 'px';
        if (cur !== next) {
            document.documentElement.style.setProperty('--ui-prompt-h', next);
            if (typeof global.updateCreatorRightColumnReserve === 'function') global.updateCreatorRightColumnReserve();
        }
    }
    function findPrompts() {
        var el = document.querySelector('.cx-prompts');
        if (el === promptEl) return;
        promptEl = el;
        if (promptRo) { promptRo.disconnect(); promptRo = null; }
        if (el) {
            if (typeof global.ResizeObserver === 'function') {
                promptRo = new global.ResizeObserver(publishPromptHeight);
                promptRo.observe(el);
            }
            if (typeof global.MutationObserver === 'function') {
                new global.MutationObserver(publishPromptHeight).observe(el, { attributes: true, attributeFilter: ['class'] });
            }
        }
        publishPromptHeight();
    }
    function watchPrompts() {
        findPrompts();
        if (typeof global.MutationObserver === 'function' && document.body) {
            new global.MutationObserver(findPrompts).observe(document.body, { childList: true });
        }
    }
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', watchPrompts);
    else watchPrompts();
    listeners.push(publishPromptHeight);

    // Single-line text that ellipsises gets a tooltip with the full text, but only
    // while it is actually cut off (re-checked on resize and when content changes).
    var ELLIPSIS = [
        '.ui-ell', '.elemTitle', '.jsel-name', '.jsel-card-name', '.jsel-card-job', '.jsel-dd',
        '.sb-city-name', '.sb-city-region', '#titleSelectedCharactersMenu',
        '#SelectedCharacterDetails span', '.jsel-card-foot', '.titleCharactersMenu', '.cx-rail-btn span'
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
        // Set a text node's tooltip only when it is actually cut off.
        titleIfClipped: function (el) {
            if (!el) return;
            var clipped = el.scrollWidth > el.clientWidth + 1 || el.scrollHeight > el.clientHeight + 1;
            if (clipped) el.title = el.textContent; else el.removeAttribute('title');
        },
    };
})(window);
