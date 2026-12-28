#Requires -Version 5.1
<#
.SYNOPSIS
  Write the data the front page needs to show itself in another language.
.DESCRIPTION
  The front page (index.html, app.js) has a language menu. A reader who picks a language
  gets the same page, with the stories and the main labels in that language. This writes
  two files per language from what the translation run already keeps:

    data/lang-<lang>.js       window.ASJ_LANG: the language's name, months and date
                              format, the page's labels (the "app" block of
                              data/i18n/<lang>.json, keyed by the English text),
                              country and topic names, and each translated story's
                              headline and dek. Loaded before app.js, so it stays small.
    data/lang-<lang>-full.js  window.ASJ_LANG_FULL: each story's "why it matters" line
                              and paragraphs. Loaded with the English prose, after
                              first paint.
    data/lang-<lang>-words.js window.ASJ_LANG_WORDS: the words of the country pages
                              (Signals, Atlas, Compare; the "signals" and "places"
                              blocks). Loaded when the page is idle or a country opens.
    data/earlier/<lang>/      the translated stories that have left the edition but still
                              have their page: <cc>.json for the country's "Earlier
                              stories" (the 30 newest), all.json for the search box and
                              Ask the desk, a row each: country, headline, slug, day, topic.

  Stories are keyed by the desk's articleId, as in data/briefs-<lang>.json. A story with
  no translation yet stays in English on the page, marked as English.
  Run by .github/workflows/translate-edition.yml after each language's translation.
.PARAMETER Lang
  The language code; data/i18n/<Lang>.json must exist.
#>
param([string]$Lang = 'fr')

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$utf8 = New-Object System.Text.UTF8Encoding($false)
. (Join-Path $PSScriptRoot 'lang-script.ps1')   # Get-StoryStrayWord
$i18nPath = Join-Path $root "data\i18n\$Lang.json"
$storePath = Join-Path $root "data\briefs-$Lang.json"
if (-not (Test-Path $i18nPath)) { Write-Host "[$Lang] no $i18nPath; skipped"; exit 0 }
$i18n = [IO.File]::ReadAllText($i18nPath, [Text.Encoding]::UTF8) | ConvertFrom-Json

# Since 15 Dec 2026 not every translated story has a page of its own in the edition
# (build-lang-pages.ps1, -TopStories): "u" marks those that do, so the front page links
# and shares the others' English page instead of a missing one.
$paged = @{}
$listPath = Join-Path $root "data\pages-$Lang.json"
$pageList = @()
if (Test-Path $listPath) {
  try { $pageList = @(([IO.File]::ReadAllText($listPath, [Text.Encoding]::UTF8) | ConvertFrom-Json).pages); foreach ($r in $pageList) { if ($r.id) { $paged[[string]$r.id] = $true } } } catch {}
}

# The English originals, so a word the English also has is not taken for a slip.
$english = @{}
try {
  $state = [IO.File]::ReadAllText((Join-Path $root 'data\briefs-state.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
  foreach ($prop in $state.byCountry.PSObject.Properties) { foreach ($b in @($prop.Value)) { if ($b.articleId) { $english[[string]$b.articleId] = $b } } }
} catch {}

$held = 0
$gone = 0
$light = [ordered]@{}
$full = [ordered]@{}
if (Test-Path $storePath) {
  $store = [IO.File]::ReadAllText($storePath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  foreach ($p in $store.stories.PSObject.Properties) {
    $s = $p.Value
    if (-not $s.headline) { continue }
    # Not in the English edition any more: a story taken down, or yesterday's. Until 28 Dec
    # 2026 the text of a story taken down stayed in these files until the next translation.
    if ($english.Count -and -not $english.ContainsKey($p.Name)) { $gone++; continue }
    # Letters from another alphabet inside a word: the page shows this story in English
    # until translate-briefs.ps1 has a clean translation.
    if (Get-StoryStrayWord $s $Lang $english[$p.Name]) { $held++; continue }
    Set-StoryUnbroken $s $Lang
    $light[$p.Name] = [ordered]@{ h = [string]$s.headline; d = [string]$s.dek }
    if ($paged.ContainsKey($p.Name)) { $light[$p.Name].u = 1 }
    $full[$p.Name] = [ordered]@{ w = [string]$s.why; p = @($s.paragraphs | ForEach-Object { [string]$_ }) }
  }
}

# Stories that have left the edition and can still be read in this language. Until 25 Dec
# 2026 "Earlier stories" and the search box offered every reader the English headlines,
# with a translation of a third to a half of them on the site. A story told again under a
# near-identical headline, or withdrawn, is on neither English list (data/earlier/<cc>.json,
# data/search), so it is left out here too.
$inv = [Globalization.CultureInfo]::InvariantCulture
$rowRe = [regex]'\["([a-z]{2})","(?:[^"\\]|\\.)*","([a-z0-9-]+)","(\d{4}-\d\d-\d\d)"'
$listed = @{}
foreach ($f in @(Get-ChildItem -Path (Join-Path $root 'data\search') -Filter '2*.json' -ErrorAction SilentlyContinue)) {
  foreach ($m in $rowRe.Matches([IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8))) { $listed["$($m.Groups[1].Value)/$($m.Groups[2].Value)"] = $m.Groups[3].Value }
}
$recent = @{}      # the English list of the 30 newest, and the day of its oldest
$recentFrom = @{}
foreach ($f in @(Get-ChildItem -Path (Join-Path $root 'data\earlier') -Filter '??.json' -ErrorAction SilentlyContinue)) {
  foreach ($m in [regex]::Matches([IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8), '"u":\s*"/([a-z]{2})/([a-z0-9-]+)/",\s*"d":\s*"([0-9-]*)"')) {
    $recent["$($m.Groups[1].Value)/$($m.Groups[2].Value)"] = $true
    $c = $m.Groups[1].Value; $d = $m.Groups[3].Value
    if ($d -and (-not $recentFrom[$c] -or [string]::CompareOrdinal($d, $recentFrom[$c]) -lt 0)) { $recentFrom[$c] = $d }
  }
}
$earlierBy = @{}
$earlierSeen = @{}
$langRoot = Join-Path $root ([string]$i18n.path)
foreach ($r in $pageList) {
  $key = "$($r.code)/$($r.slug)"
  if (-not $r.headline -or $earlierSeen.ContainsKey($key) -or $english.ContainsKey([string]$r.id) -or -not $listed.ContainsKey($key)) { continue }
  $day = $listed[$key]
  if (-not $recent.ContainsKey($key) -and $recentFrom[[string]$r.code] -and [string]::CompareOrdinal($day, $recentFrom[[string]$r.code]) -gt 0) { continue }
  if ((Test-Path $langRoot) -and -not (Test-Path (Join-Path $langRoot "$($r.code)\$($r.slug)\index.html"))) { continue }
  $earlierSeen[$key] = $true
  if (-not $earlierBy.ContainsKey([string]$r.code)) { $earlierBy[[string]$r.code] = New-Object System.Collections.Generic.List[object] }
  $earlierBy[[string]$r.code].Add([pscustomobject]@{ sort = "$day $key"; code = [string]$r.code; slug = [string]$r.slug; day = $day; headline = [string]$r.headline; topic = [string]$r.topic })
}
$earlierDir = Join-Path $root "data\earlier\$Lang"
New-Item -ItemType Directory -Force -Path $earlierDir | Out-Null
$allRows = New-Object System.Collections.Generic.List[object]
$earlierCodes = [string[]]@($earlierBy.Keys)
[Array]::Sort($earlierCodes, [StringComparer]::Ordinal)
foreach ($c in $earlierCodes) {
  $bySort = @{}
  foreach ($s in $earlierBy[$c]) { $bySort[$s.sort] = $s }
  $sorts = [string[]]@($bySort.Keys)
  [Array]::Sort($sorts, [StringComparer]::Ordinal)
  [Array]::Reverse($sorts)
  $sorted = @(foreach ($k in $sorts) { $bySort[$k] })
  $few = @($sorted | Select-Object -First 30 | ForEach-Object { [ordered]@{ h = $_.headline; u = "/$($i18n.path)/$($_.code)/$($_.slug)/"; d = $_.day } })
  [IO.File]::WriteAllText((Join-Path $earlierDir "$c.json"), (ConvertTo-Json -InputObject $few -Depth 3 -Compress), $utf8)
  foreach ($s in $sorted) { $allRows.Add([object[]]@($s.code, $s.headline, $s.slug, $s.day, $s.topic)) }
}
[IO.File]::WriteAllText((Join-Path $earlierDir 'all.json'), (ConvertTo-Json -InputObject $allRows.ToArray() -Depth 3 -Compress), $utf8)
foreach ($f in @(Get-ChildItem -Path $earlierDir -Filter '*.json')) {
  if ($f.BaseName -ne 'all' -and -not $earlierBy.ContainsKey($f.BaseName)) { [IO.File]::Delete($f.FullName) }
}

$ui = $i18n.ui
$head = [ordered]@{
  code = [string]$i18n.lang
  path = [string]$i18n.path
  name = [string]$i18n.name
  dir = [string]$i18n.dir
  months = @($i18n.months)
  dateFormat = [string]$i18n.dateFormat
  note = [string]$ui.note
  edition = [string]$ui.edition
  # The "how does this translation read?" box under a translated story.
  fb = [ordered]@{ title = [string]$ui.fbTitle; good = [string]$ui.fbGood; fix = [string]$ui.fbFix; wrong = [string]$ui.fbWrong; note = [string]$ui.fbNote; send = [string]$ui.fbSend; thanks = [string]$ui.fbThanks }
  app = $i18n.app
  countries = $i18n.countries
  topics = $i18n.topics
  paged = $true
  earlier = $earlierCodes -join ','   # the countries with a data/earlier/<lang>/<cc>.json
  stories = $light
}

function Write-Js([string]$file, [string]$global, $obj, [string]$what) {
  $json = $obj | ConvertTo-Json -Depth 8 -Compress
  $text = "// Generated by scripts/build-lang-data.ps1 from data/i18n/$Lang.json and data/briefs-$Lang.json.`n" +
    "// $what`n" + "window.$global = " + $json + ";`n"
  [IO.File]::WriteAllText((Join-Path $root "data\$file"), $text, $utf8)
}
Write-Js "lang-$Lang.js" 'ASJ_LANG' $head 'Read by app.js before the page draws: labels, names, headlines and deks.'
Write-Js "lang-$Lang-full.js" 'ASJ_LANG_FULL' ([ordered]@{ stories = $full }) 'Loaded with the English prose: why-it-matters lines and paragraphs.'
if ($i18n.signals) {
  $words = [ordered]@{ code = [string]$i18n.lang; signals = $i18n.signals }
  if ($i18n.places) { $words.places = $i18n.places }
  if ($i18n.money) { $words.money = $i18n.money }
  Write-Js "lang-$Lang-words.js" 'ASJ_LANG_WORDS' $words 'The words of the country pages: Signals, Atlas and Compare. Loaded when a country opens.'
}
Write-Host "[$Lang] earlier stories: $($allRows.Count) in $($earlierCodes.Count) countries"
Write-Host "[$Lang] front-page data: $($light.Count) stories$(if ($held) { "; $held with stray letters stay in English" })"
