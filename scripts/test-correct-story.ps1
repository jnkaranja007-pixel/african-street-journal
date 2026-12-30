#Requires -Version 5.1
# correct-story.ps1 on a small paper of its own: every file changes together, nothing else moves,
# and a correction that cannot be made writes nothing.
$ErrorActionPreference = 'Stop'
$tool = Join-Path $PSScriptRoot 'correct-story.ps1'
$root = Join-Path ([IO.Path]::GetTempPath()) "asj-correct-$([guid]::NewGuid().ToString('N'))"
$utf8 = New-Object Text.UTF8Encoding($false)
[void](New-Item -ItemType Directory -Force (Join-Path $root 'data/archive'))
$names = @('data/briefs.js', 'data/briefs-full.js', 'data/briefs-state.json', 'data/archive/2026-12-29.js')
function Read-All { return @($names | ForEach-Object { [IO.File]::ReadAllText((Join-Path $root $_), [Text.Encoding]::UTF8) }) }
# Called in this process: 5.1 and 7 pass a quotation mark to another program differently.
function Invoke-Tool([hashtable]$Arguments) {
  try { & $tool -Root $root @Arguments *> $null; return 0 } catch { $script:refusal = $_.Exception.Message; return 1 }
}
try {
  $id = 'aaaaaaaaaaaaaaaaaaaa'; $other = 'bbbbbbbbbbbbbbbbbbbb'
  $quote = 'He said \"no {deal}\", twice.'
  $head = '"headline":"Chad frees a former minister","dek":"An old line."'
  $prose = '"paragraphs":["One was freed on 14 August.","' + $quote + '"],"why":"Families wait.","lenses":{"diaspora":{"score":30,"why":"Families wait."},"investors":{"score":9,"why":"Freed on 14 August."}}'
  $two = '{"articleId":"' + $other + '","headline":"Families wait","dek":"x","slug":"families-wait-bbbbbb"}'
  $twoFull = '{"articleId":"' + $other + '","paragraphs":["One was freed on 14 August."],"why":"Families wait."}'
  [IO.File]::WriteAllText((Join-Path $root $names[0]), "window.B = {byCountry: {`n`"td`": [{`"articleId`":`"$id`",$head,`"slug`":`"chad-frees-a-former-minister-aaaaaa`"},$two]`n}};", $utf8)
  [IO.File]::WriteAllText((Join-Path $root $names[1]), "window.F = {byCountry: {`n`"td`": [{`"articleId`":`"$id`",$prose},$twoFull]`n}};", $utf8)
  $state = "{`r`n  `"byCountry`": {`r`n    `"td`": [`r`n      {`r`n        `"articleId`": `"$id`",`r`n        `"headline`": `"Chad frees a former minister`",`r`n        `"dek`": `"An old line.`",`r`n        `"paragraphs`": [`r`n          `"One was freed on 14 August.`",`r`n          `"$quote`"`r`n        ],`r`n        `"body`": `"One was freed on 14 August.\n\n$quote`",`r`n        `"why`": `"Families wait.`",`r`n        `"score`": 4.0`r`n      }`r`n    ]`r`n  }`r`n}"
  [IO.File]::WriteAllText((Join-Path $root $names[2]), $state, $utf8)
  [IO.File]::WriteAllText((Join-Path $root $names[3]), "window.A = { byCountry: {`n`"td`": [{`"articleId`":`"$id`",$head,$prose}]`n}, markets: {} };", $utf8)
  $before = Read-All

  $note = 'Correction, 29 December: an earlier headline said "frees".'
  $new = "Chad freed a former minister in August, `"for good`""
  $ask = @{ Id = $id; Headline = $new; Why = 'Families met again.'; Find = '14 August'; Replace = '14 August 2026'; Note = $note }
  if ((Invoke-Tool $ask) -ne 0) { throw "the dry run failed: $script:refusal" }
  if (((Read-All) -join '|') -cne ($before -join '|')) { throw 'a dry run wrote a file' }
  $ask.Apply = $true
  if ((Invoke-Tool $ask) -ne 0) { throw "the correction failed: $script:refusal" }
  $after = Read-All

  $s = @(($after[2] | ConvertFrom-Json).byCountry.td)[0]
  if ($s.headline -cne $new -or $s.why -cne 'Families met again.' -or $s.dek -cne 'An old line.') { throw 'the state file does not hold the correction' }
  if (@($s.paragraphs).Count -ne 3 -or @($s.paragraphs)[0] -cne 'One was freed on 14 August 2026.' -or @($s.paragraphs)[1] -cne 'He said "no {deal}", twice.' -or @($s.paragraphs)[2] -cne $note) { throw "paragraphs: $(@($s.paragraphs) -join ' | ')" }
  if ($s.body -cne (@($s.paragraphs) -join "`n`n")) { throw 'the body and the paragraphs differ' }
  if ($after[2] -notmatch '\r\n          "Correction, 29 December') { throw 'the state file lost its layout' }
  $slug = [regex]::Match($after[0], '"slug":"(chad-freed[^"]*)"').Groups[1].Value
  if ($slug -ne 'chad-freed-a-former-minister-in-august-for-good-aaaaaa') { throw "slug: $slug" }
  foreach ($i in 1, 3) { if ($after[$i] -notmatch '14 August 2026\."' -or $after[$i] -notmatch 'Correction, 29 December' -or ([regex]::Matches($after[$i], 'Families met again\.')).Count -ne 2) { throw "$($names[$i]) was not corrected" } }
  if (-not $after[0].Contains($two) -or -not $after[1].Contains($twoFull)) { throw 'another story was touched' }

  foreach ($i in 1, 3) { if (-not $after[$i].Contains('"why":"Freed on 14 August 2026."')) { throw "$($names[$i]): a reader view kept the old words" } }
  if ((Invoke-Tool @{ Id = $id; Find = 'minister'; Replace = 'official'; Apply = $true }) -eq 0) { throw 'a headline was changed without its address' }
  if ((Invoke-Tool @{ Id = $id; Find = 'words that are not there'; Replace = 'x'; Dek = 'New.'; Apply = $true }) -eq 0) { throw 'a correction that could not be made was reported as done' }
  if ((Invoke-Tool @{ Id = 'cccccccccccccccccccc'; Dek = 'New.'; Apply = $true }) -eq 0) { throw 'a story no file holds was reported as corrected' }
  if (((Read-All) -join '|') -cne ($after -join '|')) { throw 'a refused correction wrote a file' }
  Write-Host '[correct-test] OK - all four files change together, nothing else moves, and a refused correction writes nothing' -ForegroundColor Green
} finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
$global:LASTEXITCODE = 0
exit 0
