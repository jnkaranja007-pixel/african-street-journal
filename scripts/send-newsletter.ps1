#Requires -Version 5.1
<#
.SYNOPSIS
  Send the morning email to the paper's mailing list (Kit).
.DESCRIPTION
  One email a day, written by morning-mail.ps1: the strongest new story from each of six
  countries. Kit holds the list, the unsubscribe link and the postal address.

  Needs the GitHub secret KIT_API_KEY (Kit > Settings > Developer; scopes emails:write and
  emails:send). Without it this logs one line and does nothing. With the key alone it saves
  the email in Kit as a draft, so the owner can look at it first; the repository variable
  KIT_MODE set to 'send' makes it send.

  Once a day: data/social-posted.json (the log post-social.ps1 keeps in the Actions cache)
  records "mail:<UTC day>". Never throws, always exits 0.
.PARAMETER DryRun
  Print the email; send nothing and record nothing.
#>
param(
  [int]$Max = 6,
  [int]$Hours = 24,
  [string]$BaseUrl = 'https://africanstreetjournal.com',
  [switch]$DryRun
)

$ErrorActionPreference = 'Continue'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'story-shape.ps1')
. (Join-Path $PSScriptRoot 'morning-mail.ps1')
$inv = [Globalization.CultureInfo]::InvariantCulture

try {
  $key = ([string]$env:KIT_API_KEY).Trim()
  if (-not $DryRun -and -not $key) { Write-Host 'Morning email: KIT_API_KEY not set; nothing sent.'; exit 0 }
  $send = ([string]$env:KIT_MODE).Trim() -eq 'send'

  $now = [datetime]::UtcNow
  $mark = "$(if ($send) { 'mail' } else { 'mail-draft' }):$($now.ToString('yyyy-MM-dd', $inv))"
  $postedPath = Join-Path $root 'data\social-posted.json'
  $posted = New-Object System.Collections.Generic.List[string]
  if (Test-Path $postedPath) { try { foreach ($id in ([IO.File]::ReadAllText($postedPath, [Text.Encoding]::UTF8) | ConvertFrom-Json)) { $posted.Add([string]$id) } } catch {} }
  if (-not $DryRun -and $posted.Contains($mark)) { Write-Host "Morning email: today's is already done."; exit 0 }

  $names = @{}
  $appJs = [IO.File]::ReadAllText((Join-Path $root 'app.js'))
  foreach ($m in [regex]::Matches($appJs, "(?m)^\s{2}([a-z]{2}):\s*\{\s*name:\s*(['""])(.*?)\2,")) { $names[$m.Groups[1].Value] = $m.Groups[3].Value }

  $state = [IO.File]::ReadAllText((Join-Path $root 'data\briefs-state.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
  $stories = @(Get-MailStories -State $state -Names $names -BaseUrl $BaseUrl -Max $Max -Hours $Hours -Now $now -HasPage {
      param($code, $slug) Test-Path (Join-Path (Join-Path (Join-Path $root $code) $slug) 'index.html') })
  if (-not $stories.Count) { Write-Host 'Morning email: no new stories in the last day; nothing sent.'; exit 0 }

  $subject = Get-MailSubject $stories[0]
  $html = Get-MailHtml $stories ($now.ToString('d MMMM yyyy', $inv)) $BaseUrl
  if ($DryRun) { Write-Host "--- Morning email (dry run) ---`nSubject: $subject`n`n$html"; exit 0 }

  # A few minutes ahead, so there is time to stop it in Kit; with no time it stays a draft.
  $mail = [ordered]@{ subject = $subject; preview_text = [string]$stories[0].dek; description = "Morning email $($now.ToString('yyyy-MM-dd', $inv))"
    content = $html; public = $false; send_at = $(if ($send) { $now.AddMinutes(5).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", $inv) } else { $null }) }
  $body = [Text.Encoding]::UTF8.GetBytes(($mail | ConvertTo-Json -Compress))
  $r = Invoke-RestMethod -Uri 'https://api.kit.com/v4/broadcasts' -Method Post -Headers @{ 'X-Kit-Api-Key' = $key } -ContentType 'application/json; charset=utf-8' -Body $body -TimeoutSec 30
  Write-Host "Morning email: $(if ($send) { 'sent to Kit, going out in five minutes' } else { 'saved in Kit as a draft' }) ($($stories.Count) stories, id $($r.broadcast.id))."
  $posted.Add($mark)
  [IO.File]::WriteAllText($postedPath, (ConvertTo-Json -InputObject @($posted | Select-Object -Last 2000) -Compress), (New-Object Text.UTF8Encoding($false)))
} catch {
  Write-Host "Morning email: failed - $($_.Exception.Message)"
}
exit 0
