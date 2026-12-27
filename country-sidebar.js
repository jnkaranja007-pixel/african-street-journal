/* Country page right rail (desktop ≥1100px only). Real data only:
   quick facts (capital, local time, weather, market index with as-of + source),
   latest stories from other countries, follow control, and an optional sponsor card
   that stays hidden unless data/sponsor.json says enabled with a url + image. */
(function () {
  'use strict';
  var carousel = document.querySelector('#country-view .cv-carousel');
  if (!carousel || typeof COUNTRY_INFO === 'undefined') return;
  var aside = document.createElement('aside');
  aside.className = 'cv-rail';
  aside.setAttribute('aria-label', 'Country quick facts');
  carousel.appendChild(aside);
  var sponsor = null;
  var esc = function (s) { return (typeof escapeHtml === 'function') ? escapeHtml(String(s == null ? '' : s)) : String(s); };
  var txt = function (id) { var e = document.getElementById(id); return e ? e.textContent.trim() : ''; };
  var real = function (s) { return s && !/^(—|-|--:--|loading)$/i.test(s); };

  function currentId() {
    var m = (location.hash || '').replace(/^#\/?/, '').split('/')[0];
    return (m && COUNTRY_INFO[m]) ? m : null;
  }
  function latestElsewhere(cc) {
    var out = [];
    try {
      Object.keys(AI_BRIEFS).forEach(function (id) {
        if (id === cc || !COUNTRY_INFO[id]) return;
        (AI_BRIEFS[id] || []).forEach(function (b) {
          var t = Date.parse(b && b.published);
          if (b && b.headline && b.slug && Number.isFinite(t) && t <= Date.now() + 300000) out.push({ id: id, b: b, t: t });
        });
      });
    } catch (e) { return []; }
    out.sort(function (a, z) { return z.t - a.t; });
    var seen = {}, picks = [];
    for (var i = 0; i < out.length && picks.length < 5; i++) { if (seen[out[i].id]) continue; seen[out[i].id] = 1; picks.push(out[i]); }
    return picks;
  }
  function factRow(k, v, sub, href, move) {
    if (!real(v)) return '';
    return '<div class="cv-rail-fact"><dt>' + esc(k) + '</dt><dd>' + (href ? '<a href="' + esc(href) + '">' + esc(v) + '</a>' : esc(v)) +
      (move ? ' <span class="cv-index-chg' + (move.charAt(0) === '+' ? ' is-up' : move.charAt(0) === '-' ? ' is-down' : '') + '">' + esc(move) + '</span>' : '') + (sub && real(sub) ? '<small>' + esc(sub) + '</small>' : '') + '</dd></div>';
  }
  // Quick facts must not repeat the header (capital, region) or the facts strip above,
  // whose cells change with the audience. Real data only; a missing fact is skipped.
  function shownKeys() {
    return Array.prototype.map.call(document.querySelectorAll('#country-view .cv-alm-key'), function (k) {
      return k.getClientRects().length ? ((window.ASJ_ENGLISH && window.ASJ_ENGLISH(k)) || k.textContent).trim().toLowerCase() : '';
    }).join(' | ');
  }
  function fxFact(cc, info) {
    try {
      var inv = investorForCountry(cc, info);
      var ccy = inv && inv.currency;
      var rate = ccy && (window.__FX || {})[ccy];
      var at = Date.parse(window.__FX_AT || '');
      if (!ccy || !Number.isFinite(rate) || rate <= 0 || !Number.isFinite(at)) return null;
      if (window.__FX_SOURCE === 'fallback' || Date.now() - at > 7 * 86400000) return null;
      return { k: 'US dollar', v: '1 USD = ' + formatFxRate(rate) + ' ' + ccy, sub: 'as of ' + formatFxDate(window.__FX_AT) + ' · ExchangeRate-API', ccy: ccy };
    } catch (e) { return null; }
  }
  function quickFacts(cc, info) {
    var shown = shownKeys();
    var rows = [];
    var fx = fxFact(cc, info);
    if (fx) rows.push(fx);
    var ccy = fx ? fx.ccy : (function () { try { return investorForCountry(cc, info).currency; } catch (e) { return ''; } }());
    if (ccy && typeof CCY_NAME !== 'undefined' && CCY_NAME[ccy] && !/payout|currency/.test(shown)) rows.push({ k: 'Currency', v: CCY_NAME[ccy] + ' (' + ccy + ')' });
    // Same figure the page shows elsewhere (live-ticking estimate), so the numbers agree.
    var live = (txt('cv-file-pop').match(/^([\d.]+)\s*([MB])/i) || []);
    var popText = live[1] ? live[1] + (live[2].toUpperCase() === 'B' ? ' billion' : ' million') : (Number.isFinite(info.pop) && info.pop > 0 ? (info.pop / 1e6).toFixed(info.pop >= 1e7 ? 0 : 1) + ' million' : '');
    if (popText && !/population/.test(shown)) rows.push({ k: 'Population', v: popText });
    rows = rows.slice(0, 3);
    // Weather and the stock market (27 Dec 2026): the strip of four figures under the name
    // repeated the cards below it, so on a computer it is gone and these two moved here.
    // The weather's line is kept from the start, so nothing below it moves when it arrives.
    if (!/weather/.test(shown)) {
      var w = window.__asjWeather && window.__asjWeather.id === cc ? window.__asjWeather : null;
      rows.push({ k: 'Weather', v: w ? w.value : '…', sub: w ? w.sub : '\u00a0' });
    }
    try {
      var ix = indexForCountry(cc);
      if (ix) {
        var pct = Number.isFinite(ix.changePct) ? ix.changePct : null;
        rows.push({ k: 'Stock market', v: ix.level.toLocaleString('en-US', { maximumFractionDigits: ix.level >= 1000 ? 0 : 2 }),
          move: pct === null ? '' : (pct > 0 ? '+' : '') + pct.toFixed(2) + '%',
          sub: ix.name + ' · ' + (marketAgeDays(ix.date) > 7 ? 'stale, ' : '') + formatMarketDate(ix.date) });
      }
    } catch (e) {}
    var day = typeof nextHoliday === 'function' ? nextHoliday(cc) : null;
    if (day) rows.push({ k: 'Next holiday', v: day.name, sub: day.when, href: day.href });
    var vote = typeof nextVote === 'function' ? nextVote(cc) : null;
    if (vote) rows.push({ k: 'Next vote', v: vote.name, sub: vote.when, href: vote.href });
    return rows.map(function (r) { return factRow(r.k, r.v, r.sub, r.href, r.move); }).join('');
  }
  function render() {
    var cc = currentId();
    if (!cc) return;
    var info = COUNTRY_INFO[cc] || {};
    var html = '';
    var facts = quickFacts(cc, info);
    html += '<section class="cv-rail-block"><h2 class="cv-rail-h">Quick facts</h2><dl class="cv-rail-facts">' + facts + '</dl></section>';
    var latest = latestElsewhere(cc);
    if (latest.length) {
      html += '<section class="cv-rail-block"><h2 class="cv-rail-h">Latest across Africa</h2><ul class="cv-rail-list">' +
        latest.map(function (x) {
          return '<li><a href="/' + x.id + '/' + encodeURIComponent(x.b.slug) + '/"><span class="cv-rail-cc">' + esc(COUNTRY_INFO[x.id].name) + '</span>' + esc(x.b.headline) + '</a></li>';
        }).join('') + '</ul></section>';
    }
    if (sponsor) {
      html += '<section class="cv-rail-block cv-rail-sponsor"><div class="cv-rail-k">Sponsored</div>' +
        '<a href="' + esc(sponsor.url) + '" target="_blank" rel="sponsored noopener">' +
        '<img src="' + esc(sponsor.image) + '" alt="' + esc(sponsor.alt || sponsor.label || 'Sponsor') + '" width="300" height="250" loading="lazy">' +
        (sponsor.label ? '<span>' + esc(sponsor.label) + '</span>' : '') + '</a></section>';
    }
    aside.innerHTML = html;
  }
  window.__asjRailRender = render;
  document.addEventListener('fx-ready', function () { setTimeout(render, 30); });
  document.addEventListener('weather-ready', render);
  window.addEventListener('hashchange', function () { setTimeout(render, 60); });
  var name = document.getElementById('cv-name');
  if (name) new MutationObserver(function () { setTimeout(render, 60); }).observe(name, { childList: true, characterData: true, subtree: true });
  ['cv-pop', 'cv-weather', 'cv-time', 'cv-daylight'].forEach(function (id) {
    var e = document.getElementById(id);
    if (e) new MutationObserver(function () { clearTimeout(e.__r); e.__r = setTimeout(render, 400); }).observe(e, { childList: true, characterData: true, subtree: true });
  });
  if (window.matchMedia('(min-width:1100px)').matches || true) {
    fetch('/data/sponsor.json', { cache: 'no-cache' }).then(function (r) { return r.ok ? r.json() : null; }).then(function (s) {
      if (s && s.enabled === true && /^https:\/\//.test(s.url || '') && s.image) { sponsor = s; render(); }
    }).catch(function () {});
  }
  setTimeout(render, 0);
}());
