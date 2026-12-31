const document = window.document;
if (!document) return;
const HOST = window.location.hostname;
if (!/(^|\.)youtube(-nocookie)?\.com$/i.test(HOST)) return;

let IS_TOP = true;
try { IS_TOP = window.top === window.self; } catch (e) { IS_TOP = false; }
const SITE_UI = IS_TOP && HOST === 'www.youtube.com';   // layout / toolbox / theme: desktop site, top frame only
const PATCH_ONLY = HOST === 'music.youtube.com' || /^\/live_chat/.test(window.location.pathname);   // page patches only

const SHIFT = 1, CTRL = 2, ALT = 4;
const RATE_MIN = 0.1, RATE_MAX = 16;
const PP_KEEP = 300;
