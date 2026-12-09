#Requires -Version 5.1
<#
.SYNOPSIS
  Mends CFA amounts and French-style figures that the desk printed broken.
.DESCRIPTION
  From 23 to 30 Nov 2026 the house-figures rule took only the last group of a French
  spaced amount, so "18 466,1 milliards FCFA" ran as "18 CFA466,1 billion" and
  "2 000 000 FCFA" as "2 000 CFA000". French decimal commas ("1 115,9 billion",
  "25,1 %") also ran as written. ConvertTo-HouseFigures (story-shape.ps1) now writes
  these the paper's way; this script mends the stories already out.

  It scans every JSON string in data/briefs-state.json, data/briefs.js,
  data/briefs-full.js, data/archive/*.js and data/earlier/*.json, and rewrites only the
  broken figures inside a string, through ConvertTo-HouseFigures, leaving the rest of
  the text as it is. The diff is the corrected lines and nothing else. The static pages
  pick the corrected copy up on the desk's next build. No model call.
#>
param([switch]$DryRun)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'story-shape.ps1')

$sp = '[ ' + [char]0x00a0 + [char]0x2009 + [char]0x202f + ']'
$broken = @(
  # "18 CFA466,1 billion", "2 000 CFA000", "1 CFA350"
  ('(?<![\d.,])\d{1,3}(?:' + $sp + '\d{3})*' + $sp + 'CFA\d{3}(?:,\d{1,2})?(?!\d)'),
  # "1 115,9 billion", "2 000 000 FCFA"
  ('(?<![\d.,])\d{1,3}(?:' + $sp + '\d{3})+(?:,\d{1,2})?(?!\d)' + $sp + '?(?:%|million\b|billion\b|trillion\b|FCFA|F\s?CFA|CFAF)'),
  # "25,1 %", "466,1 billion"
  '(?<![\d.,])\d+,\d{1,2}(?!\d)\s?(?:%|million\b|billion\b|trillion\b)',
  # "1.45 billion de dolares" (30 Nov 2026), with or without the accent
  ('(?<![\d.,])\d[\d.,]*(?:\s(?:million|billion|trillion))?\s+de\s+d[o' + [string][char]0x00F3 + ']lares(?:\s+(?:norte-)?americanos|\s+estadunidenses)?(?![\p{L}])'),
  # "18 466,1 milliards FCFA", "21,04 milliards of CFA francs" (9 Dec 2026)
  ('(?<![\d.,])\d{1,3}(?:' + $sp + '\d{3})*(?:,\d{1,2})?' + $sp + 'milliards?\b(?:\s+(?:of|de)\s+(?:CFA\s+francs?|FCFA|F\s?CFA|CFAF)|' + $sp + '(?:FCFA|F\s?CFA|CFAF))?'),
  # "CFA franc 124.5 billion"
  '(?<![\p{L}\p{N}])CFA\s+francs?\s+\d[\d.,]*(?:\s(?:million|billion|trillion))?',
  # "2 052 homes", "96 386 learners"; never a phone number ("0800 722 203")
  ('(?<![\d.,])(?<!\d' + $sp + ')\d{1,3}(?:' + $sp + '\d{3})+(?!\d|,\d)(?!' + $sp + '\d)'),
  # "5,998.5 billion de francs CFA", "3,164 billion de dinars"
  '\d\s(?:million|billion|trillion)\s+de\s+(?:francs?\s+CFA|\p{Ll}+)'
)
$any = '(?:' + ($broken -join '|') + ')'

function Repair-Text([string]$s, [string]$code) {
  $out = $s
  foreach ($re in $broken) {
    $out = [regex]::Replace($out, $re, { param($m) ConvertTo-HouseFigures $m.Value $code })
  }
  return $out
}

$files = @((Join-Path $root 'data/briefs-state.json'), (Join-Path $root 'data/briefs.js'), (Join-Path $root 'data/briefs-full.js')) +
         @(Get-ChildItem (Join-Path $root 'data/archive') -Filter '*.js' -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName }) +
         @(Get-ChildItem (Join-Path $root 'data/earlier') -Filter '*.json' -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
$pattern = '"((?:[^"\\]|\\.)*)"'
$seen = @{}
$total = 0
foreach ($file in $files) {
  if (-not (Test-Path $file)) { continue }
  $text = [IO.File]::ReadAllText($file, [Text.Encoding]::UTF8)
  if ($text -notmatch $any) { continue }
  # The country code only matters for shillings and "mil", which these rules never touch.
  $script:hits = 0
  $out = [regex]::Replace($text, $pattern, {
    param($m)
    if ($m.Groups[1].Value -notmatch $any) { return $m.Value }
    $value = [regex]::Unescape($m.Groups[1].Value)
    $fixed = Repair-Text $value ''
    if ($fixed -ceq $value) { return $m.Value }
    $script:hits++
    if (-not $seen.ContainsKey($value)) { $seen[$value] = $fixed }
    return '"' + $fixed.Replace('\', '\\').Replace('"', '\"').Replace("`r", '\r').Replace("`n", '\n').Replace("`t", '\t') + '"'
  })
  if ($script:hits) {
    $total += $script:hits
    if (-not $DryRun) { [IO.File]::WriteAllText($file, $out, (New-Object Text.UTF8Encoding($false))) }
    Write-Host ("[cfa] {0}: {1} value(s)" -f (Split-Path $file -Leaf), $script:hits)
  }
}
foreach ($k in @($seen.Keys | Select-Object -First 12)) {
  foreach ($re in $broken) {
    foreach ($m in [regex]::Matches($k, $re)) { Write-Host ("  {0}  ->  {1}" -f $m.Value, (ConvertTo-HouseFigures $m.Value '')) }
  }
}
Write-Host "[cfa] $total value(s) in $($seen.Count) distinct string(s)$(if ($DryRun) { ' (dry run, nothing written)' })"
exit 0
