# Run once as administrator:
#   1. Applies the Steam games preset (Xbox services off) and stops the three Xbox services now.
#   2. Puts game-start.bat in C:\Tools.
#   3. Adds the scheduled task "gamer11 close for games". It has no schedule: game-start.bat starts it.
# -Remove takes the task and C:\Tools\game-start.bat away again (the preset has its own Undo).
param([switch]$Remove)
$ErrorActionPreference = 'Stop'
$task = 'gamer11 close for games'
$bat  = 'C:\Tools\game-start.bat'
$xbox = 'GamingServices', 'GamingServicesNet', 'GameInputRedistService'

$me = [Security.Principal.WindowsIdentity]::GetCurrent()
if (-not (New-Object Security.Principal.WindowsPrincipal($me)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host 'This needs administrator rights. Start "Setup game-start.bat" with "Run as administrator". Nothing was changed.' -ForegroundColor Red
    Read-Host 'Press Enter to close'; exit 1
}
if ($Remove) {
    Unregister-ScheduledTask -TaskName $task -Confirm:$false -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $bat -ErrorAction SilentlyContinue
    'Removed.'; Read-Host 'Press Enter to close'; return
}

& (Join-Path $PSScriptRoot 'Set-ServicePreset.ps1') -Preset Steam -Yes
foreach ($n in $xbox) { Stop-Service -Name $n -Force -ErrorAction SilentlyContinue }

New-Item -ItemType Directory -Force -Path (Split-Path $bat) | Out-Null
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'game-start.bat') -Destination $bat -Force

# The commands are in the task itself, not in a file that other programs could change.
# The search server runs as scheduled tasks that restart it when it is killed: those are ended first.
$close = "Get-ScheduledTask | Where-Object { `$_.State -eq 'Running' -and `$_.Actions.Execute -like '*\rs-search\rs*.exe*' } | Stop-ScheduledTask; " +
         "Stop-Process -Name rs-launcher,rs -Force -ErrorAction SilentlyContinue; " +
         "Stop-Service -Name $($xbox -join ',') -Force -ErrorAction SilentlyContinue; " +
         "Stop-Process -Name GameInputRedistService -Force -ErrorAction SilentlyContinue"
# Left over from testing this script; it does nothing.
Unregister-ScheduledTask -TaskName 'gamer11 test' -Confirm:$false -ErrorAction SilentlyContinue
$a = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument "-NoProfile -NonInteractive -Command `"$close`""
$p = New-ScheduledTaskPrincipal -UserId SYSTEM -LogonType ServiceAccount -RunLevel Highest
$s = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 1) -MultipleInstances IgnoreNew
Register-ScheduledTask -TaskName $task -Description 'Closes the WinRust search and the Xbox services. Started by C:\Tools\game-start.bat.' -Action $a -Principal $p -Settings $s -Force | Out-Null
# Let this user start the task (not change it) without administrator rights.
$svc = New-Object -ComObject Schedule.Service; $svc.Connect()
$svc.GetFolder('\').GetTask($task).SetSecurityDescriptor("D:P(A;;FA;;;SY)(A;;FA;;;BA)(A;;GRGX;;;$($me.User.Value))", 0)

''
Get-Service -Name $xbox -ErrorAction SilentlyContinue | Format-Table Name, Status, StartType -AutoSize | Out-String | Write-Host
Write-Host 'Done. In Steam: right-click a game, Properties, Launch options:'
Write-Host "    $bat %command%" -ForegroundColor Cyan
Read-Host 'Press Enter to close'
