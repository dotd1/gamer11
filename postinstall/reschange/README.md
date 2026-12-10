# reschange

Resolution switching, installed by post-install step `pi.reschange` to `D:\reschange`
(or `C:\Tools\reschange` on a PC without a D: drive). Shortcuts are made in that folder.

| File | What |
| --- | --- |
| `nvclp-reschange\NV-SetRes.ps1`, `SetRes.bat` | set a resolution / refresh rate; starts the NVIDIA container services for the switch and puts them back afterwards. `SetRes.bat -List` shows every mode |
| `nvclp-reschange\2560x1440.bat`, `1280x960.bat` | presets, both at 360 Hz (shortcuts `2560x1440 360Hz`, `1280x960 360Hz`) |
| `open-fastest-monitor-adapter.bat` | opens Display adapter properties for the monitor with the highest refresh rate (shortcut in the folder and on the desktop) |
| `cru\1920.bat`, `cru\960.bat` | install a CRU EDID export (`cru\1920x.exe` / `cru\960x.exe`) and restart the display driver |

CRU itself (`CRU.exe`, `restart64.exe`) comes from ToastyX's cru-1.5.3.zip, SHA-256 checked. The EDID exports are made
with `CRU.exe` (File > Export) for your own monitor, so they are not in this repo; keep them in `D:\reschange\cru`.
