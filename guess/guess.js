/* Guess the country (25 Dec 2026): one African country's outline a day, five guesses. Each
   guess gives the distance to the answer and the way to go; hints come after the second
   and the fourth. Everybody gets the same country on the same day, all 55 come round before
   one repeats, and nothing leaves the reader's device: the run is kept in localStorage.
   Outlines: data/locator.json. Words: guess/words.js. */
(function () {
  'use strict';
  var ALL = window.ASJ_GUESS_WORDS;
  if (!ALL) return;
  var lang = document.documentElement.lang.slice(0, 2), W = ALL[lang] || ALL.en, EN = ALL.en;
  var KEY = 'asj:guess', TRIES = 5, DAY0 = Date.UTC(2026, 11, 20);
  var ISLANDS = ['cv', 'km', 'mg', 'mu', 'st', 'sc'];
  var INLAND = ['bw', 'bf', 'bi', 'cf', 'td', 'et', 'ls', 'mw', 'ml', 'ne', 'rw', 'ss', 'sz', 'ug', 'zm', 'zw'];
  var BORDERS = {
    dz: 'tn ly ne ml mr eh ma', ao: 'cd cg zm na', bj: 'bf ne ng tg', bw: 'za na zw zm', bf: 'ml ne bj tg gh ci', bi: 'rw tz cd', cm: 'ng td cf cg ga gq',
    cf: 'td sd ss cd cg cm', td: 'ly sd cf cm ng ne', cg: 'ga cm cf cd ao', cd: 'cg cf ss ug rw bi tz zm ao', ci: 'lr gn ml bf gh', dj: 'er et so', eg: 'ly sd',
    gq: 'cm ga', er: 'sd et dj', sz: 'za mz', et: 'er dj so ke ss sd', ga: 'gq cm cg', gm: 'sn', gh: 'ci bf tg', gn: 'gw sn ml ci lr sl', gw: 'sn gn', ke: 'et so tz ug ss',
    ls: 'za', lr: 'sl gn ci', ly: 'eg sd td ne dz tn', mw: 'tz mz zm', ml: 'dz ne bf ci gn sn mr', mr: 'eh dz ml sn', ma: 'dz eh', mz: 'tz mw zm zw za sz', na: 'ao zm bw za',
    ne: 'dz ly td ng bj bf ml', ng: 'bj ne td cm', rw: 'ug tz bi cd', sn: 'mr ml gn gw gm', sl: 'gn lr', so: 'dj et ke', za: 'na bw zw mz sz ls', ss: 'sd et ke ug cd cf',
    sd: 'eg ly td cf ss et er', tz: 'ke ug rw bi cd zm mw mz', tg: 'gh bf bj', tn: 'dz ly', ug: 'ke ss cd rw tz', eh: 'ma mr dz', zm: 'ao cd tz mw mz zw bw na', zw: 'za bw zm mz'
  };
  // Other names people type.
  var ALSO = { cd: 'drc dr congo congo kinshasa zaire', cg: 'congo brazzaville republic of the congo', ci: 'ivory coast cote d ivoire', cv: 'cape verde', sz: 'swaziland', cf: 'car', za: 'rsa', eh: 'sahrawi sadr', gm: 'the gambia', tz: 'zanzibar', bf: 'upper volta', st: 'sao tome' };
  var CODES = Object.keys(EN.names).sort();

  var el = function (id) { return document.getElementById('gs-' + id); };
  var esc = function (s) { return String(s).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); };
  var fill = function (s, o) { return s.replace(/\{(\w+)\}/g, function (_, k) { return o[k]; }); };
  var name = function (cc) { return W.names[cc] || EN.names[cc]; };
  // Letters only, no accents, so "cote divoire" finds Côte d'Ivoire.
  var plain = function (s) { return String(s).normalize('NFD').replace(/[\u0300-\u036f\u064b-\u0652]/g, '').toLowerCase().replace(/[^\p{L}\p{N}]+/gu, ' ').trim(); };

  /* ── Which country today ── */
  var today = (function () { var d = new Date(); return Math.round((Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()) - DAY0) / 864e5); }());
  // A fresh order of all 55 for every round of 55 days, the same on every device.
  function order(round) {
    var list = CODES.slice(), seed = 7919 * (round + 3);
    for (var i = list.length - 1; i > 0; i--) {
      seed = (seed * 1103515245 + 12345) % 2147483648;
      var j = Math.floor(seed / 2147483648 * (i + 1)), t = list[i]; list[i] = list[j]; list[j] = t;
    }
    return list;
  }
  function countryOf(day) {
    var n = CODES.length, round = Math.floor(day / n), at = ((day % n) + n) % n, list = order(round);
    // The last of one round and the first of the next are never the same country.
    if (at < 2 && order(round - 1)[n - 1] === list[0]) return list[1 - at];
    return list[at];
  }

  /* ── The reader's own run ── */
  function load() { try { var s = JSON.parse(localStorage.getItem(KEY)); if (s && typeof s === 'object') return s; } catch (e) {} return {}; }
  var run = load();
  function keep() { try { localStorage.setItem(KEY, JSON.stringify(run)); } catch (e) {} }

  var shapes = null, answer = '', tries = [], done = false, practice = false;

  function centre(cc) { return shapes[cc].m; }
  function away(a, b) {
    var r = Math.PI / 180, p = centre(a), q = centre(b), x = Math.sin((q[1] - p[1]) * r / 2), y = Math.sin((q[0] - p[0]) * r / 2);
    return 12742 * Math.asin(Math.sqrt(x * x + Math.cos(p[1] * r) * Math.cos(q[1] * r) * y * y));
  }
  // Which way to go, on the map as people see it: up is north.
  function turn(a, b) { var p = centre(a), q = centre(b); return (Math.atan2((q[0] - p[0]) * Math.cos((p[1] + q[1]) * Math.PI / 360), q[1] - p[1]) * 180 / Math.PI + 360) % 360; }
  function near(km) { return Math.max(0, 1 - km / 7000); }

  /* ── The outline ── */
  function prepare(raw) {
    var out = {};
    CODES.forEach(function (cc) {
      var c = raw.c[cc]; if (!c) return;
      // The middle of the largest piece of land, by area.
      var best = 0, mid = null;
      c.d.split('M').forEach(function (ring) {
        var pts = ring.replace(/Z.*/, '').split('L').map(function (p) { return p.split(',').map(Number); }).filter(function (p) { return p.length === 2 && !isNaN(p[0]) && !isNaN(p[1]); });
        var area = 0, x = 0, y = 0;
        for (var i = 0; i < pts.length; i++) {
          var a = pts[i], b = pts[(i + 1) % pts.length], k = a[0] * b[1] - b[0] * a[1];
          area += k; x += (a[0] + b[0]) * k; y += (a[1] + b[1]) * k;
        }
        if (Math.abs(area) > best) { best = Math.abs(area); mid = [x / (3 * area), -(y / (3 * area))]; }
      });
      out[cc] = { d: c.d, b: c.b, m: mid || [(c.b[0] + c.b[2]) / 2, -(c.b[1] + c.b[3]) / 2] };
    });
    return out;
  }
  function draw() {
    var s = shapes[answer], w = s.b[2] - s.b[0], h = s.b[3] - s.b[1], pad = Math.max(w, h) * 0.06;
    // Degrees of longitude are shorter away from the equator.
    var k = Math.cos(s.m[1] * Math.PI / 180);
    el('map').innerHTML = '<svg viewBox="' + [(s.b[0] - pad) * k, s.b[1] - pad, (w + 2 * pad) * k, h + 2 * pad].map(function (n) { return n.toFixed(3); }).join(' ') + '" aria-hidden="true"><path transform="scale(' + k.toFixed(4) + ' 1)" vector-effect="non-scaling-stroke" d="' + s.d + '"/></svg>';
    el('map').setAttribute('aria-label', done ? name(answer) : W.ask);
  }

  /* ── The board ── */
  var ARROW = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 20V5M5.5 11.5 12 5l6.5 6.5"/></svg>';
  var TICK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>';
  var WAYS = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
  function km(n) { try { return new Intl.NumberFormat(lang === 'ar' ? 'ar-u-nu-latn' : lang).format(n); } catch (e) { return String(n); } }
  function row(cc) {
    if (cc === answer) return '<li class="is-right"><b>' + esc(name(cc)) + '</b><i class="gs-dir">' + TICK + '</i></li>';
    var d = away(cc, answer), a = turn(cc, answer), n = Math.round(d / 10) * 10;
    return '<li style="--near:' + Math.round(near(d) * 100) + '%"><b>' + esc(name(cc)) + '</b><span dir="ltr">' + km(n) + ' km</span><i class="gs-dir" role="img" aria-label="' + WAYS[Math.round(a / 45) % 8] + '" style="--turn:' + Math.round(a) + 'deg">' + ARROW + '</i></li>';
  }
  function hint() {
    if (done) return '';
    var out = [];
    if (tries.length >= 2) out.push(ISLANDS.indexOf(answer) >= 0 ? W.island : INLAND.indexOf(answer) >= 0 ? W.inland : W.coast);
    if (tries.length >= 4 && BORDERS[answer]) out.push(fill(W.borders, { list: BORDERS[answer].split(' ').map(name).join(lang === 'ar' ? '، ' : ', ') }));
    return out.join(' ');
  }
  function paint() {
    el('step').textContent = (practice ? W.practice + ' \u00b7 ' : '') + (done ? '' : fill(W.of, { n: tries.length + 1 }));
    el('step').hidden = done;
    el('tries').innerHTML = tries.map(row).join('');
    el('form').hidden = done;
    el('how').hidden = tries.length > 0;
    el('note').textContent = hint();
    draw();
    el('end').hidden = !done;
    if (done) finish();
  }
  function squares() {
    return tries.map(function (cc) { if (cc === answer) return '\ud83d\udfe9'; var d = away(cc, answer); return d < 1200 ? '\ud83d\udfe8' : d < 3000 ? '\ud83d\udfe7' : '\u2b1b'; }).join('');
  }
  function until() {
    var now = new Date(), end = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1), m = Math.max(1, Math.ceil((end - now) / 6e4));
    return Math.floor(m / 60) + ':' + ('0' + m % 60).slice(-2);
  }
  function finish() {
    var won = tries.indexOf(answer) >= 0, nm = name(answer), app = '/' + (lang === 'en' ? '' : '?lang=' + lang) + '#/' + answer + '/news';
    var stats = practice ? '' : '<dl class="gs-stats"><div><dt>' + esc(W.streak) + '</dt><dd>' + (run.streak || 0) + '</dd></div><div><dt>' + esc(W.played) + '</dt><dd>' + (run.played || 0) + '</dd></div><div><dt>' + esc(W.won) + '</dt><dd>' + (run.won || 0) + '</dd></div></dl>';
    el('end').innerHTML = '<h2>' + esc(fill(won ? W.right : W.wrong, { name: nm })) + '</h2>' +
      '<a class="gs-news" href="' + app + '">' + esc(fill(W.news, { name: nm })) + ' <span aria-hidden="true">' + (lang === 'ar' ? '\u2190' : '\u2192') + '</span></a>' +
      '<ul class="gs-heads" id="gs-heads"></ul>' + stats +
      '<div class="gs-acts">' + (practice ? '' : '<button type="button" id="gs-share">' + esc(W.share) + '</button>') + '<button type="button" id="gs-again">' + esc(W.again) + '</button></div>' +
      (practice ? '' : '<p class="gs-next" id="gs-next"></p>');
    var next = el('next'), share = el('share');
    if (next) { var tick = function () { next.textContent = fill(W.next, { t: until() }); }; tick(); clearInterval(finish.timer); finish.timer = setInterval(tick, 30000); }
    if (share) share.addEventListener('click', function () { send(share, won); });
    el('again').addEventListener('click', function () {
      var pick; do { pick = CODES[Math.floor(Math.random() * CODES.length)]; } while (pick === answer || pick === countryOf(today));
      practice = true; answer = pick; tries = []; done = false; paint(); el('in').value = ''; el('in').focus({ preventScroll: true }); el('map').scrollIntoView({ block: 'nearest' });
    });
    heads(answer);
  }
  // Three headlines from the country just found: the reader's language where it has them.
  function heads(cc) {
    var get = function (u) { return fetch(u).then(function (r) { return r.ok ? r.json() : []; }).catch(function () { return []; }); };
    var ok = function (l) { return (Array.isArray(l) ? l : []).filter(function (s) { return s && s.h && /^\/(?:[a-z]{2,8}\/)?[a-z]{2}\/[a-z0-9-]+\/$/.test(String(s.u || '')); }).slice(0, 3); };
    (lang === 'en' ? Promise.resolve([]) : get('/data/earlier/' + lang + '/' + cc + '.json')).then(function (own) {
      own = ok(own);
      return own.length ? { l: own, en: false } : get('/data/earlier/' + cc + '.json').then(function (e) { return { l: ok(e), en: lang !== 'en' }; });
    }).then(function (r) {
      var list = el('heads');
      if (!list || cc !== answer || !done) return;
      list.innerHTML = r.l.map(function (s) { return '<li><a href="' + esc(s.u) + '"' + (r.en ? ' lang="en" dir="ltr"' : '') + '>' + esc(s.h) + '</a></li>'; }).join('');
    });
  }
  function send(button, won) {
    var text = W.title + ' #' + (today + 1) + ' ' + (won ? tries.length : 'X') + '/' + TRIES + '\n' + squares(), url = 'https://africanstreetjournal.com/guess/' + (lang === 'en' ? '' : '?lang=' + lang);
    if (navigator.share) { navigator.share({ text: text + '\n' + url }).catch(function () {}); return; }
    var ok = function () { button.textContent = W.copied; setTimeout(function () { button.textContent = W.share; }, 1800); };
    if (navigator.clipboard) navigator.clipboard.writeText(text + '\n' + url).then(ok, function () {});
  }
  function guess(cc) {
    if (done || !shapes[cc]) return;
    el('in').value = ''; list([]);
    if (tries.indexOf(cc) >= 0) { el('note').textContent = fill(W.dup, { name: name(cc) }); return; }
    tries.push(cc);
    done = cc === answer || tries.length >= TRIES;
    if (!practice) {
      run.day = today; run.g = tries.slice(); run.done = done;
      if (done) {
        var won = cc === answer;
        run.played = (run.played || 0) + 1; run.won = (run.won || 0) + (won ? 1 : 0);
        run.streak = won ? (run.last === today - 1 ? run.streak || 0 : 0) + 1 : 0;
        if (won) run.last = today;
      }
      keep();
    }
    paint();
    if (done) { el('end').querySelector('a').focus({ preventScroll: true }); el('end').scrollIntoView({ block: 'nearest', behavior: 'smooth' }); }
    else el('in').focus({ preventScroll: true });
  }

  /* ── Typing a country ── */
  // On a phone the keyboard covers what is below the box, so the names open above it, best
  // match nearest the thumb (guess.css).
  var PHONE = window.matchMedia('(max-width:760px)');
  var shown = [], at = -1;
  var index = CODES.map(function (cc) { return { cc: cc, n: plain(name(cc)), all: ' ' + [plain(name(cc)), plain(EN.names[cc]), ALSO[cc] || ''].join(' ') }; })
    .sort(function (a, b) { return a.n.localeCompare(b.n, lang); });
  function find(q) {
    q = plain(q); if (!q) return [];
    // Zulu names begin "i-": "Kenya" finds i-Kenya because every word is matched from its start.
    return index.filter(function (c) { return c.all.indexOf(' ' + q) >= 0; })
      .sort(function (a, b) { return (b.n.indexOf(q) === 0) - (a.n.indexOf(q) === 0); }).slice(0, PHONE.matches ? 4 : 6).map(function (c) { return c.cc; });
  }
  function list(items) {
    shown = items; at = items.length ? 0 : -1;
    var ul = el('list');
    ul.innerHTML = items.map(function (cc, i) { return '<li role="option" id="gs-o' + i + '" data-cc="' + cc + '" aria-selected="' + (i === 0) + '">' + esc(name(cc)) + '</li>'; }).join('');
    ul.hidden = !items.length;
    el('in').setAttribute('aria-expanded', String(!!items.length));
    if (at >= 0) el('in').setAttribute('aria-activedescendant', 'gs-o0'); else el('in').removeAttribute('aria-activedescendant');
  }
  function move(step) {
    if (!shown.length) return;
    at = (at + step + shown.length) % shown.length;
    Array.prototype.forEach.call(el('list').children, function (li, i) { li.setAttribute('aria-selected', String(i === at)); if (i === at) li.scrollIntoView({ block: 'nearest' }); });
    el('in').setAttribute('aria-activedescendant', 'gs-o' + at);
  }
  el('in').addEventListener('input', function () {
    var hits = find(this.value); list(hits);
    el('note').textContent = !hits.length && plain(this.value).length > 2 ? W.none : hint();
  });
  el('in').addEventListener('keydown', function (e) {
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); move(e.key === 'ArrowDown' ? 1 : -1); }
    else if (e.key === 'Escape' && shown.length) { e.preventDefault(); list([]); }
  });
  el('form').addEventListener('submit', function (e) { e.preventDefault(); if (shown[at]) guess(shown[at]); });
  el('list').addEventListener('mousedown', function (e) { e.preventDefault(); });
  el('list').addEventListener('click', function (e) { var li = e.target.closest('li'); if (li) guess(li.getAttribute('data-cc')); });
  document.addEventListener('click', function (e) { if (!e.target.closest('#gs-form')) list([]); });

  /* ── Start ── */
  document.title = W.title + ' | The African Street Journal';
  el('title').textContent = W.title; el('intro').textContent = W.intro; el('ask').textContent = W.ask; el('how').textContent = W.how;
  el('in').placeholder = W.ph;
  if (W.m) {
    // The Menu in the reader's language, as on that language's own pages.
    var a = function (href, t) { return '<a href="' + href + '">' + esc(t) + '</a>'; }, p = '/' + W.path + '/', menu = document.querySelector('.asj-info-menu');
    if (menu) menu.innerHTML = '<p class="asj-menu-h">' + esc(W.m.menuRead) + '</p>' + a(p, W.m.edition) + a(p + '#all-countries', W.m.menuCountries) + a('/markets/', W.m.menuMarkets) +
      '<p class="asj-menu-h">' + esc(W.m.menuPaper) + '</p>' + a(p + 'about/', W.m.menuAbout) + a('/contact/', W.m.menuContact) + a('/corrections/', W.m.menuCorrections) + a('/privacy/', W.m.menuPrivacy);
    var sum = document.querySelector('.asj-info > summary'); if (sum) sum.textContent = W.menu;
    var bar = document.querySelector('.asj-bar'); if (bar) bar.remove();
    var foot = document.querySelector('footer'); if (foot && foot.firstChild) foot.firstChild.textContent = 'The African Street Journal \u00b7 ' + W.foot;
  }
  fetch('/data/locator.json').then(function (r) { return r.json(); }).then(function (raw) {
    shapes = prepare(raw);
    answer = countryOf(today);
    if (run.day === today && Array.isArray(run.g)) { tries = run.g.filter(function (cc) { return shapes[cc]; }); done = !!run.done; }
    else if (run.last !== undefined && run.last < today - 1 && run.streak) { run.streak = 0; keep(); }
    paint();
    document.getElementById('gs').classList.add('is-on');
  }).catch(function () { el('note').textContent = ''; });
  window.ASJ_GUESS = { countryOf: countryOf, order: order, borders: BORDERS, inland: INLAND, islands: ISLANDS, find: find, away: function (a, b) { return away(a, b); }, turn: function (a, b) { return turn(a, b); } };
}());
