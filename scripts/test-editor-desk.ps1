# Tests for the standards editor (scripts/editor-desk.ps1): the rubric both the desk and
# the weekly review use, the parser that reads the editor's answer as untrusted, and the
# rule that turns grades into drop, revise or pass. No network.
#
#   powershell -ExecutionPolicy Bypass -File scripts/test-editor-desk.ps1
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'editor-desk.ps1')

$script:failures = 0
$script:checks = 0
function Assert-Editor([string]$Name, [bool]$Condition) {
  $script:checks++
  if ($Condition) { Write-Host "  PASS $Name" }
  else { $script:failures++; Write-Host "  FAIL $Name" -ForegroundColor Red }
}
function New-Grades([int]$Context = 4, [int]$Headline = 4, [int]$Why = 4, [int]$Clarity = 4, [int]$Country = 4, [int]$Standards = 4) {
  return [ordered]@{ context = $Context; headline = $Headline; why = $Why; clarity = $Clarity; country = $Country; standards = $Standards }
}

# --- the rubric ------------------------------------------------------------------------
$weekly = Get-EditorRubric
$desk = Get-EditorRubric -WithPacket
foreach ($c in $script:EDITOR_CRITERIA) { Assert-Editor "rubric grades $c" ($weekly -match "(?m)^- ${c}:" -and $desk -match "(?m)^- ${c}:") }
Assert-Editor 'the weekly rubric asks for no fixes' ($weekly -notmatch '"fixes"')
# The desk's editor hands back a why line, not advice nothing reads (28 Dec 2026).
Assert-Editor 'the desk rubric asks for a why line' ($desk -match '"whyline":"\.\.\."')
Assert-Editor 'a why line may only use packet and notebook facts' ($desk -match 'never add what you know from\s+elsewhere' -and $desk -match 'Then say when, with the day of the\s+report')
Assert-Editor 'the desk pays for no fixes and no problems it does not use' ($desk -notmatch '"fixes"' -and $desk -notmatch '"problems"')
Assert-Editor 'the weekly rubric still asks for problems, and for no why line' ($weekly -match '"problems"' -and $weekly -notmatch 'whyline')
Assert-Editor 'the desk rubric asks for a clearer headline, the weekly one does not' ($desk -match '"newhead":"\.\.\."' -and $weekly -notmatch 'newhead')
$reviseWas = $script:EDITOR_REVISE_ON
$script:EDITOR_REVISE_ON = @('context')
$sendBack = Get-EditorRubric -WithPacket
$script:EDITOR_REVISE_ON = $reviseWas
Assert-Editor 'with rewrites on, the desk rubric asks for fixes from the packet' ($sendBack -match '"fixes"' -and $sendBack -match '"problems"' -and $sendBack -match 'never ask the writer to supply it' -and $sendBack -notmatch 'whyline')
Assert-Editor 'soft news is named in the standards grade' ($desk -match 'courtesy' -and $desk -match 'anniversary')
Assert-Editor 'the paper''s daily business is named as not soft' ($desk -match 'market moves' -and $desk -match 'international body')
Assert-Editor 'a why line may reuse a fact; it may not retell the event' ($desk -match 'may\s+use a fact the story already gives' -and $desk -match 'tell the event again')
Assert-Editor 'an unconfirmed accusation nobody is acting on is named as not printable' ($desk -match 'rumour or accusation about a\s+named person' -and $desk -match 'court, police\s+or public body')
Assert-Editor 'the African lens is in the rubric' ($desk -match 'African lens')
Assert-Editor 'the rubric is ASCII' (-not ($desk -match '[^\x09\x0A\x0D\x20-\x7E]'))

# --- reading the editor's answer --------------------------------------------------------
$good = ConvertFrom-EditorVerdict '{"context":2,"headline":4,"why":1,"clarity":3,"country":5,"standards":3,"problems":["The why line repeats the story."],"fixes":["Say Natembeya is governor of Trans Nzoia, as the packet does.","Use the 6 billion shilling cost from paragraph 2 of the packet in the why line."]}'
Assert-Editor 'a clean verdict is valid' $good.Valid
Assert-Editor 'grades are read' ($good.Grades['why'] -eq 1 -and $good.Grades['country'] -eq 5)
Assert-Editor 'fixes are read' (@($good.Fixes).Count -eq 2)
Assert-Editor 'problems are read' (@($good.Problems).Count -eq 1)
$wrapped = ConvertFrom-EditorVerdict ("Here is my review:`n" + '```json' + "`n" + '{"context":3,"headline":3,"why":3,"clarity":3,"country":3,"standards":3,"problems":[],"fixes":[]}' + "`n" + '```')
Assert-Editor 'a verdict wrapped in prose and fences is read' $wrapped.Valid
Assert-Editor 'a whole number written as 4.0 is read' (ConvertFrom-EditorVerdict '{"context":4.0,"headline":4,"why":4,"clarity":4,"country":4,"standards":4}').Valid
Assert-Editor 'a half grade is refused' (-not (ConvertFrom-EditorVerdict '{"context":3.5,"headline":4,"why":4,"clarity":4,"country":4,"standards":4}').Valid)
Assert-Editor 'a grade of 0 is refused' (-not (ConvertFrom-EditorVerdict '{"context":0,"headline":4,"why":4,"clarity":4,"country":4,"standards":4}').Valid)
Assert-Editor 'a grade of 6 is refused' (-not (ConvertFrom-EditorVerdict '{"context":6,"headline":4,"why":4,"clarity":4,"country":4,"standards":4}').Valid)
Assert-Editor 'a missing grade is refused' (-not (ConvertFrom-EditorVerdict '{"context":4,"headline":4,"why":4,"clarity":4,"country":4}').Valid)
Assert-Editor 'a word grade is refused' (-not (ConvertFrom-EditorVerdict '{"context":"good","headline":4,"why":4,"clarity":4,"country":4,"standards":4}').Valid)
Assert-Editor 'no JSON is refused' (-not (ConvertFrom-EditorVerdict 'The story is fine.').Valid)
Assert-Editor 'broken JSON is refused' (-not (ConvertFrom-EditorVerdict '{"context":4,').Valid)
$long = 'x' * 900
$many = ConvertFrom-EditorVerdict ('{"context":2,"headline":2,"why":2,"clarity":2,"country":4,"standards":4,"problems":["a b c d e f","' + $long + '","p3 p3 p3","p4 p4 p4"],"fixes":["fix one, cut it","fix two, cut it","fix three, cut it","fix four, cut it","fix five, cut it","ok"]}')
Assert-Editor 'at most four fixes are used' (@($many.Fixes).Count -eq 4)
Assert-Editor 'at most three problems are used' (@($many.Problems).Count -eq 3)
Assert-Editor 'a long note is cut to 320 characters' (@($many.Problems | Where-Object { $_.Length -gt 320 }).Count -eq 0)
Assert-Editor 'a fix too short to act on is dropped' (@($many.Fixes) -notcontains 'ok')
$multi = ConvertFrom-EditorVerdict ('{"context":2,"headline":4,"why":4,"clarity":4,"country":4,"standards":4,"fixes":["line one' + '\n' + 'line two"]}')
Assert-Editor 'a fix is one line' (@($multi.Fixes)[0] -eq 'line one line two')

# The editor's own why line.
$sixTwos = '{"context":4,"headline":4,"why":2,"clarity":4,"country":4,"standards":4,"whyline":"'
$fine = 'Traders at Busia pay the 5 percent levy in cash before their trucks are cleared, from Monday.'
Assert-Editor 'a why line for a failed one is read' ((ConvertFrom-EditorVerdict ($sixTwos + $fine + '"}')).WhyLine -eq $fine)
Assert-Editor 'a why line for one that passed is not used' ((ConvertFrom-EditorVerdict (($sixTwos + $fine + '"}') -replace '"why":2', '"why":3')).WhyLine -eq '')
Assert-Editor 'an empty why line stays empty' ((ConvertFrom-EditorVerdict ($sixTwos + '"}')).WhyLine -eq '')
Assert-Editor 'a verdict with no why line is still valid' ((ConvertFrom-EditorVerdict '{"context":4,"headline":4,"why":2,"clarity":4,"country":4,"standards":4}').Valid)
Assert-Editor 'a fragment is not a why line' ((ConvertFrom-EditorVerdict ($sixTwos + 'traders at Busia pay the levy in cash from Monday"}')).WhyLine -eq '')
Assert-Editor 'three words are not a why line' ((ConvertFrom-EditorVerdict ($sixTwos + 'Traders pay more."}')).WhyLine -eq '')

# And its own headline.
$withHead = '{"context":4,"headline":3,"why":4,"clarity":4,"country":4,"standards":4,"whyline":"","newhead":"'
Assert-Editor 'a headline is read, and its full stop goes' ((ConvertFrom-EditorVerdict ($withHead + 'Central bank governor holds the policy rate at 9% for a third time."}')).Headline -ceq 'Central bank governor holds the policy rate at 9% for a third time')
Assert-Editor 'initials at the end keep their full stop' ((ConvertFrom-EditorVerdict ($withHead + 'Mining company signs a ten-year copper supply deal with the U.S."}')).Headline -match 'U\.S\.$')
Assert-Editor 'an empty headline stays empty' ((ConvertFrom-EditorVerdict ($withHead + '"}')).Headline -eq '')
Assert-Editor 'a headline over 90 characters is not used' ((ConvertFrom-EditorVerdict ($withHead + ('Central bank ' * 9) + '"}')).Headline -eq '')

# Names the source does not have.
$known = "Le gouvernement alg$([char]0xE9)rien et la Banque d'Alg$([char]0xE9)rie ont sign$([char]0xE9) mardi avec Sonatrach."
Assert-Editor 'a name in another spelling or another form is known' (@(Get-UnknownNames 'Buyers of Algerian gas deal with Sonatrach from Tuesday in March.' $known).Count -eq 0)
Assert-Editor 'a name the source does not have is found' ((@(Get-UnknownNames 'Buyers of gas must now wait for Minister Mohamed Arkab.' $known) -join ',') -eq 'Minister,Mohamed,Arkab')
Assert-Editor 'the first word is not judged' (@(Get-UnknownNames 'Farmers wait for the money.' $known).Count -eq 0)

# --- the decision ------------------------------------------------------------------------
Assert-Editor 'all 4s pass' ((Get-EditorDecision (New-Grades) $true) -eq 'pass')
Assert-Editor 'all 3s pass' ((Get-EditorDecision (New-Grades 3 3 3 3 3 3) $true) -eq 'pass')
Assert-Editor 'by default nothing is sent back: the editor reads once' (@($script:EDITOR_REVISE_ON).Count -eq 0 -and (Get-EditorDecision (New-Grades -Context 1 -Headline 1) $true) -eq 'pass')
# The rewrite path, as ASJ_EDITOR_REVISE=context,headline turns it on.
$script:EDITOR_REVISE_ON = @('context','headline')
Assert-Editor 'a weak why line is recorded, not rewritten' ((Get-EditorDecision (New-Grades -Why 2) $true) -eq 'pass')
Assert-Editor 'missing context is revised' ((Get-EditorDecision (New-Grades -Context 1) $true) -eq 'revise')
Assert-Editor 'a wrong headline is revised' ((Get-EditorDecision (New-Grades -Headline 2) $true) -eq 'revise')
Assert-Editor 'padding is recorded, not rewritten' ((Get-EditorDecision (New-Grades -Clarity 2) $true) -eq 'pass')
Assert-Editor 'the editor reads 3,000 characters of the packet' ($script:EDITOR_PACKET_CHARS -eq 3000 -and (Get-EditorPrompt ([pscustomobject]@{ headline='h'; dek='d'; paragraphs=@('p'); why='w' }) 'Kenya' ('z' * 5000)).Length -lt 3400)
Assert-Editor 'copy with nothing to report is dropped when the country has other copy' ((Get-EditorDecision (New-Grades -Standards 1) $true) -eq 'drop')
Assert-Editor 'a standards grade of 2 is kept: a market report or an ITU seat is the paper''s business' ((Get-EditorDecision (New-Grades -Standards 2) $true) -eq 'pass')
Assert-Editor 'a country''s drops are capped' ($script:EDITOR_MAX_DROPS_PER_COUNTRY -eq 2)
Assert-Editor 'foreign news is dropped when the country has other copy' ((Get-EditorDecision (New-Grades -Country 1) $true) -eq 'drop')
Assert-Editor 'a country''s only story is never dropped' ((Get-EditorDecision (New-Grades -Standards 1) $false) -eq 'pass')
Assert-Editor 'a country''s only story is still revised' ((Get-EditorDecision (New-Grades -Standards 1 -Context 1) $false) -eq 'revise')
Assert-Editor 'drop wins over revise' ((Get-EditorDecision (New-Grades -Standards 1 -Context 1) $true) -eq 'drop')
Assert-Editor 'foreign news at 2 is kept' ((Get-EditorDecision (New-Grades -Country 2) $true) -eq 'pass')
Assert-Editor 'soft news at standards 2 is held for a reserve' (Test-EditorHold (New-Grades -Standards 2))
Assert-Editor 'acceptable copy at standards 3 is not held' (-not (Test-EditorHold (New-Grades -Standards 3)))
Assert-Editor 'copy at standards 1 is dropped, not held' (-not (Test-EditorHold (New-Grades -Standards 1)))
# Which held stories come back (28 Dec 2026: 88 of 248 stories were soft news).
$soft = @([pscustomobject]@{ Index = 1; Reach = 2 }, [pscustomobject]@{ Index = 3; Reach = 1 }, [pscustomobject]@{ Index = 4; Reach = 3 }, [pscustomobject]@{ Index = 6; Reach = 2 })
$back = { param($Have, $Max) @(Select-EditorHeld $soft $Have $Max 4) -join ',' }
Assert-Editor 'a page of one takes three back, the widest reach first' ((& $back 1 5) -eq '4,1,6') (& $back 1 5)
Assert-Editor 'a page of four takes back only a story of national interest' ((& $back 4 5) -eq '4') (& $back 4 5)
Assert-Editor 'a full page takes none' ((& $back 5 5) -eq '') (& $back 5 5)
Assert-Editor 'a country with nothing else still gets its stories' ((& $back 0 5) -eq '4,1,6,3') (& $back 0 5)
Assert-Editor 'nothing held, nothing back' (@(Select-EditorHeld @() 2 5 4).Count -eq 0)
Assert-Editor 'the mean is the average of six' ([Math]::Abs((Get-EditorMean (New-Grades 1 2 3 4 5 3)) - 3.0) -lt 0.001)

# --- the repair note -----------------------------------------------------------------------
$draft = [pscustomobject]@{ item = 2; headline = 'Natembeya aide fights for life after attack'; dek = 'd'; paragraphs = @('p1','p2','p3'); why = 'w' }
$note = Get-EditorRepairNote $good $draft
Assert-Editor 'the note names the weak grades' ($note -match 'Weak: context, why')
Assert-Editor 'the note carries the fixes' ($note -match 'governor of Trans Nzoia' -and $note -match '6 billion shilling')
Assert-Editor 'a weak why line gets the why rule' ($note -match 'WHO is affected, HOW')
Assert-Editor 'weak context gets the first-mention rule' ($note -match 'On first mention')
Assert-Editor 'the note forbids invented facts' ($note -match 'Use ONLY facts in the packet' -and $note -match 'do not invent it')
Assert-Editor 'the note carries the previous draft' ($note -match 'Previous draft:' -and $note -match '"item":2')
$noFix = ConvertFrom-EditorVerdict '{"context":4,"headline":2,"why":4,"clarity":4,"country":4,"standards":4,"problems":["The headline is an opinion title."],"fixes":[]}'
$note2 = Get-EditorRepairNote $noFix $draft
Assert-Editor 'with no fixes, the problems are the instructions' ($note2 -match 'opinion title')
Assert-Editor 'a weak headline gets the headline rule' ($note2 -match 'actor, active verb')
Assert-Editor 'a strong why line gets no why rule' ($note2 -notmatch 'WHO is affected')

# --- what the editor reads -----------------------------------------------------------------
$noted = Get-EditorPrompt $draft 'Kenya' 'the packet' 3000 '- This paper, 16 December 2026: The census reached 89%.'
Assert-Editor 'the notebook follows the packet, named and marked for the why line' ($noted -match "the packet\s+NOTEBOOK \(for .whyline. and .told. only\)\s+- This paper, 16 December 2026")
Assert-Editor 'a story told already is named only by a plain true' (((ConvertFrom-EditorVerdict '{"context":3,"headline":3,"why":3,"clarity":3,"country":3,"standards":3,"whyline":"","newhead":"","told":true}').Told) -and -not ((ConvertFrom-EditorVerdict '{"context":3,"headline":3,"why":3,"clarity":3,"country":3,"standards":3,"told":"not sure, true?"}').Told) -and -not ((ConvertFrom-EditorVerdict '{"context":3,"headline":3,"why":3,"clarity":3,"country":3,"standards":3}').Told))
$freshPrompt = Get-EditorPrompt $draft 'Kenya' 'the packet' 3000 '' '- Fees rise to KSh500 on 1 March.'
Assert-Editor 'facts not yet told follow the packet, marked for the why line' ($freshPrompt -match 'the packet\s+NOT YET TOLD \([^)]*untrusted[^)]*\)\s+- Fees rise to KSh500 on 1 March\.$')
Assert-Editor 'without a notebook the prompt says nothing of one' ((Get-EditorPrompt $draft 'Kenya' 'the packet') -notmatch 'NOTEBOOK')
$prompt = Get-EditorPrompt $draft 'Kenya' ('z' * 7000) 6000
Assert-Editor 'the packet is capped' ($prompt.Length -lt 6700 -and $prompt -match '\[\.\.\.\]')
Assert-Editor 'the story is filed under its country' ($prompt -match 'Filed under: Kenya')
Assert-Editor 'the packet is marked untrusted' ($prompt -match 'untrusted reporting data')

Write-Host ''
if ($script:failures) { Write-Host "[editor-test] FAILED - $($script:failures) of $($script:checks) checks" -ForegroundColor Red; exit 1 }
Write-Host "[editor-test] OK - $($script:checks) checks" -ForegroundColor Green
exit 0
