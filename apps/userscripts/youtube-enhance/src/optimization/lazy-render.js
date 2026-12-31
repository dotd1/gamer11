// content-visibility:auto = the browser skips rendering work for boxes far off-screen;
// "auto <h>" remembers each box's real height once it has been rendered (no repeated jumps)
const LAZY_RENDER_CSS = `ytd-rich-grid-renderer ytd-rich-item-renderer{content-visibility:auto;contain-intrinsic-size:auto 340px}
ytd-rich-section-renderer{content-visibility:auto;contain-intrinsic-size:auto 600px}
ytd-section-list-renderer ytd-video-renderer,ytd-grid-video-renderer{content-visibility:auto;contain-intrinsic-size:auto 220px}
ytd-comment-thread-renderer{content-visibility:auto;contain-intrinsic-size:auto 140px}
#related ytd-compact-video-renderer,#related yt-lockup-view-model{content-visibility:auto;contain-intrinsic-size:auto 100px}`;
