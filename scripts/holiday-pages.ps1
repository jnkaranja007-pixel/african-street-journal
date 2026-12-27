# Public holidays in all 55 countries (27 Dec 2026).
#
#   /holidays/            the next day off in every country
#   /holidays/<cc>/       a country's whole year: dates, weekdays, long weekends, and a
#                         calendar file (/holidays/<cc>/<cc>.ics) for the reader's phone
#   "Next holiday"        the line on each /<cc>/ page
#
# Dot-sourced after country-guides.ps1, whose page frame, words and language editions it
# uses. The dates are data/holidays.json (scripts/build-holidays.py, monthly); the names in
# other languages are data/holiday-names.json; the sentences are in data/guides.json.
# Islamic days are estimates until the moon is seen, and the page says which those are.

# { days = code -> { w = weekend days, d = rows }; names = English name -> language -> name }
function Read-Holidays([string]$Root) {
  $file = Read-GuideJson (Join-Path $Root 'data/holidays.json')
  if (-not $file) { return $null }
  $names = Read-GuideJson (Join-Path $Root 'data/holiday-names.json')
  $days = @{}
  foreach ($p in $file.c.PSObject.Properties) {
    $rows = foreach ($r in $p.Value.d) {
      [pscustomobject]@{ day = [datetime]::ParseExact([string]$r[0], 'yyyy-MM-dd', $script:GUIDE_INV); name = [string]$r[1]; moon = [bool][int]$r[2]
                         off = $(if ($r[3]) { [datetime]::ParseExact([string]$r[3], 'yyyy-MM-dd', $script:GUIDE_INV) } else { $null }) }
    }
    $days[$p.Name] = @{ w = @($p.Value.w | ForEach-Object { [int]$_ }); d = @($rows | Sort-Object day) }
  }
  return @{ days = $days; names = $names.n }
}
function Get-HolidayName([string]$Name, $Holidays) {
  if ($script:GUIDE_ED) { $own = $Holidays.names.$Name; if ($own) { $said = [string]$own.([string]$script:GUIDE_ED.lang); if ($said) { return $said } } }
  return $Name
}
# Two days of Eid are one entry, "9-10 March".
function Get-HolidayEntries($Rows) {
  $out = New-Object System.Collections.Generic.List[object]
  foreach ($r in $Rows) {
    $last = $null
    foreach ($o in $out) { if ($o.name -ceq $r.name -and $o.to.AddDays(1) -eq $r.day) { $last = $o } }
    if ($last) { $last.to = $r.day; if ($r.off) { $last.off = $r.off }; continue }
    $out.Add([pscustomobject]@{ from = $r.day; to = $r.day; name = $r.name; moon = $r.moon; off = $r.off })
  }
  return $out.ToArray()
}
function Format-HolidayDates([datetime]$From, [datetime]$To, $W) {
  $day = { param($D, $Number) Join-GuideText $W.shortday @{ d = $Number; m = @($W.months)[$D.Month - 1] } }
  $n = { param($D) if ($D.Day -eq 1 -and $W.first) { [string]$W.first } else { [string]$D.Day } }
  if ($From -eq $To) { return (& $day $From (& $n $From)) }
  if ($From.Month -eq $To.Month) { return (& $day $From "$($From.Day)$([char]0x2013)$($To.Day)") }
  return (Join-GuideText $W.fromto @{ a = (& $day $From (& $n $From)); b = (& $day $To (& $n $To)) })
}
function Get-HolidayWeekday([datetime]$Day, $W) { return [string]@($W.weekdays)[[int]$Day.DayOfWeek] }
# On the Monday given for a Sunday holiday, that Monday is the next holiday.
function Get-NextHoliday($Country, [datetime]$Today) {
  $soon = foreach ($e in @(Get-HolidayEntries $Country.d)) {
    if ($e.to -ge $Today) { $e }
    elseif ($e.off -and $e.off -ge $Today) { [pscustomobject]@{ from = $e.off; to = $e.off; name = $e.name; moon = $e.moon; off = $null } }
  }
  return ($soon | Sort-Object from | Select-Object -First 1)
}
# The countries off on one day, the extra day a Sunday holiday brings included.
function Get-HolidaysOnDay($Holidays, [datetime]$Day) {
  foreach ($cc in @($Holidays.days.Keys | Sort-Object)) {
    foreach ($r in @($Holidays.days[$cc].d)) {
      if ($r.day -eq $Day -or ($r.off -and $r.off -eq $Day)) { [pscustomobject]@{ code = [string]$cc; name = $r.name; moon = $r.moon }; break }
    }
  }
}
# The line under a day on /week-ahead/ (27 Dec 2026): each country by name up to eight, then
# their number. The rest are in the page, hidden, for the reader who picks a country.
function Get-HolidayDayLine($Off, $Names, [string]$BaseUrl) {
  $off = @($Off | Sort-Object { [string]$Names[$_.code] })
  if (-not $off.Count) { return '' }
  $many = $off.Count -gt 8
  $hide = if ($many) { ' hidden' } else { '' }
  $links = foreach ($o in $off) {
    $said = Esc ([string]$Names[$o.code])
    $moon = if ($o.moon) { ' (the moon decides)' } else { '' }
    "<a data-cc=""$($o.code)"" data-country=""$said""$hide href=""$BaseUrl/holidays/$($o.code)/"" title=""$(Esc $o.name)"">$said$moon</a>"
  }
  $count = if ($many) { "<a class=""wa-hol-all"" href=""$BaseUrl/holidays/"">$($off.Count) countries</a>" } else { '' }
  return "<p class=""wa-hol""><b>Public holiday</b> $count$($links -join '')</p>"
}
# Three days off or more in a row, with a holiday in them. A day the moon decides is left
# out: a long weekend that may not come is worse than none. No weekend on file, no list.
function Get-LongWeekends($Country, [int]$Year) {
  if (-not $Country.w.Count) { return @() }
  $free = @{}
  foreach ($r in $Country.d) {
    if ($r.moon) { continue }
    if (-not $free[$r.day]) { $free[$r.day] = $r.name }
    if ($r.off -and -not $free[$r.off]) { $free[$r.off] = $r.name }
  }
  $out = New-Object System.Collections.Generic.List[object]
  $d = New-Object DateTime($Year, 1, 1)
  # A run that began in December belongs to the year before.
  while ($d.Year -eq $Year) {
    $names = New-Object System.Collections.Generic.List[string]
    $e = $d
    while ($free[$e] -or $Country.w -contains [int]$e.DayOfWeek) {
      if ($free[$e] -and -not $names.Contains([string]$free[$e])) { $names.Add([string]$free[$e]) }
      $e = $e.AddDays(1)
    }
    $n = ($e - $d).Days
    if ($n -ge 3 -and $names.Count) { $out.Add([pscustomobject]@{ from = $d; to = $e.AddDays(-1); n = $n; names = $names.ToArray() }) }
    $d = $(if ($n) { $e } else { $d.AddDays(1) })
  }
  return $out.ToArray()
}

# The calendar file. Every line ends in CRLF and none is longer than 75 bytes, as the format asks.
function Get-HolidayCalendar([string]$Code, $Entries, $Holidays, [string]$Title) {
  $utf8 = [Text.Encoding]::UTF8
  $safe = { param([string]$S) $S.Replace('\', '\\').Replace(';', '\;').Replace(',', '\,') }
  $sb = New-Object System.Text.StringBuilder
  $line = {
    param([string]$S)
    $now = ''; $size = 0
    foreach ($ch in $S.ToCharArray()) {
      $b = $utf8.GetByteCount([string]$ch)
      if ($size + $b -gt 73) { [void]$sb.Append("$now`r`n "); $now = ''; $size = 1 }
      $now += $ch; $size += $b
    }
    [void]$sb.Append("$now`r`n")
  }
  foreach ($l in 'BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//The African Street Journal//Public holidays//EN', 'CALSCALE:GREGORIAN', "X-WR-CALNAME:$(& $safe $Title)") { & $line $l }
  $add = {
    param([datetime]$From, [datetime]$To, [string]$Name, [string]$Id)
    foreach ($l in 'BEGIN:VEVENT', "UID:$($From.ToString('yyyyMMdd'))-$Code-$Id@africanstreetjournal.com", "DTSTAMP:$($From.Year)0101T000000Z",
      "DTSTART;VALUE=DATE:$($From.ToString('yyyyMMdd'))", "DTEND;VALUE=DATE:$($To.AddDays(1).ToString('yyyyMMdd'))", "SUMMARY:$(& $safe $Name)", 'TRANSP:TRANSPARENT', 'END:VEVENT') { & $line $l }
  }
  foreach ($e in $Entries) {
    $id = ($e.name.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
    $name = (Get-HolidayName $e.name $Holidays) + $(if ($e.moon) { ' *' })
    & $add $e.from $e.to $name $id
    if ($e.off) { & $add $e.off $e.off (Get-HolidayName $e.name $Holidays) "$id-off" }
  }
  & $line 'END:VCALENDAR'
  return $sb.ToString()
}

function Get-HolidayTable($Entries, $Next, $Holidays, $W) {
  $rows = ($Entries | ForEach-Object {
    $off = if ($_.off) { "<small>$(Esc (Join-GuideText $W.hoff @{ day = "$(Get-HolidayWeekday $_.off $W) $(Format-HolidayDates $_.off $_.off $W)" }))</small>" } else { '' }
    $here = if ($Next -and $_.from -eq $Next.from -and $_.name -ceq $Next.name) { ' class="hd-next"' } else { '' }
    "<tr$here><th scope=""row"">$(Esc (Format-HolidayDates $_.from $_.to $W))</th><td>$(Esc (Get-HolidayWeekday $_.from $W))</td><td>$(Esc (Get-HolidayName $_.name $Holidays))$(if ($_.moon) { ' *' })$off</td></tr>" }) -join ''
  $head = "<th scope=""col"">$(Esc $W.hdate)</th><th scope=""col"">$(Esc $W.hweekday)</th><th scope=""col"">$(Esc $W.hname)</th>"
  return "$(Get-GuideColumnsStart @($Entries).Count $head '112px 100px minmax(0,1fr)')<tbody>$rows</tbody></table>"
}

$script:HOLIDAY_CSS = '<style>.gd .hd th,.gd .hd td{padding-block:8px}@media (min-width:360px){.gd .hd tbody th,.gd .hd td:nth-child(2){white-space:nowrap}}.hd-next th,.hd-next td{color:var(--c-66bb6a)!important}.gd .hd-cal{display:inline-flex;align-items:center;min-height:44px;margin:14px 0 0;padding:0 18px;border:1px solid var(--c-2a2a2a);border-radius:999px;text-decoration:none;font:600 16px/1.2 system-ui,-apple-system,"Segoe UI",sans-serif}.gd .hd-cal:hover{border-color:var(--c-66bb6a)}.hd-long{list-style:none!important;margin:0!important;padding:0!important;display:grid;gap:0 52px}.hd-long li{display:flex;flex-wrap:wrap;gap:0 10px;margin:0;padding:8px 0;max-width:none;border-bottom:1px solid var(--c-2a2a2a);font:400 16px/1.4 system-ui,-apple-system,"Segoe UI",sans-serif}@media (min-width:1000px){.hd-long{grid-template-columns:repeat(2,minmax(0,1fr))}}</style>'

# Both kinds of page. Gives back the codes that have one.
function Write-HolidayPages($Holidays, $W) {
  $today = (Get-Date).ToUniversalTime().Date
  $year = $(if ($today.Month -eq 12) { $today.Year + 1 } else { $today.Year })   # in December readers plan the new year
  $base = Get-GuideBase
  $codes = @($info.Keys | Where-Object { $Holidays.days[$_] -and $Holidays.days[$_].d.Count } | Sort-Object { $info[$_].name })
  $list = New-Object System.Collections.Generic.List[string]
  foreach ($c in $codes) {
    $one = $Holidays.days[$c]
    $next = Get-NextHoliday $one $today
    $all = @(Get-HolidayEntries $one.d)
    $v = (Get-GuidePlaceWords $c $W) + @{ y = $year }
    $b = New-Object System.Text.StringBuilder
    [void]$b.Append($script:HOLIDAY_CSS)
    if ($next) {
      $when = "$(Get-HolidayWeekday $next.from $W) $(Format-HolidayDates $next.from $next.to $W)"
      [void]$b.Append("<p>$(Esc $W.hnextcol)$($W.colon) <b>$(Esc (Get-HolidayName $next.name $Holidays))$(if ($next.moon) { ' *' })</b>$($W.comma)$(Esc $when).</p>")
      $list.Add("<tr><th scope=""row""><a href=""$base/holidays/$c/"">$(Esc $info[$c].name)</a></th><td>$(Esc (Get-HolidayName $next.name $Holidays))$(if ($next.moon) { ' *' })</td><td>$(Esc (Format-HolidayDates $next.from $next.to $W))</td></tr>")
    }
    foreach ($y in $year, ($year + 1)) {
      $rows = @($all | Where-Object { $_.from.Year -eq $y })
      if (-not $rows.Count) { continue }
      if ($y -ne $year) { [void]$b.Append("<h2>$y</h2>") }
      [void]$b.Append("<div class=""hd"">$(Get-HolidayTable $rows $next $Holidays $W)</div>")
    }
    $months = @($all | Where-Object { $_.to -ge $today })
    $dir = Join-Path $root ("$base/holidays/$c".Substring($BaseUrl.Length).Trim('/'))
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [IO.File]::WriteAllText((Join-Path $dir "$c.ics"), (Get-HolidayCalendar $c $months $Holidays (Join-GuideText $W.hcalname $v)), (New-Object Text.UTF8Encoding($false)))
    [void]$b.Append("<p><a class=""hd-cal"" href=""$base/holidays/$c/$c.ics"">$(Esc $W.hcal)</a></p>")
    $long = @(Get-LongWeekends $one $year)
    if ($long.Count) {
      $items = ($long | ForEach-Object { "<li><b>$(Esc (Format-HolidayDates $_.from $_.to $W))</b> <span>$(Esc (Join-GuideText $W.hdays @{ n = $_.n }))</span> <span>$(Esc ((@($_.names | ForEach-Object { Get-HolidayName $_ $Holidays })) -join $W.semi))</span></li>" }) -join ''
      [void]$b.Append("<h2>$(Esc (Join-GuideText $W.hlong $v))</h2><ul class=""hd-long"">$items</ul>")
    }
    $moon = if (@($all | Where-Object { $_.moon }).Count) { "$(Esc $W.hmoon) " } else { '' }
    [void]$b.Append("<ul class=""gd-links""><li><a href=""$base/$c/"">$(Esc (Join-GuideText $W.newsfrom $v))</a></li><li><a href=""$base/holidays/"">$(Esc $W.hih)</a></li></ul><p class=""gd-note"">$moon$(Esc $W.hgov) <a href=""https://github.com/vacanza/holidays"" rel=""noopener"">holidays</a>.</p>")
    Write-GuidePage "holidays/$c" (Join-GuideText $W.ht $v) (Join-GuideText $W.hd $v) (Join-GuideText $W.hh $v) $b.ToString() @(@{ name = [string]$W.hih; url = "$base/holidays/" })
  }
  $head = "<th scope=""col"">$(Esc $W.country)</th><th scope=""col"">$(Esc $W.hnextcol)</th><th scope=""col"">$(Esc $W.hdate)</th>"
  $body = "<p>$(Esc $W.hip)</p>$(Get-GuideColumnsStart $list.Count $head 'minmax(0,1fr) minmax(0,1.1fr) 118px')<tbody>$($list.ToArray() -join '')</tbody></table><p class=""gd-note"">$(Esc $W.hmoon) $(Esc $W.hgov) <a href=""https://github.com/vacanza/holidays"" rel=""noopener"">holidays</a>.</p>"
  Write-GuidePage 'holidays' (Join-GuideText $W.hit @{ y = $year }) (Join-GuideText $W.hid @{ y = $year }) ([string]$W.hih) $body @()
  return $codes
}
