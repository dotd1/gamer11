# Deadlock local settings

Puts your settings for two Deadlock mods, HUD++ (CompLock) and Hide Investments, straight into the mod files. They normally load them from a hidden webpage, which fails when Steam's web helper is off.

## Change a setting

1. Edit `settings.json`.
2. Close Deadlock.
3. Double-click `Apply.bat`.
4. Start Deadlock.

Changes made inside the game last until the game closes. To keep one, put it in `settings.json` and run Apply.

Run Apply again after HUD++ or Hide Investments updates, or after Grimoire reinstalls either one.

If something is wrong (a typo, a value out of range, Deadlock still open), Apply says so and changes nothing. A HUD++ key you leave out gets the mod's default.

## Put the original mods back

Close Deadlock, then run `Apply.bat --restore`.

The originals are kept in `D:\gamer11-private\games\deadlock\local-settings-backup`. Keep that folder: Apply needs it too.

## Other options

| Option | What it does |
|---|---|
| `--dry-run` | Checks everything, writes nothing |
| `--addons <folder>` | Another addons folder |
| `--backup <folder>` | Another backup folder |
| `--settings <file>` | Another settings file |

Needs Node 22.2 or newer. Tests: `node test.js <folder> [work folder]`. The folder must hold the original, unpatched mods as `pak03_dir.vpk` (HUD++) and `pak23_dir.vpk` (Hide Investments), so not the live addons folder after Apply. The tests only copy from it.

## Keys

`true` = on, `false` = off, unless it says otherwise.

**HUD tab**

| Key | In the menu | Values |
|---|---|---|
| `passives` | Passive Items Under Crosshair | true / false |
| `actives` | Active Items In Passive Row (needs `passives`) | true / false |
| `oldBars` | Ability Bars | true / false |
| `barsCL`, `barsMin` | Bar Style (needs `oldBars`) | Classic: both false. Detailed: `barsCL` true, `barsMin` false. Minimal: `barsCL` false, `barsMin` true |
| `missing` | Fade Missing Heroes | true / false |
| `rift` | Rift Timer | true / false |
| `names` | Player Names | true / false |
| `buys` | Purchase Popups | true / false |
| `gaugesOff` | Hide Stats Always | true / false |

**Minimap tab**

| Key | In the menu | Values |
|---|---|---|
| `mmOp` | Opacity, % | 10 to 100, steps of 5 |
| `mmBg` | Background, % | 0 to 100, steps of 5 |
| `mmSize` | Size, % | 60 to 140, steps of 5 |
| `mmX` | Right margin, px | -1000 to 2000, steps of 10 |
| `mmY` | Bottom margin, px | -40 to 400, steps of 10 |
| `mmRings` | Hero Health | true / false |
| `mmRingF` | Ally Health Color (needs `mmRings`) | 0 white, 1 blue, 2 green |
| `mmRingE` | Enemy Health Color (needs `mmRings`) | 0 red, 1 yellow, 2 magenta |
| `mmUlt` | Ult Status | true / false |

**Crosshair tab, Crosshair**

| Key | In the menu | Values |
|---|---|---|
| `xCustom` | Custom Crosshair (needed by every `x` key) | true / false |
| `xStyle` | Style | 1 to 29, in the menu's order |
| `xDot` | Size, px | 2 to 100, steps of 2 |
| `xDotOp` | Opacity, % | 0 to 100, steps of 5 |
| `xColor` | Color | 0 to 50, see below |

**Crosshair tab, Hit markers**

| Key | In the menu | Values |
|---|---|---|
| `xBody` | Body shot color | 0 to 50, see below |
| `xHead` | Headshot color | 0 to 50, see below |
| `xDur` | Duration, seconds | 0 to 1, steps of 0.01 |
| `xFlash` | Hit flash | true / false |
| `xNoLines` | Hit marker lines | **reversed:** true = lines off |
| `xLength` | Length, px | 1 to 40 |
| `xWidth` | Width, px | 1 to 10 |
| `xGap` | Gap, px | 0 to 80 |
| `xScale` | Scale, % | 25 to 150, steps of 5 |
| `xOp` | Opacity, % | 0 to 100, steps of 5 |
| `xBorder` | Border, px | 0 to 10 |
| `xBorderOp` | Border opacity, % | 0 to 100, steps of 5 |
| `xGlow` | Headshot glow | true / false |

Colors: 50 White, 4 Red, 7 Orange, 11 Yellow, 18 Green, 25 Cyan, 39 Magenta, 42 Pink. Other whole numbers from 0 to 50 are the shades between; 0 is black.

**Hide Investments**

| Key | In the menu | Values |
|---|---|---|
| `mode` | Investment display (shop settings) | 0 Hidden, 1 Old bars, 2 Game default |
