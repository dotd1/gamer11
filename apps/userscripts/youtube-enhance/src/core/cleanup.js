/* ---------------- one-time cleanup of old standalone-h5player page storage ---------------- */

function cleanupOldStorage() {
    if (Store.get('yte/oldStorageCleaned', false)) return;   // once, not on every page load
    Store.set('yte/oldStorageCleaned', true);
    try {
        const ls = window.localStorage;
        for (const k of Object.keys(ls)) {
            if (k.indexOf('_h5_player') === 0 && k !== '_h5_player_sLogging_') ls.removeItem(k);
        }
    } catch (e) {}
}
