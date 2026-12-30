#Requires -Version 5.1
<#
.SYNOPSIS
  Pull today's news per country from the registered outlets in data/sources.json,
  cluster the same story across outlets, and rank what matters. No API key, no quota.
.DESCRIPTION
  Step 1 of the daily desk. Reads every usable feed for a country, merges the items,
  groups reports of the same story together, scores them, and writes the top few to
  data/feed-items.json for the writing step.

  The article URLs come from the feed, so the writer is never asked to produce one.
  Asking a model to search and cite is what produced two fabricated citations in the
  5 August run. Here the model only rewrites text around a link it was handed, which
  removes that failure mode structurally rather than catching it afterwards.

  Source history, so nobody re-litigates it:
    - Google News RSS was dropped. Google stopped redirecting its article links; they
      now serve a JavaScript interstitial with the real publisher URL nowhere in the
      HTML, decodable only via a private endpoint. Useless as citations. It also gives
      headlines with no article text, which starved the writer into empty briefs like
      "Kenya held its interest rate this week."
    - AllAfrica was dropped as the backbone. It refuses connections after roughly 25
      requests and stays refusing for a long while. A source that bans you for reading
      25 pages cannot serve 55 countries nightly.
    - Hence per-country outlets: ~4 each, spread over ~200 domains, so no single host
      sees more than a handful of requests.

  Ranking uses corroboration first, which is the thing a single aggregator could never
  provide: if three independent outlets carry a story, it is the day's real news. A
  lone item from one paper is more likely filler.
.USAGE
  powershell -ExecutionPolicy Bypass -File scripts/fetch-news.ps1
  powershell -ExecutionPolicy Bypass -File scripts/fetch-news.ps1 -Only ng,ke,za
  powershell -ExecutionPolicy Bypass -File scripts/fetch-news.ps1 -Days 2 -PerCountry 6
.NOTES
  Exit 0 if any country returned items, 1 if every feed failed, which means something
  systemic rather than a quiet news day. Run scripts/check-sources.ps1 first if the
  registry has not been verified lately; this script skips sources the checker marked
  blocked or missing.
#>
param(
  [string[]]$Only,
  [int]$Days = 2,
  # A daily edition is the last day and a half of news. On 18 Nov 2026 sixteen of the
  # 231 stories were older than 36 hours when the desk ran, four of them on the front
  # page or near it, and the site labelled them "2 days ago" under today's date. Items
  # older than this are dropped once ranked.
  [double]$MaxAgeHours = 36,
  # A country with nothing from today keeps one story, no older than this if there is one
  # (Select-NewsForToday). Older stories no longer fill a short column (27 Dec 2026).
  [double]$LastResortHours = 72,
  # A full column. The second look asks for what is missing from it.
  [int]$FullColumn = 5,
  # Six ranked candidates for five stories. Relevance and event uniqueness are hard
  # gates before selection, so the writer gets a tight desk rather than a noisy inbox.
  # Nine since 27 Dec 2026: the writer only reaches the last three when earlier ones were
  # dropped, and countries were ending the night on one or two for want of a next one.
  [int]$PerCountry = 9,
  [double]$MinCandidateScore = 6.0,
  [int]$DelayMs = 150,
  [int]$TimeoutSec = 12,
  [int]$ArticleTimeoutSec = 8,
  [int]$ArticleHostFailureLimit = 2,
  [int]$MaxArticleEvidenceChars = 5200,
  [int]$MinEvidenceWords = 45,
  # How many bare headlines of a short country have their articles opened before judging.
  [int]$BareArticles = 12,
  # The second look (update-news.yml): only stories this paper has not printed, for a
  # country whose page came out short. Nothing new found is a normal answer, not a failure.
  [switch]$TopUp,
  [switch]$SkipArticleEnrichment
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
[Net.ServicePointManager]::DefaultConnectionLimit = 8
# Note: certificate validation is deliberately NOT disabled here. scripts/check-sources.ps1
# relaxes it for diagnosis only; the production fetcher must refuse a bad chain.

$root = Split-Path $PSScriptRoot -Parent
$srcPath = Join-Path $root 'data\sources.json'
$outPath = Join-Path $root 'data\feed-items.json'
if (-not (Test-Path $srcPath)) { Write-Host '[fetch] data/sources.json not found' -ForegroundColor Red; exit 1 }
$registry = [IO.File]::ReadAllText($srcPath, [Text.Encoding]::UTF8) | ConvertFrom-Json

$UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0 Safari/537.36'
# Two papers ask robots not on their short list to stay away (robots.txt), and answer all
# the same. The owner keeps them (27 Dec 2026). They are read under this paper's own name,
# so that they can see who it is and turn it away if they want to.
$OWN_NAME = 'Mozilla/5.0 (compatible; ASJ-desk/1.0; +https://africanstreetjournal.com)'
$OWN_NAME_SITES = '(?i)^https?://(?:www\.)?(?:namibian\.com\.na|thecitizen\.co\.tz)/'
function Get-Agent([string]$Url) { if ($Url -match $OWN_NAME_SITES) { return $OWN_NAME }; return $UA }
. (Join-Path $PSScriptRoot 'news-ranking.ps1')

function Get-NodeText($node) {
  # PowerShell surfaces an XML element as a string when it is simple and as an object
  # when it carries attributes or CDATA, so every shape has to be handled. Falling
  # through to [string]$node yields the literal "System.Xml.XmlElement", which is how
  # Bulawayo24's CDATA-wrapped headlines first reached the ranking table.
  if ($null -eq $node) { return '' }
  if ($node -is [string]) { return $node }
  if ($node -is [array]) {
    foreach ($n in $node) { $t = Get-NodeText $n; if ($t) { return $t } }
    return ''
  }
  if ($node.'#cdata-section') { return [string]$node.'#cdata-section' }
  if ($node.'#text') { return [string]$node.'#text' }
  if ($node -is [Xml.XmlElement]) {
    if ($node.InnerText) { return [string]$node.InnerText }
    return ''
  }
  return [string]$node
}

# Mojibake markers, built from code points so this file stays pure ASCII. Writing them
# as literals breaks the script outright: PowerShell 5.1 reads a UTF-8-without-BOM file
# as ANSI, and the high bytes then fail to parse.
# Mojibake is UTF-8 bytes decoded as Latin-1: a lead byte (C2/C3/E2) followed by a
# CONTINUATION byte, which renders in the 0x80-0xBF range. Matching the lead byte ALONE
# flagged correct Portuguese - REDUCAO, Sao, Camara all contain A-tilde or a-circumflex
# followed by an ordinary letter - so the scanner reported corruption in clean copy and,
# worse, Repair-Mojibake was invited to "fix" text that was never broken.
# Requiring the continuation byte separates the two: real Portuguese never puts a
# 0x80-0xBF character straight after A-tilde.
$MOJI_LEAD = ([string][char]0x00C2) + ([string][char]0x00C3)
$MOJI_CONT = ([string][char]0x0080) + '-' + ([string][char]0x00BF)
# Two patterns, because detection and repair want opposite things.
#
# DETECT is strict - a lead byte followed by a continuation byte. It decides whether
# text is corrupt at all, so a false positive here means either a bogus corruption
# report or, worse, running a destructive repair over clean Portuguese.
#
# REPAIR is loose - the lead byte alone. Once a string is known to be mangled, each
# round-trip leaves intermediate states whose lead bytes are followed by ordinary
# letters. Requiring the continuation byte there stopped the loop after one pass and
# left Yaounde half-repaired, which is how the four-layer Journal du Cameroun case
# regressed. Entry is strict; iteration is permissive.
$MOJI_DETECT  = '[' + $MOJI_LEAD + '][' + $MOJI_CONT + ']|' + ([string][char]0x00E2) + ([string][char]0x20AC) + '[' + $MOJI_CONT + ([string][char]0x02DC) + ([string][char]0x2122) + ']'
$MOJI_REPAIR  = '[' + $MOJI_LEAD + ']|' + ([string][char]0x00E2) + ([string][char]0x20AC)
$MOJI_PATTERN = $MOJI_DETECT
$REPL_CHAR    = [string][char]0xFFFD

function Repair-Mojibake([string]$s) {
  # Several outlets publish UTF-8 bytes their own CMS already decoded as Windows-1252,
  # so a curly quote or an accent arrives as a run of Latin-1 characters. Round-tripping
  # back through 1252 recovers the original.
  #
  # It has to LOOP: some feeds have been through the mangle more than once. Journal du
  # Cameroun served "Yaounde" with four layers of it, and a single pass turned
  # 12 corrupt characters into 6 rather than fixing the word. Four passes recover it.
  #
  # Each pass must strictly reduce the damage, and any pass that produces the Unicode
  # replacement character is discarded - that is the signal the text was never
  # double-encoded and we are now destroying legitimate characters.
  if (-not $s) { return $s }
  for ($pass = 0; $pass -lt 6; $pass++) {
    # -cnotmatch, not -notmatch: PowerShell's -match is case-insensitive and U+00C2 is the
    # uppercase pair of U+00E2, so a plain -match flags legitimate French "cable" and
    # Portuguese "nao" as corruption. Case-sensitivity is the whole signal here.
    # Strict on the first pass so clean text is never touched; permissive afterwards so
    # a multi-layer mangle is followed all the way down.
    $probe = if ($pass -eq 0) { $MOJI_DETECT } else { $MOJI_REPAIR }
    if ($s -cnotmatch $probe) { break }
    try {
      $fixed = [Text.Encoding]::UTF8.GetString([Text.Encoding]::GetEncoding(1252).GetBytes($s))
    } catch { break }
    if ($fixed.Contains($REPL_CHAR)) { break }
    $before = ([regex]::Matches($s,     $MOJI_REPAIR)).Count
    $after  = ([regex]::Matches($fixed, $MOJI_REPAIR)).Count
    if ($after -ge $before) { break }
    $s = $fixed
  }
  return $s
}

function Clear-Html([string]$s) {
  if (-not $s) { return '' }
  $s = $s -replace '(?s)<script.*?</script>', ' ' -replace '(?s)<style.*?</style>', ' '
  $s = $s -replace '<[^>]+>', ' '
  $s = [Net.WebUtility]::HtmlDecode($s)
  $s = Repair-Mojibake $s
  # RSS plugins append the outlet name after the actual lede. Besides wasting prompt
  # tokens, "appeared first on Premium Times Nigeria" made a Cameroon story pass the
  # Nigeria relevance gate. Strip these generated trailers before any ranking signal.
  # The whole footer, not its first words. Until 24 Dec 2026 each opener alone cut the text,
  # so "appointed to the post of finance minister" and "l'article 49 de la Constitution"
  # lost everything after them: 16 reports in that day's feeds, one of them 24,000
  # characters long, most from French-language outlets on law and politics.
  $opener = '(?:the post|cet article|l.article|la entrada|o post|o conte.do)'
  $closer = '(?:appeared first on|first appeared on|appeared on|apparu en premier sur|aparece primero en|se public. primero en|aparece(?:u)? primeiro em)'
  $s = $s -replace ('(?is)(?:^|\s+)' + $opener + '\s(?:(?!\s' + $opener + '\s).){1,400}?\s' + $closer + '\s.*$'), ' '
  $s = $s -replace '(?is)\s+read more:\s*https?://\S+.*$', ' '
  return ($s -replace '\s+', ' ').Trim()
}

function Get-TextWordCount([string]$Text) {
  if (-not $Text) { return 0 }
  return ([regex]::Matches($Text, "[\p{L}\p{N}]+(?:[''-][\p{L}\p{N}]+)*")).Count
}

function Limit-EvidenceText([string]$Text, [int]$MaxChars) {
  $clean = ($Text -replace '[ \t]+', ' ' -replace '(?:\r?\n){3,}', "`n`n").Trim()
  if (-not $clean -or $clean.Length -le $MaxChars) { return $clean }
  $cut = $clean.Substring(0, $MaxChars)
  $lastBoundary = [Math]::Max($cut.LastIndexOf('. '), [Math]::Max($cut.LastIndexOf('? '), $cut.LastIndexOf('! ')))
  if ($lastBoundary -ge [int]($MaxChars * 0.65)) { $cut = $cut.Substring(0, $lastBoundary + 1) }
  return $cut.Trim()
}

function Find-JsonArticleBody($Node) {
  if ($null -eq $Node -or $Node -is [string] -or $Node -is [ValueType]) { return '' }
  if ($Node -is [array]) {
    foreach ($item in $Node) {
      $found = Find-JsonArticleBody $item
      if ($found) { return $found }
    }
    return ''
  }
  $bodyProperty = $Node.PSObject.Properties['articleBody']
  if ($bodyProperty -and $bodyProperty.Value) { return [string]$bodyProperty.Value }
  foreach ($property in $Node.PSObject.Properties) {
    if ($property.Name -eq 'articleBody') { continue }
    $found = Find-JsonArticleBody $property.Value
    if ($found) { return $found }
  }
  return ''
}

$script:EVIDENCE_RELATED = '(?i)^(?:[^\p{L}\p{N}]{0,8})?(?:(?:a|\u00e0)\s+)?lire\s+aussi\b|^(?:[^\p{L}\p{N}]{0,8})?(?:read|see)\s+(?:also|more)\b|^related\b|^(?:disclaimer\b|follow us on\b|subscribe to\b|sign up (?:for|to)\b|join our\b|suivez-nous\b|siga-nos\b)'
$script:EVIDENCE_AUTHOR = '(?i)\bis (?:a|an) (?:journalist|reporter)\b|\bjournaliste (?:au sein|de la redaction)\b|^about the author\b'

# The opening of another story, not a line of this one: it stops at "Read more", with or
# without that story's name after it, or trails off. The Patriot on Sunday (Botswana) shows
# five such openings above every report, and one of them names the story on the page: the
# reader took the same five for three different stories (27 Dec 2026).
$script:EVIDENCE_TEASER = '(?i)(?:^|[.!?\u2026\]]\s*)(?:read\s+more|continue\s+reading|lire\s+(?:la\s+suite|plus)|(?:leia|ler|saiba)\s+mais|leer\s+m[a\u00e1]s|seguir\s+leyendo)\b.{0,220}$|\b(?:read\s+more|continue\s+reading|lire\s+la\s+suite|(?:leia|ler)\s+mais|leer\s+m[a\u00e1]s)[^\p{L}\p{N}]*$'
$script:EVIDENCE_CUT = '(?:\.\.\.|\u2026)[\])]?\s*$'

# One outlet giving the same text for two different stories has given neither story.
function Get-EvidenceFingerprint([string]$Url, [string]$Text) {
  $plain = ([regex]::Replace([string]$Text, '\s+', ' ')).Trim().ToLowerInvariant()
  if ($plain.Length -lt 120) { return '' }
  try { return ([Uri]$Url).DnsSafeHost.ToLowerInvariant() + '|' + $plain.Substring(0, [Math]::Min(400, $plain.Length)) } catch { return '' }
}

# The words a headline and its story share: five letters or more (three in Arabic or Ethiopic
# script), without accents, by their first five letters so that "bouton" meets "boutons".
function Get-HeadlineWords([string]$Text) {
  $plain = ([string]$Text).Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', ''
  return @([regex]::Matches($plain.ToLowerInvariant(), '[\p{IsArabic}\p{IsEthiopic}]{3,}|[\p{L}\p{N}]{5,}') | ForEach-Object { $_.Value.Substring(0, [Math]::Min(5, $_.Value.Length)) } | Select-Object -Unique)
}

# A page's own headline: what it tells other sites it is called, else its first heading.
function Get-PageHeadline([string]$Html) {
  foreach ($m in [regex]::Matches($Html, '(?is)<meta\b[^>]*>')) {
    if ($m.Value -notmatch '(?i)\b(?:property|name)\s*=\s*["'']?og:title\b') { continue }
    $c = [regex]::Match($m.Value, '(?is)\bcontent\s*=\s*(?:"([^"]*)"|''([^'']*)'')')
    $t = [Net.WebUtility]::HtmlDecode($c.Groups[1].Value + $c.Groups[2].Value).Trim()
    if ($t) { return $t }
  }
  $h = [regex]::Match($Html, '(?is)<h1\b[^>]*>(.*?)</h1\s*>')
  if ($h.Success) { return (Clear-Html $h.Groups[1].Value) }
  return (Clear-Html ([regex]::Match($Html, '(?is)<title\b[^>]*>(.*?)</title\s*>').Groups[1].Value))
}

# The story on a page that marks it with neither <article> nor <main>, or puts <article> round
# its teasers for other stories (27 Dec 2026: 39 of 208 outlets gave the desk no text at all,
# Premium Times, Nairametrics, O Pais and the Senegalese and Mauritanian agencies among them).
# The page is read as lines; the story is the first unbroken run of real sentences that shares
# words with the page's own headline. A line made mostly of links is a menu or a teaser, and a
# linked heading starts another story: both end a run, and so does the page's own headline,
# so that a teaser printed above it is never taken for the opening.
function Find-ArticleRun([string]$Html, [int]$MaxChars = 5200) {
  if ($Html.Length -gt 2000000) { $Html = $Html.Substring(0, 2000000) }
  $wanted = @(Get-HeadlineWords (Get-PageHeadline $Html))
  if ($wanted.Count -lt 2) { return '' }
  $need = [Math]::Min(2, $wanted.Count)
  $page = [regex]::Replace($Html, '(?is)<!--.*?-->|<head\b.*?</head\s*>', ' ')
  $page = [regex]::Replace($page, '(?is)<(?<tag>script|style|noscript|svg|form|button|nav|footer|aside|figcaption|select|iframe)\b[^>]*>.*?</\k<tag>\s*>', ' ')
  $open = [string][char]1; $shut = [string][char]2; $head = [string][char]3
  $page = [regex]::Replace($page, '\s+', ' ')
  $page = [regex]::Replace($page, '(?i)<h[1-6]\b[^>]*>', "`n$head")
  $page = [regex]::Replace($page, '(?i)<br\b[^>]*>\s*(?=<br\b)|</?(?:p|div|li|ul|ol|h[1-6]|td|tr|table|section|article|main|header|blockquote|figure|dd|dt|dl)\b[^>]*>', "`n")
  $page = [regex]::Replace($page, '(?i)<a\b[^>]*>', $open)
  $page = [regex]::Replace($page, '(?i)</a\s*>', $shut)
  $page = [regex]::Replace($page, '<[^>]+>', ' ')
  $run = New-Object System.Collections.Generic.List[string]
  $further = New-Object System.Collections.Generic.List[string]
  $chars = 0; $gap = 0; $seen = @{}; $full = $false
  $finish = {
    if (-not $run.Count) { return '' }
    $text = $run.ToArray() -join "`n`n"
    if ((Get-TextWordCount $text) -lt 70) { return '' }
    $have = ' ' + (@(Get-HeadlineWords ($text + ' ' + ($further.ToArray() -join ' '))) -join ' ') + ' '
    if (@($wanted | Where-Object { $have.Contains(" $_ ") }).Count -lt $need) { return '' }
    return $text
  }
  foreach ($line in $page.Split("`n")) {
    $isHead = $line.Contains($head)
    $linked = 0
    foreach ($m in [regex]::Matches($line, "$open([^$shut]*)$shut?")) { $linked += $m.Groups[1].Value.Trim().Length }
    $text = Clear-Html ($line -replace "[$open$shut$head]", ' ')
    if (-not $text) { continue }
    $teaser = -not $isHead -and $text.Length -ge 40 -and $text -match $script:EVIDENCE_TEASER
    $real = -not $isHead -and -not $teaser -and $text.Length -ge 40 -and (Get-TextWordCount $text) -ge 7 -and $linked -lt $text.Length / 2 -and ($run.Count -ge 2 -or $text -notmatch $script:EVIDENCE_CUT)
    if ($real) {
      $gap = 0
      if ($text -match $script:EVIDENCE_AUTHOR -or $text -match $script:EVIDENCE_RELATED) { continue }
      $key = $text.ToLowerInvariant()
      if ($seen.ContainsKey($key)) { continue }
      $seen[$key] = $true
      if (-not $full) {
        if ($chars + $text.Length -gt $MaxChars -and $run.Count -ge 3) { $full = $true }
        else { $run.Add($text); $chars += $text.Length }
        if ($run.Count -ge 8 -or $chars -ge $MaxChars) { $full = $true }
      }
      if ($full) {
        # Enough to write from, if this is the story. An essay can take a page to come to its
        # headline's words: read on to the end of the run, but keep its opening.
        if ($further.Count -lt 60) {
          $got = & $finish
          if ($got) { return Limit-EvidenceText $got $MaxChars }
          $further.Add($text)
        }
      }
      continue
    }
    $gap++
    $own = $false
    if ($isHead -and $run.Count) {
      $says = @(Get-HeadlineWords $text)
      $own = @($wanted | Where-Object { $says -contains $_ }).Count * 2 -gt $wanted.Count
    }
    if ($run.Count -and ($own -or $teaser -or ($isHead -and $linked -ge 25) -or $gap -gt 4)) {
      $got = & $finish
      if ($got) { return Limit-EvidenceText $got $MaxChars }
      $run.Clear(); $further.Clear(); $chars = 0; $gap = 0; $full = $false
    }
  }
  $got = & $finish
  if ($got) { return Limit-EvidenceText $got $MaxChars }
  return ''
}

function Convert-ArticleHtmlToEvidence([string]$Html, [int]$MaxChars = 5200) {
  if (-not $Html) { return '' }

  # Prefer the publisher's structured articleBody when one is available.
  foreach ($script in [regex]::Matches($Html, '(?is)<script\b[^>]*type\s*=\s*["'']application/ld\+json["''][^>]*>(.*?)</script>')) {
    try {
      $jsonText = [Net.WebUtility]::HtmlDecode($script.Groups[1].Value).Trim()
      if ($jsonText.StartsWith('<!--')) { $jsonText = $jsonText -replace '^<!--\s*|\s*-->$', '' }
      $json = $jsonText | ConvertFrom-Json
      $articleBody = Clear-Html (Find-JsonArticleBody $json)
      if ((Get-TextWordCount $articleBody) -ge 80) {
        return Limit-EvidenceText $articleBody $MaxChars
      }
    } catch { }
  }

  # Most news CMSs expose the report in an article element. Choose the largest one,
  # then retain paragraph/list text in document order and stop before related stories.
  $scope = ''
  foreach ($match in [regex]::Matches($Html, '(?is)<article\b[^>]*>(.*?)</article>')) {
    if ($match.Groups[1].Value.Length -gt $scope.Length) { $scope = $match.Groups[1].Value }
  }
  if (-not $scope) {
    foreach ($match in [regex]::Matches($Html, '(?is)<main\b[^>]*>(.*?)</main>')) {
      if ($match.Groups[1].Value.Length -gt $scope.Length) { $scope = $match.Groups[1].Value }
    }
  }
  if (-not $scope) { return (Find-ArticleRun $Html $MaxChars) }
  $scope = [regex]::Replace($scope, '(?is)<(?<tag>script|style|noscript|svg|form|button|nav|footer|aside)\b[^>]*>.*?</\k<tag>>', ' ')

  $segments = New-Object System.Collections.Generic.List[string]
  $seen = @{}
  $totalChars = 0
  $proseWords = 0
  foreach ($match in [regex]::Matches($scope, '(?is)<(?<tag>p|li)\b[^>]*>(?<body>.*?)</\k<tag>>')) {
    $text = Clear-Html $match.Groups['body'].Value
    if (-not $text) { continue }
    if ($text -match $script:EVIDENCE_RELATED) {
      if ($segments.Count -ge 2) { break }
      continue
    }
    if ($text -match $script:EVIDENCE_AUTHOR) {
      if ($segments.Count -ge 2) { break }
      continue
    }
    if ($text.Length -lt 40 -or (Get-TextWordCount $text) -lt 7) { continue }
    $key = $text.ToLowerInvariant()
    if ($seen.ContainsKey($key)) { continue }
    $seen[$key] = $true
    if ($totalChars + $text.Length -gt $MaxChars -and $segments.Count -ge 3) { break }
    $segments.Add($text)
    if ($match.Groups['tag'].Value -eq 'p' -and $text -match '[.!?\u2026\u061f\u1362]["''\u00bb\u201d\u2019)\]\s]*$') { $proseWords += Get-TextWordCount $text }
    $totalChars += $text.Length
    if ($segments.Count -ge 8 -or $totalChars -ge $MaxChars) { break }
  }
  if ($segments.Count -lt 2) { return (Find-ArticleRun $Html $MaxChars) }
  # Text that shares fewer than two words with a headline of three or more is often not the
  # story: on Malawi24 it was the list of job adverts printed inside <article> (27 Dec 2026).
  # A better reading of the page wins; without one the text stands only if it is written in
  # sentences.
  $wanted = @(Get-HeadlineWords (Get-PageHeadline $Html))
  if ($wanted.Count -ge 3) {
    $have = ' ' + (@(Get-HeadlineWords ($segments.ToArray() -join ' ')) -join ' ') + ' '
    if (@($wanted | Where-Object { $have.Contains(" $_ ") }).Count -lt 2) {
      $better = Find-ArticleRun $Html $MaxChars
      if ($better) { return $better }
      if ($proseWords -lt 70) { return '' }
    }
  }
  return Limit-EvidenceText ($segments.ToArray() -join "`n`n") $MaxChars
}

function Get-ArticleEvidence([string]$Url) {
  $req = [Net.HttpWebRequest]::Create($Url)
  $req.UserAgent = Get-Agent $Url
  $req.Timeout = $ArticleTimeoutSec * 1000
  $req.ReadWriteTimeout = $ArticleTimeoutSec * 1000
  $req.AllowAutoRedirect = $true
  $req.Accept = 'text/html,application/xhtml+xml'
  $resp = $req.GetResponse()
  try {
    $encoding = [Text.Encoding]::UTF8
    if ($resp.CharacterSet) {
      try { $encoding = [Text.Encoding]::GetEncoding($resp.CharacterSet) } catch { }
    }
    $page = New-Object IO.MemoryStream
    $resp.GetResponseStream().CopyTo($page)
    $reader = New-Object IO.StreamReader((New-Object IO.MemoryStream(,[byte[]](Expand-PackedBytes $page.ToArray()))), $encoding)
    $html = $reader.ReadToEnd()
    return Convert-ArticleHtmlToEvidence $html $MaxArticleEvidenceChars
  } finally { $resp.Close() }
}

# Why a page could not be read, in two or three words for the log.
function Get-FetchFault($Exception) {
  for ($e = $Exception; $e; $e = $e.InnerException) {
    $answer = $e.PSObject.Properties['Response']
    if ($answer -and $answer.Value -and $answer.Value.PSObject.Properties['StatusCode']) { return 'HTTP ' + [int]$answer.Value.StatusCode }
    if ([string]$e.Message -match '(?i)timed out|time-?out') { return 'timed out' }
    $last = [string]$e.Message
  }
  $last = $last.Split("`n")[0].Trim()
  return $last.Substring(0, [Math]::Min(70, $last.Length))
}

# One article's text, opened at most once a run: from the cache, else from the site, unless
# that site has just refused $ArticleHostFailureLimit times running. '' when there is none.
function Get-ArticleOnce([string]$Url) {
  if ($articleCache.ContainsKey($Url)) { return [string]$articleCache[$Url] }
  $hostKey = ''
  try { $hostKey = ([Uri]$Url).DnsSafeHost.ToLowerInvariant() } catch { }
  $hostFailures = if ($hostKey -and $articleHostFailures.ContainsKey($hostKey)) { [int]$articleHostFailures[$hostKey] } else { 0 }
  $articleCache[$Url] = ''
  if ($ArticleHostFailureLimit -gt 0 -and $hostKey -and $hostFailures -ge $ArticleHostFailureLimit) {
    $script:articlePagesSuppressed++
    return ''
  }
  $script:articlePagesAttempted++
  if ($hostKey -and $hostPause.ContainsKey($hostKey)) {
    if ($hostLast.ContainsKey($hostKey)) {
      $since = ((Get-Date) - $hostLast[$hostKey]).TotalSeconds
      if ($since -lt $hostPause[$hostKey]) { Start-Sleep -Milliseconds ([int](1000 * ($hostPause[$hostKey] - $since))) }
    }
    $hostLast[$hostKey] = Get-Date
  }
  $text = ''
  $fault = 'no story text on the page'
  try { $text = [string](Get-ArticleEvidence $Url) } catch { $text = ''; $fault = Get-FetchFault $_.Exception }
  if ($text) { $articleCache[$Url] = $text } else {
    $script:articlePagesFailed++
    if ($null -eq $script:articleFaults) { $script:articleFaults = @{} }
    $script:articleFaults["$hostKey, $fault"] = 1 + [int]$script:articleFaults["$hostKey, $fault"]
  }
  if ($hostKey) { $articleHostFailures[$hostKey] = $(if ($text) { 0 } else { $hostFailures + 1 }) }
  Start-Sleep -Milliseconds ([Math]::Min(100, $DelayMs))
  return $text
}

# A short country's bare headlines, each given the opening of its article ($Items comes back
# with them filled in). Untouched when the country already has enough to choose from.
# Regional papers and wires are left alone: they must name the country up front. $Items is
# untyped on purpose (see Test-NewsClusterNamesCountry in news-ranking.ps1).
function Read-NewsBareItems($Items, [string]$Code, [string[]]$Terms, [string[]]$Foreign, [string[]]$Places, [string[]]$Towns) {
  $all = @($Items | ForEach-Object { $_ })
  $unprinted = @($all | Where-Object { $_.published -and -not $ranIds["$Code $(Get-PlainLink ([string]$_.url))"] })
  $limit = $now.AddHours(-$MaxAgeHours)
  $ready = 0
  foreach ($x in $unprinted) {
    if ($x.published -lt $limit -or (Get-TextWordCount ([string]$x.summary)) -lt 25) { continue }
    if ((Get-EditorialScore $x 1 $now).Score -ge $MinCandidateScore) { $ready++ }
    if ($ready -ge $FullColumn + 2) { return [pscustomobject]@{ Items = $all; Opened = 0; Read = 0 } }
  }
  $bare = @($unprinted | Where-Object { $_.scope -ne 'regional' -and $_.countryMatch -ne 'external' -and $_.url -match '^https?://' -and (Get-TextWordCount ([string]$_.summary)) -lt 25 })
  $today = @($bare | Where-Object { $_.published -ge $limit })
  # Nothing from today at all: the best of the last days stands alone (Select-NewsForToday).
  $most = $BareArticles
  if (-not $today.Count -and -not $ready) { $today = @($bare | Where-Object { $_.published -ge $now.AddHours(-$LastResortHours) }); $most = [int]($BareArticles / 2) }
  $opened = @($today | Sort-Object -Property @{ Expression = { $_.published }; Descending = $true }, @{ Expression = { [int]$_.tier } } | Select-Object -First $most)
  if (-not $opened.Count) { return [pscustomobject]@{ Items = $all; Opened = 0; Read = 0 } }
  $openings = @{}
  foreach ($x in $opened) {
    $text = Get-ArticleOnce ([string]$x.url)
    if ((Get-TextWordCount $text) -ge $MinEvidenceWords) { $openings[[string]$x.url] = Limit-EvidenceText $text 600 }
  }
  # The same opening on two pages is the site's furniture, not the story.
  $times = @{}
  foreach ($o in @($openings.get_Values())) { $times[$o] = 1 + [int]$times[$o] }
  $read = 0
  $drop = @{}
  foreach ($x in $opened) {
    $opening = [string]$openings[[string]$x.url]
    if (-not $opening -or $times[$opening] -gt 1) { continue }
    $match = Get-CountryRelevance $x.title $opening $Terms ([string]$x.scope) $false $Foreign $Places $Towns
    if ($match.HardReject -or (Get-NewsEditorialRejectReason $x.title $opening $x.url)) { $drop[[string]$x.url] = $true; continue }
    $x.summary = $opening
    $x.countryMatch = [string]$match.Match
    $x.countryScore = [double]$match.Score
    $read++
  }
  return [pscustomobject]@{ Items = @($all | Where-Object { -not $drop[[string]$_.url] }); Opened = $opened.Count; Read = $read }
}

function Get-Url([string]$url) {
  $req = [Net.HttpWebRequest]::Create($url)
  $req.UserAgent = Get-Agent $Url
  $req.Timeout = $TimeoutSec * 1000
  $req.ReadWriteTimeout = $TimeoutSec * 1000
  $req.AllowAutoRedirect = $true
  $req.Accept = if ($url -match '#list$') { 'text/html, application/xhtml+xml' } else { 'application/rss+xml, application/atom+xml, application/xml, text/xml' }
  # Ask for the packed copy, as every browser does. A paper's cache keeps the plain copy apart,
  # and with no reader asking for it nothing renews it: on 29 Dec 2026 Sada Economic (Libya)
  # sent this desk a feed 23 days old while its readers got that evening's stories.
  $req.AutomaticDecompression = [Net.DecompressionMethods]::GZip -bor [Net.DecompressionMethods]::Deflate
  $resp = $req.GetResponse()
  try {
    $ms = New-Object IO.MemoryStream
    $resp.GetResponseStream().CopyTo($ms)
    return ConvertFrom-FeedBytes $ms.ToArray()
  } finally { $resp.Close() }
}

# One fetch per URL per run, not one per country that registers it.
#
# The registry holds 350 usable source entries across only 170 distinct feeds, because
# the pan-African wires are registered against every country they might name: Anadolu,
# VOA Africa, Africanews and BBC Africa are each listed 27 times. Without this, a run
# downloaded the same BBC feed 27 times, parsed it 27 times, and made 180 requests -
# 51 percent of the total - that it already had the answers to.
#
# It is also a politeness measure with history. AllAfrica IP-banned this desk after
# roughly 25 requests, and the lesson taken then was to spread load across many hosts;
# hammering the hosts that remain 27 times a night is the same mistake wearing a
# different hat.
#
# Per RUN, deliberately - the cache is a script variable, so it dies with the process
# and a feed is never served from a previous night.
$script:FEED_CACHE = @{}

function Read-Feed([string]$url) {
  $key = [string]$url
  if ($script:FEED_CACHE.ContainsKey($key)) {
    $hit = $script:FEED_CACHE[$key]
    # A feed that failed is cached as its failure and rethrown, so the caller still
    # reports it and still counts it dead - but a host that is down is asked once a
    # night rather than 27 times. Without this the cache would speed up the healthy
    # feeds and leave the broken ones costing a timeout per country, which is where
    # most of a slow run actually goes.
    if ($hit -is [Exception]) { throw $hit }
    return $hit
  }
  try {
    $items = Read-FeedUncached $key
  } catch {
    # One more try after a pause. On 12 Nov 2026 Food Business Africa, registered against
    # every country, refused the runner once and was reported as 55 dead feeds; the same
    # address answered from elsewhere minutes later. A host that is really down costs
    # one extra timeout a night, not one per country (the failure is cached below).
    Start-Sleep -Seconds 3
    try {
      $items = Read-FeedUncached $key
    } catch {
      $script:FEED_CACHE[$key] = $_.Exception
      throw
    }
  }
  $script:FEED_CACHE[$key] = $items
  return $items
}

function Read-FeedUncached([string]$url) {
  # Returns a list of raw items normalised across RSS 2.0, RDF, Atom, news sitemaps and, for
  # an address ending in "#list", a paper's own page of headlines.
  $txt = Get-Url $url
  $out = New-Object System.Collections.Generic.List[object]
  $xml = $null
  if ($url -match '#list$') {
    $nodes = @(Get-NewsPageItems $txt ($url -replace '#list$', ''))
    if (-not $nodes.Count) { throw 'no dated headlines found on the page' }
  } else {
    $xml = ConvertTo-FeedXml $txt
    $nodes = @($xml.rss.channel.item)
  }
  if (-not $nodes -or $nodes.Count -eq 0 -or -not $nodes[0]) { $nodes = @($xml.RDF.item) }
  $isAtom = $false
  if ((-not $nodes -or $nodes.Count -eq 0 -or -not $nodes[0]) -and $xml.urlset) { $nodes = @(Get-NewsListItems $xml) }
  elseif (-not $nodes -or $nodes.Count -eq 0 -or -not $nodes[0]) { $nodes = @($xml.feed.entry); $isAtom = $true }
  if (-not $nodes -or -not $nodes[0]) { return $out }

  foreach ($n in $nodes) {
    if (-not $n) { continue }
    $title = Clear-Html (Get-NodeText $n.title)
    if (-not $title) { continue }
    $sections = @(foreach ($c in @($n.category)) { if ($null -ne $c) { if ($isAtom -and $c -isnot [string]) { [string]$c.term } else { Clear-Html (Get-NodeText $c) } } })
    if (Test-NewsOpinionSection $sections) { $script:opinionSectionTotal++; continue }

    $link = ''
    if ($isAtom) {
      # Atom puts the URL in an href attribute, and often lists several rel types.
      foreach ($l in @($n.link)) {
        if ($l -is [string]) { $link = $l; break }
        $rel = [string]$l.rel
        if (-not $rel -or $rel -eq 'alternate') { $link = [string]$l.href; break }
      }
    } else {
      $link = Get-NodeText $n.link
      if (-not $link) { $link = Get-NodeText $n.guid }
    }
    $link = $link.Trim()

    # Some feeds put markup inside <link>. Politico SL serves
    # "https://politicosl.com/<a href="/articles/...">view</a>", and serves it already
    # percent-encoded (%3Ca%20href%3D%22), so there is no literal angle bracket to
    # catch. Decode first, then recover the href. Left alone this surfaces in the audit
    # as a fabricated 404, blaming the model for the publisher's malformed XML.
    if ($link -match '(?i)%3C') {
      try { $link = [Uri]::UnescapeDataString($link) } catch { }
    }
    if ($link -match '<') {
      $anchor = [regex]::Match($link, '(?i)<a[^>]+href\s*=\s*["'']?([^"''>\s]+)')
      $base   = $link.Substring(0, $link.IndexOf('<')).Trim()
      if ($anchor.Success) {
        $href = $anchor.Groups[1].Value
        if ($href -match '^https?://') { $link = $href }
        elseif ($base) { try { $link = ([Uri]::new([Uri]$base, $href)).AbsoluteUri } catch { $link = $base } }
        else { $link = '' }
      } else { $link = $base }
    }

    # A URL carrying markup, quotes or whitespace is not a citation anyone can follow.
    if ($link -notmatch '^https?://') { continue }
    if ($link -match '[<>"\s]') { continue }

    # Many publishers expose both a short teaser and richer content:encoded text.
    # Choose the strongest evidence already inside the feed. Rich content:encoded text
    # can save an article-page request; the final selected assignments are enriched below
    # when this feed evidence is still too thin for an original on-site story.
    $summary = @(
      (Clear-Html (Get-NodeText $n.description)),
      (Clear-Html (Get-NodeText $n.summary)),
      (Clear-Html (Get-NodeText $n.encoded))
    ) | Where-Object { $_ } | Sort-Object -Property Length -Descending | Select-Object -First 1
    $summary = [string]$summary
    if ($summary.Length -gt 3200) { $summary = Limit-EvidenceText $summary 3200 }

    $when = Get-NodeText $n.pubDate
    if (-not $when) { $when = Get-NodeText $n.published }
    if (-not $when) { $when = Get-NodeText $n.updated }
    if (-not $when) { $when = Get-NodeText $n.date }
    if (-not $when) { $when = Get-NodeText $n.'dc:date' }
    $pub = $null
    $pubEstimated = $false
    $pub = ConvertFrom-FeedDate $when
    if (-not $pub) {
      # Politico SL publishes no date on any item, which produced five stories the
      # validator rejected as "missing published time" and would have blocked the whole
      # edition. Record when we first saw it and say so, rather than either dropping
      # real reporting or quietly asserting a publication time the outlet never gave.
      # Only 6 of 302 items need this, all from that one feed.
      $pub = (Get-Date).ToUniversalTime()
      $pubEstimated = $true
    }

    $out.Add([pscustomobject]@{ title = $title; url = $link; summary = $summary; published = $pub; publishedEstimated = $pubEstimated })
  }
  Remove-RepeatedOpening $out
  return $out
}

$codes = @($registry.PSObject.Properties.Name | Where-Object { $_ -ne '_comment' })
if ($Only) {
  # Via `powershell -File`, "-Only ng,ke" arrives as one string, so split on commas.
  $want = @($Only | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
  $codes = $codes | Where-Object { $want -contains $_ }
  if (-not $codes) { Write-Host "[fetch] no country matched: $($want -join ',')" -ForegroundColor Red; exit 1 }
}

$cutoff = (Get-Date).ToUniversalTime().AddDays(-$Days)
$now    = (Get-Date).ToUniversalTime()
$runTimer = [Diagnostics.Stopwatch]::StartNew()
$result = [ordered]@{}
$totalItems = 0
$deadFeeds  = New-Object System.Collections.Generic.List[string]
# Outlet name -> why its feed failed, and how many countries it is registered against.
$deadOutlets = [ordered]@{}
$articleCache = @{}
$evidenceOwner = @{}
$articlePagesAttempted = 0
$articlePagesEnriched = 0
$articlePagesFailed = 0
$articlePagesSuppressed = 0
$evidenceReadyTotal = 0
$articleHostFailures = @{}
# Papers whose robots.txt asks for time between visits ("pause" in data/sources.json, in
# seconds): their articles are opened that far apart, counted from the last one opened.
$hostPause = @{}
$hostLast = @{}
foreach ($c in $registry.PSObject.Properties) {
  if ($c.Name -eq '_comment') { continue }
  foreach ($x in @($c.Value.sources)) { if ($x.pause) { $hostPause[([Uri]$x.home).DnsSafeHost.ToLowerInvariant()] = [Math]::Min(10, [int]$x.pause) } }
}
$editorialRejectedTotal = 0
$script:opinionSectionTotal = 0
$countryLinkRejectedTotal = 0
$placeRejectedTotal = 0
$splitFromClusters = 0
$staleDroppedTotal = 0
$bareOpenedTotal = 0
$thinDays = New-Object System.Collections.Generic.List[string]
# What the last editions printed, by country and source address.
$ranIds = Get-RecentLeadIds $root
# The continent-wide newsrooms, read for every country (data/wires.json).
$wires = @(Get-NewsWires $root)
$wireItems = @{}
$wireStories = 0
# What each country has printed lately, for the second look: a report of the same event
# from another outlet is not a new story.
$printed = if ($TopUp) { Get-PrintedStories $root } else { @{} }
$printedBefore = 0
$printedToday = if ($TopUp) { Get-StoriesToday $root } else { @{} }

foreach ($code in $codes) {
  $entry = $registry.$code
  $name  = $entry.name

  # Skip what the checker already proved unreadable, so a nightly run is not spending
  # twenty seconds per country re-confirming that Cloudflare still says no.
  $usable = @($entry.sources | Where-Object { -not $_.state -or $_.state -eq 'ok' })
  if (-not $usable.Count) {
    # The registry said every feed here is dead. That is worth distrusting: on
    # 23 August a failed source-check committed a registry marking all 480 feeds
    # "error", every country was skipped by this exact branch, and the desk failed
    # silently for three nights. A stale state flag should cost a slow run, never a
    # blank country - so try the sources anyway and let the fetch itself decide.
    Write-Host ("  {0}  {1,-26} registry says all sources dead - trying anyway" -f $code, $name) -ForegroundColor DarkYellow
    $usable = @($entry.sources | Where-Object { $_.state -ne 'hijacked' })
  }
  if (-not $usable.Count) {
    Write-Host ("  {0}  {1,-26} no sources registered at all" -f $code, $name) -ForegroundColor Red
    continue
  }

  # Explicit country terms serve two jobs: regional-feed admission and a relevance
  # component in the editorial meter. Matching uses Unicode word boundaries, so Niger
  # no longer matches the first five letters of Nigeria.
  # Both sides carry each country's other names (Get-NewsDeskTerms): "RDC" and
  # "Algerie" are foreign on the Angola desk, "Tchad" is home on Chad's.
  # Other countries' capitals: a story set only in Addis Ababa is not Somali news. The
  # desk's own capital counts as home, so "Mogadishu delegation flies to Nairobi" is
  # not made foreign by naming Nairobi (Somalia's registry entry lists no terms but its
  # name). Not Victoria or Praia: those would admit Lake Victoria and beach stories.
  $deskTerms = Get-NewsDeskTerms $registry $code $root
  $matchTerms = @($deskTerms.Own)
  $foreignTerms = @($deskTerms.Foreign)
  $foreignPlaces = @($deskTerms.Places)

  $pool = New-Object System.Collections.Generic.List[object]
  $liveSources = 0
  $editorialRejected = 0
  $known = @{}
  foreach ($s in $usable) { $known[[string]$s.name] = $true; $known[[string]$s.feed] = $true }
  $wiresHere = @($wires | Where-Object { -not $known[[string]$_.name] -and -not $known[[string]$_.feed] })
  $ownPattern = Get-NewsNamePattern $matchTerms
  foreach ($s in @($usable) + @($wiresHere)) {
    $firstRead = -not $script:FEED_CACHE.ContainsKey([string]$s.feed)
    try {
      if ($s.wire) {
        # A wire's feed is judged once for the run, not once per country, and only the
        # items that name this country go on to the relevance check.
        if (-not $wireItems.ContainsKey([string]$s.feed)) {
          $wireItems[[string]$s.feed] = @(Select-NewsWireItems (Read-Feed $s.feed))
        }
        $items = @($wireItems[[string]$s.feed] | Where-Object { $_.names -match $ownPattern } | ForEach-Object { $_.item })
      } else {
        $items = Read-Feed $s.feed
      }
      # liveSources is counted after filtering: a regional feed that named no story
      # here is not a source for this country, and the diversity cap divides by it.
      $kept = 0
      foreach ($it in $items) {
        $editorialReject = Get-NewsEditorialRejectReason $it.title $it.summary $it.url
        if ($editorialReject) { $editorialRejected++; $editorialRejectedTotal++; continue }
        # Regional sources and outlets explicitly tagged requireMatch must name the
        # country in the headline or opening. Domestic outlets may use local shorthand,
        # but implicit relevance receives only a small score and cannot dominate.
        $requireMatch = ($s.scope -eq 'regional' -or [bool]$s.requireMatch)
        $relevance = Get-CountryRelevance $it.title $it.summary $matchTerms ([string]$s.scope) $requireMatch $foreignTerms $foreignPlaces $deskTerms.Towns
        if ($relevance.HardReject) { continue }
        $kept++
        if ($s.wire) { $wireStories++ }
        $pool.Add([pscustomobject]@{
          title     = $it.title
          url       = $it.url
          summary   = $it.summary
          published = $it.published
          source    = $s.name
          tier      = [int]$s.tier
          scope     = [string]$s.scope
          countryMatch = [string]$relevance.Match
          countryScore = [double]$relevance.Score
        })
      }
      if ($kept) { $liveSources++ }
    } catch {
      $deadFeeds.Add("$code/$($s.name)")
      $outletName = [string]$s.name
      if (-not $deadOutlets.Contains($outletName)) { $deadOutlets[$outletName] = [pscustomobject]@{ countries = 0; why = ((([string]$_.Exception.Message).Split("`n")[0].Trim()) -replace '^Exception calling "[^"]+" with "\d+" argument\(s\): "?', '' -replace '"$', '') } }
      $deadOutlets[$outletName].countries++
    }
    # The pause is for the outlet's sake: none is needed for a feed already read this run.
    if ($firstRead) { Start-Sleep -Milliseconds $DelayMs }
  }

  if (-not $pool.Count) {
    Write-Host ("  {0}  {1,-26} every feed returned empty" -f $code, $name) -ForegroundColor DarkYellow
    continue
  }

  # --- freshness window, widened for quiet countries -------------------------
  # Lesotho has one working feed and filed nothing inside two days, so its page went
  # blank. A country with a thin press should run slightly older news rather than
  # nothing; recency is still scored below, so fresh items keep winning where they exist.
  $fresh = @($pool | Where-Object { -not $_.published -or $_.published -ge $cutoff })
  if ($fresh.Count -lt 3) {
    $wide = $now.AddDays(-($Days * 4))
    $widened = @($pool | Where-Object { -not $_.published -or $_.published -ge $wide })
    if ($widened.Count -gt $fresh.Count) {
      Write-Host ("      {0}: only {1} item(s) in {2}d, widening to {3}d" -f $code, $fresh.Count, $Days, ($Days * 4)) -ForegroundColor DarkGray
      $fresh = $widened
    }
  }
  if (-not $fresh.Count) {
    Write-Host ("  {0}  {1,-26} nothing published recently" -f $code, $name) -ForegroundColor DarkYellow
    continue
  }

  # --- open the articles behind bare headlines when a country is short -------
  # Some papers of record send a headline and nothing else: Seychelles Nation, Mmegi in
  # Botswana, Al-Watwan in the Comoros. Judged on the headline alone their news read as
  # "no evidence" and "country not named", and never reached the bar: Seychelles had two
  # stories of the day in the two weeks to 27 Dec 2026. So a country that is short has its
  # own papers' articles opened first, and each is judged on its opening, by the same
  # rules and the same bar as everyone else's. No model is involved.
  if (-not $SkipArticleEnrichment -and $MaxAgeHours -gt 0) {
    $bareRead = Read-NewsBareItems $fresh $code $matchTerms $foreignTerms $foreignPlaces $deskTerms.Towns
    if ($bareRead.Opened) {
      $fresh = @($bareRead.Items)
      $bareOpenedTotal += $bareRead.Opened
      Write-Host ("      {0}: opened {1} article(s) behind bare headlines, {2} with text" -f $code, $bareRead.Opened, $bareRead.Read) -ForegroundColor DarkGray
      if (-not $fresh.Count) { continue }
    }
  }

  # --- cluster the same event across languages and outlets ------------------
  $clusters = New-Object System.Collections.Generic.List[object]
  foreach ($item in $fresh) {
    $eventText = $item.title + ' ' + $(if ($item.summary) { $item.summary.Substring(0, [Math]::Min(420, $item.summary.Length)) } else { '' })
    $item | Add-Member -NotePropertyName _titleSig -NotePropertyValue (Get-NewsSignature $item.title $matchTerms) -Force
    $item | Add-Member -NotePropertyName _eventSig -NotePropertyValue (Get-NewsSignature $eventText $matchTerms) -Force

    $placed = $false
    foreach ($cluster in $clusters) {
      foreach ($member in $cluster.members) {
        if (Test-SameNewsEvent $item._titleSig $item._eventSig $member._titleSig $member._eventSig) {
          $cluster.members.Add($item)
          $placed = $true
          break
        }
      }
      if ($placed) { break }
    }
    if (-not $placed) {
      $members = New-Object System.Collections.Generic.List[object]
      $members.Add($item)
      $clusters.Add([pscustomobject]@{ members = $members })
    }
  }

  # --- score with a visible editorial meter ---------------------------------
  $scored = New-Object System.Collections.Generic.List[object]
  # A for loop, not foreach: reports split off a cluster below are appended as clusters
  # of their own and scored in turn.
  for ($ci = 0; $ci -lt $clusters.Count; $ci++) {
    $cluster = $clusters[$ci]
    $outlets = @($cluster.members | ForEach-Object { $_.source } | Sort-Object -Unique)
    # Each report is scored once, in the cluster it was first gathered into. A cluster
    # split below is scored again from these, not from scratch: a long chain splits many
    # times, and the meter costs about half a second a call under Windows PowerShell.
    foreach ($member in $cluster.members) {
      if (-not $member.PSObject.Properties['_meter']) {
        $member | Add-Member -NotePropertyName _meter -NotePropertyValue (Get-EditorialScore $member $outlets.Count $now) -Force
        $member | Add-Member -NotePropertyName _meterOutlets -NotePropertyValue $outlets.Count -Force
      }
    }
    # The representative is the member with the strongest complete evidence, not
    # automatically the longest lede or the first feed fetched. Corroboration is left out
    # of the comparison: it is the same for every member of a cluster.
    $best = @($cluster.members | Sort-Object -Property @{ Expression = { $_._meter.Score - $_._meter.Breakdown.corroboration }; Descending = $true },
                                                         @{ Expression = { $_.published }; Descending = $true })[0]
    # Only reports of the lead's own event stay with it (Test-NewsCorroboration). The
    # rest were chained in through a third report; they leave as a new cluster, so they
    # are neither cited under this story nor lost as candidates of their own.
    $sameEvent = New-Object System.Collections.Generic.List[object]
    $otherEvents = New-Object System.Collections.Generic.List[object]
    foreach ($member in $cluster.members) {
      if ([object]::ReferenceEquals($member, $best) -or (Test-NewsCorroboration $best $member)) { $sameEvent.Add($member) } else { $otherEvents.Add($member) }
    }
    if ($otherEvents.Count) {
      foreach ($member in $otherEvents) {
        if (-not $member.PSObject.Properties['_splitOff']) { $member | Add-Member -NotePropertyName _splitOff -NotePropertyValue $true -Force; $splitFromClusters++ }
      }
      $clusters.Add([pscustomobject]@{ members = $otherEvents })
      $cluster = [pscustomobject]@{ members = $sameEvent }
      $outlets = @($sameEvent | ForEach-Object { $_.source } | Sort-Object -Unique)
    }
    $meter = if ($best._meterOutlets -eq $outlets.Count) { $best._meter } else { Get-EditorialScore $best $outlets.Count $now }
    $namesCountry = if ([string]$best.countryMatch -eq 'external') { Test-NewsClusterNamesCountry $cluster.members $matchTerms } else { $true }
    # A home outlet's report that names somewhere abroad up front and the country only
    # further down is still home news: Libya Herald's "delegation from Hungarian company
    # ... a desalination plant in Libya" (9 Nov 2026). Its feed summary stops before the
    # country, so the item waits for the article text and is kept only if that names the
    # country (below, after enrichment). Regional feeds never get here: they must name it
    # up front.
    $mustNameCountry = -not (Test-NewsCountryLink ([string]$best.countryMatch) $outlets.Count $namesCountry)

    $others = New-Object System.Collections.Generic.List[object]
    $seenOutlet = @{}
    $seenOutlet[$best.source] = $true
    foreach ($member in @($cluster.members | Sort-Object -Property @{ Expression = { $_.tier } })) {
      if ($seenOutlet.ContainsKey($member.source)) { continue }
      if ($member.url -notmatch '^https?://') { continue }
      $seenOutlet[$member.source] = $true
      $others.Add([pscustomobject]@{
        name      = $member.source
        url       = $member.url
        title     = $member.title
        summary   = $member.summary
        published = if ($member.published) { $member.published.ToString('yyyy-MM-ddTHH:mm:ssZ') } else { '' }
      })
      if ($others.Count -ge 2) { break }
    }

    # get_Keys(): a headline word "keys" would answer .Keys (see Get-NewsSimilarity).
    $eventKey = @($best._eventSig.get_Keys() | Sort-Object | Select-Object -First 6) -join '-'
    $scored.Add([pscustomobject]@{
      title          = $best.title
      url            = $best.url
      summary        = $best.summary
      source         = $best.source
      sourceTier     = [int]$best.tier
      corroboration  = $outlets.Count
      alsoSources    = $others.ToArray()
      published      = if ($best.published) { $best.published.ToString('yyyy-MM-ddTHH:mm:ssZ') } else { '' }
      score          = [double]$meter.Score
      scoreBreakdown = $meter.Breakdown
      rankReasons    = $meter.Reasons
      topicHint      = [string]$meter.Topic
      confidence     = [string]$meter.Confidence
      ageHours       = $meter.AgeHours
      countryMatch   = [string]$best.countryMatch
      eventKey       = $eventKey
      itemId         = Get-NewsItemId $best.url $best.title $best.summary
      _titleSig      = $best._titleSig
      _eventSig      = $best._eventSig
      _mustNameCountry = $mustNameCountry
    })
  }

  # Selection applies outlet and topic diversity after base scoring and never admits
  # two candidates judged to be the same event. A relaxed pass fills thin countries
  # without relaxing event uniqueness.
  $eligible = @($scored.ToArray() | Where-Object { $_.score -ge $MinCandidateScore })
  if ($TopUp) {
    $before = $eligible.Count
    $eligible = @($eligible | Where-Object { ($null -eq $_.ageHours -or [double]$_.ageHours -le $MaxAgeHours) -and -not (Test-NewsPrinted $_ $printed[[string]$code] $matchTerms) })
    $printedBefore += $before - $eligible.Count
    if (-not $eligible.Count) {
      Write-Host ("  {0}  {1,-26} nothing new since the edition ({2} seen)" -f $code, $name, $before) -ForegroundColor DarkYellow
      continue
    }
  }
  # Today's news only (MaxAgeHours above), and only what this paper has not printed. An
  # item with no time is kept: the score already marks it down.
  # Big countries rank more candidates for their longer column (Get-NewsCountryExtraSlots).
  $countryLimit = $PerCountry + (Get-NewsCountryExtraSlots $code)
  $want = 0
  if ($TopUp) {
    $want = [Math]::Max(1, $FullColumn - [int]$printedToday[[string]$code])
    $countryLimit = $want + 3
  }
  $spare = @()
  if ($MaxAgeHours -gt 0 -and $eligible.Count) {
    $choice = Select-NewsForToday $eligible $MaxAgeHours $LastResortHours $ranIds $code
    $left = $eligible.Count - @($choice.Items).Count
    if ($choice.Why) {
      Write-Host ("      {0}: {1}" -f $code, $choice.Why) -ForegroundColor DarkGray
      $thinDays.Add($code)
    }
    if ($left -gt 0) {
      Write-Host ("      {0}: left out {1} item(s) older than {2}h or printed before" -f $code, $left, $MaxAgeHours) -ForegroundColor DarkGray
      $staleDroppedTotal += $left
    }
    if ($choice.Limit) { $countryLimit = $choice.Limit }
    $eligible = @($choice.Items)
    $spare = @($choice.Spare)
  }
  # Keep two no-model-cost reserves until evidence enrichment has run. The published
  # assignment slate remains six, but a thin feed item cannot crowd out a writeable one.
  $shortlistLimit = $countryLimit + 2
  # Up to three passes: a finalist the place checks turn away (below) leaves its slot to
  # the next candidate, as a dropped draft does at the writer, without paying for a draft.
  $pool = $eligible
  for ($selectPass = 1; $selectPass -le 3; $selectPass++) {
    $selected = @(Select-NewsCandidates $pool $shortlistLimit $liveSources)
    $turnedAwayIds = New-Object 'System.Collections.Generic.HashSet[string]'

    # Ranking stays cheap and feed-based. Fetch fuller article text only for the finalists,
    # and only when the feed did not already provide enough evidence to write from safely.
    # Once per finalist: a later pass meets the same ones again.
    foreach ($candidate in $selected) {
      if (-not $candidate.PSObject.Properties['evidenceWords']) {
        $articleEvidence = ''
        $feedWords = Get-TextWordCount ([string]$candidate.summary)
        if (-not $SkipArticleEnrichment -and $feedWords -lt 180 -and $candidate.url -match '^https?://') {
          $articleEvidence = Get-ArticleOnce ([string]$candidate.url)
        }
        $fingerprint = Get-EvidenceFingerprint ([string]$candidate.url) $articleEvidence
        if ($fingerprint) {
          if ($evidenceOwner.ContainsKey($fingerprint) -and $evidenceOwner[$fingerprint].url -ne [string]$candidate.url) {
            Write-Host ("      {0}: one text for two stories at {1}; used for neither" -f $code, $fingerprint.Split('|')[0]) -ForegroundColor DarkYellow
            $firstOwner = $evidenceOwner[$fingerprint]
            foreach ($u in @([string]$firstOwner.url, [string]$candidate.url)) { $articleCache[$u] = '' }
            $articleEvidence = ''
            if ($firstOwner.PSObject.Properties['evidenceWords'] -and $firstOwner.articleEvidence) {
              $firstOwner.articleEvidence = ''
              $firstOwner.evidenceWords = Get-TextWordCount ([string]$firstOwner.summary)
              $articlePagesEnriched--
            }
          } else { $evidenceOwner[$fingerprint] = $candidate }
        }
        $articleWords = Get-TextWordCount $articleEvidence
        if ($articleWords -lt 70 -or $articleWords -lt $feedWords) { $articleEvidence = '' }
        if ($articleEvidence) { $articlePagesEnriched++ }
        $candidate | Add-Member -NotePropertyName articleEvidence -NotePropertyValue $articleEvidence -Force
        $evidenceWords = [Math]::Max($feedWords, (Get-TextWordCount $articleEvidence))
        $candidate | Add-Member -NotePropertyName evidenceWords -NotePropertyValue $evidenceWords -Force
      }

      # Place, on everything the desk now has for the item (Get-NewsItemPlaceIssue).
      $turnAway = ''
      if ($candidate._mustNameCountry) {
        $fullText = ConvertTo-NewsText (([string]$candidate.title) + ' ' + ([string]$candidate.summary) + ' ' + ([string]$candidate.articleEvidence))
        if (-not (Get-NewsPlaceHits $fullText $deskTerms.StoryOwn $deskTerms.StoryForeign).Own) {
          $turnAway = 'one outlet, set abroad, never names ' + $name
          $countryLinkRejectedTotal++
        }
      }
      if (-not $turnAway) {
        $turnAway = Get-NewsItemPlaceIssue $candidate $deskTerms
        if ($turnAway) { $placeRejectedTotal++ }
      }
      if ($turnAway) {
        [void]$turnedAwayIds.Add([string]$candidate.itemId)
        Write-Host ("      {0}: turned away, {1}: {2}" -f $code, $turnAway, $candidate.title) -ForegroundColor DarkGray
      }
    }
    if (-not $turnedAwayIds.Count) { break }
    $pool = @($pool | Where-Object { -not $turnedAwayIds.Contains([string]$_.itemId) })
    $selected = @($selected | Where-Object { -not $turnedAwayIds.Contains([string]$_.itemId) })
    # All of them turned away: the best of what was left out, one story, rather than none.
    if (-not $selected.Count -and -not $pool.Count -and $spare.Count) {
      Write-Host ("      {0}: every pick was turned away; trying the {1} older item(s) left out" -f $code, $spare.Count) -ForegroundColor DarkGray
      $pool = $spare
      $spare = @()
      $countryLimit = 1
      $shortlistLimit = 3
      $selectPass = 1
    }
  }

  $selected = @(Select-NewsWriteableCandidates $selected $countryLimit $MinEvidenceWords)
  $evidenceReadyTotal += @($selected | Where-Object { [int]$_.evidenceWords -ge $MinEvidenceWords }).Count

  $ranked = @($selected | ForEach-Object {
    [pscustomobject][ordered]@{
      title             = $_.title
      url               = $_.url
      summary           = $_.summary
      source            = $_.source
      sourceTier        = $_.sourceTier
      corroboration     = $_.corroboration
      alsoSources       = $_.alsoSources
      published         = $_.published
      editorialScore    = $_.score
      selectionScore    = $_.selectionScore
      diversityPenalty  = $_.diversityPenalty
      scoreBreakdown    = $_.scoreBreakdown
      rankReasons       = $_.rankReasons
      topicHint         = $_.topicHint
      confidence        = $_.confidence
      ageHours          = $_.ageHours
      countryMatch      = $_.countryMatch
      eventKey          = $_.eventKey
      itemId            = $_.itemId
      articleEvidence   = $_.articleEvidence
      evidenceWords     = $_.evidenceWords
    }
  })

  # When a country comes out thin, say where the items went. Sudan filed one story from
  # three healthy feeds and there was no way to tell whether the feeds, the freshness
  # window, the clustering or the selection ate them without adding prints by hand.
  if ($ranked.Count -lt 3) {
    Write-Host ("      {0}: pool={1} rejected={2} fresh={3} clusters={4} eligible={5} selected={6}" -f `
                $code, $pool.Count, $editorialRejected, $fresh.Count, $clusters.Count, $eligible.Count, $ranked.Count) -ForegroundColor DarkGray
  }
  if (-not $ranked.Count) {
    Write-Host ("  {0}  {1,-26} nothing usable after clustering" -f $code, $name) -ForegroundColor DarkYellow
    continue
  }

  $corrob = @($ranked | Where-Object { $_.corroboration -gt 1 }).Count
  $result[[string]$code] = @{ country = $name; items = $ranked }
  if ($TopUp) { $result[[string]$code].want = $want; $result[[string]$code].have = [int]$printedToday[[string]$code] }
  $totalItems += $ranked.Count
  Write-Host ("  {0}  {1,-26} {2,2} stories from {3} source(s), {4} corroborated" -f `
              $code, $name, $ranked.Count, $liveSources, $corrob) -ForegroundColor Green
}

if ($result.Count -eq 0 -and $TopUp) {
  Write-Host "[fetch] second look: nothing new for $($codes -join ', ')" -ForegroundColor DarkYellow
} elseif ($result.Count -eq 0) {
  Write-Host "[fetch] every feed returned nothing across $($codes.Count) countries - systemic failure, not a quiet news day" -ForegroundColor Red
  exit 1
}

$sharedMoves = @(Split-SharedReports $result)
foreach ($move in $sharedMoves) { Write-Host ("      {0} keeps a report {1} had too: {2}" -f $move.keeper, $move.from, $move.title) -ForegroundColor DarkGray }
$totalItems -= $sharedMoves.Count

$payload = [ordered]@{
  fetched   = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
  days      = $Days
  topUp     = [bool]$TopUp
  stats     = [ordered]@{
    durationSeconds = [Math]::Round($runTimer.Elapsed.TotalSeconds, 1)
    editorialRejected = $editorialRejectedTotal
    staleDropped = $staleDroppedTotal
    thinDays = ($thinDays.ToArray() -join ' ')
    wireStories = $wireStories
    printedBefore = $printedBefore
    countryLinkRejected = $countryLinkRejectedTotal
    placeRejected = $placeRejectedTotal
    splitFromClusters = $splitFromClusters
    articlePagesAttempted = $articlePagesAttempted
    articlePagesEnriched = $articlePagesEnriched
    articlePagesFailed = $articlePagesFailed
    articlePagesSuppressed = $articlePagesSuppressed
    bareHeadlinesOpened = $bareOpenedTotal
    evidenceReady = $evidenceReadyTotal
    deadFeeds = $deadFeeds.Count
    deadOutlets = $deadOutlets.Count
  }
  byCountry = $result
}
[IO.File]::WriteAllText($outPath, ($payload | ConvertTo-Json -Depth 8), (New-Object Text.UTF8Encoding($false)))

Write-Host ''
Write-Host "[fetch] $totalItems stories across $($result.Count) countries -> data/feed-items.json" -ForegroundColor Green
if (-not $SkipArticleEnrichment) {
  Write-Host "[fetch] article evidence: $articlePagesEnriched enriched, $articlePagesFailed fallback(s), $articlePagesAttempted requested, $articlePagesSuppressed suppressed" -ForegroundColor DarkGray
  # 55 of the finalists of 29 Dec 2026 reached the writer without their article, and nothing
  # said whether the papers had refused, timed out or sent a page this reader cannot follow.
  if ($script:articleFaults) {
    foreach ($k in @($script:articleFaults.get_Keys() | Sort-Object)) { Write-Host ("[fetch]   article not read: {0}{1}" -f $k, $(if ($script:articleFaults[$k] -gt 1) { ' (' + $script:articleFaults[$k] + ' times)' } else { '' })) -ForegroundColor DarkGray }
  }
}
Write-Host "[fetch] continent-wide newsrooms: $($wires.Count) read, $wireStories country stories offered" -ForegroundColor DarkGray
Write-Host "[fetch] editorial gate rejected $editorialRejectedTotal low-value item(s); runtime $([Math]::Round($runTimer.Elapsed.TotalSeconds, 1))s" -ForegroundColor DarkGray
Write-Host "[fetch] $($script:opinionSectionTotal) item(s) left out: their paper files them under opinion or bought pages" -ForegroundColor DarkGray
if ($countryLinkRejectedTotal) {
  Write-Host "[fetch] country-link gate rejected $countryLinkRejectedTotal single-source foreign item(s)" -ForegroundColor DarkGray
}
if ($placeRejectedTotal) {
  Write-Host "[fetch] place check turned away $placeRejectedTotal item(s) set abroad that never name their desk's country" -ForegroundColor DarkGray
}
if ($splitFromClusters) {
  Write-Host "[fetch] $splitFromClusters report(s) split off a cluster whose lead covers another event" -ForegroundColor DarkGray
}
if ($deadFeeds.Count) {
  # By outlet, with the reason: one regional feed registered against 55 countries is one
  # failure, and "403" and "timed out" call for different fixes.
  Write-Host "[fetch] $($deadOutlets.Count) outlet feed(s) failed this run ($($deadFeeds.Count) country registrations):" -ForegroundColor DarkYellow
  foreach ($outletName in @($deadOutlets.Keys)) {
    $d = $deadOutlets[$outletName]
    Write-Host ("[fetch]   {0} ({1} countr{2}): {3}" -f $outletName, $d.countries, $(if ($d.countries -eq 1) { 'y' } else { 'ies' }), $d.why) -ForegroundColor DarkYellow
  }
  Write-Host '[fetch] run scripts/check-sources.ps1 -Fix if that list keeps growing.' -ForegroundColor DarkGray
}
exit 0
