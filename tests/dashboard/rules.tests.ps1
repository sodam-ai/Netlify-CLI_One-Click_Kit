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
  Put 'toml\package.json' '{"devDependencies":{"x":"1"}}'
  Check 'toml build project' { $v = V (At 'toml'); $v.ok -and $v.needsBuild -and $v.needsParts -and $v.publishDir -eq (Join-Path $tmp 'toml\out') }
  Put 'toml\node_modules\m\i.js'; Put 'toml\node_modules\.package-lock.json' '{}'
  Check 'parts present' { -not (V (At 'toml')).needsParts }
  Put 'tomlslash\netlify.toml' "[build]`r`npublish = '/web/'`r`n"
  Put 'tomlslash\web\index.html'
  Check 'toml publish without command' { $v = V (At 'tomlslash'); $v.ok -and -not $v.needsBuild -and $v.publishDir -eq (Join-Path $tmp 'tomlslash\web') }
  Put 'base\netlify.toml' "[build]`r`nbase = `"app`"`r`n"
  Check 'toml base is uploaded by netlify itself' { (V (At 'base')).mode -eq 'full' }
  Put 'ctx\netlify.toml' "[context.production]`r`npublish = `"prod`"`r`n"
  Put 'ctx\index.html'
  Check 'toml per-context publish is uploaded by netlify itself' { (V (At 'ctx')).mode -eq 'full' }
  Put 'out\netlify.toml' "[build]`r`npublish = `"../site`"`r`n"
  Check 'publish outside the folder is refused' { (V (At 'out')).code -eq 'outside' }
  Put 'outdrive\netlify.toml' "[build]`r`npublish = `"C:\\Windows`"`r`n"; Put 'outdrive\index.html'
  Check 'publish on another drive is refused with the same reason' { (V (At 'outdrive')).code -eq 'outside' }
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
  Check 'build command without publish does not upload the source' { (V (At 'tnopub')).code -eq 'nopublish' }
  Put 'keys2\index.html'; Put 'keys2\id_rsa'; Put 'keys2\id_ed25519'; Put 'keys2\a.p12'; Put 'keys2\b.ppk'; Put 'keys2\id_rsa.pub'
  Check 'scan finds private keys without the usual endings' { @((Get-UploadScan (At 'keys2')).keys).Count -eq 4 }

  Put 'multi\netlify.toml' "[build]`r`ncommand = `"`"`"`r`nnpm run build`r`n`"`"`"`r`n"
  Put 'multi\index.html'
  Check 'a multi-line command cannot be shown, so it is uploaded by netlify itself' { (V (At 'multi')).mode -eq 'full' }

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

  # plain functions go up with the checked copy; other server code needs netlify itself
  $i = 0
  foreach ($code in @('netlify\functions\a.js', 'netlify\edge-functions\x.js', '.netlify\v1\edge-functions\y.js', '.netlify\v1\functions\z.js', '.netlify\functions-internal\q.js', 'netlify\edge-functions\.hidden.js', '.netlify\functions\f.zip')) {
    $i++; Put "srv$i\index.html"; Put "srv$i\$code"
    Check "server code is noticed: $code" { $v = V (At "srv$i"); if ($code -eq 'netlify\functions\a.js') { $v.ok -and $v.mode -eq 'copy' -and $v.functionsDir -eq (Join-Path $tmp "srv$i\netlify\functions") } else { $v.ok -and $v.mode -eq 'full' } }
  }
  Put 'srvb\netlify.toml' "[build]`ncommand = `"a`""; Put 'srvb\netlify\functions\a.js'
  Check 'server code is noticed in a build project too' { (V (At 'srvb')).code -eq 'codepublic' }
  Put 'srvo\netlify.toml' "[build]`ncommand = `"a`"`npublish = `"out`""; Put 'srvo\netlify\functions\a.js'
  Check 'a build with its own output folder is uploaded by netlify itself' { (V (At 'srvo')).mode -eq 'full' }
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
  Check 'a production-only command is uploaded by netlify itself' { (V (At 'ctxcmd')).mode -eq 'full' }

  # netlify.toml decides what runs: anything this reader cannot read exactly is never read as a simple project
  function Toml([string]$name, [string[]]$lines) { Put "$name\netlify.toml" ($lines -join "`n"); Put "$name\index.html"; return V (At $name) }
  Check 'an escaped key name' { (Toml 't1' @('[build]', '"edge\u005ffunctions" = "fx"')).mode -eq 'full' }
  Check 'edge functions named in an inline table' { (Toml 't2' @('build = { edge_functions = "fx" }')).mode -eq 'full' }
  Check 'a command line inside a multi-line string is not the command' { (Toml 't3' @('[build]', 'command = """', 'evil', 'command = "echo ok"', '"""')).mode -eq 'full' }
  Check 'a quoted production table' { (Toml 't4' @('[build]', 'command = "echo ok"', '[context."production"]', 'command = "other"')).mode -eq 'full' }
  Check 'a dotted production command' { (Toml 't5' @('context.production.command = "other"', '[build]', 'command = "echo ok"')).mode -eq 'full' }
  Check 'a repeated command' { (Toml 't6' @('[build]', 'command = "a"', 'command = "b"')).mode -eq 'full' }
  Check 'netlify also reads a capitalised Command' { (Toml 't7' @('[build]', 'Command = "b"')).mode -eq 'full' }
  Check 'a capitalised table name' { (Toml 't9' @('[Build]', 'command = "b"')).mode -eq 'full' }
  Check 'a build table inside a context' { (Toml 't10' @('[build]', 'command = "a"', '[context.production.build]', 'command = "b"')).mode -eq 'full' }
  Check 'a command for any context' { (Toml 't11' @('[build]', 'command = "a"', '[context.deploy-preview]', 'command = "b"')).mode -eq 'full' }
  Check 'quotes inside a quoted name are part of the name' { (Toml 't12' @('[build]', 'command = "a"', "`"'command'`" = `"b`"")).buildCommand -ceq 'a' }
  Check 'characters that reorder text are not shown as a command' { (Toml 't13' @('[build]', "command = `"echo $([char]0x202E)x`"")).mode -eq 'full' }
  Check 'a Korean command is shown whole' { $k = "echo $([char]0xD55C)$([char]0xAE00)"; (Toml 't14' @('[build]', "command = `"$k`"")).buildCommand -ceq $k }
  Check 'build settings netlify would add are left to netlify itself' { (Toml 't15' @('[build]', 'command = "a"', '[build.environment]', 'NODE_OPTIONS = "--require ./x.js"')).mode -eq 'full' }
  Check 'version pins are fine' { (Toml 't15b' @('[build]', 'command = "a"', '[build.environment]', 'NODE_VERSION = "22"')).ok }
  Check 'plugins need netlify''s own build' { (Toml 't16' @('[build]', 'command = "a"', '[[plugins]]', 'package = "./plugins/x"')).mode -eq 'full' }
  Check 'a functions folder setting' { (Toml 't18' @('[functions]', 'directory = "fx"')).mode -eq 'full' }
  Check 'headers set for one context only would be lost' { (Toml 't19' @('[[context.production.headers]]', 'for = "/*"', '[context.production.headers.values]', 'X-Robots-Tag = "noindex"')).mode -eq 'full' }
  Check 'redirects set for one context only would be lost' { (Toml 't20' @('[[context.deploy-preview.redirects]]', 'from = "/a"', 'to = "/b"')).mode -eq 'full' }
  Put 'mono4\netlify.toml' "[build]`ncommand = `"from parent`""; Put 'mono4\app\netlify.toml' "[build]`ncommand = `"shown`""; Put 'mono4\app\index.html'
  Check 'the command of the chosen folder is the one shown and run' { $v = V (At 'mono4\app'); $v.ok -and $v.buildCommand -ceq 'shown' }
  $env:KIT_NETLIFY_CONFIG = Join-Path $tmp 'no-such-reader'
  Check 'without netlify''s reader nothing is assumed' { (Toml 't17' @('[build]', 'command = "a"')).mode -eq 'full' }
  $env:KIT_NETLIFY_CONFIG = ''
  Check 'a usual netlify.toml is still accepted' {
    $v = Toml 't8' @('# my site', '[build]', '  command = "npm run build"  # build', "  publish = '.'", '[build.environment]', '  NODE_VERSION = "22"',
      '[[redirects]]', '  from = "/*"', '  to = "/index.html"', '  status = 200', '  force = true', '[[redirects]]', '  from = "/a"', '  to = "/b"',
      '[[headers]]', '  for = "/*"', '  [headers.values]', '    "X-Frame-Options" = "DENY"', '    Content-Security-Policy = """', "      default-src 'self';", '    """',
      '[functions]', '  included_files = [', '    "a/**", # one', '    "b/**",', '  ]')
    $v.ok -and $v.needsBuild -and $v.buildCommand -ceq 'npm run build' -and $v.rules -match '\[\[redirects\]\]' -and $v.rules -match 'X-Frame-Options' -and $v.rules -notmatch 'included_files' }

  # projects with server features: which way they go up
  Put 'fnpkg\index.html'; Put 'fnpkg\package.json' '{"dependencies":{"x":"1"}}'; Put 'fnpkg\netlify\functions\a.js'
  Check 'functions with packages need netlify itself and parts' { $v = V (At 'fnpkg'); $v.ok -and $v.mode -eq 'full' -and $v.needsParts }
  Put 'plain\index.html'
  Check 'a plain page goes up as a checked copy' { $v = V (At 'plain'); $v.mode -eq 'copy' -and -not $v.functionsDir }
  Put 'fnonly\netlify\functions\a.js'
  Check 'functions without a page are left to netlify' { (V (At 'fnonly')).mode -eq 'full' }
  Put 'fnkey\index.html'; Put 'fnkey\netlify\functions\a.js'; Put 'fnkey\netlify\functions\k.pem'
  $fk = New-Object System.Collections.ArrayList
  [void](Get-UploadScan (At 'fnkey') -Files $fk)
  $fs = Join-Path $tmp 'st2'
  $fsite = New-UploadStage (At 'fnkey') $fk '' $fs -Functions (At 'fnkey\netlify\functions')
  Check 'functions are copied beside the site, not into the pages' { (Test-Path -LiteralPath (Join-Path $fs 'functions\a.js')) -and -not (Test-Path -LiteralPath (Join-Path $fsite 'netlify\functions\a.js')) -and (Test-Path -LiteralPath (Join-Path $fsite 'index.html')) }
  Remove-UploadStage $fs

  Put 'nodeps\index.html'; Put 'nodeps\package.json' '{}'; Put 'nodeps\netlify\functions\a.js'
  Check 'an empty package list never asks for parts' { $v = V (At 'nodeps'); $v.mode -eq 'full' -and -not $v.needsParts }

  # server code must never become a page anyone can read
  Check 'code and project files are left out of the pages' { $h = @((V (At 'fnpkg')).hide); $h -contains 'netlify\functions' -and $h -contains 'package.json' -and $h -contains 'netlify.toml' }
  Put 'sep\public\index.html'; Put 'sep\netlify\functions\a.js'; Put 'sep\package.json' '{}'; Put 'sep\netlify.toml' "[build]`npublish = `"public`"`n"
  Check 'pages in their own folder need nothing left out' { $v = V (At 'sep'); $v.ok -and @($v.hide).Count -eq 0 }
  Put 'rootbuild\index.html'; Put 'rootbuild\netlify\functions\a.js'; Put 'rootbuild\netlify.toml' "[build]`ncommand = `"npm run build`"`npublish = `".`"`n"
  Check 'a build that writes beside server code is refused' { $v = V (At 'rootbuild'); -not $v.ok -and $v.code -eq 'codepublic' }
  Put 'ownfn\index.html'; Put 'ownfn\api\a.js'; Put 'ownfn\netlify.toml' "[functions]`ndirectory = `"api`"`n"
  Check 'a functions folder of its own is left out too' { $v = V (At 'ownfn'); $v.ok -and $v.mode -eq 'full' -and @($v.hide) -contains 'api' }
  Put 'basep\web\index.html'; Put 'basep\web\netlify\functions\a.js'; Put 'basep\netlify.toml' "[build]`nbase = `"web`"`n"
  Check 'a base folder with server code beside the pages is refused' { (V (At 'basep')).code -eq 'codepublic' }
  Put 'fnroot\index.html'; Put 'fnroot\netlify.toml' "[functions]`ndirectory = `".`"`n"
  Check 'publishing the functions folder itself is refused' { (V (At 'fnroot')).code -eq 'codepublic' }

  # netlify uploads the folder a [context] block names, so only what was checked may go up
  Put 'ctx\dist\index.html'; Put 'ctx\other\index.html'; Put 'ctx\other\server.pem'
  Put 'ctx\netlify.toml' "[build]`npublish = `"dist`"`n[context.production]`npublish = `"other`"`n"
  Check 'a context that moves the publish folder is refused' { (V (At 'ctx')).code -eq 'contextpublish' }
  Put 'ctx2\dist\index.html'; Put 'ctx2\netlify.toml' "[build]`npublish = `"dist`"`n[context.deploy-preview.build]`npublish = `"other`"`n"
  Check 'also when written as the context build table' { (V (At 'ctx2')).code -eq 'contextpublish' }
  Put 'ctxsame\dist\index.html'; Put 'ctxsame\netlify.toml' "[build]`npublish = `"dist`"`n[context.production]`npublish = `"./dist/`"`n"
  Check 'a context naming the same folder is fine' { (V (At 'ctxsame')).ok }
  Put 'ctxup\index.html'; Put 'ctxup\netlify.toml' "[context.production]`npublish = `"../elsewhere`"`n"
  Check 'a context folder the check cannot cover is refused without a build publish too' { (V (At 'ctxup')).code -eq 'contextpublish' }

  Put 'ctx3\dist\index.html'; Put 'ctx3\netlify.toml' "[build]`npublish = `"dist`"`n[context.production.Build]`npublish = `"other`"`n"
  Check 'capital letters in the table name change nothing' { (V (At 'ctx3')).code -eq 'contextpublish' }
  Put 'ctx4\dist\index.html'; Put 'ctx4\netlify.toml' "[build]`npublish = `"dist`"`n[Context.production]`nPublish = `"other`"`n"
  Check 'nor in the context and key names' { (V (At 'ctx4')).code -eq 'contextpublish' }
  Put 'ctx5\index.html'; Put 'ctx5\netlify.toml' "[Build]`nPublish = `"../elsewhere`"`n"
  Check 'a capital build table cannot point outside' { (V (At 'ctx5')).code -eq 'contextpublish' }

  # cmd cannot start in a network folder, so npm and builds would run in the Windows folder
  $share = { param($p) '\\localhost\' + $p.Substring(0, 1) + '$' + $p.Substring(2) }
  Put 'net\index.html'; Put 'net\package.json' '{"dependencies":{"x":"1"}}'; Put 'netplain\index.html'
  Put 'net\netlify.toml' "[build]`ncommand = `"npm run build`"`npublish = `"dist`"`n"
  . (Join-Path $root 'lib\dash_local.ps1')
  if (Test-Path -LiteralPath (& $share (At 'net'))) {
    Check 'a network folder that needs npm is refused' { (V (& $share (At 'net'))).code -eq 'network' }
    Check 'a network folder with plain pages still goes up' { (V (& $share (At 'netplain'))).ok }
    Put 'netctx\index.html'; Put 'netctx\netlify.toml' "[context.production]`ncommand = `"echo hi`"`n"
    Check 'a network folder with a command in a context is refused' { (V (& $share (At 'netctx'))).code -eq 'network' }
    Check 'a network project is not run on this PC' { -not (Get-LocalFolder (& $share (At 'net'))).ok }
    Check 'network plain pages can still be previewed' { (Get-LocalFolder (& $share (At 'netplain'))).ok }
  } else { Write-Host '  (skipped: this PC has no \\localhost\C$ share, network checks not run)' }

  # netlify's preview server hands out whatever publish names, even a folder above the chosen one
  Put 'mono\.git\HEAD'; Put 'mono\index.html'; Put 'mono\up\index.html'
  Put 'mono\up\netlify.toml' "[build]`npublish = `"../`"`n"
  Check 'local run refuses a publish folder above the chosen one' { -not (Get-LocalFolder (At 'mono\up')).ok }
  Put 'mono\devup\index.html'; Put 'mono\devup\netlify.toml' "[dev]`npublish = `"..`"`n"
  Check 'the same from the dev table' { -not (Get-LocalFolder (At 'mono\devup')).ok }
  Put 'mono\ctxup\index.html'; Put 'mono\ctxup\netlify.toml' "[context.dev]`npublish = `"../`"`n"
  Check 'the same from a context table' { -not (Get-LocalFolder (At 'mono\ctxup')).ok }
  Put 'mono\in\dist\index.html'; Put 'mono\in\index.html'; Put 'mono\in\netlify.toml' "[build]`npublish = `"dist`"`n"
  Check 'local run with a publish folder inside still works' { (Get-LocalFolder (At 'mono\in')).ok }
  Put 'mono\locked\index.html'; Put 'mono\locked\netlify.toml' "[build]`n"
  $held = [IO.File]::Open((Join-Path $tmp 'mono\locked\netlify.toml'), 'Open', 'Read', 'None')
  try { Check 'a locked settings file gets a reason, not an internal error' { $r = Get-LocalFolder (At 'mono\locked'); -not $r.ok -and $r.message } }
  finally { $held.Close() }

  Put 'mono\capup\index.html'; Put 'mono\capup\netlify.toml' "[Build]`nPublish = `"../`"`n"
  Check 'the same with capital letters' { -not (Get-LocalFolder (At 'mono\capup')).ok }

  # netlify can read publish from a "base" folder (settings file or website), so its own upload may
  # take another folder than the one named: nothing there may go up unseen
  . (Join-Path $root 'lib\dash_publish.ps1')
  function Scan([string]$rel) { $d = At $rel; return Get-FolderScan (V $d) $d }
  $ctxEnv = "[context.production.environment]`nA = `"1`"`n"
  Put 'b1\dist\index.html'; Put 'b1\web\dist\index.html'; Put 'b1\web\dist\server.pem'
  Put 'b1\netlify.toml' "[build]`nbase = `"web`"`npublish = `"dist`"`n"
  Check 'a key in the base folder is found' { @((Scan 'b1').keys).Count -eq 1 }
  Put 'b2\dist\index.html'; Put 'b2\web\dist\server.pem'; Put 'b2\netlify.toml' "[build]`npublish = `"dist`"`n$ctxEnv"
  Check 'also when only the website names the base' { @((Scan 'b2').keys).Count -eq 1 }
  Put 'b3\dist\index.html'; Put 'b3\dist\data.sql'; Put 'b3\netlify.toml' "[build]`npublish = `"dist`"`n$ctxEnv"
  Check 'a file is listed once, not twice' { @((Scan 'b3').suspicious).Count -eq 1 }
  Put 'b4\web\.out\index.html'; Put 'b4\web\.out\server.pem'; Put 'b4\netlify.toml' "[build]`nbase = `"web`"`npublish = `".out`"`n"
  Check 'a dot folder under base is checked too' { @((Scan 'b4').keys).Count -eq 1 }
  [void](At 'git\.git'); Put 'git\site\index.html'; Put 'git\site\netlify.toml' "[build]`nbase = `"other`"`n"
  Check 'base inside a bigger git project is refused' { $v = V (At 'git\site'); -not $v.ok -and $v.code -eq 'base' }
  Check 'and is not run on this PC either' { -not (Get-LocalFolder (At 'git\site')).ok }
  [void](At 'gitown\.git'); Put 'gitown\index.html'; Put 'gitown\web\index.html'; Put 'gitown\netlify.toml' "[build]`nbase = `"web`"`n"
  Check 'base in the git project folder itself is fine' { (V (At 'gitown')).ok }
  Put 'b5\index.html'; Put 'b5\netlify.toml' "[context.production]`nbase = `"../`"`n"
  Check 'a base that leaves the folder is refused' { (V (At 'b5')).code -eq 'base' }
  Put 'b6\web\index.html'; Put 'b6\netlify.toml' "[build]`nbase = `"web`"`n"; Put 'b6\web\netlify.toml' "[build]`npublish = `"../private`"`n"
  Check 'a second netlify.toml in base naming its own folder is refused' { (V (At 'b6')).code -eq 'base' }
  Put 'b7\web\index.html'; Put 'b7\netlify.toml' "[build]`nbase = `"web`"`n"; Put 'b7\web\netlify.toml' "[[headers]]`nfor = `"/*`"`n[headers.values]`nX-A = `"1`"`n"
  Check 'a second netlify.toml with only headers is fine' { (V (At 'b7')).ok }

  # names the whole-folder walk passes over are looked at on their own
  Put 'b8\index.html'; Put 'b8\.x\server.pem'; Put 'b8\netlify.toml' "[build]`nbase = `".x`"`n"
  Check 'a dot base folder with no publish line is checked' { @((Scan 'b8').keys).Count -eq 1 }
  Put 'b9\index.html'; Put 'b9\web\node_modules\site\server.pem'; Put 'b9\netlify.toml' "[build]`nbase = `"web`"`npublish = `"node_modules/site`"`n"
  Check 'a publish folder under node_modules inside base is checked' { @((Scan 'b9').keys).Count -eq 1 }
  Put 'b10\index.html'; Put 'b10\node_modules\app\server.pem'; Put 'b10\netlify.toml' "[build]`nbase = `"node_modules/app`"`n"
  Check 'a base folder under node_modules is checked' { @((Scan 'b10').keys).Count -eq 1 }
  Put 'b11\web\index.html'; Put 'b11\netlify.toml' "[build]`nbase = `"web`"`n"; Put 'b11\web\netlify.toml' "[functions]`ndirectory = `"../other`"`n"
  Check 'a second netlify.toml in base naming a functions folder is refused' { (V (At 'b11')).code -eq 'base' }
  Put 'git\fx\index.html'; Put 'git\fx\netlify.toml' "[functions]`ndirectory = `"../shared`"`n"
  Check 'a functions folder above a folder inside a git project is refused' { (V (At 'git\fx')).code -eq 'base' }
  Put 'git\fx2\index.html'; Put 'git\fx2\netlify.toml' "[functions]`ndirectory = `"api`"`n"
  Check 'its own functions folder is still fine' { (V (At 'git\fx2')).ok }

  # what the kit could not read itself is not handed to netlify's own upload
  Put 'un\index.html'; Put 'un\netlify.toml' "[build]`ncommand = `"a`"`ncommand = `"b`"`n"
  Check 'an upload with unread settings is refused' {
    $d = At 'un'; $no = Test-DeployReady ([pscustomobject]@{ trust = 'YES' }) (V $d) $d
    $no.body.err -eq 'folder' -and $no.body.message -match 'netlify\.toml' }

  # netlify serves from the base folder: a link there leaves the chosen folder just the same
  Put 'j2\outside\index.html'; Put 'j2\site\index.html'; Put 'j2\site\web\keep.txt'
  Put 'j2\site\netlify.toml' "[build]`nbase = `"web`"`npublish = `"dist`"`n"
  [void](New-Item -ItemType Junction -Path (Join-Path $tmp 'j2\site\web\dist') -Target (Join-Path $tmp 'j2\outside'))
  try { Check 'a linked publish folder under base is not run' { -not (Get-LocalFolder (At 'j2\site')).ok } }
  finally { [IO.Directory]::Delete((Join-Path $tmp 'j2\site\web\dist')) }

  # netlify takes the same settings under other capitals and under [functions."*"]
  foreach ($case in @(
      @('fc1', "[build]`nFunctions = `"../shared`"`n", 'a capital Functions key above the folder is refused'),
      @('fc2', "[Build]`nfunctions = `"../shared`"`n", 'a capital [Build] section naming a folder above is refused'),
      @('fc3', "[functions.`"*`"]`ndirectory = `"../shared`"`n", 'a wildcard functions folder above is refused'))) {
    Put ('git\' + $case[0] + '\index.html'); Put ('git\' + $case[0] + '\netlify.toml') $case[1]
    $at = At ('git\' + $case[0])
    Check $case[2] { (V $at).code -eq 'base' }
  }
  Put 'git\fc4\index.html'; Put 'git\fc4\netlify.toml' "[functions.`"*`"]`ndirectory = `"api`"`n"
  Check 'its own wildcard functions folder is still fine' { (V (At 'git\fc4')).ok }
  Put 'b12\web\index.html'; Put 'b12\netlify.toml' "[build]`nbase = `"web`"`n"; Put 'b12\web\netlify.toml' "[functions.`"*`"]`ndirectory = `"other`"`n"
  Check 'a second netlify.toml in base with a wildcard functions folder is refused' { (V (At 'b12')).code -eq 'base' }
  Put 'b13\index.html'; Put 'b13\web\dist\index.html'; Put 'b13\web\dist\node_modules\x\server.pem'
  Put 'b13\netlify.toml' "[build]`nbase = `"web`"`npublish = `"dist`"`n"
  Check 'node_modules inside the publish folder under base is checked' { @((Scan 'b13').keys) -contains 'web\dist\node_modules\x\server.pem' }
  Put 'b14\index.html'; Put 'b14\web\server.pem'; Put 'b14\netlify.toml' "[build]`nbase = `"web`"`n"
  Check 'a file under base is listed once' { @((Scan 'b14').keys).Count -eq 1 }

  # a settings file the kit cannot read must not switch the local checks off
  Put 'u\in\index.html'; Put 'u\in\netlify.toml' "[build]`npublish = `"../`"`n[Context.x]`npublish = { toString = 1, valueOf = 1 }`n"
  Check 'an odd publish value does not blind the reader' { -not (Get-LocalFolder (At 'u\in')).ok }
  Put 'u2\index.html'; Put 'u2\netlify.toml' "[build`n"
  Check 'an unreadable settings file stops a local run' { $r = Get-LocalFolder (At 'u2'); -not $r.ok -and $r.message }

  # the preview server follows a link out of the folder
  Put 'j\outside\index.html'; Put 'j\site\index.html'; Put 'j\site\netlify.toml' "[build]`npublish = `"dist`"`n"
  [void](New-Item -ItemType Junction -Path (Join-Path $tmp 'j\site\dist') -Target (Join-Path $tmp 'j\outside'))
  try { Check 'a publish folder that is a link is not run' { -not (Get-LocalFolder (At 'j\site')).ok } }
  finally { [IO.Directory]::Delete((Join-Path $tmp 'j\site\dist')) }

  # names that usually hold secrets are shown before anything goes up
  $names =@('credentials.json', 'serviceAccountKey.json', 'my-service-account.json', 'prod.env', 'backup.sql', 'data.sqlite', 'users.csv', 'vault.kdbx', 'old.bak')
  Put 'leak\index.html'; foreach ($n in $names) { Put "leak\$n" }
  Put 'leak\design-tokens.css'; Put 'leak\environment.js'
  $ls = Get-UploadScan (At 'leak')
  Check 'likely secret files are flagged' { @($names | Where-Object { @($ls.suspicious) -notcontains $_ }).Count -eq 0 }
  Check 'ordinary files are not flagged' { @($ls.suspicious).Count -eq $names.Count }
  1..30 | ForEach-Object { Put "long\f$_.txt" }
  Check 'the list shows more than twenty names' { @((Get-UploadScan (At 'long')).sample).Count -eq 30 }

  1..12 | ForEach-Object { Put "many\f$_.txt" }
  Check 'scan stops at the cap' { $m = Get-UploadScan (At 'many') 5; $m.capped -and $m.count -eq 5 }

  # a file another program holds open must give a refusal with a reason, not an internal error
  Put 'locked\netlify.toml' '[build]'
  Put 'locked\index.html'
  $hold = [IO.File]::Open((Join-Path $tmp 'locked\netlify.toml'), 'Open', 'ReadWrite', 'None')
  try {
    Check 'a locked file is refused with a reason' { $v = V (At 'locked'); -not $v.ok -and $v.code -eq 'unreadable' -and $v.message }
  } finally { $hold.Close() }

  # npm makes no node_modules for an empty list, so asking for an install would never end
  Put 'emptylist\netlify.toml' "[build]`r`n  command = `"npm run build`"`r`n  publish = `"out`"`r`n"; Put 'emptylist\package.json' '{}'
  Check 'a build project with nothing to install goes straight to the build' { $v = V (At 'emptylist'); $v.needsBuild -and -not $v.needsParts }

  # --- a folder that cannot be listed must not be left out without a word ---
  Put 'deny\index.html'; Put 'deny\assets\a.png'
  $closed = Join-Path $tmp 'deny\assets'
  & icacls.exe $closed /deny ($env:USERNAME + ':(RD)') | Out-Null
  try {
    Check 'a folder that cannot be listed is reported' { @((Get-UploadScan (At 'deny')).unread) -contains 'assets' }
  } finally { & icacls.exe $closed /remove:d $env:USERNAME | Out-Null }

  # --- parts count as installed only when the installer finished ---
  Put 'half\package.json' '{"dependencies":{"x":"1"}}'; [void](At 'half\node_modules')
  Check 'a half-done install is offered again' { Test-HasPackages (At 'half') }
  foreach ($mark in @('.package-lock.json', '.yarn-integrity', '.modules.yaml', '.yarn-state.yml')) {
    Put "done$mark\package.json" '{"dependencies":{"x":"1"}}'; Put "done$mark\node_modules\$mark"
    Check "a finished install is left alone ($mark)" { -not (Test-HasPackages (At "done$mark")) }
  }
  Put 'bun\package.json' '{"dependencies":{"x":"1"}}'; Put 'bun\bun.lock'; [void](At 'bun\node_modules')
  Check 'a bun project is left alone' { -not (Test-HasPackages (At 'bun')) }

  # --- the helper's own small functions, taken out of the files that start a server ---
  $wanted = @{ 'lib\dash_server.ps1' = @('Hide-Private', 'Get-ErrorKind', 'Get-NodeInfo'); 'lib\dash_local.ps1' = @('Get-ReadyPage', 'Get-LocalUrl', 'Get-LocalState', 'Get-LocalLog', 'Read-Tail', 'Test-LocalRunning') }
  foreach ($file in $wanted.Keys) {
    $tree = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root $file), [ref]$null, [ref]$null)
    foreach ($n in $wanted[$file]) {
      $fn = $tree.Find({ param($a) $a -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -eq $n }.GetNewClosure(), $true)
      . ([scriptblock]::Create($fn.Extent.Text))
    }
  }

  Check 'addresses and keys are hidden' { (Hide-Private 'mail a.b+c@ex-am.co.kr key nfp_abcdefgh1234 end') -eq 'mail (email) key (key) end' }
  $long = 'QUJDREVGR0hJSktMTU5PUFFS' * 1700
  Check 'a long line without spaces does not freeze the helper' { $sw = [Diagnostics.Stopwatch]::StartNew(); [void](Hide-Private $long); $sw.ElapsedMilliseconds -lt 3000 }

  Check 'a full upload: a build saying "not found" is not a missing site' { (Get-ErrorKind 'Module not found: Error: Cannot resolve ./x (401 modules), access denied' 'full') -eq 'failed' }
  Check 'a full upload: a missing site is still recognised' { (Get-ErrorKind ' > Error: Project not found. Please rerun' 'full') -eq 'notfound' }
  Check 'a full upload: an expired sign-in is still recognised' { (Get-ErrorKind 'JSONHTTPError: Unauthorized' 'full') -eq 'relogin' -and (Get-ErrorKind ' > Error: Unauthorized: could not retrieve project' 'full') -eq 'relogin' }

  $fakeNode = Join-Path $tmp 'fakenode.cmd'
  function Find-Node { return $fakeNode }
  [IO.File]::WriteAllText($fakeNode, "@echo v18.0.0`r`n")
  Check 'an old Node.js is reported' { -not (Get-NodeInfo).ok }
  [IO.File]::WriteAllText($fakeNode, "@echo v24.0.0`r`n")
  Check 'an upgraded Node.js is noticed without reopening' { (Get-NodeInfo).ok }

  Put 'out\index.html'; Put 'inner\app\netlify.toml' "[build]`npublish = `"../../out`""
  Check 'a page outside the project folder is never served' { (Get-ReadyPage (At 'inner\app')) -eq '' }

  $log = Join-Path $tmp 'run.log'
  [IO.File]::WriteAllText($log, "Local dev server ready: http://localhost:8888`r`n")
  $script:local = @{ proc = @{ HasExited = $false }; kind = 'dev'; dir = $tmp; outFile = $log; errFile = (Join-Path $tmp 'none.log'); last = $null }
  Check 'the running address is found' { (Get-LocalState).url -eq 'http://localhost:8888' }
  [IO.File]::AppendAllText($log, ("request line`r`n" * 4000))
  Check 'the running address stays after much output' { (Get-LocalState).url -eq 'http://localhost:8888' }

  # --- the black window's upload uses the same rules ---
  $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'lib\start.ps1'), [ref]$null, [ref]$null)
  foreach ($n in @('New-ClassicStage', 'Publish-ClassicStage')) {
    $fn = $ast.Find({ param($a) $a -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -eq $n }.GetNewClosure(), $true)
    . ([scriptblock]::Create($fn.Extent.Text))
  }
  $Root = $kit
  function netlify { $script:seen = @{ args = @($args); cwd = (Get-Location).Path } }
  Put 'classic\index.html'; Put 'classic\.env' 'A=1'; Put 'classic\.netlify\state.json' '{"siteId":"abc-123"}'
  $stage = New-ClassicStage (At 'classic')
  Check 'classic upload copies only what may go up' { $stage -and (Test-Path -LiteralPath (Join-Path $stage.site 'index.html')) -and -not (Test-Path -LiteralPath (Join-Path $stage.site '.env')) }
  Publish-ClassicStage $stage (At 'classic') $false
  Check 'classic upload runs netlify in the copy, on the linked site, as a preview' { $script:seen.cwd -eq $stage.root -and ($script:seen.args -join ' ') -eq ('deploy --no-build --dir ' + $stage.site + ' --site abc-123') }
  Publish-ClassicStage $stage (At 'classic') $true
  Check 'classic publish adds --prod only when asked' { $script:seen.args -contains '--prod' }
  Remove-UploadStage $stage.root
  Put 'classickey\index.html'; Put 'classickey\server.pem'
  Check 'classic upload refuses a key file' { -not (New-ClassicStage (At 'classickey')) }
  Put 'classicfull\index.html'; Put 'classicfull\package.json' '{}'; Put 'classicfull\netlify\functions\a.js'
  Check 'classic upload sends server projects to the window' { -not (New-ClassicStage (At 'classicfull')) }
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host "rules: $($script:pass) passed, $($script:fail) failed"
if ($script:fail) { exit 1 }
