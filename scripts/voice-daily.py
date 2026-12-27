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

A day's recording is made once and never replaced: the address is kept by the podcast apps
and by Cloudflare for a day, and the start of each story has to match the file.

  need   which languages have a new day to record (so that a run without one stays short)
  make   record, join, upload, and write the list and the feeds
  check  the parts that need neither a voice nor GitHub
"""

import argparse
import datetime
import importlib.util
import json
import os
import re
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from xml.sax.saxutils import escape, quoteattr

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location('voice_all', os.path.join(HERE, 'voice-all.py'))
va = importlib.util.module_from_spec(spec)
spec.loader.exec_module(va)
vs = va.vs

LIST = os.path.join(vs.ROOT, 'data', 'podcast.json')
SITE = 'https://africanstreetjournal.com'
STORIES = 8    # about eleven minutes
FEWEST = 6     # fewer than this is not a day's edition: wait for the next run
KEEP = 30
GAP = 0.8      # seconds of silence between two stories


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
            out.append({'cc': cc, 'slug': s['slug'], 'h': story['headline'], 'file': local})
            continue
        if cc not in lists:
            lists[cc] = va.read_list(cc, lang)
        row = lists[cc].get(s['slug'])
        # Only a recording of the story as it reads now.
        if isinstance(row, list) and len(row) > 2 and row[2] == va.fingerprint(story):
            out.append({'cc': cc, 'slug': s['slug'], 'h': story['headline'], 'release': row[1]})
    return day, out


def wanted(lang, done):
    day, rows = pick(lang)
    if not day or any(e.get('day') == day for e in done.get(lang, [])):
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


def make_one(lang, day, rows, release, folder):
    import numpy as np
    from kokoro import KPipeline
    w = words_for(lang)
    pipeline = KPipeline(lang_code=va.VOICES[lang][0], repo_id='hexgrad/Kokoro-82M')
    with tempfile.TemporaryDirectory() as tmp:
        def say(text, name):
            path = os.path.join(tmp, name)
            vs.encode_mp3(vs.synthesise(pipeline, va.VOICES[lang][1], 1.0, [text]), path, name)
            return path
        quiet = os.path.join(tmp, 'quiet.mp3')
        vs.encode_mp3(np.zeros(int(vs.SAMPLE_RATE * GAP), dtype=np.float32), quiet, 'quiet')
        parts = [(say(w['intro'].format(date=spoken_date(day, w)), 'intro.mp3'), None), (quiet, None)]
        for i, r in enumerate(rows):
            path = r.get('file')
            if not path:
                name = va.file_name(lang, r['cc'], r['slug'])
                va.gh('release', 'download', 'audio-' + r['release'], '-R', va.REPO, '-p', name, '-D', tmp, '--clobber')
                path = os.path.join(tmp, name)
            parts += [(path, r), (quiet, None)]
        parts.append((say(w['outro'], 'outro.mp3'), None))
        out = os.path.join(folder, '%s-daily-%s.mp3' % (lang, day))
        starts = join(parts, out, w['title'] + ', ' + spoken_date(day, w, False), tmp)
    seconds, bytes_ = length_of(out), os.path.getsize(out)
    if not 240 <= seconds <= 1800:
        raise RuntimeError('%d seconds is not a day\'s edition' % seconds)
    if release:
        va.upload(release, out)
    return {'day': day, 'url': va.BASE + '%s/%s' % (release or 'trial', os.path.basename(out)), 's': int(round(seconds)), 'bytes': bytes_,
            'stories': [{'cc': r['cc'], 'slug': r['slug'], 'h': r['h'], 'at': a} for r, a in zip(rows, starts)]}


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
    kept = {lang: sorted(done.get(lang, []), key=lambda e: e['day'], reverse=True)[:KEEP] for lang in va.VOICES}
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
    todo = {x: wanted(x, done) for x in args.langs.split(',') if x in va.VOICES}
    todo = {x: v for x, v in todo.items() if v[0]}
    if not todo:
        print('[daily] nothing to record')
        return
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
            e = make_one(lang, day, rows, release, args.folder)
        except Exception as x:  # one language must not hold back the others
            print('[daily] %s failed: %s' % (lang, x))
            failed += 1
            continue
        done.setdefault(lang, []).append(e)
        made += 1
        print('[daily] %s %s: %d stories, %s, %.1f MB' % (lang, day, len(e['stories']), clock(e['s']), e['bytes'] / 1e6))
    write(done)
    if failed and not made:
        sys.exit(1)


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
    done = load_list()
    ok.append(('the list has the site\'s own addresses, and no day twice', all(x['url'].startswith(va.BASE) for v in done.values() for x in v) and all(len({x['day'] for x in v}) == len(v) for v in done.values())))
    for name, passed in ok:
        print('  %s  %s' % ('PASS' if passed else 'FAIL', name))
    sys.exit(0 if all(p for _, p in ok) else 1)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('step', choices=['need', 'make', 'check'])
    ap.add_argument('--langs', default='en,fr,pt')
    ap.add_argument('--folder', default='daily-made')
    ap.add_argument('--trial', action='store_true', help='make the files, upload nothing')
    args = ap.parse_args()
    {'need': need, 'make': make, 'check': lambda a: check()}[args.step](args)


if __name__ == '__main__':
    main()
