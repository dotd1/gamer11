<#
.SYNOPSIS
    Switch the Windows services between three presets: Xbox, Steam or Default (stock Windows 11).
.DESCRIPTION
    Start types come from ServicePresets.psd1. It lists what will change and asks first. Only start types are
    changed; nothing is stopped or started, so restart the PC afterwards.
    Before the first change the current start types are saved to %ProgramData%\gamer11\services-before.json;
    -Preset Undo puts those back.
.EXAMPLE
    .\Set-ServicePreset.ps1 -Preset Steam -WhatIf      # only show what would change (no admin needed)
.EXAMPLE
    .\Set-ServicePreset.ps1 -Preset Xbox
#>
param(
    [Parameter(Mandatory = $true)][ValidateSet('Xbox', 'Steam', 'Default', 'Undo')][string]$Preset,
    [switch]$WhatIf,
    [switch]$Yes,             # don't ask
    [switch]$Elevated,        # set by the script when it restarts itself as administrator
    [string]$ServicesRoot,    # tests only: a registry key to use in place of the real services
    [string]$BackupFile = (Join-Path $env:ProgramData 'gamer11\services-before.json')
)
$ErrorActionPreference = 'Stop'
$real = -not $ServicesRoot
if ($real) { $ServicesRoot = 'HKLM:\SYSTEM\CurrentControlSet\Services' }

$isAdmin = (New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if ($real -and -not $WhatIf -and -not $isAdmin) {
    # With UAC switched off, RunAs gives the same rights again: stop here, or it would restart itself forever.
    if ($Elevated) { Write-Host 'This needs administrator rights, and Windows did not give them. Nothing was changed.' -ForegroundColor Red; if (-not $Yes) { Read-Host 'Press Enter to close' }; exit 1 }
    $a = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Preset $Preset -Elevated -BackupFile `"$BackupFile`""
    if ($Yes) { $a += ' -Yes' }
    Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -ArgumentList $a -Verb RunAs
    return
}

$data = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'ServicePresets.psd1')

function Get-StartType([string]$Name) {
    $key = Join-Path $ServicesRoot $Name
    if (-not (Test-Path -LiteralPath $key)) { return $null }
    $k = Get-Item -LiteralPath $key
    switch ($k.GetValue('Start')) {
        2 { if ($k.GetValue('DelayedAutostart') -eq 1) { 'AutoDelayed' } else { 'Auto' } }
        3 { 'Manual' }
        4 { 'Disabled' }
        default { "Other($_)" }
    }
}

function Set-StartType([string]$Name, [string]$Type) {
    if ($real) {
        $mode = @{ Auto = 'auto'; AutoDelayed = 'delayed-auto'; Manual = 'demand'; Disabled = 'disabled' }[$Type]
        $null = & sc.exe config $Name start= $mode 2>&1
        if ((Get-StartType $Name) -eq $Type) { return }
    }
    # Per-user service templates can't be set through sc.exe.
    $key = Join-Path $ServicesRoot $Name
    Set-ItemProperty -LiteralPath $key -Name Start -Type DWord -Value (@{ Auto = 2; AutoDelayed = 2; Manual = 3; Disabled = 4 }[$Type])
    if ($Type -in 'Auto', 'AutoDelayed') {
        Set-ItemProperty -LiteralPath $key -Name DelayedAutostart -Type DWord -Value ([int]($Type -eq 'AutoDelayed'))
    }
    if ((Get-StartType $Name) -ne $Type) { throw 'Windows did not keep the change' }
}

if ($Preset -eq 'Undo') {
    if (-not (Test-Path -LiteralPath $BackupFile)) { Write-Host 'Nothing to undo: no preset has been applied yet.'; if (-not $Yes -and -not $WhatIf) { Read-Host 'Press Enter to close' }; return }
    $saved = Get-Content -LiteralPath $BackupFile -Raw | ConvertFrom-Json
}

$changes = @(foreach ($s in $data.Services) {
    $now = Get-StartType $s.Name
    if (-not $now) { continue }
    $want = if ($Preset -eq 'Undo') { $saved.($s.Name) } else { $s[$Preset] }
    if ($want -notin 'Auto', 'AutoDelayed', 'Manual', 'Disabled' -or $want -eq $now) { continue }
    [pscustomobject]@{ Service = $s.Name; Now = $now; New = $want; 'What it is for' = $s.Why }
})

Write-Host "Preset: $Preset"
foreach ($n in $data.Needed) { if ((Get-StartType $n) -eq 'Disabled') { Write-Host "Warning: $n is disabled, and Steam games need it. The presets don't change it." -ForegroundColor Yellow } }
if (-not $changes) { Write-Host 'Nothing to change: this preset is already set.'; if (-not $Yes -and -not $WhatIf) { Read-Host 'Press Enter to close' }; return }
$changes | Format-Table -AutoSize | Out-String -Width 160 | Write-Host
if ($WhatIf) { Write-Host "$($changes.Count) services would change. Nothing was changed."; return }
if (-not $Yes -and (Read-Host "Change these $($changes.Count) services? (y/n)") -notmatch '^y') { Write-Host 'Nothing was changed.'; return }

if (-not (Test-Path -LiteralPath $BackupFile)) {
    $before = [ordered]@{}
    foreach ($s in $data.Services) { $t = Get-StartType $s.Name; if ($t) { $before[$s.Name] = $t } }
    New-Item -ItemType Directory -Force -Path (Split-Path $BackupFile) | Out-Null
    $before | ConvertTo-Json | Out-File -LiteralPath $BackupFile -Encoding ascii
    Write-Host "Saved the current start types to $BackupFile"
}

$failed = @()
foreach ($c in $changes) {
    try { Set-StartType $c.Service $c.New }
    catch { $failed += $c.Service; Write-Host "  $($c.Service): $($_.Exception.Message)" -ForegroundColor Red }
}
Write-Host "$($changes.Count - $failed.Count) of $($changes.Count) services changed. Restart the PC to finish."
if ($failed) { Write-Host "Not changed: $($failed -join ', ')" -ForegroundColor Red }
if (-not $Yes) { Read-Host 'Press Enter to close' }
if ($failed) { exit 1 }
