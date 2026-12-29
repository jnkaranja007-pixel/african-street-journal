# The Wall Street Journal standard for The African Street Journal.
#
# The owner asked on 18 Nov 2026 for the paper to read like the Wall Street Journal: a
# serious paper about money, markets, business, policy and who governs. Crime, crashes
# and killings run only when they clear that paper's bar, and never as spectacle.
#
# This file holds the checks, so every stage judges a story the same way:
# - Test-WsjBar: the publication gate. The writer drops a story that fails it, and the
#   next candidate takes the slot (scripts/write-briefs.ps1). The feed stage applies the
#   same bar before a model is paid to write (Test-NewsBelowWsjBar, news-ranking.ps1).
# - Get-WsjStandardsIssues: tabloid words, graphic detail, a death toll at the head of
#   a headline, a story that dwells on casualties. Each one sends the draft back for one
#   rewrite (Get-DraftStyleIssues in the writer).
# - Get-WsjEditionMix: the shape of a whole edition (topics, harm stories, standards
#   hits) for the run metrics, the weekly editor review and its targets.
#
# Dot-source news-ranking.ps1 first: this uses its text helpers and word lists
# (ConvertTo-NewsText, ConvertTo-CanonicalNewsText, Test-NewsPhrase, Get-NewsMatchCount,
# Get-NewsMassToll, NEWS_URGENT, NEWS_ROUTINE_HARM, NEWS_HARM_EXEMPT).
# ASCII only: quote characters are built from code points (see news-ranking.ps1).

# Loaded words. They report the writer's feeling, not a fact, and the Wall Street
# Journal does not print them in its own voice. A quotation may carry them.
$script:WSJ_SENSATIONAL = @('horror','horrific','horrifying','horrendous','gruesome','grisly','brutal','brutally','brutality',
                            'slaughter','slaughtered','carnage','bloodbath','bloody','bloodshed','savage','savagely','macabre',
                            'chilling','shocking','tragic','tragically','tragedy','rampage','frenzy','mayhem','heinous','barbaric',
                            'monstrous','nightmare','terrifying','heartbreaking','heart wrenching','unspeakable','sickening',
                            'devastating','gory','bloodthirsty')
# Graphic detail: what was done to a body. The fact of a death is enough.
$script:WSJ_GRAPHIC = @('hacked to death','beheaded','beheading','decapitated','mutilated','dismembered','disembowelled',
                        'disemboweled','charred','burnt beyond recognition','burned beyond recognition','pool of blood',
                        'blood soaked','bloodied','bullet riddled','riddled with bullets','body parts','severed head',
                        'burnt alive','burned alive','set ablaze alive','stabbed repeatedly','entrails','bodies littered',
                        'bodies strewn','corpses','decomposing','decomposed','maggots','gouged','butchered','macheted')
# Sentences about deaths. A story where most sentences count the dead is a casualty
# report, whatever its headline says.
$script:WSJ_DEATH_WORDS = @('killed','kill','kills','killing','dead','died','dies','death','deaths','bodies','slain',
                            'fatalities','casualties','murdered','shot dead')
# The African lens (the list lives in news-ranking.ps1, NEWS_CONFLICT_ACTORS). From Africa, an insurgency or a civil war is not crime news: in the
# Sahel, Sudan, eastern Congo, Somalia or northern Mozambique it decides who controls
# territory, who governs, and where millions live and trade. Harm by these actors is
# conflict, judged like a war (and still written without spectacle). Bandits, robbers
# and a single killer are not on this list: that is crime.
$script:WSJ_CONFLICT_ACTORS = $script:NEWS_CONFLICT_ACTORS   # defined in news-ranking.ps1
# A toll at least this big makes a casualty story a candidate for the paper.
$script:WSJ_MASS_TOLL = 25
# Targets for an edition, checked by Get-WsjEditionMix.
$script:WSJ_TARGETS = [ordered]@{
  maxRoutineHarmShare = 0.03   # routine crime and casualty stories, after the gate
  maxSecurityShare    = 0.12   # Security topic
  minEconomyShare     = 0.30   # Business, Agriculture and Tech together
  maxStandardsShare   = 0.05   # stories still carrying a standards problem
}

function Remove-WsjQuotedSpans([string]$Text) {
  if (-not $Text) { return '' }
  $open = [string][char]0x201C; $close = [string][char]0x201D
  $gOpen = [string][char]0x00AB; $gClose = [string][char]0x00BB
  $t = [regex]::Replace($Text, '"[^"]{0,400}"', ' ')
  $t = [regex]::Replace($t, [regex]::Escape($open) + '[^' + [regex]::Escape($close) + ']{0,400}' + [regex]::Escape($close), ' ')
  $t = [regex]::Replace($t, [regex]::Escape($gOpen) + '[^' + [regex]::Escape($gClose) + ']{0,400}' + [regex]::Escape($gClose), ' ')
  return $t
}

# Every phrase from the list found in the text outside quotation marks.
function Get-WsjPhraseHits([string]$Text, [string[]]$Phrases) {
  $plain = ConvertTo-NewsText (Remove-WsjQuotedSpans $Text)
  $hits = New-Object System.Collections.Generic.List[string]
  if (-not $plain) { return @() }
  foreach ($p in @($Phrases)) { if ((Test-NewsPhrase $plain $p) -and -not $hits.Contains($p)) { $hits.Add($p) } }
  return $hits.ToArray()
}

function Get-WsjStoryParts($Brief) {
  $paragraphs = @($Brief.paragraphs | ForEach-Object { [string]$_ } | Where-Object { $_.Trim() })
  return [pscustomobject]@{
    Headline   = [string]$Brief.headline
    Dek        = [string]$Brief.dek
    Paragraphs = $paragraphs
    Why        = [string]$Brief.why
    Lead       = ([string]$Brief.headline + ' ' + [string]$Brief.dek)
    All        = ((@([string]$Brief.headline, [string]$Brief.dek) + $paragraphs + @([string]$Brief.why)) -join "`n")
  }
}

# What kind of story this is about, judged from its headline and dek (a business story
# that mentions a death in its third paragraph is still a business story):
#   none              - no killing, crash or crime at its centre
#   conflict          - harm in a war, coup, epidemic or disaster
#   consequence       - harm with a policy or economic consequence (an attack that shuts
#                       a mine, a road-safety target, an inquiry)
#   routine-harm      - a crime, crash or killing and nothing more
# A harm word must be in the headline, or twice in the dek: "the late founder, who died
# in 2023" under a church succession headline is background (17 Nov 2026 edition).
function Get-WsjHarmClass([string]$Headline, [string]$Dek = '') {
  $canon = ConvertTo-CanonicalNewsText ($Headline + ' ' + $Dek)
  # Plain text: the canonical form reads "terrorism" as "attack".
  $inHeadline = Get-NewsMatchCount (ConvertTo-NewsText $Headline) $script:NEWS_ROUTINE_HARM 1
  $inDek = Get-NewsMatchCount (ConvertTo-NewsText $Dek) $script:NEWS_ROUTINE_HARM 2
  if (-not $inHeadline -and $inDek -lt 2) { return 'none' }
  if (Get-NewsMatchCount $canon $script:NEWS_URGENT 1) { return 'conflict' }
  if (Get-NewsMatchCount (ConvertTo-NewsText ($Headline + ' ' + $Dek)) $script:WSJ_CONFLICT_ACTORS 1) { return 'conflict' }
  # Plain text, not canonical: the canonical form turns "investigation" into "investment".
  if (Get-NewsMatchCount (ConvertTo-NewsText ($Headline + " " + $Dek)) $script:NEWS_HARM_EXEMPT 1) { return 'consequence' }
  return 'routine-harm'
}

function Get-WsjReach($Brief) {
  $r = 0
  if ($null -ne $Brief.reach -and [int]::TryParse([string]$Brief.reach, [ref]$r) -and $r -ge 1 -and $r -le 5) { return $r }
  return 0
}

# The publication gate. Pass = the story may run.
# A routine crime, crash or killing story runs only when the desk judged it national
# news (reach 4 or 5) AND its toll is at least WSJ_MASS_TOLL, or its reach is 5: a
# massacre that shakes a country, not a truck crash or a murder remand.
function Test-WsjBar($Brief) {
  $parts = Get-WsjStoryParts $Brief
  $class = Get-WsjHarmClass $parts.Headline $parts.Dek
  $reach = Get-WsjReach $Brief
  $toll = Get-NewsMassToll ($parts.Lead + ' ' + (@($parts.Paragraphs | Select-Object -First 1) -join ' '))
  $pass = $true
  $why = ''
  # Conflict runs when the desk judged it national news (reach 3 or more); a skirmish
  # it scored 1 or 2 is a casualty report like any other. Reach 0 = not recorded.
  # A hundred or more dead is national news here too, as it is below: on 27 Dec 2026
  # "Heavy rains kill at least 115 in Kinshasa" was dropped as a minor conflict report.
  if ($class -eq 'conflict' -and $reach -ge 1 -and $reach -le 2 -and $toll -lt 100) {
    $pass = $false
    $why = "conflict report the desk judged minor (reach $reach)"
  }
  # An obituary of a public figure ("dies at 71") is not a casualty report.
  if ($class -eq 'routine-harm' -and (Test-NewsObituary $parts.Headline)) { $class = 'obituary' }
  if ($class -eq 'routine-harm') {
    # Reach 0: a story from before the desk scored reach (archive before 17 Nov 2026).
    # Then the toll alone decides: 48 civilians killed near Menaka is national news.
    # A hundred or more dead or abducted is national news at any reach (Shakahola, 191).
    $major = ($reach -ge 5) -or ($reach -ge 4 -and $toll -ge $script:WSJ_MASS_TOLL) -or ($reach -eq 0 -and $toll -ge $script:WSJ_MASS_TOLL) -or
             ($toll -ge 100)
    if (-not $major) {
      $pass = $false
      $why = "routine crime or casualty story below the Wall Street Journal bar (reach $reach, toll $toll)"
    }
  }
  return [pscustomobject]@{ Pass = $pass; Class = $class; Reach = $reach; Toll = $toll; Reason = $why }
}

# Talk going round online that nobody has confirmed, from one outlet: not a story. On
# 28 Dec 2026 the paper ran "Uganda MP's mansion claims remain unverified": photographs of
# a house, an "online debate" over whether a named MP owns it, one source, and its own
# second sentence saying nobody had checked. The owner: "stories like these should not be
# published, we want credible sources." All of these must hold, so that reporting stays:
#   - one outlet, and the desk itself judged the reach local (1 or 2; 0 = not recorded)
#   - the story says the talk is online, and says it is unconfirmed
#   - one of the two is in the headline or dek: it is what the story is about
#   - it is not a security story, nor one with a war, coup, epidemic or disaster in the
#     headline ("could not be verified" is honest reporting there), and nobody with the
#     power to act is acting in it (a court, the police, a ministry, a denial)
# Over the 6,107 stories of 29 Nov to 28 Dec 2026 it holds for that one story and no other.
$script:WSJ_ONLINE_TALK = '\b(?:online (?:debates?|claims?|speculation|criticism|backlash|rumou?rs?)|social media (?:users?|posts?|claims?|debates?|speculation|reactions?|rumou?rs?)|circulat\w* (?:online|on social|on whatsapp|on facebook|on tiktok|with the)|(?:went|gone|goes|going) viral|viral (?:videos?|clips?|photos?|posts?|claims?|images?|messages?)|netizens|whatsapp messages?|tiktok)\b'
$script:WSJ_UNPROVEN = '\b(?:unverified|unconfirmed|unproven|unsubstantiated|rumou?rs?|speculation|(?:not|never|nor) (?:yet )?(?:been |be )?(?:independently |officially |immediately )?(?:verified|confirmed|established|authenticated)|could not (?:independently )?(?:verify|confirm))\b'
$script:WSJ_ACTS = '\b(?:court|judge|magistrate|prosecutors?|police|probes?|investigat\w*|inquiry|charged|charges|arrest\w*|detain\w*|ministry|minister|government|regulator|commission|parliament (?:votes|approves|summons)|den(?:y|ies|ied)|rejects?|rejected|refutes?|dismisses)\b'
function Test-WsjOnlineRumour($Brief, [int]$Outlets) {
  if ($Outlets -gt 1 -or (Get-WsjReach $Brief) -gt 2 -or [string]$Brief.topic -eq 'Security') { return $false }
  $parts = Get-WsjStoryParts $Brief
  $rx = [Text.RegularExpressions.RegexOptions]::IgnoreCase
  $talk = [regex]::IsMatch($parts.All, $script:WSJ_ONLINE_TALK, $rx)
  if (-not $talk -or -not [regex]::IsMatch($parts.All, $script:WSJ_UNPROVEN, $rx)) { return $false }
  if (-not [regex]::IsMatch($parts.Lead, $script:WSJ_ONLINE_TALK, $rx) -and -not [regex]::IsMatch($parts.Lead, $script:WSJ_UNPROVEN, $rx)) { return $false }
  if ([regex]::IsMatch($parts.Lead, $script:WSJ_ACTS, $rx)) { return $false }
  return ((Get-WsjHarmClass $parts.Headline $parts.Dek) -ne 'conflict')
}

# News the paper can do without, told from its headline: '' for everything else.
#   betting - a betting firm's or a lottery's own promotion
#   opinion - another paper's column, essay or commentary
#   award   - a prize a company, a trade body or a magazine hands to a company or a leader
#   gift    - gifts or supplies handed to a school, a hospital or a market
#   advert  - a shop's, a bank's or a phone company's own promotion
#   wishes  - greetings and congratulations sent for a holiday or a national day
# The owner, 28 Dec 2026: "like the Wall Street Journal, they only report major news". That
# day's paper had "Customs commander gives over 1,000 Christmas gifts" and "Magazine names
# president political leader of 2026", which the editor had passed as acceptable. Such a
# story is held, not dropped: it runs when its country would otherwise have fewer than four
# (Select-EditorHeld in editor-desk.ps1). Over the 6,106 stories of 28 Nov to 28 Dec 2026 it
# holds 73, two or three a day. A court award, a contract, a player's prize, a state honour,
# food aid and anything of national reach given away stay as they are.
$script:WSJ_BETTING = '\b(?:1xbet|betika|betpawa|melbet|sportybet|bet9ja|premier ?bet|betway|betwinner|sportpesa|odibets|mozzart(?:bet)?|linebet|22bet)\b'
$script:WSJ_BETTING_ACT = '\b(?:honou?rs?|honou?red|donat\w*|gives?|rewards?|awards?|celebrat\w*|winners?|jackpot|sponsors?|presents?|hands?)\b'
$script:WSJ_LOTTERY_WIN = '\b(?:lottery|lotto|jackpot)\b.*\b(?:pays?|wins?|winners?|prize)\b'
$script:WSJ_OPINION = '\b(?:essay|commentary|op-ed|columnists?|opinion (?:piece|writer|column))\b|\b(?:writer|author|commentator|column)s? (?:urges?|argues?|says?|warns?|questions?|challenges?|recounts?|calls?|links?|faults?|accuses?|defends?)\b'
$script:WSJ_OPINION_NEWS = '\b(?:arrest\w*|kill\w*|detain\w*|jail\w*|charged|sued|sues|court|dies|died|missing|ban|bans|banned|contest|competition)\b'
$script:WSJ_AWARD_TITLE = '\b(?:bank|company|brand|ceo|employer|insurer|dealer|leader|personality|person|man|woman|businessman|businesswoman|entrepreneur|airline|hotel|minister|governor|president) of (?:the (?:year|decade)|20\d\d)\b'
$script:WSJ_AWARD_WON = '\b(?:wins?|won|bags?|scoops?|receives?|named|earns?|takes?|collects?)\b.{0,80}\b(?:awards?|honou?rs|prizes?)\b'
$script:WSJ_AWARD_FIRM = '\b(?:banks?|credit unions?|bancassurance|insur\w+|telecoms?|motors|dealer|brands?|superbrands?|hr awards|nperf|financial reporting|travel awards|safari destination|fintech|digital finance|econet|infratel|orange|mtn|airtel|vodacom|totalenergies|safaricom|company)\b'
$script:WSJ_AWARD_SPORT = '\b(?:league|player|goal|coach|football\w*|women''s|cup)\b'
$script:WSJ_AWARD_NEWS = '\b(?:court|tribunal|arbitrat\w*|damages|contracts?|tender|costs|pipeline|loans?|grants?|licen[cs]e)\b'
$script:WSJ_GIFT = '\b(?:gives?|gave|donat(?:es|ed|e)|hands? out|handed out|brings?|brought|distributes?|presents?|receives?|begins)\b.{0,90}\b(?:gifts?|gift visits|hampers?|toys|food baskets?|foodstuffs?|(?:hot )?meals|toiletries|groceries|supplies|bread|blankets|rice|clothes|uniforms|computers?)\b'
# "GETESA rewards loyal customers with holiday appliance and tableware draw" and "Red Cross
# sends Christmas greetings to presidential family" ran on 29 Dec 2026.
$script:WSJ_ADVERT = '\bloyal (?:customers|clients|subscribers|shoppers)\b|\b(?:festive|holiday|christmas|new year|easter|black friday|anniversary|cash ?back) (?:promotions?|promos?|discounts?|deals?|draws?|raffles?|giveaways?)\b|\b(?:prize|promotional|cash) draws?\b|\bgiveaways?\b|\b(?:rewards?|raffle) .{0,30}\b(?:customers|cardholders|shoppers|subscribers)\b'
$script:WSJ_ADVERT_NEWS = '\b(?:courts?|police|fraud\w*|scams?|fake|fin(?:es|ed)|ban|bans|banned|regulators?|watchdog|warns?|tribunal|tax|prices?|inflation)\b'
$script:WSJ_WISHES = '\b(?:sends?|extends?|conveys?|exchanges?|receives?)\b.{0,50}\b(?:greetings|(?:good|best|warm) wishes|congratulations)\b|\bcongratulat\w*\b.{0,60}\b(?:anniversary|independence|national day|birthday|new year|christmas)\b'
$script:WSJ_GIFT_NEWS = '\b(?:oil|gas|fuel|power|electricity|water|weapons|arms|military|flood\w*|drought|cyclone|displaced|refugees?|earthquake|famine|hunger|wfp|unicef|billion|tax|import\w*|export\w*|price\w*)\b'
# And an outlet on itself, 31 of 5,974 stories in December 2026: "Radio Dabanga marks 18 years of
# broadcasting to Sudan", "Watchdog Uganda ranks 100 living people by influence", Garowe
# Online's own review of 2026. $Outlet is the name the story was read under. What an outlet
# reports ("..., RFI Afrique reports") and what is done to one (a raid, a ban) are news, and a
# name that is also a people's or a common word ("The South African", "The Citizen") cannot
# be told from it.
$script:WSJ_OUTLET_COMMON = '^(?:south african|namibian|zimbabwean|zambian|nigerian|citizen|herald|standard|star|nation|post|monitor|guardian|punch|voice|brief|point|sun|times|independent|observer|mirror|patriot|reporter|chronicle|economist|east african)$'
$script:WSJ_OUTLET_NEWS = '\b(?:reports?|reported|says|arrest\w*|kill\w*|detain\w*|jail\w*|charged|sued|sues|court|raid\w*|shut\w*|clos(?:e|es|ed|ure)|suspend\w*|ban|bans|banned|block\w*|attack\w*|journalists?|licen[cs]e)\b'
$script:WSJ_OUTLET_VIEW = '\b(?:argu(?:es?|ed|ing)|asks|asked|reviews?|commentary|essay|opinion|names|named|ranks|ranked|grad(?:es|ed)|gave|debate|imagin\w+)\b'
function Test-WsjOutletOnItself($Brief, [string]$Outlet) {
  $name = (($Outlet -replace '\s*\(.*$', '') -replace '^(?:The|Le|La|Les|El|O)\s+', '').Trim()
  if ($name.Length -lt 4 -or $name -match $script:WSJ_OUTLET_COMMON) { return $false }
  $rx = [Text.RegularExpressions.RegexOptions]::IgnoreCase
  $mark = '(?<![\p{L}\p{N}])' + [regex]::Escape($name) + '(?![\p{L}\p{N}])'
  $h = [string]$Brief.headline
  if ([regex]::IsMatch($h, $mark, $rx)) { return (-not [regex]::IsMatch($h, $script:WSJ_OUTLET_NEWS, $rx)) }
  $first = [string](@($Brief.paragraphs)[0])
  $m = [regex]::Match($first, '^\W*(?:The\s+)?' + $mark + '(.{0,90})', $rx)
  return ($m.Success -and [regex]::IsMatch($m.Groups[1].Value, $script:WSJ_OUTLET_VIEW, $rx) -and -not [regex]::IsMatch($h, $script:WSJ_OUTLET_NEWS, $rx))
}
function Get-WsjSoftKind($Brief, [string]$Outlet = '') {
  $h = [string]$Brief.headline
  if (-not $h) { return '' }
  $rx = [Text.RegularExpressions.RegexOptions]::IgnoreCase
  $has = { param($Pattern) [regex]::IsMatch($h, $Pattern, $rx) }
  if ((& $has $script:WSJ_BETTING) -and (& $has $script:WSJ_BETTING_ACT)) { return 'betting' }
  if (& $has $script:WSJ_LOTTERY_WIN) { return 'betting' }
  if ((& $has $script:WSJ_OPINION) -and -not (& $has $script:WSJ_OPINION_NEWS)) { return 'opinion' }
  if (-not (& $has $script:WSJ_AWARD_NEWS)) {
    if (& $has $script:WSJ_AWARD_TITLE) { return 'award' }
    if ((& $has $script:WSJ_AWARD_WON) -and (& $has $script:WSJ_AWARD_FIRM) -and -not (& $has $script:WSJ_AWARD_SPORT)) { return 'award' }
  }
  if ((& $has $script:WSJ_ADVERT) -and -not (& $has $script:WSJ_ADVERT_NEWS)) { return 'advert' }
  if ((Get-WsjReach $Brief) -le 2 -and (& $has $script:WSJ_WISHES)) { return 'wishes' }
  if ((Get-WsjReach $Brief) -le 2 -and (& $has $script:WSJ_GIFT) -and -not (& $has $script:WSJ_GIFT_NEWS)) { return 'gift' }
  if ($Outlet -and (Test-WsjOutletOnItself $Brief $Outlet)) { return 'outlet' }
  return ''
}

# The front page's order with at most $Max stories of war, attack, epidemic or disaster
# among its first $Top: the rest of them move down, in their own order, to just below. The
# owner, 28 Dec 2026: "I want to be like the Wall Street Journal, they only report major
# news; I do not want to have too many negative things." Nothing leaves the paper: each
# stays in its country's column and on the Wire. In the 30 days before, the first six held
# 0.4 such stories a day and never more than two (27 and 28 Dec), so this moves something
# about one day in ten. $Order: story numbers, most important first. $Harm: the numbers of
# the stories that count. Take it as @(...).
#
# What counts is wider than the publication bar's "conflict", which looks for casualties: on
# 29 Dec 2026 "Nipepe attack kills 32" and "Sudan says Rapid Support Forces seized Qallabat
# as fighting spreads" stood side by side, because nobody dies in the second headline.
$script:WSJ_FRONT_WAR = '(?<!-)\b(?:fighting|warfare|shell(?:ing|ed)|air ?strikes?|drone (?:strikes?|attacks?)|offensive|rebels?|insurgen\w+|jihadis\w*|militants?|clash(?:es)?|rapid support forces|rsf|al-?shabaab|boko haram|iswap|jnim|m23|gunmen|attack(?:s|ers|ed)?|repel(?:s|led)|killed|kills?|dead|deaths|massacre|bomb\w*|ambush\w*|abduct\w*|kidnap\w*|epidemic|outbreak|cholera|ebola)\b'
function Test-WsjFrontHarm([string]$Headline, [string]$Dek = '') {
  if ((Get-WsjHarmClass $Headline $Dek) -eq 'conflict') { return $true }
  return [regex]::IsMatch($Headline, $script:WSJ_FRONT_WAR, [Text.RegularExpressions.RegexOptions]::IgnoreCase)
}
function Limit-FrontHarm($Order, $Harm, [int]$Top = 6, [int]$Max = 1) {
  $first = New-Object System.Collections.Generic.List[int]
  $below = New-Object System.Collections.Generic.List[int]
  $held = New-Object System.Collections.Generic.List[int]
  $seen = 0
  foreach ($n in $Order) {
    if ($first.Count -ge $Top) { $below.Add([int]$n); continue }
    if (@($Harm) -contains $n) {
      $seen++
      if ($seen -gt $Max) { $held.Add([int]$n); continue }
    }
    $first.Add([int]$n)
  }
  foreach ($n in $held) { $first.Add($n) }
  foreach ($n in $below) { $first.Add($n) }
  return $first.ToArray()
}

# Would the Wall Street Journal ever have published this story? The audit of the
# archive (scripts/audit-wsj-archive.ps1) removes what fails. Beyond the bar: a tabloid
# or gossip subject, or graphic detail in the headline or dek. Loaded words in the body
# alone are a copy problem, not a reason to withdraw a story.
function Test-WsjArchiveKeep($Story) {
  $bar = Test-WsjBar $Story
  if (-not $bar.Pass) { return [pscustomobject]@{ Keep = $false; Reason = $bar.Reason; Class = $bar.Class } }
  $lead = [string]$Story.headline + ' ' + [string]$Story.dek
  # Tabloid and gossip words in the headline only ("artifacts dating from 50 BC" in a dek
  # is not a dating story), and never for a story about government or regulation
  # (a lottery plan reviewed by two ministries, policing betting sites).
  $head = ConvertTo-CanonicalNewsText ([string]$Story.headline)
  $policy = (Get-NewsMatchCount (ConvertTo-NewsText $lead) ($script:NEWS_HARM_EXEMPT + @('government','ministry','ministries','regulator','regulation','revenue','police','conservation','tourism')) 1)
  if (-not $policy -and ((Get-NewsMatchCount $head $script:NEWS_TABLOID 1) -or (Get-NewsMatchCount $head $script:NEWS_JUNK 1))) {
    return [pscustomobject]@{ Keep = $false; Reason = 'tabloid or gossip subject'; Class = $bar.Class }
  }
  # A graphic word in the dek counts only on a harm story: "mutilated sheep" is how a
  # wildlife story says a predator is back.
  $graphicIn = if ($bar.Class -eq 'none') { [string]$Story.headline } else { $lead }
  $graphic = @(Get-WsjPhraseHits $graphicIn $script:WSJ_GRAPHIC)
  if ($graphic.Count) {
    return [pscustomobject]@{ Keep = $false; Reason = ('graphic headline or dek: ' + ($graphic -join ', ')); Class = $bar.Class }
  }
  return [pscustomobject]@{ Keep = $true; Reason = ''; Class = $bar.Class }
}

# A headline that opens with a death toll: "17 killed in two mass shootings", "At least
# 40 dead after ...", "Crash leaves 31 dead". Allowed for a war, coup, epidemic or
# disaster (the story text says so); otherwise the headline leads with the consequence.
function Test-WsjTollHeadline([string]$Headline, [string]$StoryText) {
  $h = ConvertTo-NewsText $Headline
  if (-not $h) { return $false }
  $num = '(?:\d{1,3}(?: \d{3})+|\d+|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|dozens|scores|hundreds|thousands)'
  $death = '(?:killed|dead|die|died|dies|deaths|slain|massacred|drowned|drown|perish|perished|bodies)'
  $lead = '^(?:at least |more than |over |nearly |about |some |up to )?' + $num + ' (?:[a-z]+ ){0,3}?' + $death + '\b'
  $tail = '\b(?:kills|leaves|left|claims)\s+(?:at least |more than |over |nearly |about |some )?' + $num + '\b(?: [a-z]+){0,2} ?(?:dead|people|lives|killed)?'
  if (-not ([regex]::IsMatch($h, $lead) -or [regex]::IsMatch($h, $tail))) { return $false }
  return -not (Get-NewsMatchCount (ConvertTo-CanonicalNewsText $StoryText) $script:NEWS_URGENT 1)
}

# A story most of whose sentences count the dead.
function Test-WsjDwellsOnDeaths([string[]]$Paragraphs) {
  $sentences = @(($Paragraphs -join ' ') -split '(?<=[.!?])\s+' | Where-Object { $_.Trim() })
  if ($sentences.Count -lt 4) { return $false }
  $deathSentences = @($sentences | Where-Object { (Get-WsjPhraseHits $_ $script:WSJ_DEATH_WORDS).Count }).Count
  return ($deathSentences -ge 4 -and $deathSentences * 2 -ge $sentences.Count)
}

# A headline states the news; it never asks a question. On 24 Dec 2026 DR Congo led with
# "Kenya's neighbouring aid groups? No: Congo's South Kivu clinics emptied as fighting
# spreads", the only question mark in 7,184 headlines. A quoted question is the speaker's.
function Test-WsjQuestionHeadline([string]$Headline) {
  return [bool]((Remove-WsjQuotedSpans $Headline).Contains('?'))
}

function Get-WsjStandardsIssues($Brief) {
  $parts = Get-WsjStoryParts $Brief
  $sensational = @(Get-WsjPhraseHits $parts.All $script:WSJ_SENSATIONAL)
  $graphic = @(Get-WsjPhraseHits $parts.All $script:WSJ_GRAPHIC)
  $toll = Test-WsjTollHeadline $parts.Headline $parts.All
  $dwells = Test-WsjDwellsOnDeaths $parts.Paragraphs
  $question = Test-WsjQuestionHeadline $parts.Headline
  $issues = New-Object System.Collections.Generic.List[string]
  if ($sensational.Count) { $issues.Add('sensational words: ' + (($sensational | ForEach-Object { '"' + $_ + '"' }) -join ', ')) }
  if ($graphic.Count) { $issues.Add('graphic detail: ' + (($graphic | ForEach-Object { '"' + $_ + '"' }) -join ', ')) }
  if ($toll) { $issues.Add('headline leads with a death toll') }
  if ($dwells) { $issues.Add('dwells on casualties') }
  if ($question) { $issues.Add('headline asks a question') }
  return [pscustomobject]@{ Issues = $issues.ToArray(); Sensational = $sensational; Graphic = $graphic; TollHeadline = [bool]$toll; DwellsOnDeaths = [bool]$dwells; QuestionHeadline = $question }
}

# The rewrite instructions for the problems above, one line each.
function Get-WsjRepairLines($Standards) {
  $lines = New-Object System.Collections.Generic.List[string]
  if (@($Standards.Sensational).Count) {
    $lines.Add('- It uses loaded words the paper never prints in its own voice: ' + ((@($Standards.Sensational) | ForEach-Object { '"' + $_ + '"' }) -join ', ') + '. The paper writes like the Wall Street Journal: state what happened and let the facts carry the weight. Delete each word or replace it with the fact behind it (a number, a name, an action).')
  }
  if (@($Standards.Graphic).Count) {
    $lines.Add('- It describes injuries or bodies: ' + ((@($Standards.Graphic) | ForEach-Object { '"' + $_ + '"' }) -join ', ') + '. Say plainly that people were killed or died, attributed, and nothing about how a body looked or what was done to it.')
  }
  if ($Standards.TollHeadline) {
    $lines.Add('- The headline opens with a death toll. Lead with who acted and what changes because of the event (an inquiry, a closure, a policy, a cost), as the packet reports it. Give the toll once, in the dek or the first paragraph.')
  }
  if ($Standards.QuestionHeadline) {
    $lines.Add('- The headline asks a question. State the news instead: actor, active verb, concrete result, with no question mark and no answer to yourself.')
  }
  if ($Standards.DwellsOnDeaths) {
    $lines.Add('- Most sentences count the dead. Give the toll once, attributed, and spend the rest of the story on what the packet says happens next: who responds, what it costs, what changes for the country.')
  }
  return $lines.ToArray()
}

# The shape of an edition. ByCountry: a dictionary or object of country code -> stories.
function Get-WsjEditionMix($ByCountry) {
  $stories = New-Object System.Collections.Generic.List[object]
  $pairs = if ($ByCountry -is [System.Collections.IDictionary]) { @($ByCountry.Keys | ForEach-Object { ,@($_, $ByCountry[$_]) }) }
           else { @($ByCountry.PSObject.Properties | ForEach-Object { ,@($_.Name, $_.Value) }) }
  foreach ($p in $pairs) { foreach ($s in @($p[1])) { if ($s -and $s.headline) { $stories.Add([pscustomobject]@{ code = [string]$p[0]; story = $s }) } } }
  $n = $stories.Count
  $topics = [ordered]@{}
  $classes = [ordered]@{ 'none' = 0; 'conflict' = 0; 'consequence' = 0; 'obituary' = 0; 'routine-harm' = 0 }
  $belowBar = New-Object System.Collections.Generic.List[string]
  $standards = New-Object System.Collections.Generic.List[string]
  foreach ($e in $stories) {
    $s = $e.story
    $t = if ($s.topic) { [string]$s.topic } else { 'News' }
    $topics[$t] = 1 + [int]$topics[$t]
    $bar = Test-WsjBar $s
    $classes[$bar.Class] = 1 + [int]$classes[$bar.Class]
    if (-not $bar.Pass) { $belowBar.Add("$($e.code): $([string]$s.headline)") }
    $st = Get-WsjStandardsIssues $s
    if ($st.Issues.Count) { $standards.Add("$($e.code): $([string]$s.headline) ($(@($st.Issues) -join '; '))") }
  }
  $share = { param($k) if ($n) { [Math]::Round([double]$k / $n, 3) } else { 0.0 } }
  $economy = [int]$topics['Business'] + [int]$topics['Agriculture'] + [int]$topics['Tech']
  $mix = [ordered]@{
    stories          = $n
    topics           = $topics
    harm             = $classes
    economyShare     = (& $share $economy)
    securityShare    = (& $share ([int]$topics['Security']))
    routineHarmShare = (& $share $classes['routine-harm'])
    belowBar         = $belowBar.ToArray()
    standardsShare   = (& $share $standards.Count)
    standardsHits    = $standards.ToArray()
  }
  $missed = New-Object System.Collections.Generic.List[string]
  if ($n) {
    if ($mix.routineHarmShare -gt $script:WSJ_TARGETS.maxRoutineHarmShare) { $missed.Add(('routine crime and casualty stories {0:P0} (target at most {1:P0})' -f $mix.routineHarmShare, $script:WSJ_TARGETS.maxRoutineHarmShare)) }
    if ($mix.securityShare -gt $script:WSJ_TARGETS.maxSecurityShare) { $missed.Add(('Security stories {0:P0} (target at most {1:P0})' -f $mix.securityShare, $script:WSJ_TARGETS.maxSecurityShare)) }
    if ($mix.economyShare -lt $script:WSJ_TARGETS.minEconomyShare) { $missed.Add(('Business, Agriculture and Tech {0:P0} (target at least {1:P0})' -f $mix.economyShare, $script:WSJ_TARGETS.minEconomyShare)) }
    if ($mix.standardsShare -gt $script:WSJ_TARGETS.maxStandardsShare) { $missed.Add(('stories with a standards problem {0:P0} (target at most {1:P0})' -f $mix.standardsShare, $script:WSJ_TARGETS.maxStandardsShare)) }
  }
  $mix['targetsMissed'] = $missed.ToArray()
  return $mix
}

# Whose dead a figure counts (26 Dec 2026). Chad's army said it had killed more than 200
# Boko Haram fighters and lost about 56 soldiers; our story said "more than 200 people
# were killed" in the attack. The figure was in the source, so the figure check passed.
# Returns the figures a draft gives as people killed that the source only ever gives as
# fighters killed. Sources are read in English, French, Portuguese and Spanish.
$script:TOLL_FIGHTERS = 'fighters?|militants?|insurgents?|terrorists?|jihadists?|attackers?|assailants?|gunmen|bandits?|rebels?|extremists?|islamists?|' +
  'terroristes?|d?jihadistes?|assaillants?|combattants?|insurges?|rebelles?|neutralis\w*|neutrali[sz]ed|elements? (?:de|du) (?:boko|groupe|l.?eiao?|jnim|gsim)|' +
  'terroristas?|combatentes?|insurgentes?|jihadistas?|yihadistas?|milicianos?|combatientes?|rebeldes?|atacantes?'
$script:TOLL_VICTIMS = 'people|persons?|civilians?|villagers?|soldiers?|troops|servicemen|personnel|officers?|policem[ae]n|residents?|worshippers?|farmers?|students?|children|women|passengers?|miners?|' +
  'personnes|civils?|villageois|soldats?|militaires?|policiers?|gendarmes?|agents?|habitants?|enfants|femmes|fideles|eleves|passagers|' +
  'pessoas|civis|soldados?|militares?|policias?|aldeoes|criancas|mulheres|personas|civiles|aldeanos|ninos|mujeres'
function Get-MiscountedToll([string]$StoryText, [string]$EvidenceText) {
  $wrong = New-Object System.Collections.Generic.List[string]
  if (-not $StoryText -or -not $EvidenceText) { return @() }
  $flat = [regex]::Replace($EvidenceText.Normalize([Text.NormalizationForm]::FormD), '\p{Mn}', '').ToLowerInvariant()
  # A full stop between digits is a thousands mark, not the end of a sentence.
  $sourceLines = @([regex]::Split($flat, '(?<!\d)[.!?]+|[.!?]+(?!\d)|[\r\n;]+') | Where-Object { $_ -match '\d' })
  $word = "[\p{L}'\u2019-]+"
  foreach ($sentence in [regex]::Split($StoryText, '(?<=[.!?])\s+|[\r\n]+')) {
    if ([regex]::IsMatch($sentence, "\b(?:$script:TOLL_FIGHTERS)\b", 'IgnoreCase')) { continue }
    $counted = New-Object System.Collections.Generic.List[string]
    foreach ($m in [regex]::Matches($sentence, "(?<![\d.,])(\d{1,3}(?:,\d{3})+|\d{2,6})(?![\d%])\s+(?:$word\s+){0,5}?(?:killed|dead|died|deaths?|fatalities)\b", 'IgnoreCase')) { $counted.Add($m.Groups[1].Value) }
    foreach ($m in [regex]::Matches($sentence, "\b(?:killed|killing|kills|kill|dead|deaths?|toll)\s+(?:$word\s+){0,5}?(\d{1,3}(?:,\d{3})+|\d{2,6})(?![\d%])", 'IgnoreCase')) { $counted.Add($m.Groups[1].Value) }
    foreach ($figure in $counted) {
      if ($wrong.Contains($figure)) { continue }
      $digits = $figure -replace ',', ''
      $shape = if ($digits.Length -gt 3) { $digits.Substring(0, $digits.Length - 3) + '[ .,\u00A0\u202F]?' + $digits.Substring($digits.Length - 3) } else { $digits }
      $asFighters = 0; $asVictims = 0
      foreach ($line in $sourceLines) {
        foreach ($at in [regex]::Matches($line, "(?<![\d.,])$shape(?!\d)")) {
          # What is counted stands right after the figure: "200 combattants tues",
          # "23 soldiers killed by militants".
          $after = $line.Substring($at.Index + $at.Length, [Math]::Min(60, $line.Length - $at.Index - $at.Length))
          $f = [regex]::Match($after, "\b(?:$script:TOLL_FIGHTERS)\b")
          $v = [regex]::Match($after, "\b(?:$script:TOLL_VICTIMS)\b")
          if ($v.Success -and (-not $f.Success -or $v.Index -lt $f.Index)) { $asVictims++ }
          elseif ($f.Success) { $asFighters++ }
        }
      }
      if ($asFighters -and -not $asVictims) { $wrong.Add($figure) }
    }
  }
  return $wrong.ToArray()
}
