# Pings IndexNow (Bing, Yandex, Seznam, Naver...) with the homepage, feed and every
# story published in the last 48 hours, so new pages are crawled within hours rather
# than whenever the engines next visit. Best-effort: it never throws or exits non-zero,
# because a search ping must never fail the desk.
param([int]$Hours = 48)
$ErrorActionPreference = 'Continue'
try {
  $keyFile = Get-ChildItem -File -Filter '*.txt' | Where-Object { $_.BaseName -match '^[0-9a-f]{32}$' } | Select-Object -First 1
  if (-not $keyFile) { Write-Host 'IndexNow: no key file at site root; skipping.'; exit 0 }
  $key = $keyFile.BaseName
  $site = 'https://africanstreetjournal.com'
  $urls = New-Object System.Collections.Generic.List[string]
  $urls.Add("$site/")
  $cutoff = (Get-Date).ToUniversalTime().AddHours(-$Hours)
  if (Test-Path news-sitemap.xml) {
    [xml]$x = Get-Content news-sitemap.xml -Raw -Encoding utf8
    foreach ($u in $x.urlset.url) {
      $d = $u.news.publication_date
      $when = [DateTime]::MinValue
      if ($d -and [DateTime]::TryParse([string]$d, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AdjustToUniversal, [ref]$when) -and $when -lt $cutoff) { continue }
      if ($urls.Count -ge 10000) { break }
      $urls.Add([string]$u.loc)
    }
  }
  $body = @{ host = 'africanstreetjournal.com'; key = $key; keyLocation = "$site/$key.txt"; urlList = @($urls | Select-Object -Unique) } | ConvertTo-Json -Depth 4
  Write-Host "IndexNow: submitting $($urls.Count) URLs"
  # api.indexnow.org answers for Bing. From 16 Nov 2026 (and likely before) it returned
  # 403 "UserForbiddedToAccessSite" on every run while Yandex accepted the same key, so
  # the ping goes to each engine on its own, and a refusal prints the engine's reason.
  foreach ($endpoint in 'https://api.indexnow.org/indexnow', 'https://yandex.com/indexnow') {
    try {
      $resp = Invoke-WebRequest -Uri $endpoint -Method Post -ContentType 'application/json; charset=utf-8' -Body $body -TimeoutSec 30 -UseBasicParsing -SkipHttpErrorCheck
      $why = if ([int]$resp.StatusCode -ge 400) { ' ' + ([string]$resp.Content).Trim() } else { '' }
      if ($why.Length -gt 220) { $why = $why.Substring(0, 220) }
      Write-Host "IndexNow: $(([uri]$endpoint).Host) HTTP $($resp.StatusCode)$why"
    } catch { Write-Host "IndexNow: $(([uri]$endpoint).Host) request failed - $($_.Exception.Message)" }
  }

  # Bing's own URL Submission API. The IndexNow pings do reach Bing (Yandex shares every
  # ping with it: 1,700 URLs listed in Bing Webmaster Tools by 9 Dec 2026, despite the
  # 403 above), but on 9 Dec Bing had indexed 195 pages and none of the stories; it
  # listed them as "Discovered but not crawled", because few sites link here yet. A URL
  # submitted through this API is fetched within the day. The quota (100 a day on 9 Dec)
  # is shared with the manual form in Bing Webmaster Tools, so the newest stories go
  # first. Off until the owner adds the BING_WEBMASTER_API_KEY secret (Bing Webmaster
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
    $fresh = @($urls | Select-Object -Skip 1 -Unique | Select-Object -First $left)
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
