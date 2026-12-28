#!/usr/bin/env bash
# Runs publish-languages.sh in a real, throwaway git repository. No network, no key.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
base="$(mktemp -d)"; trap 'rm -rf "$base"' EXIT
export ASJ_PUSH_WAIT=0 GIT_CONFIG_NOSYSTEM=1
ran=0; failed=0
that() { ran=$((ran+1)); if [ "$2" = "$3" ]; then :; else failed=$((failed+1)); echo "FAIL $1: wanted '$2', got '$3'"; fi; }
on_main() { git -C "$base/remote.git" show "main:$1" 2>/dev/null || echo none; }
commits() { git -C "$base/remote.git" rev-list --count main; }
run() { (cd "$base/run" && bash "$here/publish-languages.sh" >"$base/said" 2>&1); echo $?; }

git init -q --bare -b main "$base/remote.git"
git clone -q "$base/remote.git" "$base/run" 2>/dev/null
cd "$base/run" && git checkout -q -b main 2>/dev/null
git config user.name t; git config user.email t@example.invalid; git config core.autocrlf false
mkdir -p fr soomaali ke/story data/earlier/fr
echo old > fr/index.html; echo old > soomaali/index.html; echo '{}' > data/briefs-fr.json
printf 'top\n\n\n\nlink fr\n' > ke/story/index.html; echo english > data/briefs.js
git add -A; git commit -q -m start; git push -q -u origin main 2>/dev/null
git clone -q "$base/remote.git" "$base/other"
git -C "$base/other" config user.name o; git -C "$base/other" config user.email o@example.invalid

that 'nothing new is no commit' '0 1' "$(run) $(commits)"

# French is ready, Somali is not: French goes out alone.
echo new > fr/index.html; mkdir -p fr/a; echo story > fr/a/index.html; echo '{"a":1}' > data/briefs-fr.json
echo day > data/earlier/fr/ke.json; printf 'top\n\n\n\n' > ke/story/index.html
echo half-done > data/briefs.js; echo note > stray.txt
that 'French is pushed' '0 2' "$(run) $(commits)"
that 'its front page' new "$(on_main fr/index.html)"
that 'its new story' story "$(on_main fr/a/index.html)"
that 'its earlier stories' day "$(on_main data/earlier/fr/ke.json)"
that 'the English page of a retired translation' top "$(on_main ke/story/index.html | tr -d '\n')"
that 'Somali is still the old one' old "$(on_main soomaali/index.html)"
that 'other data stays out' english "$(on_main data/briefs.js)"
that 'a stray file stays out' none "$(on_main stray.txt)"
that 'unfinished work is still in the folder' half-done "$(cat data/briefs.js)"

# Somebody else pushes while the next language is being made.
(cd "$base/other" && git pull -q && echo theirs > notes.md && git add -A && git commit -q -m other && git push -q origin HEAD:main)
echo new > soomaali/index.html
that 'Somali lands on top' '0 4' "$(run) $(commits)"
that 'and keeps the other push' 'theirs new' "$(on_main notes.md) $(on_main soomaali/index.html)"

# The push is refused every time: the commit waits, and the next call sends it.
printf '#!/bin/sh\nexit 1\n' > "$base/remote.git/hooks/pre-receive"; chmod +x "$base/remote.git/hooks/pre-receive"
echo newer > fr/index.html
that 'a refused push is said' '1 4' "$(run) $(commits)"
that 'four tries' 4 "$(grep -c 'Push failed' "$base/said")"
rm "$base/remote.git/hooks/pre-receive"
that 'the next call sends it, with nothing new made' '0 newer' "$(run) $(on_main fr/index.html)"
that 'and then there is nothing left' 0 "$(git rev-list --count origin/main..HEAD)"

# Somebody changes the layout of the same pages while a language is being translated, as on
# 28 Dec 2026. The stand-in builder makes a page from the layout and the translations.
cat > "$base/make.sh" <<'MAKE'
d="$1"; [ "$d" = so ] && d=soomaali
[ -f broken ] && [ "$(cat broken)" = "$1" ] && { echo half > "$d/index.html"; echo x > "$d/half.html"; exit 1; }
echo "$(cat layout) $(cat "data/briefs-$1.json")" > "$d/index.html"
MAKE
export ASJ_MAKE_PAGES="$base/make.sh"
push_other() { (cd "$base/other" && git pull -q --rebase origin main && eval "$1" && git add -A && git commit -q -m other && git push -q origin HEAD:main); }
push_other 'echo A > layout'
(cd "$base/run" && git pull -q --rebase --autostash origin main)
push_other 'echo B > layout; echo "B before" > fr/index.html; echo "B before" > soomaali/index.html; printf "top\n\n\n\nnew picture\n" > ke/story/index.html'
echo '{"a":2}' > data/briefs-fr.json; echo 'A {"a":2}' > fr/index.html
that 'a clash is not a loss' 0 "$(run)"
that 'the new translations, in the new layout' 'B {"a":2}' "$(on_main fr/index.html)"
that 'and their file' '{"a":2}' "$(on_main data/briefs-fr.json)"
that 'the other language keeps the page it was given' 'B before' "$(on_main soomaali/index.html)"
that 'the English page keeps the other change' 'topnew picture' "$(on_main ke/story/index.html | tr -d '\n')"
that 'nothing is left behind' '0 0' "$(git rev-list --count origin/main..HEAD) $(git status --porcelain -- fr soomaali data | wc -l | tr -d ' ')"

# The pages cannot be made again: the translations are still saved, and no half-made page.
push_other 'echo C > layout; echo "C before" > soomaali/index.html; echo so > broken'
echo '{"s":1}' > data/briefs-so.json; echo 'B {"s":1}' > soomaali/index.html
that 'translations are kept when the pages fail' '0 {"s":1}' "$(run) $(on_main data/briefs-so.json)"
that 'with the page the site had' 'C before none' "$(on_main soomaali/index.html) $(on_main soomaali/half.html)"

[ "$failed" = 0 ] || { echo "[publish-languages] $failed of $ran checks failed."; exit 1; }
echo "[publish-languages] OK - $ran checks"
