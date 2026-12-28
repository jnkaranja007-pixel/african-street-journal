/* About / Privacy / Contact / Corrections open in a small in-site sheet instead of
   navigating away. The links stay real hrefs (/about/ etc.), so without JavaScript, or
   with a modifier-click, they still go to the standalone pages. Deep-linkable: #about. */
(function () {
  'use strict';
  var PAGES = { about: 'About', privacy: 'Privacy', terms: 'Terms of use', contact: 'Contact', corrections: 'Corrections', methods: 'How we check our figures' };
  var css = '.ip-back{position:fixed;inset:0;z-index:1000;background:rgba(0,0,0,.55);display:flex;align-items:center;justify-content:center;opacity:0;transition:opacity .18s}' +
    '.ip-back.ip-on{opacity:1}' +
    '.ip{position:relative;width:min(560px,calc(100vw - 32px));max-height:min(80vh,720px);overflow:auto;background:var(--c-161616,var(--surface,#171717));border:1px solid var(--c-2a2a2a,var(--rule,#2a2a2a));color:var(--c-e8e6e3,var(--text,#e8e6e3));padding:28px 28px 24px;box-shadow:0 24px 64px rgba(0,0,0,.5);transform:translateY(8px);transition:transform .2s;font:15.5px/1.65 system-ui,-apple-system,"Segoe UI",sans-serif;text-align:left}' +
    '.ip-back.ip-on .ip{transform:none}' +
    '.ip h2{margin:0 0 14px;font:700 30px/1.1 "Playfair Display","Playfair","Playfair Georgia","Playfair Noto",Georgia,serif;color:var(--c-f2f0ed,var(--text,#f2f0ed))}' +
    '.ip h3{margin:20px 0 6px;font:700 18px/1.3 "Playfair Display","Playfair","Playfair Georgia","Playfair Noto",Georgia,serif;color:var(--c-f2f0ed,var(--text,#f2f0ed))}' +
    '.ip *{text-transform:none;letter-spacing:normal}.ip p,.ip li{font:inherit;color:var(--c-c9c5c0,var(--text-body,#c9c5c0));margin:0 0 10px}.ip ul{padding-left:20px;margin:0 0 10px}.ip a{color:var(--c-66bb6a,var(--green-bright,#66bb6a))}' +
    '.ip-x{position:absolute;top:10px;right:10px;width:40px;height:40px;border:0;background:none;color:var(--c-a8a39d,var(--text-muted,#a8a39d));font:22px/1 system-ui;cursor:pointer}' +
    '.ip-x:hover,.ip-x:focus-visible{color:var(--c-f2f0ed,var(--text,#fff));outline:2px solid var(--c-66bb6a,var(--green-bright,#66bb6a));outline-offset:-4px}' +
    '.ip .ip-full{display:inline-block;letter-spacing:.12em;text-transform:uppercase;margin-top:8px;font:700 11px/1 ui-monospace,Consolas,monospace;letter-spacing:.12em;text-transform:uppercase;text-decoration:none}' +
    '@media (max-width:640px){.ip-back{align-items:flex-end}.ip{width:100%;max-height:85vh;border-radius:14px 14px 0 0;border-bottom:0;transform:translateY(100%);padding:30px 20px 28px}.ip-back.ip-on .ip{transform:none}}' +
    '@media (prefers-reduced-motion:reduce){.ip-back,.ip{transition:none}}';
  var MENU_CSS = ".asj-info{position:relative;display:inline-block;text-transform:uppercase}.asj-info>summary{list-style:none;display:inline-flex;align-items:center;gap:6px;cursor:pointer;font-size:max(12px,1em);min-height:32px;color:var(--c-8f8a83,var(--text-dim,#8f8a83));padding:4px 0;white-space:nowrap;-webkit-user-select:none;user-select:none}.asj-info>summary::-webkit-details-marker{display:none}.asj-info>summary::marker{content:''}.asj-info>summary::after{content:'';width:5px;height:5px;border-right:1.5px solid currentColor;border-bottom:1.5px solid currentColor;transform:translateY(-2px) rotate(45deg);transition:transform .18s}.asj-info[open]>summary::after{transform:translateY(1px) rotate(225deg)}.asj-info>summary:hover,.asj-info>summary:focus-visible,.asj-info[open]>summary{color:var(--c-66bb6a,var(--green-bright,#66bb6a));outline:none}.asj-info>summary:focus-visible{outline:2px solid var(--c-66bb6a,var(--green-bright,#66bb6a));outline-offset:3px}.asj-info-menu{position:absolute;top:calc(100% + 8px);left:0;z-index:2000;min-width:180px;max-width:calc(100vw - 24px);display:flex;flex-direction:column;background:var(--c-161616,var(--surface,#161616));border:1px solid var(--c-2c2c2c,var(--rule,#2c2c2c));border-radius:4px;box-shadow:0 12px 32px rgba(0,0,0,.55);padding:6px 0;text-align:left}.asj-info-menu a,.asj-info-menu a:visited{display:block;padding:14px 16px;color:var(--c-cfcbc6,var(--text-muted,#cfcbc6));text-decoration:none;border:0;font:700 12px/1.2 ui-monospace,SFMono-Regular,Consolas,monospace;letter-spacing:.14em;text-transform:uppercase;white-space:nowrap}.asj-info-menu a:hover,.asj-info-menu a:focus-visible{background:var(--c-1f241f,var(--surface-raised,#1f241f));color:var(--c-66bb6a,var(--green-bright,#66bb6a));outline:none}.asj-info--right{margin-left:auto;padding-left:10px}.asj-info--right .asj-info-menu{left:auto;right:0}";
  if (!document.getElementById('asj-info-style')) { var ms = document.createElement('style'); ms.id = 'asj-info-style'; ms.textContent = MENU_CSS; (document.head || document.documentElement).appendChild(ms); }
  var cache = {}, home = {}, back = null, lastFocus = null, openSlug = '';

  function load(slug) {
    if (cache[slug]) return Promise.resolve(cache[slug]);
    // About is written in every language (24 Dec 2026); the others are in English only.
    var L = window.ASJ_LANG, own = slug === 'about' && L && L.path && L.code !== 'en' ? '/' + L.path + '/about/' : '';
    var get = function (url) {
      return fetch(url, { credentials: 'same-origin' }).then(function (r) {
        if (!r.ok) throw new Error(r.status); return r.text();
      });
    };
    return (own ? get(own).catch(function () { own = ''; return get('/' + slug + '/'); }) : get('/' + slug + '/')).then(function (html) {
      var doc = new DOMParser().parseFromString(html, 'text/html');
      var h1 = doc.querySelector('h1'), title = document.getElementById('ip-title');
      if (own && h1 && title && openSlug === slug) title.textContent = h1.textContent;
      var wrap = own && h1 ? h1.parentNode : doc.querySelector('.wrap') || doc.body;
      var out = document.createElement('div');
      var started = false;
      Array.prototype.forEach.call(wrap.children, function (el) {
        if (el.tagName === 'H1') { started = true; return; }
        if (!started || el.tagName === 'FOOTER') return;
        var c = el.cloneNode(true);
        if (c.tagName === 'H2') { var h = document.createElement('h3'); h.innerHTML = c.innerHTML; c = h; }
        out.appendChild(c);
      });
      if (own) home[slug] = own;
      return (cache[slug] = out.innerHTML);
    });
  }

  function focusables() { return back ? back.querySelectorAll('a[href],button,[tabindex]:not([tabindex="-1"])') : []; }

  function close(fromPop) {
    if (!back) return;
    var b = back; back = null; openSlug = '';
    b.classList.remove('ip-on');
    setTimeout(function () { b.remove(); }, 200);
    document.removeEventListener('keydown', onKey, true);
    if (!fromPop && location.hash.slice(1) in PAGES) history.back();
    if (lastFocus && lastFocus.focus) lastFocus.focus();
  }

  function onKey(e) {
    if (e.key === 'Escape') { e.preventDefault(); close(false); return; }
    if (e.key !== 'Tab') return;
    var f = focusables(); if (!f.length) return;
    var first = f[0], last = f[f.length - 1];
    if (e.shiftKey && document.activeElement === first) { e.preventDefault(); last.focus(); }
    else if (!e.shiftKey && document.activeElement === last) { e.preventDefault(); first.focus(); }
  }

  function open(slug, push) {
    if (!(slug in PAGES)) return;
    if (openSlug === slug) return;
    if (back) close(true);
    if (!document.getElementById('ip-style')) { var st = document.createElement('style'); st.id = 'ip-style'; st.textContent = css; document.head.appendChild(st); }
    lastFocus = document.activeElement;
    openSlug = slug;
    back = document.createElement('div');
    back.className = 'ip-back';
    back.innerHTML = '<div class="ip" role="dialog" aria-modal="true" aria-labelledby="ip-title"><button class="ip-x" type="button" aria-label="Close">&times;</button>' +
      '<h2 id="ip-title">' + PAGES[slug] + '</h2><div class="ip-body"><p>Loading&hellip;</p></div></div>';
    document.body.appendChild(back);
    var b = back;
    requestAnimationFrame(function () { b.classList.add('ip-on'); });
    b.addEventListener('click', function (e) { if (e.target === b) close(false); });
    b.querySelector('.ip-x').addEventListener('click', function () { close(false); });
    document.addEventListener('keydown', onKey, true);
    b.querySelector('.ip-x').focus();
    if (push) history.pushState({ ip: slug }, '', '#' + slug);
    load(slug).then(function (html) {
      if (back !== b) return;
      b.querySelector('.ip-body').innerHTML = html + '<a class="ip-full" href="' + (home[slug] || '/' + slug + '/') + '"><span>Open as a page</span> &rarr;</a>';
    }).catch(function () { location.href = '/' + slug + '/'; });
  }

  function closeMenus(except) {
    Array.prototype.forEach.call(document.querySelectorAll('details.asj-info[open], details.asj-lang[open]'), function (d) { if (d !== except) d.removeAttribute('open'); });
  }
  document.addEventListener('click', function (e) {
    // A tap on a menu's own button is left to the browser, which opens or closes it;
    // closing it here as well made the browser open it again (Dec 2026). Heard on the way
    // down (capture), so no button can keep a tap from closing an open menu.
    var own = e.target.closest && e.target.closest('details.asj-info > summary, details.asj-lang > summary');
    var inside = e.target.closest && e.target.closest('.asj-info-menu, .asj-lang-menu');
    if (!inside) closeMenus(own ? own.parentNode : null);
  }, true);
  document.addEventListener('click', function (e) {
    if (e.target.closest && e.target.closest('.asj-info-menu, .asj-lang-menu')) closeMenus(null);
    if (e.defaultPrevented || e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey) return;
    var a = e.target.closest && e.target.closest('a[href]');
    if (!a || a.closest('.ip')) return;
    var u; try { u = new URL(a.getAttribute('href'), location.href); } catch (err) { return; }
    var sameSite = u.origin === location.origin || /(^|\.)africanstreetjournal\.com$/.test(u.hostname);
    var m = sameSite && u.pathname.match(/^\/(about|privacy|terms|contact|corrections|methods)\/?$/);
    if (!m || u.hash) return;
    if (location.pathname === '/' + m[1] + '/') return;
    e.preventDefault();
    open(m[1], true);
  });
  document.addEventListener('keydown', function (e) {
    if (e.key !== 'Escape' || back) return;
    var d = document.querySelector('details.asj-info[open], details.asj-lang[open]');
    if (d) { d.removeAttribute('open'); d.querySelector('summary').focus(); }
  });
  window.addEventListener('popstate', function () {
    var h = location.hash.slice(1);
    if (h in PAGES) open(h, false); else close(true);
  });
  var h0 = location.hash.slice(1);
  if (h0 in PAGES) open(h0, false);
}());

/* readability-v2: show ISO dates (2026-10-21) as "21 Oct 2026" in visible text only.
   Machine-readable values (datetime attrs, JSON-LD, URLs, inputs) are untouched. */
(function () {
  var M = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  var RE = /\b(20\d\d)-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])\b(?!T)/g;
  function fix(s) { return s.replace(RE, function (_, y, m, d) { return (+d) + ' ' + M[+m - 1] + ' ' + y; }); }
  var SKIP = { SCRIPT: 1, STYLE: 1, TEXTAREA: 1, INPUT: 1, CODE: 1, PRE: 1, NOSCRIPT: 1 };
  function walk(root) {
    if (!root) return;
    if (root.nodeType === 3) { if (RE.test(root.nodeValue)) { RE.lastIndex = 0; root.nodeValue = fix(root.nodeValue); } RE.lastIndex = 0; return; }
    if (root.nodeType !== 1 || SKIP[root.nodeName]) return;
    var w = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, null), n, list = [];
    while ((n = w.nextNode())) { var p = n.parentNode; if (p && !SKIP[p.nodeName] && /20\d\d-\d\d-\d\d/.test(n.nodeValue)) list.push(n); }
    list.forEach(function (t) { var v = fix(t.nodeValue); if (v !== t.nodeValue) t.nodeValue = v; });
  }
  function start() {
    walk(document.body);
    new MutationObserver(function (ms) { ms.forEach(function (m) { if (m.type === 'characterData') walk(m.target); else m.addedNodes.forEach(walk); }); })
      .observe(document.body, { childList: true, subtree: true, characterData: true });
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start); else start();
}());

/* Follow-channel slot: WhatsApp / Telegram channel and email-digest links appear in every
   About menu only once a URL is set in data/channels.json. Empty values render nothing. */
(function () {
  'use strict';
  var LABELS = { whatsapp: 'WhatsApp channel', telegram: 'Telegram channel', email: 'Daily email' };
  function ok(u) { return typeof u === 'string' && /^https:\/\/[^\s"<>]+$/.test(u); }
  fetch('/data/channels.json', { credentials: 'same-origin' }).then(function (r) { return r.ok ? r.json() : {}; }).then(function (cfg) {
    var keys = Object.keys(LABELS).filter(function (k) { return ok(cfg && cfg[k]); });
    if (!keys.length) return;
    Array.prototype.forEach.call(document.querySelectorAll('.asj-info-menu'), function (menu) {
      keys.forEach(function (k) {
        var a = document.createElement('a');
        a.href = cfg[k]; a.target = '_blank'; a.rel = 'noopener'; a.textContent = LABELS[k]; a.dataset.channel = k;
        menu.insertBefore(a, menu.querySelector('.asj-theme'));
      });
    });
  }).catch(function () {});
})();

/* theme-v1: a Light / Dark switch at the end of every About menu. The page head sets
   data-theme before first paint (the reader's choice in localStorage asj:theme, or light by
   default); this only changes it and remembers the choice. Pages that draw on a
   canvas (the home map) listen for asj:themechange and repaint. */
(function () {
  'use strict';
  var KEY = 'asj:theme';
  function current() { return document.documentElement.getAttribute('data-theme') === 'light' ? 'light' : 'dark'; }
  function label(btn) {
    var next = current() === 'light' ? 'dark' : 'light';
    btn.textContent = next === 'light' ? 'Light theme' : 'Dark theme';
    btn.setAttribute('aria-label', 'Switch to the ' + next + ' theme');
  }
  function apply(theme) {
    document.documentElement.setAttribute('data-theme', theme);
    var meta = document.querySelector('meta[name="theme-color"]');
    if (meta) meta.setAttribute('content', theme === 'light' ? '#f5f2eb' : '#131313');
    try { localStorage.setItem(KEY, theme); } catch (e) {}
    Array.prototype.forEach.call(document.querySelectorAll('.asj-theme'), label);
    try { window.dispatchEvent(new CustomEvent('asj:themechange', { detail: { theme: theme } })); } catch (e) {}
  }
  function add() {
    if (!document.getElementById('asj-theme-style')) {
      var st = document.createElement('style');
      st.id = 'asj-theme-style';
      st.textContent = '.asj-info-menu .asj-theme{display:block;width:100%;padding:14px 16px;margin:4px 0 0;border:0;border-top:1px solid var(--c-2c2c2c,var(--rule,#2c2c2c));background:none;color:var(--c-cfcbc6,var(--text-muted,#cfcbc6));text-align:left;cursor:pointer;font:700 12px/1.2 ui-monospace,SFMono-Regular,Consolas,monospace;letter-spacing:.14em;text-transform:uppercase;white-space:nowrap}' +
        '.asj-info-menu .asj-theme:hover,.asj-info-menu .asj-theme:focus-visible{background:var(--c-1f241f,var(--surface-raised,#1f241f));color:var(--c-66bb6a,var(--green-bright,#66bb6a));outline:none}';
      (document.head || document.documentElement).appendChild(st);
    }
    Array.prototype.forEach.call(document.querySelectorAll('.asj-info-menu'), function (menu) {
      if (menu.querySelector('.asj-theme')) return;
      var b = document.createElement('button');
      b.type = 'button';
      b.className = 'asj-theme';
      label(b);
      b.addEventListener('click', function (e) {
        e.preventDefault();
        apply(current() === 'light' ? 'dark' : 'light');
      });
      menu.appendChild(b);
    });
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', add); else add();
}());

/* report-v1: the site has no server to send errors to, so it keeps the last few script
   errors on the reader's own device (localStorage asj:errors, never sent anywhere by
   itself) and adds "Report a problem" to every About menu. That opens the reader's mail
   app with the page address, the site version, the browser and those errors filled in;
   the reader sees everything before choosing to send it. */
(function () {
  'use strict';
  var KEY = 'asj:errors';
  var MAX = 8;
  function read() { try { return JSON.parse(localStorage.getItem(KEY) || '[]') || []; } catch (e) { return []; } }
  function note(message, where) {
    message = String(message || '').slice(0, 200);
    if (!message) return;
    try {
      var list = read();
      var last = list[list.length - 1];
      if (last && last.m === message) { last.n = (last.n || 1) + 1; last.t = new Date().toISOString(); }
      else list.push({ t: new Date().toISOString(), m: message, w: String(where || '').slice(0, 120), p: location.pathname + location.search.slice(0, 60) });
      localStorage.setItem(KEY, JSON.stringify(list.slice(-MAX)));
    } catch (e) {}
  }
  window.addEventListener('error', function (e) {
    if (!e || !e.message) return;
    note(e.message, (e.filename || '').replace(location.origin, '') + ':' + (e.lineno || 0) + ':' + (e.colno || 0));
  });
  window.addEventListener('unhandledrejection', function (e) {
    var r = e && e.reason;
    note('Unhandled: ' + (r && (r.message || r.name) || String(r)), r && r.stack ? String(r.stack).split('\n')[1] : '');
  });
  function version() {
    if (window.ASJ_ASSET_VERSION) return 'v' + window.ASJ_ASSET_VERSION;
    var s = document.querySelector('script[src*="info-panel."]');
    var m = s && /[?&]v=([\w.]+)/.exec(s.getAttribute('src') || '');
    return m ? 'info-panel v' + m[1] : 'unknown';
  }
  function body() {
    var theme = document.documentElement.getAttribute('data-theme') || '';
    var lines = [
      'What went wrong (what you did, what you expected, what happened):',
      '', '', '',
      '--- Filled in by the site; delete anything you would rather not send ---',
      'Page: ' + location.href.split('#')[0].slice(0, 200) + (location.hash ? location.hash.slice(0, 40) : ''),
      'Version: ' + version(),
      'Screen: ' + window.innerWidth + 'x' + window.innerHeight + ' @' + (window.devicePixelRatio || 1) + ', ' + theme + ' theme',
      'Browser: ' + navigator.userAgent.slice(0, 180),
      'Time: ' + new Date().toISOString()
    ];
    var errs = read();
    lines.push(errs.length ? 'Recent errors on this device:' : 'Recent errors on this device: none');
    errs.slice(-5).forEach(function (x) { lines.push('- ' + x.t.slice(0, 16) + ' ' + x.m + (x.n > 1 ? ' (x' + x.n + ')' : '') + (x.w ? ' @ ' + x.w : '') + ' on ' + x.p); });
    return lines.join('\n');
  }
  function add() {
    Array.prototype.forEach.call(document.querySelectorAll('.asj-info-menu'), function (menu) {
      if (menu.querySelector('.asj-report')) return;
      var a = document.createElement('a');
      a.className = 'asj-report';
      a.href = 'mailto:hello@africanstreetjournal.com';
      a.textContent = 'Report a problem';
      a.addEventListener('click', function () {
        a.href = 'mailto:hello@africanstreetjournal.com?subject=' + encodeURIComponent('Problem on the site (' + version() + ')') + '&body=' + encodeURIComponent(body());
      });
      menu.insertBefore(a, menu.querySelector('.asj-theme'));
    });
  }
  window.ASJ_ERRORS = { list: read, clear: function () { try { localStorage.removeItem(KEY); } catch (e) {} } };
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', add); else add();
}());

/* menu-v3 (24 Dec 2026): the top bar. Computers name the sections (Markets, Week ahead,
   Countries) beside About; phones have one Menu button with everything, in two groups:
   what there is to read, and the paper itself. The builders and index.html write this into
   each page; a page built before then (kept stories from October on) is given it here, and
   its footer's open country lists are folded by region as the builders now write them. */
(function () {
  'use strict';
  var english = (document.documentElement.getAttribute('lang') || 'en').slice(0, 2) === 'en';
  function bring() {
    // Menu first, then the language, in every edition.
    Array.prototype.forEach.call(document.querySelectorAll('.masthead > .asj-lang + .asj-info'), function (info) {
      info.parentNode.insertBefore(info, info.previousElementSibling);
    });
    if (!english) return;
    Array.prototype.forEach.call(document.querySelectorAll('.masthead > .asj-info'), function (info) {
      var menu = info.querySelector('.asj-info-menu'), sum = info.querySelector('summary');
      if (!menu || !sum || menu.querySelector('.asj-menu-h')) return;
      Array.prototype.forEach.call(menu.querySelectorAll(':scope > a'), function (a) { if (/^\/(countries|topics|week-ahead|markets|about|contact|corrections|privacy|terms|methods)\/$/.test(a.pathname)) a.remove(); });
      sum.innerHTML = '<span class="asj-w-m">Menu</span><span class="asj-w-d">About</span>';
      menu.insertAdjacentHTML('afterbegin', '<p class="asj-menu-h">Read</p><a class="asj-menu-in-bar" href="/markets/">Markets</a><a class="asj-menu-in-bar" href="/week-ahead/">Week ahead</a><a href="/topics/">Topics</a><a href="/countries/">All countries (text only)</a>' +
        '<p class="asj-menu-h">The paper</p><a href="/about/">About</a><a href="/contact/">Contact</a><a href="/corrections/">Corrections</a><a href="/privacy/">Privacy</a><a href="/terms/">Terms</a>');
      var bar = document.createElement('nav');
      bar.className = 'asj-bar'; bar.setAttribute('aria-label', 'Sections');
      bar.innerHTML = '<a href="/markets/">Markets</a><a href="/week-ahead/">Week ahead</a><a href="/countries/">Countries</a>';
      info.parentNode.insertBefore(bar, info);
      var lang = info.parentNode.querySelector('.asj-lang');
      if (lang) info.parentNode.insertBefore(lang, info.nextSibling);
    });
    Array.prototype.forEach.call(document.querySelectorAll('.site-foot .foot-regions > div'), function (div) {
      var h = div.querySelector('h2'), links = div.querySelectorAll('a');
      if (!h || !links.length) return;
      var d = document.createElement('details'), s = document.createElement('summary'), n = document.createElement('small'), list = document.createElement('div');
      s.textContent = h.textContent + ' '; n.textContent = links.length; s.appendChild(n);
      list.className = 'foot-list';
      Array.prototype.forEach.call(links, function (a) { list.appendChild(a); });
      d.appendChild(s); d.appendChild(list);
      div.parentNode.replaceChild(d, div);
    });
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', bring); else bring();
}());

/* menu-v2 (19 Nov 2026): the About menu as a compact panel, the same on every page.
   The site links sit in two columns, "Report a problem" and the theme switch share a
   row, and the paper's accounts are one row of icons. Sentence case throughout, and
   the panel scrolls rather than running off the screen if it ever grows.
   Icons: Simple Icons (CC0). Handles match data/social-config.js, which also feeds the
   static footers and sameAs. */
(function () {
  'use strict';
  var LINKS = [
    ['WhatsApp', 'whatsapp', 'https://whatsapp.com/channel/0029Vb9FDpiCRs1xMjnqBy3Q'],
    ['Telegram', 'telegram', 'https://t.me/theafricanstreetjournal'],
    ['X', 'x', 'https://x.com/thestreetafrica'],
    ['Instagram', 'instagram', 'https://www.instagram.com/theafricanstreetjournal/'],
    ['YouTube', 'youtube', 'https://www.youtube.com/@theafricanstreetjournal']
  ];
  var ICONS = {
    whatsapp: 'M17.472 14.382c-.297-.149-1.758-.867-2.03-.967-.273-.099-.471-.148-.67.15-.197.297-.767.966-.94 1.164-.173.199-.347.223-.644.075-.297-.15-1.255-.463-2.39-1.475-.883-.788-1.48-1.761-1.653-2.059-.173-.297-.018-.458.13-.606.134-.133.298-.347.446-.52.149-.174.198-.298.298-.497.099-.198.05-.371-.025-.52-.075-.149-.669-1.612-.916-2.207-.242-.579-.487-.5-.669-.51-.173-.008-.371-.01-.57-.01-.198 0-.52.074-.792.372-.272.297-1.04 1.016-1.04 2.479 0 1.462 1.065 2.875 1.213 3.074.149.198 2.096 3.2 5.077 4.487.709.306 1.262.489 1.694.625.712.227 1.36.195 1.871.118.571-.085 1.758-.719 2.006-1.413.248-.694.248-1.289.173-1.413-.074-.124-.272-.198-.57-.347m-5.421 7.403h-.004a9.87 9.87 0 01-5.031-1.378l-.361-.214-3.741.982.998-3.648-.235-.374a9.86 9.86 0 01-1.51-5.26c.001-5.45 4.436-9.884 9.888-9.884 2.64 0 5.122 1.03 6.988 2.898a9.825 9.825 0 012.893 6.994c-.003 5.45-4.437 9.884-9.885 9.884m8.413-18.297A11.815 11.815 0 0012.05 0C5.495 0 .16 5.335.157 11.892c0 2.096.547 4.142 1.588 5.945L.057 24l6.305-1.654a11.882 11.882 0 005.683 1.448h.005c6.554 0 11.89-5.335 11.893-11.893a11.821 11.821 0 00-3.48-8.413Z',
    telegram: 'M11.944 0A12 12 0 0 0 0 12a12 12 0 0 0 12 12 12 12 0 0 0 12-12A12 12 0 0 0 12 0a12 12 0 0 0-.056 0zm4.962 7.224c.1-.002.321.023.465.14a.506.506 0 0 1 .171.325c.016.093.036.306.02.472-.18 1.898-.962 6.502-1.36 8.627-.168.9-.499 1.201-.82 1.23-.696.065-1.225-.46-1.9-.902-1.056-.693-1.653-1.124-2.678-1.8-1.185-.78-.417-1.21.258-1.91.177-.184 3.247-2.977 3.307-3.23.007-.032.014-.15-.056-.212s-.174-.041-.249-.024c-.106.024-1.793 1.14-5.061 3.345-.48.33-.913.49-1.302.48-.428-.008-1.252-.241-1.865-.44-.752-.245-1.349-.374-1.297-.789.027-.216.325-.437.893-.663 3.498-1.524 5.83-2.529 6.998-3.014 3.332-1.386 4.025-1.627 4.476-1.635z',
    x: 'M18.901 1.153h3.68l-8.04 9.19L24 22.846h-7.406l-5.8-7.584-6.638 7.584H.474l8.6-9.83L0 1.154h7.594l5.243 6.932ZM17.61 20.644h2.039L6.486 3.24H4.298Z',
    instagram: 'M7.0301.084c-1.2768.0602-2.1487.264-2.911.5634-.7888.3075-1.4575.72-2.1228 1.3877-.6652.6677-1.075 1.3368-1.3802 2.127-.2954.7638-.4956 1.6365-.552 2.914-.0564 1.2775-.0689 1.6882-.0626 4.947.0062 3.2586.0206 3.6671.0825 4.9473.061 1.2765.264 2.1482.5635 2.9107.308.7889.72 1.4573 1.388 2.1228.6679.6655 1.3365 1.0743 2.1285 1.38.7632.295 1.6361.4961 2.9134.552 1.2773.056 1.6884.069 4.9462.0627 3.2578-.0062 3.668-.0207 4.9478-.0814 1.28-.0607 2.147-.2652 2.9098-.5633.7889-.3086 1.4578-.72 2.1228-1.3881.665-.6682 1.0745-1.3378 1.3795-2.1284.2957-.7632.4966-1.636.552-2.9124.056-1.2809.0692-1.6898.063-4.948-.0063-3.2583-.021-3.6668-.0817-4.9465-.0607-1.2797-.264-2.1487-.5633-2.9117-.3084-.7889-.72-1.4568-1.3876-2.1228C21.2982 1.33 20.628.9208 19.8378.6165 19.074.321 18.2017.1197 16.9244.0645 15.6471.0093 15.236-.005 11.977.0014 8.718.0076 8.31.0215 7.0301.0839m.1402 21.6932c-1.17-.0509-1.8053-.2453-2.2287-.408-.5606-.216-.96-.4771-1.3819-.895-.422-.4178-.6811-.8186-.9-1.378-.1644-.4234-.3624-1.058-.4171-2.228-.0595-1.2645-.072-1.6442-.079-4.848-.007-3.2037.0053-3.583.0607-4.848.05-1.169.2456-1.805.408-2.2282.216-.5613.4762-.96.895-1.3816.4188-.4217.8184-.6814 1.3783-.9003.423-.1651 1.0575-.3614 2.227-.4171 1.2655-.06 1.6447-.072 4.848-.079 3.2033-.007 3.5835.005 4.8495.0608 1.169.0508 1.8053.2445 2.228.408.5608.216.96.4754 1.3816.895.4217.4194.6816.8176.9005 1.3787.1653.4217.3617 1.056.4169 2.2263.0602 1.2655.0739 1.645.0796 4.848.0058 3.203-.0055 3.5834-.061 4.848-.051 1.17-.245 1.8055-.408 2.2294-.216.5604-.4763.96-.8954 1.3814-.419.4215-.8181.6811-1.3783.9-.4224.1649-1.0577.3617-2.2262.4174-1.2656.0595-1.6448.072-4.8493.079-3.2045.007-3.5825-.006-4.848-.0608M16.953 5.5864A1.44 1.44 0 1 0 18.39 4.144a1.44 1.44 0 0 0-1.437 1.4424M5.8385 12.012c.0067 3.4032 2.7706 6.1557 6.173 6.1493 3.4026-.0065 6.157-2.7701 6.1506-6.1733-.0065-3.4032-2.771-6.1565-6.174-6.1498-3.403.0067-6.156 2.771-6.1496 6.1738M8 12.0077a4 4 0 1 1 4.008 3.9921A3.9996 3.9996 0 0 1 8 12.0077',
    youtube: 'M23.498 6.186a3.016 3.016 0 0 0-2.122-2.136C19.505 3.545 12 3.545 12 3.545s-7.505 0-9.377.505A3.017 3.017 0 0 0 .502 6.186C0 8.07 0 12 0 12s0 3.93.502 5.814a3.016 3.016 0 0 0 2.122 2.136c1.871.505 9.376.505 9.376.505s7.505 0 9.377-.505a3.015 3.015 0 0 0 2.122-2.136C24 15.93 24 12 24 12s0-3.93-.502-5.814zM9.545 15.568V8.432L15.818 12l-6.273 3.568z'
  };
  var RULE = 'var(--c-2c2c2c,var(--rule,#2c2c2c))';
  var INK = 'var(--c-e8e6e3,var(--text,#e8e6e3))';
  var MUTED = 'var(--c-8f8a83,var(--text-dim,#8f8a83))';
  var HOVER_BG = 'var(--c-1f241f,var(--surface-raised,#1f241f))';
  var GREEN = 'var(--c-66bb6a,var(--green-bright,#66bb6a))';
  var SANS = "system-ui,-apple-system,'Segoe UI',sans-serif";
  var CSS =
    '.asj-info .asj-info-menu{display:grid!important;grid-template-columns:1fr 1fr;gap:2px 4px;width:min(320px,calc(100vw - 24px));min-width:0!important;max-height:calc(100vh - 96px);overflow:hidden auto;padding:8px!important;border-radius:12px!important;text-transform:none!important}' +
    '.asj-info .asj-info-menu>a,.asj-info .asj-info-menu>a:visited,.asj-info .asj-info-menu>.asj-theme{display:flex!important;align-items:center;min-height:44px;margin:0!important;padding:0 10px!important;border:0!important;border-radius:8px;background:none;color:' + INK + '!important;font:500 15px/1.25 ' + SANS + '!important;letter-spacing:0!important;text-transform:none!important;white-space:normal!important;text-align:left;width:auto!important;cursor:pointer}' +
    '.asj-info .asj-info-menu>a:hover,.asj-info .asj-info-menu>a:focus-visible,.asj-info .asj-info-menu>.asj-theme:hover,.asj-info .asj-info-menu>.asj-theme:focus-visible{background:' + HOVER_BG + '!important;color:' + GREEN + '!important;outline:none}' +
    '.asj-info .asj-info-menu>.asj-menu-h{grid-column:1 / -1;margin:8px 10px 0!important;padding:0!important;color:' + MUTED + ';font:600 13px/1.3 ' + SANS + ';letter-spacing:0;text-transform:none;max-width:none}' +
    '.asj-info .asj-info-menu>a+.asj-menu-h{margin-top:6px!important;padding-top:12px!important;border-top:1px solid ' + RULE + '}' +
    '.asj-w-d{display:none}@media (min-width:800px){.asj-w-m,.asj-info .asj-info-menu>.asj-menu-in-bar{display:none!important}.asj-w-d{display:inline}}' +
    '.asj-info .asj-info-menu>.asj-report{grid-column:1;position:relative;margin-top:9px!important;color:' + MUTED + '!important;font-size:14px!important}' +
    '.asj-info .asj-info-menu>.asj-theme{grid-column:2;margin-top:9px!important;color:' + MUTED + '!important;font-size:14px!important}' +
    '.asj-info .asj-info-menu>.asj-report::before{content:"";position:absolute;left:0;right:-200%;top:-6px;border-top:1px solid ' + RULE + '}' +
    '.asj-info .asj-info-menu>.asj-follow{grid-column:1 / -1;display:flex!important;align-items:center;gap:2px;margin:6px 0 0!important;padding:8px 2px 0 10px!important;border-top:1px solid ' + RULE + '}' +
    '.asj-info .asj-info-menu .asj-follow span{margin-right:auto;color:' + MUTED + ';font:500 14px/1 ' + SANS + ';letter-spacing:0;text-transform:none}' +
    '.asj-info .asj-info-menu .asj-follow a,.asj-info .asj-info-menu .asj-follow a:visited{display:inline-flex!important;align-items:center;justify-content:center;width:44px;height:44px;min-height:0!important;padding:0!important;border-radius:50%;color:' + MUTED + '!important}' +
    '.asj-info .asj-info-menu .asj-follow a:hover,.asj-info .asj-info-menu .asj-follow a:focus-visible{background:' + HOVER_BG + ';color:' + GREEN + '!important;outline:none}' +
    '.asj-info .asj-info-menu .asj-follow svg{width:19px;height:19px;fill:currentColor}' +
    // Tap targets of at least 44px (audit, 15 Dec 2026), without moving anything: the
    // padding grows the tappable box and the negative margin gives the space back.
    '.masthead>a.brand-lockup{padding-top:15px;padding-bottom:15px;margin-top:-15px;margin-bottom:-15px}' +
    '.masthead .asj-info>summary{min-height:44px}' +
    'footer .follow a{display:inline-block;padding:13px 8px;margin:-13px -8px}' +
    'p>a.open{display:inline-flex;align-items:center;min-height:44px;margin:6px 0 0!important}' +
    // A keyboard reader always sees where they are (night-shift report, 16 Dec 2026):
    // many controls set outline:none and only change colour on focus, which is faint
    // on the story-count button and the lead card. :focus-visible is keyboard focus
    // only, so a tap or click draws no ring. Text fields keep their own focus style.
    ':is(a,button,summary,[tabindex]):focus-visible{outline:2px solid ' + GREEN + '!important;outline-offset:2px}';
  function add() {
    var old = document.getElementById('asj-follow-style'); if (old) old.remove();
    var st = document.getElementById('asj-menu-v2');
    if (!st) { st = document.createElement('style'); st.id = 'asj-menu-v2'; st.textContent = CSS; }
    // Last in the head, so it wins over the page's own menu rules and the theme switch's.
    (document.head || document.documentElement).appendChild(st);
    Array.prototype.forEach.call(document.querySelectorAll('.asj-info-menu'), function (menu) {
      if (menu.querySelector('.asj-follow')) return;
      var row = document.createElement('div');
      row.className = 'asj-follow';
      var label = document.createElement('span');
      label.textContent = 'Follow';
      row.appendChild(label);
      LINKS.forEach(function (l) {
        var a = document.createElement('a');
        a.href = l[2]; a.target = '_blank'; a.rel = 'me noopener';
        a.title = l[0];
        a.setAttribute('aria-label', 'Follow The African Street Journal on ' + l[0]);
        a.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path d="' + ICONS[l[1]] + '"/></svg>';
        row.appendChild(a);
      });
      menu.appendChild(row);
    });
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', add); else add();
}());

// Language editions (v149), each built by scripts/build-lang-pages.ps1 under its own
// folder with the English page's address: French, Portuguese, Swahili and Arabic carry
// the whole edition; Amharic, Hausa, Somali and isiZulu carry their regions' stories.
// - One place to change language (7 Dec 2026): the language button in the masthead, written
//   into each page by the builders (scripts/lang-menu.ps1) and drawn by app.js on the
//   front page. A page built before then gets the same button here, linking to this
//   story's or country's twin when the page names one (hreflang), otherwise to that
//   edition's country page or front page, and loses the old "Languages" row in its menu
//   and "Read in" row in its footer.
// - An English story page offers its translation under the byline in the languages its
//   country reads (Swahili in Nairobi, Hausa in Kano, Arabic in Cairo, Portuguese in
//   Luanda) and in the reader's own browser language.
// - On a translated page, the menu items this file adds are given in that language, and
//   the "how does this translation read?" box under the story becomes an email to the desk.
(function () {
  var lang = (document.documentElement.getAttribute('lang') || 'en').slice(0, 2);
  var EDITIONS = [
    { code: 'fr', path: 'fr', name: 'Fran\u00e7ais', read: 'Lire en fran\u00e7ais', dir: 'ltr',
      countries: ['bf', 'bi', 'bj', 'cd', 'cf', 'cg', 'ci', 'cm', 'dj', 'dz', 'ga', 'gn', 'gq', 'km', 'ma', 'mg', 'ml', 'mr', 'mu', 'ne', 'rw', 'sc', 'sn', 'td', 'tg', 'tn'] },
    { code: 'pt', path: 'pt', name: 'Portugu\u00eas', read: 'Ler em portugu\u00eas', dir: 'ltr',
      countries: ['ao', 'mz', 'gw', 'cv', 'st', 'gq'] },
    { code: 'sw', path: 'sw', name: 'Kiswahili', read: 'Soma kwa Kiswahili', dir: 'ltr',
      countries: ['ke', 'tz', 'ug', 'rw', 'cd', 'bi'] },
    { code: 'ar', path: 'ar', name: '\u0627\u0644\u0639\u0631\u0628\u064a\u0629', read: '\u0627\u0642\u0631\u0623 \u0628\u0627\u0644\u0639\u0631\u0628\u064a\u0629', dir: 'rtl',
      countries: ['eg', 'sd', 'ly', 'tn', 'dz', 'ma', 'mr', 'eh', 'so', 'dj', 'km', 'td', 'er'] },
    { code: 'am', path: 'am', name: '\u12a0\u121b\u122d\u129b', read: '\u1260\u12a0\u121b\u122d\u129b \u12eb\u1295\u1265\u1261', dir: 'ltr', regional: true,
      countries: ['et', 'er', 'dj', 'so', 'sd', 'ss', 'ke'] },
    { code: 'ha', path: 'ha', name: 'Hausa', read: 'Karanta da Hausa', dir: 'ltr', regional: true,
      countries: ['ng', 'ne', 'gh', 'cm', 'td', 'bj'] },
    { code: 'so', path: 'soomaali', name: 'Soomaali', read: 'Ku akhri Soomaali', dir: 'ltr', regional: true,
      countries: ['so', 'dj', 'et', 'ke'] },
    { code: 'zu', path: 'zu', name: 'isiZulu', read: 'Funda ngesiZulu', dir: 'ltr', regional: true,
      countries: ['za', 'sz', 'ls', 'zw', 'bw', 'mz', 'na'] }
  ];
  var WORDS = {
    en: { languages: 'Languages' },
    fr: { languages: 'Langues', 'Search': 'Rechercher', 'Report a problem': 'Signaler un probl\u00e8me', 'Dark theme': 'Th\u00e8me sombre', 'Light theme': 'Th\u00e8me clair', 'Follow': 'Suivre', 'Saved stories': 'Articles enregistr\u00e9s', 'Listen to the news': '\u00c9couter l\u2019actualit\u00e9', 'Guess the country': 'Devinez le pays', 'Find a country': 'Trouver un pays' },
    pt: { languages: 'L\u00ednguas', 'Search': 'Pesquisar', 'Report a problem': 'Reportar um problema', 'Dark theme': 'Tema escuro', 'Light theme': 'Tema claro', 'Follow': 'Seguir', 'Saved stories': 'Not\u00edcias guardadas', 'Listen to the news': 'Ouvir as not\u00edcias', 'Guess the country': 'Adivinhe o pa\u00eds', 'Find a country': 'Encontrar um pa\u00eds' },
    sw: { languages: 'Lugha', 'Search': 'Tafuta', 'Report a problem': 'Ripoti tatizo', 'Dark theme': 'Mandhari meusi', 'Light theme': 'Mandhari meupe', 'Follow': 'Tufuate', 'Saved stories': 'Habari ulizohifadhi', 'Listen to the news': 'Sikiliza habari', 'Guess the country': 'Bashiri nchi', 'Find a country': 'Tafuta nchi' },
    ar: { languages: '\u0627\u0644\u0644\u063a\u0627\u062a', 'Search': '\u0628\u062d\u062b', 'Report a problem': '\u0627\u0644\u0625\u0628\u0644\u0627\u063a \u0639\u0646 \u0645\u0634\u0643\u0644\u0629', 'Dark theme': '\u0627\u0644\u0648\u0636\u0639 \u0627\u0644\u062f\u0627\u0643\u0646', 'Light theme': '\u0627\u0644\u0648\u0636\u0639 \u0627\u0644\u0641\u0627\u062a\u062d', 'Follow': '\u062a\u0627\u0628\u0639\u0646\u0627', 'Saved stories': '\u0627\u0644\u0623\u062e\u0628\u0627\u0631 \u0627\u0644\u0645\u062d\u0641\u0648\u0638\u0629', 'Listen to the news': '\u0627\u0633\u062a\u0645\u0639 \u0625\u0644\u0649 \u0627\u0644\u0623\u062e\u0628\u0627\u0631', 'Guess the country': '\u062e\u0645\u0651\u0646 \u0627\u0644\u0628\u0644\u062f', 'Find a country': '\u0627\u0628\u062d\u062b \u0639\u0646 \u0628\u0644\u062f' },
    am: { languages: '\u124b\u1295\u124b\u12ce\u127d', 'Search': '\u1348\u120d\u130d', 'Report a problem': '\u127d\u130d\u122d \u122a\u1356\u122d\u1275 \u12eb\u12f5\u122d\u1309', 'Dark theme': '\u1328\u1208\u121b \u1308\u133d\u1273', 'Light theme': '\u1265\u1229\u1205 \u1308\u133d\u1273', 'Follow': '\u12ed\u12a8\u1270\u1209\u1295', 'Saved stories': '\u12e8\u1270\u1240\u1218\u1321 \u12dc\u1293\u12ce\u127d', 'Listen to the news': '\u12dc\u1293\u12cd\u1295 \u12eb\u12f3\u121d\u1321', 'Guess the country': '\u12a0\u1308\u1229\u1295 \u12ed\u1308\u121d\u1271', 'Find a country': '\u1200\u1308\u122d \u1348\u120d\u130d' },
    ha: { languages: 'Harsuna', 'Search': 'Bincika', 'Report a problem': 'Bayar da rahoton matsala', 'Dark theme': 'Jigo mai duhu', 'Light theme': 'Jigo mai haske', 'Follow': 'Bi mu', 'Saved stories': 'Labaran da aka ajiye', 'Listen to the news': 'Saurari labarai', 'Guess the country': 'Gane \u0199asar', 'Find a country': 'Nemo \u0199asa' },
    so: { languages: 'Luqadaha', 'Search': 'Raadi', 'Report a problem': 'Soo sheeg dhibaato', 'Dark theme': 'Muuqaal madow', 'Light theme': 'Muuqaal iftiin', 'Follow': 'Na raac', 'Saved stories': 'Wararka la kaydiyey', 'Listen to the news': 'Dhegeyso wararka', 'Guess the country': 'Qiyaas dalka', 'Find a country': 'Raadi dal' },
    zu: { languages: 'Izilimi', 'Search': 'Sesha', 'Report a problem': 'Bika inkinga', 'Dark theme': 'Itimu emnyama', 'Light theme': 'Itimu ekhanyayo', 'Follow': 'Silandele', 'Saved stories': 'Izindaba ezilondoloziwe', 'Listen to the news': 'Lalela izindaba', 'Guess the country': 'Qagela izwe', 'Find a country': 'Thola izwe' }
  };
  var W = WORDS[lang] || WORDS.en;
  var codes = EDITIONS.map(function (e) { return e.code; });
  var paths = EDITIONS.map(function (e) { return e.path; });
  var RULE = 'var(--c-2c2c2c,var(--rule,#2c2c2c))';
  var INK = 'var(--c-e8e6e3,var(--text,#e8e6e3))';
  var MUTED = 'var(--c-8f8a83,var(--text-dim,#8f8a83))';
  var HOVER_BG = 'var(--c-1f241f,var(--surface-raised,#1f241f))';
  var GREEN = 'var(--c-66bb6a,var(--green-bright,#66bb6a))';
  var SURFACE = 'var(--c-161616,var(--surface,#161616))';
  var SANS = "system-ui,-apple-system,'Segoe UI',Tahoma,sans-serif";
  var CSS =
    '.asj-lang-note{display:flex;flex-wrap:wrap;gap:14px 18px}.asj-lang-note a{position:relative}.asj-lang-note a::after{content:"";position:absolute;inset:-12px -6px}' +
    '.asj-fb{margin:28px 0 8px;padding:16px;border:1px solid ' + RULE + ';border-radius:10px}' +
    '.asj-fb h2{margin:0 0 12px}' +
    '.asj-fb-opts{display:flex;flex-wrap:wrap;gap:8px;margin-bottom:12px}' +
    '.asj-fb button{font:500 15px/1.2 ' + SANS + ';min-height:44px;padding:10px 14px;border-radius:8px;border:1px solid ' + RULE + ';background:' + SURFACE + ';color:' + INK + ';cursor:pointer;letter-spacing:0;text-transform:none}' +
    '.asj-fb-opts button[aria-pressed="true"]{border-color:' + GREEN + ';color:' + GREEN + ';box-shadow:inset 0 0 0 1px ' + GREEN + '}' +
    '.asj-fb label{display:block;margin:0 0 6px;color:' + MUTED + ';font:400 14px/1.4 ' + SANS + '}' +
    '.asj-fb textarea{display:block;width:100%;box-sizing:border-box;min-height:72px;margin-bottom:12px;padding:10px 12px;border-radius:8px;border:1px solid ' + RULE + ';background:' + SURFACE + ';color:' + INK + ';font:16px/1.5 ' + SANS + ';resize:vertical}' +
    '.asj-fb .asj-fb-send{background:' + GREEN + ';border-color:' + GREEN + ';color:var(--c-0c0c0c,#0c0c0c);font-weight:600}' +
    '.asj-fb .asj-fb-send[disabled]{opacity:.45;cursor:default}' +
    '.asj-fb:not(.is-open) .asj-fb-opts{margin-bottom:0}.asj-fb:not(.is-open) label,.asj-fb:not(.is-open) textarea,.asj-fb:not(.is-open) .asj-fb-send,.asj-fb-status:empty{display:none}' +
    '.asj-fb button:focus-visible,.asj-fb textarea:focus-visible{outline:2px solid ' + GREEN + ';outline-offset:2px}' +
    '.asj-fb-status{margin:10px 0 0;color:' + GREEN + ';font:400 14px/1.4 ' + SANS + '}';

  // Path after any language folder: "/soomaali/so/slug/" and "/so/slug/" are both "/so/slug/".
  var me = EDITIONS[codes.indexOf(lang)];
  var path = location.pathname;
  if (me && path.indexOf('/' + me.path + '/') === 0) path = path.slice(me.path.length + 1);
  var m = /^\/([a-z]{2})\/([a-z0-9-]+\/)?$/.exec(path);
  var country = m && paths.indexOf(m[1]) < 0 ? m[1] : '';

  // On the front page a language is a setting of the page itself (app.js langPicker).
  var HOME = /^\/(index\.html)?$/.test(location.pathname);
  function twin(code) {
    var l = document.querySelector('link[rel="alternate"][hreflang="' + code + '"]');
    return l ? l.getAttribute('href') : '';
  }
  // A regional edition has country pages for its own countries only.
  function target(e) {
    if (e.code === 'en') return twin('en') || path;
    return twin(e.code) || (country && (!e.regional || e.countries.indexOf(country) >= 0) ? '/' + e.path + '/' + country + '/' : '/' + e.path + '/');
  }
  // Things to do, in every page's Menu: the stories kept on this device (reader-tools.js),
  // the day's recording (/listen/) and its map game (/guess/). In another language the list opens
  // in that language's front page.
  function extras() {
    Array.prototype.forEach.call(document.querySelectorAll('.asj-info-menu'), function (menu) {
      if (menu.querySelector('[data-saved]')) return;
      var before = menu.querySelector(':scope > a[href$="/countries/"]') || menu.querySelectorAll(':scope > .asj-menu-h')[1] || menu.firstChild;
      [['Saved stories', (HOME ? '' : lang === 'en' ? '/' : '/?lang=' + lang) + '#saved', 'data-saved'], ['Listen to the news', '/listen/' + (lang === 'en' ? '' : '?lang=' + lang), 'data-listen'], ['Guess the country', '/guess/' + (lang === 'en' ? '' : '?lang=' + lang), 'data-guess'], ['Find a country', (HOME ? '' : lang === 'en' ? '/' : '/?lang=' + lang) + '#find', 'data-find']].forEach(function (x) {
        var a = document.createElement('a');
        a.textContent = x[0]; a.href = x[1]; a.setAttribute(x[2], '');
        menu.insertBefore(a, before);
      });
      // Away from the front page (which has its own "Search stories") the same link is called
      // Search and comes first: it finds countries, stories and pages (27 Dec 2026).
      var find = menu.querySelector('[data-find]'), top = menu.querySelector(':scope > a');
      if (!HOME && find && top) { find.textContent = 'Search'; menu.insertBefore(find, top); }
    });
  }
  function relabel() {
    if (lang === 'en') return;
    Array.prototype.forEach.call(document.querySelectorAll('.asj-info-menu a, .asj-info-menu button, .asj-info-menu span'), function (el) {
      if (el.children.length) return;
      var t = (el.textContent || '').trim();
      if (W[t]) el.textContent = W[t];
    });
  }
  function style() {
    if (document.getElementById('asj-langs-style')) return;
    var st = document.createElement('style'); st.id = 'asj-langs-style'; st.textContent = CSS;
    (document.head || document.documentElement).appendChild(st);
  }
  // The language button on a page built before scripts/lang-menu.ps1 wrote it into the HTML
  // (the same markup, styled by static-pages.css), and the old language links removed.
  function regionName(code) {
    try { return new Intl.DisplayNames([lang], { type: 'region' }).of(code.toUpperCase()) || code.toUpperCase(); } catch (e) { return code.toUpperCase(); }
  }
  function langButton() {
    if (HOME) return;
    Array.prototype.forEach.call(document.querySelectorAll('.asj-info-menu .asj-langs, .asj-info-menu a.asj-lang-fr, .site-foot .foot-langs'), function (old) { old.remove(); });
    var info = document.querySelector('.masthead > .asj-info');
    if (document.querySelector('.asj-lang') || !info) return;
    // The editions' own menu carried an "English" link; English is in the button now.
    Array.prototype.forEach.call(document.querySelectorAll('.asj-info-menu a[hreflang="en"]'), function (old) { old.remove(); });
    var curName = me ? me.name : 'English';
    var d = document.createElement('details'); d.className = 'asj-lang';
    var s = document.createElement('summary');
    s.setAttribute('aria-label', (lang === 'en' ? 'Language' : W.languages) + ': ' + curName);
    s.innerHTML = '<span class="asj-lang-name"></span>';
    s.querySelector('.asj-lang-name').textContent = curName;
    var menu = document.createElement('div'); menu.className = 'asj-lang-menu';
    var regionalYet = false;
    function heading(text) { var h = document.createElement('p'); h.className = 'asj-lang-h'; h.textContent = text; menu.appendChild(h); }
    heading(W['All of Africa'] || 'All of Africa');
    [{ code: 'en', name: 'English', dir: 'ltr' }].concat(EDITIONS).forEach(function (e) {
      if (e.regional && !regionalYet) { regionalYet = true; heading(W['Regional news'] || 'Regional news'); }
      var a = document.createElement('a');
      a.lang = e.code; a.hreflang = e.code; a.setAttribute('data-lang', e.code);
      if (e.code === lang) { a.href = location.pathname; a.setAttribute('aria-current', 'true'); } else a.href = target(e);
      var n = document.createElement('span'); n.dir = e.dir; n.textContent = e.name; a.appendChild(n);
      if (e.regional) { var sm = document.createElement('small'); sm.textContent = e.countries.map(regionName).join(', '); a.appendChild(sm); }
      menu.appendChild(a);
    });
    d.appendChild(s); d.appendChild(menu);
    info.parentNode.insertBefore(d, info.nextSibling);
  }
  // The "read it in Swahili" line goes under the opening paragraph, not the byline: on a
  // phone the byline is already low, and a line above the story pushed the opening
  // sentence off the first screen (Checks, 30 Nov 2026). Under the opening it is still
  // on the first screen for most stories.
  // The page carries the line itself since 28 Dec 2026 (lang-menu.ps1 Get-ReadInLine). One
  // that comes later must not push the words being read, so it goes after the story: found
  // later (offerTranslations asks for it), or this script itself came after the first paint
  // on a page written before that day.
  function note(e, href, late) {
    var head = document.querySelector('article.story .story-head');
    var by = document.querySelector('article.story .byline');
    var lede = head && head.nextElementSibling && head.nextElementSibling.tagName === 'P' ? head.nextElementSibling : null;
    var after = lede || by;
    if (!after) return;
    var p = document.querySelector('.asj-lang-note');
    var paint = window.performance && performance.getEntriesByName ? performance.getEntriesByName('first-contentful-paint') : [];
    if (paint.length) late = true;
    if (!p) {
      p = document.createElement('p'); p.className = 'meta asj-lang-note';
      // Past the picture too: it stands under the opening paragraph.
      if (late) for (var n = after; n; n = n.nextElementSibling) if (n.tagName === 'P') after = n;
      after.parentNode.insertBefore(p, after.nextSibling);
    }
    if (p.querySelector('[lang="' + e.code + '"]')) return;
    var a = document.createElement('a');
    a.href = href; a.lang = e.code; a.hreflang = e.code; a.dir = e.dir;
    a.textContent = e.read + (e.dir === 'rtl' ? ' \u2190' : ' \u2192');
    p.appendChild(a);
  }
  function offerTranslations() {
    if (lang !== 'en' || !country || !m[2]) return;
    var mine = (navigator.languages || [navigator.language || '']).map(function (l) { return String(l).slice(0, 2).toLowerCase(); });
    var c = navigator.connection;
    EDITIONS.forEach(function (e) {
      if (e.countries.indexOf(country) < 0 && (e.regional || mine.indexOf(e.code) < 0)) return;
      var t = twin(e.code);
      if (t) { note(e, t); return; }
      // A story newer than this page's last build: ask whether its twin is out yet. Only
      // the last three days' stories are still being translated; an older page already
      // names its twins, so asking would only log a 404.
      if (c && c.saveData) return;
      var tm = document.querySelector('article.story time[datetime]');
      var age = tm ? Date.now() - Date.parse(tm.getAttribute('datetime')) : 0;
      if (age > 3 * 864e5) return;
      var url = '/' + e.path + path;
      fetch(url, { method: 'HEAD', credentials: 'same-origin' }).then(function (r) {
        if (!r.ok) return;
        note(e, url, true);
        Array.prototype.forEach.call(document.querySelectorAll('.asj-lang a[data-lang="' + e.code + '"]'), function (a) { a.href = url; });
      }).catch(function () {});
    });
  }
  // The feedback box under a translated story: the reader's verdict and note go to a
  // Jotform form that emails the desk, so no mail app is needed. If the post cannot
  // leave the phone at all, the reader's own mail app opens instead. "Good" says it all and
  // goes at once; the note and its button come up for the other two (28 Dec 2026: the whole
  // form stood between every translated story and the news under it).
  var JOTFORM = '263235431994058';
  function feedback() {
    Array.prototype.forEach.call(document.querySelectorAll('.asj-fb'), function (box) {
      var verdict = '';
      var send = box.querySelector('.asj-fb-send');
      var status = box.querySelector('.asj-fb-status');
      var text = box.querySelector('textarea');
      Array.prototype.forEach.call(box.querySelectorAll('.asj-fb-opts button'), function (b) {
        b.addEventListener('click', function () {
          verdict = b.getAttribute('data-v');
          Array.prototype.forEach.call(box.querySelectorAll('.asj-fb-opts button'), function (x) { x.setAttribute('aria-pressed', x === b ? 'true' : 'false'); });
          send.disabled = false;
          var note = b !== b.parentNode.firstElementChild;
          box.classList.toggle('is-open', note);
          if (!note) send.click();
        });
      });
      send.addEventListener('click', function () {
        if (!verdict) return;
        var name = box.getAttribute('data-langname') || lang;
        var body = [
          'Language: ' + name + ' (' + (box.getAttribute('data-lang') || lang) + ')',
          'Verdict: ' + verdict,
          'Translated page: ' + (box.getAttribute('data-url') || location.href),
          'English original: ' + (box.getAttribute('data-en') || ''),
          '',
          'What should change:',
          (text && text.value.trim()) || '(nothing written)'
        ].join('\n');
        var subject = 'Translation feedback (' + name + '): ' + verdict;
        var fd = new FormData();
        fd.append('formID', JOTFORM);
        fd.append('q2_q2_textbox0', name + ' (' + (box.getAttribute('data-lang') || lang) + ')');
        fd.append('q3_q3_radio1', verdict);
        fd.append('q4_q4_textbox2', box.getAttribute('data-url') || location.href);
        fd.append('q5_q5_textbox3', box.getAttribute('data-en') || '');
        fd.append('q6_q6_textarea4', (text && text.value.trim()) || '(nothing written)');
        fd.append('website', '');
        send.disabled = true;
        status.textContent = '\u2026';
        fetch('https://submit.jotform.com/submit/' + JOTFORM, { method: 'POST', mode: 'no-cors', body: fd })
          .then(function () {
            status.textContent = box.getAttribute('data-thanks') || 'Thank you.';
            if (text) text.value = '';
            box.classList.remove('is-open');
            // Said once is enough.
            Array.prototype.forEach.call(box.querySelectorAll('.asj-fb-opts button'), function (x) { x.disabled = true; });
          })
          .catch(function () {
            send.disabled = false;
            location.href = 'mailto:hello@africanstreetjournal.com?subject=' + encodeURIComponent(subject) + '&body=' + encodeURIComponent(body);
          });
      });
    });
  }
  function start() {
    style();
    langButton();
    extras();
    relabel();
    if (lang !== 'en') document.addEventListener('click', function (ev) { if (ev.target && ev.target.closest && ev.target.closest('.asj-theme')) setTimeout(relabel, 0); });
    offerTranslations();
    feedback();
  }
  function later() { setTimeout(start, 0); }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', later); else later();
}());

/* The service worker answers from its cache when the network is slow (3.5 s), then
   tells the page if a fresher copy arrived afterwards (sw.js, 'asj-newer'). Without
   this a phone on a slow connection kept showing last week's figures as today's.
   One small pill; a tap reloads, which now gets the fresh copy straight from cache. */
(function () {
  'use strict';
  if (!('serviceWorker' in navigator)) return;
  var shown = false;
  function pill() {
    if (shown || !document.body) return;
    shown = true;
    var css = '.asj-newer{position:fixed;left:0;right:0;margin:0 auto;width:max-content;top:calc(env(safe-area-inset-top,0px) + 12px);z-index:3000;display:flex;white-space:nowrap;align-items:center;gap:10px;' +
      'padding:9px 10px 9px 16px;border-radius:999px;background:var(--c-161616,var(--surface,#161616));color:var(--c-f2f0ed,var(--text,#f2f0ed));border:1px solid var(--c-66bb6a,#66bb6a);' +
      'box-shadow:0 10px 28px rgba(0,0,0,.45);font:600 14px/1.2 system-ui,-apple-system,"Segoe UI",sans-serif;max-width:calc(100vw - 32px)}' +
      '.asj-newer button{border:0;border-radius:999px;padding:8px 14px;min-height:36px;background:var(--c-66bb6a,#66bb6a);color:#0d0d0d;font:inherit;cursor:pointer}' +
      '.asj-newer .asj-newer-x{background:none;color:var(--c-a8a39d,#a8a39d);padding:8px 10px;font-size:18px}';
    var st = document.createElement('style'); st.textContent = css; document.head.appendChild(st);
    var box = document.createElement('div');
    box.className = 'asj-newer';
    box.setAttribute('role', 'status');
    var lang = (document.documentElement.lang || 'en').slice(0, 2);
    var words = {
      en: ['Newer news is in', 'Refresh'], fr: ['Des nouvelles plus r\u00e9centes', 'Actualiser'],
      pt: ['H\u00e1 not\u00edcias mais recentes', 'Atualizar'], sw: ['Habari mpya zimefika', 'Onyesha upya'],
      ar: ['\u0648\u0635\u0644\u062a \u0623\u062e\u0628\u0627\u0631 \u0623\u062d\u062f\u062b', '\u062a\u062d\u062f\u064a\u062b']
    }[lang] || ['Newer news is in', 'Refresh'];
    if (/\/markets\//.test(location.pathname) && lang === 'en') words[0] = 'Newer figures are in';
    var label = document.createElement('span'); label.textContent = words[0];
    var go = document.createElement('button'); go.type = 'button'; go.textContent = words[1];
    go.addEventListener('click', function () { location.reload(); });
    var x = document.createElement('button'); x.type = 'button'; x.className = 'asj-newer-x'; x.setAttribute('aria-label', 'Dismiss'); x.textContent = '\u00d7';
    x.addEventListener('click', function () { box.remove(); });
    box.appendChild(label); box.appendChild(go); box.appendChild(x);
    document.body.appendChild(box);
  }
  navigator.serviceWorker.addEventListener('message', function (ev) {
    if (!ev.data || ev.data.type !== 'asj-newer') return;
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', pill); else pill();
  });
}());

/* The bar over every page (25 Dec 2026, the owner's call): it steps aside while reading down
   and comes back on the way up, as in the country pages (app.js, barsStepAside). A mouse at
   the top of the window, an open menu or the keyboard bring it back or keep it. */
(function () {
  'use strict';
  var bar = document.querySelector('.wrap > .masthead');
  if (!bar) return;
  var root = document.documentElement, last = window.pageYOffset, run = 0, away = false;
  function set(on) {
    if (on && (bar.querySelector('details[open]') || bar.querySelector(':focus-visible'))) on = false;
    if (on === away) return;
    away = on;
    root.classList.toggle('bar-away', on);
    root.style.setProperty('--bar', (on ? 0 : bar.offsetHeight) + 'px');
  }
  root.style.setProperty('--bar', bar.offsetHeight + 'px');
  window.addEventListener('scroll', function () {
    var y = window.pageYOffset, by = y - last, end = root.scrollHeight - window.innerHeight;
    last = y;
    if (!by) return;
    run = (run > 0) === (by > 0) ? run + by : by;
    if (y <= bar.offsetHeight) set(false);
    else if (run > 28 && y < end) set(true);
    else if (run < -14 && y < end - 60) set(false);
  }, { passive: true });
  document.addEventListener('pointermove', function (ev) {
    if (ev.pointerType === 'mouse' && ev.clientY < 40) { run = 0; set(false); }
  }, { passive: true });
  bar.addEventListener('focusin', function () { set(false); });
}());
