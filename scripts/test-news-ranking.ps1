#Requires -Version 5.1
<#
.SYNOPSIS
  Deterministic regression tests for the ASJ assignment desk.
.USAGE
  powershell -ExecutionPolicy Bypass -File scripts/test-news-ranking.ps1
#>

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'news-ranking.ps1')

$passed = 0
$failed = 0
function Assert-Desk([string]$Name, [bool]$Condition) {
  if ($Condition) { $script:passed++; Write-Host "  PASS $Name" -ForegroundColor Green }
  else { $script:failed++; Write-Host "  FAIL $Name" -ForegroundColor Red }
}

function New-TestItem(
  [string]$Title,
  [string]$Summary,
  [int]$Tier = 2,
  [double]$CountryScore = 4.0,
  [string]$CountryMatch = 'title',
  [int]$AgeHours = 6,
  [string]$Source = 'Test Desk'
) {
  return [pscustomobject]@{
    title = $Title
    summary = $Summary
    tier = $Tier
    countryScore = $CountryScore
    countryMatch = $CountryMatch
    published = (Get-Date).ToUniversalTime().AddHours(-$AgeHours)
    source = $Source
    url = 'https://example.com/' + [Uri]::EscapeDataString($Title.Substring(0, [Math]::Min(20, $Title.Length)))
  }
}

Write-Host '[ranking-test] country relevance' -ForegroundColor Cyan
$nigerBad = Get-CountryRelevance `
  'Inflation concerns as Nigeria election starts' `
  'Campaigning in Nigeria begins' `
  @('Niger','Niamey','Nigerien') 'regional' $true @('Nigeria')
Assert-Desk 'Niger does not match Nigeria' $nigerBad.HardReject

$nigerGood = Get-CountryRelevance `
  'Niger approves a new refinery' `
  'Niamey approved the project on Thursday' `
  @('Niger','Niamey','Nigerien') 'regional' $true @('Nigeria')
Assert-Desk 'explicit Niger story is admitted' (-not $nigerGood.HardReject)

$cameroonOnNigeriaDesk = Get-CountryRelevance `
  'Cameroon president returns home' `
  'The leader returned after a long absence' `
  @('Nigeria','Nigerian','Abuja','Lagos') '' $false @('Cameroon')
Assert-Desk 'domestic feed cannot import a named foreign-country story' $cameroonOnNigeriaDesk.HardReject

$equatorial = Get-CountryRelevance `
  'Equatorial Guinea opens new hospital' `
  'Malabo commissioned the facility' `
  @('Equatorial Guinea','Malabo','Equatoguinean') 'regional' $true @('Guinea')
Assert-Desk 'longest country phrase wins overlapping names' (-not $equatorial.HardReject)

$franceOnSenegalDesk = Get-CountryRelevance `
  'France: Saint-Denis mayor faces financial investigation' `
  'French prosecutors opened the inquiry on Monday' `
  @('Senegal','Senegalese','Dakar') '' $false @()
Assert-Desk 'external story is marked for corroboration on a domestic feed' `
  (-not $franceOnSenegalDesk.HardReject -and $franceOnSenegalDesk.Match -eq 'external')
Assert-Desk 'single-source external story fails the country-link gate' `
  (-not (Test-NewsCountryLink $franceOnSenegalDesk.Match 1))
Assert-Desk 'corroborated external story can serve the diaspora lens' `
  (Test-NewsCountryLink $franceOnSenegalDesk.Match 2)

# The 28 Oct 2026 edition: Cabo Verde's lead was a Spanish train crash, carried by two
# Cabo Verdean sites that never mentioned Cabo Verde. Two outlets are not a country link.
$caboVerdeTerms = @('Cabo Verde','Cape Verde','Cape Verdean','Cabo-verdiano','Praia','Mindelo')
$spainTrains = @(
  [pscustomobject]@{ title = 'Two trains collide in Spain'; summary = 'Dozens were hurt when two commuter trains collided near Barcelona on Monday.' },
  [pscustomobject]@{ title = 'Spain train crash injures dozens'; summary = 'Spanish rail operator Renfe said an inquiry had opened.' }
)
$spainTrainsMatch = (Get-CountryRelevance $spainTrains[0].title $spainTrains[0].summary $caboVerdeTerms '' $false @()).Match
Assert-Desk 'a Spanish train crash on a Cabo Verde feed is external' ($spainTrainsMatch -eq 'external')
Assert-Desk 'two outlets that never name the country do not pass the gate' `
  (-not (Test-NewsCountryLink $spainTrainsMatch 2 (Test-NewsClusterNamesCountry $spainTrains $caboVerdeTerms)))
$spainWithCaboVerdeans = @($spainTrains[0], [pscustomobject]@{ title = 'Spain train crash injures dozens'; summary = 'Renfe said an inquiry had opened. Three Cape Verdean workers were among the injured.' })
Assert-Desk 'the same crash passes when an outlet reports the Cabo Verdeans hurt in it' `
  (Test-NewsCountryLink $spainTrainsMatch 2 (Test-NewsClusterNamesCountry $spainWithCaboVerdeans $caboVerdeTerms))

# The 29 Oct 2026 desk runs: the desk passes a cluster's Generic.List[object], which the
# old [object[]] parameter could not bind on PowerShell 7.4 ("Argument types do not match").
$clusterList = New-Object System.Collections.Generic.List[object]
foreach ($m in $spainWithCaboVerdeans) { $clusterList.Add($m) }
$listCluster = [pscustomobject]@{ members = $clusterList }
Assert-Desk 'a cluster passed as the desk passes it (a Generic.List) is checked, not a crash' `
  (Test-NewsClusterNamesCountry $listCluster.members $caboVerdeTerms)
$trainList = New-Object System.Collections.Generic.List[object]
foreach ($m in $spainTrains) { $trainList.Add($m) }
Assert-Desk 'and a Generic.List that never names the country still fails' `
  (-not (Test-NewsClusterNamesCountry ([pscustomobject]@{ members = $trainList }).members $caboVerdeTerms))

# The 22 Oct 2026 edition: club football on the Burundi desk, Lisbon on Namibia's.
$footballOnBurundiDesk = Get-CountryRelevance `
  'Paris Saint-Germain beat Barcelona in a five-goal thriller' `
  'The French champions came from behind in the second half' `
  @('Burundi','Burundian','Bujumbura','Gitega') '' $false @()
Assert-Desk 'European club football on a domestic feed is external, not domestic' ($footballOnBurundiDesk.Match -eq 'external')
Assert-Desk 'and a single outlet cannot carry it past the country-link gate' (-not (Test-NewsCountryLink $footballOnBurundiDesk.Match 1))
$lisbonOnNamibiaDesk = Get-CountryRelevance `
  'Lisbon tram derailment kills 15' `
  'Portuguese authorities opened an inquiry' `
  @('Namibia','Namibian','Windhoek') '' $false @()
Assert-Desk 'a Lisbon story on a Namibian feed is external' ($lisbonOnNamibiaDesk.Match -eq 'external')
$namibiaInLisbon = Get-CountryRelevance `
  'Namibia signs green hydrogen deal in Lisbon' `
  'The agreement was signed on Monday' `
  @('Namibia','Namibian','Windhoek') '' $false @()
Assert-Desk 'a Namibian story set in Lisbon stays Namibian' ($namibiaInLisbon.Match -eq 'title' -and -not $namibiaInLisbon.HardReject)
# The 30 Oct 2026 edition: English club football on the Ghana desk, naming no country.
$ghanaTerms = @('Ghana','Ghanaian','Accra','Kumasi')
$manUnitedOnGhanaDesk = Get-CountryRelevance `
  'Carrick keeps Fernandes as Manchester United captain' `
  'The interim manager confirmed the Portuguese midfielder keeps the armband' `
  $ghanaTerms '' $false @()
Assert-Desk 'European club football that names no country is external' ($manUnitedOnGhanaDesk.Match -eq 'external')
Assert-Desk 'and two outlets that never name Ghana do not carry it' `
  (-not (Test-NewsCountryLink $manUnitedOnGhanaDesk.Match 2 $false))
$kudus = Get-CountryRelevance 'Ghana''s Kudus scores twice for West Ham' 'The Black Stars forward scored on Saturday' $ghanaTerms '' $false @()
Assert-Desk 'a Ghanaian player at a European club stays Ghana news' ($kudus.Match -eq 'title' -and -not $kudus.HardReject)
# Also 30 Oct: a meeting in Addis Ababa, reported by a Somali station, on the Somalia desk.
$repoRoot = Split-Path $PSScriptRoot -Parent
$soPlaces = @(Get-ForeignCapitalTerms $repoRoot 'so')
$soTerms = @('Somalia', 'Mogadishu')
Assert-Desk 'the capitals list covers the continent and leaves out the desk''s own' ($soPlaces.Count -ge 50 -and $soPlaces -contains 'Addis Ababa' -and $soPlaces -notcontains 'Mogadishu')
$addis = Get-CountryRelevance 'African journalists adopt AI and decent work plan' `
  'The plan was finalised in Addis Ababa on Saturday by the Federation of African Journalists.' $soTerms '' $false @() $soPlaces
Assert-Desk 'a meeting set only in another African capital is external' ($addis.Match -eq 'external')
$juba = Get-CountryRelevance 'Floods displace families along the Juba river' 'Hundreds of households moved to higher ground near Kismayo.' $soTerms '' $false @() $soPlaces
Assert-Desk 'Juba on the Somalia desk is the river, not South Sudan''s capital' ($juba.Match -eq 'domestic')
$mogadishu = Get-CountryRelevance 'Mogadishu delegation flies to Nairobi for talks' 'Officials will meet regional envoys on Monday.' $soTerms '' $false @() $soPlaces
Assert-Desk 'naming the desk''s own capital keeps a story home whatever else it names' ($mogadishu.Match -eq 'title')
$keTerms = @('Kenya', 'Kenyan', 'Nairobi')
# 27 Dec 2026: Lesotho's Sunday Express carries South African town news.
$lsPlaces = @(Get-ForeignCapitalTerms $repoRoot 'ls')
$fire = Get-CountryRelevance 'Du Noon fire leaves families displaced as Cape Town teams assess needs' 'Emergency teams in Cape Town were assessing the impact of the fire.' @('Lesotho', 'Basotho') '' $false @('South Africa') $lsPlaces
Assert-Desk 'a Cape Town fire in a Lesotho paper is not Lesotho news' ($fire.Match -eq 'external' -and $fire.Score -lt 0) $fire.Match
Assert-Desk 'and Cape Town is home on the South African desk' (@(Get-ForeignCapitalTerms $repoRoot 'za') -notcontains 'Cape Town')
$lake = Get-CountryRelevance 'Lake Victoria fishermen count losses after storm' 'Boats were damaged at Dunga beach on Sunday.' $keTerms '' $false @() @(Get-ForeignCapitalTerms $repoRoot 'ke')
Assert-Desk 'Lake Victoria does not make a Kenyan story foreign' ($lake.Match -eq 'domestic')

# The 4 Nov 2026 edition: Folha 8's Ebola count for DR Congo ran as Angola's news and a
# Sidwaya piece on Algerian troops for Niger as Burkina Faso's.
$registry = [IO.File]::ReadAllText((Join-Path $repoRoot 'data\sources.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
$desk = @{}
foreach ($cc in 'ao','bf','ke','ng','gw','sn','tn','so','sd','cd') { $desk[$cc] = Get-NewsDeskTerms $registry $cc $repoRoot }
function Get-DeskRelevance([string]$Code, [string]$Title, [string]$Summary) {
  return Get-CountryRelevance $Title $Summary $desk[$Code].Own '' $false $desk[$Code].Foreign $desk[$Code].Places
}
Assert-Desk 'a Portuguese headline about "RDCongo" is foreign on the Angola desk' `
  (Get-DeskRelevance 'ao' 'MAIS DE 5.100 MORTOS E 10.500 INFECTADOS COM EBOLA NA RDCONGO' 'O Instituto Nacional de Saude Publica').HardReject
Assert-Desk 'a French lede about Algeria is foreign on the Burkina Faso desk' `
  (Get-DeskRelevance 'bf' 'Un exemple de cooperation' "L'Algerie va deployer des troupes au Niger pour soutenir son voisin").HardReject
Assert-Desk 'two countries side by side: the desk''s own is still named' `
  ((Get-DeskRelevance 'ke' 'Kenya and Tanzania sign border trade deal' 'Officials met on Tuesday').Match -eq 'title')
Assert-Desk '"Niger State" is Nigerian, not Niger' `
  ((Get-DeskRelevance 'ng' 'Niger State governor opens new hospital' 'The facility in Minna has 200 beds').Match -eq 'title')
Assert-Desk '"Guinee-Bissau" is home on the Guinea-Bissau desk, not Guinea' `
  ((Get-DeskRelevance 'gw' 'La Guinee-Bissau adopte son budget' 'Les deputes ont vote mardi').Match -eq 'title')
Assert-Desk '"Tchad" is a foreign name on the Sudan desk' `
  (Get-DeskRelevance 'sd' 'Le Tchad ferme sa frontiere' 'Les autorites ont annonce mardi').HardReject
Assert-Desk '"Gulf of Guinea" names no country' `
  ((Get-DeskRelevance 'ng' 'Navy steps up patrols in the Gulf of Guinea' 'Pirates attacked two tankers last week').Match -ne 'foreign')

Write-Host '[ranking-test] written story place' -ForegroundColor Cyan
function New-PlaceStory([string]$Headline, [string]$Dek, [string]$Opening) {
  return [pscustomobject]@{ headline = $Headline; dek = $Dek; paragraphs = @($Opening, 'More detail followed.') }
}
Assert-Desk 'the Ebola count for DR Congo is not Angola''s story' `
  ([bool](Get-StoryPlaceIssue (New-PlaceStory 'Ebola kills 5,103 in DR Congo' "The Democratic Republic of Congo's health ministry reports 10,467 total cases." 'The Democratic Republic of Congo''s National Institute of Public Health confirmed 5,103 deaths.') $desk['ao']))
Assert-Desk 'Algeria''s troops for Niger are not Burkina Faso''s story' `
  ([bool](Get-StoryPlaceIssue (New-PlaceStory 'Algeria sends troops to Niger' 'Algeria formalised military support for Niger on October 21.' 'Algeria will send troops to Niger to support its neighbour against armed groups.') $desk['bf']))
Assert-Desk 'a story naming the desk''s country in its opening stays' `
  (-not (Get-StoryPlaceIssue (New-PlaceStory 'Algeria sends troops to Niger' 'Algeria formalised military support.' 'Burkina Faso welcomed the deployment, which Algeria says will help Niger.') $desk['bf']))
Assert-Desk 'a Kenyan town is home: Mombasa' `
  (-not (Get-StoryPlaceIssue (New-PlaceStory 'US Navy destroyer arrives in Mombasa after Iran operation' 'The USS Ross made a scheduled port visit.' 'The destroyer arrived in Mombasa on Saturday.') $desk['ke']))
Assert-Desk 'Indian hemp is not India' `
  (-not (Get-StoryPlaceIssue (New-PlaceStory 'Louga police seize 7 kg of cannabis' 'Officers seized Indian hemp in Moukh Moukh.' 'The Louga regional drug brigade arrested two people.') $desk['sn']))
Assert-Desk 'the CAF Champions League is not European football' `
  (-not (Get-StoryPlaceIssue (New-PlaceStory 'Club Africain leads TP Mazembe 1-0 at half-time' 'The CAF Champions League tie is in Rades.' 'Club Africain scored before the break.') $desk['tn']))
Assert-Desk '"Somali" is home on the Somalia desk' `
  (-not (Get-StoryPlaceIssue (New-PlaceStory 'Somali official survives alleged Turkish drone strike' 'The official was travelling near Afgoye.' 'A Somali official survived the strike on Tuesday.') $desk['so']))
Assert-Desk 'European club football on the Senegal desk goes' `
  ([bool](Get-StoryPlaceIssue (New-PlaceStory 'Mbappe double gives Real Madrid victory over Barcelona' 'La Liga leaders extend their run.' 'Kylian Mbappe scored twice on Sunday.') $desk['sn']))
Assert-Desk 'a story that names no place at all stays' `
  (-not (Get-StoryPlaceIssue (New-PlaceStory 'Teachers strike over unpaid allowances' 'Unions say arrears date back to March.' 'Teachers stayed home on Monday.') $desk['ke']))

Write-Host '[ranking-test] event identity' -ForegroundColor Cyan
$ignore = @('Togo','Togolese','Lome')
$leftTitle = Get-NewsSignature 'Arrestation de deux journalistes francais au Togo' $ignore
$leftEvent = Get-NewsSignature 'Deux journalistes francais sont arretes et detenus pendant leur tournage' $ignore
$rightTitle = Get-NewsSignature 'Togo charges two French journalists over incorrect documents' $ignore
$rightEvent = Get-NewsSignature 'Rights groups seek the release of the detained journalists' $ignore
Assert-Desk 'cross-language journalist detention is one event' `
  (Test-SameNewsEvent $leftTitle $leftEvent $rightTitle $rightEvent)

$debtTitle = Get-NewsSignature 'Togo domestic debt reaches 2.2 trillion CFA francs' $ignore
$debtEvent = Get-NewsSignature 'Private companies wait for government arrears to be paid' $ignore
Assert-Desk 'unrelated debt and detention stories remain separate' `
  (-not (Test-SameNewsEvent $leftTitle $leftEvent $debtTitle $debtEvent))

# 25 and 27 Oct 2026: a headline with the word "count" crashed the desk - on a hashtable
# keyed by words, .Count returned that key's value. "keys" would shadow .Keys the same way.
$countTitle = Get-NewsSignature 'Vote count resumes as keys to ballot boxes are found' @()
$countEvent = Get-NewsSignature 'Officials say the count will finish on Friday' @()
$countOk = $true
try { [void](Test-SameNewsEvent $countTitle $countEvent $leftTitle $leftEvent); [void](Get-NewsSimilarity $countTitle $countTitle) } catch { $countOk = $false }
Assert-Desk 'a headline containing "count" or "keys" does not crash event matching' $countOk
Assert-Desk 'and the same headline still matches itself' ((Get-NewsSimilarity $countTitle $countTitle).Containment -eq 1)

Write-Host '[ranking-test] evidence and impact' -ForegroundColor Cyan
Assert-Desk 'calendar date is not a substantive figure' `
  (-not (Test-SubstantiveFigure 'Conference opens' 'Asmara, 20 August 2026 - delegates met today.'))
Assert-Desk 'currency amount is a substantive figure' `
  (Test-SubstantiveFigure 'Bank raises $500 million' 'The deal closed on 20 August 2026.')

Assert-Desk 'op-ed is rejected before scoring' `
  ((Get-NewsEditorialRejectReason 'Op-Ed | Ethiopia scholarship scheme' 'A columnist argues for expansion.') -ne '')
Assert-Desk 'roundup package is rejected before scoring' `
  ((Get-NewsEditorialRejectReason 'THE WEEKEND WRAP: politics, AI and sport' 'This edition covers three stories.') -ne '')
Assert-Desk 'political insult clickbait is rejected before scoring' `
  ((Get-NewsEditorialRejectReason 'Minister takes fresh swipe and calls rival a fool' 'Mourners laughed at the remarks.') -ne '')
Assert-Desk 'a picture roundup is rejected before scoring' `
  ((Get-NewsEditorialRejectReason 'Matlala at Madlanga commission and more' 'Diwali and the inquiry.' 'https://www.citizen.co.za/multimedia/24-hours-in-pictures-diwali-celebrations-matlala-at-madlanga-commission-and-more/') -ne '')
Assert-Desk 'a report with photos in its slug is not a gallery' `
  ((Get-NewsEditorialRejectReason 'Chapo launches agricultural campaign' 'The president launched PROSPERA.' 'https://clubofmozambique.com/news/mozambique-chapo-launches-2026-27-agricultural-campaign-and-prospera-initiative-photos/') -eq '')
Assert-Desk 'material refinery event survives editorial rejection' `
  ((Get-NewsEditorialRejectReason 'Niger approves $1.9 billion refinery' 'The project adds processing capacity.') -eq '')
Assert-Desk 'listicle is rejected before scoring' `
  ((Get-NewsEditorialRejectReason '5 neighborhoods where house rent is affordable' 'A guide to local rents.') -ne '')
Assert-Desk 'ceremonial appeal is rejected before scoring' `
  ((Get-NewsEditorialRejectReason 'Governor urges citizens to embrace peace and patience' 'The message marked a holiday.') -ne '')
Assert-Desk 'personality quote is rejected before scoring' `
  ((Get-NewsEditorialRejectReason "Gachagua to Duale: You don't own pastoralists" 'The politicians traded remarks.') -ne '')
# Notices, weather, parties and signed columns in the papers' own languages (28 Dec 2026).
foreach ($n in @(
  'Emploi : Un cabinet recrute cinq cadres pour un groupe de soci\u00e9t\u00e9s \u00e0 Ouagadougou',
  'Avis d\u2019Appel d\u2019Offres : Travaux de r\u00e9paration des bureaux et r\u00e9sidences du projet \u00e0 Bafata et \u00e0 Bissau',
  'NECROLOGIE \u2013 Les Forces arm\u00e9es malgaches rendent hommage \u00e0 l\u2019initiateur de la Journ\u00e9e des officiers',
  'M\u00e9t\u00e9o Alg\u00e9rie : mer dangereuse et pluies attendues dans plusieurs wilayas ce dimanche et lundi',
  'No\u00ebl des enfants : Plus de 1 000 tout-petits ont c\u00e9l\u00e9br\u00e9 la f\u00eate dans la joie \u00e0 D\u00e9dougou',
  'C\u00f4te d\u2019Ivoire-AIP/ Plus de 1 000 cadeaux de No\u00ebl offerts aux enfants de Bi\u00e9lou',
  'Le football djiboutien, une passion vivante \u2013 Par Frank Simon, consultant RFI, Canal+',
  'Tribune : la jeunesse attend des actes',
  'Opini\u00e3o: o pa\u00eds que queremos',
  '\u0625\u0639\u0644\u0627\u0646 \u0645\u0646\u0627\u0642\u0635\u0629 \u0644\u0635\u064a\u0627\u0646\u0629 \u0627\u0644\u0637\u0631\u0642')) {
  $n = [regex]::Unescape($n)
  Assert-Desk ("not news: " + $n.Substring(0, [Math]::Min(48, $n.Length))) ((Get-NewsEditorialRejectReason $n '') -ne '')
}
foreach ($n in @(
  'M\u00e9t\u00e9o : le cyclone Grace fait 12 morts \u00e0 Toamasina',
  'L\u2019Etat recrute 5 000 enseignants pour la rentr\u00e9e 2027',
  'Centrafrique : \u00e0 Zawa, les policiers tirent en l\u2019air et interrompent les festivit\u00e9s de No\u00ebl des enfants',
  '\u201cBoas festas\u201d - Crian\u00e7as a pedir nas ruas da Praia levantam preocupa\u00e7\u00f5es sobre a sua seguran\u00e7a',
  'Effondrement d\u2019une tribune au stade de Conakry : neuf morts',
  'Attaque \u2013 Par ailleurs, l\u2019arm\u00e9e confirme 56 morts',
  'Bangui : la chronique d\u2019une crise annonc\u00e9e \u00e0 l\u2019h\u00f4pital',
  'Le minist\u00e8re annule un appel d\u2019offres de 40 milliards pour le port de Lom\u00e9',
  'Le Ghana lance un appel d\u2019offres international pour le port de Tema',
  '\u0627\u0644\u062d\u0643\u0648\u0645\u0629 \u062a\u0644\u063a\u064a \u0645\u0646\u0627\u0642\u0635\u0629 \u0627\u0644\u0645\u064a\u0646\u0627\u0621',
  'Bamako : la municipalit\u00e9 distribue de l\u2019eau apr\u00e8s la p\u00e9nurie')) {
  $n = [regex]::Unescape($n)
  Assert-Desk ("still news: " + $n.Substring(0, [Math]::Min(48, $n.Length))) ((Get-NewsEditorialRejectReason $n '') -eq '')
}
# The papers' look back at the year, in their own titles of 22 to 29 December 2026.
$yearEnd = [datetime]'2026-12-29'
foreach ($n in @(
  'Les Tchadiens qui ont fait 2026 : Succ\u00e8s Masra, l\u2019homme que la prison n\u2019a pas effac\u00e9',
  'How deadly floods, landslides and El Ni\u00f1o warnings tested Kenya''s disaster preparedness in 2026',
  'Sierra Leone 2026 \u2013 the year that tested the nation',
  '2026: Lessons Malawi cannot ignore',
  'Somalia: Year in Review 2026',
  'Person of the Year 2026: Hassan Sheikh Mohamud',
  '[R\u00e9trospective 2026] Entre r\u00e9formes, recomposition politique et s\u00e9cheresse',
  'Burkina Faso : Dix faits qui ont marqu\u00e9 le secteur de la sant\u00e9 en 2026',
  'Burkina Faso : Les dix visages du sport en 2026',
  'MADAGASCAR \u2013 2026, une ann\u00e9e de transition sous haute tension politique',
  'The year of arrests, detention and exile',
  '2026 mwaka wa misukosuko ya siasa, hukumu, majanga',
  '\u062d\u0635\u0627\u062f 2026 | \u0643\u0645 \u064a\u0646\u0641\u0642 \u0627\u0644\u0645\u0648\u0631\u064a\u062a\u0627\u0646\u064a\u0648\u0646')) {
  $n = [regex]::Unescape($n)
  Assert-Desk ("look back: " + $n.Substring(0, [Math]::Min(48, $n.Length))) (Test-NewsYearReview $n $yearEnd)
}
foreach ($n in @(
  'Morocco''s DGSN process nearly 790,000 criminal cases in 2026 with a 94.5% clearance rate',
  'Zimbabwe closes 2026 with inflation in single digits',
  'Truecaller blocks 48.9 billion spam calls in Nigeria in 2026',
  'Angola registou uma m\u00e9dia de quatro acidentes de trabalho por dia em 2026',
  'Cruz Vermelha de Cabo Verde faz balan\u00e7o positivo de 2026, apesar dos desafios financeiros e clim\u00e1ticos',
  'GSPM : 1 377 morts en 11 mois, un bilan en hausse avant les f\u00eates',
  'Salaam Somali Bank Named 2026 Bank of the Year for Financial Inclusion',
  '2027: INEC chairman says the election date will not move',
  '2026-2027 budget: lawmakers cut fuel subsidy',
  'Centenaire du rappel \u00e0 Dieu Cheikh Ahmadou Bamba (1927-2027) : une ann\u00e9e de comm\u00e9moration',
  'Aux Comores, la menace d''une ann\u00e9e blanche plane toujours sur l''universit\u00e9 publique',
  'Man jailed for a year in Lusaka over stolen cable')) {
  $n = [regex]::Unescape($n)
  Assert-Desk ("not a look back: " + $n.Substring(0, [Math]::Min(44, $n.Length))) (-not (Test-NewsYearReview $n $yearEnd))
}
Assert-Desk 'the look-back rule sleeps from February to November' (-not (Test-NewsYearReview 'Somalia: Year in Review 2026' ([datetime]'2026-07-01')))
Assert-Desk 'in January it is the year just ended' ((Test-NewsYearReview '2026: Lessons Malawi cannot ignore' ([datetime]'2027-01-05')) -and -not (Test-NewsYearReview '2027: INEC chairman speaks' ([datetime]'2027-01-05')))
$staleCompetitionYear = (Get-Date).Year - 3
Assert-Desk 'stale competition year is rejected before scoring' `
  ((Get-NewsEditorialRejectReason "AFCON qualifiers ${staleCompetitionYear}: Senegal learns its opponent" 'The draw was republished.') -ne '')
Assert-Desk 'crash headline is classified as news' `
  ((Get-NewsTopicHint 'Two dead, 17 injured in microbus rollover' '') -eq 'News')
Assert-Desk 'mayoral headline is classified as politics' `
  ((Get-NewsTopicHint 'ANC names Johannesburg mayoral candidate' '') -eq 'Politics')
Assert-Desk 'aluminium project is classified as business' `
  ((Get-NewsTopicHint 'Egypt secures $2 billion aluminium plant' '') -eq 'Business')
Assert-Desk 'Mawlid aliases collapse into one event family' `
  (Test-SameNewsEvent (Get-NewsSignature 'Kaolack Gamou preparations begin' @()) (Get-NewsSignature 'Kaolack Gamou preparations begin' @()) `
                      (Get-NewsSignature 'Mawlid pilgrims travel to Tivaouane' @()) (Get-NewsSignature 'Mawlid pilgrims travel to Tivaouane' @()))

$now = (Get-Date).ToUniversalTime()
$hard = New-TestItem 'Niger approves $1.9 billion refinery project' 'The investment will add fuel-processing capacity and construction jobs.' 1
$filler = New-TestItem 'Opinion: minister gives keynote address at annual conference' 'The speech reviewed government priorities for the year.' 1
$hardScore = Get-EditorialScore $hard 2 $now
$fillerScore = Get-EditorialScore $filler 1 $now
Assert-Desk 'corroborated material event outranks ceremonial opinion' ($hardScore.Score -gt ($fillerScore.Score + 8))

# 18 Nov 2026: the Wall Street Journal balance. Routine crime and crash reports are
# marked down; war, disaster and harm with a policy or economic consequence are not.
$crash = Get-EditorialScore (New-TestItem 'Truck crash in Windhoek kills passenger after brake failure' 'Police said the driver survived and the passenger died at the scene.' 1) 1 $now
$budget = Get-EditorialScore (New-TestItem 'Namibia raises fuel levy by 50 cents a litre' 'The finance ministry said the levy funds road maintenance from next month.' 1) 1 $now
Assert-Desk 'a routine crash is marked down as a casualty report' ($crash.Reasons -contains 'routine crime or casualty report')
Assert-Desk 'a fuel levy outranks a road crash from the same outlet' ($budget.Score -gt $crash.Score)
$war = Get-EditorialScore (New-TestItem 'Ethiopia and Eritrea trade drone strikes in border war' 'Both armies reported attacks near Badme.' 1) 1 $now
Assert-Desk 'an attack in a war is not marked down' (-not ($war.Reasons -contains 'routine crime or casualty report'))
$roads = Get-EditorialScore (New-TestItem 'Eswatini sets 2030 goal to halve road deaths' 'The transport ministry published the target with new speed rules.' 1) 1 $now
Assert-Desk 'a road-safety target is policy, not a casualty report' (-not ($roads.Reasons -contains 'routine crime or casualty report'))
$mine = Get-EditorialScore (New-TestItem 'Gunmen attack Kibali gold mine convoy' 'The mining company suspended shipments after the attack.' 1) 1 $now
Assert-Desk 'an attack that stops a mine is business news, not routine crime' (-not ($mine.Reasons -contains 'routine crime or casualty report'))

$actionStory = New-TestItem 'Transit agency mobilises 300 buses for pilgrims' 'The service will run more than 500 trips during the festival.' 2
$quoteStory = New-TestItem 'Official says the country must change its paradigm' 'The official spoke during the same festival.' 2
Assert-Desk 'material action outranks an unsupported quote package' `
  ((Get-EditorialScore $actionStory 2 $now).Score -gt (Get-EditorialScore $quoteStory 2 $now).Score)

$thinEvidence = New-TestItem 'Transit authority changes regional bus routes' 'Routes changed today.' 2
$fullEvidence = New-TestItem 'Transit authority changes regional rail routes' ('The authority published a detailed operating plan for commuters, stations, fares, replacement buses, accessibility, and the dates when each regional service changes. ' * 3) 2
Assert-Desk 'writeable source evidence outranks a thin equivalent' `
  ((Get-EditorialScore $fullEvidence 1 $now).Score -gt (Get-EditorialScore $thinEvidence 1 $now).Score)

$edition = New-TestItem 'Eritrea Haddas 20 August 2026' 'Eritrea Haddas 20 August 2026' 1
$editionScore = Get-EditorialScore $edition 1 $now
Assert-Desk 'edition label falls below assignment floor' ($editionScore.Score -lt 6)

Write-Host '[ranking-test] final assignment order' -ForegroundColor Cyan
function New-SelectionItem([string]$Title, [double]$Score, [string]$Source, [string]$Topic) {
  $signature = Get-NewsSignature $Title @()
  return [pscustomobject]@{
    title = $Title
    url = 'https://example.com/' + [Uri]::EscapeDataString($Title)
    score = $Score
    source = $Source
    topicHint = $Topic
    _titleSig = $signature
    _eventSig = $signature
  }
}
$selection = Select-NewsCandidates @(
  (New-SelectionItem 'Alpha cabinet budget approved' 15 'Outlet A' 'Politics'),
  (New-SelectionItem 'Beta factory financing closes' 14 'Outlet A' 'Business'),
  (New-SelectionItem 'Gamma clinic vaccination opens' 10 'Outlet B' 'Health'),
  (New-SelectionItem 'Delta university intake expands' 13 'Outlet A' 'Education')
) 4 2
Assert-Desk 'relaxed-pass candidate is re-sorted by final selection score' `
  ($selection[2].title -eq 'Delta university intake expands' -and $selection[3].title -eq 'Gamma clinic vaccination opens')

$writeable = Select-NewsWriteableCandidates @(
  [pscustomobject]@{ title='Thin high score'; evidenceWords=12; selectionScore=20; score=20 },
  [pscustomobject]@{ title='Ready middle score'; evidenceWords=80; selectionScore=14; score=14 },
  [pscustomobject]@{ title='Ready lower score'; evidenceWords=55; selectionScore=12; score=12 }
) 2 45
Assert-Desk 'writeable candidates fill assignment slots before thin feeds' `
  ($writeable.Count -eq 2 -and $writeable[0].title -eq 'Ready middle score' -and $writeable[1].title -eq 'Ready lower score')

# Today's news only (27 Dec 2026). A short column used to be filled with stories two and
# three days old or printed the day before; the owner wants the day's own.
Write-Host '[ranking-test] today''s news only' -ForegroundColor Cyan
function New-AgedItem([string]$Title, $AgeHours, [double]$Score) { return [pscustomobject]@{ title = $Title; url = "https://example.mg/$Title"; ageHours = $AgeHours; score = $Score } }
function Get-DayChoice($Items, $Ran = @{}) {
  $list = New-Object System.Collections.Generic.List[object]
  foreach ($x in $Items) { $list.Add($x) }
  return Select-NewsForToday $list 36 72 $Ran 'mg'
}
function Get-Titles($Choice) { return (@($Choice.Items) | ForEach-Object { $_.title } | Sort-Object) -join ' ' }
$ran = @{ 'mg https://example.mg/police' = 'aaaa'; 'ke https://example.mg/vote' = 'bbbb' }
$day = Get-DayChoice @((New-AgedItem 'today' 5 8), (New-AgedItem 'vote' 41 12), (New-AgedItem 'police' 20 20)) $ran
Assert-Desk 'one new story: nothing older and nothing printed before is let in beside it' ($day.Limit -eq 0 -and (Get-Titles $day) -eq 'today' -and @($day.Spare).Count -eq 2)
$day = Get-DayChoice @((New-AgedItem 'a' 5 8), (New-AgedItem 'b' 35 8), (New-AgedItem 'c' $null 8), (New-AgedItem 'vote' 41 30)) $ran
Assert-Desk 'everything new from the last day and a half may run, and an item with no time' ($day.Limit -eq 0 -and (Get-Titles $day) -eq 'a b c')
$day = Get-DayChoice @((New-AgedItem 'police' 10 20), (New-AgedItem 'rice' 47 11), (New-AgedItem 'old' 90 18)) $ran
Assert-Desk 'nothing new at all: one story, unprinted and from the last days' ($day.Limit -eq 1 -and (Get-Titles $day) -eq 'rice' -and $day.Why)
$day = Get-DayChoice @((New-AgedItem 'police' 40 20), (New-AgedItem 'old' 90 9)) $ran
Assert-Desk 'only much older ones left: one story, one not printed before' ($day.Limit -eq 1 -and (Get-Titles $day) -eq 'old')
Assert-Desk 'the ones left out are kept in reserve' (@($day.Spare).Count -eq 1 -and $day.Spare[0].title -eq 'police')
$day = Get-DayChoice @((New-AgedItem 'police' 40 20)) $ran
Assert-Desk 'all of it printed before: the page still keeps one story' ($day.Limit -eq 1 -and (Get-Titles $day) -eq 'police')
$tagged = New-AgedItem 'police' 12 20
$tagged.url = 'https://a.example/police/?utm_source=rss'
$day = Get-DayChoice @((New-AgedItem 'today' 5 8), $tagged) @{ 'mg https://a.example/police/' = 'x' }
Assert-Desk 'a story that ran is known by its plain address' ((Get-Titles $day) -eq 'today')

# The second look of the day adds to a short page: it must know what is already on it.
Write-Host '[ranking-test] the second look' -ForegroundColor Cyan
$lyTerms = @('Libya', 'Libyan', 'Tripoli')
function New-SeenItem([string]$Title, [string]$Summary, [string]$Url) {
  return [pscustomobject]@{ title = $Title; url = $Url; _titleSig = (Get-NewsSignature $Title $lyTerms); _eventSig = (Get-NewsSignature ($Title + ' ' + $Summary) $lyTerms) }
}
$onPage = New-Object System.Collections.Generic.List[object]
$onPage.Add([pscustomobject]@{ links = @{ 'https://a.example/oil' = $true }; title = 'Libya''s National Oil Corporation signs refinery deal with Turkish builder'; text = 'Libya''s National Oil Corporation signs refinery deal with Turkish builder The contract covers a refinery at Ubari in the south.'; _titleSig = $null; _eventSig = $null })
Assert-Desk 'the same address is not new' (Test-NewsPrinted (New-SeenItem 'A new headline' 'Other words.' 'https://a.example/oil?utm_source=rss') $onPage $lyTerms)
Assert-Desk 'the same event from another outlet is not new' (Test-NewsPrinted (New-SeenItem 'National Oil Corporation signs Ubari refinery deal with Turkish builder' 'The refinery in the south will be built by a Turkish builder.' 'https://b.example/ubari') $onPage $lyTerms)
Assert-Desk 'another story is new' (-not (Test-NewsPrinted (New-SeenItem 'Central bank opens dollar sales to importers in Tripoli' 'Importers may buy at the official rate from Monday.' 'https://b.example/bank') $onPage $lyTerms))
Assert-Desk 'a country that printed nothing has nothing to repeat' (-not (Test-NewsPrinted (New-SeenItem 'Any' 'Thing.' 'https://b.example/x') $null $lyTerms))
$fakeState = [pscustomobject]@{
  dates = [pscustomobject]@{ ly = '2026-12-27T02:49:40+00:00'; bw = '2026-12-26T02:26:41+00:00' }
  byCountry = [pscustomobject]@{
    ly = @([pscustomobject]@{ articleId = 'zz-new-1'; published = '2026-12-26T15:00:00Z' }, [pscustomobject]@{ articleId = 'zz-old-1'; published = '2026-12-24T15:00:00Z' })
    bw = @([pscustomobject]@{ articleId = 'zz-new-2'; published = '2026-12-25T15:00:00Z' })
  }
}
$todayCount = Get-StoriesToday (Split-Path $PSScriptRoot -Parent) $fakeState ([datetime]::Parse('2026-12-27T14:00:00Z', [Globalization.CultureInfo]::InvariantCulture))
Assert-Desk 'only today''s stories count, not an old one or yesterday''s page' ($todayCount['ly'] -eq 1 -and $todayCount['bw'] -eq 0)

# Continent-wide newsrooms (data/wires.json), read for all 55 countries.
Write-Host '[ranking-test] continent-wide newsrooms' -ForegroundColor Cyan
$wireList = @(Get-NewsWires (Split-Path $PSScriptRoot -Parent))
Assert-Desk 'every wire has a name, a feed and a tier, and must name the country' ($wireList.Count -ge 20 -and -not @($wireList | Where-Object { -not $_.name -or $_.feed -notmatch '^https://' -or $_.tier -lt 1 -or $_.tier -gt 3 -or -not $_.requireMatch -or $_.scope -ne 'regional' }).Count)
Assert-Desk 'no wire is listed twice' (@($wireList.feed | Select-Object -Unique).Count -eq $wireList.Count -and @($wireList.name | Select-Object -Unique).Count -eq $wireList.Count)
$wireFeed = New-Object System.Collections.Generic.List[object]
$wireFeed.Add([pscustomobject]@{ title = 'Boko Haram attacks kill 56 in Chad'; summary = 'The army said the attack was near the Niger border.'; url = 'https://w.example/1' })
$wireFeed.Add([pscustomobject]@{ title = 'Equatorial Guinea signs gas deal with Chevron'; summary = 'The accord covers two fields.'; url = 'https://w.example/2' })
$picked = @(Select-NewsWireItems $wireFeed)
$gnPattern = Get-NewsNamePattern @('Guinea', 'Conakry')
$gqPattern = Get-NewsNamePattern @('Equatorial Guinea', 'Malabo')
Assert-Desk 'a wire story is offered to the countries it names' ($picked.Count -eq 2 -and @($picked | Where-Object { $_.names -match $gqPattern }).Count -eq 1 -and @($picked | Where-Object { $_.names -match (Get-NewsNamePattern @('Libya')) }).Count -eq 0)
Assert-Desk 'and the relevance check still has the last word (Guinea is not Equatorial Guinea)' (@($picked | Where-Object { $_.names -match $gnPattern }).Count -eq 1 -and (Get-CountryRelevance 'Equatorial Guinea signs gas deal with Chevron' '' @('Guinea', 'Conakry') 'regional' $true @('Equatorial Guinea')).HardReject)
Assert-Desk 'a country with no names matches nothing' (-not ('any text' -match (Get-NewsNamePattern @())))
$ranFor = Get-RecentLeadIds (Split-Path $PSScriptRoot -Parent)
Assert-Desk 'the last editions say what has run' ($ranFor.Count -gt 100)

# Commentary must not be laundered into the paper as reporting. The URL path is the
# tell: outlets file columns under a section of their own. The negative cases matter as
# much - "company-analysis-tools" is a business story, not an analysis column.
Write-Host 'Opinion and analysis paths'
$opinionCases = @(
  @{ url = 'https://www.dailymaverick.co.za/opinionista/2026-09-06-sacp-ideology/'; reject = $true  },
  @{ url = 'https://punchng.com/columnists/the-week-that-was/';                     reject = $true  },
  @{ url = 'https://example.com/news/analysis/2026/report';                         reject = $true  },
  @{ url = 'https://www.dailymaverick.co.za/article/2026-09-06-sacp-ideology/';      reject = $false },
  @{ url = 'https://example.com/business/company-analysis-tools';                   reject = $false },
  @{ url = 'https://nation.africa/kenya/news/maize-prices-rise-123';                reject = $false },
  # Gabon Actu's every address starts like this; none of its stories was read until 29 Dec 2026.
  @{ url = 'https://gabonactu.com/blog/2026/12/28/les-associations-de-consommateurs/'; reject = $false },
  @{ url = 'https://example.com/blog/why-i-left/';                                  reject = $true  },
  @{ url = 'https://example.com/blogs/economy/2026-report/';                        reject = $true  },
  @{ url = '';                                                                      reject = $false }
)
foreach ($case in $opinionCases) {
  $reason = Get-NewsEditorialRejectReason 'Neutral headline about a thing' 'A plain summary of what happened, with numbers.' $case.url
  $label = if ($case.url) { $case.url } else { '(no url)' }
  Assert-Desk "opinion path handled: $label" (([bool]$reason) -eq $case.reject)
}

# Copy somebody paid for is not news either, and the section in the address says so.
Write-Host 'Paid and partner sections'
$paidCases = @(
  @{ url = 'https://www.premiumtimesng.com/promoted/934755-youths-tech-professionals-rally-in-jigawa.html'; reject = $true  },
  @{ url = 'https://www.news24.com/brandstory/partner-content/huawei-pura-90s-series-20261214/';            reject = $true  },
  @{ url = 'https://mg.co.za/partner-content/2026-11-27-keeping-water-flowing/';                            reject = $true  },
  @{ url = 'https://times.co.sz/51002/advertorial/big-summer-wins-for-ngitsiplan-yesummer-winners/';        reject = $true  },
  @{ url = 'https://example.com/sponsored-content/a-bank-opens-a-branch';                                   reject = $true  },
  @{ url = 'https://punchng.com/promoters-risk-sanctions-over-misleading-concert-schedules-fccpc/';         reject = $false },
  @{ url = 'https://kapitalis.com/tunisie/promotion-deco-conseillers-ruraux-pour-lagritourisme-tunisien/';  reject = $false },
  @{ url = 'https://example.com/business/sponsored-bill-passes-second-reading/';                            reject = $false },
  @{ url = 'https://example.com/news/brand-new-bridge-opens/';                                              reject = $false }
)
foreach ($case in $paidCases) {
  $reason = Get-NewsEditorialRejectReason 'Neutral headline about a thing' 'A plain summary of what happened, with numbers.' $case.url
  Assert-Desk "paid section handled: $($case.url)" (([bool]$reason) -eq $case.reject)
}

# The section names in the feeds of 29 Dec 2026.
foreach ($s in @(
    @{ c = @('Opinion'); own = $true }, @{ c = @('Actualites', 'Libre Expression'); own = $true }, @{ c = @(('Opini' + [char]0xE3 + 'o')); own = $true },
    @{ c = @('OPINIONS & ANALYSES'); own = $true }, @{ c = @('Opinion and analysis', 'News'); own = $true }, @{ c = @('Articles and Opinions'); own = $true },
    @{ c = @('[Tribune]'); own = $true }, @{ c = @('Op-ed'); own = $true }, @{ c = @('Publi-Reportage'); own = $true }, @{ c = @('Columns'); own = $true },
    @{ c = @((-join @(0x627, 0x644, 0x631, 0x623, 0x64A | ForEach-Object { [char]$_ }))); own = $true },
    @{ c = @('Editorial'); own = $false }, @{ c = @('Religion'); own = $false }, @{ c = @('Press Release'); own = $false }, @{ c = @('Tribunal constitucional'); own = $false },
    @{ c = @('Public opinion poll'); own = $false }, @{ c = @('Economie', 'burkina'); own = $false }, @{ c = @(); own = $false }, @{ c = @(''); own = $false })) {
  Assert-Desk "section '$(@($s.c) -join ', ')' opinion: $($s.own)" ((Test-NewsOpinionSection $s.c) -eq $s.own)
}

# A cluster's extra outlets are cited under the story and read by the writer, so each
# must report the lead's event. Pairs from the 5 Nov 2026 feed.
Write-Host 'Corroborating sources'
function New-ClusterItem([string]$Title, [string]$Summary, [string[]]$Terms) {
  return [pscustomobject]@{ title = $Title; summary = $Summary
                            _titleSig = (Get-NewsSignature $Title $Terms)
                            _eventSig = (Get-NewsSignature ($Title + ' ' + $Summary) $Terms) }
}
$gn = @('Guinea', 'Guinee', 'Conakry')
$heat = New-ClusterItem 'Canicule persistante en Guinee: l''ANM annonce quinze jours de forte chaleur' 'L''Agence nationale de la meteorologie annonce une vague de chaleur sur l''ensemble du pays pendant quinze jours, avec des temperatures au-dessus des normales saisonnieres.' $gn
$ronaldo = New-ClusterItem 'Football : Cristiano Ronaldo annonce sa retraite internationale apres 23 ans avec le Portugal' 'Le capitaine portugais annonce la fin de sa carriere internationale. Il a dispute 226 matchs avec la selection nationale.' $gn
Assert-Desk 'a heatwave report does not cite a footballer''s retirement' (-not (Test-NewsCorroboration $heat $ronaldo))
$ma = @('Morocco', 'Maroc', 'Moroccan', 'Rabat')
$subsidy = New-ClusterItem 'Government announces MAD 400 million in transport subsidies, outlines purchasing power measures' 'The government will pay MAD 400 million to transport professionals to offset fuel costs, the spokesman said after the weekly council.' $ma
$subsidyFr = New-ClusterItem 'Soutien exceptionnel de 400 MDH aux professionnels du secteur de transport' 'Le gouvernement accorde un soutien de 400 MDH aux professionnels du transport face a la hausse des prix du carburant.' $ma
Assert-Desk 'the same subsidy in French corroborates (one title word and the figure)' (Test-NewsCorroboration $subsidy $subsidyFr)
$tax = New-ClusterItem 'Morocco''s income tax cuts: how much more will employees earn' 'The finance bill raises the income tax exemption threshold, and salaried workers will keep more of their pay from January.' $ma
$stadium = New-ClusterItem 'Le Raja et le Wydad devraient jouer au Grand Stade Hassan II avant le Mondial 2030' 'Les deux clubs casablancais pourraient disputer leurs matchs dans la nouvelle enceinte des son ouverture.' $ma
Assert-Desk 'an income tax story does not cite a stadium story' (-not (Test-NewsCorroboration $tax $stadium))
$cm = @('Cameroon', 'Cameroun', 'Yaounde')
$chevron = New-ClusterItem 'Energie : Yaounde et Malabo preparent la phase decisive avant les discussions avec Chevron' 'Le Cameroun et la Guinee equatoriale harmonisent leurs positions sur le developpement conjoint des champs gaziers Yoyo et Yolanda avant les negociations avec Chevron, operateur du projet transfrontalier.' $cm
$chevron2 = New-ClusterItem 'Yoyo-Yolanda : le Cameroun et la Guinee equatoriale s''accordent avant les negociations avec Chevron' 'Les deux pays ont harmonise leurs positions sur le developpement conjoint des champs gaziers Yoyo et Yolanda, avant les negociations avec Chevron, operateur du projet.' $cm
Assert-Desk 'the same gas talks under another headline corroborate (shared opening)' (Test-NewsCorroboration $chevron $chevron2)
$td = @('Chad', 'Tchad', 'NDjamena')
$budget = New-ClusterItem 'Le Conseil des ministres examine le projet de loi de finances 2027' 'Le gouvernement a adopte le budget de l''Etat pour l''exercice a venir.' $td
$festival = New-ClusterItem 'La 8e edition du festival Dary prevue du 19 decembre 2026 au 3 janvier 2027' 'Le festival des arts et de la culture reviendra dans la capitale.' $td
Assert-Desk 'a year in both titles is not a shared event' (-not (Test-NewsCorroboration $budget $festival))
$figures = Get-NewsFigureKeys 'Malawi lost K640 billion; pilgrims pay 3 630 000 FCFA; 5.103 deaths in 2026.'
Assert-Desk 'figures behind a currency letter and in grouped digits are read, years are not' ($figures.ContainsKey('640') -and $figures.ContainsKey('3630000') -and $figures.ContainsKey('5103') -and -not $figures.ContainsKey('2026'))

# 10 Nov 2026: items about other countries reached the writer (a Krakow march on a Kenyan
# feed, Melania Trump on Cabo Verde's) and were dropped there, after a call. The fetch
# now reads the article text and turns them away first.
Write-Host '[ranking-test] off-country items at fetch' -ForegroundColor Cyan
foreach ($cc in 'zw','ly') { $desk[$cc] = Get-NewsDeskTerms $registry $cc $repoRoot }
function New-PlaceItem([string]$Title, [string]$Summary, [string]$Evidence = '') {
  return [pscustomobject]@{ title = $Title; summary = $Summary; articleEvidence = $Evidence }
}
$krakow = Get-NewsItemPlaceIssue (New-PlaceItem 'Thousands march in Krakow over housing costs' 'Protesters in Poland''s second city demanded rent controls on Saturday.') $desk['ke']
Assert-Desk 'a Krakow march that never names Kenya is turned away' ($krakow -match 'Krakow|Poland' -and $krakow -match 'never Kenya')
$zesa = Get-NewsItemPlaceIssue (New-PlaceItem 'ZESA to bill mines in United States dollars' 'The power utility said large users will pay in United States dollars, with Chinese renminbi accepted for some imports.') $desk['zw']
Assert-Desk 'a currency is not a place: ZESA billing in dollars and renminbi is kept' (-not $zesa)
$libya = Get-NewsItemPlaceIssue (New-PlaceItem 'Delegation from Hungarian company visits port' 'The delegation met Libyan port officials to discuss a terminal.') $desk['ly']
Assert-Desk 'a foreign company visiting is kept when the article names the country' (-not $libya)
$late = Get-NewsItemPlaceIssue (New-PlaceItem 'County opens new fresh produce market' ('Traders moved into the new stalls on Monday. ' * 9) 'One supplier had driven in from Uganda.') $desk['ke']
Assert-Desk 'a foreign name deep in the article, not the opening, is kept' (-not $late)

# 27 Dec 2026: stories from small places, turned away because the desk did not know them.
Write-Host '[ranking-test] the desk knows its own towns' -ForegroundColor Cyan
foreach ($cc in 'mz','cv','gq','na','bw','mu','sc') { $desk[$cc] = Get-NewsDeskTerms $registry $cc $repoRoot }
$own = @(
  @('mz', 'Vendaval deixa mais de 400 familias sem tecto em Massingir', 'O mau tempo atingiu a provincia de Gaza na noite de sexta-feira.'),
  @('mz', 'Gaza esgota reservas e prepara-se para receber 36 mil turistas', 'As praias do Bilene e do Xai-Xai estao cheias.'),
  @('cv', 'Rua de Lisboa acolhe tres dias de festas', 'O centro do Mindelo recebe concertos ate domingo.'),
  @('gq', 'Obiang Nguema Mbasogo anuncia una contribucion de 100 millones', 'El dinero va a la Organizacion de Primeras Damas Africanas.'),
  @('na', 'German frigate docks at Walvis Bay', 'The ship stays until Tuesday.'),
  @('bw', 'Chinese firm wins Francistown road contract', 'Work starts in March.'),
  @('mu', 'Pointe-aux-Canonniers : la police retrouve la montre d''un delegue americain', 'Un suspect a ete arrete.')
)
foreach ($o in $own) {
  $why = Get-NewsItemPlaceIssue (New-PlaceItem $o[1] $o[2]) $desk[$o[0]]
  Assert-Desk ("{0} keeps: {1}" -f $o[0], $o[1]) (-not $why)
}
$away = @(
  @('mz', 'Kiev volta a ser atingida por misseis apos fim da tregua de natal', 'A capital da Ucrania foi atacada.'),
  @('na', 'Gaza civil defence says Israeli strikes kill 7, including young girl', 'The strikes hit a camp in the north of the Strip.'),
  @('mz', 'Ataques em Gaza matam sete pessoas', 'O exercito de Israel diz que visou combatentes.'),
  @('cv', 'China insta EUA a por fim as ameacas contra Cuba', 'Pequim pediu dialogo.'),
  @('bw', 'China earthquake kills at least 62', 'Freezing weather hampers the rescue.')
)
foreach ($o in $away) {
  $why = Get-NewsItemPlaceIssue (New-PlaceItem $o[1] $o[2]) $desk[$o[0]]
  Assert-Desk ("{0} still turns away: {1}" -f $o[0], $o[1]) ([bool]$why)
}
foreach ($cc in 'bi','ml') { $desk[$cc] = Get-NewsDeskTerms $registry $cc $repoRoot }
function Get-HomeMatch([string]$Code, [string]$Title, [string]$Scope = '') {
  return Get-CountryRelevance $Title '' $desk[$Code].Own $Scope $false $desk[$Code].Foreign $desk[$Code].Places $desk[$Code].Towns
}
Assert-Desk 'Congolese refugees in Cibitoke are Burundi''s news' (-not (Get-HomeMatch 'bi' 'Cibitoke : les refugies congolais confrontes a la faim').HardReject)
Assert-Desk 'the Office du Niger is Malian' (-not (Get-HomeMatch 'ml' 'Segou : l''Office du Niger vise 936 000 tonnes de riz paddy').HardReject)
Assert-Desk 'a neighbour alone is still abroad' ((Get-HomeMatch 'bi' 'Les refugies congolais confrontes a la faim').HardReject)
Assert-Desk 'a pan-African wire still has to name the country' ((Get-HomeMatch 'bi' 'Cibitoke : les refugies congolais confrontes a la faim' 'regional').HardReject)

# 27 Dec 2026: Comores Infos named only the South African bidder in its headline.
foreach ($cc in 'km','zw','ls') { $desk[$cc] = Get-NewsDeskTerms $registry $cc $repoRoot }
$chuTitle = 'CHU El-Maarouf : un groupe sud-africain se positionne pour la gestion du nouvel hopital'
$chuOpening = 'A l''approche de la mise en service du nouveau Centre hospitalier universitaire El-Maarouf, les autorites comoriennes multiplient les echanges.'
$chu = Get-DeskRelevance 'km' $chuTitle $chuOpening
Assert-Desk 'a home paper whose opening names home is read, whatever its headline names' (-not $chu.HardReject -and $chu.Match -eq 'lede' -and $chu.Score -lt 2.5) $chu.Reason
Assert-Desk 'the same words on a pan-African wire are still turned away' `
  (Get-CountryRelevance $chuTitle $chuOpening $desk['km'].Own 'regional' $false $desk['km'].Foreign $desk['km'].Places).HardReject
Assert-Desk 'a headline and an opening about a neighbour are still turned away' `
  (Get-DeskRelevance 'zw' 'Mozambique floods displace thousands' 'Rivers burst their banks in Mozambique on Friday, officials in Maputo said.').HardReject

Write-Host '[ranking-test] words a feed repeats before every story' -ForegroundColor Cyan
function New-Opening([string[]]$Texts) { return @($Texts | ForEach-Object { [pscustomobject]@{ title = 'x'; summary = $_ } }) }
$front = 'Mali Actu - maliactu.net - Mali Actualites, Les Actus et Informations sur le Mali '
$fed = New-Opening @("${front}Cameroun : neuf jeunes femmes perdent la vie avant un concert", "${front}Segou : la campagne de riz commence", "${front}Bamako : le prix du pain baisse", "${front}Kayes : une route rouverte", 'Un texte sans rien devant, qui dit tout de suite de quoi il parle, comme il se doit.')
Remove-RepeatedOpening $fed
Assert-Desk 'the repeated words go and the story stays' ($fed[0].summary -ceq 'Cameroun : neuf jeunes femmes perdent la vie avant un concert' -and $fed[3].summary -ceq 'Kayes : une route rouverte') $fed[0].summary
Assert-Desk 'a story without them is not touched' ($fed[4].summary -like 'Un texte sans rien*')
Assert-Desk 'Cameroon''s news on a Malian feed is foreign once the paper''s own name is off' ((Get-DeskRelevance 'ml' 'Cameroun : neuf jeunes femmes perdent la vie' $fed[0].summary).HardReject)
$three = New-Opening @("${front}Un", "${front}Deux", "${front}Trois")
Remove-RepeatedOpening $three
Assert-Desk 'three stories are too few to call it a habit' ($three[0].summary -like 'Mali Actu*')
$notice = New-Opening @(1..5 | ForEach-Object { "${front}Abonnez-vous pour lire la suite." })
Remove-RepeatedOpening $notice
Assert-Desk 'one notice on every story is left for the notice check' ($notice[0].summary -like '*Abonnez-vous*')
$datelines = New-Opening @('Maputo, 27 Dec (AIM) - At least 168 students in Cabo Delgado missed their exams this month.', 'Maputo, 27 Dec (AIM) - The government has approved a new port tariff for Nacala and Beira.', 'Maputo, 27 Dec (AIM) - Rivers in Zambezia are above the alert level after a week of rain.', 'Maputo, 27 Dec (AIM) - The central bank kept its policy rate where it was on Friday.')
Remove-RepeatedOpening $datelines
Assert-Desk 'a dateline is part of the story' ($datelines[1].summary -like 'Maputo, 27 Dec*')

Write-Host '[ranking-test] the same story counts the same in every language' -ForegroundColor Cyan
# 27 Dec 2026: "Penurie d'eau a Moroni" scored nothing for public importance.
function Get-LangScore([string]$Title, [string]$Summary) {
  return Get-EditorialScore ([pscustomobject]@{ title = $Title; summary = $Summary; countryScore = 4.0; countryMatch = 'title'; tier = 2; published = [datetime]::UtcNow.AddHours(-3) }) 1 ([datetime]::UtcNow)
}
$pairs = @(
  @('a strike in Togo', 'Teachers in Togo begin strike over wages', 'The unions said on Friday that schools in the capital will stay shut until the government pays the wages it owes for the year.',
    'Togo : les enseignants en gr\u00e8ve pour leurs salaires', 'Les syndicats ont dit vendredi que les \u00e9coles de la capitale resteront ferm\u00e9es tant que le gouvernement ne paie pas les salaires dus pour l''ann\u00e9e.'),
  @('floods in Mozambique', 'Floods in Mozambique cut electricity to the port', 'The government said that the floods left the port and the hospital without electricity for the third day in a row.',
    'Inunda\u00e7\u00f5es em Mo\u00e7ambique deixam porto sem electricidade', 'O governo disse que as inunda\u00e7\u00f5es deixaram os portos e o hospital sem electricidade pelo terceiro dia consecutivo, em toda a prov\u00edncia.'),
  @('a law in Equatorial Guinea', 'Parliament approves tax law', 'The parliament has approved the law that raises the tax on imports from January, in a vote on Friday.',
    'El parlamento aprueba la ley de impuestos', 'El parlamento ha aprobado la ley que sube los impuestos a las importaciones desde enero, en una votaci\u00f3n del viernes.')
)
foreach ($p in $pairs) {
  $en = Get-LangScore $p[1] $p[2]; $other = Get-LangScore ([regex]::Unescape($p[3])) ([regex]::Unescape($p[4]))
  Assert-Desk ("{0}: the other language is worth as much" -f $p[0]) ($other.Breakdown.publicImpact -ge $en.Breakdown.publicImpact -and $other.Breakdown.publicImpact -gt 2) ("{0} against {1}" -f $other.Breakdown.publicImpact, $en.Breakdown.publicImpact)
}
$water = Get-LangScore ([regex]::Unescape('P\u00e9nurie d''eau \u00e0 Moroni : le gouvernement veut \u00e9viter un ramadan sans eau')) 'La ville est sans eau potable depuis une semaine et les habitants font la queue aux puits.'
Assert-Desk 'a water shortage is public news' ($water.Breakdown.publicImpact -gt 1) $water.Breakdown.publicImpact
$crashFr = Get-LangScore 'Un accident de la route fait trois morts et dix blesses' 'Le bus a quitte la route dans la nuit de samedi a dimanche, selon les pompiers de la ville.'
Assert-Desk 'a French crash report is marked down like an English one' ($crashFr.Breakdown.penalties -le -3.0) $crashFr.Breakdown.penalties
$rebelsFr = Get-LangScore 'Mali : une attaque de jihadistes fait dix morts dans le centre' 'Les jihadistes ont attaque un poste de l''armee dans la nuit, selon les autorites de la region.'
Assert-Desk 'an insurgent attack in French is conflict news, not crime' ($rebelsFr.Breakdown.penalties -gt -3.0) $rebelsFr.Breakdown.penalties
$callsFr = Get-LangScore 'Le ministre appelle les jeunes au calme' 'Le ministre a parle aux jeunes de la ville dans un stade et leur a dit de rester chez eux pour les fetes.'
Assert-Desk 'a French "minister calls on the young" is marked down like an English one' ($callsFr.Breakdown.penalties -le -2.5) $callsFr.Breakdown.penalties
$fled = Get-LangScore ([regex]::Unescape('\u0627\u0644\u0647\u062c\u0645\u0627\u062a \u0639\u0644\u0649 \u0627\u0644\u0642\u0644\u0627\u0628\u0627\u062a \u062a\u062f\u0641\u0639 6 \u0622\u0644\u0627\u0641 \u0634\u062e\u0635 \u0625\u0644\u0649 \u0627\u0644\u0646\u0632\u0648\u062d')) ''
Assert-Desk 'attacks that drive thousands from home are not routine crime' ($fled.Breakdown.penalties -gt -3.0) $fled.Breakdown.penalties
Assert-Desk 'Hezbollah on a Mozambican feed is external' ((Get-CountryRelevance 'Hezbollah confirma morte do Chefe de Estado-Maior' 'O movimento confirmou a morte no domingo.' @('Mocambique', 'Maputo') '' $false @()).Match -eq 'external')
Assert-Desk 'French words change nothing in an English story' `
  ((ConvertTo-DeskEnglish 'Mort Walker and the coup of the season at the port' (Get-NewsLanguage 'mort walker and the coup of the season at the port')) -ceq 'mort walker and the coup of the season at the port')
Assert-Desk 'a "coup dur" is not a coup, a "coup d''Etat" is' `
  ((ConvertTo-DeskEnglish 'Un coup dur pour le club' 'fr') -notmatch 'coup' -and (ConvertTo-DeskEnglish 'Un coup d''Etat dejoue' 'fr') -match '\bcoup\b')
Assert-Desk 'Arabic words are found under "the", "and" and "for"' `
  ((ConvertTo-DeskEnglish ([regex]::Unescape('\u0648\u0627\u0644\u062d\u0643\u0648\u0645\u0629 \u0644\u0644\u0643\u0647\u0631\u0628\u0627\u0621 \u0627\u0644\u0646\u0641\u0637')) 'ar') -ceq 'government electricity oil')
Assert-Desk 'cocoa is a farming story in French' ((Get-NewsTopicHint 'Le prix du cacao baisse pour les paysans' 'Les producteurs de cacao de l''ouest attendent la campagne.') -eq 'Agriculture')
# Every English word on the left is one the lists hold, or it does nothing.
$held = @{}
foreach ($v in 'NEWS_URGENT','NEWS_ROUTINE_HARM','NEWS_CONFLICT_ACTORS','NEWS_HARM_EXEMPT','NEWS_PUBLIC','NEWS_ECONOMIC','NEWS_JUNK','NEWS_LOW_VALUE','NEWS_ACTION','NEWS_SPEECH') { foreach ($w in (Get-Variable -Scope Script -Name $v -ValueOnly)) { $held[$w] = $true } }
foreach ($topic in $script:NEWS_TOPIC_RULES.Keys) { foreach ($w in $script:NEWS_TOPIC_RULES[$topic]) { $held[$w] = $true } }
$wordFile = [IO.File]::ReadAllText((Join-Path $repoRoot 'data\desk-words.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
$idle = New-Object System.Collections.Generic.List[string]
foreach ($l in 'fr','pt','es','ar') { foreach ($p in $wordFile.$l.PSObject.Properties) { if ($p.Name -ne '-' -and $p.Name -ne 'arab league' -and -not $held.ContainsKey($p.Name)) { $idle.Add("$l $($p.Name)") } } }
Assert-Desk 'every word in data/desk-words.json is one the desk scores by' ($idle.Count -eq 0) ($idle.ToArray() -join ', ')

Write-Host '[ranking-test] links without tracking tags' -ForegroundColor Cyan
$links = @(
  @('https://a.example/x/?utm_source=rss&utm_medium=feed&utm_campaign=feed-news', 'https://a.example/x/'),
  @('https://a.example/?p=92291', 'https://a.example/?p=92291'),
  @('https://a.example/?p=5&utm_source=rss#top', 'https://a.example/?p=5#top'),
  @('https://a.example/y?at_medium=RSS&at_campaign=rss', 'https://a.example/y'),
  @('https://a.example/en/a-1?maca=en-rss-en-africa-8291-rdf', 'https://a.example/en/a-1'),
  @('https://a.example/spip.php?article2124', 'https://a.example/spip.php?article2124'),
  @('https://a.example/plain', 'https://a.example/plain')
)
foreach ($l in $links) { Assert-Desk ("link: {0}" -f $l[0]) ((Get-PlainLink $l[0]) -ceq $l[1]) }

Write-Host '[ranking-test] papers with a news list and no feed' -ForegroundColor Cyan
$listXml = '<?xml version="1.0" encoding="iso-8859-1"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:news="http://www.google.com/schemas/sitemap-news/0.9">' +
  '<url><loc>http://a.example/sociedade/1.html</loc><news:news><news:publication><news:name>A</news:name><news:language>pt</news:language></news:publication><news:publication_date>2026-12-26T11:03:00+00:00' + "`n    " + '</news:publication_date><news:title>Servi' + [char]0xE7 + 'o de Protec' + [char]0xE7 + [char]0xE3 + 'o Civil</news:title><news:keywords /></news:news></url>' +
  '<url><loc>https://a.example/2</loc><news:news><news:publication_date>2026-12-27T18:25:21.406Z</news:publication_date><news:title><![CDATA[Pensions: plus de 986.000 cas]]></news:title></news:news></url>' +
  '<url><loc>https://a.example/about</loc></url></urlset>'
$list = @(Get-NewsListItems ([xml](ConvertFrom-FeedBytes ([Text.Encoding]::GetEncoding('iso-8859-1').GetBytes($listXml)))))
Assert-Desk 'a news list gives its dated headlines and not the other pages' ($list.Count -eq 2)
Assert-Desk 'a headline in an old character set keeps its accents' ($list[0].title -ceq ('Servi' + [char]0xE7 + 'o de Protec' + [char]0xE7 + [char]0xE3 + 'o Civil'))
Assert-Desk 'its address and time are read' ($list[0].link -ceq 'http://a.example/sociedade/1.html' -and ([datetime]::Parse($list[0].pubDate)).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm') -eq '2026-12-26T11:03')
Assert-Desk 'a headline wrapped in CDATA is read' ($list[1].title -ceq 'Pensions: plus de 986.000 cas')
$oneXml = '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:news="http://www.google.com/schemas/sitemap-news/0.9"><url><loc>https://a.example/2</loc><news:news><news:publication_date>2026-12-27</news:publication_date><news:title>One</news:title></news:news></url></urlset>'
Assert-Desk 'a list of one story gives one' (@(Get-NewsListItems ([xml]$oneXml)).Count -eq 1)
Assert-Desk 'a plain sitemap gives none' (@(Get-NewsListItems ([xml]'<urlset><url><loc>https://a.example/about</loc></url></urlset>')).Count -eq 0)
Assert-Desk 'a feed is not a news list' (@(Get-NewsListItems ([xml]'<rss><channel><item><title>x</title></item></channel></rss>')).Count -eq 0)

# A people in the plural names its country (27 Dec 2026).
$lyDesk = Get-NewsDeskTerms $registry 'ly' $repoRoot
$ehDesk = Get-NewsDeskTerms $registry 'eh' $repoRoot
foreach ($t in 'Libyans queue for fuel in the west', 'Les Libyens attendent la paie de decembre', 'Des Libyennes creent une cooperative') {
  Assert-Desk "'$t' names Libya" ((Get-NewsPlaceHits (ConvertTo-NewsText $t) $lyDesk.Own $lyDesk.Foreign).Own -eq 1 -and (ConvertTo-NewsText $t) -match (Get-NewsNamePattern @($lyDesk.Own)))
}
Assert-Desk 'Kenyans are another country''s people on the Libya desk' ((Get-NewsPlaceHits (ConvertTo-NewsText 'Kenyans queue for fuel') $lyDesk.Own $lyDesk.Foreign).Foreign -eq 1)
Assert-Desk 'a story about Sahrawis is Western Sahara''s' (-not (Get-StoryPlaceIssue ([pscustomobject]@{ headline = 'Moroccan forces block families gathering for 15 missing Sahrawis'; dek = ''; paragraphs = @('The gathering was planned for Friday.') }) $ehDesk))
Assert-Desk 'a word that only ends like a people is no country' ((Get-NewsPlaceHits (ConvertTo-NewsText 'Sudans Post and the chads of the ballot') $lyDesk.Own $lyDesk.Foreign).ForeignNames.Count -eq 0)

# Dates with no year, alone in their box (La Gazette des Comores, 27 Dec 2026).
$gzNow = (Get-Date).ToUniversalTime()
$gzGap = '<div class="' + ('actu-mini-img ' * 30) + '"></div>'
$gzCard = { param($slug, $title, $day) "<div class=""actu-mini"">$gzGap<a href=""societe/$slug.html""><img src=""a.jpg"" alt=""image""/></a><a href=""societe/$slug.html""><h5><strong>$title</strong></h5>Lors d'un point de presse tenu ce lundi 1 janvier, le directeur a parle.</a><ul><li title=""Date""><i class=""fa""></i> $($day.Day) $($day.ToString('MMM', [Globalization.CultureInfo]::InvariantCulture))</li><li>0</li></ul></div>" }
$gzPage = (& $gzCard 'a' 'Le gouvernement tente de sauver une annee' $gzNow) + (& $gzCard 'b' 'Deux nouvelles unites pour le port de Moroni' $gzNow.AddDays(-2)) + (& $gzCard 'c' 'La banque centrale publie son rapport annuel' $gzNow.AddDays(-200)) + (& $gzCard 'd' 'Un match reporte a la semaine prochaine ici' $gzNow.AddDays(40))
$gz = @(Get-NewsPageItems $gzPage 'https://gazette.example/')
Assert-Desk 'a day and month alone in their box are the last such day' ($gz.Count -eq 4 -and $gz[0].pubDate.StartsWith($gzNow.ToString('yyyy-MM-dd')) -and $gz[1].pubDate.StartsWith($gzNow.AddDays(-2).ToString('yyyy-MM-dd')) -and $gz[2].pubDate.StartsWith($gzNow.AddDays(-200).ToString('yyyy-MM-dd')))
Assert-Desk 'a day still to come this year was last year' ($gz.Count -eq 4 -and [datetime]::Parse($gz[3].pubDate).ToUniversalTime() -lt $gzNow)
Assert-Desk 'a day and month inside a sentence date nothing' (@(Get-NewsPageItems ($gzPage -replace '</i> \d+ \w+</li>', '</i></li>') 'https://gazette.example/').Count -eq 0)

# One report, one country (Split-SharedReports, 30 Dec 2026).
$shItem = { param($id, $title) [pscustomobject]@{ itemId = $id; title = $title } }
$shAll = [ordered]@{
  et = @{ country = 'Ethiopia'; items = @((& $shItem 'a' 'Sudan hits out at Ethiopia over RSF attacks'), (& $shItem 'b' 'Guerre au Soudan : derriere le soutien ethiopien'), (& $shItem 'c' 'Ethiopia opens a dam'), (& $shItem 'd' 'Ethiopia raises fuel prices for all'), (& $shItem 'e' 'A coffee record'), (& $shItem 'l' 'A new rail link')) }
  sd = @{ country = 'Sudan'; items = @((& $shItem 'a' 'Sudan hits out at Ethiopia over RSF attacks'), (& $shItem 'b' 'Guerre au Soudan : derriere le soutien ethiopien'), (& $shItem 'd' 'Ethiopia raises fuel prices for all'), (& $shItem 'f' 'South Sudan asks for oil money')) }
  ss = @{ country = 'South Sudan'; items = @((& $shItem 'f' 'South Sudan asks for oil money'), (& $shItem 'g' 'x'), (& $shItem 'h' 'y'), (& $shItem 'i' 'z'), (& $shItem 'j' 'w'), (& $shItem 'k' 'v')) }
}
$shMoved = @(Split-SharedReports $shAll)
$shIds = { param($c) (@($shAll[$c].items) | ForEach-Object { $_.itemId }) -join '' }
Assert-Desk 'a report two countries share goes to the one with fewer' ((& $shIds 'sd') -eq 'ab') (& $shIds 'sd')
Assert-Desk 'but to the one its headline names, when it names only one' ((& $shIds 'et') -eq 'cdel' -and (& $shIds 'ss') -eq 'fghijk') ((& $shIds 'et') + ' ' + (& $shIds 'ss'))
Assert-Desk 'and every move is told' ($shMoved.Count -eq 4 -and @(Split-SharedReports $shAll).Count -eq 0) ([string]$shMoved.Count)
Assert-Desk 'two stories on one event count once towards a full column' ((Get-DistinctStoryCount @([pscustomobject]@{ headline = 'Sudan accuses Ethiopia of hosting RSF base for attacks on army' }, @{ headline = "Sudan's army says Ethiopia backs attacks" }, @{ headline = 'Port Sudan raises customs fees' }) 'Sudan') -eq 2)
Assert-Desk 'an empty column holds none' ((Get-DistinctStoryCount (New-Object System.Collections.Generic.List[object]) 'Sudan') -eq 0)
Assert-Desk 'a heart attack is no attack' ((ConvertTo-NewsText 'Heart attack signs in hot weather') -eq 'heart illness signs in hot weather' -and (ConvertTo-NewsText 'An attack on the port') -eq 'an attack on the port')

# Room for a low-scored report from one outlet (Test-WeakReportRoom, 29 Dec 2026).
$wr = { param($conf, $words, $also) [pscustomobject]@{ confidence = $conf; evidenceWords = $words; alsoSources = @($also | Where-Object { $_ }) } }
Assert-Desk 'a low-scored report runs where a country has under three' (Test-WeakReportRoom (& $wr 'low' 80) 2)
Assert-Desk 'with a whole article behind it, it may be the fourth' (Test-WeakReportRoom (& $wr 'low' 649) 3)
Assert-Desk 'a short one may not, and nothing low-scored is a fifth' (-not (Test-WeakReportRoom (& $wr 'low' 106) 3) -and -not (Test-WeakReportRoom (& $wr 'low' 649) 4))
Assert-Desk 'a second outlet or a better score is never held to that' ((Test-WeakReportRoom (& $wr 'low' 80 ([pscustomobject]@{ name = 'AFP' })) 4) -and (Test-WeakReportRoom (& $wr 'medium' 80) 4))

# When a feed says a story was published (29 Dec 2026, ConvertFrom-FeedDate).
$fdSay = { param($t) $d = ConvertFrom-FeedDate $t; if ($d) { $d.ToString('yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture) } else { '' } }
foreach ($fd in @(
    @('28-12-2026 19:00', '2026-12-28 19:00'), @('05/12/2026 08:30', '2026-12-05 08:30'), @('12/27/2026', '2026-12-27 00:00'), @('28.12.2026', '2026-12-28 00:00'),
    @('Mon, 28 Dec 2026 20:09:49 +0000', '2026-12-28 20:09'), @('2026-12-28T23:30:00+01:00', '2026-12-28 22:30'), @('Saturday, February 8, 2025 - 15:26', '2025-02-08 00:00'),
    @('Lundi 28 decembre 2026', '2026-12-28 00:00'), @('31-02-2026 10:00', ''), @('soon', ''), @('', ''))) {
  Assert-Desk "a feed's date reads: $($fd[0])" ((& $fdSay $fd[0]) -ceq $fd[1]) (& $fdSay $fd[0])
}
# A feed that answers and brings nothing (Get-FeedFault).
$ffNow = [datetime]'2026-12-29T04:00:00'
$ffRow = { param($t, $ago) [pscustomobject]@{ title = $t; when = $ffNow.AddDays(-$ago) } }
Assert-Desk 'a feed of PDF editions is not a feed of stories' ((Get-FeedFault @((0..9) | ForEach-Object { & $ffRow "edition_brazaville - 202612$(28 - 2 * $_)" (2 * $_) }) $ffNow) -like 'lists issues*')
Assert-Desk 'a feed whose newest story is three weeks old is quiet' ((Get-FeedFault @((& $ffRow 'Port reopens' 21), (& $ffRow 'Bank cuts rate' 30)) $ffNow) -eq 'newest story is 21 days old')
Assert-Desk 'a feed with a story from yesterday is well, whatever its other dates' ((Get-FeedFault @((& $ffRow 'Port reopens' 40), (& $ffRow 'Bank cuts rate' 1), (& $ffRow 'Rains return' 90), (& $ffRow 'Schools open' 91)) $ffNow) -eq '')
Assert-Desk 'a feed without dates is not called quiet' ((Get-FeedFault @([pscustomobject]@{ title = 'Port reopens'; when = $null }) $ffNow) -eq '' -and (Get-FeedFault @() $ffNow) -eq '')

# A paper's own page of headlines, for papers with no feed (27 Dec 2026, Get-NewsPageItems).
$pageNow = (Get-Date).ToUniversalTime()
$pd = { param([int]$Ago, [string]$As) $pageNow.AddDays(-$Ago).ToString($As, [Globalization.CultureInfo]::InvariantCulture) }
# Seychelles Nation: picture link, headline link, then the date; a short label is no headline.
$pageNation = '<nav><a href="/category/1/business">Business and all of its many pages</a></nav>' + ((0..3 | ForEach-Object {
  '<article><a href="/articles/3373' + $_ + '/a"><img src="uploads/2026-12/3373' + $_ + '.jpg" alt="x"></a><h1><a href="/articles/3373' + $_ + '/a">Monetary policy rate unchanged, report number ' + $_ + '</a> <span class="date">|' + (& $pd $_ 'dd.MM.yyyy') + '</span></h1></article>' }) -join "`n") +
  '<article><h1><a href="/articles/9/boxing">Boxing</a> <span class="date">|' + (& $pd 0 'dd.MM.yyyy') + '</span></h1></article>'
$pn = @(Get-NewsPageItems $pageNation 'https://www.nation.example/')
Assert-Desk 'a page of headlines gives each story its own date, not its neighbour''s' ($pn.Count -eq 4 -and $pn[0].pubDate -eq (& $pd 0 'yyyy-MM-ddT00:00:00Z') -and $pn[3].pubDate -eq (& $pd 3 'yyyy-MM-ddT00:00:00Z')) (@($pn | ForEach-Object { $_.pubDate }) -join ' ')
Assert-Desk 'its links become whole addresses on the paper''s own site' ($pn[0].link -eq 'https://www.nation.example/articles/33730/a' -and $pn[0].title -eq 'Monetary policy rate unchanged, report number 0')
# The date printed above the headline, in words, in French and Portuguese.
$frm = 'janvier','fevrier','mars','avril','mai','juin','juillet','aout','septembre','octobre','novembre','decembre'
$ptm = 'janeiro','fevereiro','marco','abril','maio','junho','julho','agosto','setembro','outubro','novembro','dezembro'
$pageAbove = (0..2 | ForEach-Object { $d = $pageNow.AddDays(-$_); '<li><span>' + $d.Day + ' ' + $frm[$d.Month - 1] + ' ' + $d.Year + '</span><h2><a href="https://a.example/s/' + $_ + '">Le gouvernement annonce la mesure ' + $_ + '</a></h2><p>Un long texte de presentation pour separer les articles entre eux, sans aucune date dedans.</p></li>' }) -join ''
$pa = @(Get-NewsPageItems $pageAbove 'https://a.example/')
Assert-Desk 'a date above the headline belongs to the headline under it' ($pa.Count -eq 3 -and $pa[0].pubDate -eq (& $pd 0 'yyyy-MM-ddT00:00:00Z') -and $pa[2].pubDate -eq (& $pd 2 'yyyy-MM-ddT00:00:00Z')) (@($pa | ForEach-Object { $_.pubDate }) -join ' ')
$ptDay = $pageNow.AddDays(-1)
Assert-Desk 'a Portuguese date reads' (@(Get-NewsPageDate ('Publicado a ' + $ptDay.Day + ' de ' + $ptm[$ptDay.Month - 1] + ' de ' + $ptDay.Year))[0].when -eq $ptDay.Date)
Assert-Desk 'the day comes first, unless the second number can only be a day' (@(Get-NewsPageDate '05/12/2026')[0].when.Month -eq 12 -and @(Get-NewsPageDate '12/27/2026')[0].when.Day -eq 27)
Assert-Desk 'a clock time counts with its zone and not without' (@(Get-NewsPageDate '2026-12-27T01:30:00+03:00')[0].when -eq [datetime]'2026-12-26T22:30:00' -and @(Get-NewsPageDate '2026-12-27T18:30:00')[0].when -eq [datetime]'2026-12-27')
Assert-Desk 'a season or a score is no date' (@(Get-NewsPageDate 'League 2026/2027 ends 3-2 on 31/02/2026').Count -eq 0)
# The date in the address; other sites, undated and future stories stay out.
$pageUrl = (0..2 | ForEach-Object { '<a href="/' + (& $pd $_ 'yyyy/MM/dd') + '/story-' + $_ + '">Kinshasa : le marche central rouvre ses portes ' + $_ + '</a>' }) -join ' '
$pageUrl += '<a href="https://elsewhere.example/' + (& $pd 0 'yyyy/MM/dd') + '/x">A story that belongs to another paper entirely</a><a href="/about/the-paper">All about this paper and the people who make it</a>' +
  '<a href="/' + $pageNow.AddDays(9).ToString('yyyy/MM/dd', [Globalization.CultureInfo]::InvariantCulture) + '/later">A date that has not come yet cannot be a story</a>'
$pu = @(Get-NewsPageItems $pageUrl 'https://b.example/')
Assert-Desk 'the date in the address is used, and nothing undated, future or from another site comes in' ($pu.Count -eq 3 -and -not @($pu | Where-Object { $_.link -notmatch '^https://b\.example/20\d\d/' }).Count) "$($pu.Count)"
$pageLabel = '<a href="/' + (& $pd 0 'yyyy/MM/dd') + '/one"><span>Politique</span><div class="gap">&nbsp;</div>Le nouveau Code des impots rejete en commission...</a>' + ($pageUrl -replace '<a href="https.*$', '') + '<a href="/' + (& $pd 0 'yyyy/MM/dd') + '/one">Le nouveau Code des impots rejete en commission, vote lundi</a>'
$pl = @(Get-NewsPageItems $pageLabel 'https://b.example/')
Assert-Desk 'a section name inside the link is left out, and a headline cut short is completed' ($pl[0].title -eq 'Le nouveau Code des impots rejete en commission, vote lundi') $pl[0].title
# Sahara Press Service prints the hour in front of the headline.
$pageClock = (0..2 | ForEach-Object { '<a href="/en/' + (& $pd ($_ + 1) 'yyyy/MM/dd') + '/19' + $_ + '.html">1' + $_ + ':25 - Health ministry ends its campaign in camp number ' + $_ + '</a>' }) -join ' '
$pk = @(Get-NewsPageItems $pageClock 'https://b.example/')
Assert-Desk 'the hour in front of a headline is its time, not its first word' ($pk.Count -eq 3 -and $pk[2].title -eq 'Health ministry ends its campaign in camp number 2' -and $pk[2].pubDate -eq (& $pd 3 'yyyy-MM-ddT12:25:00Z')) "$($pk[2].title) $($pk[2].pubDate)"
# The newest stories stand twice: in a ticker with no date, and in the list with one (Hiiraan
# Online, LANA, 29 Dec 2026). A story only in the ticker stays out: no day is guessed.
$pageTicker = '<ul>' + ((0..1 | ForEach-Object { '<li><a href="/n/' + $_ + '">News The port of Berbera opens berth number ' + $_ + '</a></li>' }) -join '') + '<li><a href="/n/9">A story that no list on this page gives a day</a></li></ul>' +
  ((0..3 | ForEach-Object { '<div><a href="/n/' + $_ + '">The port of Berbera opens berth number ' + $_ + '</a><i>' + (& $pd $_ 'yyyy-MM-dd') + '</i><p>' + ('Text. ' * 20) + '</p></div>' }) -join '')
$pt = @(Get-NewsPageItems $pageTicker 'https://b.example/')
Assert-Desk 'a story in the ticker takes its day from the list below' ($pt.Count -eq 4 -and $pt[0].pubDate -eq (& $pd 0 'yyyy-MM-ddT00:00:00Z') -and $pt[1].pubDate -eq (& $pd 1 'yyyy-MM-ddT00:00:00Z')) "$($pt.Count) $($pt[0].pubDate) $($pt[1].pubDate)"
Assert-Desk 'and its headline without the section name' ($pt[0].title -eq 'The port of Berbera opens berth number 0') $pt[0].title
$pageTickerAbove = '<ul><li><a href="/n/1">The port of Berbera opens berth number 1</a></li></ul>' + ((0..3 | ForEach-Object { '<div><i>' + (& $pd $_ 'yyyy-MM-dd') + '</i> <a href="/n/' + $_ + '">The port of Berbera opens berth number ' + $_ + '</a><p>' + ('Text. ' * 20) + '</p></div>' }) -join '')
$pt = @(Get-NewsPageItems $pageTickerAbove 'https://b.example/')
Assert-Desk 'also where the day stands above the headline' ($pt.Count -eq 4 -and $pt[0].pubDate -eq (& $pd 1 'yyyy-MM-ddT00:00:00Z')) "$($pt.Count) $($pt[0].pubDate)"
Assert-Desk 'one or two dated links are not a list of news' (@(Get-NewsPageItems ('<a href="/2026/12/27/a">Only one story with a date on this whole page</a>') 'https://b.example/').Count -eq 0)
Assert-Desk 'an empty page gives nothing' (@(Get-NewsPageItems '' 'https://b.example/').Count -eq 0)
$listed = @((ConvertFrom-Json ([IO.File]::ReadAllText((Join-Path (Split-Path $PSScriptRoot -Parent) 'data/sources.json'), [Text.Encoding]::UTF8))).PSObject.Properties | Where-Object { $_.Name -ne '_comment' } | ForEach-Object { $_.Value.sources } | Where-Object { $_.feed -like '*#list*' })
Assert-Desk 'a page of headlines is read only over the web address of the outlet itself' ($listed.Count -ge 10 -and -not @($listed | Where-Object { $_.feed -notmatch '^https://[^#]+#list$' -or ([Uri]$_.feed).Host -ne ([Uri]$_.home).Host }).Count) "$($listed.Count)"
# e-Global sat among the names of Guinea-Bissau and Sao Tome, so nothing ever read it (found 27 Dec 2026).
$lists = @((ConvertFrom-Json ([IO.File]::ReadAllText((Join-Path (Split-Path $PSScriptRoot -Parent) 'data/sources.json'), [Text.Encoding]::UTF8))).PSObject.Properties | Where-Object { $_.Name -ne '_comment' })
$oddNames = @($lists | Where-Object { @($_.Value.match | Where-Object { $null -ne $_ -and $_ -isnot [string] }).Count } | ForEach-Object { $_.Name })
Assert-Desk 'a country''s names are words, not a paper put in the wrong list' ($lists.Count -eq 55 -and -not $oddNames.Count) ($oddNames -join ' ')
$oddPapers = @($lists | ForEach-Object { $c = $_.Name; $feeds = @($_.Value.sources | ForEach-Object { [string]$_.feed }); if (@($_.Value.sources | Where-Object { -not $_.name -or -not $_.home -or $_.feed -notmatch '^https?://' -or [int]$_.tier -notin 1, 2, 3 }).Count -or @($feeds | Select-Object -Unique).Count -ne $feeds.Count) { $c } })
Assert-Desk 'every paper has a name, a home, a feed and a tier, and is listed once' (-not $oddPapers.Count) ($oddPapers -join ' ')
$slip = ConvertTo-FeedXml '<rss><channel><item><title>Kinshasa &ndash; Mais de 100 &amp; R&D &eacute; &nope; &#233;</title></item></channel></rss>'
Assert-Desk 'a feed with HTML names and a bare ampersand is read' ([string]$slip.rss.channel.item.title -ceq ('Kinshasa ' + [char]0x2013 + ' Mais de 100 & R&D ' + [char]0xE9 + ' &nope; ' + [char]0xE9))
$broken = $false; try { $null = ConvertTo-FeedXml '<html><p>Not found' } catch { $broken = $true }
Assert-Desk 'a page that is not a feed still fails' $broken
# UN News packs its feed whether asked or not (28 Dec 2026).
$pack = { param($Text) $out = New-Object IO.MemoryStream; $zip = New-Object IO.Compression.GZipStream($out, [IO.Compression.CompressionMode]::Compress); $raw = [Text.Encoding]::UTF8.GetBytes($Text); $zip.Write($raw, 0, $raw.Length); $zip.Dispose(); return ,$out.ToArray() }
$packed = & $pack ('<rss><channel><item><title>Kinshasa ' + [char]0xE9 + '</title></item></channel></rss>')
Assert-Desk 'the packed bytes are really packed' ($packed[0] -eq 0x1F -and $packed[1] -eq 0x8B)
Assert-Desk 'a feed that arrives packed is unpacked' ([string](ConvertTo-FeedXml (ConvertFrom-FeedBytes $packed)).rss.channel.item.title -ceq ('Kinshasa ' + [char]0xE9))
$plainBytes = [Text.Encoding]::UTF8.GetBytes('<rss>plain and longer than a header</rss>')
Assert-Desk 'a feed that is not packed is left as it came' ((ConvertFrom-FeedBytes $plainBytes) -ceq '<rss>plain and longer than a header</rss>' -and (Expand-PackedBytes $plainBytes).Length -eq $plainBytes.Length)
$torn = [byte[]](@($packed[0..19]) + @(1, 2, 3))
Assert-Desk 'a torn packed page does not stop the desk' ((Expand-PackedBytes $torn).Length -ge 0)
Assert-Desk 'an article page is unpacked too' ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'fetch-news.ps1')) -match 'StreamReader\(\(New-Object IO\.MemoryStream\(,\[byte\[\]\]\(Expand-PackedBytes')
# A paper goes off after failing on two different days, never after one bad visit.
foreach ($v in @(
    @{ n = 'a first failure leaves a paper on, with the day noted'; was = 'ok'; f = ''; got = 'missing'; want = 'ok 2026-12-29' }
    @{ n = 'a second failure the same day changes nothing'; was = 'ok'; f = '2026-12-29'; got = 'error'; want = 'ok 2026-12-29' }
    @{ n = 'a second day of failing switches it off'; was = 'ok'; f = '2026-12-28'; got = 'error'; want = 'error ' }
    @{ n = 'an answer clears the note'; was = 'ok'; f = '2026-12-28'; got = 'ok'; want = 'ok ' }
    @{ n = 'a paper that is off comes back on its first answer'; was = 'missing'; f = ''; got = 'ok'; want = 'ok ' }
    @{ n = 'a paper that is off and still fails stays off'; was = 'missing'; f = ''; got = 'error'; want = 'error ' }
    @{ n = 'a lapsed domain goes off at once'; was = 'ok'; f = ''; got = 'hijacked'; want = 'hijacked ' }
    @{ n = 'a new paper with no state is treated as on'; was = ''; f = ''; got = 'blocked'; want = 'ok 2026-12-29' })) {
  $got = Get-SourceVerdict $v.was $v.f $v.got '2026-12-29'
  Assert-Desk $v.n (($got.state + ' ' + $got.failedOn) -ceq $v.want)
}

# The feeds are asked for packed, as a browser asks: a paper's cache can hold a plain copy that is
# weeks old because no reader ever asks for it (Sada Economic, Libya, 29 Dec 2026).
foreach ($reader in 'fetch-news.ps1', 'check-sources.ps1') {
  $asks = [regex]::Match([IO.File]::ReadAllText((Join-Path $PSScriptRoot $reader)), '(?s)function Get-Url\(.+?GetResponse\(\)').Value
  Assert-Desk "$reader asks for the copy readers get" ($asks -match 'AutomaticDecompression = .*GZip.*Deflate')
}
Assert-Desk 'UTF-8 is read as UTF-8, whatever it declares' ((ConvertFrom-FeedBytes ([Text.Encoding]::UTF8.GetBytes('<?xml encoding="iso-8859-1"?>' + [char]0xE7))).EndsWith([string][char]0xE7))

Write-Host '[ranking-test] words that only look alike' -ForegroundColor Cyan
Assert-Desk 'electricity is not an election' ((ConvertTo-CanonicalNewsText 'electricity electrique elections electorale') -eq 'electricity electrique election election')
Assert-Desk 'an investigation is not an investment' ((ConvertTo-CanonicalNewsText 'investigation investors investissement') -eq 'investigation investment investment')
Assert-Desk 'important is not an import' ((ConvertTo-CanonicalNewsText 'important imports importations') -eq 'important import import')
Assert-Desk 'parler is not parliament' ((ConvertTo-CanonicalNewsText 'parler parlement parlamento parliamentary') -eq 'parler parliament parliament parliament')
Assert-Desk 'a power tariff story is Business' ((Get-NewsTopicHint 'Electricity tariffs rise 12% in July' '') -eq 'Business')

Write-Host ''
if ($failed) {
  Write-Host "[ranking-test] FAIL - $failed failed, $passed passed" -ForegroundColor Red
  exit 1
}
Write-Host "[ranking-test] OK - $passed checks" -ForegroundColor Green
exit 0
