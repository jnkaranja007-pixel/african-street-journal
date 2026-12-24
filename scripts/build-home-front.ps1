<#
.SYNOPSIS
  Write today's top stories into the front page's own HTML (index.html).

.DESCRIPTION
  Added 4 Dec 2026. The landing page drew its headlines with JavaScript only: on a 2G or
  3G connection a reader saw the paper's name and the population counter until about
  250 KB of script had arrived, and a search engine saw no headline on the home page at
  all. This writes the same stories the app leads with into the two front-page blocks
  (#home-front-side beside the map on wide screens, #home-front-top under it on phones):
  the same six sliding stories in both, as plain links to each story's own page. app.js repaints both blocks in place once it
  runs; until then a tap opens the story's page.

  The order copies app.js renderHomeFront/topStories and storyLensRank('general'): the
  desk's front-page picks (frontRank on the edition day) first, then the editorial
  score, stories from before the edition last, one story per country, six stories.

  Run by build-static-pages.ps1 after the story pages exist. Writes index.html only
  when the blocks change. Never commit an index.html built on a local machine.
#>
param(
  [int]$Slides = 6
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'story-shape.ps1')   # Get-IsoDay, Get-StorySlug, Import-PublishedEdition, Test-StoryIsRenderable
$inv = [Globalization.CultureInfo]::InvariantCulture

function Esc($s) {
  if ($null -eq $s) { return '' }
  ([string]$s).Replace('&','&amp;').Replace('<','&lt;').Replace('>','&gt;').Replace('"','&quot;')
}

$homePath = Join-Path $root 'index.html'
if (-not (Test-Path $homePath)) { Write-Host '[front] no index.html'; exit 0 }
$edition = Import-PublishedEdition $root
if (-not $edition) { Write-Host '[front] cannot read the published edition'; exit 0 }

# Country names, from the same table app.js shows (see build-static-pages.ps1).
$appJs = [IO.File]::ReadAllText((Join-Path $root 'app.js'))
$names = @{}
$q = "(?m)^\s{2}([a-z]{2}):\s*\{\s*name:\s*(['""])(.*?)\2,\s*region:"
foreach ($m in [regex]::Matches($appJs, $q)) { $names[$m.Groups[1].Value] = $m.Groups[3].Value }

# The edition day, as app.js latestBriefDate(): the newest country date or the run stamp.
$days = New-Object System.Collections.Generic.List[string]
if ($edition.dates) { foreach ($p in $edition.dates.PSObject.Properties) { $d = Get-IsoDay $p.Value; if ($d) { $days.Add($d) } } }
$g = Get-IsoDay $edition.generated; if ($g) { $days.Add($g) }
$editionDay = ''
if ($days.Count) { $editionDay = @($days | Sort-Object)[-1] }
$editionDate = $null
if ($editionDay) { $editionDate = [datetime]::ParseExact($editionDay, 'yyyy-MM-dd', $inv) }

$cand = New-Object System.Collections.Generic.List[object]
foreach ($prop in $edition.byCountry.PSObject.Properties) {
  $code = $prop.Name
  if (-not $names.ContainsKey($code)) { continue }
  $rank = -1
  foreach ($b in @($prop.Value)) {
    $rank++
    if (-not $b -or -not $b.headline -or -not (Test-StoryIsRenderable $b)) { continue }
    $slug = Get-StorySlug $b.headline $b.articleId
    if (-not (Test-Path (Join-Path (Join-Path (Join-Path $root $code) $slug) 'index.html'))) { continue }
    $front = 0; [void][int]::TryParse([string]$b.frontRank, [ref]$front)
    $ed = 0.0; [void][double]::TryParse([string]$b.editorialScore, [Globalization.NumberStyles]::Float, $inv, [ref]$ed)
    $score = if ($front -gt 0 -and $editionDay -and (Get-IsoDay $b.frontRankOn) -eq $editionDay) { 200.0 - $front }
             elseif ($ed -gt 0) { [Math]::Max(0.0, [Math]::Min(100.0, $ed * 4.0)) }
             else { [Math]::Max(20.0, 45.0 - $rank * 6.0) }
    $day = Get-IsoDay $b.published
    if (-not $day -and $edition.dates -and $edition.dates.PSObject.Properties[$code]) { $day = Get-IsoDay $edition.dates.$code }
    $stale = $false
    if ($editionDate -and $day) { $stale = (($editionDate - [datetime]::ParseExact($day, 'yyyy-MM-dd', $inv)).TotalDays -gt 1) }
    $cand.Add([pscustomobject]@{ code = $code; slug = $slug; b = $b; rank = $rank; score = $score; stale = $stale; country = $names[$code] })
  }
}
$sorted = @($cand | Sort-Object -Property @{ Expression = { $_.stale }; Ascending = $true },
                                          @{ Expression = { $_.score }; Descending = $true },
                                          @{ Expression = { $_.rank }; Ascending = $true },
                                          @{ Expression = { $_.country }; Ascending = $true })
$seen = @{}
$top = New-Object System.Collections.Generic.List[object]
foreach ($c in $sorted) {
  if ($seen.ContainsKey($c.code)) { continue }
  $seen[$c.code] = $true
  $top.Add($c)
  if ($top.Count -ge $Slides) { break }
}
if (-not $top.Count) { Write-Host '[front] no stories; index.html left as it is'; exit 0 }

function Get-HomeStory($it, [bool]$lead, [string]$label, [bool]$withDek) {
  $b = $it.b
  $topic = [string]$b.topic; if ($topic -eq 'News') { $topic = '' }
  $src = ''; $s0 = @($b.sources | Where-Object { $_ })[0]; if ($s0 -and $s0.name) { $src = [string]$s0.name }
  $kick = ''
  if ($label) { $kick += "<span class=""home-front-kicker-label"">$(Esc $label)</span>" }
  $kick += "<span>$(Esc $it.country)</span>"
  if ($topic) { $kick += "<span>$(Esc $topic)</span>" }
  if ($src) { $kick += "<span class=""home-story-src"">$(Esc $src)</span>" }
  $dek = ''
  if ($withDek) {
    $dt = [string]$b.dek
    if (-not $dt) { $dt = [string](@($b.paragraphs | Where-Object { $_ })[0]) }
    if ($dt) { $dek = "<span class=""home-story-dek"">$(Esc $dt)</span>" }
  }
  $cls = if ($lead) { 'home-story home-story--lead' } else { 'home-story' }
  return "<a class=""$cls"" href=""/$($it.code)/$($it.slug)/""><span class=""home-story-kicker"">$kick</span><span class=""home-story-title"">$(Esc $b.headline)</span>$dek</a>"
}

$label = if ($top.Count -gt 1) { 'Top stories' } else { 'Top story' }
$slideHtml = (@($top | ForEach-Object { Get-HomeStory $_ $true $label $false }) -join '')
$dots = ''
if ($top.Count -gt 1) { $dots = '<div class="hf-dots" aria-hidden="true">' + ((0..($top.Count - 1) | ForEach-Object { if ($_ -eq 0) { '<i class="on"></i>' } else { '<i></i>' } }) -join '') + '</div>' }
$topHtml = "<section class=""home-front home-front--top"" id=""home-front-top"" aria-label=""Top stories""><div class=""hf-track"">$slideHtml</div>$dots</section>"
$sideSlides = (@($top | ForEach-Object { Get-HomeStory $_ $true $label $true }) -join '')
# The empty row keeps the card's height steady until app.js draws the two arrows in it.
$sideHtml = "<section class=""home-front home-front--side"" id=""home-front-side"" aria-label=""Today's top stories""><div class=""hf-track"">$sideSlides</div>$dots" +
  $(if ($top.Count -gt 1) { '<div class="hf-arrows" aria-hidden="true"></div>' } else { '' }) + '</section>'

$html = [IO.File]::ReadAllText($homePath, [Text.Encoding]::UTF8)
$reSide = [regex]'(?s)<section class="home-front home-front--side" id="home-front-side"[^>]*>.*?</section>'
$reTop = [regex]'(?s)<section class="home-front home-front--top" id="home-front-top"[^>]*>.*?</section>'
if (-not $reSide.IsMatch($html) -or -not $reTop.IsMatch($html)) { Write-Host '[front] front-page blocks not found in index.html; left as it is'; exit 0 }
$new = $reSide.Replace($html, { param($m) $sideHtml }, 1)
$new = $reTop.Replace($new, { param($m) $topHtml }, 1)
if ($new -ceq $html) { Write-Host "[front] index.html already carries today's $($top.Count) top stories"; exit 0 }
[IO.File]::WriteAllText($homePath, $new, (New-Object Text.UTF8Encoding($false)))
Write-Host "[front] index.html: $($top.Count) top stories written ($(@($top | ForEach-Object { $_.code }) -join ', '))"
