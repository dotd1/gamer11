/* ---------------- volume ---------------- */

function tuneVolume(video, delta) {
    const api = ytApi(video);
    let nv;
    if (api) {
        let cur = 0;
        try { cur = +api.getVolume() || 0; } catch (e) {}
        try { if (api.isMuted && api.isMuted()) api.unMute(); } catch (e) {}
        nv = clamp(Math.round(cur + delta * 100), 0, 100);
        try { api.setVolume(nv); } catch (e) {}
    } else {
        if (video.muted) video.muted = false;
        nv = clamp(Math.round(video.volume * 100 + delta * 100), 0, 100);
        video.volume = nv / 100;
    }
    showTips(video, `Volume: ${nv}%`);
}

/* ---------------- loudness normalization off ----------------
 * For loud videos YouTube sets <video>.volume BELOW your slider (slider × 10^(-loudnessDb/20)),
 * e.g. slider 100 % plays at 60 %. This puts the element back to exactly the slider value.
 * Our own write fires one more volumechange, which then finds nothing to fix (no loop). The
 * counter stops it for a video if something keeps fighting back. */
const NoNormalize = {
    fix(video) {
        if (!Opt.v.noLoudnessNorm || !isMainVideo(video)) return;
        const api = ytApi(video);
        if (!api) return;
        let want;
        try { want = clamp((+api.getVolume() || 0) / 100, 0, 1); } catch (e) { return; }
        if (!(Math.abs(video.volume - want) > 0.005)) return;
        const t = now();
        if (!video._h5pNormAt || t - video._h5pNormAt > 1000) { video._h5pNormAt = t; video._h5pNormN = 0; }
        if (++video._h5pNormN > 15) return;
        try { video.volume = want; } catch (e) {}
    }
};
