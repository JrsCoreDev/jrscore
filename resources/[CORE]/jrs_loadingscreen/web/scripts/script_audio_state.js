import CONFIG from '../config_main.js';

// Master mute / volume shared by the music player and the background video.
// Stored per viewer in localStorage; every access is guarded because storage
// can be blocked or empty in CEF.
const MASTER_MUTE_KEY = 'jrs_loadingscreen_master_muted';
const MASTER_VOLUME_KEY = 'jrs_loadingscreen_master_volume';
const LEGACY_MUTE_KEY = 'loadingscreen_muted';

const clampPercent = (value) => Math.min(100, Math.max(0, value));

export function readStoredMute() {
    try {
        const current = localStorage.getItem(MASTER_MUTE_KEY);
        if (current !== null) return current === 'true';
        return localStorage.getItem(LEGACY_MUTE_KEY) === 'true';
    } catch (_) {
        return false;
    }
}

// Returns 0-100.
export function readStoredVolume() {
    try {
        // Number(null) is 0, so an unset key must not read as "muted at 0".
        const saved = localStorage.getItem(MASTER_VOLUME_KEY);
        const stored = saved === null ? NaN : Number(saved);
        if (Number.isFinite(stored)) return clampPercent(stored);
    } catch (_) {}

    return clampPercent(Number(CONFIG.MUSIC?.VOLUME) || 0);
}

// volume is 0-1.
export function persistAudioState(muted, volume) {
    try {
        localStorage.setItem(MASTER_MUTE_KEY, String(muted));
        localStorage.removeItem(LEGACY_MUTE_KEY);
        localStorage.setItem(MASTER_VOLUME_KEY, String(Math.round(volume * 100)));
    } catch (_) {}
}
