(function() {
    var layout =
        '<div id="panel_{{_ns}}_{{_id}}" class="j-panel{{#align}} pos-{{align}}{{/align}}">' +
            '<div class="j-top"><span>{{{title}}}</span></div>' +
            '<div class="j-sub">{{{subtext}}}</div>' +
            '<div class="j-body">' +
            '<div class="j-line"></div>' +
            '{{#elements}}' +
            '<div class="j-row {{#selected}}on{{/selected}} {{#isSlider}}toggler{{/isSlider}}">' +
                '<div class="j-name">{{{label}}}</div>' +
                '<div class="j-opt">{{#isSlider}}' +
                    '<i class="fas fa-chevron-left"></i>' +
                    '<span class="j-val">{{{sliderLabel}}}</span>' +
                    '<i class="fas fa-chevron-right"></i>' +
                '{{/isSlider}}</div>' +
            '</div>' +
            '{{/elements}}' +
            '</div>' +
            '<div class="j-base"></div>' +
            '{{#elements}}' +
            '{{#selected}}' +
            '<div class="j-idx">{{{list_id}}}/{{{list_max}}}</div><br>' +
            '<div class="j-sub">{{{desc}}}</div>' +
            '{{/selected}}' +
            '{{/elements}}<br>' +
        '</div>';

    var UI = {};
    UI.res = 'jrs_core';
    UI.pool = {};
    UI.stack = [];
    UI.cursor = {};

    UI.attach = function(ns, id, data) {
        if (!UI.pool[ns]) {
            UI.pool[ns] = {};
        }

        if (UI.pool[ns][id]) {
            UI.detach(ns, id);
        }

        if (!UI.cursor[ns]) {
            UI.cursor[ns] = {};
        }

        for (var i = 0; i < data.elements.length; i++) {
            if (typeof data.elements[i].type === 'undefined') {
                data.elements[i].type = 'default';
            }
        }

        data._ns = ns;
        data._id = id;
        data._index = UI.stack.length;

        for (var i = 0; i < data.elements.length; i++) {
            data.elements[i]._ns = ns;
            data.elements[i]._id = id;
        }

        UI.pool[ns][id] = data;
        UI.cursor[ns][id] = 0;

        for (var i = 0; i < data.elements.length; i++) {
            if (data.elements[i].selected) {
                UI.cursor[ns][id] = i;
            } else {
                data.elements[i].selected = false;
            }
        }

        UI.stack.push({ ns: ns, id: id });

        UI.draw();
        var el = $('#panel_' + ns + '_' + id).find('.j-row.on')[0];
        if (el) el.scrollIntoView();
    };

    UI.detach = function(ns, id) {
        delete UI.pool[ns][id];

        for (var i = 0; i < UI.stack.length; i++) {
            if (UI.stack[i].ns === ns && UI.stack[i].id === id) {
                UI.stack.splice(i, 1);
                break;
            }
        }

        UI.draw();
    };

    UI.draw = function() {
        var root = document.getElementById('menus');
        var top = UI.active();
        root.innerHTML = '';

        $(root).hide();

        for (var ns in UI.pool) {
            for (var id in UI.pool[ns]) {
                var raw = UI.pool[ns][id];
                var view = JSON.parse(JSON.stringify(raw));

                for (var i = 0; i < raw.elements.length; i++) {
                    var e = view.elements[i];

                    switch (e.type) {
                        case 'default':
                            e.list_id = i + 1;
                            e.list_max = raw.elements.length;
                            break;

                        case 'slider':
                            e.isSlider = true;
                            e.list_id = i + 1;
                            e.list_max = raw.elements.length;
                            e.sliderLabel = (typeof e.options === 'undefined') ? e.value : e.options[e.value];
                            break;

                        default:
                            e.list_id = i + 1;
                            e.list_max = raw.elements.length;
                            break;
                    }

                    if (i === UI.cursor[ns][id]) {
                        e.selected = true;
                    }
                }

                var node = $(Mustache.render(layout, view))[0];
                $(node).hide();
                root.appendChild(node);
            }
        }

        if (typeof top !== 'undefined') {
            $('#panel_' + top.ns + '_' + top.id).show();
        }

        $(root).show();
    };

    UI.confirm = function(ns, id, data) {
        $.post('https://' + UI.res + '/jrs:select', JSON.stringify({
            _ns: ns,
            _id: id,
            current: data,
            elements: UI.pool[ns][id].elements
        }));
    };

    UI.dismiss = function(ns, id) {
        $.post('https://' + UI.res + '/jrs:back', JSON.stringify({
            _ns: ns,
            _id: id
        }));
    };

    UI.sync = function(ns, id, data) {
        $.post('https://' + UI.res + '/jrs:sync', JSON.stringify({
            _ns: ns,
            _id: id,
            current: data,
            elements: UI.pool[ns][id].elements
        }));
    };


    UI.active = function() {
        return UI.stack[UI.stack.length - 1];
    };

    window.handleEvent = function(msg) {
        switch (msg.ac) {

            case 'open':
                UI.attach(msg.ns, msg.id, msg.dt);
                break;

            case 'close':
                UI.detach(msg.ns, msg.id);
                break;

            case 'key':
                switch (msg.key) {

                    case 'ENTER': {
                        var top = UI.active();
                        if (typeof top === 'undefined') break;

                        var menu = UI.pool[top.ns][top.id];
                        var pos = UI.cursor[top.ns][top.id];
                        var el = menu.elements[pos];

                        if (menu.elements.length > 0) {
                            UI.confirm(top.ns, top.id, el);
                        }
                        break;
                    }

                    case 'BACKSPACE': {
                        var top = UI.active();
                        if (typeof top !== 'undefined') {
                            UI.dismiss(top.ns, top.id);
                        }
                        break;
                    }

                    case 'TOP': {
                        var top = UI.active();
                        if (typeof top === 'undefined') break;

                        var menu = UI.pool[top.ns][top.id];
                        var pos = UI.cursor[top.ns][top.id];

                        if (pos > 0) {
                            UI.cursor[top.ns][top.id]--;
                        } else {
                            UI.cursor[top.ns][top.id] = menu.elements.length - 1;
                        }

                        var el = menu.elements[UI.cursor[top.ns][top.id]];

                        for (var i = 0; i < menu.elements.length; i++) {
                            menu.elements[i].selected = (i === UI.cursor[top.ns][top.id]);
                        }

                        UI.sync(top.ns, top.id, el);
                        UI.draw();
                        $.post('https://' + UI.res + '/jrs:sfx');

                        var sel = $('#panel_' + top.ns + '_' + top.id).find('.j-row.on')[0];
                        if (sel) sel.scrollIntoView();
                        break;
                    }

                    case 'DOWN': {
                        var top = UI.active();
                        if (typeof top === 'undefined') break;

                        var menu = UI.pool[top.ns][top.id];
                        var pos = UI.cursor[top.ns][top.id];
                        var len = menu.elements.length;

                        if (pos < len - 1) {
                            UI.cursor[top.ns][top.id]++;
                        } else {
                            UI.cursor[top.ns][top.id] = 0;
                        }

                        var el = menu.elements[UI.cursor[top.ns][top.id]];

                        for (var i = 0; i < menu.elements.length; i++) {
                            menu.elements[i].selected = (i === UI.cursor[top.ns][top.id]);
                        }

                        UI.sync(top.ns, top.id, el);
                        UI.draw();
                        $.post('https://' + UI.res + '/jrs:sfx');

                        var sel = $('#panel_' + top.ns + '_' + top.id).find('.j-row.on')[0];
                        if (sel) sel.scrollIntoView();
                        break;
                    }

                    case 'LEFT': {
                        var top = UI.active();
                        if (typeof top === 'undefined') break;

                        var menu = UI.pool[top.ns][top.id];
                        var pos = UI.cursor[top.ns][top.id];
                        var el = menu.elements[pos];

                        if (el.type === 'slider') {
                            var min = (typeof el.min === 'undefined') ? 0 : el.min;
                            if (el.value > min) {
                                if (typeof el.hop !== 'undefined') {
                                    el.value = el.value - el.hop;
                                    if (el.value < min) el.value = min;
                                } else {
                                    el.value--;
                                }
                                UI.sync(top.ns, top.id, el);
                            }
                            UI.draw();
                        }

                        var sel = $('#panel_' + top.ns + '_' + top.id).find('.j-row.on')[0];
                        if (sel) sel.scrollIntoView();
                        break;
                    }

                    case 'RIGHT': {
                        var top = UI.active();
                        if (typeof top === 'undefined') break;

                        var menu = UI.pool[top.ns][top.id];
                        var pos = UI.cursor[top.ns][top.id];
                        var el = menu.elements[pos];

                        if (el.type === 'slider') {
                            if (typeof el.options !== 'undefined' && el.value < el.options.length - 1) {
                                el.value++;
                                UI.sync(top.ns, top.id, el);
                            }

                            if (typeof el.max !== 'undefined' && el.value < el.max) {
                                if (typeof el.hop !== 'undefined') {
                                    var min = (typeof el.min === 'undefined') ? 0 : el.min;
                                    if (min > 0 && min === el.value) {
                                        el.value = 0;
                                    }
                                    el.value = el.value + el.hop;
                                    if (el.value > el.max) el.value = el.max;
                                } else {
                                    el.value++;
                                }
                                UI.sync(top.ns, top.id, el);
                            }

                            UI.draw();
                        }

                        var sel = $('#panel_' + top.ns + '_' + top.id).find('.j-row.on')[0];
                        if (sel) sel.scrollIntoView();
                        break;
                    }
                }
                break;
        }
    };

    window.onload = function() {
        window.addEventListener('message', function(e) {
            handleEvent(e.data);
        });

    };

})();
