# Uploading. Normally netlify only sees a checked copy of the files. A project that needs netlify
# to run inside it goes that way only after the screen's "I trust this folder".

function Refuse([string]$err, [int]$code = 400, $files = $null, [string]$message = '') {
  return @{ code = $code; body = @{ err = $err; files = $files; message = $message } }
}

# what this folder would send, functions included even when they sit outside the publish folder
function Get-FolderScan($v, [string]$dir, $files = $null) {
  $from = if ($v.publishDir -and (Test-Path -LiteralPath $v.publishDir)) { $v.publishDir } else { $dir }
  $scan = Get-UploadScan $from -Project $dir -Files $files
  $code = if ($v.functionsDir) { $v.functionsDir } elseif ($v.mode -eq 'full') { Join-Path $dir 'netlify' } else { '' }
  $top = Get-FullDir $dir
  $seen = Get-FullDir $from
  $also = @()
  $inBase = @()
  # netlify's own upload can take another folder than the one named here (a base folder in the
  # settings file or on the website), so the whole chosen folder is checked as well
  if ($v.mode -eq 'full') {
    if ($seen -ine $top) { $also = @($top) }
    # the walk skips dot names and node_modules, which netlify does upload from a folder under
    # base: every such folder is looked at by itself
    $inBase = @($v.baseDirs | Where-Object { $_ -and (Test-Path -LiteralPath $_) -and (Get-FullDir $_) -ine $top -and (Get-FullDir $_) -ine $seen } | Select-Object -Unique)
    $also += $inBase
  }
  elseif ($code -and (Test-Path -LiteralPath $code) -and -not (Test-Under (Get-FullDir $code) $seen)) { $also = @($code) }
  foreach ($extra in $also) {
    $more = Get-UploadScan $extra -Project $dir
    # what the first pass already listed is not listed a second time under a longer name
    $done = if ((Get-FullDir $extra) -ieq $top -and $seen -ine $top) { $seen.Substring($top.Length).TrimStart('\') + '\' } else { '' }
    # named from the chosen folder, so the same file is listed once
    $under = if ($inBase -contains $extra) { (Get-FullDir $extra).Substring($top.Length).TrimStart('\') + '\' } else { '' }
    foreach ($k in @('keys', 'suspicious', 'links', 'unread')) {
      $new = @($more[$k] | Where-Object { $_ -and -not ($done -and $_.StartsWith($done, [StringComparison]::OrdinalIgnoreCase)) } | ForEach-Object { $under + $_ })
      $scan[$k] = @((@($scan[$k]) + $new) | Where-Object { $_ } | Select-Object -Unique)
    }
    $scan.capped = $scan.capped -or $more.capped
  }
  return $scan
}

# $null, or why these files must not go up. $ack = the names shown on screen before the click
function Test-ScanRefusal($scan, $ack, [string]$message) {
  if (@($scan.links).Count -gt 0) { return Refuse 'link' 400 @($scan.links) $message }
  if (@($scan.unread).Count -gt 0) { return Refuse 'unread' 400 @($scan.unread) $message }
  if ($scan.count -eq 0) { return Refuse 'empty' 400 $null $message }
  if ($scan.capped) { return Refuse 'toomany' 400 $null $message }
  if (@($scan.keys).Count -gt 0) { return Refuse 'keys' 400 @($scan.keys) $message }
  $new = @($scan.suspicious | Where-Object { @($ack) -notcontains $_ })
  if ($new.Count -gt 0) { return Refuse 'suspicious' 400 $new $message }
  return $null
}

# one list is made, checked and copied, and netlify only ever sees the copy
function Copy-Upload([string]$publish, [string]$project, [string]$rules, $ack, [string]$message = '', [string]$functions = '', $hide = @()) {
  $files = New-Object System.Collections.ArrayList
  $v = @{ publishDir = $publish; functionsDir = $functions; mode = 'copy' }
  $no = Test-ScanRefusal (Get-FolderScan $v $project $files) $ack $message
  if ($no) { return $no }
  try { $script:staged = New-UploadStage $publish $files $rules $stageDir $functions $hide }
  catch { Remove-UploadStage $stageDir; return Refuse 'copy' 400 $null $message }
  return $null
}

# environment for anything that runs inside a folder the user chose
function New-RunEnv([string]$dir) {
  $path = (Join-Path $dir 'node_modules\.bin') + ';' + $env:Path + ';' + (Split-Path -Parent (Find-Node))
  # a program lying in the folder must not stand in for npm, node or git
  # CI: netlify then stops with a reason instead of asking a question nobody can answer
  return @{ PATH = $path; NoDefaultCurrentDirectoryInExePath = '1'; BROWSER = 'none'; CI = 'true' }
}

# Without a .git in it or above it, netlify takes the topmost folder with a package.json as the
# project (one in the home folder is enough). It only honours --cwd when run from somewhere else.
function Get-NetlifyPlace([string]$folder) {
  $p = $folder
  while ($p) {
    if (Test-Path -LiteralPath (Join-Path $p '.git') -PathType Container) { return @{ cwd = $folder; args = @() } }
    $p = [IO.Path]::GetDirectoryName($p)
  }
  return @{ cwd = [IO.Path]::GetDirectoryName($folder); args = @('--cwd', $folder) }
}

# $t is the running task, or the settings it is about to get
function New-DeployStep($t, [string]$siteId) {
  if (-not $t.full) {
    $a = Get-DeployArgs $siteId $t.dir $t.prod
    if ($t.functions) { $a += @('--functions', $t.functions) }
    $step = New-NodeStep $a $t.cwd $takeDeploy
    $step.site = $siteId
    return $step
  }
  $a = @('deploy', '--site', $siteId, '--json')
  # server code inside the publish folder: the pages are a copy without it
  if ($t.filtered) { $a += @('--dir', $t.dir) }
  elseif ($t.passDir) { $a += @('--dir', $t.publish) }
  if ($t.passDir) {
    # no netlify.toml: say where things are, so netlify does not look further up for them
    $fn = Join-Path $t.folder 'netlify\functions'
    if (Test-Path -LiteralPath $fn) { $a += @('--functions', $fn) }
  }
  if ($t.noBuild) { $a += '--no-build' }
  if ($t.prod) { $a += '--prod' }
  $place = Get-NetlifyPlace $t.folder
  $step = New-NodeStep ($a + $place.args) $place.cwd $takeDeploy
  $step.env = New-RunEnv $t.folder
  $step.site = $siteId
  return $step
}

# netlify-cli says "not found" for any failed lookup: ask again before believing the site is gone
function Add-SiteCheck($t) {
  $data = ConvertTo-Json -Compress -InputObject @{ site_id = $t.step.site }
  $step = New-SiteCommand $t.step.site @('api', 'getSite', '--data', $data) { param($t, $out) return 'failed' }
  # the answer holds the site's settings, which stay out of the window
  $t.showLog = $false
  $t.steps.Clear()
  $t.steps.Enqueue($step)
}

# build messages can come before the answer: take the last block that is a deploy
function Get-DeployJson([string]$text) {
  $lines = @($text -split "`r?`n")
  for ($a = $lines.Count - 1; $a -ge 0; $a--) {
    if ($lines[$a] -notmatch '^\{') { continue }
    try { $o = Get-LastJson (($lines[$a..($lines.Count - 1)]) -join "`n") } catch { continue }
    if ($o.site_id -and $o.deploy_url) { return $o }
  }
  throw 'no-deploy'
}

function Test-DeployTarget($b) {
  $siteId = [string]$b.siteId
  if ($siteId) {
    if ($siteId -notmatch '^[A-Za-z0-9-]+\z') { return Refuse 'target' }
    return $null
  }
  if (-not [string]$b.newName) { return Refuse 'target' }
  if ([string]$b.newName -cnotmatch '^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\z') { return Refuse 'name' }
  if ([string]$b.team -notmatch '^[A-Za-z0-9_-]+\z') { return Refuse 'team' }
  return $null
}

# why this folder cannot go up yet, or $null
function Test-DeployReady($b, $v, [string]$dir) {
  if ($v.mode -eq 'full') {
    if ([string]$b.trust -cne 'YES') { return Refuse 'trust' }
    if ($v.unchecked) { return Refuse 'folder' 400 $null '설정 파일(netlify.toml)의 내용을 확인하지 못해 올리지 않았어요. 파일의 오타를 고친 뒤 다시 해 주세요.' }
    if ($v.needsParts) { return Refuse 'parts' 409 }
  } else {
    if ($v.needsBuild -and [string]$script:built[$dir] -cne $v.publishDir) { return Refuse 'build-first' 409 }
    if (-not (Test-Path -LiteralPath $v.publishDir -PathType Container)) { return Refuse 'build-first' 409 }
  }
  if ($b.prod -eq $true -and [string]$b.confirm -cne 'YES') { return Refuse 'confirm' }
  return Test-DeployTarget $b
}

# returns @{ no = <refusal> } or @{ steps; extra }
function Get-DeployRequest($b, $v, [string]$dir) {
  $no = Test-DeployReady $b $v $dir
  if ($no) { return @{ no = $no } }
  $full = $v.mode -eq 'full'
  $ack = @($b.ackSecrets | Where-Object { $_ -is [string] })
  $filtered = $full -and @($v.hide).Count -gt 0
  if ($full -and -not $filtered) { $no = Test-ScanRefusal (Get-FolderScan $v $dir) $ack '' }
  else { $no = Copy-Upload $v.publishDir $dir $v.rules $ack '' $v.functionsDir @($v.hide) }
  if ($no) { return @{ no = $no } }
  $extra = @{ folder = $dir; dir = $script:staged; cwd = $stageDir; prod = ($b.prod -eq $true); full = $full; filtered = $filtered
    publish = $v.publishDir; passDir = $v.passDir; showLog = $full; noBuild = ($full -and (Test-NothingToBuild $v $dir))
    functions = $(if ($v.functionsDir -and -not $full) { Join-Path $stageDir 'functions' } else { '' }) }
  $siteId = [string]$b.siteId
  if ($siteId) { $steps = @((New-DeployStep $extra $siteId)) }
  else {
    $where = if ($full) { Get-ManageDir } else { $stageDir }
    $steps = @((New-SiteStep ([string]$b.newName) ([string]$b.team) $where))
  }
  return @{ steps = $steps; extra = $extra }
}
