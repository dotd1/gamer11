# Backup-Configs.ps1 - copy this PC's game and app settings into the repo (public) and D:\gamer11-private (private).
# Safe to run again: it overwrites the copies with the current files. Run it right before reinstalling Windows.
#
#   repo  games\    CS2, Deadlock, Fortnite video settings, KovaaK's + AimMod settings and results, pinned taskbar items
#   repo  apps\     OBS (stream key and websocket password blanked), Equalizer APO, Zed, mpv, Vain Tools
#   repo  postinstall\power\, postinstall\rtss\   power plan and RivaTuner profiles (post-install applies them)
#   D:\gamer11-private   real secrets (OBS stream key, AimMod upload token) and anything too big for git
#                        (AimMod database, KovaaK's replays, Deadlock mods)
#
# The repo is public: everything written under the repo goes through Protect-G11Secret or is plain settings.
param(
    [string]$Private = 'D:\gamer11-private'
)
$ErrorActionPreference = 'Stop'
$repo = $PSScriptRoot
$steam = 'C:\Program Files (x86)\Steam'

function Copy-G11 {
    # Copy a file or a folder's contents. Missing sources are reported, not fatal.
    param([string]$From, [string]$To, [string[]]$Include = @('*'), [string[]]$Exclude = @())
    if (-not (Test-Path -LiteralPath $From)) { Write-Warning "missing: $From"; return }
    if ((Get-Item -LiteralPath $From).PSIsContainer) {
        New-Item -ItemType Directory -Force -Path $To | Out-Null
        Get-ChildItem -LiteralPath $From -Recurse -File -Force | Where-Object {
            $n = $_.Name
            ($Include | Where-Object { $n -like $_ }) -and -not ($Exclude | Where-Object { $n -like $_ })
        } | ForEach-Object {
            $dest = Join-Path $To $_.FullName.Substring($From.TrimEnd('\').Length + 1)
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
            Copy-Item -LiteralPath $_.FullName -Destination $dest -Force
        }
    } else {
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $To) | Out-Null
        Copy-Item -LiteralPath $From -Destination $To -Force
        (Get-Item -LiteralPath $To).IsReadOnly = $false   # e.g. Fortnite's GameUserSettings.ini is kept read-only
    }
    "  $From"
}

# Blank the value of every JSON string property whose name looks like a secret. Formatting is kept.
function Protect-G11Secret([string]$Path, [string]$NamePattern = '(?i)token|secret|password|passwd|api_?key|stream_?key|^key$') {
    $text = [IO.File]::ReadAllText($Path)
    $re = [regex]'"(?<n>[^"]+)"(?<sep>\s*:\s*)"(?<v>(?:\\.|[^"\\])*)"'
    $new = $re.Replace($text, {
        param($m)
        if ($m.Groups['n'].Value -match $NamePattern -and $m.Groups['v'].Value) { '"{0}"{1}""' -f $m.Groups['n'].Value, $m.Groups['sep'].Value }
        else { $m.Value }
    })
    [IO.File]::WriteAllText($Path, $new, (New-Object System.Text.UTF8Encoding($false)))
}

function Write-G11Text([string]$Path, [string]$Text) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
    [IO.File]::WriteAllText($Path, $Text.Replace("`r`n", "`n").Replace("`n", "`r`n"), (New-Object System.Text.UTF8Encoding($false)))
}

# Steam launch options of one game, read from the Steam account's localconfig.vdf.
function Get-G11LaunchOptions([string]$AppId) {
    foreach ($vdf in Get-ChildItem "$steam\userdata\*\config\localconfig.vdf" -ErrorAction SilentlyContinue) {
        $lines = [IO.File]::ReadAllLines($vdf.FullName)
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match "^\s*`"$AppId`"\s*$") {
                $depth = 0
                for ($j = $i + 1; $j -lt $lines.Count; $j++) {
                    if ($lines[$j] -match '^\s*\{\s*$') { $depth++ } elseif ($lines[$j] -match '^\s*\}\s*$') { $depth--; if ($depth -le 0) { break } }
                    elseif ($depth -eq 1 -and $lines[$j] -match '^\s*"LaunchOptions"\s*"(.*)"\s*$') { return $Matches[1] }
                }
            }
        }
    }
    $null
}

Write-Host "repo:    $repo"
Write-Host "private: $Private"

# ---------------------------------------------------------------- power plan (post-install imports + activates it)
Write-Host 'power plan'
Copy-G11 "$env:USERPROFILE\Documents\Kirby PowerPlan v1.4.pow" "$repo\postinstall\power\Kirby-PowerPlan-v1.4.pow"

# ---------------------------------------------------------------- RivaTuner (post-install restores these)
Write-Host 'RivaTuner'
Copy-G11 "${env:ProgramFiles(x86)}\RivaTuner Statistics Server\Profiles" "$repo\postinstall\rtss\Profiles"

# ---------------------------------------------------------------- CS2
Write-Host 'CS2'
$cs2 = "$steam\steamapps\common\Counter-Strike Global Offensive\game\csgo\cfg"
foreach ($f in 'autoexec.cfg', 'ewu.cfg', 'shoot.cfg', '+jump.cfg', '-jump.cfg', 'soundques.cfg') { Copy-G11 "$cs2\$f" "$repo\games\cs2\cfg\$f" }
$lo = Get-G11LaunchOptions 730
if ($lo) { Write-G11Text "$repo\games\cs2\launch-options.txt" "$lo`n" }

# ---------------------------------------------------------------- Deadlock
Write-Host 'Deadlock'
$dl = "$steam\steamapps\common\Deadlock\game\citadel"
Copy-G11 "$dl\gameinfo.gi" "$repo\games\deadlock\gameinfo.gi"
$lo = Get-G11LaunchOptions 1422450
if ($lo) { Write-G11Text "$repo\games\deadlock\launch-options.txt" "$lo`n" }
if (Test-Path -LiteralPath "$dl\addons") {
    Copy-G11 "$dl\addons\complock_mods.txt" "$repo\games\deadlock\addons\complock_mods.txt"
    $list = Get-ChildItem -LiteralPath "$dl\addons" -Recurse -File -Force | Where-Object Name -ne 'complock_mods.txt' | Sort-Object FullName |
        ForEach-Object { '{0,12:N0}  {1}' -f $_.Length, $_.FullName.Substring($dl.Length + 1) }
    Write-G11Text "$repo\games\deadlock\addons\files.txt" ("# Deadlock addons on this PC (the .vpk files themselves are in $Private\games\deadlock\addons)`n" + ($list -join "`n") + "`n")
    Copy-G11 "$dl\addons" "$Private\games\deadlock\addons"
}

# ---------------------------------------------------------------- KovaaK's + AimMod
Write-Host "KovaaK's"
$kv = "$steam\steamapps\common\FPSAimTrainer\FPSAimTrainer"
Copy-G11 "$kv\Saved\SaveGames" "$repo\games\kovaaks\settings\SaveGames"
Copy-G11 "$env:LOCALAPPDATA\FPSAimTrainer\Saved\Config\WindowsNoEditor" "$repo\games\kovaaks\settings\WindowsNoEditor" -Include 'Engine.ini', 'GameUserSettings.ini', 'Input.ini', 'Palette.ini'
Copy-G11 "$kv\crosshairs" "$repo\games\kovaaks\crosshairs"
Copy-G11 "$kv\stats" "$repo\games\kovaaks\stats"
Copy-G11 "$kv\sounds" "$Private\games\kovaaks\sounds"

Write-Host 'AimMod'
$am = "$env:APPDATA\com.verycrunchy.kovaaks"
Copy-G11 "$am\settings.json" "$repo\games\kovaaks\aimmod\settings.json"
Protect-G11Secret "$repo\games\kovaaks\aimmod\settings.json"
Copy-G11 "$am\settings.json" "$Private\games\kovaaks\aimmod\settings.json"          # with the hub upload token
Copy-G11 "$env:LOCALAPPDATA\AimMod\KovaaksNative" "$repo\games\kovaaks\aimmod\KovaaksNative" -Include '*.json' -Exclude 'hub-cache.json', 'steam-last-lobby.json'
foreach ($d in 'practice-cache', 'steam-avatars', 'updates') { Remove-Item -LiteralPath "$repo\games\kovaaks\aimmod\KovaaksNative\$d" -Recurse -Force -ErrorAction SilentlyContinue }
Protect-G11Secret "$repo\games\kovaaks\aimmod\KovaaksNative\obs-binding.json"         # OBS link token
Copy-G11 "$env:LOCALAPPDATA\AimMod\KovaaksNative\obs-binding.json" "$Private\games\kovaaks\aimmod\KovaaksNative\obs-binding.json"
Copy-G11 "$env:LOCALAPPDATA\AimMod\ue4ss\UE4SS-settings.ini" "$repo\games\kovaaks\aimmod\UE4SS-settings.ini"
# The results database is >1 GB. Copy it only while AimMod is closed, so the copy is consistent.
if (Get-Process aimmod, AimMod -ErrorAction SilentlyContinue) { Write-Warning 'AimMod is running: close it and run again to back up stats.sqlite3' }
else { Copy-G11 "$am\stats.sqlite3" "$Private\games\kovaaks\aimmod\stats.sqlite3" }
Copy-G11 "$am\replays" "$Private\games\kovaaks\aimmod\replays"

# ---------------------------------------------------------------- Fortnite (video settings)
Write-Host 'Fortnite'
$fn = "$env:LOCALAPPDATA\FortniteGame\Saved\Config\WindowsClient"
foreach ($f in 'GameUserSettings.ini', 'Engine.ini') { Copy-G11 "$fn\$f" "$repo\games\fortnite\WindowsClient\$f" }
# GameUserSettings.ini names the Epic account: blank it here, keep the real file on D:
$gus = "$repo\games\fortnite\WindowsClient\GameUserSettings.ini"
if (Test-Path -LiteralPath $gus) {
    $text = [IO.File]::ReadAllText($gus) -replace '(?m)^((?:EulaAcceptedUserId|RecentSessionsAccountId)=).*$', '$1'
    [IO.File]::WriteAllText($gus, $text, (New-Object System.Text.UTF8Encoding($false)))
}
Copy-G11 "$fn\GameUserSettings.ini" "$Private\games\fortnite\WindowsClient\GameUserSettings.ini"
Copy-G11 "$env:LOCALAPPDATA\FortniteGame\Saved\Config\ClientSettings.Sav" "$Private\games\fortnite\ClientSettings.Sav"   # binds etc., binary, tied to the account

# ---------------------------------------------------------------- pinned taskbar items
Write-Host 'pinned'
$pin = "$env:USERPROFILE\Desktop\pinned"
Copy-G11 $pin "$repo\games\pinned\shortcuts" -Exclude 'desktop.ini'
Copy-G11 'D:\reschange' "$repo\games\pinned\shortcuts\reschange-targets" -Include '*.lnk'
foreach ($f in 'D:\blit\Kill_Steam_Entirely.bat', 'D:\blit\Kill_Steam_WebHelper.bat', 'D:\blit\lite-steam.bat', 'D:\short\niche\d1dash.bat') {
    Copy-G11 $f "$repo\games\pinned\scripts\$(Split-Path -Leaf $f)"
}
$sh = New-Object -ComObject WScript.Shell
$rows = Get-ChildItem -LiteralPath $pin -Recurse -File -Force | Where-Object Extension -in '.lnk', '.url' | Sort-Object Name | ForEach-Object {
    if ($_.Extension -eq '.lnk') { $l = $sh.CreateShortcut($_.FullName); "| $($_.Name) | ``$($l.TargetPath)`` $($l.Arguments) |" }
    else { "| $($_.Name) | ``$(((Get-Content -LiteralPath $_.FullName) -match '^URL=') -replace '^URL=')`` |" }
}
Write-G11Text "$repo\games\pinned\targets.md" ("# Pinned items and what they open`n`nThe .lnk files point at these paths. Targets on C: are gone after a reinstall until the program is installed or rebuilt again.`n`n| Shortcut | Opens |`n| --- | --- |`n" + ($rows -join "`n") + "`n")

# ---------------------------------------------------------------- OBS
Write-Host 'OBS'
$obs = "$env:APPDATA\obs-studio"
Copy-G11 "$obs\global.ini" "$repo\apps\obs\global.ini"
Copy-G11 "$obs\user.ini" "$repo\apps\obs\user.ini"
Copy-G11 "$obs\basic\scenes" "$repo\apps\obs\basic\scenes" -Include '*.json'
Copy-G11 "$obs\basic\profiles" "$repo\apps\obs\basic\profiles"
Copy-G11 "$obs\plugin_config\obs-websocket\config.json" "$repo\apps\obs\plugin_config\obs-websocket\config.json"
Get-ChildItem "$repo\apps\obs\basic\profiles" -Recurse -Filter service.json | ForEach-Object { Protect-G11Secret $_.FullName }
Protect-G11Secret "$repo\apps\obs\plugin_config\obs-websocket\config.json"
# The real ones (stream key, websocket password) only go to D:
Copy-G11 "$obs\basic\profiles" "$Private\apps\obs\basic\profiles" -Include 'service.json'
Copy-G11 "$obs\plugin_config\obs-websocket\config.json" "$Private\apps\obs\plugin_config\obs-websocket\config.json"

# ---------------------------------------------------------------- Equalizer APO
Write-Host 'Equalizer APO'
Copy-G11 "$env:ProgramFiles\EqualizerAPO\config\config.txt" "$repo\apps\equalizerapo\config\config.txt"

# ---------------------------------------------------------------- Zed, mpv, Vain Tools
Write-Host 'Zed, mpv, Vain Tools'
foreach ($f in 'settings.json', 'keymap.json', 'tasks.json', 'AGENTS.md') { Copy-G11 "$env:APPDATA\Zed\$f" "$repo\apps\zed\$f" }
Copy-G11 "$env:APPDATA\mpv" "$repo\apps\mpv"
Copy-G11 "$env:APPDATA\VainTools" "$repo\apps\vaintools"

Write-Host 'done. Check "git status" and "git diff" before committing.'
