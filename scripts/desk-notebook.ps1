# The desk's notebook: what a night editor would remember while reading a story.
#
# The why line was the weakest part of the paper every night of December 2026 (2.0 of 5):
# the desk saw one article, so the line could only tell that article again. On 29 Dec it
# said of Botswana's copper exports what the first sentence had just said. The paper knew
# more. It had reported on 16 December that Sierra Leone's census had reached 89% when it
# wrote that the count was paused, and did not say so. Of that day's 249 stories, 128 had
# an earlier one on the same subject.
#
# The notebook hands the standards editor up to two of the paper's own earlier reports from
# the same country, and up to two official figures on the story's subject with their year.
# It is used for the why line, where every figure is checked against it and one that comes
# from it must carry its date (Get-NotebookIssue), and to see a story the paper has already
# told (Get-NotebookTold). No model call.

$script:NOTEBOOK_DAYS = 35
# How rare the shared words must be, and how many: read over the 29 Dec 2026 edition.
$script:NOTEBOOK_MIN_WORDS = 3
$script:NOTEBOOK_MIN_SCORE = 10.0
$script:NOTEBOOK_STOP = @{}
foreach ($w in ('after from with over into says said will that this than have been more against their about president government minister ministry country national state people report reports million billion percent december november october january february first year years week weeks month months days former public local under before while amid face faces call calls plan plans near also would could between across most many other where when which they were since until during through including three four five seven eight nine opens sets police court new two' -split ' ')) {
  $script:NOTEBOOK_STOP[$w] = $true
}

# The words that say what a story is about: four letters or more, without accents, cut to
# six so that "remittance" meets "remittances".
function Get-NotebookWords([string]$Text) {
  $plain = [regex]::Replace($Text.Normalize([Text.NormalizationForm]::FormD), '\p{Mn}', '').ToLowerInvariant()
  $out = @{}
  foreach ($m in [regex]::Matches($plain, '\p{L}{4,}')) {
    if ($script:NOTEBOOK_STOP.ContainsKey($m.Value)) { continue }
    $out[$m.Value.Substring(0, [Math]::Min(6, $m.Value.Length))] = $true
  }
  return $out
}

# Country, id, headline and dek of every story in one archived edition. Read as text:
# parsing a month of editions as JSON takes minutes on some machines.
function Get-ArchiveNotes([string]$Raw) {
  $cc = ''
  foreach ($m in [regex]::Matches($Raw, '"([a-z]{2})"\s*:\s*[\[{]|"articleId"\s*:\s*"([0-9a-f]{20})"\s*,\s*"headline"\s*:\s*"((?:[^"\\]|\\.)*)"\s*,\s*"dek"\s*:\s*"((?:[^"\\]|\\.)*)"')) {
    if ($m.Groups[1].Success) { $cc = $m.Groups[1].Value; continue }
    if (-not $cc) { continue }
    $texts = foreach ($g in 3, 4) { $t = $m.Groups[$g].Value; if ($t.Contains('\')) { [regex]::Unescape($t) } else { $t } }
    [pscustomobject]@{ code = $cc; id = $m.Groups[2].Value; headline = [string]$texts[0]; dek = [string]$texts[1] }
  }
}

# $Today is the day the edition is for: nothing of that day or later is "earlier".
function Import-DeskNotebook([string]$Root, [datetime]$Today, [int]$Days = $script:NOTEBOOK_DAYS) {
  $inv = [Globalization.CultureInfo]::InvariantCulture
  $book = @{ Earlier = @{}; Spread = @{}; Facts = $null; Stories = 0; Today = $Today.Date }
  $seen = @{}
  for ($back = 1; $back -le $Days; $back++) {
    $day = $Today.Date.AddDays(-$back)
    $file = Join-Path $Root ('data/archive/' + $day.ToString('yyyy-MM-dd', $inv) + '.js')
    if (-not (Test-Path -LiteralPath $file)) { continue }
    foreach ($s in @(Get-ArchiveNotes ([IO.File]::ReadAllText($file, [Text.Encoding]::UTF8)))) {
      if ($seen.ContainsKey($s.id)) { continue }
      $seen[$s.id] = $true
      if (-not $book.Earlier.ContainsKey($s.code)) { $book.Earlier[$s.code] = New-Object System.Collections.Generic.List[object]; $book.Spread[$s.code] = @{} }
      $words = Get-NotebookWords ($s.headline + ' ' + $s.dek)
      foreach ($w in $words.Keys) { $book.Spread[$s.code][$w] = 1 + [int]$book.Spread[$s.code][$w] }
      $book.Earlier[$s.code].Add([pscustomobject]@{ Id = $s.id; Day = $day; Headline = $s.headline; Dek = $s.dek; Words = $words })
      $book.Stories++
    }
  }
  $facts = Join-Path $Root 'data/country-facts.js'
  if (Test-Path -LiteralPath $facts) {
    $m = [regex]::Match([IO.File]::ReadAllText($facts, [Text.Encoding]::UTF8), 'ASJ_COUNTRY_FACTS\s*=\s*(\{[\s\S]*\})')
    if ($m.Success) { $book.Facts = ($m.Groups[1].Value | ConvertFrom-Json).countries }
  }
  return $book
}

# A word in more of the country's stories than this says nothing about the subject.
function Get-NotebookCommon($Book, [string]$Code) { return 0.08 * [double]$Book.Earlier[$Code].Count + 1.0 }

# The paper's own earlier reports on the subject, closest first: take it as @(...).
function Get-NotebookEarlier($Book, [string]$Code, $Story, [int]$Max = 2) {
  if (-not $Book -or -not $Book.Earlier.ContainsKey($Code)) { return @() }
  $mine = Get-NotebookWords ([string]$Story.headline + ' ' + [string]$Story.dek)
  $all = $Book.Earlier[$Code]
  $spread = $Book.Spread[$Code]
  $common = Get-NotebookCommon $Book $Code
  $found = foreach ($old in $all) {
    if ([string]$Story.articleId -and $old.Id -eq [string]$Story.articleId) { continue }
    $score = 0.0
    $shared = 0
    foreach ($w in $mine.Keys) {
      if (-not $old.Words.ContainsKey($w) -or [int]$spread[$w] -gt $common) { continue }
      $score += [Math]::Log([double]$all.Count / [double]$spread[$w])
      $shared++
    }
    if ($shared -ge $script:NOTEBOOK_MIN_WORDS -and $score -ge $script:NOTEBOOK_MIN_SCORE) { [pscustomobject]@{ Score = $score; Note = $old } }
  }
  return @($found | Sort-Object @{ Expression = { $_.Score }; Descending = $true } | Select-Object -First $Max | ForEach-Object { $_.Note })
}

# What the story is about, and the World Bank figure that sizes it. Unemployment is left
# out: its modelled rate (0.4% in Niger) tells a reader the opposite of what is so.
$script:NOTEBOOK_FIGURES = @(
  @{ rx = '\b(?:farm\w*|crops?|maize|rice|cassava|wheat|cocoa|coffee|cotton|harvest\w*|fertili[sz]er\w*|irrigat\w*|livestock|cattle|herders?|agricultur\w*)\b'; ind = @('agJobs', 'agShare'); say = 'farming employed {0}% of workers and made {1}% of GDP' }
  @{ rx = '\b(?:remittances?|diaspora|money transfers?)\b'; ind = @('remitUsd', 'remitGdp'); say = 'remittances brought in {0}, {1}% of GDP' }
  @{ rx = '\b(?:inflation|cost of living|consumer prices|food prices|fuel prices?|petrol prices?|bread prices?)\b'; ind = @('inflation'); say = 'consumer prices rose {0}% over the year' }
  @{ rx = '\b(?:debt|bonds?|eurobonds?|creditors?|imf|repayments?|borrow\w*)\b'; ind = @('extDebt'); say = 'external debt was {0}% of national income' }
  @{ rx = '\b(?:exports?|exporters?|trade (?:deficit|surplus|balance)|customs|tariffs?)\b'; ind = @('exports'); say = 'exports of goods and services made {0}% of GDP' }
  @{ rx = '\b(?:electricity|power (?:cuts?|plants?|supply|grid|station)|blackouts?|outages?|solar|hydropower|megawatts?|mw)\b'; ind = @('electricity'); say = '{0}% of people had electricity' }
  @{ rx = '\b(?:internet|broadband|mobile money|telecom\w*|starlink|digital services?|e-government|5g|4g)\b'; ind = @('internet'); say = '{0}% of people used the internet' }
  @{ rx = '\b(?:gdp|economic growth|economy|budget|finance (?:bill|law|act)|growth forecast)\b'; ind = @('growth'); say = 'the economy grew {0}%' }
  @{ rx = '\b(?:foreign (?:direct )?invest\w*|fdi)\b'; ind = @('fdi'); say = 'foreign direct investment came to {0}' }
)
function Get-NotebookFigures($Book, [string]$Code, $Story, [int]$Max = 2) {
  if (-not $Book -or -not $Book.Facts -or -not $Book.Facts.$Code -or -not $Book.Facts.$Code.wb) { return @() }
  $wb = $Book.Facts.$Code.wb
  $inv = [Globalization.CultureInfo]::InvariantCulture
  $text = [string]$Story.headline + ' ' + [string]$Story.dek
  $out = New-Object System.Collections.Generic.List[object]
  foreach ($f in $script:NOTEBOOK_FIGURES) {
    if ($out.Count -ge $Max) { break }
    if (-not [regex]::IsMatch($text, $f.rx, 'IgnoreCase')) { continue }
    $year = 0
    $say = [string]$f.say
    $ok = $true
    for ($n = 0; $n -lt @($f.ind).Count; $n++) {
      $cell = $wb.($f.ind[$n])
      if (-not $cell -or $null -eq $cell.v -or -not $cell.y) { $ok = $false; break }
      $v = [double]$cell.v
      if ($year -and $year -ne [int]$cell.y) { $ok = $false; break }
      $year = [int]$cell.y
      $shown = if ($f.ind[$n] -notin 'remitUsd', 'fdi') { [Math]::Round($v, 1).ToString('0.#', $inv) }
      elseif ([Math]::Abs($v) -ge 1e9) { '$' + [Math]::Round($v / 1e9, 1).ToString('0.#', $inv) + ' billion' }
      else { '$' + [Math]::Round($v / 1e6, 0).ToString('0', $inv) + ' million' }
      # A fall reads badly in "grew -0.7%", and money that left is not money that came.
      if ($v -lt 0) { if ($f.ind[$n] -eq 'growth') { $say = 'the economy shrank {0}%'; $shown = $shown.TrimStart('-') } else { $ok = $false; break } }
      $say = $say.Replace('{' + $n + '}', $shown)
    }
    if ($ok) { $out.Add([pscustomobject]@{ Year = $year; Say = $say }) }
  }
  return $out.ToArray()
}

# The notebook for one story, as the editor reads it; '' when there is nothing to offer.
function Get-NotebookText($Book, [string]$Code, $Story) {
  $inv = [Globalization.CultureInfo]::InvariantCulture
  $lines = New-Object System.Collections.Generic.List[string]
  foreach ($n in @(Get-NotebookEarlier $Book $Code $Story)) { $lines.Add('- This paper, ' + $n.Day.ToString('d MMMM yyyy', $inv) + ': ' + $n.Headline.TrimEnd('.') + '. ' + $n.Dek) }
  foreach ($f in @(Get-NotebookFigures $Book $Code $Story)) { $lines.Add('- World Bank, ' + $f.Year + ': ' + $f.Say + '.') }
  return ($lines.ToArray() -join "`n")
}

# The packet's facts that the headline, the dek and the first paragraph leave out: up to
# $Max sentences with a figure or a dated day the reader has not met yet. Of 30 lines the
# independent judge graded on 29 Dec 2026, the twelve it failed shared 55% or more of their
# words with those three in eight cases, and the eighteen it passed in one: the stake was
# further down, or past the part of the packet the editor reads. Figures are compared, not
# words, so a packet in French or Arabic serves an English story.
$script:NOTE_FURNITURE = '(?i)\b(?:for more|continue reading|read more|also read|read also|subscribe|sign up|newsletter|click here|follow us|copyright|all rights reserved|lire aussi|leia tamb)\b|:\s*\d{1,2}\s\p{L}{3,9}\s20\d\d\s*:|\bweather (?:tomorrow|today)\b'
$script:NOTE_LABEL_FIGURES = '\b\d{1,3}[ -]year[ -]olds?\b|\b(?:aged|\u00E2g\u00E9e?s? de)\s\d{1,3}\b|\b(?:n\s?[\u00B0\u00BA]|no\.?|num\u00E9ro|number|act|law|loi|lei|article|articles|artigo|section|decree|d\u00E9cret|decreto)\s?\d[\d./-]*(?:\s(?:et|and|e|of)\s\d+)*|\b\d+\s(?:of|de)\s(?:19|20)\d\d\b'
function Get-NotebookFresh($Story, [string]$PacketText, [int]$Max = 3) {
  # "87 951" and "87,951" are one figure.
  $figures = { param([string]$t) @([regex]::Matches(($t -replace '(?<=\d)\s(?=\d{3}(?!\d))', ''), '\d[\d.,]*\d|\d') | ForEach-Object { $_.Value -replace '[.,]', '' }) }
  $told = @{}
  foreach ($f in (& $figures ([string]$Story.headline + ' ' + [string]$Story.dek + ' ' + [string](@($Story.paragraphs)[0])))) { $told[$f] = $true }
  $out = New-Object System.Collections.Generic.List[string]
  $seen = @{}
  $flat = [regex]::Replace($PacketText, '\s+', ' ')
  foreach ($s in [regex]::Split($flat, '(?<=[.!?\u061F])\s+(?=[\p{Lu}\p{Lo}\d"\u00AB\u201C])')) {
    $line = $s.Trim()
    if ($line.Length -lt 40 -or $line.Length -gt 260) { continue }
    # Page furniture: another headline run together with its date, a call to subscribe.
    if ($line -match $script:NOTE_FURNITURE) { continue }
    # A year on its own dates the story, an age describes a person, and a law or an
    # article has a number, not an amount: none of them is a stake.
    $plain = [regex]::Replace($line, $script:NOTE_LABEL_FIGURES, ' ', 'IgnoreCase')
    $new = @(& $figures $plain | Where-Object { -not $told.ContainsKey($_) -and $_ -notmatch '^(?:19|20)\d\d$' -and ($_.Length -ge 2 -or $plain -match ('(?<!\d)' + $_ + '\s?(?:%|\p{L}{3,})')) })
    if (-not $new.Count -or $seen.ContainsKey($line)) { continue }
    $seen[$line] = $true
    foreach ($f in $new) { $told[$f] = $true }
    $out.Add('- ' + $line)
    if ($out.Count -ge $Max) { break }
  }
  return ($out.ToArray() -join "`n")
}

# The earlier report that may already have told this very story, or $null. Over 25 November
# to 29 December 2026 the paper told about 30 stories twice with nothing new in them ("IMF
# releases $27.6 million to Gambia after six reviews" on the 20th and the 24th): another
# outlet had it days later, and the desk only knew its own addresses. Words alone cannot
# tell a repeat from the next step of the same matter, so this only names the candidate:
# the story goes when the editor, who reads both, says so too.
$script:NOTEBOOK_TOLD_DAYS = 14
$script:NOTEBOOK_TOLD_SHARE = 0.5
# How much of the shorter text the longer one shares, leaving out the words much of the
# country's page uses (its own name, its capital).
function Get-NotebookShare($Mine, $Theirs, $Spread, [double]$Common) {
  $left = @($Mine.Keys | Where-Object { [int]$Spread[$_] -le $Common })
  $right = @($Theirs.Keys | Where-Object { [int]$Spread[$_] -le $Common })
  $few = [Math]::Min([int]$left.Count, [int]$right.Count)
  if ($few -lt 1) { return 0.0 }
  $shared = @($left | Where-Object { $Theirs.ContainsKey($_) }).Count
  return [double]$shared / [double]$few
}
function Get-NotebookTold($Book, [string]$Code, $Story, [datetime]$Today) {
  $head = Get-NotebookWords ([string]$Story.headline)
  $all = Get-NotebookWords ([string]$Story.headline + ' ' + [string]$Story.dek)
  $best = $null
  $most = 0.0
  if (-not $Book -or -not $Book.Earlier.ContainsKey($Code)) { return $null }
  $spread = $Book.Spread[$Code]
  $common = Get-NotebookCommon $Book $Code
  # Only what the editor was shown: it can only confirm a report it has read.
  foreach ($n in @(Get-NotebookEarlier $Book $Code $Story)) {
    if (($Today.Date - $n.Day.Date).TotalDays -gt $script:NOTEBOOK_TOLD_DAYS) { continue }
    $share = ((Get-NotebookShare $head (Get-NotebookWords $n.Headline) $spread $common) + (Get-NotebookShare $all $n.Words $spread $common)) / 2.0
    if ($share -ge $script:NOTEBOOK_TOLD_SHARE -and $share -gt $most) { $best = $n; $most = $share }
  }
  return $best
}

# '' when a why line that leans on the notebook says when: the day of the earlier report, or
# the World Bank and the year. $Bare is the list of figures the source itself does not have.
function Get-NotebookIssue([string]$Line, [string]$Notes, $Bare) {
  if (-not $Notes -or -not @($Bare | Where-Object { $_ }).Count) { return '' }
  foreach ($m in [regex]::Matches($Notes, '(?m)^- This paper, (\d{1,2}) (\p{L}+) \d{4}:')) {
    $d = $m.Groups[1].Value; $mo = $m.Groups[2].Value
    if ([regex]::IsMatch($Line, "\b(?:$d $mo|$mo $d)\b", 'IgnoreCase')) { return '' }
  }
  foreach ($m in [regex]::Matches($Notes, '(?m)^- World Bank, (\d{4}):')) {
    if ($Line -match 'World Bank' -and $Line -match ('\b' + $m.Groups[1].Value + '\b')) { return '' }
  }
  return 'a figure from the notebook without its date'
}
