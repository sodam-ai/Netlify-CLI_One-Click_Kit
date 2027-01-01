# Install or remove netlify-cli for the helper window (no questions, no pauses).
# Exit codes: 0 done, 1 something was left behind, 2 Node.js or npm missing or too old,
#             3 install failed, 9 removal not confirmed.
param(
  [Parameter(Mandatory = $true)][ValidateSet('install', 'uninstall')][string]$Action,
  [string]$Answer = ''
)
$ErrorActionPreference = 'Continue'
# npm.cmd and netlify.cmd start "node" by name, and cmd would take one lying in the working folder
# (the kit may sit in Downloads) before the installed one
$env:NoDefaultCurrentDirectoryInExePath = '1'
[Console]::OutputEncoding = New-Object Text.UTF8Encoding($false)

function Find-Program([string]$name) {
  $c = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($c) { return $c.Source }
  return $null
}

# npm's own global folder is put first on PATH, so the netlify command there is the one we see
function Add-NpmPrefix([string]$npm) {
  $prefix = [string](& $npm config get prefix | Select-Object -First 1)
  if ($prefix.Trim()) { $env:PATH = $prefix.Trim() + ';' + $env:PATH }
  return $prefix.Trim()
}

function Install-Tool {
  Write-Host '[1/3] Node.js 확인 중'
  $node = Find-Program 'node'
  if (-not $node) { Write-Host '      Node.js 가 없어요. https://nodejs.org 에서 LTS(22.13 이상)를 설치해 주세요.'; exit 2 }
  $text = [string](& $node -v | Select-Object -First 1)
  $version = $null
  if (-not [version]::TryParse(($text.Trim().TrimStart('v') -replace '-.*$', ''), [ref]$version) -or $version -lt [version]'22.13.0') {
    Write-Host ('      Node.js 가 너무 예전 버전이에요: ' + $text + ' (22.13.0 이상 필요)'); exit 2
  }
  $npm = Find-Program 'npm.cmd'
  if (-not $npm) { Write-Host '      npm 이 없어요. Node.js 를 다시 설치해 주세요.'; exit 2 }
  if (-not (Add-NpmPrefix $npm)) { Write-Host '      npm 전역 폴더를 찾지 못했어요.'; exit 3 }

  Write-Host '[2/3] Netlify CLI 설치 중 (3~10분 걸릴 수 있어요. 창을 닫지 마세요.)'
  & $npm install -g netlify-cli | Out-Host
  if ($LASTEXITCODE -ne 0) {
    Write-Host '      한 번 더 시도합니다 (npm 임시 저장소 정리 후).'
    & $npm cache clean --force | Out-Null
    & $npm install -g netlify-cli | Out-Host
    if ($LASTEXITCODE -ne 0) {
      Write-Host '      설치가 끝나지 않았어요. 인터넷, 백신, 방화벽, 디스크 공간을 확인해 주세요.'; exit 3
    }
  }

  Write-Host '[3/3] 설치 확인 중'
  if (-not (Find-Program 'netlify.cmd')) { Write-Host '      설치는 실행됐지만 netlify 명령이 아직 보이지 않아요.'; exit 0 }
  Write-Host 'ALL DONE - 설치를 마쳤어요.'
  exit 0
}

function Remove-Tool {
  if ($Answer -cne 'YES') { exit 9 }
  $npm = Find-Program 'npm.cmd'
  if ($npm) { [void](Add-NpmPrefix $npm) }
  $left = $false

  Write-Host '[1/3] 로그아웃'
  $netlify = Find-Program 'netlify.cmd'
  if ($netlify) { & $netlify logout | Out-Null }

  Write-Host '[2/3] Netlify CLI 제거'
  if ($npm) { & $npm uninstall -g netlify-cli | Out-Host } else { Write-Host '      npm 이 없어 건너뜁니다.' }

  Write-Host '[3/3] 로그인·설정 정보 삭제'
  foreach ($base in @(@($env:APPDATA, 'netlify'), @($env:LOCALAPPDATA, 'netlify'), @($env:USERPROFILE, '.netlify'))) {
    if (-not $base[0]) { continue }
    $dir = Join-Path $base[0] $base[1]
    if (-not (Test-Path -LiteralPath $dir)) { continue }
    # rd does not follow links inside the folder; the name travels in a variable so that & is safe
    $env:KIT_RD = $dir
    & $env:ComSpec /d /c 'rd /s /q "%KIT_RD%"' | Out-Null
    if (Test-Path -LiteralPath $dir) { Write-Host ('      지우지 못했어요: ' + $dir); $left = $true }
  }

  if (Find-Program 'netlify.cmd') { Write-Host '      netlify 명령이 아직 남아 있어요. PC 를 다시 시작한 뒤 다시 해 주세요.'; exit 1 }
  if ($left) { Write-Host '      일부 폴더가 남았어요. 다른 창을 모두 닫고 다시 해 주세요.'; exit 1 }
  Write-Host 'ALL DONE - 제거를 마쳤어요. 내 웹사이트 파일과 Node.js 는 그대로입니다.'
  exit 0
}

if ($Action -eq 'install') { Install-Tool } else { Remove-Tool }
