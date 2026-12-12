(() => {
  const modules = {
    input: document.getElementById('jrsInputModule'),
    menu: document.getElementById('jrsMenuModule'),
    notify: document.getElementById('jrsNotifyModule')
  };

  function visible(frame, enabled, interactive) {
    if (!frame) return;
    frame.style.visibility = enabled ? 'visible' : 'hidden';
    frame.style.pointerEvents = interactive && enabled ? 'auto' : 'none';
  }

  /** Forward a message to every loaded module iframe */
  function broadcastToModules(msg) {
    Object.values(modules).forEach(function(frame) {
      if (frame && frame.contentWindow) {
        try { frame.contentWindow.postMessage(msg, '*'); } catch (e) {}
      }
    });
  }

  window.addEventListener('message', (event) => {
    const data = event.data;
    if (!data || typeof data !== 'object') return;
    if (data.action === 'jrsPad') {
      broadcastToModules(data);
      return;
    }


    // Forward language changes so iframes can translate data-i18n elements
    if (data.type === 'jrsLanguage' || data.action === 'jrsLanguage') {
      broadcastToModules(data);
      return;
    }

    if (!data.__jrsModule) return;
    const name = String(data.__jrsModule);
    const frame = modules[name];
    if (!frame || !frame.contentWindow) return;
    const payload = data.payload || {};

    if (name === 'input') {
      const opening = (payload.type === 'open_inputs' || payload.type === 'open_answer') && payload.status !== false;
      const closing = (payload.type === 'open_inputs' || payload.type === 'open_answer') && payload.status === false;
      if (opening) visible(frame, true, true);
      if (closing) visible(frame, false, false);
    } else if (name === 'menu') {
      visible(frame, true, false);
    } else if (name === 'notify') {
      visible(frame, true, false);
    }

    frame.contentWindow.postMessage(payload, '*');
  });
})();
