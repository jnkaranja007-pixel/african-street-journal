// Signals sections on phones: a row of tabs shows one section at a time, on iPhones
// (WebKit) as well as on Android (Chromium). Taps are real touch taps.
// Links that scrolled to a section kept landing short or past it on a real iPhone, and
// the folding headings that replaced them (10 Nov 2026) hid every section behind an arrow:
// the owner asked for something better, and chose tabs (24 Dec 2026). The file keeps its
// old name so the workflow that runs it stays as it is. So:
//   - it opens on Overview, with the At a glance figures and no section;
//   - a tab shows its own section, alone, with height, and marks itself chosen;
//   - the chosen tab is inside the screen, and the section starts right under the row;
//   - the button at the end leads to the next section, and is gone on the last one;
//   - an At a glance figure must open its section, alone, and leave it on screen;
//   - no section folds, and nothing is wider than the phone;
//   - a computer has the same tabs (25 Dec 2026, the owner's call), and two arrows: one
//     section at a time, right under the row, brought into the window without a scroll.
// Run: npx -y playwright@1 install --with-deps chromium webkit && node tools/stress/signals-fold.mjs
// Serves the repo itself, so it tests exactly what would deploy. ASCII only.
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
let pw;
try { pw = require('playwright'); } catch { pw = await import('playwright'); }

const root = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..', '..');
const types = { '.html':'text/html', '.js':'text/javascript', '.css':'text/css', '.json':'application/json', '.svg':'image/svg+xml', '.png':'image/png', '.jpg':'image/jpeg', '.xml':'application/xml' };
const server = http.createServer((req, res) => {
  let p = decodeURIComponent(req.url.split('?')[0]);
  if (p.endsWith('/')) p += 'index.html';
  const f = path.join(root, p);
  if (!f.startsWith(root) || !fs.existsSync(f)) { res.writeHead(404); return res.end(); }
  res.writeHead(200, { 'content-type': types[path.extname(f)] || 'application/octet-stream' });
  fs.createReadStream(f).pipe(res);
}).listen(0);
const BASE = 'http://127.0.0.1:' + server.address().port + '/';
const fails = [];
const fail = m => { fails.push(m); console.log('FAIL ' + m); };
const wait = ms => new Promise(r => setTimeout(r, ms));

// What the reader sees of a lens: the tabs, the sections, and where they are.
const STATE = mode => {
  const seen = el => { if (!el) return false; const r = el.getBoundingClientRect(); return r.height > 0 && r.width > 0 && getComputedStyle(el).visibility !== 'hidden'; };
  const bar = document.getElementById('cv-sig-tabs'), next = document.getElementById('cv-sig-next');
  const grid = document.querySelector('.audience-mode.cv-info-grid[data-mode="' + mode + '"]');
  const sections = Array.from(grid ? grid.children : []).filter(el => el.querySelector(':scope > .cv-section-head h4'));
  const tabs = Array.from(bar ? bar.querySelectorAll('.cv-sig-tab') : []);
  const chosen = tabs.find(t => t.getAttribute('aria-pressed') === 'true');
  const barBox = bar ? bar.getBoundingClientRect() : { top: 0, bottom: 0 };
  const shown = sections.filter(seen);
  const head = shown.length ? shown[0].querySelector('.cv-section-head').getBoundingClientRect() : null;
  return {
    lens: document.body.dataset.audience,
    bar: seen(bar),
    tabs: tabs.map(t => t.textContent.trim()),
    pressed: tabs.filter(t => t.getAttribute('aria-pressed') === 'true').map(t => tabs.indexOf(t)),
    tabLeft: chosen ? Math.round(chosen.getBoundingClientRect().left) : -1,
    tabRight: chosen ? Math.round(chosen.getBoundingClientRect().right) : -1,
    tabHeight: chosen ? Math.round(chosen.getBoundingClientRect().height) : 0,
    sections: sections.length,
    shown: shown.map(s => sections.indexOf(s)),
    height: shown.reduce((sum, s) => sum + Math.round(s.getBoundingClientRect().height), 0),
    glance: seen(document.getElementById('cv-glance')),
    folds: document.querySelectorAll('#cv-panel-signals .cv-fold, #cv-panel-signals .cv-fold-btn').length,
    barBottom: Math.round(barBox.bottom), headTop: head ? Math.round(head.top) : -1, headBottom: head ? Math.round(head.bottom) : -1,
    next: seen(next) ? next.querySelector('b').textContent.trim() : '',
    wide: document.getElementById('country-view').scrollWidth - innerWidth,
    vw: innerWidth, vh: innerHeight
  };
};

// One section on screen, the right one, in the right place.
function judge(r, tag, index) {
  if (r.pressed.length !== 1 || r.pressed[0] !== index + 1) fail(tag + ': chosen tab ' + JSON.stringify(r.pressed) + ', expected ' + (index + 1));
  if (r.tabLeft < 0 || r.tabRight > r.vw) fail(tag + ': the chosen tab is off the screen (' + r.tabLeft + '..' + r.tabRight + ' of ' + r.vw + ')');
  if (r.tabHeight < 44) fail(tag + ': the tab is ' + r.tabHeight + 'px tall, a finger needs 44');
  if (r.folds) fail(tag + ': ' + r.folds + ' folding parts are back');
  if (r.wide > 1) fail(tag + ': the page is ' + r.wide + 'px wider than the phone');
  if (index < 0) {
    if (r.shown.length || !r.glance) fail(tag + ': the overview shows sections ' + JSON.stringify(r.shown) + ', figures ' + r.glance);
  } else {
    if (r.shown.length !== 1 || r.shown[0] !== index) fail(tag + ': shows sections ' + JSON.stringify(r.shown) + ', expected only ' + index);
    if (r.glance) fail(tag + ': the overview figures are still there');
    if (r.height < 40) fail(tag + ': its section is ' + r.height + 'px tall');
    if (r.headTop < r.barBottom - 2 || r.headTop > r.barBottom + 60 || r.headBottom > r.vh) fail(tag + ': heading at ' + r.headTop + '..' + r.headBottom + ', the tabs end at ' + r.barBottom);
  }
  const following = r.tabs[index + 2] || '';
  if (r.next !== following) fail(tag + ': the button at the end says "' + r.next + '", expected "' + following + '"');
}

// The bars take 260ms to slide back. A slow machine was caught looking mid-slide twice on
// 24 Dec 2026 (the tabs at 198 on their way to 235), so look once nothing moves. Bars that
// never come back are still a failure: judge() then finds them in the wrong place.
async function look(pg, mode) {
  // A tap queues its scroll for the next frame. On 27 Dec 2026 a slow machine had not drawn that
  // frame after 300ms (heading at 92, where the page was before the scroll), so let two go by.
  await pg.evaluate(() => new Promise(done => requestAnimationFrame(() => requestAnimationFrame(done))));
  await pg.waitForFunction(() => !['#country-view .cv-header', '#cv-dots', '#cv-sig-tabs'].some(s => document.querySelector(s)?.getAnimations().length), null, { timeout: 2000 }).catch(() => {});
  return pg.evaluate(STATE, mode);
}

async function runDevice(engine, device) {
  if (!pw.devices[device]) return fail('Playwright has no device profile named ' + device);
  const browser = await pw[engine].launch();
  for (const country of ['ke', 'ng', 'gh']) {
    const ctx = await browser.newContext({ ...pw.devices[device] });
    await ctx.route(/cloudflareinsights|supabase|open\.er-api|open-meteo|flagcdn|worldbank/, r => r.abort());
    const pg = await ctx.newPage(); const errs = [];
    pg.on('pageerror', e => errs.push(String(e)));
    await pg.goto(BASE + '#/' + country + '/farmers', { waitUntil: 'load' });
    await pg.waitForSelector('#cv-sig-tabs .cv-sig-tab', { timeout: 15000 }).catch(() => {});
    await pg.waitForTimeout(400);
    const tab = i => pg.locator('#cv-sig-tabs [data-sig-tab="' + i + '"]');

    for (const mode of ['farmers', 'investors', 'diaspora']) {
      await pg.locator('.cv-audience-tab[data-audience="' + mode + '"]').tap();
      await pg.waitForTimeout(400);
      const start = await look(pg, mode);
      const tag0 = device + ' ' + country + ' ' + mode;
      if (!start.bar || start.sections < 2 || start.tabs.length !== start.sections + 1) { fail(tag0 + ': ' + start.tabs.length + ' tabs for ' + start.sections + ' sections, row shown ' + start.bar); continue; }
      if (new Set(start.tabs).size !== start.tabs.length || start.tabs.some(t => !t)) fail(tag0 + ': tabs need a name each (' + start.tabs.join(', ') + ')');
      judge(start, tag0 + ' on open', -1);
      // Every tab, by finger.
      for (let i = 0; i < start.sections; i++) {
        await tab(i).tap();
        await pg.waitForTimeout(300);
        const r = await look(pg, mode);
        const tag = tag0 + ' "' + start.tabs[i + 1] + '"';
        console.log(tag + ': section ' + JSON.stringify(r.shown) + ', ' + r.height + 'px, heading ' + r.headTop + ' under the row at ' + r.barBottom + ', next "' + r.next + '"');
        judge(r, tag, i);
      }
      // Back to the first, then through all of them with the button at the end.
      await tab(-1).tap();
      await pg.waitForTimeout(300);
      judge(await look(pg, mode), tag0 + ' back on the overview', -1);
      for (let i = 0; i < start.sections; i++) {
        await pg.locator('#cv-sig-next').tap();
        await pg.waitForTimeout(300);
        judge(await look(pg, mode), tag0 + ' next button to "' + start.tabs[i + 1] + '"', i);
      }
      await tab(-1).tap();
      await pg.waitForTimeout(200);
    }

    // At a glance follows the lens: in each, every figure belongs to that lens, opens its
    // section alone, leaves the lens as it was and the heading on screen.
    for (const lens of ['farmers', 'investors', 'diaspora']) {
      await pg.locator('.cv-audience-tab[data-audience="' + lens + '"]').tap();
      await pg.waitForTimeout(400);
      const cells = await pg.$$eval('#cv-glance [data-glance-target]', bs => bs.map(b => ({ target: b.dataset.glanceTarget, mode: b.dataset.glanceMode, key: b.querySelector('.cv-glance-key')?.textContent })));
      if (!cells.length) fail(device + ' ' + country + ' ' + lens + ': no At a glance figures');
      if (cells.some(c => c.mode !== lens)) fail(device + ' ' + country + ' ' + lens + ': At a glance shows another lens\x27s figures (' + cells.map(c => c.key + '/' + c.mode).join(', ') + ')');
      for (const cell of cells) {
        await tab(-1).tap();
        await pg.waitForTimeout(250);
        await pg.locator('#cv-glance [data-glance-target="' + cell.target + '"][data-glance-mode="' + cell.mode + '"]').first().tap();
        await pg.waitForTimeout(400);
        const r = await look(pg, cell.mode);
        const want = await pg.evaluate(([target, mode]) => {
          const grid = document.querySelector('.audience-mode.cv-info-grid[data-mode="' + mode + '"]');
          return Array.from(grid.children).filter(el => el.querySelector(':scope > .cv-section-head h4')).findIndex(s => s.contains(document.getElementById(target)));
        }, [cell.target, cell.mode]);
        const tag = device + ' ' + country + ' glance "' + cell.key + '"';
        console.log(tag + ': section ' + JSON.stringify(r.shown) + ' of ' + want + ', lens ' + r.lens);
        if (want < 0) { fail(tag + ': no section for ' + cell.target); continue; }
        if (r.lens !== cell.mode) fail(tag + ': lens is ' + r.lens + ', expected ' + cell.mode);
        judge(r, tag, want);
      }
      await tab(-1).tap();
      await pg.waitForTimeout(200);
    }
    errs.forEach(e => fail(device + ' ' + country + ' page error: ' + e));
    await ctx.close();
  }
  await browser.close();
}

// Computers, at 100% on a laptop at 150% and in a larger window: the tabs, then the arrows.
async function runDesktop() {
  const browser = await pw.chromium.launch();
  for (const [w, h] of [[1273, 551], [1536, 775]]) {
    const ctx = await browser.newContext({ viewport: { width: w, height: h }, reducedMotion: 'reduce' });
    await ctx.route(/cloudflareinsights|supabase|open\.er-api|open-meteo|flagcdn|worldbank/, r => r.abort());
    const pg = await ctx.newPage();
    for (const mode of ['farmers', 'investors', 'diaspora']) {
      await pg.goto(BASE + '#/ke/' + mode, { waitUntil: 'load' });
      await pg.waitForSelector('#cv-sig-tabs .cv-sig-tab', { timeout: 15000 }).catch(() => {});
      await pg.waitForTimeout(500);
      const tag0 = w + 'x' + h + ' ke ' + mode, start = await look(pg, mode);
      if (!start.bar || start.sections < 2 || start.tabs.length !== start.sections + 1) { fail(tag0 + ': ' + start.tabs.length + ' tabs for ' + start.sections + ' sections, row shown ' + start.bar); continue; }
      judge(start, tag0 + ' on open', -1);
      for (let i = 0; i < start.sections; i++) {
        await pg.locator('#cv-sig-tabs [data-sig-tab="' + i + '"]').click();
        await pg.waitForTimeout(250);
        const r = await look(pg, mode);
        console.log(tag0 + ' "' + start.tabs[i + 1] + '": section ' + JSON.stringify(r.shown) + ', ' + r.height + 'px, heading ' + r.headTop);
        judge(r, tag0 + ' "' + start.tabs[i + 1] + '"', i);
        if (r.headTop + Math.min(r.height, 250) > r.vh) fail(tag0 + ' "' + start.tabs[i + 1] + '": the section starts too low (' + r.headTop + ' of ' + r.vh + ')');
      }
      await pg.locator('#cv-sig-tabs [data-sig-tab="-1"]').click();
      for (let i = 0; i < start.sections; i++) {
        await pg.locator('#cv-sig-tabs [data-sig-step="1"]').click();
        await pg.waitForTimeout(200);
        judge(await look(pg, mode), tag0 + ' arrow to "' + start.tabs[i + 1] + '"', i);
      }
      if (!await pg.locator('#cv-sig-tabs [data-sig-step="1"]').isDisabled()) fail(tag0 + ': the arrow goes on past the last section');
    }
    await ctx.close();
  }
  await browser.close();
}

// One chain per engine, side by side: the WebKit and Chromium runs share nothing.
const chains = [
  [['webkit', 'iPhone 13'], ['webkit', 'iPhone SE'], ['webkit', 'iPhone 14 Pro Max']],
  [['chromium', 'Pixel 7'], ['chromium', 'Galaxy S9+']]
];
await Promise.all([runDesktop(), ...chains.map(async chain => { for (const [engine, device] of chain) await runDevice(engine, device); })]);
server.close();
console.log(fails.length ? fails.length + ' failure(s)' : 'signals tabs: all passed');
process.exit(fails.length ? 1 : 0);
