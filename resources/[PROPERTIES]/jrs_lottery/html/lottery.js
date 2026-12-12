(() => {
  'use strict';
  const panel = document.getElementById('lottery');
  const buttons = [...document.querySelectorAll('[data-action]')];
  let session = null, data = null, posting = false, interacted = false;
  const post = (name, payload = {}) => fetch(`https://${typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'jrs_lottery'}/${name}`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(payload)
  }).then(response => response.json());
  const controls = () => {
    for (const button of buttons) {
      const payment = button.dataset.action === 'buy' || button.dataset.action === 'claim';
      button.disabled = payment && (!data?.ready || data.busy || posting);
    }
  };
  function render(message, opening) {
    const fresh = session !== message.session;
    if (!opening && (panel.hidden || fresh)) return;
    if (fresh) { posting = false; interacted = false; }
    session = message.session; data = message;
    document.documentElement.lang = message.language || 'en';
    document.documentElement.dir = message.rtl ? 'rtl' : 'ltr';
    document.getElementById('title').textContent = message.title || 'Lottery';
    document.getElementById('station').textContent = message.station || '';
    document.getElementById('status').textContent = message.status || '';
    document.getElementById('close-icon').setAttribute('aria-label', message.buttons?.close || 'Close');
    for (const key of ['jackpot', 'timer', 'tickets', 'winnings']) document.getElementById(key).textContent = message.stats?.[key] || '';
    for (const button of buttons) button.textContent = message.buttons?.[button.dataset.action] || button.dataset.action;
    panel.hidden = false; controls();
    if (!interacted && message.ready && !message.busy) { buttons[0].focus({ preventScroll: true }); interacted = true; }
  }
  async function action(name) {
    if (session === null || panel.hidden) return;
    const payment = name === 'buy' || name === 'claim';
    if (payment && (posting || !data?.ready || data.busy)) return;
    const requestedSession = session;
    if (name === 'close') { panel.hidden = true; data = null; }
    if (payment) { posting = true; controls(); }
    try { await post('lotteryAction', { action: name, session: requestedSession }); }
    catch { /* The client lifecycle owns visibility and focus. */ }
    finally { if (session === requestedSession) { posting = false; controls(); } }
  }
  for (const button of buttons) button.addEventListener('click', () => { interacted = true; action(button.dataset.action); });
  document.getElementById('close-icon').addEventListener('click', () => action('close'));
  document.addEventListener('keydown', event => {
    if (panel.hidden) return;
    if (event.key === 'Escape' || event.key === 'Backspace') { event.preventDefault(); action('close'); return; }
    if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
      event.preventDefault(); interacted = true;
      const available = buttons.filter(button => !button.disabled);
      let index = available.indexOf(document.activeElement);
      index = (index + (event.key === 'ArrowDown' ? 1 : -1) + available.length) % available.length;
      available[index]?.focus();
    }
  });
  window.addEventListener('message', event => {
    const message = event.data || {};
    if (message.action === 'lottery:close') { panel.hidden = true; session = null; data = null; posting = false; return; }
    if (message.action === 'lottery:open') render(message, true);
    else if (message.action === 'lottery:update') render(message, false);
  });
  post('lotteryReady').catch(() => {});
})();
