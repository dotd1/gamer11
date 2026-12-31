/* ---------------- player control-bar UI: speed button + toolbox ---------------- */

function hoverPopup(button, popup, player) {
    let over = false, timer = 0;
    const show = () => {
        window.clearTimeout(timer);
        popup.style.display = 'block';
        const cr = player.getBoundingClientRect();
        const br = button.getBoundingClientRect();
        const pw = popup.offsetWidth, ph = popup.offsetHeight;
        const left = clamp(br.left - cr.left - pw / 2 + br.width / 2, 4, Math.max(4, cr.width - pw - 4));
        popup.style.left = `${left}px`;
        popup.style.top = `${br.top - cr.top - ph}px`;
    };
    const hide = () => {
        window.clearTimeout(timer);
        timer = window.setTimeout(() => { if (!over) popup.style.display = 'none'; }, 120);
    };
    button.addEventListener('mouseenter', show);
    button.addEventListener('mouseleave', hide);
    popup.addEventListener('mouseenter', () => { over = true; window.clearTimeout(timer); });
    popup.addEventListener('mouseleave', () => { over = false; hide(); });
}

const ICONS = {
    tools: () => svgIcon('0 0 1024 1024', 22, [{ fill: '#ffffff', d: 'M364.999 128.853H158.28c-52.383 0-95 42.617-95 95v206.719c0 52.383 42.617 95 95 95h206.719c52.383 0 95-42.617 95-95V223.853c0-52.384-42.617-95-95-95zM364.999 562.39H158.28c-52.383 0-95 42.617-95 95v206.719c0 52.383 42.617 95 95 95h206.719c52.383 0 95-42.617 95-95V657.39c0-52.383-42.617-95-95-95zM943.066 230.037L796.895 83.865c-17.943-17.943-41.8-27.825-67.175-27.825-25.376 0-49.232 9.881-67.175 27.825L516.372 230.037c-37.041 37.041-37.041 97.31 0 134.35l146.172 146.172c17.943 17.943 41.8 27.825 67.176 27.825 25.375 0 49.231-9.882 67.175-27.825l146.172-146.172c17.943-17.943 27.825-41.8 27.825-67.175s-9.882-49.233-27.826-67.175z m-21.212 113.137L775.682 489.346c-12.277 12.277-28.601 19.038-45.962 19.038-17.362 0-33.686-6.761-45.963-19.038L537.585 343.174c-25.343-25.344-25.343-66.581 0-91.924l146.173-146.172c12.276-12.277 28.6-19.038 45.962-19.038 17.361 0 33.685 6.761 45.962 19.038L921.854 251.25c12.276 12.277 19.038 28.6 19.038 45.962s-6.762 33.685-19.038 45.962zM798.887 562.39H592.168c-52.383 0-95 42.617-95 95v206.719c0 52.383 42.617 95 95 95h206.719c52.383 0 95-42.617 95-95V657.39c0-52.383-42.617-95-95-95z' }]),
    settings: () => svgIcon('0 0 1024 1024', 22, [{ fill: '#000000', d: 'M449.194667 82.346667a128 128 0 0 1 125.610666 0l284.16 160a128 128 0 0 1 65.194667 111.530666v316.245334a128 128 0 0 1-65.194667 111.530666l-284.16 160a128 128 0 0 1-125.610666 0l-284.16-160a128 128 0 0 1-65.194667-111.530666V353.877333A128 128 0 0 1 165.034667 242.346667z m83.754666 74.410666a42.666667 42.666667 0 0 0-41.898666 0L206.933333 316.714667a42.666667 42.666667 0 0 0-21.76 37.162666v316.245334a42.666667 42.666667 0 0 0 21.76 37.162666l284.16 160a42.666667 42.666667 0 0 0 41.898667 0l284.16-160a42.666667 42.666667 0 0 0 21.76-37.162666V353.877333a42.666667 42.666667 0 0 0-21.76-37.162666zM512 341.333333a170.666667 170.666667 0 1 1 0 341.333334 170.666667 170.666667 0 0 1 0-341.333334z m0 85.333334a85.333333 85.333333 0 1 0 0 170.666666 85.333333 85.333333 0 0 0 0-170.666666z' }]),
    theme: () => svgIcon('0 0 1024 1024', 20, [{ fill: '#000000', d: 'M873.91601563 358.72753906A393.42480469 393.42480469 0 0 0 512 118.25c-217.546875 0.47460938-393.75 176.57226563-393.75 393.75s176.203125 393.27539063 393.75 393.75a393.95214844 393.95214844 0 0 0 361.91601563-547.02246094zM749.77050781 750.65820313A335.27636719 335.27636719 0 0 1 512 849.5V174.5a337.5 337.5 0 0 1 237.77050781 576.15820313z' }]),
    screenshot: () => svgIcon('0 0 1024 1024', 20, [
        { fill: '#000000', d: 'M924.49999971 755.74999971h-93.74999942V287c0-52.49999971-41.24999971-93.75000029-93.75000029-93.75000029H268.25000029V99.50000029c0-22.5-15.00000029-37.50000029-37.50000029-37.50000029s-37.50000029 15.00000029-37.50000029 37.50000029v93.74999942H99.50000029c-22.5 0-37.50000029 15.00000029-37.50000029 37.50000029s15.00000029 37.50000029 37.50000029 37.50000029h93.74999942V737c0 52.49999971 41.24999971 93.75000029 93.75000029 93.75000029h468.74999971V924.49999971c0 22.5 15.00000029 37.50000029 37.50000029 37.50000029s37.50000029-15.00000029 37.50000029-37.50000029v-93.74999942H924.49999971c22.5 0 37.50000029-15.00000029 37.50000029-37.50000029s-15.00000029-37.50000029-37.50000029-37.50000029z m-187.49999971-487.49999942c11.25 0 18.74999971 7.49999971 18.74999971 18.74999971v299.99999971l-127.49999942-123.75c-15.00000029-15.00000029-37.50000029-15.00000029-52.50000058 0l-123.75 127.50000029L399.5 538.25000029c-15.00000029-15.00000029-33.75-15.00000029-48.75000029-3.75000029l-78.75 63.74999971V268.25000029H737z m-450 487.49999942c-11.25 0-18.74999971-7.49999971-18.74999971-18.74999971v-37.50000029l101.25-82.49999942 56.25 56.25c7.49999971 7.49999971 15.00000029 11.25 26.24999942 11.25s18.74999971-3.75000029 26.25000029-11.25l123.75-127.50000029 153.74999971 146.25v63.74999971H287z' },
        { fill: '#000000', d: 'M399.5 485.74999971c45 0 82.50000029-37.50000029 82.50000029-82.49999942s-37.50000029-82.50000029-82.50000029-82.50000029-82.50000029 33.75-82.50000029 78.75 37.50000029 86.24999971 82.50000029 86.24999971z m0-112.5c15.00000029 0 29.99999971 11.25 29.99999971 30.00000058s-15.00000029 26.25000029-29.99999971 26.24999942-29.99999971-15.00000029-29.99999971-29.99999971 15.00000029-26.25000029 29.99999971-26.25000029z' }
    ]),
    loop: () => svgIcon('0 0 1024 1024', 20, [{ fill: '#000000', d: 'M286.95 286.95h450.1v134.61l178.78-178.78L737.05 64v134.61H198.61v269.22h88.34V286.95z m450.1 450.1h-450.1V602.44L108.17 781.22 286.95 960V825.39h538.44V556.17h-88.34v180.88z' }]),
    noLoop: () => svgIcon('0 0 1024 1024', 20, [{ fill: '#000000', d: 'M759.14 198.61V64l178.78 178.78-178.78 178.78V286.95H391.06l-90.44-88.34h458.52z m0 357.56h88.34v189.3l-88.34-90.44v-98.86zM86.09 209.13l56.79-56.79 750.87 750.87L836.96 960 702.35 825.39H309.03V960L130.25 781.22l178.78-178.78v134.61H611.9L309.03 434.18v33.65H220.7V343.74L86.09 209.13z' }]),
    keyboard: () => svgIcon('0 0 24 24', 20, [
        { d: 'M3 6h18a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1z' },
        { d: 'M6 10h.01M9 10h.01M12 10h.01M15 10h.01M18 10h.01M8 14h8' }
    ], { fill: 'none', stroke: '#000000', 'stroke-width': '2', 'stroke-linecap': 'round', 'stroke-linejoin': 'round' })
};

const Controls = {
    timer: 0,
    tries: 0,
    css() {
        addStyle(`
            .h5p-speed-btn{width:4em!important;display:inline-flex!important;align-items:center!important;justify-content:center!important;
                vertical-align:top;font-size:14px!important;font-weight:bold!important;cursor:pointer;border-radius:.5em!important;}
            .h5p-speed-btn:hover{color:var(--yte-speed-active,red);}
            .h5p-toolbox-btn{display:inline-flex!important;align-items:center!important;justify-content:center!important;
                width:48px;vertical-align:top;cursor:pointer;}
            .h5p-toolbox-btn svg path{fill:var(--yte-btn-icon,#fff);}
            .h5p-popup{position:absolute!important;display:none;background:var(--yte-popup-bg,rgba(0,0,0,.4))!important;color:#fff!important;
                border-radius:var(--yte-popup-radius,8px)!important;box-sizing:border-box!important;z-index:2147483000!important;padding:10px!important;font-weight:bold!important;}
            .h5p-speed-item{cursor:pointer;height:25px;line-height:25px;font-size:12px;text-align:center;padding:0 8px;}
            .h5p-speed-item:hover,.h5p-speed-item.h5p-active{color:var(--yte-speed-active,red);}
            .h5p-tools{padding:13px!important;}
            .h5p-tools-grid{display:grid;grid-template-columns:repeat(var(--yte-tool-cols,5),var(--yte-tool-size,25px));gap:var(--yte-tool-gap,8px);}
            .h5p-tool{width:var(--yte-tool-size,25px);height:var(--yte-tool-size,25px);padding:0;margin:0;background:var(--yte-tool-bg,#F4F4F4);border:0;
                border-radius:var(--yte-tool-radius,5px);display:flex;align-items:center;justify-content:center;cursor:pointer;transition:background-color .1s;}
            .h5p-tool:hover{background:var(--yte-tool-hover,#dcdcdc);}
            .h5p-tool svg{width:calc(var(--yte-tool-size,25px) * .8);height:calc(var(--yte-tool-size,25px) * .8);}
            .h5p-tool svg:not([stroke]) path{fill:var(--yte-tool-icon,#000);}
            .h5p-tool svg[stroke]{stroke:var(--yte-tool-icon,#000);}
            .h5p-tool:focus-visible{outline:2px solid var(--yte-accent,#738CE6);outline-offset:1px;}
        `, 'h5p-controls-css');
    },
    player() {
        return document.querySelector('#player-container-outer .html5-video-player') || document.querySelector('ytd-watch-flexy #movie_player');
    },
    ensure() {
        const player = Controls.player();
        if (!player) return false;
        const right = player.querySelector('.ytp-right-controls');
        if (!right) return false;
        Controls.css();
        if (!right.querySelector('.h5p-toolbox-btn')) Toolbox.mount(right, player);
        if (Opt.v.speedButton && !right.querySelector('.h5p-speed-btn')) SpeedUI.mount(right, player);
        return true;
    },
    stop() { window.clearInterval(Controls.timer); Controls.timer = 0; },
    // only polls on watch pages and gives up after ~20 s (it used to poll every 500 ms forever on the home page)
    start() {
        const tick = () => {
            if (Controls.ensure() || ++Controls.tries > 40) Controls.stop();
        };
        const kick = () => {
            if (!isWatchPage()) { Controls.stop(); return; }
            Controls.tries = 0;
            if (!Controls.timer) Controls.timer = window.setInterval(tick, 500);
            tick();
        };
        kick();
        document.addEventListener('yt-navigate-finish', kick, true);   // controls can be re-rendered on navigation
    }
};

const SPEEDS = [0.5, 0.75, 1, 1.25, 1.5, 2, 3];

// speed button: UI only, all changes go through Rate
const SpeedUI = {
    btn: null,
    menu: null,
    mount(right, player) {
        const btn = el('div', 'ytp-button h5p-speed-btn');
        btn.setAttribute('role', 'button');
        btn.title = 'Playback speed';
        btn.appendChild(el('span', null, ''));
        const menu = el('div', 'h5p-popup h5p-speed-menu');
        for (const s of SPEEDS) {
            const item = el('div', 'h5p-speed-item', s + 'x');
            item.dataset.speed = String(s);
            item.addEventListener('click', () => {
                const v = mainVideo();
                if (v) Rate.set(v, s);
            });
            menu.appendChild(item);
        }
        right.prepend(btn);
        player.appendChild(menu);
        hoverPopup(btn, menu, player);
        SpeedUI.btn = btn;
        SpeedUI.menu = menu;
        const v = mainVideo();
        SpeedUI.sync(v ? v.playbackRate : (Rate.want || 1));
    },
    sync(rate) {
        if (!SpeedUI.btn || !SpeedUI.btn.isConnected) return;
        rate = round2(rate);
        SpeedUI.btn.firstChild.textContent = rate + '×';
        for (const item of SpeedUI.menu.children) {
            item.classList.toggle('h5p-active', Math.abs(+item.dataset.speed - rate) < 1e-3);
        }
    }
};
