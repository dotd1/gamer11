/* ---------------- small shared helpers ---------------- */

const debug = !!Store.get(KEYS.debug, false);
const log = (...a) => { if (debug) window.console.log('[yte]', ...a); };
const clamp = (x, a, b) => Math.min(b, Math.max(a, x));
const round2 = (x) => Math.round(x * 100) / 100;
const now = () => Date.now();

function fmtTime(sec) {
    sec = Math.max(0, Math.floor(sec));
    const h = Math.floor(sec / 3600), m = Math.floor((sec % 3600) / 60), s = sec % 60;
    const p = (n) => String(n).padStart(2, '0');
    return (h ? h + ':' : '') + p(m) + ':' + p(s);
}

function el(tag, cls, text) {
    const e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text != null) e.textContent = text;
    return e;
}

const SVG_NS = 'http://www.w3.org/2000/svg';
function svgIcon(viewBox, size, paths, attrs) {
    const svg = document.createElementNS(SVG_NS, 'svg');
    svg.setAttribute('viewBox', viewBox);
    svg.setAttribute('width', String(size));
    svg.setAttribute('height', String(size));
    svg.setAttribute('aria-hidden', 'true');
    if (attrs) for (const k in attrs) svg.setAttribute(k, attrs[k]);
    for (const p of paths) {
        const path = document.createElementNS(SVG_NS, 'path');
        for (const k in p) path.setAttribute(k, p[k]);
        svg.appendChild(path);
    }
    return svg;
}

function whenRoot(fn) {
    if (document.documentElement) { fn(); return; }
    const mo = new MutationObserver(() => {
        if (document.documentElement) { mo.disconnect(); fn(); }
    });
    mo.observe(document, { childList: true });
}

// one <style> per id; '' removes it. Used for every stylesheet so options can be turned off live.
const styleEls = new Map();
function setStyle(id, css) {
    let s = styleEls.get(id) || document.getElementById(id);
    if (!css) {
        if (s) s.remove();
        styleEls.delete(id);
        return;
    }
    if (!s) {
        s = document.createElement('style');
        s.id = id;
        styleEls.set(id, s);
    }
    if (s.textContent !== css) s.textContent = css;
    if (!s.isConnected) whenRoot(() => (document.head || document.documentElement).appendChild(s));
}
const addStyle = (css, id) => { if (!styleEls.has(id) && !document.getElementById(id)) setStyle(id, css); };

// Constructed stylesheet in document.adoptedStyleSheets: parsed once, no DOM node, and it cascades
// after every <style>/<link> of the page, so theme rules win ties the way Stylus styles do.
// Updating = replaceSync on the same sheet. Falls back to a <style> element.
const sheets = new Map();
let sheetKeeper = false;
function setSheet(id, css) {
    let sh = sheets.get(id);
    if (sh === null) { setStyle(id, css); return; }   // adopted sheets unavailable: <style> fallback
    try {
        if (!sh) {
            if (!css) return;
            sh = new window.CSSStyleSheet();
            sheets.set(id, sh);
        }
        sh.replaceSync(css || '');
        const list = document.adoptedStyleSheets;
        if (css && !list.includes(sh)) document.adoptedStyleSheets = [...list, sh];
        if (!sheetKeeper) {
            // a page script that reassigns adoptedStyleSheets would drop ours: put them back
            sheetKeeper = true;
            const keep = () => {
                try {
                    const cur = document.adoptedStyleSheets;
                    const missing = [...sheets.values()].filter((s) => s && s.cssRules.length && !cur.includes(s));
                    if (missing.length) document.adoptedStyleSheets = [...cur, ...missing];
                } catch (e) {}
            };
            document.addEventListener('yt-navigate-finish', keep, true);
            window.addEventListener('load', keep, { once: true });
        }
    } catch (e) {
        sheets.set(id, null);
        setStyle(id, css);
    }
}

function onReady(fn) {
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', fn, { once: true });
    else fn();
}

// run a stringified function in the page world (CSP-safe through GM_addElement); the element is
// removed right after it ran so the (large) source text can be garbage-collected
function injectPage(fn, args, name) {
    whenRoot(() => {
        const textContent = `(${fn})(${args.map((a) => JSON.stringify(a)).join(', ')});\n//# sourceURL=debug://yte/${name}.js\n`;
        try {
            const s = GM_addElement(document.head || document.documentElement, 'script', { textContent });
            if (s && s.remove) s.remove();
        } catch (e) {
            log('inject failed', name, e);
        }
    });
}
