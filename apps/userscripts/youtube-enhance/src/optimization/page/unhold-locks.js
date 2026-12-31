  /* ---------- Unhold YouTube Resource Locks (CY Fung, MIT): a tab holding a Web Lock or an open
   * IndexedDB connection is never frozen / discarded by the browser. YouTube does not need the
   * locks, and its databases are closed 18 s after the last one was opened. ---------- */
  if (cfg.unholdLocks && !/^\/live_chat/.test(win.location.pathname)) {
    try {
      const locks = win.navigator.locks;
      if (locks && typeof locks.request === 'function') {
        const NativePromise = (async () => {})().constructor;   // the real one, even if the page replaced window.Promise
        const never = () => new NativePromise(() => {});
        locks.request = never;
        locks.query = never;
      }
    } catch (e) {}
    try {
      const P = win.IDBFactory && win.IDBFactory.prototype;
      const open = P && P.open;
      if (typeof open === 'function') {
        const pending = new Set();
        let tid = 0;
        const closeAll = () => {
          tid = 0;
          for (const req of pending) { try { req.result.close(); } catch (e) {} }
          pending.clear();
        };
        P.open = function () {
          const req = open.apply(this, arguments);
          pending.add(req);
          if (tid) win.clearTimeout(tid);
          tid = win.setTimeout(closeAll, 18000);
          return req;
        };
      }
    } catch (e) {}
  }
