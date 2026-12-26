# Working on The African Street Journal

## Locked by the owner: the front page

The front page is a big continent with the six top stories sliding in one card under it,
on every screen. The owner chose this on 24 December 2026.

- **Positions and sizes are locked.** Do not move, shrink or cover the continent or the
  sliding stories, unless the owner asks for that in their own words. Never put the stories
  beside the continent, and never turn them into a list.
- **No accidents.** An edit about something else must not touch them. If yours would, find
  another way.
- **One screen, no scrolling.** On a computer, as on a phone, the whole front page fits the
  window: name, continent, the card with the six stories, the country strip. The owner asked
  for this on 25 December 2026. Their laptop leaves a page about 1280 by 550, so check there.
- **No empty band on phones.** The front page ends exactly at the browser's bar, in Safari,
  Chrome and every other phone browser (`floatingBarGap` in `app.js`, the strip's styles).
  The owner checked it on their own phone and locked it too.
- **Improvements are welcome.** A new feature or a fix may be built into them as long as
  everything stays where it is. Show the owner one picture and wait for a yes before it
  goes live.
- The daily run changes which six stories are shown. That is normal.

Before you commit, run `scripts/test-front-lock.ps1`. It fails when any of their code
changed. By accident: undo that part. On purpose: run it with `-Update -Why 'what and why'`.
`tools/stress/site-check.mjs` measures the positions and sizes in a real browser. GitHub
runs both on every change.

## Pages fit a laptop

The owner's rule for every page on a computer (25 December 2026): at 100% zoom in a window of
about 1280 by 550, a reader sees what they came for without scrolling. Signals shows one
section at a time, with tabs and arrows, on every width. The Atlas and its legend fit the
window. The top band goes away while a page scrolls down and comes back on the way up. Keep
headings modest and headers short, and never make text bigger unasked.

## Working with the owner

- **Plain and short.** They read on a phone. One finished picture and a short answer, not a list
  of fixes to review. Say plainly what was not checked.
- **All 55 countries, every language.** They use Kenya as the example because they are from
  there. Never check only Kenya.
- **Free, without lower quality.** No paid photos. Say what anything costs before using it.
- **A picture on every story, today's and every future one.** Never an unnamed person beside a
  story. After a change to the photo search, look at the pictures by eye.
- **Things readers can use** come before tidying. This is meant to be the main news source for
  1.5 billion people; never call it a small site.
- They dislike rows that fold open and closed, white bands, empty space, text made bigger, and
  the same picture twice. They like swiping to the next story and how smooth the X app feels.
- **The front page is locked** (above). Anything else may be improved.
- Opening accounts, spending money, keys and passwords are the owner's to do.
- This is a personal project and a public repository. Commit with the owner's personal GitHub
  account or a noreply address, never with an address or login from anywhere else, and put
  nothing private in it.

## Also read

- `HANDOFF.md`: start with "Start here": what is live, how to ship, what is next.
- `DESIGN.md`: how the site looks and why.
