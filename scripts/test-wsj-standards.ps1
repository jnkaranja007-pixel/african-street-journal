#Requires -Version 5.1
<#
.SYNOPSIS
  Tests for the Wall Street Journal bar and standards checks (scripts/wsj-standards.ps1)
  and the feed-stage bar (Test-NewsBelowWsjBar, scripts/news-ranking.ps1).
.DESCRIPTION
  The fixtures are real headlines from the 17 Nov 2026 edition, which the owner judged
  too full of death and killing, plus the African cases the bar must keep: insurgency,
  war, an attack that stops a mine, a road-safety policy.
#>
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'news-ranking.ps1')
. (Join-Path $PSScriptRoot 'wsj-standards.ps1')

$passed = 0
$failed = 0
function Assert-Wsj([string]$Name, [bool]$Condition) {
  if ($Condition) { $script:passed++; Write-Host "  PASS $Name" }
  else { $script:failed++; Write-Host "  FAIL $Name" -ForegroundColor Red }
}
function New-Story([string]$Headline, [string]$Dek, [int]$Reach = 3, [string[]]$Paragraphs = @(), [string]$Topic = 'News') {
  if (-not $Paragraphs.Count) { $Paragraphs = @("$Dek The ministry gave no further details.", 'Officials said a statement would follow.', 'The matter continues.') }
  return [pscustomobject]@{ headline = $Headline; dek = $Dek; paragraphs = $Paragraphs; why = 'Residents face higher costs from next month.'; reach = $Reach; topic = $Topic }
}

Write-Host '[wsj] the publication bar'
$cases = @(
  @{ n = 'a truck crash that kills one passenger is cut'; s = (New-Story 'Truck crash in Windhoek kills passenger after brake failure' 'Police said the driver survived the crash on the B1.' 2); pass = $false }
  @{ n = 'a murder remand is cut'; s = (New-Story 'Former Chiredzi councillor remanded over murder' 'The magistrate set the next hearing for December.' 2); pass = $false }
  @{ n = 'a child drowning is cut'; s = (New-Story 'Pupil, 14, drowns in Mbabane River after leaving school to swim' 'Police said the boy left school early with friends.' 2); pass = $false }
  @{ n = 'a mass shooting the desk scored 3 is cut'; s = (New-Story '17 killed in two South African mass shootings' 'Police said gunmen opened fire in Cape Town and Durban.' 3); pass = $false }
  @{ n = 'a mass-casualty event the desk scored 5 runs'; s = (New-Story 'Stadium collapse in Kinshasa kills 120' 'The government declared three days of mourning and closed all stadiums.' 5); pass = $true }
  @{ n = 'a toll of 75 the desk scored 4 runs'; s = (New-Story 'Militia truck crash in Kabanga leaves 75 dead' 'Officials and security sources put the toll at 75.' 4); pass = $true }
  @{ n = 'a toll of 6 the desk scored 4 is cut'; s = (New-Story 'Bus crash kills 6 on Nairobi highway' 'Police said the driver lost control.' 4); pass = $false }
  @{ n = 'a church succession with a founder who died in 2023 is not a death story'; s = (New-Story 'Fountain of Life Church removes Jimmy Odukoya as senior pastor' 'Trustees say they are enforcing the succession plan left by the late founder, who died in 2023.' 3); pass = $true }
  @{ n = 'African lens: a jihadist attack the desk scored 4 runs'; s = (New-Story 'Jihadists kill 12 soldiers in attack on Djibo base' 'The junta suspended two commanders and sent reinforcements north.' 4 -Topic 'Security'); pass = $true }
  @{ n = 'African lens: an insurgent skirmish the desk scored 2 is cut'; s = (New-Story 'Rebels attack village near Beni, killing 3' 'Local officials said the attackers fled into the forest.' 2 -Topic 'Security'); pass = $false }
  @{ n = 'floods that kill 115 run whatever the desk scored them'; s = (New-Story 'Heavy rains kill at least 115 in Kinshasa' 'Floods and landslides hit the capital and the army joined the rescue.' 2); pass = $true }
  @{ n = 'an attack that kills 130 runs whatever the desk scored it'; s = (New-Story 'Rebels attack village near Beni, killing 130' 'Local officials said the attackers fled into the forest.' 2 -Topic 'Security'); pass = $true }
  @{ n = 'a war story runs'; s = (New-Story 'Ethiopia and Eritrea trade drone strikes near Badme' 'Both armies reported artillery fire as the border war widened.' 4 -Topic 'Security'); pass = $true }
  @{ n = 'an attack that stops a mine is business news'; s = (New-Story 'Gunmen attack Kibali gold mine convoy' 'The mining company suspended shipments after the attack.' 3 -Topic 'Business'); pass = $true }
  @{ n = 'a road-safety target is policy'; s = (New-Story 'Eswatini sets 2030 goal to halve road deaths' 'The transport ministry published the target with new speed rules.' 3); pass = $true }
  @{ n = 'a central bank decision is never touched'; s = (New-Story 'Bank of Ghana holds policy rate at 27 percent' 'The committee said inflation slowed for a fifth month.' 4 -Topic 'Business'); pass = $true }
)
# From the archive audit (18 Nov 2026): what an African reader of the Journal still needs.
$cases += @(
  @{ n = 'African lens: a law that reinstates the death penalty is policy'; s = (New-Story 'Burkina Faso reinstates death penalty' 'The junta-appointed assembly voted for capital punishment for treason.' 0); pass = $true }
  @{ n = 'an archived massacre with no reach recorded runs on its toll'; s = (New-Story 'Attackers kill 48 civilians near Menaka' 'Local officials said the attack hit three villages.' 0); pass = $true }
  @{ n = 'an archived murder with no reach recorded is cut'; s = (New-Story 'Pharmacist murdered in Constantine' 'Police opened an investigation.' 0); pass = $false }
  @{ n = 'an obituary of a public figure runs'; s = (New-Story 'Kofi Wayo, Ghanaian politician and businessman, dies at 71' 'He founded a party and ran for president.' 0); pass = $true }
  @{ n = 'African lens: protesters injured is politics'; s = (New-Story 'Kolwezi protests leave two injured' 'Residents protested power cuts at the mine town.' 0); pass = $true }
  @{ n = 'a terrorism designation is policy, not an attack'; s = (New-Story 'Egypt permanently lists Muslim Brotherhood as terrorist entity' 'The court order bars the group from all activity.' 0); pass = $true }
  @{ n = 'a mass terrorism trial is security policy'; s = (New-Story 'Nigeria convicts 653 terrorism suspects' 'The trials ran at Kainji military base.' 0); pass = $true }
  @{ n = 'an obituary "dies aged 72" runs'; s = (New-Story 'Former Attorney General Paul Kihara dies aged 72' 'He served under two presidents.' 0); pass = $true }
  @{ n = 'one state calling another an aggressor is diplomacy'; s = (New-Story 'Sudan declares Ethiopia an aggressor state over 25 December attack' 'The government said the attack on a border town was launched from Ethiopian territory.' 4); pass = $true }
  @{ n = 'a state''s answer to road deaths is policy'; s = (New-Story 'Guinea steps up road checks after accidents kill at least 16' 'Officers will test drivers on the main roads out of Conakry.' 3); pass = $true }
  @{ n = 'a minister condemning one assault is still routine'; s = (New-Story 'Kenya''s youth minister condemns attack on award board chair' 'Police said the chair was attacked at home.' 2); pass = $false }
  @{ n = 'a dengue toll is health news'; s = (New-Story 'Chad health ministry reports 14 dengue deaths' 'Cases rose in N''Djamena this month.' 0); pass = $true }
  @{ n = 'African lens: South Sudan communal fighting is conflict'; s = (New-Story 'Nine killed in Bor County communal fighting' 'Local officials blamed a cattle dispute.' 0); pass = $true }
  @{ n = 'African lens: a mass abduction in Borno runs'; s = (New-Story 'Borno community urges Tinubu to rescue 78 abducted children' 'The children were taken from a school in Gwoza.' 0); pass = $true }
  @{ n = 'political violence against a candidate runs'; s = (New-Story 'Sokoto ultimatum issued over attack on ADC candidate' 'The party gave police seven days to make arrests.' 0); pass = $true }
  @{ n = 'a man who dies after a family attack is still crime'; s = (New-Story 'Man dies after sister pours hot water on him' 'Police arrested the sister.' 0); pass = $false }
  @{ n = 'a stabbing in Roche-Bois is still crime'; s = (New-Story 'Man stabbed in Roche-Bois' 'Police are looking for two suspects.' 0); pass = $false }
)
foreach ($c in $cases) { Assert-Wsj $c.n ((Test-WsjBar $c.s).Pass -eq $c.pass) }
# The first six of the front page (28 Dec 2026).
foreach ($h in 'Nipepe attack kills 32, archbishop warns of insurgent spread', 'Sudan says Rapid Support Forces seized Qallabat as fighting spreads', 'Ebola deaths in DR Congo pass 7,000 as active transmission continues', 'Christmas crowd crushes at food handouts leave at least 39 dead across Nigeria') { Assert-Wsj ('a hard story on the front page: ' + $h) (Test-WsjFrontHarm $h '') }
foreach ($h in 'Egypt faces $5.7 billion in IMF repayments through 2030', 'Transnet restores Durban terminal after cyberattack disrupts ports', 'Ivory Coast sends 750 soldiers to Haiti for gang-fighting mission', 'Kiir pledges jobs, infrastructure and food security if re-elected') { Assert-Wsj ('not a hard story: ' + $h) (-not (Test-WsjFrontHarm $h '')) }
Assert-Wsj 'two attacks in the first six: the second moves to seventh' ((@(Limit-FrontHarm @(9,4,2,7,1,3,5,8) @(9,7)) -join ',') -eq '9,4,2,1,3,5,7,8')
Assert-Wsj 'one stays where the editor put it' ((@(Limit-FrontHarm @(9,4,2,7,1,3,5,8) @(2)) -join ',') -eq '9,4,2,7,1,3,5,8')
Assert-Wsj 'none is lost when there is little else' ((@(Limit-FrontHarm @(9,4,2) @(9,4,2)) -join ',') -eq '9,4,2')
Assert-Wsj 'those below the first six are not touched' ((@(Limit-FrontHarm @(1,2,3,4,5,6,7,8) @(7,8)) -join ',') -eq '1,2,3,4,5,6,7,8')
Assert-Wsj 'the 28 Dec front page: Ebola and Boko Haram both count, a petrol levy does not' (
  (Get-WsjHarmClass 'Ebola deaths in DR Congo pass 7,000 as active transmission continues' '') -eq 'conflict' -and
  (Get-WsjHarmClass 'Boko Haram attack kills 56 Chadian soldiers and wounds 145, army says' '') -eq 'conflict' -and
  (Get-WsjHarmClass 'South Africa''s petrol levy relief ends, pushing January pump prices up' '') -eq 'none')
# Online talk nobody has confirmed (28 Dec 2026: "Uganda MP's mansion claims remain unverified").
$mansion = New-Story 'Uganda MP''s mansion claims remain unverified' 'Photographs and videos of a residence in Bushenyi prompted online debate, while reports linked it to a friend hosting a celebration.' 2 `
  @('Photographs of a mansion have prompted online debate over whether it belongs to the district''s woman member of Parliament. The claims have not been independently verified.', 'Reports circulating with the images say the property belongs to a friend.') 'Politics'
Assert-Wsj 'online talk about a named person that nobody has confirmed is not a story' (Test-WsjOnlineRumour $mansion 1)
Assert-Wsj 'the same report from two outlets is left to the editor' (-not (Test-WsjOnlineRumour $mansion 2))
$keep = @(
  @{ n = 'a police inquiry into an online video is news'; s = (New-Story 'Mauritius police probe report of officer injured near Port-Louis station' 'A viral video showed officers at the scene.' 2 @('Ion News said a viral video showed police at the scene, but it could not confirm whether the officer was injured.')) }
  @{ n = 'a war report that says it could not be verified is honest reporting'; s = (New-Story 'Eritrean, Ethiopian forces build up along border as strikes reported near Badme' 'Accounts on social media posts claimed strikes on arms stocks.' 2 @('Those claims, circulating online, could not be independently verified.') 'Security') }
  @{ n = 'a government denying a report is news'; s = (New-Story 'Somalia rejects 172-death report and denies Turkish role in Baidoa attack' 'The government called the toll fabricated.' 2 @('The report circulating online remains unverified.')) }
  @{ n = 'an arrest over online videos is news'; s = (New-Story 'Algerian judge detains 10 over videos of discarded food' 'The court cited speculation in food markets.' 2 @('The viral videos have not been authenticated.')) }
  @{ n = 'a health campaign against rumours is news'; s = (New-Story 'Niger vaccination video counters rumours with 14 protective vaccines' 'The campaign answers claims spread by phone.' 2 @('The health ministry says the vaccines are free.')) }
  @{ n = 'a budget dispute with an unverified figure is news'; s = (New-Story 'Liberia officials question Bea Mountain deal''s effect on 2027 budget' 'They called the revenue estimate unverified.' 2 @('The finance committee asked for the contract.')) }
)
foreach ($c in $keep) { Assert-Wsj $c.n (-not (Test-WsjOnlineRumour $c.s 1)) }
# News the paper can do without (28 Dec 2026). Every headline here was printed that month.
foreach ($c in @(
  @{ k = 'gift'; h = 'Customs commander M' + [char]0xE9 + 'fa Dosso gives Bi' + [char]0xE9 + 'lou over 1,000 Christmas gifts'; r = 2 }
  @{ k = 'gift'; h = 'Church donates Christmas gifts to Matero After Care Centre in Lusaka'; r = 2 }
  @{ k = 'gift'; h = 'Trust Bank gives Bwiam hospital D200,000 in supplies for maternity ward'; r = 2 }
  @{ k = 'gift'; h = 'Grand Hotel Djibloho begins Christmas gift visits to schools'; r = 1 }
  @{ k = 'award'; h = 'African Leadership Magazine names Chapo political leader of 2026'; r = 2 }
  @{ k = 'award'; h = 'Access Bank Cameroon named Bank of the Year 2026'; r = 2 }
  @{ k = 'award'; h = 'Coscharis Motors wins multiple-brand auto dealer award in Lagos'; r = 2 }
  @{ k = 'opinion'; h = 'Guinea-Bissau essay accuses leaders of distracting from public-service failures'; r = 2 }
  @{ k = 'opinion'; h = 'Writer urges Tinubu to learn from Nigeria''s refinery history'; r = 2 }
  @{ k = 'betting'; h = '1xBet honours two Guinean players after winnings top 18 billion francs'; r = 2 }
  @{ k = 'betting'; h = 'Betika Uganda donates USh15 million in supplies to Nakawa Market'; r = 2 }
  @{ k = 'advert'; h = 'GETESA rewards loyal customers with holiday appliance and tableware draw'; r = 2 }
  @{ k = 'advert'; h = 'National Bank of Malawi launches K22.5 million festive promotion to push cashless payments'; r = 3 }
  @{ k = 'advert'; h = 'Home Corp posts Namibia''s highest Black Friday discount at 19.15%'; r = 2 }
  @{ k = 'wishes'; h = 'Equatorial Guinea''s Red Cross sends Christmas greetings to presidential family'; r = 1 }
  @{ k = 'wishes'; h = 'Four foreign leaders congratulate Libya on independence anniversary'; r = 2 }
  @{ k = ''; h = 'Regulator fines three shops over fake Black Friday discounts'; r = 3 }
  @{ k = ''; h = 'Kenyan police warn shoppers of Christmas draw scam'; r = 2 }
  @{ k = ''; h = 'Algeria changes civil-protection rules, allows exceptional promotions'; r = 3 }
  @{ k = ''; h = 'Trump sends congratulations letter naming new Kenya envoy'; r = 3 }
  @{ k = ''; h = 'Rwanda cuts international gorilla permit price to $1,050 in low seasons'; r = 3 }
  @{ k = ''; h = 'Savannah Energy wins $231.6 million award over lost pipeline stake'; r = 3 }
  @{ k = ''; h = 'Malawi awards K3.8 billion Valabawo Bridge rebuild to Meshozi Construction'; r = 3 }
  @{ k = ''; h = 'Zambia awards loans to 2,297 first-year university students'; r = 3 }
  @{ k = ''; h = 'Temwa Chawinga wins BBC World Service women''s football award'; r = 3 }
  @{ k = ''; h = 'Algerian researcher Karim Zaghib wins John B. Goodenough award'; r = 3 }
  @{ k = ''; h = 'Traor' + [char]0xE9 + ' honours 431 people at Burkina Faso''s national decorations ceremony'; r = 1 }
  @{ k = ''; h = 'Norway gives WFP US$8.2 million for South Sudan food aid'; r = 4 }
  @{ k = ''; h = 'Zimbabwe donates 200,000 litres of fuel to Malawi'; r = 3 }
  @{ k = ''; h = 'China gives Malawi 5,000 tonnes of rice for lean season'; r = 3 }
  @{ k = ''; h = 'Finance and tourism ministries review national lottery plan'; r = 2 }
  @{ k = ''; h = 'Kenya raises betting tax as Betika and SportPesa licences come up for renewal'; r = 3 }
  @{ k = ''; h = 'Court jails columnist for two years over editorial on president'; r = 3 }
  @{ k = ''; h = 'Mauritania cuts direct-award contracts to 4.6% of tenders'; r = 3 }
)) { $got = Get-WsjSoftKind (New-Story $c.h 'A dek.' $c.r); Assert-Wsj ("soft news: '" + $c.k + "' for " + $c.h) ($got -ceq $c.k) }
foreach ($c in @(
  @{ k = 'outlet'; o = 'Radio Dabanga'; h = 'Radio Dabanga marks 18 years of broadcasting to Sudan'; p = 'The station opened in 2008.' }
  @{ k = 'outlet'; o = 'Watchdog Uganda'; h = 'Watchdog Uganda ranks 100 living people by influence'; p = 'The list names ministers and singers.' }
  @{ k = 'outlet'; o = 'Garowe Online (English)'; h = 'Somalia review of 2026 tracks mandate disputes and a contested election law'; p = 'Garowe Online''s review of Somalia in 2026 traced disputes over expired mandates.' }
  @{ k = ''; o = 'RFI Afrique'; h = 'Mali''s State Security abducts pro-democracy activist, RFI Afrique reports'; p = 'RFI Afrique said the activist was taken on Sunday.' }
  @{ k = ''; o = 'Daily Monitor'; h = 'Uganda police raid Daily Monitor offices in Kampala'; p = 'Officers entered the building at noon.' }
  @{ k = ''; o = 'The South African'; h = 'South African cities set different fireworks rules for New Year''s Eve'; p = 'South African cities differ.' }
  @{ k = ''; o = 'The Brief'; h = 'Windhoek rents run from N$3,500 to N$42,000, survey finds'; p = 'The Brief''s rental market survey puts monthly rents between two figures.' }
  @{ k = ''; o = 'Garowe Online'; h = 'Somali opposition groups agree to attend mid-January conference'; p = 'Garowe Online reported on Friday that the groups will attend.' }
)) { $st = New-Story $c.h 'A dek.' 2; $st.paragraphs = @($c.p); $got = Get-WsjSoftKind $st $c.o; Assert-Wsj ("an outlet on itself: '" + $c.k + "' for " + $c.h) ($got -ceq $c.k) $got }
Assert-Wsj 'an age is not a death toll' ((Get-NewsMassToll 'The 86-year-old woman died of stab wounds') -eq 0)
$museum = [pscustomobject]@{ headline = 'Equatorial Guinea plans museums for archaeological finds'; dek = 'Sites will house artifacts dating from 50 BC.'; paragraphs = @('x'); reach = 0 }
Assert-Wsj '"artifacts dating from" is not a dating story' ((Test-WsjArchiveKeep $museum).Keep)
$lottery = [pscustomobject]@{ headline = 'Finance and tourism ministries review national lottery plan'; dek = 'A feasibility report was examined.'; paragraphs = @('x'); reach = 0 }
Assert-Wsj 'a government lottery plan is policy' ((Test-WsjArchiveKeep $lottery).Keep)
$tape = [pscustomobject]@{ headline = 'Court detains four teens over sex tape leak'; dek = 'The video spread on WhatsApp.'; paragraphs = @('x'); reach = 0 }
Assert-Wsj 'a sex-tape story is withdrawn' (-not (Test-WsjArchiveKeep $tape).Keep)
Assert-Wsj 'a 31-dead truck crash is routine harm, kept off the top stories' ((Get-WsjHarmClass 'Imbonerakure truck crash in Kabanga leaves 31 dead, sources say' 'The ruling party youth wing members were travelling at night.') -eq 'routine-harm')
Assert-Wsj 'spelled-out hundreds are a mass toll' ((Get-NewsMassToll 'Cult leader convicted of one hundred ninety-one murders') -ge 100)
$hyena = [pscustomobject]@{ headline = 'Spotted hyena returns to Egypt''s Red Sea Governorate'; dek = 'Villagers found mutilated sheep, signaling the return of a predator.'; paragraphs = @('x'); reach = 0 }
Assert-Wsj 'a graphic word in a wildlife dek is not a graphic story' ((Test-WsjArchiveKeep $hyena).Keep)
$chilima = [pscustomobject]@{ headline = 'Malawi plane crash evidence vanishes'; dek = 'Forensic samples from the 2024 crash that killed the vice president are missing.'; paragraphs = @('x'); reach = 0 }
Assert-Wsj 'African lens: a state cover-up of a vice president''s crash runs' ((Test-WsjArchiveKeep $chilima).Keep)
$herders = [pscustomobject]@{ headline = 'Fulani leaders demand probe into pastoralist attacks'; dek = 'Hundreds killed and cattle lost in five states.'; paragraphs = @('x'); reach = 0 }
Assert-Wsj 'African lens: the farmer-herder conflict runs' ((Test-WsjArchiveKeep $herders).Keep)

Write-Host '[wsj] standards on the copy'
$tab = Get-WsjStandardsIssues (New-Story 'Horrific attack leaves village in mourning' 'Residents described a brutal raid.' 3 @('Gunmen hacked to death four farmers and their bodies were charred.', 'Police said they were searching for the attackers.', 'The governor visited the village on Sunday.'))
Assert-Wsj 'tabloid words are caught' (@($tab.Sensational) -contains 'horrific' -and @($tab.Sensational) -contains 'brutal')
Assert-Wsj 'graphic detail is caught' (@($tab.Graphic) -contains 'hacked to death' -and @($tab.Graphic) -contains 'charred')
$quoted = Get-WsjStandardsIssues (New-Story 'Minister condemns attack on traders' 'The minister called the raid "barbaric" and ordered patrols.' 3)
Assert-Wsj 'a loaded word inside a quotation is the speaker''s, not the paper''s' (-not @($quoted.Sensational).Count)
$asked = Get-WsjStandardsIssues (New-Story 'Kenya''s neighbouring aid groups? No: Congo''s South Kivu clinics emptied as fighting spreads' 'Patients and staff fled clinics in three towns, the aid group said.' 4)
Assert-Wsj 'a headline that asks a question is caught' (@($asked.Issues) -contains 'headline asks a question')
Assert-Wsj 'and the writer is told to state the news' ((@(Get-WsjRepairLines $asked) -join ' ') -match 'headline asks a question')
Assert-Wsj 'a quoted question in a headline is the speaker''s' (-not (Test-WsjQuestionHeadline 'Court rejects "who owns the land?" petition in Lagos'))
Assert-Wsj 'a toll at the head of a crime headline is caught' (Test-WsjTollHeadline '17 killed in two South African mass shootings' 'Police said gunmen opened fire.')
Assert-Wsj 'and "crash leaves 31 dead" too' (Test-WsjTollHeadline 'Truck crash in Kabanga leaves 31 dead' 'Officials gave the toll.')
Assert-Wsj 'a toll headline in a war is allowed' (-not (Test-WsjTollHeadline '40 killed as war reaches El Fasher' 'The war between the army and the RSF entered its third year.'))
Assert-Wsj 'a number that is not a toll is not a toll headline' (-not (Test-WsjTollHeadline 'Kenya Airways adds 3 routes to West Africa' 'The airline said flights start in March.'))
$dwell = @('Twelve people were killed on Monday.', 'Four more died in hospital.', 'The dead included two children.', 'Police said the deaths would be investigated.', 'Bodies were taken to the mortuary.')
Assert-Wsj 'a story that only counts the dead is caught' (Test-WsjDwellsOnDeaths $dwell)
Assert-Wsj 'a story that gives the toll once is not' (-not (Test-WsjDwellsOnDeaths @('Twelve people were killed on Monday.', 'The government ordered an inquiry into the bridge.', 'The ministry closed the crossing to trucks.', 'Traders said goods now take a day longer to reach the market.')))
$lines = @(Get-WsjRepairLines $tab)
Assert-Wsj 'each problem gets a rewrite instruction' ($lines.Count -ge 2 -and ($lines -join ' ') -match 'Wall Street Journal')
$clean = Get-WsjStandardsIssues (New-Story 'Nigeria raises petrol price by 12 percent' 'The regulator said subsidies end in January.' 4)
Assert-Wsj 'a clean business story has no standards problem' (-not @($clean.Issues).Count)

Write-Host '[wsj] the toll reader'
Assert-Wsj 'reads "leaves 31 dead"' ((Get-NewsMassToll 'Truck crash leaves 31 dead') -eq 31)
Assert-Wsj 'reads "kills at least 1,200"' ((Get-NewsMassToll 'Flood kills at least 1,200 in Derna') -eq 1200)
Assert-Wsj 'an age between commas is not a toll' ((Get-NewsMassToll 'Moses Ncube, 83, was killed at home; Sipho, 41, died later.') -eq 0)
Assert-Wsj 'nor one in brackets, nor "aged 70 and 83"' ((Get-NewsMassToll 'Ncube (83) died. Two relatives aged 70 and 83 were killed.') -eq 0)
Assert-Wsj 'a toll beside a place name still counts' ((Get-NewsMassToll 'In Yaounde, 21 people died, and in Goma, 40 were killed.') -eq 40)
Assert-Wsj 'a year is not a toll' ((Get-NewsMassToll 'Founder who died in 2023') -eq 0)

Write-Host '[wsj] the feed-stage bar'
$item = { param($t, $s) [pscustomobject]@{ title = $t; summary = $s; rankReasons = @((Get-EditorialScore ([pscustomobject]@{ title = $t; summary = $s; tier = 1; countryMatch = 'title'; published = (Get-Date).ToUniversalTime().AddHours(-3) }) 1 (Get-Date).ToUniversalTime()).Reasons) } }
Assert-Wsj 'a routine crash is not assigned' (Test-NewsBelowWsjBar (& $item 'Truck crash in Windhoek kills passenger' 'Police said the passenger died at the scene after the brakes failed.'))
Assert-Wsj 'a mass-casualty report reaches the writer' (-not (Test-NewsBelowWsjBar (& $item 'Boat capsizes on Lake Kivu, 80 dead' 'Officials said 80 people died when the overloaded boat capsized at night.')))
Assert-Wsj 'African lens: a jihadist attack reaches the writer' (-not (Test-NewsBelowWsjBar (& $item 'Jihadists kill 9 in attack on Niger town' 'The army said jihadists attacked the town at dawn.')))
Assert-Wsj 'a background death in a church story is not a casualty report' (-not (Test-NewsBelowWsjBar (& $item 'Church removes senior pastor' 'Trustees cited the succession plan of the founder, who died in 2023.')))

Write-Host '[wsj] the edition mix'
$edition = [ordered]@{
  na = @((New-Story 'Truck crash in Windhoek kills passenger' 'Police said the brakes failed.' 2), (New-Story 'Namibia raises fuel levy' 'The ministry said roads get the money.' 4 -Topic 'Business'))
  gh = @((New-Story 'Bank of Ghana holds rate' 'Inflation slowed again.' 4 -Topic 'Business'), (New-Story 'Cocoa farmers get higher price' 'The board raised the farm-gate price.' 4 -Topic 'Agriculture'))
}
$mix = Get-WsjEditionMix $edition
Assert-Wsj 'the mix counts every story' ($mix.stories -eq 4)
Assert-Wsj 'the mix lists the story below the bar' (@($mix.belowBar).Count -eq 1 -and $mix.belowBar[0] -match 'Windhoek')
Assert-Wsj 'the mix reports the economy share' ($mix.economyShare -eq 0.75)
Assert-Wsj 'a routine-harm share over target is a missed target' (@($mix.targetsMissed) -match 'routine crime').Count

# Whose dead a figure counts (26 Dec 2026): 200 fighters the army said it killed ran as
# 200 people killed in the attack.
$ac = [string][char]0x00E9   # e with an acute accent: this file stays ASCII
$tolls = @(
  @('fighters told as people (French)', 'The army said more than 200 people were killed.', "Selon le porte-parole de l'arm${ac}e, plus de 200 combattants de Boko Haram, dont 4 hauts responsables, ont ${ac}t${ac} tu${ac}s.", 1),
  @('neutralised told as dead', "Chad's army reports more than 200 dead.", "Bilan : 200 terroristes neutralis${ac}s, 56 soldats tu${ac}s.", 1),
  @('a thousands mark in the source', 'The attack left 1,200 dead.', "Plus de 1 200 assaillants ont ${ac}t${ac} tu${ac}s.", 1),
  @('Portuguese', 'At least 35 people were killed in Cabo Delgado.', 'As tropas abateram 35 terroristas em Cabo Delgado.', 1),
  @('told as fighters', 'The army said it killed more than 200 Boko Haram fighters.', "plus de 200 combattants de Boko Haram ont ${ac}t${ac} tu${ac}s", 0),
  @('soldiers killed by militants', 'Militants killed 23 soldiers.', '23 soldiers were killed by militants in the Lake region.', 0),
  @('people killed, in the source too', 'At least 40 people were killed.', "Des terroristes ont tu${ac} 40 personnes ; 12 assaillants ont ${ac}t${ac} abattus.", 0),
  @('a bare toll', 'The attack left 40 dead.', "L'attaque a fait 40 morts.", 0),
  @('no deaths in it', 'The bank lent 200 people money.', '200 combattants', 0),
  @('wounded are not dead', '56 soldiers were killed and 145 wounded.', "56 militaires tu${ac}s, 145 bless${ac}s ; 200 jihadistes tu${ac}s", 0)
)
foreach ($t in $tolls) {
  $got = @(Get-MiscountedToll $t[1] $t[2])
  Assert-Wsj ('toll, ' + $t[0] + $(if ($got.Count) { ' (' + ($got -join ',') + ')' })) ($got.Count -eq $t[3])
}

Write-Host ''
if ($failed) { Write-Host "[wsj-test] FAIL - $failed failed, $passed passed" -ForegroundColor Red; exit 1 }
Write-Host "[wsj-test] OK - $passed checks" -ForegroundColor Green
exit 0
