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

French and Portuguese too (27 Dec 2026): the translated stories, each by a voice of its own
language. Their lists are data/audio/fr/<cc>.json and data/audio/pt/<cc>.json, and their
files start with the language: fr-ci-<slug>.mp3. The other languages have no free voice.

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
RELEASE_DAYS = 3      # a new release every three days: fewer of them to look after
RELEASE_FILES = 950   # GitHub stops at 1,000 files in one release
KEEP_DAYS = 80        # about as long as the site's search keeps a story
# Kokoro's language and voice for each. Tried on 27 Dec 2026: a recogniser wrote down what it
# heard, and all but the names came back as written.
VOICES = {'en': ('a', 'af_heart'), 'fr': ('f', 'ff_siwis'), 'pt': ('p', 'pf_dora')}
# Speech outside this many words a minute is a fault (silence, a loop), not a reading.
SLOWEST, FASTEST = 90, 260


def gh(*args, check=True):
    done = subprocess.run(['gh', *args], capture_output=True, text=True, encoding='utf-8')
    if check and done.returncode:
        raise RuntimeError('gh %s: %s' % (args[0] + ' ' + args[1], (done.stderr or '').strip()[:300]))
    return done


def fingerprint(story):
    return hashlib.sha1('\n'.join(vs.story_parts(story)).encode('utf-8')).hexdigest()[:8]


def figure_words(whole, part):
    """How many words a figure takes to say: 9,732.2 is eight."""
    whole = whole.replace(',', '')
    if not part and re.fullmatch(r'(?:1[1-9]|20)\d\d', whole):
        return 3   # a year
    n, words, group = int(whole), 0, 0
    while n:
        n, three = divmod(n, 1000)
        rest = three % 100
        words += (2 if three >= 100 else 0) + (0 if not rest else 1 if rest <= 20 or rest % 10 == 0 else 2)
        words += 1 if group and three else 0   # thousand, million
        group += 1
    return (words or 1) + (1 + len(part) if part else 0)


def words_in(story):
    """The words as they are said. "CFA9,732.2 billion" was counted as two, so a sound
    recording of Cameroon's budget story looked too slow and was thrown away in every run
    (28 Dec 2026). Over that day's 228 recordings the pace runs from 117 to 168 this way,
    from 93 to 157 when a figure counts as one word."""
    total = 0
    for token in ' '.join(vs.story_parts(story)).split():
        figures = re.findall(r'(\d+(?:,\d{3})*)(?:[.,](\d+))?', token)
        total += sum(figure_words(*f) for f in figures) or 1
        if figures and re.search(r'[%$\u20ac\u00a3A-Za-z]', token):
            total += 1   # percent, dollars
    return total


def list_dir(lang):
    return LISTS if lang == 'en' else os.path.join(LISTS, lang)


def file_name(lang, cc, slug):
    return ('' if lang == 'en' else lang + '-') + cc + '-' + slug + '.mp3'


def translated(lang):
    """Every translation on file in this language, by article."""
    try:
        with open(os.path.join(vs.ROOT, 'data', 'briefs-%s.json' % lang), encoding='utf-8') as f:
            return json.load(f).get('stories') or {}
    except (OSError, ValueError) as e:
        print('[voice-all] no stories in %s: %s' % (lang, e))
        return {}


def stories_in(lang):
    """The live stories by country, in this language: only those translated."""
    english = vs.load_stories()
    if lang == 'en':
        return english
    done = translated(lang)
    out = {}
    for cc, rows in english.items():
        for s in rows or []:
            t = done.get(str(s.get('articleId') or ''))
            if t and t.get('headline') and t.get('paragraphs'):
                out.setdefault(cc, []).append({'slug': s.get('slug'), 'headline': t['headline'], 'dek': t.get('dek'), 'paragraphs': t['paragraphs']})
    return out


def speech_words(lang):
    with open(os.path.join(vs.ROOT, 'data', 'speech-words.json'), encoding='utf-8') as f:
        return json.load(f)[lang]


def say_in(lang, text, words):
    """French or Portuguese as it is spoken: thousands in one piece, money and units in words."""
    text = text.replace('\u202f', ' ').replace('\u00a0', ' ')
    group = r'[. ]' if lang == 'pt' else ' '
    text = re.sub(r'(?<![\d.,])(\d{1,3})((?:' + group + r'\d{3})+)(?!\d)', lambda m: m.group(1) + re.sub(r'\D', '', m.group(2)), text)
    big = r'(?:millions?|milliards?|billions?|milh(?:\u00f5es|\u00e3o)|bili(?:\u00f5es|\u00e3o))'
    amount = r'(\d+(?:[.,]\d+)?)((?:\s(?:mille|mil|' + big + r')\b)*)'
    for code, name in words['money']:
        def spoken(m, name=name):
            scale = m.group(2) or ''
            of = ' ' + words['of'] if re.search(big + '$', scale) else ''
            return m.group(1) + scale + of + ' ' + name
        text = re.sub(r'(?<![A-Za-z0-9$])(?:' + code + r')\s?' + amount, spoken, text)
        text = re.sub(r'(?<=\d)\s?(?:' + code + r')(?![A-Za-z0-9$])', ' ' + name, text)
        text = re.sub(r'(\b' + big + r')\s(?:' + words['of'] + r'\s)?(?:' + code + r')(?![A-Za-z0-9$])', r'\1 ' + words['of'] + ' ' + name, text)
    for code, name in words['units']:
        text = re.sub(r'(?<=\d)\s?(?:' + code + r')(?![A-Za-z0-9/])', ' ' + name, text)
    return text


def read_list(cc, lang='en'):
    try:
        with open(os.path.join(list_dir(lang), cc + '.json'), encoding='utf-8') as f:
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


def choose(by_country, lang='en'):
    """Every live story with a page and words of its own, without a recording of its present text."""
    front = front_recordings() if lang == 'en' else set()
    out = []
    for cc, stories in sorted((by_country or {}).items()):
        if not re.fullmatch(r'[a-z]{2}', str(cc)):
            continue
        have = read_list(cc, lang)
        for s in stories or []:
            slug = str(s.get('slug') or '')
            if not re.fullmatch(r'[a-z0-9-]+', slug) or cc + '/' + slug in front or words_in(s) < 25:
                continue
            print_now = fingerprint(s)
            old = have.get(slug)
            if isinstance(old, list) and len(old) > 2 and old[2] == print_now:
                continue
            out.append({'lang': lang, 'cc': cc, 'slug': slug, 'h': print_now, 'words': words_in(s)})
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
    for t in sorted(todo, key=lambda t: (-t['words'], t.get('lang', ''), t['cc'], t['slug'])):
        i = load.index(min(load))
        shares[i].append(t)
        load[i] += t['words']
    return [s for s in shares if s]


def plan(args):
    langs = [x for x in args.langs.split(',') if x in VOICES]
    each = [choose(stories_in(x), x) for x in langs]
    total = sum(map(len, each))
    if args.limit > 0:
        # A trial hears every language, not the first one only.
        each = [x[:(args.limit + len(langs) - 1) // len(langs)] for x in each]
    # English first, should a release run out of room.
    todo = [t for x in each for t in x][:RELEASE_FILES]
    print('[voice-all] ' + ', '.join('%s %d' % (x, len(y)) for x, y in zip(langs, each)))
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
    for lang in sorted({t['lang'] for t in share}):
        for cc, rows in stories_in(lang).items():
            for s in rows or []:
                stories[lang + '/' + cc + '/' + str(s.get('slug') or '')] = s
    from kokoro import KPipeline
    pipelines = {}
    names = vs.load_pronunciations()
    # One language after another, English first, so each voice is loaded once.
    share = sorted(share, key=lambda t: list(VOICES).index(t['lang']))
    made, started = [], time.time()
    for t in share:
        lang = t['lang']
        key = lang + '/' + t['cc'] + '/' + t['slug']
        story = stories.get(key)
        if not story or fingerprint(story) != t['h']:
            print('[voice-all] %s changed since the plan, left for next time' % key)
            continue
        if time.time() - started > args.minutes * 60:
            print('[voice-all] out of time; the rest is left for the next run')
            break
        try:
            if lang not in pipelines:
                pipelines[lang] = KPipeline(lang_code=VOICES[lang][0], repo_id='hexgrad/Kokoro-82M')
            if lang == 'en':
                parts = [vs.say_names(vs.say_money(p), names) for p in vs.story_parts(story)]
            else:
                words = speech_words(lang)
                parts = [say_in(lang, p, words) for p in vs.story_parts(story)]
            samples = vs.synthesise(pipelines[lang], VOICES[lang][1], 1.0, parts)
            seconds = 0 if samples is None else len(samples) / vs.SAMPLE_RATE
            pace = t['words'] / (seconds / 60) if seconds else 0
            if not SLOWEST <= pace <= FASTEST:
                print('[voice-all] %s: %d s for %d words does not sound right, skipped' % (key, seconds, t['words']))
                continue
            with tempfile.TemporaryDirectory() as tmp:
                path = os.path.join(tmp, file_name(lang, t['cc'], t['slug']))
                vs.encode_mp3(samples, path, str(story.get('headline') or ''))
                upload(on, path)
        except Exception as e:  # one bad story must not stop the rest
            print('[voice-all] %s failed: %s' % (key, e))
            continue
        made.append({'lang': lang, 'cc': t['cc'], 'slug': t['slug'], 's': int(round(seconds)), 'on': on, 'h': t['h']})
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
                new.setdefault((n.get('lang', 'en'), n['cc']), []).append(n)
    cutoff = (datetime.datetime.utcnow().date() - datetime.timedelta(days=KEEP_DAYS)).isoformat()
    codes = set(new)
    for lang in VOICES:
        os.makedirs(list_dir(lang), exist_ok=True)
        codes |= {(lang, os.path.basename(p)[:-5]) for p in glob.glob(os.path.join(list_dir(lang), '*.json'))}
    total = 0
    for lang, cc in sorted(codes):
        items = merged(read_list(cc, lang), new.get((lang, cc), []), cutoff)
        total += len(items)
        rows = ',\n'.join(' %s: %s' % (json.dumps(k), json.dumps(v, separators=(',', ':'))) for k, v in items.items())
        with open(os.path.join(list_dir(lang), cc + '.json'), 'w', encoding='utf-8', newline='\n') as f:
            f.write('{"base":"%s","items":{\n%s\n}}\n' % (BASE, rows))
    print('[voice-all] %d new recordings, %d listed in %d lists' % (sum(map(len, new.values())), total, len(codes)))
    if args.prune:
        for r in list_releases():
            if re.fullmatch(r'\d{4}-\d\d-\d\d', r['on']) and r['on'] < cutoff:
                gh('release', 'delete', 'audio-' + r['on'], '-R', REPO, '--cleanup-tag', '--yes', check=False)
                print('[voice-all] release audio-%s is past %d days, removed' % (r['on'], KEEP_DAYS))


def check():
    """The parts that need neither a voice nor GitHub."""
    day = datetime.date(2026, 12, 26)
    fr, pt = speech_words('fr'), speech_words('pt')
    ok = [
        ('French money, thousands and units are said in words', say_in('fr', 'Un fonds de 41,6 milliards N$, soit 48\u202f800 US$, \u00e0 5 km', fr) == 'Un fonds de 41,6 milliards de dollars namibiens, soit 48800 dollars am\u00e9ricains, \u00e0 5 kilom\u00e8tres'),
        ('a sign before the amount goes after it', say_in('fr', 'NLe760,08 millions et FCFA 2 500', fr) == '760,08 millions de leones et 2500 francs CFA'),
        ('Portuguese likewise', say_in('pt', 'custa 70.000 FCFA ou N$26,08', pt) == 'custa 70000 francos CFA ou 26,08 d\u00f3lares namibianos'),
        ('a million is not cut to a thousand', say_in('pt', 'US$3 milh\u00f5es e US$ 5 mil', pt) == '3 milh\u00f5es de d\u00f3lares americanos e 5 mil d\u00f3lares americanos'),
        ('francs CFA already in words stay as they are', say_in('fr', '3 millions de francs CFA et 500 francs CFA', fr) == '3 millions de francs CFA et 500 francs CFA'),
        ('years, dates and decimals are left alone', say_in('pt', 'em 2026, 25 de dezembro, 6,5%', pt) == 'em 2026, 25 de dezembro, 6,5%'),
        ('a French file starts with its language', file_name('fr', 'ci', 'abc') == 'fr-ci-abc.mp3' and file_name('en', 'ke', 'abc') == 'ke-abc.mp3'),
        ('a young release with room is used again', pick_release([{'on': '2026-12-24', 'files': 300}], 150, day) == ('2026-12-24', False)),
        ('a full one is not', pick_release([{'on': '2026-12-24', 'files': 900}], 150, day) == ('2026-12-26', True)),
        ('nor one three days old', pick_release([{'on': '2026-12-23', 'files': 3}], 5, day) == ('2026-12-26', True)),
        ('a release with another name is left alone', pick_release([{'on': 'test', 'files': 1}], 5, day) == ('2026-12-26', True)),
        ('a recording past the cutoff leaves the list', merged({'a': [60, '2026-09-01', 'x'], 'b': [61, '2026-12-01', 'y']}, [], '2026-10-07') == {'b': [61, '2026-12-01', 'y']}),
        ('a story recorded again replaces the old one', merged({'a': [60, '2026-12-20', 'x']}, [{'slug': 'a', 's': 70, 'on': '2026-12-24', 'h': 'z'}], '2026-10-07') == {'a': [70, '2026-12-24', 'z']}),
    ]
    said = lambda text: words_in({'headline': text})
    budget = ('Cameroon sets 2027 budget at CFA9,732.2 billion. The plan is 41.4% of the 23,500 billion total, with '
              'spending of CFA6,905.5 billion and a deficit of 948.8 billion.')
    ok += [
        ('words without a figure count as they stand', said('The bank cut its rate in March.') == 7),
        ('a year is three words and 9,732.2 is eight', said('In 2027.') == 4 and figure_words('9,732', '2') == 8),
        ('zero, round and long figures are counted', [figure_words(x, '') for x in ('0', '20', '45', '500', '1,000,000')] == [1, 1, 2, 2, 2]),
        ('a story full of figures is not taken for a slow recording', said(budget) > 1.7 * len(budget.split())),
    ]
    lists = glob.glob(os.path.join(LISTS, '**', '*.json'), recursive=True)
    ok.append(('every list gives the site\'s own address, never GitHub\'s', all('"base":"%s"' % BASE in open(p, encoding='utf-8').read() and 'github' not in open(p, encoding='utf-8').read() for p in lists)))
    shares = share_out([{'lang': 'en', 'cc': 'ke', 'slug': str(i), 'words': 100 + i} for i in range(10)], 3)
    ok.append(('the work is shared out evenly and nothing is lost', sum(map(len, shares)) == 10 and max(map(len, shares)) - min(map(len, shares)) <= 1))
    todo = choose(vs.load_stories())
    keys = [t['cc'] + '/' + t['slug'] for t in todo]
    ok.append(('no story is listed twice, and none the front page already has', len(keys) == len(set(keys)) and not set(keys) & front_recordings()))
    for lang in ('fr', 'pt'):
        rows = [s for x in stories_in(lang).values() for s in x]
        # The file, not tonight's list: for an hour after the English edition the new stories
        # are not translated yet, and that is no fault (it stopped the English voice, 27 Dec 2026).
        ok.append(('there are translations on file in ' + lang, sum(1 for t in translated(lang).values() if t.get('headline') and t.get('paragraphs')) > 50))
        print('[voice-all] %d of tonight\'s stories are translated in %s' % (len(rows), lang))
        left = [say_in(lang, p, speech_words(lang)) for s in rows for p in vs.story_parts(s)]
        left = [p for p in left if re.search(r'\d\s?(?:FCFA|N\$|US\$)|(?:FCFA|N\$|US\$)\s?\d', p)]
        ok.append(('no money sign is left in ' + lang + ('' if not left else ': ' + ascii(left[0][:120])), not left))
    for name, passed in ok:
        print('  %s  %s' % ('PASS' if passed else 'FAIL', name))
    print('[voice-all] %d stories have no recording, %d words' % (len(todo), sum(t['words'] for t in todo)))
    sys.exit(0 if all(p for _, p in ok) else 1)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('step', choices=['plan', 'record', 'merge', 'check'])
    ap.add_argument('--file', default='voice-plan.json')
    ap.add_argument('--machines', type=int, default=6)
    ap.add_argument('--langs', default='en,fr,pt')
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
