#Requires -Version 5.1
<#
.SYNOPSIS
  Refreshes the World Bank economy layer (GDP, growth, 2011+ GDP series, population) for all
  55 countries, patches it into data/app-data.js, then re-runs split-app-data.ps1 so
  data/app-core.js picks it up. No API key needed - the World Bank API is open.
.USAGE
  powershell -ExecutionPolicy Bypass -File scripts/build-economy.ps1
.NOTES
  Run yearly (new WB actuals land each spring), or wire into GitHub Actions on a
  monthly cron. Countries the API has no data for keep their previous values.
  pop and popGrowth drive the population counter on the front page, each country's figure
  and the number on the About page (26 Dec 2026), so none of the three is kept by hand.
#>
param()
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$ISO2 = @('dz','ao','bj','bw','bf','bi','cm','cv','cf','td','km','cg','cd','ci','dj','eg','gq','er','sz','et',
         'ga','gm','gh','gn','gw','ke','ls','lr','ly','mg','mw','ml','mr','mu','ma','mz','na','ne','ng','rw',
         'st','sn','sc','sl','so','za','ss','sd','tz','tg','tn','ug','zm','zw')  # eh (W. Sahara) has no WB data

# One request per indicator, for the whole world (26 Dec 2026: one per country was 216
# requests and twenty minutes). The rows are kept by country.
$fetched = @{}
function Get-Indicator($iso, $indicator, $range) {
  if (-not $fetched.ContainsKey($indicator)) {
    $rows = @{}
    $url = "https://api.worldbank.org/v2/country/all/indicator/$indicator" + "?format=json&per_page=20000&date=$range"
    for ($attempt = 1; $attempt -le 3 -and -not $rows.Count; $attempt++) {
      try {
        $resp = Invoke-RestMethod -Uri $url -TimeoutSec 90
        if ($resp -and $resp.Count -ge 2 -and $resp[1]) {
          foreach ($row in $resp[1]) {
            $key = ([string]$row.country.id).ToLowerInvariant()
            if (-not $rows.ContainsKey($key)) { $rows[$key] = New-Object System.Collections.Generic.List[object] }
            $rows[$key].Add($row)
          }
        }
      } catch {
        Write-Host "    $indicator attempt $attempt failed: $($_.Exception.Message)" -ForegroundColor Yellow
        Start-Sleep -Seconds (2 * $attempt)
      }
    }
    Write-Host "  $indicator $($rows.Count) countries" -ForegroundColor DarkGray
    $fetched[$indicator] = $rows
  }
  if ($fetched[$indicator].ContainsKey($iso)) { return $fetched[$indicator][$iso].ToArray() }
  return @()
}

$appData = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\data\app-data.js'))
$marker = 'window.UNITED_AFRICA_DATA.worldBankEconomy'
$previous = @{}
$s = [IO.File]::ReadAllText($appData)
$m = [regex]::Match($s, [regex]::Escape($marker) + '\s*=\s*(\{.*?\});', [Text.RegularExpressions.RegexOptions]::Singleline)
if ($m.Success) {
  $prevJson = $m.Groups[1].Value
  $prevObj = $prevJson | ConvertFrom-Json
  foreach ($p in $prevObj.PSObject.Properties) { $previous[$p.Name] = $p.Value }
}

# Up to this year, whichever it is: fixed at 2026, next year's figures would never be asked for.
$thisYear = (Get-Date).ToUniversalTime().Year
$economy = [ordered]@{}

# Population at the middle of the latest year published, and that year's growth. A country
# without a new figure, or whose figure moved by more than a third since last month, keeps
# the one it had.
function Add-Population($Entry, $iso) {
  $had = if ($previous.ContainsKey($iso)) { $previous[$iso] } else { $null }
  $p = Get-Indicator $iso 'SP.POP.TOTL' "2019:$thisYear" | Where-Object { [double]$_.value -gt 0 } | Sort-Object { [int]$_.date } | Select-Object -Last 1
  $r = Get-Indicator $iso 'SP.POP.GROW' "2019:$thisYear" | Where-Object { $null -ne $_.value } | Sort-Object { [int]$_.date } | Select-Object -Last 1
  $moved = if ($p -and $had -and $had.pop) { [double]$p.value / [double]$had.pop } else { 1.0 }
  if ($p -and $r -and $moved -gt 0.67 -and $moved -lt 1.5) {
    $Entry.pop = [long]$p.value; $Entry.popYear = [int]$p.date
    $Entry.popGrowth = [math]::Round([math]::Max(-2.0, [math]::Min(4.5, [double]$r.value)), 2)
  } elseif ($had -and $had.pop) {
    Write-Host "    no usable population; keeping the previous one" -ForegroundColor DarkYellow
    $Entry.pop = $had.pop; $Entry.popYear = $had.popYear; $Entry.popGrowth = $had.popGrowth
  }
}

foreach ($iso in $ISO2) {
  Write-Host "  $iso" -ForegroundColor Yellow
  $gdpRows = Get-Indicator $iso 'NY.GDP.MKTP.CD' "2011:$thisYear"
  $series = @($gdpRows | Where-Object { $_.value -ne $null } |
    ForEach-Object { [pscustomobject]@{ year = [int]$_.date; value = [math]::Round([double]$_.value / 1e9, 3) } } |
    Sort-Object year)
  if (-not $series.Count) {
    if ($previous.ContainsKey($iso)) {
      Write-Host "    no GDP data; keeping previous entry" -ForegroundColor DarkYellow
      $kept = [ordered]@{}
      foreach ($q in $previous[$iso].PSObject.Properties) { $kept[$q.Name] = $q.Value }
      Add-Population $kept $iso
      $economy[$iso] = $kept
    } else {
      Write-Host "    no GDP data; no previous entry available" -ForegroundColor DarkYellow
    }
    continue
  }
  $latest = $series[-1]
  $growthRows = Get-Indicator $iso 'NY.GDP.MKTP.KD.ZG' "2019:$thisYear"
  $g = $growthRows | Where-Object { $_.value -ne $null } | Sort-Object { [int]$_.date } | Select-Object -Last 1
  $entry = [ordered]@{ gdp = $latest.value; gdpYear = $latest.year }
  if ($g) {
    $entry.gdp_growth = [math]::Round([double]$g.value, 1); $entry.growthYear = [int]$g.date
  } elseif ($previous.ContainsKey($iso) -and $previous[$iso].gdp_growth -ne $null) {
    Write-Host "    no growth data; keeping previous growth entry" -ForegroundColor DarkYellow
    $entry.gdp_growth = $previous[$iso].gdp_growth
    $entry.growthYear = $previous[$iso].growthYear
  }
  Add-Population $entry $iso
  $entry.gdpSeries = $series
  $economy[$iso] = $entry
}

if ($economy.Count -lt 40) { Write-Host "[economy] only $($economy.Count) countries fetched - aborting patch (API trouble?)" -ForegroundColor Red; exit 1 }

$json = $economy | ConvertTo-Json -Depth 6 -Compress
$idx = $s.IndexOf($marker)
if ($idx -lt 0) { Write-Host '[economy] marker not found in app-data.js' -ForegroundColor Red; exit 1 }
$patched = $s.Substring(0, $idx) + "$marker = $json;`n"
[IO.File]::WriteAllText($appData, $patched, (New-Object Text.UTF8Encoding($false)))
Write-Host "[economy] patched worldBankEconomy for $($economy.Count) countries into data/app-data.js" -ForegroundColor Green

& (Join-Path $PSScriptRoot 'split-app-data.ps1')
Write-Host '[economy] app-core.js regenerated' -ForegroundColor Green
