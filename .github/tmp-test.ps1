# Temporary: runs the new steps for real, in Windows PowerShell 5.1, on a throwaway runner.
$ErrorActionPreference = 'Continue'; $script:bad = 0
function Check($n, $c) { if ($c) { "  ok   $n" } else { $script:bad++; "  FAIL $n" } }
"PowerShell $($PSVersionTable.PSVersion), $((Get-CimInstance Win32_OperatingSystem).Caption)"
$sd = 'C:\Windows\Setup\Scripts'; New-Item -ItemType Directory -Force $sd | Out-Null
$pi = "$PWD\postinstall\PostInstall.ps1"; $log = "$sd\PostInstall.log"
function Only([string]$file, [string[]]$ids) { Remove-Item $log -ErrorAction SilentlyContinue; & $file -Ref $env:GITHUB_SHA -Only $ids; Get-Content $log | ForEach-Object { "    $_" }; $script:st = (Get-Content "$sd\PostInstall.only.status" -Raw).Trim() }
function Vc { foreach ($a in 'x64','x86') { foreach ($r in 'SOFTWARE','SOFTWARE\WOW6432Node') { $v = (Get-ItemProperty "HKLM:\$r\Microsoft\VisualStudio\14.0\VC\Runtimes\$a" -ErrorAction SilentlyContinue).Version; if ($v) { "    $r $a $v" } } } }
$dx = { foreach ($d in 'System32','SysWOW64') { foreach ($f in 'd3dx9_43.dll','d3dx10_43.dll','d3dx11_43.dll','D3DCompiler_43.dll','xinput1_3.dll','XAudio2_7.dll') { if (Test-Path "C:\Windows\$d\$f") { "$d\$f" } } } }

'== runtimes'; Vc; "    DirectX files before: $(@(& $dx).Count) of 12"
# The runner already has Visual C++, so force the download + install path in a copy.
$forced = "$env:TEMP\forced.ps1"; (Get-Content $pi -Raw).Replace("[version]'14.44'", "[version]'99.0'") | Set-Content $forced -Encoding UTF8
Only $forced 'pi.settings','pi.runtimes'; Check "forced install ($st)" ($st -eq 'ok'); Vc
Check 'all 12 DirectX files' (@(& $dx).Count -eq 12)
Check 'installers deleted' (-not (Test-Path C:\Windows\Temp\g11-runtimes))
Only $pi 'pi.settings','pi.runtimes'; Check "second run skips ($st)" ($st -eq 'ok' -and (Select-String $log -Pattern 'already installed').Count -eq 3)

'== settings'
.\Apply-ToThisPC.ps1 -CatalogFile catalog\47-windows-settings.psd1 3>$null | ForEach-Object { "    $_" }
$k = 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32'
Check 'classic menu value is an empty string' ((Test-Path $k) -and (Get-Item $k).GetValue('') -eq '' -and (Get-Item $k).GetValueNames().Count -eq 1)
$want = @(@('HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced','HideFileExt','0'),@('HKCU:\Control Panel\Accessibility\StickyKeys','Flags','506'),@('HKCU:\Control Panel\Accessibility\ToggleKeys','Flags','58'),@('HKCU:\Control Panel\Accessibility\Keyboard Response','Flags','122'),@('HKCU:\Software\Microsoft\Multimedia\Audio','UserDuckingPreference','3'),@('HKLM:\SOFTWARE\Policies\Microsoft\Windows\Appx','AllowAutomaticAppArchiving','0'))
foreach ($w in $want) { Check "$($w[1]) = $($w[2])" ("$((Get-ItemProperty $w[0]).($w[1]))" -eq $w[2]) }

'== NVIDIA + re-apply (stand-in driver key, tasks and Vain Start.exe)'
function Fake($n) { Register-ScheduledTask -TaskName $n -Action (New-ScheduledTaskAction -Execute cmd.exe) -Force | Out-Null }
Only $pi 'pi.nvtelemetry'; Check 'no driver: skipped' ($st -eq 'ok' -and -not (Test-Path 'HKLM:\SOFTWARE\NVIDIA Corporation\NvControlPanel2'))
New-Item 'HKLM:\SYSTEM\CurrentControlSet\Services\nvlddmkm' -Force | Out-Null; Fake 'NvTmRep_Test'; Fake 'NvOther_Test'; Fake 'G11Tel_Test'
New-Item -ItemType Directory -Force "$env:ProgramFiles\vain" | Out-Null; Set-Content "$env:ProgramFiles\vain\Vain Start.exe" 'x'
Set-Content "$sd\Specialize.ps1" "Disable-ScheduledTask -TaskPath '\' -TaskName 'G11Tel_Test' | Out-Null"
Only $pi 'pi.settings','pi.reapply'; Check "task registered ($st)" ($st -eq 'ok')
$t = Get-ScheduledTask 'gamer11 re-apply after update'; "    $($t.Principal.UserId) $($t.Principal.LogonType) $($t.Principal.RunLevel) delay=$($t.Triggers[0].Delay)"
Remove-Item $log
Start-ScheduledTask $t.TaskName
for ($i = 0; $i -lt 60 -and -not (Test-Path "$sd\Reapply.state"); $i++) { Start-Sleep 1 }
"    task result $((Get-ScheduledTaskInfo $t.TaskName).LastTaskResult), took about $i s"
Check 'started by Task Scheduler and finished' (Test-Path "$sd\Reapply.state")
if (-not (Test-Path "$sd\Reapply.state")) { '    running it directly instead'; powershell -NoProfile -ExecutionPolicy Bypass -File "$sd\Reapply-AfterUpdate.ps1" }
Get-Content "$sd\Reapply.log", "$sd\Reapply.state", $log -ErrorAction SilentlyContinue | ForEach-Object { "    $_" }
$s = @{}; 'NvTmRep_Test','NvOther_Test','G11Tel_Test' | ForEach-Object { $s[$_] = "$((Get-ScheduledTask $_).State)" }
Check 'telemetry tasks disabled, other NVIDIA task left on' ($s['NvTmRep_Test'] -eq 'Disabled' -and $s['G11Tel_Test'] -eq 'Disabled' -and $s['NvOther_Test'] -eq 'Ready')
Check 'NVIDIA values written' ((Get-ItemProperty 'HKLM:\SOFTWARE\NVIDIA Corporation\NvControlPanel2\Client').OptInOrOutPreference -eq 0 -and (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\nvlddmkm\Global\Startup').SendTelemetryData -eq 0)
$exe = 'C:\Windows\SystemApps\Microsoft.Windows.StartMenuExperienceHost_cw5n1h2txyewy\StartMenuExperienceHost.exe'
Check 'Start menu program renamed' ((Test-Path "$exe.g11off") -and -not (Test-Path $exe))
$run = { powershell -NoProfile -ExecutionPolicy Bypass -File "$sd\Reapply-AfterUpdate.ps1" }
$before = (Get-Content "$sd\Reapply.log").Count; & $run; Check 'same build: does nothing' ((Get-Content "$sd\Reapply.log").Count -eq $before)
Copy-Item "$exe.g11off" $exe; Enable-ScheduledTask 'G11Tel_Test' | Out-Null; Set-Content "$sd\Reapply.state" 'Windows 1.1, NVIDIA none'   # an "update"
& $run | ForEach-Object { "    $_" }
Check 'after an update: Start menu off again' (-not (Test-Path $exe)); Check 'after an update: task off again' ((Get-ScheduledTask 'G11Tel_Test').State -eq 'Disabled')
"$script:bad failed"; exit $script:bad
