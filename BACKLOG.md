# ASJ night shift: job list

A cloud scheduled task works through this list at 11 pm and 3 am, Pacific time. It runs in
Anthropic's cloud, so the owner's computer can be off. Each morning's report is in `reports/`,
named for that morning's date (Pacific).

**Owner:** add a line under "Owner requests" any time during the day. You can edit this file
on GitHub from a phone: open the `claude/night-shift` branch, then BACKLOG.md, then the pencil.
The night shift does those requests first. Plain words are fine, for example
"- make the Kenya page load faster on phones".

## Owner requests (done first, top to bottom)

- (none yet)

## Every night (the 11 pm run)

- Edition health: did today's edition and the language editions publish, is Checks green,
  are there open desk alarm issues, how much OpenRouter credit is left, what did the Bing
  submission line say.
- Live sweep: about 30 English and 10 language story pages from the sitemaps answer 200,
  have a headline, a picture whose image file answers 200, no "undefined" or "NaN", and
  their hreflang twins answer 200.

## Jobs (the top open one goes next; tick it with the date and commit when done)

- [ ] Deeper lead stories (from 16 Dec; d1fb5a12ea): read the desk-run-metrics artifact of the
      16 Dec 01:40 UTC run for deepAssigned and deepWritten (about 37 assignments expected),
      and the "[write] depth:" line in desk-write.log. Pick 8 published stories over 220
      words and check each against its packet in the desk-evidence artifact: every fact,
      name and figure is in the packet, the context paragraph is real background and not
      padding or commentary, nothing is said twice. Also note the run's reported cost
      against the $0.41 of 15 Dec, and whether the language run translated the longer
      stories. Report only; the owner decides whether to keep it (-DeepMax 0 turns it off).
- [ ] Date stamps in the packet (from 16 Dec; 7a852bc05f): in desk-write.log or the
      desk-evidence artifact, confirm packets now read like "published: 2026-12-16 01:50 UTC
      (Wednesday)", not "12/16/2026 01:50:03". Report only.
- [ ] Site size after language retirement (from 16 Dec): after the first language run with
      build-lang-pages.ps1 -RetireDays 14, measure the published size (git ls-tree -r -l
      origin/main, minus .github, scripts and docs) and the new pages a day per edition.
      Expected: about 130 MB freed at once, then about 136 fr, 51 pt, 58 sw and 77 ar pages
      a day, each kept 14 days. Check that English story pages no longer name retired twins
      with hreflang, that retired pages redirect to the English story, and that the language
      sitemaps list no retired page. Report only.
- [ ] Dead source links (blocked 15 Dec: the cloud network blocks outlet sites): check the outlet links on the last 7 days of stories (at most 300
      URLs, 10-second timeout). List the outlets whose links fail most. Report only; do not
      drop outlets.
- [ ] Ask smoke test (blocked 15 Dec: the cloud network blocks ask.africanstreetjournal.com): ask ask.africanstreetjournal.com two questions ("What is the top news
      today?" and "Latest from Kenya") and check the answers lead with today's edition, cite
      correctly and have no filler. At most two questions a night (they spend the Ask
      key's credit).

## Done

- [x] Language page lists (15 Dec 2026, checked at 90f91c9f4, no change): fr +1,395, pt +1,442,
      sw +1,341, ar +1,260; 0 duplicate ids, all redirects resolve, no empty Latest list.
      Live site not checked (blocked from the cloud).
- [x] Date bug sweep (15 Dec 2026, no change): no new bug. Known leftover in write-briefs
      evidence text is in the 16 Dec report for the owner.
- [x] Accessibility pass (15 Dec 2026, report only): small tap targets on story pages and
      two weak focus states on home; fix needs an asset bump, proposed in the 16 Dec report.
      Focus ring added on every page by the day session (81608c955a, v178).
      Tap targets fixed by the day session on 15 Dec (550afcc420, v177).
- [x] Phone page weight (15 Dec 2026, report only): see reports/2026-12-16.md.
- [x] Big images for Google (15 Dec 2026, proposal in reports/2026-12-16.md). Correction: the
      55 files at 1200x675 are the locator maps (photos/map-<cc>.jpg), not photos; every real
      photo is 720 px. build-static-pages.ps1 (550afcc420) now uses any non-map photo 1200 px
      wide for og:image and the JSON-LD image list, but none exists yet, so nothing changed.
      Re-exporting photos at 1200 px would add about 35 MB: wait until hosting moves.
- [x] Language pictures (14 Dec 2026, day session): every story page in all eight editions
      has exactly one picture, placed after the opening paragraph.

## For daytime sessions (the night shift has no connected apps)

- Reader feedback: read new answers on the language feedback form (Jotform, read only) and
  summarise them per language. Never reply to anyone.

## Needs the owner (the night shift never does these)

- Allow africanstreetjournal.com and ask.africanstreetjournal.com in the cloud environment's
  network settings (live sweep, Ask test and link checks are blocked without it).
- Top up OpenRouter credit ($4.05 on 15 Dec 2026; $4.38 on 14 Dec, roughly $0.35 a day, so empty
  around 26 Dec).
- Send /start to @ASJDeskBot so desk alarms reach the phone.
- Website link in the X, Instagram, YouTube, WhatsApp and Telegram bios; Google Publisher Center.
- Say what "combine the English" meant.
- After 17 Dec: switch off the old workers.dev address of asj-ask (Cloudflare sign-in).
