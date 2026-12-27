#Requires -Version 5.1
# The morning email: which stories go in it, what it looks like, and the page where a
# reader signs up (/email/). Used by send-newsletter.ps1, which sends it, and by
# build-static-pages.ps1, which shows the day's email on the sign-up page.
#
# Kit (kit.com) holds the list, the confirmation, the unsubscribe link and the postal
# address. Everything appears once data/social-config.js names the sign-up form (kitForm);
# until then there is no page, no link and no form.
# Needs story-shape.ps1 (Get-IsoInstant, Get-StorySlug, Test-StoryIsRenderable).

function Get-KitForm([string]$Root) {
  $path = Join-Path $Root 'data\social-config.js'
  if (-not (Test-Path $path)) { return '' }
  $m = [regex]::Match([IO.File]::ReadAllText($path), "kitForm:\s*'(\d{4,12})'")
  if ($m.Success) { return $m.Groups[1].Value }
  return ''
}

# One new story from each of -Max countries, in the order the desk ranked that day's front
# page; stories it did not rank follow by their own score.
function Get-MailStories {
  param($State, $Names, [string]$BaseUrl, [int]$Max = 6, [int]$Hours = 24, [datetime]$Now = [datetime]::UtcNow, [scriptblock]$HasPage)
  $inv = [Globalization.CultureInfo]::InvariantCulture
  $cutoff = $Now.AddHours(-$Hours)
  $ranked = [string](@($State.byCountry.PSObject.Properties | ForEach-Object { $_.Value } | Where-Object { $_.frontRankOn } | ForEach-Object { Get-IsoDay $_.frontRankOn } | Sort-Object) | Select-Object -Last 1)
  $rows = foreach ($prop in $State.byCountry.PSObject.Properties) {
    $code = $prop.Name
    foreach ($b in @($prop.Value | Where-Object { Test-StoryIsRenderable $_ })) {
      $pub = Get-IsoInstant $b.published
      if (-not $pub) { continue }
      try { $when = [DateTimeOffset]::Parse($pub, $inv).UtcDateTime } catch { continue }
      if ($when -lt $cutoff -or $when -gt $Now.AddHours(1)) { continue }
      $slug = Get-StorySlug $b.headline ([string]$b.articleId)
      if ($HasPage -and -not (& $HasPage $code $slug)) { continue }
      $score = 0.0
      if ($null -ne $b.selectionScore) { [void][double]::TryParse([string]$b.selectionScore, [Globalization.NumberStyles]::Float, $inv, [ref]$score) }
      $front = 0
      if (-not $ranked -or (Get-IsoDay $b.frontRankOn) -ne $ranked -or -not [int]::TryParse([string]$b.frontRank, [ref]$front) -or $front -lt 1) { $front = 9999 }
      [pscustomobject]@{ front = $front; code = $code; country = $(if ($Names[$code]) { [string]$Names[$code] } else { $code.ToUpperInvariant() })
        headline = [string]$b.headline; dek = [string]$b.dek; url = "$BaseUrl/$code/$slug/"; score = $score; id = [string]$b.articleId }
    }
  }
  $seen = @{}
  $out = foreach ($r in @($rows | Sort-Object -Property @{ Expression = { $_.front } }, @{ Expression = { $_.score }; Descending = $true }, @{ Expression = { $_.id } })) {
    if ($seen.ContainsKey($r.code)) { continue }
    $seen[$r.code] = $true
    $r
    if ($seen.Count -ge $Max) { break }
  }
  return $out
}

# "Sudan: food inflation passes 102%", but not "Sudan: Sudan's food inflation passes 102%".
function Get-MailSubject($Lead) {
  $s = [string]$Lead.headline
  # Headlines write Ivory Coast; the label is Cote d'Ivoire.
  $named = $s.IndexOf([string]$Lead.country, [StringComparison]::OrdinalIgnoreCase) -ge 0 -or ($Lead.code -eq 'ci' -and $s -match 'Ivory Coast|Ivorian')
  if (-not $named) { $s = "$($Lead.country): $s" }
  if ($s.Length -gt 110) { $s = $s.Substring(0, 107).TrimEnd() + '...' }
  return $s
}

# Text inside the email. Kit reads {{ }} as its own tags, so a brace is written as a number.
function ConvertTo-MailText([string]$s) {
  return [Net.WebUtility]::HtmlEncode($s.Trim()).Replace('{', '&#123;').Replace('}', '&#125;')
}

# Styles are written on each line because mail programs drop a style sheet.
function Get-MailHtml($Stories, [string]$DateLine, [string]$BaseUrl) {
  $sans = "font-family:-apple-system,'Segoe UI',Roboto,Arial,sans-serif"
  $serif = "font-family:Georgia,'Times New Roman',serif"
  $sb = New-Object System.Text.StringBuilder
  [void]$sb.Append("<div style=""max-width:600px;color:#1c1a17"">")
  [void]$sb.Append("<p style=""margin:0;$serif;font-size:24px;line-height:1.2""><a href=""$BaseUrl/"" style=""color:#1c1a17;text-decoration:none""><em>The</em> <b>African Street</b> <b style=""color:#2e6b30"">Journal</b></a></p>")
  [void]$sb.Append("<p style=""margin:4px 0 0;$sans;font-size:14px;line-height:1.5;color:#5f5a52"">$DateLine</p>")
  foreach ($p in $Stories) {
    [void]$sb.Append("<div style=""margin-top:18px;padding-top:16px;border-top:1px solid #ddd8cc"">")
    [void]$sb.Append("<p style=""margin:0;$sans;font-size:14px;line-height:1.4;font-weight:600;color:#2e6b30"">$(ConvertTo-MailText $p.country)</p>")
    [void]$sb.Append("<p style=""margin:2px 0 0;$serif;font-size:20px;line-height:1.3;font-weight:700""><a href=""$($p.url)"" style=""color:#1c1a17;text-decoration:none"">$(ConvertTo-MailText $p.headline)</a></p>")
    if ($p.dek) { [void]$sb.Append("<p style=""margin:4px 0 0;$sans;font-size:16px;line-height:1.5;color:#2b2925"">$(ConvertTo-MailText $p.dek)</p>") }
    [void]$sb.Append('</div>')
  }
  [void]$sb.Append("<p style=""margin:22px 0 0;padding-top:16px;border-top:1px solid #ddd8cc;$sans;font-size:16px;line-height:1.5""><a href=""$BaseUrl/"" style=""color:#2e6b30"">Read the news from all 55 countries</a></p></div>")
  return $sb.ToString()
}

# The body of /email/. The form is plain HTML: nothing of Kit's loads on our page.
function Get-MailPageBody([string]$Form, $Stories, [string]$DateLine, [string]$BaseUrl) {
  $sample = if (@($Stories).Count) { "<h2>Today's email</h2>`r`n<div class=""mail-sample"">$(Get-MailHtml $Stories $DateLine $BaseUrl)</div>" } else { '' }
  return @"
<p class="mail-say">Six stories from six African countries, in your inbox every morning. It is free, and you can stop it with one tap.</p>
<form class="mail-form" action="https://app.kit.com/forms/$Form/subscriptions" method="post">
<label for="mail-address">Your email address</label>
<div><input id="mail-address" type="email" name="email_address" autocomplete="email" inputmode="email" placeholder="you@example.com" required><button type="submit">Sign up</button></div>
<p class="meta">We send one message first, asking you to confirm. <a href="$BaseUrl/privacy/">What we do with your address</a>.</p>
</form>
$sample
"@
}
