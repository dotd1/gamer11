  /* ---------- memory leak fix (+ optional direct thumbnail loading) ---------- */
  if (cfg.memoryLeakFix) {
    try {
      const P = (async () => {}).constructor;
      const wm = new WeakMap();
      const insp = (o) => (o && (o.polymerController || o.inst || o)) || 0;
      const best = (list) => {
        let b = null, bs = 0;
        if (list && list.length) for (const t of list) { const s = (t.width || 0) * (t.height || 0); if (s > bs) { bs = s; b = t; } }
        return b;
      };
      Object.defineProperty(Element.prototype, 'usePatchedLifecycles', {
        enumerable: false, configurable: true,
        get() {
          const val = wm.get(this);
          if (val === undefined) return true;
          if (val === 0) return false;
          if (val && !this.isConnected && !this.classList.contains('style-scope')) return false;
          return val;
        },
        set(nv) {
          let control = false;
          switch ((this.nodeName || '').toLowerCase()) {
            case 'yt-attributed-string':
            case 'yt-image':
              control = !(this.classList && this.classList.length > 0);
              break;
            case 'yt-player-seek-continuation':
            case 'yt-payments-manager':
            case 'yt-visibility-monitor':
            case 'yt-live-chat-replay-continuation':
            case 'yt-reload-continuation':
            case 'yt-timed-continuation':
              control = true;
              break;
            case 'yt-img-shadow':
              if (nv && cfg.optimizeThumbnails) {
                const cnt = insp(this);
                const t0 = best(cnt && cnt.__data && cnt.__data.thumbnail && cnt.__data.thumbnail.thumbnails);
                const url0 = t0 && t0.url;
                if (url0 && url0.length > 17) {
                  control = true;
                  P.resolve(0).then(() => {
                    const t2 = best(cnt && cnt.__data && cnt.__data.thumbnail && cnt.__data.thumbnail.thumbnails);
                    const img = cnt && cnt.$ && cnt.$.img;
                    if (img) img.src = `${(t2 && t2.url) || url0}`;
                  });
                }
              }
              break;
          }
          wm.set(this, control ? 0 : nv);
          return true;
        }
      });
    } catch (e) {}
  }
