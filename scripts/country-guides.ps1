# Pages search engines can read for what the app keeps in Signals (25 Dec 2026).
#
#   /rates/<code>/    one per African currency (42): the dollar rate, six weeks of it, a
#                     converter, common amounts, and who uses the money
#   /rates/           every currency in one table
#   /farming/<cc>/    planting and harvest months, food prices and farm exports
#   /farming/         what is planted and harvested this month, country by country
#   "At a glance"     the country file on each /<cc>/ page
#
# Why: Google sends readers who type "usd to kes" or "when to plant maize in kenya". The
# paper had those answers for every country, but only inside the app, at addresses after a
# "#" that a search engine never sees. Each /<cc>/ page was titled "news and country file"
# and held no country file.
#
# Dot-sourced by build-static-pages.ps1. Every figure comes from a file the desk already
# keeps (data/fx-history.json, data/country-facts.js, data/facts/<cc>.js) and carries its
# date and source. A figure that is missing is left out, never guessed. Words that change
# with the language are in data/guides.json; currency names are in data/currencies.json.

$script:GUIDE_INV = [Globalization.CultureInfo]::InvariantCulture

function Read-GuideJson([string]$Path) {
  if (-not (Test-Path $Path)) { return $null }
  return ([IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8) | ConvertFrom-Json)
}

# data/country-facts.js and data/facts/<cc>.js are scripts for the app; the JSON is inside.
function Read-GuideFacts([string]$Root) {
  $out = @{}
  $raw = [IO.File]::ReadAllText((Join-Path $Root 'data/country-facts.js'), [Text.Encoding]::UTF8)
  $m = [regex]::Match($raw, 'ASJ_COUNTRY_FACTS\s*=\s*(\{[\s\S]*\})\s*;?')
  if (-not $m.Success) { throw 'data/country-facts.js has no facts in it' }
  $all = ($m.Groups[1].Value | ConvertFrom-Json).countries
  $oldest = (Get-Date).ToUniversalTime().Year - 3
  foreach ($p in $all.PSObject.Properties) {
    # A 2015 growth rate is history, not a fact about today, so old figures are left out.
    $wb = @{}
    if ($p.Value.wb) { foreach ($w in $p.Value.wb.PSObject.Properties) { if ($w.Value -and [int]$w.Value.y -ge $oldest) { $wb[$w.Name] = $w.Value } } }
    $one = @{ wb = $wb; farm = $p.Value.farm; ports = @(); airports = @(); cities = @(); food = $null; cropCal = $null; staples = @() }
    $file = Join-Path $Root "data/facts/$($p.Name).js"
    if (Test-Path $file) {
      $t = [IO.File]::ReadAllText($file, [Text.Encoding]::UTF8)
      $from = $t.IndexOf('}(')
      $to = $t.LastIndexOf('}')
      if ($from -ge 0 -and $to -gt $from + 2) {
        $d = $t.Substring($from + 2, $to - $from - 1).Trim() | ConvertFrom-Json
        foreach ($k in 'ports', 'airports', 'cities', 'staples') { if ($d.$k) { $one[$k] = @($d.$k) } }
        $one.food = $d.food; $one.cropCal = $d.cropCal
      }
    }
    $out[$p.Name] = $one
  }
  return $out
}

# "{a} and {b}" with the words filled in. Values are escaped here, so a template may hold markup.
function Join-GuideText([string]$Template, [hashtable]$Values) {
  $t = $Template
  foreach ($k in $Values.Keys) { $t = $t.Replace("{$k}", [string]$Values[$k]) }
  return $t
}
function Get-GuideList($Items, $W) {
  $a = @($Items | Where-Object { $_ })
  if ($a.Count -le 1) { return [string]($a -join '') }
  return (($a[0..($a.Count - 2)] -join $W.comma) + $W.and + $a[-1])
}

function Format-GuideNumber([double]$N, [int]$Digits) { return $N.ToString("N$Digits", $script:GUIDE_INV) }
# What one dollar buys, and what one unit of a small currency is worth.
function Format-GuideRate([double]$N) {
  if ($N -ge 1000) { return Format-GuideNumber $N 0 }
  if ($N -ge 1) { return Format-GuideNumber $N 2 }
  if ($N -le 0) { return '0' }
  $places = [Math]::Min(9, 2 - [int][Math]::Floor([Math]::Log10($N)))
  return ([Math]::Round($N, $places)).ToString('0.' + ('#' * $places), $script:GUIDE_INV)
}
function Format-GuideAmount([double]$N) {
  if ($N -ge 1000) { return Format-GuideNumber $N 0 }
  if ($N -ge 0.1) { return Format-GuideNumber $N 2 }
  return Format-GuideRate $N
}
function Format-GuideBig([double]$N, $W) {
  $abs = [Math]::Abs($N)
  if ($abs -ge 1e9) { return (Join-GuideText $W.billion @{ n = ($N / 1e9).ToString('0.#', $script:GUIDE_INV) }) }
  if ($abs -ge 1e6) { return (Join-GuideText $W.million @{ n = ($N / 1e6).ToString('0.#', $script:GUIDE_INV) }) }
  return Format-GuideNumber $N 0
}
function Format-GuidePercent([double]$N) { return $N.ToString('0.#', $script:GUIDE_INV) + '%' }
function Format-GuideDay([string]$Day, $W) {
  $d = [datetime]::ParseExact($Day, 'yyyy-MM-dd', $script:GUIDE_INV)
  return (Join-GuideText $W.day @{ d = $d.Day; m = @($W.months)[$d.Month - 1]; y = $d.Year })
}
function Format-GuideShortDay([string]$Day, $W) {
  $d = [datetime]::ParseExact($Day, 'yyyy-MM-dd', $script:GUIDE_INV)
  return (Join-GuideText $W.shortday @{ d = $d.Day; m = @($W.mshort)[$d.Month - 1] })
}
function Format-GuideMonth([string]$Ym, $W) {
  if ($Ym -notmatch '^(\d{4})-(\d\d)$') { return '' }
  return (Join-GuideText $W.monthyear @{ m = @($W.months)[[int]$Matches[2] - 1]; y = $Matches[1] })
}
# 3,4,10 -> "March to April and October". A run that crosses the new year stays one run.
function Format-GuideMonths($List, $W) {
  $on = @($List | ForEach-Object { [int]$_ } | Sort-Object -Unique)
  if (-not $on.Count) { return '' }
  if ($on.Count -eq 12) { return [string]$W.allyear }
  $runs = New-Object System.Collections.Generic.List[string]
  foreach ($s in $on) {
    $before = if ($s -eq 1) { 12 } else { $s - 1 }
    if ($on -contains $before) { continue }
    $e = $s
    while ($true) { $n = if ($e -eq 12) { 1 } else { $e + 1 }; if ($on -notcontains $n) { break }; $e = $n }
    $a = @($W.months)[$s - 1]; $b = @($W.months)[$e - 1]
    if ($s -eq $e) { $runs.Add($a) } else { $runs.Add((Join-GuideText $W.fromto @{ a = $a; b = $b })) }
  }
  return Get-GuideList $runs $W
}
function Get-GuidePlace([string]$Name) {
  # The two names that need "the" in a sentence.
  if ($Name -match '^(Central African Republic|Republic of Congo)$') { return "the $Name" }
  return $Name
}

# --- the rate and how it has moved ---------------------------------------------------
# The saved record: one value a day, the newest last. A day that was missed is not filled in.
function Get-GuideRate($Fx, [string]$Code) {
  $days = @($Fx.days); $vals = @($Fx.rates.$Code)
  $pts = New-Object System.Collections.Generic.List[object]
  for ($i = 0; $i -lt [Math]::Min($days.Count, $vals.Count); $i++) {
    $v = $vals[$i]
    if ($null -ne $v -and [double]$v -gt 0) { $pts.Add([pscustomobject]@{ day = Get-IsoDay $days[$i]; v = [double]$v }) }
  }
  if (-not $pts.Count) { return $null }
  $last = $pts[$pts.Count - 1]
  $asOf = [datetime]::ParseExact($last.day, 'yyyy-MM-dd', $script:GUIDE_INV)
  $back = {
    param([int]$Ago, [int]$Slack)
    # The newest saved day at least $Ago days back, if it is not much older than that.
    $want = $asOf.AddDays(-$Ago)
    $hit = @($pts | Where-Object { [datetime]::ParseExact($_.day, 'yyyy-MM-dd', $script:GUIDE_INV) -le $want })
    if (-not $hit.Count) { return $null }
    $p = $hit[-1]
    if (($want - [datetime]::ParseExact($p.day, 'yyyy-MM-dd', $script:GUIDE_INV)).TotalDays -gt $Slack) { return $null }
    return ($last.v / $p.v - 1) * 100
  }
  return [pscustomobject]@{ now = $last.v; day = $last.day; points = $pts.ToArray(); week = (& $back 7 3); month = (& $back 30 5) }
}

function Get-GuideMove($Pct, [string]$Up, [string]$Down, [string]$Flat) {
  if ($null -eq $Pct) { return '' }
  if ([Math]::Abs($Pct) -lt 0.05) { return $Flat }
  $t = if ($Pct -gt 0) { $Up } else { $Down }
  return $t.Replace('{pct}', (Format-GuidePercent ([Math]::Abs([Math]::Round($Pct, 1)))))
}

# One line, drawn as SVG at build time so it shows without a script. The words sit outside
# the drawing, so they stay the reader's size however wide the page is.
function Get-GuideChart($Rate, [string]$Many, $W) {
  $pts = @($Rate.points)
  if ($pts.Count -lt 5) { return '' }
  $vals = @($pts | ForEach-Object { $_.v })
  $lo = ($vals | Measure-Object -Minimum).Minimum; $hi = ($vals | Measure-Object -Maximum).Maximum
  if (($hi - $lo) / $hi -lt 0.0005) { return "<p class=""gd-note"">$(Esc (Join-GuideText $W.steady @{ n = $pts.Count }))</p>" }
  $pad = ($hi - $lo) * 0.08
  $first = [datetime]::ParseExact($pts[0].day, 'yyyy-MM-dd', $script:GUIDE_INV)
  $span = ([datetime]::ParseExact($pts[-1].day, 'yyyy-MM-dd', $script:GUIDE_INV) - $first).TotalDays
  $xy = foreach ($p in $pts) {
    $x = ([datetime]::ParseExact($p.day, 'yyyy-MM-dd', $script:GUIDE_INV) - $first).TotalDays / $span * 600
    $y = 160 - ($p.v - $lo + $pad) / ($hi - $lo + 2 * $pad) * 160
    $x.ToString('0.#', $script:GUIDE_INV) + ',' + $y.ToString('0.#', $script:GUIDE_INV)
  }
  $data = ($pts | ForEach-Object { $_.day + ':' + (Format-GuideRate $_.v) }) -join '|'
  $label = Join-GuideText $W.chartalt @{ many = $Many; a = (Format-GuideDay $pts[0].day $W); b = (Format-GuideDay $pts[-1].day $W); lo = (Format-GuideRate $lo); hi = (Format-GuideRate $hi) }
  return "<div class=""gd-chart"" data-p=""$data""><div class=""gd-y""><span>$(Format-GuideRate $hi)</span><span>$(Format-GuideRate $lo)</span></div>" +
    "<div class=""gd-plot""><svg viewBox=""0 0 600 160"" preserveAspectRatio=""none"" role=""img"" aria-label=""$(Esc $label)""><path d=""M$($xy -join ' L')"" fill=""none"" stroke=""currentColor"" stroke-width=""2"" stroke-linejoin=""round"" stroke-linecap=""round"" vector-effect=""non-scaling-stroke""/></svg><i class=""gd-x"" hidden></i><b class=""gd-tip"" hidden></b></div>" +
    "<div class=""gd-days""><span>$(Esc (Format-GuideDay $pts[0].day $W))</span><span>$(Esc (Format-GuideDay $pts[-1].day $W))</span></div></div>"
}

# --- the page around it ---------------------------------------------------------------
function Get-GuideStyle {
  $sans = "system-ui,-apple-system,'Segoe UI',sans-serif"
  return "<style>.gd h2{margin:30px 0 10px!important;font:700 22px/1.25 'Playfair Display','Playfair',Georgia,serif}.gd p{max-width:64ch}" +
    ".gd .gd-lead{margin:6px 0 10px;font:700 clamp(26px,3.4vw,34px)/1.2 'Playfair Display','Playfair',Georgia,serif;color:var(--c-f2f0ed);font-variant-numeric:lining-nums tabular-nums}.gd .gd-lead b{color:var(--c-66bb6a)}" +
    ".gd .gd-note{margin:8px 0 0;font:400 15px/1.5 $sans;color:var(--c-a8a39d)}" +
    ".gd table{width:100%;border-collapse:collapse;font:400 16px/1.4 $sans;font-variant-numeric:tabular-nums}.gd th,.gd td{padding:10px 12px 10px 0;border-bottom:1px solid var(--c-2a2a2a);text-align:start;vertical-align:top;color:var(--c-e8e6e3)}" +
    ".gd thead th{font-weight:600;font-size:15px;color:var(--c-a8a39d)}.gd tbody th{font-weight:600}.gd .n{text-align:end;padding-inline-end:0;padding-inline-start:12px}.gd td small,.gd th small{display:block;font-weight:400;font-size:14px;color:var(--c-a8a39d)}" +
    ".gd table a{display:inline-block;padding:10px 0;margin:-10px 0;text-decoration:none}.gd table a:hover{text-decoration:underline}" +
    ".gd .gd-two{display:grid;gap:0 44px}@media (min-width:860px){.gd .gd-two{grid-template-columns:1fr 1fr}.gd .gd-two>*{min-width:0}}" +
    ".gd-chart{display:grid;grid-template-columns:auto 1fr;gap:4px 10px;margin:6px 0 0;color:var(--c-66bb6a);font:400 14px/1 $sans}.gd-y{display:flex;flex-direction:column;justify-content:space-between;text-align:end;color:var(--c-a8a39d);font-variant-numeric:tabular-nums}.gd-plot{position:relative;height:150px;border-block:1px solid var(--c-2a2a2a);touch-action:pan-y}.gd-plot svg{display:block;width:100%;height:100%}" +
    ".gd-days{grid-column:2;display:flex;justify-content:space-between;padding-top:3px;color:var(--c-a8a39d)}.gd-x{position:absolute;top:0;bottom:0;width:1px;background:var(--c-8f8a83)}.gd-tip{position:absolute;top:6px;padding:7px 10px;border-radius:8px;background:var(--c-161616);border:1px solid var(--c-2a2a2a);color:var(--c-e8e6e3);font:600 14px/1.2 $sans;white-space:nowrap;pointer-events:none}" +
    ".gd-links{display:flex;flex-wrap:wrap;gap:0 20px;margin:0;padding:0!important;list-style:none!important}.gd-links li{margin:0;max-width:none}.gd-links a{display:inline-flex;align-items:center;gap:8px;min-height:44px;text-decoration:none;font:500 16px/1.3 $sans}.gd-links a:hover{text-decoration:underline}.gd-links img{width:24px;height:auto;border-radius:2px}" +
    ".gd-news{list-style:none!important;margin:0!important;padding:0!important}.gd-news li{max-width:none;margin:0}.gd-news a{display:block;padding:12px 0;border-bottom:1px solid var(--c-2a2a2a);color:var(--c-e8e6e3);text-decoration:none;font:600 17px/1.4 $sans}.gd-news a:hover{color:var(--c-66bb6a)}" +
    ".gd-cal th:first-child{width:34%}.gd-cal th,.gd-cal td{padding:9px 1px}.gd-cal thead th{text-align:center;font-size:13px}.gd-cal thead th:first-child{text-align:start}.gd-cal td.m{width:5.5%;vertical-align:middle}.gd-cal i{display:block;height:9px;border-radius:3px}.gd-cal i.p{background:var(--c-66bb6a)}.gd-cal i.h{margin-top:3px;background:none;border:2px solid var(--gd-h)}.gd-cal td i.h:first-child{margin-top:12px}.gd-cal td i.p:last-child{margin-bottom:12px}.gd-cal .now{background:var(--c-1f241f)}" +
    ".gd{--gd-h:#d59b2d}:root[data-theme=""light""] .gd{--gd-h:#9a6700}.gd-key{display:flex;gap:20px;margin:0 0 6px;font:500 15px/1.4 $sans;color:var(--c-c9c5c0)}.gd-key span{display:inline-flex;align-items:center;gap:8px}.gd-key i{width:22px;height:10px;border-radius:3px;box-sizing:border-box}.gd-key i.p{background:var(--c-66bb6a)}.gd-key i.h{border:2px solid var(--gd-h)}" +
    "@media (max-width:560px){.gd table{font-size:15px}.gd-cal th:first-child{width:36%}.gd-cal thead th{font-size:12px}}</style>"
}
$script:GUIDE_CHART_JS = '<script>(function(){document.querySelectorAll(".gd-chart").forEach(function(c){var p=c.dataset.p.split("|").map(function(x){var i=x.indexOf(":");return[Date.parse(x.slice(0,i)),x.slice(0,i),x.slice(i+1)]}),b=c.querySelector(".gd-plot"),l=c.querySelector(".gd-x"),t=c.querySelector(".gd-tip"),a=p[0][0],z=p[p.length-1][0]-a,f=new Intl.DateTimeFormat(document.documentElement.lang||"en",{day:"numeric",month:"short",timeZone:"UTC"});function off(){l.hidden=t.hidden=true}b.addEventListener("pointermove",function(e){var r=b.getBoundingClientRect(),w=(e.clientX-r.left)/r.width*z+a,n=p.reduce(function(m,x){return Math.abs(x[0]-w)<Math.abs(m[0]-w)?x:m}),x=(n[0]-a)/z*r.width;l.hidden=t.hidden=false;l.style.left=x+"px";t.textContent=f.format(n[0])+": "+n[2];t.style.left=Math.max(0,Math.min(r.width-t.offsetWidth,x-t.offsetWidth/2))+"px"});b.addEventListener("pointerleave",off)})})()</script>'

function Write-GuidePage([string]$Path, [string]$Title, [string]$Desc, [string]$H1, [string]$Body, $Crumbs, [string]$MoreLd = '', [string]$Scripts = '') {
  $url = "$BaseUrl/$Path/"
  $pos = 1
  $trail = foreach ($c in @(@{ name = 'The African Street Journal'; url = "$BaseUrl/" }) + @($Crumbs) + @(@{ name = $H1; url = $url })) {
    "{""@type"":""ListItem"",""position"":$pos,""name"":""$(JsonEsc $c.name)"",""item"":""$($c.url)""}"; $pos++
  }
  $ld = "<script type=""application/ld+json"">{""@context"":""https://schema.org"",""@type"":""BreadcrumbList"",""itemListElement"":[$($trail -join ',')]}</script>$MoreLd"
  $html = @"
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="max-image-preview:large">
<title>$(Esc $Title)</title>
<meta name="description" content="$(Esc $Desc)">
<link rel="canonical" href="$url">
<meta property="og:site_name" content="The African Street Journal">
<meta property="og:title" content="$(Esc $H1)">
<meta property="og:description" content="$(Esc $Desc)">
<meta property="og:type" content="website">
<meta property="og:url" content="$url">
<meta property="og:image" content="$BaseUrl/og-image.png">
<meta name="twitter:card" content="summary_large_image">
<meta name="theme-color" content="#131313">
<script>(function(){var t;try{t=localStorage.getItem('asj:theme')}catch(e){}if(t!=='light'&&t!=='dark')t='light';document.documentElement.setAttribute('data-theme',t);var m=document.querySelector('meta[name="theme-color"]');if(m&&t==='light')m.setAttribute('content','#f5f2eb')})()</script>
$analytics
$headFont
$ld
<link rel="stylesheet" href="$BaseUrl/static-pages.css?v=187">
<link rel="icon" href="$BaseUrl/favicon.ico" sizes="32x32"><link rel="icon" href="$BaseUrl/icon.svg" type="image/svg+xml"><link rel="apple-touch-icon" href="$BaseUrl/apple-touch-icon.png">
$(Get-GuideStyle)
</head>
<body>
<div class="wrap page gd">
<div class="masthead"><a class="brand-lockup" href="$BaseUrl/"><em>The</em> African Street <b>Journal</b></a>$infoMenu$(LangMenu '' $url)</div>
<h1>$(Esc $H1)</h1>
$Body
$footerHtml
</div>
$Scripts
</body>
</html>
"@
  $dir = Join-Path $root $Path
  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
  [IO.File]::WriteAllText((Join-Path $dir 'index.html'), $html, (New-Object Text.UTF8Encoding($false)))
  $urls.Add($url)
}

function Get-GuideNews($Codes, $Topics, [int]$Max) {
  $hit = @($storyPages | Where-Object { $Codes -contains $_.code -and $Topics -contains [string]$_.brief.topic } | Select-Object -First $Max)
  if (-not $hit.Count) { return '' }
  return '<ul class="gd-news">' + (($hit | ForEach-Object { "<li><a href=""$BaseUrl/$($_.code)/$($_.slug)/"">$(Esc $_.brief.headline)</a></li>" }) -join '') + '</ul>'
}
function Get-GuideCountryLinks($Codes, [string]$Base) {
  return '<ul class="gd-links">' + (($Codes | Sort-Object { $info[$_].name } | ForEach-Object {
    $flag = "<img src=""https://flagcdn.com/w40/$_.png"" alt="""" width=""24"" height=""16"" loading=""lazy"" onerror=""this.remove()"">"
    "<li><a href=""$BaseUrl/$Base$_/"">$flag$(Esc $info[$_].name)</a></li>" }) -join '') + '</ul>'
}

# --- /rates/ -------------------------------------------------------------------------
function Write-RatePages($Fx, $Money, $Facts, $W) {
  $codes = @($Money.PSObject.Properties.Name | Sort-Object { $Money.$_.one })
  $rates = @{}
  foreach ($c in $codes) { $r = Get-GuideRate $Fx $c; if ($r) { $rates[$c] = $r } }
  $codes = @($codes | Where-Object { $rates.ContainsKey($_) })
  if (-not $codes.Count) { Write-Host '[static] no saved exchange rates; rate pages not built' -ForegroundColor DarkYellow; return 0 }
  $eur = Get-GuideRate $Fx 'EUR'; $gbp = Get-GuideRate $Fx 'GBP'
  $allLinks = '<ul class="gd-links">' + (($codes | ForEach-Object { "<li><a href=""$BaseUrl/rates/$($_.ToLowerInvariant())/"">$(Esc $Money.$_.one)</a></li>" }) -join '') + '</ul>'
  foreach ($c in $codes) {
    $m = $Money.$c; $r = $rates[$c]; $day = Format-GuideDay $r.day $W
    $v = @{ code = $c; one = $m.one; many = $m.many; short = $m.short; rate = (Format-GuideRate $r.now); date = $day }
    $b = New-Object System.Text.StringBuilder
    [void]$b.Append("<p class=""gd-lead"">$(Join-GuideText (Esc $W.r1) @{ rate = '<b>' + $v.rate + '</b>'; many = (Esc $m.many) })</p>")
    $moves = @((Get-GuideMove $r.week (Join-GuideText $W.weekup $v) (Join-GuideText $W.weekdown $v) (Join-GuideText $W.weekflat $v)),
               (Get-GuideMove $r.month (Join-GuideText $W.monthup $v) (Join-GuideText $W.monthdown $v) (Join-GuideText $W.monthflat $v))) | Where-Object { $_ }
    [void]$b.Append("<p>$(Esc ((@((Join-GuideText $W.asof $v)) + @($moves)) -join ' '))</p>")
    [void]$b.Append("<div class=""gd-two""><section><h2>$(Esc $W.conv)</h2><div id=""gd-cv"" style=""min-height:185px""></div></section>")
    [void]$b.Append("<section><h2>$(Esc (Join-GuideText $W.hist $v))</h2>$(Get-GuideChart $r $m.many $W)")
    # The same record as figures: the last saved day of each week.
    $weeks = @($r.points | Group-Object { $d = [datetime]::ParseExact($_.day, 'yyyy-MM-dd', $script:GUIDE_INV); $d.AddDays(-(([int]$d.DayOfWeek + 6) % 7)).ToString('yyyy-MM-dd') } | Sort-Object Name -Descending | Select-Object -First 4 | ForEach-Object { $_.Group[-1] })
    [void]$b.Append("<p class=""gd-note"">$(Esc (($weeks | ForEach-Object { (Format-GuideShortDay $_.day $W) + ': ' + (Format-GuideRate $_.v) }) -join " $([char]0x00B7) "))</p></section></div>")
    # Common amounts, sized to the currency: about one to a thousand dollars' worth.
    $unit = [Math]::Pow(10, [Math]::Floor([Math]::Log10($r.now)))
    $steps = @(1, 5, 10, 50, 100, 500, 1000)
    $left = ($steps | ForEach-Object { "<tr><th scope=""row"">US`$$(Format-GuideNumber $_ 0)</th><td class=""n"">$(Format-GuideAmount ($_ * $r.now))</td></tr>" }) -join ''
    $right = ($steps | ForEach-Object {
      $n = $_ * $unit; $usd = $n / $r.now
      $cells = '<td class="n">US$' + (Format-GuideAmount $usd) + '</td>'
      if ($eur) { $cells += '<td class="n">&euro;' + (Format-GuideAmount ($usd * $eur.now)) + '</td>' }
      if ($gbp) { $cells += '<td class="n">&pound;' + (Format-GuideAmount ($usd * $gbp.now)) + '</td>' }
      '<tr><th scope="row">' + (Format-GuideNumber $n 0) + '</th>' + $cells + '</tr>' }) -join ''
    $headMore = ''
    if ($eur) { $headMore += '<th scope="col" class="n">' + (Esc $W.euros) + '</th>' }
    if ($gbp) { $headMore += '<th scope="col" class="n">' + (Esc $W.pounds) + '</th>' }
    [void]$b.Append("<div class=""gd-two""><section><h2>$(Esc (Join-GuideText $W.toLocal $v))</h2><table><thead><tr><th scope=""col"">$(Esc $W.dollars)</th><th scope=""col"" class=""n"">$(Esc $m.many)</th></tr></thead><tbody>$left</tbody></table></section>")
    [void]$b.Append("<section><h2>$(Esc (Join-GuideText $W.fromLocal $v))</h2><table><thead><tr><th scope=""col"">$(Esc $c)</th><th scope=""col"" class=""n"">$(Esc $W.dollars)</th>$headMore</tr></thead><tbody>$right</tbody></table></section></div>")
    # The same money across the border: currencies used in the same part of Africa.
    $region = $info[[string]@($m.cc)[0]].region
    $near = @($codes | Where-Object { $_ -ne $c -and $info[[string]@($Money.$_.cc)[0]].region -eq $region } | Select-Object -First 9)
    $n = $unit * 10
    $nearRows = ($near | ForEach-Object { "<tr><th scope=""row""><a href=""$BaseUrl/rates/$($_.ToLowerInvariant())/"">$(Esc $Money.$_.one)</a></th><td class=""n"">$(Format-GuideAmount ($n / $r.now * $rates[$_].now))</td></tr>" }) -join ''
    [void]$b.Append('<div class="gd-two">')
    if ($nearRows) { [void]$b.Append("<section><h2>$(Esc (Join-GuideText $W.near @{ n = (Format-GuideNumber $n 0); many = $m.many }))</h2><table><tbody>$nearRows</tbody></table></section>") }
    $cc = @($m.cc | ForEach-Object { [string]$_ })
    [void]$b.Append("<section><h2>$(Esc (Join-GuideText $W.used $v))</h2>$(Get-GuideCountryLinks $cc '')")
    # Sending money home: World Bank figures, only where one country uses the currency.
    if ($cc.Count -eq 1 -and $Facts[$cc[0]]) {
      $wb = $Facts[$cc[0]].wb; $place = Get-GuidePlace $info[$cc[0]].name
      if ($wb.remitCost -and $null -ne $wb.remitCost.v) { [void]$b.Append("<p>$(Esc (Join-GuideText $W.sendcost @{ place = $place; pct = (Format-GuidePercent $wb.remitCost.v); y = $wb.remitCost.y }))</p>") }
      if ($wb.remitUsd -and $wb.remitUsd.v -ge 1e6) { [void]$b.Append("<p>$(Esc (Join-GuideText $W.sent @{ place = $place; usd = (Format-GuideBig $wb.remitUsd.v $W); y = $wb.remitUsd.y }))</p>") }
    }
    [void]$b.Append('</section></div>')
    $news = Get-GuideNews $cc @('Business', 'Economy', 'Markets') 5
    if ($news) { [void]$b.Append("<h2>$(Esc $W.moneynews)</h2>$news") }
    [void]$b.Append("<h2>$(Esc $W.allrates)</h2>$allLinks<p class=""gd-note"">$(Esc $W.ratenote) <a href=""https://www.exchangerate-api.com"" rel=""noopener"">ExchangeRate-API</a>, $(Esc $day). $(Esc $W.wbnote)</p>")
    $ld = "<script type=""application/ld+json"">{""@context"":""https://schema.org"",""@type"":""ExchangeRateSpecification"",""currency"":""USD"",""currentExchangeRate"":{""@type"":""UnitPriceSpecification"",""price"":$($r.now.ToString('0.######', $script:GUIDE_INV)),""priceCurrency"":""$c"",""validFrom"":""$($r.day)""}}</script>"
    $js = '<script>window.ASJ_GUIDE_RATES=' + '{' + ((@('EUR', 'GBP') + $codes | ForEach-Object { $x = Get-GuideRate $Fx $_; if ($x) { """$_"":$($x.now.ToString('0.######', $script:GUIDE_INV))" } }) -join ',') + '}</script>' +
      "<script src=""$BaseUrl/converter.js?v=187""></script>" +
      '<script>(function(){var el=document.getElementById("gd-cv"),r=window.ASJ_GUIDE_RATES;if(!window.ASJ_CONVERTER){el.parentNode.hidden=true;return}var c=window.ASJ_CONVERTER.mount(el,{rates:function(){return r},local:"' + $cc[0] + '",lang:document.documentElement.lang});el.style.minHeight="";fetch("https://open.er-api.com/v6/latest/USD",{cache:"no-store"}).then(function(x){return x.ok?x.json():null}).then(function(j){if(j&&j.rates&&j.rates.KES>0){r=j.rates;c.update()}}).catch(function(){})})()</script>' + $script:GUIDE_CHART_JS
    Write-GuidePage "rates/$($c.ToLowerInvariant())" (Join-GuideText $W.rt $v) (Join-GuideText $W.rd $v) (Join-GuideText $W.rh $v) $b.ToString() @(@{ name = [string]$W.rih; url = "$BaseUrl/rates/" }) $ld $js
  }
  # Every currency in one table.
  $rows = ($codes | ForEach-Object {
    $m = $Money.$_; $r = $rates[$_]
    $mv = if ($null -eq $r.month) { '&ndash;' } elseif ([Math]::Abs($r.month) -lt 0.05) { '0%' } else { $(if ($r.month -gt 0) { '+' } else { '&minus;' }) + (Format-GuidePercent ([Math]::Abs([Math]::Round($r.month, 1)))) }
    $eu = if ($eur) { '<td class="n">' + (Format-GuideRate ($r.now / $eur.now)) + '</td>' } else { '' }
    $where = Get-GuideList @($m.cc | ForEach-Object { $info[[string]$_].name }) $W
    "<tr><th scope=""row""><a href=""$BaseUrl/rates/$($_.ToLowerInvariant())/"">$(Esc $m.one)</a><small>$(Esc $where)</small></th><td class=""n"">$(Format-GuideRate $r.now)</td>$eu<td class=""n"">$mv</td></tr>" }) -join ''
  $euHead = if ($eur) { '<th scope="col" class="n">&euro;1</th>' } else { '' }
  $day = Format-GuideDay $rates[$codes[0]].day $W
  $body = "<p>$(Esc (Join-GuideText $W.rip @{ date = $day; n = $codes.Count }))</p><table><thead><tr><th scope=""col"">$(Esc $W.currency)</th><th scope=""col"" class=""n"">US`$1</th>$euHead<th scope=""col"" class=""n"">$(Esc $W.month)</th></tr></thead><tbody>$rows</tbody></table>" +
    "<p class=""gd-note"">$(Esc $W.monthnote) $(Esc $W.ratenote) <a href=""https://www.exchangerate-api.com"" rel=""noopener"">ExchangeRate-API</a>, $(Esc $day).</p>"
  Write-GuidePage 'rates' ([string]$W.rit) (Join-GuideText $W.rid @{ date = $day; n = $codes.Count }) ([string]$W.rih) $body @()
  return ($codes.Count + 1)
}

# --- /farming/ -----------------------------------------------------------------------
# The crops with planting or harvest months, the country's staples first, then by land under them.
function Get-GuideCropList($Names, $W) {
  $n = @($Names)
  if ($W.lowercase) { $n = @(for ($i = 0; $i -lt $n.Count; $i++) { if ($i) { $n[$i].Substring(0, 1).ToLowerInvariant() + $n[$i].Substring(1) } else { $n[$i] } }) }
  return (Get-GuideList $n $W)
}
function Get-GuideCrops($Fact, $W) {
  if (-not $Fact.cropCal) { return @() }
  $staples = @($Fact.staples)
  $i = 0
  $all = foreach ($p in $Fact.cropCal.PSObject.Properties) {
    if ($p.Name.StartsWith('_')) { continue }
    $i++
    $s = @($p.Value.s | Where-Object { $_ }); $h = @($p.Value.h | Where-Object { $_ })
    if (-not ($s.Count + $h.Count)) { continue }
    $at = [array]::IndexOf($staples, $p.Name)
    [pscustomobject]@{ key = $p.Name; name = $(if ($W.plants.($p.Name)) { [string]$W.plants.($p.Name) } elseif ($W.crops.($p.Name)) { [string]$W.crops.($p.Name) } else { $p.Name }); s = $s; h = $h; order = $(if ($at -ge 0) { $at } else { 100 + $i }) }
  }
  return @($all | Sort-Object order)
}
function Get-GuideFoodRows($Food, $W, [ref]$Moved) {
  ($Food.items | ForEach-Object {
    $price = [double]$_.price; $ago = $_.yearAgo; $ccy = [string]$_.currency
    # Sierra Leone dropped three noughts in 2022; WFP still records the old leone.
    if ($ccy -eq 'SLL') { $ccy = 'SLE'; $price = $price / 1000; if ($null -ne $ago) { $ago = [double]$ago / 1000 } }
    $chg = if ($null -ne $ago -and [double]$ago -gt 0) { ($price / [double]$ago - 1) * 100 } else { $null }
    if ($null -ne $chg -and ($chg -gt 300 -or $chg -lt -75)) { $chg = $null }   # a slip in the record, not a price
    $sub = @((Join-GuideText $W.per @{ unit = ([string]$_.unit).ToLowerInvariant() }), (Format-GuideMonth ([string]$_.date) $W)) | Where-Object { $_ }
    if ($null -ne $chg) { $Moved.Value = $true }
    $chgText = if ($null -eq $chg) { '&ndash;' } elseif ([Math]::Abs($chg) -lt 0.5) { '0%' } else { $(if ($chg -gt 0) { '+' } else { '&minus;' }) + [Math]::Round([Math]::Abs($chg)) + '%' }
    $digits = if ($price -ge 100) { 0 } else { 2 }
    $usd = if ($_.usd -and $ccy -ne 'SDG') { '<small>US$' + (Format-GuideNumber ([double]$_.usd) 2) + '</small>' } else { '' }
    "<tr><th scope=""row"">$(Esc $_.commodity)<small>$(Esc ($sub -join ', '))</small></th><td class=""n"">$(Esc $ccy) $(Format-GuideNumber $price $digits)$usd</td><td class=""n y"">$chgText</td></tr>"
  }) -join ''
}
function Write-FarmPages($Facts, $W) {
  $month = (Get-Date).ToUniversalTime().Month
  $monthName = @($W.months)[$month - 1]
  $codes = @($info.Keys | Where-Object { $Facts[$_] -and ((Get-GuideCrops $Facts[$_] $W).Count -or ($Facts[$_].food -and @($Facts[$_].food.items).Count)) } | Sort-Object { $info[$_].name })
  foreach ($c in $codes) {
    $f = $Facts[$c]; $name = $info[$c].name; $place = Get-GuidePlace $name
    $crops = @(Get-GuideCrops $f $W); $hasFood = [bool]($f.food -and @($f.food.items).Count)
    $v = @{ place = $place; name = $name; month = $monthName }
    $b = New-Object System.Text.StringBuilder
    if ($crops.Count) {
      $plant = @($crops | Where-Object { $_.s -contains $month } | ForEach-Object { $_.name })
      $reap = @($crops | Where-Object { $_.h -contains $month } | ForEach-Object { $_.name })
      if ($plant.Count -or $reap.Count) {
        [void]$b.Append("<h2>$(Esc (Join-GuideText $W.thismonth $v))</h2>")
        if ($plant.Count) { [void]$b.Append("<p><b>$(Esc $W.plant):</b> $(Esc (Get-GuideCropList $plant $W)).</p>") }
        if ($reap.Count) { [void]$b.Append("<p><b>$(Esc $W.harvest):</b> $(Esc (Get-GuideCropList $reap $W)).</p>") }
      }
      $head = (1..12 | ForEach-Object { "<th scope=""col"" class=""m$(if ($_ -eq $month) { ' now' })""><abbr title=""$(Esc @($W.months)[$_ - 1])"" style=""text-decoration:none"">$(Esc @($W.initials)[$_ - 1])</abbr></th>" }) -join ''
      $rows = ($crops | ForEach-Object {
        $crop = $_
        $words = @($(if ($crop.s.Count) { (Join-GuideText $W.plantin @{ when = (Format-GuideMonths $crop.s $W) }) }), $(if ($crop.h.Count) { (Join-GuideText $W.harvestin @{ when = (Format-GuideMonths $crop.h $W) }) })) | Where-Object { $_ }
        "<tr><th scope=""row"">$(Esc $crop.name)<small>$(Esc ($words -join ' '))</small></th>" + ((1..12 | ForEach-Object { "<td class=""m$(if ($_ -eq $month) { ' now' })"" aria-hidden=""true"">$(if ($crop.s -contains $_) { '<i class="p"></i>' })$(if ($crop.h -contains $_) { '<i class="h"></i>' })</td>" }) -join '') + '</tr>'
      }) -join ''
      [void]$b.Append("<h2>$(Esc $W.calendar)</h2><p class=""gd-key""><span><i class=""p""></i>$(Esc $W.plant)</span><span><i class=""h""></i>$(Esc $W.harvest)</span></p><table class=""gd-cal""><thead><tr><th scope=""col"">$(Esc $W.crop)</th>$head</tr></thead><tbody>$rows</tbody></table><p class=""gd-note"">$(Esc (Join-GuideText $W.calnote $v))</p>")
    } else {
      [void]$b.Append("<p>$(Esc (Join-GuideText $W.nocal $v))</p>")
    }
    $two = New-Object System.Collections.Generic.List[string]
    if ($hasFood) {
      $market = ([string]$f.food.market) -replace '\bDaadab\b', 'Dadaab' -replace '^IFO\b', 'Ifo'
      $camp = if ($f.food.camp) { "<p>$(Esc (Join-GuideText $W.camp @{ place = $place; market = $market }))</p>" } else { '' }
      $moved = $false
      $foodRows = Get-GuideFoodRows $f.food $W ([ref]$moved)
      $yearHead = "<th scope=""col"" class=""n"">$(Esc $W.onyear)</th>"
      if (-not $moved) { $yearHead = ''; $foodRows = $foodRows.Replace('<td class="n y">&ndash;</td>', '') }
      $two.Add("<section><h2>$(Esc (Join-GuideText $W.food @{ market = $market }))</h2>$camp<table><thead><tr><th scope=""col"">$(Esc $W.fooditem)</th><th scope=""col"" class=""n"">$(Esc $W.price)</th>$yearHead</tr></thead><tbody>$foodRows</tbody></table></section>")
    }
    $sells = @($f.farm.items | Where-Object { $_ -and $_.usd -ge 1e5 })
    $land = New-Object System.Collections.Generic.List[string]
    foreach ($k in 'agShare', 'agJobs', 'agLand') { $x = $f.wb.$k; if ($x -and $null -ne $x.v) { $land.Add((Join-GuideText $W.$k @{ pct = (Format-GuidePercent $x.v); y = $x.y; place = $place })) } }
    if ($sells.Count -or $land.Count) {
      $s = '<section>'
      if ($sells.Count) { $s += "<h2>$(Esc (Join-GuideText $W.sells $v))</h2><table><tbody>" + (($sells | ForEach-Object { "<tr><th scope=""row"">$(Esc $(if ($W.crops.($_.label)) { $W.crops.($_.label) } else { $_.label }))</th><td class=""n"">US`$$(Format-GuideBig $_.usd $W)</td></tr>" }) -join '') + "</tbody></table><p class=""gd-note"">$(Esc $W.sellsnote)</p>" }
      if ($land.Count) { $s += "<h2>$(Esc (Join-GuideText $W.farmin $v))</h2><p>$(Esc ($land -join ' '))</p>" }
      $two.Add($s + '</section>')
    }
    if ($two.Count -eq 2) { [void]$b.Append('<div class="gd-two">' + ($two -join '') + '</div>') } else { [void]$b.Append(($two -join '')) }
    $news = Get-GuideNews @($c) @('Agriculture', 'Climate') 5
    if ($news) { [void]$b.Append("<h2>$(Esc (Join-GuideText $W.farmnews $v))</h2>$news") }
    $src = @($(if ($crops.Count) { $W.srccal }), $(if ($hasFood) { $W.srcfood }), $(if ($sells.Count) { $W.srcsell }), $(if ($land.Count) { $W.srcwb })) | Where-Object { $_ }
    [void]$b.Append("<ul class=""gd-links""><li><a href=""$BaseUrl/$c/"">$(Esc (Join-GuideText $W.newsfrom $v))</a></li><li><a href=""$BaseUrl/farming/"">$(Esc $W.fih)</a></li></ul><p class=""gd-note"">$(Esc ((Join-GuideText $W.sources @{ list = ($src -join '; ') })))</p>")
    $top = Get-GuideList @($crops | Select-Object -First 3 | ForEach-Object { $_.name.ToLowerInvariant() }) $W
    $v.crops = $top
    if ($crops.Count) { Write-GuidePage "farming/$c" (Join-GuideText $W.ft $v) (Join-GuideText $W.fd $v) (Join-GuideText $W.fh $v) $b.ToString() @(@{ name = [string]$W.fih; url = "$BaseUrl/farming/" }) }
    else { Write-GuidePage "farming/$c" (Join-GuideText $W.pt $v) (Join-GuideText $W.pd $v) (Join-GuideText $W.ph $v) $b.ToString() @(@{ name = [string]$W.fih; url = "$BaseUrl/farming/" }) }
  }
  $rows = ($codes | ForEach-Object {
    $crops = @(Get-GuideCrops $Facts[$_] $W)
    if (-not $crops.Count) { return }
    $plant = @($crops | Where-Object { $_.s -contains $month } | ForEach-Object { $_.name }); $reap = @($crops | Where-Object { $_.h -contains $month } | ForEach-Object { $_.name })
    "<tr><th scope=""row""><a href=""$BaseUrl/farming/$_/"">$(Esc $info[$_].name)</a></th><td>$(if ($plant.Count) { Esc (Get-GuideCropList $plant $W) } else { '&ndash;' })</td><td>$(if ($reap.Count) { Esc (Get-GuideCropList $reap $W) } else { '&ndash;' })</td></tr>" }) -join ''
  $only = @($codes | Where-Object { -not @(Get-GuideCrops $Facts[$_] $W).Count })
  $body = "<p>$(Esc (Join-GuideText $W.fip @{ month = $monthName }))</p><table class=""gd-now""><thead><tr><th scope=""col"">$(Esc $W.country)</th><th scope=""col"">$(Esc $W.plant)</th><th scope=""col"">$(Esc $W.harvest)</th></tr></thead><tbody>$rows</tbody></table>"
  if ($only.Count) { $body += "<h2>$(Esc $W.foodonly)</h2><p>$(Esc $W.foodonlyt)</p>$(Get-GuideCountryLinks $only 'farming/')" }
  $body += "<p class=""gd-note"">$(Esc (Join-GuideText $W.sources @{ list = $W.srccal }))</p>"
  Write-GuidePage 'farming' (Join-GuideText $W.fit @{ month = $monthName }) (Join-GuideText $W.fid @{ month = $monthName }) ([string]$W.fih) $body @()
  return $codes
}

# --- the country file on /<cc>/ -------------------------------------------------------
function Get-CountryGlance([string]$Code, $Fact, $Rate, $Money, [string]$Ccy, [bool]$HasFarmPage, $People, $W) {
  $name = $info[$Code].name; $place = Get-GuidePlace $name
  $rows = New-Object System.Collections.Generic.List[string]
  $add = { param([string]$Label, [string]$Html) if ($Html) { $rows.Add("<div><dt>$(Esc $Label)</dt><dd>$Html</dd></div>") } }
  if ($Rate) { & $add $W.gmoney ("<a href=""$BaseUrl/rates/$($Ccy.ToLowerInvariant())/"">$(Esc (Join-GuideText $W.r1 @{ rate = (Format-GuideRate $Rate.now); many = $Money.many }))</a>") }
  if ($People) {
    $n = [double]$People
    $n = if ($n -ge 1e7) { [Math]::Round($n / 1e6) * 1e6 } elseif ($n -ge 1e6) { $n } else { [Math]::Round($n / 1000) * 1000 }
    & $add $W.gpeople (Esc (Format-GuideBig $n $W))
  }
  # Names only: the sources disagree by millions on how many people live in some of them.
  $cities = @($Fact.cities | Where-Object { $_.pop -ge 1000 } | Select-Object -First 3 | ForEach-Object { $_.name })
  & $add $W.gcities (Esc ($cities -join $W.semi))
  $eco = @($(if ($Fact.wb.growth -and $null -ne $Fact.wb.growth.v) { Join-GuideText $(if ($Fact.wb.growth.v -ge 0) { $W.grew } else { $W.shrank }) @{ pct = (Format-GuidePercent ([Math]::Abs($Fact.wb.growth.v))); y = $Fact.wb.growth.y } }),
           $(if ($Fact.wb.inflation -and $null -ne $Fact.wb.inflation.v) { Join-GuideText $(if ($Fact.wb.inflation.v -ge 0) { $W.pricesup } else { $W.pricesdown }) @{ pct = (Format-GuidePercent ([Math]::Abs($Fact.wb.inflation.v))); y = $Fact.wb.inflation.y } })) | Where-Object { $_ }
  & $add $W.geco (Esc ($eco -join ' '))
  $crop = @(Get-GuideCrops $Fact $W | Where-Object { $_.s.Count } | Select-Object -First 1)
  $farm = if ($crop.Count) { Join-GuideText $W.gplant @{ crop = $crop[0].name; when = (Format-GuideMonths $crop[0].s $W) } } elseif ($HasFarmPage) { [string]$W.gfood } else { '' }
  if ($farm) { & $add $W.gfarm $(if ($HasFarmPage) { "<a href=""$BaseUrl/farming/$Code/"">$(Esc $farm)</a>" } else { Esc $farm }) }
  $sells = @($Fact.farm.items | Where-Object { $_ -and $_.usd -ge 1e5 } | Select-Object -First 3 | ForEach-Object { if ($W.crops.($_.label)) { $W.crops.($_.label) } else { $_.label } })
  & $add $W.gsells (Esc ($sells -join $W.semi))
  # The World Port Index spells some ports its own way; "" is a port outside the country.
  $ports = @($Fact.ports | ForEach-Object {
      $port = [string]$_.name
      if ($null -ne $W.ports.$port) { [string]$W.ports.$port } elseif ($port -match '\(([^)]+)\)') { $Matches[1] } else { $port }
    } | Where-Object { $_ } | Select-Object -Unique -First 3)
  & $add $W.gports (Esc ($ports -join $W.semi))
  $air = @($Fact.airports | Where-Object { $_.gateway } | Select-Object -First 2 | ForEach-Object { (([string]$_.name) -replace '\s+(International\s+)?Airport$', '') + $(if ($_.iata) { " ($($_.iata))" }) })
  & $add $W.gair (Esc ($air -join $W.semi))
  if ($Fact.wb.internet -and $null -ne $Fact.wb.internet.v) { & $add $W.gnet (Esc (Join-GuideText $W.online @{ pct = (Format-GuidePercent ([Math]::Round($Fact.wb.internet.v))); y = $Fact.wb.internet.y })) }
  if ($rows.Count -lt 3) { return '' }
  return "<section class=""cc-file""><h2 class=""section-label"">$(Esc (Join-GuideText $W.glance @{ place = $place; name = $name }))</h2><dl>$($rows -join '')</dl><p class=""cc-file-src"">$(Esc $W.glancesrc)</p></section>"
}
