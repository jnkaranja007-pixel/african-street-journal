# The desk's notebook (desk-notebook.ps1): which earlier report of the paper reads like the
# story in hand. No network, no model.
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

  $book = Import-DeskNotebook $tmp ([datetime]'2026-12-29')
  Assert-Note 'a month of editions is read, and not the day itself or an older one' ($book.Stories -eq 14) "$($book.Stories)"
  $pause = [pscustomobject]@{ headline = 'Bio pauses Sierra Leone census count until 4 January'; dek = 'Statistics Sierra Leone enumerators resume person enumeration after the holidays.'; articleId = 'f' * 20 }
  $ids = { param($Book, $Code, $Story) (@(Get-NotebookEarlier $Book $Code $Story) | ForEach-Object { $_.Id }) -join ' ' }
  Assert-Note 'the earlier report on the same subject is found, and not another country''s' ((& $ids $book 'sl' $pause) -eq ('a' * 20)) (& $ids $book 'sl' $pause)
  $lone = Import-DeskNotebook $tmp ([datetime]'2026-12-30')
  Assert-Note 'a country whose day held one story, written as an object, is read too' ($lone.Earlier['gh'].Count -eq 1)
  Assert-Note 'a story is never its own earlier report' ((& $ids $lone 'sl' ([pscustomobject]@{ headline = 'Sierra Leone census enumeration pauses again'; dek = 'Statistics officials said enumerators stop.'; articleId = 'd' * 20 })) -notmatch 'd{20}')
  Assert-Note 'a story on something else finds nothing' ((& $ids $book 'sl' ([pscustomobject]@{ headline = 'Freetown hosts a football final'; dek = 'The cup ends on Friday.' })) -eq '')
  Assert-Note 'a country the paper has not covered finds nothing' ((& $ids $book 'zz' $pause) -eq '' -and (& $ids $null 'sl' $pause) -eq '')

  $day = [datetime]'2026-12-29'
  $again = [pscustomobject]@{ headline = 'Sierra Leone census enumeration reaches 89% of people'; dek = 'Statistics officials said enumerators had counted most residents.'; articleId = '1' * 20 }
  Assert-Note 'the same story days later finds the first report' ((Get-NotebookTold $book 'sl' $again $day).Id -eq ('a' * 20))
  Assert-Note 'the editor reads it with its day' ((Get-NotebookText (Get-NotebookTold $book 'sl' $again $day)) -ceq '16 December 2026: Sierra Leone census reaches 89% of person enumeration. Statistics officials said enumerators had counted most residents by Tuesday.' -and (Get-NotebookText $null) -eq '')
  Assert-Note 'the next step of the matter shares fewer words' ($null -eq (Get-NotebookTold $book 'sl' ([pscustomobject]@{ headline = 'Bio sacks Sierra Leone statistics chief over census delays and unpaid wages'; dek = 'The president named an acting head; enumerators return to counting residents when arrears are settled.' }) $day))
  Assert-Note 'a report of a month ago is not a repeat' ($null -eq (Get-NotebookTold $book 'sl' $again ([datetime]'2027-01-10')))
  Assert-Note 'a story with nothing earlier is not a repeat' ($null -eq (Get-NotebookTold $book 'gh' $pause $day))

} finally { Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue }
if ($script:failed) { Write-Host "[notebook-test] $script:failed failed" -ForegroundColor Red; exit 1 }
Write-Host "[notebook-test] OK - $script:passed checks"
exit 0
