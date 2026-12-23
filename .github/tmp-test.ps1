param([string]$Part)
$ErrorActionPreference = 'Continue'; $ProgressPreference = 'SilentlyContinue'
$ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$T = 'C:\Tools'; New-Item -ItemType Directory -Force $T | Out-Null
$src = [IO.File]::ReadAllText("$PWD\postinstall\browsers\Install-Browser.ps1")
# test copy: signed-in API lookups, because test machines share an address
$auth = $src.Replace('$req.UserAgent = $UA', '$req.UserAgent = $UA; if ($Url -like "https://api.github.com/*") { $req.Headers.Add("Authorization", "Bearer $env:GH_TOKEN") }')
[IO.File]::WriteAllText("$T\Install-Browser.ps1", $auth)
Copy-Item postinstall\skykakapo\Update-SkyKakapo.ps1 $T
$sky = "$env:LOCALAPPDATA\SkyKakapo"
function Run([string]$File, [string]$A) { $sw = [Diagnostics.Stopwatch]::StartNew(); & $ps -NoProfile -ExecutionPolicy Bypass -Command "& '$File' $A; exit `$LASTEXITCODE" 2>&1 | ForEach-Object { "$_" } | Where-Object { $_ -match '\S' } | Select-Object -First 9 | ForEach-Object { "  | $_" }; "  exit $LASTEXITCODE, $([int]$sw.Elapsed.TotalSeconds)s" }
function Temp { "  temp left: $(@(Get-ChildItem $env:TEMP -Filter 'g11-browser-*').Count)" }
function Reg([string]$n) { "  registry: $((Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -EA 0 | Where-Object DisplayName -match "^$n" | ForEach-Object { "$($_.DisplayName) $($_.DisplayVersion)" }) -join '; ')" }
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
Add-Type -Namespace T -Name U -MemberDefinition '[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l); [DllImport("user32.dll")] public static extern IntPtr SendMessageTimeout(IntPtr h, uint m, IntPtr w, IntPtr l, uint f, uint t, out IntPtr r);'
$all = [Windows.Automation.Condition]::TrueCondition
function Wins { [Windows.Automation.AutomationElement]::RootElement.FindAll('Children', $all) | Where-Object { $_.Current.ClassName -match '^WindowsForms|^#32770' -and $_.Current.Name -match '^Install a browser$|^SkyKakapo' } }
function Desc($w) { $w.FindAll('Descendants', $all) }
function Texts($w) { (Desc $w | ForEach-Object { $_.Current.Name } | Where-Object { $_ -and $_ -notmatch '^(System|Minimize|Maximize|Close|Thorium|Helium|SkyKakapo|Chromium .*|Firefox-based.*)$' }) -join ' | ' }
function Post($el, [int]$m) { [void][T.U]::PostMessage([IntPtr]$el.Current.NativeWindowHandle, $m, [IntPtr]::Zero, [IntPtr]::Zero) }
function Open-Gui([string]$File, [int]$Button) {
    Start-Process $ps -ArgumentList "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$File`""
    for ($k = 0; $k -lt 60; $k++) { Start-Sleep -Milliseconds 500; $w = Wins | Where-Object { $_.Current.Name -eq 'Install a browser' } | Select-Object -First 1; if ($w) { break } }
    Start-Sleep 1; Post @(Desc $w | Where-Object { $_.Current.ClassName -match 'BUTTON' })[$Button] 0xF5; $w
}
# Follow the windows; $Rules: text pattern -> button to press
function Follow([hashtable]$Rules, [string]$Until, [int]$Seconds) {
    $seen = @{}; $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt $Seconds) {
        foreach ($x in @(Wins)) { try { $t = Texts $x; $key = $t -replace '[\d.,/ ]+ MB', ''
            if (-not $seen[$key]) { $seen[$key] = 1; "  [$([int]$sw.Elapsed.TotalSeconds)s] <$($x.Current.Name)> $t"
                foreach ($r in $Rules.Keys) { if ($t -match $r) { $b = Desc $x | Where-Object { $_.Current.Name -like $Rules[$r] } | Select-Object -First 1; if ($b) { Start-Sleep -Milliseconds 400; "  press $($b.Current.Name)"; Post $b 0xF5 } } } }
            if ($t -match $Until) { return } } catch {} }
        Start-Sleep -Milliseconds 250
    }
    '  TIMEOUT'
}
function Server { Start-Process python -ArgumentList '-I', "$PWD\.github\tmp-server.py" -WindowStyle Hidden; Start-Sleep 2 }
function Mock([string]$case) { $f = "$T\mock-$case.ps1"; [IO.File]::WriteAllText($f, $src.Replace('https://api.github.com/repos/$repo/', $(if ($case -eq 'offline') { 'http://127.0.0.1:8098/' } elseif ($case -eq 'dns') { 'https://no-such-host.invalid/' } else { "http://127.0.0.1:8099/$case/" })).Replace('^thorium_${ThoriumBuild}_', '^thorium_AVX2_')); $f }

switch -Wildcard ($Part) {
    'hang' { # two Helium installers at once hang: take the lock away and shorten the limit to see the limit work
        [IO.File]::WriteAllText("$T\Install-Browser.ps1", $auth.Replace("'Local\Gamer11BrowserInstaller'", '"Local\g11$PID"').Replace('Wait-Setup $p 10', 'Wait-Setup $p 1')); $Part = 'both-Helium' }
    'gui-*' { $i = @{ 'gui-thorium' = 0; 'gui-helium' = 1 }[$Part]; $w = Open-Gui "$T\Install-Browser.ps1" $i; Follow @{} 'is installed\.|not installed\.$' 150; Temp; Post $w 0x10; Start-Sleep 2; "  windows after closing: $(@(Wins).Count)" }
    'open-*' {
        $n = @{ 'open-thorium' = 'Thorium'; 'open-helium' = 'Helium' }[$Part]
        if ($n -eq 'Thorium') { $u = 'https://github.com/gz83/thorium/releases/download/M158.0.8127.41/thorium_AVX2_mini_installer.exe'; $a = '--silent --do-not-launch-chrome'; $exe = "$env:LOCALAPPDATA\Thorium\Application\thorium.exe" }
        else { $u = 'https://github.com/imputnet/helium-windows/releases/download/0.23.1.1/helium_0.23.1.1_x64-installer.exe'; $a = '/S'; $exe = "$env:LOCALAPPDATA\imput\Helium\Application\chrome.exe" }
        (New-Object Net.WebClient).DownloadFile($u, "$T\old.exe"); $p = Start-Process "$T\old.exe" $a -PassThru; [void]$p.WaitForExit(120000); "old setup exited=$($p.HasExited) code=$($p.ExitCode)"; Reg $n
        $b = Start-Process $exe '--no-first-run about:blank' -PassThru; Start-Sleep 6; "open: $(-not $b.HasExited), running exe $((Get-Item $exe).VersionInfo.ProductVersion)"
        Run "$T\Install-Browser.ps1" "-Browser $n"; Reg $n; Temp
        "still open after update: $(-not $b.HasExited)"; Get-ChildItem (Split-Path $exe) | ForEach-Object { "  $($_.Name) $($_.VersionInfo.ProductVersion)" }
        Get-Process | Where-Object { $_.Path -eq $exe -or $_.Path -like (Join-Path (Split-Path $exe) 'old_*') } | Stop-Process -Force; Start-Sleep 3
        $b = Start-Process $exe '--no-first-run about:blank' -PassThru; Start-Sleep 8; "reopened: $(@(Get-Process | Where-Object Path -eq $exe).Count) processes, $(((Get-Item $exe).VersionInfo.ProductVersion)); dlls loaded from: $((Get-Process | Where-Object Path -eq $exe | Select-Object -First 1).Modules | Where-Object ModuleName -eq 'chrome.dll' | ForEach-Object FileName)"
        Run "$T\Install-Browser.ps1" '-List'
    }
    'sky-d' {
        $prof = 'D:\profiles\SkyKakapo\k6lc21ui.default-release-1'; New-Item -ItemType Directory -Force $prof | Out-Null; Set-Content "$prof\prefs.js" 'user_pref("browser.aboutwelcome.enabled", false);'
        Run "$T\Install-Browser.ps1" '-Browser SkyKakapo'
        'tmemutil.ini:'; Select-String -Path "$sky\current\tmemutil.ini" -Pattern 'XRE_PROFILE_PATH|^\[Env' | ForEach-Object { "  $($_.Line)" }
        $b = Start-Process "$sky\current\skykakapo.exe" -PassThru; Start-Sleep 20
        "profile on D: used: $(Test-Path "$prof\places.sqlite"); files: $(@(Get-ChildItem $prof).Count); default profiles on C: $(@(Get-ChildItem "$env:APPDATA" -Recurse -Filter places.sqlite -EA 0).Count)"
        Get-Process | Where-Object { $_.Path -like "$sky\*" } | Stop-Process -Force; Start-Sleep 3
        'update over an older build, with the customizations loader in place'
        Set-Content "$sky\current\config.js" '// loader'; New-Item -ItemType Directory -Force "$sky\current\defaults\pref" | Out-Null; Set-Content "$sky\current\defaults\pref\config-prefs.js" '// prefs'
        Set-Content "$sky\installed-build.txt" '2026010100'
        Run "$T\Install-Browser.ps1" '-Browser SkyKakapo'
        "loader kept: $((Test-Path "$sky\current\config.js") -and (Test-Path "$sky\current\defaults\pref\config-prefs.js")); profile kept: $([bool](Select-String -Path "$sky\current\tmemutil.ini" -SimpleMatch $prof)); previous kept: $(Test-Path "$sky\previous\skykakapo.exe"); bookmarks db kept: $(Test-Path "$prof\places.sqlite")"
    }
    'sky-open' {
        Run "$T\Install-Browser.ps1" '-Browser SkyKakapo'; Set-Content "$sky\installed-build.txt" '2026010100'; Set-Content "$sky\skipped-build.txt" '2099010100'
        $b = Start-Process "$sky\current\skykakapo.exe" 'about:blank' -PassThru; Start-Sleep 8
        'command line while open'; Run "$T\Install-Browser.ps1" '-Browser SkyKakapo'
        'window while open, then cancel'; $w = Open-Gui "$T\Install-Browser.ps1" 2; Follow @{ 'Remind me later' = 'Install stable*'; 'is running' = 'Cancel' } 'stays at|is installed\.|not installed\.' 60
        'again: retry after closing the browser'; Post @(Desc $w | Where-Object { $_.Current.ClassName -match 'BUTTON' })[2] 0xF5
        Follow @{ 'Remind me later' = 'Install stable*' } 'is running' 40
        Get-Process | Where-Object { $_.Path -like "$sky\*" } | Stop-Process -Force; Start-Sleep 2
        Follow @{ 'is running' = 'Retry'; 'was updated' = 'OK' } 'is installed\.|not installed\.' 330
        "build now: $(Get-Content "$sky\installed-build.txt"), update.log tail:"; Get-Content "$sky\update.log" -Tail 4
        'nothing new: '; Post @(Desc $w | Where-Object { $_.Current.ClassName -match 'BUTTON' })[2] 0xF5; Follow @{ 'Nothing newer' = 'OK'; 'up to date' = 'OK'; 'Latest stable' = 'OK' } 'NEVER' 8
    }
    'net' { Server
        foreach ($c in 'badjson') { "== $c"; Run (Mock $c) '-Browser Thorium' }
        Temp; Reg 'Thorium' }
    'net-gui' { Server; Run (Mock 'badjson') '-Browser Thorium'
        '== stalled download: window must stay alive and close at once'; $w = Open-Gui (Mock 'stall') 0; Follow @{} 'Downloading' 15; Start-Sleep 3
        $r = [IntPtr]::Zero; $ok = [T.U]::SendMessageTimeout([IntPtr]$w.Current.NativeWindowHandle, 0, [IntPtr]::Zero, [IntPtr]::Zero, 2, 1000, [ref]$r); "  answers within 1s: $($ok -ne [IntPtr]::Zero)"
        $sw = [Diagnostics.Stopwatch]::StartNew(); Post $w 0x10; while (@(Wins).Count -and $sw.Elapsed.TotalSeconds -lt 70) { Start-Sleep -Milliseconds 200 }; "  closed after $([int]$sw.Elapsed.TotalMilliseconds) ms"; Start-Sleep 1; Temp
        '== error shows, then the window works again'; $w = Open-Gui (Mock 'cut') 0; Follow @{ 'stopped early|closed|Could not' = 'OK' } 'was not installed' 20; Start-Sleep 1; Follow @{ '.' = 'OK' } 'Thorium was not installed' 5
        "  buttons enabled: $(@(Desc $w | Where-Object { $_.Current.ClassName -match 'BUTTON' -and $_.Current.IsEnabled }).Count) of 3"
        '== second window at the same time'; Start-Process $ps -ArgumentList "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File $T\mock-cut.ps1"; Start-Sleep 4; Follow @{ 'already open' = 'OK' } 'already open' 6; Start-Sleep 1; "  windows: $(@(Wins).Count)"
        Get-CimInstance Win32_Process | Where-Object CommandLine -match 'mock-cut' | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }; Start-Sleep 1; $w = Open-Gui (Mock 'cut') 0; "  opens again after being killed: $([bool]$w)" }
    'sky-net' { Server
        foreach ($c in 'cut', 'stall', 'corrupt', 'missing') { "== $c"
            [IO.File]::WriteAllText("$T\Update-SkyKakapo.ps1", [IO.File]::ReadAllText("$PWD\postinstall\skykakapo\Update-SkyKakapo.ps1").Replace('$url = "$SfFiles$([uri]::EscapeUriString($target.Path))/download"', "`$url = 'http://127.0.0.1:8099/$c/file'"))
            $w = Open-Gui "$T\Install-Browser.ps1" 2; Follow @{ 'Remind me later' = 'Install stable*'; 'Update failed' = 'OK'; 'updater failed' = 'OK' } '\| SkyKakapo was not installed|SkyKakapo was not installed\.$' 85
            Get-CimInstance Win32_Process | Where-Object CommandLine -match 'C:\\Tools\\' | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -EA 0 }; Start-Sleep 1 }
        "installed: $(Test-Path "$sky\current")" }
    'user' {
        $pw = 'G11!' + [guid]::NewGuid().ToString('N').Substring(0, 12); $s = ConvertTo-SecureString $pw -AsPlainText -Force
        New-LocalUser g11test -Password $s | Out-Null; Add-LocalGroupMember Users g11test -EA 0; & icacls $T /grant 'g11test:(OI)(CI)M' | Out-Null
        $c = New-Object Management.Automation.PSCredential("$env:COMPUTERNAME\g11test", $s)
        [IO.File]::WriteAllText("$T\u.ps1", "`$env:GH_TOKEN = '$env:GH_TOKEN'; foreach (`$k in 'Startup', 'Desktop', 'Programs') { [void][Environment]::GetFolderPath(`$k, 'Create') }; `$env:TEMP = `$env:TMP = `"`$env:LOCALAPPDATA\Temp`"; New-Item -ItemType Directory -Force `$env:TEMP | Out-Null; `"user `$env:USERNAME admin=`$(([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')) `$env:LOCALAPPDATA`"`nforeach (`$b in 'Helium', 'Thorium', 'SkyKakapo') { try { & C:\Tools\Install-Browser.ps1 -Browser `$b 6>&1 } catch { `"ERROR `$_`" } }`n& C:\Tools\Install-Browser.ps1 -List | Out-String`nGet-ChildItem ([Environment]::GetFolderPath('Desktop')) | % Name`n(Get-ChildItem `$env:TEMP -Filter 'g11-browser-*').Count")
        $p = Start-Process $ps "-NoProfile -ExecutionPolicy Bypass -Command `"& C:\Tools\u.ps1 *> C:\Tools\u.txt`"" -Credential $c -LoadUserProfile -WorkingDirectory $T -PassThru; [void]$p.Handle; "finished: $($p.WaitForExit(600000)) code $($p.ExitCode)"; Get-Content "$T\u.txt" | Where-Object { $_ -match '\S' }
    }
    { $_ -like 'both-*' -or $_ -eq 'hang' } {
        $n = 'Helium'; "$n twice at once"; Get-Date
        $l = 1, 2 | ForEach-Object { Start-Process $ps "-NoProfile -ExecutionPolicy Bypass -File $T\Install-Browser.ps1 -Browser $n" -RedirectStandardOutput "$T\o$_.txt" -RedirectStandardError "$T\e$_.txt" -WindowStyle Hidden -PassThru }
        $l | ForEach-Object { [void]$_.Handle }
        foreach ($k in 1, 2) { "run $k finished=$($l[$k-1].WaitForExit(200000)) code=$($l[$k-1].ExitCode)"; Get-Content "$T\o$k.txt", "$T\e$k.txt" | Select-Object -First 8 | ForEach-Object { "  | $_" } }
        Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -match 'g11-browser|setup\.exe' } | ForEach-Object { "  still running: $($_.CommandLine)" }; Reg $n; Temp
    }
    'path*' {
        $d = "C:\Temp Dir " + [char]0xFC + " & 'x'"; [void][IO.Directory]::CreateDirectory($d); $env:TEMP = $env:TMP = $d; "TEMP=$d"
        $b = $Part.Substring(5); Run "$T\Install-Browser.ps1" "-Browser $b"; "left:"; [IO.Directory]::GetFileSystemEntries($d); Reg $b; "sky: $(Test-Path "$sky\current\skykakapo.exe")"
    }
}
exit 0
