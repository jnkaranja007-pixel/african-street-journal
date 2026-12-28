#!/usr/bin/env python3
"""The day's top stories in one recording, and the podcast feeds that carry it.

Runs on GitHub Actions at the end of .github/workflows/voice-all.yml, once every story has
a recording of its own. For English, French and Portuguese it takes the first eight stories
of the day's front page, joins their recordings (nothing is recorded or compressed twice),
puts a line before and after them in the same voice, and uploads the file to the same
GitHub release as the others:

    https://ask.africanstreetjournal.com/audio/<release>/en-daily-2026-12-27.mp3

data/podcast.json lists the last thirty days in each language, with where each story starts;
/listen/ plays from it. listen/en.xml, fr.xml and pt.xml are the podcast feeds.

In English the day is a conversation since 28 Dec 2026: scripts/voice-show.py writes it from
those same stories and checks it, and two voices read it here. When it cannot, that day's
recording is the stories joined together, as in the other two languages.

A file is never replaced: the address is kept by the podcast apps and by Cloudflare for a
day, and the start of each story has to match the file. When a story in the day's recording
has been corrected or taken down since, the day is recorded again under a new address
(en-daily-2026-12-28-2.mp3) and the list and the feeds point there. An older day with a
story that was taken down leaves the list.

  need   which languages have a new day to record (so that a run without one stays short)
  make   record, join, upload, and write the list and the feeds
  post   send a new day's English show to the paper's Telegram channel, once
  check  the parts that need neither a voice nor GitHub
"""

import argparse
import datetime
import email
import importlib.util
import json
import os
import re
import subprocess
import sys
import tempfile
import urllib.request
import uuid
import xml.etree.ElementTree as ET
from xml.sax.saxutils import escape, quoteattr

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location('voice_all', os.path.join(HERE, 'voice-all.py'))
va = importlib.util.module_from_spec(spec)
spec.loader.exec_module(va)
vs = va.vs
spec = importlib.util.spec_from_file_location('voice_show', os.path.join(HERE, 'voice-show.py'))
show = importlib.util.module_from_spec(spec)
spec.loader.exec_module(show)

LIST = os.path.join(vs.ROOT, 'data', 'podcast.json')
SITE = 'https://africanstreetjournal.com'
STORIES = 8    # about eleven minutes
FEWEST = 6     # fewer than this is not a day's edition: wait for the next run
MOST = 4       # a day is recorded at most this often, however often its stories change
KEEP = 30
GAP = 0.8      # seconds of silence between two stories
HOSTS = {'A': 'af_heart', 'B': 'am_michael'}
PACE = 1.04    # a conversation is a little quicker than a reading


def words_for(lang):
    with open(os.path.join(vs.ROOT, 'data', 'speech-words.json'), encoding='utf-8') as f:
        return json.load(f)['daily'][lang]


def spoken_date(day, w, weekday=True):
    d = datetime.date.fromisoformat(day)
    number = w.get('first', str(d.day)) if d.day == 1 else str(d.day)
    # Said in English as "Saturday the 26th of December"; the other two say the plain number.
    nth = str(d.day) + ('th' if d.day in (11, 12, 13) else {1: 'st', 2: 'nd', 3: 'rd'}.get(d.day % 10, 'th'))
    form = w['date'] if weekday else w['short']
    return form.format(w=w['days'][d.weekday()], d=number, nth=nth, m=w['months'][d.month - 1], y=d.year)


def load_list():
    try:
        with open(LIST, encoding='utf-8') as f:
            got = json.load(f)
        return {k: v for k, v in got.items() if k in va.VOICES and isinstance(v, list)}
    except (OSError, ValueError):
        return {}


def front_items():
    try:
        with open(os.path.join(vs.ROOT, 'data', 'audio.json'), encoding='utf-8') as f:
            return json.load(f).get('items') or {}
    except (OSError, ValueError):
        return {}


def pick(lang):
    """The day, and its first stories with where the recording of each is kept."""
    day, front = vs.front_page(vs.load_stories())
    front = front[:STORIES]
    here = {(cc, s['slug']): s for cc, rows in va.stories_in(lang).items() for s in rows or []}
    kept, lists, out = front_items() if lang == 'en' else {}, {}, []
    for cc, s in front:
        story = here.get((cc, s['slug']))
        if not story:
            continue
        local = os.path.join(vs.ROOT, 'audio', cc, s['slug'] + '.mp3')
        if cc + '/' + s['slug'] in kept and os.path.exists(local):
            out.append({'cc': cc, 'slug': s['slug'], 'h': story['headline'], 'f': va.fingerprint(story), 'file': local})
            continue
        if cc not in lists:
            lists[cc] = va.read_list(cc, lang)
        row = lists[cc].get(s['slug'])
        # Only a recording of the story as it reads now.
        if isinstance(row, list) and len(row) > 2 and row[2] == va.fingerprint(story):
            out.append({'cc': cc, 'slug': s['slug'], 'h': story['headline'], 'f': row[2], 'release': row[1]})
    return day, out


def texts_now(lang):
    """The live stories and what they say: (country, slug) -> fingerprint."""
    return {(cc, s['slug']): va.fingerprint(s) for cc, rows in va.stories_in(lang).items() for s in rows or []}


def changed(entry, now):
    """The stories of a recording that were corrected or taken down after it was made."""
    out = []
    for s in entry['stories']:
        said, reads = s.get('f'), now.get((s['cc'], s['slug']))
        # Recordings from before 28 Dec 2026 carry no fingerprint: only their address tells.
        if not reads or (said and said != reads):
            out.append(s['cc'] + '/' + s['slug'])
    return out


def version(entry):
    got = re.search(r'-daily-\d{4}-\d\d-\d\d-(\d+)\.mp3$', entry['url'])
    return int(got.group(1)) if got else 1


def name_for(lang, day, old):
    return '%s-daily-%s%s.mp3' % (lang, day, '-%d' % (version(old) + 1) if old else '')


def of_day(done, lang, day):
    return next((e for e in done.get(lang, []) if e.get('day') == day), None)


def withdrawn():
    """Stories taken down, as (country, the end of their address)."""
    try:
        with open(os.path.join(vs.ROOT, 'data', 'wsj-withdrawn.json'), encoding='utf-8-sig') as f:
            got = json.load(f).get('withdrawn') or {}
    except (OSError, ValueError):
        return set()
    return {(v.get('code'), k[:6]) for k, v in got.items()}


def still_fit(entries, gone):
    return [e for e in entries if not any((s['cc'], s['slug'][-6:]) in gone for s in e['stories'])]


def wanted(lang, done, again=False):
    day, rows = pick(lang)
    if not day:
        return '', []
    old = of_day(done, lang, day)
    if old and not again:
        wrong = changed(old, texts_now(lang))
        if not wrong or version(old) >= MOST:
            return '', []
        print('[daily] %s: changed since %s was recorded: %s' % (lang, day, ', '.join(wrong)))
        if len(rows) < len(old['stories']):
            print('[daily] %s: %d of its %d stories are recorded as they read now, waiting' % (lang, len(rows), len(old['stories'])))
            return '', []
    if len(rows) < FEWEST:
        print('[daily] %s: %d of the first %d stories of %s are recorded, waiting' % (lang, len(rows), STORIES, day))
        return '', []
    return day, rows


def length_of(path):
    done = subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', path],
                          capture_output=True, text=True, check=True)
    return float(done.stdout.strip())


def ff_text(s):
    return re.sub(r'([=;#\\\n])', r'\\\1', s)


def join(parts, out_path, title, tmp):
    """parts: (path, story or None). Copied as they are, with a chapter for every story."""
    starts, at, marks = [], 0.0, []
    with open(os.path.join(tmp, 'parts.txt'), 'w', encoding='utf-8') as f:
        for path, story in parts:
            f.write("file '%s'\n" % path.replace("'", "'\\''"))
            long = length_of(path)
            if story:
                starts.append(int(round(at)))
                marks.append((at, at + long, story['h']))
            at += long
    meta = os.path.join(tmp, 'meta.txt')
    with open(meta, 'w', encoding='utf-8') as f:
        f.write(';FFMETADATA1\ntitle=%s\nartist=The African Street Journal\n' % ff_text(title))
        for a, b, name in marks:
            f.write('[CHAPTER]\nTIMEBASE=1/1000\nSTART=%d\nEND=%d\ntitle=%s\n' % (a * 1000, b * 1000, ff_text(name)))
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-f', 'concat', '-safe', '0', '-i', os.path.join(tmp, 'parts.txt'),
                    '-i', meta, '-map', '0:a', '-map_metadata', '1', '-map_chapters', '1', '-codec:a', 'copy', out_path], check=True)
    return starts


def level(x):
    """The same loudness for both voices, and no peak that crackles."""
    import numpy as np
    loud = x[np.abs(x) > 0.02]
    y = x * (0.11 / (float(np.sqrt(np.mean(loud ** 2))) if len(loud) else 1.0))
    peak = float(np.abs(y).max()) if len(y) else 0.0
    return y * (0.95 / peak) if peak > 0.95 else y


def pluck(freq, seconds, rng):
    """A plucked string (Karplus-Strong), so the tune is our own and needs no licence."""
    import numpy as np
    n = int(vs.SAMPLE_RATE / freq)
    ring = rng.uniform(-1, 1, n)
    out = np.zeros(int(vs.SAMPLE_RATE * seconds))
    for i in range(len(out)):
        out[i] = ring[i % n]
        ring[i % n] = 0.4975 * (ring[i % n] + ring[(i + 1) % n])
    return out


def tune(notes, step=0.24, tail=1.6):
    import numpy as np
    rng = np.random.default_rng(55)
    out = np.zeros(int(vs.SAMPLE_RATE * (step * len(notes) + tail)))
    for k, f in enumerate(notes):
        p = pluck(f, tail, rng)
        at = int(vs.SAMPLE_RATE * step * k)
        out[at:at + len(p)] += p[:len(out) - at]
    out *= np.minimum(1, np.linspace(6, 0, len(out)))
    return (0.16 * out / np.abs(out).max()).astype(np.float32)


def silence(seconds):
    import numpy as np
    return np.zeros(int(vs.SAMPLE_RATE * seconds), dtype=np.float32)


def talk(pipeline, lines, names):
    """One part of the conversation, each line in its host's voice."""
    import numpy as np
    out = []
    for i, x in enumerate(lines):
        if i:
            out.append(silence(0.22))
        said = vs.synthesise(pipeline, HOSTS[x['who']], PACE, [vs.say_names(vs.say_money(x['say']), names)])
        if said is None or len(said) < vs.SAMPLE_RATE / 4:
            raise RuntimeError('no sound for: ' + x['say'][:60])
        out.append(level(said[:-int(vs.SAMPLE_RATE * 0.45)]))   # synthesise ends on a pause of its own
    return np.concatenate(out)


def show_for(lang, rows):
    """The day as a conversation, or None: only in English, and only when it passes its checks."""
    key = os.environ.get('OPENROUTER_API_KEY')
    if lang != 'en' or not key:
        return None
    try:
        with open(os.path.join(vs.ROOT, 'data', 'sources.json'), encoding='utf-8') as f:
            countries = json.load(f)
        here = {(cc, s['slug']): s for cc, many in va.stories_in(lang).items() for s in many or []}
        stories = []
        for r in rows:
            said = vs.story_parts(here[(r['cc'], r['slug'])])
            stories.append({'country': str((countries.get(r['cc']) or {}).get('name') or ''), 'headline': said[0], 'dek': '', 'paragraphs': said[1:]})
        teaser, parts, _ = show.write_script(stories, key)
        return teaser, parts
    except Exception as x:  # the joined recording goes out instead
        print('[daily] no conversation today, the stories are joined: %s' % x)
        return None


def show_lines(script, day, w):
    """The whole conversation: the opening, a part for each story, and the goodbye."""
    teaser, parts = script
    s = w['show']
    length = sum(show.words(x['say']) for p in parts for x in p)
    hello = [{'who': 'A', 'say': s['hello'].format(date=spoken_date(day, dict(w, date=s['date'])))},
             {'who': 'B', 'say': (s['count'].format(n=s['numbers'][len(parts) - 1], min=max(3, int(round(length / 160.0)))) + ' ' + teaser).strip()}]
    return hello, parts, [{'who': 'AB'[i % 2], 'say': t} for i, t in enumerate(s['bye'])]


def make_one(lang, day, rows, release, folder, old=None):
    import numpy as np
    from kokoro import KPipeline
    w = words_for(lang)
    script = show_for(lang, rows)
    pipeline = KPipeline(lang_code=va.VOICES[lang][0], repo_id='hexgrad/Kokoro-82M')
    with tempfile.TemporaryDirectory() as tmp:
        def say(text, name):
            path = os.path.join(tmp, name)
            vs.encode_mp3(vs.synthesise(pipeline, va.VOICES[lang][1], 1.0, [text]), path, name)
            return path
        quiet = os.path.join(tmp, 'quiet.mp3')
        vs.encode_mp3(np.zeros(int(vs.SAMPLE_RATE * GAP), dtype=np.float32), quiet, 'quiet')
        def joined():
            parts = [(say(w['intro'].format(date=spoken_date(day, w)), 'intro.mp3'), None), (quiet, None)]
            for i, r in enumerate(rows):
                path = r.get('file')
                if not path:
                    name = va.file_name(lang, r['cc'], r['slug'])
                    va.gh('release', 'download', 'audio-' + r['release'], '-R', va.REPO, '-p', name, '-D', tmp, '--clobber')
                    path = os.path.join(tmp, name)
                parts += [(path, r), (quiet, None)]
            parts.append((say(w['outro'], 'outro.mp3'), None))
            return parts

        def scene(samples, name):
            path = os.path.join(tmp, name)
            vs.encode_mp3(samples, path, name)
            return path
        if script:
            names = vs.load_pronunciations()
            hello, told, bye = show_lines(script, day, w)
            parts = [(scene(np.concatenate([tune([293.66, 440.0, 392.0, 493.88, 587.33]), silence(0.2), talk(pipeline, hello, names)]), 'hello.mp3'), None), (quiet, None)]
            for i, (r, lines) in enumerate(zip(rows, told)):
                parts += [(scene(talk(pipeline, lines, names), 'part-%d.mp3' % i), r), (quiet, None)]
            parts.append((scene(np.concatenate([talk(pipeline, bye, names), silence(0.5), tune([587.33, 493.88, 392.0, 440.0, 293.66])]), 'bye.mp3'), None))
            with open(os.path.join(folder, '%s-show-%s.txt' % (lang, day)), 'w', encoding='utf-8') as f:
                f.write('\n-\n'.join('\n'.join(x['who'] + ': ' + x['say'] for x in p) for p in [hello] + told + [bye]) + '\n')
        else:
            parts = joined()
        out = os.path.join(folder, name_for(lang, day, old))
        starts = join(parts, out, w['title'] + ', ' + spoken_date(day, w, False), tmp)
    seconds, bytes_ = length_of(out), os.path.getsize(out)
    if not 240 <= seconds <= 1800:
        raise RuntimeError('%d seconds is not a day\'s edition' % seconds)
    if release:
        va.upload(release, out)
    entry = {'day': day, 'url': va.BASE + '%s/%s' % (release or 'trial', os.path.basename(out)), 's': int(round(seconds)), 'bytes': bytes_,
            'stories': [{'cc': r['cc'], 'slug': r['slug'], 'h': r['h'], 'at': a, 'f': r['f']} for r, a in zip(rows, starts)]}
    if script:
        entry['show'] = True
    return entry


def clock(s):
    return '%d:%02d:%02d' % (s // 3600, s // 60 % 60, s % 60)


def feed(lang, episodes, w):
    """An RSS feed the podcast apps accept."""
    def page(s):
        return SITE + ('' if lang == 'en' else '/' + lang) + '/%s/%s/' % (s['cc'], s['slug'])
    me = '%s/listen/%s.xml' % (SITE, lang)
    out = ['<?xml version="1.0" encoding="UTF-8"?>',
           '<rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd" xmlns:atom="http://www.w3.org/2005/Atom" xmlns:podcast="https://podcastindex.org/namespace/1.0">',
           '<channel>', '<title>%s</title>' % escape(w['title']),
           '<link>%s/listen/%s</link>' % (SITE, '' if lang == 'en' else '?lang=' + lang),
           '<atom:link href=%s rel="self" type="application/rss+xml"/>' % quoteattr(me),
           '<description>%s</description>' % escape(w['about']), '<language>%s</language>' % lang,
           '<itunes:author>The African Street Journal</itunes:author>', '<itunes:type>episodic</itunes:type>',
           '<itunes:owner><itunes:name>The African Street Journal</itunes:name><itunes:email>hello@africanstreetjournal.com</itunes:email></itunes:owner>',
           '<itunes:image href="%s/listen/cover.jpg"/>' % SITE, '<itunes:explicit>false</itunes:explicit>',
           '<itunes:category text="News"><itunes:category text="Daily News"/></itunes:category>']
    for e in episodes:
        when = datetime.datetime.strptime(e['day'] + 'T05:00:00', '%Y-%m-%dT%H:%M:%S')
        rows = ''.join('<li>%s <a href="%s">%s</a></li>' % (clock(s['at'])[2:] if s['at'] < 3600 else clock(s['at']), page(s), escape(s['h'])) for s in e['stories'])
        out += ['<item>', '<title>%s</title>' % escape(spoken_date(e['day'], w, False) + ': ' + e['stories'][0]['h']),
                '<guid isPermaLink="false">asj-%s-%s</guid>' % (lang, e['day']),
                '<pubDate>%s</pubDate>' % when.strftime('%a, %d %b %Y %H:%M:%S +0000'),
                '<link>%s/listen/%s</link>' % (SITE, '' if lang == 'en' else '?lang=' + lang),
                '<enclosure url=%s length="%d" type="audio/mpeg"/>' % (quoteattr(e['url']), e['bytes']),
                '<itunes:duration>%s</itunes:duration>' % clock(e['s']), '<itunes:explicit>false</itunes:explicit>',
                '<description>%s</description>' % escape('<ol>' + rows + '</ol>'), '</item>']
    return '\n'.join(out + ['</channel>', '</rss>']) + '\n'


def write(done):
    os.makedirs(os.path.join(vs.ROOT, 'listen'), exist_ok=True)
    gone = withdrawn()
    kept = {lang: sorted(still_fit(done.get(lang, []), gone), key=lambda e: e['day'], reverse=True)[:KEEP] for lang in va.VOICES}
    lines = []
    for lang, rows in kept.items():
        lines.append(' %s: [%s]' % (json.dumps(lang), ''.join('\n  ' + json.dumps(e, ensure_ascii=False, separators=(',', ':')) + (',' if i < len(rows) - 1 else '\n ') for i, e in enumerate(rows))))
        with open(os.path.join(vs.ROOT, 'listen', lang + '.xml'), 'w', encoding='utf-8', newline='\n') as f:
            f.write(feed(lang, rows, words_for(lang)))
    with open(LIST, 'w', encoding='utf-8', newline='\n') as f:
        f.write('{\n' + ',\n'.join(lines) + '\n}\n')


def need(args):
    done = load_list()
    langs = [x for x in args.langs.split(',') if x in va.VOICES and wanted(x, done)[0]]
    print('[daily] to record: ' + (', '.join(langs) or 'nothing'))
    if os.environ.get('GITHUB_OUTPUT'):
        with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as f:
            f.write('langs=%s\n' % ','.join(langs))


def make(args):
    done, made, failed = load_list(), 0, 0
    todo = {x: wanted(x, done, args.trial) for x in args.langs.split(',') if x in va.VOICES}
    todo = {x: v for x, v in todo.items() if v[0]}
    if not todo:
        print('[daily] nothing to record')
        return
    before = {(lang, x['day']) for lang, days in done.items() for x in days}
    release = ''
    if not args.trial:
        today = datetime.datetime.utcnow().date()
        release, new = va.pick_release(va.list_releases(), len(todo), today)
        if new:
            va.gh('release', 'create', 'audio-' + release, '-R', va.REPO, '--prerelease', '--title', 'Recordings from ' + release,
                  '--notes', 'Stories of The African Street Journal read aloud. The Listen button on the site plays them from here.')
    os.makedirs(args.folder, exist_ok=True)
    for lang, (day, rows) in todo.items():
        try:
            old = None if args.trial else of_day(done, lang, day)
            e = make_one(lang, day, rows, release, args.folder, old)
        except Exception as x:  # one language must not hold back the others
            print('[daily] %s failed: %s' % (lang, x))
            failed += 1
            continue
        done[lang] = [x for x in done.get(lang, []) if x['day'] != day] + [e]
        made += 1
        print('[daily] %s %s: %d stories, %s, %.1f MB' % (lang, day, len(e['stories']), clock(e['s']), e['bytes'] / 1e6))
    write(done)
    if not args.trial:
        with open(os.path.join(args.folder, NEW_DAYS), 'w', encoding='utf-8') as f:
            json.dump(first_time(before, done), f)
    if failed and not made:
        sys.exit(1)


NEW_DAYS = 'new-days.json'
CAPTION = 1024   # Telegram's limit for the words under a recording


def first_time(before, done):
    """The recordings of a day the list did not have. A day made again after a correction is
    not one of them, so the channel hears each day once."""
    return [{'lang': lang, 'entry': x} for lang, days in done.items() for x in days if (lang, x['day']) not in before]


def caption(entry, w):
    """What the channel reads under the show. Telegram turns the times into buttons."""
    day = spoken_date(entry['day'], w, False)
    minutes = max(1, int(round(entry['s'] / 60.0)))
    made_by = 'read by two computer-made voices' if entry.get('show') else 'read by a computer-made voice'
    top = '%s, %s\n%d minutes on the day\'s top stories, %s.\n' % (w['title'], day, minutes, made_by)
    end = '\n%s/listen/' % SITE
    lines, room = [], CAPTION - len(top) - len(end)
    for s in entry['stories']:
        line = '\n%d:%02d %s' % (s['at'] // 60, s['at'] % 60, s['h'])
        if len(line) > room - 1:
            break
        lines.append(line)
        room -= len(line)
    return top + ''.join(lines) + '\n' + end


def form(fields, name, filename, data):
    """The body of a web form with one file in it, and its content type."""
    mark = 'asj' + uuid.uuid4().hex
    out = b''
    for k, v in fields.items():
        out += ('--%s\r\nContent-Disposition: form-data; name="%s"\r\n\r\n%s\r\n' % (mark, k, v)).encode('utf-8')
    out += ('--%s\r\nContent-Disposition: form-data; name="%s"; filename="%s"\r\nContent-Type: audio/mpeg\r\n\r\n' % (mark, name, filename)).encode('utf-8')
    return out + data + ('\r\n--%s--\r\n' % mark).encode('utf-8'), 'multipart/form-data; boundary=' + mark


def post(args):
    """Never fails the job: the show is on the site and in the feeds whatever happens here."""
    try:
        with open(os.path.join(args.folder, NEW_DAYS), encoding='utf-8') as f:
            new = [x['entry'] for x in json.load(f) if x['lang'] == 'en']
    except (OSError, ValueError):
        new = []
    if not new:
        print('[daily] no new English day for the channel')
        return
    entry, w = max(new, key=lambda x: x['day']), words_for('en')
    text = caption(entry, w)
    print(text)
    # Trimmed: a pasted secret can end in a line break (scripts/post-social.ps1).
    token, chat = (os.environ.get(k, '').strip() for k in ('TELEGRAM_BOT_TOKEN', 'TELEGRAM_CHAT_ID'))
    if args.trial or not token or not chat:
        print('[daily] not sent: ' + ('a trial' if args.trial else 'no Telegram secrets'))
        return
    name = os.path.basename(entry['url'])
    try:
        with open(os.path.join(args.folder, name), 'rb') as f:
            body, kind = form({'chat_id': chat, 'caption': text, 'title': spoken_date(entry['day'], w, False), 'performer': w['title'],
                               'duration': entry['s']}, 'audio', name, f.read())
        req = urllib.request.Request('https://api.telegram.org/bot%s/sendAudio' % token, data=body, headers={'Content-Type': kind})
        with urllib.request.urlopen(req, timeout=120) as r:
            print('[daily] Telegram: ' + ('sent' if json.load(r).get('ok') else 'refused'))
    except Exception as x:  # its text can hold the address, and the address holds the token
        print('[daily] Telegram: failed (%s %s)' % (type(x).__name__, getattr(x, 'code', '')))


def check():
    en, fr, pt = words_for('en'), words_for('fr'), words_for('pt')
    ok = [('the date is said as people say it', spoken_date('2026-12-27', en) == 'Sunday the 27th of December, 2026' and spoken_date('2026-12-02', en).startswith('Wednesday the 2nd') and spoken_date('2026-12-12', en).startswith('Saturday the 12th') and spoken_date('2026-12-27', fr) == 'dimanche 27 d\u00e9cembre 2026'),
          ('the first of the month in French', spoken_date('2027-01-01', fr) == 'vendredi 1er janvier 2027'),
          ('and in Portuguese', spoken_date('2027-03-02', pt) == 'ter\u00e7a-feira, 2 de mar\u00e7o de 2027')]
    for lang, w in (('en', en), ('fr', fr), ('pt', pt)):
        ok.append((lang + ' has twelve months, seven days and every line', len(w['months']) == 12 and len(w['days']) == 7 and all(w.get(k) for k in ('title', 'about', 'intro', 'outro', 'date', 'short')) and '{date}' in w['intro']))
    rows = [{'cc': 'ke', 'slug': 'a-b-123456', 'h': 'Rice & "beans" <up>', 'at': 14}, {'cc': 'ng', 'slug': 'c', 'h': 'Second', 'at': 95}]
    e = {'day': '2026-12-27', 'url': va.BASE + '2026-12-26/fr-daily-2026-12-27.mp3', 's': 671, 'bytes': 2684000, 'stories': rows}
    item = ET.fromstring(feed('fr', [e], fr)).find('channel/item')
    ok += [('a feed is good XML with the file, its size and its length', item.find('enclosure').get('length') == '2684000' and item.find('{http://www.itunes.com/dtds/podcast-1.0.dtd}duration').text == '0:11:11'),
           ('the title is the date and the first headline', item.find('title').text == '27 d\u00e9cembre 2026: Rice & "beans" <up>'),
           ('and every story is linked in its language', '/fr/ke/a-b-123456/' in item.find('description').text and '&lt;up&gt;' in item.find('description').text),
           ('the pubDate is a real one', item.find('pubDate').text == 'Sun, 27 Dec 2026 05:00:00 +0000'),
           ('the address is one the audio Worker serves', bool(re.fullmatch(r'/audio/(\d{4}-\d{2}-\d{2}/[a-z]{2}-[a-z0-9-]{1,140}\.mp3)', e['url'].replace('https://ask.africanstreetjournal.com', ''))))]
    script = ('Today: rice.', [[{'who': 'A', 'say': 'word ' * 200}], [{'who': 'B', 'say': 'word ' * 280}]])
    hello, told, bye = show_lines(script, '2026-12-27', en)
    ok.append(('the conversation opens with the day, how many stories and how long', hello[0]['say'].startswith("Hello. It's Sunday the 27th of December") and hello[1]['say'] == 'Two stories in about 3 minutes. Today: rice.' and len(told) == 2))
    ok.append(('and ends by saying what made it', any('computer' in x['say'] for x in bye) and bye[0]['who'] == 'A' and len(en['show']['numbers']) >= STORIES))
    # A corrected story and one taken down (28 Dec 2026: the show opened with a wrong count).
    was = {'day': '2026-12-28', 'url': va.BASE + '2026-12-28/en-daily-2026-12-28.mp3', 'stories': [{'cc': 'ke', 'slug': 'a-111111', 'f': 'aa'}, {'cc': 'ng', 'slug': 'b-222222'}]}
    now = {('ke', 'a-111111'): 'aa', ('ng', 'b-222222'): 'bb'}
    ok += [('a recording whose stories read as they did stays', changed(was, now) == []),
           ('a corrected text is noticed', changed(was, {**now, ('ke', 'a-111111'): 'cc'}) == ['ke/a-111111']),
           ('and a new headline, or a story taken down', changed(was, {('ke', 'a-111111'): 'aa'}) == ['ng/b-222222']),
           ('the day made again has an address of its own', name_for('en', '2026-12-28', None) == 'en-daily-2026-12-28.mp3' and name_for('en', '2026-12-28', was) == 'en-daily-2026-12-28-2.mp3' and
            name_for('en', '2026-12-28', {'url': 'x/en-daily-2026-12-28-2.mp3'}) == 'en-daily-2026-12-28-3.mp3'),
           ('which the audio Worker serves too', bool(re.fullmatch(r'\d{4}-\d{2}-\d{2}/[a-z]{2}-[a-z0-9-]{1,140}\.mp3', '2026-12-28/' + name_for('en', '2026-12-28', was)))),
           ('a day with a story taken down leaves the list', still_fit([was], {('ng', '222222')}) == [] and still_fit([was], {('ke', '222222')}) == [was])]
    # The show on the paper's Telegram channel (28 Dec 2026).
    long_day = {'day': '2026-12-28', 'url': was['url'], 's': 541, 'bytes': 1, 'show': True, 'stories': [{'cc': 'ke', 'slug': 'a-1', 'h': 'Rice & "beans" ' + 'x' * 60, 'at': 23 + 70 * i} for i in range(8)]}
    words = caption(long_day, en)
    ok += [('the channel gets the date, the length and what made the voices', '28 December 2026' in words and '9 minutes' in words and 'computer-made voices' in words),
           ('and each story at its time', '\n0:23 Rice & "beans"' in words and '\n1:33 ' in words and words.endswith(SITE + '/listen/')),
           ('within what Telegram allows, whatever the headlines', len(words) <= CAPTION and len(caption({**long_day, 'stories': [{**s, 'h': 'y' * 200} for s in long_day['stories']]}, en)) <= CAPTION),
           ('a new day is sent, a day made again is not', [x['entry']['day'] for x in first_time({('en', '2026-12-27'), ('en', '2026-12-28')}, {'en': [{'day': '2026-12-28'}, {'day': '2026-12-29'}]})] == ['2026-12-29'])]
    body, kind = form({'chat_id': '@x', 'caption': 'd\u00e9j\u00e0'}, 'audio', 'a.mp3', b'\x00\xff\r\n--')
    sent = email.message_from_bytes(b'Content-Type: ' + kind.encode() + b'\r\n\r\n' + body).get_payload()
    ok.append(('the recording leaves as it is, beside its words', len(sent) == 3 and sent[1].get_payload(decode=True).decode('utf-8') == 'd\u00e9j\u00e0' and sent[2].get_payload(decode=True) == b'\x00\xff\r\n--' and sent[2].get_filename() == 'a.mp3'))
    done = load_list()
    ok.append(('the list has the site\'s own addresses, and no day twice', all(x['url'].startswith(va.BASE) for v in done.values() for x in v) and all(len({x['day'] for x in v}) == len(v) for v in done.values())))
    for name, passed in ok:
        print('  %s  %s' % ('PASS' if passed else 'FAIL', name))
    sys.exit(0 if all(p for _, p in ok) else 1)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('step', choices=['need', 'make', 'post', 'check'])
    ap.add_argument('--langs', default='en,fr,pt')
    ap.add_argument('--folder', default='daily-made')
    ap.add_argument('--trial', action='store_true', help='make the files, upload nothing')
    args = ap.parse_args()
    {'need': need, 'make': make, 'post': post, 'check': lambda a: check()}[args.step](args)


if __name__ == '__main__':
    main()
