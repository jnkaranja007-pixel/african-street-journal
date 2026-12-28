#Requires -Version 5.1
<#
.SYNOPSIS
  Translate the edition's stories into another language (French, Portuguese, Swahili,
  Arabic...) with Google AI Studio's free tier.
.DESCRIPTION
  The English stories are short and already checked by the desk, so this translates
  them; it writes nothing new. Each language is described by data/i18n/<lang>.json: its
  translation brief ("desk"), and optionally "scope" (only these countries' stories) and
  "script" (a character class most of the text must be written in, e.g. Arabic letters).
  A story is translated once: data/briefs-<lang>.json keeps each translation with a
  fingerprint of the English it came from, and only new or changed stories are sent.

  The models are free ones, in a row (24 Dec 2026). Google gives each Gemini model its own
  free allowance (gemini-3.5-flash-lite: 15 requests a minute, 500 a day). That day the
  English desk had run out of paid credit and spent the 500 itself, and French got 49
  stories of 258, Swahili 6. Now the next model takes over when one is spent or busy; after
  Google's, for French, Portuguese and Arabic, a free one on OpenRouter (GLM, from China).
  Every country's first story goes before any country's second, so a short day is short
  everywhere and no country is left out. Stories go six to a request. A translation is kept only if it passes these checks:
    - every number in the English (figures, dates, years, percentages) is in the
      translation, allowing for other separators (1,234.5 becomes 1 234,5) and Eastern
      Arabic digits;
    - it has the same number of paragraphs and no field is empty;
    - it is not still English (a few common English words give it away), and, where the
      language has its own script, most letters are in that script;
    - no word has letters from another alphabet in it (scripts/lang-script.ps1).
  A story that fails is asked for once more, of another model when there is one; if that
  fails too it is left for the next run, never published half-translated.

  Off the critical path on purpose: the free tier sheds load first ("high demand", HTTP
  503, seen on 19 Nov 2026), so this retries with backoff, stops at -Minutes, keeps what
  it finished, and always exits 0. The English edition never waits for it.
.PARAMETER Max
  Translate at most this many stories this run (newest and highest ranked first).
.PARAMETER Lang
  The language code; data/i18n/<Lang>.json must exist. Default fr.
.PARAMETER OutFile
  Where translations are kept. Default data/briefs-<Lang>.json.
#>
param(
  [string]$Lang = 'fr',
  [int]$Max = 400,
  [int]$Batch = 6,
  [int]$Minutes = 40,
  [string]$Model = '',
  [string]$StateFile = '',
  [string]$OutFile = '',
  [string]$Only = '',
  [int]$PauseMs = 4500,
  [switch]$DryRun
)

$ErrorActionPreference = 'Continue'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'lang-script.ps1')   # Get-StrayWord, Get-StoryStrayWord, Get-SwappedCountry, Get-SpellingFault
$inv = [Globalization.CultureInfo]::InvariantCulture
if (-not $StateFile) { $StateFile = Join-Path $root 'data\briefs-state.json' }
if (-not $OutFile) { $OutFile = Join-Path $root "data\briefs-$Lang.json" }
# -Model or ASJ_TRANSLATE_MODEL (comma-separated) goes first; the rest stay behind it.
$firstChoice = if ($Model) { $Model } elseif ($env:ASJ_TRANSLATE_MODEL) { $env:ASJ_TRANSLATE_MODEL } else { '' }
$FREE_GOOGLE = 'gemini-3.5-flash-lite', 'gemini-3.1-flash-lite', 'gemini-3.8-flash', 'gemini-3.6-flash'
$FREE_OPENROUTER = 'z-ai/glm-5.3:free'
$GOOGLE_URL = 'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions'
$OPENROUTER_URL = 'https://openrouter.ai/api/v1/chat/completions'
$tag = "[$Lang]"

# The language's brief lives with its words in data/i18n (UTF-8; this script stays ASCII).
$i18nPath = Join-Path $root "data\i18n\$Lang.json"
if (-not (Test-Path $i18nPath)) { Write-Host "$tag no $i18nPath; nothing to do."; exit 0 }
$i18n = [IO.File]::ReadAllText($i18nPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
if (-not $i18n.desk) { Write-Host "$tag $i18nPath has no translation brief (desk); nothing to do."; exit 0 }
$LANGNAME = [string]$i18n.englishName
$SCRIPT_CLASS = [string]$i18n.script
$SYSTEM = ([string]$i18n.desk) + "`n- Finish every word in the script it began in. Never use a letter from any other alphabet, and never join an English word to one in ${LANGNAME}: translate it.`n" + $($line = Get-CountryNameLine $i18n.countries; if ($line) { "- $line`n" }) + "`n" + 'Answer with JSON only: {"stories":[{"id":"...","headline":"...","dek":"...","why":"...","paragraphs":["...", "..."]}]}'
# A language for one country's readers translates only that country's stories.
if (-not $Only -and $i18n.scope) { $Only = (@($i18n.scope) -join ',') }

function Get-Fingerprint($b) {
  $text = ([string]$b.headline) + "`n" + ([string]$b.dek) + "`n" + ([string]$b.why) + "`n" + ((@($b.paragraphs) | ForEach-Object { [string]$_ }) -join "`n")
  $sha = [Security.Cryptography.SHA1]::Create()
  return (($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($text)) | ForEach-Object { $_.ToString('x2') }) -join '').Substring(0, 16)
}

# Digit runs with their separators removed: "1,234.5" and "1 234,5" are both 12345.
# Eastern Arabic digits count as their Western twins. A space joins digits only where it can
# be a thousands mark: "Q4 2027" was one number, 42027, and no translation could keep it
# (28 Dec 2026, refused in four languages).
function Get-Numbers([string]$s) {
  $set = New-Object System.Collections.Generic.HashSet[string]
  foreach ($m in [regex]::Matches($s, '(?<!\d)\d{1,3}(?:[\u00a0\u202f ]\d{3}(?!\d))+(?:[.,\u066b]\d+)?|\d+(?:[.,\u066b\u066c]\d+)*')) {
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $m.Value.ToCharArray()) {
      $n = [int]$ch
      if ($n -ge 0x30 -and $n -le 0x39) { [void]$sb.Append($ch) }
      elseif ($n -ge 0x660 -and $n -le 0x669) { [void]$sb.Append([char]($n - 0x630)) }
      elseif ($n -ge 0x6F0 -and $n -le 0x6F9) { [void]$sb.Append([char]($n - 0x6C0)) }
    }
    if ($sb.Length -ge 1) { [void]$set.Add($sb.ToString()) }
  }
  return ,$set
}

function Test-NumberCrossed([string]$n, $other) {
  if ($other.Contains($n) -or $other.Contains($n + '000') -or $other.Contains($n + '000000')) { return $true }
  if ($n.Length -gt 3 -and $n.EndsWith('000') -and $other.Contains($n.Substring(0, $n.Length - 3))) { return $true }
  if ($n.Length -gt 6 -and $n.EndsWith('000000') -and $other.Contains($n.Substring(0, $n.Length - 6))) { return $true }
  if ($n -eq '00') { return $true }
  if ($n.Length -le 2 -and [int]$n -le 12) { return $true }
  return $false
}

# A tag-like token in the text (4 Dec 2026): the Hausa desk wrote "<a>" in place of a
# figure in three headlines ("KNUST ta sauya wa dalibai kusan <a> wuri" for "nearly 90
# students"), and the pages printed it. The figure still crossed in the body, so the
# whole-story number check passed.
function Test-HasMarkup($t) {
  foreach ($s in @(@($t.headline, $t.dek, $t.why) + @($t.paragraphs))) {
    if ([string]$s -match '<\s*/?\s*[A-Za-z][^<>]{0,30}>') { return $true }
    # Or a letter lost on the way (27 Dec 2026): a French headline held eight invisible
    # control characters where its accents and apostrophes should be.
    if ([string]$s -match '[\x00-\x08\x0B\x0C\x0E-\x1F\x7F-\x9F\uFFFD]') { return $true }
  }
  return $false
}

# The part of a story that came back as it was sent, in English ('why', 'dek', 'paragraph 2').
# "Still reads as English" looks at the whole story, so one sentence got through: on 28 Dec
# 2026 a French page and two Swahili ones had their "Why it matters" in English. A short line
# can be the same in both ("Hardrock FC 2-1 Dynamos"), so it must be a sentence with English
# joining words in it.
function Get-LeftInEnglish($fr, $en) {
  $joins = [regex]'(?i)\b(?:the|of|and|with|from|for|which|after|has|have|was|were|that|will|by|this|to|in)\b'
  $same = { param($a, $b) $a = ([string]$a).Trim(); $a -and $a -ceq ([string]$b).Trim() -and ($a -split '\s+').Count -ge 6 -and $joins.Matches($a).Count -ge 2 }
  foreach ($f in 'headline', 'dek', 'why') { if (& $same $fr.$f $en.$f) { return $f } }
  $a = @($fr.paragraphs | Where-Object { [string]$_ }); $b = @($en.paragraphs | Where-Object { [string]$_ })
  for ($i = 0; $i -lt [Math]::Min($a.Count, $b.Count); $i++) { if (& $same $a[$i] $b[$i]) { return "paragraph $($i + 1)" } }
  return ''
}

# What to tell the second model about the first one's answer. Until 28 Dec 2026 it was sent
# the same words again and often made the same slip: a headline without its figure cost
# Somalis their biggest story of the day ("$215 million at risk").
function Get-RetryNote([string]$Why) {
  $say = switch -regex ($Why) {
    '^headline lost: (.+)$'               { "its headline left out the figure $($Matches[1]). Keep that figure, in digits, in the headline."; break }
    '^numbers missing: (.+)$'             { "it left out the figure $($Matches[1]). Keep every figure of the English, in digits."; break }
    '^numbers not in the English: (.+)$'  { "it wrote the figure $($Matches[1]), which the English does not have. Write no figure of your own."; break }
    '^paragraphs (\d+) '                  { "it did not have $($Matches[1]) paragraphs. Keep the same number, in the same order."; break }
    '^left in English|^still reads'       { "part of it was still in English ($Why). Translate every part."; break }
    '^wrong country'                      { "it named a country the English does not name ($Why)."; break }
    default                               { "$Why." }
  }
  return "An earlier translation of this story was refused: $say"
}

# -HeadlineMayDrop: the second answer may leave a figure out of the headline, as long as the
# story below still has it and no bare "$" or "%" is left where it stood.
function Test-Translation($en, $fr, [string]$Own = "", [switch]$HeadlineMayDrop) {
  foreach ($f in 'headline', 'dek', 'why') {
    if ([string]$en.$f -and -not ([string]$fr.$f).Trim()) { return "empty $f" }
  }
  if (Test-HasMarkup $fr) { return 'markup or lost letters in the text' }
  $stray = Get-StoryStrayWord $fr $Lang $en
  if ($stray) { return "stray letters: $stray" }
  $swapped = Get-SwappedCountry $fr $en $i18n.countries $Own
  if ($swapped) { return "wrong country: $swapped" }
  $spelling = Get-SpellingFault $fr $Lang
  if ($spelling) { return $spelling }
  # The headline's own figures must survive in the headline, not only somewhere below.
  $hlNums = Get-Numbers ([string]$fr.headline)
  $hlCores = @($hlNums | ForEach-Object { $_.TrimEnd('0') } | Where-Object { $_.Length -ge 3 })
  $enHl = Get-Numbers ([string]$en.headline)
  $hlLost = @($enHl | Where-Object {
    -not (Test-NumberCrossed $_ $hlNums) -and -not ($_.TrimEnd('0').Length -ge 3 -and $hlCores -contains $_.TrimEnd('0')) -and
    -not ([regex]::IsMatch([string]$en.headline, '(?<![\d.,])' + [regex]::Escape($_) + '(?:st|nd|rd|th|s)\b'))
  })
  if ($hlLost.Count -and -not ($HeadlineMayDrop -and [string]$fr.headline -notmatch '[$\u20ac\u00a3](?!\s?\p{Nd})|(?<!\p{Nd}\s?)[%\u066a]')) { return "headline lost: $($hlLost -join ', ')" }
  $enParas = @($en.paragraphs | Where-Object { [string]$_ })
  $frParas = @($fr.paragraphs | Where-Object { [string]$_ })
  if ($enParas.Count -ne $frParas.Count) { return "paragraphs $($enParas.Count) -> $($frParas.Count)" }
  $enText = ([string]$en.headline) + ' ' + ([string]$en.dek) + ' ' + ([string]$en.why) + ' ' + ($enParas -join ' ')
  $frText = ([string]$fr.headline) + ' ' + ([string]$fr.dek) + ' ' + ([string]$fr.why) + ' ' + ($frParas -join ' ')
  $enNums = Get-Numbers $enText
  $frNums = Get-Numbers $frText
  # Every number must cross over, and no new one may appear. Allowed, all seen in the
  # first runs (20 Nov 2026), when the number check rejected 91 of 724 stories:
  #  - three more zeros: "Sh5 trillion" can only be "5 000 milliards" in French;
  #  - three or six fewer: "50,000" is "50 alf" (50 thousand) in Arabic, and
  #    "250,000,000" can be "milioni 250" in Swahili;
  #  - "11:00" is "11 h" in French, so a lone 00 may go;
  #  - counts up to 12 may be written as words, either way ("three" / "3").
  #  - (30 Nov 2026, from 398 rejections in 12 runs) ordinals and decades may become
  #    words: Arabic writes "32nd" and "the 1980s" in letters. Only these English forms
  #    may go missing: "32nd", "13th", "1980s", "the 80s", "50-50";
  #  - a figure may move its decimal point by a magnitude: "N5.85 trillion" is
  #    "5 850 milliards", so the same three or more leading digits count as the same figure.
  $soft = New-Object System.Collections.Generic.HashSet[string]
  foreach ($m in [regex]::Matches($enText, '(?<![\d.,])(\d+)(?:st|nd|rd|th|s)\b|\b(\d+)-\2\b')) {
    foreach ($g in 1..2) { if ($m.Groups[$g].Success) { [void]$soft.Add($m.Groups[$g].Value) } }
  }
  $frCores = @($frNums | ForEach-Object { $_.TrimEnd('0') } | Where-Object { $_.Length -ge 3 })
  $missing = @($enNums | Where-Object {
    -not (Test-NumberCrossed $_ $frNums) -and -not $soft.Contains($_) -and
    -not ($_.TrimEnd('0').Length -ge 3 -and $frCores -contains $_.TrimEnd('0'))
  })
  if ($missing.Count) { return "numbers missing: $($missing -join ', ')" }
  $enCores = @($enNums | ForEach-Object { $_.TrimEnd('0') } | Where-Object { $_.Length -ge 3 })
  $added = @($frNums | Where-Object { -not (Test-NumberCrossed $_ $enNums) -and -not ($_.TrimEnd('0').Length -ge 3 -and $enCores -contains $_.TrimEnd('0')) })
  if ($added.Count) { return "numbers not in the English: $($added -join ', ')" }
  $english = [regex]::Matches(" $frText ", '(?i)\s(the|and|with|which|said|after|from|would|will)\s').Count
  if ($english -ge 3) { return 'still reads as English' }
  if ($SCRIPT_CLASS) {
    # Names and abbreviations stay in Latin letters; the rest must be in the script.
    $own = [regex]::Matches($frText, $SCRIPT_CLASS).Count
    $latin = [regex]::Matches($frText, '[A-Za-z]').Count
    if ($own -lt 2 * $latin) { return "not mostly in its own script ($own vs $latin Latin)" }
  }
  $left = Get-LeftInEnglish $fr $en   # last: everything else is right when only this is said
  if ($left) { return "left in English: $left" }
  return $null
}

# One row of models. "spent" is for the day, or for good when a model refuses the request;
# "rest" is until when a busy one is left alone.
function New-Routes([string]$First, [string]$GoogleKey, [string]$OpenRouterKey, [string]$Language) {
  $out = New-Object System.Collections.Generic.List[object]
  $names = New-Object System.Collections.Generic.List[string]
  if ($GoogleKey) { foreach ($m in @($First -split ',') + $FREE_GOOGLE) { $m = $m.Trim() -replace '^google/', ''; if ($m -and -not $names.Contains($m)) { $names.Add($m); $out.Add([pscustomobject]@{ model = $m; url = $GOOGLE_URL; key = $GoogleKey; spent = $false; rest = [datetime]::MinValue; slips = 0 }) } } }
  # GLM is good at the big languages; Hausa, Somali, Zulu, Amharic and Swahili stay with Google.
  # Only names ending in :free, so this never costs anything.
  if ($OpenRouterKey -and $Language -in 'fr', 'pt', 'ar') { foreach ($m in $FREE_OPENROUTER) { if ($m -like '*:free') { $out.Add([pscustomobject]@{ model = $m; url = $OPENROUTER_URL; key = $OpenRouterKey; spent = $false; rest = [datetime]::MinValue; slips = 0 }) } } }
  return , $out
}
# Google's day begins at midnight in California. The models spent today are written down, so
# the other languages of the same run do not ask them again.
function Get-SpentPath { return Join-Path ([IO.Path]::GetTempPath()) ('asj-translate-spent-' + (Get-Date).ToUniversalTime().AddHours(-8).ToString('yyyyMMdd') + '.txt') }

$script:answeredBy = ''
# The stories a model sent back, or nothing once every model is spent or the wait is too long.
function Invoke-Translate($items, $Routes, [string]$Avoid, [hashtable]$Notes) {
  $payload = @($items | ForEach-Object {
      $p = [ordered]@{ id = $_.id; headline = $_.b.headline; dek = $_.b.dek; why = $_.b.why; paragraphs = @($_.b.paragraphs) }
      if ($Notes -and $Notes.ContainsKey($_.id)) { $p['note'] = $Notes[$_.id] }   # for the translator, not to be translated
      $p
    })
  $told = if (@($payload | Where-Object { $_.Contains('note') }).Count) { ' Where a story has a "note", do what it says; it is for you, not for the reader.' } else { '' }
  $user = "Translate these " + $payload.Count + " briefs into $LANGNAME.$told`n" + (ConvertTo-Json -InputObject @{ stories = $payload } -Depth 6 -Compress)
  # A JSON schema, as the desk sends Gemini (json_object alone is refused with HTTP 400).
  $item = [ordered]@{
    type = 'object'; additionalProperties = $false
    properties = [ordered]@{ id = @{ type = 'string' }; headline = @{ type = 'string' }; dek = @{ type = 'string' }; why = @{ type = 'string' }; paragraphs = @{ type = 'array'; items = @{ type = 'string' } } }
    required = @('id', 'headline', 'dek', 'why', 'paragraphs')
  }
  for ($try = 1; $try -le 12; $try++) {
    $alive = @($Routes | Where-Object { -not $_.spent })
    if (-not $alive.Count -or ($clock -and $clock.Elapsed.TotalMinutes -ge $Minutes)) { return $null }
    $ready = @($alive | Where-Object { $_.rest -le (Get-Date) })
    $route = @(@($ready | Where-Object { $_.model -ne $Avoid }) + $ready) | Select-Object -First 1
    if (-not $route) {
      # Everybody is busy: wait for the first to come back.
      $route = $alive | Sort-Object rest | Select-Object -First 1
      Wait-Until $route.rest
    }
    $body = [ordered]@{
      model = $route.model; temperature = 0.2
      response_format = [ordered]@{ type = 'json_schema'; json_schema = [ordered]@{ name = "asj_$($Lang)_desk"; strict = $true
        schema = [ordered]@{ type = 'object'; additionalProperties = $false; properties = @{ stories = @{ type = 'array'; items = $item } }; required = @('stories') } } }
      messages = @(@{ role = 'system'; content = $SYSTEM }, @{ role = 'user'; content = $user })
    } | ConvertTo-Json -Depth 12 -Compress
    $headers = @{ Authorization = "Bearer $($route.key)" }
    if ($route.url -eq $GOOGLE_URL) { $headers['x-goog-api-key'] = $route.key }
    try {
      # Invoke-WebRequest and an explicit UTF-8 decode: Windows PowerShell's
      # Invoke-RestMethod guesses the charset and mangles accents.
      $resp = Invoke-WebRequest -Uri $route.url -Method Post -Headers $headers -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body)) -TimeoutSec 120 -UseBasicParsing
      $raw = if ($resp.RawContentStream) { [Text.Encoding]::UTF8.GetString($resp.RawContentStream.ToArray()) } else { [string]$resp.Content }
      $text = [string]($raw | ConvertFrom-Json).choices[0].message.content
      $got = @((($text -replace '^\s*```(?:json)?\s*', '' -replace '\s*```\s*$', '') | ConvertFrom-Json).stories)
      if (-not $got.Count) { throw 'no stories in the answer' }
      $route.slips = 0
      $script:answeredBy = $route.model
      return $got
    } catch {
      $code = 0; try { $code = [int]$_.Exception.Response.StatusCode } catch {}
      $say = ([string]$_.ErrorDetails.Message + ' ' + $_.Exception.Message) -replace '\s+', ' '
      if ($code -eq 429 -and $say -match '(?i)per day|per-day|daily') {
        $route.spent = $true
        try { [IO.File]::AppendAllText((Get-SpentPath), $route.model + "`n") } catch {}
        Write-Host "$tag $($route.model): today's free allowance is used up; next model"
      } elseif ($code -in 400, 401, 402, 403, 404) {
        $route.spent = $true
        Write-Host "$tag $($route.model): refused, HTTP $code $($say.Substring(0, [Math]::Min(200, $say.Length))); next model"
      } else {
        # Busy (503), too fast (429 a minute), or an answer that was not JSON: leave this model
        # alone for a while. The free tier says itself how long.
        $route.slips++
        $m = [regex]::Match($say, '(?i)retry in ([\d.]+)\s*s')
        $sec = if ($m.Success) { [Math]::Min(70, 1 + [double]::Parse($m.Groups[1].Value, $inv)) } else { [Math]::Min(240, 10 * [Math]::Pow(2, $route.slips)) }
        $route.rest = (Get-Date).AddSeconds($sec)
        Write-Host ("$tag {0}: HTTP {1}, slip {2}; left alone for {3:N0}s" -f $route.model, $code, $route.slips, $sec)
      }
    }
  }
  return $null
}
function Wait-Until([datetime]$When) { $s = ($When - (Get-Date)).TotalSeconds; if ($s -gt 0) { Start-Sleep -Seconds ([Math]::Ceiling($s)) } }

try {
  # Left for the workflow when the model turns this language away (HTTP 503 twice), so it
  # can come back to it once the other languages are done (9 Dec 2026: Swahili and Arabic
  # got nothing at 18:00 UTC while Somali and Zulu, a few minutes later, got through).
  $overloadMark = Join-Path ([IO.Path]::GetTempPath()) "asj-translate-overload-$Lang"
  Remove-Item -LiteralPath $overloadMark -ErrorAction SilentlyContinue
  $key = ([string]$env:GEMINI_API_KEY).Trim()
  $routes = New-Routes -First $firstChoice -GoogleKey $key -OpenRouterKey (([string]$env:OPENROUTER_API_KEY).Trim()) -Language $Lang
  if (-not $routes.Count -and -not $DryRun) { Write-Host "$tag GEMINI_API_KEY not set; no translations."; exit 0 }
  if (Test-Path (Get-SpentPath)) { $gone = @([IO.File]::ReadAllLines((Get-SpentPath))); foreach ($r in $routes) { if ($gone -contains $r.model) { $r.spent = $true } } }

  $state = [IO.File]::ReadAllText($StateFile, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $store = [ordered]@{}
  if (Test-Path $OutFile) {
    try { $old = [IO.File]::ReadAllText($OutFile, [Text.Encoding]::UTF8) | ConvertFrom-Json; foreach ($p in $old.stories.PSObject.Properties) { $store[$p.Name] = $p.Value } } catch { Write-Host "$tag could not read $OutFile; starting fresh" }
  }

  # What is live now, best first; anything no longer in the edition is dropped from the store.
  $live = @{}; $todo = New-Object System.Collections.Generic.List[object]
  $onlyCodes = @($Only -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
  foreach ($prop in $state.byCountry.PSObject.Properties) {
    if ($onlyCodes.Count -and $onlyCodes -notcontains $prop.Name) { continue }
    foreach ($b in @($prop.Value)) {
      $id = [string]$b.articleId
      if (-not $id -or -not $b.headline -or -not @($b.paragraphs).Count) { continue }
      $fp = Get-Fingerprint $b
      $live[$id] = $true
      if ($store.Contains($id) -and [string]$store[$id].fp -eq $fp) {
        if (-not (Test-HasMarkup $store[$id]) -and -not (Get-StoryStrayWord $store[$id] $Lang $b) -and -not (Get-SwappedCountry $store[$id] $b $i18n.countries $prop.Name) -and -not (Get-SpellingFault $store[$id] $Lang) -and -not (Get-LeftInEnglish $store[$id] $b)) { continue }
        $store.Remove($id)   # a stored translation with markup, stray letters, the wrong country, no accents or a line left in English is done again
      }
      $score = 0.0; [void][double]::TryParse([string]$b.selectionScore, [Globalization.NumberStyles]::Float, $inv, [ref]$score)
      $todo.Add([pscustomobject]@{ id = $id; code = $prop.Name; fp = $fp; b = $b; score = $score; rank = $(if ([int]$b.countryRank -gt 0) { [int]$b.countryRank } else { 9 }); pub = $(if ($b.published -is [datetime]) { $b.published.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') } else { [string]$b.published }) })
    }
  }
  foreach ($k in @($store.Keys)) { if (-not $live.ContainsKey($k)) { $store.Remove($k) } }
  # Every country's first story, then every country's second.
  $todo = @($todo | Sort-Object -Property rank, @{ Expression = { $_.score }; Descending = $true } | Select-Object -First $Max)
  Write-Host "$tag $($todo.Count) to translate, $($store.Count) already done, models $(@($routes | Where-Object { -not $_.spent } | ForEach-Object { $_.model }) -join ', ')"
  if ($DryRun) { exit 0 }

  $clock = [Diagnostics.Stopwatch]::StartNew()
  $ok = 0; $rejected = 0; $calls = 0; $failsInRow = 0
  # A story that fails a check goes to the end of the queue once, for another model.
  $queue = New-Object System.Collections.Generic.List[object]
  foreach ($t in $todo) { $queue.Add($t) }
  $again = @{}; $notes = @{}
  for ($i = 0; $i -lt $queue.Count; $i += $Batch) {
    if ($clock.Elapsed.TotalMinutes -ge $Minutes) { Write-Host "$tag time budget reached; the rest waits for the next run"; break }
    $chunk = @($queue.GetRange($i, [Math]::Min($Batch, $queue.Count - $i)))
    $calls++
    $avoid = [string]($chunk | Where-Object { $again.ContainsKey($_.id) } | ForEach-Object { $again[$_.id] } | Select-Object -First 1)
    $got = Invoke-Translate $chunk $routes $avoid $notes
    if (-not $got) {
      if (-not @($routes | Where-Object { -not $_.spent }).Count) { Write-Host "$tag every free model is used up for today; the rest waits for the next run"; break }
      # Each failed request has already been round all the models. Two in a row means they are
      # all overloaded, so leave the time to the other languages.
      $failsInRow++
      if ($failsInRow -ge 2) { Write-Host "$tag two requests in a row failed; stopping this language for this run"; [IO.File]::WriteAllText($overloadMark, 'overloaded'); break }
      continue
    }
    $failsInRow = 0
    foreach ($c in $chunk) {
      $fr = @($got | Where-Object { [string]$_.id -eq $c.id }) | Select-Object -First 1
      $why = if ($fr) { Test-Translation $c.b $fr $c.code } else { 'missing from the answer' }
      if ($why -and -not $again.ContainsKey($c.id)) {
        $again[$c.id] = $script:answeredBy; $queue.Add($c)
        if ($fr) { $notes[$c.id] = Get-RetryNote $why }
        Write-Host "$tag $($c.code)/$($c.id): $why; asking once more"; continue
      }
      # A headline without its figure twice, and the figure in the story below: still true, and
      # better than a story the reader cannot read.
      if ($why -like 'headline lost:*') {
        $rest = Test-Translation $c.b $fr $c.code -HeadlineMayDrop
        if (-not $rest) { Write-Host "$tag $($c.code)/$($c.id): $why; the story below has it" }
        $why = $rest
      }
      # Twice the same line in English, and the rest right: the story goes without that line.
      if ($why -eq 'left in English: why') { $fr.why = ''; Write-Host "$tag $($c.code)/$($c.id): $why; the line is left out"; $why = $null }
      if ($why) { $rejected++; Write-Host "$tag $($c.code)/$($c.id): rejected ($why)"; continue }
      $store[$c.id] = [ordered]@{ fp = $c.fp; code = $c.code; headline = ([string]$fr.headline).Trim(); dek = ([string]$fr.dek).Trim(); why = ([string]$fr.why).Trim()
                                   paragraphs = @($fr.paragraphs | Where-Object { [string]$_ } | ForEach-Object { ([string]$_).Trim() }); model = $script:answeredBy
                                   translated = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ', $inv) }
      $ok++
    }
    Start-Sleep -Milliseconds $PauseMs   # free tier: about 15 requests a minute
  }
  $out = [ordered]@{ generated = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ', $inv); model = (@($store.Values | ForEach-Object { [string]$_.model } | Sort-Object -Unique) -join ', '); stories = $store }
  [IO.File]::WriteAllText($OutFile, ($out | ConvertTo-Json -Depth 8 -Compress), (New-Object Text.UTF8Encoding($false)))
  Write-Host ("$tag translated {0}, rejected {1}, {2} requests, {3:N1} min; {4} stories in $LANGNAME" -f $ok, $rejected, $calls, $clock.Elapsed.TotalMinutes, $store.Count)
} catch {
  Write-Host "$tag failed - $($_.Exception.Message)"
}
exit 0
