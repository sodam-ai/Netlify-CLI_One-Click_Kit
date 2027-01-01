# Tests for 시작하기.bat (the only launcher), lib\start_failed.ps1 and lib\setup.ps1.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path))
$script:pass = 0; $script:fail = 0
function Check([string]$name, [scriptblock]$cond) {
  try { if (& $cond) { $script:pass++ } else { $script:fail++; Write-Host "FAIL $name" } }
  catch { $script:fail++; Write-Host "FAIL $name : $($_.Exception.Message)" }
}
if (-not (Test-Path -LiteralPath (Join-Path $root 'lib\setup.ps1'))) { Write-Host 'FAIL lib\setup.ps1 is missing'; exit 1 }

$node = (Get-Command node.exe).Source
$ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$tmp = Join-Path $env:TEMP ('nfk-lnc-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
function MkDir2([string]$p) { [void][IO.Directory]::CreateDirectory($p); return $p }
# one way to run a cmd line, so that paths with spaces and & survive (cmd /s strips the outer quotes)
function Invoke-Cmd([string]$line, [int]$seconds = 90) {
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $env:ComSpec
  $psi.Arguments = '/d /s /c "' + $line + ' < nul"'
  $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
  $p = [System.Diagnostics.Process]::Start($psi)
  if (-not $p.WaitForExit($seconds * 1000)) { & "$env:SystemRoot\System32\taskkill.exe" /PID $p.Id /T /F | Out-Null; return -999 }
  return $p.ExitCode
}
$kit = MkDir2 (Join-Path $tmp '빈 칸 (한글) & 키트')
Copy-Item -LiteralPath (Join-Path $root 'lib') -Destination $kit -Recurse
Copy-Item -LiteralPath (Join-Path $root '시작하기.bat') -Destination $kit
$prefix = MkDir2 (Join-Path $tmp 'prefix')
$fakebin = MkDir2 (Join-Path $tmp 'fakebin')
$nodeVer = Join-Path $tmp 'nodever.txt'
[IO.File]::WriteAllText($nodeVer, 'v26.7.0')
$npm = @'
@echo off
if "%1"=="-v" echo 11.0.0& exit /b 0
if "%1"=="config" echo %npm_config_prefix%& exit /b 0
if "%1"=="cache" exit /b 0
if "%1"=="uninstall" goto :UN
call node -v >nul 2>&1
if exist "%KIT_FAKE_NPMFAIL%" echo npm ERR boom& exit /b 1
> "%npm_config_prefix%\netlify.cmd" echo @echo netlify-cli/27.33.0
echo added
exit /b 0
:UN
del "%npm_config_prefix%\netlify.cmd" 2>nul
echo removed
exit /b 0
'@
[IO.File]::WriteAllText((Join-Path $fakebin 'npm.cmd'), ($npm -replace "`r?`n", "`r`n"), [Text.Encoding]::ASCII)
$nodeCmd = Join-Path $fakebin 'node.cmd'
[IO.File]::WriteAllText($nodeCmd, "@type `"%KIT_NODEVER_FILE%`"`r`n", [Text.Encoding]::ASCII)

$saved = @{}
$set = @{
  APPDATA = (MkDir2 (Join-Path $tmp 'appdata')); LOCALAPPDATA = (MkDir2 (Join-Path $tmp 'localappdata'))
  USERPROFILE = (MkDir2 (Join-Path $tmp 'profile')); npm_config_prefix = $prefix; TEMP = (MkDir2 (Join-Path $tmp 'temp'))
  PATH = "$fakebin;$prefix;$env:SystemRoot\System32;$env:SystemRoot;$env:SystemRoot\System32\WindowsPowerShell\v1.0"
  KIT_BROWSER = 'none'; KIT_NO_FRESH_PATH = '1'; KIT_DATA_DIR = (Join-Path $tmp 'data'); KIT_NODEVER_FILE = $nodeVer
  # a double click has no such setting; a developer shell may, and it would hide a planted program
  NoDefaultCurrentDirectoryInExePath = $null
  KIT_FAKE_NPMFAIL = (Join-Path $tmp 'npmfail')
}
foreach ($k in $set.Keys) { $saved[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $set[$k]) }

function Run-Setup([string[]]$more) {
  $ErrorActionPreference = 'Continue'
  $text = (& $ps -NoProfile -ExecutionPolicy Bypass -File (Join-Path $kit 'lib\setup.ps1') @more 2>&1 | Out-String)
  return @{ code = $LASTEXITCODE; text = $text }
}
function Stop-Windows {
  foreach ($w in @(Get-ChildItem -LiteralPath $env:TEMP -Directory -Filter 'nfk-dash-*')) { New-Item -ItemType File -Path (Join-Path $w.FullName 'abort') -Force | Out-Null }
  Start-Sleep -Seconds 2
  Get-ChildItem -LiteralPath $env:TEMP -Directory -Filter 'nfk-dash-*' | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
}

try {
  Check 'the kit has one launcher and no other batch file' {
    @(Get-ChildItem -LiteralPath $root -Filter '*.bat').Count -eq 1 -and @(Get-ChildItem -LiteralPath (Join-Path $root 'lib') -Filter '*.bat').Count -eq 0
  }

  $launcher = Join-Path $kit '시작하기.bat'
  # a downloaded kit carries the "from the internet" mark; the window lifts it from the kit's own files
  Set-Content -LiteralPath $launcher -Stream Zone.Identifier -Value "[ZoneTransfer]`r`nZoneId=3"
  $rc = Invoke-Cmd ('"' + $launcher + '"')
  $work = @(Get-ChildItem -LiteralPath $env:TEMP -Directory -Filter 'nfk-dash-*')
  Check 'opens from a path with spaces, Korean, ( ) and &' { $rc -eq 0 -and $work.Count -eq 1 -and (Test-Path -LiteralPath (Join-Path $work[0].FullName 'ready')) }
  Check 'the download block on kit files is removed' { -not (Get-Item -LiteralPath $launcher -Stream Zone.Identifier -ErrorAction SilentlyContinue) }
  if ($rc -eq 0 -and $work.Count -eq 1) {
    $ready = (Get-Content -LiteralPath (Join-Path $work[0].FullName 'ready')) -split ' '
    $r = [Net.HttpWebRequest]::Create("http://127.0.0.1:$($ready[0])/?k=$($ready[1])"); $r.Proxy = $null
    $res = $r.GetResponse(); $page = (New-Object IO.StreamReader($res.GetResponseStream(), [Text.Encoding]::UTF8)).ReadToEnd(); $res.Close()
    Check 'window page is served with the start screen' { $page.Contains('data-screen="home"') }
    Check 'the window offers no black-window menu' { -not $page.Contains('advanced') }
    $q = [Net.HttpWebRequest]::Create("http://127.0.0.1:$($ready[0])/api/quit?k=$($ready[1])"); $q.Proxy = $null; $q.Method = 'POST'; $q.ContentLength = 0
    $q.GetResponse().Close()
    for ($i = 0; $i -lt 80 -and (Test-Path -LiteralPath $work[0].FullName); $i++) { Start-Sleep -Milliseconds 100 }
    Check 'the work folder is removed afterwards' { -not (Test-Path -LiteralPath $work[0].FullName) }
  }

  # a new browser profile must not pull in the user's extensions, sync or sign-in:
  # their "welcome" tabs open over the helper window and the user never sees it
  $argsLog = Join-Path $tmp 'browser-args.txt'
  $fakeBrowser = Join-Path $tmp 'fakebrowser.cmd'
  [IO.File]::WriteAllText($fakeBrowser, "@echo %*> `"$argsLog`"`r`n", [Text.Encoding]::Default)
  $env:KIT_BROWSER = $fakeBrowser
  $rc = Invoke-Cmd ('"' + $launcher + '"')
  for ($i = 0; $i -lt 50 -and -not (Test-Path -LiteralPath $argsLog); $i++) { Start-Sleep -Milliseconds 100 }
  $line = if (Test-Path -LiteralPath $argsLog) { [IO.File]::ReadAllText($argsLog) } else { '' }
  Check 'the window opens as an app window' { $rc -eq 0 -and $line -match '--app=http://127\.0\.0\.1:\d+/\?k=' }
  Check 'the window has no extensions' { $line -match '--disable-extensions(\s|$)' }
  Check 'the window does not sync' { $line -match '--disable-sync(\s|$)' }
  Check 'the window does not sign in by itself' { $line -match '--disable-features=msImplicitSignin' }
  Stop-Windows

  # when the window cannot open, the reason is shown and kept, never swallowed
  $errorFile = Join-Path $env:KIT_DATA_DIR 'last-start-error.txt'
  $env:KIT_BROWSER = Join-Path $tmp 'no such browser.exe'
  $rc = Invoke-Cmd ('"' + $launcher + '"')
  Check 'browser cannot start: exit 1' { $rc -eq 1 }
  Check 'browser cannot start: the reason is kept in a file' { (Test-Path -LiteralPath $errorFile) -and [IO.File]::ReadAllText($errorFile) -match 'reason=\S+' }
  Stop-Windows
  $env:KIT_BROWSER = 'none'
  Remove-Item -LiteralPath $errorFile -Force -ErrorAction SilentlyContinue
  Rename-Item -LiteralPath (Join-Path $kit 'lib\dashboard.html') -NewName 'dashboard.off'
  $rc = Invoke-Cmd ('"' + $launcher + '"')
  Check 'screen file missing: exit 1 and reason page-missing' { $rc -eq 1 -and [IO.File]::ReadAllText($errorFile) -match 'reason=page-missing' }
  Rename-Item -LiteralPath (Join-Path $kit 'lib\dashboard.off') -NewName 'dashboard.html'

  # double click inside the ZIP viewer: Windows takes out this one file, so there is no lib beside it
  $alone = MkDir2 (Join-Path $tmp 'alone')
  Copy-Item -LiteralPath (Join-Path $root '시작하기.bat') -Destination $alone
  $said = Join-Path $tmp 'alone.txt'
  $rc = Invoke-Cmd ('"' + (Join-Path $alone '시작하기.bat') + '" > "' + $said + '" 2>&1')
  $text = [IO.File]::ReadAllText($said, [Text.Encoding]::Default)
  Check 'without lib: exit 1' { $rc -eq 1 }
  Check 'without lib: says to extract the ZIP first, in Korean and English' { $text -match '압축 풀기' -and $text -match 'Extract All' }
  Check 'without lib: no raw program error' { $text -notmatch 'start_failed|-File' }

  # cmd takes the first of two equal labels, so a block pasted twice would pass every run check
  $code = [IO.File]::ReadAllLines((Join-Path $root '시작하기.bat')) | Where-Object { $_ -match '^:\w|goto :ALONE' }
  Check 'no label or jump is written twice' { @($code | Group-Object | Where-Object Count -gt 1).Count -eq 0 }

  # --- lib\setup.ps1: install and remove, with the same exit codes the window reads ---
  $cli = Join-Path $prefix 'netlify.cmd'
  [IO.File]::WriteAllText($nodeVer, 'v20.11.0')
  $r = Run-Setup @('-Action', 'install')
  Check 'install: old Node.js is refused (2)' { $r.code -eq 2 -and -not (Test-Path -LiteralPath $cli) }
  [IO.File]::WriteAllText($nodeVer, 'v22.12.0')
  Check 'install: 22.12 is still too old (2)' { (Run-Setup @('-Action', 'install')).code -eq 2 }
  Rename-Item -LiteralPath $nodeCmd -NewName 'node.off'
  Check 'install: no Node.js at all (2)' { (Run-Setup @('-Action', 'install')).code -eq 2 }
  Rename-Item -LiteralPath (Join-Path $fakebin 'node.off') -NewName 'node.cmd'
  [IO.File]::WriteAllText($nodeVer, 'v22.13.0')
  [IO.File]::WriteAllText($env:KIT_FAKE_NPMFAIL, 'x')
  $r = Run-Setup @('-Action', 'install')
  Check 'install: a failed npm install is not reported as done (3)' { $r.code -eq 3 -and $r.text -match 'npm ERR boom' -and $r.text -notmatch 'ALL DONE' }
  Remove-Item -LiteralPath $env:KIT_FAKE_NPMFAIL -Force
  $r = Run-Setup @('-Action', 'install')
  Check 'install: 22.13 installs and verifies (0)' { $r.code -eq 0 -and (Test-Path -LiteralPath $cli) -and $r.text -match 'ALL DONE' }

  # cmd looks in the working folder before PATH: a stray node.cmd next to the kit must not be run
  $planted = Join-Path $tmp 'planted.log'
  [IO.File]::WriteAllText((Join-Path $kit 'node.cmd'), "@echo x> `"$planted`"`r`n", [Text.Encoding]::Default)
  Push-Location -LiteralPath $kit
  try { $r = Run-Setup @('-Action', 'install') } finally { Pop-Location }
  Check 'install: a node.cmd lying in the working folder is not run' { $r.code -eq 0 -and -not (Test-Path -LiteralPath $planted) }
  Remove-Item -LiteralPath (Join-Path $kit 'node.cmd') -Force

  $login = Join-Path $env:APPDATA 'netlify\Config\config.json'
  [void](MkDir2 (Split-Path -Parent $login)); [IO.File]::WriteAllText($login, '{}')
  $r = Run-Setup @('-Action', 'uninstall')
  Check 'uninstall: without the answer YES nothing changes (9)' { $r.code -eq 9 -and (Test-Path -LiteralPath $cli) -and (Test-Path -LiteralPath $login) }
  $r = Run-Setup @('-Action', 'uninstall', '-Answer', 'yes')
  Check 'uninstall: lower-case yes is not enough (9)' { $r.code -eq 9 -and (Test-Path -LiteralPath $cli) }
  $r = Run-Setup @('-Action', 'uninstall', '-Answer', 'YES')
  Check 'uninstall: removes the tool and the settings (0)' { $r.code -eq 0 -and -not (Test-Path -LiteralPath $cli) -and -not (Test-Path -LiteralPath (Join-Path $env:APPDATA 'netlify')) -and $r.text -match 'ALL DONE' }
} finally {
  Stop-Windows
  foreach ($k in $set.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) }
  Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host "launcher: $($script:pass) passed, $($script:fail) failed"
if ($script:fail) { exit 1 }
