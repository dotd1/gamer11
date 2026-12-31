/* ---------------- one storage layer (GM, script-scoped) ---------------- */

const Store = {
    get(k, d) { try { return typeof GM_getValue === 'function' ? GM_getValue(k, d) : d; } catch (e) { return d; } },
    set(k, v) { try { if (typeof GM_setValue === 'function') GM_setValue(k, v); } catch (e) {} }
};

const KEYS = {
    speed: 'yt/videoPlaySpeed',
    options: 'yte/options_v1',
    functionState: 'yt/functionState_01',   // old Enhance settings, migrated once
    picture: 'h5p/picture',
    scheme: 'yte/scheme_v1',
    ytTokens: 'yte/ytTokens_v1',
    loop: 'py/videoLoop',
    theme: 'yt/theme',
    unsharpen: 'unsharpen_mask',
    progress: 'h5p/progress',
    debug: 'h5p/debug'
};
