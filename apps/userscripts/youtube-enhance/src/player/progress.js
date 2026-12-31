/* ---------------- progress record / restore (GM storage, one map, merged across tabs) ---------------- */

const Progress = {
    pending: {},   // vid -> {t, at} | null (delete)
    cache: null,
    timer: 0,

    get(vid) {
        if (Object.prototype.hasOwnProperty.call(Progress.pending, vid)) return Progress.pending[vid];
        if (!Progress.cache) {
            const m = Store.get(KEYS.progress, {});
            Progress.cache = (m && typeof m === 'object') ? m : {};
        }
        const r = Progress.cache[vid];
        return (r && r.t >= 0) ? r : null;
    },
    put(vid, t) { Progress.pending[vid] = { t, at: now() }; Progress.schedule(); },
    del(vid) { Progress.pending[vid] = null; Progress.schedule(); },
    schedule() { if (!Progress.timer) Progress.timer = window.setTimeout(Progress.flush, 5000); },
    flush() {
        window.clearTimeout(Progress.timer);
        Progress.timer = 0;
        const keys = Object.keys(Progress.pending);
        if (!keys.length) return;
        let m = Store.get(KEYS.progress, {});     // re-read: other tabs may have written
        if (!m || typeof m !== 'object') m = {};
        for (const k of keys) {
            if (Progress.pending[k]) m[k] = Progress.pending[k];
            else delete m[k];
        }
        Progress.pending = {};
        const ids = Object.keys(m);
        if (ids.length > PP_KEEP) {
            ids.sort((a, b) => (m[a].at || 0) - (m[b].at || 0));
            for (const k of ids.slice(0, ids.length - PP_KEEP)) delete m[k];
        }
        Progress.cache = m;
        Store.set(KEYS.progress, m);
    }
};
window.addEventListener('pagehide', () => { Progress.flush(); if (Picture.timer) Picture.save(); if (Scheme.timer) Scheme.save(); }, true);

function syncVideoId(video) {
    if (isAdShowing(video)) return null;
    const vid = videoIdOf(video);
    if (!vid || vid === video._h5pVid) return vid;
    video._h5pVid = vid;
    video._h5pLastSaved = -1;
    const rec = Progress.get(vid);   // snapshot before we start overwriting it
    video._h5pRestore = (rec && rec.t > 5) ? rec.t : null;
    window.clearTimeout(video._h5pRestoreTip);
    if (video._h5pRestore != null) {
        video._h5pRestoreTip = window.setTimeout(() => {
            if (video._h5pVid === vid && !isAdShowing(video) && Math.abs(video.currentTime - video._h5pRestore) > 10) {
                showTips(video, `Shift+R: restore last position ${fmtTime(video._h5pRestore)}`, 4000);
            }
        }, 1500);
    }
    return vid;
}

function saveProgress(video, force) {
    // timeupdate fires ~4x/s: bail out before any DOM / player API work
    const n = now();
    if (!force) {
        if (n - (video._h5pSaveAt || 0) < 2000) return;
        video._h5pSaveAt = n;
    }
    if (isAdShowing(video)) return;
    const vid = syncVideoId(video);
    if (!vid) return;
    const d = video.duration;
    if (!isFinite(d) || !(d > 0)) return;       // live streams: nothing to restore
    const t = Math.floor(video.currentTime);
    if (t >= d - 10) {                          // finished: forget it
        if (video._h5pLastSaved !== -2) { Progress.del(vid); video._h5pLastSaved = -2; }
        return;
    }
    if (t < 5 || t === video._h5pLastSaved) return;
    video._h5pSaveAt = n;
    video._h5pLastSaved = t;
    Progress.put(vid, t);
}

function seekTo(video, t) {
    const api = ytApi(video);
    if (api && typeof api.seekTo === 'function') api.seekTo(t, true);
    else video.currentTime = t;
}

function play(video) {
    const api = ytApi(video);
    if (api && typeof api.playVideo === 'function') api.playVideo();
    else { const p = video.play(); if (p && p.catch) p.catch(() => {}); }
}

function pause(video) {
    const api = ytApi(video);
    if (api && typeof api.pauseVideo === 'function') api.pauseVideo();
    else video.pause();
}

function restoreProgress(video) {
    const t = video._h5pRestore;
    if (!(t > 0)) return false;
    try {
        seekTo(video, t);
        if (video.paused) play(video);
    } catch (e) {}
    showTips(video, `Jumped to ${fmtTime(t)}`);
    return true;
}
