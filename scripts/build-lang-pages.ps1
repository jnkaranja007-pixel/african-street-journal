#Requires -Version 5.1
<#
.SYNOPSIS
  Build the static pages of a translated edition (French, Portuguese, Swahili, Arabic):
  /<lang>/, /<lang>/<cc>/, /<lang>/<cc>/<slug>/ and /<lang>/sitemap.xml.
.DESCRIPTION
  Reads the translations (data/briefs-<lang>.json, written by translate-briefs.ps1), the
  English edition they came from (data/briefs-state.json) and the edition's words and
  country names (data/i18n/<lang>.json, UTF-8; this script stays ASCII).

  A story page keeps the English page's address under the language folder:
  /sn/<slug>/ in English is /fr/sn/<slug>/ in French. Each French page names its English
  original (hreflang, a link, and translationOfWork in its structured data).

  Pages already on disk stay until they are -StoryDays old, like the English ones; the
  translation store only holds the live edition, so data/pages-<lang>.json keeps the list
  of every page the edition has published, for the country pages and the sitemap.

  Since 15 Dec 2026 the site has had to stay under GitHub Pages' 1 GB limit. It was 745 MB
  and growing by about 21 MB a day, 60% of that from translated pages. So:
    - an edition for all of Africa (French, Portuguese, Swahili, Arabic) gives a page of
      its own only to its readers' countries ("priority"), the front page and the
      -TopStories best stories. Every story is still translated for the front page's
      language menu; the rest simply get no separate page.
    - after -RetireDays a translated page becomes a small redirect to the English story,
      and leaves the page list, the sitemap and the English page's hreflang links.
  A regional edition (with a "scope": Amharic, Hausa, Somali, Zulu) keeps every page for
  -StoryDays, as before, unless -RetireDays is given.

  A page with letters from another alphabet inside a word (scripts/lang-script.ps1) is
  held: it becomes the same small redirect to the English story, marked asj-held, and is
  written again as soon as there is a clean translation of the story.
#>
param(
  [string]$Lang = 'fr',
  [string]$BaseUrl = 'https://africanstreetjournal.com',
  [int]$StoryDays = 90,
  [int]$RetireDays = 14,
  [int]$TopStories = 25
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'page-files.ps1')    # Read-PageHtml, Write-PageHtml
. (Join-Path $PSScriptRoot 'story-shape.ps1')   # Get-StorySlug, Get-IsoInstant
. (Join-Path $PSScriptRoot 'lang-menu.ps1')     # Get-LangEditionList, Get-LangMenu
. (Join-Path $PSScriptRoot 'about-page.ps1')    # Read-AboutWords, Get-AboutBody
. (Join-Path $PSScriptRoot 'lang-script.ps1')   # Get-StrayWord, Get-StoryStrayWord
. (Join-Path $PSScriptRoot 'country-guides.ps1') # Set-GuideEdition, Write-RatePages, Write-FarmPages
. (Join-Path $PSScriptRoot 'holiday-pages.ps1') # Read-Holidays, Write-HolidayPages
. (Join-Path $PSScriptRoot 'election-page.ps1') # Read-Elections, Write-ElectionPage
$inv = [Globalization.CultureInfo]::InvariantCulture
$utf8 = New-Object Text.UTF8Encoding($false)
function Read-Json([string]$Path) { return ([IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8) | ConvertFrom-Json) }
function Esc([string]$s) { return [Net.WebUtility]::HtmlEncode($s) }
function U([string]$s) { return [Uri]::EscapeDataString($s) }
function JsonEsc([string]$s) { return $s.Replace('\', '\\').Replace('"', '\"').Replace("`r", ' ').Replace("`n", ' ').Replace('<', '\u003c') }
function Write-Page([string]$Path, [string]$Html) {
  New-Item -ItemType Directory -Force -Path (Split-Path $Path -Parent) | Out-Null
  Write-PageHtml $Path $Html
}
# The English story's address now, following its moved-story redirects (a story told
# again moves each time its headline is rewritten). A retired language page pointed at
# the English address it was translated from; when that address had moved, readers took
# two hops, and the old English address is swept on its own date, which could fall a day
# before the language page's: 19 retired pages did either on 16 Dec 2026. Only the head
# of each English page is read: a moved page is a few hundred bytes, a story page 20 KB.
function Get-EnglishHome([string]$Key) {
  $cur = $Key
  for ($hop = 0; $hop -lt 6; $hop++) {
    $kp = $cur -split '/'
    $f = Join-Path (Join-Path (Join-Path $root $kp[0]) $kp[1]) 'index.html'
    if (-not (Test-Path -LiteralPath $f)) { return $(if ($hop) { $cur } else { $Key }) }
    $fs = [IO.File]::OpenRead($f)
    try { $buf = New-Object byte[] 2048; $n = $fs.Read($buf, 0, 2048) } finally { $fs.Dispose() }
    $head = [Text.Encoding]::UTF8.GetString($buf, 0, $n)
    $mv = [regex]::Match($head, '<meta http-equiv="refresh" content="0; url=https?://[^/"]+/([a-z]{2})/([^/"]+)/"')
    if (-not $mv.Success) { return $cur }
    $next = "$($mv.Groups[1].Value)/$($mv.Groups[2].Value)"
    if ($next -eq $cur) { return $cur }
    $nf = Join-Path (Join-Path (Join-Path $root $mv.Groups[1].Value) $mv.Groups[2].Value) 'index.html'
    if (-not (Test-Path -LiteralPath $nf)) { return $cur }
    $cur = $next
  }
  return $cur
}
# The words of a story page that came from the translator: headline, summary, paragraphs
# and the why line. Not the byline, the picture credit or the links to other stories.
function Get-StoryPageText([string]$Html) {
  $at = $Html.IndexOf('<article'); $end = $Html.IndexOf('</article>')
  if ($at -lt 0 -or $end -lt $at) { return '' }
  $parts = [regex]::Matches($Html.Substring($at, $end - $at), '<h1[^>]*>(.*?)</h1>|<p(?: class="(?:dek|why)")?>(.*?)</p>', 'Singleline') | ForEach-Object { $_.Groups[1].Value + $_.Groups[2].Value }
  return [Net.WebUtility]::HtmlDecode((($parts -join "`n") -replace '<[^>]+>', ' '))
}
# Is a page's translation broken by stray letters? The English page is read only when the
# text looks wrong without it.
function Test-PageHasStray([string]$Html, [string]$Key) {
  $words = Get-StoryPageText $Html
  if (-not (Get-StrayWord $words $Lang)) { return $false }
  $kp = (Get-EnglishHome $Key) -split '/'
  $f = Join-Path (Join-Path (Join-Path $root $kp[0]) $kp[1]) 'index.html'
  $en = if (Test-Path -LiteralPath $f) { Get-StoryPageText ((Read-PageHtml $f)) } else { '' }
  return [bool](Get-StrayWord $words $Lang $en)
}
function Get-RetiredPage([string]$Target, [string]$Keep) {
  return "<!doctype html>`n<html lang=""en"">`n<head>`n<meta charset=""utf-8"">`n<title>The African Street Journal</title>`n<link rel=""canonical"" href=""$Target"">`n<meta http-equiv=""refresh"" content=""0; url=$Target"">`n$Keep`n<meta name=""viewport"" content=""width=device-width,initial-scale=1"">`n</head>`n<body><p><a href=""$Target"">$Target</a></p></body>`n</html>`n"
}

# The old address of a story whose page in this language is at a new one.
function Write-MovedPage([string]$File, [string]$Text, [string]$Target) {
  $keep = ([regex]::Matches($Text, '<meta name="asj-(story|published)" content="[^"]*">') | ForEach-Object { $_.Value }) -join "`n"
  Write-Page $File "<!doctype html>`n<html lang=""$Lang"" dir=""$($i18n.dir)"">`n<head>`n<meta charset=""utf-8"">`n<title>The African Street Journal</title>`n<link rel=""canonical"" href=""$Target"">`n<meta http-equiv=""refresh"" content=""0; url=$Target"">`n$keep`n<meta name=""viewport"" content=""width=device-width, initial-scale=1"">`n</head>`n<body>`n<p><a href=""$Target"">$Target</a></p>`n</body>`n</html>`n"
  $share = Join-Path (Split-Path $File) 'share.jpg'
  if (Test-Path $share) { Remove-Item -LiteralPath $share -Force }
}

$i18n = Read-Json (Join-Path $root "data\i18n\$Lang.json")
if ([string]$i18n.status -eq 'review') {
  # A language still being checked by a native speaker (scripts/build-review-sheet.ps1)
  # gets no public pages.
  Write-Host "[$Lang] in review; no pages built"
  exit 0
}
$T = $i18n.ui
$seg = [string]$i18n.path
$langRoot = Join-Path $root $seg
$storePath = Join-Path $root "data\briefs-$Lang.json"
$indexPath = Join-Path $root "data\pages-$Lang.json"
if (-not (Test-Path $storePath)) { Write-Host "[$Lang] no translations yet ($storePath)"; exit 0 }
$store = Read-Json $storePath
$state = Read-Json (Join-Path $root 'data\briefs-state.json')

# The words of the Listen button on a story page (story-kit.js mountListen).
$listenWords = @(foreach ($lw in @('Listen', 'Pause', 'Resume', 'Stop', 'Listen to this story', 'Pause reading', 'Resume reading', 'Reading aloud')) {
  $said = if ($i18n.app.$lw) { $i18n.app.$lw } else { $i18n.signals.$lw }
  if ($said) { """$lw"":""$(JsonEsc ([string]$said))""" }
}) -join ','
function Get-CountryName([string]$code) { $n = [string]$i18n.countries.$code; if ($n) { return $n }; return $code.ToUpperInvariant() }
function Get-Topic([string]$t) { $n = [string]$i18n.topics.$t; if ($n) { return $n }; return $t }
function Format-Day([string]$iso) {
  try { $d = [DateTimeOffset]::Parse($iso, $inv).UtcDateTime } catch { return '' }
  $fmt = if ($i18n.dateFormat) { [string]$i18n.dateFormat } else { '{d} {m} {y}' }
  return $fmt.Replace('{d}', [string]$d.Day).Replace('{m}', [string]$i18n.months[$d.Month - 1]).Replace('{y}', [string]$d.Year)
}
function Fill([string]$s, [string]$country) { return $s.Replace('{country}', $country) }

# Follow links, from the same file the English footers read.
$social = [IO.File]::ReadAllText((Join-Path $root 'data\social-config.js'))
function Get-Social([string]$k) { $m = [regex]::Match($social, "$k\s*:\s*'([^']*)'"); if ($m.Success) { return $m.Groups[1].Value }; return '' }
$follow = New-Object System.Collections.Generic.List[string]
if (Get-Social 'whatsapp') { $follow.Add("<a href=""https://whatsapp.com/channel/$(Get-Social 'whatsapp')"" rel=""me noopener"">WhatsApp</a>") }
if (Get-Social 'telegram') { $follow.Add("<a href=""https://t.me/$(Get-Social 'telegram')"" rel=""me noopener"">Telegram</a>") }
if (Get-Social 'x') { $follow.Add("<a href=""https://x.com/$(Get-Social 'x')"" rel=""me noopener"">X</a>") }
if (Get-Social 'instagram') { $follow.Add("<a href=""https://www.instagram.com/$(Get-Social 'instagram')/"" rel=""me noopener"">Instagram</a>") }
if (Get-Social 'youtube') { $follow.Add("<a href=""https://www.youtube.com/@$(Get-Social 'youtube')"" rel=""me noopener"">YouTube</a>") }
$followHtml = ''
if ($follow.Count) { $followHtml = '<span class="follow"> &middot; ' + (Esc $T.follow) + ' ' + ($follow -join ' &middot; ') + '</span>' }
$footer = '<footer>The African Street Journal &middot; ' + (Esc $T.footer) + $followHtml + '<script src="' + $BaseUrl + '/info-panel.min.js?v=231" defer></script></footer>'

# Right-to-left editions (Arabic): the shared stylesheet is written for left-to-right, so
# mirror its few one-sided margins, open the menu the other way, and drop letter-spacing,
# which breaks the joins between Arabic letters.
$rtlCss = ''
$arrow = '&rarr;'
if ([string]$i18n.dir -eq 'rtl') {
  $arrow = '&larr;'
  $rtlCss = '<style>html[dir=rtl] *{letter-spacing:0!important;word-spacing:normal!important}' +
    'html[dir=rtl] body,html[dir=rtl] h1,html[dir=rtl] h2,html[dir=rtl] p,html[dir=rtl] li,html[dir=rtl] .dek,html[dir=rtl] .rel-topic,html[dir=rtl] footer,html[dir=rtl] .src,html[dir=rtl] .meta{font-family:system-ui,-apple-system,"Segoe UI",Tahoma,"Noto Sans Arabic","Noto Naskh Arabic",sans-serif;text-transform:none}' +
    'html[dir=rtl] p,html[dir=rtl] li{line-height:1.8}' +
    'html[dir=rtl] .why b{margin-right:0;margin-left:8px}html[dir=rtl] .src a{margin-right:0;margin-left:14px}' +
    'html[dir=rtl] ul{padding-left:0;padding-right:20px}html[dir=rtl] .related ul{padding-right:0}' +
    'html[dir=rtl] .asj-info--right .asj-info-menu{right:auto;left:0}html[dir=rtl] .brand-lockup{direction:ltr;unicode-bidi:isolate}' +
    'html[dir=rtl] .asj-info-menu{text-align:right!important}html[dir=rtl] .asj-info .asj-info-menu>.asj-report::before{left:-200%;right:0}' +
    'html[dir=rtl] .asj-info .asj-info-menu>a{text-align:right!important}html[dir=rtl] .asj-info .asj-info-menu .asj-follow span{margin-right:0;margin-left:auto}' +
    'html[dir=rtl] .asj-info .asj-info-menu>.asj-follow,html[dir=rtl] .asj-info .asj-info-menu>.asj-langs{padding:8px 10px 0 2px!important}</style>'
}
# A script the shared fonts lack (Amharic's Ge'ez): name the system fonts that have it.
if ($i18n.font) {
  $rtlCss += '<style>body,h1,h2,p,li,.dek,.meta,.rel-topic,.why,footer,.asj-fb button,.asj-fb textarea{font-family:' + [string]$i18n.font + '!important;letter-spacing:0!important;text-transform:none!important}</style>'
}

# A language for one region's readers (Hausa, Somali...) covers only its "scope"
# countries: their country pages, and only those in the country list.
$scope = @($i18n.scope | Where-Object { $_ })
if ($scope.Count -and -not $PSBoundParameters.ContainsKey('RetireDays')) { $RetireDays = $StoryDays }

# Under each story, readers say how the translation reads. The box is plain HTML;
# info-panel.js turns the choice and the note into an email to the desk.
function Get-FeedbackBox([string]$url, [string]$enUrl, [string]$headline) {
  if (-not $T.fbSend) { return '' }
  $opts = @(@('Good', $T.fbGood), @('Small fixes', $T.fbFix), @('Wrong meaning', $T.fbWrong) | ForEach-Object { "<button type=""button"" data-v=""$($_[0])"" aria-pressed=""false"">$(Esc $_[1])</button>" }) -join ''
  return "<section class=""asj-fb"" data-lang=""$Lang"" data-langname=""$(Esc $i18n.englishName)"" data-url=""$url"" data-en=""$enUrl"" data-thanks=""$(Esc $T.fbThanks)"" aria-label=""$(Esc $T.fbTitle)""><h2 class=""section-label"">$(Esc $T.fbTitle)</h2><div class=""asj-fb-opts"" role=""group"">$opts</div><label for=""asj-fb-note"">$(Esc $T.fbNote)</label><textarea id=""asj-fb-note"" rows=""3""></textarea><button type=""button"" class=""asj-fb-send"" disabled>$(Esc $T.fbSend)</button><p class=""asj-fb-status"" role=""status"" aria-live=""polite""></p></section>"
}

$headCommon = @"
$($script:FILE_AGAIN)
<meta name="theme-color" content="#131313">
<script>(function(){var t;try{t=localStorage.getItem('asj:theme')}catch(e){}if(t!=='light'&&t!=='dark')t='light';document.documentElement.setAttribute('data-theme',t);var m=document.querySelector('meta[name="theme-color"]');if(m&&t==='light')m.setAttribute('content','#f5f2eb')})()</script>
<script src="/data/analytics-config.js" async onload="window.asjAnalytics&&asjAnalytics()"></script>
<script>(function(){var c=navigator.connection;if(c&&(c.saveData||/^(slow-2g|2g|3g)$/.test(String(c.effectiveType||''))))return;var h=document.head,p=document.createElement('link');p.rel='preconnect';p.href='https://fonts.gstatic.com';p.crossOrigin='';h.appendChild(p);var l=document.createElement('link');l.rel='stylesheet';l.media='print';l.onload=function(){this.media='all';this.onload=null};l.href='https://fonts.googleapis.com/css2?family=Playfair+Display:ital,wght@0,700;1,400;1,700&display=swap';h.appendChild(l);var f=document.createElement('link');f.rel='stylesheet';f.href='https://fonts.googleapis.com/css2?family=Playfair:ital,opsz,wght@0,96,700;1,96,400;1,96,700&display=swap&text=%C9%93%C9%97%C6%99%C6%B4%C6%81%C6%8A%C6%98%C6%B3%E2%82%A6%E2%82%B5%C9%9B%C9%94%C6%90%C6%86%C5%8B%C5%8A%E1%BA%B9%E1%BB%8D%E1%B9%A3%E1%BA%B8%E1%BB%8C%E1%B9%A2%C9%B2%C6%9D%C9%A3%C6%94';h.appendChild(f)})()</script>
<noscript><link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Playfair+Display:ital,wght@0,700;1,400;1,700&display=swap"><link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Playfair:ital,opsz,wght@0,96,700;1,96,400;1,96,700&amp;display=swap&amp;text=%C9%93%C9%97%C6%99%C6%B4%C6%81%C6%8A%C6%98%C6%B3%E2%82%A6%E2%82%B5%C9%9B%C9%94%C6%90%C6%86%C5%8B%C5%8A%E1%BA%B9%E1%BB%8D%E1%B9%A3%E1%BA%B8%E1%BB%8C%E1%B9%A2%C9%B2%C6%9D%C9%A3%C6%94"></noscript>
<link rel="stylesheet" href="$BaseUrl/static-pages.css?v=231">
<link rel="alternate" type="application/rss+xml" title="The African Street Journal ($(Esc $i18n.name))" href="$BaseUrl/$seg/feed.xml">
$rtlCss
<link rel="icon" href="$BaseUrl/favicon.ico" sizes="32x32"><link rel="icon" href="$BaseUrl/icon.svg" type="image/svg+xml"><link rel="apple-touch-icon" href="$BaseUrl/apple-touch-icon.png">
"@

# The masthead: the name, the crumb, the menu and the one language button (lang-menu.ps1:
# English and every other edition, each to this page's twin where there is one).
# The menu's own "English" link went into the language button (7 Dec 2026), so a page
# has one place to change language.
$langEditions = Get-LangEditionList $root
# The words of the exchange rate and farming pages, in the languages that have them.
$guideWords = (Read-GuideJson (Join-Path $root 'data/guides.json')).$Lang
$menuCcy = @{}   # country code -> its currency's folder under rates/
if ($guideWords) { foreach ($mp in (Read-GuideJson (Join-Path $root 'data/currencies.json')).PSObject.Properties) { foreach ($c in @($mp.Value.cc)) { $menuCcy[[string]$c] = $mp.Name.ToLowerInvariant() } } }
function Get-Masthead([string]$crumbHtml, [string]$englishUrl, [string]$selfUrl) {
  $selfPath = ''
  if ($selfUrl.StartsWith("$BaseUrl/$seg/")) { $selfPath = $selfUrl.Substring("$BaseUrl/$seg/".Length).Trim('/') }
  $langBtn = Get-LangMenu -Editions $langEditions -Current $Lang -Path $selfPath -SelfUrl $selfUrl -EnglishUrl $englishUrl -BaseUrl $BaseUrl -Label ([string]$i18n.app.Language) -AllLabel ([string]$T.langAll) -RegionalLabel ([string]$T.langRegional) -CountryName { param($c) Get-CountryName $c }
  $read = if ($T.menuRead) { "<p class=""asj-menu-h"">$(Esc $T.menuRead)</p>" } else { '' }
  $paper = if ($T.menuPaper) { "<p class=""asj-menu-h"">$(Esc $T.menuPaper)</p>" } else { '' }
  # On a country's pages these go to that country's own page (28 Dec 2026).
  $at = @{ rates = 'rates/'; farming = 'farming/'; holidays = 'holidays/' }
  if ($guideWords -and $selfPath -match '^([a-z]{2})(/|$)') {
    $mc = $Matches[1]
    foreach ($k in 'farming', 'holidays') { if (Test-Path (Join-Path $langRoot "$k/$mc/index.html")) { $at[$k] = "$k/$mc/" } }
    $mm = $menuCcy[$mc]
    if ($mm -and (Test-Path (Join-Path $langRoot "rates/$mm/index.html"))) { $at.rates = "rates/$mm/" }
  }
  $guideMenu = if ($guideWords) { "<a href=""$BaseUrl/$seg/$($at.rates)"">$(Esc $guideWords.menurates)</a><a href=""$BaseUrl/$seg/$($at.farming)"">$(Esc $guideWords.menufarming)</a><a href=""$BaseUrl/$seg/$($at.holidays)"">$(Esc $guideWords.menuholidays)</a><a href=""$BaseUrl/$seg/elections/"">$(Esc $guideWords.menuelections)</a>" } else { '' }
  $menu = "$read<a href=""$BaseUrl/$seg/"">$(Esc $T.edition)</a><a href=""$BaseUrl/$seg/#all-countries"">$(Esc $T.menuCountries)</a><a href=""$BaseUrl/markets/"">$(Esc $T.menuMarkets)</a>$guideMenu$paper<a href=""$BaseUrl/$seg/about/"">$(Esc $T.menuAbout)</a><a href=""$BaseUrl/contact/"">$(Esc $T.menuContact)</a><a href=""$BaseUrl/corrections/"">$(Esc $T.menuCorrections)</a><a href=""$BaseUrl/privacy/"">$(Esc $T.menuPrivacy)</a><a href=""$BaseUrl/terms/"">$(Esc $T.menuTerms)</a>"
  return "<header class=""masthead""><a class=""brand-lockup"" href=""$BaseUrl/$seg/""><em>The</em> African Street <b>Journal</b></a>$crumbHtml<details class=""asj-info asj-info--right""><summary>$(Esc $T.menu)</summary><div class=""asj-info-menu"">$menu</div></details>$langBtn</header>"
}

# --- the edition's stories: translations joined to their English originals ----------
$english = @{}
foreach ($prop in $state.byCountry.PSObject.Properties) { foreach ($b in @($prop.Value)) { if ($b.articleId) { $english[[string]$b.articleId] = @{ code = $prop.Name; b = $b } } } }

$pages = [ordered]@{}   # "cc/slug" -> record
# PowerShell 7 reads "published" back from JSON as a [datetime]; normalise it to the ISO
# string the rest of this script sorts, slices and compares (from 21 Nov 2026 every run on
# the runner threw on .Substring/.StartsWith here, so no language page was rebuilt).
if (Test-Path $indexPath) { try { foreach ($r in @((Read-Json $indexPath).pages)) { $r.published = [string](Get-IsoInstant $r.published); Set-StoryUnbroken $r $Lang; $pages["$($r.code)/$($r.slug)"] = $r } } catch {} }

# Pages on disk that the list lost. From 18 to 29 Nov 2026 the runs wrote story pages and
# then threw (the 21 Nov date bug) before saving data/pages-<lang>.json, so about 1,700
# pages per edition were live but missing from the sitemap, the feed, the country pages and
# the 90-day clean-up. Each page carries its own record (asj-story, asj-published, the
# headline, the summary and the topic), so read it back. A page whose English original is
# gone (a withdrawn story) is not put back. When the English story moved to another address
# and this edition already has the story there, the old page, listed or not, becomes a
# redirect to it, as the English one did, so the story is not listed twice (14 Dec 2026:
# French had 14 pages for one Sierra Leone story, 9 of them listed).
$topicBack = @{}
if ($i18n.topics) { foreach ($tp in $i18n.topics.PSObject.Properties) { $topicBack[[Net.WebUtility]::HtmlDecode([string]$tp.Value).Trim()] = $tp.Name } }
$adopted = 0
$redirected = 0
$movedTo = @{}   # "cc/slug" of a page that redirects -> "cc/slug" of the story's page now
$enMoved = @{}   # "cc/slug" of a live page whose English story moved -> its English address now
$enRelinked = 0  # live pages whose English links were pointed at the story's new address
$retired = @{}   # "cc/slug" of a page retired to the English story (see -RetireDays)
$held = @{}      # "cc/slug" of a page held back for stray letters: 'was' already, or 'now'
$swept = 0
$repointed = 0   # retired pages pointed again at an English story that had moved
$chained = 0     # old addresses pointed straight at the story's live page
$sweepCut = (Get-Date).ToUniversalTime().AddDays(-$StoryDays)
# A story taken down in English (data/wsj-withdrawn.json) is taken down here too, by its
# address or its id, and never built again. Until 27 Dec 2026 only the English builder read
# that list, so the translated copies of four withdrawn stories stayed up.
$withdrawnIds = @{}
$withdrawnPages = @{}
$withdrawnNow = 0
$withdrawnPath = Join-Path $root 'data/wsj-withdrawn.json'
if (Test-Path $withdrawnPath) {
  foreach ($w in (Read-Json $withdrawnPath).withdrawn.PSObject.Properties) {
    $withdrawnIds[[string]$w.Name] = $true
    foreach ($pg in @($w.Value.pages)) { if ($pg) { $withdrawnPages[[string]$pg] = $true } }
  }
}
foreach ($k in @($pages.Keys)) { if ($withdrawnPages.ContainsKey($k) -or $withdrawnIds.ContainsKey([string]$pages[$k].id)) { $pages.Remove($k); $withdrawnPages[$k] = $true } }
foreach ($cd in @(Get-ChildItem -Path $langRoot -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^[a-z]{2}$' })) {
  foreach ($sd in @(Get-ChildItem -Path $cd.FullName -Directory)) {
    $k = "$($cd.Name)/$($sd.Name)"
    $file = Join-Path $sd.FullName 'index.html'
    if ($withdrawnPages.ContainsKey($k)) { [IO.Directory]::Delete($sd.FullName, $true); $withdrawnNow++; continue }
    $listed = $pages.Contains($k)
    if (-not (Test-Path $file)) { continue }
    $text = (Read-PageHtml $file)
    $sid = [regex]::Match($text, '<meta name="asj-story" content="([^"]+)"')
    if ($sid.Success -and $withdrawnIds.ContainsKey($sid.Groups[1].Value)) { [IO.Directory]::Delete($sd.FullName, $true); if ($listed) { $pages.Remove($k) }; $withdrawnNow++; continue }
    # A redirect page (a retired page, or the old address of a story that moved) goes once
    # the story is -StoryDays old, like the English page it points to.
    if ($text.IndexOf('http-equiv="refresh"') -ge 0) {
      $stubPub = [regex]::Match($text, '<meta name="asj-published" content="([^"]+)"')
      $stubWhen = $null
      if ($stubPub.Success) { try { $stubWhen = [DateTimeOffset]::Parse([string](Get-IsoInstant $stubPub.Groups[1].Value), $inv).UtcDateTime } catch {} }
      if ($stubWhen -and $stubWhen -lt $sweepCut) { Remove-Item -Recurse -Force -LiteralPath $sd.FullName; if ($listed) { $pages.Remove($k) }; $swept++; continue }
      # A retired page points at an English story address (two segments; a language page's
      # own moved address has three). If that English address has since moved, point the
      # retired page at where the story is now.
      $ret = [regex]::Match($text, '<meta http-equiv="refresh" content="0; url=' + [regex]::Escape("$BaseUrl/") + '([a-z]{2})/([^/"]+)/"')
      if ($ret.Success) {
        $retired[$k] = 1; if ($listed) { $pages.Remove($k) }
        if ($text.IndexOf('<meta name="asj-held"') -ge 0) { $held[$k] = 'was' }
        $was = "$($ret.Groups[1].Value)/$($ret.Groups[2].Value)"
        $now = Get-EnglishHome $was
        if ($now -ne $was) {
          $keep = ([regex]::Matches($text, '<meta name="asj-(story|published|held)" content="[^"]*">') | ForEach-Object { $_.Value }) -join "`n"
          Write-Page $file (Get-RetiredPage "$BaseUrl/$now/" $keep)
          $repointed++
        }
        continue
      }
    }
    $enFile = Join-Path (Join-Path (Join-Path $root $cd.Name) $sd.Name) 'index.html'
    if (-not (Test-Path $enFile)) { continue }
    $self = [regex]::Match($text, '<meta http-equiv="refresh" content="0; url=' + [regex]::Escape("$BaseUrl/$seg/") + '([a-z]{2})/([^/"]+)/"')
    if ($self.Success) {
      $movedTo[$k] = "$($self.Groups[1].Value)/$($self.Groups[2].Value)"; if ($listed) { $pages.Remove($k) }
      # The story's new language page may since have been retired to the English story:
      # point this old address straight there, so readers take one hop, not two (915
      # French, Portuguese, Swahili and Arabic old addresses took two on 22 Dec 2026).
      # An old address can point at another old address of the same story: follow the chain,
      # and point it at the story's live page when that is more than one hop away (39 did).
      $selfNext = $self
      $selfRet = $null
      $selfLive = ''
      for ($hop = 0; $hop -lt 6; $hop++) {
        $selfFile = Join-Path (Join-Path (Join-Path $langRoot $selfNext.Groups[1].Value) $selfNext.Groups[2].Value) 'index.html'
        if (-not (Test-Path -LiteralPath $selfFile)) { break }
        $selfText = (Read-PageHtml $selfFile)
        $selfRet = [regex]::Match($selfText, '<meta http-equiv="refresh" content="0; url=' + [regex]::Escape("$BaseUrl/") + '([a-z]{2})/([^/"]+)/"')
        if ($selfRet.Success) { break }
        $selfHop = [regex]::Match($selfText, '<meta http-equiv="refresh" content="0; url=' + [regex]::Escape("$BaseUrl/$seg/") + '([a-z]{2})/([^/"]+)/"')
        if (-not $selfHop.Success) {
          if ($hop -gt 0 -and $selfText.IndexOf('http-equiv="refresh"') -lt 0) { $selfLive = "$($selfNext.Groups[1].Value)/$($selfNext.Groups[2].Value)" }
          break
        }
        $selfNext = $selfHop
      }
      $keep = ([regex]::Matches($text, '<meta name="asj-(story|published)" content="[^"]*">') | ForEach-Object { $_.Value }) -join "`n"
      if ($selfRet -and $selfRet.Success) {
        Write-Page $file (Get-RetiredPage "$BaseUrl/$(Get-EnglishHome "$($selfRet.Groups[1].Value)/$($selfRet.Groups[2].Value)")/" $keep)
        $repointed++
      } elseif ($selfLive -and $selfLive -ne $k) {
        $target = "$BaseUrl/$seg/$selfLive/"
        $movedTo[$k] = $selfLive
        Write-Page $file "<!doctype html>`n<html lang=""$Lang"" dir=""$($i18n.dir)"">`n<head>`n<meta charset=""utf-8"">`n<title>The African Street Journal</title>`n<link rel=""canonical"" href=""$target"">`n<meta http-equiv=""refresh"" content=""0; url=$target"">`n$keep`n<meta name=""viewport"" content=""width=device-width, initial-scale=1"">`n</head>`n<body>`n<p><a href=""$target"">$target</a></p>`n</body>`n</html>`n"
        $chained++
      }
      continue
    }
    if ($text.IndexOf('http-equiv="refresh"') -ge 0) { continue }
    # Follow the English story to its page now (a story told again moves each time its
    # headline is rewritten: one Sierra Leone story had 19 old English addresses by 14 Dec).
    $dest = ''
    $enText = (Read-PageHtml $enFile)
    for ($hop = 0; $hop -lt 5; $hop++) {
      $mv = [regex]::Match($enText, '<meta http-equiv="refresh" content="0; url=https?://[^/"]+/([a-z]{2})/([^/"]+)/"')
      if (-not $mv.Success) { break }
      $dest = "$($mv.Groups[1].Value)/$($mv.Groups[2].Value)"
      $nextEn = Join-Path (Join-Path (Join-Path $root $mv.Groups[1].Value) $mv.Groups[2].Value) 'index.html'
      if (-not (Test-Path $nextEn)) { $dest = ''; break }
      $enText = (Read-PageHtml $nextEn)
    }
    $twin = ''
    if ($dest -and $dest -ne $k) { $twin = Join-Path (Join-Path (Join-Path $langRoot ($dest -split '/')[0]) ($dest -split '/')[1]) 'index.html' }
    if ($twin -and (Test-Path $twin) -and ((Read-PageHtml $twin)).IndexOf('http-equiv="refresh"') -lt 0) {
      $movedTo[$k] = $dest
      Write-MovedPage $file $text "$BaseUrl/$seg/$dest/"
      if ($listed) { $pages.Remove($k) }
      $redirected++
      continue
    }
    # The English story moved but this edition has no page at its new address (the story
    # was not translated again): the page stays, and its English links (hreflang, x-default,
    # the read-in-English link, translationOfWork) follow the story to its page now, as
    # does its sitemap entry. On 23 Dec 2026, 98 live pages named an English redirect.
    if ($dest -and $dest -ne $k) {
      $enMoved[$k] = $dest
      $fixedText = $text.Replace("$BaseUrl/$k/", "$BaseUrl/$dest/")
      if ($fixedText -ne $text) { Write-PageHtml $file $fixedText; $text = $fixedText; $enRelinked++ }
    }
    if (Test-PageHasStray $text $k) { $held[$k] = 'now' }
    if ($listed) { continue }
    $mId =[regex]::Match($text, '<meta name="asj-story" content="([^"]+)"')
    $mPub = [regex]::Match($text, '<meta name="asj-published" content="([^"]+)"')
    $mH1 = [regex]::Match($text, '<h1[^>]*>(.*?)</h1>', 'Singleline')
    if (-not ($mId.Success -and $mPub.Success -and $mH1.Success)) { continue }
    $pub = Get-IsoInstant $mPub.Groups[1].Value
    if (-not $pub) { continue }
    $mDek = [regex]::Match($text, '<p class="dek">(.*?)</p>', 'Singleline')
    $dek = ''
    if ($mDek.Success) { $dek = [Net.WebUtility]::HtmlDecode(($mDek.Groups[1].Value -replace '<[^>]+>', '')).Trim() }
    $topic = ''
    $mTopic = [regex]::Match($text, '<div class="meta">[^<]*?&middot; ([^<]+)</div>')
    if ($mTopic.Success) { $topic = [string]$topicBack[[Net.WebUtility]::HtmlDecode($mTopic.Groups[1].Value).Trim()] }
    $pages[$k] = [pscustomobject]@{ code = $cd.Name; slug = $sd.Name; id = $mId.Groups[1].Value
                                    headline = [Net.WebUtility]::HtmlDecode(($mH1.Groups[1].Value -replace '<[^>]+>', '')).Trim(); dek = $dek; topic = $topic
                                    published = [string]$pub; frontRank = $null; frontRankOn = ''; score = $null }
    $adopted++
  }
}
if ($adopted) { Write-Host "[$Lang] $adopted older pages on disk put back on the page list" }
if ($redirected) { Write-Host "[$Lang] $redirected pages now redirect to the story's new address" }
if ($withdrawnNow) { Write-Host "[$Lang] $withdrawnNow pages of withdrawn stories taken down" }
if ($swept) { Write-Host "[$Lang] $swept redirect pages past $StoryDays days removed" }
if ($repointed) { Write-Host "[$Lang] $repointed retired pages now point straight at the English story's current address" }
if ($chained) { Write-Host "[$Lang] $chained old addresses now point straight at the story's page" }
if ($enRelinked) { Write-Host "[$Lang] $enRelinked pages now name the English story's new address" }

# Which stories get a page of their own (see -TopStories): the readers' own countries,
# the front page and the edition's best stories. A regional edition already translates
# only its own countries, so every one of its stories gets a page.
$pagePick = @{}
if (-not $scope.Count) {
  $prioSet = @{}
  foreach ($pc in @($i18n.priority | Where-Object { $_ })) { $prioSet[[string]$pc] = $true }
  $ranked = New-Object System.Collections.Generic.List[object]
  foreach ($prop in $state.byCountry.PSObject.Properties) {
    foreach ($b in @($prop.Value)) {
      $id = [string]$b.articleId
      if (-not $id) { continue }
      if ($prioSet.ContainsKey($prop.Name) -or $b.frontRank) { $pagePick[$id] = $true }
      $s = 0.0; [void][double]::TryParse([string]$b.selectionScore, [Globalization.NumberStyles]::Float, $inv, [ref]$s)
      $ranked.Add([pscustomobject]@{ id = $id; s = $s })
    }
  }
  foreach ($x in @($ranked | Sort-Object -Property s -Descending | Select-Object -First $TopStories)) { $pagePick[$x.id] = $true }
}
$notPicked = 0

# A tag-like token in a translation ("<a>" where a figure belonged, Hausa, Dec 2026) is
# never published; translate-briefs.ps1 now rejects it and does the story again.
$markup = '<\s*/?\s*[A-Za-z][^<>]{0,30}>'
foreach ($k in @($pages.Keys)) {
  if ([string]$pages[$k].headline -match $markup -or [string]$pages[$k].dek -match $markup) {
    $kp = $k -split '/'
    $dir = Join-Path (Join-Path $langRoot $kp[0]) $kp[1]
    if (Test-Path $dir) { Remove-Item -Recurse -Force $dir }
    $pages.Remove($k)
  }
}

$fresh = New-Object System.Collections.Generic.List[object]
$restored = 0
foreach ($p in $store.stories.PSObject.Properties) {
  $en = $english[$p.Name]
  if (-not $en) { continue }
  if ($withdrawnIds.ContainsKey([string]$p.Name)) { continue }
  $b = $en.b; $fr = $p.Value; $code = $en.code
  if (@(@($fr.headline, $fr.dek, $fr.why) + @($fr.paragraphs)) | Where-Object { [string]$_ -match $markup }) { continue }
  if (Get-StoryStrayWord $fr $Lang $b) { continue }
  if (-not (Test-StoryIsRenderable $b)) { continue }
  Set-StoryUnbroken $fr $Lang
  $slug = Get-StorySlug ([string]$b.headline) ([string]$b.articleId)
  # Only stories whose English page exists: the French page names it as its original.
  if (-not (Test-Path (Join-Path (Join-Path (Join-Path $root $code) $slug) 'index.html'))) { continue }
  $pub = Get-IsoInstant $b.published
  if (-not $pub) { continue }
  # A held page comes back with a clean translation; a retired one stays retired.
  $back = $held.ContainsKey("$code/$slug")
  if ($back) { $held.Remove("$code/$slug"); $retired.Remove("$code/$slug"); $restored++ }
  if ($retired.ContainsKey("$code/$slug")) { continue }
  # A story outside the pick keeps the page it already has, and gets none if it has none.
  if (-not $scope.Count -and -not $pagePick.ContainsKey($p.Name) -and -not $pages.Contains("$code/$slug") -and -not $back) { $notPicked++; continue }
  $rec = [pscustomobject]@{ code = $code; slug = $slug; id = $p.Name; headline = [string]$fr.headline; dek = [string]$fr.dek; topic = [string]$b.topic
                            published = [string]$pub; frontRank = $b.frontRank; frontRankOn = [string](Get-IsoDay $b.frontRankOn); score = $b.selectionScore }
  $fresh.Add([pscustomobject]@{ rec = $rec; b = $b; fr = $fr })
  $pages["$code/$slug"] = $rec
}

# Drop pages past their time, from the list and the disk.
$cut = (Get-Date).ToUniversalTime().AddDays(-$StoryDays)
foreach ($k in @($pages.Keys)) {
  $when = $null; try { $when = [DateTimeOffset]::Parse([string]$pages[$k].published, $inv).UtcDateTime } catch {}
  if (-not $when -or $when -lt $cut) {
    $kp = $k -split '/'
    $dir = Join-Path (Join-Path $langRoot $kp[0]) $kp[1]
    if (Test-Path $dir) { Remove-Item -Recurse -Force $dir }
    $pages.Remove($k)
  }
}

# Retire pages past -RetireDays: each becomes a small redirect to the English story (its
# links keep working, and search engines move to the English page), leaves the page list,
# and the English page stops naming it with hreflang. A link to it from a newer page stays:
# the redirect carries the reader to the English story.
# A page held for stray letters goes the same way whatever its age.
$retiredNow = 0
$heldNow = 0
$holding = @($pages.Keys | Where-Object { $held[$_] -eq 'now' }).Count
if ($RetireDays -lt $StoryDays -or $holding) {
  $retireCut = if ($RetireDays -lt $StoryDays) { (Get-Date).ToUniversalTime().AddDays(-$RetireDays) } else { [datetime]::MinValue }
  $twinLine = [regex]('<link rel="alternate" hreflang="' + [regex]::Escape($Lang) + '" href="' + [regex]::Escape("$BaseUrl/$seg/") + '([a-z]{2}/[^/"]+)/">\r?\n?')
  foreach ($k in @($pages.Keys)) {
    $when = $null; try { $when = [DateTimeOffset]::Parse([string]$pages[$k].published, $inv).UtcDateTime } catch {}
    $hold = $held[$k] -eq 'now'
    if (-not $hold -and (-not $when -or $when -ge $retireCut)) { continue }
    $kp = $k -split '/'
    $dir = Join-Path (Join-Path $langRoot $kp[0]) $kp[1]
    $file = Join-Path $dir 'index.html'
    $target = "$BaseUrl/$(Get-EnglishHome $k)/"
    if (Test-Path $file) {
      $text = (Read-PageHtml $file)
      $keep = ([regex]::Matches($text, '<meta name="asj-(story|published)" content="[^"]*">') | ForEach-Object { $_.Value }) -join "`n"
      if ($hold) { $keep += "`n<meta name=""asj-held"" content=""stray letters"">" }
      Write-Page $file (Get-RetiredPage $target $keep)
      $share = Join-Path $dir 'share.jpg'
      if (Test-Path $share) { Remove-Item -LiteralPath $share -Force }
    }
    $enFile = Join-Path (Join-Path (Join-Path $root $kp[0]) $kp[1]) 'index.html'
    if (Test-Path $enFile) {
      $enText = (Read-PageHtml $enFile)
      $enNew = $twinLine.Replace($enText, [Text.RegularExpressions.MatchEvaluator]{ param($m) if ($m.Groups[1].Value -eq $k) { '' } else { $m.Value } })
      # The page's language menu (scripts/lang-menu.ps1) named the twin too: it now opens the
      # edition's country page, as it does for a story with no translation, rather than a
      # redirect straight back to this page.
      $enNew = $enNew.Replace("href=""$BaseUrl/$seg/$k/""", "href=""$BaseUrl/$seg/$($kp[0])/""")
      if ($enNew -ne $enText) { Write-PageHtml $enFile $enNew }
    }
    $pages.Remove($k)
    $retired[$k] = 1
    if ($hold) { $heldNow++ } else { $retiredNow++ }
  }
}
# A story whose page at the new address is written in this very run: its old page goes to it
# now. Until 29 Dec 2026 that waited for the next run, so a corrected headline stayed up in
# the languages, beside the right one, for a night.
$movedNow = 0
$writing = @{}
foreach ($f in $fresh) { $writing["$($f.rec.code)/$($f.rec.slug)"] = $true }
foreach ($k in @($enMoved.Keys)) {
  $dest = [string]$enMoved[$k]
  if (-not $writing.ContainsKey($dest) -or $retired.ContainsKey($dest) -or $retired.ContainsKey($k)) { continue }
  $file = Join-Path (Join-Path $langRoot ($k -replace '/', '\')) 'index.html'
  if (-not (Test-Path $file)) { continue }
  Write-MovedPage $file (Read-PageHtml $file) "$BaseUrl/$seg/$dest/"
  $movedTo[$k] = $dest
  if ($pages.Contains($k)) { $pages.Remove($k) }
  $enMoved.Remove($k)
  $movedNow++
}
if ($movedNow) { Write-Host "[$Lang] $movedNow old addresses now redirect to pages written in this run" }
if ($retiredNow) { Write-Host "[$Lang] $retiredNow pages past $RetireDays days now redirect to the English story" }
if ($heldNow) { Write-Host "[$Lang] $heldNow pages with letters from another alphabet now redirect to the English story" }
if ($restored) { Write-Host "[$Lang] $restored such pages replaced with a clean translation" }
if ($notPicked) { Write-Host "[$Lang] $notPicked translated stories outside the readers' countries and the top $TopStories stay on the front page's language menu, with no page of their own" }
$all = @($pages.Values | Sort-Object -Property @{ Expression = { $_.published }; Descending = $true })
$byCountry = @{}
foreach ($r in $all) { if (-not $byCountry.ContainsKey($r.code)) { $byCountry[$r.code] = New-Object System.Collections.Generic.List[object] }; $byCountry[$r.code].Add($r) }

# The picture goes after the opening paragraph (10 Dec 2026): above it, the headline, summary,
# byline and a 16:9 photo filled a phone screen and the news itself started below it, which
# the site check (opening sentence on the first phone screen) caught on 3 of 10 pages.
function Add-PhotoAfterLead([string]$Body, [string]$Photo) {
  if (-not $Photo) { return $Body }
  $at = $Body.IndexOf('</p>')
  if ($at -lt 0) { return $Photo + "`n" + $Body }
  return $Body.Insert($at + 4, "`n" + $Photo)
}

# The English page's picture, captioned in this language (Dec 2026: the owner wants every
# story illustrated, in every edition). build-static-pages.ps1 chooses it (Get-StoryPhoto)
# and runs before this, so the figure is read off the English page: the same file photo or
# locator map. The caption keeps what needs no translating - a portrait's name and year, the
# photographer and the licence - and drops the English name of a place or building, which
# stays in the alt text. A map is captioned with the country's name in this language.
$photoFigure = [regex]::new('<figure class="(photo[^"]*)"><img src="([^"]+)" width="(\d+)" height="(\d+)" alt="([^"]*)"[^>]*><figcaption>(.*?)</figcaption></figure>')
function Get-LangPhoto($r) {
  if (-not $T.photoMap) { return '' }
  $enPage = Join-Path $root "$($r.code)\$($r.slug)\index.html"
  if (-not (Test-Path $enPage)) { return '' }
  $enHtml = (Read-PageHtml $enPage)
  # An English story that moved to a new address leaves a redirect; its picture is there.
  $mv = [regex]::Match($enHtml, '<meta http-equiv="refresh" content="0; url=https?://[^/"]+/([a-z]{2})/([^/"]+)/"')
  if ($mv.Success) {
    $enPage = Join-Path $root "$($mv.Groups[1].Value)\$($mv.Groups[2].Value)\index.html"
    if (-not (Test-Path $enPage)) { return '' }
    $enHtml = (Read-PageHtml $enPage)
  }
  $m = $photoFigure.Match($enHtml)
  if (-not $m.Success) { return '' }
  $cls = $m.Groups[1].Value; $src = $m.Groups[2].Value; $cap = $m.Groups[6].Value
  $img = "<img src=""$src"" width=""$($m.Groups[3].Value)"" height=""$($m.Groups[4].Value)"" alt=""{ALT}"" loading=""lazy"" decoding=""async""$(if ($src -match '^https://(?:upload|thumb)\.wikimedia\.org/') { ' ' + $script:PICTURE_AGAIN })>"
  $mm = [regex]::Match($src, '/photos/map-([a-z]{2})\.jpg$')
  if ($mm.Success) {
    $place = Esc (Get-CountryName $mm.Groups[1].Value)
    return "<figure class=""$cls"">" + $img.Replace('{ALT}', "$(Esc $T.photoMap): $place") +
      "<figcaption><span class=""photo-kind"">$(Esc $T.photoMap)</span> <bdi>$place</bdi></figcaption></figure>"
  }
  $cm = [regex]::Match($cap, 'Photo: (.*), via Wikimedia Commons$')
  $credit = if ($cm.Success) { $cm.Groups[1].Value } else { 'Wikimedia Commons' }
  $who = ''
  if ($cls -match 'photo--person') {
    $pm = [regex]::Match($cap, '^(?:<span[^>]*>[^<]*</span>\s*)?(.*?)\. Photo: ')
    if ($pm.Success) { $who = '<bdi>' + $pm.Groups[1].Value + '</bdi>. ' }
  } else {
    # The place's English name stays in the alt text; the year says the picture is not today's.
    $ym = [regex]::Match($cap, ', ((?:19|20)\d\d)\. Photo: ')
    if ($ym.Success) { $who = $ym.Groups[1].Value + ' &middot; ' }
  }
  return "<figure class=""$cls"">" + $img.Replace('{ALT}', $m.Groups[5].Value) +
    "<figcaption>$who<bdi>$credit</bdi> &middot; Wikimedia Commons</figcaption></figure>"
}
# Save-Data and 2G/3G readers skip the picture, as on the English pages.
$photoLite = "<script>(function(){var c=navigator.connection;if(c&&(c.saveData||/^(slow-2g|2g|3g)$/.test(String(c.effectiveType||''))))document.documentElement.className+=' asj-lite'})()</script>"

function Get-RelatedList($items, [switch]$CountryLabel) {
  $li = foreach ($r in $items) {
    $label = if ($CountryLabel) { Get-CountryName $r.code } else { Get-Topic $r.topic }
    "<li><a href=""$BaseUrl/$seg/$($r.code)/$($r.slug)/""><span class=""rel-topic"">$(Esc $label)</span>$(Esc $r.headline)</a></li>"
  }
  return "<ul>$($li -join '')</ul>"
}

# --- story pages ---------------------------------------------------------------------
foreach ($f in $fresh) {
  $r = $f.rec; $b = $f.b; $fr = $f.fr
  # Retired in this run (an edition story already past -RetireDays): its redirect stays.
  if ($retired.ContainsKey("$($r.code)/$($r.slug)")) { continue }
  $country = Get-CountryName $r.code
  $url = "$BaseUrl/$seg/$($r.code)/$($r.slug)/"
  $enUrl = "$BaseUrl/$($r.code)/$($r.slug)/"
  $paras = @($fr.paragraphs | ForEach-Object { "<p>$(Esc ([string]$_))</p>" }) -join "`n"
  $srcs = @($b.sources | Where-Object { $_.url -and $_.name })
  # <bdi>: an English outlet name inside Arabic text keeps its place in the line.
  $srcLinks = @($srcs | ForEach-Object { "<bdi><a href=""$(Esc $_.url)"" rel=""nofollow noopener"" target=""_blank"">$(Esc $_.name)</a></bdi>" })
  $byline = if ($srcLinks.Count -gt 1) { "$(Esc $T.sources) $(($srcLinks[0..($srcLinks.Count - 2)]) -join ', ') $(Esc $T.and) $($srcLinks[-1])" } elseif ($srcLinks.Count) { "$(Esc $T.source) $($srcLinks[0])" } else { '' }
  $words = (($fr.paragraphs -join ' ') -split '\s+').Count
  $mins = [Math]::Max(1, [int][Math]::Round($words / 200.0))
  $day = Format-Day $r.published
  # The English page hides a "why it matters" line that guesses, says the summary again or
  # says nothing (Test-ShowWhy, build-static-pages.ps1). Its translation is hidden too: on
  # 24 Dec 2026, 13 of 250 were on these pages and not on the English ones.
  $showWhy = [string]$fr.why -and -not (Test-WhyRestatesDek $b) -and -not (Test-WhyGuesses ([string]$b.why)) -and -not (Test-WhyGeneric ([string]$b.why))
  $photoHtml = Get-LangPhoto $r
  $image = if (Test-Path (Join-Path $root "og\$($r.code).jpg")) { "$BaseUrl/og/$($r.code).jpg" } else { "$BaseUrl/og-image.png" }
  $images = @($image)
  # A shared link shows the story's own picture, as on the English page (27 Dec 2026); a tall
  # one or a map of the country leaves the country's card.
  $pm = [regex]::Match($photoHtml, '^<figure class="photo[^"]*"><img src="(https://(?:upload|thumb)\.wikimedia\.org/[^"]+)" width="(\d+)" height="(\d+)"')
  if ($pm.Success -and [int]$pm.Groups[2].Value -ge 1.25 * [int]$pm.Groups[3].Value) {
    $image = [Net.WebUtility]::HtmlDecode($pm.Groups[1].Value)
    $images = @($image) + $images
  }
  $more = @($byCountry[$r.code] | Where-Object { $_.slug -ne $r.slug } | Select-Object -First 3)
  # The rest of Africa only where the country itself has fewer than three more stories.
  $latest = if ($more.Count -ge 3) { @() } else { @($all | Where-Object { $_.code -ne $r.code } | Select-Object -First 3) }
  $ld = [ordered]@{
    '@context' = 'https://schema.org'; '@type' = 'NewsArticle'; headline = $r.headline; description = $r.dek; inLanguage = $Lang
    datePublished = $r.published; url = $url; mainEntityOfPage = $url; image = $images
    translationOfWork = @{ '@type' = 'NewsArticle'; '@id' = $enUrl; url = $enUrl; inLanguage = 'en' }
    publisher = [ordered]@{ '@type' = 'NewsMediaOrganization'; name = 'The African Street Journal'; url = "$BaseUrl/"; logo = @{ '@type' = 'ImageObject'; url = "$BaseUrl/icon-512.png" } }
    isAccessibleForFree = $true
  }
  $ldJson = ($ld | ConvertTo-Json -Depth 6 -Compress).Replace('</', '<\/')
  $title = "$($r.headline) | $country | $($T.titleSuffix)"
  $waText = U "$($r.headline) $url"
  $html = @"
<!doctype html>
<html lang="$Lang" dir="$($i18n.dir)">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="max-image-preview:large">
<title>$(Esc $title)</title>
<meta name="description" content="$(Esc $r.dek)">
<link rel="canonical" href="$url">
<meta name="asj-story" content="$($r.id)">
<meta name="asj-published" content="$($r.published)">$(if ($photoHtml) { "`n$photoLite" })
<link rel="alternate" hreflang="en" href="$enUrl">
<link rel="alternate" hreflang="$Lang" href="$url">
<link rel="alternate" hreflang="x-default" href="$enUrl">
$headCommon
<meta property="og:site_name" content="The African Street Journal">
<meta property="og:type" content="article">
<meta property="og:locale" content="$($i18n.ogLocale)">
<meta property="og:title" content="$(Esc $r.headline)">
<meta property="og:description" content="$(Esc $r.dek)">
<meta property="og:url" content="$url">
<meta property="og:image" content="$(Esc $image)">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="$(Esc $r.headline)">
<meta name="twitter:description" content="$(Esc $r.dek)">
<meta name="twitter:image" content="$(Esc $image)">
<script type="application/ld+json">$ldJson</script>
</head>
<body>
<a class="skip-link" href="#main">$(Esc $T.skip)</a>
<div class="wrap">
  $(Get-Masthead " <span aria-hidden=""true"">/</span> <a href=""$BaseUrl/$seg/$($r.code)/"">$(Esc $country)</a>" $enUrl $url)
  <main id="main">
  <article class="story">
  <header class="story-head">
  <div class="meta">$(Esc $country) &middot; $(Esc (Get-Topic $r.topic))</div>
  <h1>$(Esc $r.headline)</h1>
  <p class="dek">$(Esc $r.dek)</p>
  <p class="byline">$byline &middot; <time datetime="$($r.published)">$(Esc $day)</time> &middot; <bdi>$(if ($T.readFormat) { Esc ([string]$T.readFormat).Replace('{n}', [string]$mins) } else { "$mins $(Esc $T.readMin)" })</bdi></p>
  <div class="asj-toolrow"></div>
  </header>
$(Add-PhotoAfterLead $paras $photoHtml)
$(if ($showWhy) { "<p class=""why""><b>$(Esc $T.why)</b>$(Esc ([string]$fr.why))</p>" })
<p class="meta"><a href="$enUrl" hreflang="en" lang="en">$(Esc $T.readEnglish) $arrow</a> $(Esc $T.note)</p>
  $(if ($srcLinks.Count) { "<h2 class=""section-label"">$(Esc $T.sourcesTitle)</h2>`n<div class=""src"">$($srcLinks -join '')</div>" })
  <div class="share-after">
  <div class="share" data-url="$url" data-title="$(Esc $r.headline)" role="group" aria-label="$(Esc $T.share)">
    <a class="share-wa" href="https://wa.me/?text=$waText" target="_blank" rel="noopener">WhatsApp</a>
    <button type="button" class="share-copy">$(Esc $T.copy)</button>
    <button type="button" class="share-native" hidden>$(Esc $T.shareNative)</button>
    <span class="share-status" role="status" aria-live="polite"></span>
  </div>
  </div>
$(Get-FeedbackBox $url $enUrl ([string]$b.headline))
  </article>
  <nav class="related" aria-label="$(Esc (Fill $T.moreFrom $country))">
    $(if ($more.Count) { "<h2 class=""section-label"">$(Esc (Fill $T.moreFrom $country))</h2>$(Get-RelatedList $more)" })
    $(if ($latest.Count) { "<h2 class=""section-label"">$(Esc $T.latest)</h2>$(Get-RelatedList $latest -CountryLabel)" })
    <p><a class="open" href="$BaseUrl/$seg/$($r.code)/">$(Esc (Fill $T.allCountry $country)) $arrow</a></p>
  </nav>
  </main>
  $footer
</div>
<script>window.ASJ_STORY_KIT=true;window.ASJ_LISTEN={"key":"$($r.code)/$($r.slug)","words":{$listenWords}}</script>
<script src="$BaseUrl/share.js" defer></script>
</body>
</html>
"@
  Write-Page (Join-Path (Join-Path (Join-Path $langRoot $r.code) $r.slug) 'index.html') $html
}

# A story page is written once, when it is new, so an older page kept its "Latest" links
# to stories taken down since: in Dec 2026, 26 Hausa pages linked a deleted page and showed
# its broken headline ("<a>" in place of a figure). Drop links to pages that are gone. A link
# to a page that now redirects (the story moved) points at the story's new page instead,
# unless the list already links it there.
$relRe = [regex]('<li><a href="' + [regex]::Escape("$BaseUrl/$seg/") + '([a-z]{2})/([^/"]+)/">.*?</a></li>')
$dropGone = [Text.RegularExpressions.MatchEvaluator]{ param($m)
  $key = "$($m.Groups[1].Value)/$($m.Groups[2].Value)"
  if ($held.ContainsKey($key)) { return '' }   # its headline may be the broken part
  if ($pages.Contains($key) -or $retired.ContainsKey($key)) { return $m.Value }
  $to = [string]$movedTo[$key]
  if ($to -and $pages.Contains($to) -and $text.IndexOf("href=""$BaseUrl/$seg/$to/""") -lt 0 -and -not $seenTo.ContainsKey($to)) { $seenTo[$to] = 1; return $m.Value.Replace("$BaseUrl/$seg/$key/", "$BaseUrl/$seg/$to/") }
  return ''
}
$relFixed = 0
foreach ($r in $all) {
  $file = Join-Path (Join-Path (Join-Path $langRoot $r.code) $r.slug) 'index.html'
  if (-not (Test-Path $file)) { continue }
  $text = (Read-PageHtml $file)
  $seenTo = @{}
  $new = $relRe.Replace($text, $dropGone)
  # A list left with nothing in it goes, and its heading with it.
  $new = [regex]::Replace($new, '<h2 class="section-label">[^<]*</h2><ul></ul>\s*', '')
  if ($new -ne $text) { Write-PageHtml $file $new; $relFixed++ }
}
if ($relFixed) { Write-Host "[lang] $Lang : fixed links to taken-down or moved stories on $relFixed pages" }

# Older pages get their picture too (10 Dec 2026, owner): pages written before pictures came to
# the language editions had none, and the ones written earlier that day had it above the
# opening paragraph. The translation of an older story is no longer in the store, so the page
# is not rebuilt: the English page's picture is put after its opening paragraph in place.
# Every story page on disk, not only those in data/pages-<lang>.json: about 1,600 Arabic pages
# from November were live but missing from that list (written while the 21 Nov date bug lost
# entries), and they need their picture as much.
$figRe = [regex]'\n?<figure class="photo[^"]*">.*?</figure>'
$picFixed = 0
$listHtml = @{}   # "ke/slug" -> the story's figure, for the lists below (Get-ListPhotoHtml)
$onDisk = @(Get-ChildItem -Path $langRoot -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^[a-z]{2}$' } |
  ForEach-Object { $cc = $_.Name; Get-ChildItem -Path $_.FullName -Directory | ForEach-Object { [pscustomobject]@{ code = $cc; slug = $_.Name } } })
foreach ($r in $onDisk) {
  $file = Join-Path (Join-Path (Join-Path $langRoot $r.code) $r.slug) 'index.html'
  if (-not (Test-Path $file)) { continue }
  $text = (Read-PageHtml $file)
  if ($text.IndexOf('name="asj-story"') -lt 0) { continue }
  # The story's own header, not the masthead's: the dek before it is no opening paragraph.
  $sh = $text.IndexOf('<header class="story-head"')
  if ($sh -lt 0) { continue }
  $head = $text.IndexOf('</header>', $sh)
  if ($head -lt 0) { continue }
  $listHtml["$($r.code)/$($r.slug)"] = $figRe.Match($text, $sh).Value
  # A picture placed inside the header (an earlier version of this pass) is moved too.
  $text0 = $text
  $inHead = $figRe.Match($text, $sh, $head - $sh)
  if ($inHead.Success) {
    $text = $text.Remove($inHead.Index, $inHead.Length)
    $head = $text.IndexOf('</header>', $sh)
  }
  $fig = $text.IndexOf('<figure class="photo', $head)
  $lead = $text.IndexOf('</p>', $head)
  # Captions opened with "File photo" until 30 Dec 2026: the figure is made again without it.
  $labelled = $fig -ge 0 -and $T.photoFile -and $text.IndexOf('<span class="photo-kind">' + (Esc $T.photoFile) + '</span>', $fig) -ge 0
  if ($fig -ge 0 -and $lead -ge 0 -and $fig -gt $lead -and -not $labelled) { continue }
  $photo = Get-LangPhoto $r
  if (-not $photo -and $labelled) { $photo = $figRe.Match($text, $fig).Value.Replace('<span class="photo-kind">' + (Esc $T.photoFile) + '</span>', '') }
  if (-not $photo) { continue }
  $listHtml["$($r.code)/$($r.slug)"] = $photo
  $body = $text.Substring($head)
  $body = $figRe.Replace($body, '', 1)
  $at = $body.IndexOf('</p>')
  if ($at -lt 0) { continue }
  $new = $text.Substring(0, $head) + $body.Insert($at + 4, "`n" + $photo)
  if ($new.IndexOf('asj-lite') -lt 0) {
    $hl = $new.IndexOf('<link rel="alternate" hreflang="en"')
    if ($hl -ge 0) { $new = $new.Insert($hl, $photoLite + "`n") }
  }
  if ($new -ne $text0) { Write-PageHtml $file $new; $picFixed++ }
}
if ($picFixed) { Write-Host "[lang] $Lang : added the picture to $picFixed older pages" }

# --- exchange rates and farming months, in the reader's language (26 Dec 2026) ------------
# /<lang>/rates/<code>/ and /<lang>/farming/<cc>/, the twins of the English pages, from the
# same files and the same functions (country-guides.ps1). The words are in data/guides.json;
# crops, foods and units use the app's own translated labels. A fault here leaves the news
# pages as they were.
$urls = New-Object System.Collections.Generic.List[string]
$guideCcy = @{}    # country code -> the currency whose page this edition has
$guideFarm = @{}   # country codes with a farming page
$guideOff = @{}    # country codes with a page of public holidays
if ($guideWords) {
  try {
    $guideWords | Add-Member -NotePropertyName sig -NotePropertyValue $i18n.signals -Force
    $info = @{}
    foreach ($m in [regex]::Matches([IO.File]::ReadAllText((Join-Path $root 'app.js'), [Text.Encoding]::UTF8), "(?m)^\s{2}([a-z]{2}):\s*\{\s*name:.*?\bregion:\s*(?:'([^']*)'|""([^""]*)"")")) {
      $info[$m.Groups[1].Value] = @{ name = (Get-CountryName $m.Groups[1].Value); region = $m.Groups[2].Value + $m.Groups[3].Value }
    }
    if ($info.Count -lt 50) { throw "only $($info.Count) countries read from app.js" }
    $guideMoney = Read-GuideJson (Join-Path $root 'data/currencies.json')
    foreach ($p in $guideMoney.PSObject.Properties) {
      $own = @($guideWords.money.($p.Name))
      if ($own.Count -lt 2) { throw "no $Lang name for $($p.Name)" }
      $p.Value.one = [string]$own[0]; $p.Value.many = [string]$own[1]; $p.Value.short = ''
    }
    $storyPages = @($all | ForEach-Object { [pscustomobject]@{ code = $_.code; slug = $_.slug; brief = [pscustomobject]@{ topic = $_.topic; headline = $_.headline } } })
    $isRtl = [string]$i18n.dir -eq 'rtl'
    $labels = (@('Currency', 'Currency converter', 'Swap', 'African countries', 'Most used', 'Other countries') | ForEach-Object {
      $lw = if ($i18n.app.$_) { [string]$i18n.app.$_ } else { [string]$i18n.signals.$_ }
      if ($lw) { """$_"":""$(JsonEsc $lw)""" } }) -join ','
    $conv = ',word:function(w){return{' + $labels + '}[w]||w}' + $(if ([string]$guideWords.decimal -eq ',') { ',decimal:","' })
    $guidePage = {
      param($Path, $Url, $Title, $Desc, $H1, $Body, $Head, $Scripts)
      $enUrl = "$BaseUrl/$Path/"
      $guideCss = if ($isRtl) { '<style>html[dir=rtl] .gd .gd-lead,html[dir=rtl] .gd a,html[dir=rtl] .gd table{font-family:system-ui,-apple-system,"Segoe UI",Tahoma,"Noto Sans Arabic",sans-serif}html[dir=rtl] .gd .gd-lead{line-height:1.5}html[dir=rtl] .gd th:not(.n):not(.m),html[dir=rtl] .gd td:not(.n):not(.m){padding-right:0;padding-left:12px}html[dir=rtl] .gd ul{padding-right:0}</style>' } else { '' }
      return @"
<!doctype html>
<html lang="$Lang" dir="$($i18n.dir)">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="max-image-preview:large">
<title>$(Esc $Title)</title>
<meta name="description" content="$(Esc $Desc)">
<link rel="canonical" href="$Url">
$headCommon
$(Get-GuideStyle)$guideCss
<meta property="og:site_name" content="The African Street Journal">
<meta property="og:type" content="website">
<meta property="og:locale" content="$($i18n.ogLocale)">
<meta property="og:title" content="$(Esc $H1)">
<meta property="og:description" content="$(Esc $Desc)">
<meta property="og:url" content="$Url">
<meta property="og:image" content="$BaseUrl/og-image.png">
<meta name="twitter:card" content="summary_large_image">
$Head
</head>
<body>
<div class="wrap page gd">
  $(Get-Masthead '' $enUrl $Url)
  <main id="main">
  <h1>$(Esc $H1)</h1>
$Body
  </main>
  $footer
</div>
$Scripts
</body>
</html>
"@
    }
    Set-GuideEdition @{ lang = $Lang; base = "$BaseUrl/$seg"; rtl = $isRtl; page = $guidePage; converter = $conv } $guideWords
    $guideFx = Read-GuideJson (Join-Path $root 'data/fx-history.json')
    $guideFacts = Read-GuideFacts $root
    $rateCount = Write-RatePages $guideFx $guideMoney $guideFacts $guideWords
    foreach ($c in @(Write-FarmPages $guideFacts $guideWords)) { $guideFarm[[string]$c] = 1 }
    foreach ($p in $guideMoney.PSObject.Properties) { if (Test-Path (Join-Path $langRoot "rates\$($p.Name.ToLowerInvariant())\index.html")) { foreach ($c in @($p.Value.cc)) { $guideCcy[[string]$c] = $p.Name } } }
    $guideHolidays = Read-Holidays $root
    if ($guideHolidays) { foreach ($c in @(Write-HolidayPages $guideHolidays $guideWords)) { $guideOff[[string]$c] = 1 } }
    $guideVotes = Read-Elections $root
    if ($guideVotes) { [void](Write-ElectionPage $guideVotes $guideWords $all) }
    Write-Host "[$Lang] $rateCount exchange rate pages, $($guideFarm.Count + 1) farming pages, $($guideOff.Count + 1) holiday pages"
  } catch { Write-Host "::warning::[$Lang] exchange rate and farming pages: $($_.Exception.Message)" }
}
# Two links under a country's name: what the dollar costs there, and when to plant.
function Get-GuideLinks([string]$Code) {
  $links = New-Object System.Collections.Generic.List[string]
  $ccy = [string]$guideCcy[$Code]
  if ($ccy) { $links.Add("<a href=""$BaseUrl/$seg/rates/$($ccy.ToLowerInvariant())/"">$(Esc (Join-GuideText $guideWords.rh @{ one = $guideMoney.$ccy.one }))</a>") }
  if ($guideFarm[$Code]) { $links.Add("<a href=""$BaseUrl/$seg/farming/$Code/"">$(Esc (Join-GuideText $(if (@(Get-GuideCrops $guideFacts[$Code] $guideWords).Count) { $guideWords.fh } else { $guideWords.ph }) (Get-GuidePlaceWords $Code $guideWords)))</a>") }
  if ($guideOff[$Code]) { $links.Add("<a href=""$BaseUrl/$seg/holidays/$Code/"">$(Esc (Join-GuideText $guideWords.hcalname (Get-GuidePlaceWords $Code $guideWords)))</a>") }
  if (-not $links.Count) { return '' }
  return "<ul class=""guide-links""><li>$($links -join '</li><li>')</li></ul>"
}

# --- country pages -------------------------------------------------------------------
function Get-ListPage([string]$title, [string]$dek, [string]$url, [string]$enUrl, [string]$crumb, [string]$bodyHtml) {
  return @"
<!doctype html>
<html lang="$Lang" dir="$($i18n.dir)">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>$(Esc $title) | $(Esc $T.titleSuffix)</title>
<meta name="description" content="$(Esc $dek)">
<link rel="canonical" href="$url">
<link rel="alternate" hreflang="en" href="$enUrl">
<link rel="alternate" hreflang="$Lang" href="$url">
<link rel="alternate" hreflang="x-default" href="$enUrl">
$headCommon
$photoLite
<meta property="og:site_name" content="The African Street Journal">
<meta property="og:type" content="website">
<meta property="og:locale" content="$($i18n.ogLocale)">
<meta property="og:title" content="$(Esc $title)">
<meta property="og:description" content="$(Esc $dek)">
<meta property="og:url" content="$url">
<meta property="og:image" content="$BaseUrl/og-image.png">
</head>
<body>
<div class="wrap">
  $(Get-Masthead $crumb $enUrl $url)
  <main id="main">
  <h1>$(Esc $title)</h1>
  <p class="dek">$(Esc $dek)</p>
$bodyHtml
  </main>
  $footer
</div>
</body>
</html>
"@
}
function Get-StoryList($items, [switch]$CountryLabel) {
  $seen = New-Object 'System.Collections.Generic.HashSet[string]'
  $li = foreach ($r in $items) {
    $label = if ($CountryLabel) { Get-CountryName $r.code } else { Get-Topic $r.topic }
    $pic = Get-ListPhotoHtml ([string]$listHtml["$($r.code)/$($r.slug)"]) $seen
    "<li><a href=""$BaseUrl/$seg/$($r.code)/$($r.slug)/"">$pic<span class=""rel-topic"">$(Esc $label) &middot; $(Esc (Format-Day $r.published))</span>$(Esc $r.headline)</a></li>"
  }
  return "<nav class=""related tp-list""><ul>$($li -join '')</ul></nav>"
}

# French and Portuguese join a country's name to the word before it: "du Kenya", "de
# l'Egypte", "das Comores". Their line says {of}, and data/guides.json has each country's.
function Get-CountryLine([string]$Text, [string]$Code, [string]$Name) {
  $line = Fill $Text $Name
  if ($guideWords -and $info[$Code]) { $line = Join-GuideText $line (Get-GuidePlaceWords $Code $guideWords) }
  return $line.Replace('{of}', $Name)
}
$codes = @($state.byCountry.PSObject.Properties.Name | Where-Object { -not $scope.Count -or $scope -contains $_ } | Sort-Object { Get-CountryName $_ })
foreach ($code in $codes) {
  $country = Get-CountryName $code
  $items = if ($byCountry.ContainsKey($code)) { @($byCountry[$code] | Select-Object -First 60) } else { @() }
  $body = if ($items.Count) { Get-StoryList $items } else { "<p>$(Esc $T.countryEmpty)</p>" }
  $body = (Get-GuideLinks $code) + $body
  # Older stories, and those this edition gives no page of their own, are in English.
  if ($T.englishEdition) { $body += "<p class=""meta""><a href=""$BaseUrl/$code/"" hreflang=""en"" lang=""en"">$(Esc $T.englishEdition) $(if ($i18n.dir -eq 'rtl') { '&larr;' } else { '&rarr;' })</a></p>" }
  Write-Page (Join-Path (Join-Path $langRoot $code) 'index.html') (Get-ListPage (Fill $T.countryTitle $country) (Get-CountryLine $T.countryDek $code $country) "$BaseUrl/$seg/$code/" "$BaseUrl/$code/" " <span aria-hidden=""true"">/</span> <a href=""$BaseUrl/$seg/$code/"">$(Esc $country)</a>" $body)
}

# --- the edition's front page --------------------------------------------------------
# Today's front-page stories first (the English desk's own order), then the newest.
# 4 Dec 2026: the lead used to need a story PUBLISHED on the newest day, so the desk's
# picks from the evening before never qualified and the French front page fell back to
# newest-first: Ghana, Nigeria, then Sierra Leone three times, with no Senegal, Cameroon
# or DR Congo story in the top 40. Now the picks are those of the latest edition day
# (frontRankOn), the edition's own readers' countries ("priority" in data/i18n/<lang>.json:
# French-speaking Africa for fr, Portuguese-speaking for pt, East Africa for sw) come
# first within each day, and no country takes more than two of the first twenty places.
$prio = @{}
$pi = 0
foreach ($pc in @($i18n.priority | Where-Object { $_ })) { $prio[[string]$pc] = $pi; $pi++ }
$frontDay = @($all | Where-Object { $_.frontRank -and $_.frontRankOn } | ForEach-Object { [string]$_.frontRankOn } | Sort-Object)
$frontDay = if ($frontDay.Count) { $frontDay[-1] } else { '' }
$lead = @($all | Where-Object { $_.frontRank -and $frontDay -and [string]$_.frontRankOn -eq $frontDay } |
  Sort-Object -Property @{ Expression = { if ($prio.ContainsKey($_.code)) { 0 } else { 1 } } }, @{ Expression = { [int]$_.frontRank } })
function Get-LangScore($r) { $s = 0.0; [void][double]::TryParse([string]$r.score, [Globalization.NumberStyles]::Float, $inv, [ref]$s); return $s }
# The last 24 hours are one block: a story filed at 02:00 does not outrank a bigger one from 20:00.
$freshCut = ''
if ($all.Count) { try { $freshCut = [DateTimeOffset]::Parse([string]$all[0].published, $inv).UtcDateTime.AddHours(-24).ToString('yyyy-MM-ddTHH:mm:ssZ', $inv) } catch {} }
$ordered = @($all | Where-Object { $lead -notcontains $_ } |
  Sort-Object -Property @{ Expression = { if ($_.published -ge $freshCut) { 'z' } else { $_.published.Substring(0, 10) } }; Descending = $true },
                        @{ Expression = { if ($prio.ContainsKey($_.code)) { 0 } else { 1 } } },
                        @{ Expression = { Get-LangScore $_ }; Descending = $true },
                        @{ Expression = { $_.published }; Descending = $true })
$perCountry = @{}
foreach ($r in $lead) { $perCountry[$r.code] = 1 + [int]$perCountry[$r.code] }
$rest = New-Object System.Collections.Generic.List[object]
$later = New-Object System.Collections.Generic.List[object]
foreach ($r in $ordered) {
  if ($lead.Count + $rest.Count -lt 20 -and [int]$perCountry[$r.code] -ge 2) { $later.Add($r); continue }
  $perCountry[$r.code] = 1 + [int]$perCountry[$r.code]
  $rest.Add($r)
}
$rest = @(([object[]]$rest.ToArray() + [object[]]$later.ToArray()) | Select-Object -First ([Math]::Max(0, 60 - $lead.Count)))
$countryLinks = @($codes | ForEach-Object { "<li><a href=""$BaseUrl/$seg/$_/"">$(Esc (Get-CountryName $_))</a></li>" }) -join ''
$homeBody = "<h2 class=""section-label"">$(Esc $T.homeLatest)</h2>$(Get-StoryList (@($lead) + @($rest)) -CountryLabel)<h2 class=""section-label"" id=""all-countries"">$(Esc $T.homeCountries)</h2><nav class=""related""><ul class=""cols"">$countryLinks</ul></nav>"
Write-Page (Join-Path $langRoot 'index.html') (Get-ListPage $T.homeTitle $T.homeDek "$BaseUrl/$seg/" "$BaseUrl/" '' $homeBody)

# --- About, in the reader's language (24 Dec 2026) ----------------------------------
# It was in English only. Words in data/about.json; layout in about-page.ps1.
$aboutWords = (Read-AboutWords $root).$Lang
if ($aboutWords) {
  $aboutSeen = New-Object 'System.Collections.Generic.HashSet[string]'
  $aboutCodes = @{}
  $aboutStories = New-Object System.Collections.Generic.List[string]
  foreach ($r in (@($lead) + @($rest))) {
    if ($aboutStories.Count -ge 3) { break }
    if (-not $r -or $aboutCodes[$r.code]) { continue }
    $pic = Get-ListPhotoHtml ([string]$listHtml["$($r.code)/$($r.slug)"]) $aboutSeen
    if (-not $pic) { continue }
    $aboutCodes[$r.code] = $true
    $aboutStories.Add("<li><a href=""$BaseUrl/$seg/$($r.code)/$($r.slug)/"">$pic<span class=""rel-topic"">$(Esc (Get-CountryName $r.code))</span>$(Esc $r.headline)</a></li>")
  }
  $aboutLinks = @(
    @{ head = $aboutWords.d1; text = $aboutWords.d1t; href = "$BaseUrl/$seg/#all-countries" }
    @{ head = $aboutWords.d2; text = $aboutWords.d2t; href = "$BaseUrl/?lang=$Lang#ask" }
    @{ head = $aboutWords.d3; text = $aboutWords.d3t; href = "$BaseUrl/markets/" }
  )
  $aboutLanguages = @(@{ name = 'English'; code = 'en'; href = "$BaseUrl/about/" }) + @($langEditions | Where-Object { $_.name } | ForEach-Object {
    @{ name = $_.name; code = $_.code; href = "$BaseUrl/$($_.seg)/$(if ($_.about -or $_.code -eq $Lang) { 'about/' })" } })
  $aboutToday = 0
  foreach ($p in $state.byCountry.PSObject.Properties) { $aboutToday += @($p.Value).Count }
  $aboutBody = Get-AboutBody -Words $aboutWords -StoryCount $aboutToday -LanguageCount $aboutLanguages.Count -Links $aboutLinks -Stories $aboutStories -Languages $aboutLanguages -BaseUrl $BaseUrl -CorrectionsUrl "$BaseUrl/corrections/"
  $aboutHtml = (Get-ListPage $aboutWords.title $aboutWords.desc "$BaseUrl/$seg/about/" "$BaseUrl/about/" '' $aboutBody).Replace("<p class=""dek"">$(Esc $aboutWords.desc)</p>`n", '')
  Write-Page (Join-Path (Join-Path $langRoot 'about') 'index.html') $aboutHtml
}

# --- sitemap with hreflang pairs, and the page list --------------------------------
$sb = New-Object System.Text.StringBuilder
[void]$sb.AppendLine('<?xml version="1.0" encoding="UTF-8"?>')
[void]$sb.AppendLine('<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">')
function Add-Url([string]$loc, [string]$en, [string]$mod) {
  [void]$sb.AppendLine("  <url><loc>$loc</loc>$(if ($mod) { "<lastmod>$mod</lastmod>" })<xhtml:link rel=""alternate"" hreflang=""$Lang"" href=""$loc""/><xhtml:link rel=""alternate"" hreflang=""en"" href=""$en""/></url>")
}
Add-Url "$BaseUrl/$seg/" "$BaseUrl/" ''
if ($aboutWords) { Add-Url "$BaseUrl/$seg/about/" "$BaseUrl/about/" '' }
foreach ($code in $codes) { Add-Url "$BaseUrl/$seg/$code/" "$BaseUrl/$code/" '' }
foreach ($u in $urls) { Add-Url $u $u.Replace("$BaseUrl/$seg/", "$BaseUrl/") '' }
foreach ($r in $all) {
  $enKey = "$($r.code)/$($r.slug)"
  if ($enMoved.ContainsKey($enKey)) { $enKey = [string]$enMoved[$enKey] }
  Add-Url "$BaseUrl/$seg/$($r.code)/$($r.slug)/" "$BaseUrl/$enKey/" ($r.published.Substring(0, 10))
}
[void]$sb.AppendLine('</urlset>')
Write-Page (Join-Path $langRoot 'sitemap.xml') $sb.ToString()

# --- RSS feed and Google News sitemap for the edition (30 Nov 2026) --------------------
# Feed readers and Google News picked up only the English edition. The feed holds the 50
# newest stories; the news sitemap holds the last two days, as Google News asks.
function X([string]$s) { return [Security.SecurityElement]::Escape($s) }
$rss = New-Object System.Text.StringBuilder
[void]$rss.AppendLine('<?xml version="1.0" encoding="UTF-8"?>')
[void]$rss.AppendLine('<rss version="2.0" xmlns:atom="http://www.w3.org/2005/Atom"><channel>')
[void]$rss.AppendLine("<title>$(X $T.homeTitle)</title><link>$BaseUrl/$seg/</link><description>$(X $T.homeDek)</description><language>$Lang</language>")
[void]$rss.AppendLine("<atom:link href=""$BaseUrl/$seg/feed.xml"" rel=""self"" type=""application/rss+xml""/>")
$news = New-Object System.Text.StringBuilder
[void]$news.AppendLine('<?xml version="1.0" encoding="UTF-8"?>')
[void]$news.AppendLine('<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:news="http://www.google.com/schemas/sitemap-news/0.9">')
$newsCut = (Get-Date).ToUniversalTime().AddDays(-2)
foreach ($r in @($all | Select-Object -First 50)) {
  $link = "$BaseUrl/$seg/$($r.code)/$($r.slug)/"
  $when = $null; try { $when = [DateTimeOffset]::Parse([string]$r.published, $inv).ToUniversalTime() } catch {}
  $pub = if ($when) { "<pubDate>$($when.ToString('r', $inv))</pubDate>" } else { '' }
  [void]$rss.AppendLine("<item><title>$(X $r.headline)</title><link>$link</link><guid isPermaLink=""true"">$link</guid><category>$(X (Get-CountryName $r.code))</category><description>$(X $r.dek)</description>$pub</item>")
  if ($when -and $when.UtcDateTime -ge $newsCut) {
    [void]$news.AppendLine("  <url><loc>$link</loc><news:news><news:publication><news:name>The African Street Journal</news:name><news:language>$Lang</news:language></news:publication><news:publication_date>$($when.ToString('yyyy-MM-ddTHH:mm:ssZ', $inv))</news:publication_date><news:title>$(X $r.headline)</news:title></news:news></url>")
  }
}
[void]$rss.AppendLine('</channel></rss>')
[void]$news.AppendLine('</urlset>')
Write-Page (Join-Path $langRoot 'feed.xml') $rss.ToString()
Write-Page (Join-Path $langRoot 'news-sitemap.xml') $news.ToString()

[IO.File]::WriteAllText($indexPath, (ConvertTo-Json -InputObject ([ordered]@{ generated = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ', $inv); pages = @($all) }) -Depth 4 -Compress), $utf8)
Write-Host "[$Lang] $($fresh.Count) story pages written, $($all.Count) in the edition, $($codes.Count) country pages"
exit 0
