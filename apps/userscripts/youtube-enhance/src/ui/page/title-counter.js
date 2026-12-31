  /* ---------- "(3) YouTube" notification counter in the tab title ---------- */
  if (cfg.disableNotifications) {
    try {
      const d = Object.getOwnPropertyDescriptor(Document.prototype, 'title');
      if (d && d.get && d.set) {
        Object.defineProperty(Document.prototype, 'title', {
          configurable: true, enumerable: true,
          get() { return d.get.call(this); },
          set(v) { return d.set.call(this, String(v).replace(/^\(\d+\+?\)\s*/, '')); }
        });
      }
    } catch (e) {}
  }
