/* ---------------- boot part 2 ---------------- */

Rate.init();
Picture.load();
// before YouTube's scripts read the PREF cookie (this whole script runs at document-start)
if (IS_TOP && Opt.v.disablePlayerGradients) Ambient.forceOff();
Opt.applyLive();
UrlCleaner.clean();
PauseOnLoad.arm();
onReady(cleanupOldStorage);

if (IS_TOP && typeof GM_registerMenuCommand === 'function') {
    try {
        GM_registerMenuCommand('⚙ Settings', () => Settings.open('options'));
        GM_registerMenuCommand('🎨 Styles', () => Settings.open('styles'));
        GM_registerMenuCommand('⌨ Keybinds', () => Help.open());
    } catch (e) {}
}

if (SITE_UI) {
    if (Opt.v.tabLayout) injectTabview();
    onReady(() => {
        const theme = Store.get(KEYS.theme, null);
        if (theme) Theme.apply(theme, false);
        Controls.start();
        Autonav.later();
    });
}

log('- YouTube Enhance+ loaded -');
