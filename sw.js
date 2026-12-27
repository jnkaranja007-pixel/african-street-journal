/* The African Street Journal - service worker.
   Code at this release's version: served from cache at once, refreshed behind.
   Pages and daily data: network first, but a slow network (a phone on 2G, a stalled
   connection) falls back to the cached copy after a few seconds instead of a blank
   screen; the network answer still lands in the cache for next time.
   Map files: their own long-lived cache, stale-while-revalidate (below). */

// One version constant drives both the cache name and every precached URL. They used
// to be separate strings and drifted: the cache said v18 while SHELL still asked for
// v16. Nothing broke - the fetch handler matches with ignoreSearch, and GitHub Pages
// ignores query strings - but the numbers lied, and a version that lies is worse than
// no version. Bump V alone; index.html's ?v= must match it.
const V = '217';
const CACHE = 'asj-v' + V;
// briefs-full.js (~500 KB of prose) is no longer precached on install; app.js fetches
// it after first paint and the network-first handler caches it then.
const SHELL = ['./', 'index.html', 'data/country-facts.js?v=' + V, 'styles.min.css?v=' + V, 'app.min.js?v=' + V, 'data/app-core.js?v=' + V, 'data/briefs.js?v=' + V, 'data/indices.js?v=' + V, 'data/archive/index.js?v=' + V, 'data/supabase-config.js?v=' + V, 'data/analytics-config.js?v=' + V, 'data/newsletter-config.js?v=' + V, 'data/social-config.js?v=' + V, 'manifest.json', 'icon.svg', 'info-panel.min.js', 'country-sidebar.min.js?v=' + V, 'story-kit.min.js?v=' + V, 'reader-tools.min.js?v=' + V, 'fx-trend.min.js?v=' + V];

// The Atlas's heavy files - relief images (up to 560 KB), map chunks, country facts -
// change a few times a month, but network-first made a returning reader wait a round
// trip (0.25-0.45 s to GitHub Pages, far more on a phone network) for each before the
// map could draw, and every version bump emptied the cache they lived in. They get their
// own cache, kept across versions, served from it at once and refreshed behind (stale-
// while-revalidate): a rebuilt map reaches a reader one visit late at most. Matched
// without the ?v= query, which changes with every front-end release. The desk never
// writes these files. A release whose app.js cannot draw the previous files (a renamed
// field, a new required one) bumps MAP_CACHE, so no reader pairs new code with old maps.
const MAP_CACHE = 'asj-maps-v1';
// The photos of the stories a reader saved (reader-tools.js). Theirs to remove, never ours.
const SAVED_PHOTOS = 'asj-saved-photos';
const MAP_ASSET = /\/data\/(relief\/[a-z]{2}(-s|-focus)?\.jpg|countries\/[a-z]{2}\.js|facts\/[a-z]{2}\.js|locator\.json|atlas-around\.json)$/;
// Front-end code that ships with a ?v= stamp. Data files carry the stamp too
// (data/briefs.js?v=V) but the desk rewrites them every morning, so they are not here.
const CODE_ASSET = /\/((app|atlas|story-kit|reader-tools|country-sidebar)(\.min)?\.js|styles(\.min)?\.css|data\/country-facts\.js)$/;
// How long a page or data request waits on the network before a cached copy answers.
const NETWORK_WAIT_MS = 3500;

self.addEventListener('install', event => {
  event.waitUntil(
    caches.open(CACHE).then(cache => cache.addAll(SHELL)).then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', event => {
  event.waitUntil(
    caches.keys()
      .then(keys => Promise.all(keys.filter(key => key !== CACHE && key !== MAP_CACHE && key !== SAVED_PHOTOS).map(key => caches.delete(key))))
      .then(() => self.clients.claim())
  );
});

// Serve the cached copy at once and refresh it behind; with no copy, wait for the network.
function staleWhileRevalidate(event, cacheName, key, revalidating) {
  return caches.open(cacheName).then(async cache => {
    const hit = await cache.match(key);
    const refresh = fetch(revalidating).then(response => {
      if (response.ok) cache.put(key, response.clone()).catch(() => {});
      return response;
    });
    if (hit) {
      event.waitUntil(refresh.catch(() => {}));
      return hit;
    }
    return refresh;
  });
}

// No internet, and a page this phone has never opened: the app is on the phone with every
// story in it, so it opens at that country instead of the browser's error page (25 Dec 2026).
async function openInApp(request, url) {
  if (request.mode !== 'navigate' || /^\/(index\.html)?$/.test(url.pathname)) return null;
  if (!await caches.match(self.registration.scope, { ignoreSearch: true })) return null;
  const [, lang, country] = /^\/(?:(fr|pt|sw|ar|am|ha|zu|soomaali)(?:\/|$))?(?:([a-z]{2})(?:\/|$))?/.exec(url.pathname);
  return Response.redirect(self.registration.scope + (lang ? '?lang=' + (lang === 'soomaali' ? 'so' : lang) : '') + (country ? '#/' + country + '/news' : ''), 302);
}

self.addEventListener('fetch', event => {
  if (event.request.method !== 'GET' || !event.request.url.startsWith(self.location.origin)) return;
  // `cache: 'no-cache'` forces a revalidation against the server (cheap: GitHub Pages answers
  // 304 when unchanged) instead of letting the browser's HTTP cache answer from memory. Without
  // it, a code fix never reaches a returning reader, because index.html asks for the same
  // versioned URL (app.js?v=N) and the browser happily serves its stale copy. Freshness must not
  // depend on a human remembering to bump N.
  const url = new URL(event.request.url);
  // Recorded story audio goes straight to the network: players ask for byte ranges, and a
  // cached whole-file answer to a range request stops Safari from playing it at all.
  if (url.pathname.startsWith('/audio/')) return;
  // The reader count (data/analytics-config.js) is a count of today, never a saved copy.
  if (url.pathname.startsWith('/readers/')) return;
  const revalidating = new Request(event.request, { cache: 'no-cache' });
  if (MAP_ASSET.test(url.pathname)) {
    event.respondWith(staleWhileRevalidate(event, MAP_CACHE, url.origin + url.pathname, revalidating));
    return;
  }
  // This release's own code (app.js?v=V and friends) changes under the same version only
  // when a fix is pushed without a bump; it still reaches the reader, one visit late.
  if (CODE_ASSET.test(url.pathname) && url.searchParams.get('v') === V) {
    event.respondWith(staleWhileRevalidate(event, CACHE, event.request, revalidating));
    return;
  }
  const network = fetch(revalidating).then(response => {
    if (response.ok) {
      const copy = response.clone();
      caches.open(CACHE).then(cache => cache.put(event.request, copy)).catch(() => {});
    }
    return response;
  });
  event.waitUntil(network.catch(() => {}));
  // When the cached copy answered and the network turns up later with a fresh one, the
  // page is showing old figures or stories with no way to know. Tell it, so it can offer
  // a refresh (info-panel.js shows the pill). Pages and data files only.
  let servedCache = false;
  event.respondWith(new Promise(resolve => {
    let settled = false;
    let timer = 0;
    const settle = (response, fromCache) => {
      if (settled || !response) return;
      settled = true;
      servedCache = !!fromCache;
      clearTimeout(timer);
      resolve(response);
    };
    const cached = () => caches.match(event.request, { ignoreSearch: true });
    // Past this, with a copy in hand, the reader would be staring at nothing. With no
    // copy, keep waiting for the network.
    timer = setTimeout(() => { cached().then(hit => settle(hit, true)); }, NETWORK_WAIT_MS);
    // The site answering "busy" (5xx) is no better than no answer: the reader's own copy first.
    network.then(response => response.status < 500 ? settle(response)
      : cached().then(async hit => settle(hit || await openInApp(event.request, url) || response, !!hit)))
      .catch(() => cached().then(async hit => settle(hit || await openInApp(event.request, url) || Response.error(), !!hit)));
  }));
  if (/\.(?:html|js|json)$|\/$/.test(url.pathname)) {
    event.waitUntil(network.then(response => {
      if (!servedCache || !response.ok) return;
      const id = event.resultingClientId || event.clientId;
      return id && self.clients.get(id).then(client => client && client.postMessage({ type: 'asj-newer', path: url.pathname }));
    }).catch(() => {}));
  }
});
