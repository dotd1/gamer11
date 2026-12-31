function themeCss(g) {
    const light = g('themeMode') === 'light';
    const root = light ? 'html:not([dark])' : 'html[dark]';
    const scope = light ? 'html:not([dark]),html:not([dark]) [light]' : 'html[dark],html[dark] [dark]';
    const fg = (p) => `color-mix(in srgb,var(--yte-fg) ${p}%,transparent)`;
    const bg = (p) => `color-mix(in srgb,var(--yte-bg) ${p}%,transparent)`;
    const ln = (p) => `color-mix(in srgb,var(--yte-ln) ${p}%,transparent)`;
    const B = 'var(--yte-bg)', S1 = 'var(--yte-s1)', S2 = 'var(--yte-s2)', F = 'var(--yte-fg)', AC = 'var(--yte-ac)', LN = 'var(--yte-ln)', GR = 'var(--yte-gr)';
    const searchBg = 'color-mix(in srgb,var(--yte-bg) 96%,var(--yte-fg))';
    const vars = {
        // palette
        '--yte-bg': g('ytBg'), '--yte-s1': g('ytSurface'), '--yte-s2': g('ytSurface2'), '--yte-fg': g('ytText'),
        '--yte-ac': g('ytAccent'), '--yte-ln': g('ytLink'), '--yte-ye': g('ytYellow'), '--yte-gr': g('ytGreen'),
        // classic --yt-spec-* variables
        '--yt-spec-base-background': B, '--yt-spec-raised-background': S1, '--yt-spec-menu-background': S1,
        '--yt-spec-inverted-background': F, '--yt-spec-additive-background': fg(10), '--yt-spec-outline': fg(20),
        '--yt-spec-text-primary': F, '--yt-spec-text-secondary': fg(70), '--yt-spec-text-disabled': fg(50),
        '--yt-spec-text-primary-inverse': B, '--yt-spec-call-to-action': LN, '--yt-spec-call-to-action-inverse': LN,
        '--yt-spec-suggested-action': ln(25), '--yt-spec-icon-active-other': F, '--yt-spec-icon-inactive': fg(70),
        '--yt-spec-icon-disabled': fg(30), '--yt-spec-badge-chip-background': fg(10), '--yt-spec-button-chip-background-hover': fg(20),
        '--yt-spec-touch-response': F, '--yt-spec-10-percent-layer': fg(10), '--yt-spec-general-background-a': B,
        '--yt-spec-general-background-b': B, '--yt-spec-general-background-c': S1, '--yt-spec-brand-background-solid': B,
        '--yt-spec-brand-background-primary': bg(80), '--yt-spec-brand-background-secondary': S1, '--yt-spec-brand-icon-active': AC,
        '--yt-spec-brand-icon-inactive': fg(70), '--yt-spec-brand-button-background': AC, '--yt-spec-brand-link-text': LN,
        '--yt-spec-static-brand-red': AC, '--yt-spec-error-indicator': AC, '--yt-spec-themed-blue': LN, '--yt-spec-themed-green': GR,
        '--yt-spec-wordmark-text': F, '--yt-spec-frosted-glass-desktop': bg(80), '--yt-frosted-glass-desktop': bg(80),
        '--yt-spec-mono-filled-hover': fg(90), '--yt-spec-mono-tonal-hover': fg(20), '--yt-spec-snackbar-background': S2,
        '--yt-spec-static-overlay-background-brand': AC, '--iron-icon-fill-color': F,
        // search box
        '--ytd-searchbox-background': searchBg, '--ytd-searchbox-border-color': fg(20), '--ytd-searchbox-text-color': F,
        '--ytd-searchbox-legacy-border-color': fg(20), '--ytd-searchbox-legacy-button-color': S1,
        '--ytd-searchbox-legacy-button-border-color': fg(20), '--ytd-searchbox-legacy-button-hover-color': S2,
        '--ytd-searchbox-legacy-button-focus-color': S2,
        // newer --yt-sys-color-baseline--* variables
        '--yt-sys-color-baseline--base-background': B, '--yt-sys-color-baseline--raised-background': S1,
        '--yt-sys-color-baseline--menu-background': S1, '--yt-sys-color-baseline--additive-background': fg(10),
        '--yt-sys-color-baseline--text-primary': F, '--yt-sys-color-baseline--text-secondary': fg(70),
        '--yt-sys-color-baseline--text-disabled': fg(50), '--yt-sys-color-baseline--text-primary-inverse': B,
        '--yt-sys-color-baseline--inverted-background': F, '--yt-sys-color-baseline--call-to-action': LN,
        '--yt-sys-color-baseline--suggested-action': ln(25), '--yt-sys-color-baseline--outline': fg(20),
        '--yt-sys-color-baseline--outline-opaque': fg(20), '--yt-sys-color-baseline--mono-filled-hover': fg(90),
        '--yt-sys-color-baseline--wordmark-text': F, '--yt-sys-color-baseline--frosted-glass-desktop': bg(80),
        '--yt-sys-color-baseline--overlay-background-brand': AC, '--yt-sys-color-baseline--static-brand-red': AC,
        '--yt-sys-color-baseline--themed-blue': LN, '--yt-sys-color-baseline--themed-green': GR,
        '--yt-sys-color-baseline--error-indicator': AC,
        // tab layout underline follows the accent unless set in the extension section
        '--tyt-tab-bar-color-1': g('tabAccent') || AC, '--tyt-tab-bar-color-2': g('tabAccent') || AC
    };
    // YouTube's hashed v2 tokens (read from its stylesheets). Known page-background tokens are a
    // fallback for the very first load, before the stylesheets have been read once.
    const tokens = (YtTokens.data && YtTokens.data[light ? 'light' : 'dark']) || {};
    const tokenVals = Object.assign(light
        ? { '--t3e41d7b17b187f69': '#fff', '--t6216186c28b3834b': '#fff' }
        : { '--t3e41d7b17b187f69': '#0f0f0f', '--t6216186c28b3834b': '#0f0f0f' }, tokens);
    for (const name in tokenVals) {
        const mapped = mapTokenValue(tokenVals[name], light);
        if (mapped && !(name in vars)) vars[name] = mapped;
    }
    const decl = Object.keys(vars).map((k) => `${k}:${vars[k]}!important`).join(';');
    const played = 'linear-gradient(to right,var(--yte-ac) 80%,color-mix(in srgb,var(--yte-ac) 70%,#fff))';
    return `${scope}{${decl}}
${root},${root} body{background-color:var(--yte-bg)!important;scrollbar-color:${fg(40)} var(--yte-bg)}
${root} ytd-app:not([is-shorts-page]),${root} #guide-skeleton,${root} #home-chips{background-color:var(--yte-bg)!important}
${root} #home-container-skeleton,${root} #watch-page-skeleton,${root} ytd-masthead.shell{background-color:var(--yte-bg)!important}
${root} .skeleton-bg-color,${root} .masthead-skeleton-icon{background-color:${fg(13)}!important}
${root} [fill="red"],${root} [fill="#F00"],${root} [fill="#FF0000"],${root} [fill="#f03"],${root} [fill="#FF0033"]{fill:var(--yte-ac)}
${root} .ytSearchboxComponentHost,${root} .ytSuggestionComponentText{color:var(--yte-fg)}
${root} .ytSearchboxComponentInputBox,${root} .ytSearchboxComponentInputBoxDark{background-color:${searchBg};border-color:${fg(20)};box-shadow:none}
${root} .ytSearchboxComponentInputBox.ytSearchboxComponentInputBoxHasFocus,${root} .ytSearchboxComponentInputBoxDark.ytSearchboxComponentInputBoxHasFocus{border-color:var(--yte-ln)!important}
${root} .ytSearchboxComponentSearchButton,${root} .ytSearchboxComponentSearchButtonDark{background-color:var(--yte-s1)!important;border-color:${fg(20)}!important}
${root} .ytSuggestionComponentSuggestionHover:hover{background-color:${fg(10)}}
${root} .ytChipShapeActive{background-color:var(--yte-fg);color:var(--yte-bg)}
${root} .ytChipShapeInactive{background-color:${fg(10)};color:var(--yte-fg)}
${root} .ytSpecIconBadgeShapeTypeNotification .ytSpecIconBadgeShapeBadge,${root} .yt-spec-icon-badge-shape--type-notification .yt-spec-icon-badge-shape__badge{background-color:var(--yte-ac);color:var(--yte-fg)}
${root} .ytBadgeShapeLive{background-color:var(--yte-ac);color:var(--yte-fg)}
${root} .ytp-play-progress,${root} .ytProgressBarLineProgressBarPlayed{background:${played}}
${root} .ytp-scrubber-button,${root} .ytProgressBarPlayheadProgressBarPlayheadDot{background-color:var(--yte-ac)}
${root} .ad-interrupting .ytp-play-progress.ytp-swatch-background-color,${root} .ytp-ad-persistent-progress-bar{background:var(--yte-ye)}
${root} .ytp-settings-button.ytp-hd-quality-badge::after,${root} .ytp-settings-button.ytp-4k-quality-badge::after,${root} .ytp-settings-button.ytp-8k-quality-badge::after{background-color:var(--yte-ac)}
${root} .ytp-menuitem[aria-checked="true"] .ytp-menuitem-toggle-checkbox{background:var(--yte-ac)}
${root} .ytp-swatch-color-white{color:var(--yte-ac)}
${root} yt-page-navigation-progress #progress,${root} .yt-page-navigation-progress,${root} #progress.ytd-thumbnail-overlay-resume-playback-renderer,${root} .ytThumbnailOverlayProgressBarHostWatchedProgressBarSegment{background:${played}!important}`;
}

// Home / subscriptions / channel grid. YouTube writes items-per-row inline on ytd-rich-grid-renderer
// from the window width, so the values need !important to win.
function gridCss(g) {
    const t = g('gridTitle'), m = g('gridMeta'), tl = Math.round(t * 1.36), ml = Math.round(m * 1.4);
    return `ytd-rich-grid-row,#contents.ytd-rich-grid-row{display:contents!important}
ytd-rich-grid-renderer,html{--ytd-rich-grid-items-per-row:${g('gridItems')}!important;--ytd-rich-grid-posts-per-row:${g('gridPosts')}!important;--ytd-rich-grid-slim-items-per-row:${g('gridShorts')}!important;--ytd-rich-grid-game-cards-per-row:${g('gridShorts')}!important;--ytd-rich-grid-item-margin:${g('gridGap')}px!important;--ytd-rich-grid-item-max-width:${g('gridMaxW')}px!important;--ytd-rich-grid-item-min-width:0px!important}
ytd-rich-item-renderer[rendered-from-rich-grid][is-in-first-column]{margin-left:calc(var(--ytd-rich-grid-item-margin)/2)}
#video-title.ytd-rich-grid-media,#video-title.ytd-rich-grid-slim-media,ytd-rich-item-renderer .ytLockupMetadataViewModelTitle{font-size:${t}px!important;line-height:${tl}px!important;max-height:none!important}
#metadata-line.ytd-video-meta-block,ytd-rich-item-renderer .ytContentMetadataViewModelMetadataText{font-size:${m}px!important;line-height:${ml}px!important;max-height:none!important}
ytd-video-renderer[use-bigger-thumbs][bigger-thumbs-style="BIG"] ytd-thumbnail.ytd-video-renderer,#avatar-section.ytd-channel-renderer,ytd-radio-renderer[use-bigger-thumbs][bigger-thumbs-style="BIG"] ytd-playlist-thumbnail.ytd-radio-renderer,ytd-playlist-renderer[use-bigger-thumbs][bigger-thumbs-style="BIG"] ytd-playlist-thumbnail.ytd-playlist-renderer,ytd-search a.ytLockupViewModelContentImage{max-width:${g('searchThumb')}px!important}`;
}
