# Show the DDR4 timings the memory controller is actually running (AMD Zen 2 / Zen 3, AM4). Read only.
# Reads the UMC registers through ZenStates-Core (the engine behind SMUDebugTool / ZenTimings).
# Use it to check that timings typed in the BIOS really applied.
#   .\ram-timings.ps1
#   .\ram-timings.ps1 -ZenStatesDll C:\Tools\SMUDebugTool\ZenStates-Core.dll
# If an anti-cheat driver blocks hardware access, stop it first (e.g. sc.exe stop FACEIT), never disable it.
param([string]$ZenStatesDll = $(if ($env:ZENSTATES_DLL) { $env:ZENSTATES_DLL } else { Join-Path (Split-Path $PSScriptRoot) 'SMUDebugTool\ZenStates-Core.dll' }))
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $ZenStatesDll)) { throw "ZenStates-Core.dll not found: put SMUDebugTool in oc\SMUDebugTool\ or pass -ZenStatesDll / set ZENSTATES_DLL" }
Add-Type -Path $ZenStatesDll
$opt = New-Object ZenStates.Core.CoreOptions
foreach ($m in 'Timings', 'Aod', 'Wmi', 'Sensors') { $ms = $opt.$m; if ($ms -and ($ms | Get-Member -Name Enabled)) { $ms.Enabled = $false } }
$cpu = New-Object ZenStates.Core.Cpu -ArgumentList $opt

function Bits([uint32]$v, [int]$lo, [int]$hi) { ($v -shr $lo) -band ([uint32]([math]::Pow(2, $hi - $lo + 1) - 1)) }
# register offset, low bit, high bit
$map = [ordered]@{
    tCL = 0x204, 0, 5;    tRAS = 0x204, 8, 14;  tRCDRD = 0x204, 16, 21; tRCDWR = 0x204, 24, 29
    tRC = 0x208, 0, 7;    tRP = 0x208, 16, 21
    tRRDS = 0x20C, 0, 4;  tRRDL = 0x20C, 8, 12; tRTP = 0x20C, 24, 28
    tFAW = 0x210, 0, 7
    tCWL = 0x214, 0, 5;   tWTRS = 0x214, 8, 12; tWTRL = 0x214, 16, 22
    tWR = 0x218, 0, 7
    tRFC = 0x260, 0, 10
}
try {
    $rows = foreach ($ch in @(@{ Name = 'A'; Base = 0x50000 }, @{ Name = 'B'; Base = 0x150000 })) {
        $o = [ordered]@{ Channel = $ch.Name }
        $raw = @{}
        foreach ($k in $map.Keys) {
            $off = $map[$k][0]
            if (-not $raw.ContainsKey($off)) { $raw[$off] = [uint32]$cpu.ReadDword([uint32]($ch.Base + $off)) }
            $o[$k] = Bits $raw[$off] $map[$k][1] $map[$k][2]
        }
        if (($raw.Values | Measure-Object -Sum).Sum -eq 0) { continue }   # channel not populated
        [pscustomobject]$o
    }
    # one row per timing, one column per channel (fits any console width)
    $rows = @($rows)
    foreach ($k in $map.Keys) {
        $line = '{0,-8}' -f $k
        foreach ($r in $rows) { $line += '{0,6}' -f $r.$k }
        $line
    }
    'channels: ' + (($rows | ForEach-Object Channel) -join ', ')
} finally { $cpu.Dispose() }
