# Installs solo mode: light-shell and mini-launcher, each from its own repo, plus the desktop shortcuts.
# Safe to run again. Nothing starts with Windows, and no Windows setting is changed.
param(
    [string]$Folder = "$env:LOCALAPPDATA\Programs",
    [string]$Shortcuts = [Environment]::GetFolderPath('Desktop'),
    [string]$From            # use programs already on this PC (a folder with both .exe files) instead of downloading
)
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$tools = @(
    @{ Name = 'light-shell';   Version = 'v0.1.0'; Sha256 = '20CFDC2334A92FED04D11938AA82DEFD211F2DD2E4574EBE0AB0A92D9A7CBC2A' }
    @{ Name = 'mini-launcher'; Version = 'v0.1.0'; Sha256 = '7B8F11F10E18A104BB3FB1209BEB364BA7F6361D140B712E7B047AE4A905AEDA' }
)
if (-not (Test-Path -LiteralPath "$env:ProgramFiles\topbar\topbar.exe")) {
    throw 'Solo mode needs WinRust, and it is not installed. Get it from https://github.com/HuhDept/WinRust and run this again.'
}
$temp = Join-Path ([IO.Path]::GetTempPath()) "solo-mode-$PID"
New-Item -ItemType Directory -Force $temp | Out-Null
try {
    # Get and check both before touching anything.
    foreach ($t in $tools) {
        $file = "$temp\$($t.Name).exe"
        if ($From) { Copy-Item -LiteralPath "$From\$($t.Name).exe" $file }
        else { Invoke-WebRequest -UseBasicParsing "https://github.com/dotd1/$($t.Name)/releases/download/$($t.Version)/$($t.Name).exe" -OutFile $file }
        if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $t.Sha256) { throw "$($t.Name).exe is not the expected file, so nothing was installed." }
    }
    foreach ($t in $tools) {
        $exe = "$Folder\$($t.Name)\$($t.Name).exe"
        if (Get-Process $t.Name -ErrorAction SilentlyContinue | Where-Object Path -eq $exe) { throw 'Light or solo mode is on. Switch to normal mode first, then run this again.' }
    }
    foreach ($t in $tools) {
        New-Item -ItemType Directory -Force "$Folder\$($t.Name)" | Out-Null
        Copy-Item -LiteralPath "$temp\$($t.Name).exe" "$Folder\$($t.Name)\$($t.Name).exe" -Force
    }
}
finally { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }

$shell = New-Object -ComObject WScript.Shell
$light = "$Folder\light-shell\light-shell.exe"; $launcher = "$Folder\mini-launcher\mini-launcher.exe"
foreach ($s in @(
        @('Solo mode (gaming)',  $light,    'solo', 100, 'Closes the taskbar and desktop; Alt+Space opens the launcher'),
        @('Light mode (gaming)', $light,    'on',   101, 'Keeps the taskbar, uses less memory'),
        @('Normal mode',         $light,    'off',  104, 'Brings the taskbar and desktop back'),
        @('App launcher',        $launcher, '',     168, 'Small app launcher on Alt+Space'))) {
    $l = $shell.CreateShortcut("$Shortcuts\$($s[0]).lnk")
    $l.TargetPath = $s[1]; $l.Arguments = $s[2]; $l.WorkingDirectory = Split-Path $s[1]
    $l.IconLocation = "$env:SystemRoot\System32\imageres.dll,$($s[3])"; $l.Description = $s[4]; $l.Save()
}
Write-Host "`nSolo mode is installed. Start it with the 'Solo mode (gaming)' shortcut." -ForegroundColor Green
Write-Host 'To go back: press Alt+Space, type "normal mode", press Enter.'