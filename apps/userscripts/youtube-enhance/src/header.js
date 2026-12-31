// ==UserScript==
// @name         YouTube Enhance+ (h5player + Optimizer + CPU Tamer)
// @version      5.4.0
// @description  YouTube script merge with the best of both worlds. Credits: CY Fung (h5player); Feiyt / Thalrien.vx / CY Fung (YouTube Improvements); CY Fung (CPU Tamer); tglagcs / Diforz (Open YouTube Optimizer).
// @author       CY Fung (h5player, CPU Tamer), Feiyt / Thalrien.vx (YouTube Improvements), tglagcs / Diforz (Open YouTube Optimizer); merged rework
// @namespace    https://greasyfork.org/users/371179
// @icon         https://www.youtube.com/favicon.ico
// @license      MIT
// @match        https://www.youtube.com/*
// @match        https://m.youtube.com/*
// @match        https://music.youtube.com/*
// @match        https://www.youtube-nocookie.com/embed/*
// @exclude      /^https?://\S+\.(txt|png|jpg|jpeg|gif|xml|svg|manifest|log|ini)[^\/]*$/
// @run-at       document-start
// @grant        GM_getValue
// @grant        GM_setValue
// @grant        GM_addElement
// @grant        GM_registerMenuCommand
// @grant        unsafeWindow
// ==/UserScript==

/*
 * Merged from three MIT-licensed scripts:
 *   - YouTube Enhance (h5player + Improvements) 4.0.0
 *   - YouTube CPU Tamer by AnimationFrame (Copyright 2021-2025 CY Fung, MIT) - removed in 5.4.0, see README.md
 *   - Open YouTube Optimizer 3.1.1                      (github.com/tglagcs, github.com/Diforz, MIT)
 * Plus, as page patches: Unhold YouTube Resource Locks 2026.05.09.0 and
 * YouTube RM3 - Reduce Memory Usage by Reusing Components 0.1.0020 (both Copyright CY Fung, MIT).
 * No @updateURL / @downloadURL on purpose: an update of any of the originals must not overwrite this file.
 */


/*!
 * YouTube Improvements – Layout & Video Enhancer
 * Copyright (c) 2024 - 2026, Feiyt. MIT License.
 * Project: https://github.com/Feiyt/youtube-improvements-layout-video-enhancer
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in
 * all copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 * SOFTWARE.
 *
 * HTML5 Video Player Enhance (h5player) by CY Fung — YouTube-only rework.
 */


/*
 * Keys (only while the mouse is over a player, focus is inside it, or it is fullscreen):
 *   Z / X / C          speed: toggle 1x <-> last speed / -0.1 / +0.1   (C replaces YouTube's caption toggle)
 *   ArrowUp / Down     volume +1% / -1% (through YouTube's own volume API; not on /shorts)
 *   Shift + wheel      volume +5% / -5% over the player
 *   E / W              brightness + / -          \
 *   H / G              contrast + / -             |  remembered across videos and reloads
 *   U / Y              saturation + / -           |  (Settings -> Player -> "Remember picture")
 *   Q                  reset filters              |
 *   Shift + X / C / Z  zoom out / in / reset      |
 *   Shift + Arrows     pan video                 /
 *   S                  rotate 90 degrees (per video, not remembered)
 *   N                  picture-in-picture
 *   Enter              fullscreen (only when the player/page itself is focused, not a button or link)
 *   Shift + R          jump to last saved position of this video
 *   Shift + F          choose unsharpen mask
 *   Shift + `          enable / disable the key shortcuts
 * Everything else (Space, K, J, L, F, M, T, I, 0-9, Left/Right, media keys...) is left to YouTube.
 * Settings: userscript manager menu -> "⚙ Settings", or the toolbox button in the player.
 */
