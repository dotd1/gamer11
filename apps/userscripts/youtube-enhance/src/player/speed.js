/* ---------------- playback speed: the ONLY speed implementation ----------------
 * Used by Z/X/C keys, the speed button menu, and re-applied when YouTube resets it.
 */

const Rate = {
    want: null,          // null = user never set a speed -> never interfere
    lastNon1: null,
    lastInputAt: 0,
    lastLoadAt: 0,
    lastSetAt: 0,

    init() {
        let r = +Store.get(KEYS.speed, 0);
        if (!(r > 0)) {   // migrate from the old standalone h5player (page localStorage)
            try { r = +window.localStorage.getItem('_h5_player_playback_rate_') || 0; } catch (e) {}
            if (r > 0) Store.set(KEYS.speed, r);
        }
        if (r > 0) Rate.want = round2(clamp(r, RATE_MIN, RATE_MAX));
    },

    apply(video, rate) {
        Rate.lastSetAt = now();
        const api = ytApi(video);
        // keep YouTube's own speed menu in sync when the value is one it knows
        try {
            if (api && typeof api.setPlaybackRate === 'function' && typeof api.getAvailablePlaybackRates === 'function') {
                const list = api.getAvailablePlaybackRates() || [];
                if (list.some(r => Math.abs(r - rate) < 1e-6)) api.setPlaybackRate(rate);
            }
        } catch (e) {}
        try {
            if (Math.abs(video.playbackRate - rate) > 1e-3) video.playbackRate = rate;
        } catch (e) {}
    },

    set(video, rate) {
        rate = round2(clamp(rate, RATE_MIN, RATE_MAX));
        Rate.want = rate;
        if (Math.abs(rate - 1) > 1e-3) Rate.lastNon1 = rate;
        Store.set(KEYS.speed, rate);
        Rate.apply(video, rate);
        SpeedUI.sync(rate);
        showTips(video, `Speed: ${rate}x`);
    },

    // snap to the 0.1 grid first so 1.25 -> 1.3 (up) / 1.2 (down), never 1.35 / 1.15
    up(video) { Rate.set(video, Math.floor(video.playbackRate * 10 + 1e-6) / 10 + 0.1); },
    down(video) { Rate.set(video, Math.ceil(video.playbackRate * 10 - 1e-6) / 10 - 0.1); },

    toggle(video) {
        const cur = round2(video.playbackRate);
        if (Math.abs(cur - 1) > 1e-3) {
            Rate.lastNon1 = cur;
            Rate.set(video, 1);
        } else {
            Rate.set(video, Rate.lastNon1 || 1);
        }
    },

    enforce(video) {
        if (Rate.want > 0 && Math.abs(video.playbackRate - Rate.want) > 1e-3) Rate.apply(video, Rate.want);
    },

    onRateChange(video) {
        const want = Rate.want;
        const cur = video.playbackRate;
        if (!(want > 0) || Math.abs(cur - want) < 1e-3) return;
        const t = now();
        // user changed it in YouTube's own menu / Shift+> / Shift+<:
        // recent real input, not right after a video load, and not right after our own set
        const byUser = (t - Rate.lastInputAt < 1500) && (t - Rate.lastLoadAt > 3000) && (t - Rate.lastSetAt > 800);
        if (byUser) {
            Rate.want = round2(cur);
            Store.set(KEYS.speed, Rate.want);
            if (Math.abs(Rate.want - 1) > 1e-3) Rate.lastNon1 = Rate.want;
            return;
        }
        // something else reset it (new video, ad, another script): put ours back, never fight forever
        if (t - (video._h5pRevertAt || 0) > 2000) video._h5pReverts = 0;
        video._h5pReverts = (video._h5pReverts || 0) + 1;
        video._h5pRevertAt = t;
        if (video._h5pReverts > 5) return;
        Rate.apply(video, want);
    }
};
