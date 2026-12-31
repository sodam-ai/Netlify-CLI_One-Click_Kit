# Tests for lib\open_dashboard.bat and the "--classic" path of the four batch files.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path))
$here = Join-Path $root 'tests\dashboard'
$original = '18d8819'
$script:pass = 0; $script:fail = 0
function Check([string]$name, [scriptblock]$cond) {
  try { if (& $cond) { $script:pass++ } else { $script:fail++; Write-Host "FAIL $name" } }
  catch { $script:fail++; Write-Host "FAIL $name : $($_.Exception.Message)" }
}
if (-not (Test-Path -LiteralPath (Join-Path $root 'lib\open_dashboard.bat'))) { Write-Host 'FAIL lib\open_dashboard.bat is missing'; exit 1 }

$node = (Get-Command node.exe).Source
$git = (Get-Command git.exe -ErrorAction SilentlyContinue).Source
$tmp = Join-Path $env:TEMP ('nfk-lnc-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
function MkDir2([string]$p) { [void][IO.Directory]::CreateDirectory($p); return $p }
# one way to run a cmd line, so that paths with spaces and & survive (cmd /s strips the outer quotes)
function Invoke-Cmd([string]$line, [int]$seconds = 60) {
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $env:ComSpec
  $psi.Arguments = '/d /s /c "' + $line + '"'
  $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
  $p = [System.Diagnostics.Process]::Start($psi)
  if (-not $p.WaitForExit($seconds * 1000)) { & "$env:SystemRoot\System32\taskkill.exe" /PID $p.Id /T /F | Out-Null; return -999 }
  return $p.ExitCode
}
$kit = MkDir2 (Join-Path $tmp '빈 칸 (한글) & 키트')
$old = MkDir2 (Join-Path $tmp 'original')
Copy-Item -LiteralPath (Join-Path $root 'lib') -Destination $kit -Recurse
foreach ($n in @('INSTALL.bat', 'UNINSTALL.bat', 'RUN.bat')) {
  Copy-Item -LiteralPath (Join-Path $root $n) -Destination $kit
  [void](Invoke-Cmd ('"' + $git + '" -C "' + $root + '" cat-file blob ' + $original + ':' + $n + ' > "' + (Join-Path $old $n) + '"'))
}
$prefix = MkDir2 (Join-Path $tmp 'prefix')
$fakebin = MkDir2 (Join-Path $tmp 'fakebin')
[IO.File]::WriteAllText((Join-Path $fakebin 'npm.cmd'), "@echo off`r`nif `"%1`"==`"-v`" echo 11.0.0`r`nif `"%1`"==`"config`" echo %npm_config_prefix%`r`nif `"%1`"==`"uninstall`" echo removed`r`nif `"%1`"==`"install`" echo added`r`nexit /b 0`r`n", [Text.Encoding]::ASCII)
[IO.File]::WriteAllText((Join-Path $fakebin 'node.cmd'), "@echo v26.7.0`r`n", [Text.Encoding]::ASCII)
[IO.File]::WriteAllText((Join-Path $fakebin 'netlify.cmd'), "@`"$node`" `"$(Join-Path $here 'fake-netlify.js')`" %*`r`n", [Text.Encoding]::Default)

$saved = @{}
$set = @{
  APPDATA = (MkDir2 (Join-Path $tmp 'appdata')); LOCALAPPDATA = (MkDir2 (Join-Path $tmp 'localappdata'))
  USERPROFILE = (MkDir2 (Join-Path $tmp 'profile')); npm_config_prefix = $prefix; TEMP = (MkDir2 (Join-Path $tmp 'temp'))
  PATH = "$fakebin;$env:SystemRoot\System32;$env:SystemRoot;$env:SystemRoot\System32\WindowsPowerShell\v1.0"
  KIT_BROWSER = 'none'; KIT_NO_FRESH_PATH = '1'
}
foreach ($k in $set.Keys) { $saved[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $set[$k]) }

# run a batch file with typed input, return its screen text (folder names removed)
function Run-Bat([string]$dir, [string]$name, [string]$tail) {
  $in = Join-Path $tmp 'in.txt'; $out = Join-Path $tmp ('out-' + [Guid]::NewGuid().ToString('N') + '.txt')
  # many lines: a child cmd can swallow the first ones when input comes from a file
  [IO.File]::WriteAllText($in, ("0`r`n" * 60), [Text.Encoding]::ASCII)
  # the classic menus keep looping once typed input runs out, so only the first screen is kept
  [void](Invoke-Cmd ('"' + (Join-Path $dir $name) + '" ' + $tail + ' < "' + $in + '" > "' + $out + '" 2>&1') 6)
  $fs = New-Object IO.FileStream($out, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
  try { $t = (New-Object IO.StreamReader($fs, [Text.Encoding]::GetEncoding(949))).ReadToEnd() } finally { $fs.Close() }
  $t = $t.Replace($dir, '<kit>')
  return $t.Substring(0, [Math]::Min(700, $t.Length))
}

try {
  # the old-and-new comparison needs the git history; a plain copy of the kit does not have it
  $hasBase = $git -and (Invoke-Cmd ('"' + $git + '" -C "' + $root + '" cat-file -e ' + $original + ':RUN.bat >nul 2>&1')) -eq 0
  if (-not $hasBase) { Write-Host 'SKIP old/new comparison of the black windows (no git history here)' }
  if ($hasBase) {
  Check 'the original batch files were read from git' { (Get-Item -LiteralPath (Join-Path $old 'RUN.bat')).Length -gt 10000 }
  # compare old and new from plain folders; the odd folder name is checked on its own below
  $now = MkDir2 (Join-Path $tmp 'now')
  Copy-Item -LiteralPath (Join-Path $root 'lib') -Destination $now -Recurse
  foreach ($n in @('INSTALL.bat', 'UNINSTALL.bat', 'RUN.bat')) { Copy-Item -LiteralPath (Join-Path $root $n) -Destination $now }
  foreach ($n in @('INSTALL.bat', 'UNINSTALL.bat', 'RUN.bat')) {
    $a = Run-Bat $old $n ''
    $b = Run-Bat $now $n '--classic'
    if ($env:KIT_TEST_DUMP) { [IO.File]::WriteAllText((Join-Path $env:KIT_TEST_DUMP "$n.old.txt"), $a); [IO.File]::WriteAllText((Join-Path $env:KIT_TEST_DUMP "$n.new.txt"), $b) }
    Check "$n --classic shows the same screens as before" { $a.Length -gt 200 -and $a -ceq $b }
  }
  }

  # a downloaded kit carries the "from the internet" mark; start.ps1 removes it, the window must too
  $marked = Join-Path $kit 'INSTALL.bat'
  Set-Content -LiteralPath $marked -Stream Zone.Identifier -Value "[ZoneTransfer]`r`nZoneId=3"
  $launcher = Join-Path $kit 'lib\open_dashboard.bat'
  $rc = Invoke-Cmd ('"' + $launcher + '" home')
  $work = @(Get-ChildItem -LiteralPath $env:TEMP -Directory -Filter 'nfk-dash-*')
  Check 'launcher opens from a path with spaces, Korean, ( ) and &' { $rc -eq 0 -and $work.Count -eq 1 -and (Test-Path -LiteralPath (Join-Path $work[0].FullName 'ready')) }
  Check 'the download block on kit files is removed' { -not (Get-Item -LiteralPath $marked -Stream Zone.Identifier -ErrorAction SilentlyContinue) }
  if ($rc -eq 0 -and $work.Count -eq 1) {
    $ready = (Get-Content -LiteralPath (Join-Path $work[0].FullName 'ready')) -split ' '
    $r = [Net.HttpWebRequest]::Create("http://127.0.0.1:$($ready[0])/?k=$($ready[1])"); $r.Proxy = $null
    $res = $r.GetResponse(); $page = (New-Object IO.StreamReader($res.GetResponseStream(), [Text.Encoding]::UTF8)).ReadToEnd(); $res.Close()
    Check 'window page is served with the start screen' { $page.Contains('data-screen="home"') }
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
  $rc = Invoke-Cmd ('"' + $launcher + '" home')
  for ($i = 0; $i -lt 50 -and -not (Test-Path -LiteralPath $argsLog); $i++) { Start-Sleep -Milliseconds 100 }
  $line = if (Test-Path -LiteralPath $argsLog) { [IO.File]::ReadAllText($argsLog) } else { '' }
  Check 'the window opens as an app window' { $rc -eq 0 -and $line -match '--app=http://127\.0\.0\.1:\d+/\?k=' }
  Check 'the window has no extensions' { $line -match '--disable-extensions(\s|$)' }
  Check 'the window does not sync' { $line -match '--disable-sync(\s|$)' }
  Check 'the window does not sign in by itself' { $line -match '--disable-features=msImplicitSignin' }
  foreach ($w in @(Get-ChildItem -LiteralPath $env:TEMP -Directory -Filter 'nfk-dash-*')) { New-Item -ItemType File -Path (Join-Path $w.FullName 'abort') -Force | Out-Null }
  Start-Sleep -Seconds 2
  $env:KIT_BROWSER = 'none'

  Remove-Item -LiteralPath (Join-Path $kit 'lib\dashboard.html')
  $rc = Invoke-Cmd ('"' + $launcher + '" home')
  Check 'no screen file: launcher says no (exit 1)' { $rc -eq 1 }
  $t = Run-Bat $kit 'UNINSTALL.bat' ''
  Check 'bat then falls back to the classic menu' { $t -match 'SAFE UNINSTALLER' }

  $start = [IO.File]::ReadAllText((Join-Path $root 'lib\start.ps1'), [Text.Encoding]::UTF8)
  Check 'start.ps1 opens the engines with --classic' { ([regex]::Matches($start, "\.bat'\) -ArgumentList '--classic'")).Count -eq 3 }
  $launch = [IO.File]::ReadAllText((Join-Path $root '시작하기.bat'))
  Check 'start bat tries the window first, then the guide' { $launch.IndexOf('open_dashboard.bat" home') -gt 0 -and $launch.IndexOf('open_dashboard.bat') -lt $launch.IndexOf('start.ps1"') }
} finally {
  foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) }
  Start-Sleep -Milliseconds 500
  Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
Write-Host "launcher: $($script:pass) passed, $($script:fail) failed"
if ($script:fail) { exit 1 }
