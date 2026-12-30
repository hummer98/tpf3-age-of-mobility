# Changelog

All notable changes to Age of Mobility Rework are recorded here. The format
follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the mod
uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html): before 1.0.0,
a minor version may change the balance or what the mod keeps in a save.

The game log shows the running version as
`[AgeOfMobility] running vX.Y.Z (build <hash>)`; the build hash tells apart
copies of the same version taken between releases.

## [Unreleased]

## [0.13.0] - 2026-12-31

### Added
- The AoM window's "Statistics" tab: the top speed in the company records
  now names the two stations the train was between when it reached it, as in
  "East Coast Line (Leeds → York)". A record set before this version shows
  no stations until a faster one takes its place.
- Some trains, it seems, are missed when they go.

### Changed
- The AoM window's "Statistics" tab writes amounts the same way in every
  language, as the game's screens do: the $ first, then K, M or B ($15.1M,
  in German $15,1M), instead of each language's own units (15,1 Mio. $,
  1,508 万). A loss is $-15.1M, and a gain has no + (its colour says it).
- The mod settings: the 25 longest tooltips are rewritten in short lines.
  The game does not wrap them, so their beginnings were cut off at the left
  edge of the screen. The finer rules are in the AoM window.
- The other settings' tooltips are broken into lines that fit the screen too,
  in every language; their words are the same.
- The AoM window also tells the rules for ships' running costs and fishing
  grounds ("Economy"), the strawberries' deadline ("Town growth"), and that
  boosted output counts toward the next attraction ("Pollution and
  industry").

### Fixed
- The industry window's explanations of pollution control and the output
  boost said when their cargo changes wrongly: a boost's cargo does change
  as its level goes up, and a cargo no industry on the map makes any more is
  replaced when the level is next raised.
- The AoM window's row on the lifespan of rail vehicles now says that it
  covers unpowered tram cars too.

## [0.12.1] - 2026-12-30

### Fixed
- Strawberries: from 1910 until the strawberry farm appears, the game could
  stop for half a second or more once a month, while a place for the farm
  was looked for near up to three towns at once. It now looks near one town
  a month and goes on to the next town the month after, so each stop is
  usually shorter. The month the farm appears can still bring a stop of
  about 0.7 seconds. Only when no town far enough away has a place for the
  farm does it still look near up to three towns at once.
- Strawberries: on some maps the farm could never appear, because the same
  three towns were tried every month. Every town far enough away now gets a
  turn. The farm may appear a few months later than before, or near a town
  farther away.

## [0.12.0] - 2026-12-27

### Added
- The AoM window's "Expected speed" tab: a table of the passengers' travel
  time, town by town. For those who came from other towns over the last 12
  months, it shows their average speed as a percentage of the expected
  speed (the lowest first) and splits the average trip into walking,
  waiting, riding and changing (5 minutes added per change), in minutes
  and as a bar.

### Changed
- The clean type of the road and rail maintenance buildings is now a larger
  facility: the building stands in the middle of a 75 m by 75 m site,
  surrounded by trees that suit the map's climate and reduce nearby
  pollution a little. It makes 80% less pollution and noise than the
  standard type for 2 times the upkeep (until now 70% less for 3 times).
  It takes the place of the earlier clean type in the build menu.
- Clean road and rail maintenance buildings already built stay as they are.
  The feature's two settings now apply to the new buildings only: those
  already built and the clean ship maintenance building stay at 0.3 times
  the pollution and noise and 3 times the upkeep. The clean depots are
  unchanged.
- A save continued from 0.11 keeps its settings, so the new buildings get
  0.3 times and 3 times there; choose x0.2 and x2 in the mod settings for
  the new values. Its travel times are recorded from the months played with
  0.12.0.

### Fixed
- Town XP by trip speed: a ride the game recorded in two parts no longer
  counts as a change of vehicles, which had added 5 minutes to the trip.

## [0.11.0] - 2026-12-26

### Added
- Extra editions: a newspaper's front page opens once for the company's
  first express, limited express and super express (while the express fares
  are on) and for its first train to reach 100, 200 and 300 km/h. It shows
  the train, the line, the speed and the day, with a story from railway or
  motoring history below. When several of the three express ratings, or
  several of the three speeds, are reached at once, only the highest of
  them gets an edition.
- The AoM window's "Statistics" tab: the company's records, the top speed a
  train has reached and the highest average running speed of a railway line
  (while the express fares are on), each with its train, line and year.
- The AoM window's "Era & region" tab: buttons that open the events and
  the extra editions of this game again.
- A Player's Guide in English and Japanese (docs/play_guide.md,
  docs/play_guide.ja.md), linked from the READMEs and the mod.io page.

### Fixed
- Texts on vehicle pollution (the AoM window, the settings, the mod
  description): steam is the dirtiest among land vehicles, not among all
  vehicles.
- The mod description says that each industry upgrade has a fitting cost
  and a monthly upkeep.
- The AoM window's English: the lines on perishable cargo name the cargo
  they are about, and the line on steady deliveries reads more clearly.
- The AoM window's "Town growth" tab: at the medium and large text
  sizes the Japanese heading "Lowest rating" of the town table stands in one
  line.

## [0.10.0] - 2026-12-25

### Added
- Cargo base charge (on by default): cargo fares get a base charge per
  item, 1,900 in 1900 money by default (about vanilla's fare for 0.5 km;
  a setting: 0.25, 0.5 or 1 km) times the price index, added once per
  item when it reaches its destination, the same for every cargo type.
  Short hauls earn more per item, so freight between nearby industries
  falls short of a boost's upkeep less often. Off: as in vanilla.
- The AoM window's "Statistics" tab (between "Economy" and "Era &
  region"): the last 12 months. A card on top sums up income, expenses
  and balance against the 12 months before, with AoM's own share of the
  expenses; bars compare the modes and the costs (loan interest and
  vanilla's own subsidies in rows of their own), and the lines making a
  loss stand beside the best ones, each with a button to its line
  window. A filter picks one mode. The AoM window is wider for it; the
  other tabs keep their width.
- Industries unlocked by the town pyramid (on by default): the towns
  ranked by level make a pyramid, and as it rises new cargo is unlocked
  one at a time, the least processed first and vehicles last; its
  industries then appear on the map, with a notice. Demands from level 5
  up take unlocked cargo only, also the slots of "Demands past level 11".
  The AoM window's "Town growth" tab shows what the next unlock needs as
  a picture at the top, with the cargo it may bring and the levels each
  town still lacks. Off: as in vanilla.
- Vehicle pollution and noise: the vehicle shop's detail table shows the
  value after the rating (e.g. "Good 34", at top speed and 30% power, a
  train's parts added), and the ratings and bars follow AoM's values.
- Output boost: tooltips on the trade volume field (its heading, bar,
  number and "N more" line: what the volume counts and that it builds up
  only to what the next level needs) and on the boost's "Down to level N"
  and "Remove" buttons (the trade volume spent is not given back). A raw
  industry's boost, pollution control and storage keep their texts.
- Texts in TF3's other eleven languages: German, Spanish, French, Italian,
  Dutch, Polish, Brazilian Portuguese, Russian, Korean, and Simplified and
  Traditional Chinese, so the mod speaks all 13 languages of the game. They
  are AI translations from the Japanese and cover the settings, the windows,
  the notifications, the events, every era introduction and the mod's
  description in the game's mod list. The titles of an introduction's
  sources stay in their own language.

### Changed
- AoM window, "Getting started" tab: rewritten around the three things
  that matter most: fast trips, dealing with pollution, and a strategy
  that changes with the era. It also says where to look when your money
  keeps falling.
- AoM window, "Expected speed", "Pollution and industry", "Town growth"
  and "Economy" tabs: fewer rules, starting with what matters most and
  saying more about what you can do.
- AoM window, "Era & region" tab: what differs by region is told in
  whole sentences, with how to choose the region, where to open earlier
  introductions, and a hint on what to check in each new decade.
- AoM window, "Town growth" tab: one table of towns, the lowest rating
  first, with trip speed, steadily delivered cargo and the experience
  they give. It replaces the tables on three tabs. Hover the lowest
  rating of a town, its bar or its icon, to see its value and, except
  for noise and pollution, what lowers it.
- AoM window, "Economy" tab: prices and wages are now a graph from 1900
  on, with this year marked. The vehicle ageing figures are no longer
  there.
- The first era introduction tells how fast prices and wages rise
  without naming the inflation setting's level.
- Vehicle ageing: the vehicle ages vanilla shows (the statistics'
  vehicle table and the line window) are those of the powered vehicle the
  Ageing section shows, so a train with a new locomotive no longer reads
  as old because of its wagons. With vehicle ageing off, as in vanilla.
- Crew cost: buses and trucks pay the fixed crew cost at x0.4 and trams
  at x0.7 (no setting). Trains, ships and planes pay it in full.
- Crew cost: it now weighs the same against your income at every
  calendar speed; it used to be four times as heavy at speed 4, a
  quarter at 0.25 and gone at 0. Nothing changes at speed 1.
- Price and wage indices: the bank's loan offers follow the price index
  (the 1900 amount x the index) in place of vanilla's own growth by year,
  so they follow the inflation level and keep rising past 2020, where
  vanilla's stop; at "Normal" they stay close to vanilla's until 2020.
  Interest rates, terms and the limit of four loans at once are
  unchanged, and loans already taken do not change. With the price index
  off, as in vanilla. A new offer is rounded to the million, and the
  offers are left alone when Inflation (USD) is installed.
- Price and wage indices: the bank's loan offers also grow with the
  company. When 50% of the last 12 months' fare and freight income
  exceeds what one offer of each of the four kinds adds up to, the offers
  are raised so that one of each would add up to about that.
  The number of loans, the ratio between the four kinds, terms and interest
  rates are unchanged. Offers already shown and loans already taken do
  not change; new amounts apply when offers are next made.
- Vehicle ageing: the running cost past the lifespan no longer stops at
  x2 after 10 years; it goes up without limit, by 3% of the base
  running cost for each year past the lifespan. Pollution grows to x2
  over 10 years (was x1.5) and noise to x1.25 over 5 years (was x1.5
  over 10), and both stay there. The vehicle window's Ageing section
  shows the running cost, pollution and noise surcharges separately.
- Vehicle ageing: the bar in the vehicle window's Ageing section now runs
  from purchase to the end of the lifespan ("28/35 years") and is shown
  from the start; once past the lifespan it is full and yellow and the age
  keeps counting ("66/35 years"). It used to appear only past the lifespan
  and fill up at pollution's maximum, 10 years later. The bar's tooltip
  now explains the running cost, pollution and noise surcharges past the
  lifespan and, for a train or tram set with unpowered vehicles, that
  their age does not count. The "66 years (lifespan 35 years)" line is gone, and so are,
  before the lifespan, the "N years left of its lifespan" line and, for
  rail vehicles, the "Rail vehicles last long" line.
- Output boost: production rises more at every level, +33%, +66%, +100%,
  +150%, +200%, +250% and +400% (was +25% to +150%, +300% at level 7), at
  raw industries too; pollution by level stays the same. Level 5 asks
  fuel 12% and tools and machines 6% each of the output (was 8%, 2%, 2%),
  so it no longer asks less cargo in all than level 4.
- Output boost, levels 3 to 6: a cargo of the level's list that the
  industry stocks itself (an oil refinery's fuel, a steel mill's coal) is
  still left out, and its share now goes to the cargo left, so the level
  asks as much in all as at any other industry (an oil refinery's level 5
  asks tools and machines 12% each of the output, a steel mill's level 4
  its building material 16%; its level 7 then keeps level 6's 12% of tools
  and machines, was 11.1%).
- Output boost, trade volume: everything an industry ships now counts,
  also what the boost, a vanilla booster or the worker bonus adds (it was
  capped at the production capacity, and divided by the boost's factor
  while the boost ran). The required trade volume is larger to make up
  for it: 0.5, 1.5, 2.5, 4, 6, 9 and 21 years of the capacity for levels 1
  to 7 (was 0.5, 1, 1.5, 2, 2.5, 3 and 6). An industry that ships all it
  makes takes about as long as before; with the worker bonus, sooner.
- Industry upgrades, a raw industry's boost: vanilla's worker bonus comes
  with 10 workers arrived, and the boost grows with each worker over 10 up
  to its full share at half the level's capacity (was nothing until half
  the capacity, then the full boost).
- Industry upgrades, a raw industry's boost: its pollution grows with the
  workers as the boost's production does, none at 10 arrivals and the
  level's full pollution at its full number of workers (was full from 10).
- Industry upgrades, a raw industry's boost: the workers row of the
  industry window's "Boosters" card is now one gauge, with the workers
  arrived, a bar marked at 10 (vanilla's bonus) and at the boost's full
  number, and the resulting productivity. Vanilla's row measures the
  workers against a single number.
- Strawberry farm: boosted pollution follows vanilla's farm as of game
  build 40459, lower than before (main building 15 and 20, was 20 and 30;
  fields 22.5 and 30, was 30 and 45).
- Strawberries: a town asks half as many as before, no longer as many as
  fish; a full delivery is worth less experience in step.
- Era introductions, Europe in the 1960s ("The Beeching Axe"): the text is
  rewritten sentence by sentence against its sources, the button now reads
  as the original does ("It was surgery, not mad chopping"), and the
  AI-generated picture gives way to a photograph of a closed station
  (Derek McKay, CC BY-SA 2.0, colour corrected).
- Price and wage indices: passenger wagons and multiple units (not light
  rail) now have part of their running cost, and the maintenance that
  follows it, rise with the wage index instead of the price index.
  Locomotives, cargo wagons and all other vehicles are unchanged, so
  freight trains cost the same as before.
- Price and wage indices: less work after loading and at a new year, the
  more so with many mods installed: the vehicles to reprice are looked up
  in one pass over the game's models, not two.
- Express fares: a line is now rated by its average running speed, the
  straight line between its stops over the time running between them, the
  stops not counted, so how long passengers take to board no longer moves
  the rating. The thresholds and the limited express's rate come from a
  table by decade (in the AoM window's "Expected speed" tab), the same for
  every cultural region, in place of the era's car speed times a factor
  with a floor; the setting "Threshold factor" is gone. The limited express
  asks 55 km/h in the 1900s up to 94 km/h from the 1980s, the express 44 up
  to 80 km/h (from the 1960s). A line on which no vehicle has run a full
  lap yet shows no estimate in its line window. The express's +15% and the
  super express (150 km/h from 1981, +100%) are unchanged.
- Express fares: the line window no longer shows the section on a kind of
  line the setting "Lines rated" leaves out (by default buses, trams,
  ships and planes); it used to say there that the line is not rated.
  Railway lines with light rail vehicles keep their note.
- Industry pollution control: fitted at level 1 and raised one level at a
  time, up to the highest level out by the current year, instead of only
  the era's newest level. Each level up costs only the difference from the
  level below, so reaching a level costs the same in total as before;
  lowering or removing costs nothing and refunds nothing. The industry
  window names a measure by its level, e.g. "Electrostatic precipitators
  (level 3)"; the year shows only on the line of the next level, while it
  is not out yet.
- Industry pollution control: levels 2, 4 and 6 ask 1.5 times as much of
  the cargo added last, and no cargo is asked less of at a higher level.
- Industry pollution control: the levels cut pollution and noise to 70,
  60, 40, 36, 18, 12 and 3% (were 80, 65, 50, 35, 25, 15 and 3%), and
  levels 1 and 2 come out in 1910 and 1930 (were 1900 and 1920).
- Industry attraction: with "Industries unlocked by the town pyramid" on,
  only the types unlocked so far (in the chain of a cargo the game starts
  with or of an unlocked one) can be attracted, in both the "Industry
  attraction" and the "Prospecting" tabs; the rest are greyed with the
  reason, also when one is on the map already. The reason says to grow
  the towns, and names the cargo whose unlock opens the type when only one
  can come first; it is the type's only reason until then.
- Fresh cargo bonus: the cap counts the items that earned the bonus over
  the last 12 months per town and cargo type, not over one month.
  Vanilla's demand is a year's items, so counting each month on its own
  let up to 12 times the demand earn. Late items do not use up the cap.
- The industry window: AoM's sections (the upgrades and closure) now come
  after the vanilla stocks, above the chart, so the tall sections no
  longer push the stocks to the bottom.
- Closing and attracting industries, the attraction: a click on a town
  opens a confirmation dialog in place of the second click; the cost is
  paid when applied for, and the industry is built on the edge of the
  town 30 to 45 days later (400 m or more from every town's buildings,
  at first nearer the town's than any other town's); if no spot takes
  it, the cost is refunded in full. One attraction at a time for the
  whole map, shown as a line in its town's window. For a town that
  cannot be attracted to, the dialog lists every reason.
- The next attraction: once the industry attracted last has shipped 4
  years of its capacity (the new setting, 2 to 5), or 5 years after it
  was built, in place of the flat 5-year cooldown; the setting
  "Attraction cooldown" is gone.
- The experience the bonuses add is called town experience everywhere
  (settings, AoM window, the town window's prosperity section, the mod's
  description, mod.io page); the setting "Passenger XP by trip speed" is
  now "Town XP by trip speed", and "Late-game XP by prosperity" is now
  "Late-game town XP by prosperity".
- Vehicle ageing: a train or tram set ages by its powered vehicles
  (locomotives and the powered cars of multiple units); unpowered coaches,
  wagons and trailers no longer count. The vehicle window's section shows
  the same age.
- AoM window, "Era & region" tab: the decade buttons open every decade's
  introduction from the 1900s to this one, also in a game begun later.
- Vehicle noise: electric trams and combustion buses now differ by model
  within an era, in vanilla's order of loud and quiet models (their noise
  score against the median of their kind at their year, x0.67 to x1.5;
  models newer than the medians reach at most x1); other mods' models by
  their own score, or by their vanilla noise when the score is left to the
  game. Trucks keep one value per drive and year. Combustion
  engines (road, tram and rail) get a little quieter from 1970, 1990 and
  2010. The overall noise is set again so that road vehicles average the
  same as vanilla. Pollution does not change.
- Vehicle noise: PCC-type trams are quieter, x0.75 (Pittsburgh PCC 1643,
  Toronto PCC A-7 and Tatra T4; in other mods, electric trams with PCC in
  their name or file name), announced by an event pop-up of its own in 1945.
- Industry upgrades, a raw industry's boost: beverages now count as food
  too, alongside fish, meat, vegetables and canned food, at canned food's
  amount, on maps whose climate has them.
- Motor Launch: its empty weight is 30 t (was 8 t), so the store's power
  per ton is in line with vanilla's fastest ships, no longer nearly three
  times theirs. Power, capacity and top speed are unchanged.
- Vehicle lifespans: unpowered tram cars (coaches, wagons and trailers) now
  take the rail lifespan setting (35 years by default) instead of vanilla's.
  Powered trams keep vanilla's.
- Era introductions: opened (or turned to another decade) from the AoM
  window's decade buttons, the popup no longer plays the fanfare. A new
  decade's own introduction and event windows still play it.
- Texts follow the vanilla numbers of build 40459: the settings and the
  mod description now say the vanilla greenify cuts
  pollution by 90% (was 80%); the town pollution rating no longer gives
  the area the total is divided by; the READMEs say a processing plant's
  pollution rises to about 50 times its idle level and takes about 5,000
  trees to offset (was 75 times and 7,500).
- Era introductions: the residents' pollution sensitivity line no longer
  ends with "It rises no further." in the decade it reaches the modern
  level. Europe's 2010s line now gives Dieselgate
  as the reason, the subject of that decade's introduction, and that
  introduction's text is revised.
- Wording: small corrections in the settings, the AoM window and the
  tooltips; the long tooltip on a line's speed is broken into lines, as it
  ran off the screen. The setting "Industry upgrades (pollution control,
  boost, storage)" is now "Upgrades (pollution control, boost, storage)".
- The mod.io page and the mod list's description are rewritten to be
  shorter, with the same text for each feature in both; the mod.io page now
  has a section on why the mod was made, before what changes. For the
  rules in detail, see the AoM window and the settings.
- The READMEs say the texts are in all 13 languages of the game, and name
  the industry unlocks, the crew cost, the cargo base charge, the larger
  loan offers and the noise by model; the PCC event's picture is in LICENSE
  and the list of picture credits.
- The About page's and the mod.io page's lines on Speed Limit Tool no longer
  say that slowing traffic down keeps towns quieter.
- Express fares: in the tooltip on a line's speed, "Not measured this month"
  now starts a line of its own, as the month's measurement does.
- Era introductions: small corrections to the wording and facts of many
  texts; the English texts of Europe no longer give amounts in yen, and
  Japanese names are written without macrons (Sogo, Tokaido).

### Removed
- AoM window: three tables that changed nothing you do: the cars by
  decade ("Expected speed"), the six town ratings ("Town growth") and
  the growth by inflation setting ("Economy"). This game's own growth
  stands under the graph.
- AoM window, "Era & region" tab: two rules that the table under them
  says again.
- Vehicle ageing's three settings (running cost and emissions maxima,
  years to the maximum); the values above are fixed.
- The note on which cultural region counts and how a change moves, from
  the mod.io page's pollution row.
- The growth tab's row and the prosperity setting's description's clause
  on cargo delivery experience.

### Fixed
- Price and wage indices: the upkeep of tracks, roads and signals now rises
  with the price index at every calendar speed. Once the speed had been
  changed, the rise was charged twice or not at all, also after going back
  to speed 1.
- Greyed buttons (industry upgrades' fit, level down and remove, closing an
  industry, the AoM window's page turning): their tooltip naming why they
  cannot be pressed now shows under the mouse (the game shows no tooltip
  over a disabled button). They keep their grey, and a press does nothing.
- Vehicle window, express fare section: the line's name is now the button
  that opens the line's window, as designed (it was plain text: the game's
  call to open a window is not a Lua function, and a check refused it).
- AoM notifications (era and region, strawberries, a failed or unpaid
  industry attraction, the restart notice): they play the
  notification sound again as they show up (build 40459 no longer plays a
  default sound for them).
- Closing an industry: its type is kept from spawning again for 0.5 to 1
  year, as after vanilla's own closure (build 40459); it can still be
  attracted meanwhile.
- Pollution factors: the vanilla emissions update (build 40459) no longer
  overwrites the saved emissions state with the mod's view, which erased
  the vanilla greenify records.
- Pollution factors: a save played on build 40459 before that fix no
  longer shows the mod's pollution control as vanilla greenify; the
  mod's records are removed from the emissions state on load.
- Town pollution rating: it keeps build 40459's formula (the town's area
  counted as at least 5 km², with no upper limit) in a new game and after
  a save is loaded again, also with "Pollution factors" off; the game had
  gone back to the old formula on load.
- Industry upgrades, a raw industry's boost: it no longer drops for a
  moment while food is in stock when the game runs slow or fast; once the
  food runs out, the boost stops about one food cycle later.
- Industry upgrades, the output boost: a higher level no longer asks less
  of a cargo than the level below (from level 3, where coal joins, the
  building material, planks or chemicals of levels 1-2 had shrunk to about
  a third).
- Industry upgrades, pollution control and the output boost's cargo
  (not a raw industry's food): at an industry smaller than the full size,
  the cargo a level to buy shows is now what the level takes once fitted
  (it showed the full size's amounts: at the one industry measured, of
  size 0.54, nearly twice as much).
- Era introductions: Japanese titles among the sources showed as boxed "?"
  in the languages whose font has no Japanese characters (English and the
  other European languages).
- Industry upgrades: pollution control cuts pollution and noise again, and
  the output boost's pollution follows its level again; from game build
  40461 on the game ignored both.
- AoM window, "Expected speed" tab: the current decade's value on the
  charts now stands above the plot, where no line runs through it.
- Vehicle window, the fresh cargo bar: its tooltip now shows with the mouse
  over the bar's text too.
- The AoM button at the top left has the size and margin of the buttons
  beside it; it was wider and sat closer to its neighbour.

## [0.9.2] - 2026-11-27

### Changed
- Industry upgrades, a raw industry's boost: the food it eats follows the
  workers the level wants, 3 meat a year for each one over vanilla's 10
  (15 at level 1 up to 195 at level 7; fish and vegetables twice, tinned
  food half), one unit at a time, each food on a rule of its own.
- Industry upgrades, storage: every stock of the industry grows by the
  level, also the stocks the other upgrades add (their cargo, a raw
  industry's food) and a raw industry's vanilla booster cargo (tools at a
  coal mine). The money stays as it was.
- AoM window, "Expected speed" tab: the rules are grouped under three
  headings (what is measured, the expected speed it is compared with, the
  bonus for the town), with the expected speed table under the second;
  "a ratio of 2" now reads "twice the expected speed". The express fares
  (their rules, hint and background) moved here from the economy tab, as
  a fourth heading, and "Getting started" has a line for them.
- Era introductions: the inflation line gives only the level and the
  yearly rates; what AoM does with the setting is in the AoM window.
- Wording: the trip speed reward is called a bonus throughout, and late
  perishable cargo is said to get no surcharge (as in vanilla, it still
  lowers the town's delivery rating).
- The public transport subsidy is now off and no longer offered in the
  settings or shown in the AoM window: its effect was hard to see for how
  much it asked the player to follow.
- AoM window, "Pollution and industry" tab: the hints say what each step
  brings; the depot and maintenance building hints are one, shown whatever
  those settings are.
- Japanese texts: windows are named as in the game ("産業ウィンドウ" and so
  on), and the parts the mod adds to them are "sections".
- Era introductions: the "changes to the game" lines give the values only
  (the express fare thresholds without how they are made, the industry
  upgrades led by their year, the bonus explanation of the 1900s gone).
- AoM window: rules reworded where they read wrongly (the fare beyond the
  minimum distance, the construction bill, vehicle ageing's years and
  maxima now as set, prosperity, the express fare's speed);
  "Getting started" has lines for prices and wages, vehicle ageing and
  industry pollution control.
- Raw industries' boost: the food is said to be one the map's climate has.
- The mod's description marks its sections with ● (the English font has
  no ■).

### Removed
- Explanations of changing the cultural region or the inflation setting in
  a running save (settings, AoM window, mod.io page): a mid-game change is
  not supported.
- The in-town line of the trip speed bonus's description and two hints on
  the pollution tab (vanilla's "boosted" label, the greenify icon).
- What happens to industries greenified before (settings, AoM window,
  mod.io page): a new game has none, as the greenify tool is gone.
- The public transport subsidy from the cultural regions' first
  introduction.

### Fixed
- AoM window in English: the "Show as a table" / "Hide the table" buttons
  and the mark of this decade in the expected speed tables showed an empty
  box, since the English font has no ▼ ▲ ▶. The buttons now show the
  game's own fold arrow, as the other folds in the window do, and the
  decade is marked "→", in every language.
- AoM window: at the large font, the expected speed table cut its
  "Expected between towns" heading short; the speed column is now wide
  enough for it.
- Industry upgrades: the output boost of a raw industry on a subarctic or
  dry map crashed the game (it asked for vegetables or fish, which those
  maps do not have). It now asks only for the foods the map has, and a
  level whose rebuild would need a cargo the map does not have is not
  offered and never sent.

## [0.9.1] - 2026-11-26

### Changed
- Expectations that rise with the era now time only trips between towns:
  residents arriving from another town are compared with the expected
  speed as before, while trips within one town no longer earn a speed
  bonus (stops are close together, so a faster vehicle saves hardly any
  time there). The in-town expected speed is gone from the era pop-ups and
  the AoM window.

### Fixed
- Vehicle pollution and noise with the Deluxe Upgrade Pack DLC: its handcar
  no longer gets a horse's dung pollution (it keeps the game's own values),
  and its Concorde counts as an early jet instead of a quiet high-bypass
  one: louder, and with the early jets' higher pollution too. Without the
  DLC nothing changes.
- Vehicle ageing: the extra noise and pollution of old vehicles no longer
  vanish when a vehicle passes a town with a landmark (or a mission changes
  its modifiers). The extra now goes into the game's own vehicle modifier
  table, next to the landmarks' effects; the two are added (a landmark's
  -20 % pollution and ageing's +25 % make +5 %).

## [0.9.0] - 2026-11-25

### Added
- First public release: a rework of transport, towns and pollution from
  1900 to the 2030s. Every feature below can be switched on or off in the
  mod settings (all on by default except the development settings).
- Expectations that rise with the era: residents arriving by public
  transport are timed door to door (walking, waiting and changes included)
  against an expected speed by cultural region and decade, in town and
  between towns, and towns served faster earn more passenger experience.
  In towns of level 12 and up, a steady supply of the demanded cargo types
  gives more experience too, and towns keep asking for new goods past
  level 11.
- Cultural regions (Europe, North America, Japan), picked from the map's
  town names or in the settings, with a pop-up introducing the transport
  history of each new decade (with its sources), era music in the style of
  each decade, and the AoM window: a getting-started page, the rules, the
  era introductions so far and an About page (version and build, where to
  send feedback, what to include in a problem report, recommended mods,
  thanks and credits). A short brass fanfare plays as the era introduction
  or event pop-up opens or turns to another decade or event (the music
  plays on under it).
- Rule hints: when you build your first rail depot, and your first ship
  depot, a small window sums up, in a few lines, a rule that differs from
  vanilla, each only while the feature it describes is on; the check in
  "Getting started" or "Don't show again" turns them off, and a mod
  setting decides whether a new game starts with them on.
- Pollution: a town's pollution is rated as in vanilla, by the total over
  its area, while residents' pollution sensitivity rises with the era and
  cultural region. Vehicles' pollution and noise follow their drive and
  year, with road exhaust rules tightening from the 1990s (the 1980s in
  North America and Japan); stations make
  less pollution and noise, as the vehicles carry the emissions.
- Clean depots and clean maintenance buildings, from 1970: road (bus and
  truck), tram, rail and water depots and road, rail and water maintenance
  buildings get a clean type as a build menu item of its own, its icon
  marked with a green leaf, with less pollution and noise for a higher
  upkeep; buildings already built stay as they are.
- Industry upgrades fitted per industry in the industry window: pollution
  control (seven levels, 1900 to 2030), an output boost (seven levels,
  unlocked by the industry's trade volume) and bigger storage (three
  levels). Pollution control and the boost work only while they consume
  their cargo; their rows stay off vanilla's Boosters card, and pollution
  control alone does not turn the production card green. At a raw industry
  the boost takes more workers instead (30 to 150 places, levels named
  from Workers' huts to a Live-work district) and works only while it
  consumes food (any one of fish, meat, vegetables and canned food) and
  the workers arriving by line in the last two years reach half its
  places, with no trade volume.
- Closing and attracting industries for money: raw industries from the
  perks' "Prospecting" tab, processing works from "Industry attraction",
  at once and for sure, with a cooldown; only the types the map has a
  demand or a use for can be attracted (the rest stay listed, greyed, with
  the reason). New industries prefer to appear where they make sense
  (processing works near towns, raw industries near their own kind).
- A setting for how fast industries extend on their own: the same as
  vanilla by default, slow, very slow or stopped.
- Economy over time: a price index and a wage index (their speed is the
  gameplay setting "Inflation"), a minimum-distance flat fare, express
  fares for fast lines (a limited express rate rising with the era, and
  from 1981 a super express for railway lines at 150 km/h or more,
  announced by an event pop-up of its own; light rail left out), public
  transport subsidies by cultural region and decade, vehicle ageing past
  the lifespan and realistic lifespans per kind of vehicle, and a bonus
  for fresh perishable cargo. The price index applies to fares and freight
  income, the cost and upkeep of buildings, tracks and roads, and
  vehicles' purchase prices, running costs and resale values; the price
  and running cost the shop shows are what a vehicle costs, and on top
  each vehicle pays a crew cost that follows the wage index and, past its
  lifespan, the ageing surcharge.
- A ship rework: cargo ships and tankers get the capacity of their era,
  and bigger ships stay longer in port; every ship's running costs follow
  its speed and size (bigger ships cost less per unit carried); some ships
  change what they carry (passengers only, cargo only, fish only, bulk
  cargo only), and the shop's descriptions of the container ships, the
  bulk carrier, the fishing boats and the slow general cargo ships say
  what changed. Most general cargo ships, which take almost anything, are
  slow in port, while ships built for one cargo, such as fishing boats,
  tankers and bulk carriers, are quicker; the fishing boats also carry
  more. Only small ships can use fishing grounds. A few ships stay on sale
  longer, so that no years are left without a tanker, or without a small
  or a large ship for general cargo. Two small passenger boats, the Small
  Ferry and the Motor Launch, are added. From 1966 a container yard can be
  added to a port (large ships only, no passengers; goods cargo such as
  books, clothes, tools and food loads 8 times as fast there, unloading
  too; bulk cargo more slowly), announced by an event pop-up of its own; the
  Tora Coaster Ship (now from 1966), Virgo Towboat and Yara Birkeland
  carry goods cargo only.
- Strawberries, a fresh cargo, and the strawberry farm: in 1910 the
  biggest town starts asking for them and a farm opens near another town
  some way off, announced by an event pop-up of its own. A save that holds
  them is not expected to load once the mod is removed (switching the
  feature off keeps them).
- An industry trade record (how well each industry's output is shipped,
  month by month; it records only), on by default, and two development
  settings, off by default: test tools and a processing time meter
  (changes nothing in the game).
- A note on the About page that the texts in languages other than Japanese
  are translated with AI, asking players to correct what reads oddly.
- The groundwork for TF3's other eleven languages: the mod tells all 13
  apart and reads each from its own translation file
  (`content/translations/<code>.lua`, see `docs/translating.md`), showing the
  English where a text has no translation yet (none are written so far).
- A note in the READMEs, the mod.io page and the mod description to start
  a new game with the mod: it is not designed to be added to a game
  already in progress.

### Removed
- Vanilla's industry greenify reward (and, while the pollution factors
  are on, its effect on industries already greenified), as the industry
  upgrades' pollution control takes its place.
- Vanilla's cleaning plant from the build menu, as it removes pollution
  whatever its source and so would get round each industry's pollution
  control (plants already built keep working).
- Vanilla's prospecting (a once-per-resource company reward that may or
  may not find anything) from the build menu and the rank rewards; raw
  industries are attracted from the "Prospecting" tab instead.
- Vanilla's fare correction by company rank, as the price index sets
  fares over time.
