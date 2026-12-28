#Requires -Version 5.1
<#
.SYNOPSIS
  Checks how a story's photo is chosen (find-story-photos.ps1), and the list it wrote.
.DESCRIPTION
  No network. It loads the script's own rules and functions and gives them the cases that
  went wrong while they were written (24 Dec 2026): tear gas beside a business survey, a
  school race beside a stroke, a satellite image of a flood, a bank's farm visit.
#>
param([string]$Root = '')
$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Split-Path $PSScriptRoot -Parent }
$utf8 = New-Object Text.UTF8Encoding($false)
$failed = 0; $checks = 0
function Test-That([string]$What, [bool]$Ok) { $script:checks++; if (-not $Ok) { $script:failed++; Write-Host "FAIL $What" -ForegroundColor Red } }

# The rules and the functions, without running the search.
$parsed = foreach ($f in 'photo-tools.ps1', 'find-story-photos.ps1', 'build-photo-library.ps1') { ([Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot $f), [ref]$null, [ref]$null)).EndBlock.Statements }
$want = 'harm', 'calm', 'grave', 'somebody', 'unrest', 'anybody', 'young', 'company', 'nameRow', 'pitch', 'seat', 'cityView', 'notNews', 'fromSpace', 'notOnHarm', 'freeLicence', 'subjects', 'loose', 'plainWords', 'dull', 'sha1', 'eyes', 'editorSays', 'photoTags', 'plainTags', 'skipCollection', 'skipTitle', 'looksFor', 'faceEyes', 'faceSays'
foreach ($st in $parsed) {
  if ($st -is [Management.Automation.Language.FunctionDefinitionAst]) { . ([scriptblock]::Create($st.Extent.Text)); continue }
  if ($st -is [Management.Automation.Language.AssignmentStatementAst] -and $want -contains ([string]$st.Left.Extent.Text).TrimStart('$')) { . ([scriptblock]::Create($st.Extent.Text)) }
}
$usedAt = @{}; $takenLook = @{}
$script:spent = @{}; $script:answered = @{}; $script:busy = @{}; $script:askUntil = [datetime]::MaxValue
$script:askGap = 0.0; $script:askedAt = @{}; $script:askCount = 0; $script:askTime = New-Object Diagnostics.Stopwatch
foreach ($w in $want) { Test-That "the rule `$$w is still there" ($null -ne (Get-Variable $w -ValueOnly -ErrorAction SilentlyContinue)) }

function Get-First([string]$Headline) {
  $hit = $subjects | ForEach-Object { $m = [regex]::Match($Headline, $_.rx, 'IgnoreCase'); if ($m.Success) { [pscustomobject]@{ at = $m.Index; it = $_ } } } | Sort-Object at | Select-Object -First 1
  if ($hit) { return ($hit.it.cats -split '\|')[0] }
  return ''
}
Test-That 'hiring is about work, not protest' ((Get-First 'Nigerian business activity quickens but hiring slows') -eq 'Workers {0}')
Test-That 'a policy is not the police' ((Get-First 'Party names new policy director') -notmatch 'Police')
Test-That 'cricket is cricket' ((Get-First 'India defeats Proteas by 154 runs') -eq 'Cricket {0}')
Test-That 'a win by runs is cricket' ((Get-First 'England weigh return after 218-run win over South Africa') -eq 'Cricket {0}')
Test-That 'a blaze is the fire brigade' ((Get-First 'Firefighters extinguish blaze after homes burn') -eq 'Firefighting {0}')
Test-That 'rugby is rugby' ((Get-First 'Springboks name squad') -match '^Rugby')
Test-That 'sewerage is water' ((Get-First 'Sewerage works fail again') -eq 'Water supply {0}')

foreach ($t in 'Bus crash kills 12', 'Sports presenter suffered a stroke', 'Desserts recalled after E. coli detection', 'Eleven suspected terror sponsors named') { Test-That "harm: $t" $harm.IsMatch($t) }
foreach ($t in 'Treasury proposes 30 June deadline', 'Party names policy director', 'Growth continues for seventh month') { Test-That "not harm: $t" (-not $harm.IsMatch($t)) }
Test-That 'a sports ground is not a calm place' (-not $calm.IsMatch('Athletics {0}|Running {0}|Sports venues {0}'))
Test-That 'a hospital is' $calm.IsMatch('Hospitals {0}|Health {0}')

function New-Photo([string]$Title, [int]$Year = 2024, [int]$W = 4000, [int]$H = 2667, [bool]$Direct = $false, [string]$About = '', [string]$From = 'Banks of Kenya') {
  return [pscustomobject]@{ title = $Title; year = $Year; w = $W; h = $H; mark = (Get-Mark $Title); about = $About; cats = ''; prize = ''; direct = $Direct; credit = 'A'; from = $From }
}
$bank = 'bank', 'money'
$none = @()
Test-That 'a bank photo must show a bank' ((Measure-Photo (New-Photo 'Agri-Recovery visit') $none $bank $false $false $true '') -lt 0)
Test-That 'one that says so is taken' ((Measure-Photo (New-Photo 'Equity Bank branch in Nyeri') $none $bank $false $false $true '') -gt 0)
Test-That 'one in the subject''s own collection is taken' ((Measure-Photo (New-Photo 'IMAGES-3451' -Direct $true) $none $bank $false $false $true '') -gt 0)
Test-That 'a loose collection goes by the title alone' ((Measure-Photo (New-Photo 'Dept of Refugee Affairs' -About 'A bank nearby' -From 'Economy of Kenya') $none $bank $false $false $true '') -lt 0)
Test-That 'a small one is not' ((Measure-Photo (New-Photo 'Bank branch' -W 1200 -H 800) $none $bank $false $false $true '') -lt 0)
Test-That 'an upright view is not' ((Measure-Photo (New-Photo 'Bank branch' -W 2000 -H 3000) $none $bank $false $false $true '') -lt 0)
Test-That 'a face must be the named one' ((Measure-Photo (New-Photo 'Visit of Ursula von der Leyen') $none $none $false $true $false 'Tinubu') -lt 0)
Test-That 'and is taken when it is' ((Measure-Photo (New-Photo 'Bola Tinubu in Abuja') $none $none $false $true $false 'Tinubu') -gt 0)
Test-That 'no party beside a tragedy' ((Measure-Photo (New-Photo 'Street festival' -Direct $true) $none $none $true $false $true '') -lt 0)
# What 211 photos judged by eye taught (24 Dec 2026).
Test-That 'training people is not a railway' ((Get-First 'Ivory Coast trains nearly 80 young people') -notmatch '^Rail')
Test-That 'a commuter train is' ((Get-First 'Commuter train returns to Durban') -match '^Rail')
Test-That 'a railway is' ((Get-First 'Railway to the coast opens') -match '^Rail')
# A photo turned down by its file name stays out, whatever letters are in that name: every
# photo in the library, from its name back to its address.
$lost = New-Object System.Collections.Generic.List[string]
foreach ($f in Get-ChildItem (Join-Path (Split-Path $PSScriptRoot -Parent) 'data/photo-library') -Filter '*.json') {
  foreach ($p in ([IO.File]::ReadAllText($f.FullName, $utf8) | ConvertFrom-Json).photos) { if ($p -and (Get-FilePage ([Uri]::UnescapeDataString(([string]$p.source -replace '^.*?File:', '')))) -cne [string]$p.source) { $lost.Add([string]$p.source) } }
}
Test-That "a file name leads to its photo ($($lost.Count) do not: $($lost | Select-Object -First 3))" ($lost.Count -eq 0)
# And 242 pairings looked at on 25 Dec 2026: pineapples beside flats, a building site beside baboons.
foreach ($c in @(@('Savanna Rise markets Kampala apartments with 20% deposits', '^Construction'), @('Abuja traders cut onion prices as markets fill', '^Markets'), @('Baboons leave Nech Sar park to raid homes and food in Arba Minch', '^National parks'), @('Zimbabwe leaves highest-burden drug-resistant TB list', '^Hospitals'), @('Tunisian judo loses Anis Lounifi, its first world champion', '^Athletics'), @('Senegal starts work on Mbacke courthouse with 12-month deadline', '^Courthouses'), @('Guinean plumber seeks larger contracts', '^Construction'), @('Sierra Leone charcoal trade cuts trees', '^National parks'), @('Business operator prays for Guinea in Mecca', '^Churches'), @('Narcotics commission publishes fees for permits', '^Police'), @('Eswatini records second-highest Junior Certificate pass rate', '^Schools'), @('Egypt''s junior squash players take four titles', '^Athletics'), @('Minister squashes talk of a reshuffle', '^Government'))) {
  Test-That "what '$($c[0])' is about" ((Get-First $c[0]) -match $c[1])
}
Test-That 'a mineral lick is not a mine' ((Get-First 'Massingir uses mineral salt blocks to supplement livestock') -match '^Livestock')
Test-That 'any building will not do for politics' (-not @($subjects | Where-Object { $_.cats -match '(^|\|)(Buildings|Streets|Rivers|Landscapes|People|Children|Money) \{' -and $_.cats -notmatch '^(Roads|Road transport|Water)' }).Count)
Test-That 'no child beside a story' ((Measure-Photo (New-Photo 'Enfants a la ferme' -Direct $true) $none $bank $false $false $true '') -lt 0)
Test-That 'a children''s hospital is a hospital' ((Measure-Photo (New-Photo 'Shoe4Africa_Public_Children''s_Hospital' -Direct $true) $none $bank $false $false $true '') -gt 0)
Test-That 'the police football club is not the police' ((Measure-Photo (New-Photo 'NEC_FC_VS_POLICE_FC_03' -Direct $true -From 'Uganda Police FC') $none ('police', 'station') $false $false $true '') -lt 0)
Test-That 'football is for football' ((Measure-Photo (New-Photo 'Football match in Accra' -Direct $true) $none ('football', 'stadium') $false $false $true '') -gt 0)
Test-That 'a named face comes alone' ((Measure-Photo (New-Photo 'Vladimir_Putin_with_Patrick_Herminie') $none $none $false $true $false 'Herminie') -lt 0)
Test-That 'also in French' ((Measure-Photo (New-Photo 'Tanguy_en_compagnie_du_Prof_Touadera') $none $none $false $true $false 'Touadera') -lt 0)
Test-That 'the IMF is its building' ($seat.IsMatch('International_Monetary_Fund_(IMF)_Building') -and -not $seat.IsMatch('PBBM_strengthens_partnership_with_World_Food_Programme'))
Test-That 'a town is a view of it' ($cityView.IsMatch('Skyline of Juba') -and -not $cityView.IsMatch('Rain_5'))
# One institution's own collection only for a story that names it.
$mix = @('Busitema University', 'Universities in Uganda', 'Police of Uganda', 'Augrabies Falls National Park', 'Markets in Kigali', 'Ivorian police contingent of MONUSCO', 'Tubman Center of African Culture, Robertsport' | ForEach-Object { New-Photo 'x' -From $_ })
Test-That 'another university is left out' ((@(Select-General $mix 'Uganda' 'Makerere to issue electronic transcripts') | ForEach-Object { $_.from }) -join '|' -eq 'Universities in Uganda|Police of Uganda|Markets in Kigali')
Test-That 'the one in the story is not' (@(Select-General $mix 'Uganda' 'Busitema University opens a campus').Count -eq 4)
# The photo editor says what it sees, the rules are applied here (24 Dec 2026).
function New-Look([hashtable]$Is = @{}) {
  $v = @{ n = 1; shows = 'x'; kind = 'photo'; child = $false; face = $false; people = $true; other = $false; poor = $false; mood = $false; fit = 4 }
  foreach ($k in $Is.Keys) { $v[$k] = $Is[$k] }
  return [pscustomobject]$v
}
Test-That 'a good photo stays' ((Get-Fault (New-Look)) -eq '')
Test-That 'a loose fit goes' ((Get-Fault (New-Look @{ fit = 3 })) -eq 'fit 3')
foreach ($k in 'satellite', 'diagram', 'map', 'none') { Test-That "a $k goes" ((Get-Fault (New-Look @{ kind = $k; fit = 5 })) -like 'not a photo*') }
foreach ($k in 'child', 'face', 'other', 'poor', 'mood') { Test-That "$k goes" ((Get-Fault (New-Look @{ $k = $true; fit = 5 })) -eq $k) }
Test-That 'yes and no may come as words' ((Get-Fault (New-Look @{ child = 'false'; fit = '5' })) -eq '' -and (Get-Fault (New-Look @{ child = 'True' })) -eq 'child')
Test-That 'the named person may be seen' ((Get-Fault (New-Look @{ face = $true; other = $true; fit = 5 }) $true) -eq '')
Test-That 'a child beside them may not' ((Get-Fault (New-Look @{ child = $true; fit = 5 }) $true) -eq 'child')
Test-That 'nobody beside harm' ((Get-Fault (New-Look) $false $true) -eq 'people beside harm' -and (Get-Fault (New-Look @{ people = $false }) $false $true) -eq '')
Test-That 'half an answer is a no' ((Get-Fault ([pscustomobject]@{ n = 1; fit = 5 })) -like 'no answer*')
Test-That 'nothing from orbit' ($fromSpace.IsMatch('NASA Earth Observatory images by Wanmei Liang') -and -not $fromSpace.IsMatch('Vanessa Nakate') -and -not $fromSpace.IsMatch('Rokaso'))
Test-That 'no cross-sections' ($notNews.IsMatch('SUEZCANAL SECTION-ar') -and -not $notNews.IsMatch('A section of Mombasa Road'))
# Nobody a story does not name (24 Dec 2026).
Test-That 'no lawyer beside an abuse case' ((Measure-Photo (New-Photo 'Dr.M.Mahran' -Direct $true -From 'Lawyers from Egypt') $none $none $true $false $false '') -lt 0)
Test-That 'no ministers on an obituary' ((Measure-Photo (New-Photo 'UK Minister meets Cabinet Secretary at the Ministry of Interior' -Direct $true) $none $none $true $false $false '') -lt 0)
Test-That 'no officers beside a shooting' ((Measure-Photo (New-Photo 'Metro officers and car' -Direct $true -From 'Police of South Africa') $none $none $true $false $false '') -lt 0)
Test-That 'a farmer may stand for farming' ((Measure-Photo (New-Photo 'Eteya cabbage farmer' -Direct $true -From 'Agriculture in Ethiopia') $none @('farm') $false $false $true '') -gt 0)
Test-That 'a bank''s guests are not the bank' ((Measure-Photo (New-Photo 'Banga Khullar') $none $none $false $false $false '' @('World Bank Group')) -lt 0)
Test-That 'a plaque in Italy is not the canal' $notNews.IsMatch('Fiera di Primiero - Targa centenario canale di Suez')
Test-That 'its own building is' ((Measure-Photo (New-Photo 'SmartVillageEgyptPost') $none $none $false $false $false '' @('Egypt Post')) -gt 0)
Test-That 'homes burning is harm' $harm.IsMatch('Firefighters extinguish blaze after homes burn')
$again = New-Photo 'Equity Bank branch in Nyeri'; $usedAt[$again.mark] = $true
Test-That 'a photo is not used twice' ((Measure-Photo $again $none $bank $false $false $true '') -lt 0)
foreach ($t in 'Disastrous floods (Copernicus)', 'Atelier OpenStreetMap', 'Map of Kenya', 'Wiki Loves Africa meetup', 'Coat of arms') { Test-That "never: $t" $notNews.IsMatch($t) }
foreach ($t in 'Mombasa Road at dusk', 'Cotonou traffic', 'Kenya National Assembly') { Test-That "allowed: $t" (-not $notNews.IsMatch($t)) }
foreach ($t in 'CC BY-SA 4.0', 'CC BY 2.0', 'CC0', 'Public domain') { Test-That "free: $t" $freeLicence.IsMatch($t) }
foreach ($t in 'CC BY-NC 2.0', 'CC BY-ND 4.0', 'Fair use', 'All rights reserved', 'GFDL') { Test-That "not free enough: $t" (-not $freeLicence.IsMatch($t)) }

# The photo editor: a model that is used up gives way to the next, and an answer with words
# around its JSON is still read.
$Agent = 'test'; $askedEyes = New-Object System.Collections.Generic.List[string]; $sawPictures = 0
function Start-Sleep { }
function Invoke-WebRequest {
  param($Uri, $Method, $Headers, $ContentType, $Body, $TimeoutSec, $UserAgent, [switch]$UseBasicParsing)
  if ([string]$Uri -like '*wikimedia*') { return [pscustomobject]@{ RawContentStream = $null; Content = [byte[]](1, 2, 3) } }
  $q = $utf8.GetString($Body) | ConvertFrom-Json
  $askedEyes.Add([string]$q.model)
  $script:sawPictures = @($q.messages[1].content | Where-Object { $_.type -eq 'image_url' }).Count
  if ($q.model -eq $eyes[0]) { throw 'HTTP 429: requests per day limit exceeded' }
  if ($faceEyes -contains $q.model -and [string]$q.messages[0].content -eq $faceSays) { return [pscustomobject]@{ RawContentStream = $null; Content = '{"choices":[{"message":{"content":"{\"photos\":[{\"n\":3,\"people\":2,\"face\":21,\"young\":0},{\"n\":1,\"people\":4,\"face\":3,\"young\":0}]}"}}]}' } }
  return [pscustomobject]@{ RawContentStream = $null; Content = '{"choices":[{"message":{"content":"Here: {\"photos\":[{\"n\":1,\"ok\":true,\"why\":\"fits\"},{\"n\":2,\"ok\":false,\"why\":\"blurred\"}]}"}}]}' }
}
$two = @(1..2 | ForEach-Object { [pscustomobject]@{ headline = 'A bank opens'; dek = 'In Nyeri.'; pick = [pscustomobject]@{ url = 'https://thumb.wikimedia.org/x/960px-a.jpg'; subject = 'Banks of Kenya'; year = 2024 } } })
$v = @(Get-Verdicts $two 'key')
$looked = $askedEyes.Count; $firstLook = $sawPictures
$seenFaces = Get-FaceFaults @('https://thumb.wikimedia.org/x/960px-a.jpg', 'https://thumb.wikimedia.org/x/960px-b.jpg', 'https://thumb.wikimedia.org/x/960px-c.jpg') 'key'
Remove-Item function:Start-Sleep, function:Invoke-WebRequest
Test-That 'the photo editor sees both pictures' ($firstLook -eq 2)
Test-That 'a used-up model gives way to the next' ($looked -eq 2 -and $askedEyes[1] -eq $eyes[1])
Test-That 'its no is read as a no' ($v.Count -eq 2 -and $v[0].ok -eq $true -and $v[1].ok -eq $false)
# Where people can be seen, another model looks for faces alone (24 Dec 2026).
Test-That 'the second look is by another model' ($faceEyes -notcontains $eyes[0] -and $askedEyes[$looked] -eq $faceEyes[0])
Test-That 'each photo gets its own answer' ($seenFaces.Count -eq 3 -and $seenFaces[0] -eq '' -and $seenFaces[2] -eq 'a face')
Test-That 'one it said nothing about is not let through' ($seenFaces[1] -ne '')
function Get-Faced($People, $Face, $Young) { return Get-FaceFault ([pscustomobject]@{ n = 1; people = $People; face = $Face; young = $Young }) }
Test-That 'a crowd far off is fine' ((Get-Faced 50 2 0) -eq '')
Test-That 'nobody there is fine' ((Get-Faced 0 0 0) -eq '')
Test-That 'a face near enough to know is not' ((Get-Faced 1 12 0) -eq 'a face' -and (Get-Faced 3 4 0) -eq 'a face')
Test-That 'a child nearer still is not' ((Get-Faced 3 6 6) -eq 'a young face')
Test-That 'a percent sign is still a number' ((Get-Faced '1' '12%' '0%') -eq 'a face')
Test-That 'half an answer is no answer' ((Get-FaceFault ([pscustomobject]@{ n = 1; people = 2 })) -like 'no answer*')

# The paper's own library: every story gets a picture (owner, 24 Dec 2026).
$tagged = @($subjects | ForEach-Object { $_.tags -split ' ' })
Test-That 'every subject says what shows it' (@($subjects | Where-Object { -not $_.tags }).Count -eq 0 -and @($tagged | Where-Object { $photoTags -notcontains $_ }).Count -eq 0)
Test-That 'the model gets the same list of tags' ($looksFor.Contains('market, shops, farming') -and -not $looksFor.Contains('{tags}'))
function New-Kept([hashtable]$Is = @{}) {
  $v = @{ shows = 'Stalls under trees'; tags = @('market'); people = $false; mood = 'neutral'; name = ''; score = 4; from = 'Markets in Chad'; year = 2024; source = 'https://commons.wikimedia.org/wiki/File:Saar_market.jpg' }
  foreach ($k in $Is.Keys) { $v[$k] = $Is[$k] }
  return [pscustomobject]$v
}
Test-That 'a market may stand beside prices' ((Get-LibraryBar (New-Kept) 'Food prices rise' $false $false) -eq '')
Test-That 'nobody beside harm' ((Get-LibraryBar (New-Kept @{ people = $true }) 'Bus crash kills 12' $true $false) -ne '')
Test-That 'nothing cheerful beside harm' ((Get-LibraryBar (New-Kept @{ mood = 'cheerful' }) 'Bus crash kills 12' $true $false) -ne '')
Test-That 'no stadium beside harm' ((Get-LibraryBar (New-Kept @{ tags = @('sport') }) 'Bus crash kills 12' $true $false) -ne '')
Test-That 'nothing grim beside ordinary news' ((Get-LibraryBar (New-Kept @{ mood = 'grim' }) 'Food prices rise' $false $false) -ne '')
Test-That 'one bank only beside its own story' ((Get-LibraryBar (New-Kept @{ name = 'Equity Bank' }) 'Central bank holds rates' $false $false) -ne '' -and (Get-LibraryBar (New-Kept @{ name = 'Equity Bank' }) 'Equity Bank opens in Goma' $false $false) -eq '')
Test-That 'beside abuse a court or a town, not a school' ((Get-LibraryBar (New-Kept @{ tags = @('school') }) 'Men jailed for abuse' $true $true) -ne '' -and (Get-LibraryBar (New-Kept @{ tags = @('court') }) 'Men jailed for abuse' $true $true) -eq '')
foreach ($bad in 'Protests in Njamena, Chad, 22 January 2018', 'Manifestation contre la vie chere', 'Riots in Lagos', 'Arrested smugglers', 'Barricade on the road') {
  Test-That "never beside a story: $bad" ((Get-LibraryBar (New-Kept @{ shows = $bad; mood = 'grim' }) 'Boko Haram attack kills 56 soldiers' $true $false) -eq 'a protest of another day')
}
Test-That 'a protest is known by its file name too' ((Get-LibraryBar (New-Kept @{ source = 'https://commons.wikimedia.org/wiki/File:Protests_in_Lom%C3%A9.jpg' }) 'Food prices rise' $false $false) -ne '')
foreach ($good in 'A Protestant church in Bangui', 'Lightning arresters at a substation', 'A demonstration farm in Moundou') { Test-That "not a protest: $good" ((Get-LibraryBar (New-Kept @{ shows = $good }) 'Food prices rise' $false $false) -eq '') }
Test-That 'a protest is shown by a place, not by an earlier protest' (@($subjects | Where-Object { $_.cats -match '(?i)protest|demonstration' }).Count -eq 0)
foreach ($t in 'Zinash_Tayachew,_Abiy_Ahmed,_Joe_Biden,_Jill_Biden.jpg', 'Ursula_von_der_Leyen,_Alice_Wahome_&_Rigathi_Gachagua_-_2023.jpg', 'William Ruto with Joe Biden.jpg') { Test-That "more than one person: $t" (Test-Together $t) }
foreach ($t in 'Benjamin_A._Hounkpatin_&_Cornel_Feruta_(48760174401)_(cropped).jpg', 'Abiy Ahmed, Addis Ababa, 2022.jpg', 'President Ruto Potrait 2022.jpg', 'Kagisho_Dikgacoi_(19107154174).jpg') { Test-That "one person: $t" (-not (Test-Together $t)) }
# A picture turned down by eye leaves its story, though it has been published already.
$downMark = @{}; $downMark[(Get-Mark (Get-FilePage 'Road in Chad.jpg'))] = $true
Test-That 'a picture turned down leaves its story' (-not (Test-KeepsPhoto ([pscustomobject]@{ source = (Get-FilePage 'Road in Chad.jpg') }) $downMark))
Test-That 'any other picture stays' (Test-KeepsPhoto ([pscustomobject]@{ source = (Get-FilePage 'Market in Chad.jpg') }) $downMark)
$noWords = Get-Words ''
Test-That 'the right subject beats the wrong one' ((Measure-Library (New-Kept) @('market', 'shops') $noWords) -gt (Measure-Library (New-Kept @{ tags = @('sport') }) @('market', 'shops') $noWords))
Test-That 'one picked by eye goes first' ((Measure-Library (New-Kept @{ eye = $true }) @('market') $noWords) -gt (Measure-Library (New-Kept) @('market') $noWords))
Test-That 'the right subject is plain from its first tag' ((Measure-Library (New-Kept) @('market', 'shops') $noWords) -ge 52 -and (Measure-Library (New-Kept @{ from = 'Chad' }) @('court', 'market') $noWords) -lt 58)
Test-That 'a wrong subject scores nothing' ((Measure-Library (New-Kept @{ tags = @('sport'); from = 'Stadiums in Chad'; shows = 'An empty stand' }) @('market') $noWords) -lt 20)
Test-That 'the place in the story counts' ((Measure-Library (New-Kept @{ from = 'Moundou' }) @('market') (Get-Words 'Moundou traders')) -gt (Measure-Library (New-Kept) @('market') (Get-Words 'Moundou traders')))
Test-That 'a caption is what the photo shows' ((Get-Caption 'Markets in Chad') -eq 'Markets in Chad' -and (Get-Caption '2025 in the Gambia') -eq 'The Gambia' -and (Get-Caption 'Quality images of Kenya') -eq 'Kenya' -and (Get-Caption 'August 2023 in Kenya') -eq 'Kenya')
function New-Seen([hashtable]$Is = @{}) {
  $v = @{ shows = 'x'; kind = 'photo'; child = $false; face = $false; people = $true; poor = $false; mood = 'neutral'; name = ''; tags = @('market'); score = 4 }
  foreach ($k in $Is.Keys) { $v[$k] = $Is[$k] }
  return [pscustomobject]$v
}
Test-That 'a good photo goes into the library' ((Get-LibraryFault (New-Seen)) -eq '')
foreach ($k in 'child', 'face', 'poor') { Test-That "not with $k" ((Get-LibraryFault (New-Seen @{ $k = $true })) -eq $k) }
foreach ($k in 'map', 'object', 'satellite') { Test-That "no $k in the library" ((Get-LibraryFault (New-Seen @{ kind = $k })) -like 'not a photo*') }
Test-That 'nothing dull in the library' ((Get-LibraryFault (New-Seen @{ score = 2 })) -eq 'score 2')
Test-That 'nothing without a known tag' ((Get-LibraryFault (New-Seen @{ tags = @('nonsense') })) -eq 'no tag')
Test-That 'half an answer keeps it out' ((Get-LibraryFault ([pscustomobject]@{ n = 1; score = 5 })) -like 'no answer*')
foreach ($t in 'Women of Chad', 'Maps of Kenya', 'History of Mali', '1987 in Togo', 'Museums in Cairo', 'Eritrea at the 2020 Summer Olympics', 'People of Lagos') { Test-That "not walked: $t" $skipCollection.IsMatch($t) }
foreach ($t in 'Markets in Chad', '2025 in Togo', 'Port of Lome', 'Streets in Juba', 'Transport in Mali') { Test-That "walked: $t" (-not $skipCollection.IsMatch($t)) }
foreach ($t in 'Chad children', 'Meeting with the minister', 'Mask of the Dan') { Test-That "title left out: $t" $skipTitle.IsMatch($t) }
foreach ($t in 'Port de Lome', 'Kenyan market', 'Ministry of Finance Kampala') { Test-That "title fine: $t" (-not $skipTitle.IsMatch($t)) }
# Written and read back, one photo to a line.
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('asj-lib-' + [guid]::NewGuid().ToString('N'))
$lib = Read-Library $tmp 'td'
$lib.photos.Add((New-Kept)); [void]$lib.no.Add('0123456789')
Write-Library $tmp 'td' $lib
$back = Read-Library $tmp 'td'
Test-That 'the library reads back as written' ($back.photos.Count -eq 1 -and $back.photos[0].from -eq 'Markets in Chad' -and $back.photos[0].mark -eq (Get-Mark $back.photos[0].source) -and $back.no.Contains('0123456789') -and @($back.photos[0].tags)[0] -eq 'market')
foreach ($c in @(@('2024 photographs of Cape Verde', 'Cape Verde'), @('2026 from plane in Egypt', 'Egypt from the air'), @('Aerial photographs of Morocco', 'Morocco from the air'), @('Wiki Loves Africa 2026 in Nigeria', 'Nigeria'), @('WikiForHumanRights 2025 au Gabon', 'Gabon'), @('2017 in aviation in Malawi', 'Aviation in Malawi'), @('2024 at Harare International Airport', 'Harare International Airport'), @('December 2025 in Egypt', 'Egypt'), @('Markets in Chad', 'Markets in Chad'), @('2017 elections in Liberia', '2017 elections in Liberia'), @('Victoria (Seychelles)', 'Victoria'), @('Quality images of Ghana', 'Ghana'))) {
  Test-That "the caption for '$($c[0])'" ((Get-Caption $c[0]) -ceq $c[1])
}
Test-That 'two shots of one market are near copies' ((Get-Twin 'https://commons.wikimedia.org/wiki/File:Accra_Market_12.jpg') -and (Get-Twin 'https://commons.wikimedia.org/wiki/File:Accra_Market_12.jpg') -eq (Get-Twin 'https://commons.wikimedia.org/wiki/File:Accra_market_(7).JPG'))
Test-That 'accents and escapes do not hide a near copy' ((Get-Twin 'https://commons.wikimedia.org/wiki/File:March%C3%A9_de_B%C3%A8_1.jpg') -eq (Get-Twin "https://commons.wikimedia.org/wiki/File:March$([char]0xE9)_de_B$([char]0xE8)_2.jpg"))
Test-That 'a name of digits alone has no near copy' (-not (Get-Twin 'https://commons.wikimedia.org/wiki/File:IMG_20250101_1201.jpg'))
Test-That 'one photo to a line' (@([IO.File]::ReadAllLines((Get-LibraryPath $tmp 'td'))).Count -eq 3)
Remove-Item $tmp -Recurse -Force
foreach ($file in @(Get-ChildItem (Join-Path $Root 'data/photo-library') -Filter '*.json' -ErrorAction SilentlyContinue)) {
  $bad = @((Read-Library $Root $file.BaseName).photos | Where-Object { [string]$_.url -notmatch '^https://(?:upload|thumb)\.wikimedia\.org/\S+/960px-' -or [string]$_.source -notmatch '^https://commons\.wikimedia\.org/' -or -not $freeLicence.IsMatch([string]$_.license) -or -not $_.credit -or [int]$_.year -lt 2012 })
  Test-That "library $($file.BaseName): free, credited, recent ($($bad.Count) are not)" ($bad.Count -eq 0)
}

# One collection, one story of a country a day.
$fromToday = @{ 'gw|Government buildings in Bissau' = 'a' }
$palaces = @((New-Photo 'Palacio do Governo Bissau' -From 'Government buildings in Bissau'), (New-Photo 'Porto de Bissau' -From 'Port of Bissau'))
Test-That 'a second story looks elsewhere' ((@(Get-Unshown $palaces ([pscustomobject]@{ cc = 'gw'; id = 'b' })) | ForEach-Object { $_.from }) -join '|' -eq 'Port of Bissau')
Test-That 'the first may choose again' (@(Get-Unshown $palaces ([pscustomobject]@{ cc = 'gw'; id = 'a' })).Count -eq 2)
Test-That 'another country is free to' (@(Get-Unshown $palaces ([pscustomobject]@{ cc = 'sn'; id = 'b' })).Count -eq 2)
Test-That 'nothing stays nothing' (@(Get-Unshown @() ([pscustomobject]@{ cc = 'sn'; id = 'b' })).Count -eq 0)

# The gap between two questions runs from one to the next, so a slow answer is not followed
# by a rest as well (28 Dec 2026).
$script:slept = 0
function Start-Sleep { param([double]$Seconds, [int]$Milliseconds) $script:slept += $Milliseconds }
$script:askGap = 4.2; $script:askedAt = @{}
Wait-Turn 'a'; Wait-Turn 'b'
Test-That 'the first question to each model goes at once' ($script:slept -eq 0)
Wait-Turn 'a'
Test-That "a quick answer: the rest of the gap ($script:slept ms)" ($script:slept -gt 3500 -and $script:slept -le 4200)
$script:slept = 0; $script:askedAt['a'] = [datetime]::UtcNow.AddSeconds(-9)
Wait-Turn 'a'
Test-That 'a slow answer: no rest' ($script:slept -eq 0)
$script:askGap = 0.0; Wait-Turn 'a'
Test-That 'no gap set, no rest' ($script:slept -eq 0)
Remove-Item function:Start-Sleep
Test-That 'the picture step asks for the gap and does not sleep on its own' ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'find-story-photos.ps1')) -match 'askGap = 4\.2' -and [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'find-story-photos.ps1')) -notmatch 'Start-Sleep')

# Slow services never cost a story its picture (25 Dec 2026): nobody waits for a model past
# the hour set, and three slow answers from Wikimedia end the questions.
$script:calls = 0
$was = Get-Command Invoke-WebRequest -CommandType Function -ErrorAction SilentlyContinue
function Invoke-WebRequest { $script:calls++; throw 'The operation has timed out. Please retry in 40s.' }
$script:spent = @{}; $script:busy = @{}
$watch = [Diagnostics.Stopwatch]::StartNew()
$script:askUntil = [datetime]::UtcNow.AddSeconds(-1)
Test-That 'after the hour no model is asked' ($null -eq (Invoke-Google @('a', 'b') 'x' @() 'k') -and $script:calls -eq 0)
$script:askUntil = [datetime]::UtcNow.AddSeconds(20)
Test-That 'nor waited for' ($null -eq (Invoke-Google @('a', 'b') 'x' @() 'k') -and $script:calls -eq 2 -and $watch.Elapsed.TotalSeconds -lt 10)
$script:askUntil = [datetime]::MaxValue
function Invoke-WebRequest { param($Uri) return [pscustomobject]@{ Headers = @{ 'Content-Length' = $(if ($Uri -match 'heavy') { '688000' } else { [string[]]@('171000') }) } } }
$script:mute = 0
Test-That 'a photo too heavy for a phone is left out' ((Test-Gone 'https://example.org/heavy') -and -not (Test-Gone 'https://example.org/light'))
function Invoke-WebRequest { $script:calls++; throw 'The operation has timed out. Please retry in 40s.' }
$script:calls = 0; $script:mute = 0
$gone = @(1..20 | Where-Object { Test-Gone "https://example.org/$_" })
Test-That 'a silent Wikimedia is asked three times, not 240' ($script:calls -eq 3 -and -not $gone.Count)
Remove-Item function:Invoke-WebRequest
if ($was) { Set-Item function:Invoke-WebRequest $was.ScriptBlock }

# The list itself.
$path = Join-Path $Root 'data/story-photos.json'
if (Test-Path $path) {
  $seen = @{}
  $list = [IO.File]::ReadAllText($path, $utf8) | ConvertFrom-Json
  foreach ($e in $list.PSObject.Properties) {
    $p = $e.Value
    Test-That "$($e.Name): from Wikimedia" ([string]$p.url -match '^https://(?:upload|thumb)\.wikimedia\.org/\S+/960px-' -and [string]$p.source -match '^https://commons\.wikimedia\.org/')
    Test-That "$($e.Name): credited, with a free licence" ([bool]$p.credit -and $freeLicence.IsMatch([string]$p.license))
    Test-That "$($e.Name): recent" ([int]$p.year -ge 2012 -and [int]$p.year -le (Get-Date).Year)
    Test-That "$($e.Name): says what it shows" ([string]$p.subject -match '[A-Za-z]{3}')
    Test-That "$($e.Name): its own photo" (-not $seen.ContainsKey([string]$p.source))
    $seen[[string]$p.source] = $true
  }
  Write-Host "[test-story-photos] $($seen.Count) photos listed, no two alike."
}
if ($failed) { Write-Host "[test-story-photos] $failed of $checks checks failed." -ForegroundColor Red; exit 1 }
Write-Host "[test-story-photos] $checks checks passed."
exit 0
