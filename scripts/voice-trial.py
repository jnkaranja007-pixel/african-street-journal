"""Trial only, never merged: read a few French and Portuguese stories, then check them by ear
(a speech recogniser writes down what it hears; we count the words that differ)."""
import importlib.util, json, os, re, sys, unicodedata
HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location('vs', os.path.join(HERE, 'voice-stories.py'))
vs = importlib.util.module_from_spec(spec); spec.loader.exec_module(vs)
lang = sys.argv[1]; voices = sys.argv[2].split(','); n = int(sys.argv[3])
data = json.load(open(os.path.join(vs.ROOT, 'data', 'briefs-%s.json' % lang), encoding='utf-8'))
rows = [r for r in data['stories'].values() if len(r.get('paragraphs') or []) >= 3][:: max(1, len(data['stories']) // n)][:n]

def tidy(t):
    t = t.replace('\u202f', ' ').replace('\u00a0', ' ')
    if lang == 'fr':
        t = re.sub(r'(?<=\d) (?=\d{3}\b)', '', t)
        t = re.sub(r'\bF ?CFA\b', 'francs CFA', t)
    else:
        t = re.sub(r'(?<=\d)[. ](?=\d{3}\b)', '', t)
        t = re.sub(r'\bF ?CFA\b', 'francos CFA', t)
    return t

def words(t):
    t = unicodedata.normalize('NFKD', t.lower().replace('\u2019', "'"))
    t = ''.join(c for c in t if not unicodedata.combining(c))
    return re.findall(r'[a-z0-9]+', t)

def wer(a, b):
    d = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        p, d[0] = d[0], i
        for j, y in enumerate(b, 1):
            p, d[j] = d[j], min(d[j] + 1, d[j - 1] + 1, p + (x != y))
    return d[-1] / max(1, len(a))

from kokoro import KPipeline
from faster_whisper import WhisperModel
ear = WhisperModel('small', device='cpu', compute_type='int8')
pipe = KPipeline(lang_code={'fr': 'f', 'pt': 'p'}[lang], repo_id='hexgrad/Kokoro-82M')
import subprocess, time
import numpy as np
os.makedirs('trial', exist_ok=True)
for v in voices:
    total = []
    for k, r in enumerate(rows):
        parts = [tidy(p) for p in vs.story_parts(r)]
        t0 = time.time()
        s = vs.synthesise(pipe, v, 1.0, parts)
        took = time.time() - t0
        path = 'trial/%s-%s-%d.mp3' % (lang, v, k)
        vs.encode_mp3(s, path, r['headline'])
        raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', path, '-f', 'f32le', '-ac', '1', '-ar', '16000', '-'], capture_output=True, check=True).stdout
        segs, _ = ear.transcribe(np.frombuffer(raw, dtype=np.float32), language=lang)
        heard = ' '.join(x.text for x in segs)
        a, b = words(' '.join(parts)), words(heard)
        e = wer(a, b); secs = len(s) / vs.SAMPLE_RATE
        total.append(e)
        print('%s %s %d: %d words, %d s, %d wpm, made in %d s, differs %.1f%%' % (lang, v, k, len(a), secs, len(a) / secs * 60, took, 100 * e), flush=True)
        if k < 2:
            print('  TEXT ', ' '.join(parts)[:700]); print('  HEARD', heard[:700], flush=True)
    print('== %s %s average %.1f%%' % (lang, v, 100 * sum(total) / len(total)), flush=True)
