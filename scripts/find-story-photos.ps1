#Requires -Version 5.1
<#
.SYNOPSIS
  Finds every story its own recent, free photo, and writes data/story-photos.json (today's
  stories) and data/story-photos-used.json (what was shown lately, so nothing repeats).
.DESCRIPTION
  The owner wants a different picture on every story in all 55 countries, recent and good,
  without paying for any (24 Dec 2026). Until then stories shared about 100 pictures.

  It never searches photos by keyword: "Kenya court" also returns an American senator called
  Kenya. It works from what a story is about:
  1. The names in a story (people, companies, offices, towns, dams) are looked up on
     Wikipedia, and Wikidata says what each one is and which country it belongs to. A name
     from another country is dropped unless the headline itself is about it.
  2. Each subject has its own photo collection on Wikimedia Commons, sorted by hand by its
     volunteers. The newest good photo in it that has not been used is taken.
  3. Then the paper's own library (data/photo-library), when it has a photo that plainly shows
     the story's subject. Its photos were looked at beforehand, the first ones by eye.
  4. Then a search for the subject in its own country, in collections such as "Roads in Kenya".
  5. Nothing fitting: the best the library has left, a view of the country if need be. So every
     story has a picture.
  What 2 and 4 find is looked at by one free Google model, and where people can be seen by a
  second one, for faces alone. What nobody looked at is not used, but for the portrait of a
  person the story names.

  A photo is used once in 45 days. Free licences only, always credited; nothing taken
  before 2012, nothing small, no maps, logos, documents or meet-up snapshots. A story about
  deaths or attacks only gets a picture of the place or the institution, never of a person.
  Nothing is paid for: the models that look at photos are Google's free ones. Requests go
  one at a time, with a pause.
.USAGE
  ./scripts/find-story-photos.ps1
  ./scripts/find-story-photos.ps1 -Only ke,ng -Cache C:/temp/photos -Review C:/temp/review.html
#>
param(
  [string]$Root = '',
  [string]$Only = '',
  [string]$Cache = '',
  [string]$Review = '',
  [int]$MaxMinutes = 25,
  [int]$PauseMs = 0,
  [string]$Agent = 'daily-story-photos/1.0'
)
$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Split-Path $PSScriptRoot -Parent }
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$utf8 = New-Object Text.UTF8Encoding($false)
$clock = [Diagnostics.Stopwatch]::StartNew()
. (Join-Path $PSScriptRoot 'photo-tools.ps1')
# --- What a story is about, and the Commons collections that show it --------------------
# word pattern | collections, best first ({0} = "in Kenya", {1} = "of Kenya") | words that help |
# what shows it in the paper's own library, best first ($photoTags in photo-tools.ps1)
$subjects = @(
  @{ rx = '\b(highway|roads?|dual(ling|led)|motorway|tarmac|bridges?|expressway|toll)\b'; cats = 'Roads {0}|Highways {0}|Road transport {0}|Streets {0}|Road bridges {0}|Bridges {0}'; help = 'road highway street bridge traffic route rue pont'; tags = 'road' }
  @{ rx = '\b(rail(ways?|roads?)?|locomotives?|metro|tram(s|way|ways)?|(commuter|passenger|freight|express|high-speed|cargo|goods) trains?|train (services?|stations?|crash\w*|derail\w*|lines?|drivers?|tickets?|fares?))\b'; cats = 'Rail transport {0}|Railway stations {0}|Trains {0}|Locomotives {1}|Rail infrastructure {0}'; help = 'train rail station locomotive'; tags = 'rail' }
  @{ rx = '\b(airports?|acsa|jet fuel|airlines?|flights?|aviation|aircraft|planes?)\b'; cats = 'Airports {0}|Aviation {0}|Airlines {1}|Aircraft {0}'; help = 'airport aircraft terminal'; tags = 'airport' }
  @{ rx = '\b(ports?|harbours?|shipping|containers?|vessels?|maritime|cargo)\b'; cats = 'Ports and harbours {1}|Ports and harbours {0}|Ships {0}|Water transport {0}|Container terminals {0}'; help = 'port ship harbour container navire'; tags = 'port' }
  @{ rx = '\b(drivers?|truck(s|ers)?|taxis?|matatus?|bus(es)?|transport|fuel prices?|motorcycles?|vehicles?|road safety)\b'; cats = 'Road transport {0}|Buses {0}|Trucks {0}|Taxis {0}|Transport {0}|Streets {0}'; help = 'bus truck taxi traffic matatu'; tags = 'vehicles road' }
  @{ rx = '\b(solar|wind farm|power (cuts?|plants?|stations?|grid|supply)|electricity|energy|hydro\w*|grid|megawatts?)\b'; cats = 'Solar power {0}|Power stations {0}|Energy {0}|Electricity {0}|Hydroelectric power plants {0}|Electric power {0}|Wind power {0}'; help = 'solar power electric energy turbine panel'; tags = 'energy' }
  @{ rx = '\b(oil|petroleum|gas|refiner(y|ies)|fuel|diesel|petrol|LNG|pipeline)\b'; cats = 'Petroleum {0}|Petroleum industry {0}|Filling stations {0}|Oil refineries {0}|Natural gas {0}|Energy {0}'; help = 'oil refinery fuel petrol station tanker'; tags = 'oil energy' }
  @{ rx = '\b(min(es?|ers?|ing)|gold|copper|cobalt|lithium|diamonds?|bauxite|iron ore|uranium|phosphate|minerals|critical mineral|mineral (sands?|rights|deposits?|exploration|exports?|resources?|wealth|licen[cs]\w*)|manganese|graphite)\b'; cats = 'Mining {0}|Mines {0}|Gold mining {0}|Diamond mining {0}|Quarries {0}'; help = 'mine mining gold quarry miner'; tags = 'mining' }
  @{ rx = '\b(cocoa|coffee|tea|maize|cotton|cashews?|sesame|rice|wheat|farm(s|ers?|ing)?|crops?|harvest\w*|agricultur\w*|fertili[sz]er|irrigation|sugar|horticultur\w*|flowers?|avocados?|gum arabic|seeds?)\b'; cats = 'Agriculture {0}|Farms {0}|Farmers {0}|Crops {0}|Harvesting {0}|Fields {0}|Irrigation {0}|Fruit markets {0}'; help = 'farm farmer field harvest crop plantation'; tags = 'farming' }
  @{ rx = '\b(livestock|cattle|goats?|camels?|herders?|pastoral\w*|poultry|dairy|beef|sheep)\b'; cats = 'Livestock {0}|Cattle {0}|Animal husbandry {0}|Pastoralism {0}|Agriculture {0}'; help = 'cattle herd goat livestock camel cow betail boeuf elevage'; tags = 'livestock farming' }
  @{ rx = '\b(fish(ing|ers?|eries|ermen)?|tuna|trawlers?)\b'; cats = 'Fishing {0}|Fishing boats {0}|Fishermen {0}|Fish markets {0}'; help = 'fishing boat fishermen fish pech pirogue'; tags = 'fishing coast' }
  @{ rx = '\b(hospitals?|health\w*|doctors?|nurses?|clinics?|vaccin\w*|malaria|cholera|ebola|mpox|measles|polio|tuberculosis|TB|HIV|drug-resistant|disease|medic\w*|patients?|maternal|blood (bank|transfusion|supplies))\b'; cats = 'Hospitals {0}|Health {0}|Healthcare {0}|Clinics {0}|Medicine {0}|Health care {0}'; help = 'hospital clinic health nurse doctor medical hopital sante'; tags = 'hospital' }
  @{ rx = '\b(universit\w*|students?|campus\w*|lecturers?|graduat\w*)\b'; cats = 'Universities and colleges {0}|Universities {0}|Students {0}|Education {0}|Schools {0}'; help = 'university campus student library'; tags = 'university' }
  @{ rx = '\b(schools?|teachers?|pupils?|education|exams?|classrooms?|learners?|pass rates?|certificate pass\w*|scholarships?)\b'; cats = 'Schools {0}|Education {0}|Students {0}|Teachers {0}'; help = 'school classroom pupil student education ecole eleve'; tags = 'school' }
  @{ rx = '\b(fire(fighters?|men)?|blazes?|wildfires?|inferno|burn(s|ed|t)?)\b'; cats = 'Firefighting {0}|Fire departments {0}|Fire stations {0}|Fire engines {0}|Fires {0}'; help = 'fire firefighter engine brigade'; tags = 'fire city' }
  @{ rx = '\b(courts?|courthouses?|executes?|convict\w*|judges?|judiciary|trial|sentenced?|lawyers?|prosecut\w*|constitutional|tribunal|appeals?)\b'; cats = 'Courthouses {0}|Court buildings {0}|Courts {0}|Supreme Court {1}|Law {1}|Judiciary {1}'; help = 'court justice supreme law'; tags = 'court' }
  @{ rx = '\b(elections?|elector\w*|vot(e|es|ers?|ing)|ballots?|polls?|polling|candidates?|nominations?|campaign)\b'; cats = 'Elections {0}|Politics {1}|Political parties {0}|Voting {0}|Government buildings {0}'; help = 'election vote ballot polling'; tags = 'election government' }
  @{ rx = '\b(parliament\w*|assembly|senat\w*|lawmakers?|MPs|deputies|legislat\w*)\b'; cats = 'Parliament {1}|Parliament buildings {0}|National Assembly {1}|Legislature {1}|Politics {1}|Government buildings {0}'; help = 'parliament assembly legislature'; tags = 'government' }
  @{ rx = '\b(police\w*|policing|crime|arrest\w*|narcotics|fraud|smuggl\w*|traffick\w*|prison\w*|jail\w*|gang\w*)\b'; cats = 'Police {1}|Law enforcement {0}|Police stations {0}|Police vehicles {1}|Prisons {0}'; help = 'police station officer'; tags = 'police' }
  @{ rx = '\b(army|military|soldiers?|troops|terror\w*|insurgen\w*|militants?|rebels?|defen[cs]e|navy|jihadist\w*|armed|call-up)\b'; cats = 'Military {1}|Armed forces {1}|Army {1}|Military vehicles {1}'; help = 'army soldier military troops'; tags = 'army' }
  @{ rx = '\b(refugees?|displac\w*|migrants?|migration|humanitarian|aid|camps?|hunger|famine)\b'; cats = 'Refugee camps {0}|Refugees {0}|Humanitarian aid {0}'; help = 'refugee camp aid tents'; tags = 'aid' }
  @{ rx = '\b(floods?|storms?|cyclones?|drought|rain\w*|heatwaves?|climate|weather|landslides?|erosion)\b'; cats = 'Weather {0}|Floods {0}|Climate {1}|Droughts {0}|Clouds {0}'; help = 'flood storm rain drought cloud'; tags = 'weather water' }
  @{ rx = '\b(water|sanitation|boreholes?|dams?|reservoirs?|rivers?|lakes?|sew(age|er\w*))\b'; cats = 'Water supply {0}|Dams {0}|Water {0}|Rivers {1}|Lakes {1}|Wells {0}'; help = 'water dam river well borehole eau barrage fleuve'; tags = 'water' }
  @{ rx = '\b(telecom\w*|internet|mobile|digital|tech\w*|start-?ups?|software|data centres?|satellites?|5G|fibre|e-?commerce|cyber\w*|AI|spam calls?)\b'; cats = 'Telecommunications {0}|Mobile phones {0}|Internet {0}|Technology {0}|Information technology {0}|Radio masts and towers {0}|Office buildings {0}'; help = 'phone internet mobile tower computer technology'; tags = 'telecom' }
  @{ rx = '\b(banks?|banking|loans?|bonds?|eurobond|inflation|interest rates?|currency|forex|dollar|shilling|naira|cedi|rand|IMF|debt|credit|fintech|payments?|insur\w*|lend\w*)\b'; cats = 'Banks {1}|Bank buildings {0}|Central banks {0}|Economy {1}|Office buildings {0}|Skyscrapers {0}|Commercial buildings {0}'; help = 'bank tower office money business'; tags = 'bank offices' }
  @{ rx = '\b(stock exchange|shares|listing|investors?|IPO|securities|profits?|losses|company|compan(y|ies)|firms?|acqui\w*|takeover|merger)\b'; cats = 'Office buildings {0}|Skyscrapers {0}|Companies {1}|Commercial buildings {0}|Economy {1}|Industry {0}'; help = 'office tower building business factory'; tags = 'offices city' }
  @{ rx = '\b(factor(y|ies)|manufactur\w*|industr\w*|cement|steel|textiles?|assembly plant|processing)\b'; cats = 'Factories {0}|Industry {0}|Industrial buildings {0}|Manufacturing {0}|Textile industry {0}'; help = 'factory plant industry workers'; tags = 'factory' }
  @{ rx = '\b(markets?(?! [\w ]{0,20}apartments?)|traders?|vendors?|shops?|retail\w*|prices|food|supermarkets?|consumers?|imports?|exports?|trade|customs|tariffs?|AfCFTA)\b'; cats = 'Markets {0}|Street vendors {0}|Shops {0}|Food markets {0}|Retail {0}|Trade {0}|Commerce {0}'; help = 'market stall vendor trader shop marche'; tags = 'market shops' }
  @{ rx = '\b(hous(e|es|ing)|homes|apartments?|plumb\w*|construction|real estate|property|land|buildings?|urban|cities|slums?|evict\w*)\b'; cats = 'Construction {0}|Housing {0}|Houses {0}|Residential buildings {0}|Apartment buildings {0}|Buildings under construction {0}'; help = 'construction house building apartment maison batiment'; tags = 'construction housing' }
  @{ rx = '\b(touris\w*|hotels?|safaris?|visitors?|travel\w*|resorts?|beach\w*)\b'; cats = 'Tourism {0}|Hotels {0}|Beaches {1}|National parks {1}|Tourist attractions {0}'; help = 'tourist hotel beach park'; tags = 'tourism coast' }
  @{ rx = '\b(sanparks|kruger|rest camps?|game reserves?|wildlife|baboons?|monkeys?|hippos?|crocodiles?|leopards?|turtles?|charcoal|trees|elephants?|rhinos?|lions?|poach\w*|conservation|forests?|national parks?|biodiversity|gorillas?|deforestation)\b'; cats = 'National parks {1}|Wildlife {1}|Forests {1}|Nature reserves {0}|Conservation {0}'; help = 'park forest wildlife elephant'; tags = 'wildlife forest' }
  @{ rx = '\b(rugby|springboks?|scrum)\b'; cats = 'Rugby union {0}|Rugby union stadiums {0}|Sports venues {0}'; help = 'rugby stadium'; tags = 'sport' }
  @{ rx = '\b(cricket\w*|proteas|ODI|T20I?|wickets?|innings|batsm[ae]n|batters?|bowlers?|\d+[- ]runs?|Test (match|series|side|squad))\b'; cats = 'Cricket {0}|Cricket grounds {0}|Cricketers {1}|Sports venues {0}'; help = 'cricket ground stadium'; tags = 'sport' }
  @{ rx = '\b(football\w*|AFCON|CAF|league|striker|coach|stadium|goals?|FIFA|super eagles|bafana|harambee stars|black stars)\b'; cats = 'Association football {0}|Football {0}|Stadiums {0}|Football venues {0}|Association football venues {0}|Sports venues {0}'; help = 'football stadium match pitch'; tags = 'sport' }
  @{ rx = '\b(athlet\w*|judo\w*|karate|taekwondo|swimm(ing|ers?)|handball|volleyball|squash (players?|titles?|team|champion\w*)|Tour du \w+|marathon|runners?|olympic\w*|boxing|basketball|cycling|cyclists?|tennis|wrestl\w*|medals?)\b'; cats = 'Athletics {0}|Running {0}|Cycling {0}|Basketball {0}|Sports {0}|Sports venues {0}'; help = 'race runner stadium athletics cycling basketball'; tags = 'sport' }
  @{ rx = '\b(sports?)\b'; cats = 'Sports venues {0}|Stadiums {0}|Football venues {0}'; help = 'stadium arena ground sport'; tags = 'sport' }
  @{ rx = '\b(concerts?|music\w*|film\w*|festival|artists?|cultur\w*|heritage|museums?|theatre|books?|writers?|author|fashion|dance\w*|cinema|UNESCO)\b'; cats = 'Culture {1}|Museums {0}|Festivals {0}|Music {1}|Art {1}|Cultural heritage {1}|Libraries {0}'; help = 'museum festival music art culture'; tags = 'culture' }
  @{ rx = '\b(church\w*|mosques?|bishops?|pope|imams?|pilgrim\w*|religio\w*|hajj|mecca|christians?|muslims?|midnight mass|pray(s|ers?|ing))\b'; cats = 'Churches {0}|Mosques {0}|Religion {0}|Cathedrals {0}'; help = 'church mosque cathedral'; tags = 'religion' }
  @{ rx = '\b(protest\w*|demonstrat\w*|rall(y|ies)|unrest)\b'; cats = 'Parliament {1}|Squares {0}|Politics {1}'; help = 'parliament assembl square place'; tags = 'city government' }
  @{ rx = '\b(strik(e|es|ing|ers)|union|workers?|jobs?|wages?|labou?r|hiring|unemploy\w*)\b'; cats = 'Workers {0}|People at work {0}|Labor {0}|Trade unions {0}|Industry {0}'; help = 'worker work labour factory trader'; tags = 'work factory' }
  @{ rx = '\b(women|girls|gender|mothers?|child(ren)?|youth|young people)\b'; cats = 'Women {0}|Women {1}|Youth {0}'; help = 'women girl youth'; tags = 'work market' }
  @{ rx = '\b(diplomat\w*|embass(y|ies)|summit|foreign minister|African Union|ECOWAS|SADC|bilateral|visas?|UN|United Nations|Security Council)\b'; cats = 'Foreign relations {1}|Government buildings {0}|Politics {1}|Embassies {0}'; help = 'summit minister flag government'; tags = 'government' }
  @{ rx = '\b(president\w*|minist\w*|government|cabinet|treasury|budget|tax\w*|revenue|county|governors?|civil servants?|corruption|anti-corruption|audit\w*|party|coalition|opposition)\b'; cats = 'Government buildings {0}|Ministries {1}|Politics {1}|Government {1}'; help = 'government ministry treasury building office'; tags = 'government' }
)
$byTopic = @{ Business = 'company'; Economy = 'company'; Politics = 'government'; Health = 'hospital'; Education = 'school'; Agriculture = 'farm'; Sport = 'sport'; Climate = 'climate'; Tech = 'tech'; Culture = 'culture'; Security = 'police'; Energy = 'energy'; Travel = 'tourism' }

$collections = @{}
# The newest photos in one collection, up to 100.
function Get-Collection([string]$Name) {
  if ($collections.ContainsKey($Name)) { return , $collections[$Name] }
  $all = New-Object System.Collections.Generic.List[object]
  $q = @{ action = 'query'; generator = 'categorymembers'; gcmtitle = "Category:$Name"; gcmtype = 'file'; gcmlimit = '100'; gcmsort = 'timestamp'; gcmdir = 'desc' } + $imageFields
  foreach ($x in (Read-Photos (Invoke-Wiki 'commons.wikimedia.org' $q))) { $x | Add-Member from $Name; $x | Add-Member direct $false; $all.Add($x) }
  $collections[$Name] = $all
  return , $all
}
$known = @{}
# Which of these collections exist, and how many files and sub-collections each has.
function Get-Existing([string[]]$Names) {
  $ask = @($Names | Where-Object { -not $known.ContainsKey($_) } | Select-Object -Unique)
  foreach ($b in @(Split-Batch $ask 50)) {
    foreach ($n in $b) { $known[$n] = $null }
    $a = Invoke-Wiki 'commons.wikimedia.org' @{ action = 'query'; prop = 'categoryinfo'; titles = (($b | ForEach-Object { "Category:$_" }) -join '|') }
    if (-not $a) { continue }
    foreach ($p in $a.query.pages) { if ($p.PSObject.Properties['categoryinfo']) { $known[($p.title -replace '^Category:', '')] = $p.categoryinfo } }
  }
  return @($Names | Where-Object { $known[$_] })
}
$subCollections = @{}
# The sub-collections of one, biggest first, with their sizes, in one request.
function Get-SubCollections([string]$Name) {
  if ($subCollections.ContainsKey($Name)) { return $subCollections[$Name] }
  $s = @()
  $a = Invoke-Wiki 'commons.wikimedia.org' @{ action = 'query'; generator = 'categorymembers'; gcmtitle = "Category:$Name"; gcmtype = 'subcat'; gcmlimit = '200'; prop = 'categoryinfo' }
  if ($a -and $a.PSObject.Properties['query']) {
    foreach ($p in $a.query.pages) {
      $n = $p.title -replace '^Category:', ''
      if (-not $p.PSObject.Properties['categoryinfo']) { continue }
      $known[$n] = $p.categoryinfo
      # Never history, lists of people, or the dead.
      if ($somebody.IsMatch($n) -or $n -match '(?i)(histor|\b1[89]\d\d|\b200\d|maps|logos|flags|stamps|deaths|cemeter|by (name|photographer|artist)|people of|alumni|videos|audio|demolished|former|ruins|colonial|diagram|plans of|SVG|coats of arms)') { continue }
      $s += $n
    }
  }
  $s = @($s | Sort-Object { - [int]$known[$_].files }, { $_ })
  $subCollections[$Name] = $s
  return $s
}

# --- 1. The stories --------------------------------------------------------------------
$state = [IO.File]::ReadAllText((Join-Path $Root 'data/briefs-state.json'), $utf8) | ConvertFrom-Json
$wanted = @($Only -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$stories = New-Object System.Collections.Generic.List[object]
foreach ($c in $state.byCountry.PSObject.Properties) {
  if ($wanted.Count -and $wanted -notcontains $c.Name) { continue }
  if (-not $land.ContainsKey($c.Name)) { continue }
  foreach ($b in $c.Value) {
    if (-not $b.articleId -or -not $b.headline) { continue }
    $stories.Add([pscustomobject]@{ id = [string]$b.articleId; cc = $c.Name; headline = [string]$b.headline; dek = [string]$b.dek; body = (@($b.paragraphs) -join ' '); topic = [string]$b.topic; score = [double]$b.editorialScore; names = $null; pick = $null })
  }
}

# --- Photos already given out ------------------------------------------------------------
$outPath = Join-Path $Root 'data/story-photos.json'
$usedPath = Join-Path $Root 'data/story-photos-used.json'
$today = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd')
# Every photo used in the last 45 days, a short mark for each, by day.
$ledger = [ordered]@{}
$usedAt = @{}
$usedOn = @{}
if (Test-Path $usedPath) {
  $limit = (Get-Date).ToUniversalTime().AddDays(-45).ToString('yyyy-MM-dd')
  $old = [IO.File]::ReadAllText($usedPath, $utf8) | ConvertFrom-Json
  foreach ($d in $old.PSObject.Properties) { if ($d.Name -ge $limit) { $ledger[$d.Name] = @($d.Value); foreach ($m in $d.Value) { $usedAt[$m] = $true; $usedOn[$m] = $d.Name } } }
}
# Photos turned down by eye: one file name to a line, never used again.
$neverUse = Get-NeverMarks $Root
foreach ($m in $neverUse.Keys) { $usedAt[$m] = $true }
# A story that stays in the edition keeps its photo.
$kept = [ordered]@{}
if (Test-Path $outPath) {
  $here = @{}; foreach ($s in $stories) { $here[$s.id] = $true }
  $old = [IO.File]::ReadAllText($outPath, $utf8) | ConvertFrom-Json
  foreach ($e in $old.PSObject.Properties) { if ($here[$e.Name] -or $wanted.Count) { if (-not (Test-KeepsPhoto $e.Value $neverUse)) { continue }; $kept[$e.Name] = $e.Value; $usedAt[(Get-Mark ([string]$e.Value.source))] = $true } }
}
$todo = @($stories | Where-Object { -not $kept.Contains($_.id) } | Sort-Object -Property @{ Expression = 'score'; Descending = $true }, id)

# --- 2. The names in each story, looked up on Wikipedia and Wikidata ----------------------
$nameRx = [regex]"(?:[A-Z][\w'.&-]*|[A-Z]{2,})(?:\s+(?:(?:of|the|for|and|de|du|des|la|le|el|al|da|do|dos)\s+){0,2}[A-Z][\w'.&-]*)*"
function Get-Names([string]$Text) {
  $found = New-Object System.Collections.Generic.List[string]
  $plain = (Get-Folded $Text) -replace "'s\b", ''
  foreach ($m in $nameRx.Matches($plain)) {
    $whole = $m.Value.Trim(" .'-&".ToCharArray())
    $words = @($whole -split '\s+')
    # The whole name, then without its first words ("Health Secretary Aden Duale"), then
    # without its last ones ("Transnet Freight Rail").
    for ($a = 0; $a -lt [Math]::Min($words.Count, 5); $a++) {
      for ($z = $words.Count - 1; $z -ge $a -and $z -ge $words.Count - 3; $z--) {
        if ($words.Count -gt 7 -and $z - $a -gt 6) { continue }
        $n = ($words[$a..$z] -join ' ')
        if ($n -cnotmatch '^[A-Z]' -or $n.Length -lt 3 -or $countryWords.Contains($n) -or $words[$z] -cmatch '^(of|the|for|and|de|du|la|le|el|al|da|do)$') { continue }
        if (-not $found.Contains($n)) { $found.Add($n) }
      }
    }
  }
  return , $found
}
$names = New-Object System.Collections.Generic.HashSet[string]
foreach ($s in $todo) {
  $inHead = Get-Names $s.headline
  $inText = Get-Names ($s.dek + ' . ' + $s.body)
  $s.names = @{ head = $inHead; text = $inText }
  foreach ($n in $inHead) { [void]$names.Add($n) }
  foreach ($n in $inText) { if ($n -match '\s' -or $n -cmatch '^[A-Z]{3,}$' -or $inHead.Contains($n) -or $s.dek.Contains($n)) { [void]$names.Add($n) } }
}
$entityOf = @{}
foreach ($b in @(Split-Batch (@($names) | Sort-Object) 50)) {
  $a = Invoke-Wiki 'en.wikipedia.org' @{ action = 'query'; titles = ($b -join '|'); redirects = '1'; prop = 'pageprops'; ppprop = 'wikibase_item|disambiguation' }
  if (-not $a -or -not $a.PSObject.Properties['query']) { continue }
  $to = @{}
  foreach ($k in 'normalized', 'redirects') { if ($a.query.PSObject.Properties[$k]) { foreach ($r in $a.query.$k) { $to[$r.from] = $r.to } } }
  $page = @{}
  foreach ($p in $a.query.pages) { if ($p.PSObject.Properties['pageprops'] -and $p.pageprops.PSObject.Properties['wikibase_item'] -and -not $p.pageprops.PSObject.Properties['disambiguation']) { $page[$p.title] = $p.pageprops.wikibase_item } }
  foreach ($n in $b) { $t = $n; for ($i = 0; $i -lt 3 -and $to.ContainsKey($t); $i++) { $t = $to[$t] }; if ($page.ContainsKey($t)) { $entityOf[$n] = [pscustomobject]@{ q = $page[$t]; title = $t } } }
}
$countryQ = New-Object System.Collections.Generic.HashSet[string]
foreach ($l in $land.Values) { [void]$countryQ.Add($l.q) }
$facts = @{}
$qs = @($entityOf.Values | ForEach-Object { $_.q } | Sort-Object -Unique | Where-Object { -not $countryQ.Contains($_) })
foreach ($b in @(Split-Batch $qs 40)) {
  $a = Invoke-Wiki 'www.wikidata.org' @{ action = 'wbgetentities'; ids = ($b -join '|'); props = 'claims' }
  if (-not $a) { continue }
  foreach ($e in $a.entities.PSObject.Properties) {
    $cl = $e.Value.claims
    $val = { param($p) if ($cl -and $cl.PSObject.Properties[$p]) { foreach ($x in $cl.$p) { if ($x.mainsnak.PSObject.Properties['datavalue']) { $v = $x.mainsnak.datavalue.value; if ($v -is [string]) { $v } elseif ($v.PSObject.Properties['id']) { $v.id } } } } }
    $facts[$e.Name] = [pscustomobject]@{ is = @(& $val 'P31'); country = @(& $val 'P17') + @(& $val 'P27') + @(& $val 'P495'); album = @(& $val 'P373' | Select-Object -First 1); image = @(& $val 'P18' | Select-Object -First 1); peopled = [bool]($cl -and $cl.PSObject.Properties['P1082']); dead = [bool]($cl -and $cl.PSObject.Properties['P570']) }
  }
}
# Kinds that make no picture: states, languages, peoples, names, days, illnesses, ideas.
$noPicture = 'Q6256', 'Q3624078', 'Q5107', 'Q34770', 'Q41710', 'Q101352', 'Q202444', 'Q12308941', 'Q11879590', 'Q47018901', 'Q573', 'Q577', 'Q12136', 'Q4167410', 'Q13406463', 'Q8142', 'Q11266439', 'Q7278', 'Q28640', 'Q4164871', 'Q11173', 'Q1656682', 'Q198', 'Q180684', 'Q82821', 'Q9174', 'Q16521', 'Q482994', 'Q11424', 'Q5398426', 'Q7725634', 'Q134556', 'Q11032', 'Q1110794', 'Q41298', 'Q35127', 'Q7889', 'Q4830453x'
function Get-Subjects($Story) {
  $out = New-Object System.Collections.Generic.List[object]
  $seen = @{}
  $rank = 0
  $plainHead = Get-Folded $Story.headline
  $plainDek = Get-Folded $Story.dek
  $plainBody = Get-Folded $Story.body
  foreach ($part in 'head', 'text') {
    foreach ($n in $Story.names[$part]) {
      if (-not $entityOf.ContainsKey($n)) { continue }
      $e = $entityOf[$n]
      if ($seen.ContainsKey($e.q) -or -not $facts.ContainsKey($e.q)) { continue }
      $seen[$e.q] = $true
      $f = $facts[$e.q]
      if (-not $f.is.Count -or @($f.is | Where-Object { $noPicture -contains $_ }).Count) { continue }
      $person = $f.is -contains 'Q5'
      $home1 = $f.country -contains $land[$Story.cc].q
      # From elsewhere, or from nowhere in particular: only when the headline is about it, and
      # only a full name or an acronym ("IMF"), so "Kenya" the first name never gets in.
      if (-not $home1 -and ($part -ne 'head' -or ($n -notmatch '\s' -and $n -cnotmatch '^[A-Z]{3,}$'))) { continue }
      if ($person -and $n -notmatch '\s' -and -not $home1) { continue }
      # A name in passing is not what the story is about: it is in the headline or the
      # summary, or the text comes back to it.
      $last = ($n -split ' ')[-1]
      $inDek = $plainDek.Contains($n) -or ($person -and $plainDek -cmatch ('\b' + [regex]::Escape($last) + '\b'))
      # "Gachagua names ..." is about Rigathi Gachagua, whose full name comes in the text.
      $surnamed = $person -and $home1 -and $plainHead -cmatch ('\b' + [regex]::Escape($last) + '\b')
      if ($part -ne 'head' -and -not $inDek -and -not $surnamed -and ([regex]::Matches($plainBody, '\b' + [regex]::Escape(($n -split ' ')[-1]) + '\b')).Count -lt 3) { continue }
      $rank++
      $out.Add([pscustomobject]@{ q = $e.q; name = ($e.title -replace '\s*\([^)]*\)$', '' -replace ',.*$', ''); person = $person; album = [string]($f.album | Select-Object -First 1); image = [string]($f.image | Select-Object -First 1); inHead = ($part -eq 'head' -or $surnamed); inDek = $inDek; isHome = $home1; rank = $rank })
    }
  }
  return , $out
}

# --- 3. Choosing ---------------------------------------------------------------------------
$takenLook = @{}
function Get-Look($Photo, [string]$Cc) { return $Cc + '|' + (($Photo.title -replace '[\d\W_]+', ' ').Trim().ToLowerInvariant()) + '|' + $Photo.credit }
$plainWords = [regex]'[a-z]{4,}'
$dull = @('with', 'from', 'after', 'over', 'into', 'their', 'that', 'this', 'says', 'will', 'more', 'than', 'have', 'been', 'were', 'they', 'about', 'which', 'year', 'years', 'million', 'billion', 'percent', 'africa', 'african', 'country', 'government', 'national', 'state', 'first', 'last', 'week', 'month', 'people', 'city', 'image', 'photo', 'photograph', 'picture', 'commons', 'file', 'view', 'taken', 'located')
function Get-Words([string]$Text) {
  $h = New-Object System.Collections.Generic.HashSet[string]
  foreach ($m in $plainWords.Matches((Get-Folded $Text).ToLowerInvariant())) { $w = $m.Value -replace '(ies)$', 'y' -replace '(?<=[a-z]{3})s$', ''; if ($dull -notcontains $w) { [void]$h.Add($w) } }
  return , $h
}
function Test-SaysName([string]$Title, [string[]]$Names) {
  $t = (Get-Folded $Title).ToLowerInvariant() -replace '[^a-z0-9]', ''
  foreach ($n in $Names) {
    $w = (Get-Folded $n).ToLowerInvariant() -replace '\([^)]*\)', ''
    if ($t.Contains(($w -replace '[^a-z0-9]', ''))) { return $true }
    $parts = @([regex]::Matches($w, '[a-z0-9]{3,}') | ForEach-Object { $_.Value } | Where-Object { $_ -notin 'the', 'and', 'for', 'des', 'del' })
    if ($parts.Count -ge 2 -and -not @($parts | Where-Object { -not $t.Contains($_) }).Count) { return $true }
  }
  return $false
}
function Measure-Photo($Photo, $StoryWords, $HelpWords, [bool]$Sad, [bool]$Person, [bool]$MustShow, [string]$Face, [string[]]$Named) {
  if ($usedAt.ContainsKey($Photo.mark)) { return -1 }
  if (-not $Person) {
    $who = ($Photo.title -replace '_', ' ') + ' | ' + $Photo.from + ' | ' + $Photo.cats
    if ($somebody.IsMatch($who) -or ($Sad -and $anybody.IsMatch($who)) -or $unrest.IsMatch($who)) { return -1 }
    if ($young.IsMatch(($Photo.title -replace '_', ' ') + ' | ' + $Photo.from)) { return -1 }
    if (-not $Named -and $HelpWords -notcontains 'stadium' -and $pitch.IsMatch(($Photo.title -replace '_', ' ') + ' | ' + $Photo.from)) { return -1 }
  } elseif (Test-Together $Photo.title) { return -1 }
  # What is named must be in the photo's own title: a bank's collection has its guests too.
  if ($Named -and -not (Test-SaysName $Photo.title $Named)) { return -1 }
  $ratio = $Photo.w / $Photo.h
  if ($Person -and $Face -and (Get-Folded $Photo.title) -notmatch ('(?i)' + [regex]::Escape((Get-Folded $Face)))) { return -1 }
  if (-not $Person -and ($ratio -lt 1.2 -or $ratio -gt 2.4)) { return -1 }
  if ($Sad -and $notOnHarm.IsMatch($Photo.title + ' ' + $Photo.about)) { return -1 }
  $age = (Get-Date).Year - $Photo.year
  $score = if ($age -le 3) { 30 } elseif ($age -le 6) { 24 } elseif ($age -le 9) { 14 } else { 4 }
  if ($Photo.prize) { $score += 14 }
  if ($Photo.w -ge 2400) { $score += 5 }
  if ($ratio -ge 1.3 -and $ratio -le 1.9) { $score += 6 }
  $words = Get-Words ($Photo.title + ' ' + $Photo.about + ' ' + ($Photo.cats -replace '\|', ' '))
  $hit = 0; foreach ($w in $StoryWords) { if ($words.Contains($w)) { $hit++ } }
  $score += [Math]::Min(24, $hit * 6)
  # Its own words, or its place in the subject's own collection ("Roads in Kenya"), but not
  # in a smaller one below it: a bank's collection also has the bank's farm visits.
  $own = (Get-Folded $(if ($Photo.from -match $loose) { $Photo.title } else { $Photo.title + ' ' + $Photo.about })).ToLowerInvariant()
  $shows = [bool]$Photo.direct
  foreach ($w in $HelpWords) { if ($w -and $own -match "\b$w") { $shows = $true; $score += 8; break } }
  # A photo that stands for a subject must say so in its own words, and be big and sharp.
  if ($MustShow -and (-not $shows -or $Photo.w -lt 1600)) { return -1 }
  # A name straight from the camera says nothing about what is on it.
  if ($Photo.title -match '^(IMG|DSC|DSCN|P\d|PXL|WA|\d)[\W_\d]*') { $score -= 8 }
  if ($Photo.title.Length -gt 110) { $score -= 4 }
  return $score
}
function Select-Best($Photos, $Story, $StoryWords, $HelpWords, [bool]$Sad, [bool]$Person, [bool]$MustShow, [string]$Face, [string[]]$Named) {
  $best = $null; $top = 0
  foreach ($p in $Photos) {
    $s = Measure-Photo $p $StoryWords $HelpWords $Sad $Person $MustShow $Face $Named
    if ($s -lt 0) { continue }
    if ($takenLook.ContainsKey((Get-Look $p $Story.cc))) { $s -= 25 }
    if ($s -gt $top) { $top = $s; $best = $p }
  }
  if (-not $best) { return $null }
  return [pscustomobject]@{ photo = $best; score = $top }
}
# A photo that stands for a subject comes from a general collection ("Roads in Kenya",
# "Police of Uganda"). One institution's own ("Busitema University" below "Universities in
# Uganda") only when the story names it: it came up beside Makerere's (24 Dec 2026).
function Select-General($Photos, [string]$Place, [string]$Text) {
  $of = '\bof (the )?' + [regex]::Escape(((Get-Folded $Place) -replace '^the ', '')) + '\b'
  $t = (Get-Folded $Text).ToLowerInvariant()
  return @($Photos | Where-Object {
      $f = (Get-Folded $_.from) -replace '\s*\([^)]*\)$', ''
      $f -match '\S in \S' -or $f -match $of -or $t.Contains(($f -replace ',.*$', '').ToLowerInvariant())
    })
}
# Collections named for an idea hold all sorts; a photo there has to say what it shows.
$loose = '^(Economy|Government of|Politics|Companies|Culture|Law|Education|Health|Healthcare|Health care|Medicine|Industry|Energy|Technology|Information technology|Internet|Trade|Commerce|Retail|Foreign relations|Religion|Money|Labor|Housing|Tourism|Transport|Climate|Conservation|People|Women|Art|Music)\b'
function Get-Pool([string]$Place, $Subject, [bool]$City) {
  # The collections for one subject in one place, with a level of sub-collections.
  $in = "in $Place"; $of = "of $Place"
  $cats = @($Subject.cats.Replace('{0}', $in).Replace('{1}', $of) -split '\|')
  $all = New-Object System.Collections.Generic.List[object]
  $asked = 0
  foreach ($c in (Get-Existing $cats)) {
    if ($asked -ge 5 -or $all.Count -ge 40) { break }
    if ([int]$known[$c].files -gt 0) { $asked++; foreach ($x in (Get-Collection $c)) { if ($c -notmatch $loose) { $x.direct = $true }; $all.Add($x) } }
    if ([int]$known[$c].subcats -gt 0 -and $all.Count -lt 30 -and -not $City) {
      # Below "Economy of Ethiopia" there is farming, and below "Police of South Africa" one
      # officer's own collection: a smaller one has to name the subject or the country.
      $say = '\b(' + ($Subject.help -replace ' ', '|') + ')'
      foreach ($s in (Get-SubCollections $c | Where-Object { $_ -match $say -or ($c -notmatch $loose -and $_.Contains(($Place -replace '^the ', ''))) } | Select-Object -First 3)) {
        if ([int]$known[$s].files -gt 0) { $asked++; foreach ($x in (Get-Collection $s)) { $all.Add($x) } }
      }
    }
  }
  return , $all
}
# What each story is about, worked out first, so that every collection name the run may need
# is checked 50 at a time.
$need = New-Object System.Collections.Generic.HashSet[string]
foreach ($s in $todo) {
  $find = { param($t) $subjects | ForEach-Object { $m = [regex]::Match($t, $_.rx, 'IgnoreCase'); if ($m.Success) { [pscustomobject]@{ at = $m.Index; it = $_ } } } | Sort-Object at | ForEach-Object { $_.it } }
  # What the headline is about decides; the summary only when the headline names no subject.
  $about = @(& $find $s.headline)
  if (-not $about.Count) { $about = @(& $find $s.dek) }
  if ($byTopic[$s.topic] -and -not $harm.IsMatch($s.headline + ' ' + $s.dek)) { $about += @($subjects | Where-Object { $byTopic[$s.topic] -match $_.rx } | Select-Object -First 1) }
  # A player hurt in a cup game is sport, not a hospital.
  if ($s.topic -eq 'Sport') { $about = @($about | Where-Object { $_.help -match 'stadium' }) }
  $s | Add-Member about @($about | Select-Object -First 3)
  $s | Add-Member named (Get-Subjects $s)
  foreach ($a in $s.about) { foreach ($c in ($a.cats.Replace('{0}', 'in ' + $land[$s.cc].name).Replace('{1}', 'of ' + $land[$s.cc].name) -split '\|')) { [void]$need.Add($c) } }
}
[void](Get-Existing @($need))
$pools = @{}
$facesToday = @{}
# One collection serves one story of a country a day: on 25 Dec 2026 "Government buildings in
# Bissau" gave two stories the same palace, under two names. The library serves the others.
$fromToday = @{}
function Get-Unshown($Photos, $Story) {
  return @($Photos | Where-Object { $_ -and (-not $fromToday.ContainsKey("$($Story.cc)|$($_.from)") -or $fromToday["$($Story.cc)|$($_.from)"] -eq $Story.id) })
}
# Step 'named': the person or body the story names, or its subject in the town it names. Step
# 'general': its subject anywhere in the country, or a view of the town.
function Set-Picks($List, [string]$Step) {
foreach ($s in $List) {
  $text = $s.headline + ' ' + $s.dek
  $sad = $harm.IsMatch($text)
  # An obituary shows the person it is about.
  $obituary = $s.headline -match '\b(dies|has died|dead)\b.*\b(aged?|at) \d{2,3}\b' -and $text -notmatch '(?i)\b(kill|shot|shoot|murder|attack|crash|bomb|stabb)'
  $storyWords = Get-Words $text
  $whole = $text + ' ' + $s.body
  foreach ($w in (Get-Words ($land[$s.cc].name + ' ' + $land[$s.cc].people))) { [void]$storyWords.Remove($w) }
  $about = @($s.about | Where-Object { -not $sad -or $calm.IsMatch($_.cats) })
  # Without a photo of the one who died there is none.
  if ($obituary) { $about = @() }
  if ($grave.IsMatch($text)) { $about = @($about | Where-Object { $_.cats -match '^(Court|Police)' }) }
  $help = @($about | Select-Object -First 1 | ForEach-Object { $_.help -split ' ' })
  $choice = $null; $why = ''; $shown = ''; $person = $false; $face = ''
  $named = $s.named
  $towns = New-Object System.Collections.Generic.List[string]
  foreach ($n in $named) {
    if ($sad -and $n.person -and -not ($obituary -and $n.inHead)) { continue }
    # A headline names the long dead for what is called after them: "OR Tambo" is an airport.
    if ($n.person -and $facts[$n.q].dead -and -not $obituary) { continue }
    if ($choice -and -not $n.inHead) { break }
    if (-not $n.album) { continue }
    # A town, a district or a province: it says where, not what.
    $place = -not $n.person -and ($facts[$n.q].peopled -or @($facts[$n.q].is | Where-Object { $_ -in 'Q515', 'Q1549591', 'Q5119', 'Q486972', 'Q3957', 'Q532', 'Q7930989', 'Q1093829', 'Q15284', 'Q200250', 'Q174844', 'Q1637706', 'Q702492', 'Q56061', 'Q10864048', 'Q3917124', 'Q134390', 'Q123705', 'Q188509' }).Count -gt 0)
    if ($place) { if ($n.inHead -or $n.inDek) { $towns.Add($n.album) }; continue }
    if ($Step -ne 'named') { continue }
    # A face already in today's edition gives way to the story's subject, when that has a photo.
    if ($n.person -and $facesToday.ContainsKey($n.q) -and $about.Count) { continue }
    $album = Get-Collection $n.album
    if (-not $n.person -and -not $n.isHome) { $album = @($album | Where-Object { $seat.IsMatch($_.title) }) }
    $got = Select-Best $album $s $storyWords $help $sad $n.person $false $(if ($n.person) { ($n.name -split ' ')[-1] } else { '' }) $(if ($n.person) { @() } else { @($n.name, $n.album) })
    if (-not $got) { continue }
    $worth = $got.score + $(if ($n.inHead) { 60 } else { 25 }) - 3 * $n.rank
    if (-not $choice -or $worth -gt $choice.score) { $choice = [pscustomobject]@{ photo = $got.photo; score = $worth }; $why = 'named'; $shown = $n.name; $person = $n.person; $face = $(if ($n.person) { $n.q } else { '' }) }
  }
  # A town the story names, showing the story's subject there ("Roads in Mombasa").
  if (-not $choice -and $Step -eq 'named') {
    foreach ($t in ($towns | Select-Object -First 2)) {
      foreach ($a in ($about | Select-Object -First 2)) {
        $key = "$t|$($a.cats)"
        if (-not $pools.ContainsKey($key)) { $pools[$key] = Get-Pool $t $a $true }
        $got = Select-Best (Get-Unshown (Select-General $pools[$key] $t $whole) $s) $s $storyWords ($a.help -split ' ') $sad $false $true
        if ($got -and (-not $choice -or $got.score -gt $choice.score)) { $choice = $got; $why = "town: $t" }
      }
    }
  }
  if (-not $choice -and $Step -eq 'named') { continue }
  # The story's subject anywhere in its country.
  foreach ($a in ($about | Select-Object -First 3)) {
    if ($choice) { break }
    $key = "$($s.cc)|$($a.cats)"
    if (-not $pools.ContainsKey($key)) { $pools[$key] = Get-Pool $land[$s.cc].name $a $false }
    $got = Select-Best (Get-Unshown (Select-General $pools[$key] $land[$s.cc].name $whole) $s) $s $storyWords ($a.help -split ' ') $sad $false $true
    if ($got -and $got.score -ge 24) { $choice = $got; $why = 'subject: ' + ($a.cats -split '\|')[0].Replace('{0}', '').Replace('{1}', '').Trim() }
  }
  # The town itself, last; never beside children hurt or abused.
  if (-not $choice -and -not $grave.IsMatch($text)) {
    foreach ($t in ($towns | Select-Object -First 2)) {
      $view = @{ cats = 'Skylines {1}|Views {1}|Streets {0}|Markets {0}'; help = '' }
      $key = "$t|view"
      if (-not $pools.ContainsKey($key)) { $pools[$key] = Get-Pool $t $view $true }
      $got = Select-Best (Get-Unshown @($pools[$key] | Where-Object { $cityView.IsMatch($_.title) }) $s) $s $storyWords @() $sad $false
      if ($got) { $choice = $got; $why = "view: $t"; break }
    }
  }
  if (-not $choice) { continue }
  $p = $choice.photo
  if ($face) { $facesToday[$face] = $true }
  if ($why -ne 'named') { $fromToday["$($s.cc)|$($p.from)"] = $s.id }
  $usedAt[$p.mark] = $true
  $ledger[$today] = @($ledger[$today]) + @($p.mark) | Where-Object { $_ }
  $takenLook[(Get-Look $p $s.cc)] = $true
  # The caption says what the photo shows: the name, or the collection it comes from
  # ("Roads in Kenya"). File names are too often a camera's or in another language.
  $says = if ($shown) { $shown } else { $p.from -replace '\s*\([^)]*\)$', '' }
  $credit = $p.credit -replace '\s*\((talk|contribs)\)', ''
  if (-not $credit -or $credit.Length -gt 60) { $credit = if ($credit) { $credit.Substring(0, 57).Trim() + '...' } else { 'Wikimedia Commons' } }
  $s.pick = [pscustomobject][ordered]@{ subject = $says; year = $p.year; credit = $credit; license = $p.licence; licenseUrl = $p.licenceUrl; source = $p.source; url = ($p.thumb -replace '\?.*$', ''); w = $p.w; h = $p.h; shape = $(if ($person -and $p.w / $p.h -lt 1.2) { 'portrait' } else { 'wide' }) }
  $s | Add-Member why ($why + ' ' + [int]$choice.score) -Force
  $s | Add-Member isPerson ([bool]$person) -Force
  $s | Add-Member harm ([bool]$sad) -Force
  $kept[$s.id] = $s.pick
}
}

# --- 4. The photo editor -----------------------------------------------------------------------
# Words cannot say whether a photo is blurred, or shows a wall. A free Google model that sees
# looks at each choice as a photo editor would; what it turns down is chosen again, twice at
# most. On 24 Dec 2026, 286 choices were judged by eye: half of those made from the subject
# alone ("Government buildings in Kenya") were wrong. Of the 155 it let through that day, 22
# showed a stranger's face: so a second model looks for those (Get-FaceFaults, photo-tools.ps1).
$eyes = @('gemini-3.1-flash-lite', 'gemini-3.5-flash-lite', 'gemma-4-31b-it')
$editorSays = @'
You are the photo editor of a serious daily newspaper. For each number you get a headline, its summary, a caption and one picture. It is a file photo: it does not claim to show the event, but it must suit the story. Look at the picture itself, never only at the caption, and judge each number alone. Answer all of these for every number:
- shows: what can be seen in the picture, in at most ten words.
- kind: "photo" for an ordinary photograph of a real scene, taken on the ground or from a plane or drone. Otherwise "satellite", "diagram", "map", "drawing", "document", "screen" or "museum piece".
- child: true if the face of a child or teenager can be seen, also in a classroom or a group.
- face: true if an adult's face is clear enough that a friend would know who it is. A big crowd, and people far off or turned away, are false.
- people: true if anybody at all can be seen.
- other: true if the picture is of one particular organisation, company, bank, school, hospital, park, airport or club that the headline and summary do not name.
- poor: true if it is blurred, very dark, crooked, badly cropped or black-and-white, or mostly a wall, a sign, plants, sky or empty ground.
- mood: true if its mood is wrong: cheerful beside harm, a disaster beside ordinary news, or insulting to the people in the story.
- fit: 5 = it shows the very person, place or body in the story; 4 = it plainly shows the story's subject in that country; 3 = a loose link a reader would have to guess; 2 or 1 = none. A power station beside shop queues, a farm beside butchers, a harbour beside an ambassador are 2.
Answer with JSON only: {"photos":[{"n":1,"shows":"...","kind":"photo","child":false,"face":false,"people":true,"other":false,"poor":false,"mood":false,"fit":4}]}
'@
# The model says what it sees; the rules are applied here. On 24 Dec 2026 a plain yes or no let
# one weak photo in four through, and with a score added also a canal diagram, a satellite
# image and two classrooms of children. An answer that leaves something out is a no.
# Returns what is wrong with the photo, or nothing.
function Get-Fault($Verdict, [bool]$Person = $false, [bool]$Harm = $false) {
  $says = { param($n) ([string]$Verdict.$n).Trim().ToLowerInvariant() }
  foreach ($n in 'kind', 'child', 'face', 'people', 'other', 'poor', 'mood', 'fit') { if (-not (& $says $n)) { return "no answer on $n" } }
  if ((& $says 'kind') -ne 'photo') { return 'not a photo: ' + (& $says 'kind') }
  foreach ($n in 'child', 'poor', 'mood') { if ((& $says $n) -ne 'false') { return $n } }
  # The named person is meant to be seen; anybody else is not.
  if (-not $Person) {
    foreach ($n in 'face', 'other') { if ((& $says $n) -ne 'false') { return $n } }
    if ($Harm -and (& $says 'people') -ne 'false') { return 'people beside harm' }
  }
  $fit = 0
  if (-not [int]::TryParse((& $says 'fit'), [ref]$fit) -or $fit -lt 4) { return 'fit ' + (& $says 'fit') }
  return ''
}
function Get-Verdicts($Batch, [string]$Key) {
  $parts = New-Object System.Collections.Generic.List[object]
  $n = 0
  foreach ($s in $Batch) {
    $n++
    $bytes = Get-Picture $s.pick.url
    $parts.Add(@{ type = 'text'; text = "Number $n. Headline: $($s.headline) Summary: $($s.dek) Caption: File photo: $($s.pick.subject), $($s.pick.year)" })
    if ($bytes) { $parts.Add(@{ type = 'image_url'; image_url = @{ url = 'data:image/jpeg;base64,' + [Convert]::ToBase64String($bytes) } }) } else { $parts.Add(@{ type = 'text'; text = '(no picture came; answer kind none)' }) }
  }
  $answer = Invoke-Google $eyes $editorSays $parts.ToArray() $Key
  return @($answer.photos | Where-Object { $_ })
}
$eyeKey = ([string]$env:GEMINI_API_KEY).Trim()
$script:askUntil = [datetime]::UtcNow.AddMinutes($MaxMinutes + 14 - $clock.Elapsed.TotalMinutes)
$script:askGap = 4.2
# Looks at every choice in the list. One turned down is chosen again, twice at most, and goes
# when the last is no better. So does what nobody could look at, unless it is the portrait of
# the person the story names: the library has something for every country.
function Test-Picks($List, [string]$Step) {
  $look = @($List | Where-Object { $_.pick })
  for ($round = 1; $round -le 3 -and $look.Count; $round++) {
    $again = New-Object System.Collections.Generic.List[object]
    $seen = 0
    foreach ($b in @(Split-Batch $look 6)) {
      $b = @($b)
      $fault = @{}; $shows = @{}
      foreach ($s in $b) { $fault[$s.id] = $(if ($s.isPerson) { '' } else { 'nobody looked at it' }) }
      if ($eyeKey -and $clock.Elapsed.TotalMinutes -lt $MaxMinutes + 8) {
        $peopled = New-Object System.Collections.Generic.List[object]
        foreach ($v in @(Get-Verdicts $b $eyeKey)) {
          $at = [int]$v.n - 1
          if ($at -lt 0 -or $at -ge $b.Count) { continue }
          $s = $b[$at]; $seen++
          $fault[$s.id] = Get-Fault $v $s.isPerson $s.harm
          $shows[$s.id] = [string]$v.shows
          if (-not $fault[$s.id] -and -not $s.isPerson -and ([string]$v.people) -ne 'false' -and -not $peopled.Contains($s)) { $peopled.Add($s) }
        }
        if ($peopled.Count) {
          $faces = Get-FaceFaults @($peopled | ForEach-Object { $_.pick.url }) $eyeKey
          for ($i = 0; $i -lt $peopled.Count; $i++) { $fault[$peopled[$i].id] = $faces[$i] }
        }
      }
      foreach ($s in $b) {
        if (-not $fault[$s.id] -and (Test-Gone $s.pick.url)) { $fault[$s.id] = 'too heavy for a phone, or gone' }
        if (-not $fault[$s.id]) { continue }
        Write-Host ("[eyes] no: {0} | {1} | {2} | {3}" -f $s.headline, $s.pick.subject, $fault[$s.id], $shows[$s.id])
        $kept.Remove($s.id); $s.pick = $null; $again.Add($s)
      }
    }
    Write-Host ("[eyes] {0}, round {1}: {2} of {3} looked at, {4} turned down" -f $Step, $round, $seen, $look.Count, $again.Count)
    if ($round -ge 3 -or -not $seen) { break }
    Set-Picks $again $Step
    $look = @($again | Where-Object { $_.pick })
  }
}

# Saved after every country, so a run stopped at its time limit keeps what it found. One
# story to a line, so a day's change reads as one.
function Save-Photos {
  $lines = foreach ($k in $kept.Keys) { (ConvertTo-Json $k) + ':' + ($kept[$k] | ConvertTo-Json -Depth 4 -Compress) }
  [IO.File]::WriteAllText($outPath, "{`n" + (@($lines) -join ",`n") + "`n}`n", $utf8)
  $days = foreach ($d in $ledger.Keys) { (ConvertTo-Json $d) + ':[' + ((@($ledger[$d]) | ForEach-Object { '"' + $_ + '"' }) -join ',') + ']' }
  [IO.File]::WriteAllText($usedPath, "{`n" + (@($days) -join ",`n") + "`n}`n", $utf8)
}

# --- 5. The paper's own library ----------------------------------------------------------------
# Every story gets a picture (owner, 24 Dec 2026). In their country's library
# (build-photo-library.ps1) every photo has been looked at already and says what it shows. A
# free Google model reads the stories and the list like a picture desk would; without it the
# tags decide. The rules below hold for both. When nothing suits, a plain view of the country,
# never a wrong subject. When a country has used up its library, the photo shown longest ago
# comes back.
$plainTags = 'city', 'landscape', 'village', 'coast', 'road'
# The caption is the collection's name: "Markets in Chad". "2025 in the Gambia" and "Quality
# images of Kenya" say only where: "The Gambia", "Kenya".
function Get-Caption([string]$From) {
  $c = $From -replace '\s*\([^)]*\)$', ''
  # Wikimedia's own competitions and yearly drawers: "Wiki Loves Africa 2026 in Nigeria",
  # "2024 photographs of Cape Verde", "2026 from plane in Egypt". The place is what counts.
  $c = $c -replace '^Wiki\s?\w.*?\d{4}\s+(in|au|en|of)\s+(?=\p{Lu})', ''
  $c = $c -replace '^((January|February|March|April|May|June|July|August|September|October|November|December) )?\d{4}s? ((photographs|images|pictures) of|from plane in|in|at) ', ''
  $c = $c -replace '^((Quality|Featured|Valued) (images|pictures) of|Geography of|Society of|Nature of) ', ''
  if ($From -match '^(\d{4} from plane in|Aerial photographs of) ') { $c = ($c -replace '^Aerial photographs of ', '') + ' from the air' }
  if (-not $c) { return $From }
  return $c.Substring(0, 1).ToUpperInvariant() + $c.Substring(1)
}
# May this photo stand beside this story at all? Returns why not, or nothing.
function Get-LibraryBar($Photo, [string]$Text, [bool]$Sad, [bool]$Grave) {
  $t = (Get-Folded $Text).ToLowerInvariant()
  # One company's or one school's picture only beside a story that names it.
  $name = (Get-Folded ([string]$Photo.name)).ToLowerInvariant().Trim()
  if ($name -and -not $t.Contains($name)) { return 'names somebody else' }
  $says = [string]$Photo.shows + ' | ' + $Photo.from + ' | ' + [Uri]::UnescapeDataString([string]$Photo.source)
  if ($unrest.IsMatch(($says -replace '[_-]', ' '))) { return 'a protest of another day' }
  if ($Sad) {
    if ($Photo.people) { return 'people beside harm' }
    if ($Photo.mood -eq 'cheerful') { return 'cheerful beside harm' }
    if (@($Photo.tags | Where-Object { $_ -in 'sport', 'tourism', 'culture' }).Count) { return 'leisure beside harm' }
  } elseif ($Photo.mood -eq 'grim') { return 'grim beside ordinary news' }
  if ($Grave -and -not @($Photo.tags | Where-Object { $_ -in 'court', 'police', 'government', 'city' }).Count) { return 'not beside abuse' }
  return ''
}
# Taken off Wikimedia since it went into the library, or far too heavy for a phone? A photo of
# Harare weighed 569 KB at an inch wide, most of it data nobody sees; of 242 others at full
# width none was over 408 KB (25 Dec 2026). Only a plain "not there" counts: a
# slow or busy answer does not cost a story its picture. After three of those in a row it
# stops asking: 240 photos at 15 seconds each would cost the night its time.
$script:mute = 0
function Test-Gone([string]$Url) {
  if ($script:mute -ge 3) { return $false }
  try { $r = Invoke-WebRequest -Uri $Url -Method Head -UserAgent $Agent -UseBasicParsing -TimeoutSec 15; $script:mute = 0; return ([long](@($r.Headers['Content-Length'])[0]) -gt 480000) }
  catch { $code = 0; try { $code = [int]$_.Exception.Response.StatusCode } catch { }; if ($code -eq 404 -or $code -eq 410) { $script:mute = 0; return $true }; $script:mute++; return $false }
}
# How well its tags and words suit the story. Under 20 it says nothing about it.
function Measure-Library($Photo, [string[]]$Tags, $StoryWords) {
  $score = 0
  $have = @($Photo.tags)
  for ($i = 0; $i -lt $Tags.Count; $i++) {
    $at = [Array]::IndexOf($have, $Tags[$i])
    if ($at -lt 0) { continue }
    $score = [Math]::Max($score, 44 - 7 * $i - 6 * $at)
  }
  $words = Get-Words ([string]$Photo.shows + ' ' + $Photo.from + ' ' + ([Uri]::UnescapeDataString([string]$Photo.source) -replace '^.*File:', '' -replace '_', ' '))
  $hit = 0; foreach ($w in $StoryWords) { if ($words.Contains($w)) { $hit++ } }
  $score += [Math]::Min(27, 9 * $hit)
  if ($score -lt 20) { return $score }
  $age = (Get-Date).Year - [int]$Photo.year
  return $score + 3 * [int]$Photo.score + $(if ($age -le 3) { 6 } elseif ($age -le 6) { 3 } else { 0 }) + $(if ($Photo.eye) { 6 } else { 0 })
}
$deskSays = @'
You are the picture desk of a serious daily newspaper. You get news stories from one country and a numbered list of file photos taken there. A file photo does not claim to show the event; it must suit the story, and no reader may be misled or offended by it.
For each story give up to four photos, best first, each with a fit:
5 = it shows the very place or body in the story; 4 = it plainly shows the story's subject; 3 = a link a reader sees at once; below 3 do not list it.
A power station beside shop queues, a farm beside butchers, a port beside an ambassador, a school beside a bank are not a fit. If nothing fits, give an empty list.
Answer with JSON only: {"stories":[{"story":1,"photos":[{"photo":17,"fit":4},{"photo":3,"fit":3}]}]}
'@
$script:given = 0; $script:plain = 0; $script:back = 0
# Gives the stories without a picture one from the library. The first time only what plainly
# shows a story's subject ($Strong); the second time the best there is.
function Use-Library($List, [bool]$Strong) {
  $tenDays = (Get-Date).ToUniversalTime().AddDays(-10).ToString('yyyy-MM-dd')
  foreach ($g in @($List | Where-Object { -not $_.pick } | Group-Object cc)) {
    $cc = $g.Name
    $lib = (Read-Library $Root $cc).photos.ToArray()
    $all = @($lib | Where-Object { -not $neverUse.ContainsKey($_.mark) -and -not $inEdition.ContainsKey($_.mark) })
    if (-not $all.Count) { continue }
    $fresh = @($all | Where-Object { -not $usedAt.ContainsKey($_.mark) })
    # Too few left: those shown longest ago come back, as many as are needed.
    if ($fresh.Count -lt 3 * $g.Count) { $fresh += @($all | Where-Object { $usedAt.ContainsKey($_.mark) } | Sort-Object { [string]$usedOn[$_.mark] } | Select-Object -First (3 * $g.Count - $fresh.Count + 6)) }
    $offers = New-Object System.Collections.Generic.List[object]
    foreach ($s in $g.Group) {
      $text = $s.headline + ' ' + $s.dek
      $s | Add-Member sad ($harm.IsMatch($text)) -Force
      $s | Add-Member bad ($grave.IsMatch($text)) -Force
      $words = Get-Words $text
      foreach ($w in (Get-Words ($land[$cc].name + ' ' + $land[$cc].people))) { [void]$words.Remove($w) }
      $tags = @($s.about | ForEach-Object { $_.tags -split ' ' } | Select-Object -Unique)
      $s | Add-Member rated @($fresh | Where-Object { -not (Get-LibraryBar $_ ($text + ' ' + $s.body) $s.sad $s.bad) } | ForEach-Object { [pscustomobject]@{ photo = $_; score = (Measure-Library $_ $tags $words) } } | Sort-Object { -$_.score }) -Force
    }
    # The desk is asked once. It reads at most 90 lines: the best of each story, then the rest.
    if ($Strong -and $eyeKey -and $clock.Elapsed.TotalMinutes -lt $MaxMinutes + 14) {
      $list = New-Object System.Collections.Generic.List[object]
      $listed = @{}
      for ($i = 0; $i -lt 90 -and $list.Count -lt 90; $i++) { foreach ($s in $g.Group) { if ($i -lt $s.rated.Count) { $p = $s.rated[$i].photo; if (-not $listed.ContainsKey($p.mark)) { $listed[$p.mark] = $true; $list.Add($p) } } } }
      $ask = "Country: $($land[$cc].name)`n`nStories:`n"
      $n = 0; foreach ($s in $g.Group) { $n++; $ask += "$n. $($s.headline) $($s.dek)`n" }
      $ask += "`nPhotos:`n"
      $n = 0; foreach ($p in $list) { $n++; $ask += "$n. $($p.shows) | $($p.from -replace '_', ' ') | $($p.year)`n" }
      $answer = Invoke-Google $eyes $deskSays @(@{ type = 'text'; text = $ask }) $eyeKey
      foreach ($a in @($answer.stories)) {
        $at = [int]$a.story - 1
        if (-not $a -or $at -lt 0 -or $at -ge $g.Count) { continue }
        $s = @($g.Group)[$at]
        $says = New-Object System.Collections.Generic.List[object]
        foreach ($c in @($a.photos)) {
          $i = [int]$c.photo - 1
          if (-not $c -or $i -lt 0 -or $i -ge $list.Count -or [int]$c.fit -lt 3) { continue }
          $says.Add([pscustomobject]@{ mark = $list[$i].mark; fit = [int]$c.fit; score = 1000 * [int]$c.fit - 10 * $says.Count })
        }
        $s | Add-Member desk $says.ToArray() -Force
      }
    }
    foreach ($s in $g.Group) {
      foreach ($d in @($s.desk)) {
        if (-not $d -or ($Strong -and $d.fit -lt 4)) { continue }
        $r = @($s.rated | Where-Object { $_.photo.mark -eq $d.mark })
        if ($r.Count) { $offers.Add([pscustomobject]@{ story = $s; photo = $r[0].photo; score = $d.score; why = "library, desk $($d.fit)" }) }
      }
      # Without a word from the desk the tags decide: its first subject, not a side issue.
      if ($Strong) {
        if ($null -eq $s.desk) { foreach ($r in @($s.rated | Where-Object { $_.score -ge 52 } | Select-Object -First 12)) { $offers.Add([pscustomobject]@{ story = $s; photo = $r.photo; score = $r.score; why = "library, tags $($r.score)" }) } }
        continue
      }
      foreach ($r in @($s.rated | Where-Object { $_.score -ge 38 } | Select-Object -First 12)) { $offers.Add([pscustomobject]@{ story = $s; photo = $r.photo; score = $r.score; why = "library, tags $($r.score)" }) }
      foreach ($r in @($s.rated | Where-Object { $plainTags -contains @($_.photo.tags)[0] } | Sort-Object { -[int]$_.photo.score }, { -[int]$_.photo.year } | Select-Object -First 12)) { $offers.Add([pscustomobject]@{ story = $s; photo = $r.photo; score = -100 + [int]$r.photo.score; why = 'library, a view' }) }
      # Last of all, whatever may stand beside it.
      foreach ($r in @($s.rated | Select-Object -First 12)) { $offers.Add([pscustomobject]@{ story = $s; photo = $r.photo; score = -1000 + $r.score + $(if (@($r.photo.tags | Where-Object { $plainTags -contains $_ }).Count) { 300 } else { 0 }); why = 'library, last' }) }
    }
    # Where the rules leave a story none of the unused ones, those shown longest ago.
    if (-not $Strong) {
      foreach ($s in @($g.Group | Where-Object { -not $_.rated.Count })) {
        $text = $s.headline + ' ' + $s.dek + ' ' + $s.body
        $back = 0
        foreach ($p in @($all | Where-Object { $usedAt.ContainsKey($_.mark) -and -not (Get-LibraryBar $_ $text $s.sad $s.bad) } | Sort-Object { [string]$usedOn[$_.mark] } | Select-Object -First 12)) { $back++; $offers.Add([pscustomobject]@{ story = $s; photo = $p; score = -2000 - $back; why = 'library, seen before' }) }
      }
    }
    # A near copy of one shown here in the last ten days waits until the rest has had its turn.
    $twins = @{}
    foreach ($k in $kept.Keys) { $twins[(Get-Twin ([string]$kept[$k].source))] = $true }
    foreach ($p in $lib) { if ([string]$usedOn[$p.mark] -ge $tenDays) { $twins[(Get-Twin $p.source)] = $true } }
    $offers = @($offers | Sort-Object { -$_.score })
    foreach ($o in @(@($offers | ForEach-Object { [pscustomobject]@{ story = $_.story; photo = $_.photo; score = $_.score; why = $_.why; twin = $false } }) + @($offers | Where-Object { -not $Strong } | ForEach-Object { [pscustomobject]@{ story = $_.story; photo = $_.photo; score = $_.score; why = $_.why; twin = $true } }))) {
      $s = $o.story; $p = $o.photo
      if ($s.pick -or $inEdition.ContainsKey($p.mark)) { continue }
      $twin = Get-Twin $p.source
      if ($twin -and $twins.ContainsKey($twin) -and -not $o.twin) { continue }
      if (Test-Gone $p.url) { $inEdition[$p.mark] = $true; Write-Host "[photos] gone from Wikimedia, or too heavy: $($p.source)"; continue }
      if ($usedAt.ContainsKey($p.mark)) { $script:back++ }
      $inEdition[$p.mark] = $true; $usedAt[$p.mark] = $true; $twins[$twin] = $true
      $ledger[$today] = @($ledger[$today]) + @($p.mark) | Where-Object { $_ }
      $s.pick = [pscustomobject][ordered]@{ subject = (Get-Caption $p.from); year = $p.year; credit = $p.credit; license = $p.license; licenseUrl = $p.licenseUrl; source = $p.source; url = $p.url; w = $p.w; h = $p.h; shape = 'wide' }
      $s | Add-Member why $o.why -Force
      $kept[$s.id] = $s.pick
      $script:given++; if ($o.score -lt 0) { $script:plain++ }
    }
    Save-Photos
  }
}

# --- 6. The run ----------------------------------------------------------------------------------
Set-Picks $todo 'named'
Test-Picks $todo 'named'
$own = @($todo | Where-Object { $_.pick }).Count
# What today's edition already shows: the photos found above and those kept from yesterday.
$inEdition = @{}
foreach ($k in $kept.Keys) { $inEdition[(Get-Mark ([string]$kept[$k].source))] = $true }
Save-Photos
Use-Library $todo $true
# A search for the subject alone needs somebody to look at what it finds.
$bare = @($todo | Where-Object { -not $_.pick })
if ($eyeKey -and $bare.Count) {
  Set-Picks $bare 'general'
  Test-Picks $bare 'general'
  foreach ($s in $bare) { if ($s.pick) { $own++; $inEdition[(Get-Mark ([string]$s.pick.source))] = $true } }
  Save-Photos
}
Use-Library $todo $false
Write-Host ("[photos] {0} photos found for today's stories; the library gave {1}, of which {2} only a view of the country and {3} seen before" -f $own, $script:given, $script:plain, $script:back)
$still = @($stories | Where-Object { -not $kept.Contains($_.id) })
if ($still.Count) { Write-Host ("::warning::[photos] {0} stories have no picture: {1}" -f $still.Count, (($still | Select-Object -First 12 | ForEach-Object { "$($_.cc) $($_.headline)" }) -join ' / ')) }

Save-Photos
$found = @($stories | Where-Object { $kept.Contains($_.id) }).Count
Write-Host ("[photos] {0} of {1} stories have their own photo; {2} new today, {3} requests, {4:N1} min" -f $found, $stories.Count, @($todo | Where-Object { $_.pick }).Count, $script:asked, $clock.Elapsed.TotalMinutes)
Write-Host ("[photos] {0} questions to the free models, {1:N1} min waiting for their answers" -f $script:askCount, $script:askTime.Elapsed.TotalMinutes)
if ($script:refused -ge 4) { Write-Host '[photos] Wikimedia stopped answering; the library filled in for the rest.' -ForegroundColor Yellow }

if ($Review) {
  $e = { param($t) [Net.WebUtility]::HtmlEncode([string]$t) }
  $cards = foreach ($s in $stories) {
    $k = $kept[$s.id]
    $img = if ($k) { "<img src=""$(& $e $k.url)"">" } else { '<div class=no>none</div>' }
    $cap = if ($k) { "$(& $e $k.subject), $($k.year)" } else { '' }
    "<div><b>$($s.cc)</b> $(& $e $s.headline)$img<small>$cap<br><i>$(& $e $s.why)</i></small></div>"
  }
  [IO.File]::WriteAllText($Review, "<!doctype html><meta charset=utf-8><style>body{margin:8px;font:12px/1.25 Segoe UI,sans-serif}main{display:grid;grid-template-columns:repeat(6,1fr);gap:10px}img,.no{display:block;width:100%;aspect-ratio:16/9;object-fit:cover;object-position:50% 30%;margin:4px 0 2px;background:#ddd}small{color:#444}</style><main>$($cards -join '')</main>", $utf8)
}
exit 0
