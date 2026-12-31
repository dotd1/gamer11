/* ---------------- boot part 1: options + page patches (all frames) ---------------- */

Opt.load();
{
    const o = Opt.v;
    const cfg = {
        throttleTimers: o.throttleTimers, memoryLeakFix: o.memoryLeakFix,
        optimizeThumbnails: o.memoryLeakFix && o.optimizeThumbnails, blockNonH264: o.blockNonH264,
        limitFps30: o.limitFps30, disableNotifications: o.disableNotifications && !PATCH_ONLY, noViewTransitions: o.noViewTransitions,
        unholdLocks: o.unholdLocks, reuseComponents: o.reuseComponents && !PATCH_ONLY
    };
    if (Object.keys(cfg).some((k) => cfg[k])) injectPage(pagePatches, [cfg], 'page-patches');
}
// YouTube theme + square corners: early (before first paint), and also inside the live-chat frame
if (HOST !== 'music.youtube.com') {
    Scheme.load();
    YtTokens.load();   // cached YouTube token names: the theme is complete from the first paint
    Scheme.apply();
    YtTokens.start();
}
if (PATCH_ONLY) return;   // YouTube Music / live chat frames: nothing else to do
