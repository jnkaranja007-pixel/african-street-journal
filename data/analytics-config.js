// Cloudflare Web Analytics. Cookieless, no consent banner needed, and no personal data
// leaves the page - it reports page views and Core Web Vitals only.
//
// This token is public by design: it is in the page source of every site that uses
// Cloudflare Web Analytics. It names a dashboard, it does not grant access to one.
//
// JS-snippet mode on purpose. Cloudflare's "automatic setup" injects the beacon at its
// own edge, and africanstreetjournal.com is DNS-only - it resolves straight to GitHub
// Pages (185.199.108-111.153), so no request ever passes through Cloudflare. An
// automatic-setup site would have sat at zero for ever.
window.ASJ_ANALYTICS = {
  goatcounter: null,
  cloudflare: '3abb46c7260d4cb5914d98ebbebeb69c'
};

// Not on a test machine. The paper's own checks open hundreds of pages at 127.0.0.1, and in
// the last week of 2026 they were 2,940 of the 3,050 "new readers" counted below.
window.ASJ_TEST_HOST = /^(localhost|\[::1\]|127\.[\d.]+)?$|\.(localhost|test)$/.test(location.hostname);
if (window.ASJ_TEST_HOST) window.ASJ_ANALYTICS = null;

// The loader every page calls once this file is here. It lived in each page until 28 Dec
// 2026 (17 MB of the site); index.html and pages built before then still bring their own.
window.asjAnalytics = window.asjAnalytics || function () {
  var c = window.ASJ_ANALYTICS, s;
  if (!c || navigator.doNotTrack === '1' || window.doNotTrack === '1') return;
  try {
    var q = location.search;
    if (/[?&]notrack=1(&|$)/.test(q)) localStorage.setItem('asj-notrack', '1');
    else if (/[?&]notrack=0(&|$)/.test(q)) localStorage.removeItem('asj-notrack');
    if (localStorage.getItem('asj-notrack') === '1') return;
  } catch (e) { /* storage switched off */ }
  if (c.goatcounter) {
    s = document.createElement('script'); s.async = true; s.src = 'https://gc.zgo.at/count.js';
    s.setAttribute('data-goatcounter', 'https://' + c.goatcounter + '.goatcounter.com/count');
    document.head.appendChild(s);
  }
  if (c.cloudflare) {
    s = document.createElement('script'); s.defer = true; s.src = 'https://static.cloudflareinsights.com/beacon.min.js';
    s.setAttribute('data-cf-beacon', JSON.stringify({ token: c.cloudflare }));
    document.head.appendChild(s);
  }
};

/* How many readers come back (asked for by the owner, 25 Dec 2026). Nobody signs in and
   nothing that says who a reader is leaves the page. The browser keeps its own list of the
   days it was here in the last 30, and once a day it opens one of three small pages out of
   sight, so Cloudflare's "Top pages" shows how many readers that day were
     /readers/new/        never here before
     /readers/returning/  here on an earlier day
     /readers/regular/    here on five or more earlier days in the last 30
   Robots keep no list, so they land in "new"; the other two are people. The pages have the
   site itself as their referrer, so they add page views but no visits.
   Left out: Do Not Track, Global Privacy Control, ?notrack=1 (which also wipes the list). */
(function () {
  var KEY = 'asj-days', DAY = 864e5;
  function count() {
    try {
      if (localStorage.getItem('asj-notrack') === '1') { localStorage.removeItem(KEY); return; }
      if (navigator.doNotTrack === '1' || window.doNotTrack === '1' || navigator.globalPrivacyControl) return;
      if (navigator.onLine === false) return;
      var now = Date.now(), today = new Date(now).toISOString().slice(0, 10);
      var all = (localStorage.getItem(KEY) || '').split(',').filter(function (d) { return /^\d{4}-\d\d-\d\d$/.test(d); });
      if (all.indexOf(today) !== -1) return;
      var month = all.filter(function (d) { return now - Date.parse(d) <= 30 * DAY; });
      var kind = month.length >= 5 ? 'regular' : all.length ? 'returning' : 'new';
      // The last day here is kept however old it is, so a reader back after two months is not "new".
      localStorage.setItem(KEY, (month.length ? month : all.slice(-1)).concat(today).join(','));
      // A browser that cannot keep the list (a private window) is not counted at all.
      if ((localStorage.getItem(KEY) || '').indexOf(today) === -1) return;
      var f = document.createElement('iframe');
      f.src = '/readers/' + kind + '/';
      f.title = 'Reader count';
      f.tabIndex = -1;
      f.setAttribute('aria-hidden', 'true');
      f.style.display = 'none';
      document.body.appendChild(f);
      setTimeout(function () { f.remove(); }, 20000);
    } catch (e) { /* storage switched off: not counted */ }
  }
  if (window.top !== window.self || window.ASJ_TEST_HOST) return;
  // Well after the page is up, so it never competes with the news.
  var later = function () { setTimeout(count, 3000); };
  if (document.readyState === 'complete') later(); else addEventListener('load', later);
})();
