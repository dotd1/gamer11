# Timer resolution sweep

`timer_latency_sweep.ps1` finds the timer resolution with the steadiest `Sleep(1)` on *your* PC. For each value it:
1. sets the resolution with TimerSet
2. measures `Sleep(1)` with `zwt.exe`
3. marks the row with the lowest standard deviation with `*` in the CSV

```powershell
# run a CPU load (e.g. prime95) in parallel if you want to measure under load
.\timer_latency_sweep.ps1 -Start 5000 -End 5300 -Increment 5 -RampSeconds 5 -DurationSeconds 10 `
    -TimerSetPath "$env:LOCALAPPDATA\Programs\TimerTool\TimerSet.exe" -ZwtPath <path to zwt.exe>
```

- `zwt.exe` and prime95 are not included. Use your own copies.
- `timer_latency_results.csv` holds the build PC's results. The best value, 5065, is set by gamer11's
  post-install (`-t 5065` in the TimerSet startup shortcut).
- 5065 was the **last** value of that sweep. The real optimum may lie above it, so extend `-End` when you re-measure.
- On Windows 11 a process's timer request only applies to that process, unless
  `HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\kernel\GlobalTimerResolutionRequests` (DWORD) is 1.
  gamer11 does not set it; the build PC doesn't have it either.
