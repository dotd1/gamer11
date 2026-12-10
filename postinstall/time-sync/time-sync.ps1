# Sync the clock once at logon, then exit. Talks SNTP (UDP 123) itself and sets the clock with Set-Date,
# so it needs no Windows Time service: nothing keeps running afterwards, and it also works when W32Time
# is stopped, set to Manual or broken. Xbox Live, Steam, anti-cheats and HTTPS need a correct clock.
#
#   .\time-sync.ps1 -Register      # add the logon task (runs as SYSTEM, hidden)
#   .\time-sync.ps1 -Unregister
#   .\time-sync.ps1                # sync now (elevated)
#   .\time-sync.ps1 -WhatIf        # only show the offset
# Log: %ProgramData%\gamer11\time-sync.log (last 200 lines kept)
[CmdletBinding(SupportsShouldProcess)]
param(
    [switch]$Register, [switch]$Unregister,
    [string[]]$Servers = @('time.cloudflare.com', 'time.windows.com', 'pool.ntp.org'),
    [double]$MinOffsetSeconds = 0.5,   # don't touch the clock for smaller differences
    [int]$NetworkWaitSeconds = 60
)
$task = 'gamer11 time sync at logon'

if ($Register -or $Unregister) {
    $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $admin) { throw 'Run from an elevated PowerShell.' }
    Unregister-ScheduledTask -TaskName $task -Confirm:$false -ErrorAction SilentlyContinue
    if ($Unregister) { "Removed '$task'."; return }
    $dest = Join-Path $env:ProgramData 'gamer11\time-sync.ps1'   # SYSTEM-readable copy, independent of where the repo lives
    New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
    if ($PSCommandPath -ne $dest) { Copy-Item $PSCommandPath $dest -Force }
    $a = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$dest`""
    $t = New-ScheduledTaskTrigger -AtLogOn
    $t.Delay = 'PT15S'
    $p = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    $s = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 3) -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskName $task -Description 'Asks an NTP server for the time once, sets the clock, exits.' -Action $a -Trigger $t -Principal $p -Settings $s -Force | Out-Null
    "Registered '$task' (runs $dest at every logon)."
    return
}

$logDir = Join-Path $env:ProgramData 'gamer11'
$log = Join-Path $logDir 'time-sync.log'
New-Item -ItemType Directory -Force $logDir | Out-Null
$lines = @(Get-Content $log -ErrorAction SilentlyContinue)
if ($lines.Count -gt 200) { $lines | Select-Object -Last 200 | Set-Content $log }
function Log($m) { "$(Get-Date -Format s)  $m" | Add-Content $log; $m }

function Get-NtpOffset([string]$server) {
    # returns @{ Offset = [TimeSpan] (server - local); Delay = [TimeSpan] }  (RFC 4330 SNTP)
    $udp = New-Object Net.Sockets.UdpClient
    try {
        $udp.Client.ReceiveTimeout = 3000
        $udp.Connect($server, 123)
        $req = New-Object byte[] 48; $req[0] = 0x1B   # LI 0, version 3, mode 3 (client)
        $t1 = [DateTime]::UtcNow
        [void]$udp.Send($req, 48)
        $ep = New-Object Net.IPEndPoint ([Net.IPAddress]::Any, 0)
        $res = $udp.Receive([ref]$ep)
        $t4 = [DateTime]::UtcNow
        if ($res.Length -lt 48 -or ($res[0] -band 7) -ne 4 -or $res[1] -eq 0) { throw 'bad or kiss-of-death reply' }
        $epoch = [DateTime]::new(1900, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)
        $ts = { param($o) $s = [BitConverter]::ToUInt32($res[($o + 3)..$o], 0); $f = [BitConverter]::ToUInt32($res[($o + 7)..($o + 4)], 0)
                $epoch.AddTicks([long]$s * 10000000 + [long]([double]$f / 4294967296 * 10000000)) }
        $t2 = & $ts 32; $t3 = & $ts 40   # server receive / transmit
        @{ Offset = [TimeSpan]::FromTicks(((($t2 - $t1).Ticks) + (($t3 - $t4).Ticks)) / 2)
           Delay  = ($t4 - $t1) - ($t3 - $t2) }
    } finally { $udp.Close() }
}

# wait for a network route (logon can be faster than the NIC)
$deadline = (Get-Date).AddSeconds($NetworkWaitSeconds)
while (-not (Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue) -and (Get-Date) -lt $deadline) { Start-Sleep 2 }

$result = $null; $errors = @()
foreach ($srv in $Servers) {
    foreach ($try in 1..2) {
        try { $result = Get-NtpOffset $srv; $result.Server = $srv; break } catch { $errors += "${srv}: $($_.Exception.Message)"; Start-Sleep 2 }
    }
    if ($result) { break }
}
if (-not $result) { Log "FAILED: $($errors -join '; ')"; exit 1 }

$off = $result.Offset.TotalSeconds
$info = '{0}: offset {1:+0.000;-0.000} s, delay {2:0} ms' -f $result.Server, $off, $result.Delay.TotalMilliseconds
if ([math]::Abs($off) -lt $MinOffsetSeconds) { Log "ok, $info (clock left alone)"; exit 0 }
if ($PSCmdlet.ShouldProcess('system clock', "adjust by $off s")) {
    try { Set-Date -Adjust $result.Offset -ErrorAction Stop | Out-Null; Log "set, $info" }
    catch { Log "FAILED to set clock ($info): $($_.Exception.Message)"; exit 1 }
}
