# Read or set the live Curve Optimizer (PSM margin) through ZenStates-Core, the engine behind SMUDebugTool.
# Live values last until reboot; the BIOS value comes back after a restart.
#   powershell -File cpu-co.ps1            -> print per-core CO
#   powershell -File cpu-co.ps1 -Set -15   -> set all cores to -15, then print
#   powershell -File cpu-co.ps1 -PerCore "-20,-20,-15,-20,-20,-20,-20,-20"
param([Nullable[int]]$Set, [string]$PerCore,
      [string]$ZenStatesDll = $(if ($env:ZENSTATES_DLL) { $env:ZENSTATES_DLL } else { Join-Path $PSScriptRoot 'SMUDebugTool\ZenStates-Core.dll' }))
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $ZenStatesDll)) { throw "ZenStates-Core.dll not found: put SMUDebugTool in oc\SMUDebugTool\ or pass -ZenStatesDll / set ZENSTATES_DLL" }
Add-Type -Path $ZenStatesDll
$opt = New-Object ZenStates.Core.CoreOptions
foreach ($m in 'Timings', 'Aod', 'Wmi', 'Sensors') {   # only the SMU mailbox is needed
    $ms = $opt.$m; if ($ms -and ($ms | Get-Member -Name Enabled)) { $ms.Enabled = $false }
}
$cpu = New-Object ZenStates.Core.Cpu -ArgumentList $opt
try {
    $n = [Environment]::ProcessorCount
    if ($Set -ne $null) {
        if ($Set -lt -30 -or $Set -gt 0) { throw "refusing CO $Set (allowed -30..0)" }
        if (-not $cpu.SetPsmMarginAllCores($Set)) { throw 'SetPsmMarginAllCores failed' }
    }
    if ($PerCore) {
        $vals = $PerCore.Split(',') | ForEach-Object { [int]$_ }
        if ($vals.Count -ne $n) { throw "need $n values" }
        for ($i = 0; $i -lt $n; $i++) {
            if ($vals[$i] -lt -30 -or $vals[$i] -gt 0) { throw "refusing CO $($vals[$i])" }
            $mask = $cpu.MakeCoreMaskForLogicalCore($i)
            if (-not $cpu.SetPsmMarginSingleCore([uint32]$mask, $vals[$i])) { throw "set core $i failed" }
        }
    }
    $out = for ($i = 0; $i -lt $n; $i++) {
        $mask = $cpu.MakeCoreMaskForLogicalCore($i)
        $v = $cpu.GetPsmMarginSingleCore([uint32]$mask)
        if ($v -eq $null) { 'n/a' } else { [BitConverter]::ToInt32([BitConverter]::GetBytes([uint32]$v), 0) }
    }
    "CO per core: " + ($out -join ', ')
} finally { $cpu.Dispose() }
