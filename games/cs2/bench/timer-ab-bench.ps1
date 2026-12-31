# One-shot task: A/B test TimerSet (0.5 ms timer resolution) vs no TimerSet in CS2.
# Interleaved off/on/off/on/off/on, 1 run each, Claude desktop closed.
# At the end TimerSet is running again (as at startup) and CS2 is closed ("quit to desktop").
param(
    [string]$TimerExe = (Join-Path $env:LOCALAPPDATA 'Programs\TimerTool\TimerSet.exe'),
    [string]$TimerArgs = '-t 5065',
    [string]$SteamLauncher = (Join-Path ${env:ProgramFiles(x86)} 'Steam\steam_lite.ps1'),
    [string]$Python = $(if (Test-Path "$PSScriptRoot\tools\python-pkg\tools\python.exe") { "$PSScriptRoot\tools\python-pkg\tools\python.exe" } else { 'python' }),
    [string]$PresentMon = "$PSScriptRoot\tools\PresentMon-1.10.0-x64.exe")
$repo = $PSScriptRoot
New-Item -ItemType Directory -Force (Join-Path $repo results) | Out-Null
$log  = Join-Path $repo 'results\timer-ab.log'
$timerExe = $TimerExe
$timerDir = Split-Path $TimerExe
Unregister-ScheduledTask -TaskName 'CS2 timer AB bench' -Confirm:$false -ErrorAction SilentlyContinue
Set-Location $repo

Add-Type -Namespace Nt -Name Timer -MemberDefinition @'
[DllImport("ntdll.dll")] public static extern int NtQueryTimerResolution(out uint min, out uint max, out uint cur);
'@
function Get-TimerRes { $a=0;$b=0;$c=0; [void][Nt.Timer]::NtQueryTimerResolution([ref]$a,[ref]$b,[ref]$c); '{0:N4} ms' -f ($c/10000) }

"timer A/B start $(Get-Date)" | Out-File $log
# close Claude desktop as the user asked, so it can't disturb the runs
Get-Process claude -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep 10
Add-Content $log "Claude processes after close: $(@(Get-Process claude -ea 0).Count)"
if (-not (Get-Process steam -ErrorAction SilentlyContinue)) {
    if (Test-Path $SteamLauncher) { Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$SteamLauncher`"" -WindowStyle Minimized } else { Start-Process 'steam://open/main' }
    Start-Sleep 120
}
$start = Get-Date
$rtss = 'C:\Program Files (x86)\RivaTuner Statistics Server\RTSS.exe'
Stop-Process -Name RTSS, RTSSHooksLoader64 -Force -ErrorAction SilentlyContinue
try {
    foreach ($round in 1..3) {
        foreach ($mode in 'off', 'on') {
            if ($mode -eq 'off') {
                Stop-Process -Name TimerSet -Force -ErrorAction SilentlyContinue
            } elseif (-not (Get-Process TimerSet -ErrorAction SilentlyContinue)) {
                Start-Process $timerExe -ArgumentList $TimerArgs -WorkingDirectory $timerDir -WindowStyle Hidden
            }
            Start-Sleep 5
            Add-Content $log "`n=== round $round, TimerSet $mode, resolution before CS2: $(Get-TimerRes) ==="
            & $Python -u affinity_sweep.py winset --configs 'gm0+1-7@high' --tag "timer-$mode" --runs 1 --presentmon $PresentMon *>> $log
        }
    }
} finally {
    if (-not (Get-Process TimerSet -ErrorAction SilentlyContinue)) {
        Start-Process $timerExe -ArgumentList $TimerArgs -WorkingDirectory $timerDir -WindowStyle Hidden
    }
    Start-Process $rtss
    Stop-Process -Name cs2 -Force -ErrorAction SilentlyContinue   # quit to desktop = finished
}
$whea = @(Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Microsoft-Windows-WHEA-Logger'; StartTime=$start} -ErrorAction SilentlyContinue)
Add-Content $log "WHEA errors during test: $($whea.Count)"
Add-Content $log "TimerSet running at end: $([bool](Get-Process TimerSet -ea 0)), resolution $(Get-TimerRes)"
Add-Content $log 'TIMER AB DONE'
