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
  $r = @{ has = $false; simple = $true; netlifyOnly = $false; publish = ''; command = ''; rules = '' }
  $f = Join-Path $Dir 'netlify.toml'
  if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { return $r }
  $r.has = $true
  [void][IO.File]::ReadAllBytes($f)  # a locked file is reported as such, not as a complex one
  try {
    $reader = Find-ConfigReader
    if (-not $reader) { throw 'netlify-cli is not installed' }
    $ErrorActionPreference = 'Continue'  # a warning on stderr is not a failure
    $json = & $reader.node (Join-Path $PSScriptRoot 'read_toml.mjs') $reader.parser $f 2>$null
    if ($LASTEXITCODE -ne 0) { throw 'netlify cannot read this file' }
    $read = ConvertFrom-Json -InputObject (@($json) -join '')
    foreach ($k in @('simple', 'netlifyOnly', 'publish', 'command', 'rules')) { $r[$k] = $read.$k }
  } catch { $r.simple = $false }
  return $r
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

# The window uploads plain files only. These folders hold server code that would be left out.
function Test-ServerCode([string]$Dir) {
  foreach ($n in @('netlify\functions', 'netlify\edge-functions', '.netlify\functions', '.netlify\functions-internal',
      '.netlify\edge-functions', '.netlify\v1\functions', '.netlify\v1\edge-functions')) {
    $f = Join-Path $Dir $n
    if (-not (Test-Path -LiteralPath $f -PathType Container)) { continue }
    # netlify itself leaves a cache list and a .vendor folder behind
    $found = @(Get-ChildItem -LiteralPath $f -Force | Where-Object {
        -not ($n -eq '.netlify\edge-functions' -and $_.Name -eq '.vendor') -and -not ($n -eq '.netlify\functions' -and $_.Name -eq 'manifest.json') })
    if ($found.Count -gt 0) { return $true }
  }
  return $false
}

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
    try { $items = (New-Object IO.DirectoryInfo($d)).GetFileSystemInfos() } catch { continue }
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
      if ($sample.Count -lt 20) { [void]$sample.Add($rel) }
      if ($n -match '\.(pem|key|pfx|p12|ppk)$' -or $n -match '^id_(rsa|dsa|ecdsa|ed25519)$') { [void]$keys.Add($rel) }
      elseif ($n -match 'password|secret') { [void]$odd.Add($rel) }
    }
  }
  return @{ count = $count; bytes = $bytes; capped = $capped; sample = @($sample.ToArray()); keys = @($keys.ToArray()); suspicious = @($odd.ToArray()); links = @($links.ToArray()) }
}

# The only folder netlify-cli ever sees: a copy of exactly the checked files, inside a project
# of the kit's own. Nothing the chosen folder contains is read as a program or a setting.
function New-UploadStage([string]$Publish, $Files, [string]$Rules, [string]$Stage) {
  Remove-UploadStage $Stage
  $utf8 = New-Object Text.UTF8Encoding($false)
  $site = Join-Path $Stage 'site'
  [void][IO.Directory]::CreateDirectory($site)
  # its own package.json and .git keep netlify-cli from looking further up for a project
  [void][IO.Directory]::CreateDirectory((Join-Path $Stage '.git'))
  [IO.File]::WriteAllText((Join-Path $Stage 'package.json'), '{"name":"netlify-kit-upload","private":true}', $utf8)
  [IO.File]::WriteAllText((Join-Path $Stage 'netlify.toml'), "$Rules`n[build]`npublish = `"site`"`n", $utf8)
  $from = Get-FullDir $Publish
  foreach ($rel in $Files) {
    $to = Join-Path $site $rel
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to))
    [IO.File]::Copy((Join-Path $from $rel), $to)
  }
  return $site
}

function Remove-UploadStage([string]$Stage) {
  if ($Stage -and (Test-Path -LiteralPath $Stage)) { Remove-Item -LiteralPath $Stage -Recurse -Force -ErrorAction SilentlyContinue }
}

function New-Verdict([bool]$ok, [string]$code, [string]$message) {
  return @{ ok = $ok; code = $code; message = $message; suggest = @(); needsBuild = $false; needsParts = $false; publishDir = ''; buildCommand = ''; rules = '' }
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
  try { return Read-DeployFolder $Path $KitRoot }
  catch { return New-Verdict $false 'unreadable' '이 폴더 안의 파일을 읽을 수 없어요. 그 파일을 쓰고 있는 프로그램을 닫거나, 다른 폴더를 골라 주세요.' }
}

function Read-DeployFolder([string]$Path, [string]$KitRoot) {
  if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Container)) {
    return New-Verdict $false 'notdir' '폴더를 골라 주세요. 파일은 올릴 수 없어요.'
  }
  $full = Get-FullDir $Path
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

  $toml = Get-TomlBuild $full
  $hasPkg = Test-Path -LiteralPath (Join-Path $full 'package.json') -PathType Leaf
  $subs = Get-WebSubFolders $full

  # server code would be left behind without a word
  if (Test-ServerCode $full) {
    return New-Verdict $false 'advanced' '이 폴더에는 서버 기능(functions)이 있어 도우미 창으로는 올릴 수 없어요. 믿을 수 있는 폴더라면 [고급 메뉴]에서 올려 주세요.'
  }

  if ($toml.has) {
    $advanced = '설정이 복잡한 프로젝트예요. 믿을 수 있는 폴더라면 [고급 메뉴]에서 올려 주세요.'
    if (-not $toml.simple -or $toml.netlifyOnly) { return New-Verdict $false 'advanced' $advanced }
    $pub = $full
    $rel = $toml.publish -replace '^(\.?[\\/])+', ''
    if ($rel -and $rel -ne '.') { $pub = Get-FullDir (Join-Path $full $rel) }
    if (-not (Test-Under $pub $full)) { return New-Verdict $false 'advanced' $advanced }
    if ($pub -ieq $full -and (Test-UnbuiltSource $full)) {
      $v = if ($toml.command) { New-Verdict $false 'advanced' '설정에 완성본 폴더(publish)가 없어 원본이 그대로 올라갈 수 있어요. 빌드한 뒤 생긴 폴더(dist 등)를 골라 주세요.' }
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
      $v.needsParts = $hasPkg -and -not (Test-Path -LiteralPath (Join-Path $full 'node_modules'))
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
