#Requires -Version 5.1
<#
.SYNOPSIS
  A story's own share image: the country's card (og/<cc>.jpg) with the headline in
  place of the country name.
.DESCRIPTION
  Every story shared to WhatsApp, X or Telegram used to show the same picture as every
  other story from its country, so a feed of ASJ links read as one post repeated. The
  headline in the image is what makes a link worth opening when the preview is all a
  reader sees.

  Drawn with System.Drawing, which Windows PowerShell 5.1 and PowerShell 7 on Windows
  both have, so the desk's runner needs nothing installed. The left of the country card
  is flat background down to the wordmark; the map starts at x=696 (Cabo Verde's
  islands at 648), so the cover stops short of it.
#>

$script:ShareImageReady = $null
function Initialize-ShareImage {
  if ($null -ne $script:ShareImageReady) { return $script:ShareImageReady }
  try {
    Add-Type -AssemblyName System.Drawing -ErrorAction Stop
    $script:ShareImageReady = $true
  } catch {
    Write-Host "[share-image] System.Drawing unavailable, stories keep the country image: $($_.Exception.Message)"
    $script:ShareImageReady = $false
  }
  return $script:ShareImageReady
}

function Get-ShareFont([string[]]$Families, [single]$Size, [Drawing.FontStyle]$Style) {
  foreach ($name in $Families) {
    try {
      $f = New-Object Drawing.Font($name, $Size, $Style, [Drawing.GraphicsUnit]::Pixel)
      if ($f.Name -eq $name) { return $f }
      $f.Dispose()
    } catch {}
  }
  return New-Object Drawing.Font([Drawing.FontFamily]::GenericSerif, $Size, $Style, [Drawing.GraphicsUnit]::Pixel)
}

# Greedy word wrap at one font size; $null when a single word is wider than the box.
function Split-ShareLines($Graphics, $Font, [string]$Text, [single]$Width, $Format) {
  $lines = New-Object System.Collections.Generic.List[string]
  $line = ''
  foreach ($word in ($Text -split '\s+' | Where-Object { $_ })) {
    $try = if ($line) { "$line $word" } else { $word }
    if ($Graphics.MeasureString($try, $Font, 4000, $Format).Width -le $Width) { $line = $try; continue }
    if (-not $line) { return $null }
    $lines.Add($line)
    $line = $word
    if ($Graphics.MeasureString($line, $Font, 4000, $Format).Width -gt $Width) { return $null }
  }
  if ($line) { $lines.Add($line) }
  return ,$lines
}

# Where the story's country is on the card. A small country - Gambia, Rwanda, Togo,
# Lesotho - is a few green pixels that vanish in a WhatsApp preview, and an island state
# (Seychelles, Mauritius, Comoros, Cabo Verde, Sao Tome) is not drawn on its card at all,
# so the card rings it in the map's lime (Dec 2026).
# - Get-ShareCountryBox: the box round the green pixels of the country card's map
#   (x 640 and right), measured once per card per run.
# - Get-ShareCountrySpot: for a card with no green, the country's centre from the map
#   data (data/app-core.js cx, cy), placed with the scale measured on five large
#   countries' cards in Dec 2026: x = 668.2 + 0.5024 mx, y = 38.3 + 0.5486 my (within 7px).
$script:ShareCountryBox = @{}
function Get-ShareCountryBox($Bitmap, [string]$Code) {
  if ($script:ShareCountryBox.ContainsKey($Code)) { return $script:ShareCountryBox[$Code] }
  $box = $null
  $rect = New-Object Drawing.Rectangle(640, 30, 560, 580)
  $data = $Bitmap.LockBits($rect, [Drawing.Imaging.ImageLockMode]::ReadOnly, [Drawing.Imaging.PixelFormat]::Format24bppRgb)
  try {
    $stride = $data.Stride
    $bytes = New-Object byte[] ($stride * $rect.Height)
    [Runtime.InteropServices.Marshal]::Copy($data.Scan0, $bytes, 0, $bytes.Length)
    $minX = 9999; $minY = 9999; $maxX = -1; $maxY = -1
    for ($y = 0; $y -lt $rect.Height; $y += 2) {
      $row = $y * $stride
      for ($x = 0; $x -lt $rect.Width; $x += 2) {
        $i = $row + $x * 3
        $b = $bytes[$i]; $gr = $bytes[$i + 1]; $r = $bytes[$i + 2]
        if ($gr -gt 140 -and ($gr - $r) -gt 45 -and ($gr - $b) -gt 35) {
          if ($x -lt $minX) { $minX = $x }; if ($x -gt $maxX) { $maxX = $x }
          if ($y -lt $minY) { $minY = $y }; if ($y -gt $maxY) { $maxY = $y }
        }
      }
    }
    if ($maxX -ge 0) {
      $w = $maxX - $minX + 2; $h = $maxY - $minY + 2
      $box = @{ x = 640 + $minX + $w / 2.0; y = 30 + $minY + $h / 2.0; size = [double][Math]::Max($w, $h) }
    }
  } finally { $Bitmap.UnlockBits($data) }
  $script:ShareCountryBox[$Code] = $box
  return $box
}
$script:ShareGeo = $null
function Get-ShareCountrySpot([string]$Root, [string]$Code) {
  if ($null -eq $script:ShareGeo) {
    $script:ShareGeo = @{}
    try {
      $src = [IO.File]::ReadAllText((Join-Path $Root 'data\app-core.js'))
      foreach ($m in [regex]::Matches($src, '"id":"([a-z]{2})","d":"[^"]*"[^}]*?"cx":(-?[\d.]+),"cy":(-?[\d.]+)')) {
        $script:ShareGeo[$m.Groups[1].Value] = @{ x = 668.2 + 0.5024 * [double]$m.Groups[2].Value; y = 38.3 + 0.5486 * [double]$m.Groups[3].Value; size = 0.0 }
      }
    } catch { Write-Host "[share-image] map data unreadable: $($_.Exception.Message)" }
  }
  return $script:ShareGeo[$Code]
}
# A ring round a country too small to see in a preview (under 40px across), drawn on a
# 1200 x 630 card whose map is the country card's. Mauritius lies just off the card's
# right edge, so the ring is kept on the card. A card that already has its ring (the
# country cards carry one since Dec 2026) reads as large, because the ring is lime too,
# and is left alone. Returns $true when it drew a ring.
function Add-ShareCountryRing($Graphics, $Bitmap, [string]$Code, [string]$Root, $Background) {
  $spot = Get-ShareCountryBox $Bitmap $Code
  if (-not $spot) { $spot = Get-ShareCountrySpot $Root $Code }
  if (-not $spot -or $spot.size -ge 40) { return $false }
  $Graphics.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::AntiAlias
  $rad = [Math]::Max(22.0, $spot.size / 2.0 + 14.0)
  $cx = [Math]::Min($spot.x, 1200 - $rad - 6); $cy = $spot.y
  $halo = New-Object Drawing.Pen($Background, 9.0)
  $Graphics.DrawEllipse($halo, [single]($cx - $rad), [single]($cy - $rad), [single](2 * $rad), [single](2 * $rad))
  $halo.Dispose()
  $ring = New-Object Drawing.Pen([Drawing.Color]::FromArgb(134, 207, 85), 4.0)
  $Graphics.DrawEllipse($ring, [single]($cx - $rad), [single]($cy - $rad), [single](2 * $rad), [single](2 * $rad))
  $ring.Dispose()
  return $true
}

function New-StoryShareImage([string]$BasePath, [string]$OutPath, [string]$Code, [string]$Kicker, [string]$Headline) {
  if (-not (Initialize-ShareImage)) { return $false }
  if (-not (Test-Path $BasePath) -or -not $Headline) { return $false }
  $base = $null; $bmp = $null; $g = $null
  try {
    $base = [Drawing.Image]::FromFile($BasePath)
    $bmp = New-Object Drawing.Bitmap(1200, 630)
    $g = [Drawing.Graphics]::FromImage($bmp)
    $g.DrawImage($base, 0, 0, 1200, 630)
    $bg = $bmp.GetPixel(20, 20)
    # Cabo Verde's card rings its islands from x=632, so the cover stops just short (the
    # card's own text ends at x=627).
    $coverRight = if ($Code -eq 'cv') { 631 } else { 652 }
    $brush = New-Object Drawing.SolidBrush($bg)
    $g.FillRectangle($brush, 0, 40, $coverRight, 250)
    $g.FillRectangle($brush, 0, 290, 690, 200)
    $brush.Dispose()
    $g.TextRenderingHint = [Drawing.Text.TextRenderingHint]::AntiAlias
    $g.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $fmt = [Drawing.StringFormat]::GenericTypographic

    [void](Add-ShareCountryRing $g $bmp $Code (Split-Path (Split-Path $BasePath -Parent) -Parent) $bg)

    # Kicker, spaced like the card's own "TODAY'S DESK".
    $kFont = Get-ShareFont @('Consolas', 'Courier New') 22 ([Drawing.FontStyle]::Regular)
    $kBrush = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(95, 191, 106))
    # GenericTypographic measures a space as nothing, so a space advances one cell.
    $cell = $g.MeasureString('M', $kFont, 400, $fmt).Width
    $x = 80.0
    foreach ($ch in $Kicker.ToUpperInvariant().ToCharArray()) {
      $s = [string]$ch
      if ($s -ne ' ') { $g.DrawString($s, $kFont, $kBrush, $x, 72, $fmt) }
      $x += $cell + 4.6
      if ($x -gt 620) { break }
    }
    $kFont.Dispose(); $kBrush.Dispose()

    # The largest headline size that fits the box (540 x 350) in at most five lines.
    $boxW = 540.0; $boxH = 350.0
    $font = $null; $lines = $null; $lineH = 0
    foreach ($size in 66, 60, 56, 52, 48, 44, 40, 36) {
      $f = Get-ShareFont @('Georgia', 'Times New Roman') $size ([Drawing.FontStyle]::Bold)
      $l = Split-ShareLines $g $f $Headline $boxW $fmt
      $h = $size * 1.14
      if ($l -and $l.Count -le 5 -and ($l.Count * $h) -le $boxH) { $font = $f; $lines = $l; $lineH = $h; break }
      $f.Dispose()
    }
    if (-not $font) { return $false }
    $hBrush = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(244, 241, 234))
    $y = 122.0
    foreach ($ln in $lines) { $g.DrawString($ln, $font, $hBrush, 78, $y, $fmt); $y += $lineH }
    $font.Dispose(); $hBrush.Dispose()

    $codec = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' } | Select-Object -First 1
    $params = New-Object Drawing.Imaging.EncoderParameters(1)
    $params.Param[0] = New-Object Drawing.Imaging.EncoderParameter([Drawing.Imaging.Encoder]::Quality, [long]62)
    $bmp.Save($OutPath, $codec, $params)
    $params.Dispose()
    return $true
  } catch {
    Write-Host "[share-image] $Code : $($_.Exception.Message)"
    return $false
  } finally {
    if ($g) { $g.Dispose() }
    if ($bmp) { $bmp.Dispose() }
    if ($base) { $base.Dispose() }
  }
}
