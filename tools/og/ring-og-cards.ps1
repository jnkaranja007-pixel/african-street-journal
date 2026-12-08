#Requires -Version 5.1
<#
.SYNOPSIS
  Rings the small countries on the country share cards (og/<cc>.jpg).
.DESCRIPTION
  A link to a country page shows its country card. Gambia, Rwanda, Togo and the other
  small countries are a few green pixels on it, and the island states are not drawn at
  all, so in a WhatsApp preview the reader cannot see where the story is. Story cards
  have rung such countries since Dec 2026 (scripts/share-image.ps1); this gives the
  country cards the same lime ring.

  Run once after tools/og/make-og-cards.js redraws the cards. It is safe to run again: a
  card that has its ring already is left alone (the ring reads as a large country).
    powershell -File tools/og/ring-og-cards.ps1
#>
$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
. (Join-Path $root 'scripts\share-image.ps1')
if (-not (Initialize-ShareImage)) { throw 'System.Drawing is needed' }

$codec = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' } | Select-Object -First 1
$rung = @()
foreach ($file in Get-ChildItem (Join-Path $root 'og') -Filter '*.jpg') {
  $code = $file.BaseName
  $bmp = New-Object Drawing.Bitmap(1200, 630)
  $g = [Drawing.Graphics]::FromImage($bmp)
  try {
    # Copy the card into memory first, so the file is free to be written over.
    $src = [Drawing.Image]::FromFile($file.FullName)
    try { $g.DrawImage($src, 0, 0, 1200, 630) } finally { $src.Dispose() }
    if (Add-ShareCountryRing $g $bmp $code $root ($bmp.GetPixel(20, 20))) {
      $params = New-Object Drawing.Imaging.EncoderParameters(1)
      $params.Param[0] = New-Object Drawing.Imaging.EncoderParameter([Drawing.Imaging.Encoder]::Quality, [long]88)
      $bmp.Save($file.FullName, $codec, $params)
      $params.Dispose()
      $rung += $code
    }
  } finally { $g.Dispose(); $bmp.Dispose() }
}
Write-Host "Rung $($rung.Count) cards: $($rung -join ' ')"
