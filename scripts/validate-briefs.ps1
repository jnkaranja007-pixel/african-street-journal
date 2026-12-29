#Requires -Version 5.1
<#
.SYNOPSIS
  Publication gate for data/briefs.js. The daily Action runs this BEFORE committing, so a
  malformed or catastrophically-empty run fails loudly (GitHub emails you) instead of
  pushing broken data to the live journal overnight.
.USAGE
  powershell -ExecutionPolicy Bypass -File scripts/validate-briefs.ps1
  powershell -ExecutionPolicy Bypass -File scripts/validate-briefs.ps1 -MinCountries 50 -MinStoryPackages 250 -MinFreshCountries 50
  powershell -ExecutionPolicy Bypass -File scripts/validate-briefs.ps1 -RequiredFreshCountries dz,sn
.NOTES
  Exit 0 = safe to publish. Exit 1 = do not publish.
#>
param(
  [int]$MinCountries = 1,
  [int]$MinBriefs = 1,
  [int]$MinStoryPackages = 0,
  [int]$MinFreshCountries = 0,
  [int]$FreshStoriesPerCountry = 5,
  [string[]]$RequiredFreshCountries = @(),
  [int]$MinStoryWords = 70,
  # 400, not 220, since 15 Dec 2026: write-briefs gives a lead story with a long packet
  # 4 or 5 paragraphs, up to 380 words (-DeepStoryWords); 400 here leaves headroom.
  [int]$MaxStoryWords = 400,
  [string]$BriefsFile = ''
)

$ErrorActionPreference = 'Stop'
$briefsPath = if ($BriefsFile) {
  [IO.Path]::GetFullPath($BriefsFile)
} else {
  [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\data\briefs.js'))
}
. (Join-Path $PSScriptRoot 'story-shape.ps1')
$problems = New-Object System.Collections.Generic.List[string]

if (-not (Test-Path $briefsPath)) { Write-Host '[validate] FAIL: data/briefs.js missing' -ForegroundColor Red; exit 1 }

$raw = [IO.File]::ReadAllText($briefsPath)
$m = [regex]::Match($raw, 'window\.UNITED_AFRICA_BRIEFS\s*=\s*(\{[\s\S]*\});\s*$')
if (-not $m.Success) { Write-Host '[validate] FAIL: assignment pattern not found (file truncated or corrupt?)' -ForegroundColor Red; exit 1 }

# The payload is JS object-literal with bare keys; normalise the known keys to strict JSON.
$js = $m.Groups[1].Value
$js = $js -replace "generated:\s*'([^']*)'", '"generated": "$1"'
foreach ($key in 'byCountry', 'markets', 'dates') { $js = $js -replace "(?m)(^|\{|,)\s*$key\s*:", "`$1`"$key`":" }

try { $obj = $js | ConvertFrom-Json } catch {
  Write-Host "[validate] FAIL: payload is not valid JSON - $($_.Exception.Message)" -ForegroundColor Red
  exit 1
}

# The edition ships as an index plus a deferred half, and this gate has to judge what
# actually ships - not the state file, which would grade a different artefact. Merge the
# sibling file the way the browser does before measuring anything.
# A -BriefsFile fixture has no sibling and already carries whole stories, so this is a
# no-op there.
$fullSibling = Join-Path (Split-Path $briefsPath -Parent) 'briefs-full.js'
$mergedFromFull = Merge-DeferredHalf $obj.byCountry $fullSibling
if ($mergedFromFull) { Write-Host "[validate] merged prose for $mergedFromFull stories from briefs-full.js" -ForegroundColor DarkGray }

# The desk writes tomorrow's edition from briefs-state.json, and translation reads it too, but
# nothing here ever opened it: on 29 Dec 2026 a correction by hand left it unreadable, every
# check was green, and all eight languages stopped. It must parse, and tell each story as the
# shipped files do. A mismatch fails the pull request; at night it only warns, because no
# edition should be held back for one.
$statePath = Join-Path (Split-Path $briefsPath -Parent) 'briefs-state.json'
if (Test-Path $statePath) {
  $state = $null
  try { $state = [IO.File]::ReadAllText($statePath, [Text.Encoding]::UTF8) | ConvertFrom-Json } catch {
    $problems.Add("briefs-state.json is not valid JSON - $(($_.Exception.Message -split "`r?`n")[0] -replace '^(.{160}).*$', '$1')")
  }
  if ($state) {
    $told = @{}
    foreach ($c in @($state.byCountry.PSObject.Properties)) { foreach ($s in @($c.Value)) { $told["$($c.Name) $($s.articleId)"] = ([string]$s.headline) + "`n" + (@($s.paragraphs) -join "`n") } }
    $apart = New-Object System.Collections.Generic.List[string]
    foreach ($c in @($obj.byCountry.PSObject.Properties)) { foreach ($s in @($c.Value)) {
      if (-not $s.articleId) { continue }
      $key = "$($c.Name) $($s.articleId)"
      if ($told[$key] -cne ((([string]$s.headline) + "`n" + (@($s.paragraphs) -join "`n")))) { $apart.Add($key) }
    } }
    if ($apart.Count) {
      $line = "$($apart.Count) stories differ between briefs-state.json and the shipped files: " + (($apart | Select-Object -First 3) -join '; ')
      if ($MinFreshCountries -gt 0) { Write-Host "[validate] WARN: $line" -ForegroundColor Yellow } else { $problems.Add($line) }
    }
  }
}

if (-not $obj.generated) { $problems.Add('no generated timestamp') }
$countries = @()
if ($obj.byCountry) { $countries = @($obj.byCountry.PSObject.Properties) }
if ($countries.Count -lt $MinCountries) { $problems.Add("only $($countries.Count) countries (need >= $MinCountries)") }

$totalBriefs = 0
$storyPackages = 0
$freshCountries = 0
$freshByCountry = @{}
# Get-IsoDay comes from story-shape.ps1, dot-sourced above. The long note explaining
# the PowerShell 7 datetime coercion now lives with the function. It used to be defined
# here only, and the page builder grew a second copy that read the stamp with
# Substring - shipping '08/28/2026' into every country page's schema.org block.
$generatedDay = Get-IsoDay $obj.generated
$badShape = New-Object System.Collections.Generic.List[string]
$badUrls = New-Object System.Collections.Generic.List[string]
$storyIds = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($c in $countries) {
  $list = @($c.Value)
  $countryStoryPackages = 0
  $freshByCountry[[string]$c.Name] = $false
  if ($list.Count -eq 0) { $badShape.Add("$($c.Name):empty"); continue }
  foreach ($b in $list) {
    $totalBriefs++
    # Prose, not the 'body' field. The published payload ships paragraphs only - body is
    # the same text joined by blank lines and app.js rebuilds it - so a gate that
    # insisted on a literal body field would reject every story the desk ships.
    # Get-StoryBodyText is what the merge and the word counter already use.
    if (-not $b.headline -or -not (Get-StoryBodyText $b)) { $badShape.Add("$($c.Name):missing headline/body") }
    elseif ($b.headline.Length -gt 100) { $badShape.Add("$($c.Name):headline over 100 chars") }

    $hasParagraphs = $null -ne $b.PSObject.Properties['paragraphs']
    if ($hasParagraphs) {
      $storyPackages++
      $countryStoryPackages++
      $paragraphs = @($b.paragraphs | ForEach-Object { [string]$_ } | Where-Object { $_.Trim() })
      $bodyText = ($paragraphs -join ' ').Trim()
      # Shared with add-briefs so the drop-guard and this gate cannot disagree.
      $wordCount = Get-StoryWordCount $bodyText
      if (-not $b.articleId) { $badShape.Add("$($c.Name):story missing articleId") }
      elseif (-not $storyIds.Add([string]$b.articleId)) { $badShape.Add("$($c.Name):duplicate articleId $($b.articleId)") }
      if (-not $b.dek) { $badShape.Add("$($c.Name):story missing dek") }
      elseif (([string]$b.dek).Length -gt 200) { $badShape.Add("$($c.Name):dek over 200 chars") }
      if (-not $b.why) { $badShape.Add("$($c.Name):story missing why") }
      if (-not $b.published) { $badShape.Add("$($c.Name):story missing published time") }
      if ($paragraphs.Count -lt 3 -or $paragraphs.Count -gt 6) {
        $badShape.Add("$($c.Name):story has $($paragraphs.Count) paragraphs")
      }
      if ($wordCount -lt $MinStoryWords -or $wordCount -gt $MaxStoryWords) {
        $badShape.Add("$($c.Name):story has $wordCount words")
      }
      if (@($b.sources | Where-Object { $_ -and $_.url }).Count -lt 1) {
        $badShape.Add("$($c.Name):story has no reporting source")
      }

      # Lens metadata is optional for editions published before story-v2-lenses. Once a
      # story declares it, require the complete package so personalization cannot silently
      # rank on a missing audience or display an empty impact note.
      $hasLensMetadata = $null -ne $b.PSObject.Properties['lensVersion'] -or $null -ne $b.PSObject.Properties['lenses']
      if ($hasLensMetadata) {
        if (-not $b.lenses) {
          $badShape.Add("$($c.Name):story declares lenses but has no lens package")
        } else {
          foreach ($lens in @('farmers','investors','diaspora')) {
            $lensProperty = $b.lenses.PSObject.Properties[$lens]
            if (-not $lensProperty) { $badShape.Add("$($c.Name):story missing $lens lens"); continue }
            $lensEntry = $lensProperty.Value
            $lensScore = -1.0
            if (-not [double]::TryParse([string]$lensEntry.score, [ref]$lensScore) -or
                $lensScore -lt 0 -or $lensScore -gt 100 -or [Math]::Floor($lensScore) -ne $lensScore) {
              $badShape.Add("$($c.Name):story has invalid $lens lens score")
            }
            $lensWhy = ([string]$lensEntry.why).Trim()
            $lensWhyWords = if ($lensWhy) { ([regex]::Matches($lensWhy, "[\p{L}\p{N}]+(?:[''-][\p{L}\p{N}]+)*")).Count } else { 0 }
            if ($lensWhyWords -lt 8 -or $lensWhyWords -gt 50) {
              $badShape.Add("$($c.Name):story has invalid $lens lens why")
            }
          }
        }
      }
    }
    foreach ($s in @($b.sources)) {
      if ($s -and $s.url -and $s.url -notmatch '^https?://') { $badUrls.Add("$($c.Name):$($s.url)") }
    }
  }
  $countryDate = ''
  if ($obj.dates -and $obj.dates.PSObject.Properties[$c.Name]) {
    $countryDate = Get-IsoDay $obj.dates.PSObject.Properties[$c.Name].Value
  }
  $isFresh = $generatedDay -and $countryDate -eq $generatedDay -and $countryStoryPackages -ge $FreshStoriesPerCountry
  $freshByCountry[[string]$c.Name] = [bool]$isFresh
  if ($isFresh) {
    $freshCountries++
  }
}
$requiredCodes = @(
  $RequiredFreshCountries |
    ForEach-Object { $_ -split ',' } |
    ForEach-Object { $_.Trim().ToLowerInvariant() } |
    Where-Object { $_ } |
    Select-Object -Unique
)
$missingRequired = @(
  $requiredCodes | Where-Object {
    -not $freshByCountry.ContainsKey($_) -or -not $freshByCountry[$_]
  }
)
if ($totalBriefs -lt $MinBriefs) { $problems.Add("only $totalBriefs briefs total (need >= $MinBriefs)") }
if ($storyPackages -lt $MinStoryPackages) { $problems.Add("only $storyPackages full story packages (need >= $MinStoryPackages)") }
if ($freshCountries -lt $MinFreshCountries) {
  $problems.Add("only $freshCountries countries have $FreshStoriesPerCountry fresh stories dated $generatedDay (need >= $MinFreshCountries)")
}
if ($missingRequired.Count) {
  $problems.Add("requested countries are not fresh complete desks: $($missingRequired -join ', ')")
}
if ($badShape.Count) { $problems.Add("$($badShape.Count) malformed briefs: $(($badShape | Select-Object -First 3) -join '; ')") }
if ($badUrls.Count)  { $problems.Add("$($badUrls.Count) non-http source URLs: $(($badUrls | Select-Object -First 3) -join '; ')") }

if ($problems.Count) {
  Write-Host '[validate] FAIL - not safe to publish:' -ForegroundColor Red
  $problems | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
  exit 1
}

Write-Host "[validate] OK - $totalBriefs entries ($storyPackages full stories) across $($countries.Count) countries; $freshCountries fresh desks, generated $(Get-IsoInstant $obj.generated)" -ForegroundColor Green
exit 0
