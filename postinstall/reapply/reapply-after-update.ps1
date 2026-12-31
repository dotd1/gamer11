# Windows updates and new NVIDIA drivers undo some of what gamer11 set. At each logon this compares the Windows
# build and the NVIDIA driver version with the ones it last ran for. Same: it exits. Different: it applies again:
#   pi.vainstart     Windows Start menu and Search off (an update puts the two programs back)
#   pi.nvtelemetry   NVIDIA telemetry off (a new driver turns it on again)
#   pi.crossdevice   Cross Device Resume off without a "cannot find" error at sign-in (an update can undo it)
#   the scheduled tasks that setup disabled (read from Specialize.ps1, so only what this PC was built with)
# It runs the PostInstall.ps1 copy saved next to it: nothing is downloaded, and it works offline.
#
#   .\reapply-after-update.ps1 -Register      # add the logon task (runs as you, elevated, hidden)
#   .\reapply-after-update.ps1 -Unregister
#   .\reapply-after-update.ps1                # check now (elevated)
#   .\reapply-after-update.ps1 -Force         # apply now, even when nothing changed
# To leave a step out, put its Id on a line of C:\Windows\Setup\Scripts\Reapply.skip.
# Log: C:\Windows\Setup\Scripts\Reapply.log; the steps themselves log to PostInstall.log.
param([switch]$Register, [switch]$Unregister, [switch]$Force)
$ErrorActionPreference = 'Stop'
$task      = 'gamer11 re-apply after update'
$dir       = Join-Path $env:SystemRoot 'Setup\Scripts'
$installed = Join-Path $dir 'Reapply-AfterUpdate.ps1'
$steps     = Join-Path $dir 'Reapply-PostInstall.ps1'
$stateFile = Join-Path $dir 'Reapply.state'
$skipFile  = Join-Path $dir 'Reapply.skip'
$log       = Join-Path $dir 'Reapply.log'

if ($Register -or $Unregister) {
    Unregister-ScheduledTask -TaskName $task -Confirm:$false -ErrorAction SilentlyContinue
    if ($Unregister) { "Removed '$task'."; return }
    if ($PSCommandPath -ne $installed) { Copy-Item -LiteralPath $PSCommandPath -Destination $installed -Force }
    # As the signed-in user, not SYSTEM: pi.vainstart also writes HKCU.
    $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $a = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$installed`""
    $t = New-ScheduledTaskTrigger -AtLogOn -User $user
    $t.Delay = 'PT30S'
    $p = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Highest
    $s = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 10) -MultipleInstances IgnoreNew
    Register-ScheduledTask -TaskName $task -Description "Applies the gamer11 settings that Windows updates and NVIDIA drivers undo. Log: $log" -Action $a -Trigger $t -Principal $p -Settings $s -Force | Out-Null
    "Registered '$task' (runs $installed at every logon)."
    return
}

function Log([string]$m) { "$(Get-Date -Format s)  $m" | Out-File -LiteralPath $log -Append -Encoding utf8; $m }

function Get-CurrentState {
    $w = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $nv = Get-ChildItem -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}' -ErrorAction SilentlyContinue |
        ForEach-Object { Get-ItemProperty -LiteralPath $_.PSPath -ErrorAction SilentlyContinue } |
        Where-Object { $_.ProviderName -eq 'NVIDIA' } | Select-Object -First 1
    "Windows $($w.CurrentBuild).$($w.UBR), NVIDIA $(if ($nv) { $nv.DriverVersion } else { 'none' })"
}

$now  = Get-CurrentState
$last = if (Test-Path -LiteralPath $stateFile) { (Get-Content -LiteralPath $stateFile -Raw).Trim() } else { 'never' }
if ($now -eq $last -and -not $Force) { return }

# Not while the post-install (or another copy of this) is running; the next logon tries again.
$mutex = New-Object System.Threading.Mutex($false, 'Global\gamer11-postinstall')
if (-not $mutex.WaitOne(0)) { Log 'post-install is running; trying again at the next logon'; return }
try {
    Log "applying again: $last -> $now"
    $failed = @()

    $skip = @(if (Test-Path -LiteralPath $skipFile) { Get-Content -LiteralPath $skipFile | ForEach-Object { $_.Trim() } })
    # Without Vain Start there is nothing to replace the Start menu, and pi.vainstart would fail at every logon.
    if (-not (Test-Path -LiteralPath "$env:ProgramFiles\vain\Vain Start.exe")) { $skip += 'pi.vainstart' }
    $only = @('pi.vainstart', 'pi.nvtelemetry', 'pi.crossdevice' | Where-Object { $skip -notcontains $_ })
    if ($only) {
        $status = Join-Path $dir 'PostInstall.only.status'
        Remove-Item -LiteralPath $status -Force -ErrorAction SilentlyContinue
        try {
            & $steps -Only $only
            $result = if (Test-Path -LiteralPath $status) { (Get-Content -LiteralPath $status -Raw).Trim() } else { 'no status written' }
        } catch { $result = $_.Exception.Message }
        if ($result -ne 'ok') { $failed += $result }
    }

    $specialize = Join-Path $dir 'Specialize.ps1'
    if (Test-Path -LiteralPath $specialize) {
        foreach ($m in Select-String -LiteralPath $specialize -Pattern "^Disable-ScheduledTask -TaskPath '([^']+)' -TaskName '([^']+)'") {
            $path, $name = $m.Matches[0].Groups[1].Value, $m.Matches[0].Groups[2].Value
            try {
                $on = Get-ScheduledTask -TaskPath $path -TaskName $name -ErrorAction SilentlyContinue | Where-Object { $_.State -ne 'Disabled' }
                if ($on) { $on | Disable-ScheduledTask | Out-Null; Log "disabled $path$name again" }
            } catch { $failed += "$path$name ($($_.Exception.Message))" }
        }
    }

    # Remembered only after a clean run, so a failure is tried again at the next logon.
    if ($failed) { Log "not finished, trying again at the next logon: $($failed -join '; ')" }
    else { Set-Content -LiteralPath $stateFile -Value $now -Encoding ascii; Log 'done' }
} finally { $mutex.ReleaseMutex(); $mutex.Dispose() }
