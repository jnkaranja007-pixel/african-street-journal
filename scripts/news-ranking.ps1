#Requires -Version 5.1
<#
.SYNOPSIS
  Shared, deterministic ranking helpers for the ASJ news desk.
.DESCRIPTION
  This file has no side effects. fetch-news.ps1 dot-sources it to score and select
  candidates, while test-news-ranking.ps1 exercises the same production functions.
  Scores stay decomposed so an editor can see why an item ranked instead of trusting
  one opaque number.
#>

$script:NEWS_STOP = @{}
foreach ($word in @(
  # English
  'about','after','against','among','announced','around','because','been','before','being','between','could','during',
  'from','have','into','more','most','over','said','says','should','since','than','that','their','them','then','there',
  'these','they','this','those','through','under','until','were','what','when','where','which','while','will','with',
  'would','your','news','report','reports','article','appeared','first','outlet','source','according',
  # French
  'avec','apres','avant','contre','dans','depuis','entre','leurs','plus','pour','selon','sous','tout','tous','une',
  'des','les','aux','sur','par','que','qui','est','sont','avoir','fait','cette','comme','premier','agence','presse',
  # Portuguese and Spanish
  'para','desde','sobre','entre','como','esta','este','estos','estas','pero','porque','donde','cuando','tiene','una',
  'uno','unos','unas','los','las','del','con','por','mais','uma','dos','das','seu','sua','pelo','pela','nao','sem',
  # Feed boilerplate and low-signal desk language
  'post','entrada','publico','publicado','information','actualite','website','read','full','story','latest','today'
)) { $script:NEWS_STOP[$word] = $true }

$script:NEWS_CANON = @{
  'journaliste'='journalist'; 'journalistes'='journalist'; 'journalists'='journalist'; 'periodista'='journalist'; 'periodistas'='journalist'
  'francais'='french'; 'francaise'='french'; 'francaises'='french'; 'frances'='french'; 'franceses'='french'
  'arrestation'='detained'; 'arrestations'='detained'; 'arrested'='detained'; 'detention'='detained'; 'detained'='detained'
  'detenu'='detained'; 'detenus'='detained'; 'detenido'='detained'; 'detenidos'='detained'
  'elections'='election'; 'electoral'='election'; 'elecciones'='election'; 'eleicao'='election'; 'eleicoes'='election'
  'gouvernement'='government'; 'gobierno'='government'; 'governo'='government'; 'governments'='government'
  'presidente'='president'; 'presidents'='president'
  'dette'='debt'; 'dettes'='debt'; 'deuda'='debt'; 'divida'='debt'
  'hopital'='hospital'; 'hopitaux'='hospital'; 'hospitales'='hospital'
  'sante'='health'; 'salud'='health'; 'saude'='health'
  'justice'='court'; 'justicia'='court'; 'tribunal'='court'
  'petrole'='oil'; 'petroleo'='oil'; 'petroleos'='oil'
  'senat'='parliament'; 'senado'='parliament'
  'patrimoine'='heritage'; 'patrimonio'='heritage'
  'gamou'='mawlid'; 'maouloud'='mawlid'; 'mouloud'='mawlid'
}

$script:NEWS_TOPIC_RULES = [ordered]@{
  Health      = @('health','hospital','clinic','doctor','nurse','outbreak','cholera','malaria','vaccine','disease','medicine')
  Education   = @('school','university','student','teacher','education','exam','classroom','college')
  Climate     = @('climate','flood','drought','rainfall','storm','cyclone','wildfire','heatwave','emissions')
  Agriculture = @('agriculture','farmer','farming','harvest','crop','maize','wheat','rice','cassava','sorghum','cocoa','coffee','tea','cotton',
                  'cashew','livestock','cattle','pastoralist','fisheries','fishermen','irrigation','fertilizer','agribusiness','food security')
  News        = @('crash','collision','rollover','killed','dead','injured','fire','explosion','missing','rescue')
  Tech        = @('technology','digital','telecom','internet','broadband','startup','fintech','mobile money','software','cyber',
                  'satellite','data centre','data center','e-commerce','artificial intelligence','innovation hub')
  Sport       = @('football','soccer','basketball','athletics','tournament','league','cup final','olympic','sport')
  Culture     = @('culture','heritage','music','film','book','artist','museum','festival','theatre','fashion','mawlid','eid',
                  'pilgrim','pilgrims','pilgrimage','religious','faith')
  Business    = @('inflation','interest rate','monetary policy','policy rate','bank','budget','tax','debt','bond','gdp','economy','currency','exchange rate','export','import','trade',
                  'investment','investor','business','market','company','industry','mine','mining','oil','gas','fuel','power','electricity',
                  'jobs','wage','unemployment','tariff','levy','price','factory','manufacturing','aluminium','aluminum','refinery',
                  'transport','bus','buses','rail','railway','port','shipping','airline')
  Politics    = @('election','parliament','minister','president','government','court','ruling','law','bill','constitution','protest',
                  'strike','sanctions','treaty','summit','diplomat','security','attack','military','police','crime','fraud','corruption',
                  'charges','mayor','mayoral','municipal','candidate','refugee','detained','journalist')
}

# Events that change a country: war, a coup, an epidemic, a disaster. Until 18 Nov 2026
# this also held 'killed', 'dead', 'death', 'fatal', 'crash' and 'attack', so every
# casualty report scored as urgent and road crashes, single murders and mass shootings
# rose to the top of the paper. The owner asked for the Wall Street Journal's balance:
# killings lead only when they change how a country is governed or how its economy runs.
$script:NEWS_URGENT = @('war','coup','ceasefire','outbreak','cholera','ebola','mpox','flood','drought','cyclone',
                        'dengue','yellow fever','diphtheria','measles','meningitis','anthrax','marburg','lassa','polio',
                        'floods','flooding','landslide','landslides','storm','storms','heavy rains','extreme weather','weather',
                        'wildfire','famine','evacuation','emergency','hostage','refugee','health crisis','epidemic','malaria')
# Routine harm: crime, crashes and killings. A story built on these words, with no policy
# or economic consequence in its headline or summary, is marked down (Get-NewsScore).
# Phrases only where a single word would catch other news ('shot dead', not 'shot').
$script:NEWS_ROUTINE_HARM = @('killed','kills','kill','killing','killings','dead','death','deaths','died','dies','fatal','fatally',
                              'murder','murdered','murders','stabbed','shot dead','shooting','shootings','gunmen','gunman',
                              'bandits','robbery','robbers','lynched','lynching','bodies','corpse','massacre','beheaded',
                              'crash','crashes','collision','rollover','accident','drowned','drowning','capsize','capsized',
                              'attack','attacks','attacked','abducted','abduction','kidnapped','kidnapping','ransom','injured',
                              'drowns','stabbing','murders')
# The African lens: an insurgency or civil war decides who controls territory and who
# governs (the Sahel, Sudan, eastern Congo, Somalia, northern Mozambique). Harm by these
# actors is conflict news, not crime, and is not marked down. Bandits, robbers and a
# single killer are not here: that is crime. Used by scripts/wsj-standards.ps1 too.
$script:NEWS_CONFLICT_ACTORS = @('jihadist','jihadists','jihadi','insurgent','insurgents','insurgency','rebel','rebels',
                                 'militia','militias','boko haram','iswap','islamic state','al shabaab','shabaab','jnim',
                                 'al qaeda','m23','rapid support forces','rsf','adf','allied democratic forces','ambazonia',
                                 'ambazonian','separatist','separatists','junta','mutiny','mutineers','ceasefire','peace deal',
                                 'peace talks','armed forces','army','troops','armed group','armed groups','security forces',
                                 'wagner','mercenaries','africa corps','spla','spla io','splm io','sspdf','factions',
                                 'communal violence','communal fighting','communal clashes','intercommunal','ethnic violence',
                                 'cattle raid','cattle raids','terrorist','terrorists','terrorism','drone attack','drone attacks',
                                 'missile','missiles','airstrike','airstrikes','drone strike','drone strikes',
                                 # The farmer-herder conflict, war's leftovers and party violence.
                                 'pastoralist','pastoralists','herder','herders','landmine','landmines','unexploded','splm')
# What turns a harm story into business or policy news: the economy, a law, money.
$script:NEWS_HARM_EXEMPT = @('election','budget','tax','debt','inflation','interest rate','currency','law','bill','parliament',
                             'sanctions','treaty','fuel','food','power','electricity','unemployment','jobs','wage','policy',
                             'investment','trade','export','import','mine','mining','oil','gas','pipeline','port','rail',
                             'bank','business','market','company','tourism','insurance','aid','imf','world bank',
                             'goal','target','strategy','regulation','reform','inquiry','ban',
                             # Governance through an African lens: the death penalty is law, a protest
                             # is politics, an attack on reporters is press freedom.
                             'death penalty','protest','journalist','press freedom',
                             # Plurals and forms: these are matched on the plain text, word for word.
                             'elections','taxes','debts','laws','bills','policies','investments','investor','investors',
                             'exports','imports','mines','pipelines','ports','banks','markets','companies','targets',
                             'reforms','bans','protests','protesters','journalists','economy','economic',
                             'death warrant','death warrants','detainees','custody','torture','human rights','rights group',
                             'rights commission','opposition','candidate','political','politics','unicef','unhcr',
                             'united nations','peacekeeper','peacekeepers','humanitarian','road safety','speed camera',
                             'speed cameras','statistics','data','halve','contest','championship','tournament',
                             # An activist's disappearance is politics; a forensic cover-up of a vice
                             # president's crash is a state story; freed hostages, a steel plant shut.
                             'activist','activists','disappearance','vice president','forensic','military court',
                             'freed','cost','costs','steel','factory','shutdown','school closures',
                             # People driven from their homes: the Gallabat attacks, Sudan, 27 Dec 2026.
                             'displaced','displacement',
                             # One state against another is diplomacy: "Sudan declares Ethiopia an
                             # aggressor state over 25 December attack" was the news of the day in both
                             # countries and was dropped in both as routine crime (28 Dec 2026).
                             'aggressor','aggression','sovereignty','diplomatic','ambassador','ambassadors',
                             'foreign ministry','foreign minister','security council','severs ties','cuts ties',
                             'road checks')
$script:NEWS_PUBLIC = @('election','budget','tax','debt','inflation','interest rate','monetary policy','policy rate','currency','court','law','bill','parliament',
                        'strike','protest','security','hospital','health','school','university',
                        'fuel','food','power','electricity','unemployment','jobs','wage','sanctions','treaty',
                        'drinking water','water supply','water shortage','water crisis','water cuts','shortage','shortages')
$script:NEWS_ECONOMIC = @('investment','trade','export','import','mine','mining','oil','gas','agriculture','harvest','infrastructure',
                          'rail','port','telecom','bank','business','market','factory','industry')
$script:NEWS_JUNK = @('celebrity','wedding','romance','dating','gossip','horoscope','recipe','red carpet','lingerie','net worth',
                      'betting','odds','jackpot','lottery','loto','lotto','draws numbers','showbiz','soap opera','reality tv','pageant','road trip experience',
                      'car review','test drive')
# Lurid or tabloid subjects. Added 20 Oct 2026 after 'Businessman dies after penis
# enlargement procedure' ran as Nigeria Business. Kept narrow on purpose: words that
# also name policy news (prostitution law, witchcraft killings) are not here.
$script:NEWS_TABLOID = @('penis','manhood','enlargement procedure','enlargement surgery','erectile','sex tape','sex toy','nude','nudes',
                         'naked','leaked video','viral video','side chick','sugar mummy','sugar mommy','sugar daddy','love potion',
                         'threesome','bbl','butt lift','breast enlargement','bedroom secrets','sleeps with','caught in bed')
$script:NEWS_CLICKBAIT = '\b(?:you won ?t believe|shocking|bizarre|strange|weird|jaw dropping|goes viral|trending video|watch video|see photos|hilarious)\b'
$script:NEWS_LOW_VALUE = @('opinion','analysis','commentary','editorial','keynote address','statement of','press release','sponsored',
                           'partner content','public seminar','public seminars','conference commences','weekly roundup','op ed',
                           'weekend wrap','daily roundup')
$script:NEWS_HARD_LOW_VALUE = @('opinion','commentary','editorial','op ed','weekend wrap','weekly roundup','daily roundup',
                                'press release','sponsored','partner content')
$script:NEWS_ACTION = @('approves','approved','adopts','adopted','passes','passed','signs','signed','opens','opened','closes','closed',
                        'raises','raised','cuts','cut','lowers','lowered','secures','secured','invests','invested','allocates','allocated',
                        'deploys','deployed','mobilises','mobilise','mobilizes','mobilize','launches','launched','expands','expanded',
                        'suspends','suspended','arrests','arrested','charges','charged','wins','won','begins','began','ends','ended')
$script:NEWS_SPEECH = @('says','said','urges','urged','calls','called','warns','warned','claims','claimed','remarks','speech')
$script:NEWS_EXTERNAL_COUNTRIES = @(
  'france','french','francais','francaise','spain','spanish','espagne','italy','italian','italie',
  'germany','german','allemagne','united kingdom','britain','british','royaume uni','united states',
  'etats unis','american','americain','americaine','canada','canadian','australia','australian',
  'australie','china','chinese','chine','india','indian','inde','japan','japanese','japon','russia',
  'russian','russie','ukraine','ukrainian','iran','iranian','israel','israeli','turkey','turkish',
  'turquie','saudi arabia','arabie saoudite','qatar','uae','emirats arabes unis',
  # Added 23 Oct 2026: the 22 Oct edition carried Paris v Barcelona on the Burundi desk,
  # Lisbon on the Namibia and Sao Tome desks and Yemen on Namibia's. Big foreign cities
  # and countries make a story "external": it then needs a second outlet before the desk
  # spends a model call on it (Test-NewsCountryLink). A headline that also names the
  # desk's own country is unaffected - that check comes first.
  'portugal','portuguese','lisbon','lisbonne','lisboa','paris','barcelona','madrid','london','londres',
  'berlin','brussels','bruxelles','belgium','belgian','belgique','netherlands','dutch','washington',
  'beijing','pekin','moscow','moscou','yemen','yemeni','brazil','brazilian','bresil','gaza','lebanon',
  'liban','syria','syrie','pakistan','afghanistan','iraq','irak','mexico','argentina',
  # Added 30 Oct 2026: European club football names no country, so a Ghanaian outlet's
  # "Carrick keeps Fernandes as Manchester United captain" passed as Ghana news. A story
  # that also names Ghana ("Ghana's Kudus scores for West Ham") matches on the country
  # first and is unaffected.
  'premier league','champions league','europa league','la liga','serie a','bundesliga','ligue 1',
  'manchester united','manchester city','man united','man city','liverpool','chelsea','arsenal',
  'tottenham','newcastle united','aston villa','west ham','real madrid','atletico madrid',
  'bayern munich','borussia dortmund','juventus','inter milan','ac milan','paris saint-germain','psg',
  # Added 10 Nov 2026: the rest of the world, not only the places that had already slipped
  # through. The 9 Nov edition wrote, then threw away, Poland's Krakow shooting for the
  # Morocco and Mauritius desks, a Norway king's marathon in France, a papal vigil in
  # Montevideo and a Sao Paulo Grand Prix for Benin's. English, French, Portuguese and
  # Spanish names; no word that is also a common word or a first name (Jordan, Nice,
  # Sydney, Polish, English), and not Dubai, which most African trade stories name.
  'poland','pologne','polonia','krakow','cracow','cracovie','warsaw','varsovie','norway','norwegian',
  'norvege','noruega','oslo','sweden','swedish','suede','suecia','stockholm','finland','finnish',
  'finlande','helsinki','denmark','danish','danemark','copenhagen','iceland','islande','ireland','irish',
  'irlande','irlanda','dublin','scotland','scottish','ecosse','edinburgh','glasgow','wales','welsh',
  'england','angleterre','inglaterra','manchester','birmingham','switzerland','swiss','suisse','suica',
  'suiza','geneva','geneve','zurich','austria','austrian','autriche','vienna','greece','greek','grece',
  'grecia','athens','athenes','hungary','hungarian','hongrie','budapest','romania','romanian','roumanie',
  'bucharest','bulgaria','bulgarian','bulgarie','serbia','serbian','serbie','belgrade','croatia',
  'croatian','croatie','bosnia','bosnie','albania','albanie','kosovo','montenegro','north macedonia',
  'slovenia','slovakia','czech','czechia','republique tcheque','prague','lithuania','latvia','estonia',
  'belarus','bielorussie','minsk','moldova','luxembourg','cyprus','chypre','malta','malte','monaco',
  'vatican','rome','milan','naples','pays bas','paises baixos','holanda','amsterdam','alemanha',
  'alemania','espanha','italia','reino unido','estados unidos','munich','frankfurt','hamburg','cologne',
  'marseille','lyon','bordeaux','toulouse','strasbourg','cannes','kyiv','kiev','ucrania','turquia',
  'istanbul','ankara','georgia','georgie','armenia','armenie','azerbaijan','kazakhstan','uzbekistan',
  'kyrgyzstan','tajikistan','turkmenistan','mongolia','korea','korean','coree','coreia','corea','seoul',
  'pyongyang','tokyo','japao','taiwan','hong kong','shanghai','vietnam','vietnamese','thailand','thai',
  'thailande','bangkok','cambodia','cambodge','laos','myanmar','birmanie','bangladesh','bangladeshi',
  'sri lanka','nepal','afghan','pakistani','karachi','islamabad','kabul','mumbai','new delhi','delhi',
  'indonesia','indonesian','indonesie','jakarta','malaysia','malaysian','malaisie','singapore',
  'philippines','filipino','manila','new zealand','nouvelle zelande','auckland','melbourne','fiji',
  'iraqi','iraque','baghdad','syrian','siria','damascus','damas','lebanese','libano','beirut','beyrouth',
  'jordanie','amman','kuwait','koweit','bahrain','bahrein','oman','omani','emirati','saudi','qatari',
  'riyadh','riyad','jeddah','doha','abu dhabi','tehran','teheran','irao','jerusalem','tel aviv',
  'west bank','cisjordanie','palestinian','mexique','mexican','mexico city','guatemala','honduras',
  'nicaragua','el salvador','costa rica','panama','cuba','cuban','havana','haiti','haitian','jamaica',
  'jamaican','jamaique','trinidad','barbados','bahamas','dominican republic','puerto rico','colombia',
  'colombian','colombie','bogota','venezuela','venezuelan','caracas','ecuador','equador',
  'peru','peruvian','perou','chile','chilean','chili','bolivia','bolivie','paraguay','paraguai',
  'uruguay','uruguai','montevideo','argentine','argentinian','buenos aires','brasil','sao paulo',
  'rio de janeiro','new york','los angeles','california','californie','florida','floride','texas',
  'chicago','miami','san francisco','white house','maison blanche','pentagon','toronto','montreal',
  'vancouver','ottawa','formula 1','formula one','formule 1',
  # 27 Dec 2026: Hezbollah's chief of staff and the end of the USSR stood near the top of
  # Mozambique's list, because neither names a country above.
  'hezbollah','hamas','houthi','houthis','houthie','houthies','urss','soviet union','uniao sovietica','union sovietique',
  'israelien','israelienne','israeliens','israelita','israelitas','israelense','eua'
)

function Get-NewsWordCount([string]$Text) {
  if ([string]::IsNullOrWhiteSpace($Text)) { return 0 }
  return @([regex]::Matches($Text.Trim(), '\S+')).Count
}

# Outlets file commentary under a section of its own, and the path is a far more
# reliable tell than any amount of reading the prose: /opinion/, /columnists/,
# /analysis/. Five stories in the 6 September edition came from one of these and were
# rendered as neutral news - a Daily Maverick column arguing the SACP "must prioritise
# electability" was filed with the same voice as a cholera briefing, with nothing to
# tell a reader it was one person's argument. This paper's whole claim is sourced fact,
# so a column has to be declined rather than laundered.
$script:NEWS_OPINION_PATHS = '/opinion|/opinions|/ponto-de-vista/|/columnist|/column/|/editorial|/commentary|/analysis/|/blogs?/(?!20\d\d/\d\d/)|/perspective|/viewpoint|/op-ed'

# The section a paper files a story under, as its feed names it. The address and the headline
# often say nothing: "[Khutbah - La reflexion du vendredi]", a sermon in Libre Expression,
# stood ninth among Mauritius's candidates on 29 Dec 2026, and that day 75 of 3,028 items in
# all the feeds were columns or bought pages by their paper's own label. Only labels that mean
# one thing: Togolese and other papers file floods and court rulings under Editorial,
# Religion or Press Release. Read against the plain text (no accents, no punctuation).
$script:NEWS_OPINION_SECTION = '^(?:op ?ed|opinions?|opiniao|opinioes|opiniones|tribunes?|libres? (?:expression|propos|opinion)|chroniques?|cronicas?|columns?|columnists?|commentary|points? de vue|ponto de vista|viewpoints?|guest columns?|publi ?reportages?|sponsored(?: (?:content|posts?))?|advertorials?|\u0627\u0644\u0631\u0627\u064a|\u0631\u0627\u064a|opinions? (?:(?:and|et|y|e) )?(?:analys[ei]s|leaders|comments?)|(?:articles|features|comment|analysis) (?:(?:and|et) )?opinions?)$'
function Test-NewsOpinionSection($Names) {
  foreach ($n in $Names) { if ((ConvertTo-NewsText ([string]$n)) -match $script:NEWS_OPINION_SECTION) { return $true } }
  return $false
}

# Photo galleries and picture roundups are not reports: "24 hours in pictures: Diwali,
# Matlala at the Madlanga commission and more" (The Citizen, 9 Nov 2026) became the
# continent's lead story, 96 words written from photo captions. A gallery section in the
# path, not a slug ending in -photos (an ordinary report with pictures).
$script:NEWS_GALLERY_PATHS = '/multimedia/|/gallery/|/galleries/|/photo-gallery|/photos/|/pictures/|in-pictures'

# Paid copy: a section an outlet sells to companies and campaigns, written by whoever
# paid. "Youths and tech professionals rally for Tinubu, Namadi in Jigawa" (26 Dec 2026)
# came from Premium Times /promoted/, in the weeks before a presidential election, and
# read here like a reported story; ten stories since 28 Nov cited such a page and four
# rested on nothing else. Whole path sections only: Punch's "/promoters-risk-sanctions"
# and Kapitalis' "/promotion-deco-..." are ordinary reports.
$script:NEWS_PAID_PATHS = '/(?:promoted|sponsored(?:-?(?:content|posts?|stories|features?))?|partner-?content|partnered(?:-content)?|brand-?(?:story|stories|voices?|content|book)|branded-content|advertorials?|native-?content|paid-?(?:content|posts?)|infomercials?|press-?office|publi-?reportages?|publi-?redactionnels?|contenus?-(?:sponsorises?|partenaires?)|conteudo-patrocinado)/'

# What is not news in the other languages the papers print in. The lists above are English,
# so on 27 Dec 2026 "Un cabinet recrute cinq cadres", a tender in Bissau, death notices, the
# day's weather and a column signed "Par Frank Simon, consultant" all stood among the
# candidates. Read against the plain text (no accents, no punctuation). A cyclone, a flood
# or a death toll in the same headline is news whatever it opens with.
$script:NEWS_NOTICES = '\b(?:avis d appels? d offres?|avis de (?:recrutement|vacance|vente|marche|deces|perte)|avis a manifestation d interet|appel a manifestation d interet|cabinet recrute|offres? d emploi|anuncio de (?:concurso|vaga)|abertura de concurso|vagas? de emprego|convocatoria de empleo)\b|^(?:appels? d offres?|necrologie|necrologia|remerciements|faire part|nota de falecimento)\b'
$script:NEWS_NOTICES_AR = '^(?:\u0627\u0639\u0644\u0627\u0646 (?:\u0639\u0646 )?)?(?:\u0645\u0646\u0627\u0642\u0635\u0629|\u062a\u0648\u0638\u064a\u0641|\u0648\u0638\u0627\u064a\u0641)\b'
$script:NEWS_WEATHER_NOTE = '^(?:meteo|previsions meteo|bulletin meteo|meteorologia|previsao do tempo|el tiempo)\b'
$script:NEWS_WEATHER_NEWS = '\b(?:cyclones?|ciclones?|inondations?|inundac\w+|cheias|tempetes?|tempestades?|morts?|mortes?|mortos?|victimes?|deces|secheresse|seca|canicule|degats)\b'
$script:NEWS_PARTY = '^(?:noel des enfants|arbre de noel|natal das criancas)\b|\b(?:cadeaux|presentes) de n(?:oel|atal) (?:offerts|remis|distribues|oferecidos)\b|\bcelebre la (?:fete de la )?nativite\b'
# A signed column: the label before a colon or bar, or the byline at the end.
$script:NEWS_COLUMN = '^\W*(?i:tribune|chronique|[e\u00e9]dito(?:rial)?|libre opinion|libre propos|point de vue|r[e\u00e9]flexion|billet d.humeur|lettre ouverte|carta aberta|opini[a\u00e3]o|opini[o\u00f3]n|cr[o\u00f3]nica|\u0645\u0642\u0627\u0644|\u0631\u0623\u064a)\s*(?:[:|/]|[\u2013\u2014-]\s)|[\u2013\u2014-]\s*(?:Par|Por)\s+(?:Dr\.?\s+|Pr\.?\s+)?\p{Lu}[\p{L}''\u2019.-]+\s+\p{Lu}'

# The paper's look back at the year. Every December the papers print it by the dozen, and
# the writer, asked for news, turned the old events into it: on 29 Dec 2026 "Les Tchadiens
# qui ont fait 2026" ran as "Chad frees former prime minister" (freed on 14 August) and
# "How deadly floods tested Kenya in 2026" as "Kenya records 110 flood deaths" (March).
# A year's official figures ("790,000 criminal cases in 2026") are news and stay. Read
# against the plain title, and only from 5 December to 20 January.
$script:NEWS_YEAR_REVIEW = @(
  '\byear in (?:review|pictures|photos|numbers|political cartoons|quotes)\b|\b20\d\d in (?:review|pictures|photos|numbers)\b|\byear ender\b'
  '^retrospectiv[ae]\b|\bretrospectiv[ae] (?:(?:of|de|do) )?(?:l annee |ano (?:de )?)?20\d\d\b|\b20\d\d retrospectiv[ae]\b|\blooking back (?:at|on) 20\d\d\b'
  '\b20\d\d (?:recap|rewind|roundup|wrapped)\b|\b(?:recap|wrap up) 20\d\d\b'
  '\b(?:person|people|man|woman|newsmakers?) of the year 20\d\d\b'
  '\bqui (?:ont|a) (?:fait|marque|rythme|faconne) (?:l annee )?20\d\d\b|\bfaits (?:\w+ ){0,2}(?:marquants|majeurs|saillants)\b|\b(?:faits|evenements|moments|visages|hommes|femmes|dates) qui ont marque\b'
  '\b(?:temps|moments) forts\b.*\b20\d\d\b|\b(?:visages|figures|marqueurs|personnalites|evenements) (?:(?:du|de la|des|d|de) )?(?:\w+ )?(?:de l annee|en 20\d\d|de 20\d\d)\b'
  '\bune annee (?:20\d\d )?(?:riche|charniere|mouvementee|contrastee|eprouvante)\b|\b20\d\d une annee (?:de|d|sous|marquee)\b'
  '^20\d\d a year\b|^(?:the |a )?year of\b|\bs year of\b|\b(?:the|a|an) (?:\w+ ){0,3}year that\b|\bdefining year\b|\b(?:turbulent|eventful|tumultuous|rollercoaster|whirlwind) (?:year|20\d\d)\b'
  '^how\b.*\b(?:shaped|reshaped|tested|steered|changed|defined|marked|transformed)\b.*\b20\d\d\b|\b(?:shaped|defined) 20\d\d\b|\bmade (?:the )?headlines\b.*\b20\d\d\b'
  '\btop (?:\d+|five|ten|twenty) (?:\w+ ){0,3}(?:stories|moments|photos|headlines)\b|\bstories to remember\b|\b(?:moments|stories|photos|pictures|cartoons|quotes|highlights) (?:of|from) 20\d\d\b'
  '^20\d\d mwaka\b|\bmwaka 20\d\d wa\b|\b\u062d\u0635\u0627\u062f (?:\u0639\u0627\u0645 |\u0633\u0646\u0629 )?20\d\d\b'
) -join '|'
# "2026: Lessons Malawi cannot ignore": the year alone, then a colon or a dash.
$script:NEWS_YEAR_REVIEW_OPENING = '^\W*20\d\d\s*[:,\u2013\u2014-](?!\s*\d)'
function Test-NewsYearReview([string]$Title, [datetime]$Now = [datetime]::UtcNow) {
  $day = $Now.Month * 100 + $Now.Day
  if ($day -gt 120 -and $day -lt 1205) { return $false }
  # The year that is ending, not any year: "2027: Atiku ..." is next month's election.
  $year = [string]$(if ($Now.Month -eq 12) { $Now.Year } else { $Now.Year - 1 })
  return ($Title -match $script:NEWS_YEAR_REVIEW_OPENING.Replace('20\d\d', $year)) -or
         ((ConvertTo-NewsText $Title) -match $script:NEWS_YEAR_REVIEW.Replace('20\d\d', $year))
}

# $Url is optional so every existing caller and test keeps working unchanged.
function Get-NewsEditorialRejectReason([string]$Title, [string]$Summary, [string]$Url = '') {
  if ($Url -and $Url -match $script:NEWS_OPINION_PATHS) { return 'filed under opinion or analysis' }
  if ($Url -and $Url -match $script:NEWS_GALLERY_PATHS) { return 'photo gallery or picture roundup' }
  if ($Url -and $Url -match $script:NEWS_PAID_PATHS) { return 'paid or partner content' }
  $headline = ConvertTo-CanonicalNewsText $Title
  $text = ConvertTo-CanonicalNewsText ($Title + ' ' + $Summary)
  if ((Get-NewsMatchCount $text $script:NEWS_JUNK 1) -gt 0) { return 'junk or gossip' }
  if ((Get-NewsMatchCount $text $script:NEWS_TABLOID 1) -gt 0) { return 'tabloid or lurid subject' }
  if ($headline -match $script:NEWS_CLICKBAIT) { return 'clickbait headline rather than a newsworthy event' }
  if ((Get-NewsMatchCount $headline $script:NEWS_HARD_LOW_VALUE 1) -gt 0) { return 'opinion, roundup, or sponsored copy' }
  if ($Title -cmatch $script:NEWS_COLUMN) { return 'opinion, roundup, or sponsored copy' }
  $plainTitle = ConvertTo-NewsText $Title
  if ($plainTitle -match $script:NEWS_NOTICES -or $plainTitle -match $script:NEWS_NOTICES_AR) { return 'a notice (tender, job or death), not a report' }
  if ($plainTitle -match $script:NEWS_WEATHER_NOTE -and $plainTitle -notmatch $script:NEWS_WEATHER_NEWS) { return 'the day''s weather' }
  if ($plainTitle -match $script:NEWS_PARTY) { return 'a party or a gift-giving' }
  if (Test-NewsYearReview $Title) { return 'a look back at the year' }
  $headlineYears = @([regex]::Matches($headline, '\b20\d{2}\b') | ForEach-Object { [int]$_.Value })
  if ($headlineYears.Count -and
      ($headline -match '\b(?:afcon|can|championship|cup|eliminatoires|games|qualifiers?|tournament)\b') -and
      (($headlineYears | Measure-Object -Maximum).Maximum -le ((Get-Date).Year - 2))) {
    return 'stale competition year in headline'
  }
  if ($headline -match '^(?:a )?call to\b|\bwhat\b.+\bcan (?:still )?teach us\b') { return 'call-to-action or retrospective column' }
  if ($headline -match '\b(?:swipe|swipes|insult|insults|mocks|fool)\b|\bmourners? laughing\b|\bopened (?:his|her|their) file\b') {
    return 'personality-driven political clickbait'
  }
  if ($headline -match '^(?:les )?piques?\b|\bpiques? de\b' -or
      $Title -match '(?i)^[^:]{2,50}\s+to\s+[^:]{2,50}:\s*\W*(?:you|your)\b') {
    return 'personality-driven political clickbait'
  }
  if ($headline -match '^\d+\s+(?:neighborhoods|neighbourhoods|places|things|ways|reasons|tips|best|top)\b') {
    return 'listicle rather than a reported event'
  }
  if ($headline -match '\b(?:urges?|calls on|appeals to)\b.+\b(?:peace|patience|unity|tolerance)\b|\bpromises? to make\b.+\bproud\b') {
    return 'ceremonial appeal or promise'
  }
  if ($headline -match '\bworkshop\b.*\bstrengthens?\b|\bunveils?\b.*\bwelcome cent(?:er|re)\b') {
    return 'institutional promotion without a material event'
  }
  return ''
}

function ConvertTo-NewsText([string]$Text) {
  if (-not $Text) { return '' }
  # Accents off (\p{Mn}, the non-spacing marks FormD splits out). One regex, not a loop
  # over characters: this runs on every feed item and every story.
  $plain = [regex]::Replace($Text.Normalize([Text.NormalizationForm]::FormD), '\p{Mn}+', '').Normalize([Text.NormalizationForm]::FormC).ToLowerInvariant()
  $plain = (($plain -replace '[^\p{L}\p{N}]+', ' ') -replace '\s+', ' ').Trim()
  # A heart attack is an illness, not an attack: "South Sudan urged to watch for heart attack
  # signs in hot weather" was dropped as a minor conflict report on 30 Dec 2026.
  if ($plain.Contains(' attack')) { $plain = $plain -replace '\b(?:heart|asthma|panic) attacks?\b', 'heart illness' }
  return $plain
}

function ConvertTo-NewsToken([string]$Word) {
  if ($script:NEWS_CANON.ContainsKey($Word)) { return $script:NEWS_CANON[$Word] }
  switch -Regex ($Word) {
    '^journal' { return 'journalist' }
    '^(arrest|arret|deten|inculpa)' { return 'detained' }
    # Not "electricity", "investigation", "important" or the French "parler": until 24 Dec
    # 2026 a power cut counted as an election and a murder inquiry as an investment.
    '^elect(?!r[io])' { return 'election' }
    '^invest(?!ig)' { return 'investment' }
    '^inflation' { return 'inflation' }
    '^agric' { return 'agriculture' }
    '^econom' { return 'economy' }
    '^entrepren' { return 'business' }
    '^govern' { return 'government' }
    '^gouvern' { return 'government' }
    '^ministr' { return 'minister' }
    '^presid' { return 'president' }
    '^parl(?:am|em|iam)' { return 'parliament' }
    '^senat' { return 'parliament' }
    '^protest' { return 'protest' }
    '^sanction' { return 'sanctions' }
    '^export' { return 'export' }
    '^import(?!an[tc])' { return 'import' }
    '^univers' { return 'university' }
    '^cultur' { return 'culture' }
    '^(herit|patrimo)' { return 'heritage' }
    '^secur' { return 'security' }
    '^terror' { return 'attack' }
    '^petrol' { return 'oil' }
    '^solair' { return 'solar' }
    '^(syndicat|sindicat)' { return 'strike' }
    default { return $Word }
  }
}

function ConvertTo-CanonicalNewsText([string]$Text) {
  $tokens = New-Object System.Collections.Generic.List[string]
  foreach ($word in ((ConvertTo-NewsText $Text) -split '\s+')) {
    if ($word) { $tokens.Add((ConvertTo-NewsToken $word)) }
  }
  return ($tokens.ToArray() -join ' ')
}

function New-NewsIgnoreSet([string[]]$Terms) {
  $ignore = @{}
  foreach ($term in @($Terms)) {
    foreach ($word in ((ConvertTo-NewsText $term) -split '\s+')) {
      if ($word) { $ignore[(ConvertTo-NewsToken $word)] = $true }
    }
  }
  return $ignore
}

function Get-NewsSignature([string]$Text, [string[]]$IgnoreTerms) {
  $set = @{}
  $ignore = New-NewsIgnoreSet $IgnoreTerms
  foreach ($raw in ((ConvertTo-NewsText $Text) -split '\s+')) {
    if (-not $raw) { continue }
    $word = ConvertTo-NewsToken $raw
    $isNonLatin = $word -match '[\p{IsArabic}\p{IsEthiopic}]'
    if (($isNonLatin -and $word.Length -lt 2) -or (-not $isNonLatin -and $word.Length -lt 4)) { continue }
    if ($script:NEWS_STOP.ContainsKey($word) -or $ignore.ContainsKey($word)) { continue }
    $set[$word] = $true
  }
  return $set
}

function Get-NewsSimilarity($Left, $Right) {
  # get_Count() and get_Keys(), not .Count and .Keys: these tables are keyed by headline
  # words, and on a PowerShell hashtable a key named "count" answers .Count. A headline
  # with "vote count" in it crashed the desk on 25 and 27 Oct 2026 ("Multiple ambiguous
  # overloads found for Min") and no edition was published.
  if ($null -eq $Left -or $null -eq $Right) { return [pscustomobject]@{ Shared = 0; Jaccard = 0.0; Containment = 0.0 } }
  $leftCount = [int]$Left.get_Count(); $rightCount = [int]$Right.get_Count()
  if ($leftCount -eq 0 -or $rightCount -eq 0) {
    return [pscustomobject]@{ Shared = 0; Jaccard = 0.0; Containment = 0.0 }
  }
  $shared = 0
  foreach ($key in @($Left.get_Keys())) { if ($Right.ContainsKey($key)) { $shared++ } }
  $union = $leftCount + $rightCount - $shared
  $smaller = [Math]::Min($leftCount, $rightCount)
  return [pscustomobject]@{
    Shared      = $shared
    Jaccard     = if ($union -gt 0) { [double]$shared / $union } else { 0.0 }
    Containment = if ($smaller -gt 0) { [double]$shared / $smaller } else { 0.0 }
  }
}

function Test-SameNewsEvent($LeftTitle, $LeftEvent, $RightTitle, $RightEvent) {
  $title = Get-NewsSimilarity $LeftTitle $RightTitle
  if ($title.Shared -ge 3 -and $title.Containment -ge 0.30) { return $true }
  # Cross-language media-freedom coverage often shares only these canonical anchors;
  # names may be absent from one outlet's lede. In one country/day this pair is a much
  # stronger event identity than four generic political words.
  if ($LeftEvent.ContainsKey('journalist') -and $LeftEvent.ContainsKey('detained') -and
      $RightEvent.ContainsKey('journalist') -and $RightEvent.ContainsKey('detained')) { return $true }
  if ($LeftEvent.ContainsKey('mawlid') -and $RightEvent.ContainsKey('mawlid')) { return $true }
  $event = Get-NewsSimilarity $LeftEvent $RightEvent
  if ($event.Shared -ge 5 -and $event.Containment -ge 0.18) { return $true }
  if ($event.Shared -ge 4 -and $event.Containment -ge 0.25) { return $true }
  if ($event.Shared -ge 4 -and $event.Jaccard -ge 0.16) { return $true }
  return $false
}

# Figures that identify a report: two digits or more, and not a year. "3 630 000",
# "5.103" and "1,500" are one figure each; a currency letter in front ("K640", "N4.5bn")
# does not hide one.
function Get-NewsFigureKeys([string]$Text) {
  $keys = @{}
  foreach ($m in [regex]::Matches($Text, '(?<![\p{N}.,])\d{1,3}(?:[ .,\u00A0\u202F]\d{3})+(?!\p{N})|(?<![\p{N}.,])\d+(?:[.,]\d+)?')) {
    $digits = $m.Value -replace '[^0-9]', ''
    if ($digits.Length -lt 2) { continue }
    if ($digits.Length -eq 4 -and [int]$digits -ge 1990 -and [int]$digits -le 2040) { continue }
    $keys[$digits] = $true
  }
  return $keys
}

# Whether a report in the lead's cluster covers the lead's event, and so may be cited
# and quoted beside it. Clusters grow by single links (fetch-news.ps1): a report joins
# when it resembles any member, so one generic report chains two events together. On
# 5 Nov 2026 about a third of the outlets cited as "additional" sources reported
# something else - Guinea's heatwave story carried Cristiano Ronaldo's retirement, a
# Kenyan lawsuit over political violence carried a Tanzanian abduction - and their text
# went into the writer's packet as evidence. Joining took four or five shared words
# anywhere in the opening; this asks for two title words (a year does not count), or one
# and a figure, or two figures, or an opening that is mostly the lead's (30% of the
# smaller one's words, with a title word or seven words in common). Tuned on the 93
# additional sources of 5 Nov: it keeps 38 and drops 55. Read by hand, about five of the
# 38 are still another event (one president at two engagements) and four of the 55 were
# the same one in another language; cross-language pairs such as "MAD 400 million in
# transport subsidies" / "400 MDH aux professionnels du transport" stay together.
function Test-NewsCorroboration($Lead, $Member) {
  $titleShared = 0
  foreach ($key in @($Lead._titleSig.get_Keys())) {
    if ($key -notmatch '^(?:19|20)\d\d$' -and $Member._titleSig.ContainsKey($key)) { $titleShared++ }
  }
  if ($titleShared -ge 2) { return $true }
  # Read once per report and kept on it: a chained cluster compares the same reports
  # again after every split.
  foreach ($report in @($Lead, $Member)) {
    if (-not $report.PSObject.Properties['_figureKeys']) {
      $text = [string]$report.title + ' ' + ([string]$report.summary).Substring(0, [Math]::Min(420, ([string]$report.summary).Length))
      $report | Add-Member -NotePropertyName _figureKeys -NotePropertyValue (Get-NewsFigureKeys $text) -Force
    }
  }
  $figures = 0
  foreach ($key in @($Member._figureKeys.get_Keys())) { if ($Lead._figureKeys.ContainsKey($key)) { $figures++ } }
  if ($titleShared + $figures -ge 2) { return $true }
  $opening = Get-NewsSimilarity $Lead._eventSig $Member._eventSig
  return ($opening.Containment -ge 0.30 -and ($titleShared -ge 1 -or $opening.Shared -ge 7))
}

# Each phrase's pattern is built once: the word lists are checked against every feed
# item and, in the archive audit, 5,000 stories (it took 23 minutes rebuilding them).
$script:NEWS_PHRASE_PATTERNS = @{}
function Test-NewsPhrase([string]$NormalText, [string]$Phrase) {
  $pattern = $script:NEWS_PHRASE_PATTERNS[$Phrase]
  if ($null -eq $pattern) {
    $needle = ConvertTo-NewsText $Phrase
    $pattern = ''
    if ($needle) {
      $parts = @($needle -split '\s+' | Where-Object { $_ })
      $pattern = '(?<![\p{L}\p{N}])' + (($parts | ForEach-Object { [regex]::Escape($_) }) -join '\s+') + '(?![\p{L}\p{N}])'
    }
    $script:NEWS_PHRASE_PATTERNS[$Phrase] = $pattern
  }
  if (-not $pattern) { return $false }
  return [regex]::IsMatch($NormalText, $pattern)
}

function Get-NewsMatchCount([string]$NormalText, [string[]]$Phrases, [int]$Limit = 99) {
  $count = 0
  foreach ($phrase in @($Phrases)) {
    if (Test-NewsPhrase $NormalText $phrase) {
      $count++
      if ($count -ge $Limit) { break }
    }
  }
  return $count
}

function Get-NewsLongestMatchLength([string]$NormalText, [string[]]$Phrases) {
  $longest = 0
  foreach ($phrase in @($Phrases)) {
    if (Test-NewsPhrase $NormalText $phrase) {
      $length = (ConvertTo-NewsText $phrase).Length
      if ($length -gt $longest) { $longest = $length }
    }
  }
  return $longest
}

# The words a paper's feed puts before every story ("Mali Actu - maliactu.net - Mali Actualites,
# Les Actus et Informations sur le Mali"). Left in, the opening of every story named Mali and
# none of them said what it was about. When at least four stories, and at least half of the
# feed, open with the same 30 characters, what they share is taken off, back to a whole word.
function Remove-RepeatedOpening($Items) {
  $same = @{}; $filled = 0
  foreach ($it in $Items) {
    $s = [string]$it.summary
    if (-not $s) { continue }
    $filled++
    if ($s.Length -lt 60) { continue }
    $k = $s.Substring(0, 30)
    if (-not $same.ContainsKey($k)) { $same[$k] = New-Object System.Collections.Generic.List[object] }
    $same[$k].Add($it)
  }
  foreach ($k in $same.get_Keys()) {
    $group = $same[$k]
    if ($group.Count -lt 4 -or $group.Count * 2 -lt $filled) { continue }
    $first = [string]$group[0].summary; $n = $first.Length; $different = $false
    foreach ($it in $group) {
      $s = [string]$it.summary; $m = [Math]::Min($n, $s.Length); $i = 0
      while ($i -lt $m -and $s[$i] -ceq $first[$i]) { $i++ }
      if ($i -lt $first.Length -or $s.Length -ne $first.Length) { $different = $true }
      $n = $i
    }
    # The same text on every item is one notice, not an opening.
    if (-not $different) { continue }
    if ($n -lt $first.Length) { while ($n -gt 0 -and $first[$n - 1] -ne ' ') { $n-- } }
    if ($n -lt 25) { continue }
    foreach ($it in $group) { $it.summary = ([string]$it.summary).Substring($n).Trim() }
  }
}

function Get-CountryRelevance([string]$Title, [string]$Summary, [string[]]$Terms, [string]$Scope, [bool]$RequireMatch = $false, [string[]]$ForeignTerms = @(), [string[]]$ForeignPlaces = @(), [string[]]$Towns = @()) {
  $titleText = ConvertTo-NewsText $Title
  $lede = if ($Summary) { $Summary.Substring(0, [Math]::Min(140, $Summary.Length)) } else { '' }
  $ledeText = ConvertTo-NewsText $lede
  # Overlapping names go to the longer one ("Equatorial Guinea" is not Guinea, "Niger
  # State" is not Niger); names side by side both count. The old rule compared the
  # longest match on each side, so "Kenya and Tanzania sign deal" was foreign news on
  # the Kenya desk because "tanzania" is longer than "kenya".
  $titlePlaces = Get-NewsPlaceHits $titleText $Terms $ForeignTerms
  $ledePlaces = Get-NewsPlaceHits $ledeText $Terms $ForeignTerms
  # Other African capitals count as abroad too ($ForeignPlaces, Get-ForeignCapitalTerms):
  # on 30 Oct 2026 a Somali radio station's report of a journalists' meeting in Addis
  # Ababa ran on the Somalia desk with no Somali angle. Like the list above, this only
  # decides stories that name neither the desk's country nor its places.
  # Through the cached matcher: a phrase-by-phrase scan of these ~200 names cost about a
  # third of a second per feed item under Windows PowerShell.
  $externalTerms = @($script:NEWS_EXTERNAL_COUNTRIES) + @($ForeignPlaces)
  $titleExternalHits = (Get-NewsPlaceHits $titleText @() $externalTerms).Foreign
  $ledeExternalHits = (Get-NewsPlaceHits $ledeText @() $externalTerms).Foreign

  # A home outlet that names a neighbour and one of its own towns is writing about home:
  # "Cibitoke : les refugies congolais" is Burundi's news (27 Dec 2026).
  $homeTown = $false
  if (@($Towns).Count -and $Scope -ne 'regional' -and -not $RequireMatch -and
      (($titlePlaces.Foreign -and -not $titlePlaces.Own) -or ($ledePlaces.Foreign -and -not $ledePlaces.Own))) {
    $homeTown = (Get-NewsPlaceHits $titleText $Towns @()).Own -gt 0
  }
  if ($homeTown -and -not $titlePlaces.Own) {
    return [pscustomobject]@{ HardReject = $false; Score = 0.5; Match = 'domestic'; Reason = 'home outlet names one of its own towns' }
  }
  # A home paper's headline can name only the other country when the story is home news. On
  # 26 Dec 2026 Comores Infos led with "CHU El-Maarouf : un groupe sud-africain se positionne
  # pour la gestion du nouvel hopital": the Comorian authorities are in its first line, and
  # the desk threw it out as South African news. It counts for less than a story whose
  # headline names home, and only from the country's own papers.
  if ($titlePlaces.Foreign -and -not $titlePlaces.Own -and $ledePlaces.Own -and $Scope -ne 'regional' -and -not $RequireMatch) {
    return [pscustomobject]@{ HardReject = $false; Score = 1.0; Match = 'lede'; Reason = 'home outlet, country named in opening' }
  }
  if ($titlePlaces.Foreign -and -not $titlePlaces.Own) {
    return [pscustomobject]@{ HardReject = $true; Score = -20.0; Match = 'foreign'; Reason = 'headline names another country' }
  }
  if ($titlePlaces.Own) {
    return [pscustomobject]@{ HardReject = $false; Score = 4.0; Match = 'title'; Reason = 'country named in headline' }
  }
  if ($ledePlaces.Foreign -and -not $ledePlaces.Own) {
    return [pscustomobject]@{ HardReject = $true; Score = -20.0; Match = 'foreign'; Reason = 'opening names another country' }
  }
  if ($ledePlaces.Own) {
    return [pscustomobject]@{ HardReject = $false; Score = 2.5; Match = 'lede'; Reason = 'country named in opening' }
  }
  if ($titleExternalHits -gt 0 -or $ledeExternalHits -gt 0) {
    if ($Scope -eq 'regional' -or $RequireMatch) {
      return [pscustomobject]@{ HardReject = $true; Score = -20.0; Match = 'external'; Reason = 'foreign story without explicit country link' }
    }
    return [pscustomobject]@{ HardReject = $false; Score = -1.0; Match = 'external'; Reason = 'foreign location needs local corroboration' }
  }
  if ($Scope -eq 'regional' -or $RequireMatch) {
    return [pscustomobject]@{ HardReject = $true; Score = -20.0; Match = 'none'; Reason = 'no explicit country match' }
  }
  return [pscustomobject]@{ HardReject = $false; Score = 0.5; Match = 'domestic'; Reason = 'domestic outlet, implicit relevance' }
}

# The desk's word lists are in English and most of its papers are not. On 27 Dec 2026, of the
# stories in the feeds, 56% of the French ones, 71% of the Portuguese and 97% of the Arabic
# scored nothing for public importance, against 32% of the English: "Penurie d'eau a Moroni"
# counted for nothing, and a French crash report was never marked down. data/desk-words.json
# holds the same words in those languages. They are swapped in for scoring only, and only
# when the text is in that language: "mort" and "coup" mean nothing in an English story.
$script:NEWS_LANGUAGE_MARKS = @{
  en = @('the','of','and','to','in','for','on','with','is','was','at','by','from','that','its')
  fr = @('le','la','les','des','du','est','une','dans','pour','sur','et','aux','ce','qui','au','un','l','d')
  pt = @('o','os','da','do','das','dos','uma','em','para','com','que','na','no','nao','ao','pelo','pela')
  es = @('el','los','las','del','una','en','con','por','que','se','su','al','un','y')
}
function Get-NewsLanguage([string]$PlainText) {
  if (-not $PlainText) { return '' }
  if ($PlainText -match '[\u0600-\u06FF]{3}') { return 'ar' }
  $words = @{}
  $n = 0
  foreach ($w in ($PlainText -split ' ')) { $words[$w] = $true; $n++; if ($n -ge 80) { break } }
  $best = 1; $lang = ''; $tie = $false
  foreach ($l in 'en','fr','pt','es') {
    $hits = 0
    foreach ($m in $script:NEWS_LANGUAGE_MARKS[$l]) { if ($words.ContainsKey($m)) { $hits++ } }
    if ($hits -gt $best) { $best = $hits; $lang = $l; $tie = $false }
    elseif ($hits -eq $best) { $tie = $true }
  }
  if ($tie) { return '' }
  return $lang
}

function Get-DeskWords([string]$Lang) {
  if (-not $script:DESK_WORDS) {
    $script:DESK_WORDS = @{}
    $path = Join-Path (Split-Path $PSScriptRoot -Parent) 'data\desk-words.json'
    if (Test-Path $path) {
      $doc = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8) | ConvertFrom-Json
      foreach ($l in $doc.PSObject.Properties) {
        if ($l.Name -eq '_comment') { continue }
        $single = @{}; $phrases = New-Object System.Collections.Generic.List[object]
        foreach ($p in $l.Value.PSObject.Properties) {
          foreach ($w in @($p.Value)) {
            $k = ConvertTo-NewsText ([string]$w)
            if (-not $k) { continue }
            if ($k.Contains(' ')) { $phrases.Add([pscustomobject]@{ From = " $k "; To = $p.Name }) } else { $single[$k] = $p.Name }
          }
        }
        # The longer phrase first: "taux d'interet" inside a longer one must not go before it.
        $script:DESK_WORDS[$l.Name] = @{ Single = $single; Phrases = @($phrases | Sort-Object { $_.From.Length } -Descending) }
      }
    }
  }
  return $script:DESK_WORDS[$Lang]
}

# Arabic writes "the", "and", "for" and "by" onto the front of a word.
$script:NEWS_ARABIC_FRONTS = @('\u0648\u0627\u0644','\u0628\u0627\u0644','\u0644\u0644','\u0627\u0644','\u0648','\u0628','\u0644') | ForEach-Object { [regex]::Unescape($_) }

# The text as ConvertTo-NewsText gives it, with the words of that language the desk knows
# turned into the English ones its lists hold. $Lang '' or 'en' changes nothing.
function ConvertTo-DeskEnglish([string]$Text, [string]$Lang) {
  $plain = ConvertTo-NewsText $Text
  if (-not $plain -or -not $Lang -or $Lang -eq 'en') { return $plain }
  $words = Get-DeskWords $Lang
  if (-not $words) { return $plain }
  $line = " $plain "
  # A phrase is held with "~" until the end, so its words are not looked up a second time.
  foreach ($p in $words.Phrases) { if ($line.Contains($p.From)) { $line = $line.Replace($p.From, (' ~' + ($p.To -replace ' ', ' ~') + ' ')) } }
  $out = New-Object System.Collections.Generic.List[string]
  foreach ($w in $line.Trim().Split(' ')) {
    if (-not $w) { continue }
    if ($w[0] -eq '~') { $out.Add($w.Substring(1)); continue }
    $to = $words.Single[$w]
    if (-not $to -and $Lang -eq 'ar') {
      foreach ($f in $script:NEWS_ARABIC_FRONTS) {
        if ($w.Length -gt $f.Length + 2 -and $w.StartsWith($f, [StringComparison]::Ordinal)) {
          $rest = $w.Substring($f.Length)
          $to = $words.Single[$rest]
          if (-not $to) { $to = $words.Single[$script:NEWS_ARABIC_FRONTS[3] + $rest] }
          if ($to) { break }
        }
      }
    }
    if ($to -eq '-') { continue }
    $out.Add($(if ($to) { $to } else { $w }))
  }
  return ($out.ToArray() -join ' ')
}


function Get-NewsTopicHint([string]$Title, [string]$Summary) {
  $lang = Get-NewsLanguage (ConvertTo-NewsText "$Title $Summary")
  $headline = ConvertTo-CanonicalNewsText (ConvertTo-DeskEnglish $Title $lang)
  foreach ($topic in $script:NEWS_TOPIC_RULES.Keys) {
    if ((Get-NewsMatchCount $headline $script:NEWS_TOPIC_RULES[$topic] 1) -gt 0) { return [string]$topic }
  }
  $text = ConvertTo-CanonicalNewsText (ConvertTo-DeskEnglish $Summary $lang)
  foreach ($topic in $script:NEWS_TOPIC_RULES.Keys) {
    if ((Get-NewsMatchCount $text $script:NEWS_TOPIC_RULES[$topic] 1) -gt 0) { return [string]$topic }
  }
  return 'News'
}

function Test-SubstantiveFigure([string]$Title, [string]$Summary) {
  $text = $Title + ' ' + $(if ($Summary) { $Summary.Substring(0, [Math]::Min(320, $Summary.Length)) } else { '' })
  # Dates prove freshness, not scale. Remove common date forms before looking for a
  # figure so "20 August 2026" does not earn the same evidence point as "$500m".
  $months = 'january|february|march|april|may|june|july|august|september|october|november|december|janvier|fevrier|mars|avril|mai|juin|juillet|aout|septembre|octobre|novembre|decembre|enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|octubre|noviembre|diciembre'
  $text = $text -replace "(?i)\b\d{1,2}\s+(?:$months)\s+20\d{2}\b", ' '
  $text = $text -replace "(?i)\b(?:$months)\s+\d{1,2}(?:,|\s)+20\d{2}\b", ' '
  $text = $text -replace '\b20\d{2}\b', ' '
  return $text -match '\d'
}

function Get-EditorialScore($Item, [int]$OutletCount, [datetime]$Now) {
  $breakdown = [ordered]@{
    relevance      = [double]$Item.countryScore
    corroboration  = 0.0
    sourceQuality  = 0.0
    freshness      = 0.0
    publicImpact   = 0.0
    evidence       = 0.0
    materiality    = 0.0
    penalties      = 0.0
  }
  $reasons = New-Object System.Collections.Generic.List[string]
  if ($Item.countryMatch -eq 'title') { $reasons.Add('country in headline') }
  elseif ($Item.countryMatch -eq 'lede') { $reasons.Add('country in opening') }

  # 30 Nov 2026: 167 of 215 stories in the edition rested on one outlet. The owner asked
  # for stories two or more outlets confirm to win more often (WSJ balance), so the step
  # from one outlet to two is now worth more than the freshest timestamp.
  $breakdown.corroboration = switch ([Math]::Min($OutletCount, 4)) {
    1 { 0.0 }
    2 { 5.0 }
    3 { 7.0 }
    default { 8.5 }
  }
  if ($OutletCount -gt 1) { $reasons.Add("$OutletCount-source corroboration") }

  $breakdown.sourceQuality = switch ([int]$Item.tier) { 1 { 3.0 } 2 { 1.75 } default { 0.5 } }
  if ([int]$Item.tier -eq 1) { $reasons.Add('tier-1 source') }

  $ageHours = $null
  if ($Item.published) {
    $ageHours = [Math]::Max(0.0, ($Now - ([datetime]$Item.published)).TotalHours)
    if ($ageHours -le 18) { $breakdown.freshness = 3.5; $reasons.Add('published within 18h') }
    elseif ($ageHours -le 36) { $breakdown.freshness = 2.5; $reasons.Add('published within 36h') }
    elseif ($ageHours -le 60) { $breakdown.freshness = 1.0 }
    elseif ($ageHours -le 96) { $breakdown.freshness = -1.0; $reasons.Add('older than 60h') }
    else { $breakdown.freshness = -4.0; $reasons.Add('older than 96h') }
  } else {
    $breakdown.freshness = -1.0
    $reasons.Add('publication time missing')
  }

  # Scored in English words whatever language the paper prints in (ConvertTo-DeskEnglish).
  $lang = Get-NewsLanguage (ConvertTo-NewsText ($Item.title + ' ' + $Item.summary))
  $plainTitle = ConvertTo-DeskEnglish ([string]$Item.title) $lang
  $plainText = ConvertTo-DeskEnglish ([string]$Item.title + ' ' + [string]$Item.summary) $lang
  $text = ConvertTo-CanonicalNewsText $plainText
  $urgent = Get-NewsMatchCount $text $script:NEWS_URGENT 2
  $public = Get-NewsMatchCount $text $script:NEWS_PUBLIC 2
  $economic = Get-NewsMatchCount $text $script:NEWS_ECONOMIC 2
  $breakdown.publicImpact = ([Math]::Min($urgent, 2) * 1.75) + ([Math]::Min($public, 2) * 1.35) + ([Math]::Min($economic, 2) * 0.85)
  # Routine crime and crash reports: marked down unless the story also carries a war,
  # coup or disaster, or a policy or economic consequence.
  # In the headline, or twice in the summary: "the late founder, who died in 2023" in a
  # church succession story is background, not a casualty report.
  # Plain text: the canonical form reads "terrorism" as "attack", which made a terrorism
  # designation or trial a casualty report.
  $harm = (Get-NewsMatchCount $plainTitle $script:NEWS_ROUTINE_HARM 1) -or
    ((Get-NewsMatchCount $plainText $script:NEWS_ROUTINE_HARM 2) -ge 2)
  # The exemptions are read on the plain text: the canonical form turns "investigation"
  # into "investment", which made a murder inquiry business news.
  if ($harm -and -not $urgent -and -not (Get-NewsMatchCount $plainText $script:NEWS_HARM_EXEMPT 1) -and
      -not (Get-NewsMatchCount $plainText $script:NEWS_CONFLICT_ACTORS 1)) {
    $breakdown.penalties -= 3.0
    $reasons.Add('routine crime or casualty report')
  }
  # Farming and technology: most Africans work the land, and both beats were thin in the
  # edition (30 Nov 2026: Agriculture 7, Tech 2 of 215 stories against Business 65 and
  # Politics 64). A lift, never a pass: the story still has to clear every other bar.
  $beat = Get-NewsTopicHint $Item.title $Item.summary
  if ($beat -eq 'Agriculture' -or $beat -eq 'Tech') {
    $breakdown.publicImpact += 1.5
    $reasons.Add($(if ($beat -eq 'Agriculture') { 'farming beat' } else { 'technology beat' }))
  }
  if ($urgent -gt 0) { $reasons.Add('urgent public consequence') }
  elseif ($public -gt 0) { $reasons.Add('public-policy consequence') }
  elseif ($economic -gt 0) { $reasons.Add('economic consequence') }

  $summaryWords = Get-NewsWordCount ([string]$Item.summary)
  if ($summaryWords -ge 45) { $breakdown.evidence += 0.75 }
  if ($summaryWords -ge 90) { $breakdown.evidence += 0.5 }
  if (Test-SubstantiveFigure $Item.title $Item.summary) { $breakdown.evidence += 1.25; $reasons.Add('specific figure') }
  if ($summaryWords -eq 0) { $breakdown.penalties -= 2.0; $reasons.Add('headline only') }
  elseif ($summaryWords -lt 25) { $breakdown.penalties -= 1.5; $reasons.Add('thin source evidence') }
  elseif ($summaryWords -lt 45) { $breakdown.penalties -= 0.75; $reasons.Add('limited source evidence') }

  $headlineText = ConvertTo-CanonicalNewsText $plainTitle
  $headlineActions = Get-NewsMatchCount $headlineText $script:NEWS_ACTION 2
  if ($headlineActions) {
    $breakdown.materiality = [Math]::Min($headlineActions, 2) * 1.25
    $reasons.Add('material action in headline')
  }
  # Quote marks built from code points, never as literals. This file is UTF-8 without a
  # BOM and PowerShell 5.1 reads that as ANSI, so a literal curly quote or guillemet in
  # a character class arrives mangled - and the repository's ASCII guard fails the build
  # before it ever runs. Same reason the mojibake markers in fetch-news are constructed.
  $quoteChars = '"' + ([string][char]0x201C) + ([string][char]0x201D) + ([string][char]0x00AB) + ([string][char]0x00BB)
  $quotePattern = '[' + [regex]::Escape($quoteChars) + ']'
  $speechOnly = (Get-NewsMatchCount $headlineText $script:NEWS_SPEECH 1) -gt 0 -or
    (([string]$Item.title -match $quotePattern) -and -not $headlineActions)
  if ($speechOnly -and -not $headlineActions) {
    $breakdown.penalties -= 2.5
    $reasons.Add('speech or quote without a material action')
  }

  $junk = Get-NewsMatchCount $text $script:NEWS_JUNK 1
  $low = Get-NewsMatchCount $headlineText $script:NEWS_LOW_VALUE 2
  if ($junk) { $breakdown.penalties -= 6.0; $reasons.Add('low-value entertainment') }
  if ($low) { $breakdown.penalties -= ([Math]::Min($low, 2) * 2.0); $reasons.Add('opinion, speech, or desk filler') }
  if ((ConvertTo-NewsText $Item.title) -match '^(daily|weekly|(?:eritrea )?haddas|(?:eritrea )?alhaditha)\b.*\b20\d{2}$') {
    $breakdown.penalties -= 10.0
    $reasons.Add('edition label, not a story headline')
  }

  $score = 0.0
  foreach ($value in $breakdown.Values) { $score += [double]$value }
  $confidence = if ($score -ge 15) { 'high' } elseif ($score -ge 10) { 'medium' } else { 'low' }
  return [pscustomobject]@{
    Score       = [Math]::Round($score, 2)
    Breakdown   = [pscustomobject]$breakdown
    Reasons     = $reasons.ToArray()
    Topic       = $beat
    Confidence  = $confidence
    AgeHours    = if ($null -eq $ageHours) { $null } else { [Math]::Round($ageHours, 1) }
  }
}

# The largest death toll a report states: a number next to "killed", "dead", "died",
# "deaths" and the like, in either order ("31 dead", "kills at least 40"). Years are not
# tolls. Used by the Wall Street Journal bar below and in scripts/wsj-standards.ps1.
function Get-NewsMassToll([string]$Text) {
  # An age set off by commas or brackets goes first, while they are still there: "Ncube, 83,
  # was killed" was read as 83 dead (28 Dec 2026).
  $said = $Text -replace '(?<=\p{L})(?:, ?(?:\d{1,2}|1[01]\d)(?=,)| \((?:\d{1,2}|1[01]\d)\))', '' -replace '(?i)\baged (?:between )?\d{1,3}(?:(?:,| and| to| or) \d{1,3}\b)*', ''
  $plain = ConvertTo-NewsText $said
  if (-not $plain) { return 0 }
  # Not an age or a span: "an 86-year-old who died", "five years after his death".
  $num = '(?<n>\d{1,3}(?: \d{3})+|\d+)(?! (?:year|years|yr|day|days|week|weeks|month|months|hour|hours|minute|minutes|km|percent|per cent)\b)'
  # Victims, not only the dead: a mass abduction ("78 abducted children") counts too.
  $death = '(?:killed|dead|died|deaths|bodies|slain|fatalities|lives|abducted|kidnapped|hostages)'
  $best = 0
  foreach ($rx in @(
      ($num + ' (?:[a-z]+ ){0,3}?' + $death + '\b'),
      ('\b(?:kill|kills|killed|killing|claims|claimed|leaves|left|toll(?: rises| climbs)?(?: to| at)?) (?:at least |more than |over |nearly |about |some )?' + $num + '\b'))) {
    foreach ($m in [regex]::Matches($plain, $rx)) {
      $digits = $m.Groups['n'].Value -replace ' ', ''
      $v = 0
      if (-not [int]::TryParse($digits, [ref]$v)) { continue }
      if ($digits.Length -eq 4 -and $v -ge 1900 -and $v -le 2100) { continue }
      if ($v -gt $best) { $best = $v }
    }
  }
  # Spelled-out hundreds: "one hundred ninety-one murders", "hundreds killed".
  if ($best -lt 100 -and $plain -match '\b(?:hundred|hundreds|thousand|thousands)\b (?:[a-z]+ ){0,3}?(?:killed|dead|died|deaths|bodies|murders|abducted|kidnapped)\b') { $best = 100 }
  return $best
}

# The Wall Street Journal bar for a feed item, before any model is paid to write it.
# A routine crime or casualty report (see the penalty in Get-EditorialScore) is not
# assigned at all unless the toll is large enough to be national news; the writer then
# judges that one again (Test-WsjBar in scripts/wsj-standards.ps1). Owner, 18 Nov 2026:
# "delete stories that include death or killed ... unless it's super major".
$script:NEWS_WSJ_MASS_TOLL = 25
# An obituary of a public figure is not a casualty report; the Journal runs them.
function Test-NewsObituary([string]$Title) {
  $t = ConvertTo-NewsText $Title
  if ($t -notmatch '\b(?:dies|died|death|dead|passes away|passed away)\b') { return $false }
  if ($t -match '\b(?:kill|killed|kills|murder|murdered|shot|shooting|stab|stabbed|crash|accident|collision|attack|attacked|drown|drowns|drowned|fire|blast|explosion|collapse|bodies|found dead|suicide|falling|fell|hanged|beaten|lynched|probe into)\b') { return $false }
  if ($t -match '\b(?:at|aged) (?:age )?\d{2,3}\b') { return $true }
  return ($t -match '\b(?:former|minister|ambassador|president|chief|leader|legend|star|comedian|singer|musician|artist|footballer|coach|lawyer|bishop|archbishop|king|queen|senator|governor|general|commander|founder|veteran|icon|actor|actress|writer|author|journalist|figure|politician|businessman|tycoon|activist|legacy|mp)\b')
}
function Test-NewsBelowWsjBar($Item) {
  if (@($Item.rankReasons) -notcontains 'routine crime or casualty report') { return $false }
  if (Test-NewsObituary ([string]$Item.title)) { return $false }
  return ((Get-NewsMassToll ([string]$Item.title + ' ' + [string]$Item.summary)) -lt $script:NEWS_WSJ_MASS_TOLL)
}

function Select-NewsCandidates([object[]]$Items, [int]$Limit, [int]$LiveSources) {
  $picked = New-Object System.Collections.Generic.List[object]
  $pickedUrls = @{}
  $usedSources = @{}
  $usedTopics = @{}

  foreach ($relax in @($false, $true)) {
    while ($picked.Count -lt $Limit) {
      $best = $null
      $bestAdjusted = [double]::NegativeInfinity
      foreach ($item in $Items) {
        if ($pickedUrls.ContainsKey([string]$item.url)) { continue }
        if (Test-NewsBelowWsjBar $item) { continue }
        $sameEvent = $false
        foreach ($chosen in $picked) {
          if (Test-SameNewsEvent $item._titleSig $item._eventSig $chosen._titleSig $chosen._eventSig) {
            $sameEvent = $true
            break
          }
        }
        if ($sameEvent) { continue }

        $sourceUses = if ($usedSources.ContainsKey([string]$item.source)) { [int]$usedSources[[string]$item.source] } else { 0 }
        $topicUses = if ($usedTopics.ContainsKey([string]$item.topicHint)) { [int]$usedTopics[[string]$item.topicHint] } else { 0 }
        if (-not $relax -and $LiveSources -gt 1 -and $sourceUses -ge 2) { continue }
        if (-not $relax -and $topicUses -ge 2) { continue }

        $diversityPenalty = ($sourceUses * 1.25) + ($topicUses * 1.0)
        $adjusted = [double]$item.score - $diversityPenalty
        if ($adjusted -gt $bestAdjusted) { $best = $item; $bestAdjusted = $adjusted }
      }
      if (-not $best) { break }

      $best | Add-Member -NotePropertyName selectionScore -NotePropertyValue ([Math]::Round($bestAdjusted, 2)) -Force
      $best | Add-Member -NotePropertyName diversityPenalty -NotePropertyValue ([Math]::Round(([double]$best.score - $bestAdjusted), 2)) -Force
      $picked.Add($best)
      $pickedUrls[[string]$best.url] = $true
      $sourceKey = [string]$best.source
      $topicKey = [string]$best.topicHint
      $usedSources[$sourceKey] = if ($usedSources.ContainsKey($sourceKey)) { [int]$usedSources[$sourceKey] + 1 } else { 1 }
      $usedTopics[$topicKey] = if ($usedTopics.ContainsKey($topicKey)) { [int]$usedTopics[$topicKey] + 1 } else { 1 }
    }
    if ($picked.Count -ge $Limit) { break }
  }
  # The strict diversity pass may defer a repeated outlet until the relaxed fill pass.
  # Re-sort after every candidate has its final penalty so a deferred but stronger item
  # cannot sit below a weaker ceremonial item and accidentally become the reserve.
  return @($picked.ToArray() | Sort-Object -Property `
    @{ Expression = { [double]$_.selectionScore }; Descending = $true },
    @{ Expression = { [double]$_.score }; Descending = $true },
    @{ Expression = { [string]$_.title }; Descending = $false })
}

# A story set abroad needs a second outlet AND has to name the country somewhere in what
# the outlets filed. Two outlets were not enough on their own: on 28 Oct 2026 Cabo Verde's
# lead was "Two trains collide in Spain", carried by two Cabo Verdean sites with no word
# about Cabo Verde or its people in either. $NamesCountry is the caller's check of every
# member's headline and full summary; it defaults to true so older callers keep working.
# The capitals of every African country except $Code, from app.js COUNTRY_INFO, for
# Get-CountryRelevance's -ForeignPlaces. Left out: names that are something else in
# local news - Victoria (the lake), Praia (Portuguese for beach), Juba on the Somalia
# desk (the Juba river and Jubaland), Laayoune on the Morocco desk.
$script:CAPITAL_SKIP = @('victoria', 'praia')
$script:CAPITAL_SKIP_FOR = @{ so = @('juba'); ma = @('laayoune') }
$script:SOUTH_AFRICAN_PLACES = @('Cape Town','Durban','Johannesburg','Pretoria','Soweto','Bloemfontein','Gqeberha','Ekurhuleni','eThekwini',
                                 'KwaZulu-Natal','Gauteng','Western Cape','Eastern Cape','Northern Cape','Mpumalanga','Amanzimtoti','Plettenberg Bay')
function Get-ForeignCapitalTerms([string]$Root, [string]$Code) {
  if (-not $script:AFRICAN_CAPITALS) {
    $map = @{}
    $appPath = Join-Path $Root 'app.js'
    if (Test-Path $appPath) {
      $app = [IO.File]::ReadAllText($appPath, [Text.Encoding]::UTF8)
      foreach ($m in [regex]::Matches($app, "(\w\w): \{ name: (?:'[^']*'|""[^""]*""),\s*region: '[^']*',\s*capital: (?:'([^']+)'|""([^""]+)"")")) {
        $map[$m.Groups[1].Value] = if ($m.Groups[2].Success) { $m.Groups[2].Value } else { $m.Groups[3].Value }
      }
    }
    $script:AFRICAN_CAPITALS = $map
  }
  $skip = @($script:CAPITAL_SKIP) + @($script:CAPITAL_SKIP_FOR[$Code])
  $out = New-Object System.Collections.Generic.List[string]
  foreach ($cc in $script:AFRICAN_CAPITALS.get_Keys()) {
    if ($cc -eq $Code) { continue }
    $capital = [string]$script:AFRICAN_CAPITALS[$cc]
    if (-not $capital -or $skip -contains $capital.ToLowerInvariant()) { continue }
    $out.Add($capital)
  }
  # South Africa's cities and provinces as well: papers in Lesotho, Eswatini, Botswana and
  # Namibia carry its local news without naming the country. Lesotho's Sunday Express had a
  # Cape Town fire, a closed Durban beach and a road fire near Amanzimtoti on 27 Dec 2026,
  # and all three were on their way to Lesotho's page. (Not Limpopo: also a river.)
  if ($Code -ne 'za') { foreach ($t in $script:SOUTH_AFRICAN_PLACES) { if (-not $out.Contains($t)) { $out.Add($t) } } }
  return $out.ToArray()
}

# Extra stories a big country's page carries, over the desk's default (five stories from
# six candidates). Until Dec 2026 every country had five, so Nigeria's 230 million people
# got the same column as the Seychelles' 130,000; on 9 Dec 2026 the feeds held twelve
# usable candidates for Nigeria, Kenya, South Africa, Ghana and most of the other big
# countries. The owner approved the extra spend (about 30 stories a day). Seven of the
# most populous get three more, the next eleven one more. fetch-news.ps1 adds the same
# number to the candidates it ranks, write-briefs.ps1 to the stories it writes.
$script:NEWS_COUNTRY_EXTRA_SLOTS = @{
  ng = 3; et = 3; eg = 3; cd = 3; za = 3; ke = 3; tz = 3
  gh = 1; ug = 1; dz = 1; ma = 1; sd = 1; ao = 1; mz = 1; ci = 1; cm = 1; mg = 1; ne = 1
}
function Get-NewsCountryExtraSlots([string]$Code) {
  return [int]$script:NEWS_COUNTRY_EXTRA_SLOTS[([string]$Code).ToLowerInvariant()]
}

# Other names for each country, as the paper's French-, Portuguese- and Spanish-language
# outlets and its own English copy write them. data/sources.json has one English name per
# country (and match terms for some), so on 4 Nov 2026 Folha 8's Ebola count "NA
# RDCONGO" ran as Angola's news and a Sidwaya editorial on Algerian troops for Niger as
# Burkina Faso's: neither "RDCongo" nor "Algerie" was a foreign name to the desk. A list
# is the desk's own terms on its own desk and foreign on every other. Left out because
# they are ordinary words elsewhere: Maurice (a first name), Gana (Spanish "wins"), Somali
# (Ethiopia's Somali region), Central African (CEMAC, the region), CAR.
$script:NEWS_COUNTRY_ALIASES = @{
  dz = @('Algerian','Algerie','Algerien','Algerienne','Argelia')
  ao = @('Angolan','Angolais','Angolaise','Angolano','Angolana')
  bj = @('Beninese','Beninois','Beninoise')
  bw = @('Motswana','Batswana')
  bf = @('Burkina','Burkinabe')
  bi = @('Burundian','Burundais','Burundaise')
  cm = @('Cameroonian','Cameroun','Camerounais','Camerounaise','Camaroes','Camerun')
  cv = @('Cabo Verde','Cape Verdean','Cap Vert','Cabo Verdiano','Caboverdiano','Cabo Verdiana')
  cf = @('Centrafrique','Republique centrafricaine','Centrafricain','Centrafricaine')
  td = @('Chadian','Tchad','Tchadien','Tchadienne','Chade')
  km = @('Comorian','Comoran','Comores','Comorien','Comorienne')
  cg = @('Congo','Congolese','Congolais','Congolaise','Congo Brazzaville','Republique du Congo','Republica do Congo','Brazzaville')
  cd = @('Congo','Congolese','Congolais','Congolaise','DRC','Democratic Republic of Congo','Democratic Republic of the Congo',
         'RDC','RD Congo','RDCongo','Republique democratique du Congo','Republica Democratica do Congo','Congo Kinshasa')
  ci = @('Cote d Ivoire','Ivorian','Ivoirien','Ivoirienne','Costa do Marfim','Costa de Marfil')
  dj = @('Djiboutien','Djiboutienne')
  eg = @('Egyptian','Egypte','Egyptien','Egyptienne','Egito','Egipto')
  gq = @('Equatorial Guinean','Equatoguinean','Equato Guinean','Guinee equatoriale','Guinea Ecuatorial','Guine Equatorial','Ecuatoguineano')
  er = @('Eritrean','Erythree','Erythreen','Erythreenne','Eritreia')
  sz = @('Swaziland','Swazi')
  et = @('Ethiopian','Ethiopie','Ethiopien','Ethiopienne','Etiopia')
  ga = @('Gabonese','Gabonais','Gabonaise')
  gm = @('Gambian','Gambie','Gambien','Gambienne')
  gh = @('Ghanaian','Ghaneen','Ghaneenne')
  gn = @('Guinean','Guinee','Guineen','Guineenne','Guinee Conakry','Guine Conakry','Guine Conacri')
  # "Guinean" is both Guineas' word in English copy ("Guinean wrestler Ndoc" is from Bissau).
  gw = @('Guinea Bissau','Guinee Bissau','Guine Bissau','Bissau Guinean','Bissau Guineen','Guineense','Guine','Guinean')
  ke = @('Kenyan','Kenyane','Quenia')
  ls = @('Basotho','Mosotho')
  lr = @('Liberian','Liberien','Liberienne')
  ly = @('Libyan','Libye','Libyen','Libyenne','Libia')
  mg = @('Malagasy','Malgache')
  mw = @('Malawian')
  ml = @('Malian','Malien','Malienne')
  mr = @('Mauritanian','Mauritanie','Mauritanien','Mauritanienne')
  mu = @('Mauritian','Ile Maurice','Mauricien','Mauricienne')
  ma = @('Moroccan','Maroc','Marocain','Marocaine','Marrocos','Marruecos')
  mz = @('Mozambican','Mocambique','Mocambicano','Mocambicana','Mozambicain')
  na = @('Namibian','Namibie','Namibien','Namibienne')
  ne = @('Nigerien','Nigerienne')
  # Places in Nigeria named after its neighbours: without these, "Niger State governor"
  # and "Benin City" read as Niger and Benin news on the Nigeria desk.
  ng = @('Nigerian','Nigeriane','Niger State','Niger Delta','Benin City')
  rw = @('Rwandan','Rwandais','Rwandaise','Ruanda')
  st = @('Sao Tome','Sao Tome and Principe','Sao Tome e Principe','Santomean','Santomense')
  sn = @('Senegalese','Senegalais','Senegalaise')
  sc = @('Seychellois','Seychelloise')
  sl = @('Sierra Leonean','Serra Leoa','Sierra Leonais','Sierra Leonaise')
  so = @('Somalie','Somalien','Somalienne','Somaliland')
  za = @('South African','Afrique du Sud','Sud africain','Sud africaine','Africa do Sul','Sudafrica','East London')
  ss = @('South Sudanese','Soudan du Sud','Sud Soudan','Sudao do Sul')
  sd = @('Sudanese','Soudan','Soudanais','Soudanaise','Sudao')
  tz = @('Tanzanian','Tanzanie','Tanzanien','Tanzanienne')
  tg = @('Togolese','Togolais','Togolaise')
  tn = @('Tunisian','Tunisie','Tunisien','Tunisienne')
  ug = @('Ugandan','Ouganda','Ougandais','Ougandaise')
  zm = @('Zambian','Zambie','Zambien','Zambienne')
  zw = @('Zimbabwean','Zimbabween')
  eh = @('Sahara Occidental','Sahara Occidentale','Sahrawi','Saharawi')
}
# Morocco's press writes about the Sahara every day; Western Sahara's names stay off the
# Morocco desk's foreign list, as the English name always has (sources.json lists it
# only as the desk's own country).
$script:NEWS_ALIAS_SKIP_FOR = @{ ma = @('eh') }
# Home on the desk, but too broad to make a story foreign anywhere else.
$script:NEWS_COUNTRY_OWN_ONLY = @{ so = @('Somali','Somalis'); cf = @('Central African') }
# Places and things named after a country that are not that country: they take their
# words before a country name can, and count for no desk. Indian hemp is what Senegal's
# police seize ("Louga police seize 7 kg of cannabis" read as Indian news).
$script:NEWS_PLACE_NEUTRAL = @(
  'Gulf of Guinea','Golfe de Guinee','Golfo da Guine','Golfo de Guinea','Lake Chad','Lac Tchad','Lake Chad Basin',
  'River Niger','Niger River','Fleuve Niger','Congo River','Fleuve Congo','Congo Basin','Bassin du Congo',
  'Senegal River','Fleuve Senegal','Gambia River','Lake Malawi','Lac Malawi','Papua New Guinea',
  'Indian Ocean','Ocean Indien','Oceano Indico','Indian hemp','Chanvre indien',
  # 27 Dec 2026: Mali's irrigation agency, a street in Mindelo, the first ladies ("damas" is also Damascus), and the
  # order that runs hospitals in Cameroon.
  'Office du Niger','Rua de Lisboa','Primeras Damas','Primeiras Damas','Ordre de Malte','Saint Jean de Malte','Order of Malta',
  # Currencies are not places: "from United States dollars to Chinese renminbi" is how
  # the Zimbabwe Independent described a Zimbabwean utility's loan (9 Nov 2026).
  'United States dollar','United States dollars','American dollar','American dollars','dollar americain',
  'dollars americains','dolar americano','dolares americanos','Chinese yuan','Chinese renminbi','yuan chinois',
  'British pound','British pounds','livre sterling','Indian rupee','Indian rupees','Japanese yen',
  'Swiss franc','Swiss francs','franc suisse','Saudi riyal','Emirati dirham','Russian rouble','Russian ruble',
  'Turkish lira'
)
# Competitions that share their name with African ones (the CAF Champions League, Benin's
# Celtiis Ligue 1, Ghana's Premier League): they make a feed item external at ranking,
# but they do not make a written story foreign.
$script:NEWS_SHARED_COMPETITIONS = @('premier league','champions league','ligue 1')
# Town names that are ordinary words or names in English copy.
$script:NEWS_TOWN_SKIP = @('george','nigel','brits','orkney','lira','same','victoria','praia',
  'waterloo','greenville','harper','buchanan','dundee','bethlehem','heidelberg','carnot','mango','berber',
  'songo','delmas','trinidad','santiago','alexandria','marina','central','kingston','newcastle','richmond',
  'cambridge','oxford','florida','palma','sandton city','new halfa','mbera')
# Provinces, districts and small towns by the names newspapers use, for the desks whose
# own list was one or two names long. On 27 Dec 2026 a storm that took the roofs off 400
# homes in Massingir, in Mozambique's Gaza province, was turned away as news from the Gaza
# Strip. A story that names one of these is the desk's own.
$script:NEWS_COUNTRY_PLACES = @{
  bw = @('Chobe','Okavango','Kgalagadi','Ngamiland','Kweneng','Kgatleng','Orapa','Selibe Phikwe','Makgadikgadi')
  cf = @('Ouham','Vakaga','Mbomou','Haut-Mbomou','Basse-Kotto','Haute-Kotto','Ouaka','Nana-Mambere','Mambere-Kadei','Lobaye','Birao','Begoua')
  cm = @('Adamaoua','Mfoundi','Wouri','Bakassi','Logone-et-Chari','Moungo','Extreme-Nord')
  cv = @('Santo Antao','Sao Vicente','Sao Nicolau','Tarrafal','Cha das Caldeiras','Ribeira Grande de Santiago')
  dj = @('Tadjourah','Ali Sabieh','Balbala','Doraleh','Damerjog')
  eh = @('Laayoune','El Aaiun','Dakhla','Tindouf','Guerguerat','Tifariti','Bir Lehlou')
  er = @('Massawa','Assab','Mendefera','Dekemhare','Gash Barka','Dahlak','Adi Keyh','Nakfa')
  gm = @('Serrekunda','Serekunda','Brikama','Bakau','Kanifing','Kololi','Kerewan','Janjanbureh','Niumi')
  gq = @('Bioko','Annobon','Rio Muni','Wele-Nzas','Kie-Ntem','Djibloho','Oyala','Obiang')
  gw = @('Bissagos','Bijagos','Quinara','Tombali','Biombo','Bubaque','Canchungo','Mansoa')
  km = @('Anjouan','Moheli','Grande Comore','Ngazidja','Ndzuwani','Mwali','Domoni','Mitsamiouli')
  lr = @('Nimba','Montserrado','Grand Gedeh','Grand Bassa','Lofa','Bong County','Margibi','Grand Cape Mount','Sinoe','Maryland County','River Gee','Gbarpolu','Paynesville')
  ls = @('Leribe','Mafeteng','Quthing','Semonkong','Katse','Polihali','Mohale Dam')
  ly = @('Cyrenaica','Fezzan','Tripolitania','Misrata','Zintan','Zuwara','Zawiya','Sabha','Derna','Tobruk','Ajdabiya','Brega','Ras Lanuf','Sirte','Kufra','Murzuq','Sebha')
  mu = @('Pointe-aux-Canonniers','Grand Baie','Flic-en-Flac','Curepipe','Quatre-Bornes','Vacoas','Beau-Bassin','Rodrigues','Agalega','Pamplemousses','Riviere du Rempart','Trou-aux-Biches','Plaine Verte')
  mz = @('Gaza Province','Provincia de Gaza','Massingir','Bilene','Chicualacuala','Mabalane','Guija','Massangena','Manjacaze','Mandlakazi','Cabo Delgado','Niassa','Zambezia','Sofala','Inhambane','Inhassoro','Macomia','Limpopo Valley')
  na = @('Kunene','Erongo','Omusati','Oshana','Oshikoto','Ohangwena','Hardap','Omaheke','Otjozondjupa','Khomas','Kharas','Oranjemund','Opuwo','Arandis','Oshakati')
  sc = @('Mahe','Praslin','La Digue','Aldabra','Beau Vallon','Anse Royale','Baie Lazare','Ile Perseverance','Sesel','Seselwa')
  st = @('Agua Grande','Cantagalo','Lobata','Regiao Autonoma do Principe')
  sz = @('Manzini','Lubombo','Hhohho','Shiselweni','Matsapha','Nhlangano','Lavumisa','Ezulwini','Mhlume','Simunye')
}

# One desk's names: its own (registry name, match terms, the aliases above and its
# capital) and everyone else's. Returns Name, Own, Foreign (other countries' names, for
# Get-CountryRelevance), Places (other African capitals, Get-ForeignCapitalTerms) and
# Towns (the country's towns on our own map, and NEWS_COUNTRY_PLACES; for the place checks
# only: "US Navy destroyer arrives in Mombasa" is Kenyan news). Until 27 Dec 2026 a town
# needed 100,000 people, so Botswana's desk knew one town and Namibia's did not know
# Walvis Bay.
function Get-NewsDeskTerms($Registry, [string]$Code, [string]$Root) {
  $entry = $Registry.$Code
  $name = [string]$entry.name
  $own = New-Object System.Collections.Generic.List[string]
  foreach ($t in @($name) + @($entry.match) + @($script:NEWS_COUNTRY_ALIASES[$Code]) + @($script:NEWS_COUNTRY_OWN_ONLY[$Code])) {
    if ($t -and -not $own.Contains([string]$t)) { $own.Add([string]$t) }
  }
  $places = @(Get-ForeignCapitalTerms $Root $Code)
  $capital = [string]$script:AFRICAN_CAPITALS[$Code]
  if ($capital -and $script:CAPITAL_SKIP -notcontains $capital.ToLowerInvariant() -and -not $own.Contains($capital)) { $own.Add($capital) }
  $ownKeys = @{}
  foreach ($t in $own) { $ownKeys[(ConvertTo-NewsText $t)] = $true }
  $foreign = New-Object System.Collections.Generic.List[string]
  foreach ($p in $Registry.PSObject.Properties) {
    if ($p.Name -eq '_comment' -or $p.Name -eq $Code -or @($script:NEWS_ALIAS_SKIP_FOR[$Code]) -contains $p.Name) { continue }
    foreach ($t in @($p.Value.name) + @($script:NEWS_COUNTRY_ALIASES[$p.Name])) {
      if (-not $t) { continue }
      $k = ConvertTo-NewsText ([string]$t)
      if ($k -and -not $ownKeys.ContainsKey($k)) { $foreign.Add([string]$t) }
    }
  }
  $named = @{}
  foreach ($t in @($foreign) + @($places) + @($script:NEWS_EXTERNAL_COUNTRIES)) { $named[(ConvertTo-NewsText $t)] = $true }
  $towns = New-Object System.Collections.Generic.List[string]
  $chunk = Join-Path $Root "data\countries\$Code.js"
  if (Test-Path $chunk) {
    $js = [IO.File]::ReadAllText($chunk, [Text.Encoding]::UTF8)
    foreach ($m in [regex]::Matches($js, '\{"name":"([^"]+)","lon":[-\d.]+,"lat":[-\d.]+,"pop":(\d+)')) {
      $people = [long]$m.Groups[2].Value
      if ($people -lt 5000) { continue }
      $k = ConvertTo-NewsText $m.Groups[1].Value
      # A smaller town needs a longer name: four letters are too often a word.
      if ($k.Length -lt $(if ($people -ge 100000) { 4 } else { 5 })) { continue }
      if ($named.ContainsKey($k) -or $ownKeys.ContainsKey($k) -or $script:NEWS_TOWN_SKIP -contains $k) { continue }
      $ownKeys[$k] = $true
      $towns.Add($m.Groups[1].Value)
    }
  }
  foreach ($t in @($script:NEWS_COUNTRY_PLACES[$Code])) {
    if (-not $t) { continue }
    $k = ConvertTo-NewsText $t
    if ($named.ContainsKey($k) -or $ownKeys.ContainsKey($k)) { continue }
    $ownKeys[$k] = $true
    $towns.Add($t)
  }
  return [pscustomobject]@{ Name = $name; Own = $own.ToArray(); Foreign = $foreign.ToArray(); Places = $places; Towns = $towns.ToArray()
                            StoryOwn = @($own) + @($towns)
                            StoryForeign = @($foreign) + @($places) + @($script:NEWS_EXTERNAL_COUNTRIES | Where-Object { $script:NEWS_SHARED_COMPETITIONS -notcontains $_ }) }
}

# The country names in normalised text, each word claimed once, longest name first:
# "south sudan" takes its words before "sudan" can, "dr congo" before "congo", "gulf of
# guinea" before "guinea". Own beats foreign for a name on both lists. One regex per
# list pair, cached: the desk calls this for every feed item.
$script:NEWS_PLACE_REGEX = @{}
# A people in the plural names its country as the singular does. Until 27 Dec 2026 "Libyans",
# "Kenyans" and "Sahrawis" named none: whole words only, and the lists hold the singular.
$script:NEWS_PEOPLE_PLURAL = '(?:(?<=\p{L}{5}n|\p{L}{4}(?:ne|no|na|i|se))s)?'
function Get-NewsPlaceHits([string]$NormalText, [string[]]$Own, [string[]]$Foreign) {
  $key = (@($Own) -join '|') + '#' + (@($Foreign) -join '|')
  $matcher = $script:NEWS_PLACE_REGEX[$key]
  if (-not $matcher) {
    $side = @{}
    foreach ($t in $script:NEWS_PLACE_NEUTRAL) { $side[(ConvertTo-NewsText $t)] = 'neutral' }
    foreach ($t in @($Foreign)) { $k = ConvertTo-NewsText $t; if ($k -and -not $side.ContainsKey($k)) { $side[$k] = 'foreign' } }
    foreach ($t in @($Own)) { $k = ConvertTo-NewsText $t; if ($k) { $side[$k] = 'own' } }
    $alternatives = @($side.Keys | Sort-Object -Property Length -Descending | ForEach-Object { [regex]::Escape($_) })
    $matcher = [pscustomobject]@{ Side = $side
                                  Regex = New-Object regex ('(?<![\p{L}\p{N}])(?:' + ($alternatives -join '|') + ')' + $script:NEWS_PEOPLE_PLURAL + '(?![\p{L}\p{N}])') }
    $script:NEWS_PLACE_REGEX[$key] = $matcher
  }
  $ownHits = 0
  $foreignNames = New-Object System.Collections.Generic.List[string]
  if ($NormalText) {
    foreach ($m in $matcher.Regex.Matches($NormalText)) {
      $s = $matcher.Side[$m.Value]
      if (-not $s) { $s = $matcher.Side[$m.Value.Substring(0, $m.Value.Length - 1)] }
      if ($s -eq 'own') { $ownHits++ } elseif ($s -eq 'foreign') { $foreignNames.Add($m.Value) }
    }
  }
  return [pscustomobject]@{ Own = $ownHits; Foreign = $foreignNames.Count; ForeignNames = $foreignNames.ToArray() }
}

# A written story is the desk's when its headline, dek or opening paragraph names the
# country (or its people or places). One that names none of them while its headline or
# dek names another country, an African capital or a city abroad belongs to that place.
# The writer's own countryLink answer missed both 4 Nov 2026 stories above: the Ebola
# story never mentions Angola, and the Algeria one names Burkina Faso only in passing in
# its second paragraph. Returns the reason, or '' when the story is the desk's.
function Get-StoryPlaceIssue($Story, $Desk) {
  $head = Get-NewsPlaceHits (ConvertTo-NewsText (([string]$Story.headline) + ' ' + ([string]$Story.dek))) $Desk.StoryOwn $Desk.StoryForeign
  if ($head.Own -or -not $head.Foreign) { return '' }
  $opening = [string](@($Story.paragraphs | Where-Object { ([string]$_).Trim() }) | Select-Object -First 1)
  if ((Get-NewsPlaceHits (ConvertTo-NewsText $opening) $Desk.StoryOwn $Desk.StoryForeign).Own) { return '' }
  return ('names ' + ((@($head.ForeignNames) | Select-Object -Unique) -join ', ') + ' but never ' + $Desk.Name)
}

# The same test on a feed item, before any model call: an item that never names the
# country (or its people or towns) anywhere in its title, summary or article text, while
# its headline or opening names somewhere else, is that place's news. On 9 Nov 2026 the
# writer was paid to draft nine such items and then threw them away (Poland's Krakow
# shooting for Morocco, DR Congo's North Kivu for Rwanda, a marathon in France for
# Benin). Only the opening counts against an item: "Zesa makes bid to pay US$1bn debt in
# yuan" names the United States and China deep in the text, never Zimbabwe, and is
# Zimbabwean news. Returns the reason, or ''.
function Get-NewsItemPlaceIssue($Item, $Desk) {
  $body = (([string]$Item.summary) + ' ' + ([string]$Item.articleEvidence)).Trim()
  $all = Get-NewsPlaceHits (ConvertTo-NewsText (([string]$Item.title) + ' ' + $body)) $Desk.StoryOwn $Desk.StoryForeign
  if ($all.Own -or -not $all.Foreign) { return '' }
  $opening = Get-NewsPlaceHits (ConvertTo-NewsText (([string]$Item.title) + ' ' + $body.Substring(0, [Math]::Min(300, $body.Length)))) $Desk.StoryOwn $Desk.StoryForeign
  if (-not $opening.Foreign) { return '' }
  return ('names ' + ((@($opening.ForeignNames) | Select-Object -Unique -First 3) -join ', ') + ' but never ' + $Desk.Name)
}

function Test-NewsCountryLink([string]$CountryMatch, [int]$OutletCount, [bool]$NamesCountry = $true) {
  if ($CountryMatch -ne 'external') { return $true }
  return ($OutletCount -ge 2 -and $NamesCountry)
}

# Whether any member of a cluster names the country (its name, people or places from the
# registry's match list) in its headline or anywhere in its summary.
# $Members is untyped and enumerated through the pipeline on purpose: the desk passes a
# cluster's Generic.List[object], and on PowerShell 7.4 both @($list) and binding it to an
# [object[]] parameter throw "Argument types do not match". That killed the 29 Oct 2026
# desk runs at this call and no edition was published.
function Test-NewsClusterNamesCountry($Members, [string[]]$Terms) {
  foreach ($member in ($Members | ForEach-Object { $_ })) {
    $text = ConvertTo-NewsText (([string]$member.title) + ' ' + ([string]$member.summary))
    if ((Get-NewsMatchCount $text $Terms 1) -gt 0) { return $true }
  }
  return $false
}

# The id each report was published under in the last few editions, by country and source
# address. An item's id hashes its headline and opening, so when an outlet edits either,
# the same report came back under a new id and was written up again: nine times in the
# 14 editions to 5 Nov 2026 ("Potraz shifts to enabling digital innovation" on 31 Oct
# and again on 1 Nov), each a second page. The story keeps its first id instead, and the
# new draft replaces it.
function Get-RecentLeadIds([string]$Root, [int]$Editions = 4) {
  $ids = @{}
  $files = @(Get-ChildItem (Join-Path $Root 'data\archive') -Filter '20*.js' -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -Last $Editions)
  foreach ($file in $files) {
    try {
      $raw = [IO.File]::ReadAllText($file.FullName, [Text.Encoding]::UTF8)
      $m = [regex]::Match($raw, 'byCountry:\s*(\{[\s\S]*\}),\s*markets:')
      if (-not $m.Success) { continue }
      $byCountry = $m.Groups[1].Value | ConvertFrom-Json
      foreach ($p in $byCountry.PSObject.Properties) {
        foreach ($story in @($p.Value)) {
          $lead = Get-PlainLink ([string](@($story.sources)[0].url))
          if ($lead -and $story.articleId) { $ids["$($p.Name) $lead"] = [string]$story.articleId }
        }
      }
    } catch {
      Write-Host "[ranking] earlier ids: could not read $($file.Name): $($_.Exception.Message)" -ForegroundColor DarkYellow
    }
  }
  return $ids
}

# Which of a country's scored items the desk chooses from.
# The page is today's news: stories up to $MaxAgeHours old that this paper has not printed.
# Owner, 27 Dec 2026: "it needs to be from that day not from prior days". Until then a short
# column was filled with stories up to three days old, or printed the day before (28 of the
# 197 on 27 Dec), which hid how little was new: nine countries had one new story or none.
# A short column is now filled the same day, by the second look (update-news.yml).
# With nothing new at all, the best story left stands alone, so no page is empty: one this
# paper has not printed and under $LastResortHours old, then any it has not printed, then
# whatever there is. Limit 0 means the usual number. Spare is what is left, for the caller
# to try when every item above is turned away later.
# $Items is untyped on purpose (see Test-NewsClusterNamesCountry).
function Select-NewsForToday($Items, [double]$MaxAgeHours, [double]$LastResortHours, $RanIds, [string]$Code) {
  $all = @($Items | ForEach-Object { $_ })
  $unprinted = @($all | Where-Object { -not $RanIds["$Code $(Get-PlainLink ([string]$_.url))"] })
  $today = @($unprinted | Where-Object { $null -eq $_.ageHours -or [double]$_.ageHours -le $MaxAgeHours })
  if ($today.Count) { $use = $today; $limit = 0; $why = '' }
  else {
    $limit = 1
    $use = @($unprinted | Where-Object { [double]$_.ageHours -le $LastResortHours })
    $why = 'nothing from today; the best unprinted story of the last days'
    if (-not $use.Count) { $use = $unprinted; $why = 'nothing from today; the best older story not printed before' }
    if (-not $use.Count) { $use = $all; $why = 'nothing unprinted; the best story stays' }
  }
  $used = @{}
  foreach ($x in $use) { $used[[string]$x.url] = $true }
  $spare = @($all | Where-Object { -not $used[[string]$_.url] } | Sort-Object -Property @{ Expression = { if ($RanIds["$Code $(Get-PlainLink ([string]$_.url))"]) { 1 } else { 0 } } }, @{ Expression = { [double]$_.score }; Descending = $true })
  return [pscustomobject]@{ Items = @($use); Limit = $limit; Why = $why; Spare = $spare }
}

# The continent-wide newsrooms (data/wires.json), read for every country on top of its own
# outlets. Shaped like a registry entry with scope 'regional': the relevance check then
# takes only what names the country in its headline or opening.
function Get-NewsWires([string]$Root) {
  $path = Join-Path $Root 'data\wires.json'
  if (-not (Test-Path $path)) { return @() }
  $list = ([IO.File]::ReadAllText($path, [Text.Encoding]::UTF8) | ConvertFrom-Json).wires
  return @($list | Where-Object { $_.feed } | ForEach-Object {
    [pscustomobject]@{ name = [string]$_.name; feed = [string]$_.feed; tier = [int]$_.tier; scope = 'regional'; state = 'ok'; requireMatch = $true; wire = $true }
  })
}

# A wire's items once for the whole run: those the editorial gate lets through, each with
# the text a country's name is looked for in (the headline and the first 140 characters,
# what Get-CountryRelevance reads). $Items is untyped: the feed reader returns a List.
function Select-NewsWireItems($Items) {
  $out = New-Object System.Collections.Generic.List[object]
  foreach ($it in $Items) {
    if (Get-NewsEditorialRejectReason $it.title $it.summary $it.url) { continue }
    $sum = [string]$it.summary
    $out.Add([pscustomobject]@{ item = $it; names = (ConvertTo-NewsText (([string]$it.title) + ' . ' + $sum.Substring(0, [Math]::Min(140, $sum.Length)))) })
  }
  return $out.ToArray()
}

# One pattern for all of a country's names in normalised text: a quick no for the 95 in 100
# wire stories that are about somewhere else.
function Get-NewsNamePattern([string[]]$Terms) {
  $parts = @($Terms | ForEach-Object { ConvertTo-NewsText $_ } | Where-Object { $_ } | Select-Object -Unique | ForEach-Object { [regex]::Escape($_) -replace '\\ ', '\s+' })
  if (-not $parts.Count) { return '(?!)' }
  return '(?<![\p{L}\p{N}])(?:' + ($parts -join '|') + ')' + $script:NEWS_PEOPLE_PLURAL + '(?![\p{L}\p{N}])'
}

# What each country has printed in the last editions: every source address and the English
# headline and opening, for the second look of the day.
function Get-PrintedStories([string]$Root, [int]$Editions = 3) {
  $out = @{}
  $files = @(Get-ChildItem (Join-Path $Root 'data\archive') -Filter '20*.js' -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -Last $Editions)
  foreach ($file in $files) {
    try {
      $m = [regex]::Match([IO.File]::ReadAllText($file.FullName, [Text.Encoding]::UTF8), 'byCountry:\s*(\{[\s\S]*\}),\s*markets:')
      if (-not $m.Success) { continue }
      foreach ($p in ($m.Groups[1].Value | ConvertFrom-Json).PSObject.Properties) {
        if (-not $out.ContainsKey($p.Name)) { $out[$p.Name] = New-Object System.Collections.Generic.List[object] }
        foreach ($story in @($p.Value)) {
          $links = @{}
          foreach ($s in @($story.sources)) { if ($s.url) { $links[(Get-PlainLink ([string]$s.url))] = $true } }
          $out[$p.Name].Add([pscustomobject]@{ links = $links; title = [string]$story.headline; text = (([string]$story.headline) + ' ' + ([string]$story.dek)); _titleSig = $null; _eventSig = $null })
        }
      }
    } catch {
      Write-Host "[ranking] printed stories: could not read $($file.Name): $($_.Exception.Message)" -ForegroundColor DarkYellow
    }
  }
  return $out
}

# Has this paper run the story already, from this outlet or another? $Printed is one
# country's list from Get-PrintedStories, untyped on purpose.
function Test-NewsPrinted($Item, $Printed, [string[]]$Terms) {
  if ($null -eq $Printed) { return $false }
  $link = Get-PlainLink ([string]$Item.url)
  foreach ($p in $Printed) {
    if ($p.links[$link]) { return $true }
    if ($null -eq $p._titleSig) { $p._titleSig = Get-NewsSignature $p.title $Terms; $p._eventSig = Get-NewsSignature $p.text $Terms }
    if (Test-SameNewsEvent $Item._titleSig $Item._eventSig $p._titleSig $p._eventSig) { return $true }
  }
  return $false
}

function ConvertTo-UtcMoment($Value) {
  # JSON dates are strings under 5.1 and [datetime] under pwsh 7.
  if ($null -eq $Value -or '' -eq [string]$Value) { return $null }
  if ($Value -is [datetime]) { return $Value.ToUniversalTime() }
  if ($Value -is [DateTimeOffset]) { return $Value.UtcDateTime }
  $when = [DateTimeOffset]::MinValue
  if ([DateTimeOffset]::TryParse([string]$Value, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal, [ref]$when)) { return $when.UtcDateTime }
  return $null
}

# How many of today's stories each country has: written today, not printed in an earlier
# edition, and no more than $MaxAgeHours old when the page was made. This is what a reader
# means by "Libya, 1 story", and what the second look and the coverage report count.
function Get-StoriesToday([string]$Root, $State = $null, $Now = $null, [double]$MaxAgeHours = 40, [int]$Editions = 4) {
  $out = @{}
  if (-not $State) { $State = [IO.File]::ReadAllText((Join-Path $Root 'data\briefs-state.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json }
  $nowUtc = if ($Now) { ([datetime]$Now).ToUniversalTime() } else { (Get-Date).ToUniversalTime() }
  $today = $nowUtc.ToString('yyyy-MM-dd')
  $earlier = @{}
  $files = @(Get-ChildItem (Join-Path $Root 'data\archive') -Filter '20*.js' -ErrorAction SilentlyContinue | Where-Object { $_.BaseName -lt $today } | Sort-Object Name | Select-Object -Last $Editions)
  foreach ($file in $files) {
    foreach ($m in [regex]::Matches([IO.File]::ReadAllText($file.FullName, [Text.Encoding]::UTF8), '"articleId":\s*"([^"]+)"')) { $earlier[$m.Groups[1].Value] = $true }
  }
  foreach ($p in $State.byCountry.PSObject.Properties) {
    $code = [string]$p.Name
    $out[$code] = 0
    $written = ConvertTo-UtcMoment $State.dates.$code
    if (-not $written -or $written.ToString('yyyy-MM-dd') -ne $today) { continue }
    foreach ($story in @($p.Value)) {
      if (-not $story -or $earlier[[string]$story.articleId]) { continue }
      $when = ConvertTo-UtcMoment $story.published
      if ($when -and ($written - $when).TotalHours -gt $MaxAgeHours) { continue }
      $out[$code]++
    }
  }
  return $out
}

function Select-NewsWriteableCandidates([object[]]$Items, [int]$Limit, [int]$MinEvidenceWords = 45) {
  return @($Items | Sort-Object -Property `
    @{ Expression = { if ([int]$_.evidenceWords -ge $MinEvidenceWords) { 1 } else { 0 } }; Descending = $true },
    @{ Expression = { [double]$_.selectionScore }; Descending = $true },
    @{ Expression = { [double]$_.score }; Descending = $true },
    @{ Expression = { [string]$_.title }; Descending = $false } | Select-Object -First $Limit)
}

# The outlet's own address without the feed's tracking tags ("?utm_source=rss"). With them,
# an outlet counts a reader we send as one from its own feed and never sees this paper
# (27 Dec 2026: 19 of 197 lead links). Nothing else in the address changes.
function Get-PlainLink([string]$Url) {
  $q = $Url.IndexOf('?')
  if ($q -lt 0) { return $Url }
  $hash = $Url.IndexOf('#', $q)
  $tail = ''
  if ($hash -ge 0) { $tail = $Url.Substring($hash); $Url = $Url.Substring(0, $hash) }
  $kept = @($Url.Substring($q + 1) -split '&' | Where-Object { $_ -and $_ -notmatch '^(utm_[a-z_]+|at_(medium|campaign|custom\d?|link\w*)|fbclid|gclid|mc_cid|mc_eid|maca)(=|$)' })
  return $Url.Substring(0, $q) + $(if ($kept.Count) { '?' + ($kept -join '&') } else { '' }) + $tail
}

function Get-NewsItemId([string]$Url, [string]$Title, [string]$Summary) {
  $sha = [Security.Cryptography.SHA256]::Create()
  try {
    $bytes = [Text.Encoding]::UTF8.GetBytes(($Url.Trim() + "`n" + $Title.Trim() + "`n" + $Summary.Trim()))
    return ([BitConverter]::ToString($sha.ComputeHash($bytes))).Replace('-', '').ToLowerInvariant().Substring(0, 20)
  } finally { $sha.Dispose() }
}

# The text of a feed or a news list, from its bytes. Almost every outlet sends UTF-8. Bytes
# that are not valid UTF-8 are read as Windows-1252, the set old Portuguese and French sites
# declare as iso-8859-1: Novo Jornal (Angola) sends its list that way, and read as UTF-8 every
# accented letter in it was lost (27 Dec 2026).
# Some sites send every page packed (gzip), whether or not they were asked to. The desk never
# asks, so it never unpacked either: on 28 Dec 2026 UN News began doing it, its feed was read
# as noise, and it was lost to all 55 countries. Told by the first two bytes, so a page that
# is not packed is left exactly as it came.
function Expand-PackedBytes($Bytes) {
  if (-not $Bytes -or $Bytes.Length -lt 18 -or $Bytes[0] -ne 0x1F -or $Bytes[1] -ne 0x8B) { return ,$Bytes }
  $from = New-Object IO.MemoryStream(,[byte[]]$Bytes)
  $to = New-Object IO.MemoryStream
  try {
    $unpack = New-Object IO.Compression.GZipStream($from, [IO.Compression.CompressionMode]::Decompress)
    try { $unpack.CopyTo($to) } finally { $unpack.Dispose() }
    return ,$to.ToArray()
  } catch { return ,$Bytes } finally { $to.Dispose(); $from.Dispose() }
}

function ConvertFrom-FeedBytes($Bytes) {
  if (-not $Bytes -or $Bytes.Length -eq 0) { return '' }
  $Bytes = Expand-PackedBytes $Bytes
  $strict = New-Object Text.UTF8Encoding($false, $true)
  try { return $strict.GetString($Bytes) } catch { }
  $head = [Text.Encoding]::ASCII.GetString($Bytes, 0, [Math]::Min(300, $Bytes.Length))
  if ($head -match '(?i)encoding\s*=\s*["''](?:iso-8859-1|iso-8859-15|windows-1252|latin1)["'']') {
    try { return [Text.Encoding]::GetEncoding(1252).GetString($Bytes) } catch { return [Text.Encoding]::GetEncoding('iso-8859-1').GetString($Bytes) }
  }
  return [Text.Encoding]::UTF8.GetString($Bytes)
}

# A feed's text as XML. A document that will not parse is tried once more with the two slips
# papers make put right: names only HTML knows (&ndash;, &eacute;), which made Novo Jornal's
# whole list unreadable, and a bare "&" in a headline.
function ConvertTo-FeedXml([string]$Text) {
  $Text = $Text.TrimStart([char]0xFEFF, ' ', "`t", "`r", "`n")
  try { return [xml]$Text } catch { $first = $_ }
  $keep = 'amp','lt','gt','quot','apos'
  $fixed = [regex]::Replace($Text, '&([A-Za-z][A-Za-z0-9]{1,9});', {
    param($m)
    if ($keep -ccontains $m.Groups[1].Value) { return $m.Value }
    $plain = [Net.WebUtility]::HtmlDecode($m.Value)
    if ($plain -ceq $m.Value) { return '&amp;' + $m.Groups[1].Value + ';' }
    return $plain
  })
  $fixed = [regex]::Replace($fixed, '&(?!(?:amp|lt|gt|quot|apos|#\d{1,7}|#x[0-9A-Fa-f]{1,6});)', '&amp;')
  try { return [xml]$fixed } catch { throw $first }
}

# The stories in a news sitemap, the list a paper keeps for Google News: address, headline and
# time, nothing else. Some papers with no feed have one (27 Dec 2026: Novo Jornal, Le360, The
# High Street Journal). Only entries carrying a news headline count, so a plain sitemap, which
# lists every page of a site, gives none. The desk reads the report itself for the rest.
function Get-NewsListItems($Xml) {
  $out = New-Object System.Collections.Generic.List[object]
  if (-not $Xml -or -not $Xml.urlset) { return $out }
  foreach ($u in @($Xml.urlset.url)) {
    if (-not $u -or -not $u.news) { continue }
    $n = @($u.news)[0]
    $title = if ($n.title -is [Xml.XmlElement]) { $n.title.InnerText } else { [string]$n.title }
    $loc   = if ($u.loc -is [Xml.XmlElement]) { $u.loc.InnerText } else { [string]$u.loc }
    $date  = if ($n.publication_date -is [Xml.XmlElement]) { $n.publication_date.InnerText } else { [string]$n.publication_date }
    if (-not "$title".Trim() -or -not "$loc".Trim() -or -not "$date".Trim()) { continue }
    $out.Add([pscustomobject]@{ title = "$title".Trim(); link = "$loc".Trim(); pubDate = "$date".Trim() })
    if ($out.Count -ge 120) { break }
  }
  return $out
}

# The date in a scrap of a page's text, in UTC, or $null. Day first, as African papers write it,
# unless the second number can only be a day. English, French, Portuguese and Spanish months.
function Get-NewsPageDate([string]$Text) {
  $plain = ([string]$Text).Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', ''
  $found = New-Object System.Collections.Generic.List[object]
  $add = {
    param([int]$At, [int]$End, [int]$Y, [int]$M, [int]$D, [string]$Rest)
    if ($M -gt 12 -and $D -le 12) { $M, $D = $D, $M }
    $day = [datetime]::MinValue
    if (-not [datetime]::TryParseExact(('{0:0000}-{1:00}-{2:00}' -f $Y, $M, $D), 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$day)) { return }
    $day = [datetime]::SpecifyKind($day, [DateTimeKind]::Utc)
    # A clock time counts only with its zone; without one the day is all we know.
    if ($Rest -match '^[T ](\d{2}):(\d{2})(?::\d{2})?(?:\.\d+)?\s*(Z|[+-]\d{2}:?\d{2})') {
      $shift = 0
      if ($Matches[3] -ne 'Z') { $z = $Matches[3] -replace ':', ''; $shift = [int]$z.Substring(1, 2) * 60 + [int]$z.Substring(3, 2); if ($z[0] -eq '-') { $shift = -$shift } }
      $day = $day.AddMinutes([int]$Matches[1] * 60 + [int]$Matches[2] - $shift)
    }
    $found.Add([pscustomobject]@{ at = $At; end = $End; when = $day })
  }
  foreach ($m in [regex]::Matches($plain, '\b(20\d{2})[-/](\d{1,2})[-/](\d{1,2})(?!\d)')) {
    $rest = $plain.Substring($m.Index + $m.Length, [Math]::Min(40, $plain.Length - $m.Index - $m.Length))
    & $add $m.Index ($m.Index + $m.Length) ([int]$m.Groups[1].Value) ([int]$m.Groups[2].Value) ([int]$m.Groups[3].Value) $rest
  }
  foreach ($m in [regex]::Matches($plain, '(?<![\d./-])(\d{1,2})[./-](\d{1,2})[./-](20\d{2})\b')) {
    & $add $m.Index ($m.Index + $m.Length) ([int]$m.Groups[3].Value) ([int]$m.Groups[2].Value) ([int]$m.Groups[1].Value) ''
  }
  $names = '(jan|ene|feb|fev|mar|apr|abr|avr|may|mai|jun|juin|jul|juil|aug|aou|ago|sep|set|oct|out|nov|dec|dez|dic)[a-z]{0,8}'
  $number = @{ jan = 1; ene = 1; feb = 2; fev = 2; mar = 3; apr = 4; abr = 4; avr = 4; may = 5; mai = 5; jun = 6; juin = 6; jul = 7; juil = 7
               aug = 8; aou = 8; ago = 8; sep = 9; set = 9; oct = 10; out = 10; nov = 11; dec = 12; dez = 12; dic = 12 }
  foreach ($m in [regex]::Matches($plain, "(?i)\b(\d{1,2})(?:er|st|nd|rd|th)?\s+(?:de\s+)?$names\.?,?\s+(?:de\s+)?(20\d{2})\b")) {
    & $add $m.Index ($m.Index + $m.Length) ([int]$m.Groups[3].Value) $number[$m.Groups[2].Value.ToLowerInvariant()] ([int]$m.Groups[1].Value) ''
  }
  foreach ($m in [regex]::Matches($plain, "(?i)\b$names\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(20\d{2})\b")) {
    & $add $m.Index ($m.Index + $m.Length) ([int]$m.Groups[3].Value) $number[$m.Groups[1].Value.ToLowerInvariant()] ([int]$m.Groups[2].Value) ''
  }
  return $found
}

# One report, one country (30 Dec 2026). A report two countries can claim used to be written
# for each, and the second copy was thrown away as a repeat when the edition was put
# together. The first in the alphabet always won: that night Ethiopia took four of Sudan's
# best five and Sudan ended with one story. It now goes to the one country its headline
# names, or else to the country with the fewest reports, before anything is written.
# Returns what was moved, for the log.
function Split-SharedReports($ByCountry) {
  $moved = New-Object System.Collections.Generic.List[object]
  $codes = @($ByCountry.get_Keys() | ForEach-Object { [string]$_ } | Sort-Object)
  $names = @{}
  foreach ($code in $codes) { $names[$code] = (ConvertTo-NewsText ([string]$ByCountry[$code].country)).Trim() }
  $claims = @{}
  foreach ($code in $codes) {
    foreach ($item in @($ByCountry[$code].items)) {
      $id = [string]$item.itemId
      if (-not $id) { continue }
      if (-not $claims.ContainsKey($id)) { $claims[$id] = [pscustomobject]@{ title = [string]$item.title; codes = (New-Object System.Collections.Generic.List[string]) } }
      if (-not $claims[$id].codes.Contains($code)) { $claims[$id].codes.Add($code) }
    }
  }
  foreach ($id in @($claims.get_Keys() | Sort-Object)) {
    $claim = $claims[$id]
    if ($claim.codes.Count -lt 2) { continue }
    $title = ' ' + (ConvertTo-NewsText $claim.title).Trim() + ' '
    $named = @($claim.codes.ToArray() | Where-Object {
      $mine = $names[$_]
      $plain = $title
      # "South Sudan" does not name Sudan, nor "Guinea Bissau" Guinea.
      foreach ($other in @($names.get_Values())) { if ($other -ne $mine -and " $other ".Contains(" $mine ")) { $plain = $plain.Replace(" $other ", ' ') } }
      $mine -and $plain.Contains(" $mine ")
    })
    $keeper = if ($named.Count -eq 1) { $named[0] } else {
      @($claim.codes.ToArray() | Sort-Object -Property @{ Expression = { @($ByCountry[$_].items).Count } }, @{ Expression = { $_ } })[0]
    }
    foreach ($code in $claim.codes.ToArray()) {
      if ($code -eq $keeper) { continue }
      $ByCountry[$code].items = @(@($ByCountry[$code].items) | Where-Object { [string]$_.itemId -ne $id })
      $moved.Add([pscustomobject]@{ keeper = $keeper; from = $code; title = $claim.title })
    }
  }
  return $moved.ToArray()
}

# How many different stories a column holds: two headlines that share two telling words
# beyond the country's name count once, because the ranking drops one of them later
# (Sudan, 30 Dec 2026: written to three, printed one). A lone extra story costs a tenth of
# a cent; a country with one story looks closed.
function Get-DistinctStoryCount($Stories, [string]$Country) {
  $seen = New-Object System.Collections.Generic.List[object]
  foreach ($story in $Stories) {
    if ($null -eq $story) { continue }
    $headline = if ($story -is [Collections.IDictionary]) { [string]$story['headline'] } else { [string]$story.headline }
    $words = Get-NewsSignature $headline @($Country)
    $again = $false
    foreach ($earlier in $seen) { if ((Get-NewsSimilarity $words $earlier).Shared -ge 2) { $again = $true; break } }
    if (-not $again) { $seen.Add($words) }
  }
  return $seen.Count
}

# May a report the meter scored low, from one outlet, still be written when the country has
# $Have stories? Up to $Floor always; one more when a whole article stands behind it. In the
# week to 29 Dec 2026 the rule turned away Benin's audit of 750 solar installations, Gabon's
# own chicken going on sale and the Bahani-Shezani road (300 to 650 words each) in countries
# that ended the day with three stories. The standards editor reads what comes of it.
function Test-WeakReportRoom($Item, [int]$Have, [int]$Floor = 3, [int]$FullWords = 250) {
  if (([string]$Item.confidence) -ne 'low' -or @($Item.alsoSources | Where-Object { $_ }).Count) { return $true }
  if ($Have -lt $Floor) { return $true }
  return ($Have -eq $Floor -and [int]$Item.evidenceWords -ge $FullWords)
}

# When a feed says a story was published, in UTC, or $null. "28-12-2026 19:00" (Les Depeches
# de Brazzaville, 29 Dec 2026) is day first, as African papers write it; read the American way
# it is no date at all, or for twelve days a month the wrong one. A date only in words
# ("Saturday, February 8, 2025 - 15:26", Politico SL) gives its day: without this the desk
# took an unreadable date for today's.
function ConvertFrom-FeedDate([string]$When) {
  $text = ([string]$When).Trim()
  if (-not $text) { return $null }
  $m = [regex]::Match($text, '^(?:\p{L}+,?\s+)?(\d{1,2})[./-](\d{1,2})[./-](20\d{2})(?:\D{1,4}(\d{1,2}):(\d{2}))?')
  if ($m.Success) {
    $day = [int]$m.Groups[1].Value; $month = [int]$m.Groups[2].Value
    if ($month -gt 12 -and $day -le 12) { $day, $month = $month, $day }
    $hour = 0; $minute = 0
    if ($m.Groups[4].Success) { $hour = [int]$m.Groups[4].Value; $minute = [int]$m.Groups[5].Value }
    try { return (New-Object DateTime ([int]$m.Groups[3].Value), $month, $day, $hour, $minute, 0, ([DateTimeKind]::Utc)) } catch { return $null }
  }
  try { return ([datetime]::Parse($text, [Globalization.CultureInfo]::InvariantCulture)).ToUniversalTime() } catch { }
  $worded = @(Get-NewsPageDate $text)
  if ($worded.Count) { return $worded[0].when }
  return $null
}

# Whether a paper stays switched on after a visit: its new state, and the day it first failed.
# The desk reads only papers marked ok, and until 29 Dec 2026 one failed visit on a Sunday
# switched a paper off until some later Sunday. From 22 Sep to 29 Dec that happened 68 times
# to papers in 37 countries that then came back by themselves, 1,076 paper-days in all: The
# Citizen and Daily News Tanzania in the same week, The Namibian, Radio Dabanga, Lesotho
# Times. A paper now goes off when it fails on two different days, and the nightly look
# (check-sources.ps1 -Recheck) supplies the second. A lapsed domain goes off at once.
# $Was: its state. $FailedOn: 'yyyy-MM-dd' or ''. $Got: ok, or how the visit failed.
function Get-SourceVerdict([string]$Was, [string]$FailedOn, [string]$Got, [string]$Today) {
  if ($Got -eq 'ok') { return [pscustomobject]@{ state = 'ok'; failedOn = '' } }
  if ($Got -eq 'hijacked' -or ($Was -and $Was -ne 'ok')) { return [pscustomobject]@{ state = $Got; failedOn = '' } }
  if ($FailedOn -and $FailedOn -lt $Today) { return [pscustomobject]@{ state = $Got; failedOn = '' } }
  return [pscustomobject]@{ state = 'ok'; failedOn = $Today }
}

# What is wrong with a feed that answers and holds items, or ''. The weekly check called Les
# Depeches de Brazzaville OK for months: its feed listed the paper's PDF editions, one every two
# days, and not one story, while the site printed fifteen a day. $Rows: title and when (UTC).
function Get-FeedFault($Rows, [datetime]$Now, [int]$QuietDays = 7) {
  $all = @($Rows | Where-Object { $_ })
  if ($all.Count -ge 4) {
    $shapes = @($all | ForEach-Object { ([string]$_.title).ToLowerInvariant() -replace '\d+', '#' } | Where-Object { $_.Trim() } | Group-Object | Sort-Object Count -Descending)
    if ($shapes.Count -and $shapes[0].Name -match '#' -and $shapes[0].Count -ge 0.8 * $all.Count) { return 'lists issues, not stories: ' + [string]$all[0].title }
  }
  $dated = @($all | Where-Object { $_.when } | ForEach-Object { $_.when } | Sort-Object -Descending)
  if (-not $dated.Count) { return '' }
  $age = ($Now - $dated[0]).TotalDays
  if ($age -gt $QuietDays) { return ('newest story is {0:0} days old' -f $age) }
  return ''
}

# The stories on a paper's own page of headlines, for papers with neither a feed nor a news
# sitemap (27 Dec 2026: Seychelles Nation, the country's daily, was never read, and Seychelles
# had gone nine days without a story). Only for an outlet whose address in data/sources.json
# ends in "#list", put there after a person has compared the result with the page.
# A story needs a headline that links to the paper itself and a date the page prints beside it,
# or in the address; one without a date is left out, never given today's.
function Get-NewsPageItems([string]$Html, [string]$BaseUrl) {
  $out = New-Object System.Collections.Generic.List[object]
  if (-not $Html) { return $out }
  $page = [regex]::Replace($Html, '(?is)<!--.*?-->|<(script|style|noscript|svg)\b.*?</\1\s*>', ' ')
  # "25 Dec" with nothing else in its box (La Gazette des Comores) is that day the last time it
  # came round. A day and month inside a sentence ("ce jeudi 24 decembre") is not a date line.
  $page = [regex]::Replace($page, '(?<=>\s*)(\d{1,2})\s+(\p{L}{3,9})(\.?)(?=\s*<)', {
    param($x)
    $today = (Get-Date).ToUniversalTime()
    foreach ($year in $today.Year, ($today.Year - 1)) {
      $d = @(Get-NewsPageDate "$($x.Groups[1].Value) $($x.Groups[2].Value) $year")
      if ($d.Count -and $d[0].when -le $today.AddHours(14)) { return "$($x.Groups[1].Value) $($x.Groups[2].Value) $year" }
    }
    return $x.Value
  })
  $base = [Uri]$BaseUrl
  $asked = [regex]::Match($page, '(?is)<base\b[^>]*\bhref\s*=\s*["'']\s*(https?://[^"''\s]+)')
  if ($asked.Success) { $base = [Uri]$asked.Groups[1].Value }
  $site = ([Uri]$BaseUrl).Host -replace '^www\.', ''
  $plain = {
    param([string]$H)
    $t = [regex]::Replace($H, '(?is)<time\b[^>]*\bdatetime\s*=\s*["'']([^"'']+)["''][^>]*>', ' $1 ')
    $t = [regex]::Replace($t, '(?s)<[^>]+>', ' ')
    return ([regex]::Replace([Net.WebUtility]::HtmlDecode($t), '\s+', ' ')).Trim()
  }
  # The same, with every tag turned into as many spaces: how far a date stands from a headline
  # is measured in the page's code, where a neighbour's date is far off even when it looks near.
  $spread = {
    param([string]$H)
    $t = [regex]::Replace($H, '(?is)<time\b[^>]*\bdatetime\s*=\s*["'']([^"'']+)["''][^>]*>', { param($x) (' ' + $x.Groups[1].Value).PadRight($x.Length) })
    $t = [regex]::Replace($t, '(?s)<[^>]*>', { param($x) ' ' * $x.Length })
    return [Net.WebUtility]::HtmlDecode($t)
  }
  $links = New-Object System.Collections.Generic.List[object]
  $seen = @{}
  foreach ($m in [regex]::Matches($page, '(?is)<a\b[^>]*?\bhref\s*=\s*["'']([^"''#]+)[^"'']*["''][^>]*>(.*?)</a\s*>')) {
    $u = $null
    if (-not [Uri]::TryCreate($base, [Net.WebUtility]::HtmlDecode($m.Groups[1].Value.Trim()), [ref]$u)) { continue }
    if ($u.Scheme -notmatch '^https?$' -or ($u.Host -replace '^www\.', '') -ne $site) { continue }
    if ($u.AbsolutePath -match '(?i)^/?$|/(?:tag|tags|category|categorie|categories|author|auteur|page|search|video|videos)/') { continue }
    # A card can be one big link: its heading is then the headline.
    $inner = $m.Groups[2].Value
    $h = [regex]::Match($inner, '(?is)<h[1-6]\b[^>]*>(.*?)</h[1-6]\s*>')
    if ($h.Success) { $title = & $plain $h.Groups[1].Value }
    else {
      # A section's name or a date on a line of its own inside the link is not the headline.
      $title = ''
      foreach ($part in [regex]::Split($inner, '(?i)</?(?:div|p|br|li|ul|figure|figcaption|picture)\b[^>]*>')) {
        $part = & $plain $part
        if ($part.Length -gt $title.Length) { $title = $part }
      }
    }
    # "20:25 - National Television condemns ..." (Sahara Press Service): the hour is not part of
    # the headline, but it says how old the story is when the page only gives the day.
    $clock = [regex]::Match($title, '^([01]?\d|2[0-3])[:hH]([0-5]\d)\s*[-\u2013\u2014|]\s*(?=\S)')
    if ($clock.Success) { $title = $title.Substring($clock.Length) }
    if ($title.Length -lt 25 -or $title.Length -gt 220 -or @($title -split ' ').Count -lt 4) { continue }
    if ($seen.ContainsKey($u.AbsoluteUri)) {
      # The same story again, with its headline in full this time.
      $first = $seen[$u.AbsoluteUri]
      if ($first.title -match '(?:\.\.\.|\u2026)$' -and $title -notmatch '(?:\.\.\.|\u2026)$') { $first.title = $title }
      # "News Four arrested in Nairobi" in the ticker, "Four arrested in Nairobi" in the list.
      elseif ($first.title.EndsWith(" $title")) { $first.title = $title }
      $first.again.Add([pscustomobject]@{ url = $u; at = $m.Index; end = $m.Index + $m.Length; inner = $inner })
      continue
    }
    $minutes = 0; if ($clock.Success) { $minutes = 60 * [int]$clock.Groups[1].Value + [int]$clock.Groups[2].Value }
    $one = [pscustomobject]@{ url = $u; title = $title; at = $m.Index; end = $m.Index + $m.Length; inner = $inner; minutes = $minutes; again = (New-Object System.Collections.Generic.List[object]) }
    $seen[$u.AbsoluteUri] = $one
    $links.Add($one)
    if ($links.Count -ge 120) { break }
  }
  # Beside a headline means after it on most pages and before it on some. Whichever the page
  # does more closely is used for the whole page, so a date never slips to its neighbour.
  # A story can stand in several places: in a "today" ticker or the lead, with no day, and in
  # the list below with one. Hiiraan Online's four newest stories and half of LANA's were left
  # out until 29 Dec 2026, because only the first place was looked at.
  $places = @($links | ForEach-Object { $_; $_.again.ToArray() } | Sort-Object at)
  $after = @{}; $before = @{}; $farAfter = 0.0; $farBefore = 0.0
  for ($i = 0; $i -lt $places.Count; $i++) {
    $l = $places[$i]
    $n = $i + 1; while ($n -lt $places.Count -and $places[$n].url -eq $l.url) { $n++ }
    $stop = $page.Length; if ($n -lt $places.Count) { $stop = $places[$n].at }
    $text = & $spread ($l.inner + ' ' + $page.Substring($l.end, [Math]::Min(1500, [Math]::Max(0, $stop - $l.end))))
    $d = @(Get-NewsPageDate $text | Sort-Object at)
    $key = $l.url.AbsoluteUri
    if ($d.Count -and -not $after.ContainsKey($key)) { $after[$key] = $d[0].when; $farAfter += $d[0].at }
    $n = $i - 1; while ($n -ge 0 -and $places[$n].url -eq $l.url) { $n-- }
    $start = 0; if ($n -ge 0) { $start = $places[$n].end }
    $from = [Math]::Max($start, $l.at - 1500)
    $text = & $spread ($page.Substring($from, [Math]::Max(0, $l.at - $from)) -replace '^[^<]*>', '')
    $d = @(Get-NewsPageDate $text | Sort-Object at)
    if ($d.Count -and -not $before.ContainsKey($key)) { $before[$key] = $d[-1].when; $farBefore += $text.Length - $d[-1].end }
  }
  $dates = $after
  if ($before.Count -ge 3 -and ($after.Count -lt 3 -or $farBefore / $before.Count -lt $farAfter / $after.Count)) { $dates = $before }
  $latest = (Get-Date).ToUniversalTime().AddHours(14)
  foreach ($l in $links) {
    $when = $null
    if ($l.url.AbsolutePath -match '/(20\d{2})/(\d{1,2})/(\d{1,2})/') { $d = @(Get-NewsPageDate "$($Matches[1])-$($Matches[2])-$($Matches[3])"); if ($d.Count) { $when = $d[0].when } }
    if (-not $when) { $when = $dates[$l.url.AbsoluteUri] }
    if ($when -and $l.minutes -and $when.TimeOfDay.Ticks -eq 0) { $when = $when.AddMinutes($l.minutes) }
    if (-not $when -or $when -gt $latest) { continue }
    $out.Add([pscustomobject]@{ title = $l.title; link = $l.url.AbsoluteUri; pubDate = $when.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture) })
  }
  # One or two dated links are a page's odds and ends, not its list of news.
  if ($out.Count -lt 3) { $out.Clear() }
  return $out
}
