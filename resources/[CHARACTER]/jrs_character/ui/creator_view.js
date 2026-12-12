/*
 * jrs_character - mouse-only ped / camera control through the NUI (own code).
 *
 *  - An invisible interaction layer over the ped zone (exists only while a ped-preview screen is open and no modal is open):
 *      left button drag  = rotate the ped        (creatorRotateStart { dir, speed } every ~110 ms while moving, creatorRotateStop once on release / idle / blur)
 *      wheel             = zoom in / out         (creatorZoom { step }, steps summed per 60 ms)
 *      right / middle drag = move the camera     (creatorCameraMove { dx, dy } in -1..1, throttled 50 ms)
 *    Cursor: grab / grabbing. Panels and dialogs sit above the layer, so clicking them never rotates the ped.
 *  - A "Pose" picker (shared option row) inside the camera dock, fed by the pose list Lua sends; the choice is posted back.
 *  - A small hint line with a mouse icon under the dock buttons.
 *
 * Pose protocol (adjust the three constants if the Lua side names them differently):
 *    POST creatorGetPoses {} -> { poses:[{ key, label, ar }], current }   (or NUI message { type:'creatorPoses', poses, current })
 *    POST         creatorSetPose { pose = key }
 * There is NO keyboard path for any of this: keys never rotate, zoom, move or pose the ped.
 */
(function () {
    'use strict';
    var doc = document;
    var POSE_GET = 'creatorGetPoses', POSE_SET = 'creatorSetPose', POSE_MSG = 'creatorPoses';
    function isAr() { try { return window.JrsI18n && window.JrsI18n.language === 'ar'; } catch (e) { return false; } }
    function postRaw(name, body) { try { if (typeof creatorPost === 'function') return creatorPost(name, body || {}); } catch (e) { /* callback may be missing */ } return null; }
    var ROTATE_PER_PX = 0.3, PAN_STEP_PX = 18, VERT_STEP_PX = 40, WHEEL_MS = 60, PAN_MS = 70, VERT_MS = 260, SAFETY_MS = 400;
    function byId(id) { return doc.getElementById(id); }
    function tr(k, f) { try { return window.JrsI18n.t(k, f); } catch (e) { return f; } }
    function el(tag, cls, text) { var n = doc.createElement(tag); if (cls) n.className = cls; if (text !== undefined) n.textContent = String(text); return n; }
    function visible(id) { var n = byId(id); return !!n && !n.classList.contains('hidden'); }
    /* A dialog counts as open when it is really displayed (class, [hidden], computed display / visibility, own size) - never trust one signal alone. */
    var MODAL_IDS = ['DeletionConfirmation', 'LanguageMenu', 'cxConfirm', 'JselDelModal'];
    var MODAL_SEL = '[role="dialog"], [aria-modal="true"], dialog[open]';
    function shownNode(n) {
        if (!n || n.nodeType !== 1) return false;
        if (n.id === 'DeletionConfirmation' && !n.firstElementChild) return false;          // empty shell = nothing to click
        for (var x = n; x && x.nodeType === 1; x = x.parentElement) {
            if (x.hidden || x.classList.contains('hidden') || x.getAttribute('aria-hidden') === 'true') return false;
            var cs = getComputedStyle(x);
            if (cs.display === 'none' || cs.visibility === 'hidden') return false;
        }
        var r = n.getBoundingClientRect();
        return r.width > 1 && r.height > 1;
    }
    function modalOpen() {
        for (var i = 0; i < MODAL_IDS.length; i++) if (shownNode(byId(MODAL_IDS[i]))) return true;
        var extra = doc.querySelectorAll(MODAL_SEL);
        for (var j = 0; j < extra.length; j++) if (shownNode(extra[j])) return true;
        return false;
    }
    var modalFlag = false;
    function wantLayer() {
        if (modalOpen()) return false;
        return ['CharactersMenu', 'GlobalCharacterMenu', 'EditorMenu', 'PedSelectionMenu', 'OutfitMenu'].some(visible);
    }
    function post(action, extra) {
        if (typeof window.sendCreatorViewAction === 'function') window.sendCreatorViewAction(action, extra || {});
    }

    var layer = null, drag = null, wheel = { acc: 0, t: 0 }, state = { safety: 0 };
    var rot = { on: false, lastSend: 0, idle: 0, safety: 0, acc: 0, accT: 0 };
    function rotStart(dir, speed) {
        var now = performance.now();
        if (rot.on && now - rot.lastSend < 100) return;
        rot.on = true; rot.lastSend = now;
        postRaw('creatorRotateStart', { dir: dir, speed: Math.max(0.1, Math.min(4, speed)) });
        clearTimeout(rot.idle); rot.idle = setTimeout(rotStop, 230);          // pointer stopped moving: stop (watchdog in Lua stops at 400 ms anyway)
    }
    function rotStop() {
        clearTimeout(rot.idle);
        if (!rot.on) return;
        rot.on = false; postRaw('creatorRotateStop', {});
    }

    var activeHold = null;
    /* Called the moment a dialog appears: ends a drag / button hold / pending wheel burst and posts the rotate stop exactly once. */
    function endInteraction() {
        if (activeHold) activeHold();
        if (wheel.t) { clearTimeout(wheel.t); wheel.t = 0; wheel.acc = 0; }
        stopDrag();
    }
    function stopDrag() {
        clearTimeout(state.safety);
        if (!drag) { rotStop(); return; }
        drag = null;
        if (layer) layer.classList.remove('is-grab');
        rotStop();
    }
    function armSafety() { clearTimeout(state.safety); state.safety = setTimeout(function () { if (drag && drag.lastMove && Date.now() - drag.lastMove > SAFETY_MS - 20) stopDrag(); }, SAFETY_MS); }

    function build() {
        if (layer) return;
        layer = el('div', 'cx-viewlayer'); layer.id = 'CreatorViewLayer'; layer.setAttribute('aria-hidden', 'true');
        layer.addEventListener('contextmenu', function (e) { e.preventDefault(); });
        layer.addEventListener('pointerdown', function (e) {
            if (modalOpen()) return;
            if (e.button !== 0 && e.button !== 1 && e.button !== 2) return;
            drag = { id: e.pointerId, mode: e.button === 0 ? 'rotate' : 'move', x: e.clientX, y: e.clientY, ax: 0, ay: 0, lastPan: 0, lastVert: 0, lastMove: Date.now() };
            try { layer.setPointerCapture(e.pointerId); } catch (_) { /* ignore */ }
            layer.classList.add('is-grab'); armSafety(); e.preventDefault();
        });
        layer.addEventListener('pointermove', function (e) {
            if (!drag || e.pointerId !== drag.id) return;
            if (modalFlag) { endInteraction(); return; }
            if (e.buttons === 0) { stopDrag(); return; }            // lost pointerup (focus flicker, cursor left the surface)
            var dx = e.clientX - drag.x, dy = e.clientY - drag.y; drag.x = e.clientX; drag.y = e.clientY; drag.lastMove = Date.now();
            if (drag.mode === 'rotate') {
                var t = performance.now(); rot.acc += dx; if (t - rot.accT > 110) { var dist = rot.acc; rot.acc = 0; rot.accT = t; if (dist) rotStart(dist > 0 ? -1 : 1, Math.abs(dist) / 30); }
            }
            else {
                var now = performance.now(); drag.ax += dx; drag.ay += dy;
                if (now - drag.lastPan >= PAN_MS && (Math.abs(drag.ax) >= 3 || Math.abs(drag.ay) >= 3)) {
                    postRaw('creatorCameraMove', { dx: Math.max(-1, Math.min(1, drag.ax / 60)), dy: Math.max(-1, Math.min(1, -drag.ay / 60)) });
                    drag.ax = 0; drag.ay = 0; drag.lastPan = now;
                }
            }
            armSafety();
        });
        ['pointerup', 'pointercancel', 'lostpointercapture'].forEach(function (n) { layer.addEventListener(n, stopDrag); });
        layer.addEventListener('pointerleave', function (e) { if (drag && e.buttons === 0) stopDrag(); });
        layer.addEventListener('wheel', function (e) {
            if (modalOpen()) return;
            e.preventDefault();
            wheel.acc += e.deltaY < 0 ? 1 : -1;
            if (!wheel.t) wheel.t = setTimeout(function () { var st = Math.max(-3, Math.min(3, wheel.acc)); wheel.acc = 0; wheel.t = 0; if (st) postRaw('creatorZoom', { step: st }); }, WHEEL_MS);
        }, { passive: false });
        (doc.body || doc.documentElement).insertBefore(layer, (doc.body || doc.documentElement).firstChild);
    }
    function drop() { stopDrag(); if (layer) { layer.remove(); layer = null; } }
    function sync() {
        var m = modalOpen();
        if (m && !modalFlag) endInteraction();
        modalFlag = m;
        if (wantLayer()) build(); else drop();
        hint();
    }
    window.addEventListener('blur', stopDrag);
    doc.addEventListener('visibilitychange', stopDrag);

    /* ---- hint line + Pose picker inside the shared camera strip (#CreatorPlayerControls) ---- */
    var poses = [], poseIdx = 0, poseRow = null;
    function hint() {
        var strip = byId('CreatorPlayerControls'); if (!strip) return;
        var h = strip.querySelector(':scope > .cx-viewhint');
        if (!h) {
            h = el('p', 'cx-viewhint');
            h.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="7" y="3" width="10" height="18" rx="5"/><path d="M12 3v6"/></svg><span></span>';
            strip.appendChild(h);
        }
        var t = tr('cx.view.hint', 'Drag to rotate, wheel to zoom, right-drag to move');
        var sp = h.querySelector('span'); if (sp.textContent !== t) sp.textContent = t;
    }
    function poseCaption() { var p = poses[poseIdx]; return p ? String(p.label || p.id) : tr('cx.pose.none', 'None'); }
    function posePaint() {
        if (!poseRow) return;
        var r = poseRow.rng, chip = poseRow.chip;
        r.min = '0'; r.max = String(Math.max(0, poses.length - 1)); r.value = String(poseIdx);
        chip.textContent = poseCaption();
        poseRow.st.hidden = poses.length < 2;
        if (window.JrsPick) window.JrsPick.scan();
    }
    function poseStep(d) {
        if (!poses.length) return;
        var v = Math.max(0, Math.min(poses.length - 1, poseIdx + d)); if (v === poseIdx) return;
        poseIdx = v; posePaint(); postPose();
    }
    function postPose() {
        var p = poses[poseIdx]; if (!p || typeof creatorPostControl !== 'function') return;
        creatorPostControl(POSE_SET, { pose: p.id, ElementID: 'pose' });
    }
    function buildPose() {
        var strip = byId('CreatorPlayerControls'); if (!strip || poseRow || !window.CreatorSimple || !window.CreatorSimple.mkRow) return;
        var r = window.CreatorSimple.mkRow('cxpose', 'cx.pose.title', 'Pose');
        r.st.id = 'cxPoseRow'; r.st.setAttribute('data-cap-raw', '1'); r.rng.id = 'rangeCxPose'; r.st.hidden = true;
        r.rng.addEventListener('input', function () { var v = Number(r.rng.value) || 0; if (v !== poseIdx) { poseIdx = v; r.chip.textContent = poseCaption(); postPose(); if (window.JrsPick) window.JrsPick.scan(); } });
        r.left.addEventListener('click', function (e) { e.preventDefault(); poseStep(-1); });
        r.right.addEventListener('click', function (e) { e.preventDefault(); poseStep(1); });
        strip.insertBefore(r.st, strip.querySelector('.cx-viewhint'));
        poseRow = r; posePaint();
    }
    function setPoses(list, current) {
        poses = (Array.isArray(list) ? list : []).filter(function (p) { return p && (p.key !== undefined || p.id !== undefined); }).slice(0, 60).map(function (p) { var k = p.key !== undefined ? p.key : p.id; return { id: k, label: isAr() && p.ar ? p.ar : (p.label || k) }; });
        poseIdx = 0;
        poses.forEach(function (p, i) { if (String(p.id) === String(current)) poseIdx = i; });
        buildPose(); posePaint();
    }
    window.addEventListener('message', function (ev) {
        var d = ev.data || {};
        if (d.type === POSE_MSG) setPoses(d.poses, d.current);
        else if (/^(showCharGlobalMenu|openEditAppearanceMenu|showPedsList|openOutfitMenu)$/.test(d.type || '')) { try { if (typeof creatorPost === 'function') creatorPost(POSE_GET, {}, function (res) { if (res && Array.isArray(res.poses)) setPoses(res.poses, res.current); }); } catch (e) { /* callback may not exist */ } }
        setTimeout(sync, 30);
    });

    doc.addEventListener('pointerdown', function (e) {
        var b = e.target && e.target.closest ? e.target.closest('[data-view-action="rotateLeft"], [data-view-action="rotateRight"]') : null;
        if (!b || e.button !== 0 || modalOpen()) return;
        e.preventDefault(); e.stopPropagation();
        var dir = b.getAttribute('data-view-action') === 'rotateLeft' ? 1 : -1;
        try { b.setPointerCapture(e.pointerId); } catch (_) { /* ignore */ }
        b.classList.add('is-held');
        var tick = function () { postRaw('creatorRotateStart', { dir: dir, speed: 1 }); };
        tick(); var iv = setInterval(tick, 120), safety = setTimeout(end, 6000), done = false;
        function end() { if (done) return; done = true; if (activeHold === end) activeHold = null; clearInterval(iv); clearTimeout(safety); b.classList.remove('is-held'); postRaw('creatorRotateStop', {}); ['pointerup', 'pointercancel', 'lostpointercapture'].forEach(function (n) { b.removeEventListener(n, end); }); window.removeEventListener('blur', end); }
        ['pointerup', 'pointercancel', 'lostpointercapture'].forEach(function (n) { b.addEventListener(n, end); }); window.addEventListener('blur', end);
        activeHold = end;
    }, true);

    function start() {
        buildPose(); hint(); sync();
        new MutationObserver(function () { sync(); }).observe(doc.body, { attributes: true, attributeFilter: ['class', 'style', 'hidden', 'open', 'aria-modal', 'aria-hidden'], subtree: true });
        // dialogs whose content is (re)written with innerHTML while the shell stays shown
        MODAL_IDS.forEach(function (id) { var n = byId(id); if (n) new MutationObserver(function () { sync(); }).observe(n, { childList: true }); });
        if (window.JrsI18n && typeof window.JrsI18n.onChange === 'function') window.JrsI18n.onChange(hint);
    }
    if (doc.readyState === 'loading') doc.addEventListener('DOMContentLoaded', start); else start();
    window.CreatorView = { layerActive: function () { return !!layer; }, setPoses: setPoses };
}());
