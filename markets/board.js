/* The charts on /markets/ (26 Dec 2026). Two things:
   ASJ_BOARD.mount: a few markets on one chart, each as its change from the same day, with a
   ranking of them all beside it. Tap a row to put that market on the chart (four at most);
   point at one to see its line. Until 27 Dec every other market was a grey line behind
   these, and the owner found it too much. The table of every figure is behind Table.
   ASJ_BOARD.line: one series, for the converter's pair of currencies.
   Nothing here makes up a figure: a market with no close near the start of the period has a
   dash in the ranking and no line. */
(function () {
  'use strict';
  if (window.ASJ_BOARD) return;
  var DAY = 864e5, NS = 'http://www.w3.org/2000/svg', MAX = 4;
  function time(d) { return Date.parse(String(d).slice(0, 10) + 'T00:00:00Z'); }
  function label(t, year) { return new Date(t).toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: year ? 'numeric' : undefined, timeZone: 'UTC' }); }
  function pct(v, digits) {
    if (!isFinite(v)) return '\u2013';
    var d = digits == null ? 1 : digits, zero = Math.abs(v) < 0.5 / Math.pow(10, d);
    return (zero ? '' : v > 0 ? '+' : '\u2212') + Math.abs(zero ? 0 : v).toFixed(d) + '%';
  }
  function tone(v) { return !isFinite(v) || Math.abs(v) < 0.05 ? '' : v > 0 ? ' is-up' : ' is-down'; }
  function make(tag, attrs, parent) {
    var e = document.createElementNS(NS, tag);
    Object.keys(attrs || {}).forEach(function (k) { e.setAttribute(k, attrs[k]); });
    if (parent) parent.appendChild(e);
    return e;
  }
  function html(tag, cls, text, parent) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text != null) e.textContent = text;
    if (parent) parent.appendChild(e);
    return e;
  }
  function ticks(lo, hi, n) {
    var raw = (hi - lo) / Math.max(1, n), mag = Math.pow(10, Math.floor(Math.log(raw) / Math.LN10)), r = raw / mag;
    var step = (r <= 1 ? 1 : r <= 2 ? 2 : r <= 2.5 ? 2.5 : r <= 5 ? 5 : 10) * mag, out = [];
    for (var v = Math.ceil(lo / step - 1e-9) * step; v <= hi + step * 1e-9; v += step) out.push(Math.abs(v) < step * 1e-6 ? 0 : v);
    return { at: out, digits: step >= 1 && step % 1 === 0 ? 0 : step >= 0.1 ? 1 : 2 };
  }

  // The last close `days` before this market's own newest one, so a week here is the same
  // week as in the table. For the whole record, everyone starts on the same day.
  function cut(points, end, days, from) {
    var last = points[points.length - 1];
    if (!last || end - last.t > 8 * DAY) return null;
    var start = days ? last.t - days * DAY : from, base = null, i;
    for (i = 0; i < points.length && points[i].t <= start; i++) base = i;
    if (base === null || start - points[base].t > 10 * DAY) {
      base = null;
      for (i = 0; i < points.length; i++) if (points[i].t >= start) { if (points[i].t - start <= 4 * DAY) base = i; break; }
    }
    if (base === null || base >= points.length - 1) return null;
    var b = points[base].v;
    var line = points.slice(base).map(function (p) { return { t: p.t, v: (p.v / b - 1) * 100 }; });
    return { line: line, change: line[line.length - 1].v, from: points[base].t, to: last.t };
  }

  function mount(el, opt) {
    if (!el || !opt.items.length) return null;
    var state = { mode: opt.modes[0].key, range: opt.range || 'month', picks: [] };
    var RANGES = [{ key: 'week', days: 7, text: 'Week' }, { key: 'month', days: 30, text: 'Month' }, { key: 'all', days: 0, text: 'All' }];
    var slots = {};                                    // id -> colour 1..4, kept while it is on the chart
    function pick(id) {
      if (state.picks.indexOf(id) >= 0) return;
      if (state.picks.length >= MAX) { delete slots[state.picks.shift()]; }
      state.picks.push(id);
      var used = Object.keys(slots).map(function (k) { return slots[k]; });
      for (var s = 1; s <= MAX; s++) if (used.indexOf(s) < 0) { slots[id] = s; break; }
    }
    function drop(id) { state.picks = state.picks.filter(function (x) { return x !== id; }); delete slots[id]; }
    (opt.picks || []).forEach(pick);

    el.textContent = '';
    var bar = html('div', 'mk-bar', null, el);
    function group(name, list, key) {
      var g = html('div', 'mk-seg', null, bar);
      g.setAttribute('role', 'group'); g.setAttribute('aria-label', name);
      list.forEach(function (x) {
        var b = html('button', '', null, g);
        b.type = 'button'; b.dataset.key = x.key;
        html('span', 'mk-w', x.text, b);
        if (x.short) { b.setAttribute('aria-label', x.text); html('span', 'mk-s', x.short, b); }
        b.setAttribute('aria-pressed', String(state[key] === x.key));
        b.addEventListener('click', function () {
          if (state[key] === x.key) return;
          state[key] = x.key;
          g.querySelectorAll('button').forEach(function (o) { o.setAttribute('aria-pressed', String(o === b)); });
          draw();
        });
      });
    }
    group('Period', RANGES, 'range');
    if (opt.modes.length > 1) group(opt.modeName, opt.modes, 'mode');
    var say = html('p', 'mk-say', null, el);
    say.setAttribute('aria-live', 'polite');
    // Chart or Table: the section shows one of the two, so no market is listed twice.
    var section = el.closest('section'), hint = html('p', 'mk-say mk-hint', opt.hint || '', el), views = html('div', 'mk-seg mk-view', null, el);
    views.setAttribute('role', 'group'); views.setAttribute('aria-label', 'Show as');
    [['chart', 'Chart', 'M3 3v18h18M7 15l4-5 4 3 5-7'], ['table', 'Table', 'M3 5h18v14H3zM3 10h18M3 14.5h18M10 5v14']].forEach(function (v) {
      var b = html('button', '', null, views);
      b.type = 'button'; b.dataset.view = v[0]; b.setAttribute('aria-label', v[1]); b.title = v[1];
      html('span', 'mk-w', v[1], b);
      make('path', { d: v[2] }, make('svg', { viewBox: '0 0 24 24', 'aria-hidden': 'true', 'class': 'mk-s' }, b));
      b.setAttribute('aria-pressed', String(section.dataset.view === v[0]));
      b.addEventListener('click', function () {
        section.dataset.view = v[0];
        views.querySelectorAll('button').forEach(function (o) { o.setAttribute('aria-pressed', String(o === b)); });
        if (v[0] === 'chart') draw();
      });
    });
    var grid = html('div', 'mk-grid', null, el), plot = html('div', 'mk-plot', null, grid);
    var svg = make('svg', { tabindex: '0', role: 'img' }, plot), tip = html('div', 'mk-tip', null, plot);
    tip.hidden = true;
    var rank = html('ul', 'mk-rank', null, grid);
    rank.setAttribute('aria-label', 'Tap to show on the chart');
    var now = null;                                    // what is drawn: scales and cut series

    // The whole record starts on the day by which three in four markets had a figure.
    function common(mode) {
      var firsts = opt.items.map(function (x) { return x.points[mode] && x.points[mode].length ? x.points[mode][0].t : Infinity; }).filter(isFinite).sort(function (a, b) { return a - b; });
      return firsts.length ? firsts[Math.floor((firsts.length - 1) * 0.75)] : 0;
    }
    function compute() {
      var r = RANGES.filter(function (x) { return x.key === state.range; })[0], end = 0, from = common(state.mode);
      opt.items.forEach(function (x) { var p = x.points[state.mode]; if (p && p.length) end = Math.max(end, p[p.length - 1].t); });
      var rows = opt.items.map(function (x) {
        var p = x.points[state.mode], c = p && p.length ? cut(p, end, r.days, from) : null;
        return { item: x, cut: c, change: c ? c.change : NaN };
      });
      rows.sort(function (a, b) { return (isFinite(b.change) ? b.change : -1e9) - (isFinite(a.change) ? a.change : -1e9) || a.item.name.localeCompare(b.item.name); });
      return { rows: rows, end: end, from: from, range: r };
    }

    function draw() {
      var c = compute(), have = c.rows.filter(function (x) { return x.cut; });
      sentence(c, have); ranking(c.rows); chart(c, have);
    }

    function sentence(c, have) {
      say.textContent = '';
      if (state.note) { say.textContent = state.note; return; }
      if (!have.length) { say.textContent = 'We do not have enough closes for this period yet.'; return; }
      var up = have.filter(function (x) { return x.change >= 0.05; }).length, top = have[0], low = have[have.length - 1];
      var first = html('span', '', up + ' of ' + have.length + ' ', say);
      html('span', 'mk-noun', opt.noun + ' ', first); first.appendChild(document.createTextNode('rose. '));
      html('span', 'mk-say-x', 'Best ' + top.item.name + ' ' + pct(top.change) + ', worst ' + low.item.name + ' ' + pct(low.change) + '.', say);
    }

    function ranking(rows) {
      var shown = rows;
      if (opt.ends && rows.length > opt.ends * 2 + 2) {
        var good = rows.filter(function (x) { return isFinite(x.change); });
        shown = rows.filter(function (x) { var i = good.indexOf(x); return state.picks.indexOf(x.item.id) >= 0 || i >= 0 && (i < opt.ends || i >= good.length - opt.ends); });
      }
      var peak = shown.reduce(function (m, x) { return isFinite(x.change) ? Math.max(m, Math.abs(x.change)) : m; }, 0.1);
      var had = document.activeElement && rank.contains(document.activeElement) ? document.activeElement.dataset.id : '';
      rank.textContent = '';
      shown.forEach(function (x) {
        var li = html('li', '', null, rank), b = html('button', '', null, li), on = state.picks.indexOf(x.item.id) >= 0;
        b.type = 'button'; b.dataset.id = x.item.id; b.title = x.item.title || x.item.name;
        b.setAttribute('aria-pressed', String(on));
        html('i', 'mk-key' + (on ? ' s' + slots[x.item.id] : ''), null, b);
        html('span', 'mk-n', x.item.name, b);
        var track = html('span', 'mk-track', null, b), fill = html('i', tone(x.change).trim(), null, track);
        if (isFinite(x.change)) { fill.style.width = (Math.abs(x.change) / peak * 50).toFixed(1) + '%'; fill.style[x.change < 0 ? 'right' : 'left'] = '50%'; }
        html('span', 'mk-v' + tone(x.change), pct(x.change), b);
        if (!on) { b.addEventListener('pointerenter', function (e) { if (e.pointerType === 'mouse') peek(x); }); b.addEventListener('pointerleave', function () { peek(null); }); }
        b.addEventListener('click', function () { if (on) { if (state.picks.length > 1) drop(x.item.id); } else pick(x.item.id); draw(); });
        if (had === x.item.id) b.focus({ preventScroll: true });
      });
    }

    function chart(c, have) {
      var w = plot.clientWidth, h = plot.clientHeight;
      if (!w || !h) { now = null; return; }
      hide();
      svg.textContent = '';
      svg.setAttribute('viewBox', '0 0 ' + w + ' ' + h); svg.setAttribute('width', w); svg.setAttribute('height', h);
      var on = state.picks.map(function (id) { return have.filter(function (x) { return x.item.id === id; })[0]; }).filter(Boolean);
      var names = w >= 520, box = { l: 6, r: names ? 112 : 10, t: 12, b: 24 };
      if (!have.length) { now = null; return; }
      // The chosen lines set the scale.
      var lo = 0, hi = 0, start = Infinity;
      on.forEach(function (x) { x.cut.line.forEach(function (p) { lo = Math.min(lo, p.v); hi = Math.max(hi, p.v); }); });
      have.forEach(function (x) { start = Math.min(start, x.cut.from); });
      if (c.range.days) start = Math.max(start, c.end - (c.range.days + 5) * DAY); else start = c.from;
      if (hi - lo < 0.5) { hi += 0.25; lo -= 0.25; }
      var pad = (hi - lo) * 0.06; lo -= pad; hi += pad;
      var tk = ticks(lo, hi, h < 280 ? 4 : 6);
      var axis = tk.at.reduce(function (m, v) { return Math.max(m, pct(v, tk.digits).length); }, 0) * 7 + 10;
      box.l = axis;
      function X(t) { return box.l + (t - start) / ((c.end - start) || 1) * (w - box.l - box.r); }
      function Y(v) { return box.t + (hi - v) / (hi - lo) * (h - box.t - box.b); }
      var id = 'mk-clip-' + opt.id, clip = make('clipPath', { id: id }, make('defs', {}, svg));
      make('rect', { x: box.l, y: 0, width: Math.max(0, w - box.l - box.r + 6), height: h - box.b + 2 }, clip);
      tk.at.forEach(function (v) {
        make('line', { x1: box.l, x2: w - box.r, y1: Y(v), y2: Y(v), 'class': v === 0 ? 'mk-zero' : 'mk-line' }, svg);
        make('text', { x: box.l - 7, y: Y(v) + 4, 'class': 'mk-ax', 'text-anchor': 'end' }, svg).textContent = v === 0 ? '0' : pct(v, tk.digits);
      });
      var span = (c.end - start) / DAY, n = Math.max(2, Math.min(w < 520 ? 4 : 6, Math.floor(span)));
      for (var i = 0; i < n; i++) {
        var at = start + Math.round(span * i / (n - 1)) * DAY;
        make('text', { x: X(at), y: h - 6, 'class': 'mk-ax', 'text-anchor': i === 0 ? 'start' : i === n - 1 ? 'end' : 'middle' }, svg).textContent = label(at);
      }
      function path(line) { return line.map(function (p, k) { return (k ? 'L' : 'M') + X(p.t).toFixed(1) + ' ' + Y(p.v).toFixed(1); }).join(''); }
      var g = make('g', { 'clip-path': 'url(#' + id + ')' }, svg);
      var under = make('g', {}, g);
      on.forEach(function (x) { make('path', { d: path(x.cut.line), 'class': 'mk-main s' + slots[x.item.id] }, g); });
      var tags = on.map(function (x) { var p = x.cut.line[x.cut.line.length - 1]; return { x: x, px: X(p.t), py: Y(p.v), y: Y(p.v) }; }).sort(function (a, b) { return a.y - b.y; });
      tags.forEach(function (q) { make('circle', { cx: q.px, cy: q.py, r: 4.5, 'class': 'mk-dot s' + slots[q.x.item.id] }, svg); });
      if (names) {
        for (i = 1; i < tags.length; i++) tags[i].y = Math.max(tags[i].y, tags[i - 1].y + 17);
        var over = tags.length ? tags[tags.length - 1].y - (h - box.b - 2) : 0;
        if (over > 0) for (i = tags.length - 1; i >= 0; i--) { tags[i].y -= over; if (i && tags[i].y - tags[i - 1].y >= 17 + over) break; }
        tags.forEach(function (q) {
          if (Math.abs(q.y - q.py) > 3 || w - box.r - q.px > 6) make('path', { d: 'M' + (q.px + 6) + ' ' + q.py + 'L' + (w - box.r + 10) + ' ' + q.y, 'class': 'mk-lead' }, svg);
          make('text', { x: w - box.r + 13, y: q.y + 4.5, 'class': 'mk-tag' }, svg).textContent = q.x.item.tag || q.x.item.name;
        });
      }
      var days = {};
      on.forEach(function (x) { x.cut.line.forEach(function (p) { if (p.t >= start) days[p.t] = 1; }); });
      now = { X: X, Y: Y, w: w, h: h, box: box, on: on, days: Object.keys(days).map(Number).sort(function (a, b) { return a - b; }), at: -1,
        cross: make('line', { y1: box.t, y2: h - box.b, x1: 0, x2: 0, 'class': 'mk-cross', visibility: 'hidden' }, svg), dots: make('g', {}, svg), under: under, path: path };
      svg.setAttribute('aria-label', opt.what + '. ' + on.map(function (x) { return x.item.name + ' ' + pct(x.change); }).join(', ') + '. Arrow keys read each day.');
    }

    // The line of a market that is not chosen, while the mouse is on its row.
    function peek(x) { if (!now) return; now.under.textContent = ''; if (x && x.cut) make('path', { d: now.path(x.cut.line), 'class': 'mk-faint' }, now.under); }

    /* The readout: every chosen market on the day under the finger, not only the nearest line. */
    function value(x, t) { var v = null; x.cut.line.forEach(function (p) { if (p.t <= t && t - p.t <= 6 * DAY) v = p; }); return v; }
    function show(i) {
      if (!now || !now.days.length) return;
      now.at = Math.max(0, Math.min(now.days.length - 1, i));
      var t = now.days[now.at], px = now.X(t);
      now.cross.setAttribute('x1', px); now.cross.setAttribute('x2', px); now.cross.setAttribute('visibility', 'visible');
      now.dots.textContent = ''; tip.textContent = '';
      html('p', '', label(t, true), tip);
      now.on.map(function (x) { return { x: x, p: value(x, t) }; }).filter(function (q) { return q.p; })
        .sort(function (a, b) { return b.p.v - a.p.v; }).forEach(function (q) {
          make('circle', { cx: now.X(q.p.t), cy: now.Y(q.p.v), r: 4, 'class': 'mk-dot s' + slots[q.x.item.id] }, now.dots);
          var row = html('div', '', null, tip);
          html('i', 'mk-key s' + slots[q.x.item.id], null, row); html('b', '', pct(q.p.v), row); html('span', '', q.x.item.name, row);
        });
      tip.hidden = false;
      var tw = tip.offsetWidth, left = px + 14 + tw > now.w - 4 ? px - tw - 14 : px + 14;
      tip.style.left = Math.max(0, left) + 'px';
    }
    function hide() { tip.hidden = true; if (now) { now.at = -1; now.cross.setAttribute('visibility', 'hidden'); now.dots.textContent = ''; } }
    function near(e) {
      if (!now || !now.days.length) return;
      var x = e.clientX - svg.getBoundingClientRect().left, best = 0;
      now.days.forEach(function (t, i) { if (Math.abs(now.X(t) - x) < Math.abs(now.X(now.days[best]) - x)) best = i; });
      show(best);
    }
    svg.addEventListener('pointermove', near);
    svg.addEventListener('pointerdown', near);
    svg.addEventListener('pointerleave', function (e) { if (e.pointerType === 'mouse') hide(); });
    document.addEventListener('pointerdown', function (e) { if (!plot.contains(e.target)) hide(); });
    svg.addEventListener('keydown', function (e) {
      if (!now || (e.key !== 'ArrowLeft' && e.key !== 'ArrowRight' && e.key !== 'Escape')) return;
      e.preventDefault();
      if (e.key === 'Escape') return hide();
      show(now.at < 0 ? now.days.length - 1 : now.at + (e.key === 'ArrowRight' ? 1 : -1));
    });
    svg.addEventListener('blur', hide);
    var seen = 0;
    if (window.ResizeObserver) new ResizeObserver(function () { var w = plot.clientWidth; if (w && w !== seen) { seen = w; var c = compute(); chart(c, c.rows.filter(function (x) { return x.cut; })); } }).observe(plot);
    draw();
    return { pick: function (id) { if (opt.items.some(function (x) { return x.id === id; })) { pick(id); draw(); } }, draw: draw,
      // A sentence in place of the usual one, for a country that is not on this chart.
      note: function (text) { if ((state.note || '') !== text) { state.note = text; draw(); } },
      reset: function () { state.picks = []; slots = {}; (opt.picks || []).forEach(pick); draw(); } };
  }

  /* One series: the converter's two currencies. Values are said in full, not as a change. */
  function line(el, points, opt) {
    if (!el) return;
    el.textContent = '';
    if (!points || points.length < 5) { html('p', 'mk-note', opt.none, el); return; }
    var first = points[0], last = points[points.length - 1], lo = first, hi = first;
    points.forEach(function (p) { if (p.v < lo.v) lo = p; if (p.v > hi.v) hi = p; });
    html('p', 'mk-pair-h', opt.title, el);
    var plot = html('div', 'mk-plot mk-plot-one', null, el), svg = make('svg', { role: 'img', tabindex: '0', 'aria-label': opt.title }, plot), tip = html('div', 'mk-tip', null, plot);
    tip.hidden = true;
    var facts = html('dl', 'mk-facts', null, el);
    [['High', opt.fmt(hi.v), label(hi.t)], ['Low', opt.fmt(lo.v), label(lo.t)], ['Change', pct((last.v / first.v - 1) * 100), 'since ' + label(first.t)]].forEach(function (f) {
      var d = html('div', '', null, facts); html('dt', '', f[0], d); var dd = html('dd', '', null, d); html('b', '', f[1], dd); html('span', '', f[2], dd);
    });
    var w = plot.clientWidth, h = plot.clientHeight;
    if (!w || !h) return;
    var a = lo.v, b = hi.v; if (b - a < b * 0.002) { b += b * 0.001; a -= a * 0.001; }
    var pad = (b - a) * 0.08; a -= pad; b += pad;
    var tk = ticks(a, b, 4), texts = tk.at.map(opt.fmt), left = texts.reduce(function (m, s) { return Math.max(m, s.length); }, 0) * 7.4 + 10;
    if (texts.some(function (s, i) { return i && s === texts[i - 1]; })) texts = tk.at.map(function (v) { return v.toPrecision(5); });
    function X(t) { return left + (t - first.t) / (last.t - first.t) * (w - left - 12); }
    function Y(v) { return 10 + (b - v) / (b - a) * (h - 34); }
    svg.setAttribute('viewBox', '0 0 ' + w + ' ' + h); svg.setAttribute('width', w); svg.setAttribute('height', h);
    tk.at.forEach(function (v, i) {
      make('line', { x1: left, x2: w - 12, y1: Y(v), y2: Y(v), 'class': 'mk-line' }, svg);
      make('text', { x: left - 7, y: Y(v) + 4, 'class': 'mk-ax', 'text-anchor': 'end' }, svg).textContent = texts[i];
    });
    [0, 1, 2].forEach(function (i) { var t = first.t + Math.round((last.t - first.t) / DAY * i / 2) * DAY; make('text', { x: X(t), y: h - 6, 'class': 'mk-ax', 'text-anchor': ['start', 'middle', 'end'][i] }, svg).textContent = label(t); });
    make('path', { d: points.map(function (p, k) { return (k ? 'L' : 'M') + X(p.t).toFixed(1) + ' ' + Y(p.v).toFixed(1); }).join(''), 'class': 'mk-main s1' }, svg);
    make('circle', { cx: X(last.t), cy: Y(last.v), r: 4.5, 'class': 'mk-dot s1' }, svg);
    var cross = make('line', { y1: 8, y2: h - 24, 'class': 'mk-cross', visibility: 'hidden' }, svg), dot = make('circle', { r: 4, 'class': 'mk-dot s1', visibility: 'hidden' }, svg), at = -1;
    function show(i) {
      at = Math.max(0, Math.min(points.length - 1, i));
      var p = points[at], x = X(p.t);
      cross.setAttribute('x1', x); cross.setAttribute('x2', x); cross.setAttribute('visibility', 'visible');
      dot.setAttribute('cx', x); dot.setAttribute('cy', Y(p.v)); dot.setAttribute('visibility', 'visible');
      tip.textContent = ''; html('p', '', label(p.t, true), tip); html('b', '', opt.say(p.v), html('div', '', null, tip));
      tip.hidden = false;
      tip.style.left = Math.max(0, x + 14 + tip.offsetWidth > w ? x - tip.offsetWidth - 14 : x + 14) + 'px';
    }
    function hide() { at = -1; tip.hidden = true; cross.setAttribute('visibility', 'hidden'); dot.setAttribute('visibility', 'hidden'); }
    function near(e) { var x = e.clientX - svg.getBoundingClientRect().left, best = 0; points.forEach(function (p, i) { if (Math.abs(X(p.t) - x) < Math.abs(X(points[best].t) - x)) best = i; }); show(best); }
    svg.addEventListener('pointermove', near); svg.addEventListener('pointerdown', near); svg.addEventListener('blur', hide);
    svg.addEventListener('pointerleave', function (e) { if (e.pointerType === 'mouse') hide(); });
    svg.addEventListener('keydown', function (e) { if (e.key === 'ArrowLeft' || e.key === 'ArrowRight') { e.preventDefault(); show(at < 0 ? points.length - 1 : at + (e.key === 'ArrowRight' ? 1 : -1)); } });
  }

  window.ASJ_BOARD = { mount: mount, line: line, cut: cut, pct: pct, time: time };
}());
