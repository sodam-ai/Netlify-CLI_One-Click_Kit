@echo off
setlocal
title Netlify CLI Kit
rem The only launcher: double click opens the helper window. Keep this file ASCII with CRLF.
set "KIT_PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "KIT_WORK="
set "KIT_WHY=page-missing"
if not exist "%~dp0lib\dashboard.html" goto :FAIL
set "KIT_WHY=temp-folder"
set "KIT_WORK=%TEMP%\nfk-dash-%RANDOM%%RANDOM%"
md "%KIT_WORK%" >nul 2>&1
if not exist "%KIT_WORK%" goto :FAIL
echo.
echo   Opening the Netlify helper window... please wait.
start "" /min "%KIT_PS%" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0lib\dash_server.ps1" -Screen home -WorkDir "%KIT_WORK%"
set /a KIT_N=0
set "KIT_WHY=timeout"
:WAIT
if exist "%KIT_WORK%\ready" exit /b 0
if exist "%KIT_WORK%\fail" goto :FAIL
set /a KIT_N+=1
if %KIT_N% GEQ 30 goto :FAIL
"%SystemRoot%\System32\ping.exe" -n 2 127.0.0.1 >nul
goto :WAIT
:FAIL
if defined KIT_WORK if exist "%KIT_WORK%" echo x> "%KIT_WORK%\abort"
echo.
echo   [!] The helper window could not open.
"%KIT_PS%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0lib\start_failed.ps1"
echo.
pause
exit /b 1
