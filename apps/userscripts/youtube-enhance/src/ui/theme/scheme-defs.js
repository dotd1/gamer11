/* ================= style scheme (Styles tab) =================
 * 1. YouTube theme: a small palette (background, surfaces, text, accent, link, yellow, green)
 *    mapped onto YouTube's own color variables + a few component rules. Default: Gruvbox dark.
 * 2. Square corners: border-radius 0 on everything (from "Unround Everything Everywhere", CC0).
 * 3. Extension look: toolbox squares, popups, speed button, on-video messages. Follows the
 *    YouTube palette unless a value is set by hand.
 * YouTube theme + square corners go into adopted stylesheets: parsed once, and they cascade
 * after every <style>/<link> of the page (same placement Stylus uses).
 *
 * Copy / paste format: one line of JSON, only the values that differ from the default, e.g.
 *   {"yteScheme":1,"themeMode":"dark","ytBg":"#2e3440","squareCorners":false,"toolSize":30}
 * Missing keys = default, unknown keys are ignored, bad values are dropped.
 */

const STYLE_DEFS = [
    { g: 'YouTube theme', k: 'themeOn', t: 'bool', d: true, l: 'Recolor YouTube', s: 'Applies the palette below to YouTube itself.' },
    { g: 'YouTube theme', k: 'themeMode', t: 'sel', opts: ['dark', 'light'], d: 'dark', dep: 'themeOn', l: 'Used in YouTube’s', s: 'The palette is applied while YouTube is in this mode (dark or light).' },
    { g: 'YouTube theme', k: 'ytBg', t: 'color', d: '#1d2021', dep: 'themeOn', l: 'Background' },
    { g: 'YouTube theme', k: 'ytSurface', t: 'color', d: '#2d3133', dep: 'themeOn', l: 'Menus, cards, buttons' },
    { g: 'YouTube theme', k: 'ytSurface2', t: 'color', d: '#323739', dep: 'themeOn', l: 'Tooltips, raised surfaces' },
    { g: 'YouTube theme', k: 'ytText', t: 'color', d: '#fbf1c7', dep: 'themeOn', l: 'Text and icons' },
    { g: 'YouTube theme', k: 'ytAccent', t: 'color', d: '#cc241d', dep: 'themeOn', l: 'Accent (progress bar, logo, badges)' },
    { g: 'YouTube theme', k: 'ytLink', t: 'color', d: '#458588', dep: 'themeOn', l: 'Links and action buttons' },
    { g: 'YouTube theme', k: 'ytYellow', t: 'color', d: '#fabd2f', dep: 'themeOn', l: 'Ad progress, highlights' },
    { g: 'YouTube theme', k: 'ytGreen', t: 'color', d: '#98971a', dep: 'themeOn', l: 'Green accents' },

    { g: 'Shape', k: 'squareCorners', t: 'bool', d: true, l: 'Square corners everywhere', s: 'No rounded corners on YouTube or this script. Radio buttons stay round.' },

    // defaults = the "Youtube Layout Fix" block of the old All-in-One script
    { g: 'Home page grid', k: 'gridOn', t: 'bool', d: true, l: 'Custom video grid', s: 'Home, Subscriptions and channel pages use the sizes below instead of YouTube’s.' },
    { g: 'Home page grid', k: 'gridItems', t: 'range', min: 1, max: 10, d: 5, u: '', dep: 'gridOn', l: 'Videos per row', s: 'Fewer per row = bigger thumbnails.' },
    { g: 'Home page grid', k: 'gridMaxW', t: 'range', min: 200, max: 1200, d: 500, u: 'px', dep: 'gridOn', l: 'Largest card width', s: 'Cards never grow wider than this, even with few per row.' },
    { g: 'Home page grid', k: 'gridGap', t: 'range', min: 0, max: 40, d: 16, u: 'px', dep: 'gridOn', l: 'Space between cards' },
    { g: 'Home page grid', k: 'gridShorts', t: 'range', min: 2, max: 12, d: 6, u: '', dep: 'gridOn', l: 'Shorts per row' },
    { g: 'Home page grid', k: 'gridPosts', t: 'range', min: 1, max: 8, d: 4, u: '', dep: 'gridOn', l: 'Posts per row' },
    { g: 'Home page grid', k: 'gridTitle', t: 'range', min: 10, max: 28, d: 19, u: 'px', dep: 'gridOn', l: 'Title text size' },
    { g: 'Home page grid', k: 'gridMeta', t: 'range', min: 10, max: 24, d: 17, u: 'px', dep: 'gridOn', l: 'Channel / views text size' },
    { g: 'Home page grid', k: 'searchThumb', t: 'range', min: 160, max: 800, d: 500, u: 'px', dep: 'gridOn', l: 'Search result thumbnail width (max)' },

    { g: 'Toolbox squares', x: 1, k: 'extFollowTheme', t: 'bool', d: true, l: 'Follow the YouTube theme', s: 'Colors below come from the palette unless you set them.' },
    { g: 'Toolbox squares', x: 1, k: 'toolBg', t: 'color', d: '#f4f4f4', l: 'Square color' },
    { g: 'Toolbox squares', x: 1, k: 'toolHover', t: 'color', d: '#dcdcdc', l: 'Square hover color' },
    { g: 'Toolbox squares', x: 1, k: 'toolIcon', t: 'color', d: '#000000', l: 'Icon color' },
    { g: 'Toolbox squares', x: 1, k: 'toolSize', t: 'range', min: 20, max: 44, d: 25, u: 'px', l: 'Square size' },
    { g: 'Toolbox squares', x: 1, k: 'toolRadius', t: 'range', min: 0, max: 22, d: 5, u: 'px', l: 'Corner radius (when not square)' },
    { g: 'Toolbox squares', x: 1, k: 'toolGap', t: 'range', min: 2, max: 20, d: 8, u: 'px', l: 'Space between squares' },
    { g: 'Toolbox squares', x: 1, k: 'toolCols', t: 'range', min: 1, max: 5, d: 5, u: '', l: 'Squares per row' },

    { g: 'Popups', x: 1, k: 'popupBg', t: 'color', d: '#000000', l: 'Popup background' },
    { g: 'Popups', x: 1, k: 'popupAlpha', t: 'range', min: 0, max: 100, d: 40, u: '%', l: 'Popup opacity' },
    { g: 'Popups', x: 1, k: 'popupRadius', t: 'range', min: 0, max: 20, d: 8, u: 'px', l: 'Popup corner radius (when not square)' },

    { g: 'Player buttons', x: 1, k: 'btnIcon', t: 'color', d: '#ffffff', l: 'Toolbox button icon' },
    { g: 'Player buttons', x: 1, k: 'speedText', t: 'color', d: null, show: '#eeeeee', l: 'Speed button text' },
    { g: 'Player buttons', x: 1, k: 'speedActive', t: 'color', d: '#ff0000', l: 'Speed hover / selected' },

    { g: 'On-video messages', x: 1, k: 'tipsColor', t: 'color', d: '#738ce6', l: 'Text color' },
    { g: 'On-video messages', x: 1, k: 'tipsOutline', t: 'color', d: '#000000', l: 'Outline color' },
    { g: 'On-video messages', x: 1, k: 'tipsSize', t: 'range', min: 10, max: 32, d: 16, u: 'px', l: 'Text size' },

    { g: 'Accents', x: 1, k: 'accent', t: 'color', d: '#738ce6', l: 'Settings panel accent' },
    { g: 'Accents', x: 1, k: 'tabAccent', t: 'color', d: null, show: '#ff4533', l: 'Watch-page tab underline' }
];
const STYLE_MAP = Object.create(null);
for (const def of STYLE_DEFS) STYLE_MAP[def.k] = def;
const THEME_KEYS = ['themeMode', 'ytBg', 'ytSurface', 'ytSurface2', 'ytText', 'ytAccent', 'ytLink', 'ytYellow', 'ytGreen'];

// extension value -> palette value it follows while "Follow the YouTube theme" is on
const FOLLOW = {
    toolBg: 'ytSurface2', toolHover: 'ytLink', toolIcon: 'ytText', popupBg: 'ytBg', speedActive: 'ytAccent',
    tipsColor: 'ytText', tipsOutline: 'ytBg', accent: 'ytAccent', tabAccent: 'ytAccent'
};

const THEME_PRESETS = {
    'Gruvbox dark': { themeMode: 'dark', ytBg: '#1d2021', ytSurface: '#2d3133', ytSurface2: '#323739', ytText: '#fbf1c7', ytAccent: '#cc241d', ytLink: '#458588', ytYellow: '#fabd2f', ytGreen: '#98971a' },
    'Gruvbox light': { themeMode: 'light', ytBg: '#fbf1c7', ytSurface: '#f2e5bc', ytSurface2: '#ebdbb2', ytText: '#3c3836', ytAccent: '#9d0006', ytLink: '#076678', ytYellow: '#b57614', ytGreen: '#79740e' },
    'Nord': { themeMode: 'dark', ytBg: '#2e3440', ytSurface: '#3b4252', ytSurface2: '#434c5e', ytText: '#eceff4', ytAccent: '#bf616a', ytLink: '#88c0d0', ytYellow: '#ebcb8b', ytGreen: '#a3be8c' },
    'Catppuccin Mocha': { themeMode: 'dark', ytBg: '#1e1e2e', ytSurface: '#313244', ytSurface2: '#45475a', ytText: '#cdd6f4', ytAccent: '#f38ba8', ytLink: '#89b4fa', ytYellow: '#f9e2af', ytGreen: '#a6e3a1' },
    'OLED black': { themeMode: 'dark', ytBg: '#000000', ytSurface: '#121212', ytSurface2: '#1e1e1e', ytText: '#e8e8e8', ytAccent: '#ff0033', ytLink: '#3ea6ff', ytYellow: '#ffd600', ytGreen: '#2ba640' }
};
const SCHEME_PRESETS = {   // extension look only
    'Follow theme': {},
    'Light squares': { extFollowTheme: false },
    'Dark': { extFollowTheme: false, toolBg: '#272727', toolHover: '#3f3f3f', toolIcon: '#f1f1f1', popupBg: '#0f0f0f', popupAlpha: 85, tipsColor: '#f1f1f1' },
    'Big': { toolSize: 36, toolGap: 10, toolCols: 3, popupAlpha: 70 }
};

// Unround Everything Everywhere 1.10.3 (myfonj, CC0) - YouTube-relevant rules.
// The id chain gives it a specificity nothing on the page can beat; radios keep their circle.
// (The original's :has()-based whitelist entries are left out: they re-check on every DOM change.)
const UNROUND_CSS = `
*:not(#u#n#r#o#u#n#d):not(input[type="radio" i],[role="radio" i],input[type="radio" i] + label,[class*="radio" i]),
*:not(#u#n#r#o#u#n#d):not(input[type="radio" i],[role="radio" i],input[type="radio" i] + label,[class*="radio" i])::before,
*:not(#u#n#r#o#u#n#d):not(input[type="radio" i],[role="radio" i],input[type="radio" i] + label,[class*="radio" i])::after{border-radius:0!important}
@media (forced-colors: active){meter:not(#u#n#r#o#u#n#d#forced-coloUrs){border-radius:revert!important}}
label input[type="checkbox" i] + svg rect[rx]{rx:0!important}
label input[type="checkbox" i] + svg rect[ry]{ry:0!important}
svg rect{rx:0!important;ry:0!important}`;
