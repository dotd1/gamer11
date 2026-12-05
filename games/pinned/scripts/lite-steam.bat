@(set "0=%~f0" '& set 1=%*) & powershell -nop -c "type -lit $env:0 | out-string | powershell -nop -c -" & exit /b ');.{

" Steam_Minimal_Combined : SmallMode + no friends/shaders/GPU-comp + skip client update check "

## find steam: HKCU SteamPath is often missing, so try several places
$STEAM = @(
  (gp "HKCU:\SOFTWARE\Valve\Steam" -ea 0).SteamPath,
  (gp "HKLM:\SOFTWARE\WOW6432Node\Valve\Steam" -ea 0).InstallPath,
  (gp "HKLM:\SOFTWARE\Valve\Steam" -ea 0).InstallPath,
  "C:\Program Files (x86)\Steam",
  "$env:ProgramFiles\Steam"
) | where { $_ -and (test-path -lit "$_\steam.exe") } | select -first 1
if (-not $STEAM) { write-host " Steam not found! "; sleep 5; return }
$STEAM = (resolve-path -lit $STEAM).Path

## close existing steam so the new launch flags actually take effect
if ((gps -name steamwebhelper -ea 0) -or (gps -name steam -ea 0)) {
  $p = start "$STEAM\Steam.exe" -args '-ifrunning -silent -shutdown +quit now' -PassThru
  [void]$p.WaitForExit(10000)
  $deadline = (get-date).AddSeconds(15)
  while (((gps -name steamwebhelper -ea 0) -or (gps -name steam -ea 0)) -and (get-date) -lt $deadline) {
    kill -name 'steamwebhelper','steam' -force -ea 0; sleep -m 250
  }
}

## vdf helpers
function vdf_parse {
  param([string[]]$vdf, [ref]$line = ([ref]0), [string]$re = '\A\s*("(?<k>[^"]+)"|(?<b>[\{\}]))\s*(?<v>"(?:\\"|[^"])*")?\Z')
  $obj = new-object System.Collections.Specialized.OrderedDictionary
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
function sc-nonew($fn, $txt) { set-content -lit $fn $txt -nonewline -force }
@{'\t'=9; '\n'=10; '\f'=12; '\r'=13; '\"'=34; '\$'=36}.getenumerator() | foreach {set $_.Name $([char]($_.Value)) -force}

## force SmallMode + low-perf library, sign out of friends
$opt = @{LibraryDisableCommunityContent=1; LibraryLowBandwidthMode=1; LibraryLowPerfMode=1; LibraryDisplayIconInGameList=0}
dir "$STEAM\userdata\*\config\localconfig.vdf" -Recurse | foreach {
  $file = $_; $vdf = vdf_parse -vdf (gc $file -force)
  vdf_mkdir $vdf.Item(0) 'Software\Valve\Steam'; vdf_mkdir $vdf.Item(0) 'friends'
  $key = $vdf.Item(0)["Software"]["Valve"]["Steam"]
  $key["SmallMode"] = '"1"'
  foreach ($o in $opt.Keys) { $vdf.Item(0)["$o"] = """$($opt[$o])""" }
  $vdf.Item(0)["friends"]["SignIntoFriends"] = '"0"'
  sc-nonew $file $(vdf_print $vdf)
}

## launch: UI/GPU-light flags + client update-check skipped + minigames deep link
$QUICK = "-silent -quicklogin -forceservice -vrdisable -oldtraymenu -nofriendsui -nochatui -nointro " +
         "-silent-single-instance -skipclearoldlocalcache -nojoy -noshaders -no-dwrite -nodirectcomp " +
         "-cef-disable-gpu -cef-disable-gpu-sandbox -cef-allow-browser-underlay -cef-delaypageload " +
         "-cef-force-occlusion -cef-disable-hang-timeouts -no-shared-textures " +
         "-nobootstrapupdate -skipinitialbootstrap -noverifyfiles -norepairfiles " +
         "+open steam://open/minigameslist"

$wsh = new-object -ComObject WScript.Shell
[void]$wsh.Run("""$STEAM\Steam.exe"" $QUICK", 1, "false")

} #_press_Enter_if_pasted_in_powershell