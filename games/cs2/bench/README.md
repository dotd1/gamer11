# CS2 benchmark scripts

`affinity_sweep.py` launches CS2 through Steam, plays the Dust2 workshop benchmark and measures every frame
with PresentMon (avg, P1, 1% / 0.1% low, 1-second max P95). Results go to `results\runs.csv` and `results\raw\`.

Put in `tools\` (ignored by git): PresentMon 1.10 (`PresentMon-1.10.0-x64.exe`) and, if you have no Python
on PATH, an embeddable Python at `tools\python-pkg\tools\python.exe`.

| Script | Use |
| --- | --- |
| `logon-bench.ps1 -Tag <name>` | 3 runs with everything else closed. `-RegisterAtLogon` registers a one-time task so the runs start after a reboot (for settings that need one, like HAGS). |
| `timer-ab-bench.ps1` | TimerSet off/on/off/on/off/on, 1 run each, logs the real timer resolution before each run. |
| `gpu-uv-bench.ps1 -Cap <MHz> -Tag <name>` | Runs with an nvidia-smi clock cap (`-Cap 0` = stock) and logs GPU temp/fan/power/clock every second plus GPU driver errors. |

Rules that mattered in testing:
- Same background apps on both sides of an A/B. Claude desktop open on one side only flipped a HAGS verdict.
- Interleave A/B runs when you can, and judge on P1 and 1-second max P95. 0.1% low is too noisy on its own.
- Steam can ignore a launch request while an earlier one is stuck; the sweep re-sends it after 30 s.

Results on the test PC (5700X3D, RTX 3060): HAGS on +4% avg FPS with the same lows; TimerSet 0.5 ms same avg,
slightly steadier frames; GPU undervolt see `oc\README.md`.
