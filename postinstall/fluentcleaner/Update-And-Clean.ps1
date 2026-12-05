# Daily FluentCleaner run: update the cleaning databases, then clean the saved selection.
# Started by the "FluentCleaner AutoClean" scheduled task (gamer11 post-install step pi.fluentcleaner).
# Lives next to FluentCleaner.Classic.exe. A download that fails or looks wrong keeps the old database,
# and the clean still runs. Logs: %AppData%\FluentCleaner\update.log (this script) and auto.log (FluentCleaner).
param(
    [string]$Dir = $PSScriptRoot,     # FluentCleaner Classic folder
    [string[]]$ExtraFolders = @()     # other FluentCleaner folders to keep in step (e.g. the Modern edition)
)
$ErrorActionPreference = 'Stop'
$logDir = Join-Path $env:APPDATA 'FluentCleaner'
New-Item -ItemType Directory -Force -Path $logDir | Out-Null
$log = Join-Path $logDir 'update.log'
function Write-Log($msg) { Add-Content -Path $log -Value ("[{0:yyyy-MM-dd HH:mm}] {1}" -f (Get-Date), $msg) }

# The same sources FluentCleaner's own Update buttons use. A database is only updated in a folder that already
# has it: Classic ships Winapp2 only, so Winapp3 (whole-drive rules) is never added to it by this script.
$databases = @(
    @{ Name = 'Winapp2.ini'; MinEntries = 3000; Url = 'https://raw.githubusercontent.com/builtbybel/FluentCleaner/master/Winapp2.ini' },
    @{ Name = 'Winapp3.ini'; MinEntries = 500;  Url = 'https://raw.githubusercontent.com/MoscaDotTo/Winapp2/master/Winapp3/Winapp3.ini' }
)
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$folders = @($Dir) + $ExtraFolders | Where-Object { $_ -and (Test-Path -LiteralPath $_) }
foreach ($db in $databases) {
    $targets = @($folders | ForEach-Object { Join-Path $_ $db.Name } | Where-Object { Test-Path -LiteralPath $_ })
    if (-not $targets) { continue }
    $tmp = Join-Path $env:TEMP ('fc-' + $db.Name)
    try {
        Invoke-WebRequest -Uri $db.Url -OutFile $tmp -UseBasicParsing -TimeoutSec 60
        $entries = (Select-String -Path $tmp -Pattern '^\[.+\]\s*$').Count
        if ($entries -lt $db.MinEntries) { throw "only $entries entries, expected at least $($db.MinEntries)" }
        foreach ($t in $targets) { Copy-Item -LiteralPath $tmp -Destination $t -Force }
        Write-Log "$($db.Name) updated ($entries entries)"
    } catch {
        Write-Log "$($db.Name) NOT updated, keeping the old one: $($_.Exception.Message)"
    } finally {
        Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue
    }
}

$p = Start-Process -FilePath (Join-Path $Dir 'FluentCleaner.Classic.exe') -ArgumentList '--clean' -WorkingDirectory $Dir -Wait -PassThru
Write-Log "Clean finished, exit code $($p.ExitCode) (details in auto.log)"
