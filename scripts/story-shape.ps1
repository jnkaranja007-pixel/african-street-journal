#Requires -Version 5.1
<#
.SYNOPSIS
  The single definition of a well-formed story package. Dot-sourced by both
  add-briefs.ps1 (which drops defective stories) and validate-briefs.ps1 (which
  refuses to publish them).
.DESCRIPTION
  These checks lived in both scripts and drifted, which made the drop-guard useless:
  on 27 August a South Sudan story was kept by the merge at 218 words and rejected by
  the gate at 221, so the edition failed with 243 sound stories in hand.

  The cause was a one-character difference in a regex. The merge treated U+2019, the
  curly apostrophe, as a word-joining character and the gate did not, so "Kenya's"
  counted as one word in one place and two in the other. The counts were never going
  to agree, and a guard that measures differently from the gate it protects only looks
  like protection.

  Anything that decides whether a story is publishable belongs in this file. Two
  implementations of the same rule will always drift; the only question is when.
#>

# Word-joining characters: straight apostrophe, curly apostrophe, hyphen. Both counters
# must treat these identically or the totals diverge on ordinary English possessives.
$script:STORY_WORD_PATTERN = "[\p{L}\p{N}]+(?:['" + [char]0x2019 + "-][\p{L}\p{N}]+)*"

function Get-StoryBodyText($Story) {
  # Count the paragraphs, not the body field. They should be identical, but the
  # paragraphs array is what the reader sees and what the contract is written against.
  $paragraphs = @($Story.paragraphs | ForEach-Object { [string]$_ } | Where-Object { $_.Trim() })
  if ($paragraphs.Count) { return ($paragraphs -join ' ').Trim() }
  return ([string]$Story.body).Trim()
}

function Get-StoryWordCount([string]$Text) {
  if (-not $Text) { return 0 }
  return ([regex]::Matches($Text, $script:STORY_WORD_PATTERN)).Count
}

# Prose the model returned without its capitals. On 30 Oct 2026 Cabo Verde published
# "cape verdeans can bake bolo de milho using a recipe published on october 30, 2026."
# and every sentence after it in lower case; the headline repair only looks at the
# first letter of the headline and dek. A draft is in lower case when three in ten of
# its sentences start in lower case, or a month is written in lower case before a day.
function Test-LowerCaseProse($Story) {
  $text = (@($Story.paragraphs) | ForEach-Object { [string]$_ }) -join ' '
  if (-not $text.Trim()) { return $false }
  $starts = [regex]::Matches($text, '(?:^|[.!?]["'']?\s+)(\p{L})')
  $lower = 0
  foreach ($m in $starts) { if ([char]::IsLower($m.Groups[1].Value[0])) { $lower++ } }
  if ($starts.Count -and ($lower / [double]$starts.Count) -ge 0.3) { return $true }
  # Case-sensitive on purpose: "October 30" is fine, "october 30" is the tell. May is
  # left out - "may 20" can be a verb and a number.
  return [regex]::IsMatch($text, '\b(january|february|march|april|june|july|august|september|october|november|december) \d')
}

function Get-StoryShapeIssue($Story, [int]$MinWords, [int]$MaxWords, $SeenArticleIds) {
  # Returns a description of the first problem, or $null when the story is publishable.
  # Only full story packages are checked; anything without paragraphs is a different
  # shape and is covered by the caller's own emptiness checks.
  if (-not $Story.paragraphs) { return $null }

  $id = [string]$Story.articleId
  if (-not $id) { return 'missing articleId' }
  if ($SeenArticleIds -and -not $SeenArticleIds.Add($id)) { return "duplicate articleId $id" }

  $paragraphs = @($Story.paragraphs | ForEach-Object { [string]$_ } | Where-Object { $_.Trim() })
  if ($paragraphs.Count -lt 3 -or $paragraphs.Count -gt 6) { return "$($paragraphs.Count) paragraphs, need 3-6" }

  $wc = Get-StoryWordCount (Get-StoryBodyText $Story)
  if ($wc -lt $MinWords -or $wc -gt $MaxWords) { return "$wc words, need $MinWords-$MaxWords" }

  if (Test-LowerCaseProse $Story) { return 'prose in lower case' }
  if (-not $Story.dek) { return 'missing dek' }
  if (([string]$Story.dek).Length -gt 200) { return 'dek over 200 chars' }
  if (-not $Story.why) { return 'missing why' }
  if (-not $Story.published) { return 'missing published time' }
  if (([string]$Story.headline).Length -gt 100) { return 'headline over 100 chars' }
  $srcs = @($Story.sources | Where-Object { $_ -and $_.url })
  if (-not $srcs.Count) { return 'no reporting source' }
  return $null
}

function Get-IsoDay($value) {
  # Every script in the desk compares "which day is this" against a stamp read out of
  # JSON, and ConvertFrom-Json does not agree with itself across shells: PowerShell 7
  # turns an ISO-8601 string into a [datetime], PowerShell 5.1 leaves it a string.
  # [string] on the PS7 form is culture-dependent - the Windows runner rendered
  # '08/28/2026', which is not a valid schema.org Date and reads as ambiguous DD/MM to
  # most of the continent. Normalise on the TYPE, never on the string form, and keep
  # one copy so the gate, the merge and the page builder cannot disagree about a day.
  if ($null -eq $value) { return '' }
  if ($value -is [datetime])       { return $value.ToString('yyyy-MM-dd') }
  if ($value -is [DateTimeOffset]) { return $value.ToString('yyyy-MM-dd') }
  if ([string]$value -match '^(\d{4}-\d{2}-\d{2})') { return $Matches[1] }
  return ''
}

# Fields the desk keeps for its own record but the site never reads. They are written
# to data/briefs-state.json, which stays on the server, and stripped from the payload
# the reader downloads. Confirmed against app.js: zero references to any of them.
$script:STORY_DESK_ONLY_FIELDS = @(
  'scoreBreakdown',   # why the ranker chose this story - useful in an audit, not to a reader
  'rankReasons',
  'sourceTitle',      # the original outlet headline; the site shows our own
  'countryMatch',
  'lensVersion',
  'corroboration'
)

function ConvertTo-ShippableStory($Story) {
  # The reader's copy of a story. Two things come out of it.
  #
  # 'body' is exactly paragraphs joined by a blank line - verified identical on all 249
  # stories in the 28 August edition - so shipping both sends the same prose twice and
  # made up 31 percent of the file. app.js rebuilds it on load.
  #
  # The desk-only fields above are ranking telemetry. A reader on a phone in Lagos
  # should not be paying to download the scoring breakdown of a story they may not open.
  #
  # A story with no paragraphs keeps its body, because then body is the only prose there
  # is. Three stories in the current edition are in that shape.
  $out = [ordered]@{}
  $hasParagraphs = $null -ne $Story.PSObject.Properties['paragraphs'] -and @($Story.paragraphs).Count -gt 0
  foreach ($f in $Story.PSObject.Properties) {
    if ($STORY_DESK_ONLY_FIELDS -contains $f.Name) { continue }
    if ($f.Name -eq 'body' -and $hasParagraphs) { continue }
    $out[$f.Name] = $f.Value
  }
  return $out
}

function ConvertTo-ShippableByCountry($ByCountry) {
  # Accepts either the [ordered] map the merge builds or the PSCustomObject that comes
  # back from ConvertFrom-Json, so the payload can be re-emitted from the state file
  # without a model run.
  $codes = if ($ByCountry -is [System.Collections.IDictionary]) { @($ByCountry.Keys) }
           else { @($ByCountry.PSObject.Properties.Name) }
  $slim = [ordered]@{}
  foreach ($code in $codes) {
    $stories = if ($ByCountry -is [System.Collections.IDictionary]) { $ByCountry[$code] } else { $ByCountry.$code }
    $list = New-Object System.Collections.Generic.List[object]
    foreach ($s in @($stories)) { $list.Add((ConvertTo-ShippableStory $s)) }
    # .ToArray() rather than @($list): the PowerShell 5.1 binder mis-resolves
    # Item[int] against Item[object] when an [ordered] dictionary is handed a
    # wrapped list, and silently stores something the JSON writer cannot walk.
    $slim[$code] = $list.ToArray()
  }
  return $slim
}

function ConvertTo-CountryJsBlock($ByCountry) {
  # One line per country: '"ke": [ ...compact json... ]'.
  #
  # Pretty-printing the whole map cost 15.6 KB gzipped - 7.5 percent of the payload
  # every reader downloads - to indent a machine-generated file 16,000 lines long that
  # nobody reads. Compressing it whole would save that but turn the daily commit into a
  # single changed line, so a bad night becomes invisible in review.
  #
  # A line per country keeps both: the diff names exactly which countries moved, and
  # the indentation is gone.
  $codes = if ($ByCountry -is [System.Collections.IDictionary]) { @($ByCountry.Keys) }
           else { @($ByCountry.PSObject.Properties.Name) }
  $sb = New-Object System.Text.StringBuilder
  [void]$sb.Append("{`n")
  $i = 0
  foreach ($code in $codes) {
    $stories = if ($ByCountry -is [System.Collections.IDictionary]) { $ByCountry[$code] } else { $ByCountry.$code }
    # ConvertTo-Json unrolls a single-element array into a bare object, which would make
    # a one-story country the only one the app cannot iterate. Force the array shape.
    # -InputObject with an explicit [object[]] cast, never a pipeline. Piping ,@(...)
    # hands ConvertTo-Json the array's PSObject wrapper and emits {"value":[...],"Count":n},
    # which parses fine and then renders nothing, because the app iterates the array it
    # was promised. Casting keeps the array shape for a one-story country too.
    $json = ConvertTo-Json -InputObject ([object[]]@($stories)) -Depth 10 -Compress
    [void]$sb.Append('"').Append($code).Append('": ').Append($json)
    $i++
    if ($i -lt $codes.Count) { [void]$sb.Append(',') }
    [void]$sb.Append("`n")
  }
  [void]$sb.Append('}')
  return $sb.ToString()
}

function Test-StoryIsRenderable($Story) {
  # "Has this story got a headline and some prose." Use this instead of testing the
  # 'body' field directly: the published payload carries paragraphs only, so a literal
  # -and $_.body test silently matches nothing and the caller reports an empty desk
  # rather than an error.
  if (-not $Story) { return $false }
  if (-not ([string]$Story.headline).Trim()) { return $false }
  return [bool](Get-StoryBodyText $Story)
}

function Get-IsoInstant($value) {
  # Get-IsoDay's whole-timestamp sibling, for a field the site sorts and displays by
  # rather than merely compares.
  #
  # Every date the desk handles crosses at least one JSON boundary, and PowerShell 7's
  # ConvertFrom-Json turns an ISO string into a [datetime] on the way through. Casting
  # that back with [string] renders it in the runner's culture: the 28 August edition
  # shipped 574 of 582 published stamps as "08/28/2026 17:36:34". JavaScript's Date()
  # cannot parse that, so every freshness check in the app silently read NaN and the
  # paper could not tell a story filed this morning from one filed last week.
  #
  # Anything writing a timestamp into JSON should go through here.
  if ($null -eq $value) { return '' }
  if ($value -is [datetime])       { return $value.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
  if ($value -is [DateTimeOffset]) { return $value.UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ') }
  $s = [string]$value
  if (-not $s.Trim()) { return '' }
  if ($s -match '^\d{4}-\d{2}-\d{2}') { return $s }
  # A culture-rendered stamp that already escaped. Parse it back rather than shipping it.
  $parsed = [datetime]::MinValue
  if ([datetime]::TryParse($s, [Globalization.CultureInfo]::InvariantCulture,
        [Globalization.DateTimeStyles]::AdjustToUniversal -bor [Globalization.DateTimeStyles]::AssumeUniversal,
        [ref]$parsed)) {
    return $parsed.ToString('yyyy-MM-ddTHH:mm:ssZ')
  }
  return ''
}

# --- the two halves of a published story -------------------------------------------
# The reader downloads 576 KB before the map draws, and all of it is prose for 55
# countries they have not clicked on yet. The index is 112 KB of that - enough for the
# front page, the wire list, the map dots, the counts and the ranking - and the prose
# follows once the page is already up.
#
# Splitting on "what does the first screen need" rather than on "what is a story"
# is why lens SCORES live in the index (the wire ranks by them the moment a reader
# picks a lens) while lens WHY text does not (it is only ever read inside an open
# story).

function ConvertTo-StoryIndexRecord($Story) {
  $out = [ordered]@{}
  foreach ($f in $Story.PSObject.Properties) {
    if ($STORY_DESK_ONLY_FIELDS -contains $f.Name) { continue }
    # Prose and per-lens explanations belong to the deferred half.
    if ($f.Name -in @('paragraphs','body','why','lenses','sources')) { continue }
    $out[$f.Name] = $f.Value
  }
  # Source NAMES only. The wire prints the first outlet and counts the rest; the URLs
  # are only followed from inside an open story, and they are a third of the sources
  # block by weight.
  $names = New-Object System.Collections.Generic.List[object]
  foreach ($s in @($Story.sources)) {
    if ($s -and $s.name) { $names.Add([ordered]@{ name = [string]$s.name }) }
  }
  $out['sources'] = $names.ToArray()
  # The slug the static page is built at, carried in the payload so the Share button
  # can point at that page without the browser reimplementing the algorithm. Two
  # implementations of a URL is two chances to send a reader somewhere that is not there.
  if ($Story.articleId -and $Story.headline) {
    $out['slug'] = Get-StorySlug $Story.headline $Story.articleId
  }
  if ($Story.PSObject.Properties['lenses'] -and $Story.lenses) {
    $scores = [ordered]@{}
    foreach ($lens in $Story.lenses.PSObject.Properties) {
      if ($null -ne $lens.Value -and $lens.Value.PSObject.Properties['score']) {
        $scores[$lens.Name] = $lens.Value.score
      }
    }
    $out['lensScores'] = $scores
  }
  return $out
}

function ConvertTo-StoryFullRecord($Story) {
  # Keyed by articleId so the browser can match it to its index record. A story with no
  # articleId cannot be matched, so it keeps its prose in the index instead - see
  # ConvertTo-ShippableStory, which is still what decides body-versus-paragraphs.
  $out = [ordered]@{ articleId = [string]$Story.articleId }
  foreach ($name in @('paragraphs','body','why','lenses','sources')) {
    if ($Story.PSObject.Properties[$name]) { $out[$name] = $Story.$name }
  }
  return $out
}

function Split-ShippableByCountry($ByCountry) {
  # Returns @{ index = <ordered>; full = <ordered> }, both keyed by country code.
  $codes = if ($ByCountry -is [System.Collections.IDictionary]) { @($ByCountry.Keys) }
           else { @($ByCountry.PSObject.Properties.Name) }
  $index = [ordered]@{}
  $full  = [ordered]@{}
  foreach ($code in $codes) {
    $stories = if ($ByCountry -is [System.Collections.IDictionary]) { $ByCountry[$code] } else { $ByCountry.$code }
    $idxList  = New-Object System.Collections.Generic.List[object]
    $fullList = New-Object System.Collections.Generic.List[object]
    foreach ($s in @($stories)) {
      $ship = ConvertTo-ShippableStory $s
      $shipObj = [pscustomobject]$ship
      if (-not $shipObj.articleId) {
        # No id to join on. Ship it whole in the index rather than lose its prose -
        # three Western Sahara briefs are in this shape and they are still journalism.
        $idxList.Add($ship)
        continue
      }
      $idxList.Add((ConvertTo-StoryIndexRecord $shipObj))
      $fullList.Add((ConvertTo-StoryFullRecord $shipObj))
    }
    $index[$code] = $idxList.ToArray()
    $full[$code]  = $fullList.ToArray()
  }
  return @{ index = $index; full = $full }
}

function Import-PublishedEdition([string]$Root) {
  # The edition ships as two files - data/briefs.js (index) and data/briefs-full.js
  # (prose) - and every server-side tool needs them back as whole stories.
  #
  # This exists because splitting the payload silently broke all three consumers at
  # once: build-static-pages produced ZERO country pages, and the publication gate
  # reported 235 malformed briefs, because each was reading the index and finding no
  # prose in it. The gate in particular has to judge what actually ships, so it reads
  # the shipped files and merges them exactly as the browser does rather than reading
  # the state file and grading a different artefact.
  $indexPath = Join-Path $Root 'data\briefs.js'
  $fullPath  = Join-Path $Root 'data\briefs-full.js'
  if (-not (Test-Path $indexPath)) { return $null }

  $raw = [IO.File]::ReadAllText($indexPath, [Text.Encoding]::UTF8)
  $m = [regex]::Match($raw, 'byCountry:\s*(\{[\s\S]*?\}),\s*markets:')
  if (-not $m.Success) { return $null }
  $byCountry = $m.Groups[1].Value | ConvertFrom-Json
  $dm = [regex]::Match($raw, 'dates:\s*(\{[\s\S]*?\}),\s*byCountry:')
  $dates = if ($dm.Success) { $dm.Groups[1].Value | ConvertFrom-Json } else { $null }
  $gm = [regex]::Match($raw, "generated:\s*'([^']+)'")
  $generated = if ($gm.Success) { $gm.Groups[1].Value } else { '' }

  $mergedCount = Merge-DeferredHalf $byCountry $fullPath
  return [pscustomobject]@{
    generated = $generated
    dates     = $dates
    byCountry = $byCountry
    merged    = $mergedCount
  }
}

function Merge-DeferredHalf($ByCountry, [string]$FullPath) {
  # Fold data/briefs-full.js back into an index, in place, exactly as app.js does in the
  # browser. Returns the number of stories that gained their prose.
  if (-not $ByCountry -or -not (Test-Path $FullPath)) { return 0 }
  $fullRaw = [IO.File]::ReadAllText($FullPath, [Text.Encoding]::UTF8)
  $fm = [regex]::Match($fullRaw, 'byCountry:\s*(\{[\s\S]*\})\s*\};')
  if (-not $fm.Success) { return 0 }
  $full = $fm.Groups[1].Value | ConvertFrom-Json
  $merged = 0
  foreach ($p in $full.PSObject.Properties) {
    $target = $ByCountry.PSObject.Properties[$p.Name]
    if (-not $target) { continue }
    $lookup = @{}
    foreach ($rec in @($p.Value)) { if ($rec -and $rec.articleId) { $lookup[[string]$rec.articleId] = $rec } }
    foreach ($story in @($target.Value)) {
      if (-not $story.articleId) { continue }
      $rec = $lookup[[string]$story.articleId]
      if (-not $rec) { continue }
      foreach ($f in $rec.PSObject.Properties) {
        if ($f.Name -eq 'articleId') { continue }
        Add-Member -InputObject $story -NotePropertyName $f.Name -NotePropertyValue $f.Value -Force
      }
      $merged++
    }
  }
  return $merged
}
# Every story of one archived edition (data/archive/<day>.js): country, id, headline and the
# address that headline gives. Read as text, because parsing 90 editions takes minutes.
function Get-ArchiveAddresses([string]$Raw) {
  $cc = ''
  foreach ($m in [regex]::Matches($Raw, '"([a-z]{2})"\s*:\s*\[|"articleId"\s*:\s*"([0-9a-f]{20})"\s*,\s*"headline"\s*:\s*"((?:[^"\\]|\\.)*)"')) {
    if ($m.Groups[1].Success) { $cc = $m.Groups[1].Value; continue }
    if (-not $cc) { continue }
    $headline = $m.Groups[3].Value
    if ($headline.Contains('\')) { $headline = [regex]::Unescape($headline) }
    [pscustomobject]@{ code = $cc; id = $m.Groups[2].Value; headline = $headline; slug = (Get-StorySlug $headline $m.Groups[2].Value) }
  }
}
function Get-StorySlug([string]$Headline, [string]$ArticleId) {
  # Readable, stable, and short enough to survive being pasted into a chat window.
  # The id tail is there because two countries can and do run the same headline on the
  # same morning, and a collision would silently overwrite one of them.
  $plain = ([string]$Headline).Normalize([Text.NormalizationForm]::FormD)
  $sb = New-Object Text.StringBuilder
  foreach ($ch in $plain.ToCharArray()) {
    if ([Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch) -ne [Globalization.UnicodeCategory]::NonSpacingMark) {
      [void]$sb.Append($ch)
    }
  }
  $slug = $sb.ToString().ToLowerInvariant()
  $slug = [regex]::Replace($slug, '[^a-z0-9]+', '-').Trim('-')
  if ($slug.Length -gt 60) {
    $slug = $slug.Substring(0, 60)
    $cut = $slug.LastIndexOf('-')
    if ($cut -gt 30) { $slug = $slug.Substring(0, $cut) }
  }
  if (-not $slug) { $slug = 'story' }
  $tail = if ($ArticleId) { ([string]$ArticleId).Substring(0, [Math]::Min(6, ([string]$ArticleId).Length)) } else { '' }
  if ($tail) { return "$slug-$tail" }
  return $slug
}

function Select-FreshMarkets($Markets, [int]$MaxAgeDays = 120) {
  # Drop a price block that nothing can refresh any more.
  #
  # AFX carries ten African exchanges. EGX, SGBV and BVMAC are not among them, so Egypt,
  # Algeria and Equatorial Guinea sat on hand-seeded blocks that aged in place - Egypt's
  # was 313 days old on 22 September 2026, still listing ten companies as if that were
  # reference data. The app labels a stale block honestly, but a company list from ten
  # months ago is not reference data either: firms list, delist and merge.
  #
  # Past the cutoff the block goes and the panel falls back to naming the exchange,
  # which is the last thing about it still true.
  if (-not $Markets) { return $Markets }
  $cutoff = (Get-Date).ToUniversalTime().AddDays(-$MaxAgeDays)
  $out = [ordered]@{}
  $dropped = New-Object System.Collections.Generic.List[string]
  $names = if ($Markets -is [System.Collections.IDictionary]) { @($Markets.Keys) } else { @($Markets.PSObject.Properties.Name) }
  foreach ($code in $names) {
    $block = if ($Markets -is [System.Collections.IDictionary]) { $Markets[$code] } else { $Markets.$code }
    $asOf = [datetime]::MinValue
    $ok = [datetime]::TryParse([string]$block.asOf, [Globalization.CultureInfo]::InvariantCulture,
                               [Globalization.DateTimeStyles]::AssumeUniversal, [ref]$asOf)
    if ($ok -and $asOf -lt $cutoff) { $dropped.Add([string]$code); continue }
    $out[[string]$code] = $block
  }
  if ($dropped.Count) {
    Write-Host "[markets] retired $($dropped.Count) block(s) older than $MaxAgeDays days: $($dropped -join ', ')" -ForegroundColor DarkGray
  }
  return $out
}

# --- headline and dek casing ---------------------------------------------------
# The model sometimes returns a headline or dek wholly in lower case - "book captures
# botswana's dance heritage", 23 of 237 headlines on 28 Oct 2026 - while the story under
# it is cased correctly. When a line starts in lower case, each lower-case word takes the
# casing the story itself gives it ("Botswana", "VAT", "Nyala"), matched with the words
# around it where possible, so the surname in "Irene Said" is capitalised and the verb
# "said" is not. A line that starts with a capital was written in sentence case and is
# left alone: a common word the story uses only inside a name ("Market" in "Tanqong
# Market") must not be capitalised in a headline that was already right.
$script:CASE_TITLE_WORDS = @('minister','ministers','president','presidents','governor','governors','secretary','director',
  'chairman','chairperson','chair','mayor','senator','judge','justice','general','commissioner','ambassador','king','queen',
  'prince','chief','speaker','deputy','prime','vice','minister''s','president''s','ministry','university','market','party',
  'committee','council','court','parliament','assembly','government','police','army','school','hospital','bank','authority')
function Get-CaseTokens([string]$Text) {
  $out = New-Object System.Collections.Generic.List[object]
  if (-not $Text) { return $out }
  $prevEnd = 0
  foreach ($m in [regex]::Matches($Text, $script:STORY_WORD_PATTERN)) {
    $before = $Text.Substring(0, $m.Index).TrimEnd()
    # Sentence-initial words are capitalised by grammar, not because they are names.
    $initial = (-not $before) -or ('.!?:;"' + [char]0x201C + [char]0x2014).Contains([string]$before[$before.Length - 1])
    $gap = $Text.Substring($prevEnd, $m.Index - $prevEnd)
    $out.Add([pscustomobject]@{
      Word = $m.Value; Key = $m.Value.ToLowerInvariant(); Index = $m.Index; Initial = $initial
      # Joined to the previous word by a space or "/" only: "Wuling M/A Basic", not
      # "Nyala, South Darfur".
      # A possessive apostrophe joins too, so "Sudanese Teachers' Committee" is one name.
      Joined = ($prevEnd -gt 0 -and $gap -match ("^['" + [char]0x2019 + "]?[\s/]+$"))
    })
    $prevEnd = $m.Index + $m.Length
  }
  return $out
}

function Test-CaseName($Tok) { return ($Tok.Word -cne $Tok.Key -and -not $Tok.Initial) }

function Repair-LineCase([string]$Line, [string]$Reference) {
  if (-not $Line -or $Line -cnotmatch '^\W*\p{Ll}') { return $Line }
  $ref = @(Get-CaseTokens $Reference)
  $byKey = @{}
  for ($p = 0; $p -lt $ref.Count; $p++) {
    if ($ref[$p].Initial) { continue }
    if (-not $byKey.ContainsKey($ref[$p].Key)) { $byKey[$ref[$p].Key] = New-Object System.Collections.Generic.List[int] }
    $byKey[$ref[$p].Key].Add($p)
  }
  $tokens = @(Get-CaseTokens $Line)
  $chars = $Line.ToCharArray()
  for ($i = 0; $i -lt $tokens.Count; $i++) {
    $t = $tokens[$i]
    if ($t.Word -cne $t.Key -or -not $byKey.ContainsKey($t.Key)) { continue }
    $positions = $byKey[$t.Key]
    $forms = @($positions | ForEach-Object { $ref[$_].Word })
    $alsoLower = @($forms | Where-Object { $_ -ceq $_.ToLowerInvariant() }).Count -gt 0
    # 1. A whole name from the story: the run of joined, capitalised words around this
    #    word there ("Irene Said", "Wuling M/A Basic School", "North Darfur"), less a
    #    leading title or acronym ("MP Irene Said"), all of it in this line in order. Part
    #    of a name is not enough: "traffic congestion index" against the "Algerian Urban
    #    Congestion Index", or "Sudanese teachers" against "Sudanese Teachers' Committee".
    $best = $null
    $isAcronym = { param($w) $w.Length -ge 2 -and $w -ceq $w.ToUpperInvariant() -and $w -cmatch '\p{Lu}' }
    $starts = @{}
    foreach ($p in $positions) {
      if (-not (Test-CaseName $ref[$p])) { continue }
      $s0 = $p; while ($s0 -gt 0 -and $ref[$s0].Joined -and (Test-CaseName $ref[$s0 - 1])) { $s0-- }
      $s1 = $p; while ($s1 + 1 -lt $ref.Count -and $ref[$s1 + 1].Joined -and (Test-CaseName $ref[$s1 + 1])) { $s1++ }
      $starts[$p] = $s0
      while ($s0 -lt $p -and ((& $isAcronym $ref[$s0].Word) -or $script:CASE_TITLE_WORDS -contains $ref[$s0].Key)) { $s0++ }
      if ($s1 -eq $s0) { continue }
      $at = $i - ($p - $s0)
      if ($at -lt 0 -or $at + ($s1 - $s0) -ge $tokens.Count) { continue }
      $covered = $true
      for ($k = 0; $k -le $s1 - $s0; $k++) { if ($tokens[$at + $k].Key -ne $ref[$s0 + $k].Key) { $covered = $false; break } }
      if ($covered) { $best = $ref[$p].Word; break }
    }
    # 2. Otherwise a word the story never writes in lower case, and only as an acronym
    #    ("VAT"), a one-word name ("in Nyala, South Darfur") or the first word of a name
    #    ("Wuling" of "Wuling M/A Basic School") - not a later word ("Index", "Market" in
    #    "Tanqong Market") - and never a title ("former minister").
    if (-not $best) {
      if ($alsoLower -or $script:CASE_TITLE_WORDS -contains $t.Key) { continue }
      $good = @($positions | Where-Object { (& $isAcronym $ref[$_].Word) -or ($starts.ContainsKey($_) -and $starts[$_] -eq $_) })
      if (-not $good.Count) { continue }
      $best = @($good | ForEach-Object { $ref[$_].Word } | Group-Object -CaseSensitive | Sort-Object Count -Descending)[0].Name
    }
    if ($best -cne $t.Word -and $best.Length -eq $t.Word.Length) {
      for ($k = 0; $k -lt $best.Length; $k++) { $chars[$t.Index + $k] = $best[$k] }
    }
  }
  # And the first letter, always.
  for ($k = 0; $k -lt $chars.Length; $k++) {
    if ([char]::IsLetter($chars[$k])) { $chars[$k] = [char]::ToUpperInvariant($chars[$k]); break }
  }
  return -join $chars
}

# --- a picture that does not come -------------------------------------------------------
# Asked for twice more, after two and four seconds, before its place closes: on a weak
# connection, or when Wikimedia is busy for a moment, one miss is not the end (25 Dec 2026;
# pictureAgain in app.js does the same). No angle brackets: pages are searched for "<img".
# crossorigin: Wikimedia sets two cookies with every picture, and the Privacy page says a
# reader gets none; asked for this way, none is kept (27 Dec 2026, app.js likewise).
$script:PICTURE_AGAIN = 'crossorigin="anonymous" onerror="var i=this;if(i.n==2)i.parentNode.remove();else{i.n=i.n?2:1;setTimeout(function(){if(i.srcset)i.srcset=i.srcset;i.src=i.src},i.n*2000)}"'

# --- the page's own files --------------------------------------------------------------
# The styles, the menu and the share buttons are asked for once more when they do not come.
# In the head, before them; the same line is in index.html.
$script:FILE_AGAIN = @'
<script>addEventListener('error',function(e){var t=e.target,u=String(t&&(t.src||t.href)||''),s;if(u.indexOf(location.origin+'/')||t.dataset.again)return;u+=(u.indexOf('?')<0?'?':'&')+'again=1';if(t.tagName==='SCRIPT'&&t.defer){s=document.createElement('script');s.async=false;s.src=u}else if(t.tagName==='LINK'&&t.rel==='stylesheet'){s=t.cloneNode();s.href=u}else return;s.dataset.again=1;document.head.appendChild(s)},true)</script>
'@

# --- the small picture beside a headline in a list -----------------------------------
# Read off the story's own page, so a list shows the picture the story has (24 Dec 2026:
# the language editions and Topics listed 60 stories without one). Stories from before then
# share the paper's older photos ("photos/ke-parliament.jpg"): each shows once in a list, at
# its newest story, and a map never does. Never one picture twice in a list ($Seen). The
# story's page has the caption, the photographer and the licence.
$script:LIST_PHOTO = [regex]'<figure class="(photo[^"]*)"><img src="(?:(https://(?:upload|thumb)\.wikimedia\.org/[^"]+/)960px-([^"]+)|(https?://[^/"]+/photos/(?!map-)[^"]+\.jpg))"'
function Get-ListPhotoHtml([string]$PageHtml, $Seen) {
  $m = $script:LIST_PHOTO.Match($PageHtml)
  if (-not $m.Success -or -not $Seen.Add($m.Groups[2].Value + $m.Groups[4].Value)) { return '' }
  $cls = if ($m.Groups[1].Value -match 'photo--(?:person|portrait|tall)') { 'cc-photo is-portrait' } else { 'cc-photo' }
  $at = { param($w) $m.Groups[2].Value + $w + 'px-' + $m.Groups[3].Value }
  $src = if ($m.Groups[4].Success) { "src=""$($m.Groups[4].Value)""" } else { "src=""$(& $at 330)"" srcset=""$(& $at 330) 330w, $(& $at 500) 500w"" sizes=""(max-width:720px) 112px, 176px""" }
  return "<span class=""$cls""><img $src alt="""" loading=""lazy"" decoding=""async"" $($script:PICTURE_AGAIN)></span>"
}

# Country names, capitals and cities of 250,000+ (COUNTRY_INFO in app.js and
# data/city-populations.json), written as names mid-sentence, as a fallback reference: a
# story that only ever says "Sudanese" still capitalises "sudan" in its headline. A town
# whose name is also an English word ("Same", Tanzania) is never small enough to be
# listed, and a word the story itself writes in lower case is never changed.
function Get-PlaceNameReference([string]$Root) {
  if ($script:PLACE_NAME_REFERENCE) { return $script:PLACE_NAME_REFERENCE }
  $names = New-Object System.Collections.Generic.List[string]
  $names.Add('Africa'); $names.Add('African')
  $appPath = Join-Path $Root 'app.js'
  if (Test-Path $appPath) {
    $app = [IO.File]::ReadAllText($appPath, [Text.Encoding]::UTF8)
    foreach ($m in [regex]::Matches($app, "\w\w: \{ name: (?:'([^']*)'|""([^""]*)""),\s*region: '[^']*',\s*capital: (?:'([^']+)'|""([^""]+)"")")) {
      foreach ($g in 1..4) { if ($m.Groups[$g].Success) { $names.Add($m.Groups[$g].Value) } }
    }
  }
  $cityPath = Join-Path $Root 'data\city-populations.json'
  if (Test-Path $cityPath) {
    $cities = [IO.File]::ReadAllText($cityPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
    foreach ($p in $cities.countries.PSObject.Properties) {
      foreach ($c in @($p.Value)) { if ([double]$c.pop -ge 250000) { $names.Add([string]$c.name) } }
    }
  }
  # Reporters write "Lome" as often as the app's own accented spelling: both are names.
  foreach ($n in $names.ToArray()) {
    $plain = [regex]::Replace($n.Normalize([Text.NormalizationForm]::FormD), '\p{Mn}+', '')
    if ($plain -cne $n) { $names.Add($plain) }
  }
  $script:PLACE_NAME_REFERENCE = 'in ' + ($names -join ', in ')
  return $script:PLACE_NAME_REFERENCE
}

# Headline and dek, cased against the story's own paragraphs (and, from the writer, the
# source packet), then the place names. Returns the number of lines changed.
function Repair-StoryCase($Story, [string]$Extra = '', [string]$Root = '') {
  $places = if ($Root) { Get-PlaceNameReference $Root } else { '' }
  $reference = ((@($Story.paragraphs) + @([string]$Story.why) + @($Extra) + @($places)) -join "`n")
  $changed = 0
  foreach ($field in @('headline', 'dek')) {
    $value = [string]$Story.$field
    if (-not $value) { continue }
    $fixed = Repair-LineCase $value $reference
    if ($fixed -cne $value) { $Story.$field = $fixed; $changed++ }
  }
  return $changed
}

# --- a "why" line that says the dek again --------------------------------------------
# The reader shows "Why it matters" under the story. On 28 Oct 2026 about a third of them
# restated the dek in other words ("Drone strike kills 102 civilians in Nyala market" /
# "The strike killed 102 civilians at a market in Nyala") and told the reader nothing new.
# Same test as app.js whyRestates: of the why line's content words (three letters or more,
# minus common function words), the share already in the headline and dek. Six in ten is
# a restatement; a why line that adds who is affected and how stays well under it.
$script:WHY_STOP = @('the','and','for','with','from','that','this','these','those','will','would','could','may',
  'might','has','have','had','their','his','her','they','she','our','not','but','over','after','into','more',
  'than','about','who','which','what','when','are','was','were','been','its','also','can','said','says')
function Get-WhyWords([string]$Text) {
  return @([regex]::Matches($Text.ToLowerInvariant(), '[\p{L}\p{N}]+') | ForEach-Object { $_.Value } |
    Where-Object { $_.Length -gt 2 -and $script:WHY_STOP -notcontains $_ })
}
# A why line that has to guess (may, might, could, possibly) is not printed either: 13
# of the 9 Nov 2026 edition's stories kept one after their rewrite. The same words as
# the writer's Test-SpeculativeText (write-briefs.ps1) and app.js whyGuesses; lower-case
# "may" only, since "in May" is a month.
function Test-WhyGuesses([string]$Why) {
  if (-not $Why) { return $false }
  # "could not" is a fact ("she could not afford both costs"), not a guess (28 Dec 2026).
  return ([regex]::IsMatch($Why, '\b(?:may|might|could(?! not\b))\b') -or
          [regex]::IsMatch($Why, '\b(?:potentially|possibly|perhaps|presumably|likely to)\b', 'IgnoreCase'))
}
# A why line that only says what the report leaves out ("The packet names no company,
# market, regulator or contract affected", "The report does not say how farmers are
# affected"). The writer was told to say plainly when a reader lens had no link, and
# did; the owner (13 Nov 2026) wants every line shown to say why the story matters, so
# such a line is never shown: a lens falls back to the story's own why line, and a
# story's why line is sent back for a rewrite. app.js whyNonAnswer is the same test.
function Test-WhyNonAnswer([string]$Why) {
  if (-not $Why) { return $false }
  return [regex]::IsMatch($Why, '\b(?:establish(?:es)?|names?|mentions?|cites?|gives?|lists?|identifies|specifies|includes?|provides?|offers?|contains?|says?|shows?|states?) no\b|\b(?:does|do|did)(?: not|n''t) (?:name|say|mention|specify|identify|state|give|include|indicate|list|provide|report|detail|establish|show|link|connect|cite|describe|explain)\b|\bno (?:[\w-]+,? ){0,6}(?:is|are|was|were) (?:named|mentioned|given|reported|provided|cited|identified|specified|stated)\b|\bno (?:[\w''\u2019-]+,? ){1,7}(?:named|mentioned|identified|specified|stated|given|listed) in\b|\bnot (?:specified|mentioned|stated|named|reported|identified|disclosed)\b|\bno (?:direct |clear |stated |reported |obvious )?(?:link|connection|relevance|bearing)\b|\b(?:is|are) not (?:directly )?(?:relevant|linked|connected)\b|\b(?:it is|it''s|remains) unclear\b|\bno (?:further )?(?:information|details?|figures?|data)\b', 'IgnoreCase')
}

# The end of a why line that tells the reader what the report does not say: "..., with no
# deadline or cost reported", "..., but the report sets no deadline or measurable outcome".
# Six lines of the 29 Dec 2026 edition closed that way, because the editor is asked for a
# figure or a date and says so when the packet has none. The line is printed without it. What
# somebody has not set ("management has announced no date") is news and stays.
$script:WHY_ABSENT = '(?:deadline|cost|date|timetable|timeline|figure|sum|amount|value|budget|price|number|detail|target|outcome|tender date|project value|headcount)s?'
function Remove-WhyAbsence([string]$Why) {
  $line = ([string]$Why).Trim()
  if (-not $line) { return $line }
  $short = $line
  $tell = '(?:given|reported|stated|named|published|provided|specified|attached|mentioned|cited|yet|so far|in the report)'
  foreach ($rx in @(
      ("[,;]?\s+(?:with|without|and|but)\s+(?:no|any|a)\s+(?:[\w-]+\s+){0,2}$($script:WHY_ABSENT)(?:\s+(?:or|and|nor)\s+(?:[\w-]+\s+){0,2}[\w-]+)?(?:\s+$tell)+(?:\s+for\s+[^,.;]+)?\.?$"),
      ("[,;]\s+(?:but|and|though|although|while)\s+(?:the|this)\s+(?:report|story|article|packet|paper|source)\s+(?:\w+\s+){0,2}no\b[^.;]*\.?$"),
      ("[,;]\s+with\s+no\s+$($script:WHY_ABSENT)(?:\s+(?:or|and|nor)\s+(?:[\w-]+\s+){0,1}[\w-]+)?\.?$"))) {
    $short = [regex]::Replace($short, $rx, '', 'IgnoreCase')
  }
  if ($short -ceq $line -or @($short -split '\s+').Count -lt 8) { return $line }
  return $short.TrimEnd(' ', ',', ';', '.') + '.'
}

# A why line about people who only look on: "Cricket fans in South Africa and England watch a
# match where...", "South Africans and Cubans watch whether...", "The 11 people in detention
# await the continuing investigation". Told to open with the people an event lands on, the
# models made some up for stories that land on nobody. The six such lines of the 29 Dec 2026
# trial scored 1 or 2 of 5, and the watchers were not in the source. Waiting for something
# ("Passport applicants wait until December 2027") is a consequence and passes.
function Test-WhyBystander([string]$Why) {
  if (-not $Why) { return $false }
  return [regex]::IsMatch($Why, '^(?:(?!\b(?:which|that|who|while|as)\b)[^.;])+?\b(?:watch|await|look on|follow closely)\b|^(?:[^.;]+?\s)?are the people (?:living|who|affected)\b', 'IgnoreCase')
}

# A why line with nothing in it a reader could check: no figure, no date, and a stock
# verb where the consequence should be ("raises questions about accountability", "aims
# to equip young people"). The weekly editor review of 10 Nov 2026 failed all 20 sampled
# why lines, most as "generic". Only a line with no figure and no weekday or month is
# judged, so one that carries the stake is never sent back for its wording.
function Test-WhyGeneric([string]$Why) {
  if (-not $Why) { return $false }
  # A line that says what the report leaves out, or still names the desk's packet.
  if ((Test-WhyNonAnswer $Why) -or [regex]::IsMatch($Why, '\bpacket\b', 'IgnoreCase')) { return $true }
  if ([regex]::IsMatch($Why, '\d')) { return $false }
  if ([regex]::IsMatch($Why, '\b(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday|January|February|March|April|June|July|August|September|October|November|December)\b')) { return $false }
  return [regex]::IsMatch($Why, '\b(?:rais(?:es|ed|ing) (?:\w+ )?(?:questions?|concerns?|fears|doubts)|unresolved questions|left with questions|highlight(?:s|ed|ing)?|underscor(?:es|ed|ing)|has implications|implications for|aims? to|seeks? to|is important|the importance of|remains? an? (?:\w+ )?(?:concern|challenge|issue|priority)|sheds? light|draws? attention|serves? as a reminder|reflects? (?:the|a|an|its|their)|demonstrat(?:es|ed|ing)|(?:affects?|matters? (?:to|for)) (?:the )?(?:economy|country|nation|sector|region|public|population|citizens|residents|people)\b)', 'IgnoreCase')
}
# A why line that only reports another movement in the story's own figures (4 Dec 2026,
# whole-site review): "Investors in insurance shares faced the steepest sector decline,
# with the index falling to 1,071.54 from 1,088.64" under a story about the stock
# market's fall. Both figures were already in the story, so the line told the reader a
# second number, not why the fall matters. Judged only when both ends of the move appear
# in the paragraphs; the rewrite is asked for the consequence instead.
function Test-WhyRepeatsFigureMove($Brief) {
  $why = [string]$Brief.why
  if (-not $why) { return $false }
  $num = '[^\s\d]{0,4}\s?(\d[\d,]*(?:\.\d+)?)'
  $m = [regex]::Match($why, "\b(?:to|at)\s$num\s?(?:%|per ?cent|points?|[a-z]{1,3}\b)?\s(?:from|against)\s$num", 'IgnoreCase')
  if (-not $m.Success) { $m = [regex]::Match($why, "\bfrom\s$num\s?(?:%|per ?cent|points?|[a-z]{1,3}\b)?\s(?:to|at)\s$num", 'IgnoreCase') }
  if (-not $m.Success) { return $false }
  $body = (@($Brief.paragraphs | ForEach-Object { [string]$_ }) -join ' ')
  foreach ($g in 1, 2) {
    $v = $m.Groups[$g].Value.TrimEnd('.', ',')
    if (-not $body.Contains($v)) { return $false }
  }
  return $true
}

# Moved here from write-briefs.ps1 on 12 Nov 2026 so build-static-pages.ps1 can hide the
# lines the writer kept anyway (keptWhyGeneric); app.js whyGeneric is the same test.

# 10 Nov 2026: and the opening paragraph. With the headline and dek alone, 46 of the
# 172 why lines shown that day passed while saying the first paragraph again ("Six
# people died ... in a road accident involving two buses" under "Two buses collide,
# killing six"): the reader reads it twice in thirty words.
function Get-WhyToldShare([string[]]$Words, [string]$Told) {
  $seen = @{}
  foreach ($w in (Get-WhyWords $Told)) { $seen[$w] = $true }
  return (@($Words | Where-Object { $seen.ContainsKey($_) }).Count / [double]$Words.Count)
}
# How much of the why line the headline, dek and first paragraph have already said, 0 to 1.
function Get-WhyRepeatShare($Brief) {
  $words = @(Get-WhyWords ([string]$Brief.why))
  if (-not $words.Count) { return 0.0 }
  return [double](Get-WhyToldShare $words ([string]$Brief.headline + ' ' + [string]$Brief.dek + ' ' + [string](@($Brief.paragraphs)[0])))
}
function Test-WhyRestatesDek($Brief, [double]$Share = 0.6, [double]$LeadShare = 0.7) {
  $words = @(Get-WhyWords ([string]$Brief.why))
  if ($words.Count -lt 4) { return $false }
  $top = ([string]$Brief.headline) + ' ' + ([string]$Brief.dek)
  if ((Get-WhyToldShare $words $top) -ge $Share) { return $true }
  # The opening paragraph tells more, so its bar is higher: a why line may reuse a few
  # of its names and still add the consequence.
  $lead = ''
  foreach ($p in @($Brief.paragraphs)) { if ([string]$p) { $lead = [string]$p; break } }
  if (-not $lead) { return $false }
  return ((Get-WhyToldShare $words ($top + ' ' + $lead)) -ge $LeadShare)
}

# Initials a reader in another African country cannot place. The independent judge of
# the 18 Nov 2026 bake-off marked context down for "GIZ", "COP31" and "ITU Region D",
# none of them spelled out. The writer's prompt already asks for every abbreviation to
# be spelled out on first use; this is the countable half of that rule, so a story that
# skips it is sent back by code rather than left to the editor. Only bare initials are
# judged: a word in capitals with at least two letters, never spelled out in brackets
# ("the Economic Community of West African States (ECOWAS)"), never followed by a gloss
# ("GIZ, the German development agency", "GIZ (Germany's aid agency)") and not on the
# short list below of names every reader of an African paper knows.
$script:KNOWN_INITIALS = @(
  'US','USA','UK','EU','UN','AU','AI','GDP','CEO','CFO','MP','PM','FC','TV','ID','HIV','AIDS','COVID','IMF',
  'NATO','FIFA','CAF','AFCON','UEFA','WHO','BBC','CNN','AFP','OK','VAT','LNG','LPG','SMS','ICT','GMT','UTC',
  'NGO','ATM','SIM','OPEC','BRICS','WTO','UNICEF','UNESCO','UNHCR','IT','DNA','PhD','SUV','GPS','MTN',
  'ANC','ECOWAS','SADC','DRC','CAR','UAE','USSR','KM','KG','MW','GW','KWH','MWH','TB','ICU','COMESA','AFDB',
  'AFRICOM','IPO','ETF','CBD','FX','IOC','NBA','NFL','OECD','G7','G20','EAC','AM','FM','VIP','PDF','QR',
  'AS','DJ','GT','RAM','PET','USB','SME','TEU','OTC','PLC','MRI','CT','PIN','KYC','LED','EV','CFA','FCFA','CFAF','CO2'
)
# ISO codes of the currencies the paper prints; a figure in "KES 300" is a price, not a body.
$script:CURRENCY_INITIALS = @(
  'USD','EUR','GBP','CNY','JPY','CHF','ZAR','NGN','KES','GHS','EGP','MAD','DZD','TND','LYD','ETB','UGX','TZS',
  'RWF','BIF','CDF','XAF','XOF','AOA','ZMW','MWK','MZN','BWP','NAD','LSL','SZL','ZWL','ZWG','MGA','MUR','SCR',
  'KMF','DJF','ERN','SDG','SSP','SOS','GMD','GNF','SLE','SLL','LRD','CVE','STN','MRU','BTC'
)
function Get-UnexplainedInitials($Story) {
  $parts = New-Object System.Collections.Generic.List[string]
  foreach ($v in @($Story.headline, $Story.dek)) { if ($v) { $parts.Add([string]$v) } }
  foreach ($p in @($Story.paragraphs)) { if ($p) { $parts.Add([string]$p) } }
  if ($Story.why) { $parts.Add([string]$Story.why) }
  $text = $parts.ToArray() -join "`n"
  $seen = @{}
  $out = New-Object System.Collections.Generic.List[string]
  # Not inside a longer name, which says what it is: "TOL Gases", "EBO Bank", the outlet
  # "Politico SL". Each token's every use is judged; one bare use is enough to flag it.
  $bare = @{}
  foreach ($m in [regex]::Matches($text, '(?<![\p{L}\p{N}&-])([A-Z][A-Z0-9&]{1,7})(s?)(?![\p{L}\p{N}&-])')) {
    $before = $text.Substring([Math]::Max(0, $m.Index - 30), [Math]::Min(30, $m.Index))
    $after = $text.Substring($m.Index + $m.Length, [Math]::Min(30, $text.Length - $m.Index - $m.Length))
    if ($before -cmatch '\p{Lu}\p{Ll}+\s$' -or $after -cmatch '^\s\p{Lu}\p{Ll}') { continue }
    $bare[$m.Groups[1].Value] = $true
  }
  foreach ($m in [regex]::Matches($text, '(?<![\p{L}\p{N}&-])([A-Z][A-Z0-9&]{1,7})(s?)(?![\p{L}\p{N}&-])')) {
    $tok = $m.Groups[1].Value
    if (-not $bare.ContainsKey($tok)) { continue }
    if ($seen.ContainsKey($tok)) { continue }
    $seen[$tok] = $true
    if (([regex]::Matches($tok, '[A-Z]')).Count -lt 2) { continue }
    if ($tok -cmatch '^[IVXLCDM]+$') { continue }
    # A figure or a code, not a body: "CFA1,000", "FY2027", a bill number.
    if (([regex]::Matches($tok, '\d')).Count -ge 3 -or $tok -cmatch '^(?:F?CFA|CFAF)\d+$') { continue }
    if ($script:KNOWN_INITIALS -contains $tok -or $script:CURRENCY_INITIALS -contains $tok) { continue }
    $q = [regex]::Escape($tok)
    # Spelled out before it: "(ECOWAS)", "(IAJP/CO)".
    if ([regex]::IsMatch($text, "\(\s*[A-Z0-9/&\s-]*(?<![A-Za-z0-9])$q(?![A-Za-z0-9])[A-Z0-9/&\s-]*\)")) { continue }
    if ([regex]::IsMatch($text, "(?<![\p{L}\p{N}])${q}s?\s*(?:,\s*(?:the|a|an|which|whose)\b|\(|\s+(?:is|was|are|were)\s+(?:the|a|an)\b)")) { continue }
    $out.Add($tok)
  }
  return $out.ToArray()
}

# Initials in the headline, explained in the story or not. A headline is read alone, on
# the front page, in a share card and in a search result, so "BIDPA says Botswana budget
# is only moderately geared toward jobs" tells a reader in Lagos nothing the story below
# it later spells out. On 18 Nov 2026, 48 of 231 headlines led with initials like these.
# They are not a reason on their own to send a story back (a rewrite is a full writer
# call); when a story goes back for anything else, the repair note asks for them too.
function Get-HeadlineInitials($Story) {
  $h = [string]$Story.headline
  $out = New-Object System.Collections.Generic.List[string]
  foreach ($m in [regex]::Matches($h, '(?<![\p{L}\p{N}&-])([A-Z][A-Z0-9&]{1,7})(s?)(?![\p{L}\p{N}&-])')) {
    $tok = $m.Groups[1].Value
    $before = $h.Substring([Math]::Max(0, $m.Index - 30), [Math]::Min(30, $m.Index))
    $after = $h.Substring($m.Index + $m.Length, [Math]::Min(30, $h.Length - $m.Index - $m.Length))
    if ($before -cmatch '\p{Lu}\p{Ll}+\s$' -or $after -cmatch '^\s\p{Lu}\p{Ll}') { continue }
    if (([regex]::Matches($tok, '[A-Z]')).Count -lt 2) { continue }
    if ($tok -cmatch '^[IVXLCDM]+$') { continue }
    if (([regex]::Matches($tok, '\d')).Count -ge 3 -or $tok -cmatch '^(?:F?CFA|CFAF)\d+$') { continue }
    if ($script:KNOWN_INITIALS -contains $tok -or $script:CURRENCY_INITIALS -contains $tok) { continue }
    if (-not $out.Contains($tok)) { $out.Add($tok) }
  }
  return $out.ToArray()
}

# House style for figures, applied to the published copy after every figure has been
# checked against its source (write-briefs.ps1): it changes how a value is written,
# never the value. On 18 Nov 2026 "Angola has 370 mil people living with HIV" ran as a
# headline. Portuguese and Spanish "mil" is a thousand, so it was 370,000 people, read
# by an English reader as 370 million in a country of 38 million; a Mozambique story
# said "650 mil TEU" the same way. The same edition wrote Kenyan money three ways
# (Sh5 trillion, Sh4.6bn, Kes 3.7 billion), percentages as "%", "per cent" and
# "percent", and CFA francs as CFAF, FCFA, CFA and F CFA. The paper's forms:
#   370,000 (not 370 mil)        1.5 billion (not 1,5 mil milhoes)
#   12% (not 12 per cent)        4.6 billion, 2 million (not 4.6bn, 2mn)
#   CFA550 million               KSh, USh, TSh: the shilling named by country, since a
#   Afcon 2027 (not CAN 2027)    bare "Sh" is Kenyan, Ugandan, Tanzanian or Somali
# A headline gives the size of a number and the story gives the number. December 2026 printed
# 21 headlines like "UNICEF delivers supplies worth CFA299,750,075" and "School sues over
# K1,018,499.33 Paris trip refund". A million or more is told to three figures: CFA300
# million, K1.02 million. Sums from a thousand million up are handled by
# ConvertTo-HouseFigures, everywhere. The summary line follows only when the story itself
# carries the exact figure ($Body), so that no reader loses it.
function ConvertTo-HeadlineFigures([string]$Text, [string]$Body = $null) {
  if (-not $Text) { return $Text }
  $inv = [Globalization.CultureInfo]::InvariantCulture
  $check = $PSBoundParameters.ContainsKey('Body')
  return [regex]::Replace($Text, '(?<![\d.,])\d{1,3}(?:,\d{3}){2}(?:\.\d+)?(?![\d,]*\d)(?!\s(?:million|billion|trillion)\b)', {
    param($m)
    if ($check -and -not $Body.Contains($m.Value)) { return $m.Value }
    $n = [double]::Parse(($m.Value -replace ',', ''), $inv) / 1000000.0
    $places = if ($n -ge 100.0) { 0 } elseif ($n -ge 10.0) { 1 } else { 2 }
    $n = [Math]::Round($n, $places, [MidpointRounding]::AwayFromZero)
    if ($n -ge 1000.0) { return '1 billion' }
    return $n.ToString('0.##', $inv) + ' million'
  })
}

# One name for one country, the name on its own page. In December 2026 82 headlines said Cape
# Verde and 23 Cabo Verde, which is what the country asks to be called and what its page here
# says; seven wrote Sao Tome without its accents. What stands inside quotation marks stays, and
# "Cape Verdean" is the English adjective. ASCII file: the letters come from code points.
$script:SAO_TOME = 'S' + [string][char]0x00E3 + 'o Tom' + [string][char]0x00E9
function ConvertTo-HouseNames([string]$Text) {
  if (-not $Text) { return $Text }
  $out = $Text -creplace '\bSao Tome and Principe\b', ($script:SAO_TOME + ' and Pr' + [string][char]0x00ED + 'ncipe') -creplace '\bSao Tome\b', $script:SAO_TOME
  if ($out -cnotmatch '\bCape Verde\b') { return $out }
  return [regex]::Replace($out, '"[^"]*"|\u201c[^\u201d]*\u201d|\bCape Verde\b', { param($m) if ($m.Value -ceq 'Cape Verde') { 'Cabo Verde' } else { $m.Value } })
}

$script:MIL_THOUSAND_CODES = @('ao', 'mz', 'gw', 'cv', 'st', 'gq')
$script:SHILLING_PREFIX = @{ ke = 'KSh'; ug = 'USh'; tz = 'TSh' }
function ConvertTo-HouseFigures([string]$Text, [string]$Code) {
  if (-not $Text) { return $Text }
  $inv = [Globalization.CultureInfo]::InvariantCulture
  $c = ([string]$Code).ToLowerInvariant()
  $out = ConvertTo-HouseNames $Text
  # Western Sahara's towns the way the paper writes them, not the Spanish way.
  $out = $out -creplace '\bDajla\b', 'Dakhla' -creplace ('\bEl Aai[u' + [string][char]0x00FA + ']n\b'), 'Laayoune'
  if ($script:MIL_THOUSAND_CODES -contains $c) {
    $out = [regex]::Replace($out, '(?<![\d.,])(\d{1,3}(?:[.,]\d{1,2})?)\s+mil\s+milh\p{L}{1,3}\b', {
      param($m) ($m.Groups[1].Value -replace ',', '.') + ' billion'
    })
    $out = [regex]::Replace($out, '(?<![\d.,])(\d{1,3}(?:[.,]\d{1,3})?)\s+mil\b(?!\s+(?:milh|mill))', {
      param($m)
      $n = $m.Groups[1].Value
      # "1.200 mil" groups thousands (1.2 million); "1,5 mil" and "1.5 mil" are decimals.
      if ($n -match '^\d{1,3}[.,]\d{3}$') { $value = [double]($n -replace '[.,]', '') }
      else { $value = [double]::Parse(($n -replace ',', '.'), [Globalization.CultureInfo]::InvariantCulture) }
      $value = $value * 1000.0
      if ($value -ge 1000000.0) { return ([Math]::Round($value / 1000000.0, 2)).ToString([Globalization.CultureInfo]::InvariantCulture) + ' million' }
      return ([Math]::Round($value)).ToString('N0', [Globalization.CultureInfo]::InvariantCulture)
    })
  }
  # A magnitude word left in Portuguese or French means the number is written their way too:
  # the comma is a decimal point even with three figures after it. "545,208 milliards" is
  # 545.208 billion; with the comma kept it read as a thousand times more (27 Dec 2026). One or
  # two figures after the comma are mended further down, with the spaced amounts.
  $gap = '[ \u00a0\u2009\u202f]+'
  $out = [regex]::Replace($out, '(?<![\d.,])(\d{1,3}),(\d{3})(?=' + $gap + '(?:mil' + $gap + ')?(?:milh\p{L}{1,3}|milliards?)\b)', '$1.$2')
  $out = [regex]::Replace($out, '(\d)' + $gap + 'mil' + $gap + 'milh\p{L}{1,3}\b', '$1 billion')
  $out = [regex]::Replace($out, '(\d)' + $gap + '(?:milh\p{L}{1,3}|millions)\b', '$1 million')
  $out = [regex]::Replace($out, '(\d(?:\s(?:million|billion))?)\s+(?:de\s+)?toneladas\b', '$1 tonnes')
  $out = [regex]::Replace($out, '(\d(?:\s(?:million|billion))?)\s+(?:de\s+)?quilates\b', '$1 carats')
  # "3.466.515,72" is written their way whichever word follows, and one or two figures after
  # a comma are never an English thousand before a unit ("76,89 dollars", "2,6 tonnes").
  $out = [regex]::Replace($out, '(?<![\d.,])(\d{1,3}(?:\.\d{3})+),(\d{1,2})(?!\d)', { param($m) ($m.Groups[1].Value -replace '\.', ',') + '.' + $m.Groups[2].Value })
  $out = [regex]::Replace($out, '(?<![\d.,])(\d{1,3}),(\d{1,2})(?=\s(?:dollars|euros|francs|tonnes|carats|hectares|kilomet|km\b|metres|kilos|kilograms|degrees|points)\p{L}*)', '$1.$2')
  $out = [regex]::Replace($out, '(?i)\bcerca de\s+(?=\d)', 'about ')
  # Portuguese and Spanish currency words left in an English story: "Angola signs 1.45
  # billion de dolares" ran on the front page (30 Nov 2026). Built from a code point: the
  # file must stay ASCII.
  $o = '[o' + [string][char]0x00F3 + ']'
  $out = [regex]::Replace($out, '(?<![\d.,])(\d[\d.,]*(?:\s(?:million|billion|trillion))?)\s+de\s+d' + $o + 'lares(?:\s+(?:norte-)?americanos|\s+estadunidenses)?(?![\p{L}])', 'US$$$1')
  $out = [regex]::Replace($out, '(\d)\s?(?:per cent|percent)\b', '$1%')
  $out = [regex]::Replace($out, '(\d)\s?(?:bn|bln)\b', '$1 billion')
  $out = [regex]::Replace($out, '(\d)\s?(?:mn|mln)\b', '$1 million')
  # "K50, 000", "E491, 100": a space inside an amount, copied from the paper that printed it.
  # Behind a sign of money only, and where the amount ends in 000 or is "per" something: "in F1,
  # 200 drivers" and "rooms at $50, 200 of them full" are two numbers.
  $sign = '(?:CFA|KSh|USh|TSh|EGP|LE|MAD|Rs|GH[\u00a2\u20b5]|US\$|N\$|[$\u20a6\u20ac\u00a3]' + $(switch ($c) { 'zm' { '|K' } 'mw' { '|K' } 'bw' { '|P' } 'sz' { '|E' } 'za' { '|R' } 'ng' { '|N' } 'ls' { '|M' } 'gm' { '|D' } 'sl' { '|Le' } default { '' } }) + ')'
  $out = [regex]::Replace($out, '(?<![\p{L}\p{N}])' + $sign + '\s?\d{1,3}(?:, ?\d{3})*, (?:000(?![\d]|,\d)|\d{3}(?= per\b))', { param($m) $m.Value -replace ', ', ',' })
  # "P80m", "K30m", "$5m": the m is a million only behind a sign of money, never "80m" tall.
  $out = [regex]::Replace($out, '(?<![\p{L}\p{N}])((?:CFA|KSh|USh|TSh|EGP|LE|MAD|Rs|GH[\u00a2\u20b5]|US\$|N\$|[RNKPEMD$\u20a6\u20ac\u00a3])\s?\d[\d,]*(?:\.\d+)?)m(?![\p{L}\p{N}])', '$1 million')
  # French writes thousands with spaces and decimals with a comma: "18 466,1 milliards FCFA",
  # "2 000 000 FCFA". The CFA rule once took only the last group and printed "18 CFA466,1
  # billion" and "2 000 CFA000" (23-29 Nov 2026), so a spaced amount is taken whole and
  # written the paper's way (18,466.1; 2,000,000). The first rule mends text already
  # printed that way.
  $sp = '[ \u00a0\u2009\u202f]'
  # French magnitude words left in English ("18 466,1 milliards FCFA", "21,04 milliards of
  # CFA francs", 9 Dec 2026), and the currency named after its amount or before it in words.
  $out = [regex]::Replace($out, '(\d)' + $sp + 'milliards?\b', '$1 billion')
  $out = [regex]::Replace($out, '(\d[\d.,]*\s(?:million|billion|trillion))\s+(?:of|de)\s+(?:CFA\s+francs?|FCFA|F\s?CFA|CFAF)(?![\p{L}\p{N}])', '$1 CFA')
  $out = [regex]::Replace($out, '(?<![\p{L}\p{N}])CFA\s+francs?\s+(?=\d)', 'CFA')
  $spaced = '(\d{1,3}(?:' + $sp + '\d{3})+(?:,\d{1,2})?)(?!\d)'
  $fix = { param($v) (($v -replace ',(\d{1,2})$', '.$1') -replace $sp, ',') }
  $out = [regex]::Replace($out, '(?<![\d.,])(\d{1,3}(?:' + $sp + '\d{3})*)' + $sp + 'CFA(\d{3}(?:,\d{1,2})?)(?!\d)', {
    param($m) 'CFA' + (& $fix ($m.Groups[1].Value + ' ' + $m.Groups[2].Value))
  })
  $out = [regex]::Replace($out, '(?<![\d.,])' + $spaced + '(?=' + $sp + '?(?:%|million|billion|trillion|FCFA|F\s?CFA|CFAF|CFA\b))', { param($m) & $fix $m.Groups[1].Value })
  $out = [regex]::Replace($out, '(?<![\p{L}\p{N}])((?:CFAF|FCFA|F\s?CFA|CFA)\s?)' + $spaced, { param($m) $m.Groups[1].Value + (& $fix $m.Groups[2].Value) })
  # A decimal comma before a magnitude or a percent sign ("25,1 %", "466,1 billion") is
  # never an English thousands group.
  $out = [regex]::Replace($out, '(?<![\d.,])(\d+),(\d{1,2})(?=\s?(?:%|million\b|billion\b|trillion\b))', '$1.$2')
  $out = [regex]::Replace($out, '(\d)\s+%', '$1%')
  # Any other French-spaced count ("2 052 homes", "96 386 learners", "E400 000") takes
  # English commas. A group starts after a non-digit and has one to three digits, so a
  # year before a number never joins it; one that follows another number and a space is
  # left alone, which keeps phone numbers ("0800 722 203", "01 50 179 179") as written.
  $out = [regex]::Replace($out, '(?<![\d.,])(?<!\d' + $sp + ')(\d{1,3}(?:' + $sp + '\d{3})+)(?!\d|,\d)(?!' + $sp + '\d)', { param($m) $m.Groups[1].Value -replace $sp, ',' })
  # "billion de dinars", "billion de francs CFA": the French "de" left between an English
  # magnitude and its currency.
  $out = [regex]::Replace($out, '(\d[\d.,]*\s(?:million|billion|trillion))\s+de\s+francs?\s+CFA(?![\p{L}\p{N}])', 'CFA$1')
  $out = [regex]::Replace($out, '(\d\s(?:million|billion|trillion))\s+de\s+(?=\p{Ll})', '$1 ')
  $amount = '(\d[\d.,]*(?:\s(?:million|billion|trillion))?)'
  $out = [regex]::Replace($out, '(?<![\p{L}\p{N}])(?:CFAF|FCFA|F\s?CFA|CFA)\s?(?=\d)', 'CFA')
  $out = [regex]::Replace($out, $amount + '\s?(?:FCFA|F\s?CFA|CFAF|CFA\s+francs?|CFA)(?![\p{L}\p{N}])', 'CFA${1}')
  # "3,120,840,000,000 francs CFA" (28 Dec 2026), "one million FCFA" beside "CFA700,000" in one
  # story, "CFA18,380,826,460" in a headline: the sign in front, sums of money in figures, and
  # a thousand million or more told in billions, to two places.
  $out = [regex]::Replace($out, $amount + '\s+francs?\s+CFA(?![\p{L}\p{N}])', 'CFA${1}')
  $coin = '(?:FCFA|F\s?CFA|CFAF|CFA(?:\s+francs?)?|francs?(?:\s+CFA)?|naira|shillings|dinars|dirhams|dollars|euros|birr|rand|kwacha|cedis|pula|ariary|meticais)(?![\p{L}\p{N}])'
  $out = [regex]::Replace($out, '(?i)(?<![\p{L}\p{N}-])(?<!\b(?:to|and|or|point|hundred)\s)(one|two|three|four|five|six|seven|eight|nine|ten)(\s(?:million|billion|trillion)\s)(?=' + $coin + ')', {
    param($m) [string](1 + [Array]::IndexOf(@('one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten'), $m.Groups[1].Value.ToLowerInvariant())) + $m.Groups[2].Value
  })
  $out = [regex]::Replace($out, $amount + '\s?(?:FCFA|F\s?CFA|CFAF|CFA\s+francs?|francs?\s+CFA|CFA)(?![\p{L}\p{N}])', 'CFA${1}')
  # "271.6 million US dollars" led the front page on 29 Dec 2026. The dollar is America's
  # unless the country has one of its own, and there it keeps its US.
  $us = if ($c -in 'lr', 'na', 'zw') { 'US$$' } else { '$$' }
  $out = [regex]::Replace($out, $amount + '\s(?:US|U\.S\.|American|United States)\s+dollars?(?![\p{L}\p{N}])', $us + '${1}')
  $out = [regex]::Replace($out, '(?<![\p{L}\p{N}])US\$\s?(?=\d)', $us)
  $long = '\d{1,3}(?:,\d{3}){3,4}(?:\.\d+)?(?![\d,]*\d)'
  $short = {
    param($v)
    $n = [double]::Parse(($v -replace ',', ''), $inv)
    if ($n -ge 1e12) { return [Math]::Round($n / 1e12, 2).ToString('0.##', $inv) + ' trillion' }
    return [Math]::Round($n / 1e9, 2).ToString('0.##', $inv) + ' billion'
  }
  $out = [regex]::Replace($out, '(?<![\p{L}\p{N}])(CFA|KSh|USh|TSh|EGP|LE|MAD|Rs|GH[\u00a2\u20b5]|US\$|N\$|[$\u20a6\u20ac\u00a3])\s?(' + $long + ')(?!\s(?:million|billion|trillion))', { param($m) $m.Groups[1].Value + (& $short $m.Groups[2].Value) })
  $out = [regex]::Replace($out, '(?<![\p{L}\p{N}.,$])(' + $long + ')(?=\s(?:' + $coin + '|[A-Z]{3}\b))', { param($m) & $short $m.Groups[1].Value })
  if ($script:SHILLING_PREFIX.ContainsKey($c)) {
    $letters = switch ($c) { 'ke' { 'KES|Kes|KShs?|Kshs?' } 'ug' { 'UGX|Ugx|UShs?|Ushs?' } 'tz' { 'TZS|Tzs|TShs?|Tshs?' } }
    $out = [regex]::Replace($out, '(?<![\p{L}\p{N}])(?:' + $letters + '|Shs?)\.?\s?(?=\d)', $script:SHILLING_PREFIX[$c])
  }
  $out = [regex]::Replace($out, '(?<![\p{L}\p{N}])CAN\s(20\d{2})\b', 'Afcon $1')
  # No African country counts its own trade or budget in thousands of billions of dollars, so
  # there the comma is a decimal point: "Imports rose 1.2% to US$1,504 billion" (Zimbabwe, 30
  # Dec 2026) was US$1.504 billion, printed a thousand times too big. Text about the whole
  # continent, the world or a giant economy keeps its figure.
  if ($c -and $out -cnotmatch '\b(?:Africa|Africans?|[Cc]ontinent\w*|[Gg]lobal\w*|[Ww]orld\w*|sub-Saharan|China|Chinese|American?|Europe\w*|EU|India\w*|Japan\w*)\b|\bUS\b(?!\$)') {
    $out = [regex]::Replace($out, '(?<![\p{L}\p{N}])((?:US\$|[$\u20ac\u00a3])\s?\d{1,3}),(\d{3})(?=\sbillion\b)', '$1.$2')
  }
  # A thousand million is a billion, and a thousand of anything is written out: "7112 million
  # dinars", "17,200 billion francs" and "450 thousand hectares" stood about 35 times in the
  # paper of 30 Dec 2026. Two places, as above. What stands inside quotation marks stays, and
  # so does a range ("4,805 to 5,000 billion"), whose first number shares the word.
  $alone = '(?<![\p{N}.,])(?<!\p{N}\s?[-\u2013/]\s?)(?<!\p{N}\s(?:to|and|or)\s)'
  $out = [regex]::Replace($out, '"[^"]*"|\u201c[^\u201d]*\u201d|' + $alone + '(\d{1,3}(?:,\d{3})+|\d{4,6})(\.\d+)?\s(million|billion)\b|' + $alone + '(\d{1,3}(?:\.\d{1,3})?)\sthousand\b(?!\s(?:million|billion|trillion))', {
    param($m)
    if ($m.Groups[1].Success) {
      $value = [decimal]::Parse(($m.Groups[1].Value -replace ',', '') + $m.Groups[2].Value, $inv) / 1000
      if ($value -ge 1000) { return $m.Value }
      return [Math]::Round($value, 2, [MidpointRounding]::AwayFromZero).ToString('0.##', $inv) + $(if ($m.Groups[3].Value -ceq 'million') { ' billion' } else { ' trillion' })
    }
    if ($m.Groups[4].Success) { return ([decimal]::Parse($m.Groups[4].Value, $inv) * 1000).ToString('#,##0', $inv) }
    return $m.Value
  })
  return $out
}
