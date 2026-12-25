/* Tools for a reader of one story (25 Dec 2026): Save it, and bigger text. Loaded by the
   app (index.html) and by every story page (share.js).

   Save keeps the whole story on the reader's own phone: the words in localStorage, the
   photo in a cache of its own that sw.js leaves alone. It opens with no internet and costs
   no data the second time, which is what a prepaid bundle needs. No account, and nothing is
   sent anywhere. The list is "Saved stories" in the Menu (#saved).

   Text size is the reader's choice and starts at normal; it is kept for next time. */
(function () {
  'use strict';
  if (window.ASJ_TOOLS) return;
  var KEY = 'asj:saved', SIZE_KEY = 'asj:textsize', PHOTOS = 'asj-saved-photos', MAX = 100;
  var lang = ((window.ASJ_LANG && window.ASJ_LANG.code) || document.documentElement.lang || 'en').slice(0, 2);
  var EN = ['Save', 'Saved', 'Saved stories', 'Kept on this device. They open without internet.', 'Nothing saved yet. Open a story and tap Save.', 'Remove', 'Open the story page', 'All saved stories', 'Close', 'Saved. Find it under Saved stories in the Menu.', 'No room left on this device for saved stories.', 'Text size', 'Why it matters', 'Sources', 'Removed'];
  var W = {
    fr: ['Enregistrer', 'Enregistré', 'Articles enregistrés', 'Gardés sur cet appareil. Ils s’ouvrent sans Internet.', 'Rien d’enregistré. Ouvrez un article et touchez Enregistrer.', 'Retirer', 'Ouvrir la page de l’article', 'Tous les articles enregistrés', 'Fermer', 'Enregistré. Retrouvez-le dans le Menu, sous Articles enregistrés.', 'Plus de place sur cet appareil pour enregistrer des articles.', 'Taille du texte', 'Pourquoi c’est important', 'Sources', 'Retiré'],
    pt: ['Guardar', 'Guardado', 'Notícias guardadas', 'Ficam neste aparelho e abrem sem internet.', 'Ainda não guardou nada. Abra uma notícia e toque em Guardar.', 'Remover', 'Abrir a página da notícia', 'Todas as notícias guardadas', 'Fechar', 'Guardada. Está no Menu, em Notícias guardadas.', 'Não há espaço neste aparelho para guardar notícias.', 'Tamanho do texto', 'Porque é importante', 'Fontes', 'Removida'],
    sw: ['Hifadhi', 'Imehifadhiwa', 'Habari ulizohifadhi', 'Ziko kwenye kifaa hiki. Hufunguka bila intaneti.', 'Hujahifadhi chochote. Fungua habari kisha gusa Hifadhi.', 'Ondoa', 'Fungua ukurasa wa habari', 'Habari zote ulizohifadhi', 'Funga', 'Imehifadhiwa. Ipo kwenye Menyu, chini ya Habari ulizohifadhi.', 'Kifaa hiki hakina nafasi ya kuhifadhi habari zaidi.', 'Ukubwa wa maandishi', 'Kwa nini ni muhimu', 'Vyanzo', 'Imeondolewa'],
    ar: ['حفظ', 'محفوظ', 'الأخبار المحفوظة', 'محفوظة على هذا الجهاز وتُفتح بلا إنترنت.', 'لم تحفظ شيئًا بعد. افتح خبرًا واضغط «حفظ».', 'إزالة', 'افتح صفحة الخبر', 'كل الأخبار المحفوظة', 'إغلاق', 'حُفظ الخبر. تجده في القائمة ضمن «الأخبار المحفوظة».', 'لا مساحة كافية على هذا الجهاز لحفظ الأخبار.', 'حجم النص', 'لماذا يهم', 'المصادر', 'أُزيل'],
    am: ['አስቀምጥ', 'ተቀምጧል', 'የተቀመጡ ዜናዎች', 'በዚህ መሣሪያ ላይ ተቀምጠዋል፤ ያለ ኢንተርኔት ይከፈታሉ።', 'እስካሁን ምንም አልተቀመጠም። ዜና ከፍተው «አስቀምጥ»ን ይንኩ።', 'አስወግድ', 'የዜናውን ገጽ ክፈት', 'ሁሉም የተቀመጡ ዜናዎች', 'ዝጋ', 'ተቀምጧል። በምናሌው ውስጥ «የተቀመጡ ዜናዎች» ስር ያገኙታል።', 'በዚህ መሣሪያ ላይ ዜና ለማስቀመጥ ቦታ የለም።', 'የጽሑፍ መጠን', 'ለምን አስፈላጊ ነው', 'ምንጮች', 'ተወግዷል'],
    ha: ['Ajiye', 'An ajiye', 'Labaran da aka ajiye', 'Suna kan wannan na\'ura. Suna buɗewa ba tare da intanet ba.', 'Ba ka ajiye komai ba tukuna. Buɗe labari ka taɓa Ajiye.', 'Cire', 'Buɗe shafin labarin', 'Duk labaran da aka ajiye', 'Rufe', 'An ajiye. Yana cikin Menu, ƙarƙashin Labaran da aka ajiye.', 'Babu sauran wuri a wannan na\'ura don ajiye labarai.', 'Girman rubutu', 'Me ya sa yake da muhimmanci', 'Majiyoyi', 'An cire'],
    so: ['Kaydi', 'La kaydiyey', 'Wararka la kaydiyey', 'Waxay ku jiraan qalabkan, internet la\'aanna way furmaan.', 'Weli waxba ma kaydin. Fur war, kadibna taabo Kaydi.', 'Ka saar', 'Fur bogga warka', 'Dhammaan wararka la kaydiyey', 'Xir', 'Waa la kaydiyey. Waxaad ka helaysaa Menu-ga, Wararka la kaydiyey.', 'Qalabkan boos kuma harin lagu kaydiyo warar.', 'Cabbirka qoraalka', 'Sababta ay muhiim u tahay', 'Ilaha', 'Waa laga saaray'],
    zu: ['Londoloza', 'Kulondoloziwe', 'Izindaba ezilondoloziwe', 'Zigcinwe kule divayisi. Zivuleka ngaphandle kwe-inthanethi.', 'Akukho okulondoloziwe okwamanje. Vula indaba bese uthepha u-Londoloza.', 'Susa', 'Vula ikhasi lendaba', 'Zonke izindaba ezilondoloziwe', 'Vala', 'Ilondoloziwe. Iku-Menu, ngaphansi kwe-Izindaba ezilondoloziwe.', 'Ayisekho indawo kule divayisi yokulondoloza izindaba.', 'Usayizi wombhalo', 'Kungani kubalulekile', 'Imithombo', 'Isusiwe']
  };
  var T = W[lang] || EN;
  var S = { save: 0, saved: 1, title: 2, note: 3, empty: 4, remove: 5, page: 6, back: 7, close: 8, done: 9, full: 10, size: 11, why: 12, src: 13, gone: 14 };
  function t(k) { return T[S[k]]; }
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function clean(s) { return String(s || '').replace(/\s+/g, ' ').trim(); }
  function safe(u) { return /^(https?:\/\/|\/)/.test(String(u || '')) ? String(u) : ''; }

  /* ── The list ── */
  function read() {
    try { var a = JSON.parse(localStorage.getItem(KEY) || '[]'); return Array.isArray(a) ? a.filter(function (r) { return r && r.id && r.h; }) : []; } catch (e) { return []; }
  }
  function write(list) { try { localStorage.setItem(KEY, JSON.stringify(list)); return true; } catch (e) { return false; } }
  function has(id) { return read().some(function (r) { return r.id === id; }); }
  function photos(fn) { if (!('caches' in window)) return Promise.resolve(null); return caches.open(PHOTOS).then(fn).catch(function () { return null; }); }
  function keepPhoto(rec) {
    if (!rec.img) return;
    photos(function (c) { return fetch(rec.img, { mode: 'cors', credentials: 'omit' }).then(function (r) { return r.ok ? c.put('/saved-photo' + rec.id, r) : null; }); });
  }
  function showPhoto(img, rec) {
    photos(function (c) { return c.match('/saved-photo' + rec.id); }).then(function (r) { return r ? r.blob() : null; }).then(function (b) {
      if (!b) { img.src = rec.img; return; }
      var u = URL.createObjectURL(b);
      img.onload = function () { URL.revokeObjectURL(u); };
      img.src = u;
    });
  }
  function remove(id) {
    write(read().filter(function (r) { return r.id !== id; }));
    photos(function (c) { return c.delete('/saved-photo' + id); });
    changed();
  }
  function add(rec) {
    var list = read().filter(function (r) { return r.id !== rec.id; });
    list.unshift(rec);
    if (!write(list.slice(0, MAX))) return false;
    list.slice(MAX).forEach(function (r) { photos(function (c) { return c.delete('/saved-photo' + r.id); }); });
    keepPhoto(rec);
    changed();
    return true;
  }
  function changed() { try { window.dispatchEvent(new CustomEvent('asj:savedchange')); } catch (e) {} }

  /* ── Text size ── */
  function size() { var n = 0; try { n = Number(localStorage.getItem(SIZE_KEY)) || 0; } catch (e) {} return n > 0 && n < 3 ? n : 0; }
  function setSize(n) {
    if (n) document.documentElement.setAttribute('data-text', n); else document.documentElement.removeAttribute('data-text');
    try { if (n) localStorage.setItem(SIZE_KEY, n); else localStorage.removeItem(SIZE_KEY); } catch (e) {}
  }

  var INK = 'var(--text,var(--c-e8e6e3,#e8e6e3))', MUTED = 'var(--text-muted,var(--c-a8a39d,#a8a39d))', RULE = 'var(--rule,var(--c-2a2a2a,#2a2a2a))',
    SURFACE = 'var(--surface,var(--c-161616,#161616))', GREEN = 'var(--green-bright,var(--c-66bb6a,#66bb6a))',
    SANS = 'system-ui,-apple-system,"Segoe UI",sans-serif', SERIF = '"Playfair Display","Playfair",Georgia,serif';
  var READING = '#story-reader-dek,#story-reader-copy,#story-reader-why,article.story>p,article.story .dek,.sv-text';
  var CSS =
    'html[data-text="1"] :is(' + READING + '){zoom:1.15}html[data-text="2"] :is(' + READING + '){zoom:1.32}' +
    '.asj-toolrow{display:flex;flex-wrap:wrap;align-items:center;gap:8px;margin:14px 0 4px}.asj-toolrow .asj-listen{margin:0!important}' +
    '.asj-tools{display:flex;gap:8px}.asj-tools[hidden]{display:none}' +
    '.asj-tools button{display:inline-flex;align-items:center;justify-content:center;gap:7px;min-height:44px;min-width:44px;padding:0 14px 0 11px;border:1px solid ' + RULE + ';border-radius:999px;background:' + SURFACE + ';color:' + INK + ';font:600 15px/1 ' + SANS + ';letter-spacing:0;text-transform:none;cursor:pointer}' +
    '.asj-tools button:hover{border-color:' + GREEN + '}.asj-tools button:focus-visible{outline:2px solid ' + GREEN + ';outline-offset:2px}' +
    '.asj-tools svg{width:17px;height:17px;fill:none;stroke:' + GREEN + ';stroke-width:2;stroke-linejoin:round;flex:none}.asj-tools [aria-pressed="true"] svg{fill:' + GREEN + '}' +
    '.asj-tools .asj-size{padding:0 13px;font:700 16px/1 ' + SERIF + '}.asj-tools .asj-size small{font:inherit;font-size:12px}' +
    '.asj-size i{display:inline-flex;gap:3px;margin-inline-start:1px}.asj-size i b{width:5px;height:5px;border-radius:50%;background:' + RULE + '}.asj-size i b.on{background:' + GREEN + '}' +
    '.asj-toolrow .asj-toolnote{flex-basis:100%;margin:0!important;font:400 14px/1.4 ' + SANS + '!important;color:' + MUTED + '}.asj-toolrow .asj-toolnote:empty{display:none}' +
    '.sv-back{position:fixed;inset:0;z-index:2600;display:flex;align-items:center;justify-content:center;background:rgba(10,12,10,.55);opacity:0;transition:opacity .2s}' +
    '.sv-back.on{opacity:1}.sv{position:relative;box-sizing:border-box;width:min(640px,calc(100vw - 32px));max-height:min(86vh,860px);overflow:auto;overscroll-behavior:contain;padding:26px 28px 30px;border-radius:14px;background:' + SURFACE + ';color:' + INK + ';font:400 17px/1.55 ' + SANS + ';text-align:start}' +
    '.sv *{box-sizing:border-box;letter-spacing:0;text-transform:none}.sv h2{margin:0 44px 4px 0;margin-inline:0 44px;font:700 28px/1.15 ' + SERIF + ';color:' + INK + '}' +
    '.sv p{margin:0 0 14px;max-width:none}.sv .sv-note{margin:0 0 14px;font-size:15px;color:' + MUTED + '}' +
    '.sv-x{position:sticky;top:0;float:inline-end;z-index:2;width:44px;height:44px;margin:-12px -14px 0 0;margin-inline:0 -14px;border:0;border-radius:50%;background:' + SURFACE + ';color:' + MUTED + ';font:24px/1 ' + SANS + ';cursor:pointer}' +
    '.sv ul{list-style:none;margin:0;padding:0;border-top:1px solid ' + RULE + '}.sv li{display:flex;align-items:center;gap:6px;margin:0;border-bottom:1px solid ' + RULE + '}' +
    '.sv-open{display:flex;flex:1;min-width:0;align-items:center;gap:14px;padding:12px 0;border:0;background:none;color:inherit;font:650 17px/1.35 ' + SANS + ';text-align:start;cursor:pointer}' +
    '.sv-open:hover{color:' + GREEN + '}.sv-open span{flex:1;min-width:0}.sv-open small{display:block;margin:0 0 3px;font:500 14px/1.3 ' + SANS + ';color:' + GREEN + '}' +
    '.sv-open img{flex:none;width:92px;height:68px;border-radius:8px;object-fit:cover;background:' + RULE + '}' +
    '.sv-del{flex:none;min-width:44px;min-height:44px;padding:0 6px;border:0;background:none;color:' + MUTED + ';font:500 14px/1 ' + SANS + ';cursor:pointer}.sv-del:hover{color:' + INK + '}' +
    '.sv-all{display:inline-flex;align-items:center;min-height:44px;margin:-10px 0 4px;padding:0;border:0;background:none;color:' + GREEN + ';font:600 15px/1 ' + SANS + ';cursor:pointer}' +
    '.sv figure{margin:4px 0 16px}.sv figure img{display:block;width:100%;height:auto;max-height:420px;object-fit:cover;border-radius:10px;background:' + RULE + '}.sv figcaption{margin-top:6px;font:400 13.5px/1.4 ' + SANS + ';color:' + MUTED + '}' +
    '.sv .sv-kick{margin:0 0 6px;font-size:14px;color:' + GREEN + '}.sv .sv-dek{font-size:18px;color:' + MUTED + '}.sv h3{margin:20px 0 6px;font:650 16px/1.3 ' + SANS + ';color:' + INK + '}' +
    '.sv a{color:' + GREEN + '}.sv-end{display:flex;flex-wrap:wrap;gap:4px 22px;margin-top:18px;padding-top:8px;border-top:1px solid ' + RULE + '}.sv-end a,.sv-end button{display:inline-flex;align-items:center;min-height:44px;padding:0;border:0;background:none;color:' + GREEN + ';font:600 16px/1.2 ' + SANS + ';text-decoration:none;cursor:pointer}' +
    '@media (max-width:640px){.sv-back{align-items:flex-end}.sv{width:100%;max-height:88vh;border-radius:16px 16px 0 0;padding:22px 20px calc(28px + env(safe-area-inset-bottom))}}' +
    '@media (prefers-reduced-motion:reduce){.sv-back{transition:none}}';
  function css() {
    if (document.getElementById('asj-tools-css')) return;
    var st = document.createElement('style'); st.id = 'asj-tools-css'; st.textContent = CSS;
    (document.head || document.documentElement).appendChild(st);
  }
  css();
  if (size()) setSize(size());

  /* ── The buttons under a story's byline ── */
  var MARK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6.5 4h11v16l-5.5-4.2L6.5 20z"/></svg>';
  // getStory() returns the record to keep, read off the page when the reader taps.
  function mountStory(host, id, getStory) {
    if (!host || !id) return;
    host.className = 'asj-tools';
    host.hidden = false;
    host.innerHTML = '<button type="button" class="asj-save">' + MARK + '<span></span></button><button type="button" class="asj-size"><span aria-hidden="true"><small>A</small>A</span><i aria-hidden="true"><b></b><b></b><b></b></i></button>';
    var saveBtn = host.querySelector('.asj-save'), sizeBtn = host.querySelector('.asj-size'), row = host.parentNode;
    var note = row.querySelector('.asj-toolnote');
    if (!note) { note = document.createElement('p'); note.className = 'asj-toolnote'; note.setAttribute('role', 'status'); row.appendChild(note); }
    note.textContent = '';
    host.asjPaint = function () {
      var on = has(id);
      saveBtn.setAttribute('aria-pressed', on ? 'true' : 'false');
      saveBtn.querySelector('span').textContent = t(on ? 'saved' : 'save');
      var n = size();
      sizeBtn.setAttribute('aria-label', t('size') + ': ' + (n + 1) + ' / 3');
      Array.prototype.forEach.call(sizeBtn.querySelectorAll('i b'), function (b, i) { b.className = i <= n ? 'on' : ''; });
    };
    host.asjPaint();
    saveBtn.addEventListener('click', function () {
      if (has(id)) { remove(id); note.textContent = ''; host.asjPaint(); return; }
      var rec; try { rec = getStory(); } catch (e) { rec = null; }
      if (!rec || !rec.h) return;
      rec.id = id; rec.at = new Date().toISOString().slice(0, 10);
      note.textContent = add(rec) ? t('done') : t('full');
      host.asjPaint();
    });
    sizeBtn.addEventListener('click', function () { setSize((size() + 1) % 3); host.asjPaint(); });
  }
  window.addEventListener('asj:savedchange', function () {
    Array.prototype.forEach.call(document.querySelectorAll('.asj-tools'), function (h) { if (h.asjPaint) h.asjPaint(); });
    if (sheet) paintList();
  });

  // "File photo" is a label of its own in front of the caption.
  function caption(el) {
    var kind = el.querySelector('.photo-kind'), all = clean(el.textContent), k = kind ? clean(kind.textContent) : '';
    return k && all.indexOf(k) === 0 ? k + '. ' + clean(all.slice(k.length)) : all;
  }
  // A story as it stands on the page, in the language shown.
  function fromPage(root, sel, more) {
    var one = function (s) { var e = root.querySelector(s); return e ? clean(e.textContent) : ''; };
    var img = root.querySelector('.photo img'), cap = root.querySelector('.photo figcaption');
    var rec = {
      h: one(sel.h), d: one(sel.d), k: one(sel.k),
      p: Array.prototype.filter.call(root.querySelectorAll(sel.p), function (p) { return !p.className && !p.closest('figure'); }).map(function (p) { return clean(p.textContent); }).filter(Boolean),
      s: Array.prototype.map.call(root.querySelectorAll(sel.s), function (a) { return { n: clean(a.textContent), u: a.href }; }).filter(function (x) { return x.n && safe(x.u); }).slice(0, 6)
    };
    if (img && (img.currentSrc || img.src)) { rec.img = img.currentSrc || img.src; rec.c = cap ? caption(cap) : ''; }
    for (var k in more) rec[k] = more[k];
    return rec;
  }

  /* ── Saved stories ── */
  var sheet = null, last = null, reading = '';
  function dayLabel(iso) {
    var m = /^(\d{4})-(\d\d)-(\d\d)/.exec(iso || '');
    if (!m) return '';
    try { return new Date(Date.UTC(+m[1], m[2] - 1, +m[3])).toLocaleDateString(lang, { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC' }); } catch (e) { return m[0]; }
  }
  function box() { return sheet.querySelector('.sv-body'); }
  function paintList() {
    if (!sheet || reading) return;
    var list = read(), b = box();
    b.innerHTML = '<h2 id="sv-title">' + esc(t('title')) + '</h2><p class="sv-note">' + esc(t(list.length ? 'note' : 'empty')) + '</p>' +
      (list.length ? '<ul>' + list.map(function (r) {
        return '<li><button type="button" class="sv-open" data-id="' + esc(r.id) + '"' + (r.l ? ' lang="' + esc(r.l) + '" dir="auto"' : '') + '><span><small>' + esc([r.n, dayLabel(r.y)].filter(Boolean).join(' · ')) + '</small>' + esc(r.h) + '</span>' + (r.img ? '<img alt="" width="92" height="68">' : '') + '</button>' +
          '<button type="button" class="sv-del" data-del="' + esc(r.id) + '" aria-label="' + esc(t('remove') + ': ' + r.h) + '">' + esc(t('remove')) + '</button></li>';
      }).join('') + '</ul>' : '');
    Array.prototype.forEach.call(b.querySelectorAll('.sv-open img'), function (img) {
      var id = img.closest('.sv-open').getAttribute('data-id');
      showPhoto(img, list.filter(function (r) { return r.id === id; })[0]);
    });
  }
  function paintStory(id) {
    var r = read().filter(function (x) { return x.id === id; })[0];
    if (!r) { reading = ''; paintList(); return; }
    reading = id;
    var b = box(), at = r.l ? ' lang="' + esc(r.l) + '" dir="auto"' : '';
    b.innerHTML = '<button type="button" class="sv-all">' + (document.documentElement.dir === 'rtl' ? '→' : '←') + '&nbsp;' + esc(t('back')) + '</button>' +
      '<p class="sv-kick">' + esc([r.n, dayLabel(r.y)].filter(Boolean).join(' · ')) + '</p><h2 id="sv-title"' + at + '>' + esc(r.h) + '</h2>' +
      '<div class="sv-text"' + at + '>' + (r.d ? '<p class="sv-dek">' + esc(r.d) + '</p>' : '') +
      (r.img ? '<figure><img alt="">' + (r.c ? '<figcaption>' + esc(r.c) + '</figcaption>' : '') + '</figure>' : '') +
      (r.p || []).map(function (p) { return '<p>' + esc(p) + '</p>'; }).join('') +
      (r.w ? '<h3>' + esc(t('why')) + '</h3><p>' + esc(r.w) + '</p>' : '') + '</div>' +
      ((r.s || []).length ? '<h3>' + esc(t('src')) + '</h3><p>' + r.s.map(function (x) { return '<a href="' + esc(safe(x.u)) + '" target="_blank" rel="noopener noreferrer">' + esc(x.n) + '</a>'; }).join(', ') + '</p>' : '') +
      '<div class="sv-end"><a href="' + esc(safe(r.u)) + '">' + esc(t('page')) + '</a><button type="button" data-del="' + esc(r.id) + '">' + esc(t('remove')) + '</button></div>';
    var img = b.querySelector('figure img');
    if (img) { img.onerror = function () { img.closest('figure').remove(); }; showPhoto(img, r); }
    sheet.querySelector('.sv').scrollTop = 0;
    b.querySelector('.sv-all').focus({ preventScroll: true });
  }
  function openSaved(push) {
    if (sheet) return;
    last = document.activeElement; reading = '';
    sheet = document.createElement('div');
    sheet.className = 'sv-back';
    sheet.innerHTML = '<div class="sv" role="dialog" aria-modal="true" aria-labelledby="sv-title"><button type="button" class="sv-x" aria-label="' + esc(t('close')) + '">&times;</button><div class="sv-body"></div></div>';
    if (document.documentElement.dir === 'rtl' || (window.ASJ_LANG && window.ASJ_LANG.dir === 'rtl')) sheet.querySelector('.sv').dir = 'rtl';
    document.body.appendChild(sheet);
    paintList();
    var s = sheet;
    requestAnimationFrame(function () { s.classList.add('on'); });
    s.addEventListener('click', function (e) {
      var el = e.target.closest('button');
      if (e.target === s || (el && el.classList.contains('sv-x'))) { closeSaved(); return; }
      if (!el) return;
      if (el.hasAttribute('data-del')) { reading = ''; remove(el.getAttribute('data-del')); if (sheet) sheet.querySelector('.sv-x').focus(); }
      else if (el.classList.contains('sv-all')) { reading = ''; paintList(); sheet.querySelector('.sv').scrollTop = 0; sheet.querySelector('.sv-x').focus(); }
      else if (el.classList.contains('sv-open')) paintStory(el.getAttribute('data-id'));
    });
    document.addEventListener('keydown', keys, true);
    s.querySelector('.sv-x').focus({ preventScroll: true });
    if (push) history.pushState({ asjSaved: 1 }, '', '#saved');
  }
  function closeSaved(fromBack) {
    if (!sheet) return;
    var s = sheet; sheet = null; reading = '';
    document.removeEventListener('keydown', keys, true);
    s.classList.remove('on');
    setTimeout(function () { s.remove(); }, 200);
    if (!fromBack && location.hash === '#saved') {
      if (history.state && history.state.asjSaved) history.back();
      else history.replaceState(history.state, '', location.pathname + location.search);
    }
    if (last && last.isConnected && last.focus) last.focus({ preventScroll: true });
  }
  function keys(e) {
    if (e.key === 'Escape') { e.preventDefault(); e.stopImmediatePropagation(); if (reading) { reading = ''; paintList(); sheet.querySelector('.sv-x').focus(); } else closeSaved(); return; }
    if (e.key !== 'Tab') return;
    var f = sheet.querySelectorAll('button,a[href]'), first = f[0], end = f[f.length - 1];
    if (e.shiftKey && document.activeElement === first) { e.preventDefault(); end.focus(); }
    else if (!e.shiftKey && document.activeElement === end) { e.preventDefault(); first.focus(); }
  }
  // Only the app has the list; a story page's Menu leads to it there.
  var inApp = !!document.getElementById('country-view');
  if (inApp) {
    document.addEventListener('click', function (e) {
      var a = e.target.closest && e.target.closest('a[href$="#saved"]');
      if (!a || e.ctrlKey || e.metaKey || e.shiftKey || e.button) return;
      e.preventDefault();
      var menu = a.closest('details'); if (menu) { menu.open = false; menu.querySelector('summary').focus({ preventScroll: true }); }
      openSaved(true);
    });
    window.addEventListener('popstate', function () { if (location.hash === '#saved') openSaved(false); else closeSaved(true); });
    var first = function () { if (window.ASJ_OPEN_SAVED || location.hash === '#saved') openSaved(false); };
    if (document.readyState === 'complete') first(); else window.addEventListener('load', first, { once: true });
  }

  /* ── A story's own page ── */
  function staticStory() {
    var article = document.querySelector('article.story'), head = article && article.querySelector('.story-head');
    if (!head || inApp) return;
    var id = location.pathname.replace(/\/?$/, '/');
    if (!/^\/(?:[a-z]{2,8}\/)?[a-z]{2}\/[a-z0-9-]+\/$/.test(id)) return;
    var row = head.querySelector('.asj-toolrow'), byline = head.querySelector('.byline');
    if (!row) {
      row = document.createElement('div'); row.className = 'asj-toolrow';
      if (byline) byline.parentNode.insertBefore(row, byline.nextSibling); else head.appendChild(row);
    }
    var host = document.createElement('div');
    row.appendChild(host);
    mountStory(host, id, function () {
      var time = article.querySelector('.byline time'), why = article.querySelector('.why');
      if (why) { why = why.cloneNode(true); if (why.querySelector('b')) why.querySelector('b').remove(); }
      var kick = clean((head.querySelector('.meta-kick,.meta') || {}).textContent).split('\u00b7');
      return fromPage(article, { h: 'h1', d: '.dek', k: '.none', p: ':scope > p', s: '.src a' }, {
        n: clean(kick[0]), y: time ? String(time.getAttribute('datetime') || '').slice(0, 10) : '', u: id, l: lang, w: why ? clean(why.textContent) : ''
      });
    });
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', staticStory); else staticStory();

  window.ASJ_TOOLS = { mountStory: mountStory, fromPage: fromPage, caption: caption, openSaved: openSaved, list: read, textSize: size };
}());
