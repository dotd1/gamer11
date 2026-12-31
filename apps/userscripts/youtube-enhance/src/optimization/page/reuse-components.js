  /* ---------- RM3 - reuse components (CY Fung, MIT): YouTube creates a new element for every
   * card / comment / chat row and throws the old one away. Elements detached for 4 s go into a
   * pool per (parent tag, component) and are handed back the next time YouTube asks for one,
   * so long sessions stop piling up garbage. ---------- */
  if (cfg.reuseComponents && win.location.hostname === 'www.youtube.com' && typeof WeakRef === 'function') {
    const insp = (o) => (o ? (o.polymerController || o.inst || o) : 0);
    const CONFIRM = 4000, CHECK = 400;
    const records = new WeakMap();   // element -> { ref, att, det, at, pooled }
    const ops = new Set();           // records, least recently changed first
    const pools = new Map();         // key -> records, oldest first
    let lastCheck = 0, holder = null;

    const timeCheck = () => {
      const ct = Date.now();
      if (ct - lastCheck < CHECK) return;
      lastCheck = ct;
      if (ops.size > 100000) { let i = 0; for (const r of ops) { if (i++ > 50000) break; ops.delete(r); } }
      const limit = ct - CONFIRM;
      for (const rec of ops) {
        if (rec.at > limit) break;
        if (rec.pooled || rec.att >= 0 || rec.det < 0) continue;
        const el = rec.ref.deref();
        if (!el || !el.__yteRm3) { ops.delete(rec); continue; }
        if (el.isConnected === false && insp(el).isAttached === false) {
          rec.pooled = true;
          let pool = pools.get(el.__yteRm3);
          if (!pool) pools.set(el.__yteRm3, (pool = []));
          pool.push(rec);
        }
      }
    };
    const touch = (cnt, attached) => {
      queueMicrotask(timeCheck);
      try {
        const el = cnt.hostElement;
        const rec = el instanceof HTMLElement && records.get(el);
        if (rec && rec.ref.deref() === el && el.isConnected === attached && cnt.isAttached === attached) {
          const ct = Date.now();
          if (attached) { rec.att = ct; rec.det = -1; } else { rec.det = ct; rec.att = -1; }
          rec.at = ct;
          ops.delete(rec);
          ops.add(rec);
        }
      } catch (e) {}
    };
    const attachedHook = function () { touch(this, true); return this.attached_yteRm3(); };
    const detachedHook = function () { touch(this, false); return this.detached_yteRm3(); };
    const hookLife = (cnt, name, fn) => {
      const saved = name + '_yteRm3';
      if (cnt[saved] || typeof cnt[name] !== 'function') return;
      const proto = cnt.constructor.prototype;
      if (proto && proto[name] === cnt[name]) {
        if (!proto[saved] && proto[name].length === 0) { proto[saved] = proto[name]; proto[name] = fn; }
      } else if (cnt[name].length === 3) { cnt[saved] = cnt[name]; cnt[name] = fn; }
    };
    const createHook = function (a, b, c, d) {
      queueMicrotask(timeCheck);
      const creator = this.is || (this.nodeName || '').toLowerCase();
      const comp = typeof a === 'string' ? a : (a && a.component) || '';
      const key = creator && comp ? creator + '.' + comp : '*';
      const pool = pools.get(key);
      try {
        while (pool && pool.length) {
          const rec = pool.shift();
          rec.pooled = false;
          const el = rec.ref.deref();
          if (!(rec.att < 0 && rec.det > 0 && el instanceof HTMLElement && el.isConnected === false &&
            insp(el).isAttached === false && el.parentNode === null)) continue;
          if (!holder) { holder = document.createElement('noscript'); document.body.prepend(holder); }
          holder.appendChild(el);   // YouTube expects a freshly created element to be renderable
          const cnt = insp(el);
          cnt.__dataInvalid = false;
          if (cnt.__data && typeof cnt.__data === 'object') cnt.__data = Object.assign({}, cnt.__data);
          cnt.__dataPending = {};
          cnt.__dataOld = {};
          try { cnt.markDirty(); } catch (e) {}
          try { cnt.markDirtyVisibilityObserver(); } catch (e) {}
          try { cnt.wasPrescan = cnt.wasVisible = false; } catch (e) {}
          return el;
        }
      } catch (e) {}
      const el = this.createComponent_yteRm3(a, b, c, d);
      try {
        const cnt = insp(el);
        hookLife(cnt, 'attached', attachedHook);
        hookLife(cnt, 'detached', detachedHook);
        el.__yteRm3 = key;
        records.set(el, { ref: new WeakRef(el), att: -1, det: -1, at: -1, pooled: false });
      } catch (e) {}
      return el;
    };
    const ce = document.createElement;
    if (typeof ce === 'function' && ce.length === 1) {
      document.createElement = function () {
        const r = ce.apply(this, arguments);
        try {
          const cnt = insp(r);
          const fn = cnt.createComponent_;
          if (typeof fn === 'function' && !cnt.createComponent_yteRm3 && (fn.length === 3 || fn.length === 4)) {
            const proto = cnt.constructor.prototype;
            if (proto && proto.createComponent_ === fn) {
              if (!proto.createComponent_yteRm3) { proto.createComponent_yteRm3 = fn; proto.createComponent_ = createHook; }
            } else { cnt.createComponent_yteRm3 = fn; cnt.createComponent_ = createHook; }
          }
        } catch (e) {}
        return r;
      };
    }
  }
