#Requires -Version 5.1
<#
.SYNOPSIS
  Refresh per-country share prices into data/markets.json.
.DESCRIPTION
  Five exchanges are read from their own sites, which answer GitHub's runners (25 Dec
  2026): Lagos, Abidjan (BRVM), Blantyre, Harare and Gaborone. The other five, and any of
  those that fails, come from AFX (afx.kwayisi.org), which only answers the owner's PC.
  A source is used only when it is allowed: robots.txt does not bar it, it needs no key,
  and its terms do not bar programs (Mansa Markets' and TradingView's do).

  AFX's story, kept because it explains the checks below:
  The markets block was hand-seeded and never refreshed: asOf values ranged from
  November 2025 to June 2026 and add-briefs simply carried the same object forward on
  every run. That is also how corrupted company names survived for weeks - data that is
  copied rather than regenerated never heals.

  AFX publishes a per-exchange listing table with ticker, company name, volume, price
  and absolute change. It is the same source the original seed cites, so this replaces
  a manual scrape with a repeatable one.

  Change is published as an absolute move, not a percentage, so the percentage is
  derived from the previous close (price - change). Rows with no price are listings
  that did not trade; they are skipped rather than shown as flat.
.USAGE
  powershell -ExecutionPolicy Bypass -File scripts/update-markets.ps1
  powershell -ExecutionPolicy Bypass -File scripts/update-markets.ps1 -Only ke,ng
.NOTES
  Exit 0 if any exchange returned rows, 1 if all failed - that is a network or layout
  change, not nine exchanges closing at once.
#>
param(
  [string[]]$Only,
  [int]$PerCountry = 12,
  [int]$TimeoutSec = 20,
  [int]$Retries = 2,
  # Every exchange comes from one host (afx.kwayisi.org). When it drops runner traffic,
  # each exchange timed out for 2.5 min and the job was cancelled at 20 min every day
  # (16-20 Oct 2026). After this many consecutive fetch failures, skip the rest.
  [int]$MaxConsecutiveFailures = 2,
  # Beyond this a price block is not reference data either - companies list and delist.
  [int]$MaxBlockAgeDays = 120,
  [int]$DelayMs = 400,
  # For scripts/test-markets.ps1: read saved pages from a folder instead of the network,
  # and write somewhere other than data/markets.json.
  [string]$FixtureDir,
  [string]$OutFile,
  [string]$NowUtc
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$root = Split-Path $PSScriptRoot -Parent
$outPath = if ($OutFile) { $OutFile } else { Join-Path $root 'data\markets.json' }
$Inv = [Globalization.CultureInfo]::InvariantCulture
$now = if ($NowUtc) { [datetime]::Parse($NowUtc, $Inv, [Globalization.DateTimeStyles]'AssumeUniversal,AdjustToUniversal') } else { [datetime]::UtcNow }
$UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36'
# The exchanges' own sites are told who is asking; Blantyre's refuses the one above (403).
$UaOwn = 'Mozilla/5.0 (compatible; ASJ-markets/1.0; +https://africanstreetjournal.com)'
# AFX drops GitHub runner traffic, so the listings were refreshed from the owner's PC.
# With ASJ_AFX_RELAY set (a repository variable; tools/afx-relay is the Worker), the
# runner fetches the same pages through Cloudflare instead. Unset: AFX directly.
$AfxBase = if ($env:ASJ_AFX_RELAY) { $env:ASJ_AFX_RELAY.TrimEnd('/') } else { 'https://afx.kwayisi.org' }

# AFX exchange slug -> the countries it serves. BRVM is the regional WAEMU exchange, so
# eight countries legitimately share one listing table.
$EXCHANGES = @(
  @{ slug='nse';  code='NSE';   name='Nairobi Securities Exchange';        countries=@('ke') },
  @{ slug='ngx';  code='NGX';   name='Nigerian Exchange Group';            countries=@('ng') },
  @{ slug='jse';  code='JSE';   name='Johannesburg Stock Exchange';        countries=@('za') },
  @{ slug='gse';  code='GSE';   name='Ghana Stock Exchange';               countries=@('gh') },
  @{ slug='use';  code='USE';   name='Uganda Securities Exchange';         countries=@('ug') },
  @{ slug='zse';  code='ZSE';   name='Zimbabwe Stock Exchange';            countries=@('zw') },
  # AFX publishes ten exchanges and this list used seven. Botswana was left on a
  # hand-seeded block from March, 166 days old by 28 August, while bse was sitting
  # there the whole time; Zambia and Malawi had no market panel at all.
  @{ slug='bse';  code='BSE';   name='Botswana Stock Exchange';            countries=@('bw') },
  @{ slug='luse'; code='LuSE';  name='Lusaka Securities Exchange';         countries=@('zm') },
  @{ slug='mse';  code='MSE';   name='Malawi Stock Exchange';              countries=@('mw') },
  @{ slug='brvm'; code='BRVM';  name='Bourse Regionale des Valeurs Mobilieres'; countries=@('ci','bj','bf','ml','ne','sn','tg','gw') }
)

# Names the exchanges leave out, and Harare's ISINs (see the note in the file).
$NAMES = [IO.File]::ReadAllText((Join-Path $root 'data\market-names.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json

function Get-Page([string]$url, [string]$post, [string]$fixture, [string]$agent = $UA) {
  if ($FixtureDir) {
    $file = Join-Path $FixtureDir $fixture
    if (-not (Test-Path -LiteralPath $file)) { throw "no saved page $fixture" }
    return [IO.File]::ReadAllText($file, [Text.Encoding]::UTF8)
  }
  # Retries with backoff. Every exchange timed out at exactly 25s on the GitHub runner
  # on 27 August while the same URLs answered instantly from a home connection. That is
  # the signature of a host that drops datacenter traffic rather than refusing it, but
  # it is also what a slow first byte looks like, so give it real attempts before
  # concluding the source is unreachable.
  $lastErr = $null
  for ($attempt = 1; $attempt -le $Retries; $attempt++) {
    try {
      $req = [Net.HttpWebRequest]::Create($url)
      $req.UserAgent = $agent
      $req.Timeout = $TimeoutSec * 1000
      $req.ReadWriteTimeout = $TimeoutSec * 1000
      $req.AllowAutoRedirect = $true
      $req.KeepAlive = $false
      if ($post) {
        $req.Method = 'POST'; $req.ContentType = 'application/json'
        $bytes = [Text.Encoding]::UTF8.GetBytes($post)
        $body = $req.GetRequestStream(); try { $body.Write($bytes, 0, $bytes.Length) } finally { $body.Close() }
      }
      $resp = $req.GetResponse()
      try {
        $sr = New-Object IO.StreamReader($resp.GetResponseStream(), [Text.Encoding]::UTF8)
        return $sr.ReadToEnd()
      } finally { $resp.Close() }
    } catch {
      $lastErr = $_
      if ($attempt -lt $Retries) { Start-Sleep -Seconds (3 * $attempt) }
    }
  }
  throw $lastErr
}

function Get-Listings([string]$html) {
  # The listing table is the one headed Ticker / Name / Volume / Price / Change. AFX's
  # minified HTML now omits that table's closing tag, so "the widest <table>...</table>"
  # found the Top Gainers box instead, and from 22 September every exchange "failed" -
  # or, worse, shipped a day's biggest movers as its listings. Take it from its header
  # to the next closing tag, or to the end of the page.
  $start = $html.IndexOf('<th>Ticker', [StringComparison]::OrdinalIgnoreCase)
  if ($start -lt 0) { return @() }
  $start = $html.LastIndexOf('<table', $start, [StringComparison]::OrdinalIgnoreCase)
  $end = $html.IndexOf('</table>', $start, [StringComparison]::OrdinalIgnoreCase)
  $main = if ($end -gt $start) { $html.Substring($start, $end - $start) } else { $html.Substring($start) }
  $rows = New-Object System.Collections.Generic.List[object]
  # Ticker cell, name cell, volume, price, change. Volume and change can be empty for a
  # listing that did not trade.
  $rx = '(?is)<tr>\s*<td><a[^>]*>([A-Z0-9\.\-]{1,14})</a>\s*<td><a[^>]*>([^<]*)</a>\s*<td[^>]*>([^<]*)<td[^>]*>([^<]*)<td[^>]*>([^<]*)'
  foreach ($m in [regex]::Matches($main, $rx)) {
    $ticker = $m.Groups[1].Value.Trim()
    $name   = [Net.WebUtility]::HtmlDecode($m.Groups[2].Value).Trim()
    $priceS = ($m.Groups[4].Value -replace '[^\d\.\-]', '')
    $chgS   = ($m.Groups[5].Value -replace '[^\d\.\-]', '')
    if (-not $ticker -or -not $priceS) { continue }
    $price = 0.0; $chg = 0.0
    if (-not [double]::TryParse($priceS, [ref]$price)) { continue }
    if ($price -le 0) { continue }
    [void][double]::TryParse($chgS, [ref]$chg)
    # AFX publishes an absolute move; the panel wants a percentage.
    $prev = $price - $chg
    $pct = if ($prev -gt 0) { [Math]::Round(($chg / $prev) * 100, 2) } else { 0.0 }
    $rows.Add([pscustomobject]@{ t = $ticker; name = $name; price = $price; change = $pct })
  }
  return $rows
}

function New-Row([string]$ticker, [string]$name, [double]$price, [double]$pct) {
  [pscustomobject]@{ t = $ticker; name = $name; price = $price; change = [Math]::Round($pct, 2) }
}
function Get-Name([string]$exchange, [string]$ticker) {
  $list = $NAMES.$exchange
  if ($list -and $list.PSObject.Properties[$ticker]) { return [string]$list.$ticker }
  return ''
}
# pwsh hands back a [datetime] where Windows PowerShell gives the string.
function Get-DayText($value) {
  if ($value -is [datetime]) { return $value.ToString('yyyy-MM-dd') }
  $m = [regex]::Match([string]$value, '^\d{4}-\d{2}-\d{2}')
  if ($m.Success) { return $m.Value }
  return ''
}
# "1 200", "-0,18" and "1,592.00" as numbers. $comma: the comma is the decimal point.
function Read-Number([string]$text, [bool]$comma) {
  $s = [Net.WebUtility]::HtmlDecode($text) -replace '[^\d.,\-]', ''
  if ($comma) { $s = $s -replace ',', '.' } else { $s = $s -replace ',', '' }
  $n = 0.0
  if ([double]::TryParse($s, [Globalization.NumberStyles]::Float, $Inv, [ref]$n)) { return $n }
  return $null
}
function Get-Cells([string]$row) {
  @([regex]::Matches($row, '(?is)<td[^>]*>(.*?)</td>') | ForEach-Object {
    ([Net.WebUtility]::HtmlDecode(($_.Groups[1].Value -replace '<[^>]+>', ' ')) -replace '\s+', ' ').Trim()
  })
}

# The exchanges' own data. Each reader returns the rows and the day they are from; "min" is
# the fewest rows that can be the whole list.
$OFFICIAL = @{
  ngx = @{ min = 80; page = 'https://ngxgroup.com/exchange/data/equities-price-list/'
    url = 'https://doclib.ngxgroup.com/REST/api/statistics/equities/?market=&sector=&orderby=&pageSize=400&pageNo=0'
    read = { param($text)
      $rows = @(); $day = ''
      foreach ($x in ($text | ConvertFrom-Json)) {
        $d = Get-DayText $x.TradeDate; if ($d -gt $day) { $day = $d }
        $price = if ($x.ClosePrice) { [double]$x.ClosePrice } else { [double]$x.PrevClosingPrice }
        if (-not $x.Symbol -or $price -le 0) { continue }
        $pct = if ($null -ne $x.PercChange) { [double]$x.PercChange } else { 0.0 }
        $rows += New-Row $x.Symbol (Get-Name 'NGX' $x.Symbol) $price $pct
      }
      @{ rows = $rows; asOf = $day } } }
  brvm = @{ min = 30; page = 'https://www.brvm.org/fr/cours-actions/0'; url = 'https://www.brvm.org/fr/cours-actions/0'
    read = { param($text)
      $plain = [Net.WebUtility]::HtmlDecode(($text -replace '<[^>]+>', ' ')) -replace '\s+', ' '
      # Accented letters are matched loosely, so a page decoded as Latin-1 still reads.
      $u = [regex]::Match($plain, 'mise .{1,2} jour : [A-Za-z]+,? (?<d>\d{1,2}) (?<m>[^\s,]+),? (?<y>\d{4})')
      $mon = 0; $fr = @('^jan', '^f', '^mar', '^avr', '^mai', '^juin', '^juil', '^ao', '^sep', '^oct', '^nov', '^d')
      if ($u.Success) { for ($i = 0; $i -lt 12; $i++) { if ($u.Groups['m'].Value -match $fr[$i]) { $mon = $i + 1; break } } }
      $day = if ($mon) { '{0}-{1:00}-{2:00}' -f $u.Groups['y'].Value, $mon, [int]$u.Groups['d'].Value } else { '' }
      $rows = @()
      foreach ($m in [regex]::Matches($text, '(?is)<tr[^>]*>.*?</tr>')) {
        $c = @(Get-Cells $m.Value)
        if ($c.Count -ne 7 -or $c[0] -notmatch '^[A-Z]{3,6}$') { continue }
        $price = Read-Number $c[5] $true; $pct = Read-Number $c[6] $true
        if (-not $price -or $null -eq $pct) { continue }
        $rows += New-Row $c[0] (Get-Name 'BRVM' $c[0]) $price $pct
      }
      @{ rows = $rows; asOf = $day } } }
  mse = @{ min = 10; page = 'https://www.mse.co.mw/'; url = 'https://www.mse.co.mw/'
    read = { param($text)
      $plain = [Net.WebUtility]::HtmlDecode(($text -replace '<[^>]+>', ' ')) -replace '\s+', ' '
      $m = [regex]::Match($plain, 'Stats as at (\d{1,2} [A-Za-z]+ \d{4})')
      $d = [datetime]::MinValue; $day = ''
      if ($m.Success -and [datetime]::TryParseExact($m.Groups[1].Value, 'd MMMM yyyy', $Inv, 'None', [ref]$d)) { $day = $d.ToString('yyyy-MM-dd') }
      $rows = @()
      # Companies only: the same page lists treasury notes (TN888) and the indices in
      # tables of the same shape, but only a company links to its own page.
      foreach ($r in [regex]::Matches($text, '(?is)<tr[^>]*>.*?</tr>')) {
        if ($r.Value -notmatch '/company/') { continue }
        $c = @(Get-Cells $r.Value)
        if ($c.Count -ne 5 -or $c[0] -notmatch '^[A-Z]{2,12}$') { continue }
        $price = Read-Number $c[1] $false; $pct = Read-Number $c[2] $false
        if (-not $price -or $null -eq $pct) { continue }
        $rows += New-Row $c[0] (Get-Name 'MSE' $c[0]) $price $pct
      }
      @{ rows = $rows; asOf = $day } } }
  zse = @{ min = 20; page = 'https://www.zse.co.zw/price-sheet/'; url = 'https://ds88jcmqc11je.cloudfront.net/api/fetch/price-sheet?exchange=ZSE'
    read = { param($text)
      $rows = @(); $day = ''
      foreach ($x in ($text | ConvertFrom-Json).data) {
        $ticker = $NAMES.zseIsin.PSObject.Properties[[string]$x.isin]
        if (-not $ticker -or -not $x.closePrice) { continue }
        $s = @($x.statsDate); if ($s.Count -ge 3) { $d = '{0}-{1:00}-{2:00}' -f $s[0], $s[1], $s[2]; if ($d -gt $day) { $day = $d } }
        # The price sheet is in cents.
        $rows += New-Row $ticker.Value (Get-Name 'ZSE' $ticker.Value) ([double]$x.closePrice / 100) ([double]$x.percentageChange)
      }
      @{ rows = $rows; asOf = $day } } }
  bse = @{ min = 15; page = 'https://www.bse.co.bw/'; url = 'https://apis.bse.co.bw/api/v1/market-overview'; post = 'board=domestic'
    read = { param($text)
      $rows = @(); $day = ''
      foreach ($x in ($text | ConvertFrom-Json).domestic) {
        $ticker = ([string]$x.instrid -split '-')[0]
        $price = Read-Number ([string]$x.details.price) $false
        if (-not $ticker -or -not $price) { continue }
        $d = Get-DayText $x.details.statdate; if ($d -gt $day) { $day = $d }
        $rows += New-Row $ticker (Get-Name 'BSE' $ticker) $price ([double]$x.details.percentage_change)
      }
      @{ rows = $rows; asOf = $day } } }
}

# What the site shows now: the yardstick for the checks, and what is kept when a source fails.
$published = $null
if (Test-Path $outPath) { $published = [IO.File]::ReadAllText($outPath, [Text.Encoding]::UTF8) | ConvertFrom-Json }

# Why a list may not be published, or '' when it may.
function Test-Listing($Rows, [string]$AsOf, [int]$Min, $Old, [bool]$ClosedOnly) {
  if (@($Rows).Count -lt $Min) { return "only $(@($Rows).Count) companies (expected $Min or more)" }
  if ($AsOf -notmatch '^\d{4}-\d{2}-\d{2}$') { return 'no session date' }
  if ($AsOf -gt $today) { return "dated $AsOf, in the future" }
  # The last of these exchanges shuts at 15:00 UTC; before that, today's prices still move.
  if ($ClosedOnly -and $AsOf -eq $today -and $now.Hour -lt 16) { return "today's session is not over" }
  if (-not $Old) { return '' }
  $was = Get-DayText $Old.asOf
  if ($was -and $AsOf -lt $was) { return "dated $AsOf, older than the $was prices on the site" }
  # A change of unit (cents for dollars) moves every price at once. No market does that.
  if ($was -and ([datetime]::ParseExact($AsOf, 'yyyy-MM-dd', $Inv) - [datetime]::ParseExact($was, 'yyyy-MM-dd', $Inv)).TotalDays -le 30) {
    $ratios = @()
    foreach ($c in $Old.companies) {
      $r = @($Rows | Where-Object { $_.t -eq $c.t })[0]
      if ($r -and [double]$c.cap -gt 0) { $ratios += $r.price / [double]$c.cap }
    }
    if ($ratios.Count -ge 3) {
      $mid = @($ratios | Sort-Object)[[Math]::Floor($ratios.Count / 2)]
      if ($mid -lt 0.5 -or $mid -gt 2) { return ('prices are {0:0.##} times the last ones (has the unit changed?)' -f $mid) }
    }
  }
  return ''
}

# AFX lists 100 companies a page. Only the first was read until 25 Dec 2026, so Lagos (146
# listings) and Johannesburg (451) showed the biggest movers of A to O and A to C. If a later
# page fails, the list is not whole and is not used.
function Get-AfxListings([string]$slug) {
  $all = New-Object System.Collections.Generic.List[object]; $have = @{}; $asOf = $today
  for ($page = 1; $page -le 9; $page++) {
    $url = "$AfxBase/$slug/" + $(if ($page -gt 1) { "?page=$page" })
    $html = Get-Page $url '' ("afx-$slug" + $(if ($page -gt 1) { "-$page" }) + '.html')
    if ($page -eq 1) {
      # The day the prices are from, as the page states it: a run on a Saturday reads Friday's.
      $stamp = [regex]::Match($html, '<time id=u datetime=(\d{4}-\d{2}-\d{2})')
      if ($stamp.Success -and $stamp.Groups[1].Value -le $today) { $asOf = $stamp.Groups[1].Value }
    }
    $new = 0
    foreach ($r in @(Get-Listings $html)) { if (-not $have.ContainsKey($r.t)) { $have[$r.t] = 1; $all.Add($r); $new++ } }
    $listed = [regex]::Matches($html, '(?i)<tr>\s*<td><a[^>]*>[A-Z0-9\.\-]{1,14}</a>\s*<td><a').Count
    if ($listed -lt 100 -or -not $new) { break }
    if (-not $FixtureDir) { Start-Sleep -Milliseconds $DelayMs }
  }
  return @{ rows = $all.ToArray(); asOf = $asOf }
}

$today = $now.ToString('yyyy-MM-dd')
$result = [ordered]@{}
$okExchanges = 0
$failed = New-Object System.Collections.Generic.List[string]
$consecutiveFailures = 0

foreach ($ex in $EXCHANGES) {
  $wanted = @($ex.countries)
  if ($Only) {
    $want = @($Only | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $wanted = @($wanted | Where-Object { $want -contains $_ })
    if (-not $wanted.Count) { continue }
  }
  $old = if ($published) { $published.([string]$ex.countries[0]) } else { $null }
  $got = $null; $source = ''; $from = ''

  $own = $OFFICIAL[$ex.slug]
  if ($own) {
    try {
      $read = & $own.read (Get-Page $own.url $own.post "$($ex.slug).txt" $UaOwn)
      $why = Test-Listing $read.rows $read.asOf $own.min $old $true
      if ($why) { Write-Host ("  {0,-6} own site not used: {1}" -f $ex.slug, $why) -ForegroundColor DarkYellow }
      else { $got = $read; $source = $own.page; $from = 'own site' }
    } catch { Write-Host ("  {0,-6} own site failed: {1}" -f $ex.slug, $_.Exception.Message.Split("`n")[0]) -ForegroundColor DarkYellow }
  }
  if (-not $got) {
    if ($consecutiveFailures -ge $MaxConsecutiveFailures) {
      Write-Host ("  {0,-6} SKIPPED: AFX unreachable ({1} consecutive failures)" -f $ex.slug, $consecutiveFailures) -ForegroundColor DarkYellow
      $failed.Add($ex.slug); continue
    }
    try { $read = Get-AfxListings $ex.slug } catch {
      Write-Host ("  {0,-6} AFX FETCH FAILED: {1}" -f $ex.slug, $_.Exception.Message.Split("`n")[0]) -ForegroundColor Red
      $failed.Add($ex.slug); $consecutiveFailures++; continue
    }
    $consecutiveFailures = 0
    $why = Test-Listing $read.rows $read.asOf 1 $old $false
    if ($why) {
      Write-Host ("  {0,-6} AFX not used: {1}" -f $ex.slug, $why) -ForegroundColor DarkYellow
      $failed.Add($ex.slug); continue
    }
    $got = $read; $source = "https://afx.kwayisi.org/$($ex.slug)/"; $from = 'AFX'
  }
  $okExchanges++
  # Largest movers first, so a small panel shows the day's actual action. A move past 50% is
  # a share split or a slip and app.js hides it, so it may not take a place here either.
  $top = @($got.rows | Where-Object { [Math]::Abs($_.change) -le 50 } |
    Sort-Object @{ Expression = { [Math]::Abs($_.change) }; Descending = $true }, @{ Expression = { $_.t } } | Select-Object -First $PerCountry)
  foreach ($c in $wanted) {
    $result[[string]$c] = @{
      exchange  = $ex.code
      name      = $ex.name
      sourceUrl = $source
      asOf      = $got.asOf
      companies = @($top | ForEach-Object { @{ t = $_.t; name = $_.name; cap = $_.price; change = $_.change } })
    }
  }
  Write-Host ("  {0,-6} {1,3} listings from {2}, {3} -> {4}" -f $ex.slug, @($got.rows).Count, $from, $got.asOf, ($wanted -join ',')) -ForegroundColor Green
  if (-not $FixtureDir) { Start-Sleep -Milliseconds $DelayMs }
}

if ($okExchanges -eq 0) {
  Write-Host '[markets] every exchange failed - network or layout change, not a market holiday' -ForegroundColor Red
  exit 1
}

Write-Host ''
# Retire a price block nobody can refresh. AFX carries ten exchanges; EGX, SGBV and
# BVMAC are not among them, so Egypt, Algeria and Equatorial Guinea were left on
# hand-seeded blocks that aged in place - Egypt's was 313 days old by 22 September 2026.
#
# The app already labels a stale block honestly ("reference company size, no live price
# claim"), but a company list from ten months ago is not reference data either: firms
# list, delist and merge. Past the cutoff the block is dropped and the panel falls back
# to naming the exchange, which is the last thing about it that is still true.
$carried = 0
$dropped = 0
if ($published) {
  $cutoff = $now.AddDays(-$MaxBlockAgeDays)
  foreach ($p in $published.PSObject.Properties) {
    if ($result.Contains([string]$p.Name)) { continue }   # refreshed above
    $asOf = [datetime]::MinValue
    # pwsh read the day as a [datetime] and wrote it back with a time ("2026-12-24T00:00:00").
    $p.Value.asOf = Get-DayText $p.Value.asOf
    $parsed = [datetime]::TryParse($p.Value.asOf, $Inv, [Globalization.DateTimeStyles]::AssumeUniversal, [ref]$asOf)
    if ($parsed -and $asOf -ge $cutoff) { $result[[string]$p.Name] = $p.Value; $carried++ }
    else { $dropped++ }
  }
}
# Written after the carry above, not before it: the file used to be saved first and then
# read back as "previous", so a country whose exchange did not answer that day lost its
# company list (found 24 Dec 2026).
[IO.File]::WriteAllText($outPath, ($result | ConvertTo-Json -Depth 8), (New-Object Text.UTF8Encoding($false)))
if ($carried -or $dropped) {
  Write-Host "[markets] carried $carried block(s) this run cannot refresh, dropped $dropped past $MaxBlockAgeDays days" -ForegroundColor DarkGray
}
Write-Host "[markets] $okExchanges exchange(s) -> $($result.Count) countries, asOf $today -> data/markets.json" -ForegroundColor Green
if ($failed.Count) { Write-Host "[markets] failed: $($failed -join ', ')" -ForegroundColor DarkYellow }
exit 0
