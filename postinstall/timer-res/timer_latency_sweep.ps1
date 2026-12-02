<#
.SYNOPSIS
    Sweeps Windows timer resolution and measures Sleep(1) latency via zwt.exe.

.DESCRIPTION
    For each resolution from -Start to -End (step -Increment, units = 100ns, same
    as TimerTool's -t argument):
      1. Sets timer resolution with TimerSet.exe -t <value> (launched async, since
         TimerSet.exe stays resident to hold the resolution)
      2. Waits -RampSeconds for the setting to stabilize
      3. Runs zwt.exe --test <N> (N sized for a slow worst case), draining its
         stdout asynchronously as it runs to avoid a pipe deadlock on large
         output, then parses every "zwres: z hns, sleep(1): x ms (delta: y)"
         line collected. A safety timeout kills it (keeping whatever samples
         arrived) only if it runs far longer than expected
      4. Appends a row to the CSV with a dd/MM HH:mm timestamp
    After the full sweep, the row with the lowest Stdev (steadiest Sleep(1), the
    usual goal of tuning timer resolution) is marked with "*" in the Best column.

.PARAMETER Start
    First timer resolution value (100ns units), e.g. 5000

.PARAMETER End
    Last timer resolution value (100ns units), e.g. 15000

.PARAMETER Increment
    Step size between Start and End

.PARAMETER RampSeconds
    Seconds to wait after setting resolution before measuring

.PARAMETER DurationSeconds
    Roughly how long to sample at each resolution

.PARAMETER TimerSetPath
    Path to TimerSet.exe

.PARAMETER ZwtPath
    Path to zwt.exe

.PARAMETER OutCsv
    Output CSV path

.EXAMPLE
    .\timer_latency_sweep.ps1 -Start 5000 -End 5090 -Increment 30 -RampSeconds 5 -DurationSeconds 10
#>

param(
    [Parameter(Mandatory=$true)][int]$Start,
    [Parameter(Mandatory=$true)][int]$End,
    [Parameter(Mandatory=$true)][int]$Increment,
    [Parameter(Mandatory=$true)][int]$RampSeconds,
    [Parameter(Mandatory=$true)][int]$DurationSeconds,
    [string]$TimerSetPath = "C:\Program Files\TimerTool\TimerSet.exe",
    [string]$ZwtPath = "D:\short\docs\timer\zwt.exe",
    [string]$OutCsv = ".\timer_latency_results.csv"
)

if (-not (Test-Path $TimerSetPath)) { throw "TimerSet.exe not found: $TimerSetPath" }
if (-not (Test-Path $ZwtPath))      { throw "zwt.exe not found: $ZwtPath" }
if ($Increment -le 0)               { throw "Increment must be positive" }

# Clean up any TimerSet.exe / zwt.exe left resident from a previous aborted
# run (e.g. Ctrl+C skipped the per-iteration cleanup below) - orphaned
# instances holding a stale resolution or still sampling would skew every
# measurement in this run.
Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($TimerSetPath)) -ErrorAction SilentlyContinue | Stop-Process -Force
Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($ZwtPath)) -ErrorAction SilentlyContinue | Stop-Process -Force

function Get-Timestamp {
    Get-Date -Format "dd/MM HH:mm"
}

# Per-sample latency is exactly what's being measured here (an untuned
# resolution can be 5-15ms/sample instead of ~1ms), so count is sized for a
# slow worst case rather than guessed from Duration: an already-precise
# resolution finishes in well under DurationSeconds, a bad one takes longer -
# accuracy over a stopwatch-exact duration. A generous 20x safety timeout
# only guards against zwt.exe itself hanging.
function Measure-Zwt([string]$ZwtPath, [int]$DurationSeconds) {

    $sampleMs = [double[]]@()
    $zwres = $null
    $lineRegex = 'zwres:\s*(\d+)\s*hns,\s*sleep\(1\):\s*([\d.]+)\s*ms\s*\(delta:\s*[\d.]+\)'

    # Worst-case ~15ms/sample (unresolved default timer resolution)
    $count = [Math]::Max(10, [int]($DurationSeconds * 1000 / 15))
    $safetyTimeoutMs = [Math]::Max(120000, $DurationSeconds * 20000)

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $ZwtPath
    $psi.Arguments = "--test $count"
    $psi.RedirectStandardOutput = $true
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    $proc.EnableRaisingEvents = $true

    # ReadToEnd()-after-exit deadlocks once output exceeds the pipe's small
    # kernel buffer: the child blocks on write, we block on WaitForExit, and
    # nobody is draining the pipe to unblock either side. So the pipe must be
    # drained continuously while the process runs, via the async event below,
    # regardless of when the child itself flushes its own stdio buffer.
    $outLines = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
    $outEvent = Register-ObjectEvent -InputObject $proc -EventName OutputDataReceived -Action {
        if ($EventArgs.Data) { $Event.MessageData.Add($EventArgs.Data) | Out-Null }
    } -MessageData $outLines

    $proc.Start() | Out-Null
    $proc.BeginOutputReadLine()

    try {
        # Poll so progress is visible instead of silent
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        while (-not $proc.HasExited -and $sw.Elapsed.TotalMilliseconds -lt $safetyTimeoutMs) {
            Start-Sleep -Milliseconds 2000
            if (-not $proc.HasExited) {
                Write-Host "  ...still running ($([int]$sw.Elapsed.TotalSeconds)s elapsed, $($outLines.Count) samples so far)"
            }
        }

        if (-not $proc.HasExited) {
            Write-Warning "zwt.exe exceeded safety timeout ($($safetyTimeoutMs/1000)s), killing it - using $($outLines.Count) samples collected so far."
            try { $proc.Kill() } catch {}
        } else {
            # Let the last few async events land after exit
            Start-Sleep -Milliseconds 200
        }

        $output = $outLines.ToArray()
    }
    finally {
        Unregister-Event -SourceIdentifier $outEvent.Name -ErrorAction SilentlyContinue
        Remove-Job -Name $outEvent.Name -Force -ErrorAction SilentlyContinue
        if (-not $proc.HasExited) {
            try { $proc.Kill() } catch {}
        }
        $proc.Dispose()
    }

    foreach ($line in $output) {
        if ($line -match $lineRegex) {
            $zwresVal = $matches[1]
            $sampleMs += [double]$matches[2]
            if (-not $zwres) { $zwres = $zwresVal }
        }
    }

    if ($sampleMs.Count -eq 0) { return $null }

    $sorted = $sampleMs | Sort-Object
    $min    = $sorted[0]
    $max    = $sorted[-1]
    $avg    = ($sampleMs | Measure-Object -Average).Average
    $stdev  = [Math]::Sqrt((($sampleMs | ForEach-Object { [Math]::Pow($_ - $avg, 2) } | Measure-Object -Sum).Sum) / $sampleMs.Count)

    # 1% low = average of the slowest 1% of samples (worst-case latency)
    $onePctCount = [Math]::Max(1, [int][Math]::Floor($sampleMs.Count * 0.01))
    $onePctLow   = ($sorted[-$onePctCount..-1] | Measure-Object -Average).Average

    return [ordered]@{
        Min      = [Math]::Round($min, 4)
        Max      = [Math]::Round($max, 4)
        Avg      = [Math]::Round($avg, 4)
        Stdev    = [Math]::Round($stdev, 4)
        OnePctLow= [Math]::Round($onePctLow, 4)
        ZwRes    = $zwres
    }
}

$results = @()

for ($res = $Start; $res -le $End; $res += $Increment) {

    Write-Host "== Timer resolution: $res =="
    $timerProc = $null
    try {
        # 1. Set timer resolution (async: TimerSet.exe stays resident)
        $timerProc = Start-Process -FilePath $TimerSetPath -ArgumentList "-t $res" -PassThru -WindowStyle Hidden

        # 2. Ramp up
        Write-Host "Ramping $RampSeconds s..."
        Start-Sleep -Seconds $RampSeconds

        # 3. Measure with zwt.exe for ~DurationSeconds
        Write-Host "Sampling (at least ~$DurationSeconds s, zwt only prints when it exits)..."
        $stats = Measure-Zwt -ZwtPath $ZwtPath -DurationSeconds $DurationSeconds

        if (-not $stats) {
            Write-Warning "No parsable zwt samples for resolution $res."
        } else {
            $results += [pscustomobject]@{
                Timestamp          = Get-Timestamp
                TimerResolution    = $res
                ZwRes              = $stats.ZwRes
                Min_ms             = $stats.Min
                Max_ms             = $stats.Max
                Avg_ms             = $stats.Avg
                Stdev_ms           = $stats.Stdev
                OnePctLow_ms       = $stats.OnePctLow
                Best               = ""
            }
            Write-Host "min=$($stats.Min) max=$($stats.Max) avg=$($stats.Avg) stdev=$($stats.Stdev) 1%low=$($stats.OnePctLow) zwres=$($stats.ZwRes)"
        }
    }
    finally {
        # Runs even on Ctrl+C, so a stale TimerSet.exe never survives past
        # this resolution and pollutes the next one (or a future run)
        if ($timerProc -and -not $timerProc.HasExited) {
            Stop-Process -Id $timerProc.Id -Force -ErrorAction SilentlyContinue
        }
    }

    # Write progress after every resolution so nothing is lost if interrupted
    $results | Export-Csv -Path $OutCsv -NoTypeInformation -Encoding UTF8
}

# Mark the steadiest resolution (lowest Stdev) with a star
if ($results.Count -gt 0) {
    $bestRow = $results | Sort-Object Stdev_ms | Select-Object -First 1
    $bestRow.Best = "*"
    $results | Export-Csv -Path $OutCsv -NoTypeInformation -Encoding UTF8
}

Write-Host "Done. Results: $OutCsv"
