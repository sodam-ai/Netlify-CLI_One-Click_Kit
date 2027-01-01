# Looking after a site that already exists. These commands run in an empty folder of the kit's own
# and name the site by its id, so no folder of the user's is read.

function Get-ManageDir {
  $d = Join-Path $WorkDir 'manage'
  if (-not (Test-Path -LiteralPath (Join-Path $d 'package.json'))) {
    # its own package.json and .git keep netlify-cli from looking further up for a project
    [void][IO.Directory]::CreateDirectory((Join-Path $d '.git'))
    [IO.File]::WriteAllText((Join-Path $d 'package.json'), '{"name":"netlify-kit-manage","private":true}', (New-Object Text.UTF8Encoding($false)))
  }
  return $d
}

function New-SiteCommand([string]$siteId, [string[]]$cliArgs, [scriptblock]$take) {
  $step = New-NodeStep $cliArgs (Get-ManageDir) $take
  $step.env = @{ NETLIFY_SITE_ID = $siteId }
  return $step
}

# netlify-cli's env:list answers "nothing" when Netlify cannot be reached and shows only one
# environment, so the names are asked for directly. Only the names leave this PC's memory.
function New-EnvListStep($t, [hashtable]$query, [scriptblock]$take) {
  return New-SiteCommand $t.siteId @('api', 'getEnvVars', '--data', (ConvertTo-Json -Compress -InputObject $query)) $take
}

function Get-EnvKeys($list) { return @(@($list) | ForEach-Object { [string]$_.key } | Where-Object { $_ } | Sort-Object -Unique) }

$takeEnvSite = {
  param($t, $out)
  $site = Get-LastJson $out
  $t.account = if ($site.account_slug) { [string]$site.account_slug } else { [string]$site.account_id }
  if (-not $t.account) { return 'badoutput' }
  $t.steps.Enqueue((New-EnvListStep $t @{ account_id = $t.account; site_id = $t.siteId } $takeEnvNames))
  return $null
}

$takeEnvNames = {
  param($t, $out)
  $list = Get-LastJson $out
  if ($null -eq $list) { return 'badoutput' }
  $t.result = @{ names = (Get-EnvKeys $list); shared = @() }
  # values set for the whole team; some members may not read them, so a failure here is let pass
  $step = New-EnvListStep $t @{ account_id = $t.account } $takeEnvShared
  $step.optional = $true
  $t.steps.Enqueue($step)
  return $null
}

$takeEnvShared = {
  param($t, $out)
  $own = $t.result.names
  $t.result.shared = @((Get-EnvKeys (Get-LastJson $out)) | Where-Object { $own -cnotcontains $_ })
  return $null
}

$takeDeploys = {
  param($t, $out)
  $list = Get-LastJson $out
  $t.result = @{ items = @(@($list) | Where-Object { $_.id } | ForEach-Object {
        @{ state = [string]$_.state; context = [string]$_.context; created = [string]$_.created_at; title = [string]$_.title
          url = [string]$_.deploy_ssl_url; error = (Hide-Private ([string]$_.error_message)) }
      }) }
  return $null
}

$takeFunctions = {
  param($t, $out)
  $list = Get-LastJson $out
  $names = @(@($list) | ForEach-Object { $_.functions } | ForEach-Object { if ($_.name) { [string]$_.name } else { [string]$_.n } } | Where-Object { $_ } | Sort-Object -Unique)
  $t.result = @{ names = $names }
  return $null
}

$takeLogs = {
  param($t, $out)
  $text = Hide-Private $out
  if ($text.Length -gt 20000) { $text = $text.Substring($text.Length - 20000) }
  $t.result = @{ text = $text.Trim() }
  return $null
}

$takeSiteCreated = {
  param($t, $out)
  $j = Get-LastJson $out
  if (-not $j.id) { return 'badoutput' }
  $t.result = @{ id = [string]$j.id; name = [string]$j.name }
  return $null
}

function Get-EnvChange($b, [string]$siteId) {
  $key = [string]$b.key
  if ($key -notmatch '^[A-Za-z_][A-Za-z0-9_]{0,254}\z') { return @{ no = (Refuse 'envkey') } }
  if ([string]$b.confirm -cne 'YES') { return @{ no = (Refuse 'confirm') } }
  if ([string]$b.act -eq 'site-env-unset') {
    return @{ step = (New-SiteCommand $siteId @('env:unset', $key, '--force') $null) }
  }
  $value = [string]$b.value
  if (-not $value -or $value.Length -gt 5000 -or $value.Contains([char]0)) { return @{ no = (Refuse 'envvalue') } }
  # "--" keeps a value that starts with - from being read as an option
  return @{ step = (New-SiteCommand $siteId @('env:set', '--force', '--', $key, $value) $null) }
}

function Get-SiteStepFor($b, [string]$siteId) {
  $data = ConvertTo-Json -Compress -InputObject @{ site_id = $siteId; per_page = 15 }
  switch ([string]$b.act) {
    'site-env' { return @{ step = (New-SiteCommand $siteId @('api', 'getSite', '--data', (ConvertTo-Json -Compress -InputObject @{ site_id = $siteId })) $takeEnvSite) } }
    'site-deploys' { return @{ step = (New-SiteCommand $siteId @('api', 'listSiteDeploys', '--data', $data) $takeDeploys) } }
    'site-functions' { return @{ step = (New-SiteCommand $siteId @('api', 'searchSiteFunctions', '--data', $data) $takeFunctions) } }
    'site-logs' {
      $since = [string]$b.since
      if ($since -notmatch '^(1h|24h|7d)\z') { return @{ no = (Refuse 'since') } }
      return @{ step = (New-SiteCommand $siteId @('logs', '--since', $since) $takeLogs) }
    }
    default { return Get-EnvChange $b $siteId }
  }
}

# returns @{ no = <refusal> } or @{ steps; extra }
function Get-ManageRequest($b) {
  if ([string]$b.act -eq 'site-create') {
    $no = Test-DeployTarget @{ newName = [string]$b.newName; team = [string]$b.team }
    if ($no) { return @{ no = $no } }
    $a = @('sites:create', '--name', [string]$b.newName, '-a', [string]$b.team, '--disable-linking', '--json')
    return @{ steps = @((New-NodeStep $a (Get-ManageDir) $takeSiteCreated)); extra = @{} }
  }
  $siteId = [string]$b.siteId
  if ($siteId -notmatch '^[A-Za-z0-9-]+\z') { return @{ no = (Refuse 'target') } }
  $r = Get-SiteStepFor $b $siteId
  if ($r.no) { return $r }
  return @{ steps = @($r.step); extra = @{ siteId = $siteId; account = '' } }
}
