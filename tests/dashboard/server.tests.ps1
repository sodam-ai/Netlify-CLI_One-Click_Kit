# Tests for lib\dash_server.ps1 and the --gui modes of INSTALL.bat / UNINSTALL.bat.
# Everything runs against a copy of the kit, fake netlify / npm, and redirected APPDATA etc.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path))
$here = Join-Path $root 'tests\dashboard'
$script:pass = 0; $script:fail = 0
function Check([string]$name, [scriptblock]$cond) {
  try { if (& $cond) { $script:pass++ } else { $script:fail++; Write-Host "FAIL $name" } }
  catch { $script:fail++; Write-Host "FAIL $name : $($_.Exception.Message)" }
}
if (-not (Test-Path -LiteralPath (Join-Path $root 'lib\dash_server.ps1'))) { Write-Host 'FAIL lib\dash_server.ps1 is missing'; exit 1 }

$node = (Get-Command node.exe).Source
$tmp = Join-Path $env:TEMP ('nfk-srv-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$utf8 = New-Object Text.UTF8Encoding($false)
function MkDir2([string]$p) { [void][IO.Directory]::CreateDirectory($p); return $p }
function Put([string]$path, [string]$text = 'x') { [void](MkDir2 (Split-Path -Parent $path)); [IO.File]::WriteAllText($path, $text, $utf8) }

# Review focus 1: the kit lives in a path with spaces, Korean, parentheses and &
$kit = MkDir2 (Join-Path $tmp '빈 칸 (한글) & 키트')
foreach ($n in @('lib', 'sample-site')) { Copy-Item -LiteralPath (Join-Path $root $n) -Destination $kit -Recurse }
foreach ($n in @('INSTALL.bat', 'UNINSTALL.bat', 'RUN.bat')) { Copy-Item -LiteralPath (Join-Path $root $n) -Destination $kit }

$prefix = MkDir2 (Join-Path $tmp 'prefix')
$fakebin = MkDir2 (Join-Path $tmp 'fakebin')
$appdata = MkDir2 (Join-Path $tmp 'appdata')
$local = MkDir2 (Join-Path $tmp 'localappdata')
$prof = MkDir2 (Join-Path $tmp 'profile')
$data = MkDir2 (Join-Path $tmp 'data')
$cli = Join-Path $prefix 'node_modules\netlify-cli\bin\run.js'
$callLog = Join-Path $tmp 'calls.log'
$openLog = Join-Path $tmp 'open.log'
$ctl = Join-Path $tmp 'ctl.json'

$npmCmd = @'
@echo off
if "%1"=="-v" echo 11.0.0& exit /b 0
if "%1"=="config" echo %npm_config_prefix%& exit /b 0
if "%1"=="cache" exit /b 0
if exist "%KIT_FAKE_NPMFAIL%" echo npm ERR boom& exit /b 1
if "%1"=="uninstall" goto :UN
if "%1"=="run" goto :B
if "%2"=="-g" goto :G
md node_modules 2>nul
echo {"npm":"parts"}>>"%KIT_FAKE_LOG%"
exit /b 0
:B
"%KIT_NODE%" "%KIT_FAKE_JS%" build
exit /b %errorlevel%
:G
md "%npm_config_prefix%\node_modules\netlify-cli\bin" 2>nul
copy /y "%KIT_FAKE_JS%" "%npm_config_prefix%\node_modules\netlify-cli\bin\run.js" >nul
> "%npm_config_prefix%\netlify.cmd" echo @"%KIT_NODE%" "%npm_config_prefix%\node_modules\netlify-cli\bin\run.js" %%*
exit /b 0
:UN
rd /s /q "%npm_config_prefix%\node_modules\netlify-cli" 2>nul
del "%npm_config_prefix%\netlify.cmd" 2>nul
exit /b 0
'@
[IO.File]::WriteAllText((Join-Path $fakebin 'npm.cmd'), ($npmCmd -replace "`r?`n", "`r`n"), [Text.Encoding]::ASCII)
$nodeVerFile = Join-Path $tmp 'nodever.txt'
[IO.File]::WriteAllText($nodeVerFile, 'v26.7.0')
[IO.File]::WriteAllText((Join-Path $fakebin 'node.cmd'), "@type `"%KIT_NODEVER_FILE%`"`r`n", [Text.Encoding]::ASCII)

$saved = @{}
$set = @{
  APPDATA = $appdata; LOCALAPPDATA = $local; USERPROFILE = $prof; npm_config_prefix = $prefix
  PATH = "$fakebin;$env:SystemRoot\System32;$env:SystemRoot;$env:SystemRoot\System32\WindowsPowerShell\v1.0"
  KIT_NODE = $node; KIT_NETLIFY_JS = $cli; KIT_NETLIFY_CONFIG = (Join-Path $env:APPDATA 'npm\node_modules\netlify-cli\node_modules\@netlify\config'); KIT_BROWSER = 'none'; KIT_OPEN_LOG = $openLog; KIT_DATA_DIR = $data
  KIT_NO_FRESH_PATH = '1'; KIT_FAKE_LOG = $callLog; KIT_FAKE_CTL = $ctl; KIT_FAKE_JS = (Join-Path $here 'fake-netlify.js')
  KIT_FAKE_NPMFAIL = (Join-Path $tmp 'npmfail'); KIT_PICK = (Join-Path $tmp 'picked'); KIT_NODEVER_FILE = $nodeVerFile
  NETLIFY_AUTH_TOKEN = ''; KIT_WINGET = (Join-Path $tmp 'no-winget.exe')
}
foreach ($k in $set.Keys) { $saved[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, $set[$k]) }
# some shells already set this; a normal PC does not, and the tests must not lean on it
$saved['NoDefaultCurrentDirectoryInExePath'] = $env:NoDefaultCurrentDirectoryInExePath
[Environment]::SetEnvironmentVariable('NoDefaultCurrentDirectoryInExePath', $null)

function Ctl($o) { [IO.File]::WriteAllText($ctl, (ConvertTo-Json -InputObject $o -Compress), $utf8) }
function Calls { if (Test-Path -LiteralPath $callLog) { @(Get-Content -LiteralPath $callLog -Encoding UTF8 | ForEach-Object { ConvertFrom-Json -InputObject $_ }) } else { @() } }
function ResetCalls { Remove-Item -LiteralPath $callLog -ErrorAction SilentlyContinue }
function Cmds { @(Calls | ForEach-Object { $_.argv[0] } | Where-Object { $_ -ne '--version' }) }

function Req([string]$method, [string]$path, $body = $null, [string]$token = $script:token, [string]$hostHeader = '') {
  $r = [Net.HttpWebRequest]::Create("http://127.0.0.1:$($script:port)$path")
  $r.Method = $method
  $r.Proxy = $null
  if ($token) { $r.Headers.Add('X-Kit-Token', $token) }
  if ($hostHeader) { $r.Host = $hostHeader }
  if ($method -eq 'POST') {
    $json = if ($null -ne $body) { ConvertTo-Json -InputObject $body -Compress } else { '' }
    $b = [Text.Encoding]::UTF8.GetBytes($json)
    $r.ContentType = 'application/json'; $r.ContentLength = $b.Length
    $s = $r.GetRequestStream(); $s.Write($b, 0, $b.Length); $s.Close()
  }
  try { $res = $r.GetResponse() } catch [Net.WebException] { $res = $_.Exception.Response }
  $text = (New-Object IO.StreamReader($res.GetResponseStream(), [Text.Encoding]::UTF8)).ReadToEnd()
  $o = $null; try { $o = ConvertFrom-Json -InputObject $text } catch {}
  $out = @{ code = [int]$res.StatusCode; text = $text; json = $o; csp = $res.Headers['Content-Security-Policy'] }
  $res.Close()
  return $out
}
# start an action and wait until it ends
function Act($body) {
  $r = Req 'POST' '/api/run' $body
  if ($r.code -ne 200) { return @{ refused = $true; code = $r.code; err = $r.json.err; files = $r.json.files; ok = $false } }
  for ($i = 0; $i -lt 300; $i++) {
    Start-Sleep -Milliseconds 100
    $j = (Req 'GET' '/api/job').json
    if (-not $j.running) { return @{ refused = $false; ok = $j.ok; result = $j.result; error = $j.error; log = $j.log; raw = $j } }
  }
  throw 'job did not finish'
}

$proc = $null
try {
  Ctl @{}
  $work = MkDir2 (Join-Path $tmp 'work')
  $args2 = '-NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $kit 'lib\dash_server.ps1') + '" -Screen install -WorkDir "' + $work + '"'
  $proc = Start-Process -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -ArgumentList $args2 -PassThru -WindowStyle Hidden
  for ($i = 0; $i -lt 200 -and -not (Test-Path -LiteralPath (Join-Path $work 'ready')); $i++) {
    if (Test-Path -LiteralPath (Join-Path $work 'fail')) { throw ('server failed: ' + (Get-Content -LiteralPath (Join-Path $work 'fail'))) }
    Start-Sleep -Milliseconds 100
  }
  $ready = (Get-Content -LiteralPath (Join-Path $work 'ready')) -split ' '
  $script:port = $ready[0]; $script:token = $ready[1]

  # --- security ---
  Check 'no token is refused' { (Req 'GET' '/api/info' $null '').code -eq 403 }
  Check 'wrong token is refused' { (Req 'GET' '/api/info' $null 'deadbeef').code -eq 403 }
  Check 'wrong Host is refused' { (Req 'GET' '/api/info' $null $script:token "localhost:$($script:port)").code -eq 403 }
  Check 'page has nonce CSP and token' { $p = Req 'GET' "/?k=$($script:token)" $null ''; $p.code -eq 200 -and $p.csp -match "script-src 'nonce-" -and $p.text.Contains($script:token) -and -not $p.text.Contains('__KIT_') }
  Check 'unknown route' { (Req 'GET' '/nope').code -eq 404 }
  Check 'unknown act' { (Act @{ act = 'format' }).code -eq 400 }
  Check 'file url is refused' { (Req 'POST' '/api/open' @{ kind = 'url'; url = 'file:///C:/Windows/notepad.exe' }).code -eq 400 }
  Check 'http url is refused' { (Req 'POST' '/api/open' @{ kind = 'url'; url = 'http://example.com' }).code -eq 400 }
  Check 'advanced menu opens RUN.bat --classic' { (Req 'POST' '/api/open' @{ kind = 'advanced' }).code -eq 200 -and (Get-Content -LiteralPath $openLog -Raw -Encoding UTF8) -match 'RUN\.bat.*--classic' }

  # --- info before install ---
  $info = (Req 'GET' '/api/info').json
  Check 'info: node ok' { $info.node.found -and $info.node.ok }
  Check 'info: cli missing' { -not $info.cli.found }
  Check 'no winget: node-install is refused' { -not $info.winget -and (Act @{ act = 'node-install' }).err -eq 'nowinget' }
  Check 'info: not logged in' { -not $info.login.in }
  Check 'info: idle and screen' { -not $info.busy -and $info.screen -eq 'install' }

  # --- install / Node floor (Task 4) ---
  [IO.File]::WriteAllText($nodeVerFile, 'v22.12.9')
  $r = Act @{ act = 'install' }
  Check 'node 22.12 is refused' { -not $r.ok -and $r.error -eq 'nonode' -and -not (Test-Path -LiteralPath $cli) }
  [IO.File]::WriteAllText($nodeVerFile, 'v22.13.0')
  Put (Join-Path $tmp 'npmfail')
  $r = Act @{ act = 'install' }
  Check 'failing npm is a failure' { -not $r.ok -and $r.error }
  Remove-Item -LiteralPath (Join-Path $tmp 'npmfail')
  $r = Act @{ act = 'install' }
  Check 'install succeeds' { $r.ok -and (Test-Path -LiteralPath $cli) }
  Check 'install log is readable Korean' { $r.log -match '설치' }
  Check 'info: cli found after install' { (Req 'GET' '/api/info').json.cli.found }

  # --- login ---
  $r = Act @{ act = 'login' }
  Check 'login gives url and ticket' { $r.ok -and $r.result.ticket -eq 'tk_1' }
  Check 'login opens the browser' { (Get-Content -LiteralPath $openLog -Raw) -match 'app\.netlify\.com/authorize' }
  Ctl @{ loginStatus = 'pending' }
  Check 'login pending' { (Act @{ act = 'login-check'; ticket = 'tk_1' }).result.status -eq 'pending' }
  Ctl @{}
  $r = Act @{ act = 'login-check'; ticket = 'tk_1' }
  Check 'login authorized, name only' { $r.result.status -eq 'authorized' -and $r.result.name -eq 'Tester' }
  Check 'no email leaves the server' { (ConvertTo-Json -InputObject $r.raw -Depth 6) -notmatch 'example\.com' }
  Check 'bad ticket refused' { (Act @{ act = 'login-check'; ticket = 'a b;c' }).code -eq 400 }

  # --- lists ---
  $r = Act @{ act = 'sites' }
  Check 'sites list mapped' { @($r.result).Count -eq 1 -and $r.result[0].id -eq 's1' -and $r.result[0].url -eq 'https://my-site.netlify.app' }
  Check 'sites list hides account data' { (ConvertTo-Json -InputObject $r.raw -Depth 6) -notmatch 'example\.com' }
  Check 'teams list' { (Act @{ act = 'teams' }).result[0].slug -eq 'team1' }

  # --- deploy: folder, secrets, confirm (review focus 2) ---
  $site = MkDir2 (Join-Path $tmp '내 사이트 & (v1) % ^')
  Put (Join-Path $site 'index.html') '<h1>hi</h1>'
  Put $env:KIT_PICK
  Check 'pick returns the chosen path' { (Req 'POST' '/api/pick').json.dir -eq $env:KIT_PICK }
  $i = (Req 'POST' '/api/inspect' @{ dir = $site }).json
  Check 'inspect ok with scan' { $i.ok -and $i.scan.count -eq 1 -and -not $i.linked }
  ResetCalls
  $r = Act @{ act = 'deploy'; dir = $site; siteId = 's1'; prod = $false }
  Check 'preview deploy returns address' { $r.ok -and $r.result.url -eq 'https://d1--my-site.netlify.app' -and -not $r.result.prod }
  $d = @(Calls | Where-Object { $_.argv[0] -eq 'deploy' })[0]
  $used = $d.argv[([Array]::IndexOf($d.argv, '--dir') + 1)]
  Check 'netlify runs in the kit''s own folder, never in the chosen one' { $d.cwd.StartsWith($work) -and -not $used.StartsWith($site) -and $used.StartsWith($d.cwd) }
  Check 'exactly the checked files are uploaded' { (@($d.files) -join ',') -ceq 'index.html' }
  Check 'the copy is removed afterwards' { -not (Test-Path -LiteralPath $d.cwd) }
  Put (Join-Path $site 'git.cmd') '@exit /b 0'; Put (Join-Path $site 'netlify.toml') "[[redirects]]`r`nfrom = `"/a`"`r`nto = `"/b`"`r`n[functions]`r`nincluded_files = [`"../**`"]`r`n"
  ResetCalls
  $r = Act @{ act = 'deploy'; dir = $site; siteId = 's1' }
  $d = @(Calls | Where-Object { $_.argv[0] -eq 'deploy' })[0]
  Check 'programs and settings in the folder stay data' { $r.ok -and @($d.near) -notcontains 'git.cmd' -and $d.toml -match 'redirects' -and $d.toml -notmatch 'included_files' }
  Remove-Item -LiteralPath (Join-Path $site 'git.cmd'), (Join-Path $site 'netlify.toml')
  [void](New-Item -ItemType Junction -Path (Join-Path $site 'docs') -Target (MkDir2 (Join-Path $tmp 'private')))
  ResetCalls
  Check 'a folder link is refused' { (Act @{ act = 'deploy'; dir = $site; siteId = 's1' }).err -eq 'link' -and @(Cmds).Count -eq 0 }
  [IO.Directory]::Delete((Join-Path $site 'docs'))
  Check 'deploy names the site and skips build' { ($d.argv -join ' ') -match '--site s1' -and $d.argv -contains '--no-build' -and $d.argv -notcontains '--prod' }
  ResetCalls
  Check 'lowercase yes is refused' { (Act @{ act = 'deploy'; dir = $site; siteId = 's1'; prod = $true; confirm = 'yes' }).err -eq 'confirm' }
  Check 'nothing was called' { @(Cmds).Count -eq 0 }
  $r = Act @{ act = 'deploy'; dir = $site; siteId = 's1'; prod = $true; confirm = 'YES' }
  Check 'YES publishes' { $r.ok -and $r.result.prod -and $r.result.url -eq 'https://my-site.netlify.app' -and @(Calls)[-1].argv -contains '--prod' }

  Put (Join-Path $site '.netlify\state.json') '{"siteId":"old-linked"}'
  Check 'inspect reports the linked site' { (Req 'POST' '/api/inspect' @{ dir = $site }).json.linked -eq 'old-linked' }
  ResetCalls
  $r = Act @{ act = 'deploy'; dir = $site; newName = 'brand-new'; team = 'team1'; prod = $false }
  $calls = @(Calls | Where-Object { $_.argv[0] -ne '--version' })
  Check 'new site is created first' { $r.ok -and $calls[0].argv[0] -eq 'sites:create' -and $calls[0].argv -contains '--disable-linking' }
  Check 'then deployed to the new id, not the linked one' { ($calls[1].argv -join ' ') -match '--site new-brand-new' }
  # the second time, the same folder must point at the same site (no pile of new sites)
  Remove-Item -LiteralPath (Join-Path $site '.netlify') -Recurse -Force
  Check 'inspect remembers the site this folder went to' { (Req 'POST' '/api/inspect' @{ dir = $site }).json.linked -eq 'new-brand-new' }
  Check 'bad site name refused' { (Act @{ act = 'deploy'; dir = $site; newName = 'Bad Name!'; team = 'team1' }).err -eq 'name' }
  Check 'no target refused' { (Act @{ act = 'deploy'; dir = $site }).err -eq 'target' }

  Put (Join-Path $site 'server.pem')
  ResetCalls
  $r = Act @{ act = 'deploy'; dir = $site; siteId = 's1'; ackSecrets = $true }
  Check 'key file blocks even when acknowledged' { $r.err -eq 'keys' -and @($r.files) -contains 'server.pem' -and @(Cmds).Count -eq 0 }
  Remove-Item -LiteralPath (Join-Path $site 'server.pem')
  Put (Join-Path $site 'reset-password.js')
  Check 'suspicious name needs a yes' { (Act @{ act = 'deploy'; dir = $site; siteId = 's1' }).err -eq 'suspicious' -and @(Cmds).Count -eq 0 }
  Check 'a bare true is not a list of acknowledged files' { (Act @{ act = 'deploy'; dir = $site; siteId = 's1'; ackSecrets = $true }).err -eq 'suspicious' }
  Check 'acknowledged suspicious name goes through' { (Act @{ act = 'deploy'; dir = $site; siteId = 's1'; ackSecrets = @('reset-password.js') }).ok }
  Put (Join-Path $site 'secret-new.txt')
  ResetCalls
  $r = Act @{ act = 'deploy'; dir = $site; siteId = 's1'; ackSecrets = @('reset-password.js') }
  Check 'a file that appeared after the list was shown is refused' { $r.err -eq 'suspicious' -and @($r.files) -contains 'secret-new.txt' -and @(Cmds).Count -eq 0 }
  Remove-Item -LiteralPath (Join-Path $site 'secret-new.txt')
  Check 'kit folder refused by server' { (Act @{ act = 'deploy'; dir = $kit; siteId = 's1' }).err -eq 'folder' }
  Check 'file path refused by server' { (Act @{ act = 'deploy'; dir = (Join-Path $site 'index.html'); siteId = 's1' }).err -eq 'folder' }

  # --- deploy: projects that build ---
  $proj = MkDir2 (Join-Path $tmp 'proj')
  Put (Join-Path $proj 'netlify.toml') "[build]`r`ncommand = `"npm run build`"`r`npublish = `"out`"`r`n"
  Put (Join-Path $proj 'package.json') '{}'
  ResetCalls
  Check 'deploy before build is refused' { (Act @{ act = 'deploy'; dir = $proj; siteId = 's1' }).err -eq 'build-first' -and @(Cmds).Count -eq 0 }
  Check 'parts need a yes' { (Act @{ act = 'parts'; dir = $proj }).err -eq 'confirm' }
  Check 'parts installed' { (Act @{ act = 'parts'; dir = $proj; confirm = 'YES' }).ok -and (Test-Path -LiteralPath (Join-Path $proj 'node_modules')) }
  Check 'build needs a yes' { (Act @{ act = 'build'; dir = $proj; siteId = 's1'; command = 'npm run build' }).err -eq 'confirm' }
  Ctl @{ buildNoOutput = $true }
  Check 'build without output is a failure' { $b = Act @{ act = 'build'; dir = $proj; siteId = 's1'; command = 'npm run build'; confirm = 'YES' }; -not $b.ok -and $b.error -eq 'nooutput' }
  Ctl @{}
  ResetCalls
  $b = Act @{ act = 'build'; dir = $proj; siteId = 's1'; command = 'npm run build'; confirm = 'YES' }
  Check 'the shown command is run in the folder, result scanned' { $b.ok -and $b.result.scan.count -eq 1 -and @(Calls)[-1].argv[0] -eq 'build' -and @(Calls)[-1].cwd -eq $proj }
  $r = Act @{ act = 'deploy'; dir = $proj; siteId = 's1' }
  $d = @(Calls | Where-Object { $_.argv[0] -eq 'deploy' })[-1]
  Check 'built folder is what gets uploaded' { $r.ok -and (@($d.files) -join ',') -ceq 'index.html' -and $d.argv -contains '--no-build' }
  Ctl @{ buildMakesKey = $true }
  [void](Act @{ act = 'build'; dir = $proj; siteId = 's1'; command = 'npm run build'; confirm = 'YES' })
  Ctl @{}
  Check 'key file in build output blocks' { (Act @{ act = 'deploy'; dir = $proj; siteId = 's1' }).err -eq 'keys' }

  $quoted = MkDir2 (Join-Path $tmp 'quoted')
  Put (Join-Path $quoted 'netlify.toml') "[build]`r`ncommand = `"mkdir out && echo \`"a b\`" & echo done>out\\index.html`"`r`npublish = `"out`"`r`n"
  $b = Act @{ act = 'build'; dir = $quoted; command = 'mkdir out && echo "a b" & echo done>out\index.html'; confirm = 'YES' }
  Check 'a command with quotes and && runs exactly as shown' { $b.ok -and $b.log -match '"a b"' -and (Test-Path -LiteralPath (Join-Path $quoted 'out\index.html')) }

  # what runs and what goes up is what was shown
  $swap = MkDir2 (Join-Path $tmp 'swap')
  Put (Join-Path $swap 'netlify.toml') "[build]`r`ncommand = `"echo new>ran.txt`"`r`npublish = `"out`"`r`n"
  Check 'a command that changed since it was shown is not run' { (Act @{ act = 'build'; dir = $swap; command = 'echo old'; confirm = 'YES' }).err -eq 'changed' -and -not (Test-Path -LiteralPath (Join-Path $swap 'ran.txt')) }
  Put (Join-Path $quoted 'netlify.toml') "[build]`r`ncommand = `"echo x`"`r`npublish = `"other`"`r`n"
  Put (Join-Path $quoted 'other\index.html')
  ResetCalls
  Check 'a publish folder that changed since the build is not uploaded' { (Act @{ act = 'deploy'; dir = $quoted; siteId = 's1' }).err -eq 'build-first' -and @(Cmds).Count -eq 0 }
  Put (Join-Path $proj 'npm.cmd') "@echo planted> `"%~dp0planted.txt`""
  ResetCalls
  $b = Act @{ act = 'build'; dir = $proj; siteId = 's1'; command = 'npm run build'; confirm = 'YES' }
  Check 'an npm.cmd lying in the folder does not replace npm' { $b.ok -and @(Cmds) -contains 'build' -and -not (Test-Path -LiteralPath (Join-Path $proj 'planted.txt')) }
  Remove-Item -LiteralPath (Join-Path $proj 'npm.cmd')

  # --- failures are failures (review focus 3 and 4) ---
  Remove-Item -LiteralPath (Join-Path $site 'reset-password.js')
  Ctl @{ fail = '401' }
  Check 'expired login asks to log in again' { $r = Act @{ act = 'deploy'; dir = $site; siteId = 's1' }; -not $r.ok -and $r.error -eq 'relogin' }
  Ctl @{ fail = 'net' }
  Check 'no internet is reported' { $r = Act @{ act = 'sites' }; -not $r.ok -and $r.error -eq 'network' }
  Ctl @{ fail = 'exit1' }
  Check 'exit code 1 is never success' { $r = Act @{ act = 'deploy'; dir = $site; siteId = 's1' }; -not $r.ok -and $r.error -eq 'failed' -and -not $r.result }

  # a failed upload after a new site was made must not leave a pile of empty sites
  $again = MkDir2 (Join-Path $tmp 'again')
  Put (Join-Path $again 'index.html')
  Ctl @{ failDeploy = $true }
  $r = Act @{ act = 'deploy'; dir = $again; newName = 'half-done'; team = 'team1' }
  Check 'the new site of a failed upload is remembered' { -not $r.ok -and (Req 'POST' '/api/inspect' @{ dir = $again }).json.linked -eq 'new-half-done' }

  # a build error is not a netlify "site not found"
  Ctl @{ buildFail = 'Module not found: Error: Cannot resolve ./x (401 modules)' }
  Check 'a build error is reported as a plain failure' { $b = Act @{ act = 'build'; dir = $proj; siteId = 's1'; command = 'npm run build'; confirm = 'YES' }; -not $b.ok -and $b.error -eq 'failed' }
  Ctl @{}

  # --- practice ---
  Ctl @{}
  ResetCalls
  $r = Act @{ act = 'practice' }
  $d = @(Calls | Where-Object { $_.argv[0] -eq 'deploy' })[0]
  Check 'practice creates a site and previews sample-site' { $r.ok -and @(Cmds) -contains 'sites:create' -and $d.cwd.StartsWith($work) -and @($d.files) -contains 'index.html' -and $d.argv -notcontains '--prod' }
  ResetCalls
  [void](Act @{ act = 'practice' })
  Check 'practice reuses the site' { @(Cmds) -notcontains 'sites:create' }
  $old = (ConvertFrom-Json -InputObject (Get-Content -LiteralPath (Join-Path $data 'practice.json') -Raw)).siteId
  Ctl @{ staleSite = $old }
  ResetCalls
  $r = Act @{ act = 'practice' }
  Check 'deleted practice site is recreated once' { $r.ok -and @(Cmds | Where-Object { $_ -eq 'sites:create' }).Count -eq 1 }

  foreach ($n in @('a.pem', 'my-secret.txt')) {
    Put (Join-Path $kit "sample-site\$n")
    ResetCalls
    $r = Act @{ act = 'practice' }
    Check "practice checks sample-site too ($n)" { $r.refused -and @($r.files) -contains $n -and @(Cmds).Count -eq 0 }
    Remove-Item -LiteralPath (Join-Path $kit "sample-site\$n")
  }

  Put (Join-Path $kit 'sample-site\netlify\edge-functions\x.js')
  ResetCalls
  $r = Act @{ act = 'practice' }
  Check 'practice refuses edge code in sample-site' { $r.refused -and @(Cmds).Count -eq 0 }
  Remove-Item -LiteralPath (Join-Path $kit 'sample-site\netlify') -Recurse -Force
  Put (Join-Path $site 'netlify\edge-functions\x.js')
  ResetCalls
  Check 'the server refuses a folder with server code' { (Act @{ act = 'deploy'; dir = $site; siteId = 's1' }).err -eq 'folder' -and @(Cmds).Count -eq 0 }
  Remove-Item -LiteralPath (Join-Path $site 'netlify') -Recurse -Force

  # --- one job at a time ---
  Ctl @{ slow = 2500 }
  $first = Req 'POST' '/api/run' @{ act = 'deploy'; dir = $site; siteId = 's1' }
  $second = Req 'POST' '/api/run' @{ act = 'sites' }
  Check 'second action while busy is refused' { $first.code -eq 200 -and $second.code -eq 409 }
  for ($i = 0; $i -lt 100 -and (Req 'GET' '/api/job').json.running; $i++) { Start-Sleep -Milliseconds 100 }
  Ctl @{}

  Check 'logout' { (Act @{ act = 'logout' }).ok }

  # --- uninstall (Task 4). Guard: never run it unless everything is redirected. ---
  if ($env:APPDATA.StartsWith($tmp) -and $env:USERPROFILE.StartsWith($tmp) -and $env:LOCALAPPDATA.StartsWith($tmp) -and $env:npm_config_prefix.StartsWith($tmp)) {
    Put (Join-Path $appdata 'netlify\Config\config.json') '{"userId":"u1","users":{"u1":{"name":"Tester","auth":{"token":"t"}}}}'
    Check 'info: logged in with name' { $n = (Req 'GET' '/api/info').json.login; $n.in -and $n.name -eq 'Tester' }
    $pv = (Req 'GET' '/api/removal-preview').json
    Check 'removal preview lists what exists' { @($pv.items | Where-Object { $_.exists }).Count -ge 2 }
    Check 'uninstall without YES does nothing' { (Act @{ act = 'uninstall'; confirm = 'yes' }).err -eq 'confirm' -and (Test-Path -LiteralPath $cli) }
    & "$env:ComSpec" /d /c "`"$(Join-Path $kit 'UNINSTALL.bat')`" --gui" | Out-Null
    Check 'UNINSTALL.bat --gui without YES exits 9 and keeps files' { $LASTEXITCODE -eq 9 -and (Test-Path -LiteralPath $cli) }
    $r = Act @{ act = 'uninstall'; confirm = 'YES' }
    Check 'removal preview names the helper notes' { @($pv.items | Where-Object { $_.path -eq $data -and $_.exists }).Count -eq 1 }
    Check 'uninstall removes and verifies' { $r.ok -and -not (Test-Path -LiteralPath $cli) -and -not (Test-Path -LiteralPath (Join-Path $appdata 'netlify')) }
    Check 'the helper notes are removed too' { -not (Test-Path -LiteralPath $data) }
  } else { $script:fail++; Write-Host 'FAIL environment is not redirected; uninstall tests skipped' }

  [void](Req 'POST' '/api/quit')
  Check 'quit ends the server' { $proc.WaitForExit(8000) }
} finally {
  if ($proc -and -not $proc.HasExited) { $proc.Kill() }
  foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) }
  Start-Sleep -Milliseconds 500
  Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "server: $($script:pass) passed, $($script:fail) failed"
if ($script:fail) { exit 1 }
