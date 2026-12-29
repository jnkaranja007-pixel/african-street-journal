# The desk's notebook: what the paper has already reported, so that it does not tell a story
# twice. Over 25 November to 29 December 2026 about 30 stories ran again with nothing new in
# them ("IMF releases $27.6 million to Gambia after six reviews" on the 20th and the 24th):
# another outlet had it days later, and the desk only knew its own addresses.
#
# Get-NotebookTold finds the earlier report that reads like the story in hand. Words alone
# cannot tell a repeat from the next step of the same matter, so it only names a candidate:
# the standards editor reads both, and the story goes when it says so too. No model call of
# its own; the few stories with a candidate cost the editor a line more to read.
#
# Tried and left out (29 Dec 2026): handing the editor two earlier reports and two World Bank
# figures for every why line, and then the packet's figures the story had not used. The
# independent judge gave the why lines 2.3 and 2.5 of 5, against 2.7 with neither.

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
  $book = @{ Earlier = @{}; Spread = @{}; Stories = 0; Today = $Today.Date }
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

# One earlier report, as the editor reads it.
function Get-NotebookText($Note) {
  if (-not $Note) { return '' }
  return $Note.Day.ToString('d MMMM yyyy', [Globalization.CultureInfo]::InvariantCulture) + ': ' + $Note.Headline.TrimEnd('.') + '. ' + $Note.Dek
}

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
  foreach ($n in @(Get-NotebookEarlier $Book $Code $Story)) {
    if (($Today.Date - $n.Day.Date).TotalDays -gt $script:NOTEBOOK_TOLD_DAYS) { continue }
    $share = ((Get-NotebookShare $head (Get-NotebookWords $n.Headline) $spread $common) + (Get-NotebookShare $all $n.Words $spread $common)) / 2.0
    if ($share -ge $script:NOTEBOOK_TOLD_SHARE -and $share -gt $most) { $best = $n; $most = $share }
  }
  return $best
}
