#Requires -Version 5.1
<#
.SYNOPSIS
  Guard the crawlable country pages: dates must be ISO-8601 and pages must exist for
  every country that has stories.
.DESCRIPTION
  On 28 August every country page shipped "dateModified":"08/28/2026". schema.org
  requires ISO-8601, so Google discarded the field, and the same string was printed to
  readers as "updated 08/28/2026" - a US ordering on a pan-African paper, ambiguous on
  every day before the 13th of a month.

  The cause was ConvertFrom-Json under pwsh returning [datetime] where PowerShell 5.1
  returns a string, and the page builder taking Substring(0,10) of the culture-dependent
  rendering. It could not reproduce locally, which is exactly why it needs a test that
  feeds the [datetime] shape in deliberately rather than whatever this shell happens to
  produce.
.PARAMETER UnitOnly
  Run the normalisation tests and skip the checks on built pages. The desk's pre-flight
  step uses this: before a run, the pages on disk are the previous edition's, already
  checked when they were built, and a new page check would fail every run until the
  pages were next rebuilt - which that failing run would never get to do. The check
  after the build step runs everything.
#>
param([switch]$UnitOnly)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'story-shape.ps1')

$fail = 0
function Check([string]$label, [bool]$ok, [string]$detail) {
  if ($ok) { Write-Host "  PASS  $label" -ForegroundColor Green }
  else { Write-Host "  FAIL  $label - $detail" -ForegroundColor Red; $script:fail++ }
}

Write-Host '[static-pages] date normalisation'

# The shape pwsh hands the builder. This is the case that broke production; asserting
# on the local shell's own output would have passed while CI shipped US dates.
$d = Get-IsoDay ([datetime]::Parse('2026-08-28T17:56:13Z'))
Check 'a [datetime] normalises to ISO' ($d -eq '2026-08-28') "got '$d'"

$s = Get-IsoDay '2026-08-28T17:56:13+00:00'
Check 'an ISO string normalises to ISO' ($s -eq '2026-08-28') "got '$s'"

$o = Get-IsoDay ([DateTimeOffset]::Parse('2026-08-28T17:56:13+03:00'))
Check 'a DateTimeOffset normalises to ISO' ($o -eq '2026-08-28') "got '$o'"

Check 'null yields empty, not a crash' ((Get-IsoDay $null) -eq '') 'expected empty string'
Check 'unparseable yields empty' ((Get-IsoDay 'not a date') -eq '') 'expected empty string'

# A US-format stamp must never survive normalisation, whatever the runner's culture.
$us = Get-IsoDay '08/28/2026 17:56:13'
Check 'a US-format stamp is rejected, not passed through' ($us -eq '') "got '$us'"

Write-Host '[static-pages] a headline corrected in the archive'
$arch = @(Get-ArchiveAddresses '{"byCountry": {"cd": [{"articleId":"4486ccae909392bc0a77","headline":"Patients flee \"clinics\" in South Kivu","dek":"x"}], "ke":[{"articleId": "aaaaaabbbbbbbbbbbbbb", "headline": "Nairobi\u2019s day"}]}}')
Check 'both stories are read, each with its country' ($arch.Count -eq 2 -and $arch[0].code -eq 'cd' -and $arch[1].code -eq 'ke') "got $($arch.Count)"
Check 'with the address its headline gives' ($arch[0].slug -eq 'patients-flee-clinics-in-south-kivu-4486cc' -and $arch[1].slug -eq 'nairobi-s-day-aaaaaa') "got $($arch[0].slug), $($arch[1].slug)"

Write-Host '[static-pages] people in each country'
if (-not (Get-Command Get-CountryPeople -ErrorAction SilentlyContinue)) { . (Join-Path $PSScriptRoot 'about-page.ps1') }
$peopleRoot = Split-Path -Parent $PSScriptRoot
$people = Get-CountryPeople $peopleRoot ([datetime]'2026-07-01')
Check 'all 55 countries have a count' ($people.Count -eq 55 -and -not @($people.Values | Where-Object { $_ -lt 90000 }).Count) "got $($people.Count)"
$bankText = [regex]::Match([IO.File]::ReadAllText((Join-Path $peopleRoot 'data/app-core.js')), '"tz":\{"gdp".*?"pop":(\d+),"popYear":(\d+)').Groups
Check 'the count is the World Bank one the app shows' ([Math]::Abs($people['tz'] / [double]$bankText[1].Value - 1) -lt 0.12) "tz $($people['tz'])"

Write-Host '[static-pages] dates of the week ahead'

if (-not (Get-Command Get-WeekDates -ErrorAction SilentlyContinue)) { . (Join-Path $PSScriptRoot 'week-ahead.ps1') }
$filed = [datetime]'2026-12-20'
foreach ($wk in @(
    @('Namibia recorded 2,553 crashes from 1 January to 15 November.', ''),
    @('The council retrieved 220 bodies between January 7 and October 8.', ''),
    @('The registry published that number between 1 January and 30 November.', ''),
    @('Schools have been shut since 5 January.', ''),
    @('Committees are scheduled to meet from 4 January to 7 January.', '2027-01-04'),
    @('Candidates can register from 4 January to 2 February.', '2027-01-04'),
    @('The ban runs from 28 December to 3 January.', '2026-12-28'),
    @('FIBA Africa is due to announce the host on 5 January.', '2027-01-05'))) {
  $got = @(Get-WeekDates $wk[0] $filed | ForEach-Object { $_.ToString('yyyy-MM-dd') }) -join ','
  Check "'$($wk[0])'" ($got -eq $wk[1]) "got '$got'"
}

Write-Host '[static-pages] Listen on a translated story'
foreach ($lf in Get-ChildItem (Join-Path $root 'data\i18n') -Filter '*.json') {
  $li = [IO.File]::ReadAllText($lf.FullName, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $lacks = @('Listen', 'Pause', 'Resume', 'Stop', 'Listen to this story', 'Pause reading', 'Resume reading', 'Reading aloud' | Where-Object { -not $li.app.$_ -and -not $li.signals.$_ })
  Check "$($lf.BaseName) has the player's words" (-not $lacks.Count) ($lacks -join ', ')
}

Write-Host '[static-pages] exchange rates, planting months and the country file (country-guides.ps1)'
. (Join-Path $PSScriptRoot 'page-files.ps1')
. (Join-Path $PSScriptRoot 'country-guides.ps1')
. (Join-Path $PSScriptRoot 'holiday-pages.ps1')
$gw = (Read-GuideJson (Join-Path $root 'data/guides.json')).en
$gm = Read-GuideJson (Join-Path $root 'data/currencies.json')
$gfx = '{"days":["2026-11-24","2026-12-17","2026-12-24"],"rates":{"AAA":[100,110,99],"BBB":[2,2,2],"CCC":[null,0,null]}}' | ConvertFrom-Json
$ga = Get-GuideRate $gfx 'AAA'
Check 'a rate is the newest saved day, with its week and month' ($ga.now -eq 99 -and $ga.day -eq '2026-12-24' -and [Math]::Abs($ga.week + 10) -lt 0.01 -and [Math]::Abs($ga.month + 1) -lt 0.01) "$($ga.now) $($ga.day) $($ga.week) $($ga.month)"
Check 'the list gives what a currency is worth, so a dearer dollar is a minus as on Markets' ([Math]::Abs((Get-GuideWorth 25) + 20) -lt 0.001 -and (Get-GuideWorth -10) -gt 0 -and (Get-GuideWorth 0) -eq 0) "$(Get-GuideWorth 25) $(Get-GuideWorth -10)"
Check 'a currency with no saved rate has no page rather than a zero' ($null -eq (Get-GuideRate $gfx 'CCC')) ''
Check 'big, middle and small rates read plainly' ((Format-GuideRate 1395.7) -eq '1,396' -and (Format-GuideRate 129.956) -eq '129.96' -and (Format-GuideRate 0.00769485) -eq '0.00769') "$(Format-GuideRate 1395.7) $(Format-GuideRate 129.956) $(Format-GuideRate 0.00769485)"
Check 'planting months join up, and run on over the new year' ((Format-GuideMonths @(3, 4, 10) $gw) -eq 'March to April and October' -and (Format-GuideMonths @(1, 11, 12) $gw) -eq 'November to January' -and (Format-GuideMonths (1..12) $gw) -eq 'all year') "$(Format-GuideMonths @(3, 4, 10) $gw) / $(Format-GuideMonths @(1, 11, 12) $gw)"
Check 'a list of crops keeps one capital' ((Get-GuideCropList @('Maize', 'Palm oil', 'Yams') $gw) -ceq 'Maize, palm oil and yams') (Get-GuideCropList @('Maize', 'Palm oil', 'Yams') $gw)
$gcc = @($gm.PSObject.Properties | ForEach-Object { $_.Value.cc } | ForEach-Object { [string]$_ })
Check 'every one of the 55 countries has exactly one currency' ($gcc.Count -eq 55 -and @($gcc | Sort-Object -Unique).Count -eq 55) "$($gcc.Count) countries, $(@($gcc | Sort-Object -Unique).Count) different"
$gnb = Read-GuideJson (Join-Path $root 'data/neighbours.json')
$gnbBad = @($gcc | Where-Object { $x = @($gnb.$_); -not $x.Count -or @($x | Where-Object { $gcc -notcontains $_ }).Count })
Check 'every country has its neighbours, and Kenya has Tanzania and Uganda' ($gnbBad.Count -eq 0 -and @($gnb.ke) -contains 'tz' -and @($gnb.ke) -contains 'ug') ($gnbBad -join ', ')
$gfacts = Read-GuideFacts $root
$gold = (Get-Date).ToUniversalTime().Year - 3
Check 'no figure more than three years old is shown as a fact about today' (-not @($gfacts.Values | ForEach-Object { $_.wb.Values } | Where-Object { $_.y -lt $gold }).Count) ''

# Public holidays (holiday-pages.ps1): two days of Eid are one entry, a day off given for a
# weekend holiday counts towards a long weekend, a day the moon decides does not.
$hd = { param([string]$D) [datetime]::ParseExact($D, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
$hx = @{ w = @(6, 0); d = @(
  [pscustomobject]@{ day = (& $hd '2027-01-01'); name = 'New Year'; moon = $false; off = $null },
  [pscustomobject]@{ day = (& $hd '2027-03-09'); name = 'Eid'; moon = $true; off = $null }, [pscustomobject]@{ day = (& $hd '2027-03-10'); name = 'Eid'; moon = $true; off = $null },
  [pscustomobject]@{ day = (& $hd '2027-05-16'); name = 'Moon Monday'; moon = $true; off = (& $hd '2027-05-17') },
  [pscustomobject]@{ day = (& $hd '2027-12-12'); name = 'Republic'; moon = $false; off = (& $hd '2027-12-13') }) }
$gw = (Read-GuideJson (Join-Path $root 'data/guides.json')).en
$he = @(Get-HolidayEntries $hx.d)
Check 'days of one holiday in a row are one entry' ($he.Count -eq 4 -and (Format-HolidayDates $he[1].from $he[1].to $gw) -eq "9$([char]0x2013)10 March") "$($he.Count) entries"
$hl = @(Get-LongWeekends $hx 2027)
Check 'long weekends: the Friday and the Monday off count, the moon does not' ($hl.Count -eq 2 -and $hl[0].n -eq 3 -and $hl[1].n -eq 3 -and $hl[1].to -eq (& $hd '2027-12-13')) "$($hl.Count): $(@($hl | ForEach-Object { $_.from.ToString('d MMM') }) -join ', ')"
Check 'the next holiday is today''s until the day is over' ((Get-NextHoliday $hx (& $hd '2027-03-10')).name -eq 'Eid' -and (Get-NextHoliday $hx (& $hd '2027-03-11')).name -eq 'Moon Monday' -and (Get-NextHoliday $hx (& $hd '2027-12-13')).from -eq (& $hd '2027-12-13')) ''
$hol = Read-Holidays $root
$hbad = @($gcc | Where-Object { -not $hol.days[$_] -or $hol.days[$_].d.Count -lt 10 })
Check 'all 55 countries have their public holidays' ($hbad.Count -eq 0) ($hbad -join ', ')
$hn = @($hol.days.Values | ForEach-Object { $_.d } | ForEach-Object { $_.name } | Sort-Object -Unique)
$hgone = @($hn | Where-Object { $x = $hol.names.$_; -not $x -or @('fr', 'pt', 'sw', 'ar' | Where-Object { -not $x.$_ }).Count })
Check "$($hn.Count) holiday names, almost all of them in the other languages" ($hgone.Count -le 5) ($hgone -join ', ')
if (-not (Get-Command Esc -ErrorAction SilentlyContinue)) { function Esc([string]$Text) { return [Net.WebUtility]::HtmlEncode($Text) } }
# The week ahead page: a few countries by name, more than eight by number, none at all as nothing.
$hoNames = @{}; foreach ($k in $hol.days.Keys) { $hoNames[$k] = [string]$k }
# The monthly refresh keeps only this year and next in data/holidays.json (on 1 Jan 2027 the
# fixed 28 December 2026 fell out and failed every desk run), so the days are taken from the
# file: New Year of its first year, and the first day Botswana is off with few others.
$hoYear = @($hol.days['bw'].d | ForEach-Object { $_.day.Year } | Sort-Object)[0]
$hoFewDay = $null; $hoFew = @()
foreach ($hoR in @($hol.days['bw'].d)) {
  foreach ($hoD in @($hoR.day, $hoR.off)) {
    if ($null -eq $hoD -or $hoFewDay) { continue }
    $hoX = @(Get-HolidaysOnDay $hol $hoD)
    if ($hoX.Count -ge 2 -and $hoX.Count -le 8 -and $hoX.code -notcontains 'ke') { $hoFewDay = $hoD; $hoFew = $hoX }
  }
}
$hoNew = Get-HolidayDayLine (Get-HolidaysOnDay $hol (& $hd "$hoYear-01-01")) $hoNames 'https://x.test'
Check 'week ahead: who is off that day' ($hoFewDay -and $hoFew.code -contains 'bw' -and $hoFew.code -notcontains 'ke' -and $hoFew.Count -le 8 -and -not (Get-HolidayDayLine $hoFew $hoNames 'https://x.test').Contains(' hidden')) "$(if ($hoFewDay) { $hoFewDay.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) } else { 'no such day' }): $($hoFew.code -join ' ')"
Check 'week ahead: New Year is a number of countries, each still in the page' ($hoNew -match '>(\d+) countries</a>' -and [int]$Matches[1] -gt 40 -and [regex]::Matches($hoNew, 'data-cc="[a-z]{2}"').Count -eq [int]$Matches[1])
Check 'week ahead: a day nobody is off says nothing' ((Get-HolidayDayLine @() $hoNames 'https://x.test') -eq '')
$hics = Get-HolidayCalendar 'ke' $he $hol 'Public holidays, Kenya'
Check 'the calendar file: short lines, one event a holiday and one for its extra day' (-not @($hics -split "`r`n" | Where-Object { [Text.Encoding]::UTF8.GetByteCount($_) -gt 75 }).Count -and [regex]::Matches($hics, 'BEGIN:VEVENT').Count -eq 6 -and $hics.Contains('X-WR-CALNAME:Public holidays\, Kenya') -and $hics.EndsWith("END:VCALENDAR`r`n")) ''

# Elections (election-page.ps1): kept by hand, so every entry is held to the same shape.
. (Join-Path $PSScriptRoot 'election-page.ps1')
$el = Read-Elections $root
$elRaw = Read-GuideJson (Join-Path $root 'data/elections.json')
$elBad = @(foreach ($v in @($elRaw.votes) + @($elRaw.due)) {
    foreach ($k in @($v.what, $v.note | Where-Object { $_ })) { foreach ($l in 'en', 'fr', 'pt', 'sw', 'ar') { if (-not $elRaw.words.$k.$l) { "$($v.cc) $k $l" } } }
    if ($gcc -notcontains $v.cc -or -not $v.what -or -not $v.by -or $v.url -notmatch '^https://') { "$($v.cc) $($v.day)" }
  })
Check "$($el.votes.Count) elections: a country, a source and the words in five languages" ($el.votes.Count -gt 0 -and $elBad.Count -eq 0) ($elBad -join ', ')
$elx = @{ votes = @([pscustomobject]@{ cc = 'aa'; day = (& $hd '2027-01-16'); what = 'pres' }, [pscustomobject]@{ cc = 'aa'; day = (& $hd '2027-02-06'); what = 'parl' }); words = $elRaw.words }
Check 'the next vote is today''s until the day is over' ((Get-NextVote 'aa' $elx (& $hd '2027-01-16')).what -eq 'pres' -and (Get-NextVote 'aa' $elx (& $hd '2027-01-17')).what -eq 'parl' -and $null -eq (Get-NextVote 'aa' $elx (& $hd '2027-02-07'))) ''
$els = @(
  [pscustomobject]@{ code = 'aa'; slug = 'electoral-commission-names-the-day-1a2b3c'; headline = 'old'; topic = 'Politics'; published = '2027-01-02T08:00:00Z' },
  [pscustomobject]@{ code = 'aa'; slug = 'court-clears-election-timetable-2a2b3c'; headline = 'new'; topic = 'Politics'; published = '2027-01-09T08:00:00Z' },
  [pscustomobject]@{ code = 'aa'; slug = 'football-federation-sets-election-date-3a2b3c'; headline = 'sport'; topic = 'Sport'; published = '2027-01-10T08:00:00Z' },
  [pscustomobject]@{ code = 'aa'; slug = 'governor-backs-the-president-as-polling-nears-4a2b3c'; headline = 'campaign'; topic = 'Politics'; published = '2027-01-10T09:00:00Z' },
  [pscustomobject]@{ code = 'bb'; slug = 'electoral-commission-of-bb-meets-5a2b3c'; headline = 'abroad'; topic = 'Politics'; published = '2027-01-10T10:00:00Z' })
Check 'the story under a vote: the newest on how it is run, from the country, never a campaign' ((Get-ElectionStory 'aa' $els (& $hd '2027-01-11')).headline -eq 'new' -and $null -eq (Get-ElectionStory 'aa' $els (& $hd '2027-03-11'))) ''
$elLine = Get-VoteDayLine $elx (& $hd '2027-01-16') @{ aa = 'Aland' } 'https://x.test'
Check 'week ahead: the day a country votes says so, any other day nothing' ($elLine -match '<b>Election</b> <a data-cc="aa"[^>]*>Aland \(President\)</a>' -and (Get-VoteDayLine $elx (& $hd '2027-01-17') @{ aa = 'Aland' } 'https://x.test') -eq '') $elLine
# Not a failure: this also runs before the nightly edition, and an old list must not stop it.
$elAge = ((Get-Date).ToUniversalTime().Date - $el.checked).Days
if ($elAge -gt 31) { Write-Host "::warning::data/elections.json was last checked $elAge days ago: open each source and set ""checked""." }

# Planting months. FAO's zone data counts an irrigated plot like any other, so it had Mali's
# maize planted in February; FAO's own country brief wins for the crops it lists.
$calNow = Read-GuideJson (Join-Path $root 'data/crop-calendar.json')
$calBrief = Read-GuideJson (Join-Path $root 'data/crop-calendar-briefs.json')
$calBad = @(foreach ($c in $calBrief.countries.PSObject.Properties) {
    $facts = [IO.File]::ReadAllText((Join-Path $root "data/facts/$($c.Name).js"), [Text.Encoding]::UTF8)
    $shown = if ($facts -match '"cropCal":(\{.*\}),"staples"') { $Matches[1] | ConvertFrom-Json } else { $null }
    foreach ($g in @($c.Value.rows | Group-Object { [string]$_[0] })) {
      $have = $calNow.countries.($c.Name).($g.Name)
      foreach ($k in @(@('s', 2), @('h', 3))) {
        $may = @($g.Group | ForEach-Object { @($_[$k[1]]) } | ForEach-Object { [int]$_ })
        $extra = @(@($have.($k[0])) | Where-Object { $null -ne $_ -and $may -notcontains [int]$_ })
        if (-not $have -or $extra.Count) { "$($c.Name) $($g.Name) $($k[0]) $($extra -join ' ')" }
        if ($shown -and $shown.($g.Name) -and (@($shown.($g.Name).($k[0])) -join ' ') -ne (@($have.($k[0])) -join ' ')) { "$($c.Name) $($g.Name) page" }
      }
    }
  })
$calCount = @($calBrief.countries.PSObject.Properties).Count
Check "$calCount countries' planting months are the ones in their own FAO brief" ($calCount -ge 48 -and $calBad.Count -eq 0) (($calBad | Select-Object -First 6) -join ', ')
Check 'maize goes in with the rains: Mali in May to July, Cabo Verde in July and August' ((@($calNow.countries.ml.Maize.s) -join ' ') -eq '5 6 7' -and (@($calNow.countries.cv.Maize.s) -join ' ') -eq '7 8')

# The same pages in French, Portuguese, Swahili and Arabic (build-lang-pages.ps1).
$gall = Read-GuideJson (Join-Path $root 'data/guides.json')
# The figures at the top of a country file are English only, and so are their words.
$gEnglishOnly = @('glance', 'glancesrc', 'geco', 'gpeople', 'gmoney', 'gsells', 'gports', 'gair', 'gnet', 'gfarm', 'gplant', 'gfood', 'gcities', 'pricesup', 'pricesdown', 'grew', 'shrank', 'online', 'ports', 'gholiday', 'gvote')
$gCodes = @($gm.PSObject.Properties | ForEach-Object { $_.Name })
foreach ($l in 'fr', 'pt', 'sw', 'ar') {
  $lw = $gall.$l
  $gone = @($gall.en.PSObject.Properties | Where-Object { $gEnglishOnly -notcontains $_.Name -and -not $lw.PSObject.Properties[$_.Name] } | ForEach-Object { $_.Name })
  Check "$l has every word its rate and farming pages need" ($gone.Count -eq 0) ($gone -join ', ')
  $gone = @($gCodes | Where-Object { @($lw.money.$_).Count -lt 2 })
  Check "$l names all $($gCodes.Count) currencies, one and many" ($gone.Count -eq 0) ($gone -join ', ')
  # A place holder the sentence needs and the translation dropped would lose a figure.
  $lost = @(foreach ($p in $gall.en.PSObject.Properties) {
      if ($p.Value -isnot [string] -or $gEnglishOnly -contains $p.Name) { continue }
      foreach ($h in [regex]::Matches($p.Value, '\{(n|rate|x|m|y|p|day|pct|usd|market)\}')) { if (-not ([string]$lw.($p.Name)).Contains($h.Value)) { "$($p.Name) $($h.Value)" } }
    })
  Check "$l keeps every figure of the English sentences" ($lost.Count -eq 0) ($lost -join ', ')
  $sig = (Read-GuideJson (Join-Path $root "data/i18n/$l.json")).signals
  $lw | Add-Member -NotePropertyName sig -NotePropertyValue $sig -Force
}
$nb = [string][char]0xA0
Set-GuideEdition @{ lang = 'fr'; base = 'x'; rtl = $false } $gall.fr
Check 'French numbers read 1 234,5' ((Format-GuideNumber 1234.5 1) -eq "1${nb}234,5" -and (Format-GuideRate 613.05) -eq '613,05') (Format-GuideNumber 1234.5 1)
$gOne = Format-GuideBig 1.2e9 $gall.fr; $gTwo = Format-GuideBig 2e9 $gall.fr
Check 'French has 1,2 milliard but 2 milliards' ($gOne -match 'milliard$' -and $gTwo -match 'milliards$') "$gOne / $gTwo"
Set-GuideEdition @{ lang = 'sw'; base = 'x'; rtl = $false } $gall.sw
Check 'Swahili numbers read 1,234.5' ((Format-GuideNumber 1234.5 1) -eq '1,234.5') (Format-GuideNumber 1234.5 1)
Set-GuideEdition $null $gw
Check 'English is untouched by the editions' ((Format-GuideNumber 1234.5 1) -eq '1,234.5' -and (Format-GuideBig 2e9 $gw) -eq '2 billion') "$(Format-GuideNumber 1234.5 1) $(Format-GuideBig 2e9 $gw)"
# A food the World Food Programme adds shows its English name until it is translated.
$foods = @($gfacts.Values | ForEach-Object { $_.food.items } | Where-Object { $_ } | ForEach-Object { [string]$_.commodity } | Sort-Object -Unique)
foreach ($l in 'fr', 'pt', 'sw', 'ar') {
  $new = @($foods | Where-Object { $_ -and (Get-GuideWord $_ $gall.$l) -ceq $_ })
  if ($new.Count) { Write-Host "  ::warning::$l has no word for: $($new -join ', ')" }
}

# The sitemap keeps the date of a page that reads as before (28 Dec 2026).
Write-Host '[static-pages] a page that did not change is known as such'
$sameFile = Join-Path ([IO.Path]::GetTempPath()) ("asj-same-" + [Guid]::NewGuid().ToString('N') + '.html')
$sameKey = $sameFile.Replace('\', '/').ToLowerInvariant()
$said = @()
foreach ($text in '<link href="/s.css?v=224">Terms', '<link href="/s.css?v=225">Terms', '<link href="/s.css?v=225">New terms') { Write-PageHtml $sameFile $text; $said += [string]$script:PAGE_SAME[$sameKey] }
$kept = [IO.File]::ReadAllText($sameFile, [Text.Encoding]::UTF8)
[IO.File]::Delete($sameFile)
Check 'new: changed; a new version stamp only: the same; new words: changed' (($said -join ',') -eq 'False,True,False') ($said -join ',')
Check 'and it is written every time' ($kept -match 'New terms') $kept

Write-Host '[static-pages] pages are saved with short links (page-files.ps1)'
$plSite = 'https://africanstreetjournal.com'
$plWhole = "<link rel=""canonical"" href=""$plSite/ke/a/""><link rel=""alternate"" hreflang=""fr"" href=""$plSite/fr/ke/a/""><link rel=""alternate"" type=""application/rss+xml"" href=""$plSite/feed.xml""><meta property=""og:image"" content=""$plSite/og/ke.jpg""><link rel=""stylesheet"" href=""$plSite/static-pages.css?v=1""><link rel=""icon"" href=""$plSite/icon.svg"" type=""image/svg+xml""><script type=""application/ld+json"">{""url"":""$plSite/ke/a/""}</script><script src=""$plSite/share.js"" defer></script><a class=""x"" href=""$plSite/"">Home</a><a href=""$plSite/ke/a/"">$plSite/ke/a/</a><img alt=""A"" src=""$plSite/photos/a.jpg""><a href=""https://example.org/ke/"">Out</a><a href=""https://wa.me/?text=https%3A%2F%2Fafricanstreetjournal.com%2Fke%2Fa%2F"">Send</a><div data-url=""$plSite/ke/a/""></div>"
$plShort = Get-ShortLinks $plWhole
Check 'links, pictures, scripts, styles and icons are shortened' ($plShort.Contains('href="/static-pages.css?v=1"') -and $plShort.Contains('href="/icon.svg"') -and $plShort.Contains('src="/share.js"') -and $plShort.Contains('class="x" href="/">') -and $plShort.Contains('<a href="/ke/a/">' + $plSite + '/ke/a/</a>') -and $plShort.Contains('src="/photos/a.jpg"')) $plShort
Check 'what other sites and apps read stays whole' ($plShort.Contains("rel=""canonical"" href=""$plSite/ke/a/""") -and $plShort.Contains("hreflang=""fr"" href=""$plSite/") -and $plShort.Contains("rss+xml"" href=""$plSite/feed.xml") -and $plShort.Contains("content=""$plSite/og/ke.jpg") -and $plShort.Contains("{""url"":""$plSite/ke/a/") -and $plShort.Contains("data-url=""$plSite/ke/a/") -and $plShort.Contains('href="https://example.org/ke/"') -and $plShort.Contains('text=https%3A%2F%2Fafricanstreetjournal.com')) $plShort
Check 'read back, a page is what it was' ((Get-WholeLinks $plShort) -ceq $plWhole -and (Get-ShortLinks $plShort) -ceq $plShort -and (Get-WholeLinks '<script src="//cdn.example/x.js"></script>') -ceq '<script src="//cdn.example/x.js"></script>') (Get-WholeLinks $plShort)

Write-Host '[static-pages] the visitor count is loaded from one file'
$anFile = [IO.File]::ReadAllText((Join-Path $root 'data/analytics-config.js'), [Text.Encoding]::UTF8)
Check 'analytics-config.js brings the loader the pages call' ($anFile.Contains('window.asjAnalytics = window.asjAnalytics || function') -and $anFile.Contains("'asj-notrack'") -and $anFile.Contains('doNotTrack')) ''
$anOwn = @('build-static-pages.ps1', 'build-lang-pages.ps1' | Where-Object { $b = [IO.File]::ReadAllText((Join-Path $PSScriptRoot $_), [Text.Encoding]::UTF8); $b.Contains('function asjAnalytics') -or -not $b.Contains('onload="window.asjAnalytics&&asjAnalytics()"') })
Check 'no builder writes its own copy into every page' ($anOwn.Count -eq 0) ($anOwn -join ', ')

Write-Host '[static-pages] a story names its translations'
. (Join-Path $PSScriptRoot 'lang-menu.ps1')
$ri = Get-ReadInList $root
Check 'the languages of info-panel.js are read' ($ri.Count -eq 8) "$($ri.Count)"
$riOff = @()
foreach ($r in $ri) {
  $ij = [IO.File]::ReadAllText((Join-Path $root "data/i18n/$($r.code).json"), [Text.Encoding]::UTF8) | ConvertFrom-Json
  $sc = @($ij.scope | Where-Object { $_ })
  $seg = if ($ij.path) { [string]$ij.path } else { $r.code }
  if ($seg -ne $r.seg) { $riOff += "$($r.code) folder" }
  if ($sc.Count -and (($sc | Sort-Object) -join ',') -ne (($r.countries | Sort-Object) -join ',')) { $riOff += "$($r.code) countries" }
}
Check 'they agree with data/i18n on folders and countries' ($riOff.Count -eq 0) ($riOff -join ', ')
$riPages = { param([string[]]$P) $s = New-Object 'System.Collections.Generic.HashSet[string]'; foreach ($x in $P) { [void]$s.Add($x) }; , $s }
$riEd = @([pscustomobject]@{ code = 'fr'; pages = (& $riPages @('td/a', 'ke/b')) }, [pscustomobject]@{ code = 'ar'; pages = (& $riPages @('td/a')) }, [pscustomobject]@{ code = 'ha'; pages = (& $riPages @('ng/c')) })
$riTd = Get-ReadInLine $riEd $ri 'td/a' 'https://x'
Check 'a Chad story links its French and Arabic pages, and no Hausa one it lacks' ($riTd.StartsWith('<p class="meta asj-lang-note"><a href="https://x/fr/td/a/" lang="fr"') -and $riTd.Contains('dir="rtl"') -and $riTd.Contains('&larr;') -and -not $riTd.Contains('/ha/')) $riTd
Check 'a Kenyan story does not offer French' ((Get-ReadInLine $riEd $ri 'ke/b' 'https://x') -eq '') ''

Write-Host '[static-pages] pictures in a list'
$seen = New-Object 'System.Collections.Generic.HashSet[string]'
$fig = { param($src) "<figure class=""photo""><img src=""$src"" width=""960"" height=""540"" alt=""x"">" }
$own = & $fig 'https://thumb.wikimedia.org/wikipedia/commons/thumb/c/cf/Lumley.jpg/960px-Lumley.jpg'
$old = & $fig 'https://africanstreetjournal.com/photos/na-windhoek.jpg'
$got = Get-ListPhotoHtml $own $seen
Check 'a story''s own photo shows small' ($got.Contains('/330px-Lumley.jpg 330w') -and -not $got.Contains('960px')) $got
Check 'never twice in a list' ((Get-ListPhotoHtml $own $seen) -eq '') 'shown again'
$got = Get-ListPhotoHtml $old $seen
Check 'an older shared photo shows once' ($got.Contains('src="https://africanstreetjournal.com/photos/na-windhoek.jpg"') -and (Get-ListPhotoHtml $old $seen) -eq '') $got
Check 'a map never does' ((Get-ListPhotoHtml (& $fig 'https://africanstreetjournal.com/photos/map-na.jpg') $seen) -eq '') 'a map in a list'

Write-Host '[static-pages] published artefacts'

# Two-letter folders are countries, except the language editions (fr/ is the "path" of
# data/i18n/fr.json and is checked by its own builder). The folder is the file's "path",
# not its name: Somali is so.json but lives in soomaali/, and so/ stays Somalia.
$script:LANG_DIRS = @{}
foreach ($lf in @(Get-ChildItem -Path (Join-Path (Join-Path $root 'data') 'i18n') -Filter '*.json' -ErrorAction SilentlyContinue)) {
  $seg = $lf.BaseName
  try { $p = [string](([IO.File]::ReadAllText($lf.FullName, [Text.Encoding]::UTF8) | ConvertFrom-Json).path); if ($p) { $seg = $p } } catch {}
  $script:LANG_DIRS[$seg] = $true
}
function Test-LanguageDir([string]$Name) { return $script:LANG_DIRS.ContainsKey($Name) }
$pages = @(Get-ChildItem -Path $root -Directory |
  Where-Object { $_.Name -match '^[a-z]{2}$' -and -not (Test-LanguageDir $_.Name) } |
  ForEach-Object { Join-Path $_.FullName 'index.html' } |
  Where-Object { Test-Path $_ })

# The data block search engines read must stay valid JSON whatever a story holds.
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'build-static-pages.ps1'), [ref]$null, [ref]$null)
$def = $ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'JsonEsc' }, $true) | Select-Object -First 1
Invoke-Expression $def.Extent.Text
$odd = "a`tb`nc`"d\e<f$([char]7)g"
$back = $null; try { $back = ('{"x":"' + (JsonEsc $odd) + '"}' | ConvertFrom-Json).x } catch { }
Check 'a tab, a quote, a backslash and < survive the data block' ($back -eq "a b c`"d\e<f g") "got '$back'"

# "Open today's edition" under a story goes to the front page. It went to the story itself,
# a circle for every reader of an older page (28 Dec 2026).
$builder = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'build-static-pages.ps1'))
Check 'Open today''s edition goes to the front page' ($builder.Contains('href="$BaseUrl/">Open today''s edition') -and -not $builder.Contains('$BaseUrl/?story=')) ''

# Words show before the web font arrives: no hand-written page may wait for the font server
# (28 Dec 2026: 404.html waited for two of its style files). Links in <noscript> are the spare.
$siteRoot = Split-Path $PSScriptRoot -Parent
$waits = @(foreach ($f in '404.html', 'index.html', 'listen/index.html', 'markets/index.html', 'guess/index.html', 'scripts/build-static-pages.ps1', 'scripts/build-lang-pages.ps1') {
  $file = Join-Path $siteRoot $f
  if (-not (Test-Path $file)) { continue }
  $markup = [regex]::Replace([IO.File]::ReadAllText($file), '(?s)<noscript>.*?</noscript>', '')
  if ($markup -match '<link[^>]*rel="stylesheet"[^>]*fonts\.googleapis') { $f }
})
Check 'no page waits for the font server before it shows its words' ($waits.Count -eq 0) ($waits -join ', ')

if ($UnitOnly) {
  Write-Host '  SKIP  built pages (-UnitOnly: checked after the build step)' -ForegroundColor Yellow
} elseif ($pages.Count -eq 0) {
  Write-Host '  SKIP  no country pages built yet' -ForegroundColor Yellow
} else {
  $bad = New-Object System.Collections.Generic.List[string]
  foreach ($p in $pages) {
    $html = [IO.File]::ReadAllText($p, [Text.Encoding]::UTF8)
    foreach ($m in [regex]::Matches($html, '"dateModified":"([^"]*)"')) {
      if ($m.Groups[1].Value -notmatch '^\d{4}-\d{2}-\d{2}$') {
        $bad.Add("$(Split-Path (Split-Path $p -Parent) -Leaf)=$($m.Groups[1].Value)")
      }
    }
  }
  Check "all $($pages.Count) country pages carry an ISO dateModified" ($bad.Count -eq 0) ($bad -join ', ')

  # A builder that saves a page some other way brings the long links back (27 Dec 2026).
  $longLinks = @($pages | Where-Object { $h = [IO.File]::ReadAllText($_, [Text.Encoding]::UTF8); (Get-ShortLinks $h).Length -ne $h.Length } | ForEach-Object { Split-Path (Split-Path $_ -Parent) -Leaf })
  Check "all $($pages.Count) country pages are saved with short links" ($longLinks.Count -eq 0) ($longLinks -join ', ')

  # Every story block opens the article it closes. The opening tag went missing once and
  # nothing noticed: browsers tolerate a stray </article>, so the pages rendered - just
  # without the spacing and dividers each story is meant to have.
  $unbalanced = New-Object System.Collections.Generic.List[string]
  foreach ($p in $pages) {
    $html = [IO.File]::ReadAllText($p, [Text.Encoding]::UTF8)
    $open = [regex]::Matches($html, '<article[\s>]').Count
    $close = [regex]::Matches($html, '</article>').Count
    if ($open -ne $close) { $unbalanced.Add("$(Split-Path (Split-Path $p -Parent) -Leaf)=$open/$close") }
  }
  Check "all $($pages.Count) country pages open every article they close" ($unbalanced.Count -eq 0) (($unbalanced | Select-Object -First 5) -join ', ')

  # Each country page advertises /<cc>/feed.xml. The feed must exist, parse as RSS, and
  # carry only that country's stories (every item's link is under /<cc>/).
  $badFeeds = New-Object System.Collections.Generic.List[string]
  foreach ($p in $pages) {
    $cc = Split-Path (Split-Path $p -Parent) -Leaf
    $feedPath = Join-Path (Split-Path $p -Parent) 'feed.xml'
    if (-not (Test-Path $feedPath)) { $badFeeds.Add("$cc=missing"); continue }
    try {
      $xml = [xml][IO.File]::ReadAllText($feedPath, [Text.Encoding]::UTF8)
      $links = @($xml.rss.channel.item | ForEach-Object { [string]$_.link })
      $foreign = @($links | Where-Object { $_ -notmatch "/$cc/[^/]+/$" })
      if ($foreign.Count) { $badFeeds.Add("$cc=$($foreign.Count) foreign item(s)") }
    } catch { $badFeeds.Add("$cc=not XML") }
  }
  Check "all $($pages.Count) country feeds parse and carry only their own stories" ($badFeeds.Count -eq 0) (($badFeeds | Select-Object -First 5) -join ', ')

  # Every story page kept on disk is in sitemap.xml (kept pages were orphaned until
  # Nov 2026), and every "Earlier stories" link on a country page resolves.
  $sitemapPath = Join-Path $root 'sitemap.xml'
  $inSitemap = @{}
  if (Test-Path $sitemapPath) {
    foreach ($m in [regex]::Matches([IO.File]::ReadAllText($sitemapPath, [Text.Encoding]::UTF8), '<loc>https?://[^/<]+/([a-z]{2})/([^/<]+)/</loc>')) { $inSitemap[$m.Groups[1].Value + '/' + $m.Groups[2].Value] = $true }
  }
  # One full page per story: an older address of a story (its headline was rewritten in
  # a later edition) is a redirect to the story's page, and is not in the sitemap.
  $storyDirs = New-Object System.Collections.Generic.List[string]
  $byTail = @{}
  $twice = New-Object System.Collections.Generic.List[string]
  $badMoves = New-Object System.Collections.Generic.List[string]
  foreach ($cd in Get-ChildItem -Path $root -Directory | Where-Object { $_.Name -match '^[a-z]{2}$' -and -not (Test-LanguageDir $_.Name) }) {
    foreach ($sd in Get-ChildItem -Path $cd.FullName -Directory) {
      $f = Join-Path $sd.FullName 'index.html'
      if (-not (Test-Path $f)) { continue }
      $fs = [IO.File]::OpenRead($f)
      try { $buf = New-Object byte[] 8192; $n = $fs.Read($buf, 0, $buf.Length) } finally { $fs.Dispose() }
      $text = [Text.Encoding]::UTF8.GetString($buf, 0, $n)
      $mv = [regex]::Match($text, '<meta http-equiv="refresh" content="0; url=https?://[^/"]+/([a-z]{2})/([^/"]+)/"')
      if ($mv.Success) {
        if (-not (Test-Path (Join-Path (Join-Path $root $mv.Groups[1].Value) (Join-Path $mv.Groups[2].Value 'index.html')))) { $badMoves.Add("$($cd.Name)/$($sd.Name)") }
        continue
      }
      $storyDirs.Add("$($cd.Name)/$($sd.Name)")
      if ($sd.Name -match '-([0-9a-f]{6})$') {
        $t = "$($cd.Name)/$($matches[1])"
        if (-not $byTail.ContainsKey($t)) { $byTail[$t] = New-Object System.Collections.Generic.List[string] }
        $byTail[$t].Add($f)
      }
    }
  }
  # Pages sharing an address tail are read in full for the article id ("Read in ASJ").
  foreach ($t in @($byTail.Keys)) {
    if ($byTail[$t].Count -lt 2) { continue }
    $ids = @{}
    foreach ($f in $byTail[$t]) {
      $m = [regex]::Match([IO.File]::ReadAllText($f, [Text.Encoding]::UTF8), 'story=id%3A([0-9a-f]+)')
      if (-not $m.Success) { continue }
      $page = "$t/" + (Split-Path (Split-Path $f -Parent) -Leaf)
      if ($ids.ContainsKey($m.Groups[1].Value)) { $twice.Add("$page = $($ids[$m.Groups[1].Value])") } else { $ids[$m.Groups[1].Value] = $page }
    }
  }
  $missing = @($storyDirs | Where-Object { -not $inSitemap.ContainsKey($_) })
  Check "all $($storyDirs.Count) story pages on disk are in the sitemap" ($missing.Count -eq 0) (($missing | Select-Object -First 5) -join ', ')
  Check 'no story has two full pages' ($twice.Count -eq 0) "$($twice.Count): $(($twice | Select-Object -First 3) -join '; ')"
  Check 'every moved story address lands on a page' ($badMoves.Count -eq 0) (($badMoves | Select-Object -First 5) -join ', ')
  $deadEarlier = New-Object System.Collections.Generic.List[string]
  foreach ($p in $pages) {
    $html = Read-PageHtml $p
    $block = [regex]::Match($html, '(?s)aria-label="Earlier stories">(.*?)</nav>').Groups[1].Value
    foreach ($m in [regex]::Matches($block, 'href="https?://[^/"]+/([a-z]{2})/([^/"]+)/"')) {
      if (-not (Test-Path (Join-Path (Join-Path $root $m.Groups[1].Value) (Join-Path $m.Groups[2].Value 'index.html')))) { $deadEarlier.Add($m.Groups[1].Value + '/' + $m.Groups[2].Value) }
    }
  }
  Check 'every "Earlier stories" link resolves' ($deadEarlier.Count -eq 0) (($deadEarlier | Select-Object -First 5) -join ', ')

  # Kept story pages are rebuilt from the archive, or patched in place when no archived
  # edition carries them (Nov 2026). Before that they froze as built: on 10 Nov 13 of
  # them linked to stories whose pages had gone and 1,320 still said "desk".
  $deadRelated = New-Object System.Collections.Generic.List[string]
  $oldFooter = New-Object System.Collections.Generic.List[string]
  foreach ($sd in $storyDirs) {
    $html = Read-PageHtml (Join-Path (Join-Path $root $sd) 'index.html')
    if ($html -match 'Open the full desk|Read in the ASJ desk') { $oldFooter.Add($sd) }
    $block = [regex]::Match($html, '(?s)<nav class="related" aria-label="More stories">(.*?)</nav>').Groups[1].Value
    foreach ($m in [regex]::Matches($block, 'href="https?://[^/"]+/([a-z]{2})/([^/"]+)/"')) {
      if (-not (Test-Path (Join-Path (Join-Path $root $m.Groups[1].Value) (Join-Path $m.Groups[2].Value 'index.html')))) { $deadRelated.Add("$sd -> $($m.Groups[1].Value)/$($m.Groups[2].Value)") }
    }
  }
  Check "all $($storyDirs.Count) story pages link only to story pages that exist" ($deadRelated.Count -eq 0) "$($deadRelated.Count): $(($deadRelated | Select-Object -First 3) -join '; ')"
  Check 'no story page still says "desk"' ($oldFooter.Count -eq 0) "$($oldFooter.Count): $(($oldFooter | Select-Object -First 3) -join ', ')"

  # The app's lists (data/earlier/<cc>.json): one per country page, valid JSON, every
  # link a story page that exists.
  $badLists = New-Object System.Collections.Generic.List[string]
  foreach ($p in $pages) {
    $cc = Split-Path (Split-Path $p -Parent) -Leaf
    $listPath = Join-Path $root "data\earlier\$cc.json"
    if (-not (Test-Path $listPath)) { $badLists.Add("$cc=missing"); continue }
    try {
      foreach ($e in @([IO.File]::ReadAllText($listPath, [Text.Encoding]::UTF8) | ConvertFrom-Json | ForEach-Object { $_ })) {
        if ([string]$e.u -notmatch '^/([a-z]{2})/([a-z0-9-]+)/$' -or -not (Test-Path (Join-Path $root ($matches[1] + '\' + $matches[2] + '\index.html')))) { $badLists.Add("$cc=$($e.u)") }
      }
    } catch { $badLists.Add("$cc=not JSON") }
  }
  Check "all $($pages.Count) earlier-story lists parse and link to pages that exist" ($badLists.Count -eq 0) (($badLists | Select-Object -First 5) -join ', ')

  # The search box's lists (data/search): every week named in weeks.json is there and no
  # other, every row is five fields, and its address is a page that exists.
  $weeksPath = Join-Path $root 'data\search\weeks.json'
  if (Test-Path $weeksPath) {
    $badWeeks = New-Object System.Collections.Generic.List[string]
    $searchRows = 0
    $named = @([IO.File]::ReadAllText($weeksPath, [Text.Encoding]::UTF8) | ConvertFrom-Json | ForEach-Object { $_ })
    $files = @(Get-ChildItem -Path (Split-Path $weeksPath -Parent) -Filter '*.json' | Where-Object { $_.BaseName -ne 'weeks' } | ForEach-Object { $_.BaseName })
    foreach ($d in @(Compare-Object @($named) @($files))) { $badWeeks.Add("$($d.InputObject) is not in both") }
    foreach ($wk in $files) {
      try {
        # Inside an object, so a list of one row reads the same on PowerShell 5.1 and 7.
        foreach ($row in ('{"rows":' + [IO.File]::ReadAllText((Join-Path (Split-Path $weeksPath -Parent) "$wk.json"), [Text.Encoding]::UTF8) + '}' | ConvertFrom-Json).rows) {
          $searchRows++
          if (@($row).Count -ne 5 -or [string]$row[0] -notmatch '^[a-z]{2}$' -or [string]$row[2] -notmatch '^[a-z0-9-]+$' -or -not [string]$row[1] -or
              -not (Test-Path (Join-Path $root ([string]$row[0] + '\' + [string]$row[2] + '\index.html')))) { $badWeeks.Add("$wk $($row[0])/$($row[2])") }
        }
      } catch { $badWeeks.Add("$wk is not JSON") }
    }
    Check "the search box's $searchRows earlier stories in $($files.Count) weeks all have a page" ($badWeeks.Count -eq 0) (($badWeeks | Select-Object -First 5) -join ', ')
  }

  # A story page that names its own share image (each country's lead) must have it: a
  # missing og:image is a link preview with no picture at all.
  $noShare = New-Object System.Collections.Generic.List[string]
  $shared = 0
  foreach ($sd in $storyDirs) {
    $f = Join-Path $root (($sd -replace '/', '\') + '\index.html')
    $fs = [IO.File]::OpenRead($f)
    try { $buf = New-Object byte[] 8192; $n = $fs.Read($buf, 0, $buf.Length) } finally { $fs.Dispose() }
    if ([Text.Encoding]::UTF8.GetString($buf, 0, $n) -match '<meta property="og:image" content="https?://[^/"]+/[a-z]{2}/[^/"]+/share\.jpg"') {
      $shared++
      if (-not (Test-Path (Join-Path $root (($sd -replace '/', '\') + '\share.jpg')))) { $noShare.Add($sd) }
    }
  }
  Check "all $shared share images that story pages name exist" ($noShare.Count -eq 0) (($noShare | Select-Object -First 5) -join ', ')

  # Topic pages: built, and every story they list is a page that exists.
  $topicFiles = @(Get-ChildItem -Path (Join-Path $root 'topics') -Directory -ErrorAction SilentlyContinue | ForEach-Object { Join-Path $_.FullName 'index.html' } | Where-Object { Test-Path $_ })
  $deadTopic = New-Object System.Collections.Generic.List[string]
  foreach ($tf in $topicFiles) {
    foreach ($m in [regex]::Matches((Read-PageHtml $tf), 'href="https?://[^/"]+/([a-z]{2})/([^/"]+)/"')) {
      if (-not (Test-Path (Join-Path (Join-Path $root $m.Groups[1].Value) (Join-Path $m.Groups[2].Value 'index.html')))) { $deadTopic.Add($m.Groups[1].Value + '/' + $m.Groups[2].Value) }
    }
  }
  Check "$($topicFiles.Count) topic pages built and every story they list exists" ($topicFiles.Count -gt 0 -and $deadTopic.Count -eq 0) "$($topicFiles.Count) pages; dead: $(($deadTopic | Select-Object -First 5) -join ', ')"

  # Exchange rates and planting months (25 Dec 2026): a page for every currency we have a rate
  # for and every country with a calendar or food prices, all of them reachable and listed.
  $sm = [IO.File]::ReadAllText((Join-Path $root 'sitemap.xml'), [Text.Encoding]::UTF8)
  foreach ($gd in @(@{ dir = 'rates'; least = 40; must = '"@type":"ExchangeRateSpecification"' }, @{ dir = 'farming'; least = 45; must = '<h1>' }, @{ dir = 'holidays'; least = 55; must = 'class="hd-cal"' })) {
    $home1 = Join-Path $root "$($gd.dir)/index.html"
    $gdHome = if (Test-Path $home1) { [IO.File]::ReadAllText($home1, [Text.Encoding]::UTF8) } else { '' }
    $gdDirs = @(Get-ChildItem -Path (Join-Path $root $gd.dir) -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
    $gdBad = New-Object System.Collections.Generic.List[string]
    foreach ($n in $gdDirs) {
      $h = [IO.File]::ReadAllText((Join-Path $root "$($gd.dir)/$n/index.html"), [Text.Encoding]::UTF8)
      if (-not $h.Contains($gd.must) -or $sm -notmatch "/$($gd.dir)/$n/</loc>" -or $gdHome -notmatch "/$($gd.dir)/$n/""" -or ($h -replace '(?s)<(script|style)[^>]*>.*?</\1>', '') -cmatch '\{[a-z]+\}|\bNaN\b|System\.') { $gdBad.Add($n) }
    }
    Check "$($gdDirs.Count) /$($gd.dir)/ pages: complete, in the sitemap and on their list" ($gdDirs.Count -ge $gd.least -and $gdBad.Count -eq 0 -and $sm -match "/$($gd.dir)/</loc>") "$($gdDirs.Count) pages; wrong: $($gdBad -join ', ')"
  }
  $elPage = if (Test-Path (Join-Path $root 'elections/index.html')) { [IO.File]::ReadAllText((Join-Path $root 'elections/index.html'), [Text.Encoding]::UTF8) } else { '' }
  $elGone = @($el.votes | Where-Object { $_.day -ge (Get-Date).ToUniversalTime().Date -and -not $elPage.Contains([Net.WebUtility]::HtmlEncode($_.url)) } | ForEach-Object { "$($_.cc) $($_.day.ToString('yyyy-MM-dd'))" })
  Check 'every coming vote is on /elections/, with its source, and the page is in the sitemap' ($elPage -and $elGone.Count -eq 0 -and $sm -match '/elections/</loc>') ($elGone -join ', ')
  # The footer of a country's pages leads to that country's own rate, planting and holiday
  # pages, on the country page and on its stories (28 Dec 2026).
  $footBad = New-Object System.Collections.Generic.List[string]
  foreach ($c in $gcc) {
    # The first story its page lists is one of today's. Older stories keep the footer of their day.
    $lead = [regex]::Match([IO.File]::ReadAllText((Join-Path $root "$c/index.html"), [Text.Encoding]::UTF8), "href=""/$c/([a-z0-9-]+)/""").Groups[1].Value
    $one = @(if ($lead) { Join-Path $root "$c/$lead/index.html" })
    foreach ($pf in @(Join-Path $root "$c/index.html") + $one) {
      $foot = [regex]::Match([IO.File]::ReadAllText($pf, [Text.Encoding]::UTF8), '<nav class="foot-links".*?</nav>', 'Singleline').Value
      $to = @([regex]::Matches($foot, 'href="(/(?:rates|farming|holidays)/[^"]*)"') | ForEach-Object { $_.Groups[1].Value })
      if ($to.Count -ne 3 -or $to -notcontains "/holidays/$c/") { $footBad.Add("$c $($to -join ' ')") }
      foreach ($t in $to) { if (-not (Test-Path (Join-Path $root ($t.Trim('/') + '/index.html')))) { $footBad.Add("$c dead $t") } }
    }
  }
  Check 'the footer of every country leads to its own pages, and they exist' ($footBad.Count -eq 0) (($footBad | Select-Object -First 5) -join '; ')
  $noFile = @($gcc | Where-Object { $f = Join-Path $root "$_/index.html"; -not (Test-Path $f) -or [IO.File]::ReadAllText($f, [Text.Encoding]::UTF8) -notmatch '<section class="cc-file">.*?/rates/[a-z]{3}/' })
  Check 'all 55 country pages carry the country at a glance, with its money' ($noFile.Count -eq 0) ($noFile -join ', ')

  # The owner's mission opens the About page (24 Dec 2026), in the template and on the page.
  $aboutFile = Join-Path $root 'about/index.html'
  $about = if (Test-Path $aboutFile) { [IO.File]::ReadAllText($aboutFile, [Text.Encoding]::UTF8) } else { '' }
  Check 'About opens with the mission' ($about -match '<h1>About</h1>\s*<div class="ab"><style>[^<]*</style>\s*<p class="ab-lead">More than \d(\.\d)? billion people live in Africa\.' -and $about -match 'democratize the news') ''
  Check 'About shows three of the day''s stories with their pictures, and counts them' (([regex]::Matches($about, '(?s)<ul class="ab-today">.*?</ul>') | ForEach-Object { [regex]::Matches($_.Value, 'class="cc-photo').Count }) -eq 3 -and $about -match '<dt>stories in today[^<]*</dt><dd>[1-9]\d+</dd>') ''

  # Digest: the posts the owner pastes into WhatsApp and Facebook. Kept out of search,
  # and every story link in them is a page that exists.
  $digestFile = Join-Path $root 'digest/index.html'
  $digest = if (Test-Path $digestFile) { Read-PageHtml $digestFile } else { '' }
  $deadDigest = New-Object System.Collections.Generic.List[string]
  foreach ($m in [regex]::Matches($digest, 'https?://[^/\s"&<]+/([a-z]{2})/([a-z0-9-]+)/')) {
    $key = $m.Groups[1].Value + '/' + $m.Groups[2].Value
    if (-not $deadDigest.Contains($key) -and -not (Test-Path (Join-Path (Join-Path $root $m.Groups[1].Value) (Join-Path $m.Groups[2].Value 'index.html')))) { $deadDigest.Add($key) }
  }
  Check 'digest page is built, noindex, and every story it posts exists' ($digest -match '<meta name="robots" content="noindex">' -and $digest -match '<textarea' -and $deadDigest.Count -eq 0) "dead: $(($deadDigest | Select-Object -First 5) -join ', ')"
}

if ($fail) { Write-Host "[static-pages] $fail check(s) failed" -ForegroundColor Red; exit 1 }
Write-Host '[static-pages] OK - dates normalise on type and every page carries an ISO stamp' -ForegroundColor Green
$global:LASTEXITCODE = 0
exit 0
