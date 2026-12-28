#!/usr/bin/env bash
# Puts the language pages that are ready on the site (translate-edition.yml).
#
# Called after each language and once more at the end. Until 28 Dec 2026 all eight languages
# went out together, so French waited for Zulu: a bigger edition kept yesterday's French front
# page up for an hour. Commits only what the language builders make. A push that fails leaves
# its commit here, and the next call sends it. Exit 1 = something is still not on main.
set -u
wait_s="${ASJ_PUSH_WAIT:-15}"
git config user.name 'asj-news-bot'
git config user.email 'github-actions[bot]@users.noreply.github.com'

# Folders are each language's "path": Somali lives in soomaali/ because so/ is Somalia.
for d in fr pt sw ar am ha soomaali zu; do [ -d "$d" ] && git add --all -- "$d"; done
# Retiring an old translated page (build-lang-pages.ps1, -RetireDays) also takes its
# hreflang line off the English page; those English pages go in this commit.
git add -u -- '*/index.html'
for l in fr pt sw ar am ha so zu; do
  for f in "data/briefs-$l.json" "data/pages-$l.json" "data/lang-$l.js" "data/lang-$l-full.js" "data/lang-$l-words.js"; do [ -f "$f" ] && git add -- "$f"; done
  [ -d "data/earlier/$l" ] && git add --all -- "data/earlier/$l"
done
if ! git diff --staged --quiet; then
  git commit -q -m "chore(asj-lang): language editions ($(date -u +%F))" || exit 1
fi
if [ "$(git rev-list --count origin/main..HEAD)" = 0 ]; then echo "No new translated pages."; exit 0; fi
for i in 1 2 3; do
  if git pull -q --rebase --autostash origin main && git push -q origin HEAD:main; then echo "Pushed."; exit 0; fi
  git rebase --abort 2>/dev/null
  echo "Push failed (attempt $i)"; [ "$i" = 3 ] || sleep "$wait_s"
done
exit 1
