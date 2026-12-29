# The African Street Journal: design rules

This file is the one place the paper's look is written down. Before changing a colour, a
font or a tap target, check it against these rules. The values in `styles.css` (the app)
and in the `$css` block of `scripts/build-static-pages.ps1` (every generated page, written
out as `static-pages.css`) are the source; this file explains them.

## Who we design for

- A reader on a mid-range or budget Android phone, often on prepaid mobile data, often
  outdoors. Every kilobyte costs them money, and every tap is a thumb.
- Readers of eight languages besides English: French, Portuguese, Swahili, Arabic
  (right to left), Amharic (Ge'ez script), Hausa, Somali and Zulu.
- Readers who arrive from a WhatsApp share, land on one story and decide in seconds
  whether to stay.

## The signature

The map of Africa is the front page. A shade of green on it means one
thing: day or night, right now, with the big cities' lights on after dark. The country of
the story showing in the card has a white outline and a pin, which move as the stories
slide. Until 27 Dec 2026 today's top countries were lit lime green and quiet ones greyed;
the owner read the lit ones as places where it was morning. Hovering a country shows its
top headline. Nothing else on the home page competes with it.

Today's top stories are written into the front page's own HTML at every edition
(`scripts/build-home-front.ps1`), as links to their pages, so a reader on a slow
connection sees headlines before any script arrives; app.js repaints them in place. The
name scales with the screen's height, so a 768px screen shows more of the map.

The continent is big and the six top stories slide in one card under it, on every screen
(24 Dec 2026, the owner's layout). The page is one screen on every device, with nothing to
scroll to (25 Dec 2026, the owner's call: on a computer it used to scroll). The continent
takes all the height that the name, the card and the country strip leave; to give it more,
a short window puts the name in the top bar, the date and the count beside the map, and the
card on one row. Never put the stories beside the map: that left it about 245px tall in a
laptop window at 150%, and it is about 375px now. Nothing may sit on the map: its key ends
in the open sea west of Namibia at every size.

These positions and sizes are locked: they change only when the owner asks. Features and
fixes that leave them in place are welcome (`CLAUDE.md`, `scripts/test-front-lock.ps1`).

## Colour

Two themes, light by default (since 11 Nov 2026). Colours are CSS variables on `:root` and
`:root[data-theme="light"]`; never write a raw colour where a variable exists.

| Role | Dark | Light |
| --- | --- | --- |
| Page | `--bg` #131313 | #f5f2eb (paper) |
| Text | `--text` #e8e6e3 | #1c1b19 |
| Secondary text | `--text-dim` #8a847b | #686259 |
| Rules | `--rule` #2a2a2a | #d9d2c5 |
| Accent green | `--green` #4caf50 | #2a6f2e |
| Map land | `--map-green` #439447 | #439447 |
| Rise / fall | `--up` / `--down` | `--up` / `--down` |

- Secondary text must keep a contrast of at least 4.5:1 on its background (the story-page
  footer measured 5.4:1 in Dec 2026).
- Green means the paper and "go". Red and amber are kept for falls and warnings.
- The WhatsApp button is WhatsApp green (`#1f7a46`) with white text, the one place a
  brand colour is borrowed, because readers recognise it.

## Type

- **Headlines and the name:** `'Playfair Display','Playfair',Georgia,serif` (`--serif`).
  Playfair Display has no Hausa hooked letters (ɓ ɗ ƙ ƴ), no naira or cedi sign (₦ ₵),
  no ɛ ɔ and no ṣ. The second family, Playfair, is the newer version by the same
  designer; it is loaded with a `text=` subset of only those letters, so it costs a few
  KB and only on a page that uses them. Any new display font must pass the same test:
  draw ɓ ɗ ƙ ƴ ẹ ọ ṣ ŋ ɛ ɔ ₦ ₵ in it before adopting it. Fonts tested in Dec 2026 that pass:
  Playfair, Noto Serif Display, Noto Serif, EB Garamond, Merriweather, Charis SIL, Inter.
  Every Fontshare font tried failed, and their licence bars a public repository.
- **Everything else:** the phone's own sans (`--sans`): no download, and it covers every
  script we publish.
- **Labels and figures:** `--mono`, sparingly.
- Readers on Save-Data or 2G/3G get no web font at all; Georgia stands in.
- Body text 17-18px on story pages, line height 1.6, at most 65 characters a line.

## Spacing and touch

- Every link or button a reader taps is at least 44px tall, and a main action is 48px or
  more (Follow and the WhatsApp channel at the end of a story). Text links inside a
  sentence are the exception.
- A page has a 20px side margin on phones and never scrolls sideways.
- One main action per block. Say what is behind it ("Ask the desk about this story", not
  "Learn more").

## Motion

- Motion explains something: the map assembling, the lead country breathing three times,
  Ask's steps ticking off as the desk works. A figure never counts up: until it stops it is
  a wrong number (market movers did, until 24 Dec 2026).
- It always stops: no endless loops except the city strip, which pauses on touch. The
  top-stories card moves on by itself for one round, then rests on the first
  story; any touch or keyboard focus stops it at once.
- A carousel follows component.gallery's checklist: an on-screen control besides
  swiping (the dots are a "next story" button with a 30px tap area; computers add two arrows), and a slide that is
  off the card can't be tabbed to or read out (`inert`).
- `prefers-reduced-motion`, Save-Data and slow phones get the finished state at once.
- No video, no 3D library, no animation framework. CSS and a few lines of canvas only.

## Words are design too

- Every story names and links its sources; say so where readers decide (the footer
  promise, the share card).
- AI-written text is labelled as AI-written, and background knowledge is labelled
  "general knowledge, not our reporting".
- No AI-generated images, ever, next to reporting.

## The footer

Every generated page ends with the same footer (`$footerHtml` in the builder): the name set
large, the promise, follow buttons (WhatsApp first), the 55 countries folded into five
regions, and the pages about the paper. The countries are listed there and nowhere else on
the page. The WhatsApp button at the end of a story reads its address from that footer.

## The top bar

The same on every page (24 Dec 2026): the name, then the sections, then the language. From
800px the sections are named in the bar (Markets, Week ahead, Countries) beside About; on a
phone one button, "Menu", holds everything in two groups: "Read" (Markets, Week ahead,
Topics, All countries) and "The paper" (About, Contact, Corrections, Privacy, then the
paper's accounts). No icons without words, and one text size and baseline across the bar.
On narrow phones the name shrinks so that Menu and the longest language name still fit at
320px. `info-panel.js` gives pages built before then the same bar.

## The story page and the country page

A story reads in one order wherever it is opened (24 Dec 2026): headline, standfirst,
byline naming every outlet, the text, Why it matters, the map card, Sources, one row to
share (WhatsApp, Copy link, and the phone's own share or status picture), Related coverage,
three more stories from the country, and last one box to follow it. Nothing that asks the
reader for something stands between the story and the next one.

There is one design for each, in two places: the story's own page (`article.story` in
`static-pages.css`) and the story screen in the app (`.story-reader-*` in `styles.css`);
the country's page (`.cc-head`, `.cc-tabs`, `.cc-row`) and the country in the app
(`.cv-*`). Change the two together. `story-kit.js` and `share.js` put older kept pages in
the same order.

## Changing language

There is one place to change language on every page: the button in the masthead, last in
the bar, which says the language by name ("English", "Kiswahili") at every width, with no
globe and no code (24 Dec 2026). Its list has two groups: the editions that cover all of
Africa, and those that carry their region's news, with the countries they cover. On the
front page app.js draws it and switches the page in place; on every other page the
builders write it into the HTML (`scripts/lang-menu.ps1`), so it works with no script, and
each language links to this page's translation when there is one. Do not add language links
to the menu or the footer again; the owner asked for a single place (Dec 2026). A
story's own "Soma kwa Kiswahili" line under its opening is an offer of that story, not a
second switcher, and stays.

## Tools under a story (25 Dec 2026)

One row under the byline, the same in the app and on a story's own page: Listen, Save, text
size. The first two are words, not icons alone; the size control shows three dots, one filled
per step, and starts at normal. The site never enlarges text by itself: the owner asked for
that, and this control belongs to the reader. The row must leave the opening sentence on a
phone's first screen.

- **Save** keeps the whole story and its photo on the device. The list is a sheet from the
  bottom on a phone and a box in the middle on a computer.
- **Listen** on a list of stories opens a bar at the foot of the screen: pause, the story being
  read (tap to open it), next, stop. The story is tinted in the list. The page never scrolls by
  itself while it reads.
- **Menus:** one open at a time, whichever way they are opened, and Escape closes the top one.

## A finger on the map, and the podcast (28 Dec 2026)

- **A finger cannot point.** A mouse reads a country's headline by resting on it; on a touch
  screen the first tap does that job: the country is marked and the card under the map shows
  its top story (its rate, in the money view), with "8 stories" to open it. The second tap, or
  the card, opens the country. A tap on the sea brings the top stories back.
- **The card never changes its size.** Whatever takes the place of the sliding stories lies
  over them (`.hf-pick`).
- **The podcast has a button on the front page**, not only a line in the Menu: in the top bar
  on a phone, in a card under the date on a computer. There the button shows the time; the
  listening bar appears only over a country, the wire or a story, never over the top stories.

## Find a country (25 Dec 2026)

The count at the top of a country page (15/55, with a magnifying glass) opens the list of
countries by name; so does the Menu. Full screen on a phone, so the keyboard never covers the
answers. The phone's Back closes it, and after a choice goes back to the country before.

## Guess the country (25 Dec 2026)

`/guess/` is a page of the paper, not a game with its own look: same masthead, same green as
the map, the country's outline as the picture. Each guess is a bar that fills as it gets
closer. It ends on the country's own headlines, which is the point of it. On a phone the
names open above the box, because the keyboard covers what is below.

## Rate, farming and country-file pages (25 Dec 2026)

Pages for people who arrive from a search with one question. Rules:

- **The answer comes first**, in the largest type after the title: "1 US dollar = 129.96
  Kenyan shillings", "In December: harvest maize". Tables, history and news come after it.
- **Every figure says when it is from.** Nothing more than three years old is shown as a fact
  about today; leave the line out instead.
- **Say what is missing.** "We have no FAO planting calendar for Nigeria", never an empty table.
- **One line on a chart, one colour,** its lowest and highest value at the side, its first and
  last day under it, and the same record as figures below for people who cannot use a chart.
  A currency that is fixed to the dollar gets a sentence, not a flat line.
- Every page works for all 55 countries or says why it does not.

## Share cards

A story shared to WhatsApp, X or Telegram shows its own card (`scripts/share-image.ps1`):
the headline over the map with the story's country lit. A country under 40px across on the
card (Gambia, Rwanda, Togo, Lesotho) and the island states, which the map does not draw,
get a lime ring, so a reader can see where the story is in a small preview (Dec 2026).
The country cards (`og/<cc>.jpg`, shown for a link to a country page) carry the same
ring (`tools/og/ring-og-cards.ps1`).

On a phone, the share row also offers a **Status image** (`share.js`): a tall 1080 x 1920
picture of the story for WhatsApp Status, where much of Africa passes news on and a link
shows as a bare line. It is the share card rearranged: kicker, headline, the map with the
country lit (ringed when small), the name and the address, with the story's link in the
caption. The reader's own phone draws it from the share card when they tap, so it costs
no data until then and nothing is uploaded; 190px stay clear at the top and bottom, where
WhatsApp lays its name bar and reply box. Browsers that cannot hand a picture to another
app never see the button.

## Phones: one section, one story at a time (24 Dec 2026)

- **Nothing folds.** The owner dislikes rows that open and close. Signals shows one section
  at a time, picked from a row of tabs (`renderSignalsTabs`); Overview is the glance cards.
- **A country's list** is read top to bottom: skimming headlines is faster than swiping past
  them. A tap opens the story itself.
- **In an open story, swipe** left for the next and right for the one before, in the order of
  the list the reader came from (`readerSwipe`); mirrored in Arabic. The header says "2/7".
  Computers get arrows there, and the arrow keys.
- **The converter** (`converter.js`, on country pages and `/markets/`) turns any currency
  into any other: African countries first, commas while typing, millions also in words.

## A photo of its own for every story (24 Dec 2026)

The owner's words: "unique pictures for every story", in all 55 countries, recent, free, and
good enough to feel like a news source. `scripts/find-story-photos.ps1` runs each morning
before the pages are built and writes `data/story-photos.json`; no money.

- **Every story has one, today's and every day's** (owner, 24 Dec 2026). In this order: what
  the story names (its person, its ministry, its town); a hand-picked photo from the paper's
  own library that shows the story's subject; a fresh search for that subject in the country;
  the best the library has left. Once a photo is on a story it stays there.
- It never searches by keyword. It finds what a story names (a person, a company, an office)
  on Wikipedia, then takes the newest unused good photo from that subject's own collection on
  Wikimedia Commons. Without one, a photo of the story's subject in its own country
  ("Roads in Kenya"), which must show that subject.
- Taken in 2012 or later, sharp, free to use, credited on the story. Not used again for 45
  days. No maps, logos, workshops, satellite images or group photos.
- A story about deaths, attacks or illness shows only a place or an institution.
- **Nobody the story does not name.** No unnamed person's face beside any story, and none at
  all beside harm. An obituary shows the one who died or nothing. A company's photo must have
  its name in the title.
- Judged by eye on 24 Dec 2026, 102 of the first 211 were refused. So: no child beside any
  story; a named person only when alone in the photo; a foreign body (the IMF) only by its own
  building; another university, park or bank never stands in for the one in the story; never just any building, street or river of the country; a sport story only sport.
- A free Google model looks at each choice as a photo editor would and turns down what is
  blurred, unrelated or in the wrong mood. Then a second one measures the faces alone: 22 of
  the first 155 photos had a stranger's face on them, and one look had passed them all. A photo
  nobody could look at is left out, unless it is the named person's own portrait. "Photo trial" on the Actions page runs the whole search and
  publishes nothing; its page of pictures is under Artifacts. To take a photo off by hand, add its file name to
  `data/story-photos-never.txt`.
- **A plain view beats a wrong picture.** Where nothing suits a story, it gets a view of its
  country, never another subject. An obituary without a photo of the one who died does too.
- **The library** (`data/photo-library/<country>.json`): free, recent photos of each country's
  markets, courts, ports, clinics, farms and streets. The first 3,861, about 70 a country, were
  picked by eye on 24 and 25 Dec 2026 out of 6,500 (`"eye": true`), and go before the others.
  Out: children, faces a friend would know, group photos, handshakes, signs, blur, and photos
  filed under the wrong country (a Romanian castle under Luanda). `photo-library.yml` tops it
  up once a day with a free model that nothing else here uses. Beside harm: no people, nothing
  cheerful, no leisure. Two shots of one scene stay ten days apart.
- In a country's list the first story's photo runs across a phone and the others sit beside
  the headline, an inch wide. The text keeps its size.
- The pictures come from Wikimedia's own servers, which allow it; 250 a day saved here would
  outgrow the site in months. One that is taken down leaves no gap.
- `scripts/test-story-photos.ps1` holds the mistakes made on the way (tear gas beside a
  business survey, a school race beside a stroke).

## The Atlas on a phone (24 Dec 2026)

One page, nothing to scroll: name, tabs, a slim bar, the map, its legend. The map takes what
the rest leaves of the screen (`syncMobileAtlasStage`). The legend is under the map and names
only what that country's map shows: no Seaport for Chad (`updateAtlasLegend`). Fullscreen is
in the bar, not on the country. All 55 were measured on eight phones and languages.

## The Atlas as a map (27 Dec 2026)

The country keeps the green relief; everything round it is quiet: pale land, blue-grey sea,
names in italics for water and small sans for neighbours. Only two things may stand out on
the country: the white-ringed pins of today's stories and the ring round a chosen place.

- A tap always answers with one card, at the foot of the map and never over the place itself.
- Nothing on the page moves when a card, the Find box or a pin comes or goes: all lie over the map.
- Pins closer than they are wide are eased apart, a few pixels each.
- A town's name follows the checked list of cities, not the map file's old spelling.
- With data saver on, the plain map is drawn and `atlas.js` fetches nothing extra.

## How it moves on a phone (24 Dec 2026)

The owner likes how smooth X feels. On phones:

- Reading down, the bars step aside; the first move up brings them back.
- News, each Signals tab and Atlas follow the finger from one to the next, and each opens
  where the reader left it. Another country starts afresh.
- A story rises over the list, and goes away with Back or a long pull down from its top.
- A photo's place is held in grey, so the words never jump when it comes.
- Nothing moves for readers who ask their phone for less motion.

## File photos

Some story pages carry a file photo of what the story is about (Dec 2026). Two lists feed
it: `data/photos.json` (central banks, parliaments and capitals, one entry per country
and kind) and `data/photos-more.json` (one entry per line: named public figures, cities
and regions, airports, ports, dams, mines, universities, hospitals, stock exchanges, and
the farms and fuel depots behind each country's main crops and energy).
`tools/photos/fetch-photos.ps1` makes the files: 720 x 405 for places and things in
`photos/`, `photos/places/` and `photos/things/`, and 400 x 500 head-and-shoulders
portraits in `photos/people/`.

- Only freely licensed pictures from Wikimedia Commons (no non-commercial, no-derivatives
  or fair-use files), credited in the caption with the author, the licence and a link to
  the source. Never the outlets' own photos: they are theirs, and our stories link them
  instead.
- Never a picture that claims to show the event. The caption opens "File photo" and gives
  the year the picture was taken. Portraits are of named public figures only (presidents
  past and present, prime ministers, speakers, opposition and faction leaders), never
  private people. They sit small beside their caption, not across the page.
- Which photo: a named institution or person in the headline first, then a city or the
  capital, then a topic photo (an airport story gets the country's main airport). The
  earliest name in the headline wins. A topic photo is skipped when the headline names a
  different airport, mine, port or hospital, and a crop photo only fits a story about
  that crop. When nothing in the headline has a picture, a sports story gets the national
  stadium, a political one the parliament, and any other the capital (Dec 2026: the owner
  wants every story illustrated). Topic photos now also cover national stadiums, top
  courts, power stations and landmarks for tourism stories.
- A story about deaths, attacks, floods, fire, disease, funerals, robbery, sinkings or
  people missing gets no photo, so a sunny skyline or a smiling minister never sits
  beside a tragedy.
- Readers on Save-Data or a 2G/3G connection never download it; the page loads it lazily
  for everyone else (about 50 KB, portraits about 25 KB).

## Related coverage

A story page lists the other stories on the same subject from the same country, in the
order they happened, with this story marked in the line (`scripts/story-threads.ps1`).
An older story whose subject has moved on points to the newest one just under its byline
("Newer on this"). Two stories are on one subject when their headlines share a word that
is not a name and their headlines and summaries share phrases that few of that country's
stories carry; a shared president's name alone never links them.

## The week ahead

`/week-ahead/` lists what our own reporting says is set for the next 14 days: votes,
central bank decisions, budgets, court dates, deadlines (`scripts/week-ahead.ps1`).
Every line is a sentence from one of our stories of the last 30 days and links it, so
every date has a named source; we add no dates of our own. The end of a range ("runs
until 10 December") is left out, a bare weekday counts only in a line that plainly looks
ahead, and a story that a later report says was postponed or called off drops off. So does a
date in another century ("24 December 1986") or the date of the report itself.

The page opens on one day, with a button for each day and a list of countries to choose from
(24 Dec 2026; it was 27 phone screens of every day at once). Each entry leads with the line
that says what is coming, and names the story it is from underneath. Without a script every
day shows and the buttons jump to it.
