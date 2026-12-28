# What an amount in an African currency is worth in dollars, for the reader who does not use
# it. On 28 Dec 2026 about 45 of 248 stories gave local money and almost none said what it
# was worth: "CFA9,732.2 billion" and "P80 million" tell a reader in another country nothing.
# The Wall Street Journal always adds it. Dot-sourced by write-briefs.ps1, which calls
# Add-DollarValues on a finished story, after every fact check: the figure is ours, worked
# out from the day's rate (data/fx-history.json), so it is never the model's to invent.
#
#   Cameroon's 2027 budget is set at CFA9,732.2 billion (about $15.9 billion).
#
# At most two in a story, one to a sentence, in the paragraphs only. Whatever is in doubt is
# left alone; see Add-DollarValues for the list. ASCII file: signs come from code points.

# Official rates that say little about what the money buys, or money that has lost zeros and
# is still quoted both ways (leone, ouguiya, dobra). No figure is better than a wrong one.
$script:DOLLAR_UNSURE = @('BIF', 'ERN', 'MRU', 'SDG', 'SLE', 'SOS', 'SSP', 'STN', 'ZWG')
# The street pays far more for a dollar than the bank does, and the reader is told so.
$script:DOLLAR_OFFICIAL = @('LYD', 'MWK')
$script:DOLLAR_MAX_A_STORY = 2

# Signs that mean one currency wherever the story is from (case matters).
$script:MONEY_SIGNS = @(
  @('CFA', 'XOF'), @('KSh|KES', 'KES'), @('USh|UGX', 'UGX'), @('TSh|TZS', 'TZS'),
  @(([string][char]0x20A6 + '|NGN'), 'NGN'),
  @(('GH' + [char]0x20B5 + '|GH' + [char]0x00A2 + '|' + [char]0x20B5 + '|GHS'), 'GHS'),
  @(('EGP|LE|E' + [char]0x00A3), 'EGP'), @('N\$|NAD', 'NAD'), @('L\$|LRD', 'LRD'),
  @('ZAR', 'ZAR'), @('ZMW', 'ZMW'), @('MWK|MK', 'MWK'), @('BWP', 'BWP'), @('ETB', 'ETB'),
  @('MAD', 'MAD'), @('DZD', 'DZD'), @('TND', 'TND'), @('LYD|LD', 'LYD'), @('MUR', 'MUR'),
  @('SCR', 'SCR'), @('MZN', 'MZN'), @('AOA|Kz', 'AOA'), @('RWF|FRw|Frw|Rwf', 'RWF'),
  @('CDF', 'CDF'), @('GNF', 'GNF'), @('GMD', 'GMD'), @('MGA', 'MGA'), @('KMF', 'KMF'),
  @('CVE', 'CVE'), @('SZL', 'SZL'), @('LSL', 'LSL'), @('DJF', 'DJF'))
# Signs read only in the currency's own country. One letter also needs a magnitude or a
# thousands comma: R102 and N2 are roads.
$script:MONEY_HOME_SIGNS = @{
  ZAR = 'R'; NGN = 'N'; ZMW = 'K'; MWK = 'K'; BWP = 'P'; SZL = 'E'; LSL = 'M'; GMD = 'D'
  MUR = 'Rs'; SCR = 'SR|Rs'; ETB = 'Br|Birr'; MGA = 'Ar'; KES = 'Ksh|Sh'; UGX = 'Shs|Sh'
  TZS = 'Tsh|Sh'; DZD = 'DA'; TND = 'DT'; MAD = 'DH|Dh'; MZN = 'MT'
}
$script:MONEY_WORDS = @(
  @('CFA francs|francs CFA', 'XOF'), @('naira', 'NGN'), @('cedis?', 'GHS'), @('pula', 'BWP'),
  @('birr', 'ETB'), @('emalangeni|lilangeni', 'SZL'), @('maloti|loti', 'LSL'),
  @('meticais|metical', 'MZN'), @('ariary', 'MGA'), @('dalasis?', 'GMD'), @('kwanzas?', 'AOA'),
  @('rand', 'ZAR'), @('Kenyan shillings', 'KES'), @('Ugandan shillings', 'UGX'),
  @('Tanzanian shillings', 'TZS'), @('Algerian dinars', 'DZD'), @('Tunisian dinars', 'TND'),
  @('Libyan dinars', 'LYD'), @('Moroccan dirhams', 'MAD'), @('Egyptian pounds', 'EGP'),
  @('Rwandan francs', 'RWF'), @('Congolese francs', 'CDF'), @('Guinean francs', 'GNF'),
  @('Comorian francs', 'KMF'), @('Djiboutian? francs', 'DJF'), @('Mauritian rupees', 'MUR'),
  @('Seychell\w+ rupees', 'SCR'), @('Zambian kwacha', 'ZMW'), @('Malawian kwacha', 'MWK'),
  @('Namibian dollars', 'NAD'), @('Liberian dollars', 'LRD'), @('Cabo Verdean escudos', 'CVE'))
$script:MONEY_HOME_WORDS = @{
  KES = 'shillings'; UGX = 'shillings'; TZS = 'shillings'; DZD = 'dinars'; TND = 'dinars'
  LYD = 'dinars'; MAD = 'dirhams'; EGP = 'pounds'; MUR = 'rupees'; SCR = 'rupees'
  ZMW = 'kwacha'; MWK = 'kwacha'; CVE = 'escudos'; XOF = 'francs'; XAF = 'francs'
  RWF = 'francs'; CDF = 'francs'; GNF = 'francs'; KMF = 'francs'; DJF = 'francs'
}

# The day's rates, and which currency is a country's own. $null when the file is missing or
# older than ten days: then no story carries a dollar value.
function Get-DollarRates([string]$HistoryPath, [string]$CurrencyPath, [datetime]$Now = [DateTime]::UtcNow) {
  try {
    $h = [IO.File]::ReadAllText($HistoryPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
    $c = [IO.File]::ReadAllText($CurrencyPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  } catch { return $null }
  $days = @($h.days)
  if (-not $days.Count) { return $null }
  $last = $days[$days.Count - 1]
  $lastDay = if ($last -is [datetime]) { $last } else { [datetime]::ParseExact([string]$last, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture) }
  if (($Now.Date - $lastDay.Date).TotalDays -gt 10) { return $null }
  $rates = @{}
  foreach ($p in $h.rates.PSObject.Properties) {
    $values = @($p.Value)
    # The newest figure, and never one more than a few days behind the rest.
    for ($i = $values.Count - 1; $i -ge [Math]::Max(0, $values.Count - 5); $i--) {
      if ($values[$i]) { $rates[$p.Name] = [double]$values[$i]; break }
    }
  }
  $homes = @{}
  foreach ($p in $c.PSObject.Properties) { foreach ($cc in @($p.Value.cc)) { $homes[[string]$cc] = $p.Name } }
  return [pscustomobject]@{ Rates = $rates; Homes = $homes; Year = $Now.Year }
}

function ConvertTo-MoneyNumber([string]$Digits, [string]$Magnitude) {
  $n = 0.0
  if (-not [double]::TryParse(($Digits -replace ',', ''), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$n)) { return 0.0 }
  if ($Magnitude -cmatch '^(?:m|millions?)$') { return $n * 1e6 }
  if ($Magnitude -cmatch '^(?:bn|billions?)$') { return $n * 1e9 }
  if ($Magnitude -cmatch '^(?:tn|trillions?)$') { return $n * 1e12 }
  return $n
}

# $2.90, $82, $267, $16,300, $1.24 million, $15.9 billion: three figures at most, since the
# rate itself is a day old and the sentence says "about".
function Format-DollarValue([double]$Value) {
  $inv = [Globalization.CultureInfo]::InvariantCulture
  if ($Value -lt 10.0) { return '$' + [Math]::Round($Value, 1).ToString('0.00', $inv) }
  $scale = 1.0; $word = ''
  if ($Value -ge 999.5e6) { $scale = 1e9; $word = ' billion' } elseif ($Value -ge 999.5e3) { $scale = 1e6; $word = ' million' }
  $v = $Value / $scale
  $places = 3 - ([int][Math]::Floor([Math]::Log10($v)) + 1)
  if ($places -ge 0) {
    if (-not $word) { $places = 0 }
    return '$' + [Math]::Round($v, $places).ToString('#,0.##', $inv) + $word
  }
  $step = [Math]::Pow(10.0, -$places)
  return '$' + ([Math]::Round($v / $step) * $step).ToString('N0', $inv) + $word
}

# Every amount of African money in a text: where it stands, its currency and its size.
function Get-LocalAmounts([string]$Text, [string]$Code, $Rates) {
  $num = '(?<n>\d{1,3}(?:,\d{3})+(?:\.\d+)?|\d+(?:\.\d+)?)'
  $mag = '(?:\s?(?<m>trillions?|billions?|millions?|bn|tn|m)(?![\p{L}\p{N}]))?'
  $before = '(?<![\p{L}\p{N}$.,-])'
  # A magnitude the pattern does not know (thousand, lakh, mil, milliards) is never dropped.
  $after = '(?![\p{N}]|[.,]\d|-|\s?(?:thousand|hundred|lakh|crore|mil|k\b))'
  $own = [string]$Rates.Homes[([string]$Code).ToLowerInvariant()]
  $forms = New-Object System.Collections.Generic.List[object]
  foreach ($s in $script:MONEY_SIGNS) { $forms.Add(@(($before + '(?:' + $s[0] + ')\s?' + $num + $mag + $after), $s[1])) }
  foreach ($w in $script:MONEY_WORDS) { $forms.Add(@(($before + $num + $mag + '\s(?:' + $w[0] + ')(?![\p{L}-])'), $w[1])) }
  if ($own) {
    $sign = [string]$script:MONEY_HOME_SIGNS[$own]
    if ($sign) {
      $size = if ($sign.Length -eq 1) { '(?=\d{1,3},\d{3}|\d[\d.]*\s?(?:trillion|billion|million|bn|tn|m)(?![\p{L}\p{N}]))' } else { '' }
      $forms.Add(@(($before + '(?:' + $sign + ')\s?' + $size + $num + $mag + $after), $own))
    }
    $word = [string]$script:MONEY_HOME_WORDS[$own]
    if ($word) { $forms.Add(@(($before + $num + $mag + '\s(?:' + $word + ')(?![\p{L}])'), $own)) }
  }
  $seen = @{}
  foreach ($f in $forms) {
    foreach ($m in [regex]::Matches($Text, $f[0])) {
      if ($seen.ContainsKey($m.Index)) { continue }
      $seen[$m.Index] = $true
      $value = ConvertTo-MoneyNumber $m.Groups['n'].Value $m.Groups['m'].Value
      if ($value -le 0) { continue }
      [pscustomobject]@{ Index = $m.Index; End = $m.Index + $m.Length; Currency = $f[1]; Value = $value; Key = $f[1] + $value.ToString('R', [Globalization.CultureInfo]::InvariantCulture) }
    }
  }
}

# The story's paragraphs with the dollar value after the first amounts that need one. Left
# alone: a sentence that already speaks of dollars or euros, or of an exchange rate; one that
# names a year before last (today's rate is not that year's); the first end of a range; an
# amount in brackets; an amount the story values in dollars elsewhere; under a dollar; and
# anything over 2 trillion, which is a misread figure. The amount in the headline goes first.
# Take the answer as @(...).
function Add-DollarValues($Paragraphs, [string]$Headline, [string]$Code, $Rates) {
  $paras = @($Paragraphs | ForEach-Object { [string]$_ })
  if (-not $Rates) { return $paras }
  $dollar = '(?<![NL])\$\s?\d|\bUSD\b|\b(?<!Namibian |Liberian )dollars?\b|\u20AC|\beuros?\b|\bexchange rate|\bper (?:euro|pound)\b'
  $whole = $paras -join "`n"
  $given = @([regex]::Matches($whole, '(?<![NL])\$\s?(\d[\d,]*(?:\.\d+)?)(?:\s?(trillion|billion|million|bn|tn|m)(?![\p{L}\p{N}]))?') |
    ForEach-Object { ConvertTo-MoneyNumber $_.Groups[1].Value $_.Groups[2].Value })
  $lead = @(Get-LocalAmounts $Headline $Code $Rates | ForEach-Object { $_.Key })
  $done = @{}
  $found = New-Object System.Collections.Generic.List[object]
  for ($p = 0; $p -lt $paras.Count; $p++) {
    $text = $paras[$p]
    $sentences = @{}
    foreach ($a in @(Get-LocalAmounts $text $Code $Rates | Sort-Object Index)) {
      if ($done.ContainsKey($a.Key)) { continue }
      $start = 0
      foreach ($stop in [regex]::Matches($text.Substring(0, $a.Index), '[.!?]["\u201d]?\s+(?=\S)')) { $start = $stop.Index + $stop.Length }
      $end = [regex]::Match($text.Substring($a.End), '[.!?](?=["\u201d]?(?:\s|$))')
      $stopAt = if ($end.Success) { $a.End + $end.Index } else { $text.Length }
      $sentence = $text.Substring($start, $stopAt - $start)
      if ($sentence -match $dollar) { $done[$a.Key] = $true; continue }
      if (@([regex]::Matches($sentence, '\b((?:19|20)\d\d)(?=s?\b)') | Where-Object { [int]$_.Groups[1].Value -lt ($Rates.Year - 1) }).Count) { continue }
      $rest = $text.Substring($a.End)
      if ($rest -match '^\s?\(' -or $rest -match '^\s?(?:to|or|and|-|\u2013)\s?(?:\p{Lu}[\p{L}$]{0,3}\s?)?\d') { continue }
      $head = $text.Substring(0, $a.Index)
      if ($head.LastIndexOf('(') -gt $head.LastIndexOf(')')) { continue }
      $rate = $Rates.Rates[$a.Currency]
      if (-not $rate -or $script:DOLLAR_UNSURE -contains $a.Currency) { continue }
      $worth = $a.Value / [double]$rate
      if ($worth -lt 1.0 -or $worth -gt 2e12) { continue }
      if (@($given | Where-Object { $_ -ge $worth * 0.8 -and $_ -le $worth * 1.25 }).Count) { $done[$a.Key] = $true; continue }
      if ($sentences.ContainsKey($start)) { continue }
      $sentences[$start] = $true
      $done[$a.Key] = $true
      $note = ' (about ' + (Format-DollarValue $worth) + $(if ($script:DOLLAR_OFFICIAL -contains $a.Currency) { ' at the official rate' } else { '' }) + ')'
      $found.Add([pscustomobject]@{ P = $p; At = $a.End; Note = $note; Order = $(if ($lead -contains $a.Key) { 0 } else { 1 }); Seq = $found.Count })
    }
  }
  $take = @($found.ToArray() | Sort-Object Order, Seq | Select-Object -First $script:DOLLAR_MAX_A_STORY | Sort-Object P, At -Descending)
  foreach ($t in $take) { $paras[$t.P] = $paras[$t.P].Insert($t.At, $t.Note) }
  return $paras
}
