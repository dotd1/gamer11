# Unattended CS2 benchmark (affinity_sweep.py winset) meant to run from a one-time scheduled task,
# e.g. at logon after a reboot that applied a setting (HAGS, BIOS change...), so nothing else is open.
# Closes Claude desktop, turns off the RTSS cap during the runs, quits CS2 at the end (= finished).
#
#   .\logon-bench.ps1 -Tag hags-on                      # run now
#   .\logon-bench.ps1 -Tag hags-off -RegisterAtLogon    # register a one-time logon task, then reboot
#
# Results: results\runs.csv (one row per run) and results\<Tag>.log
param(
    [Parameter(Mandatory)][string]$Tag,
    [int]$Runs = 3,
    [string]$Configs = 'gm0+1-7@high',
    [int]$WaitSeconds = 150,   # after logon: let Steam log in and GPU tools apply their profile
    [string]$SteamLauncher = (Join-Path ${env:ProgramFiles(x86)} 'Steam\steam_lite.ps1'),
    [string]$Python = $(if (Test-Path "$PSScriptRoot\tools\python-pkg\tools\python.exe") { "$PSScriptRoot\tools\python-pkg\tools\python.exe" } else { 'python' }),
    [string]$PresentMon = "$PSScriptRoot\tools\PresentMon-1.10.0-x64.exe",
    [string]$Rtss = 'C:\Program Files (x86)\RivaTuner Statistics Server\RTSS.exe',
    [switch]$RegisterAtLogon
)
$taskName = "CS2 bench $Tag"
if ($RegisterAtLogon) {
    $arg = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Minimized -File `"$PSCommandPath`" -Tag $Tag -Runs $Runs -Configs '$Configs'"
    $a = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $arg
    $t = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
    $p = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Highest
    $s = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Hours 2) -AllowStartIfOnBatteries
    Register-ScheduledTask -TaskName $taskName -Action $a -Trigger $t -Principal $p -Settings $s -Force | Out-Null
    Write-Host "Registered '$taskName'. Reboot, log in and leave the PC alone." -ForegroundColor Green
    return
}
Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue   # one-shot
Set-Location $PSScriptRoot
New-Item -ItemType Directory -Force results | Out-Null
$log = Join-Path $PSScriptRoot "results\$Tag.log"
$hags = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name HwSchMode -ErrorAction SilentlyContinue).HwSchMode
"bench $Tag start $(Get-Date); HwSchMode=$hags (1 = HAGS off, 2 = on)" | Out-File $log
Get-Process claude -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
if (-not (Get-Process steam -ErrorAction SilentlyContinue)) {
    # steam_lite.ps1 restarts Steam when it is already running, so only call it when it is not
    if (Test-Path $SteamLauncher) { Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$SteamLauncher`"" -WindowStyle Minimized }
    else { Start-Process 'steam://open/main' }
}
Start-Sleep $WaitSeconds
Add-Content $log "Claude processes: $(@(Get-Process claude -ea 0).Count), Steam running: $([bool](Get-Process steam -ea 0))"
$start = Get-Date
Stop-Process -Name RTSS, RTSSHooksLoader64 -Force -ErrorAction SilentlyContinue   # an fps cap would hide differences
try {
    & $Python -u affinity_sweep.py winset --configs $Configs --tag $Tag --runs $Runs --presentmon $PresentMon *>> $log
} finally {
    if (Test-Path $Rtss) { Start-Process $Rtss }
    Stop-Process -Name cs2 -Force -ErrorAction SilentlyContinue   # back on the desktop = finished
}
$whea = @(Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Microsoft-Windows-WHEA-Logger'; StartTime=$start} -ErrorAction SilentlyContinue)
Add-Content $log "WHEA errors during test: $($whea.Count)"
Add-Content $log 'BENCH DONE'
