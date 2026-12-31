/* ---------------- theme (PREF cookie) ---------------- */

// YouTube's PREF cookie: "f6=400&tz=...&f7=150". Flag n lives in key f{floor(n/31)+1} as a hex
// bitfield, bit n % 31 (same as YouTube's own getFlag). The old theme code split the cookie on
// "=" and kept only "f6", wiping every other YouTube preference, and wrote a session cookie.
const Pref = {
    read() {
        const m = new Map();
        const c = document.cookie.split('; ').find((x) => x.startsWith('PREF='));
        if (c) {
            for (const kv of c.slice(5).split('&')) {
                const i = kv.indexOf('=');
                if (i > 0) m.set(kv.slice(0, i), kv.slice(i + 1));
            }
        }
        return m;
    },
    write(m) {
        const v = [...m].map(([k, val]) => `${k}=${val}`).join('&');
        document.cookie = `PREF=${v}; path=/; domain=.youtube.com; max-age=63072000; secure`;   // 2 years, like YouTube
    },
    getFlag(n) {
        return !!((parseInt(Pref.read().get(`f${Math.floor(n / 31) + 1}`) || '0', 16) || 0) & (1 << (n % 31)));
    },
    // set several flags in one cookie write; returns true when something changed
    setFlags(flags) {
        const m = Pref.read();
        let changed = false;
        for (const [n, on] of flags) {
            const k = `f${Math.floor(n / 31) + 1}`;
            const cur = parseInt(m.get(k) || '0', 16) || 0;
            const bit = 1 << (n % 31);
            const nv = on ? (cur | bit) : (cur & ~bit);
            if (nv === cur) continue;
            changed = true;
            if (nv) m.set(k, (nv >>> 0).toString(16)); else m.delete(k);
        }
        if (changed) Pref.write(m);
        return changed;
    }
};

// Ambient mode: YouTube's y2L() = "user has chosen" (flag 192) ? "ambient on" (flag 190) : default.
// Writing "chosen + off" before YouTube reads the cookie turns it off for real (no canvas work),
// exactly as if it had been switched off in the player's settings menu.
const Ambient = {
    forceOff() { return Pref.setFlags([[192, true], [190, false]]); }
};

const Theme = {
    apply(theme, reload) {
        const dark = theme === 'dark';
        Pref.setFlags([[165, dark], [174, !dark]]);   // f6=400 (dark) / f6=80000 (light)
        if (reload) window.location.reload();
    },
    toggle() {
        const next = Store.get(KEYS.theme, null) === 'dark' ? 'light' : 'dark';
        Store.set(KEYS.theme, next);
        Theme.apply(next, true);
    }
};
