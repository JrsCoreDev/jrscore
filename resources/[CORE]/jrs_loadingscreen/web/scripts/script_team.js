import SERVER from '../config_staff.js';
import LANGUAGE from './script_lang.js';

// Content in config_staff.js carries an optional _AR sibling per text field
// (NAME/NAME_AR, DESCRIPTION/DESCRIPTION_AR, ...). This reads whichever the
// active language calls for and falls back to the English field.
// Cards are built with createElement + textContent, so nothing in the config
// can ever become markup (a quote in an Arabic name is just a character).
const text = (entry, field) => String(LANGUAGE.pick(entry, field) ?? '');

// Card images must be local assets or https; anything else uses the default.
const safeImage = (src) => {
    const value = String(src || '');
    return /^(assets\/|https:\/\/)[^"'<>\s]*$/.test(value) ? value : 'assets/images/jrs_profile_fallback.jpg';
};

const el = (tag, className, content) => {
    const node = document.createElement(tag);
    if (className) node.setAttribute('class', className);
    if (content !== undefined) node.textContent = content;
    return node;
};

const img = (src, alt, className) => {
    const node = document.createElement('img');
    node.setAttribute('src', safeImage(src));
    node.setAttribute('alt', alt);
    node.setAttribute('class', className);
    return node;
};

// The four card carousels. `items` is the key in config_staff.js, `heading`
// the field used as card title, `flag` the open/closed state on TEAM_SYSTEM.
const CARD_KINDS = [
    { id: 'team', cardClass: 'team-card', items: 'CARDS', heading: 'NAME', image: true, role: true, flag: 'isTeamVisible' },
    { id: 'hints', cardClass: 'hint-card', items: 'HINTS', heading: 'NAME', image: true, flag: 'isHintsVisible' },
    { id: 'news', cardClass: 'news-card', items: 'NEWS', heading: 'TITLE', image: true, flag: 'isNewsVisible' },
    { id: 'rules', cardClass: 'rules-card', items: 'RULES', heading: 'TITLE', flag: 'isRulesVisible' },
];

// The four auto-scrolling side panels (same order as the page).
const FEEDS = {
    team: { items: 'CARDS', heading: 'NAME', fallback: 'STAFF' },
    rules: { items: 'RULES', heading: 'TITLE', fallback: 'RULE' },
    news: { items: 'NEWS', heading: 'TITLE', fallback: 'NEWS' },
    hints: { items: 'HINTS', heading: 'NAME', fallback: 'HINT' },
};

const TEAM_SYSTEM = {
    isTeamVisible: false,
    isHintsVisible: false,
    isNewsVisible: false,
    isRulesVisible: false,
    isDragging: false,
    startX: 0,
    currentRotation: 0,
    autoScrollInterval: null,
    idleTimeout: null,
    autoScrollSpeed: 0.2,
    sideFeedsBound: false,
    sideFeedTimers: { team: null, rules: null, news: null, hints: null },
    sideFeedIndexes: { team: 0, rules: 0, news: 0, hints: 0 },

    init: function () {
        CARD_KINDS.forEach((kind) => {
            document.getElementById(`btn-${kind.id}`)?.addEventListener('click', () => {
                this.toggleCards(kind.id);
            });
        });

        this.refreshLanguage();

        CARD_KINDS.forEach((kind) => this.setupDragScroll(`${kind.id}-cards-wrapper`));
        this.setupResponsiveResize();
    },

    // Re-render everything that carries copy. Called on init and when the
    // player switches language on the loading screen, so the cards and the
    // scrolling side feeds change over with the rest of the screen.
    refreshLanguage: function () {
        CARD_KINDS.forEach((kind) => this.generateCards(kind));
        this.generateSideFeeds();
    },

    generateCards: function (kind) {
        const wrapper = document.getElementById(`${kind.id}-cards-wrapper`);
        const items = SERVER[kind.items];
        if (!wrapper || !items) return;

        wrapper.replaceChildren();

        items.forEach((item, index) => {
            const heading = text(item, kind.heading);
            const card = el('div', kind.cardClass);
            card.dataset.index = index;

            if (kind.image) card.appendChild(img(item.IMAGE, heading, 'card-image'));
            card.appendChild(el('div', 'card-title', heading));
            if (kind.role) card.appendChild(el('div', 'card-role', text(item, 'ROLE')));
            card.appendChild(el('div', 'card-description', text(item, 'DESCRIPTION')));

            card.style.display = 'none';
            card.style.opacity = '0';
            wrapper.appendChild(card);
        });
    },

    generateSideFeeds: function () {
        Object.keys(FEEDS).forEach((type) => this.generateSideFeed(type));

        if (!this.sideFeedsBound) {
            this.sideFeedsBound = true;
            Object.keys(FEEDS).forEach((type) => {
                const panel = document.getElementById(`${type}-side-panel`);
                if (!panel) return;
                panel.addEventListener('mouseenter', () => this.stopSideFeed(type));
                panel.addEventListener('mouseleave', () => this.startSideFeed(type));
            });
        }
    },

    generateSideFeed: function (type) {
        const track = document.getElementById(`${type}-side-track`);
        if (!track) return;

        const feed = FEEDS[type];
        track.replaceChildren();
        this.sideFeedIndexes[type] = 0;

        (SERVER[feed.items] || []).forEach((item, index) => {
            const title = text(item, feed.heading) || feed.fallback;
            const card = el('div', `side-feed-card side-feed-card-${type}`);
            card.dataset.index = index;

            const copy = el('div', 'side-feed-copy');
            copy.appendChild(el('div', 'side-feed-card-title', title));

            if (type === 'team') {
                const role = text(item, 'ROLE');
                const description = text(item, 'DESCRIPTION');
                if (role) copy.appendChild(el('div', 'side-feed-card-subtitle', role));
                if (description) copy.appendChild(el('div', 'side-feed-card-description', description));
            } else {
                const description = text(item, 'DESCRIPTION');
                if (description) copy.appendChild(el('div', 'side-feed-card-description', description));
            }

            card.appendChild(img(item.IMAGE, title, 'side-feed-thumb'));
            card.appendChild(copy);
            track.appendChild(card);
        });

        requestAnimationFrame(() => this.updateSideFeed(type));
    },

    updateSideFeed: function (type) {
        const track = document.getElementById(`${type}-side-track`);
        const viewport = document.getElementById(`${type}-side-viewport`);
        if (!track || !viewport) return;

        const cards = Array.from(track.querySelectorAll('.side-feed-card'));
        const count = cards.length;
        if (!count) return;

        const activeIndex = ((this.sideFeedIndexes[type] % count) + count) % count;
        const step = Math.max(1, viewport.clientHeight / 3);

        cards.forEach((card, index) => {
            let delta = activeIndex - index;
            while (delta > count / 2) delta -= count;
            while (delta < -count / 2) delta += count;

            const distance = Math.abs(delta);
            const isVisible = distance <= 1.05;
            const y = delta * step;
            const scale = distance < 0.1 ? 1 : 0.88;
            const opacity = distance < 0.1 ? 1 : (isVisible ? 0.48 : 0);

            card.classList.toggle('is-visible', isVisible);
            card.classList.toggle('is-current', distance < 0.1);
            card.style.transform = `translateY(-50%) translateY(${y}px) scale(${scale})`;
            card.style.opacity = String(opacity);
            card.style.zIndex = String(30 - Math.round(distance * 5));
        });
    },

    startSideFeed: function (type) {
        this.stopSideFeed(type);

        const panelConfig = SERVER.SIDE_FEEDS?.[type.toUpperCase()];
        if (!panelConfig?.ENABLE) return;

        const track = document.getElementById(`${type}-side-track`);
        const cards = track ? track.querySelectorAll('.side-feed-card') : [];
        if (cards.length <= 1) return;

        const interval = Math.max(1800, Number(panelConfig.INTERVAL) || 4500);
        this.sideFeedTimers[type] = window.setInterval(() => {
            this.sideFeedIndexes[type] = (this.sideFeedIndexes[type] + 1) % cards.length;
            this.updateSideFeed(type);
        }, interval);
    },

    stopSideFeed: function (type) {
        if (this.sideFeedTimers[type]) {
            clearInterval(this.sideFeedTimers[type]);
            this.sideFeedTimers[type] = null;
        }
    },

    // Open/close one carousel. Only one is ever open: opening another first
    // hides the open one, then shows the new one when that finished.
    toggleCards: function (id) {
        const kind = CARD_KINDS.find((k) => k.id === id);
        if (!kind) return;

        const parts = this.cardParts(kind);

        if (this[kind.flag]) {
            this.stopAutoScroll();

            this.hideCardsStaggered(parts.cards, () => {
                parts.container.classList.remove('active');
                this[kind.flag] = false;
            });
            parts.button.classList.remove('active');
            return;
        }

        const open = () => {
            parts.container.classList.add('active');
            parts.button.classList.add('active');
            this[kind.flag] = true;

            this.showCardsStaggered(parts.cards, parts.wrapper);

            this.startIdleTimer(parts.wrapper);
        };

        const other = CARD_KINDS.find((k) => k !== kind && this[k.flag]);
        if (!other) {
            open();
            return;
        }

        const otherParts = this.cardParts(other);
        this.stopAutoScroll();

        this.hideCardsStaggered(otherParts.cards, () => {
            otherParts.container.classList.remove('active');
            this[other.flag] = false;
            otherParts.button.classList.remove('active');

            open();
        });
    },

    cardParts: function (kind) {
        const container = document.getElementById(`${kind.id}-cards-container`);
        return {
            container,
            wrapper: document.getElementById(`${kind.id}-cards-wrapper`),
            button: document.getElementById(`btn-${kind.id}`),
            cards: container.querySelectorAll(`.${kind.cardClass}`),
        };
    },

    showCardsStaggered: function (cards, wrapper) {
        if (wrapper) {
            this.updateCircularPositions(wrapper);
        }

        cards.forEach((card, index) => {
            setTimeout(() => {
                card.classList.add('visible');
                card.classList.remove('hiding');
                card.style.display = 'flex';
            }, index * 20);
        });
    },

    hideCardsStaggered: function (cards, callback) {
        const cardsArray = Array.from(cards);

        cardsArray.forEach((card, index) => {
            setTimeout(() => {
                card.classList.add('hiding');
                card.classList.remove('visible');
                card.style.opacity = '0';
                card.style.display = 'none';
            }, index * 15);
        });

        setTimeout(() => {
            if (callback) callback();
        }, cardsArray.length * 30 + 50);
    },

    setupDragScroll: function (wrapperId) {
        const wrapper = document.getElementById(wrapperId);
        if (!wrapper) return;

        let startRotation = 0;
        this.isDragging = false;

        wrapper.addEventListener('mousedown', (e) => {
            this.isDragging = true;
            this.stopAutoScroll();
            wrapper.style.cursor = 'grabbing';
            this.startX = e.pageX;
            startRotation = this.currentRotation;
        });

        wrapper.addEventListener('mousemove', (e) => {
            if (!this.isDragging) return;
            e.preventDefault();
            const deltaX = e.pageX - this.startX;
            const rotationSpeed = 0.2;
            this.currentRotation = startRotation + deltaX * rotationSpeed;
            this.updateCircularPositions(wrapper);
        });

        const endDrag = () => {
            if (!this.isDragging) return;
            this.isDragging = false;
            wrapper.style.cursor = 'grab';
            if (this.isTeamVisible || this.isHintsVisible || this.isNewsVisible || this.isRulesVisible) this.startIdleTimer(wrapper);
        };

        wrapper.addEventListener('mouseup', endDrag);
        wrapper.addEventListener('mouseleave', endDrag);

        let clickStartX = 0;
        wrapper.addEventListener('mousedown', (e) => (clickStartX = e.pageX));
        wrapper.addEventListener('click', (e) => {
            if (Math.abs(e.pageX - clickStartX) > 5) e.preventDefault();
        });
    },


    setupResponsiveResize: function () {
        let resizeTimer = null;

        const refreshActiveCarousel = () => {
            const activeWrapper =
                (this.isTeamVisible && document.getElementById('team-cards-wrapper')) ||
                (this.isHintsVisible && document.getElementById('hints-cards-wrapper')) ||
                (this.isNewsVisible && document.getElementById('news-cards-wrapper')) ||
                (this.isRulesVisible && document.getElementById('rules-cards-wrapper'));

            if (activeWrapper) this.updateCircularPositions(activeWrapper);
        };

        const onResize = () => {
            if (resizeTimer) clearTimeout(resizeTimer);
            resizeTimer = setTimeout(refreshActiveCarousel, 80);
        };

        window.addEventListener('resize', onResize, { passive: true });
        window.addEventListener('orientationchange', onResize, { passive: true });
    },


    updateCircularPositions: function (wrapper) {
        if (!wrapper) return;

        const cards = Array.from(wrapper.querySelectorAll('.team-card, .hint-card, .news-card, .rules-card'));
        const n = cards.length;
        if (!n) return;

        const step = 360 / n;
        const viewportWidth = Math.max(1, window.innerWidth || 1920);
        const viewportHeight = Math.max(1, window.innerHeight || 1080);
        const radius = Math.max(220, Math.min(viewportWidth * 0.27, viewportHeight * 0.60));
        const slotSpacingDeg = viewportWidth <= 1500 ? 26 : 30;
        const rotationSlot = -this.currentRotation / step;

        cards.forEach((card, index) => {
            // Find the shortest wrapped distance from this card to the current
            // center. Unlike the old -2..2 slot loop, every DOM card is handled
            // exactly once, so 1-4 card sets cannot overwrite themselves.
            let delta = index - rotationSlot;
            while (delta > n / 2) delta -= n;
            while (delta < -n / 2) delta += n;

            const visible = n <= 5 || Math.abs(delta) <= 2.05;
            if (!visible) {
                card.style.display = 'none';
                card.style.opacity = '0';
                card.style.visibility = 'hidden';
                return;
            }

            const angle = delta * slotSpacingDeg;
            const rad = angle * Math.PI / 180;
            const x = Math.sin(rad) * radius;
            const z = Math.cos(rad) * radius;
            const distance = Math.min(Math.abs(delta) / 2, 1);
            const scale = 1 - (0.3 * distance);
            const opacity = 1 - (0.4 * distance);

            card.style.position = 'absolute';
            card.style.left = '50%';
            card.style.top = '50%';
            card.style.transformOrigin = 'center center';
            card.style.transform = `translate(-50%, -50%) translate3d(${x}px, 0, ${z}px) scale(${scale})`;
            card.style.zIndex = String(1000 + Math.round(z));
            card.style.opacity = String(opacity);
            card.style.display = 'flex';
            card.style.visibility = 'visible';
        });
    },


    startIdleTimer: function (wrapper) {

        this.stopAutoScroll();
        if (this.idleTimeout) {
            clearTimeout(this.idleTimeout);
        }

        this.idleTimeout = setTimeout(() => {
            this.startAutoScroll(wrapper);
        }, 3000);
    },

    startAutoScroll: function (wrapper) {
        if (!wrapper || this.autoScrollInterval) return;

        let lastFrame = performance.now();
        const tick = (now) => {
            if (!this.autoScrollInterval) return;

            const elapsed = Math.min(100, Math.max(0, now - lastFrame));
            if (elapsed >= 30) {
                this.currentRotation += this.autoScrollSpeed * (elapsed / 16.6667);
                this.updateCircularPositions(wrapper);
                lastFrame = now;
            }

            this.autoScrollInterval = requestAnimationFrame(tick);
        };

        this.autoScrollInterval = requestAnimationFrame(tick);
    },

    stopAutoScroll: function () {
        if (this.autoScrollInterval) {
            cancelAnimationFrame(this.autoScrollInterval);
            this.autoScrollInterval = null;
        }
        if (this.idleTimeout) {
            clearTimeout(this.idleTimeout);
            this.idleTimeout = null;
        }
    },

    show: function () {
        document.getElementById('info-buttons')?.classList.add('visible');

        Object.entries(FEEDS).forEach(([type, feed]) => {
            const enabled = SERVER.SIDE_FEEDS?.[type.toUpperCase()]?.ENABLE !== false
                && (SERVER[feed.items] || []).length > 0;

            document.getElementById(`${type}-side-panel`)?.classList.toggle('visible', enabled);
            this.updateSideFeed(type);
            if (enabled) this.startSideFeed(type);
        });
    },
};

export default TEAM_SYSTEM;
