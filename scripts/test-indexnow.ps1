#Requires -Version 5.1
# Which stories the search engines are told about, and in what order (submit-indexnow.ps1).
# No network: only the two functions that choose are run.
$ErrorActionPreference = 'Stop'
$failed = 0; $checks = 0
function Test-That([string]$What, [bool]$Ok) { $script:checks++; if (-not $Ok) { $script:failed++; Write-Host "FAIL $What" -ForegroundColor Red } }
. (Join-Path $PSScriptRoot 'submit-indexnow.ps1')

$dir = Join-Path ([IO.Path]::GetTempPath()) ('asj-indexnow-test-' + [guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $dir)
try {
  $now = [datetime]::UtcNow
  $rows = foreach ($r in @('ng/third-story-cccccc', 1), @('ng/second-story-bbbbbb', 2), @('ng/first-story-aaaaaa', 3), @('er/only-story-dddddd', 5), @('ke/lead-eeeeee', 6), @('ke/yesterday-ffffff', 20), @('ke/last-week-111111', 170)) {
    "<url><loc>https://africanstreetjournal.com/$($r[0])/</loc><news:news><news:publication_date>$($now.AddHours(-$r[1]).ToString('yyyy-MM-ddTHH:mm:ssZ'))</news:publication_date></news:news></url>"
  }
  $file = Join-Path $dir 'news-sitemap.xml'
  [IO.File]::WriteAllText($file, "<?xml version=""1.0"" encoding=""UTF-8""?><urlset xmlns=""http://www.sitemaps.org/schemas/sitemap/0.9"" xmlns:news=""http://www.google.com/schemas/sitemap-news/0.9"">$($rows -join '')</urlset>")
  $urls = @(Get-NewsUrls $file $now.AddHours(-48))
  Test-That 'last week''s story is left out' ($urls.Count -eq 6 -and -not ($urls -match '111111'))
  Test-That 'a language without a list is no error' (@(Get-NewsUrls (Join-Path $dir 'none.xml') $now).Count -eq 0)

  $story = { param($id, $rank, $score) [pscustomobject]@{ articleId = "$id" + '9876543210'; countryRank = $rank; selectionScore = $score } }
  $state = [pscustomobject]@{ byCountry = [pscustomobject]@{
      ng = @((& $story 'aaaaaa' 1 30.5), (& $story 'bbbbbb' 2 29), (& $story 'cccccc' 3 28))
      ke = @((& $story 'eeeeee' 1 40)); er = @((& $story 'dddddd' 1 9.5)) } }
  $best = @(Select-BestFirst $urls $state | ForEach-Object { ([regex]::Match($_, '([0-9a-f]{6})/$')).Groups[1].Value })
  Test-That 'every country''s first story goes before any second one, then the higher score' (($best -join ' ') -ceq 'eeeeee aaaaaa dddddd bbbbbb cccccc ffffff')
  Test-That 'a story that has left the edition goes last, and none is lost' ($best[-1] -eq 'ffffff' -and $best.Count -eq $urls.Count)
} finally { Remove-Item -LiteralPath $dir -Recurse -Force -Confirm:$false -ErrorAction SilentlyContinue }
if ($failed) { Write-Host "[test-indexnow] $failed of $checks checks failed." -ForegroundColor Red; exit 1 }
Write-Host "[test-indexnow] $checks checks passed." -ForegroundColor Green
exit 0
