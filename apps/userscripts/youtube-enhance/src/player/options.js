/* Player rows of the settings panel. */
const QUALITIES = ['144p', '240p', '360p', '480p', '720p', '1080p', '1440p', '2160p', '4320p'];
const PLAYER_OPTIONS = [
    { g: 'Player', k: 'rememberPicture', d: true, l: 'Remember picture', s: 'Keeps brightness / contrast / saturation and zoom / pan across videos and reloads.' },
    { g: 'Player', k: 'noLoudnessNorm', d: true, l: 'No loudness normalization', s: 'YouTube plays loud videos quieter than your volume slider. This keeps every video at exactly the slider volume.' },
    { g: 'Player', k: 'disableAutoplay', d: false, l: 'Disable autoplay', s: 'Turns the autoplay-next toggle off and stops channel trailers from starting.' },
    { g: 'Player', k: 'pauseOnLoad', d: false, l: 'Pause on load', s: 'Pauses a newly opened video until you click the player or press play.' },
    { g: 'Player', k: 'limitVideoQuality', d: false, l: 'Limit video quality', s: 'Keeps quality between the two values below.' },
    { g: 'Player', k: 'minQuality', d: '144p', sel: QUALITIES, dep: 'limitVideoQuality', l: 'Minimum quality' },
    { g: 'Player', k: 'maxQuality', d: '2160p', sel: QUALITIES, dep: 'limitVideoQuality', l: 'Maximum quality' },
    { g: 'Player', k: 'disablePlayerGradients', d: false, l: 'No player gradients + ambient mode off', s: 'Removes the dark top / bottom shading and turns YouTube’s ambient mode (glow around the player) off.' },
    { g: 'Player', k: 'hideWatermark', d: false, l: 'Hide watermark', s: 'Channel watermark and annotations.' },
    { g: 'Player', k: 'removeInfoAndPlayerCards', d: false, l: 'Hide info cards', s: 'Info cards and the card teaser.' },
    { g: 'Player', k: 'removeEndScreen', d: false, l: 'Hide end screen', s: 'Video suggestions at the end of a video.' }
];
