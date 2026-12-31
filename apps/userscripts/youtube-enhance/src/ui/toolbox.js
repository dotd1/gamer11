const Toolbox = {
    loopBtn: null,
    mount(right, player) {
        const btn = el('div', 'ytp-button h5p-toolbox-btn');
        btn.setAttribute('role', 'button');
        btn.title = 'Tools';
        btn.appendChild(ICONS.tools());
        const pop = el('div', 'h5p-popup h5p-tools');
        const grid = el('div', 'h5p-tools-grid');
        const add = (title, icon, fn) => {
            const b = el('button', 'h5p-tool');
            b.type = 'button';
            b.title = title;
            b.setAttribute('aria-label', title);
            b.appendChild(icon);
            b.addEventListener('click', fn);
            grid.appendChild(b);
            return b;
        };
        add('Settings', ICONS.settings(), () => Settings.open('options'));
        add('Switch theme', ICONS.theme(), () => Theme.toggle());
        add('Screenshot', ICONS.screenshot(), () => screenshot(mainVideo()));
        Toolbox.loopBtn = add('Loop', Loop.on ? ICONS.loop() : ICONS.noLoop(), () => Loop.toggle());
        add('Keyboard shortcuts', ICONS.keyboard(), () => Help.open());
        pop.appendChild(grid);
        right.prepend(btn);
        player.appendChild(pop);
        hoverPopup(btn, pop, player);
    },
    setLoopIcon(on) {
        if (Toolbox.loopBtn && Toolbox.loopBtn.isConnected) Toolbox.loopBtn.replaceChildren(on ? ICONS.loop() : ICONS.noLoop());
    }
};
