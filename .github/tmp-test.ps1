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
    Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Windows.Forms, System.Drawing
    function Shot([string]$n) { $r = [Windows.Forms.SystemInformation]::VirtualScreen; $m = New-Object Drawing.Bitmap $r.Width, $r.Height; $g = [Drawing.Graphics]::FromImage($m); $g.CopyFromScreen($r.Location, [Drawing.Point]::Empty, $r.Size); $m.Save("$PWD\out\$n.png") }
    function Texts($w) { ($w.FindAll('Descendants', [Windows.Automation.Condition]::TrueCondition) | ForEach-Object { $_.Current.Name }) -join ' | ' }
    Shot 'desktop'
    Start-Process $lnk
    $cond = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::NameProperty, 'Install a browser')
    $w = $null; for ($k = 0; $k -lt 60 -and -not $w; $k++) { Start-Sleep -Milliseconds 500
        $w = [Windows.Automation.AutomationElement]::RootElement.FindAll('Children', $cond) | Where-Object { $_.Current.ClassName -like 'WindowsForms*' } | Select-Object -First 1 }
    if (-not $w) { Shot 'nowindow'; throw 'window not found' }
    Start-Sleep 1; Texts $w; Shot 'window'
    $bc = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::NameProperty, 'Install or update Helium')
    $btn = $w.FindFirst('Descendants', $bc)
    # Invoke blocks until the click handler ends, so do it from another process
    $job = Start-Job { Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
        $r = [Windows.Automation.AutomationElement]::RootElement
        $b = $r.FindFirst('Descendants', (New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::NameProperty, 'Install or update Helium')))
        $b.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke() }
    $last = ''; $shots = 0
    for ($k = 0; $k -lt 400; $k++) {
        $t = Texts $w; if ($t -ne $last) { "[$k] $t"; $last = $t; if ($t -match 'Downloading' -and $shots -lt 2) { $shots++; Start-Sleep -Milliseconds 700; Shot "downloading$shots" } }
        if ($t -match 'is installed\.|not installed\.') { break }
        Start-Sleep -Milliseconds 300
    }
    Start-Sleep 1; Shot 'done'
}
Stop-Transcript | Out-Null
