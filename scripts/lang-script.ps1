# Letters that do not belong in a translation (24 Dec 2026).
#
# The free Gemini model sometimes breaks off inside a word and carries on in another
# alphabet: Hebrew, Hindi, Chinese or Russian letters in the middle of an Amharic word, or
# an English word joined to an Amharic one ("manifesto" + an ending). The other checks in
# translate-briefs.ps1 count numbers, paragraphs and the share of letters in the right
# script, so a few wrong letters in a long story passed. On 24 Dec 2026, 220 of the 523
# live Amharic story pages had at least one such word, and every other edition had some.
#
# Get-StrayWord returns the first such word in a text, or '' when there is none:
#   - a letter that is neither Latin nor in the language's own script, unless the English
#     original has the same word (a quotation, a name);
#   - for a language with its own script, an English word joined to a word in that script,
#     unless it is an abbreviation (IMF) or a name the English original also has (UNESCO,
#     Facebook): those take Amharic and Arabic prefixes and endings in the press too.
# It says nothing about meaning or grammar. Only a reader of the language can judge those.
#
# Dot-sourced by translate-briefs.ps1 (rejects the story and tries it again),
# build-lang-pages.ps1 (no page, and pages already out go to the English story) and
# build-lang-data.ps1 (the front page shows the story in English).
# ASCII only, like every script here: letters are written as \u ranges.

# Latin with its accents and the phonetic letters Hausa and others use.
$script:StrayLatin = 'A-Za-z\u00AA\u00B5\u00BA\u00C0-\u024F\u0250-\u02FF\u1E00-\u1EFF\u2C60-\u2C7F\uA720-\uA7FF\uFB00-\uFB06'
# The scripts of the editions that do not use Latin letters.
$script:StrayOwn = @{
  am = '\u1200-\u139F\u2D80-\u2DDF\uAB00-\uAB2F'
  ar = '\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF'
}

function Get-StrayWord([string]$Text, [string]$Lang, [string]$English = '') {
  if (-not $Text) { return '' }
  $own = [string]$script:StrayOwn[$Lang]
  $latin = $script:StrayLatin
  $foreign = '[\p{L}-[' + $latin + $own + ']]'
  # Nearly every text is clean: look once at the whole of it before going word by word.
  if (-not [regex]::IsMatch($Text, $foreign) -and
      (-not $own -or -not [regex]::IsMatch($Text, "[$own]\p{M}*[$latin]|[$latin]\p{M}*[$own]"))) { return '' }
  foreach ($m in [regex]::Matches($Text, '[\p{L}\p{M}]+')) {
    $w = $m.Value
    if ([regex]::IsMatch($w, $foreign)) {
      # Akan and Ewe names are often typed with the Greek epsilon in place of the Latin one.
      if (-not $own -and [regex]::IsMatch($w, '^\p{Lu}.') -and -not [regex]::IsMatch($w.Replace([string][char]0x03B5, 'e'), $foreign)) { continue }
      if ($English -and $English.IndexOf($w, [StringComparison]::Ordinal) -ge 0) { continue }
      return $w
    }
    if ($own -and [regex]::IsMatch($w, "[$own]") -and [regex]::IsMatch($w, "[$latin]")) {
      foreach ($run in [regex]::Matches($w, "[$latin]+")) {
        $r = $run.Value
        if ($r -ceq $r.ToUpperInvariant()) { continue }
        if ($r -cne $r.ToLowerInvariant() -and $English -and $English.IndexOf($r, [StringComparison]::Ordinal) -ge 0) { continue }
        return $w
      }
    }
  }
  return ''
}

# The same for a whole story: a stored translation or the model's answer ($Story) against
# its English original ($En, optional). Both have headline, dek, why and paragraphs.
function Get-StoryStrayWord($Story, [string]$Lang, $En = $null) {
  $text = (@($Story.headline, $Story.dek, $Story.why) + @($Story.paragraphs) | ForEach-Object { [string]$_ }) -join "`n"
  $english = if ($En) { (@($En.headline, $En.dek, $En.why) + @($En.paragraphs) | ForEach-Object { [string]$_ }) -join "`n" } else { '' }
  return (Get-StrayWord $text $Lang $english)
}

# Countries whose names are easily taken for one another (26 Dec 2026). The Hausa edition
# told a story about Chad's army as Niger's, and the Arabic one gave a story from Guinea
# to Equatorial Guinea; numbers, paragraphs and letters were all in order, so both ran.
# en: the name to look for in the English headline and dek; any: every English form that
# lets the name stand in the translation.
$script:EasilySwapped = [ordered]@{
  gq = @{ en = 'Equatorial Guinea'; any = 'Equatorial Guinea|Equatoguinean|Malabo|Bata' }
  gw = @{ en = 'Guinea-Bissau'; any = 'Bissau' }
  ss = @{ en = 'South Sudan'; any = 'South Sudan' }
  gn = @{ en = ''; any = 'Guinea|Conakry' }
  ng = @{ en = 'Nigeria'; any = 'Nigeria|Naira|Lagos|Abuja' }
  ne = @{ en = 'Niger'; any = 'Niger(?!ia)|Niamey' }
  td = @{ en = 'Chad'; any = 'Chad|Djamena' }
  mr = @{ en = ''; any = 'Mauritania|Nouakchott' }
}
function Get-FoldedName([string]$Text) {
  $flat = [regex]::Replace($Text.Normalize([Text.NormalizationForm]::FormD), '\p{Mn}|[\u2019\u02BC''`-]', '')
  return $flat.ToLowerInvariant()
}

# The first country a translation gets wrong, or ''. $Names is the "countries" table of
# data/i18n/<lang>.json. Two ways to be wrong: Chad, Niger or Nigeria stands in the
# English headline or dek and nowhere in the translation; or the translation names one
# of the countries above and the English never does. $Own is the country the story is
# filed under: a translation may name it to place a town or a club.
function Get-SwappedCountry($Story, $En, $Names, [string]$Own = "") {
  if (-not $Names) { return '' }
  $text = (@($Story.headline, $Story.dek, $Story.why) + @($Story.paragraphs) | ForEach-Object { [string]$_ }) -join "`n"
  $lead = ([string]$En.headline) + "`n" + ([string]$En.dek)
  $english = (@($En.headline, $En.dek, $En.why) + @($En.paragraphs) | ForEach-Object { [string]$_ }) -join "`n"
  $flat = Get-FoldedName $text
  foreach ($code in 'td', 'ne', 'ng') {
    $rule = $script:EasilySwapped[$code]
    if (-not [regex]::IsMatch($lead, '(?<![\p{L}-])' + $rule.en + '(?!\p{L})')) { continue }
    $found = $false
    foreach ($name in @([string]$Names.$code, [string]$rule.en)) {
      # Arabic joins "to" and "and" to the article, so the article is left out.
      $stem = (Get-FoldedName $name) -replace '^\u0627\u0644', '' -replace '^i(?=[a-z]{4})', ''
      if ($stem.Length -gt 4) { $stem = $stem.Substring(0, $stem.Length - 1) }
      if ($stem -and $flat.IndexOf($stem, [StringComparison]::Ordinal) -ge 0) { $found = $true; break }
    }
    if (-not $found) { return "$($rule.en) is missing" }
  }
  # Longer names first, each taken out once read: "Guinea" is also inside two others.
  $left = $text
  foreach ($code in $script:EasilySwapped.Keys) {
    $name = [string]$Names.$code
    if ($name.Length -lt 4) { continue }
    $pattern = '(?<!\p{L})' + [regex]::Escape($name) + '(?!\p{L})'
    if (-not [regex]::IsMatch($left, $pattern)) { continue }
    $left = [regex]::Replace($left, $pattern, ' ')
    if ($code -ne $Own -and -not [regex]::IsMatch($english, $script:EasilySwapped[$code].any)) { return "$name is not in the English" }
  }
  return ''
}

# One line for the translator: what this language calls the countries that get mixed up.
function Get-CountryNameLine($Names) {
  if (-not $Names) { return '' }
  $pairs = @(foreach ($p in @('td=Chad', 'ne=Niger', 'ng=Nigeria', 'gn=Guinea', 'gq=Equatorial Guinea', 'gw=Guinea-Bissau', 'ml=Mali', 'mw=Malawi', 'mr=Mauritania', 'mu=Mauritius', 'sd=Sudan', 'ss=South Sudan', 'cg=Congo Republic', 'cd=DR Congo')) {
    $code, $english = $p -split '=', 2
    if ([string]$Names.$code) { "$english = $([string]$Names.$code)" }
  })
  if (-not $pairs.Count) { return '' }
  return 'Never swap one country for another. Country names (change an ending or a prefix only as grammar needs): ' + ($pairs -join '; ') + '.'
}

# A translation that lost its accents, or whose accents came through a wrong encoding
# (26 Dec 2026). Seven of 217 French stories had not one accent ("l'hopital", "derobe"),
# and one had "partage" with its last letter broken in two. French and Portuguese carry an
# accent on about four letters in a hundred; the fewest in any sound story was 1.3.
function Get-SpellingFault($Story, [string]$Lang) {
  $text = (@($Story.headline, $Story.dek, $Story.why) + @($Story.paragraphs) | ForEach-Object { [string]$_ }) -join "`n"
  if ($text -cmatch '\u00C3[\u0080-\u00BF\u2013-\u2026\u0152\u0153\u0160\u0161\u0178\u017D\u017E\u0192\u02C6\u02DC\u20AC\u2122]|\u00E2\u20AC') { return 'broken letters' }
  if ($Lang -ne 'fr' -and $Lang -ne 'pt') { return '' }
  $letters = [regex]::Matches($text, '\p{L}').Count
  if ($letters -lt 200) { return '' }
  $marked = [regex]::Matches($text, '[\u00C0-\u00FF\u0152\u0153]').Count
  if ($marked / $letters -lt 0.007) { return 'the accents are missing' }
  return ''
}

# Figures and marks that must not be cut at the end of a line (28 Dec 2026). A French headline
# on a phone read "La RD Congo enregistre 7", and "025 morts d'Ebola" under it. French writes
# 7 025, and a space before : ; ? ! % and inside its quotation marks; the translator types
# plain spaces there. The page gets spaces that hold (U+00A0). The stored translation keeps
# the plain ones, for the checks and the voice.
function ConvertTo-Unbroken([string]$Text, [string]$Lang) {
  if (-not $Text) { return $Text }
  $hold = [string][char]0x00A0
  $Text = [regex]::Replace($Text, '(?<![\d.,])\d{1,3}(?: \d{3})+(?!\d)', { param($m) $m.Value.Replace(' ', [string][char]0x00A0) })
  if ($Lang -eq 'fr') {
    $Text = [regex]::Replace($Text, ' (?=[:;?!%\u00BB])', $hold)
    $Text = $Text.Replace([string][char]0x00AB + ' ', [string][char]0x00AB + $hold)
  }
  return $Text
}
function Set-StoryUnbroken($Story, [string]$Lang) {
  foreach ($f in 'headline', 'dek', 'why') { if ($Story.$f) { $Story.$f = ConvertTo-Unbroken ([string]$Story.$f) $Lang } }
  if ($Story.paragraphs) { $Story.paragraphs = @($Story.paragraphs | ForEach-Object { ConvertTo-Unbroken ([string]$_) $Lang }) }
}
