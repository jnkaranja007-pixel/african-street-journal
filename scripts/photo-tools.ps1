#Requires -Version 5.1
<#
.SYNOPSIS
  What the two photo scripts share: asking Wikimedia, the 55 countries, and which photos are
  fit to print. Loaded by find-story-photos.ps1 (a photo for each story, nightly) and
  build-photo-library.ps1 (the paper's own library, daily).
.DESCRIPTION
  The script that loads it sets $Agent, $Cache, $PauseMs, $MaxMinutes, $utf8 and $clock first.
#>
$script:asked = 0
$script:refused = 0
$script:slowed = 0
# Wikimedia allows 200 requests a minute to a script that says who runs it (a web address in
# its name) and 10 to one that does not: https://www.mediawiki.org/wiki/Wikimedia_APIs/Rate_limits
$script:pause = if ($PauseMs) { $PauseMs } elseif ($Agent -match 'https?://') { 250 } else { 6200 }
if ($Cache -and -not (Test-Path $Cache)) { New-Item -ItemType Directory -Force -Path $Cache | Out-Null }

function Get-Folded([string]$Text) {
  $d = $Text.Normalize([Text.NormalizationForm]::FormD)
  return ([regex]::Replace($d, '\p{Mn}', '')) -replace '[\u2018\u2019]', "'" -replace '[\u2010-\u2015]', '-'
}
function Test-TimeLeft { return $clock.Elapsed.TotalMinutes -lt $MaxMinutes }

# One request to a Wikimedia site, answered from the cache folder when it has it.
function Invoke-Wiki([string]$Site, [hashtable]$Query) {
  $Query.format = 'json'; $Query.formatversion = '2'
  $pairs = foreach ($k in ($Query.Keys | Sort-Object)) { $k + '=' + [Uri]::EscapeDataString([string]$Query[$k]) }
  $body = $pairs -join '&'
  $file = ''
  if ($Cache) {
    $sha = [Security.Cryptography.SHA1]::Create()
    $file = Join-Path $Cache (([BitConverter]::ToString($sha.ComputeHash($utf8.GetBytes($Site + $body))) -replace '-', '').ToLowerInvariant() + '.json')
    if (Test-Path $file) { return [IO.File]::ReadAllText($file, $utf8) | ConvertFrom-Json }
  }
  if (-not (Test-TimeLeft) -or $script:refused -ge 4) { return $null }
  for ($try = 1; $try -le 4; $try++) {
    Start-Sleep -Milliseconds $script:pause
    if (-not (Test-TimeLeft)) { return $null }
    $script:asked++
    $rest = 4 * $try
    try {
      $r = Invoke-WebRequest -Uri "https://$Site/w/api.php" -Method Post -Body $body -ContentType 'application/x-www-form-urlencoded' -UserAgent $Agent -TimeoutSec 30 -UseBasicParsing
      $text = $utf8.GetString($r.RawContentStream.ToArray())
      $o = $text | ConvertFrom-Json
      if (-not $o.PSObject.Properties['error']) {
        $script:refused = 0
        if ($file) { [IO.File]::WriteAllText($file, $text, $utf8) }
        return $o
      }
      $why = [string]$o.error.code
    } catch {
      $why = $_.Exception.Message
      # A refusal says how many seconds to wait.
      try {
        $h = $_.Exception.Response.Headers
        $wait = if ($h.PSObject.Properties['RetryAfter'] -and $h.RetryAfter) { $h.RetryAfter.Delta.TotalSeconds } else { [int]$h['Retry-After'] }
        if ($wait -gt 0) { $script:slowed++; $rest = [Math]::Min(120, [int]$wait + 1) }
      } catch { }
    }
    if ($env:PHOTO_TRACE) { Write-Host "[photos] $Site refused at $([int]$clock.Elapsed.TotalSeconds)s, request $($script:asked): $why" -ForegroundColor DarkGray }
    Start-Sleep -Seconds $rest
  }
  $script:refused++
  return $null
}
function Split-Batch($List, [int]$Size) {
  $all = @($List)
  for ($i = 0; $i -lt $all.Count; $i += $Size) { , @($all[$i..([Math]::Min($i + $Size, $all.Count) - 1)]) }
}

# --- The countries, as Commons and Wikidata name them ---------------------------------
$land = @{}
@'
dz|Q262|Algeria|Algerian
ao|Q916|Angola|Angolan
bj|Q962|Benin|Beninese
bw|Q963|Botswana|Botswanan
bf|Q965|Burkina Faso|Burkinabe
bi|Q967|Burundi|Burundian
cv|Q1011|Cape Verde|Cape Verdean
cm|Q1009|Cameroon|Cameroonian
cf|Q929|the Central African Republic|Central African
td|Q657|Chad|Chadian
km|Q970|the Comoros|Comorian
cg|Q971|the Republic of the Congo|Congolese
cd|Q974|the Democratic Republic of the Congo|Congolese
ci|Q1008|Ivory Coast|Ivorian
dj|Q977|Djibouti|Djiboutian
eg|Q79|Egypt|Egyptian
gq|Q983|Equatorial Guinea|Equatoguinean
er|Q986|Eritrea|Eritrean
sz|Q1050|Eswatini|Swazi
et|Q115|Ethiopia|Ethiopian
ga|Q1000|Gabon|Gabonese
gm|Q1005|the Gambia|Gambian
gh|Q117|Ghana|Ghanaian
gn|Q1006|Guinea|Guinean
gw|Q1007|Guinea-Bissau|Bissau-Guinean
ke|Q114|Kenya|Kenyan
ls|Q1013|Lesotho|Basotho
lr|Q1014|Liberia|Liberian
ly|Q1016|Libya|Libyan
mg|Q1019|Madagascar|Malagasy
mw|Q1020|Malawi|Malawian
ml|Q912|Mali|Malian
mr|Q1025|Mauritania|Mauritanian
mu|Q1027|Mauritius|Mauritian
ma|Q1028|Morocco|Moroccan
mz|Q1029|Mozambique|Mozambican
na|Q1030|Namibia|Namibian
ne|Q1032|Niger|Nigerien
ng|Q1033|Nigeria|Nigerian
rw|Q1037|Rwanda|Rwandan
st|Q1039|S{a}o Tom{e} and Pr{i}ncipe|Santomean
sn|Q1041|Senegal|Senegalese
sc|Q1042|Seychelles|Seychellois
sl|Q1044|Sierra Leone|Sierra Leonean
so|Q1045|Somalia|Somali
za|Q258|South Africa|South African
ss|Q958|South Sudan|South Sudanese
sd|Q1049|Sudan|Sudanese
tz|Q924|Tanzania|Tanzanian
tg|Q945|Togo|Togolese
tn|Q948|Tunisia|Tunisian
ug|Q1036|Uganda|Ugandan
eh|Q6250|Western Sahara|Sahrawi
zm|Q953|Zambia|Zambian
zw|Q954|Zimbabwe|Zimbabwean
'@ -split "`r?`n" | Where-Object { $_ } | ForEach-Object {
  $f = $_.Replace('{a}', [string][char]0xE3).Replace('{e}', [string][char]0xE9).Replace('{i}', [string][char]0xED) -split '\|'
  $land[$f[0]] = [pscustomobject]@{ q = $f[1]; name = $f[2]; people = $f[3] }
}
$countryWords = New-Object System.Collections.Generic.HashSet[string]([StringComparer]::OrdinalIgnoreCase)
foreach ($l in $land.Values) { [void]$countryWords.Add((Get-Folded ($l.name -replace '^the ', ''))); foreach ($s in '', 's') { [void]$countryWords.Add($l.people + $s) } }
foreach ($w in 'Africa', 'African', 'Africans', 'Congo', 'DRC', 'DR Congo', 'Swaziland', 'Cabo Verde', "Cote d'Ivoire", 'Gambia', 'Comoros', 'Seychelles', 'East Africa', 'West Africa', 'Southern Africa', 'North Africa', 'Central Africa', 'Sahel', 'Europe', 'Asia', 'China', 'Chinese', 'France', 'French', 'Russia', 'Russian', 'United States', 'US', 'American', 'United Kingdom', 'UK', 'British', 'India', 'Indian', 'Saudi Arabia', 'Turkey', 'Israel', 'Iran', 'Ukraine', 'Germany', 'Italy', 'Spain', 'Portugal', 'Brazil', 'Japan', 'Canada', 'Australia', 'Belgium', 'Qatar', 'UAE', 'Sao Tome',
  'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday', 'Christmas', 'New Year', 'The', 'President', 'Parliament', 'Minister', 'Prime Minister', 'Government', 'Senate', 'Cabinet', 'Ebola', 'AIDS', 'HIV', 'COVID-19', 'GDP', 'CEO', 'AI', 'Muslim', 'Christian', 'Islam', 'Arabic', 'English') { [void]$countryWords.Add($w) }

$sha1 = [Security.Cryptography.SHA1]::Create()
function Get-Mark([string]$Source) { return ([BitConverter]::ToString($sha1.ComputeHash($utf8.GetBytes($Source))) -replace '-', '').Substring(0, 10).ToLowerInvariant() }
# "Market_12.jpg" and "Market_13.jpg" by one photographer are nearly the same picture: the name
# without its numbers is what they share. Too short a name says nothing.
function Get-Twin([string]$Source) {
  $n = [Uri]::UnescapeDataString(($Source -replace '^.*?File:', '')) -replace '\.\w+$', ''
  $n = ($n.ToLowerInvariant() -replace '[^\p{L}]', '')
  if ($n.Length -lt 5) { return '' }
  return $n
}

# A story about harm shows the place or the institution, never a face or a party.
$harm = [regex]'(?i)\b(blaze\w*|fires?|burn(s|ed|t)?|inferno|homeless|evict\w*|kill\w*|dead|death\w*|dies|died|attack\w*|bomb\w*|crash\w*|collaps\w*|shot|shoot\w*|gunm[ae]n|murder\w*|massacre\w*|kidnap\w*|abduct\w*|rape\w*|sexual\w*|injur\w*|wound\w*|drown\w*|funeral\w*|bur(y|ied|ial)|mourn\w*|victims?|missing|sink\w*|capsiz\w*|robber\w*|tortur\w*|execut(ed|ions?)|famine|suicide|terror\w*|stroke|cancer|hospitali[sz]ed|illness|coma|coli|contaminat\w*|poison\w*)\b'
# On such a story only an institution or a place may stand for the subject.
$calm = [regex]'(?i)\b(firefight|fire dep|hospital|clinic|court|police|parliament|government|ministr|military|army|armed|road|street|rail|port|airport|weather|river|dam|bank|universit|school|mine|refiner|power|embass)'
# Children hurt or abused: a court or the police, nothing else.
$grave = [regex]'(?i)\b(abus\w*|rape\w*|raping|sexual\w*|molest\w*|defil\w*|traffick\w*)\b'
# Somebody in particular. Beside a story that does not name them, a face says they are part
# of it: on 24 Dec 2026 a lawyer's portrait came up for an abuse case, and two serving
# ministers for an obituary.
$somebody = [regex]'(?i)(\b(portraits?|lawyers?|advocates?|politicians?|ministers?|secretar(y|ies)|presidents?|governors?|mayors?|ambassadors?|judges|justices|directors?|chair(man|woman|person)|CEO|businesspeople|activists?|journalists?|musicians?|singers?|actors?|actresses|players?|coach(es)?|cricketers|footballers|members of|delegations?|meets|meeting|visits?|handshakes?|courtesy call|interview\w*|speech|speak(s|ing|ers?)|births|people (of|from|by|associated)|(men|women) (of|from|by))\b|\b(Dr|Mr|Mrs|Ms|Hon|Prof|Gen|Col|Sir)\b\.?[ _.])'
# A protest, a riot or an arrest of another year. Beside today's story it says something that
# did not happen: soldiers holding protesters in N'Djamena in 2018 stood beside 56 soldiers
# killed by Boko Haram (28 Dec 2026), marked as a photo with nobody in it.
$unrest = [regex]'(?i)(?<![a-z])(protest(s|ers?|ing|os?|ations?)?|demonstrators?|demonstrations and|riots?|rioters?|unrest|uprising|arrest(s|ed|ing)?|detain(ed|ees?|ing)|clashes|barricades?|tear ?gas|lacrymog\w*|manifestants?|manifestations?|gr[e\u00e8]ves?|[e\u00e9]meutes?|coup d.[e\u00e9]tat)(?![a-z])'
# No child beside a story, except where the name is a hospital's (24 Dec 2026).
$young = [regex]'(?i)\b(child(ren)?|kids?|enfants?|crian[c\u00e7]as?|girls?|boys?|filles|pupils?|babies|baby|orphan\w*)\b(?!.{0,3}[ _](public )?(hospital|clinic))'
# Somebody named, photographed with somebody the caption does not name.
$company = [regex]'(?i)(?<![a-z])(with|meets?|met|meeting|and|avec|et|con|en compagnie|receives?|greets?|welcomes?)(?![a-z])'
# So has a "&" or a row of full names: "Abiy Ahmed" was the caption under a photo of the prime
# minister, his wife and the Bidens (28 Dec 2026). Cut down to one of them it is a portrait.
$nameRow = [regex]"(\p{Lu}[\p{L}.'-]+( [\p{L}.'-]+)* \p{Lu}[\p{L}'-]+, ?){2}\p{Lu}[\p{L}.'-]+ \p{Lu}"
function Test-Together([string]$Title) {
  $t = $Title -replace '_', ' '
  if ($t -match '(?i)\bcropp?ed\b') { return $false }
  return ($company.IsMatch($t) -or $t.Contains('&') -or $nameRow.IsMatch($t))
}
# A club that carries the name of the police or of a bank is a football team.
$pitch = [regex]'(?i)(?<![a-z])(F\.?C\.?|football|supporters)(?![a-z])'
# A foreign body in the headline (the IMF, a telecoms group) is shown by its own building.
$seat = [regex]'(?i)(building|headquarter|\bHQ\b|\boffices?\b|tower|si[e\u00e8]ge|\bsede\b)'
$cityView = [regex]'(?i)(skyline|view|\bvue|panoram|street|avenue|boulevard|\brue\b|\broad\b|aerial|a[e\u00e9]rien|downtown|centre|center|city|ville|roundabout|rond-point|market|march[e\u00e9])'
# On a story about harm, nobody at all.
$anybody = [regex]'(?i)\b(officers?|policem[ae]n|soldiers?|workers?|wom[ae]n|m[ae]n|girls?|boys?|child(ren)?|students?|pupils?|patients?|nurses?|doctors?|farmers?|drivers?|vendors?|crowds?|famil(y|ies)|people)\b'
$notNews = [regex]'(?i)(\bmaps?\b|(cross|canal)[- ]?section|logo|\bflag\b|coat of arms|\bseal\b|chart|graph\b|diagram|stamp|banknote|\bcoins?\b|screenshot|document|poster|book ?cover|plaque|\bscan|\bpdf\b|wiki|edit-?a-?thon|meet-?up|workshop|training|hackathon|SICSS|selfie|atelier|formation|open ?data|openstreetmap|\bOSM\b|data editor|conference call|group photo|photo de famille|tournament|foundation stone|targa|lapide|gedenk|inscription|\bsign(board|post)?\b|\bstone\b|\bstaff\b|\bcup\b|birthday|wedding|matric|prefect|my |satellite|copernicus|\bEFFIS|\bESA\b|\bISS0|landsat|sentinel|NASA|astronaut|tomb|grave|cemetery|statue|\bbust\b|painting|drawing|engraving|postcard|specimen|herbarium|\bMHNT|\bmuseum number|infographic|signature|\bmenu\b|\bfood dish|recipe|nude|topless|bikini|model release|passport|certificate|QR|\bicon\b|animation|panorama 360|equirectangular|insect|butterfl|spider|beetle|\bmoth\b|dragonfl|lizard|\bbirds?\b|orchid|flowering|\bsp\.|Panoramio|locator|blank|template)'
# Photos taken from orbit: no reader knows a flooded river from up there.
$fromSpace = [regex]'(?i)\b(NASA|ESA|USGS|Landsat|Copernicus|Sentinel|Earth Observatory|Planet Labs|Expedition \d+ crew)\b'
$notOnHarm = [regex]'(?i)(festival|wedding|party|celebrat|danc|smil|beach|carnival|concert|parade|tourist|resort|safari|child|portrait|selfie|bride|fashion|football|stadium)'
$freeLicence = [regex]'(?i)^(cc0|cc[ -]by(-sa)?([ -]\d|$)|public domain|pd\b|attribution$)'

function Get-PlainText([string]$Html) {
  if (-not $Html) { return '' }
  return ([Net.WebUtility]::HtmlDecode(($Html -replace '<(style|script)[^>]*>.*?</\1>', '' -replace '<[^>]+>', ' ')) -replace '\s+', ' ').Trim()
}
$imageFields = @{ prop = 'imageinfo'; iiprop = 'url|size|mime|extmetadata'; iiurlwidth = '960'; iiextmetadatafilter = 'DateTimeOriginal|LicenseShortName|LicenseUrl|Artist|ImageDescription|Assessments|Categories' }

# The usable photos in an answer from Commons.
function Read-Photos($Answer) {
  $out = New-Object System.Collections.Generic.List[object]
  if (-not $Answer -or -not $Answer.PSObject.Properties['query'] -or -not $Answer.query.PSObject.Properties['pages']) { return , $out }
  foreach ($p in $Answer.query.pages) {
    if (-not $p.PSObject.Properties['imageinfo']) { continue }
    $i = @($p.imageinfo)[0]
    if (-not $i -or $i.mime -ne 'image/jpeg' -or [int]$i.width -lt 1000 -or [int]$i.height -lt 600 -or -not $i.thumburl) { continue }
    $m = $i.extmetadata
    $get = { param($n) if ($m -and $m.PSObject.Properties[$n]) { [string]$m.$n.value } else { '' } }
    $licence = & $get 'LicenseShortName'
    if (-not $freeLicence.IsMatch($licence)) { continue }
    $title = $p.title -replace '^File:', '' -replace '\.jpe?g$', ''
    $cats = & $get 'Categories'
    if ($notNews.IsMatch($title) -or $fromSpace.IsMatch((Get-PlainText (& $get 'Artist'))) -or $cats -match '(?i)(wikimedia (user|community|foundation|kenya|nigeria|ghana)|edit-?a-?thon|maps of|logos of|flora of|fauna of|insects|taxa)') { continue }
    $when = [regex]::Match((Get-PlainText (& $get 'DateTimeOriginal')), '\b(19\d\d|20[0-3]\d)\b')
    if (-not $when.Success -or [int]$when.Value -lt 2012 -or [int]$when.Value -gt (Get-Date).Year) { continue }
    $out.Add([pscustomobject]@{
        title = $title; year = [int]$when.Value; w = [int]$i.width; h = [int]$i.height; thumb = [string]$i.thumburl
        source = [string]$i.descriptionurl; mark = (Get-Mark ([string]$i.descriptionurl)); licence = $licence; licenceUrl = (& $get 'LicenseUrl'); credit = (Get-PlainText (& $get 'Artist'))
        about = (Get-PlainText (& $get 'ImageDescription')); prize = (& $get 'Assessments'); cats = $cats
      })
  }
  return , $out
}

# --- A free Google model, asked with text and pictures ----------------------------------------
# Returns what it says, or nothing. A model whose day is used up is not asked again this run.
$script:spent = @{}
$script:answered = @{}
$script:busy = @{}
# After this moment nobody waits for a model any more. One slow answer after another could
# otherwise use up the night's time before the library has filled the gaps.
$script:askUntil = [datetime]::MaxValue
# The free models take about 15 questions a minute each. A script that asks one after another
# sets the seconds from one question to the next; the wait for the answer counts towards them.
# The picture step used to sleep after every answer as well, about four minutes a night
# (28 Dec 2026).
$script:askGap = 0.0
$script:askedAt = @{}
$script:askTime = New-Object Diagnostics.Stopwatch
$script:askCount = 0
function Wait-Turn([string]$Model) {
  if ($script:askGap -gt 0 -and $script:askedAt.ContainsKey($Model)) {
    $left = $script:askGap - ([datetime]::UtcNow - $script:askedAt[$Model]).TotalSeconds
    if ($left -gt 0) { Start-Sleep -Milliseconds ([int](1000 * $left)) }
  }
  $script:askedAt[$Model] = [datetime]::UtcNow
}
function Invoke-Google([string[]]$Models, [string]$System, $Parts, [string]$Key) {
  # A busy model gives way to the next at once; only when all are busy does it wait.
  for ($round = 1; $round -le 4; $round++) {
    $rest = 0
    foreach ($model in $Models) {
      if ($script:spent.ContainsKey($model)) { continue }
      $left = ($script:askUntil - [datetime]::UtcNow).TotalSeconds
      if ($left -lt 5) { return $null }
      Wait-Turn $model
      $body = @{ model = $model; temperature = 0; messages = @(@{ role = 'system'; content = $System }, @{ role = 'user'; content = @($Parts) }) } | ConvertTo-Json -Depth 8 -Compress
      $script:askCount++; $script:askTime.Start()
      try {
        $r = Invoke-WebRequest -Uri 'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions' -Method Post -Headers @{ Authorization = "Bearer $Key" } -ContentType 'application/json; charset=utf-8' -Body $utf8.GetBytes($body) -TimeoutSec ([int][Math]::Min(100.0, $left)) -UseBasicParsing
        $script:askTime.Stop()
        $text = [string](($(if ($r.RawContentStream) { $utf8.GetString($r.RawContentStream.ToArray()) } else { [string]$r.Content }) | ConvertFrom-Json).choices[0].message.content)
        $m = [regex]::Match($text, '(?s)\{.*\}')
        if ($m.Success) { try { $script:answered[$model] = 1 + [int]$script:answered[$model]; return ($m.Value | ConvertFrom-Json) } catch { } }
      } catch {
        $script:askTime.Stop()
        $say = [string]$_.ErrorDetails.Message + ' ' + $_.Exception.Message
        $script:busy[$model] = 1 + [int]$script:busy[$model]
        if ($env:PHOTO_TRACE) { Write-Host "[google] $model round ${round}: $(($say -replace '\s+', ' ').Substring(0, [Math]::Min(300, ($say -replace '\s+', ' ').Length)))" -ForegroundColor DarkGray }
        # One picture it cannot read is that request's fault, not the model's.
        if ($say -match '(?i)invalid.{0,40}(image|argument)|process input image') { continue }
        if ($say -match '(?i)per ?day|not found|not support|invalid|40[0134]\b') { $script:spent[$model] = $true; Write-Host "[google] $model gives no more answers today"; continue }
        # It says how long to wait: "Please retry in 27.4s".
        $wait = [regex]::Match($say, '(?i)retry in (\d+)')
        $rest = [Math]::Max($rest, $(if ($wait.Success) { [Math]::Min(65, [int]$wait.Groups[1].Value + 2) } else { 6 * $round }))
      }
    }
    if (-not @($Models | Where-Object { -not $script:spent.ContainsKey($_) }).Count) { return $null }
    if ($rest -and $round -lt 4) {
      if ([datetime]::UtcNow.AddSeconds($rest + 5) -gt $script:askUntil) { return $null }
      Start-Sleep -Seconds $rest
    }
  }
  return $null
}

# One picture, small, as the models get it. Nothing when it does not come.
function Get-Picture([string]$Url) {
  for ($try = 1; $try -le 3; $try++) {
    try { $r = Invoke-WebRequest -Uri ($Url -replace '/960px-', '/500px-') -UserAgent $Agent -UseBasicParsing -TimeoutSec 30; if ($r.RawContentStream) { return , $r.RawContentStream.ToArray() }; return , [byte[]]$r.Content } catch { Start-Sleep -Seconds (3 * $try) }
  }
  return $null
}
# Faces are what a model that is asked ten things at once misses most: 22 of the 155 photos
# live on 24 Dec 2026 showed a stranger's. So where people can be seen, a second model looks
# again, for nothing but them.
$faceEyes = 'gemma-4-31b-it', 'gemma-4-26b-a4b-it'
$faceSays = @'
You check pictures for people before a newspaper prints them. For each number look at every person in the picture, at the edges and in the background too, and answer:
- people: how many people can be seen, 0 if none. More than 50 is 50.
- face: the height of the biggest face that is turned to the camera or seen from the side, with the eyes or the mouth visible, as a whole-number percentage of the height of the picture. 0 if there is none, or if everybody is turned away, covered or too far off.
- young: the same for the biggest face of anybody who looks younger than eighteen. 0 if there is none.
Answer with JSON only: {"photos":[{"n":1,"people":3,"face":6,"young":0}]}
'@
# What is wrong with it, or nothing. No answer is a no. Tried on 152 photos judged by eye
# (25 Dec 2026): from 4 percent up it caught all 19 faces and turned down 15 of 113 good
# photos; from 8 up it missed two and still turned down 12.
function Get-FaceFault($Look) {
  $size = @{}
  foreach ($n in 'people', 'face', 'young') { $x = 0.0; if (-not [double]::TryParse(([string]$Look.$n).Trim(' %'.ToCharArray()), [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$x)) { return "no answer on $n" }; $size[$n] = $x }
  if ($size.young -ge 4) { return 'a young face' }
  if ($size.face -ge 4) { return 'a face' }
  return ''
}
# For each address in turn, what is wrong with the people in it, or nothing.
function Get-FaceFaults([string[]]$Urls, [string]$Key) {
  $faults = @($Urls | ForEach-Object { 'nobody looked for faces' })
  $parts = New-Object System.Collections.Generic.List[object]
  $n = 0
  foreach ($u in $Urls) {
    $n++
    $bytes = Get-Picture $u
    $parts.Add(@{ type = 'text'; text = "Number $n." })
    if ($bytes) { $parts.Add(@{ type = 'image_url'; image_url = @{ url = 'data:image/jpeg;base64,' + [Convert]::ToBase64String($bytes) } }) } else { $parts.Add(@{ type = 'text'; text = '(no picture came: leave this number out)' }) }
  }
  $answer = Invoke-Google $faceEyes $faceSays $parts.ToArray() $Key
  foreach ($v in @($answer.photos)) { $i = [int]$v.n - 1; if ($v -and $i -ge 0 -and $i -lt $faults.Count) { $faults[$i] = Get-FaceFault $v } }
  return , $faults
}

# --- The paper's own library of photos, one file per country ------------------------------------
# What a photo shows, in the words the stories' subjects use ($subjects in find-story-photos.ps1).
$photoTags = 'market', 'shops', 'farming', 'livestock', 'fishing', 'forest', 'wildlife', 'water', 'road', 'vehicles', 'rail', 'airport', 'port', 'energy', 'oil', 'mining', 'factory', 'construction', 'housing', 'bank', 'offices', 'government', 'election', 'court', 'police', 'army', 'hospital', 'school', 'university', 'sport', 'culture', 'religion', 'telecom', 'work', 'aid', 'weather', 'fire', 'protest', 'tourism', 'city', 'village', 'coast', 'landscape'
function Get-LibraryPath([string]$Root, [string]$Cc) { return (Join-Path $Root "data/photo-library/$Cc.json") }
function Read-Library([string]$Root, [string]$Cc) {
  $path = Get-LibraryPath $Root $Cc
  $lib = [pscustomobject]@{ reach = 120; photos = (New-Object System.Collections.Generic.List[object]); no = (New-Object System.Collections.Generic.HashSet[string]) }
  if (-not (Test-Path $path)) { return $lib }
  $o = [IO.File]::ReadAllText($path, $utf8) | ConvertFrom-Json
  if ($o.reach) { $lib.reach = [int]$o.reach }
  foreach ($p in @($o.photos)) { if ($p) { $p | Add-Member mark (Get-Mark ([string]$p.source)) -Force; $lib.photos.Add($p) } }
  foreach ($m in @($o.no)) { if ($m) { [void]$lib.no.Add([string]$m) } }
  return $lib
}
# Photos turned down by eye, one file name to a line in data/story-photos-never.txt: never
# shown, and never taken into the library again.
# May a story keep the picture it has? Not once the picture is on the list of those turned
# down. Until 28 Dec 2026 one already published stayed for as long as its story did.
function Test-KeepsPhoto($Photo, $NeverUse) { return -not $NeverUse.ContainsKey((Get-Mark ([string]$Photo.source))) }
function Get-NeverMarks([string]$Root) {
  $path = Join-Path $Root 'data/story-photos-never.txt'
  $marks = @{}
  if (Test-Path $path) { foreach ($l in [IO.File]::ReadAllLines($path, $utf8)) { $l = $l.Trim(); if ($l -and $l[0] -ne '#') { $marks[(Get-Mark (Get-FilePage $l))] = $true } } }
  return $marks
}
# A file name as Wikimedia writes its address: an accent is a code there ("%C3%A9"), a comma or
# a bracket is not. Until 25 Dec 2026 a name with an accent in the list above did nothing.
function Get-FilePage([string]$Name) {
  $n = [Uri]::EscapeDataString(($Name.Trim() -replace ' ', '_')) -replace "'", '%27'
  foreach ($c in ';', '@', '$', '!', '*', '(', ')', ',', '/', '~', ':') { $n = $n.Replace(('%{0:X2}' -f [int][char]$c), $c) }
  return 'https://commons.wikimedia.org/wiki/File:' + $n
}
# One photo to a line, so a day's change reads as one.
function Write-Library([string]$Root, [string]$Cc, $Library) {
  $path = Get-LibraryPath $Root $Cc
  $dir = Split-Path $path -Parent
  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
  $lines = foreach ($p in $Library.photos) { '  ' + ($p | Select-Object -Property * -ExcludeProperty mark | ConvertTo-Json -Depth 4 -Compress) }
  $no = (@($Library.no) | Sort-Object | ForEach-Object { '"' + $_ + '"' }) -join ','
  [IO.File]::WriteAllText($path, "{`"reach`":$($Library.reach),`"photos`":[`n" + (@($lines) -join ",`n") + "`n],`"no`":[$no]}`n", $utf8)
}
