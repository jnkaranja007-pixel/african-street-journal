#Requires -Version 5.1
# The morning email (scripts/morning-mail.ps1): which stories it takes, what it says, and
# that a sign-up page exists only when a form is named.
param()
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'story-shape.ps1')
. (Join-Path $PSScriptRoot 'morning-mail.ps1')
$script:bad = 0
function Check([string]$What, [bool]$Ok, [string]$Got = '') { if ($Ok) { Write-Host "PASS $What" } else { $script:bad++; Write-Host "FAIL $What  $Got" } }

$now = [datetime]::SpecifyKind([datetime]'2027-01-05T03:00:00', 'Utc')
$words = 'The first paragraph says what happened, who said so and when it takes effect, in plain words that a reader can follow.'
function Story([string]$Id, [string]$Head, [string]$When, [double]$Score) {
  return [pscustomobject]@{ articleId = $Id; headline = $Head; dek = 'What it means, in one line.'; published = $When; selectionScore = $Score; topic = 'Business'
    url = 'https://example.org/a'; source = 'Example'; sources = @([pscustomobject]@{ name = 'Example'; url = 'https://example.org/a' }); body = @($words, $words, $words); brief = "$words`n`n$words" }
}
$state = [pscustomobject]@{ byCountry = [pscustomobject]@{
    ke = @((Story 'aaaaaa1' 'Kenya cuts its lending rate' '2027-01-05T01:00:00Z' 60), (Story 'aaaaaa2' 'Port of Mombasa sets a record' '2027-01-05T01:00:00Z' 80))
    ng = @((Story 'bbbbbb1' 'Lagos opens a second rail line' '2027-01-04T20:00:00Z' 90))
    gh = @((Story 'cccccc1' 'Ghana holds its budget' '2027-01-02T20:00:00Z' 99)) } }
$names = @{ ke = 'Kenya'; ng = 'Nigeria'; gh = 'Ghana' }
$got = @(Get-MailStories -State $state -Names $names -BaseUrl 'https://x.test' -Now $now)
if (-not $got.Count) { Write-Host 'note: the sample stories are not renderable, so the rules below cannot be read' }
Check 'one story a country, best first, nothing older than a day' (($got | ForEach-Object { $_.code + ':' + $_.score }) -join ' ' -eq 'ng:90 ke:80') (($got | ForEach-Object { $_.code + ':' + $_.score }) -join ' ')
# The day's front page leads the email; a rank left over from an earlier day counts for nothing.
$state.byCountry.ke[0] | Add-Member -NotePropertyName frontRank -NotePropertyValue 2
$state.byCountry.ke[0] | Add-Member -NotePropertyName frontRankOn -NotePropertyValue '2027-01-05'
$state.byCountry.ng[0] | Add-Member -NotePropertyName frontRank -NotePropertyValue 1
$state.byCountry.ng[0] | Add-Member -NotePropertyName frontRankOn -NotePropertyValue '2027-01-04'
$led = (Get-MailStories -State $state -Names $names -BaseUrl 'https://x.test' -Now $now | ForEach-Object { $_.code + ':' + $_.score }) -join ' '
Check 'the front page''s own order leads, and only that day''s' ($led -eq 'ke:60 ng:90') $led
$few = @(Get-MailStories -State $state -Names $names -BaseUrl 'https://x.test' -Now $now -Max 1)
Check 'no more than asked for' ($few.Count -eq 1) "$($few.Count)"
$paged = @(Get-MailStories -State $state -Names $names -BaseUrl 'https://x.test' -Now $now -HasPage { param($c, $s) $c -eq 'ke' })
Check 'a story without a page is left out' ($paged.Count -eq 1 -and $paged[0].code -eq 'ke')

Check 'the subject names the country' ((Get-MailSubject ([pscustomobject]@{ country = 'Nigeria'; headline = 'Lagos opens a second rail line' })) -eq 'Nigeria: Lagos opens a second rail line')
Check 'but not twice' ((Get-MailSubject ([pscustomobject]@{ country = 'Kenya'; headline = 'Kenya cuts its lending rate' })) -eq 'Kenya cuts its lending rate')
Check 'nor under its other name' ((Get-MailSubject ([pscustomobject]@{ code = 'ci'; country = 'Cote d''Ivoire'; headline = 'Ivory Coast sends 750 soldiers to Haiti' })) -eq 'Ivory Coast sends 750 soldiers to Haiti')

$html = Get-MailHtml @([pscustomobject]@{ country = 'Kenya'; headline = 'Rates <b>& {{ prices }}'; dek = 'A & B'; url = 'https://x.test/ke/a-aaaaaa/' }) '5 January 2027' 'https://x.test'
Check 'a story cannot write code or a Kit tag into the email' ($html.Contains('Rates &lt;b&gt;&amp; &#123;&#123; prices &#125;&#125;') -and -not $html.Contains('{{'))
Check 'the story is linked' ($html.Contains('href="https://x.test/ke/a-aaaaaa/"'))

$page = Get-MailPageBody '1234567' @() '5 January 2027' 'https://x.test'
Check 'the page posts to the named form' ($page.Contains('action="https://app.kit.com/forms/1234567/subscriptions"') -and $page.Contains('name="email_address"'))
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('asj-mail-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force (Join-Path $tmp 'data') | Out-Null
try {
  [IO.File]::WriteAllText((Join-Path $tmp 'data\social-config.js'), "window.ASJ_SOCIAL = { kitForm: '' };")
  Check 'no form named, no page' ((Get-KitForm $tmp) -eq '')
  [IO.File]::WriteAllText((Join-Path $tmp 'data\social-config.js'), "window.ASJ_SOCIAL = { kitForm: '1234567' };")
  Check 'a form named, a page' ((Get-KitForm $tmp) -eq '1234567')
} finally { Remove-Item $tmp -Recurse -Force -Confirm:$false }
Check 'the config has a place for the form' ([IO.File]::ReadAllText((Join-Path $root 'data\social-config.js')) -match "kitForm:\s*'\d*'")

if ($script:bad) { Write-Host "[morning-mail] $($script:bad) failed"; exit 1 }
Write-Host '[morning-mail] OK'
exit 0
