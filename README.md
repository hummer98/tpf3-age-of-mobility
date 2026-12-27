**English** | [日本語](README.ja.md)

![Age of Mobility Rework: a steam train and a modern high-speed train side by side on parallel tracks](docs/header.jpg)

# Age of Mobility Rework

A large rework that makes speed matter again in Transport Fever 3

> **Status:** the game balance is still being tuned. If something feels off as you play, or does not work as it should, please tell us in a [GitHub issue](https://github.com/hummer98/tpf3-age-of-mobility/issues) or in the mod.io comments. What you tell us goes into the next version.

## Motivation

Getting there fast has long mattered in the history of transport, as when the tea clippers raced to be first to London with the new season's tea. I think it matters just as much in a transport game.

Transport Fever 3 runs on an engine that sets a very high bar for a transport game. Every resident travels from home to a destination, vehicles really run on the tracks and roads, and towns grow as a result. It looks beautiful, too. Just watching the lines I've built is a pleasure.

The game design built on top of that engine, however, didn't live up to my expectations. I took TF3 to be a game about growing towns while balancing pollution against growth. The more I played, though, the more it felt to me that the most efficient strategy was this:

> **Ignore industry, keep running old trains, and carry only passengers.**

Played this way, there is no reason to carry anything faster. I made this mod to make speed matter again.

### What bothered me

1. **Faster delivery is barely rewarded**
   - Deliveries are judged all-or-nothing: on time earns full marks, late earns zero. The deadline is fixed per cargo type, regardless of distance.
   - Neither fares nor town experience depend on how long the trip took.
   - Whether a route can make the deadline comes down to map luck, and within that range I found little reason to deliver even a little faster.
   - There is little incentive to improve speed or efficiency either. Vehicle running costs scale with speed × capacity, so a faster new model raises costs exactly as much as it raises earnings, and adds pollution on top. In my experience, keeping a cheap 50-year-old steam locomotive is the option that loses the least. Replacing vehicles felt to me like a penalty that only adds cost and pollution.

2. **Hauling cargo rarely pays off**
   - A factory starts working once its inputs arrive, and its pollution can rise to about 50 times its idle level. The more you haul, the dirtier the town gets.
   - The delivery rating depends only on the share of late deliveries, so hauling nothing earns a perfect score. Late deliveries of raw materials to a factory even count against the nearest town.
   - A town served only by passengers still grows at 80% of the speed it would reach with cargo. To me, hauling cargo looked like taking on the risk of stalling the town in exchange for a small bonus.

3. **Few ways to work on industries**
   - Most of a town's pollution comes from industry, yet there is almost nothing a player can do about an individual industry. Planting trees barely helps: offsetting a single processing plant takes about 5,000 of them.
   - Both output and pollution are left to the base game, and I never felt I was actually developing an industry.

4. **Little sense of changing eras**
   - Residents care about pollution exactly as much in 2000 as they did in 1900.
   - Vehicle pollution scales with engine power, so even today a steam locomotive counts as "cleaner" than an electric one.
   - Vehicles past their lifespan keep the same performance and costs. The shift in propulsion is, to me, the most dramatic revolution in transport history, and I found it a shame that the game doesn't let you feel it.

### Isn't lowering pollution sensitivity enough?

Lowering pollution sensitivity in the new-game settings does make towns grow more easily. But sensitivity is a single factor applied equally to every town, so the underlying structure, where not hauling is the better choice, stays the same. Set it to 0 and pollution disappears from the game entirely. So instead of the factor, I decided to try changing the formulas themselves.

### What this mod aims for

- **Make speed count.** The more you beat the speed the era expects, the more town experience your passengers bring, and fast railway lines earn express fares.
- **Rework where pollution comes from.** What pollutes and how much (vehicles, stations, industries) is redone. A town's pollution is still rated as in vanilla, by the total over its area.
- **Industries become something you grow and maintain.** You choose and invest in output and pollution control for each industry. The effects last only while you keep supplying it, and better measures become available as the eras advance.
- **Expectations rise with the times.** Sensitivity to pollution and expected travel speed both change by decade and cultural region (Europe, North America, Japan). Sticking with old vehicles becomes a handicap, and switching to new technology finally makes sense.
- **Trade-offs stay.** Pollution and expenses don't go away. Instead, each always comes paired with a way to reduce it through your own decisions.

This mod isn't meant to make the game easier. It's my own proposal: wouldn't the game be more fun if playing well were rewarded?

## Main features

- **Expected speed by era.** Residents arriving by public transport from another town are timed from home to destination and compared with the speed people of that era expect; towns served faster grow faster.
- **Pollution sources and sensitivity.** A town's pollution is rated as in vanilla, by the area's total, and residents grow more sensitive with era and cultural region. Vehicles' pollution and noise follow their drive and year, and electric trams and combustion buses also differ in noise by model.
- **Clean depots and maintenance buildings.** From 1970, depots (road, tram, rail, water) and maintenance buildings (road, rail, water) get a clean type with less pollution and noise and a higher upkeep, told apart in the build menu by a green leaf badge on its icon. The clean road and rail maintenance buildings stand in the middle of a 75 m by 75 m site, surrounded by trees that suit the map's climate.
- **Industries you grow.** Pollution control, output boost and storage are fitted per industry, each with a fitting cost and a monthly upkeep. Pollution control and the boost work only while you keep supplying them; at mines, farms and other raw industries the boost runs on workers brought by line and on food.
- **Industries unlocked as towns grow.** As the town pyramid (the towns ranked by level) rises, new cargo is unlocked one at a time, the least processed first, and its industries appear on the map.
- **Eras and cultural regions.** Europe, North America and Japan reach the same end at different times; each decade (1900s to 2030s) opens with an introduction to its transport history, and the music follows the era.
- **The AoM window and rule hints.** The AoM button at the top left opens a getting-started page, the rules, the era introductions so far, statistics of the last 12 months, passengers' travel times by town and the company's records; at your first rail depot, and your first ship depot, a short hint sums up a rule that differs from vanilla.
- **Extra editions.** A newspaper's front page opens at your company's milestones: its first express, limited express and super express, and its first train to reach 100, 200 and 300 km/h.
- **Economy over time.** Prices and wages rise with the years, and every vehicle pays a crew cost (less for buses, trucks and trams). Cargo fares get a base charge per item, short rides pay a flat fare, fast rail lines earn express fares, and old vehicles grow costly to run. The bank lends more to a company with a large income.
- **Ships and ports.** Cargo ships and tankers carry what the real ships of their era did: big ships cost less per unit carried but stay longer in port. Most general cargo ships, which take almost anything, are slow to load and unload; ships built for one cargo, such as fishing boats, tankers and bulk carriers, are quicker. Two small passenger boats join the fleet. From 1966 a container yard lets large ships load and unload goods cargo (books, clothes, tools, food and the like) faster.

Every feature can be switched on or off in the mod settings. The full list is in [docs/modio_description.md](docs/modio_description.md), and why each rule is as it is in [docs/design.md](docs/design.md).

The [Player's Guide](docs/play_guide.md) covers what happens when, from 1900 to 2030, and what to do about it.

## Installation

- **mod.io:** subscribe to [Age of Mobility Rework](https://mod.io/g/transportfever3/m/age-of-mobility-rework), here or in the game's mod browser.
- **By hand:** put this repository in your Transport Fever 3 local mods folder as `hummer_age_of_mobility_1` (the folder name is the mod id; on Steam the folder is `userdata/<your Steam ID>/3493540/local/mods/` under the Steam folder), then enable it in the game's mod list.
- Start a **new game** with this mod. Adding it to a game in progress is not recommended. It is not meant to be used together with other mods that greatly change the economy or industries. See the notes in [docs/modio_description.md](docs/modio_description.md) before removing it.
- **Recommended with:** Public Roads (mod.io 6460963), Speed Limit Tool (mod.io 6432974) and Industry Pollution Display (mod.io 6536959), which shows the pollution and noise of industries, depots and maintenance buildings as numbers. See [docs/modio_description.md](docs/modio_description.md) for why each.
- **Languages:** Texts are in all 13 languages of the game: the author writes in Japanese, and the other languages are AI translations from it.

## Reporting a problem

The mod writes lines starting with `[AgeOfMobility]` to the game log (`stdout.txt`). Please include those lines in an issue, with the decade, the cultural region and what you were doing when it happened.

## Development

- Tests: `luajit tests/run.lua` (LuaJIT; the game's API is mocked) and `python3 -m unittest discover -s tests` (packaging tools).
- `mod.json`, `strings.json` and a few build files are generated: `luajit tools/generate.lua` (`--check` tells whether they are up to date). Do not edit them by hand.
- One file per feature: see [CONTRIBUTING.md](CONTRIBUTING.md) for how to add or change a feature.

## Credits and licence

- Code and texts: MIT, see [LICENSE](LICENSE). Author: hummer.
- The era introduction and event pictures keep their own licences (public domain, CC0, CC BY, CC BY-SA); each is listed with its source in [docs/era_image_credits.md](docs/era_image_credits.md) and credited under the picture in the game.
- The header and welcome pictures (`docs/header.jpg`, `_metadata/0.png`, `content/features/aom_window/welcome_header.tga`) were made for this mod from AI-generated art (Google Gemini) and are under MIT, as are the AoM logo and the strawberry icon, which were drawn for it.
- Motor Launch: an original 3D model made for Age of Mobility. Its shape follows sales photos and published dimensions of a 1929 commuter launch; the photos were used only as reference and are not included.
- Some files are copies or edits of Transport Fever 3's own (Urban Games) assets and are **not** under MIT: `content/industries/strawberry_farm/strawberry_farm.con.lua` (vanilla's farm), `content/cargos/strawberries/strawberries_small.mdl` / `strawberries_big.mdl` (vanilla's vegetables), the strawberry farm pictures (`strawberry_farm@2x.tga` and `strawberry_farm_preview@2x.tga`, vanilla's farm pictures recoloured; `strawberry_farm_locked@2x.tga`, vanilla's as it is), `content/vehicle/ship/aom_ferry_small/aom_ferry_small.mdl` (vanilla's british_columbia ship), `content/stations/water/aom_container_yard.module.lua` (vanilla's medium pier module), `content/features/clean_maintenance/woodland_con.lua` (the values and tables of vanilla's road and rail maintenance buildings), `content/stations/water/aom_container_yard@2x.tga` (the container yard icon: the anchor of vanilla's `medium_pier@2x.tga`, made smaller, beside a container stack), the clean depot and clean maintenance building icons (`content/features/clean_depot/*_depot_clean@2x.tga` and `content/features/clean_maintenance/*_maint_station_clean@2x.tga`, vanilla's icons with a leaf badge added) and `content/features/industry_closure/attract_category@2x.tga` (vanilla's prospecting tab icon, with a plus in place of the eye). They belong to Urban Games and are included only so the mod works in the game.

### Special thanks

- **Urban Games**, the developer of Transport Fever 3: for the game and for opening so much of it to modding. This mod is not made or endorsed by Urban Games.
- **Industry Upgrades** by Stardorn (mod.io 6427516): the industry upgrades were inspired by it. The idea of fitting an output boost and extra storage to each industry comes from it. Many thanks for a great idea.
- **Vehicle Emission Values** by Stardorn (mod.io 6425939): its explanation of how the game turns a vehicle's values into pollution and noise was the starting point for this mod's vehicle pollution and noise.
- **Industry Remover** by missionautopilot (mod.io 6485996): its button for removing an industry from the industry window was the starting point for closing and attracting industries.
- **Public Roads** by Blacksteam (mod.io 6460963) and **Speed Limit Tool** by Kamil (camzu98) (mod.io 6432974): this mod is designed to be played with them. Thanks to their authors.
