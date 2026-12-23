<#
Install-Browser.ps1 - the "Install a browser" desktop shortcut.

Shows a window with Thorium, Helium and SkyKakapo. The one you pick is downloaded in its newest version at that
moment and installed for the current user. Picking one that is installed updates it.

Because "newest" can't be pinned to a SHA-256 in this repo, each download is checked against what its publisher says:
  Thorium    SHA-256 that GitHub lists for the release file. The installer is not signed.
             Newest release with a Windows installer from Alex313031/Thorium-Win or gz83/thorium. gz83 maintains
             Thorium while Alex is away; the releases in Alex's repo have no files and link to gz83's.
  Helium     SHA-256 that GitHub lists for the release file (imputnet/helium-windows), and a valid imput LLC signature.
  SkyKakapo  done by Update-SkyKakapo.ps1 (same folder): SHA-256 from the developer's page.
Nothing is run when a check fails.

Usage:
  .\Install-Browser.ps1                     # the window
  .\Install-Browser.ps1 -List               # print installed and newest versions
  .\Install-Browser.ps1 -Browser Helium     # install without the window
#>
param(
    [ValidateSet('Thorium', 'Helium', 'SkyKakapo')][string]$Browser,
    [switch]$List,
    [string]$SkyProfile = 'D:\profiles\SkyKakapo\k6lc21ui.default-release-1'   # used when it exists, as in pi.skykakapo
)

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Gui        = -not ($Browser -or $List)
$UA         = 'gamer11-browser-installer'   # the GitHub API refuses requests without a user agent
$SkyUpdater = Join-Path $PSScriptRoot 'Update-SkyKakapo.ps1'
$SkyRoot    = "$env:LOCALAPPDATA\SkyKakapo"
$script:Cancel = $false

Add-Type -Namespace Gamer11 -Name Native -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern bool IsProcessorFeaturePresent(uint feature);
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
'@

# Thorium has one installer per CPU level; the wrong one crashes at start. 40 = AVX2, 38 = SSE4.2.
$ThoriumBuild = if ([Gamer11.Native]::IsProcessorFeaturePresent(40)) { 'AVX2' } elseif ([Gamer11.Native]::IsProcessorFeaturePresent(38)) { 'SSE4' } else { 'SSE3' }

$Browsers = [ordered]@{
    Thorium   = @{ About = "Chromium tuned for speed ($ThoriumBuild build for this CPU)"
                   Repos = 'Alex313031/Thorium-Win', 'gz83/thorium'; File = "^thorium_${ThoriumBuild}_mini_installer\.exe$"
                   Arguments = '--silent --do-not-launch-chrome' }   # without --silent its setup window waits for clicks
    Helium    = @{ About = 'Chromium without Google, with an ad blocker'
                   Repos = @('imputnet/helium-windows'); File = '^helium_[\d.]+_x64-installer\.exe$'
                   Arguments = '/S'; Signer = 'O=imput LLC,' }
    SkyKakapo = @{ About = 'Firefox-based (Tete''s build)' }
}

function Get-Installed([string]$Name) {
    if ($Name -eq 'SkyKakapo') {
        if ((Test-Path -LiteralPath "$SkyRoot\current\skykakapo.exe") -and (Test-Path -LiteralPath "$SkyRoot\installed-version.txt")) { return (Get-Content -LiteralPath "$SkyRoot\installed-version.txt" -Raw).Trim() }
        return $null
    }
    foreach ($k in 'HKCU:\Software', 'HKLM:\SOFTWARE', 'HKLM:\SOFTWARE\WOW6432Node') {
        $e = Get-ItemProperty -Path "$k\Microsoft\Windows\CurrentVersion\Uninstall\*" -ErrorAction SilentlyContinue |
            Where-Object { $_.PSObject.Properties['DisplayName'] -and $_.DisplayName -match "^$Name\b" } | Select-Object -First 1
        if ($e) { return [string]$e.DisplayVersion }
    }
}

function Get-SkyBuild { [string](Get-Content -LiteralPath "$SkyRoot\installed-build.txt" -ErrorAction SilentlyContinue | Select-Object -First 1) }

# Newest full release that has the installer for this PC: version, url, SHA-256.
function Get-Latest([string]$Name) {
    $b = $Browsers[$Name]
    $found = foreach ($repo in $b.Repos) {
        $json = [IO.Path]::GetTempFileName()
        try {
            Save-File "https://api.github.com/repos/$repo/releases?per_page=10" $json $null
            # Assigned first: Windows PowerShell passes a JSON array down the pipeline as one object.
            try { $releases = [IO.File]::ReadAllText($json) | ConvertFrom-Json } catch { throw 'the answer was not from GitHub. Does this network need a sign-in page first?' }
        } catch {
            if ($_.Exception.Message -match '\((403|429)\)') { throw 'GitHub allows 60 lookups an hour without signing in, and they are used up. Try again in an hour.' }
            throw "Could not look up $Name on GitHub: $($_.Exception.Message)"
        } finally { Remove-Item -LiteralPath $json -Force -ErrorAction SilentlyContinue }
        foreach ($r in $releases) {
            if ($r.draft -or $r.prerelease -or $r.tag_name -notmatch '^[Mv]?(\d+(?:\.\d+){1,3})$') { continue }
            $version = [version]$Matches[1]
            $a = $r.assets | Where-Object { $_.name -match $b.File } | Select-Object -First 1
            if ($a) { [pscustomobject]@{ Version = $version; Name = $a.name; Url = $a.browser_download_url; Digest = [string]$a.digest } }
        }
    }
    $new = $found | Sort-Object Version -Descending | Select-Object -First 1
    if (-not $new) { throw "No $Name installer found in the releases of $($b.Repos -join ' or ')." }
    if ($new.Digest -notmatch '^sha256:[0-9a-f]{64}$') { throw "GitHub lists no SHA-256 for $($new.Name); not installing it unchecked." }
    $new
}

# Waits for a network task while the window stays usable. Gives up when it takes too long or the window is closed.
function Wait-Net($Task, [Net.HttpWebRequest]$Request, [int]$Seconds) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while (-not $Task.IsCompleted) {
        if ($Gui) { [Windows.Forms.Application]::DoEvents() }
        if ($script:Cancel) { $Request.Abort(); throw 'Cancelled.' }
        if ($sw.Elapsed.TotalSeconds -gt $Seconds) { $Request.Abort(); throw "The connection stalled (nothing received for $Seconds seconds)." }
        [void][Threading.Tasks.Task]::WaitAny(@($Task), 50)
    }
    if ($Task.IsFaulted) { throw $Task.Exception.GetBaseException().Message }
    $Task.Result
}

# Download in blocks, so the window stays usable. $OnProgress gets (bytes done, bytes total).
function Save-File([string]$Url, [string]$OutFile, [scriptblock]$OnProgress) {
    $req = [Net.HttpWebRequest]::Create($Url)
    $req.UserAgent = $UA
    $res = Wait-Net $req.GetResponseAsync() $req 30
    try {
        $in = $res.GetResponseStream(); $out = [IO.File]::Create($OutFile)
        try {
            $buf = New-Object byte[] 262144; $done = 0L
            while (($n = Wait-Net $in.ReadAsync($buf, 0, $buf.Length) $req 60) -gt 0) {
                $out.Write($buf, 0, $n); $done += $n
                if ($OnProgress) { & $OnProgress $done $res.ContentLength }
                if ($script:Cancel) { throw 'Cancelled.' }
            }
        } finally { $out.Dispose(); $in.Dispose() }
        if ($res.ContentLength -gt 0 -and $done -ne $res.ContentLength) { throw "The download stopped early ($done of $($res.ContentLength) bytes)." }
    } finally { $res.Dispose() }
}

function Wait-Setup([Diagnostics.Process]$Process, [int]$Minutes) {   # 0 = no limit
    [void]$Process.Handle   # keeps ExitCode readable after the process has ended
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while (-not $Process.WaitForExit(100)) {
        if ($Gui) { [Windows.Forms.Application]::DoEvents() }
        if ($Minutes -and $sw.Elapsed.TotalMinutes -gt $Minutes) { throw "The installer is still not done after $Minutes minutes. Restart the PC and try again." }
    }
    $Process.ExitCode
}

# Installs the newest version and returns the line to show. Throws when anything is wrong.
function Install-Browser([string]$Name, [scriptblock]$OnStatus, [scriptblock]$OnProgress) {
    if ($Name -eq 'SkyKakapo') {
        if (-not (Test-Path -LiteralPath $SkyUpdater)) { throw "$SkyUpdater is missing. Run `"gamer11 post-install`" from Start to get it." }
        & $OnStatus 'Checking for the newest SkyKakapo...'
        $before = Get-SkyBuild
        # Picking it here overrides an earlier "Skip this version" in the updater.
        Remove-Item -LiteralPath "$SkyRoot\skipped-build.txt" -Force -ErrorAction SilentlyContinue
        $psArgs = "-NoProfile -ExecutionPolicy Bypass -File `"$SkyUpdater`" -NoPrerelease " + $(if ($Gui) { '-ShowUpToDate' } else { '-Unattended' })
        if (Test-Path -LiteralPath "$SkyProfile\prefs.js") { $psArgs += " -ProfilePath `"$SkyProfile`"" }
        # -NoNewWindow, not -WindowStyle Hidden: Windows would hide the updater's own dialog as well.
        $code = Wait-Setup (Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -ArgumentList $psArgs -NoNewWindow -PassThru)
        if ($code -ne 0) { throw "The SkyKakapo updater failed. Details: $SkyRoot\update.log" }
        $v = Get-Installed $Name
        if (-not $v) { return 'SkyKakapo was not installed.' }
        # Unchanged: already the newest, or the update was put off (dialog closed, or SkyKakapo was open).
        if ((Get-SkyBuild) -eq $before) { return "SkyKakapo stays at $v." }
        return "SkyKakapo $v is installed."
    }

    $b = $Browsers[$Name]
    & $OnStatus "Looking up the newest $Name..."
    $new = Get-Latest $Name
    # A new folder each time: nothing else can have put a file there.
    $dir = Join-Path $env:TEMP "g11-browser-$([guid]::NewGuid().ToString('N'))"
    New-Item -ItemType Directory -Path $dir | Out-Null
    try {
        $setup = Join-Path $dir $new.Name
        & $OnStatus "Downloading $Name $($new.Version)..."
        Save-File $new.Url $setup $OnProgress
        & $OnStatus "Checking $Name $($new.Version)..."
        $hash = (Get-FileHash -LiteralPath $setup -Algorithm SHA256).Hash
        if ($hash -ne $new.Digest.Substring(7)) { throw "SHA-256 mismatch for $($new.Name) (got $hash). Nothing was installed." }
        if ($b.Signer) {
            $sig = Get-AuthenticodeSignature -LiteralPath $setup
            if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notlike "*$($b.Signer)*") { throw "$($new.Name) has no valid $Name signature ($($sig.Status)). Nothing was installed." }
        }
        & $OnStatus "Installing $Name $($new.Version)..."
        # The installers unpack into TEMP and Helium's leaves its files there: give them this folder, removed below.
        $temp = $env:TEMP, $env:TMP
        try { $env:TEMP = $env:TMP = $dir; $p = Start-Process -FilePath $setup -ArgumentList $b.Arguments -PassThru }
        finally { $env:TEMP, $env:TMP = $temp }
        $code = Wait-Setup $p 10
        $v = Get-Installed $Name
        if ($code -ne 0 -or -not $v) { throw "The $Name installer failed (exit code $code)." }
        "$Name $($new.Version) is installed. If it was open, restart it to finish the update."
    } finally { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue }
}

# ---------------------------------------------------------------- without the window
if ($List) {
    foreach ($n in $Browsers.Keys) {
        [pscustomobject]@{ Browser = $n; Installed = Get-Installed $n; Newest = $(if ($n -eq 'SkyKakapo') { '(the updater checks)' } else { (Get-Latest $n).Version }) }
    }
    return
}

# One at a time: two installers of the same browser get in each other's way.
$mutex = New-Object Threading.Mutex($false, 'Local\Gamer11BrowserInstaller')
try { $first = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $first = $true }   # the last one was killed
if (-not $first) {
    if (-not $Gui) { throw 'Another browser install is already open.' }
    Add-Type -AssemblyName System.Windows.Forms
    [void][Windows.Forms.MessageBox]::Show('"Install a browser" is already open.', 'Install a browser', 'OK', 'Information')
    return
}

if ($Browser) { Install-Browser $Browser { param($t) Write-Host $t } $null; return }

# ---------------------------------------------------------------- the window
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[void][Gamer11.Native]::SetProcessDPIAware()
[Windows.Forms.Application]::EnableVisualStyles()

$form = New-Object Windows.Forms.Form
$form.Text = 'Install a browser'
$form.Font = New-Object Drawing.Font('Segoe UI', 10)
$form.FormBorderStyle = 'FixedDialog'; $form.MaximizeBox = $false
$form.StartPosition = 'CenterScreen'
$form.AutoSize = $true; $form.AutoSizeMode = 'GrowAndShrink'
$form.Padding = New-Object Windows.Forms.Padding(16)

$grid = New-Object Windows.Forms.TableLayoutPanel
$grid.AutoSize = $true; $grid.ColumnCount = 2; $grid.Dock = 'Fill'
$form.Controls.Add($grid)

$bold = New-Object Drawing.Font('Segoe UI', 11, [Drawing.FontStyle]::Bold)
$gray = [Drawing.SystemColors]::GrayText
$ui = @{}

function Update-Row([string]$Name) {
    $v = Get-Installed $Name
    $ui[$Name].State.Text = if ($v) { "Installed: $v" } else { 'Not installed' }
    $ui[$Name].Button.Text = if ($v) { 'Update' } else { 'Install' }
}

foreach ($n in $Browsers.Keys) {
    $text = New-Object Windows.Forms.FlowLayoutPanel
    $text.FlowDirection = 'TopDown'; $text.AutoSize = $true; $text.WrapContents = $false
    $text.Margin = New-Object Windows.Forms.Padding(0, 0, 32, 14)
    $name = New-Object Windows.Forms.Label; $name.AutoSize = $true; $name.Font = $bold; $name.Text = $n
    $about = New-Object Windows.Forms.Label; $about.AutoSize = $true; $about.Text = $Browsers[$n].About
    $state = New-Object Windows.Forms.Label; $state.AutoSize = $true; $state.ForeColor = $gray
    $text.Controls.AddRange(@($name, $about, $state))
    $button = New-Object Windows.Forms.Button
    $button.Tag = $n; $button.AutoSize = $true; $button.Anchor = 'Right'
    $button.MinimumSize = New-Object Drawing.Size(110, 34)
    $button.AccessibleName = "Install or update $n"
    $grid.Controls.Add($text); $grid.Controls.Add($button)
    $ui[$n] = @{ State = $state; Button = $button }
    Update-Row $n
    $button.Add_Click({
        $picked = [string]$this.Tag
        $script:Busy = $true; $script:Cancel = $false
        foreach ($r in $ui.Values) { $r.Button.Enabled = $false }
        try {
            $status.Text = Install-Browser $picked {
                param($t) $status.Text = $t; $bar.Value = 0; [Windows.Forms.Application]::DoEvents()
            } {
                param($done, $total) if ($total -gt 0) { $bar.Value = [int](100 * $done / $total) }; [Windows.Forms.Application]::DoEvents()
            }
        } catch {
            $status.Text = "$picked was not installed."
            if (-not $script:Cancel) { [void][Windows.Forms.MessageBox]::Show($form, $_.Exception.Message, 'Install a browser', 'OK', 'Error') }
        }
        $bar.Value = 0; $script:Busy = $false
        if ($script:Cancel) { $form.Close(); return }
        foreach ($r in $ui.Values) { $r.Button.Enabled = $true }
        Update-Row $picked
    })
}

$status = New-Object Windows.Forms.Label
$status.AutoSize = $true; $status.MaximumSize = New-Object Drawing.Size(440, 0)
$status.Text = 'Pick a browser. Its newest version is downloaded and installed.'
$bar = New-Object Windows.Forms.ProgressBar
$bar.Dock = 'Fill'; $bar.Height = 16
$grid.Controls.Add($status); $grid.SetColumnSpan($status, 2)
$grid.Controls.Add($bar); $grid.SetColumnSpan($bar, 2)

# Closing during a download stops it; an installer that is already running is left to finish.
$script:Busy = $false
$form.Add_FormClosing({ if ($script:Busy) { $script:Cancel = $true; $_.Cancel = $true; $status.Text = 'Stopping...' } })

[void]$form.ShowDialog()
$form.Dispose()
