#Requires -Version 5.1
# A story's headline is corrected, so its address changes. One run of build-lang-pages.ps1
# must write the page at the new address and send the old one there. Until 29 Dec 2026 the
# old page, wrong headline and all, stayed up beside it until the next night's run.
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$root = Join-Path ([IO.Path]::GetTempPath()) "asj-moved-$([guid]::NewGuid().ToString('N'))"
$utf8 = New-Object Text.UTF8Encoding($false)
function Set-Text([string]$Path, [string]$Text) {
  $full = Join-Path $root $Path
  [void](New-Item -ItemType Directory -Force (Split-Path $full))
  [IO.File]::WriteAllText($full, $Text, $utf8)
}
function Get-Text([string]$Path) { return [IO.File]::ReadAllText((Join-Path $root $Path), [Text.Encoding]::UTF8) }
try {
  [void](New-Item -ItemType Directory -Force (Join-Path $root 'data'))
  Copy-Item (Join-Path $repo 'scripts') $root -Recurse
  Copy-Item (Join-Path $repo 'data/i18n') (Join-Path $root 'data') -Recurse
  Copy-Item (Join-Path $repo 'data/*.json') (Join-Path $root 'data') -Exclude 'briefs-*', 'pages-*', 'ask-archive.json', 'wsj-withdrawn.json', 'fx-history.json'   # no rates: the 100 money and farming pages are skipped, with a warning
  foreach ($file in 'social-config.js', 'app-core.js', 'country-facts.js') { Copy-Item (Join-Path $repo "data/$file") (Join-Path $root 'data') }
  Copy-Item (Join-Path $repo 'app.js') $root
  . (Join-Path $PSScriptRoot 'story-shape.ps1')

  $site = 'https://africanstreetjournal.com'
  $now = [DateTimeOffset]::UtcNow.AddHours(-6).ToString('yyyy-MM-ddTHH:mm:ssZ')
  $body = @('Parliament passed the water bill on Monday after a long debate in Nairobi.', 'The bill gives counties a larger share of the money for wells and pipes.', 'It now goes to the president, who has two weeks to sign it.')
  function New-Story([string]$Id, [string]$Headline) {
    return [ordered]@{ articleId = $Id; headline = $Headline; dek = 'Counties would get a larger share of the money.'; topic = 'Politics'; published = $now
      sources = @([ordered]@{ name = 'Example Paper'; url = 'https://example.com/a' }); selectionScore = 9.0; paragraphs = $body; body = ($body -join "`n`n"); why = 'Counties that dig wells would have more to spend.' }
  }
  $moved = 'aaaaaa11111111111111'; $still = 'bbbbbb22222222222222'
  $new = New-Story $moved 'Kenya passed its water bill in May'
  $same = New-Story $still 'Kenya opens a new bridge'
  $oldSlug = Get-StorySlug 'Kenya passes its water bill' $moved
  $newSlug = Get-StorySlug $new.headline $moved
  $sameSlug = Get-StorySlug $same.headline $still
  Set-Text 'data/briefs-state.json' (ConvertTo-Json ([ordered]@{ byCountry = [ordered]@{ ke = @($new, $same) } }) -Depth 8)
  $swahili = [ordered]@{ code = 'ke'; headline = 'Kenya ilipitisha mswada wa maji mwezi Mei'; dek = 'Kaunti zingepata sehemu kubwa ya fedha.'; why = 'Kaunti zinazochimba visima zingekuwa na fedha zaidi.'
    paragraphs = @('Bunge lilipitisha mswada wa maji Jumatatu baada ya mjadala mrefu Nairobi.', 'Mswada unazipa kaunti sehemu kubwa ya fedha za visima na mabomba.', 'Sasa unakwenda kwa rais, ambaye ana wiki mbili za kuutia saini.') }
  $swahili2 = [ordered]@{ code = 'ke'; headline = 'Kenya yafungua daraja jipya'; dek = $swahili.dek; why = $swahili.why; paragraphs = $swahili.paragraphs }
  Set-Text 'data/briefs-sw.json' (ConvertTo-Json ([ordered]@{ generated = $now; stories = [ordered]@{ $moved = $swahili; $still = $swahili2 } }) -Depth 8)
  $page = "<!doctype html>`n<html lang=""{0}"">`n<head>`n<meta name=""asj-story"" content=""{1}"">`n<meta name=""asj-published"" content=""$now"">`n</head>`n<body>`n<h1>{2}</h1>`n<p class=""dek"">x</p>`n<p>One.</p>`n</body>`n</html>`n"
  Set-Text "ke/$oldSlug/index.html" "<!doctype html>`n<html lang=""en"">`n<head>`n<meta http-equiv=""refresh"" content=""0; url=$site/ke/$newSlug/"">`n</head>`n</html>`n"
  Set-Text "ke/$newSlug/index.html" ($page -f 'en', $moved, $new.headline)
  Set-Text "ke/$sameSlug/index.html" ($page -f 'en', $still, $same.headline)
  Set-Text "sw/ke/$oldSlug/index.html" ($page -f 'sw', $moved, 'Kenya yapitisha mswada wa maji')
  Set-Text 'data/pages-sw.json' (ConvertTo-Json ([ordered]@{ generated = $now; pages = @([ordered]@{ code = 'ke'; slug = $oldSlug; id = $moved; headline = 'Kenya yapitisha mswada wa maji'; dek = 'x'; topic = 'Politics'; published = $now; frontRank = $null; frontRankOn = ''; score = 9.0 }) }) -Depth 4)

  # An older page, no longer in the store, whose picture still says "File photo".
  $figure = '<figure class="photo"><img src="https://upload.wikimedia.org/a/960px-b.jpg" width="960" height="640" alt="Nairobi"><figcaption>{0}</figcaption></figure>'
  $older = "<!doctype html>`n<html>`n<head>`n<meta name=""asj-story"" content=""cccccc33333333333333"">`n</head>`n<body>`n<header class=""story-head""><h1>x</h1></header>`n<p>One.</p>`n{0}`n</body>`n</html>`n"
  Set-Text 'ke/older-story-cccccc/index.html' ($older -f ($figure -f 'Nairobi, 2019. Photo: <a href="#">Someone</a>, CC BY 4.0, via Wikimedia Commons'))
  Set-Text 'sw/ke/older-story-cccccc/index.html' ($older -f ($figure -f ('<span class="photo-kind">Picha ya kumbukumbu</span> <bdi><a href="#">Someone</a>, CC BY 4.0</bdi> &middot; Wikimedia Commons')))

  $engine = (Get-Process -Id $PID).Path
  $log = @(& $engine -NoProfile -ExecutionPolicy Bypass -File (Join-Path $root 'scripts/build-lang-pages.ps1') -Lang sw)
  if ($LASTEXITCODE -ne 0) { throw "the build failed: $(($log | Select-Object -Last 5) -join ' / ')" }

  if (-not (Get-Text "sw/ke/$newSlug/index.html").Contains($swahili.headline)) { throw 'no page at the new address' }
  $old = Get-Text "sw/ke/$oldSlug/index.html"
  if (-not $old.Contains("url=$site/sw/ke/$newSlug/")) { throw 'the old address still shows the old story after one run' }
  $listed = @((Get-Text 'data/pages-sw.json' | ConvertFrom-Json).pages | ForEach-Object { $_.slug })
  if ($listed -contains $oldSlug -or $listed -notcontains $newSlug -or $listed -notcontains $sameSlug) { throw "the page list holds: $($listed -join ', ')" }
  if ((Get-Text 'sw/sitemap.xml').Contains($oldSlug)) { throw 'the old address is in the sitemap' }
  if ((Get-Text 'sw/ke/index.html').Contains($oldSlug)) { throw 'the country page links to the old address' }
  if ((Get-Text "sw/ke/$sameSlug/index.html").Contains('http-equiv="refresh"')) { throw 'a story that did not move was sent elsewhere' }
  $cap = [regex]::Match((Get-Text 'sw/ke/older-story-cccccc/index.html'), '<figcaption>(.*?)</figcaption>').Groups[1].Value
  if ($cap -ne '2019 &middot; <bdi><a href="#">Someone</a>, CC BY 4.0</bdi> &middot; Wikimedia Commons') { throw "an older page's caption: $cap" }
  Write-Host '[lang-moved] OK - a corrected headline moves its translated page in one run' -ForegroundColor Green
} finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
$global:LASTEXITCODE = 0
exit 0
