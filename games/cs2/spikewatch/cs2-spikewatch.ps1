<#
CS2 frame-spike watcher.
Watches CS2's console log for "Framerate spike report" and, for each spike, checks what the
rest of the PC was doing in the seconds around it: driver DPC/ISR time per core, disk and paging,
background processes, CPU and GPU load/clocks/limits (from HWiNFO shared memory), VRAM,
and Windows error events (WHEA hardware errors, GPU driver resets, storage errors).
It then prints a verdict for each spike and writes the details to .\spikes\.

Spikes come from two sources, merged when they are the same frame:
  - CS2's console spike report (needs launch option -condebug): which part of the game took the time.
  - PresentMon (PresentMon\PresentMon-*.exe, needs administrator): every frame's timing, split into
    CPU busy / CPU wait / time inside Present / GPU busy / GPU wait. Works without -condebug.

Requirements
  - Run as administrator (PresentMon, -Wpr, full process/event access).
  - CS2 launch option  -condebug   (makes CS2 write game\csgo\console.log); optional if PresentMon runs.
  - Optional: HWiNFO running with "Shared Memory Support" on (CPU/GPU sensors).
    Set HWiNFO's polling period to 250-500 ms for better time resolution.
  - Run as administrator for the -Wpr option and for full process/event access.

Usage
  .\cs2-spikewatch.ps1                  # watch, report every spike CS2 reports
  .\cs2-spikewatch.ps1 -MinSpikeMs 50   # ignore spikes shorter than 50 ms
  .\cs2-spikewatch.ps1 -Wpr             # also save a Windows Performance Recorder trace of
                                        # each spike (open in Windows Performance Analyzer to see
                                        # the exact driver/function); max 3 traces per run
  .\cs2-spikewatch.ps1 -FrameSpikeMs 30 # PresentMon: count frames over 30 ms as spikes
                                        # (default: over 20 ms and over 4x the recent median)
  .\cs2-spikewatch.ps1 -Test            # self-test with a fake spike, CS2 not needed
#>
param(
    [string]$Cs2Log,
    [double]$MinSpikeMs = 0,
    [double]$FrameSpikeMs = 0,
    [switch]$NoPresentMon,
    [int]$SampleMs = 100,
    [string]$OutDir = (Join-Path $PSScriptRoot 'spikes'),
    [switch]$Wpr,
    [int]$MaxWprTraces = 3,
    [switch]$Test,
    [int]$Seconds = 0          # stop after this many seconds (0 = run until Ctrl+C)
)

$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $OutDir | Out-Null
$csvArgs = @{}; if ($PSVersionTable.PSVersion.Major -lt 6) { $csvArgs.NoTypeInformation = $true }

# ---------- locate console.log ----------
function Find-Cs2Log {
    $p = Get-Process cs2 -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($p -and $p.Path) {
        return Join-Path (Split-Path (Split-Path (Split-Path (Split-Path $p.Path)))) 'game\csgo\console.log'
    }
    $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
    if (-not $steam) { $steam = 'C:\Program Files (x86)\Steam' }
    $libs = @($steam)
    $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
    if (Test-Path $vdf) { $libs += (Select-String -Path $vdf -Pattern '"path"\s+"([^"]+)"').Matches | ForEach-Object { $_.Groups[1].Value -replace '\\\\', '\' } }
    foreach ($l in $libs) {
        $c = Join-Path $l 'steamapps\common\Counter-Strike Global Offensive\game\csgo\console.log'
        if (Test-Path (Split-Path $c)) { return $c }
    }
    throw 'Could not find the CS2 folder. Pass -Cs2Log "<CS2 folder>\game\csgo\console.log".'
}

if ($Test) {
    $Cs2Log = Join-Path $OutDir 'test_console.log'
    Set-Content $Cs2Log 'test log start'
} elseif (-not $Cs2Log) { $Cs2Log = Find-Cs2Log }

# ---------- performance counters (fast, 100 ms resolution) ----------
function New-Ctr($cat, $name, $inst) {
    try { $c = [Diagnostics.PerformanceCounter]::new($cat, $name, $inst, $true); [void]$c.NextValue(); $c } catch { $null }
}
$coreInst = @()
try {
    $coreInst = [Diagnostics.PerformanceCounterCategory]::new('Processor Information').GetInstanceNames() |
        Where-Object { $_ -match '^\d+,\d+$' } | Sort-Object { [int]($_ -split ',')[1] }
} catch { Write-Warning 'Processor Information counters unavailable: no DPC/ISR data.' }
$dpcCtr = foreach ($i in $coreInst) { New-Ctr 'Processor Information' '% DPC Time' $i }
$isrCtr = foreach ($i in $coreInst) { New-Ctr 'Processor Information' '% Interrupt Time' $i }
$hardFaultCtr = New-Ctr 'Memory' 'Pages Input/sec' ''
$diskLatCtr   = New-Ctr 'PhysicalDisk' 'Avg. Disk sec/Transfer' '_Total'
$diskQCtr     = New-Ctr 'PhysicalDisk' 'Current Disk Queue Length' '_Total'

# ---------- HWiNFO shared memory ----------
$hw = $null
$hwWanted = [ordered]@{
    CpuMaxThread = 'Max CPU/Thread Usage'; CpuTemp = 'CPU (Tctl/Tdie)'; CpuHTC = 'Thermal Throttling (HTC)'
    CpuClkAvg = 'Average Effective Clock'; CpuPower = 'CPU Package Power'
    GpuLoad = 'GPU Core Load'; GpuClk = 'GPU Clock'; GpuMemPct = 'GPU Memory Usage'; GpuMemMB = 'GPU Memory Allocated'
    GpuPower = 'GPU Power (Total)'; GpuPwrLim = 'Performance Limit - Power'; GpuThermLim = 'Performance Limit - Thermal'
    GpuTemp = 'GPU Temperature'; RamUsedMB = 'Physical Memory Used'; RamAvailMB = 'Physical Memory Available'
}
function Open-HwInfo {
    try {
        $mmf = [IO.MemoryMappedFiles.MemoryMappedFile]::OpenExisting('Global\HWiNFO_SENS_SM2', [IO.MemoryMappedFiles.MemoryMappedFileRights]::Read)
        $acc = $mmf.CreateViewAccessor(0, 0, [IO.MemoryMappedFiles.MemoryMappedFileAccess]::Read)
        $offR = $acc.ReadUInt32(32); $sizeR = $acc.ReadUInt32(36); $numR = $acc.ReadUInt32(40)
        $map = @{}
        $buf = New-Object byte[] 128
        for ($i = 0; $i -lt $numR; $i++) {
            $o = $offR + $i * $sizeR
            [void]$acc.ReadArray($o + 12, $buf, 0, 128)
            $n = [Array]::IndexOf($buf, [byte]0); if ($n -lt 0) { $n = 128 }
            $label = [Text.Encoding]::Default.GetString($buf, 0, $n)
            foreach ($k in $hwWanted.Keys) { if (-not $map.ContainsKey($k) -and $label -eq $hwWanted[$k]) { $map[$k] = $o + 284 } }
        }
        return @{ Mmf = $mmf; Acc = $acc; Map = $map; NumR = $numR }
    } catch { return $null }
}
$hw = Open-HwInfo
if (-not $hw) { Write-Warning 'HWiNFO shared memory not found: CPU/GPU sensor checks are off. Start HWiNFO with Shared Memory Support.' }

# ---------- per-process CPU (1 s resolution) ----------
$procPrev = @{}; $procPrevT = Get-Date
$procHistory = [Collections.Generic.List[object]]::new()
$cores = [Environment]::ProcessorCount
function Sample-Processes {
    $now = Get-Date; $dt = ($now - $script:procPrevT).TotalMilliseconds; $cur = @{}; $top = @()
    foreach ($p in Get-Process) {
        $cpu = $p.TotalProcessorTime.TotalMilliseconds
        if ($null -eq $cpu) { continue }
        $cur[$p.Id] = $cpu
        if ($script:procPrev.ContainsKey($p.Id) -and $p.Id -ne 0) {
            $pct = ($cpu - $script:procPrev[$p.Id]) / $dt * 100   # % of one core
            if ($pct -ge 3) { $top += [pscustomobject]@{ Name = $p.ProcessName; Pid = $p.Id; CorePct = [math]::Round($pct, 0) } }
        }
    }
    $script:procPrev = $cur; $script:procPrevT = $now
    $script:procHistory.Add([pscustomobject]@{ T = $now; Top = ($top | Sort-Object CorePct -Descending | Select-Object -First 6) })
    while ($script:procHistory.Count -gt 20) { $script:procHistory.RemoveAt(0) }
}

# ---------- sampling ----------
$ring = [Collections.Generic.List[object]]::new()
$ringMax = [math]::Ceiling(15000 / $SampleMs)
function Take-Sample {
    $s = [ordered]@{ T = Get-Date }
    if ($dpcCtr) {
        $d = @($dpcCtr | ForEach-Object { if ($_) { $_.NextValue() } else { 0 } })
        $r = @($isrCtr | ForEach-Object { if ($_) { $_.NextValue() } else { 0 } })
        $di = 0; $ri = 0
        for ($i = 1; $i -lt $d.Count; $i++) { if ($d[$i] -gt $d[$di]) { $di = $i }; if ($r[$i] -gt $r[$ri]) { $ri = $i } }
        $s.DpcMax = [math]::Round($d[$di], 1); $s.DpcCore = $di
        $s.IsrMax = [math]::Round($r[$ri], 1); $s.IsrCore = $ri
        $s.Dpc = [double[]]$d; $s.Isr = [double[]]$r
    }
    if ($hardFaultCtr) { $s.HardFaults = [math]::Round($hardFaultCtr.NextValue(), 0) }
    if ($diskLatCtr)   { $s.DiskMs = [math]::Round($diskLatCtr.NextValue() * 1000, 1) }
    if ($diskQCtr)     { $s.DiskQ = $diskQCtr.NextValue() }
    if ($script:hw) {
        try {
            if ($script:hw.Acc.ReadUInt32(40) -ne $script:hw.NumR) { $script:hw = Open-HwInfo }
            foreach ($k in $script:hw.Map.Keys) { $s[$k] = [math]::Round($script:hw.Acc.ReadDouble($script:hw.Map[$k]), 1) }
        } catch { $script:hw = $null }
    }
    $script:ring.Add([pscustomobject]$s)
    while ($script:ring.Count -gt $ringMax) { $script:ring.RemoveAt(0) }
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

# ---------- PresentMon (per-frame timing) ----------
$pm = $null; $pmTask = $null; $pmCols = $null
$frames = [Collections.Generic.List[object]]::new()     # last ~4 s of frames
$pmPending = [Collections.Generic.List[object]]::new()  # spike frames not yet reported
$lastSpikeAt = [datetime]::MinValue
$medianMs = 0; $medianAt = [datetime]::MinValue
$scCount = @{}; $mainSc = $null; $scPickedAt = Get-Date; $scNoted = $false; $lagWarned = $false
$pmExe = Get-ChildItem (Join-Path $PSScriptRoot 'PresentMon') -Filter 'PresentMon-*-x64.exe' -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -Last 1
if (-not $NoPresentMon -and -not $Test -and $pmExe) {
    if (-not $isAdmin) { Write-Warning 'PresentMon needs an administrator PowerShell; per-frame timing is off.' }
    else {
        $psi = [Diagnostics.ProcessStartInfo]::new($pmExe.FullName)
        $psi.Arguments = '--process_name cs2.exe --output_stdout --no_console_stats --date_time --stop_existing_session --session_name CS2SpikeWatch'
        $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true; $psi.CreateNoWindow = $true
        # A PresentMon left over from an earlier run whose window was closed (not Ctrl+C) still holds the session.
        Get-CimInstance Win32_Process -Filter "Name like 'PresentMon-%'" -ErrorAction SilentlyContinue |
            Where-Object { $_.CommandLine -match 'CS2SpikeWatch' } |
            ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
        $pm = [Diagnostics.Process]::Start($psi)
        # Put PresentMon in a job object that Windows kills when this PowerShell exits for any reason
        # (closing the window with X, a crash, Stop-Process): the finally block below only runs on Ctrl+C or a normal end.
        try {
            if (-not ('SpikeWatch.KillJob' -as [type])) {
                Add-Type -Namespace SpikeWatch -Name KillJob -MemberDefinition @'
[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr CreateJobObject(IntPtr a, string n);
[DllImport("kernel32.dll")] public static extern bool SetInformationJobObject(IntPtr job, int cls, IntPtr info, uint len);
[DllImport("kernel32.dll")] public static extern bool AssignProcessToJobObject(IntPtr job, IntPtr proc);
public static IntPtr Create() {
    IntPtr job = CreateJobObject(IntPtr.Zero, null);
    int size = IntPtr.Size == 8 ? 144 : 112;        // JOBOBJECT_EXTENDED_LIMIT_INFORMATION
    IntPtr p = Marshal.AllocHGlobal(size);
    for (int i = 0; i < size; i++) Marshal.WriteByte(p, i, 0);
    Marshal.WriteInt32(p, 16, 0x2000);              // BasicLimitInformation.LimitFlags = KILL_ON_JOB_CLOSE
    bool ok = SetInformationJobObject(job, 9, p, (uint)size);   // 9 = JobObjectExtendedLimitInformation
    Marshal.FreeHGlobal(p);
    if (!ok) throw new System.ComponentModel.Win32Exception();
    return job;
}
'@
            }
            $script:pmJob = [SpikeWatch.KillJob]::Create()   # the handle stays open until this PowerShell ends
            if (-not [SpikeWatch.KillJob]::AssignProcessToJobObject($script:pmJob, $pm.Handle)) { throw 'AssignProcessToJobObject failed' }
        } catch { Write-Warning "Could not tie PresentMon to this window ($($_.Exception.Message)); stop the watcher with Ctrl+C, not the X button." }
        $pmTask = $pm.StandardOutput.ReadLineAsync()
    }
}
$inv = [Globalization.CultureInfo]::InvariantCulture
function PmNum($s) { if ($s -and $s -ne 'NA') { [double]::Parse($s, $inv) } else { $null } }

function Read-PresentMon {
    if (-not $script:pmTask) { return }
    $n = 0
    while ($script:pmTask.IsCompleted -and $n -lt 5000) {
        $line = $script:pmTask.Result
        if ($null -eq $line) { $script:pmTask = $null; Write-Warning 'PresentMon stopped.'; return }
        $script:pmTask = $script:pm.StandardOutput.ReadLineAsync(); $n++
        $f = $line.Split(',')
        if (-not $script:pmCols) { if ($f[0] -eq 'Application') { $script:pmCols = @{}; for ($i = 0; $i -lt $f.Count; $i++) { $script:pmCols[$f[$i]] = $i } }; continue }
        if ($f[0] -eq 'Application') { continue }
        $c = $script:pmCols
        # cs2.exe can own more than one swapchain (e.g. an overlay or tool rendering inside the game).
        # Only the game's main swapchain (the one presenting most often) counts.
        $sc = $f[$c.SwapChainAddress]
        $script:scCount[$sc] = 1 + [int]$script:scCount[$sc]
        if (((Get-Date) - $script:scPickedAt).TotalSeconds -ge 3) {
            $top = $script:scCount.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 1
            if ($top.Name -ne $script:mainSc -and $script:mainSc) { $script:frames.Clear() }
            if ($script:scCount.Count -gt 1 -and -not $script:scNoted) { $script:scNoted = $true; Write-Host "  (cs2.exe has $($script:scCount.Count) swapchains; using the main one, $($top.Name))" -ForegroundColor DarkGray }
            $script:mainSc = $top.Name; $script:scCount = @{}; $script:scPickedAt = Get-Date
        }
        if ($script:mainSc -and $sc -ne $script:mainSc) { continue }
        $ts = $f[$c.TimeInDateTime]; $dot = $ts.IndexOf('.')
        if ($dot -gt 0 -and $ts.Length -gt $dot + 8) { $ts = $ts.Substring(0, $dot + 8) }
        $t = [datetime]::MinValue
        if (-not [datetime]::TryParseExact($ts, 'yyyy-M-d HH:mm:ss.fffffff', $inv, 'None', [ref]$t)) { $t = Get-Date }
        $fr = [pscustomobject]@{
            T = $t; Ms = PmNum $f[$c.MsBetweenPresents]; CpuBusy = PmNum $f[$c.MsCPUBusy]; CpuWait = PmNum $f[$c.MsCPUWait]
            InPresent = PmNum $f[$c.MsInPresentAPI]; GpuLatency = PmNum $f[$c.MsGPULatency]; GpuBusy = PmNum $f[$c.MsGPUBusy]
            GpuWait = PmNum $f[$c.MsGPUWait]; Mode = $f[$c.PresentMode]
        }
        if ($null -eq $fr.Ms) { continue }
        if (-not $script:lagWarned -and ((Get-Date) - $t).TotalSeconds -gt 5) {
            $script:lagWarned = $true
            Write-Warning 'This PowerShell is falling behind PresentMon (high FPS). Run the script in PowerShell 7 (pwsh) instead of Windows PowerShell 5.1.'
        }
        $script:frames.Add($fr)
        if ($script:frames.Count -gt 3000) { $script:frames.RemoveRange(0, $script:frames.Count - 3000) }
        if (((Get-Date) - $script:medianAt).TotalSeconds -ge 1 -and $script:frames.Count -ge 50) {
            $sorted = @($script:frames | ForEach-Object Ms | Sort-Object); $script:medianMs = $sorted[[int]($sorted.Count / 2)]; $script:medianAt = Get-Date
        }
        $thr = if ($FrameSpikeMs -gt 0) { $FrameSpikeMs } else { [math]::Max(20, 4 * $script:medianMs) }
        if ($script:medianMs -gt 0 -and $fr.Ms -ge $thr) { $script:pmPending.Add($fr) }
    }
}

# biggest PresentMon frame in a time range; marks pending PresentMon spikes in that range as handled
function Take-PmFrame([datetime]$from, [datetime]$to) {
    $best = $script:frames | Where-Object { $_.T -ge $from -and $_.T -le $to } | Sort-Object Ms -Descending | Select-Object -First 1
    for ($i = $script:pmPending.Count - 1; $i -ge 0; $i--) { if ($script:pmPending[$i].T -ge $from.AddSeconds(-0.5) -and $script:pmPending[$i].T -le $to.AddSeconds(0.5)) { $script:pmPending.RemoveAt($i) } }
    $best
}

# PresentMon-only spikes (no console report arrived within 1 s)
function Flush-PmSpikes {
    while ($script:pmPending.Count -gt 0 -and ((Get-Date) - $script:pmPending[0].T).TotalMilliseconds -gt 1000) {
        $fr = $script:pmPending[0]; $script:pmPending.RemoveAt(0)
        # CS2 is writing its console (-condebug): it reports every real spike itself, so a PresentMon-only
        # "spike" without a CS2 report is a presentation artifact (e.g. another swapchain), not a stutter.
        if (((Get-Date) - $script:consoleSeen).TotalSeconds -lt 120) { continue }
        if (($fr.T - $script:lastSpikeAt).TotalMilliseconds -lt 500) { continue }
        $big = Take-PmFrame $fr.T.AddMilliseconds(-200) $fr.T.AddMilliseconds(200)
        if (-not $big) { $big = $fr }
        $script:lastSpikeAt = $big.T
        Report-Spike @{ Detected = $big.T.AddMilliseconds(100); FrameMs = $big.Ms; TopGroup = '(no CS2 report)'; TopMs = 0; Lines = @(); Frame = $big; PresentWait = $false; Amnesty = $null }
    }
}

# ---------- WPR (optional) ----------
$wprCount = 0; $wprOn = $false
if ($Wpr) {
    if (-not $isAdmin) { Write-Warning '-Wpr needs an administrator PowerShell; WPR traces are off.' }
    else { & wpr.exe -cancel 2>$null | Out-Null; & wpr.exe -start CPU 2>&1 | Out-Null; $wprOn = $LASTEXITCODE -eq 0 }
}

# ---------- analysis ----------
$groupInfo = @{
    'Client Rendering' = 'the game''s render thread: building/submitting frames to the GPU driver, or waiting for it'
    'Frame Boundary'   = 'end-of-frame present/sync with the GPU driver'
    'Networking'       = 'processing data from the server'
    'Prediction'       = 'client movement prediction'
    'PanoramaUI'       = 'the game UI (menus, HUD, scoreboard)'
    'FileSystem'       = 'reading game files from disk'
    'SoundOperators'   = 'audio processing'
    'Client Physics'   = 'physics'
    'Client_Animation' = 'player animations'
    'Javascript'       = 'UI scripts'
}

function Analyze-Spike($spike) {
    $end = $spike.Detected
    $start = $end.AddMilliseconds(-($spike.FrameMs + 1500))
    $win = @($ring | Where-Object { $_.T -ge $start -and $_.T -le $end })
    $base = @($ring | Where-Object { $_.T -lt $start })
    function MaxOf($rows, $f) { $v = @($rows | Where-Object { $null -ne $_.$f } | ForEach-Object { $_.$f }); if ($v) { ($v | Measure-Object -Maximum).Maximum } }
    function MinOf($rows, $f) { $v = @($rows | Where-Object { $null -ne $_.$f } | ForEach-Object { $_.$f }); if ($v) { ($v | Measure-Object -Minimum).Minimum } }
    function AvgOf($rows, $f) { $v = @($rows | Where-Object { $null -ne $_.$f } | ForEach-Object { $_.$f }); if ($v) { ($v | Measure-Object -Average).Average } }

    # Windows counts DPC/ISR time per 15.6 ms clock tick, so a single 100 ms sample is either 0 or ~14%.
    # Use the worst 300 ms rolling average per core instead of single samples.
    function Worst-Rolling($rows, $f) {
        $best = @{ Pct = 0; Core = -1 }
        $rows = @($rows | Where-Object { $_.$f })
        if ($rows.Count -eq 0) { return $best }
        $n = $rows[0].$f.Count; $w = [math]::Min(3, $rows.Count)
        for ($c = 0; $c -lt $n; $c++) {
            for ($i = 0; $i -le $rows.Count - $w; $i++) {
                $sum = 0; for ($j = $i; $j -lt $i + $w; $j++) { $sum += $rows[$j].$f[$c] }
                if ($sum / $w -gt $best.Pct) { $best = @{ Pct = [math]::Round($sum / $w, 1); Core = $c } }
            }
        }
        $best
    }
    $dw = Worst-Rolling $win Dpc; $iw = Worst-Rolling $win Isr
    $m = [ordered]@{
        DpcMax = $dw.Pct; DpcCore = $dw.Core; IsrMax = $iw.Pct; IsrCore = $iw.Core
        HardFaults = MaxOf $win HardFaults; DiskMs = MaxOf $win DiskMs; DiskQ = MaxOf $win DiskQ
        CpuMaxThread = MaxOf $win CpuMaxThread; CpuTemp = MaxOf $win CpuTemp; CpuHTC = MaxOf $win CpuHTC
        CpuClkMin = MinOf $win CpuClkAvg
        GpuLoad = MaxOf $win GpuLoad; GpuClkMin = MinOf $win GpuClk; GpuMemPct = MaxOf $win GpuMemPct
        GpuPwrLim = MaxOf $win GpuPwrLim; GpuThermLim = MaxOf $win GpuThermLim; GpuTemp = MaxOf $win GpuTemp
        RamAvailMB = MinOf $win RamAvailMB
    }
    $procs = @($procHistory | Where-Object { $_.T -ge $start.AddSeconds(-1) -and $_.T -le $end.AddSeconds(1) } | ForEach-Object Top |
        Where-Object { $_.Name -notmatch '^(cs2|Idle|System|powershell|pwsh|HWiNFO\d*|dwm|audiodg|csrss|Registry|Memory Compression)$' } |
        Group-Object Name | ForEach-Object { [pscustomobject]@{ Name = $_.Name; CorePct = ($_.Group | Measure-Object CorePct -Maximum).Maximum } } |
        Sort-Object CorePct -Descending | Select-Object -First 3)

    $events = @()
    try {
        $events = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; StartTime = $start.AddSeconds(-5); Level = 1, 2, 3 } -ErrorAction SilentlyContinue |
            Where-Object { $_.TimeCreated -le $end.AddSeconds(2) })
    } catch {}

    $v = [Collections.Generic.List[string]]::new()
    $fr = $spike.Frame
    if ($fr) {
        $parts = [ordered]@{ 'CPU busy' = $fr.CpuBusy; 'CPU wait' = $fr.CpuWait; 'inside Present' = $fr.InPresent; 'GPU busy' = $fr.GpuBusy; 'GPU wait' = $fr.GpuWait }
        $big = $parts.GetEnumerator() | Where-Object { $null -ne $_.Value } | Sort-Object Value -Descending | Select-Object -First 1
        $why = switch ($big.Key) {
            'CPU busy'       { 'the CPU side (CS2 plus the GPU driver''s CPU work) was busy before it could present - typical of shader compiling, asset loading, or the main thread being interrupted' }
            'CPU wait'       { 'the game was waiting or sleeping on the CPU (frame limiter/Reflex, or blocked on a lock or disk)' }
            'inside Present' { 'the frame was stuck inside the Present call - the GPU driver or Windows presentation blocked it (queue full, mode change, focus change)' }
            'GPU busy'       { 'the GPU itself needed that long to render the frame (heavy GPU work, GPU-side shader/texture upload, or low GPU clocks)' }
            'GPU wait'       { 'the GPU sat idle waiting for work from the CPU' }
        }
        if ($big -and $big.Value -ge 0.4 * $fr.Ms) { $v.Add(("FRAME (PresentMon): {0:N1} ms, mostly {1} ({2:N1} ms): {3}." -f $fr.Ms, $big.Key, $big.Value, $why)) }
        elseif ($big) { $v.Add(("FRAME (PresentMon): {0:N1} ms, no single part dominates (largest: {1} {2:N1} ms)." -f $fr.Ms, $big.Key, $big.Value)) }
    }
    $seen = @{}
    foreach ($e in $events) {
        if ($e.ProviderName -eq 'Service Control Manager') { continue }   # service start/stop noise, not a frame cause (kept in the detail file)
        $key = "$($e.ProviderName)/$($e.Id)"; if ($seen[$key]) { continue }; $seen[$key] = 1
        $src = $e.ProviderName
        if ($src -match 'WHEA') { $v.Add("HARDWARE ERROR (WHEA, event $($e.Id)): a CPU/RAM/PCIe error was corrected or logged. With a Curve Optimizer active this points at the curve; go back to -15 or raise the core named in the event.") }
        elseif ($src -match 'nvlddmkm|Display' -or $e.Id -eq 4101) { $v.Add("GPU DRIVER ($src, event $($e.Id)): the NVIDIA driver logged an error or reset.") }
        elseif ($src -match 'stornvme|storahci|disk|Ntfs|volmgr') { $v.Add("STORAGE ($src, event $($e.Id)): a drive error or timeout was logged.") }
        else { $v.Add("WINDOWS EVENT ($src, event $($e.Id), level $($e.LevelDisplayName)) at $($e.TimeCreated.ToString('HH:mm:ss')).") }
    }
    if ($m.DpcMax -ge 30 -or $m.IsrMax -ge 30) {
        $which = if ($m.DpcMax -ge $m.IsrMax) { "DPC $($m.DpcMax)% of core $($m.DpcCore) for 300 ms" } else { "interrupts $($m.IsrMax)% of core $($m.IsrCore) for 300 ms" }
        $v.Add("DRIVER LATENCY: $which (normal is a few %). A driver held the CPU - usually network, audio, USB, storage or the GPU driver. Run with -Wpr (or LatencyMon) to name the driver.")
    }
    if ($m.HardFaults -ge 1000 -or $m.DiskMs -ge 20) {
        $v.Add("DISK / PAGING: $($m.HardFaults) hard page faults/s, disk latency up to $($m.DiskMs) ms. Something was read from disk mid-game (shader cache, map assets or page file).")
    }
    if ($null -ne $m.RamAvailMB -and $m.RamAvailMB -lt 1500) { $v.Add("LOW RAM: only $($m.RamAvailMB) MB free; Windows was paging.") }
    foreach ($p in $procs) { if ($p.CorePct -ge 30) { $v.Add("BACKGROUND APP: $($p.Name) used $($p.CorePct)% of a core around the spike.") } }
    if ($m.GpuMemPct -ge 95) { $v.Add("VRAM FULL: GPU memory at $($m.GpuMemPct)%. Lower texture quality.") }
    if ($m.GpuThermLim -ge 1) { $v.Add("GPU THERMAL LIMIT hit ($($m.GpuTemp) C): clocks drop a few %. Lowers FPS slightly; not a cause of freezes.") }
    if ($m.GpuLoad -ge 97 -and $m.GpuPwrLim -ge 1) { $v.Add("GPU-BOUND: GPU at $($m.GpuLoad)% load and power limited.") }
    if ($m.CpuHTC -ge 1 -or $m.CpuTemp -ge 90) { $v.Add("CPU THERMAL: Tctl $($m.CpuTemp) C, HTC=$($m.CpuHTC).") }

    if ($v.Count -eq [int][bool]$fr) {
        $g = $spike.TopGroup
        if ($g -in 'Client Rendering', 'Frame Boundary') {
            $txt = "RENDER/DRIVER STALL: nothing else on the PC was busy (no DPC, disk, background app, throttling or errors). The time was spent in $($groupInfo[$g]). "
            if ($spike.PresentWait) { $txt += 'CS2 also logged that it waited for a present: the frame was stuck in the GPU driver/presentation path. ' }
            $txt += 'Most common causes: shader compiling (new effects/skins/map areas), the window losing/regaining focus, or the GPU dropping to a low clock state.'
            if ($m.GpuClkMin -and $m.GpuClkMin -lt 1000) { $txt += " GPU clock dipped to $($m.GpuClkMin) MHz around the spike." }
            $v.Add($txt)
        } elseif ($g -eq '(no CS2 report)') { $v.Add('No outside cause found (no DPC, disk, background app, throttling or errors): the stall was inside CS2 or the GPU driver. Add -condebug to see which part of the game.') }
        elseif ($groupInfo.ContainsKey($g)) { $v.Add("GAME-INTERNAL: most time spent in $g ($($groupInfo[$g])); no outside cause found.") }
        else { $v.Add("GAME-INTERNAL: most time spent in '$g'; no outside cause found.") }
    }
    if ($fr -and $fr.Mode -like 'Composed*') { $v.Add("Note: frames went through Windows composition ($($fr.Mode)) instead of Independent Flip - borderless/windowed or an overlay on top. Exclusive fullscreen avoids this.") }
    if ($spike.Amnesty) { $v.Add("Note: CS2 reported a window/input event ('$($spike.Amnesty)') shortly before. Spikes right after alt-tab or a window change are expected.") }
    return @{ Metrics = $m; Procs = $procs; Verdicts = $v; Window = $win; Events = $events }
}

function Report-Spike($spike) {
    $a = Analyze-Spike $spike
    $id = $spike.Detected.ToString('yyyyMMdd_HHmmss_fff')
    Write-Host ''
    Write-Host ("=== SPIKE {0}  {1:N1} ms  (top: {2} {3:N1} ms)" -f $spike.Detected.ToString('HH:mm:ss'), $spike.FrameMs, $spike.TopGroup, $spike.TopMs) -ForegroundColor Yellow
    foreach ($line in $a.Verdicts) { Write-Host "  -> $line" -ForegroundColor Cyan }
    $mm = $a.Metrics
    Write-Host ("     DPC max {0}% (core {1})  ISR max {2}%  hard faults {3}/s  disk {4} ms  GPU load {5}%  GPU clk min {6}  VRAM {7}%  CPU {8} C" -f `
        $mm.DpcMax, $mm.DpcCore, $mm.IsrMax, $mm.HardFaults, $mm.DiskMs, $mm.GpuLoad, $mm.GpuClkMin, $mm.GpuMemPct, $mm.CpuTemp) -ForegroundColor DarkGray
    if ($spike.Frame) { $f = $spike.Frame; Write-Host ("     frame: CPU busy {0:N1} ms, CPU wait {1:N1}, in Present {2:N1}, GPU busy {3:N1}, GPU wait {4:N1}, mode {5}" -f $f.CpuBusy, $f.CpuWait, $f.InPresent, $f.GpuBusy, $f.GpuWait, $f.Mode) -ForegroundColor DarkGray }
    if ($a.Procs) { Write-Host ('     busy apps: ' + (($a.Procs | ForEach-Object { "$($_.Name) $($_.CorePct)%" }) -join ', ')) -ForegroundColor DarkGray }

    $detail = Join-Path $OutDir "spike_$id.txt"
    @(
        "Spike detected $($spike.Detected.ToString('yyyy-MM-dd HH:mm:ss.fff')), frame $($spike.FrameMs) ms"
        ''; 'Verdict:'; ($a.Verdicts | ForEach-Object { " - $_" })
        ''; 'CS2 spike report:'; $spike.Lines
        ''; 'Metrics in the window:'; ($a.Metrics.GetEnumerator() | ForEach-Object { "  $($_.Key) = $($_.Value)" })
        ''; 'Busy processes:'; ($a.Procs | Format-Table -AutoSize | Out-String)
        'Windows events:'; ($a.Events | ForEach-Object { "  $($_.TimeCreated.ToString('HH:mm:ss')) $($_.ProviderName) $($_.Id): $(($_.Message -split "`n")[0])" })
        ''; 'Samples (every ' + $SampleMs + ' ms):'; ($a.Window | Select-Object * -ExcludeProperty Dpc, Isr | Format-Table -AutoSize | Out-String -Width 400)
    ) | Set-Content $detail
    [pscustomobject]@{
        Time = $spike.Detected.ToString('yyyy-MM-dd HH:mm:ss'); FrameMs = $spike.FrameMs; TopGroup = $spike.TopGroup; TopMs = $spike.TopMs
        Verdict = ($a.Verdicts -join ' | '); DpcMax = $mm.DpcMax; IsrMax = $mm.IsrMax; HardFaults = $mm.HardFaults; DiskMs = $mm.DiskMs
        CpuBusy = $spike.Frame.CpuBusy; CpuWait = $spike.Frame.CpuWait; InPresent = $spike.Frame.InPresent; GpuBusy = $spike.Frame.GpuBusy; GpuWait = $spike.Frame.GpuWait
        GpuLoad = $mm.GpuLoad; GpuClkMin = $mm.GpuClkMin; VramPct = $mm.GpuMemPct; CpuTemp = $mm.CpuTemp
        BusyApps = (($a.Procs | ForEach-Object { "$($_.Name) $($_.CorePct)%" }) -join ', '); Detail = $detail
    } | Export-Csv (Join-Path $OutDir 'spikes.csv') -Append @csvArgs

    if ($wprOn -and $script:wprCount -lt $MaxWprTraces) {
        $etl = Join-Path $OutDir "spike_$id.etl"
        Write-Host "     saving WPR trace (a few seconds)..." -ForegroundColor DarkGray
        & wpr.exe -stop $etl 2>&1 | Out-Null
        $script:wprCount++
        if ($script:wprCount -lt $MaxWprTraces) { & wpr.exe -start CPU 2>&1 | Out-Null } else { $script:wprOn = $false }
        Write-Host "     trace: $etl  (open in Windows Performance Analyzer -> DPC/ISR and CPU Usage (Sampled))" -ForegroundColor DarkGray
    }
}

# ---------- console.log tail + spike-report parser ----------
$pos = if (Test-Path $Cs2Log) { (Get-Item $Cs2Log).Length } else { 0 }
$recent = [Collections.Generic.List[string]]::new()
$cur = $null
$rowRx = '^\s*([\d.]+)ms\s+([\d.]+)%\s+([\d.]+)ms\s+(.+?)\s*$'

function Finish-Spike {
    if (-not $script:cur) { return }
    $s = $script:cur; $script:cur = $null
    $rows = @($s.Rows | Where-Object Group -ne 'Unaccounted' | Sort-Object Excl -Descending)
    $s.TopGroup = if ($rows) { $rows[0].Group } else { 'Unaccounted' }
    $s.TopMs = if ($rows) { $rows[0].Excl } else { 0 }
    $s.Frame = Take-PmFrame $s.Detected.AddSeconds(-2) $s.Detected
    if ($s.Frame -and $s.Frame.Ms -ge 0.5 * $s.FrameMs) { $script:lastSpikeAt = $s.Frame.T } else { $s.Frame = $null; $script:lastSpikeAt = $s.Detected }
    if ($s.FrameMs -ge $MinSpikeMs) { Report-Spike $s }
}

function Handle-Line([string]$line) {
    if ($script:cur) {
        if ($line -match $rowRx) { $script:cur.Rows += [pscustomobject]@{ Excl = [double]$Matches[1]; Group = $Matches[4] }; $script:cur.Lines += $line; return }
        if ($line -match '^\s*FrameTotal:\s*([\d.]+)ms') { $script:cur.FrameMs = [double]$Matches[1]; $script:cur.Lines += $line; return }
        if ($line -match '^\s*(excl ms|-{4,})') { $script:cur.Lines += $line; return }
        Finish-Spike
    }
    if ($line -match 'Framerate spike report') {
        $ctx = @($script:recent | Select-Object -Last 8)
        $am = ($ctx | Select-String "Last amnesty was '([^']+)', ([\d.]+)s ago" | Select-Object -Last 1)
        $script:cur = @{
            Detected = Get-Date; FrameMs = 0; Rows = @(); Lines = $ctx + $line
            PresentWait = [bool]($ctx -match 'QueuePresentAndWait')
            Amnesty = if ($am -and [double]$am.Matches[0].Groups[2].Value -lt 2) { $am.Matches[0].Groups[1].Value } else { $null }
        }
        if ($ctx -join "`n" -match 'Excessive frame time of ([\d.]+)ms') { $script:cur.FrameMs = [double]$Matches[1] }
    }
    $script:recent.Add($line); while ($script:recent.Count -gt 30) { $script:recent.RemoveAt(0) }
}

function Read-NewLines {
    if (-not (Test-Path $Cs2Log)) { return }
    $len = (Get-Item $Cs2Log).Length
    if ($len -lt $script:pos) { $script:pos = 0 }          # CS2 restarted and recreated the log
    if ($len -eq $script:pos) { return }
    $script:consoleSeen = Get-Date
    $fs = [IO.FileStream]::new($Cs2Log, 'Open', 'Read', 'ReadWrite')
    try {
        [void]$fs.Seek($script:pos, 'Begin')
        $sr = [IO.StreamReader]::new($fs)
        $text = $sr.ReadToEnd(); $script:pos = $fs.Position
    } finally { $fs.Dispose() }
    $script:partial += $text
    $parts = $script:partial -split "`r?`n"
    $script:partial = $parts[-1]
    foreach ($l in $parts[0..($parts.Count - 2)]) { if ($parts.Count -gt 1) { Handle-Line $l } }
}
$partial = ''
$consoleSeen = [datetime]::MinValue

# ---------- main loop ----------
Write-Host "CS2 spike watcher" -ForegroundColor Green
Write-Host "  console log : $Cs2Log"
Write-Host "  HWiNFO      : $(if ($hw) { "connected ($($hw.Map.Count) sensors)" } else { 'not connected' })"
Write-Host "  DPC/ISR     : $(if ($dpcCtr) { "$($coreInst.Count) cores" } else { 'off' })"
Write-Host "  PresentMon  : $(if ($pm) { "on ($($pmExe.Name))" } elseif ($Test) { 'simulated' } else { 'off' })"
Write-Host "  WPR traces  : $(if ($wprOn) { "on (max $MaxWprTraces)" } else { 'off' })"
Write-Host "  output      : $OutDir"
if (-not $Test -and -not (Test-Path $Cs2Log)) { Write-Warning 'console.log does not exist yet. Add -condebug to CS2 launch options and start the game.' }
if (-not $Test -and (Get-Process cs2 -ErrorAction SilentlyContinue)) {
    $cl = (Get-CimInstance Win32_Process -Filter "Name='cs2.exe'" -ErrorAction SilentlyContinue).CommandLine
    if ($cl -and $cl -notmatch '-condebug') { Write-Warning ('CS2 is running WITHOUT -condebug: no CS2 spike reports (which game part took the time). ' + $(if ($pm) { 'PresentMon still catches spikes.' } else { 'And PresentMon is off, so NO spikes will be seen.' })) }
}
Write-Host "Watching... (Ctrl+C to stop)`n"

$sw = [Diagnostics.Stopwatch]::StartNew(); $lastProc = -1000; $testDone = $false
try {
    while ($true) {
        Take-Sample
        if ($sw.ElapsedMilliseconds - $lastProc -ge 1000) { Sample-Processes; $lastProc = $sw.ElapsedMilliseconds }
        Read-PresentMon
        Read-NewLines
        if ($cur -and ((Get-Date) - $cur.Detected).TotalMilliseconds -gt 500) { Finish-Spike }
        if (-not $cur) { Flush-PmSpikes }
        if ($Test -and -not $testDone -and $sw.ElapsedMilliseconds -gt 4000) {
            $testDone = $true
            $medianMs = 2.2
            $frames.Add([pscustomobject]@{ T = (Get-Date).AddMilliseconds(-50); Ms = 242.6; CpuBusy = 240.1; CpuWait = 0.1; InPresent = 1.9; GpuLatency = 0.5; GpuBusy = 1.2; GpuWait = 238.9; Mode = 'Hardware: Independent Flip' })
            $pmPending.Add($frames[-1])
            Add-Content $Cs2Log @(
                "CSwapChainBase::QueuePresentAndWait() looped for 21 iterations without a present event."
                "Excessive frame time of 242.61ms clamped.  Acting as if the frame only took 100.00ms.  (Last amnesty was 'SDL_EVENT(0x20b)', 0.47s ago)"
                "Framerate spike report"
                "FrameTotal:  242.61ms, tolerance:   24.26ms"
                "excl ms   excl %   incl ms   group"
                "--------  -------  --------  --------------"
                "237.14ms   97.74%  237.16ms  Client Rendering"
                "  1.41ms    0.58%    2.04ms  Prediction"
                "  0.62ms    0.25%  242.61ms  Unaccounted"
                "[Shooting] cl: ReadFrameInput - Presented data has no mod info"
            )
        }
        if ($Test -and $testDone -and -not $test2 -and $sw.ElapsedMilliseconds -gt 6000) { $test2 = $true; $frames.Add([pscustomobject]@{ T = Get-Date; Ms = 61.3; CpuBusy = 3.0; CpuWait = 0.2; InPresent = 55.8; GpuLatency = 0.4; GpuBusy = 1.9; GpuWait = 1.0; Mode = 'Composed: Flip' }); $pmPending.Add($frames[-1]) }
        if ($Test -and $testDone -and $sw.ElapsedMilliseconds -gt 9000) { break }
        if ($Seconds -gt 0 -and $sw.Elapsed.TotalSeconds -ge $Seconds) { break }
        Start-Sleep -Milliseconds $SampleMs
    }
} finally {
    if ($wprOn) { & wpr.exe -cancel 2>&1 | Out-Null }
    if ($pm -and -not $pm.HasExited) { $pm.Kill(); & $pmExe.FullName --terminate_existing_session --session_name CS2SpikeWatch 2>&1 | Out-Null }
    if ($hw) { $hw.Acc.Dispose(); $hw.Mmf.Dispose() }
}
