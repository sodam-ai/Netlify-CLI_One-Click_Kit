# Tests for lib\dash_rules.ps1 (which folder may be uploaded, and what is in it).
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path))
$script:pass = 0; $script:fail = 0
function Check([string]$name, [scriptblock]$cond) {
  try { if (& $cond) { $script:pass++ } else { $script:fail++; Write-Host "FAIL $name" } }
  catch { $script:fail++; Write-Host "FAIL $name : $($_.Exception.Message)" }
}
$lib = Join-Path $root 'lib\dash_rules.ps1'
if (-not (Test-Path -LiteralPath $lib)) { Write-Host 'FAIL lib\dash_rules.ps1 is missing'; exit 1 }
. $lib

$tmp = Join-Path $env:TEMP ('nfk-rules-' + [Guid]::NewGuid().ToString('N'))
function Put([string]$rel, [string]$text = 'x') {
  $p = Join-Path $tmp $rel
  [void][IO.Directory]::CreateDirectory((Split-Path -Parent $p))
  [IO.File]::WriteAllText($p, $text)
}
function At([string]$rel) { $p = Join-Path $tmp $rel; [void][IO.Directory]::CreateDirectory($p); return $p }

Put 'kit\lib\a.ps1'; Put 'kit\sample-site\index.html' '<h1>hi</h1>'
$kit = Join-Path $tmp 'kit'
function V([string]$p) { return Test-DeployFolder $p $kit }

try {
  Put 'site\index.html' '<h1>hi</h1>'
  Check 'plain site is ok' { $v = V (At 'site'); $v.ok -and $v.code -eq 'ok' -and $v.publishDir -eq (At 'site') -and -not $v.needsBuild }
  Check 'a file path is refused' { (V (Join-Path $tmp 'site\index.html')).code -eq 'notdir' }
  Check 'a missing path is refused' { (V (Join-Path $tmp 'nope')).code -eq 'notdir' }
  Check 'empty path is refused' { (V '').code -eq 'notdir' }
  Check 'drive root' { (V 'C:\').code -eq 'driveroot' }
  Check 'user profile' { (V $env:USERPROFILE).code -eq 'userprofile' }
  Check 'parent of user profile' { (V (Split-Path -Parent $env:USERPROFILE)).code -eq 'userprofile' }
  Check 'documents' { (V ([Environment]::GetFolderPath('MyDocuments'))).code -eq 'userfolder' }
  Check 'desktop' { (V ([Environment]::GetFolderPath('Desktop'))).code -eq 'userfolder' }
  Check 'kit root' { (V $kit).code -eq 'kit' }
  Check 'kit sub folder' { (V (Join-Path $kit 'lib')).code -eq 'kit' }
  Check 'folder that contains the kit' { (V $tmp).code -eq 'kit' }
  Check 'sample-site is allowed' { (V (Join-Path $kit 'sample-site')).ok }
  Check 'trailing backslash' { (V ($kit + '\')).code -eq 'kit' }

  Check 'empty folder has no web files' { (V (At 'empty')).code -eq 'noweb' }
  Put 'onlydist\dist\index.html'
  Check 'dist only is suggested' { $v = V (At 'onlydist'); -not $v.ok -and $v.code -eq 'noweb' -and $v.suggest -contains (Join-Path $tmp 'onlydist\dist') }

  Put 'vite\package.json' '{"scripts":{"build":"vite build"}}'
  Put 'vite\index.html' '<script type="module" src="/src/main.tsx"></script>'
  Check 'unbuilt vite project is refused' { $v = V (At 'vite'); -not $v.ok -and $v.code -eq 'prebuild' }
  Put 'maybe\package.json' '{"scripts":{"build":"x"}}'
  Put 'maybe\index.html' '<h1>hi</h1>'
  Check 'unsure build project warns but is allowed' { $v = V (At 'maybe'); $v.ok -and $v.code -eq 'maybebuild' }

  Put 'toml\netlify.toml' "[build]`r`n  command = `"npm run build`"`r`n  publish = `"out`"`r`n"
  Put 'toml\package.json' '{}'
  Check 'toml build project' { $v = V (At 'toml'); $v.ok -and $v.needsBuild -and $v.needsParts -and $v.publishDir -eq (Join-Path $tmp 'toml\out') }
  Put 'toml\node_modules\m\i.js'
  Check 'parts present' { -not (V (At 'toml')).needsParts }
  Put 'tomlslash\netlify.toml' "[build]`r`npublish = '/web/'`r`n"
  Put 'tomlslash\web\index.html'
  Check 'toml publish without command' { $v = V (At 'tomlslash'); $v.ok -and -not $v.needsBuild -and $v.publishDir -eq (Join-Path $tmp 'tomlslash\web') }
  Put 'base\netlify.toml' "[build]`r`nbase = `"app`"`r`n"
  Check 'toml base goes to the advanced menu' { (V (At 'base')).code -eq 'advanced' }
  Put 'ctx\netlify.toml' "[context.production]`r`npublish = `"prod`"`r`n"
  Put 'ctx\index.html'
  Check 'toml per-context publish goes to the advanced menu' { (V (At 'ctx')).code -eq 'advanced' }
  Put 'out\netlify.toml' "[build]`r`npublish = `"../site`"`r`n"
  Check 'publish outside the folder is refused' { (V (At 'out')).code -eq 'advanced' }
  Put 'tvite\netlify.toml' "[[redirects]]`r`nfrom = `"/*`"`r`nto = `"/index.html`"`r`n"
  Put 'tvite\package.json' '{"scripts":{"build":"vite build"}}'
  Put 'tvite\index.html' '<script type="module" src="/src/main.tsx"></script>'
  Check 'toml without a build command still refuses unbuilt source' { (V (At 'tvite')).code -eq 'prebuild' }
  Put 'tinline\netlify.toml' "build = { command = `"npm run build`", publish = `"dist`" }`r`n"
  Put 'tinline\index.html'
  Check 'inline-table build settings are read as netlify reads them' { $v = V (At 'tinline'); $v.needsBuild -and $v.buildCommand -ceq 'npm run build' -and $v.publishDir -eq (Join-Path $tmp 'tinline\dist') }
  Put 'tnopub\netlify.toml' "[build]`r`ncommand = `"npm run build`"`r`n"
  Put 'tnopub\package.json' '{"scripts":{"build":"vite build"}}'
  Put 'tnopub\index.html' '<script type="module" src="/src/main.tsx"></script>'
  Check 'build command without publish does not upload the source' { (V (At 'tnopub')).code -eq 'advanced' }
  Put 'keys2\index.html'; Put 'keys2\id_rsa'; Put 'keys2\id_ed25519'; Put 'keys2\a.p12'; Put 'keys2\b.ppk'; Put 'keys2\id_rsa.pub'
  Check 'scan finds private keys without the usual endings' { @((Get-UploadScan (At 'keys2')).keys).Count -eq 4 }

  Put 'multi\netlify.toml' "[build]`r`ncommand = `"`"`"`r`nnpm run build`r`n`"`"`"`r`n"
  Put 'multi\index.html'
  Check 'a multi-line command cannot be shown, so it goes to the advanced menu' { (V (At 'multi')).code -eq 'advanced' }

  Put 'linked\.netlify\state.json' '{"siteId":"abc-123"}'
  Check 'linked site id' { (Get-LinkedSiteId (At 'linked')) -eq 'abc-123' }
  Check 'not linked' { $null -eq (Get-LinkedSiteId (At 'site')) }

  Put 'scan\index.html' '12345'
  Put 'scan\.env' 'S=1'; Put 'scan\node_modules\a.js'; Put 'scan\.git\config'
  Put 'scan\.well-known\security.txt'; Put 'scan\keys\a.pem'; Put 'scan\reset-password.js'
  $s = Get-UploadScan (At 'scan')
  Check 'scan counts only what is uploaded' { $s.count -eq 4 -and -not $s.capped -and $s.bytes -eq 8 }
  Check 'scan keeps .well-known' { $s.sample -contains '.well-known\security.txt' }
  Check 'scan finds key files' { @($s.keys).Count -eq 1 -and $s.keys[0] -eq 'keys\a.pem' }
  Check 'scan finds suspicious names' { @($s.suspicious).Count -eq 1 -and $s.suspicious[0] -eq 'reset-password.js' }
  # netlify-cli never sees the chosen folder, so node_modules at its top is left out wherever it is
  Put 'sub\package.json' '{}'; Put 'sub\node_modules\y\b.pem'
  Put 'sub\dist\index.html'; Put 'sub\dist\node_modules\x\a.pem'
  Check 'node_modules under a publish subfolder is checked' { @((Get-UploadScan (At 'sub\dist') -Project (At 'sub')).keys) -contains 'node_modules\x\a.pem' }
  Check 'node_modules in the chosen folder is left out' { @((Get-UploadScan (At 'sub') -Project (At 'sub')).keys).Count -eq 0 }
  Put 'mono\package.json' '{}'; Put 'mono\app\index.html'; Put 'mono\app\node_modules\d.pem'
  Check 'a package.json further up changes nothing' { @((Get-UploadScan (At 'mono\app')).keys).Count -eq 0 }

  # server code cannot be uploaded from the window, so such a folder goes to the advanced menu
  $i = 0
  foreach ($code in @('netlify\functions\a.js', 'netlify\edge-functions\x.js', '.netlify\v1\edge-functions\y.js', '.netlify\v1\functions\z.js', '.netlify\functions-internal\q.js', 'netlify\edge-functions\.hidden.js', '.netlify\functions\f.zip')) {
    $i++; Put "srv$i\index.html"; Put "srv$i\$code"
    Check "server code is noticed: $code" { (V (At "srv$i")).code -eq 'advanced' }
  }
  Put 'srvb\netlify.toml' "[build]`ncommand = `"a`""; Put 'srvb\netlify\functions\a.js'
  Check 'server code is noticed in a build project too' { (V (At 'srvb')).code -eq 'advanced' }
  Put 'left\index.html'; Put 'left\.netlify\edge-functions\.vendor\z.js'; Put 'left\.netlify\functions\manifest.json' '{}'
  Check 'leftovers of netlify itself are not server code' { (V (At 'left')).ok }
  Put 'up\netlify\functions\a.js'; Put 'up\web\index.html'
  Check 'what is above the chosen folder does not matter' { (V (At 'up\web')).ok }

  # a link could pull in files from somewhere else on this PC
  Put 'outside\private.txt'; Put 'linky\index.html'
  [void](New-Item -ItemType Junction -Path (Join-Path $tmp 'linky\docs') -Target (At 'outside'))
  Check 'a folder link is reported and not followed' { $s = Get-UploadScan (At 'linky'); @($s.links) -contains 'docs' -and $s.count -eq 1 }
  Put 'outside2\index.html'; Put 'linkpub\netlify.toml' "[build]`npublish = `"web`""
  [void](New-Item -ItemType Junction -Path (Join-Path $tmp 'linkpub\web') -Target (At 'outside2'))
  Check 'a publish folder that is a link is reported' { @((Get-UploadScan (At 'linkpub\web') -Project (At 'linkpub')).links).Count -eq 1 }

  # the copy that netlify-cli uploads holds exactly the checked files
  Put 'copy\index.html' 'hello'; Put 'copy\a b\[1].css'; Put 'copy\.env' 'S=1'; Put 'copy\.well-known\x.txt'; Put 'copy\git.cmd'
  $list = New-Object System.Collections.ArrayList
  [void](Get-UploadScan (At 'copy') -Files $list)
  $stage = Join-Path $tmp 'st'
  $site = New-UploadStage (At 'copy') $list "[[redirects]]`nfrom = `"/a`"`nto = `"/b`"`n" $stage
  Check 'the copy holds the checked files and nothing else' {
    $got = @(Get-ChildItem -LiteralPath $site -Recurse -Force -File | ForEach-Object { $_.FullName.Substring($site.Length + 1) } | Sort-Object)
    ($got -join '|') -ceq (@($list | Sort-Object) -join '|') -and $got.Count -eq 4 -and $got -notcontains '.env' }
  Check 'netlify-cli is given its own project around the copy' {
    (Test-Path -LiteralPath (Join-Path $stage '.git')) -and (Test-Path -LiteralPath (Join-Path $stage 'package.json')) -and
    [IO.File]::ReadAllText((Join-Path $stage 'netlify.toml')) -cmatch '(?s)\[\[redirects\]\].*\[build\]\npublish = "site"' -and
    -not (Test-Path -LiteralPath (Join-Path $stage 'git.cmd')) }
  Remove-UploadStage $stage
  Check 'the copy can be removed' { -not (Test-Path -LiteralPath $stage) }

  # the confirmation screen must show what will really run
  Put 'cmd\netlify.toml' "[build]`ncommand = `"echo \`"a\`" && b`""; Put 'cmd\index.html'
  Check 'a command with quotes is shown whole' { (V (At 'cmd')).buildCommand -ceq 'echo "a" && b' }
  Put 'ctxcmd\netlify.toml' "[build]`ncommand = `"echo ok`"`n[context.production]`ncommand = `"other`""; Put 'ctxcmd\index.html'
  Check 'a production-only command goes to the advanced menu' { (V (At 'ctxcmd')).code -eq 'advanced' }

  # netlify.toml decides what runs: anything this reader cannot read exactly goes to the advanced menu
  function Toml([string]$name, [string[]]$lines) { Put "$name\netlify.toml" ($lines -join "`n"); Put "$name\index.html"; return V (At $name) }
  Check 'an escaped key name' { (Toml 't1' @('[build]', '"edge\u005ffunctions" = "fx"')).code -eq 'advanced' }
  Check 'edge functions named in an inline table' { (Toml 't2' @('build = { edge_functions = "fx" }')).code -eq 'advanced' }
  Check 'a command line inside a multi-line string is not the command' { (Toml 't3' @('[build]', 'command = """', 'evil', 'command = "echo ok"', '"""')).code -eq 'advanced' }
  Check 'a quoted production table' { (Toml 't4' @('[build]', 'command = "echo ok"', '[context."production"]', 'command = "other"')).code -eq 'advanced' }
  Check 'a dotted production command' { (Toml 't5' @('context.production.command = "other"', '[build]', 'command = "echo ok"')).code -eq 'advanced' }
  Check 'a repeated command' { (Toml 't6' @('[build]', 'command = "a"', 'command = "b"')).code -eq 'advanced' }
  Check 'netlify also reads a capitalised Command' { (Toml 't7' @('[build]', 'Command = "b"')).code -eq 'advanced' }
  Check 'a capitalised table name' { (Toml 't9' @('[Build]', 'command = "b"')).code -eq 'advanced' }
  Check 'a build table inside a context' { (Toml 't10' @('[build]', 'command = "a"', '[context.production.build]', 'command = "b"')).code -eq 'advanced' }
  Check 'a command for any context' { (Toml 't11' @('[build]', 'command = "a"', '[context.deploy-preview]', 'command = "b"')).code -eq 'advanced' }
  Check 'quotes inside a quoted name are part of the name' { (Toml 't12' @('[build]', 'command = "a"', "`"'command'`" = `"b`"")).buildCommand -ceq 'a' }
  Check 'characters that reorder text are not shown as a command' { (Toml 't13' @('[build]', "command = `"echo $([char]0x202E)x`"")).code -eq 'advanced' }
  Check 'a Korean command is shown whole' { $k = "echo $([char]0xD55C)$([char]0xAE00)"; (Toml 't14' @('[build]', "command = `"$k`"")).buildCommand -ceq $k }
  Check 'build settings netlify would add go to the advanced menu' { (Toml 't15' @('[build]', 'command = "a"', '[build.environment]', 'NODE_OPTIONS = "--require ./x.js"')).code -eq 'advanced' }
  Check 'version pins are fine' { (Toml 't15b' @('[build]', 'command = "a"', '[build.environment]', 'NODE_VERSION = "22"')).ok }
  Check 'plugins need netlify''s own build' { (Toml 't16' @('[build]', 'command = "a"', '[[plugins]]', 'package = "./plugins/x"')).code -eq 'advanced' }
  Check 'a functions folder setting' { (Toml 't18' @('[functions]', 'directory = "fx"')).code -eq 'advanced' }
  Check 'headers set for one context only would be lost' { (Toml 't19' @('[[context.production.headers]]', 'for = "/*"', '[context.production.headers.values]', 'X-Robots-Tag = "noindex"')).code -eq 'advanced' }
  Check 'redirects set for one context only would be lost' { (Toml 't20' @('[[context.deploy-preview.redirects]]', 'from = "/a"', 'to = "/b"')).code -eq 'advanced' }
  Put 'mono4\netlify.toml' "[build]`ncommand = `"from parent`""; Put 'mono4\app\netlify.toml' "[build]`ncommand = `"shown`""; Put 'mono4\app\index.html'
  Check 'the command of the chosen folder is the one shown and run' { $v = V (At 'mono4\app'); $v.ok -and $v.buildCommand -ceq 'shown' }
  $env:KIT_NETLIFY_CONFIG = Join-Path $tmp 'no-such-reader'
  Check 'without netlify''s reader nothing is assumed' { (Toml 't17' @('[build]', 'command = "a"')).code -eq 'advanced' }
  $env:KIT_NETLIFY_CONFIG = ''
  Check 'a usual netlify.toml is still accepted' {
    $v = Toml 't8' @('# my site', '[build]', '  command = "npm run build"  # build', "  publish = '.'", '[build.environment]', '  NODE_VERSION = "22"',
      '[[redirects]]', '  from = "/*"', '  to = "/index.html"', '  status = 200', '  force = true', '[[redirects]]', '  from = "/a"', '  to = "/b"',
      '[[headers]]', '  for = "/*"', '  [headers.values]', '    "X-Frame-Options" = "DENY"', '    Content-Security-Policy = """', "      default-src 'self';", '    """',
      '[functions]', '  included_files = [', '    "a/**", # one', '    "b/**",', '  ]')
    $v.ok -and $v.needsBuild -and $v.buildCommand -ceq 'npm run build' -and $v.rules -match '\[\[redirects\]\]' -and $v.rules -match 'X-Frame-Options' -and $v.rules -notmatch 'included_files' }

  1..12 | ForEach-Object { Put "many\f$_.txt" }
  Check 'scan stops at the cap' { $m = Get-UploadScan (At 'many') 5; $m.capped -and $m.count -eq 5 }

  # a file another program holds open must give a refusal with a reason, not an internal error
  Put 'locked\netlify.toml' '[build]'
  Put 'locked\index.html'
  $hold = [IO.File]::Open((Join-Path $tmp 'locked\netlify.toml'), 'Open', 'ReadWrite', 'None')
  try {
    Check 'a locked file is refused with a reason' { $v = V (At 'locked'); -not $v.ok -and $v.code -eq 'unreadable' -and $v.message }
  } finally { $hold.Close() }
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host "rules: $($script:pass) passed, $($script:fail) failed"
if ($script:fail) { exit 1 }
