#Requires -Version 5.1
param()

$ErrorActionPreference = 'Stop'
# A folder of its own: the gate also opens the state file beside the stories.
$fixtureDir = Join-Path ([IO.Path]::GetTempPath()) "asj-publication-gate-$([guid]::NewGuid().ToString('N'))"
[void](New-Item -ItemType Directory -Force $fixtureDir)
$fixturePath = Join-Path $fixtureDir 'briefs.js'

try {
  $stories = @(
    1..5 | ForEach-Object {
      [ordered]@{
        articleId = "dz-test-$_"
        headline = "Publication gate test $_"
        dek = 'A deterministic test story for the publication gate.'
        body = 'One two three.'
        why = 'Confirms that targeted publication validates the requested country.'
        published = '2026-08-25T05:00:00Z'
        paragraphs = @('One.', 'Two.', 'Three.')
        sources = @([ordered]@{ name = 'Test source'; url = 'https://example.com/report' })
      }
    }
  )
  $fixture = [ordered]@{
    generated = '2026-08-25T05:00:00Z'
    byCountry = [ordered]@{ dz = $stories }
    markets = [ordered]@{}
    dates = [ordered]@{ dz = '2026-08-25' }
  }
  $payload = "window.UNITED_AFRICA_BRIEFS = $($fixture | ConvertTo-Json -Depth 10);"
  [IO.File]::WriteAllText($fixturePath, $payload, [Text.UTF8Encoding]::new($false))

  & powershell -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\validate-briefs.ps1" `
    -BriefsFile $fixturePath -MinStoryWords 1 -MinStoryPackages 5 -MinFreshCountries 1 `
    -RequiredFreshCountries dz
  if ($LASTEXITCODE -ne 0) { throw 'Expected requested fresh country dz to pass.' }

  & powershell -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\validate-briefs.ps1" `
    -BriefsFile $fixturePath -MinStoryWords 1 -MinStoryPackages 5 -MinFreshCountries 1 `
    -RequiredFreshCountries ke
  if ($LASTEXITCODE -eq 0) { throw 'Expected missing requested country ke to fail.' }

  # The state file beside it: the same stories pass, one changed story fails a pull request but
  # not a night's run, and a file that does not parse fails both (29 Dec 2026).
  $statePath = Join-Path $fixtureDir 'briefs-state.json'
  $gate = { param([int]$Fresh) & powershell -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\validate-briefs.ps1" -BriefsFile $fixturePath -MinStoryWords 1 -MinFreshCountries $Fresh | Out-Host; return $LASTEXITCODE }
  $state = [ordered]@{ byCountry = [ordered]@{ dz = $stories } } | ConvertTo-Json -Depth 10
  [IO.File]::WriteAllText($statePath, $state, [Text.UTF8Encoding]::new($false))
  if ((& $gate 0) -ne 0) { throw 'a state file that matches the stories was refused' }
  [IO.File]::WriteAllText($statePath, $state.Replace('Publication gate test 3', 'Another headline'), [Text.UTF8Encoding]::new($false))
  if ((& $gate 0) -eq 0) { throw 'a story that differs from the state file passed a pull request' }
  if ((& $gate 1) -ne 0) { throw 'a story that differs from the state file held back an edition' }
  [IO.File]::WriteAllText($statePath, $state.Replace('"Two.",', '"Two.'), [Text.UTF8Encoding]::new($false))
  if ((& $gate 0) -eq 0 -or (& $gate 1) -eq 0) { throw 'an unreadable state file passed' }

  Write-Host '[publication-gate] OK - exact requested-country validation passes and fails correctly' -ForegroundColor Green
}
finally {
  Remove-Item -LiteralPath $fixtureDir -Recurse -Force -ErrorAction SilentlyContinue
}

# Explicit success exit. The negative case above deliberately runs validate-briefs.ps1
# to failure, which leaves $LASTEXITCODE at 1. The three sibling test scripts all end
# with "exit 0"; this one did not, so GitHub's pwsh step wrapper read that residual
# code and failed the job even though every check printed PASS. Locally, invoking with
# powershell -File masked it - which is why the CI run caught what the local suite did
# not.
$global:LASTEXITCODE = 0
exit 0
