#Requires -Version 5.1
<#
.SYNOPSIS
  Checks that the language editions survive a spent, busy or refusing model
  (translate-briefs.ps1).
.DESCRIPTION
  No network and no key: the calls to the models are played by a function here. The case is
  24 Dec 2026, when the one free model was used up and 25 countries had no story in French.
#>
$ErrorActionPreference = 'Stop'
$failed = 0; $checks = 0
function Test-That([string]$What, [bool]$Ok) { $script:checks++; if (-not $Ok) { $script:failed++; Write-Host "FAIL $What" -ForegroundColor Red } }
$dir = Join-Path ([IO.Path]::GetTempPath()) ('asj-translate-test-' + [guid]::NewGuid().ToString('N'))
[void](New-Item -ItemType Directory -Path $dir)
$utf8 = New-Object Text.UTF8Encoding($false)
$keep = @{ g = $env:GEMINI_API_KEY; o = $env:OPENROUTER_API_KEY; m = $env:ASJ_TRANSLATE_MODEL; t = $env:TEMP; d = $env:TMPDIR }
$env:TEMP = $dir; $env:TMP = $dir; $env:TMPDIR = $dir   # the list of spent models goes here

# Three countries, three stories each.
$by = [ordered]@{}
foreach ($c in 'ke', 'sn', 'zw') {
  $by[$c] = @(1..3 | ForEach-Object { [ordered]@{ articleId = "$c$_"; headline = "Court orders $($_)50 farms to close"; dek = "The order starts in 2027."; why = 'The farms employ people in the three villages.'; paragraphs = @("The court ordered $($_)50 farms to close.", 'They have 30 days.'); selectionScore = 50 - $_; countryRank = $_; published = '2026-12-24T05:00:00Z' } })
}
$state = Join-Path $dir 'state.json'
[IO.File]::WriteAllText($state, (@{ byCountry = $by } | ConvertTo-Json -Depth 8), $utf8)

class FakeHttp : Exception { $Response; FakeHttp([string]$m, [int]$code) : base($m) { $this.Response = [pscustomobject]@{ StatusCode = $code } } }
function Stop-Call([int]$Code, [string]$Say) {
  $r = New-Object Management.Automation.ErrorRecord ([FakeHttp]::new("HTTP $Code", $Code)), 'fake', 'InvalidOperation', $null
  $r.ErrorDetails = New-Object Management.Automation.ErrorDetails $Say
  throw $r
}
$global:asked = New-Object System.Collections.Generic.List[string]
$global:order = New-Object System.Collections.Generic.List[string]
$global:play = @{}
$global:notes = New-Object System.Collections.Generic.List[string]
$global:slept = 0
function global:Start-Sleep { param([double]$Seconds, [int]$Milliseconds) $global:slept += $Seconds }
function global:Invoke-WebRequest {
  param($Uri, $Method, $Headers, $ContentType, $Body, $TimeoutSec, [switch]$UseBasicParsing)
  $q = [Text.Encoding]::UTF8.GetString($Body) | ConvertFrom-Json
  $global:asked.Add([string]$q.model)
  $act = if ($global:play.ContainsKey([string]$q.model)) { $global:play[[string]$q.model] } else { 'good' }
  switch ($act) {
    'spent' { Stop-Call 429 'Quota exceeded, limit: 500, description: Generate content requests per day limit exceeded on Free Tier' }
    'fast' { $global:play[[string]$q.model] = 'good'; Stop-Call 429 'requests per minute limit exceeded on Free Tier. Please retry in 0.2s.' }
    'busy' { Stop-Call 503 'This model is currently experiencing high demand.' }
    'gone' { Stop-Call 404 'model not found' }
  }
  $in = (([string]$q.messages[1].content) -replace '^[^\n]*\n', '' | ConvertFrom-Json).stories
  $fr = { param($t) ([string]$t) -replace '[A-Za-z]+', 'mot' }
  $out = @($in | ForEach-Object {
      $global:order.Add([string]$_.id)
      $h = & $fr $_.headline
      if ($_.note) { $global:notes.Add([string]$_.note) }
      if ($act -eq 'drops') { $h = 'mot mot' }   # loses the headline's figure
      if ($act -eq 'bare') { $h = 'mot $ mot' }   # and leaves its sign behind
      if ($act -eq 'listens' -and $_.note -notmatch 'headline left out the figure \d50') { $h = 'mot mot' }
      if ($act -eq 'junk') { $h = $h + [char]0x92 }   # an apostrophe that arrived as a control character
      $w = & $fr $_.why
      if ($act -eq 'english' -and $_.id -like '*1') { $w = [string]$_.why }   # sends the line back as it came
      [ordered]@{ id = $_.id; headline = $h; dek = (& $fr $_.dek); why = $w; paragraphs = @($_.paragraphs | ForEach-Object { & $fr $_ }) }
    })
  return [pscustomobject]@{ RawContentStream = $null; Content = (@{ choices = @(@{ message = @{ content = (@{ stories = $out } | ConvertTo-Json -Depth 6) } }) } | ConvertTo-Json -Depth 8) }
}
function Start-Case([hashtable]$Play, [string]$Lang = 'fr', [string]$OpenRouter = '') {
  $global:notes.Clear()
  $global:play = $Play; $global:asked.Clear(); $global:order.Clear(); $global:slept = 0
  $env:GEMINI_API_KEY = 'test'; $env:OPENROUTER_API_KEY = $OpenRouter; $env:ASJ_TRANSLATE_MODEL = ''
  Get-ChildItem $dir -Filter 'asj-translate-*' | Remove-Item -Force -Confirm:$false
  $out = Join-Path $dir "out-$([guid]::NewGuid().ToString('N')).json"
  & (Join-Path $PSScriptRoot 'translate-briefs.ps1') -Lang $Lang -StateFile $state -OutFile $out -Batch 3 -PauseMs 0 6> $null | Out-Null
  $done = [IO.File]::ReadAllText($out, $utf8) | ConvertFrom-Json
  return @($done.stories.PSObject.Properties | ForEach-Object { $_.Value })
}
# PowerShell cannot read a file with both "Yesterday" and "yesterday" in it, and then no
# language would be built at all.
foreach ($f in Get-ChildItem (Join-Path (Split-Path $PSScriptRoot -Parent) 'data/i18n') -Filter '*.json') {
  $words = $null; try { $words = [IO.File]::ReadAllText($f.FullName, $utf8) | ConvertFrom-Json } catch {}
  Test-That "$($f.Name) can be read" ($null -ne $words -and [bool]$words.app)
}
# Figures as the checks read them. (A function of the script itself, read out of its file.)
$code = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'translate-briefs.ps1'))
. ([scriptblock]::Create([regex]::Match($code, '(?s)\nfunction Get-Numbers\(.*?\n\}').Value))
$nb = [string][char]0xA0
foreach ($t in @('5.5% by Q4 2027', '55 4 2027'), @("1${nb}234,5 and 1 234 567", '12345 1234567'), @('1,234.5', '12345'), @('in 2026 150 farms', '2026 150'), @('call 0800 220 000', '0800 220000'), @('2-1', '2 1')) {
  Test-That "the figures in '$($t[0])'" (((Get-Numbers $t[0]) | Sort-Object) -join ' ' -ceq (($t[1] -split ' ' | Sort-Object) -join ' '))
}
try {
  $r = Start-Case @{}
  Test-That 'a good day: all nine stories' ($r.Count -eq 9)
  Test-That 'every country''s first story goes before any second one' ((@($global:order)[0..2] | Sort-Object) -join ',' -eq 'ke1,sn1,zw1')

  $r = Start-Case @{ 'gemini-3.5-flash-lite' = 'spent' }
  Test-That 'first model used up: the second does them all' ($r.Count -eq 9 -and @($r | Where-Object { $_.model -ne 'gemini-3.1-flash-lite' }).Count -eq 0)
  Test-That 'and the first is asked once, not again' (@($global:asked | Where-Object { $_ -eq 'gemini-3.5-flash-lite' }).Count -eq 1)
  Test-That 'without waiting' ($global:slept -lt 1)

  $r = Start-Case @{ 'gemini-3.5-flash-lite' = 'spent'; 'gemini-3.1-flash-lite' = 'busy'; 'gemini-3.8-flash' = 'gone' }
  Test-That 'used up, busy and gone at once: still all nine' ($r.Count -eq 9)

  $r = Start-Case @{ 'gemini-3.5-flash-lite' = 'fast' }
  Test-That 'too many a minute is not used up' ($r.Count -eq 9)

  $r = Start-Case @{ 'gemini-3.5-flash-lite' = 'drops' }
  Test-That 'a story that loses its figure is asked of another model' ($r.Count -eq 9 -and @($r | Where-Object { $_.model -eq 'gemini-3.5-flash-lite' }).Count -eq 0)

  Test-That 'and that model is told what was wrong' ($global:notes.Count -eq 9 -and @($global:notes | Where-Object { $_ -notmatch 'headline left out the figure \d50\.' }).Count -eq 0)
  $every = { param($act) $h = @{}; foreach ($m in 'gemini-3.5-flash-lite', 'gemini-3.1-flash-lite', 'gemini-3.8-flash', 'gemini-3.6-flash') { $h[$m] = $act }; $h }
  $r = Start-Case (& $every 'listens')
  Test-That 'a model that reads the note gives the figure back' ($r.Count -eq 9 -and @($r | Where-Object { [string]$_.headline -notmatch '\d50' }).Count -eq 0)
  $r = Start-Case (& $every 'drops')
  Test-That 'no model keeps the figure in the headline, the story has it: it runs' ($r.Count -eq 9)
  $r = Start-Case (& $every 'bare')
  Test-That 'but not with a bare dollar sign in the headline' ($r.Count -eq 0)

  $r = Start-Case @{ 'gemini-3.5-flash-lite' = 'junk' }
  Test-That 'a story with lost letters is asked of another model' ($r.Count -eq 9 -and @($r | Where-Object { $_.model -eq 'gemini-3.5-flash-lite' }).Count -eq 0)

  $r = Start-Case @{ 'gemini-3.5-flash-lite' = 'english' }
  Test-That 'a line left in English is asked of another model' ($r.Count -eq 9 -and @($r | Where-Object { [string]$_.why -match 'employ' }).Count -eq 0 -and @($r | Where-Object { -not [string]$_.why }).Count -eq 0)
  $eng = @{}; foreach ($m in 'gemini-3.5-flash-lite', 'gemini-3.1-flash-lite', 'gemini-3.8-flash', 'gemini-3.6-flash') { $eng[$m] = 'english' }
  $r = Start-Case $eng
  Test-That 'left in English by every model: the story runs without that line' ($r.Count -eq 9 -and @($r | Where-Object { -not [string]$_.why }).Count -eq 3 -and @($r | Where-Object { [string]$_.why -match 'employ' }).Count -eq 0)

  $all = @{}; foreach ($m in 'gemini-3.5-flash-lite', 'gemini-3.1-flash-lite', 'gemini-3.8-flash', 'gemini-3.6-flash') { $all[$m] = 'spent' }
  $r = Start-Case $all
  Test-That 'every model used up: it stops at once and keeps the file' ($r.Count -eq 0 -and $global:asked.Count -eq 4)
  $r = Start-Case $all 'fr' 'test'
  Test-That 'then the free Chinese model does French' ($r.Count -eq 9 -and @($r | Where-Object { $_.model -ne 'z-ai/glm-5.3:free' }).Count -eq 0)
  [void](Start-Case $all 'ha' 'test')
  Test-That 'but not Hausa' (@($global:asked | Where-Object { $_ -like 'z-ai*' }).Count -eq 0)
  Test-That 'no model that costs money is ever asked on OpenRouter' (@($global:asked | Where-Object { $_ -match '/' -and $_ -notlike '*:free' }).Count -eq 0)
} finally {
  Remove-Item function:global:Start-Sleep, function:global:Invoke-WebRequest -ErrorAction SilentlyContinue
  $env:GEMINI_API_KEY = $keep.g; $env:OPENROUTER_API_KEY = $keep.o; $env:ASJ_TRANSLATE_MODEL = $keep.m; $env:TEMP = $keep.t; $env:TMP = $keep.t; $env:TMPDIR = $keep.d
  Remove-Item -LiteralPath $dir -Recurse -Force -Confirm:$false -ErrorAction SilentlyContinue
}
if ($failed) { Write-Host "[test-translate] $failed of $checks checks failed." -ForegroundColor Red; exit 1 }
Write-Host "[test-translate] $checks checks passed." -ForegroundColor Green
exit 0
