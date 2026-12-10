# NVIDIA undervolt "offset + clock cap": keep the GPU at or below -Cap MHz with nvidia-smi, and
# give the voltage/frequency curve a positive offset in your tuning tool (Vain Tools / Afterburner, e.g. +150 MHz).
# The cap then lands on a lower-voltage point of the curve: same clock, less voltage, less heat.
#
# The cap and the offset belong together: without the cap, the +offset is an overclock at full voltage.
# Undo order: set the offset back to 0 first, then run -Remove.
#
#   .\gpu-undervolt.ps1 -Apply            # cap 1800 MHz now and at every logon (scheduled task)
#   .\gpu-undervolt.ps1 -Apply -Cap 1850
#   .\gpu-undervolt.ps1 -Remove           # delete the task and reset clocks (nvidia-smi -rgc)
#   .\gpu-undervolt.ps1                   # show the current state
#
# Tested on an RTX 3060 (CS2, 3 runs each): stock 84.7 C / 128 W / 548 fps  ->  1800 cap + 150 offset 68.6 C / 102 W / 554 fps.
param([switch]$Apply, [switch]$Remove, [int]$Cap = 1800)
$ErrorActionPreference = 'Stop'
$task = 'GPU clock cap (undervolt)'
$smi = (Get-Command nvidia-smi.exe -ErrorAction SilentlyContinue).Source
if (-not $smi) { throw 'nvidia-smi.exe not found (NVIDIA driver not installed?)' }
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (($Apply -or $Remove) -and -not $admin) { throw 'Run this from an elevated PowerShell (nvidia-smi -lgc needs administrator).' }

if ($Apply) {
    if ($Cap -lt 1200 -or $Cap -gt 2200) { throw "refusing cap $Cap MHz (allowed 1200..2200)" }
    & $smi -lgc "0,$Cap"
    $a = New-ScheduledTaskAction -Execute $smi -Argument "-lgc 0,$Cap"
    $t = New-ScheduledTaskTrigger -AtLogOn -User "$env:USERDOMAIN\$env:USERNAME"
    $p = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Highest
    $s = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
    Register-ScheduledTask -TaskName $task -Description "nvidia-smi -lgc 0,$Cap at logon. Keep while a +offset is set on the VF curve." `
        -Action $a -Trigger $t -Principal $p -Settings $s -Force | Out-Null
    Write-Host "Cap $Cap MHz applied and registered as '$task'. Now set the curve offset (e.g. +150 MHz) in your tuning tool." -ForegroundColor Green
}
if ($Remove) {
    Get-ScheduledTask -TaskName 'GPU clock cap*' -ErrorAction SilentlyContinue | Unregister-ScheduledTask -Confirm:$false
    & $smi -rgc
    Write-Host "Cap removed. Make sure the curve offset is back to 0." -ForegroundColor Yellow
}

$st = Get-ScheduledTask -TaskName 'GPU clock cap*' -ErrorAction SilentlyContinue | Select-Object -First 1
"Logon task : " + $(if ($st) { "'$($st.TaskName)' $($st.State) ($(($st.Actions | Select-Object -First 1).Arguments))" } else { 'none' })
& $smi --query-gpu=name,clocks.gr,clocks.max.gr,temperature.gpu,power.draw,fan.speed --format=csv
