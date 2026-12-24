# Safety rules for the dashboard: which folder may be uploaded, and what is in it.
# No side effects: this file only reads. Used by dash_server.ps1 and tests\dashboard.

function Get-FullDir([string]$p) { return [IO.Path]::GetFullPath($p).TrimEnd('\') }

function Test-Under([string]$child, [string]$parent) {
  return ($child -ieq $parent) -or $child.StartsWith($parent + '\', [StringComparison]::OrdinalIgnoreCase)
}

# Reads only what the dashboard needs from netlify.toml. What it answers decides what may run on
# this PC, so it reads a plain subset of TOML exactly and says "not simple" to everything else:
# escapes other than \" and \\, dotted keys, { } tables, repeated keys, and build settings
# written over several lines. Those folders go to the advanced menu.
function Get-TomlBuild([string]$Dir) {
  $r = @{ has = $false; simple = $true; edge = $false; publish = ''; command = ''; base = ''; contextPublish = $false }
  $f = Join-Path $Dir 'netlify.toml'
  if (-not (Test-Path -LiteralPath $f -PathType Leaf)) { return $r }
  $r.has = $true
  $text = [IO.File]::ReadAllText($f)
  if ($text -match '\r(?!\n)|[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]') { $r.simple = $false; return $r }

  $basic = '"(?:[^"\\]|\\["\\])*"'
  $literal = "'[^']*'"
  $name = '(?:[A-Za-z0-9_-]+|"[^"\\]*"|''[^'']*'')'
  $scalar = "(?:$basic|$literal|[A-Za-z0-9_+.:-]+)"
  $items = "(?:$scalar[ \t]*,[ \t]*)*(?:$scalar[ \t]*)?"
  $end = '[ \t]*(?:#.*)?$'

  $parts = @()
  $id = ''
  $tables = 0
  $seen = New-Object System.Collections.Hashtable ([StringComparer]::Ordinal)
  $open = ''  # inside a value that goes on: '"""', "'''" or ']'
  foreach ($line in ($text -split '\r?\n')) {
    if ($open -eq ']') {
      if ($line -cnotmatch "^[ \t]*$items(\])?$end") { $r.simple = $false; break }
      if ($matches[1]) { $open = '' }
      continue
    }
    if ($open) {
      $at = $line.IndexOf($open)
      $body = if ($at -lt 0) { $line } else { $line.Substring(0, $at) }
      if ($open -eq '"""' -and $body.Contains('\')) { $r.simple = $false; break }
      if ($at -lt 0) { continue }
      if ($line.Substring($at + 3) -cnotmatch "^$end") { $r.simple = $false; break }
      $open = ''
      continue
    }
    $t = $line.Trim(' ', "`t")
    if (-not $t -or $t.StartsWith('#')) { continue }

    if ($t -cmatch "^(\[\[?)[ \t]*($name(?:[ \t]*\.[ \t]*$name)*)[ \t]*(\]\]?)$end") {
      $left = $matches[1]; $inner = $matches[2]
      if ($left.Length -ne $matches[3].Length) { $r.simple = $false; break }
      $parts = @([regex]::Matches($inner, $name) | ForEach-Object { $_.Value.Trim('"', "'") })
      $tables++
      $id = $parts -join '.'
      if ($left -eq '[[') {
        if (($parts[0] -ceq 'build' -and $parts.Count -eq 1) -or ($parts[0] -ceq 'context' -and $parts.Count -le 2)) { $r.simple = $false; break }
        $id = "$id#$tables"
      }
      continue
    }

    if ($t -cnotmatch "^($name)[ \t]*=[ \t]*(.*)$") { $r.simple = $false; break }
    $key = $matches[1].Trim('"', "'")
    $raw = $matches[2]
    if ($seen.ContainsKey("$id|$key")) { $r.simple = $false; break }
    $seen["$id|$key"] = $true
    if ($key -ceq 'edge_functions') { $r.edge = $true }

    $inBuild = $parts.Count -eq 1 -and $parts[0] -ceq 'build'
    $inContext = $parts.Count -eq 2 -and $parts[0] -ceq 'context'
    $important = ($inBuild -or $inContext) -and ($key -cin @('command', 'publish', 'base'))
    $val = $null
    if ($raw.StartsWith('"""') -or $raw.StartsWith("'''")) {
      if ($important) { $r.simple = $false; break }
      $q = $raw.Substring(0, 3)
      $rest = $raw.Substring(3)
      $at = $rest.IndexOf($q)
      $body = if ($at -lt 0) { $rest } else { $rest.Substring(0, $at) }
      if ($q -eq '"""' -and $body.Contains('\')) { $r.simple = $false; break }
      if ($at -lt 0) { $open = $q } elseif ($rest.Substring($at + 3) -cnotmatch "^$end") { $r.simple = $false; break }
    } elseif ($raw.StartsWith('[')) {
      if ($important -or $raw -cnotmatch "^\[[ \t]*$items(\])?$end") { $r.simple = $false; break }
      if (-not $matches[1]) { $open = ']' }
    } elseif ($raw -cmatch "^($basic)$end") {
      $val = $matches[1].Substring(1, $matches[1].Length - 2) -replace '\\(["\\])', '$1'
    } elseif ($raw -cmatch "^($literal)$end") {
      $val = $matches[1].Substring(1, $matches[1].Length - 2)
    } elseif (-not $important -and $raw -cmatch "^[A-Za-z0-9_+.:-]+$end") {
      $val = ''
    } else { $r.simple = $false; break }

    if (-not $important) { continue }
    if ($inBuild) { $r[$key] = $val }
    elseif ($key -cne 'command' -or $parts[1] -ceq 'production') { $r.contextPublish = $true }
  }
  if ($open) { $r.simple = $false }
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

# netlify-cli leaves node_modules out only when the folder it uploads is also its project root
# (commands\deploy\deploy.js). A package.json or a git repository further up can make a parent
# folder the root instead. When in doubt this answers no, so the files get checked.
function Test-CliSkipsModules([string]$Publish, [string]$Project) {
  $full = Get-FullDir $Project
  if ((Get-FullDir $Publish) -ine $full) { return $false }
  if (Test-Path -LiteralPath (Join-Path $full '.git') -PathType Container) { return $true }
  $own = $false
  foreach ($n in @('package.json', 'netlify.toml', '.netlify')) {
    if (Test-Path -LiteralPath (Join-Path $full $n)) { $own = $true }
  }
  $up = [IO.Path]::GetDirectoryName($full)
  while ($up) {
    foreach ($n in @('package.json', 'netlify.toml')) {
      if (Test-Path -LiteralPath (Join-Path $up $n)) { return $false }
    }
    if (Test-Path -LiteralPath (Join-Path $up '.git') -PathType Container) { return $own }
    $up = [IO.Path]::GetDirectoryName($up)
  }
  return $true
}

# A deploy bundles edge functions by running their code on this PC, even with --no-build.
# netlify-cli may take a parent folder as the project, so the parents are looked at too.
function Test-EdgeCode([string]$Dir) {
  $d = Get-FullDir $Dir
  while ($d) {
    foreach ($n in @('netlify\edge-functions', '.netlify\edge-functions', '.netlify\v1\edge-functions')) {
      $f = Join-Path $d $n
      if (-not (Test-Path -LiteralPath $f -PathType Container)) { continue }
      # .vendor under .netlify\edge-functions is a cache netlify itself leaves behind; all else counts
      $found = @(Get-ChildItem -LiteralPath $f -Force | Where-Object { -not ($n -eq '.netlify\edge-functions' -and $_.Name -eq '.vendor') })
      if ($found.Count -gt 0) { return $true }
    }
    $toml = Get-TomlBuild $d
    if ($toml.edge -or -not $toml.simple) { return $true }
    $d = [IO.Path]::GetDirectoryName($d)
  }
  return $false
}

# Same leave-out rules as netlify-cli: dot names except .well-known, __MACOSX, and
# node_modules only in the case above. $Project is the folder netlify-cli runs in.
function Get-UploadScan([string]$Dir, [int]$Max = 20000, [string]$Project = '') {
  $root = Get-FullDir $Dir
  if (-not $Project) { $Project = $root }
  $skipModules = Test-CliSkipsModules $root $Project
  $count = 0
  $bytes = [long]0
  $capped = $false
  $dirs = 0
  $sample = New-Object System.Collections.ArrayList
  $keys = New-Object System.Collections.ArrayList
  $odd = New-Object System.Collections.ArrayList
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
      if ($i -is [IO.DirectoryInfo]) { $stack.Push($i.FullName); continue }
      if ($count -ge $Max) { $capped = $true; break }
      $count++
      $bytes += $i.Length
      $rel = $i.FullName.Substring($root.Length).TrimStart('\')
      if ($sample.Count -lt 20) { [void]$sample.Add($rel) }
      if ($n -match '\.(pem|key|pfx|p12|ppk)$' -or $n -match '^id_(rsa|dsa|ecdsa|ed25519)$') { [void]$keys.Add($rel) }
      elseif ($n -match 'password|secret') { [void]$odd.Add($rel) }
    }
  }
  return @{ count = $count; bytes = $bytes; capped = $capped; sample = @($sample.ToArray()); keys = @($keys.ToArray()); suspicious = @($odd.ToArray()) }
}

function New-Verdict([bool]$ok, [string]$code, [string]$message) {
  return @{ ok = $ok; code = $code; message = $message; suggest = @(); needsBuild = $false; needsParts = $false; publishDir = ''; buildCommand = '' }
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

  # with a build command the window asks before running anything; without one nothing may run
  if (-not $toml.command -and (Test-EdgeCode $full)) {
    return New-Verdict $false 'advanced' '이 폴더(또는 상위 폴더)에 올릴 때 내 컴퓨터에서 실행되는 코드(edge functions)나 확인할 수 없는 설정 파일이 있어요. 믿을 수 있는 폴더라면 [고급 메뉴]에서 올려 주세요.'
  }

  if ($toml.has) {
    $advanced = '설정이 복잡한 프로젝트예요. [고급 메뉴]에서 올려 주세요.'
    if (-not $toml.simple -or $toml.base -or $toml.contextPublish) { return New-Verdict $false 'advanced' $advanced }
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
