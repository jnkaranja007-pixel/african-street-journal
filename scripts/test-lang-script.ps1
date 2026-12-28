#Requires -Version 5.1
# Get-StrayWord (scripts/lang-script.ps1): letters from another alphabet inside a
# translation are caught, and names, abbreviations and quotations are not. The failing
# words are real ones from pages that were live on 24 Dec 2026, written as code points to
# keep this file ASCII.
param()
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lang-script.ps1')
function C([string]$Hex) { return -join ($Hex -split ' ' | ForEach-Object { [char][Convert]::ToInt32($_, 16) }) }

$be = C '1260'                      # Amharic prefix "be-"
$ye = C '12E8'                      # Amharic prefix "ye-"
$n = C '1295'                       # Amharic ending "-n"
$w = C '12CD'                       # Amharic ending "-w"
$zena = C '12DC 1293'               # Amharic "zena" (news)
$wa = C '0648'                      # Arabic "wa-" (and)
$mali = C '0645 0627 0644 064A'     # Arabic "Mali"

$cases = @(
  # name, language, text, English original, broken?
  @('plain Amharic', 'am', "$zena $zena 24", 'News', $false),
  @('Hebrew letters inside an Amharic word', 'am', ($zena + (C '05D0 05D1')), 'News', $true),
  @('a Khmer word in Amharic', 'am', ("$zena " + (C '1793 1793')), 'News', $true),
  @('an Arabic word in Amharic', 'am', ("$zena " + $mali), 'News from Mali', $true),
  @('English word joined to an Amharic one', 'am', ($zena + 'employment'), 'Youth employment', $true),
  @('English word with an Amharic ending', 'am', ('manifesto' + $w), 'The manifesto', $true),
  @('made-up name joined to Amharic', 'am', ($ye + 'ProjectPath' + $n), 'The project', $true),
  @('abbreviation with an Amharic prefix', 'am', ($be + 'IOM'), 'The IOM said', $false),
  @('abbreviation with an Amharic ending', 'am', ('UNESCO' + $n), 'UNESCO said', $false),
  @('company name with an Amharic prefix', 'am', ($be + 'Facebook'), 'on Facebook', $false),
  @('separate English name in Amharic', 'am', "$zena Safaricom $zena", 'Safaricom', $false),
  @('plain Arabic', 'ar', "$mali $wa$mali", 'Mali', $false),
  @('Arabic with vowel marks', 'ar', ($mali + (C '064F 0651')), 'Mali', $false),
  @('Persian letters used for foreign names', 'ar', (C '067E 0627 0631 06A4 06AF'), 'Name', $false),
  @('a Chinese "and" inside Arabic', 'ar', ("$wa$mali" + (C '548C') + $mali), 'Mali', $true),
  @('a Cyrillic letter inside an Arabic word', 'ar', ((C '0645 043E') + $mali), 'Name', $true),
  @('English word joined to an Arabic one', 'ar', ($wa + 'weakness'), 'and weakness', $true),
  @('abbreviation with an Arabic prefix', 'ar', ($wa + 'CP'), 'CP', $false),
  @('Hausa hooked letters', 'ha', ((C '0199') + 'asa ' + (C '0257') + 'aya ' + (C '01B4') + 'an ' + (C '0253') + 'era'), 'One country', $false),
  @('Hebrew inside a Hausa word', 'ha', ('w' + (C '05D9 05DF')), 'that', $true),
  @('Akan name typed with a Greek epsilon', 'ha', ('Kese' + (C '03B5')), 'Kese', $false),
  @('a Greek epsilon inside a Zulu word', 'zu', ('kuphuc' + (C '03B5')), 'reduce', $true),
  @('Cyrillic inside a Somali word', 'so', ('W' + (C '0441 0438') + 'irka'), 'Report', $true),
  @('Chinese inside a Zulu word', 'zu', ('wok' + (C '9884 4ED8')), 'payment', $true),
  @('Arabic inside a Swahili word', 'sw', ('kut' + (C '062D 062F 064A 062F')), 'limit', $true),
  @('French accents and ligatures', 'fr', ('c' + (C '0153') + 'ur, ' + (C '00E9') + 't' + (C '00E9') + ', na' + (C '00EF') + 'f, 5 m' + (C '00B2')), 'heart', $false),
  @('Portuguese tildes', 'pt', ('na' + (C '00E7 00F5') + 'es, 1.' + (C '00BA')), 'nations', $false),
  @('Chinese inside a Portuguese word', 'pt', ((C '516C') + 'Prosecutions'), 'Public Prosecutions', $true),
  @('a quotation the English has too', 'fr', ('le mot ' + $mali), ('the word ' + $mali), $false),
  @('nothing at all', 'am', '', '', $false)
)
$failed = 0
foreach ($c in $cases) {
  $got = Get-StrayWord $c[2] $c[1] $c[3]
  if ([bool]$got -ne $c[4]) { $failed++; Write-Host "[lang-script] FAIL [$($c[1])] $($c[0]): expected $(if ($c[4]) { 'a stray word' } else { 'no stray word' }), got '$got'" -ForegroundColor Red }
}

# A whole story: every field is read, and the English original is used.
$en = [pscustomobject]@{ headline = 'On Facebook'; dek = 'd'; why = 'w'; paragraphs = @('One.', 'Two.') }
$good = [pscustomobject]@{ headline = "$($be)Facebook"; dek = $zena; why = $zena; paragraphs = @($zena, $zena) }
if (Get-StoryStrayWord $good 'am' $en) { $failed++; Write-Host '[lang-script] FAIL a clean story was called broken' -ForegroundColor Red }
foreach ($field in 'headline', 'dek', 'why', 'paragraphs') {
  $bad = $good.PSObject.Copy()
  $broken = $zena + (C '05D0')
  $bad.$field = if ($field -eq 'paragraphs') { @($zena, $broken) } else { $broken }
  if (-not (Get-StoryStrayWord $bad 'am' $en)) { $failed++; Write-Host "[lang-script] FAIL a stray letter in $field was missed" -ForegroundColor Red }
}

# One country in place of another (26 Dec 2026): Chad's army told as Niger's, a story from
# Guinea given to Equatorial Guinea.
$names = [pscustomobject]@{ td = 'Cadi'; ne = 'Nijar'; ng = 'Najeriya'; gn = 'Gini'; gq = 'Gini ta Ikwaita'; gw = 'Gini Bissau'; ss = 'Sudan ta Kudu'; mr = 'Muritaniya' }
function New-Told([string]$Head, [string]$Body) { return [pscustomobject]@{ headline = $Head; dek = $Head; why = $Body; paragraphs = @($Body) } }
$chad = New-Told 'France backs Chad after an attack near the Niger border' 'The army of Chad gave the figures.'
$swaps = @(
  @('Chad told as Niger',              (New-Told 'Faransa ta goyi bayan Nijar' 'Rundunar sojin Nijar'), $chad, 'td', $true),
  @('Chad told as Chad',               (New-Told 'Faransa ta goyi bayan Cadi kusa da Nijar' 'Sojin Cadi'), $chad, 'td', $false),
  @('the English name kept',           (New-Told 'Faransa ta goyi bayan Chadi' 'kusa da Nijar'), $chad, 'td', $false),
  @('a country nobody mentioned',      (New-Told 'Matasan Gini ta Ikwaita' 'Gini'), (New-Told 'Guinean youths build associations' 'They live in Cavally.'), 'gn', $true),
  @('Guinea itself',                   (New-Told 'Matasan Gini' 'Gini'), (New-Told 'Guinean youths build associations' 'They live in Cavally.'), 'gn', $false),
  @('its own country, to place a club', (New-Told 'Alu Star ta Gini' 'Gini'), (New-Told 'Alu Star climb to fourth' 'They won.'), 'gn', $false),
  @('Niger is not found inside Nigeria', (New-Told 'Gwamnatin Najeriya' 'Najeriya'), (New-Told 'Niger pays teachers' 'Niamey said so.'), 'ne', $true)
)
foreach ($s in $swaps) {
  $got = Get-SwappedCountry $s[1] $s[2] $names $s[3]
  if ([bool]$got -ne $s[4]) { $failed++; Write-Host "[lang-script] FAIL $($s[0]): '$got'" -ForegroundColor Red }
}
if ((Get-CountryNameLine $names) -notmatch 'Chad = Cadi; Niger = Nijar') { $failed++; Write-Host '[lang-script] FAIL the translator is not told the country names' -ForegroundColor Red }

# Accents (26 Dec 2026): seven French stories came back without one.
$ae = [string][char]0x00E9; $bare = 'Les intrus ont fouille cinq bureaux de l''hopital et la police cherche les coupables. ' * 4
$spellings = @(
  @('French without an accent', 'fr', $bare, $true),
  @('French with its accents', 'fr', ($bare + "La police a ouvert une enqu$([char]0x00EA)te apr$([char]0x00E8)s le vol d${ae}clar${ae} jeudi."), $false),
  @('a short text is not judged', 'fr', 'La police cherche les coupables.', $false),
  @('Swahili has none', 'sw', $bare, $false),
  @('an accent broken in two', 'sw', "repas partag$([char]0x00C3)$([char]0x00A9)", $true)
)
foreach ($s in $spellings) {
  $got = Get-SpellingFault ([pscustomobject]@{ headline = ''; dek = ''; why = ''; paragraphs = @($s[2]) }) $s[1]
  if ([bool]$got -ne $s[3]) { $failed++; Write-Host "[lang-script] FAIL $($s[0]): '$got'" -ForegroundColor Red }
}

# The words each edition adds. PowerShell's JSON reader treats "Read" and "read" as one key
# and refuses the whole file, which would stop that edition (24 Dec 2026).
$wordFiles = @(Get-ChildItem (Join-Path (Split-Path $PSScriptRoot -Parent) 'data/i18n') -Filter '*.json')
if ($wordFiles.Count -lt 8) { $failed++; Write-Host "[lang-script] FAIL only $($wordFiles.Count) language files" -ForegroundColor Red }
foreach ($f in $wordFiles) {
  try { $null = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8) | ConvertFrom-Json -ErrorAction Stop }
  catch { $failed++; Write-Host "[lang-script] FAIL $($f.Name) cannot be read: $($_.Exception.Message)" -ForegroundColor Red }
}

# Spaces that must hold are shown here as "_".
$holds = @(
  @('fr', 'La RD Congo enregistre 7 025 morts', 'La RD Congo enregistre 7_025 morts'),
  @('fr', '1 234 567 personnes en 2026 150 fermes', '1_234_567 personnes en 2026 150 fermes'),
  @('fr', "Hausse de 5,5 % : $([char]0xAB) un record $([char]0xBB) ?", "Hausse de 5,5_%_: $([char]0xAB)_un record_$([char]0xBB)_?"),
  @('pt', 'mais de 12 500 casos: 5 % do total', 'mais de 12_500 casos: 5 % do total'),
  @('sw', 'watu 7,025 na nyumba 12', 'watu 7,025 na nyumba 12')
)
foreach ($c in $holds) {
  $got = (ConvertTo-Unbroken $c[1] $c[0]).Replace([char]0x00A0, '_')
  if ($got -cne $c[2]) { $failed++; Write-Host "[lang-script] FAIL '$($c[1])' became '$got'" -ForegroundColor Red }
}
$one = [pscustomobject]@{ headline = '7 025 morts'; dek = ''; why = $null; paragraphs = @('les 12 000 cas') }
Set-StoryUnbroken $one 'fr'
if ("$($one.headline)$($one.paragraphs[0])".Split([char]0x00A0).Count -ne 3 -or @($one.paragraphs).Count -ne 1) { $failed++; Write-Host '[lang-script] FAIL a whole story does not get its spaces' -ForegroundColor Red }

if ($failed) { Write-Host "[lang-script] $failed checks failed" -ForegroundColor Red; exit 1 }
Write-Host "[lang-script] OK - $($cases.Count + 6 + $swaps.Count + $spellings.Count + $wordFiles.Count + $holds.Count + 1) checks" -ForegroundColor Green
$global:LASTEXITCODE = 0
exit 0
