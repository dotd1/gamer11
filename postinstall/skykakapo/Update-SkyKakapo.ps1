<#
Update-SkyKakapo.ps1  (unofficial helper)

What it does:
  1. Reads the STABLE build id + SHA256 from the developer's page.
  2. Reads the SourceForge feed for pre-release builds (test / beta / alpha / canary / rc / nightly).
  3. If something newer than what you have exists, shows a Windows dialog with the installed,
     stable and pre-release versions and lets you pick what to install (or skip / later).
  4. Downloads it (with a progress window), verifies the hash, extracts it, and swaps it in.
     Stable builds: SHA256 from the developer page.  Pre-release builds: MD5 from the SourceForge feed
     (the developer page doesn't list pre-releases, so that's the only hash available).
  5. Keeps the previous version in "previous" so you can roll back.
  6. Carries over tmemutil.ini, the default PortableData folder and fx-autoconfig's config.js +
     defaults\pref\config-prefs.js (so userChrome scripts keep working after an update).

Layout under $InstallRoot:
  current\   the browser you run
  previous\  the last version (rollback)

Usage:
  .\Update-SkyKakapo.ps1                     # check; show a dialog if an update exists
  .\Update-SkyKakapo.ps1 -DryRun             # only report what it would do (no dialog)
  .\Update-SkyKakapo.ps1 -Unattended         # no dialog: install the newest stable silently (old behaviour)
  .\Update-SkyKakapo.ps1 -NoPrerelease       # ignore test/beta/alpha/canary builds
  .\Update-SkyKakapo.ps1 -ShowUpToDate       # also show a dialog when nothing is new
  .\Update-SkyKakapo.ps1 -Force              # offer the current stable build even if installed
  .\Update-SkyKakapo.ps1 -InstallAutostart   # run the check at every Windows logon
  .\Update-SkyKakapo.ps1 -RemoveAutostart    # undo that
#>
param(
    [string]$InstallRoot = "$env:LOCALAPPDATA\SkyKakapo",
    [string]$ShortcutPath = (Join-Path ([Environment]::GetFolderPath('Desktop')) 'SkyKakapo.lnk'),
    [string]$ProfilePath = '',   # absolute path of your profile folder (about:support -> Profile Folder). Pins it in tmemutil.ini so updates never switch profiles.
    [string]$Variant = 'win64-sse3-cspgo',   # which build flavour to match on SourceForge
    [switch]$DryRun,
    [switch]$Force,
    [switch]$Unattended,
    [switch]$NoPrerelease,
    [switch]$ShowUpToDate,
    [switch]$InstallAutostart,
    [switch]$RemoveAutostart
)

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$PageUrl = 'https://tete009.pages.dev/en-US/software'
$RssUrl  = 'https://sourceforge.net/projects/skykakapo/rss?path=/'
$SfFiles = 'https://sourceforge.net/projects/skykakapo/files'
$UA      = 'curl/8.5.0'   # SourceForge redirects straight to a mirror for curl-like clients
$PreTags = 'test|beta|alpha|canary|rc|nightly|pre|preview'

$Current      = Join-Path $InstallRoot 'current'
$Previous     = Join-Path $InstallRoot 'previous'
$Stage        = Join-Path $InstallRoot 'stage'
$StateFile    = Join-Path $InstallRoot 'installed-build.txt'
$VersionFile  = Join-Path $InstallRoot 'installed-version.txt'
$SkipFile     = Join-Path $InstallRoot 'skipped-build.txt'
$LogFile      = Join-Path $InstallRoot 'update.log'
$Download     = Join-Path $env:TEMP 'skykakapo-update.7z'
$StartupLink  = Join-Path ([Environment]::GetFolderPath('Startup')) 'SkyKakapo Update Check.lnk'

$Gui = -not ($Unattended -or $DryRun)

New-Item -ItemType Directory -Force -Path $InstallRoot | Out-Null

function Log([string]$msg) {
    $line = '{0}  {1}' -f (Get-Date -Format s), $msg
    Write-Host $line
    Add-Content -Path $LogFile -Value $line
}

# ---------------------------------------------------------------- autostart
if ($InstallAutostart -or $RemoveAutostart) {
    if ($RemoveAutostart) {
        Remove-Item $StartupLink -ErrorAction SilentlyContinue
        Write-Host "Autostart removed ($StartupLink)."
    }
    else {
        $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut($StartupLink)
        $lnk.TargetPath       = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
        $extra = if ($ProfilePath) { " -ProfilePath `"$ProfilePath`"" } else { '' }
        $lnk.Arguments        = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$PSCommandPath`"$extra"
        $lnk.WorkingDirectory = Split-Path $PSCommandPath
        $lnk.WindowStyle      = 7   # minimized
        $lnk.Description      = 'Checks for SkyKakapo updates at logon'
        $exe = Join-Path $Current 'skykakapo.exe'
        if (Test-Path $exe) { $lnk.IconLocation = "$exe,0" }
        $lnk.Save()
        Write-Host "Autostart installed: $StartupLink"
    }
    return
}

# ---------------------------------------------------------------- single instance
$mutex = New-Object System.Threading.Mutex($false, 'Local\SkyKakapoUpdater')
if (-not $mutex.WaitOne(0)) { Write-Host 'Another update check is already running.'; return }

# ---------------------------------------------------------------- GUI helpers
if ($Gui) {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    try {
        Add-Type -Namespace SkyKakapo -Name Dpi -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();'
        [void][SkyKakapo.Dpi]::SetProcessDPIAware()
    } catch {}
    [System.Windows.Forms.Application]::EnableVisualStyles()
}

function Get-AppIcon {
    $exe = Join-Path $Current 'skykakapo.exe'
    if (Test-Path $exe) { try { return [System.Drawing.Icon]::ExtractAssociatedIcon($exe) } catch {} }
    return [System.Drawing.SystemIcons]::Information
}

function Show-Message([string]$text, [string]$icon = 'Information') {
    if (-not $Gui) { return }
    [void][System.Windows.Forms.MessageBox]::Show($text, 'SkyKakapo Updater', 'OK', $icon)
}

# Returns 'stable', 'pre', 'skip' or 'later'
function Show-UpdateDialog($installed, $stable, $pre, [bool]$stableNew, [bool]$preNew) {
    $font  = New-Object System.Drawing.Font('Segoe UI', 10)
    $bold  = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
    $title = New-Object System.Drawing.Font('Segoe UI', 13, [System.Drawing.FontStyle]::Bold)

    $f = New-Object System.Windows.Forms.Form
    $f.Text            = 'SkyKakapo Update'
    $f.Font            = $font
    $f.Icon            = Get-AppIcon
    $f.FormBorderStyle = 'FixedDialog'
    $f.MaximizeBox     = $false
    $f.MinimizeBox     = $false
    $f.StartPosition   = 'CenterScreen'
    $f.TopMost         = $true
    $f.AutoSize        = $true
    $f.AutoSizeMode    = 'GrowAndShrink'
    $f.Padding         = New-Object System.Windows.Forms.Padding(18)

    $root = New-Object System.Windows.Forms.TableLayoutPanel
    $root.AutoSize = $true; $root.ColumnCount = 1; $root.Dock = 'Fill'
    $f.Controls.Add($root)

    $head = New-Object System.Windows.Forms.Label
    $head.AutoSize = $true; $head.Font = $title
    $head.Text = if ($stableNew -or $preNew) { 'A new version of SkyKakapo is available' } else { 'SkyKakapo is up to date' }
    $head.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 4)
    $root.Controls.Add($head)

    $sub = New-Object System.Windows.Forms.Label
    $sub.AutoSize = $true; $sub.ForeColor = [System.Drawing.SystemColors]::GrayText
    $sub.Text = if ($stableNew -or $preNew) { 'Do you want to install it?' } else { 'Nothing newer was found.' }
    $sub.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 14)
    $root.Controls.Add($sub)

    $grid = New-Object System.Windows.Forms.TableLayoutPanel
    $grid.AutoSize = $true; $grid.ColumnCount = 3
    $grid.Margin = New-Object System.Windows.Forms.Padding(0, 0, 0, 16)
    $root.Controls.Add($grid)

    function Add-Row([string]$name, [string]$value, [string]$tag, [System.Drawing.Color]$tagColor) {
        $a = New-Object System.Windows.Forms.Label; $a.AutoSize = $true; $a.Text = $name
        $a.Margin = New-Object System.Windows.Forms.Padding(0, 3, 18, 3)
        $b = New-Object System.Windows.Forms.Label; $b.AutoSize = $true; $b.Text = $value; $b.Font = $bold
        $b.Margin = New-Object System.Windows.Forms.Padding(0, 3, 12, 3)
        $c = New-Object System.Windows.Forms.Label; $c.AutoSize = $true; $c.Text = $tag; $c.ForeColor = $tagColor
        $c.Margin = New-Object System.Windows.Forms.Padding(0, 3, 0, 3)
        $grid.Controls.AddRange(@($a, $b, $c))
    }
    $green = [System.Drawing.Color]::FromArgb(0, 128, 60)
    $amber = [System.Drawing.Color]::FromArgb(190, 110, 0)
    $gray  = [System.Drawing.SystemColors]::GrayText

    Add-Row 'Installed version:' (Format-Ver $installed) '' $gray
    Add-Row 'Latest stable:' (Format-Ver $stable) $(if ($stableNew) { 'NEW' } else { '' }) $green
    if (-not $NoPrerelease) {
        if ($pre) {
            Add-Row "Latest pre-release:" (Format-Ver $pre) $(if ($preNew) { "NEW ($($pre.Tag.ToUpper()))" } else { 'not newer' }) $(if ($preNew) { $amber } else { $gray })
        } else {
            Add-Row 'Latest pre-release:' '(none found)' '' $gray
        }
    }

    $btns = New-Object System.Windows.Forms.FlowLayoutPanel
    $btns.AutoSize = $true; $btns.FlowDirection = 'LeftToRight'; $btns.Anchor = 'Right'
    $root.Controls.Add($btns)

    # The choice is stored on the form itself ($f.Tag); handlers use $this (the clicked button), no closures.
    $f.Tag = 'later'
    function Add-Btn([string]$text, [string]$value, [bool]$primary) {
        $b = New-Object System.Windows.Forms.Button
        $b.Text = $text; $b.Tag = $value; $b.AutoSize = $true
        $b.Padding = New-Object System.Windows.Forms.Padding(8, 2, 8, 2)
        $b.Add_Click({ $form = $this.FindForm(); $form.Tag = $this.Tag; $form.Close() })
        $btns.Controls.Add($b)
        if ($primary) { $f.AcceptButton = $b; $f.ActiveControl = $b }
        $b
    }
    if ($stableNew) { [void](Add-Btn "Install stable $($stable.Version)" 'stable' $true) }
    if ($preNew)    { [void](Add-Btn "Install $($pre.Tag) $($pre.Version)" 'pre' (-not $stableNew)) }
    if ($stableNew -or $preNew) { [void](Add-Btn 'Skip this version' 'skip' $false) }
    $later = Add-Btn $(if ($stableNew -or $preNew) { 'Remind me later' } else { 'OK' }) 'later' (-not ($stableNew -or $preNew))
    $f.CancelButton = $later

    [void]$f.ShowDialog()
    $choice = [string]$f.Tag
    $f.Dispose()
    return $choice
}

function Format-Ver($v) {
    if (-not $v) { return '(unknown)' }
    $label = if ($v.Tag) { "$($v.Version) $($v.Tag.ToUpper())" } else { $v.Version }
    if ($v.Build) { "$label  (build $($v.Build))" } else { $label }
}

# Downloads with a progress window in GUI mode, plain download otherwise.
function Get-File([string]$url, [string]$out, [string]$label) {
    if (Test-Path $out) { Remove-Item $out -Force }
    if (-not $Gui) {
        Invoke-WebRequest -Uri $url -OutFile $out -UserAgent $UA -MaximumRedirection 10 -UseBasicParsing
        return
    }
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'SkyKakapo Update'; $f.Icon = Get-AppIcon
    $f.Font = New-Object System.Drawing.Font('Segoe UI', 10)
    $f.FormBorderStyle = 'FixedDialog'; $f.ControlBox = $false
    $f.StartPosition = 'CenterScreen'; $f.TopMost = $true
    $f.ClientSize = New-Object System.Drawing.Size(460, 110)
    $lbl = New-Object System.Windows.Forms.Label
    $lbl.SetBounds(18, 16, 424, 24); $lbl.Text = "Downloading $label ..."
    $bar = New-Object System.Windows.Forms.ProgressBar
    $bar.SetBounds(18, 46, 424, 22); $bar.Maximum = 100
    $pct = New-Object System.Windows.Forms.Label
    $pct.SetBounds(18, 74, 424, 22); $pct.ForeColor = [System.Drawing.SystemColors]::GrayText
    $f.Controls.AddRange(@($lbl, $bar, $pct))
    $f.Show(); [System.Windows.Forms.Application]::DoEvents()

    $wc = New-Object System.Net.WebClient
    $wc.Headers.Add('User-Agent', $UA)
    Register-ObjectEvent $wc DownloadProgressChanged -SourceIdentifier skyProg | Out-Null
    try {
        # The task says when the download is over; the events only move the progress bar. An event can already be gone
        # from the queue when it is removed ("Event with identifier ... does not exist"), which must not stop the update.
        $task = $wc.DownloadFileTaskAsync([uri]$url, $out)
        $got = 0L; $idle = [Diagnostics.Stopwatch]::StartNew()
        while (-not $task.IsCompleted) {
            [System.Windows.Forms.Application]::DoEvents()
            foreach ($e in @(Get-Event -SourceIdentifier skyProg -ErrorAction SilentlyContinue)) {
                $a = $e.SourceEventArgs
                if ($a.BytesReceived -gt $got) { $got = $a.BytesReceived; $idle.Restart() }
                $bar.Value = [Math]::Min(100, [Math]::Max(0, $a.ProgressPercentage))
                $pct.Text = '{0:N1} / {1:N1} MB' -f ($a.BytesReceived / 1MB), ($a.TotalBytesToReceive / 1MB)
                Remove-Event -EventIdentifier $e.EventIdentifier -ErrorAction SilentlyContinue
            }
            # This window has no close button, so a dead connection must not keep it open forever.
            if ($idle.Elapsed.TotalSeconds -gt 60) { $wc.CancelAsync(); throw 'Download failed: nothing received for 60 seconds.' }
            Start-Sleep -Milliseconds 50
        }
    }
    finally {
        Unregister-Event skyProg -ErrorAction SilentlyContinue
        $wc.Dispose(); $f.Close(); $f.Dispose()
    }
    if ($task.IsFaulted) { throw "Download failed: $($task.Exception.GetBaseException().Message)" }
}

# Sets Key=Value inside [Section] of an ini file, creating section/key/file as needed.
function Set-IniValue([string]$File, [string]$Section, [string]$Key, [string]$Value) {
    $lines = New-Object 'System.Collections.Generic.List[string]'
    if (Test-Path $File) { Get-Content $File | ForEach-Object { $lines.Add([string]$_) } }
    $inSec = $false; $secIdx = -1; $done = $false
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $t = $lines[$i].Trim()
        if ($t -match '^\[(.+)\]$') {
            if ($inSec -and -not $done) { $lines.Insert($i, "$Key=$Value"); $done = $true; break }
            $inSec = ($Matches[1] -ieq $Section)
            if ($inSec) { $secIdx = $i }
        }
        elseif ($inSec -and ($t -match ('^' + [regex]::Escape($Key) + '\s*='))) {
            $lines[$i] = "$Key=$Value"; $done = $true; break
        }
    }
    if (-not $done) {
        if ($secIdx -ge 0) { $lines.Insert($secIdx + 1, "$Key=$Value") }
        else { $lines.Add("[$Section]"); $lines.Add("$Key=$Value") }
    }
    Set-Content -Path $File -Value $lines -Encoding Default
}

# Creates the desktop shortcut, or repoints an existing one, at current\<exe>.
function Set-DesktopShortcut {
    $exe = @('skykakapo.exe', 'firefox.exe') |
        ForEach-Object { Join-Path $Current $_ } |
        Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $exe) { Log 'No browser exe found in current\; shortcut not updated.'; return }

    $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut($ShortcutPath)
    if (($lnk.TargetPath -eq $exe) -and ($lnk.WorkingDirectory -eq $Current)) { return }

    $lnk.TargetPath       = $exe
    $lnk.WorkingDirectory = $Current
    $lnk.IconLocation     = "$exe,0"
    $lnk.Save()
    Log "Shortcut set: $ShortcutPath -> $exe"
}

function Get-InstalledInfo {
    $build = if (Test-Path $StateFile) { (Get-Content $StateFile -Raw).Trim() } else { '' }
    $ver = ''; $tag = ''
    if (Test-Path $VersionFile) {
        $raw = (Get-Content $VersionFile -Raw).Trim()
        if ($raw -match '^(?<v>[\d.]+)(?:-(?<t>\w+))?$') { $ver = $Matches.v; $tag = "$($Matches.t)" }
    }
    if (-not $ver) {
        $ini = Join-Path $Current 'application.ini'
        if (Test-Path $ini) {
            $m = Select-String -Path $ini -Pattern '^Version=(.+)$' | Select-Object -First 1
            if ($m) { $ver = $m.Matches[0].Groups[1].Value.Trim() }
        }
    }
    if (-not ($ver -or $build)) { return $null }
    [pscustomobject]@{ Version = $ver; Build = $build; Tag = $tag }
}

function Test-Running {
    Get-Process -ErrorAction SilentlyContinue |
        Where-Object { $_.Path -and $_.Path.StartsWith($Current, [StringComparison]::OrdinalIgnoreCase) }
}

# ---------------------------------------------------------------- main
try {
    # 1. Stable build info from the developer's page
    $page = (Invoke-WebRequest -Uri $PageUrl -UseBasicParsing -UserAgent $UA).Content
    $rx = 'SkyKakapo\s+(\d+(?:\.\d+)*)\s+\[(\d{10})[^\]]*\].*?SHA256(?:<[^>]*>|[\s:])*([0-9a-fA-F]{64})'
    $m = [regex]::Match($page, $rx, 'Singleline')
    if (-not $m.Success) { throw 'Could not find the stable build on the developer page (layout may have changed).' }
    $stable = [pscustomobject]@{
        Version = $m.Groups[1].Value; Build = $m.Groups[2].Value; Tag = ''
        Hash = $m.Groups[3].Value.ToLower(); HashAlgo = 'SHA256'; Path = $null
    }
    Log "Stable on developer page: $($stable.Version) (build $($stable.Build))"

    # 2. SourceForge feed: file for the stable build, plus newest pre-release
    $rss = (Invoke-WebRequest -Uri $RssUrl -UseBasicParsing -UserAgent $UA).Content
    $fileRx = '^/[^/]+/skykakapo-(?<ver>\d+(?:\.\d+)*)-(?<build>\d{10})\.[^/]*' + [regex]::Escape($Variant) +
              '(?:-(?<tag>(?:' + $PreTags + ')\d*))?\.7z$'
    $files = foreach ($it in [regex]::Matches($rss, '<item>.*?</item>', 'Singleline')) {
        $path = [regex]::Match($it.Value, '<title><!\[CDATA\[([^\]]+)\]\]></title>').Groups[1].Value
        $md5  = [regex]::Match($it.Value, '<media:hash algo="md5">([0-9a-fA-F]{32})</media:hash>').Groups[1].Value
        $fm = [regex]::Match($path, $fileRx, 'IgnoreCase')
        if ($fm.Success) {
            [pscustomobject]@{
                Version = $fm.Groups['ver'].Value; Build = $fm.Groups['build'].Value
                Tag = $fm.Groups['tag'].Value.ToLower(); Path = $path
                Hash = $md5.ToLower(); HashAlgo = 'MD5'
            }
        }
    }
    $stableFile = $files | Where-Object { (-not $_.Tag) -and ($_.Build -eq $stable.Build) } | Select-Object -First 1
    if ($stableFile) { $stable.Path = $stableFile.Path }

    $pre = $null
    if (-not $NoPrerelease) {
        $pre = $files | Where-Object { $_.Tag } | Sort-Object { [long]$_.Build } -Descending | Select-Object -First 1
        if ($pre) { Log "Newest pre-release on SourceForge: $($pre.Version)-$($pre.Tag) (build $($pre.Build))" }
        else      { Log 'No pre-release builds found on SourceForge.' }
    }

    $installed = Get-InstalledInfo
    Log "Installed: $(Format-Ver $installed)"

    $instBuild = if ($installed -and $installed.Build) { [long]$installed.Build } else { 0L }
    $stableNew = $Force -or ([long]$stable.Build -gt $instBuild)
    $preNew    = [bool]$pre -and ([long]$pre.Build -gt $instBuild) -and ([long]$pre.Build -gt [long]$stable.Build)

    # Respect "Skip this version" unless something newer than the skipped build appeared
    $skipped = if (Test-Path $SkipFile) { [long]((Get-Content $SkipFile -Raw).Trim()) } else { 0L }
    if ($Gui -and -not $Force) {
        if ($stableNew -and [long]$stable.Build -le $skipped) { $stableNew = $false }
        if ($preNew    -and [long]$pre.Build    -le $skipped) { $preNew    = $false }
    }

    if (-not ($stableNew -or $preNew)) {
        Log 'Up to date.'
        if ($ShowUpToDate -and $Gui) { [void](Show-UpdateDialog $installed $stable $pre $false $false) }
        if (-not $DryRun) { Set-DesktopShortcut }
        return
    }

    # 3. Decide what to install
    if ($Unattended) {
        if (-not $stableNew) { Log 'Only a pre-release is newer; unattended mode installs stable only.'; return }
        $target = $stable
    }
    elseif ($DryRun) {
        if ($stableNew) { Log "DRY RUN: stable $($stable.Version) is newer than installed." }
        if ($preNew)    { Log "DRY RUN: pre-release $($pre.Version)-$($pre.Tag) is newer than installed." }
        return
    }
    else {
        $choice = Show-UpdateDialog $installed $stable $pre $stableNew $preNew
        Log "User chose: $choice"
        switch ($choice) {
            'stable' { $target = $stable }
            'pre'    { $target = $pre }
            'skip'   {
                $max = @($(if ($stableNew) { [long]$stable.Build }), $(if ($preNew) { [long]$pre.Build })) | Measure-Object -Maximum
                Set-Content -Path $SkipFile -Value $max.Maximum
                Log "Skipping up to build $($max.Maximum)."
                return
            }
            default  { return }
        }
    }

    if (-not $target.Path) { throw "Build $($target.Build) is not in the SourceForge feed yet. Try again later." }
    if (-not $target.Hash) { throw "No $($target.HashAlgo) hash available for $($target.Path); refusing to install unverified." }
    $url = "$SfFiles$([uri]::EscapeUriString($target.Path))/download"
    Log "Matched file: $($target.Path)"

    # Don't swap files under a running browser
    while (Test-Running) {
        if (-not $Gui) { Log 'SkyKakapo is running; skipping until next run.'; return }
        $r = [System.Windows.Forms.MessageBox]::Show(
            "SkyKakapo is running.`n`nClose all SkyKakapo windows, then click Retry.",
            'SkyKakapo Updater', 'RetryCancel', 'Warning')
        if ($r -ne 'Retry') { Log 'Cancelled: browser was running.'; return }
    }

    # 4. Download + verify
    $label = "SkyKakapo $(Format-Ver $target)"
    Get-File $url $Download $label
    $actual = (Get-FileHash $Download -Algorithm $target.HashAlgo).Hash.ToLower()
    if ($actual -ne $target.Hash) { throw "$($target.HashAlgo) mismatch. Expected $($target.Hash), got $actual. Aborting." }
    Log "$($target.HashAlgo) verified."

    # 5. Extract (7-Zip if installed, otherwise Windows 11's built-in tar)
    if (Test-Path $Stage) { Remove-Item $Stage -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $Stage | Out-Null
    $sevenZip = @("$env:ProgramFiles\7-Zip\7z.exe", "${env:ProgramFiles(x86)}\7-Zip\7z.exe") |
        Where-Object { Test-Path $_ } | Select-Object -First 1
    if ($sevenZip) { & $sevenZip x $Download "-o$Stage" -y | Out-Null }
    else { & tar.exe -xf $Download -C $Stage }
    if ($LASTEXITCODE -ne 0) { throw 'Extraction failed.' }

    $src = $Stage
    $dirs  = @(Get-ChildItem $Stage -Directory)
    $filesInStage = @(Get-ChildItem $Stage -File)
    if (($dirs.Count -eq 1) -and ($filesInStage.Count -eq 0)) { $src = $dirs[0].FullName }

    # Browser may have been started during the download
    if (Test-Running) { throw 'SkyKakapo was started during the download; nothing was changed. Close it and run the update again.' }

    # 6. Swap, keeping the old version and your settings
    if (Test-Path $Current) {
        if (Test-Path $Previous) { Remove-Item $Previous -Recurse -Force }
        Move-Item $Current $Previous
        $ini = Join-Path $Previous 'tmemutil.ini'
        if (Test-Path $ini) { Copy-Item $ini $src -Force }
        # fx-autoconfig's loader lives in the browser folder; without it the profile's .uc.js scripts stop running
        foreach ($f in 'config.js', 'defaults\pref\config-prefs.js') {
            $old = Join-Path $Previous $f
            if (Test-Path $old) {
                $new = Join-Path $src $f
                New-Item -ItemType Directory -Force -Path (Split-Path -Parent $new) | Out-Null
                Copy-Item $old $new -Force
                Log "Carried over $f"
            }
        }
        $pd = Join-Path $Previous 'PortableData'
        if (Test-Path $pd) {
            robocopy $pd (Join-Path $src 'PortableData') /E /NFL /NDL /NJH /NJS /NP | Out-Null
            $global:LASTEXITCODE = 0
        }
    }
    if ($ProfilePath) {
        Set-IniValue (Join-Path $src 'tmemutil.ini') 'Env' 'XRE_PROFILE_PATH' $ProfilePath
        Log "Profile pinned: $ProfilePath"
    }
    Move-Item $src $Current
    if (Test-Path $Stage) { Remove-Item $Stage -Recurse -Force }
    Remove-Item $Download -Force -ErrorAction SilentlyContinue

    Set-Content -Path $StateFile -Value $target.Build
    Set-Content -Path $VersionFile -Value $(if ($target.Tag) { "$($target.Version)-$($target.Tag)" } else { $target.Version })
    Remove-Item $SkipFile -ErrorAction SilentlyContinue
    Log "Updated to $(Format-Ver $target)."
    Set-DesktopShortcut
    Show-Message "SkyKakapo was updated to $(Format-Ver $target).`n`nThe previous version is kept in:`n$Previous"
}
catch {
    Log "ERROR: $($_.Exception.Message)"
    if ($Gui -and $target) { Show-Message "Update failed:`n`n$($_.Exception.Message)" 'Error' }
    exit 1
}
finally {
    if ($mutex) { try { $mutex.ReleaseMutex() } catch {}; $mutex.Dispose() }
}
