// Bakes settings.json into the HUD++ and Hide Investments paks. See README.md.
"use strict";
const fs = require("fs"), path = require("path"), vm = require("vm"), zlib = require("zlib"), crypto = require("crypto");
const { spawnSync } = require("child_process");

const DEFAULT_ADDONS = "C:\\Program Files (x86)\\Steam\\steamapps\\common\\Deadlock\\game\\citadel\\addons";
const DEFAULT_BACKUP = "D:\\gamer11-private\\games\\deadlock\\local-settings-backup";
const MODS = {
  hudpp: { label: "HUD++", script: "panorama/scripts/hudpp_store.vjs_c" },
  hideInvestments: { label: "Hide Investments", script: "panorama/scripts/hide_investments.vjs_c" }
};
const SETTINGS_SCRIPT = "panorama/scripts/hudpp_settings.vjs_c";
const MARKER = /\/\* gamer11-local-settings original=([0-9a-f]{64}) \*\//;
const TMP = /^local-settings-(new|old)-.*\.tmp$/;

class Fail extends Error {}
const fail = m => { throw new Fail(m); };
const sha = b => crypto.createHash("sha256").update(b).digest("hex");
const markerFor = hash => `/* gamer11-local-settings original=${hash} */\n`;

// ---- options

function sameFolder(a, b) {
  const norm = p => { p = path.resolve(p); try { p = fs.realpathSync.native(p); } catch (e) {} return p.replace(/[\\/]+$/, "").toLowerCase(); };
  if (norm(a) === norm(b)) return true;
  try {
    const x = fs.statSync(a, { bigint: true }), y = fs.statSync(b, { bigint: true });
    return x.ino === y.ino && x.dev === y.dev;
  } catch (e) { return false; }
}

function parseArgs(argv) {
  const o = { addons: DEFAULT_ADDONS, backup: DEFAULT_BACKUP, settings: path.join(__dirname, "settings.json"), restore: false, dryRun: false, ignoreRunning: false };
  const flags = { "--restore": "restore", "--dry-run": "dryRun", "--ignore-running": "ignoreRunning" };
  const values = { "--addons": "addons", "--backup": "backup", "--settings": "settings" };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (flags[a]) o[flags[a]] = true;
    else if (values[a]) {
      const v = argv[++i];
      if (!v || v.startsWith("--")) fail(`${a} needs a path.`);
      o[values[a]] = path.resolve(v);
    } else fail(`Unknown option: ${a}`);
  }
  if (o.ignoreRunning && sameFolder(o.addons, DEFAULT_ADDONS)) fail("--ignore-running is only for test copies, not the real addons folder.");
  return o;
}

function isRunning(name) {
  const r = spawnSync(path.join(process.env.SystemRoot || "C:\\Windows", "System32", "tasklist.exe"), ["/FI", `IMAGENAME eq ${name}`, "/FO", "CSV", "/NH"], { encoding: "utf8", windowsHide: true });
  if (r.error || r.status !== 0) fail("Could not check whether Deadlock is running (tasklist failed). Nothing changed.");
  return r.stdout.toLowerCase().includes(`"${name.toLowerCase()}"`);
}

// ---- VPK (tree strings as latin1, so any byte survives)

function parseTree(b, hdr, end) {
  let o = hdr;
  const out = [];
  const rs = () => { const e = b.indexOf(0, o); if (e < 0 || e >= end) fail("damaged VPK tree"); const s = b.toString("latin1", o, e); o = e + 1; return s; };
  for (;;) {
    const ext = rs(); if (!ext) break;
    for (;;) {
      const dir = rs(); if (!dir) break;
      for (;;) {
        const name = rs(); if (!name) break;
        if (o + 18 > end) fail("damaged VPK tree");
        const pre = b.readUInt16LE(o + 4);
        out.push({ ext, dir, name, crc: b.readUInt32LE(o), ai: b.readUInt16LE(o + 6), off: b.readUInt32LE(o + 8), len: b.readUInt32LE(o + 12),
          pre: b.subarray(o + 18, o + 18 + pre), path: ((dir === " " ? "" : dir + "/") + name + (ext === " " ? "" : "." + ext)).toLowerCase() });
        o += 18 + pre;
      }
    }
  }
  return out;
}

function header(b) {
  if (b.length < 12 || b.readUInt32LE(0) !== 0x55aa1234) fail("not a VPK file");
  const ver = b.readUInt32LE(4);
  if (ver !== 1 && ver !== 2) fail("unknown VPK version " + ver);
  const hdr = ver === 2 ? 28 : 12;
  return { hdr, end: hdr + b.readUInt32LE(8) };
}

// only the names inside a pak: reads the tree, not the data
function listPak(file) {
  const fd = fs.openSync(file, "r");
  try {
    const h = Buffer.alloc(12);
    fs.readSync(fd, h, 0, 12, 0);
    const { hdr, end } = header(h);
    if (end > fs.fstatSync(fd).size) fail("damaged VPK file");
    const b = Buffer.alloc(end);
    for (let got = 0; got < end;) { const n = fs.readSync(fd, b, got, end - got, got); if (!n) fail("damaged VPK file"); got += n; }
    return parseTree(b, hdr, end);
  } finally { fs.closeSync(fd); }
}

// the whole pak; each entry gets data = its full content, checked against its CRC
function parsePak(b) {
  const { hdr, end } = header(b);
  if (end > b.length) fail("damaged VPK file");
  const seen = new Set();
  return parseTree(b, hdr, end).map(e => {
    if (e.ai !== 0x7fff && e.len) fail("its data is in a separate archive file, which this tool does not support");
    if (seen.has(e.path)) fail("two entries named " + e.path);
    seen.add(e.path);
    if (end + e.off + e.len > b.length) fail("damaged entry " + e.path);
    const data = b.subarray(end + e.off, end + e.off + e.len);
    e.data = e.pre.length ? Buffer.concat([e.pre, data]) : data;
    if (zlib.crc32(e.data) !== e.crc) fail("wrong checksum on " + e.path);
    return e;
  });
}

function buildPak(entries) {
  const exts = new Map();
  for (const e of entries) {
    if (!exts.has(e.ext)) exts.set(e.ext, new Map());
    const dirs = exts.get(e.ext);
    if (!dirs.has(e.dir)) dirs.set(e.dir, []);
    dirs.get(e.dir).push(e);
  }
  const z = s => Buffer.from(s + "\0", "latin1"), tree = [], data = [];
  let off = 0;
  for (const [ext, dirs] of exts) {
    tree.push(z(ext));
    for (const [dir, files] of dirs) {
      tree.push(z(dir));
      for (const e of files) {
        const m = Buffer.alloc(18);
        m.writeUInt32LE(zlib.crc32(e.data), 0);
        m.writeUInt16LE(0x7fff, 6);
        m.writeUInt32LE(off, 8);
        m.writeUInt32LE(e.data.length, 12);
        m.writeUInt16LE(0xffff, 16);
        tree.push(z(e.name), m);
        data.push(e.data);
        off += e.data.length;
      }
      tree.push(z(""));
    }
    tree.push(z(""));
  }
  tree.push(z(""));
  const t = Buffer.concat(tree), h = Buffer.alloc(12);
  h.writeUInt32LE(0x55aa1234, 0);
  h.writeUInt32LE(1, 4);
  h.writeUInt32LE(t.length, 8);
  return Buffer.concat([h, t, ...data]);
}

// ---- .vjs_c: the script is the last block (DATA), plain text

function dataBlock(b, name) {
  const bad = why => fail(`${name}: unexpected file format (${why}). The mod may have changed; this tool needs an update.`);
  if (b.length < 28 || b.readUInt32LE(0) !== b.length) bad("size");
  const count = b.readUInt32LE(12), first = 8 + b.readUInt32LE(8);
  if (!count || first + count * 12 > b.length) bad("blocks");
  let last = null, furthest = 0;
  for (let i = 0; i < count; i++) {
    const p = first + i * 12, start = p + 4 + b.readUInt32LE(p + 4), size = b.readUInt32LE(p + 8);
    last = { type: b.toString("latin1", p, p + 4), start, size, sizeAt: p + 8 };
    if (start < furthest) bad("block order");
    furthest = start + size;
  }
  if (last.type !== "DATA" || furthest !== b.length) bad("DATA is not the last block");
  return last;
}

function readScript(b, name) { return b.toString("latin1", dataBlock(b, name).start); }

function writeScript(b, js, name) {
  const d = dataBlock(b, name), out = Buffer.concat([b.subarray(0, d.start), Buffer.from(js, "latin1")]);
  out.writeUInt32LE(out.length, 0);
  out.writeUInt32LE(out.length - d.start, d.sizeAt);
  return out;
}

// ---- the mods' scripts

// runs mod code with nothing of ours inside; only a string comes out
function runInVm(code, what) {
  try {
    const r = vm.runInNewContext(`var __q = [], $ = { Schedule: function (t, f) { __q.push(f); return __q.length; }, CancelScheduled: function () {}, Msg: function () {} };\n${code}`,
      Object.create(null), { timeout: 2000, contextCodeGeneration: { strings: false, wasm: false } });
    if (typeof r !== "string") throw new Error("no result");
    return JSON.parse(r);
  } catch (e) { fail(`${what} could not be read (${e.message}). The mod may have changed; this tool needs an update.`); }
}

function readRules(settingsJs) {
  const r = runInVm(settingsJs + "\n;JSON.stringify({ defaults: HudppSettings.DEFAULTS, toggles: Object.keys(HudppSettings.TOGGLES), steps: HudppSettings.STEPS })", "HUD++'s settings list");
  const okRules = r.defaults && r.toggles.length && r.toggles.every(k => typeof r.defaults[k] === "boolean") &&
    Object.keys(r.steps).length && Object.keys(r.steps).every(k => ["min", "max", "step"].every(f => Number.isFinite(r.steps[k][f])) && r.steps[k].step > 0 && Number.isFinite(r.defaults[k]));
  if (!okRules) fail("HUD++'s settings list has changed; this tool needs an update.");
  return r;
}

function readSettings(file) {
  let text, s;
  try { text = fs.readFileSync(file, "utf8").replace(/^\uFEFF/, ""); } catch (e) { fail(`Can't read ${file} (${e.code}).`); }
  try { s = JSON.parse(text); } catch (e) { fail(`settings.json is not valid JSON: ${e.message}`); }
  const isObj = v => !!v && typeof v === "object" && !Array.isArray(v), errors = [];
  if (!isObj(s)) fail('settings.json must hold { "hudpp": {...}, "hideInvestments": {...} }.');
  for (const k of Object.keys(s)) if (!MODS[k]) errors.push(`unknown section "${k}"`);
  for (const k of Object.keys(MODS)) if (!isObj(s[k])) errors.push(`section "${k}" is missing or not { ... }`);
  if (!errors.length) {
    // JSON.parse silently keeps the last of two equal keys
    for (const k of [...Object.keys(MODS), ...Object.keys(s.hudpp), ...Object.keys(s.hideInvestments)])
      if (text.split(JSON.stringify(k)).length > 2) errors.push(`"${k}" is there twice`);
    for (const k of Object.keys(s.hideInvestments)) if (k !== "mode") errors.push(`hideInvestments: unknown key "${k}"`);
    if (![0, 1, 2].includes(s.hideInvestments.mode)) errors.push("hideInvestments.mode must be 0, 1 or 2");
  }
  if (errors.length) fail("settings.json:\n  " + errors.join("\n  "));
  return s;
}

function checkHudpp(given, rules) {
  const errors = [], values = {}, missing = [];
  for (const [k, v] of Object.entries(given)) {
    const st = Object.hasOwn(rules.steps, k) ? rules.steps[k] : null;
    if (rules.toggles.includes(k)) {
      if (typeof v !== "boolean") errors.push(`${k} must be true or false`);
      else values[k] = v;
    } else if (st) {
      if (typeof v !== "number") { errors.push(`${k} must be a number`); continue; }
      if (v < st.min || v > st.max) { errors.push(`${k} is ${v}; allowed ${st.min} to ${st.max}`); continue; }
      const near = Math.round(Math.round(v / st.step) * st.step * 10000) / 10000;   // HUD++'s own rounding
      if (Math.abs(near - v) > 1e-6) errors.push(`${k} is ${v}; it goes in steps of ${st.step}`);
      else values[k] = near;
    } else errors.push(`unknown key "${k}"`);
  }
  if (errors.length) fail("settings.json, hudpp:\n  " + errors.join("\n  "));
  for (const k of [...rules.toggles, ...Object.keys(rules.steps)]) if (!Object.hasOwn(values, k)) { values[k] = rules.defaults[k]; missing.push(k); }
  return { values, missing };
}

function patchStore(js, settingsJs, embedded) {
  const api = runInVm(js + "\n;JSON.stringify(Object.keys(HudppStore).sort())", "HUD++'s storage script");
  if (api.join() !== "enabled,hold,load,save") fail("HUD++'s storage script has changed; this tool needs an update.");
  const out = `var HudppStore = (function () {
  "use strict";
  // values from games/deadlock/local-settings/settings.json; t: when Apply ran (a later change in the game wins)
  var SETTINGS = ${JSON.stringify(JSON.stringify(embedded))};
  return {
    enabled: function () { return false; },
    // the short wait: the minimap panel may not be there yet when the HUD's script starts
    load: function (parent, cb) { $.Schedule(0.5, function () { cb(null, JSON.parse(SETTINGS)); }); },
    save: function (parent, settings, cb) { if (cb) cb("local file"); },
    hold: function () {}
  };
})();
`;
  const got = runInVm(`${settingsJs}\n${out}\nvar __r; HudppStore.load(null, function (e, s) { __r = HudppSettings.normalize(s); }); __q[0](); JSON.stringify(__r)`, "The patched storage script");
  const keys = o => JSON.stringify(Object.keys(o).sort().map(k => [k, o[k]]));
  if (keys(got) !== keys(embedded)) fail("HUD++ would change the values it is given; this tool needs an update.");
  return out;
}

const HIDE_CUT_SHA = "b32717331a40ae4709bb127d51529407f2d9839febbd20e4d81a93b83055953a";
const HIDE_WEB_WORDS = /\b(BRIDGE|BKEY|bridge|bReady|bNonce|bQueue|bBusy|bLoads|bChain|bSend|bRequest|getTries|sendPick|unsaved|useStored|askStored|onTitle|loadPage|startBridge|loadTimeout|CitadelHTMLPanel|SetURL|HTMLTitle)\b/;

function patchHide(js, mode) {
  const changed = what => fail(`Hide Investments has changed (${what}); this tool needs an update.`);
  const at = s => { const i = js.indexOf(s); if (i < 0 || js.indexOf(s, i + 1) >= 0) changed(`expected exactly one: ${s.trim().split("\n")[0]}`); return i; };
  const swap = (from, to) => { const i = at(from); js = js.slice(0, i) + to + js.slice(i + from.length); };

  swap('    var BRIDGE = "https://mixboat.github.io/deadlock-mod-pages/shop-notes/", BKEY = "classic_investments_mode";\n', "");
  swap('    var mode = typeof G.mode === "number" ? G.mode : 0;\n    var loaded = typeof G.mode === "number";\n',
    `    var picked = typeof G.mode === "number", loaded = true;\n    var mode = picked ? G.mode : ${mode};\n`);
  // everything that talks to the page, pinned by hash so an updated mod can't lose something new here
  const from = at("    function unsaved() {"), to = at("    var hidden = [];\n");
  if (to < from || sha(Buffer.from(js.slice(from, to), "latin1")) !== HIDE_CUT_SHA) changed("its storage code");
  js = js.slice(0, from) + `    function saveMode() {
        G.mode = mode; setFinal();
        if (root.IsValid()) root.SetAttributeString("hinv_mode", String(mode));
    }
` + js.slice(to);
  swap('    if (loaded) note("mode", mode + " (kept from earlier in this game session)");\n    try { startBridge(); } catch (e) { $.Msg("[HideInvest] storage page: " + e); }\n    if (!loaded) $.Schedule(12.0, loadTimeout);\n',
    '    note("mode", mode + (picked ? " (kept from earlier in this game session)" : " (settings file)"));\n');
  const left = HIDE_WEB_WORDS.exec(js);
  if (left) changed(`"${left[0]}" is still used`);
  return js;
}

// ---- paks and backups

function findPaks(addons) {
  let names;
  try { names = fs.readdirSync(addons, { withFileTypes: true }).filter(d => !d.isDirectory() && /^pak.*_dir\.vpk$/i.test(d.name)).map(d => d.name).sort(); }
  catch (e) { fail(`Can't read the addons folder ${addons} (${e.code}).`); }
  const found = {};
  for (const id in MODS) found[id] = [];
  for (const name of names) {
    let has;
    try { has = new Set(listPak(path.join(addons, name)).map(e => e.path)); }
    catch (e) { console.log(`Note: skipped ${name} (${e.message}).`); continue; }
    for (const id in MODS) if (has.has(MODS[id].script)) found[id].push(name);
  }
  const paks = [];
  for (const id in MODS) {
    if (found[id].length > 1) fail(`${MODS[id].label} is in more than one pak: ${found[id].join(", ")}. Turn all but one off, then try again.`);
    if (!found[id].length) { console.log(`Warning: ${MODS[id].label} not found; skipped.`); continue; }
    paks.push({ id, label: MODS[id].label, name: found[id][0], file: path.join(addons, found[id][0]) });
  }
  if (!paks.length) fail("Neither mod was found in " + addons);
  if (paks.length === 2 && paks[0].name === paks[1].name) fail(`Both mods are in one pak (${paks[0].name}); this tool does not support that.`);
  return paks;
}

function script(entries, name) {
  const e = entries.find(x => x.path === name);
  return e ? readScript(e.data, name) : fail(`${name} is missing from the pak.`);
}

const backupFile = (backup, id, hash) => path.join(backup, `${id}-${hash}.vpk`);

function readManifest(backup) {
  let text;
  try { text = fs.readFileSync(path.join(backup, "manifest.json"), "utf8"); }
  catch (e) { if (e.code === "ENOENT") return { originals: {}, patched: {} }; fail(`Can't read the backup manifest in ${backup} (${e.code}).`); }
  try { const m = JSON.parse(text); if (m.originals && m.patched) return m; } catch (e) {}
  fail(`The backup manifest in ${backup} is damaged.`);
}

// reads each pak and its original: the pak itself if unpatched, else the backup it was made from
function loadPaks(paks, backup) {
  const manifest = readManifest(backup);
  for (const p of paks) {
    const wrap = (what, fn) => { try { return fn(); } catch (e) { fail(`${what}: ${e.message}`); } };
    p.current = wrap(p.name, () => fs.readFileSync(p.file));
    p.currentSha = sha(p.current);
    const entries = wrap(p.name, () => parsePak(p.current)), mark = MARKER.exec(script(entries, MODS[p.id].script));
    p.patched = !!mark;
    if (!mark) { p.original = p.current; p.originalSha = p.currentSha; p.entries = entries; continue; }
    const hash = manifest.patched[p.currentSha], file = backupFile(backup, p.id, mark[1]);
    if (hash !== mark[1] || !fs.existsSync(file))
      fail(`${p.name} (${p.label}) is already patched, but its original is not in the backup folder ${backup}.\n  ` +
        "Reinstall the mod in Grimoire, then run Apply again." + (fs.existsSync(file) ? `\n  (The pak was changed after Apply. The original it started from: ${file})` : ""));
    p.original = wrap(file, () => fs.readFileSync(file));
    p.originalSha = mark[1];
    if (sha(p.original) !== hash) fail(`The backup ${file} is damaged. Reinstall the mod in Grimoire, then run Apply again.`);
    p.entries = wrap(file, () => parsePak(p.original));
    if (MARKER.test(script(p.entries, MODS[p.id].script))) fail(`The backup ${file} is a patched pak, not an original.`);
  }
  return manifest;
}

function build(p, settings, now) {
  const name = MODS[p.id].script, js = script(p.entries, name);
  let out;
  if (p.id === "hudpp") {
    const settingsJs = script(p.entries, SETTINGS_SCRIPT), rules = readRules(settingsJs), { values, missing } = checkHudpp(settings.hudpp, rules);
    if (missing.length) console.log(`Note: not in settings.json, HUD++'s default used: ${missing.map(k => `${k} ${values[k]}`).join(", ")}`);
    out = patchStore(js, settingsJs, { v: 1, t: now, ...values });
  } else out = patchHide(js, settings.hideInvestments.mode);
  out = markerFor(p.originalSha) + out;
  try { new vm.Script(out, { filename: name }); } catch (e) { fail(`${p.label}: the patched script has a syntax error: ${e.message}`); }
  if (/CitadelHTMLPanel|SetURL/.test(out)) fail(`${p.label}: the patched script still uses a webpage.`);

  p.output = buildPak(p.entries.map(e => e.path === name ? { ...e, data: writeScript(e.data, out, name) } : e));
  const check = new Map(parsePak(p.output).map(e => [e.path, e]));
  if (check.size !== p.entries.length) fail(`${p.name}: the new pak lost files.`);
  for (const e of p.entries) {
    const n = check.get(e.path), same = n && n.ext === e.ext && n.dir === e.dir && n.name === e.name;
    if (!same || (e.path === name ? readScript(n.data, name) !== out : !n.data.equals(e.data))) fail(`${p.name}: ${e.path} came out wrong.`);
  }
}

function writeChecked(file, data) {
  const fd = fs.openSync(file, "w");
  try { fs.writeFileSync(fd, data); fs.fsyncSync(fd); } finally { fs.closeSync(fd); }
  if (!fs.readFileSync(file).equals(data)) fail(`${file} was not written correctly.`);
}

// virus scanners hold new files for a moment
function rename(from, to) {
  for (let i = 0; ; i++) {
    try { fs.renameSync(from, to); return; } catch (e) {
      if (i >= 5 || !["EPERM", "EACCES", "EBUSY"].includes(e.code)) throw e;
      Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 100);
    }
  }
}

function writeSafely(file, data) {
  try { writeChecked(file + ".tmp", data); rename(file + ".tmp", file); } finally { fs.rmSync(file + ".tmp", { force: true }); }
}

// originals and manifest go to disk before any pak is touched, so a crash never leaves a patched pak without its original
function saveBackups(paks, backup, manifest) {
  try {
    fs.mkdirSync(backup, { recursive: true });
    for (const p of paks) {
      const file = backupFile(backup, p.id, p.originalSha);
      if (!fs.existsSync(file) || sha(fs.readFileSync(file)) !== p.originalSha) writeSafely(file, p.original);
      if (!manifest.originals[p.originalSha]) manifest.originals[p.originalSha] = { mod: p.id, name: p.name, saved: new Date().toISOString() };
      manifest.patched[sha(p.output)] = p.originalSha;
    }
    writeSafely(path.join(backup, "manifest.json"), Buffer.from(JSON.stringify(manifest, null, 2) + "\n"));
  } catch (e) { fail(`Can't write the backup to ${backup} (${e.message}). The mods were not changed.`); }
}

// replaces every pak's file with p.output, or none of them
function swapAll(paks, deps) {
  const done = [], keep = new Set();
  const tmp = (kind, p) => path.join(path.dirname(p.file), `local-settings-${kind}-${p.name}.tmp`);
  const clean = () => { for (const p of paks) for (const k of ["new", "old"]) if (!keep.has(tmp(k, p))) try { fs.rmSync(tmp(k, p), { force: true }); } catch (e) {} };
  try {
    for (const f of fs.readdirSync(path.dirname(paks[0].file))) if (TMP.test(f)) fs.rmSync(path.join(path.dirname(paks[0].file), f));   // left by a crash
    for (const p of paks) {
      writeChecked(tmp("new", p), p.output);
      try { fs.linkSync(p.file, tmp("old", p)); } catch (e) { fs.copyFileSync(p.file, tmp("old", p)); }
      if (sha(fs.readFileSync(tmp("old", p))) !== p.currentSha) fail(`${p.name} was changed by another program meanwhile.`);
    }
    for (const p of paks) {
      if (sha(fs.readFileSync(p.file)) !== p.currentSha) fail(`${p.name} was changed by another program meanwhile.`);
      deps.rename(tmp("new", p), p.file);
      done.push(p);
    }
  } catch (e) {
    const stuck = [];
    for (const p of done.reverse()) {
      try { deps.rename(tmp("old", p), p.file); if (sha(fs.readFileSync(p.file)) !== p.currentSha) throw new Error("wrong content"); }
      catch (e2) { keep.add(tmp("old", p)); stuck.push(`${p.name} (its previous version: ${tmp("old", p)})`); }
    }
    clean();
    fail(`Replacing the paks failed: ${e.message}\n  ` + (stuck.length ? "COULD NOT PUT BACK: " + stuck.join(", ") : "The paks are as they were before."));
  }
  clean();
}

// ---- main

function run(argv, deps) {
  if (typeof zlib.crc32 !== "function") fail("This needs Node 22.2 or newer.");
  const o = parseArgs(argv);
  const checkGame = () => {
    if (o.ignoreRunning || !deps.isRunning("deadlock.exe")) return;
    if (!o.dryRun) fail("Deadlock is running. Close it, then run this again.");
    console.log("Note: Deadlock is running; a real run would stop here.");
  };
  checkGame();
  const settings = o.restore ? null : readSettings(o.settings);
  const paks = findPaks(o.addons), manifest = loadPaks(paks, o.backup);

  if (o.restore) {
    for (const p of paks) if (!p.patched) console.log(`${p.label}: ${p.name} is not patched; left alone.`);
    const todo = paks.filter(p => p.patched);
    for (const p of todo) p.output = p.original;
    if (o.dryRun) { for (const p of todo) console.log(`${p.label}: ${p.name} would be restored.`); console.log("Dry run: nothing written."); return; }
    if (!todo.length) { console.log("Nothing to restore."); return; }
    checkGame();
    swapAll(todo, deps);
    for (const p of todo) console.log(`${p.label}: original put back in ${p.name}.`);
    return;
  }

  const now = Date.now();
  for (const p of paks) build(p, settings, now);
  if (o.dryRun) { for (const p of paks) console.log(`${p.label}: ${p.name} is ready to patch.`); console.log("Dry run: nothing written."); return; }
  checkGame();
  saveBackups(paks, o.backup, manifest);
  swapAll(paks, deps);
  for (const p of paks) console.log(`${p.label}: settings written into ${p.name}.`);
  console.log("Done. Start Deadlock.");
}

function main(argv, deps) {
  try { run(argv, { isRunning, rename, ...deps }); return 0; }
  catch (e) { console.error("ERROR: " + (e instanceof Fail ? e.message : e.stack)); return 1; }
}

module.exports = { main, parseArgs, sameFolder, isRunning, parsePak, buildPak, readScript, writeScript, dataBlock, patchHide, sha, MODS, MARKER, DEFAULT_ADDONS, DEFAULT_BACKUP };
if (require.main === module) process.exitCode = main(process.argv.slice(2));
