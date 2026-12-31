/* ---------------- YouTube helpers ---------------- */

const containerOf = (video) => (video && video.closest && video.closest('.html5-video-player')) || (video && video.parentElement) || null;
const mainVideo = () => document.querySelector('#movie_player video.html5-main-video') || document.querySelector('#movie_player video');
const isMainVideo = (v) => !!(v && v.closest && v.closest('#movie_player'));
const isWatchPage = () => /^\/(watch$|live\/)/.test(window.location.pathname);   // /live/<id> also uses the watch layout

function ytApi(video) {
    try {
        const c = video && video.closest ? video.closest('.html5-video-player') : null;
        if (c && typeof c.getVolume === 'function' && typeof c.setVolume === 'function') return c;
    } catch (e) {}
    return null;
}

function isAdShowing(video) {
    const c = containerOf(video);
    return !!(c && c.classList && c.classList.contains('ad-showing'));
}

function videoDataOf(video) {
    try {
        const api = ytApi(video);
        return (api && typeof api.getVideoData === 'function' && api.getVideoData()) || null;
    } catch (e) { return null; }
}

function videoIdOf(video) {
    const d = videoDataOf(video);
    if (d && d.video_id) return d.video_id;
    try {
        const u = new URL(window.location.href);
        const v = u.searchParams.get('v');
        if (v) return v;
        const m = u.pathname.match(/^\/(?:shorts|embed|live)\/([\w-]{6,})/);
        if (m) return m[1];
    } catch (e) {}
    return null;
}
