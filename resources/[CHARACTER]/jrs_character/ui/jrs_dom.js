/* jrs_dom.js - tiny request helper for the jrs_character NUI.
 * Exposes only what the creator scripts call: $.post, $.get, $.ajax, $.param.
 * Requests return a small promise-like handle with done / fail / always / then /
 * catch / abort, built on fetch. Original code, no third-party content. */
(function (root) {
    'use strict';

    function encodeForm(data) {
        if (data === null || data === undefined) return '';
        if (typeof data === 'string') return data;
        var out = [];
        Object.keys(data).forEach(function (key) {
            var v = data[key];
            if (typeof v === 'function') v = v();
            if (v === null || v === undefined) v = '';
            out.push(encodeURIComponent(key) + '=' + encodeURIComponent(v).replace(/%20/g, '+'));
        });
        return out.join('&');
    }

    function makeHandle() {
        var state = 'pending';
        var result = null;
        var waiting = { done: [], fail: [], always: [] };
        var controller = (typeof AbortController === 'function') ? new AbortController() : null;
        var handle = {
            readyState: 0,
            status: 0,
            statusText: '',
            responseText: '',
            _signal: controller ? controller.signal : undefined,
            _settle: function (ok, args, info) {
                if (state !== 'pending') return;
                state = ok ? 'resolved' : 'rejected';
                result = args;
                handle.readyState = 4;
                if (info) {
                    handle.status = info.status || 0;
                    handle.statusText = info.statusText || '';
                    handle.responseText = info.responseText || '';
                }
                var list = (ok ? waiting.done : waiting.fail).concat(waiting.always);
                waiting = { done: [], fail: [], always: [] };
                list.forEach(function (fn) { try { fn.apply(handle, result); } catch (e) { setTimeout(function () { throw e; }); } });
            },
            abort: function (text) {
                if (controller) controller.abort();
                handle._settle(false, [handle, text || 'abort', 'abort'], null);
                return handle;
            }
        };

        function add(kind, fn) {
            if (typeof fn !== 'function') return handle;
            if (state === 'pending') waiting[kind].push(fn);
            else if (kind === 'always' || (kind === 'done' && state === 'resolved') || (kind === 'fail' && state === 'rejected')) {
                try { fn.apply(handle, result); } catch (e) { setTimeout(function () { throw e; }); }
            }
            return handle;
        }
        handle.done = function (fn) { return add('done', fn); };
        handle.fail = function (fn) { return add('fail', fn); };
        handle.always = function (fn) { return add('always', fn); };
        handle.then = function (onOk, onErr) {
            return new Promise(function (resolve, reject) {
                add('done', function (data) { resolve(data); });
                add('fail', function (_h, status, err) { reject(err || status); });
            }).then(onOk, onErr);
        };
        handle.catch = function (onErr) { return handle.then(undefined, onErr); };
        return handle;
    }

    function ajax(url, options) {
        if (typeof url === 'object') { options = url; url = options.url; }
        options = options || {};
        var method = String(options.method || options.type || 'GET').toUpperCase();
        var hasBody = method !== 'GET' && method !== 'HEAD';
        var target = String(url || '');
        var body;
        var headers = {};
        Object.keys(options.headers || {}).forEach(function (k) { headers[k] = options.headers[k]; });

        if (options.data !== undefined && options.data !== null) {
            var payload = (options.processData === false) ? options.data : encodeForm(options.data);
            if (hasBody) body = payload;
            else if (payload) target += (target.indexOf('?') < 0 ? '?' : '&') + payload;
        }
        if (hasBody && options.contentType !== false && (body !== undefined || options.contentType)) {
            headers['Content-Type'] = options.contentType || 'application/x-www-form-urlencoded; charset=UTF-8';
        }

        var handle = makeHandle();
        var timer = null;
        var timedOut = false;
        if (options.timeout > 0) {
            timer = setTimeout(function () {
                timedOut = true;
                handle._settle(false, [handle, 'timeout', 'timeout'], null);
                try { handle.abort('timeout'); } catch (_) { /* already settled */ }
            }, options.timeout);
        }

        fetch(target, { method: method, headers: headers, body: body, signal: handle._signal, credentials: 'same-origin' })
            .then(function (response) {
                return response.text().then(function (text) {
                    return { response: response, text: text };
                });
            })
            .then(function (got) {
                if (timer) clearTimeout(timer);
                var res = got.response;
                var info = { status: res.status, statusText: res.statusText, responseText: got.text };
                if (!res.ok) {
                    handle._settle(false, [handle, 'error', res.statusText], info);
                    return;
                }
                if (res.status === 204 || method === 'HEAD') {
                    handle._settle(true, [undefined, 'nocontent', handle], info);
                    return;
                }
                var kind = String(options.dataType || '').toLowerCase();
                var ctype = String(res.headers.get('Content-Type') || '').toLowerCase();
                if (!kind) kind = ctype.indexOf('json') >= 0 ? 'json' : 'text';
                var data = got.text;
                if (kind === 'json') {
                    try { data = got.text === '' ? null : JSON.parse(got.text); }
                    catch (err) { handle._settle(false, [handle, 'parsererror', err], info); return; }
                }
                handle._settle(true, [data, 'success', handle], info);
            })
            .catch(function (err) {
                if (timer) clearTimeout(timer);
                if (timedOut) return;
                handle._settle(false, [handle, (err && err.name === 'AbortError') ? 'abort' : 'error', err], null);
            });
        return handle;
    }

    function send(method) {
        return function (url, data, success, dataType) {
            if (typeof data === 'function') { dataType = dataType || success; success = data; data = undefined; }
            var h = ajax({ url: url, method: method, data: data, dataType: dataType });
            if (typeof success === 'function') h.done(success);
            return h;
        };
    }

    var api = { ajax: ajax, post: send('POST'), get: send('GET'), param: encodeForm };
    root.$ = api;
    root.jrsDom = api;
})(window);
