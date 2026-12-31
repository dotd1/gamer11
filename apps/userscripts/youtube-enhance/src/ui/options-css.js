function buildOptionsCss(o) {
    const r = [];
    const hide = (list) => list.join(',\n') + '{display:none!important}';

    // Animations / transitions are made instant (0.001 ms), NOT removed: the start/end events still
    // fire, and YouTube waits for them. With "animation:none" the mini player never got its
    // animationend after the fade-out and stayed on screen as an empty box; the tab layout also
    // detects the related list through an animation. Infinite loops (spinners) run once.
    if (o.disableAnimations) {
        r.push(`html{scroll-behavior:auto!important}
:where(ytd-app,ytm-app,ytd-popup-container,tp-yt-iron-dropdown) :where(*):not(.html5-video-player):not(.html5-video-player *){animation-duration:.001ms!important;animation-delay:0s!important;animation-iteration-count:1!important}
html[tabview-loaded=icp] #related.ytd-watch-flexy{animation:relatedElementProvided 1ms linear 0s 1 normal forwards!important}
html[tabview-loaded=icp] #right-tabs #related.ytd-watch-flexy,html[tabview-loaded=icp] [hidden] #related.ytd-watch-flexy{animation:none!important}`);
    }
    if (o.disableTransitions) {
        r.push(':where(ytd-app,ytm-app,ytd-popup-container,tp-yt-iron-dropdown) :where(*):not(.html5-video-player):not(.html5-video-player *){transition-duration:.001ms!important;transition-delay:0s!important}');
    }
    if (o.noViewTransitions) {
        // backup for transitions started before the page patch (or by code that kept the original)
        r.push('::view-transition-group(*),::view-transition-image-pair(*),::view-transition-old(*),::view-transition-new(*){animation:none!important}::view-transition-old(*){display:none!important}');
    }
    if (o.hideEmptyMiniplayer) {
        // a mini player box with no player inside it (left over after going back to a watch page)
        r.push('.ytdMiniplayerComponentVisible:not(:has(.html5-video-player)),ytd-miniplayer[active]:not(:has(.html5-video-player)){display:none!important}');
    }
    if (o.lazyRender) r.push(LAZY_RENDER_CSS);
    if (o.disableBlurEffects) {
        r.push(`ytm-mobile-topbar-renderer.frosted-glass,ytm-pivot-bar-renderer.frosted-glass,ytm-feed-filter-chip-bar-renderer.frosted-glass,
#background.ytd-masthead,#frosted-glass.ytd-app{background:var(--yt-spec-base-background)!important;backdrop-filter:none!important;-webkit-backdrop-filter:none!important}`);
    }
    if (o.disableShadows) r.push('ytd-app *{box-shadow:none!important;text-shadow:none!important}');
    if (o.hideSkeletons) r.push(hide(['.ytd-ghost-grid-renderer', '.info-skeleton', '.meta-skeleton', '#ghost-cards', '#ghost-comment-section', '#related-skeleton']));

    if (o.removeAds) {
        r.push(hide([
            'ytd-merch-shelf-renderer', 'ytd-action-companion-ad-renderer', 'ytd-display-ad-renderer',
            'ytd-video-masthead-ad-advertiser-info-renderer', 'ytd-video-masthead-ad-primary-video-renderer',
            'ytd-in-feed-ad-layout-renderer', 'ytd-ad-slot-renderer', 'ytd-banner-promo-renderer-background',
            'ytd-ads-engagement-panel-content-renderer', 'ytd-engagement-panel-section-list-renderer[target-id="engagement-panel-ads"]',
            'ytd-rich-item-renderer:has(> #content > ytd-ad-slot-renderer)', '.ytd-video-masthead-ad-v3-renderer',
            '#player-ads.style-scope.ytd-watch-flexy', 'yt-about-this-ad-renderer', 'masthead-ad', '#masthead-ad',
            'ad-slot-renderer', 'yt-mealbar-promo-renderer', 'ytm-promoted-sparkles-web-renderer', 'ytm-companion-ad-renderer'
        ]));
    }
    if (o.removeShorts) {
        r.push(hide([
            '[is-shorts]', '#shorts-container', 'ytd-guide-entry-renderer[title="Shorts"]', '.ytd-mini-guide-entry-renderer[href="/shorts/"]',
            'ytd-reel-item-renderer', 'a[href*="/shorts/"]', 'ytd-reel-shelf-renderer', 'ytd-rich-shelf-renderer', 'ytd-rich-section-renderer',
            'ytm-rich-shelf-renderer', 'ytm-search ytm-shelf-renderer', 'ytm-reel-shelf-renderer', 'ytm-rich-section-renderer',
            'ytm-pivot-bar-item-renderer:has(> .pivot-shorts)', '.ytGridShelfViewModelHost'
        ]));
    }
    if (o.simplifyUI) {
        r.push(hide([
            '.ytp-fullscreen-grid-active.html5-video-player.ended-mode .ytp-fullscreen-grid-main-content', '#comment-teaser',
            'ytd-horizontal-card-list-renderer[modern-chapters][card-list-style=HORIZONTAL_CARD_LIST_STYLE_TYPE_ENGAGEMENT_PANEL_SECTION]',
            'ytd-video-description-infocards-section-renderer > #header', 'ytd-video-description-infocards-section-renderer > #action-buttons',
            '#social-links.ytd-video-description-infocards-section-renderer', 'ytd-mini-guide-renderer.ytd-app.style-scope',
            '#buttons > ytd-button-renderer.ytd-masthead.style-scope', '#voice-search-button', 'img[src*="tia.png"]', '#country-code'
        ]));
        r.push('ytd-video-description-infocards-section-renderer{border-top:0!important}input.ytSearchboxComponentInput[name="search_query"]::placeholder{color:transparent!important}');
    }
    if (o.hideRelated) r.push(hide(['ytd-watch-flexy #related', 'ytd-watch-next-secondary-results-renderer', '#right-tabs .tab-btn[tyt-tab-content="#tab-videos"]']));
    if (o.removeComments) r.push(hide(['#comments', 'ytd-comments', 'ytd-comment-thread-renderer', '#comment-teaser', '#right-tabs .tab-btn[tyt-tab-content="#tab-comments"]']));
    if (o.removeTrending) r.push(hide(['a[href*="/feed/trending"]', 'ytd-guide-entry-renderer[title*="Trending"]']));
    if (o.removeLiveChat) r.push(hide(['ytd-live-chat-frame', '#chat', '#live-chat-iframe']));
    if (o.removePromo) {
        r.push(hide([
            'ytd-guide-entry-renderer > a[href*="/feed/courses_destination"]', 'ytd-guide-entry-renderer > a[href*="/podcasts"]',
            'ytd-guide-entry-renderer > a[href*="/feed/podcasts"]', '#footer.style-scope.ytd-guide-renderer',
            'ytd-guide-entry-renderer[title*="Premium"]', 'ytd-guide-entry-renderer[title*="YouTube Music"]', 'ytd-merch-shelf-renderer',
            'ytd-statement-banner-renderer', 'statement-banner-style-type-compact', '#clarify-box'
        ]));
    }
    if (o.disableNotifications) r.push(hide(['ytd-notification-topbar-button-renderer.ytd-masthead.style-scope']));

    if (o.disablePlayerGradients) {
        r.push('.ytp-gradient-top,.ytp-gradient-bottom{height:0!important;padding:0!important}');
        // ambient mode glow: hidden at once (the blurred full-size canvas is what costs GPU);
        // it is also switched off in YouTube's own preference, see Ambient.forceOff()
        r.push(hide(['#cinematics', '#cinematics-container', '#cinematics-full-bleed-container', '#shorts-cinematic-container', '#cinematic-shorts-scrim']));
    }
    if (o.hideWatermark) r.push(hide(['.ytp-watermark', '.annotation', '.iv-branding', '.video-annotations']));
    if (o.removeInfoAndPlayerCards) r.push(hide(['ytd-video-description-infocards-section-renderer', '.ytp-ce-element', '.ytp-cards-teaser']));
    if (o.removeEndScreen) r.push(hide(['.html5-endscreen', '.ytp-endscreen-content']));

    return r.join('\n');
}
