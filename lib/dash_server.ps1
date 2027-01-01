# Dashboard server of the Netlify One-Click Kit. Listens on 127.0.0.1 only.
# Started by lib\open_dashboard.bat. Writes <WorkDir>\ready ("port token") or <WorkDir>\fail.
# KIT_* environment variables exist for tests\dashboard.
param(
  [string]$Screen = 'home',
  [Parameter(Mandatory = $true)][string]$WorkDir
)
$ErrorActionPreference = 'Stop'
$lib = Split-Path -Parent $MyInvocation.MyCommand.Path
$kit = Split-Path -Parent $lib
. (Join-Path $lib 'dash_rules.ps1')
. (Join-Path $lib 'dash_publish.ps1')
. (Join-Path $lib 'dash_manage.ps1')
. (Join-Path $lib 'dash_local.ps1')
if ($Screen -notmatch '^(home|install|remove)$') { $Screen = 'home' }

$dataDir = if ($env:KIT_DATA_DIR) { $env:KIT_DATA_DIR } else { Join-Path $env:LOCALAPPDATA 'NetlifyOneClickKit' }
$script:task = $null
$script:taskSeq = 0
$script:built = @{}
# the only folder netlify-cli is ever run in for an upload
$stageDir = Join-Path $WorkDir 'stage'
$script:staged = ''
$script:lastPing = Get-Date
$script:byeAt = $null
$script:browser = $null
$script:quit = $false
$script:listener = $null
$script:nodeInfo = $null
$script:served = $false

function Write-Mark([string]$name, [string]$text) {
  try { [IO.File]::WriteAllText((Join-Path $WorkDir $name), $text) } catch {}
}

# ---------- finding tools ----------
function Update-Path {
  if ($env:KIT_NO_FRESH_PATH) { return }
  $m = [Environment]::ExpandEnvironmentVariables([string][Environment]::GetEnvironmentVariable('Path', 'Machine'))
  $u = [Environment]::ExpandEnvironmentVariables([string][Environment]::GetEnvironmentVariable('Path', 'User'))
  $all = New-Object System.Collections.ArrayList
  foreach ($part in (($env:Path + ';' + $m + ';' + $u) -split ';')) {
    if ($part -and (-not $all.Contains($part))) { [void]$all.Add($part) }
  }
  $env:Path = $all -join ';'
}

function Find-Tool([string]$name) {
  $c = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($c) { return $c.Source }
  return $null
}

function Find-Node {
  if ($env:KIT_NODE) { if (Test-Path -LiteralPath $env:KIT_NODE) { return $env:KIT_NODE } else { return $null } }
  return Find-Tool 'node.exe'
}

# netlify-cli's own entry file, so we can run it without going through cmd.exe
function Find-Cli {
  if ($env:KIT_NETLIFY_JS) { if (Test-Path -LiteralPath $env:KIT_NETLIFY_JS) { return $env:KIT_NETLIFY_JS } else { return $null } }
  $rel = 'node_modules\netlify-cli\bin\run.js'
  $bases = @()
  if ($env:npm_config_prefix) { $bases += $env:npm_config_prefix }
  $bases += (Join-Path $env:APPDATA 'npm')
  $cmd = Find-Tool 'netlify.cmd'
  if ($cmd) { $bases += (Split-Path -Parent $cmd) }
  foreach ($b in $bases) { $p = Join-Path $b $rel; if (Test-Path -LiteralPath $p) { return $p } }
  $npm = Find-Tool 'npm.cmd'
  if ($npm) {
    try {
      $pre = (& $npm config get prefix 2>$null | Select-Object -First 1)
      if ($pre) { $p = Join-Path $pre.Trim() $rel; if (Test-Path -LiteralPath $p) { return $p } }
    } catch {}
  }
  return $null
}

function Find-Winget {
  if ($env:KIT_WINGET) { if (Test-Path -LiteralPath $env:KIT_WINGET) { return $env:KIT_WINGET } else { return $null } }
  $w = Find-Tool 'winget.exe'
  if ($w) { return $w }
  $p = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
  if (Test-Path -LiteralPath $p) { return $p }
  return $null
}

function Get-NodeInfo {
  $exe = Find-Node
  if (-not $exe) { return @{ found = $false; version = ''; ok = $false } }
  if ($script:nodeInfo -and $script:nodeInfo.path -eq $exe -and $script:nodeInfo.info.ok) { return $script:nodeInfo.info }
  $v = ''
  try { $v = [string](& $exe -v | Select-Object -First 1) } catch {}
  $ok = $false
  if ($v -match '^v(\d+)\.(\d+)\.(\d+)') { $ok = ([version]"$($matches[1]).$($matches[2]).$($matches[3])") -ge ([version]'22.13.0') }
  $info = @{ found = $true; version = $v; ok = $ok }
  $script:nodeInfo = @{ path = $exe; info = $info }
  return $info
}

function Get-CliInfo {
  $js = Find-Cli
  if (-not $js) { return @{ found = $false; version = '' } }
  $v = ''
  $pkg = Join-Path (Split-Path -Parent (Split-Path -Parent $js)) 'package.json'
  if (Test-Path -LiteralPath $pkg) { try { $v = [string](ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($pkg))).version } catch {} }
  return @{ found = $true; version = $v }
}

# same check as lib\start.ps1; only the display name ever leaves this function
function Get-LoginInfo {
  if ($env:NETLIFY_AUTH_TOKEN) { return @{ in = $true; name = '' } }
  $cfg = Join-Path $env:APPDATA 'netlify\Config\config.json'
  if (-not (Test-Path -LiteralPath $cfg)) { return @{ in = $false; name = '' } }
  try {
    $txt = [IO.File]::ReadAllText($cfg)
    try {
      $o = ConvertFrom-Json -InputObject $txt
      $u = if ($o.userId -and $o.users) { $o.users.($o.userId) } else { $null }
      # no token here does not mean logged out: a login typed in a black window is kept by Windows (Credential Manager)
      if ($u -and $u.auth) { return @{ in = $true; name = [string]$u.name } }
    } catch {
      if ($txt -match '"userId"\s*:\s*"[^"]+"' -and $txt -match '"auth"\s*:') { return @{ in = $true; name = '' } }
    }
  } catch {}
  return @{ in = $false; name = '' }
}

# ---------- what the window remembers: which folder went to which site (no secrets) ----------
function Get-SavedSites {
  $f = Join-Path $dataDir 'folders.json'
  if (-not (Test-Path -LiteralPath $f)) { return @() }
  try { $list = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($f)); return @($list | Where-Object { $_.dir -and $_.siteId }) } catch { return @() }
}

function Save-Site([string]$dir, [string]$siteId) {
  if (-not $dir -or $siteId -notmatch '^[A-Za-z0-9-]+$') { return }
  try {
    $list = @(Get-SavedSites | Where-Object { $_.dir -ine $dir }) + @{ dir = $dir; siteId = $siteId }
    [void][IO.Directory]::CreateDirectory($dataDir)
    [IO.File]::WriteAllText((Join-Path $dataDir 'folders.json'), (ConvertTo-Json -InputObject @($list) -Compress))
  } catch {}
}

function Get-SiteForFolder([string]$dir) {
  $id = Get-LinkedSiteId $dir
  if ($id) { return $id }
  $hit = Get-SavedSites | Where-Object { $_.dir -ieq $dir } | Select-Object -Last 1
  if ($hit) { return [string]$hit.siteId }
  return $null
}

# ---------- opening things outside ----------
function Open-Outside([string]$file, [string]$argLine) {
  if ($env:KIT_OPEN_LOG) { [IO.File]::AppendAllText($env:KIT_OPEN_LOG, "$file $argLine`r`n", [Text.Encoding]::UTF8); return }
  if ($argLine) { Start-Process -FilePath $file -ArgumentList $argLine } else { Start-Process -FilePath $file }
}

# ---------- running one action at a time ----------
# Windows command line quoting (what node.exe parses). No cmd.exe is involved.
function ConvertTo-ArgString([string[]]$a) {
  return (($a | ForEach-Object {
        if ($_ -ne '' -and $_ -notmatch '[\s"]') { $_ }
        else { '"' + (($_ -replace '(\\*)"', '$1$1\"') -replace '(\\+)$', '$1$1') + '"' }
      }) -join ' ')
}

function New-NodeStep([string[]]$cliArgs, [string]$cwd, [scriptblock]$take) {
  return @{ file = (Find-Node); args = (ConvertTo-ArgString (@((Find-Cli)) + $cliArgs)); cwd = $cwd; enc = 65001; take = $take }
}

function New-BatStep([string]$bat, [string]$tail, [scriptblock]$take) {
  return @{ file = $env:ComSpec; args = ('/d /s /c ""' + $bat + '" ' + $tail + '"'); cwd = $kit; enc = 949; take = $take }
}

# a hidden program with no keyboard input; its output goes to two files
function Start-Piped($step, [string]$outFile, [string]$errFile) {
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $step.file
  $psi.Arguments = $step.args
  $psi.WorkingDirectory = $step.cwd
  $psi.UseShellExecute = $false
  $psi.CreateNoWindow = $true
  $psi.RedirectStandardInput = $true
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  if ($step.env) { foreach ($k in $step.env.Keys) { $psi.EnvironmentVariables[$k] = $step.env[$k] } }
  $r = @{ outFile = $outFile; errFile = $errFile }
  $r.outStream = New-Object IO.FileStream($outFile, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::Read, 1)
  $r.errStream = New-Object IO.FileStream($errFile, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::Read, 1)
  $p = [System.Diagnostics.Process]::Start($psi)
  $p.StandardInput.Close()
  $r.copies = @($p.StandardOutput.BaseStream.CopyToAsync($r.outStream), $p.StandardError.BaseStream.CopyToAsync($r.errStream))
  $r.proc = $p
  return $r
}

function Start-Step {
  $t = $script:task
  $step = $t.steps.Dequeue()
  $t.step = $step
  $script:taskSeq++
  $run = Start-Piped $step (Join-Path $WorkDir ("out-" + $script:taskSeq + ".log")) (Join-Path $WorkDir ("err-" + $script:taskSeq + ".log"))
  foreach ($k in $run.Keys) { $t[$k] = $run[$k] }
}

function Read-Shared([string]$path, [int]$codepage, [int]$tail = 0) {
  if (-not $path -or -not (Test-Path -LiteralPath $path)) { return '' }
  $fs = New-Object IO.FileStream($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
  try {
    if ($tail -and $fs.Length -gt $tail) { [void]$fs.Seek(-$tail, [IO.SeekOrigin]::End) }
    return (New-Object IO.StreamReader($fs, [Text.Encoding]::GetEncoding($codepage))).ReadToEnd()
  } finally { $fs.Close() }
}

# never let tokens or e-mail addresses reach the screen
function Hide-Private([string]$s) {
  $s = $s -replace '\x1B\[[0-9;]*[A-Za-z]', ''
  $s = $s -replace '(?<![A-Za-z0-9._%+-])[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}', '(email)'
  return ($s -replace '\bnf[a-z]_[A-Za-z0-9_-]{8,}', '(key)')
}

function Get-ErrorKind([string]$text, [string]$act) {
  # npm and build logs are full of words like "not found" or "401" that have nothing to do with Netlify
  if ($act -eq 'parts' -or $act -eq 'build') {
    if ($text -cmatch 'JSONHTTPError: Unauthorized') { return 'relogin' }
    if ($text -match 'ENOTFOUND|ETIMEDOUT|ECONNRESET|ECONNREFUSED|EAI_AGAIN|ENETUNREACH') { return 'network' }
    return 'failed'
  }
  # a full upload prints the project's own build output too: only netlify's own words count
  if ($act -eq 'full') {
    if ($text -cmatch 'JSONHTTPError: Unauthorized|Error:\s+Unauthorized') { return 'relogin' }
    if ($text -match 'ENOTFOUND|ETIMEDOUT|ECONNRESET|ECONNREFUSED|EAI_AGAIN|ENETUNREACH') { return 'network' }
    if ($text -cmatch 'Project not found|JSONHTTPError: Not Found') { return 'notfound' }
    return 'failed'
  }
  if ($text -match '(?i)\b401\b|unauthorized|authentication required|access denied') { return 'relogin' }
  if ($text -match 'ENOTFOUND|ETIMEDOUT|ECONNRESET|ECONNREFUSED|EAI_AGAIN|ENETUNREACH') { return 'network' }
  if ($text -match '(?i)not found') { return 'notfound' }
  return 'failed'
}

function Stop-Task2([bool]$ok, [string]$err) {
  $t = $script:task
  $t.running = $false
  $t.ok = $ok
  $t.error = $err
  Remove-UploadStage $stageDir
  if (-not $ok) { $t.result = $null }
  if ($t.mutex) { try { $t.mutex.ReleaseMutex() } catch {}; $t.mutex.Dispose(); $t.mutex = $null }
}

# ends the running program and removes its raw output, which can hold the account e-mail
function Stop-Running($t, [string]$why) {
  try { & "$env:SystemRoot\System32\taskkill.exe" /PID $t.proc.Id /T /F | Out-Null; [void]$t.proc.WaitForExit(3000) } catch {}
  foreach ($c in $t.copies) { try { [void]$c.Wait(1000) } catch {} }
  try { $t.outStream.Dispose(); $t.errStream.Dispose() } catch {}
  Remove-Item -LiteralPath $t.outFile, $t.errFile -Force -ErrorAction SilentlyContinue
  $t.proc = $null
  Stop-Task2 $false $why
}

# a lookup that never answers would hold the only job slot, so it is given up after a while
function Stop-HungTask($t) {
  if ($t.act -notmatch '^(login|login-check|logout|sites|teams|site-[a-z-]+)\z') { return }
  $limit = if ($env:KIT_SHORT_LIMIT) { [int]$env:KIT_SHORT_LIMIT } else { 180 }
  if (((Get-Date) - $t.started).TotalSeconds -lt $limit) { return }
  Stop-Running $t 'timeout'
}

function Step-Task {
  $t = $script:task
  if (-not $t -or -not $t.running -or -not $t.proc) { return }
  if (-not $t.proc.HasExited) { Stop-HungTask $t; return }
  # grandchildren can keep the pipes open, so do not wait forever
  foreach ($c in $t.copies) { try { [void]$c.Wait(3000) } catch {} }
  $t.outStream.Dispose(); $t.errStream.Dispose()
  $code = $t.proc.ExitCode
  $out = Read-Shared $t.outFile $t.step.enc
  $all = $out + "`n" + (Read-Shared $t.errFile $t.step.enc)
  if ($t.showLog) { $t.log += (Hide-Private $all); if ($t.log.Length -gt 100000) { $t.log = $t.log.Substring($t.log.Length - 100000) } }
  $t.proc = $null
  # raw output can hold the account e-mail: keep it no longer than needed
  Remove-Item -LiteralPath $t.outFile, $t.errFile -Force -ErrorAction SilentlyContinue
  try {
    $err = $null
    if ($code -ne 0 -and -not $t.step.optional) {
      $kind = if ($t.full) { 'full' } else { $t.act }
      $err = if ($t.exitMap -and $t.exitMap.ContainsKey($code)) { $t.exitMap[$code] } else { Get-ErrorKind $all $kind }
      if ($err -eq 'notfound' -and $t.step.site) { Add-SiteCheck $t; Start-Step; return }
      if ($t.retry -and $err -eq 'notfound') { $again = $t.retry; $t.retry = $null; & $again $t; Start-Step; return }
    } elseif ($code -eq 0 -and $t.step.take) {
      $err = & $t.step.take $t $out
    }
    if ($err) { Stop-Task2 $false $err }
    elseif ($t.steps.Count -gt 0) { Start-Step }
    else { Stop-Task2 $true $null }
  } catch {
    Stop-Task2 $false 'badoutput'
  }
}

function Start-Task2([string]$act, [object[]]$steps, [hashtable]$extra) {
  $m = New-Object Threading.Mutex($false, 'Local\NetlifyKitDashboardJob')
  $got = $false
  try { $got = $m.WaitOne(0) } catch [Threading.AbandonedMutexException] { $got = $true }
  if (-not $got) { $m.Dispose(); return $false }
  $q = New-Object System.Collections.Queue
  foreach ($s in $steps) { $q.Enqueue($s) }
  $script:task = @{ id = ($script:taskSeq + 1); act = $act; steps = $q; running = $true; ok = $false; error = $null; log = ''; result = $null; mutex = $m; showLog = $false; proc = $null; exitMap = $null; retry = $null; started = (Get-Date) }
  if ($extra) { foreach ($k in $extra.Keys) { $script:task[$k] = $extra[$k] } }
  try { Start-Step } catch { Stop-Task2 $false 'start' }
  return $true
}

function Get-TaskState {
  $t = $script:task
  if (-not $t) { return @{ id = 0; act = ''; running = $false; ok = $false; log = ''; result = $null; error = $null } }
  $log = $t.log
  if ($t.running -and $t.showLog) { $log += (Hide-Private (Read-Shared $t.outFile $t.step.enc 100000)) + (Hide-Private (Read-Shared $t.errFile $t.step.enc 100000)) }
  if ($log.Length -gt 20000) { $log = $log.Substring($log.Length - 20000) }
  return @{ id = $t.id; act = $t.act; running = $t.running; ok = $t.ok; log = $log; result = $t.result; error = $t.error }
}

# netlify prints pretty JSON, sometimes followed by plain text lines
function Get-LastJson([string]$text) {
  $lines = @($text -split "`r?`n")
  for ($a = 0; $a -lt $lines.Count; $a++) {
    if ($lines[$a] -notmatch '^[\{\[]') { continue }
    for ($b = $lines.Count - 1; $b -ge $a; $b--) {
      if ($lines[$b] -notmatch '[\}\]]\s*$') { continue }
      try { $o = ConvertFrom-Json -InputObject (($lines[$a..$b]) -join "`n"); return , $o } catch {}
    }
  }
  throw 'no-json'
}

# ---------- actions ----------
function Get-DeployArgs([string]$siteId, [string]$dir, [bool]$prod) {
  $a = @('deploy', '--site', $siteId, '--no-build', '--dir', $dir, '--json')
  if ($prod) { $a += '--prod' }
  return $a
}

$takeDeploy = {
  param($t, $out)
  $j = Get-DeployJson $out
  $url = if ($t.prod) { [string]$j.url } else { [string]$j.deploy_url }
  if (-not $url) { return 'badoutput' }
  if (-not $t.practice) { Save-Site $t.folder ([string]$j.site_id) }
  $t.result = @{ url = $url; prod = $t.prod; siteId = [string]$j.site_id; siteName = [string]$j.site_name; logs = [string]$j.logs }
  return $null
}

$takeCreated = {
  param($t, $out)
  $id = [string](Get-LastJson $out).id
  if (-not $id) { return 'badoutput' }
  if ($t.practice) {
    [void][IO.Directory]::CreateDirectory($dataDir)
    [IO.File]::WriteAllText((Join-Path $dataDir 'practice.json'), (ConvertTo-Json @{ siteId = $id } -Compress))
  } else {
    # remember it now: if the upload fails, the next try uses this site instead of making another
    Save-Site $t.folder $id
  }
  $t.steps.Enqueue((New-DeployStep $t $id))
  return $null
}

function New-SiteStep([string]$name, [string]$team, [string]$cwd) {
  return New-NodeStep @('sites:create', '--name', $name, '-a', $team, '--disable-linking', '--json') $cwd $takeCreated
}

function New-PracticeTeamStep([string]$cwd) {
  return New-NodeStep @('api', 'listAccountsForUser') $cwd {
    param($t, $out)
    $teams = Get-LastJson $out
    $slug = [string]@($teams)[0].slug
    if (-not $slug) { return 'noteam' }
    $name = 'practice-' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $t.steps.Enqueue((New-SiteStep $name $slug $t.cwd))
    return $null
  }
}

# Returns @{code; body} when refused, or $null when the action started.
function Invoke-Act($b) {
  $act = [string]$b.act
  if ($act -notmatch '^(node-install|install|uninstall|login|login-check|logout|sites|teams|parts|build|deploy|practice|local-parts|site-env|site-env-set|site-env-unset|site-deploys|site-functions|site-logs|site-create)\z') { return Refuse 'act' }
  if ($script:task -and $script:task.running) { return Refuse 'busy' 409 }
  Update-Path
  $script:nodeInfo = $null
  $steps = @()
  $extra = @{}

  if ($act -eq 'node-install') {
    $wg = Find-Winget
    if (-not $wg) { return Refuse 'nowinget' }
    $ids = 'install --id OpenJS.NodeJS.LTS --exact --silent --accept-source-agreements --accept-package-agreements'
    $take = {
      param($t, $out)
      Update-Path
      $script:nodeInfo = $null
      if (-not (Get-NodeInfo).ok) { return 'nonode' }
      return $null
    }
    $steps = @(@{ file = $env:ComSpec; args = ('/d /s /c ""' + $wg + '" ' + $ids + '"'); cwd = $kit; enc = 65001; take = $take })
    $extra = @{ showLog = $true }
  } elseif ($act -eq 'install') {
    # a server still running would keep files of the tool open, and would stay behind unnoticed
    Stop-Local
    $take = {
      param($t, $out)
      $js = Find-Cli
      if (-not $js -or -not (Find-Node)) { return 'notfound-after' }
      $t.steps.Enqueue((New-NodeStep @('--version') $kit { param($t, $out) $t.result = @{ version = ([string]$out).Trim() }; return $null }))
      return $null
    }
    $steps = @((New-BatStep (Join-Path $kit 'INSTALL.bat') '--gui' $take))
    $extra = @{ showLog = $true; exitMap = @{ 2 = 'nonode'; 3 = 'failed' } }
  } elseif ($act -eq 'uninstall') {
    if ([string]$b.confirm -cne 'YES') { return Refuse 'confirm' }
    Stop-Local
    $take = {
      param($t, $out)
      Remove-Item -LiteralPath $dataDir -Recurse -Force -ErrorAction SilentlyContinue
      $left = @((Get-RemovalItems) | Where-Object { $_.exists })
      if ($left.Count -gt 0) { $t.result = $null; return 'leftover' }
      return $null
    }
    $steps = @((New-BatStep (Join-Path $kit 'UNINSTALL.bat') '--gui YES' $take))
    $extra = @{ showLog = $true; exitMap = @{ 1 = 'leftover' } }
  } else {
    if (-not (Find-Node)) { return Refuse 'nonode' }
    if (-not (Find-Cli)) { return Refuse 'nocli' }

    if ($act -eq 'login') {
      $steps = @((New-NodeStep @('login', '--request', 'Netlify kit', '--json') $kit {
            param($t, $out)
            $j = Get-LastJson $out
            $url = [string]$j.url
            if ($url -notmatch '^https://app\.netlify\.com/[A-Za-z0-9._~:/?#@!$&+,;=%-]+$') { return 'badoutput' }
            $t.result = @{ url = $url; ticket = [string]$j.ticket_id }
            Open-Outside $url ''
            return $null
          }))
    } elseif ($act -eq 'login-check') {
      $ticket = [string]$b.ticket
      if ($ticket -notmatch '^[A-Za-z0-9_-]{1,200}\z') { return Refuse 'ticket' }
      $steps = @((New-NodeStep @('login', '--check', $ticket, '--json') $kit {
            param($t, $out)
            $j = Get-LastJson $out
            $t.result = @{ status = [string]$j.status; name = [string]$j.user.name }
            return $null
          }))
    } elseif ($act -eq 'logout') {
      $steps = @((New-NodeStep @('logout') $kit $null))
    } elseif ($act -eq 'sites') {
      $steps = @((New-NodeStep @('sites:list', '--json') $kit {
            param($t, $out)
            # with no sites at all (a new account) the tool prints nothing, even with --json
            $list = @()
            if ($out.Trim()) { $list = Get-LastJson $out }
            $t.result = @(@($list) | ForEach-Object {
                $u = if ($_.ssl_url) { $_.ssl_url } else { $_.url }
                @{ id = [string]$_.id; name = [string]$_.name; url = [string]$u; admin = [string]$_.admin_url }
              })
            return $null
          }))
    } elseif ($act -eq 'teams') {
      $steps = @((New-NodeStep @('api', 'listAccountsForUser') $kit {
            param($t, $out)
            $list = Get-LastJson $out
            $t.result = @(@($list) | ForEach-Object { @{ slug = [string]$_.slug; name = [string]$_.name } })
            return $null
          }))
    } elseif ($act -eq 'practice') {
      $dir = Join-Path $kit 'sample-site'
      if (Test-ServerCode $dir) { return Refuse 'edge' 400 $null '연습용 폴더(sample-site)에 원래 없던 실행 코드(functions)가 있어요. 그 파일을 옮긴 뒤 다시 해 주세요.' }
      $no = Copy-Upload $dir $dir '' @() '연습용 폴더(sample-site)에 올리면 안 되는 파일이 있거나 비어 있어요. 원래 파일만 남기고 다시 해 주세요.'
      if ($no) { return $no }
      $extra = @{ practice = $true; folder = $dir; dir = $script:staged; cwd = $stageDir; prod = $false }
      $saved = ''
      $pf = Join-Path $dataDir 'practice.json'
      if (Test-Path -LiteralPath $pf) { try { $saved = [string](ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($pf))).siteId } catch {} }
      if ($saved -match '^[A-Za-z0-9-]+$') {
        $steps = @((New-DeployStep $extra $saved))
        # the remembered practice site was deleted on the web: forget it and make a new one, once
        $extra.retry = {
          param($t)
          Remove-Item -LiteralPath (Join-Path $dataDir 'practice.json') -Force -ErrorAction SilentlyContinue
          $t.steps.Clear()
          $t.steps.Enqueue((New-PracticeTeamStep $t.cwd))
        }
      } else {
        $steps = @((New-PracticeTeamStep $stageDir))
      }
    } elseif ($act -like 'site-*') {
      $r = Get-ManageRequest $b
      if ($r.no) { return $r.no }
      $steps = $r.steps
      $extra = $r.extra
    } elseif ($act -eq 'local-parts') {
      $f = Get-LocalFolder ([string]$b.dir)
      if (-not $f.ok) { return Refuse 'folder' 400 $null $f.message }
      if (-not $f.needsParts) { return Refuse 'noparts' }
      if ([string]$b.confirm -cne 'YES') { return Refuse 'confirm' }
      $steps = @((New-PartsStep $f.dir))
      if (-not $steps[0]) { return Refuse 'nonpm' }
      $extra = @{ showLog = $true }
    } else {
      # parts / build / deploy all work on a folder the user chose: check it again, every time
      $v = Test-DeployFolder ([string]$b.dir) $kit
      if (-not $v.ok) { return Refuse 'folder' 400 $null $v.message }
      $dir = Get-FullDir ([string]$b.dir)

      if ($act -eq 'parts') {
        if (-not $v.needsParts) { return Refuse 'noparts' }
        if ([string]$b.confirm -cne 'YES') { return Refuse 'confirm' }
        $steps = @((New-PartsStep $dir))
        if (-not $steps[0]) { return Refuse 'nonpm' }
        $extra = @{ showLog = $true }
      } elseif ($act -eq 'build') {
        if (-not $v.needsBuild) { return Refuse 'nobuild' }
        if ($v.needsParts) { return Refuse 'parts' }
        # the build command comes from the folder: run it only after a yes
        if ([string]$b.confirm -cne 'YES') { return Refuse 'confirm' }
        # the file may have changed since the screen showed it
        if ([string]$b.command -cne $v.buildCommand) { return Refuse 'changed' 409 }
        $script:built.Remove($dir)
        # the command shown on the screen, run as it is; netlify-cli takes no part
        $path = (Join-Path $dir 'node_modules\.bin') + ';' + $env:Path + ';' + (Split-Path -Parent (Find-Node))
        $take = {
          param($t, $out)
          # the build made server code: the screen then offers netlify's own upload
          if (Test-ServerCode $t.dir) { $t.result = @{ full = $true }; return $null }
          if (-not (Test-Path -LiteralPath (Join-Path $t.pub 'index.html'))) { return 'nooutput' }
          $script:built[$t.dir] = $t.pub
          $t.result = @{ publishDir = $t.pub; scan = (Get-UploadScan $t.pub -Project $t.dir) }
          return $null
        }
        $steps = @(@{ file = $env:ComSpec; args = ('/d /s /c "' + $v.buildCommand + '"'); cwd = $dir; enc = 65001; take = $take; env = @{ PATH = $path; NoDefaultCurrentDirectoryInExePath = '1' } })
        $extra = @{ showLog = $true; dir = $dir; pub = $v.publishDir }
      } else {
        $r = Get-DeployRequest $b $v $dir
        if ($r.no) { return $r.no }
        $steps = $r.steps
        $extra = $r.extra
      }
    }
  }

  if (-not (Start-Task2 $act $steps $extra)) { return Refuse 'busy' 409 }
  return $null
}

# a program lying in the folder must not stand in for npm or node
function New-PartsStep([string]$dir) {
  $npm = Find-Tool 'npm.cmd'
  if (-not $npm) { return $null }
  return @{ file = $env:ComSpec; args = ('/d /s /c ""' + $npm + '" install"'); cwd = $dir; enc = 65001; take = $null; env = @{ NoDefaultCurrentDirectoryInExePath = '1' } }
}

function Get-RemovalItems {
  $items = @()
  $js = Find-Cli
  $items += @{ label = 'Netlify 도구 (netlify-cli)'; path = $(if ($js) { Split-Path -Parent (Split-Path -Parent $js) } else { '' }); exists = [bool]$js }
  foreach ($p in @((Join-Path $env:APPDATA 'netlify'), (Join-Path $env:LOCALAPPDATA 'netlify'), (Join-Path $env:USERPROFILE '.netlify'))) {
    $items += @{ label = '설정 · 로그인 정보'; path = $p; exists = [bool](Test-Path -LiteralPath $p) }
  }
  $items += @{ label = '도우미가 기억한 사이트 목록'; path = $dataDir; exists = [bool](Test-Path -LiteralPath $dataDir) }
  return $items
}

# ---------- folder window ----------
function Select-Folder {
  if ($env:KIT_PICK) { return $env:KIT_PICK }
  Add-Type -AssemblyName System.Windows.Forms
  # an invisible but real owner window: without it the folder window can open behind the app window
  $owner = New-Object System.Windows.Forms.Form
  $owner.TopMost = $true
  $owner.ShowInTaskbar = $false
  $owner.Opacity = 0
  $owner.StartPosition = 'CenterScreen'
  $owner.Show()
  $owner.Activate()
  $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
  $dlg.Description = '웹사이트(프로젝트) 폴더를 고르세요'
  $dlg.ShowNewFolderButton = $false
  try {
    if ($dlg.ShowDialog($owner) -eq [System.Windows.Forms.DialogResult]::OK) { return $dlg.SelectedPath }
    return $null
  } finally { $dlg.Dispose(); $owner.Dispose() }
}

function Get-Inspection([string]$dir) {
  $v = Test-DeployFolder $dir $kit
  $r = @{ ok = $v.ok; code = $v.code; message = $v.message; suggest = @($v.suggest); needsBuild = $v.needsBuild; needsParts = $v.needsParts; buildCommand = $v.buildCommand; dir = $dir; publishDir = $v.publishDir; scan = $null; linked = $null; built = $false; mode = $v.mode; functions = [bool]$v.functionsDir; filtered = [bool]@($v.hide).Count }
  if ($v.ok) {
    $full = Get-FullDir $dir
    $r.dir = $full
    $r.linked = Get-SiteForFolder $full
    foreach ($s in Get-SavedSites) { if ($s.dir -ieq $full) { $r.saved = [string]$s.siteId } }
    $r.built = [bool]$script:built[$full]
    if ($v.mode -eq 'full' -or ((-not $v.needsBuild -or $r.built) -and (Test-Path -LiteralPath $v.publishDir))) { $r.scan = Get-FolderScan $v $full }
  }
  return $r
}

# ---------- web ----------
function Send-Reply($ctx, [string]$body, [string]$type, [int]$code, [string]$csp) {
  $b = [Text.Encoding]::UTF8.GetBytes($body)
  $r = $ctx.Response
  $r.StatusCode = $code
  $r.ContentType = $type + '; charset=utf-8'
  $r.Headers.Add('Cache-Control', 'no-store')
  $r.Headers.Add('X-Content-Type-Options', 'nosniff')
  if ($csp) { $r.Headers.Add('Content-Security-Policy', $csp) }
  $r.ContentLength64 = $b.Length
  $r.OutputStream.Write($b, 0, $b.Length)
  $r.OutputStream.Close()
}

function Send-Json($ctx, $o, [int]$code = 200) { Send-Reply $ctx (ConvertTo-Json -InputObject $o -Compress -Depth 8) 'application/json' $code '' }

function Read-Body($req) {
  $t = (New-Object IO.StreamReader($req.InputStream, [Text.Encoding]::UTF8)).ReadToEnd()
  # the parser's own message quotes the request, values and all: it must not reach the error note
  if ($t) { try { return (ConvertFrom-Json -InputObject $t) } catch { throw 'bad request body' } }
  return $null
}

function Open-Kind($b) {
  $kind = [string]$b.kind
  if ($kind -eq 'url') {
    $u = [string]$b.url
    # https anywhere, plain http only for a server on this PC
    if ($u -notmatch '^(https://|http://localhost:\d{2,5}(/|$))[A-Za-z0-9._~:/?#@!$&+,;=%-]*\z') { return $false }
    Open-Outside $u ''
  } elseif ($kind -eq 'help') {
    $doc = Join-Path $kit '사용설명서.pdf'
    if (-not (Test-Path -LiteralPath $doc)) { $doc = Join-Path $kit '사용설명서.md' }
    Open-Outside 'explorer.exe' ('"' + $doc + '"')
  } elseif ($kind -eq 'advanced') {
    Open-Outside $env:ComSpec ('/k ""' + (Join-Path $kit 'RUN.bat') + '" --classic"')
  } else { return $false }
  return $true
}

function Test-Net {
  $c = New-Object Net.Sockets.TcpClient
  try { return $c.ConnectAsync('api.netlify.com', 443).Wait(2500) } catch { return $false } finally { $c.Close() }
}

function Handle-Api($ctx, [string]$path, $req) {
  if ($path -eq '/api/ping') { $script:lastPing = Get-Date; $script:byeAt = $null; Send-Json $ctx @{ ok = $true }; return }
  if ($path -eq '/api/job') { Step-Task; Send-Json $ctx (Get-TaskState); return }
  if ($path -eq '/api/info') {
    Update-Path
    Send-Json $ctx @{ node = (Get-NodeInfo); winget = [bool](Find-Winget); cli = (Get-CliInfo); login = (Get-LoginInfo); busy = [bool]($script:task -and $script:task.running); screen = $Screen; kitDir = $kit }
    return
  }
  if ($path -eq '/api/local') { Send-Json $ctx (Get-LocalState); return }
  if ($path -eq '/api/net') { Send-Json $ctx @{ net = (Test-Net) }; return }
  if ($path -eq '/api/removal-preview') { Send-Json $ctx @{ items = @(Get-RemovalItems) }; return }
  if ($req.HttpMethod -ne 'POST') { Send-Json $ctx @{ err = 'method' } 405; return }
  $body = Read-Body $req
  if ($path -eq '/api/bye') { $script:byeAt = Get-Date; Send-Json $ctx @{ ok = $true }; return }
  if ($path -eq '/api/quit') { $script:quit = $true; Send-Json $ctx @{ ok = $true }; return }
  if ($path -eq '/api/pick') {
    $d = Select-Folder
    $script:lastPing = Get-Date
    Send-Json $ctx @{ dir = $d }
    return
  }
  if ($path -eq '/api/local-inspect') { Send-Json $ctx (Get-LocalFolder ([string]$body.dir)); return }
  if ($path -eq '/api/local-stop') { Stop-Local; Send-Json $ctx (Get-LocalState); return }
  if ($path -eq '/api/local-start') {
    $no = Start-Local $body
    if ($no) { Send-Json $ctx $no.body $no.code } else { Send-Json $ctx @{ ok = $true } }
    return
  }
  if ($path -eq '/api/inspect') { Send-Json $ctx (Get-Inspection ([string]$body.dir)); return }
  if ($path -eq '/api/open') {
    if (Open-Kind $body) { Send-Json $ctx @{ ok = $true } } else { Send-Json $ctx @{ err = 'open' } 400 }
    return
  }
  if ($path -eq '/api/run') {
    $no = Invoke-Act $body
    if ($no) { Send-Json $ctx $no.body $no.code } else { Send-Json $ctx @{ ok = $true; id = $script:task.id } }
    return
  }
  Send-Json $ctx @{ err = 'route' } 404
}

function Find-Browser {
  $c = @(
    ($env:ProgramFiles + '\Microsoft\Edge\Application\msedge.exe'),
    (${env:ProgramFiles(x86)} + '\Microsoft\Edge\Application\msedge.exe'),
    ($env:LOCALAPPDATA + '\Microsoft\Edge\Application\msedge.exe'),
    ($env:ProgramFiles + '\Google\Chrome\Application\chrome.exe'),
    (${env:ProgramFiles(x86)} + '\Google\Chrome\Application\chrome.exe'),
    ($env:LOCALAPPDATA + '\Google\Chrome\Application\chrome.exe')
  )
  foreach ($p in $c) { if ($p -and (Test-Path -LiteralPath $p)) { return $p } }
  return $null
}

function Test-Exit {
  if (Test-Path -LiteralPath (Join-Path $WorkDir 'abort')) { return $true }
  $now = Get-Date
  $closed = $script:quit -or ($script:byeAt -and (($now - $script:byeAt).TotalSeconds -gt 6)) -or (($now - $script:lastPing).TotalSeconds -gt 300)
  $t = $script:task
  if ($t -and $t.running) {
    # a build or a full upload can go on for ever: closing the window is how it is stopped
    if (-not ($closed -and ($t.full -or @('build', 'parts', 'local-parts') -contains $t.act))) { return $false }
    Stop-Running $t 'failed'
    return $true
  }
  if ($closed) { return $true }
  return [bool]($script:browser -and $script:browser.HasExited -and (($now - $script:lastPing).TotalSeconds -gt 15))
}

try {
  $pageFile = Join-Path $lib 'dashboard.html'
  $page = [IO.File]::ReadAllText($pageFile, [Text.Encoding]::UTF8)
  if ($page.Length -lt 500) { throw 'page-missing' }
  # the second half of the screens lives in its own file, inside the same script
  $page = $page.Replace('//__KIT_MORE__', [IO.File]::ReadAllText((Join-Path $lib 'dashboard_more.js'), [Text.Encoding]::UTF8))
  $exe = $null
  # KIT_BROWSER is for tests: 'none' opens nothing, a path stands in for the browser
  if ($env:KIT_BROWSER -ne 'none') { $exe = if ($env:KIT_BROWSER) { $env:KIT_BROWSER } else { Find-Browser }; if (-not $exe) { throw 'no-browser' } }
  $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
  $tb = New-Object byte[] 16
  $rng.GetBytes($tb)
  $token = -join ($tb | ForEach-Object { $_.ToString('x2') })
  $port = 0
  for ($i = 0; $i -lt 40 -and -not $script:listener; $i++) {
    $try = Get-Random -Minimum 20000 -Maximum 60000
    $l = New-Object System.Net.HttpListener
    $l.Prefixes.Add('http://127.0.0.1:' + $try + '/')
    try { $l.Start(); $script:listener = $l; $port = $try } catch { $l.Close() }
  }
  if (-not $script:listener) { throw 'no-port' }
  # same as lib\start.ps1: lift the "downloaded from the internet" block on the kit's own files
  Unblock-Kit $kit
  if (Test-Path -LiteralPath (Join-Path $WorkDir 'abort')) { throw 'aborted' }
  if ($exe) {
    # a new profile otherwise signs into the Windows account and syncs its extensions, whose
    # "welcome" tabs open over this window
    $argStr = '--app=http://127.0.0.1:' + $port + '/?k=' + $token + ' --user-data-dir="' + (Join-Path $WorkDir 'profile') + '" --no-first-run --no-default-browser-check --window-size=1100,860' +
      ' --disable-extensions --disable-sync --disable-features=msImplicitSignin'
    $script:browser = Start-Process -FilePath $exe -ArgumentList $argStr -PassThru
  }
  Write-Mark 'ready' ([string]$port + ' ' + $token)
  $script:served = $true

  while ($true) {
    $ar = $script:listener.BeginGetContext($null, $null)
    $got = $false
    while (-not $got) {
      $got = $ar.AsyncWaitHandle.WaitOne(300)
      Step-Task
      if (-not $got -and (Test-Exit)) { break }
    }
    if (-not $got) { break }
    $ctx = $script:listener.EndGetContext($ar)
    try {
      $req = $ctx.Request
      $path = $req.Url.AbsolutePath
      $okHost = ($req.Headers['Host'] -eq ('127.0.0.1:' + $port))
      $k = $req.QueryString['k']
      if (-not $k) { $k = $req.Headers['X-Kit-Token'] }
      if (-not $okHost -or $k -cne $token) {
        Send-Reply $ctx '{"err":"auth"}' 'application/json' 403 ''
      } elseif ($path -eq '/') {
        $nonce = [Guid]::NewGuid().ToString('N')
        $html = $page.Replace('__KIT_TOKEN__', $token).Replace('__KIT_NONCE__', $nonce).Replace('__KIT_SCREEN__', $Screen)
        $csp = "default-src 'none'; script-src 'nonce-" + $nonce + "'; style-src 'unsafe-inline'; img-src data:; connect-src 'self'; base-uri 'none'; form-action 'none'"
        Send-Reply $ctx $html 'text/html' 200 $csp
      } elseif ($path.StartsWith('/api/')) {
        Handle-Api $ctx $path $req
      } else {
        Send-Reply $ctx '' 'text/plain' 404 ''
      }
    } catch {
      Write-Mark 'last-error' ([string]$_)
      try { Send-Reply $ctx '{"err":"server"}' 'application/json' 500 '' } catch {}
    }
    if ($script:quit -and -not ($script:task -and $script:task.running)) { break }
  }
} catch {
  Write-Mark 'fail' ([string]$_.Exception.Message)
} finally {
  try { Stop-Local } catch {}
  try { if ($script:listener) { $script:listener.Stop(); $script:listener.Close() } } catch {}
  try { if ($script:browser -and -not $script:browser.HasExited) { & "$env:SystemRoot\System32\taskkill.exe" /PID $script:browser.Id /T /F | Out-Null } } catch {}
  # after a failed start the folder stays, so that the waiting bat can see why
  if ($script:served) { try { Start-Sleep -Milliseconds 800; Remove-Item -LiteralPath $WorkDir -Recurse -Force -ErrorAction SilentlyContinue } catch {} }
}
