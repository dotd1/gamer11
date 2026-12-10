# CS2 SpikeWatch

`cs2-spikewatch.ps1` watches CS2 for frame spikes and, for each one, records what the rest of the PC was doing:
driver DPC/ISR time per core, disk and hard page faults, busy processes, CPU/GPU load, clocks and limits
(HWiNFO shared memory), VRAM and Windows error events. It prints a verdict per spike and writes
`spikes\spikes.csv` plus one detail file per spike.

Setup:
- Elevated PowerShell (PowerShell 7 keeps up better at high FPS).
- CS2 launch option `-condebug`, so CS2 writes its own "Framerate spike report" to `console.log`.
- Optional: put PresentMon 2.x (`PresentMon-2.x.x-x64.exe`) in `PresentMon\` for per-frame timing.
- Optional: HWiNFO with Shared Memory Support on, polling 250-500 ms.

```powershell
.\cs2-spikewatch.ps1                  # watch until Ctrl+C
.\cs2-spikewatch.ps1 -MinSpikeMs 50
.\cs2-spikewatch.ps1 -Wpr             # also save a WPR trace per spike (max 3)
.\cs2-spikewatch.ps1 -Test            # self-test, CS2 not needed
```

Reading the results:
- Trust spikes that CS2's own report also shows. A PresentMon-only "frame" of several seconds with no CS2 report
  usually means the game was in the background (alt-tab, menu), not a freeze.
- Big hard-fault bursts (20,000+/s) right before a spike point to memory being read back from disk. Memory
  "cleaner" tools that empty working sets or the standby list while you play cause exactly this.
- Close Claude desktop / other Electron apps while playing; they caused 1 s freezes in testing.

PresentMon is tied to the watcher's window: closing the window (X) also ends PresentMon.
