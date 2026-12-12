let creatorDebugEnabled = false;
const creatorDebugLog = (...args) => { if (creatorDebugEnabled) console.log(...args); };

let pinElem = []; // creator body regions (placeElem): rendered as region rows, no coordinates used
let pinPerso = [];

let globalMenuStructure = {
    CharacterSex: true,
    CharacterLore: true,
    CharacterNickname: true,
    CharacterBirthday: true,
    playAsAPed: false,
    EditPed: false
};

let userPed = false;
let userSex = "Male";
let isSecondChanceMode = false;


let EditorElem = [];
let pedsList = [];
let categories = [];
let items = [];
let currentOutfitMode = null;
let clothingPinData = [];
let clothingGroupOpen = false;
let barberPinData = [];
let barberGroupOpen = false;
let currentInlineContextData = null;


// NUI reliability layer: keep only the newest value for fast-changing controls.
// This prevents slider/matrix spam from applying stale values after a newer choice.
const creatorNuiLatestChannels = new Map();

// HTML escaping for every string that comes from the game client (item,
// category and slider names, image paths). Used wherever markup is built from
// payload data so a name can never inject elements or attributes.
function creatorEscapeHtml(value) {
    return String(value === undefined || value === null ? '' : value)
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;')
        .replace(/'/g, '&#39;');
}

function creatorEscapeAttr(value) {
    return creatorEscapeHtml(value);
}

// Numbers that end up in attributes: always a finite number inside bounds.
function creatorNum(value, fallback = 0, min = -1000000, max = 1000000) {
    const n = Number(value);
    if (!Number.isFinite(n)) return fallback;
    return Math.max(min, Math.min(max, n));
}

function creatorPost(endpoint, payload = {}, onResponse) {
    const endpointName = String(endpoint || '');
    const longRequest = new Set(['spawnCharacter', 'createNewChar', 'PlaySelectedChar']);
    // Saving a character edit has no time limit; the UI waits for Lua's answer.
    const timeout = endpointName === 'SaveSecondChance' ? 0 : (longRequest.has(endpointName) ? 40000 : 10000);
    const request = $.ajax({
        url: `https://${GetParentResourceName()}/${endpointName}`,
        method: 'POST',
        data: JSON.stringify(payload || {}),
        contentType: 'application/json; charset=UTF-8',
        timeout
    });
    if (typeof onResponse === 'function') request.done(onResponse);
    return request;
}

// Chromium can finish loading after Lua has already tried to open the creator.
// Announce document readiness independently from any game message so Lua can
// queue/replay the first selector/creator presentation instead of losing it.
let characterNuiBootAcknowledged = false;
let characterNuiBootRetryTimer = null;

function announceCharacterNuiReady(delay = 0) {
    if (characterNuiBootAcknowledged) return;
    if (characterNuiBootRetryTimer) {
        window.clearTimeout(characterNuiBootRetryTimer);
        characterNuiBootRetryTimer = null;
    }

    characterNuiBootRetryTimer = window.setTimeout(() => {
        characterNuiBootRetryTimer = null;
        let request;
        try {
            request = creatorPost('characterNuiReady', {
                readyState: String(document.readyState || ''),
                timestamp: Date.now()
            }, response => {
                let result = response;
                if (typeof result === 'string') {
                    try { result = JSON.parse(result); } catch (_) { result = {}; }
                }
                if (!result || result.ok !== false) {
                    characterNuiBootAcknowledged = true;
                }
            });
        } catch (_) {
            announceCharacterNuiReady(400);
            return;
        }

        if (request && typeof request.always === 'function') {
            request.always(() => {
                if (!characterNuiBootAcknowledged) announceCharacterNuiReady(400);
            });
        } else if (!characterNuiBootAcknowledged) {
            announceCharacterNuiReady(400);
        }
    }, Math.max(0, Number(delay) || 0));
}

// Recover the native RedM cursor after alt-tab/front-end focus changes. The
// Lua side only honors this while the character UI explicitly owns NUI focus.
let characterFocusRecoveryTimer = null;
// Last time the player pressed the mouse inside the page. A click proves the
// cursor already works, and the recovery below toggles NUI focus off/on -
// doing that right after a click into a text field dropped the caret, so the
// next letters typed (W/A/S/D) drove the creator camera instead of the name.
let characterLastPointerDownAt = 0;
window.addEventListener('pointerdown', () => { characterLastPointerDownAt = Date.now(); }, true);

function isCreatorTextField(element) {
    if (!element || element === document.body) return false;
    if (element.isContentEditable) return true;
    if (element.tagName === 'TEXTAREA') return true;
    if (element.tagName !== 'INPUT') return false;
    const type = String(element.type || 'text').toLowerCase();
    return !['range', 'checkbox', 'radio', 'button', 'submit', 'reset', 'color', 'file', 'image'].includes(type);
}

function requestCharacterFocusRecovery(reason = 'browser-focus') {
    if (characterFocusRecoveryTimer) window.clearTimeout(characterFocusRecoveryTimer);
    characterFocusRecoveryTimer = window.setTimeout(() => {
        characterFocusRecoveryTimer = null;
        if (Date.now() - characterLastPointerDownAt < 600 || isCreatorTextField(document.activeElement)) return;
        try {
            creatorPost('characterFocusRecovery', { reason: String(reason || '') });
        } catch (_) {}
    }, 40);
}

window.addEventListener('focus', () => requestCharacterFocusRecovery('window-focus'));
document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible') {
        requestCharacterFocusRecovery('document-visible');
    }
});

const CREATOR_POST_DEBOUNCE_MS = 50;   // leading + trailing: a drag posts at most every 50 ms, the last value always goes out
function creatorPostLatest(channel, endpoint, payload = {}, onResponse) {
    const key = String(channel || endpoint);
    let state = creatorNuiLatestChannels.get(key);
    if (!state) {
        state = { inFlight: false, pending: null };
        creatorNuiLatestChannels.set(key, state);
    }

    state.pending = { endpoint, payload, onResponse };
    if (state.inFlight) return;

    const dispatch = () => {
        if (state.inFlight || !state.pending) return;
        const current = state.pending;
        state.pending = null;
        state.inFlight = true;

        let request;
        try {
            request = creatorPost(current.endpoint, current.payload, current.onResponse);
        } catch (_) {
            state.inFlight = false;
            if (state.pending) requestAnimationFrame(dispatch);
            return;
        }

        if (request && typeof request.always === 'function') {
            // A Lua callback that errors never answers, and the request then
            // sits until the 10s ajax timeout - every control on this channel
            // looked frozen for that long. Free the channel after 1.5s; a late
            // answer from the old request is harmless for latest-value posts.
            let released = false;
            let failsafe = null;
            const release = () => {
                if (released) return;
                released = true;
                if (failsafe) window.clearTimeout(failsafe);
                state.inFlight = false;
                // setTimeout, not requestAnimationFrame: CEF pauses rAF while
                // the NUI surface isn't painting, which parked the queue.
                if (state.pending) window.setTimeout(dispatch, 16);
            };
            failsafe = window.setTimeout(release, 1500);
            request.always(release);
        } else {
            // Fallback when the request handle has no always() method.
            window.setTimeout(() => {
                state.inFlight = false;
                if (state.pending) dispatch();
            }, 24);
        }
    };

    // Short trailing debounce (last value wins, same payload as before): a drag or a run of arrow
    // clicks on one control posts at most once per CREATOR_POST_DEBOUNCE_MS instead of once per event.
    if (state.timer) return;
    const nowMs = performance.now();
    if (!state.last || nowMs - state.last >= CREATOR_POST_DEBOUNCE_MS) { state.last = nowMs; dispatch(); }
    state.timer = window.setTimeout(() => { state.timer = null; state.last = performance.now(); dispatch(); }, CREATOR_POST_DEBOUNCE_MS);
}

function creatorLatestChannel(endpoint, payload = {}) {
    return [
        endpoint,
        payload.category ?? '',
        payload.elem ?? '',
        payload.ElementID ?? '',
        payload.matrixId ?? '',
        payload.advancedValue ?? '',
        payload.tintId ?? '',
        payload.cameraName ?? '',
        payload.action ?? ''
    ].join(':');
}

// A picker only posts when its integer value really changed (same payload shape as before). The memory is cleared whenever a list is rebuilt
// (menu open, reset, new item list) so a value the client no longer has can always be posted again.
const CREATOR_DEDUPE_ENDPOINTS = new Set(['globalAppearance', 'itemValue', 'varValue', 'tintValue', 'pedValue', 'SkinColourValue', 'EyeColourValue']);
const creatorLastPosted = new Map();
function creatorResetPostMemory() { creatorLastPosted.clear(); }

function creatorPostControl(endpoint, payload = {}, onResponse) {
    if (CREATOR_DEDUPE_ENDPOINTS.has(endpoint)) {
        const channel = creatorLatestChannel(endpoint, payload);
        const signature = JSON.stringify(payload);
        if (creatorLastPosted.get(channel) === signature) return;
        creatorLastPosted.set(channel, signature);
    }
    creatorPostLatest(creatorLatestChannel(endpoint, payload), endpoint, payload, onResponse);
}

function creatorPostAction(element, endpoint, payload = {}, onResponse) {
    if (!element || element.dataset.creatorBusy === '1') return null;
    element.dataset.creatorBusy = '1';
    element.classList.add('creator-action-busy');
    element.setAttribute('aria-disabled', 'true');

    const release = () => {
        element.dataset.creatorBusy = '0';
        element.classList.remove('creator-action-busy');
        element.removeAttribute('aria-disabled');
    };

    let request;
    try {
        request = creatorPost(endpoint, payload, onResponse);
    } catch (error) {
        release();
        throw error;
    }

    if (request && typeof request.always === 'function') {
        request.always(release);
    } else {
        window.setTimeout(release, 1000);
    }
    return request;
}

// Every creator panel is a tall side panel drawn from a 1920x1080 design, so
// the binding constraint is vertical room, not horizontal. Scaling by
// min(w/1920, h/1080) made 4:3 / 5:4 clients (1024x768, 1280x1024) shrink the
// whole UI to ~53% while a third of the screen height stayed empty. Width is
// still bounded, but against the width a single panel column actually needs.
const CREATOR_DESIGN_HEIGHT = 1080;
const CREATOR_DESIGN_WIDTH = 1280;
const CREATOR_MIN_SCALE = 0.75;
const CREATOR_MAX_SCALE = 2.0;

function updateCreatorViewportMetrics() {
    // The one scale system lives in ui_scale.js (window.JrsUi). It writes
    // --ui-scale / --ui-u / --ui-stage-* and the legacy --creator-* aliases.
    if (window.JrsUi && typeof window.JrsUi.apply === 'function') {
        window.JrsUi.apply();
    } else {
        // ui_scale.js missing: same math, minimal subset.
        const width = Math.max(1, window.innerWidth || 1920);
        const height = Math.max(1, window.innerHeight || 1080);
        const scale = Math.max(CREATOR_MIN_SCALE, Math.min(CREATOR_MAX_SCALE,
            Math.min(height / CREATOR_DESIGN_HEIGHT, width / CREATOR_DESIGN_WIDTH)));
        const root = document.documentElement;
        root.style.setProperty('--ui-scale', scale.toFixed(4));
        root.style.setProperty('--creator-scale', scale.toFixed(4));
        root.style.setProperty('--creator-layout-width', `${(width / scale).toFixed(2)}px`);
        root.style.setProperty('--creator-layout-height', `${(height / scale).toFixed(2)}px`);
    }
    updateCreatorRightColumnReserve();
}

// The camera strip now sits inside the main panel, so the right-hand Variation / Tint / Camera panels no longer
// need to dodge it. The variable is kept (always 0) because the CSS of those panels still reads it.
function updateCreatorRightColumnReserve() {
    document.documentElement.style.setProperty('--creator-right-reserved', '0px');
}

// CEF can report a stale innerWidth/innerHeight for a frame or two after the
// game resolution changes, so re-measure once the new size has settled.
let creatorViewportSettleTimer = null;
function scheduleCreatorViewportRemeasure() {
    updateCreatorViewportMetrics();
    if (creatorViewportSettleTimer) window.clearTimeout(creatorViewportSettleTimer);
    creatorViewportSettleTimer = window.setTimeout(() => {
        creatorViewportSettleTimer = null;
        updateCreatorViewportMetrics();
        window.requestAnimationFrame(updateCreatorViewportMetrics);
    }, 160);
}

updateCreatorViewportMetrics();
window.addEventListener('resize', scheduleCreatorViewportRemeasure, { passive: true });
window.addEventListener('load', scheduleCreatorViewportRemeasure, { passive: true });
window.visualViewport?.addEventListener('resize', scheduleCreatorViewportRemeasure, { passive: true });
window.visualViewport?.addEventListener('scroll', updateCreatorViewportMetrics, { passive: true });

// A size change moves the camera strip, so re-publish how much of the inline-end edge it takes.
if (window.JrsUi && typeof window.JrsUi.onChange === 'function') {
    window.JrsUi.onChange(() => {
        updateCreatorRightColumnReserve();
    });
}

// CEF does not always fire a window resize when the game resolution changes
// underneath the NUI surface, which would leave every panel scaled for the old
// screen. Watching the root element catches that case for free.
let lastCreatorViewportKey = `${Math.round(window.innerWidth)}x${Math.round(window.innerHeight)}`;

function creatorViewportChanged() {
    const key = `${Math.round(window.innerWidth)}x${Math.round(window.innerHeight)}`;
    if (key === lastCreatorViewportKey) return false;
    lastCreatorViewportKey = key;
    return true;
}

if (typeof ResizeObserver === 'function') {
    new ResizeObserver(() => {
        if (creatorViewportChanged()) scheduleCreatorViewportRemeasure();
    }).observe(document.documentElement);
}

// ResizeObserver and the resize event are both tied to the rendering lifecycle,
// which CEF suspends while the NUI surface is not being painted. A one-second
// size comparison is the only check that survives that, and it costs nothing.
window.setInterval(() => {
    if (creatorViewportChanged()) scheduleCreatorViewportRemeasure();
}, 1000);


// ===== Stable selection state + creator view controls =====
function creatorIdsEqual(a, b) {
    return String(a ?? '') === String(b ?? '');
}

function setCreatorStyleSelection(itemId) {
    document.querySelectorAll('.styleElem.selected').forEach(element => element.classList.remove('selected'));
    const selected = document.getElementById(`item_${itemId}`);
    if (selected) selected.classList.add('selected');
}

function setCreatorColourSelection(prefix, colours, value) {
    const selectedValue = String(value ?? '');
    (Array.isArray(colours) ? colours : []).forEach(colour => {
        const element = document.getElementById(`${prefix}${colour.id}`);
        if (!element) return;
        const active = String(colour.id) === selectedValue;
        element.classList.toggle('selected', active);
        element.setAttribute('aria-selected', active ? 'true' : 'false');
    });
}

function isCreatorElementVisible(id) {
    const element = document.getElementById(id);
    return !!element && !element.classList.contains('hidden');
}

let spawnBookOpen = false;
function dismissSpawnBook() {
    spawnBookOpen = false;
    document.getElementById('SpawnMenu')?.classList.add('hidden');
}

let creatorViewControlsFrame = null;
function scheduleCreatorViewControlsSync() {
    if (creatorViewControlsFrame !== null) return;
    creatorViewControlsFrame = window.requestAnimationFrame(() => {
        creatorViewControlsFrame = null;
        syncCreatorViewControls();
    });
}

function creatorHasActiveEditTarget() {
    return isCreatorElementVisible('BodyPartsMenu') ||
        isCreatorElementVisible('CharactersMenu') ||
        isCreatorElementVisible('GlobalCharacterMenu') ||
        isCreatorElementVisible('EditorMenu') ||
        isCreatorElementVisible('PedSelectionMenu') ||
        isCreatorElementVisible('OutfitMenu') ||
        isCreatorElementVisible('VariationSettings') ||
        isCreatorElementVisible('TintSettings') ||
        isCreatorElementVisible('CameraSettings');
}

// Where the shared camera strip is mounted for the visible screen: the "Camera" tab of the appearance panel, or the
// collapsible Camera fold of the editor / ped / outfit panels. The identity step has no camera (the form is all typing).
function creatorCameraSlot() {
    if (isCreatorElementVisible('GlobalCharacterMenu')) return document.getElementById('cxCameraBox');
    const menus = [['EditorMenu', 'EditorMenuContent'], ['PedSelectionMenu', 'PedSelectionMenuContent'], ['OutfitMenu', 'OutfitMenuContent']];
    for (const [menu, content] of menus) {
        if (isCreatorElementVisible(menu)) return document.querySelector(`#${content} .cx-camera-slot`);
    }
    return null;
}

function syncCreatorViewControls() {
    const controls = document.getElementById('CreatorPlayerControls');
    if (!controls) return;

    const editing = creatorHasActiveEditTarget();
    // The spawn book that Lua explicitly opened (openSpawnMenu) is never force-hidden here, so the order of
    // hideBodyPartsMenu / openSpawnMenu does not matter. Showing a creator screen again closes it (dismissSpawnBook).
    if (editing && !spawnBookOpen) {
        document.getElementById('SpawnMenu')?.classList.add('hidden');
    }
    // The camera strip lives INSIDE the panel of the current screen (no floating widget around the ped).
    const slot = editing ? creatorCameraSlot() : null;
    if (slot) {
        if (controls.parentElement !== slot) slot.appendChild(controls);
        slot.setAttribute('data-caption', JrsI18n.t('cx.camera.title', 'Camera'));
        controls.classList.remove('hidden');
    } else {
        controls.classList.add('hidden');
    }
    updateCreatorRightColumnReserve();
}

function sendCreatorViewAction(action, extra = {}) {
    creatorPostControl('creatorViewControl', Object.assign({ action: String(action || '') }, extra || {}));
}

function bindCreatorViewControls() {
    const controls = document.getElementById('CreatorPlayerControls');
    if (!controls || controls.dataset.bound === '1') return;
    controls.dataset.bound = '1';

    // Only continuous adjustments auto-repeat while held. Up/Down/Center step
    // the camera to a preset with a 1s interpolation - repeating those every
    // 55ms restarted the interpolation mid-flight and left the camera fighting
    // itself, which read as the creator locking up.
    const REPEATABLE_VIEW_ACTIONS = new Set(['rotateLeft', 'rotateRight', 'panLeft', 'panRight', 'zoomIn', 'zoomOut']);
    // Hard cap on a single hold. CEF inside RedM sometimes never delivers the
    // pointerup (focus flicker, cursor leaving the NUI surface), and without a
    // cap the interval kept rotating/zooming forever.
    const HOLD_MAX_MS = 6000;

    let holdDelay = null;
    let holdInterval = null;
    let holdStartedAt = 0;
    let holdButton = null;
    const stopHold = () => {
        if (holdDelay) window.clearTimeout(holdDelay);
        if (holdInterval) window.clearInterval(holdInterval);
        holdDelay = null;
        holdInterval = null;
        holdStartedAt = 0;
        if (holdButton) holdButton.classList.remove('is-held');
        holdButton = null;
    };

    controls.querySelectorAll('[data-view-action]').forEach(button => {
        const action = button.dataset.viewAction;
        const repeatable = REPEATABLE_VIEW_ACTIONS.has(action);

        button.addEventListener('pointerdown', event => {
            event.preventDefault();
            event.stopPropagation();
            stopHold();
            if (event.button !== undefined && event.button !== 0) return;
            sendCreatorViewAction(action);
            if (!repeatable) return;
            try { button.setPointerCapture(event.pointerId); } catch (_) {}
            holdButton = button;
            button.classList.add('is-held');
            holdStartedAt = Date.now();
            holdDelay = window.setTimeout(() => {
                holdDelay = null;
                holdInterval = window.setInterval(() => {
                    if (!holdStartedAt || Date.now() - holdStartedAt > HOLD_MAX_MS ||
                        controls.classList.contains('hidden') || document.visibilityState === 'hidden') {
                        stopHold();
                        return;
                    }
                    sendCreatorViewAction(action);
                }, 55);
            }, 220);
        });
        button.addEventListener('pointermove', event => {
            // Mouse button already released but the pointerup was lost.
            if (holdButton === button && event.buttons === 0) stopHold();
        });
        button.addEventListener('click', event => {
            event.preventDefault();
            event.stopPropagation();
            if (event.detail === 0) {
                // Keyboard activation (Enter / Space) never fires pointerdown.
                sendCreatorViewAction(action);
            }
        });
        button.addEventListener('pointerup', stopHold);
        button.addEventListener('pointercancel', stopHold);
        button.addEventListener('lostpointercapture', stopHold);
        button.addEventListener('pointerleave', stopHold);
    });

    controls.querySelectorAll('[data-view-focus]').forEach(button => {
        const target = String(button.dataset.viewFocus || '').trim();
        if (!target) return;
        button.addEventListener('pointerdown', event => {
            event.preventDefault();
            event.stopPropagation();
            stopHold();
            sendCreatorViewAction('focus', { target });
        });
        button.addEventListener('click', event => {
            event.preventDefault();
            event.stopPropagation();
            if (event.detail === 0) sendCreatorViewAction('focus', { target });
        });
    });

    window.addEventListener('pointerup', stopHold, { passive: true });
    window.addEventListener('mouseup', stopHold, { passive: true });
    window.addEventListener('blur', stopHold);
    document.addEventListener('visibilitychange', stopHold);
    controls.addEventListener('wheel', event => {
        event.preventDefault();
        event.stopPropagation();
        sendCreatorViewAction(event.deltaY < 0 ? 'zoomIn' : 'zoomOut');
    }, { passive: false });

}

let globalAppearanceMenu = [];
let eyeAppearanceMenu = [];
// Eye colours shown inside the Edit Appearance panel (Global Settings).
// Separate from eyeAppearanceMenu, which drives the contextual eyes panel that
// only opens from the face pin.
let eyeGlobalColours = [];
let skinAppearanceMenu = [];

// Height slider -> centimetres. Same formula as JRSHeightToCm in client.lua:
//   scale = min + (slider / 100) * (max - min);  cm = round(baseCm * scale)
function creatorHeightCm(value) {
    const entry = (globalAppearanceMenu || []).find(e => e && e.id === 'height') || {};
    const min = Number.isFinite(Number(entry.heightMin)) ? Number(entry.heightMin) : 0.95;
    const max = Number.isFinite(Number(entry.heightMax)) ? Number(entry.heightMax) : 1.05;
    const baseCm = Number(entry.heightBaseCm) > 0 ? Number(entry.heightBaseCm) : 180;
    const slider = Math.max(0, Math.min(100, Number(value) || 0));
    return Math.round(baseCm * (min + (slider / 100) * (max - min)));
}

function formatBodyOrStyleValue(id, value) {
    if (id === 'height') {
        return `${creatorHeightCm(value)} ${JrsI18n.t("character_height_cm", "cm")}`;
    }
    const valNum = parseInt(value) || 0;
    if ((id === 'bodies_upper' || id === 'bodies_lower' || id === 'upper' || id === 'legs') && valNum === 0) {
        if (id === 'bodies_upper' || id === 'upper') {
            return (window.JrsI18n && typeof window.JrsI18n.t === 'function')
                ? JrsI18n.t("character_body_upper_erased", (globalThis.JRS_AR.text_698f1eb4ae340a60))
                : "Erased / Hidden";
        } else {
            return (window.JrsI18n && typeof window.JrsI18n.t === 'function')
                ? JrsI18n.t("character_body_lower_erased", (globalThis.JRS_AR.text_066f8637a8391f50))
                : "Erased / Hidden";
        }
    }
    return `${JrsI18n.t("character_style", "Style")} ${value}`;
}
let spawnLocationList = [];
let spawnBookConfig = {};
let actualLocationIndex = 0;


///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
//                                      GLOBAL ELEMENTS                                              //
///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////



////////////////////////// ELEMENT EDITOR MENU //////////////////////////

// Show menu for editor of selected element
function showElementEditorMenu() {

    createEditorMenu();
    const editorMenu = document.getElementById('EditorMenu');
    editorMenu.classList.remove('hidden');

    // Camera focus is handled automatically by Lua for the selected body part.
    const cameraMenu = document.getElementById('CameraSettings');
    if (cameraMenu) cameraMenu.classList.add('hidden');
}

function hideElementEditorMenu() {
    const editorMenu = document.getElementById('EditorMenu');
    editorMenu.classList.add('hidden');

    const editorContainer = document.getElementById('EditorMenuElemList');
    editorContainer.innerHTML = '';

    //CAM
    const cameraMenu = document.getElementById('CameraSettings');
    cameraMenu.classList.add('hidden');
}

// Show menu for body parts
function showBodyPartsMenu() {
    dismissSpawnBook();

    resetCreatorPinMenus();
    const bodyPartsMenu = document.getElementById('BodyPartsMenu');
    bodyPartsMenu.classList.remove('hidden');
    scheduleCreatorViewControlsSync();
}

function hideBodyPartsMenu() {

    resetCreatorPinMenus();
    const bodyPartsMenu = document.getElementById('BodyPartsMenu');
    bodyPartsMenu.classList.add('hidden');
    scheduleCreatorViewControlsSync();
}

//Global Character Menu
function showCharGlobalMenu() {
    dismissSpawnBook();
    const charGlobalMenu = document.getElementById('CharactersMenu');
    if (charGlobalMenu) charGlobalMenu.classList.remove('hidden');
    scheduleCreatorViewControlsSync();
}

function hideCharGlobalMenu() {
    const charGlobalMenu = document.getElementById('CharactersMenu');
    if (charGlobalMenu) charGlobalMenu.classList.add('hidden');
    scheduleCreatorViewControlsSync();
}


//Ped list menu
function showPedListMenu() {
    const pedListMenu = document.getElementById('PedSelectionMenu');
    pedListMenu.classList.remove('hidden');
    loadPeds();
}

function hidePedListMenu() {
    const pedListMenu = document.getElementById('PedSelectionMenu');
    pedListMenu.classList.add('hidden');
}

////////////////////////// OUTFIT MENU (MODIFICATION / CREATION) //////////////////////////

// Show and Hide Job Menu
function showOutfitMenu() {
    const outfitMenu = document.getElementById('OutfitMenu');
    const categoriesContainer = document.getElementById('Categories');
    const clothingBodySelector = document.getElementById('ClothingBodySelector');
    const barberBodySelector = document.getElementById('BarberBodySelector');
    const selectedSection = document.getElementById('SelectedOutfitSection');
    const cameraMenu = document.getElementById('CameraSettings');

    outfitMenu.classList.remove('hidden');
    outfitMenu.classList.remove('clothing-body-mode', 'barber-body-mode');
    if (cameraMenu) cameraMenu.classList.add('hidden');
    if (clothingBodySelector) clothingBodySelector.classList.add('hidden');
    if (barberBodySelector) barberBodySelector.classList.add('hidden');

    currentSelectedCategorie = null;
    currentSelectedItem = null;
    hideContextualMenu();
    loadItems();

    if (selectedSection) selectedSection.classList.add('hidden');
    if (clothingBodySelector) clothingBodySelector.classList.add('hidden');
    if (barberBodySelector) barberBodySelector.classList.add('hidden');
    if (categoriesContainer) categoriesContainer.classList.remove('hidden');
    loadCategories();

    if (currentOutfitMode === 'clothing' || currentOutfitMode === 'barber') {
        outfitMenu.classList.add('cx-groups');
        const modeClothing = currentOutfitMode === 'clothing';
        const rowsHost = document.getElementById(modeClothing ? 'clothingPinContainer' : 'barberPinContainer');
        if (rowsHost) rowsHost.textContent = '';
        clothingGroupOpen = false; barberGroupOpen = false;
        renderGroupRows(currentOutfitMode, null);
        if (modeClothing) returnToClothingBodyAreas(); else returnToBarberBodyAreas();
    }

    const backButton = document.getElementById('CancelOutfit');
    if (backButton) backButton.textContent = JrsI18n.t("character_back", "Back");
    scheduleCreatorViewControlsSync();
}

// Hide Outfit Menu
function hideOutfitMenu() {
    const outfitMenu = document.getElementById('OutfitMenu');
    const cameraMenu = document.getElementById('CameraSettings');
    const clothingBodySelector = document.getElementById('ClothingBodySelector');
    const barberBodySelector = document.getElementById('BarberBodySelector');
    const selectedSection = document.getElementById('SelectedOutfitSection');
    outfitMenu.classList.add('hidden');
    outfitMenu.classList.remove('clothing-body-mode', 'barber-body-mode', 'cx-groups');
    if (cameraMenu) cameraMenu.classList.add('hidden');
    if (clothingBodySelector) clothingBodySelector.classList.add('hidden');
    if (barberBodySelector) barberBodySelector.classList.add('hidden');
    if (selectedSection) selectedSection.classList.add('hidden');

    const categoriesContainer = document.getElementById('Categories');
    categoriesContainer.innerHTML = '';
    categoriesContainer.classList.remove('hidden');

    const clothingPins = document.getElementById('clothingPinContainer');
    if (clothingPins) clothingPins.innerHTML = '';
    clothingPinData = [];
    clothingGroupOpen = false;

    const barberPins = document.getElementById('barberPinContainer');
    if (barberPins) barberPins.innerHTML = '';
    barberPinData = [];
    barberGroupOpen = false;

    const itemsContainer = document.getElementById('StyleProperties');
    itemsContainer.innerHTML = '';

    hideContextualMenu();

    // The integrated creator does not use the legacy CreateOutfit button.
    const createOutfitButton = document.getElementById('CreateOutfit');
    if (createOutfitButton) {
        createOutfitButton.textContent = ((window.JrsI18n && typeof window.JrsI18n.t === 'function') ? window.JrsI18n.t('outfit.saveOutfit', 'Save') : 'Save') + ' - $0.00';
    }
    currentOutfitMode = null;
    scheduleCreatorViewControlsSync();
}

function requestAutomaticOutfitCamera(category, group) {
    $.post(`https://${GetParentResourceName()}/focusOutfitCategory`, JSON.stringify({
        mode: currentOutfitMode,
        category: category || group,
        group: group || category
    }));
}

function selectClothingBodyGroup(groupId) {
    const category = categories.find(entry => String(entry.id) === String(groupId));
    if (!category) return;

    currentSelectedCategorie = category.id;
    currentSelectedItem = null;
    clothingGroupOpen = true;
    changeCategory(category.id);
    hideContextualMenu();

    const clothingBodySelector = document.getElementById('ClothingBodySelector');
    if (clothingBodySelector) clothingBodySelector.classList.add('hidden');
    const backButton = document.getElementById('CancelOutfit');
    if (backButton) backButton.textContent = JrsI18n.t("character_back_to_clothing_areas", "Back to Clothing Areas");

    const selectedSection = document.getElementById('SelectedOutfitSection');
    if (selectedSection) {
        selectedSection.textContent = category.name || category.id;
        selectedSection.classList.remove('hidden');
    }

    document.querySelectorAll('.cx-group-row').forEach(pin => {
        pin.classList.toggle('selected', String(pin.dataset.group) === String(category.id));
    });
    document.querySelectorAll('.styleElem').forEach(item => item.classList.remove('selected'));
    requestAutomaticOutfitCamera(category.id, category.id);
    scheduleCreatorViewControlsSync();
}

function returnToClothingBodyAreas() {
    clothingGroupOpen = false;
    currentSelectedCategorie = null;
    currentSelectedItem = null;
    hideContextualMenu();

    document.querySelectorAll('#StyleProperties .styleElem').forEach(item => {
        item.classList.add('hidden');
        item.classList.remove('selected');
    });
    document.querySelectorAll('#clothingPinContainer .cx-group-row').forEach(pin => pin.classList.remove('selected'));

    const selectedSection = document.getElementById('SelectedOutfitSection');
    if (selectedSection) {
        selectedSection.textContent = JrsI18n.t("character_select_a_clothing_area", "Select a clothing area");
        selectedSection.classList.remove('hidden');
    }
    const selector = document.getElementById('ClothingBodySelector');
    if (selector) selector.classList.remove('hidden');
    const backButton = document.getElementById('CancelOutfit');
    if (backButton) backButton.textContent = JrsI18n.t("character_back", "Back");
    requestAutomaticOutfitCamera(null, null);
    scheduleCreatorViewControlsSync();
}

// Clothing / barber areas are ROWS in the panel (brush rows like the appearance regions). The client still sends its pin messages
// (updateClothingPins / updateBarberPins); only the id list and the visible flag are used, never coordinates.
function renderGroupRows(mode, pins) {
    if (currentOutfitMode !== mode) return;
    const clothing = mode === 'clothing';
    const selector = document.getElementById(clothing ? 'ClothingBodySelector' : 'BarberBodySelector');
    const container = document.getElementById(clothing ? 'clothingPinContainer' : 'barberPinContainer');
    if (!container) return;
    if (selector && !(clothing ? clothingGroupOpen : barberGroupOpen)) selector.classList.remove('hidden');
    const pinMap = Array.isArray(pins) ? new Map(pins.map(pin => [String(pin.id), pin])) : null;
    categories.forEach(category => {
        const key = String(category.id);
        const pin = pinMap ? pinMap.get(key) : null;
        if (pinMap && !pin) return;
        let row = document.getElementById(`${mode}_group_${key}`);
        if (!row) {
            row = document.createElement('button');
            row.type = 'button';
            row.id = `${mode}_group_${key}`;
            row.dataset.group = key;
            row.className = 'cx-region-head cx-group-row';
            const icon = document.createElement('img');
            icon.className = 'cx-region-icon';
            icon.alt = '';
            icon.src = category.image ? String(category.image) : './img/icons/variation_icon.png';
            const label = document.createElement('span');
            label.className = 'cx-region-label';
            label.textContent = String(category.name == null ? category.id : category.name);
            const chev = document.createElement('span');
            chev.className = 'cx-region-chev';
            chev.setAttribute('aria-hidden', 'true');
            row.append(icon, label, chev);
            row.addEventListener('click', () => (clothing ? selectClothingBodyGroup : selectBarberBodyGroup)(category.id));
            container.appendChild(row);
        }
        row.hidden = !!pin && pin.visible === false;
    });
}

function renderClothingBodyPins(pins) { renderGroupRows('clothing', pins); }

function selectBarberBodyGroup(groupId) {
    const category = categories.find(entry => String(entry.id) === String(groupId));
    if (!category) return;

    currentSelectedCategorie = category.id;
    currentSelectedItem = null;
    barberGroupOpen = true;
    changeCategory(category.id);
    hideContextualMenu();

    const barberBodySelector = document.getElementById('BarberBodySelector');
    if (barberBodySelector) barberBodySelector.classList.add('hidden');
    const backButton = document.getElementById('CancelOutfit');
    if (backButton) backButton.textContent = JrsI18n.t("character_back_to_hair_face_areas", "Back to Hair & Face Areas");

    const selectedSection = document.getElementById('SelectedOutfitSection');
    if (selectedSection) {
        selectedSection.textContent = category.name || category.id;
        selectedSection.classList.remove('hidden');
    }

    document.querySelectorAll('.cx-group-row').forEach(pin => {
        pin.classList.toggle('selected', String(pin.dataset.group) === String(category.id));
    });
    document.querySelectorAll('.styleElem').forEach(item => item.classList.remove('selected'));
    requestAutomaticOutfitCamera(category.id, category.id);
}

function returnToBarberBodyAreas() {
    barberGroupOpen = false;
    currentSelectedCategorie = null;
    currentSelectedItem = null;
    hideContextualMenu();

    document.querySelectorAll('#StyleProperties .styleElem').forEach(item => {
        item.classList.add('hidden');
        item.classList.remove('selected');
    });
    document.querySelectorAll('#barberPinContainer .cx-group-row').forEach(pin => pin.classList.remove('selected'));

    const selectedSection = document.getElementById('SelectedOutfitSection');
    if (selectedSection) {
        selectedSection.textContent = JrsI18n.t("character_select_a_hair_or_face_area", "Select a hair or face area");
        selectedSection.classList.remove('hidden');
    }
    const selector = document.getElementById('BarberBodySelector');
    if (selector) selector.classList.remove('hidden');
    const backButton = document.getElementById('CancelOutfit');
    if (backButton) backButton.textContent = JrsI18n.t("character_back", "Back");
    requestAutomaticOutfitCamera(null, null);
}

function renderBarberBodyPins(pins) { renderGroupRows('barber', pins); }



function isInlineOutfitContext() {
    return false;
}

function ensureInlineItemSettingsPanel() {
    let panel = document.getElementById('InlineItemSettings');
    if (!panel) {
        // Defensive fallback only - index.html already declares this panel
        // as a static child of #OutfitMenuList, and it now stays there
        // permanently (floats via CSS position:fixed instead of being
        // moved into the selected row), so this branch should not run.
        panel = document.createElement('div');
        panel.id = 'InlineItemSettings';
        panel.className = 'hidden';
        document.getElementById('OutfitMenuList')?.appendChild(panel);
    }
    return panel;
}

function clearInlineItemSettings() {
    const panel = document.getElementById('InlineItemSettings');
    if (panel) {
        panel.classList.add('hidden');
        panel.innerHTML = '';
    }
    document.querySelectorAll('.style-item-wrapper.settings-open').forEach(wrapper => {
        wrapper.classList.remove('settings-open');
    });
    currentInlineContextData = null;
    scheduleCreatorViewControlsSync();
}

const BARBER_HAIR_TONE_CATEGORIES = new Set([
    'hairstabble', 'hair', 'hair_bonnet'
]);

const BARBER_BEARD_TONE_CATEGORIES = new Set([
    'beardstabble', 'beard', 'beards_complete', 'beards_chin', 'beards_chops', 'beards_mustache'
]);

const BARBER_MAKEUP_TONE_CATEGORIES = new Set([
    'eyeliners', 'lipsticks', 'shadows', 'paintedmasks', 'blush', 'blush2', 'foundation'
]);

// Advanced value names arrive from Lua as fixed identifiers ('Palette',
// 'Opacity') that other code compares against, so they are translated only
// where they are displayed.
function creatorAdvancedValueName(name) {
    if (name === 'Opacity') return JrsI18n.t("character_opacity", "Opacity");
    if (name === 'Palette') return JrsI18n.t("character_palette", "Palette");
    return name;
}

function getBarberToneTheme(category) {
    const key = String(category || '').toLowerCase();
    if (BARBER_HAIR_TONE_CATEGORIES.has(key)) {
        return { name: JrsI18n.t("character_hair_tone", "Hair Tone"), className: 'tone-theme-hair' };
    }
    if (BARBER_BEARD_TONE_CATEGORIES.has(key)) {
        return { name: JrsI18n.t("character_beard_tone", "Beard Tone"), className: 'tone-theme-hair' };
    }
    if (key === 'eyebrows') {
        return { name: JrsI18n.t("character_eyebrow_tone", "Eyebrow Tone"), className: 'tone-theme-hair' };
    }
    if (BARBER_MAKEUP_TONE_CATEGORIES.has(key)) {
        return { name: JrsI18n.t("character_makeup_tone", "Makeup Tone"), className: 'tone-theme-makeup' };
    }
    return null;
}

function toneDisplayValue(value, min, max) {
    const numeric = Math.max(min, Math.min(max, Number(value) || min));
    return {
        numeric,
        current: (numeric - min) + 1,
        total: (max - min) + 1
    };
}

function updateToneCaption(id, value, min, max) {
    const display = toneDisplayValue(value, min, max);
    const caption = document.getElementById(id);
    if (caption) caption.textContent = `${JrsI18n.t("character_tone", "Tone")} ${display.current} / ${display.total}`;
}

function buildCircularMeterMarkup({
    id,
    title,
    value,
    min = 0,
    max = 255,
    leftId,
    rightId,
    meterColor = '#c8c8c8',
    accentClass = '',
    valueLabel,
    meterText,
    extraClass = ''
}) {
    const numeric = Math.max(min, Math.min(max, Number(value) || min));
    const range = Math.max(1, max - min);
    const progress = ((numeric - min) / range) * 100;
    const resolvedValueLabel = valueLabel !== undefined ? valueLabel : String(numeric);
    const resolvedMeterText = meterText !== undefined ? meterText : String(numeric);
    return `
        <div class="inline-setting-row ${extraClass}">
            <div class="inline-setting-label unselectable">
                <span class="inline-setting-name ${accentClass}">${creatorEscapeHtml(title)}</span>
                <span class="inline-setting-value" id="${id}_value">${resolvedValueLabel}</span>
            </div>
            <div class="inline-circular-control unselectable">
                <a id="${leftId}" class="arrow circular-arrow"><img src="./img/arrow.png" alt=""></a>
                <div class="inline-circular-meter ${accentClass}" id="${id}_meter" style="--progress:${progress}%; --meter-color:${meterColor};">
                    <div class="inline-circular-meter-inner">
                        <span class="inline-circular-meter-text" id="${id}_meter_text">${resolvedMeterText}</span>
                    </div>
                </div>
                <a id="${rightId}" class="arrow circular-arrow"><img src="./img/arrow.png" alt="" style="transform: rotate(180deg);"></a>
            </div>
            <input type="range" id="${id}" class="inline-hidden-range" min="${min}" max="${max}" value="${numeric}">
        </div>
    `;
}

// Same numbered-chip grid jrs_clothing uses for its own native colour/variant
// picker (.jrs-actual-color-*) - used here for the Palette control, which has
// a small discrete option count (unlike the 0-255 continuous tint sliders,
// which stay on the circular meter above).
function buildPaletteChipMarkup({ id, title, value, min = 0, max = 0 }) {
    const lo = Math.floor(Number(min) || 0);
    const hi = Math.max(lo, Math.floor(Number(max) || lo));
    const numeric = Math.max(lo, Math.min(hi, Math.floor(Number(value) || lo)));

    let chips = '';
    for (let i = lo; i <= hi; i++) {
        const selected = i === numeric ? ' selected' : '';
        const swatchHex = window.RDO_HAIR_COLORS?.[(i - lo) % 26]?.hex || '#442b1d';
        chips += `<button type="button" class="jrs-actual-color-chip${selected}" data-value="${i}" aria-label="${JrsI18n.t("character_color", "Color")} ${i - lo + 1}"><span class="jrs-chip-swatch-dot" style="background:${swatchHex};"></span><span>${i - lo + 1}</span><i></i></button>`;
    }

    return `
        <div class="jrs-actual-color-picker">
            <div class="jrs-actual-color-title unselectable"><span>${creatorEscapeHtml(title)}</span><b>${hi - lo + 1}</b></div>
            <div class="jrs-actual-color-grid" id="${id}_grid">${chips}</div>
        </div>
    `;
}

// Same component, but driven by an explicit options array (each entry's own
// UI index, not a contiguous min..max range) - this is what jrs_clothing's
// jrsRenderActualVariantPicker renders for "Style"/variation items that have
// real, distinct native colour variants, kept alongside the Style meter
// rather than replacing it.
function buildNativeColorChipMarkup(id, title, options) {
    const chips = options.map((option, index) => {
        const selected = option.selected ? ' selected' : '';
        const swatchHex = window.getRdoClothingVariantColor ? window.getRdoClothingVariantColor(option, index) : '#33251e';
        return `<button type="button" class="jrs-actual-color-chip${selected}" data-value="${option.value}" aria-label="${JrsI18n.t("character_color", "Color")} ${index + 1}"><span class="jrs-chip-swatch-dot" style="background:${swatchHex};"></span><span>${index + 1}</span><i></i></button>`;
    }).join('');

    return `
        <div class="jrs-actual-color-picker">
            <div class="jrs-actual-color-title unselectable"><span>${creatorEscapeHtml(title)}</span><b>${options.length}</b></div>
            <div class="jrs-actual-color-grid" id="${id}_grid">${chips}</div>
        </div>
    `;
}

function updateCircularMeter(id, value, min, max, options = {}) {
    const numeric = Math.max(min, Math.min(max, Number(value) || min));
    const range = Math.max(1, max - min);
    const progress = ((numeric - min) / range) * 100;
    const meter = document.getElementById(`${id}_meter`);
    if (meter) {
        meter.style.setProperty('--progress', `${progress}%`);
        if (options.color) {
            meter.style.setProperty('--meter-color', options.color);
        }
    }
    const rangeEl = document.getElementById(id);
    if (rangeEl && rangeEl.tagName === 'INPUT' && String(rangeEl.value) !== String(numeric)) rangeEl.value = String(numeric);
    const meterText = document.getElementById(`${id}_meter_text`);
    if (meterText) meterText.textContent = String(options.meterText !== undefined ? options.meterText : numeric);
    const valueElement = document.getElementById(`${id}_value`);
    if (valueElement) valueElement.textContent = String(options.valueLabel !== undefined ? options.valueLabel : numeric);
}

function bindCircularMeterDrag(id, min, max, onValue) {
    const meter = document.getElementById(`${id}_meter`);
    const range = document.getElementById(id);
    if (!meter || !range || typeof onValue !== 'function') return;

    let dragging = false;
    let lastValue = Number(range.value) || min;

    const valueFromPointer = event => {
        const rect = meter.getBoundingClientRect();
        const centerX = rect.left + rect.width / 2;
        const centerY = rect.top + rect.height / 2;
        const dx = event.clientX - centerX;
        const dy = event.clientY - centerY;

        // CSS conic-gradient begins at twelve o'clock and moves clockwise.
        let angle = Math.atan2(dy, dx) * (180 / Math.PI) + 90;
        if (angle < 0) angle += 360;

        const span = Math.max(1, max - min);
        return Math.max(min, Math.min(max, Math.round(min + (angle / 360) * span)));
    };

    const applyPointer = event => {
        const value = valueFromPointer(event);
        if (value === lastValue) return;
        lastValue = value;
        range.value = String(value);
        onValue(value, false);
    };

    meter.addEventListener('pointerdown', event => {
        event.preventDefault();
        dragging = true;
        meter.classList.add('is-dragging');
        meter.setPointerCapture?.(event.pointerId);
        applyPointer(event);
    });

    meter.addEventListener('pointermove', event => {
        if (!dragging) return;
        event.preventDefault();
        applyPointer(event);
    });

    const finishDrag = event => {
        if (!dragging) return;
        dragging = false;
        meter.classList.remove('is-dragging');
        meter.releasePointerCapture?.(event.pointerId);
        onValue(lastValue, true);
    };

    meter.addEventListener('pointerup', finishDrag);
    meter.addEventListener('pointercancel', finishDrag);
}

function buildToneSliderMarkup({
    id,
    title,
    value,
    min = 0,
    max = 255,
    theme = 'tone-theme-hair',
    leftId,
    rightId
}) {
    const display = toneDisplayValue(value, min, max);
    return `
        <div class="tone-slider-card ${theme}">
            <div class="tone-slider-heading unselectable">${title}</div>
            <div class="tone-slider-control unselectable">
                <a id="${leftId}" class="arrow tone-arrow"><img src="./img/arrow.png" alt=""></a>
                <div class="tone-slider-main">
                    <div class="tone-slider-endpoints"><span>${JrsI18n.t("character_tone_light", "Light")}</span><span>${JrsI18n.t("character_tone_dark", "Dark")}</span></div>
                    <input type="range" id="${id}" class="tone-range" min="${min}" max="${max}" value="${display.numeric}">
                    <div class="tone-slider-caption" id="${id}_caption">${JrsI18n.t("character_tone", "Tone")} ${display.current} / ${display.total}</div>
                </div>
                <a id="${rightId}" class="arrow tone-arrow"><img src="./img/arrow.png" alt="" style="transform: rotate(180deg);"></a>
            </div>
        </div>
    `;
}

function tintPreviewColour(value, tintId) {
    const numeric = Math.max(0, Math.min(255, Number(value) || 0));
    if (numeric === 0) return '#202020';
    if (window.RDO_HAIR_COLORS && window.RDO_HAIR_COLORS.length > 0) {
        return window.RDO_HAIR_COLORS[numeric % window.RDO_HAIR_COLORS.length].hex;
    }
    return '#3a261c';
}

function updateInlineTintDisplay(tintId, value) {
    const preview = tintPreviewColour(value, tintId);
    updateCircularMeter(`inline_tint_range_${tintId}`, value, 0, 255, {
        valueLabel: value,
        meterText: value,
        color: preview
    });
    updateToneCaption(`inline_tint_range_${tintId}_caption`, value, 0, 255);
}

function postInlineValue(endpoint, payload) {
    creatorPostControl(endpoint, payload);
}

function renderInlineOutfitContextualData(contextualData) {
    if (!isInlineOutfitContext() || !contextualData) return;

    const category = String(contextualData.category || currentSelectedItem || '');
    if (!category) return;

    const wrapper = document.getElementById(`style_wrapper_${category}`);
    const selectedRow = document.getElementById(`item_${category}`);
    const panel = ensureInlineItemSettingsPanel();
    if (!wrapper || !selectedRow || !panel) return;

    document.querySelectorAll('.style-item-wrapper.settings-open').forEach(openWrapper => {
        openWrapper.classList.remove('settings-open');
    });

    // The panel used to be moved into the selected row (wrapper.appendChild)
    // and laid out inline there. It now stays put in its static index.html
    // slot and floats top-right via CSS (position: fixed, see
    // inline_item_settings.css) - only wrapper's own highlight class moves.
    wrapper.classList.add('settings-open');
    panel.classList.remove('hidden');
    currentInlineContextData = contextualData;
    scheduleCreatorViewControlsSync();

    const itemInfo = items.find(entry => String(entry.id) === category);
    const itemName = itemInfo?.name || category;
    const variationAmount = Math.max(1, Number(contextualData.variationAmount) || 1);
    const variationValue = Math.max(1, Math.min(variationAmount, Number(contextualData.variationValue) || 1));
    const isClothingContext = currentOutfitMode === 'clothing';

    const tintNames = {
        1: JrsI18n.t("character_primary_color", "Primary Color"),
        2: JrsI18n.t("character_secondary_color", "Secondary Color"),
        3: JrsI18n.t("character_detail_color", "Detail Color")
    };

    let content = `
        <div class="inline-settings-title unselectable">
            <span>${creatorEscapeHtml(itemName)}</span>
            <span>${JrsI18n.t("character_item_settings", "Item Settings")}</span>
        </div>
    `;
    const settingsBlocks = [];

    if (variationAmount > 1) {
        settingsBlocks.push(buildCircularMeterMarkup({
            id: 'inline_variation_range',
            title: JrsI18n.t("character_style", "Style"),
            value: variationValue,
            min: 1,
            max: variationAmount,
            leftId: 'inline_variation_left',
            rightId: 'inline_variation_right',
            meterColor: '#d8d2c8',
            accentClass: 'meter-accent-style',
            valueLabel: `${variationValue} / ${variationAmount}`,
            meterText: variationValue
        }));
    }

    const hasNativeColor = contextualData.nativeColor === true
        && Array.isArray(contextualData.actualColorOptions)
        && contextualData.actualColorOptions.length > 1;
    if (hasNativeColor) {
        settingsBlocks.push(buildNativeColorChipMarkup(
            'inline_native_color',
            JrsI18n.t("character_available_colors", "Available Colors"),
            contextualData.actualColorOptions
        ));
    }

    if (!isClothingContext && contextualData.advanced === true && Array.isArray(contextualData.advancedValues)) {
        contextualData.advancedValues.forEach(advanced => {
            const id = Number(advanced.valueId) || 0;
            const label = advanced.valueName === 'Palette' ? JrsI18n.t("character_color_palette", "Color Palette") : creatorAdvancedValueName(advanced.valueName);
            const paletteCount = Math.floor(Number(advanced.maxValue) || 0) - Math.floor(Number(advanced.minValue) || 0) + 1;

            if (advanced.valueName === 'Palette' && paletteCount > 0 && paletteCount <= 30) {
                // Matches jrs_barber's own layout: the colour picker sits
                // first (top-left of the settings grid), ahead of Style/
                // Opacity/Tone, not wherever it happened to fall in the
                // advancedValues array order.
                settingsBlocks.unshift(buildPaletteChipMarkup({
                    id: `inline_advanced_range_${id}`,
                    title: label,
                    value: advanced.valueValue,
                    min: advanced.minValue,
                    max: advanced.maxValue
                }));
            } else {
                settingsBlocks.push(buildCircularMeterMarkup({
                    id: `inline_advanced_range_${id}`,
                    title: label,
                    value: advanced.valueValue,
                    min: advanced.minValue,
                    max: advanced.maxValue,
                    leftId: `inline_advanced_left_${id}`,
                    rightId: `inline_advanced_right_${id}`,
                    meterColor: advanced.valueName === 'Palette' ? '#d8d2c8' : '#8a867e',
                    accentClass: advanced.valueName === 'Palette' ? 'meter-accent-palette' : 'meter-accent-secondary'
                }));
            }
        });
    }

    if (!isClothingContext && Array.isArray(contextualData.tints) && contextualData.tints.length > 0) {
        const toneTheme = currentOutfitMode === 'barber' ? getBarberToneTheme(category) : null;
        contextualData.tints.forEach((tint, index) => {
            const tintId = Number(tint.tintId) || 1;
            const tintValue = Math.max(0, Math.min(255, Number(tint.value) || 0));

            if (toneTheme) {
                const suffix = index === 0 ? '' : (index === 1 ? ' · ' + JrsI18n.t("character_tone_secondary", "Secondary") : ' · ' + JrsI18n.t("character_tone_detail", "Detail"));
                settingsBlocks.push(buildToneSliderMarkup({
                    id: `inline_tint_range_${tintId}`,
                    title: `${toneTheme.name}${suffix}`,
                    value: tintValue,
                    min: 0,
                    max: 255,
                    theme: toneTheme.className,
                    leftId: `inline_tint_left_${tintId}`,
                    rightId: `inline_tint_right_${tintId}`
                }));
            } else {
                settingsBlocks.push(buildCircularMeterMarkup({
                    id: `inline_tint_range_${tintId}`,
                    title: `${tintNames[tintId] || `${JrsI18n.t("character_color", "Color")} ${tintId}`}`,
                    value: tintValue,
                    min: 0,
                    max: 255,
                    leftId: `inline_tint_left_${tintId}`,
                    rightId: `inline_tint_right_${tintId}`,
                    meterColor: tintPreviewColour(tintValue, tintId),
                    accentClass: `meter-accent-tint-${tintId}`,
                    valueLabel: tintValue,
                    meterText: tintValue
                }));
            }
        });
    }

    if (isClothingContext && settingsBlocks.length === 0) {
        clearInlineItemSettings();
        return;
    }

    content += `<div class="inline-settings-grid">${settingsBlocks.join('')}</div>`;
    content += '<button type="button" class="inline-reset-item" id="inline_reset_item">' + JrsI18n.t("character_reset_item", "Reset Item") + '</button>';
    panel.innerHTML = content;

    const variationRange = document.getElementById('inline_variation_range');
    const sendVariation = value => {
        const numeric = Math.max(1, Math.min(variationAmount, Number(value) || 1));
        if (variationRange) variationRange.value = String(numeric);
        updateCircularMeter('inline_variation_range', numeric, 1, variationAmount, {
            valueLabel: `${numeric} / ${variationAmount}`,
            meterText: numeric,
            color: '#d8d2c8'
        });
        postInlineValue('varValue', { item: numeric, category });
    };

    if (hasNativeColor) {
        const nativeColorGrid = document.getElementById('inline_native_color_grid');
        nativeColorGrid?.addEventListener('click', event => {
            const chip = event.target.closest('.jrs-actual-color-chip');
            if (!chip) return;
            event.preventDefault();
            event.stopPropagation();
            const value = Number(chip.dataset.value);
            if (!Number.isFinite(value)) return;
            nativeColorGrid.querySelectorAll('.jrs-actual-color-chip.selected').forEach(el => el.classList.remove('selected'));
            chip.classList.add('selected');
            sendVariation(value);
        });
    }

    if (variationRange) {
        variationRange.addEventListener('input', event => {
            event.stopPropagation();
            const numeric = Math.max(1, Math.min(variationAmount, Number(variationRange.value) || 1));
            updateCircularMeter('inline_variation_range', numeric, 1, variationAmount, {
                valueLabel: `${numeric} / ${variationAmount}`,
                meterText: numeric,
                color: '#d8d2c8'
            });
        });
        variationRange.addEventListener('change', event => { event.stopPropagation(); sendVariation(variationRange.value); });
        variationRange.addEventListener('pointerdown', event => event.stopPropagation());
        variationRange.addEventListener('click', event => event.stopPropagation());
        document.getElementById('inline_variation_left')?.addEventListener('click', event => {
            event.preventDefault();
            sendVariation(Number(variationRange.value) - 1);
        });
        document.getElementById('inline_variation_right')?.addEventListener('click', event => {
            event.preventDefault();
            sendVariation(Number(variationRange.value) + 1);
        });
        bindCircularMeterDrag('inline_variation_range', 1, variationAmount, value => sendVariation(value));
    }

    if (!isClothingContext && contextualData.advanced === true && Array.isArray(contextualData.advancedValues)) {
        contextualData.advancedValues.forEach(advanced => {
            const id = Number(advanced.valueId) || 0;
            const min = Number(advanced.minValue) || 0;
            const max = Number(advanced.maxValue) || 100;

            const chipGrid = document.getElementById(`inline_advanced_range_${id}_grid`);
            if (chipGrid) {
                chipGrid.addEventListener('click', event => {
                    const chip = event.target.closest('.jrs-actual-color-chip');
                    if (!chip) return;
                    event.preventDefault();
                    event.stopPropagation();
                    const numeric = Math.max(min, Math.min(max, Number(chip.dataset.value)));
                    chipGrid.querySelectorAll('.jrs-actual-color-chip.selected').forEach(el => el.classList.remove('selected'));
                    chip.classList.add('selected');
                    postInlineValue('varValue', {
                        advancedValue: advanced.valueName,
                        itemValue: numeric,
                        category
                    });
                });
                return;
            }

            const range = document.getElementById(`inline_advanced_range_${id}`);
            if (!range) return;
            const sendAdvanced = value => {
                const numeric = Math.max(min, Math.min(max, Number(value) || min));
                range.value = String(numeric);
                updateCircularMeter(`inline_advanced_range_${id}`, numeric, min, max, {
                    valueLabel: numeric,
                    meterText: numeric,
                    color: advanced.valueName === 'Palette' ? '#d8d2c8' : '#8a867e'
                });
                postInlineValue('varValue', {
                    advancedValue: advanced.valueName,
                    itemValue: numeric,
                    category
                });
            };
            range.addEventListener('input', event => { event.stopPropagation(); sendAdvanced(range.value); });
            range.addEventListener('pointerdown', event => event.stopPropagation());
            range.addEventListener('click', event => event.stopPropagation());
            document.getElementById(`inline_advanced_left_${id}`)?.addEventListener('click', event => {
                event.preventDefault();
                sendAdvanced(Number(range.value) - 1);
            });
            document.getElementById(`inline_advanced_right_${id}`)?.addEventListener('click', event => {
                event.preventDefault();
                sendAdvanced(Number(range.value) + 1);
            });
            bindCircularMeterDrag(`inline_advanced_range_${id}`, min, max, value => sendAdvanced(value));
        });
    }

    if (!isClothingContext && Array.isArray(contextualData.tints)) {
        contextualData.tints.forEach(tint => {
            const tintId = Number(tint.tintId) || 1;
            const range = document.getElementById(`inline_tint_range_${tintId}`);
            if (!range) return;
            const sendTint = value => {
                const numeric = Math.max(0, Math.min(255, Number(value) || 0));
                range.value = String(numeric);
                updateInlineTintDisplay(tintId, numeric);
                postInlineValue('tintValue', { tintId, value: numeric, category });
            };
            range.addEventListener('input', event => { event.stopPropagation(); sendTint(range.value); });
            range.addEventListener('pointerdown', event => event.stopPropagation());
            range.addEventListener('click', event => event.stopPropagation());
            document.getElementById(`inline_tint_left_${tintId}`)?.addEventListener('click', event => {
                event.preventDefault();
                sendTint(Number(range.value) - 1);
            });
            document.getElementById(`inline_tint_right_${tintId}`)?.addEventListener('click', event => {
                event.preventDefault();
                sendTint(Number(range.value) + 1);
            });
            // Circular clothing colour meters can be dragged directly with the mouse.
            if (!range.classList.contains('tone-range')) {
                bindCircularMeterDrag(`inline_tint_range_${tintId}`, 0, 255, value => sendTint(value));
            }
        });
    }

    document.getElementById('inline_reset_item')?.addEventListener('click', () => {
        $.post(`https://${GetParentResourceName()}/resetOutfitItem`, JSON.stringify({
            category,
            mode: currentOutfitMode
        }), response => {
            let result = response;
            if (typeof result === 'string') {
                try { result = JSON.parse(result); } catch (_) { result = {}; }
            }
            const itemRange = document.getElementById(`rangeGlobal_${category}`);
            if (itemRange && result && result.value !== undefined) {
                itemRange.value = String(result.value);
                const valueLabel = document.getElementById(`sliderValue_${category}`);
                if (valueLabel) valueLabel.textContent = formatBodyOrStyleValue(category, result.value);
                updateRangeBackground(`rangeGlobal_${category}`);
            }
        });
    });

    const stylePropertiesContainer = document.getElementById('StyleProperties');
    if (stylePropertiesContainer) {
        // offsetTop is relative to the nearest positioned ancestor, which is not
        // necessarily the scroll container. Using it directly scrolled the header
        // of the expanded item out of view every time an item was opened.
        const containerRect = stylePropertiesContainer.getBoundingClientRect();
        const panelRect = panel.getBoundingClientRect();
        const panelTop = (panelRect.top - containerRect.top) + stylePropertiesContainer.scrollTop;
        const panelHeight = panelRect.height || panel.offsetHeight;
        const viewTop = stylePropertiesContainer.scrollTop;
        const viewHeight = stylePropertiesContainer.clientHeight;
        const viewBottom = viewTop + viewHeight;
        const panelBottom = panelTop + panelHeight;
        const maxScroll = Math.max(0, stylePropertiesContainer.scrollHeight - viewHeight);

        let target = viewTop;
        if (panelHeight >= viewHeight || panelTop < viewTop) {
            // Always keep the header of the opened item visible.
            target = panelTop - 8;
        } else if (panelBottom > viewBottom) {
            target = panelBottom - viewHeight + 8;
        }

        stylePropertiesContainer.scrollTop = Math.max(0, Math.min(maxScroll, target));
    }
}

////////////////////////// CONTEXTUAL MENU (FOR OUTFIT MODIFICATION / CREATION - TINT, VARIATIONS...) //////////////////////////

// Show Contextual Menu
function showContextualMenu(contextualType) {
    if (isInlineOutfitContext()) return;
    const variationMenu = document.getElementById("VariationSettings");
    const tintMenu = document.getElementById("TintSettings");

    if (contextualType === "variation") {
        // Only show variation menu if it's currently hidden
        if (variationMenu.classList.contains('hidden')) {
            variationMenu.classList.remove('hidden');
            tintMenu.classList.add('hidden');
        }
        scheduleCreatorViewControlsSync();
    } else if (contextualType === "colour") {
        // Only show tint menu if it's currently hidden
        if (tintMenu.classList.contains('hidden')) {
            tintMenu.classList.remove('hidden');
            variationMenu.classList.add('hidden');
        }
        scheduleCreatorViewControlsSync();
    }
}

// Hide Contextual Menu
function hideContextualMenu() {
    clearInlineItemSettings();
    const variationSettings = document.getElementById('VariationSettings');
    const tintSettings = document.getElementById('TintSettings');

    if (!variationSettings.classList.contains('hidden')) {
        variationSettings.classList.add('hidden');
    }

    if (!tintSettings.classList.contains('hidden')) {
        tintSettings.classList.add('hidden');
    }
    scheduleCreatorViewControlsSync();
}


// Show Eye Tint Menu
function showEyesContextualMenu() {
    const tintMenu = document.getElementById("TintSettings");
    tintMenu.classList.remove('hidden');
    createEyesColourSelector();
}

// Show Eye Tint Menu
function hideEyesContextualMenu() {
    const tintMenu = document.getElementById("TintSettings");
    tintMenu.classList.add('hidden');
}




//Actual Selected Values
currentSelectedCategorie = 0;
currentSelectedItem = 0;

////////////////////////// EDIT APPEARANCE MENU //////////////////////////

function setActionButtonContent(button, label, icon, iconOnRight = false) {
    if (!button) return;
    const safeLabel = label || '';
    const safeIcon = icon || '';
    button.innerHTML = iconOnRight
        ? `<span class="action-button-label">${safeLabel}</span><span class="action-button-icon">${safeIcon}</span>`
        : `<span class="action-button-icon">${safeIcon}</span><span class="action-button-label">${safeLabel}</span>`;
}

// The simple Look screen needs a Face shape picker. The client only sends it when AppearanceMenu has a 'head' entry; until it
// does, add one here (same payload the Head > Model slider has always posted: globalAppearance {item, elem:'head'}; the client clamps
// the index to the real head list, 20 is the legacy slider length).
function creatorEnsureFaceShapeRow() {
    if (!Array.isArray(globalAppearanceMenu) || globalAppearanceMenu.length === 0) return;
    if (globalAppearanceMenu.some(entry => entry && entry.id === 'head')) return;
    globalAppearanceMenu = [{
        id: 'head', name: JrsI18n.t('cx.simple.face', 'Face shape'), min: 1, totalAmount: 20, value: 1, selectorType: 'slider', synthetic: true
    }].concat(globalAppearanceMenu);
}

function showAppearanceMenu() {
    dismissSpawnBook();
    const appearanceMenu = document.getElementById('GlobalCharacterMenu');
    appearanceMenu.classList.remove('hidden');
    creatorEnsureFaceShapeRow();
    createEditAppearanceMenu();
    scheduleCreatorViewControlsSync();
    
    // Show/hide Save button based on Second Chance mode
    const saveSecondChanceBtn = document.getElementById('SaveSecondChance');
    const continueCreatorBtn = document.getElementById('ContinueCreator');
    const backBtn = document.getElementById('CancelAppearanceEditor');
    setActionButtonContent(document.getElementById('ResetAppearanceEditor'), t('ui.reset', 'Reset'), '↻');

    creatorDebugLog("[SecondChance] showAppearanceMenu called, isSecondChanceMode:", isSecondChanceMode);
    creatorDebugLog("[SecondChance] saveSecondChanceBtn element:", saveSecondChanceBtn);
    
    if (saveSecondChanceBtn) {
        if (isSecondChanceMode) {
            creatorDebugLog("[SecondChance] Showing Save button");
            saveSecondChanceBtn.classList.remove('hidden');
            saveSecondChanceBtn.style.display = 'block';
            if (continueCreatorBtn) continueCreatorBtn.classList.add('hidden');
            setActionButtonContent(backBtn, t('ui.back', 'Back'), '↩');
            setActionButtonContent(continueCreatorBtn, t('character_next', 'Next'), '➜', true);
        } else {
            saveSecondChanceBtn.classList.add('hidden');
            if (continueCreatorBtn) continueCreatorBtn.classList.remove('hidden');
            setActionButtonContent(backBtn, t('ui.back', 'Back'), '↩');
            setActionButtonContent(continueCreatorBtn, t('character_next', 'Next'), '➜', true);
        }
    } else {
        creatorDebugLog("[SecondChance] ERROR: SaveSecondChance button not found!");
    }
}

function hideAppearanceMenu() {
    const appearanceMenu = document.getElementById('GlobalCharacterMenu');
    appearanceMenu.classList.add('hidden');
    scheduleCreatorViewControlsSync();
}

////////////////////////// SPAWN MENU //////////////////////////

function showSpawnMenu() {
    const spawnMenu = document.getElementById('SpawnMenu');
    actualLocationIndex = 0;
    spawnBookOpen = true;
    spawnMenu.classList.remove('hidden');
    loadSpawnLocations(true);
    scheduleCreatorViewControlsSync();
}

function hideSpawnMenu() {
    if (typeof spawnPrevPhoto !== 'undefined') spawnPrevPhoto = '';
    spawnBookOpen = false;
    const spawnMenu = document.getElementById('SpawnMenu');
    spawnMenu.classList.add('hidden');
    scheduleCreatorViewControlsSync();
}


////////////////////////// SELECTED CHAR //////////////////////////

function showSelectedCharMenu(charData) {
    if (window.JRSSelectorMenu) window.JRSSelectorMenu.onSelected(charData);
}

function hideSelectedCharMenu() {
    if (window.JRSSelectorMenu) window.JRSSelectorMenu.onHideSelected();
}



///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
//                                     LOAD CATEGORIES                                               //
///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////


function selectOutfitCategory(categoryId) {
    changeCategory(categoryId);
    currentSelectedCategorie = categoryId;
    requestAutomaticOutfitCamera(categoryId, categoryId);

    // Hide Contextual Datas until item clicked
    const varSettings = document.getElementById('VariationSettings');
    const tintSettings = document.getElementById('TintSettings');
    if (varSettings) varSettings.classList.add('hidden');
    if (tintSettings) tintSettings.classList.add('hidden');

    const cate = document.querySelectorAll('.categoryElem');
    cate.forEach(catego => {
        catego.classList.remove('selected');
    });

    const activeCat = document.getElementById('category_btn_' + categoryId);
    if (activeCat) {
        activeCat.classList.add('selected');
    }
}

// Load Categories
function loadCategories() {
    const categoriesContainer = document.getElementById('Categories');
    categoriesContainer.innerHTML = '';

    categories.forEach((category, index) => {
        const categoryElem = document.createElement('a');
        categoryElem.classList.add('categoryElem');
        categoryElem.id = 'category_btn_' + category.id;

        categoryElem.innerHTML = `
                <img src="${creatorEscapeAttr(category.image)}" alt="${creatorEscapeHtml(category.name)}">
        `;

        categoryElem.addEventListener('click', () => {
            selectOutfitCategory(category.id);
        });
        categoriesContainer.appendChild(categoryElem);
    });

    if (categories.length > 0) {
        selectOutfitCategory(categories[0].id);
    }
}





///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
//                                       LOAD ITEMS                                                  //
///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////

function changeCategory(categoryId) {

    items.forEach(item => {

        const itemElem = document.getElementById('item_' + item.id);
        const wrapper = document.getElementById('style_wrapper_' + item.id);
        const target = wrapper || itemElem;
        if (!target) return;

        if (item.category === categoryId) {
            target.classList.remove('hidden');
            if (itemElem) itemElem.classList.remove('hidden');
        }
        else {
            target.classList.add('hidden');
        }

    });

};


// MP | NPC switch on creator clothing sliders (4.2.45), same behaviour as the
// jrs_clothing shop: each mode has its own list; switching takes the garment
// off and the slider starts from 0 in the new list.
window._creatorClothingModes = window._creatorClothingModes || {};
function creatorClothingModeOf(item) {
    return (item && item.clothingMode) ? (window._creatorClothingModes[item.id] || item.clothingMode) : undefined;
}

function bindCreatorClothingModeToggle(item) {
    window._creatorClothingModes[item.id] = item.clothingMode;
    const setMode = (mode, event) => {
        event.preventDefault();
        event.stopPropagation();
        const count = mode === 'npc' ? item.npcCount : item.mpCount;
        if (!(count > 0) || creatorClothingModeOf(item) === mode) return;
        window._creatorClothingModes[item.id] = mode;
        document.getElementById('clothingMpMode_' + item.id).classList.toggle('active', mode === 'mp');
        document.getElementById('clothingNpcMode_' + item.id).classList.toggle('active', mode === 'npc');
        const slider = document.getElementById('rangeGlobal_' + item.id);
        slider.max = count;
        slider.value = 0;
        item.totalAmount = count;
        document.getElementById('sliderValue_' + item.id).innerText = formatBodyOrStyleValue(item.id, 0);
        updateRangeBackground('rangeGlobal_' + item.id);
        if (currentSelectedItem !== item.id) {
            clearInlineItemSettings();
            currentSelectedItem = item.id;
            setCreatorStyleSelection(item.id);
            scheduleCreatorViewControlsSync();
        }
        creatorPostControl('itemValue', {
            category: item.id, menu: item.category, item: 0, clothingMode: mode
        });
    };
    document.getElementById('clothingMpMode_' + item.id).addEventListener('click', e => setMode('mp', e));
    document.getElementById('clothingNpcMode_' + item.id).addEventListener('click', e => setMode('npc', e));
}

// Load Items
function loadItems() {
    creatorResetPostMemory();
    const itemsContainer = document.getElementById('StyleProperties');
    itemsContainer.innerHTML = '';

    items.forEach(item => {

        if (item.selectorType === "slider") {
            const itemTitle = (window.JrsI18n && typeof window.JrsI18n.t === 'function')
                ? JrsI18n.t('creator_cat_' + item.id, item.name)
                : item.name;

            const itemElem = document.createElement('div');
            itemElem.className = 'style-item-wrapper';
            itemElem.id = `style_wrapper_${item.id}`;
            itemElem.innerHTML = `
                    <div class="styleElem unselectable hidden" id="item_${item.id}">
                        <p class="elemTitle">${itemTitle}</p>
                        <div class="sliderDiv">
                            <p class="sliderValue unselectable" id="sliderValue_${item.id}">${formatBodyOrStyleValue(item.id, item.value)}</p>
                            <div class="sliderElem">
                                ${item.clothingMode ? `<div class="clothingModeToggle">
                                    <a class="clothingModeBtn ${item.clothingMode === 'mp' ? 'active' : ''} ${item.mpCount > 0 ? '' : 'disabled'}" id="clothingMpMode_${item.id}" data-i18n="creator_clothing_mode_mp" data-i18n-title="creator_clothing_mode_mp_hint" title="${JrsI18n.t('creator_clothing_mode_mp_hint', 'Player clothing (MP)')}">${JrsI18n.t('creator_clothing_mode_mp', 'MP')}</a>
                                    <a class="clothingModeBtn ${item.clothingMode === 'npc' ? 'active' : ''} ${item.npcCount > 0 ? '' : 'disabled'}" id="clothingNpcMode_${item.id}" data-i18n="creator_clothing_mode_npc" data-i18n-title="creator_clothing_mode_npc_hint" title="${JrsI18n.t('creator_clothing_mode_npc_hint', 'NPC clothing')}">${JrsI18n.t('creator_clothing_mode_npc', 'NPC')}</a>
                                </div>` : ''}
                                <a id="left_arrow_${item.id}" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_left", "Arrow left")}"></a>
                                <input type="range" min="${item.min !== undefined ? item.min : 0}" max="${item.totalAmount}" value="${item.value}" class="slider" id="rangeGlobal_${item.id}">
                                <a id="right_arrow_${item.id}" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_right", "Arrow right")}" style="transform: rotate(180deg);"></a>
                            </div>
                        </div>
                    </div>
                `;

            itemsContainer.appendChild(itemElem);

            //Update Range Background
            updateRangeBackground('rangeGlobal_' + item.id);

            if (item.clothingMode) bindCreatorClothingModeToggle(item);

            itemElem.addEventListener('click', () => {

                if (currentSelectedItem !== item.id) {
                    clearInlineItemSettings();

                    currentSelectedItem = item.id;
                    setCreatorStyleSelection(item.id);
                    scheduleCreatorViewControlsSync();

                    if (item.contextual === "variation") {
                        document.getElementById("VariationSettings").classList.remove('hidden');
                        document.getElementById("TintSettings").classList.add('hidden');
                    } else if (item.contextual === "tint") {
                        document.getElementById("TintSettings").classList.remove('hidden');
                        document.getElementById("VariationSettings").classList.add('hidden');
                    }

                    creatorPostControl('itemValue', {
                        category: item.id, menu: item.category
                    });

                }

            });

            document.getElementById('right_arrow_' + item.id).addEventListener('click', (event) => {
                event.preventDefault();
                event.stopPropagation();
                if (currentSelectedItem !== item.id) {
                    clearInlineItemSettings();
                    currentSelectedItem = item.id;
                    setCreatorStyleSelection(item.id);
                    scheduleCreatorViewControlsSync();
                }
                const slider = document.getElementById('rangeGlobal_' + item.id);
                if (slider.value !== slider.max) {
                    slider.value = parseInt(slider.value) + 1;
                    document.getElementById('sliderValue_' + item.id).innerText = formatBodyOrStyleValue(item.id, slider.value);

                    updateRangeBackground('rangeGlobal_' + item.id);
                }

                creatorPostControl('itemValue', {
                    category: item.id, menu: item.category,
                    item: slider.value,
                    clothingMode: creatorClothingModeOf(item)
                });


            });

            document.getElementById('left_arrow_' + item.id).addEventListener('click', (event) => {
                event.preventDefault();
                event.stopPropagation();
                if (currentSelectedItem !== item.id) {
                    clearInlineItemSettings();
                    currentSelectedItem = item.id;
                    setCreatorStyleSelection(item.id);
                    scheduleCreatorViewControlsSync();
                }
                const slider = document.getElementById('rangeGlobal_' + item.id);
                if (slider.value !== slider.min) {
                    slider.value = parseInt(slider.value) - 1;
                    document.getElementById('sliderValue_' + item.id).innerText = formatBodyOrStyleValue(item.id, slider.value);

                    updateRangeBackground('rangeGlobal_' + item.id);

                }

                creatorPostControl('itemValue', {
                    category: item.id, menu: item.category,
                    item: slider.value,
                    clothingMode: creatorClothingModeOf(item)
                });


            });

            // document.getElementById('rangeGlobal_' + item.id).addEventListener('input', () => {
            //     const slider = document.getElementById('rangeGlobal_' + item.id);
            //     document.getElementById('sliderValue_' + item.id).innerText = `${JrsI18n.t("character_style", "Style")} ${slider.value}`;

            //     $.post(`https://${GetParentResourceName()}/itemValue`, JSON.stringify({
            //         category: item.id, menu: item.category,,
            //         item: slider.value
            //     }));
            // });

            const outfitRange = document.getElementById('rangeGlobal_' + item.id);
            outfitRange.addEventListener('pointerdown', event => {
                event.stopPropagation();
                if (currentSelectedItem !== item.id) {
                clearInlineItemSettings();
                currentSelectedItem = item.id;
                setCreatorStyleSelection(item.id);
            }
            });
            outfitRange.addEventListener('click', event => event.stopPropagation());

            document.getElementById('rangeGlobal_' + item.id).addEventListener('input', () => {
                const slider = document.getElementById('rangeGlobal_' + item.id);
                document.getElementById('sliderValue_' + item.id).innerText = formatBodyOrStyleValue(item.id, slider.value);

                updateRangeBackground('rangeGlobal_' + item.id);
                creatorPostControl('itemValue', {
                    category: item.id, menu: item.category,
                    item: slider.value,
                    clothingMode: creatorClothingModeOf(item)
                });
            });

            document.getElementById('rangeGlobal_' + item.id).addEventListener('change', () => {
                const slider = document.getElementById('rangeGlobal_' + item.id);
                creatorPostControl('itemValue', {
                    category: item.id, menu: item.category,
                    item: slider.value,
                    clothingMode: creatorClothingModeOf(item)
                });
            });

        }
        else if (item.selectorType === "selector") {

            const itemElem = document.createElement('div');
            itemElem.className = 'style-item-wrapper';
            itemElem.id = `style_wrapper_${item.id}`;
            itemElem.innerHTML = `
                    <div class="styleElem typeTwo unselectable" id="item_${item.id}">
                        <p class="elemTitle">${creatorEscapeHtml(item.name)}</p>
                        <div class="sliderDiv">
                            <div class="sliderElemTypeTwo">
                                <a id="left_arrow_${item.id}" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_left", "Arrow left")}"></a>
                                <p class="sliderValueTypeTwo unselectable" id="sliderValue_${item.id}">${JrsI18n.t("character_style", "Style")} ${item.value}</p>
                                <input type="range" min="0" max="${item.totalAmount}" value="${item.value}" class="hidden" id="rangeGlobal_${item.id}">
                                <a id="right_arrow_${item.id}" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_right", "Arrow right")}" style="transform: rotate(180deg);"></a>
                            </div>
                        </div>

                    </div>
                `;

            // style picker: the (formerly hidden) range drives the same itemValue payload as the arrows
            const selectorRange = itemElem.querySelector(`#rangeGlobal_${item.id}`);
            if (selectorRange) {
                selectorRange.classList.remove('hidden');
                selectorRange.addEventListener('pointerdown', event => event.stopPropagation());
                selectorRange.addEventListener('click', event => event.stopPropagation());
                selectorRange.addEventListener('input', () => {
                    if (currentSelectedItem !== item.id) {
                        clearInlineItemSettings();
                        currentSelectedItem = item.id;
                        setCreatorStyleSelection(item.id);
                        scheduleCreatorViewControlsSync();
                    }
                    document.getElementById('sliderValue_' + item.id).innerText = `${JrsI18n.t("character_style", "Style")} ${selectorRange.value}`;
                    creatorPostControl('itemValue', { category: item.id, menu: item.category, item: selectorRange.value });
                });
            }

            itemElem.addEventListener('click', () => {

                if (currentSelectedItem !== item.id) {
                    clearInlineItemSettings();
                    currentSelectedItem = item.id;
                    setCreatorStyleSelection(item.id);

                    if (!isInlineOutfitContext()) {
                        if (item.contextual === "variation") {
                            document.getElementById("VariationSettings").classList.remove('hidden');
                            document.getElementById("TintSettings").classList.add('hidden');
                        } else if (item.contextual === "tint") {
                            document.getElementById("TintSettings").classList.remove('hidden');
                            document.getElementById("VariationSettings").classList.add('hidden');
                        }
                    }

                    creatorPostControl('itemValue', {
                        category: item.id, menu: item.category
                    });
                }

            });
            itemsContainer.appendChild(itemElem);

            document.getElementById(`right_arrow_${item.id}`).addEventListener('click', (event) => {
                event.preventDefault();
                event.stopPropagation();
                if (currentSelectedItem !== item.id) {
                    clearInlineItemSettings();
                    currentSelectedItem = item.id;
                    setCreatorStyleSelection(item.id);
                    scheduleCreatorViewControlsSync();
                }
                const slider = document.getElementById(`rangeGlobal_${item.id}`);
                if (slider.value < slider.max) {
                    slider.value = parseInt(slider.value) + 1;
                    document.getElementById('sliderValue_' + item.id).innerText = `${JrsI18n.t("character_style", "Style")} ${slider.value}`;
                }

                creatorPostControl('itemValue', {
                    category: item.id, menu: item.category,
                    item: slider.value
                });

            });

            document.getElementById(`left_arrow_${item.id}`).addEventListener('click', (event) => {
                event.preventDefault();
                event.stopPropagation();
                if (currentSelectedItem !== item.id) {
                    clearInlineItemSettings();
                    currentSelectedItem = item.id;
                    setCreatorStyleSelection(item.id);
                    scheduleCreatorViewControlsSync();
                }
                const slider = document.getElementById(`rangeGlobal_${item.id}`);
                if (slider.value > slider.min) {
                    slider.value = parseInt(slider.value) - 1;
                    document.getElementById('sliderValue_' + item.id).innerText = `${JrsI18n.t("character_style", "Style")} ${slider.value}`;
                }

                creatorPostControl('itemValue', {
                    category: item.id, menu: item.category,
                    item: slider.value
                });
            });


        }
    });
}






///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
//                                     LOAD CONTEXTUAL                                               //
///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////

// Load Contextual Datas
function loadContextualDatas(contextualDatas) {
    creatorResetPostMemory();
    // Check if contextualDatas is an array
    if (!Array.isArray(contextualDatas)) {
        console.error('contextualDatas must be an array');
        return;
    }

    if (isInlineOutfitContext()) {
        const contextualData = contextualDatas[0];
        if (contextualData) renderInlineOutfitContextualData(contextualData);
        return;
    }

    contextualDatas.forEach(contextualData => {
        if (contextualData.contextual === "variation") {
            // Check if there is only one variation
            if (contextualData.variationAmount === 1) {

                //Don't show the variation menu
                document.getElementById('VariationContextSettings').classList.add('hidden');
                document.getElementById('separator_var').classList.add('hidden');

            } else {
                document.getElementById('VariationContextSettings').classList.remove('hidden');
                document.getElementById('separator_var').classList.remove('hidden');
                //Show the variation menu
                document.getElementById('varSlider').innerHTML = `
                
                <p class="unselectable jrow-label">${creatorEscapeHtml(JrsI18n.t("cx.pick.variation", "Variation"))}</p>

                <div class="unselectable">

                    <a id="left_arrow_variation" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_left", "Arrow left")}"></a>
                    <input type="range" name="Variation" id="rangeVariation" min="1" max="${creatorNum(contextualData.variationAmount, 1)}" value="${creatorNum(contextualData.variationValue, 1)}" class="contRange">
                    <a id="right_arrow_variation" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_right", "Arrow right")}" style="transform: rotate(180deg);"></a>

                </div>
                <p class="jrow-cap unselectable">${creatorEscapeHtml(JrsI18n.t("character_style", "Style"))} <bdi dir="ltr"><span id="actualVar">${creatorNum(contextualData.variationValue, 1)}</span> / ${creatorNum(contextualData.variationAmount, 1)}</bdi></p>
                `;

                updateRangeBackground('rangeVariation');

                document.getElementById('right_arrow_variation').addEventListener('click', () => {
                    const slider = document.getElementById('rangeVariation');
                    if (slider.value !== slider.max) {
                        slider.value = parseInt(slider.value) + 1;
                        document.getElementById('actualVar').innerText = `${slider.value}`;
                        updateRangeBackground('rangeVariation');
                    }

                    creatorPostControl(contextualData.contextualEndpoint || 'varValue', {
                        item: slider.value,
                        category: contextualData.category
                    });
                });

                document.getElementById('left_arrow_variation').addEventListener('click', () => {
                    const slider = document.getElementById('rangeVariation');
                    if (slider.value !== slider.min) {
                        slider.value = parseInt(slider.value) - 1;
                        document.getElementById('actualVar').innerText = `${slider.value}`;
                        updateRangeBackground('rangeVariation');
                    }

                    creatorPostControl('varValue', {
                        item: slider.value,
                        category: contextualData.category
                    });
                });

                document.getElementById('rangeVariation').addEventListener('input', () => {
                    const slider = document.getElementById('rangeVariation');
                    document.getElementById('actualVar').innerText = `${slider.value}`;
                    updateRangeBackground('rangeVariation');

                    creatorPostControl('varValue', {
                        item: slider.value,
                        category: contextualData.category
                    });
                });
            };

            advancedContainer = document.getElementById('ContextSettingsAdvanced');
            advancedContainer.innerHTML = '';

            if (contextualData.advanced === true) {

                document.getElementById('ContextSettingsAdvanced').classList.remove('hidden');
                document.getElementById('separator_colour').classList.remove('hidden');

                contextualData.advancedValues.forEach(advanced => {


                    const tintElem = document.createElement('div');
                    tintElem.classList.add('ContextElem');

                    tintElem.innerHTML = `

                    <p class="unselectable jrow-label">${creatorEscapeHtml(creatorAdvancedValueName(advanced.valueName))}</p>
                    <div class="unselectable">

                    <a id="left_arrow_advanced_${advanced.valueId}" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_left", "Arrow left")}"></a>
                    <input type="range" name="Advanced_${advanced.valueId}" class="contRange" id="rangeadvanced_${advanced.valueId}" min="${creatorNum(advanced.minValue, 0)}" max="${creatorNum(advanced.maxValue, 100)}" value="${creatorNum(advanced.valueValue, 0)}">
                    <a id="right_arrow_advanced_${advanced.valueId}" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_right", "Arrow right")}" style="transform: rotate(180deg);"></a>

                    </div>
                    <p class="jrow-cap unselectable">${creatorEscapeHtml(creatorAdvancedValueName(advanced.valueName))} <bdi dir="ltr"><span id="actuelAdvandedVar_${advanced.valueId}">${creatorNum(advanced.valueValue, 0)}</span> / ${creatorNum(advanced.maxValue, 100)}</bdi></p>`;

                    advancedContainer.appendChild(tintElem);
                    updateRangeBackground('rangeadvanced_' + advanced.valueId);

                    document.getElementById('right_arrow_advanced_' + advanced.valueId).addEventListener('click', () => {
                        const slider = document.getElementById('rangeadvanced_' + advanced.valueId);
                        if (slider.value !== slider.max) {
                            slider.value = parseInt(slider.value) + 1;
                            document.getElementById('actuelAdvandedVar_' + advanced.valueId).innerText = `${slider.value}`;
                            updateRangeBackground('rangeadvanced_' + advanced.valueId);
                        }

                        creatorPostControl('varValue', {
                            advancedValue: advanced.valueName,
                            itemValue: slider.value,
                            category: contextualData.category
                        });
                    });

                    document.getElementById('left_arrow_advanced_' + advanced.valueId).addEventListener('click', () => {
                        const slider = document.getElementById('rangeadvanced_' + advanced.valueId);
                        if (slider.value !== slider.min) {
                            slider.value = parseInt(slider.value) - 1;
                            document.getElementById('actuelAdvandedVar_' + advanced.valueId).innerText = `${slider.value}`;
                            updateRangeBackground('rangeadvanced_' + advanced.valueId);
                        }

                        creatorPostControl('varValue', {
                            advancedValue: advanced.valueName,
                            itemValue: slider.value,
                            category: contextualData.category
                        });
                    });

                    document.getElementById('rangeadvanced_' + advanced.valueId).addEventListener('input', () => {
                        const slider = document.getElementById('rangeadvanced_' + advanced.valueId);
                        document.getElementById('actuelAdvandedVar_' + advanced.valueId).innerText = `${slider.value}`;
                        updateRangeBackground('rangeadvanced_' + advanced.valueId);

                        creatorPostControl('varValue', {
                            advancedValue: advanced.valueName,
                            itemValue: slider.value,
                            category: contextualData.category
                        });
                    });

                });

            } else {
                document.getElementById('ContextSettingsAdvanced').classList.add('hidden');
                document.getElementById('separator_colour').classList.add('hidden');
            };

            tintContainer = document.querySelector('.TintList');
            tintContainer.innerHTML = '';

            (contextualData.tints || []).forEach(tint => {


                const tintElem = document.createElement('div');
                tintElem.classList.add('ContextElem');

                tintElem.innerHTML = `

                <p class="unselectable jrow-label">${creatorEscapeHtml(JrsI18n.t("cx.pick.tint", "Colour"))} ${creatorNum(tint.tintId, 1)}</p>
                <div class="unselectable">

                <a id="left_arrow_tint${tint.tintId}" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_left", "Arrow left")}"></a>
                <input type="range" name="Tint${tint.tintId}" class="contRange" id="rangeTint${tint.tintId}" min="1" max="255" value="${creatorNum(tint.value, 1, 1, 255)}">
                <a id="right_arrow_tint${tint.tintId}" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_right", "Arrow right")}" style="transform: rotate(180deg);"></a>

                </div>
                <p class="jrow-cap unselectable">${creatorEscapeHtml(JrsI18n.t("character_tone", "Tone"))} <bdi dir="ltr"><span id="actualTint${tint.tintId}">${creatorNum(tint.value, 1, 1, 255)}</span> / 255</bdi></p>
                `;

                tintContainer.appendChild(tintElem);
                updateRangeBackground('rangeTint' + tint.tintId);

                document.getElementById('right_arrow_tint' + tint.tintId).addEventListener('click', () => {
                    const slider = document.getElementById('rangeTint' + tint.tintId);
                    if (slider.value !== slider.max) {
                        slider.value = parseInt(slider.value) + 1;
                        document.getElementById('actualTint' + tint.tintId).innerText = `${slider.value}`;
                        updateRangeBackground('rangeTint' + tint.tintId);
                    }

                    creatorPostControl('tintValue', {
                        tintId: tint.tintId,
                        value: slider.value,
                        category: contextualData.category
                    });
                });

                document.getElementById('left_arrow_tint' + tint.tintId).addEventListener('click', () => {
                    const slider = document.getElementById('rangeTint' + tint.tintId);
                    if (slider.value !== slider.min) {
                        slider.value = parseInt(slider.value) - 1;
                        document.getElementById('actualTint' + tint.tintId).innerText = `${slider.value}`;
                        updateRangeBackground('rangeTint' + tint.tintId);
                    }

                    creatorPostControl('tintValue', {
                        tintId: tint.tintId,
                        value: slider.value,
                        category: contextualData.category
                    });
                });

                document.getElementById('rangeTint' + tint.tintId).addEventListener('input', () => {
                    const slider = document.getElementById('rangeTint' + tint.tintId);
                    document.getElementById('actualTint' + tint.tintId).innerText = `${slider.value}`;
                    updateRangeBackground('rangeTint' + tint.tintId);

                    creatorPostControl('tintValue', {
                        tintId: tint.tintId,
                        value: slider.value,
                        category: contextualData.category
                    });
                });

            });


        } else if (contextualData.contextual === "colour") {


            document.getElementById('TintElement').innerHTML = `
                
                <div class="ElemSliderTint unselectable">

                    <div class="sliderElemTypeTwo">
                        <a id="Colour_left_arrow" class="arrow"><img src="./img/arrow.png"
                                alt="${JrsI18n.t("character_arrow_left", "Arrow left")}"></a>
                        <p class="sliderValueTypeTwo unselectable" id="ColourTintValue">${JrsI18n.t("character_colour", "Colour")} ${contextualData.tintValue}</p>
                        <input type="range" name="Colour" class="contRange hidden" id="ColourRange" min="1" max="${contextualData.tintAmount}" value="${contextualData.tintValue}">
                        <a id="Colour_right_arrow" class="arrow"><img src="./img/arrow.png"
                                alt="${JrsI18n.t("character_arrow_right", "Arrow right")}" style="transform: rotate(180deg);"></a>
                    </div>
                </div>`;

            document.getElementById('Colour_right_arrow').addEventListener('click', () => {
                const slider = document.getElementById('ColourRange');
                if (slider.value !== slider.max) {
                    slider.value = parseInt(slider.value) + 1;
                    document.getElementById('ColourTintValue').innerText = `${JrsI18n.t("character_colour", "Colour")} ${slider.value}`;
                    setCreatorColourSelection('Colour_', contextualData.colours, slider.value);

                    contextualData.colours.forEach(colour => {

                        document.getElementById('Colour_' + colour.id).classList.remove('selected');

                        if (creatorIdsEqual(colour.id, slider.value)) {
                            document.getElementById('Colour_' + colour.id).classList.add('selected');
                        };

                    });

                }

                creatorPostControl(contextualData.contextualEndpoint || 'varValue', {
                    item: slider.value,
                    category: contextualData.category
                });
            });

            document.getElementById('Colour_left_arrow').addEventListener('click', () => {
                const slider = document.getElementById('ColourRange');
                if (slider.value !== slider.min) {
                    slider.value = parseInt(slider.value) - 1;
                    document.getElementById('ColourTintValue').innerText = `${JrsI18n.t("character_colour", "Colour")} ${slider.value}`;
                    setCreatorColourSelection('Colour_', contextualData.colours, slider.value);

                    contextualData.colours.forEach(colour => {

                        document.getElementById('Colour_' + colour.id).classList.remove('selected');

                        if (creatorIdsEqual(colour.id, slider.value)) {
                            document.getElementById('Colour_' + colour.id).classList.add('selected');
                        };

                    });
                }

                creatorPostControl(contextualData.contextualEndpoint || 'varValue', {
                    item: slider.value,
                    category: contextualData.category
                });
            });

            //Empty Colour List
            colourList = document.getElementById('ColourList');
            colourList.innerHTML = '';

            //Create new Colour List
            contextualData.colours.forEach(colour => {

                const colourElem = document.createElement('a');

                colourElem.innerHTML = `<img src="${creatorEscapeAttr(colour.image)}" alt="${JrsI18n.t('character_colour', 'Colour')} ${colour.id}" id="Colour_${colour.id}" class="Colour">`;
                colourList.appendChild(colourElem);

                document.getElementById('Colour_' + colour.id).addEventListener('click', () => {
                    const slider = document.getElementById('ColourRange');
                    slider.value = parseInt(colour.id);

                    document.getElementById('ColourTintValue').innerText = `${JrsI18n.t("character_colour", "Colour")} ${slider.value}`;
                    setCreatorColourSelection('Colour_', contextualData.colours, slider.value);

                    contextualData.colours.forEach(colour => {

                        document.getElementById('Colour_' + colour.id).classList.remove('selected');

                        if (creatorIdsEqual(colour.id, slider.value)) {
                            document.getElementById('Colour_' + colour.id).classList.add('selected');
                        };

                    });


                    creatorPostControl('varValue', {
                        item: slider.value,
                        category: contextualData.category
                    });
                });

                if (creatorIdsEqual(colour.id, contextualData.tintValue)) {
                    document.getElementById('Colour_' + colour.id).classList.add('selected');
                };

            });


        }
    });
}


///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
//                                GENERATE EDIT APPARENCRE MENU                                      //
///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////


function createEditAppearanceMenu() {
    creatorResetPostMemory();

    createGlobalAppearanceMenu();
    createSkinColourSelector();
    createEyeColourGlobalSelector();
    createEyesColourSelector();

}



function createGlobalAppearanceMenu() {

    const globalAppearanceMenuList = document.getElementById('GlobalSettingsContainer');
    globalAppearanceMenuList.innerHTML = '';

    if (globalAppearanceMenu.length === 0) {
        document.getElementById('GlobalSettingsContainer').classList.add('hidden');
        document.getElementById('EditorTitleGlobSet').classList.add('hidden');
        document.getElementById('GlobalSetSeparator').classList.add('hidden');
    }
    else {
        document.getElementById('GlobalSettingsContainer').classList.remove('hidden');
        document.getElementById('EditorTitleGlobSet').classList.remove('hidden');
        document.getElementById('GlobalSetSeparator').classList.remove('hidden');
    }

    globalAppearanceMenu.forEach(elem => {
        // value is always inside min..max (a stale client value used to give captions like "20 / 15")
        const rowMin = creatorNum(elem.min !== undefined ? elem.min : 1, 1);
        const rowMax = Math.max(rowMin, creatorNum(elem.totalAmount, 1));
        elem.value = Math.max(rowMin, Math.min(rowMax, creatorNum(elem.value, rowMin)));
        const globalAppearanceMenuElem = document.createElement('div');
        globalAppearanceMenuElem.classList.add('GlobalSettingsElem');

        globalAppearanceMenuElem.innerHTML = `
                <div class="styleElem unselectable" id="item_app_${elem.id}">
                        <p class="elemTitle">${creatorEscapeHtml(JrsI18n.t('cx.row.' + String(elem.id), elem.name))}</p>
                        <div class="sliderDiv">
                            <p class="sliderValue unselectable" id="sliderValue_app_${elem.id}">${formatBodyOrStyleValue(elem.id, elem.value)}</p>
                            <div class="sliderElem">
                                <a id="left_arrow_app_${elem.id}" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_left", "Arrow left")}"></a>
                                <input type="range" min="${creatorNum(elem.min !== undefined ? elem.min : 1, 1)}" max="${creatorNum(elem.totalAmount, 1)}" value="${creatorNum(elem.value, 1)}" class="slider" id="rangeGlobalApp_${elem.id}">
                                <a id="right_arrow_app_${elem.id}" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_right", "Arrow right")}" style="transform: rotate(180deg);"></a>
                            </div>
                        </div>
                    </div>`;

        globalAppearanceMenuList.appendChild(globalAppearanceMenuElem);

        updateRangeBackground('rangeGlobalApp_' + elem.id);


        document.getElementById('right_arrow_app_' + elem.id).addEventListener('click', () => {
            const slider = document.getElementById('rangeGlobalApp_' + elem.id);
            if (slider.value !== slider.max) {
                slider.value = parseInt(slider.value) + 1;
                document.getElementById('sliderValue_app_' + elem.id).innerText = formatBodyOrStyleValue(elem.id, slider.value);
                updateRangeBackground('rangeGlobalApp_' + elem.id);
            }

            creatorPostControl('globalAppearance', {
                item: slider.value,
                elem: elem.id
            });
        });

        document.getElementById('left_arrow_app_' + elem.id).addEventListener('click', () => {
            const slider = document.getElementById('rangeGlobalApp_' + elem.id);

            if (slider.value !== slider.min) {
                slider.value = parseInt(slider.value) - 1;
                document.getElementById('sliderValue_app_' + elem.id).innerText = formatBodyOrStyleValue(elem.id, slider.value);
                updateRangeBackground('rangeGlobalApp_' + elem.id);
            }

            creatorPostControl('globalAppearance', {
                item: slider.value,
                elem: elem.id
            });
        });

        document.getElementById('rangeGlobalApp_' + elem.id).addEventListener('input', () => {
            const slider = document.getElementById('rangeGlobalApp_' + elem.id);
            document.getElementById('sliderValue_app_' + elem.id).innerText = formatBodyOrStyleValue(elem.id, slider.value);
            updateRangeBackground('rangeGlobalApp_' + elem.id);

            creatorPostControl('globalAppearance', {
                item: slider.value,
                elem: elem.id
            });
        });
    });

}

function createSkinColourSelector() {
    const globalSettingsContainer = document.getElementById('GlobalSettingsContainer');
    if (!globalSettingsContainer) return;

    // Skin tone now lives inside Global Settings as a normal slot, just like
    // Height / Body / Waist / Legs / Upper Body. Remove any stale copy first.
    document.getElementById('SkinToneGlobalRow')?.remove();

    const skinData = Array.isArray(skinAppearanceMenu) ? skinAppearanceMenu[0] : null;
    if (!skinData || Number(skinData.tintAmount) < 1) return;

    const skinSwatches = Array.isArray(skinData.colours) ? skinData.colours : [];
    const min = 1;
    const max = Math.max(1, Number(skinData.tintAmount) || 1);
    const initial = Math.max(min, Math.min(max, Number(skinData.tintValue) || min));

    // The skin row is part of Global Settings, so make sure the section is visible
    // even in the unlikely case there are no other global appearance options.
    globalSettingsContainer.classList.remove('hidden');
    document.getElementById('EditorTitleGlobSet')?.classList.remove('hidden');
    document.getElementById('GlobalSetSeparator')?.classList.remove('hidden');

    const skinRow = document.createElement('div');
    skinRow.id = 'SkinToneGlobalRow';
    skinRow.classList.add('GlobalSettingsElem');
    skinRow.innerHTML = `
        <div class="styleElem unselectable" id="item_app_skin_tone">
            <p class="elemTitle">${JrsI18n.t("character_skin_tone", "Skin Tone")}</p>
            <div class="sliderDiv">
                <p class="sliderValue unselectable" id="sliderValue_app_skin_tone">${JrsI18n.t("character_tone", "Tone")} ${initial} / ${max}</p>
                <div class="sliderElem">
                    <a id="left_arrow_app_skin_tone" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_left", "Arrow left")}"></a>
                    <input type="range" min="${min}" max="${max}" value="${initial}" class="slider" id="rangeGlobalApp_skin_tone">
                    <a id="right_arrow_app_skin_tone" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_right", "Arrow right")}" style="transform: rotate(180deg);"></a>
                </div>
            </div>
        </div>
        <div class="coloursDiv global-eye-colours" id="SkinToneGlobalList"></div>`;

    globalSettingsContainer.appendChild(skinRow);

    const slider = document.getElementById('rangeGlobalApp_skin_tone');
    const valueLabel = document.getElementById('sliderValue_app_skin_tone');
    const skinList = document.getElementById('SkinToneGlobalList');
    if (!slider) return;

    // The strip mirrors the Eye Colour row so both colour slots read the same
    // way. Hide it entirely when the payload carries no swatch images.
    if (skinList && skinSwatches.length < 1) skinList.remove();

    const markSkinSelected = value => {
        skinSwatches.forEach(colour => {
            const swatch = document.getElementById(`SkinToneGlobal_${colour.id}`);
            if (!swatch) return;
            swatch.classList.toggle('selected', creatorIdsEqual(colour.id, value));
        });
    };

    const previewSkinTone = value => {
        const numeric = Math.max(min, Math.min(max, Number(value) || min));
        slider.value = String(numeric);
        if (valueLabel) valueLabel.innerText = `${JrsI18n.t("character_tone", "Tone")} ${numeric} / ${max}`;
        updateRangeBackground('rangeGlobalApp_skin_tone');
        markSkinSelected(numeric);
        return numeric;
    };

    const applySkinTone = value => {
        const numeric = previewSkinTone(value);
        skinData.tintValue = numeric;
        creatorPostControl('SkinColourValue', { item: numeric });
    };

    if (skinList) {
        skinSwatches.forEach(colour => {
            const link = document.createElement('a');
            link.href = '#';
            link.innerHTML = `<img src="${creatorEscapeAttr(colour.image)}" alt="${JrsI18n.t('character_skin_tone', 'Skin Tone')} ${colour.id}" id="SkinToneGlobal_${colour.id}" class="Colour">`;
            skinList.appendChild(link);
            link.addEventListener('click', event => {
                event.preventDefault();
                applySkinTone(colour.id);
            });
        });
    }

    updateRangeBackground('rangeGlobalApp_skin_tone');
    markSkinSelected(initial);

    document.getElementById('right_arrow_app_skin_tone')?.addEventListener('click', event => {
        event.preventDefault();
        if (Number(slider.value) < max) applySkinTone(Number(slider.value) + 1);
    });

    document.getElementById('left_arrow_app_skin_tone')?.addEventListener('click', event => {
        event.preventDefault();
        if (Number(slider.value) > min) applySkinTone(Number(slider.value) - 1);
    });

    slider.addEventListener('input', () => previewSkinTone(slider.value));
    slider.addEventListener('change', () => applySkinTone(slider.value));
}


// Eye colour lives in Global Settings next to Skin Tone so it can be changed
// from the main Edit Appearance page instead of only from the face pin.
function createEyeColourGlobalSelector() {
    const globalSettingsContainer = document.getElementById('GlobalSettingsContainer');
    if (!globalSettingsContainer) return;

    document.getElementById('EyeColourGlobalRow')?.remove();

    const eyeData = Array.isArray(eyeGlobalColours) ? eyeGlobalColours[0] : null;
    const swatches = eyeData && Array.isArray(eyeData.colours) ? eyeData.colours : [];
    if (!eyeData || swatches.length < 1) return;

    const min = 1;
    const max = Math.max(1, Number(eyeData.tintAmount) || swatches.length);
    const initial = Math.max(min, Math.min(max, Number(eyeData.tintValue) || min));

    globalSettingsContainer.classList.remove('hidden');
    document.getElementById('EditorTitleGlobSet')?.classList.remove('hidden');
    document.getElementById('GlobalSetSeparator')?.classList.remove('hidden');

    const row = document.createElement('div');
    row.id = 'EyeColourGlobalRow';
    row.classList.add('GlobalSettingsElem');
    row.innerHTML = `
        <div class="styleElem unselectable" id="item_app_eye_colour">
            <p class="elemTitle">${JrsI18n.t("character_eye_colour", "Eye Colour")}</p>
            <div class="sliderDiv">
                <p class="sliderValue unselectable" id="sliderValue_app_eye_colour">${JrsI18n.t("character_colour", "Colour")} ${initial} / ${max}</p>
                <div class="sliderElem">
                    <a id="left_arrow_app_eye_colour" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_left", "Arrow left")}"></a>
                    <input type="range" min="${min}" max="${max}" value="${initial}" class="slider" id="rangeGlobalApp_eye_colour">
                    <a id="right_arrow_app_eye_colour" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_right", "Arrow right")}" style="transform: rotate(180deg);"></a>
                </div>
            </div>
        </div>
        <div class="coloursDiv global-eye-colours" id="EyeColourGlobalList"></div>`;

    globalSettingsContainer.appendChild(row);

    const slider = document.getElementById('rangeGlobalApp_eye_colour');
    const valueLabel = document.getElementById('sliderValue_app_eye_colour');
    const list = document.getElementById('EyeColourGlobalList');
    if (!slider || !list) return;

    const markSelected = value => {
        swatches.forEach(colour => {
            const swatch = document.getElementById(`EyeColourGlobal_${colour.id}`);
            if (!swatch) return;
            swatch.classList.toggle('selected', creatorIdsEqual(colour.id, value));
        });
    };

    const preview = value => {
        const numeric = Math.max(min, Math.min(max, Number(value) || min));
        slider.value = String(numeric);
        if (valueLabel) valueLabel.innerText = `${JrsI18n.t("character_colour", "Colour")} ${numeric} / ${max}`;
        updateRangeBackground('rangeGlobalApp_eye_colour');
        markSelected(numeric);
        return numeric;
    };

    const apply = value => {
        const numeric = preview(value);
        if (eyeData) eyeData.tintValue = numeric;
        // Global Settings already frames the character in the wide "edit
        // appearance" shot - skip the pin-editor's head zoom/pin-hide so this
        // row doesn't yank the camera and hide the surrounding panel.
        creatorPostControl('EyeColourValue', { item: numeric, skipCameraFocus: true });
    };

    swatches.forEach(colour => {
        const link = document.createElement('a');
        link.href = '#';
        link.innerHTML = `<img src="${creatorEscapeAttr(colour.image)}" alt="${JrsI18n.t('character_eye_colour', 'Eye Colour')} ${colour.id}" id="EyeColourGlobal_${colour.id}" class="Colour">`;
        list.appendChild(link);
        link.addEventListener('click', event => {
            event.preventDefault();
            apply(colour.id);
        });
    });

    document.getElementById('right_arrow_app_eye_colour')?.addEventListener('click', event => {
        event.preventDefault();
        if (Number(slider.value) < max) apply(Number(slider.value) + 1);
    });

    document.getElementById('left_arrow_app_eye_colour')?.addEventListener('click', event => {
        event.preventDefault();
        if (Number(slider.value) > min) apply(Number(slider.value) - 1);
    });

    slider.addEventListener('input', () => preview(slider.value));
    slider.addEventListener('change', () => apply(slider.value));

    preview(initial);
}


function createEyesColourSelector() {

    const eyesColourContainer = document.getElementById('ContextSettingsEyes');

    // Nothing to render until the contextual eyes panel has been opened from
    // the face pin. The Edit Appearance page uses createEyeColourGlobalSelector.
    if (!eyesColourContainer || !Array.isArray(eyeAppearanceMenu) || eyeAppearanceMenu.length === 0) {
        return;
    }

    // Clone and replace container to remove all old event listeners
    const newContainer = eyesColourContainer.cloneNode(false);
    eyesColourContainer.parentNode.replaceChild(newContainer, eyesColourContainer);

    eyeAppearanceMenu.forEach(elem => {

        newContainer.innerHTML = `

                <div class="TintElem" id="TintElement">

                            <div class="ElemSliderTint">

                                <div class="sliderElemTypeTwo">
                                    <a id="Eye_left_arrow" class="arrow"><img src="./img/arrow.png"
                                            alt="${JrsI18n.t("character_arrow_left", "Arrow left")}"></a>
                                    <p class="sliderValueTypeTwo" id="ColourEyeValue">${JrsI18n.t("character_colour", "Colour")} ${elem.tintValue}</p>
                                    <input type="range" name="Colour" class="contRange hidden" id="EyeColourRange" min="1" max="${elem.tintAmount}" value="${elem.tintValue}">
                                    <a id="Eye_right_arrow" class="arrow"><img src="./img/arrow.png"
                                            alt="${JrsI18n.t("character_arrow_right", "Arrow right")}"style="transform: rotate(180deg);"></a>
                                </div>
                            </div>

                        </div>

        <div class="TintElem cx-eye-picker">

                            <div class="coloursDiv" id="ColourListEye"></div>

                        </div>

                    </div>
            `;

        // Add event listeners only once after innerHTML is set
        setTimeout(() => {
            const rightArrow = document.getElementById('Eye_right_arrow');
            const leftArrow = document.getElementById('Eye_left_arrow');
            
            if (rightArrow) {
                rightArrow.addEventListener('click', () => {
                    const slider = document.getElementById('EyeColourRange');
                    if (slider.value !== slider.max) {
                        slider.value = parseInt(slider.value) + 1;
                        document.getElementById('ColourEyeValue').innerText = `${JrsI18n.t("character_colour", "Colour")} ${slider.value}`;
                        setCreatorColourSelection('ColourEye_', elem.colours, slider.value);

                        elem.colours.forEach(colour => {
                            const colourElem = document.getElementById('ColourEye_' + colour.id);
                            if (colourElem) {
                                colourElem.classList.remove('selected');
                                if (creatorIdsEqual(colour.id, slider.value)) {
                                    colourElem.classList.add('selected');
                                }
                            }
                        });
                    }

                    creatorPostControl('EyeColourValue', { item: slider.value });
                });
            }
            
            if (leftArrow) {
                leftArrow.addEventListener('click', () => {
                    const slider = document.getElementById('EyeColourRange');
                    if (slider.value !== slider.min) {
                        slider.value = parseInt(slider.value) - 1;
                        document.getElementById('ColourEyeValue').innerText = `${JrsI18n.t("character_colour", "Colour")} ${slider.value}`;
                        setCreatorColourSelection('ColourEye_', elem.colours, slider.value);

                        elem.colours.forEach(colour => {
                            const colourElem = document.getElementById('ColourEye_' + colour.id);
                            if (colourElem) {
                                colourElem.classList.remove('selected');
                                if (creatorIdsEqual(colour.id, slider.value)) {
                                    colourElem.classList.add('selected');
                                }
                            }
                        });
                    }

                    creatorPostControl('EyeColourValue', { item: slider.value });
                });
            }
            // style picker: the range itself is now usable (same payload as the arrows and the swatches)
            const eyeRange = document.getElementById('EyeColourRange');
            if (eyeRange) {
                eyeRange.classList.remove('hidden');
                eyeRange.addEventListener('input', () => {
                    document.getElementById('ColourEyeValue').innerText = `${JrsI18n.t("character_colour", "Colour")} ${eyeRange.value}`;
                    setCreatorColourSelection('ColourEye_', elem.colours, eyeRange.value);
                    creatorPostControl('EyeColourValue', { item: eyeRange.value });
                });
            }
        }, 0);

        //Empty Colour List
        colourList = document.getElementById('ColourListEye');
        colourList.innerHTML = '';

        //Create new Colour List
        elem.colours.forEach(colour => {

            const colourElem = document.createElement('a');

            colourElem.innerHTML = `<img src="${creatorEscapeAttr(colour.image)}" alt="${JrsI18n.t('character_colour', 'Colour')} ${colour.id}" id="ColourEye_${colour.id}" class="Colour">`;
            colourList.appendChild(colourElem);

            document.getElementById('ColourEye_' + colour.id).addEventListener('click', () => {
                const slider = document.getElementById('EyeColourRange');
                slider.value = parseInt(colour.id);

                document.getElementById('ColourEyeValue').innerText = `${JrsI18n.t("character_colour", "Colour")} ${slider.value}`;
                setCreatorColourSelection('ColourEye_', elem.colours, slider.value);

                elem.colours.forEach(colour => {

                    document.getElementById('ColourEye_' + colour.id).classList.remove('selected');

                    if (creatorIdsEqual(colour.id, slider.value)) {
                        document.getElementById('ColourEye_' + colour.id).classList.add('selected');
                    };

                });


                creatorPostControl('EyeColourValue', { item: slider.value });
            });

            if (creatorIdsEqual(colour.id, elem.tintValue)) {
                document.getElementById('ColourEye_' + colour.id).classList.add('selected');
            };

        });


    });

}


///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
//                                  GENERATE EDITOR MENU                                            //
///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////

function prettyCreatorExpressionName(hashName) {
    if (!hashName) return '';
    return hashName
        .replace(/_/g, ' ')
        .replace(/withd/gi, 'Width')
        .replace(/\b\w/g, char => char.toUpperCase());
}

function safeCreatorDomId(value) {
    return String(value || '').replace(/[^a-zA-Z0-9_-]/g, '_');
}

function clampCreatorPercent(value) {
    const numericValue = Number(value);
    if (Number.isNaN(numericValue)) return 50;
    return Math.max(0, Math.min(100, Math.round(numericValue)));
}

function buildCreatorExpressionSlider(sliderKey, title, leftLabel, rightLabel, startValue) {
    const safeTitle = title || JrsI18n.t("character_value", "Value");
    const safeLeftLabel = leftLabel || JrsI18n.t("character_min", "Min");
    const safeRightLabel = rightLabel || JrsI18n.t("character_max", "Max");
    const safeStartValue = clampCreatorPercent(startValue);

    return `
        <div class="styleElem unselectable cx-expr" data-cap-raw="1">
            <p class="elemTitle">${creatorEscapeHtml(safeTitle)}</p>
            <div class="sliderDiv">
                <p class="sliderValue unselectable" id="creatorExpressionValue_${sliderKey}">${safeStartValue}%</p>
                <div class="sliderElem">
                    <a id="creator_left_arrow_${sliderKey}" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_left", "Arrow left")}"></a>
                    <input type="range" min="0" max="100" value="${safeStartValue}" class="slider" id="creatorRange_${sliderKey}">
                    <a id="creator_right_arrow_${sliderKey}" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_right", "Arrow right")}" style="transform: rotate(180deg);"></a>
                </div>
            </div>
            <div class="jrow-ends"><span>${creatorEscapeHtml(safeLeftLabel)}</span><span>${creatorEscapeHtml(safeRightLabel)}</span></div>
        </div>`;
}

function bindCreatorExpressionSlider(sliderKey, expressionId) {
    const slider = document.getElementById(`creatorRange_${sliderKey}`);
    const valueLabel = document.getElementById(`creatorExpressionValue_${sliderKey}`);
    const leftArrow = document.getElementById(`creator_left_arrow_${sliderKey}`);
    const rightArrow = document.getElementById(`creator_right_arrow_${sliderKey}`);

    if (!slider || !valueLabel) return;

    const syncValue = () => {
        valueLabel.innerText = `${slider.value}%`;
    };

    const postChange = () => {
        creatorPostControl('sliderCharChange', {
            ElementID: expressionId,
            value: slider.value
        });
    };

    slider.addEventListener('input', () => {
        syncValue();
        postChange();
    });

    slider.addEventListener('change', () => {
        syncValue();
        postChange();
    });

    if (leftArrow) {
        leftArrow.addEventListener('click', () => {
            if (parseInt(slider.value, 10) > parseInt(slider.min, 10)) {
                slider.value = Math.max(parseInt(slider.min, 10), parseInt(slider.value, 10) - 5);
                syncValue();
                postChange();
            }
        });
    }

    if (rightArrow) {
        rightArrow.addEventListener('click', () => {
            if (parseInt(slider.value, 10) < parseInt(slider.max, 10)) {
                slider.value = Math.min(parseInt(slider.max, 10), parseInt(slider.value, 10) + 5);
                syncValue();
                postChange();
            }
        });
    }
}

// Two-axis (matrix) expression: a compact 2D pad in the same ink style that drives the same two range inputs
// (their input handlers post the same sliderCharChange payloads). x: left = min, right = max. y: top = min, bottom = max.
function buildCreatorPad(host, xKey, yKey, title, element) {
    const xr = document.getElementById('creatorRange_' + xKey), yr = document.getElementById('creatorRange_' + yKey);
    const inner = host.querySelector('.creator-matrix-replacement-inner');
    if (!xr || !yr || !inner) return;
    inner.classList.add('cx-has-pad');
    const wrap = document.createElement('div'); wrap.className = 'cx-padwrap';
    const head = document.createElement('p'); head.className = 'elemTitle cx-padtitle'; head.textContent = title;
    const top = document.createElement('span'); top.className = 'cx-padend cx-pad-t'; top.textContent = element.topValueName || '';
    const bottom = document.createElement('span'); bottom.className = 'cx-padend cx-pad-b'; bottom.textContent = element.bottomValueName || '';
    const left = document.createElement('span'); left.className = 'cx-padend cx-pad-l'; left.textContent = element.leftValueName || '';
    const right = document.createElement('span'); right.className = 'cx-padend cx-pad-r'; right.textContent = element.rightValueName || '';
    const pad = document.createElement('div'); pad.className = 'cx-pad'; pad.tabIndex = 0; pad.setAttribute('role', 'group'); pad.setAttribute('aria-label', title);
    const knob = document.createElement('i'); knob.className = 'cx-pad-knob'; pad.appendChild(knob);
    const readout = document.createElement('output'); readout.className = 'cx-padreadout'; readout.setAttribute('aria-live', 'polite');
    wrap.appendChild(readout);
    wrap.appendChild(head); wrap.appendChild(top); wrap.appendChild(left); wrap.appendChild(pad); wrap.appendChild(right); wrap.appendChild(bottom);
    host.insertBefore(wrap, inner);
    const paint = () => {
        const x = Math.max(0, Math.min(100, Number(xr.value) || 0));
        const y = Math.max(0, Math.min(100, Number(yr.value) || 0));
        pad.style.setProperty('--px', (x / 100).toFixed(4));
        pad.style.setProperty('--py', (y / 100).toFixed(4));
        readout.textContent = `${Math.round(x)}% × ${Math.round(y)}%`;
    };
    const setVal = (range, v) => {
        v = Math.max(0, Math.min(100, Math.round(v)));
        if (Number(range.value) === v) return;
        range.value = String(v);
        range.dispatchEvent(new Event('input', { bubbles: true }));
    };
    let rect = null, raf = 0, pending = null;
    const flush = () => { raf = 0; if (!pending) return; setVal(xr, pending.x * 100); setVal(yr, pending.y * 100); pending = null; paint(); };
    const move = ev => {
        if (!rect) return;
        pending = { x: Math.max(0, Math.min(1, (ev.clientX - rect.left) / Math.max(1, rect.width))), y: Math.max(0, Math.min(1, (ev.clientY - rect.top) / Math.max(1, rect.height))) };
        if (!raf) raf = requestAnimationFrame(flush);
    };
    pad.addEventListener('pointerdown', ev => {
        if (ev.button !== 0) return;
        rect = pad.getBoundingClientRect(); pad.classList.add('is-drag');
        try { pad.setPointerCapture(ev.pointerId); } catch (_) { /* ignore */ }
        move(ev); ev.preventDefault();
    });
    pad.addEventListener('pointermove', ev => { if (pad.classList.contains('is-drag')) move(ev); });
    const end = () => { pad.classList.remove('is-drag'); rect = null; flush(); };
    pad.addEventListener('pointerup', end); pad.addEventListener('pointercancel', end);
    pad.setAttribute('aria-label', title);   // mouse only: the pad has no keyboard shortcuts
    [xr, yr].forEach(r => r.addEventListener('input', paint));
    paint();
}

function createEditorMenu() {

    // Rebuild from scratch: a second showEditorMenu (double-clicked sub-item)
    // used to append a second copy of the sliders under the first.
    const editorList = document.getElementById('EditorMenuElemList');
    if (editorList) editorList.innerHTML = '';

    EditorElem.forEach(elem => {

        titleMenu = document.getElementById('titleEditorMenu');
        const titleText = String(elem.name ?? '');
        titleMenu.textContent = titleText.startsWith('@@') && typeof JrsI18n !== 'undefined' && typeof JrsI18n.t === 'function'
            ? JrsI18n.t(titleText.slice(2), titleText.slice(2))
            : titleText;

        elem.division.forEach(div => {

            const editorContainer = document.getElementById('EditorMenuElemList');
            const editorElement = document.createElement('div');
            editorElement.classList.add('EditorMenuElem');

            editorElement.innerHTML = `
                    <div class="EditorTitle">

                        <img src="${creatorEscapeAttr(div.icon)}" alt="${JrsI18n.t("character_camera_icon", "Camera Icon")}">
                        <h2>${creatorEscapeHtml(div.name)}</h2>


                    </div>

                    <img src="img/separator.png" alt="" class="separatorEditor">`;
            editorContainer.appendChild(editorElement);


            div.elements.forEach(element => {

                if (element.type === "matrix") {

                    const editorContainer = document.getElementById('EditorMenuElemList');
                    const sliderReplacementContainer = document.createElement('div');
                    sliderReplacementContainer.classList.add('creator-matrix-replacement');

                    const xSliderKey = safeCreatorDomId(`${div.id}_${element.id}_${element.XHashes}`);
                    const ySliderKey = safeCreatorDomId(`${div.id}_${element.id}_${element.YHashes}`);

                    const xStartValue = clampCreatorPercent((Number(element.startPositionX ?? 0.5)) * 100);
                    const yStartValue = clampCreatorPercent((Number(element.startPositionY ?? 0.5)) * 100);

                    const xTitle = prettyCreatorExpressionName(element.XHashes);
                    const yTitle = prettyCreatorExpressionName(element.YHashes);

                    sliderReplacementContainer.innerHTML = `
                        <div class="creator-matrix-replacement-inner" id="matrixContainer_${div.id}_${element.id}">
                            ${buildCreatorExpressionSlider(xSliderKey, xTitle, element.leftValueName, element.rightValueName, xStartValue)}
                            ${buildCreatorExpressionSlider(ySliderKey, yTitle, element.topValueName, element.bottomValueName, yStartValue)}
                        </div>`;

                    editorContainer.appendChild(sliderReplacementContainer);

                    bindCreatorExpressionSlider(xSliderKey, element.XHashes);
                    bindCreatorExpressionSlider(ySliderKey, element.YHashes);
                    buildCreatorPad(sliderReplacementContainer, xSliderKey, ySliderKey, xTitle + ' / ' + yTitle, element);

                } else if (element.type === "slider") {


                    const editorContainer = document.getElementById('EditorMenuElemList');
                    const sliderContainer = document.createElement('div');
                    sliderContainer.classList.add('sliderContainer');

                    sliderContainer.innerHTML = `
                        <div class="styleElem unselectable cx-expr" data-cap-raw="1">
                            <p class="elemTitle"></p>
                            <div class="sliderDiv">
                                <p class="sliderValue unselectable" id="sliderValue_editorChar_${element.id}">${creatorNum(element.startValue, 50, 0, 100)}%</p>
                                <div class="sliderElem">
                                    <a id="left_arrow_editorChar_${element.id}" class="arrow"><img src="./img/arrow.png" alt=""></a>
                                    <input type="range" value="${creatorNum(element.startValue, 50, 0, 100)}" min="0" max="100" name="Variation" class="slider" id="slider_editorChar_${element.id}">
                                    <a id="right_arrow_editorChar_${element.id}" class="arrow"><img src="./img/arrow.png" alt="" style="transform: rotate(180deg);"></a>
                                </div>
                            </div>
                            <div class="jrow-ends"><span>${creatorEscapeHtml(element.leftValueName)}</span><span>${creatorEscapeHtml(element.rightValueName)}</span></div>
                        </div>`;

                    const edSlider = sliderContainer.querySelector('#slider_editorChar_' + element.id);
                    const edChip = sliderContainer.querySelector('#sliderValue_editorChar_' + element.id);
                    const edStep = d => { const v = Math.max(0, Math.min(100, Number(edSlider.value) + d)); if (v === Number(edSlider.value)) return; edSlider.value = String(v); edSlider.dispatchEvent(new Event('input', { bubbles: true })); };
                    sliderContainer.querySelector('#left_arrow_editorChar_' + element.id).addEventListener('click', e => { e.preventDefault(); edStep(-5); });
                    sliderContainer.querySelector('#right_arrow_editorChar_' + element.id).addEventListener('click', e => { e.preventDefault(); edStep(5); });
                    edSlider.addEventListener('input', () => { edChip.textContent = edSlider.value + '%'; });

                    editorContainer.appendChild(sliderContainer);

                    // Send data
                    document.getElementById('slider_editorChar_' + element.id).addEventListener('input', () => {
                        const slider = document.getElementById('slider_editorChar_' + element.id);
                        creatorPostControl('sliderCharChange', {
                            ElementID: element.id,
                            value: slider.value
                        });
                    });
                } else if (element.type === "slider_legacy") {

                    const globalAppearanceMenuElem = document.createElement('div');
                    globalAppearanceMenuElem.classList.add('GlobalSettingsElem');

                    globalAppearanceMenuElem.innerHTML = `
                <div class="styleElem unselectable" id="item_app_${div.id}_${element.id}">
                        <p class="elemTitle">${creatorEscapeHtml(element.name)}</p>
                        <div class="sliderDiv">
                            <p class="sliderValue unselectable" id="sliderValue_app_${div.id}_${element.id}">${JrsI18n.t("character_style", "Style")} ${element.value}</p>
                            <div class="sliderElem">
                                <a id="left_arrow_app_${div.id}_${element.id}" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_left", "Arrow left")}"></a>
                                <input type="range" min="1" max="${creatorNum(element.totalAmount, 1)}" value="${creatorNum(element.value, 1)}" class="slider" id="rangeGlobalApp_${div.id}_${element.id}">
                                <a id="right_arrow_app_${div.id}_${element.id}" class="arrow"><img src="./img/arrow.png" alt="${JrsI18n.t("character_arrow_right", "Arrow right")}" style="transform: rotate(180deg);"></a>
                            </div>
                        </div>
                    </div>`;

                    editorContainer.appendChild(globalAppearanceMenuElem);

                    updateRangeBackground('rangeGlobalApp_' + div.id + '_' + element.id);


                    document.getElementById('right_arrow_app_' + div.id + '_' + element.id).addEventListener('click', () => {
                        const slider = document.getElementById('rangeGlobalApp_' + div.id + '_' + element.id);
                        if (slider.value !== slider.max) {
                            slider.value = parseInt(slider.value) + 1;
                            document.getElementById('sliderValue_app_' + div.id + '_' + element.id).innerText = `${JrsI18n.t("character_style", "Style")} ${slider.value}`;
                            updateRangeBackground('rangeGlobalApp_' + div.id + '_' + element.id);
                        }

                        creatorPostControl('globalAppearance', {
                            item: slider.value,
                            elem: element.id
                        });
                    });

                    document.getElementById('left_arrow_app_' + div.id + '_' + element.id).addEventListener('click', () => {
                        const slider = document.getElementById('rangeGlobalApp_' + div.id + '_' + element.id);

                        if (slider.value !== slider.min) {
                            slider.value = parseInt(slider.value) - 1;
                            document.getElementById('sliderValue_app_' + div.id + '_' + element.id).innerText = `${JrsI18n.t("character_style", "Style")} ${slider.value}`;
                            updateRangeBackground('rangeGlobalApp_' + div.id + '_' + element.id);
                        }

                        creatorPostControl('globalAppearance', {
                            item: slider.value,
                            elem: element.id
                        });
                    });

                    document.getElementById('rangeGlobalApp_' + div.id + '_' + element.id).addEventListener('input', () => {
                        const slider = document.getElementById('rangeGlobalApp_' + div.id + '_' + element.id);
                        document.getElementById('sliderValue_app_' + div.id + '_' + element.id).innerText = `${JrsI18n.t("character_style", "Style")} ${slider.value}`;
                        updateRangeBackground('rangeGlobalApp_' + div.id + '_' + element.id);

                        creatorPostControl('globalAppearance', {
                            item: slider.value,
                            elem: element.id
                        });
                    });
                }

            });




        });

    });

};


///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
//                                       INDICATOR MNG                                               //
///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////

////////////////////////// UPDATE LINE POSITION //////////////////////////


////////////////////////// UPDATE POSITION OF THE DOT //////////////////////////

////////////////////////// CREATE (GENERATE) PIN FROM JSON //////////////////////////


// Body regions (Head / Face / Eyes / Mouth / Chest / Clothes / Legs) live as tabs in the appearance panel
// (#cxRegions, shown by the "Features" rail section) instead of floating cards around the ped. Same data
// (placeElem pins: id, name, subElem[]), same NUI callback (showEditorMenu) as the old pin sub-menu entries.
const CREATOR_REGION_FOCUS = {
    head: 'head', eyesandbrows: 'face', facial: 'face', mouth: 'face',
    upperbody: 'torso', lowerbody: 'legs', clothes: 'fullbody',
};
let creatorOpenRegion = null;

function resetCreatorPinMenus() {
    creatorOpenRegion = null;
    document.querySelectorAll('#cxRegions .cx-region.is-open').forEach(row => {
        row.classList.remove('is-open');
        const head = row.querySelector('.cx-region-head');
        if (head) head.setAttribute('aria-expanded', 'false');
    });
}

function creatorRegionLabel(text) {
    return (typeof JrsI18n !== 'undefined' && typeof JrsI18n.t === 'function' && typeof text === 'string' && text.startsWith('@@'))
        ? JrsI18n.t(text.slice(2), text)
        : String(text == null ? '' : text);
}

function setCreatorRegionOpen(row, open) {
    if (!row) return;
    document.querySelectorAll('#cxRegions .cx-region.is-open').forEach(other => {
        if (other !== row) {
            other.classList.remove('is-open');
            const h = other.querySelector('.cx-region-head');
            if (h) h.setAttribute('aria-expanded', 'false');
        }
    });
    row.classList.toggle('is-open', open);
    const head = row.querySelector('.cx-region-head');
    if (head) head.setAttribute('aria-expanded', open ? 'true' : 'false');
    creatorOpenRegion = open ? row.dataset.region : null;
    if (open) {
        const target = CREATOR_REGION_FOCUS[row.dataset.region];
        if (target) sendCreatorViewAction('focus', { target });
    }
}

function renderCreatorRegionTabs(pins) {
    const host = document.getElementById('cxRegions');
    if (!host) return;
    host.textContent = '';
    creatorOpenRegion = null;
    host.setAttribute('aria-label', JrsI18n.t('cx.regions.label', 'Body regions'));
    if (Array.isArray(pins) && pins.length) {
        const title = document.createElement('div');
        title.className = 'cx-group-title';
        title.setAttribute('data-i18n', 'cx.rail.regions');
        title.textContent = JrsI18n.t('cx.rail.regions', 'Features');
        host.appendChild(title);
    }
    (Array.isArray(pins) ? pins : []).forEach(pin => {
        if (!pin || pin.id === undefined || pin.id === null) return;
        const row = document.createElement('div');
        row.className = 'cx-region';
        row.dataset.region = String(pin.id);

        const head = document.createElement('button');
        head.type = 'button';
        head.className = 'cx-region-head';
        head.setAttribute('aria-expanded', 'false');
        const icon = document.createElement('img');
        icon.className = 'cx-region-icon';
        icon.alt = '';
        icon.src = getBodyPinIcon(pin.id);
        const label = document.createElement('span');
        label.className = 'cx-region-label';
        label.textContent = creatorRegionLabel(pin.name);
        const chev = document.createElement('span');
        chev.className = 'cx-region-chev';
        chev.setAttribute('aria-hidden', 'true');
        head.append(icon, label, chev);
        head.addEventListener('click', event => {
            event.preventDefault();
            setCreatorRegionOpen(row, !row.classList.contains('is-open'));
        });
        row.appendChild(head);

        const subs = document.createElement('div');
        subs.className = 'cx-region-subs';
        (Array.isArray(pin.subElem) ? pin.subElem : []).forEach(subElem => {
            const item = document.createElement('button');
            item.type = 'button';
            item.className = 'cx-region-sub';
            item.id = 'elem_under_' + subElem.id;
            item.textContent = creatorRegionLabel(subElem.name);
            item.addEventListener('click', event => {
                event.preventDefault();
                event.stopPropagation();
                $.post(`https://${GetParentResourceName()}/showEditorMenu`, JSON.stringify({
                    pinId: pin.id,
                    pinName: pin.name,
                    elemId: subElem.id,
                    subElemName: subElem.name
                }));
                resetCreatorPinMenus();
            });
            subs.appendChild(item);
        });
        row.appendChild(subs);
        host.appendChild(row);
    });

    // Up / Down / Home / End move between the region rows (and open sub-items), Enter / Space activate natively.
    if (host.dataset.keys !== '1') {
        host.dataset.keys = '1';
    }
    if (typeof window.CreatorTools !== 'undefined' && typeof window.CreatorTools.regionsChanged === 'function') {
        window.CreatorTools.regionsChanged();
    }
}

function createPin(pins) {
    renderCreatorRegionTabs(pins);
}

function getBodyPinIcon(pinId) {
    const id = String(pinId || '').toLowerCase();
    if (id === 'head') return './img/categories/head_male.png';
    if (id === 'eyesandbrows') return './img/icons/eye.png';
    if (id === 'facial') return './img/categories/skin.png';
    if (id === 'mouth') return './img/categories/barber.png';
    if (id === 'upperbody') return './img/categories/upper_male.png';
    if (id === 'lowerbody') return './img/categories/lower_male.png';
    if (id === 'clothes') return './img/categories/shirt.png';
    return './img/icons/variation_icon.png';
}


// Camera / ped control is mouse only now: see creator_view.js (drag = rotate, wheel = zoom, right-drag = move) and the camera dock buttons.



// Camera motion can bring a dot into a spot where the sides chosen at open
// time no longer work (for example after a zoom). Re-pick sides, but only when
// there is a real problem, nothing is hovered/pinned, and at most every 600 ms.
////////////////////////// SELECT CHAR PIN CREATOR //////////////////////////

////////////////////////// SUB MENU ELEMENTS //////////////////////////

////////////////////////// UPDATE POSITION OF THE PIN //////////////////////////

///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
//                                  LOAD SELECTED CHAR DATA                                          //
///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////



function formatSelectedNumber(value) {
    const numeric = Number(value);
    if (!Number.isFinite(numeric)) return '0';
    return new Intl.NumberFormat('en-US', { maximumFractionDigits: 2 }).format(numeric);
}

// One authority. This used to answer "Arabic" if ANY of getLocale(), JrsI18n,
// <html lang> or the body class still said so, which let a single lagging
// source hold the dynamic values in Arabic after switching back to English.
// locale-helper's applyLanguage() always runs last on a switch and keeps all
// of those in step, so its locale is the one to trust.
function isSelectedCharUiArabic() {
    if (typeof getLocale === 'function') return getLocale() === 'ar';
    if (typeof JrsI18n !== 'undefined') return JrsI18n.language === 'ar';
    return document.documentElement && document.documentElement.getAttribute('lang') === 'ar';
}

// Job identifiers are plain DB strings ('mining', 'police', ...). Reuse the
// same Arabic labels the base menu already uses for jobs (jrs_core html/locales/ar.js)
// so a job reads the same everywhere instead of falling back to a raw capitalized string.
const SELECTED_CHAR_JOB_LABELS_AR = {
    unemployed: (globalThis.JRS_AR.text_789f1eef077dafae),
    mining: (globalThis.JRS_AR.text_d98af91d6fc04e6b),
    police: (globalThis.JRS_AR.text_765633488defdd58),
    sheriff: (globalThis.JRS_AR.text_edaa2d0faf7ae9a7),
    doctor: (globalThis.JRS_AR.text_3bc9b7054ba47bc8),
    medic: (globalThis.JRS_AR.text_69b42c233bb00ac6),
    blacksmith: (globalThis.JRS_AR.text_30e35f8e150d9114),
    gunsmith: (globalThis.JRS_AR.text_1566d65d01a066b1),
    hunting: (globalThis.JRS_AR.text_4d6a7260bf51e14c),
    hunter: (globalThis.JRS_AR.text_13de2eea6ca7f93f),
    farmer: (globalThis.JRS_AR.text_a5b760696fbc1e8b),
    delivery: (globalThis.JRS_AR.text_5f7601bc4f2830a0),
    trainings: (globalThis.JRS_AR.text_473a0e92b97ce956),
    offpolice: (globalThis.JRS_AR.text_be20d81b05f76815),
    offdoctor: (globalThis.JRS_AR.text_be20d81b05f76815),
    fisherman: (globalThis.JRS_AR.text_52952080a1468153),
    woodcutter: (globalThis.JRS_AR.text_d232e5ab6fd95fa7),
    lumberjack: (globalThis.JRS_AR.text_d232e5ab6fd95fa7),
    horse_trainer: (globalThis.JRS_AR.text_d8445a4bda21ec7b),
    stable: (globalThis.JRS_AR.text_46e60bab8613b020),
    // From jrs_multijob locales/ar.lua (job_<name>_label).
    publicjobs: (globalThis.JRS_AR.text_2a69e6286675d3e6),
    trachboy: (globalThis.JRS_AR.text_703fd65f2f367957),
    oiler: (globalThis.JRS_AR.text_fdfaef3452d7d21f),
    mingold: (globalThis.JRS_AR.text_8d62df22447a5b8f),
    fisher: (globalThis.JRS_AR.text_52952080a1468153),
    legendary_hunter: (globalThis.JRS_AR.text_4c5ab52d8ad20af2),
    chicken: (globalThis.JRS_AR.text_b3f445fbfd7b80fe),
    beer: (globalThis.JRS_AR.text_b75e7ea3d1cdb780),
    herbalist: (globalThis.JRS_AR.text_e3582ce36e173dcf),
    moonshiner: (globalThis.JRS_AR.text_62f7636faa35471b),
    surfacecleaner: (globalThis.JRS_AR.text_10a0d7da9dc27590),
    radio_technician: (globalThis.JRS_AR.text_a59e33f5c118ef2c),
    undertaker: (globalThis.JRS_AR.text_91224262c9ef0069),
    cotton: (globalThis.JRS_AR.text_0a50d2b975fd3159),
    mill: (globalThis.JRS_AR.text_b06fe9a1eace6dfa),
    conductor: (globalThis.JRS_AR.text_a391f23bbd996a7b),
    bountyhunter: (globalThis.JRS_AR.text_8c188d05f8e79846),
    valsheriff: (globalThis.JRS_AR.text_229d1ac868cc28be),
    valentine: (globalThis.JRS_AR.text_229d1ac868cc28be),
    bwsheriff: (globalThis.JRS_AR.text_655e25a7376ea6fb),
    rhdsheriff: (globalThis.JRS_AR.text_1f4b8f09cc78cfdf),
    armsheriff: (globalThis.JRS_AR.text_1642e0d74cd23506),
    twsheriff: (globalThis.JRS_AR.text_dc3c287f9fa87aee),
    stbsheriff: (globalThis.JRS_AR.text_72c500e2c927ae9e),
    sdsheriff: (globalThis.JRS_AR.text_02009ab60979953a),
    annsheriff: (globalThis.JRS_AR.text_e7675717fe75db99),
    sisika: (globalThis.JRS_AR.text_320f24a7960ca6c3),
    repguard: (globalThis.JRS_AR.text_a37f559c7c1676cf),
    horsetrainer: (globalThis.JRS_AR.text_e454339404e3bbcf),
    wagoncrafter: (globalThis.JRS_AR.text_d65fc4078e87544f),
    horsebreeder: (globalThis.JRS_AR.text_643337be6e88b820),
    explosives_expert: (globalThis.JRS_AR.text_dee62daf5c342992),
    guarma: (globalThis.JRS_AR.text_7fd2f080f21a80e8),
    bwfarmranch: (globalThis.JRS_AR.text_984443091de924d1),
};

// Matches server.lua's LAST_LOCATION_POINTS town names to the Arabic names
// already used server-wide (jrs_core locales/ar.lua town_* keys).
const SELECTED_CHAR_LOCATION_LABELS_AR = {
    'Valentine': (globalThis.JRS_AR.text_67c59815cb3de0f6),
    'Saint Denis': (globalThis.JRS_AR.text_dc10668440b48a77),
    'Blackwater': (globalThis.JRS_AR.text_f03ad637a657f469),
    'Rhodes': (globalThis.JRS_AR.text_c585219335a83208),
    'Strawberry': (globalThis.JRS_AR.text_b35743e205132019),
    'Armadillo': (globalThis.JRS_AR.text_f4351fca26d2221f),
    'Tumbleweed': (globalThis.JRS_AR.text_26c3158c320fbc4b),
    'Annesburg': (globalThis.JRS_AR.text_b465a07e52cf237c),
    'Van Horn': (globalThis.JRS_AR.text_b27a9638a7d4142e),
    'Emerald Ranch': (globalThis.JRS_AR.text_a7c3a210434f4415),
    'Lagras': (globalThis.JRS_AR.text_6acdda1739e06d20),
    'Wapiti Reservation': (globalThis.JRS_AR.text_94afc2abd3c7f519),
    'Colter': (globalThis.JRS_AR.text_0c357313a59e9a90),
    'Manzanita Post': (globalThis.JRS_AR.text_c8d381dd19ce0bb2),
    "MacFarlane's Ranch": (globalThis.JRS_AR.text_b5509b065fbd7c76),
    "Thieves' Landing": (globalThis.JRS_AR.text_df952e922c775a81),
    'Benedict Point': (globalThis.JRS_AR.text_7700d54cd3dea9fb),
    'Wallace Station': (globalThis.JRS_AR.text_7e41f4ce8996896c),
    'Riggs Station': (globalThis.JRS_AR.text_457918d4c38e81cc),
};

function formatSelectedLocation(lastLocation) {
    const isAr = isSelectedCharUiArabic();
    const raw = String(lastLocation || '').trim();
    if (!raw || raw.toLowerCase() === 'unknown') {
        return isAr ? (globalThis.JRS_AR.text_d44d443520df9771) : 'Unknown';
    }
    if (isAr && SELECTED_CHAR_LOCATION_LABELS_AR[raw]) {
        return SELECTED_CHAR_LOCATION_LABELS_AR[raw];
    }
    return raw;
}

function formatSelectedJob(job, grade) {
    const isAr = isSelectedCharUiArabic();
    const raw = String(job || (isAr ? (globalThis.JRS_AR.text_789f1eef077dafae) : 'unemployed')).trim();
    const key = raw.toLowerCase().replace(/[\s-]+/g, '_');
    if (key === 'unemployed') {
        return isAr ? (globalThis.JRS_AR.text_789f1eef077dafae) : 'Unemployed';
    }
    const readable = isAr && SELECTED_CHAR_JOB_LABELS_AR[key]
        ? SELECTED_CHAR_JOB_LABELS_AR[key]
        : raw.replace(/[_-]+/g, ' ').replace(/\b\w/g, letter => letter.toUpperCase());
    const numericGrade = Number(grade);
    const gradeLabel = isAr ? (globalThis.JRS_AR.text_c4768956ea92e2ae) : 'Grade';
    return Number.isFinite(numericGrade) && numericGrade > 0
        ? `${readable} · ${gradeLabel} ${numericGrade}`
        : readable;
}

function formatSelectedBirthDate(day, month, year) {
    const isAr = isSelectedCharUiArabic();
    const monthsEn = [
        'January', 'February', 'March', 'April', 'May', 'June',
        'July', 'August', 'September', 'October', 'November', 'December'
    ];
    const monthsAr = [
        (globalThis.JRS_AR.text_bc40bf9bf5db288f), (globalThis.JRS_AR.text_4c9195d55893ea80), (globalThis.JRS_AR.text_121f3712ae7c2f02), (globalThis.JRS_AR.text_b5021be42c23b9a0), (globalThis.JRS_AR.text_e490a80977c55b97), (globalThis.JRS_AR.text_f6c57592aa1d2217),
        (globalThis.JRS_AR.text_7f5c6765af3637c8), (globalThis.JRS_AR.text_47bea73f4ca8539b), (globalThis.JRS_AR.text_339eb2be71718ca2), (globalThis.JRS_AR.text_128ed0f7c9249594), (globalThis.JRS_AR.text_0b699e61fe99a3c1), (globalThis.JRS_AR.text_c22ea1f7f1562aec)
    ];
    const months = isAr ? monthsAr : monthsEn;

    const dayNumber = Number(day);
    const yearNumber = Number(year);
    let monthLabel = String(month ?? '').trim();
    const monthNumber = Number(monthLabel);

    if (Number.isFinite(monthNumber) && monthNumber >= 1 && monthNumber <= 12) {
        monthLabel = months[monthNumber - 1];
    } else if (monthLabel) {
        monthLabel = monthLabel.charAt(0).toUpperCase() + monthLabel.slice(1).toLowerCase();
    }

    if (!Number.isFinite(dayNumber) || !Number.isFinite(yearNumber) || !monthLabel) {
        return isAr ? (globalThis.JRS_AR.text_d44d443520df9771) : 'Unknown';
    }

    return `${String(dayNumber).padStart(2, '0')} ${monthLabel} ${yearNumber}`;
}

///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
//                                       GET CHAR DATA                                               //
///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////


function collectCharacterIdentity() {
    const birthDate = getCharacterBirthDateISO();
    let birthYear = '';
    let birthMonth = '';
    let birthDay = '';

    if (/^\d{4}-\d{2}-\d{2}$/.test(birthDate)) {
        const parts = birthDate.split('-');
        birthYear = parts[0];
        birthMonth = String(Number(parts[1]));
        birthDay = String(Number(parts[2]));
    }

    return {
        CharacterName: (document.getElementById('characterName')?.value || '').trim(),
        CharacterSurname: (document.getElementById('characterSurname')?.value || '').trim(),
        CharacterTitle: (document.getElementById('characterTitle')?.value || '').trim(),
        CharacterOccupation: (document.getElementById('characterOccupation')?.value || '').trim(),
        CharacterLore: (document.getElementById('characterLore')?.value || '').trim(),
        CharacterBirthDate: birthDate,
        CharacterBirthDay: birthDay,
        CharacterBirthMonth: birthMonth,
        CharacterBirthYear: birthYear,
        CharacterIsAPed: userPed,
        CharacterSex: userSex
    };
}

function setCreatorInputInvalid(id, invalid) {
    const element = document.getElementById(id);
    if (!element) return;
    element.classList.toggle('creator-input-invalid', invalid === true);
}

let CHARACTER_MINIMUM_AGE = 18;

// The world's own date, not the machine's. Red Dead is set in 1899, so a
// character's age is measured from there; bounding the picker with `new Date()`
// is what used to force players to enter a modern birth year. Config.WorldDate
// on the Lua side is the single source of truth and is fetched below - these
// are only the values used until it answers.
let CHARACTER_WORLD_YEAR = 1899;
let CHARACTER_WORLD_MONTH = 6;
let CHARACTER_WORLD_DAY = 1;
let CHARACTER_EARLIEST_BIRTH_YEAR = 1790;

const pad2 = (n) => String(n).padStart(2, '0');

// The server is the authority on this (a modified client could send anything),
// but the dropdowns already only offer years/days within range, and the form
// rejects an out-of-range date immediately instead of only after a server
// round-trip.
function isBirthDateOldEnough(isoDate) {
    const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(isoDate || ''));
    if (!match) return false;
    const [, y, m, d] = match.map(Number);
    if (y < CHARACTER_EARLIEST_BIRTH_YEAR) return false;
    let age = CHARACTER_WORLD_YEAR - y;
    if (CHARACTER_WORLD_MONTH < m || (CHARACTER_WORLD_MONTH === m && CHARACTER_WORLD_DAY < d)) age -= 1;
    return age >= CHARACTER_MINIMUM_AGE;
}

// Click-only date of birth (day/month/year). Not a native <select> or
// <input type="date">: in the RedM NUI overlay those open an OS-level popup
// that the game's cursor hook doesn't route clicks into, so the page stops
// responding to anything until the client is restarted. This renders the
// option list as plain DOM inside the page instead.
const birthDateState = { day: null, month: null, year: null };

function getCharacterBirthDateISO() {
    const { day, month, year } = birthDateState;
    if (!day || !month || !year) return '';
    return `${year}-${pad2(month)}-${pad2(day)}`;
}

function setBirthDateInvalid(invalid) {
    ['characterBirthDayButton', 'characterBirthMonthButton', 'characterBirthYearButton'].forEach(id => {
        document.getElementById(id)?.classList.toggle('creator-input-invalid', invalid === true);
    });
}

function daysInBirthMonth(year, month) {
    if (!year || !month) return 31;
    return new Date(Date.UTC(year, month, 0)).getUTCDate();
}

function buildBirthMonthOptions() {
    const isAr = isSelectedCharUiArabic();
    const monthsEn = [
        'January', 'February', 'March', 'April', 'May', 'June',
        'July', 'August', 'September', 'October', 'November', 'December'
    ];
    const monthsAr = [
        (globalThis.JRS_AR.text_bc40bf9bf5db288f), (globalThis.JRS_AR.text_4c9195d55893ea80), (globalThis.JRS_AR.text_121f3712ae7c2f02), (globalThis.JRS_AR.text_b5021be42c23b9a0), (globalThis.JRS_AR.text_e490a80977c55b97), (globalThis.JRS_AR.text_f6c57592aa1d2217),
        (globalThis.JRS_AR.text_7f5c6765af3637c8), (globalThis.JRS_AR.text_47bea73f4ca8539b), (globalThis.JRS_AR.text_339eb2be71718ca2), (globalThis.JRS_AR.text_128ed0f7c9249594), (globalThis.JRS_AR.text_0b699e61fe99a3c1), (globalThis.JRS_AR.text_c22ea1f7f1562aec)
    ];
    return (isAr ? monthsAr : monthsEn).map((label, index) => ({ value: index + 1, label }));
}

function buildBirthYearOptions() {
    const min = CHARACTER_EARLIEST_BIRTH_YEAR;
    const max = CHARACTER_WORLD_YEAR - CHARACTER_MINIMUM_AGE;
    const options = [];
    for (let year = max; year >= min; year--) options.push({ value: year, label: String(year) });
    return options;
}

function buildBirthDayOptions() {
    const total = daysInBirthMonth(birthDateState.year, birthDateState.month);
    const options = [];
    for (let day = 1; day <= total; day++) options.push({ value: day, label: pad2(day) });
    return options;
}

function renderDropdownOptions(listEl, options, selectedValue, onSelect) {
    if (!listEl) return;
    listEl.innerHTML = '';
    options.forEach(option => {
        const row = document.createElement('div');
        row.className = 'customDropdownOption';
        row.textContent = option.label;
        if (option.value === selectedValue) row.classList.add('selected');
        row.addEventListener('click', event => {
            event.preventDefault();
            event.stopPropagation();
            onSelect(option.value);
            closeAllBirthDropdowns();
        });
        listEl.appendChild(row);
    });
}

function closeAllBirthDropdowns() {
    document.querySelectorAll('.customDropdownList').forEach(el => el.classList.add('hidden'));
}

function toggleBirthDropdown(listEl) {
    if (!listEl) return;
    const isHidden = listEl.classList.contains('hidden');
    closeAllBirthDropdowns();
    if (isHidden) listEl.classList.remove('hidden');
}

function refreshBirthDropdowns() {
    const dayList = document.getElementById('characterBirthDayList');
    const monthList = document.getElementById('characterBirthMonthList');
    const yearList = document.getElementById('characterBirthYearList');
    const dayButton = document.getElementById('characterBirthDayButton');
    const monthButton = document.getElementById('characterBirthMonthButton');
    const yearButton = document.getElementById('characterBirthYearButton');
    if (!dayList || !monthList || !yearList || !dayButton || !monthButton || !yearButton) return;

    const minYear = CHARACTER_EARLIEST_BIRTH_YEAR;
    const maxYear = CHARACTER_WORLD_YEAR - CHARACTER_MINIMUM_AGE;
    if (birthDateState.year !== null && (birthDateState.year < minYear || birthDateState.year > maxYear)) {
        birthDateState.year = null;
    }

    const monthOptions = buildBirthMonthOptions();
    renderDropdownOptions(monthList, monthOptions, birthDateState.month, value => {
        birthDateState.month = value;
        setBirthDateInvalid(false);
        refreshBirthDropdowns();
        window.CreatorSimple?.setBirthDateField?.('m', value);
    });
    monthButton.textContent = birthDateState.month
        ? (monthOptions.find(option => option.value === birthDateState.month)?.label || '--')
        : '--';

    const yearOptions = buildBirthYearOptions();
    renderDropdownOptions(yearList, yearOptions, birthDateState.year, value => {
        birthDateState.year = value;
        setBirthDateInvalid(false);
        refreshBirthDropdowns();
        window.CreatorSimple?.setBirthDateField?.('y', value);
    });
    yearButton.textContent = birthDateState.year ? String(birthDateState.year) : '----';

    const totalDays = daysInBirthMonth(birthDateState.year, birthDateState.month);
    if (birthDateState.day !== null && birthDateState.day > totalDays) birthDateState.day = null;
    const dayOptions = buildBirthDayOptions();
    renderDropdownOptions(dayList, dayOptions, birthDateState.day, value => {
        birthDateState.day = value;
        setBirthDateInvalid(false);
        dayButton.textContent = pad2(value);
        window.CreatorSimple?.setBirthDateField?.('d', value);
    });
    dayButton.textContent = birthDateState.day ? pad2(birthDateState.day) : '--';
}

function initBirthDateDropdowns() {
    const dayButton = document.getElementById('characterBirthDayButton');
    const monthButton = document.getElementById('characterBirthMonthButton');
    const yearButton = document.getElementById('characterBirthYearButton');
    if (!dayButton || !monthButton || !yearButton) return;

    dayButton.addEventListener('click', event => {
        event.preventDefault();
        event.stopPropagation();
        toggleBirthDropdown(document.getElementById('characterBirthDayList'));
    });
    monthButton.addEventListener('click', event => {
        event.preventDefault();
        event.stopPropagation();
        toggleBirthDropdown(document.getElementById('characterBirthMonthList'));
    });
    yearButton.addEventListener('click', event => {
        event.preventDefault();
        event.stopPropagation();
        toggleBirthDropdown(document.getElementById('characterBirthYearList'));
    });

    document.addEventListener('click', event => {
        if (!event.target.closest('.customDropdown')) closeAllBirthDropdowns();
    });

    refreshBirthDropdowns();
}

document.addEventListener('DOMContentLoaded', () => {
    initBirthDateDropdowns();

    // Ask Lua for the configured world date; keep the defaults above if the
    // callback is unavailable (standalone browser preview, for instance).
    try {
        $.post(`https://${GetParentResourceName()}/getCreatorEra`, JSON.stringify({}), (era) => {
            if (!era || typeof era !== 'object') return;
            if (Number.isFinite(Number(era.year))) CHARACTER_WORLD_YEAR = Number(era.year);
            if (Number.isFinite(Number(era.month))) CHARACTER_WORLD_MONTH = Number(era.month);
            if (Number.isFinite(Number(era.day))) CHARACTER_WORLD_DAY = Number(era.day);
            if (Number.isFinite(Number(era.minimumAge))) CHARACTER_MINIMUM_AGE = Number(era.minimumAge);
            if (Number.isFinite(Number(era.earliestBirthYear))) CHARACTER_EARLIEST_BIRTH_YEAR = Number(era.earliestBirthYear);
            refreshBirthDropdowns();
            if (window.CreatorSimple && typeof window.CreatorSimple.worldChanged === 'function') window.CreatorSimple.worldChanged();
        });
    } catch (_) { /* preview outside RedM */ }
});

function validateCharacterIdentity(payload) {
    const required = [
        ['characterName', payload.CharacterName, 2],
        ['characterSurname', payload.CharacterSurname, 2]
    ];

    // Nickname and story are mandatory (server rule Config.Creator.RequireNickname / RequireLore).
    if (globalMenuStructure.CharacterNickname !== false) required.push(['characterTitle', payload.CharacterTitle, 2]);
    if (globalMenuStructure.CharacterLore !== false) required.push(['characterLore', payload.CharacterLore, 10]);

    let valid = true;
    required.forEach(([id, value, minLen]) => {
        const str = String(value || '').trim();
        const missing = str.length < (minLen || 1);
        setCreatorInputInvalid(id, missing);
        if (missing) valid = false;
    });

    const birthDateMissing = String(payload.CharacterBirthDate || '').trim() === '';
    const birthDateMalformed = !birthDateMissing && !/^\d{4}-\d{2}-\d{2}$/.test(payload.CharacterBirthDate);
    const birthDateTooYoung = !birthDateMissing && !birthDateMalformed && !isBirthDateOldEnough(payload.CharacterBirthDate);
    setBirthDateInvalid(birthDateMissing || birthDateMalformed || birthDateTooYoung);
    if (birthDateMissing || birthDateMalformed || birthDateTooYoung) valid = false;

    return valid;
}

function getCharData() {
    const payload = collectCharacterIdentity();

    // Keep the compatibility callback populated for any older creator code that
    // still reads these values later in the flow.
    $.post(`https://${GetParentResourceName()}/CharValues`, JSON.stringify(payload));
    return payload;
}

// Reset all character identity fields.
function resetCharData() {
    const fields = [
        'characterName',
        'characterSurname',
        'characterTitle',
        'characterLore'
    ];

    fields.forEach(id => {
        const element = document.getElementById(id);
        if (!element) return;
        element.value = '';
        element.classList.remove('creator-input-invalid');
    });

    birthDateState.day = null;
    birthDateState.month = null;
    birthDateState.year = null;
    setBirthDateInvalid(false);
    refreshBirthDropdowns();

    userPed = "false";
    loadPedStatus();
    userSex = "Male";
    loadSexStatus();
}

function loadPedStatus() {


    const PedVariation = document.getElementById('ped_selector');


    btnSelectPed = document.getElementById('SelectPed');

    if (userPed === "true") {

        btnSelectPed.classList.remove('hidden');

        PedVariation.innerHTML = `

                                    <p class="elemTitle">${JrsI18n.t("charCreation.playAsPedToggle", "Play as a ped")}</p>
                        <div class="sliderDiv">
                            <div class="sliderElemTypeTwo">
                                <a id="left_arrow_ped_selector" class="arrow"><img src="./img/arrow.png"
                                        alt=""></a>
                                <p class="sliderValueTypeTwo unselectable" id="sliderValue_ped_selector">${JrsI18n.t("ui.yes", "Yes")}</p>
                                <input type="range" min="0" max="1" value="1" class="hidden"
                                    id="rangeGlobal_ped_selector">
                                <a id="right_arrow_ped_selector" class="arrow"><img src="./img/arrow.png"
                                        alt="" style="transform: rotate(180deg);"></a>
                            </div>
                        </div>
        `;

        document.getElementById('right_arrow_ped_selector').addEventListener('click', () => {
            userPed = "false";
            loadPedStatus();
            loadCharCreationInputs();

        });

        document.getElementById('left_arrow_ped_selector').addEventListener('click', () => {
            userPed = "false";
            loadPedStatus();
            loadCharCreationInputs();


        });

        btnSelectPed.addEventListener('click', () => {
            $.post(`https://${GetParentResourceName()}/PedSelection`, JSON.stringify({}));
        });

        creatorPostControl('PedTrueFalse', { userPed });

    } else {

        btnSelectPed.classList.add('hidden');
        PedVariation.innerHTML = `

           <p class="elemTitle">${JrsI18n.t("charCreation.playAsPedToggle", "Play as a ped")}</p>
                        <div class="sliderDiv">
                            <div class="sliderElemTypeTwo">
                                <a id="left_arrow_ped_selector" class="arrow"><img src="./img/arrow.png"
                                        alt=""></a>
                                <p class="sliderValueTypeTwo unselectable" id="sliderValue_ped_selector">${JrsI18n.t("ui.no", "No")}</p>
                                <input type="range" min="0" max="1" value="0" class="hidden"
                                    id="rangeGlobal_ped_selector">
                                <a id="right_arrow_ped_selector" class="arrow"><img src="./img/arrow.png"
                                        alt="" style="transform: rotate(180deg);"></a>
                            </div>
                        </div>
        `;

        document.getElementById('right_arrow_ped_selector').addEventListener('click', () => {
            userPed = "true";
            loadPedStatus();
            loadCharCreationInputs();

        });

        document.getElementById('left_arrow_ped_selector').addEventListener('click', () => {
            userPed = "true";
            loadPedStatus();
            loadCharCreationInputs();
        });

        creatorPostControl('PedTrueFalse', { userPed });
    }

}


function loadSexStatus() {


    const SexVariation = document.getElementById('sex_selector');

    if (userSex === "Male") {

        SexVariation.innerHTML = `

                                    <p class="elemTitle">${JrsI18n.t("charSelect.sex", "Sex")}</p>
                        <div class="sliderDiv">
                            <div class="sliderElemTypeTwo">
                                <a id="left_arrow_sex_selector" class="arrow"><img src="./img/arrow.png"
                                        alt=""></a>
                                <p class="sliderValueTypeTwo unselectable" id="sliderValue_sex_selector">${JrsI18n.t("charSelect.male", "Male")}</p>
                                <input type="range" min="0" max="1" value="1" class="hidden"
                                    id="rangeGlobal_sex_selector">
                                <a id="right_arrow_sex_selector" class="arrow"><img src="./img/arrow.png"
                                        alt="" style="transform: rotate(180deg);"></a>
                            </div>
                        </div>
        `;

        document.getElementById('right_arrow_sex_selector').addEventListener('click', () => {
            creatorPostControl('sexStatusChanged', { currentSex: 'Female' });
        });

        document.getElementById('left_arrow_sex_selector').addEventListener('click', () => {
            creatorPostControl('sexStatusChanged', { currentSex: 'Female' });
        });

    } else {

        SexVariation.innerHTML = `

           <p class="elemTitle">${JrsI18n.t("charSelect.sex", "Sex")}</p>
                        <div class="sliderDiv">
                            <div class="sliderElemTypeTwo">
                                <a id="left_arrow_sex_selector" class="arrow"><img src="./img/arrow.png"
                                        alt=""></a>
                                <p class="sliderValueTypeTwo unselectable" id="sliderValue_sex_selector">${JrsI18n.t("charSelect.female", "Female")}</p>
                                <input type="range" min="0" max="1" value="1" class="hidden"
                                    id="rangeGlobal_sex_selector">
                                <a id="right_arrow_sex_selector" class="arrow"><img src="./img/arrow.png"
                                        alt="" style="transform: rotate(180deg);"></a>
                            </div>
                        </div>
        `;

        document.getElementById('right_arrow_sex_selector').addEventListener('click', () => {
            creatorPostControl('sexStatusChanged', { currentSex: 'Male' });
        });

        document.getElementById('left_arrow_sex_selector').addEventListener('click', () => {
            creatorPostControl('sexStatusChanged', { currentSex: 'Male' });
        });
    }

}


// Repaint every string this file builds itself. locale-helper's
// applyLanguage() calls window.onLocaleChanged after the static [data-i18n]
// labels are done, on every switch in either direction (language menu,
// /language, a server push), so no JS-built value keeps the previous language
// until its screen happens to be rebuilt. Nothing here posts to Lua:
// loadPedStatus() does (PedTrueFalse), so the ped stepper is relabelled in
// place rather than rebuilt.
function refreshCharacterUiLanguage() {
    // Not gated on the selector being visible: switching language from the
    // creation screen and then pressing Back only unhides the selector, which
    // would otherwise show English labels over Arabic values (or the reverse).
    loadSexStatus();
    updateLanguageSwitchLabel();

    const pedTitle = document.querySelector('#ped_selector .elemTitle');
    if (pedTitle) pedTitle.textContent = JrsI18n.t("charCreation.playAsPedToggle", "Play as a ped");
    const pedValue = document.getElementById('sliderValue_ped_selector');
    if (pedValue) pedValue.textContent = userPed === "true" ? JrsI18n.t("ui.yes", "Yes") : JrsI18n.t("ui.no", "No");

    refreshBirthDropdowns();

    document.querySelectorAll('.tone-slider-endpoints').forEach(el => {
        const spans = el.querySelectorAll('span');
        if (spans[0]) spans[0].textContent = JrsI18n.t("character_tone_light", "Light");
        if (spans[1]) spans[1].textContent = JrsI18n.t("character_tone_dark", "Dark");
    });
    const toneWord = JrsI18n.t("character_tone", "Tone");
    document.querySelectorAll('.tone-slider-caption, #sliderValue_app_skin_tone').forEach(el => {
        el.textContent = el.textContent.replace(/^.*?(?=\s*\d+\s*\/\s*\d+\s*$)/, toneWord);
    });

    const backButton = document.getElementById('CancelOutfit');
    const selectedSection = document.getElementById('SelectedOutfitSection');
    if (currentOutfitMode === 'clothing') {
        if (backButton) backButton.textContent = clothingGroupOpen
            ? JrsI18n.t("character_back_to_clothing_areas", "Back to Clothing Areas")
            : JrsI18n.t("character_back", "Back");
        if (selectedSection && !clothingGroupOpen) {
            selectedSection.textContent = JrsI18n.t("character_select_a_clothing_area", "Select a clothing area");
        }
    } else if (currentOutfitMode === 'barber') {
        if (backButton) backButton.textContent = barberGroupOpen
            ? JrsI18n.t("character_back_to_hair_face_areas", "Back to Hair & Face Areas")
            : JrsI18n.t("character_back", "Back");
        if (selectedSection && !barberGroupOpen) {
            selectedSection.textContent = JrsI18n.t("character_select_a_hair_or_face_area", "Select a hair or face area");
        }
    }
}

window.onLocaleChanged = refreshCharacterUiLanguage;


function loadCharCreationInputs() {

    //All containes
    const birthdayContainer = document.getElementById('BirthdayContainer');
    const loreContainer = document.getElementById('LoreContainer') || document.getElementById('characterLore');
    const nickContainer = document.getElementById('CharacterProfileContainer');
    const pedContainer = document.getElementById('ped_selector');
    const pedTitle = document.getElementById('PedTitle');
    const pedSeparator = document.getElementById('PedSeparator');
    const sexContainer = document.getElementById('sex_selector');


    //If Character birthday is enabled = ask the user
    if (globalMenuStructure.CharacterBirthday === true) {
        birthdayContainer.classList.remove('hidden');
    } else {

        birthdayContainer.classList.add('hidden');
    }

    if (nickContainer) nickContainer.classList.toggle('hidden', globalMenuStructure.CharacterNickname === false);

    //If Character lore is enabled = ask the user
    if (globalMenuStructure.CharacterLore === true) {
        loreContainer.classList.remove('hidden');
    } else {

        loreContainer.classList.add('hidden');
    }

    //If  Play as a ped is enabled = ask the user
    if (globalMenuStructure.playAsAPed === true) {
        pedContainer.classList.remove('hidden');
        pedTitle.classList.remove('hidden');
        pedSeparator.classList.remove('hidden');
    } else {

        pedContainer.classList.add('hidden');
        pedTitle.classList.add('hidden');
        pedSeparator.classList.add('hidden');
    }

    //If Character sex is enabled = ask the user
    if (globalMenuStructure.CharacterSex === true) {
        sexContainer.classList.remove('hidden');
    } else {

        sexContainer.classList.add('hidden');
    }

}

///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
//                                          LOAD PEDS                                                //
///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////

currentSelectedPed = 0;

// Load Items
function loadPeds() {
    creatorResetPostMemory();
    currentSelectedPed = 0;
    const itemsContainer = document.getElementById('PedListContainer');
    itemsContainer.innerHTML = '';

    pedsList.forEach(item => {


        const itemElem = document.createElement('div');
        itemElem.innerHTML = `
                    <div class="styleElem unselectable" id="item_${item.id}">
                        <p class="elemTitle">${creatorEscapeHtml(item.name)}</p>
                        <div class="sliderDiv">
                            <p class="sliderValue unselectable" id="sliderValue_${item.id}">${JrsI18n.t("character_style", "Style")} ${item.value}</p>
                            <div class="sliderElem">
                                <a id="left_arrow_${item.id}" class="arrow"><img src="./img/arrow.png" alt=""></a>
                                <input type="range" min="1" max="${item.totalAmount}" value="${item.value}" class="slider" id="rangeGlobal_${item.id}">
                                <a id="right_arrow_${item.id}" class="arrow"><img src="./img/arrow.png" alt="" style="transform: rotate(180deg);"></a>
                            </div>
                        </div>
                    </div>
                `;

        itemsContainer.appendChild(itemElem);

        updateRangeBackground('rangeGlobal_' + item.id);

        itemElem.addEventListener('click', () => {

            if (currentSelectedPed !== item.id) {
                currentSelectedPed = item.id;
                setCreatorStyleSelection(item.id);

                const slider = document.getElementById('rangeGlobal_' + item.id);
                creatorPostControl('pedValue', {
                    id: item.id,
                    item: slider ? slider.value : 1
                });

            }

        });

        document.getElementById('right_arrow_' + item.id).addEventListener('click', (event) => {
            event.preventDefault();
            event.stopPropagation();
            if (currentSelectedPed !== item.id) {
                currentSelectedPed = item.id;
                setCreatorStyleSelection(item.id);
            }
            const slider = document.getElementById('rangeGlobal_' + item.id);
            if (slider.value !== slider.max) {
                slider.value = parseInt(slider.value) + 1;
                document.getElementById('sliderValue_' + item.id).innerText = `${JrsI18n.t("character_style", "Style")} ${slider.value}`;

                updateRangeBackground('rangeGlobal_' + item.id);
            }

            creatorPostControl('pedValue', {
                id: item.id,
                item: slider.value
            });


        });

        document.getElementById('left_arrow_' + item.id).addEventListener('click', (event) => {
            event.preventDefault();
            event.stopPropagation();
            if (currentSelectedPed !== item.id) {
                currentSelectedPed = item.id;
                setCreatorStyleSelection(item.id);
            }
            const slider = document.getElementById('rangeGlobal_' + item.id);
            if (slider.value !== slider.min) {
                slider.value = parseInt(slider.value) - 1;
                document.getElementById('sliderValue_' + item.id).innerText = `${JrsI18n.t("character_style", "Style")} ${slider.value}`;

                updateRangeBackground('rangeGlobal_' + item.id);

            }

            creatorPostControl('pedValue', {
                id: item.id,
                item: slider.value
            });


        });

        // document.getElementById('rangeGlobal_' + item.id).addEventListener('input', () => {
        //     const slider = document.getElementById('rangeGlobal_' + item.id);
        //     document.getElementById('sliderValue_' + item.id).innerText = `${JrsI18n.t("character_style", "Style")} ${slider.value}`;

        //     $.post(`https://${GetParentResourceName()}/itemValue`, JSON.stringify({
        //         category: item.id, menu: item.category,,
        //         item: slider.value
        //     }));
        // });

        const pedRange = document.getElementById('rangeGlobal_' + item.id);
        pedRange.addEventListener('pointerdown', event => {
            event.stopPropagation();
            if (currentSelectedPed !== item.id) {
                currentSelectedPed = item.id;
                setCreatorStyleSelection(item.id);
            }
        });
        pedRange.addEventListener('click', event => event.stopPropagation());

        document.getElementById('rangeGlobal_' + item.id).addEventListener('input', () => {
            const slider = document.getElementById('rangeGlobal_' + item.id);
            document.getElementById('sliderValue_' + item.id).innerText = `${JrsI18n.t("character_style", "Style")} ${slider.value}`;

            updateRangeBackground('rangeGlobal_' + item.id);
            creatorPostControl('pedValue', {
                id: item.id,
                item: slider.value
            });
        });

        document.getElementById('rangeGlobal_' + item.id).addEventListener('change', () => {
            const slider = document.getElementById('rangeGlobal_' + item.id);
            creatorPostControl('pedValue', {
                id: item.id,
                item: slider.value
            });
        });
    });
}

// Search peds
function searchPeds() {
    const searchInput = document.getElementById('searchPed');
    const filter = searchInput.value.toLowerCase();
    const itemsContainer = document.getElementById('PedListContainer');
    const items = itemsContainer.getElementsByClassName('styleElem');

    for (let i = 0; i < items.length; i++) {
        const titleElement = items[i].getElementsByClassName('elemTitle')[0];
        if (titleElement) {
            const txtValue = titleElement.textContent || titleElement.innerText;
            if (txtValue.toLowerCase().indexOf(filter) > -1) {
                items[i].parentElement.style.display = "";
            } else {
                items[i].parentElement.style.display = "none";
            }
        }
    }
}

///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
//                                        LOAD CAMERA                                                //
///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////

function loadCameraMenu() {

    //NE PAS SUPPRIMER OU REMPLACER JSON LOCAL
    const cameraDatas = [
        {
            "cameraName": 'Z',
            "value": 154
        },
        {
            "cameraName": 'R',
            "value": 180
        }
    ]


    const camContainer = document.querySelector('.CameraList');
    // Clone and replace container to remove all old event listeners
    const newContainer = camContainer.cloneNode(false);
    camContainer.parentNode.replaceChild(newContainer, camContainer);

    cameraDatas.forEach(cam => {


        const camElem = document.createElement('div');
        camElem.classList.add('CamElem');

        camElem.innerHTML = `

                <p class="unselectable">${creatorEscapeHtml(cam.cameraName)}</p>
                <div class="unselectable">

                    <a id="left_arrow_cam_${cam.cameraName}" class="arrow"><img src="./img/arrow.png" alt=""></a>
                    <input type="range" value="${creatorNum(cam.value, 1, 1, 360)}" min="1" max="360" name="Variation" class="contRange" id="camRange_${cam.cameraName}">
                    <a id="right_arrow_cam_${cam.cameraName}" class="arrow"><img src="./img/arrow.png" alt="" style="transform: rotate(180deg);"></a>

                </div>`;

        newContainer.appendChild(camElem);

        document.getElementById('right_arrow_cam_' + cam.cameraName).addEventListener('click', () => {
            const slider = document.getElementById('camRange_' + cam.cameraName);
            if (slider.value !== slider.max) {
                slider.value = parseInt(slider.value) + 1;
            }



            creatorPostControl('cameraChange', {
                cameraName: cam.cameraName,
                value: slider.value
            });
        });

        document.getElementById('left_arrow_cam_' + cam.cameraName).addEventListener('click', () => {
            const slider = document.getElementById('camRange_' + cam.cameraName);
            if (slider.value !== slider.min) {
                const slider = document.getElementById('camRange_' + cam.cameraName);
                if (slider.value !== slider.min) {
                    slider.value = parseInt(slider.value) - 1;
                }
            }

            creatorPostControl('cameraChange', {
                cameraName: cam.cameraName,
                value: slider.value
            });
        });

        document.getElementById('camRange_' + cam.cameraName).addEventListener('input', () => {
            const slider = document.getElementById('camRange_' + cam.cameraName);

            creatorPostControl('cameraChange', {
                cameraName: cam.cameraName,
                value: slider.value
            });
        });

    });

}


///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
//                                        SPAWN MENU                                                 //
///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////

function escapeSpawnHtml(value) {
    return String(value ?? '')
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;')
        .replace(/'/g, '&#039;');
}

function formatSpawnLabel(template, values) {
    let output = String(template || '');
    values.forEach(value => {
        output = output.replace('%s', () => String(value));
    });
    return output;
}

// The book's copy is Config.SpawnBook in English, with an optional Arabic twin
// under i18n.ar. A field the translation leaves out still reads in English.
function spawnBookLanguage() {
    if (window.JrsI18n && window.JrsI18n.language) return window.JrsI18n.language;
    return typeof getLocale === 'function' ? getLocale() : 'en';
}

function spawnLocalized(source, field) {
    if (!source) return '';
    const translated = source.i18n && source.i18n[spawnBookLanguage()];
    if (translated && typeof translated[field] === 'string' && translated[field] !== '') {
        return translated[field];
    }
    return source[field] ?? '';
}

function spawnLocalizedCity(location) {
    const out = {};
    ['name', 'tagline', 'description', 'region', 'climate', 'economy', 'danger'].forEach(field => {
        out[field] = String(spawnLocalized(location, field) ?? '');
    });
    return out;
}

// ---- spawn atlas (new-character destination picker) -------------------------
// Built entirely with DOM calls: config text is never parsed as HTML and no
// handler carries data. Optional per-city fields (all have defaults, see
// HANDOFF_spawn.md): dangerLevel 1-3, climateType, services[], tags[], recommended.

function spawnTr(key, fallback) {
    return (window.JrsI18n && typeof window.JrsI18n.t === 'function') ? window.JrsI18n.t(key, fallback) : fallback;
}

function spawnEl(tag, cls, text, attrs) {
    const node = document.createElement(tag);
    if (cls) node.className = cls;
    if (text !== undefined && text !== null && text !== '') node.textContent = String(text);
    if (attrs) {
        Object.keys(attrs).forEach(name => {
            if (attrs[name] !== undefined && attrs[name] !== null) node.setAttribute(name, String(attrs[name]));
        });
    }
    return node;
}

function spawnSvg(pathData, cls) {
    const ns = 'http://www.w3.org/2000/svg';
    const svg = document.createElementNS(ns, 'svg');
    svg.setAttribute('viewBox', '0 0 24 24');
    svg.setAttribute('aria-hidden', 'true');
    if (cls) svg.setAttribute('class', cls);
    const path = document.createElementNS(ns, 'path');
    path.setAttribute('d', pathData);
    svg.appendChild(path);
    return svg;
}

const SPAWN_ICONS = {
    left: 'M15 5l-7 7 7 7',
    right: 'M9 5l7 7-7 7',
    hot: 'M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM12 2.5v2.5M12 19v2.5M2.5 12H5M19 12h2.5M5.3 5.3l1.8 1.8M16.9 16.9l1.8 1.8M5.3 18.7l1.8-1.8M16.9 7.1l1.8-1.8',
    warm: 'M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM12 3v2M12 19v2M3 12h2M19 12h2',
    cold: 'M12 3v18M4.2 7.5l15.6 9M19.8 7.5L4.2 16.5',
    humid: 'M12 3.5C9 8 6.5 10.8 6.5 14a5.5 5.5 0 0 0 11 0c0-3.2-2.5-6-5.5-10.5z',
    mild: 'M7 18h10a3.5 3.5 0 0 0 .4-7A5 5 0 0 0 7.8 9.6 4.2 4.2 0 0 0 7 18z',
    pin: 'M12 21s6-5.5 6-11a6 6 0 0 0-12 0c0 5.5 6 11 6 11zM12 7.5a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5z',
};

// Only files under img/ with a picture extension are ever used as <img src>.
function spawnSafeImage(path) {
    const value = String(path || '');
    if (!/^img\/[A-Za-z0-9_\-\/]+\.(png|jpe?g|webp)$/i.test(value) || value.indexOf('..') !== -1) return '';
    return `./${value}`;
}

// 1 low / 2 moderate / 3 high, 0 = not rated. Explicit field first, then the
// English (base) danger text - never the translated one, so the rating does not
// change with the language.
function spawnDangerLevel(location) {
    const explicit = location && location.dangerLevel;
    if (typeof explicit === 'number' && Number.isFinite(explicit)) return Math.max(0, Math.min(3, Math.round(explicit)));
    const text = String(typeof explicit === 'string' && explicit !== '' ? explicit : (location && location.danger) || '').toLowerCase();
    if ((new RegExp(globalThis.JRS_AR.text_a4acf704b092b050, "")).test(text)) return 1;
    if ((new RegExp(globalThis.JRS_AR.text_9440cb1a3f6a432b, "")).test(text)) return 2;
    if ((new RegExp(globalThis.JRS_AR.text_0b8dddc892985f3e, "")).test(text)) return 3;
    return 0;
}

function spawnClimateType(location) {
    const allowed = ['hot', 'cold', 'humid', 'mild', 'warm'];
    const explicit = String((location && location.climateType) || '').toLowerCase();
    if (allowed.indexOf(explicit) !== -1) return explicit;
    const text = String((location && location.climate) || '').toLowerCase();
    if ((new RegExp(globalThis.JRS_AR.text_07ad6f2a7422f114, "")).test(text)) return 'hot';
    if ((new RegExp(globalThis.JRS_AR.text_ad561e21514dc726, "")).test(text)) return 'cold';
    if ((new RegExp(globalThis.JRS_AR.text_11cc632818434adc, "")).test(text)) return 'humid';
    if ((new RegExp(globalThis.JRS_AR.text_d902d8bdc281ce8e, "")).test(text)) return 'mild';
    if ((new RegExp(globalThis.JRS_AR.text_3796a9cf1544aae6, "")).test(text)) return 'warm';
    return '';
}

function spawnServiceList(location) {
    const raw = location && location.services;
    let keys = [];
    if (Array.isArray(raw)) keys = raw;
    else if (raw && typeof raw === 'object') keys = Object.keys(raw).filter(k => raw[k]);
    return keys
        .map(k => String(k).toLowerCase().replace(/[^a-z0-9_]/g, ''))
        .filter((k, i, all) => k !== '' && all.indexOf(k) === i)
        .slice(0, 10);
}

function spawnServiceLabel(key) {
    const fallback = key.replace(/_/g, ' ').replace(/^./, c => c.toUpperCase());
    return spawnTr(`jsel.svc.${key}`, fallback);
}

function spawnTagList(location) {
    const translated = location && location.i18n && location.i18n[spawnBookLanguage()];
    const raw = (translated && Array.isArray(translated.tags)) ? translated.tags : (location && location.tags);
    if (!Array.isArray(raw)) return [];
    return raw.map(tag => String(tag ?? '').trim().slice(0, 28)).filter(Boolean).slice(0, 4);
}

function spawnRiskPips(level) {
    const pips = spawnEl('span', `sb-pips level-${level}`, '', { 'aria-hidden': 'true' });
    for (let i = 1; i <= 3; i++) pips.appendChild(spawnEl('i', i <= level ? 'on' : ''));
    return pips;
}

// Language picker on the book. It is not a second language setting: a click
// goes through chooseLanguage(), the same path as the Character Selection
// overlay, so jrs_core saves it on the account and every resource follows.
function spawnLanguageToggleNode() {
    const options = (Array.isArray(languageOptions) && languageOptions.length)
        ? languageOptions
        : [{ code: 'en', native: 'English' }, { code: 'ar', native: (globalThis.JRS_AR.text_d274159863057eb5) }];
    const active = spawnBookLanguage();
    const group = spawnEl('div', 'sb-lang', '', { role: 'group', 'aria-label': spawnTr('spawn.language', 'Language') });
    options.forEach(entry => {
        const code = String((entry && entry.code) || '').replace(/[^A-Za-z_-]/g, '').slice(0, 8);
        if (!code) return;
        const btn = spawnEl('button', 'sb-lang-btn' + (code === active ? ' active' : ''),
            entry.native || entry.label || code, { type: 'button', lang: code, 'aria-pressed': code === active ? 'true' : 'false' });
        btn.addEventListener('click', event => {
            event.preventDefault();
            if (code !== spawnBookLanguage()) chooseLanguage(code);
        });
        group.appendChild(btn);
    });
    return group;
}

// Repaint the open book whenever the language changes, whichever screen or
// command changed it.
if (window.JrsI18n && typeof window.JrsI18n.onChange === 'function') {
    window.JrsI18n.onChange(() => {
        const menu = document.getElementById('SpawnMenu');
        if (menu && !menu.classList.contains('hidden')) loadSpawnLocations(false);
    });
}

function setSpawnLocation(index, requestPreview = true) {
    if (!spawnLocationList.length) return;
    const target = Number(index);
    if (!Number.isFinite(target)) return;
    actualLocationIndex = ((Math.trunc(target) % spawnLocationList.length) + spawnLocationList.length) % spawnLocationList.length;
    loadSpawnLocations(requestPreview);
}

// +1 = toward the end of the list. The layout stays physical in Arabic too
// (owner rule: city column on the left, left = previous, right = next), so the
// arrows step the same way in both languages and match their aria labels.
function spawnVisualStep(direction) {
    return direction;
}

function spawnBuildCityButton(city, index) {
    const text = spawnLocalizedCity(city);
    const btn = spawnEl('button', 'sf-city' + (index === actualLocationIndex ? ' active' : ''), '', {
        type: 'button', role: 'option', 'aria-selected': index === actualLocationIndex ? 'true' : 'false', 'aria-label': text.name,
    });
    const thumb = spawnEl('span', 'sf-city-thumb');
    const src = spawnSafeImage(city.image);
    if (src) thumb.appendChild(spawnEl('img', '', '', { src, alt: '', draggable: 'false' }));
    btn.appendChild(thumb);
    const body = spawnEl('span', 'sf-city-body');
    body.appendChild(spawnEl('span', 'sf-city-name', text.name, { dir: 'auto' }));
    body.appendChild(spawnEl('span', 'sf-city-region', text.region, { dir: 'auto' }));
    btn.appendChild(body);
    btn.appendChild(spawnRiskPips(spawnDangerLevel(city)));
    btn.addEventListener('click', () => setSpawnLocation(index, true));
    return btn;
}

function spawnFact(label, valueNode) {
    const fact = spawnEl('div', 'sf-fact');
    fact.appendChild(spawnEl('span', 'sf-fact-label', label));
    fact.appendChild(valueNode);
    return fact;
}

let spawnPrevPhoto = '';

function loadSpawnLocations(requestPreview = true) {
    const container = document.getElementById('SpawnMenu');
    if (!container) return;
    container.textContent = '';

    if (!spawnLocationList.length) {
        const empty = spawnEl('div', 'sb-empty');
        empty.appendChild(spawnEl('h1', '', spawnTr('spawn.noCitiesTitle', 'No Spawn Cities Enabled')));
        empty.appendChild(spawnEl('p', '', spawnTr('spawn.noCitiesBody', 'Enable at least one city in Config.SpawnBook.Cities.')));
        container.appendChild(empty);
        return;
    }

    if (!Number.isInteger(actualLocationIndex) || actualLocationIndex < 0 || actualLocationIndex >= spawnLocationList.length) {
        actualLocationIndex = 0;
    }

    const location = spawnLocationList[actualLocationIndex] || {};
    const total = spawnLocationList.length;
    const text = spawnLocalizedCity(location);
    const title = spawnLocalized(spawnBookConfig, 'title') || 'Choose Your Beginning';
    const subtitle = spawnLocalized(spawnBookConfig, 'subtitle');
    const selectText = formatSpawnLabel(spawnLocalized(spawnBookConfig, 'selectLabel') || 'Begin in %s', [text.name]);
    const level = spawnDangerLevel(location);
    const climate = spawnClimateType(location);
    const services = spawnServiceList(location);
    const tags = spawnTagList(location);
    const src = spawnSafeImage(location.image);

    // full-bleed photo (crossfade from the previous city) + ragged ink frame
    const bg = spawnEl('div', 'sf-bg', '', { 'aria-hidden': 'true' });
    if (spawnPrevPhoto && spawnPrevPhoto !== src) bg.appendChild(spawnEl('img', 'sf-bg-img', '', { src: spawnPrevPhoto, alt: '', draggable: 'false' }));
    if (src) bg.appendChild(spawnEl('img', 'sf-bg-img sf-bg-new', '', { src, alt: '', draggable: 'false' }));
    spawnPrevPhoto = src;
    container.appendChild(bg);
    container.appendChild(spawnEl('div', 'sf-shade', '', { 'aria-hidden': 'true' }));
    container.appendChild(spawnEl('div', 'sf-frame', '', { 'aria-hidden': 'true' }));

    const stage = spawnEl('div', 'sf');

    // ---- inline-start column: title, language, all cities, back + begin
    const side = spawnEl('aside', 'sf-side');
    const head = spawnEl('header', 'sf-head');
    head.appendChild(spawnLanguageToggleNode());
    head.appendChild(spawnEl('h1', 'sf-title', title, { dir: 'auto' }));
    if (subtitle) head.appendChild(spawnEl('p', 'sf-sub', subtitle, { dir: 'auto' }));
    side.appendChild(head);

    const list = spawnEl('nav', 'sf-list', '', { role: 'listbox', 'aria-label': spawnTr('jsel.sp.cities', 'Destinations') });
    spawnLocationList.forEach((city, i) => list.appendChild(spawnBuildCityButton(city || {}, i)));
    side.appendChild(list);

    const actions = spawnEl('div', 'sf-actions');
    const back = spawnEl('button', 'sf-btn', spawnTr('jsel.sp.back', spawnTr('ui.back', 'Back')), { type: 'button', id: 'spawnBackButton' });
    const begin = spawnEl('button', 'sf-btn sf-btn-primary', selectText, { type: 'button', id: 'spawnCharacter' });
    actions.appendChild(back);
    actions.appendChild(begin);
    side.appendChild(actions);
    stage.appendChild(side);

    // ---- hero: arrows, title, description, facts
    const hero = spawnEl('main', 'sf-hero');
    const prev = spawnEl('button', 'sf-arrow sf-arrow-left', '', { type: 'button', id: 'left_arrow_spawn', 'aria-label': spawnTr('spawn.previousCity', 'Previous city') });
    prev.appendChild(spawnSvg(SPAWN_ICONS.left));
    const next = spawnEl('button', 'sf-arrow sf-arrow-right', '', { type: 'button', id: 'right_arrow_spawn', 'aria-label': spawnTr('spawn.nextCity', 'Next city') });
    next.appendChild(spawnSvg(SPAWN_ICONS.right));
    hero.appendChild(prev);
    hero.appendChild(next);
    if (!src) hero.appendChild(spawnEl('span', 'sf-nophoto', spawnTr('jsel.sp.noImage', 'No picture')));

    const info = spawnEl('div', 'sf-info');
    const meta = spawnEl('div', 'sf-meta');
    meta.appendChild(spawnEl('span', 'sf-counter', formatSpawnLabel(spawnTr('jsel.sp.cityOf', '%s of %s'), [actualLocationIndex + 1, total])));
    if (location.recommended === true) meta.appendChild(spawnEl('span', 'sf-ribbon', spawnTr('jsel.sp.recommended', 'Recommended start')));
    tags.forEach(tag => meta.appendChild(spawnEl('span', 'sf-chip', tag, { dir: 'auto' })));
    info.appendChild(meta);
    info.appendChild(spawnEl('h2', 'sf-city-title', text.name, { dir: 'auto' }));
    if (text.tagline || subtitle) info.appendChild(spawnEl('p', 'sf-tagline', text.tagline || subtitle, { dir: 'auto' }));
    if (text.description) info.appendChild(spawnEl('p', 'sf-desc', text.description, { dir: 'auto' }));

    const facts = spawnEl('div', 'sf-facts');
    const region = spawnEl('span', 'sf-fact-value');
    region.appendChild(spawnSvg(SPAWN_ICONS.pin, 'sb-ico'));
    region.appendChild(spawnEl('span', '', text.region, { dir: 'auto' }));
    facts.appendChild(spawnFact(spawnTr('jsel.sp.region', 'Region'), region));
    const climateValue = spawnEl('span', 'sf-fact-value');
    if (climate) climateValue.appendChild(spawnSvg(SPAWN_ICONS[climate], 'sb-ico'));
    climateValue.appendChild(spawnEl('span', '', text.climate || (climate ? spawnTr(`jsel.sp.cl.${climate}`, '') : ''), { dir: 'auto' }));
    facts.appendChild(spawnFact(spawnTr('jsel.sp.climate', 'Climate'), climateValue));
    facts.appendChild(spawnFact(spawnTr('jsel.sp.economy', 'Economy'), spawnEl('span', 'sf-fact-value', text.economy, { dir: 'auto' })));
    const dangerValue = spawnEl('span', 'sf-fact-value sf-risk level-' + level);
    dangerValue.appendChild(spawnRiskPips(level));
    dangerValue.appendChild(spawnEl('span', '', text.danger || spawnTr(`jsel.sp.risk${level}`, ''), { dir: 'auto' }));
    facts.appendChild(spawnFact(spawnTr('jsel.sp.danger', 'Danger'), dangerValue));
    info.appendChild(facts);

    if (services.length) {
        const chips = spawnEl('div', 'sf-chips');
        services.forEach(key => chips.appendChild(spawnEl('span', 'sf-chip', spawnServiceLabel(key))));
        info.appendChild(chips);
    }
    hero.appendChild(info);
    stage.appendChild(hero);
    container.appendChild(stage);

    // What goes back to Lua: a 1-based id inside the list and the config key.
    const payload = {
        SpawnLocationId: Math.max(1, Math.min(total, Math.trunc(Number(location.id)) || (actualLocationIndex + 1))),
        SpawnLocationKey: typeof location.key === 'string' && location.key.length <= 64 ? location.key : '',
        SpawnLocationName: String(location.name || '').slice(0, 64),
    };

    if (requestPreview && spawnBookConfig.previewWorld === true) {
        creatorPostControl('spawnPreview', payload);
    }

    begin.addEventListener('click', event => {
        event.preventDefault();
        creatorPostAction(event.currentTarget, 'spawnCharacter', payload);
    });
    back.addEventListener('click', event => {
        event.preventDefault();
        creatorPostAction(event.currentTarget, 'BackToAppearanceFromSpawn', {});
    });
    // arrows sit on the photo's physical left / right; in RTL "left" is the next page
    next.addEventListener('click', () => setSpawnLocation(actualLocationIndex + spawnVisualStep(1), true));
    prev.addEventListener('click', () => setSpawnLocation(actualLocationIndex + spawnVisualStep(-1), true));

    const activeCity = list.querySelector('.sf-city.active');
    if (activeCity) {
        if (typeof activeCity.scrollIntoView === 'function') activeCity.scrollIntoView({ block: 'nearest' });
        try { activeCity.focus({ preventScroll: true }); } catch (_) { /* ignore */ }
    }
}


document.addEventListener('keydown', event => {
    const menu = document.getElementById('SpawnMenu');
    if (!menu || menu.classList.contains('hidden')) return;
    if (event.ctrlKey || event.altKey || event.metaKey) return;
    if (typeof isCreatorTextField === 'function' && isCreatorTextField(document.activeElement)) return;

    const key = event.key;
    const lower = String(key).toLowerCase();
    const target = event.target;
    // Enter on a focused button is that button's own click; city rows are the exception.
    const onOwnButton = target && target.tagName === 'BUTTON' && !(target.classList && target.classList.contains('sf-city'));

    if (false) {
    } else if (key === 'Escape') {
        event.preventDefault();
        document.getElementById('spawnBackButton')?.click();
    }
});


///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
//                                         DOM                                                       //
///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////

document.addEventListener('DOMContentLoaded', function () {

    // Do this before any optional UI binding. Even if a later optional element
    // is missing, Lua still learns that the Chromium document itself is ready.
    announceCharacterNuiReady(0);

    bindCreatorViewControls();
    syncCreatorViewControls();
    const creatorVisibilityTargets = new Set([
        'BodyPartsMenu', 'CharactersMenu', 'GlobalCharacterMenu', 'EditorMenu', 'PedSelectionMenu',
        'OutfitMenu', 'VariationSettings', 'TintSettings', 'CameraSettings'
    ]);
    // Pin visibility changes every render tick. Observing those (and the
    // controls we modify ourselves) repeatedly forced layout and re-synced UI.
    const creatorVisibilityObserver = new MutationObserver(records => {
        if (records.some(record => creatorVisibilityTargets.has(record.target.id))) {
            scheduleCreatorViewControlsSync();
        }
    });
    creatorVisibilityObserver.observe(document.body, { subtree: true, attributes: true, attributeFilter: ['class'] });
    loadPedStatus();
    loadSexStatus();
    loadCharCreationInputs();

    ['characterName', 'characterSurname', 'characterTitle', 'characterLore']
        .forEach(id => {
            const input = document.getElementById(id);
            input?.addEventListener('input', () => input.classList.remove('creator-input-invalid'));
            input?.addEventListener('change', () => input.classList.remove('creator-input-invalid'));
        });

    ////////////////////////// SEARCH FUNCTIONALITY //////////////////////////
    const searchPedInput = document.getElementById('searchPed');
    if (searchPedInput) {
        searchPedInput.addEventListener('input', searchPeds);
    }

    ////////////////////////// CANCEL APPEARANCE EDITOR //////////////////////////
    CancelAppearanceEditor = document.getElementById('CancelAppearanceEditor');
    if (CancelAppearanceEditor) {
        CancelAppearanceEditor.addEventListener('click', () => {
            if (document.getElementById('SaveSecondChance')?.dataset.creatorBusy === '1') return;
            creatorPostAction(CancelAppearanceEditor, 'CancelAppearanceEditor', {
                secondChanceMode: isSecondChanceMode
            }, response => {
                if (response?.ok === true) isSecondChanceMode = false;
            });
        });
    }

    ////////////////////////// SAVE SECOND CHANCE //////////////////////////
    const saveSecondChanceBtn = document.getElementById('SaveSecondChance');
    if (saveSecondChanceBtn) {
        const saveStatus = document.createElement('p');
        saveStatus.id = 'creatorSaveStatus';
        saveStatus.setAttribute('role', 'status');
        saveStatus.style.cssText = 'color:#c4c0b8;white-space:normal;font-size:14px;max-width:340px;';
        saveSecondChanceBtn.insertAdjacentElement('afterend', saveStatus);
        saveSecondChanceBtn.addEventListener('click', () => {
            if (saveSecondChanceBtn.dataset.creatorBusy === '1') return;
            saveStatus.textContent = t('appearance.saving', 'Saving appearance…');
            const request = creatorPostAction(saveSecondChanceBtn, 'SaveSecondChance', {}, response => {
                if (response?.ok === true) {
                    isSecondChanceMode = false;
                    saveStatus.textContent = '';
                } else {
                    saveStatus.textContent = response?.reason === 'session_expired'
                        ? t('appearance.sessionExpired', 'Editing session expired. Reopen the editor to save.')
                        : t('appearance.saveFailed', 'Could not confirm the save. Your editor remains open; please try again.');
                }
            });
            request?.fail(() => {
                saveStatus.textContent = t('appearance.saveFailed', 'Could not confirm the save. Your editor remains open; please try again.');
            });
        });
    }

    ////////////////////////// UNDRESS APPEARANCE EDITOR //////////////////////////
    const UndressAppearanceEditor = document.getElementById('UndressAppearanceEditor');
    if (UndressAppearanceEditor) {
        UndressAppearanceEditor.addEventListener('click', () => {
            hidePedListMenu();
            $.post(`https://${GetParentResourceName()}/UndressAppearanceEditor`, JSON.stringify({}));
        });
    }

    setActionButtonContent(document.getElementById('CancelAppearanceEditor'), t('ui.back', 'Back'), '↩');
    setActionButtonContent(document.getElementById('ResetAppearanceEditor'), t('ui.reset', 'Reset'), '↻');
    setActionButtonContent(document.getElementById('ContinueCreator'), t('character_next', 'Next'), '➜', true);

    ////////////////////////// RESET APPEARANCE EDITOR //////////////////////////
    const resetAppearanceButton = document.getElementById('ResetAppearanceEditor');
    resetAppearanceButton?.addEventListener('click', () => {

        document.getElementById('DeletionConfirmation')?.classList.remove('hidden');

        document.getElementById('DeletionConfirmation').innerHTML = `

                <div id = "DeletionConfirmationElem" >

                <div id = "DeletionConfirmationContent" >

                <div id="DeletionConfirmationTitle">

                    <h1 data-i18n="charSelect.deleteWarning">${t('charSelect.deleteWarning', 'Warning!')}</h1>
                    <p data-i18n="charCreation.resetWarning">${t('charCreation.resetWarning', 'Are you sure you want to cancel the procedure?')}</p>

                </div>

                <div id="DeletionConfirmationInteraction">

                    <a id="cancelResetChanges" class="button primary" data-i18n="ui.cancel">${t('ui.cancel', 'Cancel')}</a>
                    <a id="confirmResetChanges" class="button" data-i18n="ui.reset">${t('ui.reset', 'Reset')}</a>

                </div>

                </div>

                </div>
        `;

        //Accept Deletion
        document.getElementById('confirmResetChanges').addEventListener('click', () => {
            $.post(`https://${GetParentResourceName()}/resetAppearanceEditor`, JSON.stringify({}));
            document.getElementById('DeletionConfirmation').classList.add('hidden');
        });

        //Cancel Deletion
        document.getElementById('cancelResetChanges').addEventListener('click', () => {
            document.getElementById('DeletionConfirmation').classList.add('hidden');
        });

    });

    ////////////////////////// CANCEL CHARACTER EDITOR //////////////////////////
    document.getElementById('CancelCharEditor').addEventListener('click', () => {

        $.post(`https://${GetParentResourceName()}/cancelCharEditor`, JSON.stringify({}));

    });

    ////////////////////////// CANCEL CHARACTER EDITOR //////////////////////////
    document.getElementById('CancelCharCreation').addEventListener('click', () => {

        document.getElementById('DeletionConfirmation').classList.remove('hidden');

        document.getElementById('DeletionConfirmation').innerHTML = `

                <div id = "DeletionConfirmationElem" >

                <div id = "DeletionConfirmationContent" >

                <div id="DeletionConfirmationTitle">

                    <h1 data-i18n="charSelect.deleteWarning">${t('charSelect.deleteWarning', 'Warning!')}</h1>
                    <p data-i18n="charCreation.cancelWarning">${t('charCreation.cancelWarning', 'You will lose all changes. Are you sure?')}</p>

                </div>

                <div id="DeletionConfirmationInteraction">

                    <a id="cancelStopCreation" class="button primary" data-i18n="ui.cancel">${t('ui.cancel', 'Cancel')}</a>
                    <a id="confirmStopCreation" class="button" data-i18n="ui.confirm">${t('ui.confirm', 'Confirm')}</a>

                </div>

                </div>

                </div>
        `;

        //Accept Deletion
        document.getElementById('confirmStopCreation').addEventListener('click', () => {
            resetCharData();
            hideCharGlobalMenu();
            $.post(`https://${GetParentResourceName()}/cancelCharCreation`, JSON.stringify({}));
            document.getElementById('DeletionConfirmation').classList.add('hidden');
        });

        //Cancel Deletion
        document.getElementById('cancelStopCreation').addEventListener('click', () => {
            document.getElementById('DeletionConfirmation').classList.add('hidden');
        });

    });


    ////////////////////////// IDENTITY -> APPEARANCE //////////////////////////
    const nextChar = document.getElementById('NextChar');
    if (nextChar) {
        nextChar.addEventListener('click', event => {
            event.preventDefault();
            const payload = getCharData();
            if (!validateCharacterIdentity(payload)) return;

            creatorPostAction(nextChar, 'NextChar', payload, response => {
                let result = response;
                if (typeof result === 'string') {
                    try { result = JSON.parse(result); } catch (_) { result = {}; }
                }
                if (result && result.ok === false && result.field) {
                    setCreatorInputInvalid(result.field, true);
                }
            });
        });
    }

    ////////////////////////// APPEARANCE -> SPAWN //////////////////////////
    const continueCreator = document.getElementById('ContinueCreator');
    if (continueCreator) {
        continueCreator.addEventListener('click', event => {
            event.preventDefault();
            creatorPostAction(continueCreator, 'ContinueCreator', {});
        });
    }

    ////////////////////////// CANCEL PED SELECTION //////////////////////////
    cancelCharCreation = document.getElementById('CancelPedSelection');
    cancelCharCreation.addEventListener('click', () => {
        hidePedListMenu();
        $.post(`https://${GetParentResourceName()}/cancelPedSelection`, JSON.stringify({}));
    });


    document.getElementById('CancelOutfit').addEventListener('click', () => {
        if (currentOutfitMode === 'clothing' && clothingGroupOpen) {
            returnToClothingBodyAreas();
            return;
        }
        if (currentOutfitMode === 'barber' && barberGroupOpen) {
            returnToBarberBodyAreas();
            return;
        }
        $.post(`https://${GetParentResourceName()}/backToOutfitList`);
    });
});

window.addEventListener('load', () => announceCharacterNuiReady(0), { once: true });

////////////////////////// MATRIX POSITION //////////////////////////


// A French-written 2-D position picker used to sit here. Nothing called it, no page element carried its ids,
// and this creator drives those two expression hashes from ordinary sliders, so it was removed with its callback.

///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
//                                        MESSAGES                                                   //
///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////

function notifyCharacterPresentationReady(mode, token) {
    const numericToken = Number(token);
    if (!Number.isFinite(numericToken) || numericToken <= 0) return;

    const payload = {
        mode: String(mode || ''),
        token: numericToken
    };

    const postReady = (attempt = 0) => {
        let request;
        try {
            request = creatorPost('characterPresentationReady', payload);
        } catch (_) {
            if (attempt < 5) window.setTimeout(() => postReady(attempt + 1), 250);
            return;
        }
        if (request && typeof request.fail === 'function' && attempt < 5) {
            request.fail(() => window.setTimeout(() => postReady(attempt + 1), 250));
        }
    };

    // Two animation frames guarantee that class changes/pin creation have had
    // an opportunity to paint before the RedM loading overlay is removed.
    requestAnimationFrame(() => {
        requestAnimationFrame(() => {
            window.setTimeout(() => postReady(0), 50);
        });
    });
}


let loadingScreenSkipInterval = null;
let loadingScreenSkipDeadline = 0;

function setSelectorLoadingHold(enabled) {
    const menu = document.getElementById('JrsSel');
    if (!menu) return;
    menu.classList.toggle('jrs-loading-hold', enabled === true);
}

function hideLoadingScreenSkipOverlay(releaseSelector = false) {
    if (loadingScreenSkipInterval) {
        window.clearInterval(loadingScreenSkipInterval);
        loadingScreenSkipInterval = null;
    }
    loadingScreenSkipDeadline = 0;

    const overlay = document.getElementById('LoadingScreenSkipOverlay');
    const button = document.getElementById('LoadingScreenSkipButton');
    if (overlay) {
        overlay.classList.add('hidden');
        overlay.setAttribute('aria-hidden', 'true');
    }
    if (button) button.disabled = false;
    if (releaseSelector) setSelectorLoadingHold(false);
}

function showLoadingScreenSkipOverlay(label, seconds) {
    const overlay = document.getElementById('LoadingScreenSkipOverlay');
    const button = document.getElementById('LoadingScreenSkipButton');
    const timer = document.getElementById('LoadingScreenSkipTimer');
    if (!overlay || !button) return;

    const safeSeconds = Math.max(1, Number(seconds) || 60);
    const safeLabel = String(label || 'SKIP').trim() || 'SKIP';

    setSelectorLoadingHold(true);
    button.textContent = safeLabel;
    button.disabled = false;
    overlay.classList.remove('hidden');
    overlay.setAttribute('aria-hidden', 'false');

    loadingScreenSkipDeadline = Date.now() + (safeSeconds * 1000);
    const refreshTimer = () => {
        if (!timer) return;
        const remaining = Math.max(0, Math.ceil((loadingScreenSkipDeadline - Date.now()) / 1000));
        timer.textContent = JrsI18n.f("character_auto_continue_in", remaining);
    };

    if (loadingScreenSkipInterval) window.clearInterval(loadingScreenSkipInterval);
    refreshTimer();
    loadingScreenSkipInterval = window.setInterval(refreshTimer, 250);
}

function bindLoadingScreenSkipButton() {
    const button = document.getElementById('LoadingScreenSkipButton');
    if (!button || button.dataset.bound === '1') return;
    button.dataset.bound = '1';

    button.addEventListener('click', event => {
        event.preventDefault();
        event.stopPropagation();
        if (button.disabled) return;

        button.disabled = true;
        let request;
        try {
            request = creatorPost('characterSkipLoading', {});
        } catch (_) {
            button.disabled = false;
            return;
        }

        if (request && typeof request.fail === 'function') {
            request.fail(() => { button.disabled = false; });
        }
    });
}


// While Character Selection is intentionally held behind jrs_loadingscreen,
// jrs_character owns CEF focus so the SKIP button can be clicked. CEF focus is
// global, so clicks would otherwise stop reaching the loading-screen buttons.
// Forward every click outside SKIP back to the loading screen using normalized
// screen coordinates. This keeps TEAM/HINTS/NEWS/RULES/social/music controls
// interactive for the entire loading period.
let loadingScreenProxyBound = false;

function isLoadingScreenSkipVisible() {
    const overlay = document.getElementById('LoadingScreenSkipOverlay');
    return !!overlay && !overlay.classList.contains('hidden');
}

function bindLoadingScreenInteractionProxy() {
    if (loadingScreenProxyBound) return;
    loadingScreenProxyBound = true;

    document.addEventListener('click', event => {
        if (!isLoadingScreenSkipVisible()) return;

        const skipButton = document.getElementById('LoadingScreenSkipButton');
        if (skipButton && (event.target === skipButton || skipButton.contains(event.target))) {
            return;
        }

        const width = Math.max(1, window.innerWidth || document.documentElement.clientWidth || 1);
        const height = Math.max(1, window.innerHeight || document.documentElement.clientHeight || 1);
        const x = Math.min(1, Math.max(0, Number(event.clientX || 0) / width));
        const y = Math.min(1, Math.max(0, Number(event.clientY || 0) / height));

        // Do not let the click fall through to hidden Character Selection
        // controls while the external loading screen is still covering them.
        event.preventDefault();
        event.stopImmediatePropagation();

        try {
            creatorPost('loadingScreenProxyPointer', {
                action: 'click',
                x,
                y,
                button: Number(event.button || 0),
            });
        } catch (_) {
            // Never block the character UI if the loading resource is stopping.
        }
    }, true);
}

if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', () => {
        bindLoadingScreenSkipButton();
        bindLoadingScreenInteractionProxy();
    }, { once: true });
} else {
    bindLoadingScreenSkipButton();
    bindLoadingScreenInteractionProxy();
}

window.addEventListener('message', (event) => {

    if (event.data.type === 'placeElem') {
        pinElem = event.data.pins;
        showBodyPartsMenu();
        createPin(pinElem);
    }

    if (event.data.type === 'openSelectCharMenu') {
        pinPerso = Array.isArray(event.data.pinsSelectChar) ? event.data.pinsSelectChar : [];
        const holdForLoadingScreen = event.data.loadingHold === true;
        try {
            setSelectorLoadingHold(holdForLoadingScreen);
            if (holdForLoadingScreen) {
                setTimeout(() => {
                    setSelectorLoadingHold(false);
                    hideLoadingScreenSkipOverlay(true);
                }, 2000);
            }
            if (window.JRSSelectorMenu) window.JRSSelectorMenu.onPins(pinPerso, {
                canCreate: event.data.canCreate === true,
                currentCharacters: event.data.currentCharacters,
                maxCharacters: event.data.maxCharacters,
            });
        } catch (error) {
            console.error('[jrs_character] selector presentation error:', error);
            document.getElementById('JrsSel')?.classList.remove('hidden');
        }
        notifyCharacterPresentationReady('selector', event.data.loadingToken);
        requestAnimationFrame(() => requestCharacterFocusRecovery('selector-presented'));
    } else if (event.data.type === 'updateElemSelectCharMenu') {
        pinPerso = Array.isArray(event.data.pinsSelectChar) ? event.data.pinsSelectChar : [];
        if (window.JRSSelectorMenu) window.JRSSelectorMenu.onPins(pinPerso, null);
    }

    if (event.data.type === 'hideSelectCharMenu') {
        if (window.JRSSelectorMenu) window.JRSSelectorMenu.onHideSelect();
    }

    if (event.data.type === 'hideBodyPartsMenu') {
        hideBodyPartsMenu();
        renderCreatorRegionTabs([]);
    }


    if (event.data.type === 'showEditorMenu') {
        EditorElem = event.data.editor;
        showElementEditorMenu()
    } else if (event.data.type === 'hideEditorMenu') {
        hideElementEditorMenu();
    }

    if (event.data.type === 'showCharGlobalMenu') {
        // Check if this is Second Chance mode
        if (event.data.secondChanceMode) {
            isSecondChanceMode = true;
        } else {
            isSecondChanceMode = false;
        }
        try {
            if (event.data.charInputs && typeof event.data.charInputs === 'object') {
                globalMenuStructure = event.data.charInputs;
            }
            // Nickname and story are mandatory fields; Lua sends the flags (CharacterNickname / CharacterLore, default true).
            if (globalMenuStructure.CharacterLore === undefined) globalMenuStructure.CharacterLore = true;
            if (globalMenuStructure.CharacterNickname === undefined) globalMenuStructure.CharacterNickname = true;
            showCharGlobalMenu();
        } catch (error) {
            console.error('[jrs_character] creator presentation error:', error);
            document.getElementById('CharactersMenu')?.classList.remove('hidden');
        }
        notifyCharacterPresentationReady('creator', event.data.loadingToken);
        requestAnimationFrame(() => requestCharacterFocusRecovery('creator-presented'));
    }
    
    if (event.data.type === 'showLoadingScreenSkip') {
        showLoadingScreenSkipOverlay(event.data.label, event.data.seconds);
    } else if (event.data.type === 'hideLoadingScreenSkip') {
        hideLoadingScreenSkipOverlay(event.data.releaseSelector === true);
    }

    // Second Chance: Set the flag, the appearance menu will be opened by openEditAppearanceMenu
    if (event.data.type === 'showSecondChanceMenu') {
        creatorDebugLog("[SecondChance] Received showSecondChanceMenu message");
        isSecondChanceMode = true;
        creatorDebugLog("[SecondChance] isSecondChanceMode set to:", isSecondChanceMode);
        // showAppearanceMenu() will be called by openEditAppearanceMenu
    }
    else if (event.data.type === 'hideCharGlobalMenu') {
        hideCharGlobalMenu();
    }
    if (event.data.type === 'changeuserSex') {
        userSex = event.data.userSex;
        loadSexStatus();
    }
    //Get all character data
    if (event.data.type === 'getAllCharDatas') {
        getCharData();
    }

    //Reset all character data
    if (event.data.type === 'resetCharData') {
        resetCharData();
    }

    //Peds list Menu
    if (event.data.type === 'showPedsList') {
        pedsList = event.data.pedsList;
        showPedListMenu();
    }
    else if (event.data.type === 'hidePedsList') {
        hidePedListMenu();
    }

    // Open Outfit Menu
    if (event.data.type === "openOutfitMenu") {
        creatorDebugLog("open outfit menu")
        currentOutfitMode = event.data.mode || null;
        const outfitTitle = document.getElementById('OutfitMenuTitle');
        if (outfitTitle) {
            outfitTitle.textContent = event.data.title || (event.data.mode === 'clothing' ? JrsI18n.t("character_outfit_title_clothing", "CLOTHING") : JrsI18n.t("character_outfit_title_barber", "HAIR & BARBER"));
        }
        if (event.data.categories) {
            categories = event.data.categories;
        }

        // if (event.data.menu == "wearable") {
        //     this.document.getElementById('CreateOutfit').classList.add('cache');
        // }
        // else {
        //     this.document.getElementById('CreateOutfit').classList.remove('cache');
        // }

        outfitElemId = event.data.outfitId;

        if (event.data.menu == "modify") {
            menuType = "modify";
        }
        else {
            menuType = "default";
        }

        if (event.data.items) {
            items = event.data.items;
        }
        showOutfitMenu();

    }

    if (event.data.type === "updateClothingPins") {
        clothingPinData = Array.isArray(event.data.pins) ? event.data.pins : [];
        renderClothingBodyPins(clothingPinData);
    }

    if (event.data.type === "hideClothingPins") {
        clothingPinData = [];
        const clothingPins = document.getElementById('clothingPinContainer');
        if (clothingPins) clothingPins.innerHTML = '';
        const clothingBodySelector = document.getElementById('ClothingBodySelector');
        if (clothingBodySelector) clothingBodySelector.classList.add('hidden');
    }

    if (event.data.type === "updateBarberPins") {
        barberPinData = Array.isArray(event.data.pins) ? event.data.pins : [];
        renderBarberBodyPins(barberPinData);
    }

    if (event.data.type === "hideBarberPins") {
        barberPinData = [];
        const barberPins = document.getElementById('barberPinContainer');
        if (barberPins) barberPins.innerHTML = '';
        const barberBodySelector = document.getElementById('BarberBodySelector');
        if (barberBodySelector) barberBodySelector.classList.add('hidden');
    }

    // Close Outfit Menu
    if (event.data.type === "closeOutfitMenu") {
        creatorDebugLog("close outfit menu");
        // hideOutfitMenu already clears the integrated clothing/barber lists,
        // body pins, contextual controls and menu state. The old standalone
        // outfit-list function no longer exists in the integrated creator.
        hideOutfitMenu();
    }

    // Open Edit appearance Menu
    if (event.data.type === "openEditAppearanceMenu") {
        creatorDebugLog("open appearance menu")
        if (event.data.skinColours) {
            skinAppearanceMenu = event.data.skinColours;
        }

        if (event.data.appearanceMenu) {
            globalAppearanceMenu = event.data.appearanceMenu;
        }

        if (Array.isArray(event.data.eyeColours)) {
            eyeGlobalColours = event.data.eyeColours;
        }
        showAppearanceMenu();
    } else if (event.data.type === "hideEditAppearanceMenu") {
        hideAppearanceMenu();
    } else if (event.data.type === "hideGlobalCharacterMenu") {
        hideAppearanceMenu();
        isSecondChanceMode = false;
    }


    // Open Spawn Menu
    if (event.data.type === "openSpawnMenu") {
        creatorDebugLog("open spawn menu")
        if (event.data.spawnLocation) {
            spawnLocationList = event.data.spawnLocation;
        }
        spawnBookConfig = event.data.spawnBook || {};
        showSpawnMenu();
    } else if (event.data.type === "hideSpawnMenu") {
        hideSpawnMenu();
    }


    // Open Selected Menu
    if (event.data.type === "openSelectedCharMenu") {
        creatorDebugLog("open selected character menu")
        if (event.data.selectedDataChar) {
            showSelectedCharMenu(event.data.selectedDataChar);
        }

    } else if (event.data.type === "hideSelectedCharMenu") {
        hideSelectedCharMenu();
        if (window.JRSSelectorMenu) window.JRSSelectorMenu.onHideSelected();
    }

    // Load contextualDatas
    if (event.data.type === "contextualDatas") {

        // Convert to array if it's an object
        const contextualData = Array.isArray(event.data.data) ? event.data.data : [event.data.data];
        const contextualType = contextualData[0]?.contextual
        if (!isInlineOutfitContext()) showContextualMenu(contextualType);
        loadContextualDatas(contextualData);
        creatorDebugLog("Charger les données de l'item", contextualData);
    }

    // Hide contextualDatas
    if (event.data.type === "hidecontextualDatas") {
        creatorDebugLog("Cacher le contextuel");
        hideContextualMenu();
    }


    // Open Eye Menu
    if (event.data.type === "openEyesPersoMenu") {
        creatorDebugLog("open eye colour menu")
        if (event.data.eyesColours) {
            eyeAppearanceMenu = event.data.eyesColours;
            // The appearance page shows the same list, so keep both in sync.
            eyeGlobalColours = event.data.eyesColours;
            showEyesContextualMenu();
        }


    } else if (event.data.type === "hideEyesPersoMenu") {
        hideEyesContextualMenu();
    }
    window.requestAnimationFrame(syncCreatorViewControls);
});

///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////
//                                    LOAD RED INPUT                                                 //
///////////////////////////////////////////////////////////////////////////////////////////////////////
///////////////////////////////////////////////////////////////////////////////////////////////////////


function updateRangeBackground(rangeInput) {
    // The fill is a CSS custom property read by creator_v2.css. The old code
    // injected (and re-created on every input event) one <style> tag per
    // slider, which forced a style recalculation of the whole document while
    // dragging. Writing one inline property is much cheaper in CEF.
    const rangeInputElem = typeof rangeInput === 'string' ? document.getElementById(rangeInput) : rangeInput;
    if (!rangeInputElem) return;
    const staleStyle = document.getElementById('style_' + rangeInputElem.id);
    if (staleStyle && staleStyle.parentNode) staleStyle.parentNode.removeChild(staleStyle);

    const value = Number(rangeInputElem.value);
    const min = Number(rangeInputElem.min || 0);
    const max = Number(rangeInputElem.max || 100);
    const denominator = Math.max(max - min, 1);
    const percentage = Math.max(0, Math.min(100, ((value - min) / denominator) * 100));
    rangeInputElem.style.setProperty('--cx-fill', percentage.toFixed(2) + '%');
}

/* ---------------------------------------------------------------------------
   Language step
   ---------------------------------------------------------------------------
   The player picks the server language here, on the character screen, before
   any character is chosen. jrs_core owns the value (users.language); this block
   only renders the choice and reports it back.
   --------------------------------------------------------------------------- */

// Every screen the player can still be on before the character spawns.
const PRE_SPAWN_SCREENS = [
    'openSelectCharMenu',
    'showCharGlobalMenu',
    'openSpawnMenu',
    'openEditAppearanceMenu',
    'showEditorMenu',
];

let languageOptions = [];
let languageSelected = 'en';
let languageMandatory = false;

function renderLanguageOptions() {
    const host = document.getElementById('LanguageOptions');
    if (!host) return;

    host.innerHTML = '';

    languageOptions.forEach((entry) => {
        const option = document.createElement('a');
        option.href = '#';
        option.className = 'button languageOption';
        if (entry.code === languageSelected) {
            option.classList.add('selected');
        }
        option.setAttribute('data-language', entry.code);

        const native = document.createElement('span');
        native.className = 'languageNative';
        native.textContent = entry.native || entry.label || entry.code;
        option.appendChild(native);

        // The English name stays next to the native one so a player who landed
        // on the wrong language can still recognise the way back.
        if (entry.label && entry.label !== entry.native) {
            const label = document.createElement('span');
            label.className = 'languageLabel';
            label.textContent = entry.label;
            option.appendChild(label);
        }

        option.addEventListener('click', (event) => {
            event.preventDefault();
            chooseLanguage(entry.code);
        });

        host.appendChild(option);
    });
}

function chooseLanguage(code) {
    if (!code) return;
    languageSelected = code;

    // Repaint the character screen immediately; the server confirms right
    // after and pushes the same value back through setLanguage.
    if (typeof window.applyLanguage === 'function') {
        window.applyLanguage(code);
    }
    renderLanguageOptions();
    updateLanguageSwitchLabel();

    const menu = document.getElementById('LanguageMenu');
    if (menu) {
        const title = menu.querySelector('.language-menu-title') || menu.querySelector('h1');
        if (title) {
            title.textContent = (code === 'ar') ? (globalThis.JRS_AR.text_c8b5e58ffa0de8c9) : 'Saving language...';
        }
    }

    $.post(`https://${GetParentResourceName()}/selectLanguage`, JSON.stringify({ language: code }));
}

function showLanguageMenu(mandatory) {
    languageMandatory = mandatory === true;
    const menu = document.getElementById('LanguageMenu');
    if (!menu) return;
    renderLanguageOptions();
    menu.classList.remove('hidden');
    menu.setAttribute('aria-hidden', 'false');
    const closeBtn = document.getElementById('CloseLanguageMenu');
    if (closeBtn) {
        closeBtn.style.display = languageMandatory ? 'none' : 'inline-block';
    }
}

function hideLanguageMenu() {
    // While the first choice is still outstanding the step cannot be dismissed.
    if (languageMandatory) return;
    const menu = document.getElementById('LanguageMenu');
    if (!menu) return;
    menu.classList.add('hidden');
    menu.setAttribute('aria-hidden', 'true');
}

function setLanguageSwitchVisible(visible) {
    const action = document.getElementById('OpenLanguageMenu');
    if (!action) return;
    action.classList.toggle('hidden', visible !== true);
}

// Keeps the Character Info header's language button showing the language
// actually active right now, whichever path changed it (the switcher's own
// menu, the server pushing setLanguage/jrsLanguage, or a fresh page load).
function updateLanguageSwitchLabel() {
    const label = document.getElementById('OpenLanguageMenuLabel');
    if (!label) return;
    const code = languageSelected || spawnBookLanguage() || 'en';
    label.textContent = String(code).slice(0, 2).toUpperCase();
}

window.addEventListener('message', (event) => {
    const data = event.data || {};

    if (data.type === 'setLanguageOptions') {
        languageOptions = Array.isArray(data.languages) ? data.languages : [];
        if (data.current) {
            languageSelected = data.current;
            if (typeof window.applyLanguage === 'function') {
                window.applyLanguage(languageSelected);
            }
        }
        renderLanguageOptions();
        updateLanguageSwitchLabel();
    }

    if (data.type === 'setLanguage' || data.type === 'jrsLanguage' || data.action === 'jrsLanguage') {
        languageSelected = data.language || data.current || languageSelected;
        if (typeof window.applyLanguage === 'function') {
            window.applyLanguage(languageSelected);
        }
        renderLanguageOptions();
        updateLanguageSwitchLabel();
    }

    if (data.type === 'openLanguageMenu') {
        if (Array.isArray(data.languages) && data.languages.length) {
            languageOptions = data.languages;
        }
        if (data.current) languageSelected = data.current;
        showLanguageMenu(data.mandatory === true);
    }

    if (data.type === 'hideLanguageMenu') {
        languageMandatory = false;
        hideLanguageMenu();
    }

    if (data.type === 'showLanguageSwitch') {
        setLanguageSwitchVisible(data.visible === true);
    }

    // (Changing language used to disconnect the player so every resource
    // reloaded; it applies in place now, so there is no "resetting" state.)

    // The player can change language at any point before the character spawns,
    // so the switcher rides along with every pre-spawn screen: selection,
    // creation, appearance editing and the spawn-point picker. Telling the
    // client on each of them also covers the account with no characters, which
    // opens straight into creation and never sees the selector - that player
    // still gets the mandatory first-run language step.
    if (PRE_SPAWN_SCREENS.indexOf(data.type) !== -1) {
        setLanguageSwitchVisible(true);
        $.post(`https://${GetParentResourceName()}/languageScreenReady`, JSON.stringify({}));
    }

    // The character UI has closed for good and the player is entering the
    // world. The language can still be changed from here on a later visit, or
    // with /language - it applies live either way.
    if (data.type === 'hideLanguageSwitch') {
        languageMandatory = false;
        hideLanguageMenu();
        setLanguageSwitchVisible(false);
        $.post(`https://${GetParentResourceName()}/languageScreenClosed`, JSON.stringify({}));
    }
});

document.addEventListener('DOMContentLoaded', () => {
    const open = document.getElementById('OpenLanguageMenu');
    if (open) {
        open.addEventListener('click', (event) => {
            event.preventDefault();
            showLanguageMenu(false);
        });
    }
    updateLanguageSwitchLabel();

    const closeLang = document.getElementById('CloseLanguageMenu');
    if (closeLang) {
        closeLang.addEventListener('click', (event) => {
            event.preventDefault();
            hideLanguageMenu();
        });
    }

    const langMenu = document.getElementById('LanguageMenu');
    if (langMenu) {
        langMenu.addEventListener('click', (event) => {
            if (event.target === langMenu && !languageMandatory) {
                hideLanguageMenu();
            }
        });
    }
});
