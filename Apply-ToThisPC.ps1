<#
.SYNOPSIS
    Apply one gamer11 catalog file to the Windows that is running now, the way the ISO build applies it to an
    image. For changes added to the catalog after this PC was installed.

.DESCRIPTION
    The profile comes from C:\Windows\Setup\Scripts\gamer11-build.json (what this PC was built with). Entries are
    picked with the same When rules as the build, and the Gaming=On safety check runs first.
    Paths (deleted; programs running from them are stopped first), Registry (NTUSER = the current user), Services
    (start type; disabled services are also stopped), Tasks (disabled), Specialize / FirstLogon scripts and
    PostInstall steps are applied, in that order. Every step can safely run again.
    PostInstall steps get the helpers of postinstall\PostInstall.ps1 (Get-G11File, New-G11Shortcut, ...); steps
    that download configs also need pi.settings in the same run.

.EXAMPLE
    .\Apply-ToThisPC.ps1                                   # catalog\45-vain-picks.psd1
.EXAMPLE
    .\Apply-ToThisPC.ps1 -WhatIf                           # list what would change, change nothing
.EXAMPLE
    .\Apply-ToThisPC.ps1 -Override @{ WebView2 = 'Remove' } -Only wv2.*      # only the WebView2 removal
.EXAMPLE
    .\Apply-ToThisPC.ps1 -CatalogFile catalog\60-postinstall.psd1 -Only pi.vainstart
#>
[CmdletBinding()]
param(
    [string]$CatalogFile,
    [hashtable]$Override = @{},
    [string[]]$Only,          # entry Ids to apply (wildcards allowed); default: every entry of the file
    [switch]$WhatIf
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
if (-not $CatalogFile) { $CatalogFile = Join-Path $PSScriptRoot 'catalog\45-vain-picks.psd1' }
Import-Module (Join-Path $PSScriptRoot 'lib\Catalog.psm1') -Force -DisableNameChecking

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $WhatIf -and -not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run this from an elevated PowerShell (Run as administrator).'
}

# Profile this PC was built with, plus any overrides.
$values = @{}
$buildJson = 'C:\Windows\Setup\Scripts\gamer11-build.json'
if (Test-Path -LiteralPath $buildJson) {
    $b = Get-Content -LiteralPath $buildJson -Raw | ConvertFrom-Json
    foreach ($p in $b.Profile.PSObject.Properties) { $values[$p.Name] = $p.Value }
} else { Write-Warning "$buildJson not found: using the default profile" }
foreach ($k in $Override.Keys) { $values[$k] = $Override[$k] }
$g11Profile = New-G11Profile -Values $values

# The full catalog supplies the protected list; only the chosen file is applied.
$full = Import-G11Catalog -Path (Join-Path $PSScriptRoot 'catalog')
$data = Import-PowerShellDataFile -Path $CatalogFile
$one = @{ GamingProtected = $full.GamingProtected }
function Test-Picked([hashtable]$Entry) {
    if (-not $Only) { return $true }
    foreach ($o in $Only) { if ($Entry.Id -like $o) { return $true } }
    $false
}
foreach ($section in $data.Keys) { $one[$section] = @($data[$section] | Where-Object { Test-Picked $_ }) }
$plan = Resolve-G11Plan -Catalog $one -Profile $g11Profile
$count = 0; foreach ($k in $plan.Included.Keys) { $count += @($plan.Included[$k]).Count }
if ($count -eq 0) { Write-Warning "Nothing to apply: no entry of $CatalogFile matches this profile$(if ($Only) { " and -Only $($Only -join ',')" })"; return }
$violations = @(Test-G11GamingSafety -Catalog $one -Plan $plan -Profile $g11Profile)
if ($violations) { $violations | ForEach-Object { Write-Host "Gaming safety: $_" -ForegroundColor Red }; exit 3 }

"Profile: " + (($g11Profile.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ' ')
"Applying $CatalogFile"
$failed = @()
function Invoke-Entry([string]$Id, [string]$What, [scriptblock]$Body) {
    if ($WhatIf) { "  [$Id] $What"; return }
    try { $out = & $Body; "  [$Id] $What$(if ($out) { " - $($out -join '; ')" })" }
    catch { $script:failed += $Id; Write-Host "  [$Id] FAILED: $($_.Exception.Message)" -ForegroundColor Red }
}

foreach ($e in $plan.Included.Paths) {
    $target = Join-Path "$env:SystemDrive\" $e.Path
    Invoke-Entry $e.Id "delete $target" {
        if (-not (Test-Path -LiteralPath $target)) { return 'not present, skipped' }
        # Programs running from the folder keep its files locked.
        $procs = @(Get-Process | Where-Object { $_.Path -and $_.Path.StartsWith("$target\", [StringComparison]::OrdinalIgnoreCase) })
        $procs | Stop-Process -Force -ErrorAction SilentlyContinue
        if ($procs) { Start-Sleep -Seconds 1 }
        & takeown.exe /F $target /R /A /D Y 2>&1 | Out-Null
        & icacls.exe $target /grant '*S-1-5-32-544:F' /T /C /Q 2>&1 | Out-Null
        Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction Stop
        if ($procs) { "stopped $(($procs | Select-Object -ExpandProperty ProcessName -Unique) -join ', ') first" }
    }
}

$hiveRoot = @{ SOFTWARE = 'HKLM:\SOFTWARE'; SYSTEM = 'HKLM:\SYSTEM'; NTUSER = 'HKCU:'; DEFAULT = 'Registry::HKEY_USERS\.DEFAULT' }
foreach ($e in $plan.Included.Registry) {
    $path = Join-Path $hiveRoot[$e.Hive] $e.Key
    if ($e.ContainsKey('Delete') -and $e.Delete) {
        Invoke-Entry $e.Id "delete key $path" { if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Recurse -Force } }
    } elseif ($e.ContainsKey('DeleteValue') -and $e.DeleteValue) {
        Invoke-Entry $e.Id "delete $path\$($e.Name)" { Remove-ItemProperty -LiteralPath $path -Name $e.Name -ErrorAction SilentlyContinue }
    } else {
        Invoke-Entry $e.Id "$path\$($e.Name) = $($e.Data)" {
            # ETW autologgers that this Windows doesn't have are skipped rather than created.
            if ($e.Key -match '\\WMI\\Autologger\\' -and -not (Test-Path -LiteralPath $path)) { return 'not present, skipped' }
            if (-not (Test-Path -LiteralPath $path)) { New-Item -Path $path -Force | Out-Null }
            $value = switch ($e.Type) {
                'DWord'  { [int][int64]$e.Data }
                'QWord'  { [int64]$e.Data }
                'Binary' { [byte[]]@($e.Data) }
                default  { [string]$e.Data }
            }
            try { Set-ItemProperty -LiteralPath $path -Name $e.Name -Value $value -Type $e.Type -ErrorAction Stop }
            catch [System.Security.SecurityException] {
                # Keys only SYSTEM / TrustedInstaller may write (some autologgers). The ISO build sets them offline;
                # here they are reported, not forced.
                return 'protected key (only SYSTEM can change it), skipped'
            }
        }
    }
}

foreach ($e in $plan.Included.Services) {
    Invoke-Entry $e.Id "service $($e.Name) Start=$($e.Start)" {
        $key = "HKLM:\SYSTEM\CurrentControlSet\Services\$($e.Name)"
        if (-not (Test-Path -LiteralPath $key)) { return 'not present, skipped' }
        try { Set-ItemProperty -LiteralPath $key -Name Start -Value ([int]$e.Start) -Type DWord -ErrorAction Stop }
        catch [System.Security.SecurityException] {
            # Protected service key: go through the service manager instead (only for real services, not drivers).
            $mode = @{ 2 = 'auto'; 3 = 'demand'; 4 = 'disabled' }[[int]$e.Start]
            if (-not $mode) { throw }
            $out = & sc.exe config $e.Name start= $mode 2>&1
            if ($LASTEXITCODE -ne 0) { throw "sc config failed: $($out -join ' ')" }
        }
        if ([int]$e.Start -eq 4) { Stop-Service -Name $e.Name -Force -ErrorAction SilentlyContinue }
    }
}

foreach ($e in $plan.Included.Tasks) {
    Invoke-Entry $e.Id "disable task $($e.Path)$($e.Name)" {
        if (-not (Get-ScheduledTask -TaskPath $e.Path -TaskName $e.Name -ErrorAction SilentlyContinue)) { return 'not present, skipped' }
        Disable-ScheduledTask -TaskPath $e.Path -TaskName $e.Name | Out-Null
    }
}

foreach ($e in @($plan.Included.Specialize) + @($plan.Included.FirstLogon)) {
    Invoke-Entry $e.Id $(if ($e.ContainsKey('Note')) { $e.Note } else { 'script' }) { & ([scriptblock]::Create($e.Script)) }
}

if (@($plan.Included.PostInstall).Count) {
    # The helper functions of the post-install script, without running its steps.
    $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'postinstall\PostInstall.ps1'), [ref]$null, [ref]$null)
    foreach ($f in $ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] }) {
        . ([scriptblock]::Create($f.Extent.Text))
    }
    $Ref = 'main'
}
foreach ($e in $plan.Included.PostInstall) {
    Invoke-Entry $e.Id $(if ($e.ContainsKey('Note')) { $e.Note } else { 'post-install step' }) { & ([scriptblock]::Create($e.Script)) }
}

if ($WhatIf) { return }
if ($failed) { Write-Host "Failed: $($failed -join ', ')" -ForegroundColor Red; exit 1 }
'Done. Some settings (HAGS, autologgers, device power, mouse) take effect after a sign-out or reboot.'
