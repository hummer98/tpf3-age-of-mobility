# Changelog

All notable changes to Age of Mobility Rework are recorded here. The format
follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the mod
uses [Semantic Versioning](https://semver.org/spec/v2.0.0.html): before 1.0.0,
a minor version may change the balance or what the mod keeps in a save.

The game log shows the running version as
`[AgeOfMobility] running vX.Y.Z (build <hash>)`; the build hash tells apart
copies of the same version taken between releases.

## [Unreleased]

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
