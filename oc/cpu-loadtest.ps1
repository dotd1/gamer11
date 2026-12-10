# All-core load test: runs the y-cruncher 1b benchmark and samples CPU clocks, power, voltage, temperature and
# limits from a HWiNFO JSON sensor API every 2 s. Use it to compare Curve Optimizer / PBO settings under the same load.
#   .\cpu-loadtest.ps1 -YcDir 'C:\Tools\y-cruncher' -OutCsv co-15.csv
# Needs a local HTTP endpoint that serves HWiNFO sensors as JSON (default http://127.0.0.1:8080/api/sensors/read,
# with HWiNFO's "CPU [#0]: <name>" and "CPU [#0]: <name>: Enhanced" sensor groups).
# Without one, use ycruncher_hwinfo.py, which reads HWiNFO shared memory directly.
param(
    [Parameter(Mandatory)][string]$YcDir,
    [Parameter(Mandatory)][string]$OutCsv,
    [string]$Api = 'http://127.0.0.1:8080/api/sensors/read',
    [double]$LoadWatts = 60   # samples above this package power count as "under load"
)
function Num($v) { [double]($v -replace ',', '') }
$first = Invoke-RestMethod $Api
$cpu = ($first.PSObject.Properties.Name | Where-Object { $_ -match '^CPU \[#0\]: ' -and $_ -notmatch ': Enhanced$' } | Select-Object -First 1)
$enh = "$cpu`: Enhanced"
if (-not $cpu -or -not $first.$enh) { throw "No 'CPU [#0]: ...' and '...: Enhanced' sensor groups in $Api" }
$coreCount = @($first.$cpu.'Core Effective Clocks'.PSObject.Properties).Count
function Read-Sample {
    $j = Invoke-RestMethod $Api
    $c = $j.$cpu; $e = $j.$enh
    $eff = foreach ($i in 0..($coreCount - 1)) { Num $c.'Core Effective Clocks'."Core $i Effective Clock".PSObject.Properties.Value.Value }
    [pscustomobject]@{
        Time       = Get-Date -Format HH:mm:ss
        AvgEffMHz  = [math]::Round(($eff | Measure-Object -Average).Average, 0)
        MinEffMHz  = [math]::Round(($eff | Measure-Object -Minimum).Minimum, 0)
        PkgW       = Num $e.'CPU Package Power'.PSObject.Properties.Value.Value
        Vcore      = Num $e.'CPU Core Voltage (SVI2 TFN)'.PSObject.Properties.Value.Value
        Tctl       = Num $e.'CPU (Tctl/Tdie)'.PSObject.Properties.Value.Value
        TDCpct     = Num $e.'CPU TDC Limit'.PSObject.Properties.Value.Value
        EDCpct     = Num $e.'CPU EDC Limit'.PSObject.Properties.Value.Value
        DevPct     = Num $e.'Power Reporting Deviation (Accuracy)'.PSObject.Properties.Value.Value
        HTC        = $e.'Thermal Throttling (HTC)'.PSObject.Properties.Value.Value
    }
}
"CPU: $cpu ($coreCount cores)"
$out = Join-Path $env:TEMP 'yc_out.txt'
$p = Start-Process -FilePath (Join-Path $YcDir 'y-cruncher.exe') -ArgumentList 'skip-warnings', 'pause:-2', 'bench', '1b' -WorkingDirectory $YcDir -WindowStyle Minimized -PassThru -RedirectStandardOutput $out
$samples = @()
while (-not $p.HasExited) { $samples += Read-Sample; Start-Sleep -Milliseconds 2000 }
$samples | Export-Csv $OutCsv -NoTypeInformation
"y-cruncher exit code: $($p.ExitCode)"
Get-Content $out | Select-String -Pattern '(?i)Total Computation Time|Wall Time|Validation|error' | ForEach-Object Line
$load = $samples | Where-Object PkgW -gt $LoadWatts
"samples: $($samples.Count) total, $($load.Count) under heavy load (>$LoadWatts W)"
foreach ($f in 'AvgEffMHz', 'MinEffMHz', 'PkgW', 'Vcore', 'Tctl', 'TDCpct', 'EDCpct', 'DevPct') {
    $m = $load | Measure-Object $f -Average -Maximum -Minimum
    "{0,-10} avg={1,8:N1}  min={2,8:N1}  max={3,8:N1}" -f $f, $m.Average, $m.Minimum, $m.Maximum
}
"HTC throttling seen: $(@($samples | Where-Object HTC -ne 'No').Count -gt 0)"
