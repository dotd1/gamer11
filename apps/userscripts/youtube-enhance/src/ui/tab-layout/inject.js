/* ---------------- tabview injection ---------------- */

function injectTabview() {
    let done = false;
    const run = () => {
        if (done) return;
        done = true;
        injectPage(executionScript, [`ck-${Date.now()}-${Math.floor(Math.random() * 314159265359 + 314159265359).toString(36)}`, !!Opt.v.autoMiniPlayer], 'tabview.execution');
        setStyle('tabview-main-css', `${TAB_LAYOUT_CSS.replace("${VAL_ROUNDED_A1}", 12)}${TAB_SKIN_CSS}\n\n/*# sourceURL=debug://tabview-youtube/tabview.main.css */\n`);
    };
    if (!Opt.v.deferLayoutScript || isWatchPage()) { run(); return; }
    // Home / search / channel: the ~180 KB layout script and its CSS are only used on watch pages.
    // Compile them when the browser is idle, or at the latest when the first navigation starts
    // (always before YouTube builds the watch page). The script hooks custom-element prototypes
    // through customElements.whenDefined, so loading it after YouTube's own scripts is fine.
    document.addEventListener('yt-navigate-start', run, { capture: true, once: true });
    if (typeof window.requestIdleCallback === 'function') window.requestIdleCallback(run, { timeout: 5000 });
    else window.setTimeout(run, 3000);
}
