@echo off
setlocal
title Deadlock local settings
where node >nul 2>nul
if errorlevel 1 (
  echo Node.js is not installed or not on PATH. Get it from https://nodejs.org and run this again.
  pause
  exit /b 1
)
node "%~dp0apply.js" %*
set "RC=%ERRORLEVEL%"
echo.
pause
exit /b %RC%
