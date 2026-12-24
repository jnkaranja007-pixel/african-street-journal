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
