<#
.SYNOPSIS
  Switch display resolution from the command line, with the NVIDIA container
  services brought up first and put back the way they were afterwards.

.EXAMPLE
  .\NV-SetRes.ps1 1920 1080              # keep current refresh rate if possible
  .\NV-SetRes.ps1 2560 1440 165          # explicit refresh rate
  .\NV-SetRes.ps1 1920 1080 60 -Display \\.\DISPLAY2
  .\NV-SetRes.ps1 1280 720 -Temporary    # not saved; reverts on reboot/logoff
  .\NV-SetRes.ps1 -List                  # show monitors and supported modes
#>
[CmdletBinding(DefaultParameterSetName = 'Set')]
param(
    [Parameter(ParameterSetName = 'Set', Position = 0, Mandatory)][int]$Width,
    [Parameter(ParameterSetName = 'Set', Position = 1, Mandatory)][int]$Height,
    [Parameter(ParameterSetName = 'Set', Position = 2)][int]$Refresh = 0,
    [Parameter(ParameterSetName = 'List',  Mandatory)][switch]$List,

    [string]$Display = $null,     # e.g. \\.\DISPLAY2  (default = primary)
    [switch]$Temporary,           # don't write the mode to the registry
    [switch]$KeepServices         # leave the NVIDIA services running afterwards
)

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------- Win32 bits
if (-not ('NvRes' -as [type])) {
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class NvRes {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct DEVMODE {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
        public short dmSpecVersion, dmDriverVersion, dmSize, dmDriverExtra;
        public int   dmFields;
        public int   dmPositionX, dmPositionY, dmDisplayOrientation, dmDisplayFixedOutput;
        public short dmColor, dmDuplex, dmYResolution, dmTTOption, dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
        public short dmLogPixels;
        public int   dmBitsPerPel, dmPelsWidth, dmPelsHeight, dmDisplayFlags, dmDisplayFrequency;
        public int   dmICMMethod, dmICMIntent, dmMediaType, dmDitherType,
                     dmReserved1, dmReserved2, dmPanningWidth, dmPanningHeight;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct DISPLAY_DEVICE {
        public int cb;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]  public string DeviceName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceString;
        public int StateFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceID;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern bool EnumDisplaySettings(string dev, int mode, ref DEVMODE dm);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern int ChangeDisplaySettingsEx(string dev, ref DEVMODE dm, IntPtr hwnd, uint flags, IntPtr lParam);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern bool EnumDisplayDevices(string dev, uint i, ref DISPLAY_DEVICE dd, uint flags);

    const int  DM_PELSWIDTH = 0x80000, DM_PELSHEIGHT = 0x100000, DM_DISPLAYFREQUENCY = 0x400000;
    const uint CDS_UPDATEREGISTRY = 0x1, CDS_TEST = 0x2;

    static DEVMODE NewMode() {
        DEVMODE d = new DEVMODE();
        d.dmSize = (short)Marshal.SizeOf(typeof(DEVMODE));
        return d;
    }

    // Returns "width,height,hz,bpp" for mode index i, or null when done. i = -1 -> current mode.
    public static string Mode(string dev, int i) {
        if (string.IsNullOrEmpty(dev)) dev = null;       // null = primary display
        DEVMODE d = NewMode();
        if (!EnumDisplaySettings(dev, i, ref d)) return null;
        return d.dmPelsWidth + "," + d.dmPelsHeight + "," + d.dmDisplayFrequency + "," + d.dmBitsPerPel;
    }

    // Returns "name|description|isPrimary" for adapter output i, or "" if not on desktop, or null when done.
    public static string Device(uint i) {
        DISPLAY_DEVICE dd = new DISPLAY_DEVICE();
        dd.cb = Marshal.SizeOf(typeof(DISPLAY_DEVICE));
        if (!EnumDisplayDevices(null, i, ref dd, 0)) return null;
        if ((dd.StateFlags & 0x1) == 0) return "";        // not attached to desktop
        return dd.DeviceName + "|" + dd.DeviceString + "|" + ((dd.StateFlags & 0x4) != 0);
    }

    // Tests the mode first, then applies it. 0 = success, see Win32 DISP_CHANGE_* for others.
    public static int Apply(string dev, int w, int h, int hz, bool persist) {
        if (string.IsNullOrEmpty(dev)) dev = null;
        DEVMODE d = NewMode();
        if (!EnumDisplaySettings(dev, -1, ref d)) return -100;
        d.dmPelsWidth = w; d.dmPelsHeight = h;
        d.dmFields = DM_PELSWIDTH | DM_PELSHEIGHT;
        if (hz > 0) { d.dmDisplayFrequency = hz; d.dmFields |= DM_DISPLAYFREQUENCY; }
        int r = ChangeDisplaySettingsEx(dev, ref d, IntPtr.Zero, CDS_TEST, IntPtr.Zero);
        if (r != 0) return r;
        return ChangeDisplaySettingsEx(dev, ref d, IntPtr.Zero, persist ? CDS_UPDATEREGISTRY : 0u, IntPtr.Zero);
    }
}
'@
}

function Get-Modes([string]$dev) {
    $i = 0
    $all = while ($null -ne ($m = [NvRes]::Mode($dev, $i))) {
        $p = $m.Split(',')
        [pscustomobject]@{ Width = [int]$p[0]; Height = [int]$p[1]; Refresh = [int]$p[2]; Bpp = [int]$p[3] }
        $i++
    }
    $all | Where-Object Bpp -ge 32 | Sort-Object Width, Height, Refresh -Unique -Descending
}

function Get-CurrentMode([string]$dev) {
    $p = [NvRes]::Mode($dev, -1).Split(',')
    [pscustomobject]@{ Width = [int]$p[0]; Height = [int]$p[1]; Refresh = [int]$p[2] }
}

# ---------------------------------------------------------------- NVIDIA services
$nvsrv = 'NVDisplay.ContainerLocalSystem', 'NvContainerLocalSystem'
$saved = @{}

function Start-NvServices {
    foreach ($n in $nvsrv) {
        $s = Get-Service $n -ErrorAction SilentlyContinue
        if (-not $s) { continue }
        # A previous run may have left it still shutting down in the background
        if ($s.Status -eq 'StopPending') {
            Write-Host "Waiting for previous stop of $n to finish..."
            $s.WaitForStatus('Stopped', [TimeSpan]::FromSeconds(60)); $s.Refresh()
        }
        $script:saved[$n] = @{ StartType = $s.StartType; WasRunning = ($s.Status -eq 'Running') }
        if ($s.StartType -eq 'Disabled') { Set-Service $n -StartupType Manual }
        if ($s.Status -ne 'Running') {
            Start-Service $n
            (Get-Service $n).WaitForStatus('Running', [TimeSpan]::FromSeconds(20))
            Write-Host "Started $n"
        }
    }
}

function Restore-NvServices {
    if ($KeepServices) { return }
    foreach ($n in $saved.Keys) {
        # Put the startup type back first (allowed while it's still running)
        Set-Service $n -StartupType $saved[$n].StartType -ErrorAction SilentlyContinue
        if (-not $saved[$n].WasRunning) {
            # Send the stop request and return right away; the service finishes
            # shutting down on its own in the background.
            $s = Get-Service $n -ErrorAction SilentlyContinue
            if ($s -and $s.Status -eq 'Running') {
                try { $s.Stop(); Write-Host "Stopping $n in the background" } catch { }
            }
        }
    }
}

function Test-Admin {
    ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# ---------------------------------------------------------------- -List
if ($List) {
    $i = 0
    while ($null -ne ($d = [NvRes]::Device($i))) {
        $i++
        if ($d -eq '') { continue }
        $name, $desc, $primary = $d.Split('|')
        $cur = Get-CurrentMode $name
        $tag = if ($primary -eq 'True') { ' (primary)' } else { '' }
        Write-Host "`n$name$tag - $desc - current: $($cur.Width)x$($cur.Height) @ $($cur.Refresh)Hz" -ForegroundColor Cyan
        Get-Modes $name | ForEach-Object { "  {0}x{1} @ {2}Hz" -f $_.Width, $_.Height, $_.Refresh }
    }
    exit 0
}

# ---------------------------------------------------------------- set resolution
if (-not (Test-Admin)) {
    Write-Error 'Run as Administrator (needed to start the NVIDIA services).'
    exit 1
}

$exitCode = 0
try {
    Start-NvServices

    $cur   = Get-CurrentMode $Display
    $modes = @(Get-Modes $Display | Where-Object { $_.Width -eq $Width -and $_.Height -eq $Height })
    if (-not $modes) {
        throw "${Width}x${Height} is not a supported mode on this display. Run with -List to see what is."
    }

    if ($Refresh -gt 0) {
        if (-not ($modes | Where-Object Refresh -eq $Refresh)) {
            throw "${Width}x${Height} @ ${Refresh}Hz not supported. Available: $(($modes.Refresh | Sort-Object -Unique) -join ', ') Hz"
        }
        $hz = $Refresh
    }
    elseif ($modes | Where-Object Refresh -eq $cur.Refresh) { $hz = $cur.Refresh }
    else { $hz = ($modes | Sort-Object Refresh -Descending | Select-Object -First 1).Refresh }

    $r = [NvRes]::Apply($Display, $Width, $Height, $hz, -not $Temporary)
    $msgs = @{ '0' = 'OK'; '1' = 'OK, but a restart is required'; '-1' = 'driver failed the mode'
               '-2' = 'mode not supported'; '-3' = 'could not write to registry'; '-4' = 'bad flags'
               '-5' = 'bad parameter'; '-6' = 'bad dual view'; '-100' = 'display not found' }
    $msg = if ($msgs.ContainsKey("$r")) { $msgs["$r"] } else { 'unknown error' }
    if ($r -in 0, 1) {
        Write-Host "Set $($cur.Width)x$($cur.Height)@$($cur.Refresh)Hz -> ${Width}x${Height}@${hz}Hz : $msg" -ForegroundColor Green
    }
    else { throw "ChangeDisplaySettingsEx returned $r ($msg)" }
}
catch {
    Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red
    $exitCode = 1
}
finally {
    Restore-NvServices
}
exit $exitCode
