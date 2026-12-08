#Requires -Version 5.1
<#
.SYNOPSIS
  Makes the paper's file photos (photos/**/*.jpg) from the lists in data/photos.json and
  data/photos-more.json.
.DESCRIPTION
  Story pages show a file photo when a story names what the photo shows
  (scripts/build-static-pages.ps1, Get-StoryPhoto). data/photos.json holds each country's
  central bank, parliament and capital; data/photos-more.json adds portraits of named
  public figures, other cities, and the main airports, ports, stock exchanges, dams, mines,
  universities and hospitals, plus a farm and a fuel station per country. All are freely
  licensed pictures from Wikimedia Commons, chosen by hand in Dec 2026: only where the
  picture shows what it is filed under, no logos, no maps, no crowds of private people.
  Each entry carries its author, licence and source page, which the caption prints.

  A wide photo is cropped to 16:9 from its centre and saved at 720 x 405, about 45 KB; a
  portrait is cropped to 4:5 from near the top of the frame (where the face is) and saved
  at 400 x 500, about 25 KB. Readers on Save-Data or 2G/3G do not load them at all.
  Photos already on disk are left alone. Commons asks automated clients to name
  themselves and go slowly, so the script waits between downloads.
    powershell -ExecutionPolicy Bypass -File tools/photos/fetch-photos.ps1
    powershell -ExecutionPolicy Bypass -File tools/photos/fetch-photos.ps1 -Cache <folder of <id>.jpg originals>
#>
param([string]$Cache = '')
$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Add-Type -AssemblyName System.Drawing
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$codec = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' } | Select-Object -First 1
$tmp = Join-Path ([IO.Path]::GetTempPath()) 'asj-photo.jpg'

# Every photo entry from both lists: photos.json is keyed by country, then by role.
$entries = [System.Collections.Generic.List[object]]::new()
$list = [IO.File]::ReadAllText((Join-Path $root 'data\photos.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
foreach ($c in $list.PSObject.Properties) { foreach ($k in $c.Value.PSObject.Properties) { $entries.Add($k.Value) } }
$morePath = Join-Path $root 'data\photos-more.json'
if (Test-Path $morePath) {
  $more = [IO.File]::ReadAllText($morePath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  foreach ($e in $more) { $entries.Add($e) }
}

$made = 0; $seen = @{}
foreach ($e in $entries) {
  $out = Join-Path $root $e.file
  if ($seen.ContainsKey($e.file) -or (Test-Path $out)) { continue }
  $seen[$e.file] = $true
  $dir = Split-Path $out -Parent
  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
  $id = [IO.Path]::GetFileNameWithoutExtension($e.file)
  $src = if ($Cache) { Join-Path $Cache "$id.jpg" } else { '' }
  if (-not $src -or -not (Test-Path $src)) {
    Invoke-WebRequest -Uri $e.thumb -OutFile $tmp -UserAgent 'ASJ-photos/1.0 (https://africanstreetjournal.com; hello@africanstreetjournal.com)' -UseBasicParsing
    Start-Sleep -Seconds 1
    $src = $tmp
  }
  $img = [Drawing.Image]::FromFile($src)
  try {
    # Crop and output sizes get their own names: PowerShell variables ignore case, so an
    # output width called $W would be overwritten by a crop width called $w.
    if ($e.shape -eq 'portrait') {
      # The largest 4:5 frame across the picture, a little below its top edge.
      $outW = 400; $outH = 500
      $cropW = $img.Width; $cropH = [int][Math]::Round($cropW * 5 / 4)
      if ($cropH -gt $img.Height) { $cropH = $img.Height; $cropW = [int][Math]::Round($cropH * 4 / 5) }
      $sx = [int](($img.Width - $cropW) / 2); $sy = [int](($img.Height - $cropH) * 0.15)
    } else {
      # The largest 16:9 frame in the middle of the picture.
      $outW = 720; $outH = 405
      $cropW = $img.Width; $cropH = [int][Math]::Round($cropW * 9 / 16)
      if ($cropH -gt $img.Height) { $cropH = $img.Height; $cropW = [int][Math]::Round($cropH * 16 / 9) }
      $sx = [int](($img.Width - $cropW) / 2); $sy = [int](($img.Height - $cropH) / 2)
    }
    $bmp = New-Object Drawing.Bitmap($outW, $outH)
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.DrawImage($img, (New-Object Drawing.Rectangle(0, 0, $outW, $outH)), (New-Object Drawing.Rectangle($sx, $sy, $cropW, $cropH)), [Drawing.GraphicsUnit]::Pixel)
    $p = New-Object Drawing.Imaging.EncoderParameters(1)
    $p.Param[0] = New-Object Drawing.Imaging.EncoderParameter([Drawing.Imaging.Encoder]::Quality, [long]60)
    $bmp.Save($out, $codec, $p)
    $p.Dispose(); $g.Dispose(); $bmp.Dispose()
    $made++
  } finally { $img.Dispose() }
}
$total = @(Get-ChildItem (Join-Path $root 'photos') -Filter *.jpg -Recurse).Count
Write-Host "[photos] $made made, $total in photos/"
