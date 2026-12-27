# The About page's words and layout, shared by build-static-pages.ps1 (English) and
# build-lang-pages.ps1 (the other eight). Dot-sourced. 24 Dec 2026: the owner asked for a
# better About page; the old one was 600 words of grey text, in English only.
#
# The words live in data/about.json, one block per language. The page opens with the
# owner's mission, then says what the paper is in four figures counted at build time, shows
# three of the day's stories, says what a reader can do here and how a story is made.
#
# info-panel.js lifts everything after the <h1> into the in-site sheet, so the styles
# travel inside the page's own block, and every colour has the app's variable to fall back on.

function Read-AboutWords([string]$Root) {
  $file = Join-Path $Root 'data/about.json'
  if (-not (Test-Path $file)) { throw "data/about.json is missing" }
  $all = [IO.File]::ReadAllText($file, [Text.Encoding]::UTF8) | ConvertFrom-Json
  # {pop}: the front page's own counter, rounded down to a tenth of a billion (26 Dec 2026).
  # "1.5 billion" was typed into nine languages and would have been wrong within the year.
  $billions = ([Math]::Floor((Get-AfricaPopulation $Root ([datetime]::UtcNow)) / 1e8) / 10).ToString('0.#', [Globalization.CultureInfo]::InvariantCulture)
  foreach ($language in $all.PSObject.Properties) {
    $shown = if (@('fr', 'pt') -contains $language.Name) { $billions.Replace('.', ',') } else { $billions }
    foreach ($line in $language.Value.PSObject.Properties) { if (([string]$line.Value).Contains('{pop}')) { $line.Value = ([string]$line.Value).Replace('{pop}', $shown) } }
  }
  return $all
}

# Each country's people on a day, worked out as app.js does for the counter: the World
# Bank's latest figure and growth (worldBankEconomy, refreshed every month by
# build-economy.ps1), and the figure in app.js where it has none. Country pages used the
# figures in app.js alone until 27 Dec 2026, and gave Tanzania 6 million fewer than the app.
function Get-CountryPeople([string]$Root, [datetime]$Day) {
  $inv = [Globalization.CultureInfo]::InvariantCulture
  $core = [IO.File]::ReadAllText((Join-Path $Root 'data/app-core.js'), [Text.Encoding]::UTF8)
  $m = [regex]::Match($core, 'worldBankEconomy\s*=\s*(\{.*?\});', 'Singleline')
  $bank = if ($m.Success) { $m.Groups[1].Value | ConvertFrom-Json } else { $null }
  $app = [IO.File]::ReadAllText((Join-Path $Root 'app.js'), [Text.Encoding]::UTF8)
  $rows = [regex]::Matches($app, '(?m)^\s+([a-z]{2}): \{ name: .*?\bpop: (\d+),\s*gr: ([\d.]+)')
  if ($rows.Count -ne 55) { throw "app.js: $($rows.Count) countries with a population, expected 55" }
  $years = ($Day - [datetime]::new(2025, 7, 1, 0, 0, 0, [DateTimeKind]::Utc)).TotalDays / 365.25
  $out = @{}
  foreach ($row in $rows) {
    $people = [double]::Parse($row.Groups[2].Value, $inv)
    $rate = [double]::Parse($row.Groups[3].Value, $inv)
    $since = $years
    $own = if ($bank) { $bank.($row.Groups[1].Value) } else { $null }
    if ($own -and [double]$own.pop -gt 0 -and $null -ne $own.popGrowth -and [int]$own.popYear -gt 2018) {
      $people = [double]$own.pop
      $rate = [double]$own.popGrowth / 100
      $since = $years - ([int]$own.popYear - 2025)
    }
    $out[$row.Groups[1].Value] = $people * [Math]::Pow(1 + $rate, $since)
  }
  return $out
}

# Everyone in the 55 countries on a day.
function Get-AfricaPopulation([string]$Root, [datetime]$Day) {
  $sum = 0.0
  foreach ($n in (Get-CountryPeople $Root $Day).Values) { $sum += $n }
  return $sum
}

# $Words: one language's block. $Links: ordered list of @{ head; text; href } for "What you
# can do here". $Stories: list items (HTML) for "In today's paper". $Languages: @{ name;
# href; code } of every edition.
function Get-AboutBody {
  param($Words, [int]$StoryCount, [int]$LanguageCount, $Links, $Stories, $Languages, [string]$BaseUrl, [string]$CorrectionsUrl)
  $e = { param($s) [Net.WebUtility]::HtmlEncode([string]$s) }
  $green = 'var(--c-66bb6a,var(--green-bright,#66bb6a))'
  $ink = 'var(--c-f2f0ed,var(--text,#f2f0ed))'
  $soft = 'var(--c-a8a39d,var(--text-muted,#a8a39d))'
  $rule = 'var(--c-2c2c2c,var(--rule,#2c2c2c))'
  $serif = "'Playfair Display','Playfair','Playfair Georgia','Playfair Noto',Georgia,'Times New Roman',serif"
  $css = "h1:has(+ .ab){margin:30px 0 8px;font:650 16px/1.3 system-ui,-apple-system,'Segoe UI',sans-serif;letter-spacing:0;color:$green}.ip:has(.ab) #ip-title{margin:0 0 8px;font:650 16px/1.3 system-ui,-apple-system,'Segoe UI',sans-serif;color:$green}.ab{max-width:720px}" +
    ".ab .ab-lead{margin:0 0 14px;max-width:none;font:700 clamp(27px,6.4vw,40px)/1.18 $serif;letter-spacing:0;word-spacing:0;color:$ink;font-variant-numeric:lining-nums;text-wrap:balance}" +
    ".ab .ab-h{margin:38px 0 12px;font:700 clamp(21px,3.2vw,26px)/1.25 $serif;color:$ink}" +
    ".ab .ab-facts{display:grid;grid-template-columns:repeat(2,1fr);margin:26px 0 0;padding:0;border-top:1px solid $rule}" +
    ".ab .ab-facts div{display:flex;flex-direction:column-reverse;justify-content:flex-end;padding:14px 0 16px;padding-inline-end:12px;border-bottom:1px solid $rule}" +
    ".ab .ab-facts dd{margin:0;font:700 34px/1.15 $serif;color:$green;font-variant-numeric:lining-nums}" +
    ".ab .ab-facts dt{margin:2px 0 0;font:400 15px/1.35 system-ui,-apple-system,'Segoe UI',sans-serif;color:$soft}" +
    "@media (min-width:700px){.ab .ab-facts{grid-template-columns:repeat(4,1fr)}}" +
    ".ab ul[class],.ab ol[class]{list-style:none;margin:0;padding:0}.ab li{margin:0;max-width:none}.ab .cc-photo{display:block;float:inline-end;width:112px;height:84px;margin:2px 0 2px 14px;margin-inline:14px 0;border-radius:8px;overflow:hidden;background:$rule}.ab .cc-photo img{display:block;width:100%;height:100%;object-fit:cover}" +
    ".ab .ab-rows a{display:block;min-height:44px;padding:13px 0;border-bottom:1px solid $rule;color:inherit;text-decoration:none;font:400 16px/1.45 system-ui,-apple-system,'Segoe UI',sans-serif}" +
    ".ab .ab-rows li:first-child a{border-top:1px solid $rule}" +
    ".ab .ab-rows b{display:block;font-weight:650;font-size:17.5px;color:$green}.ab .ab-rows a:hover b,.ab .ab-rows a:focus-visible b{text-decoration:underline}" +
    ".ab .ab-steps{counter-reset:s}.ab .ab-steps li{counter-increment:s;display:grid;grid-template-columns:34px 1fr;padding:10px 0;font:400 17px/1.55 system-ui,-apple-system,'Segoe UI',sans-serif}" +
    ".ab .ab-steps li::before{content:counter(s);font:700 26px/1.05 $serif;color:$green;font-variant-numeric:lining-nums}" +
    ".ab .ab-steps b{color:$ink;font-weight:650}" +
    ".ab .ab-today a{display:flow-root;min-height:72px;padding:13px 0;border-bottom:1px solid $rule;color:$ink;text-decoration:none;font:650 17px/1.4 system-ui,-apple-system,'Segoe UI',sans-serif}" +
    ".ab .ab-today li:first-child a{border-top:1px solid $rule}.ab .ab-today a:hover,.ab .ab-today a:focus-visible{color:$green}" +
    ".ab .ab-today .rel-topic{display:block;margin:0 0 3px;font:500 14px/1.3 system-ui,-apple-system,'Segoe UI',sans-serif;color:$green;letter-spacing:0;text-transform:none}" +
    ".ab .ab-langs{display:flex;flex-wrap:wrap;gap:0 20px}.ab .ab-langs a,.ab .ab-mail a{display:inline-flex;align-items:center;min-height:44px;color:$green}" +
    ".ab .ab-mail{display:flex;flex-wrap:wrap;gap:0 22px;margin:0}"
  $facts = "<div><dt>$(& $e $Words.f1)</dt><dd>55</dd></div><div><dt>$(& $e $Words.f2)</dt><dd>$StoryCount</dd></div>" +
    "<div><dt>$(& $e $Words.f3)</dt><dd>$LanguageCount</dd></div><div><dt>$(& $e $Words.f4)</dt><dd>$(& $e $Words.free)</dd></div>"
  $rows = ($Links | ForEach-Object { "<li><a href=""$($_.href)""$(if ($_.href -match 'whatsapp') { ' rel="me noopener"' })><b>$(& $e $_.head)</b>$(& $e $_.text)</a></li>" }) -join ''
  $steps = (1..4 | ForEach-Object { "<li><span><b>$(& $e $Words."s$_")</b> $(& $e $Words."s${_}t")</span></li>" }) -join ''
  $langs = ($Languages | ForEach-Object { "<li><a href=""$($_.href)"" lang=""$($_.code)"" hreflang=""$($_.code)"">$(& $e $_.name)</a></li>" }) -join ''
  $today = if ($Stories) { "<h2 class=""ab-h"">$(& $e $Words.today)</h2><ul class=""ab-today"">$($Stories -join '')</ul>" } else { '' }
  return @"
<div class="ab"><style>$css</style>
<p class="ab-lead">$(& $e $Words.lead)</p>
<p>$(& $e $Words.why)</p>
<dl class="ab-facts">$facts</dl>
$today
<h2 class="ab-h">$(& $e $Words.do)</h2><ul class="ab-rows">$rows</ul>
<h2 class="ab-h">$(& $e $Words.how)</h2><ol class="ab-steps">$steps</ol>
<h2 class="ab-h" id="languages">$(& $e $Words.langs)</h2><p>$(& $e $Words.langst)</p><ul class="ab-langs">$langs</ul>
<h2 class="ab-h">$(& $e $Words.wrong)</h2><p>$(& $e $Words.wrongt)</p>
<p class="ab-mail"><a href="mailto:hello@africanstreetjournal.com">hello@africanstreetjournal.com</a><a href="$CorrectionsUrl">$(& $e $Words.corr)</a></p>
</div>
"@
}
