/* Performance rows of the settings panel. r: 1 = needs a reload. */
const OPTIMIZATION_OPTIONS = [
    { g: 'Performance', k: 'throttleTimers', d: false, r: 1, l: 'Throttle short timers', s: 'Stretches 0.2–1 s timeouts to 1 s and 1–2 s intervals to 2 s. Saves more CPU, but menus and hover previews can feel slow.' },
    { g: 'Performance', k: 'memoryLeakFix', d: false, r: 1, l: 'Memory leak fix', s: 'Lets some removed YouTube elements be freed instead of staying in memory.' },
    { g: 'Performance', k: 'optimizeThumbnails', d: false, r: 1, dep: 'memoryLeakFix', l: 'Load thumbnails directly', s: 'Sets the best thumbnail URL right away. Needs the memory leak fix.' },
    { g: 'Performance', k: 'blockNonH264', d: false, r: 1, l: 'Force H.264', s: 'Blocks VP8 / VP9 / AV1 so most GPUs can decode the video. Highest quality becomes 1080p.' },
    { g: 'Performance', k: 'limitFps30', d: false, r: 1, l: 'Limit video to 30 FPS', s: 'Refuses 50/60 FPS streams.' },
    { g: 'Performance', k: 'unholdLocks', d: true, r: 1, l: 'Let background tabs sleep', s: 'Drops YouTube’s Web Locks and closes its databases when idle, so the browser can freeze or discard a YouTube tab you are not using (Unhold YouTube Resource Locks).' },
    { g: 'Performance', k: 'reuseComponents', d: false, r: 1, l: 'Reuse page components (experimental)', s: 'Recycles removed cards / comments / chat rows instead of creating new ones. Less memory growth in long sessions. Turn off if a card shows the wrong content (RM3).' },
    { g: 'Performance', k: 'lazyRender', d: true, l: 'Lazy render off-screen items', s: 'Feed cards, comments and related videos below the fold skip layout and paint until scrolled near. Faster homepage. Turn off if the scrollbar jumps.' },
    { g: 'Performance', k: 'deferLayoutScript', d: true, r: 1, dep: 'tabLayout', l: 'Load tab layout only when needed', s: 'Outside watch pages the tab-layout code is compiled when the browser is idle instead of during page load.' },
];
