#Requires -Version 5.1
<#
.SYNOPSIS
  Regression checks for selected-article evidence extraction.
#>

$ErrorActionPreference = 'Stop'
$fetcher = Join-Path $PSScriptRoot 'fetch-news.ps1'
$source = [IO.File]::ReadAllText($fetcher, [Text.Encoding]::UTF8)
$tokens = $null
$parseErrors = $null
$ast = [Management.Automation.Language.Parser]::ParseInput($source, [ref]$tokens, [ref]$parseErrors)
if ($parseErrors.Count) { throw 'fetcher could not be parsed for article evidence tests' }

$definitions = New-Object System.Collections.Generic.List[string]
foreach ($functionName in @(
  'Repair-Mojibake',
  'Clear-Html',
  'Get-TextWordCount',
  'Limit-EvidenceText',
  'Find-JsonArticleBody',
  'Get-HeadlineWords',
  'Get-PageHeadline',
  'Find-ArticleRun',
  'Convert-ArticleHtmlToEvidence'
)) {
  $definition = $ast.FindAll({
    param($node)
    $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $functionName
  }, $true) | Select-Object -First 1
  if (-not $definition) { throw "fetcher is missing $functionName" }
  $definitions.Add($definition.Extent.Text)
}

# The fixtures are ASCII, so disable mojibake repair while exercising the production
# HTML selection and cleanup functions verbatim.
$MOJI_PATTERN = '(?!)'
$REPL_CHAR = [string][char]0xFFFD
Invoke-Expression ($definitions.ToArray() -join "`n")
foreach ($node in $ast.FindAll({ param($n) $n -is [Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -like '$script:EVIDENCE_*' }, $true)) { Invoke-Expression $node.Extent.Text }
if (-not $script:EVIDENCE_RELATED -or -not $script:EVIDENCE_AUTHOR) { throw 'fetcher is missing its evidence patterns' }

$articleHtml = @'
<html><body><article>
  <p>The transport ministry moved the freight opening to Friday after completing its safety review.</p>
  <p>Registered drivers must report at the northern checkpoint before loading goods for the capital market.</p>
  <p>READ ALSO: A separate election report with 999 unsupported claims.</p>
  <p>This unrelated story must never enter the selected article evidence.</p>
</article></body></html>
'@
$evidence = Convert-ArticleHtmlToEvidence $articleHtml 1200
if ($evidence -notmatch 'transport ministry' -or $evidence -notmatch 'Registered drivers') {
  throw 'article paragraphs were not extracted'
}
Write-Host 'PASS article paragraphs are extracted'

if ($evidence -match '999|unrelated story|READ ALSO') {
  throw 'related-story content crossed the article boundary'
}
Write-Host 'PASS extraction stops before related-story content'

$body = ((1..30 | ForEach-Object { 'Structured evidence carries only source facts.' }) -join ' ')
$json = @{ '@type' = 'NewsArticle'; articleBody = $body } | ConvertTo-Json -Compress
$jsonHtml = "<html><script type=`"application/ld+json`">$json</script><article><p>Fallback text should not win.</p></article></html>"
$structured = Convert-ArticleHtmlToEvidence $jsonHtml 900
if ($structured -notmatch '^Structured evidence' -or $structured -match 'Fallback text') {
  throw 'structured articleBody was not preferred'
}
if ($structured.Length -gt 900) { throw 'structured evidence exceeded its character cap' }
Write-Host 'PASS structured articleBody is preferred and capped'

# 27 Dec 2026: 39 of 208 outlets gave no text, because their pages carry neither <article>
# nor <main> or put <article> round teasers for other stories.
$teaser = '<div class="card"><h3><a href="/other">Minister opens stadium in the northern province today</a></h3><p>An unrelated teaser sentence about the stadium that must never be used here.</p></div>'
$report = '<p>The central bank kept its policy rate at five percent on Monday, saying inflation should stay inside its target band next year.</p>' +
  '<p>Governor Awa Diallo told reporters in the capital that food prices had eased since the harvest and that lending had grown by eight percent.</p>' +
  '<p>Read also: Ten other stories you may like from this newspaper today</p><p>The next decision is due on the last Monday of March, after the committee has seen the new figures for growth, exports and the wages paid in the public service this year.</p>'
$shell = '<html><head><meta property="og:title" content="Central bank keeps policy rate at five percent"></head><body><ul><li><a href="/a">A long menu entry about business and the economy here</a></li></ul>{0}</body></html>'
$plainPage = $shell -f ($teaser + '<h1>Central bank keeps policy rate at five percent</h1><div class="body">' + $report + '</div>' + $teaser + $teaser)
$found = Convert-ArticleHtmlToEvidence $plainPage 5200
if ($found -notmatch '^The central bank kept' -or $found -notmatch 'last Monday of March' -or $found -match 'stadium|menu entry|Read also') { throw "a page with no article element was misread: $found" }
Write-Host 'PASS a page with no article element gives its own story and none of the teasers'
$cardsPage = $shell -f ('<article>' + $teaser + '</article><h1>Central bank keeps policy rate at five percent</h1><div>' + $report + '</div><article>' + $teaser + '</article>')
if ((Convert-ArticleHtmlToEvidence $cardsPage 5200) -ne $found) { throw 'a page whose article elements are teasers was misread' }
Write-Host 'PASS article elements round teasers do not hide the story'
$oneBlock = $shell -f ('<h1>Central bank keeps policy rate at five percent</h1><div>' + ($report -replace '<p>Read also[^<]*</p>', '' -replace '</p><p>', ' ') + '</div>')
if ((Convert-ArticleHtmlToEvidence $oneBlock 5200) -notmatch 'last Monday of March') { throw 'an agency report in one paragraph was lost' }
$breaks = $shell -f ('<h1>Central bank keeps policy rate at five percent</h1><div>' + ($report -replace '</p><p>', '<br><br>' -replace '</?p>', '') + '</div>')
if ((Convert-ArticleHtmlToEvidence $breaks 5200) -notmatch 'last Monday of March') { throw 'a story broken by line breaks was lost' }
Write-Host 'PASS one long paragraph, or paragraphs made with line breaks, are read'
$otherPage = $shell -f ('<div>' + ($report -replace 'central bank|policy rate|percent|Governor', 'village choir') + '</div>')
if (Convert-ArticleHtmlToEvidence $otherPage 5200) { throw 'text that shares nothing with the headline was taken for the story' }
Write-Host 'PASS text that shares nothing with the headline is not used'

# 24 Dec 2026: the footer rule cut reports at the words "the post" and "l'article".
$prose = Clear-Html "Mr Sall was appointed to the post of finance minister on Monday. He starts in January."
$law = Clear-Html "Le gouvernement invoque l'article 49 de la Constitution. Le vote aura lieu vendredi."
$entry = Clear-Html "La ley fija la entrada en vigor el lunes. Los bancos tienen un mes."
if ($prose -notmatch 'January\.$' -or $law -notmatch 'vendredi\.$' -or $entry -notmatch 'un mes\.$') {
  throw 'ordinary news text was cut as if it were a feed footer'
}
Write-Host 'PASS "the post of", "l''article 49" and "la entrada en vigor" keep the rest of the report'

$footers = @(
  "He was named to the post of minister. The post Minister named appeared first on Premium Times Nigeria.",
  "He was named to the post of minister. The post Minister named first appeared on Premium Times Nigeria.",
  "Le vote suit l'article 49. L'article Le vote est fix$([char]0xE9) est apparu en premier sur Gabon Review.",
  "El banco abre. La entrada El banco abre se public$([char]0xF3) primero en Diario Rombe.",
  "O banco abre. O post O banco abre apareceu primeiro em Folha 8."
)
foreach ($f in $footers) {
  $clean = Clear-Html $f
  if ($clean -match 'Premium Times|Gabon Review|Diario Rombe|Folha 8') { throw "a feed footer was left in: $clean" }
  if ($clean -notmatch 'minister\.$|article 49\.$|abre\.$') { throw "the footer rule cut the report as well: $clean" }
}
Write-Host 'PASS feed footers are still removed, and only the footer'

Write-Host '[article-evidence] OK - 9 checks'
exit 0
