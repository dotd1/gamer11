@(set "0=%~f0" '& set 1=%*) & powershell -nop -c "type -lit $env:0 | out-string | powershell -nop -c -" & exit /b ');.{

" Steam_lite : SmallMode + no friends/shaders/GPU-comp + skip client update check - based on AveYo's Steam_min 2025.08.23 "

## options (1 = on, 0 = off)
$FriendsSignIn   = 0
$FriendsAnimed   = 0
$ShowGameIcons   = 0
$NoJoystick      = 1
$NoShaders       = 1
$NoGPU           = 1
$SkipUpdateCheck = 1
$OpenPage        = 'steam://open/minigameslist'   # set to '' to skip the deep link

## launch options
$QUICK = "-silent -quicklogin -forceservice -vrdisable -oldtraymenu -nofriendsui -nochatui -nointro -no-dwrite "
$QUICK+= "-silent-single-instance -skipclearoldlocalcache " + ("","-nojoy ")[$NoJoystick -eq 1]
$QUICK+= ("","-noshaders ")[$NoShaders -eq 1]
$QUICK+= ("","-nodirectcomp -cef-disable-gpu -cef-disable-gpu-sandbox -no-shared-textures ")[$NoGPU -eq 1]
$QUICK+= "-cef-allow-browser-underlay -cef-delaypageload -cef-force-occlusion -cef-disable-hang-timeouts -console"
$QUICK+= ("",' -nobootstrapupdate -skipinitialbootstrap -noverifyfiles -norepairfiles')[$SkipUpdateCheck -eq 1]

## find steam: HKCU SteamPath is often missing, so try several places
$STEAM = @(
  (gp "HKCU:\SOFTWARE\Valve\Steam" -ea 0).SteamPath,
  (gp "HKLM:\SOFTWARE\WOW6432Node\Valve\Steam" -ea 0).InstallPath,
  (gp "HKLM:\SOFTWARE\Valve\Steam" -ea 0).InstallPath,
  "C:\Program Files (x86)\Steam",
  "$env:ProgramFiles\Steam"
) | where { $_ -and (test-path -lit "$_\steam.exe") } | select -first 1
if (-not $STEAM -or -not (test-path -lit "$STEAM\steamapps\libraryfolders.vdf")) {
  write-host " Steam not found! " -fore Black -back Yellow; sleep 7; return
}
$STEAM = (resolve-path -lit $STEAM).Path

## close steam gracefully if already running, then force close if needed (with timeouts)
$focus = $false
if (((gp "HKCU:\Software\Valve\Steam\ActiveProcess" -ea 0).pid -gt 0) -or (gps -name steamwebhelper -ea 0) -or (gps -name steam -ea 0)) {
  $p = start "$STEAM\Steam.exe" -args '-ifrunning -silent -shutdown +quit now' -PassThru
  [void]$p.WaitForExit(10000); $focus = $true
}
$deadline = (get-date).AddSeconds(15)
while (((gps -name steamwebhelper -ea 0) -or (gps -name steam -ea 0)) -and (get-date) -lt $deadline) {
  kill -name 'steamwebhelper','steam' -force -ea 0; del "$STEAM\.crash" -force -ea 0; $focus = $true; sleep -m 250
}
if ((gps -name steamwebhelper -ea 0) -or (gps -name steam -ea 0)) {
  write-host " Steam is still running, new options may not apply " -fore Black -back Yellow
}
if ($focus) { $QUICK+= " -foreground" }

## vdf helpers
function vdf_parse {
  param([string[]]$vdf, [ref]$line = ([ref]0), [string]$re = '\A\s*("(?<k>[^"]+)"|(?<b>[\{\}]))\s*(?<v>"(?:\\"|[^"])*")?\Z')
  $obj = new-object System.Collections.Specialized.OrderedDictionary # ps 3.0: [ordered]@{}
  while ($line.Value -lt $vdf.count) {
    if ($vdf[$line.Value] -match $re) {
      if ($matches.k) { $key = $matches.k }
      if ($matches.v) { $obj[$key] = $matches.v }
      elseif ($matches.b -eq '{') { $line.Value++; $obj[$key] = vdf_parse -vdf $vdf -line $line }
      elseif ($matches.b -eq '}') { break }
    }
    $line.Value++
  }
  return $obj
}
function vdf_print {
  param($vdf, [ref]$indent = ([ref]0))
  if ($vdf -isnot [System.Collections.Specialized.OrderedDictionary]) {return}
  foreach ($key in $vdf.Keys) {
    if ($vdf[$key] -is [System.Collections.Specialized.OrderedDictionary]) {
      $tabs = "${\t}" * $indent.Value
      write-output "$tabs""$key""${\n}$tabs{${\n}"
      $indent.Value++; vdf_print -vdf $vdf[$key] -indent $indent; $indent.Value--
      write-output "$tabs}${\n}"
    } else {
      $tabs = "${\t}" * $indent.Value
      write-output "$tabs""$key""${\t}${\t}$($vdf[$key])${\n}"
    }
  }
}
function vdf_mkdir {
  param($vdf, [string]$path = ''); $s = $path.split('\',2); $key = $s[0]; $recurse = $s[1]
  if ($key -and $vdf.Keys -notcontains $key) { $vdf[$key] = new-object System.Collections.Specialized.OrderedDictionary }
  if ($recurse) { vdf_mkdir $vdf[$key] $recurse }
}
function sc-nonew($fn, $txt) {
  if ((Get-Command set-content).Parameters['nonewline']) { set-content -lit $fn $txt -nonewline -force }
  else { [IO.File]::WriteAllText($fn, $txt -join [char]10) } # ps2.0
}
@{'\t'=9; '\n'=10; '\f'=12; '\r'=13; '\"'=34; '\$'=36}.getenumerator() | foreach {set $_.Name $([char]($_.Value)) -force}

## start in the Library window and set friendsui performance options
dir "$STEAM\userdata\*\7\remote\sharedconfig.vdf" -Recurse | foreach {
  $file = $_; $write = $false; $vdf = vdf_parse -vdf (gc $file -force)
  if ($vdf.count -eq 0) { $vdf = vdf_parse @('"UserRoamingConfigStore"','{','}') }
  vdf_mkdir $vdf.Item(0) 'Software\Valve\Steam\FriendsUI'
  $key = $vdf.Item(0)["Software"]["Valve"]["Steam"]
  if ($key["SteamDefaultDialog"] -ne '"#app_games"') { $key["SteamDefaultDialog"] = '"#app_games"'; $write = $true }
  $ui = $key["FriendsUI"]["FriendsUIJSON"]; if ($ui -notlike '*{*') { $ui = '' }
  if ($FriendsSignIn -eq 0 -and ($ui -like '*bSignIntoFriends\":true*' -or $ui -like '*PersonaNotifications\":1*') ) {
    $ui = $ui.Replace('bSignIntoFriends\":true','bSignIntoFriends\":false')
    $ui = $ui.Replace('PersonaNotifications\":1','PersonaNotifications\":0'); $write = $true
  }
  if ($FriendsAnimed -eq 0 -and ($ui -like '*bAnimatedAvatars\":true*' -or $ui -like '*bDisableRoomEffects\":false*') ) {
    $ui = $ui.Replace('bAnimatedAvatars\":true','bAnimatedAvatars\":false')
    $ui = $ui.Replace('bDisableRoomEffects\":false','bDisableRoomEffects\":true'); $write = $true
  }
  $key["FriendsUI"]["FriendsUIJSON"] = $ui; if ($write) { sc-nonew $file $(vdf_print $vdf); write-output " $file " }
}

## force SmallMode + low-perf library, sign out of friends
$opt = @{LibraryDisableCommunityContent=1; LibraryLowBandwidthMode=1; LibraryLowPerfMode=1; LibraryDisplayIconInGameList=0}
if ($ShowGameIcons -eq 1) {$opt.LibraryDisplayIconInGameList = 1}
dir "$STEAM\userdata\*\config\localconfig.vdf" -Recurse | foreach {
  $file = $_; $write = $false; $vdf = vdf_parse -vdf (gc $file -force)
  if ($vdf.count -eq 0) { $vdf = vdf_parse @('"UserLocalConfigStore"','{','}') }
  vdf_mkdir $vdf.Item(0) 'Software\Valve\Steam'; vdf_mkdir $vdf.Item(0) 'friends'
  $key = $vdf.Item(0)["Software"]["Valve"]["Steam"]
  if ($key["SmallMode"] -ne '"1"') { $key["SmallMode"] = '"1"'; $write = $true }
  foreach ($o in $opt.Keys) { if ($vdf.Item(0)["$o"] -ne """$($opt[$o])""") {
    $vdf.Item(0)["$o"] = """$($opt[$o])"""; $write = $true
  }}
  if ($FriendsSignIn -eq 0) {
    $key = $vdf.Item(0)["friends"]
    if ($key["SignIntoFriends"] -ne '"0"') { $key["SignIntoFriends"] = '"0"'; $write = $true }
  }
  if ($write) { sc-nonew $file $(vdf_print $vdf); write-output " $file " }
}

## save a copy to the steam folder if pasted directly into powershell or content does not match
$file = "$STEAM\steam_lite.ps1"; $file_lines = if (test-path -lit $file) {(gc -lit $file) -ne ''} else {'file'}
$env0 = if ($env:0 -and (test-path -lit $env:0)) {gc -lit $env:0} else {'env0'} ; $env0_lines = $env0 -ne ''
$text = "@(set ""0=%~f0"" '${0=%~f0}');.{$($MyInvocation.MyCommand.Definition)} #_press_Enter_if_pasted_in_powershell"
$text = $text -split '\r?\n'; $text_lines = $text -ne ''
if (diff $text_lines $env0_lines) { if (diff $file_lines $text_lines) { $text | set-content -force $file} }
else { if (diff $file_lines $env0_lines) {$env0 | set-content -force $file} }

## refresh Steam_lite desktop shortcut
$wsh = new-object -ComObject WScript.Shell
$lnk = $wsh.CreateShortcut("$([Environment]::GetFolderPath('Desktop'))\Steam_lite.lnk")
$lnk.Description = "$STEAM\steam.exe"; $lnk.IconLocation = "$STEAM\steam.exe,0"; $lnk.WindowStyle = 7
$lnk.TargetPath  = "powershell"; $lnk.Arguments = "-nop -nol -ep remotesigned -file ""$STEAM\steam_lite.ps1"""
$lnk.Save(); $lnk = $null

## launch (the +open deep link must come last)
if ($OpenPage) { $QUICK+= " +open $OpenPage" }
[void]$wsh.Run("""$STEAM\Steam.exe"" $QUICK", 1, "false"); $wsh = $null

} #_press_Enter_if_pasted_in_powershell
