#Requires -Version 5.1
<#
.SYNOPSIS
  How a built page is read and saved.
.DESCRIPTION
  The builders write every link with the whole address (https://africanstreetjournal.com/ke/)
  and find links in pages by it. A story page carries about 95 of them: 3 KB of 21, on 20,000
  pages, against the 1 GB GitHub allows a site (674 MB on 27 Dec 2026, about 7 MB more a day).
  So a page is saved with short links (/ke/) and read back with whole ones, and nothing in
  between has to know.

  Shortened: links, pictures, scripts, styles and icons, which a browser completes itself.
  Left whole, because other sites and apps read them: canonical and language links, feeds,
  the share tags, JSON-LD, redirects and the address the share buttons send (data-url).
#>

$script:PAGE_TAGS = '(<(?:a|img|script|source|link rel="(?:stylesheet|icon|apple-touch-icon)")(?=\s)[^>]*?\s(?:href|src)=")'
$script:PAGE_WHOLE = [regex]::new($script:PAGE_TAGS + 'https://africanstreetjournal\.com(?=/)')
$script:PAGE_SHORT = [regex]::new($script:PAGE_TAGS + '(?=/(?!/))')

function Get-ShortLinks([string]$Html) { return $script:PAGE_WHOLE.Replace($Html, '$1') }
function Get-WholeLinks([string]$Html) { return $script:PAGE_SHORT.Replace($Html, '$1https://africanstreetjournal.com') }

function Read-PageHtml([string]$Path) { return (Get-WholeLinks ([IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8))) }
# $PAGE_SAME: the pages written this run that read as they did before, the version stamp of
# the styles and scripts aside. The sitemap keeps their date.
$script:PAGE_SAME = @{}
$script:PAGE_STAMP = [regex]'\?v=\d+'
function Write-PageHtml([string]$Path, [string]$Html) {
  $new = Get-ShortLinks $Html
  $old = if (Test-Path -LiteralPath $Path) { [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8) } else { '' }
  $script:PAGE_SAME[$Path.Replace('\', '/').ToLowerInvariant()] = ($script:PAGE_STAMP.Replace($old, '') -ceq $script:PAGE_STAMP.Replace($new, ''))
  [IO.File]::WriteAllText($Path, $new, (New-Object Text.UTF8Encoding($false)))
}
