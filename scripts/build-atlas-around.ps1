#Requires -Version 5.1
<#
.SYNOPSIS
  Builds data/atlas-around.json: the land beyond Africa that a country's Atlas shows.
.DESCRIPTION
  The Atlas draws a country with its neighbours and the sea around it. Africa's own
  outlines come from data/locator.json; this file is the rest of the land in view: Spain
  across from Morocco, Arabia and the Levant beside Egypt, Yemen across from Djibouti.
  It is one shape with no borders and no names in it: the Atlas is about Africa. Africa's
  big lakes are here too: the country outlines do not leave them out, so Kenya's map showed
  Uganda and Tanzania meeting where Lake Victoria is.

  Coordinates are lon,-lat, as everywhere in the Atlas, rounded to 0.01 degree, thinned
  to one point every -Step degrees and cut to the window below.
.NOTES
  Natural Earth 1:50m admin 0 countries and lakes (public domain). Run by hand; they do not
  change.
#>
param([string]$Source = 'https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/',
      [double]$Step = 0.07, [string]$Out = '')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
if (-not $Out) { $Out = Join-Path $root 'data/atlas-around.json' }
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$inv = [Globalization.CultureInfo]::InvariantCulture
$west = -30.0; $east = 64.0; $south = -42.0; $north = 46.0

function Read-NaturalEarth([string]$Name) {
  $tmp = Join-Path ([IO.Path]::GetTempPath()) "asj-$Name.geojson"
  if (-not (Test-Path $tmp)) { Invoke-WebRequest -UseBasicParsing -Uri "$Source$Name.geojson" -OutFile $tmp }
  return ([IO.File]::ReadAllText($tmp, [Text.Encoding]::UTF8) | ConvertFrom-Json)
}
# A ring as "M31.5,0.2L..." with a point at least every $Every degrees; '' for a sliver.
function Format-Ring($Points, [double]$Every) {
  $line = New-Object System.Collections.Generic.List[string]
  $last = $null
  foreach ($c in $Points) {
    if ($last -and [Math]::Abs($c[0] - $last[0]) -lt $Every -and [Math]::Abs($c[1] - $last[1]) -lt $Every) { continue }
    $last = $c
    $line.Add([Math]::Round([double]$c[0], 2).ToString('0.##', $inv) + ',' + [Math]::Round(-[double]$c[1], 2).ToString('0.##', $inv))
  }
  if ($line.Count -lt 4) { return '' }
  return 'M' + ($line -join 'L') + 'Z'
}
$world = Read-NaturalEarth 'ne_50m_admin_0_countries'

# One edge of the window at a time (Sutherland-Hodgman).
function Limit-Ring($Points, [int]$Axis, [double]$Edge, [bool]$KeepAbove) {
  $kept = New-Object System.Collections.Generic.List[double[]]
  $n = $Points.Count
  for ($i = 0; $i -lt $n; $i++) {
    $a = $Points[$i]; $b = $Points[($i + 1) % $n]
    $ain = if ($KeepAbove) { $a[$Axis] -ge $Edge } else { $a[$Axis] -le $Edge }
    $bin = if ($KeepAbove) { $b[$Axis] -ge $Edge } else { $b[$Axis] -le $Edge }
    if ($ain) { $kept.Add($a) }
    if ($ain -ne $bin) {
      $t = ($Edge - $a[$Axis]) / ($b[$Axis] - $a[$Axis])
      $kept.Add([double[]]@(($a[0] + $t * ($b[0] - $a[0])), ($a[1] + $t * ($b[1] - $a[1]))))
    }
  }
  return ,$kept
}

$sb = New-Object System.Text.StringBuilder
$rings = 0; $points = 0
foreach ($f in $world.features) {
  $p = $f.properties
  if ($p.CONTINENT -eq 'Africa' -or $p.REGION_UN -eq 'Africa') { continue }
  # Not "$polys = if (...) { ,$x }": the assignment takes the comma off again.
  $polys = @($f.geometry.coordinates); if ($f.geometry.type -eq 'Polygon') { $polys = @(,$f.geometry.coordinates) }
  foreach ($poly in $polys) {
    # The outer ring only: a lake in Turkey is not drawn.
    $ring = New-Object System.Collections.Generic.List[double[]]
    foreach ($c in $poly[0]) { $ring.Add([double[]]@([double]$c[0], [double]$c[1])) }
    $xs = $ring | ForEach-Object { $_[0] }; $ys = $ring | ForEach-Object { $_[1] }
    $x = $xs | Measure-Object -Minimum -Maximum; $y = $ys | Measure-Object -Minimum -Maximum
    if ($x.Maximum -lt $west -or $x.Minimum -gt $east -or $y.Maximum -lt $south -or $y.Minimum -gt $north) { continue }
    $ring = Limit-Ring $ring 0 $west $true
    if ($ring.Count) { $ring = Limit-Ring $ring 0 $east $false }
    if ($ring.Count) { $ring = Limit-Ring $ring 1 $south $true }
    if ($ring.Count) { $ring = Limit-Ring $ring 1 $north $false }
    if ($ring.Count -lt 4) { continue }
    $shape = Format-Ring $ring $Step
    if (-not $shape) { continue }
    [void]$sb.Append($shape)
    $rings++; $points += $shape.Split('L').Count
  }
}
$lakes = New-Object System.Text.StringBuilder
$lakeNames = New-Object System.Collections.Generic.List[string]
foreach ($f in (Read-NaturalEarth 'ne_50m_lakes').features) {
  # Not "$polys = if (...) { ,$x }": the assignment takes the comma off again.
  $polys = @($f.geometry.coordinates); if ($f.geometry.type -eq 'Polygon') { $polys = @(,$f.geometry.coordinates) }
  foreach ($poly in $polys) {
    $lon = [double]$poly[0][0][0]; $lat = [double]$poly[0][0][1]
    # In Africa: south of the Mediterranean and west of the Red Sea.
    if ($lon -lt -18 -or $lon -gt 51 -or $lat -lt -35 -or $lat -gt 34 -or ($lat -gt 12.5 -and $lon -gt 35.2 + (30 - $lat) * 0.45)) { continue }
    $shape = Format-Ring $poly[0] 0.03
    if ($shape) { [void]$lakes.Append($shape); $lakeNames.Add([string]$f.properties.name) }
  }
}
$json = '{"v":1,"note":"Land beyond Africa in lon,-lat, for the Atlas, and Africa''s big lakes. Natural Earth 1:50m (public domain); scripts/build-atlas-around.ps1.","d":"' + $sb.ToString() + '","lakes":"' + $lakes.ToString() + '"}'
[IO.File]::WriteAllText($Out, $json, (New-Object Text.UTF8Encoding($false)))
Write-Host "[atlas-around] $rings shapes, $points points, $([Math]::Round($json.Length / 1024)) KB; lakes: $($lakeNames -join ', ')"
