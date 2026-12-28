/* Share bar on static story pages: copy link + native share. WhatsApp and X are plain links. */
(function () {
  var bar = document.querySelector('.share'); if (!bar) return;
  var url = bar.getAttribute('data-url') || location.href, title = bar.getAttribute('data-title') || document.title;
  var status = bar.querySelector('.share-status');
  // The translated editions say it in their own language.
  var COPIED = { fr: "Lien copi\u00e9", pt: "Liga\u00e7\u00e3o copiada", sw: "Kiungo kimenakiliwa", ar: "\u062a\u0645 \u0646\u0633\u062e \u0627\u0644\u0631\u0627\u0628\u0637", am: "\u120a\u1295\u12a9 \u1270\u1240\u12f5\u1277\u120d", ha: "An kwafi maha\u0257a", so: "Xiriirka waa la koobiyeeyay", zu: "Ilinki ikopishiwe" }[(document.documentElement.lang || "en").slice(0, 2)] || "Link copied";
  function say(t) { if (status) { status.textContent = t; setTimeout(function () { status.textContent = ''; }, 2400); } }
  var copy = bar.querySelector('.share-copy');
  if (copy) copy.addEventListener('click', function () {
    if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(url).then(function () { say(COPIED); }, function () { say(url); });
    else { window.prompt('Copy this link', url); }
  });
  var nat = bar.querySelector('.share-native');
  if (nat && navigator.share) {
    nat.hidden = false;
    nat.addEventListener('click', function () { navigator.share({ title: title, url: url }).catch(function () {}); });
  }
}());

/* A tall picture of the story for WhatsApp Status (Dec 2026). Status is where much of
   Africa passes news on, and a link posted there is a bare line of text; the headline set
   over the map, with the link in the caption, reads as news. The picture is drawn on the
   reader's own phone from the story's share card, only when they tap, so it costs no data
   until then and nothing is uploaded. Phones only (Status is a phone feature), and only
   where the browser can hand a picture to another app. */
(function () {
  var bar = document.querySelector('.share'), h1 = document.querySelector('.story-head h1');
  if (!bar || !h1 || !window.Promise || !window.File || !navigator.canShare || !navigator.share) return;
  if (!(window.matchMedia && matchMedia('(pointer:coarse)').matches)) return;
  try { if (!navigator.canShare({ files: [new File(['x'], 'a.jpg', { type: 'image/jpeg' })] })) return; } catch (e) { return; }
  var lang = (document.documentElement.lang || 'en').slice(0, 2);
  var rtl = document.documentElement.dir === 'rtl';
  var LABEL = { fr: 'Image Statut', pt: 'Imagem Status', sw: 'Picha ya Status', ar: '\u0635\u0648\u0631\u0629 \u0644\u0644\u062d\u0627\u0644\u0629', am: 'Status \u121d\u1235\u120d', ha: 'Hoton Status', so: 'Sawir Status', zu: 'Isithombe se-Status' }[lang] || 'Status image';
  // Some phones (iPhones) let a page share only straight after a tap; when the picture
  // took longer than that to draw, it waits for a second tap.
  var READY = { fr: 'Image pr\u00eate. Touchez encore pour partager.', pt: 'Imagem pronta. Toque de novo para partilhar.', sw: 'Picha iko tayari. Gusa tena kushiriki.', ar: '\u0627\u0644\u0635\u0648\u0631\u0629 \u062c\u0627\u0647\u0632\u0629. \u0627\u0636\u063a\u0637 \u0645\u0631\u0629 \u0623\u062e\u0631\u0649 \u0644\u0644\u0645\u0634\u0627\u0631\u0643\u0629.', am: '\u121d\u1235\u1209 \u12dd\u130d\u1301 \u1290\u12cd\u1362 \u12a5\u1295\u12f0\u1308\u1293 \u12ed\u1295\u12a9\u1362', ha: 'Hoton ya shirya. Sake latsawa don rabawa.', so: 'Sawirku waa diyaar. Mar kale taabo si aad u wadaagto.', zu: 'Isithombe silungile. Thepha futhi ukwabelana.' }[lang] || 'Picture ready. Tap again to share.';
  var url = bar.getAttribute('data-url') || location.href;
  var status = bar.querySelector('.share-status');
  var SERIF = '"Playfair Display","Playfair",Georgia,serif';
  var MONO = 'ui-monospace,Consolas,"Courier New",monospace';

  var btn = document.createElement('button');
  btn.type = 'button';
  btn.className = 'share-tall';
  btn.textContent = LABEL;
  if (lang === 'en') btn.title = 'A tall picture of this story, for WhatsApp Status';
  var wa = bar.querySelector('.share-wa');
  bar.insertBefore(btn, wa ? wa.nextSibling : bar.firstChild);
  // One row on a phone (24 Dec 2026): WhatsApp, this and Copy link. The phone's share
  // sheet and the X and Telegram links made it two or three.
  var more = bar.querySelector('.share-native');
  if (more) more.style.display = 'none';

  function text(el) { return el ? el.textContent.replace(/\s+/g, ' ').trim() : ''; }
  // The story's share card (its own, or its country's). Same origin, so the canvas can be
  // read back; a page opened from a copy elsewhere asks its own server.
  function cardUrl() {
    var m = document.querySelector('meta[property="og:image"]');
    var u = m && m.getAttribute('content');
    if (!u) return '';
    try { var x = new URL(u, location.href); return x.host === location.host ? x.href : location.origin + x.pathname; } catch (e) { return ''; }
  }
  function load(src) {
    return new Promise(function (ok, no) { var i = new Image(); i.onload = function () { ok(i); }; i.onerror = no; i.src = src; });
  }
  // The headline's font, when the page has it; Georgia after 2.5 seconds or on Save-Data.
  function fonts(t) {
    if (!document.fonts || !document.fonts.load) return Promise.resolve();
    var all = Promise.all([document.fonts.load('700 80px "Playfair Display"', t), document.fonts.load('700 80px "Playfair"', t)]).catch(function () {});
    return Promise.race([all, new Promise(function (ok) { setTimeout(ok, 2500); })]);
  }
  // "Gambia \u00b7 Politics": the kicker, with the country from the masthead when the kicker
  // names only the topic (pages built before Dec 2026).
  function kicker() {
    var meta = document.querySelector('.story-head .meta-kick') || document.querySelector('.story-head .meta');
    var t = '';
    if (meta) {
      var c = meta.cloneNode(true);
      [].forEach.call(c.querySelectorAll('button,.asj-listen,[hidden]'), function (b) { b.parentNode.removeChild(b); });
      t = text(c);
    }
    var country = text(document.querySelector('.masthead > a:not(.brand-lockup)'));
    if (country && t.indexOf(country) < 0) t = t ? country + ' \u00b7 ' + t : country;
    return t;
  }
  function wrap(g, words, width) {
    var lines = [], line = '';
    for (var i = 0; i < words.length; i++) {
      var tryLine = line ? line + ' ' + words[i] : words[i];
      if (g.measureText(tryLine).width <= width) { line = tryLine; continue; }
      if (!line) return null;
      lines.push(line);
      line = words[i];
      if (g.measureText(line).width > width) return null;
    }
    if (line) lines.push(line);
    return lines;
  }
  // The box round the lit (green) country on the share card's map. Every pixel, and a
  // looser green than scripts/share-image.ps1 uses: on a story card saved before Dec 2026
  // Gambia is a line one pixel high whose green the JPEG has washed out (green 36 above
  // red and blue at best, live check 7 Dec 2026). Land and borders sit under 10.
  function lit(img) {
    var c = document.createElement('canvas');
    c.width = 560; c.height = 600;
    var g = c.getContext('2d');
    g.drawImage(img, 640, 15, 560, 600, 0, 0, 560, 600);
    var d = g.getImageData(0, 0, 560, 600).data, x0 = 1e4, y0 = 1e4, x1 = -1, y1 = -1;
    for (var y = 0; y < 600; y++) {
      for (var x = 0; x < 560; x++) {
        var i = (y * 560 + x) * 4, gr = d[i + 1];
        if (gr > 100 && gr - d[i] > 25 && gr - d[i + 2] > 25) {
          if (x < x0) x0 = x;
          if (x > x1) x1 = x;
          if (y < y0) y0 = y;
          if (y > y1) y1 = y;
        }
      }
    }
    if (x1 < 0) return null;
    var w = x1 - x0 + 1, h = y1 - y0 + 1;
    return { x: 640 + x0 + w / 2, y: 15 + y0 + h / 2, size: Math.max(w, h) };
  }
  function draw(img, head) {
    var W = 1080, H = 1920, PAD = 90, c = document.createElement('canvas');
    c.width = W; c.height = H;
    var g = c.getContext('2d');
    // The card's own background, so the map's edge disappears into it.
    g.drawImage(img, 0, 0, 40, 40, 0, 0, 40, 40);
    var p = g.getImageData(20, 20, 1, 1).data;
    g.fillStyle = 'rgb(' + p[0] + ',' + p[1] + ',' + p[2] + ')';
    g.fillRect(0, 0, W, H);
    var x = rtl ? W - PAD : PAD, width = W - 2 * PAD;
    g.textAlign = rtl ? 'right' : 'left';
    g.direction = rtl ? 'rtl' : 'ltr';

    // Kicker, spaced like the share card's. Arabic and Amharic have no monospaced face on
    // most phones, and spacing breaks Arabic's joined letters, so they get the plain sans.
    var k = kicker().toUpperCase(), plain = rtl || lang === 'am';
    g.font = plain ? '600 40px system-ui,sans-serif' : '34px ' + MONO;
    g.fillStyle = '#5fbf6a';
    if (!plain && 'letterSpacing' in g) g.letterSpacing = '6px';
    while (k.length > 4 && g.measureText(k).width > width) k = k.slice(0, -2).replace(/\s+$/, '') + '\u2026';
    g.fillText(k, x, 262);
    if ('letterSpacing' in g) g.letterSpacing = '0px';

    // The largest headline that fits in at most seven lines.
    var words = head.split(' '), lines = null, size = 54;
    var sizes = [104, 96, 88, 80, 72, 64, 58, 54];
    for (var i = 0; i < sizes.length && !lines; i++) {
      g.font = '700 ' + sizes[i] + 'px ' + SERIF;
      var l = wrap(g, words, width);
      if (l && l.length <= 7) { lines = l; size = sizes[i]; }
    }
    if (!lines) { g.font = '700 54px ' + SERIF; lines = wrap(g, words, width) || [head]; }
    g.fillStyle = '#f4f1ea';
    var lineH = Math.round(size * 1.12), y = 330 + size;
    for (var j = 0; j < lines.length; j++) { g.fillText(lines[j], x, y); y += lineH; }

    // The map with the story's country lit: the right of the share card, as large as the
    // space under the headline allows.
    var top = y - lineH + Math.round(size * 0.35) + 50, bottom = 1600, room = bottom - top;
    var sc = Math.min(1.8, room / 600, (W - 60) / 560);
    if (sc > 0.55) {
      var dw = 560 * sc, dh = 600 * sc, mx = (W - dw) / 2, my = top + (room - dh) / 2;
      g.drawImage(img, 640, 15, 560, 600, mx, my, dw, dh);
      // A country too small to see (under 40px across on the share card: Gambia, Togo,
      // Rwanda) gets the share card's lime ring. A share card that already has its ring
      // counts the ring as the country, so it is not ringed twice.
      var box = lit(img);
      if (box && box.size < 40) {
        var rad = Math.max(22, box.size / 2 + 14) * sc, cx = mx + (box.x - 640) * sc, cy = my + (box.y - 15) * sc;
        g.beginPath();
        g.arc(cx, cy, rad, 0, 2 * Math.PI);
        g.lineWidth = 14; g.strokeStyle = 'rgb(' + p[0] + ',' + p[1] + ',' + p[2] + ')'; g.stroke();
        g.lineWidth = 6; g.strokeStyle = '#86cf55'; g.stroke();
      }
    }

    // The name, as on the share card, and the address a reader can type. WhatsApp lays
    // its name bar over the top of a Status and its reply box over the bottom, so the
    // picture keeps 190px clear at each end.
    g.textAlign = 'left';
    g.direction = 'ltr';
    g.font = '700 66px ' + SERIF;
    var name = 'The African Street ';
    g.fillStyle = '#f4f1ea';
    g.fillText(name, PAD, 1672);
    g.fillStyle = '#4caf50';
    g.fillText('Journal', PAD + g.measureText(name).width, 1672);
    g.font = '30px ' + MONO;
    g.fillStyle = '#948e85';
    g.fillText('africanstreetjournal.com', PAD, 1726);
    return c;
  }

  var file = null;
  function share() {
    var data = { files: [file], text: text(h1) + '\n' + url };
    if (!navigator.canShare(data)) data = { files: [file] };
    return navigator.share(data);
  }
  function done() { btn.disabled = false; btn.removeAttribute('aria-busy'); }
  function failed(e) {
    if (e && e.name === 'AbortError') return;
    if (e && e.name === 'NotAllowedError' && file) {
      if (status) status.textContent = READY;
      return;
    }
    // It cannot work here; take the button away rather than leave a dead one.
    if (btn.parentNode) btn.parentNode.removeChild(btn);
  }
  btn.addEventListener('click', function () {
    if (btn.disabled) return;
    if (status) status.textContent = '';
    if (file) { share().catch(failed); return; }
    var src = cardUrl(), head = text(h1);
    if (!src || !head) { failed(); return; }
    btn.disabled = true;
    btn.setAttribute('aria-busy', 'true');
    Promise.all([load(src), fonts(head)]).then(function (r) {
      var c = draw(r[0], head);
      return new Promise(function (ok, no) { c.toBlob(function (b) { if (b) ok(b); else no(); }, 'image/jpeg', 0.88); });
    }).then(function (blob) {
      file = new File([blob], 'african-street-journal.jpg', { type: 'image/jpeg' });
      done();
      return share();
    }).catch(function (e) { done(); failed(e); });
  });
}());

/* Story pages are written once and kept for weeks, and this file is the one script all
   of them load. So it is also how a kept page gets what was built after it: the story
   kit (locator map, the figure from Signals, follow button, earlier stories). The
   number below is the kit's version; raise it when story-kit.js changes. */
(function () {
  // A translated story's page carries no kit. One built before 24 Dec 2026 is put in the
  // order the builder now writes: sources, one row to share, the translation question.
  var story = document.querySelector('article.story');
  if (window.ASJ_STORY_KIT && story) {
    var row = story.querySelector('.share-after'), src = story.querySelector('.src'), ask = story.querySelector('.asj-fb');
    if (row && src && (row.compareDocumentPosition(src) & 4)) {
      var head = src.previousElementSibling;
      if (head && head.matches('h2.section-label')) story.insertBefore(head, row);
      story.insertBefore(src, row);
      Array.prototype.forEach.call(row.querySelectorAll('.share-label,.share a:not(.share-wa)'), function (el) { el.remove(); });
      if (ask) story.insertBefore(ask, row.nextSibling);
    }
    try { newest(); } catch (e) {}
  }
  // The page of an earlier day gives the country's newest stories in the reader's language, in
  // place of the lists of its own day (what story-kit.js does in English). They are read from
  // the country's page in that language, which the list links to; on it stories run newest
  // first, so whatever stands above this one is newer.
  function newest() {
    var nav = document.querySelector('nav.related'), all = nav && nav.querySelector('a.open[href]');
    var when = story.querySelector('time[datetime]');
    if (!all || !when || !(Date.now() - Date.parse(when.getAttribute('datetime')) > 36 * 3600 * 1000)) return;
    var reveal = function () { nav.style.visibility = ''; };
    // On a laptop the list stands beside the story: kept out of sight until the answer is in.
    if (nav.getBoundingClientRect().top < window.innerHeight * 1.5) { nav.style.visibility = 'hidden'; setTimeout(reveal, 1500); }
    fetch(all.href).then(function (r) { if (!r.ok) throw new Error(String(r.status)); return r.text(); }).then(function (text) {
      var doc = new DOMParser().parseFromString(text, 'text/html'), ul = document.createElement('ul');
      ul.className = 'asj-kit-latest';
      Array.prototype.some.call(doc.querySelectorAll('nav.related li a'), function (from) {
        if (from.pathname === location.pathname || ul.children.length === 4) return true;
        var topic = from.querySelector('.rel-topic'), label = topic ? topic.textContent : '';
        var head = from.textContent.replace(label, '').trim();
        if (!head || !/^\/[a-z-]+\/[a-z]{2}\/[a-z0-9-]+\/$/.test(from.pathname)) return false;
        var li = document.createElement('li'), a = document.createElement('a'), tag = document.createElement('span');
        a.href = from.pathname;
        tag.className = 'rel-topic';
        tag.textContent = label;
        if (label) a.appendChild(tag);
        a.appendChild(document.createTextNode(head));
        li.appendChild(a);
        ul.appendChild(li);
        return false;
      });
      if (ul.children.length < 2) return;
      Array.prototype.forEach.call(nav.querySelectorAll(':scope > ul, :scope > h2'), function (x) { x.remove(); });
      var title = document.createElement('h2');
      title.className = 'section-label';
      title.textContent = nav.getAttribute('aria-label') || '';
      nav.insertBefore(ul, nav.firstChild);
      nav.insertBefore(title, ul);
    }).then(reveal, reveal);
  }
  if (!story) return;
  var me = document.currentScript, src = (me && me.src) || '';
  // Save and the text size (reader-tools.js), on every story page in every language.
  if (!window.ASJ_TOOLS) {
    var t = document.createElement('script');
    t.src = (src ? src.replace(/share\.js(\?.*)?$/, '') : '/') + 'reader-tools.min.js?v=229';
    t.async = true;
    document.head.appendChild(t);
  }
  // A translated story's page has only Listen from the kit (window.ASJ_LISTEN, its words).
  if (window.ASJ_STORY_KIT && !window.ASJ_LISTEN) return;
  var s = document.createElement('script');
  s.src = (src ? src.replace(/share\.js(\?.*)?$/, '') : '/') + 'story-kit.min.js?v=229';
  s.async = true;
  document.head.appendChild(s);
}());
