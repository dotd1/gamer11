# Show NVIDIA GPU clocks, temperature, power, fan and what is limiting the clock. Read only.
#   .\gpu-clocks.ps1            # one line per second until Ctrl+C
#   .\gpu-clocks.ps1 -Once
#   .\gpu-clocks.ps1 -CsvPath gpu.csv   # also log to a CSV file
param([switch]$Once, [string]$CsvPath, [int]$IntervalMs = 1000)
$smi = (Get-Command nvidia-smi.exe -ErrorAction SilentlyContinue).Source
if (-not $smi) { throw 'nvidia-smi.exe not found' }
$q = 'clocks.gr,clocks.max.gr,clocks.mem,temperature.gpu,power.draw,power.limit,fan.speed,utilization.gpu,clocks_throttle_reasons.active'
# bit flags of clocks_throttle_reasons.active (NVML)
$reasons = [ordered]@{ 0x1 = 'idle'; 0x2 = 'app clocks'; 0x4 = 'power cap'; 0x8 = 'HW slowdown'; 0x10 = 'sync boost'
                       0x20 = 'SW thermal'; 0x40 = 'HW thermal'; 0x80 = 'power brake'; 0x100 = 'display clocks' }
if ($CsvPath -and -not (Test-Path $CsvPath)) { 'time,core_mhz,max_mhz,mem_mhz,temp_c,power_w,power_limit_w,fan_pct,load_pct,limits' | Set-Content $CsvPath }
Write-Host ('{0,-8} {1,6} {2,6} {3,6} {4,5} {5,7} {6,5} {7,5}  {8}' -f 'time', 'core', 'max', 'mem', 'temp', 'power', 'fan', 'load', 'limited by')
do {
    $v = (& $smi "--query-gpu=$q" --format=csv,noheader,nounits).Split(',') | ForEach-Object { $_.Trim() }
    $code = [Convert]::ToInt64($v[8], 16)
    $why = ($reasons.GetEnumerator() | Where-Object { $code -band $_.Key } | ForEach-Object Value) -join ', '
    $known = 0; foreach ($k in $reasons.Keys) { $known = $known -bor $k }
    if ($code -band -bnot $known) { $why = (@($why, ('other 0x{0:X}' -f ($code -band -bnot $known))) | Where-Object { $_ }) -join ', ' }
    if (-not $why) { $why = '-' }
    $now = Get-Date -Format 'HH:mm:ss'
    Write-Host ('{0,-8} {1,6} {2,6} {3,6} {4,5} {5,6}W {6,4}% {7,4}%  {8}' -f $now, $v[0], $v[1], $v[2], "$($v[3])C", [math]::Round([double]$v[4]), $v[6], $v[7], $why)
    if ($CsvPath) { "$now,$($v[0]),$($v[1]),$($v[2]),$($v[3]),$($v[4]),$($v[5]),$($v[6]),$($v[7]),`"$why`"" | Add-Content $CsvPath }
    if (-not $Once) { Start-Sleep -Milliseconds $IntervalMs }
} while (-not $Once)
