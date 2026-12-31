const KEYBINDS = [
    ['Speed', [
        [[['Z']], 'Switch between 1x and your last speed'],
        [[['X']], 'Slower by 0.1x (down to 0.1x)'],
        [[['C']], 'Faster by 0.1x (up to 16x)']
    ]],
    ['Volume', [
        [[['↑'], ['↓']], 'Volume up / down 1%'],
        [[['Shift', 'Wheel']], 'Volume up / down 5% over the player']
    ]],
    ['Picture (remembered)', [
        [[['E'], ['W']], 'Brightness up / down'],
        [[['H'], ['G']], 'Contrast up / down'],
        [[['U'], ['Y']], 'Saturation up / down'],
        [[['Q']], 'Reset brightness, contrast and saturation'],
        [[['S']], 'Rotate 90° (this video only)'],
        [[['Shift', 'F']], 'Choose an unsharpen mask']
    ]],
    ['Zoom and pan (remembered)', [
        [[['Shift', 'C']], 'Zoom in'],
        [[['Shift', 'X']], 'Zoom out'],
        [[['Shift', 'Z']], 'Reset zoom and pan'],
        [[['Shift', '←↑→↓']], 'Move the picture 10px']
    ]],
    ['Other', [
        [[['N']], 'Picture-in-picture'],
        [[['Enter']], 'Fullscreen, when no button or link is focused'],
        [[['Shift', 'R']], 'Jump back to where you left this video'],
        [[['Shift', '`']], 'Turn the key shortcuts on or off']
    ]],
    ['Still handled by YouTube', [
        [[['Space'], ['K']], 'Play / pause'],
        [[['J'], ['L']], 'Back / forward 10s'],
        [[['←'], ['→']], 'Back / forward 5s'],
        [[['F']], 'Fullscreen'],
        [[['M']], 'Mute'],
        [[['0'], ['9']], 'Seek to 0% – 90%'],
        [[[','], ['.']], 'Previous / next frame while paused'],
        [[['Shift', '<'], ['Shift', '>']], 'YouTube speed steps']
    ]]
];

let enabled = true;

const Help = {
    open() {
        const aside = el('span', 'h5p-help-state', 'Shortcuts are ');
        aside.appendChild(el('b', null, enabled ? 'on' : 'off'));
        const grid = el('div', 'h5p-help-grid');
        for (const [title, rows] of KEYBINDS) {
            const sec = el('section', 'h5p-help-sec' + (title.indexOf('YouTube') >= 0 ? ' h5p-yt' : ''));
            sec.appendChild(el('h3', null, title));
            const list = el('div', 'h5p-help-rows');
            for (const [alts, action] of rows) {
                const row = el('div', 'h5p-help-row');
                const keys = el('div', 'h5p-help-keys');
                alts.forEach((combo, i) => {
                    if (i) keys.appendChild(document.createTextNode('/'));
                    combo.forEach((k, j) => {
                        if (j) keys.appendChild(document.createTextNode('+'));
                        keys.appendChild(el('kbd', null, k));
                    });
                });
                row.appendChild(keys);
                row.appendChild(el('span', 'h5p-act', action));
                list.appendChild(row);
            }
            sec.appendChild(list);
            grid.appendChild(sec);
        }
        Modal.open({
            title: 'Keyboard shortcuts',
            aside,
            note: 'Keys work while the mouse is over the video, the player has focus, or the video is fullscreen. Typing in search or comments is never affected.',
            body: grid,
            foot: 'Press Esc or click outside to close.'
        });
    }
};
