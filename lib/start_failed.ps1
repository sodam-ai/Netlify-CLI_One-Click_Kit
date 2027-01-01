# Run by 시작하기.bat when the helper window could not open: say why, and keep the reason in a file.
# KIT_WHY is the bat's guess; KIT_WORK\fail holds the helper's own reason when it got that far.
$why = [string]$env:KIT_WHY
if ($env:KIT_WORK) {
  $mark = Join-Path $env:KIT_WORK 'fail'
  if (Test-Path -LiteralPath $mark) { $why = [string](Get-Content -LiteralPath $mark -Raw -Encoding UTF8) }
}
$why = ($why -replace '\s+', ' ').Trim()
if (-not $why) { $why = 'unknown' }

$text = switch ($why) {
  'page-missing' { '키트 파일이 빠져 있어요. 받은 ZIP 을 새 폴더에 다시 풀어 주세요.' }
  'temp-folder' { '임시 폴더를 만들지 못했어요. 디스크 공간을 확인하고 PC 를 다시 시작해 주세요.' }
  'timeout' { '30초 안에 창이 준비되지 않았어요. 백신이 막았거나 PC 가 바쁠 수 있어요. 잠시 뒤 다시 실행해 주세요.' }
  'no-browser' { 'Microsoft Edge(또는 Chrome)를 찾지 못했어요. Edge 를 설치한 뒤 다시 실행해 주세요.' }
  'no-port' { '창이 쓸 통로를 열지 못했어요. PC 를 다시 시작한 뒤 해 주세요.' }
  default { '창을 여는 중 문제가 생겼어요.' }
}

$dir = if ($env:KIT_DATA_DIR) { $env:KIT_DATA_DIR } else { Join-Path $env:LOCALAPPDATA 'NetlifyOneClickKit' }
$file = Join-Path $dir 'last-start-error.txt'
try {
  [void][IO.Directory]::CreateDirectory($dir)
  [IO.File]::WriteAllText($file, ('time=' + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + "`r`nreason=" + $why + "`r`n"), [Text.Encoding]::UTF8)
} catch { $file = $null }

Write-Host ''
Write-Host ('  ' + $text) -ForegroundColor Yellow
Write-Host ('  이유 코드: ' + $why)
if ($file) { Write-Host ('  이 내용은 여기에 남겼어요: ' + $file) }
