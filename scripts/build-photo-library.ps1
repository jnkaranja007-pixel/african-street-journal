#Requires -Version 5.1
<#
.SYNOPSIS
  Keeps the paper's own library of recent, free photos: data/photo-library/<country>.json.
.DESCRIPTION
  Every story gets a picture (owner, 24 Dec 2026). The nightly search looks for the very
  person or place in a story and finds one for about half. The rest come from here: for each
  of the 55 countries a stock of good photos of its markets, courts, ports, clinics, farms
  and streets, looked at beforehand, enough that none comes back within 45 days.

  1. It walks the country's own collections on Wikimedia Commons ("Markets in Chad", "2025 in
     Chad", "N'Djamena") and the smaller ones below them. No keyword search: that was too busy
     to answer two times in three on 24 Dec 2026, and "Kenya" also finds people of that name.
  2. A free Google model looks at every photo once and says what is on it. Children, faces a
     friend would know, blurred or empty pictures and drawings are left out for good. Where
     people can be seen, a second look is for their faces alone.
  3. What is kept says what it shows, who took it and under which licence. The first photos of
     every country were picked by eye (24 Dec 2026); they carry "eye" and are taken first.

  It runs once a day (photo-library.yml), starts with the country that has the fewest unused
  photos, and stops at its time limit. Nothing is paid for: it uses a Google model (Gemma)
  that no other job here uses, so it takes no allowance from the translations.
.USAGE
  ./scripts/build-photo-library.ps1 -Agent 'my-paper/1.0 (https://example.com)'
  ./scripts/build-photo-library.ps1 -Only td,er -MaxMinutes 10 -Review C:/temp/library.html
#>
param(
  [string]$Root = '',
  [string]$Only = '',
  # "2/5": the second of five equal shares of the countries, for runs side by side.
  [string]$Share = '',
  # Only list what it would look at, one file per country in this folder, for a person to judge.
  [string]$List = '',
  [string]$Cache = '',
  [string]$Review = '',
  [double]$MaxMinutes = 40,
  [int]$Want = 130,
  [int]$PauseMs = 0,
  [string]$Agent = 'daily-story-photos/1.0'
)
$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Split-Path $PSScriptRoot -Parent }
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$utf8 = New-Object Text.UTF8Encoding($false)
$clock = [Diagnostics.Stopwatch]::StartNew()
. (Join-Path $PSScriptRoot 'photo-tools.ps1')
$key = ([string]$env:GEMINI_API_KEY).Trim()
if (-not $key -and -not $List) { Write-Host '[library] no GEMINI_API_KEY: nobody to look at the photos, nothing done.'; exit 0 }

$capital = @{ dz = 'Algiers'; ao = 'Luanda'; bj = 'Cotonou'; bw = 'Gaborone'; bf = 'Ouagadougou'; bi = 'Bujumbura'; cv = 'Praia'; cm = 'Yaound{e}'; cf = 'Bangui'; td = "N'Djamena"; km = 'Moroni'; cg = 'Brazzaville'; cd = 'Kinshasa'; ci = 'Abidjan'; dj = 'Djibouti City'; eg = 'Cairo'; gq = 'Malabo'; er = 'Asmara'; sz = 'Mbabane'; et = 'Addis Ababa'; ga = 'Libreville'; gm = 'Banjul'; gh = 'Accra'; gn = 'Conakry'; gw = 'Bissau'; ke = 'Nairobi'; ls = 'Maseru'; lr = 'Monrovia'; ly = 'Tripoli, Libya'; mg = 'Antananarivo'; mw = 'Lilongwe'; ml = 'Bamako'; mr = 'Nouakchott'; mu = 'Port Louis'; ma = 'Casablanca'; mz = 'Maputo'; na = 'Windhoek'; ne = 'Niamey'; ng = 'Lagos'; rw = 'Kigali'; st = 'S{a}o Tom{e}'; sn = 'Dakar'; sc = 'Victoria, Seychelles'; sl = 'Freetown'; so = 'Mogadishu'; za = 'Johannesburg'; ss = 'Juba'; sd = 'Khartoum'; tz = 'Dar es Salaam'; tg = 'Lom{e}'; tn = 'Tunis'; ug = 'Kampala'; eh = 'El Aai{u}n'; zm = 'Lusaka'; zw = 'Harare' }
$seedsIn = 'Agriculture|Airports|Banks|Bridges|Buildings|Cities|Construction|Courthouses|Dams|Education|Elections|Energy|Farming|Fishing|Forests|Government buildings|Health|Health care|Hospitals|Industry|Infrastructure|Markets|Mining|National parks|Police|Ports and harbours|Power stations|Protected areas|Rail transport|Retail|Roads|Schools|Shops|Solar power|Sports|Stadiums|Streets|Telecommunications|Tourism|Trade|Transport|Universities and colleges|Villages|Water supply|Water transport' -split '\|'
$seedsOf = 'Economy|Politics|Society|Culture|Military|Nature|Landscapes|Views|Aerial photographs|Skylines|Banks|Geography|Quality images|Featured pictures|Valued images|Beaches|Coasts|Mountains|Rivers|Lakes|Environment|Parliament|Climate|Ports and harbours|Police' -split '\|'
$seedsTown = 'Buildings in', 'Streets in', 'Markets in', 'Views of', 'Skylines of', 'Transport in', 'Port of', 'Roads in', 'Economy of'

# Collections that hold no news pictures.
$skipCollection = [regex]'(?i)\b(maps?|flags?|coats? of arms|logos?|diagrams?|charts?|stamps?|coins?|svg|videos?|audio|histor\w*|colonial|1[89]\d\ds?|200\d|201[01]|by (name|photographer|artist)|portraits?|politicians|presidents?|ministers?|wom[ae]n|men|child(ren)?|girls?|boys?|nud\w+|births|deaths|documents?|books?|drawings?|paintings?|artworks?|arts?|museums?|sculptures?|statues?|archaeolog\w*|fossils?|specimens?|taxa|species|flora|fauna|insects?|birds?|butterfl\w*|fungi|plants of|botan\w*|satellite|nasa|landsat|iss expedition|from space|wikipedia\w*|wikimedia\w*|wikimedians?|meetups?|editathons?|workshops?|conferences?|users?|screenshots?|unidentified|dishes|cuisine|food of|musicians?|music|actors?|singers?|templates?|needing|categor\w+|diaspora|expatriates|embass\w+ (of|in)|ambassadors?|sportspeople|players|visits? (by|of|to)|passports?|signs? in|graves?|cemeter\w*|skulls?|geolog\w*|minerals?|tombs?|pyramids?|temples? of|ancient|mummies|necropol\w*|olympi\w*|paralympi\w*|at the|ruins|demolished|former|people)\b'
$skipTitle = [regex]'(?i)(?<![a-z])(portrait|selfie|group photo|participants?|delegat\w+|president|minister|ambassador|general|captain|sergeant|lieutenant|girls?|boys?|child\w*|bab(y|ies)|bride|wedding|funeral|kids?|pupils?|museum|statue|mask|sculpture|dance\w*|singer|artist|flower|mushroom|lizard|snake|frog|dish|meal|soup|handshake|visits?|meets?|meeting)(?![a-z])'

# The walk: the newest photos in each collection, then the collections below it, widest first.
function Get-Candidates([string]$Cc, [int]$Reach, $Known) {
  $name = $land[$Cc].name
  $town = $capital[$Cc].Replace('{a}', [string][char]0xE3).Replace('{e}', [string][char]0xE9).Replace('{u}', [string][char]0xFA)
  $years = ((Get-Date).Year)..2016
  $seeds = @($years | ForEach-Object { "$_ in $name" }) + @($seedsIn | ForEach-Object { "$_ in $name" }) + @($seedsOf | ForEach-Object { "$_ of $name" }) + @($town) + @($seedsTown | ForEach-Object { "$_ $town" })
  $real = New-Object System.Collections.Generic.HashSet[string]
  foreach ($b in @(Split-Batch $seeds 50)) {
    $a = Invoke-Wiki 'commons.wikimedia.org' @{ action = 'query'; prop = 'categoryinfo'; titles = (($b | ForEach-Object { "Category:$_" }) -join '|') }
    if (-not $a) { continue }
    foreach ($p in $a.query.pages) { if ($p.PSObject.Properties['categoryinfo']) { [void]$real.Add(($p.title -replace '^Category:', '')) } }
  }
  $queue = New-Object System.Collections.Generic.Queue[object]
  $met = New-Object System.Collections.Generic.HashSet[string]
  foreach ($s in $seeds) { if ($real.Contains($s) -and $met.Add($s)) { $queue.Enqueue([pscustomobject]@{ name = $s; depth = 0 }) } }
  $found = New-Object System.Collections.Generic.List[object]
  $got = New-Object System.Collections.Generic.HashSet[string]
  $looks = @{}
  $read = 0
  while ($queue.Count -and $read -lt $Reach -and (Test-TimeLeft)) {
    $c = $queue.Dequeue(); $read++
    $q = @{ action = 'query'; generator = 'categorymembers'; gcmtitle = "Category:$($c.name)"; gcmtype = 'file'; gcmlimit = '50'; gcmsort = 'timestamp'; gcmdir = 'desc'; list = 'categorymembers'; cmtitle = "Category:$($c.name)"; cmtype = 'subcat'; cmlimit = '200' } + $imageFields
    $a = Invoke-Wiki 'commons.wikimedia.org' $q
    if (-not $a -or -not $a.PSObject.Properties['query']) { continue }
    $here = 0
    foreach ($x in (Read-Photos $a)) {
      $shape = $x.w / $x.h
      if ($x.w -lt 1600 -or $shape -lt 1.25 -or $shape -gt 2.2 -or $Known.Contains($x.mark) -or $got.Contains($x.mark)) { continue }
      $title = $x.title -replace '_', ' '
      if ($skipTitle.IsMatch($title) -or $young.IsMatch($title + ' | ' + $c.name) -or $somebody.IsMatch($title) -or $unrest.IsMatch($title + ' | ' + $c.name)) { continue }
      # No more than two of one scene, or ten of one collection.
      $look = ($title -replace '[\d\W_]+', ' ').Trim().ToLowerInvariant(); $look = $look.Substring(0, [Math]::Min(40, $look.Length)) + '|' + $x.credit
      $looks[$look] = 1 + [int]$looks[$look]
      if ($looks[$look] -gt 2 -or $here -ge 10) { continue }
      $here++; [void]$got.Add($x.mark)
      $x | Add-Member from $c.name
      $found.Add($x)
    }
    if ($c.depth -lt 3 -and $a.query.PSObject.Properties['categorymembers']) {
      foreach ($s in $a.query.categorymembers) {
        $n = $s.title -replace '^Category:', ''
        if (-not $skipCollection.IsMatch((Get-Folded $n)) -and $met.Add($n)) { $queue.Enqueue([pscustomobject]@{ name = $n; depth = $c.depth + 1 }) }
      }
    }
  }
  # One from each collection in turn, newest first, so the first thirty are thirty subjects.
  $turn = @{}
  $sorted = @($found | Sort-Object @{ Expression = { -$_.year } } | ForEach-Object { $turn[$_.from] = 1 + [int]$turn[$_.from]; [pscustomobject]@{ turn = $turn[$_.from]; it = $_ } } | Sort-Object turn, @{ Expression = { -$_.it.year } } | ForEach-Object { $_.it })
  return [pscustomobject]@{ photos = $sorted; read = $read; more = ($queue.Count -gt 0) }
}

$lookers = 'gemma-4-31b-it', 'gemma-4-26b-a4b-it'
$looksFor = @'
You sort pictures for the photo library of a serious daily newspaper about Africa. They will stand beside news stories as file photos. For each number you get a caption and one picture. Look at the picture itself, never only at the caption, and judge each number alone. Answer all of these for every number:
- shows: what can be seen in the picture, plainly, in at most twelve words, without guessing names.
- kind: "photo" for an ordinary photograph of a real scene, taken on the ground or from a plane or drone. Otherwise "satellite", "diagram", "map", "drawing", "document", "screen" or "object" (one thing on a plain background).
- child: true if a child or teenager can be seen from near enough to make out the face, also in a classroom or a group.
- face: true if an adult's face is clear enough that a friend would know who it is. A big crowd, and people far off or turned away, are false.
- people: true if anybody at all can be seen.
- poor: true if it is blurred, very dark, crooked, badly cropped, black-and-white, or has a date, a frame or writing printed on it, or is mostly a wall, a sign, leaves, sky or empty ground.
- mood: "cheerful", "neutral" or "grim".
- name: the one company, bank, hotel, school, club, church or organisation the picture is about, if it is about one. "" for a public place, a street, a market, a ministry, a port, a view.
- tags: one to three words for what it could illustrate, the best first, only from this list: {tags}.
- score: 5 = a front page would print it; 4 = a good news picture; 3 = usable; 2 = dull or says nothing; 1 = bad.
Answer with JSON only: {"photos":[{"n":1,"shows":"...","kind":"photo","child":false,"face":false,"people":true,"poor":false,"mood":"neutral","name":"","tags":["market"],"score":4}]}
'@.Replace('{tags}', ($photoTags -join ', '))
# Why a photo is left out, or nothing. An answer that leaves something out is no answer.
function Get-LibraryFault($Look) {
  $says = { param($n) ([string]$Look.$n).Trim().ToLowerInvariant() }
  foreach ($n in 'shows', 'kind', 'child', 'face', 'people', 'poor', 'mood', 'score') { if (-not (& $says $n)) { return "no answer on $n" } }
  if ((& $says 'kind') -ne 'photo') { return 'not a photo: ' + (& $says 'kind') }
  foreach ($n in 'child', 'face', 'poor') { if ((& $says $n) -ne 'false') { return $n } }
  $score = 0
  if (-not [int]::TryParse((& $says 'score'), [ref]$score) -or $score -lt 3) { return 'score ' + (& $says 'score') }
  if (-not @($Look.tags | Where-Object { $photoTags -contains $_ }).Count) { return 'no tag' }
  return ''
}

# --- The run --------------------------------------------------------------------------------------
$sinceUsed = @{}
$usedPath = Join-Path $Root 'data/story-photos-used.json'
if (Test-Path $usedPath) {
  $limit = (Get-Date).ToUniversalTime().AddDays(-45).ToString('yyyy-MM-dd')
  foreach ($d in ([IO.File]::ReadAllText($usedPath, $utf8) | ConvertFrom-Json).PSObject.Properties) { if ($d.Name -ge $limit) { foreach ($m in $d.Value) { $sinceUsed[$m] = $true } } }
}
$wanted = @($Only -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$slice = [regex]::Match($Share, '^(\d+)/(\d+)$')
$turn = -1
$desks = foreach ($cc in ($land.Keys | Sort-Object)) {
  $turn++
  if ($slice.Success -and $turn % [int]$slice.Groups[2].Value -ne [int]$slice.Groups[1].Value - 1) { continue }
  if ($wanted.Count -and $wanted -notcontains $cc) { continue }
  $lib = Read-Library $Root $cc
  [pscustomobject]@{ cc = $cc; lib = $lib; fresh = @($lib.photos | Where-Object { -not $sinceUsed.ContainsKey($_.mark) }).Count; line = $null; at = 0; looked = 0; told = 0; new = 0; done = $false }
}
$desks = @($desks)
$neverUse = Get-NeverMarks $Root
$why = @{}
if ($List) {
  New-Item -ItemType Directory -Force -Path $List | Out-Null
  foreach ($d in $desks) {
    $known = New-Object System.Collections.Generic.HashSet[string]
    foreach ($p in $d.lib.photos) { [void]$known.Add($p.mark) }
    foreach ($m in $d.lib.no) { [void]$known.Add($m) }
    foreach ($m in $neverUse.Keys) { [void]$known.Add($m) }
    $walk = Get-Candidates $d.cc $d.lib.reach $known
    Write-Host ("[library] {0}: {1} to look at, {2} collections read, {3:N1} min" -f $d.cc, @($walk.photos).Count, $walk.read, $clock.Elapsed.TotalMinutes)
    [IO.File]::WriteAllText((Join-Path $List "$($d.cc).json"), (ConvertTo-Json @($walk.photos | Select-Object -First 200) -Depth 4 -Compress), $utf8)
  }
  exit 0
}
# Every country to 30 first, then to 60, then to what is wanted: a run cut short is fair to all.
foreach ($goal in @(30, 60, $Want | Sort-Object -Unique)) {
  foreach ($d in @($desks | Sort-Object fresh, cc)) {
    while ($d.fresh -lt $goal -and -not $d.done -and (Test-TimeLeft)) {
      if ($null -eq $d.line) {
        $known = New-Object System.Collections.Generic.HashSet[string]
        foreach ($p in $d.lib.photos) { [void]$known.Add($p.mark) }
        foreach ($m in $d.lib.no) { [void]$known.Add($m) }
        foreach ($m in $neverUse.Keys) { [void]$known.Add($m) }
        $walk = Get-Candidates $d.cc $d.lib.reach $known
        $d.line = @($walk.photos); $d.at = 0
        # Little left in what it read: next time it reads further.
        if ($walk.more -and $d.line.Count -lt 60 -and $d.lib.reach -lt 900) { $d.lib.reach += 120 }
      }
      $batch = @($d.line | Select-Object -Skip $d.at -First 6)
      if (-not $batch.Count) { $d.done = $true; break }
      $d.at += $batch.Count
      $parts = New-Object System.Collections.Generic.List[object]
      $n = 0
      foreach ($x in $batch) {
        $n++
        $bytes = Get-Picture $x.thumb
        $parts.Add(@{ type = 'text'; text = "Number $n. Caption: $(($x.title -replace '_', ' ')) ($($x.from), $($x.year))" })
        if ($bytes) { $parts.Add(@{ type = 'image_url'; image_url = @{ url = 'data:image/jpeg;base64,' + [Convert]::ToBase64String($bytes) } }) } else { $parts.Add(@{ type = 'text'; text = '(no picture came: answer kind "none")' }) }
      }
      $answer = Invoke-Google $lookers $looksFor $parts.ToArray() $key
      if (-not $answer) { if (@($lookers | Where-Object { -not $script:spent.ContainsKey($_) }).Count) { continue }; $MaxMinutes = 0; break }
      # Where people can be seen, a second look for faces alone.
      $people = @(foreach ($v in @($answer.photos)) { $i = [int]$v.n - 1; if ($i -ge 0 -and $i -lt $batch.Count -and ([string]$v.people) -ne 'false' -and -not (Get-LibraryFault $v)) { $i } })
      $faces = @{}
      if ($people.Count) { $f = Get-FaceFaults @($people | ForEach-Object { $batch[$_].thumb }) $key; for ($j = 0; $j -lt $people.Count; $j++) { $faces[$people[$j]] = $f[$j] } }
      foreach ($v in @($answer.photos)) {
        $i = [int]$v.n - 1
        if ($i -lt 0 -or $i -ge $batch.Count) { continue }
        $x = $batch[$i]; $d.looked++
        $fault = Get-LibraryFault $v
        if (-not $fault) { $fault = [string]$faces[$i] }
        if ($fault) { $why[$fault] = 1 + [int]$why[$fault]; if ($fault -notlike 'no answer*' -and $fault -notlike 'nobody looked*' -and $fault -notlike '*none') { [void]$d.lib.no.Add($x.mark) }; continue }
        $credit = $x.credit -replace '\s*\((talk|contribs)\)', ''
        if (-not $credit) { $credit = 'Wikimedia Commons' } elseif ($credit.Length -gt 60) { $credit = $credit.Substring(0, 57).Trim() + '...' }
        $d.lib.photos.Add([pscustomobject][ordered]@{
            shows = [string]$v.shows; tags = @($v.tags | Where-Object { $photoTags -contains $_ } | Select-Object -First 3); people = ([string]$v.people -eq 'true'); mood = ([string]$v.mood).ToLowerInvariant(); name = [string]$v.name; score = [int]$v.score
            from = $x.from; year = $x.year; credit = $credit; license = $x.licence; licenseUrl = $x.licenceUrl; source = $x.source; url = ($x.thumb -replace '\?.*$', ''); w = $x.w; h = $x.h; mark = $x.mark
          })
        $d.fresh++; $d.new++
      }
      Write-Library $Root $d.cc $d.lib
    }
    if ($d.looked -gt $d.told) { $d.told = $d.looked; Write-Host ("[library] {0:N0} min, to {1}: {2} has {3} unused, {4} of {5} looked at kept" -f $clock.Elapsed.TotalMinutes, $goal, $d.cc, $d.fresh, $d.new, $d.looked) }
  }
}
foreach ($d in @($desks | Sort-Object fresh, cc)) { Write-Host ("[library] {0}: {1} unused photos ({2} in all), {3} new, {4} looked at" -f $d.cc, $d.fresh, $d.lib.photos.Count, $d.new, $d.looked) }
foreach ($k in ($why.Keys | Sort-Object { -$why[$_] })) { Write-Host ("[library] left out {0}: {1}" -f $why[$k], $k) }
Write-Host ("[library] {0} looked at, {1} kept, {2} requests to Wikimedia, {3:N1} min" -f (($desks | Measure-Object looked -Sum).Sum), (($desks | Measure-Object new -Sum).Sum), $script:asked, $clock.Elapsed.TotalMinutes)
foreach ($m in $lookers) { Write-Host ("[library] {0}: {1} answers, {2} times busy or refusing" -f $m, [int]$script:answered[$m], [int]$script:busy[$m]) }
$thin = @($desks | Where-Object { $_.fresh -lt 20 })
if ($thin.Count) { Write-Host ("::warning::[library] fewer than 20 unused photos: {0}" -f (($thin | ForEach-Object { "$($_.cc) $($_.fresh)" }) -join ', ')) }

if ($Review) {
  $e = { param($t) [Net.WebUtility]::HtmlEncode([string]$t) }
  $cards = foreach ($d in $desks) { foreach ($p in $d.lib.photos) { "<div><img loading=lazy src=""$(& $e ($p.url -replace '/960px-', '/330px-'))""><b>$($d.cc) $($p.score)</b> $(& $e $p.shows) <i>$(& $e ($p.tags -join ', ')) | $(& $e $p.from) $($p.year) $(& $e $p.name)</i></div>" } }
  [IO.File]::WriteAllText($Review, "<!doctype html><meta charset=utf-8><style>body{margin:8px;font:12px/1.25 Segoe UI,sans-serif}main{display:grid;grid-template-columns:repeat(6,1fr);gap:10px}img{display:block;width:100%;aspect-ratio:16/9;object-fit:cover;background:#ddd}</style><main>$($cards -join '')</main>", $utf8)
}
exit 0
