# gamer11 builder

Builds a debloated, privacy-hardened **Windows 11 gaming ISO** that fits on an **8 GB USB stick**, with toggles
for **Gaming** (Microsoft Store / Xbox / Game Pass titles such as Forza Horizon and Halo keep working) and **Updates**.

It improves on `tiny11maker.ps1` and `nano11builder.ps1` (in `_extracted\`) and takes its tweaks from the
**win-config** docs. Every catalog entry names the doc it came from.

## Quick start

```powershell
# elevated PowerShell (Windows PowerShell 5.1 or PowerShell 7)
cd <folder with gamer11.ps1>
.\gamer11.ps1                                   # interactive menu
.\gamer11.ps1 -Iso .\Windows11.iso -Gaming On -NoMenu            # defaults for everything else
.\gamer11.ps1 -PlanOnly -Gaming Off -Updates Off                 # show exactly what would change, touch nothing
.\gamer11.ps1 -SelfTest                                          # check all 4096 toggle combinations
```

The build needs about 30 GB of free space for the work folder (`-WorkDir D:\g11work` to put it elsewhere) and
takes about an hour. The ISO is written next to the script, along with a full log (`gamer11_<time>.log`).
Flash it with Rufus.

## Toggles

| Option | Values (first = default) | What it does |
| --- | --- | --- |
| `-Gaming` | **On**, Off | On keeps the Store, Xbox app, Xbox sign-in, Game Bar, WebView2 and every service Game Pass needs. Tweaks that would break them are refused (see below). Off removes the Xbox apps and services and turns off Game DVR. |
| `-Updates` | **SecurityOnly**, On, Manual, Off | See the next table. |
| `-Defender` | **Configured**, Removed | Configured keeps the antivirus on and turns off cloud reporting, sample submission and Defender telemetry. Removed is **only allowed with Gaming Off**. |
| `-VBS` | **On**, Off | Off disables virtualization-based security / memory integrity. You gain a few FPS but lose kernel exploit protection. |
| `-Power` | **Desktop**, Laptop | Desktop: "gamer11 Performance" plan (core parking, USB suspend and PCIe ASPM off), hibernation and Fast Startup off, NIC power saving off. Laptop: Windows defaults. |
| `-Edge` | **Remove**, Keep | Removes the Edge browser only. WebView2 (needed by the Xbox app) and EdgeUpdate (keeps WebView2 patched) stay. |
| `-WebView2` | **Keep**, Remove | Remove deletes the WebView2 runtime and EdgeUpdate too, disables EdgeUpdate's services and tasks and blocks the runtime from being installed again. For apps that bring a fixed-version runtime. Needs `-Edge Remove`. Allowed with Gaming=On, but the Xbox app and Game Bar widgets that need WebView2 stop working. |
| `-Location` | **Off**, On | Location service and policies. |
| `-DeviceEncryption` | **Allow**, Prevent | Prevent stops automatic BitLocker device encryption. EFS is never disabled because Xbox installs need it. |
| `-Account` | **Local**, Microsoft | Local hides the online-account screens during setup. You can still sign in to the Xbox app and Store with your Microsoft account later. |
| `-PostInstall` | **On**, Off | After the first logon, downloads your tools and their settings in the background (see below). Off: nothing extra. |

### Post-install (`-PostInstall On`)

None of these programs are on the ISO. The ISO carries only a small bootstrap. After the first logon it asks GitHub
for the newest commit of this repo, then downloads [`postinstall/PostInstall.ps1`](postinstall/PostInstall.ps1) and
your configs from that commit and runs the script. So every install, and every run of **gamer11 post-install**
from Start, uses whatever is on `main` right now. If GitHub can't be reached, it runs the copy baked into the ISO.

To change what gets installed, edit `catalog/60-postinstall.psd1`, then run `.\gamer11.ps1 -ExportPostInstall`, then
commit and push. You don't rebuild the ISO. `-SelfTest` fails while the committed script is out of date.

Pulling from `main` means anyone who can push to this repo can run code, elevated, on machines installed from the ISO.
Keep the repo's write access to yourself.

These are the tools it installs, the way the Vain Playbook installs Vain Tools:

| Tool | Where it comes from | Your settings |
| --- | --- | --- |
| Visual C++ + DirectX runtimes (`pi.runtimes`) | Microsoft: the newest Visual C++ v14 (2015 and later) x64 + x86, and the DirectX June 2010 libraries. The Visual C++ links change with every release, so each file must have a valid Microsoft signature instead of a pinned hash | none; skipped when already installed. The installers are deleted afterwards |
| NVIDIA telemetry off (`pi.nvtelemetry`) | two registry values, the `NvTmMon*` / `NvTmRep*` scheduled tasks and the old telemetry service | no driver file is touched; does nothing without an NVIDIA driver |
| Cross Device Resume off (`pi.crossdevice`) | an Image File Execution Options entry that opens `systray.exe` instead, plus Microsoft's `DisableCrossDeviceResume` policy (Windows still starts the program with only the policy) | also renames `CrossDeviceResume.exe.disabled` back, so Windows doesn't show "cannot find" at sign-in |
| re-apply after updates (`pi.reapply`) | `postinstall\reapply` | logon task, see "After a Windows update" |
| Vain Tools (Toolbox, Governor, Start, Shell) | official `VainUpdater.exe` from flashhez/VainTools, pinned commit + SHA-256 | Vain Governor rules (`postinstall/vain/VainGovernor.reg`, profile vainv3); Vain Start replaces the Windows Start menu and Search (see below) |
| TimerSet | OtaK/timertool-rs v0.4.0, SHA-256 | starts at logon with `-t 5065` (your best sweep value) |
| Timer sweep | `postinstall/timer-res` | copied to `C:\Tools\timer-res`, never run automatically |
| window-switcher | sigoden/window-switcher v1.19.0, SHA-256 | your `window-switcher.ini`, starts at logon |
| RivaTuner Statistics Server | winget `Guru3D.RTSS` | your Global + per-game profiles, starts 30 seconds after logon (task `RTSS delayed start`; leave "Start with Windows" off in RTSS, it adds its own task without the delay) |
| resmatch | dotd1/resmatch v0.1.0 release, SHA-256 | autostart via `resmatch --install` |
| SkyKakapo | `Update-SkyKakapo.ps1` (hash-checks the browser itself), update check at logon | desktop shortcut "Apply SkyKakapo customizations" runs `install.ps1` from dotd1/firefox-profile. Start the browser once first, so a profile exists. |
| LGHUB Toggle | gitlab.com/9dotd1/lghubdisable, pinned commit + SHA-256 | Start-menu shortcut, run as admin |
| oc scripts (`pi.oc`) | `oc\` in this repo | `C:\Tools\oc` (viewers in `view\`); Start menu folder **oc**. Nothing is applied: CO, GPU cap and stress tests stay manual |
| SMUDebugTool, ryzen-smu-cli | irusanov/SMUDebugTool v1.45, rawhide-kobayashi/ryzen-smu-cli 0.1.3, SHA-256 | `C:\Tools\oc\SMUDebugTool`, `C:\Tools\oc\ryzen-smu-cli` (used by the oc scripts) |
| ZenTimings, CoreCycler, y-cruncher | irusanov/ZenTimings v143.791, sp00n/CoreCycler v0.11.0.3, numberworld.org y-cruncher v0.8.7.9547b, SHA-256 | `C:\Tools\ZenTimings`, `C:\Tools\CoreCycler` (logs kept on re-runs), `C:\Tools\y-cruncher` |
| nvidiaProfileInspector | Orbmu2k/nvidiaProfileInspector v3.0.2.3, SHA-256 | `C:\Tools\nvidiaProfileInspector` |
| HWiNFO | winget `REALiX.HWiNFO` (its site blocks scripted downloads of the portable zip) | turn on Shared Memory Support yourself for the oc scripts |
| CS2 bench + SpikeWatch (`pi.cs2tools`) | `games\cs2` in this repo + GameTechDev/PresentMon v1.10.0 and v2.6.1, NuGet `python` 3.12.8, SHA-256 | `C:\Tools\cs2\bench`, `C:\Tools\cs2\spikewatch`; SpikeWatch shortcut in **oc** |
| SCEWIN (`pi.scewin`) | AMI SCEWIN taken out of the official MSI Center download (the [SCEHUB](https://github.com/ab3lkaizen/SCEHUB) method, unpacked with innounp-2 because SCEHUB's innoextract can't read MSI's current installer). MSI Center changes with every release, so instead of a pinned hash, `SCEWIN_64.exe` must have a valid AMI signature | `C:\Tools\SCEWIN` with SCEHUB's `Export.bat`; shortcut in **oc**. No `Import.bat`: import only the blocks for one setting |
| time sync (`pi.timesync`) | `postinstall\time-sync` | SYSTEM logon task: one SNTP sync, then exits (no Windows Time service) |
| Everything (`pi.everything`) | voidtools Everything 1.4.1.1032 x64 setup, SHA-256 | all users, settings in `%APPDATA%\Everything`, runs as admin; skipped if already installed |
| Helium (`pi.helium`) | imputnet/helium-windows 0.23.1.1 installer, SHA-256 | per-user install with desktop + Start shortcuts; skipped if already installed |
| Install a browser (`pi.browsers`) | newest release at the moment you pick it: Thorium (gz83/thorium, which Alex313031/Thorium-Win links to), Helium (imputnet/helium-windows) or SkyKakapo (`Update-SkyKakapo.ps1`). Checked against the publisher's SHA-256; Helium also needs a valid imput LLC signature. Thorium is not signed | desktop shortcut **Install a browser**; installs nothing until you pick. Picking an installed browser updates it |
| reschange (`pi.reschange`) | `postinstall\reschange` + ToastyX CRU 1.5.3 (SHA-256) | `D:\reschange` (else `C:\Tools\reschange`): 2560x1440 / 1280x960 @ 360 Hz presets, fastest-monitor adapter settings (also on the desktop), CRU. Your EDID exports stay on D: |

- Log: `C:\Windows\Setup\Scripts\PostInstall.log`.
- If the first logon was offline, run **gamer11 post-install** from Start. Every step can safely run again.
- Vain's own README says Vain Tools is made for systems set up by the Vain Playbook. gamer11 installs only Vain Tools
  and your Governor rules. It does **not** run the playbook, which turns off UAC, VBS and CPU mitigations and removes
  Defender.

#### Start menu and Search (`pi.vainstart`)

Once Vain Start is installed, the Windows Start menu (`StartMenuExperienceHost.exe`) and Search (`SearchHost.exe`)
are renamed to `*.exe.g11off` in `C:\Windows\SystemApps`, so Windows can't start them. The packages stay registered
and nothing is deleted. The Windows Search service is disabled and the taskbar search box hidden. Skipped if
`Vain Start.exe` is missing. (An Image File Execution Options `Debugger` does not work for these two: Windows
starts them through app activation, which ignores it.) Explorer tries to start them a few times after the rename,
then stops.

A cumulative update that replaces either file turns it on again; `pi.reapply` (below) then renames it again.

To undo, in an elevated PowerShell, then sign out and back in (the last line keeps `pi.reapply` from doing it again):

```powershell
foreach ($e in "$env:SystemRoot\SystemApps\Microsoft.Windows.StartMenuExperienceHost_cw5n1h2txyewy\StartMenuExperienceHost.exe", "$env:SystemRoot\SystemApps\MicrosoftWindows.Client.CBS_cw5n1h2txyewy\SearchHost.exe") { Rename-Item "$e.g11off" (Split-Path $e -Leaf); icacls $e /setowner 'NT SERVICE\TrustedInstaller' }
Set-Service WSearch -StartupType AutomaticDelayedStart; Start-Service WSearch
Add-Content "$env:SystemRoot\Setup\Scripts\Reapply.skip" 'pi.vainstart'
```

#### After a Windows update (`pi.reapply`)

At each logon, the task **gamer11 re-apply after update** compares the Windows build and the NVIDIA driver version with
the ones it last ran for. If both are the same it exits. If either changed, it runs `pi.vainstart`,
`pi.nvtelemetry` and `pi.crossdevice` again and disables any telemetry task from setup that is enabled again. It uses
copies saved in `C:\Windows\Setup\Scripts`, so it downloads nothing. Log: `Reapply.log` in that folder.

- Leave a step out: add its Id on a line of `C:\Windows\Setup\Scripts\Reapply.skip`.
- Run it now, or remove it (elevated): `C:\Windows\Setup\Scripts\Reapply-AfterUpdate.ps1 -Force`, or `-Unregister`.
- Not covered: services, policies, and WebView2 files (`WebView2=Remove`). Run `Apply-ToThisPC.ps1` for those.

### Updates

| Mode | Behaviour |
| --- | --- |
| `SecurityOnly` | Pins the release to the one in the ISO (read from the image, e.g. `26H2`), so feature updates are blocked. Monthly security and quality updates still install. No drivers, optional updates, feature rollouts (CFR), previews or MRT through Windows Update. |
| `On` | Stock Windows Update. |
| `Manual` | SecurityOnly + nothing installs automatically. "Check for updates" and the Store still work because the services are left on Manual. |
| `Off` | Manual + hard block (WU access policies, services disabled). **Only allowed with Gaming Off**, because blocking WU can break Store and Gaming Services downloads. |

No mode deletes Windows Update services. That is what makes nano11 unserviceable.

### What Gaming=On protects (build fails if anything would touch it)

`catalog\00-gaming-protected.psd1` lists what's protected, and `-SelfTest` proves no profile touches it:
- **Apps:** Microsoft Store, StorePurchaseApp, App Installer, Xbox app, Xbox Identity Provider, Xbox TCUI, Game Bar, Windows Security UI.
- **Components:** WebView2 (`System32\Microsoft-Edge-WebView`, `EdgeWebView`; unless you pick `-WebView2 Remove`) and `SystemApps`.
- **Services:**
  - wuauserv, BITS, DoSvc and InstallService (Store downloads)
  - ClipSVC and LicenseManager (licences)
  - wlidsvc and TokenBroker (Microsoft account)
  - the Xbl/Xbox services, GameInput, and iphlpsvc + Tcpip6 (Teredo for Xbox networking)
  - mpssvc, BFE, IKEEXT and KeyIso, which `XboxNetApiSvc` depends on
  - W32Time
- **Settings never applied:**
  - `NtfsDisableEncryption=1`: Xbox installs fail with 0x8007177E
  - Microsoft account blocking
  - Game Mode off
  - Store auto-update off
  - background apps force-denied
  - WU hard block

## What's removed and changed (default profile)

- **Apps:** Clipchamp, Bing News/Search/Weather, Get Help, Office hub, Solitaire, Sticky Notes, new Outlook,
  Power Automate, To Do, Dev Home, Alarms, Feedback Hub, Sound Recorder, Phone Link, Cross Device, Quick Assist,
  Teams, Widgets. Copilot too, where an image ships it.
  - **Kept:** codecs, Paint, Notepad, Photos, Camera, Calculator, Terminal, Snipping Tool, Media Player.
- **Features on demand:** Steps Recorder, Internet Explorer mode, Math Input, PowerShell ISE, legacy Windows Media
  Player, extra wallpapers, handwriting and speech recognition, Print Management, OneSync, VBScript.
- **Files:** OneDrive setup and the Edge browser.
- **Privacy:**
  - telemetry policies, CEIP, advertising ID, inking/typing collection, OneSettings, WER
  - suggestions/ads/Spotlight, cloud and web search in Start
  - Copilot, Recall and Click to Do, activity history, cross-device and Phone Link, Find My Device, location
  - DiagTrack and dmwappushservice off
  - 16 telemetry scheduled tasks disabled at first boot
  - Pro can only go down to "Required" diagnostic data; level 0 is honoured only on Enterprise/Education.
- **Hardening:**
  - LLMNR, NetBIOS and WPAD off; Remote Assistance and Remote Desktop off; AutoRun/AutoPlay off
  - password-reveal button off, SMB insecure guest logons off, Delivery Optimization peer-to-peer off
  - Guest account disabled, RemoteRegistry off
  - UAC, firewall, Defender AV, VBS and SmartScreen stay on.
- **Setup:**
  - TPM/Secure Boot/RAM/CPU checks bypassed
  - Generic edition key (no activation bypass)
  - **disk selection stays interactive**
  - you create your own account and password; nano11's blank-password Administrator autologon is gone
- **Vain Playbook picks** (`catalog\45-vain-picks.psd1`):
  - Game DVR off (Game Bar itself stays)
  - mouse acceleration off; raw mouse input to *background* windows throttled to every 20 ms
  - HAGS on, flip-model upgrade for windowed games
  - diagnostics, troubleshooting, File History, Insider, NFC payments and printing services disabled
  - 20 telemetry/diagnostic scheduled tasks and 17 telemetry ETW autologgers off, Sleep Study channels off
  - Desktop only: device idle / selective suspend / D3cold off, audio devices never idle, NIC power-saving
    properties off (RSS, interrupt moderation and offloads untouched)
  - services share a few svchost processes again instead of one each (`SvcHostSplitThresholdInKB` max)
  - Desktop only: the ACPI WMI driver (`WmiAcpi`) off, so RGB, fan and overclocking utilities (e.g. Ryzen Master)
    can no longer talk to the motherboard firmware
  - Nothing that FACEIT AC checks is touched: TPM, Secure Boot, IOMMU / DMA protection, virtualization, VBS.
- **Everyday settings** (`catalog\47-windows-settings.psd1`):
  - classic right-click menu, file extensions shown
  - the Sticky Keys, Toggle Keys and Filter Keys keyboard shortcuts off
  - other sounds keep their volume during calls, no automatic app archiving
  - startup apps start right after sign-in, without Explorer's built-in wait
- **Deliberately untouched:** Game Mode, fullscreen optimizations, MMCSS, timer, kernel and scheduler "tweaks".
  The win-config research shows no gain over Windows 11 defaults.

## Applying new catalog entries to an installed PC

```powershell
.\Apply-ToThisPC.ps1 -WhatIf     # list what catalog\45-vain-picks.psd1 would change here
.\Apply-ToThisPC.ps1             # apply it (elevated); safe to run again, e.g. after new drivers
```

It reads the profile this PC was built with from `gamer11-build.json`, uses the same When rules and Gaming safety
check as the build, and applies paths (deleted), registry (NTUSER = current user), services, tasks, first-logon
scripts and post-install steps. `-CatalogFile` picks another file, `-Override @{ Power = 'Laptop' }` changes a
profile value, `-Only` limits it to some entry Ids (wildcards allowed):

```powershell
.\Apply-ToThisPC.ps1 -Override @{ WebView2 = 'Remove' } -Only wv2.*                  # remove WebView2 + EdgeUpdate
.\Apply-ToThisPC.ps1 -CatalogFile catalog\60-postinstall.psd1 -Only pi.vainstart   # Start menu + Search off
.\Apply-ToThisPC.ps1 -CatalogFile catalog\47-windows-settings.psd1                 # everyday settings
```

A Windows update can put the inbox WebView2 copy (`System32\Microsoft-Edge-Webview`) back; run the first line again.

## ISO / USB

- Only the chosen edition is kept, exported as `install.esd` with recovery compression.
- If the ISO is over 7.0 GiB, the build keeps it but exits with code 6.
- **Rufus:** handles `install.esd` > 4 GiB automatically (NTFS + UEFI:NTFS). Other tools that format FAT32 need
  `-SplitWim`, which writes `install.swm` parts under 4 GiB.
- **Boot:**
  - The originals download `oscdimg.exe` from Microsoft's symbol server. That copy is **not digitally signed**, so
    gamer11 never runs it.
  - With the Windows ADK Deployment Tools installed (or `-Oscdimg <signed copy>`), the ISO boots on BIOS + UEFI.
  - Otherwise the ISO is written with Windows' built-in IMAPI2 and boots **UEFI only**, which Windows 11 PCs use anyway.

## Logs after install

- `C:\Windows\Setup\Scripts\Specialize.log`: scheduled tasks, power plan, hibernation.
- `C:\Windows\Setup\Scripts\FirstLogon.log`: NIC power, Gaming Services + Xbox app via winget (best effort, needs internet).
- `C:\Windows\Setup\Scripts\gamer11-build.json`: the exact profile and every applied entry id.

## Layout

```
gamer11.ps1          entry point (menu, -PlanOnly, -SelfTest, build)
lib\Catalog.psm1     profile schema, catalog loader, plan resolver, gaming safety check
lib\Image.psm1       hives, registry (with ownership handling), file removal, ISO writers
lib\Setup.psm1       first-boot scripts + answer file generator
Apply-ToThisPC.ps1   apply one catalog file to the running Windows
catalog\*.psd1       all tweaks as data, each with its win-config source
oc\                  CPU Curve Optimizer and GPU undervolt scripts (oc\README.md)
oc\view\             read-only viewers: live RAM timings, GPU clocks
games\cs2\bench\     unattended CS2 benchmarks (A/B tests)
games\cs2\spikewatch\ frame-spike watcher
```
