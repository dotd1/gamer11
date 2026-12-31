/* ---------------- settings panel (every option, grouped) ---------------- */

const Settings = {
    tab: 'options',

    // ---- Options tab (unchanged behaviour) ----
    buildOptions(pane) {
        const rowsByKey = {};
        const refreshDeps = () => {
            for (const def of OPTION_DEFS) {
                if (!def.dep) continue;
                const off = !Opt.v[def.dep];
                const row = rowsByKey[def.k];
                row.classList.toggle('h5p-off', off);
                row.querySelector('input,select').disabled = off;
            }
        };
        const build = () => {
            pane.replaceChildren();
            const tools = el('div', 'h5p-pane-tools');
            const reset = el('button', 'h5p-reset', 'Reset options');
            reset.type = 'button';
            reset.addEventListener('click', () => {
                if (!window.confirm('Reset every option to its default? (Styles are not touched.)')) return;
                Opt.reset();
                build();
            });
            tools.appendChild(reset);
            pane.appendChild(tools);
            let group = null, list = null;
            for (const def of OPTION_DEFS) {
                if (def.g !== group) {
                    group = def.g;
                    const sec = el('section', 'h5p-set-group');
                    sec.appendChild(el('h3', null, group));
                    list = el('div', 'h5p-set-list');
                    sec.appendChild(list);
                    pane.appendChild(sec);
                }
                const row = el(def.sel ? 'div' : 'label', 'h5p-set-row');
                const text = el('span', 'h5p-set-text');
                const name = el('span', null, def.l);
                if (def.r) {
                    const b = el('span', 'h5p-badge', '↻ reload');
                    b.title = 'Applied after the page reloads';
                    name.appendChild(b);
                }
                text.appendChild(name);
                if (def.s) text.appendChild(el('span', 'h5p-set-desc', def.s));
                row.appendChild(text);
                let input;
                if (def.sel) {
                    input = el('select', 'h5p-select');
                    for (const q of def.sel) {
                        const op = el('option', null, q);
                        op.value = q;
                        input.appendChild(op);
                    }
                    input.value = Opt.v[def.k];
                    input.setAttribute('aria-label', def.l);
                    input.addEventListener('change', () => {
                        Opt.set(def.k, input.value);
                        // min/max may have been corrected
                        for (const k of ['minQuality', 'maxQuality']) {
                            const s = rowsByKey[k] && rowsByKey[k].querySelector('select');
                            if (s) s.value = Opt.v[k];
                        }
                    });
                } else {
                    input = el('input', 'h5p-switch');
                    input.type = 'checkbox';
                    input.checked = !!Opt.v[def.k];
                    input.addEventListener('change', () => { Opt.set(def.k, input.checked); refreshDeps(); });
                }
                row.appendChild(input);
                rowsByKey[def.k] = row;
                list.appendChild(row);
            }
            refreshDeps();
        };
        build();
    },

    // ---- Styles tab: YouTube theme first, extension look below, copy / paste for all of it ----
    buildStyles(pane) {
        Controls.css();   // the extension preview uses the real toolbox / speed-button / tips CSS
        tipsCss();

        const refreshers = [];
        const refreshAll = () => { for (const f of refreshers) f(); };
        const msg = el('div', 'h5p-share-msg');
        msg.setAttribute('role', 'status');
        const say = (t, err) => { msg.textContent = t; msg.classList.toggle('h5p-err', !!err); };

        // one row for any style value (color / range / switch / select)
        const row = (def) => {
            const r = el('div', 'h5p-style-row');
            const id = 'yte-style-' + def.k;
            const text = el('span', 'h5p-set-text');
            const label = el('label', null, def.l);
            label.htmlFor = id;
            text.appendChild(label);
            if (def.s) text.appendChild(el('span', 'h5p-set-desc', def.s));
            r.appendChild(text);
            const ctl = el('div', 'h5p-style-ctl');
            let input, val = null;
            if (def.t === 'bool') {
                input = el('input', 'h5p-switch');
                input.type = 'checkbox';
            } else if (def.t === 'sel') {
                input = el('select', 'h5p-select');
                for (const o of def.opts) { const op = el('option', null, o); op.value = o; input.appendChild(op); }
            } else {
                input = el('input');
                input.type = def.t === 'color' ? 'color' : 'range';
                if (def.t === 'range') {
                    input.min = String(def.min);
                    input.max = String(def.max);
                    input.step = '1';
                    val = el('span', 'h5p-style-val');
                }
            }
            input.id = id;
            const reset = el('button', 'h5p-style-reset', '↺');
            reset.type = 'button';
            reset.title = 'Back to default';
            reset.setAttribute('aria-label', `Reset ${def.l}`);
            const refresh = () => {
                const cur = Scheme.get(def.k);
                if (def.t === 'bool') input.checked = !!cur;
                else if (def.t === 'color') input.value = cur || def.show;
                else input.value = String(cur);
                if (val) val.textContent = `${cur}${def.u}`;
                reset.disabled = !Scheme.isSet(def.k);
                const off = !!def.dep && !Scheme.get(def.dep);
                r.classList.toggle('h5p-off', off);
                input.disabled = off;
            };
            const evt = def.t === 'bool' || def.t === 'sel' ? 'change' : 'input';
            input.addEventListener(evt, () => {
                const v = def.t === 'bool' ? input.checked : def.t === 'range' ? +input.value : input.value;
                Scheme.set(def.k, v);
                // switches / mode / palette colors can change what other rows show
                if (def.t === 'bool' || def.t === 'sel' || !def.x) refreshAll();
                else { if (val) val.textContent = `${input.value}${def.u}`; reset.disabled = !Scheme.isSet(def.k); }
                if (def.k === 'themeOn' || def.k === 'themeMode') modeHint();
            });
            reset.addEventListener('click', () => { Scheme.unset(def.k); refreshAll(); modeHint(); });
            if (val) ctl.appendChild(val);
            ctl.appendChild(input);
            ctl.appendChild(reset);
            r.appendChild(ctl);
            refreshers.push(refresh);
            refresh();
            return r;
        };
        const groups = (defs, into) => {
            let group = null, list = null;
            for (const def of defs) {
                if (def.g !== group) {
                    group = def.g;
                    const sec = el('section', 'h5p-set-group');
                    sec.appendChild(el('h3', null, group));
                    list = el('div', 'h5p-set-list');
                    sec.appendChild(list);
                    into.appendChild(sec);
                }
                list.appendChild(row(def));
            }
        };
        const presetRow = (presets, onPick) => {
            const p = el('div', 'h5p-share-row');
            for (const name of Object.keys(presets)) {
                const b = el('button', 'h5p-reset', name);
                b.type = 'button';
                b.addEventListener('click', () => { onPick(presets[name]); refreshAll(); modeHint(); say(`"${name}" applied.`); });
                p.appendChild(b);
            }
            return p;
        };

        // ---------- 1. YouTube ----------
        const yt = el('div');
        const hint = el('div', 'h5p-mode-hint');
        const modeHint = () => {
            hint.replaceChildren();
            if (!Scheme.get('themeOn')) { hint.hidden = true; return; }
            const want = Scheme.get('themeMode');
            const isDark = document.documentElement.hasAttribute('dark');
            if ((want === 'dark') === isDark) { hint.hidden = true; return; }
            hint.hidden = false;
            hint.appendChild(el('span', null, `YouTube is in ${isDark ? 'dark' : 'light'} mode, so this ${want} palette is not showing. `));
            const b = el('button', 'h5p-reset', `Switch YouTube to ${want} (reloads)`);
            b.type = 'button';
            b.addEventListener('click', () => { Scheme.save(); Store.set(KEYS.theme, want); Theme.apply(want, true); });
            hint.appendChild(b);
        };
        yt.appendChild(hint);
        const themeHead = el('div', 'h5p-share-row');
        themeHead.appendChild(el('span', 'h5p-set-desc', 'Theme presets:'));
        yt.appendChild(themeHead);
        yt.appendChild(presetRow(THEME_PRESETS, (p) => Scheme.patch(Object.assign({ themeOn: true }, p), THEME_KEYS)));
        groups(STYLE_DEFS.filter((d) => !d.x), yt);
        modeHint();

        // ---------- 2. this script's own look (collapsed) ----------
        const ext = el('details', 'h5p-ext');
        ext.appendChild(el('summary', null, 'Extension look (player toolbox, popups, messages)'));
        const preview = el('div', 'h5p-style-preview');
        preview.setAttribute('aria-hidden', 'true');
        const tips = el('div', 'h5p-tips h5p-on', 'Brightness: 120%');
        const pop = el('div', 'h5p-popup h5p-tools');
        const grid = el('div', 'h5p-tools-grid');
        for (const name of ['settings', 'theme', 'screenshot', 'loop', 'keyboard']) {
            const b = el('div', 'h5p-tool');
            b.appendChild(ICONS[name]());
            grid.appendChild(b);
        }
        pop.appendChild(grid);
        const bar = el('div', 'h5p-preview-bar');
        const sp = el('div', 'h5p-speed-btn');
        sp.appendChild(el('span', null, '1.5×'));
        const tb = el('div', 'h5p-toolbox-btn');
        tb.appendChild(ICONS.tools());
        bar.appendChild(sp);
        bar.appendChild(tb);
        preview.appendChild(tips);
        preview.appendChild(pop);
        preview.appendChild(bar);
        ext.appendChild(preview);
        ext.appendChild(presetRow(SCHEME_PRESETS, (p) => Scheme.patch(p, STYLE_DEFS.filter((d) => d.x).map((d) => d.k))));
        groups(STYLE_DEFS.filter((d) => d.x), ext);

        // ---------- 3. sharing ----------
        const share = el('section', 'h5p-set-group h5p-share');
        share.appendChild(el('h3', null, 'Copy / paste scheme'));
        share.appendChild(el('p', 'h5p-set-desc', 'Covers everything on this tab: the YouTube palette, square corners and the extension look.'));
        const text = el('textarea', 'h5p-share-text');
        text.spellcheck = false;
        text.placeholder = 'Paste a scheme here, then press "Apply pasted scheme".\nFormat: {"yteScheme":1,"ytBg":"#2e3440","squareCorners":false}';
        text.setAttribute('aria-label', 'Scheme text');
        const actions = el('div', 'h5p-share-row');
        const copyBtn = el('button', 'h5p-reset', 'Copy scheme');
        copyBtn.type = 'button';
        const applyBtn = el('button', 'h5p-reset', 'Apply pasted scheme');
        applyBtn.type = 'button';
        copyBtn.addEventListener('click', () => {
            const s = Scheme.exportText();
            text.value = s;
            const fallback = () => {
                text.focus();
                text.select();
                let ok = false;
                try { ok = document.execCommand('copy'); } catch (e) {}
                say(ok ? 'Copied to the clipboard.' : 'Select the text above and copy it (Ctrl+C).', !ok);
            };
            try {
                window.navigator.clipboard.writeText(s).then(() => say('Copied to the clipboard.'), fallback);
            } catch (e) { fallback(); }
        });
        applyBtn.addEventListener('click', () => {
            try {
                const r = Scheme.importText(text.value);
                refreshAll();
                modeHint();
                say(r.dropped ? `Applied. ${r.dropped} value(s) were invalid and set to default.` : 'Scheme applied.', r.dropped > 0);
            } catch (e) {
                say(e.message, true);
            }
        });
        actions.appendChild(copyBtn);
        actions.appendChild(applyBtn);
        share.appendChild(text);
        share.appendChild(actions);
        share.appendChild(msg);

        const tools = el('div', 'h5p-pane-tools');
        const resetAll = el('button', 'h5p-reset', 'Reset styles');
        resetAll.type = 'button';
        resetAll.addEventListener('click', () => {
            if (!window.confirm('Reset every style value to its default (Gruvbox dark, square corners)?')) return;
            Scheme.replace({});
            refreshAll();
            modeHint();
            say('Styles reset.');
        });
        tools.appendChild(resetAll);

        pane.replaceChildren(tools, yt, ext, share);
    },

    open(tab) {
        if (tab) Settings.tab = tab;
        const startSig = Opt.reloadSignature(Opt.v);
        const body = el('div');
        const bar = el('div', 'h5p-tabbar');
        bar.setAttribute('role', 'tablist');
        const panes = {};
        const buttons = {};
        const show = (name) => {
            Settings.tab = name;
            for (const n in panes) {
                const on = n === name;
                panes[n].hidden = !on;
                buttons[n].setAttribute('aria-selected', on ? 'true' : 'false');
                buttons[n].tabIndex = on ? 0 : -1;
            }
            // Styles tab: dock the panel to the right and drop the dark backdrop, so YouTube itself
            // stays visible while it is being recolored
            if (Modal.root) Modal.root.classList.toggle('h5p-dock', name === 'styles');
        };
        for (const [name, label, build] of [['options', 'Options', Settings.buildOptions], ['styles', 'Styles', Settings.buildStyles]]) {
            const b = el('button', null, label);
            b.type = 'button';
            b.setAttribute('role', 'tab');
            b.addEventListener('click', () => show(name));
            const pane = el('div');
            pane.setAttribute('role', 'tabpanel');
            build(pane);
            buttons[name] = b;
            panes[name] = pane;
            bar.appendChild(b);
        }
        body.appendChild(bar);
        for (const n in panes) body.appendChild(panes[n]);
        show(Settings.tab);
        Modal.open({
            title: 'YouTube Enhance+ settings',
            note: 'Changes apply immediately, so you can undo one right away if it breaks something on the page. Options marked ↻ apply after a reload, which happens automatically when you close this panel.',
            body,
            narrow: true,
            foot: 'Press Esc or click outside to close.',
            onClose: () => {
                if (Scheme.timer) Scheme.save();
                if (Opt.reloadSignature(Opt.v) !== startSig) window.location.reload();
            }
        });
        show(Settings.tab);   // again, now that Modal.root exists (dock class)
    }
};
