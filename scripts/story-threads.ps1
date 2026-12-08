#Requires -Version 5.1
<#
.SYNOPSIS
  "The story so far": the earlier and later stories on the same subject from one country.
.DESCRIPTION
  A reader who lands on one story from a WhatsApp share sees only that day's step: in
  Dec 2026 the desk had 52 stories on the Gambia election and four on Nigeria's state
  police bill, and no page linked the others. Each story page now lists the stories on
  the same subject, oldest first, and an older page points to the newest one.

  Two stories are on the same subject when their headlines and summaries share names and
  phrases that are rare in that country's stories: "state police bill" links four
  Nigerian stories, while "Tinubu" alone, which half of Nigeria's stories carry, does not.
  Each country's stories are scored against each other only (the same words mean other
  things elsewhere), through an index of terms, so a run compares a few candidates per
  story rather than every pair.

  Records passed in need: key ("cc/slug"), code, headline, dek, day ("yyyy-MM-dd").
#>

$script:ThreadStop = @{}
foreach ($w in ('a an the and or but of in on at to for from by with as into over under after before about against amid ' +
    'is are was were be been being has have had will would can could may might must shall should do does did not no ' +
    'its it this that these those their there they them he she his her who whom which what when where why how than then ' +
    'new says said say tells told calls call called asks asked plans plan set sets get gets got make makes made take takes ' +
    'more most less least first last next per cent percent year years month months week weeks day days today yesterday ' +
    'million billion trillion thousand hundred one two three four five six seven eight nine ten ' +
    'up down out off back also just only still now while during since until between across through ' +
    'monday tuesday wednesday thursday friday saturday sunday ' +
    'january february march april may june july august september october november december ' +
    'government govt country national state minister president officials official people report reports ' +
    'african africa news us usd').Split(' ')) { if ($w) { $script:ThreadStop[$w] = $true } }

# The words of a headline and summary worth matching on, with the pairs of neighbouring
# ones ("police bill"). Each word carries how it was written: capitalised mid-sentence
# ("High Court", "Adama Barrow"), in lower case, or at a sentence start, so the index can
# tell names from words. Names say who acts, not what the story is about, so a shared
# name alone never makes two stories one subject. Words naming
# the country itself are skipped: every story of the country shares them.
# Words before $HeadEnd (the headline) also go into $Head, so one pass serves both.
function Get-ThreadTerms([string]$Text, $Skip, [int]$HeadEnd = -1, $Head = $null) {
  $terms = @{}
  $prev = ''; $start = $true
  foreach ($m in [regex]::Matches($Text, "[A-Za-z0-9\u00c0-\u024f'-]+|[.:?!;]")) {
    $raw = $m.Value
    if ($raw.Length -eq 1 -and '.:?!;'.Contains($raw)) { $start = $true; $prev = ''; continue }
    $w = $raw.ToLowerInvariant().Trim("'-")
    if ($w.EndsWith("'s")) { $w = $w.Substring(0, $w.Length - 2) }
    # 1: capitalised mid-sentence (a name), -1: lower case (a word), 0: at a sentence start.
    $cap = if ($start) { 0 } elseif ([char]::IsUpper($raw[0])) { 1 } else { -1 }
    $start = $false
    if ($w.Length -lt 3 -or $script:ThreadStop.ContainsKey($w) -or $Skip.ContainsKey($w) -or $w -match '^\d+$') { $prev = ''; continue }
    $terms[$w] = [int]$terms[$w] + $cap
    if ($prev) { $terms["$prev $w"] = 0 }
    if ($m.Index -lt $HeadEnd) { $Head[$w] = 0; if ($prev) { $Head["$prev $w"] = 0 } }
    $prev = $w
  }
  return $terms
}

# Term tables are read with get_Keys(): a story with the word "keys" in it would otherwise
# hand back that entry in place of the list of terms.
function New-StoryThreadIndex($Records, $CountryWords) {
  $byCode = @{}
  foreach ($r in $Records) {
    if (-not $r.key -or -not $r.headline) { continue }
    if (-not $byCode.ContainsKey($r.code)) { $byCode[$r.code] = [System.Collections.Generic.List[object]]::new() }
    $byCode[$r.code].Add($r)
  }
  $index = @{ docs = @{}; post = @{}; n = @{}; names = @{} }
  foreach ($code in $byCode.Keys) {
    $skip = @{}
    foreach ($w in @($CountryWords[$code])) { if ($w) { foreach ($p in ([string]$w).ToLowerInvariant().Split(' ')) { if ($p) { $skip[$p] = $true } } } }
    $votes = @{}
    $post = @{}
    foreach ($r in $byCode[$code]) {
      $head = @{}
      $t = Get-ThreadTerms ("$($r.headline). $($r.dek)") $skip ([string]$r.headline).Length $head
      $index.docs[$r.key] = @{ r = $r; terms = $t; head = $head }
      foreach ($k in $t.get_Keys()) {
        if (-not $k.Contains(' ')) { $votes[$k] = [int]$votes[$k] + $t[$k] }
        if (-not $post.ContainsKey($k)) { $post[$k] = [System.Collections.Generic.List[string]]::new() }
        $post[$k].Add($r.key)
      }
    }
    $index.post[$code] = $post
    # A word is a name when the country's stories capitalise it mid-sentence more often than not
    # ("Hawks" opening a headline is still the police unit).
    $names = @{}
    foreach ($k in $votes.get_Keys()) { if ($votes[$k] -gt 0) { $names[$k] = $true } }
    $index.names[$code] = $names
    # Each story's own weight: what all its matchable terms add up to, so a pair can be
    # judged on the share of each story they have in common.
    $n = [double]$byCode[$code].Count
    $maxDf = [Math]::Max(3, [int]($n / 12))
    foreach ($r in $byCode[$code]) {
      $self = 0.0
      foreach ($k in $index.docs[$r.key].terms.get_Keys()) {
        $df = $post[$k].Count
        if ($df -ge 2 -and $df -le $maxDf) { $self += [Math]::Log($n / $df) * $(if ($k.Contains(' ')) { 1.5 } else { 1.0 }) }
      }
      $index.docs[$r.key].self = $self
    }
    $index.n[$code] = $byCode[$code].Count
  }
  return $index
}

# The stories on the same subject as $Key, oldest first, at most $Max; $null when none.
# Two stories are one subject when they share a phrase that is not a name and that few of
# the country's stories carry ("police bill"), or at least three things, one of them not a
# name, two of them not names, whose rarity adds up ("observers", "monitor", "deploys").
# A phrase counts once: its words are not counted again on their own.
function Get-StoryThread($Index, [string]$Key, [int]$Max = 6, [double]$MinShare = 0.2, [switch]$Detail) {
  $doc = $Index.docs[$Key]
  if (-not $doc) { return $null }
  $code = $doc.r.code
  $post = $Index.post[$code]
  $names = $Index.names[$code]
  $n = [double]$Index.n[$code]
  if ($n -lt 3) { return $null }
  # A term in more than one story in twelve says little about the subject.
  $maxDf = [Math]::Max(3, [int]($n / 12))
  $rareDf = [Math]::Max(4, [int]($n / 30))
  $score = @{}; $matched = @{}
  foreach ($t in $doc.terms.get_Keys()) {
    $list = $post[$t]
    $df = $list.Count
    if ($df -lt 2 -or $df -gt $maxDf) { continue }
    $w = [Math]::Log($n / $df) * $(if ($t.Contains(' ')) { 1.5 } else { 1.0 })
    foreach ($other in $list) {
      if ($other -eq $Key) { continue }
      $score[$other] = [double]$score[$other] + $w
      if (-not $matched.ContainsKey($other)) { $matched[$other] = [System.Collections.Generic.List[string]]::new() }
      $matched[$other].Add($t)
    }
  }
  $hits = [System.Collections.Generic.List[object]]::new()
  foreach ($other in $matched.Keys) {
    $m = $matched[$other]
    $inPhrase = @{}
    foreach ($t in $m) { if ($t.Contains(' ')) { foreach ($p in $t.Split(' ')) { $inPhrase[$p] = $true } } }
    $concepts = 0; $plain = 0; $rarePhrase = $false; $inHeads = $false
    $otherHead = $Index.docs[$other].head
    foreach ($t in $m) {
      $isPhrase = $t.Contains(' ')
      if (-not $isPhrase -and $inPhrase.ContainsKey($t)) { continue }
      $concepts++
      $isName = $true
      foreach ($p in $t.Split(' ')) { if (-not $names.ContainsKey($p)) { $isName = $false } }
      if (-not $isName) {
        $plain++
        if ($doc.head.ContainsKey($t) -and $otherHead.ContainsKey($t)) { $inHeads = $true }
        if ($isPhrase -and $post[$t].Count -le $rareDf) { $rarePhrase = $true }
      }
    }
    # Both headlines must carry one of the shared words: a summary's aside ("Egyptians aged
    # 60 and over") is no subject.
    if (-not $inHeads) { continue }
    if (-not ($rarePhrase -or ($concepts -ge 3 -and $plain -ge 2 -and $score[$other] -ge 12.0))) { continue }
    # And what they share is a fair part of the shorter story, not one phrase in a long one.
    $share = $score[$other] / [Math]::Max(1.0, [Math]::Min([double]$doc.self, [double]$Index.docs[$other].self))
    if ($share -lt $MinShare) { continue }
    $hits.Add([pscustomobject]@{ r = $Index.docs[$other].r; score = $score[$other]; share = $share; why = ($m -join ';') })
  }
  if (-not $hits.Count) { return $null }
  if ($Detail) { return @($hits | Sort-Object score -Descending) }
  # The closest ones, then in the order they happened. Each comes with its score and share
  # (r, score, share), so a caller can pick out the strongest.
  $keep = @($hits | Sort-Object -Property @{ Expression = { $_.score }; Descending = $true } | Select-Object -First $Max)
  return @($keep | Sort-Object -Property @{ Expression = { $_.r.day } }, @{ Expression = { $_.r.key } })
}
