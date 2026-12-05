# Gaming toggle + evidence-backed performance settings.
# Deliberately untouched (docs show Win11 defaults already favour games): Game Mode, HAGS (set in 45-vain-picks),
# fullscreen optimizations (FSO), Win32PrioritySeparation, MMCSS, timer/kernel/DWM/DXG values, svchost splitting.
@{
Registry = @(
    # --- Gaming ON: keep Game Bar + Game Mode, turn off background "record what happened" capture only.
    @{ Id='game.histcapture';     Hive='NTUSER'; Key='Software\Microsoft\Windows\CurrentVersion\GameDVR'; Name='HistoricalCaptureEnabled'; Type='DWord'; Data=0; When=@{ Gaming='On' }; Source='privacy/disable-xbox-game-bar.md' }
    @{ Id='game.gamemode';        Hive='NTUSER'; Key='Software\Microsoft\GameBar'; Name='AutoGameModeEnabled'; Type='DWord'; Data=1; When=@{ Gaming='On' }; Source='system/game-mode.md (both this and AllowAutoGameMode must be 1 or absent)' }
    @{ Id='game.startuptips';     Hive='NTUSER'; Key='Software\Microsoft\GameBar'; Name='ShowStartupPanel'; Type='DWord'; Data=0; When=@{ Gaming='On' }; Source='privacy/disable-xbox-game-bar.md' }

    # --- Gaming OFF: Game DVR / Game Bar recording off by policy.
    @{ Id='nogame.gamedvr';       Hive='SOFTWARE'; Key='Policies\Microsoft\Windows\GameDVR'; Name='AllowGameDVR'; Type='DWord'; Data=0; When=@{ Gaming='Off' }; Source='privacy/disable-xbox-game-bar.md' }
    @{ Id='nogame.appcapture';    Hive='NTUSER';   Key='Software\Microsoft\Windows\CurrentVersion\GameDVR'; Name='AppCaptureEnabled'; Type='DWord'; Data=0; When=@{ Gaming='Off' }; Source='privacy/disable-xbox-game-bar.md' }

    # --- Hibernation + Fast Startup off on desktops (power/disable-hibernation.md). Also powercfg /h off at specialize.
    @{ Id='pwr.hibernate';        Hive='SYSTEM'; Key='CurrentControlSet\Control\Power'; Name='HibernateEnabled'; Type='DWord'; Data=0; When=@{ Power='Desktop' }; Source='power/disable-hibernation.md' }
    @{ Id='pwr.hibernatedefault'; Hive='SYSTEM'; Key='CurrentControlSet\Control\Power'; Name='HibernateEnabledDefault'; Type='DWord'; Data=0; When=@{ Power='Desktop' }; Source='power/disable-hibernation.md' }
    @{ Id='pwr.hiberboot';        Hive='SYSTEM'; Key='CurrentControlSet\Control\Session Manager\Power'; Name='HiberbootEnabled'; Type='DWord'; Data=0; When=@{ Power='Desktop' }; Source='power/disable-hibernation.md (Disable Hiberboot)' }

    # --- Reserved storage off: gives back ~7 GB, Windows Update still works (it reserves on demand).
    @{ Id='sys.reservedstorage';  Hive='SOFTWARE'; Key='Microsoft\Windows\CurrentVersion\ReserveManager'; Name='ShippedWithReserves'; Type='DWord'; Data=0; Source='tiny11maker.ps1' }
)

Services = @(
    # --- Gaming OFF: Xbox Live services can go (controllers keep working: xboxgip/XboxGipSvc are left alone).
    @{ Id='nogame.xblauth';       Name='XblAuthManager'; Start=4; When=@{ Gaming='Off' }; Source='system/disable-services-drivers.md (Xbox)' }
    @{ Id='nogame.xblsave';       Name='XblGameSave';    Start=4; When=@{ Gaming='Off' }; Source='system/disable-services-drivers.md (Xbox)' }
    @{ Id='nogame.xboxnet';       Name='XboxNetApiSvc';  Start=4; When=@{ Gaming='Off' }; Source='system/disable-services-drivers.md (Xbox)' }
)

Specialize = @(
    # Runs as SYSTEM during setup (specialize pass).
    @{ Id='pwr.plan.desktop'; When=@{ Power='Desktop' }; Source='power/power-plan.md'
       Note='clone Ultimate Performance as "gamer11 Performance": core parking off, USB selective suspend off, PCIe ASPM off, no sleep/disk-off'
       Script=@'
$g = '6f8d1e2a-7c3b-4e51-9a0d-11f0c0ffee11'
powercfg /duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61 $g | Out-Null
if ($LASTEXITCODE -ne 0) { powercfg /duplicatescheme 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c $g | Out-Null }
powercfg /changename $g "gamer11 Performance" "Ultimate Performance clone tuned for gaming desktops" | Out-Null
powercfg /setacvalueindex $g 54533251-82be-4824-96c1-47b60b740d00 0cc5b647-c1df-4637-891a-dec35c318583 100
powercfg /setacvalueindex $g 2a737441-1930-4402-8d77-b2bebba308a3 48e6b7a6-50f5-4782-a5d4-53bb8f07e226 0
powercfg /setacvalueindex $g 501a4d13-42af-4429-9fd1-a8218c268e20 ee12f906-d277-404b-b6da-e5fa1a576df5 0
powercfg /setacvalueindex $g 0012ee47-9041-4b5d-9b77-535fba8b1442 6738e2c4-e8a5-4a42-b16a-e040e769756e 0
powercfg /setacvalueindex $g 238c9fa8-0aad-41ed-83f4-97be242c8f20 29f6c1db-86da-48c5-9fdb-f2b67b1f44da 0
powercfg /setactive $g
'@ }
    @{ Id='pwr.hibernate.off'; When=@{ Power='Desktop' }; Source='power/disable-hibernation.md'; Note='powercfg /h off (also disables Fast Startup)'
       Script='powercfg /hibernate off' }
)

FirstLogon = @(
    # Runs once, elevated, at the first sign-in of the account created during OOBE.
    @{ Id='pwr.nic'; When=@{ Power='Desktop' }; Source='power/disable-nic-power-savings.md'; Note='turn off NIC power management on physical adapters'
       Script='Get-NetAdapter -Physical -ErrorAction SilentlyContinue | ForEach-Object { Disable-NetAdapterPowerManagement -Name $_.Name -NoRestart -ErrorAction SilentlyContinue }' }
    @{ Id='game.gamingservices'; When=@{ Gaming='On' }; Source='plan section 3'; Note='best effort: install Gaming Services + Xbox app from the Store via winget when online (the Xbox app would also install it on first launch)'
       Script=@'
$winget = $null
for ($i = 0; $i -lt 30 -and -not $winget; $i++) {
    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $winget) { Start-Sleep -Seconds 10 }
}
if (-not $winget) { 'winget not available yet; Gaming Services will be installed by the Xbox app on first launch.'; return }
if (-not (Test-Connection -ComputerName storeedgefd.dsx.mp.microsoft.com -Count 1 -Quiet -ErrorAction SilentlyContinue)) { 'offline; skipping Store installs'; return }
foreach ($id in '9MWPM2CQNLHN', '9MV0B5HZVK9Z') {   # Gaming Services, Xbox app
    winget install --id $id --source msstore --accept-package-agreements --accept-source-agreements --silent --disable-interactivity
}
'@ }
)
}
