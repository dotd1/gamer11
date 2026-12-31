/* ---------------- key handling ---------------- */

function handleKey(video, event, mods, origin) {
    const code = event.code;
    const conf = video._h5pConf;

    if (mods === SHIFT && code === 'Backquote') {
        enabled = !enabled;
        showTips(video, enabled ? 'Shortcuts enabled' : 'Shortcuts disabled');
        return true;
    }
    if (!enabled || !conf) return false;

    if (mods === SHIFT) {
        switch (code) {
            case 'KeyF': chooseUnsharpen(video); return true;
            case 'KeyR': return restoreProgress(video);
            case 'KeyX': Picture.zoom = Math.max(0.1, Picture.zoom - 0.1); zoomTips(video); return true;
            case 'KeyC': Picture.zoom = Math.min(16, Picture.zoom + 0.1); zoomTips(video); return true;
            case 'KeyZ': Picture.zoom = 1; Picture.x = 0; Picture.y = 0; zoomTips(video); return true;
            case 'ArrowRight': Picture.x += 10; zoomTips(video); return true;
            case 'ArrowLeft': Picture.x -= 10; zoomTips(video); return true;
            case 'ArrowUp': Picture.y -= 10; zoomTips(video); return true;
            case 'ArrowDown': Picture.y += 10; zoomTips(video); return true;
        }
        return false;
    }

    if (mods !== 0) return false;

    switch (code) {
        case 'KeyZ': Rate.toggle(video); return true;
        case 'KeyX': Rate.down(video); return true;
        case 'KeyC': Rate.up(video); return true;

        case 'ArrowUp':
        case 'ArrowDown':
            if (/^\/shorts\//.test(window.location.pathname)) return false; // Shorts: arrows = prev/next short
            tuneVolume(video, code === 'ArrowUp' ? 0.01 : -0.01);
            return true;

        case 'KeyE': filterTip(video, 'brightness', 'Brightness', +0.1); return true;
        case 'KeyW': filterTip(video, 'brightness', 'Brightness', -0.1); return true;
        case 'KeyH': filterTip(video, 'contrast', 'Contrast', +0.1); return true;
        case 'KeyG': filterTip(video, 'contrast', 'Contrast', -0.1); return true;
        case 'KeyU': filterTip(video, 'saturate', 'Saturate', +0.1); return true;
        case 'KeyY': filterTip(video, 'saturate', 'Saturate', -0.1); return true;
        case 'KeyQ': Picture.resetFilters(); showTips(video, 'Video filter reset'); return true;

        case 'KeyS':
            conf.rotate = (conf.rotate + 90) % 360;
            conf.cssTransform();
            showTips(video, `Rotation: ${conf.rotate} deg`);
            return true;

        case 'KeyN': togglePiP(video); return true;

        case 'Enter': {
            const t = origin;
            const plain = t === document.body || t === document.documentElement ||
                (t && t.nodeType === 1 && (t.nodeName === 'VIDEO' || (t.classList && t.classList.contains('html5-video-player'))));
            if (!plain) return false;
            toggleFullscreen(video);
            return true;
        }
    }
    return false;
}

function onKeyDown(event) {
    Rate.lastInputAt = now();
    if (Modal.isOpen()) {                     // a sheet is open: Esc closes, nothing else fires
        if (event.key === 'Escape') {
            Modal.close();
            event.preventDefault();
            event.stopImmediatePropagation();
        }
        return;
    }
    if (event.isComposing) return;
    const code = event.code;
    if (typeof code !== 'string' || !code) return;
    const key = event.key || '';
    if (PauseOnLoad.until && event.isTrusted && (code === 'Space' || code === 'KeyK' || key === 'MediaPlayPause' || key === 'MediaPlay')) PauseOnLoad.disarm();
    if (code === 'Space' || key === ' ' || /^(Media|AudioVolume)/.test(code) || /^(Media|AudioVolume)/.test(key)) return;

    const mods = (event.shiftKey ? SHIFT : 0) | ((event.ctrlKey || event.metaKey) ? CTRL : 0) | (event.altKey ? ALT : 0);
    if (mods & (CTRL | ALT)) return;

    const origin = typeof event.composedPath === 'function' ? event.composedPath()[0] : event.target;
    if (isEditable(origin) || isEditable(deepActiveElement())) return;

    const video = playerFromEvent(event);
    if (!video || !video.isConnected) return;

    if (handleKey(video, event, mods, origin)) {
        event.preventDefault();
        event.stopImmediatePropagation();   // window capture = runs before YouTube's own hotkeys
    }
}
window.addEventListener('keydown', onKeyDown, true);

document.addEventListener('wheel', (e) => {
    if (!enabled || !e.shiftKey || e.ctrlKey || e.altKey || e.metaKey) return;
    const t = e.target;
    const c = t && t.closest ? t.closest('.html5-video-player') : null;
    const video = videoIn(c);
    if (!video) return;
    const d = e.deltaY || e.deltaX;   // Chrome/Edge/macOS turn Shift+wheel into deltaX
    if (!d) return;
    e.preventDefault();
    e.stopPropagation();
    tuneVolume(video, d > 0 ? -0.05 : 0.05);
}, { capture: true, passive: false });

let refitTimer = 0;
const refit = () => {
    window.clearTimeout(refitTimer);
    refitTimer = window.setTimeout(() => {
        pruneConfs();
        for (const conf of confs) if (conf.isTransformed()) conf.cssTransform();
    }, 300);
};
window.addEventListener('resize', refit, { passive: true });
document.addEventListener('fullscreenchange', refit, true);
