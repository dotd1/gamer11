# oc: CPU / GPU tuning and clock viewers

Tested on a Ryzen 7 5700X3D (AM4, MSI X570) and an RTX 3060. Run everything from an **elevated** PowerShell.
If an anti-cheat driver blocks hardware access (ZenStates scripts), stop it first (`sc.exe stop FACEIT`), never disable it.

Post-install (`pi.oc`) puts these scripts in `C:\Tools\oc` with SMUDebugTool and ryzen-smu-cli next to them, y-cruncher in `C:\Tools\y-cruncher`,
plus ZenTimings, CoreCycler, nvidiaProfileInspector and HWiNFO, with shortcuts in the Start menu folder **oc**.
By hand: put SMUDebugTool (for `ZenStates-Core.dll`) in `oc\SMUDebugTool\`, or pass `-ZenStatesDll` / set `ZENSTATES_DLL`.
For `cpu-loadtest.ps1`, turn on HWiNFO's REST API (Settings, port 8080).
`oc\results\` and `oc\SMUDebugTool\` are ignored by git.

## Change settings

| Script | What it does |
| --- | --- |
| `cpu-co.ps1` | Read or set the live Curve Optimizer per core (`-Set -15`, `-PerCore "-20,-15,..."`). Live only, lost on reboot; refuses values outside -30..0. |
| `co_search.py` | Steps CO more negative (`python co_search.py -15 -20 -25`), stress-tests each step with y-cruncher + HWiNFO + single-core hash checks + WHEA, stops at the first failure and restores the last good value. Set `YCRUNCHER` to your y-cruncher.exe. |
| `ycruncher_hwinfo.py` | y-cruncher stress run while logging HWiNFO sensors (HWiNFO with Shared Memory Support on). |
| `co-at-startup.ps1` | Applies a live CO with ryzen-smu-cli (`-Offset -15` or `-PerCore`) and logs the read-back; for a startup task. Put ryzen-smu-cli in `oc\ryzen-smu-cli\`. |
| `cpu-loadtest.ps1` | y-cruncher 1b all-core run, sampling effective clocks, power, Vcore, Tctl, TDC/EDC and HTC from a HWiNFO JSON API every 2 s; prints avg/min/max under load. |
| `gpu-undervolt.ps1` | NVIDIA undervolt as "offset + clock cap": `-Apply` caps the core clock (default 1800 MHz) now and at every logon; you add a +offset (e.g. +150 MHz) to the VF curve in Vain Tools / Afterburner. `-Remove` undoes the cap. Set the offset back to 0 **before** removing the cap. |

## View only (`view\`, changes nothing)

| Script | Shows |
| --- | --- |
| `view\ram-timings.ps1` | DDR4 timings the memory controller is really running, per channel (tCL ... tRFC). Use it to check that BIOS timings applied. |
| `view\hwinfo-sensors.ps1` | Any HWiNFO sensor from shared memory, filtered by regex (`-Filter 'Tctl|Effective Clock'`), or all to CSV. |
| `view\gpu-clocks.ps1` | GPU core/memory clock, temperature, power, fan, load and what limits the clock, every second (`-Once`, `-CsvPath`). |
| `cpu-co.ps1` (no arguments) | Current Curve Optimizer per core. |

## Notes

`bios-os-tweak-triage.md`: which BIOS and Windows tweaks are worth testing on an AM4 X3D for CS2 frametimes, in what order, and how to test them.

## Results on the test PC

| Change | Result (CS2, 3 runs each, nothing else open) |
| --- | --- |
| CO -15 all cores | Stable (y-cruncher 10 min, 0 WHEA). -30 crashed in daily use. |
| RTX 3060 cap 1800 MHz + 150 MHz curve offset | 84.7 -> 68.6 C, 128 -> 102 W, 548 -> 554 fps, 0 driver errors. Cap alone: only -1.6 C. |
