// Which sites give a GitHub runner the company prices of each exchange? AFX, the present
// source, does not answer runners. Prints each answer (gzip + base64) into the job log.
// A trial on a branch: reads public pages once, publishes nothing. ASCII only.
import zlib from 'node:zlib';
import { execFileSync } from 'node:child_process';
const UA = 'Mozilla/5.0 (compatible; ASJ-markets/1.0; +https://africanstreetjournal.com)';
const get = (id, url, opt = {}) => ({ id, url, ...opt });
const cols = ['name', 'description', 'close', 'change', 'change_abs', 'time', 'currency', 'type', 'volume', 'market_cap_basic', 'exchange'];
const tv = m => get('tv-' + m, 'https://scanner.tradingview.com/' + m + '/scan', { post: JSON.stringify({ columns: cols, range: [0, 600], sort: { sortBy: 'market_cap_basic', sortOrder: 'desc' }, options: { lang: 'en' } }) });
const g = markets => JSON.stringify({ markets, columns: cols, range: [0, 700], sort: { sortBy: 'market_cap_basic', sortOrder: 'desc' }, options: { lang: 'en' } });
const LIST = [
  get('nse-ticker', 'https://nsenairobi.nse.co.ke/nseticker/api/v1/ticker', { post: '{"nopage":"true","isinno":"KE3000009674"}' }),
  get('bse-watch-api', 'https://apis.bse.co.bw/api/v1/market-watch', { post: '' }),
  ...['nigeria', 'zimbabwe', 'malawi', 'brvm', 'ivory-coast', 'cote-divoire', 'west-africa', 'egypt', 'morocco', 'tunisia'].map(c => get('mansa-' + c, 'https://www.mansamarkets.com/' + c)),
  get('mansa-za2', 'https://www.mansamarkets.com/south-africa?page=2'), get('mansa-terms', 'https://www.mansamarkets.com/terms')
];
async function one(t) {
  const init = { headers: { 'User-Agent': UA, Accept: '*/*' }, signal: AbortSignal.timeout(25000) };
  if (t.post !== undefined) { init.method = 'POST'; init.body = t.post; init.headers['Content-Type'] = 'application/json'; }
  try { const r = await fetch(t.url, init); return { status: r.status, how: 'fetch', type: r.headers.get('content-type'), body: Buffer.from(await r.arrayBuffer()) }; }
  catch (e) {
    try {
      const a = ['-sL', '--max-time', '25', '-A', UA, '-w', '\n%{http_code}'].concat(t.post !== undefined ? ['-X', 'POST', '-H', 'Content-Type: application/json', '-d', t.post] : [], [t.url]);
      const out = execFileSync('curl', a, { maxBuffer: 5e7 }); const at = out.lastIndexOf(10);
      return { status: +out.subarray(at + 1), how: 'curl after ' + (e.cause?.code || e.message), body: out.subarray(0, at) };
    } catch (x) { return { status: 0, how: (e.cause?.code || e.message) + ' / curl ' + (x.status ?? x.message), body: Buffer.alloc(0) }; }
  }
}
const only = process.argv.slice(2);
const todo = only.length ? only.map((u, i) => { const [id, url, post] = u.split('|'); return get(id, url, post !== undefined ? { post } : {}); }) : LIST;
const done = await Promise.all(todo.map(async t => [t, await one(t)]));
for (const [t, r] of done) console.log('PROBE ' + JSON.stringify({ id: t.id, url: t.url, status: r.status, how: r.how, type: r.type, bytes: r.body.length }));
for (const [t, r] of done) {
  if (!r.body.length) continue;
  const b = zlib.gzipSync(r.body, { level: 9 }).toString('base64');
  if (b.length > 1.2e6) { console.log('TOOBIG ' + t.id); continue; }
  for (let i = 0; i < b.length; i += 6000) console.log('BODY ' + t.id + ' ' + b.slice(i, i + 6000));
}
