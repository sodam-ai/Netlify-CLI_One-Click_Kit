@echo off
setlocal
title Netlify CLI Kit
rem The only launcher: double click opens the helper window. Keep this file ASCII with CRLF.
set "KIT_PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
set "KIT_WORK="
set "KIT_WHY=page-missing"
if not exist "%~dp0lib\start_failed.ps1" goto :ALONE
if not exist "%~dp0lib\start_failed.ps1" goto :ALONE
if not exist "%~dp0lib\start_failed.ps1" goto :ALONE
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

:ALONE
rem No lib beside this file: started inside the ZIP, or copied out alone. Korean text is spelled
rem as character codes because this file stays ASCII.
echo.
echo   [!] Extract the whole ZIP first (right-click - Extract All), then run it from that folder.
"%KIT_PS%" -NoProfile -Command "foreach ($t in @((50517,52629,32,54028,51068,32,50504,50640,49436,32,48148,47196,32,50676,50632,44144,45208,44,32,49884,51089,54616,44592,46,98,97,116,32,47564,32,46384,47196,32,50734,44200,51652,32,49345,53468,50696,50836,46), (90,73,80,32,51012,32,47560,50864,49828,32,50724,47480,51901,32,53364,47533,32,45,32,50517,52629,32,54400,44592,32,45,32,54400,47536,32,54260,45908,50640,49436,32,45796,49884,32,49892,54665,54644,32,51452,49464,50836,46))) { Write-Host ('      ' + -join [char[]]$t) }"
echo.
pause
exit /b 1

:ALONE
rem No lib beside this file: started inside the ZIP, or copied out alone. The Korean text is
rem spelled as character codes because this file stays ASCII.
echo.
echo   [!] Extract the whole ZIP first (right-click - Extract All), then run it from that folder.
"%KIT_PS%" -NoProfile -Command "foreach ($t in @((50517,52629,32,54028,51068,32,50504,50640,49436,32,48148,47196,32,50676,50632,44144,45208,44,32,49884,51089,54616,44592,46,98,97,116,32,47564,32,46384,47196,32,50734,44200,51652,32,49345,53468,50696,50836,46), (90,73,80,32,51012,32,47560,50864,49828,32,50724,47480,51901,32,53364,47533,32,45,32,50517,52629,32,54400,44592,32,45,32,54400,47536,32,54260,45908,50640,49436,32,45796,49884,32,49892,54665,54644,32,51452,49464,50836,46))) { Write-Host ('      ' + -join [char[]]$t) }"
echo.
pause
exit /b 1

:ALONE
rem No lib beside this file: started inside the ZIP, or copied out alone. The Korean text is
rem spelled as character codes because this file stays ASCII.
echo.
echo   [!] Extract the whole ZIP first (right-click - Extract All), then run it from that folder.
"%KIT_PS%" -NoProfile -Command "foreach ($t in @((50517,52629,32,54028,51068,32,50504,50640,49436,32,48148,47196,32,50676,50632,44144,45208,44,32,49884,51089,54616,44592,46,98,97,116,32,47564,32,46384,47196,32,50734,44200,51652,32,49345,53468,50696,50836,46), (90,73,80,32,51012,32,47560,50864,49828,32,50724,47480,51901,32,53364,47533,32,45,32,50517,52629,32,54400,44592,32,45,32,54400,47536,32,54260,45908,50640,49436,32,45796,49884,32,49892,54665,54644,32,51452,49464,50836,46))) { Write-Host ('      ' + -join [char[]]$t) }"
echo.
pause
exit /b 1
