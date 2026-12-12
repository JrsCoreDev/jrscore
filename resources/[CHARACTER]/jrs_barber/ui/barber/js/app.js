/* jrs_barber NUI. All dynamic text is inserted with textContent only. */
(function () {
    'use strict';

    var RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'jrs_barber';

    var S = { open: false, data: null, group: null, cat: null, detail: null, status: null, page: 0, busy: false, changedCats: {} };
    var $ = function (id) { return document.getElementById(id); };
    var t = function (k, d) { return JrsI18n.t(k, d); };

    function el(tag, cls, text) {
        var n = document.createElement(tag);
        if (cls) n.className = cls;
        if (text !== undefined && text !== null) n.textContent = String(text);
        return n;
    }
    function money(v) { return '$' + (Number(v) || 0).toFixed(2); }
    function fmt(key) {
        var args = Array.prototype.slice.call(arguments, 1), i = 0;
        return String(t(key, key)).replace(/%s/g, function () { return args[i++] === undefined ? '' : String(args[i - 1]); });
    }
    function clear(n) { while (n.firstChild) n.removeChild(n.firstChild); }

    /* ---- transport: latest-wins for rapid slider/colour events ---- */
    var transport = JrsAppearanceTransport.create({resource:RES,delay:70,
        failure:function(){return {ok:false,reason:'timeout'};},onResult:applyResult});
    var post=transport.request,postLatest=transport.latest;

    /* ---- toast / modal ---- */
    function toast(text, kind) {
        var n = el('div', 'ob-toast ' + (kind || ''), text);
        var box = $('obToasts');
        while (box.children.length > 3) box.removeChild(box.firstChild);
        box.appendChild(n);
        setTimeout(function () { if (n.parentNode) n.parentNode.removeChild(n); }, 2800);
        if (window.JrsUiSound && kind === 'ok') JrsUiSound.play('selected');
    }
    function errText(reason) {
        var k = 'bb_err_' + String(reason || 'generic');
        var v = t(k, '');
        return v || t('bb_err_generic', 'Error');
    }
    var modalYes = null;
    function modal(title, bodyNode, yesLabel, noLabel, onYes) {
        $('obModalTitle').textContent = title;
        var b = $('obModalBody'); clear(b); b.appendChild(bodyNode);
        $('obModalYes').textContent = yesLabel; $('obModalNo').textContent = noLabel;
        $('obModalYes').hidden = !onYes;
        $('obModalYes').className = 'ob-btn'; $('obModalNo').className = 'ob-btn primary';
        modalYes = onYes; $('obModal').hidden = false;
        $('obModalNo').focus();
    }
    function closeModal() { $('obModal').hidden = true; modalYes = null; }
    $('obModalNo').onclick = closeModal;
    $('obModalYes').onclick = function () { var f = modalYes; closeModal(); if (f) f(); };

    function colourName(c) { return JrsI18n.language==='ar' ? (c.name_ar || c.name || '') : (c.name || ''); }
    function control(o) {
        var count=Math.max(0,Number(o.count)||0), max=Math.max(0,count-1), cur=Math.max(0,Math.min(max,Number(o.index)||0));
        var wrap=el('div','bb-control'+(o.colors?' bb-colour-control':''));wrap.dataset.control=o.key;
        var head=el('div','bb-control-head'), title=el('span','bb-control-title',o.title), output=el('output','bb-control-value');
        var track=el('div','bb-control-track'), prev=el('button','bb-prev'), next=el('button','bb-next');
        prev.type=next.type='button';prev.innerHTML=CHEV.left;next.innerHTML=CHEV.right;
        prev.setAttribute('aria-label',t('bb_prev','Previous')+' — '+o.title);next.setAttribute('aria-label',t('bb_next','Next')+' — '+o.title);
        var input=el('input','bb-range');input.type='range';input.min=0;input.max=max;input.step=1;input.value=cur;input.disabled=count<=1||o.disabled===true;
        input.setAttribute('aria-label',o.title);input.dataset.control=o.key;
        if(o.colors && o.colors.length){
            var stops=o.colors.map(function(c,i){return c.hex+' '+(i/Math.max(1,o.colors.length-1)*100)+'%';});
            if(stops.length===1)stops.push(stops[0].split(' ')[0]+' 100%');
            input.style.setProperty('--bb-gradient','linear-gradient(to right,'+stops.join(',')+')');
        }
        function show(){
            output.textContent=o.label ? o.label(cur) : (cur+1)+' / '+count;
            input.value=cur;input.style.setProperty('--bb-fill',(cur/Math.max(1,max)*100)+'%');
            if(o.colors && o.colors[cur])wrap.style.setProperty('--bb-selected',o.colors[cur].hex);
            input.setAttribute('aria-valuetext',output.textContent);
            prev.disabled=o.disabled===true||count<=1||cur<=0;next.disabled=o.disabled===true||count<=1||cur>=max;
        }
        function go(value){value=Math.max(0,Math.min(max,Number(value)||0));if(value===cur)return;cur=value;show();pickHold(400);o.apply(cur);}
        input.addEventListener('input',function(){go(input.value);});
        input.addEventListener('pointerdown',function(e){e.stopPropagation();S.dragging=true;pickHold(400);});
        function release(){if(S.dragging){S.dragging=false;pickHold(180);}}
        ['pointerup','pointercancel','blur'].forEach(function(n){input.addEventListener(n,release);});
        input.addEventListener('keydown',function(e){e.stopPropagation();});
        prev.onclick=function(){go(cur-1);};next.onclick=function(){go(cur+1);};
        head.appendChild(title);head.appendChild(output);track.appendChild(prev);track.appendChild(input);track.appendChild(next);
        wrap.appendChild(head);wrap.appendChild(track);show();return wrap;
    }

    /* ---- rendering ---- */
    function groupById(id) {
        var gs = S.data ? S.data.groups : [];
        for (var i = 0; i < gs.length; i++) if (gs[i].id === id) return gs[i];
        return null;
    }
    function renderRail() {
        var rail = $('obRail'); clear(rail);
        { var n0 = S.data.groups.length, c0 = n0 <= 5 ? n0 : Math.ceil(n0 / 2); rail.style.setProperty('--cols', String(c0)); }
        S.data.groups.forEach(function (g) {
            var b = el('button', 'ob-tab jtab' + (S.group === g.id ? ' on' : ''));
            b.type = 'button'; b.setAttribute('role', 'tab'); b.setAttribute('aria-selected', (S.group === g.id) ? 'true' : 'false');
            b.appendChild(el('span', '', t('bb_group_' + g.id, g.id)));
            b.appendChild(el('i', 'ob-dot'));
            b.onclick = function () { selectGroup(g.id); };
            rail.appendChild(b);
        });

    }
    function renderSubtabs() {
        var box = $('obSubtabs'); clear(box);
        var g = groupById(S.group);
        if (!g) return;
        g.categories.forEach(function (c) {
            var b = el('button', 'ob-tab jtab' + (S.cat === c.id ? ' on' : ''), catText(c));
            b.type = 'button'; b.setAttribute('role', 'tab'); b.setAttribute('aria-selected', S.cat === c.id ? 'true' : 'false');
            b.onclick = function () { selectCat(c.id); };
            box.appendChild(b);
        });
        box.hidden = g.categories.length < 2;
    }

    function section(title) {
        var s = el('div', 'ob-sect'); s.appendChild(el('h3', '', title)); return s;
    }

    function styleList(d) {
        var list = d.mode === 'npc' ? d.npc : d.mp;
        return Array.isArray(list) ? list : [];
    }
    var CHEV = { left: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M14 5l-7 7 7 7"/></svg>', right: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M10 5l7 7-7 7"/></svg>' };
    function pickHold(ms) {
        S.picking = true; clearTimeout(S.pickT);
        S.pickT = setTimeout(function () { S.picking = false; if (S.open) renderDetail(); }, ms || 400);
    }
    /* large lists (> 40 options): paged chips + jump box, same index payload as the slider */
    function stylePicker(d,list) {
        var opts=[0].concat(list),cur=Math.max(0,opts.indexOf(d.current));
        return control({key:'style',title:t('bb_style','Style'),count:opts.length,index:cur,
            label:function(i){return i===0?t('bb_none','None'):i+' / '+list.length;},
            apply:function(i){postLatest('style:'+d.id,'barber_setStyle',{category:d.id,index:opts[i]});}});
    }

    function renderAsset(d, host) {
        var sec = section(t('bb_style', 'Style'));
        if (d.mp.length && d.npc.length) {
            var modes = el('div', 'ob-modes jtabs'); modes.setAttribute('role', 'tablist');
            [['mp', 'bb_mode_mp'], ['npc', 'bb_mode_npc']].forEach(function (m) {
                var b = el('button', 'ob-tab jtab' + (d.mode === m[0] ? ' on' : ''), t(m[1], m[0]));
                b.type = 'button'; b.setAttribute('role', 'tab'); b.setAttribute('aria-selected', d.mode === m[0] ? 'true' : 'false');
                b.onclick = function () { d.mode = m[0]; S.page = 0; renderDetail(); };
                modes.appendChild(b);
            });
            sec.appendChild(modes);
        }
        var list = styleList(d);
        sec.appendChild(stylePicker(d, list));
        host.appendChild(sec);
        renderAssetColour(d, host);
    }
    function renderAssetColour(d,host) {
        if((d.id === 'hair' || d.id === 'beard') && window.BARBER_HAIR_COLOURS){
            var colours=BARBER_HAIR_COLOURS,cur=0,distance=Infinity;
            colours.forEach(function(c,i){var n=Math.abs(Number(d.dye && d.dye.tint0 || 0)-c.tint0);if(n<distance){distance=n;cur=i;}});
            host.appendChild(control({key:'dye',title:d.id==='beard'?t('bb_beard_colour','Beard colour'):t('bb_colour','Colour'),count:colours.length,index:cur,colors:colours,disabled:d.current<=0||!d.dye,
                label:function(i){if(d.current<=0||!d.dye)return t('bb_pick_first','Pick a style first.');return colourName(colours[i])+' · '+(i+1)+' / '+colours.length;},
                apply:function(i){var c=colours[i];postLatest('dye:'+d.id,'barber_setDye',{category:d.id,tint0:c.tint0,tint1:c.tint1,tint2:c.tint2});}}));
        }
    }

    function renderDetail() {
        if(S.dragging) return;
        var focused=document.activeElement, key=focused && focused.classList.contains('bb-range') ? focused.dataset.control : null;
        renderDetailOnce();
        if(key){
            var controls=$('obDetail').querySelectorAll('.bb-range');
            for(var i=0;i<controls.length;i++)if(controls[i].dataset.control===key){controls[i].focus({preventScroll:true});break;}
        }
    }
    function renderDetailOnce() {
        var host = $('obDetail'); clear(host);
        var d = S.detail;
        if (!d) { host.appendChild(el('div', 'ob-hint', t('bb_no_options', 'Nothing available.'))); return; }
        var card=el('article','bb-card'),head=el('div','bb-card-head');
        card.dataset.category=d.id;head.appendChild(el('h2','bb-card-title',catLabel(d.id)));
        card.appendChild(head);host.appendChild(card);
        if (d.kind === 'asset') renderAsset(d, card);

        var acts = el('div', 'ob-actions');
        var g = groupById(S.group);
        if (g && S.group !== 'eyes' && S.group !== 'skin' && S.group !== 'makeup') {
            var cl = el('button', 'ob-btn danger', S.group === 'hair' ? t('bb_clear', 'Clear') : t('bb_shave', 'Shave'));
            cl.type = 'button';
            cl.onclick = function () { post('barber_clearGroup', { group: S.group }).then(function (r) { applyResult(r); refreshDetail(); }); };
            acts.appendChild(cl);
        }
        if (acts.children.length) card.appendChild(acts);
    }

    function renderBar() {
        var st = S.status || { total: 0, items: [], dirty: false, money: 0 };
        var box = $('obChanges'); clear(box);
        if (!st.items || !st.items.length) {
            box.appendChild(el('span', 'ob-empty', st.dirty ? t('bb_free', 'Free') : t('bb_no_changes', 'No changes yet')));
        } else {
            st.items.forEach(function (it) {
                var c = el('span', 'ob-chip', it.kind === 'overlay' || it.kind === 'hair' || it.kind === 'eyes' ? catLabel(it.id) : it.id);
                c.appendChild(el('b', '', money(it.price)));
                box.appendChild(c);
            });
        }
        $('obTotal').textContent = st.total > 0 ? money(st.total) : t('bb_free', 'Free');
        var poor = st.total > 0 && st.total > (st.money || 0);
        $('obTotalBox').classList.toggle('poor', poor);
        $('obCash').textContent = money(st.money);
        var confirm = $('obConfirm');
        confirm.textContent = st.total > 0 ? t('bb_confirm', 'Confirm & pay') : t('bb_confirm_free', 'Confirm');
        confirm.disabled = S.busy || !st.dirty;
        if (poor) confirm.title = t('bb_cant_afford', 'Not enough cash'); else confirm.removeAttribute('title');
    }
    /* tab text follows the UI language (bb_cat_<id>); the label sent by Lua is only the fallback */
    function catText(c) { return t('bb_cat_' + c.id, c.label || c.id); }
    function catLabel(id) {
        var gs = S.data.groups;
        for (var i = 0; i < gs.length; i++) for (var j = 0; j < gs[i].categories.length; j++)
            if (gs[i].categories[j].id === id) return catText(gs[i].categories[j]);
        return id;
    }

    function render() {
        if (!S.data) return;
        renderRail();
        renderSubtabs(); renderDetail();
        renderBar();
    }

    /* ---- actions ---- */
    function applyResult(r) {
        if (!r) return;
        if (r.status) S.status = r.status;
        if (r.detail && r.detail.id === S.cat) S.detail = r.detail;
        if (r.ok === false && r.reason && r.reason !== 'no_session') {
            if (r.reason === 'disabled') return;
        }
        if (S.open) { renderBar(); if (!S.picking) renderDetail(); }
    }
    function refreshDetail() {
        if (!S.cat) return;
        post('barber_selectCategory', { category: S.cat }).then(function (r) {
            if (r && r.detail) { S.detail = r.detail; S.status = r.status || S.status; render(); }
        });
    }
    function selectCat(id) {
        S.dragging=false;S.picking=false;clearTimeout(S.pickT);S.detail=null;
        S.cat = id; S.page = 0; S.pageFollow = true;
        post('barber_selectCategory', { category: id }).then(function (r) {
            if (r && r.detail && r.detail.id === S.cat) { S.detail = r.detail; if (r.status) S.status = r.status; }
            render();
        });
        render();
    }
    function selectGroup(id) {
        var g = groupById(id); if (!g) return;
        S.group = id;
        selectCat(g.categories.some(function (c) { return c.id === S.cat; }) ? S.cat : g.categories[0].id);
    }
    function confirmPurchase() {
        if (S.busy || !S.status || !S.status.dirty) return;
        S.busy = true; renderBar();
        $('obConfirm').textContent = t('bb_working', 'Working...');
        post('barber_purchase').then(function (r) {
            S.busy = false;
            if (r && r.ok) { return; }
            if (r && r.reason === 'price_changed') {
                post('barber_selectCategory', { category: S.cat }).then(applyResult);
            }
            toast(errText(r && r.reason), 'err'); renderBar();
        });
    }
    function requestClose() {
        if (!S.open) return;
        if (S.status && S.status.dirty) {
            modal(t('bb_discard_title', 'Discard changes?'), el('p', '', t('bb_discard_text', '')),
                t('bb_discard', 'Discard'), t('bb_keep', 'Keep editing'), function () { post('barber_close'); });
        } else post('barber_close');
    }
    /* ---- wiring ---- */
    $('obCloseBtn').onclick = requestClose;
    $('obConfirm').onclick = confirmPurchase;
    $('obResetAll').onclick = function () { post('barber_resetAll').then(function (r) { applyResult(r); refreshDetail(); }); };
    $('obResetCat').onclick = function () { if (S.cat) post('barber_resetCategory', { category: S.cat }).then(function (r) { applyResult(r); refreshDetail(); }); };
    /* ---- camera / ped: MOUSE ONLY. No keyboard path exists (owner rule 2026-10-28).
       Docked buttons hold-to-repeat, plus a transparent layer under the panels: left drag rotates, wheel zooms,
       right / middle drag moves the camera. Everything is step based on the Lua side (eased there, 400 ms watchdog);
       the UI repeats at a bounded rate and always ends on release / blur / hidden page / dialog / watchdog. ---- */
    var HOLD_DELAY_MS = 220, ZOOM_MOVE_MS = 60, ROTATE_MS = 100, UI_WATCHDOG_MS = 400, HOLD_MAX_MS = 6000;
    var WHEEL_MS = 60, PAN_MS = 70, ROTATE_IDLE_MS = 230, DRAG_SAFETY_MS = 400;
    var VIEW_ACTS = {
        rotateLeft: { rot: 1 }, rotateRight: { rot: -1 },
        zoomIn: { zoom: 1 }, zoomOut: { zoom: -1 },
        moveUp: { dx: 0, dy: 1 }, moveDown: { dx: 0, dy: -1 }, panLeft: { dx: -1, dy: 0 }, panRight: { dx: 1, dy: 0 }
    };
    function modalOpen() {
        var m = $('obModal'); if (m && !m.hidden) return true;
        var ds = document.querySelectorAll('[role="dialog"], [aria-modal="true"]');
        for (var i = 0; i < ds.length; i++) if (!ds[i].closest('[hidden]') && ds[i].getAttribute('aria-hidden') !== 'true') return true;
        return false;
    }
    function viewSend(a) {
        if (a.rot) post('barberRotateStart', { dir: a.rot, speed: 1 });
        else if (a.zoom) post('barberZoom', { step: a.zoom });
        else post('barberCameraMove', { dx: a.dx, dy: a.dy });
    }
    var hold = null;
    function stopHold() {
        if (!hold) return;
        var h = hold; hold = null;
        clearTimeout(h.delay); clearInterval(h.iv); clearInterval(h.wd);
        h.btn.classList.remove('is-held');
        if (h.act.rot) post('barberRotateStop');
    }
    function startHold(btn, act) {
        stopHold();
        if (btn.disabled || !S.open || modalOpen()) return;
        var h = hold = { btn: btn, act: act, last: Date.now(), t0: Date.now() };
        btn.classList.add('is-held');
        function tick() {
            if (hold !== h) return;
            if (!S.open || modalOpen() || Date.now() - h.t0 > HOLD_MAX_MS) { stopHold(); return; }
            h.last = Date.now(); viewSend(act);
        }
        tick();
        if (act.rot) h.iv = setInterval(tick, ROTATE_MS);
        else h.delay = setTimeout(function () { if (hold === h) h.iv = setInterval(tick, ZOOM_MOVE_MS); }, HOLD_DELAY_MS);
        /* watchdog: a stalled page (no tick for 400 ms) ends the hold, so Lua is never left rotating */
        h.wd = setInterval(function () { if (hold === h && Date.now() - h.last > (act.rot ? UI_WATCHDOG_MS : HOLD_DELAY_MS + UI_WATCHDOG_MS)) stopHold(); }, 100);
    }
    Array.prototype.forEach.call(document.querySelectorAll('[data-view]'), function (b) {
        var name = b.getAttribute('data-view'), act = VIEW_ACTS[name];
        if (!act) { b.onclick = function () { post('barber_view', { action: name }); }; return; }
        b.addEventListener('pointerdown', function (e) {
            if (e.button !== 0) return;
            e.preventDefault();
            try { b.setPointerCapture(e.pointerId); } catch (_) { /* ignore */ }
            startHold(b, act);
        });
        ['pointerup', 'pointercancel', 'lostpointercapture'].forEach(function (n) { b.addEventListener(n, function () { if (hold && hold.btn === b) stopHold(); }); });
        b.addEventListener('pointermove', function (e) { if (hold && hold.btn === b && e.buttons === 0) stopHold(); });
    });
    Array.prototype.forEach.call(document.querySelectorAll('[data-focus]'), function (b) {
        b.onclick = function () { post('barber_view', { action: 'focus', target: b.getAttribute('data-focus') }); };
    });

    /* ped-zone layer */
    var layer = $('obViewLayer'), drag = null, wheel = { acc: 0, t: 0 }, rot = { on: false, last: 0, idle: 0, acc: 0, accT: 0 }, dragSafety = 0;
    function rotStop() { clearTimeout(rot.idle); if (!rot.on) return; rot.on = false; post('barberRotateStop'); }
    function rotSend(dir, speed) {
        var now = performance.now();
        if (rot.on && now - rot.last < ROTATE_MS) return;
        rot.on = true; rot.last = now;
        post('barberRotateStart', { dir: dir, speed: Math.max(0.1, Math.min(4, speed)) });
        clearTimeout(rot.idle); rot.idle = setTimeout(rotStop, ROTATE_IDLE_MS);
    }
    function stopDrag() {
        clearTimeout(dragSafety);
        if (layer) layer.classList.remove('is-grab');
        drag = null; rot.acc = 0; rotStop();
    }
    function armDragSafety() {
        clearTimeout(dragSafety);
        dragSafety = setTimeout(function () { if (drag && Date.now() - drag.lastMove > DRAG_SAFETY_MS - 20) stopDrag(); }, DRAG_SAFETY_MS);
    }
    function layerLive() { return !!(layer && S.open && !modalOpen()); }
    function stopInput() { stopHold(); stopDrag(); clearTimeout(wheel.t); wheel.t = 0; wheel.acc = 0; }
    var layerWasLive = null;
    function syncLayer() {
        var live = layerLive();
        if (live === layerWasLive) return; /* idempotent: the observer below must not feed itself */
        layerWasLive = live;
        if (layer) layer.hidden = !live;
        if (!live) stopInput();
    }
    if (layer) {
        layer.addEventListener('contextmenu', function (e) { e.preventDefault(); });
        layer.addEventListener('pointerdown', function (e) {
            if (!layerLive() || (e.button !== 0 && e.button !== 1 && e.button !== 2)) return;
            e.preventDefault();
            drag = { id: e.pointerId, mode: e.button === 0 ? 'rotate' : 'move', x: e.clientX, y: e.clientY, ax: 0, ay: 0, lastPan: 0, lastMove: Date.now() };
            try { layer.setPointerCapture(e.pointerId); } catch (_) { /* ignore */ }
            layer.classList.add('is-grab'); armDragSafety();
        });
        layer.addEventListener('pointermove', function (e) {
            if (!drag || e.pointerId !== drag.id) return;
            if (!layerLive() || e.buttons === 0) { stopDrag(); return; }
            var dx = e.clientX - drag.x, dy = e.clientY - drag.y;
            drag.x = e.clientX; drag.y = e.clientY; drag.lastMove = Date.now();
            if (drag.mode === 'rotate') {
                var t0 = performance.now(); rot.acc += dx;
                if (t0 - rot.accT > 110) { var dist = rot.acc; rot.acc = 0; rot.accT = t0; if (dist) rotSend(dist > 0 ? -1 : 1, Math.abs(dist) / 30); }
            } else {
                var now = performance.now(); drag.ax += dx; drag.ay += dy;
                if (now - drag.lastPan >= PAN_MS && (Math.abs(drag.ax) >= 3 || Math.abs(drag.ay) >= 3)) {
                    post('barberCameraMove', { dx: Math.max(-1, Math.min(1, drag.ax / 60)), dy: Math.max(-1, Math.min(1, -drag.ay / 60)) });
                    drag.ax = 0; drag.ay = 0; drag.lastPan = now;
                }
            }
            armDragSafety();
        });
        ['pointerup', 'pointercancel', 'lostpointercapture'].forEach(function (n) { layer.addEventListener(n, stopDrag); });
        layer.addEventListener('pointerleave', function (e) { if (drag && e.buttons === 0) stopDrag(); });
        layer.addEventListener('wheel', function (e) {
            e.preventDefault();
            if (!layerLive()) return;
            wheel.acc += e.deltaY < 0 ? 1 : -1;
            if (!wheel.t) wheel.t = setTimeout(function () {
                var st = Math.max(-3, Math.min(3, wheel.acc)); wheel.acc = 0; wheel.t = 0;
                if (st && layerLive()) post('barberZoom', { step: st });
            }, WHEEL_MS);
        }, { passive: false });
    }
    window.addEventListener('blur', stopInput);
    window.addEventListener('blur',function(){if(S.dragging){S.dragging=false;pickHold(180);}});
    document.addEventListener('visibilitychange', stopInput);
    if (window.MutationObserver) {
        /* the layer is inert whenever a dialog is open: watch the dialog's hidden / class / aria state */
        new MutationObserver(syncLayer).observe(document.body, { attributes: true, attributeFilter: ['hidden', 'class', 'aria-hidden', 'open'], subtree: true });
    }
    $('obCamToggle').onclick = function () { $('obFoldCam').classList.toggle('collapsed'); renderDetail(); };
    /* ---- keyboard: the shop is mouse-only. Only these remain: typing in text inputs (Enter in the look-name field
       saves the look), Esc closes a dialog (or asks to leave the shop), Enter confirms the open dialog. Nothing
       here may rotate / zoom / move the ped or camera, switch category, section, style, colour or pose. ---- */
    document.addEventListener('keydown', function (e) {
        if (!S.open) return;
        var typing = e.target && e.target.tagName === 'INPUT' && e.target.type === 'text';
        if (e.key === 'Escape') { e.preventDefault(); if (!$('obModal').hidden) closeModal(); else requestClose(); return; }
        if (e.key !== 'Enter') return;
        if (!$('obModal').hidden) {
            /* a focused dialog button activates natively; with focus elsewhere Enter takes the primary button */
            var inBox = e.target && e.target.closest && e.target.closest('#obModal button');
            var prim = document.querySelector('#obModal .ob-btn.primary:not([hidden])');
            if (!inBox && prim) { e.preventDefault(); prim.click(); }
            return;
        }
    });
    // Resolve localized shop names through the Arabic catalog.
    var SHOP_TOWNS_AR = { 'Saint Denis': (globalThis.JRS_AR.text_5686c8b94c0caee4), 'Blackwater': (globalThis.JRS_AR.text_f03ad637a657f469), 'Tumbleweed': (globalThis.JRS_AR.text_26c3158c320fbc4b), 'Rhodes': (globalThis.JRS_AR.text_ed60870aa50dc62b), 'Valentine': (globalThis.JRS_AR.text_67c59815cb3de0f6), 'Strawberry': (globalThis.JRS_AR.text_7e875ed2d856301e), 'Guarma': (globalThis.JRS_AR.text_796ab7835797e8cb), 'Annesburg': (globalThis.JRS_AR.text_05256957a2e5b398), 'Armadillo': (globalThis.JRS_AR.text_f4351fca26d2221f), 'Van Horn': (globalThis.JRS_AR.text_b27a9638a7d4142e), 'Lagras': (globalThis.JRS_AR.text_6acdda1739e06d20), 'Emerald Ranch': (globalThis.JRS_AR.text_e334e7b3e6361033) };
    function shopLabel(raw) {
        var name = String(raw || '').trim();
        var lang = (window.JrsI18n && JrsI18n.language) || document.documentElement.lang;
        if (!name || lang !== 'ar') return name;
        var m = name.match(/^(.*?)\s*barber$/i);
        var town = m ? m[1].trim() : name;
        var ar = SHOP_TOWNS_AR[town] || town;
        return m ? (globalThis.JRS_AR.text_c48ee06865ab0d4e) + ar : ar;
    }
    function openSession(data) {
        if (!data || !Array.isArray(data.groups) || !data.groups.length) return;
        S.data = data; S.status = data.status; S.busy = false;
        S.dragging=false;S.picking=false;clearTimeout(S.pickT);
        S.open = true; S.cat = null;
        $('obFoldCam').classList.toggle('collapsed', window.innerHeight <= 900);
        document.body.classList.add('ob-open');
        $('obRoot').hidden = false;
        $('obCreator').hidden = !data.creator;
        $('obShop').textContent = shopLabel(data.shop);
        selectGroup(data.groups[0].id);
        render();
        syncLayer();
    }
    function closeSession() {
        S.dragging=false;S.picking=false;clearTimeout(S.pickT);
        transport.clear();
        S.open = false; S.data = null; S.detail = null;
        closeModal();
        stopInput();
        syncLayer();
        document.body.classList.remove('ob-open');
        $('obRoot').hidden = true;
    }

    window.addEventListener('message', function (ev) {
        var m = ev.data || {};
        if (m.type === 'barber:open') openSession(m.data);
        else if (m.type === 'barber:close') closeSession();
    });
    JrsI18n.onChange(function () { if (S.open) render(); });
})();
