-- The upgrades' cards of the industry window: the model the GUI script
-- builds on the main thread (M.model, from what world.lua read) and the
-- widget trees the card's recipe makes of it (M.cards, builtin and base's
-- parts passed in). Pure: no game API, so both are tested without the game.
--
-- The look is the UI design's "A. vanilla" (D-20261117-12, the canvas'
-- two A boards, aom_card_spec.md, vanilla_ui_guideline.md ch. 10): three
-- cards, pollution control, the boost and storage (D-20261118-15: the two
-- in one card read badly, and only the boost has the trade volume), each
-- read top down as fitted -> upkeep -> buy; the fitted cargo as base's booster rows
-- (CargoBoosterRow: cargo and count, bar, effect, tick), effects as base's
-- IconLabelIndicator (icon + %), the trade volume as base's stock bar.
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local kinds = require "hummer_age_of_mobility::/features/industry_upgrades/kinds.lua"
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"
local rawBoost = require "hummer_age_of_mobility::/features/industry_upgrades/raw_boost.lua"
local cardUi = require "hummer_age_of_mobility::/features/aom_window/card_ui.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"

local M = {}

M.UI_ID = "hummer_age_of_mobility"
M.EV_READ = "industry_upgrades.read"
M.EV_APPLY = "industry_upgrades.apply"
M.EV_TICK = "industry_upgrades.tick"

-- player-facing texts (F.strings of the feature; "vanilla", never "本体":
-- D-20261116-16)
M.STRINGS = {
	card_title = { ja = "アップグレード", en = "Upgrades" },
	pollution_heading = { ja = "公害対策", en = "Pollution control" },
	none = { ja = "なし", en = "None" },
	-- nothing fitted: one line where the fitted part would be
	pollution_none = { ja = "設置中の対策: なし", en = "Fitted: none" },
	boost_none = { ja = "増産: なし", en = "Output boost: none" },
	storage_none = { ja = "在庫の増強: なし", en = "Storage: none" },
	-- the boost's or storage's fitted line: its name, then the level
	boost_label = { ja = "増産", en = "Output boost" },
	fitted_kind = { ja = "{1}　{2}", en = "{1}: {2}" },
	level = { ja = "{1}（レベル{2}）", en = "{1} (level {2})" },
	-- storage's levels by number (its step names carry the multiplier for
	-- the construction's param list)
	storage_name = { ja = "倉庫の増設", en = "Bigger stores" },
	-- the upkeep as vanilla's vehicle and station windows show it
	-- (entity_window_util.tl MaintenanceBar): the dollar-and-gear icon,
	-- the name in its tooltip, and "{cost}/year" beside it
	upkeep = { ja = "{1}/年", en = "{1}/year" },
	upkeep_tip = { ja = "維持費", en = "Upkeep" },
	buy = { ja = "購入できるアップグレード", en = "Upgrades to buy" },
	install = { ja = "{1} で導入", en = "Install for {1}" },
	remove = { ja = "撤去", en = "Remove" },
	remove_tip = { ja = "撤去はいつでもできます（設置費は戻りません）", en = "It can be removed at any time (the fitting cost is not refunded)." },
	-- a kind that spends trade volume (the boost but a raw industry's):
	-- going down or removing gives none of it back, so a level taken again
	-- has to be saved for again (T3)
	remove_tip_gate = { ja = "撤去はいつでもできます。設置費も、使った取引量も戻りません。入れ直すときは、また取引量を使います。", en = "It can be removed at any time. Neither the fitting cost nor the trade volume spent is refunded. Fitting it again spends the trade volume once more." },
	level_down_tip_gate = { ja = "下げても、使った取引量は戻りません。上げ直すときは、また取引量を使います。", en = "Lowering it does not give back the trade volume spent. Raising it again spends the trade volume once more." },
	-- the next step of a later year: its name and the year (UI 05)
	next_locked = { ja = "次の技術: {1}（{2}年から）", en = "Next technology: {1} (from {2})" },
	none_yet = { ja = "公害対策は{1}年から導入できます。", en = "Pollution control can be fitted from {1}." },
	-- why a fitted upgrade does not work now (its booster row greys out)
	short_cargo = { ja = "{1}が届いていないため、効いていません。", en = "Not working: no {1} delivered." },
	idle = { ja = "生産していないため、効いていません。", en = "Not working while the industry is not producing." },
	list_sep = { ja = "、", en = ", " },
	-- the effects' tooltips (the icon and % say the rest)
	pollution_tip = { ja = "公害・騒音", en = "Pollution and noise" },
	pollution_tip_max = { ja = "公害・騒音（対策が効いたとき: {1}）", en = "Pollution and noise (when the control works: {1})" },
	boost_tip = { ja = "生産速度増加", en = "Production Speed Boost" },
	-- the level's whole pollution (boost.pollution, D-20261117-51)
	boost_tip_pollution = { ja = "{1}（公害 ×{2}）", en = "{1} (pollution x{2})" },
	storage_tip = { ja = "在庫", en = "Stocks" },
	annual_tip = { ja = "年間最大消費量", en = "Annual Maximum Consumption" },
	how_link = { ja = "しくみ", en = "How it works" },
	-- why a button cannot be pressed, all that hold in its tooltip
	-- (D-20261117-43, -45; card_ui.why): the money short by, a cargo no
	-- industry on the map makes yet, the trade volume short by, the rebuild
	poor = { ja = "所持金が足りません（{1} 不足）", en = "Not enough money ({1} short)" },
	no_maker = { ja = "マップにまだ{1}を作る産業がありません", en = "No industry on the map makes {1} yet" },
	-- a level whose every cargo the industry handles itself, or the other
	-- upgrade asks (D-20261120-26 U2; provisional text, aom-text)
	no_cargo_left = { ja = "このレベルに使える貨物がありません（候補はどれも、この産業が扱う貨物か、もう一方のアップグレードの貨物です）", en = "No cargo is left for this level (every candidate is one this industry uses or makes, or one the other upgrade asks for)" },
	-- the cargo a level up no longer takes (the boost's fifth level replaces
	-- every cargo of the fourth, D-20261120-26 U9): a supply line to stop.
	-- An older save's fitted upgrade built with other cargo than its next
	-- rebuild builds (U8). Provisional texts (aom-text)
	dropped = { ja = "このレベルから要らなくなる貨物: {1}", en = "No longer needed from this level: {1}" },
	renew = { ja = "この MOD の以前の版で決まった貨物です。アップグレードを変えて建て替えると、{1}になります。", en = "Cargo set by an earlier version of this mod; changing an upgrade rebuilds the industry to take {1}." },
	gate_short_tip = { ja = "取引量が足りません（あと {1}）", en = "Not enough trade volume ({1} more)" },
	gate_short_tip_years = { ja = "取引量が足りません（あと {1}年分）", en = "Not enough trade volume ({1} years more)" },
	rebuilding = { ja = "建て替えの最中です", en = "The industry is being rebuilt" },
	-- an upgrade one level down (one at a time, no money: UI 05; pollution
	-- control too since D-20261201-11)
	level_down = { ja = "レベル{1} に下げる", en = "Down to level {1}" },
	-- the boost's and storage's cards' "how it works", short (UI 05; as the
	-- code does it: boost.lua a vanilla booster, whose running lifts the
	-- emission one level, D-20261115-55; bank.lua the shipped items, one
	-- level up at a time, D-20261116-69; storage.lua no cargo and no trade
	-- volume, a fitting of two years' upkeep, D-20261118-15)
	gated_how_boost = { ja = "増産: 貨物を消費している間だけ生産が上がり、公害も増えます（レベルが上がるほど大きく）。", en = "Output boost: production rises only while its cargo is consumed, and pollution rises too (the more, the higher the level)." },
	-- a raw industry's boost through workers and food (aom-text's draft,
	-- D-20261120-26 item 8; U6, raw_boost.lua; what two or more foods do is
	-- food_rule's alone since D-20261126-26: it shows only on a card that
	-- has this line too, and only where more than one food is listed), and
	-- the how's line on its workers, where a works' card has the trade
	-- volume's (gated_how_gate). The workers by the head since
	-- D-20261214-05 (raw_boost.productivity: vanilla's bonus from 10, the
	-- boost by the workers over 10); provisional words of aom-design's
	-- plan, aom-text sets them after the display is decided
	gated_how_boost_raw = { ja = "増産: 定員が増えます。増えた分の生産は、食料を消費している間、労働者の人数に応じて効き、公害も増えます。取引量は要りません。", en = "Output boost: more workers are taken. The extra output comes while the industry consumes food, by the number of its workers, and pollution rises too. No trade volume is needed." },
	gated_how_workers = { ja = "労働者: 10人いればバニラのボーナスが付き、10人を超えた人数に応じて増産が効きます。", en = "Workers: with 10 of them vanilla's worker bonus is given, and the boost grows with the number over 10." },
	-- U6's card lines for a raw industry: a level's workers, one white line
	-- whatever the arrivals now ({1} raw_boost.FOOD_FREE_WORKERS, {2} the
	-- level's full number, raw_boost.fullWorkers; D-20261214-05: fewer
	-- only take a share, so no level is "short" any more; provisional
	-- words), the food's rule (any one is enough, every one delivered is
	-- eaten, e2e), no food at all, and an older save's boost on the
	-- bridge's cargo (raw_boost.mode)
	workers_level = { ja = "労働者が{1}人を超えた分だけ効き、{2}人で最大になります。", en = "The boost grows with each worker over {1} and is full at {2}." },
	food_rule = { ja = "食料はどれか1種類で足ります。2種類以上を届けると、どれもそれぞれの量ずつ消費されますが、増産の効果は1種類分のままです。労働者が足りない間も、食料は消費されます。", en = "Any one food is enough. Deliver two or more and each is consumed at its own rate, but the boost is no bigger than with one. Delivered food is consumed even while workers are short." },
	short_food = { ja = "食料が届いていないため、効いていません（{1}のどれか1種類）。", en = "Not working: no food delivered (any one of {1})." },
	-- a raw industry's boost without vanilla's bonus (D-20261120-26, the
	-- addition of 2026-11-21: shown on the fitted boost; the arrivals are
	-- vanilla's workers row, 2026-11-23): fewer than {1}
	-- (raw_boost.FOOD_FREE_WORKERS) arrived, D-20261214-05; provisional words
	workers_short = { ja = "労働者が{1}人に足りないため、効いていません。", en = "Not working: fewer than {1} workers." },
	-- the workers' gauge in vanilla's "Boosters" card (workers_gauge.lua):
	-- {1}/{2} the arrivals of the capacity, {3} raw_boost.FOOD_FREE_WORKERS,
	-- {4} the level's full number; the mock's provisional lines, aom-text
	-- sets the words
	workers_gauge_tip = { ja = "労働者 {1}/{2}\nバニラのボーナス: {3}人から\n増産の満額: {4}人", en = "Workers {1}/{2}\nVanilla bonus: from {3} workers\nBoost in full: {4} workers" },
	-- workers and food there, the bonus not multiplied: AoM's workers
	-- script not running (another mod's, world.live boostApplied;
	-- aom-text's wording)
	boost_not_applied = { ja = "労働者も食料も足りていますが、効いていません（ほかの MOD が労働者の数え方を置き換えているかもしれません）。", en = "Not working, though workers and food are there (another mod may have replaced how workers are counted)." },
	raw_bridge = { ja = "以前の方式（貨物を消費する）の増産です。レベルを変えると、労働者と食料で増産するしくみに替わります（定員と要る到着が増えます）。", en = "An output boost of the earlier kind (it consumes cargo). Changing its level moves it to the boost through workers and food (more workers needed)." },
	gated_how_storage = { ja = "在庫の増強: 貨物も取引量も要りません。お金は設置費（そのレベルの維持費の2年分）と毎月の維持費です。", en = "Storage: neither cargo nor trade volume is needed. The money is a fitting cost (two years of the level's upkeep) and the monthly upkeep." },
	gated_how_gate = { ja = "取引量: 出荷した産物の個数でたまり、1レベルずつ上げられます。たまるのは次のレベルが出てからです。", en = "Trade volume: it builds up with the items shipped from the industry, once the next level is out; levels go up one at a time." },
	-- under the last of the boost's and storage's cards while
	-- industry_auto_extend_off's speed is "Stop" (D-20261118-23; at the
	-- other speeds the extension happens, as the vanilla window says):
	-- vanilla's industry window (and UI Overhaul's development card) still
	-- speak of vanilla's automatic extension, "ship more and it grows"
	no_auto_extend = { ja = "この MOD の設定で、産業の自動拡張を止めています。育てるのは増産と在庫の増強です。", en = "This mod's settings stop industries from extending on their own; they grow through the output boost and storage." },
	-- the canvas' "how it works" of pollution control (Main board)
	how = {
		ja = "レベル1から入れ、その年までに出たレベルまで、1レベルずつ上げられます。要る貨物は、産業の種類と、そのマップにある産業で決まり、レベル3・5・7で1種類ずつ増えます。どの貨物も、そのレベルに上げるときに決まり、同じものを使い続けます。その貨物を作る産業がマップから無くなったときは、次にレベルを上げるときに、ほかの候補に替わります。入れた対策は時代が進んでも効き続けます。そのレベルの貨物をすべて消費している間だけ効き、1つでも途切れたときは対策のない状態に戻るだけで、産業にペナルティは付きません。貨物の種類が増えるレベルに上げると、新しい貨物が届くまでは、下のレベルの分も効きません。上げる前に、新しい貨物を届けられるようにしてください。レベルを下げるのも撤去するのも、いつでもできます（設置費は戻りません）。",
		en = "Pollution control is fitted at level 1 and raised one level at a time, up to the highest level out by the current year. Its cargo depends on the kind of industry and the industries on the map, and levels 3, 5 and 7 each add one more type. Each cargo is chosen when its level is reached and then stays the same. If no industry on the map makes it any more, another candidate replaces it the next time you raise the level. A fitted measure keeps working as the years pass. It works only while all of its level's cargo is consumed; when any of it runs out, the industry is back to how it was without the measure, nothing worse. Raising it to a level that adds a cargo type leaves the whole measure, lower levels included, not working until the new cargo arrives, so set up that delivery first. It can be lowered or removed at any time (the fitting cost is not refunded).",
	},
	why_factors_off = { ja = "「公害の係数」がオフ（対策は公害の係数で効くため）", en = "\"Pollution factors\" is off (measures work through those factors)" },
	-- the rebuild did not build the step in: no upkeep is billed then
	-- (industry_upgrades.lua builtIn, the monthly bill)
	missing = { ja = "建て替えが反映されていないため、効いていません（維持費はかかりません）。", en = "Not working: the rebuild has not taken effect (no upkeep is charged)." },
	cannot = { ja = "この産業には付けられません: {1}", en = "Cannot be fitted to this industry: {1}" },
	why_not_wrapped = { ja = "AoM の産業の定義になっていない（別の MOD の産業か、機能をオンにした後にセーブを読み込み直していない）", en = "not an AoM-wrapped industry (another mod's industry, or the save was not loaded again after switching the feature on)" },
	why_input_off = { ja = "入力がオフ", en = "its input is switched off" },
	why_gone = { ja = "産業が見つからない", en = "industry not found" },
	-- the output boost (D-20261115-55, -27)
	boost_heading = { ja = "増産", en = "Output boost" },
	boost_missing = { ja = "建て替えが反映されていないため、効いていません（維持費はかかりません）。", en = "Not working: the rebuild has not taken effect (no upkeep is charged)." },
	boost_install = { ja = "{1} で導入", en = "Install for {1}" },
	boost_remove = { ja = "撤去", en = "Remove" },
	boost_next_locked = { ja = "次のレベル: {1}（{2}年から）", en = "Next upgrade level: {1} (from {2})" },
	boost_none_yet = { ja = "増産は{1}年から導入できます。", en = "The output boost can be fitted from {1}." },
	boost_how = {
		ja = "バニラのブースターと同じく、貨物を消費している間だけ生産が上がり、公害も増えます（レベル1で ×{1} からレベル7で ×{2}。公害対策を付けていれば、その係数は増えた分にも掛かります）。要る貨物は、工場の種類と、そのマップにある産業で決まります。レベルが上がると、種類が増えたり、別の貨物に替わったりします。レンガやセメントなど、候補から選ばれた貨物は、同じものを使い続けます。それを作る産業がマップから無くなったときは、次にレベルを上げるときに、ほかの候補に替わります。動力はレベル3・4 が石炭、レベル5 からは燃料です。工場が自分で扱う貨物は求めません。途切れたときは増産のない状態に戻るだけで、産業にペナルティは付きません。取引量で1レベルずつ受け付けます。維持費はこの産業の生産能力に比例します（増えた産物を2 km運んだときのバニラの運賃の4割。原料の運び込みと、増えた公害の分は含めません）。設置費も生産能力に比例します。撤去はいつでもできます（設置費は戻りません）。",
		en = "Like a vanilla booster, production rises only while the cargo is consumed, and pollution rises too (x{1} at level 1 up to x{2} at level 7; a fitted pollution control measure also applies to what it adds). The cargo depends on the kind of works and the industries on the map. At higher levels, types are added or replaced. A cargo picked from candidates, such as bricks or cement, stays the same. If no industry on the map makes it any more, another candidate replaces it the next time you raise the level. For power, levels 3 and 4 take coal and from level 5 on, fuel. A works is never asked for a cargo it already uses or makes. When the cargo runs out, the output is back to how it was without the boost, nothing worse. Taken one level at a time from the trade volume. The upkeep follows this industry's capacity (40% of vanilla's fare of the extra output carried 2 km; the inputs carried in and the extra pollution are not counted), and so does the fitting cost. It can be removed at any time (the fitting cost is not refunded).",
	},
	-- the boost's tooltip at a raw industry (M.boostHowKey; U6,
	-- raw_boost.lua): aom-text's wording of the boost through workers and
	-- food (2026-11-20), put as the code works (D-20261120-26's addition of
	-- 2026-11-21: food and workers both; food alone changes nothing, workers
	-- alone are the worker bonus; no "nothing worse", since a raw industry
	-- short of workers loses vanilla's bonus too; provisional, aom-text),
	-- after aom-text's M.u6. Filled with {1} {2} the
	-- first and last level's capacity, {3} vanilla's, {4} {5} the pollution
	-- factors, {6} {7} the arrivals vanilla's and level 1's capacity want
	-- (industry_upgrades.lua texts): since D-20261214-05 the arrivals of
	-- vanilla's bonus at every level and level 1's full boost (provisional
	-- words, as the card's lines).
	boost_how_raw = {
		ja = "原料産業の増産は、労働者の定員を増やします（レベル1の{1}人からレベル7の{2}人。バニラは{3}人）。増えた分の生産が効くのは、食料（そのマップの気候で手に入り、この産業が作らないもののどれか1種類）を消費している間だけです。直近2年のうちに路線で着いた労働者が{6}人いればバニラの労働者のボーナス（産業ごとに生産 +50〜150%）が付き、{6}人を超えた人数に応じて、加工産業と同じ増産の倍率が掛かります。最大になる人数はレベルが上がるほど増えます（レベル1で{7}人）。公害も同じく人数に応じて増え、最大になる人数で ×{4}（レベル1）〜×{5}（レベル7）になります。食料だけが途切れたときは、バニラの労働者のボーナスだけが残ります。労働者が{6}人に足りないときは、増産もバニラの労働者のボーナスも効きません。取引量は要りません。原料産業がもともと持つバニラのブースター（炭鉱の道具など）も、そのまま効きます。お金は設置費と毎月の維持費で、加工産業と同じく生産能力に比例します。撤去はいつでもできます（設置費は戻りません）。",
		en = "At a raw industry the boost raises the number of workers it takes ({1} at level 1 up to {2} at level 7; vanilla {3}). The extra output comes only while it consumes food (any one of the foods the map's climate has that it does not make). With {6} workers arrived by line in the last two years, vanilla's worker bonus (production +50% to +150%, by industry) is given, and the same boost as at a processing industry grows with the number over {6}; the number for the full boost grows with the level ({7} at level 1). Pollution grows with the workers the same way, up to x{4} at level 1 and x{5} at level 7 at the number for the full boost, as at a processing industry. When only the food runs out, vanilla's worker bonus is all that stays. With fewer than {6} workers, neither the boost nor vanilla's worker bonus works. No trade volume is needed. The vanilla boosters raw industries are built with (tools at a coal mine and the like) work as before. The money is a fitting cost and a monthly upkeep, following the capacity as at a processing industry. It can be removed at any time (the fitting cost is not refunded).",
	},


	-- storage (D-20261115-44)
	storage_heading = { ja = "在庫の増強", en = "Storage" },
	storage_missing = { ja = "建て替えが反映されていないため、効いていません（維持費はかかりません）。", en = "Not working: the rebuild has not taken effect (no upkeep is charged)." },
	storage_install = { ja = "{1} で導入", en = "Install for {1}" },
	storage_remove = { ja = "撤去", en = "Remove" },
	storage_next_locked = { ja = "次のレベル: {1}（{2}年から）", en = "Next upgrade level: {1} (from {2})" },
	-- in a storage level to buy, where the boost shows its cargo (UI 05)
	storage_no_cargo = { ja = "貨物は要りません", en = "No cargo needed" },
	storage_none_yet = { ja = "在庫の増強は{1}年から導入できます。", en = "Storage can be fitted from {1}." },
	storage_how = {
		ja = "産業のすべての在庫を、レベルごとに ×1.5、×2、×2.5 にします。貨物も取引量も要りません。お金は設置費と毎月の維持費です（維持費は生産能力に比例: レベルごとに能力の5%分の産物を2 km運ぶバニラの運賃の4割。設置費はそのレベルの維持費の2年分）。1回に1レベルずつ上げられます。撤去はいつでもできます（設置費は戻りません）。",
		en = "All of the industry's stocks x1.5, x2 or x2.5 by level. Neither cargo nor trade volume is needed; the money is a fitting cost and the monthly upkeep (the upkeep in proportion to the capacity: 40% of vanilla's fare of 5% of it carried 2 km, a level; the fitting two years of the level's upkeep). Levels go up one at a time. It can be removed at any time (the fitting cost is not refunded).",
	},
	-- the shipping gate (D-20261116-69), the boost's only (D-20261118-15): a
	-- stock bar with "{have}/{need}" beside it, as items (years x the
	-- capacity, D-20261116-82), years for an industry whose capacity cannot
	-- be read
	gate_label = { ja = "必要取引量", en = "Required trade volume" },
	gate_years = { ja = "{1}/{2}年分", en = "{1}/{2} years" },
	gate_short = { ja = "必要取引量まであと {1}年分", en = "{1} years short of the required trade volume" },
	gate_short_n = { ja = "必要取引量まであと {1}", en = "{1} more to the required volume" },
	-- the tooltip of the whole field (its heading, bar, number and "N more"):
	-- what the number counts, and that it stops at the next level's need,
	-- why a full bar does not grow (T1)
	gate_tip = { ja = "取引量は、この産業から出荷した産物の数で、月に1回たまります。たまるのは、次のレベルに要る量（必要取引量）までです。", en = "Trade volume is the number of items shipped from this industry, added once a month, up to what the next level needs (the required trade volume)." },
	-- the next level not out yet: nothing is saved until its year
	-- (D-20261119-11), grey (a wait, nothing to act on). Provisional text
	gate_from = { ja = "次のレベルが出る{1}年から、取引量がたまります。", en = "Trade volume builds up from {1}, when the next level comes out." },
	gate_how = { ja = "取引量（増産のレベル）: 出荷した産物の個数です。レベルごとに、バニラの生産能力の何年分かが要ります。増産の次のレベルに要る量（必要取引量）までたまり、超えた分は数えません。次のレベルが出る年までは、たまりません。レベルを上げると使い、下げても戻りません。", en = "Trade volume (the boost's levels): the number of items shipped from the industry, each level needing so many years of its vanilla production capacity. It builds up to what the boost's next level needs (the required trade volume) and no further, and not at all before the year the next level comes. A level up spends it, a level down gives nothing back." },
}

-- the string keys of each kind's section (pollution control's are the
-- first ones, unprefixed)
M.KEYS = {}
for _, id in ipairs({ "pollution", "boost", "storage" }) do
	local p = id == "pollution" and "" or (id .. "_")
	M.KEYS[id] = {
		heading = id .. "_heading", none = id .. "_none", missing = p .. "missing", install = p .. "install",
		remove = p .. "remove", next_locked = p .. "next_locked", none_yet = p .. "none_yet", how = p .. "how",
	}
end

-- step names as F.strings keys (kind: default pollution control): a
-- step with a name of its own for the raw industries (rawName, pollution
-- control's and the boost's) is "step_raw_<key>" for group "raw" (groups.lua), one with a
-- name of its own for group A (aName, the boost's furnace works,
-- D-20261120-26) "step_a_<key>" for group "A", every other "step_<key>"
-- (the keys the translation files already hold)
function M.stepKey(i, kind, group)
	local s = (kind or pollution).STEPS[i]
	if group == groups.RAW and type(s.rawName) == "table" then return "step_raw_" .. s.key end
	if group == groups.A and type(s.aName) == "table" then return "step_a_" .. s.key end
	return "step_" .. s.key
end

function M.strings()
	local out = {}
	for k, v in pairs(M.STRINGS) do out[k] = v end
	for _, kind in ipairs(kinds.LIST) do
		for i, s in ipairs(kind.STEPS) do
			out[M.stepKey(i, kind)] = s.name
			if type(s.rawName) == "table" then out[M.stepKey(i, kind, groups.RAW)] = s.rawName end
			if type(s.aName) == "table" then out[M.stepKey(i, kind, groups.A)] = s.aName end
		end
	end
	return out
end

-- The boost's "how it works" texts by the industry's group. raw: whether
-- the industry is a raw one (groups.RAW). The construction menu's tooltip
-- of the boost's param (texts in industry_upgrades.lua, per construction
-- file) has a text of its own (it names group B's cargo and a raw
-- industry's own boosters). The card's short lines are the works' until
-- U6 (raw_boost.lua): a raw industry's boost works through workers and
-- food, so its lines say so, the workers' in place of the trade volume's
-- (while raw_boost.GATED is off; on, the trade volume's line too).
function M.boostHowKey(raw) return raw and "boost_how_raw" or "boost_how" end
function M.boostCardHow(raw)
	if raw then
		local out = { "gated_how_boost_raw", "gated_how_workers" }
		if rawBoost.gated(groups.RAW) then out[#out + 1] = "gated_how_gate" end
		return out
	end
	return { "gated_how_boost", "gated_how_gate" }
end

local function fill(s, ...)
	local args = { ... }
	return (tostring(s or ""):gsub("{(%d)}", function(n)
		local v = args[tonumber(n)]
		return v ~= nil and tostring(v) or ""
	end))
end
M.fill = fill

-- shown a year at a time as vanilla shows running costs ($x/year); still billed monthly
function M.yearly(monthly) return (tonumber(monthly) or 0) * 12 end

-- (the $ in front in every language, as vanilla's own amounts). lang nil:
-- the logs'
function M.money(v, lang)
	local s = number.whole(v, lang)
	if s:sub(1, 1) == "-" then return "-$" .. s:sub(2) end
	return "$" .. s
end

-- years of shipping as the card shows them: 0.5, 1.25, 3 (two decimals at
-- most, never below 0)
-- (saved: rounded down, missing: rounded up, so "0.5 / needs 0.5" is
-- never shown for a bank just short of it)
function M.years(v, up, lang)
	v = math.max(0, tonumber(v) or 0)
	local r = up and math.ceil(v * 100 - 1e-6) or math.floor(v * 100 + 1e-6)
	return M.number(r / 100, lang)
end

-- the bank shown as cargo: years x the capacity, a whole number with
-- separators (saved rounded down, missing rounded up, as M.years); nil
-- when the capacity cannot be read (the card then shows years)
function M.volume(v, capacity, up, lang)
	local c = tonumber(capacity)
	if not c or c ~= c or c <= 0 or c == math.huge then return nil end
	v = math.max(0, tonumber(v) or 0) * c
	return number.whole(up and math.ceil(v - 1e-6) or math.floor(v + 1e-6), lang)
end

-- vanilla's own translation of a base string (the GUI's _), else nil
-- (or the fallback): a game without it, or a string it does not know.
-- "{cost}/year" must keep its {cost}, else it is not used
function M.vanilla(key, fallback)
	local tr = _
	-- not a type check: in a Lua state where the game itself defines _ it
	-- may be a callable engine value whose type() is not "function" (as
	-- api's calls are); false (base/init.lua) or nil is none. Called in pcall
	if tr then
		local ok, v = pcall(tr, key)
		-- a game without the translation hands the key back: not a translation
		if ok and type(v) == "string" and v ~= "" and v ~= key and (not key:find("{cost}", 1, true) or v:find("{cost}", 1, true)) then return v end
	end
	return fallback
end

-- 0.65, not 0.65000000000000002
function M.number(v, lang)
	return number.short(v, 2, lang)
end

-- a share as base's percent labels ("+" .. api.util.toStringPercent):
-- whole percents with the sign given; an ASCII minus, as the game's font
-- is not known to carry U+2212
function M.percent(v, sign, lang)
	local n = math.floor(math.abs(tonumber(v) or 0) * 100 + 0.5)
	return (n == 0 and "" or sign or "") .. number.percent(n, lang)
end

-- vanilla's icons (gui/entity_window/icons, aom_card_spec.md 5)
M.ICONS = {
	pollution = "::/gui/entity_window/icons/symbol_pollution.tga",
	noise = "::/gui/entity_window/icons/symbol_noise.tga",
	industry = "::/gui/entity_window/icons/building_industry.tga",
	cargo = "::/gui/entity_window/icons/symbol_cargo.tga",
	upkeep = "::/gui/entity_window/icons/symbol_dollar_gear.tga",
	check = "::/gui/entity_window/icons/circle_check.tga",
	warning = "::/gui/entity_window/icons/exclamation.tga",
	-- base's collapsible cards' arrows (content_card.tl)
	open = "::/gui/entity_window/design/collapse_down.tga",
	close = "::/gui/entity_window/design/collapse_up.tga",
}
-- vanilla's upkeep icon (entity_window_util.tl MaintenanceBar)
M.UPKEEP_ICON = M.ICONS.upkeep

-- a kind's effect at a step as the card shows it: { icons, label, tip }
-- (pollution control: the share taken away, the others: the share added).
-- fitted, on: the fitted step, working or not
-- noLevels: pollution factors are off, so the boost's level does not set
-- its pollution (vanilla's step does): no multiplier in the tooltip
local function effectOf(kind, step, tr, fitted, on, noLevels, lang)
	if kind.ID == pollution.ID then
		-- one icon as on the canvas (the tooltip names the noise too)
		local icons = { M.ICONS.pollution }
		local full = M.percent(1 - (tonumber(kind.effect(step)) or 1), "-", lang)
		-- fitted and not working: what it does now (nothing), what it does
		-- while working in the tooltip (aom_card_spec.md 3)
		if fitted and not on then return { icons = icons, label = number.percent(0, lang), tip = fill(tr("pollution_tip_max"), full) } end
		return { icons = icons, label = full, tip = tr("pollution_tip") }
	end
	local label = "+" .. M.percent((tonumber(kind.effect(step)) or 1) - 1, nil, lang)
	if kind.ID == "storage" then return { icons = { M.ICONS.cargo }, label = label, tip = tr("storage_tip") } end
	local tip = M.vanilla("Production Speed Boost", tr("boost_tip"))
	if not noLevels then tip = fill(tr("boost_tip_pollution"), tip, M.number(kind.pollution and kind.pollution(step) or 1, lang)) end
	return { icons = { M.ICONS.industry }, label = label, tip = tip }
end

-- The cards' model. d (read on the main thread):
--   status   "ok", "gone", "not_wrapped"
--   construction, pending ({ kind, step } waiting for its rebuild)
--   balance  the player's money (nil: no limit, false: unreadable)
--   factorsOn false: pollution factors off (the boost's levels set no pollution)
--   sections one per kind (kinds.LIST), each:
--     kind, status ("ok", "factors_off", "input_off"), step (fitted)
--     live     { running, effect (the step's number), stocks = { { name,
--              icon, count, capacity, lot, perYear } }, missing }
--     needs    the fitted step's { { name, icon, perYear } }
--     upkeep   the fitted step's monthly upkeep (money now)
--     options  { { step, cost, upkeep, needs, open, need, have, unmade,
--              noCargo, dropped } } steps that can be fitted now (open
--              false: a step up the bank cannot pay for yet, need / have
--              its years; unmade: the names of its cargo no industry on
--              the map makes; noCargo: no cargo is left for it to ask, not
--              fitted; dropped: the names of the cargo the industry takes
--              now that the step no longer asks)
--     renew    { names } the fitted step was built with other cargo than
--              its next rebuild builds (an older save): names, what it
--              will take
--     locked   the next step not available yet (its year comes later)
--     any      the fitted step's cargo is an "or" (a raw industry's food,
--              raw_boost.lua): any one feeds it; options' any the same
--     bridge   a raw industry's boost of an earlier version (the bridge's
--              cargo) until its level changes
--     workers  a raw industry's boost card: { capacity, visitors, need }
--              (need: half the capacity, the boost's full number; short
--              is fewer than raw_boost.FOOD_FREE_WORKERS, D-20261214-05);
--              options' capacity: a level's person capacity
--     gate     gated kinds (the boost): { ok, have, need (the next step),
--              last, capacity (a year's output, nil when unknown), from
--              (the next step's year while it is not out: nothing saved) }
-- d.noAutoExtend: industry_auto_extend_off is on with the speed "Stop" (a
-- line at the end of the last of the boost's and storage's cards)
-- tr(key): the translated F.strings text. lang: the language its figures are
-- written in (core/number.lua).
-- Returns { cards = { { id, title, howLink, parts = { { block... } },
-- how = { text } } } }: a card's parts are split by base's card separator;
-- a block is one of
--   { t = "text", text, class, muted }  class nil or "ann" (annotation); muted: grey
--   { t = "warn", text }              the warning icon and text
--   { t = "fitted", text, button, down }  the fitted upgrade, its remove
--                                     button and (by level) a level down
--   { t = "boosters", on, rows = { { icon, name, count, capacity, perYear,
--     fill } }, effect, annualTip }   base's booster rows (effect on the first)
--   { t = "effect", on, effect }      the effect and tick alone (storage)
--   { t = "upkeep", text, tip }       the dollar-and-gear icon and "$x/year"
--   { t = "gate", label, value, text, short, later, tip }  the trade volume
--                                     bar (later: grey, saved only from a
--                                     year; tip: on the label, bar, number
--                                     and short alike)
--   { t = "buy", heading, items = { { name, effect, needs = { { icon, name,
--     perYear } }, noCargo, dropped, workers = { text, warn }, food,
--     upkeep = { text, tip }, button } },
--     annualTip }                     noCargo: storage's grey line where the
--                                     cargo would be; dropped: the line of
--                                     the cargo no longer needed
-- effect: { icons, label, tip }; button: { label, kind, step, construction,
-- enabled, tip, primary }. While a rebuild waits every button is disabled;
-- a step up of the boost only with the shipping it needs (o.open; a step
-- down or removing always).
function M.model(d, tr, lang)
	local out = { cards = {} }
	-- a whole number with separators
	local function count(v) return number.whole(v, lang) end
	local function perYear(monthly)
		local cost = M.money(M.yearly(monthly), lang)
		local v = M.vanilla("{cost}/year")
		if v then return (v:gsub("{cost}", function() return cost end)) end
		return fill(tr("upkeep"), cost)
	end
	local upkeepTip = M.vanilla("Upkeep", tr("upkeep_tip"))
	local annualTip = M.vanilla("Annual Maximum Consumption", tr("annual_tip"))
	if type(d) ~= "table" or d.status ~= "ok" then
		local why = type(d) == "table" and d.status or "gone"
		out.cards[1] = { id = "all", title = tr("card_title"), howLink = tr("how_link"),
			parts = { { { t = "text", text = fill(tr("cannot"), tr("why_" .. tostring(why))), muted = true } } }, how = {} }
		return out
	end
	local pending = type(d.pending) == "table" and d.pending or nil
	-- whether the money covers a cost: a number below it does not; no
	-- limit (nil) or unreadable (false, anything else) does (the game
	-- script checks again)
	local function enough(cost)
		cost = tonumber(cost) or 0
		return cost <= 0 or type(d.balance) ~= "number" or d.balance >= cost
	end
	-- reasons: why it cannot be pressed (none: it can); while a rebuild
	-- waits that is one of them, and the tooltip names them in place of tip
	local function button(label, kind, step, reasons, tip)
		reasons = reasons or {}
		if pending ~= nil then table.insert(reasons, 1, tr("rebuilding")) end
		local why = cardUi.why(reasons)
		return { label = label, kind = kind.ID, step = step, construction = d.construction,
			enabled = why == nil, tip = why or tip, primary = step > 0 }
	end
	-- whether a kind spends this industry's trade volume (the industry
	-- script's gatedFor): the gated kinds, but a raw industry's boost while
	-- raw_boost.GATED is off (d.raw by the boost's lists, else the group)
	local raw = d.raw
	if raw == nil then raw = d.group == groups.RAW end
	local function spends(kind)
		if not kind.GATED then return false end
		return not raw or rawBoost.gated(groups.RAW)
	end
	-- storage has a fitting cost too now (D-20261118-15): not refunded, as
	-- the others'; a kind that spends trade volume says that is not either (T3)
	local function removeButton(kind)
		return button(tr(M.KEYS[kind.ID].remove), kind, 0, nil, tr(spends(kind) and "remove_tip_gate" or "remove_tip"))
	end

	-- how much trade volume a level up still needs, rounded as the bar
	-- (o.need, o.have: its own gate; g: the section's, for the capacity)
	local function gateShort(o, g)
		local need, have = tonumber(o.need) or 0, tonumber(o.have) or 0
		local c = tonumber(type(g) == "table" and g.capacity or nil)
		if M.volume(have, c) then
			local nd = math.floor(need * c + 0.5)
			local h = have >= need and nd or math.max(0, math.min(math.floor(have * c + 1e-6), nd - 1))
			return fill(tr("gate_short_tip"), count(math.max(0, nd - h)))
		end
		return fill(tr("gate_short_tip_years"), M.years(math.max(0, need - have), true, lang))
	end

	-- one kind's blocks
	local function section(sec, kind)
		local K = M.KEYS[kind.ID]
		local blocks = {}
		local function add(b) blocks[#blocks + 1] = b end
		-- by level, every kind one level at a time: "<technology> (level n)"
		-- (pollution control since D-20261201-11; the year stays on the
		-- line of the next level not out yet, next_locked)
		local function stepName(i)
			local s = kind.STEPS[i]
			if not s then return "" end
			if kind.ONE_STEP then
				local name = kind.ID == "storage" and tr("storage_name") or tr(M.stepKey(i, kind, d.group))
				return fill(tr("level"), name, i)
			end
			return tr(M.stepKey(i, kind, d.group))
		end
		local function fittedText(i)
			if kind.ID == pollution.ID then return stepName(i) end
			local label = kind.ID == "storage" and tr("storage_heading") or tr("boost_label")
			return fill(tr("fitted_kind"), label, stepName(i))
		end
		local step = tonumber(sec.step) or 0
		if sec.status ~= "ok" then
			add({ t = "text", text = fill(tr("cannot"), tr("why_" .. tostring(sec.status))), muted = true })
			-- input switched off with a step still in the params: it can
			-- be taken out (nothing is built in meanwhile)
			if sec.status == "input_off" and step > 0 then
				add({ t = "fitted", text = fittedText(step), button = removeButton(kind) })
			end
			return blocks
		end
		-- fitted: why it does not work (if so), the name and remove, its
		-- cargo as base's booster rows (or the effect alone), the upkeep
		if step > 0 then
			local live = sec.live or {}
			local on = live.running == true and not live.missing
			-- a raw industry's boost works only with its workers too (U6):
			-- fewer than vanilla's bonus wants at any level (as read:
			-- unreadable is not short), it does not; from them on it works,
			-- by the head (raw_boost.productivity, D-20261214-05)
			local w = type(sec.workers) == "table" and sec.workers or nil
			local workersShort = sec.any and w and tonumber(w.visitors) and tonumber(w.visitors) < rawBoost.FOOD_FREE_WORKERS or false
			if workersShort then on = false end
			-- workers and food there, but the bonus not multiplied (another
			-- mod runs the workers script; or just before AoM's looks again)
			local notApplied = sec.any and on and live.applied == false
			if notApplied then on = false end
			local stocks = {}
			for _, s in ipairs(type(live.stocks) == "table" and live.stocks or {}) do
				local per = tonumber(s.perYear)
				if not per then
					for _, n in ipairs(sec.needs or {}) do if n.name == s.name then per = tonumber(n.perYear) end end
				end
				local c, cap = tonumber(s.count), tonumber(s.capacity)
				stocks[#stocks + 1] = { icon = s.icon or M.ICONS.cargo, name = tostring(s.name or ""), count = c, capacity = cap,
					perYear = per and count(per) or nil, lot = tonumber(s.lot),
					fill = (c and cap and cap > 0) and math.max(0, math.min(1, c / cap)) or 0 }
			end
			if live.missing then
				add({ t = "warn", text = tr(K.missing) })
			elseif not on then
				-- the cargo that is not there for a cycle (a lot), else the
				-- industry itself stands (a booster only starts while it
				-- produces)
				local short = {}
				for _, s in ipairs(stocks) do
					-- a count that could not be read is not taken as missing
					if s.count and s.count < math.max(1, s.lot or 1) then short[#short + 1] = s.name end
				end
				-- any one food feeds it: every one short is "no food"
				local noFood = sec.any and #short > 0 and #short >= #stocks
				if notApplied then
					-- grey, not yellow: nothing the player can act on here (UI,
					-- D-20261117-42)
					add({ t = "text", text = tr("boost_not_applied"), class = "ann", muted = true })
				elseif workersShort then
					add({ t = "warn", text = fill(tr("workers_short"), count(rawBoost.FOOD_FREE_WORKERS)) })
					if noFood then add({ t = "warn", text = fill(tr("short_food"), table.concat(short, tr("list_sep"))) }) end
				elseif noFood then
					add({ t = "warn", text = fill(tr("short_food"), table.concat(short, tr("list_sep"))) })
				elseif sec.any and #short > 0 then
					-- one food in: it runs; a stock short is no reason
					add({ t = "warn", text = tr("idle") })
				elseif #short > 0 then
					add({ t = "warn", text = fill(tr("short_cargo"), table.concat(short, tr("list_sep"))) })
				elseif kind.ID ~= "storage" then
					add({ t = "warn", text = tr("idle") })
				end
			end
			-- every kind goes down one level at a time, beside remove (pollution
			-- control too since D-20261201-11)
			local down
			if kind.ONE_STEP and step > 1 then
				for _, o in ipairs(sec.options or {}) do
					-- (not to a level left with no cargo: it cannot be built)
					if o.step == step - 1 and not o.noCargo then
						down = button(fill(tr("level_down"), step - 1), kind, step - 1, nil, spends(kind) and tr("level_down_tip_gate") or nil)
					end
				end
				if down then down.primary = false end
			end
			add({ t = "fitted", text = fittedText(step), button = removeButton(kind), down = down })
			if not live.missing then
				local effect = effectOf(kind, step, tr, true, on, d.factorsOn == false, lang)
				if #stocks > 0 then
					for _, s in ipairs(stocks) do s.lot = nil end
					add({ t = "boosters", on = on, rows = stocks, effect = effect, annualTip = annualTip })
				else
					add({ t = "effect", on = on, effect = effect })
				end
			end
			-- the food's rule under its rows, whenever they show more than one
			-- food, as under a level to buy (the engine eats every food
			-- delivered, workers or not: e2e, 2026-11-23)
			if sec.any and not live.missing and #stocks > 1 then add({ t = "text", text = tr("food_rule"), class = "ann" }) end
			-- an older save's stocks (U8): what its next rebuild takes, a
			-- note under the cargo (not a warning: it still works on them)
			local renew = type(sec.renew) == "table" and type(sec.renew.names) == "table" and sec.renew.names or nil
			if renew and #renew > 0 then
				add({ t = "text", text = fill(tr("renew"), table.concat(renew, tr("list_sep"))), class = "ann" })
			end
			if sec.bridge then add({ t = "text", text = tr("raw_bridge"), class = "ann" }) end
			add({ t = "upkeep", text = perYear(sec.upkeep), tip = upkeepTip })
		else
			add({ t = "text", text = tr(K.none) })
		end
		-- buy: the steps up that can be fitted now (a level down is the
		-- fitted row's button)
		local items = {}
		for _, o in ipairs(sec.options or {}) do
			local s = kind.STEPS[o.step]
			if s and o.step > step then
				local needs = {}
				for _, n in ipairs(o.needs or {}) do
					needs[#needs + 1] = { icon = n.icon or M.ICONS.cargo, name = tostring(n.name or ""), perYear = count(tonumber(n.perYear) or 0) }
				end
				-- every reason that holds, in the button's tooltip
				local reasons = {}
				if not enough(o.cost) then reasons[#reasons + 1] = fill(tr("poor"), M.money((tonumber(o.cost) or 0) - d.balance, lang)) end
				local unmadeNames = {}
				for _, n in ipairs(type(o.unmade) == "table" and o.unmade or {}) do unmadeNames[#unmadeNames + 1] = tostring(n) end
				if #unmadeNames > 0 then reasons[#reasons + 1] = fill(tr("no_maker"), table.concat(unmadeNames, tr("list_sep"))) end
				if o.open == false then reasons[#reasons + 1] = gateShort(o, sec.gate) end
				if o.noCargo then reasons[#reasons + 1] = tr("no_cargo_left") end
				local droppedNames = {}
				for _, n in ipairs(type(o.dropped) == "table" and o.dropped or {}) do droppedNames[#droppedNames + 1] = tostring(n) end
				-- a raw industry's level (U6): from how many workers it works and
				-- at how many it is full, white whatever arrives now (fewer only
				-- take a share, D-20261214-05; buying ahead is fine), and the
				-- food's rule
				local workers, food
				local need = tonumber(o.capacity) and rawBoost.workersNeeded(o.capacity)
				if need then
					workers = { text = fill(tr("workers_level"), count(rawBoost.FOOD_FREE_WORKERS), count(need)) }
				end
				if o.any and #needs > 1 then food = tr("food_rule") end
				items[#items + 1] = { name = stepName(o.step), effect = effectOf(kind, o.step, tr, false, nil, d.factorsOn == false, lang), needs = needs,
					workers = workers, food = food,
					dropped = #droppedNames > 0 and fill(tr("dropped"), table.concat(droppedNames, tr("list_sep"))) or nil,
					-- storage takes no cargo: said where the boost lists it (UI 05)
					noCargo = kind.ID == "storage" and tr("storage_no_cargo") or nil,
					upkeep = { text = perYear(o.upkeep), tip = upkeepTip },
					button = button(fill(tr(K.install), M.money(o.cost or 0, lang)), kind, o.step, reasons) }
			end
		end
		if #items > 0 then
			add({ t = "buy", heading = tr("buy"), items = items, annualTip = annualTip })
		end
		if sec.locked then
			local s = kind.STEPS[sec.locked]
			-- the year only for a level the card can still reach one at a
			-- time: the next level up is offered (greyed too) or is itself
			-- the one not out yet. A next level left out (too many stocks, a
			-- hidden cargo: silent, as any misfit) would make the year of a
			-- later one a promise it cannot keep
			local reachable = sec.locked == step + 1
			for _, o in ipairs(sec.options or {}) do
				if o.step == step + 1 then reachable = true end
			end
			if s and reachable then
				if step == 0 and #items == 0 then
					add({ t = "text", text = fill(tr(K.none_yet), s.year), muted = true })
				else
					local name = kind.ID == "storage" and tr("storage_name") or tr(M.stepKey(sec.locked, kind, d.group))
					add({ t = "text", text = fill(tr(K.next_locked), name, s.year), class = "ann", muted = true })
				end
			end
		end
		return blocks
	end

	-- the trade volume of a gated kind (the boost's card, D-20261118-15):
	-- one bar against the need of the level up offered now (the bank saves
	-- up to the next need, D-20261116-81; a level of a later year is not
	-- offered: then the next level's need), nothing when no level is left
	-- to take. "missing"
	-- is to the nearest level up that cannot be paid yet, the one the
	-- player gets first
	local function gateBlock(secs)
		local need, offeredNeed, shortNeed, have, capacity, from = nil, nil, nil, 0, nil, nil
		for _, sec in ipairs(secs) do
			local g = sec.gate
			if sec.status == "ok" and type(g) == "table" and not g.last then
				local n = tonumber(g.need) or 0
				if not need or n > need then need = n end
				have = math.max(have, tonumber(g.have) or 0)
				capacity = capacity or g.capacity
				if tonumber(g.from) and (not from or tonumber(g.from) < from) then from = tonumber(g.from) end
				local step = tonumber(sec.step) or 0
				for _, o in ipairs(sec.options or {}) do
					if o.step > step then
						if not offeredNeed or n > offeredNeed then offeredNeed = n end
						if o.open == false and (not shortNeed or n < shortNeed) then shortNeed = n end
					end
				end
			end
		end
		if not need then return nil end
		need = offeredNeed or need
		local saved = have
		have = math.min(have, need)
		local b = { t = "gate", label = tr("gate_label"), tip = tr("gate_tip") }
		local c = tonumber(capacity)
		if M.volume(have, c) then
			-- as cargo (D-20261116-82); the missing part is the difference
			-- of the two numbers shown, so "1,200/2,000" and "800" add up the
			-- need to the nearest item; a bank short of it never shows as
			-- much (rounded down, at most one item under the need)
			local nd = math.floor(need * c + 0.5)
			local h = have >= need and nd or math.max(0, math.min(math.floor(have * c + 1e-6), nd - 1))
			b.text = count(h) .. "/" .. count(nd)
			b.value = nd > 0 and math.min(1, h / nd) or 1
			if shortNeed then
				local sd = math.floor(shortNeed * c + 0.5)
				local sh = saved >= shortNeed and sd or math.max(0, math.min(math.floor(saved * c + 1e-6), sd - 1))
				if sh < sd then b.short = fill(tr("gate_short_n"), count(sd - sh)) end
			end
		else
			b.text = fill(tr("gate_years"), M.years(have, nil, lang), M.years(need, nil, lang))
			b.value = need > 0 and math.min(1, have / need) or 1
			if shortNeed and saved + 1e-9 < shortNeed then b.short = fill(tr("gate_short"), M.years(shortNeed - saved, true, lang)) end
		end
		-- the bar stays at what is saved (0 for a bank saved since the last
		-- level up), the need the next level's; the line says why it waits
		if from then b.later = fill(tr("gate_from"), from) end
		return b
	end

	-- one card a kind, in kinds.LIST's order (pollution control, the boost,
	-- storage: D-20261118-15); a kind without a section has no card
	local last
	for _, sec in ipairs(d.sections or {}) do
		local kind = type(sec) == "table" and kinds.BY_ID[sec.kind] or nil
		if kind then
			local card = { id = kind.ID, title = tr(kind.ID .. "_heading"), howLink = tr("how_link"), parts = {}, how = {} }
			-- the trade volume bar above the boost's section (its own bank)
			local g = kind.GATED and gateBlock({ sec }) or nil
			if g then card.parts[1] = { g } end
			card.parts[#card.parts + 1] = section(sec, kind)
			if sec.status == "ok" then
				if kind.ID == pollution.ID then
					card.how = { tr(M.KEYS[kind.ID].how) }
				elseif kind.GATED then
					-- "how it works" short (UI 05): the boost and its trade
					-- volume (M.boostCardHow: a raw industry's workers and food, U6;
					-- d.raw by the boost's lists, else the group)
					card.how = {}
					for _, k in ipairs(M.boostCardHow(raw)) do card.how[#card.how + 1] = tr(k) end
				else
					card.how = { tr("gated_how_" .. kind.ID) }
				end
			end
			out.cards[#out.cards + 1] = card
			if kind.ID ~= pollution.ID then last = card end
		end
	end
	-- the automatic extension is stopped: one annotation line in a part of its
	-- own at the end of the last of the boost's and storage's cards (storage,
	-- else the boost; above "how it works"), so it reads as the cards', not
	-- as one section's, whatever the kinds' status
	if d.noAutoExtend == true and last then
		last.parts[#last.parts + 1] = { { t = "text", text = tr("no_auto_extend"), class = "ann" } }
	end
	return out
end

-- every button of a model, card by card, top down
function M.buttons(model)
	local out = {}
	for _, card in ipairs(type(model) == "table" and type(model.cards) == "table" and model.cards or {}) do
		for _, part in ipairs(card.parts or {}) do
			for _, b in ipairs(part) do
				if b.down then out[#out + 1] = b.down end
				if b.button then out[#out + 1] = b.button end
				for _, it in ipairs(b.items or {}) do out[#out + 1] = it.button end
			end
		end
	end
	return out
end

-- every text of a model in reading order, one a line (tests)
function M.texts(model)
	local out = {}
	local function add(s) if s ~= nil and s ~= "" then out[#out + 1] = tostring(s) end end
	local function effect(e) if e then add(e.label); add(e.tip) end end
	for _, card in ipairs(type(model) == "table" and type(model.cards) == "table" and model.cards or {}) do
		add(card.title)
		for _, part in ipairs(card.parts or {}) do
			for _, b in ipairs(part) do
				add(b.label); add(b.note); add(b.heading); add(b.text); add(b.short); add(b.later)
				if b.down then add(b.down.label) end
				if b.button then add(b.button.label) end
				for _, r in ipairs(b.rows or {}) do
					add(r.name); add(tostring(r.count or "?") .. "/" .. tostring(r.capacity or "?")); add(r.perYear)
				end
				effect(b.effect)
				for _, it in ipairs(b.items or {}) do
					add(it.name); effect(it.effect)
					for _, n in ipairs(it.needs or {}) do add(n.name .. " " .. n.perYear) end
					add(it.noCargo); add(it.dropped); add(it.workers and it.workers.text); add(it.food)
					add(it.upkeep and it.upkeep.text); add(it.button and it.button.label); add(it.button and it.button.tip)
				end
			end
		end
		for _, h in ipairs(card.how or {}) do add(h) end
	end
	return table.concat(out, "\n")
end

------------------------------------------------------------------------
-- widgets
------------------------------------------------------------------------

-- The fitted row's name beside its buttons (U6 e2e, 2026-11-21: at the
-- medium and large font "工場棟の増築（レベル2）" ran under "レベル1 に下げる"
-- and "撤去"). Base's card texts wrap only at their own maxSize, not at the
-- narrower width a table column gives them (entity_window.css.lua gives
-- every card TextView textAutoWrap and maxSize 400, and the name still did
-- not wrap); base sets that width by hand where a text sits beside
-- something (content_card.css.lua info-hint-text: the bubble less the
-- icon). The buttons' width is not known to a stylesheet and changes with
-- the font and the language, so it is estimated here from their labels, in
-- half ems of the body font (base's buttons use font-scale-body), and
-- card.css.lua gives each count its width at each font size
-- (aom-upg-name-<n>). Rather too wide than too narrow: a name that wraps a
-- little early still shows whole, one under a button does not.
-- a character: full width (any non-ASCII here: kana, kanji, full-width
-- brackets) 1 em; a space 0.3; other ASCII 0.65 (Latin letters and digits
-- average less, but "Remove" has a wide R and m and no English button was
-- measured yet; measured: "レベル1 に下げる" 118 units wide at the small
-- font, 7 x 14 + 2 ASCII + the padding)
local EM_WIDE, EM_SPACE, EM_ASCII = 1, 0.3, 0.65
-- a button's own edges: base's padding in the entity window (4 + 4,
-- entity_window.css.lua R::EntityWindowContent Button) and the gap to its
-- neighbour, 10 at the small font's 14
local EM_BUTTON = 0.75
-- the largest count card.css.lua has a rule for (30 ems: more than any
-- font leaves of the card)
M.NAME_ROOM_MAX = 60

-- s's width in ems of its font, estimated (see above)
function M.labelEm(s)
	s = tostring(s or "")
	local em = 0
	for i = 1, #s do
		local c = s:byte(i)
		if c == 32 then em = em + EM_SPACE
		elseif c < 0x80 then em = em + EM_ASCII
		elseif c >= 0xC0 then em = em + EM_WIDE end
		-- 0x80-0xBF: a continuation byte of the character counted already
	end
	return em
end

-- the room the buttons take beside a name, in half ems rounded up (the
-- class aom-upg-name-<n>): their labels and edges, at most NAME_ROOM_MAX
function M.nameRoom(buttons)
	local em = 0
	for _, btn in ipairs(type(buttons) == "table" and buttons or {}) do
		em = em + M.labelEm(btn.label) + EM_BUTTON
	end
	return math.min(M.NAME_ROOM_MAX, math.ceil(em * 2 - 1e-9))
end

-- base's parts the cards are made of (card.script.lua hands in the real
-- recipes: entity_window_util ProgressDisplay, gui_react_util
-- IconLabelIndicator, industry_react_util IconAndLabelWidget); plain
-- builtin stand-ins where one is missing (a base without it), so the card
-- still shows
local function partsOf(b, parts)
	parts = type(parts) == "table" and parts or {}
	local H, V = b.type.Orientation.Horizontal, b.type.Orientation.Vertical
	local fit = b.type.ImageViewScaling and b.type.ImageViewScaling.AutoFit or nil
	return {
		ProgressDisplay = parts.ProgressDisplay or function(p)
			-- the tooltip on both bars, as base's recipe puts it
			return b.BoxLayout{ orientation = V, children = { b.ProgressBar{ meta = { class = "extra-progress", tooltip = p.tooltip }, value = p.extraValue or 0 }, b.ProgressBar{ meta = { tooltip = p.tooltip }, value = p.value or 0 } } }
		end,
		IconLabelIndicator = parts.IconLabelIndicator or function(p)
			local icons = {}
			local paths = type(p.iconPath) == "table" and p.iconPath or { p.iconPath }
			for i, path in ipairs(paths) do
				icons[i] = b.ImageView{ meta = { tooltip = p.iconTooltip or p.tooltip }, path = path, scaling = fit }
			end
			return b.Component{ meta = p.meta, layout = b.BoxLayout{ orientation = V, children = {
				b.BoxLayout{ orientation = H, children = icons },
				b.TextView{ meta = { class = "font-scale-annotation", tooltip = p.tooltip }, text = tostring(p.label or "") },
			} } }
		end,
		IconAndLabelWidget = parts.IconAndLabelWidget or function(p)
			local labels = { b.TextView{ meta = { class = "font-scale-body", tooltip = p.countTooltip }, text = tostring(p.count or "") } }
			if p.annualCount then labels[2] = b.TextView{ meta = { class = "font-scale-annotation, center", tooltip = p.annualCountTooltip }, text = tostring(p.annualCount) } end
			return b.BoxLayout{ orientation = H, children = {
				b.ImageView{ meta = { tooltip = p.iconTooltip }, path = p.icon },
				b.BoxLayout{ orientation = V, children = labels },
			} }
		end,
	}
end

-- The cards' content from a model (nil: nothing read yet -> no card).
-- b: builtin; ui: { onApply(button), onHow(card id), howOpen = { [card
-- id] = true } }; parts: base's recipes (partsOf). Returns { { id, title,
-- children } } a card: children are the card's parts (ContentCard's
-- extraChildrenPermanent, base's separator between them), each a
-- Component around a vertical layout.
function M.cards(b, model, ui, parts)
	ui = type(ui) == "table" and ui or {}
	local P = partsOf(b, parts)
	local H, V = b.type.Orientation.Horizontal, b.type.Orientation.Vertical
	local fit = b.type.ImageViewScaling and b.type.ImageViewScaling.AutoFit or nil
	local function text(s, class, tip) return b.TextView{ meta = { class = class or "font-scale-body", tooltip = tip }, text = tostring(s or "") } end
	local function box(children, orientation) return b.BoxLayout{ orientation = orientation or V, children = children } end
	local function comp(class, children, orientation) return b.Component{ meta = { class = class }, layout = box(children, orientation) } end
	local function empty() return b.Component{ layout = box({}, H) } end
	-- a table whose weighted column takes the room (base's booster table)
	-- wrap: put every cell in a Component around a layout, as base's
	-- tables hold them (the booster rows' cells are such already: cell)
	local function grid(rows, weights, class, wrap)
		local rs = {}
		for i, cells in ipairs(rows) do
			local cs = cells
			if wrap then
				cs = {}
				for j, c in ipairs(cells) do cs[j] = b.Component{ layout = box({ c }, H) } end
			end
			rs[i] = b.Row{ cells = cs }
		end
		return b.Component{ meta = { class = class }, layout = b.TableLayout{ rows = rs, columnWeights = weights } }
	end
	-- btn.enabled: the model's (M.model: false only with its reasons in
	-- btn.tip); a greyed one stays enabled for its tooltip and a press of
	-- it applies nothing (card_ui.button)
	local function button(btn)
		local on = btn.enabled ~= false
		return cardUi.button(b, { class = btn.primary and "primary" or "secondary", text = btn.label,
			enabled = on, why = not on and btn.tip or nil, tooltip = btn.tip, focusable = true,
			onClick = function() if ui.onApply then ui.onApply(btn) end end })
	end
	local function indicator(e, class)
		return P.IconLabelIndicator{ meta = class and { class = class } or nil, iconPath = #e.icons == 1 and e.icons[1] or e.icons, label = e.label, tooltip = e.tip }
	end
	-- a cell of a booster row, boosted or not (base's CargoBoosterRow: every
	-- cell carries the class, base's booster-widget rules colour it)
	local function cell(on, child) return b.Component{ meta = { class = on and "boosted" or "" }, layout = box({ child }, H) } end
	local function tick(on) return cell(on, b.ImageView{ meta = { class = "boost-tick-icon" }, path = M.ICONS.check }) end
	local function upkeep(u)
		return box({
			b.ImageView{ meta = { class = "aom-upkeep-icon", tooltip = tostring(u.tip or "") }, path = M.UPKEEP_ICON, scaling = fit },
			text(u.text),
		}, H)
	end
	local function block(bl)
		if bl.t == "text" then
			-- muted: a state the player cannot change by an action (cannot be
			-- fitted, not yet in this year), grey (aom-note, card_ui.css.lua)
			return text(bl.text, (bl.class == "ann" and "font-scale-annotation" or "font-scale-body") .. (bl.muted and ", aom-note" or "") .. ", aom-upg-wrap")
		elseif bl.t == "warn" then
			return comp("aom-upg-warn", {
				b.ImageView{ meta = { class = "warning" }, path = M.ICONS.warning, scaling = fit },
				text(bl.text, "font-scale-body, warning, aom-upg-warn-text"),
			}, H)
		elseif bl.t == "fitted" then
			-- the name wraps in what its buttons leave of the card
			-- (M.nameRoom, card.css.lua aom-upg-name-<n>); every cell to
			-- the row's top (aom-upg-fitted), so the buttons stay beside a
			-- wrapped name's first line
			local buttons = bl.down and { bl.down, bl.button } or { bl.button }
			local cells = { b.Component{ meta = { class = "aom-upg-fitted-cell" },
				layout = box({ text(bl.text, "font-scale-body, aom-upg-name, aom-upg-name-" .. M.nameRoom(buttons)) }, H) } }
			local weights = { 50 }
			for _, btn in ipairs(buttons) do
				cells[#cells + 1] = b.Component{ meta = { class = "aom-upg-fitted-cell" }, layout = box({ button(btn) }, H) }
				weights[#weights + 1] = -1
			end
			return b.Component{ meta = { class = "aom-upg-row, aom-upg-fitted" },
				layout = b.TableLayout{ rows = { b.Row{ cells = cells } }, columnWeights = weights } }
		elseif bl.t == "boosters" then
			local rows = {}
			for i, r in ipairs(bl.rows or {}) do
				local n = tostring(r.count or "?") .. "/" .. tostring(r.capacity or "?")
				rows[i] = {
					cell(bl.on, P.IconAndLabelWidget{ icon = r.icon, iconTooltip = r.name, count = n,
						countTooltip = r.name .. ": " .. n, annualCount = r.perYear, annualCountTooltip = bl.annualTip }),
					-- the stock's fill: base's main bar is the boosted one (green),
					-- the extra one the grey of a booster that waits
					cell(bl.on, P.ProgressDisplay{ tooltip = r.name .. ": " .. n, value = bl.on and r.fill or 0, extraValue = bl.on and 0 or r.fill }),
					i == 1 and cell(bl.on, indicator(bl.effect, "boost-factor-indicator")) or empty(),
					i == 1 and tick(bl.on) or empty(),
				}
			end
			return grid(rows, { -1, 50, -1, 10 }, "booster-widget")
		elseif bl.t == "effect" then
			return grid({ { empty(), cell(bl.on, indicator(bl.effect, "boost-factor-indicator")), tick(bl.on) } }, { 50, -1, 10 }, "booster-widget")
		elseif bl.t == "upkeep" then
			return upkeep(bl)
		elseif bl.t == "gate" then
			local children = {
				-- the label and its note apart, as the design spaces them
				-- one tooltip on the four (T1): the heading, the bar, the number and
				-- the warning line
				comp("aom-upg-gate-head", { text(bl.label, nil, bl.tip) }, H),
				grid({ { comp("aom-upg-gate-bar", { P.ProgressDisplay{ value = bl.value or 0, tooltip = bl.tip } }, H), text(bl.text, "font-scale-headline", bl.tip) } }, { 50, -1 }, "aom-upg-row", true),
			}
			if bl.short then children[#children + 1] = text(bl.short, "font-scale-annotation, warning", bl.tip) end
			if bl.later then children[#children + 1] = text(bl.later, "font-scale-annotation, aom-note, aom-upg-wrap") end
			return box(children)
		elseif bl.t == "buy" then
			local children = { text(bl.heading) }
			for _, it in ipairs(bl.items or {}) do
				children[#children + 1] = grid({ { text(it.name), indicator(it.effect) } }, { 50, -1 }, "aom-upg-row", true)
				if it.needs and #it.needs > 0 then
					local needs = {}
					for i, n in ipairs(it.needs) do
						needs[i] = P.IconLabelIndicator{ iconPath = n.icon, iconTooltip = n.name, label = n.perYear, tooltip = bl.annualTip }
					end
					children[#children + 1] = comp("aom-upg-needs", needs, H)
				elseif it.noCargo then
					-- grey: nothing to deliver, not a state to act on (aom-note)
					children[#children + 1] = text(it.noCargo, "font-scale-annotation, aom-note, aom-upg-wrap")
				end
				-- the supply lines this level no longer needs, under its cargo
				-- (an annotation as the trade volume's, not grey: the player
				-- may stop them)
				if it.dropped then children[#children + 1] = text(it.dropped, "font-scale-annotation, aom-upg-wrap") end
				-- a raw industry's level (U6): its workers, when short a warning
				-- in text alone as the trade volume's short (the guideline's
				-- 10: a word of warning in a card is the warning colour), then
				-- the food's rule
				if it.workers then
					children[#children + 1] = text(it.workers.text, it.workers.warn and "font-scale-annotation, warning" or "font-scale-annotation, aom-upg-wrap")
				end
				if it.food then children[#children + 1] = text(it.food, "font-scale-annotation, aom-upg-wrap") end
				children[#children + 1] = upkeep(it.upkeep)
				children[#children + 1] = button(it.button)
			end
			return comp("aom-upg-buy", children)
		end
		return empty()
	end

	local out = {}
	for _, card in ipairs(type(model) == "table" and type(model.cards) == "table" and model.cards or {}) do
		-- each part's nodes in a list of our own, made into its Component
		-- only once complete: a built widget's fields cannot be read back
		-- (in the game a builtin call returns a node id, a number; reading
		-- .layout.children of one failed every card, 2026-11-16)
		local lists = {}
		for _, part in ipairs(card.parts or {}) do
			local nodes = {}
			for _, bl in ipairs(part) do nodes[#nodes + 1] = block(bl) end
			lists[#lists + 1] = nodes
		end
		-- how it works, opened and closed under the last part's content (the
		-- design's "しくみ" link), with base's collapsible cards' arrows
		if card.how and #card.how > 0 and #lists > 0 then
			local open = type(ui.howOpen) == "table" and ui.howOpen[card.id] == true
			local last = lists[#lists]
			last[#last + 1] = b.Button{
				meta = { class = "aom-upg-how" },
				content = b.Component{ layout = box({ text(card.howLink, "font-scale-body, aom-upg-how-text"),
					b.ImageView{ meta = { class = "aom-upg-how-arrow" }, path = open and M.ICONS.close or M.ICONS.open, scaling = fit } }, H) },
				onClick = function() if ui.onHow then ui.onHow(card.id) end end,
			}
			if open then
				for _, h in ipairs(card.how) do last[#last + 1] = text(h, "font-scale-annotation, aom-upg-wrap") end
			end
		end
		local children = {}
		for i, nodes in ipairs(lists) do children[i] = comp("aom-upg-part", nodes) end
		out[#out + 1] = { id = card.id, title = card.title, children = children }
	end
	return out
end

return M
