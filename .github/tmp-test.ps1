param([string]$Part)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force out | Out-Null
Start-Transcript out\log.txt | Out-Null
$PSVersionTable.PSVersion.ToString()
$ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
# Run the real post-install step, from this commit
$gen = [IO.File]::ReadAllText("$PWD\postinstall\PostInstall.ps1")
$pre = $gen.Substring(0, $gen.IndexOf("Step 'pi.vainid'")).Replace("param([string]`$Ref = 'main')", "`$Ref = '$env:GITHUB_SHA'").Replace('C:\Windows\Setup\Scripts\PostInstall.log', "$PWD\out\postinstall.log")
$i = $gen.IndexOf("Step 'pi.browsers'"); $j = $gen.IndexOf("Step 'pi.reschange'")
[IO.File]::WriteAllText("$PWD\out\step.ps1", $pre + $gen.Substring($i, $j - $i), (New-Object Text.UTF8Encoding($true)))
& $ps -NoProfile -ExecutionPolicy Bypass -File out\step.ps1
Get-Content out\postinstall.log
$lnk = "$([Environment]::GetFolderPath('Desktop'))\Install a browser.lnk"
$s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk); "LNK $($s.TargetPath) $($s.Arguments) icon=$($s.IconLocation)"
$tool = 'C:\Tools\Install-Browser.ps1'
# Test machines share an address, so its anonymous API allowance is often used up: sign in for the test copy only
$src = [IO.File]::ReadAllText($tool); [IO.File]::WriteAllText($tool, $src.Replace('-UserAgent $UA -TimeoutSec 30', '-UserAgent $UA -TimeoutSec 30 -Headers @{ Authorization = "Bearer $env:GH_TOKEN" }'))
if ($Part -like 'cli-*') {
    $b = @{ 'cli-thorium' = 'Thorium'; 'cli-helium' = 'Helium'; 'cli-sky' = 'SkyKakapo' }[$Part]
    & $ps -NoProfile -ExecutionPolicy Bypass -File $tool -List
    foreach ($n in 1, 2) { $t = Get-Date; & $ps -NoProfile -ExecutionPolicy Bypass -File $tool -Browser $b; "run $n exit $LASTEXITCODE in $([int]((Get-Date)-$t).TotalSeconds) s" }
    & $ps -NoProfile -ExecutionPolicy Bypass -File $tool -List
    Get-ChildItem "$env:LOCALAPPDATA\Thorium\Application", "$env:LOCALAPPDATA\imput\Helium\Application", "$env:LOCALAPPDATA\SkyKakapo\current" -Filter *.exe -ErrorAction SilentlyContinue | ForEach-Object { "$($_.FullName) $($_.VersionInfo.ProductVersion)" }
    "desktop: $((Get-ChildItem ([Environment]::GetFolderPath('Desktop')), 'C:\Users\Public\Desktop' -Filter *.lnk).Name -join ', ')"
    "left in temp: $((Get-ChildItem $env:TEMP -Filter 'g11-browser-*').Count)"
    "browser processes: $((Get-Process | Where-Object { $_.Path -match 'Thorium|Helium|SkyKakapo' }).Count)"
    # Tampered hash must be refused
    if ($b -ne 'SkyKakapo') {
        $bad = [IO.File]::ReadAllText($tool).Replace('$new.Digest.Substring(7)', "('0' * 64)"); [IO.File]::WriteAllText('C:\Tools\bad.ps1', $bad)
        $ErrorActionPreference = 'Continue'; & $ps -NoProfile -ExecutionPolicy Bypass -File C:\Tools\bad.ps1 -Browser $b 2>&1 | Out-String; "tampered exit $LASTEXITCODE"
    }
} else {
    $target = @{ 'gui-thorium' = 'Thorium'; 'gui-sky' = 'SkyKakapo'; 'gui-sky2' = 'SkyKakapo'; 'gui-sky3' = 'SkyKakapo'; 'gui-cancel' = 'Thorium' }[$Part]
    Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms, System.Drawing
    Add-Type -Namespace T -Name U -MemberDefinition '[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);'
    $AE = [Windows.Automation.AutomationElement]; $all = [Windows.Automation.Condition]::TrueCondition
    function Shot([string]$n, $el) { $r = $el.Current.BoundingRectangle; $m = New-Object Drawing.Bitmap ([int]$r.Width), ([int]$r.Height); $g = [Drawing.Graphics]::FromImage($m)
        $g.CopyFromScreen([int]$r.X, [int]$r.Y, 0, 0, $m.Size); $ms = New-Object IO.MemoryStream; $m.Save($ms, [Drawing.Imaging.ImageFormat]::Png); "IMG:${n}:$([Convert]::ToBase64String($ms.ToArray()))" }
    function Wins { $AE::RootElement.FindAll('Children', $all) | Where-Object { $_.Current.ClassName -match '^WindowsForms|^#32770' -and $_.Current.Name -match '^Install a browser$|^SkyKakapo' } }
    function Texts($w) { ($w.FindAll('Descendants', $all) | ForEach-Object { $_.Current.Name } | Where-Object { $_ }) -join ' | ' }
    function Click($w, [string]$name) { $b = $w.FindAll('Descendants', $all) | Where-Object { $_.Current.Name -like $name } | Select-Object -First 1
        "click '$($b.Current.Name)'"; [void][T.U]::PostMessage([IntPtr]$b.Current.NativeWindowHandle, 0xF5, [IntPtr]::Zero, [IntPtr]::Zero) }
    Start-Process $lnk
    $w = $null; for ($k = 0; $k -lt 60 -and -not $w; $k++) { Start-Sleep -Milliseconds 500; $w = Wins | Where-Object { $_.Current.Name -eq 'Install a browser' } | Select-Object -First 1 }
    if (-not $w) { throw 'window not found' }
    Start-Sleep 1; Shot 'window' $w
    $btns = @($w.FindAll('Descendants', $all) | Where-Object { $_.Current.ClassName -match 'BUTTON' })
    "buttons: $($btns.Count)"; [void][T.U]::PostMessage([IntPtr]$btns[@('Thorium', 'Helium', 'SkyKakapo').IndexOf($target)].Current.NativeWindowHandle, 0xF5, [IntPtr]::Zero, [IntPtr]::Zero)
    $seen = @{}; $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt 330) {
        foreach ($x in @(Wins)) { try {
            $t = Texts $x; $key = $x.Current.Name + ($t -replace '[\d.,/ ]+ MB', '')
            if (-not $seen[$key]) { $seen[$key] = 1; "[$([int]$sw.Elapsed.TotalSeconds)s] <$($x.Current.Name)> $t"; Start-Sleep -Milliseconds 600; Shot "w$($seen.Count)" $x
                if ($Part -eq 'gui-cancel' -and $t -match 'Downloading') { 'closing'; [void][T.U]::PostMessage([IntPtr]$x.Current.NativeWindowHandle, 0x10, [IntPtr]::Zero, [IntPtr]::Zero); Start-Sleep 4
                    "windows left: $(@(Wins).Count), temp left: $(@(Get-ChildItem $env:TEMP -Filter 'g11-browser-*').Count), thorium: $(Test-Path "$env:LOCALAPPDATA\Thorium"), processes: $(@(Get-CimInstance Win32_Process | Where-Object CommandLine -match 'Install-Browser').Count)"; exit 0 }
                if ($t -match 'Install stable') { Click $x 'Install stable*' } elseif ($x.Current.Name -eq 'SkyKakapo Updater') { Click $x 'OK' } }
        } catch { "gone: $($_.Exception.Message)" } }
        if ((Texts $w) -match 'is installed\.|not installed\.') { break }
        Start-Sleep -Milliseconds 300
    }
    "end: $(Texts $w)"; Shot 'done' $w
}
Stop-Transcript | Out-Null
exit 0
