// ==UserScript==
// @name         SponsorBlock (my config)
// @namespace    gamer11
// @version      1.0.0
// @description  Skips SponsorBlock segments with seek bar colours, labels, chapters and undo. Settings are at the top of the script.
// @match        https://www.youtube.com/*
// @match        https://music.youtube.com/*
// @match        https://www.youtube-nocookie.com/embed/*
// @exclude      https://www.youtube.com/live_chat*
// @grant        none
// @run-at       document-idle
// ==/UserScript==

// Uses SponsorBlock data licensed under CC BY-NC-SA 4.0 from https://sponsor.ajay.app/

(() => {
  'use strict';

  // ===== SETTINGS =====
  // mode: 'auto'    skip by itself (for the highlight: jump to it when the video starts)
  //       'manual'  show a Skip button
  //       'show'    only colour the seek bar / show the label
  //       'disable' ignore the category
  const CATEGORIES = {
    sponsor:          { mode: 'auto',    color: '#00d400', name: 'Sponsor' },
    selfpromo:        { mode: 'auto',    color: '#ffff00', name: 'Unpaid/Self Promotion' },
    exclusive_access: { mode: 'show',    color: '#008a5c', name: 'Exclusive Access' },
    interaction:      { mode: 'auto',    color: '#cc00ff', name: 'Interaction Reminder' },
    poi_highlight:    { mode: 'auto',    color: '#ff1684', name: 'Highlight' },
    intro:            { mode: 'auto',    color: '#00ffff', name: 'Intermission/Intro' },
    outro:            { mode: 'auto',    color: '#0202ed', name: 'Endcards/Credits' },
    preview:          { mode: 'auto',    color: '#008fd6', name: 'Preview/Recap' },
    hook:             { mode: 'auto',    color: '#395699', name: 'Hook/Greetings' },
    filler:           { mode: 'disable', color: '#7300ff', name: 'Tangents/Jokes' },
    chapter:          { mode: 'show',    color: '#ffffff', name: 'Chapter' },
    music_offtopic:   { mode: 'disable', color: '#ff9900', name: 'Non-Music Section' },
  };
  const SETTINGS = {
    showCurrentSegment: true,  // segment or chapter name beside the video time
    allowMute: true,           // segments that mute audio instead of skipping
    showVideoLabel: true,      // label when the entire video is an advertisement
    showThumbnailLabels: true, // the same label on thumbnails
    manualSkipIfLabelled: false, // use Skip buttons when the whole video is labelled
    minDuration: 0,            // ignore segments shorter than this many seconds
    noticeSeconds: 4,          // how long the "Skipped" notice stays up
    reportSkips: false,        // tell SponsorBlock a segment was skipped (counts for its submitter)
  };
  const API = 'https://sponsor.ajay.app/api';
  // ===== END OF SETTINGS =====

  const enabled = Object.keys(CATEGORIES).filter(c => CATEGORIES[c].mode !== 'disable');
  const state = { id: null, segments: [], ignored: new Set(), highlight: null, poi: null, labelled: false, drawnFor: 0, started: null };
  let video = null;
  let timer = 0;
  let mutedBy = null;
  let noticeTimer = 0;
  let offered = null;

  // ---------- helpers ----------
  const el = (tag, className, text) => {
    const node = document.createElement(tag);
    if (className) node.className = className;
    if (text) node.textContent = text;
    return node;
  };

  const isShorts = () => location.pathname.startsWith('/shorts/');
  const getPlayer = () => document.querySelector(isShorts() ? '#shorts-player' : '#movie_player');
  const adShowing = () => !!getPlayer()?.classList.contains('ad-showing');

  function idFromUrl(href) {
    const url = new URL(href, location.origin);
    if (url.pathname === '/watch') return url.searchParams.get('v');
    return url.pathname.match(/^\/(?:shorts|embed|live)\/([\w-]{11})/)?.[1] ?? null;
  }

  // The player knows the real video (miniplayer, song/video switch), except while an ad is on.
  function currentId() {
    const fromUrl = idFromUrl(location.href);
    if (adShowing()) return fromUrl;
    return getPlayer()?.getVideoData?.()?.video_id || fromUrl;
  }

  // Only the first characters of the hash are sent, so the server can't tell which video it is.
  async function hashPrefix(id) {
    const hash = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(id));
    return [...new Uint8Array(hash, 0, 2)].map(b => b.toString(16).padStart(2, '0')).join('');
  }

  async function getJSON(path) {
    const response = await fetch(API + path, { credentials: 'omit', referrerPolicy: 'no-referrer' });
    if (response.status === 404) return [];
    if (!response.ok) throw new Error(`SponsorBlock server returned ${response.status}`);
    return response.json();
  }

  function report(segment) {
    if (!SETTINGS.reportSkips) return;
    fetch(`${API}/viewedVideoSponsorTime?UUID=${segment.UUID}`, { method: 'POST', credentials: 'omit' }).catch(() => {});
  }

  // ---------- loading ----------
  async function load(id) {
    unmute();
    clearUI();
    Object.assign(state, { id, segments: [], ignored: new Set(), highlight: null, poi: null, labelled: false, drawnFor: 0, started: null });
    if (!id) return;

    const actions = ['skip', 'full', 'poi', 'chapter'];
    if (SETTINGS.allowMute) actions.push('mute');
    const query = new URLSearchParams({
      categories: JSON.stringify(enabled),
      actionTypes: JSON.stringify(actions),
    });

    let videos;
    try {
      videos = await getJSON(`/skipSegments/${await hashPrefix(id)}?${query}`);
    } catch (error) {
      console.warn('[SponsorBlock script]', error);
      return;
    }
    if (state.id !== id) return; // moved to another video meanwhile

    const all = (videos.find(v => v.videoID === id)?.segments ?? []).map(s => ({
      ...s, start: s.segment[0], end: s.segment[1],
    }));
    const full = all.find(s => s.actionType === 'full');
    state.labelled = !!full;
    state.segments = all
      .filter(s => ['skip', 'mute', 'chapter'].includes(s.actionType) && s.end - s.start >= SETTINGS.minDuration)
      .sort((a, b) => a.start - b.start);
    state.poi = all.find(s => s.actionType === 'poi') ?? null;
    state.highlight = state.poi;
    if (full && SETTINGS.showVideoLabel) showVideoLabel(full.category, id);
    handleHighlight();
    tick();
  }

  // ---------- skipping ----------
  function modeOf(segment) {
    const { mode } = CATEGORIES[segment.category];
    return mode === 'auto' && SETTINGS.manualSkipIfLabelled && state.labelled ? 'manual' : mode;
  }

  function endOf(segment) {
    return Number.isFinite(video.duration) ? Math.min(segment.end, video.duration) : segment.end;
  }

  function seek(time) {
    // The player's own seek also works while the video is still loading.
    const player = getPlayer();
    if (player?.seekTo) player.seekTo(time, true);
    else video.currentTime = time;
  }

  function handleHighlight() {
    const poi = state.highlight;
    if (!poi || !video) return;
    const go = () => { report(poi); seek(poi.start); };
    const params = new URLSearchParams(location.search);
    const startsElsewhere = params.has('t') || params.has('start');
    if (adShowing()) state.started = null;
    if (CATEGORIES.poi_highlight.mode === 'show' || adShowing()) return;
    if (video.paused || video.readyState < 3) return;
    // Wait for a moment of real playback, so the jump does not collide with a pre-roll ad.
    state.started ??= { at: Date.now(), time: video.currentTime };
    if (Date.now() - state.started.at < 1500) return; // refresh() tries again
    state.highlight = null;
    if (video.currentTime >= poi.start - 1) return;
    if (CATEGORIES.poi_highlight.mode === 'auto' && !startsElsewhere && state.started.time < 10) {
      const from = video.currentTime;
      go();
      notice('Jumped to highlight', 'Undo', () => {
        seek(from);
      });
    } else {
      notice('This video has a highlight', 'Jump', go);
    }
  }

  function unmute() {
    if (mutedBy && video) video.muted = false;
    mutedBy = null;
  }

  function skip(segment) {
    const from = segment.start;
    let to = endOf(segment);
    const skipped = [segment];
    // Join segments that overlap or directly follow, so there is only one jump.
    for (const next of state.segments) {
      if (next.actionType === 'skip' && modeOf(next) === 'auto' && !state.ignored.has(next.UUID)
        && next.start > from && next.start <= to + 0.1 && endOf(next) > to) {
        to = endOf(next);
        skipped.push(next);
      }
    }
    seek(to);
    skipped.forEach(report);
    const names = [...new Set(skipped.map(s => CATEGORIES[s.category].name))].join(' + ');
    notice(`Skipped: ${names}`, 'Undo', () => {
      skipped.forEach(s => state.ignored.add(s.UUID));
      seek(from);
      video.play();
    });
  }

  function tick() {
    clearTimeout(timer);
    if (!video || !state.id || adShowing()) return;
    const now = video.currentTime;
    showCurrent(now);
    if (video.paused || video.seeking) return;

    const inside = s => now >= s.start - 0.02 && now < endOf(s) - 0.1;
    const usable = state.segments.filter(s => s.actionType !== 'chapter' && !state.ignored.has(s.UUID));

    const mute = usable.find(s => s.actionType === 'mute' && modeOf(s) === 'auto' && inside(s));
    if (mute && !mutedBy && !video.muted) {
      video.muted = true;
      mutedBy = mute.UUID;
      report(mute);
      notice(`Muted: ${CATEGORIES[mute.category].name}`, 'Unmute', () => {
        state.ignored.add(mute.UUID);
        unmute();
      });
    } else if (!mute) {
      unmute();
    }

    const active = usable.find(s => s.actionType === 'skip' && modeOf(s) === 'auto' && inside(s));
    if (active) return skip(active);

    const manual = usable.find(s => s.actionType === 'skip' && modeOf(s) === 'manual' && inside(s));
    if (manual && offered !== manual.UUID) {
      notice(CATEGORIES[manual.category].name, 'Skip', () => { report(manual); seek(endOf(manual)); });
    }
    offered = manual?.UUID ?? null;

    // timeupdate only fires about four times a second, so time the next start exactly.
    const next = usable.find(s => s.start > now);
    if (next) {
      const wait = (next.start - now) / video.playbackRate * 1000;
      if (wait < 2000) timer = setTimeout(tick, wait);
    }
  }

  // ---------- interface ----------
  const css = `
    .sbx-bar { position: absolute; inset: 0; pointer-events: none; z-index: 40; }
    .sbx-bar > span { position: absolute; top: 0; height: 100%; min-width: 2px; opacity: .75; }
    .sbx-bar > .sbx-mark { width: 2px; opacity: 1; }
    .sbx-bar > .sbx-poi { width: 4px; opacity: 1; }
    .sbx-current { margin-left: 8px; }
    .sbx-notice { position: absolute; right: 16px; bottom: 80px; z-index: 70; display: flex; gap: 12px;
      align-items: center; padding: 8px 12px; border-radius: 8px; background: rgba(28,28,28,.92);
      color: #fff; font: 13px/1.4 Roboto, Arial, sans-serif; }
    .sbx-notice button { border: 0; background: none; color: #fff; font: inherit; font-weight: 700;
      cursor: pointer; padding: 2px 4px; }
    .sbx-label { display: inline-block; border-radius: 4px; padding: 2px 6px; font: 700 12px/1.4 Roboto, Arial, sans-serif; }
    .sbx-title { margin-right: 8px; vertical-align: middle; }
    .sbx-thumb { position: absolute; top: 6px; left: 6px; z-index: 5; pointer-events: none; }
  `;
  const style = el('style');
  style.textContent = css;
  document.head.append(style);

  function clearUI() {
    clearTimeout(noticeTimer);
    offered = null;
    document.querySelectorAll('.sbx-bar, .sbx-current, .sbx-notice, .sbx-title').forEach(n => n.remove());
  }

  function notice(text, action, onClick) {
    const player = getPlayer();
    if (!player) return;
    document.querySelector('.sbx-notice')?.remove();
    clearTimeout(noticeTimer);
    const box = el('div', 'sbx-notice');
    const button = el('button', '', action);
    button.addEventListener('click', event => {
      event.stopPropagation();
      box.remove();
      onClick();
    });
    box.append(el('span', '', text), button);
    player.append(box);
    noticeTimer = setTimeout(() => box.remove(), SETTINGS.noticeSeconds * 1000);
  }

  function makeLabel(category, className) {
    const { color, name } = CATEGORIES[category];
    const label = el('span', `sbx-label ${className}`, name);
    label.style.background = color;
    label.style.color = category === 'exclusive_access' ? '#fff' : '#000';
    return label;
  }

  function showVideoLabel(category, id, tries = 0) {
    if (state.id !== id || !CATEGORIES[category]) return;
    const title = document.querySelector('ytd-watch-metadata #title h1');
    if (!title) {
      if (tries < 40) setTimeout(showVideoLabel, 500, category, id, tries + 1);
      return;
    }
    document.querySelector('.sbx-title')?.remove();
    const label = makeLabel(category, 'sbx-title');
    label.title = 'SponsorBlock: this label applies to the entire video';
    title.prepend(label);
  }

  function showCurrent(now) {
    if (!SETTINGS.showCurrentSegment) return;
    const current = state.segments
      .filter(s => now >= s.start && now < s.end)
      .sort((a, b) => (a.end - a.start) - (b.end - b.start))[0];
    const text = current ? `• ${current.description || CATEGORIES[current.category].name}` : '';
    let node = document.querySelector('.sbx-current');
    if (!node) {
      const player = getPlayer();
      const time = text && (player?.querySelector('.ytp-time-contents') ?? player?.querySelector('.ytp-time-display'));
      if (!time) return;
      node = el('span', 'sbx-current');
      time.append(node);
    }
    if (node.textContent !== text) node.textContent = text;
  }

  function drawBar() {
    if (!video || adShowing() || !Number.isFinite(video.duration) || !video.duration) return;
    const drawn = document.querySelector('.sbx-bar');
    if (drawn && state.drawnFor === video.duration) return;
    drawn?.remove();
    const poi = state.poi;
    if (!state.segments.length && !poi) return;
    const host = getPlayer()?.querySelector('.ytp-progress-bar')
      ?? document.querySelector('ytmusic-player-bar #progress-bar #progressContainer');
    if (!host) return;

    const percent = time => `${Math.min(100, time / video.duration * 100)}%`;
    const bar = el('div', 'sbx-bar');
    for (const segment of state.segments) {
      const part = el('span', segment.actionType === 'chapter' ? 'sbx-mark' : '');
      part.style.left = percent(segment.start);
      part.style.background = CATEGORIES[segment.category].color;
      if (segment.actionType !== 'chapter') part.style.width = percent(segment.end - segment.start);
      bar.append(part);
    }
    if (poi) {
      const part = el('span', 'sbx-poi');
      part.style.left = percent(poi.start);
      part.style.background = CATEGORIES.poi_highlight.color;
      bar.append(part);
    }
    host.append(bar);
    state.drawnFor = video.duration;
  }

  // ---------- thumbnail labels ----------
  const labelCache = new Map(); // hash prefix -> promise of Map(video id -> category)
  const queue = [];
  let running = 0;

  function limited(task) {
    return new Promise((resolve, reject) => {
      queue.push(() => task().then(resolve, reject));
      pump();
    });
  }
  function pump() {
    while (running < 4 && queue.length) {
      running++;
      queue.shift()().finally(() => { running--; pump(); });
    }
  }

  async function labelFor(id) {
    const prefix = await hashPrefix(id);
    if (!labelCache.has(prefix)) {
      labelCache.set(prefix, limited(() => getJSON(`/videoLabels/${prefix}`))
        .then(list => new Map(list.map(v => [v.videoID, v.segments?.[0]?.category])))
        .catch(() => { labelCache.delete(prefix); return new Map(); }));
    }
    return (await labelCache.get(prefix)).get(id);
  }

  const visible = new IntersectionObserver(entries => {
    for (const { isIntersecting, target } of entries) {
      if (!isIntersecting) continue;
      visible.unobserve(target);
      const id = target.dataset.sbxId;
      labelFor(id).then(category => {
        if (target.dataset.sbxId !== id || !enabled.includes(category)) return;
        if (getComputedStyle(target).position === 'static') target.style.position = 'relative';
        target.append(makeLabel(category, 'sbx-thumb'));
      });
    }
  });

  function scanThumbnails() {
    for (const link of document.querySelectorAll('a[href*="/watch?v="], a[href^="/shorts/"]')) {
      if (!link.querySelector('img, yt-image, yt-thumbnail-view-model')) continue;
      if (link.closest('ytd-macro-markers-list-item-renderer')) continue; // chapter previews
      const id = idFromUrl(link.href);
      if (!id || link.dataset.sbxId === id) continue; // YouTube reuses links for other videos
      link.dataset.sbxId = id;
      link.querySelector('.sbx-thumb')?.remove();
      visible.unobserve(link);
      visible.observe(link);
    }
  }

  // ---------- main loop ----------
  function refresh() {
    if (document.querySelector('#previewbar')) { // the real extension is running
      clearInterval(loop);
      clearTimeout(timer);
      unmute();
      clearUI();
      video?.removeEventListener('timeupdate', tick);
      console.info('[SponsorBlock script] The SponsorBlock extension is active, so this script stopped.');
      return;
    }
    const found = getPlayer()?.querySelector('video') ?? null;
    if (found !== video) {
      for (const name of ['timeupdate', 'playing', 'seeked', 'ratechange']) {
        video?.removeEventListener(name, tick);
        found?.addEventListener(name, tick);
      }
      video = found;
    }
    const id = currentId();
    if (id !== state.id) load(id);
    if (state.highlight) handleHighlight();
    drawBar();
    if (SETTINGS.showThumbnailLabels) scanThumbnails();
  }

  const loop = setInterval(refresh, 1000);
  document.addEventListener('yt-navigate-finish', refresh);
  refresh();
})();
