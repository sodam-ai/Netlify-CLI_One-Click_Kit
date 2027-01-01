# Running a project on this PC: preview server, build, functions. netlify runs inside the chosen
# folder, so every start needs a yes. One run at a time, beside the normal jobs, until stopped.
$script:local = $null

# why netlify's preview server must not run here, or $null: it hands out whatever publish names,
# even a folder above this one, and follows links
function Get-LocalProblem([string]$full, $toml) {
  if ($toml.unread) { return '설정 파일(netlify.toml)의 내용을 읽지 못해 실행할 수 없어요. 파일의 오타를 고친 뒤 다시 해 주세요.' }
  $why = Get-BaseProblem $full $toml
  if ($why) { return $why }
  # every folder netlify may serve: publish from here or from a base folder, and the base itself
  $roots = @($full) + @($toml.bases | ForEach-Object { Get-PublishName $_ } | Where-Object { $_ } | ForEach-Object { Get-FullDir (Join-Path $full $_) })
  $names = @('') + @(@($toml.publish) + $toml.otherPublish + $toml.devPublish | ForEach-Object { Get-PublishName $_ } | Where-Object { $_ })
  foreach ($root in $roots) {
    foreach ($name in $names) {
      $at = if ($name -match ':') { $name } elseif ($name) { Get-FullDir (Join-Path $root $name) } else { $root }
      if (-not (Test-Under $at $full)) { return '설정 파일(netlify.toml)의 publish 가 이 폴더 밖을 가리켜 실행할 수 없어요. 상위 폴더의 파일까지 보일 수 있어요.' }
      while ($at -and $at -ine $full) {
        if ((Test-Path -LiteralPath $at) -and (Test-Link (Get-Item -LiteralPath $at -Force))) { return '설정의 publish(base) 폴더가 바로가기(링크)라 실행할 수 없어요. 밖의 파일까지 보일 수 있어요. 진짜 폴더로 바꿔 주세요.' }
        $at = [IO.Path]::GetDirectoryName($at)
      }
    }
  }
  return $null
}

function Get-LocalFolder([string]$path) {
  # a path with characters Windows does not allow throws instead of just not existing
  $full = ''
  try { if ($path -and (Test-Path -LiteralPath $path -PathType Container)) { $full = Get-FullDir $path } } catch {}
  if (-not $full) { return @{ ok = $false; message = '폴더를 골라 주세요.' } }
  $no = Get-ForbiddenFolder $full $kit
  if ($no) { return @{ ok = $false; message = ($no.message -replace '올릴 수 없어요', '실행할 수 없어요') } }
  $has = { param($n) Test-Path -LiteralPath (Join-Path $full $n) }
  $f = @{ ok = $true; message = ''; dir = $full; hasPkg = [bool](& $has 'package.json'); hasToml = [bool](& $has 'netlify.toml')
    hasPage = [bool](& $has 'index.html'); hasFunctions = [bool](& $has 'netlify\functions'); needsParts = (Test-HasPackages $full) }
  $f.kinds = @()
  if ($f.hasPage -or $f.hasPkg -or $f.hasToml -or $f.hasFunctions) { $f.kinds += 'dev' }
  if ($f.hasToml -or $f.hasPkg) { $f.kinds += 'build' }
  if ($f.hasFunctions) { $f.kinds += 'functions' }
  if (-not $f.kinds.Count) { return @{ ok = $false; message = '실행할 것이 없는 폴더예요. index.html 이나 package.json 이 있는 폴더를 골라 주세요.' } }
  if ($full.StartsWith('\\') -and ($f.hasPkg -or $f.hasToml)) {
    return @{ ok = $false; message = '네트워크 폴더에서는 프로젝트를 실행할 수 없어요. 폴더를 내 컴퓨터로 복사한 뒤 골라 주세요.' }
  }
  try { $why = Get-LocalProblem $full (Get-TomlBuild $full) }
  catch { $why = '설정 파일(netlify.toml)을 읽을 수 없어요. 그 파일을 쓰고 있는 프로그램을 닫은 뒤 다시 해 주세요.' }
  if ($why) { return @{ ok = $false; message = $why } }
  return $f
}

# A finished page whose project names no way to run itself is served as it is. Left to guess, netlify
# reads settings files of folders above too (a config.toml in the home folder passes for Hugo).
function Get-ReadyPage([string]$dir) {
  $toml = Get-TomlBuild $dir
  if (-not $toml.simple -or $toml.command -or $toml.base) { return '' }
  $cfg = Join-Path $dir 'netlify.toml'
  if ((Test-Path -LiteralPath $cfg) -and [IO.File]::ReadAllText($cfg) -match '(?m)^\s*(\[\s*dev\b|dev\s*[.=])') { return '' }
  $pkg = Join-Path $dir 'package.json'
  if (Test-Path -LiteralPath $pkg) {
    try { $scripts = (ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($pkg))).scripts } catch { return '' }
    if ($scripts.dev -or $scripts.start -or $scripts.build) { return '' }
  }
  $page = $dir
  $rel = ([string]$toml.publish) -replace '^(\.?[\\/])+', ''
  if ($rel -and $rel -ne '.') { $page = Join-Path $dir $rel }
  if (Test-Path -LiteralPath (Join-Path $page 'index.html') -PathType Leaf) { return $page }
  return ''
}

function Get-LocalArgs([string]$kind, $f, [bool]$online) {
  $a = @(@{ dev = 'dev'; build = 'build'; functions = 'functions:serve' }[$kind])
  if ($kind -eq 'dev') { $a += '--no-open' }
  # without a login, --offline keeps netlify from opening a sign-in page by itself
  if (-not $online) { $a += '--offline' }
  if ($kind -eq 'dev') {
    $page = Get-ReadyPage $f.dir
    if ($page) { $a += @('--dir', $page, '--framework', '#static') }
  }
  # nothing marks this as a project: name the functions folder, so netlify does not look further up
  if (-not ($f.hasPkg -or $f.hasToml) -and $f.hasFunctions) { $a += @('--functions', (Join-Path $f.dir 'netlify\functions')) }
  return $a
}

function Test-LocalRunning { return [bool]($script:local -and $script:local.proc -and -not $script:local.proc.HasExited) }

function Test-LocalRequest($b) {
  if ([string]$b.kind -notmatch '^(dev|build|functions)\z') { return @{ no = (Refuse 'act') } }
  if (Test-LocalRunning) { return @{ no = (Refuse 'busy' 409) } }
  Update-Path
  if (-not (Find-Node)) { return @{ no = (Refuse 'nonode') } }
  if (-not (Find-Cli)) { return @{ no = (Refuse 'nocli') } }
  $f = Get-LocalFolder ([string]$b.dir)
  if (-not $f.ok) { return @{ no = (Refuse 'folder' 400 $null $f.message) } }
  if ($f.kinds -notcontains [string]$b.kind) { return @{ no = (Refuse 'folder' 400 $null '이 폴더에서는 할 수 없는 작업이에요.') } }
  if ([string]$b.confirm -cne 'YES') { return @{ no = (Refuse 'confirm') } }
  if ($f.needsParts) { return @{ no = (Refuse 'parts' 409) } }
  return @{ folder = $f }
}

# returns $null when started, or a refusal
function Start-Local($b) {
  $r = Test-LocalRequest $b
  if ($r.no) { return $r.no }
  $f = $r.folder
  Stop-Local
  $siteId = [string](Get-SiteForFolder $f.dir)
  if ($siteId -notmatch '^[A-Za-z0-9-]+$') { $siteId = '' }
  $online = [bool]((Get-LoginInfo).in -and $siteId)
  $place = Get-NetlifyPlace $f.dir
  $step = New-NodeStep (@(Get-LocalArgs ([string]$b.kind) $f $online) + $place.args) $place.cwd $null
  $step.env = New-RunEnv $f.dir
  if ($online) { $step.env.NETLIFY_SITE_ID = $siteId }
  try { $run = Start-Piped $step (Join-Path $WorkDir 'local-out.log') (Join-Path $WorkDir 'local-err.log') }
  catch { return Refuse 'start' 500 }
  $run.kind = [string]$b.kind
  $run.dir = $f.dir
  $run.last = $null
  $run.url = ''
  $script:local = $run
  return $null
}

function Read-Tail([string]$path, [int]$max = 30000) {
  if (-not (Test-Path -LiteralPath $path)) { return '' }
  $fs = New-Object IO.FileStream($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
  try {
    if ($fs.Length -gt $max) { [void]$fs.Seek(-$max, [IO.SeekOrigin]::End) }
    return (New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8)).ReadToEnd()
  } finally { $fs.Close() }
}

function Get-LocalLog($l) { return (Hide-Private ((Read-Tail $l.outFile) + (Read-Tail $l.errFile))) }

# the address a running server printed, if any
function Get-LocalUrl([string]$kind, [string]$log) {
  if ($kind -eq 'build') { return '' }
  if ($log -match '(?i)(?:ready|listening)[^\r\n]*?(http://localhost:\d{2,5})') { return $matches[1] }
  if ($kind -eq 'functions' -and $log -match '(?i)listening on (?:port )?(\d{2,5})') { return 'http://localhost:' + $matches[1] }
  return ''
}

function Get-LocalState {
  $l = $script:local
  if (-not $l) { return @{ running = $false; kind = ''; dir = ''; url = ''; log = ''; code = $null; stopped = $false } }
  if ($l.last) { return $l.last }
  $running = Test-LocalRunning
  $log = Get-LocalLog $l
  $code = if ($running) { $null } else { $l.proc.ExitCode }
  # remembered once seen: later output pushes the line with the address out of the tail
  if ($running -and -not $l.url) { $l.url = Get-LocalUrl $l.kind $log }
  $url = if ($running) { [string]$l.url } else { '' }
  return @{ running = $running; kind = $l.kind; dir = $l.dir; url = $url; log = $log; code = $code; stopped = $false }
}

# ends the run and everything it started; the last output is kept for the screen
function Stop-Local {
  $l = $script:local
  if (-not $l -or $l.last) { return }
  $wasRunning = Test-LocalRunning
  if ($wasRunning) {
    & "$env:SystemRoot\System32\taskkill.exe" /PID $l.proc.Id /T /F 2>$null | Out-Null
    [void]$l.proc.WaitForExit(5000)
  }
  foreach ($c in $l.copies) { try { [void]$c.Wait(2000) } catch {} }
  $l.outStream.Dispose(); $l.errStream.Dispose()
  $code = if ($l.proc.HasExited) { $l.proc.ExitCode } else { $null }
  $l.last = @{ running = $false; kind = $l.kind; dir = $l.dir; url = ''; log = (Get-LocalLog $l); code = $code; stopped = $wasRunning }
  Remove-Item -LiteralPath $l.outFile, $l.errFile -Force -ErrorAction SilentlyContinue
}
