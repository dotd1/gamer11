# Image.psm1 - offline image helpers: logging, native calls, hives, registry, ownership, ISO.
# Compatible with Windows PowerShell 5.1 and PowerShell 7.

Set-StrictMode -Version 2.0

$script:LoadedHives = New-Object System.Collections.ArrayList
$script:AdminsSid = 'S-1-5-32-544'   # BUILTIN\Administrators, SID form works on every UI language

function Write-G11Log {
    param([string]$Message, [ValidateSet('Info', 'Step', 'Warn', 'Error', 'Ok')][string]$Level = 'Info')
    $color = @{ Info = 'Gray'; Step = 'Cyan'; Warn = 'Yellow'; Error = 'Red'; Ok = 'Green' }[$Level]
    $prefix = @{ Info = '   '; Step = '==>'; Warn = '[!]'; Error = '[x]'; Ok = '[+]' }[$Level]
    Write-Host ('{0} {1} {2}' -f (Get-Date -Format 'HH:mm:ss'), $prefix, $Message) -ForegroundColor $color
}

function Invoke-G11Native {
    param([string]$FilePath, [string[]]$Arguments, [int[]]$OkExitCodes = @(0), [switch]$Quiet)
    if ($Quiet) { $out = & $FilePath @Arguments 2>&1 } else { & $FilePath @Arguments 2>&1 | ForEach-Object { Write-Host "    $_" -ForegroundColor DarkGray } }
    $code = $LASTEXITCODE
    if ($OkExitCodes -notcontains $code) {
        if ($Quiet -and $out) { $out | ForEach-Object { Write-Host "    $_" -ForegroundColor DarkGray } }
        throw "$FilePath $($Arguments -join ' ') failed with exit code $code"
    }
    $code
}

# --- token privileges (needed to take ownership of TrustedInstaller-owned keys) ----------------
$privSource = @'
using System;
using System.Runtime.InteropServices;
public static class G11Priv {
    [StructLayout(LayoutKind.Sequential, Pack = 1)]
    struct TokPriv1Luid { public int Count; public long Luid; public int Attr; }
    [DllImport("advapi32.dll", SetLastError = true)]
    static extern bool AdjustTokenPrivileges(IntPtr htok, bool disall, ref TokPriv1Luid newst, int len, IntPtr prev, IntPtr relen);
    [DllImport("advapi32.dll", SetLastError = true)]
    static extern bool OpenProcessToken(IntPtr h, int acc, ref IntPtr phtok);
    [DllImport("advapi32.dll", SetLastError = true)]
    static extern bool LookupPrivilegeValue(string host, string name, ref long pluid);
    [DllImport("kernel32.dll")]
    static extern IntPtr GetCurrentProcess();
    public static bool Enable(string privilege) {
        IntPtr htok = IntPtr.Zero;
        if (!OpenProcessToken(GetCurrentProcess(), 0x0020 | 0x0008, ref htok)) return false;
        TokPriv1Luid tp; tp.Count = 1; tp.Luid = 0; tp.Attr = 0x00000002;
        if (!LookupPrivilegeValue(null, privilege, ref tp.Luid)) return false;
        return AdjustTokenPrivileges(htok, false, ref tp, 0, IntPtr.Zero, IntPtr.Zero);
    }
}
'@
if (-not ('G11Priv' -as [type])) { Add-Type -TypeDefinition $privSource -Language CSharp }

function Enable-G11Privileges {
    foreach ($p in 'SeTakeOwnershipPrivilege', 'SeRestorePrivilege', 'SeBackupPrivilege') {
        if (-not [G11Priv]::Enable($p)) { Write-G11Log "Could not enable $p" Warn }
    }
}

# --- hives -------------------------------------------------------------------------------------
function Get-G11HiveFile {
    param([string]$MountDir, [string]$Hive)
    switch ($Hive) {
        'SOFTWARE'   { Join-Path $MountDir 'Windows\System32\config\SOFTWARE' }
        'SYSTEM'     { Join-Path $MountDir 'Windows\System32\config\SYSTEM' }
        'DEFAULT'    { Join-Path $MountDir 'Windows\System32\config\DEFAULT' }
        'COMPONENTS' { Join-Path $MountDir 'Windows\System32\config\COMPONENTS' }
        'NTUSER'     { Join-Path $MountDir 'Users\Default\NTUSER.DAT' }
        default      { throw "Unknown hive $Hive" }
    }
}

function Mount-G11Hives {
    param([string]$MountDir, [string[]]$Hives = @('SOFTWARE', 'SYSTEM', 'DEFAULT', 'NTUSER'))
    foreach ($h in $Hives) {
        $file = Get-G11HiveFile -MountDir $MountDir -Hive $h
        if (-not (Test-Path -LiteralPath $file)) { Write-G11Log "Hive file missing: $file" Warn; continue }
        $name = "HKLM\G11_$h"
        Invoke-G11Native reg.exe @('load', $name, $file) -Quiet | Out-Null
        [void]$script:LoadedHives.Add($name)
    }
}

function Dismount-G11Hives {
    # Any open RegistryKey handle (or a PowerShell registry provider cache) keeps the hive busy.
    [gc]::Collect(); [gc]::WaitForPendingFinalizers(); [gc]::Collect()
    $failed = @()
    foreach ($name in @($script:LoadedHives)) {
        $ok = $false
        for ($i = 0; $i -lt 6 -and -not $ok; $i++) {
            & reg.exe unload $name 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) { $ok = $true } else { Start-Sleep -Milliseconds 750; [gc]::Collect() }
        }
        if ($ok) { $script:LoadedHives.Remove($name) } else { $failed += $name }
    }
    if ($failed) { throw "Could not unload registry hive(s): $($failed -join ', '). Close regedit/other tools and run: reg unload <name>" }
}

function Get-G11RegPath {
    param([string]$Hive, [string]$Key)
    $k = $Key -replace '^\\', ''
    if ($Hive -eq 'SYSTEM') { $k = $k -replace '^CurrentControlSet\\', 'ControlSet001\' }
    "G11_$Hive\$k"
}

function Grant-G11RegKeyAccess {
    # Take ownership of an existing key and give Administrators full control.
    param([string]$SubPath)
    $admins = New-Object System.Security.Principal.SecurityIdentifier($script:AdminsSid)
    $k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($SubPath, [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree, [System.Security.AccessControl.RegistryRights]::TakeOwnership)
    if (-not $k) { return $false }
    Write-G11Log "Taking ownership of protected key HKLM\$SubPath (Administrators get full control in the image)" Warn
    try {
        $acl = $k.GetAccessControl([System.Security.AccessControl.AccessControlSections]::None)
        $acl.SetOwner($admins); $k.SetAccessControl($acl)
    } finally { $k.Close() }
    $k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($SubPath, [Microsoft.Win32.RegistryKeyPermissionCheck]::ReadWriteSubTree, [System.Security.AccessControl.RegistryRights]::ChangePermissions)
    try {
        $acl = $k.GetAccessControl()
        $rule = New-Object System.Security.AccessControl.RegistryAccessRule($admins, 'FullControl', 'ContainerInherit', 'None', 'Allow')
        $acl.AddAccessRule($rule); $k.SetAccessControl($acl)
    } finally { $k.Close() }
    $true
}

function Open-G11RegKeyWritable {
    param([string]$SubPath, [switch]$NoCreate)
    for ($attempt = 0; $attempt -lt 2; $attempt++) {
        try {
            if ($NoCreate) { return [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($SubPath, $true) }
            return [Microsoft.Win32.Registry]::LocalMachine.CreateSubKey($SubPath)
        } catch [System.UnauthorizedAccessException], [System.Security.SecurityException] {
            if ($attempt -gt 0) { throw }
            # Grant on the key itself, or on the deepest existing ancestor when creating.
            $p = $SubPath
            while ($p -and -not [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($p)) { $p = Split-Path $p -Parent }
            if (-not $p) { throw }
            [void](Grant-G11RegKeyAccess -SubPath $p)
        }
    }
}

function Set-G11RegValue {
    param([string]$Hive, [string]$Key, [AllowEmptyString()][string]$Name, [string]$Type = 'DWord', $Data)
    $sub = Get-G11RegPath -Hive $Hive -Key $Key
    $kind = [Microsoft.Win32.RegistryValueKind]$Type
    switch ($Type) {
        'DWord'       { $value = [int][int64]$Data }   # allows 0xFFFFFFFF-style values via int64
        'QWord'       { $value = [int64]$Data }
        'Binary'      { $value = [byte[]]@($Data) }
        'MultiString' { $value = [string[]]@($Data) }
        default       { $value = [string]$Data }
    }
    $k = Open-G11RegKeyWritable -SubPath $sub
    try { $k.SetValue($Name, $value, $kind) } finally { $k.Close() }
}

function Remove-G11RegKey {
    param([string]$Hive, [string]$Key)
    $sub = Get-G11RegPath -Hive $Hive -Key $Key
    if (-not [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($sub)) { return $false }
    try { [Microsoft.Win32.Registry]::LocalMachine.DeleteSubKeyTree($sub, $false) }
    catch [System.UnauthorizedAccessException] {
        [void](Grant-G11RegKeyAccess -SubPath $sub)
        [Microsoft.Win32.Registry]::LocalMachine.DeleteSubKeyTree($sub, $false)
    }
    $true
}

function Test-G11RegKey {
    param([string]$Hive, [string]$Key)
    $k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey((Get-G11RegPath -Hive $Hive -Key $Key))
    if ($k) { $k.Close(); return $true }
    $false
}

function Get-G11RegValue {
    param([string]$Hive, [string]$Key, [string]$Name)
    $k = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey((Get-G11RegPath -Hive $Hive -Key $Key))
    if (-not $k) { return $null }
    try { $k.GetValue($Name) } finally { $k.Close() }
}

# --- files -------------------------------------------------------------------------------------
function Remove-G11Path {
    param([string]$Path)
    $items = @(Get-Item -Path $Path -Force -ErrorAction SilentlyContinue)
    if (-not $items) { return 0 }
    foreach ($i in $items) {
        $isDir = $i.PSIsContainer
        if ($isDir) { & takeown.exe /F $i.FullName /R /A /D Y 2>&1 | Out-Null } else { & takeown.exe /F $i.FullName /A 2>&1 | Out-Null }
        $icArgs = @($i.FullName, '/grant', "*$($script:AdminsSid):F", '/C', '/Q')
        if ($isDir) { $icArgs += '/T' }
        & icacls.exe @icArgs 2>&1 | Out-Null
        Remove-Item -LiteralPath $i.FullName -Recurse -Force -ErrorAction Stop
    }
    $items.Count
}

# --- ISO -----------------------------------------------------------------------------------------
# The originals download oscdimg.exe from msdl.microsoft.com and run it unchecked. That copy is NOT Authenticode
# signed (v2.56, checked 2026-12-02), so gamer11 never downloads it. Order: -Oscdimg path / ADK copy (both must
# carry a valid Microsoft signature) -> built-in IMAPI2 (part of Windows, nothing downloaded).
function Get-G11Oscdimg {
    param([string]$Path)
    $candidates = @()
    if ($Path) { $candidates += $Path }
    $arch = $env:PROCESSOR_ARCHITECTURE.ToLower()
    $candidates += "${env:ProgramFiles(x86)}\Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\$arch\Oscdimg\oscdimg.exe"
    foreach ($c in $candidates) {
        if (-not (Test-Path -LiteralPath $c)) { continue }
        $sig = Get-AuthenticodeSignature -FilePath $c
        $subject = if ($sig.SignerCertificate) { $sig.SignerCertificate.Subject } else { '' }
        if ($sig.Status -eq 'Valid' -and $subject -match 'O=Microsoft Corporation') { Write-G11Log "Using signed oscdimg: $c"; return $c }
        Write-G11Log "Ignoring $c - not validly signed by Microsoft ($($sig.Status))" Warn
    }
    $null
}

$isoWriterSource = @'
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
public static class G11IsoWriter {
    public static long Write(object comStream, string path) {
        IStream s = (IStream)comStream;
        byte[] buf = new byte[4 * 1024 * 1024];
        IntPtr pRead = Marshal.AllocHGlobal(sizeof(int));
        long total = 0;
        try {
            using (FileStream fs = File.Create(path)) {
                while (true) {
                    s.Read(buf, buf.Length, pRead);
                    int n = Marshal.ReadInt32(pRead);
                    if (n <= 0) break;
                    fs.Write(buf, 0, n);
                    total += n;
                }
            }
        } finally { Marshal.FreeHGlobal(pRead); }
        return total;
    }
}
'@
if (-not ('G11IsoWriter' -as [type])) { Add-Type -TypeDefinition $isoWriterSource -Language CSharp }

function New-G11IsoImapi {
    # UDF 1.02 (no 4 GiB file limit) + El Torito UEFI entry (efisys.bin). UEFI only: IMAPI2's multi-entry
    # BootImageOptionsArray returns E_NOINTERFACE from PowerShell (tested in PS 5.1 STA and PS 7), and Windows 11
    # requires UEFI anyway. Use a signed ADK oscdimg (-Oscdimg) if you need BIOS boot as well.
    param([string]$MediaDir, [string]$IsoPath, [string]$Label = 'GAMER11')
    $fsi = New-Object -ComObject IMAPI2FS.MsftFileSystemImage
    $fsi.ChooseImageDefaultsForMediaType(18)      # BD-R: large enough capacity for > 4.7 GB images
    $fsi.FileSystemsToCreate = 4                  # UDF (IMAPI adds the ISO9660 bridge needed for El Torito)
    $fsi.UDFRevision = 0x102
    $fsi.VolumeName = $Label
    $st = New-Object -ComObject ADODB.Stream
    $st.Open(); $st.Type = 1; $st.LoadFromFile((Join-Path $MediaDir 'efi\microsoft\boot\efisys.bin'))
    $bo = New-Object -ComObject IMAPI2FS.BootOptions
    $bo.AssignBootImage($st); $bo.PlatformId = 0xEF; $bo.Emulation = 0
    $fsi.BootImageOptions = $bo
    $fsi.Root.AddTree($MediaDir, $false)
    $result = $fsi.CreateResultImage()
    [void][G11IsoWriter]::Write($result.ImageStream, $IsoPath)
}

function New-G11Iso {
    param([string]$MediaDir, [string]$IsoPath, [string]$Oscdimg, [string]$Label = 'GAMER11')
    $etfs = Join-Path $MediaDir 'boot\etfsboot.com'
    $efi = Join-Path $MediaDir 'efi\microsoft\boot\efisys.bin'
    foreach ($f in $etfs, $efi) { if (-not (Test-Path -LiteralPath $f)) { throw "Boot file missing: $f" } }
    if (Test-Path -LiteralPath $IsoPath) { Remove-Item -LiteralPath $IsoPath -Force }
    # BIOS + UEFI boot entries, UDF 1.02 so files over 4 GB are allowed inside the ISO.
    $bootdata = "2#p0,e,b$etfs#pEF,e,b$efi"
    Invoke-G11Native $Oscdimg @('-m', '-o', '-u2', '-udfver102', "-l$Label", "-bootdata:$bootdata", $MediaDir, $IsoPath) -Quiet | Out-Null
}

Export-ModuleMember -Function Write-G11Log, Invoke-G11Native, Enable-G11Privileges, Mount-G11Hives, Dismount-G11Hives, Get-G11RegPath, Set-G11RegValue, Remove-G11RegKey, Test-G11RegKey, Get-G11RegValue, Remove-G11Path, Get-G11Oscdimg, New-G11Iso, New-G11IsoImapi, Grant-G11RegKeyAccess
