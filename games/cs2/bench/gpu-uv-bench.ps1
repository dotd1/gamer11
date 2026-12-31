# One-shot task: CS2 benchmark with the GPU clock capped (nvidia-smi -lgc 0,<cap>) and GPU telemetry logged.
# Closes Claude desktop first, quits CS2 at the end so you see it finished. -Cap 0 = stock clocks (nvidia-smi -rgc).
# Pair it with oc\gpu-undervolt.ps1. A/B example: .\gpu-uv-bench.ps1 -Cap 0 -Tag gpu-stock; .\gpu-uv-bench.ps1 -Cap 1800 -Tag gpu-uv150
param(
    [int]$Cap = 1800,
    [string]$Tag = 'gpu-cap1800',
    [string]$SteamLauncher = (Join-Path ${env:ProgramFiles(x86)} 'Steam\steam_lite.ps1'),
    [string]$Python = $(if (Test-Path "$PSScriptRoot\tools\python-pkg\tools\python.exe") { "$PSScriptRoot\tools\python-pkg\tools\python.exe" } else { 'python' }),
    [string]$PresentMon = "$PSScriptRoot\tools\PresentMon-1.10.0-x64.exe")
$repo = $PSScriptRoot
New-Item -ItemType Directory -Force (Join-Path $repo results) | Out-Null
$log  = Join-Path $repo "results\$Tag.log"
$tele = Join-Path $repo "results\$Tag-gpu.csv"
Unregister-ScheduledTask -TaskName 'CS2 GPU UV bench' -Confirm:$false -ErrorAction SilentlyContinue
Set-Location $repo
"GPU bench $Tag start $(Get-Date)" | Out-File $log
Get-Process claude -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep 10
Add-Content $log "Claude processes after close: $(@(Get-Process claude -ea 0).Count)"
if ($Cap -gt 0) { & nvidia-smi -lgc "0,$Cap" *>> $log } else { & nvidia-smi -rgc *>> $log }
if (-not (Get-Process steam -ErrorAction SilentlyContinue)) {
    if (Test-Path $SteamLauncher) { Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$SteamLauncher`"" -WindowStyle Minimized } else { Start-Process 'steam://open/main' }
    Start-Sleep 120
}
$start = Get-Date
# GPU telemetry every second while the benchmark runs
$smi = Start-Process nvidia-smi -ArgumentList '--query-gpu=timestamp,temperature.gpu,fan.speed,power.draw,clocks.gr,clocks.mem,utilization.gpu,clocks_throttle_reasons.active', '--format=csv', '-l', '1', '-f', "`"$tele`"" -WindowStyle Hidden -PassThru
$rtss = 'C:\Program Files (x86)\RivaTuner Statistics Server\RTSS.exe'
Stop-Process -Name RTSS, RTSSHooksLoader64 -Force -ErrorAction SilentlyContinue
try {
    & $Python -u affinity_sweep.py winset --configs 'gm0+1-7@high' --tag $Tag --runs 3 --presentmon $PresentMon *>> $log
} finally {
    Stop-Process -Id $smi.Id -Force -ErrorAction SilentlyContinue
    Start-Process $rtss
    Stop-Process -Name cs2 -Force -ErrorAction SilentlyContinue   # quit to desktop = finished
}
$whea = @(Get-WinEvent -FilterHashtable @{LogName='System'; ProviderName='Microsoft-Windows-WHEA-Logger'; StartTime=$start} -ErrorAction SilentlyContinue)
Add-Content $log "WHEA errors during test: $($whea.Count)"
# GPU driver errors / resets (a too-aggressive undervolt shows up here first)
$drv = @(Get-WinEvent -FilterHashtable @{LogName='System'; StartTime=$start} -ErrorAction SilentlyContinue | Where-Object { $_.ProviderName -eq 'nvlddmkm' -or ($_.ProviderName -eq 'Display' -and $_.Id -eq 4101) })
Add-Content $log "GPU driver errors/resets during test: $($drv.Count)"
$drv | Select-Object -First 5 | ForEach-Object { Add-Content $log "  $($_.TimeCreated) $($_.ProviderName) id=$($_.Id)" }
Add-Content $log 'GPU BENCH DONE'
