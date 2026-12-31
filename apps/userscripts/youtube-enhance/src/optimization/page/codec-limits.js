  /* ---------- codec / FPS limits (h264ify style) ---------- */
  if (cfg.blockNonH264 || cfg.limitFps30) {
    const BAD = /webm|vp0?8|vp0?9|av01/i;
    const FPS = /framerate=(\d+)/;
    const rejected = (t) => {
      if (typeof t !== 'string') return false;
      if (cfg.blockNonH264 && BAD.test(t)) return true;
      if (cfg.limitFps30) { const m = FPS.exec(t); if (m && +m[1] > 30) return true; }
      return false;
    };
    for (const name of ['MediaSource', 'ManagedMediaSource', 'WebKitMediaSource']) {
      const MS = win[name];
      if (MS && typeof MS.isTypeSupported === 'function') {
        const orig = MS.isTypeSupported.bind(MS);
        try { MS.isTypeSupported = (t) => (rejected(t) ? false : orig(t)); } catch (e) {}
      }
    }
    try {
      const cpt = HTMLMediaElement.prototype.canPlayType;
      HTMLMediaElement.prototype.canPlayType = function (t) { return rejected(t) ? '' : cpt.call(this, t); };
    } catch (e) {}
  }
