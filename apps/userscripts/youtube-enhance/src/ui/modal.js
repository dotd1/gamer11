/* ---------------- one modal (keybind sheet + settings) ---------------- */

const Modal = {
    root: null,
    lastFocus: null,
    onClose: null,

    css() {
        addStyle(`
            .h5p-help{position:fixed;inset:0;z-index:2147483647;display:flex;align-items:center;justify-content:center;
                padding:24px;background:rgba(0,0,0,.62);font-family:Roboto,Arial,sans-serif;color:#f1f1f1;}
            .h5p-help *{box-sizing:border-box;}
            .h5p-help-panel{position:relative;width:min(860px,100%);max-height:min(86vh,820px);overflow:auto;
                background:#212121;border:1px solid #3a3a3a;border-top:3px solid var(--yte-accent,#738CE6);border-radius:12px;
                padding:22px 26px 18px;box-shadow:0 18px 60px rgba(0,0,0,.55);}
            .h5p-help-panel.h5p-narrow{width:min(560px,100%);}
            .h5p-help-head{display:flex;align-items:baseline;justify-content:space-between;gap:16px;margin:0 0 4px;padding-right:40px;}
            .h5p-help-title{margin:0;font-size:20px;font-weight:500;letter-spacing:0;}
            .h5p-help-state{font-size:13px;color:#aaa;}
            .h5p-help-state b{color:var(--yte-accent,#738CE6);font-weight:500;}
            .h5p-help-note{margin:0 0 18px;font-size:13px;line-height:1.5;color:#aaa;max-width:60ch;}
            .h5p-help-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(340px,1fr));gap:18px 34px;}
            .h5p-help-sec h3{margin:0 0 8px;font-size:14px;font-weight:500;color:var(--yte-accent,#738CE6);}
            .h5p-help-sec.h5p-yt h3{color:#aaa;}
            .h5p-help-sec.h5p-yt{grid-column:1/-1;border-top:1px solid #3a3a3a;padding-top:14px;}
            .h5p-help-sec.h5p-yt .h5p-help-rows{display:grid;grid-template-columns:repeat(auto-fit,minmax(310px,1fr));column-gap:34px;}
            .h5p-help-row{display:flex;align-items:center;gap:14px;padding:5px 0;font-size:14px;line-height:1.35;}
            .h5p-help-keys{flex:0 0 132px;display:flex;flex-wrap:wrap;align-items:center;gap:4px;color:#888;font-size:12px;}
            .h5p-help-row span.h5p-act{color:#e6e6e6;}
            .h5p-yt .h5p-help-row span.h5p-act{color:#b8b8b8;}
            .h5p-help kbd{display:inline-block;min-width:24px;padding:2px 7px;text-align:center;font:500 12px/18px Roboto,Arial,sans-serif;
                color:#f1f1f1;background:#303030;border:1px solid #474747;border-bottom-width:2px;border-radius:5px;}
            .h5p-yt kbd{color:#cfcfcf;background:#2a2a2a;}
            .h5p-help-close{position:absolute;top:12px;right:12px;width:32px;height:32px;border:0;border-radius:50%;
                background:transparent;color:#aaa;font-size:20px;line-height:32px;cursor:pointer;}
            .h5p-help-close:hover{background:#333;color:#fff;}
            .h5p-help-close:focus-visible{outline:2px solid var(--yte-accent,#738CE6);outline-offset:2px;}
            .h5p-help-foot{margin:16px 0 0;font-size:12px;color:#888;}
            .h5p-set-group{margin:0 0 14px;}
            .h5p-set-group h3{margin:0 0 2px;font-size:13px;font-weight:500;color:var(--yte-accent,#738CE6);text-transform:uppercase;letter-spacing:.04em;}
            .h5p-set-row{display:flex;align-items:center;justify-content:space-between;gap:18px;padding:9px 2px;
                border-bottom:1px solid #2f2f2f;font-size:14px;line-height:1.4;color:#e6e6e6;cursor:pointer;}
            .h5p-set-row:last-child{border-bottom:0;}
            .h5p-set-row.h5p-off{opacity:.45;}
            .h5p-set-text{display:flex;flex-direction:column;gap:2px;min-width:0;}
            .h5p-set-desc{font-size:12px;color:#999;}
            .h5p-badge{display:inline-block;margin-left:6px;padding:0 5px;border-radius:4px;background:#3a3a3a;color:#bbb;font-size:11px;vertical-align:1px;}
            .h5p-help select.h5p-select{flex:0 0 auto;background:#303030;color:#f1f1f1;border:1px solid #474747;border-radius:6px;padding:4px 8px;font-size:13px;}
            .h5p-help button.h5p-reset{background:#303030;color:#ddd;border:1px solid #474747;border-radius:6px;padding:4px 10px;font-size:12px;cursor:pointer;}
            .h5p-help button.h5p-reset:hover{background:#3a3a3a;}
            .h5p-help input.h5p-switch{appearance:none;-webkit-appearance:none;flex:0 0 auto;width:40px;height:22px;margin:0;
                border-radius:11px;background:#4a4a4a;position:relative;cursor:pointer;transition:background .15s;}
            .h5p-help input.h5p-switch::before{content:"";position:absolute;top:3px;left:3px;width:16px;height:16px;border-radius:50%;
                background:#fff;transition:transform .15s;}
            .h5p-help input.h5p-switch:checked{background:var(--yte-accent,#738CE6);}
            .h5p-help input.h5p-switch:checked::before{transform:translateX(18px);}
            .h5p-help input.h5p-switch:focus-visible{outline:2px solid var(--yte-accent,#738CE6);outline-offset:2px;}
            @media (prefers-reduced-motion: reduce){.h5p-help input.h5p-switch,.h5p-help input.h5p-switch::before{transition:none;}}
            .h5p-tabbar{display:flex;gap:2px;margin:6px 0 16px;border-bottom:1px solid #3a3a3a;}
            .h5p-tabbar button{background:none;border:0;border-bottom:2px solid transparent;margin-bottom:-1px;color:#aaa;
                font:500 14px Roboto,Arial,sans-serif;padding:8px 14px;cursor:pointer;}
            .h5p-tabbar button:hover{color:#fff;}
            .h5p-tabbar button[aria-selected="true"]{color:#fff;border-bottom-color:var(--yte-accent,#738CE6);}
            .h5p-tabbar button:focus-visible{outline:2px solid var(--yte-accent,#738CE6);outline-offset:-2px;}
            .h5p-pane-tools{display:flex;justify-content:flex-end;margin:-6px 0 8px;}
            .h5p-style-preview{position:relative;height:170px;margin:0 0 16px;border-radius:10px;overflow:hidden;
                background:linear-gradient(135deg,#3a4a5a,#14181d 70%);}
            .h5p-style-preview .h5p-tips{opacity:.95;}
            .h5p-style-preview .h5p-popup{position:absolute!important;display:block!important;right:14px;bottom:52px;}
            .h5p-style-preview .h5p-preview-bar{position:absolute;left:0;right:0;bottom:0;height:44px;display:flex;align-items:center;
                justify-content:flex-end;gap:4px;padding:0 10px;background:linear-gradient(transparent,rgba(0,0,0,.7));color:#eee;}
            .h5p-style-preview .h5p-speed-btn{height:36px;}
            .h5p-style-preview .h5p-toolbox-btn{height:36px;}
            .h5p-style-row{display:flex;align-items:center;justify-content:space-between;gap:14px;padding:7px 2px;
                border-bottom:1px solid #2f2f2f;font-size:14px;color:#e6e6e6;}
            .h5p-style-row:last-child{border-bottom:0;}
            .h5p-style-ctl{display:flex;align-items:center;gap:8px;flex:0 0 auto;}
            .h5p-help input[type=color]{width:40px;height:26px;padding:0 2px;border:1px solid #474747;border-radius:6px;background:#303030;cursor:pointer;}
            .h5p-help input[type=range]{width:150px;accent-color:var(--yte-accent,#738CE6);}
            .h5p-style-val{min-width:42px;text-align:right;font-size:12px;color:#aaa;font-variant-numeric:tabular-nums;}
            .h5p-style-reset{width:24px;height:24px;border:0;border-radius:50%;background:none;color:#888;cursor:pointer;font-size:14px;}
            .h5p-style-reset:hover:not(:disabled){background:#333;color:#fff;}
            .h5p-style-reset:disabled{visibility:hidden;}
            .h5p-share{margin-top:6px;}
            .h5p-share-row{display:flex;flex-wrap:wrap;gap:8px;align-items:center;margin:0 0 8px;}
            .h5p-help textarea.h5p-share-text{width:100%;min-height:62px;resize:vertical;background:#181818;color:#e6e6e6;border:1px solid #474747;
                border-radius:6px;padding:8px;font:12px/1.4 Menlo,Consolas,monospace;}
            .h5p-help textarea.h5p-share-text:focus{outline:2px solid var(--yte-accent,#738CE6);outline-offset:0;border-color:transparent;}
            .h5p-share-msg{font-size:12px;color:#aaa;min-height:16px;}
            .h5p-share-msg.h5p-err{color:#ff8a80;}
            .h5p-help.h5p-dock{background:rgba(0,0,0,.08);justify-content:flex-end;align-items:stretch;padding:12px;}
            .h5p-help.h5p-dock .h5p-help-panel{max-height:100%;width:min(480px,100%);}
            .h5p-mode-hint{margin:0 0 12px;padding:10px 12px;background:#3a3320;border-left:3px solid #fabd2f;font-size:13px;line-height:1.5;color:#f1e6c0;}
            .h5p-mode-hint button{margin-left:4px;}
            .h5p-style-row.h5p-off{opacity:.45;}
            .h5p-style-row .h5p-set-desc{display:block;}
            details.h5p-ext{margin:6px 0 14px;border-top:1px solid #3a3a3a;padding-top:10px;}
            details.h5p-ext > summary{cursor:pointer;font-size:13px;font-weight:500;color:var(--yte-accent,#738CE6);text-transform:uppercase;letter-spacing:.04em;margin:0 0 10px;}
            details.h5p-ext > summary:focus-visible{outline:2px solid var(--yte-accent,#738CE6);outline-offset:2px;}
        `, 'h5p-modal-css');
    },

    isOpen() { return !!(Modal.root && Modal.root.isConnected); },

    open(opts) {
        Modal.close(true);
        Modal.css();
        const root = el('div', 'h5p-help');
        root.setAttribute('role', 'dialog');
        root.setAttribute('aria-modal', 'true');
        root.setAttribute('aria-label', opts.title);
        const panel = el('div', 'h5p-help-panel' + (opts.narrow ? ' h5p-narrow' : ''));
        const close = el('button', 'h5p-help-close', '×');
        close.type = 'button';
        close.setAttribute('aria-label', 'Close');
        close.addEventListener('click', () => Modal.close());
        panel.appendChild(close);
        const head = el('div', 'h5p-help-head');
        head.appendChild(el('h2', 'h5p-help-title', opts.title));
        if (opts.aside) head.appendChild(opts.aside);
        panel.appendChild(head);
        if (opts.note) panel.appendChild(el('p', 'h5p-help-note', opts.note));
        panel.appendChild(opts.body);
        if (opts.foot) panel.appendChild(el('p', 'h5p-help-foot', opts.foot));
        root.appendChild(panel);
        root.addEventListener('mousedown', (e) => { if (e.target === root) Modal.close(); });
        Modal.root = root;
        Modal.onClose = opts.onClose || null;
        Modal.lastFocus = document.activeElement;
        // inside the fullscreen element, otherwise it is hidden behind fullscreen video
        const host = document.fullscreenElement || document.webkitFullscreenElement || document.body || document.documentElement;
        host.appendChild(root);
        try { close.focus({ preventScroll: true }); } catch (e) {}
    },

    close(silent) {
        if (!Modal.root) return;
        Modal.root.remove();
        Modal.root = null;
        const f = Modal.lastFocus;
        Modal.lastFocus = null;
        try { if (f && f.isConnected && f.focus) f.focus({ preventScroll: true }); } catch (e) {}
        const cb = Modal.onClose;
        Modal.onClose = null;
        if (cb && silent !== true) cb();
    }
};
