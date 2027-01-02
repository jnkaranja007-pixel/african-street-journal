# What the night shift must know about this codebase

Day sessions keep this file current. Read it at the start of every run.

## How the site works

- The African Street Journal (africanstreetjournal.com) covers all 55 African countries.
  It is a static site served by GitHub Pages from `main` of
  jnkaranja007-pixel/african-street-journal (a public repository).
- The desk is `.github/workflows/update-news.yml`. It runs PowerShell 7 (pwsh) scripts
  in `scripts/` on GitHub Actions. A Cloudflare Worker starts it at 01:40 and 02:40 UTC.
  The language run is `translate-edition.yml`. It starts after each successful desk run,
  including scheduled runs that skip. Checks is `check.yml`.
- English stories live at `<cc>/<slug>/index.html`, where `cc` is the country code.
- The language editions are `fr/`, `pt/`, `sw/`, `ar/`, `am/`, `ha/`, `soomaali/` and `zu/`.
  The Somali edition is `soomaali/`; `so/` is Somalia's English country folder.
  Language story pages are at `<lang>/<cc>/<slug>/index.html`.
- Page lists are kept in `data/pages-<lang>.json`, built by
  `scripts/build-lang-pages.ps1`. The meta tags `asj-story` (the article id) and
  `asj-published` identify a story.
- When the desk rewrites a repeated story's headline, the story moves to a new address.
  The old address becomes a `<meta http-equiv="refresh">` redirect page.
- AI costs come from OpenRouter. When credit runs out the desk dies quietly: the site still
  answers 200 but stops changing. The owner tops it up. An alarm fires at $4.
  - The API key also has its own monthly cap.
  - Credit is logged in the desk run as "OpenRouter credit remaining".
- Exchange listings (data/markets.json) come only from a scheduled task on the owner's PC
  (`scripts/refresh-markets-desktop.ps1`). AFX blocks GitHub and Cloudflare, so the GitHub
  "Refresh market data" job goes red once the file is 7 days old. Index levels do update.
- The Ask box is a Cloudflare Worker at ask.africanstreetjournal.com/ask. Every question
  costs a little credit.

## Bug classes that keep coming back

- **Dates.** Under pwsh 7, `ConvertFrom-Json` returns `[datetime]` objects, not strings.
  `[string]$x` or `.Substring(0,10)` on them leaks US-format dates.
  - Always normalise through `Get-IsoDay` or `Get-IsoInstant` in `scripts/story-shape.ps1`.
  - When testing, feed a real `[datetime]`.
- **Variable names.** PowerShell variable names ignore case. `$style` overwrote the global
  `$STYLE` prompt once, and no edition published. Parameters collide with locals too.
  Check a new name against existing globals case-insensitively.
- **Lists.** On pwsh 7.4, binding a `List[object]` to an `[object[]]` parameter, or
  wrapping it in `@()`, throws "Argument types do not match". In desk scripts, take
  collections untyped and enumerate them through the pipeline.
- **Math.** `[Math]::Min(85, $lat)` picks the int overload and rounds the double. Write
  `85.0`.
- **Text in scripts.** Every `.ps1`, every `.yml`, `tools/ask-desk/worker.js`,
  `info-panel.js`, `share.js` and `tools/stress/site-check.mjs` must stay pure ASCII.
  - Check with `LC_ALL=C grep -c '[^ -~]' <file>`, which must print 0, and look for
    control characters with `grep -nP '[^\x09\x0A\x0D\x20-\x7E]'`.
  - Typed backslash-u escapes can land as real characters. Write literal backslashes in
    perl replacements as `\x5c`.
- **Fixed dates in tests.** Bot refreshes replace data files (data/holidays.json keeps only
  this year and next). A test that names a fixed day in that data fails the desk's "Test
  assignment ranking" step and stops the edition (1 Jan 2027). Take test days from the file.
- **Line endings.** Some scripts are CRLF (`write-briefs.ps1`), others LF. Match the file.

## Rules for changes

- Never commit pages or data a build wrote locally: story folders, language folders,
  sitemaps, feeds, share images, desk data files, `static-pages.css` (it is generated).
  `data/lang-*.js` are tracked: never delete them.
- Front-end changes (`app.js`, `index.html`, CSS, `info-panel.js`, `share.js`, `sw.js`, page
  templates) need the asset version bumped by one everywhere it appears. It was 176 on
  15 Dec 2026; find the current one with `grep -o '?v=[0-9]*' index.html | sort -u`.
  The hand-edited places are index.html, markets/index.html, sw.js (`const V`), share.js,
  scripts/build-static-pages.ps1 and scripts/build-lang-pages.ps1; the other pages that
  carry it (about/, topics/, week-ahead/ and so on) are rebuilt from those scripts. The
  cloud clone is shallow, so old commits may be missing.
- Parse-check every `.ps1` you change with pwsh:
  `pwsh -NoProfile -Command '$e=$null; [void][System.Management.Automation.Language.Parser]::ParseFile("<file>",[ref]$null,[ref]$e); $e.Count'`
  The result must be 0.
- Never hand-edit published story text. Fix the desk code when the cause is a clear bug.
- Keep `googlebc22ba4dfce7c373.html` at the site root forever.
- Before changing a display font, check it has the Hausa hooked letters (U+0253, U+0257,
  U+0199, U+01B4) and the naira and cedi signs. Playfair Display v1 lacks them.
- In `index.html`, World Bank data in `data/app-data.js` overrides the inline
  `INVESTOR_INFO` for GDP and growth. Edit the right layer.

## Editorial line

- Balanced, Wall Street Journal style, with an African point of view. Never invent numbers.
- Casualty words never boost ranking. Routine harm is marked down. A violent story leads
  only when it changes who governs or how the economy runs.
- The standard lives in `scripts/wsj-standards.ps1`.
