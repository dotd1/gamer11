@echo off
rem Launch Epic Games Launcher using the fixed-version WebView2 runtime from AimMod

if exist "%LOCALAPPDATA%\AimMod\webview2-fixed\msedgewebview2.exe" set "WEBVIEW2_BROWSER_EXECUTABLE_FOLDER=%LOCALAPPDATA%\AimMod\webview2-fixed"

rem Don't restart the launcher in the middle of a game
tasklist | find /i "FortniteClient-Win64-Shipping" >nul && (
    echo Fortnite is running - not restarting the launcher.
    goto :eof
)

rem Close any running Epic instance so it picks up the WebView2 override
taskkill /f /im EpicGamesLauncher.exe >nul 2>&1
taskkill /f /im EpicWebHelper.exe >nul 2>&1

rem Start NoEpicWebHelper (freezes the launcher's WebView2 UI while Fortnite runs; only one copy ever runs)
start "" "C:\Tools\NoEpicWebHelper\NoEpicWebHelper.exe"

start "" "C:\Program Files\Epic Games\Launcher\Engine\Binaries\Win64\EpicGamesLauncher.exe"
