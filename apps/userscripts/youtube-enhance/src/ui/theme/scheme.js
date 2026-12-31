const Scheme = {
    v: {},          // only overridden values
    timer: 0,

    sanitize(src) {
        const out = {};
        if (!src || typeof src !== 'object' || Array.isArray(src)) return out;
        for (const def of STYLE_DEFS) {
            const val = src[def.k];
            if (val === undefined) continue;
            if (def.t === 'color') {
                if (typeof val === 'string' && /^#[0-9a-f]{6}$/i.test(val.trim())) out[def.k] = val.trim().toLowerCase();
            } else if (def.t === 'bool') {
                if (typeof val === 'boolean') out[def.k] = val;
            } else if (def.t === 'sel') {
                if (def.opts.indexOf(val) >= 0) out[def.k] = val;
            } else if (typeof val === 'number' || (typeof val === 'string' && val.trim() !== '' && isFinite(+val))) {
                out[def.k] = clamp(Math.round(+val), def.min, def.max);
            }
        }
        for (const k in out) if (out[k] === STYLE_MAP[k].d) delete out[k];   // keep it minimal
        return out;
    },
    load() { Scheme.v = Scheme.sanitize(Store.get(KEYS.scheme, null)); },
    isSet(k) { return Object.prototype.hasOwnProperty.call(Scheme.v, k); },
    following() { return Scheme.get('themeOn') && Scheme.get('extFollowTheme'); },
    // effective value: set by hand > follows the palette > default
    get(k) {
        if (Scheme.isSet(k)) return Scheme.v[k];
        if (FOLLOW[k] && Scheme.following()) return Scheme.get(FOLLOW[k]);
        return STYLE_MAP[k].d;
    },
    save() {
        window.clearTimeout(Scheme.timer);
        Scheme.timer = 0;
        Store.set(KEYS.scheme, Scheme.v);
    },
    set(k, val) {
        const one = Scheme.sanitize({ [k]: val });
        if (Object.prototype.hasOwnProperty.call(one, k)) Scheme.v[k] = one[k];
        else delete Scheme.v[k];          // equal to default (or invalid) -> back to default
        Scheme.apply();
        window.clearTimeout(Scheme.timer);
        Scheme.timer = window.setTimeout(Scheme.save, 300);   // color pickers fire many input events
    },
    unset(k) { delete Scheme.v[k]; Scheme.apply(); Scheme.save(); },
    replace(obj) { Scheme.v = Scheme.sanitize(obj); Scheme.apply(); Scheme.save(); },
    // apply a preset: only its keys (+ the keys listed in `clear`) change
    patch(obj, clear) {
        const next = Object.assign({}, Scheme.v);
        for (const k of clear || []) delete next[k];
        Object.assign(next, obj);
        Scheme.replace(next);
    },
    exportText() {   // fixed key order (= order on the Styles tab), so the same scheme gives the same text
        const o = { yteScheme: 1 };
        for (const def of STYLE_DEFS) if (Scheme.isSet(def.k)) o[def.k] = Scheme.v[def.k];
        return JSON.stringify(o);
    },
    // returns counts, or throws with a readable message
    importText(text) {
        let obj;
        try { obj = JSON.parse(String(text || '').trim()); } catch (e) { throw new Error('Not valid JSON. Paste the text you copied with "Copy scheme".'); }
        if (!obj || typeof obj !== 'object' || Array.isArray(obj)) throw new Error('Expected a {...} object.');
        const known = Object.keys(obj).filter((k) => STYLE_MAP[k]);
        if (!known.length && !('yteScheme' in obj)) throw new Error('No style values found in the pasted text.');
        const clean = Scheme.sanitize(obj);
        Scheme.replace(clean);
        return { taken: known.length, dropped: known.filter((k) => !(k in clean) && obj[k] !== STYLE_MAP[k].d).length };
    },
    extCss() {
        const g = Scheme.get;
        const hex = g('popupBg');
        const rgb = [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16)).join(',');
        let css = `:root{--yte-tool-bg:${g('toolBg')};--yte-tool-hover:${g('toolHover')};--yte-tool-icon:${g('toolIcon')};` +
            `--yte-tool-size:${g('toolSize')}px;--yte-tool-radius:${g('toolRadius')}px;--yte-tool-gap:${g('toolGap')}px;--yte-tool-cols:${g('toolCols')};` +
            `--yte-popup-bg:rgba(${rgb},${g('popupAlpha') / 100});--yte-popup-radius:${g('popupRadius')}px;` +
            `--yte-btn-icon:${g('btnIcon')};--yte-speed-active:${g('speedActive')};` +
            `--yte-tips-color:${g('tipsColor')};--yte-tips-outline:${g('tipsOutline')};--yte-tips-size:${g('tipsSize')}px;` +
            `--yte-accent:${g('accent')};}`;
        if (g('speedText')) css += `.h5p-speed-btn{color:${g('speedText')}!important}`;
        // without the YouTube theme the tab underline is set here (with it, themeCss handles it)
        if (g('tabAccent') && !g('themeOn')) css += `html:root{--tyt-tab-bar-color-1:${g('tabAccent')};--tyt-tab-bar-color-2:${g('tabAccent')}}`;
        return css;
    },
    apply() {
        setStyle('yte-scheme-css', Scheme.extCss());
        setSheet('yte-theme', Scheme.get('themeOn') ? themeCss(Scheme.get) : '');
        setSheet('yte-unround', Scheme.get('squareCorners') ? UNROUND_CSS : '');
        setSheet('yte-grid', Scheme.get('gridOn') ? gridCss(Scheme.get) : '');
    }
};
