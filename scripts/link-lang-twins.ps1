#Requires -Version 5.1
<#
.SYNOPSIS
  Names each English story's translated twins with hreflang, right after the language run.
.DESCRIPTION
  build-static-pages.ps1 writes a story page's hreflang links from data/pages-<lang>.json,
  but the desk builds the pages before the language run translates that edition. So the
  newest edition's English pages never named their French, Portuguese, Swahili or Arabic
  twins until the next desk run (30 Nov 2026: 215 of 424 French twins unlinked). Search
  engines ignore a one-way hreflang, and the page's "read it in Swahili" line had to ask
  the server with a HEAD request, a 404 in the console for most stories.

  This adds the missing <link rel="alternate" hreflang="xx"> lines to English story pages,
  just above the x-default line, and touches nothing else. The desk's next build writes
  the same links itself. No model call.
#>
param([string]$BaseUrl = 'https://africanstreetjournal.com')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent

$want = @{}   # "ke/slug" -> list of link lines
foreach ($f in @(Get-ChildItem -Path (Join-Path $root 'data\i18n') -Filter '*.json' | Sort-Object Name)) {
  $code = $f.BaseName
  $seg = $code
  try { $j = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8) | ConvertFrom-Json; if ($j.path) { $seg = [string]$j.path } } catch { continue }
  $list = Join-Path $root "data\pages-$code.json"
  if (-not (Test-Path $list)) { continue }
  foreach ($p in @(([IO.File]::ReadAllText($list, [Text.Encoding]::UTF8) | ConvertFrom-Json).pages)) {
    $key = "$($p.code)/$($p.slug)"
    if ($key -notmatch '^[a-z]{2}/[a-z0-9-]+$') { continue }
    # Only a twin that is really out: its page exists in this checkout.
    if (-not (Test-Path (Join-Path $root "$seg/$key/index.html"))) { continue }
    if (-not $want.ContainsKey($key)) { $want[$key] = New-Object System.Collections.Generic.List[object] }
    $want[$key].Add([pscustomobject]@{ code = $code; line = "<link rel=""alternate"" hreflang=""$code"" href=""$BaseUrl/$seg/$key/"">" })
  }
}

$patched = 0; $links = 0
foreach ($key in $want.Keys) {
  $page = Join-Path $root "$key/index.html"
  if (-not (Test-Path $page)) { continue }
  $html = [IO.File]::ReadAllText($page, [Text.Encoding]::UTF8)
  $m = [regex]::Match($html, '<link rel="alternate" hreflang="x-default"[^>]*>(\r?\n)?')
  if (-not $m.Success) { continue }
  $nl = if ($m.Groups[1].Value) { $m.Groups[1].Value } else { "`n" }
  $add = @($want[$key] | Where-Object { $html -notmatch ('hreflang="' + $_.code + '"') } | ForEach-Object { $_.line })
  if (-not $add.Count) { continue }
  $html = $html.Substring(0, $m.Index) + (($add -join $nl) + $nl) + $html.Substring($m.Index)
  [IO.File]::WriteAllText($page, $html, (New-Object Text.UTF8Encoding($false)))
  $patched++; $links += $add.Count
}
Write-Host "[twins] $links hreflang link(s) added to $patched English story page(s)"
exit 0
