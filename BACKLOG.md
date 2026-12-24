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

- (none open)

## Done

- [x] Two-hop fix check (22 Dec 2026, checked at 0925b64ad, no change): 15,398 language
      redirects, 0 two-hop, 0 missing.
- [x] English links on language pages (22 Dec 2026, da34c3303): 98 live language pages named
      an English redirect in hreflang and the sitemap after their story moved; now 0.
- [x] Two-hop language redirects (22 Dec 2026, f9b60a22b): old language addresses of a
      moved story now skip the retired page; 915 -> 4.
- [x] Voice fix check (18 Dec 2026, checked dfb1a24d8, no change): both voice runs after
      tonight's desk succeeded (commits 2fd6e1fb5, 8fa7c7598). Pin stays.
- [x] Retired-redirect fix check (17 Dec 2026, checked at 4fdde0799, no change): log lines
      fr 3, pt 4, sw 8, ar 8 on the first run, 1 each on the second; 0 of 11,787 language
      redirects now point at an English redirect or a missing page.
- [x] Double edition (17 Dec 2026, 4fdde0799): a queued second desk run read a stale
      checkout and wrote a second paid edition; the guard now reads newest main.
- [x] Day-session audit (16 Dec 2026): the 35 long stories were checked against their
      packets (names, years): faithful, including the French and Spanish sources (Senegal
      ID, Malabo Russian centre, Niger-Iran). Translation rejections heal on the next run
      (final coverage fr 255, pt 260, sw 258, ar 254 of 261). 70 live pages across all 9
      editions: 0 defects. Rail job's 10 Dec failure was already fixed (8edfe2b74f).
      The 19 two-hop retired pages: fixed in ff3752a5c4 (see the job above).

- [x] Deeper lead stories (16 Dec 2026, report only, no change): cost $0.42 vs $0.41; 40
      offered, 19 over 220 words by the desk's count; 8 read, no repetition or padding.
      Packet fact-check NOT done (artifact downloads blocked). See reports/2026-12-16.md.
- [x] Date stamps in the packet (16 Dec 2026, report only): Format-PacketStamp tested on
      pwsh 7.4.16 with a real [datetime]: "2026-12-16 01:50 UTC (Wednesday)". Live packet
      not seen (artifact blocked).
- [x] Site size after language retirement (16 Dec 2026, checked at 4f02b3b0e, no change):
      744.0 MB -> 598.2 MB (146 MB freed), 614.4 MB a day later; new pages fr 128, pt 55,
      sw 57, ar 80; 0 hreflang or sitemap entries to retired pages; 19 two-hop redirects.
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

- Allow africanstreetjournal.com, ask.africanstreetjournal.com and
  productionresultssa0.blob.core.windows.net (run artifacts) and download.pytorch.org in the cloud environment's
  network settings (live sweep, Ask test, link checks and artifact reads are blocked).
- Top up OpenRouter credit: it ran out (HTTP 402) during the 23 Dec edition. On 24 Dec it
  was -$0.20 and both desk runs failed (Gemini free tier hit its 500-a-day limit): no 24 Dec
  edition. Issues #15, #17 and #18 are all this. After topping up, run the desk by hand.
- Market listings stuck since 11 Dec (issue #16): AFX blocks GitHub and Cloudflare, so only the
  PC task "ASJ markets refresh" (scripts/refresh-markets-desktop.ps1, 18:30) updates them.
  It has not run since 11 Dec: turn the PC on or check the task.
- Blocked jobs, waiting on the network item above (they also need the outlet sites allowed):
  - Dead source links: check outlet links on the last 7 days of stories (at most 300 URLs,
    10-second timeout), list the worst outlets, report only.
  - Ask smoke test: two questions ("What is the top news today?", "Latest from Kenya"); check
    they lead with today's edition, cite correctly, no filler. At most two a night.
- Send /start to @ASJDeskBot so desk alarms reach the phone.
- Website link in the X, Instagram, YouTube, WhatsApp and Telegram bios; Google Publisher Center.
- Say what "combine the English" meant.
- After 17 Dec: switch off the old workers.dev address of asj-ask (Cloudflare sign-in).
