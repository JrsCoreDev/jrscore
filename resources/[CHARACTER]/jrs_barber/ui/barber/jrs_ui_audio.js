/* jrs_barber UI sound layer: generic menu sounds only. */
(function () {
    if (window.JrsUiSound) return;
    var base = new URL('./sounds/', document.baseURI).href;
    var defs = {
        open: ['menu_open.mp3', 0.36],
        close: ['menu_close.mp3', 0.34],
        selected: ['selected.mp3', 0.24]
    };
    var pool = {};
    Object.keys(defs).forEach(function (name) {
        var a = new Audio(base + defs[name][0]);
        a.preload = 'auto';
        a.volume = defs[name][1];
        pool[name] = a;
    });
    var lastAt = 0;
    function play(name) {
        var proto = pool[name];
        if (!proto) return;
        try {
            var a = proto.cloneNode(true);
            a.volume = proto.volume;
            var p = a.play();
            if (p && p.catch) p.catch(function () {});
        } catch (e) { /* audio is optional */ }
    }
    window.JrsUiSound = { play: play };
    window.addEventListener('message', function (ev) {
        var type = ev && ev.data && ev.data.type;
        if (type === 'barber:open') play('open');
        else if (type === 'barber:close') play('close');
    });
    document.addEventListener('click', function (ev) {
        if (!ev.target.closest || !ev.target.closest('button')) return;
        var now = performance.now();
        if (now - lastAt < 42) return;
        lastAt = now;
        play('selected');
    }, true);
})();
