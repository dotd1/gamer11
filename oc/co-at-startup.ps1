# Applies a Curve Optimizer offset with ryzen-smu-cli and logs the read-back. Meant for a startup task,
# for when you want a live CO on top of (or instead of) the BIOS value. Live CO is lost on every reboot.
#   .\co-at-startup.ps1 -Offset -15
#   .\co-at-startup.ps1 -PerCore '0:-20,1:-15,2:-15,3:-15,4:-15,5:-15,6:-15,7:-15'
# Put ryzen-smu-cli in oc\ryzen-smu-cli\ or pass -Exe. Test the value first (co_search.py) before running it at startup.
param(
    [ValidateRange(-30, 0)][int]$Offset = -15,
    [string]$PerCore,
    [int]$Cores = [Environment]::ProcessorCount,   # physical cores with SMT off; pass it when SMT is on
    [string]$Exe = (Join-Path $PSScriptRoot 'ryzen-smu-cli\ryzen-smu-cli.exe'),
    [string]$Log = (Join-Path $PSScriptRoot 'results\co-at-startup.log')
)
if (-not (Test-Path $Exe)) { throw "ryzen-smu-cli.exe not found: $Exe" }
if (-not $PerCore) { $PerCore = (0..($Cores - 1) | ForEach-Object { "$_`:$Offset" }) -join ',' }
foreach ($v in $PerCore.Split(',')) { $n = [int]$v.Split(':')[1]; if ($n -lt -30 -or $n -gt 0) { throw "refusing CO $n (allowed -30..0)" } }
New-Item -ItemType Directory -Force (Split-Path $Log) | Out-Null
$set = & $Exe --offset $PerCore 2>&1
$get = & $Exe --get-offsets-terse 2>&1
"$(Get-Date -Format s)  set: $($set -join ' ')  readback: $($get -join ' ')" | Tee-Object -FilePath $Log -Append
