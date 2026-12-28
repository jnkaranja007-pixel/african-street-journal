#!/usr/bin/env bash
# Puts the language pages that are ready on the site (translate-edition.yml).
#
# Called after each language and once more at the end. Until 28 Dec 2026 all eight languages
# went out together, so French waited for Zulu: a bigger edition kept yesterday's French front
# page up for an hour. Commits only what the language builders make. A push that fails leaves
# its commit here, and the next call sends it. Exit 1 = something is still not on main.
#
# When somebody else changed the same pages meanwhile, the translations are kept and the
# pages are made again on top of the newer site (make_again). On 28 Dec 2026 a change of
# layout rewrote 680 Zulu pages while the eight languages were being translated, the two
# versions did not fit together, and 74 minutes of translations were thrown away.
set -u
wait_s="${ASJ_PUSH_WAIT:-15}"
git config user.name 'asj-news-bot'
git config user.email 'github-actions[bot]@users.noreply.github.com'

# Folders are each language's "path": Somali lives in soomaali/ because so/ is Somalia.
folder() { [ "$1" = so ] && echo soomaali || echo "$1"; }
save() {
  local l d f
  for l in fr pt sw ar am ha so zu; do
    d="$(folder "$l")"; [ -d "$d" ] && git add --all -- "$d"
    for f in "data/briefs-$l.json" "data/pages-$l.json" "data/lang-$l.js" "data/lang-$l-full.js" "data/lang-$l-words.js"; do [ -f "$f" ] && git add -- "$f"; done
    [ -d "data/earlier/$l" ] && git add --all -- "data/earlier/$l"
  done
  # Retiring an old translated page (build-lang-pages.ps1, -RetireDays) also takes its
  # hreflang line off the English page; those English pages go in this commit.
  git add -u -- '*/index.html'
  git diff --staged --quiet || git commit -q -m "chore(asj-lang): language editions ($(date -u +%F))"
}
make_pages() {
  if [ -n "${ASJ_MAKE_PAGES:-}" ]; then bash "$ASJ_MAKE_PAGES" "$1"; return; fi   # the test's stand-in
  pwsh -NoProfile -Command "./scripts/build-lang-pages.ps1 -Lang $1; if (-not \$?) { exit 1 }; ./scripts/build-lang-data.ps1 -Lang $1; if (-not \$?) { exit 1 }"
}
make_again() {
  local mine changed l d
  mine="$(git rev-parse HEAD)"
  changed="$(git diff --name-only "$(git merge-base origin/main HEAD)" HEAD)"
  git reset -q --hard origin/main || return 1
  for l in fr pt sw ar am ha so zu; do
    d="$(folder "$l")"
    grep -qE "^($d/|data/(briefs|pages|lang)-$l[.-]|data/earlier/$l/)" <<<"$changed" || continue
    if git cat-file -e "$mine:data/briefs-$l.json" 2>/dev/null; then git show "$mine:data/briefs-$l.json" > "data/briefs-$l.json"; fi
    # The translations are what cannot be made again: they are saved even without their pages.
    if make_pages "$l"; then echo "[$l] pages made again on the newer site"
    else echo "::warning::[$l] pages could not be made again; the translations are kept"; git checkout -q -- "$d" 2>/dev/null; git clean -fdq -- "$d"; fi
  done
  save
}

save || exit 1
if [ "$(git rev-list --count origin/main..HEAD)" = 0 ]; then echo "No new translated pages."; exit 0; fi
for i in 1 2 3 4; do
  if git pull -q --rebase --autostash origin main && git push -q origin HEAD:main; then echo "Pushed."; exit 0; fi
  clash="$(git diff --name-only --diff-filter=U | wc -l)"
  git rebase --abort 2>/dev/null
  if [ "$clash" -gt 0 ]; then echo "$((clash)) pages were changed by somebody else meanwhile"; make_again || exit 1; continue; fi
  echo "Push failed (attempt $i)"; [ "$i" = 4 ] || sleep "$wait_s"
done
exit 1
