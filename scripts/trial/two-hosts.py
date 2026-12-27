#!/usr/bin/env python3
"""A trial: one episode read by two voices. Uploads nothing; the file is a run's artifact."""
import os
import subprocess
import sys

import numpy as np
import soundfile as sf
from kokoro import KPipeline

RATE = 24000
VOICE = {'A': 'af_heart', 'B': sys.argv[1] if len(sys.argv) > 1 else 'am_michael'}
HERE = os.path.dirname(os.path.abspath(__file__))


def quiet(s):
    return np.zeros(int(RATE * s), dtype=np.float32)


def pluck(freq, seconds, rng):
    """A plucked string (Karplus-Strong), so the tune is our own and needs no licence."""
    n = int(RATE / freq)
    ring = rng.uniform(-1, 1, n)
    out = np.zeros(int(RATE * seconds))
    for i in range(len(out)):
        out[i] = ring[i % n]
        ring[i % n] = 0.4975 * (ring[i % n] + ring[(i + 1) % n])
    return out


def tune(notes, step=0.24, tail=1.6):
    rng = np.random.default_rng(55)
    out = np.zeros(int(RATE * (step * len(notes) + tail)))
    for k, f in enumerate(notes):
        p = pluck(f, tail, rng)
        at = int(RATE * step * k)
        out[at:at + len(p)] += p[:len(out) - at]
    out *= np.minimum(1, np.linspace(6, 0, len(out)))
    return (0.16 * out / np.abs(out).max()).astype(np.float32)


def level(x):
    """The same loudness for both voices, and no louder than the loudest safe peak."""
    loud = x[np.abs(x) > 0.02]
    rms = float(np.sqrt(np.mean(loud ** 2))) if len(loud) else 1.0
    y = x * (0.11 / rms)
    peak = float(np.abs(y).max())
    return y * (0.95 / peak) if peak > 0.95 else y


pipe = KPipeline(lang_code='a', repo_id='hexgrad/Kokoro-82M')
parts, last, words = [tune([293.66, 440.0, 392.0, 493.88, 587.33]), quiet(0.2)], '', 0
for line in open(os.path.join(HERE, 'two-hosts.txt'), encoding='utf-8'):
    line = line.strip()
    if not line:
        continue
    if line == '-':
        parts.append(quiet(0.75))
        last = ''
        continue
    who, text = line[0], line[2:].strip()
    words += len(text.split())
    if last:
        parts.append(quiet(0.22 if who != last else 0.35))
    said = [np.asarray(r.audio.detach().cpu().numpy() if hasattr(r.audio, 'detach') else r.audio, dtype=np.float32).reshape(-1)
            for r in pipe(text, voice=VOICE[who], speed=1.04) if r.audio is not None]
    parts.append(level(np.concatenate(said)))
    print('%s %5.1f s  %s' % (who, len(parts[-1]) / RATE, text[:60]), flush=True)
    last = who
parts += [quiet(0.5), tune([587.33, 493.88, 392.0, 440.0, 293.66])]
audio = np.concatenate(parts)
os.makedirs('trial-made', exist_ok=True)
sf.write('trial-made/a.wav', audio, RATE)
out = 'trial-made/podcast-sample-%s.mp3' % VOICE['B']
subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', 'trial-made/a.wav', '-ac', '1', '-codec:a', 'libmp3lame', '-b:a', '64k',
                '-metadata', 'title=Podcast sample, 27 December 2026', '-metadata', 'artist=The African Street Journal', out], check=True)
os.remove('trial-made/a.wav')
minutes = len(audio) / RATE / 60
print('%s: %.1f minutes, %d words, %.0f a minute, peak %.2f' % (out, minutes, words, words / minutes, float(np.abs(audio).max())))
