// Browser regression check for the hero map and the country panels.
// Run: npx -y playwright@1 install --with-deps chromium && node tools/stress/site-check.mjs
// Serves the repo itself, so it tests exactly what would deploy. ASCII only.
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
let chromium;
try { ({ chromium } = require('playwright')); } catch { ({ chromium } = await import('playwright')); }

const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..', '..');
const types = { '.html':'text/html', '.js':'text/javascript', '.css':'text/css', '.json':'application/json', '.svg':'image/svg+xml', '.png':'image/png', '.xml':'application/xml' };
// How long the list of story photos is held back, in ms. Held here and not with page.route:
// once the service worker is in charge, a page's requests no longer pass through a route.
let holdPhotos = 0;
const server = http.createServer((req, res) => {
  let p = decodeURIComponent(req.url.split('?')[0]);
  if (p.endsWith('/')) p += 'index.html';
  const f = path.join(root, p);
  if (!f.startsWith(root) || !fs.existsSync(f)) {
    // A missing page gets 404.html, as on the live site.
    if (!p.endsWith('/index.html')) { res.writeHead(404); return res.end(); }
    res.writeHead(404, { 'content-type': 'text/html' });
    return fs.createReadStream(path.join(root, '404.html')).pipe(res);
  }
  res.writeHead(200, { 'content-type': types[path.extname(f)] || 'application/octet-stream' });
  const send = () => fs.createReadStream(f).pipe(res);
  if (holdPhotos && p.endsWith('/story-photos.json')) setTimeout(send, holdPhotos); else send();
}).listen(0);
const BASE = 'http://127.0.0.1:' + server.address().port + '/';
const fails = [];
const fail = m => { fails.push(m); console.log('FAIL ' + m); };

const HIT = () => {
  const bad = []; const probe = document.createElement('canvas').getContext('2d');
  for (let i = 0; i < paths.length; i++) {
    const p = paths[i], b = p.bbox; if (!b) continue; let pt = null;
    for (let k = 0; k < 400 && !pt; k++) {
      const x = b.minX + (b.maxX - b.minX) * ((k * 0.618) % 1), y = b.minY + (b.maxY - b.minY) * ((k * 0.382 + 0.13) % 1);
      if (probe.isPointInPath(p.shape, x, y) && paths.every((q, j) => j === i || !probe.isPointInPath(q.shape, x, y))) pt = [x, y];
    }
    if (!pt) { const t = islandHitTargets.find(t => t.idx === i) || microHitTargets.find(t => t.idx === i); if (t) pt = [t.cx, t.cy]; }
    if (!pt) { bad.push(p.id + ': no interior point'); continue; }
    const r = hitTest(pt[0], pt[1]); if (r !== i) bad.push(p.id + ' hit ' + (paths[r] ? paths[r].id : 'nothing'));
  }
  return { n: paths.length, bad };
};
const LABELS = () => {
  const m = window.__islandLabels ? window.__islandLabels() : {}; const pr = document.createElement('canvas').getContext('2d'); const bad = [];
  const rs = Object.entries(m);
  for (const [id, L] of rs) {
    const r = L.r;
    outer: for (const p of paths) for (let i = 0; i <= 6; i++) for (let j = 0; j <= 3; j++) {
      if (pr.isPointInPath(p.shape, r.x0 + (r.x1 - r.x0) * i / 6, r.y0 + (r.y1 - r.y0) * j / 3)) { bad.push(id + ' tag touches ' + p.id); break outer; }
    }
    if (r.x0 < islandLabelBounds.x0 - 0.5 || r.x1 > islandLabelBounds.x1 + 0.5) bad.push(id + ' tag off screen');
    for (const [id2, L2] of rs) if (id2 > id && !(r.x1 < L2.r.x0 || L2.r.x1 < r.x0 || r.y1 < L2.r.y0 || L2.r.y1 < r.y0)) bad.push(id + ' tag overlaps ' + id2);
  }
  return { n: rs.length, bad, overflow: document.documentElement.scrollWidth > innerWidth };
};

const FRONT_FITS = () => {
  const bad = [], box = s => document.querySelector(s)?.getBoundingClientRect();
  const card = box('#home-front-side'), key = box('#map-key'), row = box('.landing-stage-row'), strip = box('.ticker-wrap'), label = box('.pop-label');
  const canvas = document.getElementById('map'), map = canvas.getBoundingClientRect();
  const hits = (a, b) => a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom;
  const slides = document.querySelectorAll('#home-front-side .hf-track > .home-story').length;
  if (slides !== 6) bad.push(slides + ' sliding stories, not 6');
  const name = box('.title-block h1');
  if (!name || name.height < 20 || name.top < 0) bad.push('the name of the paper is missing');
  if (map.height < Math.min(innerHeight * 0.54, 900)) bad.push('the continent is only ' + Math.round(map.height) + 'px tall');
  if (card.top < map.bottom) bad.push('the story card is not under the continent');
  if (card.top < row.top || card.bottom > row.bottom + 1) bad.push('the story card is cut off');
  if (card.bottom > strip.top || card.top < label.bottom) bad.push('the story card overlaps the page');
  if (hits(card, map) || hits(card, key)) bad.push('the story card overlaps the map');
  if (key.left < 0 || key.bottom > strip.top) bad.push('the map key runs off the page');
  // By the countries' own shapes, not by colour: the map is dark at night and has other
  // colours in the money view.
  const probe = document.createElement('canvas').getContext('2d');
  const land = b => {
    const on = new Set();
    for (let x = Math.max(b.left, map.left); x < Math.min(b.right, map.right); x += 2) for (let y = Math.max(b.top, map.top); y < Math.min(b.bottom, map.bottom); y += 2) {
      const p = paths.find(p => probe.isPointInPath(p.shape, (x - map.left) * 1000 / map.width - 0.41, (y - map.top) * 1001 / map.height - 2));
      if (p) on.add(p.id);
    }
    return [...on].join();
  };
  if (land(key)) bad.push('the map key sits on ' + land(key));
  const sw = box('#map-view');
  if (!sw || !sw.width) bad.push('the News and Money switch is missing');
  else if (land(sw)) bad.push('the News and Money switch sits on ' + land(sw));
  else if (hits(sw, key) || hits(sw, label) || hits(sw, card) || sw.left < 0 || sw.right > innerWidth) bad.push('the News and Money switch overlaps the page');
  if (document.documentElement.scrollWidth > innerWidth) bad.push('the page is wider than the window');
  // One screen, nothing to scroll to (25 Dec 2026, the owner's call): the continent, the
  // stories and the country strip are whole in the window as it opens.
  const tall = document.documentElement.scrollHeight - innerHeight;
  if (tall > 1) bad.push('the page is ' + tall + 'px taller than the window');
  if (map.top < 0 || Math.abs(strip.bottom - innerHeight) > 1.5) bad.push('the country strip ends at ' + Math.round(strip.bottom) + ' of ' + innerHeight);
  return bad;
};

// The two views of the map (26 Dec 2026): Money colours the countries by their currency's
// month and comes back to News; nothing changes its place between them; and night falls
// where the sun is down.
const MAP_VIEWS = async () => {
  const bad = [], wait = ms => new Promise(r => setTimeout(r, ms));
  const at = () => ['#map', '#map-key', '#map-view', '#home-front-side', '.ticker-wrap'].map(s => { const b = document.querySelector(s).getBoundingClientRect(); return [b.left, b.top, b.width, b.height].map(Math.round).join(); }).join(' ');
  const press = async v => { document.querySelector('#map-view [data-view=' + v + ']').click(); for (let i = 0; i < 30 && mapView !== v; i++) await wait(100); };
  const before = at();
  await press('money');
  if (mapView !== 'money') return ['the money view did not open'];
  if (Object.keys(moneyMoves).length < 53) bad.push('only ' + Object.keys(moneyMoves).length + ' countries have a currency');
  if (!/^\$1 buys [\d,.]+ KES /.test(moneyLine('ke'))) bad.push('Kenya reads "' + moneyLine('ke') + '"');
  if (at() !== before) bad.push('moved in the money view: ' + before + ' to ' + at());
  await press('news');
  if (mapView !== 'news' || at() !== before) bad.push('did not come back to the news');
  const was = window.ASJ_MAP_TIME, height = (time, x, y) => sunHeight(x, y, sunNow(new Date(time)));
  // Nairobi, x 754 y 537, on 26 Dec: high sun at 09:30 UTC, dark at 17:00 and up again by 04:00.
  const nairobi = ['2026-12-26T09:30:00Z', '2026-12-26T17:00:00Z', '2026-12-27T04:00:00Z'].map(t => Math.round(height(t, 754, 537)));
  if (nairobi[0] < 63 || nairobi[0] > 71 || nairobi[1] > -15 || nairobi[2] < 1) bad.push('the sun over Nairobi stands at ' + nairobi.join(', '));
  for (const [time, dark] of [['2026-12-26T23:00:00Z', true], ['2026-12-26T11:00:00Z', false]]) {
    window.ASJ_MAP_TIME = time;
    if ((buildNight().dark > 0.9) !== dark) bad.push('night is wrong at ' + time);
  }
  window.ASJ_MAP_TIME = was;
  return bad;
};

const browser = await chromium.launch();
for (const [w, h, dpr] of [[320, 568, 2], [390, 844, 3], [768, 1024, 2], [1440, 900, 1], [2560, 1440, 1], [844, 390, 2]]) {
  const ctx = await browser.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: dpr, isMobile: w < 700, hasTouch: w < 900 });
  await ctx.route(/cloudflareinsights|googleapis|gstatic|open\.er-api/, r => r.abort());
  const pg = await ctx.newPage(); const errs = [];
  pg.on('pageerror', e => errs.push(String(e)));
  await pg.goto(BASE, { waitUntil: 'load' }); await pg.waitForTimeout(3800);
  const tag = w + 'x' + h + '@' + dpr;
  const hit = await pg.evaluate(HIT); if (hit.n !== 55) fail(tag + ' expected 55 countries, got ' + hit.n);
  hit.bad.forEach(b => fail(tag + ' ' + b));
  const lb = await pg.evaluate(LABELS); if (lb.n < 5) fail(tag + ' island tags missing'); lb.bad.forEach(b => fail(tag + ' ' + b));
  if (lb.overflow) fail(tag + ' horizontal overflow');
  // Today's news on the landing screen: the sliding top stories under the map, in a wider
  // card from 1080px. One screen on every device; only a phone on its side scrolls.
  const front = await pg.evaluate(() => {
    const shown = id => { const el = document.getElementById(id); return !!el && !el.hidden && el.offsetParent !== null && !!el.querySelector('.home-story'); };
    return { top: shown('home-front-top'), side: shown('home-front-side'), tall: document.documentElement.scrollHeight - innerHeight };
  });
  if (w < 1080 && !front.top) fail(tag + ' no top story under the map');
  if (w >= 1080 && !front.side) fail(tag + ' no top stories under the map');
  if ((w <= 640 ? h >= 560 : h >= 440) && front.tall > 1) fail(tag + ' landing page is ' + front.tall + 'px taller than the screen');
  if (w === 390) {
    const ids = await pg.evaluate(() => paths.map(p => p.id));
    for (const id of ids) for (const route of ['', '/signals', '/investors', '/farmers', '/diaspora', '/atlas']) {
      await pg.evaluate(h => { location.hash = h; }, '#/' + id + route); await pg.waitForTimeout(120);
      // The stories' own words are left out: on 10 Dec 2026 a real headline ("Nigeria's
      // remittance reforms remain undefined in report") failed this check, and on 11 Dec it
      // failed again from the archive's copy of it. Any sentence of the site's data that
      // itself contains one of the words (wherever the page shows it) is taken out first.
      const txt = await pg.evaluate(() => {
        let t = (document.getElementById('country-view') || document.body).innerText;
        const bad = /NaN|undefined|Infinity/;
        const seen = new Set();
        const walk = (v, depth) => {
          if (depth > 8 || v == null) return;
          if (typeof v === 'string') { if (v.length >= 12 && bad.test(v)) seen.add(v); return; }
          if (typeof v !== 'object') return;
          for (const x of Array.isArray(v) ? v : Object.values(v)) walk(x, depth + 1);
        };
        walk(typeof AI_BRIEFS !== 'undefined' ? AI_BRIEFS : null, 0);
        for (const k of ['UNITED_AFRICA_BRIEFS', 'UNITED_AFRICA_BRIEFS_FULL', 'UNITED_AFRICA_ARCHIVE_INDEX']) walk(window[k], 0);
        for (const s of seen) t = t.split(s).join(' ');
        return t;
      });
      for (const bad of ['NaN', 'undefined', 'Infinity', '[object Object]']) if (txt.includes(bad)) fail(id + route + ' shows "' + bad + '"');
    }
  }
  errs.forEach(e => fail(tag + ' page error: ' + e));
  await ctx.close();
}
// Computers, short windows included (a laptop at 150% leaves about 1273x551): a big
// continent with six sliding stories under it (the owner's layout), nothing cut off, and
// nothing on top of the map, the card or the page's name, which must be there at any
// height. On 24 Dec 2026 the owner found a story sliced in half and the map key printed on
// South Africa.
for (const [w, h, least] of [[1200, 500, 328], [1090, 620, 447], [1273, 551, 379], [1366, 650, 477], [1440, 900, 611], [1920, 1000, 643]]) {
  const ctx = await browser.newContext({ viewport: { width: w, height: h } });
  await ctx.route(/cloudflareinsights|googleapis|gstatic|open\.er-api/, r => r.abort());
  const pg = await ctx.newPage();
  await pg.goto(BASE, { waitUntil: 'load' }); await pg.waitForTimeout(3800);
  const bad = await pg.evaluate(FRONT_FITS);
  bad.forEach(b => fail(w + 'x' + h + ' front page: ' + b));
  (await pg.evaluate(MAP_VIEWS)).forEach(b => fail(w + 'x' + h + ' map: ' + b));
  // Locked by the owner (CLAUDE.md): the size measured when they chose it, so that an edit
  // to something else cannot shrink the continent little by little.
  const got = await pg.evaluate(() => document.getElementById('map').getBoundingClientRect().height);
  if (got < least - 8) fail(w + 'x' + h + ' front page: the continent is ' + Math.round(got) + 'px tall, not ' + least + ' (locked by the owner, see CLAUDE.md)');
  await ctx.close();
}
// The same lock on a phone and a tablet: the continent as wide as the screen allows, the six
// sliding stories right under it, and the page still one screen.
for (const [w, h, least] of [[390, 844, 420], [768, 1024, 600]]) {
  const ctx = await browser.newContext({ viewport: { width: w, height: h }, isMobile: w < 700, hasTouch: true });
  await ctx.route(/cloudflareinsights|googleapis|gstatic|open\.er-api/, r => r.abort());
  const pg = await ctx.newPage();
  await pg.goto(BASE, { waitUntil: 'load' }); await pg.waitForTimeout(3800);
  const got = await pg.evaluate(() => {
    const map = document.getElementById('map').getBoundingClientRect(), stage = document.querySelector('.stage').getBoundingClientRect();
    const card = document.getElementById('home-front-top').getBoundingClientRect();
    return { map: Math.round(map.width), slides: document.querySelectorAll('#home-front-top .hf-track > .home-story').length,
      under: card.top >= stage.bottom - 1 && card.height > 40, tall: document.documentElement.scrollHeight - innerHeight };
  });
  if (got.map < least || got.slides !== 6 || !got.under || got.tall > 1) fail(w + 'x' + h + ' front page changed (locked by the owner, see CLAUDE.md): ' + JSON.stringify(got));
  await ctx.close();
}
// The country strip ends right at the browser's bar on every phone (24 Dec 2026). iPhone
// Safari's bar floats 16px below the space it gives a page, so there the page goes on to it.
for (const [name, tail, gap] of [['Safari', 'Version/26.1 Mobile/15E148 Safari/604.1', 16], ['Chrome', 'CriOS/143.0.0.0 Mobile/15E148 Safari/604.1', 0]]) {
  const ctx = await browser.newContext({ viewport: { width: 390, height: 699 }, screen: { width: 390, height: 844 }, isMobile: true, hasTouch: true,
    userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) ' + tail });
  await ctx.route(/cloudflareinsights|googleapis|gstatic|open\.er-api/, r => r.abort());
  const pg = await ctx.newPage();
  await pg.goto(BASE, { waitUntil: 'load' }); await pg.waitForTimeout(3800);
  const got = await pg.evaluate(() => {
    const box = q => document.querySelector(q).getBoundingClientRect();
    const strip = box('.ticker-wrap'), name = box('.ticker .tk-name'), card = box('#home-front-top'), ask = box('.ask-fab');
    return { below: Math.round(strip.bottom - innerHeight), under: Math.round(strip.bottom - name.bottom), above: Math.round(strip.top - card.bottom),
      covers: ask.bottom > card.top && ask.top < card.bottom };
  });
  if (got.below !== gap || got.under > 11 || got.above > 8 || got.covers) fail('iPhone ' + name + ': the strip does not meet the browser bar: ' + JSON.stringify(got));
  await ctx.close();
}
// A country's stories fill the page at any width. From 641 to 720px (small tablets, unfolded
// phones) neither the phone rules nor the wide ones applied, and until 24 Dec 2026 every
// headline there stood in a column 34px wide.
{
  const ctx = await browser.newContext({ viewport: { width: 360, height: 900 } });
  await ctx.route(/cloudflareinsights|googleapis|gstatic|open\.er-api/, r => r.abort());
  const pg = await ctx.newPage();
  await pg.goto(BASE + '#/ke/news', { waitUntil: 'load' }); await pg.waitForTimeout(3800);
  for (const w of [360, 600, 641, 690, 720, 721, 900, 1280]) {
    await pg.setViewportSize({ width: w, height: 900 }); await pg.waitForTimeout(250);
    const got = await pg.evaluate(() => Math.round(document.querySelector('#cv-cards .cv-news-summary-main')?.getBoundingClientRect().width || 0));
    if (got < Math.min(w * 0.6, 600)) fail(w + 'px wide: a country\'s headlines have only ' + got + 'px');
  }
  await ctx.close();
}
// An address that names a country opens on that country. Until 27 Dec 2026 the front page was
// painted first and the country faded in over it, both on the screen at once.
{
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true });
  await ctx.route(/cloudflareinsights|googleapis|gstatic|open\.er-api/, r => r.abort());
  const pg = await ctx.newPage();
  await pg.addInitScript(() => {
    window.__front = 0;
    const look = () => {
      const view = document.getElementById('country-view'), main = document.querySelector('main');
      if (view && main && getComputedStyle(view).position === 'fixed') {
        const open = view.classList.contains('open');
        if (!open && getComputedStyle(main).visibility === 'visible') window.__front++;
        if (open) { window.__faded = getComputedStyle(view).opacity; return; }
      }
      requestAnimationFrame(look);
    };
    requestAnimationFrame(look);
  });
  await pg.goto(BASE + '#/ke/news', { waitUntil: 'load' }); await pg.waitForTimeout(3500);
  const got = await pg.evaluate(() => ({ front: window.__front, faded: window.__faded, held: document.documentElement.classList.contains('asj-direct') }));
  if (got.front) fail('a link to a country shows the front page first (' + got.front + ' frames)');
  if (got.faded !== '1') fail('a link to a country fades it in over the front page (opacity ' + got.faded + ')');
  if (got.held) fail('a link to a country leaves the front page hidden');
  await pg.goto('about:blank'); await pg.goto(BASE + '#/zz', { waitUntil: 'load' }); await pg.waitForTimeout(2500);
  if (await pg.evaluate(() => getComputedStyle(document.querySelector('main')).visibility) !== 'visible') fail('an address with no such country leaves a blank page');
  await ctx.close();
}
// The Follow button says a country's stories will lead the reader's front page. Until
// 24 Dec 2026 nothing made that true, so follow one that is not there and look.
const FRONT_CODES = () => [...document.querySelectorAll('#home-front-side .hf-track > .home-story')].map(a => a.getAttribute('href').split('/')[1]);
const FOLLOWABLE = on => {
  const all = window.UNITED_AFRICA_BRIEFS.byCountry;
  return Object.keys(all).find(c => !on.includes(c) && all[c].some(s => !isBeforeEdition(s.published)));
};
{
  const ctx = await browser.newContext({ viewport: { width: 1440, height: 900 } });
  await ctx.route(/cloudflareinsights|googleapis|gstatic|open\.er-api/, r => r.abort());
  const pg = await ctx.newPage();
  await pg.goto(BASE, { waitUntil: 'load' }); await pg.waitForTimeout(2500);
  const cc = await pg.evaluate(FOLLOWABLE, await pg.evaluate(FRONT_CODES));
  if (cc) {
    await pg.evaluate(c => localStorage.setItem('asj:watchlist', JSON.stringify([c])), cc);
    await pg.reload({ waitUntil: 'load' }); await pg.waitForTimeout(3800);
    const front = await pg.evaluate(FRONT_CODES);
    if (front[0] !== cc) fail('following ' + cc + ' does not put it first on the front page: ' + front.join(' '));
    (await pg.evaluate(FRONT_FITS)).forEach(b => fail('front page with a followed country: ' + b));
  }
  await ctx.close();
}
// Low-data readers. With Save-Data (or 3G or slower) the ~146 KB prose file must not
// download on every visit, an opened story must fetch only its own page, and a failed
// prose download must never freeze the tab (it used to loop forever on a resolved promise).
const openFirstKenyaStory = pg => pg.evaluate(() => {
  const key = document.querySelector('#cv-cards [data-story-key]')?.getAttribute('data-story-key');
  const rec = key && STORY_REGISTRY.get(key);
  if (!rec) return false;
  openStoryReader(rec.story, rec.context);
  return true;
});
const readerState = pg => pg.evaluate(() => {
  const r = document.getElementById('story-reader');
  return { open: !!r && r.getAttribute('aria-hidden') !== 'true', text: r ? r.innerText.length : 0, waiting: document.body.classList.contains('asj-waiting') };
});
// A frozen page never answers evaluate() and never closes; bound both so a regression
// fails this check in seconds instead of hanging the CI job.
const within = (p, ms) => Promise.race([p, new Promise(r => setTimeout(() => r('timeout'), ms))]);
for (const mode of ['save-data', 'prose-fails']) {
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true });
  await ctx.route(/cloudflareinsights|googleapis|gstatic|open\.er-api|open-meteo|flagcdn/, r => r.abort());
  if (mode === 'prose-fails') await ctx.route(/briefs-full\.js/, r => r.abort());
  if (mode === 'save-data') await ctx.addInitScript(() => Object.defineProperty(navigator, 'connection', { value: { saveData: true, effectiveType: '3g', addEventListener() {} }, configurable: true }));
  const pg = await ctx.newPage(); const errs = []; const paths = [];
  pg.on('pageerror', e => errs.push(String(e)));
  pg.on('request', r => paths.push(new URL(r.url()).pathname));
  await pg.goto(BASE + '#/ke', { waitUntil: 'load' }); await pg.waitForTimeout(2500);
  const opened = await within(openFirstKenyaStory(pg), 5000);
  if (opened === false) fail(mode + ': no Kenya story to open');
  await new Promise(r => setTimeout(r, 3000));
  const alive = await within(pg.evaluate(() => true), 5000);
  if (alive !== true) { fail(mode + ': tab froze opening a story'); await within(ctx.close(), 3000); continue; }
  const st = await readerState(pg);
  if (!st.open || st.waiting) fail(mode + ': story reader did not open ' + JSON.stringify(st));
  if (mode === 'save-data') {
    if (paths.some(p => /briefs-full/.test(p))) fail('save-data: the prose file downloaded anyway');
    if (!paths.some(p => /^\/ke\/[^/]+\/$/.test(p))) fail('save-data: the story page was not fetched');
    if (st.text < 600) fail('save-data: reader is missing the story text (' + st.text + ' chars)');
  }
  errs.forEach(e => fail(mode + ' page error: ' + e));
  await ctx.close();
}
// Front-door tools, the why filter, a shared Compare link and the markets page.
{
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  await ctx.route(/cloudflareinsights|googleapis|gstatic|open\.er-api|open-meteo|flagcdn/, r => r.abort());
  const pg = await ctx.newPage(); const errs = [];
  pg.on('pageerror', e => errs.push(String(e)));
  await pg.goto(BASE, { waitUntil: 'load' }); await pg.waitForTimeout(2500);
  const why = await pg.evaluate(() => ({
    generic: ['The skills revolution aims to equip young South Africans with the capabilities needed for existing and emerging economic opportunities.',
      'Residents facing the shifting quarantine stance are left with unresolved questions about police accountability.',
      'The ruling highlights the role of the courts in holding officials to account.'].filter(t => !whyGeneric(t)),
    solid: ['About 5 million people aged 15 to 34 are out of work, and the official rate rose in the same quarter.',
      'Traders crossing at the border post now pay the levy in cash before their trucks are cleared, starting on Monday.',
      'Importers and businesses paying in dollars face a widening gap between official and street rates.'].filter(t => whyGeneric(t))
  }));
  why.generic.forEach(t => fail('generic why line not hidden: ' + t));
  why.solid.forEach(t => fail('solid why line hidden: ' + t));
  // The country strip moves by itself, and a swipe moves it, pauses it and opens nothing.
  {
    await pg.goto(BASE, { waitUntil: 'load' }); await pg.waitForTimeout(1500);
    const sl = () => pg.evaluate(() => document.querySelector('.ticker-wrap').scrollLeft);
    const a = await sl(); await pg.waitForTimeout(1200);
    if (!((await sl()) - a > 10)) fail('country strip does not move by itself');
    const y = await pg.evaluate(() => { const r = document.querySelector('.ticker-wrap').getBoundingClientRect(); return Math.round(r.top + r.height / 2); });
    const cdp = await ctx.newCDPSession(pg);
    const b0 = await sl();
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: 320, y }] });
    for (let i = 1; i <= 12; i++) { await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: 320 - 200 * i / 12, y }] }); await pg.waitForTimeout(16); }
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
    await pg.waitForTimeout(300);
    const b1 = await sl(); await pg.waitForTimeout(1000); const b2 = await sl();
    if (b1 - b0 < 100) fail('a swipe did not move the country strip (' + (b1 - b0) + 'px)');
    if (Math.abs(b2 - b1) > 2) fail('the country strip kept moving right after a swipe');
    if (await pg.evaluate(() => location.hash)) fail('a swipe on the strip opened a country');
    const cv = await pg.evaluate(() => { const t = islandHitTargets.find(t => t.id === 'cv'); return t && t.cx > 0 && t.cx < 1000 && t.cy > 0 && t.cy < 1001; });
    if (!cv) fail('Cabo Verde ring is off the map canvas (not drawn, not tappable)');
  }
  await pg.goto(BASE + '?compare=ke,ug,tz&lens=investors#/wire', { waitUntil: 'load' }); await pg.waitForTimeout(1800);
  const cmp = await pg.evaluate(() => ({ vals: ['a', 'b', 'c'].map(x => document.getElementById('wire-compare-' + x)?.value).join(','), lens: activeStoryLens,
    open: !document.getElementById('wire-compare-body')?.hidden, share: !!document.getElementById('cmp-share'), search: location.search }));
  if (cmp.vals !== 'ke,ug,tz' || cmp.lens !== 'investors' || !cmp.open || !cmp.share) fail('shared Compare link not restored ' + JSON.stringify(cmp));
  if (!/compare=ke,ug,tz/.test(cmp.search)) fail('Compare address lost its countries ' + cmp.search);
  // The next public holiday, under At a glance on a phone (27 Dec 2026).
  await pg.goto(BASE + '?h=1#/ke/diaspora', { waitUntil: 'load' });
  const hol = await pg.evaluate(async () => {
    const b = () => document.querySelector('#cv-holiday-page b');
    for (let i = 0; i < 60 && !(b() && b().textContent.trim()); i++) await new Promise(r => setTimeout(r, 100));
    const a = document.getElementById('cv-holiday-page');
    // And its next vote under it, as the file has it.
    const file = await (await fetch('/data/elections.json')).json(), now = new Date(Date.now() + 7200000).toISOString().slice(0, 10);
    const due = file.votes.filter(v => v.cc === 'ke' && v.day >= now).sort((x, y) => (x.day < y.day ? -1 : 1))[0], v = document.getElementById('cv-vote-page');
    const vote = !due ? (v ? 'a vote line and no vote' : '') : v && v.querySelector('b').textContent === file.words[due.what].en && v.innerText.includes(String(Number(due.day.slice(8)))) && v.getAttribute('href') === '/elections/' ? '' : 'the next vote reads ' + (v ? v.innerText.replace(/\s+/g, ' ') : 'nothing');
    return a ? { text: a.innerText.replace(/\s+/g, ' '), href: a.getAttribute('href'), tall: a.offsetHeight, vote } : { text: 'nothing' };
  });
  if (hol.vote) fail('Kenya: ' + hol.vote);
  if (!/^Next holiday .+ (?:Today|\d{1,2} [A-Z][a-z]+)/.test(hol.text) || hol.href !== '/holidays/ke/' || hol.tall < 44) fail('Kenya does not say its next public holiday: ' + JSON.stringify(hol));
  await pg.goto(BASE + 'markets/', { waitUntil: 'load' }); await pg.waitForTimeout(1500);
  const mk = await pg.evaluate(() => ({ idx: document.querySelectorAll('#mk-idx tbody tr').length, fx: document.querySelectorAll('#mk-fx tbody tr').length,
    overflow: document.documentElement.scrollWidth > innerWidth, text: [...document.querySelectorAll('.mk-section')].map(x => x.textContent).join(' ') }));
  if (mk.idx < 10) fail('markets page shows ' + mk.idx + ' indices');
  if (mk.fx < 35) fail('markets page shows ' + mk.fx + ' currencies');
  if (mk.overflow) fail('markets page overflows a phone');
  // The country box: every country keeps its one currency, its exchange (or a line saying
  // we have no index) and its companies (or a line saying we have none), and "All countries" brings everything back.
  const byCountry = await pg.evaluate(() => {
    const sel = document.getElementById('mk-cc'), out = { n: 0, bad: [] };
    if (!sel) return { n: 0, bad: ['no country box'] };
    const rows = id => [...document.querySelectorAll(id + ' tbody tr')], all = [rows('#mk-idx').length, rows('#mk-fx').length].join();
    const set = v => { sel.value = v; sel.dispatchEvent(new Event('change', { bubbles: true })); };
    for (const o of [...sel.options].filter(o => o.value)) {
      set(o.value); out.n++;
      const idx = rows('#mk-idx'), fx = rows('#mk-fx');
      const named = r => r.innerText.includes(o.textContent) || /We have no share index for /.test(r.innerText);
      if (fx.length !== 1 || !fx[0].innerText.includes(o.textContent)) out.bad.push(o.value + ' currency rows ' + fx.length);
      if (!idx.length || !idx.every(named)) out.bad.push(o.value + ' index rows ' + idx.map(r => r.innerText.slice(0, 40)).join(' / '));
      if (!rows('#mk-co').length) out.bad.push(o.value + ' companies table is blank');
      if (!location.search.includes('country=' + o.value)) out.bad.push(o.value + ' not in the address');
    }
    set('');
    if ([rows('#mk-idx').length, rows('#mk-fx').length].join() !== all || /country=/.test(location.search)) out.bad.push('"All countries" did not bring everything back');
    return out;
  });
  // On a laptop the country box stands clear of the masthead (it sat half under it until v209).
  const mkSize = pg.viewportSize();
  await pg.setViewportSize({ width: 1280, height: 550 });
  const boxTop = await pg.evaluate(() => Math.round(document.getElementById('mk-cc').getBoundingClientRect().top - document.querySelector('.masthead').getBoundingClientRect().bottom));
  if (boxTop < 8) fail('the markets country box is under the masthead by ' + -boxTop + ' px');
  await pg.setViewportSize(mkSize);
  if (byCountry.n !== 55 || byCountry.bad.length) fail('markets country box: ' + byCountry.n + ' countries, ' + byCountry.bad.slice(0, 5).join('; '));
  // The four views (26 Dec 2026): each tab shows its own part and no other, the chart draws,
  // the ranking has every exchange, dollars change the figures, and the list matches the table.
  const views = await pg.evaluate(async () => {
    const out = [], wait = ms => new Promise(r => setTimeout(r, ms)), $ = s => document.querySelector(s);
    const tabs = [...document.querySelectorAll('.mk-tabs [role=tab]')];
    if (tabs.length !== 4) return ['there are ' + tabs.length + ' tabs'];
    for (const t of tabs) {
      t.click(); await wait(400);
      const shown = tabs.filter(x => document.getElementById(x.getAttribute('aria-controls')).offsetHeight > 0);
      if (shown.length !== 1 || shown[0] !== t) out.push(t.textContent + ' shows ' + (shown.map(x => x.textContent).join(' and ') || 'nothing'));
      if (document.documentElement.scrollWidth > innerWidth) out.push(t.textContent + ' overflows a phone');
    }
    document.getElementById('mk-more').click();
    if (document.querySelectorAll('#mk-co tbody tr').length < 50) out.push('only ' + document.querySelectorAll('#mk-co tbody tr').length + ' companies');
    tabs[0].click(); await wait(200);
    const box = $('#mk-board-idx'), key = k => box.querySelector('.mk-seg button[data-key="' + k + '"]');
    const list = () => Object.fromEntries([...box.querySelectorAll('.mk-rank button')].map(b => [b.dataset.id, b.querySelector('.mk-v').textContent]));
    if (box.querySelectorAll('.mk-plot path.mk-main').length < 3) out.push('the chart has no lines');
    if (Object.keys(list()).length !== document.querySelectorAll('#mk-idx tbody tr').length) out.push('the ranking and the table hold different markets');
    key('month').click(); const local = JSON.stringify(list());
    const modes = box.querySelectorAll('.mk-seg')[1].querySelectorAll('button');
    modes[1].click(); if (JSON.stringify(list()) === local) out.push('US dollars changes nothing');
    modes[0].click();
    for (const k of ['week', 'all', 'month']) { key(k).click(); if (!/ rose\. Best /.test(box.querySelector('.mk-say').textContent)) out.push('no sentence for ' + k); }
    const off = box.querySelector('.mk-rank button[aria-pressed=false]'); const id = off.dataset.id; off.click();
    if (box.querySelector('.mk-rank button[data-id="' + id + '"]').getAttribute('aria-pressed') !== 'true') out.push('a tap on the ranking does not put a market on the chart');
    if (box.querySelectorAll('.mk-rank button[aria-pressed=true]').length > 4) out.push('more than four markets in colour');
    // Calmer (27 Dec 2026, the owner's call): only the chosen lines are drawn, the chart and the
    // table of the same markets are never both on the page, and a chosen country keeps its row.
    if (box.querySelector('.mk-plot path.mk-faint')) out.push('markets nobody chose are drawn behind the chart');
    const both = () => [$('#mk-board-idx .mk-grid').offsetHeight > 0, $('#mk-idx').offsetHeight > 0].join();
    const view = v => box.querySelector('.mk-view button[data-view="' + v + '"]').click(), cc = v => { const s = document.getElementById('mk-cc'); s.value = v; s.dispatchEvent(new Event('change', { bubbles: true })); };
    if (both() !== 'true,false') out.push('Chart shows ' + both());
    view('table'); if (both() !== 'false,true') out.push('Table shows ' + both());
    view('chart'); cc('ke'); if (both() !== 'true,true') out.push('a chosen country has no row under the chart');
    cc(''); if (both() !== 'true,false') out.push('all countries bring the table back under the chart');
    // Table, pressed on both tabs, with and without a country: its first row is right there
    // (27 Dec 2026, the owner on a phone: "table does nothing". Currencies kept the chart's
    // empty 700 px above the rows, and only Stocks was checked).
    for (const [tab, board, rows] of [['stocks', '#mk-board-idx', '#mk-idx'], ['currencies', '#mk-board-fx', '#mk-fx']]) {
      const at = tabs.find(x => x.getAttribute('aria-controls') === tab); at.click(); await wait(200);
      for (const c of ['', 'ke', 'ly']) {
        cc(c); await wait(60);
        const b = $(board + ' .mk-view button[data-view="table"]');
        if (!b || !b.offsetHeight) { out.push('no Table button on ' + tab + (c ? ' for ' + c : '')); continue; }
        b.click(); await wait(60);
        const row = [...document.querySelectorAll(rows + ' tbody tr')].find(r => r.offsetHeight > 0);
        const gap = row ? Math.round(row.getBoundingClientRect().top - b.getBoundingClientRect().bottom) : 9999;
        if (gap > 220) out.push('Table on ' + tab + (c ? ' for ' + c : '') + (row ? ' leaves ' + gap + ' px empty above its first row' : ' shows no rows'));
        $(board + ' .mk-view button[data-view="chart"]').click();
      }
      cc('');
    }
    tabs[0].click(); await wait(200);
    return out;
  });
  if (views.length) fail('markets views: ' + views.slice(0, 5).join('; '));
  for (const bad of ['NaN', 'undefined', 'Infinity']) if (mk.text.includes(bad)) fail('markets page shows "' + bad + '"');
  // Nothing jumps (26 Dec 2026, the owner's call). Paging through the 55 countries keeps the
  // name, the flag, the figures and the tabs in one place, with the phone's file folded and
  // open; a story's photo that comes late lands in a place already kept for it; and an
  // amount past a million in the converter does not push the page.
  await pg.goto(BASE + '#/ke/news', { waitUntil: 'load' }); await pg.waitForTimeout(2500);
  for (const [w, h, open] of [[1536, 730], [1280, 550], [820, 1100], [390, 844], [390, 844, true], [360, 740, true]]) {
    await pg.setViewportSize({ width: w, height: h }); await pg.waitForTimeout(300);
    const steady = await pg.evaluate(async open => {
      const file = document.querySelector('.cv-file-toggle'), at = {}, cut = [];
      if (file && file.offsetHeight && (file.getAttribute('aria-expanded') === 'true') !== !!open) file.click();
      await new Promise(r => setTimeout(r, 400));
      for (const { id } of paths) {
        location.hash = '#/' + id + '/news'; await new Promise(r => setTimeout(r, 60));
        const place = ['.cv-file-toggle', '.cv-identity', '.cv-almanac', '.cv-dots'].map(s => { const b = document.querySelector(s)?.getBoundingClientRect(); return b ? Math.round(b.top) + '+' + Math.round(b.height) : '-'; }).join(' ');
        (at[place] = at[place] || []).push(id);
        const name = document.querySelector(file && file.offsetHeight ? '.cv-file-title strong' : '.cv-id-main .cv-name');
        if (name && name.scrollWidth > name.clientWidth + 1) cut.push(id);
      }
      const sets = Object.entries(at).sort((a, b) => b[1].length - a[1].length);
      return { n: paths.length, odd: sets.slice(1).map(([place, ids]) => ids.join(',') + ' at ' + place), usual: sets[0][0], cut };
    }, open);
    if (steady.n !== 55 || steady.odd.length) fail('country header jumps at ' + w + (open ? ' (open)' : '') + ': ' + steady.odd.slice(0, 4).join('; ') + '; the others at ' + steady.usual);
    if (steady.cut.length) fail('country name cut off at ' + w + ': ' + steady.cut.join(','));
  }
  // Each number once (27 Dec 2026, the owner: simpler, with the same content). On a laptop the
  // investors' page said growth three times and inflation twice, and had two Follow buttons.
  await pg.setViewportSize({ width: 1280, height: 550 }); await pg.goto(BASE + '?once=1#/ng/investors', { waitUntil: 'load' }); await pg.waitForTimeout(3000);
  const once = await pg.evaluate(() => {
    const seen = e => e.getClientRects().length && getComputedStyle(e).visibility !== 'hidden';
    const text = [...document.querySelectorAll('#country-view span,#country-view b,#country-view div,#country-view button')].filter(e => !e.children.length && seen(e)).map(e => e.textContent.trim());
    return { growth: text.filter(t => t === 'GDP growth').length, inflation: text.filter(t => t === 'Inflation').length, follow: text.filter(t => /Follow/.test(t)).length,
      cards: [...document.querySelectorAll('#cv-glance .cv-glance-cell')].filter(e => e.getBoundingClientRect().bottom <= innerHeight).length, facts: document.querySelector('.cv-rail-facts')?.innerText || '',
      asked: performance.getEntriesByType('resource').filter(r => /open-meteo/.test(r.name)).map(r => new URL(r.name).searchParams.get('latitude') + ',' + new URL(r.name).searchParams.get('longitude')) };
  });
  if (once.growth !== 1 || once.inflation !== 1) fail('country page says growth ' + once.growth + ' and inflation ' + once.inflation + ' times on one laptop screen');
  if (once.follow !== 1) fail('country page has ' + once.follow + ' Follow buttons on a laptop');
  // Abuja, and only Abuja: the page used to ask for 0 N 20 E while its map was on the way.
  if (!once.asked.length || once.asked.some(p => !/^9\.\d*,7\.\d*$/.test(p))) fail('Nigeria\'s weather is asked for ' + (once.asked.join(' and ') || 'nowhere') + ', not for Abuja');
  if (once.cards < 6) fail('only ' + once.cards + ' of the six figures show without scrolling at 1280x550');
  if (!/Weather/.test(once.facts) || !/Stock market/.test(once.facts)) fail('Quick facts lost the weather or the stock market: ' + once.facts.replace(/\s+/g, ' ').slice(0, 120));
  // A tap shows what was asked for first and draws the rest after the first picture (28 Dec 2026:
  // one tap in seven was slow for readers). What is drawn late must still be there, whole, and
  // belong to the country on the screen, also for a reader who taps faster than that.
  await pg.setViewportSize({ width: 390, height: 760 });
  await pg.goto(BASE + '?quick=1#/ke/news', { waitUntil: 'load' }); await pg.waitForTimeout(3000);
  const quick = await pg.evaluate(async () => {
    const wait = ms => new Promise(r => setTimeout(r, ms));
    const signals = document.getElementById('cv-panel-signals');
    const at = () => location.hash.split('/')[1];
    const out = { test: window.ASJ_TEST_HOST === true };
    // Farmers' Signals carry live weather, which may land between two readings.
    setStoryLens('diaspora');
    // On to the next country and straight to Signals, in one breath.
    document.getElementById('cv-next').click();
    document.querySelector('#cv-dots [data-panel="1"]').click();
    await wait(1200);
    out.code = at(); out.fast = signals.innerText.trim();
    // The same country, unhurried.
    document.querySelector('#cv-dots [data-panel="0"]').click(); await wait(500);
    document.querySelector('#cv-dots [data-panel="1"]').click(); await wait(900);
    out.slow = signals.innerText.trim();
    // A country left at once must not draw over the one that follows.
    document.querySelector('#cv-dots [data-panel="0"]').click(); await wait(500);
    document.getElementById('cv-next').click(); document.getElementById('cv-next').click(); await wait(900);
    out.name = document.querySelector('.cv-id-main .cv-name, .cv-file-title strong')?.textContent.trim();
    out.want = COUNTRY_INFO[at()]?.name; out.stories = document.querySelectorAll('#cv-panel-news [data-story-key]').length;
    document.getElementById('back-btn').click(); await wait(700);
    out.closed = !document.getElementById('country-view').classList.contains('open') && !document.querySelector('main').inert && !document.body.style.overflow;
    return out;
  });
  if (!quick.test) fail('our own checks are counted as readers: ASJ_TEST_HOST is not set at ' + BASE);
  if (quick.fast.length < 200 || quick.fast !== quick.slow) fail('Signals tapped in a hurry (' + quick.code + ') shows ' + quick.fast.length + ' letters, and ' + quick.slow.length + ' unhurried');
  if (!quick.name || quick.name !== quick.want || !quick.stories) fail('two quick taps on Next show "' + quick.name + '" at the address of ' + quick.want + ', with ' + quick.stories + ' stories');
  if (!quick.closed) fail('closing a country leaves the page behind it blocked');
  await pg.goto(BASE + '?quick=2#/wire', { waitUntil: 'load' }); await pg.waitForTimeout(2500);
  const feed = await pg.evaluate(async () => {
    const wait = ms => new Promise(r => setTimeout(r, ms));
    const list = document.getElementById('wire-results'), box = document.getElementById('wire-search-input'), pick = document.getElementById('wire-topic-select');
    const keys = () => [...list.querySelectorAll('[data-story-key]')].map(e => e.dataset.storyKey);
    const type = async v => { box.value = v; box.dispatchEvent(new Event('input', { bubbles: true })); };
    const out = {};
    // The diaspora reader above is remembered, and that reader's feed is a short one.
    setStoryLens('general'); await wait(500);
    pick.value = [...pick.options].find(o => /business/i.test(o.value)).value; pick.dispatchEvent(new Event('change', { bubbles: true }));
    out.first = keys().length; await wait(500); out.topic = keys().length; out.said = Number((pick.selectedOptions[0].textContent.match(/\((\d+)\)/) || [])[1]);
    pick.value = 'All'; pick.dispatchEvent(new Event('change', { bubbles: true })); await wait(500);
    out.all = keys().length; out.twice = out.all - new Set(keys()).size;
    // Typed faster than the late rows arrive: only the last search may be on the screen.
    await type('a'); await type('ni'); await type('nigeria'); await wait(700); out.typed = keys().join();
    await type(''); await wait(500); await type('nigeria'); await wait(700); out.calm = keys().join();
    return out;
  });
  if (feed.first < Math.min(10, feed.said) || feed.topic !== Math.min(60, feed.said)) fail('Business says ' + feed.said + ' stories and lists ' + feed.topic + ' (' + feed.first + ' at once)');
  if (feed.all < 50 || feed.twice) fail('the feed lists ' + feed.all + ' stories, ' + feed.twice + ' of them twice');
  if (!feed.typed || feed.typed !== feed.calm) fail('a search typed quickly lists other stories than the same one typed slowly');
  // The two filters over the stories, in every language: they were cut off in seven of nine on
  // a phone, and English, where we look first, was not one of them (28 Dec 2026).
  // Measured from data/i18n, where the words are written: data/lang-*.js is rebuilt from it at night.
  await pg.setViewportSize({ width: 360, height: 740 });
  await pg.goto(BASE + '?filters=1#/wire', { waitUntil: 'load' }); await pg.waitForTimeout(1500);
  const filters = await pg.evaluate(async langs => {
    const c = document.createElement('canvas').getContext('2d'), out = [];
    const picks = [...document.querySelectorAll('#wire-view .wire-pick select')].filter(s => s.getClientRects().length);
    for (const l of ['en', ...langs]) {
      const words = l === 'en' ? {} : JSON.stringify(await (await fetch('/data/i18n/' + l + '.json')).json());
      const say = en => l === 'en' ? en : (words.match(new RegExp('"' + en + '":"([^"]+)"')) || [])[1];
      picks.forEach((s, i) => { const cs = getComputedStyle(s); c.font = cs.fontWeight + ' ' + cs.fontSize + ' ' + cs.fontFamily; const t = say(['All readers', 'All topics'][i]);
        out.push({ l, t, over: t ? Math.round(c.measureText(t).width - (s.clientWidth - parseFloat(cs.paddingLeft) - parseFloat(cs.paddingRight))) : 999 }); });
    }
    return out;
  }, ['fr', 'pt', 'sw', 'ar', 'am', 'ha', 'so', 'zu']);
  if (filters.length !== 18) fail('the stories page shows ' + filters.length / 9 + ' filters, not two');
  // CI's stand-in fonts run wider than a phone's.
  for (const x of filters) if (x.over > 14) fail('filter "' + x.t + '" is cut off by ' + x.over + ' px on a phone (' + x.l + ')');
  // Every topic a reader is offered has stories, as many as it says (28 Dec 2026: Farmers was
  // offered "Sport (14)", which was everyone's count, and it led to an empty page).
  const topics = await pg.evaluate(async () => {
    const wait = ms => new Promise(r => setTimeout(r, ms)), bad = [];
    const L = document.getElementById('wire-lens-select'), T = document.getElementById('wire-topic-select');
    const set = async (s, v) => { s.value = v; s.dispatchEvent(new Event('change', { bubbles: true })); await wait(60); };
    let tried = 0;
    for (const lens of ['farmers', 'investors', 'diaspora', 'general']) {
      await set(L, lens);
      for (const [v, said] of [...T.options].map(o => [o.value, +(o.textContent.match(/\((\d+)\)/) || [])[1] || 0])) {
        await set(T, v); tried++;
        const n = document.querySelectorAll('#wire-results .wire-item,#wire-results .wire-hero').length;
        if (!n || (said && said <= 60 && n !== said)) bad.push(lens + ' ' + v + ' says ' + said + ', shows ' + n);
      }
      await set(T, 'All');
    }
    return { tried, bad };
  });
  if (topics.tried < 12) fail('only ' + topics.tried + ' reader and topic pairs could be tried');
  if (topics.bad.length) fail('topics that lead nowhere or count wrong: ' + topics.bad.slice(0, 6).join('; '));
  await pg.setViewportSize({ width: 1280, height: 550 });
  // Two boxes that both say "Not reported" tell the reader nothing (28 Dec 2026).
  for (const [id, lens] of [['gq', 'diaspora'], ['er', 'investors'], ['ke', 'diaspora']]) {
    await pg.goto(BASE + '?boxes=' + id + '#/' + id + '/' + lens, { waitUntil: 'load' }); await pg.waitForTimeout(2500);
    const box = await pg.evaluate(() => { const all = [...document.querySelectorAll('#cv-glance .cv-glance-cell')]; return { n: all.length, none: all.filter(e => /Not reported|Last reported/.test(e.textContent)).length }; });
    if (box.n < 2 || box.n % 2 || box.none > 1) fail(id + ' ' + lens + ': ' + box.n + ' overview boxes, ' + box.none + ' of them with nothing reported');
  }
  const tiles = await pg.evaluate(() => Object.keys(COUNTRY_INFO).flatMap(id => ['farmers', 'investors', 'diaspora'].filter(g => { const d = document.createElement('div'); d.innerHTML = factGridHtml(id, g); return d.querySelectorAll('.cv-fact.is-missing').length > 1; }).map(g => id + ' ' + g)));
  if (tiles.length) fail('sections with more than one tile that says nothing: ' + tiles.join(', '));
  const late = await ctx.newPage(); await late.setViewportSize({ width: 390, height: 844 });
  // Seven days of weather for a town the reader picks (27 Dec 2026), from a stand-in forecast:
  // the farther south, the wetter.
  await ctx.route('https://api.open-meteo.com/**', r => {
    const lat = Number(new URL(r.request().url()).searchParams.get('latitude')), wet = lat < -1 ? 2 : 1;
    r.fulfill({ status: 200, contentType: 'application/json', body: JSON.stringify({ current: { temperature_2m: 24, weather_code: 2, wind_speed_10m: 5 }, daily: { time: [0, 1, 2, 3, 4, 5, 6].map(d => new Date(Date.UTC(2027, 0, 4 + d)).toISOString().slice(0, 10)),
      weather_code: [45, 45, 61, 3, 3, 3, 3], temperature_2m_max: Array(7).fill(28.4), temperature_2m_min: Array(7).fill(15.6), precipitation_sum: [0, 0, 6 * wet, 2, 0.4, 0, 0], cloud_cover_mean: Array(7).fill(20) } }) });
  });
  await late.goto(BASE + '?days=1#/ke/farmers', { waitUntil: 'load' });
  const days = await late.evaluate(async () => {
    const wait = ms => new Promise(r => setTimeout(r, ms)), card = () => [...(document.querySelector('[data-glance-target="cv-days"]')?.children || [])].map(x => x.textContent.trim()).join(' ');
    for (let i = 0; i < 80 && !/Nairobi/.test(card()); i++) await wait(100);
    const first = card(); document.querySelector('[data-glance-target="cv-days"]')?.click(); await wait(300);
    const rows = [...document.querySelectorAll('.cv-day-list li')].map(li => li.innerText.replace(/\s+/g, ' ')), pick = document.querySelector('.cv-days-town select');
    const kisumu = pick && [...pick.options].find(o => o.text === 'Kisumu');
    if (kisumu) { pick.value = kisumu.value; pick.dispatchEvent(new Event('change', { bubbles: true })); await wait(500); }
    const got = { first, rows: rows.length, today: rows[0], wet: rows[2], second: card(), kept: localStorage.getItem('asj:towns'), wide: document.getElementById('country-view').scrollWidth - innerWidth };
    localStorage.removeItem('asj:towns');
    return got.first === 'Rain, next 7 days 14 mm Most on Wednesday \u00b7 Nairobi' && got.rows === 7 && /^Today Clear 28\u00b0 16\u00b0 0 mm$/.test(got.today) && /^Wednesday Rain .* 12 mm$/.test(got.wet) &&
      got.second === 'Rain, next 7 days 8 mm Most on Wednesday \u00b7 Kisumu' && /"ke"/.test(got.kept || '') && got.wide <= 0 ? '' : JSON.stringify(got);
  });
  if (days) fail('the seven days of weather are not right: ' + days);
  await ctx.unroute('https://api.open-meteo.com/**');
  holdPhotos = 3000;
  await late.goto(BASE + '#/ke/news', { waitUntil: 'load' }); await late.waitForTimeout(1800);
  const rowsAt = () => late.evaluate(() => { const top = document.querySelector('.cv-dots').getBoundingClientRect().top; return { photos: document.querySelectorAll('.cv-row-photo img').length, at: [...document.querySelectorAll('#cv-cards .cv-brief-title')].slice(0, 3).map(t => Math.round(t.getBoundingClientRect().top - top)).join() }; });
  const before = await rowsAt(); await late.waitForTimeout(4000); const after = await rowsAt(); holdPhotos = 0;
  if (before.photos || !after.photos) fail('the late-photo check did not see photos come late (' + before.photos + ', then ' + after.photos + ')');
  if (before.at !== after.at) fail('headlines jump when the photos come: ' + before.at + ' then ' + after.at);
  // One sound at a time: a reading that starts stops the anthem, and the anthem stops a reading.
  const sound = await late.evaluate(async () => {
    const kit = window.ASJ_STORY_KIT, was = kit?.stopListening; let stopped = 0;
    if (!kit) return 'no story kit';
    kit.stopListening = () => { stopped++; };
    document.getElementById('cv-anthem-btn').click();
    const on = audioChannel.type === 'anthem'; window.dispatchEvent(new CustomEvent('asj:sound')); const off = !audioChannel.type; kit.stopListening = was;
    return stopped && on && off ? '' : 'reading stopped ' + stopped + ', anthem on ' + on + ', then off ' + off;
  });
  if (sound) fail('the anthem and the reading voice play together: ' + sound);
  // Listen above a list (26 Dec 2026): the recording of each story in turn, and the device
  // voice only for one that has none.
  const heard = await late.evaluate(async () => {
    const said = [], wait = ms => new Promise(r => setTimeout(r, ms)), was = [window.fetch, HTMLMediaElement.prototype.play, SpeechSynthesis.prototype.speak];
    const slugs = [...document.querySelectorAll('#cv-cards .cv-news-row [data-story-key]')].slice(0, 3).map(b => findPublishedStory(b.dataset.storyKey).story.slug);
    if (slugs.length < 3) return '';
    const items = { [slugs[0]]: [9, '2026-12-26', 'a'], [slugs[2]]: [9, '2026-12-26', 'c'] };
    window.fetch = (u, o) => String(u).includes('/data/audio') ? Promise.resolve(new Response(JSON.stringify(String(u).includes('/ke.json') ? { base: 'https://recordings.test/', items } : { items: {} }))) : was[0](u, o);
    HTMLMediaElement.prototype.play = function () { const src = this.querySelector('source').src; if (src.startsWith('http')) { said.push(slugs.findIndex(s => src === 'https://recordings.test/2026-12-26/ke-' + s + '.mp3')); setTimeout(() => this.dispatchEvent(new Event('ended')), 20); } return Promise.resolve(); };
    SpeechSynthesis.prototype.speak = function (u) { if (u.text.trim()) { said.push('voice'); setTimeout(() => u.onend && u.onend(), 20); } };
    const load = HTMLMediaElement.prototype.load; HTMLMediaElement.prototype.load = () => {};
    mountCountryListen(); document.querySelector('#cv-listen .asj-listen-play').click(); await wait(900);
    window.ASJ_STORY_KIT.stopListening(); [window.fetch, HTMLMediaElement.prototype.play, SpeechSynthesis.prototype.speak] = was; HTMLMediaElement.prototype.load = load;
    const order = said.filter((x, i) => x !== said[i - 1]).slice(0, 3).join();
    return order === '0,voice,2' ? '' : order || 'silence';
  });
  if (heard) fail('Listen above the country list does not play the recordings in turn: ' + heard);
  // The reading goes on in another country and over a story, and stops on the front page
  // (27 Dec 2026). The voice is stood in for: it starts and never ends.
  const roams = await late.evaluate(async () => {
    const wait = ms => new Promise(r => setTimeout(r, ms)), was = SpeechSynthesis.prototype.speak, bar = () => document.querySelector('.hear-bar .hear-now span')?.textContent || '';
    SpeechSynthesis.prototype.speak = () => {};
    const got = {};
    mountCountryListen(); document.querySelector('#cv-listen .asj-listen-play').click(); await wait(400);
    const first = bar();
    location.hash = '#/ug/news'; await wait(1500);
    got.uganda = document.getElementById('cv-name').textContent === 'Uganda' && bar() === first;
    document.querySelector('.hear-now')?.click(); await wait(1200);
    got.story = storyReader.classList.contains('open') && storyReader.textContent.includes(first) && bar() === first;
    history.back(); await wait(700);
    got.after = !storyReader.classList.contains('open') && bar() === first;
    closeCountry(); await wait(400);
    got.front = !bar();
    SpeechSynthesis.prototype.speak = was;
    return first && Object.values(got).every(Boolean) ? '' : JSON.stringify({ first, ...got });
  });
  if (roams) fail('a reading does not carry on between pages, or does not stop on the front page: ' + roams);
  // One search for countries, money, pages and stories, opened with / on a computer.
  const search = await late.evaluate(async () => {
    const wait = ms => new Promise(r => setTimeout(r, ms)), box = document.getElementById('cf-input'), sheet = document.getElementById('country-finder');
    document.body.dispatchEvent(new KeyboardEvent('keydown', { key: '/', bubbles: true, cancelable: true })); await wait(300);
    if (sheet.hidden) return '/ does not open it';
    const top = q => { box.value = q; box.dispatchEvent(new Event('input')); const li = document.querySelector('#cf-list li'); return li ? li.className + ' ' + li.textContent : 'nothing'; };
    const blank = (top(''), document.querySelectorAll('#cf-list li').length);
    const head = Object.values(AI_BRIEFS).flat().find(s => s && s.headline).headline, story = (top(head), [...document.querySelectorAll('#cf-list .cf-story')].some(li => li.textContent === head));
    const got = { blank, kenya: top('kenya'), naira: top('naira'), planting: top('planting'), story };
    // A slip of the finger still finds the country, and a place elsewhere is not taken for one.
    const first = q => { box.value = q; box.dispatchEvent(new Event('input')); return document.querySelector('#cf-list li')?.dataset.country || ''; };
    const slips = { kenia: 'ke', ethopia: 'et', marocco: 'ma', algerie: 'dz', 'cote divoire': 'ci', 'ivory cost': 'ci', camerun: 'cm', lybia: 'ly', mozambik: 'mz', zimbabew: 'zw', nairoby: 'ke', rsa: 'za', soudan: 'sd', qatar: '', dubai: '', bulgaria: '', xqzvw: '' };
    got.slips = Object.entries(slips).filter(([q, id]) => first(q) !== id).map(([q, id]) => q + ' gives ' + (first(q) || 'nothing') + ', not ' + (id || 'nothing')).join('; ');
    window.__countryFinder.close(); await wait(300);
    return !got.slips && blank === 55 && /^cf-country Kenya/.test(got.kenya) && /^cf-rate /.test(got.naira) && got.planting === 'cf-page What to plant' && story ? '' : JSON.stringify(got);
  });
  if (search) fail('Search does not find what it should: ' + search);
  await late.goto(BASE + 'markets/', { waitUntil: 'load' }); await late.waitForTimeout(1500);
  const typed = await late.evaluate(async () => {
    document.getElementById('mk-tab-convert')?.click(); await new Promise(r => setTimeout(r, 600));
    const top = () => Math.round(document.querySelector('.mk-foot').getBoundingClientRect().top + scrollY), amt = document.querySelector('#convert .fxc-amt');
    if (!amt) return 'the converter is missing';
    const type = async v => { amt.value = v; amt.dispatchEvent(new InputEvent('input', { bubbles: true })); await new Promise(r => setTimeout(r, 60)); return top(); };
    const small = await type('5'), large = await type('5000000'); await type('100');
    return small === large ? '' : small + ' then ' + large;
  });
  if (typed) fail('a large amount in the converter moves the page: ' + typed);
  await late.close();
  // Story pages on a phone (iPhone 13's 390x664 visible area): Listen on the topic row,
  // share after the body, every outlet in the byline, and the opening sentence on the
  // first screen. Pages name their scripts by absolute URL; serve those from this checkout.
  await pg.setViewportSize({ width: 390, height: 664 });
  await ctx.route(/^https:\/\/africanstreetjournal\.com\//, r => {
    const f = path.join(root, decodeURIComponent(new URL(r.request().url()).pathname));
    if (!f.startsWith(root) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) return r.fulfill({ status: 404, body: '' });
    r.fulfill({ status: 200, contentType: types[path.extname(f)] || 'application/octet-stream', body: fs.readFileSync(f) });
  });
  // Redirect pages (a withdrawn or repeated story pointing at the one that stands) have no
  // story to measure; they carry a meta refresh and nothing else.
  const isRedirect = dir => /http-equiv="refresh"/.test(fs.readFileSync(path.join(root, 'ke', dir, 'index.html'), 'utf8').slice(0, 2000));
  const storyDirs = fs.readdirSync(path.join(root, 'ke'), { withFileTypes: true }).filter(d => d.isDirectory() && fs.existsSync(path.join(root, 'ke', d.name, 'index.html'))).map(d => d.name).filter(d => !isRedirect(d)).sort().slice(0, 10);
  let firstShown = 0;
  for (const dir of storyDirs) {
    await pg.goto(BASE + 'ke/' + dir + '/', { waitUntil: 'load' }); await pg.waitForTimeout(700);
    const st = await pg.evaluate(() => {
      const head = document.querySelector('.story-head'); const para = head && head.nextElementSibling;
      if (!head || !para) return null;
      const text = para.textContent; const m = text.match(/^.*?[.!?](?=\s+[A-Z"\u201c]|$)/); const len = m ? m[0].length : text.length;
      const w = document.createTreeWalker(para, NodeFilter.SHOW_TEXT); let n = 0, node, end = null;
      while ((node = w.nextNode())) { if (n + node.length >= len) { const r = document.createRange(); r.setStart(node, Math.max(0, len - n - 1)); r.setEnd(node, len - n); end = r.getBoundingClientRect().bottom; break; } n += node.length; }
      const article = head.parentElement; const kids = [...article.children];
      const share = article.querySelector('.share'); const srcs = new Set([...article.querySelectorAll('.src a')].map(a => a.textContent.trim().toLowerCase()));
      return { end, vh: innerHeight, listenOnMeta: !!head.querySelector('.meta .asj-listen'), shareAfter: !share || kids.indexOf(share.closest('.share-after') || share) > kids.indexOf(para),
        byline: (head.querySelector('.byline') || {}).textContent || '', srcs: srcs.size };
    });
    if (!st) { fail('story ke/' + dir + ' has no head or body'); continue; }
    if (st.end !== null && st.end <= st.vh) firstShown++;
    if (!st.shareAfter) fail('story ke/' + dir + ': share buttons sit above the story');
    if (st.srcs > 1 && !/^\s*Sources:/.test(st.byline)) fail('story ke/' + dir + ': byline names one of ' + st.srcs + ' outlets');
  }
  console.log('story pages: opening sentence on the first phone screen on ' + firstShown + ' of ' + storyDirs.length);
  if (storyDirs.length && firstShown < Math.ceil(storyDirs.length * 0.8)) fail('opening sentence on the first phone screen on only ' + firstShown + ' of ' + storyDirs.length + ' story pages');
  errs.forEach(e => fail('tools page error: ' + e));
  await ctx.close();
}
// The front page in the hand (28 Dec 2026). Nothing hops as it opens; the podcast has its
// button; the first tap on a country puts it in the card, with its top story or its rate, and
// the second opens it; and the podcast goes on over a country's page, with a bar to stop it.
for (const [w, h, lang] of [[390, 664, 'en'], [320, 568, 'so'], [430, 800, 'ar']]) {
  const ctx = await browser.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  await ctx.route(/cloudflareinsights|googleapis|gstatic|open\.er-api|open-meteo|flagcdn|ask\.africanstreetjournal/, r => r.abort());
  // No sound comes from a test machine: play and pause only change the state.
  await ctx.addInitScript(() => {
    const on = new WeakSet(), P = HTMLMediaElement.prototype;
    Object.defineProperty(P, 'paused', { get() { return !on.has(this); } });
    P.play = function () { on.add(this); this.dispatchEvent(new Event('play')); return Promise.resolve(); };
    P.pause = function () { on.delete(this); this.dispatchEvent(new Event('pause')); };
  });
  const pg = await ctx.newPage(); const errs = [], at = w + 'x' + h + ' ' + lang + ' front page: ';
  pg.on('pageerror', e => errs.push(String(e)));
  await pg.goto(BASE + '?notrack=1&lang=' + lang, { waitUntil: 'load' }); await pg.waitForTimeout(4500);
  const start = await pg.evaluate(async () => {
    let moved = 0, hop = 0; const what = [];
    new PerformanceObserver(l => { for (const e of l.getEntries()) { moved += e.value; for (const s of e.sources) { const d = Math.abs(s.currentRect.y - s.previousRect.y); if (d > hop) hop = d; if (d > 4) what.push((s.node?.id || s.node?.className || s.node?.nodeName || '?') + ' ' + Math.round(s.previousRect.y) + '>' + Math.round(s.currentRect.y)); } } }).observe({ type: 'layout-shift', buffered: true });
    await new Promise(r => setTimeout(r, 200));
    const box = s => document.querySelector(s)?.getBoundingClientRect(), pill = box('.mobile-masthead .pod-pill'), bad = [];
    if (!pill || pill.width < 30 || pill.height < 44) bad.push('no podcast button');
    else for (const s of ['.mobile-masthead .lang-pick', '.mobile-wire-entry', '.title-block h1']) { const b = box(s); if (b && pill.left < b.right && b.left < pill.right && pill.top < b.bottom && b.top < pill.bottom) bad.push('the podcast button lies on ' + s); }
    if (document.documentElement.scrollWidth > innerWidth) bad.push('scrolls sideways');
    return { moved, hop, what, bad };
  });
  start.bad.forEach(b => fail(at + b));
  // Up and down is a hop. Sideways is a centred line turning from English into Arabic, which
  // is held only to Google's own limit (0.044 there).
  if (start.hop > 4) fail(at + 'hops ' + Math.round(start.hop) + 'px as it opens (' + start.what.join('; ') + ')');
  if (start.moved > 0.1) fail(at + 'moves as it opens (' + start.moved.toFixed(3) + ')');
  const tap = async id => {
    const spot = await pg.evaluate(code => { const [x, y] = pinSpot(paths.findIndex(p => p.id === code)), r = canvas.getBoundingClientRect(); return [r.left + (x + 0.41) * r.width / 1000, r.top + (y + 2) * r.height / 1001]; }, id);
    await pg.touchscreen.tap(...spot); await pg.waitForTimeout(700);
    return pg.evaluate(() => {
      const card = document.getElementById('home-front-top'), panel = card.querySelector('.hf-pick');
      return { open: countryView.classList.contains('open') ? location.hash : '', picked: mapPicked, tall: Math.round(card.getBoundingClientRect().height), story: panel?.querySelector('[data-home-story]')?.dataset.homeStory || '',
        text: panel?.innerText || '', cut: !!panel && panel.scrollHeight > panel.clientHeight + 1, tag: tooltip.classList.contains('show') };
    });
  };
  const tall = await pg.evaluate(() => Math.round(document.getElementById('home-front-top').getBoundingClientRect().height));
  await pg.locator('.mobile-masthead .pod-pill').tap();
  const ke = await tap('ke');
  if (ke.open || ke.picked !== 'ke' || ke.story !== 'slot:ke:0' || ke.tag) fail(at + 'one tap on Kenya gives ' + JSON.stringify(ke));
  const front = await pg.evaluate(() => ({ time: document.querySelector('.mobile-masthead .pod-pill').innerText.trim(), bar: !!document.querySelector('.hear-bar') }));
  if (!/^\d+:\d\d$/.test(front.time) && w > 340) fail(at + 'the podcast button reads "' + front.time + '" while it plays');
  if (front.bar) fail(at + 'the listening bar lies on the front page');
  await pg.locator('#map-view [data-view=money]').tap(); await pg.waitForTimeout(1200);
  const all = await pg.evaluate(() => { pickCountry(''); const p = document.querySelector('#home-front-top .hf-pick'); return { ups: p?.querySelectorAll('.hf-moves .mv-up > span').length, downs: p?.querySelectorAll('.hf-moves .mv-down > span').length, cut: !!p && p.scrollHeight > p.clientHeight + 1 }; });
  if (!(all.ups + all.downs) || all.cut) fail(at + 'the money card shows ' + JSON.stringify(all));
  const zm = await tap('zm');
  if (zm.open || zm.picked !== 'zm' || !/[\d.]+ ZMW/.test(zm.text)) fail(at + 'one tap on Zambia in the money view gives ' + JSON.stringify(zm));
  for (const st of [ke, zm]) if (st.tall !== tall || st.cut) fail(at + 'the card changed its size or cuts its words (' + tall + ' to ' + st.tall + ')');
  const inside = await tap('zm');
  if (!inside.open.startsWith('#/zm') || inside.picked) fail(at + 'the second tap on Zambia gives ' + JSON.stringify(inside));
  const heard = await pg.evaluate(async () => {
    const bar = document.querySelector('.hear-bar'), was = !!bar;
    bar?.querySelector('.hear-stop').click(); await new Promise(r => setTimeout(r, 200));
    return [was, !!document.querySelector('.hear-bar')];
  });
  if (!heard[0] || heard[1]) fail(at + 'over a country the listening bar is ' + (heard[0] ? 'still there after Stop' : 'missing'));
  errs.forEach(e => fail(at + 'page error: ' + e));
  await ctx.close();
}
// A story page of an earlier day gives its country's newest stories, today's first. The page
// read most in the last week of 2026 was twelve days old and offered that day's news from
// three other countries. And no story page moves while it is read: until 28 Dec 2026 the map
// card pushed the sources 177px down as the reader reached them.
for (const [cc, w, h] of [['er', 390, 760], ['cf', 1280, 550], ['sc', 390, 760], ['eg', 1280, 550]]) {
  const before = JSON.parse(fs.readFileSync(path.join(root, 'data/earlier/' + cc + '.json'), 'utf8').replace(/^\uFEFF/, ''));
  const feed = [...fs.readFileSync(path.join(root, cc, 'feed.xml'), 'utf8').matchAll(/<item>[\s\S]*?<link>https?:\/\/[^/]+(\/[^<]+)<\/link>/g)].map(m => m[1]);
  const old = before.find(e => fs.existsSync(path.join(root, e.u, 'index.html')) && !feed.includes(e.u));
  if (!old || !feed.length) { console.log('older story pages: nothing to open for ' + cc); continue; }
  const ctx = await browser.newContext({ viewport: { width: w, height: h } });
  await ctx.route(/cloudflareinsights|googleapis|gstatic/, r => r.abort());
  const pg = await ctx.newPage(); const errs = [];
  pg.on('pageerror', e => errs.push(String(e)));
  // A slow phone paints the words well before this script comes: what it adds must not push them.
  await ctx.route(/info-panel/, async r => { await new Promise(s => setTimeout(s, 900)); await r.continue(); });
  const read = async u => {
    await pg.goto(BASE + u.slice(1), { waitUntil: 'load' }); await pg.waitForTimeout(700);
    return pg.evaluate(async () => {
      let moved = 0; const what = [];
      new PerformanceObserver(l => { for (const e of l.getEntries()) {
        moved += e.value;
        if (e.value > 0.01) what.push(Math.round(scrollY) + 'px: ' + e.sources.slice(0, 3).map(s => (s.node?.className || s.node?.nodeName || '?') + ' ' + Math.round(s.previousRect.y) + '>' + Math.round(s.currentRect.y)).join(', '));
      } }).observe({ type: 'layout-shift', buffered: true });
      for (let y = 0; y < document.body.scrollHeight; y += 150) { scrollTo(0, y); await new Promise(r => setTimeout(r, 80)); }
      await new Promise(r => setTimeout(r, 900));
      const related = document.querySelector('nav.related');
      return { moved, what, shown: getComputedStyle(related).visibility, lists: related.querySelectorAll(':scope > ul').length,
        edition: [...related.querySelectorAll('a.open')].pop()?.pathname + ([...related.querySelectorAll('a.open')].pop()?.search || ''),
        latest: [...related.querySelectorAll('.asj-kit-latest a')].map(a => a.pathname),
        thread: [...related.querySelectorAll('.thread a')].map(a => a.pathname), card: document.querySelector('.asj-kit-visual')?.className || '' };
    });
  };
  const was = await read(old.u), at = cc + ' at ' + w + 'px: ';
  // A story already under "Earlier on this story" is not offered again (on 2 Jan 2027 the
  // newest Seychelles story was the follow-up of the older page the check opened).
  const first = feed.find(u => u !== old.u && !was.thread.includes(u));
  if (was.latest[0] !== first) fail(at + 'an older story page starts its list with ' + was.latest[0] + ', not ' + first);
  if (was.lists) fail(at + 'an older story page still shows the lists of its own day');
  if (was.latest.includes(old.u)) fail(at + 'an older story page lists itself');
  const now = await read(feed[0]);
  if (now.latest.length) fail(at + 'a story page of today lost its own lists');
  for (const [name, st] of [['older', was], ['today\'s', now]]) {
    if (st.shown !== 'visible') fail(at + 'the lists under the ' + name + ' story stayed hidden');
    if (/is-coming/.test(st.card)) fail(at + 'the map card of the ' + name + ' story never came');
    // 0.1 is where Google stops calling a page steady.
    if (st.moved > 0.1) fail(at + 'the ' + name + ' story moves while it is read (' + st.moved.toFixed(3) + '; ' + st.what.join('; ') + ')');
    // The link to the story in a language of its country is in the page, not added by a script.
    const file = fs.readFileSync(path.join(root, name === 'older' ? old.u : feed[0], 'index.html'), 'utf8');
    // (A page is built again after a merge, so one from an older version is not asked.)
    const built = Number((/static-pages\.css\?v=(\d+)/.exec(file) || [])[1] || 0);
    if (built >= 228 && cc === 'er' && /hreflang="am"/.test(file) && !/<p class="meta asj-lang-note"><a [^>]*lang="am"/.test(file)) fail(at + 'the ' + name + ' story has an Amharic page and does not say so in its own HTML');
    // It led back to the same story on 13,000 pages.
    if (st.edition !== '/') fail(at + '"Open today\'s edition" under the ' + name + ' story goes to ' + st.edition);
  }
  errs.forEach(e => fail(at + 'page error: ' + e));
  await ctx.close();
}
// The same in the other languages: the country's newest stories, in the reader's language. And
// the box that asks how the translation reads is a question and three buttons until one is
// pressed, not a form between the story and the news.
for (const [seg, cc, w, h] of [['fr', 'sn', 390, 760], ['ar', 'eg', 1280, 550], ['ha', 'ng', 390, 760]]) {
  const file = path.join(root, 'data/earlier/' + seg + '/' + cc + '.json');
  const page = path.join(root, seg, cc, 'index.html');
  if (!fs.existsSync(file) || !fs.existsSync(page)) { console.log('older translated pages: nothing to open for ' + seg + '/' + cc); continue; }
  const list = [...fs.readFileSync(page, 'utf8').matchAll(new RegExp('<li><a href="(/' + seg + '/' + cc + '/[a-z0-9-]+/)"', 'g'))].map(m => m[1]);
  const limit = Date.now() - 3 * 864e5;
  const old = JSON.parse(fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, '')).find(e => Date.parse(e.d) < limit && fs.existsSync(path.join(root, e.u, 'index.html')) && !list.slice(0, 2).includes(e.u));
  if (!old || list.length < 2) { console.log('older translated pages: nothing old enough for ' + seg + '/' + cc); continue; }
  const ctx = await browser.newContext({ viewport: { width: w, height: h } });
  await ctx.route(/cloudflareinsights|googleapis|gstatic|jotform/, r => r.abort());
  const pg = await ctx.newPage(); const errs = [], at = old.u + ' at ' + w + 'px: ';
  pg.on('pageerror', e => errs.push(String(e)));
  await pg.goto(BASE + old.u.slice(1), { waitUntil: 'load' }); await pg.waitForTimeout(1200);
  const st = await pg.evaluate(async () => {
    const nav = document.querySelector('nav.related'), box = document.querySelector('.asj-fb');
    const seen = e => !!e && e.getClientRects().length > 0;
    const out = { shown: getComputedStyle(nav).visibility, latest: [...nav.querySelectorAll('.asj-kit-latest a')].map(a => a.pathname), lists: nav.querySelectorAll(':scope > ul').length, heads: nav.querySelectorAll(':scope > h2').length };
    if (box) {
      out.closed = !seen(box.querySelector('textarea')) && !seen(box.querySelector('.asj-fb-send'));
      box.querySelectorAll('.asj-fb-opts button')[1].click();
      out.open = seen(box.querySelector('textarea')) && seen(box.querySelector('.asj-fb-send'));
    }
    return out;
  });
  if (st.shown !== 'visible') fail(at + 'the lists under the story stayed hidden');
  if (st.latest[0] !== list[0]) fail(at + 'an older translated story starts its list with ' + st.latest[0] + ', not ' + list[0]);
  if (st.lists !== 1 || st.heads !== 1) fail(at + 'an older translated story shows ' + st.lists + ' lists under ' + st.heads + ' headings');
  if (st.latest.includes(old.u)) fail(at + 'an older translated story lists itself');
  if (st.closed === false) fail(at + 'the feedback form is open before anyone asked for it');
  if (st.open === false) fail(at + 'the note of the feedback form does not open');
  errs.forEach(e => fail(at + 'page error: ' + e));
  await ctx.close();
}
// A story that is gone says so in the reader's language and leads to that country's news.
for (const [from, to, lang] of [['fr/sn/gone-123456/', '/fr/sn/', 'fr'], ['ar/eg/gone-123456/', '/ar/eg/', 'ar'], ['soomaali/so/gone-123456/', '/soomaali/', 'so'], ['ke/gone-123456/', '/ke/', 'en']]) {
  if (!fs.existsSync(path.join(root, to, 'index.html'))) { console.log('not-found page: no ' + to + ' here'); continue; }
  const ctx = await browser.newContext({ viewport: { width: 390, height: 760 } });
  await ctx.route(/cloudflareinsights|googleapis|gstatic|jotform/, r => r.abort());
  const pg = await ctx.newPage();
  await pg.goto(BASE + from, { waitUntil: 'load' });
  const st = await pg.evaluate(() => ({ lang: document.documentElement.lang, go: document.getElementById('go').getAttribute('href'), said: document.getElementById('title').textContent }));
  if (st.lang !== lang || (lang !== 'en') !== !/find that page/.test(st.said)) fail('the not-found page for ' + from + ' says "' + st.said + '" (' + st.lang + ')');
  if (st.go !== to) fail('the not-found page for ' + from + ' leads to ' + st.go + ', not ' + to);
  try { await pg.waitForURL(u => u.pathname === to, { timeout: 6000 }); } catch { fail('the not-found page for ' + from + ' does not go to ' + to); }
  await ctx.close();
}
await browser.close(); server.close();

// Market data must never carry a fake or impossible number.
const today = Date.now();
const markets = JSON.parse(fs.readFileSync(path.join(root, 'data/markets.json'), 'utf8'));
for (const [id, m] of Object.entries(markets)) {
  if (!m || !m.asOf || !Number.isFinite(Date.parse(m.asOf))) fail('markets ' + id + ' has no valid asOf');
  else if (Date.parse(m.asOf) > today + 2 * 864e5) fail('markets ' + id + ' asOf is in the future');
  for (const c of (m.companies || [])) if (!(Number(c.cap) > 0) || !Number.isFinite(Number(c.change))) fail('markets ' + id + ' ' + c.t + ' bad number');
}
const ijs = path.join(root, 'data/indices.js');
if (fs.existsSync(ijs)) {
  const o = JSON.parse(fs.readFileSync(ijs, 'utf8').replace(/^[\s\S]*?window\.ASJ_INDICES = /, '').replace(/;\s*$/, ''));
  for (const [k, r] of Object.entries(o.indices || {})) {
    if (!(r.level > 0)) fail('index ' + k + ' level not positive');
    if (r.changePct != null && Math.abs(r.changePct) > 25) fail('index ' + k + ' implausible move ' + r.changePct);
    if (!Number.isFinite(Date.parse(r.date)) || Date.parse(r.date) > today + 2 * 864e5) fail('index ' + k + ' bad date ' + r.date);
  }
} else fail('data/indices.js missing');

// Privacy: the owner's personal details must never ship.
// Only hello@africanstreetjournal.com may be published; no personal names or other inboxes.
const banned = [/jnkaranja007@/i, /karanja/i, /africanstreetj@gmail/i, /[a-z0-9._%+-]+@gmail\.com/i];
const walk = d => fs.readdirSync(d, { withFileTypes: true }).flatMap(e => e.name.startsWith('.') || e.name === 'node_modules' || e.name === 'tools' ? [] : e.isDirectory() ? walk(path.join(d, e.name)) : [path.join(d, e.name)]);
const ALLOWED_EMAIL = 'hello@africanstreetjournal.com';
const emailRe = /mailto:([^"'?\s<>]+)|\b[a-z0-9._%+-]+@(?:gmail|yahoo|outlook|hotmail|icloud|proton(?:mail)?)\.[a-z]+\b|\b[a-z0-9._%+-]+@africanstreetjournal\.com\b/gi;
for (const f of walk(root)) if (/\.(html|js|xml|json|css|txt)$/.test(f)) {
  const s = fs.readFileSync(f, 'utf8');
  for (const b of banned) if (b.test(s)) fail('private detail in ' + path.relative(root, f));
  for (const m of s.matchAll(emailRe)) { const addr = (m[1] || m[0]).toLowerCase(); if (addr !== ALLOWED_EMAIL) fail('unexpected email ' + addr + ' in ' + path.relative(root, f)); }
}
for (const page of ['contact/index.html', 'corrections/index.html']) {
  const p = path.join(root, page);
  if (!fs.existsSync(p) || !fs.readFileSync(p, 'utf8').includes('mailto:' + ALLOWED_EMAIL)) fail(page + ' is missing the mailto:' + ALLOWED_EMAIL + ' link');
}

console.log(fails.length ? fails.length + ' failure(s)' : 'site-check: all passed');
process.exit(fails.length ? 1 : 0);
