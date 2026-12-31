/* ---------------- which player do keys go to ---------------- */

let hoverPlayer = null;
let hoverTarget = null;
// pointermove too: if the page loads with the cursor already over the player, no pointerover ever fires
const trackHover = (e) => {
    const t = e.target;
    if (t === hoverTarget) return;   // pointermove fires constantly over the same element: no DOM walk
    hoverTarget = t;
    if (hoverPlayer && hoverPlayer.contains(t)) return;
    hoverPlayer = (t && t.closest) ? t.closest('.html5-video-player') : null;
};
document.addEventListener('pointerover', trackHover, { capture: true, passive: true });
document.addEventListener('pointermove', trackHover, { capture: true, passive: true });
window.addEventListener('mouseout', (e) => { if (!e.relatedTarget) hoverPlayer = null; }, { capture: true, passive: true });
window.addEventListener('pointerdown', (e) => {
    Rate.lastInputAt = now();
    if (e.isTrusted && PauseOnLoad.until && e.target && e.target.closest && e.target.closest('.html5-video-player')) PauseOnLoad.disarm();
}, { capture: true, passive: true });

function videoIn(root) {
    if (!root) return null;
    const v = root.nodeName === 'VIDEO' ? root : root.querySelector('video');
    return (v && initVideo(v)) ? v : null;
}

function playerFromEvent(event) {
    const path = typeof event.composedPath === 'function' ? event.composedPath() : [event.target];
    for (const n of path) {
        if (!n || n.nodeType !== 1) continue;
        if (n.nodeName === 'VIDEO') return videoIn(n);
        if (n.classList && n.classList.contains('html5-video-player')) return videoIn(n);
    }
    if (hoverPlayer && hoverPlayer.isConnected) return videoIn(hoverPlayer);
    const fs = document.fullscreenElement || document.webkitFullscreenElement;
    if (fs) {
        if (fs.nodeName === 'VIDEO') return videoIn(fs);
        const c = (fs.matches && fs.matches('.html5-video-player')) ? fs
            : (fs.querySelector('#movie_player') || fs.querySelector('.html5-video-player'));
        return videoIn(c || fs);
    }
    return null;
}

function isEditable(node) {
    if (!node || node.nodeType !== 1) return false;
    if (node.isContentEditable) return true;
    const n = node.nodeName;
    return n === 'INPUT' || n === 'TEXTAREA' || n === 'SELECT';
}

function deepActiveElement() {
    let a = document.activeElement;
    while (a && a.shadowRoot && a.shadowRoot.activeElement) a = a.shadowRoot.activeElement;
    return a;
}
