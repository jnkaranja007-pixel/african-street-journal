// Which sites give a GitHub runner the company prices of each exchange? AFX, the present
// source, does not answer runners. Prints each answer (gzip + base64) into the job log.
// A trial on a branch: reads public pages once, publishes nothing. ASCII only.
import zlib from 'node:zlib';
import { execFileSync } from 'node:child_process';
const UA = 'Mozilla/5.0 (compatible; ASJ-markets/1.0; +https://africanstreetjournal.com)';
const get = (id, url, opt = {}) => ({ id, url, ...opt });
const cols = ['name', 'description', 'close', 'change', 'change_abs', 'time', 'currency', 'type', 'volume', 'market_cap_basic', 'exchange'];
const tv = m => get('tv-' + m, 'https://scanner.tradingview.com/' + m + '/scan', { post: JSON.stringify({ columns: cols, range: [0, 600], sort: { sortBy: 'market_cap_basic', sortOrder: 'desc' }, options: { lang: 'en' } }) });
const LIST = [
  ...['southafrica', 'nigeria', 'kenya', 'egypt', 'morocco', 'tunisia', 'ghana', 'botswana', 'mauritius', 'tanzania', 'uganda', 'zambia', 'zimbabwe', 'namibia', 'ivorycoast'].map(tv),
  get('tv-robots', 'https://scanner.tradingview.com/robots.txt'),
  get('ngx-rest', 'https://doclib.ngxgroup.com/REST/api/statistics/equities/?market=&sector=&orderby=&pageSize=400&pageNo=0'),
  get('ngx-page', 'https://ngxgroup.com/exchange/data/equities-price-list/'),
  get('nse-stats', 'https://www.nse.co.ke/dataservices/market-statistics/'),
  get('nse-home', 'https://www.nse.co.ke/'),
  get('brvm', 'https://www.brvm.org/fr/cours-actions/0'),
  get('brvm-robots', 'https://www.brvm.org/robots.txt'),
  get('mansa-ghana', 'https://www.mansamarkets.com/ghana'), get('mansa-zambia', 'https://www.mansamarkets.com/zambia'),
  get('mansa-home', 'https://www.mansamarkets.com/'), get('mansa-robots', 'https://www.mansamarkets.com/robots.txt'),
  get('gse-data', 'https://gse.com.gh/trading-and-data/'),
  get('zse-prices', 'https://ds88jcmqc11je.cloudfront.net/api/fetch/prices?exchange=ZSE'),
  get('zse-sheet', 'https://ds88jcmqc11je.cloudfront.net/api/fetch/price-sheet?exchange=ZSE'),
  get('zse-home', 'https://www.zse.co.zw/'), get('zse-sheet-page', 'https://www.zse.co.zw/price-sheet'),
  get('bse-home', 'https://www.bse.co.bw/'), get('bse-api', 'https://apis.bse.co.bw/api/v1/equities', { post: '' }),
  get('mse-main', 'https://mse.co.mw/market/mainboard'), get('mse-home', 'https://www.mse.co.mw/'),
  get('use-delayed', 'https://www.use.or.ug/api/delayed-data'), get('use-home', 'https://www.use.or.ug/'),
  get('luse', 'https://www.luse.co.zm/'),
  get('dse-home', 'https://www.dse.co.tz/'), get('dse-api', 'https://api.dse.co.tz/api/market-data?isBond=false'),
  get('rse', 'https://www.rse.rw/'), get('nsx', 'https://nsx.com.na/'),
  get('sem', 'https://www.stockexchangeofmauritius.com/products-market-data/equities-board/trading-quotes'),
  get('afx-p2', 'https://afx.kwayisi.org/ngx/?page=2')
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
