# Settings backup

`Backup-Configs.ps1` copies this PC's settings here. Run it again before a reinstall so the copies are current:

```powershell
.\Backup-Configs.ps1
```

This repo is public. Secrets are blanked in the copies here (OBS stream key and websocket password, AimMod upload
and OBS-link tokens). The real files, and everything too big for git, go to `D:\gamer11-private` (a separate disk,
so it survives a reinstall of C:).

Restored automatically by post-install: the power plan and the RivaTuner profiles (see `postinstall/README.md`).
Everything else is restored by hand: copy each folder back to the place in the table.

## games/

| Folder | What | Goes back to |
| --- | --- | --- |
| `cs2/cfg/` | autoexec, ewu, shoot, +jump/-jump, soundques | `Steam\steamapps\common\Counter-Strike Global Offensive\game\csgo\cfg` |
| `cs2/launch-options.txt` | Steam launch options | CS2 > Properties > Launch options |
| `deadlock/gameinfo.gi` | modded gameinfo.gi | `Steam\steamapps\common\Deadlock\game\citadel` |
| `deadlock/launch-options.txt` | Steam launch options | Deadlock > Properties > Launch options |
| `deadlock/addons/` | list of installed mods + `complock_mods.txt`. The `.vpk` files are in `D:\gamer11-private\games\deadlock\addons` | `...\Deadlock\game\citadel\addons` |
| `kovaaks/settings/SaveGames/` | settings, playlists, themes, scenarios, bots, weapons | `Steam\steamapps\common\FPSAimTrainer\FPSAimTrainer\Saved\SaveGames` |
| `kovaaks/settings/WindowsNoEditor/` | Engine.ini, GameUserSettings.ini, Input.ini, Palette.ini | `%LOCALAPPDATA%\FPSAimTrainer\Saved\Config\WindowsNoEditor` |
| `kovaaks/crosshairs/` | crosshairs | `...\FPSAimTrainer\FPSAimTrainer\crosshairs` |
| `kovaaks/stats/` | every challenge result (.csv) | `...\FPSAimTrainer\FPSAimTrainer\stats` |
| `kovaaks/aimmod/settings.json` | AimMod settings (upload token blanked; real one on D:) | `%APPDATA%\com.verycrunchy.kovaaks` |
| `kovaaks/aimmod/KovaaksNative/`, `UE4SS-settings.ini` | AimMod overlay, scenes, multiplayer settings | `%LOCALAPPDATA%\AimMod\KovaaksNative`, `%LOCALAPPDATA%\AimMod\ue4ss` |
| `fortnite/WindowsClient/` | video settings: GameUserSettings.ini (Epic account id blanked; real file on D:) and Engine.ini. Set the files read-only afterwards if Fortnite keeps resetting them | `%LOCALAPPDATA%\FortniteGame\Saved\Config\WindowsClient` |
| `fortnite/scripts/` | `FortniteNoEpic.bat` (NoEpicWebHelper + launcher in a CPU job, stretched 1920x1440 while playing, retries the "offline, no login token" launch) and `Epic Games (WebView2 fix).bat` (launcher with AimMod's fixed WebView2). Need `C:\Tools\NoEpicWebHelper` and `D:\reschange` | anywhere; run from a shortcut |
| `pinned/shortcuts/` | the `Desktop\pinned` shortcuts (+ `reschange-targets` from `D:\reschange`) | `Desktop\pinned` |
| `pinned/scripts/` | the .bat files the shortcuts open (Kill Steam, d1dash) and `steam_lite.ps1`, the light Steam launcher | the .bat files are already on D: (`D:\blit`, `D:\short\niche`); copy `steam_lite.ps1` to the Steam folder and run it once, it makes its own desktop shortcut |
| `pinned/targets.md` | what each shortcut opens | - |

## SkyKakapo

The browser profile (bookmarks, extensions, userChrome customizations) is on D: at
`D:\profiles\SkyKakapo\k6lc21ui.default-release-1`, so it survives a reinstall. Post-install installs SkyKakapo,
puts a shortcut on the desktop, points it at that profile and installs the fx-autoconfig loader. If the profile is
ever lost, reinstall the extensions from the
[collection](https://addons.mozilla.org/en-US/firefox/collections/20210016/base/) and run
`C:\Tools\skykakapo-customizations\install.ps1`.

## apps/

| Folder | What | Goes back to |
| --- | --- | --- |
| `obs/` | scene collections, profile, global/user settings. Stream key and websocket password are blank: use the files in `D:\gamer11-private\apps\obs` | `%APPDATA%\obs-studio` |
| `equalizerapo/config/` | `config.txt` (per device: headphones Include `RL_Moondrop_RAA.txt`, mic Includes `k670.txt`), the Moondrop RAA curve, `k670.txt` (Fifine K670 mic correction) | `C:\Program Files\EqualizerAPO\config` (after installing Equalizer APO and picking the device) |
| `zed/` | settings, keymap, tasks, AGENTS.md | `%APPDATA%\Zed` |
| `mpv/` | mpv.conf, input.conf, mix-all-audio script | `%APPDATA%\mpv` |
| `vaintools/` | Vain Tools GPU profiles | `%APPDATA%\VainTools` |
| `noverse/Nvcpl.lnk` | shortcut that opens the NVIDIA Control Panel through Noverse (`powershell -File %LOCALAPPDATA%\Noverse\NV-nvcpl.ps1`, hidden window) | Desktop or Start menu (after Noverse is installed) |

## D:\gamer11-private

| Folder | What |
| --- | --- |
| `apps\obs\` | real `service.json` (stream key) and obs-websocket `config.json` (password) |
| `games\deadlock\addons\` | the Deadlock mod `.vpk` files, including `.disabled` |
| `games\kovaaks\aimmod\stats.sqlite3` | AimMod results database (about 1.2 GB) -> `%APPDATA%\com.verycrunchy.kovaaks` |
| `games\kovaaks\aimmod\replays\` | AimMod replay videos -> `%APPDATA%\com.verycrunchy.kovaaks\replays` |
| `games\kovaaks\aimmod\settings.json`, `KovaaksNative\obs-binding.json` | the AimMod files with their real tokens |
| `games\fortnite\` | real `GameUserSettings.ini` and `ClientSettings.Sav` (binds and game settings, binary) |
| `games\kovaaks\sounds\` | KovaaK's sounds folder |
| `git\` | `git bundle --all` of kovaaks-playlist-downloader, cs2-frametime-lab, aimmod-pr, aimmod-release-please (restore: `git clone x.bundle`); cs2-frametime-lab's uncommitted results; aimmod-kovaaks-in-game's uncommitted `release-keys.json` change as a patch |
| `build\` | gamer11 ISO, its .7z parts and the source Windows ISO |
