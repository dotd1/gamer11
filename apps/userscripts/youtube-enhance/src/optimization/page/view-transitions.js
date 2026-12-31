  /* ---------- view transitions: YouTube morphs snapshots of the old page into the new one
   * (thumbnail -> player, "watch next loaded"). That is the shrinking / growing player and the
   * squeezed text while a watch page loads. skipTransition() is the browser's own "no animation"
   * path: the DOM update still runs, YouTube's promises still settle, the page just appears. ---------- */
  if (cfg.noViewTransitions) {
    for (const P of [Document.prototype, Element.prototype]) {   // Element: scoped transitions (newer Chrome)
      try {
        const svt = P.startViewTransition;
        if (typeof svt !== 'function') continue;
        P.startViewTransition = function () {
          const t = svt.apply(this, arguments);
          try { t.skipTransition(); } catch (e) {}
          return t;
        };
      } catch (e) {}
    }
  }
