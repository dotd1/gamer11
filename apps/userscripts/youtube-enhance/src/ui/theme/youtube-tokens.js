/* ---------- YouTube's v2 color tokens ----------
 * Since color-version v2, most of YouTube is painted from hashed token variables
 * (e.g. ytd-app { background: var(--t3e41d7b17b187f69) }, defined as #0f0f0f on [dark]),
 * not from --yt-spec-* / --yt-sys-color-*. That is why the background did not follow the palette.
 * The names are build hashes and can change with any YouTube release, so they are read from
 * YouTube's own stylesheets ([dark], [light], :root rules), cached, and re-read only when a new
 * stylesheet URL shows up. Each token is then mapped by its value (mapTokenValue).
 */
const YtTokens = {
    data: null,     // { hrefs: [...], dark: {name: value}, light: {name: value} }
    load() {
        const d = Store.get(KEYS.ytTokens, null);
        YtTokens.data = (d && d.dark && d.light && Array.isArray(d.hrefs)) ? d : null;
    },
    // read tokens from stylesheets not scanned yet; returns true when something new was found
    scan() {
        const known = new Set(YtTokens.data ? YtTokens.data.hrefs : []);
        const fresh = [];
        for (const sheet of document.styleSheets) {
            const href = sheet.href || '';
            if (href && /^https:\/\/www\.youtube\.com\//.test(href) && !known.has(href)) fresh.push(sheet);
        }
        if (!fresh.length) return false;
        // a new YouTube release replaced every stylesheet: start over instead of piling up old hashes
        const current = new Set([...document.styleSheets].map((s) => s.href).filter(Boolean));
        const keep = YtTokens.data && YtTokens.data.hrefs.some((h) => current.has(h));
        const dark = keep ? Object.assign({}, YtTokens.data.dark) : {};
        const light = keep ? Object.assign({}, YtTokens.data.light) : {};
        const hrefs = keep ? YtTokens.data.hrefs.filter((h) => current.has(h)) : [];
        let found = 0;
        for (const sheet of fresh) {
            hrefs.push(sheet.href);
            let rules;
            try { rules = sheet.cssRules; } catch (e) { continue; }
            if (!rules) continue;
            for (let i = 0; i < rules.length; i++) {
                const sel = rules[i].selectorText;
                if (sel !== '[dark]' && sel !== '[light]' && sel !== ':root') continue;
                const target = sel === '[dark]' ? dark : light;
                const st = rules[i].style;
                for (let j = 0; j < st.length; j++) {
                    const p = st[j];
                    if (!/^--t[0-9a-f]{16}$/.test(p)) continue;
                    const v = st.getPropertyValue(p).trim();
                    if (!v || v === 'initial') continue;
                    if (sel === ':root' && Object.prototype.hasOwnProperty.call(light, p)) continue;   // [light] wins over :root
                    target[p] = v;
                    found++;
                }
            }
        }
        YtTokens.data = { hrefs, dark, light };
        Store.set(KEYS.ytTokens, YtTokens.data);
        return found > 0;
    },
    start() {
        const run = () => {
            if (!Scheme.get('themeOn')) return;
            try { if (YtTokens.scan()) Scheme.apply(); } catch (e) { log('token scan failed', e); }
        };
        onReady(() => (typeof window.requestIdleCallback === 'function' ? window.requestIdleCallback(run, { timeout: 2000 }) : window.setTimeout(run, 500)));
        window.addEventListener('load', run, { once: true });
        document.addEventListener('yt-navigate-finish', run, true);   // lazily loaded stylesheet modules
    }
};

function parseColor(v) {
    let m = /^#([0-9a-f]{3,8})$/i.exec(v);
    if (m) {
        let h = m[1];
        if (h.length === 3 || h.length === 4) h = h.split('').map((c) => c + c).join('');
        if (h.length !== 6 && h.length !== 8) return null;
        return { r: parseInt(h.slice(0, 2), 16), g: parseInt(h.slice(2, 4), 16), b: parseInt(h.slice(4, 6), 16), a: h.length === 8 ? parseInt(h.slice(6, 8), 16) / 255 : 1 };
    }
    m = /^rgba?\(\s*([\d.]+)[\s,]+([\d.]+)[\s,]+([\d.]+)(?:[\s,/]+([\d.]+%?))?\s*\)$/i.exec(v);
    if (m) {
        let a = m[4] === undefined ? 1 : parseFloat(m[4]);
        if (m[4] && m[4].endsWith('%')) a /= 100;
        return { r: +m[1], g: +m[2], b: +m[3], a };
    }
    if (v === 'white') return { r: 255, g: 255, b: 255, a: 1 };
    if (v === 'black') return { r: 0, g: 0, b: 0, a: 1 };
    return null;
}

// YouTube token value -> expression on the palette, or null (= leave YouTube's value alone)
function mapTokenValue(v, light) {
    const c = parseColor(v);
    if (!c) return null;
    const { r, g, b, a } = c;
    const pct = (x) => `${Math.round(x * 1000) / 10}%`;
    const alpha = (expr) => (a < 1 ? `color-mix(in srgb,${expr} ${pct(a)},transparent)` : expr);
    const max = Math.max(r, g, b), min = Math.min(r, g, b);
    const lum = (max + min) / 510;
    const sat = max === min ? 0 : ((max - min) / 255) / (1 - Math.abs(2 * lum - 1));
    if (max - min <= 8 || sat < 0.2) {   // gray, or nearly gray (YouTube's blue-tinted surfaces)
        // neutral gray: blend along background -> menus -> raised -> text by its lightness
        const l = (r + g + b) / 3;
        if (a < 1) return alpha(`var(${(light ? l < 128 : l >= 128) ? '--yte-fg' : '--yte-bg'})`);
        const stops = light
            ? [[15, '--yte-fg'], [229, '--yte-s2'], [242, '--yte-s1'], [255, '--yte-bg']]
            : [[15, '--yte-bg'], [33, '--yte-s1'], [63, '--yte-s2'], [241, '--yte-fg']];
        if (l <= stops[0][0]) return `var(${stops[0][1]})`;
        for (let i = 1; i < stops.length; i++) {
            const [l1, v1] = stops[i], [l0, v0] = stops[i - 1];
            if (l <= l1) {
                const p = (l - l0) / (l1 - l0);
                if (p < 0.02) return `var(${v0})`;
                if (p > 0.98) return `var(${v1})`;
                return `color-mix(in srgb,var(${v1}) ${pct(p)},var(${v0}))`;
            }
        }
        return `var(${stops[stops.length - 1][1]})`;
    }
    // chromatic: only YouTube's functional colors (blue links, red brand/errors, green, yellow)
    const rn = r / 255, gn = g / 255, bn = b / 255;
    const mx = max / 255, mn = min / 255, d = mx - mn;
    const L = (mx + mn) / 2;
    const S = d / (1 - Math.abs(2 * L - 1));
    let h = mx === rn ? ((gn - bn) / d) % 6 : mx === gn ? (bn - rn) / d + 2 : (rn - gn) / d + 4;
    h = (h * 60 + 360) % 360;
    if (S < 0.35) return null;
    const base = (h >= 190 && h <= 235) ? '--yte-ln' : (h <= 15 || h >= 340) ? '--yte-ac'
        : (h >= 90 && h <= 160) ? '--yte-gr' : (h >= 38 && h <= 60) ? '--yte-ye' : null;
    if (!base) return null;   // purple / pink / teal badge colors stay YouTube's
    const bgLike = light ? L > 0.85 : L < 0.3;       // tinted backgrounds (e.g. button hover fills)
    const inkLike = light ? L < 0.25 : L > 0.8;      // pale / deep text variants
    const expr = bgLike ? `color-mix(in srgb,var(${base}) 30%,var(--yte-bg))`
        : inkLike ? `color-mix(in srgb,var(${base}) 55%,var(--yte-fg))`
        : `var(${base})`;
    return alpha(expr);
}
