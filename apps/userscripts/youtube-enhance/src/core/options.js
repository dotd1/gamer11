/* ================= options (rows live in optimization/, ui/ and player/options.js) =================
 * r: 1 -> needs a page reload (done automatically when the settings panel closes).
 * Everything else is applied immediately and can be switched back off immediately.
 */

const OPTION_DEFS = [...OPTIMIZATION_OPTIONS, ...UI_OPTIONS, ...PLAYER_OPTIONS];
const OPTION_MAP = Object.create(null);
for (const def of OPTION_DEFS) OPTION_MAP[def.k] = def;

const Opt = {
    v: null,
    defaults() {
        const o = {};
        for (const def of OPTION_DEFS) o[def.k] = def.d;
        return o;
    },
    load() {
        const o = Opt.defaults();
        let saved = Store.get(KEYS.options, null);
        if (!saved || typeof saved !== 'object') {
            // first run: take over the old YouTube Enhance settings if they exist
            saved = {};
            const old = Store.get(KEYS.functionState, null);
            if (old && typeof old === 'object') {
                const map = { isOpenCommentTable: 'tabLayout', isOpenAutoMiniPlayer: 'autoMiniPlayer', isOpenThemeProgressBar: 'progressBarTheme', isOpenSpeedControl: 'speedButton', isOpenMarkOrRemoveAd: 'markAds' };
                for (const k in map) if (typeof old[k] === 'boolean') saved[map[k]] = old[k];
            }
        }
        for (const k in o) {
            const def = OPTION_MAP[k];
            const val = saved[k];
            if (def.sel ? def.sel.indexOf(val) >= 0 : typeof val === typeof def.d) o[k] = val;
        }
        Opt.v = o;
    },
    set(k, val) {
        const o = Opt.v;
        o[k] = val;
        // keep min <= max
        const lo = QUALITIES.indexOf(o.minQuality), hi = QUALITIES.indexOf(o.maxQuality);
        if (lo > hi) { if (k === 'minQuality') o.maxQuality = o.minQuality; else o.minQuality = o.maxQuality; }
        if (k === 'rememberPicture') {
            if (val) Picture.save(); else Store.set(KEYS.picture, null);
        }
        // ambient off is a YouTube preference: written now, YouTube picks it up on the next video load.
        // Turning the option off again leaves YouTube's ambient setting as it is (switch it back in the player menu).
        if (k === 'disablePlayerGradients' && val) Ambient.forceOff();
        Store.set(KEYS.options, o);
        if (!OPTION_DEFS.some((d) => d.k === k && d.r)) Opt.applyLive();
    },
    reset() {
        Opt.v = Opt.defaults();
        Store.set(KEYS.options, Opt.v);
        Opt.applyLive();
    },
    reloadSignature(o) {
        return OPTION_DEFS.filter((d) => d.r).map((d) => d.k + '=' + o[d.k]).join('&');
    },
    // every CSS-only option lives in one stylesheet that is rebuilt on change
    applyLive() {
        if (PATCH_ONLY) return;
        const o = Opt.v;
        setStyle('yte-options-css', buildOptionsCss(o));
        setStyle('h5p-progressbar-css', SITE_UI && o.progressBarTheme ? PROGRESS_BAR_CSS : '');
        setStyle('h5p-ad-mark-css', SITE_UI && o.markAds ? AD_SELECTORS.map((s) => `${s} *`).join(',') + '{text-decoration:line-through!important;text-decoration-thickness:2px!important}' : '');
        Quality.apply();
        Autonav.check();
    }
};
