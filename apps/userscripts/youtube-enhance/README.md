# YouTube Enhance+

Edit files in `src/`, then run `node build.js`. It writes `../youtube-enhance.user.js`, the file to install.

| Folder | Holds |
| --- | --- |
| `src/ui/` | Tab layout, themes, settings panel, toolbox, speed button, progress bar, hide / look options |
| `src/optimization/` | Lazy render and its options. `page/` runs inside the page: codec limits, view transitions, resource locks, component reuse, memory leak fix, timer throttling |
| `src/player/` | Keys, speed, volume, picture, progress, loop, quality |
| `src/core/` | Storage, helpers, option loading, startup |

New files must be added to the list in `build.js`. The build stops if one is missing.

## Why the CPU Tamer is gone (5.4.0)

It ran a 1 ms CSS animation all the time, even with the video paused, so the browser recalculated styles on every tick.
Measured on one watch page in headless Thorium, main-thread time per second:

| | Video playing | Style recalcs / s |
| --- | --- | --- |
| 5.3.0, CPU Tamer on (default) | 109 ms | 360 |
| 5.3.0, CPU Tamer in `mutation` mode | 8 ms | 0 |
| 5.4.0, no CPU Tamer | 6 ms | 0 |

Also removed: a whole-document observer in the tab layout whose result was never used.

Do not rename `@name` or `@namespace`: the userscript manager would treat it as a new script and lose the settings.
