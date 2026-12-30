#Requires -Version 5.1
<#
.SYNOPSIS
  Correct a published story in every file that holds it, in one go. Two of the four corrections
  made by hand in November and December 2026 went wrong: one left the files telling different
  stories, one left data/briefs-state.json unreadable and stopped all eight languages.
.DESCRIPTION
  A story lives in data/briefs.js, data/briefs-full.js, data/briefs-state.json and the archive
  of its day. This changes the same words in each, gives a new headline its new address (the
  old one redirects after the next page build), adds the correction line as the last paragraph,
  and writes nothing at all unless every changed file reads back as intended.
.USAGE
  powershell -ExecutionPolicy Bypass -File scripts/correct-story.ps1 -Id 3f3d3842a8b042a59975 `
    -Headline 'New headline' -Note 'Correction, 29 December: an earlier headline said ...'
  Also -Dek, -Why, and -Find 'words in a paragraph' -Replace 'the right words'. Without -Apply it
  only shows what would change.
.NOTES
  Afterwards: run validate-briefs.ps1, merge, then the Rebuild pages and Language editions runs.
  Taking a story down is audit-wsj-archive.ps1 -Apply -Ids.
#>
param(
  [Parameter(Mandatory = $true)][string]$Id,
  [string]$Headline = '',
  [string]$Dek = '',
  [string]$Why = '',
  [string]$Find = '',
  [string]$Replace = '',
  [string]$Note = '',
  [string]$Root = '',
  [switch]$Apply
)
$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..')) }
. (Join-Path $PSScriptRoot 'story-shape.ps1')
$utf8 = New-Object Text.UTF8Encoding($false)
if ($Id -notmatch '^[0-9a-z-]{6,}$') { throw 'give the whole article id' }
if (-not ($Headline -or $Dek -or $Why -or $Find -or $Note)) { throw 'nothing to correct' }

function ConvertTo-JsonText([string]$Text) {
  $t = $Text.Replace('\', '\\').Replace('"', '\"').Replace("`r", '').Replace("`n", '\n').Replace("`t", '\t')
  return '"' + $t + '"'
}

# Where the object that opens at $Start closes, stepping over quoted text.
function Get-StoryEnd([string]$Text, [int]$Start) {
  $depth = 0; $quoted = $false
  for ($i = $Start; $i -lt $Text.Length; $i++) {
    $ch = $Text[$i]
    if ($quoted) { if ($ch -eq [char]92) { $i++ } elseif ($ch -eq [char]34) { $quoted = $false }; continue }
    if ($ch -eq [char]34) { $quoted = $true }
    elseif ($ch -eq [char]123) { $depth++ }
    elseif ($ch -eq [char]125) { $depth--; if ($depth -eq 0) { return $i } }
  }
  throw 'the story object never closes'
}

$jsonString = '"(?:\\.|[^"\\])*"'
function Set-Field([string]$Story, [string]$Name, [string]$Value) {
  $m = [regex]::Match($Story, '"' + $Name + '"\s*:\s*(?<v>' + $jsonString + ')')
  if (-not $m.Success) { return $Story }
  return $Story.Substring(0, $m.Groups['v'].Index) + (ConvertTo-JsonText $Value) + $Story.Substring($m.Groups['v'].Index + $m.Groups['v'].Length)
}

function Get-CorrectedStory([string]$Story) {
  $was = $Story | ConvertFrom-Json
  $now = $Story
  # The same words can stand in the summary, the why line and the reader views: a wrong figure
  # put right in the paragraphs alone was still told to investors (Zimbabwe, 30 Dec 2026).
  if ($Find) {
    $said = ConvertTo-JsonText $Find; $right = ConvertTo-JsonText $Replace
    $now = $now.Replace($said.Substring(1, $said.Length - 2), $right.Substring(1, $right.Length - 2))
    if ([string]($now | ConvertFrom-Json).headline -cne [string]$was.headline -and -not $Headline) { throw 'the headline holds these words too: give the right one with -Headline' }
  }
  if ($Headline) { $now = Set-Field $now 'headline' $Headline; $now = Set-Field $now 'slug' (Get-StorySlug $Headline $Id) }
  if ($Dek) { $now = Set-Field $now 'dek' $Dek }
  # The reader views repeat the why line where they have none of their own.
  if ($Why -and $was.why) { $now = $now.Replace((ConvertTo-JsonText ([string]$was.why)), (ConvertTo-JsonText $Why)) }
  $list = [regex]::Match($now, '"paragraphs"\s*:\s*\[(?<in>\s*' + $jsonString + '(?:\s*,\s*' + $jsonString + ')*\s*)\]')
  if ($list.Success -and ($Find -or $Note)) {
    $paragraphs = @($was.paragraphs | ForEach-Object { [string]$_ })
    if ($Find) {
      if (-not @($paragraphs | Where-Object { $_.Contains($Find) }).Count) { throw "no paragraph holds: $Find" }
      $paragraphs = @($paragraphs | ForEach-Object { $_.Replace($Find, $Replace) })
    }
    if ($Note -and $paragraphs -cnotcontains $Note) { $paragraphs += $Note }
    # Keep the file's own spacing: the state file has a line for each, the others none.
    $inner = $list.Groups['in'].Value
    $lead = [regex]::Match($inner, '^\s*').Value
    $tail = [regex]::Match($inner, '\s*$').Value
    $joined = $lead + ((@($paragraphs | ForEach-Object { ConvertTo-JsonText $_ })) -join (',' + $lead)) + $tail
    $now = $now.Substring(0, $list.Groups['in'].Index) + $joined + $now.Substring($list.Groups['in'].Index + $list.Groups['in'].Length)
    $now = Set-Field $now 'body' ($paragraphs -join "`n`n")
  }
  # Read it back: what was asked for is there, and nothing else moved.
  $is = $now | ConvertFrom-Json
  foreach ($p in @($was.PSObject.Properties)) {
    $a = ConvertTo-Json $p.Value -Depth 12 -Compress
    $b = ConvertTo-Json $is.($p.Name) -Depth 12 -Compress
    if ($a -cne $b -and @('headline', 'slug', 'dek', 'why', 'lenses', 'paragraphs', 'body') -notcontains $p.Name) { throw "the correction touched $($p.Name)" }
  }
  if (@($is.PSObject.Properties).Count -ne @($was.PSObject.Properties).Count) { throw 'the correction lost a field' }
  if ($Headline -and $was.headline -and $is.headline -cne $Headline) { throw 'the headline did not take' }
  if ($Dek -and $was.dek -and $is.dek -cne $Dek) { throw 'the dek did not take' }
  if ($Why -and $was.why -and $is.why -cne $Why) { throw 'the why line did not take' }
  if ($Note -and $was.paragraphs -and @($is.paragraphs)[-1] -cne $Note) { throw 'the correction line did not take' }
  return $now
}

$files = @('data/briefs.js', 'data/briefs-full.js', 'data/briefs-state.json') + @(Get-ChildItem (Join-Path $Root 'data/archive') -Filter '*.js' | Sort-Object Name -Descending | Select-Object -First 45 | ForEach-Object { 'data/archive/' + $_.Name })
$changed = [ordered]@{}
foreach ($file in $files) {
  $path = Join-Path $Root $file
  if (-not (Test-Path $path)) { continue }
  $text = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
  $found = [regex]::Matches($text, '\{\s*"articleId"\s*:\s*"' + [regex]::Escape($Id) + '"')
  if (-not $found.Count) { continue }
  # From the last one back, so an earlier place in the file does not shift.
  for ($k = $found.Count - 1; $k -ge 0; $k--) {
    $start = $found[$k].Index
    $end = Get-StoryEnd $text $start
    $text = $text.Substring(0, $start) + (Get-CorrectedStory $text.Substring($start, $end - $start + 1)) + $text.Substring($end + 1)
  }
  $changed[$file] = $text
}
if (-not $changed.Count) { throw "no file holds story $Id" }
foreach ($need in @('data/briefs.js', 'data/briefs-full.js', 'data/briefs-state.json')) {
  if (-not $changed.Contains($need)) { Write-Host "[correct] note: $need does not hold this story (it is older than the pages in front)" -ForegroundColor Yellow }
}
if (-not @($changed.Keys | Where-Object { $_ -like 'data/archive/*' }).Count) { throw 'no archive file holds this story; its page is built from there' }
foreach ($file in @($changed.Keys)) {
  if ($Apply) { [IO.File]::WriteAllText((Join-Path $Root $file), $changed[$file], $utf8) }
  Write-Host ("[correct] {0} {1}" -f $(if ($Apply) { 'changed' } else { 'would change' }), $file)
}
if ($Headline) { Write-Host "[correct] new address ends in $(Get-StorySlug $Headline $Id)" }
if ($Apply) { Write-Host '[correct] next: validate-briefs.ps1, then Rebuild pages and Language editions after the merge' } else { Write-Host '[correct] nothing written; add -Apply' }
exit 0
