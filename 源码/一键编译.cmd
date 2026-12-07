@echo off
setlocal
powershell.exe -NoProfile -File "%~dp0scripts\build-all.ps1" %*
set "rc=%errorlevel%"
if "%~1"=="" pause
exit /b %rc%
