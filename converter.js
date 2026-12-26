/* Convert any currency into any other, both ways (24 Dec 2026, asked for by the owner).
   Used on every country page (Signals, diaspora) and on /markets/. African countries come
   first in the list, then the currencies most used, then every other country the rate feed
   covers. Type in either box and the other follows; commas appear while typing, and an
   amount in the millions is also said in words. Rates are per US dollar, from the page. */
(function () {
  'use strict';
  if (window.ASJ_CONVERTER) return;

  // country:currency. Western Sahara uses the Moroccan dirham. North Korea is the one UN
  // member missing: the feed has no rate for it.
  var AFRICA = 'DZ:DZD AO:AOA BJ:XOF BW:BWP BF:XOF BI:BIF CV:CVE CM:XAF CF:XAF TD:XAF KM:KMF CG:XAF CD:CDF CI:XOF DJ:DJF EG:EGP GQ:XAF ER:ERN SZ:SZL ET:ETB GA:XAF GM:GMD GH:GHS GN:GNF GW:XOF KE:KES LS:LSL LR:LRD LY:LYD MG:MGA MW:MWK ML:XOF MR:MRU MU:MUR MA:MAD MZ:MZN NA:NAD NE:XOF NG:NGN RW:RWF ST:STN SN:XOF SC:SCR SL:SLE SO:SOS ZA:ZAR SS:SSP SD:SDG TZ:TZS TG:XOF TN:TND UG:UGX EH:MAD ZM:ZMW ZW:ZWG';
  var MOST_USED = 'USD EUR GBP CNY AED SAR INR CAD';
  var WORLD = 'AD:EUR AT:EUR BE:EUR BG:EUR CY:EUR DE:EUR EE:EUR ES:EUR FI:EUR FR:EUR GR:EUR HR:EUR IE:EUR IT:EUR LT:EUR LU:EUR LV:EUR MC:EUR ME:EUR MT:EUR NL:EUR PT:EUR SI:EUR SK:EUR SM:EUR VA:EUR XK:EUR ' +
    'AL:ALL AM:AMD AZ:AZN BA:BAM BY:BYN CH:CHF LI:CHF CZ:CZK DK:DKK GB:GBP GE:GEL HU:HUF IS:ISK MD:MDL MK:MKD NO:NOK PL:PLN RO:RON RS:RSD RU:RUB SE:SEK TR:TRY UA:UAH ' +
    'AE:AED AF:AFN BD:BDT BH:BHD BN:BND BT:BTN CN:CNY HK:HKD ID:IDR IL:ILS IN:INR IQ:IQD IR:IRR JO:JOD JP:JPY KG:KGS KH:KHR KR:KRW KW:KWD KZ:KZT LA:LAK LB:LBP LK:LKR MM:MMK MN:MNT MO:MOP MV:MVR MY:MYR NP:NPR OM:OMR PH:PHP PK:PKR PS:ILS QA:QAR SA:SAR SG:SGD SY:SYP TH:THB TJ:TJS TL:USD TM:TMT TW:TWD UZ:UZS VN:VND YE:YER ' +
    'US:USD CA:CAD MX:MXN GT:GTQ BZ:BZD SV:USD HN:HNL NI:NIO CR:CRC PA:PAB CU:CUP DO:DOP HT:HTG JM:JMD TT:TTD BB:BBD BS:BSD AG:XCD DM:XCD GD:XCD KN:XCD LC:XCD VC:XCD PR:USD CO:COP VE:VES EC:USD PE:PEN BO:BOB BR:BRL PY:PYG UY:UYU AR:ARS CL:CLP GY:GYD SR:SRD AW:AWG CW:XCG BM:BMD KY:KYD ' +
    'AU:AUD NZ:NZD FJ:FJD PG:PGK SB:SBD VU:VUV WS:WST TO:TOP KI:AUD NR:AUD TV:AUD FM:USD MH:USD PW:USD NC:XPF PF:XPF';
  var KEY = 'asj:convert';

  // Option value (a country code or a currency code) to currency.
  var CCY = {};
  function pairs(text) {
    return text.split(' ').map(function (x) { var p = x.split(':'); CCY[p[0].toLowerCase()] = p[1]; return { v: p[0].toLowerCase(), cc: p[0], ccy: p[1] }; });
  }
  var africa = pairs(AFRICA), world = pairs(WORLD);
  var used = MOST_USED.split(' ').map(function (c) { CCY[c] = c; return { v: c, ccy: c }; });

  function namer(lang, type) {
    try { var d = new Intl.DisplayNames([lang || 'en', 'en'], { type: type, style: type === 'region' ? 'short' : 'long' }); return function (c) { try { return d.of(c) || c; } catch (e) { return c; } }; } catch (e) { return function (c) { return c; }; }
  }

  // What was typed, as plain digits with at most one decimal point. Commas and spaces are
  // only grouping; Arabic and Persian digits count as digits.
  function plain(text) {
    var s = String(text == null ? '' : text)
      .replace(/[\u0660-\u0669]/g, function (d) { return d.charCodeAt(0) - 0x660; })
      .replace(/[\u06f0-\u06f9]/g, function (d) { return d.charCodeAt(0) - 0x6f0; })
      .replace(/\u066b/g, '.').replace(/[^0-9.]/g, '');
    var dot = s.indexOf('.');
    var whole = (dot < 0 ? s : s.slice(0, dot)).replace(/^0+(?=\d)/, '').slice(0, 15);
    if (dot < 0) return whole;
    return (whole || '0') + '.' + s.slice(dot + 1).replace(/\./g, '').slice(0, 6);
  }
  // "50m" is fifty million and "1.5k" fifteen hundred, however it is written: 50 m, 50mn,
  // 2bn, KSh 3 million. The letter has to be a word of its own, so "5000 KES" stays five thousand.
  // Portuguese "5 mil" is five thousand, and "5 mil milhoes" five thousand million.
  function shorthand(text, lang) {
    var m = /^\D*(\d[\d.,\s]*)(k|m|mn|mil|mln|million|millions|b|bn|bln|billion|billions|thousand)(?:\s.*)?$/i.exec(String(text == null ? '' : text));
    if (!m) return '';
    var size = { k: 1e3, t: 1e3, m: 1e6, b: 1e9 }[m[2].charAt(0).toLowerCase()];
    if (lang === 'pt' && /^mil$/i.test(m[2])) size = /mil\s+mi/i.test(text) ? 1e9 : 1e3;
    var n = parseFloat(plain(m[1])) * size;
    return n > 0 && n < 1e15 ? plain(String(+n.toFixed(6))) : '';
  }
  function commas(digits) {
    var p = digits.split('.');
    return p[0].replace(/\B(?=(\d{3})+(?!\d))/g, ',') + (p.length > 1 ? '.' + p[1] : '');
  }
  function group(n, min, max) { return n.toLocaleString('en-US', { minimumFractionDigits: min, maximumFractionDigits: max }); }
  // perUsd: how many units one dollar buys. Cents mean nothing once a unit is worth pennies.
  function amount(n, perUsd) {
    if (!isFinite(n)) return '';
    if (n === 0) return '0';
    if (n < 1) return n.toLocaleString('en-US', { maximumSignificantDigits: 4, maximumFractionDigits: 12 });
    if (perUsd >= 20 && n >= 100 || Math.abs(n - Math.round(n)) < 0.005) return group(Math.round(n), 0, 0);
    return group(n, 2, 2);
  }
  // French and Portuguese readers write 1 234,5. Everything inside stays 1,234.5; opt.decimal
  // changes only what is shown and what is read back from the boxes.
  function show(text, dec) { return dec === ',' ? text.replace(/,/g, '\u00a0').replace('.', ',') : text; }
  function typed(text, dec, pasted) {
    if (dec !== ',') return text;
    // "1,234.50" pasted from an English page: the later mark is the decimal one.
    if (pasted && text.indexOf(',') >= 0 && text.lastIndexOf('.') > text.lastIndexOf(',')) return text.replace(/,/g, '');
    return pasted && text.indexOf(',') >= 0 ? text.replace(/\./g, '').replace(',', '.') : text.replace(/,/g, '.');
  }
  function rate(n) { return n >= 1000 ? group(n, 0, 0) : n >= 1 ? group(n, 2, 2) : n.toLocaleString('en-US', { maximumSignificantDigits: 3, maximumFractionDigits: 12 }); }
  function convert(n, from, to, rates) { return n / rates[from] * rates[to]; }

  var CSS = '.fxc{--t:var(--text,var(--c-e8e6e3));--m:var(--text-muted,var(--c-a8a39d));--g:var(--green-bright,var(--c-66bb6a));--l:var(--rule,var(--c-2a2a2a));--b:var(--bg,var(--c-131313));position:relative;max-width:520px;margin-top:14px;font-family:system-ui,-apple-system,"Segoe UI",sans-serif;text-align:start}' +
    '.fxc-row{display:grid;grid-template-columns:minmax(0,1fr) auto;align-items:center;gap:2px 10px;padding:9px 10px 7px 14px;border:1px solid var(--l);border-radius:12px;direction:ltr}' +
    '.fxc-row:focus-within{border-color:var(--g)}.fxc-row+.fxc-row,.fxc-swap+.fxc-row{margin-top:8px}' +
    '.fxc-name{grid-column:1;font:500 13px/1.3 system-ui,-apple-system,"Segoe UI",sans-serif;color:var(--m);overflow:hidden;text-overflow:ellipsis;white-space:nowrap}' +
    '.fxc .fxc-amt{grid-column:1;width:100%;min-width:0;min-height:36px;height:36px;padding:0;margin:0;border:0;border-radius:0;outline:0;background:none;color:var(--t);font:650 20px/1.2 system-ui,-apple-system,"Segoe UI",sans-serif!important;font-variant-numeric:tabular-nums;letter-spacing:0;-webkit-appearance:none;appearance:none}' +
    '.fxc .fxc-amt.is-long{font-size:16px!important}.fxc .fxc-amt.is-longer{font-size:13px!important}' +
    '.fxc-pick{grid-column:2;grid-row:1/3;position:relative;display:inline-flex;align-items:center;gap:7px;min-width:78px;min-height:44px;padding:0 12px;border:1px solid var(--l);border-radius:999px;color:var(--t);font:650 15px/1 system-ui,-apple-system,"Segoe UI",sans-serif;box-sizing:border-box;justify-content:center;cursor:pointer}' +
    '.fxc-pick::after{content:"";width:6px;height:6px;margin-top:-3px;border-right:2px solid var(--m);border-bottom:2px solid var(--m);transform:rotate(45deg)}' +
    '.fxc-pick:focus-within{outline:2px solid var(--g);outline-offset:1px}' +
    '.fxc-pick select{position:absolute;inset:0;width:100%;height:100%;margin:0;opacity:0;cursor:pointer;font-size:16px;background:var(--b);color:var(--t)}' +
    '.fxc-pick option,.fxc-pick optgroup{background:var(--b);color:var(--t)}' +
    '.fxc-swap{position:absolute;z-index:1;right:112px;width:44px;height:44px;margin-top:-18px;padding:0;border:0;background:none;color:var(--g);cursor:pointer}' +
    '.fxc-swap span{display:flex;align-items:center;justify-content:center;width:34px;height:34px;margin:5px;border:1px solid var(--l);border-radius:50%;background:var(--b);box-sizing:border-box}' +
    '.fxc-swap:focus-visible{outline:2px solid var(--g);border-radius:50%}' +
    '.fxc-swap:hover span{border-color:var(--g)}' +
    '#cv-panel-signals .fxc p,.fxc p{margin:9px 2px 0;font:500 15px/1.45 system-ui,-apple-system,"Segoe UI",sans-serif!important;color:var(--m);font-variant-numeric:tabular-nums}' +
    '#cv-panel-signals .fxc .fxc-say,.fxc .fxc-say{color:var(--g);font-weight:650!important}.fxc-say:empty{display:none}.fxc-rate span{white-space:nowrap}';

  function mount(el, opt) {
    if (!el) return null;
    if (!document.getElementById('fxc-css')) {
      var st = document.createElement('style'); st.id = 'fxc-css'; st.textContent = CSS; document.head.appendChild(st);
    }
    var t = opt.word || function (w) { return w; }, names = opt.names || {}, lang = opt.lang || 'en', dec = opt.decimal, gap = dec === ',' ? '\u00a0' : ',';
    var region = namer(lang, 'region'), money = namer(lang, 'currency');
    var local = CCY[opt.local] ? opt.local : 'ng';
    var esc = function (s) { return String(s).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); };
    var rates = function () { return Object.assign({ USD: 1 }, opt.rates() || {}); };
    var ok = function (r, c) { return isFinite(r[c]) && r[c] > 0; };
    var code = function (v) { return CCY[v]; };

    var saved = {};
    try { saved = JSON.parse(localStorage.getItem(KEY) || '{}') || {}; } catch (e) { saved = {}; }
    // "local" stands for the page's own country, so a reader who converts shillings into
    // dollars on Kenya's page converts naira into dollars on Nigeria's.
    var state = { v: [saved.a || 'USD', saved.b || 'local'].map(function (x) { return x === 'local' ? local : x; }), side: saved.side === 1 ? 1 : 0, n: plain(saved.n) || '' };
    if (!state.n) { var old = NaN; try { old = parseFloat(localStorage.getItem('asj:send-amount')); } catch (e) { /* private mode */ } state.n = isFinite(old) && old > 0 ? plain(old) : '200'; }

    function settle(first) {
      var r = rates();
      state.v = state.v.map(function (v) { return CCY[v] && ok(r, CCY[v]) ? v : ok(r, CCY[local]) ? local : 'USD'; });
      if (first && state.v.indexOf(local) < 0 && opt.local) state.v[state.v[0] === 'USD' ? 1 : 0] = local;
      if (code(state.v[0]) === code(state.v[1])) state.v[state.v[0] === local ? 1 : 0] = code(local) === 'USD' ? 'EUR' : 'USD';
    }
    settle(true);

    var row = function (i) {
      return '<div class="fxc-row"><span class="fxc-name"></span><input class="fxc-amt" type="text" inputmode="decimal" autocomplete="off" spellcheck="false" enterkeyhint="done">' +
        '<label class="fxc-pick"><span class="fxc-code" aria-hidden="true"></span><select data-i="' + i + '" aria-label="' + esc(t('Currency')) + '"></select></label></div>';
    };
    el.innerHTML = '<div class="fxc" role="group" aria-label="' + esc(t('Currency converter')) + '">' + row(0) +
      '<button type="button" class="fxc-swap" aria-label="' + esc(t('Swap')) + '" title="' + esc(t('Swap')) + '"><span aria-hidden="true"><svg width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M5 13V3M2.5 5.5 5 3l2.5 2.5M11 3v10M8.5 10.5 11 13l2.5-2.5"/></svg></span></button>' + row(1) +
      '<p class="fxc-rate"></p><p class="fxc-say" aria-live="polite"></p></div>';
    var box = el.firstChild, amts = box.querySelectorAll('.fxc-amt'), sels = box.querySelectorAll('select'),
      codes = box.querySelectorAll('.fxc-code'), labels = box.querySelectorAll('.fxc-name'), listed = '';

    function options() {
      var r = rates();
      var has = Object.keys(r).filter(function (c) { return ok(r, c); }).sort().join();
      if (has === listed) return;
      listed = has;
      var byName = function (list) {
        return list.filter(function (x) { return ok(r, x.ccy); })
          .map(function (x) { return { v: x.v, ccy: x.ccy, name: names[x.v] || region(x.cc) }; })
          .sort(function (a, b) { return a.name.localeCompare(b.name, lang); });
      };
      var html = [['African countries', byName(africa)],
        ['Most used', used.filter(function (x) { return ok(r, x.ccy); }).map(function (x) { return { v: x.v, ccy: x.ccy, name: money(x.ccy) }; })],
        ['Other countries', byName(world)]].filter(function (g) { return g[1].length; }).map(function (g) {
        return '<optgroup label="' + esc(t(g[0])) + '">' + g[1].map(function (x) { return '<option value="' + x.v + '">' + esc(x.name) + ' \u00b7 ' + x.ccy + '</option>'; }).join('') + '</optgroup>';
      }).join('');
      sels.forEach(function (s) { s.innerHTML = html; });
    }
    function big(n, ccy) {
      try { return new Intl.NumberFormat(lang, { notation: 'compact', compactDisplay: 'long', maximumFractionDigits: 2, numberingSystem: 'latn' }).format(n) + ' ' + ccy; } catch (e) { return group(n, 0, 0) + ' ' + ccy; }
    }
    function draw() {
      var r = rates(), c = state.v.map(code), i = state.side, j = 1 - i, n = parseFloat(state.n);
      var out = isFinite(n) ? convert(n, c[i], c[j], r) : NaN;
      var mine = show(commas(state.n), dec);
      if (amts[i].value !== mine) amts[i].value = mine;
      amts[j].value = show(amount(out, r[c[j]]), dec);
      state.v.forEach(function (v, k) {
        sels[k].value = v;
        codes[k].textContent = c[k];
        labels[k].textContent = money(c[k]);
        amts[k].setAttribute('aria-label', money(c[k]));
        amts[k].placeholder = '0';
        amts[k].classList.toggle('is-long', amts[k].value.length > 15);
        // Only a result gets this long: 15 digits can be typed.
        amts[k].classList.toggle('is-longer', amts[k].value.length > 19);
      });
      var both = i ? [out, n] : [n, out];
      box.querySelector('.fxc-say').textContent = isFinite(out) && Math.max(n, out) >= 1e6 ? big(both[0], c[0]) + ' = ' + big(both[1], c[1]) : '';
      box.querySelector('.fxc-rate').innerHTML = '<span dir="ltr">1 ' + c[0] + ' = ' + show(rate(convert(1, c[0], c[1], r)), dec) + ' ' + c[1] + '</span> \u00b7 <span dir="ltr">1 ' + c[1] + ' = ' + show(rate(convert(1, c[1], c[0], r)), dec) + ' ' + c[0] + '</span>';
    }
    function save() {
      var token = function (v) { return v === local && opt.local ? 'local' : v; };
      try { localStorage.setItem(KEY, JSON.stringify({ a: token(state.v[0]), b: token(state.v[1]), side: state.side, n: state.n })); } catch (e) { /* private mode */ }
    }

    amts.forEach(function (input, k) {
      input.addEventListener('input', function (event) {
        var raw = input.value, at = input.selectionStart == null ? raw.length : input.selectionStart;
        raw = typed(raw, dec, event.inputType === 'insertFromPaste');
        // A comma that was just typed is a decimal point on many keyboards ("12,5").
        if ((event.data === ',' || event.data === '\u066b') && at > 0 && raw.indexOf('.') < 0) raw = raw.slice(0, at - 1) + '.' + raw.slice(at);
        var before = plain(raw.slice(0, at) + '').length;
        // "50." has its point kept by plain(); a leading zero it adds moves the caret by one.
        var whole = shorthand(raw, lang);
        state.side = k; state.n = whole || plain(raw);
        draw(); save();
        var text = input.value, pos = 0;
        if (whole) before = text.length;
        while (before > 0 && pos < text.length) { if (text[pos] !== gap) before--; pos++; }
        if (document.activeElement === input) try { input.setSelectionRange(pos, pos); } catch (e) { /* not a text caret */ }
      });
      // A tap on a box selects the old amount, so typing replaces it. The browser puts its
      // caret down between focus and click, so it is selected again on click - never later,
      // when the reader may already be typing.
      var fresh = false;
      input.addEventListener('focus', function () { fresh = true; input.select(); });
      input.addEventListener('click', function () { if (fresh) input.select(); fresh = false; });
      input.addEventListener('input', function () { fresh = false; });
      input.addEventListener('keydown', function (event) { if (event.key === 'Enter') input.blur(); });
    });
    sels.forEach(function (s, k) {
      s.addEventListener('change', function () {
        var was = state.v[k];
        // Picking the currency already in the other box swaps the two.
        if (code(s.value) === code(state.v[1 - k])) state.v[1 - k] = was;
        state.v[k] = s.value;
        draw(); save();
      });
    });
    box.querySelector('.fxc-swap').addEventListener('click', function () {
      state.v.reverse();
      if (state.side) { state.n = plain(typed(amts[0].value, dec)); state.side = 0; }
      draw(); save();
    });
    options(); draw();
    return { el: el, local: opt.local, update: function () { var v = state.v.join(); options(); settle(); if (v !== state.v.join()) save(); draw(); } };
  }

  window.ASJ_CONVERTER = { mount: mount, plain: plain, shorthand: shorthand, commas: commas, amount: amount, convert: convert, currencies: CCY, africa: africa.length };
}());
