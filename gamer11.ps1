<#
.SYNOPSIS
    gamer11 - build a debloated, privacy-hardened Windows 11 ISO for gaming that fits on an 8 GB USB stick.

.DESCRIPTION
    Based on tiny11maker / nano11builder, with tweaks taken from the win-config docs (see catalog\*.psd1, every
    entry names its source). Two headline toggles:
      -Gaming  On   keeps Microsoft Store, Xbox app, Xbox sign-in, Game Bar, Gaming Services prerequisites, WebView2
                    and every service Game Pass titles need (Forza Horizon, Halo, ...). Conflicting tweaks are refused.
      -Updates SecurityOnly (default) | On | Manual | Off   - see catalog\50-updates.psd1.

    Run without parameters for an interactive menu.

.EXAMPLE
    .\gamer11.ps1 -Iso .\Win11.iso -Gaming On -Updates SecurityOnly
.EXAMPLE
    .\gamer11.ps1 -PlanOnly -Gaming Off -Updates Off      # print what would be done, touch nothing
.EXAMPLE
    .\gamer11.ps1 -SelfTest                                # check every toggle combination against the safety rules
#>
[CmdletBinding()]
param(
    [string]$Iso,
    [string]$Edition = 'Windows 11 Pro',
    [ValidateSet('On', 'Off')][string]$Gaming,
    [ValidateSet('SecurityOnly', 'On', 'Manual', 'Off')][string]$Updates,
    [ValidateSet('Configured', 'Removed')][string]$Defender,
    [ValidateSet('On', 'Off')][string]$VBS,
    [ValidateSet('Desktop', 'Laptop')][string]$Power,
    [ValidateSet('Remove', 'Keep')][string]$Edge,
    [ValidateSet('Keep', 'Remove')][string]$WebView2,
    [ValidateSet('Off', 'On')][string]$Location,
    [ValidateSet('Allow', 'Prevent')][string]$DeviceEncryption,
    [ValidateSet('Local', 'Microsoft')][string]$Account,
    [ValidateSet('On', 'Off')][string]$PostInstall,
    [string]$WorkDir,
    [string]$OutputIso,
    [switch]$SplitWim,
    [double]$MaxMediaGB = 7.0,
    [string[]]$UpdatePackages = @(),
    [switch]$PlanOnly,
    [switch]$SelfTest,
    [switch]$ExportPostInstall,
    [switch]$NoMenu,
    [switch]$KeepWork,
    [string]$Oscdimg
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
$root = $PSScriptRoot
Import-Module (Join-Path $root 'lib\Catalog.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'lib\Image.psm1') -Force -DisableNameChecking
Import-Module (Join-Path $root 'lib\Setup.psm1') -Force -DisableNameChecking

$catalog = Import-G11Catalog -Path (Join-Path $root 'catalog')
$schema = Get-G11ProfileSchema

# ----------------------------------------------------------------------------------------------------------
# Self-test: every combination of the options must either be rejected by Test-G11Profile or pass the gaming
# safety rules. No image needed.
# ----------------------------------------------------------------------------------------------------------
# postinstall/PostInstall.ps1 in the repo is what every install downloads. Regenerate it after changing the catalog.
$postInstallFile = Join-Path $root 'postinstall\PostInstall.ps1'
function Get-G11PostInstallText { New-G11PostInstallScript -Plan (Resolve-G11Plan -Catalog $catalog -Profile (New-G11Profile @{ PostInstall = 'On' })) }
if ($ExportPostInstall) {
    [IO.File]::WriteAllText($postInstallFile, (Get-G11PostInstallText), (New-Object System.Text.UTF8Encoding($true)))
    Write-G11Log "Wrote $postInstallFile - commit and push it so new installs pick it up" Ok
    exit 0
}

if ($SelfTest) {
    $keys = @($schema.Keys)
    $combos = @(@{})
    foreach ($k in $keys) {
        $next = @()
        foreach ($c in $combos) { foreach ($v in $schema[$k]) { $n = $c.Clone(); $n[$k] = $v; $next += , $n } }
        $combos = $next
    }
    $ok = 0; $rejected = 0; $bad = @()
    foreach ($c in $combos) {
        $p = New-G11Profile -Values $c
        if (Test-G11Profile -Profile $p) { $rejected++; continue }
        $plan = Resolve-G11Plan -Catalog $catalog -Profile $p
        $label = ($p.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ' '
        $v = @(Test-G11GamingSafety -Catalog $catalog -Plan $plan -Profile $p)
        # The generated first-boot scripts and answer file must parse, or setup silently runs nothing.
        try {
            $gen = New-G11SetupScripts -Plan $plan
            foreach ($name in 'Specialize', 'FirstLogon', 'PostInstall', 'PostInstallBootstrap') {
                if (-not $gen[$name]) { continue }
                $tok = $null; $perr = $null
                [void][System.Management.Automation.Language.Parser]::ParseInput($gen[$name], [ref]$tok, [ref]$perr)
                if ($perr) { $v += "$name.ps1 parse error: $($perr[0].Message) (line $($perr[0].Extent.StartLineNumber))" }
            }
            [void](New-G11Unattend -Edition 'Windows 11 Pro' -Profile $p)
        } catch { $v += "generation failed: $($_.Exception.Message)" }
        if ($v) { $bad += "${label}: $($v -join '; ')" } else { $ok++ }
    }
    # Spot checks that the toggles really change the plan.
    $on = Resolve-G11Plan -Catalog $catalog -Profile (New-G11Profile @{ Gaming = 'On' })
    $off = Resolve-G11Plan -Catalog $catalog -Profile (New-G11Profile @{ Gaming = 'Off' })
    $checks = @(
        @{ Name = 'Gaming=On keeps Microsoft.GamingApp';  Pass = -not ($on.Included.Appx | Where-Object { $_.Name -eq 'Microsoft.GamingApp' }) }
        @{ Name = 'Gaming=Off removes Microsoft.GamingApp'; Pass = [bool]($off.Included.Appx | Where-Object { $_.Name -eq 'Microsoft.GamingApp' }) }
        @{ Name = 'Gaming=On never disables XboxNetApiSvc'; Pass = -not ($on.Included.Services | Where-Object { $_.Name -eq 'XboxNetApiSvc' }) }
        @{ Name = 'Updates=Off rejected with Gaming=On';   Pass = [bool](Test-G11Profile -Profile (New-G11Profile @{ Gaming = 'On'; Updates = 'Off' })) }
        @{ Name = 'Defender=Removed rejected with Gaming=On'; Pass = [bool](Test-G11Profile -Profile (New-G11Profile @{ Gaming = 'On'; Defender = 'Removed' })) }
        @{ Name = 'WebView2=Keep never deletes WebView2'; Pass = -not ($on.Included.Paths | Where-Object { $_.Path -match 'WebView' }) }
        @{ Name = 'WebView2=Remove deletes WebView2 (also with Gaming=On)'; Pass = [bool]((Resolve-G11Plan -Catalog $catalog -Profile (New-G11Profile @{ Gaming = 'On'; WebView2 = 'Remove' })).Included.Paths | Where-Object { $_.Path -match 'EdgeWebView' }) }
        @{ Name = 'WebView2=Remove rejected with Edge=Keep'; Pass = [bool](Test-G11Profile -Profile (New-G11Profile @{ WebView2 = 'Remove'; Edge = 'Keep' })) }
        @{ Name = 'PostInstall=Off adds no post-install script'; Pass = -not (New-G11SetupScripts -Plan (Resolve-G11Plan -Catalog $catalog -Profile (New-G11Profile @{ PostInstall = 'Off' }))).PostInstall }
        @{ Name = 'Post-install configs come from the same commit as the script ($Ref)'; Pass = [bool](($catalog.PostInstall | Where-Object { $_.Id -eq 'pi.settings' }).Script -match '/\$Ref/postinstall') }
        @{ Name = 'postinstall\PostInstall.ps1 is up to date (else run -ExportPostInstall)'; Pass = (Test-Path -LiteralPath $postInstallFile) -and (([IO.File]::ReadAllText($postInstallFile) -replace "`r`n", "`n") -eq ((Get-G11PostInstallText) -replace "`r`n", "`n")) }
        @{ Name = 'Third-party post-install binaries carry a SHA-256'; Pass = -not ($catalog.PostInstall | Where-Object { $_.Script -match "Get-G11File -Url '[^']*(\.exe|\.zip)'" -and $_.Script -notmatch '-Sha256' }) }
        @{ Name = 'No profile deletes Windows Update services'; Pass = -not ($catalog.Registry | Where-Object { $_.ContainsKey('Delete') -and $_.Key -match 'Services\\(wuauserv|UsoSvc|WaaSMedicSvc)' }) }
    )
    foreach ($c in $checks) { if ($c.Pass) { Write-G11Log $c.Name Ok } else { Write-G11Log $c.Name Error; $bad += $c.Name } }
    Write-G11Log ("{0} combinations: {1} valid and safe, {2} rejected by design, {3} unsafe" -f $combos.Count, $ok, $rejected, $bad.Count) $(if ($bad) { 'Error' } else { 'Ok' })
    $bad | ForEach-Object { Write-G11Log $_ Error }
    if ($bad) { exit 1 } else { exit 0 }
}

# ----------------------------------------------------------------------------------------------------------
# Profile: parameters, or the interactive menu when nothing was chosen.
# ----------------------------------------------------------------------------------------------------------
$values = @{}
foreach ($k in $schema.Keys) { if ($PSBoundParameters.ContainsKey($k)) { $values[$k] = $PSBoundParameters[$k] } }

function Show-G11Menu {
    param([hashtable]$Values)
    $help = @{
        Gaming = 'On keeps Store/Xbox/Game Pass working'; Updates = 'SecurityOnly: monthly security fixes only'
        Defender = 'Removed only with Gaming=Off'; VBS = 'Off = more FPS, less kernel protection'
        Power = 'Desktop = performance plan, no hibernate'; Edge = 'Remove browser (WebView2 stays)'
        WebView2 = 'Remove = runtime + EdgeUpdate gone (needs Edge=Remove)'
        Location = 'Off disables location service'; DeviceEncryption = 'Prevent = no automatic BitLocker'
        Account = 'Local = local account at setup'
    }
    while ($true) {
        $p = New-G11Profile -Values $Values
        Clear-Host
        Write-Host "gamer11 builder`n" -ForegroundColor Cyan
        $i = 1; $keys = @($schema.Keys)
        foreach ($k in $keys) { Write-Host ('  {0}) {1,-17} {2,-13} {3}' -f $i, $k, $p[$k], $help[$k]); $i++ }
        $errs = Test-G11Profile -Profile $p
        foreach ($e in $errs) { Write-Host "`n  [!] $e" -ForegroundColor Yellow }
        Write-Host "`n  Number = cycle option, P = show plan, B = build, Q = quit"
        $c = Read-Host '  Choice'
        if ($c -match '^\d+$' -and [int]$c -ge 1 -and [int]$c -le $keys.Count) {
            $k = $keys[[int]$c - 1]; $opts = $schema[$k]; $idx = [array]::IndexOf($opts, $p[$k])
            $Values[$k] = $opts[($idx + 1) % $opts.Count]
        } elseif ($c -eq 'P') {
            Format-G11Plan -Plan (Resolve-G11Plan -Catalog $catalog -Profile $p) -Profile $p | Out-Host -Paging
            Read-Host '  Enter to return' | Out-Null
        } elseif ($c -eq 'B') { if (-not $errs) { return $Values } }
        elseif ($c -eq 'Q') { exit 0 }
    }
}

$interactive = (-not $values.Count) -and -not $NoMenu -and -not $PlanOnly
if ($interactive) { $values = Show-G11Menu -Values $values }
$cfg = New-G11Profile -Values $values
$profileErrors = Test-G11Profile -Profile $cfg
if ($profileErrors) { $profileErrors | ForEach-Object { Write-G11Log $_ Error }; exit 2 }

$plan = Resolve-G11Plan -Catalog $catalog -Profile $cfg
$violations = Test-G11GamingSafety -Catalog $catalog -Plan $plan -Profile $cfg
if ($violations) { $violations | ForEach-Object { Write-G11Log "Gaming safety: $_" Error }; exit 3 }

if ($PlanOnly) { Format-G11Plan -Plan $plan -Profile $cfg; exit 0 }

# ----------------------------------------------------------------------------------------------------------
# Build
# ----------------------------------------------------------------------------------------------------------
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-G11Log 'Run this from an elevated PowerShell (Run as administrator).' Error; exit 4
}
if ($interactive -and -not $Iso) { $Iso = (Read-Host 'Path to the Windows 11 ISO').Trim('"') }
if (-not $Iso -or -not (Test-Path -LiteralPath $Iso)) { Write-G11Log "ISO not found: '$Iso'" Error; exit 5 }
$Iso = (Resolve-Path -LiteralPath $Iso).Path
if (-not $WorkDir) { $WorkDir = Join-Path $root '_work' }
if (-not $OutputIso) { $OutputIso = Join-Path $root ('gamer11_{0}.iso' -f (Get-Date -Format 'yyyyMMdd_HHmm')) }
foreach ($u in $UpdatePackages) { if (-not (Test-Path -LiteralPath $u)) { Write-G11Log "Update package not found: $u" Error; exit 5 } }

$media = Join-Path $WorkDir 'media'
$mount = Join-Path $WorkDir 'mount'
$wim = Join-Path $WorkDir 'install.wim'
$logFile = Join-Path $root ('gamer11_{0}.log' -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
Start-Transcript -Path $logFile | Out-Null
$dism = Join-Path $env:SystemRoot 'System32\dism.exe'
$isoMounted = $false; $imageMounted = $false
$sw = [Diagnostics.Stopwatch]::StartNew()
$script:failed = $false; $script:oversize = $false
$stats = [ordered]@{}

function Invoke-Dism { param([string[]]$Arguments, [switch]$Quiet) Invoke-G11Native $dism (@('/English') + $Arguments) -Quiet:$Quiet | Out-Null }
function Get-DismLines {
    param([string[]]$Arguments)
    # Local 'Continue': in Windows PowerShell 5.1 a stderr line under 2>&1 would otherwise become a terminating error.
    $ErrorActionPreference = 'Continue'
    $o = & $dism (@('/English') + $Arguments) 2>&1 | ForEach-Object { "$_" }
    if ($LASTEXITCODE -ne 0) { throw "dism $($Arguments -join ' ') failed ($LASTEXITCODE)" }
    $o
}

try {
    Write-G11Log "gamer11 build - log: $logFile" Step
    Format-G11Plan -Plan $plan -Profile $cfg | Select-Object -First 12 | Write-Host
    Enable-G11Privileges

    # --- preflight ------------------------------------------------------------------------------------
    $drive = (Split-Path -Qualifier ([IO.Path]::GetFullPath($WorkDir)))
    $free = (Get-PSDrive -Name $drive.TrimEnd(':')).Free / 1GB
    if ($free -lt 30) { throw ("Need ~30 GB free on {0} for the work folder, only {1:N1} GB free. Use -WorkDir on another drive." -f $drive, $free) }
    $isoTool = Get-G11Oscdimg -Path $Oscdimg
    if ($isoTool) { Write-G11Log 'ISO will be written with signed oscdimg (BIOS + UEFI boot)' }
    else { Write-G11Log 'No signed oscdimg found: ISO will be written with built-in IMAPI2 (UEFI boot). Install the Windows ADK Deployment Tools or pass -Oscdimg for BIOS boot too.' Warn }
    # Hives left loaded by a crashed run keep files locked and make 'reg load' fail.
    foreach ($h in (Get-ChildItem 'Registry::HKEY_LOCAL_MACHINE' -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -like 'G11_*' })) {
        Write-G11Log "Unloading stale hive HKLM\$($h.PSChildName)" Warn
        $n = $h.PSChildName; $h = $null; [gc]::Collect(); [gc]::WaitForPendingFinalizers()
        & reg.exe unload "HKLM\$n" 2>&1 | Out-Null
    }
    $stale = Get-DismLines @('/Get-MountedImageInfo') | Select-String -SimpleMatch $mount
    if ($stale) { Write-G11Log 'Discarding a stale mount from a previous run' Warn; & $dism /English /Unmount-Image "/MountDir:$mount" /Discard | Out-Null }
    & $dism /English /Cleanup-Mountpoints | Out-Null
    if (Test-Path -LiteralPath $WorkDir) { Remove-Item -LiteralPath $WorkDir -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $media, $mount | Out-Null

    # --- media --------------------------------------------------------------------------------------
    Write-G11Log "Mounting ISO $Iso" Step
    $dl = (Mount-DiskImage -ImagePath $Iso -PassThru | Get-Volume).DriveLetter
    $isoMounted = $true
    $src = "$($dl):\sources\install.wim"
    if (-not (Test-Path -LiteralPath $src)) { $src = "$($dl):\sources\install.esd" }
    if (-not (Test-Path -LiteralPath $src) -or -not (Test-Path -LiteralPath "$($dl):\sources\boot.wim")) { throw 'This ISO has no sources\install.wim/esd + boot.wim; not a Windows installation ISO.' }
    Write-G11Log 'Copying installation media (without install.wim)' Step
    & robocopy.exe "$($dl):\" $media /E /XF install.wim install.esd /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "robocopy failed ($LASTEXITCODE)" }
    & attrib.exe -R "$media\*" /S /D | Out-Null

    # --- pick edition, export single index ------------------------------------------------------------
    $info = Get-DismLines @('/Get-WimInfo', "/WimFile:$src")
    $images = @(); $cur = $null
    foreach ($l in $info) {
        if ($l -match '^Index : (\d+)') { $cur = @{ Index = [int]$Matches[1] }; $images += , $cur }
        elseif ($l -match '^Name : (.+)$' -and $cur) { $cur.Name = $Matches[1].Trim() }
    }
    $sel = $images | Where-Object { $_.Name -eq $Edition } | Select-Object -First 1
    if (-not $sel) { throw "Edition '$Edition' not in ISO. Available: $(($images | ForEach-Object { $_.Name }) -join ', ')" }
    Write-G11Log "Exporting '$Edition' (index $($sel.Index))" Step
    Invoke-Dism @('/Export-Image', "/SourceImageFile:$src", "/SourceIndex:$($sel.Index)", "/DestinationImageFile:$wim", '/Compress:fast') -Quiet
    Dismount-DiskImage -ImagePath $Iso | Out-Null; $isoMounted = $false

    Write-G11Log 'Mounting image' Step
    Invoke-Dism @('/Mount-Image', "/ImageFile:$wim", '/Index:1', "/MountDir:$mount") -Quiet
    $imageMounted = $true

    # --- servicing (DISM) before any hive is loaded -------------------------------------------------
    for ($i = 0; $i -lt $UpdatePackages.Count; $i++) {
        $u = $UpdatePackages[$i]
        $hash = (Get-FileHash -LiteralPath $u -Algorithm SHA256).Hash
        Write-G11Log "Adding update $([IO.Path]::GetFileName($u)) (SHA-256 $hash)" Step
        Invoke-Dism @("/Image:$mount", '/Add-Package', "/PackagePath:$u") -Quiet
    }

    Write-G11Log 'Removing provisioned apps' Step
    $prov = @(); $cur = $null
    foreach ($l in (Get-DismLines @("/Image:$mount", '/Get-ProvisionedAppxPackages'))) {
        if ($l -match '^DisplayName : (.+)$') { $cur = @{ DisplayName = $Matches[1].Trim() }; $prov += , $cur }
        elseif ($l -match '^PackageName : (.+)$' -and $cur) { $cur.PackageName = $Matches[1].Trim() }
    }
    $stats.Appx = 0
    foreach ($e in $plan.Included.Appx) {
        foreach ($p in ($prov | Where-Object { $_.DisplayName -eq $e.Name })) {
            Write-G11Log "appx  $($p.DisplayName)"
            Invoke-Dism @("/Image:$mount", '/Remove-ProvisionedAppxPackage', "/PackageName:$($p.PackageName)") -Quiet
            $left = Join-Path $mount "Program Files\WindowsApps\$($p.PackageName)"
            if (Test-Path -LiteralPath $left) { [void](Remove-G11Path -Path $left) }
            $stats.Appx++
        }
    }
    $kept = $prov | Where-Object { $n = $_.DisplayName; -not ($plan.Included.Appx | Where-Object { $_.Name -eq $n }) } | ForEach-Object { $_.DisplayName }
    Write-G11Log ("Apps kept: {0}" -f (($kept | Sort-Object) -join ', '))

    if ($plan.Included.Capabilities) {
        Write-G11Log 'Removing capabilities' Step
        $caps = Get-DismLines @("/Image:$mount", '/Get-Capabilities', '/Format:Table') | Where-Object { $_ -match '\|\s*Installed\s*$' } | ForEach-Object { ($_ -split '\|')[0].Trim() }
        $stats.Capabilities = 0
        foreach ($e in $plan.Included.Capabilities) {
            foreach ($c in ($caps | Where-Object { $_ -like "$($e.Name)*" })) {
                Write-G11Log "cap   $c"
                try { Invoke-Dism @("/Image:$mount", '/Remove-Capability', "/CapabilityName:$c") -Quiet; $stats.Capabilities++ }
                catch { Write-G11Log "  could not remove capability $c, continuing: $($_.Exception.Message)" Warn }
            }
        }
    }
    if ($plan.Included.Packages) {
        Write-G11Log 'Removing packages' Step
        $pkgs = Get-DismLines @("/Image:$mount", '/Get-Packages', '/Format:Table') | Where-Object { $_ -match '\|\s*Installed' } | ForEach-Object { ($_ -split '\|')[0].Trim() }
        $stats.Packages = 0
        foreach ($e in $plan.Included.Packages) {
            foreach ($pk in ($pkgs | Where-Object { $_ -like "$($e.Name)*" })) {
                Write-G11Log "pkg   $pk"
                try { Invoke-Dism @("/Image:$mount", '/Remove-Package', "/PackageName:$pk") -Quiet; $stats.Packages++ }
                catch { Write-G11Log "  could not remove $pk (permanent package?): $($_.Exception.Message)" Warn }
            }
        }
    }

    # --- files --------------------------------------------------------------------------------------
    Write-G11Log 'Removing files' Step
    $stats.Paths = 0
    foreach ($e in $plan.Included.Paths) {
        $n = Remove-G11Path -Path (Join-Path $mount $e.Path)
        if ($n) { Write-G11Log "del   $($e.Path)"; $stats.Paths += $n }
    }

    # --- offline registry -----------------------------------------------------------------------------
    Write-G11Log 'Applying offline registry settings' Step
    Mount-G11Hives -MountDir $mount
    try {
        $displayVersion = Get-G11RegValue -Hive 'SOFTWARE' -Key 'Microsoft\Windows NT\CurrentVersion' -Name 'DisplayVersion'
        $build = Get-G11RegValue -Hive 'SOFTWARE' -Key 'Microsoft\Windows NT\CurrentVersion' -Name 'CurrentBuild'
        Write-G11Log "Image release: $displayVersion (build $build)"
        $stats.Release = "$displayVersion ($build)"

        # Always: setup hardware-requirement bypass on the installed system, so in-place upgrades work too.
        foreach ($n in 'BypassTPMCheck', 'BypassSecureBootCheck', 'BypassRAMCheck', 'BypassStorageCheck', 'BypassCPUCheck') {
            Set-G11RegValue -Hive 'SYSTEM' -Key 'Setup\LabConfig' -Name $n -Type DWord -Data 1
        }
        Set-G11RegValue -Hive 'SYSTEM' -Key 'Setup\MoSetup' -Name 'AllowUpgradesWithUnsupportedTPMOrCPU' -Type DWord -Data 1
        foreach ($h in 'DEFAULT', 'NTUSER') { foreach ($n in 'SV1', 'SV2') { Set-G11RegValue -Hive $h -Key 'Control Panel\UnsupportedHardwareNotificationCache' -Name $n -Type DWord -Data 0 } }
        if ($cfg.Account -eq 'Local') { Set-G11RegValue -Hive 'SOFTWARE' -Key 'Microsoft\Windows\CurrentVersion\OOBE' -Name 'BypassNRO' -Type DWord -Data 1 }
        if ($cfg.Edge -eq 'Remove') {
            foreach ($k in 'Microsoft Edge', 'Microsoft Edge Update') { [void](Remove-G11RegKey -Hive 'SOFTWARE' -Key "WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\$k") }
        }
        if ($cfg.WebView2 -eq 'Remove') {
            [void](Remove-G11RegKey -Hive 'SOFTWARE' -Key 'WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Microsoft EdgeWebView')
        }

        $stats.Registry = 0
        foreach ($e in $plan.Included.Registry) {
            try {
                if ($e.ContainsKey('Delete') -and $e.Delete) { [void](Remove-G11RegKey -Hive $e.Hive -Key $e.Key) }
                elseif ($e.ContainsKey('DeleteValue') -and $e.DeleteValue) {
                    $k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey((Get-G11RegPath -Hive $e.Hive -Key $e.Key), $true)
                    if ($k) { try { $k.DeleteValue($e.Name, $false) } finally { $k.Close() } }
                } else {
                    $data = $e.Data
                    if ($data -is [string] -and $data -eq '{DisplayVersion}') {
                        if (-not $displayVersion) { Write-G11Log "  $($e.Id): image has no DisplayVersion, release pin skipped" Warn; continue }
                        $data = $displayVersion
                    }
                    Set-G11RegValue -Hive $e.Hive -Key $e.Key -Name $e.Name -Type $e.Type -Data $data
                }
                $stats.Registry++
            } catch { throw "Registry entry $($e.Id) failed: $($_.Exception.Message)" }
        }

        $stats.Services = 0
        foreach ($e in $plan.Included.Services) {
            if (-not (Test-G11RegKey -Hive 'SYSTEM' -Key "CurrentControlSet\Services\$($e.Name)")) { Write-G11Log "  service $($e.Name) not in this image, skipped" Warn; continue }
            Set-G11RegValue -Hive 'SYSTEM' -Key "CurrentControlSet\Services\$($e.Name)" -Name 'Start' -Type DWord -Data $e.Start
            Write-G11Log "svc   $($e.Name) Start=$($e.Start)"
            $stats.Services++
        }
    } finally { Dismount-G11Hives }

    # --- first-boot scripts ---------------------------------------------------------------------------
    Write-G11Log 'Writing setup scripts' Step
    $scriptsDir = Join-Path $mount 'Windows\Setup\Scripts'
    New-Item -ItemType Directory -Force -Path $scriptsDir | Out-Null
    $gen = New-G11SetupScripts -Plan $plan
    $utf8Bom = New-Object System.Text.UTF8Encoding($true)
    [IO.File]::WriteAllText((Join-Path $scriptsDir 'Specialize.ps1'), $gen.Specialize, $utf8Bom)
    [IO.File]::WriteAllText((Join-Path $scriptsDir 'FirstLogon.ps1'), $gen.FirstLogon, $utf8Bom)
    if ($gen.PostInstall) {
        [IO.File]::WriteAllText((Join-Path $scriptsDir 'PostInstall.ps1'), $gen.PostInstall, $utf8Bom)   # offline fallback
        [IO.File]::WriteAllText((Join-Path $scriptsDir 'PostInstall-Bootstrap.ps1'), $gen.PostInstallBootstrap, $utf8Bom)
    }
    $record = [ordered]@{ Builder = 'gamer11'; Built = (Get-Date).ToString('s'); SourceIso = [IO.Path]::GetFileName($Iso); Edition = $Edition; Release = $stats.Release; Profile = $cfg; Applied = @($plan.Included.Values | ForEach-Object { $_ } | ForEach-Object { $_.Id }) }
    [IO.File]::WriteAllText((Join-Path $scriptsDir 'gamer11-build.json'), ($record | ConvertTo-Json -Depth 4), $utf8Bom)

    # --- component cleanup + commit -------------------------------------------------------------------
    Write-G11Log 'Component store cleanup (/ResetBase) - this takes a while' Step
    try { Invoke-Dism @("/Image:$mount", '/Cleanup-Image', '/StartComponentCleanup', '/ResetBase') -Quiet; $stats.ResetBase = 'ok' }
    catch { Write-G11Log "Component cleanup failed, continuing (image is only larger): $($_.Exception.Message)" Warn; $stats.ResetBase = 'failed (non-fatal)' }
    Write-G11Log 'Committing image' Step
    Invoke-Dism @('/Unmount-Image', "/MountDir:$mount", '/Commit') -Quiet
    $imageMounted = $false

    # --- final export -------------------------------------------------------------------------------
    $sources = Join-Path $media 'sources'
    if ($SplitWim) {
        Write-G11Log 'Exporting install.wim (max compression)' Step
        $final = Join-Path $sources 'install.wim'
        Invoke-Dism @('/Export-Image', "/SourceImageFile:$wim", '/SourceIndex:1', "/DestinationImageFile:$final", '/Compress:max') -Quiet
        if ((Get-Item -LiteralPath $final).Length -gt 3.9GB) {
            Write-G11Log 'Splitting into install.swm parts for FAT32' Step
            Invoke-Dism @('/Split-Image', "/ImageFile:$final", "/SWMFile:$(Join-Path $sources 'install.swm')", '/FileSize:3800') -Quiet
            Remove-Item -LiteralPath $final -Force
        }
    } else {
        Write-G11Log 'Exporting install.esd (recovery compression, slow)' Step
        Invoke-Dism @('/Export-Image', "/SourceImageFile:$wim", '/SourceIndex:1', "/DestinationImageFile:$(Join-Path $sources 'install.esd')", '/Compress:recovery') -Quiet
    }
    Remove-Item -LiteralPath $wim -Force

    # --- boot.wim: requirement bypass inside Setup (index 2) ------------------------------------------
    Write-G11Log 'Patching boot.wim (Setup requirement bypass)' Step
    $boot = Join-Path $sources 'boot.wim'
    Invoke-Dism @('/Mount-Image', "/ImageFile:$boot", '/Index:2', "/MountDir:$mount") -Quiet
    $imageMounted = $true
    Mount-G11Hives -MountDir $mount -Hives @('SYSTEM')
    try {
        foreach ($n in 'BypassTPMCheck', 'BypassSecureBootCheck', 'BypassRAMCheck', 'BypassStorageCheck', 'BypassCPUCheck') {
            Set-G11RegValue -Hive 'SYSTEM' -Key 'Setup\LabConfig' -Name $n -Type DWord -Data 1
        }
    } finally { Dismount-G11Hives }
    Invoke-Dism @('/Unmount-Image', "/MountDir:$mount", '/Commit') -Quiet
    $imageMounted = $false

    # --- answer file --------------------------------------------------------------------------------
    [IO.File]::WriteAllText((Join-Path $media 'autounattend.xml'), (New-G11Unattend -Edition $Edition -Profile $cfg), (New-Object System.Text.UTF8Encoding($false)))

    # --- ISO, then the size gate (the ISO is always produced so an over-size result can still be inspected) ---
    $files = Get-ChildItem -LiteralPath $media -Recurse -File
    $total = ($files | Measure-Object Length -Sum).Sum
    $big = @($files | Where-Object { $_.Length -gt 4GB - 1 })
    $stats.MediaGiB = [math]::Round($total / 1GB, 2)
    foreach ($b in $big) { Write-G11Log ("{0} is {1:N2} GiB (> 4 GiB): Rufus handles this (NTFS + UEFI:NTFS); for tools that format FAT32 rebuild with -SplitWim" -f $b.Name, ($b.Length / 1GB)) Warn }
    Write-G11Log "Creating ISO $OutputIso" Step
    if ($isoTool) { New-G11Iso -MediaDir $media -IsoPath $OutputIso -Oscdimg $isoTool; $stats.Boot = 'BIOS + UEFI (oscdimg)' }
    else { New-G11IsoImapi -MediaDir $media -IsoPath $OutputIso -Label 'GAMER11'; $stats.Boot = 'UEFI (IMAPI2)' }
    $isoSize = (Get-Item -LiteralPath $OutputIso).Length
    $stats.IsoGiB = [math]::Round($isoSize / 1GB, 2)
    $sw.Stop()
    $stats.Minutes = [math]::Round($sw.Elapsed.TotalMinutes)
    $stats.GetEnumerator() | ForEach-Object { Write-G11Log ("{0,-13} {1}" -f $_.Key, $_.Value) }
    if ($isoSize -gt $MaxMediaGB * 1GB) {
        Write-G11Log ("ISO is {0:N2} GiB - over the {1} GiB limit for an 8 GB stick. It was kept for inspection: {2}" -f ($isoSize / 1GB), $MaxMediaGB, $OutputIso) Error
        $script:oversize = $true
    } else {
        Write-G11Log ("Done: {0} ({1} GiB, fits an 8 GB stick)" -f $OutputIso, $stats.IsoGiB) Ok
    }
    if (-not $KeepWork) { Remove-Item -LiteralPath $WorkDir -Recurse -Force -ErrorAction SilentlyContinue }
}
catch {
    Write-G11Log "Build failed: $($_.Exception.Message)" Error
    Write-G11Log "At: $($_.InvocationInfo.PositionMessage)" Error
    $script:failed = $true
}
finally {
    if ($imageMounted) {
        Write-G11Log 'Cleaning up: unloading hives and discarding the mounted image' Warn
        try { Dismount-G11Hives } catch { Write-G11Log $_.Exception.Message Warn }
        & $dism /English /Unmount-Image "/MountDir:$mount" /Discard | Out-Null
    }
    if ($isoMounted) { Dismount-DiskImage -ImagePath $Iso -ErrorAction SilentlyContinue | Out-Null }
    Stop-Transcript | Out-Null
}
if ($script:failed) { exit 1 }
if ($script:oversize) { exit 6 }
