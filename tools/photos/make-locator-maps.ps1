#Requires -Version 5.1
<#
.SYNOPSIS
  Draws a locator map for each country (photos/map-<cc>.jpg, 1200 x 675): the country in
  the paper's green among its neighbours, with a small whole-Africa inset.
.DESCRIPTION
  A story about deaths, attacks, floods or disease gets no file photo, so a sunny skyline
  never sits beside a tragedy (scripts/build-static-pages.ps1, $photoHarm). Until Dec 2026
  those stories, about one in ten, ran with no picture at all; the owner wants every story
  illustrated, and a map is what a newspaper runs beside such a story: it says where, and
  claims nothing about what happened.

  Drawn from the front-page map's own outlines (data/app-core.js), so the borders match
  the site's map, and with System.Drawing, so nothing needs installing. Run it again only
  when the map data changes:
    powershell -NoProfile -ExecutionPolicy Bypass -File tools/photos/make-locator-maps.ps1
#>
param([string]$Only = '')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
$src = [IO.File]::ReadAllText((Join-Path $root 'data\app-core.js'))
$inv = [Globalization.CultureInfo]::InvariantCulture

# Country names as app.js writes them (the page builder reads the same list).
$names = @{}
$appJs = [IO.File]::ReadAllText((Join-Path $root 'app.js'))
foreach ($m in [regex]::Matches($appJs, "(?m)^\s{2}([a-z]{2}):\s*\{\s*name:\s*(['""])(.*?)\2,")) { $names[$m.Groups[1].Value] = $m.Groups[3].Value }
if ($names.Count -lt 55) { throw "only $($names.Count) country names found in app.js" }
# Every country's outline as polygons in the map's own units (about 0-1050 each way).
$shapes = [ordered]@{}
foreach ($m in [regex]::Matches($src, '"id":"([a-z]{2})","d":"([^"]*)"[^}]*?"cx":(-?[\d.]+),"cy":(-?[\d.]+)')) {
  $polys = New-Object System.Collections.Generic.List[object]
  foreach ($sub in [regex]::Matches($m.Groups[2].Value, 'M[^MZ]*Z?')) {
    $pts = New-Object System.Collections.Generic.List[System.Drawing.PointF]
    foreach ($p in [regex]::Matches($sub.Value, '(-?[\d.]+),(-?[\d.]+)')) {
      $pts.Add((New-Object System.Drawing.PointF([single][double]::Parse($p.Groups[1].Value, $inv), [single][double]::Parse($p.Groups[2].Value, $inv))))
    }
    if ($pts.Count -ge 1) { $polys.Add($pts.ToArray()) }
  }
  $shapes[$m.Groups[1].Value] = @{ polys = $polys; cx = [double]::Parse($m.Groups[3].Value, $inv); cy = [double]::Parse($m.Groups[4].Value, $inv) }
}
if ($shapes.Count -lt 50) { throw "only $($shapes.Count) country outlines found in data/app-core.js" }

function Get-Bounds($polys) {
  $x0 = [double]::MaxValue; $y0 = [double]::MaxValue; $x1 = [double]::MinValue; $y1 = [double]::MinValue
  foreach ($poly in $polys) { foreach ($pt in $poly) {
    if ($pt.X -lt $x0) { $x0 = $pt.X }; if ($pt.X -gt $x1) { $x1 = $pt.X }
    if ($pt.Y -lt $y0) { $y0 = $pt.Y }; if ($pt.Y -gt $y1) { $y1 = $pt.Y } } }
  return @{ x0 = $x0; y0 = $y0; x1 = $x1; y1 = $y1 }
}
$all = New-Object System.Collections.Generic.List[object]
foreach ($s in $shapes.Values) { foreach ($poly in $s.polys) { $all.Add($poly) } }
$africa = Get-Bounds $all

# The paper's dark palette.
$ocean = [Drawing.Color]::FromArgb(19, 21, 20)
$land = [Drawing.Color]::FromArgb(44, 48, 46)
$edge = [Drawing.Color]::FromArgb(74, 80, 77)
$green = [Drawing.Color]::FromArgb(95, 191, 106)
$greenEdge = [Drawing.Color]::FromArgb(150, 220, 150)
$W = 1200; $H = 675

function Add-Shape($Graphics, $Polys, [double]$Scale, [double]$Ox, [double]$Oy, $Brush, $Pen) {
  foreach ($poly in $Polys) {
    if ($poly.Count -lt 3) { continue }
    $pts = New-Object 'System.Drawing.PointF[]' $poly.Count
    for ($i = 0; $i -lt $poly.Count; $i++) { $pts[$i] = New-Object System.Drawing.PointF([single](($poly[$i].X - $Ox) * $Scale), [single](($poly[$i].Y - $Oy) * $Scale)) }
    if ($Brush) { $Graphics.FillPolygon($Brush, $pts) }
    if ($Pen) { $Graphics.DrawPolygon($Pen, $pts) }
  }
}

$codec = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' } | Select-Object -First 1
$outDir = Join-Path $root 'photos'
$made = 0
foreach ($code in $shapes.Keys) {
  if ($Only -and ($Only -split ',') -notcontains $code) { continue }
  $s = $shapes[$code]
  $b = Get-Bounds $s.polys
  $bw = [Math]::Max(1.0, $b.x1 - $b.x0); $bh = [Math]::Max(1.0, $b.y1 - $b.y0)
  # The country fills about half the height, with at least 300 units shown so a small
  # country keeps its neighbours, and never more than Africa itself.
  $viewH = [Math]::Max(300.0, [Math]::Max($bh / 0.5, ($bw / 0.5) * $H / $W))
  $viewH = [Math]::Min($viewH, ($africa.y1 - $africa.y0) * 1.04)
  $viewW = $viewH * $W / $H
  $mx = ($b.x0 + $b.x1) / 2.0; $my = ($b.y0 + $b.y1) / 2.0
  if ($s.polys.Count -eq 0 -or $bw -lt 2) { $mx = $s.cx; $my = $s.cy }
  $ox = $mx - $viewW / 2.0; $oy = $my - $viewH / 2.0
  $scale = $H / $viewH

  $bmp = New-Object Drawing.Bitmap($W, $H)
  $g = [Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $g.Clear($ocean)
  $landBrush = New-Object Drawing.SolidBrush($land)
  $edgePen = New-Object Drawing.Pen($edge, 1.6)
  $edgePen.LineJoin = [Drawing.Drawing2D.LineJoin]::Round
  # The country's fill goes down first and its neighbours over it, so a country inside it
  # (Lesotho in South Africa) stays grey; its outline goes on last.
  $greenBrush = New-Object Drawing.SolidBrush($green)
  $greenPen = New-Object Drawing.Pen($greenEdge, 2.0)
  $greenPen.LineJoin = [Drawing.Drawing2D.LineJoin]::Round
  Add-Shape $g $s.polys $scale $ox $oy $greenBrush $null
  foreach ($k in $shapes.Keys) { if ($k -ne $code) { Add-Shape $g $shapes[$k].polys $scale $ox $oy $landBrush $edgePen } }
  Add-Shape $g $s.polys $scale $ox $oy $null $greenPen
  # An island state or a thin country (Gambia, Cabo Verde) gets a ring, so it is found at
  # a glance: under 3,000 square pixels of land on the map.
  $area = 0.0
  foreach ($poly in $s.polys) {
    $a = 0.0
    for ($i = 0; $i -lt $poly.Count; $i++) { $q = $poly[($i + 1) % $poly.Count]; $a += $poly[$i].X * $q.Y - $q.X * $poly[$i].Y }
    $area += [Math]::Abs($a) / 2.0
  }
  $px = [Math]::Max($bw, $bh) * $scale
  if ($area * $scale * $scale -lt 3000) {
    $rad = [Math]::Max(34.0, $px / 2.0 + 20.0)
    $cx = ($mx - $ox) * $scale; $cy = ($my - $oy) * $scale
    $ring = New-Object Drawing.Pen($green, 5.0)
    $g.DrawEllipse($ring, [single]($cx - $rad), [single]($cy - $rad), [single](2 * $rad), [single](2 * $rad))
    $ring.Dispose()
  }

  # Inset: the whole continent, top left, with this country in green.
  $iw = 190.0; $ih = 200.0; $ix = 28.0; $iy = 26.0
  $is = [Math]::Min(($iw - 16) / ($africa.x1 - $africa.x0), ($ih - 16) / ($africa.y1 - $africa.y0))
  $panel = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(235, 19, 21, 20))
  $g.FillRectangle($panel, [single]$ix, [single]$iy, [single]$iw, [single]$ih)
  $panelPen = New-Object Drawing.Pen($edge, 1.5)
  $g.DrawRectangle($panelPen, [single]$ix, [single]$iy, [single]$iw, [single]$ih)
  $state = $g.Save()
  $g.SetClip((New-Object Drawing.RectangleF([single]($ix + 1), [single]($iy + 1), [single]($iw - 2), [single]($ih - 2))))
  $g.TranslateTransform([single]($ix + 8 + (($iw - 16) - ($africa.x1 - $africa.x0) * $is) / 2.0), [single]($iy + 8 + (($ih - 16) - ($africa.y1 - $africa.y0) * $is) / 2.0))
  $insetLand = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(62, 67, 64))
  foreach ($k in $shapes.Keys) { if ($k -ne $code) { Add-Shape $g $shapes[$k].polys $is $africa.x0 $africa.y0 $insetLand $null } }
  Add-Shape $g $s.polys $is $africa.x0 $africa.y0 $greenBrush $null
  # The area the big map shows, outlined on the inset.
  $vx = ($ox - $africa.x0) * $is; $vy = ($oy - $africa.y0) * $is
  if ($viewH -lt ($africa.y1 - $africa.y0)) {
    $vPen = New-Object Drawing.Pen([Drawing.Color]::FromArgb(200, 230, 226, 220), 1.4)
    $g.DrawRectangle($vPen, [single]$vx, [single]$vy, [single]($viewW * $is), [single]($viewH * $is))
    $vPen.Dispose()
  }
  if ([Math]::Max($bw, $bh) * $is -lt 6) {
    $dot = New-Object Drawing.Pen($green, 2.5)
    $g.DrawEllipse($dot, [single](($mx - $africa.x0) * $is - 7), [single](($my - $africa.y0) * $is - 7), 14, 14)
    $dot.Dispose()
  }
  $g.Restore($state)
  $g.ResetClip()

  # The country's name, bottom left, on a dark band so it reads over land or sea.
  $nameFont = New-Object Drawing.Font('Georgia', [single]40, [Drawing.FontStyle]::Bold, [Drawing.GraphicsUnit]::Pixel)
  $g.TextRenderingHint = [Drawing.Text.TextRenderingHint]::AntiAlias
  $label = [string]$names[$code]
  $tw = $g.MeasureString($label, $nameFont).Width
  $band = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(225, 19, 21, 20))
  $g.FillRectangle($band, [single]28, [single]($H - 92), [single]($tw + 36), [single]64)
  $g.FillRectangle($greenBrush, [single]28, [single]($H - 92), [single]6, [single]64)
  $nameBrush = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(244, 241, 234))
  $g.DrawString($label, $nameFont, $nameBrush, [single]48, [single]($H - 84))
  $nameFont.Dispose(); $band.Dispose(); $nameBrush.Dispose()

  $out = Join-Path $outDir "map-$code.jpg"
  $params = New-Object Drawing.Imaging.EncoderParameters(1)
  $params.Param[0] = New-Object Drawing.Imaging.EncoderParameter([Drawing.Imaging.Encoder]::Quality, [long]80)
  $bmp.Save($out, $codec, $params)
  $params.Dispose(); $insetLand.Dispose(); $panel.Dispose(); $panelPen.Dispose()
  $landBrush.Dispose(); $edgePen.Dispose(); $greenBrush.Dispose(); $greenPen.Dispose(); $g.Dispose(); $bmp.Dispose()
  $made++
}
Write-Host "[maps] $made locator maps in photos/"
