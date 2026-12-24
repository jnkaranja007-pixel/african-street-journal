#Requires -Version 5.1
<#
.SYNOPSIS
  Guards the front page: the continent, the six sliding stories, and the phone page ending
  at the browser's bar with no empty band. Fails when an edit touched their code.
.DESCRIPTION
  The owner chose the front page on 24 Dec 2026: a big continent with six sliding stories
  under it. It had been changed by the way, in edits about something else, and the owner
  asked for a lock on their positions. It can still be improved: a new feature or a fix is
  recorded here on purpose (-Update), never by accident. Their positions and sizes, which
  tools/stress/site-check.mjs measures in a real browser, change only at the owner's request.
  The band under the country strip on phones joined it the same day, once the owner had seen
  it gone on their own phone.

  This compares a fingerprint of every piece that makes them (their styles, the code that
  draws the map and slides the stories, their place in index.html, the block the daily run
  writes) with scripts/front-lock.json. The stories themselves are not part of it: the
  daily run changes those every morning. Spacing and line endings do not count.
.PARAMETER Update
  Records the pieces as they are now, after an improvement made on purpose that leaves the
  positions alone, or a change the owner asked for. Say which in -Why.
.USAGE
  ./scripts/test-front-lock.ps1
  ./scripts/test-front-lock.ps1 -Update -Why 'Slides can be shared; nothing moved'
.NOTES
  Exit 0 = untouched. Exit 1 = something changed, or a piece cannot be found.
#>
param([switch]$Update, [string]$Why = '', [string]$Root = '')

$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Split-Path $PSScriptRoot -Parent }
$lockPath = Join-Path $Root 'scripts/front-lock.json'

function Read-Source([string]$Path) { return [IO.File]::ReadAllText((Join-Path $Root $Path), [Text.Encoding]::UTF8) }

function Get-Fingerprint([string]$Text) {
  $plain = [regex]::Replace($Text, '\s+', ' ').Trim()
  $sha = [Security.Cryptography.SHA256]::Create()
  try { return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($plain))) -replace '-', '').ToLowerInvariant() }
  finally { $sha.Dispose() }
}

# The text from one marker up to the next; '' when either is missing or not unique.
function Get-Between([string]$Text, [string]$From, [string]$To) {
  $a = $Text.IndexOf($From, [StringComparison]::Ordinal)
  if ($a -lt 0 -or $Text.IndexOf($From, $a + 1, [StringComparison]::Ordinal) -ge 0) { return '' }
  $b = $Text.IndexOf($To, $a, [StringComparison]::Ordinal)
  if ($b -lt 0) { return '' }
  return $Text.Substring($a, $b - $a)
}

# Every style rule whose selector matches, with the screen sizes it applies to. For the map,
# the row it stands in and the story card also the map's own colours.
$frontCard = '\.stage\b|\.landing-|\.home-front|\.home-story|\.hf-|\.map-key|#map\b|#home-front'
$phoneEnd = '\.ticker-wrap|\.ticker button|\.bar-floats|^main$'
function Get-FrontStyles([string]$Css, [string]$Selectors, [switch]$Colours) {
  $css = [regex]::Replace($Css, '(?s)/\*.*?\*/', '')
  $out = New-Object System.Collections.Generic.List[string]
  $stack = New-Object System.Collections.Generic.List[string]
  foreach ($m in [regex]::Matches($css, '([^{}]*)([{}])')) {
    $text = $m.Groups[1].Value.Trim()
    if ($m.Groups[2].Value -eq '{') { $stack.Add($text); continue }
    if ($stack.Count) {
      $selector = $stack[$stack.Count - 1]
      if ([regex]::IsMatch($selector, $Selectors)) {
        $out.Add(($stack.ToArray() -join ' { ') + ' { ' + $text + ' }')
      }
      if ($Colours) { foreach ($c in [regex]::Matches($text, '--(?:map|front)-[a-z-]+\s*:[^;]*')) { $out.Add($selector + ' { ' + $c.Value + ' }') } }
      $stack.RemoveAt($stack.Count - 1)
    }
  }
  return ($out.ToArray() -join "`n")
}

$app = Read-Source 'app.js'
# The page with today's stories taken out of the two cards.
$page = [regex]::Replace((Read-Source 'index.html'), '(?s)(<section class="home-front[^>]*>).*?(</section>)', '$1$2')

$pieces = [ordered]@{
  'styles of the continent and the story card (styles.css)' = Get-FrontStyles (Read-Source 'styles.css') $frontCard -Colours
  'how the continent is drawn and sized (app.js)'           = Get-Between $app 'const LAKES = ' 'let pendingPointerEvent'
  'how the six stories slide (app.js)'                      = Get-Between $app '  function storyMarkup(' 'const trigger = event.target.closest(''[data-home-story]'')'
  'the shapes of the 55 countries (data/app-core.js)'       = Get-Between (Read-Source 'data/app-core.js') 'window.UNITED_AFRICA_DATA.countries =' 'window.UNITED_AFRICA_DATA.countryDetail ='
  'their place on the page (index.html)'                    = Get-Between $page '<div class="landing-stage-row">' '<div class="your-desk"'
  'phones: the page ends at the bar, no band (styles.css)'  = Get-FrontStyles (Read-Source 'styles.css') $phoneEnd
  'phones: the page ends at the bar, no band (app.js)'      = Get-Between $app 'function floatingBarGap(' 'window.addEventListener(''resize'', fitFloatingBar)'
  'the card the daily run writes (build-home-front.ps1)'    = Get-Between (Read-Source 'scripts/build-home-front.ps1') 'function Get-HomeStory(' '$html = '
}

$now = [ordered]@{}
$lost = 0
foreach ($name in $pieces.Keys) {
  if (-not $pieces[$name]) { Write-Host "  FAIL cannot find: $name" -ForegroundColor Red; $lost++; continue }
  $now[$name] = Get-Fingerprint $pieces[$name]
}

if ($Update) {
  if ($lost) { Write-Host '[front-lock] not updated: a piece is missing.' -ForegroundColor Red; exit 1 }
  if (-not $Why.Trim()) {
    Write-Host '[front-lock] not updated. Say in -Why what was improved, or what the owner asked for.' -ForegroundColor Red
    exit 1
  }
  $lock = [ordered]@{ why = $Why.Trim(); recorded = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd'); pieces = $now }
  [IO.File]::WriteAllText($lockPath, (($lock | ConvertTo-Json) -replace "`r`n", "`n") + "`n", (New-Object Text.UTF8Encoding($false)))
  Write-Host "[front-lock] recorded $($now.Count) pieces"
  exit 0
}

if (-not (Test-Path $lockPath)) { Write-Host '[front-lock] scripts/front-lock.json is missing.' -ForegroundColor Red; exit 1 }
$lock = [IO.File]::ReadAllText($lockPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
$changed = $lost
foreach ($name in $now.Keys) {
  if ([string]$lock.pieces.$name -cne $now[$name]) { Write-Host "  FAIL changed: $name" -ForegroundColor Red; $changed++ }
  else { Write-Host "  PASS untouched: $name" }
}
if ($changed) {
  Write-Host ''
  Write-Host '[front-lock] This change touches the front page as the owner locked it: the continent, the sliding stories, or the phone page ending at the browser bar.' -ForegroundColor Red
  Write-Host 'By accident? Undo that part. An improvement on purpose? Keep the positions and sizes as they'
  Write-Host 'are, show the owner a picture, then: scripts/test-front-lock.ps1 -Update -Why ''what and why''.'
  exit 1
}
Write-Host '[front-lock] OK - the continent, the sliding stories and the phone page''s end are untouched'
exit 0
