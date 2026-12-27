#Requires -Version 5.1
<#
.SYNOPSIS
  Which countries are short of today's stories: the list for the second look, and the report.
.DESCRIPTION
  On 27 Dec 2026 ten countries showed one story and eight showed two, and nothing said so
  until the owner opened Libya on a phone. A country's count here is what a reader sees as
  news: stories written today that no earlier edition ran (Get-StoriesToday in
  news-ranking.ps1).

  Without a switch it prints the codes that are short, joined by commas, and nothing else.
  update-news.yml runs that before its second and third look of the day and sends the desk
  back for those countries alone.

  -Report writes every country's count to the run's summary page.
  -Issue keeps one GitHub issue open while any country has been short three days running:
  that is a shortage of outlets, which no second look can fix. It closes itself.
.USAGE
  powershell -ExecutionPolicy Bypass -File scripts/thin-countries.ps1
  powershell -ExecutionPolicy Bypass -File scripts/thin-countries.ps1 -Report
#>
param(
  [string]$StateFile = '',
  # Fewer than this many of today's stories is short. A full column is five.
  [int]$Floor = 4,
  # The issue is for countries under this many, on each of $IssueDays editions.
  [int]$IssueFloor = 3,
  [int]$IssueDays = 3,
  [switch]$Report,
  [switch]$Issue,
  [string]$Root = ''
)

$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Split-Path $PSScriptRoot -Parent }
. (Join-Path $PSScriptRoot 'news-ranking.ps1')

# New stories a country ran in each of the last editions, newest first: story ids that no
# earlier edition on file had. Read as text, one line a country, so it takes a second.
function Get-NewStoriesByEdition([string]$Root, [int]$Editions) {
  $files = @(Get-ChildItem (Join-Path $Root 'data\archive') -Filter '20*.js' -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -Last ($Editions + 4))
  $seen = @{}
  $out = New-Object System.Collections.Generic.List[object]
  foreach ($file in $files) {
    $counts = @{}
    $ids = New-Object System.Collections.Generic.List[string]
    foreach ($line in [IO.File]::ReadAllLines($file.FullName, [Text.Encoding]::UTF8)) {
      $head = [regex]::Match($line, '^\s*"([a-z]{2})":\s*\[')
      if (-not $head.Success) { continue }
      $cc = $head.Groups[1].Value
      if (-not $counts.ContainsKey($cc)) { $counts[$cc] = 0 }
      foreach ($m in [regex]::Matches($line, '"articleId":\s*"([^"]+)"')) {
        $id = $m.Groups[1].Value
        if (-not $seen[$id]) { $counts[$cc]++ }
        $ids.Add($id)
      }
    }
    foreach ($id in $ids) { $seen[$id] = $true }
    $out.Insert(0, [pscustomobject]@{ day = $file.BaseName; counts = $counts })
  }
  return @($out.ToArray() | Select-Object -First $Editions)
}

$state = $null
if ($StateFile) { $state = [IO.File]::ReadAllText($StateFile, [Text.Encoding]::UTF8) | ConvertFrom-Json }
$registry = [IO.File]::ReadAllText((Join-Path $Root 'data\sources.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
$codes = @($registry.PSObject.Properties.Name | Where-Object { $_ -ne '_comment' })
$todays = Get-StoriesToday $Root $state
$short = @($codes | Where-Object { [int]$todays[$_] -lt $Floor })

if (-not $Report -and -not $Issue) { Write-Output ($short -join ','); exit 0 }

$editions = @(Get-NewStoriesByEdition $Root $IssueDays)
if ($Report) {
  $total = 0
  foreach ($c in $codes) { $total += [int]$todays[$c] }
  $full = @($codes | Where-Object { [int]$todays[$_] -ge $Floor }).Count
  $lines = New-Object System.Collections.Generic.List[string]
  $lines.Add('## Stories from today, by country')
  $lines.Add('')
  $lines.Add("$total stories; $full of $($codes.Count) countries have $Floor or more.")
  $lines.Add('')
  foreach ($n in 0..($Floor - 1)) {
    $these = @($codes | Where-Object { [int]$todays[$_] -eq $n } | ForEach-Object { [string]$registry.$_.name } | Sort-Object)
    if ($these.Count) { $lines.Add("- $n $(if ($n -eq 1) { 'story' } else { 'stories' }): $($these -join ', ')") }
  }
  $lines | ForEach-Object { Write-Host $_ }
  if ($env:GITHUB_STEP_SUMMARY) { ($lines -join "`n") + "`n" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8 }
  if ($short.Count) { Write-Host "::warning::[coverage] $($short.Count) countries have fewer than $Floor stories from today: $($short -join ', ')" }
}

if ($Issue -and $editions.Count -ge $IssueDays) {
  $stuck = @($codes | Where-Object { $c = $_; -not @($editions | Where-Object { [int]$_.counts[$c] -ge $IssueFloor }).Count })
  $title = 'Countries short of stories three days running'
  $open = $null
  try { $open = gh issue list --state open --search "$title in:title" --json number,title --limit 5 | ConvertFrom-Json | Where-Object { $_.title -eq $title } | Select-Object -First 1 } catch { Write-Host "[coverage] could not list issues: $($_.Exception.Message)" }
  if ($stuck.Count) {
    $rows = @($stuck | ForEach-Object {
      $c = $_
      $ok = @($registry.$c.sources | Where-Object { (-not $_.state -or $_.state -eq 'ok') -and $_.scope -ne 'regional' })
      '| {0} | {1} | {2} |' -f $registry.$c.name, ((@($editions | ForEach-Object { [int]$_.counts[$c] })) -join ', '), $(if ($ok.Count) { ($ok | ForEach-Object { $_.name }) -join ', ' } else { 'none' })
    })
    $body = (@("These countries had fewer than $IssueFloor new stories in each of the last $IssueDays editions, after the day's second looks. That means too few working outlets: find more in the country's own press, test them with scripts/check-sources.ps1, and add them to data/sources.json.", '',
               "| Country | New stories, newest edition first | Its own outlets that work |", '|---|---|---|') + $rows + @('', "Editions: $(($editions | ForEach-Object { $_.day }) -join ', '). This text is rewritten on every run and the issue closes itself.")) -join "`n"
    if ($open) { gh issue edit $open.number --body $body | Out-Null; Write-Host "[coverage] updated issue $($open.number): $($stuck -join ', ')" }
    else { gh issue create --title $title --body $body | Out-Null; Write-Host "[coverage] opened an issue: $($stuck -join ', ')" }
  } elseif ($open) {
    gh issue close $open.number --comment 'Every country has had three new stories in at least one of the last three editions. Closing.' | Out-Null
  }
}
exit 0
