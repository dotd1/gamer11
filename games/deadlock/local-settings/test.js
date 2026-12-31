// Offline checks, on copies only.
// usage: node test.js <folder with unpatched pak03_dir.vpk and pak23_dir.vpk> [work folder]
"use strict";
const fs = require("fs"), path = require("path"), os = require("os"), vm = require("vm"), assert = require("assert");
const { spawn } = require("child_process");
const A = require("./apply.js");

const [srcArg, workArg] = process.argv.slice(2);
if (!srcArg) { console.error("usage: node test.js <folder with pak03_dir.vpk and pak23_dir.vpk> [work folder]"); process.exit(2); }
if (workArg) fs.mkdirSync(workArg, { recursive: true });
const WORK = fs.mkdtempSync(path.join(workArg || os.tmpdir(), "run-"));
const SRC = { hudpp: "pak03_dir.vpk", hide: "pak23_dir.vpk" };
const ORIG = {}, HASH = {};
for (const k in SRC) { ORIG[k] = fs.readFileSync(path.join(srcArg, SRC[k])); HASH[k] = A.sha(ORIG[k]); }
// fixed values, so editing settings.json can't break the tests
for (const [k, m] of [["hudpp", "hudpp"], ["hide", "hideInvestments"]]) {
  const e = A.parsePak(ORIG[k]).find(x => x.path === A.MODS[m].script);
  if (!e || A.MARKER.test(A.readScript(e.data, e.path))) { console.error(SRC[k] + " must be the original (unpatched) mod."); fs.rmSync(WORK, { recursive: true }); process.exit(2); }
}
const GOOD = {
  hudpp: {
    passives: true, actives: true, oldBars: true, barsCL: false, barsMin: true, missing: true, rift: true, names: false, buys: true, gaugesOff: true,
    mmOp: 100, mmBg: 70, mmSize: 95, mmX: 0, mmY: 0, mmRings: true, mmRingF: 0, mmRingE: 0, mmUlt: true,
    xCustom: true, xStyle: 7, xDot: 50, xDotOp: 100, xColor: 18, xBody: 50, xHead: 11, xDur: 0.1, xFlash: false, xNoLines: false,
    xLength: 4, xWidth: 2, xGap: 7, xScale: 100, xOp: 100, xBorder: 0, xBorderOp: 0, xGlow: true
  },
  hideInvestments: { mode: 0 }
};
const P = "panorama/scripts/";
const STORE = A.MODS.hudpp.script, HIDE = A.MODS.hideInvestments.script;

const entriesOf = b => new Map(A.parsePak(b).map(e => [e.path, e]));
const js = (pak, name) => A.readScript(entriesOf(pak).get(name).data, name);
const plain = o => JSON.parse(JSON.stringify(o));
const clone = f => { const s = plain(GOOD); f(s); return s; };

// a fresh addons + backup + settings; run() works in this process and always names all three paths
let n = 0;
function box(settings = GOOD) {
  const dir = path.join(WORK, "t" + ++n), b = { addons: path.join(dir, "addons"), backup: path.join(dir, "backup"), settings: path.join(dir, "settings.json") };
  fs.mkdirSync(b.addons, { recursive: true });
  b.hudpp = path.join(b.addons, SRC.hudpp);
  b.hide = path.join(b.addons, SRC.hide);
  fs.writeFileSync(b.hudpp, ORIG.hudpp);
  fs.writeFileSync(b.hide, ORIG.hide);
  b.set = s => fs.writeFileSync(b.settings, typeof s === "string" ? s : JSON.stringify(s, null, 2));
  b.set(settings);
  b.args = (...extra) => ["--addons", b.addons, "--backup", b.backup, "--settings", b.settings, ...extra];
  b.run = (extra = [], deps = { isRunning: () => false }) => {
    const log = console.log, err = console.error, lines = [];
    console.log = console.error = m => lines.push(m);
    let code;
    try { code = A.main(b.args(...extra), deps); } finally { console.log = log; console.error = err; }
    return { code, out: lines.join("\n") };
  };
  b.ok = (...x) => { const r = b.run(...x); assert.strictEqual(r.code, 0, r.out); return r.out; };
  b.refused = (re, ...x) => { const before = b.state(), r = b.run(...x); assert.strictEqual(r.code, 1, "should be refused: " + r.out); assert.match(r.out, re); assert.deepStrictEqual(b.state(), before, "files changed"); };
  b.state = () => fs.readdirSync(b.addons).sort().map(f => f + " " + (fs.statSync(path.join(b.addons, f)).isFile() ? A.sha(fs.readFileSync(path.join(b.addons, f))) : "dir"));
  b.originals = () => assert.deepStrictEqual(b.state(), [`${SRC.hudpp} ${HASH.hudpp}`, `${SRC.hide} ${HASH.hide}`]);
  return b;
}

// ---- a small stand-in for Panorama

class Panel {
  constructor(type, parent, id) {
    Object.assign(this, { paneltype: type, id: id || "", parent, kids: [], attrs: {}, classes: new Set(), events: {}, vars: {}, valid: true, visible: true, text: "", hover: false,
      actuallayoutwidth: 50, actuallayoutheight: 20, actualxoffset: 0, actualyoffset: 0, actualuiscale_x: 1 });
    this.style = new Proxy({}, { get: (t, k) => k in t ? t[k] : null, set: (t, k, v) => { t[k] = v; return true; } });
    if (parent) parent.kids.push(this);
  }
  IsValid() { return this.valid; }
  GetParent() { return this.parent || null; }
  GetChildCount() { return this.kids.length; }
  GetChild(i) { return this.kids[i] || null; }
  FindChild(id) { return this.kids.find(k => k.id === id) || null; }
  all() { return this.kids.flatMap(k => [k, ...k.all()]); }
  FindChildTraverse(id) { return this.all().find(k => k.id === id) || null; }
  FindChildrenWithClassTraverse(c) { return this.all().filter(k => k.classes.has(c)); }
  GetAttributeString(k, d) { return k in this.attrs ? this.attrs[k] : d; }
  SetAttributeString(k, v) { assert.strictEqual(typeof v, "string"); this.attrs[k] = v; }
  SetDialogVariable(k, v) { this.vars[k] = v; }
  AddClass(c) { this.classes.add(c); }
  RemoveClass(c) { this.classes.delete(c); }
  SetHasClass(c, on) { on ? this.classes.add(c) : this.classes.delete(c); }
  BHasClass(c) { return this.classes.has(c); }
  BHasHoverStyle() { return this.hover; }
  SetPanelEvent(e, f) { this.events[e] = f; }
  MoveChildBefore(a, b) { this.kids.splice(this.kids.indexOf(a), 1); this.kids.splice(this.kids.indexOf(b), 0, a); }
  GetPositionWithinWindow() { return { x: 0, y: 0 }; }
  DeleteAsync() { this.valid = false; if (this.parent) this.parent.kids.splice(this.parent.kids.indexOf(this), 1); }
}

// one script context: its own $, a clock and a schedule moved by hand
function world(ctxPanel, clock = { t: 1e12 }) {
  const w = { clock, queue: [], msgs: [], created: [], events: [], id: 0 };
  const create = (type, parent, id) => { w.created.push(type); return new Panel(type, parent, id); };
  const FakeDate = { now: () => clock.t };
  const $ = {
    GetContextPanel: () => ctxPanel, CreatePanel: create, CreatePanelWithProperties: create, Msg: m => w.msgs.push(String(m)), Localize: s => s,
    DispatchEvent: (...a) => w.events.push(a), RegisterEventHandler() {},
    Schedule: (s, f) => { w.queue.push({ at: clock.t + s * 1000, s, f, id: ++w.id }); return w.id; },
    CancelScheduled: id => { const i = w.queue.findIndex(q => q.id === id); if (i < 0) throw new Error("not scheduled"); w.queue.splice(i, 1); }
  };
  w.$ = $;
  w.ctx = vm.createContext({ $, Date: FakeDate });
  w.load = code => vm.runInContext(code, w.ctx, { timeout: 5000 });
  // frames are 50 ms here: a script that schedules 0 again each frame can't stall the clock
  w.advance = sec => {
    const end = clock.t + sec * 1000;
    while (clock.t < end) {
      clock.t += 50;
      const due = w.queue.filter(q => q.at <= clock.t);
      w.queue = w.queue.filter(q => q.at > clock.t);
      for (const q of due) q.f();
    }
  };
  return w;
}

function gameHud() {
  const root = new Panel("Root", null, "Hud"), stats = new Panel("CitadelHudActivePlayerStats", root, "hudActivePlayerStats"), block = new Panel("Panel", stats, "HudStatBlock");
  new Panel("Panel", stats, "CoreStats"); new Panel("Panel", stats, "CoreStatFXLayer"); void block;
  const mods = new Panel("Panel", new Panel("Panel", root, "LowerLeft"), "ModsContainer");
  new Panel("Panel", mods, "Slots");
  const popup = new Panel("PopupSettings", new Panel("Panel", root, "PopupManager"), "Settings"), shop = new Panel("Panel", popup, "citadel_settings_shop");
  new Panel("PopupSettingsSettingsRow", shop, "Stock");
  return { root, ctx: new Panel("Panel", root, "Ctx"), badge: () => root.FindChildTraverse("CoreStats").style.visibility, bars: () => !!root.FindChildTraverse("BarGraphContainer") };
}

// ---- tests

const tests = [];
const test = (name, fn) => tests.push([name, fn]);

test("apply: only the two scripts change, both compile, no webpage left", () => {
  const b = box();
  b.ok();
  for (const [k, name] of [["hudpp", STORE], ["hide", HIDE]]) {
    const was = entriesOf(ORIG[k]), now = entriesOf(fs.readFileSync(b[k]));
    assert.deepStrictEqual([...now.keys()].sort(), [...was.keys()].sort());
    const changed = [...was.keys()].filter(p => !was.get(p).data.equals(now.get(p).data));
    assert.deepStrictEqual(changed, [name]);
    const a = was.get(name).data, z = now.get(name).data, d = A.dataBlock(z, name), d0 = A.dataBlock(a, name);
    assert.ok(a.subarray(4, d0.sizeAt).equals(z.subarray(4, d.sizeAt)) && a.subarray(d0.sizeAt + 4, d0.start).equals(z.subarray(d.sizeAt + 4, d.start)), "header or RED2 changed");
    assert.strictEqual(z.readUInt32LE(0), z.length);
    const code = A.readScript(z, name);
    new vm.Script(code);
    assert.doesNotMatch(code, /CitadelHTMLPanel|SetURL|https?:/);
    assert.ok(fs.readFileSync(path.join(b.backup, `${k === "hide" ? "hideInvestments" : k}-${HASH[k]}.vpk`)).equals(ORIG[k]));
  }
  assert.deepStrictEqual(fs.readdirSync(b.addons).sort(), [SRC.hudpp, SRC.hide], "temp files left");
});

test("the settings.json next to this file is valid", () => {
  const b = box(fs.readFileSync(path.join(__dirname, "settings.json"), "utf8"));
  b.ok(["--dry-run"]);
});

test("HudppStore: load gives the file's values, save errors, hold harmless", () => {
  const b = box();
  const t0 = Date.now(); b.ok(); const t1 = Date.now();
  const pak = fs.readFileSync(b.hudpp), w = world(new Panel("Panel", null, "x"));
  w.load(js(pak, P + "hudpp_settings.vjs_c") + "\n" + js(pak, STORE));
  assert.strictEqual(w.load("HudppStore.enabled()"), false);
  w.load("var got = []; HudppStore.hold(true); HudppStore.hold(false); HudppStore.load(null, function (e, s) { got.push([e, HudppSettings.normalize(s)]); s.mmSize = 1; }); HudppStore.load(null, function (e, s) { got.push([e, HudppSettings.normalize(s)]); });");
  w.advance(0.4);
  assert.strictEqual(w.load("got.length"), 0, "load must wait");
  w.advance(0.2);
  for (const [err, s] of plain(w.load("got"))) {
    assert.strictEqual(err, null);
    assert.ok(s.t >= t0 && s.t <= t1);
    assert.deepStrictEqual(s, { v: 1, t: s.t, ...GOOD.hudpp });
  }
  assert.strictEqual(w.load("got.length"), 2);
  assert.strictEqual(w.load("var e1; HudppStore.save(null, {}, function (e) { e1 = e; }); HudppStore.save(null, {}); e1"), "local file");
  assert.strictEqual(w.queue.length, 0);
  assert.deepStrictEqual(w.created, []);
});

// HUD script, then the menu, with the pak's own code
function hudWorld(pak) {
  const root = new Panel("Root", null, "Hud"), map = new Panel("Panel", root, "hud_minimap"), menu = new Panel("Panel", root, "Menu");
  root.AddClass("HudppHud"); root.AddClass("ShowEscapeMenu");
  const clock = { t: Date.now() + 60000 }, src = f => js(pak, P + f + ".vjs_c") + "\n";
  const common = src("hudpp_settings") + src("hudpp_store") + src("hudpp_crosshair");
  const loadHud = () => { const w = world(root, clock); w.load(common + src("hudpp_hud")); return w; };
  const loadMenu = () => { const w = world(menu, clock); w.load(common + src("hudpp_menu")); return w; };
  return { root, map, menu, loadHud, loadMenu, session: () => JSON.parse(root.attrs.HudppSettings) };
}

test("hudpp_hud: values reach the HUD without a page; a newer in-game change survives a reload", () => {
  const b = box(); b.ok();
  const h = hudWorld(fs.readFileSync(b.hudpp)), w = h.loadHud();
  w.advance(1);
  assert.strictEqual(h.session().mmSize, 95);
  assert.strictEqual(h.session().xColor, 18);
  for (const c of ["HudppMS95", "HudppXCF18", "HudppRift", "HudppMB70"]) assert.ok(h.root.classes.has(c), c);
  assert.ok(h.map.classes.has("HudppMB70"), "minimap background");
  assert.deepStrictEqual(w.created, []);
  const s = h.session(); s.mmSize = 140; s.t += 5000; h.root.attrs.HudppSettings = JSON.stringify(s);
  h.loadHud().advance(1);
  assert.strictEqual(h.session().mmSize, 140);
});

test("hudpp_menu: edits work, survive close and reopen, never retry", () => {
  const b = box(); b.ok();
  const h = hudWorld(fs.readFileSync(b.hudpp));
  h.loadHud().advance(1);
  const m = h.loadMenu(), status = () => h.root.FindChildrenWithClassTraverse("HudppStatus")[0].text;
  const click = title => { const l = h.root.all().find(p => p.text === title); let p = l; while (!p.events.onactivate) p = p.parent; p.events.onactivate(); };
  m.load("HudppMenuToggle()");
  m.advance(1);
  assert.strictEqual(status(), "Kept until the game closes");
  assert.strictEqual(h.session().names, false);
  click("Player Names");
  m.advance(5);
  assert.strictEqual(h.session().names, true);
  assert.ok(h.root.classes.has("HudppNames"));
  assert.strictEqual(status(), "Kept until the game closes");
  assert.deepStrictEqual(m.queue.map(q => q.s), [0.1], "only the menu's own escape-menu watch may be scheduled");
  m.load("HudppMenuToggle()");
  m.advance(60);
  assert.strictEqual(m.queue.length, 0, "something still scheduled after closing");
  h.loadHud().advance(1);
  assert.strictEqual(h.session().names, true, "lost on HUD reload");
  m.load("HudppMenuToggle()");
  m.advance(1);
  assert.strictEqual(h.session().names, true, "lost on reopen");
  assert.ok(!m.created.includes("CitadelHTMLPanel"));
  assert.deepStrictEqual(m.msgs, []);
});

test("hudpp_menu: an edit made before the HUD has loaded is kept on top of the file's values", () => {
  const b = box(); b.ok();
  const h = hudWorld(fs.readFileSync(b.hudpp)), m = h.loadMenu();
  m.load("HudppMenuToggle()");
  let p = h.root.all().find(x => x.text === "Player Names"); while (!p.events.onactivate) p = p.parent; p.events.onactivate();
  assert.strictEqual(h.session().t, 0);
  h.loadHud().advance(1);
  m.advance(3);
  assert.strictEqual(h.session().names, true);
  assert.strictEqual(h.session().mmSize, 95);
  m.load("HudppMenuToggle()"); m.advance(60);
  assert.strictEqual(m.queue.length, 0);
});

test("hudpp_menu: closed with an early edit, then opened after the load: one failed save, no loop", () => {
  const b = box(); b.ok();
  const h = hudWorld(fs.readFileSync(b.hudpp)), m = h.loadMenu();
  m.load("HudppMenuToggle()");
  let p = h.root.all().find(x => x.text === "Player Names"); while (!p.events.onactivate) p = p.parent; p.events.onactivate();
  m.advance(0.4);
  m.load("HudppMenuToggle()");
  h.loadHud().advance(1);
  m.load("var saves = 0, real = HudppStore.save; HudppStore.save = function (a, s, cb) { saves++; real(a, s, cb); }; HudppMenuToggle()");
  m.advance(5);
  assert.strictEqual(h.session().names, true);
  assert.strictEqual(h.session().mmSize, 95);
  assert.strictEqual(m.load("saves"), 1);
  assert.strictEqual(h.root.FindChildrenWithClassTraverse("HudppStatus")[0].text, "Kept until the game closes");
  m.load("HudppMenuToggle()"); m.advance(60);
  assert.strictEqual(m.queue.length, 0);
  assert.ok(m.load("saves") <= 1, "saves " + m.load("saves"));
});

test("hide_investments: starts in the file's mode (0, 1, 2)", () => {
  for (const mode of [0, 1, 2]) {
    const b = box(clone(s => { s.hideInvestments.mode = mode; })); b.ok();
    const g = gameHud(), w = world(g.ctx);
    w.load(js(fs.readFileSync(b.hide), HIDE));
    w.advance(30);
    assert.strictEqual(g.root.attrs.hinv_mode, String(mode));
    assert.strictEqual(g.badge(), mode === 2 ? null : "collapse");
    assert.strictEqual(g.bars(), mode === 1);
    assert.strictEqual(g.root.FindChildTraverse("HideInvestMode" + mode).checked, true);
    assert.ok(!w.created.includes("CitadelHTMLPanel"));
    assert.deepStrictEqual([...new Set(w.queue.map(q => q.s))].sort(), [0, 0.25], "only its frame and tick may be scheduled");
    assert.ok(w.msgs.some(m => m.includes(`mode: ${mode} (settings file)`)), w.msgs.join("|"));
    assert.ok(!w.msgs.some(m => /error|settings row:/i.test(m)), w.msgs.join("|"));
  }
});

test("hide_investments: a pick in the game wins until the game closes", () => {
  const b = box(); b.ok();   // file: 0
  const code = js(fs.readFileSync(b.hide), HIDE), g = gameHud(), clock = { t: 1e12 }, w = world(g.ctx, clock);
  w.load(code); w.advance(1);
  // a click on a radio button checks it and clears the rest of its group
  for (const k of [0, 1, 2]) g.root.FindChildTraverse("HideInvestMode" + k).checked = k === 2;
  g.root.FindChildTraverse("HideInvestMode2").events.onactivate();
  w.advance(1);
  assert.strictEqual(g.root.attrs.hinv_mode, "2");
  assert.strictEqual(w.$.HideInvestState.mode, 2);
  assert.strictEqual(g.root.attrs.hinv_final, "1");
  assert.strictEqual(g.badge(), null);
  // the HUD is rebuilt: same root, script loaded again; first with the same $, then with a new one
  for (const w2 of [w, world(g.ctx, clock)]) {
    w2.queue.length = 0; clock.t += 10000;
    w2.load(code); w2.advance(1);
    assert.strictEqual(g.root.attrs.hinv_mode, "2");
    assert.strictEqual(g.badge(), null);
    assert.ok(w2.msgs.some(m => m.includes("mode: 2 (kept from earlier")));
  }
});

test("hide_investments: a changed script is refused, not guessed at", () => {
  const code = js(ORIG.hide, HIDE);
  const variants = [code.replace("tries < 5", "tries < 6"), code + "\n    var hidden = [];\n", code.replace("syncRow();\n", "syncRow(); loadPage();\n"), code.replace("try { startBridge(); }", "try { startBridge(1); }")];
  for (const v of variants) { assert.notStrictEqual(v, code); assert.throws(() => A.patchHide(v, 0), /has changed/); }
});

test("bad settings: refused, nothing written", () => {
  const b = box();
  const raw = JSON.stringify(GOOD);
  const cases = [
    ["{ bad", /not valid JSON/], ['{"hudpp":{},}', /not valid JSON/], ["[]", /must hold/],
    [clone(s => { s.hudpp.nope = 1; }), /unknown key "nope"/], [clone(s => { s.extra = {}; }), /unknown section/], [clone(s => { s.hudpp.t = 5; }), /unknown key "t"/],
    [clone(s => { s.hudpp.toString = 5; }), /unknown key "toString"/],
    [clone(s => { s.hudpp.mmSize = 145; }), /mmSize is 145/], [clone(s => { s.hudpp.mmY = -50; }), /mmY is -50/], [clone(s => { s.hudpp.mmSize = 97; }), /steps of 5/], [clone(s => { s.hudpp.xDur = 0.105; }), /steps of 0.01/],
    [clone(s => { s.hudpp.mmSize = "95"; }), /must be a number/], [clone(s => { s.hudpp.names = 1; }), /true or false/], [clone(s => { s.hudpp.xGlow = null; }), /true or false/],
    [clone(s => { s.hideInvestments.mode = 3; }), /0, 1 or 2/], [clone(s => { s.hideInvestments.mode = "0"; }), /0, 1 or 2/], [clone(s => { delete s.hideInvestments.mode; }), /0, 1 or 2/],
    [clone(s => { s.hideInvestments.x = 1; }), /unknown key "x"/], [clone(s => { delete s.hudpp; }), /"hudpp" is missing/],
    [raw.replace('"mmX":0', '"mmX":0,"mmX":10'), /"mmX" is there twice/]
  ];
  for (const [s, re] of cases) { b.set(s); b.refused(re); }
  fs.rmSync(b.settings); b.refused(/Can't read/);
  b.originals();
  assert.ok(!fs.existsSync(b.backup), "backup made for a refused run");
});

test("good settings: BOM, rounding noise, a missing key uses the default and says so", () => {
  const b = box("\uFEFF" + JSON.stringify(clone(s => { s.hudpp.xDur = 0.1 + 0.2; delete s.hudpp.mmBg; })));
  assert.match(b.ok(), /default used: mmBg 50/);
  const code = js(fs.readFileSync(b.hudpp), STORE);
  assert.ok(/xDur\\":0\.3[,}]/.test(code) && /mmBg\\":50[,}]/.test(code), code);
});

test("apply twice with other values, then restore: the originals, byte for byte", () => {
  const b = box(); b.ok();
  b.set(clone(s => { s.hudpp.mmSize = 140; s.hideInvestments.mode = 1; }));
  b.ok();
  const code = js(fs.readFileSync(b.hudpp), STORE);
  assert.ok(code.includes('\\"mmSize\\":140') && !code.includes('\\"mmSize\\":95'));
  assert.strictEqual(code.split("gamer11-local-settings").length, 2, "patched on top of a patch");
  assert.strictEqual(fs.readdirSync(b.backup).length, 3, "a patched pak was kept as an original");
  b.set("broken json does not matter for restore");
  b.ok(["--restore"]);
  b.originals();
  assert.match(b.ok(["--restore"]), /Nothing to restore/);
});

test("renumbered paks: re-apply and restore follow the content", () => {
  const b = box(); b.ok();
  const hud = path.join(b.addons, "pak07_dir.vpk"), hide = path.join(b.addons, "pak03_dir.vpk");
  fs.renameSync(b.hudpp, hud); fs.renameSync(b.hide, hide);
  b.ok(); b.ok(["--restore"]);
  assert.deepStrictEqual(b.state(), [`pak03_dir.vpk ${HASH.hide}`, `pak07_dir.vpk ${HASH.hudpp}`]);
});

test("same mod in two paks: refused; a disabled copy is ignored", () => {
  const b = box();
  fs.writeFileSync(path.join(b.addons, "pak09_dir.vpk"), ORIG.hide);
  b.refused(/more than one pak: pak09_dir.vpk, pak23_dir.vpk/);
  fs.renameSync(path.join(b.addons, "pak09_dir.vpk"), path.join(b.addons, "pak09_dir.disabled"));
  b.ok();
});

// an updated mod: the original with one more file in it
const newer = pak => A.buildPak([...A.parsePak(pak), { ext: "txt", dir: "new", name: "file", path: "new/file.txt", data: Buffer.from("v2") }]);

test("a newer unpatched pak: becomes the new original; restore gives that one back", () => {
  const b = box(); b.ok();
  const v2 = newer(ORIG.hudpp);
  fs.writeFileSync(b.hudpp, v2);
  assert.match(b.ok(["--restore"]), /pak03_dir.vpk is not patched; left alone/);
  assert.ok(fs.readFileSync(b.hudpp).equals(v2), "restore overwrote a newer pak");
  assert.ok(fs.readFileSync(b.hide).equals(ORIG.hide));
  b.ok();
  assert.ok(entriesOf(fs.readFileSync(b.hudpp)).has("new/file.txt"));
  b.ok(["--restore"]);
  assert.ok(fs.readFileSync(b.hudpp).equals(v2));
});

test("patched pak without a usable backup: refused, for apply and restore", () => {
  const b = box(); b.ok();
  const file = path.join(b.backup, `hudpp-${HASH.hudpp}.vpk`);
  fs.writeFileSync(file, newer(ORIG.hudpp));
  b.refused(/is damaged/); b.refused(/is damaged/, ["--restore"]);
  fs.rmSync(file);
  b.refused(/original is not in the backup/); b.refused(/original is not in the backup/, ["--restore"]);
  fs.writeFileSync(file, ORIG.hudpp);
  fs.writeFileSync(b.hudpp, newer(fs.readFileSync(b.hudpp)));   // changed by another tool after Apply
  b.refused(/changed after Apply/);
  fs.rmSync(b.backup, { recursive: true });
  b.refused(/original is not in the backup/);
});

test("one mod missing: the other is patched; both missing: refused", () => {
  const b = box();
  fs.rmSync(b.hide);
  assert.match(b.ok(), /Hide Investments not found; skipped/);
  assert.match(js(fs.readFileSync(b.hudpp), STORE), A.MARKER);
  fs.rmSync(b.hudpp);
  fs.writeFileSync(path.join(b.addons, "pak01_dir.vpk"), "junk");
  b.refused(/Neither mod/);
});

test("dry run: writes nothing, not even the backup folder", () => {
  const b = box();
  assert.match(b.ok(["--dry-run"]), /nothing written/);
  b.originals();
  assert.ok(!fs.existsSync(b.backup));
  b.ok();
  const before = b.state();
  b.ok(["--dry-run", "--restore"]);
  assert.deepStrictEqual(b.state(), before);
});

test("Deadlock running: refused, also when it starts halfway", () => {
  const b = box();
  b.refused(/Deadlock is running/, [], { isRunning: () => true });
  let calls = 0;
  b.refused(/Deadlock is running/, [], { isRunning: () => ++calls > 1 });
  b.originals();
  b.ok(["--ignore-running"], { isRunning: () => true });
  b.refused(/Deadlock is running/, ["--restore"], { isRunning: () => true });
  assert.strictEqual(A.isRunning(path.basename(process.execPath)), true);
  assert.strictEqual(A.isRunning("no-such-program-x.exe"), false);
});

test("--ignore-running: refused for the real folder, however it is written", () => {
  // only the option check runs here; nothing in this file ever applies to the real folder
  const D = A.DEFAULT_ADDONS;
  for (const p of [null, D, D.toUpperCase(), D + "\\", D.replace(/\\/g, "/"), D + "\\..\\addons"])
    assert.throws(() => A.parseArgs(["--ignore-running", ...(p ? ["--addons", p] : [])]), /only for test copies/, String(p));
  assert.strictEqual(A.parseArgs(["--ignore-running", "--addons", WORK]).ignoreRunning, true);
  const dir = path.join(WORK, "linked"), link = path.join(WORK, "link");
  fs.mkdirSync(dir); fs.symlinkSync(dir, link, "junction");
  assert.ok(A.sameFolder(dir, link)); assert.ok(!A.sameFolder(dir, WORK));
  assert.throws(() => A.parseArgs(["--nope"]), /Unknown option/);
});

test("second swap fails: the first pak is rolled back (fresh and re-applied)", () => {
  const b = box();
  const failOn = nth => { let i = 0; return { isRunning: () => false, rename: (a, z) => { if (++i === nth) throw new Error("test failure"); fs.renameSync(a, z); } }; };
  b.refused(/test failure\n.*as they were before/, [], failOn(2));
  b.originals();
  b.ok();
  b.set(clone(s => { s.hudpp.mmSize = 140; }));
  b.refused(/as they were before/, [], failOn(2));
  b.refused(/as they were before/, ["--restore"], failOn(2));
  // the rollback itself fails: say so and keep the previous file
  let i = 0;
  const before = A.sha(fs.readFileSync(b.hudpp)), r = b.run([], { isRunning: () => false, rename: (a, z) => { if (++i > 1) throw new Error("test failure"); fs.renameSync(a, z); } });
  assert.strictEqual(r.code, 1); assert.match(r.out, /COULD NOT PUT BACK: pak03/);
  assert.strictEqual(A.sha(fs.readFileSync(path.join(b.addons, "local-settings-old-pak03_dir.vpk.tmp"))), before);
  b.ok();   // the next run works from what is there, and clears the leftover
  assert.strictEqual(b.state().length, 2);
});

test("a pak changed by another program mid-run: refused", () => {
  const b = box(), v2 = newer(ORIG.hide);
  let calls = 0;
  const r = b.run([], { isRunning: () => { if (++calls === 2) fs.writeFileSync(b.hide, v2); return false; } });
  assert.strictEqual(r.code, 1); assert.match(r.out, /changed by another program/);
  assert.ok(fs.readFileSync(b.hudpp).equals(ORIG.hudpp) && fs.readFileSync(b.hide).equals(v2));
  assert.strictEqual(b.state().length, 2);
});

const cli = (exe, args, opts) => new Promise(res => { const p = spawn(exe, args, { windowsHide: true, ...opts }); let out = ""; p.stdout.on("data", d => out += d); p.stderr.on("data", d => out += d); p.on("close", code => res({ code, out })); if (p.stdin) p.stdin.end("\n"); });

test("command line and Apply.bat: exit codes, spaces in paths, really locked file", async () => {
  const bat = fs.readFileSync(path.join(__dirname, "Apply.bat"), "latin1");
  assert.ok(!/[^\r]\n/.test(bat), "Apply.bat needs CRLF");
  const runBat = b => cli("cmd.exe", ["/d", "/s", "/c", `""${path.join(__dirname, "Apply.bat")}" ${b.args("--ignore-running").map(a => `"${a}"`).join(" ")}"`], { windowsVerbatimArguments: true });
  const good = box(), bad = box("{"), locked = box(), spaced = box();
  const dir = path.join(WORK, "with space"); fs.mkdirSync(dir);
  spaced.settings = path.join(dir, "my settings.json"); spaced.set(GOOD);
  // another program holding the second pak open for reading, as a player or scanner would
  const holder = spawn("powershell.exe", ["-NoProfile", "-Command", `$f=[IO.File]::Open('${locked.hide}','Open','Read','Read');'held';[Console]::In.ReadLine()|Out-Null;$f.Close()`], { windowsHide: true });
  await new Promise(r => holder.stdout.once("data", r));
  const [g, x, l, s] = await Promise.all([runBat(good), runBat(bad), cli(process.execPath, [path.join(__dirname, "apply.js"), ...locked.args("--ignore-running")]), runBat(spaced)]);
  holder.stdin.end("\n");
  assert.strictEqual(g.code, 0, g.out); assert.match(g.out, /Done\. Start Deadlock/); assert.match(js(fs.readFileSync(good.hudpp), STORE), A.MARKER);
  assert.strictEqual(x.code, 1, x.out); assert.match(x.out, /not valid JSON/); bad.originals();
  assert.strictEqual(l.code, 1, l.out); assert.match(l.out, /as they were before/); locked.originals();
  assert.strictEqual(s.code, 0, s.out);
});

(async () => {
  const start = Date.now();
  let bad = 0;
  try {
    for (const [name, fn] of tests) {
      try { await fn(); console.log("ok    " + name); } catch (e) { bad++; console.log("FAIL  " + name + "\n" + e.stack); }
    }
    for (const k in SRC) if (A.sha(fs.readFileSync(path.join(srcArg, SRC[k]))) !== HASH[k]) { bad++; console.log("FAIL  source pak changed: " + SRC[k]); }
  } finally { fs.rmSync(WORK, { recursive: true, force: true, maxRetries: 5, retryDelay: 100 }); }
  console.log(`${tests.length - bad} of ${tests.length} passed in ${((Date.now() - start) / 1000).toFixed(1)} s`);
  process.exitCode = bad ? 1 : 0;
})();
