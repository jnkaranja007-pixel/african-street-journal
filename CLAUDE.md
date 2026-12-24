# Working on The African Street Journal

## Locked by the owner: the front page

The front page is a big continent with the six top stories sliding in one card under it,
on every screen. The owner chose this on 24 December 2026.

- **Positions and sizes are locked.** Do not move, shrink or cover the continent or the
  sliding stories, unless the owner asks for that in their own words. Never put the stories
  beside the continent, and never turn them into a list.
- **No accidents.** An edit about something else must not touch them. If yours would, find
  another way.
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

## Also read

- `DESIGN.md`: how the site looks and why.
- `HANDOFF.md`: how it runs and what has been done.
