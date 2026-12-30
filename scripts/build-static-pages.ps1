#Requires -Version 5.1
<#
.SYNOPSIS
  Generate a crawlable HTML page per country, plus sitemap.xml and robots.txt.
.DESCRIPTION
  The app routes on hash fragments (#/ke). Search engines discard everything after
  the '#', so the entire journal is one URL to a crawler, and that URL is a near-empty
  shell because all content renders client-side from JS. Every country is invisible.

  This writes a real page per country at /<iso>/ containing the actual story text as
  HTML, with its own title, description and canonical link. Crawlers get text; readers
  get a link through to the interactive dossier. The app itself is untouched.

  Re-run after every desk run so the static pages track the stories.
.USAGE
  powershell -ExecutionPolicy Bypass -File scripts/build-static-pages.ps1
  powershell -ExecutionPolicy Bypass -File scripts/build-static-pages.ps1 -BaseUrl https://africanstreetjournal.com
.NOTES
  -BaseUrl must be the live origin with no trailing slash. It is the one thing to
  change on the day a custom domain goes live.
#>
param(
  # The live origin, no trailing slash. Every canonical, og:url and sitemap entry is
  # built from this, so it is the one value to change if the domain ever moves again.
  [string]$BaseUrl = 'https://africanstreetjournal.com',
  # How long a story keeps a page of its own, from the date the page was published.
  # Past this it is swept and 404.html lands the reader on the country rather than a
  # dead end. 90 days, not 7: Google sends readers searching the names in a story for
  # weeks after it ran ("simon akpo", "gabon platform" in Search Console, Nov 2026).
  [int]$StoryDays = 90
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent

# The language editions (scripts/build-lang-pages.ps1, after the desk; one per file in
# data/i18n): pages that have a translated twin name it with hreflang, so search engines
# show French, Portuguese, Swahili or Arabic readers that page. The same list makes the
# one language button in every masthead (lang-menu.ps1).
. (Join-Path $PSScriptRoot 'lang-menu.ps1')     # Get-LangEditionList, Get-LangMenu
. (Join-Path $PSScriptRoot 'about-page.ps1')    # Read-AboutWords, Get-AboutBody
. (Join-Path $PSScriptRoot 'prize-page.ps1')    # Read-PrizeWords, Get-PrizeBody
$langEditions = Get-LangEditionList $root
$readInList = Get-ReadInList $root
function Get-LangAlternates([string]$Canonical) {
  $path = $Canonical.Substring($BaseUrl.Length).Trim('/')
  $isCountry = $path -match '^[a-z]{2}$'
  $leOut = foreach ($le in $langEditions) {
    # A regional edition (Hausa, Somali...) has country pages only for its own countries.
    if ($isCountry -and $le.scope.Count -and $le.scope -notcontains $path) { continue }
    if ($isCountry -or $le.pages.Contains($path)) { "<link rel=""alternate"" hreflang=""$($le.code)"" href=""$BaseUrl/$($le.seg)/$path/"">" }
  }
  return (@($leOut) -join "`n")
}

# Get-IsoDay lives here so the page builder, the merge and the publication gate all
# read a date stamp the same way. See the note in story-shape.ps1.
. (Join-Path $PSScriptRoot 'page-files.ps1')    # Read-PageHtml, Write-PageHtml
. (Join-Path $PSScriptRoot 'story-shape.ps1')   # Get-IsoDay, Get-StorySlug, Import-PublishedEdition
. (Join-Path $PSScriptRoot 'share-image.ps1')   # New-StoryShareImage
. (Join-Path $PSScriptRoot 'news-ranking.ps1')  # Get-NewsDeskTerms, Get-StoryPlaceIssue
. (Join-Path $PSScriptRoot 'story-threads.ps1') # New-StoryThreadIndex, Get-StoryThread
. (Join-Path $PSScriptRoot 'morning-mail.ps1')  # Get-KitForm, Get-MailStories, Get-MailPageBody
. (Join-Path $PSScriptRoot 'week-ahead.ps1')    # Get-WeekAhead
. (Join-Path $PSScriptRoot 'country-guides.ps1') # Write-RatePages, Write-FarmPages, Get-CountryGlance
. (Join-Path $PSScriptRoot 'holiday-pages.ps1') # Read-Holidays, Write-HolidayPages, Get-NextHoliday
. (Join-Path $PSScriptRoot 'election-page.ps1') # Read-Elections, Write-ElectionPage, Get-NextVote
$placeRegistry = [IO.File]::ReadAllText((Join-Path $root 'data\sources.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
$BaseUrl = $BaseUrl.TrimEnd('/')

# --- country metadata out of app.js -----------------------------------------
$appJs = [IO.File]::ReadAllText((Join-Path $root 'app.js'))
$info = @{}
# Accept either quote style. Entries whose name or capital contains an apostrophe are
# written with double quotes in app.js ("Cote d'Ivoire", "N'Djamena"), and a
# single-quote-only pattern skipped them silently - Ivory Coast and Chad had briefs but
# no crawlable page at all, which is invisible unless you count pages against briefs.
$q = "(?m)^\s{2}([a-z]{2}):\s*\{\s*name:\s*(['""])(.*?)\2,\s*region:\s*(['""])(.*?)\4,\s*capital:\s*(['""])(.*?)\6"
foreach ($m in [regex]::Matches($appJs, $q)) {
  $info[$m.Groups[1].Value] = @{
    name = $m.Groups[3].Value; region = $m.Groups[5].Value; capital = $m.Groups[7].Value
  }
}
if ($info.Count -lt 55) { Write-Host "[static] only parsed $($info.Count) countries from app.js (expected 55)" -ForegroundColor Red; exit 1 }

# --- briefs -----------------------------------------------------------------
# The edition ships in two halves. These pages carry the story text, so they need both.
$edition = Import-PublishedEdition $root
if (-not $edition) { Write-Host '[static] cannot read the published edition' -ForegroundColor Red; exit 1 }
$byCountry = $edition.byCountry
$dates = $edition.dates

# The paper's headline font, in the head of every page here (24 Dec 2026: Topics, Week ahead,
# About and the rest had none, so the paper's own name changed letters between pages). Not
# the text-only edition: it promises small data. Data saver, 3G and slower never fetch it (60 to
# 90 KB on a first visit), the same rule as the app.
$headFont = @'
<script>(function(){var c=navigator.connection;if(c&&(c.saveData||/^(slow-2g|2g|3g)$/.test(String(c.effectiveType||''))))return;var h=document.head,p=document.createElement('link');p.rel='preconnect';p.href='https://fonts.gstatic.com';p.crossOrigin='';h.appendChild(p);var l=document.createElement('link');l.rel='stylesheet';l.media='print';l.onload=function(){this.media='all';this.onload=null};l.href='https://fonts.googleapis.com/css2?family=Playfair+Display:ital,wght@0,700;1,400;1,700&display=swap';h.appendChild(l);var f=document.createElement('link');f.rel='stylesheet';f.href='https://fonts.googleapis.com/css2?family=Playfair:ital,opsz,wght@0,96,700;1,96,400;1,96,700&display=swap&text=%C9%93%C9%97%C6%99%C6%B4%C6%81%C6%8A%C6%98%C6%B3%E2%82%A6%E2%82%B5%C9%9B%C9%94%C6%90%C6%86%C5%8B%C5%8A%E1%BA%B9%E1%BB%8D%E1%B9%A3%E1%BA%B8%E1%BB%8C%E1%B9%A2%C9%B2%C6%9D%C9%A3%C6%94';h.appendChild(f)})()</script>
<noscript><link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Playfair+Display:ital,wght@0,700;1,400;1,700&display=swap"><link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Playfair:ital,opsz,wght@0,96,700;1,96,400;1,96,700&amp;display=swap&amp;text=%C9%93%C9%97%C6%99%C6%B4%C6%81%C6%8A%C6%98%C6%B3%E2%82%A6%E2%82%B5%C9%9B%C9%94%C6%90%C6%86%C5%8B%C5%8A%E1%BA%B9%E1%BB%8D%E1%B9%A3%E1%BA%B8%E1%BB%8C%E1%B9%A2%C9%B2%C6%9D%C9%A3%C6%94"></noscript>
'@
$headFont = $script:FILE_AGAIN + "`n" + $headFont

function Esc($s) {
  if ($null -eq $s) { return '' }
  ([string]$s).Replace('&','&amp;').Replace('<','&lt;').Replace('>','&gt;').Replace('"','&quot;')
}

# The same two rules as app.js (shownTopic, whyRestates): "News" is the catch-all topic,
# not a section, so it is not printed; a "why" that says the headline and dek again is
# not printed either (Test-WhyRestatesDek, story-shape.ps1).
function Get-ShownTopic($Topic) {
  $t = [string]$Topic
  if ($t -and $t -ne 'News') { return $t }
  return ''
}
function Test-ShowWhy($Brief) {
  return ([bool]$Brief.why -and -not (Test-WhyRestatesDek $Brief) -and -not (Test-WhyGuesses ([string]$Brief.why)) -and -not (Test-WhyGeneric ([string]$Brief.why)))
}

function JsonEsc($s) {
  # For values going inside the JSON-LD block. '<' is escaped as \u003c so a headline
  # containing markup cannot close the script element early.
  if ($null -eq $s) { return '' }
  # Any control character (a tab, say) makes the whole block unreadable, so all become spaces.
  ([string]$s).Replace('\','\\').Replace('"','\"').Replace('<','\u003c') -replace '[\x00-\x1F]', ' '
}

$css = @'
/* steady-v1 (26 Dec 2026): the headline font arrives a moment after the words. Until then
   the phone's own serif stands in, set to Playfair's width (measured on our headlines), so a
   headline keeps its lines and nothing under it jumps. Georgia: iPhone, Mac, Windows; Noto
   Serif: Android. Nothing is downloaded. */
@font-face{font-family:'Playfair Georgia';font-weight:700;src:local('Georgia Bold'),local('Georgia-Bold');size-adjust:88.5%}
@font-face{font-family:'Playfair Georgia';font-weight:400;font-style:italic;src:local('Georgia Italic'),local('Georgia-Italic');size-adjust:94%}
@font-face{font-family:'Playfair Georgia';font-weight:700;font-style:italic;src:local('Georgia Bold Italic'),local('Georgia-BoldItalic');size-adjust:86.2%}
@font-face{font-family:'Playfair Noto';font-weight:700;src:local('Noto Serif Bold'),local('NotoSerif-Bold');size-adjust:90.7%}
@font-face{font-family:'Playfair Noto';font-weight:400;font-style:italic;src:local('Noto Serif Italic'),local('NotoSerif-Italic');size-adjust:91.8%}
@font-face{font-family:'Playfair Noto';font-weight:700;font-style:italic;src:local('Noto Serif Bold Italic'),local('NotoSerif-BoldItalic');size-adjust:89.2%}
/* Colours are variables named after their dark-theme value; the light theme, set on
   <html data-theme="light"> by the inline script in the page head, swaps them. */
:root{color-scheme:dark;--c-0c0c0c:#0c0c0c;--c-131313:#131313;--c-161616:#161616;--c-181818:#181818;--c-1d3a24:#1d3a24;--c-1f1f1f:#1f1f1f;--c-1f241f:#1f241f;--c-232323:#232323;--c-2a2a2a:#2a2a2a;--c-2c2c2c:#2c2c2c;--c-2e2e2e:#2e2e2e;--c-2f5c33:#2f5c33;--c-2f6b3b:#2f6b3b;--c-3a3733:#3a3733;--c-4caf50:#4caf50;--c-66615b:#66615b;--c-66bb6a:#66bb6a;--c-8a847b:#8a847b;--c-8f8a83:#8f8a83;--c-948e85:#948e85;--c-9a958e:#9a958e;--c-a8a39d:#a8a39d;--c-b4aea6:#b4aea6;--c-c9c5c0:#c9c5c0;--c-cfcac3:#cfcac3;--c-cfcbc6:#cfcbc6;--c-d3cfc9:#d3cfc9;--c-d6d2cc:#d6d2cc;--c-dcd8d2:#dcd8d2;--c-dff3e1:#dff3e1;--c-e2dfda:#e2dfda;--c-e8e6e3:#e8e6e3;--c-ebe8e4:#ebe8e4;--c-f2f0ed:#f2f0ed;--c-f3efe8:#f3efe8}
:root[data-theme="light"]{color-scheme:light;--c-0c0c0c:#ffffff;--c-131313:#f5f2eb;--c-161616:#fbf9f4;--c-181818:#fbf9f4;--c-1d3a24:#e2f0e3;--c-1f1f1f:#ebe6dc;--c-1f241f:#e7efe3;--c-232323:#ddd6c9;--c-2a2a2a:#d9d2c5;--c-2c2c2c:#d9d2c5;--c-2e2e2e:#d2cabc;--c-2f5c33:#9cc9a0;--c-2f6b3b:#9cc9a0;--c-3a3733:#c9c1b2;--c-4caf50:#2e7d32;--c-66615b:#736c62;--c-66bb6a:#2a7a2f;--c-8a847b:#686259;--c-8f8a83:#5f5a52;--c-948e85:#5a554e;--c-9a958e:#55514a;--c-a8a39d:#4d4943;--c-b4aea6:#47433d;--c-c9c5c0:#36332f;--c-cfcac3:#33302c;--c-cfcbc6:#33302c;--c-d3cfc9:#2e2c28;--c-d6d2cc:#2b2925;--c-dcd8d2:#2a2825;--c-dff3e1:#1b5e20;--c-e2dfda:#24221f;--c-e8e6e3:#1c1b19;--c-ebe8e4:#1f1e1b;--c-f2f0ed:#1c1b19;--c-f3efe8:#1c1b19}
*,*::before,*::after{box-sizing:border-box}
body{margin:0;background:var(--c-131313);color:var(--c-e8e6e3);font:16px/1.6 system-ui,-apple-system,'Segoe UI',sans-serif;padding:0 20px}
.wrap{max-width:760px;margin:0 auto;padding:48px 0 80px}
a{color:var(--c-66bb6a)}
.masthead{display:flex;flex-wrap:nowrap;white-space:nowrap;align-items:baseline;gap:0 8px;font:700 11px/1 ui-monospace,Consolas,monospace;letter-spacing:.24em;text-transform:uppercase;color:var(--c-8a847b);padding-bottom:28px;border-bottom:1px solid var(--c-2a2a2a)}
.masthead a{color:var(--c-8a847b);text-decoration:none}
h1{font:700 clamp(34px,7vw,56px)/1 'Playfair Display','Playfair','Playfair Georgia','Playfair Noto',Georgia,'Times New Roman',serif;margin:34px 0 10px;letter-spacing:0}
.meta{font:700 11px/1.7 ui-monospace,Consolas,monospace;letter-spacing:.14em;text-transform:uppercase;color:var(--c-8a847b);margin-bottom:8px}
.open{display:inline-block;margin:18px 0 6px;font:700 11px/1 ui-monospace,Consolas,monospace;letter-spacing:.16em;text-transform:uppercase;text-decoration:none;border-bottom:1px solid var(--c-4caf50);padding-bottom:5px}
article{padding:26px 0;border-bottom:1px solid var(--c-232323)}
h2{font:700 clamp(22px,3.2vw,28px)/1.2 'Playfair Display','Playfair','Playfair Georgia','Playfair Noto',Georgia,'Times New Roman',serif;margin:0 0 10px;color:var(--c-f2f0ed)}
h2 a{color:inherit;text-decoration:none}
h2 a:hover,h2 a:focus-visible{color:var(--c-66bb6a);outline:none}
.kicker{font:700 10px/1 ui-monospace,Consolas,monospace;letter-spacing:.14em;text-transform:uppercase;color:var(--c-66bb6a);margin-bottom:9px}
.dek{font-size:17px;line-height:1.45;color:var(--c-e8e6e3);margin-bottom:18px}
p{margin:0 0 12px;color:var(--c-c9c5c0)}
.why{color:var(--c-8a847b);font-size:14.5px}
.why b{color:var(--c-e8e6e3);font-weight:600;margin-right:8px}
.src{font:700 10px/1.9 ui-monospace,Consolas,monospace;letter-spacing:.1em;text-transform:uppercase}
.src a{margin-right:14px;text-decoration:none;border-bottom:1px solid var(--c-2f5c33)}
.read{display:inline-block;margin-top:8px;font:700 10px/1 ui-monospace,Consolas,monospace;letter-spacing:.1em;text-transform:uppercase;text-decoration:none;border-bottom:1px solid var(--c-4caf50);padding-bottom:5px}
footer{margin-top:44px;font:700 10px/1.9 ui-monospace,Consolas,monospace;letter-spacing:.12em;text-transform:uppercase;color:var(--c-66615b)}
.asj-info{position:relative;display:inline-block;font:inherit;letter-spacing:inherit;text-transform:uppercase}.asj-info>summary{list-style:none;display:inline-flex;align-items:center;gap:6px;cursor:pointer;color:var(--c-8f8a83);padding:4px 0;white-space:nowrap;-webkit-user-select:none;user-select:none}.asj-info>summary::-webkit-details-marker{display:none}.asj-info>summary::marker{content:''}.asj-info>summary::after{content:'';width:5px;height:5px;border-right:1.5px solid currentColor;border-bottom:1.5px solid currentColor;transform:translateY(-2px) rotate(45deg);transition:transform .18s}.asj-info[open]>summary::after{transform:translateY(1px) rotate(225deg)}.asj-info>summary:hover,.asj-info>summary:focus-visible,.asj-info[open]>summary{color:var(--c-66bb6a);outline:none}.asj-info>summary:focus-visible{outline:2px solid var(--c-66bb6a);outline-offset:3px}.asj-info-menu{position:absolute;top:calc(100% + 8px);left:0;z-index:2000;min-width:180px;max-width:calc(100vw - 24px);display:flex;flex-direction:column;background:var(--c-161616);border:1px solid var(--c-2c2c2c);border-radius:4px;box-shadow:0 12px 32px rgba(0,0,0,.55);padding:6px 0;text-align:left}.asj-info-menu a,.asj-info-menu a:visited{display:block;padding:10px 16px;color:var(--c-cfcbc6);text-decoration:none;border:0;font:700 11px/1.2 ui-monospace,SFMono-Regular,Consolas,monospace;letter-spacing:.14em;text-transform:uppercase;white-space:nowrap}.asj-info-menu a:hover,.asj-info-menu a:focus-visible{background:var(--c-1f241f);color:var(--c-66bb6a);outline:none}.asj-info--right{margin-left:auto;padding-left:10px}.asj-info--right .asj-info-menu{left:auto;right:0}

.masthead>a{overflow:hidden;text-overflow:ellipsis;min-width:0}.masthead>a:last-of-type{flex-shrink:1}.masthead>a:first-child{flex-shrink:2}
@media (max-width:520px){.masthead{font-size:10px;letter-spacing:.12em}}.asj-info--right .asj-info-menu{left:auto;right:0}

.page p,.page li{color:var(--c-c9c5c0);font-size:16.5px;line-height:1.65}
/* Story pages only (scoped to .story / .related / .share so country pages are unchanged). */
.skip-link{position:absolute;left:12px;top:-60px;padding:10px 14px;background:var(--c-66bb6a);color:var(--c-0c0c0c);font:700 12px/1 ui-monospace,Consolas,monospace;text-decoration:none;z-index:9}
.skip-link:focus{top:12px}
.story :focus-visible,.related :focus-visible{outline:2px solid var(--c-66bb6a);outline-offset:3px}
.story{padding:0;border-bottom:0}
.story-head{padding-bottom:22px;margin-bottom:26px;border-bottom:1px solid var(--c-232323)}
.story-head h1{font-size:clamp(32px,6vw,49px);line-height:1.08;margin:14px 0}
.story-head .dek{font-size:clamp(18px,2.4vw,21px);line-height:1.45;color:var(--c-e2dfda);margin:0 0 16px}
.byline{font:12px/1.6 ui-monospace,Consolas,monospace;letter-spacing:.06em;color:var(--c-948e85);margin:0 0 16px}
.byline a{color:var(--c-66bb6a);text-decoration:none;border-bottom:1px solid var(--c-2f5c33)}
.story p{font-size:17.5px;line-height:1.7;color:var(--c-d3cfc9);max-width:66ch}
.share{display:flex;flex-wrap:wrap;align-items:center;gap:8px}
.share a,.share button{display:inline-flex;align-items:center;min-height:40px;padding:0 14px;border:1px solid var(--c-2e2e2e);background:var(--c-181818);color:var(--c-e8e6e3);font:700 11px/1 ui-monospace,Consolas,monospace;letter-spacing:.12em;text-transform:uppercase;text-decoration:none;cursor:pointer}
.share a:hover,.share button:hover{border-color:var(--c-66bb6a)}
.share .share-wa{background:var(--c-1d3a24);border-color:var(--c-2f6b3b);color:var(--c-dff3e1)}
.share-status{font:12px ui-monospace,monospace;color:var(--c-66bb6a)}
.section-label{font:700 11px/1 ui-monospace,Consolas,monospace;letter-spacing:.16em;text-transform:uppercase;color:var(--c-948e85);margin:30px 0 12px}
.related{margin-top:22px}
.related ul{list-style:none;margin:0;padding:0}
/* Exchange rate and planting pages, under a country's name in the language editions. */
.guide-links{display:flex;flex-wrap:wrap;gap:0 24px;margin:0 0 6px;padding:0!important;list-style:none}
.guide-links li{margin:0}
.guide-links a{display:inline-flex;align-items:center;min-height:44px;font:500 16px/1.3 system-ui,-apple-system,'Segoe UI',sans-serif;text-decoration:none}
.guide-links a:hover{text-decoration:underline}
.related li a{display:block;padding:10px 0;border-bottom:1px solid var(--c-1f1f1f);color:var(--c-ebe8e4);text-decoration:none;font:700 17px/1.3 'Playfair Display','Playfair','Playfair Georgia','Playfair Noto',Georgia,serif}
.related li a:hover{color:var(--c-66bb6a)}
.rel-topic{display:block;font:700 10px/1.6 ui-monospace,Consolas,monospace;letter-spacing:.14em;text-transform:uppercase;color:var(--c-66bb6a);margin-bottom:2px}
/* Related coverage (story-threads.ps1): a dated line of the stories on one subject. */
.thread ol{list-style:none;margin:0;padding:0;border-left:2px solid var(--c-2f6b3b)}
.thread li{position:relative;display:flex;gap:12px;align-items:baseline;padding:10px 0 10px 16px;border-bottom:1px solid var(--c-1f1f1f)}
.thread li::before{content:'';position:absolute;left:-7px;top:18px;width:8px;height:8px;border-radius:50%;background:var(--c-131313);border:2px solid var(--c-66bb6a)}
.thread time{flex:none;min-width:52px;font:500 13px/1.5 system-ui,-apple-system,'Segoe UI',sans-serif;color:var(--c-948e85)}
.thread a{display:block;color:var(--c-ebe8e4);text-decoration:none;font:600 16px/1.4 system-ui,-apple-system,'Segoe UI',sans-serif}
.thread a:hover{color:var(--c-66bb6a)}
.thread-here span{font:600 15px/1.4 system-ui,-apple-system,'Segoe UI',sans-serif;color:var(--c-66bb6a)}
.thread li.thread-here::before{background:var(--c-66bb6a)}
.thread-newer{font:15px/1.5 system-ui,-apple-system,'Segoe UI',sans-serif;margin:12px 0 0;padding:10px 12px;border-left:3px solid var(--c-66bb6a);background:var(--c-181818);color:var(--c-b4aea6)}
.thread-newer a{color:var(--c-ebe8e4);font-weight:600}
.thread-newer time{margin-left:4px;color:var(--c-948e85)}
/* File photos (data/photos.json): a freely licensed picture, captioned with what it shows and the year. */
.photo{margin:20px 0 24px}
.photo img{display:block;width:100%;height:auto;aspect-ratio:16/9;object-fit:cover;background:var(--c-181818);border-radius:4px}
.photo figcaption{font:13px/1.5 system-ui,-apple-system,'Segoe UI',sans-serif;color:var(--c-948e85);margin-top:8px}
.photo figcaption a{color:inherit}
.photo-kind{font-weight:600;color:var(--c-b4aea6);margin-right:2px}
.photo--person{display:flex;align-items:flex-end;gap:14px}
.photo--person img{width:96px;height:auto;flex:0 0 96px;aspect-ratio:4/5;object-fit:cover}
.photo--person figcaption{margin-top:0}
.asj-lite .photo{display:none}
/* The morning email's sign-up page (morning-mail.ps1). */
.page .mail-say{font-size:18px;margin:0 0 16px}
.mail-form label{display:block;margin-bottom:6px;font:600 15px/1.4 system-ui,-apple-system,'Segoe UI',sans-serif}
.mail-form div{display:flex;flex-wrap:wrap;gap:8px;max-width:520px}
.mail-form input{flex:1 1 220px;min-width:0;min-height:48px;box-sizing:border-box;padding:0 14px;border:1px solid var(--c-3a3733);border-radius:10px;background:var(--c-181818);color:var(--c-e8e6e3);font:400 17px/1.2 system-ui,-apple-system,'Segoe UI',sans-serif}
.mail-form button{flex:0 0 auto;min-height:48px;padding:0 22px;border:0;border-radius:10px;background:#2e6b30;color:#fff;font:600 16px/1 system-ui,-apple-system,'Segoe UI',sans-serif;cursor:pointer}
.mail-form :is(input,button):focus-visible{outline:2px solid var(--c-66bb6a);outline-offset:2px}
.page .mail-form .meta{margin:10px 0 0;max-width:520px}
/* The email as it arrives: its own light page in either theme. */
.mail-sample{max-width:600px;padding:20px;border:1px solid var(--c-3a3733);border-radius:12px;background:#fff}
.page .mail-sample p{max-width:none}
@media (min-width:1000px){.page:has(.mail-form)>.mail-say,.page:has(.mail-form)>.mail-form{max-width:520px}}
/* Week ahead (week-ahead.ps1): dated lines from our stories, by day. */
.wa{list-style:none;margin:0;padding:0!important}
.page .wa li{padding:12px 0;border-bottom:1px solid var(--c-1f1f1f);max-width:none}
.wa-tag{display:block;font:500 13px/1.5 system-ui,-apple-system,'Segoe UI',sans-serif;color:var(--c-948e85);margin-bottom:2px}
.wa-kind{color:var(--c-66bb6a);font-weight:600;margin-left:6px}
.wa a{display:block;color:var(--c-ebe8e4);text-decoration:none;font:600 17px/1.4 system-ui,-apple-system,'Segoe UI',sans-serif}
.wa a:hover{color:var(--c-66bb6a)}
.page .wa li[hidden],.wa-day[hidden]{display:none}
.wa-bar{position:sticky;top:0;z-index:5;margin:18px -20px 0;background:var(--c-131313);border-bottom:1px solid var(--c-2a2a2a)}
.wa-days{position:relative;display:flex;gap:6px;overflow-x:auto;padding:10px 20px;scrollbar-width:none;overscroll-behavior-x:contain}
.wa-days::-webkit-scrollbar{display:none}
.wa-days a{flex:none;display:flex;flex-direction:column;align-items:center;justify-content:center;min-width:46px;min-height:52px;padding:0 6px;border:1px solid var(--c-2a2a2a);border-radius:10px;color:var(--c-cfcac3);text-decoration:none;font:500 13px/1.25 system-ui,-apple-system,'Segoe UI',sans-serif}
.wa-days a b{font-size:17px;font-weight:650;color:var(--c-f2f0ed)}
.wa-days a:hover{border-color:var(--c-66bb6a)}
.wa-days a.is-none{opacity:.45}
.wa-days a[aria-current]{background:#1f7a46;border-color:#1f7a46;color:#fff;opacity:1}
.wa-days a[aria-current] b{color:#fff}
.page .wa-where{display:flex;align-items:center;gap:12px;margin:14px 0 0;max-width:none;font-size:15px;color:var(--c-a8a39d)}
.page .wa-where[hidden]{display:none}
.wa-where select{flex:1;min-width:0;max-width:320px;min-height:44px;padding:0 10px;border:1px solid var(--c-3a3733);border-radius:8px;background:var(--c-181818);color:var(--c-e8e6e3);font:500 16px/1.2 system-ui,-apple-system,'Segoe UI',sans-serif}
.wa-where select:focus-visible{outline:2px solid var(--c-66bb6a);outline-offset:2px}
.wa-day .section-label{scroll-margin-top:84px;margin:22px 0 4px}
.wa-more{display:block;width:100%;min-height:48px;margin-top:14px;border:1px solid var(--c-3a3733);border-radius:8px;background:none;color:var(--c-66bb6a);font:600 16px/1 system-ui,-apple-system,'Segoe UI',sans-serif;cursor:pointer}
.wa-more[hidden]{display:none}
.page .wa-hol{margin:0 0 8px;max-width:none;font:400 15px/1.5 system-ui,-apple-system,'Segoe UI',sans-serif}
.wa-hol[hidden],.wa-hol a[hidden]{display:none}
.wa-hol b{margin-right:6px;font-weight:600;color:var(--c-948e85)}
.wa-hol a{color:var(--c-66bb6a);text-decoration:none}
.wa-hol a:hover{text-decoration:underline;text-underline-offset:3px}
.wa-hol a[data-cc]:not([hidden])~a[data-cc]:not([hidden])::before{content:', '}
.wa-line{display:block;font:400 15px/1.45 system-ui,-apple-system,'Segoe UI',sans-serif;color:var(--c-b4aea6);margin-top:4px}
.page .wa-note{font-size:14px;color:var(--c-948e85);margin-top:28px}

.page h2{margin-top:30px}
.page ul{padding-left:20px}
/* readability-v1: BDA style guide - sans body, no caps tracking, calm spacing */
.page p,.page li{font-family:system-ui,-apple-system,'Segoe UI',sans-serif;font-size:18px;line-height:1.6;letter-spacing:.01em;word-spacing:.06em;max-width:65ch}
.story-head h1{font-family:system-ui,-apple-system,'Segoe UI',sans-serif;font-weight:700;font-size:clamp(28px,5.4vw,42px);line-height:1.2;letter-spacing:-.005em}
.story-head .dek{font-family:system-ui,-apple-system,'Segoe UI',sans-serif;font-size:19px;line-height:1.5;color:var(--c-d6d2cc)}
.story p{font-family:system-ui,-apple-system,'Segoe UI',sans-serif;font-size:18px;line-height:1.65;color:var(--c-dcd8d2);letter-spacing:.01em;word-spacing:.06em;max-width:65ch;margin:0 0 1.1em}
.byline{font:15px/1.5 system-ui,-apple-system,'Segoe UI',sans-serif;letter-spacing:0;color:var(--c-b4aea6)}
/* Listen, Save and text size (story-kit.js, reader-tools.js) arrive after the page: their row keeps its place, so nothing below moves. */
.asj-toolrow{min-height:44px;margin:12px 0 2px}@media (scripting:none){.asj-toolrow{display:none}}
.share a,.share button{min-height:44px;font:600 15px/1 system-ui,-apple-system,'Segoe UI',sans-serif;letter-spacing:0;text-transform:none;border-radius:8px}
.section-label{font:700 15px/1.3 system-ui,-apple-system,'Segoe UI',sans-serif;letter-spacing:0;text-transform:none;color:var(--c-cfcac3)}
.related li a{font:600 17px/1.4 system-ui,-apple-system,'Segoe UI',sans-serif;padding:14px 0}
.rel-topic{font:500 13px/1.5 system-ui,-apple-system,'Segoe UI',sans-serif;letter-spacing:0;text-transform:none}
.why{font-style:normal}
/* readability-v2 */
.story-head .meta,.page>.meta,.masthead,.masthead a,.asj-info,.asj-info>summary,.asj-info-menu a,.asj-info-menu a:visited,.kicker,.story-head .kicker,.topic{text-transform:none!important;letter-spacing:0!important;font-family:system-ui,-apple-system,'Segoe UI',sans-serif!important;font-size:14px!important}
.asj-info-menu a{font-size:15px!important;font-weight:500!important}
/* readability-v3: the same type system as the app, on every generated page.
   Playfair is for a page's own title - the country name, the story headline, which is
   how the same story looks in the app's reader. Headlines in a list are sans, as on the
   app's country page and Wire. Labels, sources and links are 14px sans with no caps
   tracking; v2 reached the story pages but country pages still set them in 10-11px
   monospace capitals. */
.meta,.open,.src,.read,footer{font-family:system-ui,-apple-system,'Segoe UI',sans-serif!important;letter-spacing:0!important;text-transform:none!important}
.meta{font-size:14px!important;font-weight:400!important;color:var(--c-a8a39d)}
.meta a{color:inherit;text-decoration:none;border-bottom:1px solid var(--c-3a3733)}
.meta a:hover{color:var(--c-f3efe8);border-bottom-color:var(--c-f3efe8)}
/* "Read it in Hausa", under the opening paragraph: in the page from the start (28 Dec 2026).
   info-panel.js added it, and on a slow phone it pushed the words being read down 44px. */
.asj-lang-note{display:flex;flex-wrap:wrap;gap:14px 18px}
.asj-lang-note a{position:relative}
.asj-lang-note a::after{content:"";position:absolute;inset:-12px -6px}
.open{font-size:15px!important;font-weight:600!important;margin:18px 0 10px!important}
.src{font-size:14px!important;font-weight:500!important;line-height:1.8!important}
.read{font-size:15px!important;font-weight:600!important}
footer{font-size:13px!important;font-weight:400!important;line-height:1.8!important;color:var(--c-8a847b)}
article h2{font:650 clamp(20px,2.6vw,24px)/1.3 system-ui,-apple-system,'Segoe UI',sans-serif!important}
.story-head h1{font:700 clamp(30px,5.6vw,46px)/1.12 'Playfair Display','Playfair','Playfair Georgia','Playfair Noto',Georgia,'Times New Roman',serif!important;letter-spacing:0!important}
.related li a{font:650 17px/1.4 system-ui,-apple-system,'Segoe UI',sans-serif!important}
.hub-intro{color:var(--c-a8a39d)!important}
.country-hub{list-style:none;padding:0!important;margin:24px 0 0}
.country-hub li{display:flex;flex-direction:column;gap:4px;padding:14px 0;border-bottom:1px solid var(--c-2a2a2a);max-width:none!important}
.country-hub .hub-country{position:relative;font:600 14px/1.3 system-ui,-apple-system,'Segoe UI',sans-serif;color:var(--c-8f8a83);text-decoration:none}
.country-hub .hub-country::after{content:"";position:absolute;inset:-14px -14px -3px -4px}
.country-hub .hub-story{font:650 17px/1.4 system-ui,-apple-system,'Segoe UI',sans-serif;color:var(--c-e8e6e3);text-decoration:none}
.country-hub span.hub-story{font-weight:400;color:var(--c-8f8a83)}
.country-hub a:hover,.country-hub a:focus-visible{color:var(--c-66bb6a)}
.hub-note{margin-top:28px;color:var(--c-a8a39d)!important}
.page code{font:14px/1.4 ui-monospace,Consolas,monospace;color:var(--c-e8e6e3);word-break:break-all}
/* 12 Nov 2026: share row after the story, so the opening sentence is on a phone's first screen */
.share-after{margin:20px 0 4px;padding-top:18px;border-top:1px solid var(--c-232323)}
.story .src{display:flex;flex-wrap:wrap;gap:8px;margin:0}
.story .src a{display:inline-flex;align-items:center;min-height:44px;margin:0;padding:0 14px;border:1px solid var(--c-2e2e2e);border-radius:8px;color:var(--c-cfcac3);font:500 15px/1.2 system-ui,-apple-system,'Segoe UI',sans-serif;text-decoration:none}
.story .src a:hover{border-color:var(--c-66bb6a);color:var(--c-66bb6a)}
.story .why{margin:22px 0 4px;padding:16px 0;border-top:2px solid var(--c-66bb6a);border-bottom:1px solid var(--c-232323);max-width:none;color:var(--c-e8e6e3);font-size:17px;line-height:1.55}
.story .why b{display:block;margin:0 0 6px;color:var(--c-66bb6a);font-size:15px;font-weight:600}
@media (max-width:560px){.share{gap:8px}.share a,.share button{padding:0 12px}}
.story .share-label,.story .asj-kit-share-label{font:600 15px/1.3 system-ui,-apple-system,'Segoe UI',sans-serif;letter-spacing:0;color:var(--c-cfcac3);margin:0 0 10px}
.story-head{padding-bottom:18px;margin-bottom:22px}
/* 18 Nov 2026: the name in the masthead is set as the app sets its wordmark, and a
   country page opens with one clear button into the app and a quiet RSS link. */
.masthead>a:first-child{font:700 19px/1.15 'Playfair Display','Playfair','Playfair Georgia','Playfair Noto',Georgia,'Times New Roman',serif!important;color:var(--c-f2f0ed)!important}
/* The brand lockup, the same in the app's headers and on every generated page: Playfair,
   "The" in light italic, "Journal" in green. It always links to the front page. */
.brand-lockup em{font-style:italic;font-weight:400}
.brand-lockup b{font-weight:700;color:var(--c-4caf50)}
.masthead>a.brand-lockup:hover b,.masthead>a.brand-lockup:focus-visible b{text-decoration:underline;text-underline-offset:3px}
article .dek{margin:0 0 12px}
/* 24 Dec 2026: a country's page and the same country in the app are one design: name and
   facts, the three tabs (News here; Signals and Atlas open in the app), then rows of
   topic and source, headline, standfirst. Sizes are the app's (styles.css .cv-dot,
   .cv-brief-title); change the two together. */
/* Country pages built before 24 Dec 2026, until the desk's next run rebuilds them. */
.country-actions{display:flex;flex-wrap:wrap;align-items:center;gap:6px 20px;margin:14px 0 6px}
.country-actions .rss{font:500 15px/1.5 system-ui,-apple-system,'Segoe UI',sans-serif;color:var(--c-a8a39d)}
.morenav{margin-top:34px;padding-top:20px;border-top:1px solid var(--c-232323)}
.morenav h2{font:650 15px/1.4 system-ui,-apple-system,'Segoe UI',sans-serif;color:var(--c-cfcac3);margin:0 0 12px}
.morenav a{display:inline-block;margin:0 14px 7px 0;font:400 15px/1.6 system-ui,-apple-system,'Segoe UI',sans-serif;color:var(--c-9a958e);text-decoration:none}
.cc-head{display:flex;align-items:flex-end;justify-content:space-between;gap:16px;margin:14px 0 14px}
.cc-head h1{margin:2px 0 4px;font-size:clamp(34px,6vw,48px);line-height:1.05}
.cc-head .meta{margin:0}
.cc-head img{flex:0 0 auto;width:64px;height:auto;border-radius:3px}
.story h2.section-label{font:700 15px/1.3 system-ui,-apple-system,'Segoe UI',sans-serif!important}
.cc-tabs{display:flex;gap:28px;border-bottom:1px solid var(--c-232323)}
.cc-tabs a{display:inline-flex;align-items:center;min-height:48px;padding:0 2px;margin-bottom:-1px;border-bottom:2px solid transparent;color:var(--c-a8a39d);font:600 16px/1 system-ui,-apple-system,'Segoe UI',sans-serif;text-decoration:none}
.cc-tabs a:hover{color:var(--c-66bb6a)}
.cc-tabs a[aria-current]{color:var(--c-f2f0ed);border-bottom-color:var(--c-66bb6a)}
.cc-when{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:0 16px;min-height:44px;margin:4px 0 0;font:400 14px/1.5 system-ui,-apple-system,'Segoe UI',sans-serif;color:var(--c-a8a39d)}
.cc-when a{display:inline-flex;align-items:center;min-height:44px;color:inherit;text-decoration:underline;text-underline-offset:3px}
article.cc-row{padding:16px 0 18px;display:flow-root}
.cc-photo{display:block;float:right;width:176px;height:117px;margin:4px 0 8px 22px;overflow:hidden;border-radius:8px;background:var(--c-181818)}
.cc-photo.is-portrait{width:104px;height:130px}
.cc-photo img{display:block;width:100%;height:100%;object-fit:cover;object-position:50% 32%}
.asj-lite .cc-photo{display:none}
/* The same picture beside a headline in a list: Topics and the language editions. */
.page .related ul{padding-left:0}
.rel-more>summary{display:flex;align-items:center;justify-content:center;min-height:46px;margin-top:14px;border:1px solid var(--c-3a3733);border-radius:999px;color:var(--c-66bb6a);font:600 15px/1 system-ui,-apple-system,'Segoe UI',sans-serif;cursor:pointer;list-style:none}.rel-more>summary::-webkit-details-marker{display:none}.rel-more>summary:hover,.rel-more>summary:focus-visible{border-color:var(--c-66bb6a)}.rel-more[open]>summary{display:none}
.related li a:has(.cc-photo){display:flow-root}
.related .cc-photo{width:132px;height:88px;margin:2px 0 4px 20px}.related .cc-photo.is-portrait{width:84px;height:104px}
[dir="rtl"] .cc-photo{float:left;margin-left:0;margin-right:20px}
article.cc-row .kicker{margin:0 0 5px;font:500 14px/1.45 system-ui,-apple-system,'Segoe UI',sans-serif!important;color:var(--c-a8a39d)}
article.cc-row .kicker b{font-weight:500;color:var(--c-66bb6a)}
article.cc-row h2{margin:0;font-size:20px!important;line-height:1.35!important}
article.cc-row h2 a{display:block}
article.cc-row .dek{margin:6px 0 0;font-size:16px;line-height:1.5;color:var(--c-b4aea6)}
@media (max-width:720px){.cc-tabs{gap:0}.cc-tabs a{flex:1 1 0;justify-content:center}}
@media (max-width:720px){.cc-photo,.related .cc-photo{width:112px;height:84px;margin:3px 0 8px 14px;border-radius:10px}[dir="rtl"] .cc-photo{margin:3px 14px 8px 0}.cc-photo.is-portrait{width:84px;height:104px}.cc-photo.is-lead{float:none;width:100%;height:auto;aspect-ratio:16/9;margin:0 0 12px;border-radius:12px}}
@media (max-width:520px){article.cc-row h2{font-size:18px!important}.cc-head img{width:52px}}
/* 30 Nov 2026: smaller story headline and standfirst on phones, so a long headline leaves room for the opening sentence on the first screen. */
@media (max-width:520px){.story-head h1{font-size:26px!important;line-height:1.16!important;margin:10px 0!important}.story-head .dek{font-size:17px!important;line-height:1.45!important}.story-head .byline{font-size:15px!important;line-height:1.5!important}}
/* Dec 2026: the footer (site-foot), set as a paper sets one, and tap targets of 44px or
   more for the topic and country links that were 14-24px tall. */
footer.site-foot{margin-top:44px;padding-top:24px;border-top:2px solid var(--c-2f5c33);font:400 15px/1.5 system-ui,-apple-system,'Segoe UI',sans-serif!important;color:var(--c-a8a39d)}
.site-foot .foot-mark{display:block;font:700 clamp(23px,2.6vw,32px)/1.1 'Playfair Display','Playfair','Playfair Georgia','Playfair Noto',Georgia,'Times New Roman',serif;letter-spacing:-.01em;color:var(--c-f2f0ed);text-decoration:none}
.site-foot .foot-promise{margin:8px 0 14px;max-width:34em;font-size:16px;color:var(--c-c9c5c0)}
.site-foot h2{margin:0 0 8px;font:650 14px/1.3 system-ui,-apple-system,'Segoe UI',sans-serif;color:var(--c-8a847b)}
.site-foot .foot-follow{display:flex;flex-wrap:wrap;align-items:center;gap:2px;margin:0 0 16px}
.site-foot .foot-follow a{display:inline-flex;align-items:center;justify-content:center;min-width:44px;min-height:46px;border:1px solid transparent;border-radius:8px;color:var(--c-c9c5c0);text-decoration:none;font-weight:600}
.site-foot .foot-follow a.foot-wa{padding:0 16px;margin-inline-end:4px}
.site-foot .foot-follow svg{width:22px;height:22px;fill:currentColor}
.site-foot .foot-follow a.foot-wa{background:#1f7a46;border-color:#1f7a46;color:#fff}
/* 27 Dec 2026: the footer was taller than a phone's screen on every page. The five rows of
   regions are one row that opens all 55 countries, and the pages other than WhatsApp are
   icons beside it. It needs no script. */
.site-foot .foot-regions{padding:0 0 4px;border-top:1px solid var(--c-2a2a2a)}
.site-foot .foot-regions details{border-bottom:1px solid var(--c-2a2a2a)}
.site-foot .foot-regions details:last-child{border-bottom:0}
.site-foot .foot-regions summary{display:flex;align-items:center;gap:8px;min-height:46px;cursor:pointer;list-style:none;color:var(--c-e8e6e3);font-weight:600;font-size:16px}
.site-foot .foot-regions summary::-webkit-details-marker{display:none}
.site-foot .foot-regions h3{margin:8px 0 0;font:600 14px/1.3 system-ui,-apple-system,'Segoe UI',sans-serif;color:var(--c-8a847b)}
.site-foot .foot-regions summary::after{content:'';width:7px;height:7px;margin:0 4px 4px auto;border-right:1.5px solid currentColor;border-bottom:1.5px solid currentColor;transform:rotate(45deg)}
.site-foot .foot-regions details[open]>summary::after{transform:translateY(4px) rotate(225deg)}
.site-foot .foot-regions summary:hover{color:var(--c-66bb6a)}
.site-foot .foot-regions summary:focus-visible{outline:2px solid var(--c-66bb6a);outline-offset:2px}
.foot-list{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:0 16px;padding:0 0 10px}
.site-foot .foot-list a{display:flex;align-items:center;min-height:44px;color:var(--c-c9c5c0);text-decoration:none;font-size:15px;line-height:1.25}
.site-foot .foot-langs a{display:block;padding:5px 0;color:var(--c-c9c5c0);text-decoration:none;font-size:15px}
.site-foot .foot-langs{padding:20px 0;border-top:1px solid var(--c-2a2a2a)}
.site-foot .foot-langs a{display:inline-flex;align-items:center;min-height:44px;margin-right:18px}
.site-foot .foot-links{display:flex;flex-wrap:wrap;gap:0 18px;padding:8px 0 0;border-top:1px solid var(--c-2a2a2a)}
.site-foot .foot-links a{display:inline-flex;align-items:center;min-height:44px;color:var(--c-a8a39d);text-decoration:none;font-size:14px}
.site-foot a:hover,.site-foot a:focus-visible{color:var(--c-66bb6a)}
.site-foot .foot-follow a:hover,.site-foot .foot-follow a:focus-visible{border-color:var(--c-66bb6a)}
.story-head .meta a,.page>.meta a{display:inline-flex;align-items:center;min-height:44px}
.masthead>a:not(:first-child){display:inline-flex;align-items:center;min-height:44px}
/* 4 Dec 2026: on a phone the masthead row (name, "/ Ethiopia", About) was wider than the screen, and the name was the part cut, to "The African Street Jou...". The name never shrinks now; the crumb gives way on phones (the story end links to the country twice). */
@media (max-width:520px){.masthead>a:first-child{flex-shrink:0!important;overflow:visible!important}.masthead>span[aria-hidden],.masthead>a:not(:first-child){display:none!important}}
/* 24 Dec 2026: the top bar. Computers list the sections (Markets, Week ahead, Countries), then About; phones have one Menu button with all of them. Beside it, the one place to change language, by its own name ("English"), with no globe (scripts/lang-menu.ps1). Every item is centred on one line and 44px tall. On a phone both panels open across the page. */
.masthead{position:relative;align-items:center;gap:0 14px;padding-bottom:12px}
/* 25 Dec 2026: the bar stays at the top of the screen, steps aside while reading down and comes back on the way up (info-panel.js). */
html{scroll-padding-top:72px}
.masthead{position:sticky;top:0;z-index:60;padding-top:6px;padding-bottom:6px;background:var(--c-131313);transition:transform .26s cubic-bezier(.2,.7,.2,1)}
html.bar-away .masthead{transform:translate3d(0,-102%,0)}
.wa-bar{top:var(--bar,57px)!important;transition:top .26s cubic-bezier(.2,.7,.2,1)}
@media (prefers-reduced-motion:reduce){.masthead,.wa-bar{transition:none}}
@media print{.masthead{position:static}}
.masthead>a.brand-lockup{flex-shrink:0;overflow:visible}
.asj-bar{display:none;margin-left:auto;align-items:center;gap:0 16px}
.masthead .asj-bar a{display:inline-flex;align-items:center;min-height:44px;color:var(--c-8f8a83);font:500 14px/1 system-ui,-apple-system,'Segoe UI',sans-serif;letter-spacing:0;text-transform:none}
.masthead .asj-bar a:hover,.masthead .asj-bar a:focus-visible,.masthead .asj-bar a[aria-current]{color:var(--c-66bb6a)}
.masthead .asj-info--right{margin-left:auto;padding-left:0}
.asj-bar~.asj-lang{margin-left:0}
.asj-lang{position:relative;display:inline-block;margin-left:0}
.masthead .asj-info>summary,.masthead .asj-lang>summary{display:inline-flex;align-items:center;gap:7px;min-height:44px;margin:0;padding:0;font:500 14px/1 system-ui,-apple-system,'Segoe UI',sans-serif;letter-spacing:0;text-transform:none;color:var(--c-8f8a83);cursor:pointer;white-space:nowrap;list-style:none;-webkit-user-select:none;user-select:none}
.asj-lang>summary::-webkit-details-marker{display:none}.asj-lang>summary::marker{content:''}
.asj-lang>summary svg,.asj-lang-code{display:none}
.asj-lang>summary::after{content:'';width:5px;height:5px;border-right:1.5px solid currentColor;border-bottom:1.5px solid currentColor;transform:translateY(-2px) rotate(45deg)}
.asj-lang[open]>summary::after{transform:translateY(1px) rotate(225deg)}
.masthead .asj-lang>summary:hover,.masthead .asj-lang>summary:focus-visible,.masthead .asj-lang[open]>summary,.masthead .asj-info>summary:hover,.masthead .asj-info[open]>summary{color:var(--c-66bb6a);outline:none}
.asj-lang>summary:focus-visible{outline:2px solid var(--c-66bb6a);outline-offset:3px}
.asj-w-d{display:none}
.asj-info-menu .asj-menu-h,.asj-lang-menu .asj-lang-h{margin:0;padding:8px 16px 4px;color:var(--c-8f8a83);font:600 13px/1.3 system-ui,-apple-system,'Segoe UI',sans-serif;letter-spacing:0;text-transform:none}
.asj-lang-menu .asj-lang-h:not(:first-child){margin-top:6px;padding-top:12px;border-top:1px solid var(--c-2c2c2c)}
.masthead .asj-lang-menu{position:absolute;top:100%;right:0;z-index:2000;min-width:240px;max-width:calc(100vw - 24px);max-height:calc(100vh - 96px);overflow:auto;display:flex;flex-direction:column;background:var(--c-161616);border:1px solid var(--c-2c2c2c);border-radius:12px;box-shadow:0 12px 32px rgba(0,0,0,.3);padding:6px 0;white-space:normal;text-align:left}
.masthead .asj-lang-menu a,.masthead .asj-lang-menu a:visited{display:flex!important;flex-direction:column;align-items:flex-start;justify-content:center;min-height:44px;padding:6px 16px;color:var(--c-cfcbc6)!important;text-decoration:none;font-size:16px!important;font-weight:500!important;line-height:1.25}
.masthead .asj-lang-menu small{color:var(--c-8f8a83);font-size:13px;font-weight:400;line-height:1.3}
.masthead .asj-lang-menu a:hover,.masthead .asj-lang-menu a:focus-visible{background:var(--c-1f241f);color:var(--c-66bb6a)!important;outline:none}
.masthead .asj-lang-menu a[aria-current]{color:var(--c-66bb6a)!important;font-weight:700!important;box-shadow:inset 3px 0 0 var(--c-66bb6a)}
html[dir=rtl] .masthead .asj-info--right{margin-left:0;margin-right:auto;padding-right:0}html[dir=rtl] .masthead .asj-lang-menu{right:auto;left:0;text-align:right}html[dir=rtl] .masthead .asj-lang-menu a[aria-current]{box-shadow:inset -3px 0 0 var(--c-66bb6a)}
@media (min-width:800px){.asj-bar{display:flex}.asj-bar~.asj-info--right{margin-left:2px!important}.asj-w-m,.asj-info-menu .asj-menu-in-bar{display:none!important}.asj-w-d{display:inline}}
@media (max-width:640px){.wrap{padding-top:14px}.masthead{gap:0 12px}.masthead .asj-info,.masthead .asj-lang{position:static}.masthead .asj-info .asj-info-menu,.masthead .asj-lang-menu,html[dir=rtl] .masthead .asj-info .asj-info-menu,html[dir=rtl] .masthead .asj-lang-menu{top:calc(100% - 6px);left:0;right:0;width:auto!important;min-width:0;max-width:none}}
/* The name shrinks with the screen, so Menu and the longest language name (Portugues,
   Kiswahili) stay beside it down to 320px. */
@media (max-width:420px){.masthead{gap:0 8px}.masthead>a.brand-lockup:first-child{font-size:clamp(13px,4.05vw,17px)!important}}
@media (max-width:374px){.masthead .asj-info>summary::after,.masthead .asj-lang>summary::after{display:none}}
/* 7 Dec 2026: on a phone the masthead's crumb ("/ Gambia") is hidden, so a reader arriving from WhatsApp could not see which country a story is from. The kicker names it there: "Gambia . Politics". */
.story-head .meta .meta-cc{display:none}
@media (max-width:520px){.story-head .meta a.meta-cc{display:inline-flex}.story-head .meta span.meta-cc{display:inline;white-space:pre}}
/* What scripts add to a page has its place kept, so nothing moves while a page loads: the
   Listen, Save and text size row, and these phone sizes, which story-kit.js used to add late. */
@media (max-width:560px){.story-head h1{margin-top:8px!important}.story-head .dek{margin-bottom:10px!important}.story-head .byline{margin-bottom:0!important}body .story-head{padding-bottom:14px!important;margin-bottom:16px!important}}
@media (scripting:enabled){article.story .story-head:not(:has(.asj-toolrow))::after{content:"";display:block;height:58px}}
/* A country at a glance (25 Dec 2026, country-guides.ps1): money, cities, economy, farming, ports. */
.cc-file{margin:34px 0 0}.cc-file .section-label{margin:0 0 6px}
.cc-file dl{display:grid;grid-template-columns:1fr;gap:0 40px;margin:0}
.cc-file dl>div{display:grid;grid-template-columns:118px 1fr;gap:0 12px;padding:11px 0;border-bottom:1px solid var(--c-2a2a2a);font:400 16px/1.45 system-ui,-apple-system,'Segoe UI',sans-serif}
.cc-file dt{color:var(--c-a8a39d)}.cc-file dd{margin:0;color:var(--c-e8e6e3);font-variant-numeric:tabular-nums}
.cc-file dd a{display:inline-block;margin:-11px 0;padding:11px 0;text-decoration:none}.cc-file dd a:hover{text-decoration:underline}
.cc-file .cc-file-src{margin:8px 0 0;font:400 14px/1.5 system-ui,-apple-system,'Segoe UI',sans-serif;color:var(--c-a8a39d)}
/* laptop-v1 (25 Dec 2026, the owner's call): on a computer the name of the page is no bigger than it needs to be, so the page itself starts high in a laptop's window; lists of short lines run in two columns. */
@media (min-width:641px){
.wrap{padding-top:2px}
h1{font-size:clamp(30px,3.1vw,40px);line-height:1.08;margin:20px 0 8px}
.story-head h1{font-size:clamp(30px,2.9vw,38px)!important;margin:6px 0 10px}
.cc-head h1{font-size:clamp(32px,3vw,40px)}
}
@media (min-width:900px){
.country-hub{display:grid;grid-template-columns:1fr 1fr;column-gap:36px;align-content:start}
.wrap:has(>main>.country-hub){max-width:1120px}
}
/* laptop-v2 (27 Dec 2026): a computer's window is used to its sides. Country pages keep the
   news on the left and the country's facts beside it; topics and names run in columns. */
.hub-names{display:none}
@media (min-width:1000px){
.wrap:has(>.cc-main),.wrap:has(.tp-list),.wrap:has(>.tp-index),.wrap:has(#wa-list){max-width:1120px}
.cc-main{display:grid;grid-template-columns:minmax(0,1fr) 336px;gap:0 52px;align-items:start}
.cc-main:not(:has(>.cc-file)){grid-template-columns:1fr}
.cc-main>*{grid-column:1;min-width:0}
.cc-main>.cc-bar{grid-column:1/-1}
.cc-main>.cc-file{grid-column:2;grid-row:2/span 2;position:sticky;top:64px;margin:18px 0 0}
.cc-bar{display:flex;align-items:center;justify-content:space-between;gap:24px;border-bottom:1px solid var(--c-232323)}
.cc-bar .cc-tabs{border-bottom:0}
.cc-bar .cc-when{margin:0;gap:0 18px;flex-wrap:nowrap}
.cc-file dl>div{grid-template-columns:92px 1fr;padding:9px 0;font-size:15px}
.cc-file dd a{margin:-9px 0;padding:9px 0}
.tp-list ul{display:grid;grid-template-columns:1fr 1fr;gap:0 52px}
.tp-list ul,.tp-index ul,.tp-others ul,.hub-names ul{max-width:none!important}
.tp-list li,.tp-index li,.tp-others li{max-width:none!important}
.tp-index ul{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:0 40px}
.tp-index .cc-photo{width:104px;height:70px;margin:2px 0 2px 14px}
.tp-index .cc-photo.is-portrait{width:62px;height:78px}
.tp-others ul{display:flex;flex-wrap:wrap;gap:0 28px}
.tp-others li a{border-bottom:0!important}
.wa-day .wa{display:grid;grid-template-columns:1fr 1fr;gap:0 52px}
.page .wa-day .wa li{max-width:none}
.wa-days{flex-wrap:wrap}
.hub-names{display:block;margin:10px 0 26px}
.hub-names ul{list-style:none;margin:0;padding:0;columns:5;column-gap:28px}
.hub-names li{break-inside:avoid;max-width:none}
.hub-names a{display:block;padding:5px 0;font:600 15px/1.35 system-ui,-apple-system,'Segoe UI',sans-serif;color:var(--c-e8e6e3);text-decoration:none}
.hub-names a:hover,.hub-names a:focus-visible{color:var(--c-66bb6a)}
.hub-intro{max-width:none!important}
}
/* Week ahead: the country beside the days, so the first entries are on a low laptop window. */
@media (min-width:1180px){
.page .wa-where:not([hidden]){position:relative;z-index:6;width:fit-content;min-height:52px;margin:-63px 0 11px auto}
.wa-where select{width:220px}
}
/* laptop-v3 (27 Dec 2026): a story on a computer has its photo beside the headline and more
   stories under it, so the first screen holds the headline, the picture and the first lines.
   In the page itself the photo stays after the first paragraph, for phones. */
@media (min-width:1000px){
.wrap:has(>main>article.story){max-width:1120px}
main:has(>article.story){position:relative;display:grid;grid-template-columns:minmax(0,1fr) 432px;grid-template-rows:auto 1fr;column-gap:56px;align-items:start}
main>*{min-width:0}
main>article.story{grid-column:1;grid-row:1/span 2}
main>article.story~*{grid-column:1/-1}
main>article.story~.related{grid-column:2;grid-row:1/span 2;margin-top:20px}
main:has(>article.story>figure.photo){grid-template-rows:322px 1fr}
main:has(>article.story>figure.photo--person){grid-template-rows:140px 1fr}
main>article.story:has(>figure.photo)~.related{grid-row:2;margin-top:0}
article.story>figure.photo{position:absolute;top:20px;inset-inline-end:0;width:432px;margin:0}
article.story>figure.photo figcaption{display:-webkit-box;-webkit-box-orient:vertical;-webkit-line-clamp:3;overflow:hidden}
}
'@
# Trust-page links, appended to every generated footer.
$siteLinks = '<script src="'+$BaseUrl+'/info-panel.min.js?v=231" defer></script>'
$siteScript = $siteLinks
# The paper's social accounts (data/social-config.js): a Follow line in every footer
# once a handle is set, and sameAs on the publisher so search engines tie them to it.
$socialWhatsapp = ''; $socialTelegram = ''; $socialBluesky = ''; $socialX = ''; $socialXHandle = ''; $socialInstagram = ''; $socialYoutube = ''
$socialPath = Join-Path $root 'data\social-config.js'
if (Test-Path $socialPath) {
  $socialJs = [IO.File]::ReadAllText($socialPath)
  $mw = [regex]::Match($socialJs, "whatsapp:\s*'([A-Za-z0-9]{16,40})'")
  if ($mw.Success) { $socialWhatsapp = "https://whatsapp.com/channel/$($mw.Groups[1].Value)" }
  $mt = [regex]::Match($socialJs, "telegram:\s*'([A-Za-z0-9_]{5,32})'")
  $mb = [regex]::Match($socialJs, "bluesky:\s*'([A-Za-z0-9.-]{3,253})'")
  $mx = [regex]::Match($socialJs, "\bx:\s*'([A-Za-z0-9_]{1,15})'")
  $mi = [regex]::Match($socialJs, "instagram:\s*'([A-Za-z0-9_.]{1,30})'")
  $my = [regex]::Match($socialJs, "youtube:\s*'([A-Za-z0-9_.-]{3,30})'")
  if ($mt.Success) { $socialTelegram = "https://t.me/$($mt.Groups[1].Value)" }
  if ($mb.Success) { $socialBluesky = "https://bsky.app/profile/$($mb.Groups[1].Value)" }
  if ($mx.Success) { $socialXHandle = $mx.Groups[1].Value; $socialX = "https://x.com/$socialXHandle" }
  if ($mi.Success) { $socialInstagram = "https://www.instagram.com/$($mi.Groups[1].Value)/" }
  if ($my.Success) { $socialYoutube = "https://www.youtube.com/@$($my.Groups[1].Value)" }
}
$kitForm = Get-KitForm $root
$followParts = @()
# WhatsApp first: it is where most of the paper's readers already are.
if ($socialWhatsapp) { $followParts += "<a href=""$socialWhatsapp"" rel=""me noopener"">WhatsApp</a>" }
if ($socialTelegram) { $followParts += "<a href=""$socialTelegram"" rel=""me noopener"">Telegram</a>" }
if ($socialX) { $followParts += "<a href=""$socialX"" rel=""me noopener"">X</a>" }
if ($socialInstagram) { $followParts += "<a href=""$socialInstagram"" rel=""me noopener"">Instagram</a>" }
if ($socialYoutube) { $followParts += "<a href=""$socialYoutube"" rel=""me noopener"">YouTube</a>" }
if ($socialBluesky) { $followParts += "<a href=""$socialBluesky"" rel=""me noopener"">Bluesky</a>" }
$followHtml = $followParts -join ' &middot; '
if ($followParts.Count) { $siteLinks = "<span class=""follow""> &middot; Follow on $followHtml</span>" + $siteLinks }
$contactFollow = if ($followParts.Count) { "<h2>Follow us</h2>`r`n<p class=""contact-follow"">$followHtml</p>" } else { '' }
$sameAs = @(@($socialWhatsapp, $socialX, $socialInstagram, $socialYoutube, $socialTelegram, $socialBluesky) | Where-Object { $_ } | ForEach-Object { '"' + $_ + '"' }) -join ','
$sameAsLd = if ($sameAs) { ',"sameAs":[' + $sameAs + ']' } else { '' }
# Five entries: "Email us" repeated Contact (whose first line is the address), and RSS
# opened a raw XML file - it is explained on About and the text-only edition instead.
# The footer (Dec 2026), set the way a paper sets one: the name large, the promise, follow
# buttons a thumb can hit (48px; the old text links were 17px tall), the 55 countries by
# region and the pages about the paper. Every generated page carries the same one. The
# language editions moved out of it (7 Dec 2026): a page has one place to change language,
# the language button in its masthead (lang-menu.ps1). Since 24 Dec 2026 the countries fold
# up by region: listed open they were three quarters of a footer 1,960px tall on a phone.
# The pages other than WhatsApp are their marks, each with its name for a screen reader.
$footButtons = @()
$footIcon = { param([string]$Url, [string]$Name, [string]$Path) "<a href=""$Url"" rel=""me noopener"" aria-label=""Follow the paper on $Name"" title=""$Name""><svg viewBox=""0 0 24 24"" aria-hidden=""true""><path fill-rule=""evenodd"" d=""$Path""/></svg></a>" }
if ($socialWhatsapp) { $footButtons += "<a class=""foot-wa"" href=""$socialWhatsapp"" rel=""me noopener"">WhatsApp channel</a>" }
if ($kitForm) { $footButtons += "<a class=""foot-wa"" href=""$BaseUrl/email/"">Daily email</a>" }
if ($socialTelegram) { $footButtons += & $footIcon $socialTelegram 'Telegram' 'M21.6 3.3 2.9 10.6c-1 .4-1 1.7.1 2l4.6 1.5 1.8 5.5c.3.9 1.4 1.1 2 .4l2.6-2.7 4.6 3.4c.7.5 1.7.1 1.9-.8L23 4.6c.2-.9-.6-1.6-1.4-1.3zM9.3 13.6l8.2-6.1-6.5 7.4-.4 3z' }
if ($socialX) { $footButtons += & $footIcon $socialX 'X' 'M17.8 3h3.1l-6.8 7.7L22 21h-6.2l-4.9-6.4L5.4 21H2.3l7.2-8.3L2 3h6.4l4.4 5.8zm-1.1 16.2h1.7L7.4 4.7H5.6z' }
if ($socialInstagram) { $footButtons += & $footIcon $socialInstagram 'Instagram' 'M8 2h8a6 6 0 0 1 6 6v8a6 6 0 0 1-6 6H8a6 6 0 0 1-6-6V8a6 6 0 0 1 6-6zm0 2a4 4 0 0 0-4 4v8a4 4 0 0 0 4 4h8a4 4 0 0 0 4-4V8a4 4 0 0 0-4-4zm4 3a5 5 0 1 1 0 10 5 5 0 0 1 0-10zm0 2a3 3 0 1 0 0 6 3 3 0 0 0 0-6zm5.2-3.4a1.2 1.2 0 1 1 0 2.4 1.2 1.2 0 0 1 0-2.4z' }
if ($socialYoutube) { $footButtons += & $footIcon $socialYoutube 'YouTube' 'M5 5h14a4 4 0 0 1 4 4v6a4 4 0 0 1-4 4H5a4 4 0 0 1-4-4V9a4 4 0 0 1 4-4zm5 3.8v6.4l5.5-3.2z' }
if ($socialBluesky) { $footButtons += "<a href=""$socialBluesky"" rel=""me noopener"">Bluesky</a>" }
$footRegions = foreach ($rg in @('North Africa', 'West Africa', 'Central Africa', 'East Africa', 'Southern Africa')) {
  $rgCodes = @($info.Keys | Where-Object { $info[$_].region -eq $rg } | Sort-Object { $info[$_].name })
  if (-not $rgCodes.Count) { continue }
  "<h3>$rg</h3><div class=""foot-list"">" + (($rgCodes | ForEach-Object { "<a href=""$BaseUrl/$_/"">$(Esc $info[$_].name)</a>" }) -join '') + '</div>'
}
$footerHtml = '<footer class="site-foot">' +
  "<a class=""foot-mark brand-lockup"" href=""$BaseUrl/""><em>The</em> African Street <b>Journal</b></a>" +
  '<p class="foot-promise">News from all 55 African countries, every day. Every story names and links its sources.</p>' +
  $(if ($footButtons.Count) { '<div class="foot-follow">' + ($footButtons -join '') + '</div>' } else { '' }) +
  '<nav class="foot-regions" aria-label="Countries by region"><details><summary>All 55 countries</summary>' + ($footRegions -join '') + '</details></nav>' +
  "<nav class=""foot-links"" aria-label=""About the paper""><a href=""$BaseUrl/"">Today's edition</a><a href=""$BaseUrl/markets/"">Markets</a><a href=""$BaseUrl/week-ahead/"">Week ahead</a><a href=""$BaseUrl/listen/"">Listen to the news</a><a href=""$BaseUrl/rates/"">Exchange rates</a><a href=""$BaseUrl/farming/"">What to plant</a><a href=""$BaseUrl/holidays/"">Public holidays</a><a href=""$BaseUrl/elections/"">Elections</a><a href=""$BaseUrl/topics/"">Topics</a><a href=""$BaseUrl/guess/"">Guess the country</a><a href=""$BaseUrl/countries/"">All countries (text only)</a><a href=""$BaseUrl/about/"">About</a><a href=""$BaseUrl/contact/"">Contact</a><a href=""$BaseUrl/corrections/"">Corrections</a><a href=""$BaseUrl/privacy/"">Privacy</a><a href=""$BaseUrl/terms/"">Terms</a></nav>" +
  $siteScript + '</footer>'

# The top bar (24 Dec 2026): the sections by name on computers, one Menu button on phones
# (the CSS above picks), and About. info-panel.js gives pages built before then the same.
$infoMenu = '<nav class="asj-bar" aria-label="Sections"><a href="'+$BaseUrl+'/markets/">Markets</a><a href="'+$BaseUrl+'/week-ahead/">Week ahead</a><a href="'+$BaseUrl+'/countries/">Countries</a></nav>' +
  '<details class="asj-info asj-info--right"><summary><span class="asj-w-m">Menu</span><span class="asj-w-d">About</span></summary><div class="asj-info-menu">' +
  '<p class="asj-menu-h">Read</p><a class="asj-menu-in-bar" href="'+$BaseUrl+'/markets/">Markets</a><a class="asj-menu-in-bar" href="'+$BaseUrl+'/week-ahead/">Week ahead</a><a href="'+$BaseUrl+'/topics/">Topics</a><a href="'+$BaseUrl+'/countries/">All countries (text only)</a>' +
  '<p class="asj-menu-h">The paper</p><a href="'+$BaseUrl+'/about/">About</a><a href="'+$BaseUrl+'/contact/">Contact</a><a href="'+$BaseUrl+'/corrections/">Corrections</a><a href="'+$BaseUrl+'/privacy/">Privacy</a><a href="'+$BaseUrl+'/terms/">Terms</a></div></details>'
# The one language button, after the menu in every masthead: this page in each language
# that has it (lang-menu.ps1).
function LangMenu([string]$Path, [string]$Url) {
  return Get-LangMenu -Editions $langEditions -Current 'en' -Path $Path -SelfUrl $Url -EnglishUrl $Url -BaseUrl $BaseUrl -CountryName { param($c) if ($info[$c]) { $info[$c].name } else { $c.ToUpper() } }
}


# Same analytics loader as index.html. These pages are where search traffic lands, so
# leaving them unmeasured would report the site as quieter than it is and hide which
# countries people actually arrive for. Literal here-string: nothing in it is expanded.
# The config file loads async and the loader runs when it arrives: as a plain script in
# <head> it held the first paint of every page for one round trip (~170 ms on Nov 2026
# measurements) to fetch a few bytes that nothing on the page needs to draw.
# Since 28 Dec 2026 the loader itself lives in that file too: it was 840 bytes on each of
# 20,000 pages.
$analytics = @'
<script src="/data/analytics-config.js" async onload="window.asjAnalytics&&asjAnalytics()"></script>
'@

$built = 0
$storyPages = New-Object System.Collections.Generic.List[object]
$urls = New-Object System.Collections.Generic.List[string]
$urls.Add($BaseUrl + '/')

# Which countries will actually get a page. Needed up front so every page can link to
# every other one: without this the pages are orphaned, reachable only through
# sitemap.xml. Internal links are how a crawler understands the set is one publication
# rather than 55 unrelated documents, and these pages are the only version of the
# journal a search engine can read at all.
$pageCodes = New-Object System.Collections.Generic.List[string]
foreach ($prop in $byCountry.PSObject.Properties) {
  if (-not @($prop.Value | Where-Object { Test-StoryIsRenderable $_ }).Count) { continue }
  if (-not $info[$prop.Name]) { continue }
  $pageCodes.Add($prop.Name)
}
# --- story pages already on disk ----------------------------------------------
# A story page is kept for -StoryDays after the date the page itself carries
# (datePublished in its JSON-LD). The sweep used to go by the file's timestamp, and every
# desk run starts from a fresh checkout, so every file looked new and no page was ever
# swept - while the kept pages were orphaned: in no sitemap, linked from nowhere, and
# dropping out of Google's index. Each kept page now goes in sitemap.xml and on its
# country page's "Earlier stories" list.
$storyCutoff = (Get-Date).ToUniversalTime().AddDays(-$StoryDays)
function ConvertTo-UtcStamp([string]$Value) {
  if (-not $Value) { return $null }
  try { return [DateTimeOffset]::Parse($Value, [Globalization.CultureInfo]::InvariantCulture).UtcDateTime } catch { return $null }
}
function Read-StoryPageHead([string]$Path) {
  # The first 16 KB hold the JSON-LD (datePublished, about 4 KB in) and the <h1> (6-7 KB;
  # a long citation list pushes it further).
  # A moved page (see Write-MovedStoryPage) carries its date in a meta tag instead.
  $fs = [IO.File]::OpenRead($Path)
  try { $buf = New-Object byte[] 16384; $n = $fs.Read($buf, 0, $buf.Length) } finally { $fs.Dispose() }
  $text = [Text.Encoding]::UTF8.GetString($buf, 0, $n)
  $d = [regex]::Match($text, '"datePublished":"([^"]+)"|<meta name="asj-published" content="([^"]+)"')
  $h = [regex]::Match($text, '<h1>([^<]*)</h1>')
  $mv = [regex]::Match($text, '<meta http-equiv="refresh" content="0; url=([^"]+)"')
  $id = [regex]::Match($text, '<meta name="asj-story" content="([0-9a-f]+)"')
  # The line above the headline: the story's topic, or its country when the topic is
  # plain "News". A link to the topic page since Nov 2026.
  $k = [regex]::Match($text, '<div class="meta">(?:<a [^>]*>)?([^<]*)(?:</a>)?</div>\s*<h1>')
  # The dek and opening paragraph, for the place check (Get-StoryPlaceIssue). The opening
  # is the first plain <p> after the headline, in pages with a share bar and older ones.
  $dk = [regex]::Match($text, '<p class="dek">([^<]*)</p>')
  $op = [regex]::Match($text, '<h1>.*?</h1>.*?<p>(.*?)</p>', 'Singleline')
  $when = $null
  if ($d.Success) { $when = ConvertTo-UtcStamp ($d.Groups[1].Value + $d.Groups[2].Value) }
  return [pscustomobject]@{ When = $when; Headline = [Net.WebUtility]::HtmlDecode($h.Groups[1].Value)
                            MovedTo = $(if ($mv.Success) { $mv.Groups[1].Value } else { '' })
                            StoryId = $(if ($id.Success) { $id.Groups[1].Value } else { '' })
                            Kicker = [Net.WebUtility]::HtmlDecode($k.Groups[1].Value)
                            Dek = [Net.WebUtility]::HtmlDecode($dk.Groups[1].Value)
                            Opening = [Net.WebUtility]::HtmlDecode(([regex]::Replace($op.Groups[1].Value, '<[^>]+>', ''))) }
}
function Get-TopicSlug([string]$Topic) { return ([regex]::Replace($Topic.ToLowerInvariant(), '[^a-z0-9]+', '-')).Trim('-') }
# The topic in that line, or nothing when it names a country. Pages from September carry
# "Business &middot; 2026-09-06" and show the catch-all "News" that later pages hide.
# Names are compared without their accents: pages from October say "Sao Tome and Principe",
# which was listed as a topic with four stories (27 Dec 2026).
function Get-PlainName([string]$Name) { return [regex]::Replace($Name.Normalize([Text.NormalizationForm]::FormD), '\p{Mn}', '').Trim().ToLowerInvariant() }
$countryNames = @{}
foreach ($v in $info.Values) { $countryNames[(Get-PlainName ([string]$v.name))] = $true }
function Get-PageTopic([string]$Kicker) {
  $t = $Kicker.Split([char]0x00B7)[0].Trim()
  if (-not $t -or $countryNames.ContainsKey((Get-PlainName $t))) { return '' }
  return [string](Get-ShownTopic $t)
}
# One story, one page. The desk rewrites a headline between editions, and the address
# is made from the headline, so each rewrite used to leave another full page behind:
# 190 stories had two to six pages on 3 Nov 2026, all in the sitemap and in the
# "Earlier stories" lists ("Burundi farmers face fertilizer shortage" and "...
# shortages"). The article id identifies the story - not the publish stamp, which 14
# of those stories changed between rewrites. Pages carry it in <meta name="asj-story">;
# pages built before that carry it only in their "Read in ASJ" link, further down.
function Get-StoryIdFromPage([string]$Path) {
  $m = [regex]::Match([IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8), 'story=id%3A([0-9a-f]+)')
  if ($m.Success) { return $m.Groups[1].Value }
  return ''
}
# The page left at an old address: a redirect to the story's current page, so links
# and search results that point at it still arrive, and no second copy is indexed.
function Write-MovedStoryPage($Page, [string]$Target) {
  $stamp = $Page.when.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
  $title = if ($Page.headline) { Esc $Page.headline } else { 'Story moved' }
  $html = @"
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>$title - The African Street Journal</title>
<link rel="canonical" href="$Target">
<meta http-equiv="refresh" content="0; url=$Target">
<meta name="asj-story" content="$($Page.storyId)">
<meta name="asj-published" content="$stamp">
<meta name="viewport" content="width=device-width, initial-scale=1">
</head>
<body>
<p>This story is now at <a href="$Target">$Target</a>.</p>
</body>
</html>
"@
  Write-PageHtml (Join-Path $Page.dir 'index.html') $html
  $share = Join-Path $Page.dir 'share.jpg'
  if (Test-Path $share) { Remove-Item -LiteralPath $share -Force }
}
# Newest first, at most $Max, leaving out a story told again under a near-identical
# headline (the same event in two editions: "Taita Taveta targets US$4.3M potato
# industry growth" and "... US$4.3 million ..."). Near-identical: three in four of the
# headline's words (three letters or more) shared.
function Select-DistinctStories($Items, [int]$Max) {
  $kept = New-Object System.Collections.Generic.List[object]
  $seen = New-Object System.Collections.Generic.List[object]
  foreach ($it in ($Items | ForEach-Object { $_ })) {
    $words = @{}
    foreach ($w in [regex]::Matches(([string]$it.headline).ToLowerInvariant(), '[\p{L}]{3,}')) { $words[$w.Value] = $true }
    $dup = $false
    foreach ($s in $seen) {
      $shared = 0
      foreach ($k in $words.get_Keys()) { if ($s.ContainsKey($k)) { $shared++ } }
      $union = $words.get_Count() + $s.get_Count() - $shared
      if ($union -gt 0 -and ($shared / [double]$union) -ge 0.75) { $dup = $true; break }
    }
    if ($dup) { continue }
    $seen.Add($words)
    $kept.Add($it)
    if ($kept.Count -ge $Max) { break }
  }
  return $kept.ToArray()
}

$pagesOnDisk = New-Object System.Collections.Generic.List[object]
# A kept page whose story is about another country is taken down, by the same rule the
# desk now applies before publishing (Get-StoryPlaceIssue): before 4 Nov 2026 such
# stories stayed on their country's "Earlier stories" list for 90 days (Paris v
# Barcelona on Burundi's, a Lisbon protest on Namibia's, South Sudan on Sudan's).
$withdrawn = 0
# Stories withdrawn as below the Wall Street Journal bar (scripts/audit-wsj-archive.ps1,
# 18 Nov 2026): their pages are taken down and never built again, by story id or address.
$wsjWithdrawnIds = @{}
$wsjWithdrawnPages = @{}
$wsjWithdrawnPath = Join-Path $root 'data\wsj-withdrawn.json'
if (Test-Path $wsjWithdrawnPath) {
  $wsjDoc = [IO.File]::ReadAllText($wsjWithdrawnPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  foreach ($w in $wsjDoc.withdrawn.PSObject.Properties) {
    $wsjWithdrawnIds[[string]$w.Name] = $true
    foreach ($pg in @($w.Value.pages)) { if ($pg) { $wsjWithdrawnPages[[string]$pg] = $true } }
  }
}
$wsjWithdrawn = 0
foreach ($c in $pageCodes) {
  $cDir = Join-Path $root $c
  if (-not (Test-Path $cDir)) { continue }
  $placeDesk = $null
  foreach ($sub in Get-ChildItem -Path $cDir -Directory -ErrorAction SilentlyContinue) {
    $page = Join-Path $sub.FullName 'index.html'
    if (-not (Test-Path $page)) { continue }
    $head = Read-StoryPageHead $page
    if ($wsjWithdrawnPages.ContainsKey("$c/$($sub.Name)") -or ($head.StoryId -and $wsjWithdrawnIds.ContainsKey([string]$head.StoryId))) {
      [IO.Directory]::Delete($sub.FullName, $true)
      $wsjWithdrawn++
      continue
    }
    if ($head.Headline -and -not $head.MovedTo -and $placeRegistry.$c) {
      if (-not $placeDesk) { $placeDesk = Get-NewsDeskTerms $placeRegistry $c $root }
      $placeIssue = Get-StoryPlaceIssue ([pscustomobject]@{ headline = $head.Headline; dek = $head.Dek; paragraphs = @($head.Opening) }) $placeDesk
      if ($placeIssue -and -not $head.Opening) {
        # A long citation list can push the opening past the 16 KB the head read covers.
        $op = [regex]::Match((Read-PageHtml $page), '<h1>.*?</h1>.*?<p>(.*?)</p>', 'Singleline')
        $opening = [Net.WebUtility]::HtmlDecode([regex]::Replace($op.Groups[1].Value, '<[^>]+>', ''))
        $placeIssue = Get-StoryPlaceIssue ([pscustomobject]@{ headline = $head.Headline; dek = $head.Dek; paragraphs = @($opening) }) $placeDesk
      }
      if ($placeIssue) {
        Write-Host "[static] withdrawn $c/$($sub.Name): $placeIssue" -ForegroundColor DarkYellow
        [IO.Directory]::Delete($sub.FullName, $true)
        $withdrawn++
        continue
      }
    }
    # A page with no readable date is kept (and listed with its file date) rather than
    # swept on a guess.
    $pagesOnDisk.Add([pscustomobject]@{ code = $c; slug = $sub.Name; dir = $sub.FullName; headline = $head.Headline
                                        when = $head.When; dated = [bool]$head.When; movedTo = $head.MovedTo
                                        storyId = $head.StoryId; key = ''; home = ''; superseded = $false
                                        topic = (Get-PageTopic $head.Kicker)
                                        dek = $head.Dek })
  }
}

# Each story's page: today's edition decides for the stories in it (the address the
# payload's Share link already points at); for the rest, the one full page left, or
# the first by address while older duplicates are being folded. Ordinal, so PowerShell
# 5.1 and 7 pick the same page.
$storyHome = @{}
$homeFixed = @{}
# The address ends in the first six characters of the id, so only a page that shares
# that tail with another page or a story in today's edition can be a second copy, and
# only those few need reading in full for an id.
$tailCount = @{}
foreach ($prop in $byCountry.PSObject.Properties) {
  if (-not $pageCodes.Contains($prop.Name)) { continue }
  foreach ($b in @($prop.Value | Where-Object { Test-StoryIsRenderable $_ })) {
    $id = [string]$b.articleId
    if (-not $id) { continue }
    $k = "$($prop.Name)/$id"
    $storyHome[$k] = Get-StorySlug $b.headline $id
    $homeFixed[$k] = $true
    $t = "$($prop.Name)/" + $id.Substring(0, [Math]::Min(6, $id.Length))
    $tailCount[$t] = 1 + [int]$tailCount[$t]
  }
}
foreach ($p in $pagesOnDisk) {
  if ($p.slug -match '-([0-9a-f]{6})$') { $t = "$($p.code)/$($matches[1])"; $tailCount[$t] = 1 + [int]$tailCount[$t] }
}
foreach ($p in $pagesOnDisk) {
  if ($p.slug -notmatch '-([0-9a-f]{6})$') { continue }
  if ([int]$tailCount["$($p.code)/$($matches[1])"] -lt 2) { continue }
  if (-not $p.storyId -and -not $p.movedTo) { $p.storyId = Get-StoryIdFromPage (Join-Path $p.dir 'index.html') }
  if ($p.storyId) { $p.key = "$($p.code)/$($p.storyId)" }
}
foreach ($p in $pagesOnDisk) {
  if (-not $p.key -or $p.movedTo -or $homeFixed.ContainsKey($p.key)) { continue }
  if (-not $storyHome.ContainsKey($p.key) -or [string]::CompareOrdinal($p.slug, $storyHome[$p.key]) -lt 0) { $storyHome[$p.key] = $p.slug }
}
foreach ($p in $pagesOnDisk) {
  if ($p.key -and $storyHome.ContainsKey($p.key)) { $p.home = $storyHome[$p.key] }
  $p.superseded = [bool]($p.movedTo -or ($p.home -and $p.home -ne $p.slug))
}
# A headline corrected in data/archive after its edition. The address is made from the
# headline, so the corrected story matched no page and the wrong headline stayed up: on
# 27 Dec 2026 a DR Congo page still said "Kenya's neighbouring aid groups? No: ..." three days
# after the archive was put right. Such a story gets a page at its new address, written with
# the other kept pages below, and the old one forwards to it.
$headlineFixed = 0
$archiveNewest = @{}
$archiveCarried = @{}
foreach ($f in @(Get-ChildItem -Path (Join-Path $root 'data\archive') -Filter '*.js' -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match '^\d{4}-\d\d-\d\d\.js$' } | Sort-Object Name -Descending)) {
  foreach ($a in @(Get-ArchiveAddresses ([IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8)))) {
    $archiveCarried["$($a.code)/$($a.slug)"] = $true
    if (-not $archiveNewest.ContainsKey("$($a.code)/$($a.id)")) { $archiveNewest["$($a.code)/$($a.id)"] = $a }
  }
}
$archiveTails = @{}
foreach ($k in $archiveNewest.Keys) { $archiveTails[$k.Substring(0, 9)] = $true }
foreach ($p in $pagesOnDisk.ToArray()) {
  if ($p.superseded -or $p.slug -notmatch '-([0-9a-f]{6})$') { continue }
  if (-not $archiveTails.ContainsKey("$($p.code)/$($matches[1])") -or $archiveCarried.ContainsKey("$($p.code)/$($p.slug)")) { continue }
  if (-not $p.storyId) { $p.storyId = Get-StoryIdFromPage (Join-Path $p.dir 'index.html') }
  $key = "$($p.code)/$($p.storyId)"
  $right = $archiveNewest[$key]
  if (-not $right -or $right.slug -eq $p.slug -or $homeFixed.ContainsKey($key)) { continue }
  $p.key = $key; $p.home = $right.slug; $p.superseded = $true
  $pagesOnDisk.Add([pscustomobject]@{ code = $p.code; slug = $right.slug; dir = (Join-Path (Join-Path $root $p.code) $right.slug); headline = $right.headline
                                      when = $p.when; dated = $p.dated; movedTo = ''
                                      storyId = $p.storyId; key = $key; home = $right.slug; superseded = $false
                                      topic = $p.topic; dek = $p.dek })
  $headlineFixed++
  Write-Host "[static] $($p.code)/$($p.slug): headline corrected in the archive, moves to $($right.slug)" -ForegroundColor DarkGray
}

# Since Dec 2026 each story of the day has its own recent photo (find-story-photos.ps1),
# shown from Wikimedia's own image servers, which allow it; saving 250 a day here would
# outgrow the site in months. The album above is for a story without one.
$ownPhotos = @{}
$ownPhotoPath = Join-Path $root 'data\story-photos.json'
if (Test-Path $ownPhotoPath) {
  try {
    $ownList = [IO.File]::ReadAllText($ownPhotoPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
    foreach ($op in $ownList.PSObject.Properties) { if ([string]$op.Value.url -match '^https://(?:upload|thumb)\.wikimedia\.org/') { $ownPhotos[$op.Name] = $op.Value } }
  } catch { Write-Host "[static] data/story-photos.json unreadable: $($_.Exception.Message)" -ForegroundColor DarkYellow }
}
# A photo taken off by hand (data/story-photos-never.txt) goes from every page that has it.
$neverPhotos = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
$neverPhotoPath = Join-Path $root 'data\story-photos-never.txt'
if (Test-Path $neverPhotoPath) {
  foreach ($line in [IO.File]::ReadAllLines($neverPhotoPath, [Text.Encoding]::UTF8)) {
    $line = ($line -replace '^\s*#.*$', '').Trim() -replace ' ', '_'
    if ($line) { [void]$neverPhotos.Add($line) }
  }
}
function Test-FigureAllowed([string]$Figure) {
  foreach ($m in [regex]::Matches($Figure, 'commons\.wikimedia\.org/wiki/File:([^"]+)')) {
    if ($neverPhotos.Contains(([Uri]::UnescapeDataString([Net.WebUtility]::HtmlDecode($m.Groups[1].Value)) -replace ' ', '_'))) { return $false }
  }
  return $true
}
function Get-RowPhotoHtml($Brief, [string]$Url, [bool]$Lead) {
  $p = if ($Brief.articleId) { $ownPhotos[[string]$Brief.articleId] } else { $null }
  if (-not $p) { return '' }
  $at = { param($w) Esc ([string]$p.url -replace '/960px-', "/${w}px-") }
  $sizes = if ($Lead) { '(max-width:720px) 94vw, 176px' } else { '(max-width:720px) 112px, 176px' }
  $cls = 'cc-photo' + $(if ($p.shape -eq 'portrait') { ' is-portrait' } elseif ($Lead) { ' is-lead' })
  # The story's own page has the caption, the photographer and the licence.
  return "<a class=""$cls"" href=""$Url"" tabindex=""-1"" aria-hidden=""true""><img src=""$(& $at 330)"" srcset=""$(& $at 330) 330w, $(& $at 500) 500w, $(& $at 960) 960w"" sizes=""$sizes"" alt="""" title=""$(Esc ('Photo: ' + $p.credit))"" decoding=""async""$(if (-not $Lead) { ' loading="lazy"' }) $($script:PICTURE_AGAIN)></a>`n"
}
# The country file on each country page, and the rate and farming pages (country-guides.ps1).
# They stand on saved data files, so a fault in one leaves the news pages as they were.
$guide = $null
try {
  $guide = @{ words = (Read-GuideJson (Join-Path $root 'data/guides.json')).en; money = (Read-GuideJson (Join-Path $root 'data/currencies.json'))
              fx = (Read-GuideJson (Join-Path $root 'data/fx-history.json')); facts = (Read-GuideFacts $root); ccy = @{} }
  foreach ($gp in $guide.money.PSObject.Properties) { foreach ($gc in @($gp.Value.cc)) { $guide.ccy[[string]$gc] = $gp.Name } }
  $guide.people = Get-CountryPeople $root ((Get-Date).ToUniversalTime())
  $guide.holidays = Read-Holidays $root
  $guide.elections = Read-Elections $root
} catch { $guide = $null; Write-Host "[static] country files unreadable, left out: $($_.Exception.Message)" -ForegroundColor DarkYellow }

# On a country's pages the footer's rate, planting and holiday links go to that country's own
# page, which links to all the others. Readers of a Nigerian story want Nigeria's holidays,
# and until 28 Dec 2026 no story linked to those pages, so search engines met them last.
$countryFooters = @{}
function Get-CountryFooter([string]$Code) {
  if ($countryFooters.ContainsKey($Code)) { return $countryFooters[$Code] }
  $html = $footerHtml
  if ($guide -and $info[$Code]) {
    $place = Get-GuidePlace $info[$Code].name
    $ccy = [string]$guide.ccy[$Code]
    if ($ccy -and (Get-GuideRate $guide.fx $ccy)) {
      $html = $html.Replace("$BaseUrl/rates/"">Exchange rates<", "$BaseUrl/rates/$($ccy.ToLowerInvariant())/"">$(Esc (Format-GuideCap ([string]$guide.money.$ccy.short))) rate<")
    }
    $gf = $guide.facts[$Code]
    $says = if (@(Get-GuideCrops $gf $guide.words).Count) { 'Planting in' } elseif ($gf.food -and @($gf.food.items).Count) { 'Food prices in' } else { '' }
    if ($says) { $html = $html.Replace("$BaseUrl/farming/"">What to plant<", "$BaseUrl/farming/$Code/"">$says $(Esc $place)<") }
    if ($guide.holidays -and $guide.holidays.days[$Code]) { $html = $html.Replace("$BaseUrl/holidays/"">Public holidays<", "$BaseUrl/holidays/$Code/"">Holidays in $(Esc $place)<") }
  }
  $countryFooters[$Code] = $html
  return $html
}

foreach ($prop in $byCountry.PSObject.Properties) {
  $code = $prop.Name
  $stories = @($prop.Value | Where-Object { Test-StoryIsRenderable $_ })
  if (-not $stories.Count) { continue }
  $meta = $info[$code]
  if (-not $meta) { continue }

  $name = $meta.name
  $when = if ($dates -and $dates.PSObject.Properties[$code]) { Get-IsoDay $dates.$code } else { '' }
  $lead = ([string]$stories[0].headline)
  $desc = "$name news: $lead. Daily coverage of $name from The African Street Journal, every source named and linked."
  if ($desc.Length -gt 300) { $desc = $desc.Substring(0,297) + '...' }

  # The flag the app shows beside the name, from the same address (under 1 KB). It is
  # decoration here, so it has no alt text and takes itself away if it cannot load.
  $srcCount = @($stories | ForEach-Object { $_.sources } | Where-Object { $_ -and $_.url -and $_.url -match '^https?://' } | ForEach-Object { ([string]$_.name).Trim().ToLowerInvariant() } | Where-Object { $_ } | Select-Object -Unique).Count
  $flagHtml = "<img src=""https://flagcdn.com/w160/$code.png"" alt="""" width=""64"" height=""43"" decoding=""async"" onerror=""this.remove()"">"
  $whenShown = $when
  $wd = [datetime]::MinValue
  if ([datetime]::TryParseExact($when, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$wd)) { $whenShown = $wd.ToString('d MMM', [Globalization.CultureInfo]::InvariantCulture) }
  # On a short day the page gives the date and leaves out the count, as app.js does (v218).
  $whenLine = "Updated $whenShown"
  if ($stories.Count -ge 3 -or -not $whenShown) {
    $storyWord = 'stories'; if ($stories.Count -eq 1) { $storyWord = 'story' }
    $srcWord = 'sources'; if ($srcCount -eq 1) { $srcWord = 'source' }
    $whenLine = "$($stories.Count) $storyWord"
    if ($srcCount) { $whenLine += " from $srcCount $srcWord" }
    if ($whenShown) { $whenLine += " &middot; updated $whenShown" }
  }

  $body = New-Object System.Text.StringBuilder
  $storyIndex = 0
  foreach ($b in $stories) {
    $storyKey = if ($b.articleId) { 'id:' + [string]$b.articleId } else { "slot:$code`:$storyIndex" }
    # A page of its own, so a shared story shows its own headline. Every story link on
    # the site used to be /?story=<id>, which serves the app shell: one title, one
    # description, one image, for 235 stories a day.
    $storySlug = Get-StorySlug $b.headline $b.articleId
    $storyUrl = "$BaseUrl/$code/$storySlug/"
    [void]$storyPages.Add([pscustomobject]@{ code = $code; slug = $storySlug; brief = $b; when = $when; country = $name; key = $storyKey })
    # A row as the app's News tab draws one (24 Dec 2026): topic and every source by name,
    # headline, standfirst. Why it matters and the source links are on the story's page.
    $srcNames = @($b.sources | Where-Object { $_ -and $_.url -and $_.url -match '^https?://' -and $_.name } | ForEach-Object { [string]$_.name } | Select-Object -Unique)
    $topicHtml = Esc (Get-ShownTopic $b.topic)
    if ($topicHtml) { $topicHtml = "<b>$topicHtml</b>" }
    [void]$body.Append("<article class=""cc-row"">`n")
    [void]$body.Append((Get-RowPhotoHtml $b $storyUrl ($storyIndex -eq 0)))
    [void]$body.Append("<div class=""kicker"">$((@($topicHtml, (Esc ($srcNames -join ', '))) | Where-Object { $_ }) -join ' &middot; ')</div>`n")
    [void]$body.Append("<h2><a href=""$storyUrl"">$(Esc $b.headline)</a></h2>`n")
    if ($b.dek) { [void]$body.Append("<p class=""dek"">$(Esc $b.dek)</p>`n") }
    elseif ($b.paragraphs) { [void]$body.Append("<p class=""dek"">$(Esc (@($b.paragraphs)[0]))</p>`n") }
    [void]$body.Append("</article>`n")
    $storyIndex++
  }

  $canonical = "$BaseUrl/$code/"
  # "kenya news today" is what readers type (25 Dec 2026; it was "news and country file").
  # Google shows roughly 60 characters of a title, so the longest names drop "today" and
  # the masthead - the part that builds recognition in a results page - still shows.
  $titleText = if ($name.Length -gt 22) { "$name news | The African Street Journal" }
               else { "$name news today | The African Street Journal" }
  $glanceHtml = ''
  if ($guide -and $guide.facts[$code]) {
    $gf = $guide.facts[$code]; $gCcy = [string]$guide.ccy[$code]
    try {
      $gRate = if ($gCcy) { Get-GuideRate $guide.fx $gCcy } else { $null }
      $gFarm = [bool](@(Get-GuideCrops $gf $guide.words).Count -or ($gf.food -and @($gf.food.items).Count))
      $gNext = if ($guide.holidays -and $guide.holidays.days[$code]) { Get-NextHoliday $guide.holidays.days[$code] ((Get-Date).ToUniversalTime().Date) } else { $null }
      $gOff = if ($gNext) { "<a href=""$BaseUrl/holidays/$code/"">$(Esc "$($gNext.name), $(Format-HolidayDates $gNext.from $gNext.to $guide.words)")</a>" } else { '' }
      $gVote = if ($guide.elections) { Get-NextVote $code $guide.elections ((Get-Date).ToUniversalTime().Date) } else { $null }
      $gPoll = if ($gVote) { "<a href=""$BaseUrl/elections/"">$(Esc "$(Format-HolidayDates $gVote.day $gVote.day $guide.words) $($gVote.day.Year), $(Get-ElectionWord $gVote.what $guide.elections)")</a>" } else { '' }
      $glanceHtml = Get-CountryGlance $code $gf $gRate $(if ($gCcy) { $guide.money.$gCcy } else { $null }) $gCcy $gFarm $guide.people[$code] $guide.words $gOff $gPoll
    } catch { Write-Host "[static] $code`: country file left out: $($_.Exception.Message)" -ForegroundColor DarkYellow }
  }

  # Structured data describes the country edition and links each original ASJ article.
  $ld = New-Object System.Text.StringBuilder
  [void]$ld.Append('{"@context":"https://schema.org","@type":"CollectionPage",')
  [void]$ld.Append("""name"":""$(JsonEsc ("$name news today"))"",")
  [void]$ld.Append("""url"":""$canonical"",")
  [void]$ld.Append("""description"":""$(JsonEsc $desc)"",")
  if ($when) { [void]$ld.Append("""dateModified"":""$when"",") }
  [void]$ld.Append("""about"":{""@type"":""Country"",""name"":""$(JsonEsc $name)""},")
  [void]$ld.Append('"isPartOf":{"@type":"Periodical","name":"The African Street Journal","url":"' + $BaseUrl + '/"},')
  [void]$ld.Append('"mainEntity":{"@type":"ItemList","itemListElement":[')
  $li = 0
  foreach ($b in $stories) {
    if ($li -gt 0) { [void]$ld.Append(',') }
    $storyKey = if ($b.articleId) { 'id:' + [string]$b.articleId } else { "slot:$code`:$li" }
    $storyUrl = "$BaseUrl/$code/$(Get-StorySlug $b.headline $b.articleId)/"
    $li++
    [void]$ld.Append("{""@type"":""ListItem"",""position"":$li,""name"":""$(JsonEsc $b.headline)"",""url"":""$storyUrl""}")
  }
  [void]$ld.Append(']}}')

  # The country's earlier story pages still within -StoryDays, newest first: a link to
  # each so neither a reader nor a crawler has to know its address.
  $currentSlugs = @{}
  foreach ($b in $stories) { $currentSlugs[(Get-StorySlug $b.headline $b.articleId)] = $true }
  $earlierPages = @(Select-DistinctStories @($pagesOnDisk | Where-Object { $_.code -eq $code -and $_.headline -and -not $_.superseded -and -not $currentSlugs.ContainsKey($_.slug) -and (-not $_.dated -or $_.when -ge $storyCutoff) } |
    Sort-Object -Property @{ Expression = { if ($_.when) { $_.when } else { [datetime]::MinValue } }; Descending = $true }) 20)
  $earlierHtml = ''
  if ($earlierPages.Count) {
    # A day is said once, above its first story. The first six stand open; the rest are one
    # tap away (twenty were two and a half screens of a phone, 27 Dec 2026).
    $said = ''
    $items = @($earlierPages | ForEach-Object {
      $day = if ($_.when) { $_.when.ToString('d MMM yyyy', [Globalization.CultureInfo]::InvariantCulture) } else { '' }
      $new = $day -and $day -ne $said; $said = $day
      "<li><a href=""$BaseUrl/$code/$($_.slug)/"">$(if ($new) { '<span class="rel-topic">' + $day + '</span>' })$(Esc $_.headline)</a></li>"
    })
    $open = if ($items.Count -gt 8) { 6 } else { $items.Count }
    $rest = if ($items.Count -gt $open) { "<details class=""rel-more""><summary>Show $($items.Count - $open) more</summary><ul>$($items[$open..($items.Count - 1)] -join '')</ul></details>" } else { '' }
    $earlierHtml = "<nav class=""related"" aria-label=""Earlier stories""><h2 class=""section-label"">Earlier stories</h2><ul>$($items[0..($open - 1)] -join '')</ul>$rest</nav>"
  }

  $html = @"
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="max-image-preview:large">
<title>$(Esc $titleText)</title>
<meta name="description" content="$(Esc $desc)">
<link rel="canonical" href="$canonical">
<link rel="alternate" hreflang="en" href="$canonical">
$(Get-LangAlternates $canonical)
<link rel="alternate" hreflang="x-default" href="$canonical">
<link rel="alternate" type="application/rss+xml" title="$(Esc $name) - The African Street Journal" href="$BaseUrl/$code/feed.xml">
<link rel="alternate" type="application/rss+xml" title="The African Street Journal" href="$BaseUrl/feed.xml">
<meta name="theme-color" content="#131313">
<script>(function(){var t;try{t=localStorage.getItem('asj:theme')}catch(e){}if(t!=='light'&&t!=='dark')t='light';document.documentElement.setAttribute('data-theme',t);var m=document.querySelector('meta[name="theme-color"]');if(m&&t==='light')m.setAttribute('content','#f5f2eb')})()</script>
$analytics
$headFont
<meta property="og:site_name" content="The African Street Journal">
<meta property="og:title" content="$(Esc $name) news today">
<meta property="og:description" content="$(Esc $desc)">
<meta property="og:type" content="website">
<meta property="og:url" content="$canonical">
<meta property="og:image" content="$(if(Test-Path (Join-Path $root "og/$code.jpg")){"$BaseUrl/og/$code.jpg"}else{"$BaseUrl/og-image.png"})">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:image" content="$(if(Test-Path (Join-Path $root "og/$code.jpg")){"$BaseUrl/og/$code.jpg"}else{"$BaseUrl/og-image.png"})">
<script type="application/ld+json">$($ld.ToString())</script>
<script type="application/ld+json">{"@context":"https://schema.org","@type":"BreadcrumbList","itemListElement":[{"@type":"ListItem","position":1,"name":"The African Street Journal","item":"$BaseUrl/"},{"@type":"ListItem","position":2,"name":"$(JsonEsc $name)","item":"$canonical"}]}</script>
<link rel="stylesheet" href="$BaseUrl/static-pages.css?v=231">
<link rel="icon" href="$BaseUrl/favicon.ico" sizes="32x32"><link rel="icon" href="$BaseUrl/icon.svg" type="image/svg+xml"><link rel="apple-touch-icon" href="$BaseUrl/apple-touch-icon.png">
</head>
<body>
<div class="wrap">
<div class="masthead"><a class="brand-lockup" href="$BaseUrl/"><em>The</em> African Street <b>Journal</b></a>$infoMenu$(LangMenu $code $canonical)</div>
<header class="cc-head"><div><h1>$(Esc $name)</h1>
<div class="meta">$(Esc $meta.region)$(if($meta.capital){" &middot; Capital $(Esc $meta.capital)"})</div></div>$flagHtml</header>
<main id="main" class="cc-main">
<div class="cc-bar">
<nav class="cc-tabs" aria-label="$(Esc $name) sections"><a href="$canonical" aria-current="page">News</a><a href="$BaseUrl/#/$code/signals">Signals</a><a href="$BaseUrl/#/$code/atlas">Atlas</a></nav>
<p class="cc-when"><span>$whenLine</span><a href="$BaseUrl/$code/feed.xml" title="Add this address to a news reader app such as Feedly">RSS</a></p>
</div>
<div class="cc-news">
$($body.ToString())</div>
$glanceHtml
$earlierHtml
</main>
$(Get-CountryFooter $code)
</div>
</body>
</html>
"@

  $dir = Join-Path $root $code
  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir | Out-Null }
  Write-PageHtml (Join-Path $dir 'index.html') $html
  $urls.Add($canonical)
  $built++
}

# --- a page per story -------------------------------------------------------
# Every story link on the site used to point at /?story=<id>, which serves the app
# shell. That is one title, one description and one image for 235 stories a day: a
# story shared to a chat app showed the masthead and the generic blurb rather than its
# own headline, and a search engine saw one URL where there were 235 pieces.
#
# Retention is deliberate. A page per story per day kept forever is roughly 86,000
# files a year in a git repository, which is not a thing a static host should carry.
# Pages older than -StoryDays are swept, and 404.html turns an expired story URL into
# its country page rather than a dead end.
# --- kept pages, rebuilt from the archive ------------------------------------
# Only the stories in today's edition used to be written. A page kept for the rest of
# its 90 days was frozen as it was built, so a fix to the template or the story never
# reached it: on 10 Nov 2026 1,320 of 3,746 kept pages still said "Open the full desk",
# four still had the model's lower-case headline ("fire kills six in malabo family")
# that Repair-StoryCase had since fixed in the state, and 13 linked to stories whose
# pages had been withdrawn or moved. Each kept page is now rebuilt from the newest
# archived edition (data/archive/<day>.js) that carries its story under the same address.
# Its related lists name stories from that same edition whose pages still exist, not
# today's, so a page reads the same from one run to the next and is only written when it
# changes. A page whose story is in no archive file (before 21 Oct 2026) is left alone.
$archivePages = New-Object System.Collections.Generic.List[object]
$archiveWanted = @{}
$liveKeys = @{}
$todayKeys = @{}
foreach ($sp in $storyPages) { $liveKeys["$($sp.code)/$($sp.slug)"] = $true; $todayKeys["$($sp.code)/$($sp.slug)"] = $true }
foreach ($p in $pagesOnDisk) {
  if ($p.superseded -or -not $p.headline) { continue }
  if ($StoryDays -gt 0 -and $p.dated -and $p.when -lt $storyCutoff) { continue }
  $ak = "$($p.code)/$($p.slug)"
  $liveKeys[$ak] = $true
  if (-not $todayKeys.ContainsKey($ak)) { $archiveWanted[$ak] = $p }
}
$archiveDir = Join-Path $root 'data\archive'
$archiveFiles = @(Get-ChildItem -Path $archiveDir -Filter '*.js' -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -match '^\d{4}-\d\d-\d\d\.js$' } | Sort-Object Name -Descending)
foreach ($f in $archiveFiles) {
  if (-not $archiveWanted.get_Count()) { break }
  $raw = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8)
  $m = [regex]::Match($raw, 'byCountry:\s*(\{[\s\S]*?\}),\s*markets:')
  if (-not $m.Success) { continue }
  try { $dayEdition = $m.Groups[1].Value | ConvertFrom-Json } catch { Write-Host "[static] cannot read $($f.Name): $($_.Exception.Message)" -ForegroundColor DarkYellow; continue }
  # The edition's day, newest first: the last edition that carried a story is the one its
  # page was last written from, so the page keeps the date it showed then.
  $fileDay = $f.BaseName
  # Every story of the day that still has a page: the pool the related lists draw on.
  $dayStories = New-Object System.Collections.Generic.List[object]
  foreach ($prop in $dayEdition.PSObject.Properties) {
    if (-not $info[$prop.Name]) { continue }
    foreach ($ab in @($prop.Value)) {
      if (-not (Test-StoryIsRenderable $ab) -or -not $ab.articleId) { continue }
      $slug = Get-StorySlug ([string]$ab.headline) ([string]$ab.articleId)
      $dayStories.Add([pscustomobject]@{ code = $prop.Name; slug = $slug; brief = $ab; country = $info[$prop.Name].name
                                         live = $liveKeys.ContainsKey("$($prop.Name)/$slug") })
    }
  }
  $dayLeads = @($dayStories | Where-Object { $_.live } | Group-Object code | ForEach-Object { $_.Group[0] } |
    Sort-Object { [string](Get-IsoInstant $_.brief.published) } -Descending)
  foreach ($ds in $dayStories) {
    $ak = "$($ds.code)/$($ds.slug)"
    if (-not $archiveWanted.ContainsKey($ak)) { continue }
    $p = $archiveWanted[$ak]
    $archiveWanted.Remove($ak)
    [void](Repair-StoryCase $ds.brief '' $root)
    if ($p.headline -cne [string]$ds.brief.headline) { $p.headline = [string]$ds.brief.headline }
    $archivePages.Add([pscustomobject]@{ code = $ds.code; slug = $ds.slug; brief = $ds.brief; when = $fileDay; country = $ds.country
                                         key = 'id:' + [string]$ds.brief.articleId; archived = $true
                                         more = @($dayStories | Where-Object { $_.live -and $_.code -eq $ds.code -and $_.slug -ne $ds.slug } | Select-Object -First 4)
                                         latest = @($dayLeads | Where-Object { $_.code -ne $ds.code } | Select-Object -First 4) })
  }
}
$archiveRebuilt = 0
# A kept page no archived edition carries (built before 21 Oct 2026, when archiving
# began, or from an edition replaced later the same day) cannot be rebuilt, so it is
# patched in place: the old "Read in the ASJ desk" link takes today's wording, and a
# related link to a page that has gone is dropped. Each such page goes when it is swept.
$archivePatched = 0
foreach ($p in @($archiveWanted.Values)) {
  $pageFile = Join-Path $p.dir 'index.html'
  if (-not (Test-Path $pageFile)) { continue }
  $html = (Read-PageHtml $pageFile)
  $patched = $html.Replace('>Read in the ASJ desk &rarr;<', '>Open today''s edition &rarr;<')
  $patched = [regex]::Replace($patched, '<li><a href="https?://[^/"]+/([a-z]{2})/([^/"]+)/">(?:(?!</li>).)*</li>', {
    param($lm)
    if ($liveKeys.ContainsKey($lm.Groups[1].Value + '/' + $lm.Groups[2].Value)) { return $lm.Value }
    return ''
  })
  if ($patched -cne $html) {
    Write-PageHtml $pageFile $patched
    $archivePatched++
  }
}

$storyKept = @{}
$storyBuilt = 0
# Lead story of each country, newest first, for the "Latest across Africa" rail.
$leadPages = @($storyPages | Group-Object code | ForEach-Object { $_.Group[0] } | Sort-Object { [string](Get-IsoInstant $_.brief.published) } -Descending)
# Each country's lead story gets a share image of its own (share-image.ps1), drawn once
# and kept with the page. Only the leads: they are what the desk posts and what readers
# share, and at ~40 KB an image for all ~230 stories an edition would add 3 GB a year to
# the repository. The rest keep the country's card.
$leadKeys = @{}
foreach ($lp in $leadPages) { $leadKeys["$($lp.code)/$($lp.slug)"] = $true }
$diskHeadline = @{}
foreach ($p in $pagesOnDisk) { $diskHeadline["$($p.code)/$($p.slug)"] = $p.headline }
$shareDrawn = 0

# Topics with a page of their own (/topics/<topic>/, built after the trust pages):
# any with three or more stories between today's edition and the kept pages. A story's
# topic line links there.
$topicSeen = @{}
foreach ($sp in $storyPages) { $t = Get-ShownTopic $sp.brief.topic; if ($t) { $topicSeen["$(Get-TopicSlug $t)|$($sp.code)/$($sp.slug)"] = $t } }
foreach ($p in $pagesOnDisk) { if ($p.topic -and -not $p.superseded -and (-not $p.dated -or $p.when -ge $storyCutoff)) { $topicSeen["$(Get-TopicSlug $p.topic)|$($p.code)/$($p.slug)"] = $p.topic } }
$topicCount = @{}
$topicName = @{}
foreach ($k in $topicSeen.Keys) { $ts = $k.Split('|')[0]; $topicCount[$ts] = 1 + [int]$topicCount[$ts]; if (-not $topicName.ContainsKey($ts)) { $topicName[$ts] = $topicSeen[$k] } }
$topicPages = @{}
foreach ($ts in $topicCount.Keys) { if ($ts -and $topicCount[$ts] -ge 3) { $topicPages[$ts] = $topicName[$ts] } }
$feedItems = New-Object System.Collections.Generic.List[object]
# One list, built by hand: @($list) + @($list) throws "Argument types do not match" here.
$pagesToWrite = New-Object System.Collections.Generic.List[object]
foreach ($x in $storyPages) { $pagesToWrite.Add($x) }
foreach ($x in $archivePages) { $pagesToWrite.Add($x) }

# Related coverage (scripts/story-threads.ps1): every live story, today's and kept, indexed
# by country, so a page can list the stories on its subject before and after it.
$threadRecs = New-Object System.Collections.Generic.List[object]
$threadSeen = @{}
foreach ($x in $pagesToWrite) {
  $tk = "$($x.code)/$($x.slug)"
  if ($threadSeen.ContainsKey($tk)) { continue }
  $threadSeen[$tk] = $true
  $tday = Get-IsoDay (Get-IsoInstant $x.brief.published)
  if (-not $tday) { $tday = Get-IsoDay $x.when }
  $threadRecs.Add([pscustomobject]@{ key = $tk; code = $x.code; slug = $x.slug; headline = [string]$x.brief.headline; dek = [string]$x.brief.dek; day = [string]$tday })
}
foreach ($p in $pagesOnDisk) {
  $tk = "$($p.code)/$($p.slug)"
  if ($p.superseded -or -not $p.headline -or $threadSeen.ContainsKey($tk) -or -not $liveKeys.ContainsKey($tk)) { continue }
  $threadSeen[$tk] = $true
  $threadRecs.Add([pscustomobject]@{ key = $tk; code = $p.code; slug = $p.slug; headline = [string]$p.headline; dek = [string]$p.dek; day = [string](Get-IsoDay $p.when) })
}
$threadWords = @{}
foreach ($c in $info.Keys) { $threadWords[$c] = @([string]$info[$c].name) }
$threadIndex = New-StoryThreadIndex $threadRecs $threadWords

# File photos (Dec 2026): a freely licensed picture of what a story is about, from Wikimedia
# Commons. data/photos.json holds each country's central bank, parliament and capital;
# data/photos-more.json adds portraits of named public figures (presidents, opposition
# leaders, ministers), other cities, and the main airports, ports, stock exchanges, dams,
# mines, universities and hospitals, plus a farm and a fuel station for each country
# (tools/photos/fetch-photos.ps1 makes the files). Never the outlets' own photos, which are
# theirs, and never a picture claiming to show the event: the caption gives the year,
# gives a portrait's year and names the author, the licence and the source. A story about
# deaths, attacks, floods or disease gets none, so a sunny skyline never sits beside a
# tragedy.
$storyPhotos = @{}
$photoListPath = Join-Path $root 'data\photos.json'
if (Test-Path $photoListPath) {
  try {
    $photoList = [IO.File]::ReadAllText($photoListPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
    foreach ($pc in $photoList.PSObject.Properties) { $storyPhotos[$pc.Name] = $pc.Value }
  } catch { Write-Host "[static] data/photos.json unreadable: $($_.Exception.Message)" -ForegroundColor DarkYellow }
}
# "body" and "bodies" count only in the sense of the dead: "examinations bodies", "regional
# body" and "world body" cost 79 stories their photo (9 Dec 2026).
$photoHarm = '(?i)\b(kill\w*|dead|death\w*|dies|died|attack\w*|bomb\w*|flood\w*|fire|fires|blaze|burn\w*|crash\w*|collaps\w*|shot|shoot\w*|gunm[ae]n|murder\w*|massacre\w*|kidnap\w*|abduct\w*|rape\w*|war|clash\w*|injur\w*|wound\w*|outbreak|ebola|cholera|mpox|famine|drown\w*|militant\w*|jihadist\w*|insurgen\w*|terror\w*|explos\w*|stampede\w*|victims?|(dead|lifeless|charred|burnt|burned|decomposed|decomposing|decapitated|mutilated|unidentified|unclaimed|headless) bod(y|ies)|bod(y|ies) (of|was|were|has been|have been|found|recovered|retrieved|exhumed|washed|dumped|discovered|showed|bore|lay|lying)|(recover\w*|retriev\w*|exhum\w*|found|discover\w*|identif\w*|dump\w*) (the |a |an |two |three |four |five |six |\d+ |several |more |their |his |her )?(unclaimed |dead )?bod(y|ies)|\w+[\x27\u2019]s body|hanged|tortur\w*|die|airstrikes?|drone strikes?|shelling|ambush\w*|siege|funerals?|burial|buried|eulogy|half-mast|mourn\w*|condolences?|violen\w*|armed (men|man|gangs?|groups?|bandits?|robbers?)|gunpoint|bandits?|robber(y|ies|s)?|robbed|sinks|sank|sinking|capsiz\w*|shipwreck\w*|displace\w*|assault\w*|missing (child|children|girls?|boys?|persons?|people|men|man|woman|women|students?)|recovery (search|operation)s?)\b'
$photoBank = '(?i)\b(central bank|reserve bank|monetary policy|policy rate|key rate|benchmark rate|repo rate|lending rate|interest rates?|BCEAO|BEAC)\b'
$photoHouse = '(?i)\b(parliament\w*|national assembly|lawmakers?|legislat\w*|senate|senators?|(?-i:MPs?|Speaker))\b'
$photoShown = 0
function Get-FoldedText([string]$s) {
  $d = $s.Normalize([Text.NormalizationForm]::FormD)
  return ([regex]::Replace($d, '\p{Mn}', '')).Normalize([Text.NormalizationForm]::FormC)
}
# Each entry of photos-more.json names its subject ("match", a regex run on the headline
# with accents folded), may name what rules it out ("not"), and, for things, the generic
# words that let it stand for its topic ("keywords": a farm for a farming story).
$photoMore = @{}
$photoMorePath = Join-Path $root 'data\photos-more.json'
if (Test-Path $photoMorePath) {
  try {
    $photoMoreList = [IO.File]::ReadAllText($photoMorePath, [Text.Encoding]::UTF8) | ConvertFrom-Json
    foreach ($pe in $photoMoreList) {
      if (-not $pe.code -or -not $pe.file) { continue }
      $pm = [pscustomobject]@{
        e = $pe
        rx = $(if ($pe.match) { [regex]::new("(?<![\w-])(?:$($pe.match))(?!\w)") } else { $null })
        kw = $(if ($pe.keywords) { [regex]::new([string]$pe.keywords) } else { $null })
        not = $(if ($pe.not) { [regex]::new([string]$pe.not) } else { $null })
        words = [System.Collections.Generic.HashSet[string]]::new([string[]]@((Get-FoldedText ([string]$pe.subject)) -split '[\s-]+'))
      }
      if (-not $photoMore.ContainsKey([string]$pe.code)) { $photoMore[[string]$pe.code] = [System.Collections.Generic.List[object]]::new() }
      $photoMore[[string]$pe.code].Add($pm)
    }
  } catch { Write-Host "[static] data/photos-more.json unreadable: $($_.Exception.Message)" -ForegroundColor DarkYellow }
}
# A surname stands for the person only when the word before it is a title, a possessive,
# part of their own name or an ordinary headline word: "Ibrahim Mahama" is not John
# Mahama, "Idriss Deby" is not Mahamat Deby, "Janet Museveni" is not her husband. The same
# holds for a named place of business: "Lusophone University of Cape Verde" is another one.
$photoPrevWord = [regex]::new("([A-Z][\w'\u2019.-]*)\s+$")
$photoTitle = [regex]::new("^(?:(?:Ex|ex|Former|former)-)?(?:President|Vice|Prime|Premier|Minister|King|Queen|Prince|Speaker|Chief|General|Gen|Lt|Lieutenant|Captain|Capt|Colonel|Col|Major|Marshal|Field|Mr|Mrs|Ms|Dr|Prof|Former|Ex|Senator|Governor|Leader|Opposition|Junta|Sheikh|Emir|Mayor|MP|Hon|Deputy|Interim|Transitional|Incumbent|Pastor|Bishop|Imam|President-elect|PM|VP|CS|Maj|Brig|Lt-Gen)\.?$|['\u2019]s$|^(?:A|An|The|Why|How|What|When|Where|Who|After|As|Before|Inside|With|Without|Under|Over|Did|Does|Do|Can|Could|Will|Would|Should|Is|Are|Was|Were|In|On|At|For|From|To|By|If|Despite|Amid|Ahead|Behind|Against|While|Once|Since|Until|Now|And|But|Or|Not|No|Exclusive|Analysis|Explainer|Opinion)$")
# A generic story word does not bring a named airport, university or mine when the headline
# names a different one ("Wilson Airport", "Moi University", "Kibali gold mine").
$photoNamed = @{
  airport = [regex]::new("\b[A-Z][\w'\u2019.-]*(?:\s+[A-Z][\w'\u2019.-]*){0,3}\s+(?:[Ii]nternational\s+)?[Aa]irports?\b")
  university = [regex]::new("\bUniversit(?:y|e) (?:of |de |du )?[A-Z][\w'\u2019.-]*|\b[A-Z][\w'\u2019.-]*\s+University\b")
  hospital = [regex]::new("\b[A-Z][\w'\u2019.-]*(?:\s+[A-Z][\w'\u2019.-]*){0,3}\s+(?:[a-z]+\s+)?[Hh]ospitals?\b")
  port = [regex]::new("\b[Pp]ort of [A-Z][\w'\u2019.-]*|\b[A-Z][\w'\u2019.-]*\s+(?:Port|Harbour|port|harbour)\b")
  mine = [regex]::new("\b[A-Z][\w'\u2019.-]*\s+(?:[a-z]+\s+){0,2}[Mm]ines?\b")
  dam = [regex]::new("\b[A-Z][\w'\u2019.-]*\s+(?:Dam|dam|hydro|hydropower|hydroelectric)\b")
  exchange = [regex]::new("\b[A-Z][\w'\u2019.-]*\s+(?:Stock|Securities)\s+Exchange\b")
  stadium = [regex]::new("\b[A-Z][\w'\u2019.-]*(?:\s+[A-Z][\w'\u2019.-]*){0,3}\s+Stadium\b|\b(?:Stade|Estadio) [A-Z0-9]")
  power = [regex]::new("\b[A-Z][\w'\u2019.-]*(?:\s+[A-Z][\w'\u2019.-]*){0,2}\s+(?:[Pp]ower\s+(?:[Ss]tation|[Pp]lant)|[Ss]olar\s+(?:[Pp]lant|[Pp]ark|[Ff]arm)|[Ww]ind\s+(?:[Ff]arm|[Pp]ower))\b")
  landmark = [regex]::new("\b[A-Z][\w'\u2019.-]*(?:\s+[A-Z][\w'\u2019.-]*){0,3}\s+(?:National Park|Game Reserve|National Reserve|Reserve|Falls|Mountains?|Island|Delta|Forest)\b|\b(?:Lake|Mount|Mt\.?)\s+[A-Z][\w'\u2019.-]*")
}
# Whether the headline names a different airport, stadium, park or the like from the one
# the entry shows ("Wilson Airport" is not JKIA, "Kruger National Park" not Table Mountain).
function Test-PhotoOtherNamed($P, [string]$Head, [string]$Stem) {
  $nrx = $photoNamed[[string]$P.e.topic]
  if (-not $nrx) { return $false }
  foreach ($nm in $nrx.Matches($Head)) {
    if ($Stem -and $nm.Value.StartsWith($Stem)) { continue }
    if (-not ($P.rx -and $P.rx.IsMatch($nm.Value))) { return $true }
  }
  return $false
}
# Where a country's capital photo lives when data/photos.json has none.
$photoCapitalPlace = @{ ng = 'ng-abuja'; cg = 'cg-brazzaville'; gq = 'gq-malabo'; dj = 'dj-djibouti-city'; so = 'so-mogadishu'; ss = 'ss-juba' }
function Get-PhotoMatchAt($P, [string]$Head) {
  # Where the headline first names the entry's subject, or -1.
  if (-not $P.rx -or ($P.not -and $P.not.IsMatch($Head))) { return -1 }
  foreach ($m in $P.rx.Matches($Head)) {
    if ($P.e.kind -ne 'place') {
      $pw = $photoPrevWord.Match($Head.Substring(0, $m.Index))
      if ($pw.Success) {
        $w = $pw.Groups[1].Value
        if (-not ($photoTitle.IsMatch($w) -or $P.words.Contains($w))) { continue }
      }
    }
    return $m.Index
  }
  return -1
}
# Locator maps (Dec 2026, tools/photos/make-locator-maps.ps1): photos/map-<cc>.jpg shows the
# country in green among its neighbours. The owner wants every story illustrated, and a
# picture that makes sense beside it: a map is what a paper runs when no photo fits, above
# all beside deaths, attacks and floods, because it says where and claims nothing else. A
# story filed on one country's desk about another ("Hamdok urges action to stop Sudan war"
# on Somalia's) shows the country the headline names; its own country when it names that.
$photoMapRx = @{}
foreach ($mc in $info.Keys) {
  $alts = @([regex]::Escape((Get-FoldedText ([string]$info[$mc].name))))
  switch ($mc) {
    'cd' { $alts += 'DRC', 'Democratic Republic of (the )?Congo', 'Congo-Kinshasa' }
    'cg' { $alts += 'Congo-Brazzaville' }
    'ci' { $alts += 'Ivory Coast', "Cote d['\u2019]Ivoire" }
    'cv' { $alts += 'Cape Verde' }
    'sz' { $alts += 'Swaziland' }
    'st' { $alts += 'Sao Tome' }
    'gm' { $alts += 'The Gambia' }
  }
  # "South Sudan" is not Sudan, "Equatorial Guinea" and "Guinea-Bissau" not Guinea.
  $photoMapRx[$mc] = [regex]::new("(?<!(?:South|Equatorial|New|Papua) )(?<![\w-])(?:$($alts -join '|'))(?![\w-])")
}
# The picture goes after the opening paragraph (10 Dec 2026): above it, the headline, summary,
# byline and a 16:9 photo filled a phone screen and the news itself started below it, which
# the site check (opening sentence on the first phone screen) caught on 3 of 10 pages.
function Add-PhotoAfterLead([string]$Body, [string]$Photo) {
  if (-not $Photo) { return $Body }
  $at = $Body.IndexOf('</p>')
  if ($at -lt 0) { return $Photo + "`n" + $Body }
  return $Body.Insert($at + 4, "`n" + $Photo)
}

function Get-StoryMap([string]$Code, [string]$Headline) {
  $head = Get-FoldedText $Headline
  $pick = $Code
  if (-not ($photoMapRx[$Code] -and $photoMapRx[$Code].IsMatch($head))) {
    $at = [int]::MaxValue
    foreach ($mc in $photoMapRx.Keys) {
      $m = $photoMapRx[$mc].Match($head)
      if ($m.Success -and $m.Index -lt $at) { $pick = $mc; $at = $m.Index }
    }
  }
  $file = "photos/map-$pick.jpg"
  if (-not (Test-Path (Join-Path $root $file))) { $pick = $Code; $file = "photos/map-$Code.jpg" }
  $name = if ($info[$pick]) { [string]$info[$pick].name } else { '' }
  return [pscustomobject]@{ kind = 'map'; file = $file; subject = $name; shape = 'wide' }
}
function Get-StoryPhoto([string]$Code, [string]$Headline, [string]$Dek, [string]$Country = '', [string]$Topic = '') {
  $set = $storyPhotos[$Code]
  $more = $photoMore[$Code]
  # Harm anywhere in the story's opening rules a photo out; the subject must be in the
  # headline (a summary's aside about "lawmakers" elsewhere is no reason for one).
  if ("$Headline $Dek" -match $photoHarm) { return Get-StoryMap $Code $Headline }
  if (-not $set -and -not $more) { return Get-StoryMap $Code $Headline }
  $head = Get-FoldedText $Headline
  # First choice: the central bank, parliament, person or named place of business the
  # headline names first. Then a city it names, then a generic topic photo.
  $best = $null; $at = [int]::MaxValue
  if ($set.centralbank) {
    $m = [regex]::Match($head, $photoBank)
    $i = if ($m.Success) { $m.Index } else { $head.IndexOf((Get-FoldedText ([string]$set.centralbank.subject))) }
    if ($i -ge 0 -and $i -lt $at) { $best = $set.centralbank; $at = $i }
  }
  if ($set.legislature) { $m = [regex]::Match($head, $photoHouse); if ($m.Success -and $m.Index -lt $at) { $best = $set.legislature; $at = $m.Index } }
  foreach ($p in @($more | Where-Object { $_.e.kind -ne 'place' })) {
    $i = Get-PhotoMatchAt $p $head
    if ($i -ge 0 -and $i -lt $at) { $best = $p.e; $at = $i }
  }
  if ($best) { return $best }
  foreach ($p in @($more | Where-Object { $_.e.kind -eq 'place' })) {
    $i = Get-PhotoMatchAt $p $head
    if ($i -ge 0 -and $i -lt $at) { $best = $p.e; $at = $i }
  }
  # The capital only when the headline names it: "Guinea-Bissau" names the country, not
  # the city. Sao Tome's headlines use the city's name for the whole country, so it has none.
  if ($set -and $Code -ne 'st') {
    foreach ($k in 'capital', 'capital2', 'capital3') {
      $p = $set.$k
      if (-not $p -or -not $p.city) { continue }
      $city = [regex]::Escape((Get-FoldedText ([string]$p.city)))
      $m = [regex]::Match($head, "(?<!Guinea-)\b$city\b(?! and Pr)")
      if ($m.Success -and $m.Index -lt $at) { $best = $p; $at = $m.Index }
    }
  }
  if ($best) { return $best }
  $stem = if ($Country) { $Country.Substring(0, [Math]::Min(5, $Country.Length)) } else { '' }
  foreach ($p in @($more | Where-Object { $_.kw })) {
    if ($p.not -and $p.not.IsMatch($head)) { continue }
    # "top-flight" is not a flight, "non-diamond" not a diamond.
    $m = $p.kw.Match($head)
    while ($m.Success -and $m.Index -gt 0 -and $head[$m.Index - 1] -eq '-') { $m = $m.NextMatch() }
    if (-not $m.Success -or $m.Index -ge $at) { continue }
    if (Test-PhotoOtherNamed $p $head $stem) { continue }
    $best = $p.e; $at = $m.Index
  }
  if ($best) { return $best }
  # Nothing in the headline has a picture of its own (Dec 2026, the owner wants every story
  # illustrated with a picture that makes sense beside it). The story's topic picks the
  # country's photo of that kind: a stadium for sport, a farm for farming, a hospital for
  # health, a university for a story about students. Politics and business get the
  # parliament or the capital's skyline, as wire services run them. Anything else - and
  # any topic the country has no fitting photo for - gets the map: a skyline beside a boxing
  # result or a school-shoe offer read as random (60% of 9 Dec's stories had one). The
  # caption names what the picture shows, so it never claims to be the story's own scene.
  $topicPhoto = switch ($Topic) {
    'Sport' { 'stadium' }
    'Agriculture' { 'farm' }
    'Health' { 'hospital' }
    'Education' { if ("$Headline $Dek" -match '(?i)\b(universit\w*|students?|graduat\w*|tertiary|lecturers?|campus\w*)\b') { 'university' } }
    default { '' }
  }
  if ($topicPhoto) {
    foreach ($p in @($more | Where-Object { $_.e.topic -eq $topicPhoto })) {
      if (-not ($p.not -and $p.not.IsMatch($head)) -and -not (Test-PhotoOtherNamed $p $head '')) { return $p.e }
    }
  }
  if ($Topic -eq 'Politics' -and $set -and $set.legislature) { return $set.legislature }
  if ($Topic -notin 'Politics', 'Business') { return Get-StoryMap $Code $Headline }
  $caps = @()
  if ($set) { $caps = @(foreach ($k in 'capital', 'capital2', 'capital3') { if ($set.$k) { $set.$k } }) }
  if (-not $caps.Count -and $photoCapitalPlace[$Code]) { $caps = @($more | Where-Object { $_.e.id -eq $photoCapitalPlace[$Code] } | ForEach-Object { $_.e }) }
  if (-not $caps.Count) { return Get-StoryMap $Code $Headline }
  # A capital with more than one photo takes turns by headline, the same turn on every build.
  $sum = 0; foreach ($ch in $Headline.ToCharArray()) { $sum += [int]$ch }
  return $caps[$sum % $caps.Count]
}
# The width and height of a JPEG, read from its header (cached): a photo 1200 px wide is big
# enough for Google Discover and share previews, which want 1200 px (15 Dec 2026).
$jpegSizes = @{}
function Get-JpegSize([string]$Path) {
  if ($jpegSizes.ContainsKey($Path)) { return $jpegSizes[$Path] }
  $size = $null
  try {
    $d = [IO.File]::ReadAllBytes($Path)
    $i = 2
    while ($i + 9 -lt $d.Length -and $d[$i] -eq 0xFF) {
      $m = $d[$i + 1]
      $len = $d[$i + 2] * 256 + $d[$i + 3]
      if ($m -ge 0xC0 -and $m -le 0xC3) { $size = @(($d[$i + 7] * 256 + $d[$i + 8]), ($d[$i + 5] * 256 + $d[$i + 6])); break }
      $i += 2 + $len
    }
  } catch {}
  $jpegSizes[$Path] = $size
  return $size
}
function Get-StoryPhotoHtml($Photo) {
  if ($Photo.kind -eq 'map') {
    # Our own drawing, from the front-page map's borders: no outside credit to give.
    return "<figure class=""photo photo--map""><img src=""$BaseUrl/$($Photo.file)"" width=""720"" height=""405"" alt=""Map of $(Esc $Photo.subject) and its neighbours"" loading=""lazy"" decoding=""async"">" +
      "<figcaption><span class=""photo-kind"">Map</span> $(Esc $Photo.subject), shown in green.</figcaption></figure>"
  }
  $credit = if ($Photo.credit) { Esc $Photo.credit } else { 'Wikimedia Commons' }
  $lic = if ($Photo.licenseUrl) { "<a href=""$(Esc $Photo.licenseUrl)"" rel=""license nofollow noopener"" target=""_blank"">$(Esc $Photo.license)</a>" } else { Esc $Photo.license }
  $by = "Photo: <a href=""$(Esc $Photo.source)"" rel=""nofollow noopener"" target=""_blank"">$credit</a>, $lic, via Wikimedia Commons"
  if ($Photo.url) {
    # A photo taken down at Wikimedia leaves no broken picture behind.
    $cls = if ($Photo.shape -eq 'portrait') { 'photo photo--person' } else { 'photo' }
    $high = [int][Math]::Round(960 * [double]$Photo.h / [Math]::Max(1.0, [double]$Photo.w))
    return "<figure class=""$cls""><img src=""$(Esc $Photo.url)"" width=""960"" height=""$high"" alt=""$(Esc $Photo.subject)"" loading=""lazy"" decoding=""async"" $($script:PICTURE_AGAIN)>" +
      "<figcaption>$(Esc $Photo.subject), $($Photo.year). $by</figcaption></figure>"
  }
  if ($Photo.shape -eq 'portrait') {
    # A head-and-shoulders portrait beside its caption, dated: a leader's picture ages.
    $when = if ($Photo.year) { ", $($Photo.year)" } else { '' }
    return "<figure class=""photo photo--person""><img src=""$BaseUrl/$($Photo.file)"" width=""400"" height=""500"" alt=""$(Esc $Photo.subject)"" loading=""lazy"" decoding=""async"">" +
      "<figcaption>$(Esc $Photo.subject)$when. $by</figcaption></figure>"
  }
  return "<figure class=""photo""><img src=""$BaseUrl/$($Photo.file)"" width=""720"" height=""405"" alt=""$(Esc $Photo.subject)"" loading=""lazy"" decoding=""async"">" +
    "<figcaption>$(Esc $Photo.subject). $by</figcaption></figure>"
}

# A kept page no archived edition carries is not rebuilt (above), so on 10 Dec 2026 about
# 3,200 October and November pages still had no picture. The owner wants every story
# illustrated: such a page gets its picture in place, chosen as a new page's would be from
# its headline, summary and topic, and put after the opening paragraph.
$photoHeadScript = "<script>(function(){var c=navigator.connection;if(c&&(c.saveData||/^(slow-2g|2g|3g)$/.test(String(c.effectiveType||''))))document.documentElement.className+=' asj-lite'})()</script>"
$keptPhotoAdded = 0
# A kept page that is never rebuilt and has its picture above the opening paragraph (179 on
# 10 Dec) has it moved below, as on a new page.
$keptPhotoMoved = 0
$keptCaption = 0
$figLine = [regex]'\n?<figure class="photo[^"]*">.*?</figure>'
foreach ($p in $pagesOnDisk) {
  if (-not $p.dir) { continue }
  $pageFile = Join-Path $p.dir 'index.html'
  if (-not (Test-Path $pageFile)) { continue }
  $html = (Read-PageHtml $pageFile)
  $sh = $html.IndexOf('<header class="story-head"')
  if ($sh -lt 0) { continue }
  $he = $html.IndexOf('</header>', $sh)
  if ($he -lt 0) { continue }
  $fig = $html.IndexOf('<figure class="photo')
  if ($fig -ge 0) {
    $lead = $html.IndexOf('</p>', $he)
    # Captions said "File photo" until 30 Dec 2026; these pages are never remade.
    $clean = $html.Replace('<figcaption><span class="photo-kind">File photo</span> ', '<figcaption>')
    if ($clean -cne $html -and ($lead -lt 0 -or $fig -gt $lead)) { Write-PageHtml $pageFile $clean; $keptCaption++; continue }
    if ($lead -lt 0 -or $fig -gt $lead) { continue }
    $fm = $figLine.Match($html, [Math]::Max(0, $fig - 1))
    if (-not $fm.Success) { continue }
    $figHtml = $fm.Value.TrimStart("`n")
    $rest = $html.Remove($fm.Index, $fm.Length)
    $he2 = $rest.IndexOf('</header>', $rest.IndexOf('<header class="story-head"'))
    $lead = $rest.IndexOf('</p>', $he2)
    if ($lead -lt 0) { continue }
    Write-PageHtml $pageFile ($rest.Insert($lead + 4, "`n" + $figHtml))
    $keptPhotoMoved++
    continue
  }
  if (-not $p.code) { continue }
  $headBlock = $html.Substring($sh, $he - $sh)
  $h1 = [regex]::Match($headBlock, '<h1>(.*?)</h1>')
  if (-not $h1.Success) { continue }
  $headline = [Net.WebUtility]::HtmlDecode($h1.Groups[1].Value)
  $dk = [regex]::Match($headBlock, '<p class="dek">(.*?)</p>')
  $dek = if ($dk.Success) { [Net.WebUtility]::HtmlDecode($dk.Groups[1].Value) } else { '' }
  $tp = [regex]::Match($headBlock, '<div class="meta">.*?/topics/[^"]*">([^<]+)</a>')
  $topic = if ($tp.Success) { [Net.WebUtility]::HtmlDecode($tp.Groups[1].Value) } else { '' }
  $country = if ($info[$p.code]) { [string]$info[$p.code].name } else { '' }
  $photo = Get-StoryPhoto $p.code $headline $dek $country $topic
  if (-not $photo -or -not (Test-Path (Join-Path $root $photo.file))) { continue }
  $lead = $html.IndexOf('</p>', $he)
  if ($lead -lt 0) { continue }
  $new = $html.Insert($lead + 4, "`n" + (Get-StoryPhotoHtml $photo))
  if ($new.IndexOf('asj-lite') -lt 0) {
    $hl = $new.IndexOf('<link rel="alternate" hreflang="en"')
    if ($hl -lt 0) { $hl = $new.IndexOf('</head>') }
    if ($hl -ge 0) { $new = $new.Insert($hl, $photoHeadScript + "`n") }
  }
  Write-PageHtml $pageFile $new
  $keptPhotoAdded++
}
if ($keptCaption) { Write-Host "[static] kept pages: $keptCaption captions without the old label" -ForegroundColor DarkGray }
if ($keptPhotoAdded -or $keptPhotoMoved) { Write-Host "[static] kept pages: a picture added to $keptPhotoAdded, moved below the opening paragraph on $keptPhotoMoved" -ForegroundColor DarkGray }
$threadPages = 0
$threadInv = [Globalization.CultureInfo]::InvariantCulture
function Format-ThreadDay([string]$Day) {
  try { return [datetime]::ParseExact($Day, 'yyyy-MM-dd', $threadInv).ToString('d MMM', $threadInv) } catch { return $Day }
}
foreach ($sp in $pagesToWrite) {
  $b = $sp.brief
  $paragraphs = @($b.paragraphs | ForEach-Object { [string]$_ } | Where-Object { $_.Trim() })
  if (-not $paragraphs.Count -and $b.body) { $paragraphs = @([string]$b.body) }
  if (-not $paragraphs.Count) { continue }
  $dek = if ($b.dek) { [string]$b.dek } else { $paragraphs[0] }
  if ($dek.Length -gt 300) { $dek = $dek.Substring(0, 297) + '...' }
  $storyCanonical = "$BaseUrl/$($sp.code)/$($sp.slug)/"
  $published = Get-IsoInstant $b.published
  if (-not $published) { $published = $sp.when }
  $storyDirPath = Join-Path (Join-Path $root $sp.code) $sp.slug
  $shareFile = Join-Path $storyDirPath 'share.jpg'
  $pageKey = "$($sp.code)/$($sp.slug)"
  if ($leadKeys.ContainsKey($pageKey) -and (-not (Test-Path $shareFile) -or $diskHeadline[$pageKey] -ne [string]$b.headline)) {
    if (-not (Test-Path $storyDirPath)) { New-Item -ItemType Directory -Path $storyDirPath -Force | Out-Null }
    $kicker = [string]$sp.country
    $shareTopic = Get-ShownTopic $b.topic
    if ($shareTopic -and ("$kicker - $shareTopic").Length -le 33) { $kicker = "$kicker $([char]0x00B7) $shareTopic" }
    if (New-StoryShareImage (Join-Path $root "og\$($sp.code).jpg") $shareFile $sp.code $kicker ([string]$b.headline)) { $shareDrawn++ }
  }
  $hasShare = Test-Path $shareFile
  $ogImage = if ($hasShare) { "${storyCanonical}share.jpg" } else { "$BaseUrl/og/$($sp.code).jpg" }
  $ogAlt = if ($hasShare) { [string]$b.headline } else { "$($sp.country) - The African Street Journal" }
  # The story's file photo, chosen here so a big one can lead the share preview and the
  # article's "image" list: a lead story keeps its drawn share card; any other story with a
  # photo 1200 px wide shows that photo, the country card staying second in the list.
  $photo = if ($b.articleId) { $ownPhotos[[string]$b.articleId] } else { $null }
  # An earlier day's story, rebuilt from the archive, keeps the photo on its page. Today's
  # does not: with no photo in the list, the one on its page was turned down.
  $keptFigure = ''
  if (-not $photo -and -not $todayKeys.ContainsKey($pageKey) -and (Test-Path (Join-Path $storyDirPath 'index.html'))) {
    $fm = $figLine.Match((Read-PageHtml (Join-Path $storyDirPath 'index.html')))
    if ($fm.Success -and $fm.Value -match 'src="https://(?:upload|thumb)\.wikimedia\.org/' -and (Test-FigureAllowed $fm.Value)) { $keptFigure = $fm.Value.Trim() }
  }
  if (-not $photo) { $photo = Get-StoryPhoto $sp.code ([string]$b.headline) ([string]$dek) ([string]$sp.country) ([string]$b.topic) }
  $ogW = 1200; $ogH = 630
  $ldImages = @($ogImage)
  $bigPhotoFile = ''
  if ($photo.url -and $photo.shape -ne 'portrait' -and [int]$photo.w -ge 1280) {
    $ldImages = @(([string]$photo.url -replace '/960px-', '/1280px-'), $ogImage)
    # A link shared on WhatsApp, X or Facebook shows the story's own picture: until 27 Dec 2026
    # four stories in five showed the same plain card of their country. The 960 px copy stays
    # under the 600 KB WhatsApp allows, and Wikipedia's own share pictures come from this address.
    if (-not $hasShare -and $photo.kind -ne 'map' -and [int]$photo.w -ge 1.25 * [int]$photo.h) {
      $ogImage = [string]$photo.url; $ogW = 960; $ogH = [int][Math]::Round(960.0 * [int]$photo.h / [int]$photo.w); $ogAlt = [string]$photo.subject
    }
  } elseif ($photo.file -and $photo.kind -ne 'map' -and $photo.shape -ne 'portrait' -and (Test-Path (Join-Path $root $photo.file))) {
    $psz = Get-JpegSize (Join-Path $root $photo.file)
    if ($psz -and $psz[0] -ge 1200) {
      $bigPhotoFile = Join-Path $root $photo.file
      $ldImages = @("$BaseUrl/$($photo.file)", $ogImage)
      if (-not $hasShare) { $ogImage = "$BaseUrl/$($photo.file)"; $ogW = $psz[0]; $ogH = $psz[1]; $ogAlt = [string]$photo.subject }
    }
  }

  $srcs = @($b.sources | Where-Object { $_ -and $_.url -and $_.url -match '^https?://' })
  $srcHtml = New-Object System.Text.StringBuilder
  if ($srcs.Count) {
    [void]$srcHtml.Append('<div class="src">')
    foreach ($s in $srcs) { [void]$srcHtml.Append("<a href=""$(Esc $s.url)"" rel=""nofollow noopener"" target=""_blank"">$(Esc $s.name)</a>") }
    [void]$srcHtml.Append('</div>')
  }
  # The byline names every outlet the story was written from ("Capital FM, Nation and
  # The Star"), not only the first; each links to its report.
  $bylineNames = New-Object System.Collections.Generic.List[string]
  $bylineSeen = @{}
  foreach ($s in $srcs) {
    $sn = ([string]$s.name).Trim()
    if (-not $sn -or $bylineSeen.ContainsKey($sn.ToLowerInvariant())) { continue }
    $bylineSeen[$sn.ToLowerInvariant()] = $true
    $bylineNames.Add("<a href=""$(Esc $s.url)"" rel=""nofollow noopener"" target=""_blank"">$(Esc $sn)</a>")
  }
  $bylineSrc = ''
  if ($bylineNames.Count -eq 1) { $bylineSrc = 'Source: ' + $bylineNames[0] }
  elseif ($bylineNames.Count -gt 1) {
    $bylineSrc = 'Sources: ' + (($bylineNames | Select-Object -First ($bylineNames.Count - 1)) -join ', ') + ' and ' + $bylineNames[$bylineNames.Count - 1]
  }
  $bodyHtml = New-Object System.Text.StringBuilder
  foreach ($p in $paragraphs) { [void]$bodyHtml.Append("<p>$(Esc $p)</p>`n") }
  if (Test-ShowWhy $b) { [void]$bodyHtml.Append("<p class=""why""><b>Why it matters</b>$(Esc $b.why)</p>`n") }

  # NewsArticle, not CollectionPage: this is one piece, with a date and a publisher,
  # and citation carries the outlets it was written from.
  $ld = New-Object System.Text.StringBuilder
  [void]$ld.Append('{"@context":"https://schema.org","@type":"NewsArticle"')
  [void]$ld.Append(",""headline"":""$(JsonEsc $b.headline)""")
  [void]$ld.Append(",""description"":""$(JsonEsc $dek)""")
  [void]$ld.Append(",""url"":""$storyCanonical""")
  if ($published) { [void]$ld.Append(",""datePublished"":""$published"",""dateModified"":""$published""") }
  [void]$ld.Append(",""inLanguage"":""en"",""isAccessibleForFree"":true")
  # Organization as author: the desk is the byline; no personal name is ever published.
  [void]$ld.Append(",""publisher"":{""@type"":""NewsMediaOrganization"",""name"":""The African Street Journal"",""url"":""$BaseUrl/"",""logo"":{""@type"":""ImageObject"",""url"":""$BaseUrl/icon-512.png""}$sameAsLd}")
  [void]$ld.Append(",""author"":{""@type"":""Organization"",""name"":""The African Street Journal"",""url"":""$BaseUrl/about/""}")
  [void]$ld.Append(",""image"":[" + ((@($ldImages | ForEach-Object { """$_""" })) -join ',') + "],""mainEntityOfPage"":""$storyCanonical""")
  [void]$ld.Append(",""contentLocation"":{""@type"":""Country"",""name"":""$(JsonEsc $sp.country)""}")
  if ($srcs.Count) {
    [void]$ld.Append(',"citation":[')
    for ($ci = 0; $ci -lt $srcs.Count; $ci++) {
      if ($ci -gt 0) { [void]$ld.Append(',') }
      [void]$ld.Append("{""@type"":""CreativeWork"",""name"":""$(JsonEsc $srcs[$ci].name)"",""url"":""$(JsonEsc $srcs[$ci].url)""}")
    }
    [void]$ld.Append(']')
  }
  [void]$ld.Append('}')

  $words = (($paragraphs -join ' ') -split '\s+' | Where-Object { $_ }).Count
  $readMin = [Math]::Max(1, [int][Math]::Ceiling($words / 200))
  $waText = [Uri]::EscapeDataString(([string]$b.headline) + ' ' + $storyCanonical)
  $moreSrc = if ($sp.archived) { @($sp.more) } else { @($storyPages | Where-Object { $_.code -eq $sp.code -and $_.slug -ne $sp.slug } | Select-Object -First 4) }
  $latestSrc = if ($sp.archived) { @($sp.latest) } else { @($leadPages | Where-Object { $_.code -ne $sp.code } | Select-Object -First 4) }
  # Related coverage: the stories on this subject in the order they happened, this one
  # among them, and on an older page a line under the byline pointing to the newest.
  $threadHtml = ''; $newerHtml = ''
  $selfKey = "$($sp.code)/$($sp.slug)"
  $thread = @(Get-StoryThread $threadIndex $selfKey 6 | Where-Object { $_ })
  if ($thread.Count) {
    $threadPages++
    $selfDay = [string]$threadIndex.docs[$selfKey].r.day
    $items = [System.Collections.Generic.List[string]]::new()
    $placed = $false
    foreach ($h in $thread) {
      if (-not $placed -and [string]::CompareOrdinal([string]$h.r.day, $selfDay) -gt 0) {
        $items.Add("<li class=""thread-here""><time datetime=""$selfDay"">$(Format-ThreadDay $selfDay)</time><span>This story</span></li>"); $placed = $true
      }
      $items.Add("<li><time datetime=""$($h.r.day)"">$(Format-ThreadDay $h.r.day)</time><a href=""$BaseUrl/$($h.r.code)/$($h.r.slug)/"">$(Esc $h.r.headline)</a></li>")
    }
    if (-not $placed) { $items.Add("<li class=""thread-here""><time datetime=""$selfDay"">$(Format-ThreadDay $selfDay)</time><span>This story</span></li>") }
    $threadHtml = "<section class=""thread"" aria-labelledby=""thread-h""><h2 class=""section-label"" id=""thread-h"">Related coverage</h2><ol>$($items -join '')</ol></section>"
    $newer = @($thread | Where-Object { [string]::CompareOrdinal([string]$_.r.day, $selfDay) -gt 0 -and $_.share -ge 0.35 } | Select-Object -Last 1)
    if ($newer.Count) { $newerHtml = "<p class=""thread-newer"">Newer on this: <a href=""$BaseUrl/$($newer[0].r.code)/$($newer[0].r.slug)/"">$(Esc $newer[0].r.headline)</a> <time datetime=""$($newer[0].r.day)"">$(Format-ThreadDay $newer[0].r.day)</time></p>" }
    $inThread = @{}; foreach ($h in $thread) { $inThread[$h.r.key] = $true }
    $moreSrc = @($moreSrc | Where-Object { -not $inThread.ContainsKey("$($_.code)/$($_.slug)") })
  }
  # A file photo when the story is about a central bank, a parliament or the capital.
  $photoHtml = ''; $photoHead = ''
  if ($keptFigure -or $photo.url -or ($photo.file -and (Test-Path (Join-Path $root $photo.file)))) {
    $photoShown++
    $photoHtml = if ($keptFigure) { $keptFigure } else { Get-StoryPhotoHtml $photo }
    # Save-Data and 2G/3G readers skip it: a lazy image that is not displayed is not fetched.
    $photoHead = "<script>(function(){var c=navigator.connection;if(c&&(c.saveData||/^(slow-2g|2g|3g)$/.test(String(c.effectiveType||''))))document.documentElement.className+=' asj-lite'})()</script>"
  }
  # Under the opening paragraph: the story in a language of its country, then the picture.
  $underLead = (@((Get-ReadInLine $langEditions $readInList $pageKey $BaseUrl), $photoHtml) | Where-Object { $_ }) -join "`n"
  # Three more from the country, and the rest of Africa only where the country has fewer.
  $moreSrc = @($moreSrc | Select-Object -First 3)
  if ($moreSrc.Count -ge 3) { $latestSrc = @() } else { $latestSrc = @($latestSrc | Select-Object -First 3) }
  $moreHtml = (@($moreSrc | ForEach-Object {
    "<li><a href=""$BaseUrl/$($_.code)/$($_.slug)/"">$(if (Get-ShownTopic $_.brief.topic) { '<span class="rel-topic">' + (Esc $_.brief.topic) + '</span>' })$(Esc $_.brief.headline)</a></li>" }) -join '')
  $latestHtml = (@($latestSrc | ForEach-Object {
    "<li><a href=""$BaseUrl/$($_.code)/$($_.slug)/""><span class=""rel-topic"">$(Esc $_.country)</span>$(Esc $_.brief.headline)</a></li>" }) -join '')
  # The country in the title when the headline does not name it: people search "kenya"
  # plus a name, and the title is what the result shows.
  $storyTitle = if (([string]$b.headline) -match [regex]::Escape([string]$sp.country)) { "$([string]$b.headline) | The African Street Journal" }
                else { "$([string]$b.headline) | $($sp.country) | The African Street Journal" }
  # Home > Country > story, shown in search results in place of the bare address.
  $crumbs = "{""@context"":""https://schema.org"",""@type"":""BreadcrumbList"",""itemListElement"":[" +
    "{""@type"":""ListItem"",""position"":1,""name"":""The African Street Journal"",""item"":""$BaseUrl/""}," +
    "{""@type"":""ListItem"",""position"":2,""name"":""$(JsonEsc $sp.country)"",""item"":""$BaseUrl/$($sp.code)/""}," +
    "{""@type"":""ListItem"",""position"":3,""name"":""$(JsonEsc $b.headline)"",""item"":""$storyCanonical""}]}"
  # After the text (24 Dec 2026): why it matters, the sources, one row to share, then more
  # news, and last the Follow box story-kit.js adds. Sharing and sign-up boxes used to
  # stand between the reader and the next story.
  $storyHtml = @"
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="max-image-preview:large">
<title>$(Esc $storyTitle)</title>
<meta name="description" content="$(Esc $dek)">
<link rel="canonical" href="$storyCanonical">
$(if ($b.articleId) { '<meta name="asj-story" content="' + (Esc ([string]$b.articleId)) + '">' })
<link rel="alternate" hreflang="en" href="$storyCanonical">
$(Get-LangAlternates $storyCanonical)
<link rel="alternate" hreflang="x-default" href="$storyCanonical">
<link rel="alternate" type="application/rss+xml" title="$(Esc $sp.country) - The African Street Journal" href="$BaseUrl/$($sp.code)/feed.xml">
<link rel="alternate" type="application/rss+xml" title="The African Street Journal" href="$BaseUrl/feed.xml">
<meta name="theme-color" content="#131313">
<script>(function(){var t;try{t=localStorage.getItem('asj:theme')}catch(e){}if(t!=='light'&&t!=='dark')t='light';document.documentElement.setAttribute('data-theme',t);var m=document.querySelector('meta[name="theme-color"]');if(m&&t==='light')m.setAttribute('content','#f5f2eb')})()</script>
$photoHead
$analytics
$headFont
<meta property="og:site_name" content="The African Street Journal">
<meta property="og:type" content="article">
<meta property="og:title" content="$(Esc $b.headline)">
<meta property="og:description" content="$(Esc $dek)">
<meta property="og:url" content="$storyCanonical">
<meta property="og:image" content="$ogImage">
<meta property="og:image:width" content="$ogW">
<meta property="og:image:height" content="$ogH">
<meta property="og:image:alt" content="$(Esc $ogAlt)">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="$(Esc $b.headline)">
<meta name="twitter:description" content="$(Esc $dek)">
<meta name="twitter:image" content="$ogImage">
<script type="application/ld+json">$($ld.ToString())</script>
<script type="application/ld+json">$crumbs</script>
<link rel="stylesheet" href="$BaseUrl/static-pages.css?v=231">
<link rel="icon" href="$BaseUrl/favicon.ico" sizes="32x32"><link rel="icon" href="$BaseUrl/icon.svg" type="image/svg+xml"><link rel="apple-touch-icon" href="$BaseUrl/apple-touch-icon.png">
</head>
<body>
<a class="skip-link" href="#main">Skip to story</a>
<div class="wrap">
  <header class="masthead"><a class="brand-lockup" href="$BaseUrl/"><em>The</em> African Street <b>Journal</b></a> <span aria-hidden="true">/</span> <a href="$BaseUrl/$($sp.code)/">$(Esc $sp.country)</a>$infoMenu$(LangMenu "$($sp.code)/$($sp.slug)" $storyCanonical)</header>
  <main id="main">
  <article class="story">
  <header class="story-head">
  <div class="meta"><span class="meta-kick">$(if (Get-ShownTopic $b.topic) { "<a class=""meta-cc"" href=""$BaseUrl/$($sp.code)/"">$(Esc $sp.country)</a><span class=""meta-cc"" aria-hidden=""true""> &middot; </span>" })$(if ((Get-ShownTopic $b.topic) -and $topicPages.ContainsKey((Get-TopicSlug $b.topic))) { "<a href=""$BaseUrl/topics/$(Get-TopicSlug $b.topic)/"">$(Esc $b.topic)</a>" } else { Esc $(if (Get-ShownTopic $b.topic) { $b.topic } else { $sp.country }) })</span></div>
  <h1>$(Esc $b.headline)</h1>
  <p class="dek">$(Esc $dek)</p>
  <p class="byline">$(if($bylineSrc){"$bylineSrc &middot; "})$(if($published){"<time datetime=""$published"">$(Esc $(Get-IsoDay $published))</time> &middot; "})$readMin min read</p>
  <div class="asj-toolrow"></div>
$newerHtml
  </header>
$(Add-PhotoAfterLead $bodyHtml.ToString() $underLead)
  $(if($srcs.Count){"<h2 class=""section-label"">Sources</h2>"})
$($srcHtml.ToString())
  <div class="share-after">
  <div class="share" data-url="$storyCanonical" data-title="$(Esc $b.headline)" role="group" aria-label="Share this story">
    <a class="share-wa" href="https://wa.me/?text=$waText" target="_blank" rel="noopener">WhatsApp</a>
    <button type="button" class="share-copy">Copy link</button>
    <button type="button" class="share-native" hidden>Share&hellip;</button>
    <span class="share-status" role="status" aria-live="polite"></span>
  </div>
  </div>
  </article>
  <nav class="related" aria-label="More stories">
$threadHtml
    $(if($moreHtml){"<h2 class=""section-label"">More from $(Esc $sp.country)</h2><ul>$moreHtml</ul>"})
    $(if($latestHtml){"<h2 class=""section-label"">Latest across Africa</h2><ul>$latestHtml</ul>"})
    <p><a class="open" href="$BaseUrl/$($sp.code)/">All $(Esc $sp.country) stories &rarr;</a> &nbsp; <a class="open" href="$BaseUrl/">Open today's edition &rarr;</a></p>
  </nav>
  </main>
  $(Get-CountryFooter $sp.code)
</div>
<script src="$BaseUrl/share.js" defer></script>
</body>
</html>
"@
  $pageFile = Join-Path $storyDirPath 'index.html'
  if ($sp.archived) {
    # A kept page stays out of today's lists (feed, sitemap entry of the day, the
    # country's "Earlier stories" are worked out from $pagesOnDisk below), and is only
    # written when it reads differently, so an unchanged page is not a daily commit.
    $before = if (Test-Path $pageFile) { [IO.File]::ReadAllText($pageFile, [Text.Encoding]::UTF8) } else { '' }
    if ($before -cne (Get-ShortLinks $storyHtml)) {
      if (-not $before) { New-Item -ItemType Directory -Path $storyDirPath -Force | Out-Null }
      Write-PageHtml $pageFile $storyHtml
      $archiveRebuilt++
    }
    continue
  }
  if (-not (Test-Path $storyDirPath)) { New-Item -ItemType Directory -Path $storyDirPath -Force | Out-Null }
  Write-PageHtml $pageFile $storyHtml
  $storyKept["$($sp.code)/$($sp.slug)"] = $true
  $urls.Add($storyCanonical)
  $imgFile = if ($hasShare) { $shareFile } elseif ($bigPhotoFile) { $bigPhotoFile } else { Join-Path $root "og\$($sp.code).jpg" }
  # A Commons picture's size in bytes is not known here: 0, as the RSS rules ask.
  $imgBytes = if ($ogImage -match 'wikimedia\.org') { 0 } elseif (Test-Path $imgFile) { (Get-Item -LiteralPath $imgFile).Length } else { 0 }
  $feedItems.Add([pscustomobject]@{ title = [string]$b.headline; link = $storyCanonical; dek = $dek; published = $published; country = [string]$sp.country; code = [string]$sp.code
                                    image = $ogImage; imageBytes = $imgBytes; imageW = $ogW; imageH = $ogH; shareImage = $(if ($hasShare) { $ogImage } else { '' }) })
  $storyBuilt++
}

# Sweep story pages past the retention window. Anything in this edition was just
# rewritten above and is in $storyKept, so only genuinely expired pages go.
# By the date each page carries (Read-StoryPageHead), not the file's timestamp. What stays
# goes in the sitemap, dated by when it was published.
$swept = 0
$moved = 0
$orphaned = 0
$earlierUrls = New-Object System.Collections.Generic.List[object]
$superseded = New-Object System.Collections.Generic.List[object]
foreach ($p in $pagesOnDisk) {
  if ($storyKept.ContainsKey("$($p.code)/$($p.slug)")) { continue }
  if ($StoryDays -gt 0 -and $p.dated -and $p.when -lt $storyCutoff) {
    if (Test-Path $p.dir) { [IO.Directory]::Delete($p.dir, $true); $swept++ }
    continue
  }
  # An older address of a story whose page is elsewhere: a redirect, not in the sitemap.
  # Settled below, once every page that is going this run has gone.
  if ($p.superseded) { $superseded.Add($p); continue }
  $lastmod = if ($p.dated) { $p.when.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) } else { '' }
  $earlierUrls.Add([pscustomobject]@{ url = "$BaseUrl/$($p.code)/$($p.slug)/"; lastmod = $lastmod
                                      image = $(if (Test-Path (Join-Path $p.dir 'share.jpg')) { "$BaseUrl/$($p.code)/$($p.slug)/share.jpg" } else { '' }) })
}
foreach ($p in $superseded) {
  $target = if ($p.home) { "$BaseUrl/$($p.code)/$($p.home)/" } else { $p.movedTo }
  # A redirect whose story page is gone goes too. On 5 Nov 2026 the off-country pages
  # withdrawn above left five old addresses (Sierra Leone's youth-protest story under
  # three headlines) redirecting to nothing.
  $tm = [regex]::Match($target, '/([a-z]{2})/([^/]+)/$')
  if ($tm.Success -and -not (Test-Path (Join-Path (Join-Path $root $tm.Groups[1].Value) (Join-Path $tm.Groups[2].Value 'index.html')))) {
    [IO.Directory]::Delete($p.dir, $true)
    $orphaned++
    continue
  }
  if ($p.home -and $p.movedTo -ne $target) { Write-MovedStoryPage $p $target; $moved++ }
}
Write-Host "[static] $storyBuilt story pages ($shareDrawn share images drawn), $($earlierUrls.Count) earlier pages kept, $swept swept past $StoryDays days, $archiveRebuilt kept pages rebuilt from the archive and $archivePatched patched, $moved older addresses redirected, $withdrawn withdrawn as off-country, $wsjWithdrawn withdrawn below the Wall Street Journal bar, $orphaned redirects to removed pages dropped" -ForegroundColor DarkGray
Write-Host "[static] related coverage on $threadPages story pages ($($threadRecs.Count) stories indexed)" -ForegroundColor DarkGray
Write-Host "[static] file photos on $photoShown story pages" -ForegroundColor DarkGray

# The same earlier stories for the app's country view (data/earlier/<cc>.json, a few KB,
# loaded when a country opens): headline, page and day of the 30 newest that are not in
# today's edition. The archive files hold full editions at ~600 KB each - too much to
# fetch for a list of headlines.
$earlierDir = Join-Path $root 'data\earlier'
New-Item -ItemType Directory -Force -Path $earlierDir | Out-Null
foreach ($c in $pageCodes) {
  $list = @(Select-DistinctStories @($pagesOnDisk | Where-Object { $_.code -eq $c -and $_.headline -and -not $_.superseded -and -not $storyKept.ContainsKey("$($_.code)/$($_.slug)") -and (-not $_.dated -or $_.when -ge $storyCutoff) } |
    Sort-Object -Property @{ Expression = { if ($_.when) { $_.when } else { [datetime]::MinValue } }; Descending = $true }) 30 |
    ForEach-Object { [ordered]@{ h = $_.headline; u = "/$($_.code)/$($_.slug)/"; d = $(if ($_.when) { $_.when.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) } else { '' }) } })
  $json = ConvertTo-Json -InputObject @($list) -Depth 3 -Compress
  [IO.File]::WriteAllText((Join-Path $earlierDir "$c.json"), $json, (New-Object Text.UTF8Encoding($false)))
}

# The same earlier stories for every country in one file, with their deks, for Ask the desk
# (askDesk in app.js): the page searches it when a reader asks a question and sends the
# matching stories to the answering model. Fetched only when someone asks. Read-only data;
# the build owns it like data/earlier.
$askArchive = New-Object System.Collections.Generic.List[object]
foreach ($c in $pageCodes) {
  @(Select-DistinctStories @($pagesOnDisk | Where-Object { $_.code -eq $c -and $_.headline -and -not $_.superseded -and -not $storyKept.ContainsKey("$($_.code)/$($_.slug)") -and (-not $_.dated -or $_.when -ge $storyCutoff) } |
    Sort-Object -Property @{ Expression = { if ($_.when) { $_.when } else { [datetime]::MinValue } }; Descending = $true }) 30) | ForEach-Object {
      $dek = [string]$_.dek
      if ($dek.Length -gt 240) { $dek = $dek.Substring(0, 240) }
      $askArchive.Add([ordered]@{ c = $c; h = $_.headline; k = $dek; u = "/$($_.code)/$($_.slug)/"; d = $(if ($_.when) { $_.when.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) } else { '' }) })
    }
}
$askJson = ConvertTo-Json -InputObject $askArchive.ToArray() -Depth 3 -Compress
[IO.File]::WriteAllText((Join-Path $root 'data\ask-archive.json'), $askJson, (New-Object Text.UTF8Encoding($false)))
Write-Host "[static] ask archive: $($askArchive.Count) earlier stories" -ForegroundColor DarkGray

# Every kept story, for the search box (loadOlderStories in app.js; 24 Dec 2026: a search for
# "ruto" found nothing on a day he was not in the edition, with 20 stories on him on the
# site). One file per week, named for its Monday: country, headline, address, day, topic.
# weeks.json lists them, newest first. The page loads the last four weeks when a reader
# searches and the rest on a tap, so a week has to stay small: no deks in here.
$searchDir = Join-Path $root 'data\search'
New-Item -ItemType Directory -Force -Path $searchDir | Out-Null
$searchWeeks = @{}
foreach ($p in $pagesOnDisk) {
  if (-not $p.headline -or $p.superseded -or -not $p.dated -or $p.when -lt $storyCutoff -or $storyKept.ContainsKey("$($p.code)/$($p.slug)")) { continue }
  $day = $p.when.Date
  $monday = $day.AddDays(-(([int]$day.DayOfWeek + 6) % 7)).ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
  if (-not $searchWeeks.ContainsKey($monday)) { $searchWeeks[$monday] = New-Object System.Collections.Generic.List[object] }
  $searchWeeks[$monday].Add([pscustomobject]@{ key = $day.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) + " $($p.code)/$($p.slug)"
                                               row = [object[]]@([string]$p.code, [string]$p.headline, [string]$p.slug, $day.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture), [string]$p.topic) })
}
$searchCount = 0
foreach ($wk in $searchWeeks.Keys) {
  # Ordinal, newest first, so PowerShell 5.1 and 7 write the same file and an unchanged week
  # is an unchanged file.
  $byKey = @{}
  foreach ($x in $searchWeeks[$wk]) { $byKey[$x.key] = $x.row }
  $keys = [string[]]@($byKey.Keys)
  [Array]::Sort($keys, [StringComparer]::Ordinal)
  [Array]::Reverse($keys)
  $rows = New-Object System.Collections.Generic.List[object]
  foreach ($k in $keys) { $rows.Add($byKey[$k]) }
  $searchCount += $rows.Count
  [IO.File]::WriteAllText((Join-Path $searchDir "$wk.json"), (ConvertTo-Json -InputObject $rows.ToArray() -Depth 3 -Compress), (New-Object Text.UTF8Encoding($false)))
}
foreach ($f in @(Get-ChildItem -Path $searchDir -Filter '*.json')) {
  if ($f.BaseName -ne 'weeks' -and -not $searchWeeks.ContainsKey($f.BaseName)) { [IO.File]::Delete($f.FullName) }
}
$weekNames = [string[]]@($searchWeeks.Keys)
[Array]::Sort($weekNames, [StringComparer]::Ordinal)
[Array]::Reverse($weekNames)
[IO.File]::WriteAllText((Join-Path $searchDir 'weeks.json'), (ConvertTo-Json -InputObject $weekNames -Compress), (New-Object Text.UTF8Encoding($false)))
Write-Host "[static] search: $searchCount earlier stories in $($weekNames.Count) weeks" -ForegroundColor DarkGray


# --- trust pages ---------------------------------------------------------------
# About, Privacy, Contact, Corrections. Added 20 Oct 2026: a news site with none of
# these reads as anonymous, and Google News expects them.
# About (24 Dec 2026): the words are in data/about.json, the layout in about-page.ps1. Its
# three stories are the day's top ones from three different regions, each with its picture.
$aboutWords = (Read-AboutWords $root).en
$aboutSeen = New-Object 'System.Collections.Generic.HashSet[string]'
$aboutRegions = @{}
$aboutStories = New-Object System.Collections.Generic.List[string]
foreach ($sp in ($storyPages | Sort-Object -Property @{ Expression = { if ($_.brief.frontRank) { [int]$_.brief.frontRank } else { 999 } } },
                                                    @{ Expression = { [double]$_.brief.selectionScore }; Descending = $true })) {
  if ($aboutStories.Count -ge 3) { break }
  $aRegion = [string]$info[$sp.code].region
  $aFile = Join-Path (Join-Path (Join-Path $root $sp.code) $sp.slug) 'index.html'
  if ($aboutRegions[$aRegion] -or -not (Test-Path $aFile)) { continue }
  $aPhoto = Get-ListPhotoHtml ((Read-PageHtml $aFile)) $aboutSeen
  if (-not $aPhoto) { continue }
  $aboutRegions[$aRegion] = $true
  $aboutStories.Add("<li><a href=""$BaseUrl/$($sp.code)/$($sp.slug)/"">$aPhoto<span class=""rel-topic"">$(Esc $sp.country)</span>$(Esc $sp.brief.headline)</a></li>")
}
$aboutLinks = New-Object System.Collections.Generic.List[object]
$aboutLinks.Add(@{ head = $aboutWords.d1; text = $aboutWords.d1t; href = "$BaseUrl/countries/" })
$aboutLinks.Add(@{ head = $aboutWords.d2; text = $aboutWords.d2t; href = "$BaseUrl/#ask" })
$aboutLinks.Add(@{ head = $aboutWords.d3; text = $aboutWords.d3t; href = "$BaseUrl/markets/" })
$aboutLinks.Add(@{ head = "See what's coming"; text = 'Votes, budgets, matches and meetings in the days ahead.'; href = "$BaseUrl/week-ahead/" })
if ($kitForm) { $aboutLinks.Add(@{ head = 'Get it by email'; text = 'Six stories from six countries every morning, free.'; href = "$BaseUrl/email/" }) }
if ($socialWhatsapp) { $aboutLinks.Add(@{ head = 'Get it on WhatsApp'; text = "The day's top stories as short messages. It costs nothing to follow, and we cannot see your number."; href = $socialWhatsapp }) }
$aboutLanguages = @(@{ name = 'English'; code = 'en'; href = "$BaseUrl/about/" }) + @($langEditions | Where-Object { $_.name } | ForEach-Object {
  @{ name = $_.name; code = $_.code; href = "$BaseUrl/$($_.seg)/$(if ($_.about) { 'about/' })" } })
$aboutBody = Get-AboutBody -Words $aboutWords -StoryCount $storyPages.Count -LanguageCount $aboutLanguages.Count -Links $aboutLinks -Stories $aboutStories -Languages $aboutLanguages -BaseUrl $BaseUrl -CorrectionsUrl "$BaseUrl/corrections/"
$trustPages = [ordered]@{
  about = @{ title = $aboutWords.title; desc = $aboutWords.desc; body = $aboutBody }
  privacy = @{ title = 'Privacy'; desc = 'What The African Street Journal collects about its readers, and why. In short: very little.'; body = @"
<p>We do not use cookies, we do not ask you to sign in, and we do not run advertising trackers.</p>
<h2>Analytics</h2>
<p>We count visits with <a href="https://www.cloudflare.com/web-analytics/" rel="noopener">Cloudflare Web Analytics</a>. It sets no cookies, stores nothing on your device to identify you and builds no profile of you across sites. It reports totals only: pages viewed, referring sites, browsers and countries.</p>
<p>We also like to know whether readers come back. Your browser keeps a list of the days you were here in the last 30 days. The list stays on your device and is never sent to us. Once a day your browser adds one to a total: a new reader, a returning reader or a regular one. Nothing in the total says who you are.</p>
<p>If your browser sends a Do Not Track signal, none of this happens. You can also <a href="$BaseUrl/privacy/?notrack=1">leave your visits out</a>, which wipes the list, or <a href="$BaseUrl/privacy/?notrack=0">put them back in</a>. <b id="nt"></b></p>
<script>(function(){var m=/[?&]notrack=([01])(&|`$)/.exec(location.search);if(m)document.getElementById('nt').textContent=m[1]==='1'?'Done: your visits are left out in this browser.':'Done: your visits are counted again.'})()</script>
<h2>Hosting</h2>
<p>GitHub Pages serves the site, and Cloudflare manages its domain. Like any host, they may keep short-lived server logs, including IP addresses, for security and reliability. Our typefaces come from Google Fonts, which sees your IP address when it delivers them. See the <a href="https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement" rel="noopener">GitHub privacy statement</a>.</p>
<h2>On your device</h2>
<p>The site keeps a copy of its pages in your browser so that it opens quickly and works offline. That copy never leaves your device.</p>
<p>Your settings, such as the countries you follow and light or dark mode, are stored the same way and are never sent to us.</p>
<p>If a page hits an error, the site records the last few on your device so that "Report a problem" in the About menu can include them. Nothing is sent unless you send that email yourself, and you can delete any of it first.</p>
<h2>Ask the desk</h2>
<p>A question you type into Ask the desk is sent to an AI service, which writes the answer. We do not store the question. Please leave out personal details.</p>
<h2>Other services</h2>
<p>Country flags come from flagcdn.com, exchange rates from open.er-api.com, and the weather on a country page from Open-Meteo. Each sees your IP address when your browser asks it for them, as any website does. If you pick a town for its weather, the choice is kept on your device, and Open-Meteo is asked for that town's forecast.</p>
<p>Most photos come from Wikimedia Commons, which sees your IP address in the same way. We ask for them so that no cookie is kept. A country's anthem also plays from Wikimedia, only when you press play, and Wikimedia may then set a cookie of its own.</p>
<p>If you use the feedback box under a translated story, your answer and note reach us through Jotform, a form service. Please leave out personal details there too.</p>
<h2>Email</h2>
<p>If you write to us, we use your address only to reply. $(if ($kitForm) { "The <a href=""$BaseUrl/email/"">morning email</a> goes only to people who sign up for it and confirm. Kit, an email service, keeps the list for us and tells us how many people open an email and which links are tapped. Every email has a link that takes you off the list." } else { 'We do not run a mailing list.' })</p>
<p>Questions about privacy: <a href="mailto:hello@africanstreetjournal.com">hello@africanstreetjournal.com</a>.</p>
"@ }
  # Terms (27 Dec 2026). The words are the owner's to change: they say what others may do with
  # the stories.
  terms = @{ title = 'Terms of use'; desc = 'What you can do with The African Street Journal, and what we ask of you. In plain words.'; body = @"
<p>Reading The African Street Journal is free, and you do not need an account. By using the site you accept these terms.</p>
<h2>Our stories</h2>
<p>AI models write our stories from reports by named news outlets and public bodies, and software checks them. They can still be wrong. Every story links to its source, so read the source before you act on anything important. If you find a mistake, <a href="$BaseUrl/corrections/">tell us and we will fix it</a>.</p>
<h2>Information, not advice</h2>
<p>Share prices, exchange rates, weather, planting months and food prices are there to inform you. They can be late or wrong, and they are not financial, farming, travel, medical or legal advice.</p>
<h2>Sharing and quoting</h2>
<ul>
<li>Share any link you like, with anyone.</li>
<li>You may quote a short part of a story if you name The African Street Journal and link to it.</li>
<li>To republish a whole story or recording, ask us first at <a href="mailto:hello@africanstreetjournal.com?subject=Republishing">hello@africanstreetjournal.com</a>.</li>
<li>Photos belong to the people who took them. The licence is named beside each one, and it decides what you may do with it.</li>
<li>The reports we link to belong to the outlets that published them, and the figures to the sources we name.</li>
</ul>
<h2>Fair use of the site</h2>
<p>Please do not try to break or overload the site, or use Ask the desk for anything unlawful. We may limit or block use that harms the site or other readers.</p>
<h2>Other sites</h2>
<p>We link to sites we do not run, and we are not responsible for what they publish.</p>
<h2>No guarantee</h2>
<p>We work to keep the site right and running, but we offer it as it is, without a guarantee. As far as the law allows, we are not responsible for a loss that comes from relying on it.</p>
<h2>Changes</h2>
<p>If these terms change, the new version goes on this page. Our <a href="$BaseUrl/privacy/">Privacy page</a> says what we collect about readers, which is very little. Last changed on 27 December 2026.</p>
<p>Questions: <a href="mailto:hello@africanstreetjournal.com">hello@africanstreetjournal.com</a>.</p>
"@ }
  contact = @{ title = 'Contact'; desc = 'How to reach The African Street Journal with tips, corrections and questions.'; body = @"
<p class="contact-email">Email us at <a href="mailto:hello@africanstreetjournal.com">hello@africanstreetjournal.com</a></p>
<p>We read every message. Most concern one of these:</p>
<ul>
<li><b>Corrections.</b> Send the link to the story and tell us what is wrong. Our <a href="$BaseUrl/corrections/">corrections policy</a> explains what happens next.</li>
<li><b>Outlets and publishers.</b> If we have summarised or credited your reporting inaccurately, or you would like your feed removed, tell us. We will act promptly.</li>
<li><b>Partnerships.</b> Newsrooms, data providers and organisations interested in working with us.</li>
<li><b>Students.</b> We pay `$100 for the best idea that would make African news or data more useful. See the <a href="$BaseUrl/prize/">student prize</a>.</li>
<li><b>Tips.</b> Sources we should be reading, countries where our coverage is thin, and features you would like to see.</li>
</ul>
$contactFollow
"@ }
  corrections = @{ title = 'Corrections'; desc = 'How The African Street Journal corrects its mistakes.'; body = @"
<p>When we get something wrong, we fix it quickly.</p>
<ul>
<li>Every story links to the report it is based on. Where our story and the source disagree, the source stands, and we correct or remove ours.</li>
<li>We correct factual errors in published stories as soon as we confirm them, normally within one working day.</li>
<li>A story that should not have run, such as a misattributed report or an item that is not news, is taken down.</li>
<li>AI models write our stories and software checks them. Errors still get through, and readers catch many of them. Please tell us when you see one.</li>
</ul>
<p>To report an error, email <a href="mailto:hello@africanstreetjournal.com?subject=Correction">hello@africanstreetjournal.com</a> with the link to the story and what is wrong.</p>
<p>For the figures on country pages, see <a href="$BaseUrl/methods/">how we check our figures</a>.</p>
"@ }
  # Linked from every country page's figures (23 Oct 2026): where each number comes
  # from, and the second-source checks behind it.
  methods = @{ title = 'How we check our figures'; desc = 'Where the figures on The African Street Journal country pages come from, and how each is checked against a second source.'; body = @"
<p>Every figure on a country page comes from a named public source and carries its year. Where an independent second source exists, we check the two against each other, and we correct, hide or label any figure that does not agree.</p>
<h2>What we show and where it comes from</h2>
<ul>
<li><b>Economy and farming figures:</b> the World Bank's World Development Indicators. We show the latest year reported, never present a figure more than seven years old as current, and give the median of the African countries that report the same figure.</li>
<li><b>Main farm exports:</b> FAOSTAT trade data from the UN Food and Agriculture Organization, as the average export value of the last three years it reports. Goods a country imports more of than it exports are left out, so re-exports do not count as farm produce.</li>
<li><b>Planting and harvest months:</b> the FAO Crop Calendar where it covers the crop for that country; otherwise typical months for the crop, labelled as typical.</li>
<li><b>Food prices:</b> World Food Programme market monitoring. We use a national average, or a market in the capital or a large town. A refugee-camp market is used only when WFP monitors nothing else, and the page says so.</li>
<li><b>Largest cities:</b> the middle value of three sources: Natural Earth, GeoNames and Wikidata. A city needs at least two of them. Sources draw city limits differently, so treat populations as approximate.</li>
<li><b>Ports and airports:</b> the NGA World Port Index, and OurAirports for airports with scheduled flights.</li>
<li><b>Railways:</b> the OpenStreetMap route length of lines not marked disused, shown beside the CIA World Factbook's total for the whole network. Where track is mapped but no trains run (Libya, Chad, Niger), we say so.</li>
<li><b>Maps and landmarks:</b> Natural Earth outlines, following African Union membership: Somaliland is shown as part of Somalia, and Western Sahara as its own territory. Landmark positions are checked against Wikidata and OpenStreetMap. The extra towns shown when a map is zoomed in come from Natural Earth and <a href="https://www.geonames.org/">GeoNames</a> (CC BY 4.0).</li>
</ul>
<h2>Ongoing checks</h2>
<p>Most sources refresh automatically each month. A monthly audit repeats the cross-checks (railway lengths against the Factbook, city figures against one another, landmark positions) and flags anything that has drifted. A daily check flags any source that has stopped updating.</p>
<h2>Report an error</h2>
<p>If a figure looks wrong, email <a href="mailto:hello@africanstreetjournal.com?subject=Data%20correction">hello@africanstreetjournal.com</a> with the country and the figure. We will check it against the source and correct it.</p>
"@ }
}
# The morning email's sign-up page, once a form is named in data/social-config.js.
if ($kitForm) {
  $mailNames = @{}; foreach ($k in $info.Keys) { $mailNames[$k] = $info[$k].name }
  $mailState = [IO.File]::ReadAllText((Join-Path $root 'data\briefs-state.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
  $mailStories = @(Get-MailStories -State $mailState -Names $mailNames -BaseUrl $BaseUrl)
  $trustPages['email'] = @{ title = 'The morning email'; desc = 'Six stories from six African countries in your inbox every morning. Free.'
    body = (Get-MailPageBody $kitForm $mailStories ([datetime]::UtcNow.ToString('d MMMM yyyy', [Globalization.CultureInfo]::InvariantCulture)) $BaseUrl) }
}
# The student prize (26 Dec 2026): the words are in data/prize.json.
$prizeWords = Read-PrizeWords $root
foreach ($prizeLang in $prizeWords.PSObject.Properties) {
  $prizeSlug = if ($prizeLang.Name -eq 'en') { 'prize' } else { "prize/$($prizeLang.Name)" }
  $prizeTwins = ($prizeWords.PSObject.Properties | ForEach-Object { "<link rel=""alternate"" hreflang=""$($_.Name)"" href=""$(Get-PrizeUrl $_.Name $BaseUrl)"">" }) -join ''
  $trustPages[$prizeSlug] = @{ title = $prizeLang.Value.title; desc = $prizeLang.Value.desc; lang = $prizeLang.Name; head = $prizeTwins; share = $prizeLang.Value.lead; image = $(if ($prizeLang.Name -eq 'en') { 'og/prize.jpg' } else { "og/prize-$($prizeLang.Name).jpg" })
    body = (Get-PrizeBody -Words $prizeLang.Value -Lang $prizeLang.Name -All $prizeWords -BaseUrl $BaseUrl) }
}
foreach ($slug in $trustPages.Keys) {
  $tp = $trustPages[$slug]
  $tpUrl = "$BaseUrl/$slug/"
  # What WhatsApp, Facebook and X show when the page is shared. The prize has its own picture.
  $tpImage = if ($tp.image) { $tp.image } else { 'og-image.png' }
  $tpHtml = @"
<!doctype html>
<html lang="$(if ($tp.lang) { $tp.lang } else { 'en' })">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="max-image-preview:large">
<title>$($tp.title) | The African Street Journal</title>
<meta name="description" content="$(Esc $tp.desc)">
<link rel="canonical" href="$tpUrl">$($tp.head)
<meta property="og:site_name" content="The African Street Journal">
<meta property="og:type" content="website">
<meta property="og:title" content="$(Esc $(if ($tp.share) { $tp.share } else { "$($tp.title) | The African Street Journal" }))">
<meta property="og:description" content="$(Esc $tp.desc)">
<meta property="og:url" content="$tpUrl">
<meta property="og:image" content="$BaseUrl/$tpImage">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta name="twitter:card" content="summary_large_image">
<meta name="theme-color" content="#131313">
<script>(function(){var t;try{t=localStorage.getItem('asj:theme')}catch(e){}if(t!=='light'&&t!=='dark')t='light';document.documentElement.setAttribute('data-theme',t);var m=document.querySelector('meta[name="theme-color"]');if(m&&t==='light')m.setAttribute('content','#f5f2eb')})()</script>
<link rel="alternate" type="application/rss+xml" title="The African Street Journal" href="$BaseUrl/feed.xml">
$analytics
$headFont
<link rel="stylesheet" href="$BaseUrl/static-pages.css?v=231">
<link rel="icon" href="$BaseUrl/favicon.ico" sizes="32x32"><link rel="icon" href="$BaseUrl/icon.svg" type="image/svg+xml"><link rel="apple-touch-icon" href="$BaseUrl/apple-touch-icon.png">
</head>
<body>
<div class="wrap page">
<div class="masthead"><a class="brand-lockup" href="$BaseUrl/"><em>The</em> African Street <b>Journal</b></a>$infoMenu$(LangMenu $(if ($slug -eq 'about') { 'about' } else { '' }) $tpUrl)</div>
<h1>$($tp.title)</h1>
$($tp.body)
$footerHtml
</div>
</body>
</html>
"@
  $tpDir = Join-Path $root $slug
  if (-not (Test-Path $tpDir)) { New-Item -ItemType Directory -Path $tpDir -Force | Out-Null }
  Write-PageHtml (Join-Path $tpDir 'index.html') $tpHtml
  $urls.Add($tpUrl)
}

# --- topic pages ----------------------------------------------------------------
# /topics/<topic>/: the newest 60 stories on one subject across every country, from
# today's edition and the kept pages. Readers search by subject as often as by country
# ("africa agriculture news"), and a country page cannot answer that.
$topicEntries = New-Object System.Collections.Generic.List[object]
foreach ($sp in $storyPages) {
  $t = Get-ShownTopic $sp.brief.topic
  if (-not $t -or -not $storyKept.ContainsKey("$($sp.code)/$($sp.slug)")) { continue }
  $topicEntries.Add([pscustomobject]@{ ts = (Get-TopicSlug $t); code = $sp.code; slug = $sp.slug; headline = [string]$sp.brief.headline
                                       when = (ConvertTo-UtcStamp (Get-IsoInstant $sp.brief.published)); country = $sp.country })
}
foreach ($p in $pagesOnDisk) {
  if (-not $p.topic -or -not $p.headline -or $p.superseded -or $storyKept.ContainsKey("$($p.code)/$($p.slug)")) { continue }
  if ($p.dated -and $p.when -lt $storyCutoff) { continue }
  $topicEntries.Add([pscustomobject]@{ ts = (Get-TopicSlug $p.topic); code = $p.code; slug = $p.slug; headline = $p.headline; when = $p.when; country = $info[$p.code].name })
}
$topicsRoot = Join-Path $root 'topics'
New-Item -ItemType Directory -Force -Path $topicsRoot | Out-Null
foreach ($old in Get-ChildItem -Path $topicsRoot -Directory) { if (-not $topicPages.ContainsKey($old.Name)) { [IO.Directory]::Delete($old.FullName, $true) } }
$topicOrder = @($topicPages.Keys | Sort-Object { $topicPages[$_] })
$topicIndex = New-Object System.Text.StringBuilder
$tiSeen = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($ts in $topicOrder) {
  $tName = $topicPages[$ts]
  $tUrl = "$BaseUrl/topics/$ts/"
  $tList = @(Select-DistinctStories @($topicEntries | Where-Object { $_.ts -eq $ts } |
    Sort-Object -Property @{ Expression = { if ($_.when) { $_.when } else { [datetime]::MinValue } }; Descending = $true }) 60)
  if (-not $tList.Count) { continue }
  $tSeen = New-Object 'System.Collections.Generic.HashSet[string]'
  $tItems = ($tList | ForEach-Object {
    $day = if ($_.when) { $_.when.ToString('d MMM yyyy', [Globalization.CultureInfo]::InvariantCulture) } else { '' }
    $tPage = Join-Path (Join-Path (Join-Path $root $_.code) $_.slug) 'index.html'
    $tPhoto = if (Test-Path $tPage) { Get-ListPhotoHtml ((Read-PageHtml $tPage)) $tSeen } else { '' }
    "<li><a href=""$BaseUrl/$($_.code)/$($_.slug)/"">$tPhoto<span class=""rel-topic"">$(Esc $_.country)$(if ($day) { ' &middot; ' + $day })</span>$(Esc $_.headline)</a></li>"
  }) -join ''
  $tOthers = ($topicOrder | Where-Object { $_ -ne $ts } | ForEach-Object { "<li><a href=""$BaseUrl/topics/$_/"">$(Esc $topicPages[$_])</a></li>" }) -join ''
  $tDesc = "The latest $tName stories from across Africa, every one written from named, linked sources. Updated with each edition of The African Street Journal."
  $tLd = "{""@context"":""https://schema.org"",""@type"":""CollectionPage"",""name"":""$(JsonEsc $tName) - The African Street Journal"",""url"":""$tUrl"",""description"":""$(JsonEsc $tDesc)""}"
  $tHtml = @"
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="max-image-preview:large">
<title>$(Esc $tName) news from across Africa | The African Street Journal</title>
$photoHeadScript
<meta name="description" content="$(Esc $tDesc)">
<link rel="canonical" href="$tUrl">
<meta name="theme-color" content="#131313">
<script>(function(){var t;try{t=localStorage.getItem('asj:theme')}catch(e){}if(t!=='light'&&t!=='dark')t='light';document.documentElement.setAttribute('data-theme',t);var m=document.querySelector('meta[name="theme-color"]');if(m&&t==='light')m.setAttribute('content','#f5f2eb')})()</script>
<link rel="alternate" type="application/rss+xml" title="The African Street Journal" href="$BaseUrl/feed.xml">
<meta property="og:site_name" content="The African Street Journal">
<meta property="og:type" content="website">
<meta property="og:title" content="$(Esc $tName) news from across Africa">
<meta property="og:description" content="$(Esc $tDesc)">
<meta property="og:url" content="$tUrl">
<meta property="og:image" content="$BaseUrl/og-image.png">
<meta name="twitter:card" content="summary_large_image">
<script type="application/ld+json">$tLd</script>
<script type="application/ld+json">{"@context":"https://schema.org","@type":"BreadcrumbList","itemListElement":[{"@type":"ListItem","position":1,"name":"The African Street Journal","item":"$BaseUrl/"},{"@type":"ListItem","position":2,"name":"Topics","item":"$BaseUrl/topics/"},{"@type":"ListItem","position":3,"name":"$(JsonEsc $tName)","item":"$tUrl"}]}</script>
$analytics
$headFont
<link rel="stylesheet" href="$BaseUrl/static-pages.css?v=231">
<link rel="icon" href="$BaseUrl/favicon.ico" sizes="32x32"><link rel="icon" href="$BaseUrl/icon.svg" type="image/svg+xml"><link rel="apple-touch-icon" href="$BaseUrl/apple-touch-icon.png">
</head>
<body>
<div class="wrap page">
<div class="masthead"><a class="brand-lockup" href="$BaseUrl/"><em>The</em> African Street <b>Journal</b></a> <span aria-hidden="true">/</span> <a href="$BaseUrl/topics/">Topics</a>$infoMenu$(LangMenu '' $tUrl)</div>
<h1>$(Esc $tName)</h1>
<p class="meta">The latest $($tList.Count) $(Esc $tName.ToLowerInvariant()) stories from across Africa.</p>
<nav class="related tp-list" aria-label="$(Esc $tName) stories"><ul>$tItems</ul></nav>
<nav class="related tp-others" aria-label="Other topics"><h2 class="section-label">Other topics</h2><ul>$tOthers</ul></nav>
$footerHtml
</div>
</body>
</html>
"@
  $tDir = Join-Path $topicsRoot $ts
  New-Item -ItemType Directory -Force -Path $tDir | Out-Null
  Write-PageHtml (Join-Path $tDir 'index.html') $tHtml
  $urls.Add($tUrl)
  # The newest headline under each subject. "60 stories" stood on every line (24 Dec 2026).
  $tTop = [string]$tList[0].headline
  if ((Get-FoldedText $tTop).IndexOf((Get-FoldedText ([string]$tList[0].country)), [StringComparison]::OrdinalIgnoreCase) -lt 0) { $tTop = "$($tList[0].country): $tTop" }
  # The picture of its newest story that has one no other subject on the page shows.
  $tiPic = ''
  foreach ($te in @($tList | Select-Object -First 12)) {
    $tePage = Join-Path (Join-Path (Join-Path $root $te.code) $te.slug) 'index.html'
    if (Test-Path $tePage) { $tiPic = Get-ListPhotoHtml ((Read-PageHtml $tePage)) $tiSeen }
    if ($tiPic) { break }
  }
  [void]$topicIndex.Append("<li><a href=""$tUrl"">$tiPic$(Esc $tName)<span class=""wa-line"">$(Esc $tTop)</span></a></li>")
}
$tiUrl = "$BaseUrl/topics/"
$tiHtml = @"
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="max-image-preview:large">
<title>Topics | The African Street Journal</title>
<meta name="description" content="African news by subject: politics, business, health, agriculture, climate and more, from 55 countries.">
<link rel="canonical" href="$tiUrl">
<meta name="theme-color" content="#131313">
<script>(function(){var t;try{t=localStorage.getItem('asj:theme')}catch(e){}if(t!=='light'&&t!=='dark')t='light';document.documentElement.setAttribute('data-theme',t);var m=document.querySelector('meta[name="theme-color"]');if(m&&t==='light')m.setAttribute('content','#f5f2eb')})()</script>
$analytics
$headFont
<link rel="stylesheet" href="$BaseUrl/static-pages.css?v=231">
<link rel="icon" href="$BaseUrl/favicon.ico" sizes="32x32"><link rel="icon" href="$BaseUrl/icon.svg" type="image/svg+xml"><link rel="apple-touch-icon" href="$BaseUrl/apple-touch-icon.png">
</head>
<body>
<div class="wrap page">
<div class="masthead"><a class="brand-lockup" href="$BaseUrl/"><em>The</em> African Street <b>Journal</b></a>$infoMenu$(LangMenu '' $tiUrl)</div>
<h1>Topics</h1>
<p class="meta">Our latest stories, by subject.</p>
<nav class="related tp-index" aria-label="Topics"><ul>$($topicIndex.ToString())</ul></nav>
$footerHtml
</div>
</body>
</html>
"@
Write-PageHtml (Join-Path $topicsRoot 'index.html') $tiHtml
$urls.Add($tiUrl)
Write-Host "[static] $($topicOrder.Count) topic pages" -ForegroundColor DarkGray

# --- week ahead: what our stories say is coming (scripts/week-ahead.ps1) -------------
# /week-ahead/ lists the dated, forward-looking lines in the last 30 days of stories
# (a rate decision, a ruling, a vote, a deadline) by day for the next 14 days. Every
# entry links the story it came from, which names its sources; nothing here is dated
# by us. Rebuilt on every run, so yesterday drops off by itself. Since 24 Dec 2026 the
# reader picks a day or a country: all 14 days in one list ran to 27 phone screens.
$waSeen = @{}
$waPages = New-Object System.Collections.Generic.List[object]
foreach ($x in $pagesToWrite) {
  $wk = "$($x.code)/$($x.slug)"
  if ($waSeen.ContainsKey($wk)) { continue }
  $waSeen[$wk] = $true
  $waPages.Add($x)
}
$waToday = (Get-Date).ToUniversalTime().Date
$waEntries = @(Get-WeekAhead $waPages $waToday 14 $BaseUrl)
$waInv = [Globalization.CultureInfo]::InvariantCulture
$waKindOrder = @{}
$waKi = 0
foreach ($kd in $script:WeekKinds) { $waKindOrder[$kd.label] = $waKi; $waKi++ }
$waBody = New-Object System.Text.StringBuilder
$waChips = New-Object System.Text.StringBuilder
# A day the countries are off is a day here too, with a story or without one (27 Dec 2026).
$waDays = @{}
foreach ($g in @($waEntries | Group-Object -Property day)) { $waDays[$g.Name] = $g.Group }
$waOff = @{}
if ($guide.holidays) {
  $waNames = @{}
  foreach ($k in @($guide.holidays.days.Keys)) { $waNames[$k] = [string]$info[$k].name }
  foreach ($n in 0..13) {
    $line = Get-HolidayDayLine (Get-HolidaysOnDay $guide.holidays $waToday.AddDays($n)) $waNames $BaseUrl
    if ($guide.elections) { $line = "$(Get-VoteDayLine $guide.elections $waToday.AddDays($n) $waNames $BaseUrl)$line" }
    $dayKey = $waToday.AddDays($n).ToString('yyyy-MM-dd', $waInv)
    if ($line) { $waOff[$dayKey] = $line; if (-not $waDays.ContainsKey($dayKey)) { $waDays[$dayKey] = @() } }
  }
}
foreach ($waKey in @($waDays.Keys | Sort-Object)) {
  $g = @{ Name = $waKey; Group = $waDays[$waKey] }
  $gd = [datetime]::ParseExact($waKey, 'yyyy-MM-dd', $waInv)
  $label = $gd.ToString('dddd d MMMM', $waInv)
  if ($gd -eq $waToday) { $label = "Today, $label" } elseif ($gd -eq $waToday.AddDays(1)) { $label = "Tomorrow, $label" }
  # The day buttons are links to each day's heading, so they work with no script; the
  # script below shows one day at a time instead.
  [void]$waChips.Append("<a href=""#d$($g.Name)"" data-day=""$($g.Name)"" aria-label=""$label""><span>$($gd.ToString('ddd', $waInv))</span><b>$($gd.Day)</b></a>")
  [void]$waBody.Append("<section class=""wa-day"" data-day=""$($g.Name)"" aria-labelledby=""d$($g.Name)""><h2 class=""section-label"" id=""d$($g.Name)"">$label</h2>$($waOff[$waKey])<ul class=""wa"">")
  $ordered = @($g.Group | Sort-Object -Property @{ Expression = { if ($_.kind) { $waKindOrder[$_.kind] } else { 99 } } }, @{ Expression = { [string]$_.country } }, @{ Expression = { $_.headline } })
  foreach ($e in $ordered) {
    $tag = Esc ([string]$e.country)
    if ($e.kind) { $tag = "$tag <span class=""wa-kind"">$(Esc $e.kind)</span>" }
    # The headline, then the line that says what is set for the day. Until 24 Dec 2026 the
    # line led, and "The sides are due to meet on Sunday." says nothing before the headline.
    $line = if ($e.line) { "<span class=""wa-line"">$(Esc $e.line)</span>" } else { '' }
    [void]$waBody.Append("<li data-cc=""$($e.code)"" data-country=""$(Esc ([string]$e.country))""><span class=""wa-tag"">$tag</span><a href=""$($e.url)"">$(Esc $e.headline)$line</a></li>")
  }
  [void]$waBody.Append('</ul></section>')
}
$waPick = if ($waDays.Count) { "<div class=""wa-bar""><nav class=""wa-days"" aria-label=""Days""><a href=""#wa-list"" data-day="""" class=""wa-all""><b>All</b></a>$($waChips.ToString())</nav></div><p class=""wa-where"" hidden><label for=""wa-cc"">Country</label><select id=""wa-cc""><option value="""">All countries</option></select></p>" } else { '' }
# One day at a time, starting with the first; a country shows all its days. A long day
# (31 December, 1 January) opens with its first ten.
$waScript = if ($waDays.Count) { @'
<script>(function(){
var days=[].slice.call(document.querySelectorAll('.wa-day')),chips=[].slice.call(document.querySelectorAll('.wa-days a')),sel=document.getElementById('wa-cc');
if(!days.length||!sel||!document.documentElement.dataset)return;
var CAP=10,cc='',day=days[0].getAttribute('data-day'),open={},names={};
[].forEach.call(document.querySelectorAll('.wa li'),function(li){var c=li.getAttribute('data-cc');if(!names[c])names[c]={n:li.getAttribute('data-country'),k:0};names[c].k++});
[].forEach.call(document.querySelectorAll('.wa-hol [data-cc]'),function(a){var c=a.getAttribute('data-cc');if(!names[c])names[c]={n:a.getAttribute('data-country'),k:0};a.setAttribute('data-was',a.hidden?'1':'')});
Object.keys(names).sort(function(a,b){return names[a].n.localeCompare(names[b].n)}).forEach(function(c){var o=document.createElement('option');o.value=c;o.textContent=names[c].n+(names[c].k?' ('+names[c].k+')':'');sel.appendChild(o)});
document.querySelector('.wa-where').hidden=false;
function show(){
days.forEach(function(s){
var d=s.getAttribute('data-day'),n=0,on=!day||day===d,more=s.querySelector('.wa-more');
[].forEach.call(s.querySelectorAll('.wa li'),function(li){var hit=!cc||li.getAttribute('data-cc')===cc;if(hit)n++;li.hidden=!hit||(!open[d]&&!cc&&n>CAP)});
var off=0;
[].forEach.call(s.querySelectorAll('.wa-hol'),function(hol){var h=0;[].forEach.call(hol.querySelectorAll('a'),function(a){var c=a.getAttribute('data-cc');a.hidden=cc?c!==cc:a.getAttribute('data-was')==='1';if(!a.hidden)h++});hol.hidden=!h;off+=h});
s.hidden=!on||!(n||off);
var over=!open[d]&&!cc?n-CAP:0;
if(over>0){if(!more){more=document.createElement('button');more.type='button';more.className='wa-more';more.addEventListener('click',function(){open[d]=1;show();var li=s.querySelectorAll('.wa li')[CAP];if(li)li.querySelector('a').focus({preventScroll:true})});s.appendChild(more)}more.textContent='Show '+over+' more';more.hidden=false}else if(more)more.hidden=true;
chips.forEach(function(c){if(c.getAttribute('data-day')===d)c.classList.toggle('is-none',!(n||off))});
});
chips.forEach(function(c){if(c.getAttribute('data-day')===day)c.setAttribute('aria-current','true');else c.removeAttribute('aria-current')});
}
function reveal(){var c=document.querySelector('.wa-days a[aria-current]'),b=c&&c.parentNode;if(b)b.scrollLeft=c.offsetLeft-b.clientWidth/2+c.offsetWidth/2}
chips.forEach(function(c){c.addEventListener('click',function(e){e.preventDefault();day=c.getAttribute('data-day');if(cc&&c.classList.contains('is-none')){cc='';sel.value=''}show();reveal();
try{history.replaceState(null,'',day?'#d'+day:location.pathname+location.search)}catch(x){}
var bar=document.querySelector('.wa-bar');if(bar.getBoundingClientRect().top<=0)window.scrollTo(0,document.getElementById('wa-list').getBoundingClientRect().top+window.pageYOffset-bar.offsetHeight-60)})});
sel.addEventListener('change',function(){cc=sel.value;day=cc?'':days[0].getAttribute('data-day');show();reveal()});
var h=/^#d(\d{4}-\d\d-\d\d)$/.exec(location.hash);if(h&&document.getElementById('d'+h[1]))day=h[1];
show();reveal();
})()</script>
'@ } else { '' }
if (-not $waDays.Count) { [void]$waBody.Append('<p class="meta">No dated events in the last 30 days of our reporting fall in the next two weeks.</p>') }
$waUrl = "$BaseUrl/week-ahead/"
$waRoot = Join-Path $root 'week-ahead'
if (-not (Test-Path $waRoot)) { New-Item -ItemType Directory -Path $waRoot -Force | Out-Null }
$waHtml = @"
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="max-image-preview:large">
<title>The week ahead in Africa | The African Street Journal</title>
<meta name="description" content="Votes, central bank decisions, budgets, court dates and deadlines across Africa in the next two weeks, from our own reporting.">
<link rel="canonical" href="$waUrl">
<meta property="og:title" content="The week ahead in Africa">
<meta property="og:description" content="Votes, central bank decisions, budgets, court dates and deadlines in the next two weeks, from our own reporting.">
<meta property="og:url" content="$waUrl">
<meta property="og:image" content="$BaseUrl/og-image.png">
<meta name="theme-color" content="#131313">
<script>(function(){var t;try{t=localStorage.getItem('asj:theme')}catch(e){}if(t!=='light'&&t!=='dark')t='light';document.documentElement.setAttribute('data-theme',t);var m=document.querySelector('meta[name="theme-color"]');if(m&&t==='light')m.setAttribute('content','#f5f2eb')})()</script>
$analytics
$headFont
<link rel="stylesheet" href="$BaseUrl/static-pages.css?v=231">
<link rel="icon" href="$BaseUrl/favicon.ico" sizes="32x32"><link rel="icon" href="$BaseUrl/icon.svg" type="image/svg+xml"><link rel="apple-touch-icon" href="$BaseUrl/apple-touch-icon.png">
</head>
<body>
<div class="wrap page">
<div class="masthead"><a class="brand-lockup" href="$BaseUrl/"><em>The</em> African Street <b>Journal</b></a>$infoMenu$(LangMenu '' $waUrl)</div>
<h1>The week ahead</h1>
<p class="meta">What our stories say is set for the next 14 days. Plans move, so open the story for the detail.</p>
$waPick
<div id="wa-list">$($waBody.ToString())</div>
$waScript
<p class="wa-note">Dates are read from stories published in the last 30 days. A story that a later report says was postponed or called off is left out. For the whole year: <a href="$BaseUrl/holidays/">public holidays</a> and <a href="$BaseUrl/elections/">elections</a>.</p>
$footerHtml
</div>
</body>
</html>
"@
Write-PageHtml (Join-Path $waRoot 'index.html') $waHtml
$urls.Add($waUrl)
Write-Host "[static] week ahead: $($waEntries.Count) dated entries" -ForegroundColor DarkGray

# --- exchange rates and farming months (country-guides.ps1) --------------------------
if ($guide) {
  $rateCount = Write-RatePages $guide.fx $guide.money $guide.facts $guide.words
  $farmCodes = @(Write-FarmPages $guide.facts $guide.words)
  Write-Host "[static] $rateCount exchange rate pages, $($farmCodes.Count + 1) farming pages" -ForegroundColor DarkGray
  if ($guide.holidays) { Write-Host "[static] $(@(Write-HolidayPages $guide.holidays $guide.words).Count + 1) holiday pages" -ForegroundColor DarkGray }
  if ($guide.elections) {
    $elStories = @($waPages | ForEach-Object { [pscustomobject]@{ code = $_.code; slug = $_.slug; headline = $_.brief.headline; topic = [string]$_.brief.topic; published = [string](Get-IsoInstant $_.brief.published) } })
    Write-Host "[static] elections: $(Write-ElectionPage $guide.elections $guide.words $elStories) dated votes, checked $($guide.elections.checked.ToString('yyyy-MM-dd'))" -ForegroundColor DarkGray
  }
}

# --- digest: the edition as posts to paste -----------------------------------------
# /digest/ (noindex, not in the sitemap). WhatsApp and Facebook are where most readers
# in Africa are, and neither lets a site post for itself, so the desk writes the posts
# and the owner pastes them: the day's five best stories (one per country, by the
# desk's selection score) for WhatsApp, Facebook and X, then each country's top three
# for its own groups. "Send" opens WhatsApp or Telegram with the text filled in.
$digestPicks = New-Object System.Collections.Generic.List[object]
foreach ($sp in $storyPages) {
  if (-not $storyKept.ContainsKey("$($sp.code)/$($sp.slug)")) { continue }
  $score = 0.0
  if ($null -ne $sp.brief.selectionScore) { [void][double]::TryParse([string]$sp.brief.selectionScore, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$score) }
  $digestPicks.Add([pscustomobject]@{ code = $sp.code; country = [string]$sp.country; headline = [string]$sp.brief.headline
                                      url = "$BaseUrl/$($sp.code)/$($sp.slug)/"; score = $score
                                      when = (ConvertTo-UtcStamp (Get-IsoInstant $sp.brief.published)) })
}
$digestDay = (Get-Date).ToUniversalTime().ToString('d MMM yyyy', [Globalization.CultureInfo]::InvariantCulture)
$fresh = (Get-Date).ToUniversalTime().AddHours(-30)
$top = New-Object System.Collections.Generic.List[object]
$topSeen = @{}
foreach ($d in ($digestPicks | Where-Object { $_.when -and $_.when -ge $fresh } | Sort-Object -Property @{ Expression = { $_.score }; Descending = $true }, @{ Expression = { $_.url } })) {
  if ($topSeen.ContainsKey($d.code)) { continue }
  $topSeen[$d.code] = $true
  $top.Add($d)
  if ($top.Count -ge 5) { break }
}
function New-DigestBlock([string]$Id, [string]$Label, [string]$Text, [string]$FirstUrl) {
  $wa = 'https://wa.me/?text=' + [Uri]::EscapeDataString($Text)
  $tg = 'https://t.me/share/url?url=' + [Uri]::EscapeDataString($FirstUrl) + '&text=' + [Uri]::EscapeDataString($Text)
  return "<section class=""dg""><h2 class=""section-label"">$(Esc $Label)</h2><textarea id=""$Id"" readonly rows=""9"">$(Esc $Text)</textarea>" +
    "<p class=""dg-actions""><button type=""button"" data-copy=""$Id"">Copy</button><a href=""$(Esc $wa)"" target=""_blank"" rel=""noopener"">Send to WhatsApp</a><a href=""$(Esc $tg)"" target=""_blank"" rel=""noopener"">Send to Telegram</a></p></section>"
}
$digestBody = New-Object System.Text.StringBuilder
if ($top.Count) {
  $waLines = @("*The African Street Journal* - $digestDay", '')
  foreach ($d in $top) { $waLines += "*$($d.country)*: $($d.headline)"; $waLines += $d.url; $waLines += '' }
  $waLines += "All 55 countries, every source named and linked: $BaseUrl/"
  # The same post as plain text, for the owner's iPhone Shortcut (fetch, copy, open
  # the channel): WhatsApp Channels have no posting API.
  $waTextDir = Join-Path $root 'digest'
  New-Item -ItemType Directory -Force -Path $waTextDir | Out-Null
  [IO.File]::WriteAllText((Join-Path $waTextDir 'whatsapp.txt'), (($waLines -join "`n").TrimEnd() + "`n"), (New-Object Text.UTF8Encoding($false)))
  [void]$digestBody.Append((New-DigestBlock 'dg-wa' 'WhatsApp - groups, Status, Channel' ($waLines -join "`n") $top[0].url))
  $fbLines = @("Today on The African Street Journal ($digestDay):", '')
  foreach ($d in $top) { $fbLines += "$($d.country) - $($d.headline)"; $fbLines += $d.url; $fbLines += '' }
  $fbLines += "All 55 countries, every source named and linked: $BaseUrl/"
  [void]$digestBody.Append((New-DigestBlock 'dg-fb' 'Facebook page or group' ($fbLines -join "`n") $top[0].url))
  $xText = "$($top[0].country): $($top[0].headline) $($top[0].url)"
  [void]$digestBody.Append("<section class=""dg""><h2 class=""section-label"">X - the lead story</h2><textarea id=""dg-x"" readonly rows=""3"">$(Esc $xText)</textarea><p class=""dg-actions""><button type=""button"" data-copy=""dg-x"">Copy</button><a href=""https://x.com/intent/post?text=$([Uri]::EscapeDataString($xText))"" target=""_blank"" rel=""noopener"">Post on X</a></p></section>")
}
[void]$digestBody.Append('<h2 class="section-label">By country - for country groups</h2>')
foreach ($c in ($pageCodes | Sort-Object { $info[$_].name })) {
  $cTop = @($digestPicks | Where-Object { $_.code -eq $c } | Select-Object -First 3)
  if (-not $cTop.Count) { continue }
  $cLines = @("*$($info[$c].name) - The African Street Journal*", '')
  foreach ($d in $cTop) { $cLines += $d.headline; $cLines += $d.url; $cLines += '' }
  $cLines += "More $($info[$c].name) news: $BaseUrl/$c/"
  [void]$digestBody.Append("<details><summary>$(Esc $info[$c].name)</summary>$(New-DigestBlock "dg-$c" "$($info[$c].name) - top $($cTop.Count)" ($cLines -join "`n") $cTop[0].url)</details>")
}
$digestHtml = @"
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex">
<title>Today's posts | The African Street Journal</title>
<meta name="theme-color" content="#131313">
<script>(function(){var t;try{t=localStorage.getItem('asj:theme')}catch(e){}if(t!=='light'&&t!=='dark')t='light';document.documentElement.setAttribute('data-theme',t);var m=document.querySelector('meta[name="theme-color"]');if(m&&t==='light')m.setAttribute('content','#f5f2eb')})()</script>
$headFont
<link rel="stylesheet" href="$BaseUrl/static-pages.css?v=231">
<link rel="icon" href="$BaseUrl/favicon.ico" sizes="32x32"><link rel="icon" href="$BaseUrl/icon.svg" type="image/svg+xml"><link rel="apple-touch-icon" href="$BaseUrl/apple-touch-icon.png">
<style>.dg{margin:0 0 26px}.dg textarea{width:100%;box-sizing:border-box;background:var(--c-181818);color:var(--c-ebe8e4);border:1px solid var(--c-2e2e2e);border-radius:6px;padding:12px;font:15px/1.5 system-ui,sans-serif;resize:vertical}
.dg-actions{display:flex;flex-wrap:wrap;gap:10px;margin:10px 0 0}.dg-actions a,.dg-actions button{font:600 15px system-ui,sans-serif;padding:9px 14px;border-radius:6px;border:1px solid var(--c-2e2e2e);background:var(--c-181818);color:var(--c-ebe8e4);text-decoration:none;cursor:pointer}
.dg-actions a:hover,.dg-actions button:hover{border-color:var(--c-66bb6a)}details{border-top:1px solid var(--c-1f1f1f);padding:10px 0}summary{cursor:pointer;font:600 16px system-ui,sans-serif}</style>
</head>
<body>
<div class="wrap page">
<div class="masthead"><a class="brand-lockup" href="$BaseUrl/"><em>The</em> African Street <b>Journal</b></a></div>
<h1>Today's posts</h1>
<p class="meta">Written by the desk with this edition ($digestDay). Copy one, or send it straight to WhatsApp or Telegram and pick the group, Status or channel. Not listed in search.</p>
$($digestBody.ToString())
</div>
<script>
document.addEventListener('click', function (e) {
  var b = e.target.closest('button[data-copy]'); if (!b) return;
  var t = document.getElementById(b.getAttribute('data-copy')); if (!t) return;
  var done = function () { var o = b.textContent; b.textContent = 'Copied'; setTimeout(function () { b.textContent = o; }, 1500); };
  if (navigator.clipboard && navigator.clipboard.writeText) { navigator.clipboard.writeText(t.value).then(done, function () { t.select(); document.execCommand('copy'); done(); }); }
  else { t.select(); document.execCommand('copy'); done(); }
});
</script>
</body>
</html>
"@
$digestDir = Join-Path $root 'digest'
New-Item -ItemType Directory -Force -Path $digestDir | Out-Null
Write-PageHtml (Join-Path $digestDir 'index.html') $digestHtml
Write-Host "[static] digest: $($top.Count) lead stories, posts for $(@($digestPicks | Select-Object -ExpandProperty code -Unique).Count) countries" -ForegroundColor DarkGray

# --- countries hub: the text-only edition ------------------------------------------
# The homepage is a canvas map: crawlers find no country links there, and on a small
# data bundle it is the heaviest page on the site. This plain-HTML page lists every
# country with its lead story (linked straight to the story page) and is the menu's
# "Text-only edition".
$hubList = New-Object System.Text.StringBuilder
$hubNames = New-Object System.Text.StringBuilder
foreach ($c in ($pageCodes | Sort-Object { $info[$_].name })) {
  $hubLead = ''
  $cs = @($byCountry.$c | Where-Object { Test-StoryIsRenderable $_ })
  $hubStory = '<span class="hub-story">No recent story</span>'
  if ($cs.Count) {
    $hubLead = [string]$cs[0].headline
    $hubHref = "$BaseUrl/$c/"
    $hubSlug = Get-StorySlug $cs[0].headline $cs[0].articleId
    if ($storyKept.ContainsKey("$c/$hubSlug")) { $hubHref = "$BaseUrl/$c/$hubSlug/" }
    $hubStory = "<a class=""hub-story"" href=""$hubHref"">$(Esc $hubLead)</a>"
  }
  [void]$hubNames.Append("<li><a href=""$BaseUrl/$c/"">$(Esc $info[$c].name)</a></li>")
  [void]$hubList.Append("<li><a class=""hub-country"" href=""$BaseUrl/$c/"">$(Esc $info[$c].name)</a>$hubStory</li>`n")
}
$hubHtml = @"
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="max-image-preview:large">
<title>News from all 55 African countries | The African Street Journal</title>
<meta name="description" content="Today's news from every African country, Algeria to Zimbabwe, with every source named and linked. One page per country, updated daily.">
<link rel="canonical" href="$BaseUrl/countries/">
<link rel="alternate" hreflang="en" href="$BaseUrl/countries/">
<link rel="alternate" type="application/rss+xml" title="The African Street Journal" href="$BaseUrl/feed.xml">
<meta property="og:type" content="website">
<meta property="og:site_name" content="The African Street Journal">
<meta property="og:title" content="News from all 55 African countries">
<meta property="og:url" content="$BaseUrl/countries/">
<meta property="og:image" content="$BaseUrl/og-image.png">
<meta name="twitter:card" content="summary_large_image">
<meta name="theme-color" content="#131313">
<script>(function(){var t;try{t=localStorage.getItem('asj:theme')}catch(e){}if(t!=='light'&&t!=='dark')t='light';document.documentElement.setAttribute('data-theme',t);var m=document.querySelector('meta[name="theme-color"]');if(m&&t==='light')m.setAttribute('content','#f5f2eb')})()</script>
<link rel="stylesheet" href="$BaseUrl/static-pages.css?v=231">
<link rel="icon" href="$BaseUrl/favicon.ico" sizes="32x32"><link rel="icon" href="$BaseUrl/icon.svg" type="image/svg+xml"><link rel="apple-touch-icon" href="$BaseUrl/apple-touch-icon.png">
$analytics
</head>
<body>
<div class="wrap page">
<div class="masthead"><a class="brand-lockup" href="$BaseUrl/"><em>The</em> African Street <b>Journal</b></a>$infoMenu$(LangMenu '' "$BaseUrl/countries/")</div>
<main id="main">
<h1>All 55 countries</h1>
<p class="hub-intro">Pick a country for all of its news, or read its top story here. This page is plain text with no maps or pictures, so it opens on a slow connection.</p>
<nav class="hub-names" aria-label="Countries, A to Z"><ul>$($hubNames.ToString())</ul></nav>
<ul class="country-hub">
$($hubList.ToString())</ul>
<p class="hub-note">Prefer a news reader app? Add <code>$BaseUrl/feed.xml</code> for every headline as it is published, or a single country's feed, such as Kenya's <code>$BaseUrl/ke/feed.xml</code>. <a href="$BaseUrl/about/#low-data">How this works</a></p>
</main>
$footerHtml
</div>
</body>
</html>
"@
$hubDir = Join-Path $root 'countries'
if (-not (Test-Path $hubDir)) { New-Item -ItemType Directory -Path $hubDir -Force | Out-Null }
Write-PageHtml (Join-Path $hubDir 'index.html') $hubHtml
$urls.Add("$BaseUrl/countries/")
# /markets/ is a committed page (markets/index.html), not built here; list it for search.
if (Test-Path (Join-Path $root 'markets\index.html')) { $urls.Add("$BaseUrl/markets/") }
# So is the daily map game (guess/index.html).
if (Test-Path (Join-Path $root 'guess\index.html')) { $urls.Add("$BaseUrl/guess/") }
# And the day's recording (listen/index.html), once there is one.
if ((Test-Path (Join-Path $root 'listen\index.html')) -and (Test-Path (Join-Path $root 'data\podcast.json'))) { $urls.Add("$BaseUrl/listen/") }

# --- RSS feed and Google News sitemap ------------------------------------------
function XmlEsc([string]$t) { if ($null -eq $t) { return '' }; return [Security.SecurityElement]::Escape($t) }
$sortedFeed = @($feedItems | Sort-Object { try { [datetime]::Parse([string]$_.published, [Globalization.CultureInfo]::InvariantCulture).ToUniversalTime() } catch { [datetime]::MinValue } } -Descending)
# One RSS document, newest first, at most 100 items: the site feed, and one per country
# (/ke/feed.xml) so a reader or an aggregator can follow just Kenya. Items are taken
# untyped and enumerated through the pipeline (see Test-NewsClusterNamesCountry: a
# Generic.List bound to [object[]] throws on PowerShell 7.4).
function New-RssFeed([string]$Title, [string]$Link, [string]$Self, [string]$Description, $Items) {
  $sb = New-Object System.Text.StringBuilder
  [void]$sb.AppendLine('<?xml version="1.0" encoding="UTF-8"?>')
  # Feed readers ignore this; a browser that opens the feed shows a readable page
  # (feed.xsl) instead of one run-on block of titles, links and dates.
  [void]$sb.AppendLine('<?xml-stylesheet type="text/xsl" href="/feed.xsl"?>')
  # media:content and enclosure carry each story's image, so readers and aggregators
  # (Feedly, Inoreader, Flipboard, Telegram RSS bots) show a picture, not a bare line.
  [void]$sb.AppendLine('<rss version="2.0" xmlns:atom="http://www.w3.org/2005/Atom" xmlns:media="http://search.yahoo.com/mrss/"><channel>')
  [void]$sb.AppendLine("<title>$(XmlEsc $Title)</title><link>$(XmlEsc $Link)</link><description>$(XmlEsc $Description)</description><language>en</language>")
  [void]$sb.AppendLine("<atom:link href=""$(XmlEsc $Self)"" rel=""self"" type=""application/rss+xml""/>")
  foreach ($fi in @($Items | ForEach-Object { $_ } | Select-Object -First 100)) {
    $pd = $null
    try { $pd = [datetime]::Parse([string]$fi.published, [Globalization.CultureInfo]::InvariantCulture).ToUniversalTime() } catch { }
    [void]$sb.Append("<item><title>$(XmlEsc $fi.title)</title><link>$(XmlEsc $fi.link)</link><guid isPermaLink=""true"">$(XmlEsc $fi.link)</guid><category>$(XmlEsc $fi.country)</category><description>$(XmlEsc $fi.dek)</description>")
    if ($pd) { [void]$sb.Append("<pubDate>$($pd.ToString('r', [Globalization.CultureInfo]::InvariantCulture))</pubDate>") }
    if ($fi.image) {
      [void]$sb.Append("<enclosure url=""$(XmlEsc $fi.image)"" length=""$([long]$fi.imageBytes)"" type=""image/jpeg""/><media:content url=""$(XmlEsc $fi.image)"" medium=""image"" type=""image/jpeg"" width=""$($fi.imageW)"" height=""$($fi.imageH)""/>")
    }
    [void]$sb.AppendLine('</item>')
  }
  [void]$sb.AppendLine('</channel></rss>')
  return $sb.ToString()
}
$news = New-Object System.Text.StringBuilder
[void]$news.AppendLine('<?xml version="1.0" encoding="UTF-8"?>')
[void]$news.AppendLine('<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:news="http://www.google.com/schemas/sitemap-news/0.9">')
$newsCut = (Get-Date).ToUniversalTime().AddDays(-2)
$newsCount = 0
foreach ($fi in $sortedFeed) {
  $newsCount++
  $pd = $null
  try { $pd = [datetime]::Parse([string]$fi.published, [Globalization.CultureInfo]::InvariantCulture).ToUniversalTime() } catch { }
  # Google News sitemaps list only articles from the last two days.
  if ($pd -and $pd -ge $newsCut -and $newsCount -le 1000) {
    [void]$news.AppendLine("  <url><loc>$(XmlEsc $fi.link)</loc><news:news><news:publication><news:name>The African Street Journal</news:name><news:language>en</news:language></news:publication><news:publication_date>$($pd.ToString('yyyy-MM-ddTHH:mm:ssZ'))</news:publication_date><news:title>$(XmlEsc $fi.title)</news:title></news:news></url>")
  }
}
[void]$news.AppendLine('</urlset>')
$siteFeed = New-RssFeed 'The African Street Journal' "$BaseUrl/" "$BaseUrl/feed.xml" 'Daily news from all 55 African countries, every source cited.' $sortedFeed
[IO.File]::WriteAllText((Join-Path $root 'feed.xml'), $siteFeed, (New-Object Text.UTF8Encoding($false)))
[IO.File]::WriteAllText((Join-Path $root 'news-sitemap.xml'), $news.ToString(), (New-Object Text.UTF8Encoding($false)))
# Every country with a page gets a feed, so the link its page advertises always resolves.
$countryFeeds = 0
foreach ($c in $pageCodes) {
  $cName = [string]$info[$c].name
  $cItems = @($sortedFeed | Where-Object { $_.code -eq $c })
  $cFeed = New-RssFeed "$cName - The African Street Journal" "$BaseUrl/$c/" "$BaseUrl/$c/feed.xml" "Daily news from $cName, every source cited." $cItems
  [IO.File]::WriteAllText((Join-Path (Join-Path $root $c) 'feed.xml'), $cFeed, (New-Object Text.UTF8Encoding($false)))
  $countryFeeds++
}
Write-Host "[static] feed.xml and $countryFeeds country feeds"

# --- sitemap ----------------------------------------------------------------
$today = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd')
$sm = New-Object System.Text.StringBuilder
[void]$sm.AppendLine('<?xml version="1.0" encoding="UTF-8"?>')
[void]$sm.AppendLine('<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:image="http://www.google.com/schemas/sitemap-image/1.1">')
# A story's own share image is listed with its page, so Google Images and Discover can
# find it. The country cards are shared by every story and are left out.
$pageImage = @{}
foreach ($fi in $feedItems) { if ($fi.shareImage) { $pageImage[$fi.link] = $fi.shareImage } }
# A page that reads as it did keeps the date it had. Privacy and Terms used to say "changed
# today" every day, and a search engine stops believing dates that are not true.
$smPath = Join-Path $root 'sitemap.xml'
$datedBefore = @{}
if (Test-Path $smPath) { foreach ($m in [regex]::Matches([IO.File]::ReadAllText($smPath, [Text.Encoding]::UTF8), '<loc>([^<]+)</loc><lastmod>(\d{4}-\d\d-\d\d)</lastmod>')) { $datedBefore[$m.Groups[1].Value] = $m.Groups[2].Value } }
$rootKey = ([string](Resolve-Path $root)).Replace('\', '/').TrimEnd('/')
$sameDate = 0
foreach ($u in $urls) {
  $im = if ($pageImage.ContainsKey($u)) { "<image:image><image:loc>$($pageImage[$u])</image:loc></image:image>" } else { '' }
  $day = $today
  if ($datedBefore[$u] -and $script:PAGE_SAME["$rootKey$($u.Substring($BaseUrl.Length))index.html".ToLowerInvariant()]) { $day = $datedBefore[$u]; $sameDate++ }
  [void]$sm.AppendLine("  <url><loc>$u</loc><lastmod>$day</lastmod>$im</url>")
}
Write-Host "[static] sitemap: $sameDate of $($urls.Count) of today's pages read as before and keep their date" -ForegroundColor DarkGray
# Earlier story pages (kept for -StoryDays): they do not change once published.
foreach ($e in $earlierUrls) {
  $lm = if ($e.lastmod) { "<lastmod>$($e.lastmod)</lastmod>" } else { '' }
  $im = if ($e.image) { "<image:image><image:loc>$($e.image)</image:loc></image:image>" } else { '' }
  [void]$sm.AppendLine("  <url><loc>$($e.url)</loc>$lm$im</url>")
}
[void]$sm.AppendLine('</urlset>')
[IO.File]::WriteAllText((Join-Path $root 'sitemap.xml'), $sm.ToString(), (New-Object Text.UTF8Encoding($false)))

# --- shared stylesheet -------------------------------------------------------
# Inlined into every page this was ~4 KB x 290 pages of identical bytes, none of it
# cacheable across the set. One file is one request that every other page then gets
# from cache.
[IO.File]::WriteAllText((Join-Path $root 'static-pages.css'), $css, (New-Object Text.UTF8Encoding($false)))

# --- robots -----------------------------------------------------------------
# 4 Dec 2026: the desk's notes, scripts and tools are in the public repo, but they are not
# news; keep them out of search results under the paper's name.
$robots = "User-agent: *`nAllow: /`nDisallow: /scripts/`nDisallow: /tools/`nDisallow: /docs/`nDisallow: /review-sheets/`nDisallow: /*.md`$`n`nSitemap: $BaseUrl/sitemap.xml`nSitemap: $BaseUrl/news-sitemap.xml`n$((@($langEditions | ForEach-Object { "Sitemap: $BaseUrl/$($_.seg)/sitemap.xml`nSitemap: $BaseUrl/$($_.seg)/news-sitemap.xml`n" })) -join '')"
[IO.File]::WriteAllText((Join-Path $root 'robots.txt'), $robots, (New-Object Text.UTF8Encoding($false)))

Write-Host "[static] built $built country pages, sitemap with $($urls.Count + $earlierUrls.Count) URLs, robots.txt" -ForegroundColor Green
Write-Host "[static] base URL: $BaseUrl" -ForegroundColor DarkGray

# Today's top stories in the front page's own HTML, from the pages just written
# (build-home-front.ps1). A failure there never stops the edition.
try { & (Join-Path $PSScriptRoot 'build-home-front.ps1') } catch { Write-Host "[front] skipped: $($_.Exception.Message)" -ForegroundColor Yellow }
