// Tests the small Workers (desk-trigger, asj-cron, afx-relay) with a fake network.
// Run: node tools/test-workers.mjs   ASCII only.
import { readFileSync } from 'node:fs';
const load = name => import('data:text/javascript;base64,' + readFileSync(new URL('./' + name + '/worker.js', import.meta.url)).toString('base64'));
let fails = 0;
let last, status = 204, throwIt = false, n = 0;
globalThis.fetch = async (u, i) => { n++; last = { u: String(u), i }; if (throwIt) throw new Error('net'); return new Response(status === 204 ? null : 'nope', { status }); };
let store = new Map(); globalThis.caches = { default: { match: async k => store.get(k.url)?.clone(), put: async (k, v) => void store.set(k.url, v) } };
const log = [], err = []; console.error = (...a) => err.push(a.join(' ')); const L = console.log; console.log = (...a) => log.push(a.join(' '));
const t = (name, ok, got) => { if (!ok) fails++; L((ok ? 'PASS ' : 'FAIL ') + name + (ok ? '' : '  ' + JSON.stringify(got))); };
const run = async (W, env) => { const p = []; await W.scheduled({ cron: '40 1 * * *' }, env, { waitUntil: x => p.push(x) }); await Promise.all(p); };
const T = (await load('desk-trigger')).default, C = (await load('asj-cron')).default, A = (await load('afx-relay')).default;
await run(T, { GITHUB_TOKEN: ' github_pat_AB12\n' }); t('trigger cleans a pasted token', last.i.headers.Authorization === 'Bearer github_pat_AB12', last);
t('trigger sends timed=yes to main', last.i.body === '{"ref":"main","inputs":{"timed":"yes"}}', last.i.body);
err.length = 0; await run(T, {}); t('trigger without a token logs an error, no crash', /not set/.test(err[0]), err);
status = 401; err.length = 0; await run(T, { GITHUB_TOKEN: 'x' }); t('trigger logs a refused token', /401/.test(err[0]) && !/Bearer/.test(err[0]), err);
throwIt = true; err.length = 0; await run(T, { GITHUB_TOKEN: 'x' }); t('trigger survives a network error', /net/.test(err[0]), err); throwIt = false; status = 204;
n = 0; let r = await T.fetch(new Request('https://x/')); t('opening the trigger starts nothing', n === 0 && r.status === 200, n);
n = 0; r = await C.fetch(new Request('https://x/'), { GITHUB_TOKEN: 'x' }); t('opening asj-cron starts nothing', n === 0, 'a stranger opening the address started the desk ' + n + ' time(s)');
await run(C, { GITHUB_TOKEN: ' tok\n' }).catch(e => t('asj-cron cron run', false, e.message)); t('asj-cron sends a clean token', last.i.headers.Authorization === 'Bearer tok', last.i.headers.Authorization);
status = 200; const ctx = { waitUntil() {} };
t('relay: POST refused', (await A.fetch(new Request('https://x/ngx/', { method: 'POST' }), {}, ctx)).status === 405);
t('relay: other page refused', (await A.fetch(new Request('https://x/admin'), {}, ctx)).status === 404);
n = 0; await A.fetch(new Request('https://x/ngx/'), {}, ctx); await A.fetch(new Request('https://x/ngx/'), {}, ctx); t('relay: caches', n === 1, n);
await A.fetch(new Request('https://x/ngx/?page=2'), {}, ctx); t('relay: page 2 reaches page 2', /page=2/.test(last.u), last.u);
t('relay: only plain page numbers', (await A.fetch(new Request('https://x/ngx/?page=2%26x'), {}, ctx)).status === 404 && (await A.fetch(new Request('https://x/ngx/?page=50'), {}, ctx)).status === 404);
L(fails ? fails + ' failed' : 'All Worker tests passed.');
process.exit(fails ? 1 : 0);
