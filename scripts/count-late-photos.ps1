#Requires -Version 5.1
<#
.SYNOPSIS
  How many of today's stories have a photo that their country's page does not show yet.
.DESCRIPTION
  The app reads data/story-photos.json; the story pages carry their own copy of the picture.
  Photos added after the edition's run (photo-library.yml, or by hand) are in the first and
  not in the second until the pages are built again. This says how many, as a number.
.USAGE
  if (./scripts/count-late-photos.ps1) { ./scripts/build-static-pages.ps1 }
#>
param([string]$Root = '')
$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Split-Path $PSScriptRoot -Parent }
$utf8 = New-Object Text.UTF8Encoding($false)
$photos = [IO.File]::ReadAllText((Join-Path $Root 'data/story-photos.json'), $utf8) | ConvertFrom-Json
$state = [IO.File]::ReadAllText((Join-Path $Root 'data/briefs-state.json'), $utf8) | ConvertFrom-Json
$late = 0
foreach ($c in $state.byCountry.PSObject.Properties) {
  $path = Join-Path (Join-Path $Root $c.Name) 'index.html'
  $page = if (Test-Path $path) { [IO.File]::ReadAllText($path, $utf8) } else { '' }
  foreach ($b in $c.Value) {
    if (-not $b.articleId) { continue }
    $p = $photos.PSObject.Properties[[string]$b.articleId]
    if ($p -and -not $page.Contains(([string]$p.Value.url -replace '/960px-.*$', '/'))) { $late++ }
  }
}
return $late
