#Requires -Version 5.1
<#
.SYNOPSIS
  Regression checks for the full on-site story publication contract.
#>

$ErrorActionPreference = 'Stop'
$validator = Join-Path $PSScriptRoot 'validate-briefs.ps1'
$writer = Join-Path $PSScriptRoot 'write-briefs.ps1'
$fixture = [IO.Path]::Combine([IO.Path]::GetTempPath(), 'asj-story-contract-' + [guid]::NewGuid().ToString('N') + '.js')
$feedFixture = [IO.Path]::Combine([IO.Path]::GetTempPath(), 'asj-thin-feed-' + [guid]::NewGuid().ToString('N') + '.json')
$metricsFixture = [IO.Path]::Combine([IO.Path]::GetTempPath(), 'asj-thin-metrics-' + [guid]::NewGuid().ToString('N') + '.json')
$outFixture = [IO.Path]::Combine([IO.Path]::GetTempPath(), 'asj-thin-output-' + [guid]::NewGuid().ToString('N') + '.json')
$utf8 = New-Object Text.UTF8Encoding($false)

# Load only the production grounding helpers without executing the writer. This keeps
# regressions tied to the exact functions used in the publication path.
$writerSource = [IO.File]::ReadAllText($writer, [Text.Encoding]::UTF8)
$parseTokens = $null
$parseErrors = $null
$writerAst = [Management.Automation.Language.Parser]::ParseInput($writerSource, [ref]$parseTokens, [ref]$parseErrors)
if ($parseErrors.Count) { throw 'writer could not be parsed for grounding tests' }
$groundingDefinitions = New-Object System.Collections.Generic.List[string]
foreach ($functionName in @('Convert-NumberScanText','ConvertTo-NumberKey','Get-NumberReadings','Get-RelativeTimeWords','Get-CopiedRuns','Get-SubstantialCopies','Get-NumberKeys','Get-UngroundedNumbers','Get-UngroundedMonths','Format-PacketStamp','Get-ItemEvidenceText','Get-ItemUngroundedMonths','Get-LensGroundingIssues','Get-LensRelevanceBand','Get-LensBandWhy','Limit-DeskSentence','Test-DeskSentenceEndsBadly','ConvertTo-EnglishFigures','ConvertTo-NumeralStyle','Test-SpeculativeText','Resolve-LensScore','Get-StockPhraseRules','Get-StockPhraseHits','Get-RepeatedSentences','Get-DraftStyleIssues','Get-StyleRepairNote','Get-DeskLanguageHits','Remove-DeskLanguage','Get-WordCount','Remove-SilenceLines','Get-OverdueFutureDates','Get-OldNewsDate','Test-BrokenCharacters','Test-StreetAddress')) {
  $definition = $writerAst.FindAll({
    param($node)
    $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $functionName
  }, $true) | Select-Object -First 1
  if (-not $definition) { throw "writer is missing $functionName" }
  $groundingDefinitions.Add($definition.Extent.Text)
}
Invoke-Expression ($groundingDefinitions.ToArray() -join "`n")
# The writer dot-sources story-shape.ps1 (Test-WhyRestatesDek, used by Get-DraftStyleIssues).
. (Join-Path $PSScriptRoot 'story-shape.ps1')
# ...and the Wall Street Journal checks, which Get-DraftStyleIssues also runs.
. (Join-Path $PSScriptRoot 'news-ranking.ps1')
. (Join-Path $PSScriptRoot 'wsj-standards.ps1')
$STORY_LENSES = @('farmers','investors','diaspora')

function Write-Fixture([int]$ParagraphCount, [switch]$BadLens, [switch]$ShortStory) {
  $allParagraphs = @(
    'The transport ministry opened a new freight checkpoint on Tuesday after a month-long trial. Officials said the site will inspect trucks moving between the capital and the northern farming corridor, where delays had pushed delivery times beyond two days during the busiest market weeks.',
    'The ministry said forty inspectors will work in rotating teams and publish daily queue estimates. Two trade groups that monitored the trial reported shorter waits, although both said the test covered fewer vehicles than a normal harvest-season day and should not be treated as a final measure.',
    'Drivers can continue using the older crossing while the new lane is assessed. The ministry has not announced a permanent timetable. Farmers and wholesalers will be watching whether the added capacity lowers spoilage risk and transport costs once crop volumes rise later in the season.'
  )
  $paragraphs = if ($ShortStory) {
    @('Officials opened the checkpoint.', 'Truck inspections started on Tuesday.', 'Daily queue estimates will be published.')
  } else {
    @($allParagraphs | Select-Object -First $ParagraphCount)
  }
  $story = [ordered]@{
    articleId = 'fixture-story-1'
    headline = 'New freight checkpoint targets farm corridor delays'
    dek = 'A month-long trial moves into daily service with queue reporting and forty inspectors.'
    paragraphs = $paragraphs
    body = $paragraphs -join "`n`n"
    why = 'Shorter queues could reduce spoilage and transport costs for farmers and wholesalers.'
    lensVersion = 1
    lenses = @{
      farmers = @{ score = 94; why = 'Shorter freight queues could reduce spoilage and transport costs for farmers moving harvests.' }
      investors = @{ score = $(if ($BadLens) { 140 } else { 66 }); why = 'Published queue estimates give logistics operators a clearer measure of freight delays and capacity.' }
      diaspora = @{ score = 28; why = 'The checkpoint has limited direct diaspora impact unless household deliveries use this northern corridor.' }
    }
    topic = 'Business'
    published = '2026-08-20T08:00:00Z'
    editorialScore = 8.4
    selectionScore = 8.4
    confidence = 'high'
    corroboration = 2
    scoreBreakdown = @{ relevance = 3; evidence = 2 }
    rankReasons = @('explicit country match', 'corroborated by two outlets')
    sources = @(
      @{ name = 'Fixture Daily'; url = 'https://example.com/report' },
      @{ name = 'Fixture Radio'; url = 'https://example.org/update' }
    )
  }
  $payload = [ordered]@{
    generated = '2026-08-20T09:00:00Z'
    dates = @{ xx = '2026-08-20T09:00:00Z' }
    byCountry = @{ xx = @($story) }
    markets = @{}
  }
  $json = $payload | ConvertTo-Json -Depth 12
  [IO.File]::WriteAllText($fixture, "window.UNITED_AFRICA_BRIEFS = $json;", $utf8)
}

try {
  Write-Fixture 3
  & powershell -NoProfile -ExecutionPolicy Bypass -File $validator -BriefsFile $fixture -MinStoryPackages 1 *> $null
  if ($LASTEXITCODE -ne 0) { throw 'valid full story was rejected' }
  Write-Host 'PASS valid three-paragraph story is publishable'

  Write-Fixture 3 -BadLens
  & powershell -NoProfile -ExecutionPolicy Bypass -File $validator -BriefsFile $fixture -MinStoryPackages 1 *> $null
  if ($LASTEXITCODE -eq 0) { throw 'invalid lens package was accepted' }
  Write-Host 'PASS out-of-range lens score is rejected'

  Write-Fixture 2
  & powershell -NoProfile -ExecutionPolicy Bypass -File $validator -BriefsFile $fixture -MinStoryPackages 1 *> $null
  if ($LASTEXITCODE -eq 0) { throw 'invalid two-paragraph story was accepted' }
  Write-Host 'PASS undersized two-paragraph story is rejected'

  Write-Fixture 3 -ShortStory
  & powershell -NoProfile -ExecutionPolicy Bypass -File $validator -BriefsFile $fixture -MinStoryPackages 1 *> $null
  if ($LASTEXITCODE -eq 0) { throw 'invalid short story was accepted' }
  Write-Host 'PASS story below the concise floor is rejected'

  $missing = @(Get-UngroundedNumbers 'The gates open at 6:00.' 'Ouverture des portes a 6h00.')
  if ($missing.Count) { throw 'equivalent clock formatting was rejected' }
  Write-Host 'PASS equivalent clock formatting is grounded'

  $missing = @(Get-UngroundedNumbers 'The project serves 27 districts.' 'The project serves several districts.')
  if ($missing.Count -ne 1 -or $missing[0] -ne '27') { throw 'invented figure was not rejected' }
  Write-Host 'PASS invented figure is rejected'

  $missing = @(Get-UngroundedNumbers 'The plan is worth 1 trillion dinars.' 'Le plan vaut 1000 milliards de dinars.')
  if ($missing.Count -ne 1 -or $missing[0] -notmatch '1\s*trillion') { throw 'magnitude conversion was accepted' }
  Write-Host 'PASS magnitude conversion is rejected'

  $missing = @(Get-UngroundedNumbers 'The plan is worth 1000 billion dinars.' 'Le plan vaut 1000 milliards de dinars.')
  if ($missing.Count) { throw 'faithful magnitude translation was rejected' }
  Write-Host 'PASS faithful magnitude translation is grounded'

  $missing = @(Get-UngroundedNumbers 'Africa 24 reported the decision.' 'Africa 24')
  if ($missing.Count) { throw 'numbered outlet attribution was rejected' }
  Write-Host 'PASS numbered outlet attribution is grounded'

  $arabicAnd = [string][char]0x0648
  $missing = @(Get-UngroundedNumbers 'The league moved the start to September 12.' ("The league moved to 11 and $arabicAnd" + '12 September.'))
  if ($missing.Count) { throw 'Arabic conjunction-attached figure was rejected' }
  Write-Host 'PASS Arabic conjunction-attached figure is grounded'

  $arabicTwelve = ([string][char]0x0661) + ([string][char]0x0662)
  $missing = @(Get-UngroundedNumbers 'The league moved the start to September 12.' ("The league moved to $arabicAnd$arabicTwelve September."))
  if ($missing.Count) { throw 'Arabic-Indic figure was rejected' }
  Write-Host 'PASS Arabic-Indic figure is grounded'

  # 4 Nov 2026: "as of March 11, 2026" from a Portuguese report that gave no date. 11 and
  # 2026 came from the report's own publication stamp, so the number check passed it.
  # The stamp is a real [datetime], as pwsh reads it out of feed-items.json.
  $ebola = [pscustomobject]@{
    source = 'Folha 8'; title = 'Mais de 5.100 mortos e 10.500 infectados com Ebola na RDCongo'
    articleEvidence = 'O Instituto Nacional de Saude Publica confirmou ate a data 5.103 mortos e 10.467 infectados com Ebola na RDCongo. Nas ultimas 24 horas morreram 45 pessoas. O surto da Africa Ocidental de 2014-2016 fez 28.616 casos e 11.325 mortos.'
    published = New-Object DateTime(2026, 11, 3, 18, 36, 30, [DateTimeKind]::Utc)
  }
  $ebolaDraft = 'The institute confirmed 5,103 deaths and 10,467 infections from Ebola as of March 11, 2026.'
  $missing = @(Get-UngroundedNumbers $ebolaDraft (Get-ItemEvidenceText $ebola))
  if ($missing.Count) { throw "the Ebola draft's figures should pass the number check, as on the desk: $($missing -join ', ')" }
  $missing = @(Get-ItemUngroundedMonths $ebolaDraft $ebola)
  if ($missing.Count -ne 1 -or $missing[0] -ne 'March 11, 2026') { throw "a month the source never gives was not caught: $($missing -join ', ')" }
  if ((Get-ItemEvidenceText $ebola -NoStamps) -match '18:36' -or (Get-ItemEvidenceText $ebola) -notmatch '18:36') { throw '-NoStamps should drop the stamp and only -NoStamps' }
  # 15 Dec 2026: the stamp reads the same in every culture, with its weekday, never as
  # "11/03/2026" (3 November in the US, 11 March elsewhere).
  if ((Get-ItemEvidenceText $ebola) -notmatch '(?m)^2026-11-03 18:36 UTC \(Tuesday\)$') { throw "the packet stamp should read 2026-11-03 18:36 UTC (Tuesday): $(Get-ItemEvidenceText $ebola)" }
  Write-Host 'PASS a month the source never gives is caught though its numbers pass (Ebola, 4 Nov 2026)'

  # 5 Nov 2026: figures written against a currency letter were never read, and a decimal
  # point that moved kept the same digits.
  $missing = @(Get-UngroundedNumbers 'Zambia plans to borrow K640 billion next year.' 'The budget plans borrowing of K64 billion next year.')
  if ($missing.Count -ne 1 -or $missing[0] -notmatch '640') { throw "K640 billion against K64 billion passed: $($missing -join ', ')" }
  if (@(Get-UngroundedNumbers 'Zambia plans to borrow K64 billion.' 'The budget plans borrowing of K64 billion.').Count) { throw 'a currency-glued figure the source gives was rejected' }
  $missing = @(Get-UngroundedNumbers 'The state raised N45bn.' 'The state raised N4.5bn from the bond.')
  if ($missing.Count -ne 1) { throw "N45bn against N4.5bn passed: $($missing -join ', ')" }
  $missing = @(Get-UngroundedNumbers 'Inflation rose 25% in October.' 'L''inflation a progresse de 2,5 % en octobre.')
  if ($missing.Count -ne 1) { throw "25% against 2,5 % passed: $($missing -join ', ')" }
  if (@(Get-UngroundedNumbers 'Inflation rose 2.5% in October.' 'L''inflation a progresse de 2,5 % en octobre.').Count) { throw '2.5% from 2,5 % was rejected' }
  $missing = @(Get-UngroundedNumbers 'The fund reaches 1.5 million farmers.' 'The fund reaches 15 million farmers.')
  if ($missing.Count -ne 1) { throw "1.5 million against 15 million passed: $($missing -join ', ')" }
  if (@(Get-UngroundedNumbers 'Prices rose 12 percent.' 'Prices rose 12% in a year.').Count) { throw '12 percent from 12% was rejected' }
  if (@(Get-UngroundedNumbers 'About 4.5 billion dinars were spent.' 'Pres de 4,5 milliards de dinars ont ete depenses.').Count) { throw '4.5 billion from 4,5 milliards was rejected' }
  Write-Host 'PASS currency-glued figures and moved decimal points are caught; faithful conversions pass'

  $missing = @(Get-UngroundedMonths 'The bulletin came out on Monday, November 3.' 'O boletim saiu a 3 de Novembro de 2026.' $null)
  if ($missing.Count) { throw "a month the source names in Portuguese was rejected: $($missing -join ', ')" }
  $missing = @(Get-ItemUngroundedMonths 'The institute gave the figures as of November 3, 2026.' $ebola)
  if ($missing.Count) { throw "the publication month was rejected: $($missing -join ', ')" }
  $missing = @(Get-UngroundedMonths 'The vote is due in March and the count by December.' ("Le scrutin aura lieu en mars et le d" + [char]0x00E9 + 'pouillement avant d' + [char]0x00E9 + 'cembre.') $null)
  if ($missing.Count) { throw "French month names (accented) were rejected: $($missing -join ', ')" }
  $missing = @(Get-UngroundedMonths 'Work started in August and ends on November 3.' 'Las obras empezaron en agosto. Fin previsto: 03/11/2026.' $null)
  if ($missing.Count) { throw "a Spanish month or a numeric date was rejected: $($missing -join ', ')" }
  Write-Host 'PASS a month named in the evidence (any of four languages), in a numeric date or as the publication month is grounded'

  $missing = @(Get-UngroundedMonths 'Prices have risen since May.' 'Prices may rise again, traders said.' $null)
  if ($missing.Count -ne 1 -or $missing[0] -ne 'May') { throw 'the verb "may" grounded the month May' }
  $missing = @(Get-UngroundedMonths 'The plant reopened in August.' 'The plant closed two years ago.' $null)
  if ($missing.Count -ne 1) { throw 'the word "ago" grounded August' }
  $missing = @(Get-UngroundedMonths 'The count closed on Nov. 3.' 'The count closed on Tuesday.' $null)
  if ($missing.Count -ne 1 -or $missing[0] -ne 'Nov. 3') { throw "an abbreviated month was not checked: $($missing -join ', ')" }
  $missing = @(Get-UngroundedMonths 'Thousands joined the Women''s March, and May Ndlovu spoke. Prices may fall.' 'Milhares juntaram-se ao protesto.' $null)
  if ($missing.Count) { throw "a word or a name was read as a month: $($missing -join ', ')" }
  Write-Host 'PASS "may", "ago" and names are not months; an abbreviated month is checked'

  $lensFixture = [pscustomobject]@{ lenses = [pscustomobject]@{
    farmers = [pscustomobject]@{ score = 12; why = 'The report establishes no direct effect on farmers or agricultural markets.' }
    investors = [pscustomobject]@{ score = 70; why = 'The report names a direct change to company licensing and capital requirements.' }
    diaspora = [pscustomobject]@{ score = 10; why = 'The report establishes no direct effect on diaspora travel, families or money.' }
  } }
  $lensIssues = @(Get-LensGroundingIssues $lensFixture)
  if ($lensIssues.Count) { throw "grounded lens package was rejected: $($lensIssues -join '; ')" }
  Write-Host 'PASS structurally complete lens package is accepted'

  # The band is a ceiling. The only floor left is a farming story for farmers.
  $band = Get-LensRelevanceBand 'farmers' 'Business' 'Italian firms will modernize agricultural machinery and farming methods.'
  if ($band.Mode -ne 'direct' -or $band.Min -ne 0 -or $band.Max -ne 100) { throw 'farm-related business story should allow the full farmer range with no floor' }
  $band = Get-LensRelevanceBand 'farmers' 'Agriculture' 'The ministry distributed maize seed to 4,000 farmers.'
  if ($band.Mode -ne 'direct' -or $band.Min -ne 61) { throw 'an Agriculture story lost its farmer floor' }
  Write-Host 'PASS farming text opens the farmer range; only Agriculture stories keep a floor'

  $band = Get-LensRelevanceBand 'investors' 'Sport' 'Tournament regulations set the squad size while a player retains market value.'
  if ($band.Mode -ne 'none' -or $band.Max -ne 20) { throw 'sports story escaped the low investor band' }
  Write-Host 'PASS sports story stays in low investor band'

  $band = Get-LensRelevanceBand 'diaspora' 'Sport' 'The national football team begins its tournament on Saturday.'
  if ($band.Mode -ne 'identity' -or $band.Min -ne 21 -or $band.Max -ne 40) { throw 'sports story missed the diaspora reader-interest band (21-40)' }
  Write-Host 'PASS national sports story enters diaspora identity band'

  $band = Get-LensRelevanceBand 'diaspora' 'Business' 'Ferry passengers traveling abroad must report to the port early.'
  if ($band.Mode -ne 'direct' -or $band.Min -ne 0 -or $band.Max -ne 100) { throw 'ferry travel missed direct diaspora band' }
  Write-Host 'PASS ferry travel enters direct diaspora band'

  # Lens scores: the model's score stands; a hedged reason is scored as no direct link.
  $entry = { param($s, $w) [pscustomobject]@{ score = $s; why = $w } }
  $r = Resolve-LensScore 'investors' 'Politics' 'Parliament debated a trade union law on Tuesday.' (& $entry 10 'Parliament debated a law on trade unions with no company or market named.') 15 'fallback why line for this story here'
  if ($r.Score -ne 10) { throw "a trade mention lifted the investor score to $($r.Score) (the old floor was 65)" }
  Write-Host 'PASS a keyword mention no longer lifts the investor score'
  $r = Resolve-LensScore 'investors' 'Politics' 'Police arrested 55 protesters over housing costs and rental reforms backed by property companies.' (& $entry 65 'Investors may be concerned about social unrest and potential government policy changes in housing.') 15 'fallback why line for this story here'
  if ($r.Score -gt 20 -or -not $r.Capped -or $r.Why -ne 'fallback why line for this story here') { throw "speculative investor reason kept score $($r.Score)" }
  Write-Host 'PASS a may/could investor reason is scored as no direct link and shows the story why'
  $r = Resolve-LensScore 'investors' 'Business' 'Standard Chartered Bank confirmed its chief executive after central bank approval.' (& $entry 85 'The bank named a chief executive after central bank approval, setting its leadership for clients and markets.') 55 'fallback why line for this story here'
  if ($r.Score -ne 85 -or $r.Capped) { throw "a direct, unhedged investor reason was changed to $($r.Score)" }
  Write-Host 'PASS a direct investor reason keeps its score'
  $r = Resolve-LensScore 'investors' 'Business' 'The central bank cut its policy rate in May.' (& $entry 70 'The central bank cut its policy rate in May, lowering borrowing costs for firms.') 55 'fallback why line for this story here'
  if ($r.Score -ne 70 -or $r.Capped) { throw 'the month May was read as a hedge' }
  Write-Host 'PASS the month May is not a hedge'
  $r = Resolve-LensScore 'diaspora' 'Politics' 'The president named a new cabinet on Monday.' (& $entry 60 'Diaspora readers could follow the new cabinet, which might change consular policy abroad.') 25 'fallback why line for this story here'
  if ($r.Score -lt 21 -or $r.Score -gt 40 -or $r.Why -notmatch 'may interest diaspora readers') { throw "hedged diaspora politics reason scored $($r.Score)" }
  Write-Host 'PASS hedged diaspora politics falls to reader interest (21-40)'
  $r = Resolve-LensScore 'farmers' 'Agriculture' 'Farmers received maize seed and fertiliser.' (& $entry 80 'Farmers could plant earlier with the seed and fertiliser handed out on Monday.') 70 'fallback why line for this story here'
  if ($r.Score -lt 61 -or $r.Capped) { throw 'an Agriculture story lost its farmer score to a hedge' }
  Write-Host 'PASS a farming story keeps its farmer score'

  # House style.
  $hits = @(Get-StockPhraseHits 'The deal marks a significant step and is crucial for exporters.' 'The ministry signed the deal with exporters on Monday.')
  if ($hits.Count -lt 2) { throw "expected at least two stock phrases, got: $($hits -join ', ')" }
  $hits = @(Get-StockPhraseHits 'Officials called the vote crucial for the budget.' "Les responsables ont jug\u00e9 le vote crucial pour le budget.")
  if ($hits.Count) { throw 'a phrase the source itself used was flagged' }
  $hits = @(Get-StockPhraseHits 'Minister Tavares highlighted the importance of coordination.' 'Tavares spoke on Monday.')
  if ($hits.Count) { throw 'an attributed "highlighted the importance" was flagged' }
  $hits = @(Get-StockPhraseHits 'The visit underscores the growing ties between the two states.' 'The president visited on Monday.')
  if ($hits.Count -ne 1) { throw 'commentary "the visit underscores" was not flagged' }
  Write-Host 'PASS stock phrases are flagged unless the source used them or a person said them'
  $rep = @(Get-RepeatedSentences @('The assembly limited deputies to two oral questions each month to clear a backlog of unanswered questions.', 'The rule aims to clear the backlog of unanswered oral questions, limiting deputies to two questions each month.', 'Written questions remain unlimited.'))
  if ($rep.Count -ne 1) { throw 'a restated fact was not detected' }
  $rep = @(Get-RepeatedSentences @('The ministry opened a freight checkpoint in Kisumu on Tuesday.', 'Inspectors will publish daily queue estimates for drivers.', 'Two trade groups reported shorter waits during the trial.'))
  if ($rep.Count) { throw 'distinct sentences were reported as repeats' }
  Write-Host 'PASS a restated fact is detected and distinct sentences are not'
  $draft = [pscustomobject]@{ item = 0; headline = 'Algeria limits oral questions'; dek = 'Deputies may ask two oral questions a month under the new rule.'; paragraphs = @('The assembly set a limit of two oral questions a month.', 'Written questions remain unlimited, the assembly said.', 'This move underscores a broader strategy for parliamentary oversight.'); why = 'Citizens may see faster government answers on local issues.' }
  $style = Get-DraftStyleIssues $draft 'The assembly limits deputies to two oral questions a month. Written questions remain unlimited.'
  if (-not $style.SpeculativeWhy -or @($style.Phrases).Count -lt 2) { throw "style issues missed: $(@($style.Issues) -join '; ')" }
  $note = Get-StyleRepairNote $style $draft
  if ($note -notmatch 'Previous draft:' -or $note -notmatch 'broader strategy' -or $note -notmatch '"item":0') { throw 'the repair note lacks the phrases or the previous draft' }
  Write-Host 'PASS style issues produce a repair note carrying the phrases and the previous draft'
  # 10 Nov 2026: a why line that has to guess is not shown at all (the site and the static
  # pages both call this). "May" the month is not a guess.
  if (-not (Test-WhyGuesses 'Farmers could pay more for seed next season.')) { throw 'a guessing why line was not caught' }
  if (Test-WhyGuesses 'The new tariff takes effect in May for every household.') { throw 'the month May was read as a guess' }
  if (Test-WhyGuesses 'The ministry says traders will pay 5% less at the border.') { throw 'a stated effect was read as a guess' }
  if (Test-WhyGuesses 'Young traders need a licence and a stall, and one said she could not afford both.') { throw 'what a person could not do was read as a guess' }
  if (-not (Test-WhyGuesses 'Traders could not only lose the season but might close.')) { throw 'a guess beside "could not" was missed' }
  Write-Host 'PASS a why line that guesses is caught, and the month of May is not'
  # 28 Oct 2026: a quarter of the "why" lines said the dek again in other words.
  $echo = [pscustomobject]@{ item = 0; headline = 'Benin launches sixth phase of commune development fund'; dek = 'The FADeC VI program will support investments in all 77 communes, with a resilience component for 27 northern communes.'; paragraphs = @('Benin launched the sixth phase of its commune fund on Monday.', 'All 77 communes will receive investment money.', 'Twenty-seven northern communes get an extra resilience component.'); why = 'Benin''s FADeC VI program will support investments in all 77 communes, with a specific resilience component for 27 northern communes.' }
  $style = Get-DraftStyleIssues $echo 'Benin launched FADeC VI for 77 communes.'
  if (-not $style.RestatedWhy) { throw "a why line that restates the dek was not flagged: $(@($style.Issues) -join '; ')" }
  if ((Get-StyleRepairNote $style $echo) -notmatch 'says the headline, dek or opening paragraph again') { throw 'the repair note does not ask for a new why line' }
  $echo.why = 'Northern communes hit by flooding and attacks get money set aside to rebuild roads and markets.'
  if ((Get-DraftStyleIssues $echo 'Benin launched FADeC VI for 77 communes.').RestatedWhy) { throw 'a why line that adds a consequence was flagged' }
  Write-Host 'PASS a why line that restates the dek is sent back; one that adds a consequence is not'
  # 10 Nov 2026: the opening paragraph counts as already told.
  $crash = [pscustomobject]@{ item = 0; headline = 'Two buses collide, killing six in Burkina Faso'; dek = 'The crash happened on the road to Bobo-Dioulasso.'; paragraphs = @('Six people died and others were injured when two buses collided on the national road.', 'The transport ministry opened an inquiry.'); why = 'Six people died and others were injured in a road accident involving two buses in Burkina Faso.' }
  if (-not (Test-WhyRestatesDek $crash)) { throw 'a why line that repeats the opening paragraph was not caught' }
  $crash.why = 'The national road is the main freight route to Bobo-Dioulasso and stays closed while the inquiry runs.'
  if (Test-WhyRestatesDek $crash) { throw 'a why line with new facts was read as a repeat of the opening paragraph' }
  $half = [pscustomobject]@{ headline = 'Kenya raises school fees'; dek = 'Parents pay more.'; paragraphs = @('Kenya raises school fees in January.', 'Banks lend.'); why = 'Kenya raises fees; banks lend money' }
  if ([Math]::Abs((Get-WhyRepeatShare $half) - 0.5) -gt 0.01) { throw "the share of a why line already told is wrong: $(Get-WhyRepeatShare $half)" }
  Write-Host 'PASS a why line that repeats the opening paragraph is caught; one with new facts is not'

  $times = @(Get-RelativeTimeWords 'The ministry said on Tuesday that talks resume next week. Yesterday the union walked out.')
  if (($times -join '|') -ne 'next week|Yesterday') { throw "relative time words missed: $($times -join '|')" }
  if (@(Get-RelativeTimeWords 'The minister told USA Today that "the vote is today" in Lagos.').Count) { throw 'a name or a quotation was read as relative time' }
  $timed = [pscustomobject]@{ item = 0; headline = 'Ghana opens Tema berth'; dek = 'The port authority opened the berth to container ships.'; paragraphs = @('The Ghana Ports and Harbours Authority opened the berth today.', 'It handles 400 ships a year.', 'Officials will review traffic in March.'); why = 'Importers in Tema get shorter queues for container ships.' }
  $style = Get-DraftStyleIssues $timed 'The authority opened the berth on Tuesday. It handles 400 ships a year.'
  if (@($style.RelativeTime).Count -ne 1 -or (Get-StyleRepairNote $style $timed) -notmatch 'weekday or date the packet itself states') { throw 'a story counting from today was not sent back' }
  Write-Host 'PASS days counted from today are sent back; names and quotations are not'

  $source = 'The Central Bank of Kenya held its benchmark lending rate at 9.5 percent on Tuesday, citing easing inflation and a stable shilling against the dollar.'
  $runs = @(Get-CopiedRuns @('The Central Bank of Kenya held its benchmark lending rate at 9.5 percent on Tuesday, the bank said.') $source)
  if ($runs.Count -ne 1 -or $runs[0] -notmatch '^The Central Bank of Kenya held its benchmark lending rate at 9\.5 percent on Tuesday$') { throw "a copied run was not found whole: $($runs -join ' | ')" }
  if (@(Get-CopiedRuns @('Kenya''s central bank kept its main rate at 9.5 percent on Tuesday as inflation eased.') $source).Count) { throw 'a paraphrase was reported as copied' }
  if (@(Get-CopiedRuns @('The governor said "the Central Bank of Kenya held its benchmark lending rate at 9.5 percent" on Tuesday.') $source).Count) { throw 'a quotation was reported as copied' }
  Write-Host 'PASS a copied run of twelve words is found whole; paraphrase and quotation are not'

  # 11 Nov 2026: a list of border posts the fact check makes the writer keep was sent back
  # as "copying" and no rewrite could pass. Names and lists do not count; copied prose does.
  $posts = 'Officers seized 2.8 tonnes of illegal medicines at Martin''s Drift Border Gate, Palapye, the Mamuno Border Gate, Kasane, Kazungula and Pandamatenga last month, the ministry said.'
  $listStory = @('Botswana seized 2.8 tonnes of unregistered medicine in October.', 'The goods were stopped at Martin''s Drift Border Gate, Palapye, the Mamuno Border Gate, Kasane, Kazungula and Pandamatenga.', 'The ministry said the medicine was worth more than P500,000 and will be destroyed.')
  if (@(Get-CopiedRuns $listStory $posts).Count -lt 1) { throw 'the test list was not even a 12-word match' }
  if (@(Get-SubstantialCopies $listStory $posts).Count) { throw 'a list of names kept exactly was sent back as copying' }
  $prose = 'Farmers in the region have been forced to sell their maize at a loss because traders arrived late and storage facilities remained closed for most of the harvest season, leaving many households without income.'
  $copyStory = @('Kenyan farmers are losing money on this year''s crop.', 'Farmers in the region have been forced to sell their maize at a loss because traders arrived late and storage facilities remained closed for most of the harvest season.', 'The county plans new stores next year.')
  if (@(Get-SubstantialCopies $copyStory $prose).Count -ne 1) { throw 'a long copied passage of ordinary prose was not sent back' }
  $copyStyle = Get-DraftStyleIssues ([pscustomobject]@{ item = 0; headline = 'Kenyan farmers sell maize at a loss'; dek = 'Late traders and closed stores cut prices this harvest.'; paragraphs = $copyStory; why = 'Households that rely on the maize harvest lose their main income for the season.' }) $prose
  if (@($copyStyle.Copied).Count -ne 1 -or (Get-StyleRepairNote $copyStyle ([pscustomobject]@{ item = 0 })) -notmatch 'Rebuild those sentences, do not swap words') { throw 'copied prose did not get the restructure note' }
  Write-Host 'PASS names and lists kept exactly are not copying; a long copied passage is sent back to be rebuilt'


  $longDek = ('The transport authority changed the passenger reporting window after publishing a detailed operational notice for every ticket holder. ' * 2).Trim()
  $limitedDek = Limit-DeskSentence $longDek 180
  if ($limitedDek.Length -gt 180 -or -not $limitedDek.EndsWith('.') -or $limitedDek -match ' tick\.$') {
    throw 'long dek was not trimmed cleanly at a word boundary'
  }
  # The old assertion only checked length and a trailing full stop, so it passed while
  # the desk shipped "...to the Independent Electoral and Boundaries Commission for." -
  # correctly punctuated and still a broken sentence. A dek must not end on a word a
  # sentence cannot end on.
  $danglingDek = 'The National Police Service will submit names of individuals with a history of promoting political violence to the Independent Electoral and Boundaries Commission for action ahead of 2027.'
  $trimmedDangling = Limit-DeskSentence $danglingDek 180
  $lastWord = ($trimmedDangling.TrimEnd([char[]]' .').Split(' ')[-1]).ToLowerInvariant()
  $dangleCheck = @('for','to','of','in','on','at','by','with','from','and','or','the','a','an','that','as','into','over','under','after','before','during','which','while','when','who','but','if','than','then','about','against','between','through')
  if ($dangleCheck -contains $lastWord) {
    throw "dek ends on a dangling word: '$lastWord' in '$trimmedDangling'"
  }
  # A dek that already contains a sentence end inside the budget should stop there
  # rather than being cut mid-clause further along.
  $twoSentence = 'Kenya holds its base rate at 12.5 percent. The shilling steadied against the dollar after three weeks of decline and traders now expect a calm quarter ahead of the vote.'
  $trimmedTwo = Limit-DeskSentence $twoSentence 120
  $twoLast = ($trimmedTwo.TrimEnd([char[]]' .').Split(' ')[-1]).ToLowerInvariant()
  if ($dangleCheck -contains $twoLast) {
    throw "multi-sentence dek ended on a dangling word: '$trimmedTwo'"
  }
  # With no sentence end inside the budget, the end of a clause: these ran in December 2026 as
  # "..., while the regulator."
  $clauseDek = 'The Cocoa Board says it keeps decision-making responsibility for government-assigned stocks held at the ports of Abidjan and San Pedro, while the regulator says it has no say in how they are sold.'
  if ((Limit-DeskSentence $clauseDek 180) -notmatch 'Abidjan and San Pedro\.$') { throw "dek not cut at its clause: '$(Limit-DeskSentence $clauseDek 180)'" }
  Write-Host 'PASS long dek is trimmed at a sentence boundary'
  Write-Host 'PASS dek never ends on a dangling word'

  $thinFeed = [ordered]@{
    fetched = '2026-08-20T09:00:00Z'
    byCountry = @{ xx = @{ country = 'Fixtureland'; items = @(1..5 | ForEach-Object { @{ title = "Candidate $_"; summary = 'Too thin.'; url = "https://example.com/$_" } }) } }
  }
  [IO.File]::WriteAllText($feedFixture, ($thinFeed | ConvertTo-Json -Depth 8), $utf8)
  & powershell -NoProfile -ExecutionPolicy Bypass -File $writer -Only xx -InFile $feedFixture `
    -OutFile $outFixture -MetricsFile $metricsFixture -NoCache *> $null
  $thinExit = $LASTEXITCODE
  $thinMetrics = [IO.File]::ReadAllText($metricsFixture, [Text.Encoding]::UTF8) | ConvertFrom-Json
  if ($thinExit -ne 1 -or $thinMetrics.apiCalls -ne 0 -or $thinMetrics.countriesSkippedBeforeModel -ne 1) {
    throw 'thin candidate desk was not skipped before the model call'
  }
  Write-Host 'PASS five thin-evidence candidates spend zero model calls'
} finally {
  foreach ($path in @($fixture, $feedFixture, $metricsFixture, $outFixture)) {
    if (Test-Path $path) { Remove-Item -LiteralPath $path -Force }
  }
}


# The dek trimmer and the draft contract each carry their own copy of the dangling-word
# list, because a script-scope variable disappears when either function is imported on
# its own and the walk-back then no-ops while printing PASS. Duplication is the right
# call there; drifting duplication is not, so assert they still agree.
$writerText = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'write-briefs.ps1'), [Text.Encoding]::UTF8)
$lists = [regex]::Matches($writerText, "(?s)\`$dangling = @\((.*?)\)\r?\n")
if ($lists.Count -ne 2) { throw "expected two dangling-word lists in the writer, found $($lists.Count)" }
$normalise = { param($s) ($s -replace '\s+', '') }
if ((& $normalise $lists[0].Groups[1].Value) -ne (& $normalise $lists[1].Groups[1].Value)) {
  throw 'the two dangling-word lists have drifted apart'
}
Write-Host 'PASS both dangling-word lists still agree'

# A fragment ending on a function word must be caught by the contract, not punctuated
# and published. This check knows prepositions, articles and conjunctions - it cannot
# tell that "...six historic Comorian." is also a fragment, because that needs to know
# "Comorian" is an adjective here. The prompt target and the 170-character schema cap
# are what keep the writer from composing into that shape in the first place.
foreach ($bad in @(
  'Police arrested four suspects in a raid on a warehouse owned by',
  'The bank raised its policy rate, citing inflation and',
  'The ministry issued the inscription certificate for')) {
  if (-not (Test-DeskSentenceEndsBadly $bad)) { throw "fragment not detected: '$bad'" }
}
foreach ($good in @(
  'The central bank raised its policy rate to 8.75 percent as inflation reached 14.5 percent.',
  'Nchimbi resigned as vice president and was expelled from the ruling party.',
  'Eight civilians were killed in a drone strike in North Kordofan')) {
  if (Test-DeskSentenceEndsBadly $good) { throw "complete sentence wrongly flagged: '$good'" }
}
Write-Host 'PASS dek fragments are detected and complete sentences are not'

# A figure translated correctly from Portuguese, Spanish or the Maghreb's short forms is
# grounded, and the same digits with the wrong size are still refused. The first two cost
# Angola and Morocco a story on 26 Dec 2026.
$oT = [string][char]0x00F5; $aT = [string][char]0x00E3
foreach ($case in @(
  @('worth 69.1 million dollars', "aproximadamente 69,1 milh${oT}es de d$([char]0x00F3)lares"),
  @('worth 69,1 million dollars', "aproximadamente 69,1 milh${oT}es de d$([char]0x00F3)lares"),
  @('cost 7.33 billion dirhams a year', 'un cout annuel de 7,33 MMDH, cette mesure'),
  @('cost 450 million dirhams', 'un budget de 450 MDH pour la region'),
  @('about 1.5 billion kwanzas', "cerca de 1,5 mil milh${oT}es de kwanzas"),
  @('a loan of 1 million euros', "um empr$([char]0x00E9)stimo de 1 milh${aT}o de euros"),
  @('raised 20 million CFA francs', 'recaudaron 20 millones de francos CFA'),
  @('about 75 thousand people', 'cerca de 75 mil pessoas'),
  @('about 75,000 people', 'cerca de 75 mil pessoas'))) {
  $got = @(Get-UngroundedNumbers $case[0] $case[1])
  if ($got.Count) { throw "a correct figure was refused: '$($case[0])' from '$($case[1])': $($got -join ', ')" }
}
foreach ($case in @(
  @('worth 69.1 billion dollars', "aproximadamente 69,1 milh${oT}es de d$([char]0x00F3)lares"),
  @('worth 6.91 million dollars', "aproximadamente 69,1 milh${oT}es de d$([char]0x00F3)lares"),
  @('about 1.5 million kwanzas', "cerca de 1,5 mil milh${oT}es de kwanzas"),
  @('cost 7.33 million dirhams', 'un cout annuel de 7,33 MMDH, cette mesure'),
  @('a road of 10 million', 'uma estrada de 10 milhas'),
  @('about 10 million', 'cerca de 10 milho'))) {
  if (-not @(Get-UngroundedNumbers $case[0] $case[1]).Count) { throw "a wrong size passed: '$($case[0])' from '$($case[1])'" }
}
Write-Host 'PASS millions and billions are read in Portuguese, Spanish and dirham short forms, and a wrong size is refused'

# The figures a sound draft was refused for on 27 Dec 2026, when 38 were lost: thousands
# written with a space, a range with one magnitude, Arabic magnitudes, a race time, a number
# spelled out. Each with near misses that must still be refused.
foreach ($case in @(
  @('The festival expects 250,000 visitors in 13 days', 'Le 12e festival vise 250 000 festivaliers en treize jours'),
  @('At least 1,167 people were killed', 'au moins 1 167 morts et 459 bless\u00E9s'),
  @('It bought 100,000 metric tons, 35,000 of them itself', 'racheter 100 000 tonnes, dont 35 000 tonnes par le conseil'),
  @('It bought 100 000 metric tons', 'racheter 100 000 tonnes'),
  @('Transfers rise from 70 billion to 140 billion CFA francs', 'le doublement des transferts, de 70 \u00E0 140 milliards de FCFA'),
  @('between 2 million and 3 million people', 'between 2 and 3 million people'),
  @('Power was cut to more than 240,000 homes', '\u0627\u0646\u0642\u0637\u0639\u062A \u0627\u0644\u0643\u0647\u0631\u0628\u0627\u0621 \u0639\u0646 \u0623\u0643\u062B\u0631 \u0645\u0646 240 \u0623\u0644\u0641 \u0645\u0646\u0632\u0644'),
  @('The loan is worth 3 million dollars, up 25%', '\u0642\u0631\u0636 \u0628\u0642\u064A\u0645\u0629 3 \u0645\u0644\u0627\u064A\u064A\u0646 \u062F\u0648\u0644\u0627\u0631 \u0628\u0632\u064A\u0627\u062F\u0629 25 \u0641\u064A \u0627\u0644\u0645\u0626\u0629'),
  @('The bank lent 5 billion pounds', '\u0623\u0642\u0631\u0636 \u0627\u0644\u0628\u0646\u0643 5 \u0645\u0644\u064A\u0627\u0631\u0627\u062A \u062C\u0646\u064A\u0647'),
  @('She set a school record of 10:58.39.', 'setting a school record of 10:58.39. Related News'),
  @('The winner finished in 59:39', 'won the race in 59:39 on Saturday'),
  @('Prices rose 12%', 'prices rose by 12 per cent'),
  @('Exports fell 4.5 percent', 'as exporta\u00E7\u00F5es ca\u00EDram 4,5 por cento'),
  @('The line is 35 kilometres long and carries 300 megawatts', 'une ligne de 35 km pour 300 MW'),
  @('The road runs 120 km', 'the road runs 120 kilometres'),
  @('Farmers got 40,000 bags', 'wakulima walipata 40 elfu'))) {
  $got = @(Get-UngroundedNumbers $case[0] ([regex]::Unescape($case[1])))
  if ($got.Count) { throw "a correct figure was refused: '$($case[0])' from '$($case[1])': $($got -join ', ')" }
}
foreach ($case in @(
  @('The festival expects 25,000 visitors', 'Le 12e festival vise 250 000 festivaliers'),
  @('At least 167 people were killed', 'au moins 1 167 morts et 459 bless\u00E9s'),
  @('Power was cut to 240 million homes', '\u0627\u0646\u0642\u0637\u0639\u062A \u0627\u0644\u0643\u0647\u0631\u0628\u0627\u0621 \u0639\u0646 \u0623\u0643\u062B\u0631 \u0645\u0646 240 \u0623\u0644\u0641 \u0645\u0646\u0632\u0644'),
  @('It has 5 million staff', 'the ministry has 5 offices and 3 million users'),
  @('It has 5 million staff', 'it hired 5 and paid 3 million'),
  @('She ran 10:58.93', 'setting a school record of 10:58.39'),
  @('The festival lasts 20 days', 'le festival dure vingt-cinq jours'),
  @('It opened 9 branches', 'ouvre de neuf points de vente'),
  @('The plant makes 300 GW', 'une centrale de 300 MW'),
  @('It opened 11 branches', 'the bank once opened branches'),
  @('In 2026 the group paid 26,300 people', 'en 2026 300 personnes'))) {
  if (-not @(Get-UngroundedNumbers $case[0] ([regex]::Unescape($case[1]))).Count) { throw "a wrong figure passed: '$($case[0])' from '$($case[1])'" }
}
Write-Host 'PASS spaced thousands, ranges, Arabic sizes, race times and spelled-out numbers are read, and near misses are refused'
foreach ($case in @(
  @('She was killed on 17 November 2021 and honoured in October 2022', '\u0627\u0631\u062A\u0642\u062A \u0641\u064A 17 \u0646\u0648\u0641\u0645\u0628\u0631 2021 \u0648\u0645\u064F\u0646\u062D\u062A \u0627\u0644\u062C\u0627\u0626\u0632\u0629 \u0641\u064A \u0623\u0643\u062A\u0648\u0628\u0631 2022'),
  @('The dam opens in January', '\u064A\u0641\u062A\u062D \u0627\u0644\u0633\u062F \u0641\u064A \u064A\u0646\u0627\u064A\u0631 \u0627\u0644\u0645\u0642\u0628\u0644'),
  @('The vote is in December', 'uchaguzi utafanyika Desemba'),
  @('It ran from May to November', '\u0645\u0646 \u0645\u0627\u064A\u0648 \u0648\u0646\u0648\u0641\u0645\u0628\u0631'))) {
  $got = @(Get-UngroundedMonths $case[0] ([regex]::Unescape($case[1])) $null)
  if ($got.Count) { throw "a correct month was refused: '$($case[0])' from '$($case[1])': $($got -join ', ')" }
}
foreach ($case in @(
  @('She was killed in March 2021', '\u0627\u0631\u062A\u0642\u062A \u0641\u064A 17 \u0646\u0648\u0641\u0645\u0628\u0631 2021'),
  @('The vote is in June', 'uchaguzi utafanyika Desemba'))) {
  if (-not @(Get-UngroundedMonths $case[0] ([regex]::Unescape($case[1])) $null).Count) { throw "a wrong month passed: '$($case[0])' from '$($case[1])'" }
}
Write-Host 'PASS months are read in Arabic and Swahili, and a month the source does not give is refused'

# House style: numerals from 10 up, set only after grounding has passed. Each case is
# one the desk actually wrote, or one a careless converter would get wrong.
foreach ($case in @(
  @('The province accounts for two thousand four hundred seventy-two suspected cases.', 'The province accounts for 2,472 suspected cases.'),
  @('A court convicted him of one hundred ninety-one murders', 'A court convicted him of 191 murders'),
  @('adopted unanimously by the seventy-one members', 'adopted unanimously by the 71 members'),
  @('Twenty-eight high-risk counties received supplies.', '28 high-risk counties received supplies.'),
  @('one hundred and twenty days', '120 days'),
  @('a ten-year plan worth twenty million dollars', 'a 10-year plan worth 20 million dollars'),
  @('teams ranked ninth through twenty-fourth', 'teams ranked ninth through twenty-fourth'),
  @('seven ministers and one deputy', 'seven ministers and one deputy'),
  @('hundreds of people and a hundred cars', 'hundreds of people and a hundred cars'),
  @('in nineteen ninety-four', 'in nineteen ninety-four'),
  @('someone often went to the tent', 'someone often went to the tent'),
  @('The figure rose to 2,472 from 1,900.', 'The figure rose to 2,472 from 1,900.'),
  # A million said in two parts, as printed in December 2026; the last three are lists or spans.
  @('can cost up to one million 400,000 old ouguiyas for fuel', 'can cost up to 1.4 million old ouguiyas for fuel'),
  @('(five million, 590,000 new leones).', '(5.59 million new leones).'),
  @('more than 12 billion 400 million Guinean francs', 'more than 12.4 billion Guinean francs'),
  @('three million 50,000 seedlings', '3.05 million seedlings'),
  @('CFA prizes of one million, 700,000 and 300,000 respectively', 'CFA prizes of one million, 700,000 and 300,000 respectively'),
  @('between 15 million and 60 million francs', 'between 15 million and 60 million francs'),
  @('spent 2 million, 400 people said', 'spent 2 million, 400 people said'))) {
  $got = ConvertTo-NumeralStyle $case[0]
  if ($got -ne $case[1]) { throw "numeral style: '$($case[0])' became '$got', expected '$($case[1])'" }
}
Write-Host 'PASS numbers from ten up are set as numerals; ordinals, years and small numbers are not'

# French and Portuguese figures become English ones, with the value unchanged. The first
# nine were published in the week to 26 Dec 2026.
$oTilde = [string][char]0x00F5
foreach ($case in @(
  @('The yearbook puts the birth rate at 37,6 per thousand.', 'The yearbook puts the birth rate at 37.6 per thousand.'),
  @("Trading totalled cerca de 148,4 milh${oTilde}es de kwanza.", 'Trading totalled about 148.4 million kwanza.'),
  @('BODIVA records cerca de 9.2 billion kwanzas', 'BODIVA records about 9.2 billion kwanzas'),
  @("more than 1,5 milh${oTilde}es of people", 'more than 1.5 million people'),
  @("a budget totalling 37,3 bili${oTilde}es.", 'a budget totalling 37.3 trillion.'),
  @("about three mil milh${oTilde}es de kwanzas in", 'about three billion kwanzas in'),
  @('won damages of 1,5 to 10 million', 'won damages of 1.5 to 10 million'),
  @('at an average 40.4%, or 37,29 of their 92,2 total', 'at an average 40.4%, or 37.29 of their 92.2 total'),
  @('averaged 76,89 dollars per carat', 'averaged 76.89 dollars per carat'),
  @('a loan of 1.234,5 francs', 'a loan of 1,234.5 francs'),
  @('worth 100 milliards of the budget', 'worth 100 billion of the budget'),
  @('Benin recorded 497,299 births and 13,224,860 people', 'Benin recorded 497,299 births and 13,224,860 people'),
  @('on 12,13 and 14 December', 'on 12,13 and 14 December'),
  @('It paid $1,250.50 in 2025, 26 of them late', 'It paid $1,250.50 in 2025, 26 of them late'),
  @('Banco Millennium paid Cerca de Lisboa', 'Banco Millennium paid Cerca de Lisboa'))) {
  $got = ConvertTo-NumeralStyle $case[0]
  if ($got -cne $case[1]) { throw "English figures: '$($case[0])' became '$got', expected '$($case[1])'" }
}
Write-Host 'PASS French and Portuguese figures are set the English way, and English ones are left alone'

# The desk's working words never reach the reader. Each case ran on 12 Nov 2026.
$noEvidence = 'Dealers in Lagos quoted the dollar at higher rates on Thursday.'
if (-not @(Get-DeskLanguageHits 'Importers face a widening gap, as the packet reports.' $noEvidence).Count) { throw 'the packet was not flagged' }
if (@(Get-DeskLanguageHits 'Repairs could take a small packet of months.' $noEvidence).Count) { throw 'an ordinary packet was flagged' }
if (@(Get-DeskLanguageHits 'The packet of measures takes effect in March.' 'The government adopted a packet of measures.').Count) { throw 'a packet the source itself reports was flagged' }
foreach ($case in @(
  @('Importers and businesses paying in dollars face a widening gap between official and street rates, as the packet reports.', 'Importers and businesses paying in dollars face a widening gap between official and street rates.'),
  @('Ginning starts after the first step. The packet does not give a start date. Farmers were told to wait.', 'Ginning starts after the first step. Farmers were told to wait.'),
  @('Yields fell after irregular rainfall damage, which the packet links to government delays.', 'Yields fell after irregular rainfall damage, which the report links to government delays.'),
  @('The packet says success will depend on funding.', 'The report says success will depend on funding.'),
  @('Repairs could take a small packet of months.', 'Repairs could take a small packet of months.'))) {
  $got = Remove-DeskLanguage $case[0] $noEvidence
  if ($got -cne $case[1]) { throw "desk language: '$($case[0])' became '$got'" }
}
if ((Remove-DeskLanguage 'The packet does not say which projects are funded.' $noEvidence -ReplaceOnly) -cne 'The report does not say which projects are funded.') { throw 'ReplaceOnly dropped a sentence' }
if ((Remove-DeskLanguage 'The packet of measures takes effect in March.' 'The government adopted a packet of measures.') -cne 'The packet of measures takes effect in March.') { throw 'a packet the source reports was rewritten' }
$leak = [pscustomobject]@{ headline = 'Naira slides against dollar as Thursday trading opens'; dek = 'Official and street rates diverge as importers buy dollars.'; why = 'Importers paying in dollars face a wider gap of 68 naira, as the packet reports.'; paragraphs = @('The naira opened lower in Lagos on Thursday.', 'Dealers quoted higher rates.', 'Analysts cited importer demand.') }
if (-not @((Get-DraftStyleIssues $leak $noEvidence).Issues -match 'desk language').Count) { throw 'a draft that says "the packet" passed the style check' }
Write-Host 'PASS the desk''s working words are flagged in a draft and taken out of finished copy'

# A line that says only what the report left out is taken off. The lines are from 26 Dec 2026.
$body = @('The port of Maputo cut its working hours on Friday because of the holiday.', 'Trucks carrying food go first, the port company said.', 'Normal hours return on Monday.')
foreach ($gone in @('The report gave no further event date or next step.', 'The reports gave no details on routes or service schedules for the new aircraft.', 'The report did not give a date for the departure or name a replacement.')) {
  $got = @(Remove-SilenceLines @($body[0], $body[1], ($body[2] + ' ' + $gone)) 'Port of Maputo cuts hours' 10)
  if (($got -join '|') -cne ($body -join '|')) { throw "kept a line about what the report left out: $gone" }
  $got = @(Remove-SilenceLines ($body + @($gone)) 'Port of Maputo cuts hours' 10)
  if (($got -join '|') -cne ($body -join '|')) { throw "kept a paragraph about what the report left out: $gone" }
}
foreach ($stay in @('The report does not say whether the government has responded to the appeal.', 'The statement did not announce an agreement or a return.', 'The ministry did not say when hiring starts.')) {
  if (@(Remove-SilenceLines ($body + @($stay)) 'Port of Maputo cuts hours' 10).Count -ne 4) { throw "took off a line the reader needs: $stay" }
}
$last = 'The report did not give a figure for the losses.'
if (@(Remove-SilenceLines ($body + @($last)) 'Audit report finds losses at the port' 10).Count -ne 4) { throw 'a story about a report lost its finding' }
if (@(Remove-SilenceLines ($body + @($last)) 'Port of Maputo cuts hours' 40).Count -ne 4) { throw 'a story was cut under its fewest words' }
if (@(Remove-SilenceLines @($body[0], $body[1], $last) 'Port of Maputo cuts hours' 10)[2] -cne $last) { throw 'a story was cut under three paragraphs' }
$got = @(Remove-SilenceLines @(($body[0] + ' Traffic at the gate fell 6.5 percent, Gen. Paulo Sitoe said.'), $body[1], $last) 'Port of Maputo cuts hours' 10)
if (($got -join '|') -cne ($body[0] + '|Traffic at the gate fell 6.5 percent, Gen. Paulo Sitoe said.|' + $body[1])) { throw "the longest paragraph was parted in the wrong place: $($got -join '|')" }
Write-Host 'PASS a line that says only what the report left out is taken off, and the ones a reader needs stay'

# A date the story says something will happen on, already past on the edition day.
$edition = New-Object datetime(2026, 11, 12)
$late = @(Get-OverdueFutureDates 'Egyptian lawmakers will summon Transport Minister Kamel El-Wazir for an emergency session on Tuesday, November 11, following a deadly train collision on Sunday, November 8.' $edition)
if ($late.Count -ne 1 -or $late[0] -notmatch 'November 11') { throw "overdue date not found: $($late -join '; ')" }
foreach ($fine in @("S$([char]0xC3)O PAULO and Irm$([char]0xE3)$([char]0x201D) said", "Banco Amanh$([char]0xE3)$([char]0x2019)s", 
  'Parliament will vote on the budget on 14 November.',
  'The crash on November 8 killed seven people, and the minister was summoned.',
  'The minister said "we will meet on November 10" before the talks collapsed.',
  'Voters will choose a president on 3 January 2027.',
  'The court is due to rule on November 12.',
  'The plan may cost more, officials said on November 9.')) {
  if (@(Get-OverdueFutureDates $fine $edition).Count) { throw "date wrongly read as overdue: '$fine'" }
}
if (@(Get-OverdueFutureDates 'The team is set to play on 28 December.' (New-Object datetime(2027, 1, 2))).Count -ne 1) { throw 'a date in the year just ended was not read as past' }
Write-Host 'PASS a future tense on a date that has passed is caught; coming dates, past tenses and quotations are not'

# An old event told as news. The first five are openings the paper printed in December 2026.
$edition = New-Object datetime(2026, 12, 29)
function New-DatedStory([string]$First, [string]$Second = 'The ministry gave no further figures.') {
  return [pscustomobject]@{ headline = 'A headline'; dek = 'A dek about the event.'; why = 'Shoppers pay more.'; paragraphs = @($First, $Second) }
}
foreach ($case in @(
  @{ d = 'Aug. 14, 2026'; t = 'Chadian President Mahamat Deby pardoned nine political figures on Aug. 14, 2026, freeing former prime minister Succes Masra after 455 days in detention.' },
  @{ d = '11 November'; t = 'An Italian court ruled in favour of Libya on 11 November, suspending proceedings to seize its accounts in Rome.' },
  @{ d = '1 September 2026'; t = 'The Peace and Security Council adopted a statement on 1 September 2026 congratulating the government.' },
  @{ d = 'May 5'; t = 'Sierra Leone presented its open contracting framework at a conference in Rabat, held from May 5 to 7.' },
  @{ d = '30 October 2025'; t = 'President Julius Maada Bio urged people selling drugs to stop during a visit to Hastings on 30 October 2025.' })) {
  $got = Get-OldNewsDate (New-DatedStory $case.t) $edition
  if ($got -ne $case.d) { throw "old event not found ('$got', wanted '$($case.d)'): $($case.t)" }
}
foreach ($fine in @(
  @('Lawmakers adopted the budget on 22 December.', 'It replaces the plan of 3 March 2026.'),
  @('A court ruled for Libya on 11 November.', 'The litigation department published the ruling on Monday.'),
  @('Nearly 2,000 people displaced by attacks on 30 June are still living at a camp in Birao.', 'Aid has not come.'),
  @('The regulator, created on 23 August, is responsible for 62 entities.', 'It has no accounts for most of them.'),
  @('Guarantees rose to CFA58.37 billion on November 30, according to the bank''s monthly statement.', 'They stood at CFA29.79 billion in January.'),
  @('Tour guides will need a permit from 15 January 2027, under a decree dated 29 October 2025.', 'The fee is not set.'),
  @('The minister, who was dismissed on 4 May 2026, has asked the court to reinstate her.', 'The case has no date.'),
  @('The festival opens on 5 May in Dakar.', 'Tickets go on sale first in Thies.'),
  @('Cape Verde gave Brava the Super Cup final on 16 January.', 'The island has not hosted it before.'),
  @('The company has hired 300 people since it opened on 4 June 2026.', 'It plans a second plant.'))) {
  $got = Get-OldNewsDate (New-DatedStory $fine[0] $fine[1]) $edition
  if ($got) { throw "read as an old event ($got): '$($fine[0])'" }
}
# The date may stand second, and history may carry no day at all: two drafts of the same day.
$second = New-DatedStory 'Guinean forces detained 16 Sierra Leonean soldiers near Kalieyereh during a dispute over the border. The personnel were released on 27 February.'
$second.headline = 'Sierra Leone secures release of 16 personnel held near Guinea border'
if ((Get-OldNewsDate $second $edition) -ne '27 February') { throw 'the headline''s own event, dated in the second sentence, was not found' }
$second.dek = 'Guinean forces detained them near Kalieyereh, before their release on 27 February.'
if ((Get-OldNewsDate $second $edition) -ne '27 February') { throw 'the same date in the dek, after "before", was read as a coming one' }
$second.headline = 'Sierra Leone reopens a border post near Kalieyereh'
if (Get-OldNewsDate $second $edition) { throw 'a background date in the second sentence was read as the news' }
$decade = New-DatedStory 'President Siaka Stevens responded with a joke after Samuel Doe closed the border during a dispute in the mid-1980s.' 'The closure stopped goods, and the border reopened after a few days.'
if ((Get-OldNewsDate $decade $edition) -ne 'in the mid-1980s') { throw 'a story of the 1980s was not read as old' }
$decade.paragraphs = @($decade.paragraphs[0], 'A museum in Freetown opened a show about it in 2026.')
if (Get-OldNewsDate $decade $edition) { throw 'a story of today that recalls the 1980s was read as old' }
$oldDraft = New-DatedStory 'A court ruled for Libya on 11 November 2026, suspending proceedings to seize its accounts in Rome.'
$script:editionDay = $edition
$oldStyle = Get-DraftStyleIssues $oldDraft 'A court ruled for Libya.'
$script:editionDay = $null
if (-not $oldStyle.OldNews -or @($oldStyle.Issues | Where-Object { $_ -like 'old event told as news*' }).Count -ne 1) { throw 'an old event is not a style problem' }
if ((Get-StyleRepairNote $oldStyle $oldDraft) -notmatch '11 November 2026 as if it had just happened') { throw 'the rewrite is not told about the old event' }
Write-Host 'PASS an old event told as news is found by its own opening; background dates, permits and standing problems are not'

# A why line a reader cannot check. The first three were published on 12 Nov 2026.
foreach ($generic in @(
  'The skills revolution aims to equip young South Africans with the capabilities needed for existing and emerging economic opportunities.',
  'Residents facing the shifting quarantine stance are left with unresolved questions about police accountability.',
  'The ruling highlights the role of the courts in holding officials to account.')) {
  if (-not (Test-WhyGeneric $generic)) { throw "generic why line passed: '$generic'" }
}
foreach ($solid in @(
  'About 5 million people aged 15 to 34 are out of work, and the official rate rose in the same quarter.',
  'Traders crossing at the border post now pay the levy in cash before their trucks are cleared, starting on Monday.',
  'Importers and businesses paying in dollars face a widening gap between official and street rates.')) {
  if (Test-WhyGeneric $solid) { throw "a why line that carries the stake was called generic: '$solid'" }
}
Write-Host 'PASS a generic why line is sent back; one with a figure, a day or a plain effect is not'

# A why line that only says what the report leaves out. The first was shown under "Why it
# matters for investors" on 13 Nov 2026; the second was the desk's own stock line.
foreach ($empty in @(
  'The packet names no company, market, regulator or contract affected by the quarantine dispute.',
  'This report establishes no direct effect on firms, markets, regulation, infrastructure or capital.',
  'The report does not say how farmers in the region are affected by the 12 percent rise.',
  'No company, market or regulator is named in the report.',
  'Eritreans concerned about a vacuum in the state have no succession or continuity measure identified in the account.',
  'It is unclear when the 3 new berths will open to shipping lines.')) {
  if (-not (Test-WhyNonAnswer $empty)) { throw "a non-answer why line passed: '$empty'" }
  if (-not (Test-WhyGeneric $empty)) { throw "a non-answer why line was not sent back: '$empty'" }
}
foreach ($solid in @(
  'Importers will pay 12 percent more for fuel from Monday, which feeds into transport costs.',
  'Families sending money home lose about 4 percent of each transfer to the new levy.',
  'No new licences will be issued until March, so mining firms must wait to expand.')) {
  if (Test-WhyNonAnswer $solid) { throw "a why line with a stake was called a non-answer: '$solid'" }
}
$lensEmpty = Resolve-LensScore 'investors' 'Health' 'Officials changed the quarantine rules twice this week.' ([pscustomobject]@{ why = 'The packet names no company, market, regulator or contract affected by the quarantine dispute.'; score = 10 }) 10 'Travellers arriving from Uganda must now isolate for 21 days, up from 14.'
if ($lensEmpty.Why -ne 'Travellers arriving from Uganda must now isolate for 21 days, up from 14.') { throw "a non-answer lens why was kept: '$($lensEmpty.Why)'" }
Write-Host 'PASS a why line that only says what the report leaves out is never shown; a lens falls back to the story why'

# Initials a reader elsewhere cannot place (story-shape.ps1 Get-UnexplainedInitials).
function New-InitialsStory([string]$Body) { return [pscustomobject]@{ headline = 'Ghana wins two seats'; dek = 'The vote was held in Geneva.'; paragraphs = @($Body, 'p2 text here.', 'p3 text here.'); why = 'Officials now sit on the board.' } }
$bareInit = @(Get-UnexplainedInitials (New-InitialsStory 'GIZ will fund the scheme with COP31 delegates watching.'))
if (($bareInit -join ',') -ne 'GIZ,COP31') { throw "bare initials not found: '$($bareInit -join ',')'" }
foreach ($ok in @(
  'The Economic Community of West African States (ECOWAS) met.',
  'GIZ, the German development agency, will fund the scheme.',
  'GIZ (Germany''s development agency) will fund the scheme.',
  'The IMF and the AU met MPs in Accra over a USD 300 loan.',
  'Benin''s Institute of Artisans of Justice and Peace (IAJP/CO) met.',
  'TOL Gases shares rose, Politico SL reported.',
  'Prices in FY2027 rose to CFA1,000 in the second part of the baccalaureate (BAC II).'
)) {
  $got = @(Get-UnexplainedInitials (New-InitialsStory $ok))
  if ($got.Count) { throw "explained or well-known initials were flagged ($($got -join ',')): '$ok'" }
}
Write-Host 'PASS initials a reader cannot place are found; spelled-out, glossed, well-known and named ones are not'

# Initials in a headline count even when the story spells them out (Get-HeadlineInitials).
$headInit = @(Get-HeadlineInitials ([pscustomobject]@{ headline = 'BIDPA says Botswana budget misses ECOWAS goals at CBK meeting, TOL Gases says' }))
if (($headInit -join ',') -ne 'BIDPA,CBK') { throw "headline initials: '$($headInit -join ',')'" }
$styleHead = Get-DraftStyleIssues ([pscustomobject]@{ headline = 'BIDPA says Botswana budget is weak'; dek = 'The Botswana Institute for Development Policy Analysis (BIDPA) said so on Monday.'; paragraphs = @('The Botswana Institute for Development Policy Analysis (BIDPA) said so.', 'It cited 27.6 per cent unemployment.', 'The budget is due in February.'); why = 'Job seekers wait longer for private hiring, the institute said.' }) 'BIDPA said 27.6 per cent unemployment.'
if ((@($styleHead.HeadlineInitials) -join ',') -ne 'BIDPA') { throw 'explained headline initials were not kept for the repair note' }
if (@($styleHead.Issues | Where-Object { $_ -like 'unexplained initials*' }).Count) { throw 'explained initials became an issue on their own' }
if ((Get-StyleRepairNote $styleHead ([pscustomobject]@{})) -notmatch 'headline leans on initials') { throw 'the repair note does not ask for the headline initials' }
Write-Host 'PASS headline initials are found even when spelled out below, and only ride along on a repair'

# People who only look on are not the people an event lands on (Test-WhyBystander). The first
# five lines are from the 29 Dec 2026 trial, where each scored 1 or 2 of 5.
foreach ($line in @(
    'Cricket fans in South Africa and England watch a match where the Proteas now hold a 385-run lead, with England needing a large fourth-innings total to win.',
    'South Africans and Cubans watch whether Pretoria wins a Security Council session over the Havana strike.',
    'Gabonese voters and opposition figures watch former Bongo-era officials return to posts.',
    'The 11 people in pretrial detention, including six foreign nationals, await the continuing investigation into alleged network links.',
    'Residents of Sava and Sofia, where eight suspected cases were notified, are the people living with an outbreak that has now killed 25 nationally.')) {
  if (-not (Test-WhyBystander $line)) { throw "a why line about onlookers was not caught: $line" }
}
foreach ($line in @(
    'Passport applicants in Malawi wait until December 2027 for documents, after booklet shortages stalled processing nationwide.',
    'Women and children in cases with forensic results outstanding are waiting for those steps to advance.',
    'Night watchmen lose their allowance from January.',
    'Farmers get 50 kg of seed each, and an election watchdog checks the lists.',
    'Taxpayers who file by 31 December get three months of paused proceedings; the court''s ruling, which exporters await, comes later.')) {
  if (Test-WhyBystander $line) { throw "a why line about people affected was read as onlookers: $line" }
}
Write-Host '  PASS a why line is not about people who only look on'

# The end of a why line that says what the report leaves out (Remove-WhyAbsence, 29 Dec 2026).
foreach ($case in @(
    @('Traders face new work on market access to lower meat prices across Mali, with no deadline or cost reported.', 'Traders face new work on market access to lower meat prices across Mali.'),
    @('The framework agreement covers several sectors, and parliament is ready to keep contact with the embassy, but the report sets no deadline or measurable outcome.', 'The framework agreement covers several sectors, and parliament is ready to keep contact with the embassy.'),
    @('The ministry is working with universities on a recycling facility along the coastline, with no date or cost given.', 'The ministry is working with universities on a recycling facility along the coastline.'),
    @('He asked the government to support needy students who won awards, without any sum or deadline set.', ''),
    @('French firms must prepare bids for the port of Diego-Suarez and the Volobe dam, with no tender date or project value given.', 'French firms must prepare bids for the port of Diego-Suarez and the Volobe dam.'),
    @('Visitors are barred from the airport and management has announced no date for international services to resume.', ''),
    @('Residents were promised special attention, while no construction or reopening date was set.', ''),
    @('Farmers in Kano will pay 12% more for seed from March, with no subsidy to cover it.', ''),
    @('It opens in May, with no date given.', ''), @('', ''))) {
  $want = if ($case[1]) { $case[1] } else { $case[0] }
  $got = Remove-WhyAbsence $case[0]
  if ($got -cne $want) { throw "a why line was cut wrongly: '$got' should be '$want'" }
}

# House figures (story-shape.ps1 ConvertTo-HouseFigures): how a value is written, never the value.
foreach ($case in @(
  @('ao', 'Angola has 370 mil people living with HIV', 'Angola has 370,000 people living with HIV'),
  @('mz', 'from 225 mil to 650 mil TEU', 'from 225,000 to 650,000 TEU'),
  @('ao', 'a 1,5 mil milhoes budget and 1.200 mil kwanzas', 'a 1.5 billion budget and 1.2 million kwanzas'),
  @('ke', 'military logistics for 24 mil personnel', 'military logistics for 24 mil personnel'),
  @('ke', 'Sh5 trillion, Sh4.6bn, Kes 3.7 billion, KSh50', 'KSh5 trillion, KSh4.6 billion, KSh3.7 billion, KSh50'),
  @('ug', 'Shs161 billion and UGX 2,000', 'USh161 billion and USh2,000'),
  @('tz', 'TSh 4 million prizes and Sh500', 'TSh4 million prizes and TSh500'),
  @('ng', 'Sh500 and N4.5bn and 12mn barrels', 'Sh500 and N4.5 billion and 12 million barrels'),
  @('gh', '3.4 per cent, 10.6 percent, 52%, two percentage points', '3.4%, 10.6%, 52%, two percentage points'),
  @('bf', 'The 500 million FCFA gift, CFAF 550 million, 20 CFA francs, the CFA franc zone', 'The CFA500 million gift, CFA550 million, CFA20, the CFA franc zone'),
  @('dz', 'Togo leads Algeria in CAN 2027 qualifier; CAN officials', 'Togo leads Algeria in Afcon 2027 qualifier; CAN officials'),
  @('ci', 'a budget of 18 466,1 billion FCFA, up 1 115,9 billion; 25,1 % of credits', 'a budget of CFA18.47 trillion, up 1.12 trillion; 25.1% of credits'),
  @('bf', 'prizes of 2 000 000 FCFA and FCFA 1 000 000; a chick costs 1 050 F CFA', 'prizes of CFA2,000,000 and CFA1,000,000; a chick costs CFA1,050'),
  @('ga', 'setting the budget at 18 CFA466,1 billion; receiving 2 000 CFA000; costs 1 CFA350', 'setting the budget at CFA18.47 trillion; receiving CFA2,000,000; costs CFA1,350'),
  @('ci', 'on 26 November 2026, 500 CFA francs and grade 5 pupils', 'on 26 November 2026, CFA500 and grade 5 pupils'),
  @('ci', 'a 2027 budget of 18 466,1 milliards FCFA', 'a 2027 budget of CFA18.47 trillion'),
  @('cg', 'set at 3,120,840,000,000 francs CFA, against 482,420,000,000 francs CFA', 'set at CFA3.12 trillion, against CFA482.42 billion'),
  @('cm', 'Council spends CFA18,380,826,460 on roads', 'Council spends CFA18.38 billion on roads'),
  @('ci', 'One million FCFA for the winner and CFA700,000 for the runner-up', 'CFA1 million for the winner and CFA700,000 for the runner-up'),
  @('tn', 'a grant of three million dinars', 'a grant of 3 million dinars'),
  @('sn', 'between one and two billion FCFA', 'between one and two billion FCFA'),
  @('mr', 'approves 3,000,000,000 MRU loan', 'approves 3 billion MRU loan'),
  @('et', 'bondholders due 271.6 million US dollars on a US$1 billion bond', 'bondholders due $271.6 million on a $1 billion bond'),
  @('lr', 'a US$317 million case and 3,000 US dollars in cash', 'a US$317 million case and US$3,000 in cash'),
  @('ke', 'a KSh1,250,000,000 bond and 1,250,000,000 shares', 'a KSh1.25 billion bond and 1,250,000,000 shares'),
  @('ng', 'two million people; $5,876,754.47', 'two million people; $5,876,754.47'),
  @('sn', 'flags 21,04 milliards of CFA francs missing', 'flags CFA21.04 billion missing'),
  @('cm', 'after CFA franc 124.5 billion in lost revenue', 'after CFA124.5 billion in lost revenue'),
  @('bi', 'Storms destroy 2 052 homes in 2026 and 96 386 learners; E400 000', 'Storms destroy 2,052 homes in 2026 and 96,386 learners; E400,000'),
  @('sn', 'Senegal hosts 2026 100 delegates', 'Senegal hosts 2026 100 delegates'),
  @('ml', 'spending of 545,208 milliards de FCFA against 107,531 milliards de FCFA', 'spending of CFA545.208 billion against CFA107.531 billion'),
  @('ao', "imports cost 316,787 milh${oT}es de d$([char]0x00F3)lares and 300,26 milh${oT}es de d$([char]0x00F3)lares", 'imports cost $316.787 million and $300.26 million'),
  @('ao', "1,4 milh${oT}es de toneladas of urea, 4,91 milh${oT}es de quilates at 76,89 dollars per carat", '1.4 million tonnes of urea, 4.91 million carats at 76.89 dollars per carat'),
  @('ao', "trading totalled cerca de 148,4 milh${oT}es de kwanzas; floods took 2 034,4 hectares", 'trading totalled about 148.4 million kwanzas; floods took 2,034.4 hectares'),
  @('ao', 'the tax came to 3.466.515,72 dollars', 'the tax came to 3,466,515.72 dollars'),
  @('ci', 'passengers reached 3,2 millions in 2025; 2,6 tonnes per hectare', 'passengers reached 3.2 million in 2025; 2.6 tonnes per hectare'),
  @('ke', 'pages 12,13 and 14; 1,200 tonnes; millions of people; 5,000 dollars', 'pages 12,13 and 14; 1,200 tonnes; millions of people; 5,000 dollars'),
  @('ao', 'Angola signs 1.45 billion de dolares in financing; 300 million de dolares norte-americanos', 'Angola signs $1.45 billion in financing; $300 million'),
  @('zw', 'Imports rose 1.2% to US$1,504 billion, up from US$1,486 billion', 'Imports rose 1.2% to US$1.504 billion, up from US$1.486 billion'),
  @('zw', "Africa's external debt stands at US`$1,152 billion", "Africa's external debt stands at US`$1.15 trillion"),
  @('tn', 'Tunisia spent 7112 million dinars; 999 million more; 1,000 million in all', 'Tunisia spent 7.11 billion dinars; 999 million more; 1 billion in all'),
  @('gn', 'a 4,805 billion GNF deficit against 70,735.37 billion GNF in revenue', 'a 4.81 trillion GNF deficit against 70.74 trillion GNF in revenue'),
  @('ci', 'a budget of 17,200 billion FCFA', 'a budget of CFA17.2 trillion'),
  @('ao', 'more than 450 thousand hectares and 1.5 thousand jobs in 2027', 'more than 450,000 hectares and 1,500 jobs in 2027'),
  @('ke', 'from 4,805 to 5,000 billion; 1,200-1,300 million; "7112 million", they said; in 2026, 3 million', 'from 4,805 to 5,000 billion; 1,200-1,300 million; "7112 million", they said; in 2026, 3 million')
)) {
  $got = ConvertTo-HouseFigures $case[1] $case[0]
  if ($got -cne $case[2]) { throw "house figures ($($case[0])): '$($case[1])' became '$got', expected '$($case[2])'" }
}
Write-Host 'PASS house figures: Portuguese mil, one percent sign, spelled magnitudes, CFA and shillings by country'

# A source's "370 mil" grounds 370,000 in the draft, and "1,5 mil milhoes" 1.5 billion.
foreach ($ok in @(@('370,000 people', 'Angola tem 370 mil pessoas com VIH'), @('1.5 billion kwanzas', 'um orcamento de 1,5 mil milhoes de kwanzas'), @('1.2 million TEU', 'capacidade de 1.200 mil TEU'))) {
  $got = @(Get-UngroundedNumbers $ok[0] $ok[1])
  if ($got.Count) { throw "a translated mil figure was refused: '$($ok[0])' from '$($ok[1])' ($($got -join ','))" }
}
if (-not @(Get-UngroundedNumbers '370 million people' 'Angola tem 370 mil pessoas').Count) { throw '370 mil grounded 370 million' }
# Money as the business pages write it, and figures written out in full (27 Dec 2026).
foreach ($case in @(
    @('Kenya courts investors with KSh7.2 trillion', 'with Sh7.2tn project pipeline'), @('$1.5 million and R200,000', 'US$1.5m and R200k'),
    @('N4.5 billion', 'a N4.5b plant'), @('45 million naira', 'paid N45m'), @('K2.5 million', 'K2,500,000'), @('CFA3.25 billion', '3 250 000 000 FCFA'))) {
  $got = @(Get-UngroundedNumbers $case[0] $case[1])
  if ($got.Count) { throw "a right amount was refused: '$($case[0])' from '$($case[1])' ($($got -join ', '))" }
}
foreach ($case in @(
    @('it reached 1.5 million', 'the bar stood 1.5m high'), @('K2.6 million', 'K2,500,000'), @('$15 million', 'US$1.5m'), @('$1.5 billion', 'US$1.5m'),
    @('K2.35 million', 'K2,345,678'), @('5 trillion', '5 tonnes'))) {
  if (-not @(Get-UngroundedNumbers $case[0] $case[1]).Count) { throw "a wrong amount passed: '$($case[0])' from '$($case[1])'" }
}
Write-Host 'PASS money shorthand and figures in full ground the same amount spelled out, and no other'
Write-Host 'PASS a Portuguese thousand grounds its English figure, never a million'

# A headline gives a million or more to three figures; a summary does when the story has it exact.
foreach ($n in @(
    @('UNICEF delivers supplies worth CFA299,750,075 to Bangui', 'UNICEF delivers supplies worth CFA300 million to Bangui'),
    @('School sues over K1,018,499.33 Paris trip refund', 'School sues over K1.02 million Paris trip refund'),
    @('Mauritius records 1,328,369 tourist arrivals through November', 'Mauritius records 1.33 million tourist arrivals through November'),
    @('A fine of 4,000,000 BIF, up from 800,000', 'A fine of 4 million BIF, up from 800,000'),
    @('Court upholds $175,923,515.72 tax demand.', 'Court upholds $176 million tax demand.'),
    @('Mill makes 999,999,999 bricks', 'Mill makes 1 billion bricks'),
    @('Egypt counts 630,698 transactions in 2,026 days', 'Egypt counts 630,698 transactions in 2,026 days'),
    @('Budget of 3,120,840,000,000 stays for the other rule', 'Budget of 3,120,840,000,000 stays for the other rule'))) {
  $said = ConvertTo-HeadlineFigures $n[0]
  if ($said -cne $n[1]) { throw "headline figure: '$($n[0])' became '$said'" }
}
if ((ConvertTo-HeadlineFigures 'The court froze 19,755,810.87 euros.' 'It froze 19,755,810.87 euros in May.') -cne 'The court froze 19.8 million euros.') { throw 'a summary kept a figure the story gives in full' }
if ((ConvertTo-HeadlineFigures 'The court froze 19,755,810.87 euros.' 'It froze the money in May.') -cne 'The court froze 19,755,810.87 euros.') { throw 'a summary lost the only exact figure' }
Write-Host 'PASS headlines round a million or more, and the exact figure stays in the story'

# An accent written as LaTeX reaches us as a tab and "ext{": the draft goes back.
foreach ($broken in @("$([char]0x00C3)$([char]0x2013)mer Bolat", "it$([char]0x00E2)$([char]0x20AC)$([char]0x2122)s", "F`text{`n}nifoot", "Antalya, T`text$([char]0xFC) rkiye", 'F\text{e}nifoot', "a$([char]0xFFFD)b", "a$([char]7)b")) {
  if (-not (Test-BrokenCharacters $broken)) { throw "broken characters passed: $broken" }
}
foreach ($fine in @("F$([char]0xE9)nifoot in T$([char]0xFC)rkiye", "One.`nTwo.", 'Next text: extra time', 'costs $5 {sic}')) {
  if (Test-BrokenCharacters $fine) { throw "plain text refused: $fine" }
}
Write-Host 'PASS an accent lost to LaTeX sends the draft back'

foreach ($address in @('The property sits at 10501 Bit and Spur Lane.', 'Police searched 14 Kwame Nkrumah Avenue.', 'a house at 7 Hill Road')) {
  if (-not (Test-StreetAddress $address)) { throw "a street address passed: $address" }
}
foreach ($fine in @('The city closed Kenyatta Avenue.', 'They paved 12 kilometres of the Garoua Road.', 'the 2027 Comrades Road Race', 'It will rebuild 40 roads.', 'Work on 3 Lagos Road projects')) {
  if (Test-StreetAddress $fine) { throw "read as a street address: $fine" }
}
if ((ConvertTo-HouseFigures 'A consulate in Dajla' 'eh') -cne 'A consulate in Dakhla') { throw 'Dajla was not written Dakhla' }
# One name for one country, the one on its page; a quotation and the adjective stay.
$tome = 'S' + [char]0xE3 + 'o Tom' + [char]0xE9
foreach ($n in @(
    @('Cape Verde plans to restore arms commission', 'Cabo Verde plans to restore arms commission'),
    @("In Cape Verde, 12% agreed. Cape Verde's president", "In Cabo Verde, 12% agreed. Cabo Verde's president"),
    @('BAI Cabo Verde opens a branch; Cape Verdeans vote', 'BAI Cabo Verde opens a branch; Cape Verdeans vote'),
    @('He said: "Cape Verde is ready." Cape Verde votes', 'He said: "Cape Verde is ready." Cabo Verde votes'),
    @('Sao Tome central bank orders a halt', ($tome + ' central bank orders a halt')),
    @('Sao Tome and Principe signs', ($tome + ' and Pr' + [char]0xED + 'ncipe signs')))) {
  $said = ConvertTo-HouseFigures $n[0] 'cv'
  if ($said -cne $n[1]) { throw "house name: '$($n[0])' became '$said'" }
}
Write-Host 'PASS each country has one name, and a quotation is left as it was said'
Write-Host 'PASS a house number and street send the draft back; Dajla is Dakhla'

Write-Host '[story-contract] OK - 47 checks'
exit 0
