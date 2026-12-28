#Requires -Version 5.1
<#
.SYNOPSIS
  Checks the seaports in the Atlas: a name a reader knows, and the big ports first.
.DESCRIPTION
  No network. It runs the two steps of build-country-facts.ps1 that order and name the
  ports on made-up lists, then reads the 55 published files (data/facts/<cc>.js).
#>
param([string]$Root = '')
$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Split-Path $PSScriptRoot -Parent }
$utf8 = New-Object Text.UTF8Encoding($false)
$checks = 0; $failed = 0
function Test-That([string]$What, [bool]$Ok) { $script:checks++; if (-not $Ok) { $script:failed++; Write-Host "FAIL $What" -ForegroundColor Red } }

$known = ([IO.File]::ReadAllText((Join-Path $Root 'data/port-names.json'), $utf8) | ConvertFrom-Json).names
$old = @($known.PSObject.Properties | ForEach-Object { $_.Name })
Test-That 'the list of names is there' ($old.Count -ge 50)
# A new name that is itself an old one would be changed twice.
foreach ($p in $known.PSObject.Properties) { Test-That "'$($p.Value)' is a last name, not a step on the way" (-not @($old | Where-Object { $_ -ceq $p.Value }).Count) }

# The builder's own steps, cut out of the script.
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'build-country-facts.ps1'), [ref]$null, [ref]$null)
$cut = { param($Of, $Has) $ast.FindAll({ param($n) $n -is $Of -and $n.Extent.Text.Contains($Has) }, $true) | Sort-Object { $_.Extent.Text.Length } | Select-Object -First 1 }
$big = & $cut ([Management.Automation.Language.AssignmentStatementAst]) '$BIG_PORTS ='
$name = & $cut ([Management.Automation.Language.ForEachStatementAst]) '$facts[$cc].ports = @(foreach'
$sort = & $cut ([Management.Automation.Language.AssignmentStatementAst]) 'Select-Object -First $MaxPorts'
Test-That 'the builder still orders and names the ports' ($big -and $name -and $sort)
if ($big -and $name -and $sort) {
  . ([scriptblock]::Create($big.Extent.Text))
  function Get-SortKey([string]$Text) { return $Text }
  $MaxPorts = 3; $cc = 'mz'; $main = 'Maputo'
  $byCountry = @{ mz = @(
      @{ name = 'Beira'; size = 'Medium'; rank = 3 }, @{ name = 'Chinde'; size = 'Small'; rank = 2 }, @{ name = 'Ibo'; size = 'Very Small'; rank = 1 },
      @{ name = 'Maputo'; size = 'Medium'; rank = 3 }, @{ name = 'Nacala'; size = 'Small'; rank = 2 }) }
  . ([scriptblock]::Create($sort.Extent.Text))
  $order = @($list | ForEach-Object { $_.name }) -join ','
  Test-That "the main port, then the big ones: $order" ($order -eq 'Maputo,Nacala,Beira')

  $portNames = $known
  $COUNTRIES = [ordered]@{ er = 1; ke = 1; ml = 1 }
  $facts = @{ er = @{ ports = @([ordered]@{ name = 'Mitsiwa Harbor'; size = 'Small'; lat = 15.6; lon = 39.5 }) }
              ke = @{ ports = @([pscustomobject]@{ name = 'Mombasa'; size = 'Medium'; lat = -4.1; lon = 39.7 }) }; ml = @{ ports = @() } }
  . ([scriptblock]::Create($name.Extent.Text))
  Test-That 'a chart name becomes the known one' ($facts.er.ports[0].name -eq 'Massawa' -and $facts.er.ports[0].lat -eq 15.6)
  Test-That 'any other name stays' ($facts.ke.ports[0].name -eq 'Mombasa' -and $facts.ke.ports[0].size -eq 'Medium')
  Test-That 'a country without a port has an empty list' (@($facts.ml.ports).Count -eq 0)
}

$files = @(Get-ChildItem (Join-Path $Root 'data/facts') -Filter '*.js')
Test-That "55 countries: $($files.Count)" ($files.Count -eq 55)
foreach ($f in $files) {
  $m = [regex]::Match([IO.File]::ReadAllText($f.FullName, $utf8), '"ports":(\[.*?\])', 'Singleline')
  $names = @(if ($m.Success) { ($m.Groups[1].Value | ConvertFrom-Json) | ForEach-Object { if ($_) { [string]$_.name } } })
  Test-That "$($f.BaseName) has no chart name: $($names -join ', ')" (-not @($names | Where-Object { $old -ccontains $_ }).Count)
  Test-That "$($f.BaseName) lists no port twice" (@($names | Select-Object -Unique).Count -eq $names.Count)
}
if ($failed) { Write-Host "[port-names] $failed of $checks checks failed." -ForegroundColor Red; exit 1 }
Write-Host "[port-names] OK - $checks checks"
