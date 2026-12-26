# Handoff: The African Street Journal

Site: africanstreetjournal.com. Repo: `jnkaranja007-pixel/african-street-journal`.
GitHub Pages serves `main`, so **whatever is on `main` is live**.

## Start here (26 December 2026)

A new session on any computer needs only this repo: `git clone --depth 1` (200 MB to download, half a
minute; no login needed to read), then read `CLAUDE.md` (the owner's rules), this section, and
`DESIGN.md` before changing how anything looks. `git fetch --unshallow` brings the full history.
Do not use `--filter=blob:none`: it stopped with "unable to read sha1 file" on 26 December.

To write, sign in to GitHub on that computer as the repository's owner. Without a command-line
login, GitHub's own pages do it all: Add file, Upload files, and start a pull request.

**Live:** version 192 (`sw.js`, `const V`): 42 rate pages and 49 farming pages, in English and
since v188 in French, Portuguese, Swahili and Arabic (written by Language editions, not by
Rebuild pages), the file on all 55 country pages, and 218 stories with 218 different pictures.
`git log origin/main` and the Actions page show anything newer.

**What runs by itself (UTC)**

| When | Job |
|---|---|
| 01:40, again 02:40 | Update ASJ Desk writes the edition, started on the minute by the Cloudflare worker in `tools/asj-cron`; the second run, and GitHub's own late ones, stop if it is out |
| after the desk | Language editions, and Voice front-page stories, then Voice every story (about half an hour) |
| set for 06:43 and 23:17 | Refresh market data |
| set for 09:20 | Photo library: checks every story has its picture, adds new library photos |
| set for 09:30 | Data health; it opens an issue when a source goes stale |
| on a push to `main` | Checks; and Rebuild pages, when a file that builds pages changed |

GitHub often starts its own timed jobs three to seven hours late. That is normal.

A second session, in the cloud, checks each night's run and writes `reports/<date>.md` on the
branch `claude/night-shift`. Read the newest report first: it says what needs the owner.

**How to ship a change**

1. Branch from `origin/main`; the desk commits to `main` every night, so fetch first.
2. Front-end change: raise the version in `sw.js`, `index.html` and the static pages' links
   (`scripts/build-static-pages.ps1`, `scripts/build-lang-pages.ps1`, `guess/`, `markets/`,
   `share.js`). `grep -rn "v=192"` finds them.
3. Run the tests under "How to verify", and `scripts/test-front-lock.ps1`.
4. Open a pull request. Merge when every check is green (about ten minutes).
5. Rebuild pages runs by itself. If English page text changed, run Language editions by hand
   (Actions, Run workflow).
6. Look at the live site yourself, at 1280 by 550 and at phone size. Add `?notrack=1` so your
   visits are not counted.

**Next, in the order that helps readers most**

1. The translated stories read aloud too. Kokoro, the free voice, also speaks French and
   Brazilian Portuguese. A good free voice for Swahili and Arabic still has to be found, and its
   licence checked.
2. A native reader's look at the rate and farming pages in French, Portuguese, Swahili and
   Arabic. The words are in `data/guides.json`; nobody who speaks them has read them yet.
3. A shared Atlas link on a low laptop window keeps the country's name in view, so the foot of
   the map and its legend start below the window. The Atlas tab brings the whole map up
   (`showPanelStart` in `app.js`). Better: a smaller map that fits under the name.
4. News alerts. Telegram, browser notifications or email: each needs an account or a service
   only the owner can open. Text messages cost money for every reader.
5. Common names for ports in the app's Atlas, as the country pages have (`ports` in
   `data/guides.json`). The translations are keyed by today's names, so change both together.
6. Railways (`data/country-rail.json`) are 46 days old (limit 45): the OpenStreetMap step of
   "Update Food Prices and Railways" failed on 10 December. It was started again by hand on 26
   December, about 19:00 UTC, and takes up to two hours. Check on the Actions page that it went
   green; if it failed again, read its log.

**Unmerged work:** none. `test/market-sources` is a trial, not for merging.

**Waiting for the owner**

- Paste `tools/ask-desk/worker.js` into the Cloudflare worker `asj-ask` (the stricter fact check).
- The OpenRouter key's monthly cap (issue #15). When it runs out the desk moves to Google's free
  tier, which has not yet written a whole edition: read that edition by eye.
- Which alert service to open, if any.
- Whether `scripts/build-briefs.ps1`, the old writer nothing runs any more, can be deleted.

**Not yet checked:** Listen with real phone voices; Google's free tier writing a full edition.

**Readers who come back:** Cloudflare Web Analytics, Top pages: `/readers/new/`,
`/readers/returning/` and `/readers/regular/` (five or more days in the last 30). Each browser
counts once a day; no cookie, no account, nothing that names a person. Robots land in "new".
Opening the site once with `?notrack=1` takes that browser out of the count.

## What shipped (newest first)

| Commit | What |
|---|---|
| (26 Dec 2026, v192) | **Every story read aloud, free.** Until now the twelve front-page stories had a recording and the rest the phone's own voice. `.github/workflows/voice-all.yml` runs after the front page is recorded: up to four of GitHub's free machines share the day's other stories (`scripts/voice-all.py`, same voice and same rules for money and names as `voice-stories.py`). GitHub records at about twice speaking speed, so 150 stories take about half an hour. The files are **not** in the repository, because a day is about 50 MB and the site may hold 1 GB: they are files of a GitHub release named `audio-<date>`, a new one every four days, removed after 80 days. The site carries only `data/audio/<cc>.json`, one small list per country, which the Listen button reads (`findRecording` in `story-kit.js`). A story whose text changes is recorded again. A reading much too fast or slow for its words is thrown away. When a file will not play, the button falls back to the phone's voice. `ASJ_ASSET_VERSION` in `index.html`, which names the files the app loads later, had stayed at 177 and now goes up with the version. The files are reached at `ask.africanstreetjournal.com/audio/<date>/<file>.mp3`, handed out by the question desk's worker, because a release's own address carries the owner's account name. Tested on 26 December in Safari on a simulated iPhone 17 Pro (iOS 26.2) on two of GitHub's Macs: a release file plays and jumps ahead when its type is named, and does not play without it. |
| (26 Dec 2026, v191) | **Nothing jumps, and one sound at a time** (both asked for by the owner). (1) The country header is the same height for all 55 countries: `fitCountryHeader()` in `app.js` hides the region, then shortens the anthem, when a long name needs the line (a phone sets the name a little smaller), and each flag keeps its own shape on one top edge. (2) A story's photo has its place from the first moment: the list of photos came half a second after the stories, and on a phone the first headline then dropped by about 215px. (3) Until Playfair arrives, Georgia or Noto Serif stands in at Playfair's width (`size-adjust`, in `styles.css` and `build-static-pages.ps1`), so a headline keeps its lines. (4) The Listen button, the converter's long line, the population figure and the "?" button also wait in their places. (5) The anthem stops the reading voice, and a reading (`asj:sound` from `story-kit.js`) stops the anthem. Checks pages through all 55 at six sizes, holds the photos back three seconds, and tries both sounds. (6) **The number of people in Africa keeps itself up to date** (asked for by the owner): `scripts/build-economy.ps1`, which runs monthly, also fetches population and growth from the World Bank into `data/app-core.js`; the front page's counter, each country's figure and the About page's "more than {pop} billion" in nine languages (`Get-AfricaPopulation` in `about-page.ps1`) all read it. The old typed figures had the counter 75 million short. That job asks for all countries at once now: 3 seconds instead of 20 minutes. |
| (26 Dec 2026, v190) | **Markets by country** (asked for by the owner). A Country box above the two tables, the same one the Week ahead page has, narrows them to that country's own exchange and currency; the biggest movers step aside. The address carries the choice (`/markets/?country=ke`). 31 countries have no share index here and say so. Checks tries all 55. |
| (26 Dec 2026, v189) | **Share prices from the exchanges themselves, and the question desk's fact check tightened** (`fix/full-test-dec25`, written on 25 December, merged now). `scripts/update-markets.ps1` reads Lagos, Abidjan, Blantyre, Harare and Gaborone from their own sites, which answer GitHub; AFX is the backup and every page of it is read, not only the first 100 companies. Half lists, open sessions, older dates and changed units are refused (`scripts/test-markets.ps1`). The question desk's worker changed too (`tools/ask-desk/worker.js`, live as `asj-ask`): **merging does not put it live, the owner pastes it into Cloudflare.** (`tools/asj-cron` is not deployed; the live trigger is `tools/desk-trigger`, which already starts nothing when its address is opened.) Where the branch and v186 had fixed the same thing twice, v186's phone bars stayed; the Signals buttons keep v186's widths and now also let a long name take two lines. |
| (26 Dec 2026, v188) | **The rate and farming pages in four more languages, and links to them from the app.** `scripts/country-guides.ps1` now writes for a language edition too: `Set-GuideEdition` picks the language, its number style (French and Portuguese "1 234,5"), and right-to-left for Arabic. The words are in `data/guides.json` (`fr`, `pt`, `sw`, `ar`); crop, unit and most food names come from `data/i18n/<lang>.json`. `scripts/build-lang-pages.ps1` calls it, so Language editions writes 43 rate pages and 50 farming pages per language, links two of them at the top of every country page and lists them in the menu and sitemap. The pages name each other as translations, and only a page that is on disk is ever linked. The converter takes a decimal comma on those pages, and its bottom line no longer comes out scrambled in Arabic. In the app, Signals has a link under the planting calendar and one under the converter, in the reader's language where the page exists. English pages come out word for word as before (all 93 compared). A food name the World Food Programme adds shows in English until it is translated; `test-static-pages.ps1` prints a warning. |
| (25 Dec 2026, v187) | **Pages for what people search for, a count of readers who come back, and pages that rebuild themselves.** Google could read the stories but none of the money, farming or city facts: they are drawn by script behind a `#`. (1) `scripts/country-guides.ps1`, called by `build-static-pages.ps1`, now writes them as real pages every night: `/rates/<currency>/` for all 42 African currencies (converter, six weeks of history as a chart and as figures, common amounts both ways, neighbours' money), `/farming/<cc>/` for the 49 countries with an FAO calendar or WFP food prices, an index for each, and "At a glance" on all 55 country pages. Its words are in `data/guides.json`, currencies in `data/currencies.json`. Figures more than three years old are left out; city names carry no populations because the sources disagree by millions; ports get the names people use (`ports` in guides.json); food prices in Sudan show no dollar value because the official rate is far from the street's. Country pages are titled "Kenya news today". (2) **New and returning readers** (`data/analytics-config.js`, `/readers/`): the browser keeps its own list of days and never sends it; once a day it opens one of three tiny pages out of sight, so Cloudflare Web Analytics, Top pages, shows `/readers/new/`, `/readers/returning/` and `/readers/regular/` (five or more earlier days in 30). Robots land in new. They add page views, not visits. Do Not Track, Global Privacy Control and `?notrack=1` leave a reader out. The privacy page says so and has the switch. (3) **Rebuild pages** (`.github/workflows/rebuild-pages.yml`): a change to how pages are made used to wait for the night run; now it is live minutes after the merge. No model is called. (4) Opening a shared link no longer draws the browser's thick ring round Back, and the bars step aside there too (`focusQuietly` in app.js); pressing any key brings the ring back. |
| (25 Dec 2026, v186) | **Every screen in all eight languages, and five things for readers: Save, Listen, bigger text, Find a country, a map game.** (1) **Save** (`reader-tools.js`, loaded by the app and by `share.js` on every story page): the words go in localStorage, the photo in the cache `asj-saved-photos`, which `sw.js` keeps across versions. "Saved stories" in the Menu (`#saved`) opens without internet. (2) **Text size**, beside Save: three steps, the reader's choice only, normal by default. (3) **Listen to a list** (`app.js` `mountHearList`): a country's stories, or the first ten of Today's stories, read by the phone's own voice, with a bar holding pause, next and stop. (4) **/guess/**, one outline a day out of 55, five guesses; `guess/words.js` is made from `data/i18n`. (5) **Languages.** Signals, Atlas, the converter, notices and past stories no longer fall back to English: `data/i18n/<lang>.json` has `signals`, `places` and `money`, built into `data/lang-<lang>-words.js`; map names in Arabic (all 55) and Amharic (its seven countries); past stories and search in the reader's language (`data/earlier/<lang>/`). Arabic is lined up from the right throughout. `test-lang-words.ps1` fails when one language lacks a word another has. (6) **About** (`about-page.ps1`, `data/about.json`): the mission first, in nine languages, at `/about/` and `/<lang>/about/`. (7) **Menus.** Only one is ever open: the language button used to swallow the tap that would have closed Menu. Escape closes the thing on top and nothing behind it. (8) **Find a country** (`countryFinder` in `app.js`) had been in the code with no button since an old redesign. It opens from the count on a country page (15/55), the Menu and `/#find`; it knows names, capitals and other spellings in all nine languages. (9) **Version bump list** now includes `guess/index.html` and `share.js` (it loads `reader-tools.js` and `story-kit.js` by version). (10) **A lost file no longer leaves half a page.** The map, stories, styles, app or language file lost twice in a second is asked for until it answers, then the page opens again once (end of `index.html`). (11) **Computers.** The owner reads at 100% zoom in a window of about 1280 by 550, where the site "feels super large". The front page is one screen with nothing to scroll to; Signals has the phone's tabs, plus arrows, on every width; Atlas shows the whole map and its legend; the Wire's two rows of controls are one; headings and headers are lower on every page. `tools/stress/site-check.mjs` and `signals-fold.mjs` measure it. (12) **The top band** goes away while a page scrolls down and comes back on the way up, on every scrolling page and width (`barsStepAside` in `app.js`; `bar-away` in `info-panel.js` for the static pages). (13) **Pages no longer jump while they load**: the converter, the movers, and the Listen and Save row have their place kept; `/markets/` went from a shift of 0.75 to 0.001. |
| (24 Dec 2026, v185) | **A picture on every story, every night; the Atlas on one phone screen.** (1) 87 to 127 stories a night had no photo: the search gave up when its one candidate was turned down. `find-story-photos.ps1` now has the paper's own library to go to, `data/photo-library/<cc>.json`: 3,861 photos picked by eye, about 70 a country, before anything found by a machine (order and reasons in DESIGN.md). New photos are added daily (`build-photo-library.ps1`, `photo-library.yml`, daily at 09:20 UTC, five shares side by side; it uses only Google's free Gemma, so it takes nothing from the translations). It saves after each country, so its time limit loses nothing. "PerDay" in Google's refusals was not recognised; it is now. (2) The Atlas fits one phone screen in all 55 countries; its legend, layers and "Main road" are in all eight languages; labels keep off the lakes' and mountains' dots. A second free model now looks for strangers' faces alone; 22 live photos had one. "The" kept Seychelles at 2 photos; now 59. (2b) Found by testing the whole site: search takes "inflasion" and "mpesa"; 19 broken map names ("Yaound?") read right; Topics and the lists in all eight languages have pictures; one headline font on every page; no "-0.0%". (3) Share prices were 14 days old and hidden: the task "ASJ markets refresh" on the owner's PC last ran on 11 Dec. Refreshed by hand from a desktop; see "Listings without the PC". Slow services: nobody waits for a model past 28 minutes, and a second, short step in `update-news.yml` fills from the library whatever the first left (41 missing pictures: all filled in 1.2 minutes). The job may take 150 minutes. Photos added after the night's run reach the story pages through `photo-library.yml`, which builds them again when `count-late-photos.ps1` finds a page without its picture. (4) Weak connections: every script, style file and picture is asked for again when it does not come (`FILE_AGAIN` and `PICTURE_AGAIN` in `story-shape.ps1`, the head of `index.html`, `pictureAgain` in `app.js`); before, one lost file left an empty page. `sw.js`: when the site answers "busy" the reader gets their saved copy, and offline a page they never opened leads to that country in the app. A shared link in another language, and phones that report 3G, now get the picture (small files on 3G; none on Save-Data or 2G). Photos over 480 KB are left out. |
| (24 Dec 2026, v184) | **Search finds older stories; addresses, old links and 50m do what a reader means.** (1) The search box only read today's edition: "ruto" found nothing with 20 stories on him on the site. `build-static-pages.ps1` now writes `data/search/<monday>.json`, one small file a week for every kept story, and `weeks.json`; `app.js` loads the last four weeks when a reader stops typing (data saver: on a tap) and lists them under today's results. (2) Words match from their start, every word has to be in the story, countries answer to DRC, Ivory Coast and Cote d'Ivoire with or without marks (`searchStories`). (3) `#/xx` left the last country on screen and `#/constructor` opened a broken one: both are the front page now, and `#/kenya` works. (4) A shared link to a story that has left the edition goes to its own page, or says it has gone. (5) `50m`, `1.5k`, `2bn` in the converter. (6) A country whose data file has not arrived says "Not loaded yet", not 0 seaports. (7) Search in the menu; the Wire's filters in all eight languages. (8) `gemini-2.5-flash-lite` left the free translators: Google answers 404. The self-test covers 2, 3 and 5; `test-static-pages.ps1` checks every row of 1 has a page. |
| (24 Dec 2026, v183) | **A photo of its own for every story; translations that survive a spent model; phone motion.** (1) `scripts/find-story-photos.ps1` runs before the pages are built and writes `data/story-photos.json`; rules and reasons in DESIGN.md. (2) On 24 Dec the paid credit ran out, the desk fell back on Google's free `gemini-3.5-flash-lite` and used up its 500 requests a day, and French got 49 stories of 258. `translate-briefs.ps1` now has a row of free models and takes every country's first story first; `test-translate.ps1` plays that day out. (3) Bars step aside, tabs follow the finger, a story closes with a long pull (app.js, `glide`). (4) About opens with the owner's mission. |
| (this push) | **Signals links on a real iPhone, again (desktop, 10 Nov, v104).** The owner's iPhone screenshots (Kenya, Farmers, v102) showed links landing ~290px short, ~690px past, or not moving. The CI WebKit run passes, so the cause is one it cannot make: a tap that stops a page still gliding from a flick fires the link, then Safari applies the glide's stopping point after the jump, with no change in size, so the ResizeObserver hold never fired. While the hold lasts (8s, or until the reader touches the page), `scrollSignalsTo` now also puts the section back once any scroll settles (120ms quiet) and checks once more after the jump. `signals-jump.mjs` moves the page 600px down and 900px up after each tap, untouched, and expects the section back. The link row was 97% opaque: the text scrolling under it measured 22-30 against a 19 background on the screenshots, visible on an OLED screen; it is now solid `var(--bg)`. |
| (this push) | **Desk: stronger rewrites, off-country items turned away at fetch, Eritrea's own outlets (desktop, 9 Nov, v103).** (1) **Rewrites.** On the 9 Nov edition the writer's one style rewrite (gemini-2.5-flash-lite) fixed 29 of the 103 drafts it was sent back with; 74 went out still copying the source (31), restating the dek in the why line (24) or guessing (13). `write-briefs.ps1` now sends a story's rewrite, and any fact repair after it, to `-RewriteModel` / `ASJ_REWRITE_MODEL` (default `anthropic/claude-haiku-5.5`, $0.10/M in, $0.50/M out; `none` turns it off). That route sends no temperature (the model does not list one, and `require_parameters` would 404) and a schema without length/count limits (`Remove-SchemaLimits`; the checks after the call still apply every limit). A 401/402/403 disables OpenRouter as before; any other refusal sends rewrites back to the writer's model for the rest of the run. New metrics: `rewriteModel`, `rewriteCalls`, `rewriteRouteErrors`, and what was kept anyway: `keptStillCopying`, `keptWhyRestating`, `keptWhyGuessing`. `test-desk-harness.ps1` checks the routing and a refusing rewrite model. (2) **Why lines that guess** ("may", "could", "potentially"...) are no longer shown, on the site (`app.js` `whyGuesses`) or in static pages (`Test-WhyGuesses` in `story-shape.ps1`), as a why line that restates the dek already was not. (3) **Off-country items.** `fetch-news.ps1` now reads the article text before handing an item to the writer: an item whose opening names other countries and whose full text never names the desk's (`Get-NewsItemPlaceIssue`) is turned away and its slot refilled (up to 3 passes); a cluster that failed the country-link gate is kept until its article text is read, and turned away only if that text never names the country (a Libya Herald item on a Hungarian company's visit was lost before). `NEWS_EXTERNAL_COUNTRIES` gained the rest of the world (en/fr/pt/es names, demonyms, big cities; not Jordan, Nice, Sydney, Polish, English, Dubai, 'equateur'), and `NEWS_PLACE_NEUTRAL` the currencies ("United States dollars", "Chinese renminbi"... ZESA was dropped for them in simulation). On three desk feeds 11/286, 7/300 and 1/307 items were turned away, all correctly (Krakow, a Norway marathon, the Sao Paulo Grand Prix, the Melania series on Cabo Verde, AfDB releases on Ethiopia). (4) **Eritrea** had been stale 17.7 days: Shabait is marked `error` from the runners (it loads from a PC), so the desk skipped it and Eritrea had no national outlet. Added Awate (independent, diaspora) and Eritrea Focus (UK advocacy), both tier 3; `check-sources.ps1` now prints why a source errored. |
| (this push) | **Desk harness audit: corroboration, figures, dates, copying, repeat pages (desktop, 5 Nov).** Measured on the 14 editions to 5 Nov and that day's feed. (1) **Unrelated "additional sources".** `fetch-news.ps1` gathers a cluster by single links (`Test-SameNewsEvent`), so one generic report chains two events: about 56 of the 93 extra sources under 5 Nov's leads reported something else (Guinea's heatwave story cited Ronaldo's retirement), and each was cited under the story, went into the writer's packet as "additional evidence" and counted as corroboration. Once the lead is chosen, every member must now corroborate the lead itself (`Test-NewsCorroboration` in `news-ranking.ps1`: two title words, years aside; or title words plus shared figures (`Get-NewsFigureKeys`) making two; or an opening sharing 30% of words with a title word or seven words). The rest go back as a cluster of their own and compete as candidates. Each report is scored once (`_meter`; the meter costs about 0.45 s a call under PS 5.1, and a first version that re-scored after every split took 1109 s for five countries) and its figures read once (`_figureKeys`). Stats: `splitFromClusters`, each report counted once. Tests: 6 in `test-news-ranking.ps1`. (2) **Figures behind a currency letter** (K640, N4.5bn, P233 million) were never read on either side, as no boundary fell between letter and digit: 1 story in 16, 77 headlines; K640 billion from a source saying K64 billion passed. `Convert-NumberScanText` now splits them for scanning, and figures are compared by value as well as digits (`ConvertTo-NumberKey`, `Get-NumberReadings`): 25% from "2,5 %" and 1.5 million from 15 million fail; 2.5% from "2,5 %", 12 percent from 12% and 4.5 billion from "4,5 milliards" pass. On 73 of 5 Nov's stories it adds one flag, a real one: FNB Botswana "increased by P233 million", a difference the model worked out (the source gives P2.117bn and P1.884bn). A cached story is fact-checked again on a hit and rewritten if it fails. (3) **Days counted from today** (`Get-RelativeTimeWords`: today, yesterday, this/last/next week...; about 13 stories a day; quotes and names such as "USA Today" excepted) and **copied runs** (`Get-CopiedRuns`: 12 or more words as the source has them, outside quotation marks; about 1 English-source story in 5) are style issues: one rewrite naming the passage, never a lost story. `$STYLE` states both rules, so the story cache refills once. (4) **Same report, second page.** An outlet editing a headline changed the item id, and the report was written up again under a new address (9 times in 14 editions). `Get-RecentLeadIds` reads the last 4 archive editions; a lead address already published keeps its earlier id, so `build-static-pages` redirects the old page to the new one. (5) Metrics `draftsWithRelativeTime`, `draftsCopyingSource`, `earlierIdsKept`; the workflow uploads `desk-evidence` (feed-items.json, auto-briefs.json, desk-write.log; 14 days) so a questioned story can be checked against its own packet. Harness fixtures paraphrased (their "clean" drafts copied 14-word runs), one assert added. **Not done, in order of value:** suppress near-repeats of a story from the last few days (about 75 pairs in 14 editions, different addresses); catch lens hedges ("indicating", "suggesting"); a weekly corpus audit job; deterministic removal of a stock phrase left after the rewrite; "this initiative aims to" templates; source-diversity metrics. |
| (this push) | **Desk: a month in a story must come from its source (desktop, 5 Nov).** On 4 Nov "Ebola kills 5,103 in DR Congo" (Angola, `e9308991e0f7255e3d13`) said the figures were "as of March 11, 2026"; Folha 8's report (published 3 Nov) said only "ate a data" (to date). The number check passed it because `Get-ItemEvidenceText` includes the item's publication stamp, and 2026-11-03 (which pwsh renders `11/03/2026 18:36:30`) supplies both the 11 and the 2026; nothing checked "March". `Get-UngroundedMonths` in `write-briefs.ps1` now requires every month a draft names to be in the evidence: by name in English, French, Portuguese or Spanish (accents stripped), in a numeric date (`2026-11-03`; `03/11/2026` read both ways round), or as a source's publication month (through `Get-IsoDay`; the stamps are kept out of the scanned text with `Get-ItemEvidenceText -NoStamps`, whose default output, and so every cache key, is unchanged). March, April, May, June and August count only beside a day, a year or a word like "in" or "since", so "the Women's March", "May Ndlovu" and the verb "may" are not months; abbreviations count only beside a day. Weekdays and relative words are not checked, and a day is not paired with its month ("March 3" passes if the source has March and a 3 anywhere). A failure takes the REPAIR path like an unsupported number; final validation drops a story that still fails. Tests: three groups in `test-story-contract.ps1` (the Ebola case with a real `[datetime]` stamp; the four languages, numeric and publication dates; "may", "ago" and names) and a seventh harness assignment whose first draft invents "March 11, 2026" and whose repaired draft is published (`-MaxBriefs 6`, 12 calls). **Story cache:** the workflow's cache key hashes `write-briefs.ps1`, but `restore-keys` falls back to the newest `asj-story-v1-` cache and the entry keys do not include the script, so this change does *not* empty the cache and the next run does not rewrite every story. Instead, a cache hit is checked again and written afresh if it names an unsupported month. **Dry run** (fresh feed on 5 Nov, matched by URL to 83 of the 246 stories published 4 Nov; 50 of them name a month): 5 flagged. Two were invented, both "April 11, 2026" (a Folha 8 column on insult laws "detailed on April 11"; an EU visit ADI dated "4 novembre 2026"). Three are true dates from a second outlet that the 5 Nov feed did not carry (Tanzania's inquiry findings April 23, a Liberian arrest in January 2026, the Dakar Youth Olympics from 31 October), so whether the 4 Nov packets held them is unknown. Expect a few repair calls a day. |
| (this push) | **Atlas relief no longer jumps or flashes soft (desktop, 5 Nov).** The 320px previews (`<cc>-s.jpg`) were resampled by GDI+ with its default PixelOffsetMode, which samples from pixel corners: Djibouti's preview sat 0.375 of its own pixels off on both axes, so the terrain moved 1-2px up-left when the full image replaced it. `Write-ReliefPreview` (`scripts/build-country-relief.ps1`) uses PixelOffsetMode.HighQuality and TileFlipXY edges; all 55 previews rebuilt with `-PreviewsOnly` (Djibouti, Kenya, Rwanda within 0.125px, measured against an exact area-average of the full image). `RELIEF_FULL_GRACE_MS` (150 ms): the Atlas waits that long for the full image before settling for the preview, so from the HTTP or service-worker cache the first paint is the full image (Djibouti and Chad checked); a first visit still shows the preview while the full image downloads. |
| (this push) | **GDP chart readout (desktop, 5 Nov).** The hover tip was SVG text inside a chart stretched with `preserveAspectRatio="none"` (~7px type, shown only on a dot's hit circle, dots squashed into ovals on phones). Dots, guide line, marker and readout are now HTML over the SVG (`bindGdpChart`): hover, drag or arrow keys anywhere on the plot pick the nearest year; the readout shows the year, the figure at 30px (`formatGdpReadout`) and the change on the year before, beside the guide. On touch it stays until a tap elsewhere; `touch-action: pan-y` keeps scrolling. Gridlines fall on round figures (`gdpTicks`: 1, 2, 2.5 or 5 x 10^n, 3-5 intervals, least empty band); all 53 series give distinct tick labels. Gradient fill, header labels 8px to 12px. |
| (this push) | **`styles.css` trimmed 18% (desktop, 5 Nov).** 191,545 to 156,392 bytes by two mechanical passes: (1) 134 declarations that a later one always overrides (same selector and property, same @media/@supports block or a later top-level rule, at least as important; a later value with svh, clamp(), color-mix() and the like never counts, so fallbacks stay); (2) 282 rules no selector of which can match, because a class or ID appears in no file in the repo (3,351 files, built pages included), not even as a hyphen-cut piece ("cv-panel-" + id). They were retired designs: story detail modal, animated headline reader, card carousel and story rail, the Wire's lens and topic chips, the mobile home front, sector and diaspora fact cards. Verified by computing every element's style (and ::before/::after) under both files in the same page: 0 differences on home, News, Signals, Diaspora and the Wire at 375, 732 and 1280 px; self-test 103/103. Only `index.html` loads `styles.css`; built pages use `static-pages.css`. |
| (this push) | **Home map draw-in cheaper (desktop, 5 Nov).** The landing canvas was 1000 map units at the screen's pixel ratio whatever its size on screen; a ratio-3 phone painted 3000x3003 pixels for a map shown ~490px wide. `fitMapResolution` sizes the backing store and its layers to the canvas's on-screen width (quarter steps, never above the screen ratio or below 1; refitted on resize via `layoutHomeMap`), so desktop at ratio 1 is unchanged; `HAIR` still follows the screen ratio, so borders look the same. The 3.5 s draw-in blits per-country sprites (`paintAssemblySprites`, dropped when the map settles) instead of filling and stroking 55 coastlines a frame; the last draw-in frame matches the path-drawn one to 0.004/255. In the app's browser pane at phone size: 114-140 ms a forced frame before, 28-33 ms after. Not yet measured on a real phone. |
| (this push) | **Atlas labels (desktop, 5 Nov).** Places under 200 people (Natural Earth's 10/100 placeholders) are labelled only zoomed in, after the towns; the towns now fill whatever label budget is left at every zoom, which reaches only sparse maps (Western Sahara gains Boujdour and El Marsa instead of Lemsid and Dawra; Gambia Nema Kunku and Farafenni). A city's dot under a port/airport diamond is redrawn on top, ringed (Hargeisa under HGA). Rivers needed nothing: the map clips them to the country and the text alternative already keeps only water within 15 km. |
| (this push) | **Signals: "At a glance" card on phones (desktop, 5 Nov, v101).** Six cells under the section row (`renderGlance`): GDP growth, inflation, top farm export, food prices (median change on a year across WFP foods, else the latest price; camp markets named), main seaport (or Landlocked), main airport. Each switches audience if needed and lands its section under the sticky row (`scrollSignalsTo`, shared with the section row). Hidden above 720px. All 55 countries checked. |
| (this push) | **Desk: stories about another country are dropped, and their old pages withdrawn (desktop, 4 Nov).** One place matcher (`Get-NewsPlaceHits`, `news-ranking.ps1`: accent-folded, longest match first, own terms beat foreign) now serves ranking, the writer (`Get-StoryPlaceIssue` after drafting), the audit (OFF-COUNTRY is critical, so the story is dropped) and `build-static-pages.ps1` (pages failing it are deleted, logged as "withdrawn as off-country"). A story fails when its headline or dek names another country, African capital or outside place and none of headline, dek or first paragraph names its own (towns of 100k+ count). On 4 Nov it flagged 7 stories in the edition (Angola "Ebola kills 5,103 in DR Congo", Burkina Faso "Algeria sends troops to Niger", ...) and 48 old pages. **The story cache key hashes `write-briefs.ps1` and `news-ranking.ps1`, so the first run after this push rewrites every story.** |
| (this push) | **Atlas: more towns when zoomed in; neighbouring land blanked from every relief image (desktop, 4 Nov).** (1) `scripts/build-atlas-towns.ps1` takes Natural Earth populated places (10m) and GeoNames `cities15000` (CC BY 4.0), assigns them by country (Somaliland to `so`, Morocco south of 27.67N to `eh`), drops GeoNames PPLX/PPLH and "Estate" names, de-duplicates (same name, within 8 km, or one name inside the other within 25 km) and keeps the 120 largest per country: `data/country-towns.json`, 2,205 towns in 52 countries (149 KB). `split-app-data.ps1` attaches them as `countryGis[cc].towns`, like rail and roads, so every chunk changed. `app.js` draws them only when `atlasView.k > 1`, after the existing places, filtered to the outline (`atlasTowns`, cached per country); the minor-label budget is 14 at 1x and 22 zoomed, and the locator and zoom buttons (`reserved: true`) no longer count against it (`labelCount()`), so the 1x map is unchanged. (2) `build-country-relief.ps1` masks every image, not only the Equatorial Guinea focus: it renders a lossless PNG, paints everything outside the outline (nonzero fill, widened 8 px) one flat colour, then encodes a single JPEG. All 113 relief files rebuilt, folder 12.43 MB to 6.91 MB (Rwanda 546 to 168 KB, Lesotho 520 to 196 KB); `index.json` unchanged. Credits on About and the Places pill. Asset version 100. |
| `03f133e6` | **Atlas zoom and pan; relief memory cap; sharper Equatorial Guinea (desktop, 3 Nov).** (1) Zoom: pinch, Ctrl + scroll (a trackpad pinch arrives as one), plain scroll in fullscreen, double-click / double-tap (Shift + double-click out), and + / - / reset buttons under the fullscreen button (`atlasView`: k up to `ATLAS_MAX_ZOOM` 5, pan `ux`/`uy` as fractions of the canvas, so it survives resize and fullscreen; every country opens at 1x). Drag pans once zoomed; at 1x a finger still scrolls the page (`touch-action: pan-x pan-y`, `none` when zoomed). During a gesture each frame redraws a copy of the last full draw moved and scaled (`beginAtlasGesture` / `previewAtlasGesture`), the full draw follows on release: a pinch on South Africa runs at 16.7 ms a frame against 39 ms (p90 72) redrawing every frame. The locator inset now boxes the area on screen and shows whenever part of the country is off it (zoomed, or an island crop); labels avoid the buttons over the map; a capital zoomed off the map loses its pinned label. Touch screens hide + and - (pinch / double-tap), keeping reset. (2) `trimReliefImages`: at most 6 full relief images and 24 previews held (about 8 MB each decoded for a full one); paging all 55 used to keep 112. Never the map on screen or an image still loading. (3) `data/relief/gq-focus.jpg` (Bioko + Rio Muni, 267 m pixels against the country image's 535): `build-country-relief.ps1` now builds a crop image wherever the crop is under 3/4 of the country's extent, at least twice as fine as the country image, and paints its off-country pixels flat (`Set-ReliefMask`): 570 KB to 155 KB. `drawReliefFocus` measures stretch in device pixels, so the 2-3x embedded map uses the crop image too. gq.jpg / gq-s.jpg rebuilt byte-identical. Stress: 55 countries at 1x and 4x, 56 Next with zooms, 0 errors; self-test 103/103. Assets v99. |
| `7dd05364` | **Atlas: small island countries readable without fullscreen; fewer draws; maps cached (desktop, 3 Nov).** (1) The embedded and phone Atlas framed Seychelles, Mauritius and Equatorial Guinea by their full extent (outer islands, Annobon), so the inhabited island was a speck: Seychelles drew 0% land on desktop, SEZ and Victoria unreadable until fullscreen. They now use the island crop in every view (`atlasUsesIslandFocus`; Cabo Verde, Sao Tome and Comoros keep their own outline off fullscreen, their crop is wider than the islands) and a `Whole country` locator inset (`atlasLocatorBox` / `drawAtlasLocator`, bottom corner with least land, reserved before labels) shows what the crop leaves out. `gq` added to `ISLAND_FULLSCREEN_BOUNDS` (Bioko + Rio Muni; Annobon in the inset). Desktop land share: sc 0 -> 10%, mu 0.1 -> 22%, gq 4 -> 13%. (2) `drawCountryMap` skips a draw whose inputs (country, size, DPR, layers, relief images ready, data present, fonts) match the last one: one Next drew 5 times (~70 ms each at 3x on a phone), now 2 (preview relief, full relief). (3) Next/Previous prefetch the neighbours' relief previews (`prefetchReliefPreview`) as well as their data. (4) sw.js: relief images, map chunks and facts get their own cache `asj-maps-v1`, kept across versions and served stale-while-revalidate (4 ms from cache vs 0.3-0.8 s per file live); bump `MAP_CACHE` if app.js ever stops drawing the previous files. Stress test (55 countries x desktop, phone, fullscreen; 60 rapid Next/Prev): 0 errors, median draw 14 ms desktop (za 75 ms max), heap flat. Self-test 103/103. Assets v98. |
| `832265ff` | **Next/Previous country keeps the reader's place (desktop, 3 Nov).** `openCountry` ended with `backBtn.focus()` on every open; Back sits in the sticky header and focusing a sticky element scrolls its container to the top, so a real click on Next (which moves focus off Back first) threw the reader out of the Atlas, News or Signals tab to the header. Scripted `.click()` and ref-based browser clicks hid it (Back stayed focused / the tool scrolled the button into view). Now, on phone and desktop alike: paging while down in a tab lands at the top of the same tab for the new country (`panelStartScrollTop()`, panels just under the sticky header + tab row); paging from the header stays at the header; a same-country re-render (data arriving) moves nobody; focus stays on the control that paged (`preventScroll` otherwise); `lastFocus` is set only on a fresh open, so Back returns focus to what opened the view. Tab switches (`showPanelStart`, was `showMobilePanelStart`) now also land at the tab top on desktop when the reader is down in a panel. Assets v97. |
| `cdd4bf00` | **Reach 2: paste-ready posts, return-reader prompts, richer search results, weekly live check (desktop, 3 Nov).** (1) `/digest/` (noindex, not in the sitemap, rebuilt every edition, in `EDITION_PATHS`): the day's five best stories (one per country, by selectionScore, published in the last 30 h) as a WhatsApp post (`*bold*`), a Facebook post and an X post, then each country's top three for country groups; Copy, Send to WhatsApp (`wa.me`) and Send to Telegram buttons. WhatsApp and Facebook cannot be posted to by a script, so the desk writes and the owner pastes. (2) App: a follow nudge in the country view on the second distinct day a reader opens the same country (unless followed, or dismissed/unfollowed in the last 45 days), and an add-to-home-screen bar (Chrome/Android `beforeinstallprompt`, iPhone instructions) from the second visit day, 30-day snooze; both off under `navigator.webdriver` and `?selftest/sweep/perf`. `manifest.json` gains `id` and PNG icons (`icon-192.png`, `icon-512.png`) so Chrome offers install. (3) Search: story titles name the country when the headline does not; BreadcrumbList JSON-LD on story, country and topic pages; `xmlns:image` sitemap entries for the 55 lead share images; RSS items carry `<enclosure>` + `<media:content>` images. (4) `data/social-config.js` (`telegram`, `bluesky` handles, empty until the accounts exist): fills a Follow line in every built page's footer, `sameAs` on the publisher, and a Telegram link in the follow nudge. (5) Analytics config loads `async` (was render-blocking, ~170 ms). (6) `scripts/check-live-site.ps1` + `site-health.yml` (Mondays 07:00 UTC and on demand): fetches the live site - core files, every country and topic page, 80 random story pages (headline, canonical, og:image), up to 25 share images, the feed and its newest links, six earlier-story lists, the 404 page, http and www redirects (HttpClient: 5.1 loses the 301 with redirects off) - and opens/comments on one "Site health" issue, closed by the next clean run. Test: digest built, noindex, every story it posts exists. Assets v96. |
| `4d3e76b8` | **Reach: share images, topic pages, large previews, owner opt-out, social posting (desktop, 3 Nov).** (1) `<meta name="robots" content="max-image-preview:large">` on the app shell and every built page, so Search and Discover may show the large image. (2) `scripts/share-image.ps1` draws each country's lead story its own 1200x630 card (the country's `og/<cc>.jpg` with kicker and headline; System.Drawing, Georgia/Consolas, JPEG q62, ~40 KB) at `/<cc>/<slug>/share.jpg`, kept and swept with the page; redrawn only when the headline changes. Leads only: all ~230 stories an edition would add ~3 GB a year to the repo. (3) `/topics/<topic>/` (newest 60 stories per topic, any topic with 3+) and `/topics/`, in the sitemap; a story's topic line links there; "Topics" in the info menu; `topics` added to `EDITION_PATHS`. Older pages' topic is read from the line above their `<h1>`. static-pages.css v70. (4) `?notrack=1` on any page leaves that browser out of analytics (localStorage `asj-notrack`; `?notrack=0` undoes). (5) `scripts/post-social.ps1` after the IndexNow ping: up to 5 new stories (last 24 h, one per country, by `selectionScore`) as one Telegram message, the first 3 as Bluesky posts with link cards; switches on per service when `TELEGRAM_BOT_TOKEN`+`TELEGRAM_CHAT_ID` or `BLUESKY_HANDLE`+`BLUESKY_APP_PASSWORD` secrets exist; ids sent are kept in `data/social-posted.json` in the Actions cache (gitignored); never fails the run; `-DryRun` prints the posts. Tests: every named share image exists; topic pages exist and every story they list exists. Asset v95. |
| `de772ad7` | **One page per story (desktop, 3 Nov).** A story's address is made from its headline, and the desk rewrites headlines between editions, so each rewrite left another full page: 190 stories had 2-6 pages (396 in all), every one in the sitemap and the Earlier lists. `build-static-pages.ps1` now groups pages by article id (`<meta name="asj-story">` on new pages; older ones read in full, only when their 6-character address tail is shared) and keeps one full page per story: today's address for a story in the edition, otherwise the first by ordinal address. Every other address becomes a redirect page (`Write-MovedStoryPage`: canonical + meta refresh, `asj-published` so the 90-day sweep still finds it), left out of the sitemap and both Earlier lists. Keyed on the id, not the publish stamp, which 14 of the 190 changed between rewrites. `test-static-pages.ps1`: no story has two full pages; every redirect lands on a page. First run redirects ~206 addresses. |
| `375e6ee4` | **Earlier stories in the app, and the audit drop reaches committed stories (desktop, 3 Nov).** The app's country view showed only today's stories; the kept pages were reachable only from the static `/<cc>/` page. `build-static-pages.ps1` now writes `data/earlier/<cc>.json` (30 newest kept pages not in today's edition, `{h,u,d}`), committed by `publish-edition.ps1`; `app.js` `renderEarlierStories` shows 12 under the news cards (`#cv-earlier`) with a link to the country page for the rest. `Select-DistinctStories` drops near-repeats (Jaccard >= 0.75 on 3+ letter words) from both lists. `test-static-pages.ps1` checks every list parses and links to a page that exists. Separately, the audit step's degrade path now drops rejected `articleId`s from `briefs-state.json` too: a Namibia-only run failed because Mali stories from the morning edition cited bamada.net pages since taken down, and dropping them from today's drafts alone left them in state. Asset v94. |
| `f264744c` | **Story pages kept 90 days and in the sitemap (desktop, 3 Nov).** Search Console showed Google sending readers who search names from stories ("simon akpo", "gabon platform"), 409 pages indexed and 428 not. The 7-day sweep went by file timestamp, which every desk checkout resets, so it never removed a page; but the 2,718 kept pages were orphaned (sitemap listed only today's ~285). `build-static-pages.ps1`: `-StoryDays 90`, judged by each page's `datePublished` (`Read-StoryPageHead`, first 8 KB); every kept page goes in `sitemap.xml` with its date; each country page lists up to 20 "Earlier stories". `test-static-pages.ps1` checks every story page on disk is in the sitemap and every earlier-stories link resolves. Expect ~20,000 pages / ~200 MB at steady state. `sweep.js` samples 200 earlier pages instead of fetching all. |
| (this push) | **Content sweep (desktop, 30 Oct).** `?sweep=1` loads `sweep.js`: it opens all 55 countries x News, Signals (farmers, investors, diaspora) and Atlas, plus the Wire and front page (about 276 views, ~4 min at phone width) and reports, grouped, broken values, desk jargon, placeholder or "modelled" wording, stale stamps, lower-case headlines, broken images, repeated text, cut-off text, two or more empty headline figures, and stories that never name their country. Read `window.__sweep.findings`. It is a report for a person, not a gate. First run found: Ghana leading on Manchester United (European club names now count as foreign in `news-ranking.ps1`, tested), long tickers cut off (now fitted to their tile, `fitHeatTickers`). Also `f4922b62`: island tags never fall back onto land (CI's 320x568 put COM on Madagascar); a self-test sweeps scales 1.6-4.2. Asset version 85. |
| `1947389b` | **One RSS feed per country** (`/ke/feed.xml`, desktop 30 Oct). Built by `build-static-pages.ps1` (`New-RssFeed`, shared with the site feed, whose output is unchanged); advertised on country and story pages and explained on About and /countries/. `test-static-pages.ps1` checks every country feed parses and holds only its own stories. |
| `86f7ab62` | **CI builds the static pages under pwsh on every push** (`check.yml`, "Static pages build under pwsh"). |
| `0702655e` | **Desk crash, 29 Oct (fixed by the owner via another assistant).** The 28 Oct `Test-NewsClusterNamesCountry @($cluster.members)` threw "Argument types do not match" on pwsh 7.4 (a Generic.List bound to `[object[]]`); both scheduled runs published nothing until a manual run at 20:24 UTC. Local tests run on Windows PowerShell 5.1 and passed. Desk scripts must take collections untyped and enumerate through the pipeline. |
| `36d7e484` | **Second pass (desktop, 29 Oct).** *Relief tone*: the elevation relief came out ~10 levels darker with highlights 20-30 below Natural Earth's; `build-country-relief.ps1` now has a tunable tone curve (`-ToneBase/-ToneTint/-ToneShadow/-ToneLight`, lit slopes on their own gain) set so mean, median and p95 match the old images (Kenya 108/101/166 vs 110/105/166). *Season Calendar*: showed only export crops (Kenya: tea, flowers, coffee, all on typical months) and merged every zone's window (Kenya's rice "all 12 months"). Now months are those at least half the growing zones share, maize/cassava/wheat/teff/yams/sweet potatoes are mapped (FAO files grain maize as "Corn, sweet"), and the two food crops with the most FAOSTAT area harvested lead (`scripts/crop-calendar-facts.ps1`, shared by `build-country-facts.ps1` and `build-crop-calendar.ps1`; the latter now updates `data/facts/<cc>.js` in place). Kenya: maize and pulses; Uganda: bananas and maize; Senegal: groundnuts and millet. *Atlas*: a port or airport named after the city beside it shows its marker without repeating the name. *Fakes removed*: `STORY_PINS` (invented headlines with "popularity" scores, unused), made-up popularity/impact/date on country stories. *Words*: "Copy Desk", "file pending", "The ASJ desk has not filed", "the desk being honest", "Open the full desk", "Explore country desks"; WFP's "IFO (Daadab)" shown as Ifo (Dadaab). *Static pages* (`build-static-pages.ps1`, desk-built) apply the same why-restates and "News" rules. Header flag has a 3x source. Asset version 83. |
| `6358486b` | **Audit: what a reader sees, said plainly (desktop, 28 Oct).** *Relief* is now shaded from elevation (Mapzen Terrain Tiles on AWS: SRTM, GMTED2010, ETOPO1) at about 1,400 px a country, zoom chosen per country: Natural Earth's fixed 1.85 km pixels gave Rwanda 183 px and Sao Tome 121, stretched 7-10x on a phone. Sea is flattened (the seabed drew hills round the Comoros). 9.3 MB for all 55; tiles cached in %TEMP%\asj-terrain-cache. *Wire lead* is measured from the edition date (`isBeforeEdition`), not the clock: after 00:00 UTC the 102-dead Nyala strike lost the lead to a bail hearing. *Country gate*: a story set abroad needs two outlets AND a mention of the country in some member (`Test-NewsClusterNamesCountry`); Cabo Verde led on a Spanish train crash. *Why it matters*: the stock line per topic is gone, and a why that restates the dek is hidden in the app (`whyRestates`, 60 of 237 on 28 Oct) and sent back by the writer (`Test-WhyRestatesDek` in story-shape.ps1). *Economy*: no modelled figures (Eritrea's "growth" was its population growth, its FDI and Western Sahara's GDP a regional average), no sine-wave GDP history, no GDP per person from a GDP over five years old; the Risk row is gone from Compare. *Markets*: the panel fetches data/markets.json (briefs.js carries the desk-time copy, 23 Oct on the 28th), moves over 50% are dropped as listing errors (OCH +188.9%), stale prices are a sentence, not grey tiles; MARKETS_SEED is tickers only. *Words*: "desk" jargon, "capital lens", "high confidence", ISO code, "N active overlays", "Hydrography", the "News" kicker and the third tagline are gone; the masthead shows the edition date and story count; the farmer KPI "Water registry" (it counted the neighbours' lakes) is the top farm export. Atlas text alternative lists only this country's named water. Self-test 102 checks. Asset version 82. |
| `c4edffaa` | **Headline casing.** The model returned 24 headlines and 10 deks in lower case on 28 Oct. `Repair-StoryCase` (story-shape.ps1) re-cases them from the story's own text and the place-name list before publishing; `scripts/repair-story-case.ps1` fixed the published edition in place. 15 tests in `test-story-case.ps1` (in check.yml). |
| `f8892734` | **Desk crash, 25 and 27 Oct.** A headline containing the word "count" made the word hashtable's .Count return the entry, and [Math]::Min failed ("ambiguous overloads"). `get_Count()`/`get_Keys()` in Get-NewsSimilarity and fetch-news; test added. |
| `a424c345` | **Real relief and roads on the Atlas (desktop, 23 Oct).** The "Stylized relief" was sine waves seeded by the country code, with fake contour lines (`terrainHeight`, `drawRelief`, `drawContours`, now deleted). It is replaced by Natural Earth's 1:10m Gray Earth with Shaded Relief, cut per country and tinted green by `scripts/build-country-relief.ps1` (`data/relief/<cc>.jpg`, 2.7 MB for all 55, loaded only when the Atlas draws, not in data-saver mode; `data/relief/index.json` gives each image's edges). New Roads layer: Natural Earth main roads (scalerank 3-6) via `scripts/build-country-roads.ps1` -> `data/country-roads.json`, attached to the country chunks by `split-app-data.ps1` like rail. Both scripts are run by hand (sources change rarely). Self-test 95 checks. Asset version 81. |
| `ad77f93c` | **Desk hotfix.** `$style` in `write-briefs.ps1` overwrote `$STYLE`, the system prompt (PowerShell names ignore case), so the 23 Oct run published nothing; renamed. The harness's stand-in model now rejects non-text content as OpenRouter does. The re-run published at 07:37 UTC. |
| `d8f77c3f` | **Reader and engineering batch (desktop, 23 Oct).** Readers: each World Bank figure shows the Africa median (`africaMedian()`; not for dollar totals); every country's figures end with "How we check these figures" (new `/methods/` page, opened in the in-site sheet) and "Report an error" (mailto with the country). Phones: Signals gets a sticky row of section links (`renderSignalsJump`; the Signals header itself is static on phones by design), and the Wire's filters are one row plus the edition (2 -> 3 stories on the first screen; More is a three-dot button; options say "All readers", "All topics", "Latest edition"). Data saver: no Playfair font, and the Wire shows country codes instead of 55 flags. Engineering: the self-test moved to `selftest.js`, loaded only with `?selftest=1` (app.js -32 KB), and its cold-load race is fixed (it waits for the prose). `country-facts.js` 137 KB -> 34 KB: ports, airports, cities, food and crop months are in `data/facts/<cc>.js`, loaded with the country (workflows commit `data/facts`). New `scripts/check-data-health.ps1` + `data-health.yml`: daily freshness, monthly second-source audit; problems open or update one "Data health" issue. Desk: big foreign cities and countries mark a story external at ranking, so it needs a second outlet before a model call (Paris v Barcelona on the Burundi desk). Cities take the capital from `COUNTRY_INFO`. Sierra Leone's freight railway is explained (`RAIL_NOTES`). `tools/afx-relay` (optional) lets GitHub fetch listings without the PC. Self-test 93 checks. Asset version 80. |
| `8e95a97a` | **Farm exports and crop calendar from FAO (desktop, 23 Oct).** Main farm exports come from FAOSTAT with their value (`scripts/build-farm-exports.ps1`); the hand-made `FARM_EXPORTS` list is gone. Season months come from the FAO Crop Calendar where FAO lists the crop (`scripts/build-crop-calendar.ps1`), with typical months labelled as such. Rail: Algeria's duplicate line merged; Morocco's LGV shown once. Renamed towns use their current names. Self-test 89 checks. Asset version 79. |
| `307f52da` | **Second-source checks (desktop, 23 Oct).** Rail is now route length (OSM counted each track of a double line: Algeria 6,606 -> 5,130 km, Morocco 3,314 -> 1,953), with the CIA World Factbook total shown beside it. Libya, Chad and Niger say "no railway in service". City populations are the median of Natural Earth, GeoNames and Wikidata (fixes Juba 112k, Benoni 2.99M, Kakamega's county figure; drops single-source entries such as Iran's Arak placed in Algeria). World Bank figures more than 7 years old show "last reported <year>". Landmarks were checked against Wikidata, OSM water and drawn river vertices. Lake Chad is now shown only in Chad and Cameroon; Niger and Nigeria get the Niger River; Ethiopia gets Lake Tana. Build-script sorts give the same order on PS 5.1 and pwsh. Six new self-tests (87 total). Asset version 78. |
| `10a00a28` | **News on the landing screen** (cloud, 23 Oct): a "Top story" card under the map on phones and tablets; a column beside the map at 1080px+. `renderHomeFront` in app.js. |
| `76e05017` | **Reader speed + data saver** (cloud): deep links skip the map animation (blocking time 2.4 -> 1.1 s); in Save-Data or 3G mode `briefs-full.js` (146 KB) is not downloaded; fixed a tab freeze. |
| `f1eabfda` | **55-country audit (desktop, 22 Oct):** per-country landmark points (42 landmarks, all 55 countries); main seaports from a checked list (Luanda, Tema, Maputo, Matadi, Durban...); the capital is always listed among the largest cities; impossible WB values hidden (`FACT_LIMITS`). |
| `344051eb` | Food: Algeria's Sahrawi camps (WFP spells "Laayoun") are camps; a camp-only country shows a warning; Sierra Leone SLL -> SLE; markets priced in the national currency preferred (Somalia); a market needs 2+ foods. |
| `d75605e0`, `5faa7551` | Exchange listings refresh from the **owner's PC** (AFX blocks GitHub runners): `scripts/refresh-markets-desktop.ps1`, run by the Windows scheduled task "ASJ markets refresh" (daily 18:30, from its own worktree on that PC). Log: `%LOCALAPPDATA%\ASJ\markets-refresh.log`. |
| `836eae90` | Desk writer harness (`scripts/write-briefs.ps1`, prompt `story-v14`). See "How the desk writer works". |

Asset version is now **81** (`?v=` in `index.html`, `window.ASJ_ASSET_VERSION`, `const V` in
`sw.js`). `static-pages.css?v=69` is set inside `scripts/build-static-pages.ps1`.

## Confidence work (owner's 98% target): done, and what is left

- Owner's goal: **98-100% confidence that what a reader sees for any country is correct.**
  The method: check every figure against a second, independent source, then fix it, hide it,
  or label it plainly.

### Current honest confidence, by area

| Area | Now | What it rests on / what would raise it |
|---|---|---|
| Borders and placement | 95% | 55 capitals match; every port, airport and landmark is tested inside its own country. Somaliland is in Somalia; Western Sahara is separate. |
| World Bank figures | 95% | Official, year shown, nothing older than 7 years shown as current (`FACT_MAX_AGE`). |
| Landmarks | 95% | Peaks, falls and parks within ~2 km of Wikidata (Mount Kenya and Bintumani differ only because Wikidata rounds); lakes inside OSM/Natural Earth water; rivers on drawn vertices. |
| Airports | 90% | Main gateways from a checked list (`$GATEWAYS`), OurAirports scheduled service. |
| Seaports | 90% | NGA World Port Index; main port per country from a checked list (`$MAIN_PORTS`). |
| Railways | 90% | OSM route length beside the Factbook total. The gap is mostly disused track (Kenya 1,886 vs 3,819). OSM's "in use" tagging varies by country. |
| City populations | 85-90% | Median of 3 sources, 2 required. "City" means city proper in some sources and metro in others, so Tunis shows 693k (city) while Cairo shows 9.8M; Kumasi ranks above Accra. |
| Food prices | 75% | WFP; ~38 countries current; Kenya and Uganda only have camp markets (flagged). |
| Listings | 70% | Depends on the owner's PC being on at 18:30. |
| News | 70% | Off-country stories and the Djibouti / Western Sahara supply gap (since 6 Sep). |
| Crop lists and calendar | 90% | **Done 23 Oct (desktop):** exports from FAOSTAT with their dollar value; months from the FAO Crop Calendar where FAO lists the crop for that country, and "typical months" (labelled as such) for tea, cocoa, livestock and the rest. |

### A. Data jobs

**A1-A3 are DONE (desktop, 23 Oct, second push).** What was built:
- `scripts/build-farm-exports.ps1` -> `data/farm-exports.json` (FAOSTAT bulk trade file; rules
  below). The hand-made `FARM_EXPORTS` constant is gone; `farmExportsForCountry()` reads
  `facts.farm.items`, and the Signals row shows each item's value plus a FAOSTAT source line.
  Countries with no list show a note instead.
- `scripts/build-crop-calendar.ps1` -> `data/crop-calendar.json` (FAO Crop Calendar, 39
  countries; Lesotho's request returned 503, but its exports are wool and mohair, so nothing is
  lost). `build-country-facts.ps1` attaches `facts.cropCal` for each country's export labels.
  `seasonSpecForCountry()` uses FAO months when present (`source: 'FAO'`) and otherwise
  `CROP_SEASONS` (`source: 'typical'`). The calendar legend and the country-file tag say which.
- Rail: Algeria's duplicate line is merged (an untagged way takes the line's only gauge). A line
  whose tracks carry the same words in a different order is one line (Morocco's LGV
  "Tanger - Kenitra" / "Kenitra-Tanger").
- Cities: renamed towns get their current name (`$NAME_NOW` in
  `build-city-populations.ps1`: Adama, Musanze, Baidoa, Mutsamudu, Ali Sabieh, Tadjourah,
  Mekelle).
- All of these are run by hand (desktop) and checked in. CI's monthly `build-country-facts.ps1`
  reads the JSON files, so it keeps them.

For reference, the list A1 produced, with the rules it used:

**A1 (done). FAOSTAT farm exports.** This list was computed from FAOSTAT
"Trade: crops and livestock products" (bulk file `Trade_CropsLivestock_E_Africa.zip` from
`https://bulks-faostat.fao.org/production/`, 12 MB, CC BY 4.0). Export value is the 2022-24
average. Rules used: the country must be a net exporter of the item (so Kenya's palm oil and
Djibouti's sugar, which are re-exports, are dropped); at least $2M; at least 10% of the
country's top item; at most 3 items. FAOSTAT items were mapped to labels, and processed goods
were excluded (flour, bran, beer, cigarettes, food preparations, refined sugar made from imported
cane). Cut flowers are FAOSTAT's "crude organic material n.e.c."; that mapping is used for Kenya
and Ethiopia only. The generic "Nuts" label was dropped (Gambia showed Brazil nuts). Paste this
list in place of the current one:

```
so ['Sheep and goats','Camels','Cattle']   ug ['Coffee','Cocoa']            ke ['Tea','Cut flowers','Coffee']
tz ['Tobacco','Cashew','Rice']             et ['Coffee','Cut flowers','Sesame']
ci ['Cocoa','Rubber','Cashew']             gh ['Cocoa','Cashew']            sn ['Groundnuts','Cashew','Melons']
ng ['Cocoa','Sesame','Soya']               ma ['Tomatoes','Berries','Citrus'] za ['Citrus','Maize','Grapes']
eg ['Citrus','Potatoes','Grapes']          dz ['Dates']                     ly ['Dates']
ao ['Banana']                              cd ['Cocoa']                     cg ['Cocoa','Coffee']
ga ['Palm oil','Rubber']                   gq ['Palm oil']                  cf ['Cattle']
rw ['Coffee','Tea']                        sd ['Sheep and goats','Sesame','Groundnuts']
td ['Sesame','Cotton']                     zm ['Tobacco','Soya','Sugar']    zw ['Tobacco']
mz ['Pulses','Tobacco','Sesame']           bw ['Cattle']                    na ['Cattle','Grapes','Sheep and goats']
sz ['Sugar']                               ls ['Wool','Mohair']             cm ['Cocoa','Cotton']
ml ['Cotton','Cattle']                     ne ['Onion','Cattle','Pulses']   mr ['Sheep and goats','Melons','Cotton']
bf ['Cotton','Cashew','Sesame']            gn ['Cocoa','Cashew','Rubber']   gw ['Cashew']
gm ['Groundnuts','Cashew']                 mg ['Vanilla','Cloves','Essential oils']
mw ['Tobacco','Pulses','Tea']              tn ['Olive oil','Dates']         lr ['Rubber','Cocoa','Palm oil']
sl ['Cocoa','Palm oil']                    bi ['Coffee','Tea']              bj ['Cotton','Cashew']
tg ['Soya','Cotton','Cocoa']               st ['Cocoa','Palm oil']          km ['Cloves','Essential oils','Vanilla']
mu ['Sugar']
none: cv, er, sc, ss (FAOSTAT records under $2M a year); dj (FAOSTAT's figures are re-exports
      through the port); eh (FAOSTAT does not report Western Sahara)
```

To do with it:
- Show a note for the "none" countries instead of an empty row.
- Change the row label to "Main farm exports" with a source line "FAOSTAT, export value 2022-24".
- Fish is not in this FAOSTAT domain, so the old "Fish" and "Prawns" entries go away.
- Add `CROP_SEASONS` entries for the new labels: Berries, Melons, Cattle, Sheep and goats, Camels,
  Mohair, Essential oils. Use `kind:'livestock'` for the animals and `kind:'fiber'` for Mohair
  (Lesotho shears in Feb-Mar and Aug-Sep).
- The self-test "CROP_SEASONS covers every export crop" enforces coverage.

**A2 (done). The FAO crop calendar**, used where FAO covers the crop. Source:
`https://api-cropcalendar.apps.fao.org/api/v1/countries/<ISO2>/cropCalendar?language=en`.
- Coverage: 40 of 55 countries. Not covered: ao, bj, bw, bf, cf, km, cg, cd, gm, ly, ng, sc, za, ss, eh.
- The API is slow (~15 s per country).
- Each record has `crop.name`, `aez.name` and `sessions[].early_sowing / later_sowing /
  early_harvest / late_harvest` (month, day), plus `all_year`.
- Map FAO crop names to labels:
  - Corn, sweet -> Maize; Peanut -> Groundnuts; Upland cotton / Cotonnier -> Cotton
  - Bean / Cowpea / Pigeon pea / Chick-pea / Lentil / Pea, dry -> Pulses
  - Potato -> Potatoes; Soybean -> Soya; Onion / Shallot -> Onion; Tomato -> Tomatoes
  - Watermelon / Melon -> Melons; Sugarcane -> Sugar; Coffee; Cashewnut -> Cashew
  - Avocado; Banana; Mandarin -> Citrus
- Take each window's months, wrapping past December, and the union over the agro-ecological
  zones.
- Tobacco is missing for Malawi and Tanzania. Keep `CROP_SEASONS` as the labelled fallback
  ("typical") where FAO has nothing.
- Best home for the data: `scripts/build-country-facts.ps1` as `facts[cc].cropCal`, with "keep
  previous" on failure, like the other sources. Needs desktop network access (the cloud cannot
  reach FAO).

**A3. Small data fixes found on 23 Oct.** Done: Algeria's duplicate rail line, Morocco's LGV
listed twice, and old town names (Adama, Musanze, Baidoa, Mutsamudu, Ali Sabieh, Tadjourah,
Mekelle). Left:
- Rwanda's other towns keep the names the sources use (Gitarama, Gisenyi, Butare). The official
  names are Muhanga, Rubavu and Huye. Check which English sources use before changing them.
- South Africa's Factbook figure (30,400 km, 2021) is probably track length; OSM route length is
  14,234 km. Consider a note.
- Mauritania lists Cotton (FAOSTAT shows $9M; likely transit from Mali). It is what the source
  says, so it stays unless the owner wants a transit rule.
- OSM line names that aren't line names show in rail lists only if 20 km or longer. Sudan shows
  "Railway market cross" (103 km). An exclusion list in `build-country-rail.ps1` would drop it.
- Tanzania's rice calendar is all months: the union of FAO's 7 zones, irrigated ones included.
  It's true, but not useful. Option: use only rain-fed sessions.

**A4. Food markets with the new city list: checked 23 Oct** (full local rebuild). Five picks
moved to the larger town under the cross-checked populations, none to a camp: DR Congo
Lubumbashi -> Mbuji-Mayi, Gambia Farafenni -> Banjul (the capital), Liberia Gbarnga -> Buchanan,
Malawi Karonga -> Mangochi, Niger Maradi -> Zinder. Algeria is still Tindouf, Kenya and Uganda
are still flagged camp-only, and Somalia is Kismayo. Zambia's Kaputa basket (sugar, fish, meat;
no staple) deserves a look.

### B. How the second-source checks were done (reuse them)

- **Rail**: CIA World Factbook via `github.com/factbook/factbook.json` (`africa/<gec>.json`,
  `Transportation.Railways.total.text`). Totals are in `RAIL_FACTBOOK` (app.js). Track with no
  trains (checked on Wikipedia) is in `RAIL_NOT_IN_SERVICE`. Route length comes from the C#
  `AsjRouteMeter` in `scripts/build-country-rail.ps1`: ~300 m cells, and a step within one cell of
  an already-counted line is not counted again.
- **Cities**: `scripts/build-city-populations.ps1` (run by hand a few times a year, not in CI).
  It writes `data/city-populations.json`, which `build-country-facts.ps1` uses for `cities`.
  Wikidata is matched by **English** label only, because French labels name counties by the bare
  name (fr "Kakamega" is Kakamega County). A merged GeoNames district name (Dixinn in Conakry)
  must be at least half the city's size. It prints every city whose sources differ by more than
  2.5x.
- **Landmarks**: Wikidata P625 for point features; OSM Overpass `is_in(lat,lon)` with
  `area[natural=water]` for lakes (the maps.mail.ru endpoint answers best); Natural Earth lake
  polygons and river vertices from the country chunks. Lake Chad's Natural Earth polygon is the
  current open water (14.25-14.77E, 12.87-13.25N).
- **World Bank staleness**: `FACT_MAX_AGE = 7` in app.js; `staleFactYear()` supplies "last reported".

### C. Open problems

1. News: Djibouti and Western Sahara have not filed since 6 Sep (read the desk log; do not lower
   `-MinEvidenceWords`). Ghana lacks strong domestic feeds (3News works: `https://3news.com/feed.xml`).

## Owner actions (optional)

- **Listings without the PC**: deploy `tools/afx-relay` (Cloudflare dashboard; no Node needed),
  then set the repository variable `ASJ_AFX_RELAY`. The steps, including how to tell whether AFX
  also blocks Cloudflare, are in `tools/afx-relay/README.md`. Until then the desktop task does it.
- **The `/methods/` page** is built by the nightly desk (`build-static-pages.ps1`; committed by
  `publish-edition.ps1`). Until the first desk run after this push, the "How we check these
  figures" link opens a 404.
- **Data health**: a "Data health" issue opens if a source goes stale. The monthly audit runs on
  the 2nd. Either mode can be run by hand: Actions > Data health > Run workflow.

## Next fixes (not started)

Done 23 Oct: data saver part two, Wire on phones, off-country stories at ranking. Done since:
per-country RSS (`1947389b`); map accuracy, home map frame cost, the `styles.css` trim and the
Signals "At a glance" card (4-5 Nov, see What shipped). Left:
1. The Atlas text alternative lists one river under two names where Natural Earth splits it
   (Ethiopia: Shebele and Shabeelle; Abay and El Bahr el Azraq, both the Blue Nile).
2. The home map draw-in was measured only in the app's browser pane. Check it on a real
   mid-range phone, or with Playwright at 4x CPU throttling.

Measuring (cloud): Playwright, 4x CPU throttling via CDP, long tasks for blocking time, axe-core
4.10 for WCAG 2.2 AA (0 failures on all 8 screens on 23 Oct).

## Decisions waiting for the owner

1. **Diaspora tab size**: `LENS_RELEVANCE_FLOOR` (>= 41) may leave ~10-20 stories a day. Option:
   include reader-interest stories (21-40).
2. **Frontier model or not**: the desk uses `google/gemini-2.5-flash-lite` (~$2.80/month); a
   frontier model is an estimated $40-170/month (unverified). Repository variable `ASJ_MODEL`.

## How the desk writer works (`scripts/write-briefs.ps1`)

There is one model call per assignment. The checks then run in this order: item index, lens
shape, dek trim, story contract (3 paragraphs, 70-220 words), every figure grounded in the
source, every month grounded in the source or its publication date (`Get-UngroundedMonths`),
`countryLink` ("none" -> dropped, reserve used), and house style (`Get-DraftStyleIssues`).

A draft that fails the style check gets one rewrite (`Get-StyleRepairNote`). If the rewrite is no
better, the best fact-checked draft is published. Lens scores come from `Resolve-LensScore`. The
banned phrases live in `Get-StockPhraseRules` and are injected into the prompt.

## Ground rules for this repo

- Static vanilla JS (`index.html`, `app.js`, `styles.css`, `sw.js`); no build step.
- Build scripts are PowerShell and must run on **Windows PowerShell 5.1 and pwsh 7**:
  - Don't use `&&`, `||`, `??` or the ternary operator.
  - pwsh's `ConvertFrom-Json` turns ISO dates into `[datetime]`; use `Get-IsoDay`.
  - `$x = if (...) { @(a) }` unrolls one-item arrays.
  - In 5.1, `Invoke-WebRequest .Content` decodes as Latin-1; use `-OutFile`.
  - 5.1 does not follow HTTP 308.
  - **Sort-Object orders ties and apostrophes differently**; tie-break with `Get-SortKey`
    (in `scripts/food-basket.ps1`).
- Scripts and workflows must be **ASCII-only** (CI enforces it).
- **Never commit pages built locally** (`<cc>/index.html`, story pages, `about/`, `countries/`,
  sitemaps, `feed.xml`).
- **`data/app-data.js` is the source for `data/app-core.js`** and the country chunks
  (`scripts/split-app-data.ps1`). Never hand-edit `app-core.js`. Rail is attached from
  `data/country-rail.json` at split time.
- `#cv-panel-signals` has blanket `!important` rules matching class fragments (`-cell`, `-card`,
  `-note`, `-chart`...), so new Signals classes can be silently styled away.
- Bump the asset version (three places) when shipping front-end changes.

## How to verify

- PowerShell tests: `scripts/test-news-ranking.ps1`, `test-story-contract.ps1`,
  `test-article-evidence.ps1`, `test-publication-gate.ps1`, `test-static-pages.ps1 -UnitOnly`,
  `test-food-basket.ps1` (21 checks), `test-desk-harness.ps1`, `check-workflows.ps1`,
  `validate-briefs.ps1`.
- Browser: `?selftest=1` (102 checks, from `selftest.js`; the result is in `window.__selftest`).
- Data: `scripts/check-data-health.ps1 -Mode Daily` (files only) and `-Mode Monthly`
  (Factbook and Wikidata cross-checks).
- `node tools/stress/site-check.mjs` (what CI runs) and `node tools/stress/country-check.mjs <outDir>`
  both need Playwright. The desktop has no Node, so those run in CI or the cloud.
- Desktop preview: `.claude/launch.json` in the owner's project folder starts
  `united-africa/serve.ps1` on port 8733.

## Cloud-session limits

The cloud sandbox reaches GitHub and package registries only. These are blocked there:
HDX/WFP, World Bank, GeoNames, OurAirports, Overpass, FAOSTAT, the FAO crop calendar, Wikidata,
OpenRouter and the live site. Workflow dispatch is refused and CI logs can't be downloaded.

Data rebuilds (food, rail, cities, farm exports, crop calendar) need the desktop. The owner
prefers heavy work on the desktop.
