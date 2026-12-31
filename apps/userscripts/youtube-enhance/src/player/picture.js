/* ---------------- picture state: filters + zoom/pan, shared by every player, persisted ---------------- */

const confs = new Set();
let vidCounter = 0;

const pruneConfs = () => { for (const c of confs) if (!c.video.isConnected) confs.delete(c); };

const Picture = {
    filters: { brightness: 1, contrast: 1, saturate: 1 },
    zoom: 1,
    x: 0,
    y: 0,
    timer: 0,

    load() {
        if (!Opt.v.rememberPicture) return;
        const s = Store.get(KEYS.picture, null);
        if (!s || typeof s !== 'object') return;
        const num = (v, lo, hi, d) => (typeof v === 'number' && isFinite(v) ? clamp(v, lo, hi) : d);
        const f = (s.filters && typeof s.filters === 'object') ? s.filters : {};
        Picture.filters = {
            brightness: num(f.brightness, 0, 10, 1),
            contrast: num(f.contrast, 0, 10, 1),
            saturate: num(f.saturate, 0, 10, 1)
        };
        Picture.zoom = num(s.zoom, 0.1, 16, 1);
        Picture.x = num(s.x, -10000, 10000, 0);
        Picture.y = num(s.y, -10000, 10000, 0);
    },

    save() {
        window.clearTimeout(Picture.timer);
        Picture.timer = 0;
        if (!Opt.v.rememberPicture) return;
        Store.set(KEYS.picture, { filters: Object.assign({}, Picture.filters), zoom: Picture.zoom, x: Picture.x, y: Picture.y });
    },

    // apply to every live player, then write to storage (debounced: key repeat fires fast)
    changed(kind) {
        pruneConfs();
        for (const c of confs) {
            if (kind === 'filter') c.applyFilter();
            else c.cssTransform();
        }
        if (!Opt.v.rememberPicture) return;
        window.clearTimeout(Picture.timer);
        Picture.timer = window.setTimeout(Picture.save, 400);
    },

    setFilter(name, delta) {
        const nv = round2(clamp(Picture.filters[name] + delta, 0, 10));
        Picture.filters[name] = nv;
        Picture.changed('filter');
        return nv;
    },

    resetFilters() {
        Picture.filters = { brightness: 1, contrast: 1, saturate: 1 };
        Picture.changed('filter');
    }
};

class PlayerConf {
    constructor(video) {
        this.video = video;
        this.rotate = 0;   // per video on purpose: a sideways clip should not rotate the next one
    }

    fitFactor() {
        if (this.rotate % 180 !== 90) return 1;
        const v = this.video;
        const vw = v.videoWidth, vh = v.videoHeight, ew = v.clientWidth, eh = v.clientHeight;
        if (!(vw > 0 && vh > 0 && ew > 0 && eh > 0)) return 1;
        const s0 = Math.min(ew / vw, eh / vh);
        const dw = vw * s0, dh = vh * s0;
        const box = containerOf(v) || v;
        const cw = box.clientWidth || ew, ch = box.clientHeight || eh;
        return Math.min(cw / dh, ch / dw);
    }

    isTransformed() {
        return this.rotate !== 0 || Picture.zoom !== 1 || Picture.x !== 0 || Picture.y !== 0;
    }

    cssTransform() {
        const v = this.video;
        if (!v.isConnected) return;
        const x = Picture.x, y = Picture.y;
        let [_x, _y] = (this.rotate % 180 === 90) ? [y, x] : [x, y];
        if (this.rotate % 360 === 270) _x = -_x;
        if (this.rotate % 360 === 90) _y = -_y;
        const s = this.fitFactor() * Picture.zoom;
        const tf = [
            this.rotate ? `rotate(${this.rotate}deg)` : '',
            Math.abs(s - 1) > 1e-6 ? `scale(${+s.toFixed(4)})` : '',
            (_x || _y) ? `translate(${_x}px, ${_y}px)` : ''
        ].join(' ').trim();
        if (v.style.transform !== tf) v.style.transform = tf;
    }

    // CSS filter string; also used for screenshots (canvas has no SVG url() support)
    cssFilter(withUnsharpen) {
        const parts = [];
        const f = Picture.filters;
        for (const k in f) {
            if (Math.abs(f[k] - 1) > 1e-6) parts.push(`${k}(${f[k]})`);
        }
        if (withUnsharpen) {
            const ums = getUnsharpen();
            if (ums) { ensureSvgFilters(); parts.push(`url("#_h5p_${ums}")`); }
        }
        return parts.join(' ');
    }

    applyFilter() {
        const v = this.video;
        if (!v.isConnected) return;
        const f = this.cssFilter(true);
        if (v.style.filter !== f) v.style.filter = f;
    }

    // re-apply everything (new player element, YouTube rewrote the style, metadata changed the size)
    refresh() {
        this.applyFilter();
        if (this.isTransformed() || this.video.style.transform) this.cssTransform();
    }
}

function initVideo(video) {
    if (!video || video.nodeName !== 'VIDEO') return null;
    if (video._h5pConf) return video._h5pConf;
    const label = video.getAttribute('aria-label');
    if (label && label.toUpperCase() === 'GIF') return null;
    const conf = new PlayerConf(video);
    video._h5pConf = conf;
    video.setAttribute('_h5ppid', 'h5p-' + (++vidCounter).toString(36));
    pruneConfs();   // drop detached hover-preview players so the set never grows
    confs.add(conf);
    conf.refresh();  // saved brightness / zoom / ... show up immediately
    // YouTube rewrites the video's whole style attribute (width / height / left / top) whenever the
    // player resizes: page load, theater, window resize. That wiped zoom / pan (and filters until
    // the next "playing"). Put ours back right after; refresh() only writes when a value differs,
    // so our own write does not loop.
    new MutationObserver(() => { if (video.isConnected) conf.refresh(); })
        .observe(video, { attributes: true, attributeFilter: ['style'] });
    log('video found', video);
    return conf;
}
