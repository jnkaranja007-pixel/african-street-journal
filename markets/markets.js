/* /markets/: every stock index the journal follows (data/indices.js, refreshed daily by
   update-markets.yml), the shares that moved most on ten exchanges (data/markets.json) and
   every African currency against the dollar, euro and pound (data/fx-history.json, saved by
   the desk each day). Four tabs; the charts are board.js. Tables sort on every column. */
(function () {
  'use strict';
  var NAMES = {
    dz:'Algeria',ao:'Angola',bj:'Benin',bw:'Botswana',bf:'Burkina Faso',bi:'Burundi',cv:'Cabo Verde',cm:'Cameroon',
    cf:'Central African Republic',td:'Chad',km:'Comoros',cd:'DR Congo',cg:'Republic of Congo',ci:"Côte d'Ivoire",
    dj:'Djibouti',eg:'Egypt',gq:'Equatorial Guinea',er:'Eritrea',sz:'Eswatini',et:'Ethiopia',ga:'Gabon',gm:'Gambia',
    gh:'Ghana',gn:'Guinea',gw:'Guinea-Bissau',ke:'Kenya',ls:'Lesotho',lr:'Liberia',ly:'Libya',mg:'Madagascar',
    mw:'Malawi',ml:'Mali',mr:'Mauritania',mu:'Mauritius',ma:'Morocco',mz:'Mozambique',na:'Namibia',ne:'Niger',
    ng:'Nigeria',rw:'Rwanda',st:'São Tomé and Príncipe',sn:'Senegal',sc:'Seychelles',sl:'Sierra Leone',so:'Somalia',
    za:'South Africa',ss:'South Sudan',sd:'Sudan',tz:'Tanzania',tg:'Togo',tn:'Tunisia',ug:'Uganda',eh:'Western Sahara',
    zm:'Zambia',zw:'Zimbabwe'
  };
  var CURRENCY = {
    dz:'DZD',so:'SOS',zw:'ZWG',zm:'ZMW',za:'ZAR',ug:'UGX',tz:'TZS',tn:'TND',tg:'XOF',td:'XAF',sz:'SZL',sl:'SLE',sn:'XOF',
    ss:'SSP',sd:'SDG',eh:'MAD',rw:'RWF',ng:'NGN',ne:'XOF',na:'NAD',mw:'MWK',mr:'MRU',mz:'MZN',ml:'XOF',mg:'MGA',ma:'MAD',
    ls:'LSL',ly:'LYD',lr:'LRD',ke:'KES',gq:'XAF',gw:'XOF',gm:'GMD',gn:'GNF',gh:'GHS',ga:'XAF',et:'ETB',er:'ERN',eg:'EGP',
    dj:'DJF',cg:'XAF',cd:'CDF',cm:'XAF',ci:'XOF',cf:'XAF',bw:'BWP',bf:'XOF',bj:'XOF',bi:'BIF',ao:'AOA',cv:'CVE',st:'STN',
    km:'KMF',mu:'MUR',sc:'SCR'
  };
  var CCY_NAME = {
    AOA:'Angolan kwanza',BIF:'Burundian franc',BWP:'Botswana pula',CDF:'Congolese franc',CVE:'Cabo Verde escudo',
    DJF:'Djiboutian franc',DZD:'Algerian dinar',EGP:'Egyptian pound',ERN:'Eritrean nakfa',ETB:'Ethiopian birr',
    GHS:'Ghanaian cedi',GMD:'Gambian dalasi',GNF:'Guinean franc',KES:'Kenyan shilling',KMF:'Comorian franc',
    LRD:'Liberian dollar',LSL:'Lesotho loti',LYD:'Libyan dinar',MAD:'Moroccan dirham',MGA:'Malagasy ariary',
    MRU:'Mauritanian ouguiya',MUR:'Mauritian rupee',MWK:'Malawian kwacha',MZN:'Mozambican metical',NAD:'Namibian dollar',
    NGN:'Nigerian naira',RWF:'Rwandan franc',SCR:'Seychellois rupee',SDG:'Sudanese pound',SLE:'Sierra Leonean leone',
    SOS:'Somali shilling',SSP:'South Sudanese pound',STN:'São Tomé dobra',SZL:'Swazi lilangeni',TND:'Tunisian dinar',
    TZS:'Tanzanian shilling',UGX:'Ugandan shilling',XAF:'Central African CFA franc',XOF:'West African CFA franc',
    ZAR:'South African rand',ZMW:'Zambian kwacha',ZWG:'Zimbabwe Gold'
  };
  var KIT = window.ASJ_FX_TREND;
  var collator = new Intl.Collator('en', { sensitivity: 'base' });
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function day(iso) {
    var t = Date.parse(String(iso || '').slice(0, 10) + 'T12:00:00Z');
    return isFinite(t) ? new Date(t).toLocaleDateString('en-GB', { day: 'numeric', month: 'short', timeZone: 'UTC' }) : '';
  }
  function ageDays(iso) { var t = Date.parse(String(iso || '').slice(0, 10) + 'T12:00:00Z'); return isFinite(t) ? (Date.now() - t) / 864e5 : Infinity; }
  function countriesText(list) {
    var names = list.map(function (c) { return NAMES[c] || c.toUpperCase(); }).sort(collator.compare);
    if (names.length <= 2) return names.join(' and ');
    return names.length + ' countries: ' + names.slice(0, -1).join(', ') + ' and ' + names[names.length - 1];
  }
  function signed(p, digits) {
    if (!isFinite(p)) return '';
    var v = Math.abs(p) < 0.005 ? 0 : p;
    return (v > 0 ? '+' : v < 0 ? '\u2212' : '') + Math.abs(v).toFixed(digits == null ? 2 : digits) + '%';
  }
  function tone(p) { return !isFinite(p) || Math.abs(p) < 0.005 ? '' : p > 0 ? ' is-up' : ' is-down'; }

  var BOARD = window.ASJ_BOARD, DAYMS = 864e5;
  // No chart to show: the table stands alone.
  function noBoard(box) { box.classList.add('is-off'); box.closest('section').removeAttribute('data-view'); }
  function pick(sel) { return document.querySelector(sel); }
  function monthOf(points, days) {
    var c = BOARD && points && points.length > 1 ? BOARD.cut(points, points[points.length - 1].t, days) : null;
    return c ? c.change : NaN;
  }
  // One dollar's worth of a currency on a day: the last rate saved in the four days before it.
  function perDollar(h, ccy) {
    var days = (h && h.days || []).map(BOARD.time), vals = h && h.rates && h.rates[ccy] || [];
    if (ccy === 'USD') return function () { return 1; };
    return function (t) {
      for (var i = days.length - 1; i >= 0; i--) if (days[i] <= t) { if (t - days[i] > 4 * DAYMS) return NaN; if (vals[i] > 0) return vals[i]; }
      return NaN;
    };
  }

  /* -- Tabs ---------------------------------------------------------------------------
     Four views of one page, each about one laptop screen. The address carries the open one
     (/markets/#currencies), so it can be shared. Without JavaScript all four are shown. */
  var opened = {}, onOpen = {};
  (function tabs() {
    var bar = pick('.mk-tabs');
    if (!bar) return;
    var list = [].slice.call(bar.querySelectorAll('[role="tab"]'));
    function open(id, focus) {
      list.forEach(function (b) {
        var on = b.getAttribute('aria-controls') === id;
        b.setAttribute('aria-selected', String(on)); b.tabIndex = on ? 0 : -1;
        document.getElementById(b.getAttribute('aria-controls')).hidden = !on;
        if (on && focus) b.focus();
      });
      if (!opened[id]) { opened[id] = true; (onOpen[id] || []).forEach(function (f) { f(); }); }
    }
    function named() { var id = location.hash.slice(1); return list.some(function (b) { return b.getAttribute('aria-controls') === id; }) ? id : 'stocks'; }
    bar.addEventListener('click', function (e) {
      var b = e.target.closest('[role="tab"]');
      if (!b) return;
      var id = b.getAttribute('aria-controls');
      open(id);
      try { history.replaceState(null, '', location.pathname + location.search + (id === 'stocks' ? '' : '#' + id)); } catch (x) {}
    });
    bar.addEventListener('keydown', function (e) {
      var i = list.indexOf(document.activeElement), to = e.key === 'ArrowRight' ? i + 1 : e.key === 'ArrowLeft' ? i - 1 : e.key === 'Home' ? 0 : e.key === 'End' ? list.length - 1 : -2;
      if (i < 0 || to === -2) return;
      e.preventDefault();
      list[(to + list.length) % list.length].click(); open(list[(to + list.length) % list.length].getAttribute('aria-controls'), true);
    });
    window.addEventListener('hashchange', function () { open(named()); });
    // Opened once everything below has said what it does on opening.
    setTimeout(function () { open(named()); }, 0);
  }());
  function whenOpen(id, f) { if (opened[id]) f(); else (onOpen[id] = onOpen[id] || []).push(f); }

  /* -- One country (owner, 26 Dec 2026) -------------------------------------------------
     The box the Week ahead page has. It narrows every table to the country's own exchange,
     shares and currency, and puts it on the charts. The address carries the choice
     (/markets/?country=ke), so it can be shared or saved. */
  var chosen = '', paints = [], boards = [];
  function shown(x) { return !chosen || x.cs.indexOf(chosen) >= 0; }
  function onChart(b) {
    if (!chosen) return b.board.reset();
    if (b.of[chosen]) b.board.pick(b.of[chosen]);
    b.board.note(b.of[chosen] || !b.none ? '' : b.none(NAMES[chosen]));
  }
  function chart() { boards.forEach(function (b) { if (!chosen) b.board.note(''); onChart(b); }); }
  (function countryPicker() {
    var box = document.getElementById('mk-where'), sel = document.getElementById('mk-cc');
    if (!box || !sel) return;
    Object.keys(NAMES).sort(function (a, b) { return collator.compare(NAMES[a], NAMES[b]); }).forEach(function (cc) {
      var o = document.createElement('option');
      o.value = cc; o.textContent = NAMES[cc];
      sel.appendChild(o);
    });
    var asked = (/[?&]country=([a-z]{2})(?:&|$)/i.exec(location.search) || [])[1];
    asked = asked ? asked.toLowerCase() : '';
    if (Object.prototype.hasOwnProperty.call(NAMES, asked)) { chosen = asked; sel.value = asked; }
    document.body.classList.toggle('mk-one', !!chosen);
    box.hidden = false;
    sel.addEventListener('change', function () {
      chosen = sel.value;
      document.body.classList.toggle('mk-one', !!chosen);
      paints.forEach(function (paint) { paint(); });
      chart();
      var rest = location.search.replace(/^\?/, '').split('&').filter(function (p) { return p && !/^country=/i.test(p); });
      if (chosen) rest.push('country=' + chosen);
      try { history.replaceState(null, '', location.pathname + (rest.length ? '?' + rest.join('&') : '') + location.hash); } catch (e) {}
    });
  }());

  /* -- Sortable tables ----------------------------------------------------------------
     On a phone a table shows its name, its figure and one move: the column in data-move,
     picked with the buttons above it. A wider screen shows every column. */
  function sortable(table, rows, render, initialKey, initialDir, opt) {
    opt = opt || {};
    var state = { key: initialKey, dir: initialDir }, cols = table.querySelectorAll('thead th').length;
    function paint() {
      var key = state.key, dir = state.dir === 'ascending' ? 1 : -1;
      var sorted = rows.filter(shown).filter(opt.keep || function () { return true; }).sort(function (a, b) {
        var x = a.sort[key], y = b.sort[key];
        var xm = x === null || x === undefined || (typeof x === 'number' && !isFinite(x));
        var ym = y === null || y === undefined || (typeof y === 'number' && !isFinite(y));
        if (xm || ym) return xm && ym ? collator.compare(a.sort.name, b.sort.name) : xm ? 1 : -1;   // missing last
        var c = typeof x === 'string' ? collator.compare(x, y) : x - y;
        return c * dir || collator.compare(a.sort.name, b.sort.name);
      });
      var n = opt.limit ? opt.limit(sorted.length) : sorted.length;
      table.querySelector('tbody').innerHTML = sorted.slice(0, n).map(render).join('') ||
        '<tr><td colspan="' + cols + '" class="mk-loading">' + esc(opt.none ? opt.none(NAMES[chosen] || '') : '') + '</td></tr>';
      table.querySelectorAll('th').forEach(function (th) {
        var b = th.querySelector('button');
        if (b) th.setAttribute('aria-sort', b.dataset.sort === state.key ? state.dir : 'none');
      });
    }
    table.querySelector('thead').addEventListener('click', function (e) {
      var b = e.target.closest('button[data-sort]');
      if (!b) return;
      var k = b.dataset.sort;
      if (state.key === k) state.dir = state.dir === 'ascending' ? 'descending' : 'ascending';
      else { state.key = k; state.dir = k === 'name' ? 'ascending' : 'descending'; }
      paint();
    });
    var seg = table.closest('section').querySelector('.mk-period');
    if (seg) seg.addEventListener('click', function (e) {
      var b = e.target.closest('button[data-move]');
      if (!b) return;
      seg.querySelectorAll('button').forEach(function (x) { x.setAttribute('aria-pressed', String(x === b)); });
      table.dataset.move = b.dataset.move;
      if (state.key !== 'name' && state.key !== 'level') { state.key = b.dataset.move; paint(); }
    });
    paint();
    paints.push(paint);
    return paint;
  }
  function move(key, v, digits, title) {
    return '<td class="num mk-move" data-col="' + key + '"' + (title ? ' title="' + esc(title) + '"' : '') + '>' +
      (isFinite(v) ? '<span class="mk-val' + tone(v) + '">' + esc(signed(v, digits)) + '</span>' : '<span class="mk-none" aria-label="No figure">\u2013</span>') + '</td>';
  }

  var KEEP = KIT ? KIT.load('/') : Promise.resolve(null);                        // saved exchange rates
  var CLOSES = fetch('/data/indices-history.json', { cache: 'no-cache' }).then(function (r) { return r.ok ? r.json() : null; }).catch(function () { return null; });
  var SHORT = { cf: 'Central Africa', cg: 'Congo Republic', st: 'S\u00e3o Tom\u00e9', gq: 'Eq. Guinea' };

  /* -- Stock markets ------------------------------------------------------------------- */
  (function indices() {
    var table = document.getElementById('mk-idx');
    var data = window.ASJ_INDICES && window.ASJ_INDICES.indices;
    if (!table) return;
    if (!data) { table.querySelector('tbody').innerHTML = '<tr><td colspan="8" class="mk-loading">Market data is unavailable right now. Please try again shortly.</td></tr>'; noBoard(pick('#mk-board-idx')); return; }
    function num(v, cap) { return typeof v === 'number' && isFinite(v) && Math.abs(v) <= cap ? v : NaN; }
    var rows = Object.keys(data).map(function (k) { return data[k]; })
      .filter(function (r) { return r && isFinite(r.level) && r.level > 0; })
      .map(function (r) {
        var cs = Array.isArray(r.countries) ? r.countries : [];
        return { r: r, cs: cs, points: null, stale: ageDays(r.date) > 7,
          sort: { name: r.name || r.label || r.code, level: r.level, day: num(r.changePct, 50), week: num(r.weekPct, 30), month: NaN, usd: NaN, ytd: num(r.ytdPct, 300) } };
      });
    var stale = rows.filter(function (x) { return x.stale; }).length;
    function render(x) {
      var r = x.r, s = x.sort, where = x.cs.length === 1
        ? '<a href="/#/' + x.cs[0] + '/investors">' + esc(NAMES[x.cs[0]] || x.cs[0]) + '</a>'
        : esc(countriesText(x.cs));
      return '<tr' + (x.stale ? ' class="is-stale"' : '') + '>' +
        '<th scope="row"><span class="mk-name">' + esc(r.name || r.label) + '</span><span class="mk-sub' + (x.cs.length > 3 && !chosen ? ' mk-many' : '') + '">' + where + '</span></th>' +
        '<td class="num"><span class="mk-val">' + esc(Number(r.level).toLocaleString('en-US', { maximumFractionDigits: 2, minimumFractionDigits: 2 })) + '</span>' +
          '<span class="mk-sub">' + (x.stale ? 'Our latest: ' : '') + esc(day(r.date)) + '</span></td>' +
        move('day', s.day) + move('week', s.week) + move('month', s.month) + move('usd', s.usd) + move('ytd', s.ytd) +
        '<td class="num mk-trend"><span class="mk-spark">' + (x.points && KIT ? KIT.spark(x.points, 84, 24) : '') + '</span></td></tr>';
    }
    var repaint = sortable(table, rows, render, 'name', 'ascending', { none: function (name) { return 'We have no share index for ' + name + '. Its currency is under Currencies.'; } });

    Promise.all([CLOSES, KEEP]).then(function (got) {
      var h = got[0], fx = got[1], box = pick('#mk-board-idx');
      if (!h || !h.levels || !BOARD) { noBoard(box); return; }
      var items = [];
      rows.forEach(function (x) {
        var pts = (Array.isArray(h.levels[x.r.code]) ? h.levels[x.r.code] : [])
          .filter(function (p) { return Array.isArray(p) && isFinite(p[1]) && p[1] > 0 && String(p[0]) <= String(x.r.date); })
          .map(function (p) { return { d: String(p[0]), t: BOARD.time(p[0]), v: Number(p[1]) }; });
        if (pts.length < 5) return;
        var per = perDollar(fx, CURRENCY[x.cs[0]]);
        var usd = pts.map(function (p) { return { t: p.t, v: p.v / per(p.t) }; }).filter(function (p) { return isFinite(p.v); });
        x.points = pts.slice(-60);
        var week = monthOf(pts, 7); if (isFinite(week)) x.sort.week = week;
        x.sort.month = monthOf(pts, 30); x.sort.usd = monthOf(usd, 30);
        items.push({ id: x.r.code, cs: x.cs, name: x.cs.length === 1 ? SHORT[x.cs[0]] || NAMES[x.cs[0]] : 'West Africa',
          title: (x.r.name || x.r.label) + (x.cs.length > 1 ? ', ' + countriesText(x.cs) : ''), points: { local: pts, usd: usd } });
      });
      repaint();
      if (items.length < 5) { noBoard(box); return; }
      whenOpen('stocks', function () {
        var board = BOARD.mount(box, { id: 'idx', items: items, picks: ['JSE', 'NGX', 'EGX', 'NSE'], what: 'Change in each stock market', noun: 'markets', hint: 'Every market at its latest close. Tap a heading to sort.',
          modeName: 'Count in', modes: [{ key: 'local', text: 'Local money', short: 'Local', say: 'in local money' }, { key: 'usd', text: 'US dollars', short: 'US $', say: 'in US dollars' }] });
        var of = {};
        items.forEach(function (i) { i.cs.forEach(function (c) { of[c] = i.id; }); });
        boards.push({ board: board, of: of, none: function (name) { return 'We have no share index for ' + name + '. These are the other markets.'; } });
        if (chosen) onChart(boards[boards.length - 1]);
      });
    });
    var src = document.getElementById('mk-idx-source');
    var fetched = window.ASJ_INDICES.fetchedAt ? day(window.ASJ_INDICES.fetchedAt) : '';
    if (src) src.textContent = rows.length + ' indices at their latest close. \u201cMonth in $\u201d counts the change in the currency too. A dash means we have no close for that date. Sources: ' + (window.ASJ_INDICES.source || 'the exchanges') + '.' + (fetched ? ' Updated ' + fetched + '.' : '') +
      (stale ? ' For ' + stale + (stale === 1 ? ' index' : ' indices') + ', the latest close we could get is more than a week old; its date is shown.' : '');
  }());

  /* -- Companies ------------------------------------------------------------------------
     data/markets.json keeps, for each exchange, the twelve shares that moved most at its
     latest close; eight countries share Abidjan's list, so it is read once. */
  (function companies() {
    var table = document.getElementById('mk-co');
    if (!table) return;
    var find = document.getElementById('mk-find'), side = pick('#companies .mk-side'), more = document.getElementById('mk-more'), FIRST = 15;
    var all = false, want = 'all', words = '';
    whenOpen('companies', function () {
      Promise.all([fetch('/data/markets.json', { cache: 'no-cache' }).then(function (r) { return r.ok ? r.json() : null; }).catch(function () { return null; }), KEEP]).then(function (got) {
        var m = got[0], byEx = {}, rows = [];
        if (!m) { table.querySelector('tbody').innerHTML = '<tr><td colspan="4" class="mk-loading">Share prices are unavailable right now. Please try again shortly.</td></tr>'; return; }
        Object.keys(m).forEach(function (cc) {
          var x = m[cc];
          if (!x || !Array.isArray(x.companies) || !NAMES[cc]) return;
          (byEx[x.exchange] = byEx[x.exchange] || { x: x, cs: [] }).cs.push(cc);
        });
        Object.keys(byEx).forEach(function (ex) {
          var e = byEx[ex], home = e.cs.indexOf('ci') >= 0 ? 'ci' : e.cs[0], ccy = CURRENCY[home], per = perDollar(got[1], ccy)(BOARD.time(e.x.asOf));
          e.x.companies.forEach(function (c) {
            var price = Number(c.cap), chg = Number(c.change);
            if (!(price > 0) || !isFinite(chg)) return;
            rows.push({ c: c, ex: ex, cs: e.cs, ccy: ccy, asOf: e.x.asOf, text: (c.name + ' ' + c.t + ' ' + ex + ' ' + e.cs.map(function (k) { return NAMES[k]; }).join(' ')).toLowerCase(),
              where: e.cs.length > 1 ? 'West Africa' : NAMES[home], sort: { name: c.name, price: price / per, day: chg } });
          });
        });
        // "Rainbow Tourism Group Limited" ran to four lines on a phone; its ending says nothing.
        function shortName(n) { return String(n).replace(/[,\s]+(?:limited|ltd|plc)\.?$/i, '') || n; }
        function money(v) { return v >= 1000 ? Math.round(v).toLocaleString('en-US') : v >= 1 ? v.toFixed(2) : v.toPrecision(2); }
        var paint = sortable(table, rows, function (x) {
          return '<tr><th scope="row"><span class="mk-name">' + esc(shortName(x.c.name)) + '</span><span class="mk-sub">' + esc(x.c.t) + ', ' + (chosen && x.cs.length === 1 ? '' : esc(x.where) + ', ') + esc(day(x.asOf)).replace(' ', '&nbsp;') + '</span></th>' +
            '<td class="num"><span class="mk-val">' + esc(x.ccy + ' ' + money(Number(x.c.cap))) + '</span></td>' +
            '<td class="num mk-usd"><span class="mk-val mk-soft">' + (isFinite(x.sort.price) ? '$' + esc(money(x.sort.price)) : '\u2013') + '</span></td>' + move('day', x.sort.day) + '</tr>';
        }, 'day', 'descending', {
          keep: function (x) { return (want === 'all' || (want === 'up' ? x.sort.day > 0 : x.sort.day < 0)) && (!words || x.text.indexOf(words) >= 0); },
          limit: function (n) { var cutAt = all || n <= FIRST + 3 ? n : FIRST; more.hidden = cutAt === n; more.textContent = 'Show all ' + n; return cutAt; },
          none: function (name) { return words ? 'No share here matches \u201c' + find.value.trim() + '\u201d. We list the twelve that moved most on each exchange.' : name ? 'We have no share prices for ' + name + '.' : 'No shares in this list today.'; }
        });
        more.addEventListener('click', function () { all = true; paint(); });
        find.addEventListener('input', function () { words = find.value.trim().toLowerCase(); paint(); });
        side.addEventListener('click', function (e) {
          var b = e.target.closest('button'); if (!b) return;
          want = b.dataset.side; side.querySelectorAll('button').forEach(function (o) { o.setAttribute('aria-pressed', String(o === b)); });
          var th = table.querySelector('button[data-sort="day"]'), dir = th.closest('th').getAttribute('aria-sort');
          if (want === 'down' && dir !== 'ascending' || want !== 'down' && dir !== 'descending') { th.click(); if (th.closest('th').getAttribute('aria-sort') !== (want === 'down' ? 'ascending' : 'descending')) th.click(); }
          paint();
        });
        var src = document.getElementById('mk-co-source');
        src.textContent = 'The twelve shares that moved most on each of ' + Object.keys(byEx).length + ' exchanges, at the date beside each. Prices from the exchanges and afx.kwayisi.org; dollars at that day\u2019s reference rate.';
      });
    });
  }());

  /* -- Currencies ---------------------------------------------------------------------- */
  (function currencies() {
    var table = document.getElementById('mk-fx');
    if (!table) return;
    var byCcy = {};
    Object.keys(CURRENCY).forEach(function (cc) { (byCcy[CURRENCY[cc]] = byCcy[CURRENCY[cc]] || []).push(cc); });
    var box = pick('#mk-board-fx');
    // What a unit of this currency is worth, in dollars, euros or pounds: up is stronger.
    function worth(h, ccy, base) {
      var a = KIT.series(h, ccy), per = perDollar(h, base);
      return a.map(function (p) { var t = BOARD.time(p.d); return { d: p.d, t: t, v: per(t) / p.v }; }).filter(function (p) { return isFinite(p.v); });
    }
    function build(h, live) {
      var rows = Object.keys(byCcy).map(function (ccy) {
        var pts = h && KIT && BOARD ? worth(h, ccy, 'USD') : [], last = pts[pts.length - 1];
        var rate = last ? 1 / last.v : live && live.rates ? live.rates[ccy] : NaN;
        var wild = pts.length > 4 && KIT.unsteady(pts);
        return { ccy: ccy, cs: byCcy[ccy], points: pts, wild: wild, sort: { name: CCY_NAME[ccy] || ccy, level: rate, week: wild ? NaN : monthOf(pts, 7), month: wild ? NaN : monthOf(pts, 30), all: pts.length > 4 && !wild ? (last.v / pts[0].v - 1) * 100 : NaN } };
      });
      var first = rows.map(function (x) { return x.points.length ? x.points[0].d : ''; }).filter(Boolean).sort()[0];
      table.querySelectorAll('[data-since]').forEach(function (e) { if (first) e.textContent = 'Since ' + day(first); });
      sortable(table, rows, function (x) {
        var where = x.cs.length === 1 ? '<a href="/#/' + x.cs[0] + '/diaspora">' + esc(NAMES[x.cs[0]]) + '</a>' : esc(countriesText(x.cs));
        return '<tr><th scope="row"><span class="mk-name">' + esc(CCY_NAME[x.ccy] || x.ccy) + ' <span class="mk-code">' + esc(x.ccy) + '</span></span><span class="mk-sub' + (x.cs.length > 3 && !chosen ? ' mk-many' : '') + '">' + where + '</span></th>' +
          '<td class="num"><span class="mk-val">' + (isFinite(x.sort.level) ? esc(KIT ? KIT.fmt(x.sort.level) : x.sort.level) : '<span class="mk-none">No rate</span>') + '</span></td>' +
          move('week', x.sort.week, 1) + move('month', x.sort.month, 1) + move('all', x.sort.all, 1) +
          '<td class="num mk-trend"><span class="mk-spark">' + (KIT ? KIT.spark(x.points, 84, 24) : '') + '</span></td></tr>';
      }, 'name', 'ascending');
      var jumpy = rows.filter(function (x) { return x.wild; }).map(function (x) { return CCY_NAME[x.ccy]; });
      var asOf = rows.map(function (x) { return x.points.length ? x.points[x.points.length - 1].d : ''; }).filter(Boolean).sort().pop();
      document.getElementById('mk-fx-source').innerHTML = rows.length + ' currencies across the 55 countries. The changes are in what the currency is worth in dollars: a minus means it buys fewer. ' + (jumpy.length ? 'In our source the ' + jumpy.join(' and the ') + ' jumps between levels from day to day, so no change is shown for it. ' : '') + '<a href="/rates/">Every currency, with its history and common amounts</a>. Reference rates: <a href="https://www.exchangerate-api.com" target="_blank" rel="noopener noreferrer">ExchangeRate-API</a>' +
        (asOf ? ', ' + esc(KIT.dayLabel(asOf)) : live && live.time_last_update_utc ? ', ' + esc(day(new Date(live.time_last_update_utc).toISOString())) : '') + '.';
      if (!asOf || !BOARD) { noBoard(box); return; }
      whenOpen('currencies', function () {
        var bases = [['USD', 'US dollar', '$'], ['EUR', 'Euro', '\u20ac'], ['GBP', 'Pound', '\u00a3']].filter(function (b) { return b[0] === 'USD' || KIT.series(h, b[0]).length > 5; });
        var items = rows.filter(function (x) { return x.points.length > 4 && !x.wild; }).map(function (x) {
          var p = {}; bases.forEach(function (b) { p[b[0]] = worth(h, x.ccy, b[0]); });
          return { id: x.ccy, name: x.ccy === 'XOF' ? 'CFA franc (West)' : x.ccy === 'XAF' ? 'CFA franc (Central)' : x.cs.length === 1 ? SHORT[x.cs[0]] || NAMES[x.cs[0]] : NAMES[x.cs.indexOf('ma') >= 0 ? 'ma' : x.cs[0]], tag: x.ccy === 'XOF' ? 'CFA (West)' : x.ccy === 'XAF' ? 'CFA (Central)' : '', title: CCY_NAME[x.ccy], points: p };
        });
        var board = BOARD.mount(box, { id: 'fx', items: items, ends: 6, picks: ['ZAR', 'NGN', 'EGP', 'KES'], what: 'Change in what each currency is worth', noun: 'currencies', hint: 'Every currency against the dollar. Tap a heading to sort.', modeName: 'Against',
          modes: bases.map(function (b) { return { key: b[0], text: b[1], short: b[2], say: 'against the ' + (b[0] === 'USD' ? 'US dollar' : b[1].toLowerCase()) }; }) });
        boards.push({ board: board, of: CURRENCY }); if (chosen) board.pick(CURRENCY[chosen]);
      });
    }

    /* The converter: at once from the rates the desk saved (African currencies), then every
       other currency when the live rates arrive. Beside it, the two chosen over time. */
    var fx = null, cv = null, past = null, drawn = '';
    function pair() {
      var el = pick('#mk-pair'), codes = document.querySelectorAll('#mk-convert .fxc-code');
      if (!el || codes.length < 2 || !past || !BOARD || !el.clientWidth) return;
      var a = codes[0].textContent, b = codes[1].textContent, key = a + b + el.clientWidth;
      if (key === drawn) return;
      drawn = key;
      function has(c) { return c === 'USD' || KIT.series(past, c).length > 4; }
      var pa = perDollar(past, a), pb = perDollar(past, b), pts = has(a) && has(b) ? past.days.map(function (d) { var t = BOARD.time(d); return { t: t, v: pb(t) / pa(t) }; }).filter(function (p) { return isFinite(p.v); }) : [];
      // One unit of the smaller currency is a string of zeros, so the bigger one is priced.
      if (pts.length && pts[pts.length - 1].v < 1) { pts = pts.map(function (p) { return { t: p.t, v: 1 / p.v }; }); var s = a; a = b; b = s; }
      BOARD.line(el, pts, { title: 'What 1 ' + a + ' buys in ' + b, fmt: function (v) { return KIT.fmt(v); }, say: function (v) { return KIT.fmt(v) + ' ' + b; },
        none: 'We save the history of African currencies, the euro and the pound against the dollar, so there is no chart for this pair.' });
    }
    function sane(rates) {
      // The live feed has given Zimbabwe's gold as 2 to the dollar when it was 26. A live rate
      // far from the one we saved is a slip in the feed until the desk's own check accepts it.
      var good = past ? saved(past) : {}, out = {};
      Object.keys(rates).forEach(function (c) { var r = good[c] > 0 ? rates[c] / good[c] : 1; out[c] = r > 1.5 || r < 0.67 ? good[c] : rates[c]; });
      return out;
    }
    function converter(rates) {
      if (!window.ASJ_CONVERTER || !rates || !(rates.KES > 0)) return;
      fx = rates;
      if (cv) { cv.update(); pair(); return; }
      var el = document.getElementById('mk-convert');
      cv = window.ASJ_CONVERTER.mount(el, { rates: function () { return fx; }, names: NAMES, lang: 'en' });
      ['change', 'click'].forEach(function (e) { el.addEventListener(e, function () { setTimeout(pair, 0); }); });
      whenOpen('convert', function () { pair(); });
      window.addEventListener('resize', pair);
    }
    function saved(h) {
      var out = {};
      Object.keys(h.rates || {}).forEach(function (c) { var s = KIT.series(h, c); if (s.length) out[c] = s[s.length - 1].v; });
      return out;
    }
    function liveRates() {
      return fetch('https://open.er-api.com/v6/latest/USD', { cache: 'no-store' })
        .then(function (r) { return r.ok ? r.json() : null; }).catch(function () { return null; });
    }
    KEEP.then(function (h) {
      past = h;
      var newest = h && Array.isArray(h.days) && h.days.length ? h.days[h.days.length - 1] : '';
      if (newest) converter(saved(h));
      var fresh = newest && ageDays(newest) < 4;
      if (fresh) build(h, null);
      liveRates().then(function (live) {
        if (live && live.rates) { live.rates = sane(live.rates); converter(live.rates); }
        if (!cv) document.getElementById('mk-convert').innerHTML = '<p class="mk-note">Exchange rates are unavailable right now. Please try again shortly.</p>';
        if (fresh) return;
        if (!live && !h) { table.querySelector('tbody').innerHTML = '<tr><td colspan="6" class="mk-loading">Exchange rates are unavailable right now. Please try again shortly.</td></tr>'; noBoard(box); return; }
        build(live ? null : h, live);
      });
    });
  }());
}());
