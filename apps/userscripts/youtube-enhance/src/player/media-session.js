/* ---------------- media session (hardware media keys) ---------------- */

let msVideo = null;
function bindMediaSession(video) {
    try {
        const ms = window.navigator.mediaSession;
        if (!ms || !video || msVideo === video) return;
        msVideo = video;
        const v = () => (msVideo && msVideo.isConnected) ? msVideo : null;
        const set = (action, fn) => { try { ms.setActionHandler(action, fn); } catch (e) {} };
        const seekBy = (sec) => {
            const x = v(); if (!x) return;
            const d = isFinite(x.duration) ? x.duration : Infinity;
            seekTo(x, clamp(x.currentTime + sec, 0, d));
        };
        set('play', () => { const x = v(); if (x) play(x); });
        set('pause', () => { const x = v(); if (x) pause(x); });
        set('stop', () => { const x = v(); if (x) pause(x); });
        set('seekbackward', (d) => seekBy(-((d && d.seekOffset) || 5)));
        set('seekforward', (d) => seekBy((d && d.seekOffset) || 5));
    } catch (e) {}
}
