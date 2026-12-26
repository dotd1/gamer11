# gamer11 post-install configs

`PostInstall.ps1` downloads these files at first logon. The catalog entries are in `catalog/60-postinstall.psd1`.
Third-party programs are always fetched from their own release pages, pinned and SHA-256 checked. They are
never stored here.

| Folder | What | Goes to |
| --- | --- | --- |
| `vain/VainGovernor.reg` | Vain Governor rules (export of `HKCU\Software\VainGovernor`, profile `vainv3` selected) | imported before Vain Tools installs |
| `vain/vainv3-export.json` | the same profile as exported by Vain Governor (reference) | not used by the script |
| `window-switcher/window-switcher.ini` | Alt+Tab per app, Ctrl+` per window | `%LOCALAPPDATA%\Programs\window-switcher` |
| `rtss/Profiles/*` | RTSS settings (`Config`), global profile + CS2, Deadlock, KovaaK's profiles | `RivaTuner Statistics Server\Profiles` |
| `skykakapo/Update-SkyKakapo.ps1` | installs / updates the SkyKakapo browser (desktop shortcut, profile on D: pinned, fx-autoconfig loader carried over on updates). Extensions: [collection](https://addons.mozilla.org/en-US/firefox/collections/20210016/base/) | `C:\Tools` |
| `browsers/Install-Browser.ps1` | window behind the desktop shortcut **Install a browser**: Thorium, Helium or SkyKakapo, newest version | `C:\Tools` |
| `timer-res/*` | timer resolution sweep + results | `C:\Tools\timer-res` |
| `fluentcleaner/settings.json` | FluentCleaner cleaner selection + exclusions (only written when the PC has none yet) | `%APPDATA%\FluentCleaner` |
| `fluentcleaner/Update-And-Clean.ps1` | daily task: update Winapp2, then `FluentCleaner.Classic.exe --clean` | `C:\Tools\FluentCleaner` |
| `time-sync/time-sync.ps1` | logon task (SYSTEM): asks an NTP server for the time once (SNTP, no Windows Time service), sets the clock if it is 0.5 s+ off, exits. Install with `-Register`; log in `%ProgramData%\gamer11\time-sync.log` | `%ProgramData%\gamer11` (step `pi.timesync` downloads it and runs `-Register`) |
| `reapply/reapply-after-update.ps1` | logon task (you, elevated): when the Windows build or NVIDIA driver changed, applies again what the update undid | `C:\Windows\Setup\Scripts` (step `pi.reapply` downloads it and runs `-Register`) |
| `services/*` | Windows service presets: Xbox, Steam games, Default, Undo (see `services/README.md`) | not installed automatically; run the `.bat` files |

Updating a config: change it here, commit, then put the new commit id in `$script:Base` in `catalog/60-postinstall.psd1`.

Game and app settings that are backed up but not restored automatically are in `games/` and `apps/`; see `BACKUP.md`.
| `reschange/*` | resolution presets, fastest-monitor adapter settings, CRU .bat files (see `reschange/README.md`) | `D:\reschange` (or `C:\Tools\reschange`) |
