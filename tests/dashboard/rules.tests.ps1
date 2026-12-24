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
  Check 'inline-table build settings go to the advanced menu' { (V (At 'tinline')).code -eq 'advanced' }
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
  # netlify-cli only leaves node_modules out when the uploaded folder is its project root
  Put 'sub\.git\HEAD'; Put 'sub\package.json' '{}'; Put 'sub\node_modules\y\b.pem'
  Put 'sub\dist\index.html'; Put 'sub\dist\node_modules\x\a.pem'
  Check 'node_modules under a publish subfolder is checked' { @((Get-UploadScan (At 'sub\dist') -Project (At 'sub')).keys) -contains 'node_modules\x\a.pem' }
  Check 'node_modules is left out at the project root' { @((Get-UploadScan (At 'sub') -Project (At 'sub')).keys).Count -eq 0 }
  Put 'repo\.git\HEAD'; Put 'repo\web\index.html'; Put 'repo\web\node_modules\c.pem'
  Check 'a plain folder inside a git repository is not the project root' { @((Get-UploadScan (At 'repo\web') -Project (At 'repo\web')).keys).Count -eq 1 }

  # the topmost package.json above a folder becomes the project root
  Put 'mono\package.json' '{}'; Put 'mono\app\index.html'; Put 'mono\app\node_modules\d.pem'
  Check 'a package.json further up means node_modules is uploaded' { @((Get-UploadScan (At 'mono\app') -Project (At 'mono\app')).keys).Count -eq 1 }
  Put 'mono2\.git\HEAD'; Put 'mono2\package.json' '{}'; Put 'mono2\app\package.json' '{}'; Put 'mono2\app\node_modules\e.pem'
  Check 'a repository package.json wins over the folder own one' { @((Get-UploadScan (At 'mono2\app') -Project (At 'mono2\app')).keys).Count -eq 1 }

  # edge functions run on this PC while deploying, build or not
  Put 'edge\index.html'; Put 'edge\netlify\edge-functions\x.js'
  Check 'edge functions without a build go to the advanced menu' { $v = V (At 'edge'); -not $v.ok -and $v.code -eq 'advanced' }
  Put 'edge2\index.html'; Put 'edge2\netlify.toml' "[build]`nedge_functions = `"fx`""
  Check 'a custom edge functions folder is noticed' { (V (At 'edge2')).code -eq 'advanced' }
  Put 'edge3\index.html'; Put 'edge3\.netlify\v1\edge-functions\y.js'
  Check 'generated edge functions are noticed' { (V (At 'edge3')).code -eq 'advanced' }
  Put 'mono3\netlify\edge-functions\x.js'; Put 'mono3\web\index.html'
  Check 'edge functions in a parent folder are noticed' { (V (At 'mono3\web')).code -eq 'advanced' }
  Put 'edge4\index.html'; Put 'edge4\.netlify\edge-functions\.vendor\z.js'
  Check 'a leftover cache folder is not edge code' { (V (At 'edge4')).ok }

  # the confirmation screen must show what will really run
  Put 'cmd\netlify.toml' "[build]`ncommand = `"echo \`"a\`" && b`""; Put 'cmd\index.html'
  Check 'a command with quotes is shown whole' { (V (At 'cmd')).buildCommand -ceq 'echo "a" && b' }
  Put 'ctxcmd\netlify.toml' "[build]`ncommand = `"echo ok`"`n[context.production]`ncommand = `"other`""; Put 'ctxcmd\index.html'
  Check 'a production-only command goes to the advanced menu' { (V (At 'ctxcmd')).code -eq 'advanced' }

  # netlify.toml decides what runs: anything this reader cannot read exactly goes to the advanced menu
  function Toml([string]$name, [string[]]$lines) { Put "$name\netlify.toml" ($lines -join "`n"); Put "$name\index.html"; return V (At $name) }
  Check 'an escaped key name' { (Toml 't1' @('[build]', '"edge\u005ffunctions" = "fx"')).code -eq 'advanced' }
  Put 't2\netlify.toml' 'build = { publish = "#", edge_functions = "fx" }'; Put 't2\web\index.html'
  Check 'edge functions hidden in a parent inline table' { (V (At 't2\web')).code -eq 'advanced' }
  Check 'a command line inside a multi-line string is not the command' { (Toml 't3' @('[build]', 'command = """', 'evil', 'command = "echo ok"', '"""')).code -eq 'advanced' }
  Check 'a quoted production table' { (Toml 't4' @('[build]', 'command = "echo ok"', '[context."production"]', 'command = "other"')).code -eq 'advanced' }
  Check 'a dotted production command' { (Toml 't5' @('context.production.command = "other"', '[build]', 'command = "echo ok"')).code -eq 'advanced' }
  Check 'a repeated command' { (Toml 't6' @('[build]', 'command = "a"', 'command = "b"')).code -eq 'advanced' }
  Check 'key names are case sensitive' { (Toml 't7' @('[build]', 'command = "a"', 'Command = "b"')).buildCommand -ceq 'a' }
  Check 'a usual netlify.toml is still accepted' {
    $v = Toml 't8' @('# my site', '[build]', '  command = "npm run build"  # build', "  publish = '.'", '[build.environment]', '  NODE_VERSION = "22"',
      '[[redirects]]', '  from = "/*"', '  to = "/index.html"', '  status = 200', '  force = true', '[[redirects]]', '  from = "/a"', '  to = "/b"',
      '[[headers]]', '  for = "/*"', '  [headers.values]', '    "X-Frame-Options" = "DENY"', '    Content-Security-Policy = """', "      default-src 'self';", '    """',
      '[functions]', '  included_files = [', '    "a/**", # one', '    "b/**",', '  ]', '[[plugins]]', '  package = "x"', '[context.deploy-preview]', '  command = "other"')
    $v.ok -and $v.needsBuild -and $v.buildCommand -ceq 'npm run build' }
  Put 'edge5\index.html'; Put 'edge5\netlify\edge-functions\.hidden.js'
  Check 'a hidden file is still edge code' { (V (At 'edge5')).code -eq 'advanced' }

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
