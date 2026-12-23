param([string]$Part)
$sw = [Diagnostics.Stopwatch]::StartNew()
$f = "$env:TEMP\t\thorium_AVX2_mini_installer.exe"; New-Item -ItemType Directory "$env:TEMP\t" | Out-Null
(New-Object Net.WebClient).DownloadFile('https://github.com/gz83/thorium/releases/download/M159.0.8154.74/thorium_AVX2_mini_installer.exe', $f)
"downloaded $([int]$sw.Elapsed.TotalSeconds)s"
$a = @{ quiet = '--do-not-launch-chrome'; plain = ''; verbose = '--do-not-launch-chrome --verbose-logging' }[$Part]
$p = if ($a) { Start-Process $f -ArgumentList $a -PassThru } else { Start-Process $f -PassThru }
[void]$p.Handle; $sw.Restart()
foreach ($t in 5, 20, 45, 80) {
    while ($sw.Elapsed.TotalSeconds -lt $t -and -not $p.HasExited) { Start-Sleep -Milliseconds 300 }
    "--- $([int]$sw.Elapsed.TotalSeconds)s exited=$($p.HasExited) code=$(if ($p.HasExited) { $p.ExitCode })"
    Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -match 'horium|CR_|setup\.exe' -and $_.ProcessId -ne $PID } | ForEach-Object { "$($_.ProcessId) <- $($_.ParentProcessId) cpu=$([int](($_.KernelModeTime + $_.UserModeTime) / 1e7))s $($_.CommandLine)" }
    Get-Process | Where-Object { $_.MainWindowTitle } | ForEach-Object { "window: $($_.ProcessName) '$($_.MainWindowTitle)'" }
    if ($p.HasExited) { break }
}
Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue | Where-Object DisplayName -match 'horium' | Format-List DisplayName, DisplayVersion, UninstallString, InstallLocation
Get-ChildItem "$env:LOCALAPPDATA\Thorium", "$env:LOCALAPPDATA\Thorium\Application" -ErrorAction SilentlyContinue | ForEach-Object FullName
Get-ChildItem $env:TEMP -Filter '*nstaller*.log' -ErrorAction SilentlyContinue | ForEach-Object { "== $($_.Name)"; Get-Content $_.FullName -Tail 40 }
exit 0
