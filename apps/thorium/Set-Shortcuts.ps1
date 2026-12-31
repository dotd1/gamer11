# Makes the existing Thorium shortcuts start Thorium together with ThoriumFrameless.
# Run with -Undo to point them back at Thorium itself.
param([switch]$Undo)
$ErrorActionPreference = 'Stop'

$thorium = "$env:LOCALAPPDATA\Thorium\Application\thorium.exe"
$helper = "$PSScriptRoot\ThoriumFrameless.exe"
foreach ($file in $thorium, $helper) { if (-not (Test-Path $file)) { throw "Not found: $file" } }

$shell = New-Object -ComObject WScript.Shell
$folders = "$env:APPDATA\Microsoft\Windows\Start Menu", "$env:APPDATA\Microsoft\Internet Explorer\Quick Launch",
    [Environment]::GetFolderPath('Desktop')
foreach ($file in Get-ChildItem $folders -Recurse -Filter *.lnk -ErrorAction SilentlyContinue) {
    $link = $shell.CreateShortcut($file.FullName)
    if ($Undo -and $link.TargetPath -eq $helper) {
        $link.TargetPath = $thorium
        $link.Arguments = $link.Arguments -replace '^--launch ?', ''
    }
    elseif (-not $Undo -and $link.TargetPath -eq $thorium) {
        $link.TargetPath = $helper
        $link.Arguments = "--launch $($link.Arguments)".Trim()
    }
    else { continue }
    $link.IconLocation = "$thorium,0"
    $link.Save()
    $saved = $shell.CreateShortcut($file.FullName)
    "$($file.FullName) -> $($saved.TargetPath) $($saved.Arguments)"
}
