# BIOS and OS tweak triage for CS2 frametimes

**This PC:** Ryzen 7 5700X3D (AM4, one CCD, SMT off), MSI X570-A PRO BIOS H.R1 (AGESA 1.2.0.F), 2x8 GB DDR4-3200 Corsair ver 4.31 (acts like C-die), RTX 3060, 1440p 360 Hz, Windows 11.
The earlier version of this file assumed AM5. AM5-only and dual-CCD notes don't apply here.

Sources read on 2026-12-08: BoringBoredom PC-Optimization-Hub README, Revision BIOS Tweaking Guide (ASUS/Intel), RobbFPS BIOS Optimization Guide (Notion), Blur Busters threads p=109710 and p=111623.
The first (AM5) version is not kept here.

## Rules for every test

1. Change **one** thing. Ask before changing anything on the PC.
2. Before a BIOS test, stop the FACEIT driver (`sc.exe stop FACEIT`, FACEITService). Export SCEWIN before and after.
3. SCEWIN imports hold **only the block(s) for that one setting**. Never import a whole export. Never write memory timings or voltages through SCEWIN, because that caused no-POSTs here. Type those in the BIOS by hand.
4. Reboot into the BIOS: `shutdown /r /fw /f /t 10`, then F10 → Yes.
5. Benchmark: **Claude desktop and other Electron apps closed**, RTSS cap off. Start it from a logon or one-time scheduled task so nothing is open. Run 3+ times, **interleaved A/B/A/B** if possible.
6. Main metrics: **P1 and 1s-max P95**. 0.1% low is very noisy (it swings 80–160 between identical runs). Keep a change only if it beats the noise below in every pair.

## Current baseline (2026-12-08, HAGS on, TimerSet 0.5 ms, CO −15, XMP plus safe secondaries)

| Metric | Value | Run-to-run noise |
|---|---|---|
| Avg FPS | 561 | ±3 |
| P1 | 222 | ±2 |
| 1% low | 210 | ±3 (single-run hitches drop it to ~55) |
| 1s-max P95 | 6.3 ms | ±0.3 ms |
| 0.1% low | 80–160 | very high; ignore unless all runs agree |

The older "pre-tune" baseline (avg 545.5, 1% low 200.5, 0.1% low ~17) was taken with Claude desktop open, so it isn't comparable.

## Already done or already set (don't retest)

| Item | State | Result / evidence |
|---|---|---|
| RAM | A-XMP Profile 1, tRC 64, tWR 20, tWTR 4/10, tRRD 5/7, tRTP 10, tFAW 28, tRFC Auto (560) | y-cruncher 10 min passed, 0 WHEA. tRFC 400 = no boot. Tighter secondaries crashed apps. |
| Curve Optimizer | −15 in BIOS (−30 failed, the −30 startup task is paused) | |
| HAGS | On | Clean A/B: +4% avg, same lows and spikes |
| Timer resolution | TimerSet `-t 5065` at startup, GlobalTimerResolutionRequests=1 | A/B: same avg, steadier spikes and 0.1% lows |
| Game Mode | Off | Earlier A/B: no gain |
| SMT | Off | |
| Global C-state Control | **Disabled** (SCEWIN export) | Already applied |
| PCIe ASPM (CPU PCIe, ASPM Support, ASPM Mode Control) | **Disabled** | Already applied |
| Resizable BAR / Above 4G | Enabled | Keep (needed for ReBAR) |
| bcdedit `useplatformclock` / `disabledynamictick` | Not set | Correct: Windows uses TSC. HPET in BIOS stays Enabled, which is harmless. |
| CS2 benchmark script | Re-sends the Steam launch request if CS2 doesn't appear in 30 s | Fixes the stuck launch |

## A. Safe to test next (reversible, low risk)

| # | Tweak | Where / exact field | Expected effect |
|---|---|---|---|
| 1 | Mouse and keyboard on **CPU-attached** rear USB ports, no hubs | Physical. Find which rear ports hang off the CPU's USB controller with USB Device Tree Viewer (the rest go through the X570 chipset) | Input latency, not FPS. Can't be measured with PresentMon. |
| 2 | Turn off unused onboard devices | BIOS: Settings → Advanced → Integrated Peripherals: HD Audio (only if you use USB/other audio), unused SATA ports; Onboard LED off | Small DPC gains at best. Expect no FPS change. |
| 3 | Network PXE / LAN option ROM off | BIOS: Settings → Advanced → Integrated Peripherals → LAN Option ROM = Disabled | Boot time only |
| 4 | Remove RGB / peripheral software you don't need | Windows | Fewer background wakeups |
| 5 | Background app audit (Autoruns, Process Explorer) | Windows | Claude desktop was the biggest stutter source found so far. Close Electron apps while playing. Don't touch security or FACEIT services. |
| 6 | NIC interrupt moderation off | Device Manager → NIC → Advanced | Network latency. Check ping and CPU use. |
| 7 | FPS cap from 1% lows | In game / RTSS | P1 ≈ 222 and 1% low ≈ 210, so a cap around **200–210** gives very flat frametimes. The current 324 cap rarely holds in fights. Reflex On. Test cap vs no cap. |
| 8 | Power Supply Idle Control = Typical Current Idle | BIOS: OC → Advanced CPU Configuration (or AMD CBS) | AM4-specific. Mainly stability at idle with CO. No FPS gain expected. |

## B. Risky: one at a time, SCEWIN backup ready, know the Clear CMOS path

| Tweak | Risk on this PC |
|---|---|
| DF Cstates = Disabled, APBDIS = 1 (fixed SoC P-state) | Hidden AMD CBS items, needs SCEWIN partial import. Can reduce fabric latency jitter; raises idle power. FCLK is 1600 1:1, so effect is small. |
| CPPC / Preferred Cores off | One CCD with SMT off, so expect nothing. Only as an A/B. |
| Isochronous Support, AB Clock Gating, PCIB Clock Run, Power Loading | Hidden chipset power features. Isochronous can affect audio/USB timing. Test one by one. |
| Any memory change (Power Down Mode, Gear Down off, timings) | This kit crashes apps on tight secondaries. Stress test with y-cruncher before benchmarking. Type values in the BIOS, never via SCEWIN. |
| Curve Optimizer beyond −15 | −30 caused a crash storm. −20/−25 passed y-cruncher but not daily use. |

## C. Skip (no benefit for CS2 here, Intel-only, or real risk)

- **FACEIT requirements:** TPM 2.0, Secure Boot, IOMMU/DMA protection, SVM, VBS/HVCI (Memory Integrity), Hyper-V services. **VBS/HVCI off is not an option on this PC**, because FACEIT checks HVCI.
- **CSM / Legacy boot, Above 4G off:** can make the GPT install unbootable and disables ReBAR.
- **NX off, Legacy USB / XHCI hand-off off, Limit CPUID:** can stop Windows booting or lock you out of the BIOS.
- **Forced PCIe Gen3, Opcache off, PBO "Ultra" phase response, modded BIOS, EnableLUA=0, stripped ISOs, ReservedCpuSets.**
- **Intel-only items:** SpeedStep/Speed Shift, PCH options, Thunderbolt, Thermal Monitor, Interrupt Redirection, C6DRAM, PCI Latency Timer 248, USB FullSpeed.
- **Dual-CCD core-parking advice:** the 5700X3D has one CCD.
- **Static all-core OC:** the 5700X3D is multiplier-locked. Curve Optimizer is the only tuning knob.

## Suggested next order

1. FPS cap test: cap 205 vs no cap (Reflex on), interleaved, Claude closed.
2. USB ports and peripheral software (no BIOS visit).
3. Unused onboard devices off (BIOS UI).
4. Only then, the B list, one item per BIOS visit: DF Cstates → APBDIS → CPPC.

---

CONTEXT FOR THE ASSISTANT: benchmark = `games\cs2\bench\affinity_sweep.py winset --configs gm0+1-7@high`, logs in `games\cs2\bench\results\`. Style: short plain steps, exact BIOS field names and values in a table, one change at a time, ask before changing anything.
