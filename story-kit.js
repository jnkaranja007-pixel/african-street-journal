/* Story kit: what a story carries besides its words.
   - a locator map of where it happened (no photographs, nobody's to license),
   - the story's own big number when it has one,
   - one figure from Signals that the story is about (the sugar price under a sugar story),
   - and, on the static story pages, the way further into the paper: follow the country,
     three of its figures, earlier stories on the same subject, today's edition.
   One file for both places. The app calls mountVisual() from its reader; a static story
   page gets it from share.js, which every page ever published already loads, so pages
   written months ago pick this up without being rebuilt. Everything here is an
   enhancement: any failure leaves the page exactly as it was. */
(function () {
  'use strict';
  // A translated story's page sets ASJ_STORY_KIT to keep the kit's English off it, and since
  // 27 Dec 2026 ASJ_LISTEN ({ key, words }) to have Listen all the same.
  if (window.ASJ_STORY_KIT && !window.ASJ_LISTEN) return;

  var script = document.currentScript;
  var BASE = '/';
  try { BASE = new URL('.', script && script.src ? script.src : location.href).href; } catch (e) {}
  var VER = ((script && /[?&]v=([\w.-]+)/.exec(script.src || '')) || [])[1] || window.ASJ_ASSET_VERSION || '';
  var Q = VER ? '?v=' + VER : '';

  var CUR = {
    dz:'DZD', ao:'AOA', bj:'XOF', bw:'BWP', bf:'XOF', bi:'BIF', cv:'CVE', cm:'XAF', cf:'XAF', td:'XAF',
    km:'KMF', cd:'CDF', cg:'XAF', ci:'XOF', dj:'DJF', eg:'EGP', gq:'XAF', er:'ERN', sz:'SZL', et:'ETB',
    ga:'XAF', gm:'GMD', gh:'GHS', gn:'GNF', gw:'XOF', ke:'KES', ls:'LSL', lr:'LRD', ly:'LYD', mg:'MGA',
    mw:'MWK', ml:'XOF', mr:'MRU', mu:'MUR', ma:'MAD', mz:'MZN', na:'NAD', ne:'XOF', ng:'NGN', rw:'RWF',
    st:'STN', sn:'XOF', sc:'SCR', sl:'SLE', so:'SOS', za:'ZAR', ss:'SSP', sd:'SDG', tz:'TZS', tg:'XOF',
    tn:'TND', ug:'UGX', zm:'ZMW', zw:'ZWG', eh:'MAD'
  };
  var KNOWN_CODES = { USD: 1, EUR: 1, GBP: 1 };
  Object.keys(CUR).forEach(function (cc) { KNOWN_CODES[CUR[cc]] = 1; });

  // The Signals figures a story can point at: label, the line under it, how to print it,
  // and which Signals tab holds it.
  var FACTS = {
    growth:         { label: 'GDP growth',             sub: 'real, annual',       fmt: 'signedPct', tab: 'investors' },
    inflation:      { label: 'Inflation',              sub: 'consumer prices',    fmt: 'pct',       tab: 'investors' },
    fdi:            { label: 'Foreign investment',     sub: 'net inflows a year', fmt: 'usd',       tab: 'investors' },
    exports:        { label: 'Exports',                sub: 'share of GDP',       fmt: 'pct',       tab: 'investors' },
    unemployment:   { label: 'Unemployment',           sub: 'of labour force',    fmt: 'pct',       tab: 'investors' },
    extDebt:        { label: 'External debt',          sub: 'of national income', fmt: 'pct',       tab: 'investors' },
    agShare:        { label: 'Farming in the economy', sub: 'share of GDP',       fmt: 'pct',       tab: 'farmers' },
    undernourished: { label: 'Undernourishment',       sub: 'of population',      fmt: 'pct',       tab: 'farmers' },
    remitUsd:       { label: 'Remittances received',   sub: 'a year',             fmt: 'usd',       tab: 'diaspora' },
    internet:       { label: 'Internet users',         sub: 'of population',      fmt: 'pct',       tab: 'diaspora' },
    electricity:    { label: 'Electricity access',     sub: 'of population',      fmt: 'pct',       tab: 'diaspora' }
  };
  var LIMITS = { internet: [0, 100], electricity: [0, 100], undernourished: [0, 100], agShare: [0, 100], unemployment: [0, 100], exports: [0, 400] };

  // What a headline has to say for a figure to belong under it. First match wins, so the
  // specific (a named food, the currency) sits above the general (the economy).
  var FOODS = [
    [/\bsugar\b/i, /sugar/i],
    [/\b(maize|corn|unga|ugali|mealie)\b/i, /maize/i],
    [/\brice\b/i, /rice/i],
    [/\b(wheat|bread|flour)\b/i, /wheat|bread/i],
    [/\bbeans?\b/i, /bean/i, /\b(coffee|cocoa|cacao|soya?|soybeans?|vanilla|castor)\b/i],
    [/\b(cooking|vegetable|palm|edible) oil\b/i, /oil/i],
    [/\b(cassava|gari|garri)\b/i, /cassava|gari/i],
    [/\bsorghum\b/i, /sorghum/i],
    [/\bmillet\b/i, /millet/i],
    [/\bpotato(es)?\b/i, /potato/i],
    [/\b(beef|meat)\b/i, /meat|beef/i],
    [/\bfish\b/i, /fish/i],
    [/\bmilk\b/i, /milk/i],
    [/\beggs?\b/i, /egg/i],
    [/\bonions?\b/i, /onion/i],
    [/\btomato(es)?\b/i, /tomato/i],
    [/\byams?\b/i, /yam/i],
    [/\bteff\b/i, /teff/i],
    [/\b(petrol|diesel|fuel prices?|pump prices?)\b/i, /fuel|petrol|diesel/i]
  ];
  var RULES = [
    { re: /\b(food prices?|cost of food|hunger|famine|food (in)?security|food aid|staple foods?|malnutrition)\b/i, kind: 'food' },
    { re: /\b(currency|exchange rate|forex|foreign exchange|devalu\w*|depreciat\w*|against the dollar|to the dollar|dollar shortage|naira|cedi|shilling|rand|birr|kwacha|dinar|dirham|metical|kwanza|leone|dalasi|ouguiya|pula|loti|lilangeni|ariary|nakfa|rupee|escudo|dobra|cfa franc|egyptian pound|sudanese pound)\b/i, kind: 'fx' },
    { re: /\b(inflation|cost of living|consumer prices?|price (rises?|increases?|hikes?))\b/i, key: 'inflation' },
    { re: /\b(stock (market|exchange)|stocks|shares|bourse|securities exchange|ipo|listing|all[- ]share|equities)\b/i, kind: 'index' },
    { re: /\b(debt|eurobond|imf|bailout|borrow\w*|creditors?|restructur\w*|sovereign bond)\b/i, key: 'extDebt' },
    { re: /\b(unemploy\w*|jobless\w*|job (losses|cuts)|layoffs?|retrench\w*)\b/i, key: 'unemployment' },
    { re: /\b(remittances?|diaspora)\b/i, key: 'remitUsd' },
    { re: /\b(fdi|foreign (direct )?invest\w*|investors?)\b/i, key: 'fdi' },
    { re: /\b(exports?|trade (deal|deficit|surplus|balance))\b/i, key: 'exports' },
    { re: /\b(electricity|power (cuts?|outages?|plants?|grid|supply|station|tariffs?|rationing)|blackouts?|load[- ]?shedding|megawatts?|\d\s?mw|national grid)\b/i, key: 'electricity' },
    { re: /\b(internet|broadband|mobile data|telecoms?|fibre|5g|4g|connectivity|data centres?)\b/i, key: 'internet' },
    { re: /\b(farm\w*|agricultur\w*|crops?|harvests?|fertili[sz]ers?)\b/i, key: 'agShare' },
    { re: /\b(gdp|economy|economic growth|recession|budget)\b/i, key: 'growth' }
  ];
  var TOPIC_RULES = [
    [/agricultur|farm|food/i, { kind: 'food' }],
    [/energy|power/i, { key: 'electricity' }],
    [/tech|telecom/i, { key: 'internet' }],
    [/econom|business|market|financ/i, { key: 'inflation' }]
  ];

  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }

  var scripts = {}, jsons = {};
  function loadScript(url) {
    if (!scripts[url]) {
      scripts[url] = new Promise(function (resolve, reject) {
        var s = document.createElement('script');
        s.src = url; s.async = true;
        s.onload = function () { resolve(); };
        s.onerror = function () { delete scripts[url]; reject(new Error('load ' + url)); };
        document.head.appendChild(s);
      });
    }
    return scripts[url];
  }
  function getJson(url) {
    if (!jsons[url]) {
      jsons[url] = fetch(url).then(function (r) { if (!r.ok) throw new Error(String(r.status)); return r.json(); });
      jsons[url].catch(function () { delete jsons[url]; });
    }
    return jsons[url];
  }
  function facts(cc) {
    var f = window.ASJ_COUNTRY_FACTS;
    return (f && f.countries && f.countries[cc]) || null;
  }
  // The headline figures (one file for the continent), then this country's detail: its
  // towns, and the food prices WFP records there.
  function ensureFacts(cc) {
    var first = window.ASJ_COUNTRY_FACTS ? Promise.resolve() : loadScript(BASE + 'data/country-facts.js' + Q);
    return first.then(function () {
      var f = facts(cc);
      if (!f || f.cities || f.ports || f.food) return f;
      return loadScript(BASE + 'data/facts/' + cc + '.js' + Q).then(function () { return facts(cc); });
    }).catch(function () { return facts(cc); });
  }
  function locator() { return getJson(BASE + 'data/locator.json' + Q).catch(function () { return null; }); }

  var FX_KEY = 'african-street-journal:fx-usd:v1';
  function fxRates() {
    if (window.__FX) return Promise.resolve({ rates: window.__FX, at: window.__FX_AT || '' });
    var cached = null;
    try { cached = JSON.parse(localStorage.getItem(FX_KEY) || 'null'); } catch (e) {}
    var age = cached && Date.parse(cached.savedAt || '');
    if (cached && cached.rates && isFinite(age) && Date.now() - age < 24 * 3600 * 1000) {
      return Promise.resolve({ rates: cached.rates, at: cached.updatedAt || '' });
    }
    return fetch('https://open.er-api.com/v6/latest/USD', { cache: 'no-store' })
      .then(function (r) { return r.ok ? r.json() : null; })
      .then(function (d) {
        if (!d || !d.rates) return cached && cached.rates ? { rates: cached.rates, at: cached.updatedAt || '' } : null;
        var at = d.time_last_update_utc || new Date().toISOString();
        try { localStorage.setItem(FX_KEY, JSON.stringify({ rates: d.rates, updatedAt: at, savedAt: new Date().toISOString() })); } catch (e) {}
        return { rates: d.rates, at: at };
      })
      .catch(function () { return cached && cached.rates ? { rates: cached.rates, at: cached.updatedAt || '' } : null; });
  }

  function fmtFact(fmt, v) {
    if (!isFinite(v)) return '';
    if (fmt === 'usd') {
      var a = Math.abs(v), sign = v < 0 ? '-' : '';
      if (a >= 1e9) return sign + '$' + (a / 1e9).toFixed(a >= 1e10 ? 0 : 1) + 'B';
      if (a >= 1e6) return sign + '$' + (a / 1e6).toFixed(a >= 1e8 ? 0 : 1) + 'M';
      return sign + '$' + Math.round(a).toLocaleString('en-US');
    }
    var pct = (Math.abs(v) >= 10 ? Math.round(v) : Math.round(v * 10) / 10) + '%';
    return fmt === 'signedPct' && v > 0 ? '+' + pct : pct;
  }
  function fmtRate(rate) {
    if (rate >= 1000) return Math.round(rate).toLocaleString('en-US');
    if (rate >= 10) return rate.toFixed(2);
    return rate.toFixed(3);
  }
  function fmtNum(v) { return Number(v).toLocaleString('en-US', { maximumFractionDigits: v >= 100 ? 0 : 2 }); }
  function monthLabel(ym) {
    var p = String(ym || '').split('-').map(Number);
    if (!p[0] || !p[1]) return '';
    return ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][p[1] - 1] + ' ' + p[0];
  }
  function dayLabel(iso) {
    var d = new Date(iso || '');
    if (isNaN(d)) return '';
    return d.getUTCDate() + ' ' + ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][d.getUTCMonth()];
  }
  // A World Bank figure worth printing: present, physically possible, and not from
  // another decade (the dossier draws the same line at seven years). Growth, inflation and
  // unemployment move every year, so for those three the line is three years (15 Dec 2026:
  // Zimbabwe's story pages showed "Inflation 105%, 2022").
  var FAST = { growth: 3, inflation: 3, unemployment: 3 };
  function wbFact(f, key) {
    var e = f && f.wb && f.wb[key];
    if (!e || !isFinite(e.v)) return null;
    var lim = LIMITS[key];
    if (lim && (e.v < lim[0] || e.v > lim[1])) return null;
    if (e.y && e.y < new Date().getFullYear() - (FAST[key] || 7)) return null;
    return e;
  }

  /* ── The figure from Signals ── */
  function pickSignal(text, topic) {
    text = String(text || '');
    // A third pattern is what rules the word out: "beans" in a coffee story are not the
    // haricot beans the market price is for.
    for (var i = 0; i < FOODS.length; i++) {
      if (FOODS[i][0].test(text) && !(FOODS[i][2] && FOODS[i][2].test(text))) return { kind: 'food', item: FOODS[i][1] };
    }
    for (var j = 0; j < RULES.length; j++) if (RULES[j].re.test(text)) return { kind: RULES[j].kind || 'wb', key: RULES[j].key };
    for (var k = 0; k < TOPIC_RULES.length; k++) {
      if (TOPIC_RULES[k][0].test(String(topic || ''))) {
        var t = TOPIC_RULES[k][1];
        return { kind: t.kind || 'wb', key: t.key, soft: true };
      }
    }
    return null;
  }
  function foodSignal(f, want) {
    var food = f && f.food;
    var items = (food && food.items) || [];
    var raw = null;
    if (want.item) raw = items.filter(function (it) { return want.item.test(it.commodity || ''); })[0];
    else raw = items.filter(function (it) { return isFinite(it.yearAgo) && it.yearAgo > 0; })[0] || items[0];
    if (!raw || !isFinite(raw.price)) return null;
    // Sierra Leone redenominated in 2022; WFP still records old leones.
    var it = raw.currency === 'SLL'
      ? { commodity: raw.commodity, unit: raw.unit, currency: 'SLE', price: raw.price / 1000, yearAgo: isFinite(raw.yearAgo) ? raw.yearAgo / 1000 : raw.yearAgo }
      : raw;
    var change = isFinite(it.yearAgo) && it.yearAgo > 0 ? ((it.price - it.yearAgo) / it.yearAgo) * 100 : null;
    if (change !== null && (change > 300 || change < -75)) change = null;
    var market = String(food.market || '').replace(/\bDaadab\b/g, 'Dadaab').replace(/^IFO\b/, 'Ifo');
    var sub = 'per ' + it.unit + (market ? ' at ' + market + (food.camp ? ' refugee camp' : ' market') : '') +
      (monthLabel(food.date) ? ', ' + monthLabel(food.date) : '');
    if (change !== null) sub += ' · ' + (change > 0 ? '+' : '') + Math.round(change) + '% on a year';
    return { label: it.commodity, value: it.currency + ' ' + fmtNum(it.price), sub: sub, source: 'World Food Programme', tab: 'farmers' };
  }
  function resolveSignal(want, cc) {
    if (!want) return Promise.resolve(null);
    return ensureFacts(cc).then(function (f) {
      if (want.kind === 'food') {
        var fs = foodSignal(f, want);
        if (fs || want.item) return fs;
        want = { kind: 'wb', key: 'undernourished' };
      }
      if (want.kind === 'fx') {
        var code = CUR[cc];
        if (!code) return null;
        return fxRates().then(function (fx) {
          var rate = fx && fx.rates && fx.rates[code];
          if (!isFinite(rate) || rate <= 0) return null;
          return { label: 'Exchange rate', value: fmtRate(rate) + ' ' + code, sub: 'to one US dollar' + (dayLabel(fx.at) ? ', ' + dayLabel(fx.at) : ''), source: 'open.er-api.com', tab: 'diaspora' };
        });
      }
      if (want.kind === 'index') {
        var ready = window.ASJ_INDICES ? Promise.resolve() : loadScript(BASE + 'data/indices.js' + Q);
        return ready.then(function () {
          var all = (window.ASJ_INDICES && window.ASJ_INDICES.indices) || {};
          var hit = Object.keys(all).map(function (k) { return all[k]; })
            .filter(function (ix) { return ix && (ix.countries || []).indexOf(cc) >= 0 && isFinite(ix.level); })[0];
          if (!hit) return null;
          var ch = typeof hit.changePct === 'number' && isFinite(hit.changePct) ? (hit.changePct > 0 ? '+' : '') + (Math.round(hit.changePct * 100) / 100) + '% on the day' : '';
          return { label: hit.label || hit.name || 'Stock index', value: fmtNum(hit.level), sub: [hit.name, ch, dayLabel(hit.date)].filter(Boolean).join(' · '), source: '', tab: 'investors' };
        }).catch(function () { return null; });
      }
      var def = FACTS[want.key], e = wbFact(f, want.key);
      if (!def || !e) return null;
      return { label: def.label, value: fmtFact(def.fmt, e.v), sub: def.sub + (e.y ? ', ' + e.y : ''), source: 'World Bank', tab: def.tab };
    }).catch(function () { return null; });
  }

  /* ── The story's own number ── */
  var RE_MONEY = /(?:US\$|USD\s?|[A-Z]{1,3}\$|\$|€|£|₦|GH₵|₵|NLe\s?|Rs\s?(?=\d)|D(?=\d)|KSh\s?|Ksh\s?|TSh\s?|Tsh\s?|USh\s?|Ush\s?|Sh(?=\d)|FCFA\s?|CFA\s?|ZiG\s?|R(?=\d)|N(?=\d)|K(?=\d)|[A-Z]{3}\s(?=\d))\d[\d,]*(?:\.\d+)?(?:\s?(?:trillion|billion|million|bn|tn|mn|[MBKmbk])\b)?/;
  var RE_PCT = /\d+(?:\.\d+)?\s?(?:%|percent\b|per cent\b)/;
  var RE_MAGN = /\d[\d,]*(?:\.\d+)?\s(?:trillion|billion|million)\b/;
  var RE_UNIT = /\d[\d,]*(?:\.\d+)?\s?(?:MW|GW|megawatts|km\/h|km|kilometres|kilometers|tonnes|tons|hectares|barrels|litres|liters)\b/;
  var RE_COMMA = /\b\d{1,3}(?:,\d{3})+\b/;
  function moneyOk(m) {
    var hasMag = /(trillion|billion|million|bn|tn|mn|[MBKmbk])$/.test(m);
    var num = (/\d[\d,]*(?:\.\d+)?/.exec(m) || [''])[0];
    var plain = Number(num.replace(/,/g, ''));
    var code = /^[A-Z]{3}\s/.exec(m);
    if (code && !KNOWN_CODES[code[0].trim()]) return false;
    if (/^D\d/.test(m) && !hasMag) return false;   // D8, a road or a vitamin; D38 million, dalasi
    if (/^[RNK]\d/.test(m) && !hasMag && plain < 100) return false;
    if (!hasMag && /^\d{4}$/.test(num) && plain >= 1900 && plain <= 2100) return false;
    return true;
  }
  function firstFigure(text) {
    var best = null;
    [RE_MONEY, RE_PCT, RE_MAGN, RE_UNIT, RE_COMMA].forEach(function (re, n) {
      var m = re.exec(text);
      if (!m) return;
      if (n === 0 && !moneyOk(m[0])) return;
      if (!best || m.index < best.index || (m.index === best.index && m[0].length > best.text.length)) best = { index: m.index, text: m[0] };
    });
    if (best) best.text = best.text.replace(/,+$/, '');   // "US$500, a 90% cut"
    // "$2.3" inside "$2.3 billion": the money pattern stops at the number when the
    // magnitude is a separate word it did not take; let the longer reading win.
    if (best) {
      var tail = /^\s(?:trillion|billion|million)\b/.exec(text.slice(best.index + best.text.length));
      if (tail && !/(trillion|billion|million)$/.test(best.text)) best.text += tail[0];
      // "30-35%" is one figure; "the 5,150-megawatt dam" and "a 26-year-old" are descriptions.
      var range = /\d[\d.,]*\s?[-\u2013]\s?$/.exec(text.slice(0, best.index));
      if (range) { best.index = range.index; best.text = range[0].replace(/\s/g, '') + best.text; }
      if (/^-[a-z]/i.test(text.slice(best.index + best.text.length))) return null;
    }
    return best;
  }
  // The words beside the number must say what it counts, on their own. Until 27 Dec 2026 they
  // were the few words after it ("25%, of GDP despite higher oil prices"; "497,299, births
  // and 15"), and half of them said nothing. Now they are either the thing counted ("139,000,
  // ecstasy tablets at Algiers port") or the whole statement the number stands in ("The Fund
  // projects the 2026 deficit will exceed 25% of GDP"). Neither fits: no number.
  var FIG_END = /[;:!?()\u2013\u2014"\u201c\u201d]|[.,](?!\d)|\s-\s/;
  var SENTENCE = /[;:!?()\u2014"\u201c\u201d]|(?:[a-z\d%)]\.)(?=\s|$)/g;
  // "reaches 36.6% as household costs strain budgets": what follows is another statement.
  var NEW_CLAUSE = /^(as|while|after|amid|despite|because|since|when|but|though|although|following|ahead|before|until|unless|whereas|if|even)$/i;
  var NOT_A_THING = /^(of|in|on|at|to|from|for|by|with|per|and|or|into|onto|over|under|than|a|an|the|each|every|this|that|is|are|was|were|has|have|had|will|would|could|can|may|more|less|as|up|down|above|below|across|out|off|last|next)$/i;
  var VERB = /^(is|are|was|were|will|would|has|have|had|could|can|may|must|should|that|which|who|whose|designed|includes?|began|says?|said|remains?)$/i;
  function wordsOf(s) { return String(s || '').trim().split(/\s+/).filter(Boolean); }
  function caption(text, fig) {
    var before = text.slice(0, fig.index), after = text.slice(fig.index + fig.text.length), i;
    // The thing counted.
    var cut = FIG_END.exec(after), thing = wordsOf(cut ? after.slice(0, cut.index) : after);
    for (i = 0; i < thing.length; i++) if (NEW_CLAUSE.test(thing[i]) || (i > 0 && VERB.test(thing[i]))) { thing = thing.slice(0, i); break; }
    if (thing.length >= 2 && thing.length <= 9 && /^\s/.test(after) && !NOT_A_THING.test(thing[0]) && !NOT_A_THING.test(thing[thing.length - 1]) && !/^\d/.test(thing[0])) return thing.join(' ');
    // The whole statement.
    var start = 0, m;
    SENTENCE.lastIndex = 0;
    while ((m = SENTENCE.exec(before))) start = m.index + m[0].length;
    var head = before.slice(start);
    var turn = /^[\s\S]*,\s(?:while|but|although|though|whereas|and)\s+(?=\S+\s\S+)/i.exec(head) || /^[\s\S]*\s(?:as|while|because|although|though|whereas)\s+(?=\S+\s\S+)/i.exec(head);
    if (turn) head = head.slice(turn[0].length);
    var tail = wordsOf((cut = FIG_END.exec(after)) ? after.slice(0, cut.index) : after);
    for (i = 0; i < tail.length; i++) if (NEW_CLAUSE.test(tail[i])) { tail = tail.slice(0, i); break; }
    var joined = /^\s/.test(after) || !tail.length ? ' ' : '';
    var first = wordsOf(head);
    // A statement needs its subject and verb before the number, and no loose "it" or "they".
    if (first.length < 2 || /^(it|they|he|she|this|that|these|those|which|who|and|or)$/i.test(first[0]) || first.length + tail.length > 17) return '';
    if (tail.length && NOT_A_THING.test(tail[tail.length - 1])) return '';
    var line = (first.join(' ') + ' ' + fig.text + joined + tail.join(' ')).trim();
    return line.charAt(0).toUpperCase() + line.slice(1);
  }
  function plainWords(s) { return String(s || '').toLowerCase().replace(/[^a-z0-9]+/g, ' ').trim(); }
  function bigNumber(headline, dek) {
    var sources = [String(headline || ''), String(dek || '')];
    for (var i = 0; i < sources.length; i++) {
      var fig = firstFigure(sources[i]);
      if (!fig) continue;
      var value = fig.text.replace(/\s?(percent|per cent)$/i, '%').replace(/\s+/g, ' ').trim();
      if (value.length > 16) continue;
      var says = caption(sources[i], fig);
      // The headline over again is not news.
      if (!says || plainWords(says) === plainWords(headline)) continue;
      return { value: value, caption: says };
    }
    return null;
  }
  // "Inflation topped 21% in November" beside a World Bank figure of 2.1% for 2024: when the
  // story has its own, newer figure for the same thing, the older one is left out.
  var OWN_FIGURE = {
    inflation: /\b(inflation|consumer prices?)\b/i, growth: /\b(gdp|growth|economy)\b/i, unemployment: /\bunemploy/i,
    extDebt: /\bdebt\b/i, fdi: /\b(fdi|foreign (direct )?investment)\b/i, exports: /\bexports?\b/i, remitUsd: /\bremittances?\b/i
  };
  function hasOwnFigure(key, texts) {
    var re = OWN_FIGURE[key];
    return !!re && (texts || []).some(function (t) {
      return String(t || '').split(/[.;](?!\d)/).some(function (s) { return re.test(s) && (RE_PCT.test(s) || RE_MONEY.test(s)); });
    });
  }

  /* ── Where it happened ── */
  function findPlace(f, countryName, texts) {
    var places = [];
    ((f && f.cities) || []).forEach(function (c) {
      if (c && c.name && isFinite(c.lat) && isFinite(c.lon)) places.push(c);
    });
    if (!places.length) return null;
    var cn = String(countryName || '').toLowerCase();
    for (var t = 0; t < texts.length; t++) {
      var text = String(texts[t] || '');
      var best = null;
      for (var i = 0; i < places.length; i++) {
        var name = places[i].name;
        if (name.length < 4 || name.toLowerCase() === cn) continue;
        var at = text.search(new RegExp('(^|[^A-Za-z])' + name.replace(/[^A-Za-z' -]/g, '.') + '(?![A-Za-z])'));
        if (at >= 0 && (!best || at < best.at)) best = { at: at, place: places[i] };
      }
      if (best) return best.place;
    }
    return null;
  }
  function capitalOf(f) {
    return ((f && f.cities) || []).filter(function (c) { return c && c.capital; })[0] || null;
  }
  function people(n) {
    if (!isFinite(n) || n <= 0) return '';
    if (n >= 1e6) return 'about ' + (n / 1e6).toFixed(n >= 1e7 ? 0 : 1) + ' million people';
    if (n >= 10000) return 'about ' + (Math.round(n / 1000) * 1000).toLocaleString('en-US') + ' people';
    return '';
  }

  var AFRICA = [-18.6, -38.4, 52.2, 35.8];
  var allPaths = null, uid = 0;
  function locatorSvg(cc, loc, place) {
    var c = loc && loc.c && loc.c[cc];
    if (!c) return '';
    if (allPaths === null) allPaths = Object.keys(loc.c).map(function (k) { return loc.c[k].d; }).join('');
    var id = 'asjk' + (++uid);
    var S = 160, pad = 14;
    var b = c.b, cosv = Math.cos(((b[1] + b[3]) / 2) * Math.PI / 180);
    var w = Math.max(0.2, (b[2] - b[0]) * cosv), h = Math.max(0.2, b[3] - b[1]);
    var k = Math.min((S - pad * 2) / w, (S - pad * 2) / h), kx = k * cosv;
    var tx = (S - w * k) / 2 - b[0] * kx, ty = (S - h * k) / 2 - b[1] * k;
    var r2 = function (n) { return Math.round(n * 100) / 100; };
    var dot = '';
    var px = null, py = null;
    if (place) {
      px = tx + place.lon * kx; py = ty - place.lat * k;
      if (px < 5 || px > S - 5 || py < 5 || py > S - 5) { px = null; py = null; }
    }
    // The inset of the continent goes in the corner furthest from the dot.
    var iw = 46, ih = iw * (AFRICA[3] - AFRICA[1]) / (AFRICA[2] - AFRICA[0]);
    var right = px === null ? false : px < S / 2, bottom = px === null ? true : py < S / 2;
    var ix = right ? S - iw - 4 : 4, iy = bottom ? S - ih - 4 : 4;
    var ik = iw / (AFRICA[2] - AFRICA[0]);
    var icx = (((b[0] + b[2]) / 2) - AFRICA[0]) * ik, icy = (((b[1] + b[3]) / 2) - AFRICA[1]) * ik;
    if (px !== null) {
      var left = px > S * 0.58;
      dot = '<circle class="k-ring" cx="' + r2(px) + '" cy="' + r2(py) + '" r="6.5"/>' +
        '<circle class="k-dot" cx="' + r2(px) + '" cy="' + r2(py) + '" r="2.8"/>' +
        '<text class="k-txt" x="' + r2(px + (left ? -9 : 9)) + '" y="' + r2(py + 3.2) + '" text-anchor="' + (left ? 'end' : 'start') + '">' + esc(place.name) + '</text>';
    }
    return '<svg viewBox="0 0 ' + S + ' ' + S + '" role="img" aria-label="' + esc('Map: ' + (place ? place.name + ', ' : '') + (c.n || 'the country') + ' in Africa') + '">' +
      '<defs><path vector-effect="non-scaling-stroke" id="' + id + 'a" d="' + allPaths + '"/><path vector-effect="non-scaling-stroke" id="' + id + 'c" d="' + c.d + '"/>' +
      '<clipPath id="' + id + 'i"><rect x="0" y="0" width="' + r2(iw) + '" height="' + r2(ih) + '"/></clipPath></defs>' +
      '<g transform="matrix(' + r2(kx) + ' 0 0 ' + r2(k) + ' ' + r2(tx) + ' ' + r2(ty) + ')">' +
        '<use href="#' + id + 'a" class="k-land"/><use href="#' + id + 'c" class="k-hi"/></g>' +
      dot +
      '<g transform="translate(' + r2(ix) + ' ' + r2(iy) + ')"><rect class="k-inset" x="-.5" y="-.5" width="' + r2(iw + 1) + '" height="' + r2(ih + 1) + '"/>' +
        '<g clip-path="url(#' + id + 'i)"><g transform="matrix(' + r2(ik) + ' 0 0 ' + r2(ik) + ' ' + r2(-AFRICA[0] * ik) + ' ' + r2(-AFRICA[1] * ik) + ')">' +
        '<use href="#' + id + 'a" class="k-land k-land--inset"/><use href="#' + id + 'c" class="k-hi k-hi--inset"/></g></g>' +
        '<circle class="k-ring" cx="' + r2(icx) + '" cy="' + r2(icy) + '" r="5"/></g>' +
      '</svg>';
  }

  /* ── Styles: the kit carries its own, reading the page's colours where it has them ── */
  var CSS = [
    '.asj-kit,.asj-listen{--k-ink:var(--text,var(--c-e8e6e3,#e8e6e3));--k-muted:var(--text-muted,var(--c-a8a39d,#a8a39d));--k-dim:var(--text-dim,var(--c-8a847b,#8a847b));--k-rule:var(--rule,var(--c-2a2a2a,#2a2a2a));--k-surface:var(--surface,var(--c-181818,#1a1a1a));--k-accent:var(--green-bright,var(--c-66bb6a,#66bb6a));--k-hi:var(--front-green,#439447);--k-cta:var(--kit-cta,#2e7d32);--k-land:var(--kit-land,#2c322d);--k-sea:var(--kit-sea,#151816);--k-map-ink:#f2f0ed;--k-mono:var(--mono,ui-monospace,SFMono-Regular,Menlo,Consolas,monospace);--k-serif:var(--serif,"Playfair Display","Playfair",Georgia,serif);box-sizing:border-box}',
    '.asj-kit *{box-sizing:border-box}',
    '.asj-kit[hidden]{display:none!important}',
    '.asj-kit-visual{display:flex;gap:18px;align-items:center;margin:22px 0 8px;padding:14px;border:1px solid var(--k-rule);background:var(--k-surface);text-align:left}',
    '.asj-kit-visual.is-coming{visibility:hidden}',
    '.asj-kit-map{flex:0 0 150px;margin:0;padding:0}',
    '.asj-kit-map svg{display:block;width:150px;height:150px;background:var(--k-sea)}',
    '.asj-kit-map figcaption{margin-top:7px;font:500 11px/1.3 var(--k-mono);letter-spacing:.03em;text-transform:uppercase;color:var(--k-dim)}',
    '.asj-kit .k-land{fill:var(--k-land);stroke:var(--k-sea);stroke-width:.7;vector-effect:non-scaling-stroke}',
    '.asj-kit .k-land--inset{stroke-width:.2}',
    '.asj-kit .k-hi{fill:var(--k-hi);stroke:var(--k-accent);stroke-width:.8;vector-effect:non-scaling-stroke}',
    '.asj-kit .k-hi--inset{stroke-width:.4}',
    '.asj-kit .k-inset{fill:var(--k-sea);stroke:var(--k-dim);stroke-width:.6}',
    '.asj-kit .k-dot{fill:var(--k-map-ink)}',
    '.asj-kit .k-ring{fill:none;stroke:var(--k-map-ink);stroke-width:1}',
    '.asj-kit .k-txt{font:600 9.5px/1 system-ui,-apple-system,"Segoe UI",sans-serif;fill:var(--k-map-ink);paint-order:stroke;stroke:var(--k-sea);stroke-width:2.6px;stroke-linejoin:round}',
    '.asj-kit-stats{flex:1;min-width:0;display:flex;flex-direction:column;justify-content:center;gap:14px}',
    '.asj-kit-label,.asj-kit-signal small,.asj-kit-where small{display:block;margin:0 0 5px;font:500 11px/1.3 var(--k-mono);letter-spacing:.03em;text-transform:uppercase;color:var(--k-hi)}',
    '.asj-kit-big b{display:block;font:700 clamp(32px,8vw,54px)/1 var(--k-serif);letter-spacing:0;color:var(--k-ink);overflow-wrap:anywhere}',
    '.asj-kit-big span{display:block;margin-top:7px;font-size:14px;line-height:1.35;color:var(--k-muted)}',
    '.asj-kit-signal{display:block;padding-top:12px;border-top:1px solid var(--k-rule);text-decoration:none!important;color:inherit!important}',
    '.asj-kit-stats>.asj-kit-signal:first-child{padding-top:0;border-top:0}',
    '.asj-kit-signal b,.asj-kit-where b{display:block;font:700 26px/1.1 var(--k-serif);letter-spacing:0;color:var(--k-ink)}',
    '.asj-kit-signal span,.asj-kit-where span{display:block;margin-top:5px;font-size:13px;line-height:1.4;color:var(--k-dim)}',
    '.asj-kit-signal em{font-style:normal;white-space:nowrap;color:var(--k-accent)}',
    '.asj-kit-signal:hover b,.asj-kit-signal:focus-visible b{color:var(--k-accent)}',
    '.asj-kit-signal:focus-visible,.asj-kit-land button:focus-visible,.asj-kit-land a:focus-visible{outline:2px solid var(--k-accent);outline-offset:3px}',
    // One box, last on the page (24 Dec 2026): follow the country, and the WhatsApp channel
    // where most of the paper's readers are. It was four boxes, above the next story.
    '.asj-kit-land{margin:30px 0 10px;padding:18px;border:1px solid var(--k-rule);border-radius:12px;background:var(--k-surface);text-align:left}',
    '.asj-kit-land h2{margin:0;font:700 21px/1.25 var(--k-serif)!important;letter-spacing:0;text-transform:none;color:var(--k-ink)}',
    '.asj-kit-land .asj-kit-note{margin:6px 0 14px;max-width:none;font:400 15px/1.45 system-ui,-apple-system,"Segoe UI",sans-serif;color:var(--k-muted)}',
    '.asj-kit-acts{display:flex;flex-wrap:wrap;gap:8px}',
    '.asj-kit-acts button,.asj-kit-acts a{display:inline-flex;align-items:center;justify-content:center;min-height:48px;padding:0 16px;border:1px solid var(--k-rule);border-radius:8px;background:none;color:var(--k-ink)!important;font:600 15px/1.2 system-ui,-apple-system,"Segoe UI",sans-serif;letter-spacing:0;text-transform:none;text-decoration:none!important;cursor:pointer}',
    '.asj-kit-acts button{background:#1f7a46;border-color:#1f7a46;color:#fff!important}',
    '.asj-kit-acts button[aria-pressed="true"]{background:none;border-color:var(--k-hi);color:var(--k-accent)!important}',
    '.asj-kit-acts button:hover,.asj-kit-acts a:hover{border-color:var(--k-accent)}',
    '.asj-kit-land .asj-kit-ask{display:inline-flex;align-items:center;min-height:44px;margin-top:6px;color:var(--k-accent);font:500 15px/1.35 system-ui,-apple-system,"Segoe UI",sans-serif;text-decoration:none}',
    '.asj-kit-earlier ul{list-style:none;margin:0;padding:0}',
    '.asj-kit-earlier li{margin:0;padding:0;border-bottom:1px solid var(--k-rule)}',
    '.asj-kit-earlier time{display:block;font:500 13px/1.5 system-ui,-apple-system,"Segoe UI",sans-serif;color:var(--k-dim)}',
    '.asj-listen{display:flex;flex-wrap:wrap;align-items:center;gap:8px;margin:14px 0 4px}',
    '.asj-listen[hidden],.asj-listen [hidden]{display:none!important}',
    '.asj-listen button{display:inline-flex;align-items:center;gap:8px;min-height:44px;padding:0 16px 0 12px;border:1px solid var(--k-rule);border-radius:999px;background:var(--k-surface);color:var(--k-ink);font:600 15px/1 system-ui,-apple-system,"Segoe UI",sans-serif;letter-spacing:0;text-transform:none;cursor:pointer}',
    '.asj-listen button:hover{border-color:var(--k-hi)}',
    '.asj-listen button:focus-visible{outline:2px solid var(--k-hi);outline-offset:2px}',
    '.asj-listen svg{width:16px;height:16px;fill:currentColor;flex:none}',
    '.asj-listen .asj-listen-play svg{color:var(--k-hi)}',
    '.asj-listen .asj-listen-stop{padding:0 14px 0 12px}',
    '.asj-listen button small{font:500 13px/1 system-ui,-apple-system,"Segoe UI",sans-serif;color:var(--k-muted);margin-left:2px}',
    '.asj-listen-note:empty{display:none}.asj-listen-note{font:400 14px/1.4 system-ui,-apple-system,"Segoe UI",sans-serif;color:var(--k-muted)}',
    // Story pages: Listen, Save and the text size share one row under the byline
    // (reader-tools.js adds the last two), and a phone's first screen keeps the headline,
    // the summary and the opening sentence (the head was ~460px before).
    '.asj-toolrow{display:flex;flex-wrap:wrap;align-items:center;gap:8px;margin:12px 0 2px}.asj-toolrow .asj-listen{margin:0}',
    '@media (max-width:520px){.asj-kit-visual{gap:12px;padding:10px;align-items:flex-start}.asj-kit-map{flex-basis:112px}.asj-kit-map svg{width:112px;height:112px}.asj-kit-signal b,.asj-kit-where b{font-size:22px}}'
  ].join('\n');
  function ensureCss() {
    if (document.getElementById('asj-kit-css')) return;
    var st = document.createElement('style');
    st.id = 'asj-kit-css';
    st.textContent = CSS;
    document.head.appendChild(st);
  }

  /* ── The visual block: map, number, figure ── */
  var seq = 0;
  // o: { cc, country, headline, dek, paragraphs, topic, link(tab) -> href }
  // What the card will hold, read from the story alone: its big figure, and which of the
  // country's figures goes with it.
  function visualParts(o) {
    var big = null, want = null;
    try { big = bigNumber(o.headline, o.dek); } catch (e) {}
    try { want = pickSignal([o.headline, o.dek].filter(Boolean).join('. '), o.topic); } catch (e) {}
    if (want && want.kind === 'wb' && hasOwnFigure(want.key, [o.headline, o.dek].concat(o.paragraphs || []))) want = null;
    return { big: big, want: want };
  }
  function bigHtml(big) {
    return '<div class="asj-kit-big"><b>' + esc(big.value) + '</b>' + (big.caption ? '<span>' + esc(big.caption) + '</span>' : '') + '</div>';
  }
  // The card's place on a story's page, kept from the start. The card came in after the
  // reader had, and pushed the sources up to 250 pixels down in front of them (28 Dec 2026).
  // It is laid out with what the card will hold and not shown, so it is as tall as the card.
  function keepRoom(host, o) {
    var has = visualParts(o);
    host.className = 'asj-kit asj-kit-visual is-coming';
    host.innerHTML = '<figure class="asj-kit-map"><svg viewBox="0 0 1 1"></svg><figcaption>' + esc(o.country || '') + '</figcaption></figure><div class="asj-kit-stats">' +
      (has.big ? bigHtml(has.big) : '') +
      (has.want ? '<a class="asj-kit-signal"><small>From Signals \u00b7 Inflation</small><b>0%</b><span>consumer prices, 2025 \u00b7 World Bank <em>More figures \u2192</em></span></a>' : '') +
      (has.big || has.want ? '' : '<div class="asj-kit-where"><small>Where</small><b>' + esc(o.country || '') + '</b><span>Capital</span></div>') + '</div>';
    host.hidden = false;
  }
  function mountVisual(host, o) {
    if (!host || !o || !o.cc) return Promise.resolve(false);
    ensureCss();
    var token = String(++seq);
    host.setAttribute('data-kit-token', token);
    host.className = 'asj-kit asj-kit-visual';
    var has = visualParts(o), big = has.big, want = has.want;
    // o.room: a story's page keeps the card's place free from the start (keepRoom).
    if (o.room) keepRoom(host, o); else { host.hidden = true; host.innerHTML = ''; }
    return Promise.all([ensureFacts(o.cc), locator(), resolveSignal(want, o.cc)]).then(function (got) {
      if (host.getAttribute('data-kit-token') !== token) return false;
      var f = got[0], loc = got[1], signal = got[2];
      var place = findPlace(f, o.country, [o.headline, o.dek].concat((o.paragraphs || []).slice(0, 2)));
      if (loc && loc.c && loc.c[o.cc]) loc.c[o.cc].n = o.country;
      var svg = locatorSvg(o.cc, loc, place);
      var html = '';
      if (svg) {
        html += '<figure class="asj-kit-map">' + svg + '<figcaption>' + esc((place ? place.name + ', ' : '') + (o.country || '')) + '</figcaption></figure>';
      }
      var stats = '';
      if (big) stats += bigHtml(big);
      if (signal) {
        var href = o.link ? o.link(signal.tab) : '';
        var inner = '<small>From Signals · ' + esc(signal.label) + '</small><b>' + esc(signal.value) + '</b>' +
          '<span>' + esc(signal.sub) + (signal.source ? ' · ' + esc(signal.source) : '') + (href ? ' <em>More figures →</em>' : '') + '</span>';
        stats += href ? '<a class="asj-kit-signal" href="' + esc(href) + '">' + inner + '</a>' : '<div class="asj-kit-signal">' + inner + '</div>';
      }
      if (!stats && svg) {
        var cap = capitalOf(f);
        stats = '<div class="asj-kit-where"><small>Where</small><b>' + esc(place ? place.name : (o.country || '')) + '</b><span>' +
          esc(place ? [o.country, people(place.pop)].filter(Boolean).join(' · ') : (cap ? 'Capital: ' + cap.name : 'Africa')) + '</span></div>';
      }
      host.classList.remove('is-coming');
      if (!html && !stats) { host.hidden = true; return false; }
      host.innerHTML = html + (stats ? '<div class="asj-kit-stats">' + stats + '</div>' : '');
      host.hidden = false;
      return true;
    }).catch(function () { if (o.room) host.hidden = true; return false; });
  }

  /* -- Listen: the browser reads the story aloud --------------------------------------
     speechSynthesis, on the reader's own device: no server, no cost, nothing sent
     anywhere. The voice is whatever the phone or computer has, so quality varies. One
     utterance per paragraph: Chrome cuts a long single utterance off after ~15 s, and a
     paragraph is also where pause and resume land naturally. Hidden where unsupported. */
  var LISTEN_ICONS = {
    play: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M8 5.5v13l10.5-6.5z"/></svg>',
    pause: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M7 5h3.6v14H7zM13.4 5H17v14h-3.6z"/></svg>',
    stop: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6.5 6.5h11v11h-11z"/></svg>'
  };
  var listenCurrent = null;
  function speechSupported() {
    return typeof window !== 'undefined' && 'speechSynthesis' in window && typeof window.SpeechSynthesisUtterance === 'function';
  }
  // lang: the story's language (the front page in Swahili reads a Swahili story with a
  // Swahili voice). Only English has a fallback; another language with no voice on this
  // phone gets none, rather than an English voice reading Swahili.
  function pickVoice(lang) {
    lang = /^[a-z]{2}$/.test(String(lang || '')) ? String(lang) : 'en';
    try {
      var voices = window.speechSynthesis.getVoices() || [];
      var re = new RegExp('^' + lang + '(-|_|$)', 'i');
      var en = voices.filter(function (v) { return re.test(v.lang || ''); });
      var rank = function (v) {
        var n = (v.name || '') + ' ' + (v.lang || '');
        if (lang !== 'en') return (/natural|enhanced|premium|neural/i.test(n) ? 0 : 2) + (v.localService ? 0 : 1);
        return (/natural|enhanced|premium|neural/i.test(n) ? 0 : 4) + (/en[-_](GB|ZA|KE|NG|GH)/i.test(v.lang || '') ? 0 : /en[-_]US/i.test(v.lang || '') ? 1 : 2) + (v.localService ? 0 : 1);
      };
      en.sort(function (a, b) { return rank(a) - rank(b); });
      return en[0] || null;
    } catch (e) { return null; }
  }
  /* Recorded voice: after each desk run, scripts/voice-stories.py reads the front-page
     stories with the Kokoro voice "Heart" and lists them in data/audio.json as
     "cc/slug". Every other story is read later the same night (scripts/voice-all.py): its
     country's list, data/audio/<cc>.json, says which release holds the file. A story on
     neither list keeps the device voice above. A list is kept ten minutes, and one that could
     not be had is asked for again: a page left open since morning finds the day's recordings. */
  var audioLists = {};
  function loadAudioList(url) {
    var kept = audioLists[url];
    if (kept && Date.now() - kept.at < 600000) return kept.list;
    var list = fetch(url, { credentials: 'same-origin', cache: 'no-cache' })
      .then(function (r) { return r.ok ? r.json() : null; })
      .catch(function () { return null; });
    audioLists[url] = { at: Date.now(), list: list };
    list.then(function (v) { if (!v && audioLists[url] && audioLists[url].list === list) delete audioLists[url]; });
    return list;
  }
  // Languages with recordings of their own (27 Dec 2026), each with its own lists:
  // data/audio/fr/<cc>.json, and files that start with the language.
  var RECORDED = { fr: 1, pt: 1 };
  // The recording of "cc/slug" in a language: { url, s }, or null when there is none.
  function findRecording(key, lang) {
    if (typeof fetch !== 'function') return Promise.resolve(null);
    var own = RECORDED[lang] ? lang : '', cc = key.slice(0, 2), slug = key.slice(3);
    function inCountry() {
      return loadAudioList('/data/audio/' + (own ? own + '/' : '') + cc + '.json').then(function (list) {
        var row = list && list.items && list.items[slug];
        if (!Array.isArray(row) || !/^https:\/\//.test(String(list.base)) || !/^\d{4}-\d\d-\d\d$/.test(String(row[1]))) return null;
        return { url: list.base + row[1] + '/' + (own ? own + '-' : '') + cc + '-' + slug + '.mp3', s: row[0] };
      });
    }
    if (own) return inCountry();
    return loadAudioList('/data/audio.json').then(function (idx) {
      var item = idx && idx.items && idx.items[key];
      if (item) return { url: (typeof idx.base === 'string' && /^(\/|https:\/\/)/.test(idx.base) ? idx.base : '/audio/') + key + '.mp3', s: item.s };
      return inCountry();
    });
  }
  function clockLabel(s) {
    s = Math.max(0, Math.round(Number(s) || 0));
    return Math.floor(s / 60) + ':' + ('0' + (s % 60)).slice(-2);
  }
  // A hundredth of a second of silence (warmUp, below).
  var SILENCE = 'data:audio/wav;base64,UklGRnQAAABXQVZFZm10IBAAAAABAAEAQB8AAEAfAAABAAgAZGF0YVAAAACAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgICAgA==';
  // host: an element to fill. getParts(): the text to read, as an array of strings.
  // opts.audioKey: "cc/slug", to play the recorded voice when the story has one.
  // opts.tracks(): for a list of stories, { key: "cc/slug", title } for each text of getParts().
  // opts.roam: in the app, a reading goes on when its page makes way for another (app.js shows
  // the bar at the foot of the screen); the button here then belongs to the new page.
  function mountListen(host, getParts, opts) {
    if (!host) return null;
    opts = opts || {};
    if (listenCurrent && listenCurrent.host === host && !(opts.roam && listenCurrent.busy())) listenCurrent.stop();
    host.className = 'asj-listen';
    // opts.words: the player's words in the page's language, from the page. In the app the
    // words are put into the reader's language after they are drawn, so none are given.
    function w(t) { return opts.words ? (opts.words[t] || '') : t; }
    var hasSpeech = speechSupported();
    var lang = /^[a-z]{2}$/.test(String(opts.lang || '')) ? String(opts.lang) : 'en';
    var recorded = lang === 'en' || !!RECORDED[lang];
    var audioKey = recorded && /^[a-z]{2}\/[a-z0-9-]+$/.test(String(opts.audioKey || '')) ? String(opts.audioKey) : '';
    var inTracks = recorded && typeof opts.tracks === 'function';
    if (!hasSpeech && !audioKey && !inTracks) { host.hidden = true; host.innerHTML = ''; return null; }
    ensureCss();
    host.hidden = !hasSpeech && !inTracks;
    // Another language: shown only once the phone offers a voice for it (the list of
    // voices often arrives a moment after the page) or there is a recording to play.
    if (hasSpeech && lang !== 'en' && !pickVoice(lang)) {
      host.hidden = true;
      try {
        window.speechSynthesis.addEventListener('voiceschanged', function onVoices() {
          if (!pickVoice(lang)) return;
          window.speechSynthesis.removeEventListener('voiceschanged', onVoices);
          if (host.querySelector('.asj-listen-play')) host.hidden = false;
        });
      } catch (e) {}
      if (inTracks) {
        getParts();
        var seen = {};
        (opts.tracks() || []).forEach(function (t) {
          if (!t || !t.key || seen[t.key]) return;
          seen[t.key] = 1;
          findRecording(t.key, lang).then(function (r) { if (r && host.querySelector('.asj-listen-play')) host.hidden = false; });
        });
      }
    }
    host.innerHTML =
      '<button type="button" class="asj-listen-play">' + LISTEN_ICONS.play + '<span>' + esc(w('Listen')) + '</span></button>' +
      '<button type="button" class="asj-listen-stop" hidden>' + LISTEN_ICONS.stop + '<span>' + esc(w('Stop')) + '</span></button>' +
      '<span class="asj-listen-note" aria-live="polite"></span>';
    // opts.label: what the button reads ("Listen to these stories"). opts.onPart(i): told
    // which text is being read, -1 when it stops.
    var says = opts.label || w('Listen to this story'), onPart = typeof opts.onPart === 'function' ? opts.onPart : null, partOf = [], shownPart = -1;
    function part(i) { if (onPart && i !== shownPart) { shownPart = i; try { onPart(i); } catch (e) {} } }
    host.querySelector('.asj-listen-play').setAttribute('aria-label', says);
    var play = host.querySelector('.asj-listen-play'), stopBtn = host.querySelector('.asj-listen-stop'), note = host.querySelector('.asj-listen-note');
    var synth = hasSpeech ? window.speechSynthesis : null, state = 'idle', queue = [], at = 0, run = 0;
    // Every text belongs to a track, the story it comes from. A story with a recording is
    // played from it, whole; one without is read by the device voice. sounding: the track
    // whose recording is on, '' while the device voice reads. spoken: the track the device
    // voice has begun, so a recording never starts in the middle of it. waiting: the lists
    // of recordings are still on their way. session: one press of Listen.
    var tracks = [], found = {}, clip = null, clipLen = 0, sounding = '', spoken = '', waiting = false, begun = false, session = 0;
    function trackOf(n) { return tracks[n] || { key: audioKey, title: '' }; }
    function paint() {
      // One sound at a time: app.js stops a playing anthem when a reading starts or resumes.
      if (state === 'playing') { try { window.dispatchEvent(new CustomEvent('asj:sound')); } catch (e) {} }
      var label = esc(w(state === 'playing' ? 'Pause' : state === 'paused' ? 'Resume' : 'Listen'));
      var len = state === 'idle' && clipLen ? ' <small>' + clockLabel(clipLen) + '</small>' : '';
      play.innerHTML = (state === 'playing' ? LISTEN_ICONS.pause : LISTEN_ICONS.play) + '<span>' + label + len + '</span>';
      play.setAttribute('aria-label', state === 'playing' ? w('Pause reading') : state === 'paused' ? w('Resume reading') : says + (len ? ', ' + clockLabel(clipLen) : ''));
      stopBtn.hidden = state === 'idle';
      note.textContent = state === 'idle' ? '' : state === 'paused' ? w('Paused') : w('Reading aloud');
      if (state === 'idle') part(-1);
      if (typeof opts.onState === 'function') { try { opts.onState(state); } catch (e) {} }
    }
    function mediaSession(title) {
      try {
        if (!('mediaSession' in navigator) || typeof window.MediaMetadata !== 'function') return;
        title = String(title || (getParts() || [])[0] || '').trim();
        navigator.mediaSession.metadata = new window.MediaMetadata({ title: title, artist: 'The African Street Journal', artwork: [{ src: '/icon-512.png', sizes: '512x512', type: 'image/png' }] });
      } catch (e) {}
    }
    // One player for every track: Safari lets a page start a player by itself only after a
    // tap has started that same player once.
    function loadClip(url, type) {
      if (!clip) {
        clip = new Audio();
        clip.preload = 'none';
        clip.addEventListener('ended', function () { if (sounding && state === 'playing') { at = afterTrack(); sounding = ''; step(run); } });
        clip.addEventListener('error', lost);
      }
      // Named as sound: a release hands its files out as plain downloads, and Safari goes by
      // the type it is told.
      var from = document.createElement('source');
      from.type = type;
      from.src = url;
      from.addEventListener('error', function () { if (from.parentNode === clip) lost(); });
      clip.replaceChildren(from);
      clip.load();
    }
    function lost() {
      // The file is missing or will not play: this story goes to the device voice.
      if (!sounding) return;
      delete found[sounding];
      if (sounding === audioKey) clipLen = 0;
      sounding = ''; begun = false;
      if (state === 'playing') step(run);
    }
    function afterTrack() {
      var key = trackOf(partOf[at]).key, i = at;
      while (i < queue.length && trackOf(partOf[i]).key === key) i++;
      return i;
    }
    function step(myRun) {
      if (myRun !== run || state !== 'playing') return;
      if (at >= queue.length) { stop(); return; }
      begun = true;
      part(partOf[at]);
      var track = trackOf(partOf[at]), recording = track.key && track.key !== spoken ? found[track.key] : null;
      if (recording) {
        sounding = track.key; spoken = '';
        loadClip(recording.url, 'audio/mpeg');
        mediaSession(track.title);
        var p = clip.play();
        // A phone that will not start sound by itself waits for one more tap.
        if (p && p.catch) p.catch(function (e) { if (myRun === run && state === 'playing' && sounding === track.key && e && e.name === 'NotAllowedError') { state = 'paused'; paint(); } });
        return;
      }
      if (!synth) { at = track.key ? afterTrack() : at + 1; step(myRun); return; }
      spoken = track.key;
      var u = new window.SpeechSynthesisUtterance(queue[at]);
      var voice = pickVoice(lang);
      if (voice) { u.voice = voice; u.lang = voice.lang; }
      else if (lang !== 'en') { at = track.key ? afterTrack() : at + 1; step(myRun); return; }
      else u.lang = 'en';
      u.rate = 0.98;
      u.onend = function () { if (myRun !== run) return; at++; step(myRun); };
      u.onerror = function (e) {
        if (myRun !== run) return;
        if (e && (e.error === 'interrupted' || e.error === 'canceled')) return;
        stop(); note.textContent = w('Your browser could not read this aloud.');
      };
      synth.speak(u);
    }
    // The tap that starts a reading also starts the player (on silence) and the device voice
    // (on nothing), so either may begin when the lists of recordings arrive.
    function warmUp() {
      try { loadClip(SILENCE, 'audio/wav'); var p = clip.play(); if (p && p.catch) p.catch(function () {}); } catch (e) {}
      try { if (synth) { var hush = new window.SpeechSynthesisUtterance(' '); hush.volume = 0; synth.speak(hush); } } catch (e) {}
    }
    function start() {
      queue = []; partOf = [];
      (getParts() || []).forEach(function (t, n) {
        t = String(t || '').replace(/\s+/g, ' ').trim();
        if (!t) return;
        // Long paragraphs in sentence-sized pieces, under ~220 characters each.
        var pieces = t.match(/[^.!?]+[.!?]+["')\]]*\s*|[^.!?]+$/g) || [t], buf = '';
        pieces.forEach(function (p) {
          if ((buf + p).length > 220 && buf) { queue.push(buf.trim()); buf = ''; }
          buf += p;
        });
        if (buf.trim()) queue.push(buf.trim());
        while (partOf.length < queue.length) partOf.push(n);
      });
      if (!queue.length) return;
      tracks = inTracks ? (opts.tracks() || []) : [];
      if (listenCurrent && listenCurrent !== api) listenCurrent.stop();
      listenCurrent = api;
      try { if (synth) synth.cancel(); } catch (e) {}
      at = 0; run++; session++; spoken = ''; sounding = ''; begun = false; state = 'playing';
      var missing = {}, mine = session;
      partOf.forEach(function (n) { var key = trackOf(n).key; if (key && !found[key]) missing[key] = 1; });
      missing = Object.keys(missing);
      if (!missing.length) { paint(); step(run); return; }
      waiting = true;
      warmUp();
      paint(); part(partOf[0]);
      function ready() { if (mine !== session || !waiting) return; waiting = false; step(run); }
      Promise.all(missing.map(function (key) { return findRecording(key, lang).then(function (r) { if (r) found[key] = r; }); })).then(ready, ready);
      setTimeout(ready, 3000);
    }
    function stop() {
      run++; session++; state = 'idle'; waiting = false; begun = false; sounding = ''; spoken = '';
      if (clip) { try { clip.pause(); clip.currentTime = 0; } catch (e) {} }
      if (synth) { try { synth.cancel(); } catch (e) {} }
      paint();
    }
    play.addEventListener('click', function () {
      if (state === 'idle') { start(); return; }
      if (state === 'playing') {
        try { if (sounding) clip.pause(); else if (synth && !waiting) synth.pause(); } catch (e) {}
        state = 'paused'; paint(); return;
      }
      state = 'playing'; paint();
      if (waiting) return;
      if (sounding) { var p = clip.play(); if (p && p.catch) p.catch(function () {}); return; }
      try { if (synth) synth.resume(); } catch (e) {}
      if (!begun || !synth) { step(run); return; }
      // Some engines (Android Chrome) drop a paused queue: speak from this paragraph.
      setTimeout(function () { if (state === 'playing' && !sounding && !synth.speaking) { var r = ++run; try { synth.cancel(); } catch (e) {} step(r); } }, 350);
    });
    stopBtn.addEventListener('click', stop);
    // toggle: play, pause or carry on. skip(n): go straight to the n-th text, or stop when
    // there is none (the player bar of a list of stories, app.js mountHearList).
    function skip(n) {
      if (state === 'idle') return;
      var to = -1;
      for (var i = 0; i < partOf.length; i++) if (partOf[i] >= n) { to = i; break; }
      if (to < 0) { stop(); return; }
      at = to; state = 'playing'; spoken = '';
      if (sounding) { sounding = ''; try { clip.pause(); } catch (e) {} }
      if (waiting) { paint(); part(partOf[at]); return; }
      var r = ++run;
      try { if (synth) { synth.cancel(); synth.resume(); } } catch (e) {}
      paint(); part(partOf[at]);
      setTimeout(function () { step(r); }, 60);
    }
    var api = { host: host, stop: stop, toggle: function () { play.click(); }, skip: skip, busy: function () { return state !== 'idle'; }, controls: [play, stopBtn, note] };
    paint();
    if (audioKey) {
      findRecording(audioKey, lang).then(function (r) { if (!r) return; found[audioKey] = r; clipLen = Number(r.s) || 0; host.hidden = false; if (state === 'idle') paint(); });
    }
    return api;
  }
  function stopListening() { if (listenCurrent) listenCurrent.stop(); }
  if (speechSupported()) {
    try { window.speechSynthesis.getVoices(); } catch (e) {}
    window.addEventListener('pagehide', stopListening);
  }

  /* ── Static story pages: the way further into the paper ── */
  var WATCH_KEY = 'asj:watchlist';
  function watchlist() {
    try { var l = JSON.parse(localStorage.getItem(WATCH_KEY)); return Array.isArray(l) ? l : []; } catch (e) { return []; }
  }
  var STOP = {};
  ('about above after again against also among been before being between both could does down during each from have having here into just more most much must only other over said same says should some such than that their them then there these they this those through under until very were what when where which while will with would year years country government minister president state national people new plan plans says after amid over').split(' ').forEach(function (w) { STOP[w] = 1; });
  function keywords(text, countryName) {
    var skip = {};
    String(countryName || '').toLowerCase().split(/[^a-z]+/).forEach(function (w) { if (w) { skip[w] = 1; skip[w + 's'] = 1; skip[w + 'n'] = 1; skip[w + 'an'] = 1; } });
    var out = {};
    String(text || '').toLowerCase().split(/[^a-z0-9]+/).forEach(function (w) {
      if (w.length < 4 || STOP[w] || skip[w]) return;
      out[w.length > 5 ? w.replace(/(ing|ed|es|s)$/, '') : w] = 1;
    });
    return out;
  }
  function earlierOnThis(list, headline, dek, countryName, selfPath) {
    var mine = keywords(headline + ' ' + (dek || ''), countryName);
    var strong = keywords(headline, countryName);
    return (list || []).map(function (e, i) {
      if (!e || !e.h || !e.u || e.u === selfPath) return null;
      var theirs = keywords(e.h, countryName), score = 0;
      Object.keys(theirs).forEach(function (w) { if (strong[w]) score += 2; else if (mine[w]) score += 1; });
      return { e: e, score: score, i: i };
    }).filter(function (x) { return x && x.score >= 3; })
      .sort(function (a, b) { return b.score - a.score || a.i - b.i; })
      .slice(0, 3).map(function (x) { return x.e; });
  }
  // A country's stories of today, from its own feed: the list its page shows, 1 to 2 KB.
  function countryFeed(url) {
    return fetch(url).then(function (r) { if (!r.ok) throw new Error(String(r.status)); return r.text(); }).then(function (text) {
      var doc = new DOMParser().parseFromString(text, 'text/xml');
      return Array.prototype.map.call(doc.querySelectorAll('item'), function (item) {
        var say = function (tag) { return ((item.querySelector(tag) || {}).textContent || '').trim(); };
        var day = new Date(say('pubDate'));
        return { h: say('title'), u: say('link').replace(/^https?:\/\/[^/]+/, ''), d: isNaN(day) ? '' : day.toISOString().slice(0, 10) };
      }).filter(function (e) { return e.h && /^\/[a-z]{2}\/[a-z0-9-]+\/$/.test(e.u); });
    });
  }
  // The newest stories for a page of an earlier day: today's first, then the ones before it.
  // None for a page that is itself one of today's.
  function latestFor(today, before, selfPath, not) {
    if (!today.length || today.some(function (e) { return e.u === selfPath; })) return [];
    var seen = {};
    (not || []).concat(selfPath).forEach(function (u) { seen[u] = 1; });
    return today.concat(before || []).filter(function (e) {
      if (!e || !e.h || !e.u || seen[e.u]) return false;
      seen[e.u] = 1;
      return true;
    }).slice(0, 4);
  }
  // The one Follow box under a story. The WhatsApp channel's address is the one in the
  // page's own footer (data/social-config.js at build time); the app, which has no footer,
  // uses the address info-panel.js has.
  // o: { cc, country, home, headline, english, on(), toggle() }. The app passes on/toggle
  // so its own list of followed countries stays in step; a static page keeps the list here.
  function mountFollow(host, o) {
    if (!host || !o || !o.cc) return;
    ensureCss();
    var name = o.country || 'this country';
    var on = o.on || function () { return watchlist().indexOf(o.cc) >= 0; };
    var toggle = o.toggle || function () {
      var list = watchlist(), at = list.indexOf(o.cc);
      if (at >= 0) list.splice(at, 1); else list.push(o.cc);
      try { localStorage.setItem(WATCH_KEY, JSON.stringify(list)); } catch (e) {}
    };
    var ask = o.english && o.headline ? (o.home || '/') + '?ask=' + encodeURIComponent(String(o.headline).trim().slice(0, 200)) : '';
    var foot = document.querySelector('footer a[href^="https://whatsapp.com/channel/"]');
    host.className = 'asj-kit asj-kit-land';
    host.hidden = false;
    host.innerHTML = '<h2></h2><p class="asj-kit-note"></p><div class="asj-kit-acts"><button type="button" aria-pressed="false"></button>' +
      '<a href="' + esc(foot ? foot.href : WA_CHANNEL) + '" target="_blank" rel="noopener">WhatsApp channel</a></div>' +
      (ask ? '<a class="asj-kit-ask" href="' + esc(ask) + '">Ask the desk about this story →</a>' : '');
    host.querySelector('h2').textContent = 'Follow ' + name;
    host.setAttribute('aria-label', 'Follow ' + name);
    var button = host.querySelector('button'), note = host.querySelector('.asj-kit-note');
    var paint = function () {
      var is = on();
      button.setAttribute('aria-pressed', is ? 'true' : 'false');
      button.textContent = is ? 'Following ' + name + ' ✓' : '+ Follow ' + name;
      note.textContent = is
        ? name + ' now leads your front page on this device. Tap again to unfollow.'
        : 'Put ' + name + '’s stories at the top of your front page. No account or email needed.';
    };
    button.addEventListener('click', function () { toggle(); paint(); });
    paint();
  }
  var WA_CHANNEL = 'https://whatsapp.com/channel/0029Vb9FDpiCRs1xMjnqBy3Q';
  // Runs fn once el reaches the screen, or has been scrolled past (16 Dec 2026). The map
  // card, the country figures and "Earlier on this story" all sit after the story, so a
  // reader who leaves after the opening paragraphs never fetches the locator outline
  // (29 KB gzipped), the figures or the earlier-stories list. Most readers land on one
  // story from search or a shared link, on a phone. The map card waits for the story's
  // last paragraph, so it has loaded by the time the reader gets past it. The scroll
  // check catches a jump straight past el (the End key, a tap on the status bar), which
  // the observer alone never sees cross.
  function whenNear(el, fn) {
    if (!el || typeof IntersectionObserver !== 'function') { fn(); return; }
    var done = false, io = null;
    var run = function () {
      if (done) return;
      done = true;
      if (io) io.disconnect();
      window.removeEventListener('scroll', check);
      fn();
    };
    var check = function () { if (window.pageYOffset > 0 && el.getBoundingClientRect().top < window.innerHeight) run(); };
    io = new IntersectionObserver(function (entries) {
      for (var i = 0; i < entries.length; i++) {
        if (entries[i].isIntersecting) { run(); return; }
      }
    }, { rootMargin: '0px' });
    io.observe(el);
    window.addEventListener('scroll', check, { passive: true });
  }
  function initStaticStory() {
    var article = document.querySelector('article.story');
    if (!article || article.getAttribute('data-kit')) return;
    var m = /^\/([a-z]{2})\/[^/]+\/?/.exec(location.pathname);
    if (!m) return;
    var cc = m[1];
    article.setAttribute('data-kit', '1');
    ensureCss();
    var links = document.querySelectorAll('.masthead a');
    var country = links[1] ? links[1].textContent.trim() : '';
    var head = article.querySelector('.story-head');
    var headline = (article.querySelector('h1') || {}).textContent || '';
    var dek = (article.querySelector('.dek') || {}).textContent || '';
    var topic = head && head.querySelector('.meta') ? head.querySelector('.meta').textContent : '';
    var paraEls = Array.prototype.slice.call(article.querySelectorAll('p'))
      .filter(function (p) { return !p.className && p.parentNode === article; });
    var paragraphs = paraEls.map(function (p) { return p.textContent; });
    var home = new URL('.', BASE).href;
    var link = function (tab) { return home + '#/' + cc + '/' + tab; };

    // The page's order (24 Dec 2026): the story, why it matters, this map card, the sources,
    // one row to share, more news, and the Follow box last. Pages built since are written
    // that way; an older kept page is put in the same order here, before its first paint
    // below the fold.
    var kids = function (sel) { return Array.prototype.filter.call(article.children, function (el) { return el.matches(sel); }); };
    var related = document.querySelector('nav.related');
    var srcBox = kids('.src')[0] || null;
    var srcHead = srcBox && srcBox.previousElementSibling && srcBox.previousElementSibling.matches('h2.section-label') ? srcBox.previousElementSibling : null;
    var shareRow = kids('.share-after')[0] || null;
    var headShare = head && head.querySelector('.share');
    if (headShare) {
      shareRow = document.createElement('div'); shareRow.className = 'share-after';
      shareRow.appendChild(headShare); article.appendChild(shareRow);
    }
    if (shareRow) {
      if (srcBox && (shareRow.compareDocumentPosition(srcBox) & 4)) {
        if (srcHead) article.insertBefore(srcHead, shareRow);
        article.insertBefore(srcBox, shareRow);
      }
      Array.prototype.forEach.call(shareRow.querySelectorAll('.share-label,.share a:not(.share-wa)'), function (el) { el.remove(); });
    }
    var thread = kids('.thread')[0];
    if (thread && related) related.insertBefore(thread, related.firstChild);
    if (related) {
      var lists = related.querySelectorAll(':scope > ul');
      if (lists[0]) Array.prototype.slice.call(lists[0].children, 3).forEach(function (li) { li.remove(); });
      if (lists[1] && lists[0].children.length >= 3) { var lh = lists[1].previousElementSibling; if (lh && lh.matches('h2')) lh.remove(); lists[1].remove(); }
    }
    var after = srcHead || srcBox || shareRow;
    var place = function (el) { if (after && after.parentNode === article) article.insertBefore(el, after); else article.appendChild(el); };
    if (head) {
      var visual = document.createElement('aside');
      visual.setAttribute('aria-label', 'This story at a glance');
      var about = { cc: cc, country: country, headline: headline, dek: dek, paragraphs: paragraphs, topic: topic, link: link, room: true };
      keepRoom(visual, about);
      place(visual);
      whenNear(paraEls[paraEls.length - 1] || after, function () { mountVisual(visual, about); });
      // A byline that named one outlet when the story cites several (pages built before
      // 12 Nov 2026): name them all, from the sources list under the story.
      var byline = head.querySelector('.byline');
      var srcLinks = Array.prototype.slice.call(article.querySelectorAll('.src a'));
      if (byline && srcLinks.length > 1 && /^\s*Source:/.test(byline.textContent)) {
        var first = byline.querySelector('a');
        var seen = {}, names = [];
        srcLinks.forEach(function (a) { var n = a.textContent.trim(); if (n && !seen[n.toLowerCase()]) { seen[n.toLowerCase()] = 1; names.push(a); } });
        if (first && names.length > 1) {
          var frag = document.createDocumentFragment();
          names.forEach(function (a, i) {
            if (i) frag.appendChild(document.createTextNode(i === names.length - 1 ? ' and ' : ', '));
            var c = a.cloneNode(true); frag.appendChild(c);
          });
          if (first.previousSibling && first.previousSibling.nodeType === 3) first.previousSibling.textContent = first.previousSibling.textContent.replace('Source:', 'Sources:');
          first.parentNode.replaceChild(frag, first);
        }
      }
      // Listen, first in the row of tools under the byline.
      var listen = document.createElement('div');
      document.documentElement.classList.add('asj-story-page');
      var row = head.querySelector('.asj-toolrow');
      if (!row) {
        row = document.createElement('div'); row.className = 'asj-toolrow';
        if (byline) byline.parentNode.insertBefore(row, byline.nextSibling); else head.appendChild(row);
      }
      row.insertBefore(listen, row.firstChild);
      var pathKey = (location.pathname.match(/^\/([a-z]{2})\/([a-z0-9-]+)\/?$/) || []).slice(1).join('/');
      mountListen(listen, function () { return [headline, dek].concat(paragraphs); }, { audioKey: pathKey, lang: String(document.documentElement.lang || 'en').slice(0, 2).toLowerCase() });
    }

    var land = document.createElement('section');
    (related || article).parentNode.insertBefore(land, (related || article).nextSibling);
    mountFollow(land, { cc: cc, country: country, home: home, headline: headline, english: /^en/i.test(document.documentElement.lang || 'en') });

    // "Open today's edition" went to /?story=<this story>, which on a page of an earlier day
    // came straight back to that page (13,000 pages, found 28 Dec 2026). Pages built since
    // have the front page's address.
    if (related) Array.prototype.forEach.call(related.querySelectorAll('a.open[href*="?story="]'), function (a) { a.href = home; });

    // The lists under the story, fetched at once (3 KB, compressed) so that nothing moves in
    // front of the reader.
    // A page of an earlier day kept the lists of that day, and it is the older pages people
    // reach from search and shared links: the page read most in the last week of 2026 offered
    // Eritrea's readers three countries' news from twelve days before. Such a page now gives
    // the country's newest stories instead. Today's pages are in the country's feed and keep
    // their own lists.
    // Then "Earlier on this story", for a page with no "Related coverage" of its own.
    // On a laptop the lists stand beside the story from the first moment: those of an older
    // page are not shown until the answer is in.
    var beside = !!related && related.getBoundingClientRect().top < window.innerHeight * 1.5;
    var told = Date.parse(((head && head.querySelector('time')) || {}).dateTime || '');
    var reveal = function () { if (related) related.style.visibility = ''; };
    if (beside && Date.now() - told > 36 * 3600 * 1000) { related.style.visibility = 'hidden'; setTimeout(reveal, 1500); }
    if (related) {
      Promise.all([countryFeed(BASE + cc + '/feed.xml').catch(function () { return []; }), getJson(BASE + 'data/earlier/' + cc + '.json').catch(function () { return []; })]).then(function (got) {
        var hrefs = function () { return Array.prototype.map.call(related.querySelectorAll('li a'), function (a) { return a.pathname; }); };
        var box = function (title, rows) {
          var el = document.createElement('div');
          el.className = 'asj-kit asj-kit-earlier';
          el.innerHTML = '<h2 class="section-label"></h2><ul>' + rows.map(function (e) {
            var day = dayLabel(e.d);
            return '<li><a href="' + esc(e.u) + '">' + (day ? '<time datetime="' + esc(e.d) + '">' + esc(day) + '</time>' : '') + esc(e.h) + '</a></li>';
          }).join('') + '</ul>';
          el.firstChild.textContent = title;
          return el;
        };
        var news = latestFor(got[0], got[1], location.pathname, Array.prototype.map.call(related.querySelectorAll('.thread a'), function (a) { return a.pathname; }));
        if (news.length && country) {
          var old = Array.prototype.slice.call(related.querySelectorAll(':scope > ul'));
          var fresh = box('Latest from ' + country, news);
          fresh.classList.add('asj-kit-latest');
          if (old[0]) related.insertBefore(fresh, old[0].previousElementSibling && old[0].previousElementSibling.matches('h2') ? old[0].previousElementSibling : old[0]);
          else related.insertBefore(fresh, related.querySelector(':scope > p'));
          old.forEach(function (ul) { var h = ul.previousElementSibling; if (h && h.matches('h2')) h.remove(); ul.remove(); });
        }
        reveal();
        if (related.querySelector('.thread')) return;
        var shown = hrefs();
        var hits = earlierOnThis(got[1], headline, dek, country, location.pathname).filter(function (e) { return shown.indexOf(e.u) < 0; });
        if (hits.length) related.insertBefore(box('Earlier on this story', hits), related.querySelector(':scope > p'));
      }).catch(reveal);
    }
  }

  window.ASJ_STORY_KIT = {
    mountVisual: mountVisual,
    mountListen: mountListen,
    stopListening: stopListening,
    pickSignal: pickSignal,
    resolveSignal: resolveSignal,
    bigNumber: bigNumber,
    findPlace: findPlace,
    earlierOnThis: earlierOnThis,
    mountFollow: mountFollow,
    initStaticStory: initStaticStory
  };

  // Listen on a translated story's page: the recording in its language where there is one
  // (RECORDED), or the phone's own voice for that language.
  function initListen(given) {
    var article = document.querySelector('article.story'), row = article.querySelector('.story-head .asj-toolrow');
    if (!row) return;
    var words = function (sel) { return ((article.querySelector(sel) || {}).textContent || '').trim(); };
    var listen = document.createElement('div');
    row.insertBefore(listen, row.firstChild);
    mountListen(listen, function () {
      return [words('h1'), words('.dek')].concat(Array.prototype.filter.call(article.children, function (p) { return p.tagName === 'P' && !p.className; }).map(function (p) { return p.textContent; }));
    }, { audioKey: String(given.key || ''), lang: String(document.documentElement.lang || '').slice(0, 2).toLowerCase(), words: given.words || {} });
  }

  if (document.querySelector('article.story')) {
    try { if (window.ASJ_LISTEN) initListen(window.ASJ_LISTEN); else initStaticStory(); } catch (e) {}
  }
}());
