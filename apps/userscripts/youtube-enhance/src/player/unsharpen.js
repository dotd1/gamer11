/* ---------------- SVG unsharpen filters (no innerHTML: Trusted-Types safe) ---------------- */

function makeFilter(arr, k) {
    const res = [];
    for (const row of arr) for (const d of row) res.push((1.0 * d * k).toFixed(9));
    return res.join(' ');
}

const UNSHARPEN = {
    unsharpen3_05: [3, [[0.025, 0.05, 0.025], [0.05, -1.1, 0.05], [0.025, 0.05, 0.025]], -1 / .8],
    unsharpen3_10: [3, [[0.05, 0.1, 0.05], [0.1, -1.4, 0.1], [0.05, 0.1, 0.05]], -1 / .8],
    unsharpen5_05: [5, [
        [0.025, 0.1, 0.15, 0.1, 0.025], [0.1, 0.4, 0.6, 0.4, 0.1], [0.15, 0.6, -18.3, 0.6, 0.15],
        [0.1, 0.4, 0.6, 0.4, 0.1], [0.025, 0.1, 0.15, 0.1, 0.025]], -1 / 12.8],
    unsharpen5_10: [5, [
        [0.05, 0.2, 0.3, 0.2, 0.05], [0.2, 0.8, 1.2, 0.8, 0.2], [0.3, 1.2, -23.8, 1.2, 0.3],
        [0.2, 0.8, 1.2, 0.8, 0.2], [0.05, 0.2, 0.3, 0.2, 0.05]], -1 / 12.8],
    unsharpen9_05: [9, [
        [0.025, 0.2, 0.7, 1.4, 1.75, 1.4, 0.7, 0.2, 0.025],
        [0.2, 1.6, 5.6, 11.2, 14, 11.2, 5.6, 1.6, 0.2],
        [0.7, 5.6, 19.6, 39.2, 49, 39.2, 19.6, 5.6, 0.7],
        [1.4, 11.2, 39.2, 78.4, 98, 78.4, 39.2, 11.2, 1.4],
        [1.75, 14, 49, 98, -4792.7, 98, 49, 14, 1.75],
        [1.4, 11.2, 39.2, 78.4, 98, 78.4, 39.2, 11.2, 1.4],
        [0.7, 5.6, 19.6, 39.2, 49, 39.2, 19.6, 5.6, 0.7],
        [0.2, 1.6, 5.6, 11.2, 14, 11.2, 5.6, 1.6, 0.2],
        [0.025, 0.2, 0.7, 1.4, 1.75, 1.4, 0.7, 0.2, 0.025]], -1 / 3276.8],
    unsharpen9_10: [9, [
        [0.05, 0.4, 1.4, 2.8, 3.5, 2.8, 1.4, 0.4, 0.05],
        [0.4, 3.2, 11.2, 22.4, 28, 22.4, 11.2, 3.2, 0.4],
        [1.4, 11.2, 39.2, 78.4, 98, 78.4, 39.2, 11.2, 1.4],
        [2.8, 22.4, 78.4, 156.8, 196, 156.8, 78.4, 22.4, 2.8],
        [3.5, 28, 98, 196, -6308.6, 196, 98, 28, 3.5],
        [2.8, 22.4, 78.4, 156.8, 196, 156.8, 78.4, 22.4, 2.8],
        [1.4, 11.2, 39.2, 78.4, 98, 78.4, 39.2, 11.2, 1.4],
        [0.4, 3.2, 11.2, 22.4, 28, 22.4, 11.2, 3.2, 0.4],
        [0.05, 0.4, 1.4, 2.8, 3.5, 2.8, 1.4, 0.4, 0.05]], -1 / 3276.8]
};

function ensureSvgFilters() {
    if (document.getElementById('_h5player_section_')) return;
    const host = document.body || document.documentElement;
    if (!host) return;
    const svg = document.createElementNS(SVG_NS, 'svg');
    svg.id = '_h5player_section_';
    svg.setAttribute('width', '0');
    svg.setAttribute('height', '0');
    svg.setAttribute('aria-hidden', 'true');
    svg.style.cssText = 'position:fixed;left:-999px;top:-999px;width:0;height:0;pointer-events:none;';
    const defs = document.createElementNS(SVG_NS, 'defs');
    for (const id in UNSHARPEN) {
        const [order, matrix, k] = UNSHARPEN[id];
        const f = document.createElementNS(SVG_NS, 'filter');
        f.id = '_h5p_' + id;
        f.setAttribute('color-interpolation-filters', 'sRGB');
        const cm = document.createElementNS(SVG_NS, 'feConvolveMatrix');
        cm.setAttribute('order', String(order));
        cm.setAttribute('kernelMatrix', makeFilter(matrix, k));
        cm.setAttribute('preserveAlpha', 'false');
        f.appendChild(cm);
        defs.appendChild(f);
    }
    svg.appendChild(defs);
    host.appendChild(svg);
}

let unsharpenCache = Store.get(KEYS.unsharpen, '') || '';
const getUnsharpen = () => (Object.prototype.hasOwnProperty.call(UNSHARPEN, unsharpenCache) ? unsharpenCache : '');
