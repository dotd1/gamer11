# gamer11 builder — plan

A Windows 11 image builder for gaming, built on the ideas in **tiny11maker** and **nano11builder**,
hardened and tuned using the **win-config** docs. Two headline toggles: **Gaming** (Microsoft /
Game Pass titles such as Forza Horizon and Halo keep working) and **Updates**. Output: an ISO sized to fit
an **8 GB USB stick**.

Status: **plan only — nothing built yet.** Decisions are recorded at the end.

---

## 1. What I reviewed

| Source | What it is | Keep | Drop / fix |
| --- | --- | --- | --- |
| `tiny11maker.ps1` | Serviceable debloat: appx removal, Edge/OneDrive removal, offline registry tweaks, boot.wim requirement bypass, ISO via oscdimg | Overall flow, keeps WinSxS → updates + Store still work | Removes all Xbox packages and **Edge WebView** (Xbox app needs it); odd prefix-match logic; downloads `autounattend.xml` at runtime without a hash check |
| `nano11builder.ps1` | "Extreme" build: rebuilds WinSxS, deletes WU/Defender services, prunes drivers/fonts/IMEs, ESD export | ESD export, boot.wim index-2-only shrink, root cleanup idea | **Unserviceable by design**: no updates, no Store installs, no FoD (.NET 3.5). Wildcard `*Gaming*` removal. Bugs below |
| `tiny11builder-winui` (C#) | GUI app with recipes, resume, update-package staging, SHA-256 checks | Recipe concept, local update (.msu/.cab) injection, hash-verified staging | Too large to fork for this; borrow ideas only |
| `win-config` docs | Reverse-engineered registry/policy reference (privacy, security, system, power, network) | Policy values, dependency facts, "keep default" findings | Many pages are research notes, not recommendations — only use entries with a concrete, documented effect |

### Bugs in the example scripts that will not be carried over
- nano11 uses `$ScratchDisk` but never defines it (L315–319, L504–507) → hive paths resolve against the current drive.
- nano11 hardcodes `C:\scratchdir` for the Tasks path (L400).
- `> null` creates a file literally named `null`.
- nano11 writes `HKLM:\zSYSTEM` with `Set-ItemProperty` (L447) → PowerShell keeps handles, `reg unload` fails without `[gc]::Collect()`.
- Neither script has try/finally: any failure leaves hives loaded and the WIM mounted.
- `oscdimg.exe` downloaded with no hash/signature check.
- nano11's unattend enables **built-in Administrator with a blank password + autologon**.
- Both prompt for a drive letter instead of taking an ISO path (`Mount-DiskImage`).
- Scheduled tasks deleted as XML files offline → orphaned `TaskCache` entries.

---

## 2. Architecture

```
windowsbuilder\
  gamer11.ps1              # entry: params, menu, orchestration, try/finally cleanup
  catalog\
    appx.psd1              # provisioned app removals
    packages.psd1          # DISM package/capability removals
    registry.psd1          # offline registry tweaks (per hive)
    services.psd1          # service Start values
    firstlogon.psd1        # things that only work on a running system
  lib\
    Image.psm1             # mount/unmount/export/split, hive load/unload with GC
    Catalog.psm1           # filter by toggles, conflict resolution, -WhatIf plan printer
  unattend\autounattend.xml  # generated from toggles, local account, no blank passwords
  oscdimg\                 # pinned oscdimg.exe + expected SHA-256 (or use ADK copy)
```

**Data-driven catalog.** Every removal/tweak is one entry:

```powershell
@{ Id='telemetry.allow'; Type='Reg'; Hive='SOFTWARE'; Path='Policies\Microsoft\Windows\DataCollection';
   Name='AllowTelemetry'; Value=0; Kind='DWord'; Category='Privacy'; Risk='Low';
   ConflictsWith=@(); Source='privacy/disable-general-telemetry.md' }
```

Toggles filter the catalog; any entry with `ConflictsWith='Gaming'` is skipped automatically when
Gaming is ON. `-WhatIf` prints the resolved plan (what will be removed/set, and what was skipped and
why) without touching an image.

**Offline vs. first-logon split.** These only work on a live system and go into
`Specialize`/`FirstLogon` scripts: `powercfg` (plan import, hibernate off), `bcdedit` (Setup creates
the installed BCD), `Set-MMAgent`, `Disable-ScheduledTask`, `Set-MpPreference`, optional
`winget` installs.

**Robustness.** ISO path parameter, free-space preflight (~25 GB), edition picker, transcript log,
try/finally that unloads hives (after GC) and runs `dism /Unmount-Image /Discard` on failure,
idempotent re-run, `/Cleanup-Image /StartComponentCleanup /ResetBase`, export only the chosen index.

**Interface.** PowerShell switches + a simple interactive menu (default). Example:

```powershell
.\gamer11.ps1 -Iso D:\Win11_25H2.iso -Gaming On -Updates SecurityOnly -SplitWim
.\gamer11.ps1 -Iso D:\Win11_25H2.iso -WhatIf     # show the resolved plan only
```

---

## 3. Toggle: Gaming (default ON)

### Kept (never removed while ON)
- **Appx:** `Microsoft.WindowsStore`, `Microsoft.StorePurchaseApp`, `Microsoft.DesktopAppInstaller`,
  `Microsoft.GamingApp` (Xbox app), `Microsoft.XboxIdentityProvider`, `Microsoft.Xbox.TCUI`,
  `Microsoft.XboxGamingOverlay` (Game Bar), all frameworks (`VCLibs`, `UI.Xaml`, `NET.Native.*`,
  `WindowsAppRuntime`). Exact-name matching only — no `*Gaming*` wildcards.
  (`Microsoft.XboxApp` = old Console Companion, safe to remove.)
- **Components:** `System32\Microsoft-Edge-Webview` / WebView2 runtime (Xbox app UI), `SystemApps`
  (MSA sign-in broker). Edge browser itself can still go.
- **Services left startable (Manual or default):** `wuauserv`, `BITS`, `DoSvc`, `InstallService`
  (Store/Gaming Services downloads), `ClipSVC`, `LicenseManager` (Game Pass licensing), `AppXSvc`,
  `wlidsvc`, `TokenBroker`, `XblAuthManager`, `XblGameSave`, `XboxNetApiSvc`, `XboxGipSvc` + `xboxgip`
  (controllers), `GameInputSvc`, `iphlpsvc` (Teredo), `BcastDVRUserService` (Game Bar capture).
  The win-config services categories *Microsoft Store*, *Xbox*, *Sign-In Assistant*, *GameInput*
  are excluded as whole blocks.

### Forced off / blocked while Gaming is ON (documented conflicts)
| Option | Why it conflicts | Source |
| --- | --- | --- |
| Disable Windows Firewall / `mpssvc`, `BFE`, `IKEEXT`, `KeyIso` | `XboxNetApiSvc` depends on them | services doc, Xbox table |
| Disable IPv6 / `Tcpip6`, IP Helper | Teredo is needed for Xbox networking (party chat, online play NAT) | network/ipv6.md, services doc |
| `NtfsDisableEncryption = 1` | Xbox game installs fail with `0x8007177E` | security/disable-bitlocker-efs.md |
| `MicrosoftAccount\DisableUserAuth`, `NoConnectedUser = 3` | `wlidsvc` refuses MSA auth → no Xbox/Store sign-in | privacy/microsoft-accounts.md |
| Disable Store app updates | Online titles refuse to launch when out of date | security/windows-update.md |
| Background apps "Force Deny" | Breaks UWP background tasks/notifications | privacy/disable-background-apps.md |
| System-wide process mitigations | Can break anti-cheat, launchers, overlays | security/process-mitigations.md |
| Disable time sync | Xbox Live auth needs a correct clock | privacy/disable-time-sync.md |
| Disable `XblGameSave` task/service | Cloud saves stop | services doc |
| `AllowAutoGameMode = 0` / `AutoGameModeEnabled = 0` | Either one blocks Game Mode (AND check) | system/game-mode.md |
| nano11 WinSxS rebuild, DriverStore/font pruning | Breaks Gaming Services, FoD (.NET 3.5), runtimes | nano11 |

### Gaming extras
- Game Bar background recording off (`HKCU\...\GameDVR\AppCaptureEnabled = 0`,
  `HistoricalCaptureEnabled = 0`). The Game Bar itself stays, so Game Mode and capture still work.
- **Gaming Services** isn't in the ISO, so it can't be pre-provisioned. The Xbox app installs it on first
  launch. Optional: a best-effort FirstLogon `winget install --source msstore` for Gaming Services + Xbox
  app when online.
- Anti-cheat note: some Game Pass titles (e.g. Call of Duty / Ricochet) require **TPM 2.0 + Secure Boot**.
  The requirement bypasses only *allow* installing on unsupported hardware. They don't break machines that have both.

---

## 4. Toggle: Updates (default `SecurityOnly`)

Never delete WU services. That breaks Store and Gaming Services installs.

| Mode | What it does |
| --- | --- |
| `On` | Stock Windows Update behavior. |
| `SecurityOnly` | The win-config "Security Only" preset: pin release via `TargetReleaseVersion`/`ProductVersion`, keep monthly quality/security updates, exclude WU drivers (`ExcludeWUDriversInQualityUpdate`), block optional content/CFR/preview, MRT not offered through WU. |
| `Manual` | `NoAutoUpdate = 1`, release pinned, drivers excluded; services stay **Manual** so the Store and manual "Check for updates" still work. |
| `Off` (hard) | nano11-style blocking (`DoNotConnectToWindowsUpdateInternetLocations`, `DisableWindowsUpdateAccess`, WSUS→localhost). **Only selectable when Gaming = Off.** From memory, the policy text warns this can stop Store connectivity, and WSUS redirection is a known way to break Store downloads. Check both during the VM test. |

Always set: Delivery Optimization `DODownloadMode = 0` (HTTP only, no P2P upload) instead of disabling `DoSvc`.
Optional build-time injection of local `.msu` packages (from the tiny11 app idea), SHA-256 logged.

---

## 5. Privacy and debloat (from win-config)

- **Telemetry policies:** `AllowTelemetry`, `DoNotShowFeedbackNotifications`, `DisableInventory`, CEIP
  (`SQMClient\CEIPEnable = 0`), advertising ID, tailored experiences, inking/typing collection,
  online speech, `DisableOneSettingsDownloads`, PowerShell telemetry opt-out, DiagTrack/`dmwappushservice` off.
  **Caveat (from the doc):** `AllowTelemetry = 0` is honored only on Enterprise/Education. On Home/Pro
  it acts as *Required* (1).
- **Consumer content:** suggestions/tips/Spotlight (ContentDeliveryManager set), `DisableWindowsConsumerFeatures`,
  `DisableCloudOptimizedContent`, Start pins cleared, Widgets/News off, search box web suggestions off.
- **AI:** Copilot and Recall off (policies + appx).
- **Activity history, clipboard cloud sync, cross-device / Phone Link, Find My Device, location** (location
  optional), app-access defaults for camera/mic left to the user.
- **WER** reporting off, `SettingsPageVisibility` left alone (unlike nano11, which hides the WU/Defender pages).
- **Scheduled tasks** (at FirstLogon via `Disable-ScheduledTask`): CEIP, Compatibility Appraiser,
  ProgramDataUpdater, Autochk Proxy, Feedback, Census, WER QueueReporting. **Not** InstallService or XblGameSave tasks.
- **Appx removed:** Clipchamp, Bing News/Weather/Search, GetHelp, Getstarted, OfficeHub, Solitaire,
  People, PowerAutomate, Todos, Maps, Alarms, Feedback Hub, Family, QuickAssist, Teams, Outlook (new),
  Mail/Calendar, Copilot, DevHome, YourPhone/CrossDevice, Zune Music/Video, Sound Recorder,
  StartExperiencesApp. Paint, Notepad, Photos, Camera, Terminal and codec extensions (HEVC/AV1/VP9) are
  **kept by default**: games and launchers use the codecs, and the rest are small.
- **Removed components:** OneDrive setup, Edge browser (not WebView), IE optional, WordPad, Steps Recorder,
  Math Input, Media Player legacy (optional).
- **Image size:** export single index, `ResetBase`, ESD/recovery compression.

## 6. Hardening

- **No blank-password Administrator.** The unattend creates a local user and prompts for a password at OOBE.
  The built-in Administrator stays disabled. `BypassNRO` for local-account setup.
- **UAC stays on.** Firewall stays on. SMBv1 off, LLMNR/NetBIOS-over-TCP/mDNS off, WPAD off,
  Remote Desktop + Remote Assistance off, AutoPlay/AutoRun off, Guest disabled, password reveal button off.
- **Defender (default):** keep the win-config *"Configured"* privacy preset: real-time AV, behavior
  monitoring and PUA block stay on; MAPS reporting, sample submission, Block-at-First-Sight and core-service
  telemetry/ECS go off. Full Defender removal only as an explicit opt-in.
- **BitLocker:** `PreventDeviceEncryption` (auto-encryption off) is a toggle, not forced. EFS stays enabled (Xbox installs).
- **VBS/HVCI:** stays on by default. "Off for FPS" is an explicit opt-in with the security trade-off printed.
  Note: a UEFI-locked VBS policy overrides the registry (doc).

## 7. Performance (evidence-backed only)

| Tweak | Where | Source |
| --- | --- | --- |
| High-performance power plan clone: core parking off, USB selective suspend off, PCIe ASPM off, disk/display sleep off (desktop profile; laptops keep Balanced) | FirstLogon `powercfg` | power/power-plan.md |
| Hibernation + Fast Startup off (desktop) | FirstLogon | power/disable-hibernation.md |
| Game Mode **kept on**; HAGS left at Win11 default (`HwSchMode` 0 = on when the driver supports it); FSO left default | — (deliberately untouched) | game-mode.md, hags.md, fso.md |
| Game Bar background capture off | Default user hive | disable-xbox-game-bar.md |
| Windows Search indexer → Manual (optional), SysMain kept (memory compression relies on it) | Services | disable-windows-search.md, memory-compression.md |
| NIC power saving off (FirstLogon, per-adapter) | FirstLogon | power/disable-nic-power-savings.md |
| Background-app/consumer-content noise reduction | Policies | privacy docs |

Deliberately **skipped**: `Win32PrioritySeparation`, MMCSS, timer/kernel/DWM/DXG values, service splitting,
BCD timer tweaks. The docs are research notes with no recommended value, and the defaults are fine.

---

## 8. 8 GB USB output

- About 7.2 GiB is usable on an "8 GB" stick. UEFI boot media uses **FAT32 → 4 GiB per-file limit**.
- Build steps: export the chosen index only → `/Compress:recovery` (ESD). If `install.*` is still > 3.9 GiB,
  `/Split-Image` into `install.swm` parts of 3800 MB (Setup accepts `.swm`). Trim boot.wim to the setup index.
- **Hard size check:** the build fails if the media is larger than 7.0 GiB.
- ~~USB writer~~ dropped (ISO only); flash with Rufus or similar.
- Partitioning in the unattend stays **interactive**, so plugging the stick into the wrong PC cannot wipe its disk silently.

## 9. Verification

- Local (now): PowerShell parse check, PSScriptAnalyzer, `-WhatIf` plan output for each toggle combination,
  catalog conflict tests (for example, Gaming ON must never include `XboxNetApiSvc` disable).
- **Real acceptance needs a Windows 11 ISO, ~25 GB scratch space and a Hyper-V VM.** None are in the folder yet:
  1. Install from the built media (and from USB on real hardware).
  2. Store opens; Xbox app signs in; Gaming Services installs.
  3. Xbox app → Settings → Networking: Teredo/NAT check passes.
  4. A Game Pass title installs and launches (Forza Horizon / Halo).
  5. Windows Update behaves as the selected mode says.
  6. Media size < 7.0 GiB, and `install.swm` boots from FAT32.

## 10. Build order

1. Catalog schema + loader + `-WhatIf` resolver (with conflict tests).
2. Image pipeline (mount/hives/try-finally/export/split/ISO) using tiny11's flow.
3. Catalog content: appx, packages, registry, services, tasks — each entry tagged with its source doc.
4. Unattend generator + FirstLogon scripts (power plan, tasks, Defender preset, optional winget).
5. `-SplitWim` option + size check.
6. README with the toggle matrix and what each mode breaks.

## Decisions (answered)
1. **Target: Windows 11 Pro 26H2.** Telemetry floor is *Required* (level 1). Policies are still set for
   everything else. Package names are resolved by query at build time, not hardcoded versions.
2. **Interface: PowerShell switches + interactive menu.**
3. **Output: ISO only.** The USB writer (section 8) is dropped. The ISO still targets an 8 GB stick:
   single index, ESD compression, hard < 7.0 GiB check, and optional `-SplitWim` for FAT32 flashing tools
   (Rufus can also use its NTFS + UEFI:NTFS mode for > 4 GiB files).
4. **Defender: privacy preset by default, plus opt-in full removal.** Removal is offered only when the Gaming
   toggle is Off, as agreed. It doesn't break Game Pass itself, so this gate can be relaxed if wanted.

## Implementation notes (what changed vs. this plan, 2026-12-02)

- `-WhatIf` is `-PlanOnly`. `-SelfTest` checks all 1024 toggle combinations, parses the generated first-boot scripts and validates the answer file.
- **oscdimg:** the copy on Microsoft's symbol server (v2.56) turned out to be *unsigned*, so it is never downloaded or run.
  - A validly signed ADK copy or `-Oscdimg <path>` builds a BIOS + UEFI ISO.
  - Otherwise the built-in IMAPI2 writes a UEFI-only UDF ISO. Its multi-boot-entry API fails from PowerShell.
- **Kept, not removed:** Media Player (ZuneMusic) and EdgeUpdate (keeps WebView2 patched).
- **Late size-only steps don't fail the build:** `/ResetBase` and capability removal warn and continue. An ISO over 7 GiB is still written, with exit code 6.
- **First-boot scripts and the answer file are generated in `lib\Setup.psm1`.**
- **The README contains the toggle matrix.**
