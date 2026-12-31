/* ---------------- tips overlay (the only on-video message display) ---------------- */

const tipsCss = () => addStyle(`
        .h5p-tips{
            position:absolute !important; left:10px; top:15px; z-index:2147483000;
            pointer-events:none; user-select:none; white-space:nowrap; max-width:90%; overflow:hidden;
            font:bold var(--yte-tips-size,16px) 'microsoft yahei', Verdana, Geneva, sans-serif; color:var(--yte-tips-color,#738CE6);
            --o:var(--yte-tips-outline,#000);
            text-shadow:-1px -1px 0 var(--o), 1px -1px 0 var(--o), -1px 1px 0 var(--o), 1px 1px 0 var(--o);
            opacity:0; transition:opacity .25s linear;
        }
        .h5p-tips.h5p-on{ opacity:.95; transition:none; }
    `, 'h5p-tips-css');

function showTips(video, text, ms) {
    const c = containerOf(video);
    if (!c) { log('tips:', text); return; }
    tipsCss();
    let t = c.querySelector(':scope > .h5p-tips');
    if (!t) {
        t = el('div', 'h5p-tips');
        c.appendChild(t);
    }
    t.textContent = text;
    t.classList.add('h5p-on');
    window.clearTimeout(t._h5pHide);
    t._h5pHide = window.setTimeout(() => t.classList.remove('h5p-on'), ms > 0 ? ms : 2000);
}
