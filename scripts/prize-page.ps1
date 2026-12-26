# The student prize page's words and layout (26 Dec 2026, asked for by the owner: $100 for
# the best student idea). Dot-sourced by build-static-pages.ps1.
#
# The words live in data/prize.json, one block per language, so a date or a rule is changed
# there and nowhere else. The styles travel inside the page's own block, as About's do.

function Read-PrizeWords([string]$Root) {
  $file = Join-Path $Root 'data/prize.json'
  if (-not (Test-Path $file)) { throw "data/prize.json is missing" }
  return ([IO.File]::ReadAllText($file, [Text.Encoding]::UTF8) | ConvertFrom-Json)
}

# English at /prize/, the others at /prize/fr/ and so on.
function Get-PrizeUrl([string]$Lang, [string]$BaseUrl) { return "$BaseUrl/prize/$(if ($Lang -ne 'en') { "$Lang/" })" }

function Get-PrizeBody {
  param($Words, [string]$Lang, $All, [string]$BaseUrl)
  $e = { param($s) [Net.WebUtility]::HtmlEncode([string]$s) }
  $green = 'var(--c-66bb6a,var(--green-bright,#66bb6a))'
  $ink = 'var(--c-f2f0ed,var(--text,#f2f0ed))'
  $soft = 'var(--c-a8a39d,var(--text-muted,#a8a39d))'
  $rule = 'var(--c-2c2c2c,var(--rule,#2c2c2c))'
  $serif = "'Playfair Display','Playfair','Playfair Georgia','Playfair Noto',Georgia,'Times New Roman',serif"
  $sans = "system-ui,-apple-system,'Segoe UI',sans-serif"
  $mail = 'hello@africanstreetjournal.com'
  # The page's name is a small label over the first line, as on About.
  $css = "h1:has(+ .pz[dir=rtl]){text-align:right}h1:has(+ .pz){margin:26px 0 8px;font:650 16px/1.3 $sans;letter-spacing:0;color:$green}.pz .pz-lead{margin:0 0 12px;max-width:none;font:700 clamp(24px,5.6vw,34px)/1.2 $serif;letter-spacing:0;word-spacing:0;color:$ink;font-variant-numeric:lining-nums;text-wrap:balance}" +
    ".pz h2{margin:32px 0 10px;font:700 clamp(21px,3.2vw,26px)/1.25 $serif;color:$ink}" +
    ".pz .pz-facts{display:grid;grid-template-columns:repeat(2,1fr);margin:20px 0 0;padding:0;border-top:1px solid $rule}" +
    ".pz .pz-facts div{display:flex;flex-direction:column-reverse;justify-content:flex-end;padding:12px 0 14px;padding-inline-end:12px;border-bottom:1px solid $rule}" +
    ".pz .pz-facts dd{margin:0;font:700 28px/1.15 $serif;color:$green;font-variant-numeric:lining-nums}" +
    ".pz .pz-facts dt{margin:2px 0 0;font:400 15px/1.35 $sans;color:$soft}" +
    "@media (min-width:700px){.pz .pz-facts{grid-template-columns:repeat(4,1fr)}}" +
    ".pz .pz-steps{counter-reset:s;list-style:none;margin:0;padding:0}.pz .pz-steps li{counter-increment:s;display:grid;grid-template-columns:34px 1fr;margin:0;padding:8px 0}" +
    ".pz .pz-steps li::before{content:counter(s);font:700 26px/1.05 $serif;color:$green;font-variant-numeric:lining-nums}" +
    ".pz .pz-rules{margin:0;padding:0;list-style:none}.pz .pz-rules li{margin:0;padding:10px 0;border-bottom:1px solid $rule}" +
    ".pz li b{color:$ink;font-weight:650}" +
    ".pz .pz-go{display:inline-flex;align-items:center;min-height:44px;margin:14px 0 0;padding:0 20px;border:1px solid $green;border-radius:8px;color:$green;font:650 17px/1.3 $sans;text-decoration:none}" +
    ".pz .pz-go:hover,.pz .pz-go:focus-visible{text-decoration:underline}" +
    ".pz .pz-langs{display:flex;flex-wrap:wrap;gap:0 20px;margin:4px 0 0}.pz .pz-langs a{display:inline-flex;align-items:center;min-height:44px;color:$green}"
  $facts = ($Words.facts | ForEach-Object { "<div><dt>$(& $e $_[1])</dt><dd>$(& $e $_[0])</dd></div>" }) -join ''
  $steps = ($Words.how | ForEach-Object { "<li><span><b>$(& $e $_[0])</b> $(& $e $_[1])</span></li>" }) -join ''
  $rules = ($Words.rules | ForEach-Object { "<li><b>$(& $e $_[0])</b> $(& $e $_[1])</li>" }) -join ''
  # The same page in the other languages.
  $others = ($All.PSObject.Properties | Where-Object { $_.Name -ne $Lang } | ForEach-Object {
    "<a href=""$(Get-PrizeUrl $_.Name $BaseUrl)"" lang=""$($_.Name)"" hreflang=""$($_.Name)"">$(& $e $_.Value.name)</a>" }) -join ''
  $dir = if ($Lang -eq 'ar') { ' dir="rtl"' } else { '' }
  $href = "mailto:${mail}?subject=$([Uri]::EscapeDataString([string]$Words.subject))"
  return @"
<div class="pz" lang="$Lang"$dir><style>$css</style>
<p class="pz-lead">$(& $e $Words.lead)</p>
<p>$(& $e $Words.intro)</p>
<dl class="pz-facts">$facts</dl>
<p class="pz-langs">$others</p>
<h2>$(& $e $Words.howHead)</h2><ol class="pz-steps">$steps</ol>
<p><a class="pz-go" href="$href">$(& $e $Words.button)</a></p>
<h2>$(& $e $Words.judgeHead)</h2><p>$(& $e $Words.judge)</p>
<h2 id="rules">$(& $e $Words.rulesHead)</h2><ul class="pz-rules">$rules</ul>
<p>$(& $e $Words.who) <a href="mailto:$mail">$mail</a></p>
</div>
"@
}
