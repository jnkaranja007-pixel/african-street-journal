#Requires -Version 5.1
<#
.SYNOPSIS
  Makes the paper's file photos (photos/*.jpg) from the list in data/photos.json.
.DESCRIPTION
  Story pages show a file photo when a story names a country's central bank, its
  parliament or its capital (scripts/build-static-pages.ps1, Get-StoryPhoto). The photos
  are freely licensed pictures of buildings and cities from Wikimedia Commons, chosen by
  hand in Dec 2026 from the images Wikidata gives each capital, central bank and
  legislature: no people as the subject, no logos, and only where the picture shows the
  place it is filed under. Each entry carries its author, licence and source page, which
  the caption prints.

  Each photo is cropped to 16:9 from its centre and saved at 720 x 405, about 45 KB, so a
  reader pays little data for it; readers on Save-Data or 2G/3G do not load it at all.
  Photos already in photos/ are left alone. Commons asks automated clients to name
  themselves and go slowly, so the script waits between downloads.
    powershell -ExecutionPolicy Bypass -File tools/photos/fetch-photos.ps1
    powershell -ExecutionPolicy Bypass -File tools/photos/fetch-photos.ps1 -Cache <folder of <id>.jpg originals>
#>
param([string]$Cache = '')
$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
Add-Type -AssemblyName System.Drawing
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$list = [IO.File]::ReadAllText((Join-Path $root 'data\photos.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
$outDir = Join-Path $root 'photos'
New-Item -ItemType Directory -Force -Path $outDir | Out-Null
$codec = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' } | Select-Object -First 1
$tmp = Join-Path ([IO.Path]::GetTempPath()) 'asj-photo.jpg'
$made = 0; $seen = @{}
foreach ($c in $list.PSObject.Properties) {
  foreach ($k in $c.Value.PSObject.Properties) {
    $e = $k.Value
    $out = Join-Path $root $e.file
    if ($seen.ContainsKey($e.file) -or (Test-Path $out)) { continue }
    $seen[$e.file] = $true
    $id = [IO.Path]::GetFileNameWithoutExtension($e.file)
    $src = if ($Cache) { Join-Path $Cache "$id.jpg" } else { '' }
    if (-not $src -or -not (Test-Path $src)) {
      Invoke-WebRequest -Uri $e.thumb -OutFile $tmp -UserAgent 'ASJ-photos/1.0 (https://africanstreetjournal.com; hello@africanstreetjournal.com)' -UseBasicParsing
      Start-Sleep -Seconds 1
      $src = $tmp
    }
    $img = [Drawing.Image]::FromFile($src)
    try {
      # The largest 16:9 frame in the middle of the picture.
      $w = $img.Width; $h = [int][Math]::Round($w * 9 / 16)
      if ($h -gt $img.Height) { $h = $img.Height; $w = [int][Math]::Round($h * 16 / 9) }
      $sx = [int](($img.Width - $w) / 2); $sy = [int](($img.Height - $h) / 2)
      $bmp = New-Object Drawing.Bitmap(720, 405)
      $g = [Drawing.Graphics]::FromImage($bmp)
      $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
      $g.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::HighQuality
      $g.DrawImage($img, (New-Object Drawing.Rectangle(0, 0, 720, 405)), (New-Object Drawing.Rectangle($sx, $sy, $w, $h)), [Drawing.GraphicsUnit]::Pixel)
      $p = New-Object Drawing.Imaging.EncoderParameters(1)
      $p.Param[0] = New-Object Drawing.Imaging.EncoderParameter([Drawing.Imaging.Encoder]::Quality, [long]60)
      $bmp.Save($out, $codec, $p)
      $p.Dispose(); $g.Dispose(); $bmp.Dispose()
      $made++
    } finally { $img.Dispose() }
  }
}
Write-Host "[photos] $made made, $((Get-ChildItem $outDir -Filter *.jpg).Count) in photos/"
