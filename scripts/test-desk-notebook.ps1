# The desk's notebook (desk-notebook.ps1): what is offered with a story, and what a line that
# leans on it must say. No network, no model.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'desk-notebook.ps1')
$script:failed = 0
$script:passed = 0
function Assert-Note([string]$Name, [bool]$Condition, [string]$Got = '') {
  if ($Condition) { $script:passed++; Write-Host "  PASS $Name" }
  else { $script:failed++; Write-Host "  FAIL $Name $Got" -ForegroundColor Red }
}
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('asj-notebook-' + [Guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Force (Join-Path $tmp 'data/archive'))
try {
  $utf8 = New-Object Text.UTF8Encoding($false)
  $story = { param($Id, $Headline, $Dek) '{"articleId":"' + $Id + '","headline":"' + $Headline + '","dek":"' + $Dek + '","paragraphs":["x"],"reach":2}' }
  $page = { param($Day, $Countries) [IO.File]::WriteAllText((Join-Path $tmp "data/archive/$Day.js"), ("window.__ASJ_ARCHIVE_DAY = { date: '$Day', byCountry: {`n" + ($Countries -join ",`n") + "`n}, markets: {} };"), $utf8) }
  $filler = 1..12 | ForEach-Object { & $story ('b' * 18 + '{0:00}' -f $_) ('Filler number ' + ('alpha', 'bravo', 'charlie', 'delta', 'echo', 'foxtrot', 'golf', 'hotel', 'india', 'juliet', 'kilo', 'lima')[$_ - 1] + ' in Sierra Leone') 'Nothing else.' }
  & $page '2026-12-16' @('"sl": [' + ((@(& $story ('a' * 20) 'Sierra Leone census reaches 89% of person enumeration' 'Statistics officials said enumerators had counted most residents by Tuesday.') + $filler) -join ',') + ']')
  & $page '2026-12-20' @('"gh": ' + (& $story ('c' * 20) 'Ghana census enumerators finish the count of residents' 'Statistics officials said enumeration ended.'))
  & $page '2026-12-29' @('"sl": [' + (& $story ('d' * 20) 'Sierra Leone census enumeration pauses again' 'Statistics officials said enumerators stop.') + ']')
  & $page '2026-10-01' @('"sl": [' + (& $story ('e' * 20) 'Sierra Leone census enumeration dates set' 'Statistics officials name enumerators.') + ']')
  [IO.File]::WriteAllText((Join-Path $tmp 'data/country-facts.js'), '// made up
window.ASJ_COUNTRY_FACTS = {"generated":"x","countries":{"mw":{"name":"Malawi","wb":{"growth":{"v":-0.7,"y":2025},"agJobs":{"v":62.04,"y":2025},"agShare":{"v":31.0,"y":2025},"remitUsd":{"v":1690881185.0,"y":2025},"remitGdp":{"v":0.6,"y":2025},"inflation":{"v":28.5,"y":2025},"exports":{"v":null,"y":null},"fdi":{"v":-20000000.0,"y":2025},"unemployment":{"v":5.1,"y":2025}}},"xx":{"wb":{"agJobs":{"v":50,"y":2025},"agShare":{"v":20,"y":2023}}}}};', $utf8)

  $book = Import-DeskNotebook $tmp ([datetime]'2026-12-29')
  Assert-Note 'a month of editions is read, and not the day itself or an older one' ($book.Stories -eq 14) "$($book.Stories)"
  $pause = [pscustomobject]@{ headline = 'Bio pauses Sierra Leone census count until 4 January'; dek = 'Statistics Sierra Leone enumerators resume person enumeration after the holidays.'; articleId = 'f' * 20 }
  $text = Get-NotebookText $book 'sl' $pause
  Assert-Note 'the earlier report on the same subject is offered with its day' ($text -ceq '- This paper, 16 December 2026: Sierra Leone census reaches 89% of person enumeration. Statistics officials said enumerators had counted most residents by Tuesday.') $text
  Assert-Note 'another country''s report is not' ($text -notmatch 'Ghana')
  $lone = Import-DeskNotebook $tmp ([datetime]'2026-12-30')
  Assert-Note 'a country whose day held one story, written as an object, is read too' ($lone.Earlier['gh'].Count -eq 1)
  Assert-Note 'a story is never its own earlier report' ((Get-NotebookText $lone 'sl' ([pscustomobject]@{ headline = 'Sierra Leone census enumeration pauses again'; dek = 'Statistics officials said enumerators stop.'; articleId = 'd' * 20 })) -notmatch '29 December')
  Assert-Note 'a story on something else is offered nothing' ((Get-NotebookText $book 'sl' ([pscustomobject]@{ headline = 'Freetown hosts a football final'; dek = 'The cup ends on Friday.' })) -eq '')
  Assert-Note 'a country the paper has not covered is offered nothing' ((Get-NotebookText $book 'zz' $pause) -eq '')
  Assert-Note 'no notebook, no text' ((Get-NotebookText $null 'sl' $pause) -eq '')

  $day = [datetime]'2026-12-29'
  $again = [pscustomobject]@{ headline = 'Sierra Leone census enumeration reaches 89% of people'; dek = 'Statistics officials said enumerators had counted most residents.'; articleId = '1' * 20 }
  Assert-Note 'the same story days later finds the first report' ((Get-NotebookTold $book 'sl' $again $day).Id -eq ('a' * 20))
  Assert-Note 'the next step of the matter shares fewer words' ($null -eq (Get-NotebookTold $book 'sl' ([pscustomobject]@{ headline = 'Bio sacks Sierra Leone statistics chief over census delays and unpaid wages'; dek = 'The president named an acting head; enumerators return to counting residents when arrears are settled.' }) $day))
  Assert-Note 'a report of a month ago is not a repeat' ($null -eq (Get-NotebookTold $book 'sl' $again ([datetime]'2027-01-10')))
  Assert-Note 'a story with nothing earlier is not a repeat' ($null -eq (Get-NotebookTold $book 'gh' $pause $day))

  $say = { param($H) Get-NotebookText $book 'mw' ([pscustomobject]@{ headline = $H; dek = 'A dek.' }) }
  Assert-Note 'a farm story gets how many live by farming' ((& $say 'Malawi fertiliser subsidy reaches 1 million households') -ceq '- World Bank, 2025: farming employed 62% of workers and made 31% of GDP.') (& $say 'Malawi fertiliser subsidy reaches 1 million households')
  Assert-Note 'a falling economy shrank' ((& $say 'Malawi parliament passes the 2027 budget') -ceq '- World Bank, 2025: the economy shrank 0.7%.') (& $say 'Malawi parliament passes the 2027 budget')
  Assert-Note 'dollars are rounded and named' ((& $say 'Diaspora remittances to Malawi rise') -ceq '- World Bank, 2025: remittances brought in $1.7 billion, 0.6% of GDP.') (& $say 'Diaspora remittances to Malawi rise')
  Assert-Note 'a figure the World Bank does not have is not offered' ((& $say 'Malawi exports rise 38%') -eq '')
  Assert-Note 'money that left is not told as money that came' ((& $say 'Malawi courts foreign investment') -eq '')
  Assert-Note 'unemployment is never offered' ((& $say 'Malawi unemployment worries graduates') -eq '')
  Assert-Note 'two years are not told as one' ((Get-NotebookText $book 'xx' ([pscustomobject]@{ headline = 'Maize harvest fails'; dek = '' })) -eq '')
  Assert-Note 'at most two figures' (@((& $say 'Malawi budget lifts farm inflation and remittances') -split "`n").Count -eq 2)

  $told = [pscustomobject]@{ headline = 'Egypt faces $5.7 billion in IMF repayments through 2030'; dek = 'The first year carries about $2 billion.'; paragraphs = @('Egypt owes the fund $5.7 billion between 2027 and 2030, starting with $2 billion.', 'x') }
  $packet = 'Egypt owes the fund $5.7 billion between 2027 and 2030, the ministry said on Monday. Fuel subsidies end for 23 million drivers by 30 June, it added. ' + 'The programme was agreed in 2022 after long talks in Cairo. Bread stays at 20 piastres for 69 million people on ration cards. Bread stays at 20 piastres for 69 million people on ration cards. The minister thanked everyone who came to the event.'
  Assert-Note 'the facts the top of the story leaves out are listed once each, in order' ((Get-NotebookFresh $told $packet) -ceq "- Fuel subsidies end for 23 million drivers by 30 June, it added.`n- Bread stays at 20 piastres for 69 million people on ration cards.") (Get-NotebookFresh $told $packet)
  $junk = 'Weather tomorrow: 29 December brings storms and 40 millimetres of rain to three provinces. For more financial news, call 0800 555 123 between 8 and 17 on weekdays. Thandeka Khumalo, a 31-year-old Johannesburg woman, said the question was personal. The minister cited Act 79 of 2016 on the settlement of tax disputes in Egypt.'
  Assert-Note 'another headline, a call to subscribe, an age and a law number are not facts' ((Get-NotebookFresh $told $junk) -eq '') (Get-NotebookFresh $told $junk)
  Assert-Note 'a packet that adds no figure offers nothing' ((Get-NotebookFresh $told 'Egypt owes the fund $5.7 billion between 2027 and 2030, the ministry said.') -eq '')
  $sa = [pscustomobject]@{ headline = 'South Africa identifies 87,951 unresolved cases'; dek = ''; paragraphs = @('Police have 87,951 unresolved cases.') }
  Assert-Note 'a figure grouped with a space is the same figure' ((Get-NotebookFresh $sa 'Police have yet to finalise 87 951 murder, rape and serious assault cases, the ministry said.') -eq '')
  Assert-Note 'French figures are compared as figures' ((Get-NotebookFresh $told ('Le pays doit 5,7 milliards de dollars au fonds. Les ' + [char]0x00E9 + 'coles perdent 12% de leur budget des la rentree prochaine.')) -match '^- Les .coles perdent 12%')

  $notes = $text + "`n- World Bank, 2025: farming employed 62% of workers and made 31% of GDP."
  Assert-Note 'an earlier figure with its day passes' ((Get-NotebookIssue 'The count had reached 89% of residents by 16 December, and enumerators now stop until 4 January.' $notes @('89', '16')) -eq '')
  Assert-Note 'the day may be told the American way' ((Get-NotebookIssue 'By December 16 the count had reached 89%.' $notes @('89')) -eq '')
  Assert-Note 'an earlier figure without its day does not' ((Get-NotebookIssue 'The count has reached 89% of residents.' $notes @('89')) -ne '')
  Assert-Note 'an official figure with its source and year passes' ((Get-NotebookIssue 'Farming employed 62% of workers in 2025, by World Bank figures.' $notes @('62', '2025')) -eq '')
  Assert-Note 'one with neither does not' ((Get-NotebookIssue 'Farming employs 62% of workers.' $notes @('62')) -ne '')
  Assert-Note 'one with another year does not' ((Get-NotebookIssue 'Farming employs 62% of workers, the World Bank said in 2026.' $notes @('62')) -ne '')
  Assert-Note 'a line whose figures are all in the source needs nothing' ((Get-NotebookIssue 'Growers get 50 kg each.' $notes @()) -eq '')
} finally { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue }
if ($script:failed) { Write-Host "[notebook-test] $script:failed failed" -ForegroundColor Red; exit 1 }
Write-Host "[notebook-test] OK - $script:passed checks"
exit 0
