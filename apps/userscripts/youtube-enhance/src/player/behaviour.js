/* ---------------- player behaviour options (event driven: no MutationObserver, no polling) ---------------- */

const Autonav = {
    check() {
        if (!Opt.v.disableAutoplay) return;
        const b = document.querySelector('.ytp-autonav-toggle-button[aria-checked="true"]');
        if (b) b.click();
    },
    later() {
        if (!Opt.v.disableAutoplay) return;
        for (const ms of [300, 1500, 4000]) window.setTimeout(Autonav.check, ms);
    },
    // channel-page trailer starting on its own (a real click right before = the user wants it)
    trailer(video) {
        if (!Opt.v.disableAutoplay || now() - Rate.lastInputAt < 1500) return;
        if (video.closest && video.closest('ytd-channel-video-player-renderer')) {
            video.autoplay = false;
            video.pause();
        }
    }
};

const PauseOnLoad = {
    until: 0,
    arm() { PauseOnLoad.until = Opt.v.pauseOnLoad && isWatchPage() ? now() + 15000 : 0; },
    disarm() { PauseOnLoad.until = 0; },
    check(video) {
        if (!(PauseOnLoad.until > now()) || !Opt.v.pauseOnLoad || !isMainVideo(video)) return;
        if (isAdShowing(video)) { PauseOnLoad.until = now() + 15000; return; }   // wait for the real video
        try { video.pause(); } catch (e) {}
    }
};

const Quality = {
    MAP: { '144p': 'tiny', '240p': 'small', '360p': 'medium', '480p': 'large', '720p': 'hd720', '1080p': 'hd1080', '1440p': 'hd1440', '2160p': 'hd2160', '4320p': 'hd4320' },
    apply() {
        const o = Opt.v;
        if (!o.limitVideoQuality) return;
        const p = document.getElementById('movie_player');
        if (!p) return;
        try {
            if (typeof p.setPlaybackQualityRange === 'function') p.setPlaybackQualityRange(Quality.MAP[o.minQuality], Quality.MAP[o.maxQuality]);
            else if (typeof p.setPlaybackQuality === 'function') p.setPlaybackQuality(Quality.MAP[o.maxQuality]);
        } catch (e) {}
    },
    // grey out entries outside the range in YouTube's quality menu
    greyMenu() {
        const o = Opt.v;
        const menu = document.querySelector('.ytp-quality-menu .ytp-panel-menu');
        if (!menu) return;
        const lo = QUALITIES.indexOf(o.minQuality), hi = QUALITIES.indexOf(o.maxQuality);
        for (const item of menu.querySelectorAll('.ytp-menuitem')) {
            const label = item.querySelector('.ytp-menuitem-label');
            const m = label && label.textContent.match(/(\d+p)/);
            const idx = m ? QUALITIES.indexOf(m[1]) : -1;
            if (idx < 0) continue;
            const out = o.limitVideoQuality && (idx < lo || idx > hi);
            item.style.pointerEvents = out ? 'none' : '';
            item.style.opacity = out ? '0.4' : '';
            item.toggleAttribute('disabled', out);
        }
    }
};
document.addEventListener('click', (e) => {
    const t = e.target;
    if (!Opt.v.limitVideoQuality || !t || !t.closest || !t.closest('.ytp-settings-button, .ytp-settings-menu')) return;
    window.setTimeout(Quality.greyMenu, 80);
    window.setTimeout(Quality.greyMenu, 400);
}, true);

const UrlCleaner = {
    clean() {
        if (!Opt.v.cleanUrl || window.location.search.indexOf('pp=') < 0) return;
        const s = window.location.search.replace(/([?&])pp=[^&#]*(&|$)/, (a, p, q) => (q ? p : ''));
        try { window.history.replaceState(window.history.state, '', window.location.pathname + s + window.location.hash); } catch (e) {}
    }
};
