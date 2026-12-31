/* ---------- aggressive timer throttling (never within 1 s of a click / key / wheel) ---------- */
if (cfg.throttleTimers) {
  let inputAt = 0;
  const markInput = (e) => { if (e.isTrusted) inputAt = Date.now(); };
  for (const t of ['pointerdown', 'keydown', 'wheel', 'touchstart']) {
    document.addEventListener(t, markInput, { capture: true, passive: true });
  }
  const wrap = (orig, min, hard) => function (fn, delay, ...args) {
    if (typeof fn === 'function' && typeof delay === 'number' && delay >= min && delay < hard && Date.now() - inputAt >= 1000) delay = hard;
    return orig.call(win, fn, delay, ...args);
  };
  const st = win.setTimeout, si = win.setInterval;
  win.setTimeout = wrap(st, 200, 1000);
  win.setInterval = wrap(si, 1000, 2000);
  try {
    win.setTimeout.toString = st.toString.bind(st);
    win.setInterval.toString = si.toString.bind(si);
  } catch (e) {}
}
