<#
.SYNOPSIS
  Write the small copies of the site's code that readers download.

.DESCRIPTION
  app.js, styles.css and the rest are written for the people who edit them: a third of what
  a phone downloaded was notes and indentation (27 Dec 2026). This writes a copy of each
  beside it, app.min.js and so on, with the comments, the indentation and the spaces
  nobody needs taken out. Nothing is renamed or rewritten, so an error in a reader's
  browser still names a function you can find.

  Edit app.js, never app.min.js. Then run this, and commit both. The Checks fail when a
  small copy does not match its full file, and when it would not do the same thing.

.PARAMETER Check
  Write nothing; fail when a small copy is out of date.
#>
param([switch]$Check)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$files = 'app.js', 'styles.css', 'story-kit.js', 'info-panel.js', 'reader-tools.js', 'converter.js',
  'fx-trend.js', 'country-sidebar.js', 'atlas.js', 'markets/markets.js', 'markets/markets.css'

# C# because the reader has to look at every character: PowerShell needs a minute for app.js,
# this a moment. Strings, templates and patterns are copied as they are.
if (-not ('AsjShrink' -as [type])) {
  Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Text;
public static class AsjShrink {
  static bool Word(char c) { return char.IsLetterOrDigit(c) || c == '_' || c == '$' || c == '\\' || c > 127; }
  static readonly HashSet<string> BeforePattern = new HashSet<string>(new[] {
    "return","typeof","case","in","of","delete","void","throw","new","else","do","instanceof","yield","await" });
  // Copy a quoted string; i is on the opening quote, the answer is just past the closing one.
  static int Quoted(string t, int i, StringBuilder o) {
    char q = t[i]; int s = i++;
    while (i < t.Length && t[i] != q) {
      if (t[i] == '\n') throw new Exception("a string runs over the end of its line: " + t.Substring(s, Math.Min(60, t.Length - s)));
      i += t[i] == '\\' ? 2 : 1;
    }
    if (i >= t.Length) throw new Exception("a string never ends");
    o.Append(t, s, ++i - s);
    return i;
  }
  static int Pattern(string t, int i, StringBuilder o) {
    int s = i++; bool set = false;
    while (true) {
      if (i >= t.Length || t[i] == '\n') throw new Exception("a pattern never ends: " + t.Substring(s, Math.Min(60, t.Length - s)));
      char c = t[i];
      if (c == '\\') { i += 2; continue; }
      if (c == '[') set = true; else if (c == ']') set = false;
      i++;
      if (c == '/' && !set) break;
    }
    while (i < t.Length && char.IsLetter(t[i])) i++;
    o.Append(t, s, i - s);
    return i;
  }
  // One gap between two pieces of code: a line end stays (JavaScript may lean on it), a
  // space stays only where taking it out would join two words or make another sign.
  static void Gap(StringBuilder o, bool line, char next, bool css) {
    if (o.Length == 0) return;
    char p = o[o.Length - 1];
    if (p == '\n') return;
    if (css) {
      if (p == '{' || p == '}' || p == ';' || (line && p == ',')) return;
      o.Append(line ? '\n' : ' ');
      return;
    }
    if (line) { o.Append('\n'); return; }
    if ((Word(p) && Word(next)) || (p == '+' && next == '+') || (p == '-' && (next == '-' || next == '>')) || p == '/' || next == '/'
        || (p == '<' && next == '!') || (char.IsDigit(p) && next == '.')) o.Append(' ');
  }
  public static string Css(string t) {
    StringBuilder o = new StringBuilder(t.Length);
    int i = 0; bool gap = false, line = false;
    while (i < t.Length) {
      char c = t[i];
      if (c == ' ' || c == '\t' || c == '\n') { gap = true; line |= c == '\n'; i++; continue; }
      if (c == '/' && i + 1 < t.Length && t[i + 1] == '*') {
        int e = t.IndexOf("*/", i + 2, StringComparison.Ordinal);
        if (e < 0) throw new Exception("a comment never ends");
        i = e + 2; continue;
      }
      if (gap) { Gap(o, line, c, true); gap = line = false; }
      if (c == '"' || c == '\'') { i = Quoted(t, i, o); continue; }
      o.Append(c); i++;
    }
    return o.Append('\n').ToString();
  }
  public static string Js(string t) {
    StringBuilder o = new StringBuilder(t.Length);
    Stack<char> open = new Stack<char>(); // '`' inside a template, 't' a hole in one, '{' a block
    int i = 0; bool gap = false, line = false, pattern = true;
    while (i < t.Length) {
      char c = t[i];
      if (open.Count > 0 && open.Peek() == '`') {
        if (c == '\\') { o.Append(t, i, 2); i += 2; }
        else if (c == '`') { o.Append(c); open.Pop(); pattern = false; i++; }
        else if (c == '$' && i + 1 < t.Length && t[i + 1] == '{') { o.Append("${"); open.Push('t'); pattern = true; i += 2; }
        else { o.Append(c); i++; }
        continue;
      }
      if (c == ' ' || c == '\t' || c == '\n') { gap = true; line |= c == '\n'; i++; continue; }
      if (c == '/' && i + 1 < t.Length && t[i + 1] == '/') { while (i < t.Length && t[i] != '\n') i++; gap = true; continue; }
      if (c == '/' && i + 1 < t.Length && t[i + 1] == '*') {
        int e = t.IndexOf("*/", i + 2, StringComparison.Ordinal);
        if (e < 0) throw new Exception("a comment never ends");
        line |= t.IndexOf('\n', i, e - i) >= 0; gap = true; i = e + 2; continue;
      }
      if (gap) { Gap(o, line, c, false); gap = line = false; }
      if (c == '"' || c == '\'') { i = Quoted(t, i, o); pattern = false; continue; }
      if (c == '`') { o.Append(c); open.Push('`'); i++; continue; }
      if (c == '/' && pattern) { i = Pattern(t, i, o); pattern = false; continue; }
      if (Word(c)) {
        int s = i;
        while (i < t.Length && Word(t[i])) i++;
        o.Append(t, s, i - s);
        pattern = BeforePattern.Contains(t.Substring(s, i - s));
        continue;
      }
      o.Append(c); i++;
      if (c == '{') { open.Push('{'); pattern = true; }
      else if (c == '}') { if (open.Count == 0) throw new Exception("a } too many"); open.Pop(); pattern = true; }
      else pattern = c != ')' && c != ']';
    }
    if (open.Count > 0) throw new Exception("something opened is never closed");
    return o.Append('\n').ToString();
  }
}
'@
}

$utf8 = New-Object System.Text.UTF8Encoding($false)
$late = @(); $before = 0; $after = 0
foreach ($f in $files) {
  $text = [IO.File]::ReadAllText((Join-Path $root $f), $utf8).Replace("`r`n", "`n")
  $small = if ($f -like '*.css') { [AsjShrink]::Css($text) } else { [AsjShrink]::Js($text) }
  $out = Join-Path $root ($f -replace '\.(js|css)$', '.min.$1')
  $has = if (Test-Path $out) { [IO.File]::ReadAllText($out, $utf8).Replace("`r`n", "`n") } else { '' }
  $before += $text.Length; $after += $small.Length
  if ($has -cne $small) {
    if ($Check) { $late += $f } else { [IO.File]::WriteAllText($out, $small, $utf8); Write-Host "[shrink] wrote $($f -replace '\.(js|css)$', '.min.$1')" }
  }
}
if ($late.Count) {
  Write-Host "[shrink] FAIL: the small copy is behind for $($late -join ', '). Run scripts/shrink-code.ps1 and commit the .min files." -ForegroundColor Red
  exit 1
}
Write-Host ("[shrink] OK - {0} files, {1:N0} characters down to {2:N0}" -f $files.Count, $before, $after)
exit 0
