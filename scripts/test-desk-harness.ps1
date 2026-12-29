#Requires -Version 5.1
<#
.SYNOPSIS
  End-to-end test of the writer's repair loop against a local stand-in model.
.DESCRIPTION
  write-briefs.ps1 is run for real, as a child process, with ASJ_OPENROUTER_URL pointed
  at an HttpListener in this process that answers with scripted drafts. Seven assignments,
  one per path through the loop:
    0  clean draft                         -> published as written, one call
    1  stock phrases + hedged why          -> one style rewrite fixes it
    2  countryLink "none" (Lisbon protest) -> dropped, no rewrite
    3  stock phrase the model keeps        -> one rewrite, then kept with notes
    4  hedged investor reason, score 70    -> published, investor score capped to 20
    5  style rewrite invents a figure      -> the first, fact-checked draft is published
    6  draft invents a month (Portuguese   -> date repair; the rewrite gives the source's
       source, 4 Nov 2026 Ebola case)         own date and is published
  No network, no key: everything stays on 127.0.0.1.
.USAGE
  pwsh -File scripts/test-desk-harness.ps1
#>

$ErrorActionPreference = 'Stop'
$writer = Join-Path $PSScriptRoot 'write-briefs.ps1'
$tmp = [IO.Path]::Combine([IO.Path]::GetTempPath(), 'asj-harness-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
$utf8 = New-Object Text.UTF8Encoding($false)
$passed = 0
function Assert-Harness([string]$Name, [bool]$Condition, [string]$Detail = '') {
  if (-not $Condition) {
    if ($script:logPath -and (Test-Path $script:logPath)) { Get-Content $script:logPath | Select-Object -Last 40 | ForEach-Object { Write-Host "    | $_" } }
    throw "FAIL $Name $Detail"
  }
  $script:passed++
  Write-Host "  PASS $Name"
}

# --- the assignments ------------------------------------------------------------------
function New-Item5([string]$Id, [string]$Title, [string]$Evidence) {
  return [ordered]@{
    itemId = $Id; title = $Title; source = 'Fixture Times'; url = "https://example.com/$Id"
    published = '2026-10-22T06:00:00Z'; articleEvidence = $Evidence
    editorialScore = 8.5; selectionScore = 8.5; confidence = 'high'; rankReasons = @('fixture')
  }
}
$items = @(
  (New-Item5 'port' 'Port opens new berth' 'The Fixtureland Ports Authority opened a new container berth at Port Nova on Monday. The berth adds capacity for 400,000 containers a year, the authority said. Shipping lines will start using it next month. The project cost 120 million dollars and was financed by a state bank. Truck drivers said queues at the gate were already shorter.'),
  (New-Item5 'fert' 'Ministry signs fertiliser deal' 'The agriculture ministry of Fixtureland signed a contract with a supplier for 50,000 tonnes of fertiliser on Tuesday. Deliveries start in March. The ministry said the price is 30 percent lower than last season. Farmers will buy it through cooperatives in every district, and the ministry will publish prices weekly.'),
  (New-Item5 'lisbon' 'Police clear Lisbon housing camp' 'Portuguese police cleared a protest camp in Lisbon on Wednesday and arrested 55 people. Protesters had camped in Rossio square for a week against rising rents. Police said the gathering was no longer legal. Organisers said they would return. The protests began in Porto earlier this month and spread to the capital.'),
  (New-Item5 'budget' 'Council adopts city budget' 'The Port Nova city council adopted its budget for next year on Thursday after a four-hour session. The budget totals 80 million dollars, with 25 million for roads and 15 million for water. The opposition voted against it. The mayor said road works start in January and that tenders open next week.'),
  (New-Item5 'tele' 'Telecom company expands network' 'Fixtel, the largest telecom company in Fixtureland, switched on 300 new mobile masts in rural districts on Friday. The company said 2 million people now have a signal for the first time. Fixtel did not say what the masts cost. The regulator said it would inspect coverage in December.'),
  (New-Item5 'amb' 'Hospital receives ambulances' 'The Port Nova general hospital received 12 new ambulances from the health ministry on Saturday. The hospital director said the vehicles will serve 6 rural clinics. Two of the ambulances carry intensive care equipment. The ministry said drivers have been trained and the vehicles enter service on Monday. It paid CFA60 million for them.'),
  (New-Item5 'cholera' 'Colera ja matou 5.103 pessoas na Fixtureland' 'O Instituto Nacional de Saude Publica da Fixtureland confirmou ate a data 5.103 mortos e 10.467 infectados com colera, segundo o boletim de terca-feira, 3 de Novembro de 2026. Nas ultimas 24 horas morreram 45 pessoas e houve 53 novos casos. Estao internados 980 doentes em oito provincias. O surto ja ultrapassa o de 2014, que fez 11.325 mortos.')
)
# Published on 3 Nov, like the Folha 8 report: the stamp grounds the 11 in "March 11".
$items[6].published = '2026-11-03T18:36:30Z'
$feed = [ordered]@{ fetched = '2026-10-22T06:30:00Z'; byCountry = [ordered]@{ xx = [ordered]@{ country = 'Fixtureland'; items = $items } } }
$feedPath = Join-Path $tmp 'feed.json'
# The night's exchange rates, made up: 600 CFA francs to the dollar, today.
$fxPath = Join-Path $tmp 'fx-history.json'
[IO.File]::WriteAllText($fxPath, ('{"base":"USD","days":["' + [DateTime]::UtcNow.ToString('yyyy-MM-dd') + '"],"rates":{"XOF":[600.0],"XAF":[600.0]}}'))
[IO.File]::WriteAllText($feedPath, ($feed | ConvertTo-Json -Depth 10), $utf8)

# --- the stand-in model -----------------------------------------------------------------
# Drafts are keyed by assignment title and by whether the prompt is a repair. Each first
# draft passes every fact check (figures all come from its packet), so only the paths
# under test differ.
$responder = {
  param($PromptText)
  # The standards editor (scripts/editor-desk.ps1): it drops the council budget as soft
  # news, sends the telecom story back for context (and passes the rewrite), sends
  # the ambulance story back (whose rewrite invents a figure), and answers the cholera
  # story with prose, which the desk must survive. It grades the fertiliser story soft
  # news (standards 2). It fails two why lines and writes its own: the port's stands, the
  # ambulances' has a figure nobody gave. The same with two headlines: the port's stands, the
  # ambulances' has lost its 12.
  if ($PromptText -match '^STORY' -and $PromptText -match 'SOURCE PACKET') {
    $g = [ordered]@{ context = 4; headline = 4; why = 4; clarity = 4; country = 4; standards = 4 }
    $fixes = @()
    if ($PromptText -match 'Headline: Port Nova council adopts') { $g.standards = 1 }
    elseif ($PromptText -match 'Headline: Fixtel switches on' -and $PromptText -notmatch 'served by 300 new masts') { $g.context = 2; $fixes = @('Say what the 300 masts the packet names change for the 2 million people.') }
    elseif ($PromptText -match 'Headline: Port Nova hospital receives') { $g.context = 2; $fixes = @('Say that the health ministry sent the ambulances, as the packet does.') }
    elseif ($PromptText -match 'Headline: Cholera has killed') { return 'The story reads well to me.' }
    # Soft at 2: held while the others try for the slot. The country ends with four other
    # stories, so the fertiliser story stays out (28 Dec 2026; it used to run).
    elseif ($PromptText -match 'Headline: Ministry buys 50,000 tonnes') { $g.standards = 2 }
    $g['problems'] = @()
    $g['fixes'] = $fixes
    if ($PromptText -match 'Headline: Port Nova opens berth') { $g.why = 2; $g['whyline'] = 'Truck drivers at Port Nova already wait in shorter queues at the gate, and the state bank that financed the project carries its cost.'; $g['newhead'] = 'Fixtureland opens a port berth for 400,000 containers a year.' }
    elseif ($PromptText -match 'Headline: Port Nova hospital receives') { $g.why = 1; $g['whyline'] = 'Patients of the 6 rural clinics get 45 trained drivers with the ambulances the health ministry sent on Saturday.'; $g['newhead'] = 'Port Nova hospital receives ambulances for its rural clinics' }
    # In the told-already run it reads two stories as repeats; the paper has only one of them.
    if ($env:ASJ_HARNESS_TOLD -and $PromptText -match ('Headline: [^\r\n]*(?:' + $env:ASJ_HARNESS_TOLD + ')')) { $g['told'] = $true }
    return ($g | ConvertTo-Json -Compress)
  }
  # The side-by-side ranking call (Invoke-CountryRanking): the stand-in editor orders by
  # this list, which is not the order the scores give, so the test sees it applied.
  if ($PromptText -match 'RANK THE STORIES') {
    $priority = @('Cholera', 'fertiliser', 'ambulances', 'masts', 'berth', 'budget')
    $found = @()
    foreach ($rm in [regex]::Matches($PromptText, '(?m)^\[(\d+)\] ([^\r\n]+)')) {
      $rank = 99
      for ($q = 0; $q -lt $priority.Count; $q++) { if ($rm.Groups[2].Value -match $priority[$q]) { $rank = $q; break } }
      $found += [pscustomobject]@{ i = [int]$rm.Groups[1].Value; r = $rank }
    }
    # The stand-in editor also reads the council story's dek as a different event.
    $off = @()
    foreach ($rm in [regex]::Matches($PromptText, '(?m)^\[(\d+)\] ([^\r\n]+)')) { if ($rm.Groups[2].Value -match 'council adopts') { $off += [int]$rm.Groups[1].Value } }
    # In the same-event run it also reads one story as a repeat of another.
    $dup = @()
    if ($env:ASJ_HARNESS_DUP) {
      foreach ($rm in [regex]::Matches($PromptText, '(?m)^\[(\d+)\] ([^\r\n]+)')) { if ($rm.Groups[2].Value -match $env:ASJ_HARNESS_DUP) { $dup += [int]$rm.Groups[1].Value } }
    }
    return ([ordered]@{ order = @($found | Sort-Object r | ForEach-Object { $_.i }); mismatch = $off; duplicate = $dup } | ConvertTo-Json -Compress)
  }
  # The dek rewrite for a story the editor flagged (Get-RepairedDek).
  if ($PromptText -match 'WRITE THE SUMMARY LINE') {
    if ($PromptText -match 'Headline: Port Nova opens berth') { return '{"dek":"Shipping lines start using the berth next month, and truck drivers say queues at the gate are already shorter."}' }
    return '{"dek":"Opposition councillors voted against the plan, which gives roads 25 million dollars and water 15 million."}'
  }
  $lens = [ordered]@{
    farmers = [ordered]@{ why = 'The report establishes no direct effect on farming or rural livelihoods in Fixtureland.'; score = 5 }
    investors = [ordered]@{ why = 'The packet names a public body and a state bank acting on port capacity for shipping companies.'; score = 70 }
    diaspora = [ordered]@{ why = 'The report establishes no direct effect on diaspora travel, families or cross-border money.'; score = 10 }
  }
  $title = ''
  if ($PromptText -match '\[(\d+)\] ASSIGNED - ([^\r\n]+)') { $item = [int]$Matches[1]; $title = $Matches[2].Trim() } else { $item = 0 }
  $styleRepair = $PromptText -match 'REPAIR: Your previous draft'
  $anyRepair = $PromptText -match 'REPAIR:'
  $link = 'in-country'
  $headline = ''; $dek = ''; $paragraphs = @(); $why = ''
  switch ($title) {
    'Port opens new berth' {
      $headline = 'Port Nova opens berth for 400,000 containers a year'
      $dek = 'Shipping lines start using the new berth next month, after a project the authority says cost 120 million dollars.'
      $paragraphs = @(
        'The Fixtureland Ports Authority said on Monday it had opened a container berth at Port Nova, adding room for 400,000 containers a year.',
        'A state bank financed the 120 million dollar project, and shipping lines will begin using the berth next month, according to the authority.',
        'Truck drivers waiting at the port gate said queues had already become shorter since the berth opened. The authority did not say whether further expansion is planned at the site.')
      $why = 'Shipping lines and truck drivers at Port Nova gain berth space and shorter queues at the gate.'
      # Offered the deeper form (write-briefs -DeepEvidenceWords), the draft takes a fourth
      # paragraph: the third splits in two.
      # And its dek runs past the page's 180 characters.
      if ($PromptText -match 'LENGTH FOR THIS ASSIGNMENT') {
        $dek = 'Shipping lines start using the new berth next month, after a project the authority says cost 120 million dollars, financed by a state bank, while truck drivers waiting at the gate say queues have already become shorter'
        $paragraphs = @($paragraphs[0], $paragraphs[1],
          'Truck drivers waiting at the port gate said queues had already become shorter since the berth opened.',
          'The authority did not say whether further expansion is planned at the site.')
      }
    }
    'Ministry signs fertiliser deal' {
      $headline = 'Ministry buys 50,000 tonnes of fertiliser at lower price'
      $dek = 'Deliveries start in March through district cooperatives, and the ministry will publish prices every week.'
      $p3 = 'Cooperatives in every district will sell the fertiliser to farmers, and the ministry will publish prices weekly so buyers can compare them.'
      $why = 'Farmers buying through district cooperatives will pay 30 percent less for fertiliser arriving in March.'
      if (-not $styleRepair) {
        $p3 = 'This move underscores a broader strategy and is crucial for food security across the country, as farmers prepare for the planting season ahead.'
        $why = 'Farmers may benefit from cheaper fertiliser next season if deliveries arrive on time.'
      }
      $paragraphs = @(
        'The agriculture ministry of Fixtureland signed a contract on Tuesday with a supplier for 50,000 tonnes of fertiliser, with deliveries due to start in March.',
        'The price is 30 percent below last season''s, the ministry said, a saving it attributed to the size of the order placed with the supplier.',
        $p3)
    }
    'Police clear Lisbon housing camp' {
      $link = 'none'
      $headline = 'Police clear Lisbon housing protest camp and arrest 55'
      $dek = 'Protesters had camped in Rossio square for a week against rising rents, and organisers say they will return soon.'
      $paragraphs = @(
        'Portuguese police cleared a protest camp in Lisbon on Wednesday and arrested 55 people who had camped in Rossio square for a week against rising rents.',
        'Police said the gathering was no longer legal. Organisers said they would return to the square, and the protests that began in Porto have spread to the capital.',
        'The camp was the largest of several set up this month by groups protesting against housing costs in Portuguese cities, according to the organisers.')
      $why = 'Protesters in Lisbon were arrested and their camp removed after a week in Rossio square.'
    }
    'Council adopts city budget' {
      $headline = 'Port Nova council adopts 80 million dollar budget'
      $dek = 'Roads get 25 million dollars and water 15 million, and the mayor says road works start in January.'
      $paragraphs = @(
        'After a four-hour session on Thursday, the Port Nova city council approved its budget for next year, with total spending of 80 million dollars.',
        'Roads get 25 million dollars of that and water 15 million. Opposition councillors voted against the budget, the council said after the session ended.',
        'Councillors called the vote a pivotal moment for the city. The mayor said road works paid for by the budget will start in January. The packet does not say when tenders close.')
      $why = 'Port Nova residents will see road works from January funded by the new 80 million dollar budget.'
    }
    'Telecom company expands network' {
      $headline = 'Fixtel switches on 300 rural masts, reaching 2 million people'
      $dek = 'The regulator says it will inspect the new coverage in December, while the company has not disclosed the cost.'
      $paragraphs = @(
        'Fixtel switched on 300 new mobile masts across rural districts of Fixtureland on Friday, the company said. It is the largest telecom company in the country.',
        'The company said 2 million people now have a mobile signal for the first time. Fixtel did not say how much the new masts cost to build.',
        'The telecoms regulator said it would inspect the coverage in December to check that the rural districts named by the company are served.')
      $why = 'About 2 million people in rural districts have a mobile signal for the first time.'
      if ($PromptText -match 'REPAIR: The standards editor') { $why = 'About 2 million people in rural districts have a mobile signal for the first time, served by 300 new masts.' }
      $lens.investors = [ordered]@{ why = 'Investors could see higher returns if the company keeps growing its rural network.'; score = 70 }
    }
    'Hospital receives ambulances' {
      $headline = 'Port Nova hospital receives 12 ambulances for rural clinics'
      $dek = 'The vehicles enter service on Monday with trained drivers, and two carry intensive care equipment.'
      $p1 = 'The Port Nova general hospital received 12 much-needed ambulances from the health ministry on Saturday, the hospital director said.'
      if ($anyRepair) { $p1 = 'The Port Nova general hospital received 12 ambulances from the health ministry on Saturday, which will serve 9,999 patients, the director said.' }
      $paragraphs = @(
        $p1,
        'The vehicles will serve 6 rural clinics, the director said, and the ministry said two of them carry intensive care equipment.',
        'The ministry said the drivers have been trained and that the vehicles will enter service on Monday at the rural clinics they are assigned to, which until now have shared a single vehicle between them. It paid CFA60 million for the 12.')
      $why = 'Patients at 6 rural clinics get ambulance cover, two with intensive care equipment.'
    }
    'Colera ja matou 5.103 pessoas na Fixtureland' {
      $headline = 'Cholera has killed 5,103 people in Fixtureland, institute says'
      $dek = 'Another 45 people died and 53 new cases were recorded in a day, with 980 patients in hospital across eight provinces.'
      # The month passes the number check: 11 and 2026 are in the publication stamp.
      $p1 = 'The National Institute of Public Health has confirmed 5,103 deaths and 10,467 infections from cholera in Fixtureland as of March 11, 2026.'
      if ($anyRepair) { $p1 = 'The National Institute of Public Health has confirmed 5,103 deaths and 10,467 infections from cholera in Fixtureland, according to its bulletin of Tuesday, November 3.' }
      $paragraphs = @(
        $p1,
        'In the last 24 hours, 45 people died and 53 new cases were recorded. The institute said 980 patients are in hospital in eight provinces.',
        'The outbreak has already passed the one in 2014, which killed 11,325 people. The institute did not say when it expects the number of new cases to fall.')
      $why = 'Families in eight provinces face an outbreak that has now killed more people than the one in 2014.'
    }
  }
  $words = ([regex]::Matches(($paragraphs -join ' '), '[\p{L}\p{N}]+')).Count
  $story = [ordered]@{ item = $item; countryLink = $link; topic = 'Business'; headline = $headline; dek = $dek; paragraphs = $paragraphs; wordCount = $words; why = $why; lenses = $lens }
  # Reach: the outbreak matters most, the council budget least; the rest send none, as a
  # cached story from before reach existed would, and count as 3.
  if ($title -like 'Colera*') { $story['reach'] = 5 } elseif ($title -eq 'Council adopts city budget') { $story['reach'] = 1 }
  if ($env:ASJ_HARNESS_SOFT -and $title -eq 'Hospital receives ambulances') { $story['headline'] = $env:ASJ_HARNESS_SOFT; $story['reach'] = 2 }
  return ([ordered]@{ stories = @($story) } | ConvertTo-Json -Depth 8 -Compress)
}

$listener = New-Object System.Net.HttpListener
$port = 0
for ($try = 0; $try -lt 10 -and -not $listener.IsListening; $try++) {
  $port = Get-Random -Minimum 20000 -Maximum 45000
  $listener.Prefixes.Clear()
  $listener.Prefixes.Add("http://127.0.0.1:$port/")
  try { $listener.Start() } catch { $listener = New-Object System.Net.HttpListener }
}
if (-not $listener.IsListening) { throw 'could not start the stand-in model listener' }
$log = [hashtable]::Synchronized(@{ prompts = (New-Object System.Collections.ArrayList); requests = (New-Object System.Collections.ArrayList) })
$server = [PowerShell]::Create()
[void]$server.AddScript({
  param($Listener, $Log, $ResponderText)
  $respond = [scriptblock]::Create($ResponderText)
  while ($Listener.IsListening) {
    try { $ctx = $Listener.GetContext() } catch { break }
    try {
      $reader = New-Object IO.StreamReader($ctx.Request.InputStream, [Text.Encoding]::UTF8)
      $raw = $reader.ReadToEnd()
      # As OpenRouter does: every message's content must be a string. The 23 Oct 2026 desk
      # run died on "messages.0.content: Invalid input" - the style check's result had
      # overwritten $STYLE (PowerShell names ignore case) - and a stand-in that accepted
      # anything let it through.
      $req = $raw | ConvertFrom-Json
      # Or a list of text blocks marked for the cache, which only Claude's calls may carry.
      $marked = @($req.messages | Where-Object { $_.content -isnot [string] -and @($_.content).Count -eq 1 -and @($_.content)[0].type -eq 'text' -and @($_.content)[0].text -is [string] -and @($_.content)[0].cache_control.type -eq 'ephemeral' }).Count
      if ([string]$req.model -notlike 'anthropic/*') { $marked = 0 }
      $badContent = @($req.messages | Where-Object { $_.content -isnot [string] }).Count - $marked
      if ($badContent) {
        [void]$Log.prompts.Add('INVALID-CONTENT')
        $ctx.Response.StatusCode = 400
        $err = [Text.Encoding]::UTF8.GetBytes('{"error":{"message":"messages.0.content: Invalid input","code":400}}')
        $ctx.Response.OutputStream.Write($err, 0, $err.Length)
        continue
      }
      $prompt = [string]$req.messages[1].content
      [void]$Log.prompts.Add($prompt)
      # What each call asked for, so the test can tell which route a rewrite took. The
      # rewrite model (Claude on OpenRouter) takes no temperature and no length limits.
      [void]$Log.requests.Add([pscustomobject]@{
        model = [string]$req.model
        tier = [string]$req.service_tier
        temperature = [bool]$req.PSObject.Properties['temperature']
        limits = ($raw -match '"(?:minLength|maxLength|minItems|maxItems|minimum|maximum|const)"')
        style = ($prompt -match 'REPAIR: Your previous draft')
        repair = ($prompt -match 'REPAIR:')
        dateRepair = ($prompt -match 'REPAIR: The previous draft named dates')
        rank = ($prompt -match "RANK THE STORIES")
        dek = ($prompt -match "WRITE THE SUMMARY LINE")
        reasoningOff = ([bool]$req.PSObject.Properties['reasoning'] -and $req.reasoning.enabled -eq $false)
        maxTokens = [int]$req.max_tokens
        deep = ($prompt -match 'LENGTH FOR THIS ASSIGNMENT')
        mid = ($prompt -match 'LENGTH FOR THIS ASSIGNMENT' -and $prompt -match 'up to 260 words')
        marked = $marked
        systemChars = $(if ($marked) { ([string]@($req.messages[0].content)[0].text).Length } else { ([string]$req.messages[0].content).Length })
      })
      # A route that will not take the cache mark.
      if ($marked -and [string]$req.model -eq 'anthropic/unmarked') {
        $ctx.Response.StatusCode = 400
        $err = [Text.Encoding]::UTF8.GetBytes('{"error":{"message":"cache_control: Extra inputs are not permitted","code":400}}')
        $ctx.Response.OutputStream.Write($err, 0, $err.Length)
        continue
      }
      # A half-price tier with no room, as OpenRouter passes it on.
      if ([string]$req.model -eq 'stand-in/crowded' -and [string]$req.service_tier -eq 'flex') {
        $ctx.Response.StatusCode = 429
        $err = [Text.Encoding]::UTF8.GetBytes('{"error":{"message":"Resource unavailable for the flex tier","code":429}}')
        $ctx.Response.OutputStream.Write($err, 0, $err.Length)
        continue
      }
      # As OpenRouter answers a model that cannot take the call (404, not transient).
      if ([string]$req.model -eq 'stand-in/refuser') {
        $ctx.Response.StatusCode = 404
        $err = [Text.Encoding]::UTF8.GetBytes('{"error":{"message":"No endpoints found that support the requested parameters","code":404}}')
        $ctx.Response.OutputStream.Write($err, 0, $err.Length)
        continue
      }
      # As a used-up allowance answers: the first country is served, the next is refused.
      if ([string]$req.model -eq 'stand-in/quota' -and $prompt -match 'Country: Quotaland') {
        $ctx.Response.StatusCode = 400
        $err = [Text.Encoding]::UTF8.GetBytes('{"error":{"message":"You exceeded your current quota","code":400}}')
        $ctx.Response.OutputStream.Write($err, 0, $err.Length)
        continue
      }
      # As Claude Haiku 5.5 answered every rewrite on 10 Nov 2026: HTTP 200, the whole
      # allowance spent thinking, and no content.
      if ([string]$req.model -eq 'stand-in/silent') {
        $silent = [Text.Encoding]::UTF8.GetBytes('{"model":"stand-in","choices":[{"finish_reason":"length","message":{"role":"assistant","content":"","reasoning":"Thinking it over."}}],"usage":{"prompt_tokens":100,"completion_tokens":1400,"total_tokens":1500,"cost":0}}')
        $ctx.Response.ContentType = 'application/json'
        $ctx.Response.OutputStream.Write($silent, 0, $silent.Length)
        continue
      }
      $content = & $respond $prompt
      $body = [ordered]@{ model = 'stand-in'; choices = @(@{ message = @{ role = 'assistant'; content = $content } }); usage = @{ prompt_tokens = 100; completion_tokens = 100; total_tokens = 200; cost = 0; prompt_tokens_details = @{ cached_tokens = $(if ($marked) { 40 } else { 0 }) } } } | ConvertTo-Json -Depth 8 -Compress
      $bytes = [Text.Encoding]::UTF8.GetBytes($body)
      $ctx.Response.ContentType = 'application/json'
      $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    } catch {
      $ctx.Response.StatusCode = 500
    } finally { $ctx.Response.Close() }
  }
}).AddArgument($listener).AddArgument($log).AddArgument($responder.ToString())
$serverHandle = $server.BeginInvoke()

$outPath = Join-Path $tmp 'out.json'
$markOutPath = Join-Path $tmp 'out-mark.json'
$markMetricsPath = Join-Path $tmp 'metrics-mark.json'
$markLogPath = Join-Path $tmp 'writer-mark.log'
$noMarkOutPath = Join-Path $tmp 'out-nomark.json'
$noMarkMetricsPath = Join-Path $tmp 'metrics-nomark.json'
$noMarkLogPath = Join-Path $tmp 'writer-nomark.log'
$metricsPath = Join-Path $tmp 'metrics.json'
$logPath = Join-Path $tmp 'writer.log'
$refuseOutPath = Join-Path $tmp 'out-refused.json'
$refuseMetricsPath = Join-Path $tmp 'metrics-refused.json'
$refuseLogPath = Join-Path $tmp 'writer-refused.log'
$silentOutPath = Join-Path $tmp 'out-silent.json'
$silentMetricsPath = Join-Path $tmp 'metrics-silent.json'
$silentLogPath = Join-Path $tmp 'writer-silent.log'
$editorOutPath = Join-Path $tmp 'out-editor.json'
$editorMetricsPath = Join-Path $tmp 'metrics-editor.json'
$editorLogPath = Join-Path $tmp 'writer-editor.log'
$dupOutPath = Join-Path $tmp 'out-dup.json'
$dupMetricsPath = Join-Path $tmp 'metrics-dup.json'
$dupLogPath = Join-Path $tmp 'writer-dup.log'
$toldFeedPath = Join-Path $tmp 'feed-told.json'
$toldOutPath = Join-Path $tmp 'out-told.json'
$toldMetricsPath = Join-Path $tmp 'metrics-told.json'
$toldLogPath = Join-Path $tmp 'writer-told.log'
$deepOutPath = Join-Path $tmp 'out-deep.json'
$deepMetricsPath = Join-Path $tmp 'metrics-deep.json'
$deepLogPath = Join-Path $tmp 'writer-deep.log'
$tierOutPath = Join-Path $tmp 'out-tier.json'
$tierMetricsPath = Join-Path $tmp 'metrics-tier.json'
$tierLogPath = Join-Path $tmp 'writer-tier.log'
$crowdOutPath = Join-Path $tmp 'out-crowd.json'
$crowdMetricsPath = Join-Path $tmp 'metrics-crowd.json'
$crowdLogPath = Join-Path $tmp 'writer-crowd.log'
$stopFeedPath = Join-Path $tmp 'feed-stop.json'
$stopOutPath = Join-Path $tmp 'out-stop.json'
$stopMetricsPath = Join-Path $tmp 'metrics-stop.json'
$stopLogPath = Join-Path $tmp 'writer-stop.log'
$shortOutPath = Join-Path $tmp 'out-short.json'
$shortCachePath = Join-Path $tmp 'cache-short.json'
$shortLogPath = Join-Path $tmp 'writer-short.log'
$stopFeed = [ordered]@{ fetched = '2026-10-22T06:30:00Z'; byCountry = [ordered]@{
  xx = [ordered]@{ country = 'Fixtureland'; items = @($items[0], $items[4]) }
  yy = [ordered]@{ country = 'Quotaland'; items = @($items[1], $items[3], $items[5]) }
} }
[IO.File]::WriteAllText($stopFeedPath, ($stopFeed | ConvertTo-Json -Depth 10), $utf8)
# What the paper reported before (scripts/desk-notebook.ps1), made up like the rest.
$notePath = Join-Path $tmp 'notebook'
[void](New-Item -ItemType Directory -Force (Join-Path $notePath 'data/archive'))
$noteStories = 1..14 | ForEach-Object { '{"articleId":"' + ('b' * 18 + '{0:00}' -f $_) + '","headline":"Other matter ' + ([string][char](96 + $_) * 5) + '","dek":"Nothing."}' }
[IO.File]::WriteAllText((Join-Path $notePath 'data/archive/2026-10-03.js'), ('window.__ASJ_ARCHIVE_DAY = { byCountry: {' + "`n" + '"xx": [' + ($noteStories -join ',') + "]`n}, markets: {} };"), $utf8)
[IO.File]::WriteAllText((Join-Path $notePath 'data/archive/2026-10-15.js'), ('window.__ASJ_ARCHIVE_DAY = { byCountry: {' + "`n" + '"xx": [{"articleId":"cccccccccccccccccccc","headline":"Fixtel switches on 300 mobile masts in rural districts","dek":"The telecom company said 2 million people have a signal for the first time."}]' + "`n}, markets: {} };"), $utf8)
$toldFeed = [ordered]@{ fetched = '2026-10-22T06:30:00Z'; byCountry = [ordered]@{ xx = [ordered]@{ country = 'Fixtureland'; items = @($items[0], $items[4], $items[5]) } } }
[IO.File]::WriteAllText($toldFeedPath, ($toldFeed | ConvertTo-Json -Depth 10), $utf8)
$saved = @{}
foreach ($k in 'ASJ_OPENROUTER_URL','OPENROUTER_API_KEY','GEMINI_API_KEY','ASJ_PROVIDER','ASJ_MODEL','ASJ_FALLBACK_MODELS','ASJ_REWRITE_MODEL','ASJ_EDITOR_MODEL','ASJ_EDITOR_REVISE','ASJ_HARNESS_DUP','ASJ_HARNESS_SOFT','ASJ_HARNESS_TOLD','ASJ_NOTEBOOK','ASJ_WRITER_TIER') { $saved[$k] = [Environment]::GetEnvironmentVariable($k) }
try {
  $env:ASJ_OPENROUTER_URL = "http://127.0.0.1:$port/"
  $env:OPENROUTER_API_KEY = 'stand-in-key'
  $env:GEMINI_API_KEY = $null
  $env:ASJ_NOTEBOOK = $notePath
  $env:ASJ_PROVIDER = $null
  $env:ASJ_MODEL = 'stand-in/model'
  $env:ASJ_FALLBACK_MODELS = 'stand-in/fallback'
  $env:ASJ_REWRITE_MODEL = 'stand-in/rewriter'
  # The first three runs test the writer and its rewrites; the standards editor has a
  # run of its own below.
  $env:ASJ_EDITOR_MODEL = 'none'
  # The same engine as this test: pwsh in CI and on the desk.
  $exe = (Get-Process -Id $PID).Path
  # Six slots, so the seventh assignment is the reserve the desk reaches for.
  & $exe -NoProfile -ExecutionPolicy Bypass -File $writer -Only xx -InFile $feedPath -OutFile $outPath `
    -MetricsFile $metricsPath -FxHistoryFile $fxPath -NoCache -JsonMode -DelayMs 0 -MaxBriefs 6 *> $logPath
  $writerExit = $LASTEXITCODE
  $mainRequests = @($log.requests)
  # The same desk with a rewrite model that refuses every call: its rewrites must go
  # back to the writer's model, not be lost.
  $env:ASJ_REWRITE_MODEL = 'stand-in/refuser'
  & $exe -NoProfile -ExecutionPolicy Bypass -File $writer -Only xx -InFile $feedPath -OutFile $refuseOutPath `
    -MetricsFile $refuseMetricsPath -NoCache -JsonMode -DelayMs 0 -MaxBriefs 6 *> $refuseLogPath
  $refuseExit = $LASTEXITCODE
  $refuseRequests = @($log.requests)[$mainRequests.Count..($log.requests.Count - 1)]
  # And with a rewrite model that answers every call with nothing.
  $beforeSilent = $log.requests.Count
  $env:ASJ_REWRITE_MODEL = 'stand-in/silent'
  & $exe -NoProfile -ExecutionPolicy Bypass -File $writer -Only xx -InFile $feedPath -OutFile $silentOutPath `
    -MetricsFile $silentMetricsPath -NoCache -JsonMode -DelayMs 0 -MaxBriefs 6 *> $silentLogPath
  $silentExit = $LASTEXITCODE
  $silentRequests = @($log.requests)[$beforeSilent..($log.requests.Count - 1)]
  # And with the standards editor on.
  $beforeEditor = $log.requests.Count
  $env:ASJ_REWRITE_MODEL = 'stand-in/rewriter'
  $env:ASJ_EDITOR_MODEL = 'stand-in/editor'
  # The rewrite path is off by default (editor-desk.ps1); this run turns it on to cover it.
  $env:ASJ_EDITOR_REVISE = 'context,headline'
  & $exe -NoProfile -ExecutionPolicy Bypass -File $writer -Only xx -InFile $feedPath -OutFile $editorOutPath `
    -MetricsFile $editorMetricsPath -NoCache -JsonMode -DelayMs 0 -MaxBriefs 6 *> $editorLogPath
  $editorExit = $LASTEXITCODE
  $editorRequests = @($log.requests)[$beforeEditor..($log.requests.Count - 1)]
  $editorPrompts = @($log.prompts)[$beforeEditor..($log.prompts.Count - 1)]
  # And with an editor that has read two of three stories in the paper before.
  $env:ASJ_EDITOR_REVISE = $null
  $env:ASJ_HARNESS_TOLD = 'Fixtel|ambulances'
  & $exe -NoProfile -ExecutionPolicy Bypass -File $writer -Only xx -InFile $toldFeedPath -OutFile $toldOutPath `
    -MetricsFile $toldMetricsPath -NoCache -JsonMode -DelayMs 0 -MaxBriefs 6 *> $toldLogPath
  $toldExit = $LASTEXITCODE
  $env:ASJ_HARNESS_TOLD = $null
  # And with the ranking editor reading the ambulance story as a repeat of another.
  $env:ASJ_EDITOR_MODEL = 'none'
  $env:ASJ_HARNESS_DUP = 'ambulances'
  & $exe -NoProfile -ExecutionPolicy Bypass -File $writer -Only xx -InFile $feedPath -OutFile $dupOutPath `
    -MetricsFile $dupMetricsPath -NoCache -JsonMode -DelayMs 0 -MaxBriefs 6 *> $dupLogPath
  $dupExit = $LASTEXITCODE
  $env:ASJ_HARNESS_DUP = $null
  # And with every packet long enough for the deeper form (15 Dec 2026): the fixture
  # packets are short, so the threshold comes down to reach them.
  # No editor reads this run, and its hospital story comes back told as a gift.
  $env:ASJ_HARNESS_SOFT = 'Port Nova hospital receives supplies and 12 ambulances'
  $beforeDeep = $log.requests.Count
  & $exe -NoProfile -ExecutionPolicy Bypass -File $writer -Only xx -InFile $feedPath -OutFile $deepOutPath `
    -MetricsFile $deepMetricsPath -NoCache -JsonMode -DelayMs 0 -MaxBriefs 6 -DeepEvidenceWords 20 -MidEvidenceWords 20 *> $deepLogPath
  $deepExit = $LASTEXITCODE
  $env:ASJ_HARNESS_SOFT = $null
  $deepRequests = @($log.requests)[$beforeDeep..($log.requests.Count - 1)]
  $deepPrompts = @($log.prompts)[$beforeDeep..($log.prompts.Count - 1)]
  # And with Claude rewriting and editing: its repeated instructions carry the cache mark
  # (27 Dec 2026), once on a route that takes the mark and once on one that refuses it.
  $beforeMark = $log.requests.Count
  $env:ASJ_REWRITE_MODEL = 'anthropic/stand-in'
  $env:ASJ_EDITOR_MODEL = 'anthropic/stand-in'
  & $exe -NoProfile -ExecutionPolicy Bypass -File $writer -Only xx -InFile $feedPath -OutFile $markOutPath `
    -MetricsFile $markMetricsPath -NoCache -JsonMode -DelayMs 0 -MaxBriefs 6 *> $markLogPath
  $markExit = $LASTEXITCODE
  $markRequests = @($log.requests)[$beforeMark..($log.requests.Count - 1)]
  $beforeNoMark = $log.requests.Count
  $env:ASJ_REWRITE_MODEL = 'anthropic/unmarked'
  $env:ASJ_EDITOR_MODEL = 'anthropic/unmarked'
  & $exe -NoProfile -ExecutionPolicy Bypass -File $writer -Only xx -InFile $feedPath -OutFile $noMarkOutPath `
    -MetricsFile $noMarkMetricsPath -NoCache -JsonMode -DelayMs 0 -MaxBriefs 6 *> $noMarkLogPath
  $noMarkExit = $LASTEXITCODE
  $noMarkRequests = @($log.requests)[$beforeNoMark..($log.requests.Count - 1)]
  $env:ASJ_REWRITE_MODEL = 'stand-in/rewriter'
  $env:ASJ_EDITOR_MODEL = 'none'
  # And with the writer on its half-price tier (28 Dec 2026): once with room there, once
  # with none.
  $env:ASJ_WRITER_TIER = 'flex'
  $beforeTier = $log.requests.Count
  & $exe -NoProfile -ExecutionPolicy Bypass -File $writer -Only xx -InFile $feedPath -OutFile $tierOutPath `
    -MetricsFile $tierMetricsPath -NoCache -JsonMode -DelayMs 0 -MaxBriefs 6 *> $tierLogPath
  $tierExit = $LASTEXITCODE
  $tierRequests = @($log.requests)[$beforeTier..($log.requests.Count - 1)]
  $beforeCrowd = $log.requests.Count
  $env:ASJ_MODEL = 'stand-in/crowded'
  & $exe -NoProfile -ExecutionPolicy Bypass -File $writer -Only xx -InFile $feedPath -OutFile $crowdOutPath `
    -MetricsFile $crowdMetricsPath -NoCache -JsonMode -DelayMs 0 -MaxBriefs 6 *> $crowdLogPath
  $crowdExit = $LASTEXITCODE
  $crowdRequests = @($log.requests)[$beforeCrowd..($log.requests.Count - 1)]
  $env:ASJ_WRITER_TIER = $null
  # And with an API that stops answering after the first country (24 Dec 2026): once
  # with enough countries finished to publish, once without.
  $env:ASJ_MODEL = 'stand-in/quota'
  $env:ASJ_FALLBACK_MODELS = 'stand-in/quota'
  & $exe -NoProfile -ExecutionPolicy Bypass -File $writer -Only 'xx,yy' -InFile $stopFeedPath -OutFile $stopOutPath `
    -MetricsFile $stopMetricsPath -NoCache -JsonMode -DelayMs 0 -MinCountriesOnStop 1 *> $stopLogPath
  $stopExit = $LASTEXITCODE
  & $exe -NoProfile -ExecutionPolicy Bypass -File $writer -Only 'xx,yy' -InFile $stopFeedPath -OutFile $shortOutPath `
    -MetricsFile (Join-Path $tmp 'metrics-short.json') -CacheFile $shortCachePath -JsonMode -DelayMs 0 *> $shortLogPath
  $shortExit = $LASTEXITCODE
} finally {
  foreach ($k in $saved.Keys) { [Environment]::SetEnvironmentVariable($k, $saved[$k]) }
  $listener.Stop()
  $listener.Close()
  try { [void]$server.EndInvoke($serverHandle) } catch { }
  $server.Dispose()
}

try {
  Write-Host '[harness] writer against the stand-in model' -ForegroundColor Cyan
  if ($writerExit -ne 0) { Get-Content $logPath | Select-Object -Last 30 | ForEach-Object { Write-Host "    $_" } }
  Assert-Harness 'writer exits cleanly' ($writerExit -eq 0) "exit $writerExit"
  Assert-Harness 'every request sends text messages (the system prompt survives a style check)' (@($log.prompts | Where-Object { $_ -eq 'INVALID-CONTENT' }).Count -eq 0)
  Write-Host '[harness] the writer''s half-price tier' -ForegroundColor Cyan
  $plainIds = @(([IO.File]::ReadAllText($outPath, [Text.Encoding]::UTF8) | ConvertFrom-Json).xx | ForEach-Object { [string]$_.articleId }) -join ','
  $tierIds = @(([IO.File]::ReadAllText($tierOutPath, [Text.Encoding]::UTF8) | ConvertFrom-Json).xx | ForEach-Object { [string]$_.articleId }) -join ','
  $crowdIds = @(([IO.File]::ReadAllText($crowdOutPath, [Text.Encoding]::UTF8) | ConvertFrom-Json).xx | ForEach-Object { [string]$_.articleId }) -join ','
  $tierMetrics = [IO.File]::ReadAllText($tierMetricsPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $crowdMetrics = [IO.File]::ReadAllText($crowdMetricsPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $tierWriter = @($tierRequests | Where-Object { $_.model -eq 'stand-in/model' })
  Assert-Harness 'both runs exit cleanly, with the same stories as ever' ($tierExit -eq 0 -and $crowdExit -eq 0 -and $tierIds -eq $plainIds -and $crowdIds -eq $plainIds) "exits $tierExit and $crowdExit; $tierIds | $crowdIds | $plainIds"
  Assert-Harness 'without the setting nothing asks for a tier' (@($mainRequests | Where-Object { $_.tier }).Count -eq 0)
  Assert-Harness 'every call of the writer after its first goes there' ($tierWriter.Count -gt 2 -and -not $tierWriter[0].tier -and @($tierWriter | Select-Object -Skip 1 | Where-Object { $_.tier -ne 'flex' }).Count -eq 0) "$(@($tierWriter | ForEach-Object { $_.tier }) -join ',')"
  Assert-Harness 'only the writer''s: rewrites and the editor stay where they are' (@($tierRequests | Where-Object { $_.tier -and $_.model -ne 'stand-in/model' }).Count -eq 0)
  Assert-Harness 'the run says how many' ([int]$tierMetrics.tierCalls -eq $tierWriter.Count - 1 -and [int]$tierMetrics.tierErrors -eq 0) "$($tierMetrics.tierCalls) of $($tierWriter.Count)"
  Assert-Harness 'a tier with no room is asked five times, then left alone' (@($crowdRequests | Where-Object { $_.tier }).Count -eq 5 -and [int]$crowdMetrics.tierErrors -eq 5 -and [int]$crowdMetrics.tierCalls -eq 0) "$(@($crowdRequests | Where-Object { $_.tier }).Count)"
  Write-Host '[harness] instructions Claude has just read are marked for the cheaper price' -ForegroundColor Cyan
  $markStories = @(([IO.File]::ReadAllText($markOutPath, [Text.Encoding]::UTF8) | ConvertFrom-Json).xx)
  $noMarkStories = @(([IO.File]::ReadAllText($noMarkOutPath, [Text.Encoding]::UTF8) | ConvertFrom-Json).xx)
  $markMetrics = [IO.File]::ReadAllText($markMetricsPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $noMarkMetrics = [IO.File]::ReadAllText($noMarkMetricsPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $claude = @($markRequests | Where-Object { $_.model -like 'anthropic/*' })
  Assert-Harness 'both runs exit cleanly' ($markExit -eq 0 -and $noMarkExit -eq 0) "exits $markExit and $noMarkExit"
  # The front-page calls have a one-line instruction, too short to be worth a mark.
  Assert-Harness 'every long instruction to Claude is marked' ($claude.Count -gt 0 -and @($claude | Where-Object { $_.systemChars -gt 2000 -and -not $_.marked }).Count -eq 0 -and @($claude | Where-Object { $_.marked }).Count -gt 0) "$($claude.Count) calls"
  Assert-Harness 'the writer''s own model is never marked' (@($markRequests | Where-Object { $_.model -notlike 'anthropic/*' -and $_.marked }).Count -eq 0)
  Assert-Harness 'the run reports the words read at the cheaper price' ([int]$markMetrics.cachedPromptTokens -eq 40 * @($claude | Where-Object { $_.marked }).Count) "$($markMetrics.cachedPromptTokens)"
  Assert-Harness 'a route that refuses the mark is asked once, then never again' (@($noMarkRequests | Where-Object { $_.marked }).Count -eq 1) "$(@($noMarkRequests | Where-Object { $_.marked }).Count) marked calls"
  Assert-Harness 'and loses no story and no grade' ($noMarkStories.Count -eq $markStories.Count -and [int]$noMarkMetrics.editorErrors -eq [int]$markMetrics.editorErrors) "$($noMarkStories.Count) stories against $($markStories.Count), $($noMarkMetrics.editorErrors) errors against $($markMetrics.editorErrors)"
  $out = [IO.File]::ReadAllText($outPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $stories = @($out.xx)
  $metrics = [IO.File]::ReadAllText($metricsPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $byId = @{}
  foreach ($s in $stories) { $byId[[string]$s.articleId] = $s }
  $text = { param($s) ((@([string]$s.headline, [string]$s.dek) + @($s.paragraphs) + @([string]$s.why)) -join ' ') }

  Assert-Harness 'six stories published from seven assignments' ($stories.Count -eq 6) "got $($stories.Count)"
  Assert-Harness 'the off-country story is dropped' (-not $byId.ContainsKey('lisbon') -and $metrics.offCountryDropped -eq 1)
  $order = @($stories | ForEach-Object { [string]$_.articleId })
  $scores = @($stories | ForEach-Object { [double]$_.selectionScore })
  $sortedDown = $true
  for ($k = 1; $k -lt $scores.Count; $k++) { if ($scores[$k] -gt $scores[$k - 1]) { $sortedDown = $false } }
  Assert-Harness 'reach orders the country: the outbreak leads, the council budget comes last, missing reach counts as 3' `
    ($order[0] -eq 'cholera' -and $order[-1] -eq 'budget' -and $sortedDown -and [int]$byId['cholera'].reach -eq 5 -and [int]$byId['port'].reach -eq 3 -and [double]$byId['budget'].selectionScore -lt [double]$byId['port'].selectionScore) `
    ("order {0}; scores {1}" -f ($order -join ','), ($scores -join ','))
  # 11 Nov 2026: alone, 181 of 239 stories scored reach 3. One side-by-side call orders
  # the column, and the column's scores follow that order.
  $rankCalls = @($mainRequests | Where-Object { $_.rank })
  Assert-Harness 'the editor ranks the country side by side and the column follows that order' `
    (($order -join ',') -eq 'cholera,fert,amb,tele,port,budget' -and $sortedDown -and $rankCalls.Count -eq 1 -and [int]$metrics.countriesRanked -eq 1 -and [int]$metrics.countriesReorderedByRanking -eq 1 -and [int]$byId['cholera'].countryRank -eq 1) `
    ("order {0}; rank calls {1}; ranked {2} reordered {3}" -f ($order -join ','), $rankCalls.Count, $metrics.countriesRanked, $metrics.countriesReorderedByRanking)
  Assert-Harness 'a clean draft costs one call and is published as written' ($byId.ContainsKey('port') -and (& $text $byId['port']) -match '400,000 containers')
  $fert = $byId['fert']
  Assert-Harness 'a style rewrite removes the stock phrases' ($fert -and (& $text $fert) -notmatch 'crucial|underscores|broader strategy')
  Assert-Harness 'the rewritten why line no longer hedges' ($fert -and [string]$fert.why -notmatch '\b(may|might|could)\b')
  $rewritePrompt = @($log.prompts | Where-Object { $_ -match 'REPAIR: Your previous draft' -and $_ -match 'Ministry signs fertiliser deal' }) | Select-Object -First 1
  Assert-Harness 'the rewrite request names the phrases and carries the previous draft' ($rewritePrompt -and $rewritePrompt -match 'crucial' -and $rewritePrompt -match 'Previous draft:' -and $rewritePrompt -match '"item":1')
  Assert-Harness 'a stubborn stock phrase is kept after one rewrite, not dropped' ($byId.ContainsKey('budget') -and (& $text $byId['budget']) -match 'pivotal')
  Assert-Harness 'a hedged investor reason is capped at 20' ($byId['tele'] -and [int]$byId['tele'].lenses.investors.score -le 20) "score $($byId['tele'].lenses.investors.score)"
  Assert-Harness 'a direct investor reason keeps its score' ([int]$byId['port'].lenses.investors.score -eq 70)
  $amb = $byId['amb']
  Assert-Harness 'when the rewrite invents a figure, the fact-checked draft is published' ($amb -and (& $text $amb) -notmatch '9,999' -and (& $text $amb) -match '12 much-needed ambulances')
  Assert-Harness 'local money carries its dollar value, worked out after the fact checks' ((& $text $amb) -match 'CFA60 million \(about \$100,000\)' -and $metrics.dollarValuesAdded -eq 1) ("valued {0}: {1}" -f $metrics.dollarValuesAdded, (& $text $amb))
  $cholera = $byId['cholera']
  Assert-Harness 'a month the source never gives is sent back, and the repaired story is published' ($cholera -and (& $text $cholera) -notmatch 'March' -and (& $text $cholera) -match 'November 3')
  $datePrompt = @($log.prompts | Where-Object { $_ -match 'REPAIR: The previous draft named dates' -and $_ -match 'Colera ja matou' }) | Select-Object -First 1
  Assert-Harness 'the date repair names the unsupported date' ($datePrompt -and $datePrompt -match 'March 11, 2026')
  Assert-Harness 'call budget: one per story plus one rewrite or repair each' ($metrics.apiCalls -eq 12) "apiCalls $($metrics.apiCalls)"
  Assert-Harness 'metrics count the paths' ($metrics.styleRewrites -eq 3 -and $metrics.styleFixedByRewrite -eq 1 -and $metrics.styleKeptWithNotes -eq 2 -and $metrics.lensScoresCappedAsSpeculative -ge 1) ("rewrites {0} fixed {1} kept {2} capped {3}" -f $metrics.styleRewrites, $metrics.styleFixedByRewrite, $metrics.styleKeptWithNotes, $metrics.lensScoresCappedAsSpeculative)
  # The scripted drafts paraphrase and date their facts, so a check that misfired on them
  # would cost every story on the desk a rewrite.
  Assert-Harness 'paraphrased, dated drafts are not sent back for copying or relative time' ($metrics.draftsCopyingSource -eq 0 -and $metrics.draftsWithRelativeTime -eq 0) ("copying {0} relative {1}" -f $metrics.draftsCopyingSource, $metrics.draftsWithRelativeTime)
  # 12 Nov 2026: twelve stories told the reader about "the packet", and Kenya's lead ran
  # a headline about one event over a dek about another.
  Assert-Harness 'the desk''s working words are taken out of the story and the lens reasons' ((& $text $byId['budget']) -notmatch 'packet' -and [string]@($byId['budget'].paragraphs)[-1] -match 'start in January\.$' -and [string]$byId['port'].lenses.investors.why -match '^The report names' -and [int]$metrics.deskLanguageRemoved -ge 1) ("budget: {0} | lens: {1} | removed {2}" -f @($byId['budget'].paragraphs)[-1], $byId['port'].lenses.investors.why, $metrics.deskLanguageRemoved)
  $dekCalls = @($mainRequests | Where-Object { $_.dek })
  Assert-Harness 'a dek the editor reads as another event is written again from the story' ([string]$byId['budget'].dek -match '^Opposition councillors voted against the plan' -and $dekCalls.Count -eq 1 -and [int]$metrics.deksRepaired -eq 1 -and [string]$byId['port'].dek -match '^Shipping lines start') ("dek: {0}; calls {1}; repaired {2}" -f $byId['budget'].dek, $dekCalls.Count, $metrics.deksRepaired)

  Write-Host '[harness] style rewrites go to the rewrite model' -ForegroundColor Cyan
  $styleCalls = @($mainRequests | Where-Object { $_.style })
  $firstDrafts = @($mainRequests | Where-Object { -not $_.repair -and -not $_.rank -and -not $_.dek })
  $dateCalls = @($mainRequests | Where-Object { $_.dateRepair })
  Assert-Harness 'every style rewrite is sent to the rewrite model' ($styleCalls.Count -eq 3 -and @($styleCalls | Where-Object { $_.model -ne 'stand-in/rewriter' }).Count -eq 0) (($styleCalls | ForEach-Object { $_.model }) -join ', ')
  Assert-Harness 'a rewrite sends no temperature and no schema limits' (@($styleCalls | Where-Object { $_.temperature -or $_.limits }).Count -eq 0)
  # Haiku 5.5 thinks by default and the thinking is billed against max_tokens: on
  # 10 Nov 2026 that left every one of 193 rewrites empty.
  Assert-Harness 'a rewrite turns the model''s reasoning off and leaves room for the story' (@($styleCalls | Where-Object { -not $_.reasoningOff -or $_.maxTokens -lt 2400 }).Count -eq 0) (($styleCalls | ForEach-Object { "{0}/{1}" -f $_.reasoningOff, $_.maxTokens }) -join ', ')
  Assert-Harness 'first drafts send no reasoning setting' (@($firstDrafts | Where-Object { $_.reasoningOff }).Count -eq 0)
  Assert-Harness 'first drafts stay on the writer model, with temperature and limits' ($firstDrafts.Count -eq 7 -and @($firstDrafts | Where-Object { $_.model -ne 'stand-in/model' -or -not $_.temperature -or -not $_.limits }).Count -eq 0) (($firstDrafts | ForEach-Object { $_.model }) -join ', ')
  Assert-Harness 'a date repair of a first draft stays on the writer model' ($dateCalls.Count -ge 1 -and @($dateCalls | Where-Object { $_.model -ne 'stand-in/model' }).Count -eq 0)
  # Four: three style rewrites, and the fact repair of the one that invented a figure,
  # which the rewrite model is also asked to fix.
  Assert-Harness 'metrics name the rewrite model and count its calls' ($metrics.rewriteModel -eq 'stand-in/rewriter' -and $metrics.rewriteCalls -eq 4 -and @($mainRequests | Where-Object { $_.model -eq "stand-in/rewriter" -and -not $_.rank -and -not $_.dek }).Count -eq 4 -and $metrics.rewriteRouteErrors -eq 0) ("model {0} calls {1} errors {2}" -f $metrics.rewriteModel, $metrics.rewriteCalls, $metrics.rewriteRouteErrors)

  Write-Host '[harness] a rewrite model that refuses the call' -ForegroundColor Cyan
  $script:logPath = $refuseLogPath
  if ($refuseExit -ne 0) { Get-Content $refuseLogPath | Select-Object -Last 30 | ForEach-Object { Write-Host "    $_" } }
  Assert-Harness 'writer exits cleanly' ($refuseExit -eq 0) "exit $refuseExit"
  $refused = @(([IO.File]::ReadAllText($refuseOutPath, [Text.Encoding]::UTF8) | ConvertFrom-Json).xx)
  $refusedMetrics = [IO.File]::ReadAllText($refuseMetricsPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $refusedCalls = @($refuseRequests | Where-Object { $_.model -eq 'stand-in/refuser' })
  Assert-Harness 'the refusing model is asked once, then left for the run' ($refusedCalls.Count -eq 1 -and $refusedMetrics.rewriteRouteErrors -eq 1 -and $refusedMetrics.rewriteCalls -eq 0) ("asked {0} errors {1} calls {2}" -f $refusedCalls.Count, $refusedMetrics.rewriteRouteErrors, $refusedMetrics.rewriteCalls)
  Assert-Harness 'its rewrites go to the writer model, with the writer settings' (@($refuseRequests | Where-Object { $_.style -and $_.model -eq 'stand-in/model' -and $_.temperature }).Count -eq 3)
  Assert-Harness 'the same six stories are published' ($refused.Count -eq 6 -and $refusedMetrics.styleRewrites -eq 3 -and $refusedMetrics.apiCalls -eq $metrics.apiCalls) ("stories {0} rewrites {1} calls {2}" -f $refused.Count, $refusedMetrics.styleRewrites, $refusedMetrics.apiCalls)

  Write-Host '[harness] a rewrite model that answers with nothing' -ForegroundColor Cyan
  $script:logPath = $silentLogPath
  if ($silentExit -ne 0) { Get-Content $silentLogPath | Select-Object -Last 30 | ForEach-Object { Write-Host "    $_" } }
  Assert-Harness 'writer exits cleanly' ($silentExit -eq 0) "exit $silentExit"
  $quiet = @(([IO.File]::ReadAllText($silentOutPath, [Text.Encoding]::UTF8) | ConvertFrom-Json).xx)
  $quietMetrics = [IO.File]::ReadAllText($silentMetricsPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $quietCalls = @($silentRequests | Where-Object { $_.model -eq 'stand-in/silent' })
  Assert-Harness 'the silent model is asked three times, then left for the run' ($quietCalls.Count -eq 3 -and $quietMetrics.rewriteEmptyAnswers -eq 3 -and $quietMetrics.rewriteCalls -eq 0) ("asked {0} empty {1} calls {2}" -f $quietCalls.Count, $quietMetrics.rewriteEmptyAnswers, $quietMetrics.rewriteCalls)
  Assert-Harness 'an empty answer is not asked for twice' (@($silentRequests | Where-Object { $_.style -and $_.model -eq 'stand-in/model' }).Count -eq 3)
  Assert-Harness 'the log says the answer was empty, and why' ((Get-Content $silentLogPath -Raw) -match 'answered with no content \(finish_reason=length, 1400 completion tokens')
  Assert-Harness 'the same six stories are published, rewrites and all' ($quiet.Count -eq 6 -and $quietMetrics.styleRewrites -eq 3 -and $quietMetrics.styleFixedByRewrite -eq $metrics.styleFixedByRewrite -and $quietMetrics.apiCalls -eq $metrics.apiCalls) ("stories {0} rewrites {1} fixed {2} calls {3}" -f $quiet.Count, $quietMetrics.styleRewrites, $quietMetrics.styleFixedByRewrite, $quietMetrics.apiCalls)

  Write-Host '[harness] the standards editor' -ForegroundColor Cyan
  $script:logPath = $editorLogPath
  if ($editorExit -ne 0) { Get-Content $editorLogPath | Select-Object -Last 30 | ForEach-Object { Write-Host "    $_" } }
  Assert-Harness 'writer exits cleanly' ($editorExit -eq 0) "exit $editorExit"
  $edited = @(([IO.File]::ReadAllText($editorOutPath, [Text.Encoding]::UTF8) | ConvertFrom-Json).xx)
  $edMetrics = [IO.File]::ReadAllText($editorMetricsPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $edById = @{}
  foreach ($s in $edited) { $key = ($items | Where-Object { $s.headline -and ([string]$s.sources[0].url) -eq $_.url } | Select-Object -First 1).itemId; if ($key) { $edById[$key] = $s } }
  $edCalls = @($editorRequests | Where-Object { $_.model -eq 'stand-in/editor' })
  Assert-Harness 'the editor reads every story that passed the checks, and both rewrites' ($edCalls.Count -eq 7 -and [int]$edMetrics.editorCalls -eq 7) ("asked {0}, metrics {1}" -f $edCalls.Count, $edMetrics.editorCalls)
  Assert-Harness 'the editor is asked with reasoning off and no temperature' (@($edCalls | Where-Object { -not $_.reasoningOff -or $_.temperature }).Count -eq 0)
  Assert-Harness 'soft news is dropped when the country has other copy' (-not $edById.ContainsKey('budget') -and [int]$edMetrics.editorDropped -eq 1 -and $edited.Count -eq 4) ("stories {0}, dropped {1}" -f $edited.Count, $edMetrics.editorDropped)
  Assert-Harness 'weak context is sent back and the better rewrite is published' ($edById['tele'] -and [string]$edById['tele'].why -match 'served by 300 new masts') ([string]$edById['tele'].why)
  $edRepair = @($editorPrompts | Where-Object { $_ -match 'REPAIR: The standards editor' })
  Assert-Harness 'the editor''s rewrite goes to the rewrite model with the fixes and the draft' ($edRepair.Count -eq 2 -and ($edRepair -join ' ') -match '300 masts the packet names' -and ($edRepair -join ' ') -match 'Previous draft:' -and @($editorRequests | Where-Object { $_.repair -and $_.model -eq 'stand-in/rewriter' -and -not $_.style -and -not $_.dateRepair }).Count -ge 2) ("repairs {0}" -f $edRepair.Count)
  Assert-Harness 'an editor''s rewrite that invents a figure is refused; the checked story runs' ($edById['amb'] -and (& $text $edById['amb']) -notmatch '9,999')
  Assert-Harness 'an editor that answers with prose leaves the story as the checks passed it' ($edById['cholera'] -and [int]$edMetrics.editorErrors -eq 1)
  Assert-Harness 'metrics count the editor''s work' ([int]$edMetrics.editorRevised -eq 2 -and [int]$edMetrics.editorRewritesKept -eq 1 -and $edMetrics.editorModel -eq 'stand-in/editor' -and [int]$edMetrics.editorGradesFirst.stories -eq 5 -and [int]$edMetrics.editorGradesFinal.stories -eq 3) ("revised {0} kept {1} first {2} final {3}" -f $edMetrics.editorRevised, $edMetrics.editorRewritesKept, $edMetrics.editorGradesFirst.stories, $edMetrics.editorGradesFinal.stories)
  Assert-Harness 'a why line the editor failed is replaced by its own' ([string]$edById['port'].why -match '^Truck drivers at Port Nova already wait in shorter queues') ((Get-Content $editorLogPath | Where-Object { $_ -match 'xx#0: why line' }) -join ' ')
  Assert-Harness 'an editor''s why line with a figure the source does not have is refused' ($edById['amb'] -and [string]$edById['amb'].why -notmatch '45' -and (Get-Content $editorLogPath -Raw) -match 'not used \(unsupported number') ([string]$edById['amb'].why)
  Assert-Harness 'the editor''s why lines and its own cost are counted' ([int]$edMetrics.editorWhyOffered -eq 2 -and [int]$edMetrics.editorWhyUsed -eq 1 -and @($edMetrics.editorWhyGrades).Count -eq 5 -and [int]$edMetrics.editorWhyGrades[0] -eq 1 -and [int]$edMetrics.editorWhyGrades[1] -eq 1) ("offered {0} used {1} grades {2}" -f $edMetrics.editorWhyOffered, $edMetrics.editorWhyUsed, ($edMetrics.editorWhyGrades -join '/'))
  Assert-Harness 'the editor''s clearer headline is printed, without its full stop' ([string]$edById['port'].headline -ceq 'Fixtureland opens a port berth for 400,000 containers a year') ((Get-Content $editorLogPath | Where-Object { $_ -match 'xx#0: headline' }) -join ' ')
  Assert-Harness 'a headline that loses the figure is refused' ([string]$edById['amb'].headline -match '12 ambulances' -and (Get-Content $editorLogPath -Raw) -match 'not used \(loses the figure 12\)' -and [int]$edMetrics.editorHeadOffered -eq 2 -and [int]$edMetrics.editorHeadUsed -eq 1) ("{0}; offered {1}, used {2}" -f [string]$edById['amb'].headline, $edMetrics.editorHeadOffered, $edMetrics.editorHeadUsed)
  Assert-Harness 'soft news stays out of a page that has four other stories' (-not $edById.ContainsKey('fert') -and [int]$edMetrics.editorHeldSoft -eq 1 -and [int]$edMetrics.editorHeldSoftUsed -eq 0 -and (Get-Content $editorLogPath -Raw) -match 'left out as soft news, the page has 4') ("held {0} used {1}" -f $edMetrics.editorHeldSoft, $edMetrics.editorHeldSoftUsed)
  Assert-Harness 'the final grades are higher than the first' ([double]$edMetrics.editorGradesFinal.context -gt [double]$edMetrics.editorGradesFirst.context) ("context {0} -> {1}" -f $edMetrics.editorGradesFirst.context, $edMetrics.editorGradesFinal.context)
  Assert-Harness 'the editor run spends nothing on the writer that the plain run did not, beyond the two rewrites' ([int]$edMetrics.apiCalls -le [int]$metrics.apiCalls + 2) ("calls {0} against {1}" -f $edMetrics.apiCalls, $metrics.apiCalls)

  # 29 Dec 2026: "IMF releases $27.6 million to Gambia" had run on the 20th and the 24th.
  Write-Host '[harness] a story the paper has told already' -ForegroundColor Cyan
  $script:logPath = $toldLogPath
  if ($toldExit -ne 0) { Get-Content $toldLogPath | Select-Object -Last 30 | ForEach-Object { Write-Host "    $_" } }
  Assert-Harness 'writer exits cleanly' ($toldExit -eq 0) "exit $toldExit"
  $toldIds = @(([IO.File]::ReadAllText($toldOutPath, [Text.Encoding]::UTF8) | ConvertFrom-Json).xx | ForEach-Object { [string]$_.articleId })
  $toldMetrics = [IO.File]::ReadAllText($toldMetricsPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  Assert-Harness 'the repeat leaves the page, and the log says when it first ran' ($toldIds -notcontains 'tele' -and [int]$toldMetrics.editorToldBefore -eq 1 -and (Get-Content $toldLogPath -Raw) -match 'dropped, told already on 2026-10-15') ("ids {0}, told {1}" -f ($toldIds -join ','), $toldMetrics.editorToldBefore)
  Assert-Harness 'the editor''s word alone does not drop a story' ($toldIds -contains 'amb' -and $toldIds -contains 'port' -and (Get-Content $toldLogPath -Raw) -match 'no earlier report is close enough') ($toldIds -join ',')

  # 9 Dec 2026: Comoros ran two stories on one airport row.
  Write-Host '[harness] two stories on one event' -ForegroundColor Cyan
  $script:logPath = $dupLogPath
  if ($dupExit -ne 0) { Get-Content $dupLogPath | Select-Object -Last 30 | ForEach-Object { Write-Host "    $_" } }
  Assert-Harness 'writer exits cleanly' ($dupExit -eq 0) "exit $dupExit"
  $dupStories = @(([IO.File]::ReadAllText($dupOutPath, [Text.Encoding]::UTF8) | ConvertFrom-Json).xx)
  $dupMetrics = [IO.File]::ReadAllText($dupMetricsPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $dupIds = @($dupStories | ForEach-Object { [string]$_.articleId })
  Assert-Harness 'the story the ranking reads as a repeat leaves the column; the rest keep their order' (($dupIds -join ',') -eq 'cholera,fert,tele,port,budget' -and [int]$dupMetrics.sameEventDropped -eq 1 -and [int]$dupMetrics.storiesWritten -eq 5 -and (Get-Content $dupLogPath -Raw) -match 'same event as another story') ("order {0}; dropped {1}; written {2}" -f ($dupIds -join ','), $dupMetrics.sameEventDropped, $dupMetrics.storiesWritten)
  $dupScores = @($dupStories | ForEach-Object { [double]$_.selectionScore })
  $dupDown = $true
  for ($k = 1; $k -lt $dupScores.Count; $k++) { if ($dupScores[$k] -ge $dupScores[$k - 1]) { $dupDown = $false } }
  Assert-Harness 'the column''s scores still fall in its order' ($dupDown -and [int]$dupStories[2].countryRank -eq 3) ($dupScores -join ',')
  Assert-Harness 'the plain run dropped nothing as a repeat' ([int]$metrics.sameEventDropped -eq 0)

  # 15 Dec 2026: a lead assignment with a long packet may run 4 or 5 paragraphs.
  Write-Host '[harness] deeper stories from long packets' -ForegroundColor Cyan
  $script:logPath = $deepLogPath
  if ($deepExit -ne 0) { Get-Content $deepLogPath | Select-Object -Last 30 | ForEach-Object { Write-Host "    $_" } }
  Assert-Harness 'writer exits cleanly' ($deepExit -eq 0) "exit $deepExit"
  $deepStories = @(([IO.File]::ReadAllText($deepOutPath, [Text.Encoding]::UTF8) | ConvertFrom-Json).xx)
  $deepMetrics = [IO.File]::ReadAllText($deepMetricsPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $deepFirst = @($deepRequests | Where-Object { $_.deep -and -not $_.mid -and -not $_.repair })
  $midFirst = @($deepRequests | Where-Object { $_.mid -and -not $_.repair })
  Assert-Harness 'every later assignment with a long packet is offered the middle form' ($midFirst.Count -ge 3 -and [int]$deepMetrics.midAssigned -eq $midFirst.Count -and @($midFirst | Where-Object { $_.maxTokens -ne 1900 }).Count -eq 0) ("first drafts {0}, metric {1}, tokens {2}" -f $midFirst.Count, $deepMetrics.midAssigned, (($midFirst | ForEach-Object { $_.maxTokens }) -join ','))
  Assert-Harness 'only the first two assignments are offered the deeper form' ($deepFirst.Count -eq 2 -and [int]$deepMetrics.deepAssigned -eq 2) ("first drafts {0}, metric {1}" -f $deepFirst.Count, $deepMetrics.deepAssigned)
  Assert-Harness 'a deep first draft gets 800 more output tokens' (@($deepFirst | Where-Object { $_.maxTokens -ne 2200 }).Count -eq 0) (($deepFirst | ForEach-Object { $_.maxTokens }) -join ',')
  $deepPort = @($deepPrompts | Where-Object { $_ -match 'LENGTH FOR THIS ASSIGNMENT' -and $_ -match 'ASSIGNED - Port opens new berth' }).Count
  $portDeep = @($deepStories | Where-Object { [string]$_.articleId -eq 'port' }) | Select-Object -First 1
  Assert-Harness 'a four-paragraph story written to the deeper form is published' ($deepPort -ge 1 -and $portDeep -and @($portDeep.paragraphs).Count -eq 4) ("port prompts {0}, paragraphs {1}" -f $deepPort, @($portDeep.paragraphs).Count)
  Assert-Harness 'a summary line too long for the page is written again whole, not cut' ([string]$portDeep.dek -match '^Shipping lines start using the berth next month, and truck drivers say queues at the gate are already shorter\.$' -and [int]$deepMetrics.deksTooLong -ge 1) ("dek: {0}; too long {1}" -f $portDeep.dek, $deepMetrics.deksTooLong)
  Assert-Harness 'the deep run still publishes every other story' ($deepStories.Count -eq 5) "got $($deepStories.Count)"
  Assert-Harness 'a gift to a hospital is held with no editor to grade it' (@($deepStories | Where-Object { [string]$_.articleId -eq 'amb' }).Count -eq 0 -and [int]$deepMetrics.editorHeldSoft -eq 1 -and (Get-Content $deepLogPath -Raw) -match 'held as soft news \(gift\)' -and (Get-Content $deepLogPath -Raw) -match 'left out as soft news, the page has 5') ((Get-Content $deepLogPath | Where-Object { $_ -match 'soft news' }) -join ' ')
  Assert-Harness 'the plain run offers no deeper form to short packets' (@($mainRequests | Where-Object { $_.deep }).Count -eq 0 -and [int]$metrics.deepAssigned -eq 0 -and [int]$metrics.midAssigned -eq 0)

  # 24 Dec 2026: two runs in one morning wrote 42 and 45 countries and published none.
  Write-Host '[harness] an API that stops answering part-way' -ForegroundColor Cyan
  $script:logPath = $stopLogPath
  Assert-Harness 'writer exits cleanly' ($stopExit -eq 0) "exit $stopExit"
  $stopOut = [IO.File]::ReadAllText($stopOutPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $stopMetrics = [IO.File]::ReadAllText($stopMetricsPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
  Assert-Harness 'the finished country is published and the unfinished one is left out' (@($stopOut.xx).Count -eq 2 -and -not $stopOut.PSObject.Properties['yy']) ("xx {0}" -f @($stopOut.xx).Count)
  Assert-Harness 'the metrics and the log say the run was stopped' ([bool]$stopMetrics.stoppedEarly -and [int]$stopMetrics.countriesWritten -eq 1 -and -not [bool]$metrics.stoppedEarly -and (Get-Content $stopLogPath -Raw) -match 'publishing the 1 of 2 countries')
  $script:logPath = $shortLogPath
  Assert-Harness 'with too few countries finished the run fails and writes no edition' ($shortExit -eq 1 -and -not (Test-Path $shortOutPath)) "exit $shortExit"
  $shortCache = if (Test-Path $shortCachePath) { [IO.File]::ReadAllText($shortCachePath, [Text.Encoding]::UTF8) | ConvertFrom-Json } else { $null }
  Assert-Harness 'its finished stories are in the cache for the next attempt' ($shortCache -and @($shortCache.entries.PSObject.Properties).Count -eq 2) ("entries {0}" -f $(if ($shortCache) { @($shortCache.entries.PSObject.Properties).Count } else { 'none' }))
  Write-Host "[harness] OK - $passed checks"
} finally {
  Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
exit 0
