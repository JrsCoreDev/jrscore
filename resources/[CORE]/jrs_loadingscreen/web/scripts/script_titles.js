import CONFIG from '../config_main.js';

// Title cards timed to the background video. Each cue is shown while
// video.currentTime is inside [START, END), so the text follows the cuts of the
// clip on every loop instead of drifting on a wall-clock timer.
const VIDEO_TITLES = {
    video: null,
    layer: null,
    cues: [],
    activeIndex: -1,
    activeEl: null,
    timer: null,

    init(video) {
        const cfg = CONFIG.VIDEO?.TITLES;
        if (!cfg?.ENABLE || this.timer || !video) return;

        this.layer = document.getElementById('video-titles');
        if (!this.layer) return;

        this.video = video;
        this.cues = (Array.isArray(cfg.CUES) ? cfg.CUES : [])
            .filter((cue) => Number(cue.END) > Number(cue.START));
        if (!this.cues.length) return;

        this.timer = setInterval(() => this.tick(), 80);
    },

    // The intro server name sits in the same spot for the first seconds; never
    // stack a title card on top of it.
    introVisible() {
        return document.getElementById('server-name')?.classList.contains('active')
            || document.getElementById('server-logo')?.classList.contains('active');
    },

    tick() {
        const video = this.video;
        if (!video || video.paused || video.readyState < 2) return;

        const t = video.currentTime;
        let index = this.cues.findIndex((cue) => t >= cue.START && t < cue.END);
        if (index !== -1 && this.introVisible()) index = -1;
        if (index === this.activeIndex) return;

        this.hideActive();
        this.activeIndex = index;
        if (index !== -1) this.show(this.cues[index]);
    },

    buildLetters(text) {
        const title = document.createElement('div');
        title.className = 'vt-title';
        [...String(text)].forEach((char, i) => {
            const span = document.createElement('span');
            span.className = 'vt-letter';
            span.textContent = char === ' ' ? ' ' : char;
            span.style.animationDelay = `${0.12 + i * 0.045}s`;
            title.appendChild(span);
        });
        return title;
    },

    line(className, text) {
        const el = document.createElement('div');
        el.className = className;
        el.textContent = text;
        return el;
    },

    show(cue) {
        const el = document.createElement('div');
        el.className = `vt-cue vt-${cue.STYLE === 'lower' ? 'lower' : 'center'}`;

        const band = document.createElement('div');
        band.className = 'vt-band';
        el.appendChild(band);

        if (cue.KICKER) el.appendChild(this.line('vt-kicker', cue.KICKER));
        if (cue.TITLE) el.appendChild(this.buildLetters(cue.TITLE));

        if (cue.SUB || cue.SUB_AR) {
            const rule = document.createElement('div');
            rule.className = 'vt-rule';
            rule.innerHTML = '<span></span><i>✦</i><span></span>';
            el.appendChild(rule);
        }

        if (cue.SUB) el.appendChild(this.line('vt-sub', cue.SUB));
        if (cue.SUB_AR) {
            const ar = this.line('vt-sub-ar', cue.SUB_AR);
            ar.dir = 'rtl';
            el.appendChild(ar);
        }

        this.layer.appendChild(el);
        // Next frame so the entry transition runs from the hidden state.
        requestAnimationFrame(() => el.classList.add('in'));
        this.activeEl = el;
    },

    hideActive() {
        const el = this.activeEl;
        this.activeEl = null;
        if (!el) return;
        el.classList.remove('in');
        el.classList.add('out');
        setTimeout(() => el.remove(), 700);
    },
};

export default VIDEO_TITLES;
