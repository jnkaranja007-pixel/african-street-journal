#Requires -Version 5.1
# Tells the search engines about new stories, so they are read within hours rather than
# whenever an engine next visits. Best effort: it never throws or exits non-zero, because a
# search ping must never fail the desk.
#   (no switch)          the English stories of the last 48 hours, after the desk's run
#   -Languages 'fr pt'   the translated ones, after the language run (only since 28 Dec 2026:
#                        until then no engine was told about 1,000 pages a night)
param([int]$Hours = 48, [string]$Languages = '', [int]$WaitMinutes = 8)
$ErrorActionPreference = 'Continue'
$site = 'https://africanstreetjournal.com'

# The story addresses in a news sitemap, newest first, without those older than $Cutoff.
function Get-NewsUrls([string]$Path, [datetime]$Cutoff) {
  if (-not (Test-Path $Path)) { return }
  [xml]$x = [IO.File]::ReadAllText((Resolve-Path $Path), [Text.Encoding]::UTF8)
  foreach ($u in $x.urlset.url) {
    $d = $u.news.publication_date
    $when = [DateTime]::MinValue
    if ($d -and [DateTime]::TryParse([string]$d, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal, [ref]$when) -and $when -lt $Cutoff) { continue }
    [string]$u.loc
  }
}

# The best first: every country's first story before any country's second. Bing takes 100
# addresses a day and an edition has about 250 stories. Until 28 Dec 2026 the newest went, so
# a day's lead stories could stay out and one busy country could fill the list. The address
# ends with the first six characters of the story's id (Get-StorySlug).
function Select-BestFirst($Urls, $State) {
  $place = @{}
  foreach ($p in $State.byCountry.PSObject.Properties) {
    $n = 0
    foreach ($s in @($p.Value)) {
      $n++
      $id = [string]$s.articleId
      if ($id.Length -lt 6) { continue }
      $rank = if ([int]$s.countryRank -gt 0) { [int]$s.countryRank } else { $n }
      $score = 0.0
      [void][double]::TryParse([string]$s.selectionScore, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$score)
      $place["$($p.Name)-$($id.Substring(0, 6))"] = @($rank, $score)
    }
  }
  $i = 0
  $Urls | ForEach-Object {
    $i++
    $m = [regex]::Match([string]$_, '/([a-z]{2})/[^/]*-([0-9a-f]{6})/$')
    $at = $place["$($m.Groups[1].Value)-$($m.Groups[2].Value)"]
    [pscustomobject]@{ url = [string]$_; rank = $(if ($at) { $at[0] } else { 99 }); score = $(if ($at) { $at[1] } else { 0.0 }); order = $i }
  } | Sort-Object rank, @{ Expression = 'score'; Descending = $true }, order | ForEach-Object { $_.url }
}

if ($MyInvocation.InvocationName -eq '.') { return }   # the test reads the functions only

try {
  $keyFile = Get-ChildItem -File -Filter '*.txt' | Where-Object { $_.BaseName -match '^[0-9a-f]{32}$' } | Select-Object -First 1
  if (-not $keyFile) { Write-Host 'IndexNow: no key file at site root; skipping.'; exit 0 }
  $key = $keyFile.BaseName
  $cutoff = (Get-Date).ToUniversalTime().AddHours(-$Hours)
  if ($Languages) {
    $folders = @{ so = 'soomaali' }
    $stories = @(foreach ($l in ($Languages -split '[\s,]+' | Where-Object { $_ -match '^[a-z]{2}$' })) {
        $f = if ($folders[$l]) { $folders[$l] } else { $l }
        Get-NewsUrls "$f/news-sitemap.xml" $cutoff
      })
    $urls = $stories
  } else {
    $stories = @(Get-NewsUrls 'news-sitemap.xml' $cutoff)
    $urls = @("$site/") + $stories
  }
  $urls = @($urls | Select-Object -Unique -First 9999)
  if (-not $stories.Count) { Write-Host 'IndexNow: no new stories.'; exit 0 }

  # The pages take some minutes to go live after the push. An engine that comes at once
  # finds a missing page, and a missing page is not looked at again for days.
  $until = (Get-Date).AddMinutes($WaitMinutes)
  while ($true) {
    $live = 0
    try { $live = [int](Invoke-WebRequest -Uri $stories[0] -Method Head -TimeoutSec 20 -UseBasicParsing).StatusCode } catch {}
    if ($live -eq 200) { break }
    if ((Get-Date) -ge $until) { Write-Host "IndexNow: $($stories[0]) is not live after $WaitMinutes minutes; told anyway"; break }
    Start-Sleep -Seconds 20
  }

  $body = @{ host = 'africanstreetjournal.com'; key = $key; keyLocation = "$site/$key.txt"; urlList = $urls } | ConvertTo-Json -Depth 4
  Write-Host "IndexNow: submitting $($urls.Count) URLs"
  # api.indexnow.org answers for Bing. From 16 Nov 2026 (and likely before) it returned
  # 403 "UserForbiddedToAccessSite" on every run while Yandex accepted the same key, so
  # the ping goes to each engine on its own, and a refusal prints the engine's reason.
  # (28 Dec 2026: www.bing.com/indexnow says the same; Seznam takes the key.)
  foreach ($endpoint in 'https://api.indexnow.org/indexnow', 'https://yandex.com/indexnow', 'https://search.seznam.cz/indexnow') {
    try {
      $resp = Invoke-WebRequest -Uri $endpoint -Method Post -ContentType 'application/json; charset=utf-8' -Body $body -TimeoutSec 30 -UseBasicParsing -SkipHttpErrorCheck
      $why = if ([int]$resp.StatusCode -ge 400) { ' ' + ([string]$resp.Content).Trim() } else { '' }
      if ($why.Length -gt 220) { $why = $why.Substring(0, 220) }
      Write-Host "IndexNow: $(([uri]$endpoint).Host) HTTP $($resp.StatusCode)$why"
    } catch { Write-Host "IndexNow: $(([uri]$endpoint).Host) request failed - $($_.Exception.Message)" }
  }
  if ($Languages) { exit 0 }   # Bing's own quota below goes to the English stories

  # Bing's own URL Submission API. The IndexNow pings do reach Bing (Yandex shares every
  # ping with it: 1,700 URLs listed in Bing Webmaster Tools by 9 Dec 2026, despite the
  # 403 above), but on 9 Dec Bing had indexed 195 pages and none of the stories; it
  # listed them as "Discovered but not crawled", because few sites link here yet. A URL
  # submitted through this API is fetched within the day. The quota (100 a day on 9 Dec)
  # is shared with the manual form in Bing Webmaster Tools, so the best stories go
  # first (Select-BestFirst). Off until the owner adds the BING_WEBMASTER_API_KEY secret (Bing Webmaster
  # Tools, Settings, API access). The API wants the key in the query string; it is
  # never printed.
  $bingKey = ([string]$env:BING_WEBMASTER_API_KEY) -replace '[^A-Za-z0-9]', ''
  if ($bingKey) {
    $api = 'https://ssl.bing.com/webmaster/api.svc/json'
    $siteParam = [uri]::EscapeDataString("$site/")
    $left = 0
    try {
      $quota = Invoke-RestMethod -Uri "$api/GetUrlSubmissionQuota?siteUrl=$siteParam&apikey=$bingKey" -TimeoutSec 30
      $left = [int]$quota.d.DailyQuota
      Write-Host "Bing submission: $left URLs left in today's quota"
    } catch {
      Write-Host "Bing submission: quota check failed - $(([string]$_.Exception.Message).Replace($bingKey, '***'))"
    }
    # Stories only: the homepage and country pages are already in Bing's index.
    $best = $stories
    try { $best = @(Select-BestFirst $stories ([IO.File]::ReadAllText((Resolve-Path 'data/briefs-state.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json)) } catch { Write-Host "Bing submission: could not read the edition, newest first - $($_.Exception.Message)" }
    $fresh = @($best | Select-Object -Unique -First $left)
    if ($fresh.Count) {
      $bingBody = @{ siteUrl = "$site/"; urlList = $fresh } | ConvertTo-Json -Depth 4
      try {
        $resp = Invoke-WebRequest -Uri "$api/SubmitUrlbatch?apikey=$bingKey" -Method Post -ContentType 'application/json; charset=utf-8' -Body $bingBody -TimeoutSec 60 -UseBasicParsing -SkipHttpErrorCheck
        $why = if ([int]$resp.StatusCode -ge 400) { ' ' + ([string]$resp.Content).Trim().Replace($bingKey, '***') } else { '' }
        if ($why.Length -gt 220) { $why = $why.Substring(0, 220) }
        Write-Host "Bing submission: sent $($fresh.Count) stories, HTTP $($resp.StatusCode)$why"
      } catch {
        Write-Host "Bing submission: request failed - $(([string]$_.Exception.Message).Replace($bingKey, '***'))"
      }
    }
  }
} catch {
  Write-Host "IndexNow: request failed - $($_.Exception.Message)"
}
exit 0
