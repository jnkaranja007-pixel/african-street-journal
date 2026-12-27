# Elections across Africa (27 Dec 2026).
#
#   /elections/      every national vote with a date, who set it, our newest story about it,
#                    and the votes that are due but have no date yet
#   "Next vote"      the line on a country's /<cc>/ page
#   /week-ahead/     a line under the day a country votes
#
# Dot-sourced after holiday-pages.ps1, whose dates and words it uses. The votes are
# data/elections.json, kept by hand: no open list says who set each date, so a person or the
# night shift opens the source, and "checked" says when that was last done. A vote leaves the
# page by itself the day after it was held. The page's own words are in data/guides.json.

# { votes = dated votes in order; due = votes without a date; words; checked }
function Read-Elections([string]$Root) {
  $file = Read-GuideJson (Join-Path $Root 'data/elections.json')
  if (-not $file) { return $null }
  $day = { param($S) [datetime]::ParseExact([string]$S, 'yyyy-MM-dd', $script:GUIDE_INV) }
  $votes = foreach ($v in $file.votes) {
    [pscustomobject]@{ cc = [string]$v.cc; day = (& $day $v.day); what = [string]$v.what; note = [string]$v.note; by = [string]$v.by; url = [string]$v.url }
  }
  return @{ votes = @($votes | Sort-Object day, cc); due = @($file.due); words = $file.words; checked = (& $day $file.checked) }
}
function Get-ElectionWord([string]$Key, $Elections) {
  if (-not $Key) { return '' }
  $w = $Elections.words.$Key
  if ($script:GUIDE_ED) { $said = [string]$w.([string]$script:GUIDE_ED.lang); if ($said) { return $said } }
  return [string]$w.en
}
function Get-NextVote([string]$Code, $Elections, [datetime]$Today) {
  return ($Elections.votes | Where-Object { $_.cc -eq $Code -and $_.day -ge $Today } | Select-Object -First 1)
}

# Our newest politics story from the country on how the vote is run: the commission, the
# rules, the lists, the courts. Never a party's appeal: the first try put "First lady urges
# voters to back" the president under Nigeria. The address is in English in every edition,
# so one list of words finds the story in all of them.
$script:ELECTION_SLUG = '(^|-)(electoral|elections?-(commissions?|commissioners?|laws?|bills?|rules|timetable|calendar|dates?|observers?|bod(y|ies)|authority|officials|fees|technology|security|registration|petitions?|logistics|cases|funding)|voters?-regist\w*|voting-(equipment|plans|procedures)|polling|ballots?|referendum|inec|iebc|ceni|elecam)(-|$)'
$script:ELECTION_CAMPAIGN = '(^|-)(backs?|endorses?|re-election|rally|rallies|woos?|vows?)(-|$)'
function Get-ElectionStory([string]$Code, $Stories, [datetime]$Today) {
  $since = $Today.AddDays(-30).ToString('yyyy-MM-dd', $script:GUIDE_INV)
  $hits = foreach ($s in $Stories) {
    if ($s.code -ne $Code -or ($s.topic -and $s.topic -ne 'Politics') -or $s.slug -notmatch $script:ELECTION_SLUG -or $s.slug -match $script:ELECTION_CAMPAIGN) { continue }
    if ([string]::CompareOrdinal([string]$s.published, $since) -ge 0) { $s }
  }
  return ($hits | Sort-Object -Property @{ Expression = { [string]$_.published }; Descending = $true } | Select-Object -First 1)
}

# The line under a day on /week-ahead/, in the shape of the public holidays line.
function Get-VoteDayLine($Elections, [datetime]$Day, $Names, [string]$BaseUrl) {
  $links = foreach ($v in @($Elections.votes | Where-Object { $_.day -eq $Day })) {
    $said = Esc ([string]$Names[$v.cc])
    "<a data-cc=""$($v.cc)"" data-country=""$said"" href=""$BaseUrl/elections/"">$said ($(Esc (Get-ElectionWord $v.what $Elections)))</a>"
  }
  if (-not $links) { return '' }
  return "<p class=""wa-hol""><b>Election</b> $($links -join '')</p>"
}

$script:ELECTION_CSS = '<style>.gd .el b{font-weight:600}.gd .el td a{padding:5px 0;margin:-5px 0}.gd .el tbody th{white-space:nowrap}.gd .el td>a:first-child{margin-inline-end:8px;font-weight:600}.gd .el small{margin-top:4px}.gd .el small a{display:inline;padding:0;margin:0}.gd .el .el-news{font-size:15px}.gd .el .el-news a{color:var(--c-e8e6e3);text-decoration:underline;text-decoration-color:var(--c-66bb6a);text-underline-offset:3px}</style>'

function Write-ElectionPage($Elections, $W, $Stories) {
  $today = (Get-Date).ToUniversalTime().Date
  $base = Get-GuideBase
  $votes = @($Elections.votes | Where-Object { $_.day -ge $today -and $info[$_.cc] })
  $year = $(if ($votes.Count) { $votes[0].day.Year } else { $today.Year })
  $b = New-Object System.Text.StringBuilder
  [void]$b.Append($script:ELECTION_CSS)
  $told = @{}
  # The vote, what is chosen, a line of context, our newest story, and who set the date.
  $cell = {
    param($V, [bool]$News)
    $out = "<a href=""$base/$($V.cc)/"">$(Esc $info[$V.cc].name)</a>$(Esc (Get-ElectionWord $V.what $Elections))"
    if ($V.note) { $out += "<small>$(Esc (Get-ElectionWord $V.note $Elections))</small>" }
    if ($News -and -not $told[$V.cc]) {
      $told[$V.cc] = $true
      $s = Get-ElectionStory $V.cc $Stories $today
      if ($s) { $out += "<small class=""el-news""><a href=""$base/$($s.code)/$($s.slug)/"">$(Esc $s.headline)</a></small>" }
    }
    $out + "<small>$(Esc $W.esource)$($W.colon) <a href=""$(Esc $V.url)"" rel=""noopener"">$(Esc $V.by)</a></small>"
  }
  if ($votes.Count) {
    $n = $votes[0]
    $when = "$(Get-HolidayWeekday $n.day $W) $(Format-HolidayDates $n.day $n.day $W)"
    [void]$b.Append("<p>$(Esc $W.enext)$($W.colon) <b>$(Esc $info[$n.cc].name)</b>$($W.comma)$(Esc $when).</p>")
    $rows = foreach ($v in $votes) {
      $date = "$(Format-HolidayDates $v.day $v.day $W)$(if ($v.day.Year -ne $year) { " $($v.day.Year)" })"
      "<tr><th scope=""row"">$(Esc $date)<small>$(Esc (Get-HolidayWeekday $v.day $W))</small></th><td>$(& $cell $v $true)</td></tr>"
    }
    $head = "<th scope=""col"">$(Esc $W.hdate)</th><th scope=""col"">$(Esc $W.evote)</th>"
    [void]$b.Append("<div class=""el"">$(Get-GuideColumnsStart $votes.Count $head '112px minmax(0,1fr)')<tbody>$($rows -join '')</tbody></table></div>")
  }
  $due = @($Elections.due | Where-Object { $info[$_.cc] } | Sort-Object { [string]$info[$_.cc].name })
  if ($due.Count) {
    $rows = foreach ($v in $due) { "<tr><td>$(& $cell $v (-not $told[$v.cc]))</td></tr>" }
    [void]$b.Append("<h2>$(Esc $W.enodate)</h2><div class=""el"">$(Get-GuideColumnsStart $due.Count "<th scope=""col"">$(Esc $W.evote)</th>" 'minmax(0,1fr)')<tbody>$($rows -join '')</tbody></table></div>")
  }
  $seen = "$(Format-HolidayDates $Elections.checked $Elections.checked $W) $($Elections.checked.Year)"
  [void]$b.Append("<p class=""gd-note"">$(Esc (Join-GuideText $W.echecked @{ day = $seen }))</p>")
  Write-GuidePage 'elections' (Join-GuideText $W.et @{ y = $year }) (Join-GuideText $W.ed @{ y = $year }) ([string]$W.eh) $b.ToString() @()
  return $votes.Count
}
