# Tests for the dollar value after an amount of local money (scripts/dollar-values.ps1):
# what gets one, what is left alone, and how it is rounded. No network.
#
#   powershell -ExecutionPolicy Bypass -File scripts/test-dollar-values.ps1
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'dollar-values.ps1')
. (Join-Path $PSScriptRoot 'story-shape.ps1')

$script:failures = 0
$script:checks = 0
function Assert-Dollars([string]$Name, [bool]$Condition, [string]$Detail = '') {
  $script:checks++
  if ($Condition) { Write-Host "  PASS $Name" }
  else { $script:failures++; Write-Host "  FAIL $Name $Detail" -ForegroundColor Red }
}

$root = Split-Path $PSScriptRoot -Parent
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('asj-dollars-' + [guid]::NewGuid().ToString('N') + '.json')
$now = [DateTime]::SpecifyKind([datetime]'2026-12-28', 'Utc')
function Set-Rates([string]$Day) {
  [IO.File]::WriteAllText($tmp, '{"base":"USD","days":["2026-12-20","' + $Day + '"],"rates":{"XOF":[610,600],"XAF":[610,600],"KES":[131,130],"ZAR":[18,17.5],"NGN":[1400,null],"BWP":[14,14],"MUR":[47,47.5],"MWK":[1735,1735],"SDG":[458,458],"ZMW":[22,22.5],"MAD":[10,10],"DZD":[140,140],"NAD":[18,17.5],"UGX":[4300,4300],"BIF":[3000,3000],"EGP":[54,54]}}')
  return (Get-DollarRates $tmp (Join-Path $root 'data/currencies.json') $now)
}
$rates = Set-Rates '2026-12-27'
function One([string]$Text, [string]$Code, [string]$Headline = '') { return (@(Add-DollarValues @($Text) $Headline $Code $rates) -join '|') }
function Test-Same([string]$Name, [string]$Text, [string]$Code) { $got = One $Text $Code; Assert-Dollars $Name ($got -ceq $Text) $got }
function Test-Gives([string]$Name, [string]$Text, [string]$Code, [string]$Want) { $got = One $Text $Code; Assert-Dollars $Name ($got -ceq $Want) $got }

try {
  # What gets one.
  Test-Gives 'a budget' 'The budget is CFA9,732.2 billion for 2027.' 'cm' 'The budget is CFA9,732.2 billion (about $16.2 billion) for 2027.'
  Test-Gives 'a debt' 'KSh150 million is still owed to doctors.' 'ke' 'KSh150 million (about $1.15 million) is still owed to doctors.'
  Test-Gives 'a price' 'Cocoa fetches CFA1,800 a kilo.' 'ci' 'Cocoa fetches CFA1,800 (about $3.00) a kilo.'
  Test-Gives 'the currency in words' 'It pledged 5 billion dirhams on Friday.' 'ma' 'It pledged 5 billion dirhams (about $500 million) on Friday.'
  Test-Gives 'another country''s money, named' 'It owes 260 million Kenyan shillings.' 'ug' 'It owes 260 million Kenyan shillings (about $2 million).'
  Test-Gives 'one letter with a magnitude' 'Floods did R1 billion in damage.' 'za' 'Floods did R1 billion (about $57.1 million) in damage.'
  Test-Gives 'the end of a sentence' 'The fine is R17,500.' 'za' 'The fine is R17,500 (about $1,000).'
  Test-Gives '"millions" is a magnitude too' 'Exports reached Rs 31,642 millions.' 'mu' 'Exports reached Rs 31,642 millions (about $666 million).'
  Test-Gives 'a range is valued once, at its end' 'Fees run from CFA6,000 to CFA60,000.' 'cm' 'Fees run from CFA6,000 to CFA60,000 (about $100).'
  Test-Gives 'where the bank''s rate is far from the street''s, it says so' 'He was given K1.735 billion.' 'mw' 'He was given K1.735 billion (about $1 million at the official rate).'
  Test-Gives 'a day with no rate takes the one before' 'It costs 1.4 billion naira.' 'ng' 'It costs 1.4 billion naira (about $1 million).'

  # What is left alone.
  Test-Same 'a road is not money' 'Two lorries met on the N2 near R102 and the K50 turn-off.' 'za'
  Test-Same 'nor is a small sum behind one letter' 'The bus costs K50 now.' 'zm'
  Test-Same 'a sentence that already has dollars' 'Reserves were 3,389 billion dinars ($24.2 billion) in March.' 'dz'
  Test-Same 'a sentence on the exchange rate' 'The naira traded at 1,395 naira to the dollar.' 'ng'
  Test-Same 'an old year' 'The bridge was built for CFA300 billion in 2014.' 'cm'
  Test-Same 'an amount in brackets' 'Two projects (CFA6 billion and more) start soon.' 'cm'
  Test-Same 'a currency with two very different rates' 'It cost SDG500 million and 40 billion Sudanese pounds.' 'sd'
  Test-Same 'a magnitude it does not know' 'The fund holds CFA5 thousand million.' 'cm'
  Test-Same 'under a dollar' 'A sachet costs CFA100 now.' 'cm'
  Test-Same 'a sum no country has' 'It owes CFA9,732,200 billion.' 'cm'
  Test-Same 'a Gulf dirham is not a Moroccan one' 'It pledged 5 billion dirhams.' 'eg'
  Test-Same 'a compound' 'A 500,000-naira prize and an R18-billion plan.' 'ng'
  $twice = One 'The budget is CFA600 billion for 2027.' 'cm'
  Assert-Dollars 'a value is not given twice' ((One $twice 'cm') -ceq $twice)

  # Across a story.
  $story = @('It asked for CFA6 billion. It got CFA12 billion. Fuel is CFA900.', 'It spent CFA18 billion and still wants CFA6 billion.')
  $got = @(Add-DollarValues $story 'Ministry spends CFA18 billion' 'cm' $rates)
  Assert-Dollars 'two at most, the headline''s first' (($got -join '|') -ceq 'It asked for CFA6 billion (about $10 million). It got CFA12 billion. Fuel is CFA900.|It spent CFA18 billion (about $30 million) and still wants CFA6 billion.') ($got -join '|')
  $got = @(Add-DollarValues @('The loan is CFA60 billion.', 'The bank puts that at $101 million.') '' 'cm' $rates)
  Assert-Dollars 'the source''s own dollar figure stands' ($got[0] -ceq 'The loan is CFA60 billion.') $got[0]
  $got = @(Add-DollarValues @('One.', 'Two.', 'Three.') 'Four' 'cm' $rates)
  Assert-Dollars 'a story with no money comes back whole' ($got.Count -eq 3 -and $got[2] -ceq 'Three.')
  Assert-Dollars 'no rates, no values' ((@(Add-DollarValues @('It cost CFA6 billion.') '' 'cm' $null) -join '') -ceq 'It cost CFA6 billion.')
  Assert-Dollars 'rates older than ten days are not used' ($null -eq (Set-Rates '2026-12-10'))

  # Rounding.
  foreach ($pair in @(@(2.94, '$2.90'), @(9.97, '$10.00'), @(82.4, '$82'), @(267.4, '$267'), @(999.7, '$1,000'), @(16333.0, '$16,300'), @(385123.0, '$385,000'), @(999600.0, '$1 million'), @(1153846.0, '$1.15 million'), @(56400000.0, '$56.4 million'), @(1.6e10, '$16 billion'))) {
    $said = Format-DollarValue $pair[0]
    Assert-Dollars "$($pair[0]) is $($pair[1])" ($said -ceq $pair[1]) $said
  }

  # The figure style that comes before it.
  Assert-Dollars '"P80m" is written out' ((ConvertTo-HouseFigures 'A P80m shelter, 80m from the road, for $5m.' 'bw') -ceq 'A P80 million shelter, 80m from the road, for $5 million.') (ConvertTo-HouseFigures 'A P80m shelter, 80m from the road, for $5m.' 'bw')
  Assert-Dollars 'a space inside an amount is closed up' ((ConvertTo-HouseFigures 'Between K50, 000 and K1, 250, 000 a month, or $491, 100 per patient.' 'zm') -ceq 'Between K50,000 and K1,250,000 a month, or $491,100 per patient.')
  Assert-Dollars 'two numbers stay two numbers' ((ConvertTo-HouseFigures 'In F1, 200 drivers raced; on the A1, 300 km away, rooms cost K50, 100 of them full, in 2025, 400 more.' 'zm') -cmatch 'F1, 200 drivers.*A1, 300 km.*K50, 100 of them.*2025, 400 more')

  # Every African currency the site has a rate for is either valued or left out on purpose.
  $all = Get-Content (Join-Path $root 'data/currencies.json') -Raw -Encoding UTF8 | ConvertFrom-Json
  $known = @($script:MONEY_SIGNS | ForEach-Object { $_[1] }) + @('XAF') + $script:DOLLAR_UNSURE
  $left = @($all.PSObject.Properties | ForEach-Object { $_.Name } | Where-Object { $known -notcontains $_ })
  Assert-Dollars 'no currency is forgotten' ($left.Count -eq 0) ($left -join ', ')
} finally { if (Test-Path $tmp) { Remove-Item $tmp -Force } }

if ($script:failures) { Write-Host "[dollar-values] $($script:failures) of $($script:checks) failed" -ForegroundColor Red; exit 1 }
Write-Host "[dollar-values] OK - $($script:checks) checks" -ForegroundColor Green
exit 0
