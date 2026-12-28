<#
  recording-lists.ps1
  Takes stories out of a list of recordings (data/audio/<cc>.json and its fr/ and pt/
  copies, written by voice-all.py): one story a line, keyed by its page's name.
  Dot-sourced by audit-wsj-archive.ps1. No effect on load.
#>

# $Gone: "cc/page-name" of the stories taken down. The text comes back unchanged when the
# list holds none of them.
function Remove-RecordingLines([string]$Text, [string]$Code, $Gone) {
  $lines = $Text -split "`n"
  $kept = @($lines | Where-Object {
    $m = [regex]::Match($_, '^\s*"([^"]+)"\s*:\s*\[')
    -not ($m.Success -and $Gone.ContainsKey("$Code/$($m.Groups[1].Value)"))
  })
  if ($kept.Count -eq $lines.Count) { return $Text }
  # The last line of the list carries no comma; the one before it now may be the last.
  return (($kept -join "`n") -replace ',(\s*\}\s*\}\s*)$', '$1')
}
