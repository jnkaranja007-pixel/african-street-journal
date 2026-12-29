const APP_DATA = window.UNITED_AFRICA_DATA || {};

// A story's prose is shipped once, as paragraphs. The published payload used to carry
// `body` as well - the same text joined by blank lines - which was 31% of the file and
// bought the reader nothing. The desk still records both; this rebuilds the field the
// rest of the app reads, so nothing downstream has to know about the change.
// Archived editions come through the same door, hence a function rather than a loop.
function hydrateBriefs(byCountry) {
  if (!byCountry) return byCountry;
  for (const list of Object.values(byCountry)) {
    if (!Array.isArray(list)) continue;
    for (const story of list) {
      if (!story || story.body) continue;
      if (Array.isArray(story.paragraphs) && story.paragraphs.length) {
        story.body = story.paragraphs.join('\n\n');
      }
    }
  }
  return byCountry;
}

const AI_BRIEFS = hydrateBriefs((window.UNITED_AFRICA_BRIEFS && window.UNITED_AFRICA_BRIEFS.byCountry) || {});

// The page in another language (1 Dec 2026). The owner wanted one page with a language
// menu, not a separate site per language. index.html loads data/lang-<code>.js before
// this file when the reader has picked a language (scripts/build-lang-data.ps1 writes
// it from the translation run's store). Its headlines and deks replace the English ones
// here, before anything is drawn or indexed; the paragraphs and why-lines come with the
// English prose (loadDeferredHalf) and are applied again after that merge. A story with
// no translation yet stays in English and is marked as English (ASJ_LANG_EN).
const LANG = window.ASJ_LANG && window.ASJ_LANG.code && window.ASJ_LANG.code !== 'en' ? window.ASJ_LANG : null;
document.documentElement.lang = LANG ? LANG.code : 'en';
if (LANG && LANG.dir === 'rtl') document.documentElement.classList.add('lang-rtl');
const ASJ_LANG_EN = new Set();
function applyLang() {
  if (!LANG) return;
  const light = LANG.stories || {};
  const full = (window.ASJ_LANG_FULL && window.ASJ_LANG_FULL.stories) || {};
  ASJ_LANG_EN.clear();
  for (const list of Object.values(AI_BRIEFS)) {
    if (!Array.isArray(list)) continue;
    for (const story of list) {
      if (!story) continue;
      const id = String(story.articleId || '');
      const t = light[id];
      if (!t || !t.h) { if (story.headline) ASJ_LANG_EN.add(story.headline); continue; }
      if (!story.en) story.en = { headline: story.headline, dek: story.dek };
      story.lang = LANG.code;
      // Since 15 Dec 2026 only some translated stories have a page of their own ("u");
      // the others link and share their English page. Older data files mark none.
      story.langPage = !LANG.paged || !!t.u;
      story.headline = t.h;
      if (t.d) story.dek = t.d;
      const f = full[id];
      if (!f) continue;
      // None in the translation: none on the page, rather than the English one.
      story.why = f.w || '';
      if (Array.isArray(f.p) && f.p.length) { story.paragraphs = f.p; story.body = f.p.join('\n\n'); }
      // The lens lines are English; the translated why-line stands in for them.
      if (story.lenses) for (const lens of Object.values(story.lenses)) if (lens && lens.why) delete lens.why;
    }
  }
}
applyLang();
const AI_BRIEFS_AT = (window.UNITED_AFRICA_BRIEFS && window.UNITED_AFRICA_BRIEFS.generated) || null;
// Per-country brief dates: the pipeline carries a country's last good briefs through failed
// runs, so its stories can be older than the edition date — show the honest per-country stamp.
const AI_BRIEFS_DATES = (window.UNITED_AFRICA_BRIEFS && window.UNITED_AFRICA_BRIEFS.dates) || {};
// Market heat data (top listed companies) carried by the published edition.
const LIVE_MARKETS = (window.UNITED_AFRICA_BRIEFS && window.UNITED_AFRICA_BRIEFS.markets) || {};
const STORY_LENS_KEY = 'asj:story-lens:v1';
const STORY_READ_KEY = 'asj:story-read:v1';
// The countries the reader follows. Up here because the front page reads it on its first
// paint, before the My Africa code below has run.
const WATCHLIST_KEY = 'asj:watchlist';
const STORY_LENSES = ['general','farmers','investors','diaspora'];
const WHY_STOP = new Set('the and for with from that this these those will would could may might has have had their his her they she our not but over after into more than about who which what when are was were been its also can said says'.split(' '));
const WHY_RESTATE_SHARE = 0.6;
const WHY_RESTATE_LEAD_SHARE = 0.7;
const STORY_LENS_LABELS = { general:'Top', farmers:'Farmer', investors:'Investor', diaspora:'Diaspora' };
const STORY_LENS_TOPIC_SCORES = {
  farmers: { Politics:48, Security:40, Business:62, Sport:24, Tech:52, Climate:88, Agriculture:96, Culture:30, Health:58, Education:54, News:44 },
  investors: { Politics:72, Security:50, Business:96, Sport:35, Tech:88, Climate:62, Agriculture:68, Culture:38, Health:54, Education:58, News:48 },
  diaspora: { Politics:78, Security:70, Business:72, Sport:68, Tech:58, Climate:52, Agriculture:48, Culture:88, Health:66, Education:74, News:56 }
};

function normalizeStoryLens(value) {
  const lens = String(value || '').toLowerCase();
  return STORY_LENSES.includes(lens) ? lens : 'general';
}

function readStoryLens() {
  try { return normalizeStoryLens(localStorage.getItem(STORY_LENS_KEY)); }
  catch { return 'general'; }
}

let activeStoryLens = readStoryLens();
document.body.dataset.storyLens = activeStoryLens;

function readStoryHistory() {
  try {
    const value = JSON.parse(localStorage.getItem(STORY_READ_KEY) || '{}');
    return value && typeof value === 'object' && !Array.isArray(value) ? value : {};
  } catch { return {}; }
}

let storyReadHistory = readStoryHistory();

function isStoryReadKey(key) {
  return !!storyReadHistory[String(key || '')];
}

// A tap first draws what the reader asked for; what is out of sight comes right after
// (28 Dec 2026). On readers' own phones one tap in eight took over a fifth of a second to
// answer: a country built its Signals before its news showed, a story counted what was
// unread before its first line did.
function afterPaint(job) {
  let done = false;
  const go = () => { if (!done) { done = true; job(); } };
  requestAnimationFrame(() => setTimeout(go));
  setTimeout(go, 250);   // a tab in the background draws no frames
}

function markStoryReadKey(key) {
  const id = String(key || '');
  if (!id) return;
  storyReadHistory[id] = new Date().toISOString();
  afterPaint(() => {
    const recent = Object.entries(storyReadHistory)
      .sort((a, b) => String(b[1]).localeCompare(String(a[1])))
      .slice(0, 500);
    storyReadHistory = Object.fromEntries(recent);
    try { localStorage.setItem(STORY_READ_KEY, JSON.stringify(storyReadHistory)); } catch {}
    // The landing front page dims stories you have already read, so it needs to know.
    try { window.dispatchEvent(new CustomEvent('asj:story-read', { detail: { key: id } })); } catch {}
  });
}

function storyLensData(story, lens = activeStoryLens) {
  const mode = normalizeStoryLens(lens);
  if (mode === 'general') return { score:100, why:briefWhy(story), explicit:true };
  const raw = story?.lenses?.[mode];
  // lensScores is the index's copy of the score without the why text, so the wire can
  // rank by a reader's lens the moment they pick one - before the deferred half has
  // arrived. Falling through to the topic table instead would rank the paper one way
  // for a second and then reorder it under the reader.
  const parsed = Number(raw?.score ?? story?.lensScores?.[mode]);
  const fallback = STORY_LENS_TOPIC_SCORES[mode]?.[story?.topic || 'News'] ?? 50;
  const score = Number.isFinite(parsed) ? Math.round(Math.max(0, Math.min(100, parsed))) : fallback;
  const lensWhy = String(raw?.why || '').trim();
  const why = whyShown(lensWhy, story) ? lensWhy : briefWhy(story);
  return { score, why, explicit:!!raw };
}

function storyFreshnessScore(story) {
  const published = Date.parse(story?.published || '');
  if (!Number.isFinite(published)) return 55;
  const ageHours = Math.max(0, (Date.now() - published) / 3600000);
  if (ageHours <= 18) return 100;
  if (ageHours <= 36) return 82;
  if (ageHours <= 60) return 64;
  if (ageHours <= 96) return 42;
  return 20;
}

function storyLensRank(story, lens = activeStoryLens, sourceIndex = 0) {
  const rawEditorial = Number(story?.selectionScore ?? story?.editorialScore);
  // A scored story lands on 4x its desk score; the 28 August edition ran from 3 to 90.2
  // with a median of 45. The fallback for an unscored story used to be 92 - rank*10,
  // which put it ABOVE every scored story in the paper: three hand-written Western
  // Sahara briefs from 21 August, carrying no score at all, took the lead slot and the
  // highlights grid off a full desk of same-day reporting.
  //
  // No score is not evidence of a good story, it is absence of evidence, so the honest
  // prior is the middle of the pack. Ranking within the country is preserved.
  const editorial = Number.isFinite(rawEditorial) && rawEditorial > 0
    ? Math.max(0, Math.min(100, rawEditorial * 4))
    : Math.max(20, 45 - sourceIndex * 6);
  const mode = normalizeStoryLens(lens);
  // The desk's front-page editor reads every country's top two side by side and orders
  // the continent's front page (write-briefs.ps1 Invoke-FrontRanking). For general
  // readers those stories lead, in that order, on the edition day they were picked;
  // above any score (scores top out at 100). Lenses keep their own ranking.
  if (mode === 'general') {
    const front = Number(story?.frontRank);
    if (front > 0 && story.frontRankOn && story.frontRankOn === latestBriefDate()) return 200 - front;
    return editorial;
  }
  return editorial * 0.60 + storyLensData(story, mode).score * 0.30 + storyFreshnessScore(story) * 0.10;
}

function rankStoryEntries(stories, lens = activeStoryLens) {
  const mode = normalizeStoryLens(lens);
  const entries = (stories || []).map((story, sourceIndex) => ({
    story,
    sourceIndex,
    lensRank:storyLensRank(story, mode, sourceIndex)
  }));
  if (mode === 'general') return entries;
  return entries.sort((a, b) => b.lensRank - a.lensRank || a.sourceIndex - b.sourceIndex);
}

function updateStoryLensControls() {
  // The lens is chosen in one place only: the Wire's "Reading for" select. Country pages
  // used to carry their own Top / Farmers / Investors / Diaspora buttons; they read in
  // the desk's own order now.
  const lensSelect = document.getElementById('wire-lens-select');
  if (lensSelect && lensSelect.value !== activeStoryLens) lensSelect.value = activeStoryLens;
}

function persistStoryLens(lens) {
  try { localStorage.setItem(STORY_LENS_KEY, lens); } catch {}
}

function setStoryLens(lens, options = {}) {
  activeStoryLens = normalizeStoryLens(lens);
  document.body.dataset.storyLens = activeStoryLens;
  persistStoryLens(activeStoryLens);
  updateStoryLensControls();
  if (options.syncSignals !== false && activeStoryLens !== 'general' && audienceSelect) {
    audienceSelect.value = activeStoryLens;
    updateAudienceMeta();
    if (activeCountryMap) renderAudienceKpis(activeCountryMap.countryId, COUNTRY_INFO[activeCountryMap.countryId]);
  }
  if (activeCountryMap) renderNewsPanel(activeCountryMap.countryId, activeStoryFeed);
  renderYourDesk();
  window.dispatchEvent(new CustomEvent('asj:lenschange', { detail:{ lens:activeStoryLens } }));
}
const COUNTRY_CURRENCY = {
  dz:'DZD',so:'SOS',zw:'ZWG',zm:'ZMW',za:'ZAR',ug:'UGX',tz:'TZS',tn:'TND',tg:'XOF',td:'XAF',
  sz:'SZL',sl:'SLE',sn:'XOF',ss:'SSP',sd:'SDG',eh:'MAD',rw:'RWF',ng:'NGN',ne:'XOF',na:'NAD',
  mw:'MWK',mr:'MRU',mz:'MZN',ml:'XOF',mg:'MGA',ma:'MAD',ls:'LSL',ly:'LYD',lr:'LRD',ke:'KES',
  gq:'XAF',gw:'XOF',gm:'GMD',gn:'GNF',gh:'GHS',ga:'XAF',et:'ETB',er:'ERN',eg:'EGP',dj:'DJF',
  cg:'XAF',cd:'CDF',cm:'XAF',ci:'XOF',cf:'XAF',bw:'BWP',bf:'XOF',bj:'XOF',bi:'BIF',ao:'AOA',
  cv:'CVE',st:'STN',km:'KMF',mu:'MUR',sc:'SCR'
};

// Primary capital-market venues. Regional exchanges are assigned to every member
// country; an absent entry is rendered as unverified instead of borrowing a venue.
const MARKET_DIRECTORY = {
  dz:{exchange:'SGBV',name:'Algiers Stock Exchange',scope:'Domestic',url:'https://www.sgbv.dz/'},
  so:{exchange:'NSES',name:'National Securities Exchange of Somalia',scope:'Developing',url:'https://www.nses.so/'},
  zw:{exchange:'ZSE',name:'Zimbabwe Stock Exchange',scope:'Domestic',url:'https://www.zse.co.zw/'},
  zm:{exchange:'LuSE',name:'Lusaka Securities Exchange',scope:'Domestic',url:'https://www.luse.co.zm/'},
  za:{exchange:'JSE',name:'Johannesburg Stock Exchange',scope:'Domestic',url:'https://www.jse.co.za/'},
  ug:{exchange:'USE',name:'Uganda Securities Exchange',scope:'Domestic',url:'https://www.use.or.ug/'},
  tz:{exchange:'DSE',name:'Dar es Salaam Stock Exchange',scope:'Domestic',url:'https://www.dse.co.tz/'},
  tn:{exchange:'BVMT',name:'Bourse de Tunis',scope:'Domestic',url:'https://www.bvmt.com.tn/'},
  tg:{exchange:'BRVM',name:'Regional Securities Exchange',scope:'Regional',url:'https://www.brvm.org/'},
  td:{exchange:'BVMAC',name:'Central African Stock Exchange',scope:'Regional',url:'https://www.bvm-ac.org/'},
  sz:{exchange:'ESE',name:'Eswatini Stock Exchange',scope:'Domestic',url:'https://www.ese.co.sz/'},
  sl:{exchange:'SLSE',name:'Sierra Leone Stock Exchange',scope:'Limited',url:'https://slssec.com/'},
  sn:{exchange:'BRVM',name:'Regional Securities Exchange',scope:'Regional',url:'https://www.brvm.org/'},
  sd:{exchange:'KSE',name:'Khartoum Stock Exchange',scope:'Disrupted',url:''},
  rw:{exchange:'RSE',name:'Rwanda Stock Exchange',scope:'Domestic',url:'https://www.rse.rw/'},
  ng:{exchange:'NGX',name:'Nigerian Exchange',scope:'Domestic',url:'https://ngxgroup.com/'},
  ne:{exchange:'BRVM',name:'Regional Securities Exchange',scope:'Regional',url:'https://www.brvm.org/'},
  na:{exchange:'NSX',name:'Namibian Stock Exchange',scope:'Domestic',url:'https://nsx.com.na/'},
  mw:{exchange:'MSE',name:'Malawi Stock Exchange',scope:'Domestic',url:'https://mse.co.mw/'},
  mz:{exchange:'BVM',name:'Mozambique Stock Exchange',scope:'Domestic',url:'https://www.bvm.co.mz/'},
  ml:{exchange:'BRVM',name:'Regional Securities Exchange',scope:'Regional',url:'https://www.brvm.org/'},
  ma:{exchange:'CSE',name:'Casablanca Stock Exchange',scope:'Domestic',url:'https://www.casablanca-bourse.com/'},
  ls:{exchange:'MSM',name:'Maseru Securities Market',scope:'Domestic',url:'https://www.centralbank.org.ls/'},
  ly:{exchange:'LSM',name:'Libyan Stock Market',scope:'Reopened',url:'https://www.lsm.gov.ly/'},
  ke:{exchange:'NSE',name:'Nairobi Securities Exchange',scope:'Domestic',url:'https://www.nse.co.ke/'},
  gq:{exchange:'BVMAC',name:'Central African Stock Exchange',scope:'Regional',url:'https://www.bvm-ac.org/'},
  gw:{exchange:'BRVM',name:'Regional Securities Exchange',scope:'Regional',url:'https://www.brvm.org/'},
  gh:{exchange:'GSE',name:'Ghana Stock Exchange',scope:'Domestic',url:'https://gse.com.gh/'},
  ga:{exchange:'BVMAC',name:'Central African Stock Exchange',scope:'Regional',url:'https://www.bvm-ac.org/'},
  et:{exchange:'ESX',name:'Ethiopian Securities Exchange',scope:'Developing',url:'https://esx.et/'},
  eg:{exchange:'EGX',name:'Egyptian Exchange',scope:'Domestic',url:'https://www.egx.com.eg/'},
  cg:{exchange:'BVMAC',name:'Central African Stock Exchange',scope:'Regional',url:'https://www.bvm-ac.org/'},
  cm:{exchange:'BVMAC',name:'Central African Stock Exchange',scope:'Regional',url:'https://www.bvm-ac.org/'},
  ci:{exchange:'BRVM',name:'Regional Securities Exchange',scope:'Regional',url:'https://www.brvm.org/'},
  cf:{exchange:'BVMAC',name:'Central African Stock Exchange',scope:'Regional',url:'https://www.bvm-ac.org/'},
  bw:{exchange:'BSE',name:'Botswana Stock Exchange',scope:'Domestic',url:'https://www.bse.co.bw/'},
  bf:{exchange:'BRVM',name:'Regional Securities Exchange',scope:'Regional',url:'https://www.brvm.org/'},
  bj:{exchange:'BRVM',name:'Regional Securities Exchange',scope:'Regional',url:'https://www.brvm.org/'},
  ao:{exchange:'BODIVA',name:'Angola Debt and Securities Exchange',scope:'Developing',url:'https://www.bodiva.ao/'},
  cv:{exchange:'BVC',name:'Cabo Verde Stock Exchange',scope:'Domestic',url:'https://bvc.cv/'},
  mu:{exchange:'SEM',name:'Stock Exchange of Mauritius',scope:'Domestic',url:'https://www.stockexchangeofmauritius.com/'},
  sc:{exchange:'MERJ',name:'MERJ Exchange',scope:'Domestic',url:'https://merj.exchange/'}
};

// Verified issuer destinations. Unmapped companies fall back to the country's
// official exchange rather than an ambiguous ticker search.
const ISSUER_DIRECTORY = {
  ke: {
    SCOM:{name:'Safaricom',url:'https://www.safaricom.co.ke/investor-relations',label:'Investor relations'},
    EQTY:{name:'Equity Group Holdings',url:'https://equitygroupholdings.com/investor-relations/',label:'Investor relations'},
    KCB:{name:'KCB Group',url:'https://kcbgroup.com/investor-relations/',label:'Investor relations'},
    EABL:{name:'East African Breweries',url:'https://www.eabl.com/investors',label:'Investor relations'},
    COOP:{name:'Co-operative Bank of Kenya',url:'https://www.co-opbank.co.ke/investor-relations/',label:'Investor relations'},
    ABSA:{name:'Absa Bank Kenya',url:'https://www.absabank.co.ke/',label:'Official company site'},
    SBIC:{name:'Stanbic Holdings',url:'https://www.stanbicbank.co.ke/',label:'Official company site'},
    BAT:{name:'BAT Kenya',url:'https://www.batkenya.com/',label:'Official company site'}
  }
};

// Main listings for each exchange, tickers only. These carried made-up "cap" and "change"
// numbers; nothing showed them, and nothing should.
const MARKETS_SEED = {
  ng: { exchange:'NGX', name:'Nigerian Exchange', companies:[
    {t:'AIRTELAFRI'},{t:'DANGCEM'},{t:'BUACEMENT'},
    {t:'MTNN'},{t:'SEPLAT'},{t:'GTCO'},
    {t:'ZENITHBANK'},{t:'UBA'},{t:'NESTLE'},{t:'NB'} ] },
  za: { exchange:'JSE', name:'Johannesburg', companies:[
    {t:'NPN'},{t:'CFR'},{t:'AGL'},{t:'FSR'},
    {t:'SBK'},{t:'CPI'},{t:'MTN'},{t:'VOD'},
    {t:'SOL'},{t:'BTI'} ] },
  ke: { exchange:'NSE', name:'Nairobi', companies:[
    {t:'SCOM'},{t:'EQTY'},{t:'KCB'},{t:'EABL'},
    {t:'COOP'},{t:'ABSA'},{t:'SBIC'},{t:'BAT'} ] },
  eg: { exchange:'EGX', name:'Egyptian Exchange', companies:[
    {t:'COMI'},{t:'TMGH'},{t:'SWDY'},{t:'HRHO'},
    {t:'ETEL'},{t:'EFIH'},{t:'FWRY'},{t:'ABUK'} ] },
  ma: { exchange:'CSE', name:'Casablanca', companies:[
    {t:'IAM'},{t:'ATW'},{t:'BCP'},{t:'LHM'},
    {t:'BOA'},{t:'MSA'},{t:'CMA'},{t:'GAZ'} ] },
  gh: { exchange:'GSE', name:'Ghana', companies:[
    {t:'MTNGH'},{t:'SCB'},{t:'GCB'},{t:'EGH'},
    {t:'TOTAL'},{t:'GOIL'},{t:'CAL'} ] },
  tn: { exchange:'BVMT', name:'Tunis', companies:[
    {t:'SFBT'},{t:'BIAT'},{t:'POULINA'},{t:'ATB'},
    {t:'BT'},{t:'TELNET'} ] },
  mu: { exchange:'SEM', name:'Mauritius', companies:[
    {t:'MCBG'},{t:'SBMH'},{t:'IBL'},{t:'ENL'},
    {t:'CIEL'},{t:'ALTEO'} ] },
  ci: { exchange:'BRVM', name:'Abidjan · regional', companies:[
    {t:'SNTS'},{t:'ETIT'},{t:'ORAC'},{t:'SGBC'},
    {t:'SLBC'},{t:'BOAB'},{t:'NTLC'},{t:'PALC'} ] },
  tz: { exchange:'DSE', name:'Dar es Salaam', companies:[
    {t:'TBL'},{t:'NMB'},{t:'CRDB'},{t:'VODA'},
    {t:'TPCC'},{t:'TCC'},{t:'SWIS'} ] },
  ug: { exchange:'USE', name:'Uganda', companies:[
    {t:'MTNU'},{t:'SBU'},{t:'UMEME'},{t:'DFCU'},
    {t:'BATU'},{t:'EBL'} ] },
  zw: { exchange:'ZSE', name:'Zimbabwe', companies:[
    {t:'DLTA'},{t:'ECO'},{t:'INN'},{t:'OMU'},
    {t:'SEED'},{t:'CBZ'},{t:'NMBZ'} ] },
  bw: { exchange:'BSE', name:'Botswana', companies:[
    {t:'FNBB'},{t:'LETSHEGO'},{t:'BIHL'},{t:'ABSA'},
    {t:'SCBB'},{t:'SEFA'} ] },
  zm: { exchange:'LuSE', name:'Lusaka', companies:[
    {t:'ZCCM'},{t:'ZANACO'},{t:'CEC'},{t:'ZSUG'},
    {t:'LAFA'},{t:'REIZ'} ] },
  rw: { exchange:'RSE', name:'Rwanda', companies:[
    {t:'BOK'},{t:'BRALIRWA'},{t:'IMR'},{t:'CTL'},
    {t:'RHB'} ] },
  na: { exchange:'NSX', name:'Namibia', companies:[
    {t:'CAP'},{t:'FNB'},{t:'NBS'},{t:'ORY'},
    {t:'LHN'},{t:'NHL'} ] }
};
// Listings are refreshed on the owner's PC after the desk has run, so the copy inside
// briefs.js can be days behind data/markets.json (23 October against 28 October on the
// 28th). The investor panel fetches the file itself and keeps whichever copy is newer.
const MARKETS_FILE = { data: null, loading: null };
function loadMarketsFile() {
  if (MARKETS_FILE.data || MARKETS_FILE.loading) return MARKETS_FILE.loading;
  MARKETS_FILE.loading = fetch('data/markets.json?h=' + Math.floor(Date.now() / 3600000))
    .then(r => r.ok ? r.json() : {})
    .catch(() => ({}))
    .then(j => { MARKETS_FILE.data = j && typeof j === 'object' ? j : {}; return MARKETS_FILE.data; });
  return MARKETS_FILE.loading;
}
// A day's move this large is a listing error, not news: Nairobi caps a day at 10%, and
// on 28 October AFX had Olympia Capital up 188.9%.
const MARKET_MOVE_CEILING = 50;

function marketsForCountry(id){
  const embedded = LIVE_MARKETS[id];
  const fetched = MARKETS_FILE.data?.[id];
  const live = String(fetched?.asOf || '') > String(embedded?.asOf || '') ? fetched : embedded;
  // Judge market data by ITS OWN asOf, not by when the stories were written. These were
  // the same test, and because stories refresh daily it was always true - so prices from
  // November 2025 were labelled isLive. That is the one thing a markets panel must not do.
  // Five days covers a weekend plus a public holiday; beyond that the panel falls back to
  // the seed and says plainly that it is not live.
  const asOfAt = Date.parse((live && live.asOf) || "");
  const fresh = Number.isFinite(asOfAt) && (Date.now() - asOfAt) < 5 * 24 * 60 * 60 * 1000;
  if (fresh && live && Array.isArray(live.companies) && live.companies.length) {
    return { ...live, isLive:true, asOf:live.asOf };
  }
  // Stale real data still beats nothing. Algeria has AFX rows from June and no seed
  // entry, so rejecting stale prices outright left its panel empty. Show what was
  // actually fetched, flagged not-live and carrying its own asOf, and let the reader
  // judge. Only fall through to the seed when there is no fetched data at all.
  if (live && Array.isArray(live.companies) && live.companies.length) {
    return { ...live, isLive:false, asOf:live.asOf || null };
  }
  const seed = MARKETS_SEED[id];
  return seed ? { ...seed, isLive:false, asOf:null } : null;
}
function marketProfileForCountry(id){
  const profile = MARKET_DIRECTORY[id] || null;
  const market = marketsForCountry(id);
  if (!profile) return { exchange:null, name:'No domestic securities exchange verified', scope:'Unverified', url:'', market };
  return { ...profile, market };
}
function issuerForCountry(countryId, ticker){
  return ISSUER_DIRECTORY[countryId]?.[String(ticker || '').toUpperCase()] || null;
}
function formatFxRate(rate) {
  if (!Number.isFinite(rate)) return 'Unavailable';
  if (rate >= 1000) return Math.round(rate).toLocaleString('en-US');
  if (rate >= 10) return rate.toFixed(2);
  return rate.toFixed(3);
}

function formatFxDate(value) {
  const date = new Date(value || '');
  if (!Number.isFinite(date.getTime())) return '';
  return new Intl.DateTimeFormat('en-GB', {
    month:'short', day:'numeric', year:'numeric', timeZone:'UTC'
  }).format(date);
}

// A date in the reader's language: the language file's month names and order.
function langDate(date) {
  return String(LANG.dateFormat || '{d} {m} {y}')
    .replace('{d}', date.getUTCDate())
    .replace('{m}', (LANG.months || [])[date.getUTCMonth()] || '')
    .replace('{y}', date.getUTCFullYear());
}

function formatShortDate(value) {
  const date = new Date(value || '');
  if (!Number.isFinite(date.getTime())) return '';
  if (LANG && Array.isArray(LANG.months) && LANG.months.length === 12) return langDate(date);
  return new Intl.DateTimeFormat('en-GB', {
    month:'short', day:'numeric', year:'numeric', timeZone:'UTC'
  }).format(date);
}

// Worked out once: the dates come with the page. Opening one story asked 418 times.
let editionDay = '';
function latestBriefDate() {
  if (editionDay) return editionDay;
  const dates = Object.values(AI_BRIEFS_DATES || {})
    .concat(AI_BRIEFS_AT || [])
    .map(value => String(value || '').slice(0, 10))
    .filter(Boolean)
    .sort();
  editionDay = dates[dates.length - 1] || '';
  return editionDay;
}

function isStaleDate(value, days = 3) {
  const date = new Date(String(value || '').slice(0, 10) + 'T00:00:00Z');
  if (!Number.isFinite(date.getTime())) return false;
  return (Date.now() - date.getTime()) > days * 86400000;
}

// Dated more than `days` days before the edition on the page. This was measured from the
// clock: at 01:00 UTC on 29 October the 28 October lead, a 27 October strike that killed
// 102 people, was "over two days old" and a bail hearing led the paper instead.
function isBeforeEdition(value, days = 1) {
  const date = Date.parse(String(value || '').slice(0, 10) + 'T00:00:00Z');
  const edition = Date.parse(latestBriefDate() + 'T00:00:00Z');
  if (!Number.isFinite(date) || !Number.isFinite(edition)) return isStaleDate(value, 2);
  return edition - date > days * 86400000;
}

// "News" is the desk's catch-all topic, not a section; a kicker that says "News" over a
// news story says nothing, so it is left off.
function shownTopic(topic) {
  return topic && topic !== 'News' ? topic : '';
}
function topicKicker(topic) {
  const shown = shownTopic(topic);
  return shown ? '<span class="dot"></span><span class="wire-item-topic">' + escapeHtml(shown) + '</span>' : '';
}

const COUNTRIES = APP_DATA.countries || [];
const COUNTRY_DETAIL = APP_DATA.countryDetail || {};
const COUNTRY_GIS = APP_DATA.countryGis || {};
const WORLD_BANK_ECONOMY = APP_DATA.worldBankEconomy || {};

// pop: mid-2025 estimate, gr: annual growth rate (fraction), cc: ISO 3166-1 alpha-2
const INVESTOR_INFO = {
  ng: { gdp: '$377B', gdp_growth: 3.4, currency: 'NGN', sectors: ['Oil & Gas', 'Fintech', 'Agriculture', 'Telecoms'], risk: 'med', climate: 131, access: 'Open' },
  za: { gdp: '$480B', gdp_growth: 1.5, currency: 'ZAR', sectors: ['Mining', 'Finance', 'Manufacturing', 'Tourism'], risk: 'med', climate: 84, access: 'Open' },
  ke: { gdp: '$147B', gdp_growth: 5.0, currency: 'KES', sectors: ['Tech', 'Agriculture', 'Tourism', 'Logistics'], risk: 'low', climate: 56, access: 'Open' },
  eg: { gdp: '$430B', gdp_growth: 4.0, currency: 'EGP', sectors: ['Energy', 'Tourism', 'Construction', 'ICT'], risk: 'med', climate: 114, access: 'Open' },
  et: { gdp: '$122B', gdp_growth: 7.5, currency: 'ETB', sectors: ['Manufacturing', 'Agriculture', 'Textiles', 'Energy'], risk: 'high', climate: 159, access: 'Restricted' },
  ma: { gdp: '$194B', gdp_growth: 3.8, currency: 'MAD', sectors: ['Automotive', 'Tourism', 'Renewables', 'Aerospace'], risk: 'low', climate: 53, access: 'Open' },
  gh: { gdp: '$118B', gdp_growth: 5.0, currency: 'GHS', sectors: ['Cocoa', 'Gold', 'Oil', 'Fintech'], risk: 'med', climate: 118, access: 'Open' },
  ci: { gdp: '$112B', gdp_growth: 6.3, currency: 'XOF', sectors: ['Cocoa', 'Cashew', 'Energy', 'Banking'], risk: 'med', climate: 110, access: 'Open' },
  tz: { gdp: '$95B', gdp_growth: 6.0, currency: 'TZS', sectors: ['Mining', 'Tourism', 'Agriculture', 'Energy'], risk: 'med', climate: 141, access: 'Open' },
  rw: { gdp: '$16B', gdp_growth: 8.5, currency: 'RWF', sectors: ['Services', 'Tourism', 'ICT', 'Construction'], risk: 'low', climate: 38, access: 'Open' },
  sn: { gdp: '$40B', gdp_growth: 8.0, currency: 'XOF', sectors: ['Energy', 'Mining', 'Fisheries', 'Agriculture'], risk: 'low', climate: 123, access: 'Open' },
  dz: { gdp: '$317B', gdp_growth: 3.5, currency: 'DZD', sectors: ['Energy', 'Construction', 'Agriculture', 'Telecoms'], risk: 'med', climate: 143, access: 'Restricted' },
  ao: { gdp: '$152B', gdp_growth: 3.0, currency: 'AOA', sectors: ['Oil & Gas', 'Construction', 'Agriculture', 'Logistics'], risk: 'high', climate: 162, access: 'Open' },
  ug: { gdp: '$73B', gdp_growth: 6.0, currency: 'UGX', sectors: ['Agriculture', 'Oil & Gas', 'Tourism', 'ICT'], risk: 'med', climate: 142, access: 'Open' },
  tn: { gdp: '$61B', gdp_growth: 1.6, currency: 'TND', sectors: ['Automotive', 'Tourism', 'Manufacturing', 'ICT'], risk: 'med', climate: 103, access: 'Open' },
  cm: { gdp: '$65B', gdp_growth: 4.0, currency: 'XAF', sectors: ['Oil & Gas', 'Agriculture', 'Timber', 'Telecoms'], risk: 'high', climate: 154, access: 'Open' },
  zm: { gdp: '$41B', gdp_growth: 6.0, currency: 'ZMW', sectors: ['Copper Mining', 'Agriculture', 'Tourism', 'Energy'], risk: 'med', climate: 147, access: 'Open' },
  mz: { gdp: '$23B', gdp_growth: 3.0, currency: 'MZN', sectors: ['LNG', 'Mining', 'Agriculture', 'Ports'], risk: 'high', climate: 168, access: 'Open' },
  bw: { gdp: '$21B', gdp_growth: 3.0, currency: 'BWP', sectors: ['Diamonds', 'Tourism', 'Finance', 'Beef'], risk: 'low', climate: 89, access: 'Open' },
  mu: { gdp: '$16B', gdp_growth: 5.0, currency: 'MUR', sectors: ['Tourism', 'Finance', 'Ports', 'ICT'], risk: 'low', climate: 72, access: 'Open' },
  sc: { gdp: '$2.3B', gdp_growth: 4.0, currency: 'SCR', sectors: ['Tourism', 'Fisheries', 'Finance', 'Ports'], risk: 'low', climate: 58, access: 'Open' },
  cv: { gdp: '$3B', gdp_growth: 5.0, currency: 'CVE', sectors: ['Tourism', 'Ports', 'Renewables', 'Fisheries'], risk: 'med', climate: 91, access: 'Open' },
  cd: { gdp: '$123B', gdp_growth: 5.5, currency: 'CDF', sectors: ['Copper', 'Cobalt', 'Mining', 'Agriculture'], risk: 'high', climate: 180, access: 'Open' },
  zw: { gdp: '$57B', gdp_growth: 3.0, currency: 'ZWG', sectors: ['Mining', 'Agriculture', 'Tobacco', 'Tourism'], risk: 'high', climate: 150, access: 'Restricted' },
  ly: { gdp: '$52B', gdp_growth: 8.0, currency: 'LYD', sectors: ['Oil & Gas', 'Construction', 'Energy', 'Logistics'], risk: 'high', climate: 170, access: 'Restricted' },
  sd: { gdp: '$45B', gdp_growth: -5.0, currency: 'SDG', sectors: ['Agriculture', 'Gold', 'Livestock', 'Oil'], risk: 'high', climate: 176, access: 'Restricted' },
  ss: {
    gdp:'$12B', gdpYear:2015, gdp_growth:-10.8, growthYear:2015,
    currency:'SSP', sectors:['Oil & Gas','Agriculture','Infrastructure','Telecoms'],
    risk:'high', climate:175, access:'Selective', estimated:false, source:'World Bank',
    gdpSeries:[
      {year:2011,value:14.907},{year:2012,value:11.931},{year:2013,value:18.426},
      {year:2014,value:13.962},{year:2015,value:11.998}
    ]
  }
};

// The Atlas frame for countries whose remote islands would shrink the inhabited land to a
// speck: Seychelles' outer islands put Mahe at 3% of the frame's width, Annobon left
// Equatorial Guinea at a third. Used by every view (embedded, phone, fullscreen); what the
// crop leaves out is shown in a locator inset (drawAtlasLocator). The name is kept:
// scripts/build-country-relief.ps1 reads this block to cut the -focus relief images.
const ISLAND_FULLSCREEN_BOUNDS = {
  mu: { minX: 57.28, maxX: 57.88, minY: 19.92, maxY: 20.58 },
  sc: { minX: 55.34, maxX: 55.56, minY: 4.54, maxY: 4.82 },
  cv: { minX: -25.42, maxX: -22.52, minY: -17.45, maxY: -14.72 },
  km: { minX: 43.12, maxX: 44.58, minY: 11.18, maxY: 12.45 },
  st: { minX: 6.40, maxX: 7.58, minY: -1.78, maxY: 0.12 },
  gq: { minX: 8.30, maxX: 11.45, minY: -3.85, maxY: -0.70 }
};

const COUNTRY_INFO = {
  dz: { name: 'Algeria',                  region: 'North Africa',    capital: 'Algiers',        pop: 46800000,  gr: 0.015, cc: 'dz' },
  so: { name: 'Somalia',                  region: 'East Africa',     capital: 'Mogadishu',      pop: 18100000,  gr: 0.029, cc: 'so' },
  zw: { name: 'Zimbabwe',                 region: 'Southern Africa', capital: 'Harare',         pop: 16600000,  gr: 0.019, cc: 'zw' },
  zm: { name: 'Zambia',                   region: 'Southern Africa', capital: 'Lusaka',         pop: 20900000,  gr: 0.027, cc: 'zm' },
  za: { name: 'South Africa',             region: 'Southern Africa', capital: 'Pretoria',       pop: 62000000,  gr: 0.008, cc: 'za' },
  ug: { name: 'Uganda',                   region: 'East Africa',     capital: 'Kampala',        pop: 49600000,  gr: 0.030, cc: 'ug' },
  tz: { name: 'Tanzania',                 region: 'East Africa',     capital: 'Dodoma',         pop: 67400000,  gr: 0.029, cc: 'tz' },
  tn: { name: 'Tunisia',                  region: 'North Africa',    capital: 'Tunis',          pop: 12500000,  gr: 0.008, cc: 'tn' },
  tg: { name: 'Togo',                     region: 'West Africa',     capital: 'Lomé',           pop: 9300000,   gr: 0.023, cc: 'tg' },
  td: { name: 'Chad',                     region: 'Central Africa',  capital: "N'Djamena",      pop: 18500000,  gr: 0.030, cc: 'td' },
  sz: { name: 'Eswatini',                 region: 'Southern Africa', capital: 'Mbabane',        pop: 1200000,   gr: 0.008, cc: 'sz' },
  sl: { name: 'Sierra Leone',             region: 'West Africa',     capital: 'Freetown',       pop: 8800000,   gr: 0.020, cc: 'sl' },
  sn: { name: 'Senegal',                  region: 'West Africa',     capital: 'Dakar',          pop: 18400000,  gr: 0.025, cc: 'sn' },
  ss: { name: 'South Sudan',              region: 'East Africa',     capital: 'Juba',           pop: 11500000,  gr: 0.009, cc: 'ss' },
  sd: { name: 'Sudan',                    region: 'North Africa',    capital: 'Khartoum',       pop: 48100000,  gr: 0.025, cc: 'sd' },
  eh: { name: 'Western Sahara',           region: 'North Africa',    capital: 'Laayoune',       pop: 620000,    gr: 0.025, cc: 'eh' },
  rw: { name: 'Rwanda',                   region: 'East Africa',     capital: 'Kigali',         pop: 14300000,  gr: 0.023, cc: 'rw' },
  ng: { name: 'Nigeria',                  region: 'West Africa',     capital: 'Abuja',          pop: 230000000, gr: 0.024, cc: 'ng' },
  ne: { name: 'Niger',                    region: 'West Africa',     capital: 'Niamey',         pop: 27200000,  gr: 0.037, cc: 'ne' },
  na: { name: 'Namibia',                  region: 'Southern Africa', capital: 'Windhoek',       pop: 2700000,   gr: 0.014, cc: 'na' },
  mw: { name: 'Malawi',                   region: 'East Africa',     capital: 'Lilongwe',       pop: 21500000,  gr: 0.026, cc: 'mw' },
  mr: { name: 'Mauritania',               region: 'West Africa',     capital: 'Nouakchott',     pop: 4900000,   gr: 0.026, cc: 'mr' },
  mz: { name: 'Mozambique',               region: 'East Africa',     capital: 'Maputo',         pop: 34000000,  gr: 0.027, cc: 'mz' },
  ml: { name: 'Mali',                     region: 'West Africa',     capital: 'Bamako',         pop: 23300000,  gr: 0.030, cc: 'ml' },
  mg: { name: 'Madagascar',               region: 'East Africa',     capital: 'Antananarivo',   pop: 30300000,  gr: 0.024, cc: 'mg' },
  ma: { name: 'Morocco',                  region: 'North Africa',    capital: 'Rabat',          pop: 37800000,  gr: 0.010, cc: 'ma' },
  ls: { name: 'Lesotho',                  region: 'Southern Africa', capital: 'Maseru',         pop: 2300000,   gr: 0.007, cc: 'ls' },
  ly: { name: 'Libya',                    region: 'North Africa',    capital: 'Tripoli',        pop: 7100000,   gr: 0.010, cc: 'ly' },
  lr: { name: 'Liberia',                  region: 'West Africa',     capital: 'Monrovia',       pop: 5500000,   gr: 0.023, cc: 'lr' },
  ke: { name: 'Kenya',                    region: 'East Africa',     capital: 'Nairobi',        pop: 56600000,  gr: 0.019, cc: 'ke' },
  gq: { name: 'Equatorial Guinea',        region: 'Central Africa',  capital: 'Malabo',         pop: 1700000,   gr: 0.032, cc: 'gq' },
  gw: { name: 'Guinea-Bissau',            region: 'West Africa',     capital: 'Bissau',         pop: 2200000,   gr: 0.024, cc: 'gw' },
  gm: { name: 'Gambia',                   region: 'West Africa',     capital: 'Banjul',         pop: 2800000,   gr: 0.025, cc: 'gm' },
  gn: { name: 'Guinea',                   region: 'West Africa',     capital: 'Conakry',        pop: 14600000,  gr: 0.024, cc: 'gn' },
  gh: { name: 'Ghana',                    region: 'West Africa',     capital: 'Accra',          pop: 34100000,  gr: 0.019, cc: 'gh' },
  ga: { name: 'Gabon',                    region: 'Central Africa',  capital: 'Libreville',     pop: 2500000,   gr: 0.023, cc: 'ga' },
  et: { name: 'Ethiopia',                 region: 'East Africa',     capital: 'Addis Ababa',    pop: 129000000, gr: 0.025, cc: 'et' },
  er: { name: 'Eritrea',                  region: 'East Africa',     capital: 'Asmara',         pop: 3700000,   gr: 0.011, cc: 'er' },
  eg: { name: 'Egypt',                    region: 'North Africa',    capital: 'Cairo',          pop: 106000000, gr: 0.016, cc: 'eg' },
  cv: { name: 'Cabo Verde',               region: 'West Africa',     capital: 'Praia',          pop: 520000,    gr: 0.006, cc: 'cv' },
  dj: { name: 'Djibouti',                 region: 'East Africa',     capital: 'Djibouti City',  pop: 1100000,   gr: 0.013, cc: 'dj' },
  cg: { name: 'Republic of Congo',        region: 'Central Africa',  capital: 'Brazzaville',    pop: 6200000,   gr: 0.024, cc: 'cg' },
  cd: { name: 'DR Congo',                 region: 'Central Africa',  capital: 'Kinshasa',       pop: 105000000, gr: 0.031, cc: 'cd' },
  cm: { name: 'Cameroon',                 region: 'Central Africa',  capital: 'Yaoundé',        pop: 29300000,  gr: 0.025, cc: 'cm' },
  ci: { name: "Côte d'Ivoire",            region: 'West Africa',     capital: 'Yamoussoukro',   pop: 29400000,  gr: 0.024, cc: 'ci' },
  cf: { name: 'Central African Republic', region: 'Central Africa',  capital: 'Bangui',         pop: 5600000,   gr: 0.018, cc: 'cf' },
  bw: { name: 'Botswana',                 region: 'Southern Africa', capital: 'Gaborone',       pop: 2600000,   gr: 0.015, cc: 'bw' },
  bf: { name: 'Burkina Faso',             region: 'West Africa',     capital: 'Ouagadougou',    pop: 23000000,  gr: 0.025, cc: 'bf' },
  bj: { name: 'Benin',                    region: 'West Africa',     capital: 'Porto-Novo',     pop: 13700000,  gr: 0.026, cc: 'bj' },
  bi: { name: 'Burundi',                  region: 'East Africa',     capital: 'Gitega',         pop: 13600000,  gr: 0.027, cc: 'bi' },
  ao: { name: 'Angola',                   region: 'Southern Africa', capital: 'Luanda',         pop: 37000000,  gr: 0.031, cc: 'ao' },
  st: { name: 'São Tomé and Príncipe',    region: 'Central Africa',  capital: 'São Tomé',       pop: 240000,    gr: 0.019, cc: 'st' },
  km: { name: 'Comoros',                  region: 'East Africa',     capital: 'Moroni',         pop: 870000,    gr: 0.018, cc: 'km' },
  mu: { name: 'Mauritius',                region: 'East Africa',     capital: 'Port Louis',     pop: 1260000,   gr: 0.001, cc: 'mu' },
  sc: { name: 'Seychelles',               region: 'East Africa',     capital: 'Victoria',       pop: 120000,    gr: 0.006, cc: 'sc' }
};

// Population is the World Bank's yearly figure (data/app-core.js, refreshed every month by
// update-economy.yml), so nobody keeps these numbers by hand; the ones above stand in where
// it has none (Western Sahara). Each is carried to mid-2025, the day the counter runs from.
// The About page's "more than ... billion" is worked out the same way (about-page.ps1).
for (const [id, info] of Object.entries(COUNTRY_INFO)) {
  const wb = WORLD_BANK_ECONOMY[id];
  if (!(wb?.pop > 0) || !Number.isFinite(wb.popGrowth) || !(wb.popYear > 2018)) continue;
  info.gr = wb.popGrowth / 100;
  info.pop = Math.round(wb.pop / Math.pow(1 + info.gr, wb.popYear - 2025));
}

const drawableCountries = COUNTRIES.map(country => ({
  ...country,
  info: COUNTRY_INFO[country.id]
})).filter(country => country.info);

// One point per country for each landmark ([lon, lat] keyed by country), so a feature
// shared by several countries is marked inside each of them. With a single point, the
// inside-the-outline check kept Lake Victoria only in Uganda, the Nile only in Sudan
// and the Sahara only in Niger, and Kilimanjaro - in Tanzania - was drawn in Kenya.
// Every country has at least one; the self-test checks both rules for all 55.
// Positions checked on 22 Oct 2026: peaks, falls and parks against Wikidata's
// coordinates; lakes inside their mapped water and the country (OpenStreetMap, Natural
// Earth); rivers on a vertex of the river the Atlas draws. Lake Chad's open water is now
// only in Chad and Cameroon, so Niger and Nigeria are marked on the Niger instead.
const LANDMARK_POINTS = [
  { name: 'Lake Victoria', kind: 'water', at: { ke: [34.55, -0.3], ug: [32.9, -0.4], tz: [32.9, -2.1] } },
  { name: 'Mount Kenya', kind: 'mountain', at: { ke: [37.3075, -0.1521] } },
  { name: 'Mount Kilimanjaro', kind: 'mountain', at: { tz: [37.3556, -3.0674] } },
  { name: 'Nile River', kind: 'water', at: { eg: [32.596, 25.636], sd: [30.479, 19.25], ss: [31.522, 6.198], ug: [31.755, 2.298] } },
  { name: 'Niger River', kind: 'water', at: { ne: [2.13, 13.448], ng: [6.758, 7.77] } },
  { name: 'Sahara Desert', kind: 'landmark', at: { dz: [3.5, 26.5], ly: [16.0, 25.0], eg: [28.0, 25.0], td: [18.5, 19.5], ne: [10.0, 19.5], ml: [-2.0, 20.5], mr: [-10.0, 21.5], sd: [28.5, 19.0], eh: [-12.5, 24.5], tn: [9.6, 31.6] } },
  { name: 'Congo Basin', kind: 'landmark', at: { cd: [22.0, -1.5], cg: [15.8, 0.5], cf: [17.5, 3.7], cm: [14.5, 3.0], ga: [12.0, -0.5] } },
  { name: 'Atlas Mountains', kind: 'mountain', at: { ma: [-5.0, 31.5], dz: [2.5, 34.5], tn: [8.8, 35.3] } },
  { name: 'Lake Tanganyika', kind: 'water', at: { tz: [29.65, -6.0], bi: [29.25, -3.9], cd: [29.3, -6.0], zm: [30.9, -8.5] } },
  { name: 'Lake Malawi', kind: 'water', at: { mw: [34.6, -12.0], mz: [34.75, -12.9], tz: [34.55, -10.4] } },
  { name: 'Victoria Falls', kind: 'water', at: { zm: [25.85, -17.92], zw: [25.86, -17.93] } },
  { name: 'Lake Chad', kind: 'water', at: { td: [14.54, 13.11], cm: [14.37, 12.98] } },
  { name: 'Lake Turkana', kind: 'water', at: { ke: [36.19, 3.51] } },
  // Ethiopia's corner of Lake Turkana is the Omo delta, land in OpenStreetMap.
  { name: 'Lake Tana', kind: 'water', at: { et: [37.3, 12.0] } },
  { name: 'Lake Volta', kind: 'water', at: { gh: [-0.24, 7.63] } },
  { name: 'Okavango Delta', kind: 'landmark', at: { bw: [22.9, -19.3] } },
  { name: 'Mount Cameroon', kind: 'mountain', at: { cm: [9.17, 4.2] } },
  { name: 'Kalandula Falls', kind: 'water', at: { ao: [15.99, -9.07] } },
  { name: 'Lake Nokoue', kind: 'water', at: { bj: [2.45, 6.45] } },
  { name: 'Sindou Peaks', kind: 'landmark', at: { bf: [-5.17, 10.67] } },
  { name: 'Pico do Fogo', kind: 'mountain', at: { cv: [-24.35, 14.95] } },
  { name: 'Mount Karthala', kind: 'mountain', at: { km: [43.35, -11.75] } },
  { name: 'Tai National Park', kind: 'landmark', at: { ci: [-7.12, 5.75] } },
  { name: 'Lake Assal', kind: 'water', at: { dj: [42.42, 11.65] } },
  { name: 'Pico Basile', kind: 'mountain', at: { gq: [8.78, 3.58] } },
  { name: 'Mount Soira', kind: 'mountain', at: { er: [39.53, 14.75] } },
  { name: 'Sibebe Rock', kind: 'mountain', at: { sz: [31.18, -26.28] } },
  { name: 'Gambia River', kind: 'water', at: { gm: [-15.5, 13.45] } },
  { name: 'Fouta Djallon', kind: 'mountain', at: { gn: [-12.0, 11.3] } },
  { name: 'Cacheu Mangroves', kind: 'water', at: { gw: [-16.2, 12.25] } },
  { name: 'Maletsunyane Falls', kind: 'water', at: { ls: [28.07, -29.86] } },
  { name: 'Sapo National Park', kind: 'landmark', at: { lr: [-8.5, 5.37] } },
  { name: 'Tsingy de Bemaraha', kind: 'landmark', at: { mg: [44.81, -18.9] } },
  { name: 'Le Morne Brabant', kind: 'mountain', at: { mu: [57.32, -20.45] } },
  { name: 'Sossusvlei', kind: 'landmark', at: { na: [15.29, -24.73] } },
  { name: 'Nyungwe Forest', kind: 'landmark', at: { rw: [29.25, -2.47] } },
  { name: 'Pico Cao Grande', kind: 'mountain', at: { st: [6.58, 0.12] } },
  { name: 'Lake Retba', kind: 'water', at: { sn: [-17.23, 14.84] } },
  { name: 'Morne Seychellois', kind: 'mountain', at: { sc: [55.45, -4.65] } },
  { name: 'Mount Bintumani', kind: 'mountain', at: { sl: [-11.12, 9.17] } },
  { name: 'Laas Geel', kind: 'landmark', at: { so: [44.36, 9.78] } },
  { name: 'Table Mountain', kind: 'mountain', at: { za: [18.4, -33.96] } },
  { name: 'Mount Agou', kind: 'mountain', at: { tg: [0.75, 6.87] } },
  { name: 'Saguia el-Hamra', kind: 'landmark', at: { eh: [-12.5, 27.0] } }
];

const BASELINE = new Date('2025-07-01T00:00:00Z').getTime();
const MS_PER_YEAR = 365.25 * 24 * 3600 * 1000;

function livePopulation(pop, gr) {
  const elapsed = Date.now() - BASELINE;
  return Math.round(pop * Math.pow(1 + gr, elapsed / MS_PER_YEAR));
}

function formatPop(n) {
  return n.toLocaleString('en-US');
}

const africaPopEl = document.getElementById('africa-pop');
function updateAfricaPop() {
  let sum = 0;
  for (const info of Object.values(COUNTRY_INFO)) sum += livePopulation(info.pop, info.gr);
  africaPopEl.textContent = formatPop(sum);
}
updateAfricaPop();
setInterval(() => { if (!document.hidden && !countryView.classList.contains('open')) updateAfricaPop(); }, 1000);

// Which day's paper this is. The line under the title was "Culture · Politics · People",
// a third tagline after the kicker and the title, and it told a reader nothing.
const editionLineEl = document.getElementById('edition-line');
if (editionLineEl && AI_BRIEFS_AT) {
  const editionDate = new Date(AI_BRIEFS_AT);
  if (Number.isFinite(editionDate.getTime())) {
    const storyCount = Object.values(AI_BRIEFS).reduce((sum, list) => sum + (Array.isArray(list) ? list.length : 0), 0);
    editionLineEl.textContent = (LANG ? formatShortDate(editionDate) : editionDate.toLocaleDateString('en-GB', { weekday:'long', day:'numeric', month:'long', year:'numeric', timeZone:'UTC' })) +
      (storyCount ? ' · ' + storyCount + ' stories' : '');
  }
}

// The language menu (1 Dec 2026), in the top bar on wide screens and next to Menu on
// phones, shown by the language's own name with no globe (24 Dec 2026). Picking a language keeps it for this reader (localStorage 'asj-lang') and puts
// it in the address (?lang=sw), so a shared link opens in the same language; the inline
// script before app.js in index.html reads both and loads that language's file. Amharic,
// Hausa, Somali and isiZulu are translated for their own countries' stories only, so the
// menu says which.
(function langPicker() {
  const LANGS = [
    ['en', 'English', ''], ['fr', 'Français', ''], ['pt', 'Português', ''], ['sw', 'Kiswahili', ''],
    ['ar', 'العربية', ''], ['am', 'አማርኛ', 'et,er,dj,so,sd,ss,ke'], ['ha', 'Hausa', 'ng,ne,gh,cm,td,bj'], ['so', 'Soomaali', 'so,dj,et,ke'], ['zu', 'isiZulu', 'za,sz,ls,zw,bw,mz,na']
  ];
  const current = LANG ? LANG.code : 'en';
  const currentName = (LANGS.find(l => l[0] === current) || LANGS[0])[1];
  const label = (LANG && LANG.app && LANG.app.Language) || 'Language';
  const hinted = (() => {
    if (current !== 'en') return null;
    try { if (localStorage.getItem('asj-lang-hint')) return null; } catch (e) { /* private mode */ }
    for (const l of navigator.languages || [navigator.language || '']) {
      const code = String(l).slice(0, 2).toLowerCase();
      if (code === 'en') return null;
      const found = LANGS.find(x => x[0] === code);
      if (found) return found;
    }
    return null;
  })();
  const countryName = code => (LANG && LANG.countries && LANG.countries[code]) || COUNTRY_INFO[code]?.name || code.toUpperCase();
  const menus = [];
  function closeAll() {
    menus.forEach(([btn, menu]) => { menu.hidden = true; btn.setAttribute('aria-expanded', 'false'); });
  }
  function choose(code) {
    try {
      if (code === 'en') localStorage.removeItem('asj-lang'); else localStorage.setItem('asj-lang', code);
    } catch (e) { /* private mode: the address still carries it */ }
    const u = new URL(location.href);
    if (code === 'en') u.searchParams.delete('lang'); else u.searchParams.set('lang', code);
    if (u.href === location.href) location.reload(); else location.href = u.href;
  }
  function build(compact) {
    const wrap = document.createElement('div');
    wrap.className = 'lang-pick' + (compact ? ' lang-pick--m' : '');
    const btn = document.createElement('button');
    btn.type = 'button';
    btn.className = 'lang-pick-btn';
    btn.setAttribute('aria-haspopup', 'true');
    btn.setAttribute('aria-expanded', 'false');
    btn.setAttribute('aria-label', label + ': ' + currentName);
    btn.innerHTML = '<span class="lang-pick-name"></span>';
    btn.querySelector('.lang-pick-name').textContent = currentName;
    // A quiet hint in place of the old "NEW" pill (removed 2 Dec 2026): a reader on the
    // English page whose browser reads one of our languages sees a small dot on the menu,
    // and that language comes first in it.
    if (hinted) {
      btn.classList.add('lang-pick-btn--hint');
      btn.title = 'Also in ' + hinted[1];
    }
    const menu = document.createElement('div');
    menu.className = 'lang-pick-menu';
    menu.hidden = true;
    menu.setAttribute('role', 'menu');
    menu.setAttribute('aria-label', label);
    // Two groups: the languages that carry all of Africa, then those that carry their own
    // region's stories only.
    const word = en => (LANG && LANG.app && LANG.app[en]) || en;
    const heading = text => {
      const p = document.createElement('p');
      p.className = 'lang-pick-h';
      p.setAttribute('role', 'presentation');
      p.textContent = text;
      menu.appendChild(p);
    };
    const all = LANGS.filter(l => !l[2]), regional = LANGS.filter(l => l[2]);
    const first = list => (hinted && list.includes(hinted) ? [hinted].concat(list.filter(l => l !== hinted)) : list);
    const addItem = ([code, name, ccs]) => {
      const item = document.createElement('button');
      item.type = 'button';
      item.setAttribute('role', 'menuitemradio');
      item.setAttribute('aria-checked', code === current ? 'true' : 'false');
      item.lang = code;
      const n = document.createElement('span');
      n.dir = code === 'ar' ? 'rtl' : 'ltr';
      n.textContent = name;
      item.appendChild(n);
      if (ccs) {
        const where = document.createElement('small');
        where.textContent = ccs.split(',').map(countryName).join(', ');
        item.appendChild(where);
      }
      item.addEventListener('click', () => choose(code));
      menu.appendChild(item);
    };
    heading(word('All of Africa'));
    first(all).forEach(addItem);
    heading(word('Regional news'));
    first(regional).forEach(addItem);
    btn.addEventListener('click', () => {
      // The dot has done its job once the menu is opened.
      if (hinted) {
        try { localStorage.setItem('asj-lang-hint', '1'); } catch (e) { /* private mode */ }
        document.querySelectorAll('.lang-pick-btn--hint').forEach(b => b.classList.remove('lang-pick-btn--hint'));
      }
      const opening = menu.hidden;
      closeAll();
      menu.hidden = !opening;
      btn.setAttribute('aria-expanded', opening ? 'true' : 'false');
      if (opening) menu.querySelector('[aria-checked="true"]')?.focus();
    });
    menus.push([btn, menu]);
    wrap.append(btn, menu);
    return wrap;
  }
  const right = document.querySelector('.masthead-right');
  if (right) right.insertBefore(build(false), right.firstChild);
  const mobileAbout = document.querySelector('.mobile-masthead .asj-info--m');
  if (mobileAbout) mobileAbout.after(build(true));
  // One menu open at a time. Heard on the way down (capture), so a button that keeps its
  // tap to itself cannot leave another menu open under it (owner's phone, 24 Dec 2026: Menu
  // stayed open behind the language list, because this button used to swallow its own tap).
  document.addEventListener('click', event => { if (!event.target.closest('.lang-pick')) closeAll(); }, true);
  document.addEventListener('keydown', event => {
    if (event.key !== 'Escape') return;
    const open = menus.find(([, menu]) => !menu.hidden);
    if (!open) return;
    event.stopImmediatePropagation();
    closeAll();
    open[0].focus();
  });
  // The Atlas's Layers list: the same rule, and Escape shuts the list, not the country.
  const layers = () => document.querySelector('#cv-layer-menu[open]');
  document.addEventListener('click', event => { const d = layers(); if (d && !d.contains(event.target)) d.removeAttribute('open'); }, true);
  document.addEventListener('keydown', event => {
    const d = event.key === 'Escape' && layers();
    if (!d) return;
    event.stopImmediatePropagation();
    d.removeAttribute('open');
    d.querySelector('summary')?.focus();
  }, true);
  // Which languages readers use: one GoatCounter event per page view in a language, so the
  // desk can see where translation effort is read. Nothing for English, and nothing with
  // ?notrack, where the counter never loads.
  if (LANG) {
    let tries = 0;
    const count = () => {
      const gc = window.goatcounter;
      if (gc && typeof gc.count === 'function') {
        try { gc.count({ path: 'lang/' + LANG.code, title: 'Language: ' + LANG.name, event: true }); } catch (e) { /* counter blocked */ }
        return;
      }
      if (++tries < 15) setTimeout(count, 1000);
    };
    setTimeout(count, 1500);
  }
}());

// The page's own labels in the reader's language. They are written all over app.js, so
// rather than thread a lookup through every renderer, this swaps any text node that is
// exactly one of the language file's labels (its "app" block, keyed by the English), a
// country or topic name, or a label with numbers in it ("241 stories"). Parts joined by
// " · " are swapped one by one ("Business · Nigeria"). The Ask the desk panel and form
// fields are left alone, because they read their own text back. The headline of a story
// still in English gets data-en-tag, which styles.css shows as a small "In English" tag.
(function langLabels() {
  if (!LANG) return;
  const app = LANG.app || {};
  // A label whose English word means something else elsewhere names its own entry
  // (the menu's "Read" heading; "Read" on a story row means already read).
  document.querySelectorAll('[data-word]').forEach(el => { if (app[el.dataset.word]) el.textContent = app[el.dataset.word]; });
  const exact = new Map();
  // The same words whatever their capitals: "Medium harbour", "per kg", "yesterday". (The
  // language files, read by PowerShell, cannot hold two entries that differ only in case.)
  const folded = new Map();
  const patterns = [];
  const seen = new Map();
  // The country page's own parts (Signals, Atlas, the country file) and Compare: labels and
  // figures only, never a headline.
  const PANELS = '#cv-follow,#cv-panel-signals,#cv-panel-atlas,#cv-map-portal,#cv-country-file,.cv-rail-fact,.cv-rail-index,.cv-deskfile,#wire-compare-body,.wire-movement-line';
  const esc = s => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  function setWord(en, local, panel) {
    exact.set(en, { local, panel });
    if (!folded.has(en.toLowerCase())) folded.set(en.toLowerCase(), { local, panel });
  }
  // panel: the word or pattern may only be used in PANELS. "{s} opens {s}" is a season there;
  // on the front page it would be the middle of somebody's headline.
  function addWords(dict, panelOnly) {
    for (const [en, local] of Object.entries(dict || {})) {
      if (!local) continue;
      if (/\{[ns]\}/.test(en)) {
        const re = new RegExp('^' + esc(en).replace(/\\\{n\\\}/g, '(\\d[\\d,.]*)').replace(/\\\{s\\\}/g, '(.+?)') + '$', 'i');
        patterns.push({ re, local, size: en.replace(/\{[ns]\}/g, '').length, dots: en.includes(' · '), first: en[0], panel: !!panelOnly && en.includes('{s}'), front: en.startsWith('{s} ') });
      } else setWord(en, local, !!panelOnly && /^[a-z]+$/.test(en));
    }
    // The longest wording first: "{s} on a year" must not be read as "{s} a year".
    patterns.sort((a, b) => b.size - a.size);
    seen.clear();
  }
  addWords(app, false);
  for (const [code, info] of Object.entries(COUNTRY_INFO)) {
    const name = LANG.countries && LANG.countries[code];
    if (name && info.name) setWord(info.name, name, false);
  }
  for (const [en, local] of Object.entries(LANG.topics || {})) if (local) setWord(en, local, false);
  const flip = (s, up) => (up ? s[0].toLocaleUpperCase(LANG.code) : s[0].toLocaleLowerCase(LANG.code)) + s.slice(1);
  function plain(t, inPanel) {
    const e = exact.get(t);
    if (e && (inPanel || !e.panel)) return e.local;
    if (!/^[A-Za-z]/.test(t)) return null;
    const f = folded.get(t.toLowerCase());
    return f && (inPanel || !f.panel) ? flip(f.local, t[0] === t[0].toUpperCase()) : null;
  }
  // "24 Dec 2026", "Oct 2026", "December": the reader's month names, in their order.
  const MONTH_NO = {};
  ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December']
    .forEach((m, i) => { MONTH_NO[m] = i; MONTH_NO[m.slice(0, 3)] = i; });
  MONTH_NO.Sept = 8;
  function localDate(t) {
    const m = /^(?:(\d{1,2}) )?([A-Z][a-z]{2,8})(?: (\d{4}))?$/.exec(t);
    if (!m || !(m[2] in MONTH_NO) || !Array.isArray(LANG.months) || LANG.months.length !== 12) return null;
    const month = LANG.months[MONTH_NO[m[2]]];
    if (!m[1]) return month + (m[3] ? ' ' + m[3] : '');
    const form = LANG.dateFormat || '{d} {m} {y}';
    return (m[3] ? form : form.replace(/[\s,]*(?:de )?\{y\}/, '')).replace('{d}', m[1]).replace('{m}', month).replace('{y}', m[3] || '');
  }
  // One thing: a word, a date, "Tobacco $1.2B", "Cocoa +2", "Beans (white, dry)", "Rand (ZAR)".
  function piece(t, inPanel) {
    const w = plain(t, inPanel) || localDate(t);
    if (w != null || !inPanel) return w;
    let m = /^(.+?) (\+\d+|(?:US)?\$[\d.,]+[KMBT]?)$/.exec(t);
    if (m) { const base = piece(m[1], true); return base == null ? null : base + ' ' + m[2]; }
    m = /^(.+?) \(([^()]+)\)$/.exec(t);
    if (!m) return null;
    const money = LANG.words && moneyName(m[2]);
    if (money && m[1] === CCY_NAME[m[2]]) return money + ' (' + m[2] + ')';
    const base = plain(m[1], true), kinds = m[2].split(', ').map(q => plain(q, true));
    // "Gari (white)": the name stays, its kind is said in the reader's language.
    if (base == null && kinds.some(q => q == null)) return null;
    return (base || m[1]) + ' (' + m[2].split(', ').map((q, i) => kinds[i] || q).join(', ') + ')';
  }
  // Currency names come from the reader's own device, where it knows the language; Hausa,
  // Somali and Zulu bring their own.
  let moneyNames;
  function moneyName(code) {
    if (LANG.money && LANG.money[code]) return LANG.money[code];
    if (moneyNames === undefined) {
      moneyNames = null;
      try { if (Intl.DisplayNames.supportedLocalesOf(LANG.code).length) moneyNames = new Intl.DisplayNames(LANG.code, { type: 'currency' }); } catch {}
    }
    if (!moneyNames || !/^[A-Z]{3}$/.test(code)) return null;
    const name = moneyNames.of(code);
    return name && name !== code ? name : null;
  }
  const FIGURE = /^(?:US)?[^A-Za-z]{0,3}\d[\d.,]*\s?(?:[KkMBT%]|thousand|million|billion)?$/;
  function word(t, inPanel) {
    const w = piece(t, inPanel);
    if (w != null) return w;
    const dots = t.includes(' · ');
    for (const p of patterns) {
      // A line of several parts is taken part by part (translate), not swallowed by one "{s}".
      if ((p.panel && !inPanel) || (dots && !p.dots)) continue;
      const m = p.re.exec(t);
      if (!m) continue;
      // "{s} people" is a count, not the end of "Flood displaces 300 people"; "{s} a year"
      // is not "5% on a year" before the longer wording has arrived.
      if (p.front && !p.panel && p.size < 14 && !FIGURE.test(m[1]) && translate(m[1], inPanel) == null) continue;
      let i = 1;
      const out = p.local.replace(/\{[ns]\}/g, k => {
        const v = m[i++] || '';
        return k === '{s}' ? (translate(v, inPanel) || v) : v;
      });
      return /^[A-Za-z]/.test(t) && !p.front && !p.local.startsWith('{') && p.first !== t[0] ? flip(out, t[0] === t[0].toUpperCase()) : out;
    }
    return null;
  }
  function parts(t, sep, inPanel) {
    if (t.indexOf(sep) < 1) return null;
    let hit = 0;
    const bits = t.split(sep);
    const out = bits.map(b => {
      const p = sep === ', ' ? word(b, inPanel) : translate(b, inPanel);
      if (p == null) return b;
      hit++;
      return p;
    });
    // A list of goods is swapped whole, so half a sentence never changes language.
    return hit && (sep !== ', ' || hit === bits.length) ? out.join(sep === ', ' && LANG.dir === 'rtl' ? '\u060c ' : sep) : null;
  }
  function translate(t, inPanel) {
    if (inPanel && t.startsWith('· ')) {
      const rest = translate(t.slice(2), true);
      return rest == null ? null : '· ' + rest;
    }
    const w = word(t, inPanel);
    if (w != null) return w;
    const list = parts(t, ' · ', inPanel);
    if (list != null || !inPanel) return list;
    const goods = parts(t, ', ', true);
    if (goods != null) return goods;
    // A label drawn beside bold figures keeps its own dot or colon: "Up from", "a year."
    const edge = /^(.+?)( ·|[.:])$/.exec(t);
    const inner = edge && translate(edge[1], true);
    return inner == null ? null : inner + edge[2];
  }
  const enTag = app['In English'] || 'In English';
  const SKIP = 'script,style,textarea,input,.ask-panel,.lang-pick-menu,#africa-pop';
  let mine = new WeakMap();
  // What a label said before it was swapped, for code that asks which label it is.
  const english = new WeakMap();
  window.ASJ_ENGLISH = el => (el && english.get(el)) || '';
  // A name drawn on the Atlas ("Mombasa", "Lake Turkana", "Lamu port", "Moi (MBA)"), which is
  // paint and not text on the page. The English name where the language has none of its own.
  window.ASJ_MAP_NAME = t => (LANG.words && word(t, true)) || t;
  // Arabic on this left-to-right page: "22 <month> 2026" was drawn as "2026 22 <month>" and
  // "KES 100 a kilo, Moyale" in pieces. A line with a figure, a Latin name or a full stop in
  // it is wrapped in the two invisible marks that say "read this from the right"
  // (U+2067, U+2069), as <bdi dir="rtl"> would, with no change to the layout. The mark before
  // them (U+200F) tells a paragraph that takes its side from its text that this is Arabic.
  const RTL = LANG.dir === 'rtl';
  // Inside it, "21\u00b0C / 69\u00b0F", "+4.6%" and "Moyale town" are kept whole (U+2066).
  const whole = s => s.replace(/[^\u0600-\u06ff\u00b7]+/g, run => {
    const m = /^([\s"'\u201c\u201d\u00ab\u00bb([.,:;!?\u2013\u2014]*)([^]*?)([\s"'\u201c\u201d\u00ab\u00bb)\].,:;!?\u2013\u2014]*)$/.exec(run);
    return m && /[\dA-Za-z]/.test(m[2]) && /[^\d.,]/.test(m[2]) ? m[1] + '\u2066' + m[2] + '\u2069' + m[3] : run;
  });
  const inOrder = s => (RTL && /[\u0600-\u06ff]/.test(s) && /[\dA-Za-z]|[^\p{L}\p{M}]$|^[^\p{L}]/u.test(s) ? '\u200f\u2067' + whole(s) + '\u2069' : s);
  function fix(node) {
    const raw = node.nodeValue;
    if (!raw || raw.length > 400 || mine.get(node) === raw) return;
    const el = node.parentElement;
    if (!/[A-Za-z]/.test(raw)) {
      // An arrow at the end of an Arabic line points the way the line reads.
      if (RTL && el && raw.trim() === '\u2192' && getComputedStyle(el).direction === 'rtl') { node.nodeValue = '\u2190'; return; }
      if (!RTL || raw.includes('\u2067') || !el || el.nodeName === 'OPTION' || el.closest(SKIP)) return;
      const own = raw.trim(), set = inOrder(own);
      if (set === own) return;
      const value = raw.replace(own, () => set);
      mine.set(node, value);
      node.nodeValue = value;
      return;
    }
    const t = raw.replace(/\s+/g, ' ').trim();
    if (!t) return;
    // A menu's choice without a value of its own is read back by its text.
    if (!el || el.closest(SKIP) || (el.nodeName === 'OPTION' && !el.hasAttribute('value'))) return;
    if (ASJ_LANG_EN.has(t)) {
      el.setAttribute('data-en-tag', enTag);
      el.lang = 'en';
      return;
    }
    const inPanel = !!el.closest(PANELS);
    const key = (inPanel ? '1' : '0') + t;
    if (!seen.has(key)) seen.set(key, t.length > 200 && !inPanel ? null : translate(t, inPanel));
    const out = seen.get(key);
    const set = el.nodeName === 'OPTION' || t.includes('\u2067') ? out : inOrder(out == null ? t : out);
    if (set == null || set === t) return;
    const value = raw.match(/^\s*/)[0] + set + raw.match(/\s*$/)[0];
    mine.set(node, value);
    if (out != null && out !== t) english.set(el, t);
    node.nodeValue = value;
  }
  // What a screen reader says, and the tips on hover: "Next country", "Zoom in".
  const SPOKEN = ['aria-label', 'title', 'placeholder', 'label'];
  const spoken = new WeakMap();
  function fixSpoken(el) {
    if (!LANG.words || el.closest('.lang-pick-menu,#africa-pop')) return;
    const was = spoken.get(el) || {};
    for (const name of SPOKEN) {
      const v = el.getAttribute(name);
      if (!v || was[name] === v || v.length > 200 || !/[A-Za-z]/.test(v)) continue;
      const out = translate(v.trim(), !el.closest('.cv-news-row,.wire-item,.home-story'));
      if (out == null || out === v) continue;
      was[name] = out;
      spoken.set(el, was);
      el.setAttribute(name, out);
    }
  }
  function walk(root) {
    if (root.nodeType === 3) { fix(root); return; }
    if (root.nodeType !== 1) return;
    fixSpoken(root);
    root.querySelectorAll('[aria-label],[title],[placeholder],optgroup[label]').forEach(fixSpoken);
    const w = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
    let n;
    while ((n = w.nextNode())) fix(n);
  }
  walk(document.body);
  // The map's description is written when the map is drawn; the words may come after it.
  window.ASJ_WORDS_READY = () => { if (typeof activeCountryMap !== 'undefined' && activeCountryMap && typeof renderAtlasAltText === 'function') renderAtlasAltText(activeCountryMap.countryId); window.__countryFinder?.refresh(); };
  // The country pages' words (data/lang-<code>-words.js) come after the front page has
  // drawn, so the first screen waits for nothing new.
  let asked = 0, tries = 0;
  window.ASJ_LOAD_WORDS = () => {
    if (window.ASJ_LANG_WORDS) { take(); return; }
    if (asked && Date.now() - asked < 8000) return;
    asked = Date.now();
    const s = document.createElement('script');
    s.src = 'data/lang-' + LANG.code + '-words.js?v=' + (window.ASJ_ASSET_VERSION || '1');
    s.async = true;
    s.onload = take;
    // A dropped connection: twice more by itself, then again with the next country opened.
    s.onerror = () => { asked = 0; s.remove(); if (++tries < 3) setTimeout(window.ASJ_LOAD_WORDS, 3000 * tries); };
    document.head.appendChild(s);
  };
  function take() {
    const extra = window.ASJ_LANG_WORDS;
    if (!extra || LANG.words) return;
    LANG.words = extra.signals || {};
    LANG.places = extra.places || {};
    LANG.money = extra.money;
    addWords(extra.places, true);
    addWords(LANG.words, true);
    for (const [code, name] of Object.entries(CCY_NAME)) {
      const local = Object.values(CCY_NAME).filter(n => n === name).length === 1 && moneyName(code);
      if (local) setWord(name, local, true);
    }
    seen.clear();
    // A line swapped in part before ("Relief · Places · Transport") is read again.
    mine = new WeakMap();
    walk(document.body);
    if (window.ASJ_WORDS_READY) window.ASJ_WORDS_READY();
    // The Atlas is drawn before the names arrive on a first visit: once more with them.
    if (activeCountryMap && countryView.classList.contains('open')) requestAnimationFrame(() => {
      if (activeCountryMap) drawCountryMap(activeCountryMap.countryId, activeCountryMap.countryPath);
    });
  }
  // A reader who lands on a country page needs them at once.
  if (/^#\/?[a-z]{2}(\/|$)/.test(location.hash)) window.ASJ_LOAD_WORDS();
  (window.requestIdleCallback || (fn => setTimeout(fn, 2500)))(() => { if (!window.ASJ_SAVE_DATA) window.ASJ_LOAD_WORDS(); });
  new MutationObserver(records => {
    for (const r of records) {
      if (r.type === 'characterData') fix(r.target);
      else if (r.type === 'attributes') fixSpoken(r.target);
      else r.addedNodes.forEach(walk);
    }
  }).observe(document.body, { subtree: true, childList: true, characterData: true, attributes: true, attributeFilter: SPOKEN });
}());

// Ask the desk (1 Dec 2026): a floating button (bottom right by default; readers can drag it) that
// answers questions about the continent's news. It replaced the inline Ask box, which
// the owner wanted as a "support agent".
//
// Two layers. The page itself finds the stories that bear on a question, from this
// edition and the last 30 days (data/ask-archive.json, written by the build), and lists
// them with links; that needs nothing but our own data. When the answering Worker is
// configured (<meta name="asj-ask-endpoint">, tools/ask-desk/worker.js), those stories go
// to it with the question and a free model writes a short answer from them, citing each
// one. The Worker drops any sentence whose figures are not in the stories. If it is not
// configured, busy or down, the reader still gets the list.
(function askDesk() {
  if (!document.querySelector('.landing-core')) return;
  const ENDPOINT = (() => {
    let local = '';
    // A tester can point one browser at a Worker under test: localStorage 'asj-ask-endpoint'.
    try { local = localStorage.getItem('asj-ask-endpoint') || ''; } catch {}
    const meta = document.querySelector('meta[name="asj-ask-endpoint"]');
    const url = local || (meta && meta.content) || '';
    return /^https:\/\/[a-z0-9.-]+(\/[\w\/-]*)?$/i.test(url) || /^http:\/\/localhost(:\d+)?\//.test(url) ? url : '';
  })();
  const history = [];
  let lastSources = [];
  let archive = null;
  function loadArchive() {
    if (!archive) {
      archive = fetch('data/ask-archive.json?v=' + encodeURIComponent(String(AI_BRIEFS_AT || '')), { credentials: 'same-origin' })
        .then(r => (r.ok ? r.json() : []))
        .then(async list => {
          const own = await loadOwnStories();
          return (Array.isArray(list) ? list : []).filter(x => x && x.h && x.u && COUNTRY_INFO[x.c]).map(x => ({
            code: x.c, country: COUNTRY_INFO[x.c].name, headline: String(x.h), dek: String(x.k || ''), url: String(x.u), date: String(x.d || ''),
            own: own.get(String(x.u)),
            hay: foldForSearch(x.h + ' ' + (x.k || '') + ' ' + COUNTRY_INFO[x.c].name + ' ' + (own.get(String(x.u)) || { h: '' }).h)
          }));
        })
        .catch(() => []);
    }
    return archive;
  }
  const TOPIC_WORDS = {
    politics: 'Politics', election: 'Politics', elections: 'Politics', government: 'Politics', parliament: 'Politics', president: 'Politics',
    security: 'Security', conflict: 'Security', war: 'Security', attack: 'Security', military: 'Security',
    business: 'Business', economy: 'Business', economic: 'Business', trade: 'Business', money: 'Business', investment: 'Business', investors: 'Business',
    markets: 'Business', market: 'Business', stocks: 'Business', shares: 'Business', inflation: 'Business', currency: 'Business', banks: 'Business',
    sport: 'Sport', sports: 'Sport', football: 'Sport', athletics: 'Sport',
    tech: 'Tech', technology: 'Tech', digital: 'Tech', startups: 'Tech', startup: 'Tech', fintech: 'Tech',
    climate: 'Climate', weather: 'Climate', drought: 'Climate', floods: 'Climate', environment: 'Climate', energy: 'Climate',
    agriculture: 'Agriculture', farming: 'Agriculture', farmers: 'Agriculture', farm: 'Agriculture', food: 'Agriculture', crops: 'Agriculture',
    culture: 'Culture', music: 'Culture', film: 'Culture', arts: 'Culture',
    health: 'Health', hospital: 'Health', disease: 'Health', outbreak: 'Health',
    education: 'Education', schools: 'Education', school: 'Education', university: 'Education', students: 'Education'
  };
  const MARKET_WORDS = new Set(['markets', 'market', 'stocks', 'shares', 'exchange', 'nse', 'jse', 'ngx', 'brvm', 'currency', 'currencies', 'shilling', 'naira', 'rand', 'cedi']);
  const TOP_WORDS = /^(top|headlines?|today|latest|main|big|biggest|front|news|happening|what)$/;
  // What readers call countries besides the names on the map, and the big cities that are
  // not capitals (2 Dec 2026: "DRC conflict" found no country).
  const COUNTRY_ALIASES = {
    cd: ['drc', 'congo kinshasa', 'democratic republic of congo', 'democratic republic of the congo', 'goma'],
    cg: ['congo brazzaville'], ci: ['ivory coast', 'abidjan'], cv: ['cape verde'], sz: ['swaziland'],
    st: ['sao tome'], ng: ['lagos', 'kano'], za: ['johannesburg', 'cape town', 'durban', 'mzansi'],
    tz: ['dar es salaam', 'zanzibar'], ma: ['casablanca'], ke: ['mombasa'], cm: ['douala'], bj: ['cotonou'],
    eg: ['alexandria'], et: ['addis'], so: ['somaliland', 'puntland'], gm: ['banjul'], ly: ['benghazi']
  };
  const CURRENCY_COUNTRY = {
    naira: ['ng'], cedi: ['gh'], cedis: ['gh'], rand: ['za'], birr: ['et'], kwacha: ['zm', 'mw'], dirham: ['ma'],
    shilling: ['ke', 'ug', 'tz'], shillings: ['ke', 'ug', 'tz'], ksh: ['ke'], kes: ['ke'], ugx: ['ug'], tzs: ['tz'],
    leone: ['sl'], dalasi: ['gm'], ariary: ['mg'], kwanza: ['ao'], metical: ['mz'], pula: ['bw'], loti: ['ls'],
    lilangeni: ['sz'], nakfa: ['er'], ouguiya: ['mr'], dinar: ['dz', 'tn', 'ly'], egp: ['eg']
  };
  let index = null;
  let countryNames = null;
  // In another language: the panel's words come from the language file (its "ask." labels),
  // country and topic names are the reader's, and a question can name them in that
  // language ("Misri", "Biashara"). The model answers in the reader's language (lang).
  const AT = (key, english) => (LANG && LANG.app && LANG.app['ask.' + key]) || english;
  const localCountry = code => (LANG && LANG.countries && LANG.countries[code]) || COUNTRY_INFO[code]?.name || code;
  const localTopic = topic => (LANG && LANG.topics && LANG.topics[topic]) || topic;
  if (LANG && LANG.topics) {
    for (const [topic, local] of Object.entries(LANG.topics)) {
      const word = foldForSearch(String(local || ''));
      if (word && !/\s/.test(word) && !TOPIC_WORDS[word]) TOPIC_WORDS[word] = topic;
    }
  }

  // The search text gains the paragraphs once they load; build it again then.
  window.addEventListener('asj:full-loaded', () => { index = null; });
  function buildIndex() {
    if (index) return index;
    index = [];
    for (const [code, list] of Object.entries(AI_BRIEFS || {})) {
      const info = COUNTRY_INFO[code];
      if (!info || !Array.isArray(list)) continue;
      list.forEach((story, rank) => {
        if (!story || !story.headline) return;
        const published = story.published || AI_BRIEFS_DATES[code] || AI_BRIEFS_AT || '';
        index.push({
          code, story, rank,
          country: info.name,
          topic: story.topic || 'News',
          date: published,
          head: foldForSearch(story.headline + ' ' + (story.dek || '')),
          hay: storySearchHaystack(story, { country: info.name }),
          score: storyLensRank(story, 'general', rank),
          key: registerStory(story, { countryCode: code, country: info.name, published, rank })
        });
      });
    }
    // A country whose desk has not filed for a week keeps its old stories; they go last.
    const reference = AI_BRIEFS_AT ? Date.parse(AI_BRIEFS_AT) : Date.now();
    index.forEach(it => { it.stale = calendarDaysBefore(it.date, reference) >= 7; });
    index.sort((a, b) => (a.stale - b.stale) || b.score - a.score || a.rank - b.rank);
    countryNames = Object.entries(COUNTRY_INFO).flatMap(([code, info]) => {
      const names = [foldForSearch(info.name)];
      if (info.capital) names.push(foldForSearch(info.capital));
      if (LANG && LANG.countries && LANG.countries[code]) names.push(foldForSearch(LANG.countries[code]));
      for (const alias of COUNTRY_ALIASES[code] || []) names.push(alias);
      // The question loses its apostrophes and dots before matching ("cote d ivoire"), so
      // the names must too, or Cote d'Ivoire was never found.
      return names.map(n => n.replace(/[^\p{L}\p{N}\s-]/gu, ' ').replace(/\s+/g, ' ').trim())
        .filter(n => n && n.length >= 3).map(n => ({ code, n }));
    }).sort((a, b) => b.n.length - a.n.length);
    return index;
  }
  // Today's news (10 Dec 2026, the owner: "it should be today, not reference past news").
  // An edition carries stories its outlets filed over two or three days; Barrow's win, filed
  // 8 Dec, led the 9 Dec edition, and Ask answered "top news today" with it. Today is now the
  // newest day, up to the reader's own date, on which the edition has at least five stories,
  // and only stories filed that day count as today's. When that day is not the reader's
  // today (the morning before a late edition), nothing is called today and the answer dates
  // what it tells.
  function freshDay() {
    const now = new Date();
    const local = now.getFullYear() + '-' + String(now.getMonth() + 1).padStart(2, '0') + '-' + String(now.getDate()).padStart(2, '0');
    const counts = {};
    buildIndex().forEach(it => { const d = String(it.date || '').slice(0, 10); if (d && d <= local) counts[d] = (counts[d] || 0) + 1; });
    const day = Object.keys(counts).filter(d => counts[d] >= 5).sort().pop() || '';
    return { day, today: !!day && day === local, isNew: d => !!day && String(d || '').slice(0, 10) >= day };
  }

  // Which countries a question names, by country or capital ("Nairobi" is Kenya).
  function countriesIn(folded) {
    const found = new Set();
    let rest = ' ' + folded.replace(/[^\p{L}\p{N}\s-]/gu, ' ') + ' ';
    for (const { code, n } of countryNames) {
      const at = rest.indexOf(' ' + n + ' ');
      if (at >= 0) { found.add(code); rest = rest.slice(0, at) + ' ' + rest.slice(at + n.length + 1); }
    }
    return { codes: [...found], rest: rest.trim() };
  }

  function answer(question) {
    const all = buildIndex();
    const folded = foldForSearch(question);
    const { codes, rest } = countriesIn(folded);
    const words = askTerms(rest);
    // A currency names its country when no country is named ("why is the naira falling?").
    if (!codes.length) {
      for (const w of words) for (const c of CURRENCY_COUNTRY[w] || []) if (!codes.includes(c)) codes.push(c);
    }
    const topics = [...new Set(words.map(w => TOPIC_WORDS[w]).filter(Boolean))];
    const markets = words.some(w => MARKET_WORDS.has(w));
    const terms = words.filter(w => !TOPIC_WORDS[w] && !TOP_WORDS.test(w));
    const where = codes.map(c => COUNTRY_INFO[c].name);
    let pool = all;
    if (codes.length) pool = pool.filter(it => codes.includes(it.code));
    let lead;
    let hits;
    if (terms.length) {
      // Every word, headline matches first; then the most words, so a question is never a dead end.
      const scored = pool.map(it => ({
        it,
        n: terms.filter(t => it.hay.includes(t)).length,
        h: terms.filter(t => it.head.includes(t)).length,
        t: topics.includes(it.topic) ? 1 : 0
      })).filter(x => x.n > 0);
      scored.sort((a, b) => b.n - a.n || b.h - a.h || b.t - a.t || (a.it.stale - b.it.stale) || b.it.score - a.it.score);
      const full = scored.filter(x => x.n === terms.length);
      hits = (full.length ? full : scored).map(x => x.it);
      const about = '\u201c' + terms.join(' ') + '\u201d' + (where.length ? ' in ' + listWords(where) : '');
      lead = !hits.length ? 'Nothing in this edition on ' + about + '.'
        : full.length ? 'What this edition has on ' + about + ':'
        : 'Nothing matches every word of ' + about + '. The closest stories:';
      if (!hits.length && (topics.length || codes.length)) {
        hits = pool.filter(it => !topics.length || topics.includes(it.topic));
        if (hits.length) lead += ' Here is the latest ' + (topics.length ? listWords(topics).toLowerCase() : 'news') + (where.length ? ' from ' + listWords(where) : '') + ' instead:';
      }
    } else if (topics.length) {
      hits = pool.filter(it => topics.includes(it.topic));
      lead = hits.length ? 'Latest ' + listWords(topics).toLowerCase() + (where.length ? ' from ' + listWords(where) : '') + ':'
        : 'No ' + listWords(topics).toLowerCase() + ' stories' + (where.length ? ' from ' + listWords(where) : '') + ' in this edition.';
      if (!hits.length && codes.length) { hits = pool; lead += ' Here is what ' + listWords(where) + ' has:'; }
    } else if (codes.length) {
      hits = pool;
      lead = hits.length ? 'The latest from ' + listWords(where) + ':' : 'No stories from ' + listWords(where) + ' in this edition yet.';
    } else {
      hits = all;
      lead = 'Top stories in this edition:';
    }
    // The Wire takes a topic and a search; the whole question would match nothing there.
    const wireTopic = topics.length === 1 && hits && hits.every(it => it.topic === topics[0]) ? topics[0] : 'All';
    return { lead, hits: hits || [], markets, codes, topics, wireTopic, wireQuery: terms.concat(where).join(' '),
      words: words.filter(w => !TOP_WORDS.test(w)), matched: terms.length ? hits.length > 0 && !/^Nothing/.test(lead) : true };
  }

  // The last 30 days: stories that share the question's words (and its countries, if it
  // names any), most words first, then newest. A question naming only a country gets that
  // country's latest; "top stories" gets none.
  function archiveHits(list, res) {
    let pool = res.codes.length ? list.filter(x => res.codes.includes(x.code)) : list;
    if (!res.words.length) return res.codes.length ? pool.slice().sort((a, b) => b.date.localeCompare(a.date)) : [];
    pool = pool.map(x => ({ x, n: res.words.filter(w => x.hay.includes(w)).length })).filter(s => s.n > 0);
    pool.sort((a, b) => b.n - a.n || b.x.date.localeCompare(a.x.date));
    const best = pool.length ? pool[0].n : 0;
    return pool.filter(s => s.n === best || s.n >= 2).map(s => s.x);
  }

  function listWords(list) {
    return list.length < 2 ? list.join('') : list.slice(0, -1).join(', ') + ' and ' + list[list.length - 1];
  }
  function shortDay(date) {
    const t = Date.parse(date);
    if (!Number.isFinite(t)) return '';
    const d = new Date(t);
    if (LANG && Array.isArray(LANG.months) && LANG.months.length === 12) return d.getUTCDate() + ' ' + LANG.months[d.getUTCMonth()];
    return d.toLocaleDateString('en-GB', { day: 'numeric', month: 'short', timeZone: 'UTC' });
  }

  // The button and the panel, built once.
  const fab = document.createElement('button');
  fab.type = 'button';
  fab.className = 'ask-fab';
  fab.setAttribute('aria-haspopup', 'dialog');
  fab.setAttribute('aria-expanded', 'false');
  // A round "?" (2 Dec 2026): the labelled pill, longer in other languages, covered part of
  // the map. The name stays for screen readers and as the hover tip.
  const fabName = (LANG && LANG.app && LANG.app['Ask the desk']) || 'Ask the desk';
  fab.setAttribute('aria-label', fabName);
  fab.title = fabName;
  fab.innerHTML = '<span class="ask-fab-q" aria-hidden="true">?</span>';
  const panel = document.createElement('section');
  panel.className = 'ask-panel';
  panel.hidden = true;
  panel.setAttribute('role', 'dialog');
  panel.setAttribute('aria-label', 'Ask the desk about Africa\u2019s news');
  panel.innerHTML =
    '<header class="ask-head" title="Drag to move. Double-click to put it back."><span class="ask-grip" aria-hidden="true"></span><div><p class="ask-title">' + escapeHtml((LANG && LANG.app && LANG.app['Ask the desk']) || 'Ask the desk') + '</p><p class="ask-sub">' + escapeHtml(ENDPOINT ? AT('sub', 'AI answers from ASJ stories, with sources') : 'Answers from ASJ stories, with links') + '</p></div>' +
    '<button type="button" class="ask-close" aria-label="Close">\u00d7</button></header>' +
    '<div class="ask-log" aria-live="polite"></div>' +
    '<div class="ask-chips"></div>' +
    '<form class="ask-form" role="search"><input type="search" class="ask-input" placeholder="' + escapeHtml(AT('placeholder', 'Ask about any country or topic')) + '" aria-label="Your question" autocomplete="off" enterkeyhint="send">' +
    '<button type="submit" aria-label="Ask">\u2192</button></form>';
  document.body.appendChild(fab);
  document.body.appendChild(panel);
  const log = panel.querySelector('.ask-log');
  const chips = panel.querySelector('.ask-chips');
  const form = panel.querySelector('.ask-form');
  const input = panel.querySelector('.ask-input');

  // Readers can drag the button, and the panel by its header, anywhere on the screen. Each
  // reader's places are kept as fractions of the window, so they survive a resize or a
  // turned phone. The panel is held by its bottom edge and grows upward; a double-click on
  // its header puts both back where they started.
  const POS_KEY = 'asj-ask-pos';
  const EDGE = 8;
  const phone = window.matchMedia('(max-width: 640px)');
  let pos = {};
  try { pos = JSON.parse(localStorage.getItem(POS_KEY) || '{}') || {}; } catch (e) { pos = {}; }
  for (const k of ['fab', 'panel']) {
    const p = pos[k];
    if (!p || !Object.values(p).every(Number.isFinite)) delete pos[k];
  }
  function savePos() { try { localStorage.setItem(POS_KEY, JSON.stringify(pos)); } catch (e) { /* private mode */ } }
  const clampTo = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
  // On a phone the button waits, unseen, until the map's key is drawn: it stands on the key,
  // so shown any sooner it appears in the corner and jumps.
  let fabWaits = phone.matches && !pos.fab && !document.getElementById('country-view')?.classList.contains('open');
  function showFab() { fabWaits = false; fab.style.visibility = ''; }
  if (fabWaits) { fab.style.visibility = 'hidden'; setTimeout(showFab, 2500); }
  function placeFab() {
    const p = pos.fab, s = fab.style;
    // On phones the button starts in the open Atlantic, just above the map's key: the strip
    // at the bottom is too slim to hold it, so in the corner it would cover the story card.
    const key = !p && phone.matches ? document.getElementById('map-key') : null;
    const k = key && !key.hidden ? key.getBoundingClientRect() : null;
    const sea = !!(k && k.height);
    // The country strip fades out under the button only while it sits in its corner.
    document.documentElement.classList.toggle('ask-moved', !!p || sea);
    if (sea) {
      s.left = Math.max(EDGE, k.left) + 'px';
      s.top = Math.max(EDGE, k.top - fab.offsetHeight - 12) + 'px';
      s.right = s.bottom = 'auto';
      s.transform = 'none';
      if (fabWaits) showFab();
      return;
    }
    if (!p) { s.left = s.right = s.top = s.bottom = s.transform = ''; return; }
    const vw = window.innerWidth, vh = window.innerHeight;
    s.left = clampTo(p.x * vw, EDGE, Math.max(EDGE, vw - fab.offsetWidth - EDGE)) + 'px';
    s.top = clampTo(p.y * vh, EDGE, Math.max(EDGE, vh - fab.offsetHeight - EDGE)) + 'px';
    s.right = 'auto';
    s.bottom = 'auto';
    s.transform = 'none';
  }
  function placePanel() {
    const p = pos.panel, s = panel.style;
    if (!p) { s.left = s.right = s.bottom = s.transform = s.maxHeight = ''; return; }
    const vw = window.innerWidth, vh = window.innerHeight;
    const foot = clampTo(p.b * vh, Math.min(vh - EDGE, 220), vh - EDGE);
    s.left = clampTo(p.x * vw, EDGE, Math.max(EDGE, vw - panel.offsetWidth - EDGE)) + 'px';
    s.right = 'auto';
    s.bottom = (vh - foot) + 'px';
    s.transform = 'none';
    s.maxHeight = Math.min(640, foot - EDGE) + 'px';
  }
  // Pointer events cover mouse, pen and touch. A press only becomes a drag after 6px, so a
  // tap still opens the panel or presses the close button.
  function draggable(handle, start, move) {
    let drag = null;
    const state = { endedAt: 0 };
    handle.addEventListener('pointerdown', event => {
      if (event.button !== 0 || event.target.closest('.ask-close')) return;
      drag = { x: event.clientX, y: event.clientY, id: event.pointerId, moved: false, from: null };
    });
    handle.addEventListener('pointermove', event => {
      if (!drag || event.pointerId !== drag.id) return;
      const dx = event.clientX - drag.x, dy = event.clientY - drag.y;
      if (!drag.moved) {
        if (Math.abs(dx) + Math.abs(dy) < 6) return;
        drag.moved = true;
        drag.from = start();
        try { handle.setPointerCapture(event.pointerId); } catch (e) { /* already released */ }
        document.documentElement.classList.add('ask-dragging');
      }
      event.preventDefault();
      move(drag.from, dx, dy);
    });
    const finish = event => {
      if (!drag || event.pointerId !== drag.id) return;
      const moved = drag.moved;
      drag = null;
      if (!moved) return;
      document.documentElement.classList.remove('ask-dragging');
      state.endedAt = Date.now();
      savePos();
    };
    handle.addEventListener('pointerup', finish);
    handle.addEventListener('pointercancel', finish);
    return state;
  }
  const fabDrag = draggable(fab, () => fab.getBoundingClientRect(), (r, dx, dy) => {
    const vw = window.innerWidth, vh = window.innerHeight;
    pos.fab = {
      x: clampTo(r.left + dx, EDGE, vw - r.width - EDGE) / vw,
      y: clampTo(r.top + dy, EDGE, vh - r.height - EDGE) / vh
    };
    placeFab();
  });
  const head = panel.querySelector('.ask-head');
  draggable(head, () => panel.getBoundingClientRect(), (r, dx, dy) => {
    const vw = window.innerWidth, vh = window.innerHeight;
    pos.panel = {
      x: clampTo(r.left + dx, EDGE, vw - r.width - EDGE) / vw,
      // Stop when the header reaches the top, rather than squashing the panel.
      b: clampTo(r.bottom + dy, Math.min(vh - EDGE, EDGE + r.height), vh - EDGE) / vh
    };
    placePanel();
  });
  head.addEventListener('dblclick', event => {
    if (event.target.closest('.ask-close')) return;
    pos = {};
    savePos();
    placePanel();
    placeFab();
  });
  window.addEventListener('resize', () => { placeFab(); if (!panel.hidden) placePanel(); });
  // The map and its key are drawn after this, and move when the header or the card changes size.
  if (window.ResizeObserver) {
    const watch = new ResizeObserver(placeFab);
    for (const el of document.querySelectorAll('.stage,#map-key,.home-lead,.title-block,#home-front-top')) watch.observe(el);
  }
  placeFab();

  function say(cls, html) {
    const p = document.createElement('div');
    p.className = 'ask-msg ' + cls;
    p.innerHTML = html;
    log.appendChild(p);
    return p;
  }
  function storyText(story) {
    return storyParagraphs(story).slice(0, 2).join(' ').slice(0, 1400);
  }
  // The AI answer, with each [n] turned into a link to the story it came from.
  function answerHtml(text, sources) {
    return String(text).split(/\n{2,}|\n/).filter(Boolean).map(p => '<p>' + escapeHtml(p).replace(/\[(\d+)\]/g, (m, n) => {
      const src = sources[Number(n) - 1];
      if (!src) return '';
      const label = escapeHtml(src.headline);
      return src.key
        ? '<button type="button" class="ask-cite ask-story-cite" data-key="' + escapeHtml(src.key) + '" title="' + label + '" aria-label="Source: ' + label + '">' + n + '</button>'
        : '<a class="ask-cite" href="' + escapeHtml(src.url) + '" title="' + label + '" aria-label="Source: ' + label + '">' + n + '</a>';
    }) + '</p>').join('');
  }
  async function written(bubble, question, res, sources, pick) {
    const fresh = freshDay();
    const status = document.createElement('p');
    status.className = 'ask-writing';
    status.textContent = AT('writing', 'Writing an answer from these stories\u2026');
    // With a long list, the Worker does three things before it writes: the model picks the
    // stories that answer the question, the Worker reads those in full, then the model
    // writes. Show those steps as they happen instead of one line (Dec 2026); the timing
    // is the usual one, the order is the real one. Languages without the step labels keep
    // the single line.
    const stepTimers = [];
    const pool = sources.length;
    if (pick && (!LANG || (LANG.app && LANG.app['ask.stepRead']))) {
      const steps = [
        AT('stepRead', 'Reading {n} headlines').replace('{n}', String(pool)),
        AT('stepPick', 'Choosing the stories that answer it'),
        AT('stepFull', 'Reading those stories in full'),
        AT('stepWrite', 'Writing the answer')
      ];
      status.classList.add('ask-steps');
      status.innerHTML = steps.map((s, i) => '<span class="ask-step' + (i ? '' : ' on') + '">' + escapeHtml(s) + '</span>').join('');
      const els = status.querySelectorAll('.ask-step');
      [1500, 3200, 5200].forEach((ms, i) => stepTimers.push(setTimeout(() => {
        els[i].classList.remove('on'); els[i].classList.add('done'); els[i + 1].classList.add('on');
      }, ms)));
    }
    bubble.insertBefore(status, bubble.firstChild);
    let data = null;
    try {
      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), 30000);
      const r = await fetch(ENDPOINT, {
        method: 'POST',
        signal: controller.signal,
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          question,
          history: history.slice(-2),
          lang: LANG ? LANG.code : 'en',
          // The day whose stories are today's news, when it is the reader's today (freshDay).
          edition: fresh.today ? fresh.day : '',
          pick: !!pick,
          // A question with no country, topic or subject of its own: the list is the paper's
          // ranking, and the Worker answers from its top stories.
          broad: !!pick && !res.codes.length && !res.topics.length && !res.words.length,
          stories: sources.map((s, i) => ({ country: s.country, date: String(s.date || '').slice(0, 10), headline: s.headline,
            dek: i < 10 ? s.dek : String(s.dek || '').slice(0, 200), text: i < 10 ? s.text || '' : '', url: s.url || '', ed: s.ed === true && fresh.today }))
        })
      });
      clearTimeout(timer);
      data = await r.json().catch(() => null);
      if (!r.ok) data = { busy: r.status === 429, message: data && data.message };
    } catch { data = null; }
    stepTimers.forEach(clearTimeout);
    status.classList.remove('ask-steps');
    // The Worker chose some of the list and numbered them 1, 2, 3 ("used"): those are the
    // answer's sources, and a follow-up question goes back to them.
    if (data && Array.isArray(data.used)) {
      const chosen = data.used.map(i => sources[i]).filter(Boolean);
      if (chosen.length === data.used.length) { sources = chosen; lastSources = chosen; }
    }
    if (data && (data.answer || data.background)) {
      const box = document.createElement('div');
      box.className = 'ask-answer';
      // Background is the AI's general knowledge, not our reporting, and is labelled so.
      const bg = data.background ? '<p class="ask-bg"><span class="ask-bg-label">' +
        escapeHtml(AT('bgLabel', 'Background · general knowledge, not our reporting')) + '</span>' + escapeHtml(data.background) + '</p>' : '';
      // How the sources were found, when the model chose them from a long list.
      const chose = pick && Array.isArray(data.used) && data.used.length && (!LANG || (LANG.app && LANG.app['ask.chose']))
        ? AT('chose', 'Chose {k} of {n} stories.').replace('{k}', String(data.used.length)).replace('{n}', String(pool)) + ' ' : '';
      box.innerHTML = answerHtml(data.answer || '', sources) + bg +
        '<p class="ask-note">' + escapeHtml(chose) + escapeHtml(AT('answerNote', 'Written by AI from the stories numbered here. Figures are checked against them; tap a number to read the story.')) + '</p>';
      status.replaceWith(box);
      history.push({ q: question, a: (data.answer || data.background).replace(/\s*\[\d+\]/g, '') });
      if (history.length > 4) history.shift();
    } else {
      status.textContent = data && data.busy ? (LANG ? AT('busy', '') : data.message || 'Too many questions just now. Here are the stories.')
        : AT('noAnswer', 'No written answer this time. The stories below are what we have.');
      status.classList.add('ask-writing-off');
    }
    const asked = bubble.previousElementSibling;
    if (asked) log.scrollTop = Math.max(0, asked.offsetTop - log.offsetTop - 8);
  }
  // query: what to search for, when it differs from what the reader sees (a chip shows
  // "Biashara na masoko" and searches "Business and markets").
  async function reply(question, query) {
    const asked = say('ask-me', escapeHtml(question));
    // The stories' paragraphs load only once a reader shows intent (loadDeferredHalf). An
    // early question got headlines alone and the model said it could not answer (2 Dec
    // 2026 test), so wait for them, at most 5 seconds, before searching and asking.
    if (!window.ASJ_FULL_LOADED && window.ASJ_LOAD_FULL) {
      await Promise.race([window.ASJ_LOAD_FULL(), new Promise(done => setTimeout(done, 5000))]);
    }
    const res = answer(query || question);
    const shown = res.hits.slice(0, 5);
    const archiveList = await loadArchive();
    const archiveMatches = archiveHits(archiveList, res);
    const earlier = archiveMatches.slice(0, 4);
    // The English lead names the words it matched; in another language a plain line.
    const lead = !LANG ? res.lead
      : shown.length || earlier.length ? AT('found', 'Stories on this:') : AT('none', 'Nothing in this edition matches. Try a country or a topic.');
    let html = '<p>' + escapeHtml(lead) + '</p>';
    if (shown.length) {
      html += '<ol class="ask-list">' + shown.map(it =>
        '<li><button type="button" class="ask-story" data-key="' + escapeHtml(it.key) + '">' + escapeHtml(it.story.headline) + '</button>' +
        '<span class="ask-meta">' + escapeHtml([localCountry(it.code), it.topic === 'News' ? '' : localTopic(it.topic), shortDay(it.date)].filter(Boolean).join(' \u00b7 ')) + '</span></li>'
      ).join('') + '</ol>';
    }
    if (earlier.length) {
      const head = LANG ? AT('earlier', 'Earlier:') : 'Earlier' + (shown.length ? '' : ' in the last 30 days') + ':';
      html += '<p class="ask-earlier-head">' + escapeHtml(head) + '</p><ol class="ask-list">' + earlier.map(x =>
        '<li><a class="ask-story" href="' + escapeHtml(x.own ? x.own.u : x.url) + '"' + (LANG && !x.own ? ' lang="en"' : '') + '>' + escapeHtml(x.own ? x.own.h : x.headline) + '</a>' +
        '<span class="ask-meta">' + escapeHtml([localCountry(x.code), shortDay(x.date)].filter(Boolean).join(' \u00b7 ')) + '</span></li>'
      ).join('') + '</ol>';
    }
    const more = [];
    if (res.hits.length > shown.length) more.push('<button type="button" class="ask-link" data-wire="' + escapeHtml(res.wireQuery) + '" data-topic="' + escapeHtml(res.wireTopic) + '">' + escapeHtml(AT('wire', 'More in the Wire')) + '</button>');
    if (res.markets && !LANG) more.push('<a class="ask-link" href="/markets/">Stock markets and currencies</a>');
    if (res.codes.length === 1) more.push('<button type="button" class="ask-link" data-country="' + escapeHtml(res.codes[0]) + '">' + escapeHtml(LANG ? localCountry(res.codes[0]) + ' \u2192' : COUNTRY_INFO[res.codes[0]].name + '\u2019s page') + '</button>');
    if (!shown.length && !earlier.length && !LANG) more.push('<span class="ask-hint">Try a country, a capital or a topic below.</span>');
    if (more.length) html += '<p class="ask-more">' + more.join('') + '</p>';
    const bubble = say('ask-them', html);
    // The question goes to the top of the log, so the answer under it reads from its start.
    log.scrollTop = Math.max(0, asked.offsetTop - log.offsetTop - 8);
    if (!ENDPOINT) return;
    // What the model reads: the edition's matches with their opening paragraphs, then the
    // last 30 days. A follow-up that matches nothing ("why does that matter?") keeps the
    // stories of the question before it.
    // A narrow match ("Nigeria economy" found 2 stories on 2 Dec 2026) leaves the model
    // little to work with, so the named countries' other stories go along as context too.
    // A question naming a country or topic sends what was found for it even when not every
    // word matched; only a bare follow-up ("why?") reuses the stories before it. (2 Dec
    // 2026: "Who won the election in Tanzania?" was sent the Nigeria stories of the
    // question before and the model said it could not answer.)
    const named = res.codes.length > 0 || res.topics.length > 0;
    let context = res.matched || named ? shown.slice() : [];
    if (context.length && res.codes.length && context.length < 6) {
      const have = new Set(context.map(it => it.key));
      context = context.concat(buildIndex().filter(it => res.codes.includes(it.code) && !have.has(it.key)).slice(0, 6 - context.length));
    }
    // Each story goes with the address of its own page, so the Worker can read the full
    // text of one it chooses (only the first few carry their text from here).
    const fresh = freshDay();
    const fromEdition = (it, withText) => ({
      key: it.key, url: it.story.slug ? (it.story.langPage && LANG ? '/' + LANG.path : '') + '/' + it.code + '/' + it.story.slug + '/' : '',
      country: it.country, date: it.date, headline: it.story.headline, dek: it.story.dek || '', text: withText ? storyText(it.story) : '', ed: fresh.isNew(it.date)
    });
    const fromArchive = x => ({ url: x.url, country: x.country, date: x.date, headline: x.headline, dek: x.dek });
    let sources = context.map(it => fromEdition(it, true)).concat(earlier.map(fromArchive));
    const followUp = !sources.length && history.length && !named && lastSources.length;
    if (followUp) sources = lastSources;
    if (!sources.length) sources = shown.map(it => fromEdition(it, true));
    sources = sources.slice(0, 9);
    // The model chooses from a longer list (2 Dec 2026, the owner's choice): the keyword
    // matches above first, then the rest of what might bear on the question - more matches
    // from today and the last 30 days, the named countries' and topics' other stories, and
    // the edition's top stories - up to 80, headline and summary only. A question worded
    // differently from its story ("fuel" for "petrol") then still finds it.
    let pick = false;
    if (!followUp) {
      const pool = sources.slice();
      const have = new Set(pool.map(s => s.headline));
      const add = s => { if (pool.length < 80 && s.headline && !have.has(s.headline)) { have.add(s.headline); pool.push(s); } };
      const all = buildIndex();
      res.hits.slice(0, 30).forEach(it => add(fromEdition(it, false)));
      archiveMatches.slice(0, 25).forEach(x => add(fromArchive(x)));
      if (res.codes.length) {
        all.filter(it => res.codes.includes(it.code)).slice(0, 25).forEach(it => add(fromEdition(it, false)));
        archiveList.filter(x => res.codes.includes(x.code)).sort((a, b) => b.date.localeCompare(a.date)).slice(0, 20).forEach(x => add(fromArchive(x)));
      }
      if (res.topics.length) all.filter(it => res.topics.includes(it.topic)).slice(0, 20).forEach(it => add(fromEdition(it, false)));
      all.forEach(it => add(fromEdition(it, false)));
      // "What is the top news today?" names nothing, so the Worker answers from the first
      // six: today's stories go first, still in the paper's order, and older ones after.
      if (!res.codes.length && !res.topics.length && !res.words.length && fresh.day) {
        pool.sort((a, b) => (fresh.isNew(b.date) ? 1 : 0) - (fresh.isNew(a.date) ? 1 : 0));
      }
      if (pool.length > 6) { sources = pool; pick = true; }
    }
    lastSources = sources;
    written(bubble, question, res, sources, pick);
  }
  function fillChips() {
    // The countries with the most in this edition, so every chip has an answer.
    const counts = Object.entries(AI_BRIEFS || {}).filter(([c, l]) => COUNTRY_INFO[c] && Array.isArray(l) && l.length)
      .sort((a, b) => b[1].length - a[1].length).slice(0, 3).map(([c]) => [COUNTRY_INFO[c].name, localCountry(c)]);
    // [what it searches, what the reader sees]
    const top = (LANG && LANG.app && LANG.app['Top stories']) || 'Top stories';
    const list = [['Top stories', top], ['Business and markets', AT('business', 'Business and markets')], ['Farming', AT('farming', 'Farming')]]
      .concat(counts, [['Health', localTopic('Health')], ['Tech', localTopic('Tech')]]);
    chips.innerHTML = list.map(([q, label]) => '<button type="button" class="ask-chip" data-q="' + escapeHtml(q) + '">' + escapeHtml(label) + '</button>').join('');
  }
  function open() {
    if (!panel.hidden) return;
    if (!log.childElementCount) {
      say('ask-them', ENDPOINT
        ? '<p>' + escapeHtml(AT('intro', 'Ask anything about Africa\u2019s news. I write a short answer from our stories of the last 30 days and link each one.')) + '</p>' +
          '<p class="ask-note">' + escapeHtml(AT('note', 'Answers are written by AI, so read the stories they cite. Questions go to an AI service; please leave out personal details.')) + '</p>'
        : '<p>Ask about a country, a topic or a person in the news. I answer from this edition\u2019s ' +
          buildIndex().length + ' stories and the last 30 days, written and checked by the desk, with a link to each one.</p>');
      fillChips();
      loadArchive();
    }
    panel.hidden = false;
    placePanel();
    fab.setAttribute('aria-expanded', 'true');
    document.documentElement.classList.add('ask-open');
    // A phone keyboard over an empty panel hides the chips; focus only with a real keyboard.
    if (window.matchMedia('(hover:hover) and (pointer:fine)').matches) input.focus();
  }
  function close() {
    if (panel.hidden) return;
    panel.hidden = true;
    fab.setAttribute('aria-expanded', 'false');
    document.documentElement.classList.remove('ask-open');
    placeFab();
    fab.focus();
  }
  fab.addEventListener('click', () => {
    if (Date.now() - fabDrag.endedAt < 400) return; // the end of a drag, not a tap
    if (panel.hidden) open(); else close();
  });
  panel.querySelector('.ask-close').addEventListener('click', close);
  document.addEventListener('keydown', event => {
    if (event.key !== 'Escape' || panel.hidden || document.querySelector('details.asj-info[open]')) return;
    // Over an open story the panel closes and the story stays; under one, it is the story's turn.
    const box = panel.getBoundingClientRect();
    if (storyReader?.classList.contains('open') && !panel.contains(document.elementFromPoint(box.left + box.width / 2, box.top + 30))) return;
    // One Escape shuts one thing: it used to shut this and the country behind it.
    event.stopImmediatePropagation();
    close();
  });
  form.addEventListener('submit', event => {
    event.preventDefault();
    const q = input.value.trim();
    if (!q) return;
    input.value = '';
    reply(q);
  });
  // "Ask the desk about this story" on a story page links here with ?ask=<headline> (Dec
  // 2026). Open the panel and ask about it once the page has settled, then take the
  // question out of the address so a reload or a shared link does not ask again.
  // "#ask" (the About page's "Ask a question") opens the panel with nothing asked.
  function askFromHash() {
    if (location.hash !== '#ask') return;
    window.history.replaceState(window.history.state, '', location.pathname + location.search);
    if (panel.hidden) setTimeout(open, 250);
  }
  window.addEventListener('hashchange', askFromHash);
  if (document.readyState === 'complete') askFromHash(); else window.addEventListener('load', askFromHash, { once: true });
  (function askFromLink() {
    let q = '';
    try { q = new URLSearchParams(location.search).get('ask') || ''; } catch {}
    q = q.replace(/\s+/g, ' ').trim().slice(0, 200);
    if (!q) return;
    try {
      const url = new URL(location.href);
      url.searchParams.delete('ask');
      window.history.replaceState(window.history.state, '', url.pathname + url.search + url.hash);
    } catch {}
    const go = () => { open(); reply('Tell me more about this story: ' + q, q); };
    if (document.readyState === 'complete') setTimeout(go, 300);
    else window.addEventListener('load', () => setTimeout(go, 300), { once: true });
  }());
  chips.addEventListener('click', event => {
    const chip = event.target.closest('.ask-chip');
    if (chip) reply(chip.textContent, chip.dataset.q);
  });
  log.addEventListener('click', event => {
    const story = event.target.closest('.ask-story[data-key], .ask-story-cite');
    if (story) { openRegisteredStory(story.dataset.key, story); return; }
    const wire = event.target.closest('[data-wire]');
    if (wire && window.__wireOpen) {
      close();
      window.__wireOpen(wire.dataset.topic || 'All', { focusSearch: false });
      const box = document.getElementById('wire-search-input');
      if (box) { box.value = wire.dataset.wire; box.dispatchEvent(new Event('input', { bubbles: true })); }
      return;
    }
    const country = event.target.closest('[data-country]');
    if (country && typeof openCountry === 'function') { close(); openCountry(country.dataset.country); }
  });
}());

// The strip under the map names the country first, then its capital. It used to list
// capitals alone in capitals (ABUJA, ACCRA...), so a reader had to know Kenya is Nairobi
// to find Kenya. Sorted by country.
const cities = Object.entries(COUNTRY_INFO)
  .map(([id, info]) => ({ name: String(info.name || id), city: String(info.capital || ''), id }))
  .sort((a, b) => a.name.localeCompare(b.name, 'en', { sensitivity: 'base' }) || a.id.localeCompare(b.id));

const tickerEl = document.getElementById('ticker');

/* Since iOS 26, Safari's address bar floats over the page: a 48px capsule above the home
   indicator. Safari ends the page's screen 16px above that capsule, so a one-screen page
   leaves an empty band there. Chrome, Firefox, the installed app and older iPhones end the
   page right at their own bar and need nothing. The band is known by its size: the screen
   less the status bar (47 to 68px, by model) less 98px. Safari's other two bar styles take
   more room and are left alone. */
function floatingBarGap(ua, installed, screenW, screenH, pageH) {
  const version = /iPhone/.test(ua) && /Safari\//.test(ua) && !/CriOS|FxiOS|EdgiOS|OPiOS|OPT\/|GSA\/|DuckDuckGo|YaBrowser|FBAN|FBAV|Instagram/.test(ua) && /Version\/(\d+)/.exec(ua);
  if (!version || Number(version[1]) < 26 || installed || screenW > screenH) return 0;
  const taken = screenH - pageH;
  return taken >= 138 && taken <= 172 ? 16 : 0;
}
function fitFloatingBar() {
  const root = document.documentElement, probe = document.createElement('div');
  // 100svh, not innerHeight: the latter changes while the bar shrinks and grows.
  probe.style.cssText = 'position:absolute;top:0;width:0;height:100vh;height:100svh;visibility:hidden';
  document.body.appendChild(probe);
  const gap = floatingBarGap(navigator.userAgent, navigator.standalone === true, screen.width, screen.height, probe.offsetHeight);
  probe.remove();
  root.style.setProperty('--bar-gap', gap + 'px');
  root.classList.toggle('bar-floats', gap > 0);
}
fitFloatingBar();
window.addEventListener('resize', fitFloatingBar);

function makeCountryButton(label, id) {
  const button = document.createElement('button');
  button.type = 'button';
  button.textContent = label;
  button.dataset.country = id;
  button.addEventListener('click', () => {
    if (isTouchLikePointer()) button.blur();
    openCountry(id, button);
  });
  return button;
}

function renderTicker() {
  const fragment = document.createDocumentFragment();
  for (let copy = 0; copy < 3; copy++) {
    const segment = document.createElement('div');
    segment.className = 'ticker-segment';
    if (copy > 0) segment.setAttribute('aria-hidden', 'true');
    for (const item of cities) {
      const button = makeCountryButton(item.name, item.id);
      if (item.city && item.city !== item.name) {
        button.textContent = '';
        const name = document.createElement('b');
        name.className = 'tk-name';
        name.textContent = item.name;
        const city = document.createElement('small');
        city.className = 'tk-city';
        city.textContent = item.city;
        button.append(name, city);
        button.setAttribute('aria-label', item.name + ', capital ' + item.city);
      }
      if (copy > 0) button.tabIndex = -1;
      segment.appendChild(button);
      const dot = document.createElement('span');
      dot.className = 'dot';
      dot.setAttribute('aria-hidden', 'true');
      dot.textContent = String.fromCharCode(183);
      segment.appendChild(dot);
    }
    fragment.appendChild(segment);
  }
  tickerEl.replaceChildren(fragment);
}

renderTicker();

/* The country strip moves by itself and can be moved by hand, on every screen size.
   It is driven by scrollLeft, not a CSS transform: iOS Safari dropped the ~25,000px
   composited layer a transform needs (an empty band where the strip should be), and a
   real scroller is what makes swipe, trackpad and shift-wheel work for free. Three
   identical copies sit side by side; the position is kept inside the middle copy, so a
   wrap moves by exactly one copy's width and looks like nothing happened. Any touch,
   wheel, drag, hover or keyboard focus pauses it; it resumes a few seconds after.
   With reduced motion it never moves by itself but still scrolls. */
const cityTicker = (function cityTickerScroller() {
  const wrap = tickerEl && tickerEl.closest('.ticker-wrap');
  if (!wrap) return null;
  document.documentElement.classList.add('ticker-js');
  const reduce = window.matchMedia('(prefers-reduced-motion: reduce)');
  const SPEED = 34;          // px per second: calm, readable
  const RESUME_MS = 3000;    // after the last touch, wheel or drag
  let last = 0, pos = 0, raf = 0, pausedUntil = 0, hovering = false, focused = false, set = -1;
  let drag = null, dragMoved = false;
  const seg = () => { const s = tickerEl.querySelector('.ticker-segment'); return s ? s.getBoundingClientRect().width : 0; };
  function wrapInto(x) {
    const w = seg();
    if (!w) return x;
    while (x < w) x += w;
    while (x >= 2 * w) x -= w;
    return x;
  }
  function setScroll(x) { set = Math.round(x); wrap.scrollLeft = x; }
  function hold(ms) { pausedUntil = Math.max(pausedUntil, performance.now() + (ms == null ? RESUME_MS : ms)); }
  function moving() { return !reduce.matches && !hovering && !focused && !drag && !document.hidden && performance.now() >= pausedUntil; }
  function step(now) {
    raf = 0;
    const dt = last ? Math.min(0.1, (now - last) / 1000) : 0; last = now;
    if (wrap.offsetParent !== null && moving()) {
      pos = wrapInto(pos + SPEED * dt);
      setScroll(pos);
    }
    raf = requestAnimationFrame(step);
  }
  function start() { if (!raf) { last = 0; raf = requestAnimationFrame(step); } }
  // The reader's own scrolling: follow it, and keep it inside the middle copy once it
  // settles (or at once when it nears either end, so a long fling never hits a wall).
  let settle = 0;
  wrap.addEventListener('scroll', () => {
    const x = wrap.scrollLeft;
    if (Math.abs(x - set) <= 2) return; // our own step
    hold();
    pos = x;
    const w = seg(), max = wrap.scrollWidth - wrap.clientWidth;
    if (w && (x < w * 0.25 || x > max - w * 0.25)) { pos = wrapInto(x); setScroll(pos); }
    clearTimeout(settle);
    settle = setTimeout(() => { if (!drag) { const y = wrapInto(wrap.scrollLeft); if (Math.abs(y - wrap.scrollLeft) > 1) { pos = y; setScroll(y); } else pos = wrap.scrollLeft; } }, 180);
  }, { passive: true });
  wrap.addEventListener('touchstart', () => hold(), { passive: true });
  wrap.addEventListener('touchmove', () => hold(), { passive: true });
  wrap.addEventListener('touchend', () => hold(), { passive: true });
  // A mouse wheel turned over the strip moves it sideways (the page itself never scrolls).
  wrap.addEventListener('wheel', event => {
    hold();
    if (event.shiftKey || Math.abs(event.deltaX) >= Math.abs(event.deltaY)) return; // trackpad or shift-wheel: native
    const unit = event.deltaMode === 1 ? 32 : event.deltaMode === 2 ? wrap.clientWidth : 1;
    pos = wrapInto(wrap.scrollLeft + event.deltaY * unit);
    setScroll(pos);
    event.preventDefault();
  }, { passive: false });
  // Drag with a mouse; a drag is not a click on the country under the pointer.
  wrap.addEventListener('pointerdown', event => {
    hold();
    if (event.pointerType !== 'mouse' || event.button !== 0) return;
    drag = { x: event.clientX, left: wrap.scrollLeft, id: event.pointerId };
    dragMoved = false;
  });
  window.addEventListener('pointermove', event => {
    if (!drag || event.pointerId !== drag.id) return;
    const dx = event.clientX - drag.x;
    if (!dragMoved && Math.abs(dx) < 5) return;
    if (!dragMoved) { dragMoved = true; wrap.classList.add('is-dragging'); try { wrap.setPointerCapture(drag.id); } catch {} }
    pos = drag.left - dx;
    setScroll(pos);
    const w = seg();
    if (w && (pos < w * 0.25 || pos > wrap.scrollWidth - wrap.clientWidth - w * 0.25)) { const y = wrapInto(pos); drag.left += y - pos; pos = y; setScroll(y); }
  });
  const endDrag = () => { if (!drag) return; drag = null; wrap.classList.remove('is-dragging'); pos = wrapInto(wrap.scrollLeft); setScroll(pos); hold(); };
  window.addEventListener('pointerup', endDrag);
  window.addEventListener('pointercancel', endDrag);
  wrap.addEventListener('click', event => { if (dragMoved) { event.preventDefault(); event.stopPropagation(); dragMoved = false; } }, true);
  wrap.addEventListener('dragstart', event => event.preventDefault());
  // A desktop pointer resting on the strip holds it still so a name can be clicked.
  // (pointer events with a mouse only: iOS fakes mouseenter on a tap and never leaves.)
  wrap.addEventListener('pointerenter', event => { if (event.pointerType === 'mouse') hovering = true; });
  wrap.addEventListener('pointerleave', event => { if (event.pointerType === 'mouse') { hovering = false; hold(1200); } });
  // Keyboard: a focused country stays on screen while the reader tabs along.
  wrap.addEventListener('focusin', event => {
    if (event.target.matches && event.target.matches(':focus-visible')) focused = true;
  });
  wrap.addEventListener('focusout', () => { focused = false; pos = wrap.scrollLeft; hold(1500); });
  function place() { const w = seg(); if (w) { pos = wrapInto(Math.max(w, pos)); setScroll(pos); } }
  window.addEventListener('resize', () => requestAnimationFrame(place));
  document.fonts?.ready?.then(place);
  place();
  start();
  return { resume() { focused = false; hovering = false; pausedUntil = 0; } };
}());

// Every few seconds, ping the map country whose capital is currently centered in the ticker.
// Skipped when reduced motion is preferred, the tab is hidden, or the landing map isn't visible.
setInterval(() => {
  if (typeof assemblyDone === 'undefined' || !assemblyDone) return;
  if (document.hidden || !canvas.offsetParent) return;
  if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
  if (countryView.classList.contains('open')) return;
  const wrap = tickerEl.closest('.ticker-wrap');
  const wrapRect = wrap.getBoundingClientRect();
  if (wrapRect.bottom < 0 || wrapRect.top > window.innerHeight) return;
  const centerX = wrapRect.left + wrapRect.width / 2;
  let best = null, bestDist = Infinity;
  for (const b of tickerEl.querySelectorAll('button')) {
    const r = b.getBoundingClientRect();
    if (r.right < wrapRect.left || r.left > wrapRect.right) continue;
    const d = Math.abs((r.left + r.right) / 2 - centerX);
    if (d < bestDist) { bestDist = d; best = b; }
  }
  if (best && best.dataset.country) pingCountry(best.dataset.country);
}, 3200);

// Automatic FX: render immediately from the last successful response (or a dated
// bundled snapshot), then refresh in the background without user action.
(function(){
  const wrap = document.getElementById('fx-wrap');
  const el = document.getElementById('fx-ticker');
  const canRenderFxTicker = !!(wrap && el);
  const CACHE_KEY = 'african-street-journal:fx-usd:v1';
  const FALLBACK_AT = '2026-06-18T00:02:31Z';
  const FALLBACK_RATES = {
    AOA:923.963468,BIF:2989.610698,BWP:13.542717,CDF:2314.642628,CVE:95.446373,DJF:177.721,
    DZD:133.117006,EGP:49.929933,ERN:15,ETB:158.913142,GHS:11.170945,GMD:74.220379,
    GNF:8763.955021,KES:129.48044,KMF:425.851697,LRD:182.009482,LSL:16.285485,
    LYD:6.36707,MAD:9.239439,MGA:4193.18643,MRU:39.929644,MUR:47.227176,
    MWK:1740.048288,MZN:63.686147,NAD:16.285485,NGN:1359.172299,RWF:1467.154455,
    SCR:14.374903,SDG:544.13333,SLE:24.756356,SOS:571.750599,SSP:4706.441775,
    STN:21.20742,SZL:16.285485,TND:2.918677,TZS:2621.190557,UGX:3649.868852,
    XAF:567.802263,XOF:567.802263,ZAR:16.285941,ZMW:17.785031,ZWG:26.7699
  };
  const WANT = [
    ['NGN','Nigeria'],['ZAR','South Africa'],['EGP','Egypt'],['KES','Kenya'],['GHS','Ghana'],
    ['MAD','Morocco'],['XOF','West Africa'],['XAF','Central Africa'],['TZS','Tanzania'],['UGX','Uganda'],
    ['ETB','Ethiopia'],['DZD','Algeria'],['TND','Tunisia'],['ZMW','Zambia'],['MUR','Mauritius'],
    ['BWP','Botswana'],['RWF','Rwanda'],['MZN','Mozambique']
  ];
  const fmt = n => formatFxRate(n);
  function applySnapshot(rates, updatedAt, source) {
    if (!rates || typeof rates !== 'object') return;
    window.__FX = rates;
    window.__FX_AT = updatedAt || '';
    window.__FX_SOURCE = source;
    document.dispatchEvent(new CustomEvent('fx-ready'));
  }
  let cached = null;
  try { cached = JSON.parse(localStorage.getItem(CACHE_KEY) || 'null'); } catch {}
  if (cached?.rates && cached.updatedAt) applySnapshot(cached.rates, cached.updatedAt, 'cached');
  else applySnapshot(FALLBACK_RATES, FALLBACK_AT, 'fallback');
  // The desk saves the day's rates in data/fx-history.json, which is far fresher than the
  // built-in fallback. Use its newest day until (or unless) the live rate arrives.
  if (!cached?.rates) document.addEventListener('DOMContentLoaded', () => {
    const trend = window.ASJ_FX_TREND;
    if (!trend) return;
    trend.load('/').then(h => {
      if (!h || window.__FX_SOURCE !== 'fallback' || !Array.isArray(h.days) || !h.days.length || !h.rates) return;
      const last = h.days.length - 1, rates = {};
      Object.keys(h.rates).forEach(c => { const v = h.rates[c]?.[last]; if (Number.isFinite(v) && v > 0) rates[c] = v; });
      if (Object.keys(rates).length > 20) applySnapshot(Object.assign({}, FALLBACK_RATES, rates), h.days[last] + 'T00:00:00Z', 'history');
    });
  }, { once: true });

  // One live refresh every six hours is enough for a reference-rate tool. Previously every
  // page view called the API even when a minute-old successful response was already cached.
  const cachedAt = Date.parse(cached?.savedAt || '');
  if (cached?.rates && Number.isFinite(cachedAt) && Date.now() - cachedAt < 6 * 60 * 60 * 1000) return;

  fetch('https://open.er-api.com/v6/latest/USD', { cache: 'no-store' })
    .then(r => r.ok ? r.json() : Promise.reject())
    .then(d => {
      const rates = d && d.rates; if (!rates) return;
      const updatedAt = d.time_last_update_utc || new Date().toISOString();
      applySnapshot(rates, updatedAt, 'live');
      try { localStorage.setItem(CACHE_KEY, JSON.stringify({ rates, updatedAt, savedAt:new Date().toISOString() })); } catch {}
      if (!canRenderFxTicker) return;
      const items = WANT.filter(([c]) => rates[c]).map(([c, name]) => ({ pair: 'USD/' + c, rate: fmt(rates[c]) }));
      if (!items.length) return;
      const frag = document.createDocumentFragment();
      for (let copy = 0; copy < 3; copy++){
        const seg = document.createElement('div');
        seg.className = 'ticker-segment';
        if (copy > 0) seg.setAttribute('aria-hidden', 'true');
        const lead = document.createElement('span'); lead.className = 'fx-lead'; lead.textContent = 'FX · USD'; seg.appendChild(lead);
        for (const it of items){
          const span = document.createElement('span'); span.className = 'fx-item';
          span.innerHTML = '<span class="fx-pair">' + it.pair + '</span><span class="fx-rate">' + it.rate + '</span>';
          seg.appendChild(span);
          const dot = document.createElement('span'); dot.className = 'dot'; dot.setAttribute('aria-hidden','true'); dot.textContent = String.fromCharCode(183);
          seg.appendChild(dot);
        }
        frag.appendChild(seg);
      }
      el.replaceChildren(frag);
      wrap.hidden = false;
    })
    .catch(() => {
      // The cached or bundled snapshot has already rendered.
    });
})();

const canvas = document.getElementById('map');
const ctx = canvas.getContext('2d');
const tooltip = document.getElementById('tooltip');
const FRONT_GREEN = getComputedStyle(document.documentElement).getPropertyValue('--map-green').trim() || '#439447';

// Line widths are set for the screen's pixel ratio (HAIR); the backing store's own
// resolution, dpr, is cut to the map's size on screen once it is laid out
// (fitMapResolution).
const SCREEN_DPR = Math.min(3, window.devicePixelRatio || 1);
let dpr = SCREEN_DPR;
canvas.width = 1000 * dpr;
canvas.height = 1001 * dpr;
ctx.scale(dpr, dpr);

const paths = drawableCountries.map(country => ({
  id: country.id,
  info: country.info,
  d: country.d,
  shape: new Path2D(country.d),
  sx: country.sx,
  sy: country.sy,
  delay: country.delay,
  dur: country.dur,
  cx: country.cx,
  cy: country.cy,
  bbox: pathBounds(country.d)
}));

const LAKES = window.UNITED_AFRICA_DATA && window.UNITED_AFRICA_DATA.lakes ? new Path2D(window.UNITED_AFRICA_DATA.lakes) : null;
const pathById = Object.fromEntries(paths.map(path => [path.id, path]));
function pathBounds(d) {
  const nums = d.match(/-?\d+(?:\.\d+)?/g)?.map(Number) || [];
  let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
  for (let i = 0; i < nums.length - 1; i += 2) {
    const x = nums[i], y = nums[i + 1];
    if (!Number.isFinite(x) || !Number.isFinite(y)) continue;
    minX = Math.min(minX, x);
    minY = Math.min(minY, y);
    maxX = Math.max(maxX, x);
    maxY = Math.max(maxY, y);
  }
  return { minX, minY, maxX, maxY, width: maxX - minX, height: maxY - minY };
}

const easeOut = t => 1 - Math.pow(1 - t, 3);

// Island nations are 1-3px paths on the continental map — invisible and untappable. Each gets
// a ringed, tagged marker sharing the country's hover/click behavior via a forgiving hit radius.
const ISLAND_MARKERS = { cv: { tag: 'CPV', side: 'below' }, st: { tag: 'STP', side: 'left' }, km: { tag: 'COM', side: 'right', prefer: ['right','above','below'] }, sc: { tag: 'SYC', side: 'above' }, mu: { tag: 'MUS', side: 'below' } };
const islandHitTargets = Object.keys(ISLAND_MARKERS)
  .map(id => {
    const idx = paths.findIndex(p => p.id === id);
    if (idx < 0 || !paths[idx].bbox) return null;
    const b = paths[idx].bbox;
    // Clamp into the canvas (Mauritius' path center sits at x~1014, past the 1000px edge) and
    // flip the tag inward near the borders so it can never render off-canvas.
    const cx = Math.max(18, Math.min(982, (b.minX + b.maxX) / 2));
    const cy = Math.max(18, Math.min(983, (b.minY + b.maxY) / 2));
    let side = ISLAND_MARKERS[id].side;
    if (side === 'left' && cx < 60) side = 'right';
    if (side === 'right' && cx > 940) side = 'left';
    return { id, idx, cx, cy, side };
  })
  .filter(Boolean);

// Mainland micro-states (Gambia, Djibouti, Eswatini...) are near-invisible tap targets on
// phones; give them the same forgiving hit treatment as the island markers.
const microHitTargets = paths
  .map((p, idx) => ({ p, idx }))
  .filter(({ p }) => p.bbox && !ISLAND_MARKERS[p.id] && (p.bbox.width * p.bbox.height) < 620)
  .map(({ p, idx }) => ({ idx, cx: (p.bbox.minX + p.bbox.maxX) / 2, cy: (p.bbox.minY + p.bbox.maxY) / 2 }));

// The ocean wash is identical every frame, so it is painted once to an offscreen canvas
// and blitted. Rebuilding two radial gradients 60 times a second was most of the
// landing page's main-thread time on a throttled Android profile.
let oceanLayer = null;
// The map is drawn on a canvas, so it reads the theme itself (styles.css --map-*).
const mapLight = () => document.documentElement.getAttribute('data-theme') === 'light';
const mapVar = (name, fallback) => getComputedStyle(document.documentElement).getPropertyValue(name).trim() || fallback;
function ensureOceanLayer() {
  if (oceanLayer) return;
  oceanLayer = document.createElement('canvas');
  oceanLayer.width = 1000 * dpr; oceanLayer.height = 1001 * dpr;
  const off = oceanLayer.getContext('2d');
  off.scale(dpr, dpr);
  paintOcean(off);
}
function drawOcean(elapsed) {
  const alpha = Math.min(1, elapsed / 1.2);
  if (alpha === 0) return;
  ensureOceanLayer();
  ctx.save();
  ctx.globalAlpha = alpha;
  ctx.drawImage(oceanLayer, 0, 0, 1000, 1001);
  ctx.restore();
}
function paintOcean(ctx) {
  ctx.save();
  // Deep-water wash that fades to transparent — no hard rectangle seam against the page.
  const wash = ctx.createRadialGradient(500, 480, 60, 500, 480, 640);
  const light = mapLight();
  wash.addColorStop(0, light ? 'rgba(120,150,128,0.16)' : 'rgba(22,30,24,0.5)');
  wash.addColorStop(0.55, light ? 'rgba(120,150,128,0.08)' : 'rgba(13,18,15,0.34)');
  wash.addColorStop(1, 'rgba(10,12,10,0)');
  ctx.fillStyle = wash;
  ctx.fillRect(0, 0, 1000, 1001);
  // Whisper of a graticule.
  ctx.strokeStyle = 'rgba(133,166,140,0.05)';
  ctx.lineWidth = 0.7;
  ctx.beginPath();
  for (let x = 83; x < 1000; x += 83.4) { ctx.moveTo(x, 0); ctx.lineTo(x, 1001); }
  for (let y = 83; y < 1001; y += 83.4) { ctx.moveTo(0, y); ctx.lineTo(1000, y); }
  ctx.stroke();
  // Erase wash + grid toward the edges so nothing hard-stops at the canvas border. The fade must
  // COMPLETE inside the nearest canvas edge (~480px from center) or the leftover tint paints a
  // visible rectangle around the continent.
  const fade = ctx.createRadialGradient(500, 480, 320, 500, 480, 470);
  fade.addColorStop(0, 'rgba(0,0,0,0)');
  fade.addColorStop(1, 'rgba(0,0,0,1)');
  ctx.globalAlpha = 1;
  ctx.globalCompositeOperation = 'destination-out';
  ctx.fillStyle = fade;
  ctx.fillRect(0, 0, 1000, 1001);
  ctx.restore();
}


// Island tags are placed, not hard-coded: each candidate side (and a farther ring of
// fallbacks with a leader line) is tested against every country path and every other
// marker/tag, so a tag never sits on a coast (Comoros' old left-hand tag touched
// Mozambique) at any width. Cached per layout because the answer only changes on resize.
const labelProbeCtx = document.createElement('canvas').getContext('2d');
let islandLabelCache = { key: '', map: {} };
// Visible window in map units. On phones the canvas overflows the screen, so a tag inside
// the canvas can still be off-screen (SYC was cut to 'SY'). layoutPhoneMap narrows this.
let islandLabelBounds = { x0: 4, x1: 996 };
function islandLabelRect(t, side, dist, w, h) {
  const vert = side === 'above' || side === 'below';
  // A tag above/below a ring docked at the canvas edge slides inward to stay readable
  // (the canvas clips anything past its edge, which cut 'CPV' to 'PV' on small maps).
  const x = vert ? Math.max(islandLabelBounds.x0 + w / 2 + 1, Math.min(islandLabelBounds.x1 - w / 2 - 1, t.cx)) : t.cx + (side === 'left' ? -dist : dist);
  const y = t.cy + (side === 'below' ? dist : side === 'above' ? -dist : 0);
  const align = vert ? 'center' : (side === 'left' ? 'right' : 'left');
  const x0 = align === 'center' ? x - w / 2 : align === 'right' ? x - w : x;
  return { x, y, align, side, dist, r: { x0, y0: y - h / 2, x1: x0 + w, y1: y + h / 2 } };
}
function rectHitsLand(r, pad) {
  const xs = [], ys = [];
  for (let i = 0; i <= 6; i++) xs.push(r.x0 - pad + (r.x1 - r.x0 + 2 * pad) * i / 6);
  for (let i = 0; i <= 3; i++) ys.push(r.y0 - pad + (r.y1 - r.y0 + 2 * pad) * i / 3);
  for (const p of paths) {
    const b = p.bbox;
    if (!b || r.x1 + pad < b.minX || r.x0 - pad > b.maxX || r.y1 + pad < b.minY || r.y0 - pad > b.maxY) continue;
    for (const x of xs) for (const y of ys) if (labelProbeCtx.isPointInPath(p.shape, x, y)) return true;
  }
  return false;
}
function rectsOverlap(a, b, pad) { return !(a.x1 + pad < b.x0 || b.x1 + pad < a.x0 || a.y1 + pad < b.y0 || b.y1 + pad < a.y0); }
function computeIslandLabels(u, ring, gap) {
  const map = {}, placed = [];
  const h = 9 * u, w = 3 * 8.5 * 0.62 * u; // three monospace glyphs
  // Other markers' rings are obstacles too.
  for (const o of islandHitTargets) placed.push({ x0: o.cx - ring, y0: o.cy - ring, x1: o.cx + ring, y1: o.cy + ring });
  const fits = (r, pad) => !(r.x0 < islandLabelBounds.x0 || r.x1 > islandLabelBounds.x1 || r.y0 < 4 || r.y1 > 997) &&
    !rectHitsLand(r, pad) && !placed.some(q => rectsOverlap(r, q, pad * 0.5));
  for (const t of islandHitTargets) {
    const base = ISLAND_MARKERS[t.id].prefer || [t.side];
    const sides = base.concat(['above', 'below', 'right', 'left'].filter(s => !base.includes(s)));
    let pick = null;
    // The four sides at three distances, first with a full margin and then a thinner one.
    for (const pad of [3 * u, 1.5 * u]) {
      for (const mult of [1, 1.8, 2.6]) {
        for (const side of sides) {
          const c = islandLabelRect(t, side, gap * mult, w, h);
          if (fits(c.r, pad)) { pick = c; break; }
        }
        if (pick) break;
      }
      if (pick) break;
    }
    // Still nothing: the nearest clear spot on a grid round the marker, tied by a leader.
    // On a short phone map (CI's 320x568 on 30 Oct 2026) Comoros had no clear side - the
    // Mozambique Channel on two, Madagascar below, the Seychelles ring above - and the old
    // fallback put "COM" on Madagascar. Open water lies diagonally off it.
    if (!pick) {
      let best = null;
      const step = h / 2;
      for (let gy = -12; gy <= 12; gy++) for (let gx = -12; gx <= 12; gx++) {
        const x = t.cx + gx * step, y = t.cy + gy * step, d = Math.hypot(x - t.cx, y - t.cy);
        if (d < gap || (best && d >= best.d)) continue;
        const r = { x0: x - w / 2, y0: y - h / 2, x1: x + w / 2, y1: y + h / 2 };
        if (fits(r, 0.5 * u)) best = { d, x, y, r };
      }
      if (best) {
        const vx = (best.x - t.cx) / best.d, vy = (best.y - t.cy) / best.d;
        const k = Math.min(Math.abs(vx) > 1e-6 ? (w / 2) / Math.abs(vx) : Infinity, Math.abs(vy) > 1e-6 ? (h / 2) / Math.abs(vy) : Infinity);
        pick = { x: best.x, y: best.y, align: 'center', side: 'free', dist: best.d, r: best.r, leader: true,
          lx0: t.cx + vx * (ring + u), ly0: t.cy + vy * (ring + u), lx1: best.x - vx * (k + 2 * u), ly1: best.y - vy * (k + 2 * u) };
        placed.push(pick.r);
        map[t.id] = pick;
        continue;
      }
    }
    if (!pick) pick = islandLabelRect(t, t.side, gap, w, h);
    pick.leader = pick.dist > gap * 1.05;
    if (pick.leader) {
      const vx = Math.sign(pick.x - t.cx) * (pick.side === 'left' || pick.side === 'right' ? 1 : 0);
      const vy = pick.side === 'below' ? 1 : pick.side === 'above' ? -1 : 0;
      pick.lx0 = t.cx + vx * (ring + 1 * u); pick.ly0 = t.cy + vy * (ring + 1 * u);
      pick.lx1 = pick.x - vx * (2 * u) - (vy ? 0 : 0); pick.ly1 = pick.y - vy * (h / 2 + 1.5 * u);
      if (vx) pick.lx1 = pick.side === 'left' ? pick.r.x1 + 2 * u : pick.r.x0 - 2 * u;
    }
    placed.push(pick.r);
    map[t.id] = pick;
  }
  return map;
}
function islandLabelPlacement(t, u, ring, gap) {
  const key = u.toFixed(3) + '|' + islandLabelBounds.x0.toFixed(1) + ',' + islandLabelBounds.x1.toFixed(1) + '|' + islandHitTargets.map(o => o.cx.toFixed(1) + ',' + o.cy.toFixed(1) + o.side).join(';');
  if (islandLabelCache.key !== key) islandLabelCache = { key, map: computeIslandLabels(u, ring, gap) };
  return islandLabelCache.map[t.id];
}
window.__islandLabels = () => islandLabelCache.map;

function drawIslandMarkers(elapsed) {
  const alpha = Math.max(0, Math.min(1, (elapsed - 2.4) / 0.8));
  if (alpha === 0) return;
  // Sizes are set in screen pixels, then converted to map units, so markers read the
  // same on a 360px phone and a 1440px desktop.
  const u = 1000 / (canvas.getBoundingClientRect().width || 1000);
  const ring = 6 * u, dot = 1.7 * u, gap = ring + 5 * u;
  ctx.save();
  ctx.translate(0.41, 2);
  ctx.globalAlpha = alpha;
  ctx.font = '600 ' + (8.5 * u).toFixed(1) + 'px ui-monospace, SFMono-Regular, Consolas, monospace';
  ctx.textBaseline = 'middle';
  for (const t of islandHitTargets) {
    const hovered = hoveredIdx === t.idx;
    ctx.beginPath();
    ctx.arc(t.cx, t.cy, ring, 0, Math.PI * 2);
    if (hovered) { ctx.fillStyle = 'rgba(88,178,92,0.18)'; ctx.fill(); }
    ctx.strokeStyle = hovered ? 'rgba(170,225,172,0.95)' : 'rgba(102,170,106,0.5)';
    ctx.lineWidth = (hovered ? 1.3 : 1) * u;
    ctx.stroke();
    ctx.beginPath();
    ctx.arc(t.cx, t.cy, dot, 0, Math.PI * 2);
    ctx.fillStyle = hovered ? '#bfe8c1' : '#5cae60';
    ctx.fill();
    const L = islandLabelPlacement(t, u, ring, gap);
    if (L.leader) {
      // Pushed past the default gap to clear a coast: a hairline ties the tag to its ring.
      ctx.beginPath();
      ctx.moveTo(L.lx0, L.ly0); ctx.lineTo(L.lx1, L.ly1);
      ctx.strokeStyle = 'rgba(140,180,146,0.38)';
      ctx.lineWidth = 0.8 * u;
      ctx.stroke();
    }
    ctx.textAlign = L.align;
    ctx.fillStyle = hovered ? (mapLight() ? '#1b5e20' : 'rgba(232,246,233,0.98)') : mapVar('--map-tag', 'rgba(170,196,174,0.78)');
    ctx.fillText(ISLAND_MARKERS[t.id].tag, L.x, L.y);
  }
  ctx.restore();
}

// Ticker ping: briefly pulse the country whose capital is centered in the bottom cities ticker.
let pulseIdx = -1;
let pulseStart = 0;
const PULSE_MS = 1500;

function pulseAmount() {
  if (pulseIdx < 0) return 0;
  const t = (performance.now() - pulseStart) / PULSE_MS;
  if (t >= 1) return 0;
  return Math.sin(t * Math.PI); // ease in and out
}

function pingCountry(id) {
  const idx = paths.findIndex(p => p.id === id);
  if (idx < 0 || pulseIdx >= 0) return;
  pulseIdx = idx;
  pulseStart = performance.now();
  (function pulseFrame() {
    if (pulseIdx < 0) return;
    if ((performance.now() - pulseStart) >= PULSE_MS) {
      pulseIdx = -1;
      render(3.5);
      return;
    }
    render(3.5);
    requestAnimationFrame(pulseFrame);
  })();
}

/* The map and the story card (Dec 2026). A shade of green on the map means one thing only:
   day or night. It used to mean three (today's top countries were lit, quiet ones faded, and
   the country passing in the strip flashed), and the owner read the lit ones as places where
   it was morning. So the country of the story showing in the card is marked another way, with
   an outline and a pin that move as the stories slide. Hovering a country shows its top
   headline under its name. */
let mapStory = -1, mapStoryWas = -1, mapStoryAt = 0, mapStoryRaf = 0, mapToday = false;
const mapHeadline = {}, pinSpots = {};
let mapPicked = '', cardStory = '';   // the country a finger chose, and the one the card would show without it
const STORY_FADE = 450;
// The most inland point of a country, found once: the middle of its box can lie in the sea
// (Somalia) or in the neighbour (Senegal).
function pinSpot(i) {
  if (pinSpots[i]) return pinSpots[i];
  const island = islandHitTargets.find(t => t.idx === i);
  if (island) return (pinSpots[i] = [island.cx, island.cy]);
  const c = paths[i], b = c.bbox, n = 26, inside = [], outside = [];
  const w = (b.maxX - b.minX) / n, h = (b.maxY - b.minY) / n;
  ctx.save(); ctx.setTransform(1, 0, 0, 1, 0, 0);
  for (let y = -1; y <= n + 1; y++) for (let x = -1; x <= n + 1; x++) {
    const p = [b.minX + x * w, b.minY + y * h];
    (ctx.isPointInPath(c.shape, p[0], p[1]) ? inside : outside).push(p);
  }
  ctx.restore();
  let best = [(b.minX + b.maxX) / 2, (b.minY + b.maxY) / 2], far = -1;
  for (const p of inside) {
    let near = Infinity;
    for (const q of outside) { const d = (p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2; if (d < near) { near = d; if (d <= far) break; } }
    if (near > far) { far = near; best = p; }
  }
  return (pinSpots[i] = best);
}
function drawStoryMark(i, alpha) {
  if (i < 0 || alpha <= 0) return;
  const u = 1000 / (canvas.getBoundingClientRect().width || 1000), [x, y] = pinSpot(i);
  ctx.save(); ctx.translate(0.41, 2); ctx.lineJoin = 'round'; ctx.globalAlpha = alpha;
  if (!islandHitTargets.some(t => t.idx === i)) {
    ctx.shadowColor = 'rgba(0,0,0,0.45)'; ctx.shadowBlur = 5 * dpr;
    ctx.lineWidth = 1.6 * u; ctx.strokeStyle = '#ffffff'; ctx.stroke(paths[i].shape);
  }
  // A map pin: its point on the country, its head above.
  const r = 7 * u, top = y - 13 * u;
  ctx.shadowColor = 'rgba(0,0,0,0.5)'; ctx.shadowBlur = 4 * dpr; ctx.shadowOffsetY = dpr;
  ctx.beginPath(); ctx.arc(x, top, r, Math.PI * 0.82, Math.PI * 0.18); ctx.lineTo(x, y); ctx.closePath();
  ctx.fillStyle = '#ffffff'; ctx.fill();
  ctx.shadowColor = 'transparent';
  ctx.beginPath(); ctx.arc(x, top, 3.6 * u, 0, Math.PI * 2); ctx.fillStyle = '#2e7d32'; ctx.fill();
  ctx.restore();
}
function drawStory() {
  if (mapView !== 'news' && !mapPicked) return;
  const t = mapStoryAt ? Math.min(1, (performance.now() - mapStoryAt) / STORY_FADE) : 1;
  drawStoryMark(mapStoryWas, 1 - t);
  drawStoryMark(mapStory, t);
}
// The story in the card has changed: its country's mark fades in as the last one fades out.
function setMapStory(code) {
  const i = paths.findIndex(p => p.id === code);
  if (i === mapStory) return;
  mapStoryWas = mapStory; mapStory = i;
  if (!assemblyDone) return;
  cancelAnimationFrame(mapStoryRaf);
  if (MAP_STATIC || document.hidden) { mapStoryAt = 0; mapStoryWas = -1; render(3.5); return; }
  mapStoryAt = performance.now();
  (function step() {
    if (performance.now() - mapStoryAt >= STORY_FADE) { mapStoryAt = 0; mapStoryWas = -1; render(3.5); return; }
    render(3.5);
    mapStoryRaf = requestAnimationFrame(step);
  })();
}
window.addEventListener('asj:front-story', event => {
  cardStory = (event.detail && event.detail.code) || '';
  if (!mapPicked) setMapStory(cardStory);
});
function mapLabel(english) { return (LANG && LANG.app && LANG.app[english]) || english; }

/* Night on the map, and the money view (both chosen by the owner from six drawings, 26 Dec
   2026). Neither moves, shrinks or covers a country: night is one more layer over the land,
   the money view is the same map in other colours.
   - Night: where the sun is down right now, worked out from the clock (sunNow), with the
     lights of the big cities.
   - Money: each country coloured by what its currency did against the US dollar in the past
     month: the same sum as the Markets page and the country's own page (fx-trend.js, from
     data/fx-history.json, saved daily by the desk), fetched on first use. */
let mapView = 'news', nightLayer = null, nightSince = 0;
// Cities of 450,000 and more, up to five a country, and the mainland's capitals: x, y in map
// units and a size (data/city-populations.json), those on a coast moved just inside it.
const CITY_LIGHTS = '463,642,3 494,696,2 467,726,1 450,596,1 465,693,1 281,348,2 247,365,2 668,567,1 662,566,1 332,430,1 620,860,1 489,579,3 591,604,2 639,681,2 611,512,2 576,601,2 529,459,2 447,585,2 235,425,1 251,446,3 238,413,1 442,466,2 420,463,2 832,359,1 338,13,3 293,25,2 382,16,1 685,103,3 674,97,3 690,97,1 702,104,1 137,143,1 780,307,1 777,394,3 784,401,1 417,514,2 294,441,2 280,427,3 290,389,1 96,333,1 131,387,2 408,467,1 108,355,1 754,537,3 788,575,2 167,432,2 639,925,1 461,77,2 550,79,1 216,48,2 206,54,3 239,48,2 230,39,2 202,81,2 886,781,2 202,344,3 103,269,2 717,713,2 732,738,2 701,878,2 785,729,1 728,794,1 511,832,1 326,332,2 393,394,2 342,430,3 405,353,3 349,417,3 387,453,2 671,546,2 701,303,3 607,352,1 757,248,1 137,402,2 85,316,3 104,314,1 860,491,2 844,387,1 690,452,1 684,883,1 486,352,2 315,434,2 417,14,1 741,605,1 784,613,3 782,605,1 706,554,1 712,642,1 702,515,2 648,875,2 646,881,3 527,988,3 675,928,3 649,733,2 648,697,1 653,699,1 683,766,2 653,798,1';
const mapTime = () => new Date(window.ASJ_MAP_TIME || Date.now());
// Where the sun stands overhead: [latitude, longitude] in radians (good to a tenth of a degree).
function sunNow(date) {
  const rad = Math.PI / 180, d = date.getTime() / 864e5 - 10957.5;
  const g = (357.529 + 0.98560028 * d) * rad, tilt = 23.439 * rad;
  const l = (280.459 + 0.98564736 * d + 1.915 * Math.sin(g) + 0.02 * Math.sin(2 * g)) * rad;
  const ascension = Math.atan2(Math.cos(tilt) * Math.sin(l), Math.cos(l));
  return [Math.asin(Math.sin(tilt) * Math.sin(l)), ascension - (18.697374558 + 24.06570982441908 * d) * 15 * rad];
}
// The sun's height in degrees over a point of the map (its x and y are plain degrees, scaled).
function sunHeight(x, y, sun) {
  const rad = Math.PI / 180, lat = (37.3 - (y - 3) / 13.84) * rad, lon = ((x - 84.41) / 12.33 - 17.5) * rad;
  return Math.asin(Math.sin(lat) * Math.sin(sun[0]) + Math.cos(lat) * Math.cos(sun[0]) * Math.cos(lon - sun[1])) / rad;
}
function buildNight() {
  const sun = sunNow(mapTime()), n = 84, step = 1000 / n;
  const small = document.createElement('canvas'); small.width = small.height = n;
  const sx = small.getContext('2d'), img = sx.createImageData(n, n);
  let dark = 0;
  for (let j = 0; j < n; j++) for (let i = 0; i < n; i++) {
    const down = Math.max(0, Math.min(1, (3 - sunHeight((i + 0.5) * step, (j + 0.5) * step, sun)) / 15));
    dark = Math.max(dark, down);
    img.data.set([7, 24, 36, Math.round(down * 168)], (j * n + i) * 4);
  }
  const [c, x] = offscreen();
  c.dark = dark;
  if (!dark) return c;
  sx.putImageData(img, 0, 0);
  const land = new Path2D();
  for (const p of paths) land.addPath(p.shape);
  x.translate(0.41, 2);
  x.save(); x.clip(land); x.imageSmoothingQuality = 'high'; x.drawImage(small, 0, 0, 1000, 1000);
  if (LAKES) { x.globalCompositeOperation = 'destination-out'; x.fillStyle = '#000'; x.fill(LAKES); }
  x.restore();
  for (const row of CITY_LIGHTS.split(' ')) {
    const [cx, cy, size] = row.split(',').map(Number);
    const on = Math.max(0, Math.min(1, (-1 - sunHeight(cx, cy, sun)) / 6));
    if (!on) continue;
    const r = 1.3 + size * 0.9;
    x.fillStyle = 'rgba(255,214,120,' + (0.22 * on).toFixed(2) + ')'; x.beginPath(); x.arc(cx, cy, r * 2.6, 0, Math.PI * 2); x.fill();
    x.fillStyle = 'rgba(255,226,150,' + on.toFixed(2) + ')'; x.beginPath(); x.arc(cx, cy, r, 0, Math.PI * 2); x.fill();
  }
  return c;
}
// Night falls over the settled map in about a second; at once with reduced motion.
function nightAlpha() { return MAP_STATIC || !nightSince ? 1 : Math.min(1, (performance.now() - nightSince) / 1200); }
function drawNight() {
  if (mapView !== 'news') return;
  if (!nightLayer) nightLayer = buildNight();
  if (!nightLayer.dark) return;
  ctx.save(); ctx.globalAlpha = nightAlpha(); ctx.drawImage(nightLayer, 0, 0, 1000, 1001); ctx.restore();
}
function startNight() {
  paintMapKey();
  if (MAP_STATIC || document.hidden) return;
  nightSince = performance.now();
  (function fall() { if (nightAlpha() < 1 && !document.hidden) { render(3.5); requestAnimationFrame(fall); } else { nightSince = 0; render(3.5); } })();
}
// The edge crosses about 28 km a minute at the equator: a new drawing every five minutes.
function moveNight() {
  if (document.hidden || !assemblyDone || mapView !== 'news') return;
  nightLayer = null; render(3.5); paintMapKey();
}
setInterval(moveNight, 300000);
document.addEventListener('visibilitychange', moveNight);

const MONEY_SHADES = { up2: '#1f7a33', up1: '#74b95c', flat: '#cfcab9', down1: '#e2a067', down2: '#b9532d', none: '#a29e91' };
let moneyMoves = null;   // country code: its currency's trend; pct is how much more the dollar buys
function moneyShade(id) {
  // No rate, or one that jumps about in the source (Sudan's pound): no direction is claimed.
  if (!moneyMoves || !moneyMoves[id] || moneyMoves[id].wild) return MONEY_SHADES.none;
  const pct = moneyMoves[id].pct;
  if (!(Math.abs(pct) >= 0.5)) return MONEY_SHADES.flat;
  return pct < 0 ? (pct <= -4 ? MONEY_SHADES.up2 : MONEY_SHADES.up1) : (pct >= 4 ? MONEY_SHADES.down2 : MONEY_SHADES.down1);
}
function loadMoney() {
  const kit = window.ASJ_FX_TREND;
  if (moneyMoves) return Promise.resolve(true);
  if (!kit) return Promise.resolve(false);
  window.ASJ_LOAD_WORDS?.();   // the sentence on hover, in the reader's language
  return kit.load('/').then(history => {
    const moves = {};
    for (const p of paths) {
      const trend = kit.trend(history, investorForCountry(p.id).currency);
      if (trend && trend.then !== undefined) { trend.wild = kit.unsteady(trend.points); moves[p.id] = trend; }
    }
    if (Object.keys(moves).length < 40) return false;
    moneyMoves = moves;
    return true;
  }).catch(() => false);
}
// "$1 buys 129.99 KES today, 129.95 a month ago.", the sentence of the country's own page.
function moneyLine(id) {
  const tr = moneyMoves && moneyMoves[id];
  const say = tr && window.ASJ_FX_TREND.sentence(tr.wild ? { ...tr, then: undefined } : tr);
  return !say ? '' : window.ASJ_MAP_NAME ? window.ASJ_MAP_NAME(say.head) : say.head;
}
function paintMapKey() {
  const key = document.getElementById('map-key');
  if (!key) return;
  if (!mapToday && mapView === 'news') return;
  // Both keys lie in one place and only one shows, so the key never changes its size: on a
  // phone the question button stands on it.
  const line = (cls, text) => '<span class="' + cls + '">' + escapeHtml(mapLabel(text)) + '</span>';
  const set = (view, lines) => '<i class="mk-set"' + (view === mapView ? '' : ' style="visibility:hidden"') + '>' + lines + '</i>';
  key.innerHTML =
    set('news', line('mk-day', 'Day now') + line('mk-night', 'Night now')) +
    set('money', line('mk-up', 'Up on the dollar') + line('mk-down', 'Down on the dollar') + line('mk-flat', 'Little change in a month'));
  key.hidden = false;
}
function setMapView(view) {
  mapView = view;
  document.querySelectorAll('#map-view button').forEach(b => b.setAttribute('aria-pressed', String(b.dataset.view === view)));
  baseLayer = null;
  if (assemblyDone) render(3.5);
  paintMapKey();
  paintPick();
}
document.querySelectorAll('#map-view button').forEach(b => {
  const words = LANG && LANG.app ? LANG.app : {};
  b.textContent = b.dataset.view === 'money' ? words['Money'] || 'Money' : words['News on the map'] || 'News';
});
document.getElementById('map-view')?.setAttribute('aria-label', mapLabel('What the map shows'));
document.getElementById('map-view')?.addEventListener('click', event => {
  const button = event.target.closest('button');
  if (!button || button.dataset.view === mapView) return;
  if (button.dataset.view !== 'money') { setMapView('news'); return; }
  loadMoney().then(ok => { if (ok) setMapView('money'); });
});
function setMapToday(leads) {
  mapToday = true;
  for (const code of Object.keys(pathById)) {
    const list = Array.isArray(AI_BRIEFS[code]) ? AI_BRIEFS[code].filter(s => s && s.headline) : [];
    mapHeadline[code] = list[0] ? String(list[0].headline) : '';
  }
  if (mapStory < 0 && leads && leads[0]) setMapStory(leads[0].code);
  paintMapKey();
}
window.addEventListener('asj:front-leads', event => setMapToday(event.detail));

let hoveredIdx = -1;
let assemblyDone = false;
let lastFocus = null;

/* Rendering. The settled map (ocean, shade, countries, lakes, light) is painted once into
   an offscreen layer; hover, focus and ticker pulses then cost one drawImage plus a
   single country, instead of re-filling 55 shapes under a blurred shadow per event. */
let baseLayer = null, shadeLayer = null;
function offscreen() {
  const c = document.createElement('canvas');
  c.width = 1000 * dpr; c.height = 1001 * dpr;
  const x = c.getContext('2d'); x.scale(dpr, dpr); x.lineJoin = 'round';
  return [c, x];
}
const HAIR = 1 / SCREEN_DPR;
function strokeBorders(x, shape) {
  x.lineWidth = Math.max(0.55, 1.6 * HAIR); x.strokeStyle = 'rgba(9,26,11,0.82)'; x.stroke(shape);
}
function paintShade() {
  // Soft contact shadow under the whole landmass: depth, not decoration.
  const [c, x] = offscreen();
  x.translate(0.41, 2);
  // On the light page a black shadow read as a grey smudge round the continent.
  if (mapLight()) { x.shadowColor = 'rgba(40,64,46,0.22)'; x.shadowBlur = 16; x.shadowOffsetY = 4; }
  else { x.shadowColor = 'rgba(0,0,0,0.55)'; x.shadowBlur = 26; x.shadowOffsetY = 7; }
  x.fillStyle = '#10301a';
  for (const p of paths) x.fill(p.shape);
  return c;
}
function paintLight(x) {
  // A whisper of north-west light across the land, clipped to the coastline.
  x.save(); x.translate(0.41, 2);
  const g = x.createLinearGradient(150, 60, 820, 940);
  g.addColorStop(0, 'rgba(255,255,255,0.07)');
  g.addColorStop(0.55, 'rgba(255,255,255,0)');
  g.addColorStop(1, 'rgba(0,0,0,0.10)');
  x.fillStyle = g;
  for (const p of paths) x.fill(p.shape);
  x.restore();
}
function paintLakes(x, alpha) {
  if (!LAKES || alpha <= 0) return;
  x.save(); x.translate(0.41, 2); x.globalAlpha = alpha;
  x.fillStyle = mapVar('--map-lake', '#121815'); x.fill(LAKES);
  x.lineWidth = Math.max(0.5, 1.4 * HAIR); x.strokeStyle = 'rgba(9,26,11,0.9)'; x.stroke(LAKES);
  x.restore();
}
function buildBase() {
  const [c, x] = offscreen();
  ensureOceanLayer();
  x.drawImage(oceanLayer, 0, 0, 1000, 1001);
  if (!shadeLayer) shadeLayer = paintShade();
  x.drawImage(shadeLayer, 0, 0, 1000, 1001);
  x.save(); x.translate(0.41, 2);
  x.fillStyle = FRONT_GREEN;
  for (const p of paths) x.fill(p.shape);
  if (mapView === 'money') for (const p of paths) { x.fillStyle = moneyShade(p.id); x.fill(p.shape); }
  x.restore();
  paintLight(x);
  x.save(); x.translate(0.41, 2);
  for (const p of paths) strokeBorders(x, p.shape);
  x.restore();
  paintLakes(x, 1);
  baseLayer = c;
}
// Each country filled and bordered once into its own small canvas, for the draw-in to
// blit: filling and stroking 55 coastlines every frame was the rest of a frame's cost.
// The box starts on a whole device pixel, so a landed country is blitted pixel-exact.
// Dropped when the map settles.
let assemblySprites = null;
function paintAssemblySprites() {
  return paths.map(c => {
    const b = c.bbox;
    if (!b || !Number.isFinite(b.minX)) return null;
    const x0 = Math.floor((b.minX + 0.41 - 2) * dpr), y0 = Math.floor((b.minY + 2 - 2) * dpr);
    const s = document.createElement('canvas');
    s.width = Math.max(1, Math.ceil((b.maxX + 0.41 + 2) * dpr) - x0);
    s.height = Math.max(1, Math.ceil((b.maxY + 2 + 2) * dpr) - y0);
    const x = s.getContext('2d');
    x.setTransform(dpr, 0, 0, dpr, -x0, -y0);
    x.translate(0.41, 2); x.lineJoin = 'round';
    x.fillStyle = FRONT_GREEN; x.fill(c.shape);
    strokeBorders(x, c.shape);
    return { canvas: s, x: x0, y: y0 };
  });
}
function drawCountryOverlay(c, fill, lift) {
  ctx.save(); ctx.translate(0.41, 2);
  if (lift) { ctx.shadowColor = 'rgba(0,0,0,0.45)'; ctx.shadowBlur = 12; ctx.shadowOffsetY = 2; }
  ctx.fillStyle = fill; ctx.fill(c.shape);
  ctx.shadowColor = 'transparent';
  if (LAKES) { ctx.save(); ctx.clip(c.shape); ctx.fillStyle = mapVar('--map-lake', '#121815'); ctx.fill(LAKES); ctx.restore(); }
  ctx.restore();
}
function render(elapsed) {
  ctx.clearRect(0, 0, 1000, 1001);
  const pulse = pulseAmount();
  if (assemblyDone && elapsed >= 3.5) {
    if (!baseLayer) buildBase();
    ctx.drawImage(baseLayer, 0, 0, 1000, 1001);
    drawNight();
    // The country passing in the strip: an outline that comes and goes, never a shade.
    if (pulseIdx >= 0 && pulse > 0 && pulseIdx !== hoveredIdx && pulseIdx !== mapStory && mapView === 'news') {
      ctx.save(); ctx.translate(0.41, 2); ctx.globalAlpha = pulse * 0.75; ctx.lineJoin = 'round';
      ctx.lineWidth = Math.max(1, 1.8 * HAIR); ctx.strokeStyle = '#b9e4bb'; ctx.stroke(paths[pulseIdx].shape);
      ctx.restore();
    }
    if (hoveredIdx >= 0) {
      const c = paths[hoveredIdx];
      drawCountryOverlay(c, mapView === 'money' ? moneyShade(c.id) : '#58b25c', true);
      ctx.save(); ctx.translate(0.41, 2);
      ctx.lineJoin = 'round';
      ctx.lineWidth = Math.max(1, 2.2 * HAIR); ctx.strokeStyle = 'rgba(226,244,227,0.95)'; ctx.stroke(c.shape);
      ctx.restore();
    }
    drawIslandMarkers(elapsed);
    drawStory();
    return;
  }
  // Draw-in: countries ease into place; the shade and lakes fade in as they land.
  drawOcean(elapsed);
  ctx.lineJoin = 'round';
  const settled = Math.max(0, Math.min(1, (elapsed - 2.5) / 1.0));
  if (settled > 0) {
    if (!shadeLayer) shadeLayer = paintShade();
    ctx.save(); ctx.globalAlpha = settled; ctx.drawImage(shadeLayer, 0, 0, 1000, 1001); ctx.restore();
  }
  if (!assemblySprites) assemblySprites = paintAssemblySprites();
  for (let i = 0; i < paths.length; i++) {
    const c = paths[i];
    const t = c.dur === 0 ? 1 : Math.max(0, Math.min(1, (elapsed - c.delay) / c.dur));
    if (t === 0) continue;
    const eased = easeOut(t);
    const sprite = assemblySprites[i];
    ctx.save();
    ctx.globalAlpha = Math.min(1, t / 0.18);
    if (sprite) {
      ctx.setTransform(1, 0, 0, 1, 0, 0);
      ctx.drawImage(sprite.canvas, sprite.x + c.sx * (1 - eased) * dpr, sprite.y + c.sy * (1 - eased) * dpr);
    } else {
      ctx.translate(0.41 + c.sx * (1 - eased), 2 + c.sy * (1 - eased));
      ctx.fillStyle = FRONT_GREEN;
      ctx.fill(c.shape);
      strokeBorders(ctx, c.shape);
    }
    ctx.restore();
  }
  paintLakes(ctx, Math.min(1, Math.max(0, (elapsed - 1.6) / 1.4)));
  drawIslandMarkers(elapsed);
}

// Low-end or data-saving devices, and readers who ask for reduced motion, get the
// finished map in one paint instead of a 3.5 s assembly animation.
const MAP_STATIC = window.matchMedia('(prefers-reduced-motion: reduce)').matches ||
  !!(navigator.connection && navigator.connection.saveData) ||
  (navigator.deviceMemory && navigator.deviceMemory <= 2) ||
  (navigator.hardwareConcurrency && navigator.hardwareConcurrency <= 2);
/* The draw-in's own clock. A screen recording of a pull-to-refresh on an iPhone
   (18 Nov 2026) showed three faults, all from the page doing other work while the map
   flew in:
   - the map vanished for a frame or two, several times: any relayout (Safari's toolbar
     settling after the refresh, the top story filling in, a web font arriving) repainted
     the animation at time 0, which is an empty map, and a new backing-store size wiped
     the canvas and rebuilt all 55 country sprites mid-flight;
   - countries appeared already halfway home: the clock was wall time, so a frame the
     phone spent loading still moved every country on, and the motion jumped;
   - the first frame was the slowest, because it also built the ocean and the sprites.
   So: the layers are built before the clock starts; the clock advances at most 1/30 s
   a frame, so a stall slows the motion for an instant instead of skipping it; every
   repaint outside the animation loop draws the frame the animation is actually on; and
   the backing store is only resized once the map has settled. */
const ASSEMBLY_STEP = 1 / 30;
let assemblyClock = 0;
let assemblyLastFrame = 0;
let assemblyStarted = false;
let fitPending = false;
function assemblyElapsed() { return assemblyDone ? 3.5 : assemblyClock; }
function finishAssembly() {
  if (assemblyDone) return;
  assemblyDone = true;
  assemblySprites = null;
  if (fitPending) { fitPending = false; fitMapResolution(); }
  render(3.5);
  startNight();
}
function frame(now) {
  if (assemblyDone) return;
  if (!assemblyStarted) {
    // Warm-up frame: paint the layers now, start counting on the next frame.
    assemblyStarted = true;
    ensureOceanLayer();
    if (!assemblySprites) assemblySprites = paintAssemblySprites();
    assemblyLastFrame = now;
    requestAnimationFrame(frame);
    return;
  }
  assemblyClock += Math.min(Math.max(0, (now - assemblyLastFrame) / 1000), ASSEMBLY_STEP);
  assemblyLastFrame = now;
  if (assemblyClock < 3.5) { render(assemblyClock); requestAnimationFrame(frame); }
  else finishAssembly();
}
// A link straight to a country or the Wire (#/ke, #/wire - most WhatsApp shares) opens
// an overlay over this map; animating it underneath cost a slow phone ~0.65 s of CPU
// while the reader was trying to scroll the news. Paint it finished, once.
const OPENED_ON_ROUTE = /^#\/./.test(location.hash || '');
if (MAP_STATIC || OPENED_ON_ROUTE) finishAssembly();
else requestAnimationFrame(frame);
// Safety net: rAF is paused in background tabs and can be starved on slow phones,
// which left the map half-assembled (missing countries, one shape stuck mid-flight).
// Whatever happens to the animation, the finished map is on screen by 6 s. Not 4.2:
// the clock now slows through a stall instead of skipping it, so a phone busy loading
// the page takes a little longer than 3.5 s, and cutting it short is a jump of its own.
setTimeout(finishAssembly, 6000);
document.addEventListener('visibilitychange', () => { if (document.hidden) finishAssembly(); });

/* Phones: scale the MAINLAND (with Madagascar) to ~95% of the screen width instead of
   fitting the whole 1000-unit square, which the far-flung islands make mostly ocean.
   The canvas keeps its exact aspect ratio; the stage becomes a window onto the
   mainland's bounding box and the canvas is offset inside it. Island markers are
   pulled inside the visible area, next to their true positions, so they never shrink
   the map and are never clipped. */
const MAINLAND_BOX = (() => {
  let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
  for (const p of paths) {
    if (ISLAND_MARKERS[p.id] || !p.bbox) continue;
    x0 = Math.min(x0, p.bbox.minX); y0 = Math.min(y0, p.bbox.minY);
    x1 = Math.max(x1, p.bbox.maxX); y1 = Math.max(y1, p.bbox.maxY);
  }
  return { x0, y0, x1, y1 };
})();
for (const t of islandHitTargets) { t.ox = t.cx; t.oy = t.cy; t.oside = t.side; }
const phoneMapMQ = window.matchMedia('(max-width:640px)');
function layoutPhoneMap() {
  const stage = canvas.parentElement;
  const row = stage.parentElement;
  row.style.removeProperty('flex');
  if (!phoneMapMQ.matches) {
    stage.style.removeProperty('width'); stage.style.removeProperty('height');
    canvas.style.removeProperty('width'); canvas.style.removeProperty('height');
    canvas.style.removeProperty('left'); canvas.style.removeProperty('top');
    stage.classList.remove('stage--phone');
    // Rings are drawn at screen size, so on a small map (a phone held sideways) those of Cape
    // Verde, Seychelles and Mauritius reached past the canvas and were cut in half.
    const edge = 8 * 1000 / (canvas.getBoundingClientRect().width || 1000);
    for (const t of islandHitTargets) { t.cx = Math.max(edge, Math.min(1000 - edge, t.ox)); t.cy = t.oy; t.side = t.oside; }
    islandLabelBounds = { x0: 4, x1: 996 };
    return;
  }
  stage.classList.add('stage--phone');
  const vw = document.documentElement.clientWidth;
  const b = MAINLAND_BOX, mw = b.x1 - b.x0, mh = b.y1 - b.y0;
  // Height actually free for the map: the row's box once the stage is collapsed.
  stage.style.height = '0px';
  // The row's own padding is not free: counting it let the map push the screen by 12px.
  const rowStyle = getComputedStyle(row);
  const rowPad = (parseFloat(rowStyle.paddingTop) || 0) + (parseFloat(rowStyle.paddingBottom) || 0);
  const availH = Math.max(160, row.getBoundingClientRect().height - Math.max(8, rowPad));
  // 5px of paper each side: the coast of Senegal and the Horn stay whole, nothing more.
  const s = Math.min((vw - 10) / mw, availH / mh); // px per map unit
  const boxW = mw * s, boxH = mh * s;
  stage.style.width = boxW + 'px';
  stage.style.height = boxH + 'px';
  // A tall phone fills the map's width before its height, which left one big hole above
  // the map and another below it. Shrink the row to the map instead: the landing column
  // spreads the spare height evenly between title, counter, map and top stories.
  if (availH - boxH > 12) row.style.flex = '0 0 auto';
  canvas.style.width = (1000 * s) + 'px';
  canvas.style.height = (1001 * s) + 'px';
  canvas.style.left = (-b.x0 * s) + 'px';
  canvas.style.top = (-b.y0 * s) + 'px';
  // Visible window in map units, from the screen edges (the canvas overflows the box).
  const left = (vw - boxW) / 2;
  const ux0 = b.x0 - left / s, ux1 = b.x0 + (vw - left) / s;
  const padX = 22 / s, padY = 16 / s;
  islandLabelBounds = { x0: Math.max(4, ux0 + 6 / s), x1: Math.min(996, ux1 - 6 / s) };
  const bb = id => (pathById[id] && pathById[id].bbox) || null;
  const sl = bb('sl') || bb('lr'), mg = bb('mg');
  for (const t of islandHitTargets) {
    // Cape Verde and Mauritius sit beyond the scaled mainland: dock them in open
    // ocean at the screen edge (Atlantic below the western bulge; Indian Ocean
    // below Madagascar) rather than on top of Senegal or Madagascar.
    // The ring must stay on the canvas itself: on a height-limited phone map the screen
    // edge lies left of the canvas, and a ring docked there (x < 0) was neither drawn nor
    // tappable - only the clamped 'CPV' tag showed. Keep it in the strip of Atlantic
    // between the canvas edge and Senegal.
    if (t.id === 'cv' && sl) { t.cx = Math.max(ux0 + padX + 6 / s, 4 + 9 / s); t.cy = sl.maxY + 46 / s; t.side = 'below'; continue; }
    if (t.id === 'mu' && mg) { t.cx = Math.min(ux1 - padX, mg.maxX + 4 / s); t.cy = mg.maxY + 22 / s; t.side = 'left'; continue; }
    let cx = Math.max(ux0 + padX, Math.min(ux1 - padX, t.ox));
    let cy = Math.max(b.y0 + padY, Math.min(b.y1 + 6 / s, t.oy));
    t.cx = cx; t.cy = cy;
    t.side = t.oside;
    if (t.oside === 'below' || t.oside === 'above') {
      // keep a vertical label unless it would leave the visible window
      if (t.side === 'below' && cy + 20 > b.y1 + 14 / s) t.side = 'above';
    }
  }
  render(assemblyElapsed());
}
// The canvas is 1000 map units at the screen's pixel ratio, but a phone shows it about
// 490px wide: at dpr 3 that is 3000x3003 pixels for the 1,470 the screen has. Every
// assembly frame cleared and blitted that four times over (ocean, shade, 55 countries,
// lakes), ~100 ms a frame on a mid-range phone at 4x throttling. The backing store and
// its layers now match the size on screen, in quarter steps, never above the screen's
// ratio or below 1 - so a desktop at ratio 1 is unchanged.
function fitMapResolution() {
  const shown = canvas.getBoundingClientRect().width;
  if (!shown) return;
  const want = Math.min(SCREEN_DPR, Math.max(1, Math.ceil(shown * (window.devicePixelRatio || 1) / 1000 * 4) / 4));
  if (want === dpr) return;
  // Mid-flight, a new backing store wipes the canvas and rebuilds every sprite: a blank
  // frame and a dropped one. The CSS size has already changed, so the map is only a
  // shade soft or sharp until it settles, when finishAssembly applies this.
  if (assemblyStarted && !assemblyDone) { fitPending = true; return; }
  dpr = want;
  canvas.width = Math.round(1000 * dpr);
  canvas.height = Math.round(1001 * dpr);
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  oceanLayer = shadeLayer = baseLayer = nightLayer = assemblySprites = null;
  render(assemblyElapsed());
}
// A theme switch repaints the map from scratch: its layers are cached pictures.
window.addEventListener('asj:themechange', () => {
  oceanLayer = shadeLayer = baseLayer = nightLayer = assemblySprites = null;
  render(assemblyElapsed());
  if (activeCountryMap) drawCountryMap(activeCountryMap.countryId, activeCountryMap.countryPath);
});
function layoutHomeMap() {
  layoutPhoneMap();
  fitMapResolution();
}
layoutHomeMap();
window.addEventListener('resize', () => requestAnimationFrame(layoutHomeMap));
// The map takes the height the rest of the landing screen leaves, so measure again when
// that changes: the top story is filled in later, and the web fonts can wrap its headline
// onto another line. Without this a phone's landing screen could scroll by a line.
if (window.ResizeObserver) {
  let layoutQueued = false;
  const relayout = () => { if (layoutQueued) return; layoutQueued = true; requestAnimationFrame(() => { layoutQueued = false; layoutHomeMap(); }); };
  const landingWatch = new ResizeObserver(relayout);
  document.addEventListener('DOMContentLoaded', () => {
    ['.title-block', '.pop-counter', '#home-front-top', '.ticker-wrap'].forEach(sel => { const el = document.querySelector(sel); if (el) landingWatch.observe(el); });
  }, { once: true });
}
document.fonts?.ready?.then(() => requestAnimationFrame(layoutHomeMap));
(phoneMapMQ.addEventListener ? phoneMapMQ.addEventListener('change', layoutHomeMap) : phoneMapMQ.addListener(layoutHomeMap));

function eventToLocal(e) {
  const rect = canvas.getBoundingClientRect();
  return [
    (e.clientX - rect.left) * 1000 / rect.width - 0.41,
    (e.clientY - rect.top) * 1001 / rect.height - 2
  ];
}

function hitTest(x, y) {
  // Forgiving radii scale with how small the canvas is DISPLAYED: path coords are a fixed
  // 1000-unit space, so on a 340px-wide phone one finger covers ~120 units — a fixed
  // 13-unit radius would be a ~4px target. Convert a screen-px target size to units.
  const rectWidth = canvas.getBoundingClientRect().width || 1000;
  const unitsPerPx = 1000 / rectWidth;
  // Caps in map units matter as much as the px scaling: on a small canvas an uncapped
  // finger-sized radius grows to country-sized in map units and steals the neighbors
  // (Gambia's zone was swallowing half of Senegal). Islands may run larger — open ocean.
  const islandR2 = Math.pow(Math.min(30, Math.max(13, 16 * unitsPerPx)), 2);
  const microR2 = Math.pow(Math.min(18, Math.max(9, 14 * unitsPerPx)), 2);
  // Island marker rings first: generous targets where the real path is a 1-3px speck.
  for (const t of islandHitTargets) {
    const dx = x - t.cx, dy = y - t.cy;
    if (dx * dx + dy * dy <= islandR2) return t.idx;
  }
  for (const t of microHitTargets) {
    const dx = x - t.cx, dy = y - t.cy;
    if (dx * dx + dy * dy <= microR2) return t.idx;
  }
  for (let i = paths.length - 1; i >= 0; i--) {
    const box = paths[i].bbox;
    if (box && (x < box.minX || x > box.maxX || y < box.minY || y > box.maxY)) continue;
    if (ctx.isPointInPath(paths[i].shape, x * dpr, y * dpr)) return i;
  }
  return -1;
}

/* A finger on the map (28 Dec 2026, the owner: "I don't see the top story, it comes up quick
   but then enters me into the country"). A mouse reads a country's headline by pointing at it;
   a finger cannot point, so its tap flashed the headline and left the page. Now the first tap
   marks the country and puts it in the card under the map: its top story, or in the money view
   its rate. A second tap on it, or on the card, opens it, and a tap that landed on the wrong
   small country costs nothing. In the money view with no country chosen the card names the
   currencies that moved most. The panel lies over the stories, so the card never changes size. */
let mapFinger = false;
canvas.addEventListener('pointerdown', event => { mapFinger = event.pointerType === 'touch'; }, { passive: true });
const storyCards = () => ['home-front-top', 'home-front-side'].map(id => document.getElementById(id)).filter(card => card && !card.hidden);
// What a currency is worth in dollars now against a month ago, in percent, as on /markets/.
const worthMoved = tr => (1 / (1 + tr.pct / 100) - 1) * 100;
const movedText = pct => { const n = Math.abs(pct); return (n < 10 ? n.toFixed(1) : Math.round(n)) + '%'; };
function moneyMovers(many) {
  const seen = new Set(), rows = [];
  for (const id of Object.keys(moneyMoves || {})) {
    const tr = moneyMoves[id];
    if (tr.wild || seen.has(tr.ccy)) continue;
    seen.add(tr.ccy);
    const pct = worthMoved(tr), shared = Object.values(moneyMoves).filter(other => other.ccy === tr.ccy).length > 1;
    if (Math.abs(pct) >= 0.5) rows.push({ name: shared ? tr.ccy : COUNTRY_INFO[id]?.name || tr.ccy, pct });
  }
  rows.sort((a, b) => b.pct - a.pct);
  return { up: rows.filter(r => r.pct > 0).slice(0, many), down: rows.filter(r => r.pct < 0).slice(-many).reverse() };
}
function pickMarkup() {
  const more = (text, attrs, tag = 'button') => '<' + tag + (tag === 'button' ? ' type="button"' : '') + ' class="hf-open" ' + attrs + '>' + text +
    '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9 5l7 7-7 7"/></svg></' + tag + '>';
  const code = mapPicked, name = code ? COUNTRY_INFO[code]?.name || code.toUpperCase() : '';
  if (mapView === 'money' && !code) {
    const moves = moneyMovers(4), rates = 'href="/markets/' + (LANG ? '?lang=' + LANG.code : '') + '#currencies"';
    const line = (rows, mark, cls) => !rows.length ? '' : '<span class="' + cls + '"><i aria-hidden="true">' + mark + '</i>' +
      rows.map(r => '<span><b>' + escapeHtml(r.name) + '</b> <em>' + movedText(r.pct) + '</em></span>').join('') + '</span>';
    return '<a class="home-story home-story--lead" ' + rates + '><span class="home-story-kicker"><span>' + escapeHtml(mapLabel('Against the dollar in a month')) + '</span></span>' +
      '<span class="hf-moves">' + line(moves.up, '\u25b2', 'mv-up') + line(moves.down, '\u25bc', 'mv-down') + '</span></a>' + more(escapeHtml(mapLabel('All rates')), rates, 'a');
  }
  if (mapView === 'money') {
    const tr = moneyMoves && moneyMoves[code], pct = tr && !tr.wild ? worthMoved(tr) : 0, up = pct > 0;
    return '<button type="button" class="home-story home-story--lead" data-pick-open><span class="home-story-kicker"><span>' + escapeHtml(name) + '</span>' +
      (Math.abs(pct) >= 0.05 ? '<span class="' + (up ? 'mv-up' : 'mv-down') + '">' + (up ? '\u25b2 ' : '\u25bc ') + movedText(pct) + '</span>' : '') + '</span>' +
      '<span class="home-story-title">' + escapeHtml(moneyLine(code) || mapLabel('No rate for {s}').replace('{s}', name)) + '</span></button>' +
      more(escapeHtml(mapLabel('Money')), 'data-pick-open');
  }
  const list = (AI_BRIEFS[code] || []).filter(s => s && s.headline), story = list[0];
  const many = list.length === 1 ? mapLabel('1 story') : mapLabel('{n} stories').replace('{n}', list.length);
  const link = story && /^[a-z0-9-]+$/.test(String(story.slug || '')) ? 'a href="/' + code + '/' + story.slug + '/"' : 'button type="button"';
  return '<' + link + ' class="home-story home-story--lead"' + (story ? ' data-home-story="slot:' + code + ':' + AI_BRIEFS[code].indexOf(story) + '"' : ' data-pick-open') + '><span class="home-story-kicker"><span>' + escapeHtml(name) + '</span>' +
    (story && shownTopic(story.topic || 'News') ? '<span>' + escapeHtml(story.topic || 'News') + '</span>' : '') +
    (story?.sources?.[0]?.name ? '<span class="home-story-src">' + escapeHtml(story.sources[0].name) + '</span>' : '') + '</span>' +
    '<span class="home-story-title">' + escapeHtml(story ? story.headline : mapLabel('No stories today')) + '</span></' + link.split(' ')[0] + '>' +
    more(escapeHtml(list.length ? many : name), 'data-pick-open');
}
function paintPick() {
  const on = !!mapPicked || mapView === 'money', html = on ? pickMarkup() : '';
  for (const card of storyCards()) {
    let panel = card.querySelector('.hf-pick');
    card.classList.toggle('is-picked', on);
    if (!on) { panel?.remove(); continue; }
    if (!panel) {
      panel = document.createElement('div');
      panel.className = 'hf-pick';
      panel.setAttribute('aria-live', 'polite');
      card.appendChild(panel);
    }
    if (panel.asjHtml === html) continue;
    panel.asjHtml = html;
    panel.innerHTML = html;
    // The labels stop where the button begins, however long its words are.
    const button = panel.querySelector('.hf-open');
    if (button.offsetWidth) panel.style.setProperty('--open', button.offsetWidth + 'px');
  }
}
function pickCountry(code) {
  if (code === mapPicked) return;
  mapPicked = code;
  setMapStory(code || cardStory);
  render(3.5);
  if (code) loadCountryData(code);   // on its way before the second tap
  paintPick();
}
function openPicked(code) {
  // From the money view a country opens at its money: the rate, the month and the converter.
  openCountry(code, canvas, mapView === 'money' ? { panel: 1, audience: 'diaspora' } : {});
  pickCountry('');
}
document.addEventListener('click', event => {
  if (mapPicked && event.target.closest('[data-pick-open]')) openPicked(mapPicked);
});

let pendingPointerEvent = null;
let pointerFrame = 0;

function updateMapPointer(e) {
  if (!assemblyDone) return;
  const [x, y] = eventToLocal(e);
  const idx = hitTest(x, y);
  if (idx !== hoveredIdx) {
    hoveredIdx = idx;
    render(3.5);
  }
  const country = idx >= 0 ? paths[idx] : null;
  canvas.style.cursor = country ? 'pointer' : 'default';
  if (country) {
    const rect = (tooltip.offsetParent || canvas).getBoundingClientRect();
    const head = mapView === 'money' ? moneyLine(country.id) : mapHeadline[country.id];
    tooltip.innerHTML = '<b>' + escapeHtml(country.info.name) + '</b>' + (head ? '<span class="tt-head">' + escapeHtml(head) + '</span>' : '');
    tooltip.style.left = (e.clientX - rect.left) + 'px';
    tooltip.style.top = (e.clientY - rect.top) + 'px';
    tooltip.classList.add('show');
  } else {
    tooltip.classList.remove('show');
  }
}

canvas.addEventListener('mousemove', (e) => {
  if (!assemblyDone || mapFinger) return;
  pendingPointerEvent = e;
  if (pointerFrame) return;
  pointerFrame = requestAnimationFrame(() => {
    pointerFrame = 0;
    if (pendingPointerEvent) updateMapPointer(pendingPointerEvent);
    pendingPointerEvent = null;
  });
});

canvas.addEventListener('mouseleave', () => {
  pendingPointerEvent = null;
  if (pointerFrame) {
    cancelAnimationFrame(pointerFrame);
    pointerFrame = 0;
  }
  if (hoveredIdx !== -1) { hoveredIdx = -1; render(3.5); }
  canvas.style.cursor = 'default';
  tooltip.classList.remove('show');
});

const countryView = document.getElementById('country-view');
const storyReader = document.getElementById('story-reader');
const backBtn = document.getElementById('back-btn');
const countryMapCanvas = document.getElementById('cv-country-map');
const countryMapCtx = countryMapCanvas.getContext('2d');
// Redraw the country map at its true displayed size once layout settles (the open animation,
// window resizes, fullscreen toggles). The canvas display size is CSS-driven and independent of
// the backing store, so re-rendering here can't feedback-loop the observer.
if (typeof ResizeObserver !== 'undefined') {
  let mapResizeTimer = 0, lastMapW = 0, lastMapH = 0;
  new ResizeObserver(entries => {
    const r = entries[0]?.contentRect;
    if (!r) return;
    const w = Math.round(r.width), h = Math.round(r.height);
    if (w === lastMapW && h === lastMapH) return;
    lastMapW = w; lastMapH = h;
    // Settle-debounce: redraw only once the size has stopped changing, so the multi-frame reflow
    // of a fullscreen toggle collapses into ONE clean redraw instead of re-projecting the map at
    // every intermediate size (which looks like a wobble). This is the single redraw-on-resize path.
    clearTimeout(mapResizeTimer);
    mapResizeTimer = setTimeout(() => {
      if (activeCountryMap) drawCountryMap(activeCountryMap.countryId, activeCountryMap.countryPath);
    }, 80);
  }).observe(countryMapCanvas);
}
const layerPills = Array.from(document.querySelectorAll('.cv-layer-pill'));
const layerStatus = document.getElementById('cv-layer-status');
const mapToolbarRegion = document.getElementById('cv-map-toolbar-region');
const mapToolbarCountry = document.getElementById('cv-map-toolbar-country');
const mapLayers = { terrain: true, water: true, places: true, roads: true, rail: true, infra: true, labels: true };
const GDP_SERIES_CACHE = {};
const GDP_SERIES_PENDING = {};
const MAP_TEXTURE_CACHE = new Map();
const MAX_MAP_TEXTURES = 36;
function rememberMapTexture(key, canvas) {
  if (MAP_TEXTURE_CACHE.size >= MAX_MAP_TEXTURES) {
    const firstKey = MAP_TEXTURE_CACHE.keys().next().value;
    if (firstKey) MAP_TEXTURE_CACHE.delete(firstKey);
  }
  MAP_TEXTURE_CACHE.set(key, canvas);
  return canvas;
}
const ANTHEM_TITLES = {
  dz:'Kassaman', ao:'Angola Avante', bj:"L'Aube Nouvelle", bw:'Fatshe leno la rona', bf:'Une Seule Nuit',
  bi:'Burundi Bwacu', cm:'O Cameroon, Cradle of Our Forefathers', cv:'Cantico da Liberdade', cf:'La Renaissance',
  td:'La Tchadienne', km:'Udzima wa ya Masiwa', cg:'La Congolaise', cd:'Debout Congolais', ci:"L'Abidjanaise",
  dj:'Jabuuti', eg:'Bilady, Bilady, Bilady', gq:'Caminemos pisando las sendas', er:'Ertra, Ertra, Ertra',
  sz:'Nkulunkulu Mnikati wetibusiso temaSwati', et:'Whedefit Gesgeshi Woude Henate Ethiopia', ga:'La Concorde',
  gm:'For The Gambia Our Homeland', gh:'God Bless Our Homeland Ghana', gn:'Liberte', gw:'Esta e a Nossa Patria Bem Amada',
  ke:'Ee Mungu Nguvu Yetu', ls:'Lesotho Fatse La Bontata Rona', lr:'All Hail, Liberia, Hail!', ly:'Libya, Libya, Libya',
  mg:'Ry Tanindraza nay malala o!', mw:'Mulungu dalitsa Malawi', ml:'Le Mali', mr:'Bilada-l ubati-l hudati-l kiram',
  mu:'Motherland', ma:'Cherifian Anthem', mz:'Patria Amada', na:'Namibia, Land of the Brave', ne:"L'Honneur de la Patrie",
  ng:'Nigeria, We Hail Thee', rw:'Rwanda Nziza', st:'Independencia total', sn:'Pincez Tous vos Koras, Frappez les Balafons',
  sc:'Koste Seselwa', sl:'High We Exalt Thee, Realm of the Free', so:'Qolobaa Calankeed', za:'Nkosi Sikelel iAfrika',
  ss:'South Sudan Oyee!', sd:'Nahnu Jund Allah Jund Al-watan', tz:'Mungu ibariki Afrika', tg:'Terre de nos aieux',
  tn:'Humat al-Hima', ug:'Oh Uganda, Land of Beauty', zm:'Stand and Sing of Zambia, Proud and Free',
  zw:'Blessed be the Land of Zimbabwe', eh:'Ya Baniy As-Sahara'
};
const ANTHEM_AUDIO = {
  ao:'https://commons.wikimedia.org/wiki/Special:FilePath/Angolan-National-Anthem-%20US-Navy-Band.ogg',
  bf:'https://upload.wikimedia.org/wikipedia/commons/b/b0/National_anthem_of_Burkina_Faso.oga',
  bi:'https://upload.wikimedia.org/wikipedia/commons/7/71/Burundi_Bwacu_instrumental.ogg',
  bj:'https://commons.wikimedia.org/wiki/Special:FilePath/L%27Aube%20Nouvelle.ogg',
  bw:'https://commons.wikimedia.org/wiki/Special:FilePath/United%20States%20Navy%20Band%20-%20Fatshe%20leno%20la%20rona.ogg',
  cd:'https://upload.wikimedia.org/wikipedia/en/3/3f/Democratic_Republic_of_the_Congo%27s_national_anthem.ogg',
  cf:'https://commons.wikimedia.org/wiki/Special:FilePath/La%20Renaissance%20%281960s%20recording%29.ogg',
  cg:'https://commons.wikimedia.org/wiki/Special:FilePath/National%20anthem%20of%20the%20Republic%20of%20the%20Congo.oga',
  ci:'https://upload.wikimedia.org/wikipedia/commons/6/67/United_States_Navy_Band_-_National_Anthem_of_C%C3%B4te_D%27Ivoire_%22L%27Abidjanaise%22.ogg',
  cv:'https://commons.wikimedia.org/wiki/Special:FilePath/C%C3%A2ntico%20da%20Liberdade%20%28instrumental%29.ogg',
  dj:'https://commons.wikimedia.org/wiki/Special:FilePath/Djibouti%20anthem%20Somali%20lyrics.ogg',
  dz:'https://commons.wikimedia.org/wiki/Special:FilePath/Kassaman%20instrumental.ogg',
  eg:'https://commons.wikimedia.org/wiki/Special:FilePath/Bilady%2C%20Bilady%2C%20Bilady.ogg',
  eh:'https://upload.wikimedia.org/wikipedia/commons/0/0d/Yabaniy_es-sahara_SADR_anthem.ogg',
  er:'https://commons.wikimedia.org/wiki/Special:FilePath/National%20Anthem%20of%20Eritrea%20by%20US%20Navy%20Band.ogg',
  et:'https://commons.wikimedia.org/wiki/Special:FilePath/Wedefit%20Gesgeshi%20Widd%20Innat%20Ittyoppya.ogg',
  ga:'https://commons.wikimedia.org/wiki/Special:FilePath/La%20Concorde.ogg',
  gh:'https://commons.wikimedia.org/wiki/Special:FilePath/National%20Anthem%20of%20Ghana.ogg',
  gm:'https://upload.wikimedia.org/wikipedia/commons/0/05/For_The_Gambia_Our_Homeland_%28instrumental%29.ogg',
  gn:'https://commons.wikimedia.org/wiki/Special:FilePath/Libert%C3%A9.oga',
  gw:'https://commons.wikimedia.org/wiki/Special:FilePath/Anthem%20of%20Guinea%20Bissau.webm',
  gq:'https://commons.wikimedia.org/wiki/Special:FilePath/Equatorial%20Guinea%27s%20national%20anthem%2C%20performed%20by%20the%20United%20States%20Navy%20Band.oga',
  ke:'https://commons.wikimedia.org/wiki/Special:FilePath/National%20anthem%20of%20Kenya%2C%20performed%20by%20the%20United%20States%20Navy%20Band.wav',
  km:'https://commons.wikimedia.org/wiki/Special:FilePath/National%20anthem%20of%20the%20Comoros%2C%20performed%20by%20the%20U.S.%20Navy%20Band.oga',
  lr:'https://commons.wikimedia.org/wiki/Special:FilePath/Liberia%20National%20Anthem.ogg',
  ls:'https://commons.wikimedia.org/wiki/Special:FilePath/National%20anthem%20of%20Lesotho%2C%20performed%20by%20the%20U.S.%20Navy%20Band.wav',
  ly:'https://commons.wikimedia.org/wiki/Special:FilePath/Libya%2C%20Libya%2C%20Libya%20instrumental.ogg',
  ma:'https://commons.wikimedia.org/wiki/Special:FilePath/National%20Anthem%20of%20Morocco.ogg',
  mg:'https://commons.wikimedia.org/wiki/Special:FilePath/Ry%20Tanindrazanay%20malala%20%C3%B4%21%20%28instrumental%29.ogg',
  ml:'https://commons.wikimedia.org/wiki/Special:FilePath/Malian%20national%20anthem%2C%20performed%20by%20the%20United%20States%20Navy%20Band.oga',
  mr:'https://commons.wikimedia.org/wiki/Special:FilePath/United%20States%20Navy%20Band%20-%20Bil%C4%81da%20l-%CA%BEub%C4%81ti%20l-hud%C4%81ti%20l-kir%C4%81m.ogg',
  mu:'https://commons.wikimedia.org/wiki/Special:FilePath/Motherland%20%28instrumental%29.ogg',
  mw:'https://commons.wikimedia.org/wiki/Special:FilePath/Malawian%20national%20anthem.oga',
  mz:'https://commons.wikimedia.org/wiki/Special:FilePath/Mozambican%20national%20anthem%2C%20performed%20by%20the%20United%20States%20Navy%20Band.wav',
  na:'https://commons.wikimedia.org/wiki/Special:FilePath/Namibia%2C%20Land%20of%20the%20Brave%20%28OGG%29.ogg',
  ne:'https://commons.wikimedia.org/wiki/Special:FilePath/THE%20HONOR%20OF%20THE%20FATHERLAND.ogg',
  ng:'https://commons.wikimedia.org/wiki/Special:FilePath/Nigeria%20We%20Hail%20Thee.ogg',
  rw:'https://commons.wikimedia.org/wiki/Special:FilePath/Hymne%20National%20du%20Rwanda.ogg',
  sc:'https://commons.wikimedia.org/wiki/Special:FilePath/Koste%20Seselwa%20%28instrumental%29.ogg',
  sd:'https://commons.wikimedia.org/wiki/Special:FilePath/Sudanese%20national%20anthem%2C%20performed%20by%20the%20U.S.%20Navy%20Band.oga',
  sl:'https://commons.wikimedia.org/wiki/Special:FilePath/Sierra%20Leone%27s%20national%20anthem.ogg',
  sn:'https://upload.wikimedia.org/wikipedia/commons/8/8c/National_Anthem_of_Senegal.ogg',
  so:'https://commons.wikimedia.org/wiki/Special:FilePath/Somali%20national%20anthem%2C%20performed%20by%20the%20United%20States%20Navy%20Band.oga',
  ss:'https://commons.wikimedia.org/wiki/Special:FilePath/South%20Sudan%20Oyee%21%20%28instrumental%29.ogg',
  st:'https://commons.wikimedia.org/wiki/Special:FilePath/Independ%C3%AAncia%20total%20%28instrumental%29.ogg',
  sz:'https://commons.wikimedia.org/wiki/Special:FilePath/National%20anthem%20of%20the%20Kingdom%20of%20Eswatini.ogg',
  td:'https://commons.wikimedia.org/wiki/Special:FilePath/La%20Tchadienne%20%28instrumental%29.ogg',
  tg:'https://commons.wikimedia.org/wiki/Special:FilePath/Hymne%20du%20Togo%20-%20salut%20a%20toi.ogg',
  tn:'https://commons.wikimedia.org/wiki/Special:FilePath/Humat%20al-Hima.ogg',
  tz:'https://commons.wikimedia.org/wiki/Special:FilePath/Tanzanian%20national%20anthem%2C%20performed%20by%20the%20United%20States%20Navy%20Band.oga',
  ug:'https://commons.wikimedia.org/wiki/Special:FilePath/Ugandan%20national%20anthem%2C%20performed%20by%20the%20U.S.%20Navy%20Band.ogg',
  za:'https://commons.wikimedia.org/wiki/Special:FilePath/South%20African%20national%20anthem.oga',
  zm:'https://commons.wikimedia.org/wiki/Special:FilePath/National%20anthem%20of%20Zambia.oga',
  zw:'https://commons.wikimedia.org/wiki/Special:FilePath/National%20Anthem%20of%20Zimbabwe.ogg'
};
let anthemMedia = null;
let audioChannel = { type: null, id: null };
let activeCountryMap = null;
let countryPopTimer = null;
let countryUtilityTimer = null;
let weatherAskedFor = '';
let storySlideTimer = null;
let activeStoryIndex = 0;
let activeStoryFeed = [];
let storyQueueOpen = true;
const countryNameCollator = new Intl.Collator('en', { sensitivity: 'base' });
const sortedCountryIds = paths.map(path => path.id).sort((a, b) => {
  const nameA = COUNTRY_INFO[a]?.name || a;
  const nameB = COUNTRY_INFO[b]?.name || b;
  return countryNameCollator.compare(nameA, nameB) || a.localeCompare(b);
});
const track = document.getElementById('cv-track');
const dots = Array.from(document.querySelectorAll('.cv-dot'));
const audienceSelect = document.getElementById('cv-audience');
const audienceTabs = Array.from(document.querySelectorAll('.cv-audience-tab'));
if (audienceSelect && activeStoryLens !== 'general') audienceSelect.value = activeStoryLens;
updateStoryLensControls();
const mobileDossierMedia = window.matchMedia('(max-width: 720px)');
const countryFile = document.getElementById('cv-country-file');
const countryFileToggle = document.getElementById('cv-file-toggle');
const countryFileContent = document.getElementById('cv-file-content');
let currentSlideIndex = 0;
let activePanelIndex = 0;
const infoGridIndexByMode = { farmers: 0, investors: 0, diaspora: 0 };
let countryFileExpanded = false;
const countryCarousel = track?.parentElement;
countryCarousel?.addEventListener('scroll', () => {
  if (countryCarousel.scrollLeft !== 0) countryCarousel.scrollLeft = 0;
}, { passive: true });

function setCountryFileExpanded(expanded) {
  countryFileExpanded = !!expanded;
  countryFile?.classList.toggle('is-expanded', countryFileExpanded);
  countryFileToggle?.setAttribute('aria-expanded', String(countryFileExpanded));
  if (countryFileContent) {
    const collapsed = mobileDossierMedia.matches && !countryFileExpanded;
    countryFileContent.hidden = collapsed;
    countryFileContent.setAttribute('aria-hidden', String(collapsed));
  }
}

function syncCountryFileViewport() {
  setCountryFileExpanded(countryFileExpanded);
  updateSlidePos();
}

countryFileToggle?.addEventListener('click', () => {
  setCountryFileExpanded(!countryFileExpanded);
});
if (mobileDossierMedia.addEventListener) mobileDossierMedia.addEventListener('change', syncCountryFileViewport);
else mobileDossierMedia.addListener?.(syncCountryFileViewport);

// A sideways scroll by focus or a search is undone by the listener above, as it happens.
// Setting it back here as well measured the whole page on every tap (28 Dec 2026).
function updateSlidePos() {
  if (track) track.style.transform = 'translateX(-' + (activePanelIndex * 33.333333) + '%)';
  document.body.dataset.panel = String(activePanelIndex);
  dots.forEach(dot => {
    const selected = Number(dot.dataset.panel) === activePanelIndex;
    dot.setAttribute('aria-current', String(selected));
    dot.setAttribute('aria-selected', String(selected));
    dot.tabIndex = selected ? 0 : -1;
  });
  document.querySelectorAll('.cv-panel').forEach(panel => {
    const selected = Number(panel.dataset.panel) === activePanelIndex;
    panel.setAttribute('aria-hidden', String(!selected));
    if ('inert' in panel) panel.inert = !selected;
  });
  const pos = document.getElementById('cv-pos');
  if (pos && sortedCountryIds.length) pos.textContent = String(currentSlideIndex + 1).padStart(2, '0') + '/' + String(sortedCountryIds.length).padStart(2, '0');
  // Redraw the atlas after the panel has actually laid out, and re-check activeCountryMap
  // at call time rather than schedule time. Deep-linking to #/xx/atlas sets the panel
  // before the map data is attached, so the old guard skipped the redraw and nothing ran
  // afterwards: the canvas kept its 300x150 browser default and a 1169x320 CSS box
  // stretched it almost twofold. Two frames plus a settle pass covers the carousel
  // transform; the redraw is cheap and idempotent.
  const repaintAtlas = () => {
    if (!activeCountryMap) return;
    drawCountryMap(activeCountryMap.countryId, activeCountryMap.countryPath);
  };
  requestAnimationFrame(() => requestAnimationFrame(repaintAtlas));
  setTimeout(repaintAtlas, 250);
}

function setPanel(index) {
  activePanelIndex = Math.max(0, Math.min(2, Number(index) || 0));
  updateSlidePos();
  if (activePanelIndex === 1) {
    drawSignals();
    updateAudienceMeta();
    requestAnimationFrame(updateInfoNavState);
  }
  if (activePanelIndex === 2 && activeCountryMap) {
    preloadAdjacentCountryData(activeCountryMap.countryId);
  }
}

window.__resetPanel = () => setPanel(0);

// Signals of the country just opened, not drawn yet because its news came first.
let signalsDue = null;
function drawSignals() {
  const job = signalsDue;
  signalsDue = null;
  job?.();
}

function activeInfoGrid() {
  const mode = audienceSelect?.value || 'farmers';
  return document.querySelector('.audience-mode.cv-info-grid[data-mode="' + mode + '"]');
}

function infoGridMetrics(grid) {
  const firstCard = grid?.children[0];
  const gap = grid ? (parseFloat(getComputedStyle(grid).columnGap) || 14) : 14;
  const step = grid ? ((firstCard?.getBoundingClientRect().width || grid.clientWidth) + gap) : 1;
  const maxIndex = Math.max(0, (grid?.children.length || 1) - 1);
  return { step, maxIndex };
}

function rememberInfoGridPosition(grid = activeInfoGrid()) {
  if (!grid) return;
  const mode = grid.dataset.mode || 'farmers';
  if (mobileDossierMedia.matches) {
    infoGridIndexByMode[mode] = 0;
    return;
  }
  const { step, maxIndex } = infoGridMetrics(grid);
  infoGridIndexByMode[mode] = Math.max(0, Math.min(maxIndex, Math.round(grid.scrollLeft / step)));
}

function restoreInfoGridPosition(mode = audienceSelect?.value || 'farmers') {
  requestAnimationFrame(() => {
    const grid = document.querySelector('.audience-mode.cv-info-grid[data-mode="' + mode + '"]');
    if (!grid) return;
    if (mobileDossierMedia.matches) {
      infoGridIndexByMode[mode] = 0;
      grid.scrollLeft = 0;
      updateInfoNavState();
      return;
    }
    const { step, maxIndex } = infoGridMetrics(grid);
    const index = Math.max(0, Math.min(maxIndex, infoGridIndexByMode[mode] || 0));
    infoGridIndexByMode[mode] = index;
    grid.scrollLeft = index * step;
    updateInfoNavState();
  });
}

function updateInfoNavState() {
  const grid = activeInfoGrid();
  rememberInfoGridPosition(grid);
  const canScroll = !!grid && grid.scrollWidth > grid.clientWidth + 2;
  document.querySelectorAll('.cv-carousel-arrow[data-carousel="cv-info-grid"]').forEach(button => {
    button.disabled = !canScroll;
    if (!grid || !canScroll) {
      button.removeAttribute('data-edge');
      return;
    }
    const max = grid.scrollWidth - grid.clientWidth - 2;
    const atStart = grid.scrollLeft <= 2;
    const atEnd = grid.scrollLeft >= max;
    button.dataset.edge = button.dataset.direction === 'prev'
      ? String(atStart)
      : String(atEnd);
  });
  const meta = document.getElementById('cv-audience-meta');
  if (meta && grid) {
    const mode = audienceSelect?.value || 'farmers';
    const lens = audienceLabel(mode);
    const total = grid.children.length;
    const current = Math.min(total, (infoGridIndexByMode[mode] || 0) + 1);
    meta.textContent = total > 1 ? lens + ' · ' + current + '/' + total : lens;
  }
}

function scrollActiveInfoGrid(direction) {
  const grid = activeInfoGrid();
  if (!grid) return;
  if (mobileDossierMedia.matches) {
    grid.scrollLeft = 0;
    infoGridIndexByMode[grid.dataset.mode || 'farmers'] = 0;
    updateInfoNavState();
    return;
  }
  rememberInfoGridPosition(grid);
  const mode = grid.dataset.mode || 'farmers';
  const { step, maxIndex } = infoGridMetrics(grid);
  const delta = direction === 'prev' ? -1 : 1;
  const nextIndex = Math.max(0, Math.min(maxIndex, (infoGridIndexByMode[mode] || 0) + delta));
  infoGridIndexByMode[mode] = nextIndex;
  const next = nextIndex * step;
  animateScrollLeft(grid, next);
  setTimeout(updateInfoNavState, 420);
}

// Native smooth scrollTo() proved unreliable here (throttled frames abandon the animation and
// the grid never moves). This tween writes scrollLeft directly and a timeout guarantees arrival.
function animateScrollLeft(el, to, ms = 260) {
  const from = el.scrollLeft;
  if (Math.abs(to - from) < 2 || window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
    el.scrollLeft = to;
    return;
  }
  const t0 = performance.now();
  let done = false;
  const tick = now => {
    if (done) return;
    const t = Math.min(1, (now - t0) / ms);
    el.scrollLeft = from + (to - from) * (1 - Math.pow(1 - t, 3));
    if (t < 1) requestAnimationFrame(tick); else done = true;
  };
  requestAnimationFrame(tick);
  setTimeout(() => { if (!done) { done = true; el.scrollLeft = to; } }, ms + 120);
}

for (const pill of layerPills) {
  pill.addEventListener('click', () => {
    const key = pill.dataset.layer;
    const next = !(pill.getAttribute('aria-pressed') === 'true');
    pill.setAttribute('aria-pressed', String(next));
    mapLayers[key] = next;
    updateLayerStatus();
    if (activeCountryMap) {
      drawCountryMap(activeCountryMap.countryId, activeCountryMap.countryPath);
    }
  });
}

function updateLayerStatus() {
  const active = Object.values(mapLayers).filter(Boolean).length;
  // The pills already show what is on; "7 active overlays" said nothing more.
  if (layerStatus) layerStatus.textContent = active ? '' : 'All layers off';
  updateAtlasLegend(activeCountryMap?.countryId);
}
// The legend names only what this country's map shows: no Seaport for Chad, no Railway for
// Rwanda. Until the map's data is here every layer that is on keeps its line.
let atlasLegendKey = '';
function updateAtlasLegend(countryId) {
  const gis = countryId ? COUNTRY_GIS[countryId] : null;
  const key = [countryId, !!gis, !!(countryId && countryFacts(countryId)), JSON.stringify(mapLayers)].join('|');
  if (key === atlasLegendKey) return;
  atlasLegendKey = key;
  const infra = gis ? atlasInfraForCountry(countryId).filter(i => Number.isFinite(i.lon) && Number.isFinite(i.lat)) : [];
  const points = gis ? atlasFeaturePoints(countryId) : [];
  const shown = gis && {
    capital: atlasPlaces(countryId).some(p => p.capital),
    water: !!(gis.rivers?.length || gis.lakes?.length || points.some(p => p.kind === 'water')),
    landmark: points.some(p => p.kind !== 'water' && p.kind !== 'city'),
    seaport: infra.some(i => i.kind !== 'airport'),
    airport: infra.some(i => i.kind === 'airport'),
    road: !!(gis.roads?.major?.length || gis.roads?.secondary?.length),
    rail: !!countryRail(countryId)?.lines?.length
  };
  document.querySelectorAll('[data-legend-layer]').forEach(item => {
    item.hidden = !mapLayers[item.dataset.legendLayer] || !!(shown && !shown[item.dataset.legend]);
  });
}
updateLayerStatus();

function updateMapToolbarTitle() {
  if (!activeCountryMap) return;
  const info = COUNTRY_INFO[activeCountryMap.countryId];
  if (!info) return;
  if (mapToolbarRegion) mapToolbarRegion.textContent = info.region;
  if (mapToolbarCountry) mapToolbarCountry.textContent = info.name;
}

const mapFsBtn = document.getElementById('cv-map-fs');
const mapPortal = document.getElementById('cv-map-portal');
let mapOriginalParent = null;
let countryNavSerial = 0;
let countryNavBusy = false;

function setCountryNavBusy(busy) {
  countryNavBusy = !!busy;
  ['cv-prev', 'cv-next', 'cv-map-prev', 'cv-map-next'].forEach(id => {
    const button = document.getElementById(id);
    if (button) button.disabled = countryNavBusy;
  });
  if (mapPortal) mapPortal.setAttribute('aria-busy', String(countryNavBusy));
}

function updateMapPortalChrome() {
  updateMapToolbarTitle();
}

mapFsBtn.addEventListener('click', () => {
  const wrap = document.querySelector('.cv-map-wrap');
  document.getElementById('cv-layer-menu')?.removeAttribute('open');
  const isFs = !mapPortal.classList.contains('active');
  if (isFs) {
    mapOriginalParent = wrap.parentElement;
    mapPortal.classList.add('active');
    mapPortal.appendChild(wrap);
    updateMapPortalChrome();
    if (activeCountryMap) preloadAdjacentCountryData(activeCountryMap.countryId);
  } else {
    mapPortal.classList.remove('active');
    if (mapOriginalParent) mapOriginalParent.appendChild(wrap);
  }
  mapFsBtn.textContent = isFs ? '✕' : '⛶';
  mapFsBtn.title = isFs ? 'Exit fullscreen' : 'Toggle fullscreen';
  // Redraw SYNCHRONOUSLY, before the browser paints. The DOM change above has already resized the
  // canvas box; drawCountryMap reads the new size (getBoundingClientRect forces layout) and repaints
  // the bitmap at the correct aspect in this same task — so the browser never paints the old bitmap
  // stretched to the new shape (the "shape shift"). The ResizeObserver settle-redraw stays as a
  // backup for genuine window resizes.
  if (activeCountryMap) {
    drawCountryMap(activeCountryMap.countryId, activeCountryMap.countryPath);
  }
});

function updateCountryFileSummary(info) {
  if (!info) return;
  const name = document.getElementById('cv-file-name');
  const capital = document.getElementById('cv-file-capital');
  const population = document.getElementById('cv-file-pop');
  if (name) name.textContent = info.name;
  if (capital) capital.textContent = info.capital;
  if (population) population.textContent = formatCompactPop(livePopulation(info.pop, info.gr)) + ' people';
}

function openCountry(countryId, sourceElement = document.activeElement, options = {}) {
  const info = COUNTRY_INFO[countryId];
  const countryPath = pathById[countryId];
  if (!info) return;
  const wasOpen = countryView.classList.contains('open');
  // Paging to the next country keeps the reader's place, on phone and desktop alike: a
  // reader down in a tab lands at the top of the same tab for the new country (not at a
  // pixel offset - the header above and the list below differ per country); a reader
  // still at the header stays there. A re-render of the same country (its data arriving)
  // moves nobody.
  const keepPanelStart = wasOpen && activeCountryMap?.countryId !== countryId &&
    countryView.scrollTop >= panelStartScrollTop() - 8;
  if (ROUTE_AUDIENCES.includes(options.audience) && audienceSelect) audienceSelect.value = options.audience;
  ensureCountryData(countryId);
  prefetchRelief(countryId);
  if (!wasOpen || activeCountryMap?.countryId !== countryId) glide.forget();
  // The element to return focus to on close: what opened the view, not the Next button.
  if (!wasOpen) lastFocus = sourceElement;
  document.getElementById('cv-region').textContent = info.region;
  document.getElementById('cv-name').textContent = info.name;
  document.getElementById('cv-dots-name').textContent = info.name;
  document.getElementById('cv-capital').textContent = info.capital;
  updateCountryFileSummary(info);
  renderAnthem(countryId, info);
  renderHeaderMeta(countryId, info);

  const flag = document.getElementById('cv-flag');
  flag.hidden = false;
  // 72 CSS px wide: a 160 px image is soft on a 3x phone, so offer 320 there.
  flag.srcset = 'https://flagcdn.com/w160/' + info.cc + '.png 2x, https://flagcdn.com/w320/' + info.cc + '.png 3x';
  flag.src = 'https://flagcdn.com/w80/' + info.cc + '.png';
  flag.alt = info.name + ' flag';
  // A flag that cannot load keeps its place: hidden outright, the rows under it jumped up.
  flag.style.visibility = '';
  flag.onerror = () => { flag.style.visibility = 'hidden'; };

  signalsDue = null;
  if (countryPopTimer) clearInterval(countryPopTimer);
  countryPopTimer = setInterval(() => {
    if (!document.hidden && activeCountryMap?.countryId === countryId) updateCountryFileSummary(info);
  }, 5000);
  if (countryUtilityTimer) clearInterval(countryUtilityTimer);
  countryUtilityTimer = null;
  stopAudioChannel();

  countryView.classList.add('open');
  setCountryFileExpanded(wasOpen && countryFileExpanded);
  document.body.style.overflow = 'hidden';
  updateOverlayAccessibility();
  currentSlideIndex = sortedCountryIds.indexOf(countryId);
  if (currentSlideIndex < 0) currentSlideIndex = 0;
  if (Number.isInteger(options.panel)) setPanel(options.panel);
  else if (!wasOpen && window.__resetPanel) window.__resetPanel();
  else updateSlidePos();
  renderCountryDesk(countryId, countryPath);
  // Paging through the Atlas: the neighbours' map data and relief load while this one is read.
  if (activePanelIndex === 2 || mapPortal?.classList.contains('active')) preloadAdjacentCountryData(countryId);
  updateStarButton(countryId);
  if (getWatchlist().includes(countryId)) {
    markCountrySeen(countryId);
    renderYourDesk();
  }
  syncRoute();
  signalsDue = () => {
    if (activeCountryMap?.countryId !== countryId) return;
    renderAlmanacFromGis(countryId, info);
    renderCropCalendar(countryId);
    renderForecast(countryId);
    renderInvestorPanel(countryId, info);
    renderDiasporaPanel(countryId, info);
    renderAudienceKpis(countryId, info);
    updateAudienceMeta();
  };
  if (activePanelIndex === 1) drawSignals();
  else afterPaint(drawSignals);
  updateMapToolbarTitle();
  updateMapPortalChrome();
  // What measures the page comes last and together, so it is laid out once, not four times.
  if (!wasOpen && mobileDossierMedia.matches) countryView.scrollTop = 0;
  fitCountryHeader();
  if (keepPanelStart) countryView.scrollTop = panelStartScrollTop();
  // A fresh open moves focus to Back. Paging leaves it on the control that paged, so Next
  // can be pressed again; Back sits in the sticky header, and focusing a sticky element
  // scrolls the view to the top - which is what threw readers out of the Atlas.
  if (!wasOpen) focusQuietly(backBtn);
  else if (!countryView.contains(document.activeElement)) focusQuietly(backBtn, { preventScroll: true });
  // A shared Atlas link on a low window opens on the whole map, as the Atlas tab does.
  if (!wasOpen && options.panel === 2 && !mobileDossierMedia.matches) showPanelStart(true);
}

// On a computer the tab row says which country this is once its name has scrolled away.
if (window.IntersectionObserver) {
  new IntersectionObserver(seen => {
    const last = seen[seen.length - 1];
    document.getElementById('cv-dots').classList.toggle('name-away', !last.isIntersecting && last.boundingClientRect.height > 0);
  }, { root: countryView, rootMargin: '-56px 0px 0px 0px' }).observe(document.getElementById('cv-name'));
}

// Header meta line: live USD reference rate and market code. Growth is said once, in Signals.
// FX may arrive after open — the fx-ready listener re-runs this.
function renderHeaderMeta(countryId, info) {
  const inv = investorForCountry(countryId, info);
  const fxWrap = document.getElementById('cv-fx');
  if (fxWrap) {
    fxWrap.style.display = 'none';
  }
  const exWrap = document.getElementById('cv-exch');
  if (exWrap) {
    exWrap.style.display = 'none';
  }
}

// The header is the same height for all 55 countries, so nothing under it moves when a
// reader pages from one to the next. A long name used to push the facts to a second line.
// Now a computer keeps one line: the region steps aside first (its place is known from the
// name), then the anthem's title is cut short. A phone sets a long name a little smaller.
function fitCountryHeader() {
  const main = document.querySelector('.cv-id-main'), facts = document.querySelector('.cv-id-meta');
  const title = document.querySelector('.cv-file-title strong');
  if (title) {
    title.style.fontSize = '';
    const room = title.parentElement.clientWidth, need = title.scrollWidth;
    if (room && need > room) title.style.fontSize = Math.max(20, Math.floor(parseFloat(getComputedStyle(title).fontSize) * room / need * 10) / 10) + 'px';
  }
  if (!main || !facts) return;
  main.classList.remove('is-tight', 'is-tighter');
  const anthem = document.getElementById('cv-anthem');
  const over = () => facts.scrollWidth > facts.clientWidth + 1;
  if (over() || (anthem && anthem.scrollWidth > anthem.clientWidth + 1)) main.classList.add('is-tight');
  if (over()) main.classList.add('is-tighter');   // growth is also under Signals
}
window.addEventListener('resize', fitCountryHeader);
document.fonts?.ready?.then(fitCountryHeader);

// The colours of each flag, in its own order, for the thin line under the country's header
// (27 Dec 2026). Read off the flags the page shows; white is kept where it stands between two.
const FLAG_LINE = {
  ao:'cc092f 000000 ffcb00', bf:'ef2b2d fcd116 009e49', bi:'c8102e 43b02a', bj:'008751 fcd116 e8112d', bw:'6da9d2 000000 6da9d2', cd:'007fff f6d519 ce1021',
  cf:'003082 289728 ffce00 d21034', cg:'009543 fbde4a dc241f', ci:'f77f00 ffffff 009e60', cm:'007a5e ce1126 fcd116', cv:'003893 cf2027 f7d116', dj:'6ab2e7 12ad2b d7141a',
  dz:'006633 d21034', eg:'ce1126 ffffff 000000', eh:'000000 c4111b 007a3d', er:'43b02a e4002b 418fde', et:'078930 fcdd09 da121a', ga:'009e60 fcd116 3a75c4',
  gh:'ce1126 fcd116 006b3f', gm:'ce1126 0c1c8c 3a7728', gn:'ce1126 fcd116 009460', gq:'3e9a00 0073ce e32118', gw:'ce1126 fcd116 009e49', ke:'000000 bb0000 006600',
  km:'ffd100 ef3340 003da5 009639', lr:'bf0a30 ffffff 002868', ls:'001489 000000 009a44', ly:'e70013 000000 239e46', ma:'c1272d 006233', mg:'fc3d32 ffffff 007e3a',
  ml:'14b53a fcd116 ce1126', mr:'d01c1f 00a95c ffd700', mu:'ea2839 1a206d ffd500 00a551', mw:'000000 ce1126 339e35', mz:'007168 000000 fce100 d21034', na:'003580 d21034 009543',
  ne:'e05206 ffffff 0db02b', ng:'008751 ffffff 008751', rw:'00a3e0 fad201 20603d', sc:'002f6c fed141 d22730 007a33', sd:'d21034 000000 007229', sl:'1eb53a ffffff 0072c6',
  sn:'00853f fdef42 e31b23', so:'418fde ffffff 418fde', ss:'000000 e22028 00914c 00b6f2', st:'009739 ffd100 ef3340', sz:'3e5eb9 ffd900 b10c0c', td:'002664 fecb00 c60c30',
  tg:'006a4e ffce00 d21034', tn:'e70013 ffffff e70013', tz:'1eb53a fcd116 000000 00a3dd', ug:'000000 fcdc04 d90000', za:'e03c31 001489 007749 ffb81c', zm:'198a00 d21034 ef7d00',
  zw:'006400 ffd200 d40000'
};
function paintFlagLine(countryId) {
  const list = (FLAG_LINE[countryId] || '').split(' ').filter(Boolean);
  if (!list.length) { countryView.style.removeProperty('--flag-line'); return; }
  const step = 100 / list.length;
  countryView.style.setProperty('--flag-line', 'linear-gradient(90deg,' + list.map((c, i) => '#' + c + ' ' + (i * step).toFixed(1) + '% ' + ((i + 1) * step).toFixed(1) + '%').join(',') + ')');
}

function renderAnthem(countryId, info) {
  paintFlagLine(countryId);
  const wrap = document.getElementById('cv-anthem-wrap');
  const label = document.getElementById('cv-anthem');
  const button = document.getElementById('cv-anthem-btn');
  const title = ANTHEM_TITLES[countryId] || info.name + ' anthem';
  const source = ANTHEM_AUDIO[countryId];
  if (!wrap || !label || !button) return;
  label.textContent = title;
  label.title = title;
  wrap.hidden = false;
  button.hidden = !source;
  button.classList.remove('playing');
  button.title = source ? 'Play anthem: ' + title : 'No verified anthem audio';
  button.onclick = source ? () => playAnthemPreview(countryId) : null;
}

function stopAudioChannel() {
  if (anthemMedia) {
    anthemMedia.pause();
    anthemMedia = null;
  }
  audioChannel = { type: null, id: null };
  document.querySelectorAll('#cv-anthem-btn').forEach(button => button.classList.remove('playing'));
}

window.addEventListener('asj:sound', stopAudioChannel);

async function playAnthemPreview(countryId) {
  const source = ANTHEM_AUDIO[countryId];
  const button = document.getElementById('cv-anthem-btn');
  if (!source || !button) return;
  if (audioChannel.type === 'anthem' && audioChannel.id === countryId) {
    stopAudioChannel();
    return;
  }
  stopAudioChannel();
  // One sound at a time: the anthem turns the reading voice off, and the voice turns the
  // anthem off (asj:sound, sent by story-kit.js when a story starts to play).
  try { window.ASJ_STORY_KIT?.stopListening?.(); } catch {}
  stopPodcast?.();
  audioChannel = { type: 'anthem', id: countryId };
  button.classList.add('playing');
  try {
    anthemMedia = new Audio(source);
    anthemMedia.volume = 0.72;
    anthemMedia.onended = stopAudioChannel;
    anthemMedia.onerror = () => {
      button.hidden = true;
      stopAudioChannel();
    };
    await anthemMedia.play();
  } catch {
    button.hidden = true;
    stopAudioChannel();
  }
}

function closeCountry() {
  hearMoved();
  countryNavSerial += 1;
  setCountryNavBusy(false);
  stopAudioChannel();
  countryView.classList.remove('open');
  const wireOpen = document.getElementById('wire-view')?.classList.contains('open');
  if (!wireOpen && !storyReader?.classList.contains('open')) document.body.style.overflow = '';
  updateOverlayAccessibility();
  if (countryPopTimer) clearInterval(countryPopTimer);
  if (countryUtilityTimer) clearInterval(countryUtilityTimer);
  countryPopTimer = null;
  countryUtilityTimer = null;
  if (shouldRestoreCountryFocus(lastFocus)) {
    lastFocus.focus();
  } else if (document.activeElement && document.activeElement.blur) {
    document.activeElement.blur();
  }
  if (isTouchLikePointer()) resumeCityTicker();
  syncRoute();
}

function resumeCityTicker() {
  if (!tickerEl) return;
  requestAnimationFrame(() => {
    const focused = document.activeElement;
    if (focused?.closest?.('#ticker')) focused.blur();
    cityTicker?.resume();
  });
}

function isTouchLikePointer() {
  return window.matchMedia('(pointer:coarse)').matches ||
    window.matchMedia('(hover:none)').matches ||
    window.matchMedia('(max-width:720px)').matches;
}

function shouldRestoreCountryFocus(element) {
  if (!element || !element.focus) return false;
  if (isTouchLikePointer() && element.closest && element.closest('.ticker')) return false;
  return true;
}

async function openCountryByOffset(offset) {
  if (!sortedCountryIds.length) return;
  const next = (currentSlideIndex + offset + sortedCountryIds.length) % sortedCountryIds.length;
  const countryId = sortedCountryIds[next];
  const sourceElement = document.activeElement;
  const fromCountryId = activeCountryMap?.countryId;
  const serial = ++countryNavSerial;

  // Detailed country chunks replace the intentionally simplified landing-map outline.
  // In fullscreen that swap reads as a deformed intermediate shape, so keep the current
  // completed atlas on screen until the destination's final geometry is ready.
  if (mapPortal?.classList.contains('active') && !COUNTRY_DETAIL[countryId]) {
    setCountryNavBusy(true);
    try {
      await loadCountryData(countryId);
      if (
        serial !== countryNavSerial ||
        !countryView.classList.contains('open') ||
        activeCountryMap?.countryId !== fromCountryId
      ) return;
    } finally {
      if (serial === countryNavSerial) setCountryNavBusy(false);
    }
  }

  if (serial !== countryNavSerial) return;
  openCountry(countryId, sourceElement);
}

// Who the panel is for, in the reader's words ("capital lens" was the desk's).
function audienceLabel(mode) {
  return mode === 'investors' ? 'For investors' : mode === 'diaspora' ? 'For the diaspora' : 'For farmers';
}

function updateAudienceMeta() {
  const meta = document.getElementById('cv-audience-meta');
  const mode = audienceSelect?.value || 'farmers';
  document.body.dataset.audience = mode;
  audienceTabs.forEach(tab => tab.setAttribute('aria-pressed', String(tab.dataset.audience === mode)));
  if (meta) meta.textContent = audienceLabel(mode);
  restoreInfoGridPosition(mode);
  renderSignalsTabs(mode);
  if (mode === 'investors') refitHeatTickers();
}

/* Signals on phones: one section at a time, picked from a row of tabs (24 Dec 2026). The
   sections stack into some 3,000px there. Links that scrolled to a section kept landing
   short or past it on real iPhones; headings that folded open (10 Nov) hid every section
   behind an arrow, and the owner disliked them. A tab swaps the section in place, so
   nothing has to scroll, and each section ends with a button to the next one. Overview is
   the "At a glance" cards. Computers have the same row since 25 Dec 2026 (the owner's call),
   with two arrows at its end; a sideways swipe on a trackpad or a touch screen slides on. */
const signalsTabByMode = {};
const SIGNALS_TAB_NAME = { 'Next 7 days': 'Weather', 'Largest cities': 'Cities', 'Ports & airports': 'Transport', 'Season Calendar': 'Seasons', 'Exchange & Listings': 'Stock market', 'Currency converter': 'Converter', 'Remittances & connection': 'Remittances' };

function signalsSections(mode) {
  const grid = document.querySelector('.audience-mode.cv-info-grid[data-mode="' + mode + '"]');
  return grid ? Array.from(grid.children).filter(el => el.querySelector(':scope > .cv-section-head h4')) : [];
}

function renderSignalsTabs(mode = audienceSelect?.value || 'farmers') {
  const body = document.querySelector('#cv-panel-signals .cv-panel-body');
  const sections = signalsSections(mode);
  if (!body || !sections.length) return;
  let bar = document.getElementById('cv-sig-tabs'), next = document.getElementById('cv-sig-next');
  if (!bar) {
    bar = document.createElement('div');
    bar.id = 'cv-sig-tabs';
    bar.className = 'cv-sig-tabs';
    bar.setAttribute('role', 'group');
    bar.setAttribute('aria-label', 'Sections');
    body.prepend(bar);
    next = document.createElement('button');
    next.type = 'button';
    next.id = 'cv-sig-next';
    next.className = 'cv-sig-next';
    body.append(next);
    const pick = event => {
      const button = event.target.closest('[data-sig-tab],[data-sig-step]');
      if (!button) return;
      slideSignalsTab(button.dataset.sigStep ? (signalsTabByMode[bar.dataset.mode] ?? -1) + Number(button.dataset.sigStep) : Number(button.dataset.sigTab));
    };
    bar.addEventListener('click', pick);
    next.addEventListener('click', pick);
    bar.addEventListener('keydown', event => {
      const step = { ArrowLeft: -1, ArrowRight: 1 }[event.key];
      if (!step || !event.target.closest('.cv-sig-tab')) return;
      event.preventDefault();
      if (slideSignalsTab((signalsTabByMode[bar.dataset.mode] ?? -1) + (LANG?.dir === 'rtl' ? -step : step))) bar.querySelector('.cv-sig-tab[aria-pressed="true"]')?.focus({ preventScroll: true });
    });
  }
  bar.dataset.mode = mode;
  const names = ['Overview'].concat(sections.map(section => {
    const title = section.querySelector(':scope > .cv-section-head h4');
    // The English title: in another language the text on the page is already translated.
    title.dataset.title = title.dataset.title || title.textContent.replace(/\s+/g, ' ').trim();
    // Where the page was translated before this ran, the title is matched in that language:
    // French showed "Calendrier des cultures" on some visits and "Saisons" on others.
    const full = Object.keys(SIGNALS_TAB_NAME).find(name => name === title.dataset.title || pageWord(name) === title.dataset.title);
    return SIGNALS_TAB_NAME[full] || title.dataset.title;
  }));
  bar.innerHTML = names.map((name, i) => '<button type="button" class="cv-sig-tab" data-sig-tab="' + (i - 1) + '">' + escapeHtml(mapLabel(name)) + '</button>').join('') +
    '<span class="cv-sig-arrows">' + [['Previous section', '\u2039', -1], ['Next section', '\u203a', 1]].map(([name, sign, step]) =>
      '<button type="button" data-sig-step="' + step + '" aria-label="' + escapeHtml(pageWord(name)) + '"><span aria-hidden="true">' + sign + '</span></button>').join('') + '</span>';
  showSignalsTab(mode, signalsTabByMode[mode] ?? -1);
}

// index -1 is the overview.
function showSignalsTab(mode, index) {
  const bar = document.getElementById('cv-sig-tabs'), next = document.getElementById('cv-sig-next');
  const sections = signalsSections(mode);
  if (!bar || bar.dataset.mode !== mode) return;
  if (!(index >= -1 && index < sections.length)) index = -1;
  signalsTabByMode[mode] = index;
  document.getElementById('cv-panel-signals').classList.toggle('is-overview', index < 0);
  sections.forEach((section, i) => section.classList.toggle('is-shown', i === index));
  let shown = null, following = null;
  bar.querySelectorAll('.cv-sig-tab').forEach(tab => {
    const on = Number(tab.dataset.sigTab) === index;
    tab.setAttribute('aria-pressed', String(on));
    if (on) shown = tab;
    if (Number(tab.dataset.sigTab) === index + 1) following = tab;
  });
  // Keep the chosen tab in view by moving the row itself, never the page.
  if (shown) bar.scrollLeft = shown.offsetLeft - (bar.clientWidth - shown.offsetWidth) / 2;
  bar.style.top = ((document.querySelector('.cv-header')?.offsetHeight || 0) + (document.getElementById('cv-dots')?.offsetHeight || 0) - 1) + 'px';
  bar.querySelectorAll('[data-sig-step]').forEach(arrow => {
    const to = index + Number(arrow.dataset.sigStep);
    arrow.disabled = to < -1 || to >= sections.length;
  });
  next.hidden = !following;
  if (following) {
    next.dataset.sigTab = String(index + 1);
    next.innerHTML = '<span>' + escapeHtml(mapLabel('Next')) + '</span> <b>' + escapeHtml(following.textContent) + '</b> <span aria-hidden="true">' + (document.documentElement.dir === 'rtl' ? '\u2190' : '\u2192') + '</span>';
  }
  // Content drawn while hidden had no width; tickers refit themselves once shown.
  if (index >= 0 && mode === 'investors') refitHeatTickers();
}

// To a section on a computer: it slides in from the side it lies on. False when there is none.
function slideSignalsTab(index) {
  const mode = document.getElementById('cv-sig-tabs')?.dataset.mode, sections = signalsSections(mode);
  const from = signalsTabByMode[mode] ?? -1;
  if (!mode || !(index >= -1 && index < sections.length)) return false;
  showSignalsTab(mode, index);
  showPanelStart();
  const shown = index < 0 ? document.getElementById('cv-glance') : sections[index];
  if (index !== from && !mobileDossierMedia.matches && !calmMotion() && shown?.animate) {
    const side = (index > from ? 28 : -28) * (LANG?.dir === 'rtl' ? -1 : 1);
    shown.animate([{ transform: 'translateX(' + side + 'px)', opacity: 0 }, { transform: 'none', opacity: 1 }], { duration: 190, easing: 'cubic-bezier(.2,.7,.2,1)' });
  }
  return true;
}

// The scroll position that puts the top of the panels just under the sticky header and
// tab row (both sticky on phone and desktop).
function panelStartScrollTop() {
  const body = document.querySelector('.cv-body');
  const carousel = document.querySelector('.cv-carousel');
  const headerHeight = document.querySelector('.cv-header')?.offsetHeight || 0;
  const navHeight = document.getElementById('cv-dots')?.offsetHeight || 0;
  return Math.max(0, (body?.offsetTop || 0) + (carousel?.offsetTop || 0) - headerHeight - navHeight);
}

// A tab opens at its top, as the next country does. Phones always bring the panels up
// under the tab row (they start below the fold); a computer when the reader is already down
// in a panel, or when the section or the map they picked would end below the window.
function showPanelStart(atOnce) {
  if (!countryView.classList.contains('open')) return;
  requestAnimationFrame(() => {
    if (activePanelIndex === 2 && activeCountryMap) syncMobileAtlasStage(activeCountryMap.countryId, activeCountryMap.countryPath, false);
    const above = !mobileDossierMedia.matches && countryView.scrollTop < panelStartScrollTop() - 8;
    if (above && !cutOff()) return;
    countryView.scrollTo({ top: panelStartScrollTop(), behavior: above && !atOnce && !calmMotion() ? 'smooth' : 'auto' });
  });
}

function cutOff() {
  const mode = audienceSelect?.value || 'farmers', tab = signalsTabByMode[mode] ?? -1;
  const shown = activePanelIndex === 1 ? (tab < 0 ? document.getElementById('cv-glance') : signalsSections(mode)[tab])
    : activePanelIndex === 2 ? document.querySelector('#cv-panel-atlas .cv-map-legend') : null;
  return !!shown && shown.getBoundingClientRect().bottom > window.innerHeight;
}

backBtn.addEventListener('click', closeCountry);
document.getElementById('cv-prev')?.addEventListener('click', () => openCountryByOffset(-1));
document.getElementById('cv-next')?.addEventListener('click', () => openCountryByOffset(1));
document.getElementById('cv-map-prev')?.addEventListener('click', () => openCountryByOffset(-1));
document.getElementById('cv-map-next')?.addEventListener('click', () => openCountryByOffset(1));
dots.forEach(dot => dot.addEventListener('click', () => {
  const to = Number(dot.dataset.panel), same = to === activePanelIndex;
  const y = same ? 0 : glide.leave(to);
  setPanel(to);
  syncRoute();
  if (y) glide.jump(y); else showPanelStart();
}));

/* Opening a page puts the keyboard on Back, and a browser draws its thick ring there when
   the page itself did it (a shared link, a reload). The ring is for people using the keyboard,
   so until a key has been pressed it is left off; the first key brings it back. */
let keysInUse = false;
addEventListener('keydown', () => {
  keysInUse = true;
  document.querySelector('.focus-quiet')?.classList.remove('focus-quiet');
}, { capture: true, passive: true });
addEventListener('pointerdown', () => { keysInUse = false; }, { capture: true, passive: true });
function focusQuietly(el, options) {
  if (!el) return;
  if (!keysInUse) {
    el.classList.add('focus-quiet');
    // Leaving for another window or app blurs it too, but it is still the page's place: stay quiet.
    const off = () => {
      if (document.activeElement === el) return;
      el.classList.remove('focus-quiet');
      el.removeEventListener('blur', off);
    };
    el.addEventListener('blur', off);
  }
  el.focus(options);
}

/* Moving like a good app (24 Dec 2026, after the owner's recording of X).
   - The bars step aside while reading down and come back on the way up: on phones, and
     since 25 Dec on computers too, where a mouse moved to the top brings them back as well.
   - A finger drags from News to Signals, tab by tab, to Atlas, and the next page comes
     along under it, already at the place where the reader left it.
   Only transforms move, so nothing is laid out again while the finger is down. */
const calmMotion = () => window.matchMedia('(prefers-reduced-motion:reduce)').matches;

function barsStepAside(scroller, host, from, measure, busy) {
  let last = 0, run = 0;
  const away = on => {
    if (on === host.classList.contains('bars-away') || (on && busy?.())) return;
    if (on) measure?.();
    host.classList.toggle('bars-away', on);
  };
  host.addEventListener('pointermove', event => { if (event.pointerType === 'mouse' && event.clientY < 48) { away(false); run = 0; } }, { passive:true });
  scroller.addEventListener('scroll', () => {
    const y = scroller.scrollTop, by = y - last;
    last = y;
    if (!by) return;
    run = (run > 0) === (by > 0) ? run + by : by;
    if (y <= from() + 4) away(false);
    else if (run > 28 && y < scroller.scrollHeight - scroller.clientHeight) away(true);
    else if (run < -14 && y < scroller.scrollHeight - scroller.clientHeight - 60) away(false);
  }, { passive:true });
  // A jump made by the page itself is not the reader reading.
  return { show: () => away(false), jump: y => { scroller.scrollTop = y; last = scroller.scrollTop; run = 0; } };
}

// One finger, sideways. The phone's own back swipe, pinches, fields, selected text, and
// anything that scrolls sideways by itself (a table, a row of tabs) keep theirs.
function trackSwipe(el, on) {
  const EDGE = 24;
  let start = null, x = 0;
  const own = node => {
    if (node.closest('input,select,textarea,audio,[role="slider"]')) return true;
    for (; node && node !== el; node = node.parentElement) {
      if (node.scrollWidth > node.clientWidth + 4 && /auto|scroll/.test(getComputedStyle(node).overflowX)) return true;
    }
    return false;
  };
  const stop = () => { const moved = start?.sideways; start = null; if (moved) on.cancel(); };
  el.addEventListener('touchstart', event => {
    if (event.touches.length !== 1) { stop(); return; }
    const t = event.touches[0];
    if (!on.ready(event.target) || t.clientX < EDGE || t.clientX > window.innerWidth - EDGE || (window.visualViewport?.scale || 1) > 1.05) return;
    if (own(event.target) || String(window.getSelection?.() || '')) return;
    start = { x: t.clientX, y: t.clientY, at: Date.now(), sideways: false };
    x = 0;
  }, { passive:true });
  el.addEventListener('touchmove', event => {
    if (!start) return;
    if (event.touches.length !== 1) { stop(); return; }
    x = event.touches[0].clientX - start.x;
    const y = event.touches[0].clientY - start.y;
    if (!start.sideways) {
      if (Math.max(Math.abs(x), Math.abs(y)) < 10) return;
      if (Math.abs(x) < Math.abs(y) * 1.4) { start = null; return; }
      start.sideways = true;
    }
    on.move(x);
  }, { passive:true });
  el.addEventListener('touchend', () => {
    if (!start) return;
    const { sideways, at } = start;
    start = null;
    if (sideways) on.end(Math.abs(x) > 36 && Math.abs(x) / Math.max(1, Date.now() - at) > 0.4);
  }, { passive:true });
  el.addEventListener('touchcancel', stop, { passive:true });
}

const glide = (() => {
  const panels = [0, 1, 2].map(i => document.querySelector('.cv-panel[data-panel="' + i + '"]'));
  const bars = barsStepAside(countryView, countryView, panelStartScrollTop, () => countryView.style.setProperty('--bars',
    (document.querySelector('.cv-header')?.offsetHeight || 0) + (document.getElementById('cv-dots')?.offsetHeight || 0) - 1));
  const places = {};                     // where the reader left each panel of this country
  let page = null, dx = 0, leaving = false;
  const right = () => (LANG?.dir === 'rtl' ? -1 : 1);
  // Has the reader scrolled past the country's name? A page too short to scroll that far
  // (Atlas on a tall phone) moves them up without their asking, and "cut" remembers that.
  let cut = null;
  const still = () => cut !== null && Math.abs(countryView.scrollTop - cut) < 3;
  const passed = () => countryView.scrollTop >= panelStartScrollTop() - 8 || still();
  const go = y => {
    const before = still();
    bars.jump(y);
    const now = countryView.scrollTop;
    cut = now < y - 2 || (before && now < panelStartScrollTop() - 8) ? now : null;
  };
  // The place to return to in a panel, or 0 for its start. Leaving remembers this one.
  const leave = to => {
    if (!mobileDossierMedia.matches) return 0;
    const start = panelStartScrollTop(), y = countryView.scrollTop;
    places[activePanelIndex] = y > start + 40 ? y : 0;
    return passed() ? places[to] || 0 : 0;
  };
  // What lies one step on: the next Signals tab, or the next panel.
  const beside = step => {
    if (activePanelIndex === 1) {
      const mode = audienceSelect?.value || 'farmers', sections = signalsSections(mode);
      const glance = document.getElementById('cv-glance'), at = signalsTabByMode[mode] ?? -1, tab = at + step;
      if (tab >= -1 && tab < sections.length) return { mode, tab, now: at < 0 ? glance : sections[at], next: tab < 0 ? glance : sections[tab] };
    }
    const panel = activePanelIndex + step;
    return panels[panel] ? { panel, now: panels[activePanelIndex], next: panels[panel] } : null;
  };
  const put = (x, ms) => [[page.now, x], [page.next, x + page.side * countryView.clientWidth], [page.tail, x]].forEach(([el, at]) => {
    if (!el) return;
    el.style.transition = ms && !calmMotion() ? 'transform ' + ms + 'ms cubic-bezier(.2,.7,.2,1)' : 'none';
    el.style.transform = 'translate3d(' + at + 'px,0,0)';
  });
  const clear = () => {
    if (page) [page.now, page.next, page.tail].forEach(el => { if (el) { el.style.transition = el.style.transform = el.style.top = ''; el.classList.remove('is-peek'); } });
    page = null; dx = 0; leaving = false;
  };
  const show = x => {
    const side = x < 0 ? 1 : -1;
    if (page && page.side === side) return;
    clear();
    const found = beside(side * right());
    page = { ...(found || { now: beside(-side * right())?.now || panels[activePanelIndex], next: null }), side };
    page.tail = page.tab === undefined ? null : document.getElementById('cv-sig-next');
    if (!found) return;
    const y = countryView.scrollTop, start = panelStartScrollTop(), top = page.now.getBoundingClientRect().top;
    if (page.tab !== undefined) {
      // A tab starts right under the row of tabs, wherever the page is.
      page.at = document.getElementById('cv-sig-tabs').getBoundingClientRect().bottom + 12;
    } else {
      const back = leave(page.panel);
      if (!back) bars.show();
      page.y = back || (passed() ? start : y);
      page.at = top + y - page.y;
    }
    page.next.classList.add('is-peek');
    page.next.style.top = (page.at - page.next.offsetParent.getBoundingClientRect().top) + 'px';
    page.at = page.next.getBoundingClientRect().top;
    if (page.mode === 'investors') refitHeatTickers();
    if (page.panel === 2 && activeCountryMap) requestAnimationFrame(() => drawCountryMap(activeCountryMap.countryId, activeCountryMap.countryPath));
  };
  const land = () => {
    const { mode, tab, panel, next, at, y } = page;
    clear();
    if (tab !== undefined) {
      showSignalsTab(mode, tab);
      go(countryView.scrollTop + next.getBoundingClientRect().top - at);
    } else {
      setPanel(panel);
      syncRoute();
      go(y);
    }
    // A short page cannot always sit where it slid in: it settles instead of jumping.
    const off = at - next.getBoundingClientRect().top;
    if (Math.abs(off) < 2 || calmMotion()) return;
    bars.show();
    next.style.transition = 'none';
    next.style.transform = 'translate3d(0,' + off + 'px,0)';
    next.getBoundingClientRect();
    next.style.transition = 'transform 200ms cubic-bezier(.2,.7,.2,1)';
    next.style.transform = 'translate3d(0,0,0)';
    setTimeout(() => { if (page?.next !== next && page?.now !== next) next.style.transition = next.style.transform = ''; }, 220);
  };
  const back = () => { if (!page) return; const was = page; dx = 0; put(0, 200); setTimeout(() => { if (page === was && !dx && !leaving) clear(); }, 220); };
  trackSwipe(document.querySelector('.cv-body'), {
    ready: target => mobileDossierMedia.matches && !leaving && !!target.closest('.cv-carousel') && !target.closest('.cv-map-stage'),
    move: x => { show(x); dx = page.next ? x : x / 5; put(dx, 0); },
    end: fast => {
      if (!page) return;
      if (!page.next || !(fast || Math.abs(dx) > countryView.clientWidth * 0.3)) { back(); return; }
      leaving = true;
      put(-page.side * countryView.clientWidth, 200);
      setTimeout(land, calmMotion() ? 0 : 210);
    },
    cancel: back
  });
  return { leave, jump: go, forget: () => { clear(); cut = null; [0, 1, 2].forEach(i => delete places[i]); bars.show(); } };
})();
// The same step from section to section on a computer: a sideways swipe on a trackpad, or a
// finger on a laptop's touch screen. One swipe, one section, however long it runs on.
(() => {
  const area = document.getElementById('cv-panel-signals');
  if (!area) return;
  const step = by => slideSignalsTab((signalsTabByMode[audienceSelect?.value || 'farmers'] ?? -1) + by * (LANG?.dir === 'rtl' ? -1 : 1));
  const sideways = node => {
    for (; node && node !== area; node = node.parentElement) {
      if (node.scrollWidth > node.clientWidth + 4 && /auto|scroll/.test(getComputedStyle(node).overflowX)) return true;
    }
    return false;
  };
  let sum = 0, last = 0, done = false;
  area.addEventListener('wheel', event => {
    if (mobileDossierMedia.matches || event.ctrlKey || event.shiftKey || Math.abs(event.deltaX) < Math.abs(event.deltaY) * 1.5 || sideways(event.target)) return;
    event.preventDefault();
    if (event.timeStamp - last > 180) { sum = 0; done = false; }
    last = event.timeStamp;
    sum += event.deltaX;
    if (!done && Math.abs(sum) > 60) { done = true; step(sum > 0 ? 1 : -1); }
  }, { passive:false });
  let moved = 0;
  trackSwipe(area, {
    ready: () => !mobileDossierMedia.matches,
    move: x => { moved = x; },
    end: fast => { if (fast || Math.abs(moved) > 90) step(moved < 0 ? 1 : -1); moved = 0; },
    cancel: () => { moved = 0; }
  });
})();
document.getElementById('cv-dots')?.addEventListener('keydown', event => {
  if (!['ArrowLeft', 'ArrowRight', 'Home', 'End'].includes(event.key)) return;
  event.preventDefault();
  const next = event.key === 'Home' ? 0
    : event.key === 'End' ? dots.length - 1
    : (activePanelIndex + (event.key === 'ArrowLeft' ? -1 : 1) + dots.length) % dots.length;
  setPanel(next);
  dots[next]?.focus({ preventScroll: true });
  syncRoute();
  showPanelStart();
});
document.querySelectorAll('.cv-carousel-arrow[data-carousel="cv-info-grid"]').forEach(button => {
  button.addEventListener('click', () => scrollActiveInfoGrid(button.dataset.direction || 'next'));
});
document.querySelectorAll('.audience-mode.cv-info-grid').forEach(grid => {
  grid.addEventListener('scroll', () => {
    rememberInfoGridPosition(grid);
    updateInfoNavState();
  }, { passive: true });
});
audienceSelect?.addEventListener('change', () => {
  // Picks which Signals set to show, nothing more. It used to set the story lens too,
  // which - with the lens chosen only in the Wire - would quietly filter the Wire to
  // whichever Signals tab was last opened.
  updateAudienceMeta();
  if (!activeCountryMap) { syncRoute(); return; }
  const countryId = activeCountryMap.countryId;
  const info = COUNTRY_INFO[countryId];
  renderAudienceKpis(countryId, info);
  renderGlance(countryId);
  syncRoute();
});
audienceTabs.forEach(tab => tab.addEventListener('click', () => {
  if (!audienceSelect) return;
  const mode = tab.dataset.audience || 'farmers';
  audienceSelect.value = mode;
  if (mobileDossierMedia.matches) infoGridIndexByMode[mode] = 0;
  audienceSelect.dispatchEvent(new Event('change'));
  showPanelStart();
}));
document.addEventListener('fx-ready', () => {
  if (!activeCountryMap) return;
  const countryId = activeCountryMap.countryId;
  const info = COUNTRY_INFO[countryId];
  renderDiasporaPanel(countryId, info);
  renderHeaderMeta(countryId, info);
  renderAudienceKpis(countryId, info);
  renderGlance(countryId);
});
// A word of the country pages in the reader's language: the front page's own list first
// (mapLabel), then the longer one that loads for these pages (data/lang-<lang>-words.js).
function pageWord(english) { const own = mapLabel(english); return own !== english ? own : (LANG && ((LANG.words && LANG.words[english]) || (LANG.places && LANG.places[english]))) || english; }

// Listen to the news (25 Dec 2026): the stories of a list one after the other (story-kit.js
// mountListen). Since 26 Dec each is its recording, whole; a story without one has its
// headline and summary read in the phone's own voice. While it reads,
// a small bar at the foot of the screen names the story and holds pause, next and stop, so
// the reader can scroll on or put the phone down. For someone driving, cooking or who would
// rather hear it than read it. In another language it shows only where the phone has that
// voice. rows(): [{ el, title, texts }] as the list stands when the reader taps Listen.
let hearBar = null;
// Since 27 Dec 2026 it goes on while the reader opens a story or another country, and one
// story read from its own page does the same. The front page is the one place it stops: the
// bar would cover the top stories there.
let hearing = null;
const hearKeys = list => list.map(r => r.key || r.title).join('|');
function hearMoved() {
  setTimeout(() => {
    const onPage = countryView.classList.contains('open') || storyReader?.classList.contains('open') || document.getElementById('wire-view')?.classList.contains('open');
    if (!onPage) try { window.ASJ_STORY_KIT?.stopListening?.(); } catch {}
  }, 80);
}
function mountHearList(hostId, rows, single) {
  const host = document.getElementById(hostId);
  if (!host || !window.ASJ_STORY_KIT?.mountListen) return;
  if (!single) host.hidden = !rows().length;
  if (host.hidden && !single) return;
  // The page being read, drawn again or come back to: its button and its marks are put back.
  if (hearing && hearing.api?.busy()) {
    const fresh = rows();
    if (fresh.length && hearKeys(fresh) === hearKeys(hearing.reading)) {
      host.className = 'asj-listen';
      host.replaceChildren(...hearing.api.controls);
      host.hidden = false;
      hearing.reading = fresh;
      hearing.mark();
      return;
    }
  }
  let api = null, state = 'idle';
  const me = { reading: [], now: -1, api: null, mark: () => me.reading.forEach((r, n) => r.el?.classList.toggle('is-read-aloud', n === me.now)) };
  const word = t => (LANG && ((LANG.app && LANG.app[t]) || window.ASJ_MAP_NAME?.(t))) || t;
  const face = () => {
    const button = hearing === me && hearBar?.querySelector('.hear-play');
    if (!button) return;
    button.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="' + (state === 'paused' ? 'M8 5.5v13l10.5-6.5z' : 'M7 5h3.6v14H7zM13.4 5H17v14h-3.6z') + '"/></svg>';
    button.setAttribute('aria-label', word(state === 'paused' ? 'Resume reading' : 'Pause reading'));
  };
  const starts = () => { let n = 0; return me.reading.map(r => { const at = n; n += r.texts.length; return at; }); };
  const bar = () => {
    if (me.now < 0) {
      if (hearing !== me) return;
      hearing = null;
      hearBar?.remove(); hearBar = null;
      document.documentElement.classList.remove('asj-hearing');
      return;
    }
    if (!hearBar || hearing !== me) {
      hearing = me;
      hearBar?.remove();
      hearBar = document.createElement('div');
      hearBar.className = 'hear-bar';
      hearBar.setAttribute('role', 'region');
      hearBar.innerHTML = '<button type="button" class="hear-play"></button><button type="button" class="hear-now"><small></small><span></span></button>' +
        (me.reading.length > 1 ? '<button type="button" class="hear-next"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 5.5v13l9.5-6.5zM16 5.5h3v13h-3z"/></svg></button>' : '') +
        '<button type="button" class="hear-stop"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18"/></svg></button>';
      document.body.appendChild(hearBar);
      document.documentElement.classList.add('asj-hearing');
      hearBar.setAttribute('aria-label', word('Reading aloud'));
      face();
      hearBar.querySelector('.hear-next')?.setAttribute('aria-label', word('Next story'));
      hearBar.querySelector('.hear-stop').setAttribute('aria-label', word('Stop'));
      hearBar.querySelector('.hear-play').onclick = () => api?.toggle();
      hearBar.querySelector('.hear-stop').onclick = () => { api?.stop(); host.querySelector('.asj-listen-play')?.focus({ preventScroll: true }); };
      const next = hearBar.querySelector('.hear-next');
      if (next) next.onclick = () => { const at = starts(); if (me.now + 1 < at.length) api?.skip(at[me.now + 1]); else api?.stop(); };
      // The story being read opens, and the reading goes on.
      hearBar.querySelector('.hear-now').onclick = event => {
        const from = me.reading[me.now]?.from;
        if (!from || (storyReader?.classList.contains('open') && storyRecordKey(activeReaderRecord) === storyRecordKey(from))) return;
        openStoryReader(from.story, from.context, event.currentTarget);
      };
    }
    const row = me.reading[me.now];
    hearBar.querySelector('small').textContent = me.reading.length > 1 ? (me.now + 1) + ' / ' + me.reading.length : row.where || word('Reading aloud');
    hearBar.querySelector('.hear-now span').textContent = row.title;
  };
  try {
    api = me.api = window.ASJ_STORY_KIT.mountListen(host, () => { me.reading = rows(); return me.reading.flatMap(r => r.texts); }, {
      lang: LANG ? LANG.code : 'en',
      ...(single || {
        label: 'Listen to these stories',
        tracks: () => me.reading.flatMap(r => r.texts.map(() => ({ key: r.key, title: r.title })))
      }),
      roam: true,
      onPart: i => {
        const at = starts();
        me.now = i < 0 ? -1 : at.reduce((n, from, row) => (i >= from ? row : n), 0);
        me.mark();
        bar();
      },
      onState: s => { state = s; face(); }
    });
  } catch {}
}
const hearRow = (el, title, more) => {
  const text = sel => (el.querySelector(sel)?.textContent || '').trim();
  // The story's recording is listed as "cc/slug", in the language it is shown in.
  const from = findPublishedStory((el.matches('[data-story-key]') ? el : el.querySelector('[data-story-key]'))?.dataset.storyKey);
  const key = from?.story.slug && (from.story.lang || '') === (LANG ? LANG.code : '') ? from.context.countryCode + '/' + from.story.slug : '';
  return { el, key, from, title: text(title), texts: more.concat(title).map(text).filter(Boolean) };
};
function mountCountryListen() {
  mountHearList('cv-listen', () => Array.from(document.querySelectorAll('#cv-cards .cv-news-row')).map(el => {
    const row = hearRow(el, '.cv-brief-title', []);
    const dek = (el.querySelector('.cv-brief-dek')?.textContent || '').trim();
    if (dek) row.texts.push(dek);
    return row;
  }).filter(row => row.title));
}
// Today's stories: the first ten on the page as it is filtered, each with its country.
function mountWireListen() {
  mountHearList('wire-listen', () => Array.from(document.querySelectorAll('#wire-results .wire-hero,#wire-results .wire-item')).slice(0, 10).map(el => {
    const hero = el.classList.contains('wire-hero');
    const row = hearRow(el, hero ? '.wire-hero-title' : '.wire-item-title', ['.wire-item-country']);
    const sum = (el.querySelector(hero ? '.wire-hero-sum' : '.wire-item-sum')?.textContent || '').trim();
    if (sum) row.texts.push(sum);
    return row;
  }).filter(row => row.title));
}
// The podcast on the front page (28 Dec 2026, the owner: "it shouldn't hide in the drop
// down"). The day's show (data/podcast.json, scripts/voice-daily.py) behind one play button:
// in the top bar of a phone, in a card under the date on a computer. It plays where it is
// pressed and goes on while the reader opens stories, with the bar at the foot of the screen;
// on the front page the button itself shows the time, so nothing covers the top stories. The
// place is kept under the key /listen/ uses, so either one carries on from the other. A
// language without a recording of its own gets the English one, and says so.
let stopPodcast = null;
(function frontPodcast() {
  const row = document.querySelector('.landing-core > .landing-stage-row');
  if (!row || typeof window.Audio !== 'function') return;
  const KEY = 'asj:listen';
  const VIEWS = [countryView, document.getElementById('wire-view'), storyReader].filter(Boolean);
  const word = t => (LANG && ((LANG.app && LANG.app[t]) || window.ASJ_MAP_NAME?.(t))) || t;
  const clock = s => Math.floor(s / 60) + ':' + String(Math.floor(s % 60)).padStart(2, '0');
  const face = on => '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="' + (on ? 'M7 5h3.6v14H7zM13.4 5H17v14h-3.6z' : 'M8 5.5v13l10.5-6.5z') + '"/></svg>';
  let show = null, own = true, clip = null, wanted = 0, begun = false, bar = null, drawn = '';
  const kept = () => { try { return JSON.parse(localStorage.getItem(KEY)) || {}; } catch { return {}; } };
  const keep = at => { try { localStorage.setItem(KEY, JSON.stringify({ url: show.url, at: Math.floor(at) })); } catch {} };
  const playing = () => !!clip && !clip.paused && !clip.ended;
  const place = () => (clip && clip.readyState > 0 && !wanted ? clip.currentTime : wanted);
  const storyNow = () => (show.stories || []).filter(s => place() >= s.at - 0.5).pop() || null;

  const pill = document.createElement('button');
  pill.type = 'button';
  pill.className = 'pod-pill';
  pill.innerHTML = '<span class="pod-face"><i></i><span></span></span>';
  const wide = pill.cloneNode(true);
  const card = document.createElement('div');
  card.className = 'pod-card';
  card.innerHTML = '<button type="button" class="pod-go"><i></i><span class="pod-text"><b></b><small></small></span></button>' +
    '<a class="pod-more"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9 5l7 7-7 7"/></svg></a>';
  const buttons = [pill, wide, card.querySelector('.pod-go')];

  function paint() {
    const on = playing(), at = place(), now = begun ? storyNow() : null, more = card.querySelector('.pod-more');
    const day = show.day === latestBriefDate() ? word('Top stories') : Number(show.day.slice(8)) + ' ' + (LANG?.months?.[Number(show.day.slice(5, 7)) - 1] || new Date(show.day + 'T00:00:00Z').toLocaleDateString('en-GB', { month: 'short', timeZone: 'UTC' }));
    const line = now ? now.h : [day, word('{n} min').replace('{n}', Math.max(1, Math.round(show.s / 60)))].concat(own ? [] : word('In English')).join(' \u00b7 ');
    const time = begun ? clock(at) : '';
    const mark = [on, time, line, word('Podcast'), !!bar].join('|');
    if (mark === drawn) return;
    drawn = mark;
    const says = word(on ? 'Pause the podcast' : 'Play the podcast');
    for (const b of buttons) {
      if (b.getAttribute('aria-label') !== says) { b.setAttribute('aria-label', says); b.querySelector('i').innerHTML = face(on); }
    }
    for (const p of [pill, wide]) p.querySelector('span > span').textContent = time || word('Podcast');
    card.querySelector('b').textContent = word('Podcast') + (time ? ' ' + time : '');
    card.querySelector('small').textContent = line;
    card.style.setProperty('--at', (begun && show.s ? at / show.s * 100 : 0) + '%');
    more.href = '/listen/' + (LANG ? '?lang=' + LANG.code : '');
    more.setAttribute('aria-label', word('Listen to the news'));
    if (!bar) return;
    bar.querySelector('.hear-play').innerHTML = face(on);
    bar.querySelector('.hear-play').setAttribute('aria-label', says);
    bar.querySelector('small').textContent = word('Podcast') + ' ' + clock(at);
    bar.querySelector('.hear-now span').textContent = now ? now.h : word('Top stories');
  }
  function openNow(event) {
    const now = storyNow(), rank = now ? (AI_BRIEFS[now.cc] || []).findIndex(s => String(s?.slug || '').slice(-6) === now.slug.slice(-6)) : -1;
    const from = rank < 0 ? null : findPublishedStory('slot:' + now.cc + ':' + rank);
    if (from && storyRecordKey(from) !== storyRecordKey(storyReader?.classList.contains('open') ? activeReaderRecord : null)) openStoryReader(from.story, from.context, event.currentTarget);
  }
  // The bar at the foot of the screen, off the front page only.
  function sync() {
    const away = begun && VIEWS.some(v => v.classList.contains('open'));
    if (away && !bar) {
      bar = document.createElement('div');
      bar.className = 'hear-bar';
      bar.setAttribute('role', 'region');
      bar.setAttribute('aria-label', word('Podcast'));
      bar.innerHTML = '<button type="button" class="hear-play"></button><button type="button" class="hear-now"><small></small><span></span></button>' +
        '<button type="button" class="hear-next"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 5.5v13l9.5-6.5zM16 5.5h3v13h-3z"/></svg></button>' +
        '<button type="button" class="hear-stop"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18"/></svg></button>';
      bar.querySelector('.hear-play').onclick = toggle;
      bar.querySelector('.hear-now').onclick = openNow;
      bar.querySelector('.hear-next').onclick = () => step(1);
      bar.querySelector('.hear-stop').onclick = halt;
      bar.querySelector('.hear-next').setAttribute('aria-label', word('Next story'));
      bar.querySelector('.hear-stop').setAttribute('aria-label', word('Stop'));
      document.body.appendChild(bar);
      document.documentElement.classList.add('asj-hearing');
    } else if (!away && bar) {
      bar.remove();
      bar = null;
      document.documentElement.classList.remove('asj-hearing');
    }
    paint();
  }
  function move(to) {
    to = Math.max(0, Math.min(show.s - 1, to));
    if (clip && clip.readyState > 0) clip.currentTime = to; else wanted = to;
    paint();
  }
  function step(by) {
    const list = show.stories || [], at = list.indexOf(storyNow()) + by;
    if (list[at]) { move(list[at].at); if (!playing()) play(); }
  }
  // The phone's own controls, on its locked screen or its headphones.
  function session(on) {
    try {
      const m = navigator.mediaSession;
      if (on) m.metadata = new MediaMetadata({ title: word('Podcast'), artist: 'The African Street Journal', artwork: [{ src: '/icon-512.png', sizes: '512x512', type: 'image/png' }] });
      for (const [name, job] of [['play', play], ['pause', () => clip.pause()], ['nexttrack', () => step(1)], ['previoustrack', () => step(-1)], ['seekbackward', () => move(place() - 15)], ['seekforward', () => move(place() + 15)]]) {
        try { m.setActionHandler(name, on ? job : null); } catch {}
      }
    } catch {}
  }
  function play() {
    if (!clip) {
      clip = new Audio();
      clip.preload = 'none';
      clip.addEventListener('loadedmetadata', () => { if (wanted) { clip.currentTime = wanted; wanted = 0; } });
      clip.addEventListener('timeupdate', () => { if (wanted || !begun) return; paint(); if (Math.floor(clip.currentTime) % 5 === 0) keep(clip.currentTime); });
      clip.addEventListener('play', paint);
      clip.addEventListener('pause', () => { if (begun && !clip.ended && clip.currentTime) keep(clip.currentTime); paint(); });
      clip.addEventListener('ended', () => { keep(0); clip.currentTime = 0; halt(); });
      clip.addEventListener('error', halt);
      clip.src = show.url;
    }
    // One sound at a time: a story being read and an anthem stop.
    stopAudioChannel();
    try { window.ASJ_STORY_KIT?.stopListening?.(); } catch {}
    if (!begun) {
      const was = kept();
      if (was.url === show.url && was.at > 5 && was.at < show.s - 10) { if (clip.readyState > 0) clip.currentTime = was.at; else wanted = was.at; }
      // The time takes the place of the word, and the button keeps its width.
      for (const p of [pill, wide]) { const f = p.querySelector('.pod-face'); if (f.offsetWidth) f.style.minWidth = f.offsetWidth + 'px'; }
    }
    begun = true;
    session(true);
    const p = clip.play();
    if (p && p.catch) p.catch(e => { if (e && e.name !== 'AbortError') halt(); });
    sync();
  }
  function halt() {
    if (!begun) return;
    if (clip) { if (clip.currentTime && !clip.ended) keep(clip.currentTime); clip.pause(); }
    begun = false;
    wanted = 0;
    session(false);
    sync();
  }
  function toggle() { if (playing()) clip.pause(); else play(); }
  stopPodcast = halt;
  window.addEventListener('asj:sound', halt);

  const load = () => fetch('/data/podcast.json', { cache: 'no-cache' }).then(r => (r.ok ? r.json() : null)).then(all => {
    const mine = LANG && all?.[LANG.code]?.[0];
    show = mine || all?.en?.[0];
    if (!show?.url || !/^\d{4}-\d\d-\d\d$/.test(show.day || '')) return;
    own = !LANG || !!mine;
    buttons.forEach(b => b.addEventListener('click', toggle));
    const watch = new MutationObserver(sync);
    VIEWS.forEach(v => watch.observe(v, { attributes: true, attributeFilter: ['class'] }));
    paint();
    document.querySelector('.mobile-masthead .lang-pick--m')?.after(pill);
    document.querySelector('.masthead-right')?.prepend(wide);
    row.before(card);
  }).catch(() => {});
  (window.requestIdleCallback || (fn => setTimeout(fn, 600)))(load, { timeout: 1500 });
}());
document.getElementById('cv-copy-brief')?.addEventListener('click', async event => {
  if (!activeCountryMap) return;
  const ok = await copyPlainText(countryBriefText(activeCountryMap.countryId));
  pulseButtonLabel(event.currentTarget, ok ? 'Copied' : 'Could not copy');
});
document.addEventListener('keydown', event => {
  if (event.key === 'Escape' && countryView.classList.contains('open') && !storyReader?.classList.contains('open')) closeCountry();
});

// aria-modal promises focus stays inside the dialog; without a trap, Tab walks out into the
// hidden landing page behind it. Wrap focus at both ends for any open modal container.
function trapFocus(container) {
  if (!container) return;
  container.addEventListener('keydown', e => {
    if (e.key !== 'Tab' || !container.classList.contains('open')) return;
    const focusables = Array.from(container.querySelectorAll(
      'a[href],button:not([disabled]),input:not([disabled]),select:not([disabled]),textarea:not([disabled]),[tabindex]:not([tabindex="-1"])'
    )).filter(el => el.offsetParent !== null);
    if (!focusables.length) return;
    const first = focusables[0], last = focusables[focusables.length - 1];
    if (e.shiftKey && document.activeElement === first) { last.focus(); e.preventDefault(); }
    else if (!e.shiftKey && document.activeElement === last) { first.focus(); e.preventDefault(); }
  });
}
trapFocus(countryView);
trapFocus(document.getElementById('wire-view'));
trapFocus(storyReader);

// What opens is let in at once, so it can take the keyboard. What it covers is shut off
// right after the first picture: the map alone took a sixth of the tap (28 Dec 2026).
function updateOverlayAccessibility() {
  blockCovered(false);
  afterPaint(() => blockCovered(true));
}
function blockCovered(shut) {
  const main = document.querySelector('main');
  const wireView = document.getElementById('wire-view');
  const wireOpen = wireView?.classList.contains('open');
  const countryOpen = countryView.classList.contains('open');
  const storyOpen = storyReader?.classList.contains('open');
  const setBlocked = (element, blocked) => {
    if (!element || (blocked && !shut)) return;
    element.setAttribute('aria-hidden', String(blocked));
    if ('inert' in element) element.inert = blocked;
  };
  setBlocked(main, wireOpen || countryOpen || storyOpen);
  setBlocked(document.querySelector('.masthead'), wireOpen || countryOpen || storyOpen);
  setBlocked(document.querySelector('.sub-rule'), wireOpen || countryOpen || storyOpen);
  setBlocked(countryView, !countryOpen || wireOpen || storyOpen);
  setBlocked(wireView, !wireOpen || storyOpen);
  setBlocked(storyReader, !storyOpen);
}
updateOverlayAccessibility();
window.addEventListener('resize', () => {
  if (!activeCountryMap) return;
  requestAnimationFrame(() => drawCountryMap(activeCountryMap.countryId, activeCountryMap.countryPath));
});

function landmarksForCountry(countryId) {
  const gis = (typeof COUNTRY_GIS !== 'undefined' && COUNTRY_GIS[countryId]) || null;
  const detail = (typeof COUNTRY_DETAIL !== 'undefined' && COUNTRY_DETAIL[countryId]) || null;
  const src = (gis && (gis.landmarks || gis.places)) || (detail && detail.landmarks) || [];
  return Array.isArray(src) ? src : [];
}

function renderCountryDesk(countryId, countryPath) {
  const stories = storyFeedForCountry(countryId);
  const landmarks = landmarksForCountry(countryId);
  activeCountryMap = { countryId, countryPath, stories, landmarks };
  activeStoryFeed = stories;
  // Extreme-aspect countries (Gambia ~4:1) letterbox badly in the fixed 4:3 box — let the
  // embedded canvas flatten toward the country's own shape. Fullscreen is untouched (the
  // portal rule sets aspect-ratio:auto, which beats these custom properties).
  const detailBounds = (COUNTRY_DETAIL[countryId] || countryPath || {}).bbox;
  const countryAspect = detailBounds && detailBounds.height > 0 ? detailBounds.width / detailBounds.height : 0;
  if (countryAspect > 2.2) {
    countryMapCanvas.style.setProperty('--map-aspect', Math.min(3, countryAspect * 0.9).toFixed(2) + ' / 1');
    countryMapCanvas.style.setProperty('--map-minh', '210px');
  } else {
    countryMapCanvas.style.removeProperty('--map-aspect');
    countryMapCanvas.style.removeProperty('--map-minh');
  }
  renderNewsPanel(countryId, stories);
  renderEarlierStories(countryId);
  renderFollowNudge(countryId);
  renderAtlasAltText(countryId);
  if (activePanelIndex === 2 || mapPortal?.classList.contains('active')) {
    preloadAdjacentCountryData(countryId);
  }
  // Fullscreen country changes must replace the header and final map in the same paint.
  if (mapPortal?.classList.contains('active')) {
    drawCountryMap(countryId, countryPath);
  } else {
    requestAnimationFrame(() => drawCountryMap(countryId, countryPath));
  }
}

function renderNewsPanel(countryId, stories) {
  renderBriefDesk(countryId);
}

// The ASJ desk hasn't filed from most countries yet. Rather than a dead-end placeholder, the
// News panel opens on a "Country File": a desk briefing composed from the layers we already
// source and label — every line traceable, nothing invented, and the season line is computed
// against today's date. Replaced automatically by ranked stories once the daily desk files.
function renderCountryFile(countryId) {
  const info = COUNTRY_INFO[countryId] || {};
  const inv = investorForCountry(countryId, info);
  const rows = [];
  const MONTHS = ['January','February','March','April','May','June','July','August','September','October','November','December'];

  let econ = '';
  if (inv.gdp) {
    econ = 'GDP <b>' + escapeHtml(inv.gdp) + '</b>' +
      (Number.isFinite(inv.gdp_growth) ? ', growing <b>' + (inv.gdp_growth > 0 ? '+' : '') + inv.gdp_growth + '%</b> a year' : '') + '.';
    if (Array.isArray(inv.gdpSeries) && inv.gdpSeries.length >= 2) {
      const s = economySeriesSummary(inv);
      if (s && s.hasTrend) econ += ' Up from <b>$' + Math.round(s.first.value) + 'B</b> in ' + s.first.year + '.';
    }
    rows.push({ tag: inv.source === 'World Bank' ? 'World Bank ' + (inv.gdpYear || '') : 'Economy', text: econ });
  }

  const profile = marketProfileForCountry(countryId);
  rows.push(profile.exchange
    ? { tag: 'Exchange directory', text: 'Listed market: <b>' + escapeHtml(profile.exchange) + '</b> · ' + escapeHtml(profile.name) + (profile.market?.companies?.length ? ', tracking <b>' + profile.market.companies.length + '</b> listings.' : '.') }
    : { tag: 'Exchange directory', text: 'No verified domestic securities exchange.' });

  const rate = (window.__FX || {})[inv.currency];
  if (Number.isFinite(rate)) {
    rows.push({ tag: 'Exchange rate', text: '$1 buys <b>' + formatFxRate(rate) + ' ' + escapeHtml(inv.currency) + '</b> at today\'s reference rate.' });
  }

  const crops = farmExportsForCountry(countryId).slice(0, 3).filter(c => CROP_SEASONS[c]);
  if (crops.length) {
    const month = new Date().getMonth() + 1;
    const status = crops.map(crop => {
      const spec = seasonSpecForCountry(countryId, crop);
      const h = spec.h || [], s = spec.s || [];
      if (h.includes(month)) return '<b>' + escapeHtml(crop) + '</b> ' + seasonHarvestLabel(spec).toLowerCase() + ' window open';
      if (s.includes(month)) return '<b>' + escapeHtml(crop) + '</b> ' + seasonPlantLabel(spec).toLowerCase() + ' window open';
      const nextH = h.length ? h.find(m => m > month) || h[0] : null;
      return nextH ? '<b>' + escapeHtml(crop) + '</b> ' + seasonHarvestLabel(spec).toLowerCase() + ' opens ' + MONTHS[nextH - 1] : '<b>' + escapeHtml(crop) + '</b>';
    });
    const faoCount = crops.filter(crop => seasonSpecForCountry(countryId, crop)?.source === 'FAO').length;
    const calSource = faoCount === crops.length ? 'FAO' : faoCount ? 'FAO and typical months' : 'typical months';
    rows.push({ tag: 'Crop calendar · ' + calSource, text: status.join(' · ') + '.' });
  }

  const remit = countryFact(countryId, 'remitUsd');
  if (remit) {
    rows.push({ tag: 'World Bank ' + remit.y, text: 'Remittances received: <b>' + escapeHtml(formatFactValue('usd', remit.v)) + '</b> a year.' });
  }

  const port = countryPorts(countryId)[0];
  const airport = countryAirports(countryId)[0];
  const links = [port ? port.name + ' (seaport)' : '', airport ? airport.name : ''].filter(Boolean);
  rows.push({ tag: 'Ports · airports', text: 'Capital <b>' + escapeHtml(info.capital || '—') + '</b>' + (links.length ? '; main links <b>' + links.map(escapeHtml).join('</b> and <b>') + '</b>.' : '.') });

  return '<div class="cv-brief-desk cv-deskfile">' +
    '<div class="cv-brief-head"><span class="t">' + (LANG ? escapeHtml(pageWord('Country file')) : 'Country <b>file</b>') + '</span><span class="m">From public data</span></div>' +
    rows.map(r => '<div class="cv-df-row"><span class="cv-df-tag">' + r.tag + '</span><p>' + r.text + '</p></div>').join('') +
    '<div class="cv-df-note">No stories from ' + escapeHtml(info.name || 'this country') + ' in today\'s edition. They appear here when outlets report from it.</div>' +
  '</div>';
}

const STORY_REGISTRY = new Map();
let storyReaderLastFocus = null;
let activeReaderRecord = null;
let activeReaderQueue = [];
let activeReaderNextKey = '';
let activeWireStoryKeys = [];

// Search normalisation. Two things the wire search did not do.
//
// It stripped no accents, so a reader who spells their own country correctly got fewer
// results than one who did not: "senegal" matched two stories and "senegal" with the
// acute matched none. NFD splits a letter from its combining mark and the mark is then
// dropped, which is the same treatment ConvertTo-NewsText already applies on the desk
// side - the browser simply never got it.
//
// It also searched only headline, dek, why, topic, source and country. The desk writes
// about 250 original stories a day and none of their prose was reachable: "inflation"
// returned nothing while three stories discussed it, "drought" nothing while four did.
function foldForSearch(text) {
  return String(text || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .trim();
}

// Built once per story when the index is built. Folding six fields plus three
// paragraphs on every keystroke, across every story, is work that never changes.
// The words of a question that carry its meaning: question words, fillers and "news" go,
// so "what's the latest news on maize in Kenya?" searches for maize and kenya.
const ASK_STOP = new Set(('what whats what\'s is are was were the a an in on of for to about at from by with and or ' +
  'how why who where when which does do did has have had there this that these those any some ' +
  'happening happened happen going latest news today now this week tell me show give find stories story ' +
  'please can could you i we our my it its into over under after before up down new ' +
  // 10 Dec 2026: "recent stories" searched for the word "recent" and found a trade fair.
  'recent recently newest important update updates briefing summary overview catch').split(' '));
function askTerms(folded) {
  return String(folded || '').replace(/[^\p{L}\p{N}\s-]/gu, ' ').split(/\s+/)
    .filter(w => w.length >= 2 && !ASK_STOP.has(w));
}

// Search (24 Dec 2026). A story and a query are both cut to bare words with a space at each
// end, so "ruto" finds the start of a word and not the middle of one, and Cote d'Ivoire is
// found with or without its accent and apostrophe.
function searchWords(text) {
  return foldedWords(foldForSearch(text));
}
function foldedWords(folded) {
  return ' ' + folded.replace(/[^\p{L}\p{N}]+/gu, ' ').trim() + ' ';
}
// What a story is searched by. "M-Pesa" is also typed "mpesa": words joined by a hyphen
// count as one word too.
function searchHay(text) {
  const folded = foldForSearch(text);
  // Only the few words that hold a hyphen are looked at closely.
  const joined = (folded.match(/\S*-\S*/g) || []).flatMap(w => w.match(/[\p{L}\p{N}]+(?:-[\p{L}\p{N}]+)+/gu) || []);
  return foldedWords(folded) + (joined.length ? joined.map(w => w.replace(/-/g, '')).join(' ') + ' ' : '');
}
// What readers type for a country besides its name. Capitals and cities are not here: a
// search for Nairobi wants Nairobi, not every story from Kenya.
const SEARCH_NAMES = {
  cd: ['drc', 'rdc', 'dr congo', 'd r congo', 'congo kinshasa', 'democratic republic of congo', 'democratic republic of the congo'],
  cg: ['congo brazzaville', 'republic of congo', 'republic of the congo'], ci: ['ivory coast', 'cote divoire', 'cote d ivoire'],
  cv: ['cape verde', 'cabo verde'], sz: ['swaziland', 'eswatini'], st: ['sao tome'], za: ['mzansi', 'rsa'],
  cf: ['central african republic'], eh: ['western sahara', 'sahrawi'], gm: ['the gambia', 'gambia'], mr: ['mauritanie', 'mauritania']
};
let searchCountryNames = null;
function countryNamesForSearch() {
  if (!searchCountryNames) {
    searchCountryNames = Object.entries(COUNTRY_INFO).flatMap(([code, info]) =>
      [...new Set([info.name, LANG && LANG.countries && LANG.countries[code], ...(SEARCH_NAMES[code] || [])]
        .filter(Boolean).map(n => searchWords(n).trim()))].filter(n => n.length >= 3).map(n => ({ code, n }))
    ).sort((a, b) => b.n.length - a.n.length);
  }
  return searchCountryNames;
}
// "/#/kenya" and "/#/KE" both mean Kenya. Anything else is no country at all.
function countryFromRoute(part) {
  let raw = String(part || '');
  try { raw = decodeURIComponent(raw); } catch {}
  const code = raw.trim().toLowerCase();
  if (Object.prototype.hasOwnProperty.call(COUNTRY_INFO, code)) return code;
  const name = searchWords(raw).trim();
  return (name && countryNamesForSearch().find(x => x.n === name)?.code) || '';
}
// items: { hay, head, code } made with searchWords(). Every word has to be in the story, a
// country counting as its own stories and those that name it. The phrase as typed comes
// first, then headlines. When no story holds every word, the nearest ones: a rare word
// (maize) weighs more than one half the paper uses (price).
function searchStories(items, query, exact) {
  const q = searchWords(query).trim();
  if (!q) return { items, loose: false };
  let rest = ' ' + q + ' ';
  const places = [];
  for (const { code, n } of countryNamesForSearch()) {
    const at = rest.indexOf(' ' + n + ' ');
    if (at < 0) continue;
    rest = rest.slice(0, at) + ' ' + rest.slice(at + n.length + 1);
    let place = places.find(x => x.code === code);
    if (!place) places.push(place = { code, names: countryNamesForSearch().filter(x => x.code === code).map(x => ' ' + x.n + ' ') });
  }
  let terms = askTerms(rest);
  if (!terms.length && !places.length) terms = q.split(' ');
  const forms = w => w.length > 4 && w.endsWith('ies') ? [w, w.slice(0, -3) + 'y'] : w.length > 3 && w.endsWith('s') && !w.endsWith('ss') ? [w, w.slice(0, -1)] : [w];
  const run = lead => {
    const words = terms.map(w => forms(w).map(f => lead + f));
    const has = (text, w) => w.some(f => text.includes(f));
    const near = [];
    const hits = [];
    const seen = words.map(() => 0);
    for (const it of items) {
      const inPlace = places.map(x => it.code === x.code || x.names.some(n => it.hay.includes(n)));
      const inText = words.map((w, i) => { const ok = has(it.hay, w); if (ok) seen[i]++; return ok; });
      if (inPlace.every(Boolean) && inText.every(Boolean)) {
        const rank = (terms.length > 1 && it.hay.includes(lead + q) ? 4 : 0) + (words.length && words.every(w => has(it.head, w)) ? 2 : 0) + (places.length && places.every(x => x.code === it.code) ? 1 : 0);
        hits.push({ it, rank });
      } else if (inPlace.some(Boolean) || inText.some(Boolean)) near.push({ it, inPlace, inText });
    }
    return { hits, near, seen };
  };
  // A word inside a word only when nothing starts with it (Arabic and Zulu put "the" and
  // "in" at the front of the word).
  let found = run(' ');
  if (!found.hits.length) { const inside = run(''); if (inside.hits.length || !found.near.length) found = inside; }
  if (found.hits.length) return { items: found.hits.sort((a, b) => b.rank - a.rank).map(x => x.it), loose: false };
  if (exact || terms.length + places.length < 2) return { items: [], loose: false };
  const weight = found.seen.map(n => n ? Math.log(1 + items.length / n) : 0);
  const near = found.near.map(x => ({ it: x.it, w: x.inText.reduce((a, ok, i) => a + (ok ? weight[i] : 0), 0) + x.inPlace.filter(Boolean).length * 2 }));
  const best = Math.max(0, ...near.map(x => x.w));
  return { items: near.filter(x => x.w >= best * 0.75).sort((a, b) => b.w - a.w).map(x => x.it), loose: true };
}

// How many letters are wrong, missing, extra or swapped between two words; most + 1 when
// it is more than that.
function lettersApart(a, b, most) {
  let before = null, last = Array.from({ length: b.length + 1 }, (_, i) => i);
  for (let i = 1; i <= a.length; i++) {
    const row = [i];
    for (let j = 1; j <= b.length; j++) {
      row[j] = Math.min(last[j] + 1, row[j - 1] + 1, last[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
      if (before && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) row[j] = Math.min(row[j], before[j - 2] + 1);
    }
    if (Math.min(...row) > most) return most + 1;
    before = last; last = row;
  }
  return last[b.length];
}
// A search that finds nothing may be a slip of the finger: "inflasion", "Mombassa". The
// nearest word the paper itself prints, for the reader to take or leave (24 Dec 2026). Only
// a word no story has, of five letters or more, and only one that then finds something.
let paperWords = { items: null, count: null };
function nearestSpelling(items, query) {
  if (paperWords.items !== items) {
    const count = new Map();
    for (const it of items) for (const w of new Set(it.hay.split(' '))) if (w.length > 3) count.set(w, (count.get(w) || 0) + 1);
    for (const { n } of countryNamesForSearch()) for (const w of n.split(' ')) if (w.length > 3) count.set(w, (count.get(w) || 0) + 2);
    paperWords = { items, count };
  }
  const { count } = paperWords;
  let changed = false;
  const words = searchWords(query).trim().split(' ').map(w => {
    if (w.length < 5 || w.length > 20) return w;
    const most = w.length > 7 ? 2 : 1;
    let best = '', off = most + 1, times = 0;
    for (const [x, n] of count) {
      if (x.startsWith(w)) return w;
      if (n < 2 || x[0] !== w[0] || Math.abs(x.length - w.length) > most) continue;
      const d = lettersApart(w, x, most);
      if (d < off || (d === off && d <= most && n > times)) { best = x; off = d; times = n; }
    }
    if (!best) return w;
    changed = true;
    return best;
  });
  const better = changed ? words.join(' ') : '';
  return better && searchStories(items, better, true).items.length ? better : '';
}

// Stories from past editions, one small file a week (data/search/<monday>.json, written with
// the story pages by build-static-pages.ps1; weeks.json lists them, newest first). Nothing
// is fetched until a reader searches, or opens a link to a story that has left the edition.
const OLDER = { weeks: null, next: 0, rows: [], busy: null };
// A headline that stays English on a page in another language says so (styles.css).
const IN_ENGLISH = LANG ? ' lang="en" data-en-tag="' + escapeHtml((LANG.app && LANG.app['In English']) || 'In English') + '"' : '';
// The past stories we have in the reader's language (data/earlier/<lang>/all.json):
// "/ke/some-slug/" -> its headline there and its address there.
let ownStories = null;
function loadOwnStories() {
  if (!LANG || !LANG.earlier) return Promise.resolve(new Map());
  if (!ownStories) {
    ownStories = fetch('data/earlier/' + LANG.code + '/all.json?v=' + encodeURIComponent(String(AI_BRIEFS_AT || '')), { credentials: 'same-origin' })
      .then(r => (r.ok ? r.json() : Promise.reject(new Error(String(r.status)))))
      .then(rows => new Map(rows.filter(r => Array.isArray(r) && r[1] && /^[a-z]{2}$/.test(String(r[0])) && /^[a-z0-9-]+$/.test(String(r[2])))
        .map(r => ['/' + r[0] + '/' + r[2] + '/', { h: String(r[1]), u: '/' + LANG.path + '/' + r[0] + '/' + r[2] + '/' }])))
      .catch(() => { ownStories = null; return new Map(); });
  }
  return ownStories;
}
function olderJson(name) {
  return fetch('data/search/' + name + '.json?v=' + encodeURIComponent(String(AI_BRIEFS_AT || '')), { credentials: 'same-origin' })
    // Not there at all is an empty list; a busy server is a failure to try again.
    .then(r => (r.ok ? r.json() : r.status === 404 ? [] : Promise.reject(new Error(String(r.status)))))
    .then(x => (Array.isArray(x) ? x : []));
}
function loadOlderStories(weeks) {
  if (OLDER.busy) return OLDER.busy;
  const list = OLDER.weeks ? Promise.resolve(OLDER.weeks) : olderJson('weeks').then(w => (OLDER.weeks = w.filter(x => /^\d{4}-\d\d-\d\d$/.test(x))));
  OLDER.busy = list.then(all => Promise.all([loadOwnStories()].concat(all.slice(OLDER.next, OLDER.next + weeks).map(olderJson)))).then(([own, ...files]) => {
    for (const file of files) {
      const rows = file.filter(r => Array.isArray(r) && Object.prototype.hasOwnProperty.call(COUNTRY_INFO, r[0]) && r[1] && /^[a-z0-9-]+$/.test(String(r[2])));
      for (const [code, title, slug, date, type] of rows) {
        const info = COUNTRY_INFO[code];
        const url = '/' + code + '/' + slug + '/';
        // Found by the words of either language, shown in the reader's.
        const mine = own.get(url);
        const head = searchHay(mine ? mine.h + ' ' + title : title);
        const names = info.name + ' ' + (type || '') + (LANG ? ' ' + ((LANG.countries && LANG.countries[code]) || '') + ' ' + ((LANG.topics && LANG.topics[type]) || '') : '');
        OLDER.rows.push({ code, cc: info.cc, country: info.name, title: mine ? mine.h : String(title), en: !!LANG && !mine, slug, url: mine ? mine.u : url, date: String(date || ''), type: String(type || 'News'), head, hay: head + searchWords(names).slice(1) });
      }
    }
    OLDER.next += files.length;
  }).finally(() => { OLDER.busy = null; });
  return OLDER.busy;
}
const olderLeft = () => !OLDER.weeks || OLDER.next < OLDER.weeks.length;

// One line at the foot of the screen, gone after a few seconds.
function asjNote(text) {
  document.querySelector('.asj-note')?.remove();
  const note = document.createElement('p');
  note.className = 'asj-note';
  note.setAttribute('role', 'status');
  document.body.appendChild(note);
  // Filled a moment later: a screen reader announces a change, not a box that arrives full.
  setTimeout(() => { note.textContent = text; note.classList.add('on'); }, 60);
  setTimeout(() => note.remove(), 9000);
}

function storySearchHaystack(story, context) {
  const sources = Array.isArray(story?.sources)
    ? story.sources.map(s => (s && (s.name || s.url)) || '').join(' ')
    : '';
  return foldForSearch([
    story?.headline,
    story?.dek,
    story?.why,
    story?.topic,
    context?.country,
    sources,
    storyParagraphs(story).join(' ')
  ].filter(Boolean).join(' '));
}

// The paragraphs of one story from its crawlable page (/<cc>/<slug>/, built nightly with
// the edition). Data-saver readers get prose this way instead of downloading all of it.
function fetchStoryParagraphs(story, countryCode) {
  if (!story?.slug || !/^[a-z]{2}$/.test(String(countryCode || ''))) return Promise.resolve(false);
  return fetch('/' + countryCode + '/' + encodeURIComponent(story.slug) + '/', { credentials: 'same-origin' })
    .then(response => response.ok ? response.text() : Promise.reject(new Error(String(response.status))))
    .then(html => {
      const doc = new DOMParser().parseFromString(html, 'text/html');
      const paragraphs = Array.from(doc.querySelectorAll('article.story > p:not([class])'), p => p.textContent.trim()).filter(Boolean);
      if (!paragraphs.length) return false;
      story.paragraphs = paragraphs;
      return true;
    })
    .catch(() => false);
}

function storyParagraphs(story) {
  const filed = Array.isArray(story?.paragraphs)
    ? story.paragraphs.map(paragraph => String(paragraph || '').trim()).filter(Boolean)
    : [];
  if (filed.length) return filed;
  const body = String(story?.body || '').trim();
  if (!body) return [];
  const paragraphs = body.split(/\n\s*\n/).map(paragraph => paragraph.trim()).filter(Boolean);
  return paragraphs.length ? paragraphs : [body];
}

function storyWordCount(story) {
  const filed = Number(story?.wordCount);
  if (Number.isFinite(filed) && filed > 0) return Math.round(filed);
  return storyParagraphs(story).join(' ').split(/\s+/).filter(Boolean).length;
}

function storyClientId(story, context = {}) {
  if (story?.articleId) return 'id:' + String(story.articleId);
  const code = String(context.countryCode || 'africa').toLowerCase();
  const rank = Number.isInteger(context.rank) ? context.rank : 0;
  return 'slot:' + code + ':' + rank;
}

function registerStory(story, context = {}) {
  const key = storyClientId(story, context);
  STORY_REGISTRY.set(key, { story, context });
  return key;
}

function findPublishedStory(clientId) {
  const id = String(clientId || '');
  if (STORY_REGISTRY.has(id)) return STORY_REGISTRY.get(id);
  const slot = /^slot:([a-z]{2}):(\d+)$/.exec(id);
  if (slot) {
    const story = AI_BRIEFS[slot[1]]?.[Number(slot[2])];
    if (story) return {
      story,
      context: {
        countryCode: slot[1],
        country: COUNTRY_INFO[slot[1]]?.name || slot[1].toUpperCase(),
        published: story.published || AI_BRIEFS_DATES[slot[1]] || AI_BRIEFS_AT,
        rank: Number(slot[2])
      }
    };
  }
  if (id.startsWith('id:')) {
    const wanted = id.slice(3);
    for (const [countryCode, stories] of Object.entries(AI_BRIEFS)) {
      const rank = (stories || []).findIndex(story => String(story?.articleId || '') === wanted);
      if (rank >= 0) {
        const story = stories[rank];
        return {
          story,
          context: {
            countryCode,
            country: COUNTRY_INFO[countryCode]?.name || countryCode.toUpperCase(),
            published: story.published || AI_BRIEFS_DATES[countryCode] || AI_BRIEFS_AT,
            rank
          }
        };
      }
    }
  }
  return null;
}

function storyRecordKey(record) {
  return record ? storyClientId(record.story, record.context) : '';
}

function globalReaderQueue() {
  const rows = [];
  Object.entries(AI_BRIEFS).forEach(([countryCode, stories]) => {
    (stories || []).forEach((story, rank) => {
      if (!story?.headline) return;
      rows.push({
        story,
        context: {
          countryCode,
          country: COUNTRY_INFO[countryCode]?.name || countryCode.toUpperCase(),
          published: story.published || AI_BRIEFS_DATES[countryCode] || AI_BRIEFS_AT,
          rank
        },
        score: storyLensRank(story, activeStoryLens, rank),
        rank
      });
    });
  });
  return rows
    .sort((a, b) => b.score - a.score || a.rank - b.rank || a.context.country.localeCompare(b.context.country))
    .map(({ story, context }) => ({ story, context }));
}

function readerQueueFromSource(sourceElement, currentRecord) {
  let keys = [];
  if (sourceElement?.closest?.('#wire-results') && activeWireStoryKeys.length) {
    keys = activeWireStoryKeys.slice();
  } else if (sourceElement?.closest?.('#cv-cards')) {
    keys = Array.from(document.querySelectorAll('#cv-cards [data-story-key]'))
      .map(button => button.dataset.storyKey)
      .filter(Boolean);
  } else if (sourceElement?.closest?.('[data-home-story]')) {
    // The front page: its own stories in the order shown, then everything else.
    keys = Array.from(document.querySelectorAll('[data-home-story]')).map(el => el.dataset.homeStory)
      .concat(globalReaderQueue().map(storyRecordKey));
  }
  const seen = new Set();
  const queue = keys
    .filter(key => key && !seen.has(key) && seen.add(key))
    .map(findPublishedStory)
    .filter(Boolean);
  if (!queue.length) queue.push(...globalReaderQueue());
  const currentKey = storyRecordKey(currentRecord);
  if (currentKey && !queue.some(record => storyRecordKey(record) === currentKey)) queue.unshift(currentRecord);
  return queue;
}

function nextReaderRecord() {
  if (!activeReaderRecord || activeReaderQueue.length < 2) return null;
  const currentKey = storyRecordKey(activeReaderRecord);
  const currentIndex = Math.max(0, activeReaderQueue.findIndex(record => storyRecordKey(record) === currentKey));
  for (let step = 1; step < activeReaderQueue.length; step++) {
    const record = activeReaderQueue[(currentIndex + step) % activeReaderQueue.length];
    const key = storyRecordKey(record);
    if (key && key !== currentKey && !isStoryReadKey(key)) return { record, unread:true };
  }
  const record = activeReaderQueue[(currentIndex + 1) % activeReaderQueue.length];
  return record && storyRecordKey(record) !== currentKey ? { record, unread:false } : null;
}

function updateReaderContinuation() {
  const wrap = document.getElementById('story-reader-continue');
  const next = nextReaderRecord();
  if (!wrap) return;
  wrap.hidden = !next;
  activeReaderNextKey = next ? storyRecordKey(next.record) : '';
  if (!next) return;
  const country = next.record.context.country || COUNTRY_INFO[next.record.context.countryCode]?.name || '';
  document.getElementById('story-reader-next-kicker').textContent =
    (next.unread ? 'Next unread' : 'Next story') + (country ? ' · ' + country : '');
  document.getElementById('story-reader-next-title').textContent = next.record.story.headline;
  renderReaderMore(activeReaderNextKey);
}

// Up to three more from the same country, unread first, as on the story's own page; the
// next story in the reader's queue follows them.
let readerMoreRows = [];
function renderReaderMore(nextKey) {
  const list = document.getElementById('story-reader-more');
  if (!list) return;
  const cc = activeReaderRecord?.context?.countryCode;
  const currentKey = storyRecordKey(activeReaderRecord);
  readerMoreRows = !cc ? [] : globalReaderQueue()
    .filter(row => row.context.countryCode === cc)
    .filter(row => { const k = storyRecordKey(row); return k && k !== currentKey && k !== nextKey; })
    .sort((a, b) => (isStoryReadKey(storyRecordKey(a)) ? 1 : 0) - (isStoryReadKey(storyRecordKey(b)) ? 1 : 0) || a.rank - b.rank)
    .slice(0, 3);
  list.hidden = !readerMoreRows.length;
  if (!readerMoreRows.length) { list.replaceChildren(); return; }
  const head = document.createElement('p');
  head.className = 'story-reader-more-head';
  head.textContent = 'More from ' + (readerMoreRows[0].context.country || '');
  const ul = document.createElement('ul');
  readerMoreRows.forEach((row, i) => {
    const li = document.createElement('li');
    const b = document.createElement('button');
    b.type = 'button';
    b.dataset.moreIndex = String(i);
    const topic = shownTopic(row.story.topic);
    if (topic) {
      const tag = document.createElement('span');
      tag.className = 'rel-topic';
      tag.textContent = topic;
      b.appendChild(tag);
    }
    b.appendChild(document.createTextNode(row.story.headline));
    if (isStoryReadKey(storyRecordKey(row))) b.classList.add('is-read');
    li.appendChild(b);
    ul.appendChild(li);
  });
  list.replaceChildren(head, ul);
}

function openRegisteredStory(key, sourceElement = document.activeElement) {
  const record = STORY_REGISTRY.get(String(key || ''));
  if (record) openStoryReader(record.story, record.context, sourceElement);
}

// The story's own visual, drawn from data the journal already holds: where it happened,
// the number in the headline, and a matching figure from Signals. story-kit.js is the
// same code the static story pages run. It arrives deferred, so a story opened from a
// shared link before it has loaded is filled in when it lands.
var readerKitArgs = null;
// "How does this translation read?" under a translated story, as on the language pages
// (info-panel.js feedback): Good, Small fixes or Wrong meaning, and a note, posted to the
// Jotform form that emails the desk. Only the verdict, the note and the story's
// addresses are sent; if the post cannot leave the phone, the reader's mail app opens.
const LANG_FEEDBACK_FORM = '263235431994058';
function renderLangFeedback(story, context) {
  let box = document.getElementById('story-reader-fb');
  const copy = document.getElementById('story-reader-copy');
  if (!LANG || !story.lang || !LANG.fb || !LANG.fb.title || !copy) { if (box) box.hidden = true; return; }
  if (!box) {
    box = document.createElement('section');
    box.id = 'story-reader-fb';
    box.className = 'story-reader-fb';
    copy.after(box);
  }
  box.hidden = false;
  const fb = LANG.fb;
  const cc = context.countryCode || '';
  const site = 'https://africanstreetjournal.com/';
  const english = story.slug && cc ? site + cc + '/' + story.slug + '/' : '';
  const translated = story.slug && cc && story.langPage ? site + LANG.path + '/' + cc + '/' + story.slug + '/' : location.href;
  box.innerHTML = '<h2></h2><div class="story-reader-fb-opts"></div><label><span></span><textarea rows="3" maxlength="2000"></textarea></label>' +
    '<button type="button" class="story-reader-fb-send" disabled></button><p class="story-reader-fb-status" aria-live="polite"></p>';
  box.querySelector('h2').textContent = fb.title;
  box.querySelector('label span').textContent = fb.note || '';
  const send = box.querySelector('.story-reader-fb-send');
  const status = box.querySelector('.story-reader-fb-status');
  const text = box.querySelector('textarea');
  send.textContent = fb.send || 'Send';
  let verdict = '';
  const opts = box.querySelector('.story-reader-fb-opts');
  [['Good', fb.good], ['Small fixes', fb.fix], ['Wrong meaning', fb.wrong]].forEach(([value, label]) => {
    const b = document.createElement('button');
    b.type = 'button';
    b.textContent = label || value;
    b.setAttribute('aria-pressed', 'false');
    b.addEventListener('click', () => {
      verdict = value;
      opts.querySelectorAll('button').forEach(x => x.setAttribute('aria-pressed', x === b ? 'true' : 'false'));
      send.disabled = false;
    });
    opts.appendChild(b);
  });
  send.addEventListener('click', () => {
    if (!verdict) return;
    const note = text.value.trim() || '(nothing written)';
    const language = LANG.name + ' (' + LANG.code + ')';
    const data = new FormData();
    data.append('formID', LANG_FEEDBACK_FORM);
    data.append('q2_q2_textbox0', language);
    data.append('q3_q3_radio1', verdict);
    data.append('q4_q4_textbox2', translated);
    data.append('q5_q5_textbox3', english);
    data.append('q6_q6_textarea4', note);
    data.append('website', '');
    send.disabled = true;
    status.textContent = '…';
    fetch('https://submit.jotform.com/submit/' + LANG_FEEDBACK_FORM, { method: 'POST', mode: 'no-cors', body: data })
      .then(() => { status.textContent = fb.thanks || 'Thank you.'; text.value = ''; })
      .catch(() => {
        send.disabled = false;
        const body = ['Language: ' + language, 'Verdict: ' + verdict, 'Translated story: ' + translated, 'English original: ' + english, '', note].join('\n');
        location.href = 'mailto:hello@africanstreetjournal.com?subject=' + encodeURIComponent('Translation feedback (' + language + '): ' + verdict) + '&body=' + encodeURIComponent(body);
      });
  });
}

// The Follow box, last on the story, the same one its own page has (story-kit.js).
function mountReaderFollow(story, context) {
  const host = document.getElementById('story-reader-follow');
  const cc = context.countryCode;
  if (!host) return;
  host.hidden = true;
  // Its words are in English only, so a translated front page goes without, as the
  // translated story pages do.
  if (LANG || !cc || !window.ASJ_STORY_KIT?.mountFollow) return;
  window.ASJ_STORY_KIT.mountFollow(host, {
    cc, country: context.country || '', headline: story.headline, english: true,
    on: () => getWatchlist().includes(cc),
    toggle: () => {
      const list = getWatchlist();
      saveWatchlist(list.includes(cc) ? list.filter(id => id !== cc) : list.concat(cc));
    }
  });
}

// The story's file photo and its "Related coverage", which the builder chooses for the
// story's own page, read from that page (about 5 KB) once the story is open, so the story
// looks the same wherever it is read. Not on Save-Data or a slow connection, and not once
// the reader has scrolled, so nothing moves under their eyes.
// The story's own photo comes from the day's list instead, so it is there in every language.
// A picture that does not come is asked for twice more, after 1.5 and 6 seconds: on a weak
// connection, or when Wikimedia is busy for a moment, one miss is not the end (25 Dec 2026).
function pictureAgain(img) {
  const tries = Number(img.dataset.tries || 0);
  if (tries >= 2) return false;
  img.dataset.tries = tries + 1;
  setTimeout(() => {
    if (!img.isConnected) return;
    if (img.srcset) img.srcset = img.srcset;
    img.src = img.src;
  }, tries ? 6000 : 1500);
  return true;
}
function ownPhotoFigure(id) {
  const photo = STORY_PHOTOS.byId?.[id];
  if (!photo || !/^https:\/\/(?:upload|thumb)\.wikimedia\.org\//.test(String(photo.url || ''))) return null;
  const link = (href, text) => /^https?:\/\//.test(String(href || ''))
    ? '<a href="' + escapeHtml(href) + '" rel="nofollow noopener" target="_blank">' + escapeHtml(text) + '</a>' : escapeHtml(text);
  const person = photo.shape === 'portrait';
  // In another language the English name of a place stays in the alt text; a person keeps theirs.
  const what = !LANG || person ? ' <bdi>' + escapeHtml(photo.subject || '') + (photo.year ? ', ' + escapeHtml(photo.year) : '') + '</bdi>.' : '';
  const figure = document.createElement('figure');
  figure.className = 'photo photo--own' + (person ? ' photo--person' : '');
  figure.innerHTML = '<img src="' + escapeHtml(photoNet() === 'small' ? photo.url.replace(/\/960px-/, '/500px-') : photo.url) + '" width="960" height="' + Math.round(960 * (Number(photo.h) || 540) / Math.max(1, Number(photo.w) || 960)) + '" alt="' + escapeHtml(photo.subject || '') + '" crossorigin="anonymous" decoding="async">' +
    '<figcaption><span class="photo-kind">' + escapeHtml(mapLabel('File photo')) + '</span>' + what + (LANG ? ' ' : ' Photo: ') +
    '<bdi>' + link(photo.source, photo.credit || 'Wikimedia Commons') + ', ' + link(photo.licenseUrl, photo.license || '') + '</bdi>' + (LANG ? ' \u00b7 ' : ', via ') + 'Wikimedia Commons</figcaption>';
  const img = figure.querySelector('img');
  if (!img.complete) img.classList.add('is-coming');
  img.addEventListener('load', () => img.classList.remove('is-coming'), { once:true });
  img.addEventListener('error', () => { if (!pictureAgain(img)) figure.remove(); });
  return figure;
}

// The open story gets its photo when the day's list comes after it, unless it is already
// being read. Until 25 Dec 2026 a shared link in another language never got one.
function showReaderPhoto() {
  if (!storyReader.classList.contains('open') || storyReader.querySelector('.story-reader-scroll')?.scrollTop > 40) return;
  const copy = document.getElementById('story-reader-copy');
  if (!copy || copy.querySelector('.photo:not(.photo--hold)')) return;
  const figure = ownPhotoFigure(activeReaderRecord?.story?.articleId);
  if (!figure) return;
  copy.querySelector('.photo--hold')?.remove();
  copy.children[0]?.after(figure);
}

function fetchStoryExtras(story, countryCode, clientId) {
  const thread = document.getElementById('story-reader-thread');
  document.querySelectorAll('#story-reader-copy .photo').forEach(el => el.remove());
  if (thread) { thread.hidden = true; thread.replaceChildren(); }
  const ownPhoto = photoNet() === 'none' ? null : ownPhotoFigure(story?.articleId);
  if (ownPhoto) document.getElementById('story-reader-copy').children[0]?.after(ownPhoto);
  // Opened before the day's list of photos came (a shared link): showReaderPhoto adds it.
  else loadStoryPhotos();
  if (LANG || window.ASJ_SAVE_DATA || !story?.slug || !/^[a-z]{2}$/.test(String(countryCode || ''))) return;
  // The photo's place, held in grey, so the text does not jump when it comes.
  const hold = document.createElement('div');
  hold.className = 'photo photo--hold';
  hold.setAttribute('aria-hidden', 'true');
  if (!ownPhoto) document.getElementById('story-reader-copy').children[0]?.after(hold);
  fetch('/' + countryCode + '/' + encodeURIComponent(story.slug) + '/', { credentials: 'same-origin' })
    .then(response => response.ok ? response.text() : Promise.reject(new Error(String(response.status))))
    .then(html => {
      if (activeReaderRecord?.clientId !== clientId || !storyReader.classList.contains('open')) return;
      const doc = new DOMParser().parseFromString(html, 'text/html');
      const own = (el, host, before) => {
        if (!el) return false;
        const copy = document.importNode(el, true);
        copy.querySelectorAll('script').forEach(s => s.remove());
        copy.querySelectorAll('[src],[href]').forEach(x => ['src', 'href'].forEach(k => {
          const v = x.getAttribute(k);
          if (v) x.setAttribute(k, v.replace(/^https:\/\/africanstreetjournal\.com\//, '/'));
        }));
        host.insertBefore(copy, before || null);
        return true;
      };
      const copyEl = document.getElementById('story-reader-copy');
      const scroll = storyReader.querySelector('.story-reader-scroll');
      const photo = doc.querySelector('article.story .photo');
      if (photo && hold.isConnected) {
        const img = photo.querySelector('img');
        img?.removeAttribute('loading');
        own(photo, copyEl, hold);
        const shown = hold.previousElementSibling.querySelector('img');
        if (shown && !shown.complete) {
          shown.classList.add('is-coming');
          const here = () => shown.classList.remove('is-coming');
          shown.addEventListener('load', here, { once:true });
          shown.addEventListener('error', here, { once:true });
        }
        hold.remove();
      }
      if (thread && own(doc.querySelector('.thread'), thread)) thread.hidden = false;
    })
    .catch(() => {})
    .finally(() => {
      // No picture after all: the place closes, unless that would move what is being read.
      if (storyReader.querySelector('.story-reader-scroll')?.scrollTop > 40) hold.style.visibility = 'hidden';
      else hold.remove();
    });
}

// Save and text size (reader-tools.js), beside Listen. The record is read when the reader
// taps, so the photo that arrived after the words is kept with them.
function mountReaderTools(record) {
  const host = document.getElementById('story-reader-tools');
  if (!host || !record || !window.ASJ_TOOLS) return;
  const { story, context } = record;
  const url = readerShareUrl(record);
  const id = story.slug && context.countryCode ? url.pathname : '/' + url.search;
  window.ASJ_TOOLS.mountStory(host, id, () => {
    const photo = document.querySelector('#story-reader-copy .photo img');
    const caption = document.querySelector('#story-reader-copy .photo figcaption');
    const why = document.getElementById('story-reader-why');
    return {
      h: story.headline, d: story.dek || '', p: storyParagraphs(story),
      w: why && !why.hidden ? String(storyLensData(story, 'general').why || '') : '',
      n: LANG ? (LANG.countries && LANG.countries[context.countryCode]) || context.country || '' : context.country || '',
      y: String(context.published || '').slice(0, 10), u: id, l: story.lang ? LANG.code : 'en',
      img: photo ? photo.currentSrc || photo.src : '', c: photo && caption ? window.ASJ_TOOLS.caption(caption) : '',
      s: (story.sources || []).filter(x => x && x.url).slice(0, 6).map(x => ({ n: x.name || 'Source', u: safeUrl(x.url) }))
    };
  });
}
function mountReaderKit(args) {
  const host = document.getElementById('story-reader-kit');
  if (!host) return;
  if (args) readerKitArgs = args;
  host.hidden = true;
  const o = readerKitArgs;
  if (!o || !o.cc || !window.ASJ_STORY_KIT) return;
  try {
    window.ASJ_STORY_KIT.mountVisual(host, { ...o, link: tab => '#/' + o.cc + '/' + tab });
  } catch {}
  // Listen (story-kit.js mountListen): the browser reads the story aloud. Hidden where
  // the browser has no speech.
  const listen = document.getElementById('story-reader-listen');
  // A French or Portuguese story has a recording of its own (story-kit.js RECORDED); in the
  // other languages the phone's own voice reads it, and Listen stays hidden without one.
  if (listen && window.ASJ_STORY_KIT.mountListen) {
    const key = o.slug ? o.cc + '/' + o.slug : '', from = activeReaderRecord;
    mountHearList('story-reader-listen', () => [{ el: null, key: 'story:' + (key || o.headline), from, title: o.headline, where: pageWord(COUNTRY_INFO[o.cc]?.name || ''),
      texts: [o.headline, o.dek].concat(o.paragraphs || []).filter(Boolean) }], { audioKey: key, lang: o.translated && LANG ? LANG.code : 'en' });
  }
}
document.addEventListener('DOMContentLoaded', () => {
  if (activeCountryMap) mountCountryListen();
  if (document.getElementById('wire-view')?.classList.contains('open')) mountWireListen();
  if (!storyReader?.classList.contains('open')) return;
  mountReaderKit();
  mountReaderTools(activeReaderRecord);
  if (activeReaderRecord) mountReaderFollow(activeReaderRecord.story, activeReaderRecord.context);
});
document.getElementById('story-reader-link')?.addEventListener('click', async event => {
  if (!activeReaderRecord) return;
  const button = event.currentTarget;
  const ok = await copyPlainText(readerShareUrl(activeReaderRecord).href);
  pulseButtonLabel(button, ok ? 'Copied' : 'Could not copy');
});
// A link inside the reader that points into the journal (the Signals figure leads to
// the country's figures) has to close the reader first, or the page it opens stays
// hidden underneath it.
storyReader?.addEventListener('click', event => {
  const link = event.target.closest('a[href^="#/"]');
  if (!link) return;
  event.preventDefault();
  const target = link.getAttribute('href');
  closeStoryReader();
  location.replace(target);
});

function openStoryReader(story, context = {}, sourceElement = document.activeElement, options = {}) {
  if (!storyReader || !story?.headline) return;
  // The prose arrives in a second file after first paint. A reader who clicks inside
  // that window would otherwise get a reader with a headline and nothing under it, so
  // wait for the half that has the paragraphs and then open properly. Once loaded this
  // is a synchronous path again.
  // ASJ_FULL_SETTLED, not just LOADED: when the prose file failed (a flaky mobile
  // connection), READY resolved, the reader reopened, still had no paragraphs, and waited
  // on the same resolved promise again - forever, freezing the tab. Once the load has
  // settled either way, the reader opens with what it has (the dek at worst).
  if (!window.ASJ_FULL_SETTLED && !storyParagraphs(story).length && window.ASJ_FULL_READY) {
    // On the reader itself this would be invisible - it is still closed. The class goes
    // on body so a click that is waiting on the network looks like it did something.
    document.body.classList.add('asj-waiting');
    const reopen = () => {
      document.body.classList.remove('asj-waiting');
      openStoryReader(story, context, sourceElement, { ...options, proseTried: true });
    };
    // In another language the story's own page is the English one, so read the
    // translated prose from the language file instead.
    if (window.ASJ_SAVE_DATA && !options.proseTried && !LANG) {
      // Data saver: this one story's page (~4 KB) rather than every story's prose
      // (~146 KB). Fall back to the full file only if the page cannot be read.
      fetchStoryParagraphs(story, context.countryCode).then(ok => {
        if (ok) reopen();
        else window.ASJ_LOAD_FULL().then(reopen);
      });
    } else if (!options.proseTried) {
      window.ASJ_LOAD_FULL().then(reopen);
    } else {
      document.body.classList.remove('asj-waiting');
    }
    if (!options.proseTried) return;
  }
  const country = context.country || COUNTRY_INFO[context.countryCode]?.name || '';
  const topic = story.topic || context.topic || 'News';
  const paragraphs = storyParagraphs(story);
  const wordCount = storyWordCount(story);
  const readMinutes = Math.max(1, Number(story.readMinutes) || Math.ceil(wordCount / 210));
  const published = story.published || context.published || '';
  const sources = Array.isArray(story.sources)
    ? story.sources.filter(source => source && source.url)
    : [];
  const sourceMap = new Map();
  sources.forEach(source => sourceMap.set(source.url, source));
  const uniqueSources = Array.from(sourceMap.values());
  const readerLens = normalizeStoryLens(activeStoryLens);
  const lensData = storyLensData(story, readerLens);
  const clientId = storyClientId(story, context);

  const nextRecord = { story, context: { ...context, country, topic, published }, clientId };
  if (!options.continueQueue) activeReaderQueue = readerQueueFromSource(sourceElement, nextRecord);
  else if (!activeReaderQueue.some(record => storyRecordKey(record) === clientId)) {
    // A story from "More from Kenya" that was not in the list: it goes after this one, so
    // swiping back still leads here.
    const at = activeReaderQueue.findIndex(record => storyRecordKey(record) === storyRecordKey(activeReaderRecord));
    activeReaderQueue.splice(at + 1, 0, nextRecord);
  }
  activeReaderRecord = nextRecord;
  markStoryReadKey(clientId);
  document.querySelectorAll('[data-story-key]').forEach(control => {
    if (control.dataset.storyKey === clientId) {
      control.closest('.cv-news-row,.wire-item,.wire-brief-card,.wire-hero')?.classList.add('is-read');
    }
  });
  if (!options.continueQueue) storyReaderLastFocus = sourceElement;
  // An Arabic story reads from the right in every part, buttons and lists included.
  storyReader.querySelector('.story-reader-inner').dir = LANG && LANG.dir === 'rtl' && story.lang ? 'rtl' : 'ltr';
  document.getElementById('story-reader-kicker').textContent = [country, shownTopic(topic)].filter(Boolean).join(' · ');
  document.getElementById('story-reader-title').textContent = story.headline;
  const dek = document.getElementById('story-reader-dek');
  dek.textContent = story.dek || '';
  dek.hidden = !story.dek;
  // In another language: say the story was machine-translated, or that it is still in
  // English because its translation is not in yet.
  let langNote = document.getElementById('story-reader-langnote');
  if (LANG) {
    if (!langNote) {
      langNote = document.createElement('p');
      langNote.id = 'story-reader-langnote';
      langNote.className = 'story-reader-langnote';
      dek.parentNode.insertBefore(langNote, dek.nextSibling);
    }
    langNote.textContent = story.lang ? (LANG.note || '') : ((LANG.app && LANG.app['In English']) || 'In English');
    langNote.lang = story.lang ? LANG.code : 'en';
    langNote.hidden = !langNote.textContent;
  }
  // The byline, worded as on the story's own page: every outlet by name, the date and the
  // reading time (24 Dec 2026). It was "2 sources", which named nobody.
  const meta = [];
  if (uniqueSources.length) {
    const named = [];
    uniqueSources.forEach(source => {
      const n = String(source.name || 'Source').trim();
      if (!named.some(x => x.n.toLowerCase() === n.toLowerCase())) named.push({ n, url: source.url });
    });
    const links = named.map(x => '<a href="' + escapeHtml(safeUrl(x.url)) + '" target="_blank" rel="noopener noreferrer">' + escapeHtml(x.n) + '</a>');
    const label = LANG ? ((LANG.app && LANG.app['Reporting sources']) || 'Sources') : (links.length === 1 ? 'Source' : 'Sources');
    const joined = LANG || links.length < 2 ? links.join(', ') : links.slice(0, -1).join(', ') + ' and ' + links[links.length - 1];
    meta.push('<span>' + escapeHtml(label) + ': ' + joined + '</span>');
  }
  if (published) meta.push('<span>' + escapeHtml(formatShortDate(published) || String(published).slice(0, 10)) + '</span>');
  meta.push('<span>' + readMinutes + (LANG ? ' min' : ' min read') + '</span>');
  if (readerLens !== 'general') meta.push('<span>' + escapeHtml(audienceLabel(readerLens)) + '</span>');
  document.getElementById('story-reader-meta').innerHTML = meta.join('<span aria-hidden="true"> · </span>');
  mountReaderKit({ cc: context.countryCode || '', country, headline: story.headline, dek: story.dek || '', paragraphs, topic, slug: story.slug || '', translated: !!story.lang });
  document.getElementById('story-reader-copy').innerHTML = paragraphs
    .map(paragraph => '<p>' + escapeHtml(paragraph) + '</p>').join('');
  renderLangFeedback(story, context);
  const why = document.getElementById('story-reader-why');
  const whyText = lensData.why;
  // Same words as the country page's inline story. The bare relevance score meant
  // nothing to a reader - there is no scale on the page to read it against.
  const whyLabel = readerLens === 'general'
    ? 'Why it matters'
    : 'Why it matters for ' + ({ farmers:'farmers', investors:'investors', diaspora:'the diaspora' }[readerLens] || 'you');
  why.innerHTML = '<b>' + escapeHtml(whyLabel) + '</b>' + escapeHtml(whyText);
  why.hidden = !whyText;
  const sourcesEl = document.getElementById('story-reader-sources');
  sourcesEl.innerHTML = uniqueSources.length
    ? '<span>' + (LANG ? 'Reporting sources' : 'Sources') + '</span><div class="story-reader-source-list">' + uniqueSources.map(source =>
        '<a href="' + escapeHtml(safeUrl(source.url)) + '" target="_blank" rel="noopener noreferrer">' +
          escapeHtml(source.name || 'Source') + '</a>'
      ).join('') + '</div>'
    : '';
  sourcesEl.hidden = !uniqueSources.length;
  updateReaderContinuation();
  updateReaderPosition();
  const nativeShare = document.getElementById('story-reader-share');
  nativeShare.textContent = 'Share';
  nativeShare.hidden = !navigator.share;
  mountReaderFollow(story, { ...context, country });
  fetchStoryExtras(story, context.countryCode, clientId);
  mountReaderTools(activeReaderRecord);
  try { updateReaderWhatsApp(); } catch {}
  // A story gets its own address. Without this the URL never changed when a story
  // opened, which cost two things that matter more on a phone than anywhere else:
  // the hardware Back button left the site instead of closing the story, and anyone
  // who shares by copying the address bar - which is most people - sent the front
  // page rather than the piece they were reading.
  // The first open pushes an entry so Back can consume it; moving to the next story
  // in the queue replaces it, so a reading run does not bury the way out.
  const wasOpen = storyReader.classList.contains('open');
  storyReader.classList.add('open');
  try {
    const url = new URL(window.location.href);
    url.searchParams.delete('selftest');
    url.searchParams.set('story', clientId);
    const href = url.pathname + url.search + url.hash;
    if (wasOpen || history.state?.asjStory) history.replaceState({ asjStory: clientId }, '', href);
    else history.pushState({ asjStory: clientId }, '', href);
  } catch {}
  document.body.style.overflow = 'hidden';
  updateOverlayAccessibility();
  const scroll = storyReader.querySelector('.story-reader-scroll');
  if (scroll) scroll.scrollTop = 0;
  readerSwipe?.settle();
  focusQuietly(document.getElementById('story-reader-back'));
  afterPaint(renderYourDesk);
}

function closeStoryReader() {
  if (!storyReader?.classList.contains('open')) return;
  hearMoved();
  storyReader.classList.remove('open');
  // On phones the story slides away; everything else is already done by then.
  if (mobileDossierMedia.matches && !calmMotion()) {
    storyReader.classList.add('is-leaving');
    setTimeout(() => storyReader.classList.remove('is-leaving'), 230);
  }
  const wireOpen = document.getElementById('wire-view')?.classList.contains('open');
  const countryOpen = countryView.classList.contains('open');
  if (!wireOpen && !countryOpen) document.body.style.overflow = '';
  updateOverlayAccessibility();
  if (storyReaderLastFocus?.isConnected && storyReaderLastFocus.focus) storyReaderLastFocus.focus();
  else if (wireOpen) document.getElementById('wire-close')?.focus();
  else if (countryOpen) focusQuietly(backBtn);
  const currentUrl = new URL(window.location.href);
  if (currentUrl.searchParams.has('story')) {
    currentUrl.searchParams.delete('story');
    history.replaceState(null, '', currentUrl.pathname + currentUrl.search + currentUrl.hash);
  }
  activeReaderRecord = null;
  activeReaderQueue = [];
  activeReaderNextKey = '';
}

// The reader's own Back button walks the history entry the open pushed, so the UI
// control and the phone's Back gesture do the same thing and neither leaves a dead
// entry behind. When the reader was opened from a shared ?story= link there is no
// entry of ours to consume, so close directly.
function requestCloseStoryReader() {
  if (history.state?.asjStory) { history.back(); return; }
  closeStoryReader();
}
document.getElementById('story-reader-back')?.addEventListener('click', requestCloseStoryReader);

// The paper's name in a header goes to the front page (19 Nov 2026), as it does on every
// other page of the site. Inside the app that means closing whatever is open over the
// map, not reloading it. A modified click still opens the front page in a new tab.
document.addEventListener('click', event => {
  const link = event.target.closest('a[data-home]');
  if (!link || event.defaultPrevented || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
  event.preventDefault();
  closeStoryReader();
  const wireView = document.getElementById('wire-view');
  if (wireView?.classList.contains('open') && window.__wireClose) window.__wireClose();
  if (countryView.classList.contains('open')) closeCountry();
  history.replaceState(null, '', location.pathname);
  window.scrollTo(0, 0);
});

// Back out of a story instead of out of the paper. On Android this is the primary
// navigation gesture; before this it closed the site from the first story a reader
// opened, which is the worst possible moment to lose them.
window.addEventListener('popstate', () => {
  const stillAStory = new URLSearchParams(location.search).get('story');
  if (storyReader?.classList.contains('open') && !stillAStory) { closeStoryReader(); return; }
  if (stillAStory && !storyReader?.classList.contains('open')) {
    const found = findPublishedStory(stillAStory);
    if (found) openStoryReader(found.story, found.context, document.body);
  }
});
// The Wire's title, search and pickers lie over the top of the list and step aside like
// every other bar while it is read. They stay while one of them is in use.
(function wireBars() {
  const view = document.getElementById('wire-view'), results = document.getElementById('wire-results');
  if (!view || !results) return;
  const above = Array.from(view.children).filter(el => el !== results);
  const measure = () => {
    view.style.setProperty('--wire-top', Math.ceil(Math.max(0, ...above.filter(el => el.offsetHeight).map(el => el.offsetTop + el.offsetHeight))) + 'px');
  };
  if (window.ResizeObserver) { const watch = new ResizeObserver(measure); above.forEach(el => watch.observe(el)); }
  const bars = barsStepAside(results, view, () => 24, null, () =>
    !!view.querySelector('#wire-mobile-actions-toggle[aria-expanded="true"], #wire-compare-toggle[aria-expanded="true"]'));
  ['.wire-head', '.wire-controls', '.wire-sumrow'].forEach(part => view.querySelector(part)?.addEventListener('focusin', bars.show));
})();
document.getElementById('story-reader-more')?.addEventListener('click', event => {
  const b = event.target.closest('[data-more-index]');
  const row = b && readerMoreRows[Number(b.dataset.moreIndex)];
  if (row) openStoryReader(row.story, row.context, storyReaderLastFocus, { continueQueue:true });
});
document.getElementById('story-reader-next')?.addEventListener('click', () => {
  const record = activeReaderQueue.find(item => storyRecordKey(item) === activeReaderNextKey);
  if (!record) return;
  openStoryReader(record.story, record.context, storyReaderLastFocus, { continueQueue:true });
});
/* Swipe between open stories (24 Dec 2026): left for the next one, right for the one
   before, in the order of the list the reader came from; mirrored in Arabic. The next
   story's headline follows the finger in from the side, so it reads as turning a page. On a
   computer the arrows in the header and the arrow keys do the same. */
function readerNeighbour(step) {
  const key = storyRecordKey(activeReaderRecord);
  const at = key ? activeReaderQueue.findIndex(record => storyRecordKey(record) === key) : -1;
  return at < 0 ? null : activeReaderQueue[at + step] || null;
}
function goToReaderNeighbour(step) {
  const record = readerNeighbour(step);
  if (!record) return false;
  // Back leads to the story last read, not the one first opened, when the list shows it.
  const list = storyReaderLastFocus?.closest?.('#cv-cards,#wire-results');
  const control = list && Array.from(list.querySelectorAll('[data-story-key]')).find(el => el.dataset.storyKey === storyRecordKey(record));
  if (control) storyReaderLastFocus = control.closest('.cv-news-row')?.querySelector('.cv-news-summary') || control;
  openStoryReader(record.story, record.context, storyReaderLastFocus, { continueQueue:true });
  return true;
}
function updateReaderPosition() {
  const at = activeReaderQueue.findIndex(record => storyRecordKey(record) === storyRecordKey(activeReaderRecord));
  const pos = document.getElementById('story-reader-pos');
  if (!pos) return;
  pos.textContent = at < 0 || activeReaderQueue.length < 2 ? '' : (at + 1) + '/' + activeReaderQueue.length;
  document.getElementById('story-reader-prev').disabled = !readerNeighbour(-1);
  document.getElementById('story-reader-fwd').disabled = !readerNeighbour(1);
}
document.getElementById('story-reader-prev')?.addEventListener('click', () => goToReaderNeighbour(-1));
document.getElementById('story-reader-fwd')?.addEventListener('click', () => goToReaderNeighbour(1));
document.addEventListener('keydown', event => {
  if (event.key !== 'ArrowLeft' && event.key !== 'ArrowRight') return;
  if (!storyReader?.classList.contains('open') || event.altKey || event.ctrlKey || event.metaKey || event.shiftKey) return;
  if (event.target.closest?.('input,select,textarea,audio,[role="slider"]')) return;
  if (goToReaderNeighbour((event.key === 'ArrowRight') === (LANG?.dir !== 'rtl') ? 1 : -1)) event.preventDefault();
});
const readerSwipe = (() => {
  const page = storyReader?.querySelector('.story-reader-scroll');
  if (!page) return null;
  const peek = document.createElement('div');
  peek.className = 'story-reader-peek';
  peek.setAttribute('aria-hidden', 'true');
  storyReader.appendChild(peek);
  let dx = 0, leaving = false, shown = 0;
  const stepFor = x => (x < 0) === (LANG?.dir !== 'rtl') ? 1 : -1;
  const place = (x, ms) => {
    [page, peek].forEach(el => { el.style.transition = ms && !calmMotion() ? 'transform ' + ms + 'ms cubic-bezier(.2,.7,.2,1)' : 'none'; });
    page.style.transform = x ? 'translate3d(' + x + 'px,0,0)' : '';
    peek.style.transform = 'translate3d(' + (x + (shown < 0 ? 1 : -1) * page.clientWidth) + 'px,0,0)';
  };
  const show = x => {
    const side = x < 0 ? -1 : 1;
    if (side === shown) return;
    shown = side;
    const next = readerNeighbour(stepFor(x));
    peek.hidden = !next;
    if (!next) return;
    const country = next.context.country || COUNTRY_INFO[next.context.countryCode]?.name || '';
    peek.style.top = page.offsetTop + 'px';
    peek.innerHTML = '<div class="story-reader-inner" dir="' + (LANG?.dir === 'rtl' && next.story.lang ? 'rtl' : 'ltr') + '"><div class="story-reader-kicker">' +
      escapeHtml([country, shownTopic(next.story.topic || next.context.topic || 'News')].filter(Boolean).join(' \u00b7 ')) + '</div><h2>' + escapeHtml(next.story.headline) + '</h2>' +
      (next.story.dek ? '<p class="story-reader-dek">' + escapeHtml(next.story.dek) + '</p>' : '') + '</div>';
  };
  const settle = () => { dx = 0; leaving = false; shown = 0; peek.hidden = true; page.style.transition = 'none'; page.style.transform = ''; };
  const back = () => { if (dx) { place(0, 200); setTimeout(() => { if (!dx && !leaving) settle(); }, 220); } dx = 0; };
  trackSwipe(page, {
    ready: () => !leaving,
    move: x => {
      show(x);
      // Nothing on that side: the page gives a little and springs back.
      dx = peek.hidden ? x / 5 : x;
      place(dx, 0);
    },
    end: fast => {
      if (peek.hidden || !(fast || Math.abs(dx) > page.clientWidth * 0.3)) { back(); return; }
      leaving = true;
      const step = stepFor(dx);
      place(dx < 0 ? -page.clientWidth : page.clientWidth, 200);
      // openStoryReader settles the page once the story is in, also when its text still had
      // to load; until then the headline that slid in stays.
      setTimeout(() => { if (!goToReaderNeighbour(step)) settle(); }, calmMotion() ? 0 : 210);
    },
    cancel: back
  });
  peek.hidden = true;
  return { settle };
})();
// Phones: the bar over a story steps aside while reading down. Pulled down from its top,
// the story follows the finger and goes away, as a sheet does in the phone's own apps.
(() => {
  const page = storyReader?.querySelector('.story-reader-scroll');
  if (!page) return;
  barsStepAside(page, storyReader, () => 0);
  let start = null, y = 0;
  const place = (at, ms) => {
    storyReader.style.transition = ms && !calmMotion() ? 'transform ' + ms + 'ms cubic-bezier(.2,.7,.2,1)' : 'none';
    storyReader.style.transform = at ? 'translate3d(0,' + at + 'px,0)' : '';
    storyReader.classList.toggle('is-pulled', !!at);
  };
  const back = () => { if (start?.down) place(0, 200); start = null; y = 0; };
  storyReader.addEventListener('touchstart', event => {
    if (event.touches.length !== 1) { back(); return; }
    const inBar = !!event.target.closest('.story-reader-head');
    if (!mobileDossierMedia.matches || !storyReader.classList.contains('open') || (!inBar && page.scrollTop > 0) || (window.visualViewport?.scale || 1) > 1.05) return;
    if (event.target.closest('input,select,textarea,audio,[role="slider"]') || String(window.getSelection?.() || '')) return;
    start = { x: event.touches[0].clientX, y: event.touches[0].clientY, at: Date.now(), down: false };
  }, { passive:true });
  storyReader.addEventListener('touchmove', event => {
    if (!start) return;
    if (event.touches.length !== 1) { back(); return; }
    const dx = Math.abs(event.touches[0].clientX - start.x);
    y = event.touches[0].clientY - start.y;
    if (!start.down) {
      if (Math.max(dx, Math.abs(y)) < 4) return;
      if (y <= dx * 1.4) { start = null; return; }
      start.down = true;
    }
    if (event.cancelable) event.preventDefault();
    place(Math.max(1, y), 0);
  }, { passive:false });
  storyReader.addEventListener('touchend', () => {
    if (!start?.down) { start = null; return; }
    // A deliberate pull: a flick at the top while scrolling back up must not close it.
    const fast = y > 100 && y / Math.max(1, Date.now() - start.at) > 0.6;
    if (!fast && y < 150) { back(); return; }
    storyReader.style.setProperty('--pulled', Math.max(0, y) + 'px');
    start = null; y = 0;
    place(0, 0);
    storyReader.classList.add('is-leaving');
    requestCloseStoryReader();
    setTimeout(() => storyReader.style.removeProperty('--pulled'), 260);
  }, { passive:true });
  storyReader.addEventListener('touchcancel', back, { passive:true });
})();

function readerShareUrl(record) {
  const story = record.story;
  const shareUrl = new URL(window.location.href);
  shareUrl.search = '';
  shareUrl.hash = '';
  const shareCc = record.context?.countryCode;
  if (story.slug && shareCc) {
    // A translated story shares its page in that language (same slug, under its folder).
    shareUrl.pathname = (story.langPage && LANG ? '/' + LANG.path : '') + '/' + shareCc + '/' + story.slug + '/';
  } else {
    // No page of its own: a hand-written brief with no articleId, or an edition older
    // than the retention window. The app link still opens the right story.
    shareUrl.searchParams.set('story', record.clientId);
  }
  return shareUrl;
}
// WhatsApp is how most of the audience passes news on; one tap, no share sheet.
function updateReaderWhatsApp() {
  const a = document.getElementById('story-reader-wa');
  if (!a || !activeReaderRecord) return;
  const u = readerShareUrl(activeReaderRecord).href;
  a.href = 'https://wa.me/?text=' + encodeURIComponent(activeReaderRecord.story.headline + ' ' + u);
}
document.getElementById('story-reader-share')?.addEventListener('click', async event => {
  if (!activeReaderRecord) return;
  const story = activeReaderRecord.story;
  const country = activeReaderRecord.context.country;
  // Share the story's own page, not the app shell. /?story=<id> serves index.html:
  // one title, one description, one image, for every story the desk has ever filed, so
  // a story sent to a chat app arrived as the masthead and a generic blurb. The slug
  // comes from the payload rather than being recomputed here - two implementations of
  // a URL is two chances to send someone somewhere that is not there.
  const shareUrl = readerShareUrl(activeReaderRecord);
  const text = [story.headline, story.dek || storyParagraphs(story)[0] || '', country ? 'The African Street Journal · ' + country : 'The African Street Journal']
    .filter(Boolean).join('\n\n');
  if (navigator.share) {
    try {
      await navigator.share({ title: story.headline, text, url: shareUrl.href });
      pulseButtonLabel(event.currentTarget, 'Shared');
      return;
    } catch {}
  }
  const ok = await copyPlainText(text + '\n\n' + shareUrl.href);
  pulseButtonLabel(event.currentTarget, ok ? 'Copied' : 'Could not share');
});
document.addEventListener('keydown', event => {
  if (event.key !== 'Escape' || !storyReader?.classList.contains('open')) return;
  event.preventDefault();
  event.stopImmediatePropagation();
  // Escape goes through the same door as the Back button, so the pushed history
  // entry is consumed either way.
  requestCloseStoryReader();
}, true);

// How much of a photo this connection gets. Many phones in Africa report 3G all day: they
// get the small files (about 25 KB each); Save-Data and 2G get none (25 Dec 2026).
function photoNet() {
  const conn = navigator.connection;
  if (!conn) return 'full';
  if (conn.saveData || /2g$/.test(String(conn.effectiveType || ''))) return 'none';
  return conn.effectiveType === '3g' ? 'small' : 'full';
}
// Each story's own photo (scripts/find-story-photos.ps1, daily), by article id. Loaded once,
// when the page is idle or a story opens, and never on Save-Data or 2G.
const STORY_PHOTOS = { byId:null, loading:null };
function loadStoryPhotos() {
  if (STORY_PHOTOS.byId || STORY_PHOTOS.loading || photoNet() === 'none') return;
  STORY_PHOTOS.loading = fetch('data/story-photos.json?v=' + encodeURIComponent(String(AI_BRIEFS_AT || '')))
    .then(response => { if (!response.ok) throw new Error(String(response.status)); return response.json(); })
    .then(found => { STORY_PHOTOS.byId = found || {}; showRowPhotos(); showReaderPhoto(); })
    .catch(() => {
      STORY_PHOTOS.loading = null;
      STORY_PHOTOS.tries = (STORY_PHOTOS.tries || 0) + 1;
      if (STORY_PHOTOS.tries < 3) setTimeout(loadStoryPhotos, STORY_PHOTOS.tries * 2000);
      else dropRowPhotoPlaces();
    });
}
// The photo's place is kept from the first moment (26 Dec 2026): the list came half a second
// after the stories, and on a phone the first headline then dropped by the photo's height.
// Every story has a photo, so a place is almost never given back.
const ROW_PHOTO_PLACE = '<span class="cv-row-photo is-coming" aria-hidden="true"></span>';
function dropRowPhotoPlaces() {
  document.querySelectorAll('.cv-row-photo.is-coming').forEach(place => {
    place.closest('.cv-news-row')?.classList.remove('has-photo');
    place.remove();
  });
}
// A list on screen before its photos came gets them now, unless it is already being read.
function showRowPhotos() {
  document.querySelectorAll('.cv-news-row[data-photo-of] .cv-row-photo.is-coming').forEach(place => {
    const row = place.closest('.cv-news-row');
    const html = rowPhotoHtml(row.dataset.photoOf, !row.previousElementSibling?.matches('.cv-news-row'));
    if (html) place.outerHTML = html;
  });
  dropRowPhotoPlaces();
  if (countryView?.scrollTop > 120) return;
  document.querySelectorAll('.cv-news-row[data-photo-of]:not(.has-photo)').forEach(row => {
    const html = rowPhotoHtml(row.dataset.photoOf, !row.previousElementSibling?.matches('.cv-news-row'));
    if (!html) return;
    row.classList.add('has-photo');
    row.querySelector('.cv-news-summary-main')?.insertAdjacentHTML('afterbegin', html);
  });
}
function rowPhotoHtml(id, lead) {
  if (id && !STORY_PHOTOS.byId && photoNet() !== 'none' && !(STORY_PHOTOS.tries > 2)) {
    loadStoryPhotos();
    return ROW_PHOTO_PLACE;
  }
  const photo = STORY_PHOTOS.byId?.[id];
  if (!photo || !/^https:\/\/(?:upload|thumb)\.wikimedia\.org\//.test(String(photo.url || ''))) return '';
  const at = width => escapeHtml(photo.url.replace(/\/960px-/, '/' + width + 'px-'));
  // The first story's photo runs across a phone; the others are an inch wide.
  const sizes = lead ? '(max-width:720px) 94vw, 176px' : '(max-width:720px) 112px, 176px';
  // The full caption, with who took it and its licence, is on the story itself.
  return '<span class="cv-row-photo' + (photo.shape === 'portrait' ? ' is-portrait' : '') + '">' +
    '<img ' + (photoNet() === 'small' ? 'loading="lazy" src="' + at(lead ? 500 : 330) + '"' : 'src="' + at(330) + '" srcset="' + at(330) + ' 330w, ' + at(500) + ' 500w, ' + at(960) + ' 960w" sizes="' + sizes + '"') + ' alt="' + escapeHtml(photo.subject || '') + '" title="' + escapeHtml('Photo: ' + (photo.credit || 'Wikimedia Commons')) + '" crossorigin="anonymous" decoding="async"></span>';
}
document.addEventListener('error', event => {
  const slot = event.target?.closest?.('.cv-row-photo');
  if (!slot || pictureAgain(event.target)) return;
  slot.closest('.cv-news-row')?.classList.remove('has-photo');
  slot.remove();
}, true);

function briefRowHtml(b, i, countryTag, countryCode, published, sourceRank = i) {
  const domId = 'cv-brief-' + String(countryCode || 'wire').replace(/[^a-z0-9-]/gi, '') + '-' + i;
  const storyKey = registerStory(b, {
    countryCode,
    country: countryTag || COUNTRY_INFO[countryCode]?.name || '',
    published,
    rank: sourceRank
  });
  const preview = (b.dek ? storyParagraphs(b)[0] : '') || b.dek || storyParagraphs(b)[0] || '';
  // Every outlet by name, as on the country's own page.
  const outlets = [...new Set((b.sources || []).map(s => String(s?.name || '').trim()).filter(Boolean))].join(', ');
  const readMinutes = Math.max(1, Number(b.readMinutes) || Math.ceil(storyWordCount(b) / 210));
  // Country pages have no lens control, so they read for everyone.
  const lens = 'general';
  const lensData = storyLensData(b, lens);
  const read = isStoryReadKey(storyKey);
  const whyLabel = lens === 'general' ? 'Why it matters' : 'Why it matters for ' + ({ farmers:'farmers', investors:'investors', diaspora:'the diaspora' }[lens] || 'you');
  const rowPhoto = rowPhotoHtml(b.articleId, i === 0);
  return '<article class="cv-news-row' + (read ? ' is-read' : '') + (rowPhoto ? ' has-photo' : '') + '"' + (b.articleId ? ' data-photo-of="' + escapeHtml(b.articleId) + '"' : '') + '>' +
    '<button class="cv-news-summary" id="' + domId + '-summary" type="button" aria-expanded="false" aria-controls="' + domId + '-detail">' +
      '<span class="cv-brief-rank">' + String(i + 1).padStart(2, '0') + '</span>' +
      '<div class="cv-news-summary-main">' + rowPhoto +
        '<div class="cv-news-summary-meta">' +
          (countryTag ? '<span class="cv-news-country">' + escapeHtml(countryTag) + '</span><span>·</span>' : '') +
          (shownTopic(b.topic) ? '<span class="cv-brief-topic">' + escapeHtml(b.topic) + '</span><span>·</span>' : '') +
          '<span class="cv-news-source">' + escapeHtml(outlets || 'Sourced report') + '</span>' +
          (read ? '<span>·</span><span class="cv-news-read-state">' + escapeHtml((LANG && LANG.app && LANG.app['row.read']) || 'Read') + '</span>' : '') + '</div>' +
        '<h4 class="cv-brief-title">' + escapeHtml(b.headline) + '</h4>' +
        (b.dek ? '<p class="cv-brief-dek">' + escapeHtml(b.dek) + '</p>' : '') +
      '</div>' +
      '<span class="cv-news-toggle" aria-hidden="true"><svg viewBox="0 0 24 24" focusable="false"><path d="M6 9l6 6 6-6"/></svg></span>' +
    '</button>' +
    '<div class="cv-brief-main" id="' + domId + '-detail" role="region" aria-labelledby="' + domId + '-summary" hidden>' +
      '<p class="cv-brief-body">' + escapeHtml(preview) + '</p>' +
      (lensData.why ? '<p class="cv-brief-why"><b>' + escapeHtml(whyLabel) + '</b>' + escapeHtml(lensData.why) + '</p>' : '') +
      '<div class="cv-brief-actions">' +
        '<span>' + readMinutes + ' min read</span>' +
        '<button class="cv-read-story" type="button" data-story-key="' + escapeHtml(storyKey) + '">Read the story <span aria-hidden="true">→</span></button>' +
      '</div>' +
    '</div>' +
  '</article>';
}

// News must stay news: when the desk hasn't filed from a country, its News panel carries the
// REGION's current wire stories (continental fallback), each tagged with its origin country.
// The data prose lives in Signals; the Country File renders only if no briefs exist anywhere.
function regionalWireFor(countryId) {
  const info = COUNTRY_INFO[countryId] || {};
  const pool = Object.entries(AI_BRIEFS).filter(([id, list]) => id !== countryId && Array.isArray(list) && list.some(b => b && b.headline && (b.body || b.dek)));
  if (!pool.length) return null;
  const same = pool.filter(([id]) => (COUNTRY_INFO[id] || {}).region === info.region);
  const chosen = same.length ? same : pool;
  const scope = same.length ? info.region : 'Across Africa';
  const picks = [];
  for (let i = 0; picks.length < 6; i++) {
    let any = false;
    for (const [id, list] of chosen) {
      const b = list[i];
      if (b && b.headline && b.body) {
        picks.push({
          brief: b,
          countryCode: id,
          country: (COUNTRY_INFO[id] || {}).name || id.toUpperCase(),
          published: b.published || AI_BRIEFS_DATES[id] || AI_BRIEFS_AT,
          sourceRank: i
        });
        any = true;
        if (picks.length >= 6) break;
      }
    }
    if (!any) break;
  }
  if (!picks.length) return null;
  const html = '<div class="cv-brief-desk">' +
    '<div class="cv-brief-head"><span class="t">' + escapeHtml(scope) + ' <b>wire</b></span>' +
      '<span class="m">No ' + escapeHtml(info.name || 'local') + ' stories today</span></div>' +
    picks.map((p, i) => briefRowHtml(p.brief, i, p.country, p.countryCode, p.published, p.sourceRank)).join('') +
    '<div class="cv-df-note">Today\'s edition has no stories from ' + escapeHtml(info.name || 'this country') + '. These are today\'s stories from ' +
      escapeHtml(scope === 'Across Africa' ? 'across Africa' : scope) + '. ' + escapeHtml(info.name || 'The country') + '&rsquo;s figures are under Signals.</div>' +
  '</div>';
  return { html, label: scope === 'Across Africa' ? 'Africa-wide wire' : scope + ' wire' };
}

// "Updated …" for a country's News line. Uses the desk's filing time for that country, falling
// back to the newest story's publish time. Never the clock: no reliable stamp, no label.
function reliableStamp(value) {
  if (!value || !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/.test(String(value))) return null;
  const d = new Date(value);
  const t = d.getTime();
  if (!Number.isFinite(t) || t > Date.now() + 5 * 60 * 1000 || t < Date.UTC(2024, 0, 1)) return null;
  return d;
}
function countryUpdatedAt(countryId, briefs) {
  const filed = reliableStamp(AI_BRIEFS_DATES[countryId]);
  if (filed) return filed;
  let newest = null;
  for (const b of briefs || []) {
    const d = reliableStamp(b && b.published);
    if (d && (!newest || d > newest)) newest = d;
  }
  return newest;
}
function relativeUpdated(d) {
  const mins = Math.round((Date.now() - d.getTime()) / 60000);
  if (mins < 2) return 'just now';
  if (mins < 60) return mins + ' minutes ago';
  const hrs = Math.round(mins / 60);
  if (hrs < 24) return hrs === 1 ? '1 hour ago' : hrs + ' hours ago';
  if (hrs < 48) return 'yesterday';
  return new Intl.DateTimeFormat(LANG && Intl.DateTimeFormat.supportedLocalesOf(LANG.code).length ? LANG.code : 'en-GB', { day: 'numeric', month: 'short', year: 'numeric' }).format(d);
}
function updatedStampHtml(countryId, briefs) {
  const d = countryUpdatedAt(countryId, briefs);
  if (!d) return '';
  const full = new Intl.DateTimeFormat('en-GB', { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit', timeZoneName: 'short' }).format(d);
  return '<span class="cv-updated"><i style="font-style:normal"> · </i><time datetime="' + d.toISOString() + '" title="Updated ' + escapeHtml(full) + '">Updated ' + escapeHtml(relativeUpdated(d)) + '</time></span>';
}

// Earlier stories under today's: the country's 30 newest from past editions
// (data/earlier/<cc>.json, written with the story pages by build-static-pages.ps1, which
// keeps each page 90 days). Each links to its own page. Until Nov 2026 a story could not
// be found again once it left the edition. In another language the ones we have translated
// come first (data/earlier/<lang>/<cc>.json, build-lang-data.ps1); where they are fewer than
// twelve, English ones fill the list, marked as English.
const EARLIER_STORIES = new Map();
const hasOwnEarlier = code => !!(LANG && String(LANG.earlier || '').split(',').includes(code));
function renderEarlierStories(countryId) {
  const el = document.getElementById('cv-earlier');
  if (!el) return;
  el.hidden = true;
  el.innerHTML = '';
  const show = ([english, own]) => {
    if (activeCountryMap?.countryId !== countryId) return;
    const name = COUNTRY_INFO[countryId]?.name || '';
    // Only our own story paths (/ke/some-slug/, /ar/ke/some-slug/) are linked.
    const real = list => (Array.isArray(list) ? list : []).filter(s => s && s.h && /^\/(?:[a-z]{2,8}\/)?[a-z]{2}\/[a-z0-9-]+\/$/.test(String(s.u || '')));
    // Not a story that is above in today's list: a page's address ends in its story's number.
    const today = new Set((AI_BRIEFS[countryId] || []).map(b => String(b.articleId || '').slice(0, 6)));
    const mine = real(own).filter(s => !today.has(s.u.slice(-7, -1)));
    const have = new Set(mine.map(s => s.u.slice(-7, -1)));
    const items = mine.concat(real(english).filter(s => !have.has(s.u.slice(-7, -1))).map(s => ({ h: s.h, u: s.u, d: s.d, en: !!LANG })));
    if (!items.length) return;
    const all = mine.length > 12 ? '/' + LANG.path + '/' + countryId + '/' : '/' + countryId + '/';
    el.innerHTML = '<h3 class="cv-earlier-head">Earlier stories</h3><ul>' +
      items.slice(0, 12).map(s =>
        '<li><a href="' + escapeHtml(s.u) + '"' + (s.en ? IN_ENGLISH : '') + '>' +
          (s.d ? '<span>' + escapeHtml(formatShortDate(s.d + 'T12:00:00Z')) + '</span>' : '') + escapeHtml(s.h) + '</a></li>').join('') +
      '</ul>' +
      (items.length > 12 ? '<a class="cv-earlier-all" href="' + all + '">More earlier ' + escapeHtml(name) + ' stories &rarr;</a>' : '');
    el.hidden = false;
  };
  if (EARLIER_STORIES.has(countryId)) { show(EARLIER_STORIES.get(countryId)); return; }
  const get = path => fetch('data/earlier/' + path + '.json?v=' + encodeURIComponent(String(AI_BRIEFS_AT || '')))
    .then(r => (r.ok ? r.json() : []))
    .catch(() => []);
  Promise.all([get(countryId), hasOwnEarlier(countryId) ? get(LANG.code + '/' + countryId) : []])
    .then(lists => { EARLIER_STORIES.set(countryId, lists); show(lists); });
}

function renderBriefDesk(countryId) {
  const cards = document.getElementById('cv-cards');
  const meta = document.getElementById('cv-story-meta');
  cards.onclick = null;
  cards.onkeydown = null;
  cards.classList.remove('queue-collapsed', 'card-open');
  cards.classList.add('news-brief');
  updateStoryLensControls();
  const briefs = (AI_BRIEFS[countryId] || []).filter(b => b && b.headline && (b.body || b.dek));
  // The desk's own order. A lens chosen in the Wire does not reach in here: with no
  // control on this page, it would reorder the list for no visible reason.
  const rankedBriefs = rankStoryEntries(briefs, 'general');
  const sourceCount = uniqueSourceCount(briefs);
  // On a short day the news comes first: no "1 story from 1 source" over the one story, and
  // the earlier stories, each with its date, before the box that asks to follow (27 Dec 2026).
  const stamp = briefs.length ? updatedStampHtml(countryId, briefs) : '';
  const short = !!stamp && briefs.length < 3;
  if (meta) meta.classList.toggle('one', short);
  if (meta && briefs.length) {
    meta.innerHTML = short ? stamp.replace('<i style="font-style:normal"> · </i>', '')
      : escapeHtml(briefs.length + (briefs.length === 1 ? ' story' : ' stories') + ' from ' + sourceCount + (sourceCount === 1 ? ' source' : ' sources')) + stamp;
  }
  const earlier = document.getElementById('cv-earlier'), follow = document.getElementById('cv-follow');
  if (earlier && follow) earlier[briefs.length < 4 ? 'after' : 'before'](follow);
  if (!briefs.length) {
    const wire = regionalWireFor(countryId);
    if (wire) {
      if (meta) meta.textContent = wire.label + ' · no local stories yet';
      cards.innerHTML = wire.html;
      wireBriefAccordion(cards);
    } else {
      if (meta) meta.textContent = 'No stories today';
      cards.innerHTML = renderCountryFile(countryId);
    }
    mountCountryListen();
    return;
  }
  cards.innerHTML =
    '<div class="cv-brief-desk">' +
      rankedBriefs.map((entry, i) => briefRowHtml(
        entry.story,
        i,
        '',
        countryId,
        entry.story.published || AI_BRIEFS_DATES[countryId] || AI_BRIEFS_AT,
        entry.sourceIndex
      )).join('') +
    '</div>';
  wireBriefAccordion(cards);
  mountCountryListen();
}

function wireBriefAccordion(cards) {
  const setRowOpen = (row, open) => {
    const summary = row?.querySelector('.cv-news-summary');
    const detail = row?.querySelector('.cv-brief-main');
    if (!row || !summary || !detail) return;
    row.classList.toggle('is-open', open);
    detail.hidden = !open;
    summary.setAttribute('aria-expanded', String(open));
  };

  // On phones a tap opens the story itself, and a swipe leads to the next one. Rows that
  // unfolded in the list (to 24 Dec 2026) needed a second tap for the whole story, and the
  // owner disliked the folding. On a wider screen a row still opens in place.
  const phone = window.matchMedia('(max-width:720px)');
  if (phone.matches) cards.querySelectorAll('.cv-news-summary').forEach(summary => {
    summary.removeAttribute('aria-expanded');
    summary.removeAttribute('aria-controls');
  });

  cards.onclick = event => {
    const readerButton = event.target.closest('[data-story-key]');
    if (readerButton) {
      openRegisteredStory(readerButton.dataset.storyKey, readerButton);
      return;
    }
    const summary = event.target.closest('.cv-news-summary');
    if (!summary) return;
    const row = summary.closest('.cv-news-row');
    if (!row) return;
    const storyKey = row.querySelector('[data-story-key]')?.dataset.storyKey;
    if (phone.matches && storyKey) { openRegisteredStory(storyKey, summary); return; }
    const opening = !row.classList.contains('is-open');
    if (opening) {
      cards.querySelectorAll('.cv-news-row.is-open').forEach(openRow => {
        if (openRow !== row) setRowOpen(openRow, false);
      });
    }
    setRowOpen(row, opening);
  };

  cards.onkeydown = event => {
    const summary = event.target.closest('.cv-news-summary');
    if (!summary) return;
    const summaries = Array.from(cards.querySelectorAll('.cv-news-summary'));
    const index = summaries.indexOf(summary);
    let next = -1;
    if (event.key === 'ArrowDown') next = (index + 1) % summaries.length;
    else if (event.key === 'ArrowUp') next = (index - 1 + summaries.length) % summaries.length;
    else if (event.key === 'Home') next = 0;
    else if (event.key === 'End') next = summaries.length - 1;
    else if (event.key === 'Escape' && summary.getAttribute('aria-expanded') === 'true') {
      event.preventDefault();
      setRowOpen(summary.closest('.cv-news-row'), false);
      return;
    }
    if (next >= 0) {
      event.preventDefault();
      summaries[next].focus();
    }
  };
}

// "Why it matters" is shown only when it adds something. Many came back as the dek in
// other words, and a story without one got a stock line for its topic ("This can affect
// prices, jobs, investment, or the cost of moving money.") - the same sentence under
// every business story on the site. Neither is shown now.
function briefWhy(brief) {
  const why = String(brief?.why || '').trim();
  return whyShown(why, brief) ? why : '';
}
function whyShown(why, story) {
  return !!why && !whyNonAnswer(why) && !whyRestates(why, story) && !whyGuesses(why) && !whyGeneric(why);
}
// Nor one that only says what the report leaves out ("The packet names no company,
// market, regulator or contract affected"; "This report establishes no direct effect on
// farming"). A lens line like that falls back to the story's own why line. Same test
// as story-shape.ps1 Test-WhyNonAnswer (13 Nov 2026).
const WHY_NON_ANSWER_RE = /\bpacket\b|\b(?:establish(?:es)?|names?|mentions?|cites?|gives?|lists?|identifies|specifies|includes?|provides?|offers?|contains?|says?|shows?|states?) no\b|\b(?:does|do|did)(?: not|n't) (?:name|say|mention|specify|identify|state|give|include|indicate|list|provide|report|detail|establish|show|link|connect|cite|describe|explain)\b|\bno (?:[\w-]+,? ){0,6}(?:is|are|was|were) (?:named|mentioned|given|reported|provided|cited|identified|specified|stated)\b|\bno (?:[\w'\u2019-]+,? ){1,7}(?:named|mentioned|identified|specified|stated|given|listed) in\b|\bnot (?:specified|mentioned|stated|named|reported|identified|disclosed)\b|\bno (?:direct |clear |stated |reported |obvious )?(?:link|connection|relevance|bearing)\b|\b(?:is|are) not (?:directly )?(?:relevant|linked|connected)\b|\b(?:it is|it's|remains) unclear\b|\bno (?:further )?(?:information|details?|figures?|data)\b/i;
function whyNonAnswer(why) {
  return WHY_NON_ANSWER_RE.test(String(why || ''));
}
// Nor one a reader cannot check: no figure, no date, and a stock verb where the effect
// should be ("highlights the role of", "raises questions about", "aims to equip"). The
// writer sends these back (write-briefs.ps1) but keeps one when the rewrite fails; the
// same test as story-shape.ps1 Test-WhyGeneric, which hides it on the static pages.
const WHY_GENERIC_RE = /\b(?:rais(?:es|ed|ing) (?:\w+ )?(?:questions?|concerns?|fears|doubts)|unresolved questions|left with questions|highlight(?:s|ed|ing)?|underscor(?:es|ed|ing)|has implications|implications for|aims? to|seeks? to|is important|the importance of|remains? an? (?:\w+ )?(?:concern|challenge|issue|priority)|sheds? light|draws? attention|serves? as a reminder|reflects? (?:the|a|an|its|their)|demonstrat(?:es|ed|ing)|(?:affects?|matters? (?:to|for)) (?:the )?(?:economy|country|nation|sector|region|public|population|citizens|residents|people)\b)/i;
const WHY_DATED_RE = /\b(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday|January|February|March|April|June|July|August|September|October|November|December)\b/;
function whyGeneric(why) {
  const text = String(why || '');
  if (!text || /\d/.test(text) || WHY_DATED_RE.test(text)) return false;
  return WHY_GENERIC_RE.test(text);
}
// Nor one that has to guess: the desk asks for the effect the report states (the same
// words as story-shape.ps1 Test-WhyGuesses). Lower-case "may" only: "in May" is a month.
function whyGuesses(why) {
  return /\b(?:may|might|could(?! not\b))\b/.test(why) || /\b(?:potentially|possibly|perhaps|presumably|likely to)\b/i.test(why);
}

function whyWords(text) {
  return (String(text || '').toLowerCase().match(/[\p{L}\p{N}]+/gu) || []).filter(w => w.length > 2 && !WHY_STOP.has(w));
}
function whyRestates(why, story) {
  const words = whyWords(why);
  if (words.length < 4) return false;
  const share = text => { const told = new Set(whyWords(text)); return words.filter(w => told.has(w)).length / words.length; };
  const top = (story?.headline || '') + ' ' + (story?.dek || '');
  if (share(top) >= WHY_RESTATE_SHARE) return true;
  // The opening paragraph too (10 Nov 2026), at a higher bar, as story-shape.ps1
  // Test-WhyRestatesDek.
  const lead = (story?.paragraphs || []).find(p => String(p || '').trim()) || '';
  return !!lead && share(top + ' ' + lead) >= WHY_RESTATE_LEAD_SHARE;
}


// Under a heading that says "Airports", "Jomo Kenyatta International Airport" is Jomo Kenyatta:
// the long names took two lines each and pushed the list past a laptop's window.
function airportShortName(name) {
  return String(name || '').replace(/\s+(?:International\s+)?Airport$/i, '') || String(name || '');
}

function renderAlmanacFromGis(countryId, info) {
  const gis = COUNTRY_GIS[countryId] || { places: [] };
  const places = gis.places || [];

  // Agriculture: World Bank figures, then FAOSTAT's main farm exports with their value.
  const ag = document.getElementById('cv-ag');
  const agMeta = document.getElementById('cv-ag-meta');
  const farm = countryFacts(countryId)?.farm;
  const farmItems = (farm?.items || []).slice(0, 3);
  if (agMeta) agMeta.textContent = '';
  ag.innerHTML = factGridHtml(countryId, 'farmers') +
    (farmItems.length || farm?.note
      ? '<div class="cv-ag-line"><span class="cv-ag-line-key">Main farm exports, a year</span><span class="cv-ag-line-val">' +
          (farmItems.length
            ? farmItems.map(i => escapeHtml(i.label) + ' ' + escapeHtml(formatFactValue('usd', i.usd))).join(' · ')
            : escapeHtml(farm.note)) +
        '</span></div>' +
        '<div class="cv-fact-source">' + escapeHtml(window.ASJ_COUNTRY_FACTS?.sources?.farm || 'FAOSTAT') + '</div>'
      : '');

  // Food prices: WFP's retail prices at its best-covered market, against a year earlier.
  const foodEl = document.getElementById('cv-food');
  if (foodEl) foodEl.innerHTML = foodPricesHtml(countryId);
  // The same planting months and prices as a page that can be shared or found in a search
  // (scripts/country-guides.ps1), for the countries that have one.
  const seasons = countryFacts(countryId)?.cropCal || {};
  const hasFarmPage = !!countryFacts(countryId)?.food?.items?.length ||
    Object.keys(seasons).some(k => k[0] !== '_' && ((seasons[k].s || []).length || (seasons[k].h || []).length));
  linkGuidePage('cv-farm-page', hasFarmPage ? 'farming/' + countryId : '');

  // Largest cities: the median of three sources' populations.
  const cities = largestCities(countryId);
  const mkt = document.getElementById('cv-markets');
  const mktMeta = document.getElementById('cv-mkt-meta');
  if (mktMeta) mktMeta.textContent = 'Population · median of Natural Earth, GeoNames, Wikidata';
  mkt.innerHTML = cities.length
    ? '<div class="cv-mkt-row head"><span>City</span><span></span><span>Population</span></div>' +
      cities.map(p =>
        '<div class="cv-mkt-row">' +
          '<div class="cv-mkt-name"><span>' + escapeHtml(p.name) + '</span></div>' +
          '<div class="cv-mkt-tier">' + (p.capital ? 'Capital' : '') + '</div>' +
          '<div class="cv-mkt-pop">' + formatCompactPop(p.pop) + '</div>' +
        '</div>'
      ).join('')
    : '<div class="cv-empty">' + (factsIn(countryId) ? 'No city population figures on file.' : NOT_YET + '.') + '</div>';

  // Ports and airports: World Port Index and OurAirports, nothing inferred.
  const infra = document.getElementById('cv-infra');
  const ports = countryPorts(countryId);
  const airports = countryAirports(countryId);
  const list = (title, items, line, empty) =>
    '<div class="cv-route-group"><div class="cv-route-title">' + title + (factsIn(countryId) ? ' <b>' + items.length + '</b>' : '') + '</div>' +
      (items.length ? '<ul class="cv-route-list">' + items.map(line).join('') + '</ul>' : '<p class="cv-route-empty">' + empty + '</p>') +
    '</div>';
  infra.innerHTML =
    list('Seaports', ports, p => '<li><span>' + escapeHtml(p.name) + '</span><small>' + escapeHtml(p.size || '') + (p.size ? ' harbour' : '') + '</small></li>',
      LANDLOCKED.has(countryId) ? 'Landlocked: no seaport.' : factsIn(countryId) ? 'None in the World Port Index.' : NOT_YET + '.') +
    list('Airports with scheduled flights', airports, a => { const name = airportShortName(a.name); return '<li><span>' + escapeHtml(name) + (a.iata ? ' (' + escapeHtml(a.iata) + ')' : '') + '</span><small>' + escapeHtml(a.city && !name.startsWith(a.city) ? a.city : '') + '</small></li>'; },
      factsIn(countryId) ? 'None listed in OurAirports.' : NOT_YET + '.') +
    railSummaryHtml(countryId) +
    '<div class="cv-fact-source">NGA World Port Index · OurAirports · OpenStreetMap</div>';

  renderGlance(countryId);
}

// A food's price against a year earlier, in percent, or null.
function foodPriceChange(item) {
  const change = Number.isFinite(item.yearAgo) && item.yearAgo > 0 ? ((item.price - item.yearAgo) / item.yearAgo) * 100 : null;
  // A fivefold jump (Nigeria's sugar, Oct 2026: NGN 968 to 4,800 for the same 500 g)
  // is far likelier a recording error than a price. Show no change rather than a
  // number nobody should act on.
  return change !== null && (change > 300 || change < -75) ? null : change;
}

// WFP's market names, spelled as the places spell themselves ("IFO (Daadab)" is Ifo,
// one of the Dadaab camps).
function foodMarketName(food) {
  return String(food?.market || '').replace(/\bDaadab\b/g, 'Dadaab').replace(/^IFO\b/, 'Ifo');
}

/* At a glance, phones only. There Signals stacks into some 3,000px, and the figures most
   visits come for - growth, inflation, the main export, port and airport, food prices -
   sat one to four screens down, two of them under another audience's tab. Each cell
   opens its section. */
function renderGlance(countryId) {
  const el = document.getElementById('cv-glance');
  if (!el) return;
  if (!el.dataset.wired) {
    el.dataset.wired = '1';
    el.addEventListener('click', event => {
      const button = event.target.closest('[data-glance-target]');
      if (!button) return;
      if (audienceSelect && audienceSelect.value !== button.dataset.glanceMode) {
        audienceSelect.value = button.dataset.glanceMode;
        audienceSelect.dispatchEvent(new Event('change'));
      }
      // Its tab, from the top of the panel.
      const target = document.getElementById(button.dataset.glanceTarget);
      const index = signalsSections(button.dataset.glanceMode).findIndex(section => section.contains(target));
      if (index < 0) return;
      showSignalsTab(button.dataset.glanceMode, index);
      showPanelStart();
    });
  }
  // item.when: the date the figure is from, in ms (0 for things with no date, like a
  // port); item.cmp: how it sits against the rest of Africa, where that is known.
  const cell = (item, mode, target, cls = '') => ({
    when: item.value === '—' ? -1 : Number(item.when) || 0,
    empty: item.value === '—' || item.value === 'Landlocked',
    // A World Bank figure or a stock market is on file from the start, so a dash is final.
    // An exchange rate or a forecast may still be on its way.
    final: item.value === '—' && !!item.onFile,
    html: '<button type="button" class="cv-glance-cell' + cls + (item.value === '—' ? ' is-missing' : '') + '" data-glance-mode="' + mode + '" data-glance-target="' + target + '">' +
      '<span class="cv-glance-key">' + escapeHtml(item.key) + '</span>' +
      '<span class="cv-glance-val">' + escapeHtml(item.value) + '</span>' +
      '<span class="cv-glance-sub">' + escapeHtml(item.sub) + '</span>' +
      (item.cmp ? '<span class="cv-glance-cmp">' + escapeHtml(item.cmp) + '</span>' : '') +
    '</button>'
  });
  const farm = countryFacts(countryId)?.farm;
  const topExport = (farm?.items || [])[0];
  const port = countryPorts(countryId)[0];
  const portCount = countryPorts(countryId).length;
  const food = countryFacts(countryId)?.food;
  const changes = (food?.items || []).map(foodPriceChange).filter(c => c !== null).sort((a, b) => a - b);
  const median = changes.length ? changes[Math.floor((changes.length - 1) / 2)] / 2 + changes[Math.ceil((changes.length - 1) / 2)] / 2 : null;
  // Without a year-earlier price (23 countries in Nov 2026), the first food's price.
  const firstFood = (food?.items || [])[0];
  const foodWhen = Date.parse(String(food?.date || '').slice(0, 7) + '-15T12:00:00Z') || 0;
  const foodMonth = foodWhen ? ' · ' + new Date(foodWhen).toLocaleDateString('en-GB', { month: 'short', year: 'numeric', timeZone: 'UTC' }) : '';
  const where = ' at ' + foodMarketName(food) + (food?.camp ? ', a refugee camp' : '') + foodMonth;
  const foodItem = median !== null
    ? { key: 'Food prices', value: (median > 0 ? '+' : '') + Math.round(median) + '% on a year', when: foodWhen,
        sub: (changes.length > 1 ? 'Median of ' + changes.length + ' foods' : '1 food') + where }
    : firstFood
      ? { key: 'Food prices', value: firstFood.commodity, when: foodWhen,
          sub: (firstFood.currency === 'SLL' ? 'SLE ' + Math.round(firstFood.price / 1000) : firstFood.currency + ' ' + Math.round(firstFood.price).toLocaleString('en-US')) +
               ' a ' + String(firstFood.unit || '').toLowerCase() + where }
      : { key: 'Food prices', value: '—', sub: 'No current WFP prices' };
  // The World Port Index's own spelling, or the English name it gives in brackets
  // ("Mina Tarabulus (Tripoli)"). The airport by name: OurAirports' city is often the
  // airport's own town (Lumbadzi for Lilongwe, Plaine Magnien for Mauritius).
  const portItem = port
    ? { key: 'Main seaport', value: (/\(([^)]+)\)/.exec(port.name) || [])[1] || port.name, sub: (port.size ? port.size.toLowerCase() + ' harbour' : 'Seaport') + (portCount > 1 ? ' · ' + portCount + ' in all' : '') }
    : { key: 'Main seaport', value: LANDLOCKED.has(countryId) ? 'Landlocked' : '—', sub: LANDLOCKED.has(countryId) ? 'No coast' : factsIn(countryId) ? 'None listed' : NOT_YET };

  // The figures follow the reader's lens (the For Farmers / Investors / Diaspora tabs
  // above), and each opens a section of that same lens. Until Nov 2026 it was one mixed
  // set of six for everyone, and tapping growth from the farmers' tab quietly switched
  // the reader to the investors' tab.
  // A World Bank figure says what it measures ("share of GDP") as well as its year, and
  // where the median of the African countries reporting it is known, which side of it
  // this country sits. Neutral words: higher inflation is worse, higher internet use is
  // better, and the reader knows which is which.
  const fact = (key, label) => {
    const k = kpiFact(countryId, key, label);
    const f = countryFact(countryId, key);
    k.onFile = true;
    if (k.value === '—' || !f) return k;
    k.sub = FACT_DEFS[key].sub + ' · ' + String(k.sub).replace(/^World Bank /, '');
    k.when = Date.UTC(f.y, 6, 1);
    const med = africaMedian(key);
    if (Number.isFinite(med)) {
      const fmt = FACT_DEFS[key].fmt;
      const mine = formatFactValue(fmt, f.v), theirs = formatFactValue(fmt, med);
      k.cmp = mine === theirs ? 'At the Africa median'
        : (f.v > med ? 'Above' : 'Below') + ' the Africa median (' + theirs + ')';
    }
    return k;
  };
  const mode = ['farmers', 'investors', 'diaspora'].includes(audienceSelect?.value) ? audienceSelect.value : 'farmers';
  let cells, spare;
  const SPARE_AT = { farmers: 'cv-ag', investors: 'cv-sectors', diaspora: 'cv-dia-sectors' };
  if (mode === 'investors') {
    const idx = indexForCountry(countryId);
    const pct = idx && Number.isFinite(idx.changePct) ? idx.changePct : null;
    const idxStale = idx && marketAgeDays(idx.date) > 7;
    const indexItem = idx
      ? { key: 'Stock market', value: Number(idx.level).toLocaleString('en-US', { maximumFractionDigits: idx.level >= 1000 ? 0 : 2 }),
          when: Date.parse(String(idx.date || '').slice(0, 10) + 'T12:00:00Z') || 0,
          sub: idx.name + (pct !== null ? ' · ' + (pct > 0 ? '+' : '') + pct + '% on the day' : '') + ' · ' + (idxStale ? 'stale, ' : '') + formatMarketDate(idx.date) }
      : { key: 'Stock market', value: '—', sub: 'No index on file', onFile: true };
    cells = [
      cell(fact('growth'), mode, 'cv-econ-wrap'),
      cell(fact('inflation'), mode, 'cv-econ-wrap'),
      cell(indexItem, mode, 'cv-heatmap', pct === null || idxStale ? '' : pct > 0 ? ' gain' : pct < 0 ? ' loss' : ''),
      cell(fact('fdi'), mode, 'cv-sectors'),
      cell(fact('exports'), mode, 'cv-sectors'),
      cell(fact('extDebt'), mode, 'cv-sectors')
    ];
    spare = ['unemployment'];
  } else if (mode === 'diaspora') {
    const ccy = investorForCountry(countryId, COUNTRY_INFO[countryId]).currency;
    const rate = (window.__FX || {})[ccy];
    const fxItem = Number.isFinite(rate)
      ? { key: '$1 buys', value: formatFxRate(rate) + ' ' + ccy, when: Date.parse(window.__FX_AT || '') || 0, sub: (CCY_NAME[ccy] || 'Local currency') + (formatFxDate(window.__FX_AT) ? ' · ' + formatFxDate(window.__FX_AT) : '') }
      : { key: '$1 buys', value: '—', sub: ccy ? 'No rate for ' + ccy : 'No currency on file' };
    cells = [
      cell(fxItem, mode, 'cv-dia-fx'),
      cell(fact('remitCost'), mode, 'cv-dia-sectors'),
      cell(fact('remitUsd'), mode, 'cv-dia-sectors'),
      cell(fact('remitGdp'), mode, 'cv-dia-sectors'),
      cell(fact('internet'), mode, 'cv-dia-sectors'),
      cell(fact('electricity'), mode, 'cv-dia-sectors')
    ];
    spare = ['inflation'];
  } else {
    cells = [
      // FAOSTAT's 2022-24 average, dated to its middle year.
      cell({ key: 'Top farm export', value: topExport ? topExport.label : '—', when: Date.UTC(2023, 6, 1), sub: topExport ? formatFactValue('usd', topExport.usd) + ' a year' : 'Not published' }, mode, 'cv-ag'),
      cell(foodItem, mode, 'cv-food', median === null || !Math.round(median) ? '' : median > 0 ? ' up' : ' down'),
      // About this month, so it is the freshest thing on the farmers' card.
      cell({ ...seasonGlanceItem(countryId), when: Date.now() }, mode, 'cv-crop-cal'),
      cell(fact('agJobs', 'Jobs in farming'), mode, 'cv-ag'),
      cell(portItem, mode, 'cv-infra'),
      // In the main airport's place (27 Dec 2026), which Transport still names: rain is what a
      // farmer opens the page for.
      cell({ ...rainGlanceItem(countryId), when: Date.now() }, mode, 'cv-days')
    ];
    spare = ['cerealYield', 'agShare', 'agLand', 'undernourished'];
  }
  // A box with a dash in it tells the reader nothing: 77 of the 165 overviews had one (27 Dec
  // 2026). Another figure the country does report takes its place, and "Landlocked" gives way
  // the same way. The section behind each box still says what is not reported.
  for (const key of spare) {
    const sure = cells.findIndex(c => c.final), gap = sure < 0 ? cells.findIndex(c => c.empty) : sure;
    if (gap < 0) break;
    const c = cell(fact(key), mode, SPARE_AT[mode]);
    if (!c.empty) cells[gap] = c;
  }
  // Still two dashes: the row goes (28 Dec 2026). Equatorial Guinea said "Remittances, not
  // reported" twice, side by side. In pairs, so no box is left standing alone.
  const bare = cells.filter(c => c.final), cut = bare.slice(-Math.min(bare.length - bare.length % 2, cells.length - 2));
  if (bare.length > 1) cells = cells.filter(c => !cut.includes(c));
  // Newest first: today's exchange rate or stock move before a World Bank figure from two
  // years ago, and anything with no figure last. Ties keep the order above.
  cells = cells.map((c, i) => ({ ...c, i })).sort((a, b) => b.when - a.when || a.i - b.i);
  el.innerHTML =
    '<h4 class="sr-only">At a glance</h4>' +
    '<div class="cv-glance-grid' + (cells.length < 6 ? ' is-short' : '') + '">' + cells.map(c => c.html).join('') + '</div>' + holidayLineHtml(countryId);
  loadHolidays();
}

// What the season calendar says about this month: the crops being harvested, or failing
// that planted, among the ones the calendar shows (staples first, then main exports).
function seasonGlanceItem(countryId) {
  const staples = (countryFacts(countryId)?.staples || []).filter(Boolean);
  const crops = Array.from(new Set([...staples, ...farmExportsForCountry(countryId).slice(0, 3)])).slice(0, 5);
  const month = new Date().getMonth() + 1;
  const monthName = new Date().toLocaleDateString('en-GB', { month: 'long' });
  if (!crops.length) return { key: 'This month', value: '—', sub: 'No season file' };
  const harvest = [], planting = [];
  for (const crop of crops) {
    const spec = seasonSpecForCountry(countryId, crop);
    if (!spec) continue;
    if ((spec.h || []).includes(month)) harvest.push(crop);
    else if ((spec.s || []).includes(month)) planting.push(crop);
  }
  const name = list => list.slice(0, 2).join(', ') + (list.length > 2 ? ' +' + (list.length - 2) : '');
  if (harvest.length) return { key: 'This month', value: name(harvest), sub: 'Harvest or market season, ' + monthName };
  if (planting.length) return { key: 'This month', value: name(planting), sub: 'Planting season, ' + monthName };
  return { key: 'This month', value: 'Between seasons', sub: 'For ' + name(crops) + ', ' + monthName };
}

// A link from Signals to the page of its own a rate or a planting calendar has: in the
// reader's language where the page exists in it (French, Portuguese, Swahili, Arabic).
function linkGuidePage(id, path) {
  const a = document.getElementById(id);
  if (!a) return;
  a.hidden = !path;
  if (path) a.href = guideHref(path);
}
const GUIDE_LANGS = ['fr', 'pt', 'sw', 'ar'];
function guideHref(path) {
  return (LANG && GUIDE_LANGS.includes(LANG.code) ? '/' + LANG.code : '') + '/' + path + '/';
}

/* The next public holiday (27 Dec 2026): a line under At a glance, or in Quick facts on a
   computer (country-sidebar.js). The dates are the ones the /holidays/ pages are built from,
   fetched once, when the first country opens. Until they arrive the line keeps its place.
   Under it, where a national or local vote has a date, the next one, from the file the
   /elections/ page is built from. The countries listed here keep a place for it from the
   start; one that is missing from the list still gets its line, a moment late. */
let holidayFile = null, holidayNames = null, holidayAsked = false, voteFile = null;
const VOTES_DATED = 'bi cm gm ke mu ng so ss';
function loadHolidays() {
  if (holidayAsked) return;
  holidayAsked = true;
  const get = path => fetch(path).then(r => r.ok ? r.json() : null).catch(() => null);
  Promise.all([get('/data/holidays.json'), LANG && GUIDE_LANGS.includes(LANG.code) ? get('/data/holiday-names.json') : null, get('/data/elections.json')]).then(([days, names, votes]) => {
    holidayFile = days?.c || {};
    holidayNames = names?.n || null;
    voteFile = votes || {};
    document.getElementById('cv-vote-page')?.remove();
    const line = document.getElementById('cv-holiday-page');
    if (line) line.outerHTML = holidayLineHtml(line.dataset.cc);
    window.__asjRailRender?.();
  });
}
// The day it is in Africa, not where the reader is: in Seattle a holiday was still "Today"
// half a day after it had ended in Nairobi.
const africaToday = () => new Date(Date.now() + 2 * 3600000).toISOString().slice(0, 10);
function sayDay(day, year) {
  if (day === africaToday()) return 'Today';
  return new Intl.DateTimeFormat('en-GB', { day: 'numeric', month: 'long', year: year && day.slice(0, 4) !== africaToday().slice(0, 4) ? 'numeric' : undefined, timeZone: 'UTC' }).format(new Date(day + 'T12:00:00Z'));
}
function nextVote(countryId) {
  const href = guideHref('elections');
  if (!voteFile) return VOTES_DATED.split(' ').includes(countryId) ? { name: '\u00a0', when: '\u00a0', href } : null;
  const today = africaToday();
  const next = (voteFile.votes || []).filter(v => v.cc === countryId && v.day >= today).sort((a, b) => (a.day < b.day ? -1 : 1))[0];
  const said = next && voteFile.words?.[next.what];
  return said ? { name: said[LANG?.code] || said.en, when: sayDay(next.day, true), href } : null;
}
function nextHoliday(countryId) {
  const href = guideHref('holidays/' + countryId);
  if (!holidayFile) return { name: '\u00a0', when: '\u00a0', href };
  const today = africaToday();
  // A row is day, name, 1 when the moon decides, and the extra day off a Sunday may bring.
  const next = (holidayFile[countryId]?.d || [])
    .map(r => ({ day: r[0] >= today ? r[0] : r[3], name: r[1], moon: r[2] }))
    .filter(r => r.day >= today).sort((a, b) => (a.day < b.day ? -1 : a.day > b.day ? 1 : 0))[0];
  if (!next) return null;
  return { name: holidayNames?.[next.name]?.[LANG?.code] || next.name, when: sayDay(next.day) + (next.moon ? ' \u00b7 the moon decides' : ''), href };
}
function holidayLineHtml(countryId) {
  const line = (h, id, label) => !h ? '' : '<a class="cv-all-markets cv-holiday" id="' + id + '" data-cc="' + countryId + '" href="' + h.href + '"><span>' + label + '</span><b>' + escapeHtml(h.name) + '</b><span>' + escapeHtml(h.when) + '</span><i aria-hidden="true">&rarr;</i></a>';
  return line(nextHoliday(countryId), 'cv-holiday-page', 'Next holiday') + line(nextVote(countryId), 'cv-vote-page', 'Next vote');
}

// WFP retail prices for the four foods it tracks most at one market. Where WFP has no
// current monitoring the section says so - it does not borrow a neighbour's prices.
function foodPricesHtml(countryId) {
  const food = countryFacts(countryId)?.food;
  const name = COUNTRY_INFO[countryId]?.name || 'this country';
  if (!food || !(food.items || []).length) {
    return '<div class="cv-empty">The World Food Programme publishes no current market prices for ' + escapeHtml(name) + '.</div>';
  }
  const monthLabel = ym => {
    const [y, m] = String(ym || '').split('-').map(Number);
    return y && m ? new Intl.DateTimeFormat('en-GB', { month: 'short', year: 'numeric', timeZone: 'UTC' }).format(new Date(Date.UTC(y, m - 1, 1))) : '';
  };
  const num = v => Number(v).toLocaleString('en-US', { maximumFractionDigits: v >= 100 ? 0 : 2 });
  const rows = food.items.map(raw => {
    // Sierra Leone redenominated in 2022 (1 new leone = 1,000 old); WFP still records
    // old leones, which no shop has priced in since. Show the currency people use.
    const item = raw.currency === 'SLL'
      ? { ...raw, currency: 'SLE', price: raw.price / 1000, yearAgo: Number.isFinite(raw.yearAgo) ? raw.yearAgo / 1000 : raw.yearAgo }
      : raw;
    const change = foodPriceChange(item);
    const cls = change === null ? '' : change > 0 ? ' up' : ' down';
    return '<li><span>' + escapeHtml(item.commodity) + ' <small>per ' + escapeHtml(item.unit) + '</small></span>' +
      '<b>' + escapeHtml(item.currency) + ' ' + num(item.price) + '</b>' +
      '<em class="cv-food-change' + cls + '">' + (change === null ? '—' : (change > 0 ? '+' : '') + Math.round(change) + '% on a year') + '</em></li>';
  }).join('');
  const market = foodMarketName(food);
  // In Kenya and Uganda WFP's only current retail monitoring is in refugee camps and
  // settlements. Those prices are real, but they are not the country's, so say so
  // before the list rather than in the source line under it.
  const campNote = food.camp
    ? '<p class="cv-food-warning">WFP currently records food prices in ' + escapeHtml(name) + ' only in refugee camps. These are prices at ' + escapeHtml(market) + ', not a national average.</p>'
    : '';
  return campNote + '<ul class="cv-food-list">' + rows + '</ul>' +
    '<div class="cv-fact-source">' + escapeHtml(market) + (food.camp ? ' refugee camp' : '') + ' market · retail · ' + escapeHtml(monthLabel(food.date)) + ' · World Food Programme</div>';
}

// CIA World Factbook railway totals (factbook.json, October 2026), [km, year]: the whole
// network, lines out of use included. A second, independent figure beside
// OpenStreetMap's, which maps only what is not marked disused - so Kenya is 1,886 km in
// OpenStreetMap against 3,819 in the Factbook, most of the old metre-gauge network idle.
const RAIL_FACTBOOK = {
  ao: [2761, 2022], bf: [622, 2014], bj: [438, 2014], bw: [888, 2014], cd: [4007, 2014], cg: [510, 2014],
  ci: [660, 2008], cm: [987, 2014], dj: [97, 2017], dz: [4020, 2019], eg: [5085, 2014], er: [306, 2018],
  et: [659, 2017], ga: [649, 2014], gh: [947, 2022], gn: [1086, 2017], ke: [3819, 2018], lr: [429, 2008],
  ma: [2067, 2014], mg: [836, 2018], ml: [593, 2014], mr: [728, 2014], mw: [767, 2014], mz: [4787, 2014],
  na: [2628, 2014], ng: [3798, 2014], sd: [7251, 2014], sn: [906, 2017], ss: [248, 2018], sz: [301, 2014],
  tg: [568, 2014], tn: [2173, 2014], tz: [4097, 2022], ug: [1244, 2014], za: [30400, 2021], zm: [3126, 2014],
  zw: [3427, 2014]
};
// Track OpenStreetMap maps as railway where no train runs (checked against Wikipedia,
// October 2026). Libya's 136 km were scraps of unfinished line and a road.
const RAIL_NOT_IN_SERVICE = {
  ly: 'Libya has had no railway in service since 1965. Work on new lines stopped in 2011.',
  td: 'Chad has no railway.',
  ne: 'The Niamey–Dosso line, about 145 km built in 2014–16, is not in service.'
};

// Lines the Factbook does not list but that run (checked on Wikipedia, October 2026).
const RAIL_NOTES = {
  sl: 'A private freight line: the 192 km Pepel-Tonkolili iron-ore railway, reopened in 2024. No passenger trains.'
};

function countryRail(countryId) {
  return RAIL_NOT_IN_SERVICE[countryId] ? null : COUNTRY_GIS[countryId]?.rail || null;
}

// Railways, from the OpenStreetMap lines the Atlas draws: route length (each double
// track counted once), how much is standard gauge (the SGR-type lines), the longest
// named lines, and the Factbook's figure for the whole network.
function railSummaryHtml(countryId) {
  const rail = countryRail(countryId);
  const km = Number(rail?.km) || 0;
  const named = (rail?.lines || []).filter(l => l.name && l.km >= 20).slice(0, 4);
  const fmt = n => Math.round(n).toLocaleString('en-US') + ' km';
  const fb = RAIL_FACTBOOK[countryId];
  const note = text => '<p class="cv-route-empty">' + text + '</p>';
  const body = RAIL_NOT_IN_SERVICE[countryId]
    ? note(escapeHtml(RAIL_NOT_IN_SERVICE[countryId]))
    : km
      ? note('Route length of lines not marked disused in OpenStreetMap' + (rail.sgrKm >= 20 ? '; ' + fmt(rail.sgrKm) + ' of it standard gauge' : '') + '.') +
        (named.length ? '<ul class="cv-route-list">' + named.map(l => '<li><span>' + escapeHtml(l.name) + '</span><small>' + fmt(l.km) + (l.gauge === 1435 ? ' · standard' : l.gauge ? ' · ' + l.gauge + ' mm' : '') + '</small></li>').join('') + '</ul>' : '')
      : note('No railway in OpenStreetMap.');
  // Its own year: Algeria has opened lines since the Factbook's 2019 figure.
  const factbook = fb ? note('CIA World Factbook, whole network including idle lines: ' + fmt(fb[0]) + ' (' + fb[1] + ').') : '';
  const extra = RAIL_NOTES[countryId] ? note(escapeHtml(RAIL_NOTES[countryId])) : '';
  return '<div class="cv-route-group"><div class="cv-route-title">Railways <b>' + (km ? fmt(km) : '0') + '</b></div>' + body + extra + factbook + '</div>';
}

// Each country's main farm exports by value, from FAOSTAT (scripts/build-farm-exports.ps1
// via the facts file). This was a hand-made list (Fish for Uganda, Coffee for Tanzania);
// a country FAOSTAT shows little for gets a note, never a generic fallback.
function farmExportsForCountry(countryId) {
  return (countryFacts(countryId)?.farm?.items || []).map(i => i.label);
}

// Africa's 16 landlocked countries, so "no seaport" can say why.
const LANDLOCKED = new Set(['bw', 'bf', 'bi', 'cf', 'td', 'sz', 'et', 'ls', 'mw', 'ml', 'ne', 'rw', 'ss', 'ug', 'zm', 'zw']);

function formatCompactPop(n) {
  if (!n) return '—';
  if (n >= 1e6) return (n / 1e6).toFixed(n >= 1e7 ? 0 : 1) + 'M';
  if (n >= 1e3) return (n / 1e3).toFixed(0) + 'k';
  return String(n);
}

function countryDeskStats(countryId) {
  const gis = COUNTRY_GIS[countryId] || { places: [], rivers: [], lakes: [] };
  const places = gis.places || [];
  // The GIS file's ag_type / is_market / infrastructure tags were generated, not
  // sourced, and are no longer read. "markets" is the largest cities.
  return { gis, places, markets: largestCities(countryId) };
}

function setKpiCells(items) {
  const refs = [
    ['cv-pop-key', 'cv-pop', 'cv-pop-sub'],
    ['cv-weather-key', 'cv-weather', 'cv-weather-sub'],
    ['cv-time-key', 'cv-time', 'cv-time-sub'],
    ['cv-daylight-key', 'cv-daylight', 'cv-daylight-sub']
  ];
  refs.forEach(([keyId, valId, subId], index) => {
    const item = items[index] || { key: '—', value: '—', sub: '—' };
    const valueEl = document.getElementById(valId);
    const cell = valueEl?.closest('.cv-alm-cell');
    document.getElementById(keyId).textContent = item.key;
    valueEl.textContent = item.value;
    valueEl.className = 'cv-alm-val' + (item.green ? ' green' : '');
    document.getElementById(subId).textContent = item.sub || '';
    if (cell) cell.title = item.explain || item.sub || item.key || '';
  });
}

function renderAudienceKpis(countryId, info) {
  const mode = audienceSelect?.value || document.body.dataset.audience || 'farmers';
  if (mode === 'farmers') {
    renderFarmerKpis(countryId);
    loadCountryUtility(countryId, info);
    return;
  }
  // Quick facts on a computer gives every reader the weather, asked for once a country.
  if (weatherAskedFor !== countryId && window.__asjWeather?.id !== countryId && countryFocusPoint(countryId, info) && matchMedia('(min-width:1100px)').matches) {
    weatherAskedFor = countryId;
    loadCountryUtility(countryId, info);
  }
  if (mode === 'diaspora') {
    renderDiasporaKpis(countryId, info);
    return;
  }
  renderInvestorKpis(countryId, info);
  loadGdpHistory(countryId, info);
}

function kpiFact(countryId, key, keyLabel, explain) {
  const fact = countryFact(countryId, key);
  const old = staleFactYear(countryId, key);
  return {
    key: keyLabel || FACT_DEFS[key].label,
    value: fact ? formatFactValue(FACT_DEFS[key].fmt, fact.v) : '—',
    sub: fact ? 'World Bank ' + fact.y : (countryId === 'eh' ? 'No World Bank data' : (old ? 'Last reported ' + old : 'Not reported')),
    explain
  };
}

function renderDiasporaKpis(countryId, info) {
  const inv = investorForCountry(countryId, info);
  setKpiCells([
    { key: 'Population', value: formatPop(livePopulation(info.pop, info.gr)), sub: 'At home', explain: 'Resident population estimate for the country.' },
    kpiFact(countryId, 'remitUsd', 'Remittances', 'Personal remittances received, current US dollars, World Bank.'),
    kpiFact(countryId, 'remitCost', 'Cost to send $200', 'Average total cost of sending $200 to this country, World Bank Remittance Prices Worldwide.'),
    { key: 'Currency', value: inv.currency || '—', sub: CCY_NAME[inv.currency] || 'Local currency', explain: 'The currency a transfer pays out in.' }
  ]);
}

function renderFarmerKpis(countryId) {
  const ports = countryPorts(countryId);
  const airports = countryAirports(countryId);
  // The fourth cell was "Water registry", a count of mapped rivers and lakes that
  // included the neighbours' (Kenya's 17 took in Lake Tanganyika).
  const farm = countryFacts(countryId)?.farm;
  const topExport = (farm?.items || [])[0];
  const ready = factsIn(countryId);
  setKpiCells([
    { key: 'Weather · Live', value: '—', sub: 'Fetching station data', explain: 'Live weather is fetched for the capital or closest mapped reference point.' },
    { key: 'Seaports', value: ready || LANDLOCKED.has(countryId) ? String(ports.length) : '—', sub: ports.length ? 'incl. ' + ports[0].name : (LANDLOCKED.has(countryId) ? 'Landlocked' : ready ? 'None listed' : NOT_YET), explain: 'Ports in the NGA World Port Index, offshore oil terminals excluded.' },
    { key: 'Airports', value: ready ? String(airports.length) : '—', sub: airports.length ? 'With scheduled flights' : ready ? 'None listed' : NOT_YET, explain: 'Airports with scheduled passenger service, from OurAirports.' },
    { key: 'Top farm export', value: topExport ? topExport.label : '—', sub: topExport ? formatFactValue('usd', topExport.usd) + ' a year' : 'Not published', explain: 'Largest crop or livestock export by value, FAOSTAT, 2022–24 average.' }
  ]);
}

// Ports and airports for the Atlas and the country file - real ones only. This used to
// invent nodes when nothing was on file: "<capital> Air Gateway", "<country> Primary
// Corridor", and an "Inland Freight Desk" dry port for any country without a port.
function criticalInfraForCountry(countryId) {
  const items = [];
  for (const p of countryPorts(countryId)) {
    items.push({ kind: 'port', name: p.name, place: p.name, lon: p.lon, lat: p.lat, note: (p.size ? p.size + ' harbour' : 'Seaport') });
  }
  for (const a of countryAirports(countryId)) {
    items.push({ kind: 'airport', name: a.name, place: a.city || a.name, lon: a.lon, lat: a.lat, note: 'Scheduled flights' + (a.iata ? ' · ' + a.iata : '') });
  }
  return items.slice(0, 10);
}

function countInfraKinds(items) {
  return items.reduce((acc, item) => {
    acc[item.kind] = (acc[item.kind] || 0) + 1;
    return acc;
  }, { port: 0, rail: 0, road: 0, dry_port: 0, airport: 0, border: 0, corridor: 0 });
}

function infraKindMeta(kind) {
  return ({
    port: { label: 'Ports', short: 'PT', glyph: 'P', note: 'Cargo gateway' },
    rail: { label: 'Rail', short: 'RL', glyph: 'R', note: 'Rail logistics node' },
    road: { label: 'Road hubs', short: 'RD', glyph: 'X', note: 'Road corridor hub' },
    dry_port: { label: 'Dry ports', short: 'DP', glyph: 'D', note: 'Inland cargo clearance' },
    airport: { label: 'Airports', short: 'AIR', glyph: 'A', note: 'Scheduled flights' },
    border: { label: 'Borders', short: 'BR', glyph: 'B', note: 'Cross-border trade post' },
    corridor: { label: 'Corridors', short: 'CO', glyph: 'C', note: 'Freight movement spine' }
  })[kind] || { label: 'Node', short: 'ND', glyph: 'N', note: 'Critical node' };
}

/* ── Country facts: the same sourced figures, by the same rules, for all 55 ──────────
   Built by scripts/build-country-facts.ps1 into data/country-facts.js. Signals used to
   be a template filled in 55 times: sector words mapped to stock phrases, made-up city
   attributes, a dry port invented for an island. Every figure here is a published value
   with its year; a figure a source does not report is shown as not reported. */
const FACT_DEFS = {
  growth:         { label: 'GDP growth',             sub: 'real, annual',        fmt: 'signedPct' },
  inflation:      { label: 'Inflation',              sub: 'consumer prices',     fmt: 'pct' },
  fdi:            { label: 'Foreign investment',     sub: 'net FDI inflows',     fmt: 'usd' },
  exports:        { label: 'Exports',                sub: 'share of GDP',        fmt: 'pct' },
  unemployment:   { label: 'Unemployment',           sub: 'of labour force',     fmt: 'pct' },
  extDebt:        { label: 'External debt',          sub: 'of national income',  fmt: 'pct' },
  agShare:        { label: 'Farming in the economy', sub: 'share of GDP',        fmt: 'pct' },
  agJobs:         { label: 'Jobs in farming',        sub: 'of all employment',   fmt: 'pct' },
  agLand:         { label: 'Farmland',               sub: 'of land area',        fmt: 'pct' },
  cerealYield:    { label: 'Cereal yield',           sub: 'per hectare',         fmt: 'kg' },
  undernourished: { label: 'Undernourishment',       sub: 'of population',       fmt: 'pct' },
  remitUsd:       { label: 'Remittances received',   sub: 'per year',            fmt: 'usd' },
  remitGdp:       { label: 'Remittances',            sub: 'share of GDP',        fmt: 'pct' },
  remitCost:      { label: 'Cost to send $200',      sub: 'average fee',         fmt: 'pct' },
  internet:       { label: 'Internet users',         sub: 'of population',       fmt: 'pct' },
  electricity:    { label: 'Electricity access',     sub: 'of population',       fmt: 'pct' }
};
const FACT_GROUPS = {
  farmers:   ['agShare', 'agJobs', 'agLand', 'cerealYield', 'undernourished'],
  investors: ['growth', 'inflation', 'fdi', 'exports', 'unemployment', 'extDebt'],
  // Inflation: how far the money sent home goes.
  diaspora:  ['remitUsd', 'remitGdp', 'remitCost', 'inflation', 'internet', 'electricity']
};

function countryFacts(countryId) {
  return window.ASJ_COUNTRY_FACTS?.countries?.[countryId] || null;
}

// Values a series cannot physically take. The World Bank publishes the odd recording
// error - Malawi's cost of sending $200 was -49.7% in the October 2026 pull - and one
// is better shown as not reported than as a number nobody can use.
const FACT_LIMITS = {
  remitCost: [0, 100], internet: [0, 100], electricity: [0, 100], undernourished: [0, 100],
  agJobs: [0, 100], agLand: [0, 100], agShare: [0, 100], unemployment: [0, 100], exports: [0, 400]
};

// A figure more than seven years old describes another economy: the World Bank's latest
// inflation figure for DR Congo is 2.9% for 2016, South Sudan's growth -10.8% for 2015.
// Those are shown as "last reported 2016", not as a number.
const FACT_MAX_AGE = 7;
// Growth, inflation and unemployment change from year to year: a 2022 inflation figure for
// Zimbabwe (105%) or Sudan said nothing about prices in 2026 (audit, 15 Dec 2026). Those three
// are shown only up to three years old.
const FACT_FAST = { growth: 3, inflation: 3, unemployment: 3 };
const factMaxAge = key => FACT_FAST[key] || FACT_MAX_AGE;

function rawCountryFact(countryId, key) {
  const fact = countryFacts(countryId)?.wb?.[key];
  if (!fact || !Number.isFinite(Number(fact.v)) || !Number(fact.y)) return null;
  const v = Number(fact.v);
  // The World Bank's 2025 file gives Sudan's foreign investment as $1,900: a slip, not a figure.
  if (key === 'fdi' && Math.abs(v) < 1e5) return null;
  const [lo, hi] = FACT_LIMITS[key] || [-Infinity, Infinity];
  return v < lo || v > hi ? null : { v, y: Number(fact.y) };
}

function countryFact(countryId, key) {
  const fact = rawCountryFact(countryId, key);
  return fact && fact.y >= new Date().getFullYear() - factMaxAge(key) ? fact : null;
}

// The year of a figure too old to show, or null.
function staleFactYear(countryId, key) {
  const fact = rawCountryFact(countryId, key);
  return fact && !countryFact(countryId, key) ? fact.y : null;
}

function formatFactValue(fmt, v) {
  if (!Number.isFinite(v)) return '';
  if (fmt === 'usd') {
    const a = Math.abs(v);
    const sign = v < 0 ? '-' : '';
    if (a >= 1e9) return sign + '$' + (a / 1e9).toFixed(a >= 1e10 ? 0 : 1) + 'B';
    if (a >= 1e6) return sign + '$' + (a / 1e6).toFixed(a >= 1e8 ? 0 : 1) + 'M';
    return sign + '$' + Math.round(a).toLocaleString('en-US');
  }
  if (fmt === 'kg') return Math.round(v).toLocaleString('en-US') + ' kg';
  const pct = (Math.abs(v) >= 10 ? Math.round(v) : Math.round(v * 10) / 10) + '%';
  return fmt === 'signedPct' && v > 0 ? '+' + pct : pct;
}

// The middle of every country that reports a figure, so a reader can tell whether 12%
// inflation is high: "Africa median 5%". Dollar totals (FDI, remittances) are left out -
// they scale with the size of the economy and a median of them says nothing.
const FACT_MEDIANS = {};
function africaMedian(key) {
  if (FACT_MEDIANS[key] !== undefined) return FACT_MEDIANS[key];
  if (!window.ASJ_COUNTRY_FACTS || FACT_DEFS[key]?.fmt === 'usd') return null;
  const vals = Object.keys(COUNTRY_INFO).map(id => countryFact(id, key)?.v).filter(Number.isFinite).sort((a, b) => a - b);
  const mid = vals.length / 2;
  FACT_MEDIANS[key] = vals.length >= 10 ? (vals.length % 2 ? vals[Math.floor(mid)] : (vals[mid - 1] + vals[mid]) / 2) : null;
  return FACT_MEDIANS[key];
}

function factCellHtml(countryId, key) {
  const def = FACT_DEFS[key];
  const fact = countryFact(countryId, key);
  const old = staleFactYear(countryId, key);
  const median = fact ? africaMedian(key) : null;
  return '<div class="cv-fact' + (fact ? '' : ' is-missing') + '">' +
    '<div class="cv-fact-key">' + escapeHtml(def.label) + '</div>' +
    '<div class="cv-fact-val">' + (fact ? escapeHtml(formatFactValue(def.fmt, fact.v)) : (old ? 'No recent figure' : 'Not reported')) + '</div>' +
    '<div class="cv-fact-sub">' + escapeHtml(def.sub) + (fact ? ' · ' + fact.y : (old ? ' · last reported ' + old : '')) + '</div>' +
    (median !== null ? '<div class="cv-fact-sub">Africa median ' + escapeHtml(formatFactValue(def.fmt, median)) + '</div>' : '') +
  '</div>';
}

function factGridHtml(countryId, group) {
  if (!window.ASJ_COUNTRY_FACTS) return '<div class="cv-empty">Country figures are still loading.</div>';
  if (countryId === 'eh') {
    // Not a World Bank member, so there are no WDI series. Morocco's figures are not
    // substituted: that would answer a sovereignty question by spreadsheet.
    return '<div class="cv-empty">The World Bank does not publish figures for Western Sahara.</div>' + factCheckLinksHtml(countryId);
  }
  // Two or more tiles that say "Not reported" become one line naming them (28 Dec 2026): seven
  // countries report no remittances at all, and said so in three tiles. The share of GDP goes
  // without saying once the sum itself is missing.
  const has = key => !!countryFact(countryId, key);
  const none = FACT_GROUPS[group].filter(key => !has(key));
  const listed = none.length < 2 ? [] : none.filter(key => key !== 'remitGdp' || has('remitUsd'));
  return '<div class="cv-facts">' + FACT_GROUPS[group].filter(key => has(key) || !listed.length).map(key => factCellHtml(countryId, key)).join('') + '</div>' +
    (listed.length
      ? '<div class="cv-ag-line cv-fact-none"><span class="cv-ag-line-key">No recent figure</span><span class="cv-ag-line-val">' +
          listed.map(key => { const old = staleFactYear(countryId, key); return '<span>' + escapeHtml(FACT_DEFS[key].label) + '</span>' + (old ? '&nbsp;<small>last reported ' + old + '</small>' : ''); }).join('&nbsp;· ') + '</span></div>'
      : '') +
    '<div class="cv-fact-source">World Bank, World Development Indicators · latest year reported, none older than ' + (new Date().getFullYear() - FACT_MAX_AGE) + ' (growth, inflation and unemployment: ' + (new Date().getFullYear() - 3) + ')' +
      ' · median of the African countries that report it</div>' + factCheckLinksHtml(countryId);
}

// Under every country's figures: how they are checked, and a way to say one is wrong.
// Reader reports are how errors no source catches get found.
function factCheckLinksHtml(countryId) {
  const name = COUNTRY_INFO[countryId]?.name || countryId.toUpperCase();
  return '<div class="cv-fact-source"><a href="/methods/">How we check these figures</a> · ' +
    '<a href="mailto:hello@africanstreetjournal.com?subject=' + encodeURIComponent('Data correction: ' + name) + '">Report an error</a></div>';
}

// Ports and airports from the facts file, the capital's airport first.
// 30 km of tolerance: outlines are simplified, so real coastal ports sit a few km
// "offshore", and small islands (Corisco, Equatorial Guinea) are not in the outline.
// Ports, airports, cities and food prices come in a file of their own, one per country. On
// a weak connection the page is drawn before it: that is "not loaded yet", never "none"
// (Tanzania showed 0 seaports, 24 Dec 2026).
const NOT_YET = 'Not loaded yet';
function factsIn(countryId) { return Array.isArray(countryFacts(countryId)?.ports); }

function countryPorts(countryId) {
  // "Al Iskandariyh (Alexandria)": the name in brackets is the one readers know.
  return (countryFacts(countryId)?.ports || []).filter(p => p && p.name && insideCountry(countryId, p.lon, p.lat, 30))
    .map(p => { const known = /\(([^)]+)\)\s*$/.exec(p.name); return known ? { ...p, name:known[1] } : p; });
}

// In the build's order: each country's main international gateways first, then size.
function countryAirports(countryId) {
  return (countryFacts(countryId)?.airports || []).filter(a => a && a.name && insideCountry(countryId, a.lon, a.lat, 30));
}

// The largest cities by population. Each figure is the median of Natural Earth,
// GeoNames and Wikidata (scripts/build-city-populations.ps1): any one of them alone was
// badly wrong somewhere - Natural Earth had Juba at 112,000 and Benoni at 2.99 million,
// GeoNames gave Kakamega its county's 1.87 million. Natural Earth alone only if the
// facts file has no cities.
function largestCities(countryId, limit = 6) {
  const byPop = list => list.filter(c => c && c.name && Number(c.pop) > 0).sort((a, b) => b.pop - a.pop);
  const checked = byPop((countryFacts(countryId)?.cities || []).slice());
  const capital = normalizeName(COUNTRY_INFO[countryId]?.capital || '');
  const named = c => normalizeName(c.name) === capital || normalizeName(c.name) + 'city' === capital;
  // The capital is the one the country file names. The sources also flag Cotonou,
  // Bujumbura, Abidjan and Cape Town, so their own flag counts only when none matches.
  const list = (checked.length ? checked : byPop(atlasPlaces(countryId))).map(c =>
    capital && checked.some(named) ? { ...c, capital: named(c) } : c);
  const top = list.slice(0, limit);
  // The capital is always listed. Natural Earth's figure for Juba (112,000) put South
  // Sudan's capital and largest city below Yei, Malakal and Wau and off the list.
  const isCapital = c => c.capital || named(c);
  if (capital && !top.some(isCapital)) {
    const cap = list.find(isCapital);
    if (cap) top.splice(Math.max(0, top.length - (top.length >= limit ? 1 : 0)), top.length >= limit ? 1 : 0, cap);
  }
  return top;
}

function renderInvestorKpis(countryId, info) {
  const inv = investorForCountry(countryId, info);
  // The fourth cell was "Risk / access: Medium · Open", a desk label with no source.
  const hasGrowth = Number.isFinite(inv.gdp_growth);
  setKpiCells([
    { key: 'GDP', value: inv.gdp || '—', sub: gdpSubLabel(inv), green: !!inv.gdp, explain: 'Gross domestic product in current US dollars.' },
    { key: 'GDP growth', value: hasGrowth ? (inv.gdp_growth > 0 ? '+' : '') + inv.gdp_growth + '%' : '—', sub: hasGrowth ? growthSubLabel(inv) : 'Not published', green: inv.gdp_growth >= 4, explain: 'Annual real GDP growth.' },
    kpiFact(countryId, 'fdi', '', 'Foreign direct investment in a year: money coming in, less money taken out, World Bank.'),
    kpiFact(countryId, 'inflation', 'Inflation', 'Annual change in consumer prices, World Bank.')
  ]);
}

function gdpSubLabel(inv) {
  return !inv.gdp ? 'Not published' : inv.gdpYear ? 'World Bank ' + inv.gdpYear : 'Current US dollars';
}

function growthSubLabel(inv) {
  return inv.growthYear ? 'World Bank ' + inv.growthYear : 'Year on year';
}

function formatPerResident(value) {
  if (!Number.isFinite(value) || value <= 0) return '—';
  if (value >= 1000) return '$' + (value / 1000).toFixed(value >= 10000 ? 0 : 1) + 'k';
  return '$' + Math.round(value).toLocaleString('en-US');
}

function formatPct(value) {
  if (!Number.isFinite(value)) return '—';
  const abs = Math.abs(value);
  const places = abs >= 10 ? 0 : 1;
  return (value > 0 ? '+' : value < 0 ? '-' : '') + abs.toFixed(places) + '%';
}

function signedBillions(value) {
  if (!Number.isFinite(value)) return '—';
  return (value > 0 ? '+' : value < 0 ? '-' : '') + formatBillions(Math.abs(value));
}

function economySeriesSummary(inv) {
  const supplied = Array.isArray(inv.gdpSeries)
    ? inv.gdpSeries
        .filter(point => Number.isFinite(point?.year) && Number.isFinite(point?.value))
        .slice()
        .sort((a, b) => a.year - b.year)
    : [];
  // Published points only. The fallback was a sine-wave line drawn back ten years from
  // one figure, shown as "GDP history".
  const series = supplied;
  const first = series[0] || { value: 0 };
  const latest = series[series.length - 1] || first;
  const hasTrend = series.length >= 2 && latest.year > first.year;
  const delta = hasTrend ? latest.value - first.value : NaN;
  const change = hasTrend && first.value ? (delta / first.value) * 100 : NaN;
  const years = hasTrend ? latest.year - first.year : 0;
  const cagr = hasTrend && first.value && latest.value
    ? (Math.pow(latest.value / first.value, 1 / years) - 1) * 100
    : NaN;
  return {
    series, first, latest, delta, change, cagr, hasTrend,
    observationCount:series.length,
    reportingGap:latest.year ? Math.max(0, 2024 - latest.year) : 0
  };
}

function investorEstimate(countryId, info = COUNTRY_INFO[countryId]) {
  const region = (info?.region || '').toLowerCase();
  const popM = Math.max(0.4, (info?.pop || 8000000) / 1000000);
  const growthPct = Number(((info?.gr || 0.018) * 100).toFixed(1));
  const gdpPerCapita = region.includes('north') ? 3900 : region.includes('southern') ? 5200 : region.includes('east') ? 2400 : region.includes('west') ? 2600 : 2100;
  const gdpB = Math.max(1.2, popM * gdpPerCapita / 1000);
  const risk = gdpB > 40 && growthPct >= 2 ? 'med' : gdpB > 12 || growthPct >= 2.5 ? 'med' : 'high';
  return {
    gdp: formatBillions(gdpB),
    gdp_growth: growthPct,
    currency: COUNTRY_CURRENCY[countryId] || '',
    sectors: inferredSectors(countryId, region),
    risk,
    access: gdpB > 8 ? 'Open' : 'Selective',
    gdpSeries: null,
    estimated: true
  };
}

function investorForCountry(countryId, info = COUNTRY_INFO[countryId]) {
  const cachedSeries = GDP_SERIES_CACHE[countryId];
  const worldBank = WORLD_BANK_ECONOMY[countryId];
  const listed = INVESTOR_INFO[countryId];
  const base = listed || investorEstimate(countryId, info);
  const merged = { ...base };
  if (worldBank) {
    const wbSeries = Array.isArray(worldBank.gdpSeries) && worldBank.gdpSeries.length ? worldBank.gdpSeries : null;
    merged.gdp = Number.isFinite(worldBank.gdp) ? formatBillions(worldBank.gdp) : base.gdp;
    merged.gdp_growth = Number.isFinite(worldBank.gdp_growth) ? worldBank.gdp_growth : base.gdp_growth;
    merged.gdpYear = worldBank.gdpYear || base.gdpYear;
    merged.growthYear = worldBank.growthYear || base.growthYear;
    merged.gdpSeries = (wbSeries?.length >= 2 ? wbSeries : null) || cachedSeries || base.gdpSeries || wbSeries;
    merged.estimated = false;
    merged.source = 'World Bank';
  } else {
    merged.gdpSeries = cachedSeries || base.gdpSeries;
    merged.estimated = base.estimated !== false;
    merged.source = '';
  }
  // investorEstimate is a regional per-person average, kept for the currency and sector
  // words only. Its GDP and growth were shown as figures (Eritrea's "growth" was its
  // population growth); with no published number the cell now says so.
  if (!listed) {
    if (!worldBank || !Number.isFinite(worldBank.gdp)) merged.gdp = '';
    if (!worldBank || !Number.isFinite(worldBank.gdp_growth)) merged.gdp_growth = NaN;
  }
  return merged;
}

function inferredSectors(countryId, region) {
  if (['mu','sc','cv','km','st'].includes(countryId)) return ['Tourism', 'Ports', 'Fisheries', 'Services'];
  if (region.includes('north')) return ['Energy', 'Logistics', 'Tourism', 'Agriculture'];
  if (region.includes('southern')) return ['Mining', 'Agriculture', 'Power', 'Logistics'];
  if (region.includes('west')) return ['Agriculture', 'Mining', 'Ports', 'Telecoms'];
  if (region.includes('east')) return ['Agriculture', 'Tourism', 'Logistics', 'Energy'];
  return ['Agriculture', 'Services', 'Logistics', 'Energy'];
}

function escapeHtml(s) {
  return String(s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}

// Links from the AI pipeline (web-searched sources) are external input: allow only http(s),
// so a hostile `javascript:` URL in scraped content can never become a live link.
function safeUrl(u) {
  u = String(u || '').trim();
  return /^https?:\/\//i.test(u) ? u : '#';
}

async function copyPlainText(text) {
  if (!text) return false;
  try {
    if (navigator.clipboard && window.isSecureContext) {
      await navigator.clipboard.writeText(text);
      return true;
    }
  } catch {}
  const textarea = document.createElement('textarea');
  textarea.value = text;
  textarea.setAttribute('readonly', '');
  textarea.style.position = 'fixed';
  textarea.style.left = '-9999px';
  document.body.appendChild(textarea);
  textarea.select();
  let ok = false;
  try { ok = document.execCommand('copy'); } catch {}
  textarea.remove();
  return ok;
}

function pulseButtonLabel(button, label) {
  if (!button) return;
  // A second tap inside the 1.4 s used to take "Copied" for the button's own name and keep it.
  if (button.dataset.label === undefined) button.dataset.label = button.textContent;
  clearTimeout(button.pulseTimer);
  button.textContent = label;
  button.pulseTimer = window.setTimeout(() => {
    button.textContent = button.dataset.label;
    delete button.dataset.label;
  }, 1400);
}

function uniqueSourceCount(briefs) {
  const sources = new Set();
  (briefs || []).forEach(brief => {
    (brief.sources || []).forEach(source => {
      // By outlet, not by link: the first load carries names before links, so counting links
      // said "8 sources" and then "13" for the same six stories.
      const name = String(source?.name || source?.url || '').trim().toLowerCase();
      if (name) sources.add(name);
    });
  });
  return sources.size;
}

function countryBriefText(countryId) {
  const info = COUNTRY_INFO[countryId] || {};
  const briefs = (AI_BRIEFS[countryId] || []).filter(b => b && b.headline);
  // Copies what the country page shows: the desk's order, no lens.
  const rankedBriefs = rankStoryEntries(briefs, 'general');
  const date = String(AI_BRIEFS_DATES[countryId] || AI_BRIEFS_AT || latestBriefDate() || new Date().toISOString()).slice(0, 10);
  const lines = ['The African Street Journal', (info.name || 'Country') + ' - ' + date, ''];
  if (!briefs.length) {
    lines.push('No stories from this country in today\'s edition.');
    return lines.join('\n');
  }
  rankedBriefs.slice(0, 6).forEach((entry, index) => {
    const brief = entry.story;
    const sources = (brief.sources || []).map(source => source.name || source.url).filter(Boolean).join(', ');
    lines.push((index + 1) + '. ' + brief.headline);
    lines.push('   ' + (brief.body || ''));
    const why = storyLensData(brief, 'general').why;
    if (why) lines.push('   Why it matters: ' + why);
    if (sources) lines.push('   Sources: ' + sources);
    lines.push('');
  });
  return lines.join('\n').trim();
}

/* The weather is the capital's until a reader picks a town of their own under Signals >
   Farmers > Weather (27 Dec 2026). The pick stays on their device, one for each country. */
const TOWN_PICKS = (() => { try { return JSON.parse(localStorage.getItem('asj:towns')) || {}; } catch { return {}; } })();
const placeKey = place => place.lat + ',' + place.lon;
function pickTown(countryId, key) {
  const capital = countryFocusPoint(countryId, COUNTRY_INFO[countryId], true);
  if (capital && placeKey(capital) === key) delete TOWN_PICKS[countryId]; else TOWN_PICKS[countryId] = key;
  try { localStorage.setItem('asj:towns', JSON.stringify(TOWN_PICKS)); } catch {}
  loadCountryUtility(countryId, COUNTRY_INFO[countryId]);
}
function countryFocusPoint(countryId, info, capitalOnly) {
  const own = !capitalOnly && TOWN_PICKS[countryId] && atlasPlaces(countryId).find(place => placeKey(place) === TOWN_PICKS[countryId]);
  if (own) return own;
  const gis = COUNTRY_GIS[countryId] || { places: [] };
  const capitalName = normalizeName(info.capital);
  const seat = gis.places.find(place => normalizeName(place.name) === capitalName);
  return (seat && { ...seat, name: info.capital }) ||
    gis.places.find(place => place.capital) ||
    gis.places[0] || null;
}

// Accents folded first: without it "Lomé" was "lom" and never matched "Lome".
function normalizeName(value) {
  return String(value || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase().replace(/[^a-z]/g, '');
}

function weatherCodeLabel(code) {
  const n = Number(code);
  if (n === 0) return 'Clear';
  if (n <= 3) return 'Cloudy';
  if (n <= 48) return 'Fog';
  if (n <= 57) return 'Drizzle';
  if (n <= 67) return 'Rain';
  if (n <= 77) return 'Snow';
  if (n <= 82) return 'Showers';
  if (n <= 99) return 'Storms';
  return 'Weather';
}

// Now and the next seven days in one request, kept for ten minutes.
const WEATHER_SEEN = new Map();
function weatherAt(point) {
  const key = placeKey(point), hit = WEATHER_SEEN.get(key);
  if (hit && Date.now() - hit.at < 600000) return hit.data;
  const data = fetch('https://api.open-meteo.com/v1/forecast?latitude=' + encodeURIComponent(point.lat) +
    '&longitude=' + encodeURIComponent(point.lon) +
    '&current=temperature_2m,weather_code,wind_speed_10m&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_sum,cloud_cover_mean,sunrise,sunset&timezone=auto&forecast_days=7')
    .then(res => { if (!res.ok) throw new Error('unavailable'); return res.json(); });
  WEATHER_SEEN.set(key, { at: Date.now(), data });
  data.catch(() => WEATHER_SEEN.delete(key));
  return data;
}
let forecast = null;
// The day's code is its worst hour: a hot dry day with mist at dawn is "Fog". A day without
// rain goes by its clouds instead.
const daySky = d => pageWord(d.mm < 1 && d.code < 95 && Number.isFinite(d.cloud) ? (d.cloud < 50 ? 'Clear' : 'Cloudy') : weatherCodeLabel(d.code));
// From our own words: browsers have no weekday names in Hausa, Somali or Zulu.
const forecastDay = day => pageWord(new Date(day + 'T12:00:00Z').toLocaleDateString('en-GB', { weekday: 'long', timeZone: 'UTC' }));
// "2026-12-28T06:28", in the place's own time, as 6:28. Empty when the service has none.
const sunClock = at => (/T0?(\d+:\d\d)/.exec(at || '') || [])[1] || '';
function sunLine(rise, set) {
  return sunClock(rise) && sunClock(set) ? '<span>Sunrise</span> <b>' + sunClock(rise) + '</b> <i aria-hidden="true">·</i> <span>Sunset</span> <b>' + sunClock(set) + '</b>' : '';
}
const rainMm = mm => (mm > 0 && mm < 1 ? '<1' : String(Math.round(mm))) + ' mm';
function rainGlanceItem(countryId) {
  const key = 'Rain, next 7 days', f = forecast?.id === countryId ? forecast : null;
  if (!f) return { key, value: '…', sub: '\u00a0' };
  if (!f.days) return { key, value: '—', sub: 'No forecast right now' };
  const total = f.days.reduce((sum, d) => sum + d.mm, 0), wettest = f.days.reduce((a, b) => (b.mm > a.mm ? b : a));
  const when = total < 1 ? pageWord('No rain expected') : wettest === f.days[0] ? pageWord('Most today') : pageWord('Most on {s}').replace('{s}', forecastDay(wettest.day));
  return { key, value: Math.round(total < 1 ? 0 : total) + ' mm', sub: when + ' · ' + pageWord(f.name) };
}
function renderForecast(countryId) {
  const el = document.getElementById('cv-days');
  if (!el) return;
  const f = forecast?.id === countryId ? forecast : null, here = countryFocusPoint(countryId, COUNTRY_INFO[countryId]);
  const towns = here ? atlasPlaces(countryId).slice().sort((a, b) => (b.capital ? 1 : 0) - (a.capital ? 1 : 0) || pageWord(a.name).localeCompare(pageWord(b.name), LANG ? LANG.code : 'en')) : [];
  const most = Math.max(20, ...(f?.days || []).map(d => d.mm));
  el.innerHTML = '<div class="cv-days-top">' + (towns.length > 1 ? '<label class="cv-days-town"><span>Town</span><select>' + towns.map(t => '<option value="' + placeKey(t) + '"' + (placeKey(t) === placeKey(here) ? ' selected' : '') + '>' + escapeHtml(pageWord(t.name)) + '</option>').join('') + '</select></label>' : '') +
    '<p class="cv-days-sun">' + (sunLine(f?.days?.[0].rise, f?.days?.[0].set) || '&nbsp;') + '</p></div>' +
    (f && !f.days ? '<div class="cv-heat-empty">No forecast right now. Try again in a while.</div>'
      : '<ol class="cv-day-list">' + (f?.days || Array(7).fill(null)).map((d, i) => !d ? '<li><b>&nbsp;</b></li>' :
        '<li><b>' + escapeHtml(i ? forecastDay(d.day) : pageWord('Today')) + '</b><span>' + escapeHtml(daySky(d)) + '</span>' +
        '<span class="cv-day-temp">' + Math.round(d.hi) + '° <small>' + Math.round(d.lo) + '°</small></span>' +
        '<span class="cv-day-rain"><i aria-hidden="true"><u style="width:' + Math.round(d.mm / most * 100) + '%"></u></i><span>' + rainMm(d.mm) + '</span></span></li>').join('') + '</ol>') +
    '<p class="cv-days-note">High and low in °C, and rain. The first three days are the surest.</p>';
}
document.addEventListener('change', event => {
  const pick = event.target.closest?.('.cv-days-town select');
  if (pick && activeCountryMap) pickTown(activeCountryMap.countryId, pick.value);
});

async function loadCountryUtility(countryId, info) {
  if (countryUtilityTimer) { clearInterval(countryUtilityTimer); countryUtilityTimer = null; }
  // The country's map data brings the capital's position, and draws this page again when it
  // lands. Until 27 Dec 2026 the wait was filled with 0 N 20 E, so every country opened on the
  // weather of a forest in Congo under its own capital's name.
  const point = countryFocusPoint(countryId, info);
  if (!point) return;

  const setWeatherCell = (value, sub) => {
    if (document.body.dataset.audience !== 'farmers') return;
    if (!activeCountryMap || activeCountryMap.countryId !== countryId) return;
    document.getElementById('cv-pop-key').textContent = 'Weather · Live';
    const el = document.getElementById('cv-pop');
    el.textContent = value;
    el.className = 'cv-alm-val';
    document.getElementById('cv-pop-sub').textContent = sub;
  };
  // The same reading for Quick facts on a computer, which keeps a line for it meanwhile.
  const tellRail = (value, sub) => {
    if (!activeCountryMap || activeCountryMap.countryId !== countryId) return;
    window.__asjWeather = { id: countryId, value, sub };
    document.dispatchEvent(new Event('weather-ready'));
  };

  const tellForecast = days => {
    if (!activeCountryMap || activeCountryMap.countryId !== countryId) return;
    forecast = { id: countryId, name: point.name, days: days?.length ? days : null };
    renderForecast(countryId);
    if ((audienceSelect?.value || 'farmers') === 'farmers') renderGlance(countryId);
  };

  try {
    const data = await weatherAt(point);
    if (!activeCountryMap || activeCountryMap.countryId !== countryId || placeKey(countryFocusPoint(countryId, info) || point) !== placeKey(point)) return;
    const d = data.daily || {};
    tellForecast((d.time || []).map((day, i) => ({ day, code: d.weather_code?.[i], hi: d.temperature_2m_max?.[i], lo: d.temperature_2m_min?.[i], mm: Number(d.precipitation_sum?.[i]) || 0, cloud: d.cloud_cover_mean?.[i], rise: d.sunrise?.[i], set: d.sunset?.[i] })).filter(x => Number.isFinite(x.hi) && Number.isFinite(x.lo)));
    const c = data.current || {};
    const label = weatherCodeLabel(c.weather_code);
    const temp = c.temperature_2m != null ? Math.round(c.temperature_2m) + '°C / ' + Math.round(c.temperature_2m * 9/5 + 32) + '°F' : '—';
    const wind = c.wind_speed_10m != null ? Math.round(c.wind_speed_10m) + ' km/h' : '';
    const place = point.name + (wind ? ' · ' + wind + ' wind' : '');
    const update = () => setWeatherCell(label + ' · ' + temp, place);
    update();
    tellRail(label + ' · ' + temp, place);
    countryUtilityTimer = setInterval(update, 60000);
  } catch {
    tellForecast(null);
    setWeatherCell('Offline', point.name + ' station unreachable');
    tellRail('Offline', point.name + ' station unreachable');
  }
}

function aiStoriesForCountry(countryId) {
  const info = COUNTRY_INFO[countryId];
  const gis = COUNTRY_GIS[countryId] || { places: [] };
  const capital = (gis.places || []).find(p => /capital/i.test(p.rank || '') || normalizeName(p.name) === normalizeName(info?.capital)) || (gis.places || [])[0];
  const items = (AI_BRIEFS[countryId] || []).filter(item => item && item.headline);
  const generatedDate = AI_BRIEFS_AT ? String(AI_BRIEFS_AT).slice(0, 10) : '';
  return items.map((item, index) => {
    const src = (Array.isArray(item.sources) && item.sources[0]) || {};
    return {
    title: item.headline,
    summary: item.dek || item.body || '',
    source: src.name || '',
    url: src.url || '',
    type: item.topic || 'News',
    place: info?.capital || (capital && capital.name) || '',
    lon: capital ? capital.lon : (info?.lon ?? 20),
    lat: capital ? capital.lat : (info?.lat ?? 0),
    // The story's own date. "popularity" and "impact" scores made up from its position
    // and a date of "index days ago" stood in here; nothing read the scores.
    date: item.published || generatedDate,
    live: true
    };
  });
}

function storyFeedForCountry(countryId) {
  // Live stories only — real, attributed news. No templated/synthetic filler.
  return aiStoriesForCountry(countryId)
    .filter((story, index, all) => all.findIndex(other => other.title === story.title) === index)
    .slice(0, 14);
}

// Is a point inside the country's own outline (within toleranceKm of its edge)?
// Every Atlas point is checked, because the sources were not: a landmark list put
// Kilimanjaro in Kenya, the place file put Mandera (Kenya) in Somalia and Laayoune in
// Morocco, and the port index files Mayotte's Dzaoudzi under Comoros. Returns true when
// the outline is not loaded yet, so nothing disappears for want of a shape.
const OUTLINE_TESTERS = new Map();
const OUTLINE_SCALE = 1000;
let outlineTestCtx = null;
function countryOutlineTester(countryId) {
  if (OUTLINE_TESTERS.has(countryId)) return OUTLINE_TESTERS.get(countryId);
  const d = window.UNITED_AFRICA_DATA?.countryDetail?.[countryId]?.d;
  if (!d || typeof Path2D === 'undefined') return null;
  outlineTestCtx = outlineTestCtx || document.createElement('canvas').getContext('2d');
  const S = OUTLINE_SCALE;
  const path = new Path2D();
  path.addPath(new Path2D(d), new DOMMatrix([S, 0, 0, S, 200 * S, 100 * S]));
  const nums = d.match(/-?\d+(?:\.\d+)?/g).map(Number);
  const vertices = [];
  for (let i = 0; i + 1 < nums.length; i += 2) vertices.push([nums[i], -nums[i + 1]]);
  const tester = { path, vertices };
  OUTLINE_TESTERS.set(countryId, tester);
  return tester;
}

function insideCountry(countryId, lon, lat, toleranceKm = 0) {
  if (!Number.isFinite(lon) || !Number.isFinite(lat)) return false;
  const tester = countryOutlineTester(countryId);
  if (!tester) return true;
  const S = OUTLINE_SCALE;
  if (outlineTestCtx.isPointInPath(tester.path, lon * S + 200 * S, -lat * S + 100 * S)) return true;
  if (!toleranceKm) return false;
  const kx = 111.32 * Math.cos(lat * Math.PI / 180);
  return tester.vertices.some(([x, y]) => Math.hypot((x - lon) * kx, (y - lat) * 111.32) <= toleranceKm);
}

// This country's point for each landmark it has. Water gets 15 km of tolerance: many
// outlines cut lakes out, so a point on Lake Malawi is in no country's land shape.
function atlasFeaturePoints(countryId) {
  const out = [];
  for (const item of LANDMARK_POINTS) {
    const at = item.at?.[countryId];
    if (!at) continue;
    const [lon, lat] = at;
    if (insideCountry(countryId, lon, lat, item.kind === 'water' ? 15 : 0)) out.push({ name: item.name, kind: item.kind, lon, lat });
  }
  return out;
}

// What the map marks: the significant ports and airports, not all of them. A port of
// "Very Small" harbour size and a medium regional airport are listed in Signals, but on
// a phone-sized map they crowd out the gateways. Labels are short ("Mombasa port",
// "JKIA (NBO)"-style IATA), since the city name is usually already on the map.
function atlasInfraForCountry(countryId) {
  const ports = countryPorts(countryId);
  const majorPorts = ports.filter(p => p.size && p.size !== 'Very Small');
  const portPick = (majorPorts.length ? majorPorts : ports).slice(0, 4);
  const airports = countryAirports(countryId);
  const largeAirports = airports.filter(a => a.gateway || a.type === 'Large');
  const airportPick = (largeAirports.length ? largeAirports : airports).slice(0, 4);
  return [
    ...portPick.map((p, i) => ({ kind: 'port', label: p.name + ' port', lon: p.lon, lat: p.lat, priority: i === 0 })),
    ...airportPick.map(a => ({ kind: 'airport', label: a.iata ? a.name.replace(/ International Airport$| Airport$/, '') + ' (' + a.iata + ')' : a.name, lon: a.lon, lat: a.lat, priority: !!a.gateway, short: a.iata || '' }))
  ];
}

// Natural Earth places, minus any that fall in a neighbour. The capital is the one the
// country file names: Natural Earth flags the old or biggest city (Bujumbura, Cotonou,
// Dar es Salaam), all three of South Africa's, and none for Juba or Laayoune.
// Natural Earth's spellings are old or its own: Ruhengeri (Musanze since 2006), Loubomo
// (Dolisie since 1991), Nazret, Banghazi, Bur Said. The checked list of cities behind
// Signals has the name in use, so the map says Adama and Port Said as the stories do.
// aka keeps the other spelling, for stories and searches that use it.
function currentTownName(countryId, place) {
  const near = (countryFacts(countryId)?.cities || []).find(c => Math.abs(c.lon - place.lon) < 0.02 && Math.abs(c.lat - place.lat) < 0.02);
  const id = normalizeName(place.name), now = near && normalizeName(near.name);
  if (!now || now === id || now === id + 'city' || id === 'gedaref') return place;
  // A language that knows only the old spelling keeps it, and Somali has its own.
  if (LANG && (LANG.code === countryId || (window.ASJ_MAP_NAME && window.ASJ_MAP_NAME(near.name) === near.name && window.ASJ_MAP_NAME(place.name) !== place.name))) return place;
  return { ...place, name: near.name, aka: place.name };
}
function atlasPlaces(countryId) {
  const capital = normalizeName(COUNTRY_INFO[countryId]?.capital);
  const isCapital = place => { const key = normalizeName(place.name); return key === capital || key + 'city' === capital; };
  const places = (COUNTRY_GIS[countryId]?.places || []).filter(place => insideCountry(countryId, place.lon, place.lat, 5)).map(place => currentTownName(countryId, place));
  if (!capital || !places.some(isCapital)) return places;
  // The capital is spelled as in the heading: "N'Djamena", "Yaoundé".
  const spelled = place => normalizeName(place.name) === capital ? COUNTRY_INFO[countryId].capital : place.name;
  return places.map(place => isCapital(place) ? { ...place, name: spelled(place), capital: true } : place.capital ? { ...place, capital: false } : place);
}

// The towns the Atlas adds when zoomed in (data/country-towns.json: Natural Earth's other
// populated places and GeoNames' towns of 15,000+, by scripts/build-atlas-towns.ps1),
// minus any in a neighbour. Separate from the places, which everything else reads.
const ATLAS_TOWNS = new Map();
function atlasTowns(countryId) {
  if (!ATLAS_TOWNS.has(countryId)) {
    const towns = COUNTRY_GIS[countryId]?.towns?.places;
    if (!towns) return [];
    ATLAS_TOWNS.set(countryId, towns.filter(town => insideCountry(countryId, town.lon, town.lat, 5)));
  }
  return ATLAS_TOWNS.get(countryId);
}

function detailPoint(lon, lat) {
  return [lon, -lat];
}

function syncMobileAtlasStage(countryId, mapPath, isFullscreen) {
  const stage = countryMapCanvas?.closest('.cv-map-stage');
  if (!stage) return;
  if (isFullscreen || !mapPath?.bbox) {
    stage.style.removeProperty('--atlas-mobile-height');
    return;
  }
  // On a phone the Atlas is one page: the name, the tabs, the map and its legend, with
  // nothing to scroll to (owner, 24 Dec 2026). The map takes what the rest leaves of the
  // screen, measured as if the country file above were folded. A very small screen keeps a
  // map that can be read, and scrolls a little.
  const page = document.getElementById('country-view'), body = stage.closest('.cv-body');
  const file = document.getElementById('cv-file-content');
  if (!page || !body) return;
  const box = stage.getBoundingClientRect();
  const opened = file ? file.getBoundingClientRect().height : 0;
  const above = box.top - page.getBoundingClientRect().top + page.scrollTop - opened;
  const below = body.getBoundingClientRect().bottom - box.bottom;
  if (!mobileDossierMedia.matches) {
    // A computer: the whole map and its legend under the country's name. A low window (a
    // laptop at 150%) keeps a map of a good size, and showPanelStart brings it up under the bar.
    const legend = Math.ceil((stage.parentElement.getBoundingClientRect().bottom - box.bottom) + 14);
    const bars = (document.querySelector('.cv-header')?.offsetHeight || 0) + (document.getElementById('cv-dots')?.offsetHeight || 0);
    const under = window.innerHeight - above - legend >= 400 ? above : bars;
    stage.style.setProperty('--atlas-mobile-height', 'clamp(300px, calc(100svh - ' + Math.ceil(under + legend) + 'px), ' + Math.round(box.width * 0.75) + 'px)');
    return;
  }
  const tallest = Math.round((box.width || window.innerWidth - 24) * 1.35);
  stage.style.setProperty('--atlas-mobile-height', 'clamp(200px, calc(100svh - ' + Math.ceil(above + below) + 'px), ' + tallest + 'px)');
}

function drawCountryMap(countryId, countryPath) {
  if (!countryMapCanvas || !countryMapCtx) return;
  const isFs = document.getElementById('cv-map-portal').classList.contains('active');
  // Nothing to see: the Atlas panel is hidden because the reader is on News or Signals.
  // Every country open used to draw it anyway - relief, contours and labels, about 0.6 s
  // of a slow phone's CPU - onto a canvas with no size (it fell back to 720x560), and
  // then draw it again when the panel opened. Opening the panel (setPanel ->
  // updateSlidePos -> repaintAtlas) draws it at its real size.
  if (!isFs && countryMapCanvas.getClientRects().length === 0) return;
  const detail = COUNTRY_DETAIL[countryId];
  const mapPath = detail
    ? { shape: new Path2D(detail.d), bbox: detail.bbox }
    : countryPath;
  if (!mapPath) return;
  updateAtlasLegend(countryId);
  syncMobileAtlasStage(countryId, mapPath, isFs);
  if (holdAtlasForRelief(countryId)) return;
  const rect = countryMapCanvas.getBoundingClientRect();
  const baseDpr = Math.min(2, window.devicePixelRatio || 1);
  // The embedded map is physically small, so the same DPR puts far fewer device pixels on the
  // country than fullscreen does. Supersample it (render above display resolution, let the
  // browser downscale) so labels and contour lines are as crisp as the fullscreen view.
  const mapDpr = isFs ? baseDpr : Math.min(3, baseDpr * 2);
  // Keep the backing bitmap and its CSS box at the same aspect ratio. Independent minimum
  // dimensions made the tall mobile Atlas squeeze a desktop-shaped bitmap horizontally.
  // mapDpr already supplies the extra pixels needed for crisp embedded-map rendering.
  const width = Math.max(1, Math.min(2600, Math.round(rect.width || 720)));
  const height = Math.max(1, Math.min(1600, Math.round(rect.height || 560)));
  const view = atlasViewFor(countryId);
  // One Next drew the map five times - the open, two layout-settle passes, the relief
  // preview, the full relief - about 70 ms each at 3x on a phone. A draw whose inputs are
  // all unchanged is skipped (before the canvas is resized, which would clear it).
  const signature = [countryId, !!detail, isFs, width, height, mapDpr, mobileDossierMedia.matches, mapLight(),
    view.k, view.ux, view.uy, JSON.stringify(mapLayers), !!window.ASJ_SAVE_DATA, !!RELIEF.index,
    reliefReady(RELIEF.images.get(countryId)), reliefReady(RELIEF.images.get(countryId + '-s')),
    reliefReady(RELIEF.images.get(countryId + '-focus')), !!COUNTRY_GIS[countryId],
    !!countryFacts(countryId), document.fonts?.status || '', window.ASJ_ATLAS?.stamp() || ''].join('|');
  if (signature === lastAtlasSignature && countryMapCanvas.width === width * mapDpr) return;
  lastAtlasSignature = '';
  countryMapCanvas.width = width * mapDpr;
  countryMapCanvas.height = height * mapDpr;
  countryMapCtx.setTransform(mapDpr, 0, 0, mapDpr, 0, 0);
  countryMapCtx.clearRect(0, 0, width, height);

  // Archipelagos include remote specks that make the inhabited island disappear: the
  // desktop map used to keep the full extent, and Seychelles drew as a dot in a corner.
  // Every view now uses the island crop; the locator inset shows what it leaves out.
  const useIslandFocus = atlasUsesIslandFocus(countryId, mapPath.bbox, isFs);
  const bounds = mapViewBounds(countryId, mapPath.bbox, useIslandFocus);
  // Padding scales with the canvas so small embedded maps don't spend ~18% of their width on
  // margin: ~5.5% of the short side, clamped to 28-72px (island focus crops keep extra room).
  const pad = isFs && ISLAND_FULLSCREEN_BOUNDS[countryId]
    ? 92
    : Math.max(28, Math.min(72, Math.round(Math.min(width, height) * 0.055)));
  const baseScale = Math.min((width - pad * 2) / bounds.width, (height - pad * 2) / bounds.height);
  const fitScale = baseScale * islandMapZoom(countryId, isFs);
  // The reader's zoom and pan (atlasView) on top of the fitted view.
  const scale = fitScale * view.k;
  const offsetX = ((width - bounds.width * fitScale) / 2 - bounds.minX * fitScale) * view.k + view.ux * width;
  const offsetY = ((height - bounds.height * fitScale) / 2 - bounds.minY * fitScale) * view.k + view.uy * height;
  const project = (lon, lat) => {
    const [x, y] = detailPoint(lon, lat);
    return [offsetX + x * scale, offsetY + y * scale];
  };
  const placedLabels = [];
  // What is around the country, today's stories and the places a tap can open (atlas.js).
  const extras = window.ASJ_ATLAS;
  const frame = { countryId, project, ox: offsetX, oy: offsetY, scale, width, height, locator: null, shape: mapPath.shape };
  atlasHits = [];

  fillMapBackdrop(width, height);
  extras?.under(countryMapCtx, frame);
  countryMapCtx.save();
  applyMapClip(mapPath, offsetX, offsetY, scale, mapDpr);
  countryMapCtx.fillStyle = FRONT_GREEN;
  countryMapCtx.fillRect(0, 0, width, height);
  if (!(mapLayers.terrain && drawCountryRelief(countryId, project))) drawPaperTexture(width, height, countryId);
  drawRoads(countryId, project);
  drawLinearFeatures(countryId, project, placedLabels, width, height);
  countryMapCtx.restore();

  drawCountryOutline(mapPath, offsetX, offsetY, scale);
  extras?.lines(countryMapCtx, frame);
  // The part of the country on screen, in map units. Wherever some of the country is off
  // it - an island crop, or the reader zoomed in - a locator inset shows the whole. Reserved
  // before the labels are placed, so none lands under it; drawn over them.
  const visible = { minX: -offsetX / scale, maxX: (width - offsetX) / scale, minY: -offsetY / scale, maxY: (height - offsetY) / scale };
  const locator = atlasLocatorBox(mapPath, visible, width, height, offsetX, offsetY, scale);
  if (locator) placedLabels.push({ left: locator.x - 4, top: locator.y - 4, right: locator.x + locator.w + 4, bottom: locator.y + locator.h + 4, reserved: true });
  // So are the buttons over the map (fullscreen, zoom): a label under one could not be read.
  for (const button of countryMapCanvas.closest('.cv-map-wrap')?.querySelectorAll('.cv-map-fs,.cv-map-zoom button,.cv-find-btn,.cv-layer-menu summary') || []) {
    const b = button.getBoundingClientRect();
    if (b.width) placedLabels.push({ left: b.left - rect.left - 4, top: b.top - rect.top - 4, right: b.right - rect.left + 4, bottom: b.bottom - rect.top + 4, reserved: true });
  }
  frame.locator = locator;
  const namedInNews = extras?.reserve(countryMapCtx, frame, placedLabels);
  drawGisLayers(countryId, project, placedLabels, width, height, mapPath, offsetX, offsetY, scale, mapDpr, namedInNews);
  extras?.over(countryMapCtx, frame, placedLabels);
  if (locator) drawAtlasLocator(countryId, mapPath, visible, locator);
  ATLAS_FRAME.width = width; ATLAS_FRAME.height = height; ATLAS_FRAME.dpr = mapDpr;
  atlasGesture.map = frame;
  // Set only once the draw has completed: one that threw part-way is not taken as done.
  lastAtlasSignature = signature;
}
let lastAtlasSignature = '';
// The places on the map as last drawn, for a tap: { kind, name, lon, lat, x, y, box }.
let atlasHits = [];
function noteAtlasHit(kind, item, name, x, y, box) {
  atlasHits.push({ kind, name, lon: item.lon, lat: item.lat, x, y, box: box || null });
}
// The last full draw's size, for the gesture preview.
const ATLAS_FRAME = { width: 0, height: 0, dpr: 1 };

/* Zoom and pan. k magnifies the fitted view; ux and uy pan it, as fractions of the canvas,
   so a point the fitted view draws at X is drawn at X * k + ux * width - and the view keeps
   its place through a resize or the fullscreen toggle. Every country opens unzoomed.
   Pinch, ctrl + scroll (a trackpad pinch arrives as one), plain scroll in fullscreen,
   double-click or double-tap, and the + / - buttons; drag pans once zoomed. At 1x a finger
   on the map still scrolls the page (touch-action pan-x pan-y); zoomed, it moves the map. */
const ATLAS_MAX_ZOOM = 5;
let atlasView = { countryId: '', k: 1, ux: 0, uy: 0 };
function atlasViewFor(countryId) {
  if (atlasView.countryId !== countryId) {
    atlasView = { countryId, k: 1, ux: 0, uy: 0 };
    syncAtlasZoomControls();
  }
  return atlasView;
}
// Zoom by f about the canvas point (px, py), in CSS pixels: the point under it stays put.
// The pan is held so the zoomed view never leaves the fitted frame.
function zoomAtlasAt(f, px, py, width, height) {
  const v = atlasView;
  const k = Math.max(1, Math.min(ATLAS_MAX_ZOOM, v.k * f));
  const r = k / v.k;
  v.ux = (px - (px - v.ux * width) * r) / width;
  v.uy = (py - (py - v.uy * height) * r) / height;
  v.k = k;
  clampAtlasView();
}
function panAtlasBy(dx, dy, width, height) {
  atlasView.ux += dx / width;
  atlasView.uy += dy / height;
  clampAtlasView();
}
function clampAtlasView() {
  const v = atlasView;
  if (v.k < 1.001) { v.k = 1; v.ux = 0; v.uy = 0; return; }
  v.ux = Math.max(1 - v.k, Math.min(0, v.ux));
  v.uy = Math.max(1 - v.k, Math.min(0, v.uy));
}

const atlasZoomIn = document.getElementById('cv-map-zoom-in');
const atlasZoomOut = document.getElementById('cv-map-zoom-out');
const atlasZoomReset = document.getElementById('cv-map-zoom-reset');
function syncAtlasZoomControls() {
  const k = atlasView.k;
  if (atlasZoomIn) atlasZoomIn.disabled = k >= ATLAS_MAX_ZOOM - 0.001;
  if (atlasZoomOut) atlasZoomOut.disabled = k <= 1;
  if (atlasZoomReset) atlasZoomReset.hidden = k <= 1;
  countryMapCanvas.classList.toggle('cv-map-zoomed', k > 1);
}

// While a gesture runs, each frame redraws the last full draw moved and scaled - one image
// copy, where a full draw is 6-75 ms on a laptop and more on a phone - and the full draw
// follows when the gesture ends.
const atlasGesture = { snapshot: null, from: null, frame: 0, settle: 0, map: null };
function beginAtlasGesture() {
  if (atlasGesture.from || !countryMapCanvas.width) return;
  const snap = atlasGesture.snapshot || (atlasGesture.snapshot = document.createElement('canvas'));
  snap.width = countryMapCanvas.width;
  snap.height = countryMapCanvas.height;
  snap.getContext('2d').drawImage(countryMapCanvas, 0, 0);
  atlasGesture.from = { ...atlasView };
}
function previewAtlasGesture() {
  if (atlasGesture.frame || !atlasGesture.from) return;
  atlasGesture.frame = requestAnimationFrame(() => {
    atlasGesture.frame = 0;
    const from = atlasGesture.from;
    if (!from || from.countryId !== atlasView.countryId) return;
    const { width: w, height: h, dpr } = ATLAS_FRAME;
    const r = atlasView.k / from.k;
    countryMapCtx.setTransform(dpr, 0, 0, dpr, 0, 0);
    fillMapBackdrop(w, h);
    const tx = (atlasView.ux - from.ux * r) * w, ty = (atlasView.uy - from.uy * r) * h;
    if (atlasGesture.map && window.ASJ_ATLAS) {
      const m = atlasGesture.map;
      window.ASJ_ATLAS.under(countryMapCtx, { countryId: m.countryId, ox: m.ox * r + tx, oy: m.oy * r + ty, scale: m.scale * r, width: w, height: h, shape: m.shape });
      window.ASJ_ATLAS.follow(r, tx, ty);
    }
    countryMapCtx.setTransform(dpr * r, 0, 0, dpr * r, dpr * (atlasView.ux - from.ux * r) * w, dpr * (atlasView.uy - from.uy * r) * h);
    countryMapCtx.drawImage(atlasGesture.snapshot, 0, 0, w, h);
    countryMapCtx.setTransform(dpr, 0, 0, dpr, 0, 0);
    lastAtlasSignature = '';
  });
}
function endAtlasGesture() {
  clearTimeout(atlasGesture.settle);
  cancelAnimationFrame(atlasGesture.frame);
  atlasGesture.frame = 0;
  atlasGesture.from = null;
  redrawAtlasView();
}
function redrawAtlasView() {
  syncAtlasZoomControls();
  if (activeCountryMap) drawCountryMap(activeCountryMap.countryId, activeCountryMap.countryPath);
}
function atlasPoint(e) {
  const r = countryMapCanvas.getBoundingClientRect();
  return { x: e.clientX - r.left, y: e.clientY - r.top, w: r.width || 1, h: r.height || 1 };
}
function zoomAtlasStep(f) {
  if (!activeCountryMap) return;
  const r = countryMapCanvas.getBoundingClientRect();
  zoomAtlasAt(f, r.width / 2, r.height / 2, r.width || 1, r.height || 1);
  redrawAtlasView();
}
// A button that disables itself (- at 1x, + at the limit) hands focus to its partner.
atlasZoomIn?.addEventListener('click', () => { zoomAtlasStep(2); if (atlasZoomIn.disabled) atlasZoomOut?.focus({ preventScroll: true }); });
atlasZoomOut?.addEventListener('click', () => { zoomAtlasStep(0.5); if (atlasZoomOut.disabled) atlasZoomIn?.focus({ preventScroll: true }); });
atlasZoomReset?.addEventListener('click', () => { zoomAtlasStep(1 / ATLAS_MAX_ZOOM); atlasZoomIn?.focus({ preventScroll: true }); });

countryMapCanvas.addEventListener('wheel', e => {
  if (!activeCountryMap) return;
  if (!mapPortal.classList.contains('active') && !e.ctrlKey && !e.metaKey) return;
  e.preventDefault();
  const p = atlasPoint(e);
  const unit = e.deltaMode === 1 ? 16 : e.deltaMode === 2 ? 400 : 1;
  beginAtlasGesture();
  zoomAtlasAt(Math.max(0.5, Math.min(2, Math.pow(2, -e.deltaY * unit / 200))), p.x, p.y, p.w, p.h);
  previewAtlasGesture();
  clearTimeout(atlasGesture.settle);
  atlasGesture.settle = setTimeout(endAtlasGesture, 160);
}, { passive: false });

const atlasPointers = new Map();
let atlasLastTap = null;
let atlasTouchZoomAt = 0;
countryMapCanvas.addEventListener('pointerdown', e => {
  if (!activeCountryMap || (e.pointerType === 'mouse' && e.button !== 0)) return;
  const p = atlasPoint(e);
  atlasPointers.set(e.pointerId, { x: p.x, y: p.y, x0: p.x, y0: p.y });
  // At 1x a single finger or mouse has nothing to pan: the page keeps the gesture.
  if (atlasPointers.size < 2 && atlasView.k <= 1) return;
  // Throws for a pointer already gone (lifted between the event and this line).
  try { countryMapCanvas.setPointerCapture(e.pointerId); } catch {}
  if (e.pointerType === 'mouse') countryMapCanvas.classList.add('cv-map-panning');
  clearTimeout(atlasGesture.settle);
  beginAtlasGesture();
});
countryMapCanvas.addEventListener('pointermove', e => {
  const prev = atlasPointers.get(e.pointerId);
  if (!prev || !atlasGesture.from) return;
  const p = atlasPoint(e);
  if (atlasPointers.size >= 2) {
    const [a, b] = [...atlasPointers.values()];
    const other = a === prev ? b : a;
    const d0 = Math.hypot(prev.x - other.x, prev.y - other.y);
    const d1 = Math.hypot(p.x - other.x, p.y - other.y);
    // Half the finger's move pans (the midpoint's move); the spread zooms about the midpoint.
    panAtlasBy((p.x - prev.x) / 2, (p.y - prev.y) / 2, p.w, p.h);
    if (d0 > 8) zoomAtlasAt(d1 / d0, (p.x + other.x) / 2, (p.y + other.y) / 2, p.w, p.h);
  } else {
    panAtlasBy(p.x - prev.x, p.y - prev.y, p.w, p.h);
  }
  prev.x = p.x; prev.y = p.y;
  previewAtlasGesture();
});
function releaseAtlasPointer(e) {
  const prev = atlasPointers.get(e.pointerId);
  if (!prev) return;
  atlasPointers.delete(e.pointerId);
  countryMapCanvas.classList.remove('cv-map-panning');
  // Double-tap zooms in where it lands. (Phones' own double-click events are not relied
  // on: some send none to an element that handles touches.)
  if (e.type === 'pointerup' && e.pointerType === 'touch' && !atlasPointers.size && Math.hypot(prev.x - prev.x0, prev.y - prev.y0) < 10) {
    const now = performance.now();
    if (atlasLastTap && now - atlasLastTap.t < 320 && Math.hypot(prev.x - atlasLastTap.x, prev.y - atlasLastTap.y) < 32) {
      atlasLastTap = null;
      atlasTouchZoomAt = now;
      const p = atlasPoint(e);
      atlasGesture.from = null;
      zoomAtlasAt(2, prev.x, prev.y, p.w, p.h);
      redrawAtlasView();
      return;
    }
    atlasLastTap = { t: now, x: prev.x, y: prev.y };
  }
  if (!atlasPointers.size && atlasGesture.from) endAtlasGesture();
}
countryMapCanvas.addEventListener('pointerup', releaseAtlasPointer);
countryMapCanvas.addEventListener('pointercancel', releaseAtlasPointer);
countryMapCanvas.addEventListener('dblclick', e => {
  if (!activeCountryMap || performance.now() - atlasTouchZoomAt < 600) return;
  e.preventDefault();
  const p = atlasPoint(e);
  zoomAtlasAt(e.shiftKey ? 0.5 : 2, p.x, p.y, p.w, p.h);
  redrawAtlasView();
});

// Locator inset for an island crop that leaves part of the country out (Seychelles'
// outer islands, Mauritius' Rodrigues and Agalega, Equatorial Guinea's Annobon): the whole
// country small, each island at least a dot, the area on screen boxed. A bottom corner -
// the fullscreen button sits in a top one - whichever covers less land.
function atlasLocatorBox(mapPath, view, width, height, offsetX, offsetY, scale) {
  const b = mapPath.bbox;
  const outside = b.minX < view.minX - 0.02 || b.maxX > view.maxX + 0.02 || b.minY < view.minY - 0.02 || b.maxY > view.maxY + 0.02;
  if (!outside || width < 260 || height < 220) return null;
  const side = Math.round(Math.max(88, Math.min(150, Math.min(width, height) * 0.24)));
  const aspect = b.width / Math.max(0.001, b.height);
  const w = Math.round(aspect >= 1 ? side : Math.max(72, side * aspect));
  const h = Math.round((aspect >= 1 ? Math.max(56, side / aspect) : side) + 16);
  const margin = 12;
  const landIn = (x, y) => {
    let hits = 0;
    countryMapCtx.save();
    countryMapCtx.setTransform(1, 0, 0, 1, 0, 0);
    for (let i = 0; i <= 4; i++) for (let j = 0; j <= 4; j++) {
      const px = (x + w * i / 4 - offsetX) / scale, py = (y + h * j / 4 - offsetY) / scale;
      if (countryMapCtx.isPointInPath(mapPath.shape, px, py)) hits++;
    }
    countryMapCtx.restore();
    return hits;
  };
  const left = { x: margin, y: height - margin - h };
  const right = { x: width - margin - w, y: height - margin - h };
  const pick = landIn(right.x, right.y) < landIn(left.x, left.y) ? right : left;
  return { ...pick, w, h };
}

const ATLAS_ISLAND_STARTS = new Map();
function atlasIslandStarts(countryId, d) {
  if (!ATLAS_ISLAND_STARTS.has(countryId)) {
    ATLAS_ISLAND_STARTS.set(countryId, Array.from(String(d || '').matchAll(/M\s*(-?[\d.]+)[ ,](-?[\d.]+)/g), m => [Number(m[1]), Number(m[2])]));
  }
  return ATLAS_ISLAND_STARTS.get(countryId);
}

function drawAtlasLocator(countryId, mapPath, view, box) {
  const ctx = countryMapCtx;
  const b = mapPath.bbox;
  const cap = 16, pad = 8;
  const s = Math.min((box.w - pad * 2) / Math.max(0.001, b.width), (box.h - cap - pad * 2) / Math.max(0.001, b.height));
  const ox = box.x + (box.w - b.width * s) / 2 - b.minX * s;
  const oy = box.y + cap + (box.h - cap - b.height * s) / 2 - b.minY * s;
  ctx.save();
  ctx.beginPath();
  ctx.roundRect ? ctx.roundRect(box.x, box.y, box.w, box.h, 6) : ctx.rect(box.x, box.y, box.w, box.h);
  const light = mapLight();
  ctx.fillStyle = light ? 'rgba(251,249,244,0.94)' : 'rgba(10,14,11,0.9)';
  ctx.fill();
  ctx.strokeStyle = light ? 'rgba(40,46,40,0.22)' : 'rgba(230,248,231,0.18)';
  ctx.lineWidth = 1;
  ctx.stroke();
  ctx.font = '600 10px system-ui, sans-serif';
  ctx.textAlign = 'left';
  ctx.textBaseline = 'middle';
  ctx.fillStyle = light ? 'rgba(40,46,40,0.8)' : 'rgba(230,248,231,0.72)';
  ctx.fillText(pageWord('Whole country'), box.x + pad, box.y + cap / 2 + 3);
  ctx.save();
  ctx.translate(ox, oy);
  ctx.scale(s, s);
  ctx.fillStyle = FRONT_GREEN;
  ctx.fill(mapPath.shape);
  ctx.restore();
  // Islands smaller than a pixel at this scale still get a dot.
  const detail = COUNTRY_DETAIL[countryId];
  ctx.fillStyle = FRONT_GREEN;
  for (const [x, y] of atlasIslandStarts(countryId, detail?.d)) {
    ctx.beginPath();
    ctx.arc(ox + x * s, oy + y * s, 1.6, 0, Math.PI * 2);
    ctx.fill();
  }
  // The area on screen, kept inside the inset: it is often wider than the country itself.
  const rw = Math.max(8, (view.maxX - view.minX) * s), rh = Math.max(8, (view.maxY - view.minY) * s);
  const cx = ox + (view.minX + view.maxX) / 2 * s, cy = oy + (view.minY + view.maxY) / 2 * s;
  const left = Math.max(box.x + 3, cx - rw / 2), right = Math.min(box.x + box.w - 3, cx + rw / 2);
  const top = Math.max(box.y + cap, cy - rh / 2), bottom = Math.min(box.y + box.h - 3, cy + rh / 2);
  ctx.strokeStyle = light ? 'rgba(20,28,21,0.85)' : 'rgba(244,250,244,0.92)';
  ctx.lineWidth = 1.25;
  if (right > left && bottom > top) ctx.strokeRect(left, top, right - left, bottom - top);
  ctx.restore();
}

function islandMapZoom(countryId, isFullscreen) {
  // Zoom-past-fit is only safe on top of an explicit ISLAND_FULLSCREEN_BOUNDS focus crop
  // (it trims empty ocean around archipelagos). Applied to a full-country fit it guarantees
  // overflow — e.g. Gambia at 1.6x spilled off both edges of the screen.
  if (!ISLAND_FULLSCREEN_BOUNDS[countryId]) return 1;
  if (isFullscreen) return ({ cv: 1.15, km: 1.15, st: 1.15 })[countryId] || 1;
  return 1;
}

// Fullscreen takes every island frame. The embedded and phone maps take only those that
// crop something away (Seychelles, Mauritius, Equatorial Guinea): the Cabo Verde, Sao Tome
// and Comoros frames are a little wider than the islands themselves, room for fullscreen's
// zoom, and drew the small map smaller than its own outline did (Comoros 7.6% land to 4.7%).
function atlasUsesIslandFocus(countryId, bbox, isFullscreen) {
  const focus = ISLAND_FULLSCREEN_BOUNDS[countryId];
  if (!focus) return false;
  if (isFullscreen || !bbox) return true;
  return bbox.minX < focus.minX - 0.02 || bbox.maxX > focus.maxX + 0.02 ||
    bbox.minY < focus.minY - 0.02 || bbox.maxY > focus.maxY + 0.02;
}

function mapViewBounds(countryId, bounds, useIslandFocus) {
  const focus = useIslandFocus ? ISLAND_FULLSCREEN_BOUNDS[countryId] : null;
  if (!focus) return bounds;
  return {
    minX: focus.minX,
    maxX: focus.maxX,
    minY: focus.minY,
    maxY: focus.maxY,
    width: focus.maxX - focus.minX,
    height: focus.maxY - focus.minY
  };
}

function fillMapBackdrop(width, height) {
  const bg = countryMapCtx.createLinearGradient(0, 0, width, height);
  const light = mapLight();
  bg.addColorStop(0, light ? '#ece7dc' : '#171a17');
  bg.addColorStop(0.56, light ? '#e5e0d4' : '#101210');
  bg.addColorStop(1, light ? '#e9e4d9' : '#131313');
  countryMapCtx.fillStyle = bg;
  countryMapCtx.fillRect(0, 0, width, height);

  const glow = countryMapCtx.createRadialGradient(width * 0.5, height * 0.46, 0, width * 0.5, height * 0.46, Math.max(width, height) * 0.58);
  glow.addColorStop(0, 'rgba(76,175,80,0.075)');
  glow.addColorStop(0.42, 'rgba(76,175,80,0.024)');
  glow.addColorStop(1, 'rgba(76,175,80,0)');
  countryMapCtx.fillStyle = glow;
  countryMapCtx.fillRect(0, 0, width, height);
}

function drawSmartLabel(text, x, y, color, placed, width, height, anchor = 'right', force = false) {
  const order = {
    right: [[9, 0], [9, -14], [9, 14], [-9, 0], [-9, -14], [-9, 14]],
    left: [[-9, 0], [-9, -14], [-9, 14], [9, 0], [9, -14], [9, 14]],
    top: [[10, -14], [-10, -14], [10, 14], [-10, 14], [12, 0], [-12, 0]]
  }[anchor] || [[9, 0]];

  countryMapCtx.textBaseline = 'middle';
  countryMapCtx.lineJoin = 'round';
  if (LANG) {
    if (window.ASJ_MAP_NAME) text = window.ASJ_MAP_NAME(text);
    countryMapCtx.direction = LANG.dir === 'rtl' ? 'rtl' : 'ltr';
  }
  const metrics = countryMapCtx.measureText(text);
  const labelWidth = Math.ceil(metrics.width);
  const labelHeight = 12;
  const margin = 10;

  // Capital labels are orientation anchors: drawn whatever is in the way, in the first
  // free slot if there is one, a step further out if not (Dakar, among a lake, a port and
  // an airport), else pinned to the first slot.
  if (force) {
    const free = [...order, [9, 27], [9, -27], [-9, 27], [-9, -27], [9, 40], [9, -40]].find(([dx, dy]) => {
      const left = dx >= 0 ? x + dx : x + dx - labelWidth;
      const top = y + dy - labelHeight / 2;
      const box = { left: left - 3, top: top - 2, right: left + labelWidth + 3, bottom: top + labelHeight + 2 };
      return box.left >= margin && box.right <= width - margin && box.top >= margin && box.bottom <= height - margin &&
        !placed.some(other => boxesOverlap(box, other));
    });
    const [dx, dy] = free || order[0];
    const alignLeft = dx >= 0;
    let left = alignLeft ? x + dx : x + dx - labelWidth;
    let top = y + dy - labelHeight / 2;
    left = Math.max(margin, Math.min(width - margin - labelWidth, left));
    top = Math.max(margin, Math.min(height - margin - labelHeight, top));
    const drawX = alignLeft ? left : left + labelWidth;
    const drawY = top + labelHeight / 2;
    countryMapCtx.textAlign = alignLeft ? 'left' : 'right';
    countryMapCtx.strokeStyle = 'rgba(8,15,10,0.9)';
    countryMapCtx.lineWidth = 3;
    countryMapCtx.strokeText(text, drawX, drawY);
    countryMapCtx.fillStyle = color;
    countryMapCtx.fillText(text, drawX, drawY);
    placed.push({ left: left - 3, top: top - 2, right: left + labelWidth + 3, bottom: top + labelHeight + 2 });
    return true;
  }

  for (const [dx, dy] of order) {
    const alignLeft = dx >= 0;
    const left = alignLeft ? x + dx : x + dx - labelWidth;
    const top = y + dy - labelHeight / 2;
    const box = { left: left - 3, top: top - 2, right: left + labelWidth + 3, bottom: top + labelHeight + 2 };
    if (box.left < margin || box.right > width - margin || box.top < margin || box.bottom > height - margin) continue;
    if (placed.some(other => boxesOverlap(box, other))) continue;

    countryMapCtx.textAlign = alignLeft ? 'left' : 'right';
    countryMapCtx.strokeStyle = 'rgba(8,15,10,0.9)';
    countryMapCtx.lineWidth = 3;
    countryMapCtx.strokeText(text, alignLeft ? left : left + labelWidth, y + dy);
    countryMapCtx.fillStyle = color;
    countryMapCtx.fillText(text, alignLeft ? left : left + labelWidth, y + dy);
    placed.push(box);
    return true;
  }
  return false;
}

function boxesOverlap(a, b) {
  return a.left < b.right && a.right > b.left && a.top < b.bottom && a.bottom > b.top;
}

function drawGisLayers(countryId, project, placedLabels, width, height, mapPath, offsetX, offsetY, scale, mapDpr, namedInNews) {
  const gis = COUNTRY_GIS[countryId] || { places: [], rivers: [], lakes: [] };

  if (mapLayers.water) {
    countryMapCtx.save();
    applyMapClip(mapPath, offsetX, offsetY, scale, mapDpr);
    countryMapCtx.fillStyle = 'rgba(74,163,199,0.58)';
    countryMapCtx.strokeStyle = 'rgba(17,72,98,0.88)';
    window.ASJ_ATLAS?.water(countryMapCtx, { countryId, ox: offsetX, oy: offsetY, scale });
    countryMapCtx.lineWidth = 0.8;
    for (const lake of gis.lakes || []) {
      for (const ring of lake.rings || []) {
        countryMapCtx.beginPath();
        ring.forEach(([lon, lat], index) => {
          const [x, y] = project(lon, lat);
          if (index === 0) countryMapCtx.moveTo(x, y);
          else countryMapCtx.lineTo(x, y);
        });
        countryMapCtx.closePath();
        countryMapCtx.fill();
        countryMapCtx.stroke();
      }
    }
    for (const river of gis.rivers || []) {
      countryMapCtx.strokeStyle = 'rgba(78,188,225,0.84)';
      countryMapCtx.lineWidth = Math.max(0.65, 1.8 - river.rank * 0.12);
      for (const line of river.lines || []) {
        countryMapCtx.beginPath();
        line.forEach(([lon, lat], index) => {
          const [x, y] = project(lon, lat);
          if (index === 0) countryMapCtx.moveTo(x, y);
          else countryMapCtx.lineTo(x, y);
        });
        countryMapCtx.stroke();
      }
    }
    countryMapCtx.restore();
  }

  const places = mapLayers.places
    ? atlasPlaces(countryId)
        .slice()
        .sort((a, b) => Number(!!b.capital) - Number(!!a.capital) || (b.pop || 0) - (a.pop || 0))
        .slice(0, 35)
    : [];
  // The capital label is drawn regardless of collisions, so it goes first; anything
  // placed before it could be painted over - "Jomo Kenyatta (NBO)" was, under "Nairobi".
  const infraItems = mapLayers.infra ? atlasInfraForCountry(countryId) : [];
  // The diamonds are drawn last, over everything; reserve their squares now so no label
  // is placed under one ("K<diamond>sumu" under Kisumu's airport, Borama under Hargeisa's).
  const markerBoxes = infraItems.filter(i => Number.isFinite(i.lon) && Number.isFinite(i.lat)).map(i => {
    const [x, y] = project(i.lon, i.lat);
    return { left: x - 6, top: y - 6, right: x + 6, bottom: y + 6, marker: true };
  });
  placedLabels.push(...markerBoxes);
  // The lakes' and mountains' dots too: Lake Chad's lay on N'Djamena airport's "NDJ".
  if (mapLayers.places) for (const l of atlasFeaturePoints(countryId)) {
    if (l.kind === 'city' || !Number.isFinite(l.lon) || !Number.isFinite(l.lat)) continue;
    const [x, y] = project(l.lon, l.lat);
    placedLabels.push({ left: x - 6, top: y - 6, right: x + 6, bottom: y + 6, reserved: true });
  }
  const labelledPlaces = new Set();
  const capitalPlace = places.find(p => p.capital);
  const capitalXY = capitalPlace && project(capitalPlace.lon, capitalPlace.lat);
  // Zoomed in, the capital can be off the map: its forced label would be pinned to an edge.
  if (capitalPlace && mapLayers.labels && capitalXY[0] >= 0 && capitalXY[0] <= width && capitalXY[1] >= 0 && capitalXY[1] <= height) {
    const [x, y] = capitalXY;
    countryMapCtx.font = '700 13px system-ui, -apple-system, "Segoe UI", sans-serif';
    drawSmartLabel(capitalPlace.name, x, y, '#f1f7ef', placedLabels, width, height, 'right', true);
    labelledPlaces.add(capitalPlace);
    noteAtlasHit('capital', capitalPlace, capitalPlace.name, x, y, placedLabels[placedLabels.length - 1]);
  }
  // Label order: capital, cities of a million or more, the main port and gateway
  // airports, landmarks, other cities, small towns. Cape Town lost its name to "Cape Town
  // port" and "CPT" when ports came first; Mount Kenya lost out to Sotik when landmarks
  // came last.
  const majorPlace = place => place.capital || place.pop > 180000;
  // Small towns are labelled up to a budget, counting labels only - not the infrastructure
  // squares, the locator inset or the buttons reserved above. Zoomed in, the screen holds
  // a smaller area, with room for more.
  const reservedBoxes = placedLabels.filter(box => box.reserved).length;
  const labelCount = () => placedLabels.length - markerBoxes.length - reservedBoxes;
  const minorBudget = atlasView.k > 1 ? 22 : 14;
  const placeDots = [];
  const drawPlaceDot = (x, y, capital, ringed = false) => {
    countryMapCtx.beginPath();
    if (!capital) {
      countryMapCtx.arc(x, y, 2.2, 0, Math.PI * 2);
      countryMapCtx.fillStyle = 'rgba(232,240,228,0.85)';
      countryMapCtx.fill();
      if (!ringed) return;
      countryMapCtx.strokeStyle = 'rgba(9,28,14,0.88)';
      countryMapCtx.lineWidth = 1;
      countryMapCtx.stroke();
      return;
    }
    countryMapCtx.arc(x, y, 4.4, 0, Math.PI * 2);
    countryMapCtx.fillStyle = '#b9f2bc';
    countryMapCtx.fill();
    countryMapCtx.strokeStyle = 'rgba(9,28,14,0.88)';
    countryMapCtx.lineWidth = 1.2;
    countryMapCtx.stroke();
  };
  const drawPlace = (place, town = false) => {
    // A town in today's news has its pin and its name already (atlas.js).
    if (!place.capital && namedInNews?.has(normalizeName(place.name))) return;
    const [x, y] = project(place.lon, place.lat);
    let labelDrawn = labelledPlaces.has(place);
    const shouldLabel = (!town && majorPlace(place)) || labelCount() < minorBudget;
    if (mapLayers.labels && shouldLabel && !labelDrawn) {
      countryMapCtx.font = '600 12px system-ui, -apple-system, "Segoe UI", sans-serif';
      labelDrawn = drawSmartLabel(place.name, x, y, '#e0ecdf', placedLabels, width, height, 'top');
      if (labelDrawn) noteAtlasHit('town', place, place.name, x, y, placedLabels[placedLabels.length - 1]);
    }
    // A small dot under every labelled town, so a label nudged aside by a
    // neighbour still shows which point it names.
    if (!place.capital && (!mapLayers.labels || !labelDrawn)) return;
    drawPlaceDot(x, y, !!place.capital);
    placeDots.push({ x, y, capital: !!place.capital });
  };
  if (mapLayers.places) places.filter(p => !p.capital && p.pop >= 1000000).forEach(p => drawPlace(p));
  const labelledInfra = new Set();
  // A port or airport named after the city it sits beside needs no label of its own:
  // the diamond is on the map and the city's name is next to it. On a phone, Kenya's
  // Atlas read "Eldoret / Eldoret (EDL)", "Kisumu / KIS" and "Mombasa / Moi (MBA) /
  // Mombasa port" in a pile. The marker is still drawn.
  const besideNamesake = (item, x, y) => places.some(p => {
    if (!(p.capital || p.pop > 180000)) return false;
    if (!item.label.toLowerCase().startsWith(String(p.name).toLowerCase())) return false;
    const [px, py] = project(p.lon, p.lat);
    return Math.hypot(px - x, py - y) < 50;
  });
  if (mapLayers.infra && mapLayers.labels) {
    countryMapCtx.font = '600 12px system-ui, -apple-system, "Segoe UI", sans-serif';
    for (const item of infraItems.filter(i => i.priority)) {
      const [x, y] = project(item.lon, item.lat);
      if (besideNamesake(item, x, y)) { labelledInfra.add(item); continue; }
      // Full name if it fits, else the IATA code: on a 330px phone map JKIA sits 4px
      // from Nairobi and "Jomo Kenyatta (NBO)" has nowhere to go.
      if (drawSmartLabel(item.label, x, y, '#fff0a9', placedLabels, width, height, 'top') ||
          (item.short && drawSmartLabel(item.short, x, y, '#fff0a9', placedLabels, width, height, 'top'))) labelledInfra.add(item);
    }
  }

  if (mapLayers.places) {
    for (const landmark of atlasFeaturePoints(countryId)) {
      if (landmark.kind === 'city') continue;
      const [x, y] = project(landmark.lon, landmark.lat);
      if (mapLayers.labels) {
        countryMapCtx.font = '600 12px system-ui, -apple-system, "Segoe UI", sans-serif';
        const labelDrawn = drawSmartLabel(landmark.name, x, y, '#eef6ec', placedLabels, width, height, landmark.kind === 'water' ? 'left' : 'right');
        if (!labelDrawn) continue;
      }
      noteAtlasHit(landmark.kind, landmark, landmark.name, x, y, mapLayers.labels ? placedLabels[placedLabels.length - 1] : null);
      const color = landmark.kind === 'water' ? '#55b8df' : '#e7eadf';
      countryMapCtx.beginPath();
      countryMapCtx.arc(x, y, 5.5, 0, Math.PI * 2);
      countryMapCtx.fillStyle = color;
      countryMapCtx.fill();
      countryMapCtx.strokeStyle = '#111';
      countryMapCtx.lineWidth = 1.2;
      countryMapCtx.stroke();
    }
    places.filter(p => p.capital).forEach(p => drawPlace(p));
    places.filter(p => !p.capital && p.pop > 180000 && p.pop < 1000000).forEach(p => drawPlace(p));
    // Natural Earth gives some hamlets a population of 10 or 100. They go after the
    // towns, and only zoomed in: Western Sahara was labelled Lemsid (100) and Dawra (10)
    // and not Boujdour (42,651), which is only in the towns.
    const hamlet = p => !p.capital && (p.pop || 0) < 200;
    places.filter(p => !p.capital && !(p.pop > 180000) && !hamlet(p)).forEach(p => drawPlace(p));
    // Then the towns (atlasTowns), largest first, as far as the label budget goes; a
    // town with no room gets no dot either. Most countries' places fill the budget, so
    // unzoomed this reaches only the sparse ones: Gambia's Serekunda (340,000), Benin's
    // Abomey-Calavi, Togo's Kara.
    for (const town of atlasTowns(countryId)) {
      if (!mapLayers.labels || labelCount() >= minorBudget) break;
      drawPlace(town, true);
    }
    if (atlasView.k > 1) places.filter(hamlet).forEach(p => drawPlace(p));
  }

  if (mapLayers.infra) {
    // Every marker is drawn; only a label that has no room is dropped. This used to skip
    // any port or airport within 18px of a city, which hid exactly the ones that matter
    // most - Jomo Kenyatta beside Nairobi, Mombasa port beside Mombasa - and left the
    // map showing Amboseli's airstrip instead.
    for (const item of infraItems) {
      if (!Number.isFinite(item.lon) || !Number.isFinite(item.lat)) continue;
      const [x, y] = project(item.lon, item.lat);
      noteAtlasHit(item.kind, item, item.label, x, y);
      // The whole country in view: the main port and airport are named (above), the others are
      // a mark, named once the reader zooms in or taps it. Nigeria's four airports and four
      // ports were eight names among its twenty cities.
      if (mapLayers.labels && atlasView.k > 1.2 && !labelledInfra.has(item) && !besideNamesake(item, x, y)) {
        countryMapCtx.font = '600 12px system-ui, -apple-system, "Segoe UI", sans-serif';
        drawSmartLabel(item.label, x, y, '#fff0a9', placedLabels, width, height, 'right') ||
          (item.short && drawSmartLabel(item.short, x, y, '#fff0a9', placedLabels, width, height, 'right'));
      }
      countryMapCtx.save();
      countryMapCtx.translate(x, y);
      countryMapCtx.rotate(Math.PI / 4);
      countryMapCtx.fillStyle = item.kind === 'airport' ? '#8fc3ff' : '#d6b74d';
      countryMapCtx.strokeStyle = 'rgba(17,17,17,0.82)';
      countryMapCtx.lineWidth = 1;
      countryMapCtx.fillRect(-4, -4, 8, 8);
      countryMapCtx.strokeRect(-4, -4, 8, 8);
      countryMapCtx.restore();
    }
    // A city's dot under a diamond goes back on top, ringed: Hargeisa's sat under its
    // airport's, so its label pointed at "HGA".
    for (const dot of placeDots) {
      if (markerBoxes.some(box => dot.x > box.left && dot.x < box.right && dot.y > box.top && dot.y < box.bottom)) drawPlaceDot(dot.x, dot.y, dot.capital, true);
    }
  }
}

function applyMapClip(mapPath, offsetX, offsetY, scale, mapDpr) {
  countryMapCtx.translate(offsetX, offsetY);
  countryMapCtx.scale(scale, scale);
  countryMapCtx.clip(mapPath.shape);
  countryMapCtx.setTransform(mapDpr, 0, 0, mapDpr, 0, 0);
}

function drawCountryOutline(mapPath, offsetX, offsetY, scale) {
  const bbox = mapPath.bbox;
  const shortest = Math.max(1, Math.min(bbox.width, bbox.height));
  const longest = Math.max(shortest, bbox.width, bbox.height);
  const slenderness = shortest / longest;
  const outerPx = slenderness < 0.18 ? 0.42 : 0.78;
  const innerPx = slenderness < 0.18 ? 0.1 : 0.2;
  countryMapCtx.save();
  countryMapCtx.translate(offsetX, offsetY);
  countryMapCtx.scale(scale, scale);
  countryMapCtx.lineJoin = 'round';
  countryMapCtx.lineCap = 'round';
  countryMapCtx.miterLimit = 2;
  countryMapCtx.lineWidth = outerPx / scale;
  countryMapCtx.strokeStyle = 'rgba(5,11,7,0.94)';
  countryMapCtx.stroke(mapPath.shape);
  countryMapCtx.lineWidth = innerPx / scale;
  countryMapCtx.strokeStyle = 'rgba(230,248,231,0.32)';
  countryMapCtx.stroke(mapPath.shape);
  countryMapCtx.restore();
}

function reliefNoise(x, y, seed) {
  return (
    Math.sin((x * 0.018 + seed) + Math.cos(y * 0.011)) +
    0.62 * Math.sin((x + y) * 0.032 + seed * 1.7) +
    0.38 * Math.cos((x * 0.051 - y * 0.043) + seed * 2.3)
  ) / 2;
}

/* Real relief: hill-shaded from elevation (Mapzen Terrain Tiles: SRTM, GMTED2010, ETOPO1)
   by scripts/build-country-relief.ps1, about 1,400 px a country whatever its size
   (data/relief/<cc>.jpg; Natural Earth's fixed 1.85 km pixels gave Rwanda 183 px;
   data/relief/index.json gives each image's edges). Raster and Atlas share one plain
   longitude/latitude projection, so the image is placed by its corners. This replaced a
   "Stylized relief" that was sine waves seeded by the country code, with contour lines
   drawn on them: hills and ridges where there are none. Not drawn in data-saver mode. */
const RELIEF = { index: null, loading: null, images: new Map(), waitStart: new Map(), holdTimer: 0 };

function loadReliefIndex() {
  if (RELIEF.index || RELIEF.loading) return RELIEF.loading;
  RELIEF.loading = fetch('data/relief/index.json?v=' + (window.ASJ_ASSET_VERSION || '1'))
    .then(r => (r.ok ? r.json() : null))
    .then(j => { RELIEF.index = j?.countries || {}; return RELIEF.index; })
    .catch(() => { RELIEF.index = {}; return RELIEF.index; });
  return RELIEF.loading;
}

// One relief image, fetched once. Once it has loaded it is decoded before the redraw -
// drawing a freshly loaded 1,400 px JPEG decodes it on the spot, a hitch on a phone - but
// decode() can wait indefinitely in a tab that is not showing, so a load is enough after
// 300 ms: a page opened in a background tab still gets its relief.
function reliefImage(key, countryId) {
  let img = RELIEF.images.get(key);
  if (img) {
    // Most recently used last, for trimReliefImages.
    RELIEF.images.delete(key);
    RELIEF.images.set(key, img);
    return img;
  }
  img = new Image();
  img.decoding = 'async';
  const ready = () => { if (img.__ready) return; img.__ready = true; repaintAtlasFor(countryId); };
  img.onload = () => {
    if (img.decode) img.decode().then(ready, ready);
    setTimeout(ready, 300);
  };
  img.src = 'data/relief/' + key + '.jpg?v=' + (window.ASJ_ASSET_VERSION || '1');
  RELIEF.images.set(key, img);
  trimReliefImages();
  return img;
}
// Decoded, a 1,400 px relief image holds about 8 MB; paging through every country kept all
// of them and their previews - several hundred MB, enough for a cheap phone to kill the tab.
// The most recently used are kept; an older one dropped comes back from the HTTP or service-
// worker cache in milliseconds if its country is opened again. Never the map on screen, or
// an image still loading.
const RELIEF_KEEP = 6, RELIEF_KEEP_PREVIEWS = 24;
function trimReliefImages() {
  const onScreen = activeCountryMap?.countryId;
  let full = 0, previews = 0;
  for (const key of RELIEF.images.keys()) key.endsWith('-s') ? previews++ : full++;
  for (const [key, img] of RELIEF.images) {
    const preview = key.endsWith('-s');
    if (preview ? previews <= RELIEF_KEEP_PREVIEWS : full <= RELIEF_KEEP) continue;
    if (!img.__ready || key.slice(0, 2) === onScreen) continue;
    RELIEF.images.delete(key);
    img.onload = null;
    img.removeAttribute('src');
    if (preview) previews--; else full--;
  }
}
const reliefReady = img => !!img && img.__ready && img.naturalWidth > 0;
// The index is 3 KB: fetched once the page is idle, so the first country opened goes
// straight to its image.
(window.requestIdleCallback || (fn => setTimeout(fn, 2500)))(() => { if (!window.ASJ_SAVE_DATA) loadReliefIndex(); loadStoryPhotos(); });

// Start the relief downloads when a country opens, not when the Atlas is first drawn.
// The Atlas used to ask for the index, wait, ask for the image, wait, and redraw: the map
// appeared flat and the relief arrived a beat later (and an island crop a beat after
// that). Not in data-saver mode or on a slow connection, where relief is not drawn.
function prefetchRelief(countryId) {
  loadAtlasExtras();
  if (window.ASJ_SAVE_DATA) return;
  RELIEF.waitStart.set(countryId, performance.now());
  startReliefLoad(countryId);
}
// atlas.js: the sea, the neighbours, today's stories on the map, the card of a place. Not
// needed by a reader who never opens a country, so it is not part of the page.
let atlasExtras = '';
function loadAtlasExtras() {
  if (atlasExtras && atlasExtras !== 'failed') return;
  atlasExtras = 'loading';
  const script = document.createElement('script');
  script.src = 'atlas.min.js?v=' + (window.ASJ_ASSET_VERSION || '1');
  script.async = true;
  script.onerror = () => { atlasExtras = 'failed'; script.remove(); };
  document.head.appendChild(script);
}
function prefetchReliefPreview(countryId) {
  if (window.ASJ_SAVE_DATA) return;
  loadReliefIndex()?.then(index => { if (index?.[countryId]) reliefImage(countryId + '-s', countryId); });
}
function startReliefLoad(countryId) {
  loadReliefIndex()?.then(index => {
    const box = index?.[countryId];
    if (!box) return;
    // The ~15 KB preview first, so the Atlas has relief to show within moments.
    reliefImage(countryId + '-s', countryId);
    reliefImage(countryId, countryId);
    if (box.focus) reliefImage(countryId + '-focus', countryId);
  });
}

// Map and relief appear together. For up to RELIEF_WAIT_MS after a country opens, the
// Atlas stays faded out until it can draw relief (the preview at least). It used to draw
// at once with a flat texture and the relief arrived seconds later on a phone - Rwanda's
// image is 560 KB - changing the map under the reader. Past the wait it draws anyway.
const RELIEF_WAIT_MS = 2500;
// The preview only after this long without the full image: from the HTTP or service-worker
// cache the full one lands a few milliseconds after it, and the map showed the soft
// preview for a frame and then sharpened.
const RELIEF_FULL_GRACE_MS = 150;
function reliefDrawable(countryId) {
  if (!RELIEF.index) return false;
  if (!RELIEF.index[countryId]) return true;
  if (reliefReady(RELIEF.images.get(countryId))) return true;
  const waited = performance.now() - (RELIEF.waitStart.get(countryId) || 0);
  return waited >= RELIEF_FULL_GRACE_MS && reliefReady(RELIEF.images.get(countryId + '-s'));
}
function holdAtlasForRelief(countryId) {
  if (!RELIEF.waitStart.has(countryId)) RELIEF.waitStart.set(countryId, performance.now());
  loadAtlasExtras();
  // The land around arrives with it, so the map does not change under the reader.
  const waiting = !window.ASJ_SAVE_DATA && ((mapLayers.terrain && !reliefDrawable(countryId)) || !(window.ASJ_ATLAS_READY || atlasExtras === 'failed'));
  const waited = performance.now() - RELIEF.waitStart.get(countryId);
  const left = RELIEF_WAIT_MS - waited;
  if (waiting && left > 0) {
    countryMapCanvas.classList.add('cv-map-waiting');
    if (!RELIEF.images.has(countryId + '-s')) startReliefLoad(countryId);
    clearTimeout(RELIEF.holdTimer);
    // Check again when the grace for the full image ends (the preview may be in by then),
    // or when the whole wait does.
    const next = waited < RELIEF_FULL_GRACE_MS ? RELIEF_FULL_GRACE_MS - waited : left;
    RELIEF.holdTimer = setTimeout(() => repaintAtlasFor(countryId), next + 20);
    return true;
  }
  countryMapCanvas.classList.remove('cv-map-waiting');
  clearTimeout(RELIEF.holdTimer);
  return false;
}

// Draws the country's relief image - the full one once it has arrived, the preview until
// then; false when neither is there (yet), and the caller draws the flat texture.
function drawCountryRelief(countryId, project) {
  if (window.ASJ_SAVE_DATA) return false;
  if (!RELIEF.index) { loadReliefIndex()?.then(() => repaintAtlasFor(countryId)); return false; }
  const box = RELIEF.index[countryId];
  if (!box) return false;
  const full = reliefImage(countryId, countryId);
  const img = reliefReady(full) ? full : RELIEF.images.get(countryId + '-s');
  if (!reliefReady(img)) return false;
  const [x0, y0] = project(box.w, box.n);
  const [x1, y1] = project(box.e, box.s);
  countryMapCtx.imageSmoothingEnabled = true;
  countryMapCtx.imageSmoothingQuality = 'high';
  countryMapCtx.drawImage(img, x0, y0, x1 - x0, y1 - y0);
  if (img === full) drawReliefFocus(countryId, box, img, x1 - x0, project);
  return true;
}

// The island crop's own image (scripts/build-country-relief.ps1), over the country one,
// once the view stretches the country image past its pixels. Seychelles' image spans
// 11 degrees of ocean and outer islands, so zoomed to Mahe it was about 28 pixels drawn
// across a phone screen; the crop's image has 33 m pixels. Not fetched for a view that
// does not need it (the full-country desktop map).
function drawReliefFocus(countryId, box, baseImg, baseDrawnWidth, project) {
  const focus = box.focus;
  if (!focus) return;
  // In device pixels: the embedded map draws at 2-3x, so a country image that looks
  // unstretched in CSS pixels is still blown up two or three times on the screen.
  const stretch = baseDrawnWidth * (countryMapCtx.getTransform?.().a || 1) / baseImg.naturalWidth;
  if (stretch < 1.5) return;
  const img = reliefImage(countryId + '-focus', countryId);
  if (!reliefReady(img)) return;
  const [fx0, fy0] = project(focus.w, focus.n);
  const [fx1, fy1] = project(focus.e, focus.s);
  countryMapCtx.drawImage(img, fx0, fy0, fx1 - fx0, fy1 - fy0);
}

function repaintAtlasFor(countryId) {
  if (activeCountryMap?.countryId !== countryId) return;
  drawCountryMap(activeCountryMap.countryId, activeCountryMap.countryPath);
}

function drawPaperTexture(width, height, countryId) {
  const seed = countryId.charCodeAt(0) + countryId.charCodeAt(1);
  const step = width > 800 ? 6 : 4;
  const cacheKey = 'green-paper:' + countryId + ':' + width + 'x' + height + ':' + step;
  const cached = MAP_TEXTURE_CACHE.get(cacheKey);
  if (cached) {
    countryMapCtx.drawImage(cached, 0, 0);
    return;
  }
  const off = document.createElement('canvas');
  off.width = width;
  off.height = height;
  const octx = off.getContext('2d');
  const img = octx.createImageData(width, height);
  const d = img.data;
  for (let y = 0; y < height; y += step) {
    for (let x = 0; x < width; x += step) {
      const grain = reliefNoise(x, y, seed) * 6;
      const r = 52 + grain;
      const g = 126 + grain;
      const b = 61 + grain * 0.6;
      for (let dy = 0; dy < step && y + dy < height; dy++) {
        for (let dx = 0; dx < step && x + dx < width; dx++) {
          const i = ((y + dy) * width + (x + dx)) * 4;
          d[i] = r;
          d[i + 1] = g;
          d[i + 2] = b;
          d[i + 3] = 255;
        }
      }
    }
  }
  octx.putImageData(img, 0, 0);
  rememberMapTexture(cacheKey, off);
  countryMapCtx.drawImage(off, 0, 0);
}

// Main roads from Natural Earth (scripts/build-country-roads.ps1: the trunk network and
// main regional roads, scalerank 3-6), attached to each country's GIS file. Drawn under
// the railways and labels, inside the outline clip, quieter than rail: a road map, not a
// road atlas. The Atlas had railways and no roads at all.
function drawRoads(countryId, project) {
  if (mapLayers.roads === false) return;
  const roads = COUNTRY_GIS[countryId]?.roads;
  if (!roads) return;
  const stroke = (lines, width, color) => {
    countryMapCtx.beginPath();
    for (const line of lines || []) {
      line.forEach(([lon, lat], index) => {
        const [x, y] = project(lon, lat);
        if (index === 0) countryMapCtx.moveTo(x, y);
        else countryMapCtx.lineTo(x, y);
      });
    }
    countryMapCtx.lineWidth = width;
    countryMapCtx.strokeStyle = color;
    countryMapCtx.stroke();
  };
  countryMapCtx.save();
  countryMapCtx.lineJoin = 'round';
  countryMapCtx.lineCap = 'round';
  countryMapCtx.setLineDash([]);
  stroke(roads.secondary, 1, 'rgba(246,238,214,0.42)');
  stroke(roads.major, 2.4, 'rgba(18,22,18,0.35)');
  stroke(roads.major, 1.5, 'rgba(250,242,220,0.78)');
  countryMapCtx.restore();
}

// Railways from OpenStreetMap (active lines, sidings and yards excluded), built into
// each country's GIS file by scripts/build-country-rail.ps1. This used to draw a few
// hand-placed points as a "Great Rift Valley" and a "Nile River" - straight lines across
// the map that read as roads - while the real Nairobi-Mombasa SGR was absent.
function drawLinearFeatures(countryId, project, placedLabels, width, height) {
  if (mapLayers.rail === false) return;
  const rail = countryRail(countryId)?.lines || [];
  for (const line of rail) {
    const sgr = line.gauge === 1435;
    for (const part of line.parts || []) {
      countryMapCtx.beginPath();
      part.forEach(([lon, lat], index) => {
        const [x, y] = project(lon, lat);
        if (index === 0) countryMapCtx.moveTo(x, y);
        else countryMapCtx.lineTo(x, y);
      });
      countryMapCtx.strokeStyle = 'rgba(14,16,14,0.85)';
      countryMapCtx.lineWidth = sgr ? 3.4 : 2.6;
      countryMapCtx.stroke();
      countryMapCtx.strokeStyle = sgr ? '#f2dfae' : 'rgba(232,217,181,0.78)';
      countryMapCtx.lineWidth = sgr ? 1.8 : 1.2;
      countryMapCtx.setLineDash(sgr ? [] : [5, 3]);
      countryMapCtx.stroke();
      countryMapCtx.setLineDash([]);
    }
  }
}

// Calendar days between a story's date and a reference moment, in the reader's own time
// zone rather than 24-hour blocks: a story filed at 23:00 yesterday is one day old at
// 07:00 today. Accepts a bare day or a full timestamp. NaN when unparseable.
function calendarDaysBefore(date, reference = Date.now()) {
  if (!date) return NaN;
  const value = String(date);
  const then = new Date(/^\d{4}-\d{2}-\d{2}$/.test(value) ? value + 'T00:00:00' : value);
  if (isNaN(then)) return NaN;
  const startOfDay = d => new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime();
  return Math.round((startOfDay(new Date(reference)) - startOfDay(then)) / 86400000);
}

function relativeDateLabel(date) {
  // Stories carry full timestamps ("2026-10-20T22:48:19Z"). This used to append
  // T00:00:00 to whatever it was given, which only parses for a bare day, so every Wire
  // row lost its age - and a story six weeks old read exactly like this morning's.
  const days = calendarDaysBefore(date);
  if (!Number.isFinite(days)) return '';
  const value = String(date);
  const then = new Date(/^\d{4}-\d{2}-\d{2}$/.test(value) ? value + 'T00:00:00' : value);
  if (days <= 0) return 'Today';
  if (days === 1) return 'Yesterday';
  if (days < 7) return days + ' days ago';
  return new Intl.DateTimeFormat('en-GB', { day:'numeric', month:'short' }).format(then);
}

function squarifyTreemap(items, W, H) {
  const out = [];
  const total = items.reduce((s, it) => s + it.value, 0) || 1;
  const area = W * H;
  const nodes = items.map(it => ({ it, area: it.value / total * area }));
  let rx = 0, ry = 0, rw = W, rh = H, i = 0;
  const worst = (row, side) => {
    let mx = -Infinity, mn = Infinity, sum = 0;
    for (const r of row) { sum += r.area; if (r.area > mx) mx = r.area; if (r.area < mn) mn = r.area; }
    const s2 = sum * sum, d2 = side * side;
    return Math.max((d2 * mx) / s2, s2 / (d2 * mn));
  };
  while (i < nodes.length) {
    const side = Math.min(rw, rh);
    const row = [nodes[i]]; let j = i + 1;
    while (j < nodes.length && worst([...row, nodes[j]], side) <= worst(row, side)) { row.push(nodes[j]); j++; }
    const rowArea = row.reduce((s, n) => s + n.area, 0);
    if (rw >= rh) {
      const colW = rowArea / rh; let cy = ry;
      for (const n of row) { const cellH = n.area / colW; out.push({ ...n.it, x: rx, y: cy, w: colW, h: cellH }); cy += cellH; }
      rx += colW; rw -= colW;
    } else {
      const rowH = rowArea / rw; let cx = rx;
      for (const n of row) { const cellW = n.area / rowH; out.push({ ...n.it, x: cx, y: ry, w: cellW, h: rowH }); cx += cellW; }
      ry += rowH; rh -= rowH;
    }
    i = j;
  }
  return out;
}
function heatColor(ch) {
  const t = Math.max(-1, Math.min(1, ch / 3));
  if (Math.abs(ch) < 0.06) return 'rgb(40,46,42)';
  if (t >= 0) return 'rgb(' + Math.round(26 + 6 * t) + ',' + Math.round(60 + 58 * t) + ',' + Math.round(40 + 24 * t) + ')';
  const a = -t;
  return 'rgb(' + Math.round(70 + 130 * a) + ',' + Math.round(40 - 14 * a) + ',' + Math.round(40 - 14 * a) + ')';
}


// Headline exchange index (data/indices.js, refreshed daily from a source GitHub's runners
// can reach). One real number with the session date it is from; never padded or guessed.
function indexForCountry(countryId) {
  const d = window.ASJ_INDICES && window.ASJ_INDICES.indices;
  if (!d) return null;
  for (const k of Object.keys(d)) {
    const r = d[k];
    if (r && Array.isArray(r.countries) && r.countries.includes(countryId) && Number.isFinite(r.level) && r.level > 0) return r;
  }
  return null;
}
function formatMarketDate(iso) {
  const t = Date.parse(String(iso || '').slice(0, 10) + 'T12:00:00Z');
  if (!Number.isFinite(t)) return '';
  return new Date(t).toLocaleDateString('en-GB', { day:'numeric', month:'short', year:'numeric', timeZone:'UTC' });
}
function marketAgeDays(iso) {
  const t = Date.parse(String(iso || '').slice(0, 10) + 'T12:00:00Z');
  return Number.isFinite(t) ? Math.floor((Date.now() - t) / 86400000) : Infinity;
}
function renderIndexLine(countryId) {
  const r = indexForCountry(countryId);
  if (!r) return '';
  const stale = marketAgeDays(r.date) > 7;
  const pct = Number.isFinite(r.changePct) ? r.changePct : null;
  const cls = pct == null ? '' : pct > 0 ? ' is-up' : pct < 0 ? ' is-down' : '';
  return '<div class="cv-index-line' + (stale ? ' is-stale' : '') + '">' +
    '<span class="cv-index-name">' + escapeHtml(r.name) + '</span> ' +
    '<b class="cv-index-level">' + escapeHtml(r.level.toLocaleString('en-US', { maximumFractionDigits: 2 })) + '</b> ' +
    (pct == null ? '' : '<span class="cv-index-chg' + cls + '">' + (pct > 0 ? '+' : '') + pct.toFixed(2) + '%</span>') +
    '<span class="cv-index-asof">' + (stale ? 'Stale · ' : '') + 'as of ' + escapeHtml(formatMarketDate(r.date)) + ' · ' + escapeHtml(r.source || window.ASJ_INDICES.source || '') + '</span>' +
  '</div>';
}
// A ticker wider than its tile was cut to "STANDA..." or "NPFMCR..." (the Signals panel
// sets tile text to 13px). Shrink each one that overflows, a pixel at a time down to 9px,
// once the grid has a width - it can render while its panel is hidden - and again when
// the grid is resized.
const heatTickerObservers = new WeakMap();
function fitHeatTickers(wrap) {
  const grid = wrap?.querySelector('.cv-heat-grid');
  if (!grid) return;
  const fit = () => {
    if (!grid.clientWidth) return;
    grid.querySelectorAll('.cv-heat-tkr').forEach(el => {
      el.style.removeProperty('font-size');
      el.style.removeProperty('white-space');
      el.style.removeProperty('word-break');
      for (let size = 12; size >= 9 && el.scrollWidth > el.clientWidth + 1; size--) el.style.setProperty('font-size', size + 'px', 'important');
      // Still too long at 9px (NPFMCRFBK in a 47px tile): two lines beat a cut-off name.
      if (el.scrollWidth > el.clientWidth + 1) {
        el.style.setProperty('font-size', '10px', 'important');
        el.style.whiteSpace = 'normal';
        el.style.wordBreak = 'break-all';
      }
    });
  };
  fit();
  // Also refitted on the next frame whenever the panel or audience changes
  // (refitHeatTickers): a grid rendered while hidden was sometimes shown before the
  // observer fired, and the sweep still found STANDARD cut off.
  wrap.__fitTickers = fit;
  if (typeof ResizeObserver === 'undefined') return;
  heatTickerObservers.get(wrap)?.disconnect();
  const observer = new ResizeObserver(() => fit());
  observer.observe(grid);
  heatTickerObservers.set(wrap, observer);
}

// Now and on the next frame: a page in a background tab runs no animation frames and no
// resize observers, so a frame-only refit never happened there.
function refitHeatTickers() {
  const fit = () => document.getElementById('cv-heatmap')?.__fitTickers?.();
  fit();
  requestAnimationFrame(fit);
}

function renderInvestorMarkets(countryId) {
  const wrap = document.getElementById('cv-heatmap');
  const meta = document.getElementById('cv-heat-meta');
  if (!wrap) return;
  if (!MARKETS_FILE.data) {
    loadMarketsFile()?.then(() => {
      if (activeCountryMap?.countryId === countryId && document.body.dataset.audience === 'investors') renderInvestorMarkets(countryId);
    });
  }
  const profile = marketProfileForCountry(countryId);
  const m = marketsForCountry(countryId);
  if (!profile.exchange) {
    if (meta) meta.textContent = 'Capital market directory';
    wrap.innerHTML = renderIndexLine(countryId) + '<div class="cv-heat-empty"><b>N/A</b><br>No domestic securities exchange has been verified for this country. Review regional listings, private markets, and bank financing instead.</div>';
    return;
  }
  if (!m) {
    if (meta) meta.textContent = profile.exchange + ' · ' + profile.name;
    wrap.innerHTML = renderIndexLine(countryId) + '<div class="cv-heat-empty"><b>' + escapeHtml(profile.exchange) + '</b> · ' + escapeHtml(profile.scope) + ' market<br>' +
      'A current listed-company dataset is not available.' +
      (profile.url ? '<br><a href="' + escapeHtml(safeUrl(profile.url)) + '" target="_blank" rel="noopener noreferrer">Open ' + escapeHtml(profile.exchange) + ' official site ↗</a>' : '') +
      '</div>';
    return;
  }
  const isLive = !!m.isLive;
  if (meta) meta.textContent = profile.exchange + ' · ' + profile.name;
  // Old or no prices: say so in words. This drew a grid of grey ticker tiles that looked
  // like a market map and showed nothing, under "too old to show".
  if (!isLive) {
    const tickers = m.companies.map(c => c && c.t).filter(Boolean);
    wrap.innerHTML = renderIndexLine(countryId) + '<div class="cv-heat-empty"><b>' + escapeHtml(profile.exchange) + '</b> · ' +
      (m.asOf ? 'Prices last updated ' + escapeHtml(formatMarketDate(m.asOf)) + ', too long ago to show as today\'s.' : 'No current prices.') +
      (tickers.length ? '<br>Main listings: ' + tickers.map(escapeHtml).join(', ') + '.' : '') +
      (profile.url ? '<br><a href="' + escapeHtml(safeUrl(profile.url)) + '" target="_blank" rel="noopener noreferrer">' + escapeHtml(profile.exchange) + ' official site ↗</a>' : '') +
      '</div>';
    return;
  }
  // The 'cap' field is a SHARE PRICE (AFX publishes price, not market cap). Sizing tiles by
  // it made a KES 284 small-cap dwarf KCB and was captioned 'company size'. Tiles are sized
  // by the size of the day's move.
  const sorted = m.companies.slice().filter(c => c && c.t && Number.isFinite(Number(c.cap)) && Number(c.cap) > 0 && Math.abs(Number(c.change) || 0) <= MARKET_MOVE_CEILING)
    .sort((a, b) => isLive ? Math.abs(Number(b.change) || 0) - Math.abs(Number(a.change) || 0) : String(a.t).localeCompare(String(b.t)));
  const items = sorted.map((c, i) => {
    const issuer = issuerForCountry(countryId, c.t);
    return {
      value:isLive ? 1 + Math.abs(Number(c.change) || 0) : 1,
      t:c.t,
      name:c.name || issuer?.name || '',
      change:isLive ? Number(c.change) || 0 : 0,
      rank:i + 1,
      total:sorted.length
    };
  });
  const W = 1000, H = 560;
  const rects = squarifyTreemap(items, W, H);
  wrap.innerHTML = renderIndexLine(countryId) +
    '<div class="cv-heat-grid">' +
      rects.map(r => {
        const wp = (r.w / W * 100), hp = (r.h / H * 100);
        const big = (r.w / W > 0.16 && r.h / H > 0.18);
        const fs = Math.max(8, Math.min(20, Math.round(Math.min(r.w / W * 70, r.h / H * 52))));
        const title = r.t + ' ' + (r.change > 0 ? '+' : '') + r.change + '%';
        return '<button class="cv-heat-tile" type="button" data-tkr="' + escapeHtml(r.t) + '" data-name="' + escapeHtml(r.name) + '" data-chg="' + r.change + '" data-rank="' + r.rank + '" data-total="' + r.total + '" style="left:' + (r.x / W * 100) + '%;top:' + (r.y / H * 100) + '%;width:' + wp + '%;height:' + hp + '%;background:' + (isLive ? heatColor(r.change) : 'rgb(28,66,42)') + '" title="' + escapeHtml(title) + '">' +
          '<span class="cv-heat-tkr" style="font-size:' + fs + 'px">' + escapeHtml(r.t) + '</span>' +
          (isLive && big ? '<span class="cv-heat-chg">' + signedPct(r.change) + '</span>' : '') +
        '</button>';
      }).join('') +
    '</div>' +
    '<div class="cv-heat-detail" id="cv-heat-detail" hidden></div>' +
    '<div class="cv-heat-key"><span class="cv-heat-note">' + 'Biggest movers, share-price change · ' + escapeHtml(formatMarketDate(m.asOf)) + '</span></div>';
  fitHeatTickers(wrap);
  wrap.onclick = (e) => {
    const tile = e.target.closest('.cv-heat-tile'); if (!tile) return;
    const detail = document.getElementById('cv-heat-detail'); if (!detail) return;
    const tkr = tile.dataset.tkr, name = tile.dataset.name, chg = Number(tile.dataset.chg);
    const cls = chg > 0.06 ? 'up' : chg < -0.06 ? 'down' : '';
    const issuer = issuerForCountry(countryId, tkr);
    const destination = issuer?.url || profile.url || '';
    const destinationLabel = issuer?.label || (profile.exchange ? 'Official exchange' : '');
    const destinationLink = destination
      ? ' · <a href="' + escapeHtml(safeUrl(destination)) + '" target="_blank" rel="noopener noreferrer">' + escapeHtml(destinationLabel) + ' ↗</a>'
      : '';
    detail.innerHTML =
      '<div class="cv-hd-main"><span class="cv-hd-tkr">' + escapeHtml(tkr) + '</span>' +
        (name ? '<span class="cv-hd-name">' + escapeHtml(name) + '</span>' : '') +
        (isLive ? '<span class="cv-hd-chg ' + cls + '">' + signedPct(chg) + '</span>' : '') + '</div>' +
      '<div class="cv-hd-meta">#' + tile.dataset.rank + ' of ' + tile.dataset.total + ' by size of move on ' + escapeHtml(profile.exchange) + ', ' + escapeHtml(formatMarketDate(m.asOf)) +
        destinationLink + '</div>';
    detail.hidden = false;
    wrap.querySelectorAll('.cv-heat-tile').forEach(t => t.classList.toggle('sel', t === tile));
  };
}

// "+1.2%", "-0.5%"; a move that rounds to nothing is "0.0%", never "-0.0%".
function signedPct(value) {
  const text = value.toFixed(1);
  return (Number(text) === 0 ? '0.0' : (value > 0 ? '+' : '') + text) + '%';
}

const CCY_NAME = {
  AOA:'Kwanza',BIF:'Burundian franc',BWP:'Pula',CDF:'Congolese franc',CVE:'Cabo Verde escudo',
  DJF:'Djiboutian franc',DZD:'Algerian dinar',EGP:'Egyptian pound',ERN:'Nakfa',ETB:'Birr',
  GHS:'Cedi',GMD:'Dalasi',GNF:'Guinean franc',KES:'Kenyan shilling',KMF:'Comorian franc',
  LRD:'Liberian dollar',LSL:'Loti',LYD:'Libyan dinar',MAD:'Moroccan dirham',MGA:'Ariary',
  MRU:'Ouguiya',MUR:'Mauritian rupee',MWK:'Kwacha',MZN:'Metical',NAD:'Namibian dollar',
  NGN:'Naira',RWF:'Rwandan franc',SCR:'Seychellois rupee',SDG:'Sudanese pound',SLE:'Leone',
  SOS:'Somali shilling',SSP:'South Sudanese pound',STN:'Dobra',SZL:'Lilangeni',TND:'Tunisian dinar',
  TZS:'Tanzanian shilling',UGX:'Ugandan shilling',XAF:'Central African CFA franc',
  XOF:'West African CFA franc',ZAR:'Rand',ZMW:'Kwacha',ZWG:'Zimbabwe Gold'
};

// Any currency into any other, both ways (converter.js, loaded after this file).
let countryConverter = null;
function mountConverter(countryId) {
  const kit = window.ASJ_CONVERTER;
  if (!kit) { window.addEventListener('load', () => { if (window.ASJ_CONVERTER && activeCountryMap) mountConverter(activeCountryMap.countryId); }, { once: true }); return; }
  const names = {};
  for (const [code, info] of Object.entries(COUNTRY_INFO)) names[code] = (LANG && LANG.countries && LANG.countries[code]) || info.name;
  countryConverter = kit.mount(document.getElementById('cv-dia-convert'), {
    local: countryId, rates: () => window.__FX, names, word: mapLabel, lang: (LANG && LANG.code) || 'en'
  });
}

function renderDiasporaPanel(countryId, info) {
  const inv = investorForCountry(countryId, info);
  const ccy = inv.currency;
  const fxEl = document.getElementById('cv-dia-fx');
  const fxMeta = document.getElementById('cv-dia-fx-meta');
  if (fxEl && countryConverter?.local === countryId && fxEl.contains(document.activeElement)) { countryConverter.update(); return; }
  const secEl = document.getElementById('cv-dia-sectors');
  if (!fxEl) return;
  const rates = window.__FX || {};
  const rate = rates[ccy];
  const rateStr = Number.isFinite(rate) ? formatFxRate(rate) : 'Unavailable';
  if (fxMeta) fxMeta.textContent = formatFxDate(window.__FX_AT) ? ('USD reference · ' + formatFxDate(window.__FX_AT)) : ccy;
  fxEl.innerHTML =
    '<div class="cv-dia-rate"><div class="cv-dia-rate-key">$1 USD buys</div>' +
      '<div class="cv-dia-rate-val">' + rateStr + ' <span>' + escapeHtml(ccy || '') + '</span></div>' +
      '<div class="cv-dia-rate-sub">' + escapeHtml(CCY_NAME[ccy] || 'local currency') + (Number.isFinite(rate) ? ' · reference rate, updated daily' : ' · rate unavailable') + '</div>' +
    '</div>' +
    '<div id="cv-dia-convert"></div>' +
    '<div class="fx-trend" id="cv-dia-trend" hidden></div>' +
    '<div class="cv-dia-note">This is a reference rate, not a quote from a transfer provider. Compare licensed services before you send money. <a href="https://www.exchangerate-api.com" target="_blank" rel="noopener noreferrer">Rates by Exchange Rate API</a>.</div>';
  if (Number.isFinite(rate)) mountConverter(countryId);
  linkGuidePage('cv-rate-page', ccy ? 'rates/' + ccy.toLowerCase() : '');
  // Remittances and connection, from the World Bank, where "Where Capital Goes" listed
  // four sector words.
  if (secEl) secEl.innerHTML = factGridHtml(countryId, 'diaspora');
  fillFxTrend(document.getElementById('cv-dia-trend'), ccy);
}

// "$1 buys 129 KES today, 128 a month ago", with a small line (fx-trend.js, from the
// rates the desk saves each day since 12 Nov 2026). Hidden until the file arrives.
function fillFxTrend(el, ccy) {
  if (!el || !ccy) return;
  const kit = window.ASJ_FX_TREND;
  if (!kit) { window.addEventListener('load', () => { if (el.isConnected && window.ASJ_FX_TREND) fillFxTrend(el, ccy); }, { once: true }); return; }
  kit.load().then(h => {
    if (!el.isConnected) return;
    const tr = kit.trend(h, ccy);
    const say = kit.sentence(tr);
    if (!say) { el.hidden = true; return; }
    const line = kit.spark(tr.points, 132, 34);
    el.innerHTML = (line ? '<div class="fx-trend-line">' + line + '</div>' : '') +
      '<div class="fx-trend-copy"><p class="fx-trend-head">' + escapeHtml(say.head) + '</p><p class="fx-trend-sub">' + escapeHtml(say.sub) + '</p></div>';
    el.classList.toggle('has-line', !!line);
    el.hidden = false;
  });
}

function renderInvestorPanel(countryId, info) {
  const inv = investorForCountry(countryId, info);
  const econWrap = document.getElementById('cv-econ-wrap');
  const sectorsEl = document.getElementById('cv-sectors');
  const briefWrap = document.getElementById('cv-brief-wrap');
  const econMeta = document.getElementById('cv-econ-meta');
  renderInvestorMarkets(countryId);

  const summary = economySeriesSummary(inv);
  const gdpB = parseMoneyToBillions(inv.gdp);
  const fdi = countryFact(countryId, 'fdi');
  // Today's population over an old GDP is not GDP per person: Eritrea's 2011 figure over
  // 2025 people gave $568. Five years is as far apart as the two may be.
  const gdpYearShown = inv.gdpYear || economySeriesSummary(inv).latest.year;
  const perPersonOk = !!inv.gdp && (!gdpYearShown || gdpYearShown >= new Date().getUTCFullYear() - 5);
  const perResident = perPersonOk ? formatPerResident((gdpB * 1000000000) / Math.max(1, info?.pop || 1)) : '—';
  const fdiShare = gdpB && fdi ? (fdi.v / 1e9 / gdpB) * 100 : NaN;
  const gdpYear = inv.gdpYear || summary.latest.year;
  // A share of GDP only when both are for the same year; otherwise the amount itself.
  const fdiAligned = !!fdi && (!gdpYear || fdi.y === gdpYear) && Number.isFinite(fdiShare);
  const fdiMetric = !fdi ? '—' : fdiAligned ? formatPct(fdiShare).replace('+', '') : formatFactValue('usd', fdi.v);
  const fdiSub = !fdi ? 'Not published' : fdiAligned ? 'Share of GDP' : 'World Bank ' + fdi.y;
  const years = summary.hasTrend ? summary.first.year + '–' + summary.latest.year : (summary.latest.year || '');

  if (econMeta) {
    econMeta.textContent = 'Current US dollars' + (years ? ' · ' + years : '');
  }

  const trendClass = !Number.isFinite(summary.cagr) ? '' : summary.cagr >= 4 ? 'up' : summary.cagr >= 1 ? '' : 'down';
  econWrap.innerHTML =
    '<div class="cv-econ">' +
      '<div class="cv-econ-cell"><div class="cv-econ-key">GDP per person</div><div class="cv-econ-val">' + perResident + '</div><div class="cv-econ-sub">' + (perPersonOk ? (gdpYear ? gdpYear + ' GDP ÷ population' : 'GDP ÷ population') : inv.gdp ? 'GDP figure is from ' + gdpYear : 'Not published') + '</div></div>' +
      '<div class="cv-econ-cell"><div class="cv-econ-key">Foreign investment</div><div class="cv-econ-val">' + fdiMetric + '</div><div class="cv-econ-sub">' + fdiSub + '</div></div>' +
      '<div class="cv-econ-cell"><div class="cv-econ-key">GDP change</div><div class="cv-econ-val ' + trendClass + '">' + (summary.hasTrend ? signedBillions(summary.delta) : '—') + '</div><div class="cv-econ-sub">' + (summary.hasTrend ? 'Since ' + summary.first.year : 'No series') + '</div></div>' +
      '<div class="cv-econ-cell"><div class="cv-econ-key">Source</div><div class="cv-econ-val">' + escapeHtml(inv.source || '—') + '</div><div class="cv-econ-sub">' + (inv.source ? 'Annual figures' : 'No published series') + '</div></div>' +
    '</div>' +
    renderGdpChart(inv, summary);
  bindGdpChart(econWrap);

  // Published indicators, not "Key Sectors" (each sector word mapped to the same three
  // stock phrases for every country) or an "Investor Checklist" of generic advice.
  if (sectorsEl) sectorsEl.innerHTML = factGridHtml(countryId, 'investors');
  if (briefWrap) briefWrap.innerHTML = '';
}

function renderGdpChart(inv, summary = economySeriesSummary(inv)) {
  const series = summary.series;
  const first = series[0] || {};
  const latest = series[series.length - 1] || first;
  const period = !first.year ? '' : latest.year > first.year ? first.year + '–' + latest.year : String(first.year);
  const coverage = summary.reportingGap && summary.hasTrend ? 'No figure published after ' + latest.year : '';
  const changeClass = Number.isFinite(summary.change) ? (summary.change >= 0 ? 'up' : 'down') : '';
  const head =
    '<div class="cv-gdp-chart-head">' +
      '<div class="cv-gdp-chart-title"><span>GDP, current US dollars</span><b>' + period + '</b>' + (coverage ? '<small>' + coverage + '</small>' : '') + '</div>' +
      '<div class="cv-gdp-chart-stat"><span>Latest</span><b>' + (Number.isFinite(latest.value) ? formatBillions(latest.value) : '—') + '</b></div>' +
      '<div class="cv-gdp-chart-stat"><span>Period change</span><b class="' + changeClass + '">' + formatPct(summary.change) + '</b></div>' +
    '</div>';

  if (!summary.hasTrend) {
    return '<div class="cv-gdp-chart" aria-label="GDP history unavailable">' + head +
      '<div class="cv-gdp-sparse"><div><b>No GDP series</b><span>' + (summary.observationCount === 1 ? 'The World Bank has one figure, for ' + latest.year + '.' : 'No GDP figures are published for this country.') + '</span></div></div>' +
    '</div>';
  }

  const observedMax = Math.max(...series.map(point => point.value));
  const observedMin = Math.min(...series.map(point => point.value));
  // Gridlines on round figures ($40B, $80B, $120B), not the padded range's min, middle and
  // max ($34B, $91B, $148B).
  const yTicks = gdpTicks(observedMin, observedMax);
  const min = yTicks[0];
  const max = yTicks[yTicks.length - 1];
  const range = Math.max(1e-9, max - min);
  const tickStep = yTicks.length > 1 ? yTicks[1] - yTicks[0] : 1;
  const x0 = 76, x1 = 974, yTop = 20, yBottom = 214;
  const yearRange = Math.max(1, latest.year - first.year);
  const xTickPoints = series.length <= 6
    ? series
    : [series[0], series[Math.round((series.length - 1) / 3)], series[Math.round((series.length - 1) * 2 / 3)], series[series.length - 1]]
        .filter((point, index, arr) => arr.findIndex(item => item.year === point.year) === index);
  const points = series.map((point, i) => {
    const x = x0 + ((point.year - first.year) / yearRange) * (x1 - x0);
    const y = yBottom - ((point.value - min) / range) * (yBottom - yTop);
    return { ...point, x, y };
  });
  const line = points.map(point => point.x.toFixed(1) + ',' + point.y.toFixed(1)).join(' ');
  const area = x0 + ',' + yBottom + ' ' + line + ' ' + x1 + ',' + yBottom;
  // Axis labels, dots and the hover readout live in HTML over the chart: the SVG stretches
  // (preserveAspectRatio none), which squashed its own text to ~7px and its dots to ovals.
  const axisLabels =
    yTicks.map(value => {
      const y = yBottom - ((value - min) / range) * (yBottom - yTop);
      return '<span class="cv-gdp-ylab" aria-hidden="true" style="top:' + (y / 250 * 100).toFixed(2) + '%">' + formatGdpTick(value, tickStep) + '</span>';
    }).join('') +
    xTickPoints.map(tick => {
      const point = points.find(item => item.year === tick.year);
      return '<span class="cv-gdp-xlab" aria-hidden="true" style="left:' + (point.x / 10).toFixed(2) + '%">' + point.year + '</span>';
    }).join('');
  const pointData = JSON.stringify(points.map(point => [point.year, point.value, +point.x.toFixed(1), +point.y.toFixed(1)]));
  return '<div class="cv-gdp-chart" aria-label="GDP history">' + head +
    '<div class="cv-gdp-plot" tabindex="0" data-points="' + pointData + '" aria-label="GDP by year. Hover, drag, or use the arrow keys to read each year.">' + axisLabels +
    '<svg viewBox="0 0 1000 250" preserveAspectRatio="none" role="img" aria-label="GDP trend from ' + first.year + ' to ' + latest.year + '">' +
      '<defs><linearGradient id="cv-gdp-fill" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#66bb6a" stop-opacity=".30"></stop><stop offset="1" stop-color="#66bb6a" stop-opacity="0"></stop></linearGradient></defs>' +
      yTicks.map(value => {
        const y = yBottom - ((value - min) / range) * (yBottom - yTop);
        return '' +
          '<line class="cv-gdp-grid" x1="' + x0 + '" y1="' + y.toFixed(1) + '" x2="' + x1 + '" y2="' + y.toFixed(1) + '"></line>';
      }).join('') +
      xTickPoints.map(tick => {
        const point = points.find(item => item.year === tick.year);
        return '<line class="cv-gdp-grid cv-gdp-grid-x" x1="' + point.x.toFixed(1) + '" y1="' + yTop + '" x2="' + point.x.toFixed(1) + '" y2="' + yBottom + '"></line>' +
          '';
      }).join('') +
      '<line class="cv-gdp-axis" x1="' + x0 + '" y1="' + yBottom + '" x2="' + x1 + '" y2="' + yBottom + '"></line>' +
      '<polygon class="cv-gdp-area" points="' + area + '"></polygon>' +
      '<polyline class="cv-gdp-line" points="' + line + '"></polyline>' +
    '</svg>' +
    points.map((point, i) =>
      '<span class="cv-gdp-pt' + (i === points.length - 1 ? ' latest' : '') + '" aria-hidden="true" style="left:' + (point.x / 10).toFixed(2) + '%;top:' + (point.y / 250 * 100).toFixed(2) + '%"></span>'
    ).join('') +
    '<span class="cv-gdp-guide" aria-hidden="true" hidden style="top:' + (yTop / 2.5).toFixed(2) + '%;height:' + ((yBottom - yTop) / 2.5).toFixed(2) + '%"></span>' +
    '<span class="cv-gdp-mark" aria-hidden="true" hidden></span>' +
    '<div class="cv-gdp-read" aria-live="polite" hidden></div>' +
    '</div>' +
  '</div>';
}

// Round gridline values spanning lo..hi: the step of 1, 2, 2.5 or 5 x 10^n that covers
// the data in 3-5 intervals with the least empty band (Nigeria's $252-668B is
// $200-700B, not $200-800B).
function gdpTicks(lo, hi) {
  if (!(hi > lo)) hi = lo + Math.max(0.1, Math.abs(lo) * 0.1);
  const mag = Math.pow(10, Math.floor(Math.log10(hi - lo)));
  let best = null;
  for (const m of [0.1, 0.2, 0.25, 0.5, 1, 2, 2.5, 5]) {
    const step = m * mag;
    const start = Math.floor(lo / step + 1e-9), end = Math.ceil(hi / step - 1e-9);
    const n = end - start;
    if (n < 3 || n > 5) continue;
    const waste = n * step - (hi - lo);
    if (!best || waste < best.waste - 1e-9) best = { step, start, n, waste };
  }
  if (!best) { const step = (hi - lo) / 4; return [0, 1, 2, 3, 4].map(i => lo + i * step); }
  return Array.from({ length: best.n + 1 }, (_, i) => +((best.start + i) * best.step).toPrecision(12));
}

// A tick label with as many decimals as its step needs: $0.45B, not two "$0.5B" lines.
function formatGdpTick(value, step) {
  const trillions = value >= 1000;
  const v = trillions ? value / 1000 : value;
  const s = trillions ? step / 1000 : step;
  const decimals = Math.min(2, (String(+s.toPrecision(6)).split('.')[1] || '').length);
  return '$' + v.toFixed(decimals) + (trillions ? 'T' : 'B');
}

// The hover readout: one more significant figure than the axis ($82.4B).
function formatGdpReadout(value) {
  if (value >= 1000) return '$' + (value / 1000).toFixed(2) + 'T';
  if (value >= 100) return '$' + Math.round(value) + 'B';
  return '$' + value.toFixed(value >= 1 ? 1 : 2) + 'B';
}

// Hover, drag or arrow keys anywhere on the plot pick the nearest year: a guide line, a
// marker and a readout with the year, the figure and the change on the year before.
function bindGdpChart(root) {
  const plot = root && root.querySelector('.cv-gdp-plot');
  if (!plot) return;
  let points;
  try { points = JSON.parse(plot.dataset.points || '[]'); } catch { points = []; }
  if (!points.length) return;
  const guide = plot.querySelector('.cv-gdp-guide');
  const mark = plot.querySelector('.cv-gdp-mark');
  const read = plot.querySelector('.cv-gdp-read');
  let active = -1;
  let touchHeld = false;
  const show = index => {
    active = Math.max(0, Math.min(points.length - 1, index));
    const [year, value, x, y] = points[active];
    const prev = points[active - 1];
    const change = prev && prev[1] ? (value - prev[1]) / prev[1] * 100 : NaN;
    read.innerHTML = '<span>' + year + '</span><b>' + formatGdpReadout(value) + '</b>' +
      (prev ? '<span class="' + (change >= 0 ? 'up' : 'down') + '">' + formatPct(change) + ' on ' + prev[0] + '</span>' : '<span>First year shown</span>');
    guide.style.left = mark.style.left = (x / 10) + '%';
    mark.style.top = (y / 2.5) + '%';
    guide.hidden = mark.hidden = read.hidden = false;
    const w = plot.clientWidth, h = plot.clientHeight;
    const px = x / 1000 * w, py = y / 250 * h;
    // Beside the guide, not over the point: right of it in the left half, left of it in
    // the right half; level with the point, reaching up from a low one, down from a high one.
    const cw = read.offsetWidth, ch = read.offsetHeight;
    const left = px > w * 0.55 ? px - cw - 16 : px + 16;
    read.style.left = Math.max(0, Math.min(w - cw, left)) + 'px';
    read.style.top = Math.max(0, Math.min(h - ch, py >= h / 2 ? py - ch + 8 : py - 8)) + 'px';
  };
  const hide = () => { active = -1; guide.hidden = mark.hidden = read.hidden = true; };
  const nearest = clientX => {
    const rect = plot.getBoundingClientRect();
    const ux = (clientX - rect.left) / Math.max(1, rect.width) * 1000;
    let best = 0;
    points.forEach((p, i) => { if (Math.abs(p[2] - ux) < Math.abs(points[best][2] - ux)) best = i; });
    return best;
  };
  plot.addEventListener('pointerdown', event => { touchHeld = event.pointerType !== 'mouse'; show(nearest(event.clientX)); });
  plot.addEventListener('pointermove', event => show(nearest(event.clientX)));
  // A finger lifting "leaves" the plot; on touch the readout stays until a tap elsewhere.
  plot.addEventListener('pointerleave', () => { if (!touchHeld) hide(); });
  document.addEventListener('pointerdown', event => { if (touchHeld && !plot.contains(event.target)) { touchHeld = false; hide(); } });
  plot.addEventListener('focus', () => show(active >= 0 ? active : points.length - 1));
  plot.addEventListener('blur', hide);
  plot.addEventListener('keydown', event => {
    const step = { ArrowLeft: -1, ArrowRight: 1 }[event.key];
    if (step) { event.preventDefault(); show((active >= 0 ? active : points.length - 1) + step); }
    else if (event.key === 'Home' || event.key === 'End') { event.preventDefault(); show(event.key === 'Home' ? 0 : points.length - 1); }
    else if (event.key === 'Escape') hide();
  });
}

function formatBillions(value) {
  if (!Number.isFinite(value)) return '$0B';
  if (value >= 1000) return '$' + (value / 1000).toFixed(value >= 10000 ? 0 : 1) + 'T';
  if (value >= 10) return '$' + Math.round(value) + 'B';
  return '$' + value.toFixed(1) + 'B';
}

async function loadGdpHistory(countryId, info) {
  if (GDP_SERIES_CACHE[countryId] || GDP_SERIES_PENDING[countryId]) return;
  // The pipeline ships the World Bank series (to 2025 for most countries). This fetch
  // asks for 2011-2024 and, when it landed, replaced it: Kenya's chart ended at 2024 under
  // a 2025 GDP figure. Only fetch for a country the pipeline has no series for.
  if ((WORLD_BANK_ECONOMY[countryId]?.gdpSeries || []).length >= 2) return;
  const iso = (info?.cc || countryId || '').toLowerCase();
  if (!/^[a-z]{2}$/.test(iso)) return;
  GDP_SERIES_PENDING[countryId] = true;
  try {
    const url = 'https://api.worldbank.org/v2/country/' + encodeURIComponent(iso) + '/indicator/NY.GDP.MKTP.CD?format=json&per_page=30&date=2011:2024';
    const response = await fetch(url, { cache: 'force-cache' });
    if (!response.ok) throw new Error('GDP response ' + response.status);
    const payload = await response.json();
    const records = Array.isArray(payload?.[1]) ? payload[1] : [];
    const series = records
      .filter(row => row && row.value != null && row.date)
      .map(row => ({ year: Number(row.date), value: Number(row.value) / 1000000000 }))
      .filter(row => Number.isFinite(row.year) && Number.isFinite(row.value))
      .sort((a, b) => a.year - b.year);
    if (series.length >= 2) {
      GDP_SERIES_CACHE[countryId] = series;
      if (activeCountryMap?.countryId === countryId && document.body.dataset.audience === 'investors') {
        renderInvestorPanel(countryId, info);
        renderInvestorKpis(countryId, info);
      }
    }
  } catch (err) {
    console.debug('GDP series unavailable for', countryId, err);
  } finally {
    delete GDP_SERIES_PENDING[countryId];
  }
}

function parseMoneyToBillions(value) {
  // A missing figure is NaN, not $10B.
  const text = String(value || '').replace(/[$,]/g, '').trim();
  const amount = parseFloat(text);
  if (!Number.isFinite(amount)) return NaN;
  if (/T/i.test(text)) return amount * 1000;
  if (/M/i.test(text)) return amount / 1000;
  return amount;
}

canvas.addEventListener('click', (e) => {
  if (!assemblyDone) return;
  const [x, y] = eventToLocal(e);
  const idx = hitTest(x, y);
  if (mapFinger) {
    // Only where the card can be seen: on a phone on its side it may be below the screen.
    const seen = storyCards().some(card => { const b = card.getBoundingClientRect(); return b.height > 0 && b.top < window.innerHeight - 40; });
    if (idx < 0 || (seen && paths[idx].id !== mapPicked)) { pickCountry(idx < 0 ? '' : paths[idx].id); return; }
  }
  if (idx < 0) return;
  pendingPointerEvent = null;
  tooltip.classList.remove('show');
  if (hoveredIdx !== -1) { hoveredIdx = -1; afterPaint(() => render(3.5)); }
  openPicked(paths[idx].id);
});
// No touchstart handler. It used to open the country the moment a finger landed and
// cancelled the touch, so a finger meant to scroll or pinch opened a country. A tap
// still arrives as a click.

/* ── The Wire: continental topic + search axis ───────────────────────── */
(function(){
  const TOPICS = ['All','Politics','Security','Business','Sport','Tech','Climate','Agriculture','Culture','Health','Education','News'];
  const view = document.getElementById('wire-view');
  const entries = Array.from(document.querySelectorAll('#wire-entry,[data-wire-entry]'));
  const entry = entries[0] || null;
  const entryCounts = Array.from(document.querySelectorAll('.wire-entry-count'));
  const closeBtn = document.getElementById('wire-close');
  const searchInput = document.getElementById('wire-search-input');
  const topicSelect = document.getElementById('wire-topic-select');
  const lensSelect = document.getElementById('wire-lens-select');
  const editionPick = document.getElementById('wire-edition-pick');
  const resultsEl = document.getElementById('wire-results');
  const trustEl = document.getElementById('wire-trust');
  const resultCountEl = document.getElementById('wire-result-count');
  const mobileActionsToggle = document.getElementById('wire-mobile-actions-toggle');
  const actionsEl = document.getElementById('wire-actions');
  const copyBtn = document.getElementById('wire-copy');
  const shareBtn = document.getElementById('wire-share');
  const compareToggle = document.getElementById('wire-compare-toggle');
  const compareBody = document.getElementById('wire-compare-body');
  const compareSummary = document.getElementById('wire-compare-summary');
  const comparePanel = document.getElementById('wire-compare-panel');
  const compareSelects = ['wire-compare-a','wire-compare-b','wire-compare-c'].map(id => document.getElementById(id)).filter(Boolean);
  if (!view || !entries.length) return;
  let activeTopic = 'All', query = '', wireLastFocus = null, INDEX = [], previousSnapshot = null, compareOpen = false, mobileActionsOpen = false;
  let visibleCount = 60;
  let editionDate = null, editionBriefs = null;
  const editionCache = {};

  const folded = (item, key, text) => {
    const value = searchHay(text);
    Object.defineProperty(item, key, { value, enumerable: true });
    return value;
  };
  function buildIndex(){
    const out = [];
    const briefsByCountry = editionBriefs || AI_BRIEFS || {};
    const at = editionDate || (AI_BRIEFS_AT ? String(AI_BRIEFS_AT).slice(0,10) : '');
    for (const code of Object.keys(briefsByCountry)){
      const info = COUNTRY_INFO[code]; if (!info) continue;
      (briefsByCountry[code] || []).forEach((b, rank) => {
        const src = (Array.isArray(b.sources) && b.sources[0]) || {};
        const sources = Array.isArray(b.sources) ? b.sources.filter(s => s && (s.name || s.url)) : [];
        const lensData = storyLensData(b, activeStoryLens);
        const why = lensData.why;
        const date = b.published || AI_BRIEFS_DATES[code] || at;
        const editorialScore = Number(b.selectionScore ?? b.editorialScore ?? 0) || 0;
        const score = storyLensRank(b, activeStoryLens, rank);
        const storyKey = registerStory(b, { countryCode: code, country: info.name, published: date, rank });
        out.push({
          code,
          country: info.name,
          cc: info.cc,
          title: b.headline || '',
          summary: b.dek || storyParagraphs(b)[0] || '',
          why,
          source: src.name || '',
          sources,
          url: src.url || '',
          date,
          type: b.topic || 'News',
          rank,
          score,
          editorialScore,
          lensScore:lensData.score,
          storyKey,
          // Folded once, so search is a substring test and not a rebuild per keystroke; and at
          // the first search, not when the feed opens (28 Dec 2026).
          get hay() { return folded(this, 'hay', storySearchHaystack(b, { country: info.name })); },
          get head() { return folded(this, 'head', b.headline || ''); },
          story: b
        });
      });
    }
    // A country whose desk has not filed for a while keeps its last stories, and they
    // keep their old selection scores - so a six-week-old Ethiopia story could lead the
    // Wire. Anything over a week older than the edition goes below everything current;
    // it stays readable, dated, and in the country's own column.
    // Same calendar-day rule as the age label, so a row dated rather than "N days ago" is
    // exactly a row that has been moved down.
    const reference = editionDate ? Date.parse(editionDate + 'T12:00:00') : Date.now();
    out.forEach(item => { item.stale = calendarDaysBefore(item.date, reference) >= 7; });
    // The assignment meter remains the strongest component. A selected reader lens adds
    // audience fit and freshness without changing the canonical story or its source rank.
    out.sort((a, b) => (a.stale - b.stale) || b.score - a.score || a.rank - b.rank || a.country.localeCompare(b.country));
    return out;
  }
  // Counted for the chosen reader (28 Dec 2026). They counted everyone's stories, so Farmers
  // was offered "Sport (14)" and picking it led to an empty page.
  function topicCounts(){
    const c = {}; TOPICS.forEach(t=>c[t]=0);
    INDEX.forEach(it=>{ if (!lensQualifies(it)) return; c['All']++; if (it.type !== 'All' && c[it.type]!==undefined) c[it.type]++; });
    return c;
  }
  function renderTopics(){
    if (!topicSelect) return;
    const c = topicCounts();
    if (activeTopic !== 'All' && !(c[activeTopic] > 0)) activeTopic = 'All';
    // Counts stay in the labels: "Agriculture (6)" tells a reader what is in today's
    // paper before they choose, which the old pills did and a bare dropdown would not.
    topicSelect.innerHTML = TOPICS.filter(t => t === 'All' || c[t] > 0).map(t =>
      // "All topics" carries no count: the line under the filters already says how many
      // stories there are, and on a phone the count pushed the label out of its box.
      '<option value="' + t + '">' + (t === 'All' ? mapLabel('All topics') : (t === 'News' ? pageWord('Other') : (LANG && LANG.topics && LANG.topics[t]) || t) + ' (' + c[t] + ')') + '</option>'
    ).join('');
    topicSelect.value = activeTopic;
  }
  // The relevance floor a lens has to clear before it may claim a story.
  //
  // The desk scores every story 0-100 for each audience, and the prompt defines the
  // bands: 0-20 no direct connection, 21-40 reader interest only, 41-60 a supported
  // indirect effect, 61-80 a direct practical or financial effect, 81-100 central.
  // The lens was only ever a SORT, so all 235 stories appeared under every tab and a
  // reader who picked Farmer got the whole paper reordered - agriculture for the first
  // few, then business and politics scored 20 for farmers, presented as farming news.
  // Measured on the 6 September edition: 145 of 235 stories cleared 61 for investors,
  // 34 for farmers, 31 for diaspora. One lens discriminated; two padded.
  //
  // 41 is the lowest band the desk itself calls a real connection, so it is the lowest
  // number this tab can honestly show.
  const LENS_RELEVANCE_FLOOR = 41;

  function lensQualifies(it){
    if (activeStoryLens === 'general') return true;
    return storyLensData(it.story, activeStoryLens).score >= LENS_RELEVANCE_FLOOR;
  }

  // True when no story held every word and the list is the nearest ones.
  let searchLoose = false;
  function filtered(){
    searchLoose = false;
    const lensAll = activeStoryLens === 'general';
    if (activeTopic === 'All' && !query.trim() && lensAll) return INDEX;
    const pool = INDEX.filter(it => (activeTopic === 'All' || it.type === activeTopic) && (lensAll || lensQualifies(it)));
    if (!query.trim()) return pool;
    // hay is folded once when the index is built, not rebuilt on every keystroke.
    const found = searchStories(pool, query);
    searchLoose = found.loose;
    return found.items;
  }
  function wireSnapshot(items){
    const topByCountry = {};
    items.forEach(item => {
      if (!topByCountry[item.code] || item.rank < topByCountry[item.code].rank) {
        topByCountry[item.code] = { title: item.title, type: item.type, rank: item.rank };
      }
    });
    return {
      at: AI_BRIEFS_AT || new Date().toISOString(),
      keys: items.map(item => item.code + ':' + item.rank + ':' + item.title).sort(),
      topics: [...new Set(items.map(item => item.type).filter(Boolean))].sort(),
      topByCountry
    };
  }
  function readWireSnapshot(){
    try { return JSON.parse(localStorage.getItem('asj-wire-snapshot') || 'null'); } catch { return null; }
  }
  function saveWireSnapshot(items){
    try { localStorage.setItem('asj-wire-snapshot', JSON.stringify(wireSnapshot(items))); } catch {}
  }
  function movementMarkup(items){
    const current = wireSnapshot(INDEX);
    let changed = 0, newTopics = 0, newStories = 0;
    if (previousSnapshot) {
      const oldKeys = new Set(previousSnapshot.keys || []);
      const oldTopics = new Set(previousSnapshot.topics || []);
      newStories = current.keys.filter(key => !oldKeys.has(key)).length;
      newTopics = current.topics.filter(topic => !oldTopics.has(topic)).length;
      changed = Object.keys(current.topByCountry || {}).filter(code => {
        const prev = previousSnapshot.topByCountry && previousSnapshot.topByCountry[code];
        return prev && prev.title !== current.topByCountry[code].title;
      }).length;
    }
    if (!previousSnapshot || (!changed && !newStories && !newTopics)) return '';
    // One line for a returning reader. This was a boxed panel with a heading, an
    // explanatory paragraph and a three-cell grid - "New story fingerprints" among the
    // labels - sitting between the lead and the list.
    const bits = [];
    if (newStories) bits.push(newStories + (newStories === 1 ? ' new story' : ' new stories'));
    if (changed) bits.push(changed + (changed === 1 ? ' country has a new lead' : ' countries have a new lead'));
    if (newTopics) bits.push(newTopics + (newTopics === 1 ? ' new topic' : ' new topics'));
    return '<p class="wire-movement-line">Since you last looked: ' + escapeHtml(bits.join(', ')) + '.</p>';
  }
  // One plain sentence where there used to be three things saying overlapping things:
  // a stats row in 10px uppercase, a separate result count, and an amber box under a
  // lens. The sentence changes with what the reader is doing, so it is always the
  // answer to "what am I looking at".
  //
  // Outlets are counted by NAME. Since the edition ships in two halves, a story's
  // sources carry names in the index and URLs only once the prose lands - counting
  // url-or-name made "115 sources" jump to ~289 a second after the page opened, because
  // it was suddenly counting articles rather than newsrooms.
  function editionStats(){
    const countries = new Set(INDEX.map(item => item.code)).size;
    const outlets = new Set();
    INDEX.forEach(item => (item.sources?.length ? item.sources : [{ name: item.source }]).forEach(source => {
      const name = String(source?.name || '').trim().toLowerCase();
      if (name) outlets.add(name);
    }));
    return { stories: INDEX.length, countries, outlets: outlets.size };
  }
  function renderTrust(){ /* folded into updateResultCount, which every render calls */ }
  function updateResultCount(items) {
    if (resultCountEl) { resultCountEl.hidden = true; resultCountEl.textContent = ''; }
    if (!trustEl) return;
    if (!INDEX.length) { trustEl.textContent = 'No edition has been published yet.'; return; }
    const s = editionStats();
    const q = query.trim();
    const n = items.length;
    const noun = n === 1 ? 'story' : 'stories';
    const lens = activeStoryLens !== 'general' ? STORY_LENS_LABELS[activeStoryLens].toLowerCase() : '';
    const lensWho = { farmers:'farmers', investors:'investors', diaspora:'the diaspora' }[activeStoryLens] || lens;
    let text;
    if (q) {
      const said = '\u201c' + (q.length > 60 ? q.slice(0, 60) + '\u2026' : q) + '\u201d' + (activeTopic !== 'All' ? ' in ' + activeTopic : '');
      text = !n ? 'Nothing in ' + (editionDate ? 'this' : 'today\u2019s') + ' edition matches ' + said
        : searchLoose ? 'No story has all of ' + said + '. The closest ' + n + ':'
        : n + ' ' + noun + ' matching ' + said;
    } else if (LANG && (lens || activeTopic !== 'All')) {
      // The English sentences below are not in any word file: the filters' own names are, in
      // every language, so the line says those (28 Dec 2026).
      const pick = sel => (document.getElementById(sel)?.selectedOptions[0]?.textContent || '').replace(/\s*\(\d+\)$/, '').trim();
      text = n + ' ' + noun + ' matching ' + [lens && pick('wire-lens-select'), activeTopic !== 'All' && pick('wire-topic-select')].filter(Boolean).join(' \u00b7 ');
    } else if (lens) {
      text = n + ' of ' + s.stories + ' stories affect ' + lensWho +
        (activeTopic !== 'All' ? ' in ' + activeTopic : '') + ' today';
    } else if (activeTopic !== 'All') {
      text = n + ' ' + noun + ' in ' + activeTopic;
    } else {
      // One line on a phone, where the outlets pushed it onto a second.
      text = matchMedia('(max-width: 560px)').matches ? s.stories + ' stories · ' + s.countries + ' countries'
        : s.stories + ' stories from ' + s.outlets + ' outlets across ' + s.countries + ' countries';
    }
    trustEl.textContent = text;
  }
  function storyLine(item, index){
    return (index + 1) + '. ' + item.country + ' - ' + item.title + '\n' +
      (item.why ? '   Why it matters: ' + item.why + '\n' : '') +
      (item.source ? '   Source: ' + item.source + '\n' : '');
  }
  function dailyBriefText(items){
    const date = latestBriefDate() || new Date().toISOString().slice(0, 10);
    return ['The African Street Journal - today\'s headlines', date, '']
      .concat(items.slice(0, 12).map(storyLine))
      .join('\n')
      .trim();
  }
  function countryOptions(){
    return Object.entries(COUNTRY_INFO)
      .sort((a, b) => a[1].name.localeCompare(b[1].name))
      .map(([code, info]) => '<option value="' + code + '">' + escapeHtml(info.name) + '</option>')
      .join('');
  }
  // The reader's last three countries, kept on this device.
  const COMPARE_KEY = 'asj:compare:v1';
  // A shared comparison: /?compare=ng,ke,za&lens=investors#/wire opens the Wire with
  // these countries compared, read for that audience. The address follows the panel
  // while it is open, so copying it from the browser shares the same view.
  let pendingCompare = null;
  (function readSharedCompare(){
    try {
      const params = new URLSearchParams(location.search);
      if (!params.has('compare')) return;
      const codes = String(params.get('compare') || '').toLowerCase().split(/[\s,;|+-]+/)
        .filter((c, i, all) => COUNTRY_INFO[c] && all.indexOf(c) === i).slice(0, 3);
      if (codes.length < 2) return;
      pendingCompare = codes;
      const lens = params.get('lens');
      if (lens && normalizeStoryLens(lens) !== activeStoryLens) setStoryLens(lens, { syncSignals: false });
    } catch {}
  }());
  function compareCodes(){
    const seen = new Set();
    return compareSelects.map(s => s.value).filter(c => c && COUNTRY_INFO[c] && !seen.has(c) && seen.add(c));
  }
  function compareShareUrl(){
    const url = new URL(location.origin + '/');
    url.searchParams.set('compare', compareCodes().join(','));
    const lens = normalizeStoryLens(activeStoryLens);
    if (lens !== 'general') url.searchParams.set('lens', lens);
    return url.origin + '/?' + url.searchParams.toString().replace(/%2C/gi, ',') + '#/wire';
  }
  function syncCompareUrl(){
    try {
      const url = new URL(location.href);
      const on = compareOpen && view.classList.contains('open') && compareCodes().length >= 2;
      if (on) {
        url.searchParams.set('compare', compareCodes().join(','));
        const lens = normalizeStoryLens(activeStoryLens);
        if (lens !== 'general') url.searchParams.set('lens', lens); else url.searchParams.delete('lens');
      } else {
        if (!url.searchParams.has('compare')) return;
        url.searchParams.delete('compare'); url.searchParams.delete('lens');
      }
      const next = url.pathname + (url.searchParams.toString() ? '?' + url.searchParams.toString().replace(/%2C/gi, ',') : '') + url.hash;
      if (next !== location.pathname + location.search + location.hash) history.replaceState(history.state, '', next);
    } catch {}
  }
  function populateCompare(){
    if (!compareSelects.length) return;
    let saved = [];
    try { saved = JSON.parse(localStorage.getItem(COMPARE_KEY) || '[]'); } catch {}
    const shared = pendingCompare;
    pendingCompare = null;
    const defaults = shared ? shared.concat(shared.length < 3 ? [''] : []) : Array.isArray(saved) && saved.length >= 2 ? saved : ['ng','ke','za'];
    const options = countryOptions();
    compareSelects.forEach((select, index) => {
      // The third slot can be left empty, for a straight two-country comparison.
      if (!select.options.length) select.innerHTML = (index === 2 ? '<option value="">+ Add a country</option>' : '') + options;
      const want = defaults[index];
      select.value = want === '' || COUNTRY_INFO[want] ? want : (['ng','ke','za'][index] || '');
    });
    renderCompare();
    setCompareOpen(!!shared);
  }
  function compareNames(){
    return compareSelects.map(select => COUNTRY_INFO[select.value]?.name).filter(Boolean);
  }
  function updateCompareSummary(){
    if (!compareSummary) return;
    const names = compareNames();
    compareSummary.textContent = compareOpen && names.length ? names.slice(0, 3).join(' / ') : '';
  }
  function setMobileActionsOpen(open){
    mobileActionsOpen = !!open;
    actionsEl?.classList.toggle('mobile-open', mobileActionsOpen);
    mobileActionsToggle?.setAttribute('aria-expanded', String(mobileActionsOpen));
  }
  function setCompareOpen(open){
    compareOpen = !!open;
    if (compareBody) compareBody.hidden = !compareOpen;
    if (compareToggle) compareToggle.setAttribute('aria-expanded', String(compareOpen));
    if (compareOpen) renderCompare();
    updateCompareSummary();
    syncCompareUrl();
  }
  /* Compare countries, v2. Until Nov 2026 this was a five-row table: GDP, growth, the
     currency code, a count of outlets and an unclickable headline. Now the figures follow
     the Wire's "Reading for" pick, each one is drawn as bars on a shared scale with the
     median of the African countries that report it marked, the year it is from beside
     it, and each country's top stories open in the reader. */
  const COMPARE_SETS = {
    general:   ['pop', 'gdp', 'growth', 'inflation', 'fx', 'index', 'internet', 'electricity'],
    farmers:   ['season', 'food', 'topExport', 'agJobs', 'agShare', 'cerealYield', 'undernourished', 'agLand'],
    investors: ['index', 'fx', 'growth', 'inflation', 'fdi', 'exports', 'unemployment', 'extDebt'],
    diaspora:  ['fx', 'remitCost', 'remitUsd', 'remitGdp', 'inflation', 'internet', 'electricity']
  };
  const COMPARE_FACTS_ASKED = new Set();
  const COMPARE_LENS_LABEL = { general: 'all readers', farmers: 'farmers', investors: 'investors', diaspora: 'the diaspora' };
  const compactCount = n => n >= 1e9 ? (n / 1e9).toFixed(2) + 'B' : n >= 1e6 ? (n / 1e6).toFixed(n >= 1e8 ? 0 : 1) + 'M' : Math.round(n / 1e3) + 'k';
  const isoDay = s => { const t = Date.parse(String(s || '')); return Number.isFinite(t) ? new Date(t).toLocaleDateString('en-GB', { day: 'numeric', month: 'short', timeZone: 'UTC' }) : ''; };
  // One figure for one country: { v: number for the bars or null, text, note, cls }.
  function compareFigure(key, code){
    const info = COUNTRY_INFO[code] || {};
    if (FACT_DEFS[key]) {
      const f = countryFact(code, key);
      return f ? { v: f.v, text: formatFactValue(FACT_DEFS[key].fmt, f.v), note: String(f.y) } : { v: null, text: 'Not reported', note: '' };
    }
    if (key === 'pop') {
      return Number.isFinite(info.pop) ? { v: livePopulation(info.pop, info.gr || 0), text: compactCount(livePopulation(info.pop, info.gr || 0)), note: 'today' } : { v: null, text: 'Not reported', note: '' };
    }
    if (key === 'gdp') {
      const wb = WORLD_BANK_ECONOMY[code];
      // A figure too old for our own fact tiles is shown with its year but gets no bar:
      // Eritrea's is from 2011, and the bar set it beside the others' 2025.
      const dated = wb?.gdpYear && new Date().getFullYear() - wb.gdpYear > FACT_MAX_AGE;
      return Number.isFinite(wb?.gdp) ? { v: dated ? null : wb.gdp, text: formatBillions(wb.gdp), note: String(wb.gdpYear || '') } : { v: null, text: 'Not reported', note: '' };
    }
    if (key === 'fx') {
      const ccy = investorForCountry(code, info).currency;
      const rate = (window.__FX || {})[ccy];
      return Number.isFinite(rate) ? { v: null, text: formatFxRate(rate) + ' ' + ccy, note: isoDay(window.__FX_AT) } : { v: null, text: ccy ? 'No rate for ' + ccy : 'No currency', note: '' };
    }
    if (key === 'index') {
      const idx = indexForCountry(code);
      if (!idx) return { v: null, text: 'No exchange index', note: '' };
      const pct = Number.isFinite(idx.changePct) ? idx.changePct : null;
      const stale = marketAgeDays(idx.date) > 7;
      return { v: pct, signed: true, text: pct === null ? 'No day move' : (pct > 0 ? '+' : '') + pct + '%', note: idx.label + (stale ? ', stale ' : ' ') + isoDay(idx.date) };
    }
    if (key === 'food') {
      const food = countryFacts(code)?.food;
      const changes = (food?.items || []).map(foodPriceChange).filter(c => c !== null).sort((a, b) => a - b);
      // No year-earlier price (23 countries in Nov 2026): today's price of the first food.
      const first = (food?.items || [])[0];
      if (!changes.length) return first
        ? { v: null, text: first.commodity + ' ' + (first.currency === 'SLL' ? 'SLE ' + Math.round(first.price / 1000) : first.currency + ' ' + Math.round(first.price).toLocaleString('en-US')),
            note: 'per ' + String(first.unit || '').toLowerCase() + ', no year-ago price' }
        : { v: null, text: 'No WFP prices', note: '' };
      const m = changes[Math.floor((changes.length - 1) / 2)] / 2 + changes[Math.ceil((changes.length - 1) / 2)] / 2;
      return { v: m, signed: true, text: (m > 0 ? '+' : '') + Math.round(m) + '%', note: changes.length + ' food' + (changes.length > 1 ? 's' : '') + ', ' + String(food.date || '').slice(0, 7) };
    }
    if (key === 'topExport') {
      const top = (countryFacts(code)?.farm?.items || [])[0];
      return top ? { v: top.usd, text: top.label + ' ' + formatFactValue('usd', top.usd), note: '2022-24' } : { v: null, text: 'Not published', note: '' };
    }
    if (key === 'season') {
      const s = seasonGlanceItem(code);
      return { v: null, text: s.value, note: s.sub.replace(/,\s*\w+$/, '') };
    }
    return { v: null, text: '—', note: '' };
  }
  const COMPARE_META = {
    pop: { label: 'Population', sub: 'estimate for today' },
    gdp: { label: 'GDP', sub: 'US dollars, World Bank' },
    fx: { label: '$1 buys', sub: 'reference rate, updated daily' },
    index: { label: 'Stock market, last session', sub: 'main index, day move' },
    food: { label: 'Food prices', sub: 'median change on a year, WFP' },
    topExport: { label: 'Top farm export', sub: 'a year, FAOSTAT' },
    season: { label: 'This month', sub: 'season calendar, FAO' }
  };
  /* 27 Dec 2026: one table, not eight cards. Each country is named once, over its column, so
     a figure is a line to read across: the owner found the cards too much to take in. On a
     laptop the columns stand under their own pickers. */
  function compareLine(key, countries){
    if (window.ASJ_LOAD_WORDS) window.ASJ_LOAD_WORDS();
    const def = FACT_DEFS[key];
    const meta = COMPARE_META[key] || { label: def?.label || key, sub: (def?.sub || '') + ', World Bank' };
    const figs = countries.map(c => compareFigure(key, c.code));
    const median = def ? africaMedian(key) : null;
    const nums = figs.map(f => f.v).filter(Number.isFinite);
    const bars = nums.length > 0;
    let lo = 0, hi = 0;
    if (bars) {
      lo = Math.min(0, ...nums, Number.isFinite(median) ? median : 0);
      hi = Math.max(0, ...nums, Number.isFinite(median) ? median : 0);
    }
    const span = hi - lo || 1;
    const pos = x => ((x - lo) / span) * 100;
    // The year or date is said once, beside the figure's name, unless the countries differ.
    const notes = figs.map(f => f.note).filter(Boolean);
    const shared = notes.length && notes.every(n => n === notes[0]) ? notes[0] : '';
    const cells = countries.map((c, i) => {
      const f = figs[i];
      const bar = !bars ? '' : '<span class="cmp-track" aria-hidden="true">' +
        (Number.isFinite(f.v) ? '<b style="left:' + Math.min(pos(0), pos(f.v)).toFixed(1) + '%;width:' + Math.max(0.8, Math.abs(pos(f.v) - pos(0))).toFixed(1) + '%"></b>' : '') +
        (Number.isFinite(median) ? '<em style="left:' + pos(median).toFixed(1) + '%"></em>' : '') + '</span>';
      const tone = f.signed && Number.isFinite(f.v) ? (f.v > 0 ? ' is-up' : f.v < 0 ? ' is-down' : '') : '';
      return '<div class="cmp-cell cmp-c' + c.slot + (Number.isFinite(f.v) || !bars ? '' : ' is-missing') + '" role="cell">' +
        '<span class="cmp-val' + tone + '">' + escapeHtml(f.text) + '</span>' + bar +
        (f.note && !shared ? '<small>' + escapeHtml(f.note) + '</small>' : '') + '</div>';
    }).join('');
    return '<div class="cmp-line" role="row"><div class="cmp-what" role="rowheader" dir="auto"><b>' + escapeHtml(meta.label) + '</b><small>' + escapeHtml(meta.sub) + '</small>' +
      (shared && key !== 'pop' ? '<small>' + escapeHtml(shared) + '</small>' : '') +
      (Number.isFinite(median) ? '<span class="cmp-median"><em aria-hidden="true"></em>Africa median ' + escapeHtml(formatFactValue(def.fmt, median)) + '</span>' : '') +
    '</div>' + cells + '</div>';
  }
  function renderCompare(){
    if (!comparePanel || !compareSelects.length) return;
    const seen = new Set();
    const countries = [];
    compareSelects.forEach((select, slot) => {
      const code = select.value;
      select.closest('.cmp-slot')?.setAttribute('data-empty', code ? 'false' : 'true');
      if (!code || seen.has(code) || !COUNTRY_INFO[code]) return;
      seen.add(code);
      countries.push({ code, slot, name: COUNTRY_INFO[code].name });
    });
    try { localStorage.setItem(COMPARE_KEY, JSON.stringify(compareSelects.map(s => s.value))); } catch {}
    const lens = normalizeStoryLens(activeStoryLens);
    // Food prices and crop months live in each country's own facts file
    // (data/facts/<cc>.js), loaded when its page opens. Fetch them for the farmers' view.
    if (lens === 'farmers') {
      const need = countries.filter(c => !countryFacts(c.code)?.ports && !COMPARE_FACTS_ASKED.has(c.code));
      if (need.length) {
        need.forEach(c => COMPARE_FACTS_ASKED.add(c.code));
        Promise.all(need.map(c => new Promise(done => {
          const s = document.createElement('script');
          s.src = 'data/facts/' + c.code + '.js?v=' + (window.ASJ_ASSET_VERSION || '1');
          s.dataset.countryFacts = c.code;
          s.onload = s.onerror = () => done();
          document.head.appendChild(s);
        }))).then(() => { if (compareOpen) renderCompare(); });
      }
    }
    const news = countries.map(c => {
      // In the reader's lens order, so a farmer sees the two stories that matter to farmers.
      const stories = rankStoryEntries(AI_BRIEFS[c.code] || [], lens).filter(e => e.story && e.story.headline).slice(0, 2);
      return '<div class="cmp-news-col cmp-c' + c.slot + '"><h6><i aria-hidden="true"></i>' + escapeHtml(c.name) + '</h6>' +
        (stories.length ? stories.map(({ story: s, sourceIndex: rank }) => {
          const key = registerStory(s, { countryCode: c.code, country: c.name, published: s.published || AI_BRIEFS_DATES[c.code], rank });
          return '<button type="button" class="cmp-story" data-story-key="' + escapeHtml(key) + '">' + escapeHtml(s.headline) + '</button>';
        }).join('') : '<p class="cmp-none">No story in this edition.</p>') +
        '<button type="button" class="cmp-open" data-open-country="' + c.code + '">Open the ' + escapeHtml(c.name) + ' file <span aria-hidden="true">&rarr;</span></button>' +
      '</div>';
    }).join('');
    comparePanel.innerHTML = countries.length < 2
      ? '<p class="cmp-empty">Pick two different countries to compare.</p>'
      : '<div class="cmp-table" role="table" aria-label="Compare countries" style="--cols:' + countries.length + '">' +
        '<div class="cmp-head" role="row"><span role="columnheader"></span>' + countries.map(c => '<span class="cmp-name cmp-c' + c.slot + '" role="columnheader"><i aria-hidden="true"></i>' + escapeHtml(c.name) + '</span>').join('') + '</div>' +
        (COMPARE_SETS[lens] || COMPARE_SETS.general).map(key => compareLine(key, countries)).join('') + '</div>' +
        '<div class="cmp-share-row"><p class="cmp-intro">Figures for ' + escapeHtml(COMPARE_LENS_LABEL[lens] || 'all readers') + ', following Reading for. Bars share one scale from zero; <em aria-hidden="true"></em> marks the median of the African countries that report the figure.</p><button type="button" class="cmp-share" id="cmp-share"><svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path d="M12 3v12M7 8l5-5 5 5M5 13v6a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-6"/></svg><span>Share this comparison</span></button><span class="cmp-share-status" role="status" aria-live="polite"></span></div>' +
        '<h5 class="cmp-news-head">' + (lens === 'general' ? 'Top stories today' : 'Top stories for ' + escapeHtml(COMPARE_LENS_LABEL[lens])) + '</h5><div class="cmp-news">' + news + '</div>';
    updateCompareSummary();
    syncCompareUrl();
  }
  // The flag beside each story. In data-saver mode (window.ASJ_SAVE_DATA) the Wire would
  // fetch up to 55 flag images; the country code in text costs nothing and the country
  // name is written out beside it anyway.
  function wireFlagMarkup(cc){
    if (window.ASJ_SAVE_DATA) return '<span class="wire-item-flag wire-item-code" aria-hidden="true">' + escapeHtml(String(cc || '').toUpperCase()) + '</span>';
    return '<img class="wire-item-flag" src="https://flagcdn.com/w80/' + cc + '.png" alt="" loading="lazy" onerror="this.style.visibility=\'hidden\'">';
  }
  // A story in the list. Country first: on a 55-country paper that is what a reader
  // scans for, and the old kicker led with the topic, so "News" and "Politics" were the
  // first word of most lines. The outlet moves under the headline with the time, where
  // it reads as attribution instead of a third tag.
  function itemMarkup(it){
    const when = relativeDateLabel(it.date);
    const meta = [it.source, when].filter(Boolean).map(escapeHtml).join(' \u00b7 ');
    return '<button class="wire-item' + (isStoryReadKey(it.storyKey) ? ' is-read' : '') + '" type="button" data-story-key="'+escapeHtml(it.storyKey)+'">' +
      wireFlagMarkup(it.cc) +
      '<div class="wire-item-body">' +
        '<div class="wire-item-kicker">' +
          '<span class="wire-item-country">'+escapeHtml(it.country)+'</span>' + topicKicker(it.type) +
        '</div>' +
        '<div class="wire-item-title">'+escapeHtml(it.title)+'</div>' +
        (it.summary?'<div class="wire-item-sum">'+escapeHtml(it.summary)+'</div>':'') +
        (meta ? '<div class="wire-item-meta">' + meta + '</div>' : '') +
      '</div>' +
    '</button>';
  }
  function heroMarkup(it){
    const lensLead = activeStoryLens === 'general' ? 'Lead story' : 'Top for ' + ({ farmers:'farmers', investors:'investors', diaspora:'the diaspora' }[activeStoryLens] || 'you');
    const when = relativeDateLabel(it.date);
    const meta = [it.source, when].filter(Boolean).map(escapeHtml).join(' \u00b7 ');
    return '<button class="wire-hero' + (isStoryReadKey(it.storyKey) ? ' is-read' : '') + '" type="button" data-story-key="'+escapeHtml(it.storyKey)+'">' +
      '<div class="wire-hero-kicker"><span class="wire-hero-lead">' + escapeHtml(lensLead) + '</span><span class="dot"></span>' +
        wireFlagMarkup(it.cc) +
        '<span class="wire-item-country">'+escapeHtml(it.country)+'</span>' + topicKicker(it.type) + '</div>' +
      '<div class="wire-hero-title">'+escapeHtml(it.title)+'</div>' +
      (it.summary?'<div class="wire-hero-sum">'+escapeHtml(it.summary)+'</div>':'') +
      (meta ? '<div class="wire-item-meta">' + meta + '</div>' : '') +
    '</button>';
  }
  function loadMoreMarkup(total, shown){
    if (shown >= total) return '';
    return '<div class="wire-load-wrap"><button class="wire-load-more" type="button" data-wire-load-more>Load more <span>' +
      Math.min(60, total - shown) + '</span></button></div>';
  }
  // "Did you mean “inflation”?" under a search that found nothing, or not every word.
  function spellingMarkup(found){
    if (!query.trim() || (found && !searchLoose)) return '';
    // "Kenya", not "kenya".
    const better = nearestSpelling(INDEX, query).split(' ').map(w => countryNamesForSearch().some(x => x.n === w) ? w[0].toUpperCase() + w.slice(1) : w).join(' ');
    return better ? '<div class="wire-spelling"><button type="button" data-wire-spelling="' + escapeHtml(better) + '">Did you mean \u201c' + escapeHtml(better) + '\u201d?</button></div>' : '';
  }
  // "fresh" is a list seen from its top, after a tap: the rows a screen holds go up at once
  // and the others join after the first picture. A list being read is always drawn whole.
  function renderResults(fresh = false){
    if (!INDEX.length){ activeWireStoryKeys = []; updateResultCount([]); resultsEl.innerHTML = '<div class="wire-empty">No edition has been published yet.</div>'; return; }
    const items = filtered();
    activeWireStoryKeys = items.map(item => item.storyKey);
    updateResultCount(items);
    if (!items.length){
      // Say which of the two it is. "No headlines match your search" over an empty
      // Farmer tab reads as a broken filter; the truth is that the desk filed nothing
      // for farmers today, and a reader is owed that rather than left guessing.
      const lensName = STORY_LENS_LABELS[activeStoryLens];
      const emptyCopy = (activeStoryLens !== 'general' && !query.trim())
        ? 'Nothing in today\'s edition affects ' + escapeHtml({ farmers:'farmers', investors:'investors', diaspora:'the diaspora' }[activeStoryLens] || lensName.toLowerCase()) + (activeTopic !== 'All' ? ' under ' + escapeHtml(activeTopic) : '') +
          '. Switch to All readers for the full edition.'
        : '';
      // A search that finds nothing today says so in the line above, and looks further back.
      resultsEl.innerHTML = (emptyCopy ? '<div class="wire-empty">' + emptyCopy + '</div>' : '') + spellingMarkup(false) + '<div id="wire-older"></div>';
      renderOlder();
      return;
    }
    const frontPage = (activeTopic==='All' && !query.trim());
    // The lead slot goes to the best story the desk filed FOR THIS EDITION. Sorting by
    // score alone once put a 21 August brief at the top of the 28 August paper, which is
    // the one thing a daily cannot do. If every story is old - a desk that has not run -
    // the best of them still leads, because a front page with nothing on it is worse.
    const hero = frontPage ? (items.find(it => !isBeforeEdition(it.date)) || items[0]) : null;
    // Remove the hero by identity, not by position: it is no longer guaranteed to be
    // items[0], and slicing blindly would both duplicate it and drop the story it skipped.
    const list = hero ? items.filter(it => it !== hero) : items;
    const visible = list.slice(0, visibleCount);
    const now = fresh ? visible.slice(0, 20) : visible;
    // A lead, then one list. There used to be a lead, a three-column "Highlights" grid of
    // six, a "What changed" box and THEN the list - four layouts to read through before
    // the paper settled into one. The six best stories are simply the top of the list.
    resultsEl.innerHTML =
      spellingMarkup(true) +
      (hero ? heroMarkup(hero) : '') +
      (frontPage ? movementMarkup(items) : '') +
      '<div class="wire-list">' + now.map(itemMarkup).join('') + '</div>' +
      loadMoreMarkup(list.length, visible.length) +
      // Mount point for the sign-up, after the reader has had the front page.
      (frontPage ? '' : '<div id="wire-older"></div>');
    if (now.length < visible.length) {
      const rows = resultsEl.querySelector('.wire-list');
      afterPaint(() => { if (rows.isConnected) rows.insertAdjacentHTML('beforeend', visible.slice(now.length).map(itemMarkup).join('')); });
    }
    renderOlder();
  }
  // Under today's results: the same search over the editions before it. The last four weeks
  // load by themselves once the reader stops typing; further back is a tap. In data-saver
  // mode everything is a tap.
  let olderShown = 12, olderTimer = 0, olderFailed = false;
  const olderWanted = () => query.trim().length >= 2 && !editionDate && activeStoryLens === 'general';
  function olderMarkup(it){
    return '<a class="wire-item" href="' + escapeHtml(it.url) + '">' + wireFlagMarkup(it.cc) +
      '<div class="wire-item-body"><div class="wire-item-kicker"><span class="wire-item-country">' + escapeHtml(it.country) + '</span>' + topicKicker(it.type) + '</div>' +
      '<div class="wire-item-title"' + (it.en ? IN_ENGLISH : '') + '>' + escapeHtml(it.title) + '</div>' +
      (it.date ? '<div class="wire-item-meta">' + escapeHtml(formatShortDate(it.date + 'T12:00:00Z')) + '</div>' : '') + '</div></a>';
  }
  function renderOlder(){
    const el = document.getElementById('wire-older');
    if (!el) return;
    if (!olderWanted()) { el.innerHTML = ''; return; }
    const pool = activeTopic === 'All' ? OLDER.rows : OLDER.rows.filter(it => it.type === activeTopic);
    const list = OLDER.next ? searchStories(pool, query, true).items : [];
    // The word is right after all: earlier stories have it.
    if (list.length) document.querySelector('.wire-spelling')?.remove();
    const more = list.length > olderShown;
    const button = (what, label) => '<div class="wire-load-wrap"><button class="wire-load-more" type="button" data-wire-older="' + what + '">' + label + '</button></div>';
    if (OLDER.weeks && !OLDER.weeks.length) { el.innerHTML = ''; return; }
    el.innerHTML = '<h3 class="wire-older-head">Earlier stories</h3>' +
      '<div class="wire-list">' + list.slice(0, olderShown).map(olderMarkup).join('') + '</div>' +
      (OLDER.busy ? '<p class="wire-older-note" role="status">Searching earlier editions\u2026</p>'
        : olderFailed ? '<p class="wire-older-note" role="status">Earlier stories did not load.</p>' + button('back', 'Try again')
        : more ? button('more', 'Load more')
        : olderLeft() ? (OLDER.next && !list.length ? '<p class="wire-older-note" role="status">Nothing in the last few weeks.</p>' : '') + button('back', 'Search further back')
        : !list.length ? '<p class="wire-older-note" role="status">No earlier story matches.</p>' : '');
  }
  function searchBack(weeks){
    olderFailed = false;
    const loading = loadOlderStories(weeks).catch(() => { olderFailed = true; });
    renderOlder();
    // After loadOlderStories has marked itself done.
    loading.then(() => setTimeout(renderOlder, 0));
  }
  function openWire(topic, opts = {}){
    editionDate = null; editionBriefs = null; populateEditions();
    INDEX = buildIndex(); activeTopic = topic||'All'; query=''; visibleCount = 60; searchInput.value='';
    const dateEl = document.getElementById('wire-date');
    const briefDate = latestBriefDate();
    if (dateEl) dateEl.textContent = briefDate ? 'Updated ' + formatShortDate(briefDate + 'T00:00:00Z') : 'Edition pending';
    wireLastFocus = document.activeElement;
    previousSnapshot = readWireSnapshot();
    setMobileActionsOpen(false);
    updateStoryLensControls(); renderTopics(); renderTrust(); populateCompare(); renderResults(true);
    resultsEl.scrollTop = 0;
    if (!editionDate) saveWireSnapshot(INDEX);
    view.classList.add('open'); document.body.style.overflow='hidden'; syncCompareUrl();
    updateOverlayAccessibility();
    syncRoute();
    mountWireListen();
    // Search from the front page: focus now, inside the tap. iOS Safari raises the
    // keyboard only for a focus() made while handling the user's gesture; one made in a
    // timer afterwards puts the caret in the box and leaves the keyboard down.
    if (opts.focusSearch) {
      try { searchInput.focus({ preventScroll: true }); } catch { searchInput.focus(); }
      return;
    }
    setTimeout(() => {
      if (window.matchMedia('(max-width:720px)').matches) closeBtn.focus();
      else searchInput.focus();
    }, 60);
  }
  function closeWire(){
    // The wire is closing under the reader, so drop our history entry with it rather
    // than leaving a Back that reopens a story over a page the reader has left.
    if (storyReader?.classList.contains('open')) requestCloseStoryReader();
    hearMoved();
    view.classList.remove('open');
    syncCompareUrl();
    if (!document.getElementById('country-view').classList.contains('open')) document.body.style.overflow='';
    updateOverlayAccessibility();
    if (wireLastFocus && wireLastFocus.focus) wireLastFocus.focus();
    if (isTouchLikePointer()) resumeCityTicker();
    syncRoute();
  }
  window.__wireOpen = openWire;
  window.__wireClose = closeWire;
  document.addEventListener('fx-ready', () => { if (compareOpen && view.classList.contains('open')) renderCompare(); });
  // A shared comparison link with no #/wire in it (some apps drop the fragment).
  if (pendingCompare) setTimeout(() => { if (pendingCompare && !view.classList.contains('open')) openWire('All'); }, 0);
  // The wire's index carries a folded search haystack built from whatever the story had
  // at the time. Built before the prose arrived, it holds headlines and deks only, and
  // full-text search would keep quietly missing until the next open. Rebuild in place.
  window.addEventListener('asj:full-loaded', () => {
    if (!INDEX.length) return;
    INDEX = buildIndex();
    if (view.classList.contains('open')) renderResults();
  });
  // Past editions: a journal keeps a record. The daily pipeline archives each edition to
  // data/archive/YYYY-MM-DD.js; this picker loads one and re-renders the wire from it.
  const editionSel = document.getElementById('wire-edition');
  function populateEditions(){
    if (!editionSel) return;
    const dates = Array.isArray(window.UNITED_AFRICA_ARCHIVE_INDEX) ? window.UNITED_AFRICA_ARCHIVE_INDEX : [];
    const currentDate = latestBriefDate();
    const pastDates = dates.filter(date => date && date !== currentDate);
    if (editionPick) editionPick.hidden = !pastDates.length;
    if (!pastDates.length) { editionSel.hidden = true; return; }
    editionSel.hidden = false;
    editionSel.innerHTML = '<option value="">Latest edition</option>' + pastDates.map(d => '<option value="' + escapeHtml(d) + '">' + escapeHtml(d) + '</option>').join('');
    editionSel.value = editionDate || '';
  }
  function applyEdition(){
    INDEX = buildIndex();
    visibleCount = 60;
    const dateEl = document.getElementById('wire-date');
    const d = editionDate || latestBriefDate();
    if (dateEl) dateEl.textContent = d ? (editionDate ? 'Edition · ' : 'Latest available · ') + formatShortDate(d + 'T00:00:00Z') : 'Edition pending';
    renderTopics(); renderTrust(); renderResults();
  }
  editionSel?.addEventListener('change', () => {
    setMobileActionsOpen(false);
    const day = editionSel.value;
    if (!day) { editionDate = null; editionBriefs = null; applyEdition(); return; }
    if (editionCache[day]) { editionDate = day; editionBriefs = editionCache[day]; applyEdition(); return; }
    const loader = document.createElement('script');
    loader.src = 'data/archive/' + encodeURIComponent(day) + '.js';
    loader.onload = () => {
      const dayData = window.__ASJ_ARCHIVE_DAY;
      if (dayData && dayData.byCountry) {
        hydrateBriefs(dayData.byCountry);
        editionCache[day] = dayData.byCountry;
        editionDate = day; editionBriefs = dayData.byCountry;
        applyEdition();
      } else { editionSel.value = editionDate || ''; }
    };
    loader.onerror = () => { editionSel.value = editionDate || ''; };
    document.head.appendChild(loader);
  });
  entries.forEach(button => button.addEventListener('click', () => openWire('All')));
  closeBtn.addEventListener('click', closeWire);
  mobileActionsToggle?.addEventListener('click', () => setMobileActionsOpen(!mobileActionsOpen));
  // A menu that stays open after you have used it, or that only closes from its own
  // button, sits over the headlines. Close it on an outside click, on Escape, and as
  // soon as one of its actions is chosen.
  document.addEventListener('click', e => {
    if (!mobileActionsOpen) return;
    if (e.target.closest('.wire-more')) return;
    setMobileActionsOpen(false);
  });
  actionsEl?.addEventListener('click', e => {
    if (e.target.closest('.wire-action')) setTimeout(() => setMobileActionsOpen(false), 0);
  });
  view.addEventListener('keydown', e => {
    if (e.key === 'Escape' && mobileActionsOpen) {
      e.stopPropagation();
      setMobileActionsOpen(false);
      mobileActionsToggle?.focus();
    }
  }, true);
  compareToggle?.addEventListener('click', () => setCompareOpen(!compareOpen));
  compareSelects.forEach(select => select.addEventListener('change', renderCompare));
  comparePanel?.addEventListener('click', async event => {
    const shareButton = event.target.closest('#cmp-share');
    if (shareButton) {
      const url = compareShareUrl();
      const names = compareNames();
      const title = names.join(', ').replace(/, ([^,]*)$/, ' and $1') + ' compared';
      const status = comparePanel.querySelector('.cmp-share-status');
      const say = text => { if (status) { status.textContent = text; setTimeout(() => { if (status.isConnected) status.textContent = ''; }, 2600); } };
      if (navigator.share && isTouchLikePointer()) {
        try { await navigator.share({ title: title + ' | The African Street Journal', text: title + ' on The African Street Journal', url }); return; } catch (e) { if (e && e.name === 'AbortError') return; }
      }
      const ok = await copyPlainText(url);
      say(ok ? 'Link copied. Paste it into a WhatsApp chat, or anywhere else.' : url);
      return;
    }
    const story = event.target.closest('[data-story-key]');
    if (story) { openRegisteredStory(story.dataset.storyKey, story); return; }
    const button = event.target.closest('[data-open-country]');
    if (!button) return;
    const code = button.dataset.openCountry;
    closeWire();
    window.setTimeout(() => openCountry(code, entry || canvas), 80);
  });
  copyBtn?.addEventListener('click', async event => {
    const ok = await copyPlainText(dailyBriefText(filtered()));
    pulseButtonLabel(event.currentTarget, ok ? 'Copied' : 'Could not copy');
  });
  shareBtn?.addEventListener('click', async event => {
    const text = dailyBriefText(filtered());
    if (navigator.share) {
      try {
        await navigator.share({ title: 'The African Street Journal', text });
        pulseButtonLabel(event.currentTarget, 'Shared');
        return;
      } catch {}
    }
    const ok = await copyPlainText(text);
    pulseButtonLabel(event.currentTarget, ok ? 'Copied' : 'Could not share');
  });
  topicSelect?.addEventListener('change', () => {
    activeTopic = topicSelect.value || 'All';
    visibleCount = 60;
    renderResults(true);
    resultsEl.scrollTop = 0;
  });
  // The audience select drives the same setStoryLens() the country page's lens buttons
  // do, so the choice follows the reader between the Wire and a country, and is saved.
  lensSelect?.addEventListener('change', () => setStoryLens(lensSelect.value || 'general'));
  window.addEventListener('asj:lenschange', () => {
    if (!view.classList.contains('open')) return;
    if (compareOpen) renderCompare();
    INDEX = buildIndex();
    visibleCount = 60;
    renderTopics(); renderTrust(); renderResults(true);
    resultsEl.scrollTop = 0;
  });
  // The index is made while the keyboard comes up, not with the first letter.
  searchInput.addEventListener('focus', () => afterPaint(() => INDEX.forEach(it => it.hay + it.head)));
  searchInput.addEventListener('input', ()=>{
    query = searchInput.value; visibleCount = 60; olderShown = 12; renderResults(true); resultsEl.scrollTop = 0;
    clearTimeout(olderTimer);
    if (!OLDER.next && !window.ASJ_SAVE_DATA && olderWanted() && query.trim().length >= 3) olderTimer = setTimeout(() => { if (olderWanted() && !OLDER.next) searchBack(4); }, 450);
    // Data saver skips the prose download; a reader who searches has asked for it, and
    // without it search sees only headlines and deks. The index rebuilds on arrival.
    if (window.ASJ_SAVE_DATA && query.trim().length >= 3 && window.ASJ_LOAD_FULL) window.ASJ_LOAD_FULL();
  });
  resultsEl.addEventListener('click', event => {
    const loadMore = event.target.closest('[data-wire-load-more]');
    if (loadMore) {
      const scrollTop = resultsEl.scrollTop;
      visibleCount += 60;
      renderResults();
      resultsEl.scrollTop = scrollTop;
      return;
    }
    const spelling = event.target.closest('[data-wire-spelling]');
    if (spelling) {
      searchInput.value = spelling.dataset.wireSpelling;
      searchInput.dispatchEvent(new Event('input', { bubbles: true }));
      resultsEl.scrollTop = 0;
      return;
    }
    const older = event.target.closest('[data-wire-older]');
    if (older) {
      if (older.dataset.wireOlder === 'more') { olderShown += 30; renderOlder(); }
      else searchBack(OLDER.next ? 6 : 4);
      return;
    }
    const storyButton = event.target.closest('[data-story-key]');
    if (storyButton) openRegisteredStory(storyButton.dataset.storyKey, storyButton);
  });
  document.addEventListener('keydown', e=>{
    if (e.key==='Escape' && view.classList.contains('open') && !storyReader?.classList.contains('open')) closeWire();
  });
  // Words inside a <select> are not reached by the page's translator.
  if (LANG && lensSelect) for (const o of lensSelect.options) o.textContent = mapLabel(o.textContent.trim());
  if (LANG && LANG.app && LANG.app['Search stories\u2026']) searchInput.placeholder = LANG.app['Search stories\u2026'];
  // "Search" in the menu. The caret goes in the box inside the tap, so a phone's keyboard opens.
  document.querySelectorAll('[data-menu-search]').forEach(link => link.addEventListener('click', event => {
    event.preventDefault();
    const menu = event.currentTarget.closest('details');
    if (menu) menu.open = false;
    openWire('All', { focusSearch: true });
  }));
  const n = Object.values(AI_BRIEFS||{}).reduce((a,arr)=>a+arr.length,0);
  entryCounts.forEach(el => { el.textContent = n ? (n+' stories') : 'ASJ Wire'; });
})();

/* ── The front page on the landing screen ──────────────────────────────────
   A daily whose landing screen shows no journalism is a poster. The Wire already
   builds a proper front page, but it lived behind a button in the corner, so a
   stranger arriving from a search result or a shared link saw a map and a population
   counter and had to guess.
   These headlines fill the empty columns either side of the map on a wide screen and
   sit under the ticker on a phone. Ranking is the desk's own: same scores, same lens,
   so the landing page and the Wire never disagree about what today's lead is. */
(function renderHomeFront(){
  // The slider of top stories: beside the map on wide screens, under it on phones and
  // tablets. CSS shows one or the other; both are filled so a rotation or resize needs
  // no repaint. (The sign-up form mounts into #home-front-mobile, which no longer
  // exists: the landing screen stays news, not a form.)
  const slots = {
    side: document.getElementById('home-front-side'),
    top: document.getElementById('home-front-top')
  };
  if (!slots.side && !slots.top) return;

  function topStories(limit) {
    const out = [];
    for (const [code, list] of Object.entries(AI_BRIEFS || {})) {
      const info = COUNTRY_INFO[code];
      if (!info || !Array.isArray(list)) continue;
      list.forEach((story, rank) => {
        if (!story || !story.headline) return;
        out.push({
          code, story, rank,
          country: info.name,
          source: (Array.isArray(story.sources) && story.sources[0]?.name) || '',
          topic: story.topic || 'News',
          date: story.published || AI_BRIEFS_DATES[code] || AI_BRIEFS_AT || '',
          score: storyLensRank(story, 'general', rank),
          key: registerStory(story, { countryCode: code, country: info.name, published: story.published || AI_BRIEFS_DATES[code], rank })
        });
      });
    }
    out.sort((a, b) => b.score - a.score || a.rank - b.rank || a.country.localeCompare(b.country));
    // Same rule the Wire's lead slot uses: a story from a previous edition does not
    // lead today's paper unless there is nothing else.
    const fresh = out.filter(it => !isBeforeEdition(it.date));
    const ordered = fresh.length ? fresh.concat(out.filter(it => isBeforeEdition(it.date))) : out;
    // One story per country, so the front page reads as a continent rather than as
    // whichever country the ranker liked most that morning.
    const seen = new Set();
    const spread = [];
    // The countries the reader follows come first, with today's stories only. The site has
    // promised this since the Follow button arrived ("its latest stories lead your front
    // page on this device") and nothing did it (24 Dec 2026). Four at most, so the day's
    // biggest news always has a place.
    const followed = new Set(getWatchlist());
    if (followed.size) {
      for (const item of fresh) {
        if (spread.length >= Math.max(1, limit - 2)) break;
        if (!followed.has(item.code) || seen.has(item.code)) continue;
        seen.add(item.code);
        spread.push({ ...item, followed: true });
      }
    }
    for (const item of ordered) {
      if (seen.has(item.code)) continue;
      seen.add(item.code);
      spread.push(item);
      if (spread.length >= limit) break;
    }
    return spread;
  }

  // What a returning reader wants to know before anything else: is there anything new.
  // The Wire already computes this ("What Changed") but only once you have opened it,
  // which is the wrong order - the count is the reason to open it. The snapshot is the
  // same one the Wire writes, so the two can never disagree.
  function newSinceLastVisit(items) {
    let snapshot = null;
    try { snapshot = JSON.parse(localStorage.getItem('asj-wire-snapshot') || 'null'); } catch { return 0; }
    if (!snapshot || !Array.isArray(snapshot.keys)) return 0;
    const seen = new Set(snapshot.keys);
    let n = 0;
    for (const [code, list] of Object.entries(AI_BRIEFS || {})) {
      (list || []).forEach((story, rank) => {
        if (!story || !story.headline) return;
        if (!seen.has(code + ':' + rank + ':' + story.headline)) n++;
      });
    }
    return n;
  }

  function storyMarkup(item, isLead, opts = {}) {
    const dek = opts.dek === false ? '' : (item.story.dek || storyParagraphs(item.story)[0] || '');
    // A real link to the story's own page (4 Dec 2026), so a long press can copy or open
    // it and the page builder's copy of these blocks (build-home-front.ps1) is the same
    // element. A plain tap still opens the reader in place.
    const slug = /^[a-z0-9-]+$/.test(String(item.story.slug || '')) ? item.story.slug : '';
    const tag = slug ? 'a' : 'button';
    const how = slug ? ' href="/' + item.code + '/' + slug + '/"' : ' type="button"';
    return '<' + tag + ' class="home-story' + (isLead ? ' home-story--lead' : '') +
        (isStoryReadKey(item.key) ? ' is-read' : '') +
        '"' + how + ' data-home-story="' + escapeHtml(item.key) + '">' +
      '<span class="home-story-kicker">' +
        (isLead && opts.label ? '<span class="home-front-kicker-label">' + escapeHtml(opts.label) + '</span>' : '') +
        '<span>' + escapeHtml(item.country) + '</span>' +
        (shownTopic(item.topic) ? '<span>' + escapeHtml(item.topic) + '</span>' : '') +
        (item.source ? '<span class="home-story-src">' + escapeHtml(item.source) + '</span>' : '') +
      '</span>' +
      '<span class="home-story-title">' + escapeHtml(item.story.headline) + '</span>' +
      (isLead && dek ? '<span class="home-story-dek">' + escapeHtml(dek) + '</span>' : '') +
    '</' + tag + '>';
  }

  // The top stories slide past one at a time: in the card under the map on phones and
  // tablets, and in a wider card under it on computers, with the standfirst and two arrows
  // (24 Dec 2026, at the owner's request; computers had a column beside a small map).
  // Phones keep one screen; on computers the page scrolls past a big map to the card. Every slide
  // is laid out at once, so the card is as tall as its tallest slide and never jumps (the map is
  // fitted once). It moves on by itself every few seconds for one round and then rests on
  // the first story (DESIGN.md: motion always stops; it used to loop for as long as the
  // page was open). A swipe, a touch, the wheel or keyboard focus stops it at once, and
  // reduced motion keeps it still. Following component.gallery's carousel checklist
  // (Dec 2026): the dots are one button that shows the next story, for phones without
  // swipe and for keyboards, and a story off the card can't be tabbed to or read out.
  const SLIDES = 6;
  const ARROW = d => '<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path d="' + d + '"/></svg>';
  function fillSlider(el, items, opts = {}) {
    if (!el) return false;
    const n = items.length;
    const html = !n ? '' : '<div class="hf-track">' +
      items.map(item => storyMarkup(item, true, { label: item.followed ? 'You follow' : n > 1 ? 'Top stories' : 'Top story', dek: !!opts.dek })).join('') +
      '</div>' +
      (n > 1 ? '<button type="button" class="hf-dots">' + items.map((_, i) => '<i' + (i === 0 ? ' class="on"' : '') + '></i>').join('') + '</button>' : '') +
      (n > 1 && opts.arrows ? '<div class="hf-arrows"><button type="button" class="hf-prev">' + ARROW('M15 5l-7 7 7 7') + '</button>' +
        '<button type="button" class="hf-next">' + ARROW('M9 5l7 7-7 7') + '</button></div>' : '');
    // Nothing on the card has changed (the full stories arrived behind it): leave it alone,
    // so it never restarts in the middle of a slide.
    if (n && el.hfHtml === html && !el.hidden) return false;
    clearInterval(el.hfTimer);
    clearTimeout(el.hfLand);
    el.hfLand = 0;
    el.hfHtml = html;
    el.innerHTML = html;
    if (!n) { el.hidden = true; return false; }
    const wasHidden = el.hidden;
    el.hidden = false;
    const track = el.querySelector('.hf-track');
    const next = el.querySelector('.hf-dots');
    const dots = Array.from(el.querySelectorAll('.hf-dots i'));
    const slides = track ? Array.from(track.children) : [];
    if (track && next && dots.length > 1) {
      const reduce = !!window.matchMedia?.('(prefers-reduced-motion: reduce)').matches;
      // Right to left (the Arabic front page), scrollLeft runs from 0 down to minus.
      const sign = getComputedStyle(track).direction === 'rtl' ? -1 : 1;
      // Repainting the same six (a story marked read, the reader closed) keeps the reader's
      // place, and a card they have stopped stays stopped.
      const keys = items.map(item => item.key).join('|');
      const was = el.hfAt && el.hfAt.keys === keys ? el.hfAt : { keys, idx: 0, stopped: false, moves: 0 };
      el.hfAt = was;
      let idx = was.idx, stopped = was.stopped, moves = was.moves;
      const show = i => {
        idx = i;
        if (!el.hfLand) was.idx = i;
        dots.forEach((d, j) => d.classList.toggle('on', j === i));
        slides.forEach((s, j) => { if ('inert' in s) s.inert = j !== i; });
        const at = ' (' + (i + 1) + '/' + n + ')';
        [next, el.querySelector('.hf-next')].forEach(b => b?.setAttribute('aria-label', mapLabel('Next top story') + at));
        el.querySelector('.hf-prev')?.setAttribute('aria-label', mapLabel('Previous top story') + at);
        // The map marks the country of the story showing (setMapStory).
        if (track.offsetParent && items[i]) window.dispatchEvent(new CustomEvent('asj:front-story', { detail: { code: items[i].code } }));
      };
      const put = i => track.scrollTo({ left: sign * i * track.clientWidth, behavior: 'auto' });
      // A browser short of frames can drop a smooth scroll half-way: a second later the card
      // is put squarely on the story it was heading for.
      const go = i => {
        was.idx = i;
        clearTimeout(el.hfLand);
        el.hfLand = setTimeout(() => { el.hfLand = 0; put(i); }, 1000);
        track.scrollTo({ left: sign * i * track.clientWidth, behavior: reduce ? 'auto' : 'smooth' });
      };
      // A resize or a rotated phone changes the slide's width: stay squarely on the same story.
      if (window.ResizeObserver) new ResizeObserver(() => { if (!el.hfLand) put(idx); }).observe(track);
      const stop = () => {
        stopped = was.stopped = true;
        clearInterval(el.hfTimer);
        clearTimeout(el.hfLand);
        el.hfLand = 0;
      };
      show(idx);
      if (idx) put(idx);
      track.addEventListener('scroll', () => {
        const i = Math.round(Math.abs(track.scrollLeft) / Math.max(1, track.clientWidth));
        if (i !== idx && i >= 0 && i < n) show(i);
      }, { passive: true });
      ['pointerdown', 'touchstart', 'focusin'].forEach(t => el.addEventListener(t, stop, { passive: true }));
      // Scrolling the page with the mouse over the card is not touching the card: only a
      // sideways wheel stops it, and only a mouse that really moves on it holds it.
      el.addEventListener('wheel', e => { if (Math.abs(e.deltaX) > Math.abs(e.deltaY)) stop(); }, { passive: true });
      el.addEventListener('pointermove', e => { if (e.pointerType === 'mouse' && (e.movementX || e.movementY)) el.hfHeld = true; }, { passive: true });
      el.addEventListener('pointerleave', () => { el.hfHeld = false; }, { passive: true });
      [next, el.querySelector('.hf-next')].forEach(b => b?.addEventListener('click', () => { const to = (was.idx + 1) % n; stop(); go(to); }));
      el.querySelector('.hf-prev')?.addEventListener('click', () => { const to = (was.idx + n - 1) % n; stop(); go(to); });
      if (!reduce && !stopped) {
        el.hfTimer = setInterval(() => {
          if (stopped || document.hidden || !track.offsetParent || el.hfHeld || el.classList.contains('is-picked')) return;
          // Below the fold it waits, so its one round starts when the reader reaches it.
          const at = track.getBoundingClientRect();
          if (at.top > window.innerHeight - 40 || at.bottom < 40) return;
          moves = was.moves += 1;
          go((idx + 1) % n);
          if (moves >= n) stop();
        }, 6000);
      }
    }
    return wasHidden;
  }

  function paint() {
    const sliderItems = topStories(SLIDES);
    if (!sliderItems.length) return;
    const fresh = newSinceLastVisit();
    fillSlider(slots.side, sliderItems, { dek: true, arrows: true });
    // The map lights the same countries (setMapToday), the lead first.
    try { window.dispatchEvent(new CustomEvent('asj:front-leads', { detail: sliderItems.map(it => ({ code: it.code })) })); } catch {}
    // The phone card has no standfirst and no arrows, so the landing page stays one
    // screen: the masthead's own "231 stories" entry (it turns into "N new" for a
    // returning reader, below) already leads to the rest. The map is re-fitted to the
    // space left the first time the card appears.
    // The page may arrive with these blocks already filled (build-home-front.ps1), so
    // the first paint always re-fits the map, not only when the card was hidden.
    if ((fillSlider(slots.top, sliderItems) || !paint.fitted) && typeof layoutHomeMap === 'function') {
      paint.fitted = true;
      requestAnimationFrame(layoutHomeMap);
    }
    // A country the reader has chosen on the map stays in the card through a repaint.
    paintPick();
    // The sign-up form lives inside these blocks and is wiped by the repaint above.
    try { window.dispatchEvent(new CustomEvent('asj:front-painted')); } catch {}
    // The entry button is the other place a returning reader looks. Saying "12 new"
    // there is the difference between a bookmark that gets opened and one that does not.
    if (fresh > 0) {
      document.querySelectorAll('#wire-entry-count, .wire-entry-count').forEach(el => {
        el.textContent = fresh + ' new';
        el.classList.add('is-new');
      });
    }
  }

  document.addEventListener('click', event => {
    const trigger = event.target.closest('[data-home-story]');
    if (!trigger) return;
    // Ctrl/Cmd/Shift or a middle click opens the story's page in a new tab, as any link.
    if (trigger.tagName === 'A' && (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey || event.button)) return;
    const found = findPublishedStory(trigger.dataset.homeStory);
    if (!found) return;
    event.preventDefault();
    openStoryReader(found.story, found.context, trigger);
  });


  paint();
  // Repaint when a story is marked read, so the landing page dims what you have seen.
  window.addEventListener('asj:story-read', paint);
  // Deks come from the index so the columns are right immediately, but the why lines
  // and the paragraph fallback only exist once the prose lands. Repaint then.
  window.addEventListener('asj:full-loaded', paint);
  // Opening the Wire rewrites the snapshot, so the count is stale the moment the reader
  // comes back to the landing page. Repaint on the route change that brings them here.
  window.addEventListener('hashchange', paint);
  // Following or unfollowing a country changes who leads; so does coming Back to this page
  // from a story's own page, where the Follow button is too.
  const followChanged = () => { paint(); renderYourDesk(); };
  window.addEventListener('asj:watchlist-changed', followChanged);
  window.addEventListener('pageshow', event => { if (event.persisted) followChanged(); });
})();

/* ── Lazy country data: detail outline + GIS load per country, on demand ──
   app-core.js ships only the landing map + economy layer (~15% of the old bundle).
   Country dossiers may use that lightweight outline while their chunk arrives, but
   fullscreen navigation waits for final geometry and preloads adjacent countries. */
const COUNTRY_CHUNK_PENDING = {};
const COUNTRY_CHUNK_REFRESH_PENDING = {};

function loadCountryData(countryId) {
  if (window.ASJ_LOAD_WORDS) window.ASJ_LOAD_WORDS();
  if (!/^[a-z]{2}$/.test(String(countryId))) return Promise.resolve(false);
  if (COUNTRY_DETAIL[countryId]) return Promise.resolve(true);
  if (COUNTRY_CHUNK_PENDING[countryId]) return COUNTRY_CHUNK_PENDING[countryId];

  // The map chunk and the country's facts (ports, airports, cities, food prices, crop
  // months: data/facts/<cc>.js, merged into ASJ_COUNTRY_FACTS) load side by side. A
  // missing facts file is not fatal: those panels say "not on file", the map still draws.
  // One that does not come is asked for once more.
  const loadScript = (src, mark, again = true) => new Promise(done => {
    const s = document.createElement('script');
    s.src = src;
    s.dataset[mark] = countryId;
    s.onload = () => done(true);
    s.onerror = () => {
      s.remove();
      if (again) setTimeout(() => loadScript(src, mark, false).then(done), 1500); else done(false);
    };
    document.head.appendChild(s);
  });
  const factsLoaded = countryFacts(countryId)?.ports
    ? Promise.resolve(true)
    : loadScript('data/facts/' + countryId + '.js?v=' + (window.ASJ_ASSET_VERSION || '1'), 'countryFacts');
  const pending = Promise.all([loadScript('data/countries/' + countryId + '.js', 'countryChunk'), factsLoaded]).then(() => {
    delete COUNTRY_CHUNK_PENDING[countryId];
    return !!COUNTRY_DETAIL[countryId];
  });
  COUNTRY_CHUNK_PENDING[countryId] = pending;
  return pending;
}

function ensureCountryData(countryId) {
  if (!/^[a-z]{2}$/.test(String(countryId))) return Promise.resolve(false);
  if (COUNTRY_DETAIL[countryId]) return Promise.resolve(true);
  const pending = loadCountryData(countryId);
  if (!COUNTRY_CHUNK_REFRESH_PENDING[countryId]) {
    COUNTRY_CHUNK_REFRESH_PENDING[countryId] = pending;
    pending.then(loaded => {
      if (COUNTRY_CHUNK_REFRESH_PENDING[countryId] !== pending) return;
      delete COUNTRY_CHUNK_REFRESH_PENDING[countryId];
      if (
        loaded &&
        !countryNavBusy &&
        countryView.classList.contains('open') &&
        activeCountryMap &&
        activeCountryMap.countryId === countryId
      ) {
        openCountry(countryId, lastFocus);
      }
    });
  }
  return pending;
}

function preloadAdjacentCountryData(countryId) {
  const index = sortedCountryIds.indexOf(countryId);
  if (index < 0 || sortedCountryIds.length < 2) return;
  const previous = sortedCountryIds[(index - 1 + sortedCountryIds.length) % sortedCountryIds.length];
  const next = sortedCountryIds[(index + 1) % sortedCountryIds.length];
  loadCountryData(previous);
  loadCountryData(next);
  // And their relief previews (15-30 KB): the Atlas holds its map until relief can draw,
  // and on the live site that preview was a 0.3-0.4 s round trip on every Next.
  prefetchReliefPreview(previous);
  prefetchReliefPreview(next);
}

/* ── Watchlist: follow countries, "Your desk" strip on the landing ────── */
const WATCHLIST_SEEN_KEY = 'asj:watchlist-seen:v1';
function getWatchlist() {
  try {
    const list = JSON.parse(localStorage.getItem(WATCHLIST_KEY));
    return Array.isArray(list) ? list.filter(id => COUNTRY_INFO[id]) : [];
  } catch { return []; }
}
function saveWatchlist(list) {
  try { localStorage.setItem(WATCHLIST_KEY, JSON.stringify(list)); } catch {}
  try { window.dispatchEvent(new CustomEvent('asj:watchlist-changed')); } catch {}
}
function readWatchlistSeen() {
  try {
    const seen = JSON.parse(localStorage.getItem(WATCHLIST_SEEN_KEY) || '{}');
    return seen && typeof seen === 'object' ? seen : {};
  } catch { return {}; }
}
function saveWatchlistSeen(seen) {
  try { localStorage.setItem(WATCHLIST_SEEN_KEY, JSON.stringify(seen || {})); } catch {}
}
function countryStoryFingerprint(countryId) {
  const top = (AI_BRIEFS[countryId] || []).find(brief => brief && brief.headline);
  const date = String(AI_BRIEFS_DATES[countryId] || AI_BRIEFS_AT || '').slice(0, 10);
  return top ? [date, top.topic || '', top.headline || ''].join('|') : '';
}
function markCountrySeen(countryId) {
  const fp = countryStoryFingerprint(countryId);
  if (!fp) return;
  const seen = readWatchlistSeen();
  seen[countryId] = fp;
  saveWatchlistSeen(seen);
}
function updateStarButton(countryId) {
  const btn = document.getElementById('cv-star');
  if (!btn) return;
  const on = getWatchlist().includes(countryId);
  const countryName = COUNTRY_INFO[countryId]?.name || 'this country';
  btn.setAttribute('aria-pressed', String(on));
  // A star alone on a phone; the word with it on a computer, where the side column had a
  // second Follow button until 27 Dec 2026.
  btn.innerHTML = '<span class="cv-star-s">' + (on ? '★' : '☆') + '</span><span class="cv-star-w">' + (on ? '★ Following' : '☆ Follow') + '</span>';
  btn.title = on ? 'Unfollow ' + countryName : 'Follow ' + countryName;
  btn.setAttribute('aria-label', btn.title);
}

let yourDeskIndex = 0;
let yourDeskScrollFrame = 0;
let yourDeskExpanded = false;

function setYourDeskExpanded(expanded) {
  const el = document.getElementById('your-desk');
  if (!el) return;
  yourDeskExpanded = !!expanded;
  el.classList.toggle('is-collapsed', !yourDeskExpanded);
  const toggle = el.querySelector('[data-desk-toggle]');
  const rail = el.querySelector('.yd-list');
  const nav = el.querySelector('.yd-nav');
  const cardCount = rail?.querySelectorAll('.yd-country-card').length || 0;
  if (toggle) {
    toggle.setAttribute('aria-expanded', String(yourDeskExpanded));
    toggle.setAttribute('aria-label', (yourDeskExpanded ? 'Collapse' : 'Expand') + ' My Africa');
  }
  document.querySelectorAll('[data-desk-open]').forEach(btn => btn.setAttribute('aria-expanded', String(yourDeskExpanded)));
  if (rail) rail.hidden = !yourDeskExpanded;
  if (nav) nav.hidden = !yourDeskExpanded || cardCount < 2;
  if (yourDeskExpanded) requestAnimationFrame(() => setYourDeskIndex(yourDeskIndex, 'auto'));
}

function updateYourDeskNav() {
  const el = document.getElementById('your-desk');
  const rail = el?.querySelector('.yd-list');
  const cards = Array.from(rail?.querySelectorAll('.yd-country-card') || []);
  if (!rail || !cards.length) return;

  const railLeft = rail.getBoundingClientRect().left;
  let nearest = 0;
  let nearestDistance = Infinity;
  cards.forEach((card, index) => {
    const distance = Math.abs(card.getBoundingClientRect().left - railLeft);
    if (distance < nearestDistance) {
      nearest = index;
      nearestDistance = distance;
    }
  });
  yourDeskIndex = nearest;

  const position = el.querySelector('.yd-pos');
  const previous = el.querySelector('[data-desk-nav="prev"]');
  const next = el.querySelector('[data-desk-nav="next"]');
  if (position) position.textContent = (nearest + 1) + '/' + cards.length;
  if (previous) previous.disabled = nearest === 0;
  if (next) next.disabled = nearest === cards.length - 1;
}

function setYourDeskIndex(index, behavior = 'smooth') {
  const el = document.getElementById('your-desk');
  const rail = el?.querySelector('.yd-list');
  const cards = Array.from(rail?.querySelectorAll('.yd-country-card') || []);
  if (!rail || !cards.length) return;

  yourDeskIndex = Math.max(0, Math.min(cards.length - 1, index));
  const railRect = rail.getBoundingClientRect();
  const cardRect = cards[yourDeskIndex].getBoundingClientRect();
  const left = rail.scrollLeft + cardRect.left - railRect.left;
  rail.scrollTo({
    left,
    behavior: window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : behavior
  });
  requestAnimationFrame(updateYourDeskNav);
}

function deskStoryEntry(countryId) {
  const entries = rankStoryEntries(
    (AI_BRIEFS[countryId] || []).filter(brief => brief && brief.headline),
    activeStoryLens
  );
  if (!entries.length) return null;
  return entries.find(entry => !isStoryReadKey(storyClientId(entry.story, {
    countryCode:countryId,
    rank:entry.sourceIndex
  }))) || entries[0];
}

function renderYourDesk() {
  const el = document.getElementById('your-desk');
  if (!el) return;
  const list = getWatchlist();
  // Phones: My Africa is a star with the follow count in the top bar (index.html
  // .my-africa-entry), and opens as a sheet under it, so the landing screen has no row
  // between the top stories and the country strip (13 Nov 2026).
  document.querySelectorAll('[data-desk-open]').forEach(btn => {
    btn.hidden = !list.length;
    btn.setAttribute('aria-label', 'My Africa: ' + list.length + ' followed ' + (list.length === 1 ? 'country' : 'countries'));
    btn.setAttribute('aria-expanded', String(!!list.length && yourDeskExpanded));
    const count = btn.querySelector('.my-africa-count');
    if (count) count.textContent = list.length ? String(list.length) : '';
  });
  if (!list.length) {
    yourDeskIndex = 0;
    yourDeskExpanded = false;
    el.hidden = true;
    el.innerHTML = '';
    return;
  }
  const seen = readWatchlistSeen();
  yourDeskIndex = Math.max(0, Math.min(list.length - 1, yourDeskIndex));
  el.hidden = false;
  el.classList.toggle('is-collapsed', !yourDeskExpanded);
  const deskLensLabel = activeStoryLens === 'general' ? '' : ' · ' + STORY_LENS_LABELS[activeStoryLens];
  el.innerHTML = '<div class="yd-head"><button class="yd-toggle" type="button" data-desk-toggle aria-expanded="' +
    String(yourDeskExpanded) + '" aria-controls="your-desk-list" aria-label="' + (yourDeskExpanded ? 'Collapse' : 'Expand') +
    ' My Africa"><span class="yd-head-copy"><span class="yd-key">My Africa</span><span class="yd-sub">' +
    list.length + ' followed' + deskLensLabel + '</span></span><svg class="yd-toggle-icon" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 9l6 6 6-6"></path></svg></button>' +
    '<div class="yd-nav"' + (yourDeskExpanded && list.length > 1 ? '' : ' hidden') + '>' +
    '<button class="yd-nav-btn" type="button" data-desk-nav="prev" aria-label="Previous followed country" disabled>' +
      '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M15 18l-6-6 6-6"></path></svg></button>' +
    '<span class="yd-pos" aria-live="polite">' + (yourDeskIndex + 1) + '/' + list.length + '</span>' +
    '<button class="yd-nav-btn" type="button" data-desk-nav="next" aria-label="Next followed country">' +
      '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M9 18l6-6-6-6"></path></svg></button>' +
    '</div></div><div class="yd-list" id="your-desk-list" role="group" aria-label="Followed country files"' +
    (yourDeskExpanded ? '' : ' hidden') + '>' + list.map(id => {
    const info = COUNTRY_INFO[id] || {};
    const inv = investorForCountry(id);
    const growth = Number.isFinite(inv.gdp_growth) ? (inv.gdp_growth > 0 ? '+' : '') + inv.gdp_growth + '%' : '';
    const topEntry = deskStoryEntry(id);
    const top = topEntry?.story;
    const unread = !!topEntry && !isStoryReadKey(storyClientId(top, { countryCode:id, rank:topEntry.sourceIndex }));
    const fp = countryStoryFingerprint(id);
    const isNew = !!fp && seen[id] && seen[id] !== fp;
    const name = info.name || id.toUpperCase();
    const storyLabel = activeStoryLens === 'general' ? shownTopic(top?.topic) : audienceLabel(activeStoryLens);
    const story = top ? (storyLabel ? storyLabel + ' ' + String.fromCharCode(183) + ' ' : '') + top.headline : 'Open country file';
    return '<button class="yd-country-card" type="button" data-country="' + id +
      '" aria-label="Open ' + escapeHtml(name) + ' country file">' +
      '<span class="yd-country"><span>' + escapeHtml(name) + '</span><span class="yd-country-meta">' +
        (isNew ? '<span class="yd-new">New</span>' : (unread ? '<span class="yd-new">Unread</span>' : (growth ? '<b>' + escapeHtml(growth) + '</b>' : ''))) +
        '<svg class="yd-open" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12h13M13 6l6 6-6 6"></path></svg>' +
      '</span></span><small>' + escapeHtml(story) + '</small></button>';
  }).join('') + '</div>';

  const rail = el.querySelector('.yd-list');
  rail?.addEventListener('scroll', () => {
    if (yourDeskScrollFrame) cancelAnimationFrame(yourDeskScrollFrame);
    yourDeskScrollFrame = requestAnimationFrame(() => {
      yourDeskScrollFrame = 0;
      updateYourDeskNav();
    });
  }, { passive: true });
  if (yourDeskExpanded) requestAnimationFrame(() => setYourDeskIndex(yourDeskIndex, 'auto'));
}
document.getElementById('cv-star')?.addEventListener('click', () => {
  if (!activeCountryMap) return;
  const id = activeCountryMap.countryId;
  const list = getWatchlist();
  const at = list.indexOf(id);
  // An unfollow is a deliberate no: the follow nudge does not ask again straight away.
  if (at >= 0) { list.splice(at, 1); dismissPrompt('follow-' + id); } else { list.push(id); markCountrySeen(id); }
  if (at < 0 && list.length >= 2) yourDeskExpanded = true;
  saveWatchlist(list);
  updateStarButton(id);
  renderYourDesk();
  renderFollowNudge(id);
});

/* ── Return-reader prompts: follow a country; add the app to the home screen ── */
// A reader who comes back is the cheapest reader to keep, and until Nov 2026 nothing
// asked them to stay: the star sat unlabelled in the header, and the app could be
// installed only by someone who already knew the browser menu. Both prompts wait for
// a second visit, say "Not now" once and stay away for weeks, and never show to a
// test runner.
const VISIT_DAYS_KEY = 'asj:visit-days:v1';
const COUNTRY_DAYS_KEY = 'asj:country-days:v1';
const PROMPT_DISMISS_KEY = 'asj:prompt-dismissed:v1';
const TODAY_ISO = new Date().toISOString().slice(0, 10);
const PROMPTS_OFF = navigator.webdriver === true || /[?&](selftest|sweep|perf)=/.test(location.search);
function readStore(key, fallback) {
  try { const v = JSON.parse(localStorage.getItem(key) || 'null'); return v && typeof v === 'object' ? v : fallback; } catch { return fallback; }
}
function writeStore(key, value) { try { localStorage.setItem(key, JSON.stringify(value)); } catch {} }
const VISIT_DAYS = (() => {
  const stored = readStore(VISIT_DAYS_KEY, []);
  const days = (Array.isArray(stored) ? stored : []).filter(d => typeof d === 'string');
  if (!days.includes(TODAY_ISO)) { days.push(TODAY_ISO); writeStore(VISIT_DAYS_KEY, days.slice(-30)); }
  return days;
})();
function promptDismissedRecently(name, days) {
  const at = Number(readStore(PROMPT_DISMISS_KEY, {})[name] || 0);
  return at > 0 && Date.now() - at < days * 86400000;
}
function dismissPrompt(name) {
  const all = readStore(PROMPT_DISMISS_KEY, {});
  all[name] = Date.now();
  writeStore(PROMPT_DISMISS_KEY, all);
}
// Days on which each country was opened: the second distinct day is "back for it".
function countCountryDay(countryId) {
  const all = readStore(COUNTRY_DAYS_KEY, {});
  const rec = all[countryId] && typeof all[countryId] === 'object' ? all[countryId] : { n: 0, d: '' };
  if (rec.d !== TODAY_ISO) { rec.n = (Number(rec.n) || 0) + 1; rec.d = TODAY_ISO; all[countryId] = rec; writeStore(COUNTRY_DAYS_KEY, all); }
  return rec.n;
}
// Following lives on this device only (there is no account to sign in to). A country's
// RSS feed (built by the desk at /<code>/feed.xml) is the one way to take it anywhere
// else today: a feed reader, a phone's news app, an email-by-feed service.
function countryFeedLink(countryId) {
  const name = COUNTRY_INFO[countryId]?.name || '';
  if (!name || !/^[a-z]{2}$/.test(countryId)) return '';
  return '<a href="/' + countryId + '/feed.xml" type="application/rss+xml">' + escapeHtml(name) + ' feed (RSS)</a>';
}
function renderFollowNudge(countryId) {
  const el = document.getElementById('cv-follow');
  if (!el) return;
  const name = COUNTRY_INFO[countryId]?.name || '';
  const days = countCountryDay(countryId);
  if (PROMPTS_OFF || !name || days < 2 || getWatchlist().includes(countryId) || promptDismissedRecently('follow-' + countryId, 45)) {
    el.hidden = true;
    el.innerHTML = '';
    return;
  }
  const tg = String(window.ASJ_SOCIAL?.telegram || '');
  const wa = String(window.ASJ_SOCIAL?.whatsapp || '');
  if (LANG?.dir) el.dir = LANG.dir;   // in Arabic the first button is the one on the right
  el.innerHTML = '<p class="cv-follow-copy"><b>Back for ' + escapeHtml(name) + '?</b> Follow it, and its latest stories will lead your front page on this device.</p>' +
    '<div class="cv-follow-actions"><button type="button" class="cv-follow-go" data-follow>Follow ' + escapeHtml(name) + '</button>' +
    (/^[A-Za-z0-9]{16,40}$/.test(wa) ? '<a href="https://whatsapp.com/channel/' + wa + '" target="_blank" rel="noopener">Get the paper on WhatsApp</a>' : '') +
    (!LANG && /^\d{4,12}$/.test(window.ASJ_SOCIAL?.kitForm || '') ? '<a href="/email/">Get it by email</a>' : '') +
    (/^[A-Za-z0-9_]{5,32}$/.test(tg) ? '<a href="https://t.me/' + tg + '" target="_blank" rel="noopener">Get the paper on Telegram</a>' : '') +
    countryFeedLink(countryId) +
    '<button type="button" class="cv-follow-later" data-later>Not now</button></div>';
  el.hidden = false;
  el.onclick = e => {
    if (e.target.closest('[data-follow]')) {
      if (!getWatchlist().includes(countryId)) document.getElementById('cv-star')?.click();
      el.innerHTML = '<p class="cv-follow-copy"><b>Following ' + escapeHtml(name) + '.</b> Its latest stories now lead your front page on this device. ' +
        'To follow it on other devices, add its feed to a news reader.</p><div class="cv-follow-actions">' + countryFeedLink(countryId) + '</div>';
      el.hidden = false;
      setTimeout(() => { if (activeCountryMap?.countryId === countryId) el.hidden = true; }, 9000);
    } else if (e.target.closest('[data-later]')) {
      dismissPrompt('follow-' + countryId);
      el.hidden = true;
    }
  };
}

let deferredInstallPrompt = null;
let installPromptShown = false;
function isStandaloneApp() {
  return window.matchMedia?.('(display-mode: standalone)').matches || navigator.standalone === true;
}
function isIosSafari() {
  const ua = navigator.userAgent || '';
  return /iPhone|iPad|iPod/.test(ua) && /Safari/.test(ua) && !/CriOS|FxiOS|EdgiOS/.test(ua);
}
// "Add to Home Screen" as the iPhone itself names it: iOS speaks French, Portuguese and
// Arabic, and English to readers of the others. (Shown in quotes, so that our own words are
// not put in its place.)
const IOS_ADD = { fr: 'Sur l\u2019\u00e9cran d\u2019accueil', pt: 'Adicionar ao ecr\u00e3 principal', ar: '\u0625\u0636\u0627\u0641\u0629 \u0625\u0644\u0649 \u0627\u0644\u0634\u0627\u0634\u0629 \u0627\u0644\u0631\u0626\u064a\u0633\u064a\u0629' };
function maybeShowInstallPrompt() {
  if (installPromptShown || PROMPTS_OFF || isStandaloneApp() || VISIT_DAYS.length < 2 || promptDismissedRecently('install', 30)) return;
  if (!deferredInstallPrompt && !isIosSafari()) return;
  const el = document.getElementById('asj-install');
  if (!el) return;
  installPromptShown = true;
  const iosName = LANG ? '\u201c' + (IOS_ADD[LANG.code] || 'Add to Home Screen') + '\u201d' : 'Add to Home Screen';
  if (LANG?.dir) el.dir = LANG.dir;
  el.innerHTML = '<p><b>Add the paper to your home screen.</b> ' +
    (deferredInstallPrompt ? 'It opens in one tap, like an app, and works on a weak signal.' : 'On iPhone, tap Share, then <b>' + iosName + '</b>.') + '</p>' +
    '<div class="asj-install-actions">' + (deferredInstallPrompt ? '<button type="button" data-install>Add to home screen</button>' : '') +
    '<button type="button" data-later>' + (deferredInstallPrompt ? 'Not now' : 'OK') + '</button></div>';
  el.hidden = false;
  el.onclick = async e => {
    if (e.target.closest('[data-install]') && deferredInstallPrompt) {
      const ask = deferredInstallPrompt;
      deferredInstallPrompt = null;
      el.hidden = true;
      try { await ask.prompt(); const choice = await ask.userChoice; if (choice?.outcome !== 'accepted') dismissPrompt('install'); } catch {}
    } else if (e.target.closest('[data-later]')) {
      dismissPrompt('install');
      el.hidden = true;
    }
  };
}
window.addEventListener('beforeinstallprompt', e => {
  e.preventDefault();
  deferredInstallPrompt = e;
  setTimeout(maybeShowInstallPrompt, 6000);
});
window.addEventListener('appinstalled', () => {
  dismissPrompt('install');
  const el = document.getElementById('asj-install');
  if (el) el.hidden = true;
});
if (isIosSafari()) setTimeout(maybeShowInstallPrompt, 8000);
// The top-bar star opens and closes My Africa; a tap or click anywhere else, or on a
// country in it, closes the panel again (phones and desktop alike).
document.addEventListener('click', e => {
  if (e.target.closest('[data-desk-open]')) { setYourDeskExpanded(!yourDeskExpanded); return; }
  if (!yourDeskExpanded) return;
  const desk = document.getElementById('your-desk');
  if (!desk || desk.hidden) return;
  if (!desk.contains(e.target) || e.target.closest('button[data-country]')) setYourDeskExpanded(false);
});
document.getElementById('your-desk')?.addEventListener('click', e => {
  const toggle = e.target.closest('button[data-desk-toggle]');
  if (toggle) {
    setYourDeskExpanded(!yourDeskExpanded);
    return;
  }
  const nav = e.target.closest('button[data-desk-nav]');
  if (nav) {
    setYourDeskIndex(yourDeskIndex + (nav.dataset.deskNav === 'prev' ? -1 : 1));
    return;
  }
  const btn = e.target.closest('button[data-country]');
  if (btn) {
    markCountrySeen(btn.dataset.country);
    yourDeskExpanded = false;
    renderYourDesk();
    openCountry(btn.dataset.country, btn);
  }
});
renderYourDesk();

/* ── Crop calendar: indicative planting/harvest windows per top export ── */
// Continental norms, not local gospel — the card is labeled "indicative" on purpose.
// s = planting months, h = harvest months (1-12); `south` overrides for Southern Africa.
const CROP_SEASONS = {
  'Coffee': { kind:'perennial', plantLabel:'Establish', s: [3,4,5,10,11], h: [10,11,12,1] },
  'Tea': { kind:'perennial', plantLabel:'Establish', s: [3,4,5,10,11], h: [3,4,5,10,11,12] },
  'Cut flowers': { kind:'protected', plantLabel:'Plant', s: [1,2,3,4,5,6,7,8,9,10,11,12], h: [1,2,3,4,5,6,7,8,9,10,11,12] },
  'Cocoa': { kind:'perennial', plantLabel:'Establish', s: [4,5,6,9,10], h: [10,11,12,1,2] },
  'Cashew': { kind:'perennial', plantLabel:'Establish', s: [5,6,7], h: [1,2,3,4,5] },
  'Sesame': { s: [6,7], h: [10,11,12] },
  'Pulses': { s: [6,7], h: [10,11,12] },
  'Fish': { kind:'fishery', h: [1,2,3,4,5,6,7,8,9,10,11,12] },
  'Tobacco': { s: [9,10,11], h: [1,2,3,4] },
  'Groundnuts': { s: [5,6,7], h: [9,10,11] },
  'Cotton': { s: [5,6,7], h: [10,11,12,1] },
  'Citrus': { kind:'perennial', plantLabel:'Plant', s: [2,3,4,10,11], h: [11,12,1,2,3], south: { s: [8,9,10], h: [4,5,6,7,8] } },
  'Tomatoes': { s: [8,9,10,11,12,1,2,3], h: [10,11,12,1,2,3,4,5] },
  'Olives': { kind:'perennial', plantLabel:'Plant', s: [2,3,4,10,11], h: [10,11,12,1] },
  'Olive oil': { kind:'perennial', plantLabel:'Plant', s: [2,3,4,10,11], h: [10,11,12,1] },
  'Grapes': { kind:'perennial', plantLabel:'Plant', s: [2,3,4], h: [8,9,10], south: { s: [8,9,10], h: [1,2,3,4] } },
  'Wine': { kind:'perennial', plantLabel:'Plant', s: [2,3,4], h: [8,9,10], south: { s: [8,9,10], h: [1,2,3,4] } },
  'Potatoes': { s: [8,9,10,1,2], h: [11,12,1,2,3], south: { s: [6,7,8,1,2], h: [10,11,12,4,5] } },
  'Dates': { kind:'perennial', plantLabel:'Plant', s: [2,3,4], h: [9,10,11] },
  'Cassava': { s: [3,4,5,9,10,11], h: [1,2,3,4,5,6,7,8,9,10,11,12] },
  'Palm oil': { kind:'perennial', plantLabel:'Establish', s: [3,4,5,9,10], h: [1,2,3,4,5,6,7,8,9,10,11,12] },
  'Pyrethrum': { kind:'perennial', plantLabel:'Transplant', s: [3,4,5,10,11], h: [6,7,8,9] },
  'Maize': { s: [3,4,5], h: [8,9,10], south: { s: [10,11,12], h: [4,5,6,7] } },
  'Sugar': { plantLabel:'Plant cane', s: [3,4,5,10,11], h: [6,7,8,9,10,11], south: { s: [8,9,10,11], h: [4,5,6,7,8,9,10,11] } },
  'Soya': { s: [6,7], h: [10,11], south: { s: [11,12], h: [4,5] } },
  'Prawns': { kind:'fishery', h: [1,2,3,4,5,6,7,8,9,10,11,12] },
  'Beef': { kind:'livestock', h: [1,2,3,4,5,6,7,8,9,10,11,12] },
  'Sorghum': { s: [6,7], h: [10,11] },
  'Millet': { s: [6,7], h: [9,10,11] },
  'Banana': { kind:'perennial', plantLabel:'Plant suckers', s: [3,4,5,9,10,11], h: [1,2,3,4,5,6,7,8,9,10,11,12] },
  'Cowpea': { s: [6,7], h: [9,10] },
  'Onion': { s: [10,11,12], h: [2,3,4] },
  'Rice': { s: [5,6,7], h: [9,10,11], south: { s: [11,12], h: [4,5,6] } },
  'Pineapple': { kind:'perennial', plantLabel:'Plant slips', s: [1,2,3,4,5,6,7,8,9,10,11,12], h: [1,2,3,4,5,6,7,8,9,10,11,12] },
  'Wool': { kind:'fiber', h: [9,10,11,12] },
  'Vanilla': { kind:'perennial', plantLabel:'Plant cuttings', s: [9,10,11], h: [6,7,8] },
  'Cloves': { kind:'perennial', plantLabel:'Plant seedlings', s: [11,12,1], h: [10,11,12,1] },
  'Rubber': { kind:'perennial', plantLabel:'Plant seedlings', s: [4,5,6,7], h: [1,2,3,4,5,6,7,8,9,10,11,12] },
  'Shea': { kind:'perennial', plantLabel:'Establish', s: [5,6,7], h: [5,6,7,8] },
  // FAOSTAT export labels that are not crops: sold all year, shorn twice (Lesotho's
  // mohair, Feb-Mar and Aug-Sep), or distilled from flowers picked all year (ylang-ylang).
  'Cattle': { kind:'livestock', h: [1,2,3,4,5,6,7,8,9,10,11,12] },
  'Sheep and goats': { kind:'livestock', h: [1,2,3,4,5,6,7,8,9,10,11,12] },
  'Camels': { kind:'livestock', h: [1,2,3,4,5,6,7,8,9,10,11,12] },
  'Mohair': { kind:'fiber', h: [2,3,8,9] },
  'Essential oils': { kind:'perennial', plantLabel:'Establish', s: [11,12,1], h: [1,2,3,4,5,6,7,8,9,10,11,12] },
  'Berries': { s: [9,10], h: [12,1,2,3,4,5] },
  'Melons': { s: [10,11,12], h: [1,2,3,4,5] },
  'Avocados': { kind:'perennial', plantLabel:'Establish', s: [3,4,10,11], h: [3,4,5,6,7,8,9] }
};
// FAO Crop Calendar months for this country (scripts/build-crop-calendar.ps1) where FAO
// lists the crop; otherwise the typical months above. `source` says which.
function seasonSpecForCountry(countryId, crop) {
  const base = CROP_SEASONS[crop];
  const fao = countryFacts(countryId)?.cropCal?.[crop];
  if (fao && (fao.s?.length || fao.h?.length)) return { ...(base || {}), s: fao.s || [], h: fao.h || [], south: undefined, source: 'FAO' };
  if (!base) return null;
  const info = COUNTRY_INFO[countryId] || {};
  const southern = /southern/i.test(info.region || '');
  return { ...(southern && base.south ? { ...base, ...base.south } : base), source: 'typical' };
}
function seasonPlantLabel(spec) {
  if (!spec) return 'Planting';
  if (spec.plantLabel) return spec.plantLabel;
  if (spec.kind === 'perennial') return 'Establish';
  return 'Planting';
}
function seasonHarvestLabel(spec) {
  if (!spec) return 'Harvest';
  if (spec.kind === 'fishery') return 'Landing';
  if (spec.kind === 'livestock') return 'Market';
  if (spec.kind === 'fiber') return 'Shearing';
  return 'Harvest';
}
function seasonRowNote(spec) {
  if (!spec) return 'No season file';
  if (spec.kind === 'fishery') return 'Landing';
  if (spec.kind === 'livestock') return 'Market';
  if (spec.kind === 'fiber') return 'Shearing';
  if ((spec.s || []).length && spec.kind === 'perennial') return seasonPlantLabel(spec);
  return '';
}
function renderCropCalendar(countryId) {
  const el = document.getElementById('cv-crop-cal');
  if (!el) return;
  // The food crops on the most land, then the main exports: Kenya's showed
  // tea, cut flowers and coffee, and never maize or beans (scripts/crop-calendar-facts.ps1).
  const staples = (countryFacts(countryId)?.staples || []).filter(Boolean);
  const crops = Array.from(new Set([...staples, ...farmExportsForCountry(countryId).slice(0, 3)])).slice(0, 5);
  if (!crops.length) { el.innerHTML = '<div class="cv-heat-empty">' + escapeHtml(countryFacts(countryId)?.farm?.note || 'No farm exports on file.') + '</div>'; return; }
  const months = ['J','F','M','A','M','J','J','A','S','O','N','D'];
  let html = '<div class="cv-cal-months"><i></i>' + months.map(m => '<u>' + m + '</u>').join('') + '</div>';
  let fromFao = false; const typical = [];
  for (const crop of crops) {
    const spec = seasonSpecForCountry(countryId, crop);
    if (spec?.source === 'FAO') fromFao = true; else typical.push(crop);
    const note = seasonRowNote(spec);
    const sow = new Set(spec?.s || []);
    const harvest = new Set(spec?.h || []);
    html += '<div class="cv-cal-row' + (note ? ' has-note' : '') + '"><i><b>' + escapeHtml(crop) + '</b>' + (note ? '<small>' + note + '</small>' : '') + '</i>' + Array.from({ length: 12 }, (_, idx) => {
      const m = idx + 1;
      const cls = !spec ? 'cv-cal-cell empty'
        : harvest.has(m) ? (sow.has(m) ? 'cv-cal-cell hs' : 'cv-cal-cell h')
        : sow.has(m) ? 'cv-cal-cell s'
        : 'cv-cal-cell';
      return '<span class="' + cls + '"></span>';
    }).join('') + '</div>';
  }
  // Say where the months come from: FAO's calendar for this country, or typical months for
  // the crops FAO does not list (tea, cocoa, livestock...). Two phrases every language has.
  const sourceNote = [
    fromFao ? 'Season calendar, FAO' : '',
    typical.length ? 'typical months for ' + typical.join(', ') : ''
  ].filter(Boolean).join(' · ');
  html += '<div class="cv-cal-legend"><span><em class="h"></em>Harvest / market</span><span><em class="s"></em>Planting / establish</span><span>' + escapeHtml(sourceNote) + '</span></div>';
  el.innerHTML = html;
}

/* ── Atlas text alternative: describe the canvas map for screen readers ── */
function renderAtlasAltText(countryId) {
  const el = document.getElementById('cv-atlas-alt');
  if (!el) return;
  const info = COUNTRY_INFO[countryId] || {};
  const gis = COUNTRY_GIS[countryId] || {};
  const parts = [];
  const uniq = list => Array.from(new Set(list.filter(Boolean)));
  // Water is clipped to the map's box, so it includes the neighbours' (Kenya's listed
  // Lake Eyasi and the Pangani) and Natural Earth's unnamed "River"/"Lake" pieces. Keep
  // named water with a point in, or within 15 km of, this country.
  const named = name => name && !/^(river|lake)$/i.test(name);
  // The strict test is one isPointInPath a point; the 15 km one walks the outline, so it
  // runs on every eighth point and only when no point is strictly inside.
  const points = coords => (coords || []).flat().filter(pt => Array.isArray(pt));
  const touches = coords => {
    const pts = points(coords);
    return pts.some(([lon, lat]) => insideCountry(countryId, lon, lat)) ||
      pts.some(([lon, lat], i) => i % 8 === 0 && insideCountry(countryId, lon, lat, 15));
  };
  const waterNames = list => uniq((list || []).filter(w => named(w.name) && touches(w.lines || w.rings)).map(w => w.name.replace(/ Res\.$/, ' Reservoir')));
  const places = uniq(atlasPlaces(countryId).filter(p => p.capital || (p.pop || 0) >= 200).map(p => p.name)).slice(0, 12);
  if (places.length) parts.push(pageWord('Cities') + ': ' + places.join(', '));
  const rivers = waterNames(gis.rivers);
  if (rivers.length) parts.push(pageWord('Rivers') + ': ' + rivers.join(', '));
  const lakes = waterNames(gis.lakes);
  if (lakes.length) parts.push(pageWord('Lakes') + ': ' + lakes.join(', '));
  const cityKeys = new Set(places.map(normalizeName));
  const marks = uniq([
    ...atlasFeaturePoints(countryId).map(l => l.name),
    ...atlasInfraForCountry(countryId).map(l => l.label)
  ]).filter(name => !cityKeys.has(normalizeName(name))).slice(0, 10);
  if (marks.length) parts.push(pageWord('Landmarks, ports and airports') + ': ' + marks.join(', '));
  el.textContent = pageWord('Map of {s} with shaded relief.').replace('{s}', (LANG && LANG.countries && LANG.countries[countryId]) || info.name || countryId) + ' ' + (parts.length ? parts.join('. ') + '.' : '');
}

/* ── Deep links: #/ke/news, #/ke/farmers, #/ke/investors, #/ke/diaspora, #/ke/atlas ── */
const ROUTE_AUDIENCES = ['farmers', 'investors', 'diaspora'];
const ROUTE_PANELS = { news: 0, signals: 1, atlas: 2 };
let routeApplying = false;
function syncRoute() {
  if (routeApplying) return;
  const wireView = document.getElementById('wire-view');
  let hash = '';
  if (wireView?.classList.contains('open')) hash = '#/wire';
  else if (countryView.classList.contains('open') && activeCountryMap) {
    hash = '#/' + activeCountryMap.countryId;
    if (activePanelIndex === 0) hash += '/news';
    else if (activePanelIndex === 2) hash += '/atlas';
    else {
      const audience = audienceSelect?.value || document.body.dataset.audience;
      hash += '/' + (ROUTE_AUDIENCES.includes(audience) ? audience : 'farmers');
    }
  }
  if ((location.hash || '') === hash) return;
  // Opening an overlay creates one browser-history entry so the device Back button
  // closes it. Changes inside that overlay replace the entry; otherwise every tab,
  // lens and country hop becomes another Back press. Closing also replaces the route,
  // which prevents the country the reader just left from reopening on the next Back.
  if (hash && !location.hash) location.hash = hash;
  else history.replaceState(null, '', location.pathname + location.search + hash);
}

function applyRoute() {
  routeApplying = true;
  try {
    const parts = location.hash.replace(/^#\/?/, '').split('/').filter(Boolean);
    const wireView = document.getElementById('wire-view');
    // An address with no such country in it used to leave the last country on the screen
    // ("#/xx"), and "#/constructor" opened a broken one: it is the front page.
    const place = parts.length ? countryFromRoute(parts[0]) : '';
    if (parts.length && !place && parts[0].toLowerCase() !== 'wire') {
      // "#saved" is the reader's saved stories: reader-tools.js opens them once it is here.
      if (parts[0].toLowerCase() === 'saved') window.ASJ_OPEN_SAVED = true;
      // "#find" is the list of countries by name (countryFinder, below).
      if (parts[0].toLowerCase() === 'find') window.ASJ_OPEN_FINDER = true;
      parts.length = 0;
      history.replaceState(history.state, '', location.pathname + location.search);
    } else if (parts.length) {
      parts[0] = place || 'wire';
      if (parts[1]) parts[1] = parts[1].toLowerCase();
    }
    if (!parts.length) {
      if (wireView?.classList.contains('open') && window.__wireClose) window.__wireClose();
      if (countryView.classList.contains('open')) closeCountry();
    } else if (parts[0] === 'wire') {
      if (countryView.classList.contains('open')) closeCountry();
      if (window.__wireOpen && wireView && !wireView.classList.contains('open')) window.__wireOpen('All');
    } else {
      if (wireView?.classList.contains('open') && window.__wireClose) window.__wireClose();
      const routeKey = parts[1] || '';
      const audience = ROUTE_AUDIENCES.includes(routeKey) ? routeKey : '';
      const panel = audience ? 1 : (Object.prototype.hasOwnProperty.call(ROUTE_PANELS, routeKey) ? ROUTE_PANELS[routeKey] : 0);
      if (audience && audienceSelect) audienceSelect.value = audience;
      const alreadyOpen = countryView.classList.contains('open') && activeCountryMap?.countryId === parts[0];
      if (!alreadyOpen) openCountry(parts[0], document.activeElement, { panel, audience });
      else {
        if (audience && audienceSelect) audienceSelect.value = audience;
        setPanel(panel);
        updateAudienceMeta();
        renderAudienceKpis(parts[0], COUNTRY_INFO[parts[0]]);
        renderGlance(parts[0]);
      }
    }
  } finally { routeApplying = false; }
}
window.addEventListener('hashchange', applyRoute);
if (location.hash) {
  applyRoute();
  // An address that names a country or the wire opens on it at once: the front page was
  // painted first and the country faded in over it (27 Dec 2026, "asj-direct" in index.html).
  for (const id of ['country-view', 'wire-view']) document.getElementById(id)?.getAnimations?.().forEach(a => a.finish());
}
document.documentElement.classList.remove('asj-direct');
const directStoryId = new URLSearchParams(location.search).get('story');
if (directStoryId) {
  const directStory = findPublishedStory(directStoryId);
  if (directStory) {
    // setTimeout, not requestAnimationFrame: rAF does not run while the tab is
    // hidden, and a shared link is very often opened into a background tab - from a
    // chat app, or by a browser restoring tabs at launch. The story then sat closed
    // until the reader happened to focus it. Opening a story is not an animation.
    setTimeout(() => openStoryReader(directStory.story, directStory.context, document.body), 0);
  } else {
    // A link to a story that has left the edition opened the front page without a word
    // (24 Dec 2026). Its own page is kept 90 days and ends with the first six letters of the
    // story's id: go there, and say so when even that has gone.
    const tail = /^id:([0-9a-z]{6})/.exec(directStoryId);
    const gone = () => asjNote('That story is no longer on the site. Here is today\u2019s edition.');
    const look = () => loadOlderStories(4).then(() => new Promise(done => setTimeout(done, 0))).then(() => {
      const kept = OLDER.rows.find(row => row.slug.endsWith('-' + tail[1]));
      if (kept) location.replace(kept.url);
      else if (olderLeft()) return look();
      else gone();
    });
    if (tail) look().catch(gone); else gone();
  }
}

/* ── PWA: installable shell, offline fallback (https/localhost only) ── */
if ('serviceWorker' in navigator && (location.protocol === 'https:' || ['localhost', '127.0.0.1'].includes(location.hostname))) {
  window.addEventListener('load', () => { navigator.serviceWorker.register('sw.js').catch(() => {}); });
}

/* ── Self-test harness: open ?selftest=1 to run data-integrity + render-smoke checks.
   The checks live in selftest.js and load only with that flag: they were ~30 KB of
   every reader's app.js, run by nobody but the desk. ── */
if (new URLSearchParams(location.search).has('selftest')) {
  const selftestScript = document.createElement('script');
  selftestScript.src = 'selftest.js?v=' + (window.ASJ_ASSET_VERSION || '1');
  document.head.appendChild(selftestScript);
}
// ?sweep=1 reads every country and view for content problems (sweep.js); a report for a
// person, loaded only with the flag.
if (new URLSearchParams(location.search).has('sweep')) {
  const sweepScript = document.createElement('script');
  sweepScript.src = 'sweep.js?v=' + (window.ASJ_ASSET_VERSION || '1');
  document.head.appendChild(sweepScript);
}/* ── The deferred half of the edition ──────────────────────────────────────
   data/briefs.js is an index: headlines, deks, topics, dates, source names and lens
   scores - 37KB gzipped, enough for the front page, the wire list, the map, the
   counts and the ranking. The prose is 153KB more, and none of it is needed until a
   reader opens something. It used to be in front of the map.

   This loads it once the page is up and merges it into the SAME story objects the
   rest of the app already holds, so nothing has to know the data arrived in two
   pieces. Everything below degrades honestly in the window before it lands: deks
   show, lens ranking is exact, why lines fall back to their topic sentence, and an
   opened story waits rather than rendering half of itself. */
(function loadDeferredHalf(){
  let resolveReady;
  let started = false;
  window.ASJ_FULL_READY = new Promise(r => { resolveReady = r; });
  window.ASJ_FULL_LOADED = false;
  window.ASJ_FULL_SETTLED = false;
  // Data saver: the phone asked to save data, or the connection is 3G or slower. The
  // prose for every story (~146 KB gzipped, new every day) is then not fetched on every
  // visit; an opened story fetches its own page instead (see openStoryReader), and Wire
  // search fetches the prose only once the reader actually searches.
  const conn = navigator.connection;
  window.ASJ_SAVE_DATA = !!(conn && (conn.saveData || /^(slow-2g|2g|3g)$/.test(String(conn.effectiveType || ''))));
  const settle = ok => { window.ASJ_FULL_SETTLED = true; resolveReady(ok); };

  function merge(full) {
    if (!full || !full.byCountry) return false;
    let merged = 0;
    for (const [code, records] of Object.entries(full.byCountry)) {
      const target = AI_BRIEFS[code];
      if (!Array.isArray(target) || !Array.isArray(records)) continue;
      const byId = new Map(records.map(r => [String(r && r.articleId), r]));
      for (const story of target) {
        const rec = byId.get(String(story && story.articleId));
        if (!rec) continue;
        // Assign onto the existing object: the wire index, the registry and any open
        // view already hold this reference.
        for (const [k, v] of Object.entries(rec)) {
          if (k === 'articleId') continue;
          story[k] = v;
        }
        merged++;
      }
    }
    // The merge wrote the English prose over every story; put the translation back.
    applyLang();
    hydrateBriefs(AI_BRIEFS);
    window.ASJ_FULL_LOADED = true;
    // Search matches against a folded haystack built when the index was built, and it
    // had no prose in it until now. Anything already built has to be rebuilt or
    // full-text search silently keeps missing.
    window.dispatchEvent(new CustomEvent('asj:full-loaded', { detail: { merged } }));
    return merged > 0;
  }

  function start() {
    if (started) return;
    started = true;
    // In another language, that language's prose loads alongside the English. If it
    // fails, translated stories keep the English paragraphs rather than none.
    const langFull = !LANG || window.ASJ_LANG_FULL ? Promise.resolve() : new Promise(done => {
      const l = document.createElement('script');
      l.src = 'data/lang-' + LANG.code + '-full.js?v=' + (window.ASJ_ASSET_VERSION || '1');
      l.async = true;
      l.onload = l.onerror = () => done();
      document.head.appendChild(l);
    });
    if (window.UNITED_AFRICA_BRIEFS_FULL) { langFull.then(() => { merge(window.UNITED_AFRICA_BRIEFS_FULL); settle(true); }); return; }
    const s = document.createElement('script');
    s.src = 'data/briefs-full.js?v=' + (window.ASJ_ASSET_VERSION || '1');
    s.async = true;
    s.onload = () => langFull.then(() => { merge(window.UNITED_AFRICA_BRIEFS_FULL); settle(true); });
    // A failed load is not fatal: headlines, deks and citations still render, and an
    // opened story falls back to its dek. Better a thin paper than a blank one.
    s.onerror = () => { window.ASJ_FULL_LOADED = false; settle(false); };
    document.head.appendChild(s);
  }
  window.ASJ_LOAD_FULL = () => { start(); return window.ASJ_FULL_READY; };
  if (window.ASJ_SAVE_DATA) return;

  // 18 Nov 2026: fetched only once the reader shows intent, not on every visit. The
  // prose is the second-largest file on the page (about 123 KB gzipped, new every day)
  // and a visit that looks at the map and the top story and leaves never needs it - on a
  // prepaid bundle that is most of the page's weight. Intent is the first touch, click,
  // key or scroll anywhere, a route away from the home map, or arriving on a deep link:
  // the fetch then starts while the tap is still turning into a view, so an opened story
  // rarely waits. iPhones report no connection type, so the data-saver test above never
  // caught them. After first paint, never during it, as before.
  // 30 Nov 2026: on the map-only home every phone visit pans or pinches the map, so a
  // touch or a scroll was no sign of reading and nearly every visit paid for the prose.
  // Intent is now opening a country or a story (both change the hash), typing, or
  // focusing a search box (full-text search needs the prose).
  const kick = () => { (window.requestIdleCallback || (f => setTimeout(f, 60)))(start, { timeout: 400 }); off(); };
  const onFocus = (e) => { const t = e.target; if (t && t.matches && t.matches('input[type="search"], textarea')) kick(); };
  const off = () => { window.removeEventListener('keydown', kick, true); window.removeEventListener('focusin', onFocus, true); window.removeEventListener('hashchange', kick); };
  const deepLink = /[?&]story=/.test(location.search) || (location.hash && location.hash !== '#' && location.hash !== '#/');
  const arm = () => {
    if (deepLink) { kick(); return; }
    window.addEventListener('keydown', kick, { capture: true, passive: true });
    window.addEventListener('focusin', onFocus, true);
    window.addEventListener('hashchange', kick);
  };
  if (document.readyState === 'complete') arm();
  else window.addEventListener('load', arm, { once: true });
}());

// seam-v1: a deep link (#/ke) can render the News panel before the prose half of the
// edition arrives. Repaint the open country's stories once it lands so expanded rows
// carry the full first paragraph rather than the dek.
window.addEventListener('asj:full-loaded', () => {
  try {
    if (countryView.classList.contains('open') && activeCountryMap?.countryId) {
      const open = document.querySelector('#cv-cards .cv-news-summary[aria-expanded="true"]');
      if (!open) renderBriefDesk(activeCountryMap.countryId);
    }
  } catch {}
});

/* -- Find a country, and search from the front page -----------------------------------
   The map is the front door, but on a phone Gambia, Rwanda or Eswatini are a few pixels
   wide and a reader has to know where they are. This is the same door by name: type a
   country, a capital or a common other name ("Ivory Coast", "DRC", "Swaziland") and go.
   The sheet sits at the top of the screen so the phone keyboard never covers the list.
   Since 27 Dec 2026 it also finds today's stories, a country's exchange rate and the paper's
   own pages, and opens with / or Ctrl+K on a computer. With nothing typed it is the list of
   countries it always was. */
(function countryFinder() {
  // Opened by the count on a country page (15/55) and by "Find a country" in the Menu. The
  // front page's own button went with an old redesign and left this with no way in (v186).
  const openBtn = document.getElementById('cv-pos');
  const searchBtn = document.getElementById('home-search');
  const sheet = document.getElementById('country-finder');
  const input = document.getElementById('cf-input');
  const list = document.getElementById('cf-list');
  const empty = document.getElementById('cf-empty');
  const closeBtn = document.getElementById('cf-close');

  // Search stories: open the Wire with the caret in its search box. The focus happens in
  // openWire, synchronously, inside this tap: iOS Safari only raises the keyboard then.
  searchBtn?.addEventListener('click', () => {
    if (window.__wireOpen) window.__wireOpen('All', { focusSearch: true });
  });
  if (!openBtn || !sheet || !input || !list) return;

  const ALIASES = {
    cd: ['DRC', 'Democratic Republic of the Congo', 'Congo-Kinshasa', 'Zaire', 'RDC'],
    cg: ['Congo', 'Congo-Brazzaville', 'Congo Republic'],
    ci: ['Ivory Coast', "Côte d'Ivoire", 'Abidjan'],
    cv: ['Cape Verde', 'Cap-Vert'],
    sz: ['Swaziland'],
    st: ['São Tomé', 'Sao Tome'],
    gm: ['The Gambia'],
    gw: ['Guinea Bissau'],
    cf: ['CAR', 'Centrafrique'],
    eh: ['Sahrawi Republic', 'SADR'],
    so: ['Somaliland', 'Hargeisa'],
    ng: ['Lagos', 'Kano'], za: ['Johannesburg', 'Joburg', 'Cape Town', 'Durban', 'SA', 'RSA', 'Mzansi', 'Afrique du Sud'],
    tz: ['Dar es Salaam', 'Zanzibar'], ma: ['Casablanca', 'Maroc'], cm: ['Douala'], bj: ['Cotonou'], bi: ['Bujumbura'],
    mw: ['Blantyre'], eg: ['Alexandria', 'Misr'], gq: ['Bata'], ly: ['Benghazi', 'Lybia'], et: ['Abyssinia'],
    tg: ['Lomé'], ke: ['Mombasa'], mu: ['Maurice', 'Île Maurice'], er: ['Érythrée'], bf: ['Upper Volta'],
    mz: ['Mozambik'], zw: ['Bulawayo', 'Rhodesia'], gh: ['Kumasi'], sd: ['Soudan'], ss: ['Soudan du Sud']
  };
  // Letters of any script. In Arabic the vowel marks and the spellings people mix up
  // (hamza on alif, ta marbuta, alif maqsura) are typed either way.
  const fold = s => foldForSearch(s).replace(/[\u064b-\u065f\u0670]/g, '').replace(/\u0629/g, '\u0647').replace(/\u0649/g, '\u064a')
    .replace(/[^\p{L}\p{N}]+/gu, ' ').trim();
  const order = (a, b) => a.name.localeCompare(b.name, LANG ? LANG.code : 'en', { sensitivity: 'base' });
  // In the reader's language, and still found by the English name.
  let ENTRIES = [], withWords = null;
  const entries = () => Object.entries(COUNTRY_INFO).map(([id, info]) => {
    const name = (LANG && LANG.countries && LANG.countries[id]) || info.name;
    const capital = info.capital ? pageWord(info.capital) : '';
    return { id, name, capital, nameF: fold(name), capF: fold(capital),
      alt: (ALIASES[id] || []).concat(LANG ? [info.name, info.capital || ''] : []).filter(Boolean).map(fold) };
  }).sort(order);

  // Lower is better; Infinity is no match. A name beats a capital beats another name.
  function score(e, q) {
    if (!q) return 50;
    if (e.nameF === q) return 0;
    if (e.alt.some(a => a === q)) return 0.5;
    if (e.nameF.startsWith(q)) return 1;
    if (e.nameF.split(' ').some(w => w.startsWith(q))) return 2;
    if (e.capF.startsWith(q) || e.capF.split(' ').some(w => w.startsWith(q))) return 3;
    if (e.alt.some(a => a.startsWith(q) || a.split(' ').some(w => w.startsWith(q)))) return 4;
    if (q.length >= 3 && (e.nameF.includes(q) || e.capF.includes(q))) return 5;
    return Infinity;
  }
  // Letters to add, drop, change or swap to turn one word into the other.
  function edits(a, b) {
    let before = [], row = Array.from({ length: b.length + 1 }, (_, j) => j);
    for (let i = 1; i <= a.length; i++) {
      const next = [i];
      for (let j = 1; j <= b.length; j++) {
        next[j] = Math.min(row[j] + 1, next[j - 1] + 1, row[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
        if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) next[j] = Math.min(next[j], before[j - 2] + 1);
      }
      before = row; row = next;
    }
    return row[b.length];
  }
  // A name with a slip in it ("kenia", "ethopia", "marocco") used to find nothing. The nearest
  // country, if one is near: one letter out in a word of four or five, two in a longer one,
  // so Qatar does not become Dakar.
  function nearest(q) {
    const word = q.replace(/ /g, ''), allow = word.length < 4 ? -1 : word.length < 6 ? 1 : 2;
    const near = ENTRIES.map(e => ({ e, d: Math.min(...[e.nameF, e.capF, ...e.alt].filter(Boolean).map(n => edits(word, n.replace(/ /g, '')))) }))
      .filter(x => x.d <= allow).sort((a, b) => a.d - b.d || order(a.e, b.e));
    return near.filter(x => x.d === near[0].d).slice(0, 3);
  }
  // The pages of the paper: name, address, and other words a reader may type for it.
  const PAGES = [
    ["Today's stories", () => window.__wireOpen?.('All'), 'news latest edition wire'],
    ['Markets', '/markets/', 'stock market shares exchange index nse jse'],
    ['Exchange rates', () => guideHref('rates'), 'currency currencies dollar euro money forex converter'],
    ['Week ahead', '/week-ahead/', 'calendar events next week'],
    ['Public holidays', () => guideHref('holidays'), 'holiday long weekend calendar'],
    ['Elections', () => guideHref('elections'), 'vote votes voting poll ballot president parliament referendum'],
    ['What to plant', () => guideHref('farming'), 'farming farmers crops planting harvest season'],
    ['Listen to the news', '/listen/', 'audio podcast radio voice'],
    ['Compare countries', () => {
      window.__wireOpen?.('All');
      const toggle = document.getElementById('wire-compare-toggle');
      if (toggle && toggle.getAttribute('aria-expanded') !== 'true') toggle.click();
    }, 'versus side by side'],
    ['Guess the country', '/guess/', 'game quiz map'],
    ['Topics', '/topics/', 'business politics sport health climate'],
    ['About', '/about/', 'who we are sources']
  ];
  const begins = (text, q) => (' ' + text).includes(' ' + q);
  function moreFor(q) {
    if (q.length < 2) return [];
    const pages = PAGES.map(([name, to, words]) => ({ name: pageWord(name), to, f: fold(pageWord(name) + ' ' + name), words }))
      .filter(p => begins(p.f, q) || (q.length > 2 && begins(p.words, q))).slice(0, 4).map(p => ({ kind: 'page', name: p.name, to: p.to }));
    if (q.length < 3) return pages;
    const asked = q.split(' ');
    // A rate by the money's name or code, or by its country: "naira", "KES", "Kenya".
    const rates = ENTRIES.filter(e => {
      const code = COUNTRY_CURRENCY[e.id], own = code ? fold((CCY_NAME[code] || '') + ' ' + code) : '';
      return own && (asked.every(w => begins(own, w)) || score(e, q) < 3);
    }).slice(0, 3).map(e => ({ kind: 'rate', id: e.id, name: pageWord('Exchange rate'), cap: pageWord(CCY_NAME[COUNTRY_CURRENCY[e.id]] || COUNTRY_CURRENCY[e.id]), to: () => guideHref('rates/' + COUNTRY_CURRENCY[e.id].toLowerCase()) }));
    const stories = [];
    for (const e of ENTRIES) {
      (AI_BRIEFS[e.id] || []).forEach((story, rank) => {
        if (!story?.headline) return;
        const head = fold(story.headline), all = head + ' ' + e.nameF + ' ' + e.alt.join(' ');
        if (!asked.every(w => begins(all, w))) return;
        const inHead = asked.every(w => begins(head, w));
        stories.push({ kind: 'story', id: e.id, name: story.headline, story, rank, order: (inHead ? 0 : 1) * 10 + rank });
      });
    }
    return rates.concat(pages, stories.sort((a, b) => a.order - b.order).slice(0, 8));
  }
  let shown = [], active = -1, lastFocus = null;
  const optionId = i => 'cf-opt-' + i;
  function setActive(i) {
    active = shown.length ? Math.max(0, Math.min(shown.length - 1, i)) : -1;
    list.querySelectorAll('[role="option"]').forEach((li, j) => li.setAttribute('aria-selected', j === active ? 'true' : 'false'));
    if (active >= 0) {
      input.setAttribute('aria-activedescendant', optionId(active));
      list.children[active]?.scrollIntoView({ block: 'nearest' });
    } else input.removeAttribute('aria-activedescendant');
  }
  function labels() {
    document.getElementById('cf-title').textContent = pageWord('Search');
    input.placeholder = pageWord('Country, story or page');
    if (closeBtn) { closeBtn.textContent = pageWord('Close'); closeBtn.setAttribute('aria-label', closeBtn.textContent); }
  }
  function render() {
    // The words of the reader's language can arrive while the sheet is open.
    const words = !!(LANG && LANG.words);
    if (withWords !== words) { withWords = words; ENTRIES = entries(); labels(); }
    const q = fold(input.value);
    const asCountry = x => ({ kind: 'country', id: x.e.id, name: x.e.name, cap: x.e.capital !== x.e.name ? x.e.capital : '' });
    shown = ENTRIES.map(e => ({ e, s: score(e, q) })).filter(x => x.s < Infinity)
      .sort((a, b) => a.s - b.s || order(a.e, b.e)).map(asCountry).concat(moreFor(q));
    if (!shown.length) shown = nearest(q).map(asCountry);
    const flags = !window.ASJ_SAVE_DATA;
    list.innerHTML = shown.map((e, i) =>
      '<li role="option" id="' + optionId(i) + '" class="cf-' + e.kind + '"' + (e.kind === 'country' ? ' data-country="' + e.id + '"' : '') + ' aria-selected="false">' +
        (e.id ? (flags ? '<img src="https://flagcdn.com/w40/' + e.id + '.png" alt="" loading="lazy" width="24" height="16" onerror="this.style.visibility=\'hidden\'">' : '')
          : '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 3.5h8.5L19 8v12.5H6zM14 3.5V8.5h5M9 13h7M9 16.5h7"/></svg>') +
        '<span class="cf-name">' + escapeHtml(e.name) + '</span>' +
        (e.cap ? '<span class="cf-cap">' + escapeHtml(e.cap) + '</span>' : '') +
      '</li>').join('');
    if (empty) {
      empty.hidden = shown.length > 0;
      empty.textContent = shown.length ? '' : pageWord('Nothing found. Try another spelling.');
    }
    setActive(q ? 0 : -1);
  }
  // The sheet has its own step in the browser's history, so the phone's Back closes it.
  function open(push = true) {
    if (!sheet.hidden) return;
    if (window.ASJ_LOAD_WORDS) window.ASJ_LOAD_WORDS();
    lastFocus = document.activeElement;
    sheet.hidden = false;
    document.documentElement.classList.add('cf-open');
    if (push) history.pushState({ asjFind: 1 }, '', '#find');
    input.value = '';
    render();
    // In the tap handler, so iOS raises the keyboard.
    try { input.focus({ preventScroll: true }); } catch { input.focus(); }
    requestAnimationFrame(() => sheet.classList.add('is-on'));
  }
  function close(restore = true, fromBack = false) {
    if (sheet.hidden) return;
    sheet.classList.remove('is-on');
    sheet.hidden = true;
    document.documentElement.classList.remove('cf-open');
    if (restore && !fromBack && history.state?.asjFind) history.back();
    if (restore && lastFocus?.focus) { try { lastFocus.focus({ preventScroll: true }); } catch {} }
  }
  function go(id) {
    if (!COUNTRY_INFO[id]) return;
    // The country already on the screen: nothing to open.
    if (countryView.classList.contains('open') && activeCountryMap?.countryId === id) { close(); return; }
    // The new country's address takes the sheet's place in the history (syncRoute).
    close(false);
    input.blur();
    openCountry(id, lastFocus || document.body);
  }
  // Anything but a country: the sheet's own step in the history is taken back first, then the
  // story or the page opens from where the reader stood.
  function pickItem(item) {
    if (!item) return;
    if (item.kind === 'country') { go(item.id); return; }
    const act = () => {
      if (item.kind === 'story') {
        openStoryReader(item.story, { countryCode: item.id, country: COUNTRY_INFO[item.id]?.name || '', published: item.story.published || AI_BRIEFS_DATES[item.id] || AI_BRIEFS_AT, rank: item.rank }, lastFocus || document.body);
        return;
      }
      const to = typeof item.to === 'function' ? item.to() : item.to;
      if (typeof to === 'string') location.href = to.endsWith('/') ? to : to + '/';
    };
    input.blur();
    const mine = history.state?.asjFind;
    close(false);
    if (!mine) { act(); return; }
    window.addEventListener('popstate', () => setTimeout(act, 0), { once: true });
    history.back();
  }
  document.addEventListener('keydown', e => {
    const combo = (e.ctrlKey || e.metaKey) && !e.altKey && !e.shiftKey && String(e.key).toLowerCase() === 'k';
    const slash = e.key === '/' && !e.ctrlKey && !e.metaKey && !e.altKey;
    if (e.defaultPrevented || (!combo && !slash)) return;
    if (slash && e.target.closest?.('input,textarea,select,[contenteditable]')) return;
    // Not over a story, the full-screen map or the menu's own sheets: Back belongs to them.
    if (storyReader?.classList.contains('open') || mapPortal?.classList.contains('active')) return;
    e.preventDefault();
    if (sheet.hidden) open(); else if (combo) close();
  });
  openBtn.title = pageWord('Search') + ' ( / )';
  openBtn.addEventListener('click', () => open());
  window.addEventListener('popstate', () => { if (location.hash !== '#find') close(true, true); });
  document.addEventListener('click', e => {
    const a = e.target.closest?.('a[data-find]');
    if (!a || e.ctrlKey || e.metaKey || e.shiftKey || e.button) return;
    e.preventDefault();
    const menu = a.closest('details');
    if (menu) menu.open = false;
    open();
  });
  if (window.ASJ_OPEN_FINDER) open();
  closeBtn?.addEventListener('click', () => close());
  sheet.addEventListener('click', e => {
    const li = e.target.closest('[role="option"]');
    if (li) { pickItem(shown[Array.prototype.indexOf.call(list.children, li)]); return; }
    if (e.target === sheet) close();
  });
  input.addEventListener('input', render);
  input.addEventListener('keydown', e => {
    if (e.key === 'ArrowDown') { e.preventDefault(); setActive(active + 1); }
    else if (e.key === 'ArrowUp') { e.preventDefault(); setActive(active - 1); }
    else if (e.key === 'Enter') { e.preventDefault(); pickItem(shown[active >= 0 ? active : 0]); }
  });
  sheet.addEventListener('keydown', e => {
    // Only the sheet: the country page behind it closes on Escape too.
    if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); close(); }
    // Keep Tab inside the sheet: the input, Close, and back.
    if (e.key === 'Tab') {
      const items = [input, closeBtn].filter(Boolean);
      const i = items.indexOf(document.activeElement);
      e.preventDefault();
      items[(i + (e.shiftKey ? items.length - 1 : 1)) % items.length].focus();
    }
  });
  window.__countryFinder = { open, close, refresh: () => { if (!sheet.hidden) render(); } };
}());
