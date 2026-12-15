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

- [ ] Language page lists: commit 63ae5c1c96 (15 Dec) puts about 1,700 lost pages per big
      edition back on data/pages-<lang>.json and turns old duplicate addresses of a story
      into redirects. After the first language run that includes it, check on the live site
      and in the repo: pages-fr/pt/sw/ar.json grew by roughly 1,600-1,800 entries each, the
      same story id is listed at most once per edition, an old duplicate address redirects
      to the current one, and no "Latest" list is empty. Report the numbers. Fix
      scripts/build-lang-pages.ps1 only for a clear bug.
- [ ] Date bug sweep: search scripts/ for dates taken from ConvertFrom-Json with a [string]
      cast or .Substring(0,10) instead of Get-IsoDay / Get-IsoInstant (pwsh turns them into
      [datetime]). The cloud has pwsh 7, so reproduce each one before fixing it.
- [ ] Dead source links: check the outlet links on the last 7 days of stories (at most 300
      URLs, 10-second timeout). List the outlets whose links fail most. Report only; do not
      drop outlets.
- [ ] Accessibility pass on the home page, one English story and one Arabic story at phone
      size (Playwright if it installs, otherwise read the HTML and CSS): missing alt text,
      heading order, contrast, visible focus, tap targets under 44 px. Fix small things.
- [ ] Phone page weight: bytes downloaded for the home page and one story page. List the
      five biggest files and what could shrink without changing the look. Report only.
- [ ] Big images for Google: Discover and Top Stories prefer images at least 1200 px wide.
      Story photos are 720 px and the article data points at the country share image.
      Write a short proposal (cost in page weight, what changes). Proposal only.
- [ ] Ask smoke test: ask ask.africanstreetjournal.com two questions ("What is the top news
      today?" and "Latest from Kenya") and check the answers lead with today's edition, cite
      correctly and have no filler. At most two questions a night (they spend the Ask
      key's credit).

## Done

- [x] Language pictures (14 Dec 2026, day session): every story page in all eight editions
      has exactly one picture, placed after the opening paragraph.

## For daytime sessions (the night shift has no connected apps)

- Reader feedback: read new answers on the language feedback form (Jotform, read only) and
  summarise them per language. Never reply to anyone.

## Needs the owner (the night shift never does these)

- Top up OpenRouter credit (about $4.38 on 14 Dec 2026, roughly $0.35 a day, so empty
  around 26 Dec).
- Send /start to @ASJDeskBot so desk alarms reach the phone.
- Website link in the X, Instagram, YouTube, WhatsApp and Telegram bios; Google Publisher Center.
- Say what "combine the English" meant.
- After 17 Dec: switch off the old workers.dev address of asj-ask (Cloudflare sign-in).
