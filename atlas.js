/* The Atlas's surroundings and its places (27 Dec 2026). app.js draws the country; this file,
   loaded once a country is opened, adds what is around it and what a reader can do with it:
   - the sea and the neighbouring countries, with their names, and a scale bar;
   - today's stories, pinned on the towns they name;
   - a card for any place tapped: what it is, how far from the capital, its weather and the
     rain to come, and the stories that name it;
   - a box to find a town.
   A classic script: it reads app.js's own names (atlasView, COUNTRY_INFO, drawSmartLabel). */
(function () {
  'use strict';
  const canvas = countryMapCanvas, stage = canvas.parentElement;
  const Q = '?v=' + (window.ASJ_ASSET_VERSION || '1');
  const phone = () => mobileDossierMedia.matches;
  const say = text => pageWord(text);
  const local = name => (window.ASJ_MAP_NAME ? window.ASJ_MAP_NAME(name) : name);
  const countryName = cc => (LANG && LANG.countries && LANG.countries[cc]) || COUNTRY_INFO[cc]?.name || cc.toUpperCase();
  const make = (tag, cls, text) => { const el = document.createElement(tag); if (cls) el.className = cls; if (text != null) el.textContent = text; return el; };
  const button = (cls, text) => { const el = make('button', cls, text); el.type = 'button'; return el; };

  /* ---- The land around: data/locator.json (Africa, simplified) and data/atlas-around.json
     (the rest: Spain, Arabia), both in the Atlas's own lon,-lat. ---- */
  const land = { ready: false, africa: [], beyond: null };
  function loadLand() {
    if (window.ASJ_SAVE_DATA) return Promise.resolve();
    const get = name => fetch('data/' + name + '.json' + Q, { credentials: 'same-origin' }).then(r => (r.ok ? r.json() : Promise.reject(new Error(String(r.status)))));
    return Promise.all([get('locator'), get('atlas-around')]).then(([near, far]) => {
      land.africa = Object.entries(near.c || {}).map(([cc, c]) => ({ cc, box: c.b, path: new Path2D(c.d) }));
      land.beyond = new Path2D(far.d);
      land.lakes = new Path2D(far.lakes || '');
      land.each = (far.lakes || '').split('M').filter(Boolean).map(d => {
        const n = d.match(/-?\d*\.?\d+/g).map(Number), x = n.filter((v, i) => i % 2 === 0), y = n.filter((v, i) => i % 2);
        return { path: new Path2D('M' + d), x: (Math.min(...x) + Math.max(...x)) / 2, y: (Math.min(...y) + Math.max(...y)) / 2, w: Math.max(...x) - Math.min(...x) };
      });
      land.ready = land.africa.length > 0;
    }).catch(() => {});
  }

  // The frame of the last full draw: what is where on the screen.
  let frame = null;
  const inView = (box, f) => {
    const x0 = -f.ox / f.scale, x1 = (f.width - f.ox) / f.scale, y0 = -f.oy / f.scale, y1 = (f.height - f.oy) / f.scale;
    return box[0] < x1 && box[2] > x0 && box[1] < y1 && box[3] > y0;
  };
  const INK = light => (light
    ? { sea: '#d2dfe1', shelf: 'rgba(255,255,255,.2)', land: '#ece6d8', border: 'rgba(120,106,78,.42)', name: 'rgba(92,82,62,.88)', seaName: 'rgba(58,98,112,.85)', halo: 'rgba(236,230,216,.85)', line: 'rgba(58,98,112,.34)', bar: 'rgba(40,46,40,.85)', barBack: 'rgba(251,249,244,.78)' }
    : { sea: '#0e1a21', shelf: 'rgba(120,180,205,.055)', land: '#1b1f1b', border: 'rgba(214,226,210,.2)', name: 'rgba(206,218,202,.74)', seaName: 'rgba(132,186,208,.78)', halo: 'rgba(14,18,15,.85)', line: 'rgba(132,186,208,.26)', bar: 'rgba(236,244,234,.86)', barBack: 'rgba(12,16,13,.62)' });

  // A country's own lakes come with its rivers, except the greatest: Uganda's half of Lake
  // Victoria was painted as land. Those its own list leaves out are drawn from ours.
  function water(ctx, f) {
    if (!land.ready) return;
    const own = (COUNTRY_GIS[f.countryId]?.lakes || []).flatMap(l => l.rings || []).map(r => {
      const x = r.map(p => p[0]), y = r.map(p => -p[1]);
      return [Math.min(...x), Math.min(...y), Math.max(...x), Math.max(...y)];
    });
    ctx.save();
    ctx.translate(f.ox, f.oy);
    ctx.scale(f.scale, f.scale);
    ctx.lineWidth = 0.8 / f.scale;
    for (const lake of land.each) {
      if (own.some(b => lake.x > b[0] && lake.x < b[2] && lake.y > b[1] && lake.y < b[3] && b[2] - b[0] > lake.w * 0.5)) continue;
      ctx.fill(lake.path);
      ctx.stroke(lake.path);
    }
    ctx.restore();
  }

  // The sea and the land around, under the country. Also drawn while a finger moves the map.
  // The land goes down first and the water is slipped in behind it, so the seams between two
  // simplified outlines can be closed without painting a rim along our own coast.
  function under(ctx, f) {
    if (!land.ready) return;
    const ink = INK(mapLight()), px = 1 / f.scale;
    const near = land.africa.filter(c => c.cc !== f.countryId && inView(c.box, f)).map(c => c.path);
    ctx.save();
    ctx.clearRect(0, 0, f.width, f.height);
    ctx.translate(f.ox, f.oy);
    ctx.scale(f.scale, f.scale);
    ctx.lineJoin = 'round';
    // Two neighbours miss each other by a hair: each is widened by its own colour, by 0.05
    // degrees or as many pixels as look like nothing.
    ctx.fillStyle = ctx.strokeStyle = ink.land;
    ctx.lineWidth = Math.max(1.5 * px, Math.min(0.05, 14 * px));
    for (const p of [...near, land.beyond]) { ctx.fill(p); ctx.stroke(p); }
    ctx.strokeStyle = ink.border;
    ctx.lineWidth = 0.9 * px;
    for (const p of near) ctx.stroke(p);
    // Our own border is the detailed one; the neighbours' rougher version of it is rubbed
    // out, on their land only.
    ctx.globalCompositeOperation = 'source-atop';
    ctx.strokeStyle = ink.land;
    ctx.lineWidth = Math.max(3 * px, Math.min(0.07, 18 * px));
    if (f.shape) ctx.stroke(f.shape);
    ctx.globalCompositeOperation = 'destination-out';
    ctx.fill(land.lakes);
    // Behind the land: shallow water along the coasts, as an atlas prints it, and the sea.
    // The lakes go in first: borders cross them, and have no shore there.
    ctx.globalCompositeOperation = 'destination-over';
    ctx.fillStyle = ink.sea;
    ctx.fill(land.lakes);
    ctx.strokeStyle = ink.shelf;
    for (const w of [5, 12, 22]) { ctx.lineWidth = w * px; for (const p of [...near, land.beyond]) ctx.stroke(p); if (f.shape) ctx.stroke(f.shape); }
    ctx.setTransform(1, 0, 0, 1, 0, 0);
    ctx.fillStyle = ink.sea;
    ctx.fillRect(0, 0, ctx.canvas.width, ctx.canvas.height);
    ctx.restore();
  }

  /* ---- Names of neighbours and seas, where there is room for them ---- */
  // Which sea a point of water is in; null for a lake, whose outline leaves it out of the land.
  function seaAt(lon, lat) {
    if (lat > 40.4 && lon > 26.5) return null;
    if (lat > 23.3 && lon > 46.5) return null;
    if (lat > 30 && lon > -5.6 && lon < 37) return 'Mediterranean Sea';
    if (lat > 12.6 && lat < 30 && lon > 32 && lon < 43.6) return 'Red Sea';
    if (lat > 10.3 && lat < 15.6 && lon >= 42.5 && lon < 51.3) return 'Gulf of Aden';
    if (lon > 28 && lon < 36.9 && lat > -15.6 && lat < 5.5) return null;
    if (lon > 11 && lon < 33.5 && lat > -18.6 && lat < 26) return lon < 14 && lat < -4.4 ? 'Atlantic Ocean' : null;
    if (lon > -1.2 && lon < 0.8 && lat > 6.2 && lat < 9.5) return null;
    if (lon > -7.5 && lon < 12 && lat > -0.8 && lat < 6.6) return 'Gulf of Guinea';
    if (lat < -12 && lat > -25.6 && lon > 34 && lon < 44 + (lat + 25.6) * 5 / 13.6) return 'Mozambique Channel';
    return lon < 19.9 ? 'Atlantic Ocean' : 'Indian Ocean';
  }
  const FONT_LAND = '600 12.5px system-ui, -apple-system, "Segoe UI", sans-serif';
  const FONT_SEA = 'italic 500 14px "Playfair Display", Georgia, serif';
  const CELL = 6;
  let small = null;
  // Each neighbour and sea painted in a colour of its own on a small copy of the map. A name
  // goes where its region is widest and nothing else is written.
  function areaNames(ctx, f, placed) {
    if (!land.ready || !mapLayers.labels) return;
    const W = Math.ceil(f.width / CELL), H = Math.ceil(f.height / CELL);
    small = small || document.createElement('canvas').getContext('2d', { willReadFrequently: true });
    small.canvas.width = W; small.canvas.height = H;
    small.setTransform(f.scale / CELL, 0, 0, f.scale / CELL, f.ox / CELL, f.oy / CELL);
    const seen = land.africa.filter(c => inView(c.box, f));
    const paint = (path, n) => { small.fillStyle = small.strokeStyle = 'rgb(' + n * 4 + ',0,0)'; small.lineWidth = Math.max(0.05, 1.5 / f.scale); small.fill(path); small.stroke(path); };
    paint(land.beyond, 1);
    const wet = () => { small.fillStyle = 'rgb(3,0,0)'; small.fill(land.lakes); };
    seen.forEach((c, i) => { if (c.cc !== f.countryId) paint(c.path, i + 3); });
    wet();
    seen.forEach(c => { if (c.cc === f.countryId) paint(c.path, 2); });
    const px = small.getImageData(0, 0, W, H).data;
    const area = new Int16Array(W * H), names = new Map(), seas = new Map();
    for (let i = 0; i < area.length; i++) {
      if (px[i * 4 + 3] > 250) { area[i] = px[i * 4] % 4 ? -1 : px[i * 4] / 4; continue; }
      if (px[i * 4 + 3] > 5) { area[i] = -1; continue; }
      const sea = seaAt(((i % W + 0.5) * CELL - f.ox) / f.scale, -((Math.floor(i / W) + 0.5) * CELL - f.oy) / f.scale);
      if (!sea) { area[i] = -1; continue; }
      if (!seas.has(sea)) seas.set(sea, 100 + seas.size);
      area[i] = seas.get(sea);
    }
    seen.forEach((c, i) => { if (c.cc !== f.countryId) names.set(i + 3, { text: countryName(c.cc), cc: c.cc }); });
    for (const [text, n] of seas) names.set(n, { text: say(text), sea: true });
    // How far each cell is from the edge of its region, in cells.
    const far = new Int16Array(W * H);
    const step = (i, x, y, a, b) => { const n = (dx, dy) => { const xx = x + dx, yy = y + dy; return xx < 0 || yy < 0 || xx >= W || yy >= H || area[yy * W + xx] !== area[i] ? 0 : far[yy * W + xx]; }; return 1 + Math.min(n(a[0], a[1]), n(b[0], b[1])); };
    for (let y = 0, i = 0; y < H; y++) for (let x = 0; x < W; x++, i++) far[i] = step(i, x, y, [-1, 0], [0, -1]);
    for (let y = H - 1, i = W * H - 1; y >= 0; y--) for (let x = W - 1; x >= 0; x--, i--) far[i] = Math.min(far[i], step(i, x, y, [1, 0], [0, 1]));
    const spots = new Map();
    for (let y = 0, i = 0; y < H; y++) for (let x = 0; x < W; x++, i++) {
      if (far[i] < 2 || !names.has(area[i]) || (x + y) % 2) continue;
      let list = spots.get(area[i]);
      if (!list) spots.set(area[i], list = []);
      list.push([far[i], x, y]);
    }
    const ink = INK(mapLight());
    ctx.save();
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.lineJoin = 'round'; ctx.lineWidth = 3; ctx.strokeStyle = ink.halo;
    if (LANG) ctx.direction = LANG.dir === 'rtl' ? 'rtl' : 'ltr';
    for (const [n, list] of spots) {
      const name = names.get(n);
      ctx.font = name.sea ? FONT_SEA : FONT_LAND;
      const w = ctx.measureText(name.text).width, half = Math.ceil(w / 2 / CELL);
      list.sort((a, b) => b[0] - a[0]);
      for (const [, x, y] of list.slice(0, 260)) {
        // The whole name inside its own region, on the map, over nothing.
        let fits = true;
        for (let k = -half; k <= half && fits; k++) fits = x + k >= 0 && x + k < W && area[y * W + x + k] === n;
        if (!fits) continue;
        const cx = (x + 0.5) * CELL, cy = (y + 0.5) * CELL;
        const box = { left: cx - w / 2 - 6, right: cx + w / 2 + 6, top: cy - 10, bottom: cy + 10 };
        if (box.left < 4 || box.right > f.width - 4 || box.top < 4 || box.bottom > f.height - 4 || placed.some(o => boxesOverlap(box, o))) continue;
        if (!name.sea) ctx.strokeText(name.text, cx, cy);
        ctx.fillStyle = name.sea ? ink.seaName : ink.name;
        ctx.fillText(name.text, cx, cy);
        placed.push(box);
        break;
      }
    }
    ctx.restore();
  }

  /* ---- The Equator and the tropics; a scale bar ---- */
  const LINES = [['Equator', 0], ['Tropic of Cancer', 23.436], ['Tropic of Capricorn', -23.436]];
  function lines(ctx, f) {
    if (!land.ready) return;
    const ink = INK(mapLight());
    ctx.save();
    ctx.setLineDash([5, 5]);
    ctx.lineWidth = 1;
    ctx.strokeStyle = ink.line;
    for (const [, lat] of LINES) {
      const y = Math.round(f.project(0, lat)[1]) + 0.5;
      if (y < 0 || y > f.height) continue;
      ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(f.width, y); ctx.stroke();
    }
    ctx.restore();
  }
  function lineNames(ctx, f, placed) {
    if (!land.ready || !mapLayers.labels) return;
    const ink = INK(mapLight());
    ctx.save();
    ctx.font = 'italic 500 12px "Playfair Display", Georgia, serif';
    ctx.textBaseline = 'middle'; ctx.textAlign = 'left'; ctx.fillStyle = ink.seaName; ctx.strokeStyle = ink.halo; ctx.lineWidth = 3; ctx.lineJoin = 'round';
    for (const [en, lat] of LINES) {
      const y = f.project(0, lat)[1];
      if (y < 14 || y > f.height - 6) continue;
      const text = say(en), w = ctx.measureText(text).width;
      for (const x of [10, f.width - w - 10]) {
        const box = { left: x - 3, right: x + w + 3, top: y - 16, bottom: y - 1 };
        if (placed.some(o => boxesOverlap(box, o))) continue;
        ctx.fillText(text, x, y - 8);
        placed.push(box);
        break;
      }
    }
    ctx.restore();
  }
  // How long the bar is: a round number of kilometres, at the latitude in the middle of the
  // map, that takes about a sixth of its width.
  function scaleBar(f) {
    const lat = -((f.height / 2 - f.oy) / f.scale);
    const pxPerKm = f.scale / (111.32 * Math.cos(lat * Math.PI / 180));
    const most = Math.max(60, Math.min(130, f.width / 5)) / pxPerKm;
    const round = [1000, 500, 300, 200, 100, 50, 30, 20, 10, 5, 3, 2, 1].find(km => km <= most) || 1;
    return { km: round, w: round * pxPerKm };
  }
  function scaleBox(f) {
    const bar = scaleBar(f), w = Math.max(44, bar.w), h = 26, gap = 10;
    const taken = f.locator && f.locator.x < f.width / 2;
    return { bar, x: taken ? f.width - gap - w : gap, y: f.height - gap - h, w, h };
  }
  function drawScale(ctx, f) {
    const { bar, x, y, w, h } = scaleBox(f), ink = INK(mapLight());
    ctx.save();
    ctx.fillStyle = ink.barBack;
    ctx.beginPath();
    ctx.roundRect ? ctx.roundRect(x - 5, y, w + 10, h, 5) : ctx.rect(x - 5, y, w + 10, h);
    ctx.fill();
    ctx.strokeStyle = ctx.fillStyle = ink.bar;
    ctx.lineWidth = 1.5;
    const x0 = x + (w - bar.w) / 2, x1 = x0 + bar.w, yy = y + h - 6;
    ctx.beginPath(); ctx.moveTo(x0, yy - 4); ctx.lineTo(x0, yy); ctx.lineTo(x1, yy); ctx.lineTo(x1, yy - 4); ctx.stroke();
    ctx.font = '600 11px system-ui, -apple-system, "Segoe UI", sans-serif';
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    ctx.fillText(local(bar.km + ' km'), x + w / 2, y + 8);
    ctx.restore();
  }

  /* ---- Which places today's stories name ---- */
  // A town whose name is also a word ("Same", "Man", "Ho") or the country's own is left out,
  // and so is a name that is part of a longer one: Simon Kita, Lake Kivu, Kano Pillars.
  const PLAIN_WORDS = new Set(['same', 'sale', 'mission', 'central', 'hope', 'union', 'bank', 'port', 'market', 'station', 'mile', 'bar', 'gate', 'lagoon', 'victoria', 'prince', 'king', 'post', 'camp', 'north', 'south', 'east', 'west', 'berea', 'bethel', 'nation', 'standard', 'tribune', 'independence', 'liberty', 'congo', 'nile', 'niger', 'gambia', 'guinea', 'benin', 'sahara']);
  const BEFORE = /^(in|at|from|near|the|for|as|on|to|of|and|but|after|before|while|when|outside|around|across|both|greater|between|with|by|or|via|into|until|since)$/i;
  const AFTER = /^(state|states|county|province|region|district|city|port|airport|harbour|university|governor|mayor|senator|mp|mps|metropolitan|municipality|municipal|town|corridor|road|highway|high|court|police|residents|declaration|summit|river|international|teaching|general|hospital|stadium|and|on|in|monday|tuesday|wednesday|thursday|friday|saturday|sunday)$/i;
  const reEsc = s => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const glued = LANG && ({ ar: '(?:[\\u0648\\u0641\\u0628\\u0643\\u0644]{0,2})', am: '(?:[\\u1260\\u12a8\\u12e8\\u1208\\u12a5]{0,2})', zu: '(?:\\p{Ll}*)' })[LANG.code] || '';
  function names(text, name) {
    if (!text || !name || !text.includes(name)) return false;
    const re = new RegExp('(?<![\\p{L}\\p{M}\\u2019\'-])' + glued + reEsc(name) + '(?![\\p{L}\\p{M}-])', 'gu');
    for (let m; (m = re.exec(text));) {
      const before = /([\p{L}'\u2019.]+) $/u.exec(text.slice(0, m.index)), after = /^ ([\p{L}'\u2019]+)/u.exec(text.slice(m.index + m[0].length));
      const partBefore = before && /^\p{Lu}/u.test(before[1]) && !BEFORE.test(before[1]) && !/[.:]$/.test(before[1]);
      const partAfter = after && /^\p{Lu}/u.test(after[1]) && !AFTER.test(after[1]);
      if (!partBefore && !partAfter) return true;
    }
    return false;
  }
  // The towns a country's Atlas knows, once each, the largest first.
  const TOWNS = new Map();
  function towns(cc) {
    const key = cc + (COUNTRY_GIS[cc] ? 1 : 0) + (LANG && LANG.words ? 'w' : '');
    if (TOWNS.has(key)) return TOWNS.get(key);
    const own = normalizeName(COUNTRY_INFO[cc]?.name), seen = new Set(), out = [];
    for (const p of [...atlasPlaces(cc), ...atlasTowns(cc)]) {
      const id = normalizeName(p.name);
      if (!id || seen.has(id)) continue;
      seen.add(id);
      out.push({ kind: p.capital ? 'capital' : 'town', name: p.name, say: local(p.name), lon: p.lon, lat: p.lat, pop: people(cc, p, id), pin: !own.startsWith(id) && id.length > 3 && !PLAIN_WORDS.has(id), id, aka: p.aka || (cc === 'so' && /([aeiou])\1/.test(p.name) ? p.name.replace(/([aeiou])\1/g, '$1') : '') });
    }
    out.sort((a, b) => Number(b.kind === 'capital') - Number(a.kind === 'capital') || (b.pop || 0) - (a.pop || 0));
    if (COUNTRY_GIS[cc]) TOWNS.set(key, out);
    return out;
  }
  // Somali doubles its long vowels (Garoowe) and the English of the news does not (Garowe).
  // How many live there: the checked figure (the median of three sources), or GeoNames' for
  // a smaller town. Natural Earth's alone was too often wrong to print.
  function people(cc, place, id) {
    const near = c => Math.abs(c.lon - place.lon) < 0.6 && Math.abs(c.lat - place.lat) < 0.6;
    const known = (countryFacts(cc)?.cities || []).find(c => normalizeName(c.name) === id && near(c));
    if (known) return Number(known.pop) || 0;
    return atlasTowns(cc).includes(place) ? Number(place.pop) || 0 : 0;
  }
  function records(cc) {
    return (AI_BRIEFS[cc] || []).map((story, rank) => ({ story, context: { countryCode: cc, country: COUNTRY_INFO[cc]?.name || cc, published: story.published || AI_BRIEFS_DATES[cc] || AI_BRIEFS_AT, rank } }))
      .filter(r => r.story && r.story.headline);
  }
  const has = (text, t) => [t.name, t.say, t.aka].some((n, i, all) => n && all.indexOf(n) === i && names(text, n));
  // Where a story happens: the towns its headline names, else the first its summary does,
  // else the first in its opening paragraph. A town named further down is not where it is.
  function placesOf(cc, story) {
    const list = towns(cc).filter(t => t.pin);
    const headline = list.filter(t => has(story.headline, t));
    if (headline.length) return headline.slice(0, 3);
    for (const [i, text] of [story.dek, storyParagraphs(story)[0]].entries()) {
      if (!text) continue;
      // "Nairobi" in an opening line is often the government, not the place.
      const found = list.filter(t => (!i || t.kind !== 'capital') && has(text, t)).map(t => [Math.min(...[t.name, t.say, t.aka].map(n => { const i = n ? text.indexOf(n) : -1; return i < 0 ? 1e6 : i; })), t]).sort((a, b) => a[0] - b[0]);
      if (found.length) return [found[0][1]];
    }
    return [];
  }
  let pinned = { key: '', cc: '', list: [] };
  function pins(cc) {
    const key = [cc, AI_BRIEFS_AT, (AI_BRIEFS[cc] || []).length, !!COUNTRY_GIS[cc], !!window.ASJ_FULL_SETTLED, !!(LANG && LANG.words)].join('|');
    if (pinned.key === key) return pinned.list;
    const at = new Map();
    if (COUNTRY_GIS[cc]) for (const record of records(cc)) for (const t of placesOf(cc, record.story)) {
      if (!at.has(t.id)) at.set(t.id, { ...t, stories: [] });
      at.get(t.id).stories.push(record);
    }
    pinned = { key, cc, list: [...at.values()] };
    return pinned.list;
  }

  /* ---- The pins, the ring round the chosen place, and the card ---- */
  const layer = make('div', 'cv-atlas-pins'), ring = make('i', 'cv-atlas-ring'), card = make('section', 'cv-place');
  ring.hidden = card.hidden = true;
  card.setAttribute('aria-live', 'polite');
  if (LANG && LANG.dir === 'rtl') card.dir = 'rtl';
  layer.appendChild(ring);
  stage.append(layer, card);
  let chosen = null, opener = null;

  // Where each pin lies. On a small map two towns can be closer than their pins are wide:
  // those are eased apart, a few pixels each, so both can be seen and tapped.
  function spots(f) {
    const list = pins(f.countryId).map(p => [p, ...f.project(p.lon, p.lat)]), gap = 23;
    for (let turn = 0; turn < 4; turn++) for (let i = 0; i < list.length; i++) for (let j = i + 1; j < list.length; j++) {
      const a = list[i], b = list[j], dx = b[1] - a[1] || 0.1, dy = b[2] - a[2], d = Math.hypot(dx, dy);
      if (d >= gap) continue;
      const by = (gap - d) / 2 / d;
      a[1] -= dx * by; a[2] -= dy * by; b[1] += dx * by; b[2] += dy * by;
    }
    return list;
  }
  function setPins(f) {
    const list = mapLayers.places ? spots(f) : [];
    const old = new Map([...layer.querySelectorAll('.cv-pin')].map(b => [b.dataset.at, b]));
    for (const [p, x, y] of list) {
      const id = f.countryId + ':' + p.id;
      let b = old.get(id);
      old.delete(id);
      if (!b) {
        b = button('cv-pin');
        b.dataset.at = id;
        layer.appendChild(b);
      }
      b.onclick = () => { opener = b; open(p); };
      b.textContent = p.stories.length > 1 ? String(p.stories.length) : '';
      b.setAttribute('aria-label', p.say + ': ' + p.stories.map(s => s.story.headline).join('; '));
      b.title = p.say;
      put(b, x, y, f);
    }
    for (const b of old.values()) b.remove();
    ring.hidden = !chosen || chosen.cc !== f.countryId || chosen.area;
    if (!ring.hidden) put(ring, ...spot(chosen, f), f);
  }
  // A place with a pin is ringed where its pin lies.
  const spot = (p, f) => (mapLayers.places && spots(f).find(s => s[0].id === p.id && s[0].lon === p.lon) || [p, ...f.project(p.lon, p.lat)]).slice(1);
  function put(el, x, y, f) {
    el.style.left = x.toFixed(1) + 'px';
    el.style.top = y.toFixed(1) + 'px';
    el.style.transform = '';
    el.classList.toggle('is-off', x < -4 || y < -4 || x > f.width + 4 || y > f.height + 4);
  }
  // While a finger moves the map the picture slides, and the pins with it.
  function follow(r, tx, ty) {
    if (!frame) return;
    for (const el of layer.children) {
      const x = parseFloat(el.style.left) || 0, y = parseFloat(el.style.top) || 0;
      el.style.transform = 'translate(' + (x * r + tx - x).toFixed(1) + 'px,' + (y * r + ty - y).toFixed(1) + 'px) translate(-50%,-50%)';
    }
  }

  const KIND = { capital: 'Capital city', city: 'City', town: 'Town', port: 'Seaport', airport: 'Airport', mountain: 'Mountain', landmark: 'Landmark', river: 'River', lake: 'Lake' };
  // "Lake Victoria" is a lake, "Niger River" a river, "Victoria Falls" a sight to see.
  const kindOf = p => KIND[p.kind === 'town' && p.pop >= 1e5 ? 'city' : p.kind] || KIND[/^Lake /.test(p.name) ? 'lake' : / River$/.test(p.name) ? 'river' : 'landmark'];
  const km = (a, b) => {
    const r = Math.PI / 180, s = Math.sin((b.lat - a.lat) * r / 2) ** 2 + Math.cos(a.lat * r) * Math.cos(b.lat * r) * Math.sin((b.lon - a.lon) * r / 2) ** 2;
    return 12742 * Math.asin(Math.sqrt(s));
  };
  const count = n => (n >= 1e6 ? (n / 1e6).toFixed(n >= 1e7 ? 0 : 1).replace(/\.0$/, '') + 'M' : (n >= 1e4 ? Math.round(n / 1000) * 1000 : Math.round(n / 100) * 100).toLocaleString('en-US'));

  // The weather there now and the rain of the coming week, from Open-Meteo as on Signals.
  const SKY = new Map();
  function sky(lon, lat) {
    const key = lon.toFixed(1) + ',' + lat.toFixed(1), kept = SKY.get(key);
    if (kept && Date.now() - kept.at < 18e5) return kept.data;
    const data = fetch('https://api.open-meteo.com/v1/forecast?latitude=' + lat.toFixed(2) + '&longitude=' + lon.toFixed(2) + '&current=temperature_2m,weather_code&daily=precipitation_sum,sunrise,sunset&forecast_days=7&timezone=auto')
      .then(r => (r.ok ? r.json() : Promise.reject(new Error(String(r.status)))))
      .catch(e => { SKY.delete(key); throw e; });
    SKY.set(key, { at: Date.now(), data });
    return data;
  }

  function open(place) {
    if (!frame) return;
    const cc = frame.countryId;
    chosen = { ...place, cc };
    const area = !!place.area, head = make('div', 'cv-place-head'), title = make('h4', '', place.say || local(place.name)), close = button('cv-place-close', '\u00d7');
    close.setAttribute('aria-label', 'Close');
    close.onclick = () => shut(true);
    head.append(title, close);
    const facts = make('p', 'cv-place-facts');
    const add = text => { if (text) facts.appendChild(make('span', '', text)); };
    const seat = countryFocusPoint(cc, COUNTRY_INFO[cc]);
    if (area) add('Neighbouring country');
    else {
      add(kindOf(place));
      if (place.pop >= 1000) add(count(place.pop) + ' people');
      const away = place.kind === 'capital' || !seat.lat ? 0 : km(seat, place);
      if (away >= 3) add(Math.round(away).toLocaleString('en-US') + ' km from ' + seat.name + ' in a straight line');
    }
    const parts = [head, facts];
    if (!area) {
      const weather = make('p', 'cv-place-sky'), now = make('span', '', 'Weather\u2026'), rain = make('span'), sun = make('div');
      weather.append(now, rain, sun);
      parts.push(weather);
      const mine = chosen;
      sky(place.lon, place.lat).then(d => {
        if (chosen !== mine) return;
        const t = d.current?.temperature_2m, sums = (d.daily?.precipitation_sum || []).filter(Number.isFinite), mm = Math.round(sums.reduce((a, b) => a + b, 0));
        now.textContent = weatherCodeLabel(d.current?.weather_code) + (t != null ? ' \u00b7 ' + Math.round(t) + '\u00b0C / ' + Math.round(t * 9 / 5 + 32) + '\u00b0F' : '');
        rain.textContent = !sums.length ? '' : mm < 1 ? 'No rain expected in the next 7 days' : 'Rain in the next 7 days: ' + mm + ' mm';
        sun.innerHTML = sunLine(d.daily?.sunrise?.[0], d.daily?.sunset?.[0]);
      }).catch(() => { if (chosen === mine) now.textContent = 'No weather right now'; });
    }
    const t = { name: place.name, say: place.say || local(place.name), aka: place.aka };
    const told = area ? records(place.to).slice(0, 1) : place.stories || (place.kind === 'capital' || place.kind === 'town' ? records(cc).filter(r => [r.story.headline, r.story.dek, ...storyParagraphs(r.story)].some(x => has(x, t))) : []);
    if (told.length) {
      const list = make('ul', 'cv-place-stories');
      for (const r of told.slice(0, 2)) {
        const li = make('li'), b = button('', r.story.headline);
        const key = registerStory(r.story, r.context);
        b.onclick = () => openRegisteredStory(key, b);
        li.appendChild(b);
        list.appendChild(li);
      }
      parts.push(list);
    }
    if (area) {
      const go = button('cv-place-go', 'Open its map');
      go.onclick = () => { shut(false); openCountry(place.to, canvas, { panel: 2 }); };
      parts.push(go);
    }
    card.replaceChildren(...parts);
    card.hidden = false;
    // Away from the place itself: on a computer the other side of the map; on a phone its
    // foot, or its head for a place low down.
    const [x, y] = area ? [place.x, place.y] : frame.project(place.lon, place.lat);
    card.classList.toggle('is-top', y > frame.height * 0.56);
    card.classList.toggle('is-right', !phone() && x < frame.width * 0.42);
    ring.hidden = area;
    if (!area) put(ring, ...spot(place, frame), frame);
  }
  function shut(back) {
    const was = opener;
    chosen = opener = null;
    ring.hidden = card.hidden = true;
    card.replaceChildren();
    if (back) (was && was.isConnected ? was : find.button).focus({ preventScroll: true });
  }

  /* ---- What was tapped ---- */
  const known = name => name && !/^(river|lake)$/i.test(name);
  function whatIsAt(x, y, reach) {
    const f = frame, cc = f.countryId;
    let best = null, near = reach;
    for (const h of atlasHits) {
      const d = Math.hypot(h.x - x, h.y - y) - (h.kind === 'capital' ? 4 : 0);
      if (d < near) { near = d; best = h; }
    }
    if (!best) best = atlasHits.find(h => h.box && x >= h.box.left && x <= h.box.right && y >= h.box.top && y <= h.box.bottom) || null;
    if (best) {
      const town = (best.kind === 'capital' || best.kind === 'town') && towns(cc).find(t => t.id === normalizeName(best.name));
      return town ? { ...town, stories: pins(cc).find(p => p.id === town.id)?.stories } : { ...best };
    }
    const lon = (x - f.ox) / f.scale, down = (y - f.oy) / f.scale;
    if (mapLayers.water && insideCountry(cc, lon, -down, 15)) {
      const gis = COUNTRY_GIS[cc] || {};
      for (const lake of gis.lakes || []) for (const r of lake.rings || []) {
        if (!known(lake.name) || r.length < 3) continue;
        let within = false;
        for (let i = 0, j = r.length - 1; i < r.length; j = i++) if ((r[i][1] > -down) !== (r[j][1] > -down) && lon < (r[j][0] - r[i][0]) * (-down - r[i][1]) / (r[j][1] - r[i][1]) + r[i][0]) within = !within;
        if (within) return { kind: 'lake', name: lake.name.replace(/ Res\.$/, ' Reservoir'), lon, lat: -down };
      }
      let river = null, gap = Math.min(reach, 14);
      for (const r of gis.rivers || []) if (known(r.name)) for (const line of r.lines || []) for (let i = 1; i < line.length; i++) {
        const [ax, ay] = f.project(...line[i - 1]), [bx, by] = f.project(...line[i]), l2 = (bx - ax) ** 2 + (by - ay) ** 2;
        const t = l2 ? Math.max(0, Math.min(1, ((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / l2)) : 0, d = Math.hypot(ax + t * (bx - ax) - x, ay + t * (by - ay) - y);
        if (d < gap) { gap = d; river = { kind: 'river', name: r.name, lon: line[i][0], lat: line[i][1], px: ax + t * (bx - ax), py: ay + t * (by - ay) }; }
      }
      if (river) return { ...river, lon: (river.px - f.ox) / f.scale, lat: -(river.py - f.oy) / f.scale };
    }
    if (land.ready && !insideCountry(cc, lon, -down)) {
      const probe = small || (small = document.createElement('canvas').getContext('2d', { willReadFrequently: true }));
      probe.save();
      probe.setTransform(1, 0, 0, 1, 0, 0);
      const to = land.africa.find(c => c.cc !== cc && lon > c.box[0] && lon < c.box[2] && down > c.box[1] && down < c.box[3] && probe.isPointInPath(c.path, lon, down));
      probe.restore();
      if (to) return { area: true, to: to.cc, name: COUNTRY_INFO[to.cc].name, say: countryName(to.cc), lon, lat: -down, x, y };
    }
    return null;
  }
  let down = null;
  canvas.addEventListener('pointerdown', e => { down = { x: e.clientX, y: e.clientY, touch: e.pointerType !== 'mouse', alone: e.isPrimary !== false && (!down || down.done || e.isPrimary) }; });
  canvas.addEventListener('click', e => {
    if (!frame || !activeCountryMap || frame.countryId !== activeCountryMap.countryId) return;
    if (down && Math.hypot(e.clientX - down.x, e.clientY - down.y) > 9) return;
    const p = atlasPoint(e), what = whatIsAt(p.x, p.y, down && down.touch ? 24 : 13);
    find.shut();
    opener = null;
    if (what) open(what); else shut(false);
  });
  canvas.addEventListener('pointermove', e => {
    if (e.pointerType !== 'mouse' || e.buttons || !frame || atlasGesture.from) return;
    const p = atlasPoint(e);
    canvas.classList.toggle('cv-map-over', atlasHits.some(h => Math.hypot(h.x - p.x, h.y - p.y) < 13 || (h.box && p.x >= h.box.left && p.x <= h.box.right && p.y >= h.box.top && p.y <= h.box.bottom)));
  });
  stage.addEventListener('keydown', e => { if (e.key === 'Escape' && !card.hidden) { e.stopPropagation(); shut(true); } });

  /* ---- Go to a place: the map glides there, then the card opens ---- */
  function goTo(place, k = 3) {
    const f = frame;
    if (!f) return;
    const v = atlasView, from = { k: v.k, ux: v.ux, uy: v.uy };
    const [x, y] = f.project(place.lon, place.lat);
    const X = (x - v.ux * f.width) / v.k, Y = (y - v.uy * f.height) / v.k, to = Math.max(v.k, k);
    const end = { k: to, ux: 0.5 - X * to / f.width, uy: (phone() ? 0.36 : 0.42) - Y * to / f.height };
    end.ux = Math.max(1 - to, Math.min(0, end.ux));
    end.uy = Math.max(1 - to, Math.min(0, end.uy));
    const arrive = () => { Object.assign(atlasView, end); endAtlasGesture(); open(place); };
    if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) return arrive();
    clearTimeout(atlasGesture.settle);
    beginAtlasGesture();
    const t0 = performance.now(), cc = f.countryId;
    let over = false;
    const done = () => { if (!over) { over = true; if (atlasView.countryId === cc) arrive(); } };
    const move = now => {
      if (over || atlasView.countryId !== cc) return;
      const t = Math.max(0, Math.min(1, (now - t0) / 420)), e = t < 0.5 ? 2 * t * t : 1 - (2 - 2 * t) ** 2 / 2;
      atlasView.k = from.k * (end.k / from.k) ** e;
      const s = end.k === from.k ? e : (atlasView.k - from.k) / (end.k - from.k);
      atlasView.ux = from.ux + (end.ux - from.ux) * s;
      atlasView.uy = from.uy + (end.uy - from.uy) * s;
      previewAtlasGesture();
      if (t < 1) requestAnimationFrame(move); else done();
    };
    requestAnimationFrame(move);
    setTimeout(done, 900);
  }

  /* ---- Find a place ---- */
  const find = (() => {
    const open_ = button('cv-find-btn'), box = make('div', 'cv-find'), input = make('input'), list = make('ul');
    open_.innerHTML = '<svg viewBox="0 0 20 20" width="15" height="15" aria-hidden="true"><circle cx="8.6" cy="8.6" r="5.6"/><path d="M13 13l4.4 4.4"/></svg>';
    open_.appendChild(make('span', '', 'Find a place'));
    open_.setAttribute('aria-label', 'Find a place');
    open_.setAttribute('aria-expanded', 'false');
    input.type = 'search'; input.autocomplete = 'off'; input.spellcheck = false; input.enterKeyHint = 'search';
    input.placeholder = 'Find a place';
    input.setAttribute('aria-label', 'Find a place');
    box.hidden = true;
    if (LANG && LANG.dir === 'rtl') box.dir = 'rtl';
    box.append(input, list);
    document.getElementById('cv-layers').insertBefore(open_, document.getElementById('cv-layer-menu'));
    stage.appendChild(box);
    const all = cc => [...towns(cc),
      ...atlasInfraForCountry(cc).map(i => ({ kind: i.kind, name: i.label, lon: i.lon, lat: i.lat })),
      ...atlasFeaturePoints(cc).filter(l => l.kind !== 'city').map(l => ({ kind: l.kind, name: l.name, lon: l.lon, lat: l.lat }))
    ].map(p => ({ ...p, say: p.say || local(p.name) }));
    const fold = s => String(s || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
    let rows = [];
    function fill() {
      if (!frame) return;
      const q = fold(input.value.trim()), cc = frame.countryId;
      const starts = p => fold(p.say).startsWith(q) || fold(p.name).startsWith(q);
      const found = all(cc).filter(p => !q || [p.say, p.name, p.aka].some(n => n && fold(n).includes(q)));
      rows = (q ? [...found.filter(starts), ...found.filter(p => !starts(p))] : found).slice(0, 6);
      list.replaceChildren(...(rows.length ? rows.map(p => {
        const li = make('li'), b = button(), pin = pins(cc).find(x => x.id === p.id && p.id);
        b.append(make('b', '', p.say), make('span', '', kindOf(p)));
        if (pin) b.classList.add('has-news');
        b.onclick = () => pick({ ...p, stories: pin?.stories });
        li.appendChild(b);
        return li;
      }) : [make('li', 'cv-find-none', 'No place with that name on this map')]));
    }
    function pick(p) { shutBox(); opener = open_; goTo(p); }
    function shutBox() { if (box.hidden) return; box.hidden = true; open_.setAttribute('aria-expanded', 'false'); }
    open_.addEventListener('click', () => {
      if (!box.hidden) return shutBox();
      document.getElementById('cv-layer-menu')?.removeAttribute('open');
      shut(false);
      input.value = '';
      box.hidden = false;
      open_.setAttribute('aria-expanded', 'true');
      fill();
      // Inside the tap, or an iPhone keeps its keyboard down.
      input.focus({ preventScroll: true });
    });
    input.addEventListener('input', fill);
    input.addEventListener('keydown', e => {
      if (e.key === 'Enter' && rows[0]) { e.preventDefault(); pick({ ...rows[0], stories: pins(frame.countryId).find(x => x.id === rows[0].id && rows[0].id)?.stories }); }
      if (e.key === 'ArrowDown') { e.preventDefault(); list.querySelector('button')?.focus(); }
    });
    box.addEventListener('keydown', e => {
      if (e.key === 'Escape') { e.stopPropagation(); shutBox(); open_.focus(); }
      const at = [...list.querySelectorAll('button')], i = at.indexOf(document.activeElement);
      if (i < 0 || !/^Arrow(Up|Down)$/.test(e.key)) return;
      e.preventDefault();
      const to = i + (e.key === 'ArrowDown' ? 1 : -1);
      (to < 0 ? input : at[Math.min(to, at.length - 1)]).focus();
    });
    document.addEventListener('pointerdown', e => { if (!box.hidden && !box.contains(e.target) && !open_.contains(e.target)) shutBox(); }, true);
    return { button: open_, shut: shutBox };
  })();

  // The names of the towns in the news: placed before every other label, drawn after the water.
  const NEWS_FONT = '700 12.5px system-ui, -apple-system, "Segoe UI", sans-serif';
  let newsNames = [];

  window.ASJ_ATLAS = {
    // Part of what decides whether the map must be drawn again (drawCountryMap).
    stamp: () => (land.ready ? 1 : 0) + ':' + pins(activeCountryMap?.countryId || '').length + ':' + pinned.key,
    pins: cc => pins(cc).map(p => ({ name: p.name, stories: p.stories.map(s => s.story.headline) })),
    under, water, follow, lines,
    // Before the country's own labels: room for the pins and the scale bar, and the name of
    // each town in the news, so it is never the one left out. Returns the towns named.
    reserve(ctx, f, placed) {
      if (chosen && chosen.cc !== f.countryId) shut(false);
      const bar = scaleBox(f), named = new Set();
      newsNames = [];
      placed.push({ left: bar.x - 8, right: bar.x + bar.w + 8, top: bar.y - 3, bottom: bar.y + bar.h + 4, reserved: true });
      if (!mapLayers.places) return named;
      const list = spots(f).filter(([, x, y]) => x > 0 && y > 0 && x < f.width && y < f.height);
      for (const [, x, y] of list) placed.push({ left: x - 11, right: x + 11, top: y - 11, bottom: y + 11, reserved: true });
      if (!mapLayers.labels) return named;
      ctx.save();
      ctx.font = NEWS_FONT;
      for (const [p, x, y] of list) {
        if (p.kind === 'capital') continue;
        const w = ctx.measureText(p.say).width;
        // Right of its pin, left of it, over or under it: the first that is free.
        for (const [cx, cy] of [[15 + w / 2, 0], [-15 - w / 2, 0], [0, -21], [0, 21], [10 + w / 2, -15], [10 + w / 2, 15], [-10 - w / 2, -15], [-10 - w / 2, 15]]) {
          const box = { left: x + cx - w / 2 - 3, right: x + cx + w / 2 + 3, top: y + cy - 8, bottom: y + cy + 8, reserved: true };
          if (box.left < 4 || box.right > f.width - 4 || box.top < 4 || box.bottom > f.height - 4 || placed.some(o => boxesOverlap(box, o))) continue;
          newsNames.push([p.say, x + cx, y + cy]);
          placed.push(box);
          named.add(p.id);
          break;
        }
      }
      ctx.restore();
      return named;
    },
    over(ctx, f, placed) {
      ctx.save();
      ctx.font = NEWS_FONT;
      ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.lineJoin = 'round'; ctx.lineWidth = 3; ctx.strokeStyle = 'rgba(8,15,10,.9)'; ctx.fillStyle = '#ffffff';
      if (LANG) ctx.direction = LANG.dir === 'rtl' ? 'rtl' : 'ltr';
      for (const [text, x, y] of newsNames) { ctx.strokeText(text, x, y); ctx.fillText(text, x, y); }
      ctx.restore();
      frame = f;
      lineNames(ctx, f, placed);
      areaNames(ctx, f, placed);
      drawScale(ctx, f);
      setPins(f);
      const key = document.querySelector('.cv-map-legend .story');
      if (key) key.hidden = !layer.querySelector('.cv-pin');
    }
  };
  const again = () => { if (activeCountryMap) repaintAtlasFor(activeCountryMap.countryId); };
  loadLand().then(() => { window.ASJ_ATLAS_READY = true; again(); });
  // The stories' text comes after their headlines, and names more towns.
  window.ASJ_FULL_READY?.then(again, () => {});
})();
