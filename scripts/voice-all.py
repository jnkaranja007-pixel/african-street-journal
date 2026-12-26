#!/usr/bin/env python3
"""Read every live story aloud, not only the front page's twelve.

Runs on GitHub Actions after the front page is recorded (.github/workflows/voice-all.yml),
with the same voice and the same rules for money and names (scripts/voice-stories.py).

The recordings are files of a GitHub release, not of the repository: a day is about
50 MB, and the site may hold 1 GB in all. What the site carries is one small list per
country, data/audio/<cc>.json, which the Listen button reads (story-kit.js):

    {"base": "https://ask.africanstreetjournal.com/audio/",
     "items": {"<slug>": [seconds, "<release date>", "<fingerprint of the text>"]}}

and the file is base + date + "/" + cc + "-" + slug + ".mp3". That address is the question
desk's Cloudflare worker (tools/ask-desk/worker.js), which fetches the file from release
audio-<date>: a release's own address carries the owner's account name, and the site never
publishes that (tools/stress/site-check.mjs, "private detail"). A story whose text changes
is recorded again. A release holds at most 1,000 files, so one serves a few days.

  plan    choose what to record, make sure there is a release, share the work out
  record  one machine's share: record each story and upload it
  merge   put the new recordings in the lists, drop the old ones
"""

import argparse
import datetime
import glob
import hashlib
import importlib.util
import json
import os
import re
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location('voice_stories', os.path.join(HERE, 'voice-stories.py'))
vs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(vs)

LISTS = os.path.join(vs.ROOT, 'data', 'audio')
BASE = 'https://ask.africanstreetjournal.com/audio/'
REPO = os.environ.get('GITHUB_REPOSITORY', 'jnkaranja007-pixel/african-street-journal')
RELEASE_DAYS = 4      # a new release every four days: fewer of them to look after
RELEASE_FILES = 950   # GitHub stops at 1,000 files in one release
KEEP_DAYS = 80        # about as long as the site's search keeps a story
# Speech outside this many words a minute is a fault (silence, a loop), not a reading.
SLOWEST, FASTEST = 90, 260


def gh(*args, check=True):
    done = subprocess.run(['gh', *args], capture_output=True, text=True, encoding='utf-8')
    if check and done.returncode:
        raise RuntimeError('gh %s: %s' % (args[0] + ' ' + args[1], (done.stderr or '').strip()[:300]))
    return done


def fingerprint(story):
    return hashlib.sha1('\n'.join(vs.story_parts(story)).encode('utf-8')).hexdigest()[:8]


def words_in(story):
    return len(' '.join(vs.story_parts(story)).split())


def read_list(cc):
    try:
        with open(os.path.join(LISTS, cc + '.json'), encoding='utf-8') as f:
            items = json.load(f).get('items')
        return items if isinstance(items, dict) else {}
    except (OSError, ValueError):
        return {}


def front_recordings():
    try:
        with open(os.path.join(vs.ROOT, 'data', 'audio.json'), encoding='utf-8') as f:
            return set(json.load(f).get('items') or {})
    except (OSError, ValueError):
        return set()


def choose(by_country):
    """Every live story with a page and words of its own, without a recording of its present text."""
    front = front_recordings()
    out = []
    for cc, stories in sorted((by_country or {}).items()):
        if not re.fullmatch(r'[a-z]{2}', str(cc)):
            continue
        have = read_list(cc)
        for s in stories or []:
            slug = str(s.get('slug') or '')
            if not re.fullmatch(r'[a-z0-9-]+', slug) or cc + '/' + slug in front or words_in(s) < 25:
                continue
            print_now = fingerprint(s)
            old = have.get(slug)
            if isinstance(old, list) and len(old) > 2 and old[2] == print_now:
                continue
            out.append({'cc': cc, 'slug': slug, 'h': print_now, 'words': words_in(s)})
    return out


def pick_release(releases, need, today):
    """The newest recordings release if it is young and has room, else today's name."""
    dated = sorted((r for r in releases if re.fullmatch(r'\d{4}-\d\d-\d\d', r['on'])), key=lambda r: r['on'])
    if dated:
        last = dated[-1]
        age = (today - datetime.date.fromisoformat(last['on'])).days
        if 0 <= age < RELEASE_DAYS and last['files'] + need <= RELEASE_FILES:
            return last['on'], False
        if last['on'] == today.isoformat():
            return last['on'], False
    return today.isoformat(), True


def list_releases():
    rows = gh('api', '--paginate', 'repos/%s/releases?per_page=100' % REPO,
              '-q', '.[]|select(.tag_name|startswith("audio-"))|"\\(.tag_name) \\(.assets|length)"').stdout
    out = []
    for row in rows.splitlines():
        tag, files = row.rsplit(' ', 1)
        out.append({'on': tag[len('audio-'):], 'files': int(files)})
    return out


def share_out(todo, machines):
    """Longest first, each to the machine with the least to read."""
    shares = [[] for _ in range(machines)]
    load = [0] * machines
    for t in sorted(todo, key=lambda t: (-t['words'], t['cc'], t['slug'])):
        i = load.index(min(load))
        shares[i].append(t)
        load[i] += t['words']
    return [s for s in shares if s]


def plan(args):
    todo = choose(vs.load_stories())
    total = len(todo)
    if args.limit > 0:
        todo = todo[:args.limit]
    # Three minutes of setting up a machine is not worth it for a story or two.
    machines = max(1, min(args.machines, (len(todo) + 7) // 8))
    shares = share_out(todo, machines) if todo else []
    on = ''
    if todo:
        on, new = pick_release(list_releases(), len(todo), datetime.datetime.utcnow().date())
        if new:
            gh('release', 'create', 'audio-' + on, '-R', REPO, '--prerelease', '--title', 'Recordings from ' + on,
               '--notes', 'Stories of The African Street Journal read aloud (Kokoro, voice "Heart"). '
                          'The Listen button on the site plays them from here.')
    with open(args.file, 'w', encoding='utf-8') as f:
        json.dump({'release': on, 'shares': shares}, f)
    print('[voice-all] %d stories without a recording, %d now, on %d machines, release audio-%s'
          % (total, len(todo), len(shares), on or 'none'))
    if os.environ.get('GITHUB_OUTPUT'):
        with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as f:
            f.write('machines=%s\n' % json.dumps(list(range(len(shares)))))
            f.write('count=%d\n' % len(todo))


def upload(on, path):
    for wait in (0, 20, 60):
        time.sleep(wait)
        done = gh('release', 'upload', 'audio-' + on, path, '-R', REPO, '--clobber', check=False)
        if done.returncode == 0:
            return
    raise RuntimeError('upload failed: ' + (done.stderr or '').strip()[:200])


def record(args):
    with open(args.file, encoding='utf-8') as f:
        work = json.load(f)
    share, on = work['shares'][args.machine], work['release']
    stories = {}
    for cc, rows in vs.load_stories().items():
        for s in rows or []:
            stories[cc + '/' + str(s.get('slug') or '')] = s
    from kokoro import KPipeline
    pipeline = KPipeline(lang_code='a', repo_id='hexgrad/Kokoro-82M')
    names = vs.load_pronunciations()
    made, started = [], time.time()
    for t in share:
        key = t['cc'] + '/' + t['slug']
        story = stories.get(key)
        if not story or fingerprint(story) != t['h']:
            print('[voice-all] %s changed since the plan, left for next time' % key)
            continue
        if time.time() - started > args.minutes * 60:
            print('[voice-all] out of time; the rest is left for the next run')
            break
        try:
            parts = [vs.say_names(vs.say_money(p), names) for p in vs.story_parts(story)]
            samples = vs.synthesise(pipeline, 'af_heart', 1.0, parts)
            seconds = 0 if samples is None else len(samples) / vs.SAMPLE_RATE
            pace = t['words'] / (seconds / 60) if seconds else 0
            if not SLOWEST <= pace <= FASTEST:
                print('[voice-all] %s: %d s for %d words does not sound right, skipped' % (key, seconds, t['words']))
                continue
            with tempfile.TemporaryDirectory() as tmp:
                path = os.path.join(tmp, t['cc'] + '-' + t['slug'] + '.mp3')
                vs.encode_mp3(samples, path, str(story.get('headline') or ''))
                upload(on, path)
        except Exception as e:  # one bad story must not stop the rest
            print('[voice-all] %s failed: %s' % (key, e))
            continue
        made.append({'cc': t['cc'], 'slug': t['slug'], 's': int(round(seconds)), 'on': on, 'h': t['h']})
        # Written after every story, so a machine that stops early still hands in its work.
        with open(args.out, 'w', encoding='utf-8') as f:
            json.dump(made, f)
        print('[voice-all] %s: %d s' % (key, round(seconds)), flush=True)
    print('[voice-all] recorded %d of %d in %d min' % (len(made), len(share), (time.time() - started) / 60))
    if share and not made:
        sys.exit(1)


def merged(old, new, cutoff):
    """One country's list: the new recordings over the old, without those past the cutoff."""
    items = {k: v for k, v in old.items() if isinstance(v, list) and len(v) > 1 and str(v[1]) >= cutoff}
    for n in new:
        items[n['slug']] = [n['s'], n['on'], n['h']]
    return dict(sorted(items.items()))


def merge(args):
    new = {}
    for path in sorted(glob.glob(args.recs)):
        with open(path, encoding='utf-8') as f:
            for n in json.load(f):
                new.setdefault(n['cc'], []).append(n)
    cutoff = (datetime.datetime.utcnow().date() - datetime.timedelta(days=KEEP_DAYS)).isoformat()
    os.makedirs(LISTS, exist_ok=True)
    codes = set(new) | {os.path.basename(p)[:-5] for p in glob.glob(os.path.join(LISTS, '*.json'))}
    total = 0
    for cc in sorted(codes):
        items = merged(read_list(cc), new.get(cc, []), cutoff)
        total += len(items)
        rows = ',\n'.join(' %s: %s' % (json.dumps(k), json.dumps(v, separators=(',', ':'))) for k, v in items.items())
        with open(os.path.join(LISTS, cc + '.json'), 'w', encoding='utf-8', newline='\n') as f:
            f.write('{"base":"%s","items":{\n%s\n}}\n' % (BASE, rows))
    print('[voice-all] %d new recordings, %d listed in %d countries' % (sum(map(len, new.values())), total, len(codes)))
    if args.prune:
        for r in list_releases():
            if re.fullmatch(r'\d{4}-\d\d-\d\d', r['on']) and r['on'] < cutoff:
                gh('release', 'delete', 'audio-' + r['on'], '-R', REPO, '--cleanup-tag', '--yes', check=False)
                print('[voice-all] release audio-%s is past %d days, removed' % (r['on'], KEEP_DAYS))


def check():
    """The parts that need neither a voice nor GitHub."""
    day = datetime.date(2026, 12, 26)
    ok = [
        ('a young release with room is used again', pick_release([{'on': '2026-12-24', 'files': 300}], 150, day) == ('2026-12-24', False)),
        ('a full one is not', pick_release([{'on': '2026-12-24', 'files': 900}], 150, day) == ('2026-12-26', True)),
        ('nor one four days old', pick_release([{'on': '2026-12-22', 'files': 3}], 5, day) == ('2026-12-26', True)),
        ('a release with another name is left alone', pick_release([{'on': 'test', 'files': 1}], 5, day) == ('2026-12-26', True)),
        ('a recording past the cutoff leaves the list', merged({'a': [60, '2026-09-01', 'x'], 'b': [61, '2026-12-01', 'y']}, [], '2026-10-07') == {'b': [61, '2026-12-01', 'y']}),
        ('a story recorded again replaces the old one', merged({'a': [60, '2026-12-20', 'x']}, [{'slug': 'a', 's': 70, 'on': '2026-12-24', 'h': 'z'}], '2026-10-07') == {'a': [70, '2026-12-24', 'z']}),
    ]
    lists = glob.glob(os.path.join(LISTS, '*.json'))
    ok.append(('every list gives the site\'s own address, never GitHub\'s', all('"base":"%s"' % BASE in open(p, encoding='utf-8').read() and 'github' not in open(p, encoding='utf-8').read() for p in lists)))
    shares = share_out([{'cc': 'ke', 'slug': str(i), 'words': 100 + i} for i in range(10)], 3)
    ok.append(('the work is shared out evenly and nothing is lost', sum(map(len, shares)) == 10 and max(map(len, shares)) - min(map(len, shares)) <= 1))
    todo = choose(vs.load_stories())
    keys = [t['cc'] + '/' + t['slug'] for t in todo]
    ok.append(('no story is listed twice, and none the front page already has', len(keys) == len(set(keys)) and not set(keys) & front_recordings()))
    for name, passed in ok:
        print('  %s  %s' % ('PASS' if passed else 'FAIL', name))
    print('[voice-all] %d stories have no recording, %d words' % (len(todo), sum(t['words'] for t in todo)))
    sys.exit(0 if all(p for _, p in ok) else 1)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('step', choices=['plan', 'record', 'merge', 'check'])
    ap.add_argument('--file', default='voice-plan.json')
    ap.add_argument('--machines', type=int, default=4)
    ap.add_argument('--limit', type=int, default=0, help='record at most this many (0 = all)')
    ap.add_argument('--machine', type=int, default=0)
    ap.add_argument('--minutes', type=int, default=75, help='start no new story after this long')
    ap.add_argument('--out', default='voice-made.json')
    ap.add_argument('--recs', default='made/*.json')
    ap.add_argument('--prune', action='store_true')
    args = ap.parse_args()
    {'plan': plan, 'record': record, 'merge': merge, 'check': lambda a: check()}[args.step](args)


if __name__ == '__main__':
    main()
