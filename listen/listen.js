/* /listen/ (27 Dec 2026): the day's top stories in one recording, in English, French or
   Portuguese. The list is data/podcast.json (scripts/voice-daily.py): for each day the file,
   its length, and where every story starts. In English it is two hosts talking since 28 Dec 2026
   ("show": true; scripts/voice-show.py). A story in the list plays from its own place,
   and the page remembers where a reader stopped. Words: listen/words.js. */
(function () {
  'use strict';
  var ALL = window.ASJ_LISTEN_WORDS;
  if (!ALL) return;
  var lang = document.documentElement.lang.slice(0, 2), W = ALL[lang] || ALL.en;
  var NAMES = window.ASJ_GUESS_WORDS || {}, VOICES = { en: 'English', fr: 'Fran\u00e7ais', pt: 'Portugu\u00eas' };
  var KEY = 'asj:listen';
  var ICON = {
    play: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M8 5.2v13.6c0 .8.9 1.3 1.6.9l10.6-6.8c.6-.4.6-1.4 0-1.8L9.6 4.3c-.7-.4-1.6.1-1.6.9z"/></svg>',
    pause: '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="6" y="4.5" width="4.2" height="15" rx="1.2"/><rect x="13.8" y="4.5" width="4.2" height="15" rx="1.2"/></svg>'
  };
  var el = function (id) { return document.getElementById('ls-' + id); };
  var esc = function (s) { return String(s).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); };
  var clock = function (s) { s = Math.max(0, Math.floor(s || 0)); return Math.floor(s / 60) + ':' + ('0' + (s % 60)).slice(-2); };

  /* The page's words */
  ['title', 'intro', 'app', 'how', 'copy'].forEach(function (k) { el(k).textContent = W[k]; });
  el('past-h').textContent = W.past;
  el('pick').setAttribute('aria-label', W.langs);
  el('seek').setAttribute('aria-label', W.title);
  if (lang !== 'en') {
    document.title = W.title + ' | The African Street Journal';
    // The Menu as on that language's own pages, with the words the map game has for it.
    var G = NAMES[lang] || {};
    if (G.m) {
      var a = function (href, t) { return '<a href="' + href + '">' + esc(t) + '</a>'; }, p = '/' + G.path + '/', menu = document.querySelector('.asj-info-menu');
      if (menu) menu.innerHTML = '<p class="asj-menu-h">' + esc(G.m.menuRead) + '</p>' + a(p, G.m.edition) + a(p + '#all-countries', G.m.menuCountries) + a('/markets/', G.m.menuMarkets) +
        '<p class="asj-menu-h">' + esc(G.m.menuPaper) + '</p>' + a(p + 'about/', G.m.menuAbout) + a('/contact/', G.m.menuContact) + a('/corrections/', G.m.menuCorrections) + a('/privacy/', G.m.menuPrivacy);
    }
    var sum = document.querySelector('.asj-info > summary'); if (sum) sum.textContent = W.nav;
    var bar = document.querySelector('.asj-bar'); if (bar) bar.remove();
    var foot = document.querySelector('footer'); if (foot && foot.firstChild) foot.firstChild.textContent = 'The African Street Journal \u00b7 ' + W.foot;
  }

  var data = {}, voice = 'en', now = null, clip = null, seekTo = 0, shown = -1, dragging = false;

  function dateOf(day, style) {
    var o = style === 'short' ? { weekday: 'short', day: 'numeric', month: 'short' } : { weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' };
    o.timeZone = 'UTC'; o.calendar = 'gregory'; o.numberingSystem = 'latn';
    var d = new Date(day + 'T00:00:00Z');
    try { return new Intl.DateTimeFormat(lang === 'en' ? 'en-GB' : lang, o).format(d); } catch (e) { return day; }
  }
  function kept() { try { return JSON.parse(localStorage.getItem(KEY)) || {}; } catch (e) { return {}; } }
  function keep(at) { try { localStorage.setItem(KEY, JSON.stringify({ url: now.url, at: Math.floor(at) })); } catch (e) {} }
  function at() { return clip && clip.readyState > 0 && !seekTo ? clip.currentTime : seekTo; }
  function storyAt(s) {
    var n = -1;
    now.stories.forEach(function (x, i) { if (s >= x.at - 0.5) n = i; });
    return n;
  }

  /* What the reader sees */
  function paint() {
    var on = !!clip && !clip.paused && !clip.ended, s = at();
    el('go').innerHTML = (on ? ICON.pause : ICON.play) + '<span>' + esc(on ? W.pause : W.play) + '</span>';
    if (!dragging) el('seek').value = Math.floor(s);
    el('seek').style.setProperty('--at', (now.s ? s / now.s * 100 : 0) + '%');
    el('seek').setAttribute('aria-valuetext', clock(s) + ' / ' + clock(now.s));
    el('time').textContent = clock(s) + ' / ' + clock(now.s);
    var n = on || s > 0 ? storyAt(s) : -1;
    if (n === shown) return;
    shown = n;
    Array.prototype.forEach.call(el('list').children, function (li, i) {
      li.classList.toggle('is-on', i === n);
      var b = li.querySelector('button');
      if (i === n) b.setAttribute('aria-current', 'true'); else b.removeAttribute('aria-current');
    });
    try {
      if (on && 'mediaSession' in navigator && window.MediaMetadata) navigator.mediaSession.metadata = new MediaMetadata({
        title: (now.stories[n] || {}).h || W.title, artist: 'The African Street Journal', album: dateOf(now.day),
        artwork: [{ src: '/icon-512.png', sizes: '512x512', type: 'image/png' }]
      });
    } catch (e) {}
  }
  function note(t) { el('note').textContent = t || (now && now.show ? W.show : W.voice); }

  /* The player: one for the page, given its file on the first press */
  function player() {
    if (clip) return clip;
    clip = new Audio();
    clip.preload = 'none';
    clip.addEventListener('loadedmetadata', function () { if (seekTo) { clip.currentTime = seekTo; seekTo = 0; } });
    clip.addEventListener('timeupdate', function () { if (seekTo) return; paint(); if (Math.floor(clip.currentTime) % 5 === 0) keep(clip.currentTime); });
    clip.addEventListener('play', paint);
    clip.addEventListener('pause', function () { paint(); if (!clip.ended && clip.currentTime) keep(clip.currentTime); });
    clip.addEventListener('playing', function () { note(''); });
    clip.addEventListener('ended', function () { keep(0); seekTo = 0; clip.currentTime = 0; shown = -2; paint(); });
    clip.addEventListener('error', function () { if (clip.getAttribute('src')) { note(W.lost); paint(); } });
    return clip;
  }
  function go(from) {
    var c = player();
    if (c.getAttribute('src') !== now.url) { c.src = now.url; }
    if (typeof from === 'number') { if (c.readyState > 0) c.currentTime = from; else seekTo = from; }
    var p = c.play();
    if (p && p.catch) p.catch(function (e) { if (e && e.name !== 'AbortError') { note(W.lost); paint(); } });
  }
  function move(s) {
    s = Math.max(0, Math.min(now.s - 1, s));
    if (clip && clip.readyState > 0) clip.currentTime = s; else seekTo = s;
    paint();
  }
  function step(by) { var n = storyAt(at()) + by; if (now.stories[n]) go(now.stories[n].at); }

  function show(e) {
    if (clip) { clip.pause(); clip.removeAttribute('src'); }
    now = e; shown = -2;
    var was = kept();
    seekTo = was.url === e.url && was.at > 5 && was.at < e.s - 10 ? was.at : 0;
    el('day').textContent = dateOf(e.day) + ' \u00b7 ' + W.min.replace('{n}', Math.max(1, Math.round(e.s / 60)));
    el('go').disabled = el('seek').disabled = false;
    el('seek').max = e.s;
    note('');
    var home = voice === 'en' ? '/' : '/' + voice + '/', names = (NAMES[lang] || NAMES.en || {}).names || {};
    el('list').innerHTML = e.stories.map(function (s) {
      return '<li><button type="button" data-at="' + (+s.at) + '"><span class="ls-at" dir="ltr">' + clock(s.at) + '</span><span class="ls-h"><small>' + esc(names[s.cc] || '') + '</small><span lang="' + voice + '" dir="ltr">' + esc(s.h) + '</span></span></button>' +
        '<a href="' + home + esc(s.cc) + '/' + esc(s.slug) + '/" aria-label="' + esc(s.h) + '"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9 5l7 7-7 7"/></svg></a></li>';
    }).join('');
    past(); paint();
  }
  function past() {
    var rows = (data[voice] || []).filter(function (e) { return e !== now; }).slice(0, 13);
    el('past-h').hidden = !rows.length;
    el('past').innerHTML = rows.map(function (e) { return '<li><button type="button" data-day="' + esc(e.day) + '">' + esc(dateOf(e.day, 'short')) + '</button></li>'; }).join('');
  }
  function speak(code) {
    voice = code;
    Array.prototype.forEach.call(el('pick').children, function (b) { b.setAttribute('aria-pressed', String(b.getAttribute('data-voice') === code)); });
    var url = 'africanstreetjournal.com/listen/' + code + '.xml';
    el('feed').textContent = url;
    el('apple').href = 'podcast://' + url;
    show(data[code][0]);
  }

  el('go').addEventListener('click', function () { if (clip && !clip.paused) clip.pause(); else go(); });
  el('seek').addEventListener('input', function () { dragging = true; el('time').textContent = clock(+this.value) + ' / ' + clock(now.s); this.style.setProperty('--at', this.value / now.s * 100 + '%'); });
  el('seek').addEventListener('change', function () { dragging = false; move(+this.value); });
  el('list').addEventListener('click', function (e) { var b = e.target.closest('button'); if (b) go(+b.getAttribute('data-at')); });
  el('past').addEventListener('click', function (e) {
    var b = e.target.closest('button'); if (!b) return;
    var pick = data[voice].filter(function (x) { return x.day === b.getAttribute('data-day'); })[0];
    if (pick) { show(pick); go(); el('go').focus(); }
  });
  el('pick').addEventListener('click', function (e) { var b = e.target.closest('button'); if (b && b.getAttribute('data-voice') !== voice) speak(b.getAttribute('data-voice')); });
  el('copy').addEventListener('click', function () {
    var b = this, url = 'https://' + el('feed').textContent;
    var done = function () { b.textContent = W.copied; setTimeout(function () { b.textContent = W.copy; }, 1800); };
    if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(url).then(done, function () { window.prompt(W.copy, url); });
    else window.prompt(W.copy, url);
  });
  // Apple Podcasts opens a feed by its address, on Apple's own devices only.
  if (/iPhone|iPad|Macintosh/.test(navigator.userAgent)) el('apple').hidden = false;
  try {
    var ms = navigator.mediaSession;
    [['play', function () { go(); }], ['pause', function () { if (clip) clip.pause(); }], ['previoustrack', function () { step(at() - ((now.stories[storyAt(at())] || {}).at || 0) > 5 ? 0 : -1); }], ['nexttrack', function () { step(1); }],
      ['seekbackward', function () { move(at() - 15); }], ['seekforward', function () { move(at() + 15); }], ['seekto', function (d) { move(d.seekTime); }]].forEach(function (x) { try { ms.setActionHandler(x[0], x[1]); } catch (e) {} });
  } catch (e) {}

  fetch('/data/podcast.json', { cache: 'no-cache' }).then(function (r) { if (!r.ok) throw r; return r.json(); }).then(function (got) {
    Object.keys(VOICES).forEach(function (k) { if (Array.isArray(got[k]) && got[k].length) data[k] = got[k]; });
    var codes = Object.keys(data);
    if (!codes.length) throw 0;
    el('pick').innerHTML = codes.length < 2 ? '' : codes.map(function (k) { return '<button type="button" lang="' + k + '" data-voice="' + k + '">' + VOICES[k] + '</button>'; }).join('');
    speak(data[lang] ? lang : codes[0]);
  }).catch(function () { el('note').textContent = W.none; });
}());
