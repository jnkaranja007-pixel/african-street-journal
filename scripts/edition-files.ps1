#Requires -Version 5.1
<#
.SYNOPSIS
  What an edition is made of, and how it is staged for a commit.
.DESCRIPTION
  Shared by publish-edition.ps1 (the daily run) and go-live.ps1 (a run by hand). The
  by-hand script had its own, older list: it left out data/briefs-full.js, the story
  pages and the feeds, so an edition published by hand would have had headlines with no
  story behind them. One list now serves both. Run from the repository root.
#>

# Everything the desk publishes, in one place. Country directories are staged with
# --all so new story pages AND the seven-day sweep's deletions are both recorded.
$script:EDITION_PATHS = @(
  'data/briefs.js','data/briefs-full.js','data/briefs-state.json','data/archive','data/earlier','data/search','data/ask-archive.json','topics','digest',
  'sitemap.xml','news-sitemap.xml','feed.xml','robots.txt','static-pages.css','404.html',
  'about','privacy','terms','contact','corrections','methods','prize','email','countries','data/fx-history.json',
  # Each story's own photo, and the ones shown lately (find-story-photos.ps1, Dec 2026).
  'data/story-photos.json','data/story-photos-used.json',
  # The week-ahead page (Dec 2026) was built every run but never published until it was
  # listed here: every page linked to a 404.
  'week-ahead',
  # Exchange rates, planting months, public holidays and elections, rebuilt from the day's data (Dec 2026).
  'rates','farming','holidays','elections',
  # The front page's top-story blocks (build-home-front.ps1, 4 Dec 2026). Only those two
  # blocks change; a hand edit elsewhere in index.html merges on the rebase.
  'index.html'
)

function Add-EditionFiles {
  # Only paths that exist. `git add a b missing` is not "add a and b": git refuses the
  # whole command on one unmatched pathspec and stages NOTHING, which the next line
  # reads as "no story changes" and exits 0. A page retired from the generator would
  # have silently stopped every future edition from publishing.
  $present = @($script:EDITION_PATHS | Where-Object { Test-Path $_ })
  $absent  = @($script:EDITION_PATHS | Where-Object { -not (Test-Path $_) })
  if ($absent.Count) { Write-Host "[publish] not present this run, skipped: $($absent -join ', ')" }
  if ($present.Count) { git add --all -- @present }
  # Language editions (fr/, the "path" of data/i18n/fr.json) are published by their own
  # workflow. The folder is the file's path, not its name: so/ is Somalia, Somali is soomaali/.
  $langDirs = @{}
  foreach ($lf in @(Get-ChildItem -Path 'data/i18n' -Filter '*.json' -ErrorAction SilentlyContinue)) {
    $seg = $lf.BaseName
    try { $lp = [string](([IO.File]::ReadAllText($lf.FullName, [Text.Encoding]::UTF8) | ConvertFrom-Json).path); if ($lp) { $seg = $lp } } catch {}
    $langDirs[$seg] = $true
  }
  Get-ChildItem -Directory | Where-Object { $_.Name -match '^[a-z]{2}$' -and -not $langDirs.ContainsKey($_.Name) } |
    ForEach-Object { git add --all -- "$($_.Name)" }
}
