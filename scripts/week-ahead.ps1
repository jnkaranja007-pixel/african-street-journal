#Requires -Version 5.1
<#
.SYNOPSIS
  The week ahead: what our own stories say is scheduled across Africa in the next 14 days.
.DESCRIPTION
  Elections, central bank decisions, budget readings, court rulings and deadlines are
  reported days or weeks before they happen, inside stories readers have long scrolled
  past. This reads every story of the last 30 days for a dated line about the days to
  come ("The court will rule on 15 December", "Tinubu to sign state police bill on
  Tuesday") and lists them by day on /week-ahead/. Every entry is a sentence from one of
  our stories and links it, and that story names its sources, so no date here is ours
  alone.

  A date counts when it is written out (15 December, Dec. 15, December 15, 2026) and falls
  on or after the day the story was published and within the window. A bare weekday
  ("on Tuesday") counts only in a line that looks ahead ("to sign", "will", "is due",
  "set to"), read from the story's publication day, so "signed on Tuesday" is never sent
  into next week. Stories more than 30 days old are not read: a date reported that long
  ago may have moved.
#>

$script:WeekMonths = @{ January = 1; February = 2; March = 3; April = 4; May = 5; June = 6; July = 7; August = 8; September = 9; October = 10; November = 11; December = 12
  Jan = 1; Feb = 2; Mar = 3; Apr = 4; Jun = 6; Jul = 7; Aug = 8; Sep = 9; Sept = 9; Oct = 10; Nov = 11; Dec = 12 }
$script:WeekMonthRx = '(January|February|March|April|May|June|July|August|September|October|November|December|Jan|Feb|Mar|Apr|Jun|Jul|Aug|Sept|Sep|Oct|Nov|Dec)'
$script:WeekDayNames = @{ Monday = 1; Tuesday = 2; Wednesday = 3; Thursday = 4; Friday = 5; Saturday = 6; Sunday = 0 }
# A line that looks ahead, for reading a bare weekday. In a headline, "X to sign" is the
# future; in a sentence it takes a plain word for it. "from", "next" and "resumes" were
# tried and let in past events ("eased to 236,413 from 236,454 on Wednesday").
$script:WeekAheadRx = '(?i)\b(will|shall|is to|are to|set to|due to|is due|are due|expected to|scheduled|plans? to)\b'
$script:WeekHeadAheadRx = '^[^.]*\bto\s+[a-z]+'
# A line that looks back, for a date that is the story's own day: "died in Belgium on
# Thursday, 24 December" and "the outlet published the list on 24 December" were listed as
# events to come (24 Dec 2026). "is closed" and "are held" are about now, so they stay.
$script:WeekNowRx = [regex]'(?i)\b(?:is|are|be|being)\s+(?:\w+ly\s+)?\w+(?:ed|en|ld)\b'
$script:WeekPastRx = [regex]'(?i)\b(?:\w{2,}ed|dies|was|were|had|won|held|took|met|began|left|fell|gave|made|went|came|ran|shot|struck|hit|told|sent|rose|found|became|beat|lost|got|saw|kept|brought|signs off)\b'
# First match wins, so "the Assembly will vote on the finance bill" is a budget.
$script:WeekKinds = @(
  @{ label = 'Central bank'; rx = '(?i)\b(central bank|reserve bank|monetary policy|policy rate|key rate|repo rate|lending rate|benchmark rate|interest rates?|rate decision|BCEAO|BEAC)\b' },
  @{ label = 'Budget'; rx = '(?i)\b(budget|finance bill|appropriation)\b' },
  @{ label = 'Election'; rx = '(?i)\b(elections?|electoral|polls|referendum|run-?off|ballot)\b' },
  @{ label = 'Court'; rx = '(?i)(?<!-)\b(court|ruling|judgment|judgement|verdict|trial|tribunal)\b' },
  @{ label = 'Parliament'; rx = '(?i)\b(parliament|national assembly|senate|lawmakers|(?-i:MPs))\b' }
)

# Patterns are built once: the reader runs over every sentence of a month of stories.
$script:WeekDateRxs = @(
  [regex]::new("\b(?<d>\d{1,2})(?:st|nd|rd|th)?\s*(?:-|\u2013|to|and)\s*\d{1,2}(?:st|nd|rd|th)?\s+$($script:WeekMonthRx)\.?(?:,?\s+(?<y>20\d\d))?\b"),
  [regex]::new("\b(?<d>\d{1,2})(?:st|nd|rd|th)?\s+$($script:WeekMonthRx)\.?(?:,?\s+(?<y>20\d\d))?\b"),
  [regex]::new("\b$($script:WeekMonthRx)\.?\s+(?<d>\d{1,2})(?:st|nd|rd|th)?(?:,?\s+(?<y>20\d\d))?\b")
)
# A sentence with no month and no weekday in it holds no date: most are skipped on this alone.
$script:WeekQuickRx = [regex]::new("\b($($script:WeekMonthRx)|Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)\b")

function Get-WeekSentences([string]$Text) {
  $out = [System.Collections.Generic.List[string]]::new()
  foreach ($s in [regex]::Split($Text, '(?<=[.!?])\s+(?=[A-Z0-9"\u2018\u201c])')) { if ($s.Trim()) { $out.Add($s) } }
  return $out
}

# Every future date written in one sentence, read from the day the story was published.
# The end of a range ("from 25 November to 10 December", "8 to 10 December", "runs until
# 9 December") is the close of something already under way, not an event, and is left
# out; a court that "adjourned until 8 December" is kept. A bare weekday counts only in
# a line that plainly looks ahead and gives no date of its own, so "rejected the appeal
# on Tuesday, 1 December" is never sent into next week.
function Get-WeekDates([string]$Sentence, [datetime]$Published, [switch]$Headline) {
  $found = [System.Collections.Generic.List[datetime]]::new()
  $mon = $script:WeekMonthRx
  $adjourned = $Sentence -match '(?i)\b(adjourn\w*|postpon\w*|defer\w*|remand\w*|stood down)\b'
  $calledOff = $Sentence -match '(?i)\b(postpon\w*|delayed|cancel\w*|called off|scrapped|suspended|had been (?:scheduled|due|set|expected|planned)|(?:was|were) originally)\b'
  $wd = '(?:(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday),?\s+)?'
  foreach ($rx in $script:WeekDateRxs) {
    foreach ($m in $rx.Matches($Sentence)) {
      $before = $Sentence.Substring([Math]::Max(0, $m.Index - 30), [Math]::Min(30, $m.Index))
      if ($before -match "(\d{1,2}(?:st|nd|rd|th)?|$mon\.?)\s*(?:-|\u2013|to|through|and)\s*$wd$") { continue }
      if (-not $adjourned -and $before -match "(?i)\b(through|until|till|ending|ends)\s*$wd$") { continue }
      # "the 8-9 December meeting was delayed" is off; "postponed the case to 10 December" is a new date.
      if ($calledOff -and $before -notmatch "(?i)\b(to|until|till|for)\s*$wd$") { continue }
      # "took effect on January 6, 1986" is history, not the 6th of next month.
      if ($Sentence.Substring($m.Index + $m.Length) -match '^,?\s+1\d{3}\b') { continue }
      # "estimates reported by allAfrica on 24 December" is the day of the report.
      if ($before -match "(?i)\b(reported|published|said|announced|stated|issued)\b[^,;.]{0,24}\bon\s+$wd$") { continue }
      # "30 to 04 December" is a range written wrong; there is no telling which day.
      if ($m.Value -match '^(\d{1,2})\D+(\d{1,2})\D' -and [int]$Matches[2] -lt [int]$Matches[1]) { continue }
      $mn = $script:WeekMonths[$m.Groups[1].Value]
      if (-not $mn) { continue }
      $day = [int]$m.Groups['d'].Value
      if ($day -lt 1 -or $day -gt 31) { continue }
      $year = if ($m.Groups['y'].Success) { [int]$m.Groups['y'].Value } else { $Published.Year }
      try { $dt = [datetime]::new($year, $mn, $day) } catch { continue }
      # "15 January" in a December story is next year's, unless the line counts from it to a
      # day just gone: "2,553 crashes from 1 January to 15 November" (27 Dec 2026).
      if (-not $m.Groups['y'].Success -and $dt -lt $Published.Date.AddDays(-60)) {
        $rest = $Sentence.Substring($m.Index + $m.Length)
        if ($before -match "(?i)\bsince\s+$wd$") { continue }
        if ($rest -match "^\s*(?:-|\u2013|to|and|until|through)\s+$wd(?:(\d{1,2})(?:st|nd|rd|th)?\s+$mon\b|$mon\.?\s+(\d{1,2})\b)") {
          $endMonth = $script:WeekMonths[$(if ($Matches[2]) { $Matches[2] } else { $Matches[3] })]
          $endDay = [int]$(if ($Matches[1]) { $Matches[1] } else { $Matches[4] })
          # A count for the year ends a little before the story; "4 to 7 January" does not.
          $endOn = $null
          try { $endOn = [datetime]::new($Published.Year, $endMonth, $endDay) } catch { continue }
          if ($endOn -le $Published.Date -and $endOn -gt $Published.Date.AddDays(-100)) { continue }
        }
        $dt = $dt.AddYears(1)
      }
      if ($dt -eq $Published.Date -and $before -notmatch "(?i)\bfrom\s+$wd$") {
        $past = $Sentence.Substring(0, $m.Index)
        if ($past -notmatch $script:WeekAheadRx -and $script:WeekPastRx.IsMatch($script:WeekNowRx.Replace($past, ''))) { continue }
      }
      $found.Add($dt)
    }
  }
  $ahead = ($Sentence -match $script:WeekAheadRx) -or ($Headline -and $Sentence -match $script:WeekHeadAheadRx)
  if ($ahead) {
    foreach ($m in [regex]::Matches($Sentence, "\b(?:on|by|this|next)\s+(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)\b(?!,?\s+(?:\d|$mon))")) {
      # The future word has to come first, and "said on Wednesday" is the day it was said.
      $lead = $Sentence.Substring(0, $m.Index)
      if (-not $Headline -and $lead -notmatch $script:WeekAheadRx) { continue }
      if ($lead -match '(?i)\b(said|says|told|announced|reported|stated|confirmed|added|wrote|posted)\b[^,;.]{0,40}$') { continue }
      if ($calledOff) { continue }
      $want = $script:WeekDayNames[$m.Groups[1].Value]
      $diff = ($want - [int]$Published.DayOfWeek + 7) % 7
      if ($m.Value.StartsWith('next') -and $diff -eq 0) { $diff = 7 }
      $found.Add($Published.Date.AddDays($diff))
    }
  }
  return $found
}

# The line as the page prints it. It leads the entry, so it is kept short, and it always
# still says the date: a long sentence ends at the first clause after the date. Where the date
# comes late, the line runs on to it: a line that began in the middle of a sentence ("...
# wristband before entering the concerts") read as a mistake (27 Dec 2026). Only a very long
# sentence still starts near its date.
function Get-WeekLine([string]$Text, [datetime]$Date) {
  $t = $Text.Trim()
  if ($t.Length -le 180) { return $t }
  $names = @($script:WeekMonths.Keys | Where-Object { $script:WeekMonths[$_] -eq $Date.Month }) -join '|'
  $at = [regex]::Match($t, "\b(?:0?$($Date.Day)(?:st|nd|rd|th)?\b.{0,14}?\b(?:$names)|(?:$names)\.?\s+0?$($Date.Day))\b\.?(?:,?\s+20\d\d)?")
  if (-not $at.Success) { $at = [regex]::Match($t, "\b$($Date.DayOfWeek)\b") }
  if (-not $at.Success) { return $t.Substring(0, 177).TrimEnd() + '...' }
  $end = $at.Index + $at.Length
  if ($end -le 180) {
    foreach ($m in [regex]::Matches($t.Substring($end), '(;|,)\s')) {
      $cut = $end + $m.Index
      if ($cut -lt 60) { continue }
      if ($cut -gt 200) { break }
      return $t.Substring(0, $cut).TrimEnd() + $(if ($m.Groups[1].Value -eq ';') { '.' } else { ' ...' })
    }
    if ($end -gt 175) { return $t.Substring(0, $end) + ' ...' }
    return ($t.Substring(0, 177) -replace '\s+\S*$', '') + ' ...'
  }
  if ($t.Length -le 300) { return $t }
  if ($end -le 280) { return $t.Substring(0, $end).TrimEnd('.') + ' ...' }
  $tail = $t.Substring($end)
  $stop = [regex]::Match($tail, '[;,.]\s|\.$')
  $last = if ($stop.Success -and $stop.Index -lt 60) { $end + $stop.Index } else { $end }
  $first = [Math]::Max(0, $last - 150)
  $lead = $t.Substring($first, $last - $first) -replace '^\S*\s+', ''
  # The date above may have taken the full stop with it ("27 December.").
  return '... ' + $lead.TrimEnd('.') + $(if ($last -lt $t.Length - 1) { ' ...' } else { '.' })
}

$script:WeekOffRx = '(?i)\b(postpone[sd]?|delay(?:s|ed)|cancel(?:s|led|ed)|calls? off|called off|scraps?|scrapped|suspend(?:s|ed))\b'
$script:WeekHeadSkip = @('africa', 'african', 'with', 'from', 'over', 'after', 'into', 'says', 'said', 'will', 'this', 'that', 'their', 'than', 'more')
function Get-WeekHeadWords([string]$Headline) {
  return @([regex]::Matches($Headline.ToLowerInvariant(), '[a-z]{4,}') | ForEach-Object { $_.Value } | Where-Object { $script:WeekHeadSkip -notcontains $_ -and $_ -notmatch $script:WeekOffRx } | Select-Object -Unique)
}

# Entries for the days from $Today to $Today + $Days - 1, newest story first for each
# event. $Pages: records with code, slug, country, brief (headline, dek, paragraphs,
# published).
function Get-WeekAhead($Pages, [datetime]$Today, [int]$Days = 14, [string]$BaseUrl) {
  $inv = [Globalization.CultureInfo]::InvariantCulture
  $end = $Today.Date.AddDays($Days)
  $oldest = $Today.Date.AddDays(-30)
  $entries = [System.Collections.Generic.List[object]]::new()
  $offs = [System.Collections.Generic.List[object]]::new()
  foreach ($p in $Pages) {
    $b = $p.brief
    $pubText = [string](Get-IsoInstant $b.published)
    if (-not $pubText) { continue }
    try { $pub = [DateTimeOffset]::Parse($pubText, $inv).UtcDateTime } catch { continue }
    if ($pub -lt $oldest) { continue }
    if ([string]$b.headline -match $script:WeekOffRx) { $offs.Add(@{ code = $p.code; published = $pub; words = (Get-WeekHeadWords ([string]$b.headline)) }) }
    if (-not $script:WeekQuickRx.IsMatch("$($b.headline) $($b.dek) $(@($b.paragraphs) -join ' ')")) { continue }
    $lines = [System.Collections.Generic.List[object]]::new()
    $lines.Add(@{ text = [string]$b.headline; head = $true })
    foreach ($s in (Get-WeekSentences ([string]$b.dek))) { $lines.Add(@{ text = $s; head = $false }) }
    foreach ($para in @($b.paragraphs)) { foreach ($s in (Get-WeekSentences ([string]$para))) { $lines.Add(@{ text = $s; head = $false }) } }
    # One entry per story: the date in its headline when there is one (the story is
    # about that day), otherwise the first upcoming date in its text. A story that lists
    # a programme ("Tuesday at Seke, Wednesday at Epworth") would otherwise fill a week.
    $pick = $null
    foreach ($ln in $lines) {
      if (-not $script:WeekQuickRx.IsMatch($ln.text)) { continue }
      foreach ($dt in (Get-WeekDates $ln.text $pub -Headline:$ln.head)) {
        if ($dt -lt $Today.Date -or $dt -ge $end -or $dt -lt $pub.Date) { continue }
        if (-not $pick -or ($ln.head -and -not $pick.head) -or ($ln.head -eq $pick.head -and $dt -lt $pick.dt)) { $pick = @{ dt = $dt; ln = $ln; head = $ln.head } }
      }
      if ($pick -and $pick.head) { break }
    }
    if (-not $pick) { continue }
    # The story that calls it off is not an event, unless its headline gives the new date.
    if ([string]$b.headline -match $script:WeekOffRx -and -not $pick.head) { continue }
    $ln = $pick.ln; $dt = $pick.dt
    $kind = ''
    foreach ($kd in $script:WeekKinds) { if ("$($b.headline) $($ln.text)" -match $kd.rx) { $kind = $kd.label; break } }
    $text = Get-WeekLine $ln.text $dt
    $entries.Add([pscustomobject]@{ day = $dt.ToString('yyyy-MM-dd', $inv); date = $dt; code = $p.code; country = $p.country; kind = $kind
      headline = [string]$b.headline; line = $(if ($ln.head) { '' } else { $text }); url = "$BaseUrl/$($p.code)/$($p.slug)/"
      published = $pub; head = (Get-WeekHeadWords ([string]$b.headline)); words = @(([regex]::Matches("$($b.headline) $text".ToLowerInvariant(), '[a-z]{4,}') | ForEach-Object { $_.Value }) | Select-Object -Unique) })
  }
  # One event reported by several stories: the same day and country, and most of the
  # words of the shorter line in common. The newest report stays.
  $kept = [System.Collections.Generic.List[object]]::new()
  foreach ($e in @($entries | Sort-Object -Property @{ Expression = { $_.published }; Descending = $true })) {
    $dup = $false
    foreach ($k in $kept) {
      if ($k.day -ne $e.day -or $k.code -ne $e.code) { continue }
      $a = @($e.words); $c = @($k.words)
      if (-not $a.Count -or -not $c.Count) { continue }
      $common = @($a | Where-Object { $c -contains $_ }).Count
      if ($common / [Math]::Min($a.Count, $c.Count) -ge 0.5) { $dup = $true; break }
    }
    # A later story says the event was postponed or called off ("Tripoli summit on
    # Africa-Turkey ties reportedly postponed"): two headline words in common, same country.
    foreach ($o in $offs) {
      if ($dup -or $o.code -ne $e.code -or $o.published -le $e.published) { continue }
      $cn = "$($e.country)".ToLowerInvariant()
      if (@($e.head | Where-Object { $o.words -contains $_ -and -not $cn.Contains($_.Substring(0, [Math]::Min(5, $_.Length))) }).Count -ge 2) { $dup = $true }
    }
    if (-not $dup) { $kept.Add($e) }
  }
  return @($kept | Sort-Object -Property @{ Expression = { $_.day } }, @{ Expression = { $_.country } })
}
