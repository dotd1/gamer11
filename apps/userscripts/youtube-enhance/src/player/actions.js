/* ---------------- actions ---------------- */

function togglePiP(video) {
    try {
        if (document.pictureInPictureElement) {
            document.exitPictureInPicture().catch(() => {});
        } else if (typeof video.requestPictureInPicture === 'function') {
            video.requestPictureInPicture().catch(() => showTips(video, 'PiP failed'));
        } else {
            showTips(video, 'PiP is not supported.');
        }
    } catch (e) {
        showTips(video, 'PiP failed');
    }
}

function toggleFullscreen(video) {
    const c = containerOf(video);
    const btn = c && c.querySelector('.ytp-fullscreen-button');
    if (btn) { btn.click(); return; }
    try {
        if (document.fullscreenElement) {
            const p = document.exitFullscreen(); if (p && p.catch) p.catch(() => {});
        } else {
            const p = (c || video).requestFullscreen(); if (p && p.catch) p.catch(() => {});
        }
    } catch (e) {}
}

function chooseUnsharpen(video) {
    const list = Object.keys(UNSHARPEN);
    const input = window.prompt('Enter the unsharpen mask (empty = off)\n(' + list.map(x => '"' + x + '"').join(', ') + ')', getUnsharpen() || 'unsharpen9_05');
    if (input === null) return;
    let res = input.trim().toLowerCase();
    if (list.indexOf(res) < 0) res = '';
    unsharpenCache = res;
    Store.set(KEYS.unsharpen, res);
    Picture.changed('filter');
    showTips(video, res ? `Unsharpen: ${res}` : 'Unsharpen: off');
}

function screenshot(video) {
    if (!video || !(video.videoWidth > 0)) {
        if (video) showTips(video, 'Screenshot failed: no frame yet');
        return;
    }
    const data = videoDataOf(video);
    let title = (data && data.title) || document.title.replace(/\s*-\s*YouTube\s*$/, '');
    const name = `${title} ${fmtTime(video.currentTime).replace(/:/g, '-')} screenshot.png`
        .replace(/[\\/:*?"<>|]+/g, '_').replace(/\s+/g, ' ').trim();
    try {
        const canvas = document.createElement('canvas');
        canvas.width = video.videoWidth;
        canvas.height = video.videoHeight;
        const ctx = canvas.getContext('2d');
        const conf = video._h5pConf;
        const f = conf ? conf.cssFilter(false) : '';
        if (f) ctx.filter = f;   // keep brightness/contrast/saturation in the image
        ctx.drawImage(video, 0, 0, canvas.width, canvas.height);
        canvas.toBlob((blob) => {
            canvas.width = canvas.height = 0;   // free the bitmap now, not at the next GC
            if (!blob) { showTips(video, 'Screenshot failed'); return; }
            const url = URL.createObjectURL(blob);
            const a = document.createElement('a');
            a.href = url;
            a.download = name;
            document.body.appendChild(a);
            a.click();
            a.remove();
            window.setTimeout(() => URL.revokeObjectURL(url), 10000);
            showTips(video, 'Screenshot saved');
        }, 'image/png');
    } catch (e) {
        showTips(video, 'Screenshot failed');
    }
}

function zoomTips(video) {
    Picture.zoom = +Picture.zoom.toFixed(1);
    Picture.changed('transform');
    let msg = `Zoom: ${Math.round(Picture.zoom * 100)}%`;
    if (Picture.x) msg += `, X: ${Picture.x}px`;
    if (Picture.y) msg += `, Y: ${Picture.y}px`;
    showTips(video, msg);
}

function filterTip(video, name, label, delta) {
    const nv = Picture.setFilter(name, delta);
    showTips(video, `${label}: ${Math.round(nv * 100)}%`);
}
