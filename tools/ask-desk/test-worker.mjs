// Tests the Ask the desk Worker with a fake model and a fake website: no network, no key,
// no cost, a second or two. Run: node tools/ask-desk/test-worker.mjs
// (test-live.mjs is the one that asks the real models.) ASCII only.
const { default: W } = await import(process.argv[2] || './worker.js');
let files = () => new Response('no', { status: 404 });
let model = () => 'ok', calls = [], site = () => new Response('no', { status: 404 }), ipn = 0;
globalThis.fetch = async (url, init = {}) => {
  url = String(url); calls.push({ url, init, body: init.body ? JSON.parse(init.body) : null });
  if (url.startsWith('https://openrouter.ai/')) {
    const r = await model(JSON.parse(init.body), init);
    if (r instanceof Response) return r;
    return new Response(JSON.stringify({ model: JSON.parse(init.body).model, choices: [{ message: { content: r } }] }), { status: 200 });
  }
  if (url.startsWith('https://africanstreetjournal.com/')) return site(url);
  if (url.startsWith('https://github.com/')) return files(url, init);
  throw new Error('unexpected ' + url);
};
const env = { OPENROUTER_API_KEY: 'k' };
const O = 'https://africanstreetjournal.com';
const req = (body, o = {}) => W.fetch(new Request('https://x.dev' + (o.path || '/ask'), {
  method: o.method || 'POST', headers: { ...(o.origin === null ? {} : { Origin: o.origin || O }), 'CF-Connecting-IP': o.ip || '10.0.0.' + (++ipn) },
  body: ['GET', 'OPTIONS'].includes(o.method) ? undefined : typeof body === 'string' ? body : JSON.stringify(body) }), o.env || env);
let pass = 0, fail = 0; const bad = [];
const t = (name, ok, got) => { if (ok) pass++; else { fail++; bad.push('FAIL ' + name + '  got: ' + JSON.stringify(got)?.slice(0, 260)); } };
const S = (n, x = {}) => ({ country: 'Kenya', date: '2026-12-24', headline: 'Story ' + n + ' fuel price rises 9.25% to 210 shillings', dek: 'Dek ' + n, text: 'Body ' + n + ' cost 1,200 shillings.', url: '/ke/s' + n + '/', ...x });
const ask = async (ans, extra = {}, o) => { model = () => ans; calls = []; const r = await req({ question: 'Why is fuel dearer?', stories: [S(1), S(2), S(3)], ...extra }, o); return { status: r.status, h: r.headers, ...(await r.json()) }; };
let r;
// Doors
t('other path 404', (await req({}, { path: '/' })).status === 404);
t('GET 405', (await req(null, { method: 'GET' })).status === 405);
t('foreign origin 403', (await req({}, { origin: 'https://evil.com' })).status === 403);
t('look-alike origin 403', (await req({}, { origin: 'https://africanstreetjournal.com.evil.com' })).status === 403);
t('null origin 403', (await req({}, { origin: 'null' })).status === 403);
t('no origin 403', (await req({}, { origin: null })).status === 403);
r = await req({}, { origin: 'https://evil.com', method: 'OPTIONS' }); t('foreign preflight 403, no CORS', r.status === 403 && !r.headers.get('Access-Control-Allow-Origin'));
r = await req({}, { method: 'OPTIONS' }); t('own preflight 204', r.status === 204 && r.headers.get('Access-Control-Allow-Origin') === O);
t('no key 503', (await req({}, { env: {} })).status === 503);
t('bad json 400', (await req('{oops')).status === 400);
for (const b of ['null', '[]', '1', '"x"', '{}', '{"question":"a"}', '{"question":{"a":1}}', '{"question":null}']) { model = () => 'x.'; const q = await req(b); t('odd body ' + b, q.status === 400 || (b.includes('{"a"') && q.status === 200), q.status); }
r = await ask('We have not reported on it.', { stories: 'nope', history: 'nope', lang: '__proto__', edition: 5 }); t('odd types survive', r.status === 200 && r.answer, r);
r = await ask('We have not reported on it.', { stories: [null, 5, {}, S(1)] }); t('odd stories survive', r.status === 200, r);
// Limits
let codes = []; for (let i = 0; i < 8; i++) { model = () => 'Fine.'; codes.push((await req({ question: 'hello there', stories: [] }, { ip: '9.9.9.9' })).status); } t('6 a minute per reader', codes.join() === '200,200,200,200,200,200,429,429', codes);
r = await ask('Fine.', { question: 'q'.repeat(5000), stories: Array.from({ length: 200 }, (_, i) => S(i, { text: 'z'.repeat(9000) })) }); { const m = calls.at(-1).body.messages; t('long input is cut', JSON.stringify(m).length < 32000, JSON.stringify(m).length); }
// Figures
r = await ask('Fuel rose 9.25% to 210 shillings [1]. It cost $77 billion [2].'); t('made-up figure dropped, true kept', /9\.25%/.test(r.answer) && !/77/.test(r.answer) && r.dropped === 1, r);
r = await ask('Fuel fell 12% [1].'); t('only made-up: no answer', r.answer === null && r.reason === 'unverified', r);
r = await ask('It hit 7% [1].'); t('lone digit with % checked', r.answer === null, r);
r = await ask('In 3 countries fuel rose [1].'); t('lone count allowed', !!r.answer, r);
r = await ask('Nineteen people died [1].'); t('number word checked', r.answer === null, r);
r = await ask('It happened on 24 December 2026 [1].'); t('the date of a story passes', !!r.answer, r);
r = await ask('It was 9 of 24 [1].', { stories: [S(1, { date: '2026-08-04' })] }); t('24 not in a 4 August story', r.answer === null, r);
r = await ask('Prices rose 24% [1].'); t('24% is not "24 December"', r.answer === null, r);
r = await ask('It cost $2026 [1].'); t('$2026 is not the year', r.answer === null, r);
r = await ask('Mr. Ruto announced $77 billion [1].'); t('"Mr." never stands alone', r.answer === null, r);
r = await ask('Mr. Ruto met the U.S. envoy [1]. Fuel rose [2].'); t('abbreviations keep sentences whole', r.answer === 'Mr. Ruto met the U.S. envoy [1]. Fuel rose [2].', r);
r = await ask('Fuel rose [1]. It now costs 9.25'); t('cut inside a decimal', r.answer === 'Fuel rose [1].', r);
r = await ask('Inflation reached 55% [1].'); t('55% is not "55 countries"', r.answer === null, r);
r = await ask('We covered all 55 countries in the last 30 days.'); t('30 days and 55 countries allowed', !!r.answer, r);
const ar = n => String(n).replace(/\d/g, d => String.fromCharCode(0x660 + +d)), fa = n => String(n).replace(/\d/g, d => String.fromCharCode(0x6f0 + +d));
r = await ask('\u0627\u0631\u062a\u0641\u0639 \u0627\u0644\u0648\u0642\u0648\u062f ' + ar(77) + '\u066a [1].', { lang: 'ar' }); t('Arabic-Indic digits are checked', r.answer === null, r);
r = await ask('\u0627\u0631\u062a\u0641\u0639 \u0627\u0644\u0648\u0642\u0648\u062f ' + fa(77) + '\u066a [1].', { lang: 'ar' }); t('Persian digits are checked', r.answer === null, r);
r = await ask('\u0627\u0631\u062a\u0641\u0639 \u0627\u0644\u0648\u0642\u0648\u062f ' + ar('9') + '\u066b' + ar(25) + '\u066a [1].', { lang: 'ar' }); t('a true Arabic-Indic figure passes', !!r.answer, r);
r = await ask('Le carburant a pris 9,25 % [1].', { lang: 'fr' }); t('French decimal comma passes when true', !!r.answer, r);
r = await ask('Le carburant a pris 9,75 % [1].', { lang: 'fr' }); t('French decimal comma dropped when false', r.answer === null, r);
r = await ask('Il a co\u00fbt\u00e9 1\u202f200 shillings [1].', { lang: 'fr' }); t('French thousands space passes when true', !!r.answer, r);
r = await ask('Il a co\u00fbt\u00e9 1.200 xelins [1].', { lang: 'pt' }); t('Portuguese thousands point passes when true', !!r.answer, r);
r = await ask('Bei ilipanda kwa sitini [1].', { lang: 'sw' }); t('Swahili number word checked', r.answer === null, r);
// Citations
r = await ask('Third thing [3]. First thing [1].'); t('citations renumbered in order', r.answer === 'Third thing [1]. First thing [2].' && r.used.join() === '2,0,1', r);
r = await ask('A claim [9].'); t('citation of no story dropped', r.answer === null, r);
for (const c of ['[3, 1]', '[3,1]', '[3; 1]', '[3 and 1]']) { r = await ask('Both rose ' + c + '.'); t('"' + c + '" becomes [1][2]', r.answer === 'Both rose [1][2].' && r.used.join() === '2,0,1', r); }
r = await ask('Both rose [Story 3].'); t('"[Story 3]" becomes [1]', r.answer === 'Both rose [1].', r);
r = await ask('Both rose [1-3].'); t('"[1-3]" becomes three', r.answer === 'Both rose [1][2][3].', r);
// Text shape
r = await ask('The minister said "we will pay." [1]'); t('quote then citation kept', r.answer === 'The minister said "we will pay." [1]', r.answer);
r = await ask('Fuel rose [1]. The minister said "we will pay."'); t('closing quote at the end kept', r.answer === 'Fuel rose [1]. The minister said "we will pay."', r.answer);
r = await ask('Fuel rose [1]. The minister said \u201cwe will pay.\u201d'); t('curly closing quote kept', r.answer.endsWith('pay.\u201d'), r.answer);
r = await ask('Fuel rose [1]. The minister (now in Kisumu.)'); t('closing bracket kept', r.answer.endsWith('Kisumu.)'), r.answer);
r = await ask('Fuel rose [1]. The government plans QR codes and'); t('unfinished tail cut', r.answer === 'Fuel rose [1].', r.answer);
r = await ask('<think>secret 77</think>Fuel rose [1].'); t('thinking removed', r.answer === 'Fuel rose [1].', r);
r = await ask('<think>never closed, Fuel rose [1]'); t('unclosed thinking never shown', !/think/i.test(r.answer || ''), r);
r = await ask('## Title\n- **Fuel** rose [1].'); t('markdown removed', !/[#*]/.test(r.answer), r.answer);
r = await ask('Fuel rose [1]. <img src=x onerror=alert(1)> done.'); t('HTML passed as text (page must escape)', true);
r = await ask('Fuel rose [1].\n\nBACKGROUND: The IMF lends to governments. It has 190 members.'); t('background split, figures dropped', r.background === 'The IMF lends to governments.' && r.answer === 'Fuel rose [1].', r);
r = await ask('Fuel rose [1].\n\nBACKGROUND: \u0627\u0644\u0635\u0646\u062f\u0648\u0642 \u064a\u0642\u0631\u0636 ' + ar(190) + ' \u062f\u0648\u0644\u0629.', { lang: 'ar' }); t('background Arabic digits dropped', r.background === '', r);
r = await ask('BACKGROUND: The IMF lends to governments.'); t('background alone is returned', r.background && !r.answer, r);
// Choosing stories
const pool = Array.from({ length: 80 }, (_, i) => S(i + 1, { text: '' }));
site = () => new Response('<article><p>Page &#8364; text 4,321 &#x110000; end.</p></article>', { status: 200 });
let n = 0; model = b => (n++ === 0 ? '80, 3, 3, 999, 12' : 'Fuel rose [2]. It cost 4,321 [1].'); calls = [];
r = await (await req({ question: 'fuel?', stories: pool, pick: true })).json(); t('picks, then renumbers', r.used.join() === '2,79,11' && r.answer === 'Fuel rose [1]. It cost 4,321 [2].', r);
t('chosen stories fetched from the site', calls.filter(c => c.url.startsWith(O)).length === 3, calls.map(c => c.url));
n = 0; model = b => (n++ === 0 ? new Response('no', { status: 500 }) : 'Fuel rose [1].'); r = await (await req({ question: 'fuel?', stories: pool, pick: true })).json(); t('picker fails: first six stand', r.used.join() === '0,1,2,3,4,5', r);
n = 0; model = () => (n++, 'Fuel rose [1].'); r = await (await req({ question: 'top news', stories: pool, pick: true, broad: true })).json(); t('broad: no picker', n === 1 && r.used.join() === '0,1,2,3,4,5', { n, r });
calls = []; model = () => 'Fine.'; await req({ question: 'fuel?', stories: [S(1, { text: '', url: 'https://evil.com/x' }), S(2, { text: '', url: '/ke/../../x/' }), S(3, { text: '', url: '//evil.com/' })] }); t('never fetches other addresses', !calls.some(c => !c.url.startsWith('https://openrouter')), calls.map(c => c.url));
// Models failing
let seq = []; model = b => { seq.push(b.model); return b.model.includes('claude') ? new Response('', { status: 402 }) : b.model.includes('nemotron-3-ultra') ? 'Fuel rose [1].' : new Response('', { status: 429 }); };
r = await (await req({ question: 'fuel?', stories: [S(1)] })).json(); t('falls through to a free model', r.answer === 'Fuel rose [1].' && seq.length === 4, { seq, r });
model = () => new Response('', { status: 429 }); r = await req({ question: 'fuel?', stories: [S(1)] }); let j = await r.json(); t('all fail: 502 with reasons', r.status === 502 && /429/.test(j.message), j);
t('no key or prompt in errors', !/Bearer|\bk\b/.test(JSON.stringify(j)), j);
model = () => { throw new Error('net'); }; r = await req({ question: 'fuel?', stories: [S(1)] }); t('network error: 502', r.status === 502);
model = b => b.model.includes('claude') ? new Response('<html>', { status: 200 }) : 'Fuel rose [1].'; r = await (await req({ question: 'fuel?', stories: [S(1)] })).json(); t('non-JSON answer: next model', r.answer === 'Fuel rose [1].', r);
r = await ask('Both rose \u30103\u3011.'); t('full-width brackets read as citations', r.answer === 'Both rose [1].', r);
r = await ask('\u0627\u0631\u062a\u0641\u0639 [' + ar(3) + '].', { lang: 'ar' }); t('Arabic-digit citation read', r.used[0] === 2, r);
r = await ask('In 2026 200 shillings became 210 [1].', { stories: [S(1, { text: 'In 2026 the 200 shilling price rose.' })] }); t('a year before a price is not one number', !!r.answer, r);
// The recordings: the file named, the part asked for, and nothing else
const mp3 = '/audio/2026-12-26/ke-fuel-price-rises-1a2b3c.mp3';
const hear = (path, o = {}) => { calls = []; return W.fetch(new Request('https://x.dev' + path, { method: o.method || 'GET', headers: o.range ? { Range: o.range } : {} }), o.env || {}); };
files = (u, i) => new Response(i.method === 'HEAD' ? null : 'sound', { status: i.headers.Range ? 206 : 200, headers: { 'Content-Type': 'application/octet-stream', 'Content-Disposition': 'attachment; filename=x', 'Content-Length': '5', ...(i.headers.Range ? { 'Content-Range': 'bytes 0-4/9' } : {}) } });
r = await hear(mp3); t('recording: whole file, named as an MP3', r.status === 200 && r.headers.get('Content-Type') === 'audio/mpeg' && !r.headers.get('Content-Disposition') && await r.text() === 'sound', [...r.headers]);
t('recording: needs no key and asks for that one file', calls.length === 1 && calls[0].url.endsWith('/releases/download/audio-2026-12-26/ke-fuel-price-rises-1a2b3c.mp3'), calls.map(c => c.url));
t('recording: the reader never sees where it is kept', !/github/i.test(JSON.stringify([...r.headers])), [...r.headers]);
r = await hear(mp3, { range: 'bytes=0-4' }); t('recording: part of a file', r.status === 206 && r.headers.get('Content-Range') === 'bytes 0-4/9' && calls[0].init.headers.Range === 'bytes=0-4', r.status);
r = await hear(mp3, { range: 'bytes=0-4, 6-8' }); t('recording: an odd Range is not passed on', !calls[0].init.headers.Range, calls[0].init);
r = await hear(mp3, { method: 'HEAD' }); t('recording: HEAD', r.status === 200 && r.headers.get('Content-Length') === '5' && await r.text() === '', r.status);
r = await hear(mp3, { method: 'POST' }); t('recording: POST 405', r.status === 405 && !calls.length, r.status);
for (const p of ['/audio/', '/audio/2026-12-26/', '/audio/2026-12-26/ke-a.exe', '/audio/2026-12-26/../../x.mp3', '/audio/2026-12-26/KE-a.mp3', '/audio/2026-12-26/ke-a%2f..%2fb.mp3', '/audio/test/ke-a.mp3', mp3 + '/x']) { r = await hear(p); t('recording: fetches nothing for ' + p, !calls.length && r.status >= 400, r.status); }
files = () => new Response('gone', { status: 404 }); r = await hear(mp3); t('recording: missing is 404, not kept', r.status === 404 && r.headers.get('Cache-Control') === 'no-store', r.status);
files = () => new Response('busy', { status: 503 }); t('recording: a fault there is 502', (await hear(mp3)).status === 502);
files = () => { throw new Error('net'); }; t('recording: network error is 502', (await hear(mp3)).status === 502);
console.log(pass + ' passed, ' + fail + ' failed'); bad.forEach(b => console.log(b)); process.exit(fail ? 1 : 0);
