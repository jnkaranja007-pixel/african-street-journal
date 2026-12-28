#Requires -Version 5.1
# The eight language files (data/i18n/<lang>.json) say the same things: every label of the
# app and of the country pages is there in every language, all 55 countries have a name,
# and "{n} new stories" keeps its {n}. app.js fills {n} and {s} in the order they come, so
# the order must be the same too. The built files the site reads must match.
# The About page's words (data/about.json), the map game's (guess/words.js) and those of
# Save and Saved stories (reader-tools.js) are checked the same way.
# -FilesOnly leaves out the built files (data/lang-<lang>-words.js).
param([string]$Root = (Split-Path -Parent $PSScriptRoot), [switch]$FilesOnly)
$ErrorActionPreference = 'Stop'
$langs = 'fr', 'pt', 'ar', 'sw', 'am', 'ha', 'so', 'zu'
$failed = 0
function Fail([string]$Text) { $script:failed++; Write-Host "[lang-words] FAIL $Text" -ForegroundColor Red }
function Get-Keys($Block) { if ($Block) { return $Block.PSObject.Properties.Name } }
function Get-Slots([string]$Text) { return -join ([regex]::Matches($Text, '\{[a-z]\}') | ForEach-Object { $_.Value }) }

$data = @{}
foreach ($l in $langs) { $data[$l] = [IO.File]::ReadAllText((Join-Path $Root "data\i18n\$l.json"), [Text.Encoding]::UTF8) | ConvertFrom-Json }
$checked = 0
foreach ($block in 'app', 'signals', 'topics', 'countries') {
  $all = @{}
  foreach ($l in $langs) { foreach ($k in (Get-Keys $data[$l].$block)) { $all[$k] = $true } }
  if ($all.Count -lt 5) { Fail "$block is missing or empty"; continue }
  foreach ($l in $langs) {
    $have = @{}
    foreach ($p in $data[$l].$block.PSObject.Properties) {
      $checked++
      $have[$p.Name] = $true
      if (-not ([string]$p.Value).Trim()) { Fail "[$l] $block '$($p.Name)' is empty" }
      if ($block -eq 'signals' -and (Get-Slots $p.Name) -cne (Get-Slots $p.Value)) { Fail "[$l] '$($p.Name)' and its translation do not have the same {n} and {s} in the same order" }
    }
    $missing = @($all.Keys | Where-Object { -not $have.ContainsKey($_) })
    if ($missing.Count) { Fail "[$l] $block lacks $($missing.Count): $(($missing | Sort-Object | Select-Object -First 5) -join '; ')" }
  }
  if ($block -eq 'countries' -and $all.Count -ne 55) { Fail "countries: $($all.Count), expected 55" }
}
# Hausa, Somali and Zulu name the currencies themselves (browsers do not know them).
$money = @(foreach ($l in 'ha', 'so', 'zu') { ,((Get-Keys $data[$l].money | Sort-Object) -join ',') })
if ($money[0].Split(',').Count -lt 42 -or $money[1] -cne $money[0] -or $money[2] -cne $money[0]) { Fail 'the currency names in ha, so and zu are not the same 42' }
foreach ($l in $langs) { if (@($data[$l].months).Count -ne 12) { Fail "[$l] months: $(@($data[$l].months).Count), expected 12" } }

# The boxes a reader meets on a second visit ("Back for Kenya?", "Add the paper to your home
# screen") and the messages under a button stay out of sight on a first look, so they had
# stayed English until 28 Dec 2026. Every line they can show is asked for here by the words
# app.js has now: a line reworded in English has to be reworded in the eight languages.
$app = [IO.File]::ReadAllText((Join-Path $Root 'app.js'), [Text.Encoding]::UTF8) -replace "`r", ''
$shown = @{}
foreach ($name in 'countryFeedLink', 'renderFollowNudge', 'maybeShowInstallPrompt') {
  $source = [regex]::Match($app, "(?s)\nfunction $name\(.*?\n\}\n").Value
  if (-not $source) { Fail "app.js has no function $name any more: change this check with it"; continue }
  $source = (($source -split "`n") | Where-Object { $_ -notmatch '^\s*//' -and $_ -notmatch '\(!LANG && ' }) -join "`n"
  $source = $source -replace "' \+ escapeHtml\(name\) \+ '", '{s}' -replace "' \+\s*\n\s*'", ''
  $piece = "(?:\{s\}|[^<>'`"=;{}])"
  foreach ($m in [regex]::Matches($source, "[>']\s*(?<t>(?:\{s\} [a-z]|[A-Z])$piece*? $piece*?)\s*(?=[<'])")) { $shown[$m.Groups['t'].Value.Trim()] = $name }
}
$shown['Copied'] = 'a button'
foreach ($m in [regex]::Matches($app, "\? 'Copied' : '([^']+)'")) { $shown[$m.Groups[1].Value] = 'a button' }
foreach ($m in [regex]::Matches($app, "say\(ok \? '([^']+)'")) { $shown[$m.Groups[1].Value] = 'the Compare page' }
foreach ($lens in 'farmers', 'investors', 'the diaspora') { foreach ($say in 'Why it matters for', 'Top for', 'Top stories for') { $shown["$say $lens"] = 'Reading for' } }
if ($shown.Count -lt 25) { Fail "only $($shown.Count) lines were read from app.js, expected 25 or more" }
foreach ($line in ($shown.Keys | Sort-Object)) {
  foreach ($l in $langs) {
    $checked++
    if (-not (@(Get-Keys $data[$l].signals) -contains $line) -and -not (@(Get-Keys $data[$l].app) -contains $line)) { Fail "[$l] '$line' ($($shown[$line])) has no translation in data/i18n/$l.json"; break }
  }
}

# About: the same lines in English and the eight languages, none empty.
$about = [IO.File]::ReadAllText((Join-Path $Root 'data\about.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
$want = (Get-Keys $about.en | Sort-Object) -join ','
if ($want.Split(',').Count -lt 25) { Fail 'data/about.json: the English words are missing' }
foreach ($l in $langs) {
  if (((Get-Keys $about.$l | Sort-Object) -join ',') -cne $want) { Fail "data/about.json: [$l] does not have the same lines as English" }
  foreach ($p in $about.$l.PSObject.Properties) { $checked++; if (-not ([string]$p.Value).Trim()) { Fail "data/about.json: [$l] '$($p.Name)' is empty" } }
}
# The number of people in Africa is filled in from the counter's figures, never typed.
. (Join-Path $PSScriptRoot 'about-page.ps1')
$people = Get-AfricaPopulation $Root ([datetime]::UtcNow)
$later = Get-AfricaPopulation $Root ([datetime]::UtcNow.AddYears(6))
if ($people -lt 1.5e9 -or $people -gt 3e9 -or $later -le $people) { Fail "the number of people in Africa reads $people, and $later six years on" }
$read = Read-AboutWords $Root
foreach ($l in @('en') + $langs) {
  foreach ($k in 'desc', 'lead') {
    $checked++
    if (-not ([string]$about.$l.$k).Contains('{pop}')) { Fail "data/about.json: [$l] '$k' has a typed number of people; write {pop}" }
    if (([string]$read.$l.$k).Contains('{pop}') -or ([string]$read.$l.$k) -notmatch '\d[.,]\d|\b[2-9]\b') { Fail "data/about.json: [$l] '$k' has no number once filled in" }
  }
}

# The map game: the same words everywhere, {name} and the rest kept, and each country named
# as the rest of the site names it.
$text = [IO.File]::ReadAllText((Join-Path $Root 'guess\words.js'), [Text.Encoding]::UTF8)
$game = $text.Substring($text.IndexOf('window.ASJ_GUESS_WORDS = ') + 25).Trim().TrimEnd(';') | ConvertFrom-Json
$own = @(Get-Keys $game.en | Where-Object { $_ -ne 'names' })
foreach ($l in $langs) {
  foreach ($k in $own) {
    $checked++
    $slots = { param($t) (([regex]::Matches([string]$t, '\{[a-z]+\}') | ForEach-Object { $_.Value } | Sort-Object) -join '') }
    if (-not ([string]$game.$l.$k).Trim()) { Fail "guess/words.js: [$l] '$k' is empty" }
    elseif ((& $slots $game.en.$k) -cne (& $slots $game.$l.$k)) { Fail "guess/words.js: [$l] '$k' lost or gained a {name}" }
  }
  foreach ($p in $data[$l].countries.PSObject.Properties) {
    if ([string]$game.$l.names.($p.Name) -cne [string]$p.Value) { Fail "guess/words.js: [$l] calls $($p.Name) '$($game.$l.names.($p.Name))', data/i18n/$l.json '$($p.Value)'" }
  }
}
if (@(Get-Keys $game.en.names).Count -ne 55) { Fail "guess/words.js: $(@(Get-Keys $game.en.names).Count) countries, expected 55" }

# The Listen page: the same words everywhere, {n} kept.
$text = [IO.File]::ReadAllText((Join-Path $Root 'listen\words.js'), [Text.Encoding]::UTF8)
$listen = $text.Substring($text.IndexOf('window.ASJ_LISTEN_WORDS = ') + 26).Trim().TrimEnd(';') | ConvertFrom-Json
$menu = [IO.File]::ReadAllText((Join-Path $Root 'info-panel.js'), [Text.Encoding]::UTF8)
foreach ($l in $langs) {
  foreach ($k in (Get-Keys $listen.en)) {
    $checked++
    if (-not ([string]$listen.$l.$k).Trim()) { Fail "listen/words.js: [$l] '$k' is empty" }
    elseif ((Get-Slots $listen.en.$k) -cne (Get-Slots $listen.$l.$k)) { Fail "listen/words.js: [$l] '$k' lost or gained {n}" }
  }
  $said = [regex]::Match($menu, "(?m)^    ${l}: \{ languages: .*?'Listen to the news': '((?:[^'\\]|\\.)*)'").Groups[1].Value
  if ([regex]::Unescape($said) -cne [string]$listen.$l.menu) { Fail "info-panel.js: [$l] 'Listen to the news' is not the word in listen/words.js" }
}

# Save, Saved stories and the text size: one list of words per language, all as long as English's.
$tools = [IO.File]::ReadAllText((Join-Path $Root 'reader-tools.js'), [Text.Encoding]::UTF8)
$count = { param($list) [regex]::Matches($list, "'(?:[^'\\]|\\.)*'").Count }
$english = & $count ([regex]::Match($tools, '(?m)^  var EN = \[(.*)\];').Groups[1].Value)
if ($english -lt 10) { Fail 'reader-tools.js: the English words were not found' }
foreach ($l in $langs) {
  $n = & $count ([regex]::Match($tools, "(?m)^    ${l}: \[(.*)\]").Groups[1].Value)
  $checked += $n
  if ($n -ne $english) { Fail "reader-tools.js: [$l] has $n words, English has $english" }
}

# "Les dernieres nouvelles de Kenya" stood under the heading of nearly every French country
# until 28 Dec 2026. Where a line says {of}, every country needs its own form of it.
$guides = [IO.File]::ReadAllText((Join-Path $Root 'data\guides.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
foreach ($l in $langs) {
  $lines = [string]($data[$l] | ConvertTo-Json -Depth 8)
  if ($l -in 'fr', 'pt' -and $lines -notmatch '"countryDek":\s*"[^"]*\{of\}') { Fail "[$l] countryDek joins the country's name without its article: say {of}" }
  if ($lines -notmatch '\{of\}') { continue }
  $have = @($guides.$l.places | ForEach-Object { if ($_.of) { $_.cc -split ' ' } })
  $without = @((Get-Keys $data[$l].countries) | Where-Object { $have -notcontains $_ -and $have -notcontains '*' })
  $checked += $have.Count
  if ($without.Count -or @(Get-Keys $data[$l].countries).Count -lt 55) { Fail "[$l] data/guides.json has no 'of' for: $($without -join ', ')" }
}

if (-not $FilesOnly) {
  $workflow = [IO.File]::ReadAllText((Join-Path $Root '.github\workflows\translate-edition.yml'))
  if ($workflow -notmatch 'scripts/publish-languages\.sh') { Fail 'translate-edition.yml does not call publish-languages.sh' }
  $sends = [IO.File]::ReadAllText((Join-Path $Root 'scripts\publish-languages.sh'))
  if ($sends -notmatch 'data/lang-\$l-words\.js') { Fail 'publish-languages.sh does not publish data/lang-<lang>-words.js' }
  foreach ($l in $langs) {
    $file = Join-Path $Root "data\lang-$l-words.js"
    if (-not (Test-Path $file)) { Fail "data/lang-$l-words.js is missing: run scripts/build-lang-data.ps1 -Lang $l"; continue }
    $text = [IO.File]::ReadAllText($file, [Text.Encoding]::UTF8)
    $at = $text.IndexOf('window.ASJ_LANG_WORDS = ')
    if ($at -lt 0) { Fail "data/lang-$l-words.js does not set ASJ_LANG_WORDS"; continue }
    $built = $text.Substring($at + 24).Trim().TrimEnd(';') | ConvertFrom-Json
    $stale = @($data[$l].signals.PSObject.Properties | Where-Object { [string]$built.signals.($_.Name) -cne [string]$_.Value })
    if ($built.code -ne $l -or $stale.Count) { Fail "data/lang-$l-words.js is older than data/i18n/$l.json ($($stale.Count) words differ): run scripts/build-lang-data.ps1 -Lang $l" }
  }
}
if ($failed) { Write-Host "[lang-words] $failed failure(s)" -ForegroundColor Red; exit 1 }
Write-Host "[lang-words] OK - $checked labels in $($langs.Count) languages"
