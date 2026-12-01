#Requires -Version 5.1
<#
.SYNOPSIS
  Folds stories that repeated one already published into the original: the repeat's
  address redirects to the first story, and the repeat leaves the archive.
.DESCRIPTION
  Until 1 Dec 2026 the desk could publish the same news twice: a second outlet's report
  of yesterday's event ran again the next morning as a new story at a new address
  (about 60 in November), and on 26 Nov Liberia ran the Bea Mountain deal twice in one
  edition. add-briefs.ps1 now drops such repeats before they publish (same rule: the
  headlines share 60% or more of their content words, same country, within three days).
  This mends the ones already out.

  For each repeat it:
  - removes the story from every archived edition (data/archive/<day>.js) and from
    today's edition (data/briefs-state.json), byte-for-byte, like audit-wsj-archive.ps1;
  - rewrites its page as a redirect to the first story's page, so shared links and
    search results still arrive and no second copy is indexed (build-static-pages.ps1
    keeps a redirect while its target page exists);
  - takes it off the data/earlier/<cc>.json lists;
  - rebuilds data/briefs.js and data/briefs-full.js from the state file.
  The sitemap, feeds and topic pages catch up at the next desk build. No model call.
.USAGE
  powershell -ExecutionPolicy Bypass -File scripts/repair-repeats.ps1 -DryRun
  powershell -ExecutionPolicy Bypass -File scripts/repair-repeats.ps1
#>
# -Keep: headlines a reader checked and found to be different news (1 Dec 2026: the Angola
# independence story from Australia is a diaspora event, not the Luanda one).
param([switch]$DryRun, [double]$Overlap = 0.6, [int]$Days = 3,
      [string[]]$Keep = @('Angola marks 51 years of independence in Australia'))
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$utf8 = New-Object Text.UTF8Encoding($false)
$BaseUrl = 'https://africanstreetjournal.com'

$builderSource = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'build-static-pages.ps1'), [Text.Encoding]::UTF8)
$tokens = $null; $errors = $null
$ast = [Management.Automation.Language.Parser]::ParseInput($builderSource, [ref]$tokens, [ref]$errors)
foreach ($fn in @('ConvertTo-UtcStamp', 'Read-StoryPageHead')) {
  $def = $ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $fn }, $true) | Select-Object -First 1
  if (-not $def) { throw "build-static-pages.ps1 is missing $fn" }
  Invoke-Expression $def.Extent.Text
}
$auditSource = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'audit-wsj-archive.ps1'), [Text.Encoding]::UTF8)
$ast2 = [Management.Automation.Language.Parser]::ParseInput($auditSource, [ref]$tokens, [ref]$errors)
$script:JsonOutside = [char[]]@([char]34, [char]123, [char]125)
$script:JsonInside = [char[]]@([char]34, [char]92)
foreach ($fn in @('Get-ObjectEnd', 'Remove-StoryObjects', 'Read-ArchiveStories')) {
  $def = $ast2.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $fn }, $true) | Select-Object -First 1
  if (-not $def) { throw "audit-wsj-archive.ps1 is missing $fn" }
  Invoke-Expression $def.Extent.Text
}

# The same words rule as add-briefs.ps1.
$headStop = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($w in @('the','a','an','of','to','in','for','and','on','at','with','as','its','is','from','by','after','over','says','amid','into','up','out','us','new','than','more','be','are','was','will','his','her','their')) { [void]$headStop.Add($w) }
function Get-HeadlineWords([string]$Headline) {
  $set = New-Object 'System.Collections.Generic.HashSet[string]'
  foreach ($m in [regex]::Matches(([string]$Headline).ToLowerInvariant(), '[\p{L}\p{N}]+(?:[.,]\d+)*')) {
    $w = $m.Value
    if ($w -match '^\d' -or ($w.Length -gt 1 -and -not $headStop.Contains($w))) { [void]$set.Add($w) }
  }
  return ,$set
}
function Get-HeadlineOverlap($A, $B) {
  if (-not $A.Count -or -not $B.Count) { return 0.0 }
  $shared = 0
  foreach ($w in $A) { if ($B.Contains($w)) { $shared++ } }
  return [double]$shared / ($A.Count + $B.Count - $shared)
}

# 1. Every story in the archive and today's edition, at its first appearance.
$stories = @{}   # id -> record
$order = 0
function Add-Story([string]$Code, $S, [datetime]$Day) {
  $id = [string]$S.articleId
  if (-not $id -or -not $S.headline) { return }
  if ($script:stories.ContainsKey($id)) { return }
  $script:order++
  $script:stories[$id] = [pscustomobject]@{ id = $id; code = $Code; headline = [string]$S.headline; day = $Day; order = $script:order; words = (Get-HeadlineWords $S.headline); page = '' }
}
$archiveDir = Join-Path $root 'data\archive'
$archiveFiles = @(Get-ChildItem -Path $archiveDir -Filter '20*.js' | Sort-Object Name)
$archiveText = @{}
foreach ($f in $archiveFiles) {
  $text = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8)
  $archiveText[$f.FullName] = $text
  $by = Read-ArchiveStories $text
  if (-not $by) { continue }
  $day = [datetime]::ParseExact($f.BaseName, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
  foreach ($c in $by.PSObject.Properties) { foreach ($s in @($c.Value)) { Add-Story $c.Name $s $day } }
}
$statePath = Join-Path $root 'data\briefs-state.json'
$stateText = [IO.File]::ReadAllText($statePath, [Text.Encoding]::UTF8)
$state = $stateText | ConvertFrom-Json
foreach ($c in $state.byCountry.PSObject.Properties) { foreach ($s in @($c.Value)) { Add-Story $c.Name $s ([datetime]::UtcNow.Date) } }

Write-Host "[repeats] read $($stories.Count) stories from $($archiveFiles.Count) archived editions and today's"
# 2. Each story's page. A story's folder ends in the first six characters of its id
#    ("...-004e30" for 004e30ee...), so folders are indexed by name and only a candidate's
#    head is read, to confirm the id and that it is not already a redirect. Reading
#    every page head took over fifteen minutes.
$codes = @(Get-ChildItem -Path (Join-Path $root 'data\earlier') -Filter '*.json' | ForEach-Object { $_.BaseName })
$folders = @{}   # "cc:abc123" -> list of folder names
foreach ($c in $codes) {
  $cDir = Join-Path $root $c
  if (-not (Test-Path $cDir)) { continue }
  foreach ($name in [IO.Directory]::GetDirectories($cDir)) {
    $leaf = [IO.Path]::GetFileName($name)
    $m = [regex]::Match($leaf, '-([0-9a-f]{6})$')
    if (-not $m.Success) { continue }
    $key = "${c}:$($m.Groups[1].Value)"
    if (-not $folders.ContainsKey($key)) { $folders[$key] = New-Object System.Collections.Generic.List[string] }
    $folders[$key].Add($leaf)
  }
}
foreach ($s in $stories.Values) {
  if ($s.id.Length -lt 6) { continue }
  $key = "$($s.code):$($s.id.Substring(0, 6))"
  if (-not $folders.ContainsKey($key)) { continue }
  foreach ($leaf in $folders[$key]) {
    $page = Join-Path $root "$($s.code)\$leaf\index.html"
    if (-not (Test-Path $page)) { continue }
    $head = [IO.File]::ReadAllText($page, [Text.Encoding]::UTF8)
    if ($head -match 'http-equiv="refresh"') { continue }
    if ($head -match ('<meta name="asj-story" content="' + $s.id + '"')) { $s.page = "$($s.code)/$leaf"; break }
  }
}
Write-Host "[repeats] pages matched: $(@($stories.Values | Where-Object { $_.page }).Count)"
# 3. Repeats: in date order, a story whose headline matches a kept story from the same
#    country in the last $Days days folds into that story.
$repeats = New-Object System.Collections.Generic.List[object]
foreach ($g in @($stories.Values | Group-Object code)) {
  $kept = New-Object System.Collections.Generic.List[object]
  foreach ($s in @($g.Group | Sort-Object day, order)) {
    $match = $null
    foreach ($k in $kept) {
      if (($s.day - $k.day).TotalDays -gt $Days) { continue }
      if ((Get-HeadlineOverlap $s.words $k.words) -ge $Overlap) { $match = $k; break }
    }
    if ($match -and $Keep -contains $s.headline) { $match = $null }
    if ($match -and $match.page) { $repeats.Add([pscustomobject]@{ repeat = $s; original = $match }) }
    else { $kept.Add($s) }
  }
}
Write-Host "[repeats] $($stories.Count) stories read; $($repeats.Count) repeat an earlier story"
foreach ($r in @($repeats | Sort-Object { $_.repeat.code }, { $_.repeat.day })) {
  Write-Host ("  {0} {1:dd MMM} {2}  ->  {3:dd MMM} {4}" -f $r.repeat.code, $r.repeat.day, $r.repeat.headline, $r.original.day, $r.original.headline)
}
if ($DryRun -or -not $repeats.Count) { exit 0 }

# 4. Apply.
$ids = @{}
foreach ($r in $repeats) { $ids[$r.repeat.id] = $true }
$fromArchive = 0
foreach ($path in @($archiveText.Keys)) {
  $res = Remove-StoryObjects $archiveText[$path] $ids
  if ($res.Removed) {
    $null = (Read-ArchiveStories $res.Text)
    [IO.File]::WriteAllText($path, $res.Text, $utf8)
    $fromArchive += $res.Removed
  }
}
$rs = Remove-StoryObjects $stateText $ids
if ($rs.Removed) {
  $null = ($rs.Text | ConvertFrom-Json)
  [IO.File]::WriteAllText($statePath, $rs.Text, $utf8)
}
$redirected = 0
$gone = @{}
foreach ($r in $repeats) {
  if (-not $r.repeat.page) { continue }
  $dir = Join-Path $root ($r.repeat.page -replace '/', '\')
  $target = "$BaseUrl/$($r.original.page)/"
  $title = [Net.WebUtility]::HtmlEncode($r.repeat.headline)
  $stamp = $r.repeat.day.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
  $html = @"
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>$title - The African Street Journal</title>
<link rel="canonical" href="$target">
<meta http-equiv="refresh" content="0; url=$target">
<meta name="asj-story" content="$($r.repeat.id)">
<meta name="asj-published" content="$stamp">
<meta name="viewport" content="width=device-width, initial-scale=1">
</head>
<body>
<p>This story is now at <a href="$target">$target</a>.</p>
</body>
</html>
"@
  # The page's other files (share image) go with it; the redirect is all that stays.
  if (Test-Path $dir) { Get-ChildItem -Path $dir -File | Where-Object { $_.Name -ne 'index.html' } | Remove-Item -Force }
  else { New-Item -ItemType Directory -Path $dir | Out-Null }
  [IO.File]::WriteAllText((Join-Path $dir 'index.html'), $html, $utf8)
  $gone["/$($r.repeat.page)/"] = $true
  $redirected++
}
$listsEdited = 0
foreach ($c in $codes) {
  $lp = Join-Path $root "data\earlier\$c.json"
  # (ConvertFrom-Json) unrolled: Windows PowerShell hands a JSON array on as one object.
  $items = @(([IO.File]::ReadAllText($lp, [Text.Encoding]::UTF8) | ConvertFrom-Json) | ForEach-Object { $_ })
  $keepItems = @($items | Where-Object { -not $gone.ContainsKey([string]$_.u) })
  if ($keepItems.Count -ne $items.Count) {
    $json = if ($keepItems.Count) { ConvertTo-Json -InputObject $keepItems -Compress -Depth 3 } else { '[]' }
    [IO.File]::WriteAllText($lp, $json, $utf8)
    $listsEdited++
  }
}
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'rebuild-briefs-payload.ps1')
if ($LASTEXITCODE) { throw 'rebuild-briefs-payload.ps1 failed' }
Write-Host "[repeats] applied: $fromArchive archived entries, $($rs.Removed) from today's edition, $redirected pages now redirect, $listsEdited earlier-story lists" -ForegroundColor Green
exit 0
