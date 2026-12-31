# Solo mode

Closes the WinRust taskbar, the desktop and the Windows extras you don't need while gaming. What's left uses about 5 MB.

**Install:** double-click `Install solo mode.bat`, or paste this into PowerShell:

```powershell
irm https://raw.githubusercontent.com/dotd1/gamer11/main/apps/solo-mode/Install-SoloMode.ps1 | iex
```

**Start:** the **Solo mode (gaming)** shortcut on the desktop. The first time, it explains how to go back.

**Go back:** press Alt+Space, type `normal mode`, press Enter. Signing out also works.

Needs [WinRust](https://github.com/HuhDept/WinRust). Use normal mode for anti-cheat games; those are not tested.

| Tool | What it does |
| --- | --- |
| [light-shell](https://github.com/dotd1/light-shell) | Switches between solo, light and normal mode; Alt+Tab and Win+arrow snapping |
| [mini-launcher](https://github.com/dotd1/mini-launcher) | App launcher on Alt+Space, with the tray icons in solo mode |

**Remove:** switch to normal mode, then delete the four desktop shortcuts and the `light-shell` and `mini-launcher` folders in
`%LOCALAPPDATA%\Programs`.
