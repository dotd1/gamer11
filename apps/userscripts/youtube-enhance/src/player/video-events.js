/* ---------------- one hub for all video events (capture on document) ---------------- */

function onVideoEvent(e) {
    const video = e.target;
    if (!video || video.nodeName !== 'VIDEO') return;
    const conf = initVideo(video);
    if (!conf) return;
    switch (e.type) {
        case 'loadstart':
        case 'emptied':
            Rate.lastLoadAt = now();
            break;
        case 'loadedmetadata':
            syncVideoId(video);
            Rate.enforce(video);
            Loop.apply(video);
            conf.refresh();
            NoNormalize.fix(video);
            if (isMainVideo(video)) { Quality.apply(); Autonav.check(); }
            break;
        case 'volumechange':
            NoNormalize.fix(video);
            break;
        case 'playing':
            PauseOnLoad.check(video);
            Autonav.trailer(video);
            Rate.enforce(video);
            Loop.apply(video);
            conf.refresh();
            NoNormalize.fix(video);
            bindMediaSession(video);
            try { if (msVideo === video && window.navigator.mediaSession) window.navigator.mediaSession.playbackState = 'playing'; } catch (err) {}
            break;
        case 'pause':
            saveProgress(video, true);
            try { if (msVideo === video && window.navigator.mediaSession) window.navigator.mediaSession.playbackState = 'paused'; } catch (err) {}
            break;
        case 'ratechange':
            Rate.onRateChange(video);
            if (isMainVideo(video)) SpeedUI.sync(video.playbackRate);
            break;
        case 'timeupdate':
            saveProgress(video, false);
            Loop.apply(video);
            break;
    }
}

for (const type of ['loadstart', 'emptied', 'loadedmetadata', 'playing', 'pause', 'ratechange', 'timeupdate', 'volumechange']) {
    document.addEventListener(type, onVideoEvent, true);
}
document.addEventListener('yt-navigate-start', () => { Rate.lastLoadAt = now(); PauseOnLoad.arm(); }, true);
document.addEventListener('yt-navigate-finish', () => {
    Rate.lastLoadAt = now();
    PauseOnLoad.arm();
    UrlCleaner.clean();
    Autonav.later();
    pruneConfs();
    window.setTimeout(Quality.apply, 1000);
}, true);
document.addEventListener('yt-page-data-fetched', UrlCleaner.clean, true);
