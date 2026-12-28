# One language button on every generated page (Dec 2026).
#
# 24 Dec 2026: the button is the language's own name ("English", "Kiswahili") with no
# globe and no code, on phones too, and the menu is in two groups: the languages that
# carry all of Africa, and those that carry one region's stories.
#
# Readers had two or three places to change language: a "Languages" row that
# info-panel.js added inside the About menu, the "Read in" row in the footer of every
# English page, and on the front page its own language button as well. The owner asked
# for one place. Every page now carries one button in its masthead, the same one the
# front page shows (app.js langPicker), written into the page's HTML so it works with no
# script at all (Opera Mini, data saver). Each language links to this page's
# translation when there is one, otherwise to that edition's page for the country,
# otherwise to the edition's front page. The exchange rate and farming pages have twins in
# French, Portuguese, Swahili and Arabic (26 Dec 2026). Amharic, Hausa, Somali and isiZulu
# translate their own countries' stories only, so the menu says which countries.
#
# Dot-sourced by build-static-pages.ps1 (English pages) and build-lang-pages.ps1 (the
# editions). info-panel.js builds the same button on pages written before this file.

# The order the front page's menu uses.
$script:LangMenuOrder = @('fr', 'pt', 'sw', 'ar', 'am', 'ha', 'so', 'zu')

# Every edition that is published: one per file in data/i18n whose front page exists.
# pages: "code/slug" of each translated story, from data/pages-<code>.json.
function Get-LangEditionList([string]$Root) {
  $list = New-Object System.Collections.Generic.List[object]
  $files = @(Get-ChildItem -Path (Join-Path $Root 'data\i18n') -Filter '*.json' -ErrorAction SilentlyContinue)
  $files = @($files | Sort-Object { $i = [Array]::IndexOf($script:LangMenuOrder, $_.BaseName); if ($i -lt 0) { 99 } else { $i } }, Name)
  foreach ($f in $files) {
    $code = $f.BaseName
    $seg = $code; $name = ''; $dir = 'ltr'; $scope = @(); $label = ''
    try {
      $j = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8) | ConvertFrom-Json
      if ($j.path) { $seg = [string]$j.path }
      $name = [string]$j.name
      if ($j.dir) { $dir = [string]$j.dir }
      $scope = @($j.scope | Where-Object { $_ })
      try { $label = [string]$j.app.Language } catch { $label = '' }
    } catch {}
    if (-not (Test-Path (Join-Path (Join-Path $Root $seg) 'index.html'))) { continue }
    $set = New-Object System.Collections.Generic.HashSet[string]
    $pagesFile = Join-Path $Root "data\pages-$code.json"
    if (Test-Path $pagesFile) {
      try { foreach ($p in @(([IO.File]::ReadAllText($pagesFile, [Text.Encoding]::UTF8) | ConvertFrom-Json).pages)) { [void]$set.Add("$($p.code)/$($p.slug)") } } catch {}
    }
    # Its exchange rate and farming pages (country-guides.ps1): "rates", "rates/kes", "farming/ke".
    $guides = New-Object System.Collections.Generic.HashSet[string]
    foreach ($g in 'rates', 'farming', 'holidays', 'elections') {
      $gd = Join-Path (Join-Path $Root $seg) $g
      if (-not (Test-Path (Join-Path $gd 'index.html'))) { continue }
      [void]$guides.Add($g)
      foreach ($sub in @(Get-ChildItem -Path $gd -Directory)) { if (Test-Path (Join-Path $sub.FullName 'index.html')) { [void]$guides.Add("$g/$($sub.Name)") } }
    }
    $list.Add([pscustomobject]@{ guides = $guides; code = $code; seg = $seg; pages = $set; scope = $scope; name = $name; dir = $dir; label = $label; about = (Test-Path (Join-Path (Join-Path $Root $seg) 'about/index.html')) })
  }
  return , $list
}

# Which editions a country's stories are offered in ("Lire en francais" under the opening
# paragraph), read from the one list there is: EDITIONS in info-panel.js, which adds the line
# on pages written without it. Throws if the list no longer reads, so the line cannot
# quietly go missing.
function Get-ReadInList([string]$Root) {
  $js = [IO.File]::ReadAllText((Join-Path $Root 'info-panel.js'), [Text.Encoding]::UTF8)
  $list = New-Object System.Collections.Generic.List[object]
  $entry = [regex]"\{ code: '([a-z]{2})', path: '([a-z]+)', name: '[^']+', read: '([^']+)', dir: '(ltr|rtl)',(?: regional: true,)?\s*countries: \[([^\]]*)\]"
  foreach ($m in $entry.Matches($js)) {
    $codes = @([regex]::Matches($m.Groups[5].Value, '[a-z]{2}') | ForEach-Object { $_.Value })
    $list.Add([pscustomobject]@{ code = $m.Groups[1].Value; seg = $m.Groups[2].Value; read = [regex]::Unescape($m.Groups[3].Value); dir = $m.Groups[4].Value; countries = $codes })
  }
  if ($list.Count -lt 8) { throw "lang-menu.ps1: only $($list.Count) of the languages in info-panel.js could be read" }
  return , $list
}

# The line itself, for one story: a link to each translation it has in a language of its
# country. $Path is "code/slug"; $Editions is Get-LangEditionList, $ReadIn is Get-ReadInList.
function Get-ReadInLine($Editions, $ReadIn, [string]$Path, [string]$BaseUrl) {
  $country = $Path.Substring(0, 2)
  $links = foreach ($r in $ReadIn) {
    if ($r.countries -notcontains $country) { continue }
    $has = $false
    foreach ($e in $Editions) { if ($e.code -eq $r.code -and $e.pages.Contains($Path)) { $has = $true } }
    if (-not $has) { continue }
    $arrow = if ($r.dir -eq 'rtl') { '&larr;' } else { '&rarr;' }
    "<a href=""$BaseUrl/$($r.seg)/$Path/"" lang=""$($r.code)"" hreflang=""$($r.code)"" dir=""$($r.dir)"">$([Net.WebUtility]::HtmlEncode($r.read)) $arrow</a>"
  }
  $links = @($links | Where-Object { $_ })
  if (-not $links.Count) { return '' }
  return '<p class="meta asj-lang-note">' + ($links -join '') + '</p>'
}

# The button. $Path is the page's address under the site root without slashes:
# "ke/<slug>" for a story, "ke" for a country page, "" for any other page.
# $SelfUrl is this page's own address and $EnglishUrl its English original (the same
# address on an English page). $CountryName turns a country code into a name for the
# regional editions' notes.
function Get-LangMenu {
  param(
    $Editions,
    [string]$Current = 'en',
    [string]$Path = '',
    [string]$SelfUrl = '',
    [string]$EnglishUrl = '',
    [string]$BaseUrl = '',
    [string]$Label = 'Language',
    [string]$AllLabel = 'All of Africa',
    [string]$RegionalLabel = 'Regional news',
    [scriptblock]$CountryName = { param($c) $c.ToUpper() }
  )
  if (-not $Editions -or -not $Editions.Count) { return '' }
  $enc = { param($s) [Net.WebUtility]::HtmlEncode([string]$s) }
  $cc = if ($Path -match '^([a-z]{2})(/|$)') { $Matches[1] } else { '' }
  $isStory = $Path -match '^[a-z]{2}/[a-z0-9-]+$'
  if (-not $Label) { $Label = 'Language' }
  if (-not $AllLabel) { $AllLabel = 'All of Africa' }
  if (-not $RegionalLabel) { $RegionalLabel = 'Regional news' }

  $items = New-Object System.Collections.Generic.List[string]
  $curName = 'English'
  $mark = if ($Current -eq 'en') { ' aria-current="true"' } else { '' }
  $enHref = if ($Current -eq 'en' -and $SelfUrl) { $SelfUrl } elseif ($EnglishUrl) { $EnglishUrl } else { "$BaseUrl/" }
  $items.Add("<p class=""asj-lang-h"">$(& $enc $AllLabel)</p>")
  $items.Add("<a href=""$enHref"" lang=""en"" hreflang=""en"" data-lang=""en""$mark><span>English</span></a>")
  $grouped = $false
  foreach ($e in @(@($Editions | Where-Object { -not @($_.scope).Count }) + @($Editions | Where-Object { @($_.scope).Count }))) {
    if (-not $e.name) { continue }
    $regional = @($e.scope).Count -gt 0
    if ($regional -and -not $grouped) { $grouped = $true; $items.Add("<p class=""asj-lang-h"">$(& $enc $RegionalLabel)</p>") }
    if ($e.code -eq $Current) {
      $curName = $e.name
      $href = if ($SelfUrl) { $SelfUrl } else { "$BaseUrl/$($e.seg)/" }
      $mark = ' aria-current="true"'
    } else {
      $mark = ''
      if ($isStory -and $e.pages.Contains($Path)) { $href = "$BaseUrl/$($e.seg)/$Path/" }
      elseif ($Path -eq 'about' -and $e.about) { $href = "$BaseUrl/$($e.seg)/about/" }
      elseif ($Path -and $e.guides -and $e.guides.Contains($Path)) { $href = "$BaseUrl/$($e.seg)/$Path/" }
      elseif ($cc -and (-not $regional -or $e.scope -contains $cc)) { $href = "$BaseUrl/$($e.seg)/$cc/" }
      else { $href = "$BaseUrl/$($e.seg)/" }
    }
    $note = ''
    if ($regional) { $note = '<small>' + (& $enc ((@($e.scope | ForEach-Object { & $CountryName $_ })) -join ', ')) + '</small>' }
    $items.Add("<a href=""$href"" lang=""$($e.code)"" hreflang=""$($e.code)"" data-lang=""$($e.code)""$mark><span dir=""$($e.dir)"">$(& $enc $e.name)</span>$note</a>")
  }
  return "<details class=""asj-lang""><summary aria-label=""$(& $enc $Label): $(& $enc $curName)""><span class=""asj-lang-name"" lang=""$Current"">$(& $enc $curName)</span></summary><div class=""asj-lang-menu"">$($items -join '')</div></details>"
}
