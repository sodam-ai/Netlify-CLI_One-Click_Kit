# Runs the dashboard tests.  powershell -File tests\dashboard\run.ps1 [rules|server|launcher|ui]
param([string]$Only = '')
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$names = @('rules', 'server', 'launcher', 'ui')
if ($Only) { $names = @($Only) }
$bad = 0
foreach ($n in $names) {
  Write-Host "== $n"
  if ($n -eq 'ui') { & node (Join-Path $here 'ui.tests.js') }
  else { & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $here "$n.tests.ps1") }
  if ($LASTEXITCODE -ne 0) { $bad++ }
}
exit $bad
