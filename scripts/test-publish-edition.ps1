#Requires -Version 5.1
<#
.SYNOPSIS
  Runs publish-edition.ps1 against a real, throwaway git repository in which main moves
  while the edition is being published. Exit 0 = it lands when sound, and never when not.
.DESCRIPTION
  Written on 28 December 2026, when a rebuilt edition was found to be pushed even if the
  publication gate had refused it. The steps that make pages are stand-ins here; git, the
  commit, the gate's answer and the retries are the real ones.
#>
$ErrorActionPreference = 'Continue'
$fails = 0
$ran = 0
function Assert-Publish([string]$Name, [bool]$Ok, [string]$Detail = '') {
  $script:ran++
  if ($Ok) { Write-Host "  PASS $Name" } else { Write-Host "  FAIL $Name $Detail" -ForegroundColor Red; $script:fails++ }
}
function Write-File([string]$Path, [string]$Text) {
  $null = New-Item -ItemType Directory -Force (Split-Path $Path -Parent)
  [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding($false)))
}
# No param block: "-A" and "-q" are git's, not this function's.
function Invoke-GitAt {
  $rest = @($args[1..($args.Count - 1)])
  Push-Location $args[0]
  try { & git @rest 2>$null } finally { Pop-Location }
}
function Set-GitName([string]$At, [string]$Name) {
  Invoke-GitAt $At config user.name $Name | Out-Null
  Invoke-GitAt $At config user.email "$Name@example.invalid" | Out-Null
  Invoke-GitAt $At config core.autocrlf false | Out-Null
}
$base = Join-Path ([IO.Path]::GetTempPath()) ('asj-publish-' + [Guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Force $base

# One round. $Moves: how many times somebody else pushes, first before the edition's own
# push and then once inside each rebuild. $GateExit: what the gate answers.
function Invoke-Round([string]$Name, [int]$Moves, [int]$GateExit) {
  $dir = Join-Path $base $Name
  $remote = Join-Path $dir 'remote.git'; $desk = Join-Path $dir 'desk'; $other = Join-Path $dir 'other'
  $null = New-Item -ItemType Directory -Force $dir
  & git init -q --bare -b main $remote 2>$null | Out-Null
  & git clone -q $remote $desk 2>$null | Out-Null
  Set-GitName $desk 'desk'
  Invoke-GitAt $desk checkout -q -b main | Out-Null
  $null = New-Item -ItemType Directory -Force (Join-Path $desk 'scripts')
  foreach ($f in 'publish-edition.ps1', 'edition-files.ps1') { Copy-Item (Join-Path $PSScriptRoot $f) (Join-Path $desk "scripts/$f") }

  Write-File "$desk/scripts/add-briefs.ps1" 'param([string]$InFile) Copy-Item $InFile data/briefs.js -Force; Write-Output "[add] merged"; exit 0'
  Write-File "$desk/scripts/validate-briefs.ps1" "Write-Output '[validate] the gate speaks'; exit $GateExit"
  Write-File "$desk/scripts/update-fx-history.ps1" 'Write-Output "[fx] saved"; exit 0'
  Write-File "$desk/scripts/test-static-pages.ps1" 'Write-Output "[static-pages] checked"; exit 0'
  Write-File "$desk/scripts/build-static-pages.ps1" ('& "' + $dir + '/move.ps1"; [IO.File]::AppendAllText("' + $dir + '/built.txt", "x"); [IO.File]::WriteAllText((Join-Path (Get-Location).Path "ke/index.html"), [IO.File]::ReadAllText((Join-Path (Get-Location).Path "scripts/template.txt")) + [IO.File]::ReadAllText((Join-Path (Get-Location).Path "data/briefs.js"))); Write-Output "[static-pages] built"; exit 0')
  # Somebody else's push: a new template each time, until $Moves have been made.
  Write-File "$dir/move.ps1" ('$n = @(Get-ChildItem "' + $dir + '" -Filter "moved-*").Count; if ($n -lt ' + $Moves + ') { [IO.File]::WriteAllText("' + $dir + '/moved-$n", "x"); Push-Location "' + $other + '"; & git pull -q 2>$null | Out-Null; [IO.File]::WriteAllText("' + $other + '/scripts/template.txt", "template $($n + 1): "); & git commit -q -am "move $n" 2>$null | Out-Null; & git push -q 2>$null | Out-Null; Pop-Location }')

  Write-File "$desk/scripts/template.txt" 'template 0: '
  Write-File "$desk/data/briefs.js" 'yesterday'
  Write-File "$desk/ke/index.html" 'template 0: yesterday'
  Write-File "$desk/.gitignore" 'data/auto-briefs.json'
  Invoke-GitAt $desk add -A | Out-Null
  Invoke-GitAt $desk commit -q -m start | Out-Null
  Invoke-GitAt $desk push -q -u origin main | Out-Null
  & git clone -q $remote $other 2>$null | Out-Null
  Set-GitName $other 'other'
  & "$dir/move.ps1"

  Write-File "$desk/data/auto-briefs.json" 'today'
  Write-File "$desk/data/briefs.js" 'today'
  Write-File "$desk/ke/index.html" 'template 0: today'
  $said = @(& powershell -NoProfile -ExecutionPolicy Bypass -File "$desk/scripts/publish-edition.ps1" 2>$null)
  $code = $LASTEXITCODE
  $built = 0
  if (Test-Path "$dir/built.txt") { $built = [IO.File]::ReadAllText("$dir/built.txt").Length }
  return [pscustomobject]@{
    Code = $code; Built = $built; Said = ($said -join ' | ')
    Page = [string](Invoke-GitAt $remote show 'main:ke/index.html'); Stories = [string](Invoke-GitAt $remote show 'main:data/briefs.js')
  }
}

try {
  $r = Invoke-Round 'quiet' 0 0
  Assert-Publish 'nobody else pushed: published at once, no rebuild' ($r.Code -eq 0 -and $r.Page -eq 'template 0: today' -and $r.Built -eq 0) $r.Said
  $r = Invoke-Round 'moved' 1 0
  Assert-Publish 'main moved: the pages are made again from the new main' ($r.Code -eq 0 -and $r.Page -eq 'template 1: today' -and $r.Built -eq 1) "$($r.Page) $($r.Said)"
  Assert-Publish 'and what the gate said is in the log' ($r.Said -match 'the gate speaks') $r.Said
  $r = Invoke-Round 'refused' 1 1
  Assert-Publish 'the gate refuses the rebuilt edition: it is not published' ($r.Code -eq 1 -and $r.Stories -eq 'yesterday' -and $r.Built -eq 0) "exit $($r.Code), live: $($r.Stories). $($r.Said)"
  $r = Invoke-Round 'busy' 4 0
  Assert-Publish 'main moves four times running: the edition still lands' ($r.Code -eq 0 -and $r.Page -eq 'template 4: today') "$($r.Page) $($r.Said)"
} catch {
  Assert-Publish 'the test itself runs' $false $_.Exception.Message
} finally {
  Remove-Item -Recurse -Force $base -ErrorAction SilentlyContinue
}
if ($ran -lt 5) { Write-Host "[publish-test] FAIL - only $ran of 5 checks ran"; exit 1 }
if ($fails) { Write-Host "[publish-test] FAIL - $fails problem(s)"; exit 1 }
Write-Host "[publish-test] OK - $ran checks"
exit 0
