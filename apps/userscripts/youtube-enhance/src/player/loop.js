/* ---------------- loop ---------------- */

const Loop = {
    on: !!Store.get(KEYS.loop, false),
    apply(video) {
        if (Loop.on && isMainVideo(video) && !video.loop) video.loop = true;
    },
    toggle() {
        Loop.on = !Loop.on;
        Store.set(KEYS.loop, Loop.on);
        const v = mainVideo();
        if (v) {
            v.loop = Loop.on;   // off: cleared once; YouTube's own loop menu keeps working
            showTips(v, Loop.on ? 'Loop: on' : 'Loop: off');
        }
        Toolbox.setLoopIcon(Loop.on);
    }
};
