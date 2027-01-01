# Safety rules for the dashboard: which folder may be uploaded, and what is in it.
# No side effects: this file only reads. Used by dash_server.ps1 and tests\dashboard.

function Get-FullDir([string]$p) { return [IO.Path]::GetFullPath($p).TrimEnd('\') }

function Test-Under([string]$child, [string]$parent) {
  return ($child -ieq $parent) -or $child.StartsWith($parent + '\', [StringComparison]::OrdinalIgnoreCase)
}

# netlify-cli's own netlify.toml reader, and the node that runs it. KIT_NETLIFY_CONFIG is for tests.
function Find-ConfigReader {
  if (Get-Command Find-Node -CommandType Function -ErrorAction SilentlyContinue) { $node = Find-Node }
  else { $node = (Get-Command node.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source }
  $pkg = $env:KIT_NETLIFY_CONFIG
  if (-not $pkg) {
    if (Get-Command Find-Cli -CommandType Function -ErrorAction SilentlyContinue) { $cli = Find-Cli }
    else { $cli = Join-Path $env:APPDATA 'npm\node_modules\netlify-cli\bin\run.js' }
    if ($cli) {
      $base = Split-Path -Parent (Split-Path -Parent $cli)
      $pkg = @((Join-Path $base 'node_modules\@netlify\config'), (Join-Path (Split-Path -Parent $base) '@netlify\config')) |
        Where-Object { Test-Path -LiteralPath (Join-Path $_ 'lib\parse.js') } | Select-Object -First 1
    }
  }
  if (-not $node -or -not $pkg) { return $null }
  $parser = Join-Path $pkg 'lib\parse.js'
  if (-not (Test-Path -LiteralPath $parser)) { return $null }
  return @{ node = $node; parser = $parser }
}

# What netlify.toml says about building. It decides what may run on this PC, so netlify's own
# reader is used; a file that cannot be read this way is "not simple" and goes to the advanced menu.
function Get-TomlBuild([string]$Dir) {
  $r = @{ has = $false; simple = $true; netlifyOnly = $false; publish = ''; command = ''; rules = ''; base = ''; codeDirs = @(); otherPublish = @(); devPublish = @(); bases = @(); read = $false; unread = $false }
  $f = Join-Path $Dir 'netlify.toml'
  if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { return $r }
  $r.has = $true
  [void][IO.File]::ReadAllBytes($f)  # a locked file is reported as such, not as a complex one
  try {
    $reader = Find-ConfigReader
    if (-not $reader) { throw 'netlify-cli is not installed' }
    $r.unread = $true  # from here on, a failure means the file itself was not read
    $ErrorActionPreference = 'Continue'  # a warning on stderr is not a failure
    $json = & $reader.node (Join-Path $PSScriptRoot 'read_toml.mjs') $reader.parser $f 2>$null
    if ($LASTEXITCODE -ne 0) { throw 'netlify cannot read this file' }
    $read = ConvertFrom-Json -InputObject (@($json) -join '')
    foreach ($k in @('simple', 'netlifyOnly', 'publish', 'command', 'rules', 'base')) { $r[$k] = $read.$k }
    foreach ($k in @('codeDirs', 'otherPublish', 'devPublish', 'bases')) { $r[$k] = @($read.$k) }
    $r.unread = $false
    $r.read = $true
  } catch { $r.simple = $false }
  return $r
}

# "./dist/", "/dist" and "dist" are one and the same publish folder to netlify
function Get-PublishName([string]$value) { return ($value -replace '\\', '/' -replace '^(\.?/)+', '' -replace '/+$', '' -replace '^\.$', '') }
# netlify reads a base folder from the top of the git project (the nearest .git folder above), and
# then takes publish and a second netlify.toml from inside it. $null when all of that stays here
function Get-BaseProblem([string]$full, $toml) {
  $top = $full
  while ($top -and -not (Test-Path -LiteralPath (Join-Path $top '.git') -PathType Container)) { $top = [IO.Path]::GetDirectoryName($top) }
  $inside = $top -and $top.TrimEnd('\') -ine $full
  # inside a bigger git project netlify also takes a functions folder from above the chosen one
  if ($inside) {
    foreach ($d in $toml.codeDirs) {
      $name = Get-PublishName $d
      if ($name -and ($name -match ':' -or -not (Test-Under (Get-FullDir (Join-Path $full $name)) $full))) {
        return '설정 파일(netlify.toml)의 서버 기능(functions) 폴더가 이 폴더 밖을 가리켜요. 확인하지 않은 파일이 올라갈 수 있어요. git 프로젝트의 맨 위 폴더를 골라 주세요.'
      }
    }
  }
  if (-not @($toml.bases).Count) { return $null }
  if ($inside) {
    return '설정 파일(netlify.toml)에 base 가 있는데, 이 폴더가 더 큰 git 프로젝트 안에 있어요. 이 폴더 밖의 파일이 올라갈 수 있어요. git 프로젝트의 맨 위 폴더를 골라 주세요.'
  }
  foreach ($b in $toml.bases) {
    $name = Get-PublishName $b
    if (-not $name) { continue }
    $dir = if ($name -match ':') { $name } else { Get-FullDir (Join-Path $full $name) }
    if (-not (Test-Under $dir $full)) { return '설정 파일(netlify.toml)의 base 가 이 폴더 밖을 가리켜요.' }
    if ($dir -ieq $full -or -not (Test-Path -LiteralPath (Join-Path $dir 'netlify.toml'))) { continue }
    $inner = Get-TomlBuild $dir
    $named = @($inner.publish) + $inner.otherPublish + $inner.devPublish + $inner.bases | Where-Object { $_ }
    # anything but redirects and headers in there would run or upload something that was not shown
    if ($inner.unread -or -not $inner.simple -or $inner.netlifyOnly -or @($inner.codeDirs | Where-Object { $_ }).Count -or $named -or
        ($inner.command -and $inner.command -cne $toml.command)) {
      return 'base 폴더 안에 netlify.toml 이 또 있고 올릴 폴더나 명령이 따로 적혀 있어요. 검사한 것과 다른 것이 올라갈 수 있어요. 설정 파일을 하나로 합쳐 주세요.'
    }
  }
  return $null
}

# The "downloaded from the internet" block is lifted from the kit's own files only: the kit may sit
# directly in Downloads or on the Desktop, and the other files there must keep their warning
function Unblock-Kit([string]$Kit) {
  $own = @('INSTALL.bat', 'RUN.bat', 'UNINSTALL.bat', '시작하기.bat') | ForEach-Object { Join-Path $Kit $_ } | Where-Object { Test-Path -LiteralPath $_ }
  $own = @($own) + @(Get-ChildItem -LiteralPath (Join-Path $Kit 'lib') -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
  try { Unblock-File -LiteralPath $own -ErrorAction SilentlyContinue } catch {}
}

function Get-LinkedSiteId([string]$Dir) {
  $f = Join-Path $Dir '.netlify\state.json'
  if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { return $null }
  try {
    $id = [string](ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($f))).siteId
    if ($id) { return $id }
  } catch {}
  return $null
}

# Folders that hold server code. Plain page files can go up as a checked copy; these need care.
function Get-ServerFolders([string]$Dir) {
  $hits = @()
  foreach ($n in @('netlify\functions', 'netlify\edge-functions', '.netlify\functions', '.netlify\functions-internal',
      '.netlify\edge-functions', '.netlify\v1\functions', '.netlify\v1\edge-functions')) {
    $f = Join-Path $Dir $n
    if (-not (Test-Path -LiteralPath $f -PathType Container)) { continue }
    # netlify itself leaves a cache list and a .vendor folder behind
    $found = @(Get-ChildItem -LiteralPath $f -Force | Where-Object {
        -not ($n -eq '.netlify\edge-functions' -and $_.Name -eq '.vendor') -and -not ($n -eq '.netlify\functions' -and $_.Name -eq 'manifest.json') })
    if ($found.Count -gt 0) { $hits += $n }
  }
  return , $hits
}

function Test-ServerCode([string]$Dir) { return (Get-ServerFolders $Dir).Count -gt 0 }

# a junction or symbolic link; cloud-drive placeholders are not one
function Test-Link($item) {
  if (-not ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $false }
  $type = (Get-Item -LiteralPath $item.FullName -Force).LinkType
  return ($type -eq 'Junction' -or $type -eq 'SymbolicLink')
}

# What would be uploaded from $Dir: dot names except .well-known, __MACOSX, links, and the
# node_modules of the chosen folder itself are left out. $Project is the chosen folder.
# $Files, when given, receives the relative paths; only those are ever copied and uploaded.
function Get-UploadScan([string]$Dir, [int]$Max = 20000, [string]$Project = '', $Files = $null) {
  $root = Get-FullDir $Dir
  $top = if ($Project) { Get-FullDir $Project } else { $root }
  $skipModules = $root -ieq $top
  $count = 0
  $bytes = [long]0
  $capped = $false
  $dirs = 0
  $sample = New-Object System.Collections.ArrayList
  $keys = New-Object System.Collections.ArrayList
  $odd = New-Object System.Collections.ArrayList
  $links = New-Object System.Collections.ArrayList
  $unread = New-Object System.Collections.ArrayList
  # the publish folder itself may be reached through a link inside the chosen folder
  $p = $root
  while ($p -and $p -ine $top -and (Test-Under $p $top)) {
    if (Test-Link (Get-Item -LiteralPath $p -Force)) { [void]$links.Add($p.Substring($top.Length).TrimStart('\')) }
    $p = [IO.Path]::GetDirectoryName($p)
  }
  $stack = New-Object System.Collections.Stack
  $stack.Push($root)
  while ($stack.Count -gt 0 -and -not $capped) {
    $d = $stack.Pop()
    $dirs++
    if ($dirs -gt $Max) { $capped = $true; break }
    # what cannot be listed would be missing from the site: it is reported, never skipped in silence
    try { $items = (New-Object IO.DirectoryInfo($d)).GetFileSystemInfos() }
    catch { [void]$unread.Add($(if ($d -ieq $root) { '.' } else { $d.Substring($root.Length).TrimStart('\') })); continue }
    foreach ($i in $items) {
      $n = $i.Name
      if (($skipModules -and $n -ieq 'node_modules') -or ($n.StartsWith('.') -and $n -ine '.well-known') -or $n.StartsWith('__MACOSX')) { continue }
      $rel = $i.FullName.Substring($root.Length).TrimStart('\')
      if (Test-Link $i) { [void]$links.Add($rel); continue }
      if ($i -is [IO.DirectoryInfo]) { $stack.Push($i.FullName); continue }
      if ($count -ge $Max) { $capped = $true; break }
      $count++
      $bytes += $i.Length
      if ($null -ne $Files) { [void]$Files.Add($rel) }
      if ($sample.Count -lt 500) { [void]$sample.Add($rel) }
      if ($n -match '\.(pem|key|pfx|p12|ppk)$' -or $n -match '^id_(rsa|dsa|ecdsa|ed25519)$') { [void]$keys.Add($rel) }
      elseif ($n -match 'password|secret|credential|service.?account' -or $n -match '\.(env|sql|sqlite3?|db|bak|kdbx|csv)$') { [void]$odd.Add($rel) }
    }
  }
  return @{ count = $count; bytes = $bytes; capped = $capped; sample = @($sample.ToArray()); keys = @($keys.ToArray()); suspicious = @($odd.ToArray()); links = @($links.ToArray()); unread = @($unread.ToArray()) }
}

# The only folder netlify-cli ever sees: a copy of exactly the checked files, inside a project
# of the kit's own. Nothing the chosen folder contains is read as a program or a setting.
function New-UploadStage([string]$Publish, $Files, [string]$Rules, [string]$Stage, [string]$Functions = '', $Hide = @()) {
  Remove-UploadStage $Stage
  $utf8 = New-Object Text.UTF8Encoding($false)
  $site = Join-Path $Stage 'site'
  [void][IO.Directory]::CreateDirectory($site)
  # its own package.json and .git keep netlify-cli from looking further up for a project
  [void][IO.Directory]::CreateDirectory((Join-Path $Stage '.git'))
  [IO.File]::WriteAllText((Join-Path $Stage 'package.json'), '{"name":"netlify-kit-upload","private":true}', $utf8)
  [IO.File]::WriteAllText((Join-Path $Stage 'netlify.toml'), "$Rules`n[build]`npublish = `"site`"`n", $utf8)
  $from = Get-FullDir $Publish
  $code = if ($Functions) { Get-FullDir $Functions } else { '' }
  foreach ($rel in $Files) {
    if (@($Hide | Where-Object { $rel -ieq $_ -or $rel.StartsWith($_ + '\', [StringComparison]::OrdinalIgnoreCase) }).Count) { continue }
    $source = Join-Path $from $rel
    # function sources are uploaded as functions, never as pages anyone can read
    if ($code -and (Test-Under $source $code)) { continue }
    Copy-One $source (Join-Path $site $rel)
  }
  if ($code) {
    $list = New-Object System.Collections.ArrayList
    [void](Get-UploadScan $code -Project (Split-Path -Parent $code) -Files $list)
    foreach ($rel in $list) { Copy-One (Join-Path $code $rel) (Join-Path (Join-Path $Stage 'functions') $rel) }
  }
  return $site
}

function Copy-One([string]$from, [string]$to) {
  [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to))
  [IO.File]::Copy($from, $to)
}

function Remove-UploadStage([string]$Stage) {
  if ($Stage -and (Test-Path -LiteralPath $Stage)) { Remove-Item -LiteralPath $Stage -Recurse -Force -ErrorAction SilentlyContinue }
}

function New-Verdict([bool]$ok, [string]$code, [string]$message) {
  return @{ ok = $ok; code = $code; message = $message; suggest = @(); needsBuild = $false; needsParts = $false; publishDir = ''; buildCommand = ''; rules = ''; mode = 'copy'; baseDirs = @(); unchecked = $false; functionsDir = ''; passDir = $false; hide = @() }
}

function Get-WebSubFolders([string]$full) {
  $found = @()
  foreach ($n in @('dist', 'build', 'public', '_site')) {
    $sub = Join-Path $full $n
    if (Test-Path -LiteralPath (Join-Path $sub 'index.html') -PathType Leaf) { $found += $sub }
  }
  return , $found
}

# an index.html that still points at uncompiled source: uploading it gives a blank page
function Test-UnbuiltSource([string]$Dir) {
  $index = Join-Path $Dir 'index.html'
  $pkg = Join-Path $Dir 'package.json'
  if (-not ((Test-Path -LiteralPath $index -PathType Leaf) -and (Test-Path -LiteralPath $pkg -PathType Leaf))) { return $false }
  try { if (-not (ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($pkg))).scripts.build) { return $false } } catch { return $false }
  $html = [IO.File]::ReadAllText($index)
  return ($html -match '(?i)\b(src|href)\s*=\s*["''](\.?/)?src/' -or $html -match '(?i)\bsrc\s*=\s*["''][^"'']+\.(tsx|ts|jsx)["'']')
}

# a locked or unreadable file is a refusal with a reason, never an internal error
function Test-DeployFolder([string]$Path, [string]$KitRoot) {
  try {
    $v = Read-DeployFolder $Path $KitRoot
    # cmd cannot start in a network folder: npm and the build would run in the Windows folder instead
    if ($v.ok -and (Get-FullDir $Path).StartsWith('\\') -and ($v.needsBuild -or $v.needsParts -or
        ($v.mode -eq 'full' -and -not (Test-NothingToBuild $v (Get-FullDir $Path))))) {
      return New-Verdict $false 'network' '네트워크 폴더에서는 빌드나 부품 설치를 할 수 없어요. 폴더를 내 컴퓨터로 복사한 뒤 골라 주세요.'
    }
    return $v
  } catch { return New-Verdict $false 'unreadable' '이 폴더 안의 파일을 읽을 수 없어요. 그 파일을 쓰고 있는 프로그램을 닫거나, 다른 폴더를 골라 주세요.' }
}

# folders that are never uploaded from or run in: $null when this one is fine
function Get-ForbiddenFolder([string]$full, [string]$KitRoot) {
  if ($full -ieq [IO.Path]::GetPathRoot($full + '\').TrimEnd('\')) {
    return New-Verdict $false 'driveroot' '드라이브 전체는 올릴 수 없어요. 웹사이트 파일이 든 폴더를 골라 주세요.'
  }
  if (Test-Under (Get-FullDir $env:USERPROFILE) $full) {
    return New-Verdict $false 'userprofile' '내 개인 파일이 모두 들어 있는 폴더라 올릴 수 없어요.'
  }
  $personal = @(
    [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('MyDocuments'),
    (Join-Path $env:USERPROFILE 'Desktop'), (Join-Path $env:USERPROFILE 'Documents'), (Join-Path $env:USERPROFILE 'Downloads')
  )
  foreach ($p in $personal) {
    if ($p -and ($full -ieq (Get-FullDir $p))) {
      return New-Verdict $false 'userfolder' '바탕화면 · 문서 · 다운로드 폴더 전체는 올릴 수 없어요. 그 안의 사이트 폴더를 골라 주세요.'
    }
  }
  $kit = Get-FullDir $KitRoot
  if ((Test-Under $full $kit) -and -not (Test-Under $full (Join-Path $kit 'sample-site'))) {
    return New-Verdict $false 'kit' '이 키트 폴더는 올릴 수 없어요. 내 웹사이트 폴더를 골라 주세요.'
  }
  if (Test-Under $kit $full) {
    return New-Verdict $false 'kit' '이 폴더 안에 키트가 들어 있어요. 내 웹사이트 폴더만 골라 주세요.'
  }

  return $null
}

# an installer leaves its mark only when it finished: a half-done node_modules is installed again
function Test-PartsDone([string]$dir) {
  $modules = Join-Path $dir 'node_modules'
  if (-not (Test-Path -LiteralPath $modules)) { return $false }
  # bun writes no such mark
  if ((Test-Path -LiteralPath (Join-Path $dir 'bun.lock')) -or (Test-Path -LiteralPath (Join-Path $dir 'bun.lockb'))) { return $true }
  foreach ($mark in @('.package-lock.json', '.yarn-integrity', '.modules.yaml', '.yarn-state.yml')) {
    if (Test-Path -LiteralPath (Join-Path $modules $mark)) { return $true }
  }
  return $false
}

# packages listed but not yet installed; an empty list never makes node_modules
function Test-HasPackages([string]$dir) {
  if (Test-PartsDone $dir) { return $false }
  $pkg = Join-Path $dir 'package.json'
  if (-not (Test-Path -LiteralPath $pkg)) { return $false }
  try { $j = ConvertFrom-Json -InputObject ([IO.File]::ReadAllText($pkg)) } catch { return $false }
  return [bool]($j.dependencies -or $j.devDependencies -or $j.optionalDependencies -or $j.workspaces)
}

# with no build command and no plugin there is nothing to build, and netlify must not go guessing one
function Test-NothingToBuild($v, [string]$dir) {
  if ($v.buildCommand) { return $false }
  $toml = Join-Path $dir 'netlify.toml'
  if (-not (Test-Path -LiteralPath $toml)) { return $true }
  return [IO.File]::ReadAllText($toml) -notmatch '(?m)^\s*(\[\[\s*plugins|\[context\.)'
}

# server code sitting inside the folder that gets published: netlify would serve its source as pages
function Get-PublicCode([string]$full, [string]$pub, $toml) {
  $base = $full
  if ($toml.base) { $base = Get-FullDir (Join-Path $full ($toml.base -replace '^(\.?[\\/])+', '')) }
  $dirs = @()
  foreach ($root in @(@($full, $base) | Select-Object -Unique)) { foreach ($n in (Get-ServerFolders $root)) { $dirs += Join-Path $root $n } }
  foreach ($n in @($toml.codeDirs)) { if ($n) { $dirs += Join-Path $base ($n -replace '^(\.?[\\/])+', '') } }
  $found = @()
  foreach ($d in $dirs) {
    if (-not (Test-Path -LiteralPath $d)) { continue }
    $code = Get-FullDir $d
    # dot folders are never uploaded anyway
    if ((Test-Under $code $pub) -and $code.Substring($pub.Length) -notmatch '\\\.') { $found += $code }
  }
  return , @($found | Select-Object -Unique)
}

# what stays out of the pages: the server code, and the project's own files when the project folder is published
function Get-HiddenPaths([string]$full, [string]$pub, $code) {
  $hide = @($code | ForEach-Object { $_.Substring($pub.Length).TrimStart('\') })
  if ($pub -ieq $full) {
    $hide += @('package.json', 'package-lock.json', 'npm-shrinkwrap.json', 'yarn.lock', 'pnpm-lock.yaml', 'bun.lock', 'bun.lockb',
      'netlify.toml', 'deno.json', 'deno.jsonc', 'deno.lock', 'import_map.json')
  }
  return , $hide
}

# netlify's own upload runs inside the chosen folder: only after the user says the folder is trusted
function New-FullVerdict([string]$full, $toml, [bool]$hasPkg) {
  # netlify may upload the folder another line names, not the one checked here. With no [build]
  # publish the whole folder is checked, which covers any ordinary folder inside it
  $why = Get-BaseProblem $full $toml
  if ($why) { return New-Verdict $false 'base' $why }
  $main = Get-PublishName $toml.publish
  foreach ($p in $toml.otherPublish) {
    $name = Get-PublishName $p
    if ($name -ine $main -and ($main -or $name -match ':|(^|/)(\.|node_modules(/|$))')) {
      return New-Verdict $false 'contextpublish' '설정 파일(netlify.toml)에 올릴 폴더(publish)가 다르게 또 적혀 있어서(예: [context] 부분) 올리지 않았어요. 검사한 폴더와 실제로 올라가는 폴더가 달라질 수 있어요. 그 publish 줄을 지우거나 [build] 의 publish 와 같게 해 주세요.'
    }
  }
  $rel = ([string]$toml.publish) -replace '^(\.?[\\/])+', ''
  $pub = $full
  # a drive letter cannot be joined to the folder, and points outside it anyway
  if ($rel -match ':') { $pub = $rel } elseif ($rel -and $rel -ne '.') { $pub = Get-FullDir (Join-Path $full $rel) }
  if (-not (Test-Under $pub $full)) { return New-Verdict $false 'outside' '설정의 완성본 폴더(publish)가 이 폴더 밖을 가리켜 올릴 수 없어요.' }
  if (-not $toml.command -and $pub -ieq $full -and (Test-UnbuiltSource $full)) {
    return New-Verdict $false 'prebuild' '아직 빌드(완성본 만들기)를 하지 않은 프로젝트예요. 그대로 올리면 빈 화면이 나와요. 빌드한 뒤 생긴 폴더(dist 등)를 골라 주세요.'
  }
  $v = New-Verdict $true 'full' ''
  $v.mode = 'full'
  $v.publishDir = $pub
  # with no publish line netlify takes the base folder itself
  $v.baseDirs = @($toml.bases | ForEach-Object { $b = Join-Path $full (Get-PublishName $_); if ($main) { Join-Path $b $main } else { $b } })
  $v.unchecked = $toml.has -and -not $toml.read
  $v.passDir = -not $toml.has
  $v.needsParts = Test-HasPackages $full
  $v.buildCommand = [string]$toml.command
  $code = Get-PublicCode $full $pub $toml
  if ($code.Count -gt 0) {
    # a build would write new pages beside the code, and there is no safe way to tell them apart
    if (($code -contains $pub) -or $toml.base -or -not (Test-NothingToBuild $v $full)) {
      return New-Verdict $false 'codepublic' '이 구조로 올리면 서버 코드를 누구나 볼 수 있게 돼서 올리지 않았어요. 화면 파일(index.html 등)을 public 폴더로 옮기고, netlify.toml 의 [build] 에 publish = "public" 을 적어 주세요.'
    }
    $v.hide = Get-HiddenPaths $full $pub $code
  }
  return $v
}

# plain functions (no packages, no special settings) can go up with the checked copy
function Test-PlainFunctions([string]$full, $server, $toml, [bool]$hasPkg) {
  if ($server.Count -ne 1 -or $server[0] -ne 'netlify\functions' -or $hasPkg) { return $false }
  $fn = Join-Path $full 'netlify\functions'
  if (@(Get-ChildItem -LiteralPath $fn -Recurse -Force | Where-Object { $_.Name -eq 'package.json' -or $_.Name -eq 'node_modules' }).Count) { return $false }
  return (-not $toml.has) -or ($toml.simple -and -not $toml.netlifyOnly -and -not $toml.command)
}

function Read-DeployFolder([string]$Path, [string]$KitRoot) {
  if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Container)) {
    return New-Verdict $false 'notdir' '폴더를 골라 주세요. 파일은 올릴 수 없어요.'
  }
  $full = Get-FullDir $Path
  $no = Get-ForbiddenFolder $full $KitRoot
  if ($no) { return $no }

  $toml = Get-TomlBuild $full
  $hasPkg = Test-Path -LiteralPath (Join-Path $full 'package.json') -PathType Leaf
  $subs = Get-WebSubFolders $full

  $server = Get-ServerFolders $full
  $functions = ''
  if ($server.Count -gt 0) {
    if (-not (Test-PlainFunctions $full $server $toml $hasPkg)) { return New-FullVerdict $full $toml $hasPkg }
    $functions = Join-Path $full 'netlify\functions'
  }
  $v = Get-CopyVerdict $full $toml $hasPkg $subs
  if ($functions) {
    # without a page there is nothing to copy: netlify's own upload handles that
    if (-not $v.ok) { return New-FullVerdict $full $toml $hasPkg }
    $v.functionsDir = $functions
  }
  return $v
}

# the normal way: netlify only ever sees a copy of the checked files
function Get-CopyVerdict([string]$full, $toml, [bool]$hasPkg, $subs) {
  if ($toml.has) {
    if (-not $toml.simple -or $toml.netlifyOnly) { return New-FullVerdict $full $toml $hasPkg }
    $pub = $full
    $rel = $toml.publish -replace '^(\.?[\\/])+', ''
    if ($rel -match ':') { $pub = $rel } elseif ($rel -and $rel -ne '.') { $pub = Get-FullDir (Join-Path $full $rel) }
    if (-not (Test-Under $pub $full)) { return New-Verdict $false 'outside' '설정의 완성본 폴더(publish)가 이 폴더 밖을 가리켜 올릴 수 없어요.' }
    if ($pub -ieq $full -and (Test-UnbuiltSource $full)) {
      $v = if ($toml.command) { New-Verdict $false 'nopublish' '설정에 완성본 폴더(publish)가 없어 원본이 그대로 올라갈 수 있어요. 빌드한 뒤 생긴 폴더(dist 등)를 골라 주세요.' }
      else { New-Verdict $false 'prebuild' '아직 빌드(완성본 만들기)를 하지 않은 프로젝트예요. 그대로 올리면 빈 화면이 나와요. 빌드한 뒤 생긴 폴더(dist 등)를 골라 주세요.' }
      $v.suggest = $subs
      return $v
    }
    $v = New-Verdict $true 'ok' ''
    $v.publishDir = $pub
    $v.rules = $toml.rules
    if ($toml.command) {
      $v.needsBuild = $true
      $v.buildCommand = $toml.command
      $v.needsParts = Test-HasPackages $full
    } elseif (-not (Test-Path -LiteralPath (Join-Path $pub 'index.html') -PathType Leaf)) {
      return New-Verdict $false 'noweb' '올릴 폴더에 index.html 이 없어요.'
    }
    return $v
  }

  $index = Join-Path $full 'index.html'
  if (-not (Test-Path -LiteralPath $index -PathType Leaf)) {
    $v = New-Verdict $false 'noweb' '웹사이트 파일(index.html)이 없는 폴더예요.'
    $v.suggest = $subs
    return $v
  }
  $hasBuild = $false
  if ($hasPkg) {
    try { $hasBuild = [bool](ConvertFrom-Json -InputObject ([IO.File]::ReadAllText((Join-Path $full 'package.json')))).scripts.build } catch {}
  }
  if (Test-UnbuiltSource $full) {
    $v = New-Verdict $false 'prebuild' '아직 빌드(완성본 만들기)를 하지 않은 프로젝트예요. 그대로 올리면 빈 화면이 나와요. 빌드한 뒤 생긴 폴더(dist 등)를 골라 주세요.'
    $v.suggest = $subs
    return $v
  }
  $v = New-Verdict $true 'ok' ''
  $v.publishDir = $full
  if ($hasPkg -and ($hasBuild -or $subs.Count -gt 0)) {
    $v.code = 'maybebuild'
    $v.message = '빌드가 필요한 프로젝트일 수 있어요. 완성본 폴더가 따로 있다면 그 폴더를 고르세요.'
    $v.suggest = $subs
  }
  return $v
}
