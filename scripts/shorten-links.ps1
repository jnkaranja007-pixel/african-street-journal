#Requires -Version 5.1
<#
.SYNOPSIS
  Gives every page already on disk short links (scripts/page-files.ps1), whoever built it, and
  takes out the visitor-count loader that now lives in data/analytics-config.js.
.DESCRIPTION
  The builders save short links, but a page built before 27 Dec 2026 and never built again
  (a story in no archive file, a language page) keeps the long ones until it is swept after
  90 days. "Rebuild pages" runs this last. A page with nothing
  left to change is not written.
#>
param([string]$Root = (Split-Path $PSScriptRoot -Parent), [switch]$Check)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'page-files.ps1')
$utf8 = New-Object Text.UTF8Encoding($false)
# A note to ourselves that every page carried until the same day.
$note = [regex]::new('<!-- Headline font, non-blocking.*?-->\r?\n', 'Singleline')
$loader = [regex]::new('<script>\r?\nfunction asjAnalytics\(\)\{.*?</script>\r?\n', 'Singleline')
$call = 'onload="asjAnalytics()" onerror="window.ASJ_ANALYTICS=null"'
$skip = @('scripts', 'tools', 'docs', 'data', 'og', 'photos', 'audio', 'node_modules', 'review-sheets', 'logo-options')
$read = 0; $changed = 0; $saved = [long]0
foreach ($top in @(Get-ChildItem -Path $Root -Directory | Where-Object { $_.Name -notlike '.*' -and $skip -notcontains $_.Name })) {
  foreach ($file in [IO.Directory]::EnumerateFiles($top.FullName, 'index.html', 'AllDirectories')) {
    # An old address that only sends the reader on has nothing to shorten but itself.
    if ((New-Object IO.FileInfo($file)).Length -lt 2500) { continue }
    $read++
    $html = [IO.File]::ReadAllText($file, [Text.Encoding]::UTF8)
    $new = $note.Replace((Get-ShortLinks $html), '')
    if ($loader.IsMatch($new)) { $new = $loader.Replace($new, '').Replace($call, 'onload="window.asjAnalytics&&asjAnalytics()"') }
    if ($new.Length -eq $html.Length) { continue }
    $changed++; $saved += $html.Length - $new.Length
    if (-not $Check) { [IO.File]::WriteAllText($file, $new, $utf8) }
  }
}
Write-Host ('[links] {0} pages read, {1} {2}, {3:N1} MB saved' -f $read, $changed, $(if ($Check) { 'still to lighten' } else { 'lightened' }), ($saved / 1MB))
if ($Check -and $changed) { exit 1 }
exit 0
