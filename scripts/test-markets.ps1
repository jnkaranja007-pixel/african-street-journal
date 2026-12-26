#Requires -Version 5.1
# Tests scripts/update-markets.ps1 against small made-up pages in the shape each exchange
# uses (no network). Every case here is something that went wrong or nearly did.
$ErrorActionPreference = 'Stop'
$script = Join-Path $PSScriptRoot 'update-markets.ps1'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('asj-mkt-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
$out = Join-Path $tmp 'markets.json'
$utf8 = New-Object Text.UTF8Encoding($false)
$fails = 0
function Check([string]$Name, [bool]$Ok) { if ($Ok) { Write-Host "PASS $Name" } else { Write-Host "FAIL $Name"; $script:fails++ } }
function Save([string]$Name, [string]$Text) { [IO.File]::WriteAllText((Join-Path $tmp $Name), $Text, $utf8) }
function Reset-Pages { Get-ChildItem $tmp -File | Remove-Item -Force }
$log = ''
function Run([string]$Only, [string]$Now = '2026-12-25T06:43:00Z') {
  $script:log = (& $script -FixtureDir $tmp -OutFile $out -Only $Only -NowUtc $Now 6>&1 | Out-String)
  $script:code = $LASTEXITCODE
  if (Test-Path $out) { return ([IO.File]::ReadAllText($out) | ConvertFrom-Json) }
  return $null
}
function Day($v) { if ($v -is [datetime]) { return $v.ToString('yyyy-MM-dd') } return [string]$v }
# Tickers AAA, AAB, ... so there are as many as a test needs.
function Tick([int]$i) { return -join @((($i - $i % 676) / 676), ((($i - $i % 26) / 26) % 26), ($i % 26) | ForEach-Object { [char][int](65 + $_) }) }

function New-Ngx([int]$Count, [string]$Date, [hashtable]$Moves = @{}, [double]$Price = 10) {
  $rows = for ($i = 0; $i -lt $Count; $i++) {
    $t = Tick $i; $m = if ($Moves.ContainsKey($t)) { $Moves[$t] } else { $null }
    [ordered]@{ '$id' = "$i"; Symbol = $t; PrevClosingPrice = $Price; ClosePrice = $Price; PercChange = $m; TradeDate = "${Date}T00:00:00" }
  }
  return (ConvertTo-Json @($rows) -Depth 3)
}
function New-Afx([int]$From, [int]$Count, [string]$Date, [hashtable]$Moves = @{}) {
  $h = "<p><time id=u datetime=$Date>x</time><table><tr><th>Ticker<th>Name<th>Volume<th>Price<th>Change<tbody>"
  for ($i = $From; $i -lt $From + $Count; $i++) {
    $t = Tick $i; $m = if ($Moves.ContainsKey($t)) { $Moves[$t] } else { '0' }
    $h += "<tr><td><a href=x>$t</a><td><a href=x>Company $t</a><td>5<td>10.00<td>$m"
  }
  return $h + '</table>'
}

# Lagos, from the exchange's own list.
Save 'ngx.txt' (New-Ngx 146 '2026-12-24' @{ AFA = 9.9; AAB = -3.2; AAC = 80 })
$m = Run 'ng'
Check 'Lagos: a company late in the alphabet can lead' ($m.ng.companies[0].t -eq 'AFA')
Check 'Lagos: dated by the session, not by today' ((Day $m.ng.asOf) -eq '2026-12-24')
Check 'a move past 50% takes no place' (-not @($m.ng.companies | Where-Object { $_.t -eq 'AAC' }).Count)
Check 'twelve companies' (@($m.ng.companies).Count -eq 12)

# The safety checks: each of these must leave what the site shows alone.
$before = [IO.File]::ReadAllText($out)
Save 'ngx.txt' (New-Ngx 146 '2026-12-25'); $null = Run 'ng' '2026-12-25T11:00:00Z'
Check 'an open session is not published' (([IO.File]::ReadAllText($out) -eq $before) -and ($log -match 'session is not over'))
Save 'ngx.txt' (New-Ngx 146 '2026-12-25' @{ AFB = 4 }); $m = Run 'ng' '2026-12-25T17:00:00Z'
Check 'the same session after the close is' ((Day $m.ng.asOf) -eq '2026-12-25')
$before = [IO.File]::ReadAllText($out)
Save 'ngx.txt' (New-Ngx 146 '2026-12-23'); $null = Run 'ng' '2026-12-26T06:00:00Z'
Check 'older prices never replace newer ones' ([IO.File]::ReadAllText($out) -eq $before)
Save 'ngx.txt' (New-Ngx 146 '2027-01-09'); $null = Run 'ng' '2026-12-26T06:00:00Z'
Check 'a date in the future is refused' ([IO.File]::ReadAllText($out) -eq $before)
Save 'ngx.txt' (New-Ngx 12 '2026-12-26'); $null = Run 'ng' '2026-12-26T20:00:00Z'
Check 'half a list is refused' ([IO.File]::ReadAllText($out) -eq $before)
Save 'ngx.txt' (New-Ngx 146 '2026-12-26' @{} 1000); $null = Run 'ng' '2026-12-26T20:00:00Z'
Check 'a change of unit is refused' (([IO.File]::ReadAllText($out) -eq $before) -and ($log -match 'unit changed'))
Save 'ngx.txt' '<html>We are down for maintenance</html>'; $null = Run 'ng' '2026-12-26T20:00:00Z'
Check 'a page that is not data is refused, without a crash' (([IO.File]::ReadAllText($out) -eq $before) -and ($code -eq 1))

# AFX steps in when the exchange's own site fails, and every page of it is read.
Save 'afx-ngx.html' (New-Afx 0 100 '2026-12-26' @{ AAD = '0.10' })
Save 'afx-ngx-2.html' (New-Afx 100 46 '2026-12-26' @{ AEZ = '-0.90' })
$m = Run 'ng' '2026-12-26T20:00:00Z'
Check 'AFX is the backup' (($m.ng.sourceUrl -match 'afx\.kwayisi\.org') -and ((Day $m.ng.asOf) -eq '2026-12-26'))
Check 'AFX: page 2 is read' ($m.ng.companies[0].t -eq 'AEZ')
Remove-Item (Join-Path $tmp 'afx-ngx-2.html'); $before = [IO.File]::ReadAllText($out)
Save 'afx-ngx.html' (New-Afx 0 100 '2026-12-27' @{ AAD = '0.10' }); $null = Run 'ng' '2026-12-27T20:00:00Z'
Check 'AFX: half the pages is not the list' ([IO.File]::ReadAllText($out) -eq $before)

# Abidjan: French numbers, a French date, eight countries.
Reset-Pages
$rows = ''; for ($i = 0; $i -lt 40; $i++) { $rows += "<tr><td>$(Tick $i)</td><td>SOCIETE $i</td><td class=""r"">12</td><td>27 000</td><td>27 000</td><td class=""r"">26 620</td><td><span class=""bad"">-1,41</span></td></tr>" }
Save 'brvm.txt' ("<p>Derni" + [char]0xE8 + "re mise " + [char]0xE0 + " jour : Jeudi, 24 d" + [char]0xE9 + "cembre, 2026 - 15:45</p><table><tr><th>Symbole</th></tr>$rows</table>")
$m = Run 'ci,sn'
Check 'Abidjan: 26 620 is 26620 and -1,41 is -1.41' (([double]$m.ci.companies[0].cap -eq 26620) -and ([double]$m.ci.companies[0].change -eq -1.41))
Check 'Abidjan: the French date' ((Day $m.ci.asOf) -eq '2026-12-24')
Check 'Abidjan: every country that uses it' ($null -ne $m.sn)

# Blantyre: treasury notes and indices share the page and must stay out.
Reset-Pages
$rows = ''; for ($i = 0; $i -lt 16; $i++) { $rows += "<tr> <td><a href=""https://mse.co.mw/company/MW$i""> $(Tick $i)</a></td> <td>1,592.00 &nbsp;<i>&nbsp</i></td> <td>-0.51</td> <td>1</td> <td>2</td> </tr>" }
$rows += '<tr> <td>TN888</td> <td>73.06</td> <td>0</td> <td>0</td> <td>0.00</td> </tr><tr> <td>MASI</td> <td>434,742.65</td> <td>434,534.52</td> <td>53,049</td> <td>30,951,390.66</td> </tr>'
Save 'mse.txt' "<table>$rows</table> Stats as at 24 December 2026 17:00 hrs"
$m = Run 'mw'
Check 'Blantyre: companies only' ((@($m.mw.companies).Count -eq 12) -and (-not @($m.mw.companies | Where-Object { $_.t -in @('TN888', 'MASI') }).Count))
Check 'Blantyre: 1,592.00' ([double]$m.mw.companies[0].cap -eq 1592)

# Harare: cents, and shares known only by ISIN.
Reset-Pages
$names = [IO.File]::ReadAllText((Join-Path (Split-Path $PSScriptRoot -Parent) 'data\market-names.json')) | ConvertFrom-Json
$data = @($names.zseIsin.PSObject.Properties | ForEach-Object { [ordered]@{ isin = $_.Name; closePrice = 4615; percentageChange = -4.85; statsDate = @(2026, 12, 24) } })
$data += [ordered]@{ isin = 'ZW0000000000'; closePrice = 1; percentageChange = 40; statsDate = @(2026, 12, 24) }
Save 'zse.txt' (@{ data = $data } | ConvertTo-Json -Depth 5)
$m = Run 'zw'
Check 'Harare: cents become dollars' ([double]$m.zw.companies[0].cap -eq 46.15)
Check 'Harare: every share has a ticker and a name' (-not @($m.zw.companies | Where-Object { -not $_.t -or -not $_.name }).Count)

# Gaborone, and a country this run cannot refresh.
Reset-Pages
Save 'markets.json' '{"ke":{"exchange":"NSE","name":"x","sourceUrl":"y","asOf":"2026-12-24","companies":[{"t":"SCOM","name":"Safaricom","cap":33.75,"change":1}]},"eg":{"exchange":"EGX","name":"x","sourceUrl":"y","asOf":"2025-11-14","companies":[]}}'
$d = @(for ($i = 0; $i -lt 24; $i++) { [ordered]@{ instrid = "$(Tick $i)-EQO"; details = [ordered]@{ percentage_change = 0.5; statdate = '2026-12-24'; price = '1,005.77' } } })
Save 'bse.txt' (@{ domestic = $d } | ConvertTo-Json -Depth 5)
$m = Run 'bw,ke'
Check 'Gaborone: tickers and prices' (($m.bw.companies[0].t -eq 'AAA') -and ([double]$m.bw.companies[0].cap -eq 1005.77))
Check 'a country whose source fails keeps its prices and its day' (([double]$m.ke.companies[0].cap -eq 33.75) -and ([IO.File]::ReadAllText($out) -match '"asOf":\s*"2026-12-24"') -and ([IO.File]::ReadAllText($out) -notmatch 'T00:00:00'))
Check 'a list nobody refreshed for 120 days goes' ($null -eq $m.eg)

Get-ChildItem $tmp -File | Remove-Item -Force; Remove-Item $tmp -Force
if ($fails) { Write-Host "$fails check(s) failed"; exit 1 }
Write-Host 'All market checks passed.'
exit 0
