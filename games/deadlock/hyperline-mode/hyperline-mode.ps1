# Deadlock with Hyperline on, for one session. Everything goes back to normal when the game closes.
# -Off: only turn Hyperline off (after a crash or a reboot in the middle of a session).
param(
  [switch]$Off, [switch]$On,
  [string]$GameInfo = 'C:\Program Files (x86)\Steam\steamapps\common\Deadlock\game\citadel\gameinfo.gi',
  [string]$Saved = "$PSScriptRoot\hyperline-lines.txt"
)
$ErrorActionPreference = 'Stop'
$Hyperline = "$env:LOCALAPPDATA\Programs\Hyperline\hyperline.exe"
$LiteSteam = "${env:ProgramFiles(x86)}\Steam\steam_lite.ps1"
$HelperKey = 'HKCU:\Software\NoSteamWebHelper'
$Latin1 = [Text.Encoding]::GetEncoding(28591)   # keeps every byte as it is

function Say($text, $icon = 48) { [void](New-Object -ComObject WScript.Shell).Popup($text, 0, 'Deadlock + Hyperline', $icon) }
function Running($name) { [bool](Get-Process -Name $name -ErrorAction SilentlyContinue) }

function Read-Info { [IO.File]::ReadAllText($GameInfo, $Latin1) }
function Write-Info($text) {
  $tmp = "$GameInfo.hyperline-mode.tmp"
  [IO.File]::WriteAllText($tmp, $text, $Latin1)
  if ([IO.File]::ReadAllText($tmp, $Latin1) -cne $text) { Remove-Item -LiteralPath $tmp; throw 'gameinfo.gi was not written correctly.' }
  Move-Item -LiteralPath $tmp -Destination $GameInfo -Force
}
function Block-Pattern($name) { "(?ms)^[ \t]*// HYPERLINE $name BEGIN\r?\n.*?^[ \t]*// HYPERLINE $name END[ \t]*\r?\n" }

# takes Hyperline's lines out of gameinfo.gi and keeps a copy for next time
function Remove-Lines {
  $text = Read-Info
  $a = [regex]::Matches($text, (Block-Pattern 'STARTUP')); $b = [regex]::Matches($text, (Block-Pattern 'PANORAMA'))
  if ($a.Count -gt 1 -or $b.Count -gt 1) { throw 'gameinfo.gi has Hyperline lines twice; left unchanged.' }
  if ($a.Count + $b.Count -eq 0) { return }
  $new = [regex]::Replace([regex]::Replace($text, (Block-Pattern 'STARTUP'), ''), (Block-Pattern 'PANORAMA'), '')
  if ($new -match 'HYPERLINE (STARTUP|PANORAMA)') { throw 'gameinfo.gi has unfinished Hyperline lines; left unchanged.' }
  if ($a.Count -and $b.Count) { [IO.File]::WriteAllText($Saved, $a[0].Value + $b[0].Value, $Latin1) }
  Write-Info $new
}

# puts the saved lines back where Hyperline had them; its app updates them itself if they are old
function Add-Lines {
  $text = Read-Info
  if ($text -match 'HYPERLINE (STARTUP|PANORAMA)' -or -not (Test-Path -LiteralPath $Saved)) { return }
  $lines = [IO.File]::ReadAllText($Saved, $Latin1)
  $a = [regex]::Match($lines, (Block-Pattern 'STARTUP')); $b = [regex]::Match($lines, (Block-Pattern 'PANORAMA'))
  if (-not $a.Success -or -not $b.Success) { return }
  foreach ($m in [regex]::Matches($lines, 'citadel/hyperline/[0-9a-f]{64}')) {
    if (-not (Test-Path -LiteralPath (Join-Path (Split-Path (Split-Path $GameInfo)) $m.Value))) { return }   # removed by an update
  }
  $top = [regex]::Matches($text, '(?m)^[ \t]*SearchPaths[ \t]*\r?\n[ \t]*\{[ \t]*\r?\n'); $game = [regex]::Matches($text, '(?m)^[ \t]*Game[ \t]+citadel[ \t]*\r?$')
  if ($top.Count -ne 1 -or $game.Count -ne 1 -or $game[0].Index -lt $top[0].Index) { return }
  Write-Info $text.Insert($game[0].Index, $b.Value).Insert($top[0].Index + $top[0].Length, $a.Value)
}

function Set-Helper([int]$on) {
  if (-not (Test-Path $HelperKey)) { [void](New-Item -Path $HelperKey -Force) }
  Set-ItemProperty -Path $HelperKey -Name Enabled -Type DWord -Value $on
}
function Close-Hyperline {
  Get-Process hyperline -ErrorAction SilentlyContinue | ForEach-Object { [void]$_.CloseMainWindow() }
  Start-Sleep 4   # it may only hide in the tray
  Get-Process hyperline -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
}
function Back-ToNormal { Set-Helper 1; Close-Hyperline; Remove-Lines }

if ($On) { Add-Lines; return }        # for testing: lines only
$mutex = New-Object Threading.Mutex($false, 'gamer11-hyperline-mode')
if (-not $mutex.WaitOne(0)) { Say 'Already running.' 64; return }
$started = $false
try {
  if (Running 'deadlock') { Say 'Close Deadlock first, then try again.'; return }
  if ($Off) { $started = $true; Back-ToNormal; $started = $false; Say 'Hyperline is off.' 64; return }
  foreach ($f in $Hyperline, $LiteSteam, $GameInfo) { if (-not (Test-Path -LiteralPath $f)) { Say "Not found: $f"; return } }

  $started = $true
  Set-Helper 0                         # Steam reads this when it starts, so before the restart
  Add-Lines
  $p = Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$LiteSteam`"" -WindowStyle Hidden -PassThru
  [void]$p.WaitForExit(90000)
  $end = (Get-Date).AddSeconds(120)    # until Steam is signed in
  while ((Get-Date) -lt $end) {
    $s = Get-ItemProperty 'HKCU:\Software\Valve\Steam\ActiveProcess' -ErrorAction SilentlyContinue
    if ($s.ActiveUser -and (Running 'steam') -and (Running 'steamwebhelper')) { break }
    Start-Sleep 1
  }
  if (-not (Running 'steam')) { throw 'Steam did not start.' }
  if (-not (Running 'hyperline')) { Start-Process $Hyperline }
  $end = (Get-Date).AddSeconds(45)     # until Hyperline has its lines in gameinfo.gi
  Start-Sleep 8
  while ((Read-Info) -notmatch 'HYPERLINE PANORAMA END' -and (Get-Date) -lt $end) { Start-Sleep 1 }
  if (-not (Running 'deadlock')) { Start-Process 'steam://rungameid/1422450' }

  $end = (Get-Date).AddMinutes(10)
  while (-not (Running 'deadlock') -and (Get-Date) -lt $end) { Start-Sleep 2 }
  $gone = 0                            # 30 s without the game, so a restart does not count as the end
  while ($gone -lt 6) { if (Running 'deadlock') { $gone = 0 } else { $gone++ }; Start-Sleep 5 }
}
catch { Say "Something went wrong: $($_.Exception.Message)" }
finally {
  if ($started) { try { Back-ToNormal } catch { Say "Hyperline could not be turned off: $($_.Exception.Message)`n`nRun 'Hyperline off.bat'." } }
  $mutex.ReleaseMutex()
}
