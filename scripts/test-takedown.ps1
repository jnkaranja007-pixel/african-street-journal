#Requires -Version 5.1
# A story taken down (audit-wsj-archive.ps1 -Apply) leaves the lists of recordings and the
# front page's translated data as well as its page: 28 Dec 2026, a withdrawn story's text
# stayed in data/lang-fr.js and its French and Portuguese recordings stayed listed.
param()
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'recording-lists.ps1')
$bad = 0; $done = 0
function Check([string]$Name, [bool]$Ok, [string]$Detail = '') {
  $script:done++
  if ($Ok) { Write-Host "  PASS $Name" } else { $script:bad++; Write-Host "  FAIL $Name $Detail" -ForegroundColor Red }
}

$list = '{"base":"https://example.org/audio/","items":{' + "`n" +
  ' "first-story-aaaaaa": [70,"2026-12-26","496f1d58"],' + "`n" +
  ' "second-story-bbbbbb": [68,"2026-12-26","414685fe"],' + "`n" +
  ' "third-story-cccccc": [86,"2026-12-26","1eb66805"]' + "`n" + '}}' + "`n"
$mid = Remove-RecordingLines $list 'ug' @{ 'ug/second-story-bbbbbb' = $true }
Check 'the story leaves the list, the others stay' (((@(($mid | ConvertFrom-Json).items.PSObject.Properties) | ForEach-Object { $_.Name }) -join ' ') -eq 'first-story-aaaaaa third-story-cccccc') $mid
$end = Remove-RecordingLines $list 'ug' @{ 'ug/third-story-cccccc' = $true }
Check 'the last one can go too' (((@(($end | ConvertFrom-Json).items.PSObject.Properties) | ForEach-Object { $_.Name }) -join ' ') -eq 'first-story-aaaaaa second-story-bbbbbb') $end
Check 'the same page name in another country is another story' ((Remove-RecordingLines $list 'ke' @{ 'ug/second-story-bbbbbb' = $true }) -eq $list)
$none = Remove-RecordingLines $list 'ug' @{ 'ug/first-story-aaaaaa' = $true; 'ug/second-story-bbbbbb' = $true; 'ug/third-story-cccccc' = $true }
Check 'an emptied list is still a list' ($null -ne ($none | ConvertFrom-Json).items -and $none -notmatch 'story') $none

# The translated front-page data, built in a folder of its own.
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('asj-takedown-' + [guid]::NewGuid().ToString('N'))
try {
  $null = New-Item -ItemType Directory -Force -Path (Join-Path $tmp 'scripts'), (Join-Path $tmp 'data\i18n')
  foreach ($f in 'build-lang-data.ps1', 'lang-script.ps1', 'iso-day.ps1') {
    $from = Join-Path $PSScriptRoot $f
    if (Test-Path $from) { Copy-Item $from (Join-Path $tmp 'scripts') }
  }
  $utf8 = New-Object Text.UTF8Encoding($false)
  Copy-Item (Join-Path (Split-Path $PSScriptRoot -Parent) 'data\i18n\fr.json') (Join-Path $tmp 'data\i18n\fr.json')
  $here = '{"byCountry":{"ug":[{"articleId":"aaa","headline":"A bank opens","paragraphs":["One."]}]}}'
  $store = '{"stories":{"aaa":{"code":"ug","headline":"Une banque ouvre","dek":"d","why":"w","paragraphs":["Un."]},"bbb":{"code":"ug","headline":"Une rumeur","dek":"d","why":"w","paragraphs":["Deux."]}}}'
  [IO.File]::WriteAllText((Join-Path $tmp 'data\briefs-state.json'), $here, $utf8)
  [IO.File]::WriteAllText((Join-Path $tmp 'data\briefs-fr.json'), $store, $utf8)
  & (Join-Path $tmp 'scripts\build-lang-data.ps1') -Lang fr *> $null
  $light = [IO.File]::ReadAllText((Join-Path $tmp 'data\lang-fr.js'), [Text.Encoding]::UTF8)
  $full = [IO.File]::ReadAllText((Join-Path $tmp 'data\lang-fr-full.js'), [Text.Encoding]::UTF8)
  Check 'a story in the English edition is in the French data' ($light.Contains('Une banque ouvre') -and $full.Contains('Un.'))
  Check 'one that is not is in neither file' (-not $light.Contains('Une rumeur') -and -not $full.Contains('Deux.'))
} finally { if (Test-Path $tmp) { Remove-Item -Recurse -Force -LiteralPath $tmp } }

if ($bad) { Write-Host "[takedown-test] $bad of $done failed" -ForegroundColor Red; exit 1 }
Write-Host "[takedown-test] OK - $done checks" -ForegroundColor Green
exit 0
