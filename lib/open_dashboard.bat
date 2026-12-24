@echo off
setlocal
rem Opens the dashboard window. %1 = home, install or remove.
rem exit 0 = the window is up, exit 1 = it could not (the caller keeps the classic black window).
rem Keep this file ASCII: it is called from CP949 and UTF-8 consoles.
if not exist "%~dp0dashboard.html" exit /b 1
set "KIT_WORK=%TEMP%\nfk-dash-%RANDOM%%RANDOM%"
md "%KIT_WORK%" >nul 2>&1
if not exist "%KIT_WORK%" exit /b 1
echo.
echo   Opening the Netlify helper window... please wait.
start "" /min powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%~dp0dash_server.ps1" -Screen %1 -WorkDir "%KIT_WORK%"
set /a KIT_N=0
:WAIT
if exist "%KIT_WORK%\ready" exit /b 0
if exist "%KIT_WORK%\fail" goto :FAIL
set /a KIT_N+=1
if %KIT_N% GEQ 30 goto :FAIL
ping -n 2 127.0.0.1 >nul
goto :WAIT
:FAIL
echo x> "%KIT_WORK%\abort"
echo   Could not open the window. Using the classic black window instead.
echo.
exit /b 1
