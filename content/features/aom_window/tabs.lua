-- The rule tabs of the AoM window, as data: a tab is shown when at least
-- one of its features is in the index, and a line only for a feature in
-- the index (nothing is written about what is not built yet). A new
-- feature gets its lines in the tab it belongs to; a new subject gets a
-- tab here. Texts are { ja, en } like every feature text; M.strings()
-- flattens them into aom_window's F.strings (strings.json), and view.lua
-- reads them through _() with these tables as the fallback.
--
-- Each tab reads in four parts (the UI design's content plan,
-- D-20261117-19 J-14):
-- the background (why the rules are so), the rules (condition -> result),
-- the values of this game, the hints (where to look or what to do); then
-- the tab's features with their state. A sentence is in one part only.
--
-- Tab fields:
--   key         tab id (F.strings keys tab_<key>_...)
--   title       the tab's label
--   background  the "why" paragraphs, in order: { bg = <id> } is one of
--               the approved paragraphs of backgrounds.lua (written there
--               from the draft by an external tool,
--               never by hand), { ja, en } one of this file's own;
--               needs = { ids }: shown only when one of them is in the index
--               { sub = { ja, en } } a small heading over the paragraphs
--               after it (up to the next one), left out when none of them
--               is shown; tabs.BG_SHOWN counts paragraphs, not headings
--   rulesTitle  the rules part's heading
--   groups      { { title = { ja, en } or nil, rows = { row } } }: the rules
--               under small headings (J-2); a row is { needs, cond, res,
--               option }: cond -> res, both { ja, en }; option = { id, key }:
--               {1} in them is that setting's label as the player chose it
--               (view.lua input.optionLabel); a group with no row shown goes
--   rules       a table view.lua adds under the rows (expected: the expected
--               speeds by decade, regions: what the cultural region changes)
--   top         what view.lua adds above the background (growth: the next
--               industry unlock and the town table, D-20261225-04)
--   live        which "now in this game" block view.lua adds (speed,
--               economy, era); nil for none
--   hints       { { needs, ja, en } }: one line each
--   features    { { id } }: the features the tab is about, listed last
--               with their state
local about = require "hummer_age_of_mobility::/features/aom_window/about.lua"
local rawBoost = require "hummer_age_of_mobility::/features/industry_upgrades/raw_boost.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"

local M = {}

-- The approved background paragraphs (id -> { ja, en }), nil when the file
-- is missing or broken: the tabs then show their own paragraphs only, and
-- the window still opens (tests: a missing file).
M.BACKGROUNDS_PATH = "hummer_age_of_mobility::/features/aom_window/backgrounds.lua"
function M.loadBackgrounds(path)
	local ok, m = pcall(require, path or M.BACKGROUNDS_PATH)
	if ok and type(m) == "table" and type(m.TEXTS) == "table" then return m end
	return nil
end
M.BACKGROUNDS = M.loadBackgrounds()

-- cond.tip: the condition's tooltip { ja, en } (kept apart from its text);
-- cond.tmpl: the result's text to fill from the steps when they allow
-- (view.lua boostPollution);
-- chips: a list the result shows as cargo icons and names instead of a text
-- (view.lua: "fresh" = this game's perishable cargo)
local function row(needs, cond, res, option, chips)
	local tip, tmpl = cond.tip, cond.tmpl
	if tip or tmpl then cond = { ja = cond.ja, en = cond.en } end
	return { needs = needs, cond = cond, res = res, option = option, tip = tip, tmpl = tmpl, chips = chips }
end

-- a row shown only while its features are on (view.lua: r.whenOn)
local function whenOn(r)
	r.whenOn = true
	return r
end

-- a row whose text takes the attraction's numbers ({2}..{4})
local function nums(r)
	r.nums = "attract"
	return r
end

-- a row whose text takes vehicle ageing's numbers from its model.rates
-- (view.lua agingNumbers): kind "cost" or "emissions"
local function agingNums(r, kind)
	r.nums = "aging_" .. kind
	return r
end

-- a row whose text takes numbers of a feature's own table ({1}..): fn
-- (called with the language) gives them (view.lua r.values), so the row follows a change of the table
local function values(r, fn)
	r.values = fn
	return r
end

-- the PCC exception's noise factor (vehicle_emissions/event.lua M.noise,
-- from model.lua M.EXCEPTIONS) for its row; "?" when it cannot be read
local function pccNoise(lang)
	local ok, ev = pcall(require, "hummer_age_of_mobility::/features/vehicle_emissions/event.lua")
	local f = ok and type(ev) == "table" and ev.noise() or nil
	return { f ~= nil and number.write(f, lang) or "?" }
end

-- the clean ship maintenance building's pollution and noise factor, which no
-- setting reaches (clean_maintenance/logic.lua CLEAN_FACTORS), for its row
local function cleanShipFactor(lang)
	local ok, cm = pcall(require, "hummer_age_of_mobility::/features/clean_maintenance/logic.lua")
	local f = ok and type(cm) == "table" and cm.CLEAN_FACTORS.emissions or nil
	-- the mark as in the settings' labels beside it: x in English only
	local mark = (lang == nil or lang == "en") and "x" or "×"
	return { f ~= nil and mark .. number.short(f, 2, lang) or "?" }
end

-- A raw industry's meat a year at each boost level (raw_boost.foodPerYear,
-- D-20261126-26): the industry table's food row takes its numbers from
-- here, so they follow the provisional factor as the section's do.
function M.rawMeatPerYear()
	local out = {}
	for lv = 1, #rawBoost.CAPACITY do out[lv] = rawBoost.foodPerYear(lv, "meat") end
	return out
end

-- How many background paragraphs a tab shows before base's fold ("N more"
-- opens the rest): the UI review A3 (2026-11-17), economy has eight. nil
-- for a tab: all shown. The number is open with 0c: change it here.
M.BG_SHOWN = { economy = 3 }
-- Tabs whose rule groups fold one by one, the first open (the UI review
-- 22: the pollution tab ran four to five screens); rulesGroup in a tab: the
-- group its table (rules) goes under.
M.GROUP_FOLD = { pollution = true, economy = true }
-- how many of those groups are open at first (two in the large window)
M.GROUP_OPEN = 2

-- the share of a rail passenger car's running costs on the wage index, in
-- percent (price_index/catalogue_price.lua, D-20261201-13), for its row
local function railPassShare()
	local ok, cp = pcall(require, "hummer_age_of_mobility::/features/price_index/catalogue_price.lua")
	local v = ok and type(cp) == "table" and cp.wageSharePercent() or nil
	return { v ~= nil and tostring(v) or "?" }
end

-- the share of the last 12 months' income the bank's four loan offers are
-- raised to, in percent (price_index/loans.lua, D-20261216-21), for its row
local function loanIncomeShare()
	local ok, ln = pcall(require, "hummer_age_of_mobility::/features/price_index/loans.lua")
	local v = ok and type(ln) == "table" and ln.incomeSharePercent() or nil
	return { v ~= nil and tostring(v) or "?" }
end

M.TABS = {
	{
		key = "speed",
		title = { ja = "期待速度と速達性", en = "Expected speed" },
		-- where each town's travel times go (values_view.trips)
		top = "speed",
		-- The table is designed (passenger_speed_xp/expected_speed.lua): car
		-- speeds and road limits were a reference when it was drawn up, not
		-- its source (D-20261116-30), so the text says what shaped it (when
		-- something becomes ordinary for most people) and never derives the
		-- expectation from the car.
		background = {
			{ sub = { ja = "時代とともに縮む「当たり前の時間」", en = "Shrinking 'normal' journey times" } },
			{
				needs = { "passenger_speed_xp" },
				ja = "人々が交通に期待する速さは、時代とともに変わっていきます。現代においては東海道新幹線で2時間半ほどの東京〜大阪も、1950年代には特急で7〜8時間かかり、それが普通の旅でした。旅人たちの「目的地に着くまでの当たり前の時間」が縮んでいくのは、ぜいたくであると同時に必然でもあります。運輸という世界が、コストとスピードの激しい競争に絶えずさらされてきたことの表れといえるでしょう。",
				en = "How fast people expect to travel changes with the times. London to Edinburgh, about four and a half hours by train today, took around seven in the 1950s, and that was an ordinary journey. That travellers' sense of a normal journey time keeps shrinking is a luxury and a necessity at once: a sign that transport has always been fiercely competitive on cost and speed.",
			},
			{ sub = { ja = "速さに報いる仕組み", en = "Rewarding speed" } },
			{ bg = "S-B1", needs = { "passenger_speed_xp" } },
			{ sub = { ja = "期待速度の決め方", en = "How the expected speed is set" } },
			{ bg = "S-B2", needs = { "passenger_speed_xp" } },
			{
				needs = { "passenger_speed_xp" },
				ja = "期待速度の表は、ゲームの中での旅客の期待速度の移り変わりです。新しい車や道路が庶民に普及して当たり前になる時期を考えて作り、登場する車両の時期、自家用車の速さ、道路の制限速度の移り変わりを参考にしました。",
				en = "The expected speed table shows how passengers' expected speed changes in the game. It was drawn up around when new cars and roads spread to ordinary people and became normal, taking the arrival of vehicles, car speeds and road speed limits over the years as a reference.",
			},
			-- express fares reward speed too, so they are told here, not in
			-- economy (D-20261126-18)
			{ sub = { ja = "特急料金", en = "Express fares" } },
			{
				needs = { "express_fare" },
				ja = "バニラの運賃は乗った距離で決まり、速さは関係ありません。速い車両や線路は高くつくので、鉄道を速くするほど収益が悪くなりがちでした。",
				en = "Vanilla fares follow the distance ridden, not the speed. Fast vehicles and track cost more, so speeding up a railway tended to hurt its profits.",
			},
			{ bg = "E-B6", needs = { "express_fare" } },
		},
		rulesTitle = { ja = "この MOD での決まり", en = "The rules in this mod" },
		-- {1}..{4}: passenger_speed_xp's tuning (view.lua: the transfer
		-- minutes, the months, the full ratio, the largest multiplier).
		-- What speed earns comes first, then what it is compared with, then
		-- the express fares (D-20261225-12)
		groups = {
			{ title = { ja = "旅客の速さと町の成長", en = "Trip speed and town growth" }, rows = {
				row({ "passenger_speed_xp" }, { ja = "期待速度より速く着く", en = "Beating the expected speed" },
					{ ja = "ほかの町から公共交通で来た旅客の速さ（町ごとに、直近{2}か月の平均）が期待速度より速いほど、着いた町がその旅客から得る経験値が増えます。期待速度の{3}倍の速さで、最大の×{4}になります。期待速度より遅くても、経験値は減りません", en = "The faster passengers from other towns arrive by public transport compared with the expected speed (each town's average over the last {2} months), the more town experience they give the town they arrive in: up to x{4}, reached at {3} times the expected speed. A town below the expected speed loses no experience" }),
				row({ "passenger_speed_xp" }, { ja = "速さの測り方", en = "How the speed is measured" },
					{ ja = "家から目的地までの速さで、歩く時間と待つ時間も入ります。乗り換えは1回ごとに{1}分を加算するので、直通のほうが速い扱いになります", en = "The speed is measured from home to destination, walking and waiting included. Each change adds {1} minutes to the trip, so a direct service counts as faster" }),
				row({ "passenger_speed_xp" }, { ja = "旅客の少ない町", en = "Towns with few passengers" },
					{ ja = "ほかの町から来る旅客が少ないと、経験値の増え方が弱まります", en = "With few passengers coming from other towns, the gain in experience is weaker" }),
			} },
			{ title = { ja = "期待速度", en = "The expected speed" }, rows = {
				row({ "passenger_speed_xp" }, { ja = "年代と文化圏による違い", en = "By decade and cultural region" },
					{ ja = "10年ごとに、その年代の値に変わります。上がる時期は北米がいちばん早く、欧州、日本と続き、最後はどの文化圏も同じ値になります", en = "Every ten years the expected speed changes to the new decade's value. It rises earliest in North America, then in Europe, then in Japan, and every cultural region ends on the same values" }),
			} },
			-- table = "express": the thresholds by decade under the rows
			-- (view.lua groupTables, D-20261201-12)
			{ title = { ja = "特急料金", en = "Express fares" }, table = "express", rows = {
				row({ "express_fare" }, { ja = "急行・特急・超特急の認定", en = "How lines are rated" },
					{ ja = "毎月、路線ごとに、走行時の平均速度を基準と比べます。対象は鉄道の路線です。地下鉄は含み、ライトレールの走る路線は含みません。設定「対象の路線」で、トラム・バスや船・飛行機にも広げられます", en = "Every month, each line's average running speed is compared with the thresholds. Railway lines are rated, metro included, but not lines with light rail. The \"Lines rated\" setting can add trams and buses, or ships and planes" }),
				row({ "express_fare" }, { ja = "走行時の平均速度", en = "The average running speed" },
					{ ja = "停留所の間の直線距離の合計を、1周の走行時間で割った速さです。停車時間は数えません。回り道の少ない線路ほど速くなります", en = "The total straight-line distance between the stops divided by the running time of a lap. Time at stops is not counted. The fewer detours the track makes, the higher this speed" }),
				row({ "express_fare" }, { ja = "急行", en = "Express" },
					{ ja = "急行の基準以上で、運賃が15%上がります", en = "At or above the express threshold, fares rise by 15%" }),
				row({ "express_fare" }, { ja = "特急", en = "Limited express" },
					{ ja = "特急の基準以上で、その年代の率だけ運賃が上がります。基準と率は時代とともに上がり、どの文化圏でも同じです（下の表）", en = "At or above the limited express threshold, fares rise by the decade's rate. The threshold and the rate rise with the times and are the same in every cultural region (the table below)" }),
				row({ "express_fare" }, { ja = "超特急（1981年から）", en = "Super express (from 1981)" },
					{ ja = "150 km/h 以上で、運賃が2倍になります。ライトレールを除く鉄道の路線だけです", en = "At 150 km/h or more, fares are doubled. Railway lines without light rail only" }),
				row({ "express_fare" }, { ja = "割増の掛かり方", en = "What the surcharge applies to" },
					{ ja = "乗客全員の運賃に掛かります。短い乗車の一律の額も、物価で上がった分も割増になります", en = "It applies to every passenger's fare, including the flat amount for short rides and the part added by rising prices" }),
			} },
		},
		rules = "expected",
		-- the expected speeds by decade under the expected speed's heading
		rulesGroup = 2,
		live = "speed",
		hints = {
			{ needs = { "passenger_speed_xp" }, ja = "期待速度を超えるには、地下鉄や高架で道路から離れた路線、速い都市間路線、乗り換えの少ない路線網を作りましょう。", en = "To get above the expected speed, build lines off the road (metro, elevated), fast intercity lines and networks with few changes." },
			{ needs = { "express_fare" }, ja = "路線ウィンドウで、走行時の平均速度と、急行や特急の認定まであと何 km/h かを確認できます。もう少しで届く路線は、速い車両に替えるか、線路の回り道を減らしましょう。", en = "The line window shows the average running speed and how many km/h are missing to be rated an express or a limited express. For a line that is almost there, switch to faster vehicles or cut the detours in its track." },
		},
		features = { { id = "passenger_speed_xp" }, { id = "express_fare" } },
	},
	{
		key = "pollution",
		title = { ja = "公害と産業", en = "Pollution and industry" },
		background = {
			{ sub = { ja = "時代とともに上がる公害の感度", en = "Sensitivity rising with the era" } },
			{
				needs = { "exposure_pollution_rating" },
				ja = "近代の運送業と製造業の歴史は、「公害との戦い」だったといっても過言ではないでしょう。ところがバニラでは、住民が公害をどれだけ気にするか（公害の感度）が1900年も現代も同じです。蒸気機関車が黒煙を上げて町の中を走っても、住民は20世紀の初めと21世紀とで同じ反応をするので、違和感がぬぐえませんでした。そこでこの MOD では、時代とともに住民の公害を見る目が厳しくなるようにしました。上がる量は、前の年代までに出た最新の公害対策を入れれば、1900年の対策なしの産業よりほとんど悪くならない範囲にしてあります。上がり方は、それぞれの文化圏の史実の公害問題を参考に変えていて、いちばん急に厳しくなるのは日本です。",
				en = "It is no exaggeration to say that the modern history of transport and manufacturing was a battle against pollution. Yet in vanilla, how much residents mind pollution (the pollution sensitivity) is the same in 1900 as today: a steam engine trailing black smoke through town draws the same reaction in the early 20th century as in the 21st, which never felt right. So in this mod residents grow stricter about pollution as the eras pass. The rise is little more than the newest control released in an earlier decade takes back, so an industry fitted with it is hardly worse than an untreated one of 1900. The curve differs by cultural region, after each region's own history of pollution, and steepens most sharply in Japan.",
			},
			{ sub = { ja = "産業の公害と育て方", en = "Industry pollution and growth" } },
			{ bg = "P-B2", needs = { "industry_upgrades" } },
			{ bg = "P-B1", needs = { "industry_auto_extend_off" } },
			{ sub = { ja = "車両と駅", en = "Vehicles and stations" } },
			{ bg = "P-B3", needs = { "vehicle_emissions", "station_emissions" } },
			{ sub = { ja = "そのほかの公害対策", en = "Other pollution measures" } },
			{ bg = "P-B6", needs = { "clean_maintenance", "clean_depot" } },
			{ bg = "P-B7", needs = { "greenify_off", "emission_factors" } },
		},
		rulesTitle = { ja = "この MOD での決まり", en = "The rules in this mod" },
		groups = {
			-- the reader's order (D-20261225-12): what lowers the rating and the
			-- control that answers it first (open), then the boost that raises
			-- pollution, the vehicles and the buildings, the industries last
			{ title = { ja = "公害の評価", en = "The pollution rating" }, rows = {
				row({ "exposure_pollution_rating" }, { ja = "町の公害の評価", en = "A town's pollution rating" },
					{ ja = "バニラと同じく、町の範囲の公害の総量が多いほど下がります", en = "As in vanilla, it falls as the total pollution over the town's area rises" }),
				row({ "exposure_pollution_rating" }, { ja = "住民の公害の感度", en = "Residents' pollution sensitivity" },
					{ ja = "感度が高いほど、同じ公害でも評価が下がります。1900年は現代の25%で、時代とともに段階的に上がり、北米と日本は2000年代、欧州は2010年代に現代の水準（バニラと同じ）に届きます。バニラの設定「評価感度」にも掛かります", en = "The higher it is, the more the same pollution lowers the rating. It is 25% of the modern level in 1900, rises in steps with the times, and reaches the modern level (vanilla's) in the 2000s in North America and Japan and in the 2010s in Europe. Vanilla's \"Ratings Sensitivity\" setting is multiplied by it" }),
			} },
			-- steps: the table of its levels first (view.lua stepTable), made from
			-- industry_upgrades' own STEPS, so the levels, years, cargo and
			-- effects follow the feature
			{ title = { ja = "産業の公害対策", en = "Industry pollution control" }, steps = "pollution", rows = {
				row({ "industry_upgrades" }, { ja = "公害対策の効き目", en = "What pollution control does" },
					{ ja = "産業ウィンドウの「公害対策」のセクションから付けます。そのレベルの貨物をすべて消費している間、産業の公害と騒音が下がります。貨物が途切れると、対策のない状態に戻ります", en = "Fit it in the industry window's \"Pollution control\" section. While the industry consumes all of the level's cargo, its pollution and noise are lower. When the cargo runs out, they return to their level without it" }),
				row({ "industry_upgrades" }, { ja = "付けられるレベル", en = "Levels that can be fitted" },
					{ ja = "1レベルずつ、その年までに出たレベルまで上げられます", en = "One level at a time, up to the highest level out by that year" }),
				row({ "industry_upgrades" }, { ja = "公害対策の費用", en = "What pollution control costs" },
					{ ja = "レベルを上げるたびに設置費が、毎月、産業の公害の大きさに比例した維持費がかかります", en = "A fitting cost for each level up, and a monthly upkeep that follows the industry's pollution" }),
				row({ "greenify_off" }, { ja = "バニラの「産業の緑化」", en = "Vanilla's \"industry greenify\"" },
					{ ja = "会社報酬から外れます", en = "Taken out of the company rewards" }),
			} },
			{ title = { ja = "増産", en = "Output boost" }, steps = "boost", rows = {
				row({ "industry_upgrades" }, { ja = "加工産業の増産", en = "Boost at a processing industry" },
					{ ja = "産業ウィンドウの「増産」のセクションから付けます。貨物を消費している間、表の割合だけ生産が増えます。貨物が途切れると元に戻ります", en = "Fit it in the industry window's \"Output boost\" section. While the industry consumes the boost's cargo, output rises by the table's share. When the cargo runs out, output is back to normal" }),
				row({ "industry_upgrades" }, { ja = "原料産業の増産", en = "Boost at a raw industry" },
					{ ja = "同じセクションから付けると、労働者の定員が増えます。取引量は要りません。食料を消費している間だけ効きます。直近2年に路線で着いた労働者が10人を超えると効き始め、定員の半分で最大になります。食料が途切れるか、労働者が10人に届かないと効きません", en = "Fitted in the same section, it adds places for workers and needs no trade volume. It works only while the industry consumes food. It starts to work with more than 10 workers arrived by line in the last two years and is full at half the capacity. Without food, or with fewer than 10 workers, it does not work" }),
				-- the meat a year by level from the implementation
				-- (raw_boost.foodPerYear, D-20261126-26; the factor of 3 is
				-- provisional), the same numbers the section shows
				row({ "industry_upgrades" }, { ja = "原料産業の食料", en = "Raw industries' food" },
					{ ja = "その産業が作らない食料のうち、どれか1種類で足ります。量は、肉ならレベル1〜7で年 " .. table.concat(M.rawMeatPerYear(), "・") .. " です。魚と野菜は肉の2倍、缶詰と飲料は半分の量です。2種類以上を届けると、どれも消費されますが、効き目は増えません。期限を過ぎて届くと、近くの町の「配達」の評価が下がります",
						en = "Any one food the industry does not make itself is enough. Meat: " .. table.concat(M.rawMeatPerYear(), ", ") .. " a year at levels 1 to 7. Fish and vegetables take twice as much as meat, canned food and beverages half. Deliver two or more and all of them are consumed, but the boost is no bigger. Food that arrives past its deadline lowers the delivery rating of a nearby town" }),
				-- the levels' capacities from raw_boost.CAPACITY (provisional numbers)
				row({ "industry_upgrades" }, { ja = "原料産業の労働者の定員", en = "Raw industries' worker capacity" },
					{ ja = "レベル1〜7で " .. table.concat(rawBoost.CAPACITY, "・") .. "人（バニラは " .. rawBoost.VANILLA_CAPACITY .. "人）",
						en = table.concat(rawBoost.CAPACITY, ", ") .. " at levels 1 to 7 (vanilla " .. rawBoost.VANILLA_CAPACITY .. ")" }),
				-- res: as written while the boost's steps carry no pollution factor;
				-- once they do, view.lua fills tmpl from them ({1} the first
				-- level's factor, {2} the last level, {3} its factor)
				row({ "industry_upgrades" }, { ja = "増産と公害", en = "Boost and pollution",
					tmpl = { ja = "公害も増えます。増産していないときに比べて、レベル1で ×{1}、レベル{2}で ×{3} です。公害対策の効き目は、増えた分にも及びます。原料産業では、労働者の人数に応じて、この値まで増えます", en = "Pollution rises too: compared with no boost, ×{1} at level 1 and ×{3} at level {2}. A fitted pollution control also works on the increase. At a raw industry, pollution rises up to these values with the number of workers" } },
					{ ja = "公害も増えます。増産していないときに比べて、レベル1で ×1.75、レベル7で ×12 です。公害対策の効き目は、増えた分にも及びます。原料産業では、労働者の人数に応じて、この値まで増えます", en = "Pollution rises too: compared with no boost, ×1.75 at level 1 and ×12 at level 7. A fitted pollution control also works on the increase. At a raw industry, pollution rises up to these values with the number of workers" }),
				row({ "industry_upgrades" }, { ja = "増産の費用", en = "What the boost costs" },
					{ ja = "設置費も維持費も、産業の生産能力に比例します。維持費は、増えた産物をバニラの運賃で2 km運んだ収入の4割です", en = "Both the fitting cost and the upkeep follow the industry's capacity. The upkeep is 40% of what the extra output would earn carried 2 km at vanilla's fare" }),
				row({ "industry_upgrades" }, { ja = "加工産業の増産のレベルと取引量", en = "Boost levels and trade volume at a processing industry" },
					{ ja = "産物を出荷すると、取引量がたまります。必要取引量までたまると、それを使って1レベル上げられます。それ以上はたまらず、次のレベルが出る年まではたまりません。必要取引量はレベルが上がるほど多くなり、「増産」のセクションで確認できます。レベルを下げても、使った取引量は戻りません", en = "Shipping the industry's output builds up trade volume. Once it reaches the required volume, you can spend it to go up one level. It builds up no further than that, and not at all until the year the next level is out. The required volume grows with each level and is shown in the \"Output boost\" section. Going down a level does not give back the volume spent" }),
			} },
			{ title = { ja = "在庫の増強", en = "Storage" }, rows = {
				row({ "industry_upgrades" }, { ja = "在庫の増強", en = "Storage" },
					{ ja = "産業ウィンドウの「在庫の増強」のセクションから付けます。レベル1・2・3で、産業のすべての在庫が50%・100%・150%増えます。貨物も取引量も要りません。設置費は、そのレベルの維持費の2年分です。毎月の維持費は、生産能力に比例します", en = "Fit it in the industry window's \"Storage\" section. Levels 1, 2 and 3 enlarge all of the industry's stocks by 50%, 100% and 150%. It needs neither cargo nor trade volume. The fitting cost is two years of the level's upkeep; the monthly upkeep follows the capacity" }),
			} },
			{ title = { ja = "車両と駅の公害", en = "Pollution from vehicles and stations" }, rows = {
				row({ "vehicle_emissions" }, { ja = "車両の駆動方式と年式", en = "Vehicles' drive and year" },
					{ ja = "陸の車両では、公害は蒸気がいちばん多く、次が内燃機関（ガソリン・ディーゼル）で、電気ではほとんど出ません。同じ方式なら、新しい車両ほど、乗る人数あたりの公害と騒音が減ります（全体の倍率 {1}）", en = "Among land vehicles, steam pollutes the most, then combustion (petrol and diesel), and electric vehicles hardly at all. Within a drive, the newer the vehicle, the less pollution and noise per passenger (overall {1})" }, { "vehicle_emissions", "scale" }),
				row({ "vehicle_emissions" }, { ja = "道路の内燃機関の車両", en = "Road combustion vehicles" },
					{ ja = "欧州では、1990・2000・2010年代に登場する車両から、排ガスが少なくなります。北米と日本では、それより10年早く始まります。ディーゼル列車では遅く始まり、減る量も少しです。使っている車両の排ガスは、買い替えないと減りません", en = "In Europe, exhaust falls with vehicles introduced in the 1990s, 2000s and 2010s; in North America and Japan it starts ten years earlier. Diesel trains start later and fall less. The exhaust of a vehicle you already run does not fall until you replace it" }),
				row({ "vehicle_emissions" }, { ja = "道路・トラム・鉄道の車両の騒音", en = "Noise of road, tram and rail vehicles" },
					{ ja = "電気と内燃機関の車両は、1970・1990・2010年代に登場する車両から静かになります", en = "Electric and combustion vehicles get quieter with those introduced in the 1970s, 1990s and 2010s" }),
				row({ "vehicle_emissions" }, { ja = "バラ積みの貨車とダンプの粉じん", en = "Dust from open bulk wagons and dump trucks" },
					{ ja = "止まっていても粉じん（公害）を出します。1990年代に登場する車両から少なくなり、2010年代以降の車両ではほとんど出ません。穀物やセメント専用の貨車は軽めで、有蓋車など、ほかの貨車からは出ません。設定「バラ積みの粉じん」で変えられます", en = "They raise dust (pollution) even when standing. Those introduced from the 1990s raise less, and those from the 2010s almost none. Wagons made for grain or cement only raise less dust; other wagons, such as box wagons, raise none. The \"Bulk load dust\" setting changes this" }),
				-- D-20261130-10: on top of the era's noise ({1}: the factor)
				values(row({ "vehicle_emissions" }, { ja = "PCC 型のトラム（ピッツバーグ鉄道 1643形・Toronto PCC A-7・タトラ T4）", en = "PCC-type trams (Pittsburgh PCC 1643, Toronto PCC A-7, Tatra T4)" },
					{ ja = "騒音がさらに ×{1} になります", en = "Their noise is a further x{1}" }), pccNoise),
				row({ "station_emissions" }, { ja = "駅・停留所・ターミナル", en = "Stations, stops and terminals" },
					{ ja = "建物とホームの公害はバニラの {1} で、騒音も小さくなります", en = "The pollution of their buildings and platforms is {1} compared with vanilla, and their noise is lower too" }, { "station_emissions", "pollution" }),
			} },
			{ title = { ja = "低公害型の設備", en = "Clean buildings" }, rows = {
				-- road and rail stand in a wood and follow the setting; the
				-- ship's keeps its factor (D-20261227-06)
				row({ "clean_maintenance" }, { ja = "低公害型のメンテナンス設備（道路・鉄道）", en = "Clean maintenance buildings (road, rail)" },
					{ ja = "1970年から、建設メニューで標準型の隣にある低公害型（緑の葉のバッジ）を建てられます。建物は75m四方の敷地の中央にあり、周りを森が囲みます。公害と騒音は標準型の {1} で、森が周りの公害も少し減らします。維持費は高くなります", en = "From 1970, a clean type, marked with a green leaf, can be built next to the standard one in the build menu. It stands in the middle of a 75 m by 75 m site, surrounded by trees. Its pollution and noise are {1} compared with the standard type, and the trees also reduce nearby pollution a little. Its upkeep is higher" }, { "clean_maintenance", "emissions" }),
				values(row({ "clean_maintenance" }, { ja = "低公害型のメンテナンス設備（船）", en = "Clean maintenance building (ships)" },
					{ ja = "1970年から低公害型（緑の葉のバッジ）を建てられます。公害と騒音は標準型の {1} で、維持費は高くなります", en = "From 1970, a clean type, marked with a green leaf, can be built. Its pollution and noise are {1} compared with the standard type, and its upkeep is higher" }), cleanShipFactor),
				row({ "clean_depot" }, { ja = "低公害型の車庫", en = "Clean depots" },
					{ ja = "1970年から、低公害型を建てられます。公害と騒音は標準型の {1} で、維持費は高くなります", en = "From 1970, a clean type can be built. Its pollution and noise are {1} compared with the standard type, and its upkeep is higher" }, { "clean_depot", "emissions" }),
			} },
			{ title = { ja = "産業の拡張・閉鎖・誘致", en = "Growing, closing and attracting industries" }, rows = {
				-- the speed as chosen ({1}); "Stop" (value 0) has a line of its
				-- own (option.alt, view.lua) (D-20261118-23)
				row({ "industry_auto_extend_off" }, { ja = "産業の自動拡張", en = "Industries extending by themselves" },
					{ ja = "設定の間隔（今は「{1}」）ごとに、確率で1レベル上がります。よく運ばれる産業ほど、上がりやすくなります", en = "At each interval of the setting (now \"{1}\"), an industry may go up a level by chance. The better it is served, the likelier it is" },
					{ "industry_auto_extend_off", "speed", alt = { value = 0, res = { ja = "設定で「止める」にしているので、自動では拡張しません。育てるのは増産と在庫の増強です", en = "Set to \"Stop\": industries do not extend on their own; they grow through the output boost and storage" } } }),
				row({ "industry_closure" }, { ja = "産業の閉鎖", en = "Closing an industry" },
					{ ja = "産業ウィンドウから、費用を払って産業を撤去できます。費用は産業のレベルと物価指数に比例し、誘致よりかなり高くなります", en = "You can pay to remove an industry from its industry window. The cost follows the industry's level and the price index, and is much higher than attracting one" }),
				-- nums: {2} {3} the wait's days and {4} the next attraction's
				-- years, as the dialog shows them in this game's calendar
				-- (view.attractNumbers)
				nums(row({ "industry_closure" }, { ja = "産業の誘致", en = "Attracting an industry" },
					{ ja = "建設メニューのパーク（トロフィー）の「資源調査」（原料の産業）か「産業の誘致」（加工の産業）のタブで産業を選び、地図で町をクリックします。費用を払うと、{2}〜{3} 日ほどで町の外れに建ちます。建たなかったときは、費用が戻ります。申し込めるのは1件ずつです", en = "Pick the industry in the build menu under \"Perks\", in the \"Prospecting\" tab (raw industries) or the \"Industry attraction\" tab (processing industries), and click a town on the map. Pay the cost and it is built on the edge of town in about {2}–{3} days. If it cannot be built, the cost is refunded. Only one can be under way at a time" })),
				row({ "industry_closure" }, { ja = "誘致できる産業", en = "Industries that can be attracted" },
					{ ja = "もうマップにある種類か、産物の需要か使い道がある種類です。「町のピラミッドで産業を解禁」がオンなら、解禁された種類だけになります。選べない種類には、理由が出ます", en = "Types already on the map, or whose output the map has a demand or a use for. With \"Industries unlocked by the town pyramid\" on, unlocked types only. A type that cannot be picked shows the reason" }),
				nums(row({ "industry_closure" }, { ja = "次の誘致", en = "The next attraction" },
					{ ja = "誘致した産業が建ってから {4} 年たつと、次を誘致できます。その産業から生産能力の {1} 年分を運び出すと、それより早く誘致できます。運び出した量には、増産やブースターで増えた分も数えます", en = "The next industry can be attracted {4} years after the last one attracted was built, or sooner once {1} years of its capacity have been shipped from it. Output added by the output boost or a vanilla booster counts too" }, { "industry_closure", "attract_ship_years" })),
				-- the right side follows industry_closure's switch: without the
				-- attraction there is no Prospecting tab to point at
				row({ "prospecting_off" }, { ja = "バニラの資源調査", en = "Vanilla's prospecting" },
					{ ja = "会社報酬から外れます。原料の産業は、費用を払って誘致できます", en = "Taken out of the company rewards. Raw industries can be attracted for money" },
					{ "industry_closure", "enabled", alt = { value = false, res = { ja = "なくします。原料の産業は、バニラが自然に出すものだけになります", en = "Gone; the only new raw industries are the ones vanilla places by itself" } } }),
			} },
		},
		hints = {
			-- each says what doing it brings (D-20261126, the shape of the
			-- electrification hint); the depot and the maintenance building
			-- share one, shown whatever their settings (a hint, not a rule:
			-- D-20261126, 「ヒントなんで出しちゃってOKです」)
			{ needs = { "industry_upgrades" }, ja = "産業ウィンドウの「公害対策」のセクションで、1910年からその産業の公害を減らせます。増産すると公害も増えるので、町の近くの産業では、公害対策も一緒に進めましょう。", en = "The industry window's \"Pollution control\" section cuts that industry's pollution, from 1910 on. A boost raises pollution too, so at industries near a town, raise pollution control along with it." },
			{ needs = { "vehicle_emissions" }, ja = "町の中を通る路線は、電化すると公害が減ります。古いバラ積みの貨車は粉じんを出すので、積み下ろしは町から離れた駅でしましょう。", en = "Lines through town pollute less once electrified. Old open bulk wagons raise dust, so load and unload them at stations away from town." },
			{ ja = "町の中の車庫は、1970年から建てられる低公害型にすると、公害と騒音が減ります。道路と鉄道のメンテナンス設備の低公害型は75m四方の敷地が要るので、町の近くに場所を空けておきましょう。", en = "Depots in town make less pollution and noise as the clean type, available from 1970. The clean type of the road and rail maintenance buildings needs a 75 m by 75 m site, so keep some room for it near the town." },
			{ needs = { "industry_closure" }, ja = "要らなくなった産業は、産業ウィンドウから閉鎖できます。誘致した産業から産物を運び出すと、次の誘致が早まります。", en = "An industry you no longer need can be closed from its industry window. Ship the output of the industry you attracted, and the next attraction comes sooner." },
		},
		-- trade_record is not listed: it only records, and this window shows
		-- no per-industry values (D-20261117-19 J-10)
		features = {
			{ id = "exposure_pollution_rating" }, { id = "clean_maintenance" }, { id = "vehicle_emissions" },
			{ id = "station_emissions" }, { id = "cleaning_plant_off" },
			{ id = "clean_depot" },
			{ id = "industry_auto_extend_off" }, { id = "industry_closure" }, { id = "prospecting_off" }, { id = "greenify_off" },
			{ id = "industry_upgrades" }, { id = "emission_factors" },
		},
	},
	{
		key = "growth",
		title = { ja = "町の成長", en = "Town growth" },
		-- G-W1 says the vanilla delay and waiting ratings stay: the old second
		-- paragraph that said it again is gone (D-20261117-24, the plan's G-W2)
		background = {
			{ sub = { ja = "速さで育つ町", en = "Towns that grow with speed" } },
			{ bg = "G-W1" },
			{ sub = { ja = "人口ではなく貨物で育つ", en = "Growth by cargo, not population" } },
			{ bg = "G-B1", needs = { "prosperity_xp" } },
		},
		rulesTitle = { ja = "この MOD での決まり", en = "The rules in this mod" },
		groups = {
			-- the reader's order (D-20261225-12): what makes a town grow, what
			-- this mod adds to it, the cargo that is worth hurrying, and what
			-- decides the demands; one row tells one thing the player can act on
			{ title = { ja = "町の育ち方（バニラと同じ）", en = "How towns grow (as in vanilla)" }, rows = {
				row(nil, { ja = "町の権限と成長", en = "A town's authority and growth" },
					{ ja = "6つの評価のうち、いちばん低いものが町の権限になります。権限が高く、届ける貨物と旅客が多いほど、町は速く育ちます。どれか1つでも最低の「劣」だと、成長が止まります", en = "The lowest of the six ratings is the town's authority. The higher the authority and the more cargo and passengers you deliver, the faster the town grows. A single \"very poor\" rating stops its growth" }),
			} },
			{ title = { ja = "この MOD で町の成長に加わるもの", en = "What this mod adds to town growth" }, rows = {
				row({ "passenger_speed_xp" }, { ja = "速達性", en = "Fast trips" },
					{ ja = "ほかの町から来る旅客が期待速度より速く着くほど、町の経験値が増えます（「期待速度と速達性」）", en = "The faster passengers from other towns arrive compared with the expected speed, the more town experience they give (see the \"Expected speed\" tab)" }),
				row({ "prosperity_xp" }, { ja = "豊かさ（Lv12 以上の町）", en = "Prosperity (towns of level 12 and up)" },
					{ ja = "町が需要している貨物のうち、安定して届く種類が多いほど、公共交通で着いた旅客から町が得る経験値が増えます。全種類で最大の×1.5です。3か月続けて毎月届き、平均で需要の半分以上が届いていれば、安定して届く種類に数えます", en = "The more types of demanded cargo arrive steadily, the more town experience the town gains from passengers arriving by public transport: up to x1.5 with all of them. A type arrives steadily when it has come every month for 3 months running and met on average at least half the demand" }),
				row({ "exposure_pollution_rating" }, { ja = "公害の評価", en = "The pollution rating" },
					{ ja = "住民の公害の感度が時代とともに上がるので、同じ公害でも評価が下がりやすくなります（「公害と産業」）", en = "Residents grow more sensitive to pollution with the times, so the same pollution lowers the rating more easily (see the \"Pollution and industry\" tab)" }),
			} },
			{ title = { ja = "生鮮貨物", en = "Perishable cargo" }, rows = {
				-- res: this game's perishable cargo as icons and names (view.lua
				-- freshChips), first, so that the rows after it have a subject
				row({ "cargo_freshness" }, { ja = "生鮮貨物（期限の短い貨物）", en = "Perishable cargo (with a short deadline)" }, nil, nil, "fresh"),
				row({ "cargo_freshness" }, { ja = "町へ早く届ける", en = "Reaching a town quickly" },
					{ ja = "車両に積んでから町に届くまでが短いほど、運賃と町の経験値が増えます。期限の半分以上を残して届くと最大の×1.3、残りが少ないほど下がります（初期設定）。駅で待った時間は数えません。期限に遅れると割増は付かず、バニラと同じく町の「配達」の評価が下がります", en = "The sooner perishable cargo reaches a town after loading, the higher the fare and the more town experience. With half or more of the deadline left it is at its best, x1.3, and it falls as less is left (default settings). Waiting at the station does not count. Late cargo earns no surcharge and, as in vanilla, lowers the town's delivery rating" }),
				-- only while strawberries are on: off, the map has none
				whenOn(row({ "strawberries" }, { ja = "いちごの期限", en = "Strawberries' deadline" },
					{ ja = "肉の期限の半分です", en = "Half of meat's" })),
				row({ "cargo_freshness" }, { ja = "割増と経験値の付く個数", en = "How many items earn the surcharge and experience" },
					{ ja = "町と品目ごとに、直近12か月の需要の量までです", en = "For each town and cargo type, up to the demand over the last 12 months" }),
			} },
			{ title = { ja = "需要と産業の解禁", en = "Demands and unlocking industries" }, rows = {
				row({ "late_level_demands" }, { ja = "Lv12 以降の需要", en = "Demands from level 12 on" },
					{ ja = "バニラでは Lv11 で止まる需要の枠が、そのあとも2レベルごと（初期設定）に1つずつ増えます。町の需要に、マップの気候の貨物が全種類入るか、設定「止めるレベル」に届くと、増えなくなります", en = "The demand slots, which stop at level 11 in vanilla, go on growing by one every 2 levels (default setting). They stop when the town demands every cargo type of the map's climate, or at the \"Last level\" setting" }),
				-- industry_unlock (D-20261129-02): the rule in one place, the
				-- values are the tab's top (values_view.unlock); both rows only
				-- while it is on: off, vanilla's demands and industries apply
				whenOn(row({ "industry_unlock" }, { ja = "町のピラミッド", en = "The town pyramid" },
					{ ja = "町をレベルの高い順に並べ、上から1番目、2番目…の町がそれぞれ必要なレベルに届くと、加工の回数の少ない貨物から1つずつ解禁され、その産業が地図に現れます。車両は最後です。大きな町が1つあるだけでは進みません。必要なレベルは、このタブの上で確認できます", en = "Towns are ranked by level. When the first, the second and each further town from the top reaches the level it needs, cargo is unlocked one type at a time, starting with those that need the fewest processing steps, and its industries appear on the map. Vehicles come last. One big town alone is not enough. The levels needed are shown at the top of this tab" })),
				whenOn(row({ "industry_unlock" }, { ja = "解禁された貨物の需要", en = "Demand for unlocked cargo" },
					{ ja = "需要の枠に空きのある町の需要に加わります。町のレベルが上がって枠が空いても、新しく加わる解禁済みの貨物が無ければ、需要の種類は増えません", en = "It is added to the demands of towns with a free demand slot. If a town levels up and gains a slot but there is no newly unlocked cargo to add, it demands no more types than before" })),
			} },
		},
		top = "growth",
		hints = {
			-- the town table at the top is there whatever is on: no needs
			{ ja = "町がなかなか育たないときは、上の「町ごとの値」の表でいちばん低い評価を確認し、それを先に上げましょう。", en = "When a town is slow to grow, find its lowest rating in the \"Town by town\" table above and raise that one first." },
			{ needs = { "prosperity_xp" }, ja = "町ウィンドウで、まだ安定して届いていない貨物を確認できます。その貨物を届けると、豊かさが上がります。", en = "The town window shows which cargo does not arrive steadily yet. Deliver it and prosperity rises." },
		},
		features = {
			{ id = "exposure_pollution_rating" }, { id = "late_level_demands" }, { id = "industry_unlock" }, { id = "passenger_speed_xp" },
			{ id = "prosperity_xp" }, { id = "cargo_freshness" },
		},
	},
	{
		key = "economy",
		title = { ja = "経済", en = "Economy" },
		-- the order and the three shown first (tabs.BG_SHOWN) are 0c's:
		-- the tab's core first,
		-- money losing its value and wages outgrowing prices
		background = {
			{ sub = { ja = "インフレと人件費", en = "Inflation and wages" } },
			{ bg = "E-B7", needs = { "price_index", "rank_fare_off" } },
			{ bg = "E-B1", needs = { "price_index" } },
			{ bg = "E-B2", needs = { "price_index" } },
			{ sub = { ja = "運賃", en = "Fares" } },
			{ bg = "E-B3", needs = { "city_flat_fare" } },
			{ bg = "E-B9", needs = { "cargo_base_fare" } },
			{ sub = { ja = "車両の経年劣化", en = "Vehicle ageing" } },
			{ bg = "E-B4", needs = { "vehicle_aging", "vehicle_lifespans" } },
			-- the ship rework's paragraph (aom-text's draft E-B8, placed in
			-- economy for now: running cost per unit carried; aom-ui decides
			-- whether ships get a tab of their own)
			{ sub = { ja = "船と港", en = "Ships and ports" } },
			{ bg = "E-B8", needs = { "ship_rework" } },
		},
		rulesTitle = { ja = "この MOD での決まり", en = "The rules in this mod" },
		groups = {
			-- the reader's order (D-20261225-12): why the money goes down and what
			-- to do about it first, the index behind it last; one row tells one
			-- thing the player can act on
			{ title = { ja = "費用", en = "Costs" }, rows = {
				row({ "price_index" }, { ja = "車両1台ごとの乗務員の固定費", en = "Each vehicle's crew cost" },
					{ ja = "年{1} × 人件費指数（インフレ「普通」で年2.5%ずつ上がります）を、毎月に分けて請求します。バス・トラックは0.4倍、トラムは0.7倍です。停車中も、車庫の中でもかかります", en = "{1} a year x the wage index (up 2.5% a year at \"Normal\" inflation), billed in monthly parts. Buses and trucks pay x0.4, trams x0.7. It is charged even while a vehicle is stopped or in the depot" }, { "price_index", "fixed_cost" }),
				-- D-20261201-13: {1} the wage share in percent from the model (railPassShare)
				values(row({ "price_index" }, { ja = "客車と動力分散方式の車両", en = "Passenger wagons and multiple units" },
					{ ja = "運行費と整備費の{1}%は、物価指数より速く上がる人件費指数で上がります。ライトレールは含みません", en = "{1}% of the running and maintenance costs rise with the wage index, which grows faster than prices. Light rail is not included" }), railPassShare),
				row({ "price_index" }, { ja = "線路と道路の建設", en = "Building tracks and roads" },
					{ ja = "プレビューに出るのは、物価が上がる前の額です。値上がりした分は、建てた直後に請求されます。橋とトンネルも同じです", en = "The preview shows the amount at 1900 prices. The difference is billed right after you build. Bridges and tunnels work the same way" }),
			} },
			{ title = { ja = "運賃", en = "Fares" }, rows = {
				row({ "rank_fare_off" }, { ja = "会社のランクと運賃", en = "Company rank and fares" },
					{ ja = "バニラと違い、ランクが上がっても運賃は下がりません", en = "Unlike in vanilla, fares do not fall when the rank rises" }),
				row({ "city_flat_fare" }, { ja = "旅客の運賃", en = "Passenger fares" },
					{ ja = "最低距離（{1}）までの乗車は一律の額、それより長い乗車はバニラと同じく距離に比例します", en = "A ride up to the minimum distance ({1}) pays one flat amount; a longer ride pays by distance, as in vanilla" }, { "city_flat_fare", "min_distance" }),
				row({ "city_flat_fare" }, { ja = "乗り換え", en = "Changes" },
					{ ja = "旅客は、乗り換えるたびに運賃を払います", en = "Passengers pay a fare again each time they change" }),
				row({ "cargo_base_fare" }, { ja = "貨物の運賃", en = "Cargo fares" },
					{ ja = "距離に比例する運賃に、1個ごとの基本料金（{1}分）が加わります。倉庫で積み替えても、基本料金は1回です", en = "A base charge for each item, worth {1} of distance, is added to the fare by distance. Even through a warehouse, the base charge is paid once" }, { "cargo_base_fare", "amount" }),
				row({ "cargo_freshness" }, { ja = "生鮮貨物", en = "Perishable cargo" },
					{ ja = "積み込んでから町に届くまでが短いほど、運賃が高くなります（最大{1}）。くわしくは「町の成長」のタブにあります", en = "The sooner perishable cargo reaches a town after loading, the higher the fare (up to {1}). See the \"Town growth\" tab for details" }, { "cargo_freshness", "fare_max" }),
			} },
			{ title = { ja = "車両の経年劣化と耐用年数", en = "Vehicle ageing and lifespans" }, rows = {
				-- the numbers from vehicle_aging's model.rates (D-20261215-07,
				-- view.lua agingNumbers): cost {1} a year's rise, {2} / {3} the
				-- scale after 10 / 20 years; emissions {1} pollution's years, {2}
				-- its maximum, {3} noise's years, {4} its maximum
				agingNums(row({ "vehicle_aging" }, { ja = "耐用年数を過ぎた車両の運行費", en = "Running cost past the lifespan" },
					{ ja = "1年ごとに、元の運行費の{1}ずつ増えます（10年で{2}、20年で{3}）。上限はありません。買い替えると元に戻ります", en = "Goes up by {1} of the base running cost each year ({2} after 10 years, {3} after 20), with no limit. Replacing the vehicle resets it" }), "cost"),
				agingNums(row({ "vehicle_aging" }, { ja = "耐用年数を過ぎた車両の公害と騒音", en = "Pollution and noise past the lifespan" },
					{ ja = "公害は{1}で{2}、騒音は{3}で{4}まで増え、そこで止まります", en = "Pollution grows to {2} over {1} and noise to {4} over {3}, and both stay there" }), "emissions"),
				row({ "vehicle_aging" }, { ja = "列車とトラムの経年劣化", en = "Ageing of trains and trams" },
					{ ja = "動力のある車両の年数だけで決まります。機関車をすべて買い替えれば、客車や貨車が古いままでも元に戻ります", en = "Follows the age of the powered vehicles only. Replace all the locomotives and it resets, even if the coaches and wagons are old" }),
				-- "at least": a vehicle with a longer vanilla lifespan keeps it
				row({ "vehicle_lifespans" }, { ja = "鉄道の車両と、トラムの動力のない車両の耐用年数", en = "Lifespan of rail vehicles and unpowered tram cars" },
					{ ja = "最低{1}です", en = "At least {1}" }, { "vehicle_lifespans", "rail_years" }),
				row({ "vehicle_lifespans" }, { ja = "船・飛行機・バスとトラックの耐用年数", en = "Lifespan of ships, planes, buses and trucks" },
					{ ja = "船は最低30年、飛行機は最低25年、バスとトラックは最低15年です", en = "At least 30 years for ships, 25 for planes, 15 for buses and trucks" }),
			} },
			{ title = { ja = "物価", en = "Prices" }, rows = {
				row({ "price_index" }, { ja = "物価指数", en = "The price index" },
					{ ja = "インフレ「普通」で年1.5%ずつ上がり、2020年には1900年の約6倍になります。運賃と貨物の収入、建設費、維持費、車両の値段・売却額・運行費・整備費、融資の額に掛かります", en = "Rises 1.5% a year at \"Normal\" inflation, to about six times its 1900 level by 2020. It applies to fares and freight income, construction, upkeep, vehicles' purchase and sale prices, running and maintenance costs, and loan amounts" }),
				-- D-20261216-21: {1} the income share in percent from loans.lua (loanIncomeShare)
				values(row({ "price_index" }, { ja = "銀行の融資", en = "Bank loans" },
					{ ja = "オファーの額は、物価指数に合わせて上がります。収入の多い会社ではさらに上がり、4種類（$〜$$$$）を1つずつ借りると、合計が直近12か月の運賃と貨物の収入のおよそ{1}%になります", en = "The offers rise with the price index. For a company with a large income they rise further: one of each of the four kinds ($ to $$$$) adds up to about {1}% of the last 12 months' fare and freight income" }), loanIncomeShare),
				row({ "price_index" }, { ja = "ゲームプレイ設定の「インフレ」", en = "The \"Inflation\" gameplay setting" },
					{ ja = "物価と人件費の上がる速さを決めます。「なし」では、どちらも上がりません。難易度を選ぶと、それに合わせて決まります", en = "Sets how fast prices and wages rise. With \"None\", neither rises. Choosing a difficulty sets it too" }),
			} },
			-- last, so that the rows above keep their numbers (the keys of
			-- their translations)
			{ title = { ja = "船と港", en = "Ships and ports" }, rows = {
				row({ "ship_rework" }, { ja = "船の運行費", en = "Ships' running costs" },
					{ ja = "速い船ほど高く、大きい船ほど運ぶ量あたりでは安くなります", en = "Faster ships cost more to run; bigger ships cost less per unit carried" }),
				row({ "ship_rework" }, { ja = "漁場", en = "Fishing grounds" },
					{ ja = "小型船だけが着けます", en = "Only small ships can use them" }),
			} },
		},
		live = "economy",
		hints = {
			-- the bills are journal entries per carrier (price_index/bill.lua):
			-- vanilla's line window and per-line balances (UI Overhaul's line
			-- manager among them) never see them. The statistics tab's line
			-- tables take the crew and the ageing off (stats.lua M.lineRow)
			{ needs = { "price_index", "vehicle_aging" }, ja = "この MOD の上乗せの費用は、バニラの路線ごとの収支には入りません。乗務員の固定費と経年劣化を引いた収支は、「統計」タブの路線の表で見られます。", en = "This mod's added costs are not in vanilla's balance of a line. The line tables on the \"Statistics\" tab show the balance after crew cost and ageing." },
			{ needs = { "price_index" }, ja = "乗務員の固定費は1台ごとにかかります。大きな車両や長い列車でまとめて運ぶと、割安になります。使わない車両は売りましょう。", en = "The crew cost is charged per vehicle, so carrying more at once in large vehicles or long trains works out cheaper. Sell the vehicles you do not use." },
			{ needs = { "vehicle_aging" }, ja = "耐用年数を過ぎた車両の運行費は、上がり続けます。車両ウィンドウの「経年劣化」のセクションで今の上乗せを見て、買い替えましょう。", en = "The running cost of a vehicle past its lifespan keeps rising. See the surcharge now in the vehicle window's \"Ageing\" section, and replace the vehicle." },
		},
		features = {
			{ id = "price_index" }, { id = "city_flat_fare" }, { id = "cargo_base_fare" }, { id = "cargo_freshness" },
			{ id = "rank_fare_off" }, { id = "vehicle_aging" }, { id = "vehicle_lifespans" },
			{ id = "ship_rework" },
		},
	},
	{
		key = "era",
		title = { ja = "時代と文化圏", en = "Era & region" },
		-- the heritage train's choice while it waits (view.lua top.era)
		top = "era",
		background = {
			{ sub = { ja = "移り変わる当たり前", en = "Changing norms" } },
			{
				ja = "1900年から2030年代までの間に、人の暮らしと交通の当たり前は大きく変わります。",
				en = "Between 1900 and the 2030s, everyday life and what counts as normal transport change a lot.",
			},
			{ bg = "R-B1", needs = { "era_and_region" } },
			{ sub = { ja = "時代紹介", en = "Era introductions" } },
			{ bg = "R-B2", needs = { "era_and_region" } },
		},
		rulesTitle = { ja = "この MOD での決まり", en = "The rules in this mod" },
		groups = {
			{ rows = {
				row({ "era_and_region" }, { ja = "文化圏", en = "The cultural region" },
					{ ja = "欧州・北米・日本のどれかが、セーブの始めに決まります。設定「文化圏」で選べ、「自動」ではマップの町の名前から決まります。文化圏による違いは、下の表のとおりです", en = "Europe, North America or Japan is decided when the save starts. You can choose it with the \"Cultural region\" setting; with \"Auto\" it is decided from the names of the map's towns. The table below shows what differs by region" }),
				row({ "era_and_region" }, { ja = "時代紹介", en = "Era introductions" },
					{ ja = "新しい年代になるたびに、その年代の時代紹介が開きます。開くか、通知だけにするか、出さないかは、設定「時代紹介の出し方」で選べます。これまでの年代の紹介は、このタブの年代のボタンで開けます", en = "At the start of each new decade, its era introduction opens. The \"Era introductions\" setting chooses whether it opens, only notifies you, or does not appear. Earlier decades' introductions can be opened with the decade buttons on this tab" }),
			} },
		},
		rules = "regions",
		live = "era",
		hints = {
			{ needs = { "era_and_region" }, ja = "新しい年代の時代紹介が開いたら、期待速度・公害の感度・急行と特急の基準がどう変わるかを見て、路線と車両を見直しましょう。", en = "When a new decade's introduction opens, check how the expected speed, the pollution sensitivity and the express and limited express thresholds change, and review your lines and vehicles." },
		},
		features = { { id = "era_and_region" } },
	},
}

-- what lowers a rating in vanilla (keys as view.RATINGS): the last line of
-- the town table's tooltip on a rating (values_view.lua towns), where the
-- player looks at a low one (D-20261225-06). Noise and pollution are not
-- here: "lowered by the town's noise" tells no cause
M.RATING_LOWERS = {
	urban_care = { ja = "町の幹線を断つ・建物を撤去する", en = "Cutting the town's main roads, removing buildings" },
	traffic_congestion = { ja = "町の道路の渋滞", en = "Congested town roads" },
	people_happiness = { ja = "遅れと、駅での2分を超える待ち", en = "Delays and waits over two minutes at stops" },
	cargo_delivery = { ja = "期限に遅れた貨物の割合", en = "The share of cargo delivered late" },
}

-- the rows of the era tab's table (rules = "regions"): what the cultural
-- region changes, each with the feature it is about (in the index)
M.REGION_ROWS = {
	{ needs = "passenger_speed_xp", what = { ja = "期待速度", en = "Expected speed" },
		diff = { ja = "上がる時期は北米がいちばん早く、欧州、日本と続きます。最後は同じ値になります", en = "Rises earliest in North America, then in Europe, then in Japan, and ends on the same values" } },
	{ needs = "exposure_pollution_rating", what = { ja = "住民の公害の感度", en = "Pollution sensitivity" },
		diff = { ja = "現代の水準に届くのは、北米と日本が2000年代、欧州が2010年代です", en = "Reaches the modern level in the 2000s in North America and Japan, and in the 2010s in Europe" } },
	{ needs = "vehicle_emissions", what = { ja = "道路の内燃機関の車両の排ガス", en = "Road combustion vehicles' exhaust" },
		diff = { ja = "欧州では、1990・2000・2010年代に登場する車両から少なくなります。北米と日本では、それより10年早く始まります", en = "In Europe it falls with vehicles introduced in the 1990s, 2000s and 2010s; in North America and Japan it starts ten years earlier" } },
}

-- The welcome tab ("Getting started"), first in the window and the one it
-- opens on by itself once per save (aom_window.lua). Pages of paragraphs,
-- turned with Next / Back. Unlike the rule tabs, which list an off feature
-- with its state, a paragraph here tells what this game does, so one with
-- needs is shown only while one of those features is on; a page left with
-- no paragraph is dropped. A paragraph is { ja, en } (item: shown as a
-- bullet line), { bg = <id> } (an approved background paragraph,
-- backgrounds.lua), { cond, res } (a rule line: condition -> result) or
-- { sub } (a small heading over the paragraphs after it, shown only with one
-- of them). A text's key is its place in the page (M.introKey), so a line
-- put in or taken out moves the translations' keys under it.
M.INTRO = {
	key = "intro",
	title = { ja = "はじめに", en = "Getting started" },
	pages = {
		{
			heading = { ja = "モビリティの時代へようこそ", en = "Welcome to Age of Mobility" },
			paras = {
				{ bg = "I-B1" },
				{
					ja = "速く運んで町を育て、増えていく公害と費用に手を打ちながら、1900年から2030年代まで会社を続けていきます。大事なことは、次の3つです。",
					en = "Carry people and goods fast to grow your towns, deal with the pollution and costs that build up, and keep your company going from 1900 to the 2030s. Three things matter most.",
				},
				{
					needs = { "passenger_speed_xp" },
					cond = { ja = "速達性", en = "Fast trips" },
					res = { ja = "ほかの町から来る旅客を、その時代の期待速度より速く運ぶほど、着いた町がよく育ちます", en = "The more you beat the era's expected speed when bringing passengers in from other towns, the more the town they arrive in grows" },
				},
				{
					needs = { "industry_upgrades" },
					cond = { ja = "公害への対策", en = "Dealing with pollution" },
					res = { ja = "産業を育てると公害も増え、公害がひどい町は育ちにくくなります。産業の公害対策と、車両や設備の選び方で減らせます", en = "Growing industries raises pollution, and badly polluted towns grow slowly. Cut it with pollution control at industries and with the vehicles and buildings you choose" },
				},
				{
					needs = { "era_and_region" },
					cond = { ja = "時代で変わる戦略", en = "Strategy that changes with the era" },
					res = { ja = "期待速度も、住民が公害を気にする度合いも、人件費も、時代とともに上がります。路線と車両を、時代に合わせて見直していきます", en = "The expected speed, how much residents mind pollution, and wages all rise with the times. Keep reworking your lines and vehicles to suit the era" },
				},
				{
					ja = "このページは最初の1回だけ自動で開きます。「次へ」で、主な決まりと、どこを見ればよいかを紹介します。細かい決まりは、必要になったときに各タブで読めます。",
					en = "This page opens by itself only once. \"Next\" shows the main rules and where to look. The finer rules are in each tab for when you need them.",
				},
			},
		},
		{
			heading = { ja = "基本の考え方", en = "The main ideas" },
			paras = {
				{ sub = { ja = "速達性", en = "Fast trips" } },
				{
					needs = { "passenger_speed_xp" },
					cond = { ja = "期待速度", en = "Expected speed" },
					res = { ja = "ほかの町から公共交通で来る旅客が、期待速度より速く着くほど、着いた町の経験値が増えます（「期待速度と速達性」）", en = "The further passengers coming from other towns by public transport exceed the expected speed, the more experience the town they arrive in gains (the \"Expected speed\" tab)" },
				},
				{
					needs = { "express_fare" },
					cond = { ja = "特急料金", en = "Express fares" },
					res = { ja = "走行時の平均速度が基準以上の鉄道の路線は、急行・特急に認定され、運賃が上がります（「期待速度と速達性」）", en = "Railway lines whose average running speed is at or above the thresholds are rated as expresses or limited expresses and charge higher fares (the \"Expected speed\" tab)" },
				},
				{
					needs = { "cargo_freshness" },
					cond = { ja = "生鮮貨物", en = "Fresh cargo" },
					res = { ja = "肉や魚などを町に早く届けるほど、運賃と町の経験値が増えます（「町の成長」）", en = "The sooner meat, fish and the like reach a town, the more they earn in fares and town experience (the \"Town growth\" tab)" },
				},
				{ sub = { ja = "公害への対策", en = "Dealing with pollution" } },
				{
					needs = { "exposure_pollution_rating" },
					cond = { ja = "町の公害の評価", en = "A town's pollution rating" },
					res = { ja = "町の公害が多いほど下がります。町の評価のうち、いちばん低いものが町の育ち方を決めます（「公害と産業」）", en = "Falls as the town's pollution rises. The lowest of a town's ratings decides how it grows (the \"Pollution and industry\" tab)" },
				},
				{
					needs = { "industry_upgrades" },
					cond = { ja = "産業の公害対策", en = "Industry pollution control" },
					res = { ja = "産業ウィンドウから公害対策を付けると、決まった貨物を届け続けている間、その産業の公害が減ります。増産すると、公害も増えます（「公害と産業」）", en = "Fit it from the industry window: the industry pollutes less while you keep delivering the cargo it needs. A boost raises pollution too (the \"Pollution and industry\" tab)" },
				},
				{
					needs = { "vehicle_emissions" },
					cond = { ja = "車両の公害", en = "Vehicle pollution" },
					res = { ja = "陸の車両では、公害は蒸気がいちばん多く、電気ではほとんど出ません（「公害と産業」）", en = "Among land vehicles, steam pollutes the most, and electric vehicles hardly at all (the \"Pollution and industry\" tab)" },
				},
				{ sub = { ja = "時代で変わる戦略", en = "Strategy that changes with the era" } },
				{
					needs = { "era_and_region" },
					cond = { ja = "期待速度と公害の感度", en = "Expected speed and pollution sensitivity" },
					res = { ja = "公害の感度は、住民が公害を気にする度合いです。どちらも時代とともに上がり、上がる時期は欧州・北米・日本の文化圏で違います。10年ごとの時代紹介で確認できます（「時代と文化圏」）", en = "Pollution sensitivity is how much residents mind pollution. Both rise with the times, at different dates in the European, North American and Japanese cultural regions. The era introductions every ten years tell you (the \"Era & region\" tab)" },
				},
				{
					needs = { "price_index" },
					cond = { ja = "物価と人件費", en = "Prices and wages" },
					res = { ja = "運賃も費用も年とともに上がり、人件費は物価より速く上がります。車両1台ごとに乗務員の固定費が毎月かかるので、利用の少ない路線は赤字になりやすくなります。線路と道路は、建てた直後に、値上がりした分が別に請求されます（「経済」）", en = "Fares and costs rise over the years, and wages rise faster than prices. Every vehicle pays a monthly crew cost, so little-used lines slip into the red more easily. For track and roads, the price rise is billed separately right after you build (the \"Economy\" tab)" },
				},
				{
					needs = { "vehicle_aging" },
					cond = { ja = "車両の経年劣化", en = "Vehicle ageing" },
					res = { ja = "耐用年数を過ぎた車両は、運行費が上がり続け、騒音と公害も増えます。買い替えると元に戻ります（「経済」）", en = "Past their lifespan, vehicles cost ever more to run and make more noise and pollution; replacing them resets it (the \"Economy\" tab)" },
				},
				{ sub = { ja = "そのほか", en = "More" } },
				{
					needs = { "industry_upgrades" },
					cond = { ja = "産業の増産", en = "Output boost" },
					res = { ja = "産業ウィンドウから増産を付けると、必要なものを届け続けている間、生産が増えます（「公害と産業」）", en = "Fit a boost from the industry window: output rises while you keep delivering what it needs (the \"Pollution and industry\" tab)" },
				},
				{
					needs = { "industry_unlock" },
					cond = { ja = "新しい産業", en = "New industries" },
					res = { ja = "地図の町をそろえて育てると、加工の回数の少ない貨物から順に解禁され、その産業が地図に現れます（「町の成長」）", en = "Grow the map's towns together to unlock cargo, simplest first; its industries then appear on the map (the \"Town growth\" tab)" },
				},
			},
		},
		{
			heading = { ja = "どこを見ればよいか", en = "Where to look" },
			paras = {
				{
					item = true,
					ja = "画面左上の AoM ボタンで、このウィンドウをいつでも開けます。",
					en = "The AoM button at the top left opens this window at any time.",
				},
				{
					needs = { "price_index", "vehicle_aging" },
					item = true,
					ja = "お金が減っていくときは、「統計」のタブを見てください。「費用の内訳」で何にかかっているか、「赤字の路線」でどの路線が損をしているかが分かります。利用の少ない路線の車両を売却すると、運行費と乗務員の固定費が減ります。耐用年数を過ぎた車両を買い替えると、経年劣化の上乗せが無くなります。",
					en = "When your money keeps falling, open the \"Statistics\" tab. \"Cost breakdown\" shows what it goes on, and \"Lines making a loss\" which lines lose money. Selling vehicles on little-used lines cuts running and crew costs. Replacing vehicles past their lifespan ends the ageing surcharge.",
				},
				{
					item = true,
					ja = "決まりを説明するタブには、背景、ルール、今のゲームでの値、ヒントがあります。",
					en = "Each tab that explains rules has the background, the rules, values of this game and hints.",
				},
				{
					item = true,
					ja = "機能は、この MOD の設定で1つずつオン／オフできます。",
					en = "Each feature can be turned on or off in this mod's settings.",
				},
				-- the About page, the AoM tag's tab (about.lua, D-20261118-22);
				-- last but the check, so the keys of the items above stay
				{ item = true, ja = about.introLine.ja, en = about.introLine.en },
				-- the rule hints' switch at the bottom (D-20261122-07, the UI
				-- spec's 2A); its texts are the hints' (hints.lua M.TEXTS)
				{ check = "hints" },
			},
		},
	},
}

-- texts of the window itself ({n}: view.fill)
M.UI = {
	window_title = { ja = "モビリティの時代", en = "Age of Mobility" },
	button_tooltip = { ja = "モビリティの時代：ルールと時代紹介", en = "Age of Mobility: rules and era introductions" },
	on = { ja = "オン", en = "On" },
	off = { ja = "オフ", en = "Off" },
	now = { ja = "今のゲームでの値（{1}年）", en = "In this game now ({1})" },
	now_no_year = { ja = "今のゲームでの値", en = "In this game now" },
	expected_now = { ja = "今年の期待速度（市外）: {1} km/h", en = "Expected speed this year (between towns): {1} km/h" },
	-- the growth tab's town table (values_view.lua towns; the wording is aom-text's)
	towns_heading = { ja = "町ごとの値（評価の低い順）", en = "Town by town (lowest rating first)" },
	col_town = { ja = "町", en = "Town" },
	col_level = { ja = "レベル", en = "Level" },
	col_lowest = { ja = "いちばん低い評価", en = "Lowest rating" },
	col_trip_speed = { ja = "旅客の速さ（期待速度比）", en = "Trip speed (% of expected)" },
	col_steady_cargo = { ja = "安定して届く貨物（Lv12〜）", en = "Steadily delivered cargo (Lv12+)" },
	col_town_exp = { ja = "町の経験値", en = "Experience" },
	types_cell = { ja = "{1}/{2} 種", en = "{1}/{2} types" },
	-- the tooltip's first line; the second, over what lowers the rating
	-- (M.RATING_LOWERS)
	rating_tip = { ja = "{1} {2}%", en = "{1}: {2}%" },
	col_rating_lowers = { ja = "下げるもの（バニラ）", en = "Lowered by (vanilla)" },
	more_towns = { ja = "ほか {1} 町", en = "More towns: {1}" },
	no_towns = { ja = "まだ値のある町はありません。", en = "No town has values yet." },
	-- the speed tab's table of travel times (values_view.lua trips)
	trips_heading = { ja = "旅客がかけた時間（ほかの町から着いた人の平均、直近12か月、遅い町の順）", en = "Travel time of passengers from other towns (average over the last 12 months, slowest town first)" },
	col_trip_ratio = { ja = "期待速度比", en = "Speed (% of expected)" },
	col_trip_total = { ja = "合計（分）", en = "Total (min)" },
	col_trip_walk = { ja = "歩く", en = "Walk" },
	col_trip_wait = { ja = "待つ", en = "Wait" },
	col_trip_ride = { ja = "乗る", en = "Ride" },
	col_trip_change = { ja = "乗り換え", en = "Change" },
	col_trip_bar = { ja = "内訳", en = "Breakdown" },
	-- the total where many of the trips' beginnings are not recorded
	trip_at_least = { ja = "{1}以上", en = "{1}+" },
	-- the growth tab's industry unlock (values_view.lua unlock; the wording
	-- is aom-text's)
	unlock_heading = { ja = "産業の解禁", en = "Industry unlocks" },
	unlock_next_many = { ja = "次に解禁（どれか 1 つ）", en = "Next unlock (one of these)" },
	unlock_next_one = { ja = "次に解禁", en = "Next unlock" },
	unlock_soon_many = { ja = "来月解禁（どれか 1 つ）", en = "Unlocks next month (one of these)" },
	unlock_soon_one = { ja = "来月解禁", en = "Unlocks next month" },
	pyramid_need = { ja = "Lv{1}", en = "Lv{1}" },
	pyramid_short = { ja = "あと {1}", en = "{1} to go" },
	pyramid_done = { ja = "達成", en = "Reached" },
	pyramid_step = { ja = "Lv{1} → Lv{2}", en = "Lv{1} → Lv{2}" },
	legend_now = { ja = "今のレベル", en = "Current level" },
	legend_short = { ja = "解禁までに足りないレベル", en = "Levels missing for the unlock" },
	legend_above = { ja = "必要より上", en = "Above what is needed" },
	expected_heading = { ja = "期待速度の推移（このゲームは{1}）", en = "Expected speeds (this game: {1})" },
	expected_none = { ja = "期待速度の表を読めませんでした。", en = "The expected speed table could not be read." },
	-- the grey line under the heading where the in-town column was
	-- (D-20261126-04: trips within a town are not rated)
	expected_town_off = { ja = "速達性のボーナスは、市外の移動だけに付きます。", en = "The trip speed bonus goes only to trips between towns." },
	chart_intercity = { ja = "市外（ほかの町から）", en = "Between towns" },
	chart_plateau = { ja = "{1}は{2}年代から {3} km/h で一定。", en = "{1}: level at {3} km/h from the {2}s." },
	chart_this_game = { ja = "{1}（このゲーム、太線）", en = "{1} (this game, thick)" },
	chart_now = { ja = "今の年代", en = "This decade" },
	chart_plateau_mark = { ja = "頭打ち", en = "Levels off" },
	chart_scale_note = { ja = "縦軸は km/h。線が重なる所は同じ値です。", en = "Speeds in km/h. Where lines overlap, the values are the same." },
	table_show = { ja = "表で見る", en = "Show as a table" },
	table_hide = { ja = "表を閉じる", en = "Hide the table" },
	expected_note = { ja = "→ が今の年代です。", en = "→ marks the current decade." },
	col_year = { ja = "年代", en = "Decade" },
	col_expected_out = { ja = "市外の期待速度", en = "Expected between towns" },
	year_row = { ja = "{1}年代", en = "{1}s" },
	kmh = { ja = "{1} km/h", en = "{1} km/h" },
	-- express_fare's thresholds by decade under its rules (view.lua
	-- groupTables.express, D-20261201-12). Wording by aom-text;
	-- the last row holds
	-- from its decade on ({1} its decade)
	express_table_heading = { ja = "年代ごとの基準（走行時の平均速度）と特急の率", en = "Thresholds by decade (average running speed) and the limited express's rate" },
	col_express_kmh = { ja = "急行", en = "Express" },
	col_limited_kmh = { ja = "特急", en = "Limited express" },
	col_limited_rate = { ja = "特急の率", en = "Limited express rate" },
	express_row_last = { ja = "{1}年代〜", en = "{1}s on" },
	region_heading = { ja = "文化圏", en = "Cultural region" },
	-- the era tab's values: name | value rows
	region_how = { ja = "決まり方", en = "Decided" },
	region_how_auto = { ja = "自動（マップの名前リストから）、{1}年に記録", en = "Automatically (from the map's name list), recorded in {1}" },
	region_how_set = { ja = "設定で選択、{1}年に記録", en = "Chosen in the settings, recorded in {1}" },
	region_none = { ja = "文化圏はまだ決まっていません。", en = "The cultural region is not recorded yet." },
	decade_label = { ja = "{1}年代", en = "{1}s" },
	eras_heading = { ja = "時代紹介", en = "Era introductions" },
	eras_none = { ja = "まだ時代紹介はありません。", en = "No era introductions yet." },
	eras_hint = { ja = "年代のボタンを押すと、その年代の紹介が開きます。", en = "A decade's button opens its introduction." },
	-- the buttons that open an event's window or an extra edition again
	events_heading = { ja = "出来事", en = "Events" },
	events_hint = { ja = "ボタンを押すと、その出来事のウィンドウをもう一度開きます。", en = "Click a button to open that event again." },
	extras_heading = { ja = "号外", en = "Extra editions" },
	extras_hint = { ja = "ボタンを押すと、その号外をもう一度開きます。", en = "Click a button to open that extra edition again." },
	popup_title = { ja = "時代紹介", en = "Era introduction" },
	-- the title bar of a one-off event's window (events.lua)
	event_title = { ja = "出来事", en = "Event" },
	-- the extra editions (extras.lua): the window's title bar, the words on
	-- the paper, a speed milestone's short name
	extra_title = { ja = "号外", en = "Extra!" },
	extra_past = { ja = "会社の歩み", en = "Company milestones" },
	extra_service = { ja = "営業速度", en = "Average running speed" },
	extra_top_speed = { ja = "最高速度", en = "Top speed" },
	extra_label = { ja = "{1}年　{2}", en = "{1}: {2}" },
	mark_speed = { ja = "時速{1}km", en = "{1} km/h" },
	-- the unit alone, beside a speed written larger (the paper, the
	-- statistics tab's records)
	unit_kmh = { ja = "km/h", en = "km/h" },
	-- not "{1}: {2}": some English titles have a colon of their own; the
	-- Japanese one with a full-width space between, as in the UI design
	-- (canvas 5)
	popup_heading = { ja = "{1}　{2}", en = "{1} — {2}" },
	vehicles = { ja = "新しく登場する車両", en = "New vehicles" },
	ended = { ja = "販売終了する車両", en = "Vehicles going off sale" },
	systems = { ja = "ゲームシステムの変化", en = "Changes to the game" },
	background = { ja = "時代背景", en = "Background" },
	sources = { ja = "出典", en = "Sources" },
	-- a vehicle list's count beside its title
	list_count = { ja = "{1} 件", en = "{1}" },
	-- beside the fold arrow (base's arrow has no words); not "閉じる":
	-- the popup's own button closes it
	show_more = { ja = "あと {1} 件", en = "{1} more" },
	show_less = { ja = "たたむ", en = "Show less" },
	-- the fold button's tooltip: base's "Show More" (ja.po「さらに表示」);
	-- base has no word for folding back
	show_more_tip = { ja = "さらに表示", en = "Show More" },
	show_less_tip = { ja = "たたむ", en = "Show less" },
	-- a vehicle row's icon tooltip (view.vehicleKind)
	kind_train = { ja = "鉄道", en = "Train" },
	kind_tram = { ja = "トラム", en = "Tram" },
	kind_bus = { ja = "バス", en = "Bus" },
	kind_truck = { ja = "トラック", en = "Truck" },
	kind_ship = { ja = "船", en = "Ship" },
	kind_airplane = { ja = "飛行機", en = "Aircraft" },
	kind_helicopter = { ja = "ヘリコプター", en = "Helicopter" },
	close = { ja = "閉じる", en = "Close" },
	page_next = { ja = "次へ", en = "Next" },
	page_prev = { ja = "戻る", en = "Back" },
	-- why Back / Next is greyed at an end (card_ui.why, D-20261117-45)
	page_first = { ja = "最初のページです", en = "This is the first page" },
	page_last = { ja = "最後のページです", en = "This is the last page" },
	page_count = { ja = "{1} / {2}", en = "{1} / {2}" },
	-- the cargo tables and chips (the levels of pollution control and the
	-- output boost, this game's perishable cargo)
	col_step_level = { ja = "レベル", en = "Level" },
	col_step_year = { ja = "年", en = "Year" },
	col_step_tech = { ja = "技術", en = "Technology" },
	col_step_cargo = { ja = "要る品目", en = "Cargo needed" },
	col_step_pollution = { ja = "公害・騒音", en = "Pollution, noise" },
	col_step_boost = { ja = "生産", en = "Production" },
	chip_no_town_tip = { ja = "町の需要にならないため、割増は付きません", en = "Towns never demand it, so it earns no surcharge" },
	-- a cargo chosen from candidates (each slot of pollution control, the
	-- boost's building material: D-20261117-56, D-20261120-26): the other
	-- candidates in their order, on the level that first asks it ({1} its
	-- first candidate, the chip; {2} the next, each further one after
	-- step_alt_then, an arrow: the order the choice goes by). aom-text's
	-- wording (2026-11-20): kept short; the arrow is in Lato and Noto Sans
	-- CJK, and whether the game draws it is for the e2e's screens
	step_alt = { ja = "（{1}を作る産業が無ければ {2}）", en = "(if nothing makes {1}: {2})" },
	step_alt_then = { ja = " → ", en = " → " },
	-- the levels tables by group (D-20261120-26): a small heading over each,
	-- the industries of a boost group after its name (read from the game;
	-- none when unreadable). Provisional words (aom-text)
	st_group_processing = { ja = "加工産業", en = "Processing industries" },
	st_group_raw = { ja = "原料産業", en = "Raw industries" },
	st_group_a = { ja = "炉を使う工場", en = "Furnace works" },
	st_group_b = { ja = "食品・繊維・紙の工場", en = "Food, textile and paper works" },
	st_group_c = { ja = "木工の工場", en = "Woodworking works" },
	st_group_d = { ja = "機械の工場", en = "Machinery works" },
	-- (st_group_with: also the top speed's line and stations on the
	-- statistics tab, extras.lua records)
	st_group_with = { ja = "{1}（{2}）", en = "{1} ({2})" },
	st_group_sep = { ja = "・", en = ", " },
	-- under the levels tables: how the cargo listed becomes an industry's
	-- (pollution control: the next candidate; the boost: left out, no
	-- substitute, D-20261120-26 item 3; at levels 3 to 6 its share goes to
	-- the cargo left, D-20261210-12 addendum 1, boost.REASSIGN).
	-- Provisional words (aom-text)
	step_note_pollution = { ja = "候補のうち、その産業が自分で扱う品目と、増産の品目は飛ばして、次の候補を使います。その産業で実際に要る品目は、産業ウィンドウのセクションに出ます", en = "A candidate item the industry handles itself, or one of the boost's items, is passed over for the next candidate; the industry window's section shows what that industry actually needs" },
	step_note_boost = { ja = "その産業が自分で扱う品目は求めません。表で「（…を作る産業が無ければ …）」と候補が添えてある品目なら次の候補に替わり、ほかの品目は外れます。レベル3〜6では、外れた品目の分を同じレベルの残りの品目で求めます。原料産業の増産は下の行のとおりです。その産業で実際に要る品目は、産業ウィンドウのセクションに出ます", en = "An item the industry handles itself is not asked for. One the table gives candidates for (\"if nothing makes …\") goes on to the next candidate; any other is left out, and at levels 3 to 6 its share is asked of the level's other items. Raw industries' boost is in the rows below. The industry window's section shows what that industry actually needs" },
	-- the economy tab's graph (values_view.lua index; the lines' names are
	-- the statistics tab's stats_wage and stats_price), and under it
	-- vanilla's inflation setting as AoM reads it (price_index)
	index_heading = { ja = "物価と人件費（1900年の何倍か）", en = "Prices and wages (1900 = ×1)" },
	index_now = { ja = "今（{1}年）", en = "Now ({1})" },
	value_inflation = { ja = "バニラの設定「インフレ」", en = "Vanilla's \"Inflation\" setting" },
	-- the parts of a rule tab (view.lua ruleTab): their headings
	bg_heading = { ja = "背景", en = "Background" },
	hints_heading = { ja = "ヒント", en = "Hints" },
	features_heading = { ja = "この画面の機能", en = "Features on this tab" },
	-- the background's fold (tabs.BG_SHOWN): how many more paragraphs
	bg_more = { ja = "あと {1} 段落", en = "{1} more paragraphs" },
	rule_arrow = { ja = "→", en = "→" },
	-- what a value that cannot be read shows (J-12)
	dash = { ja = "—", en = "—" },
	-- the era tab's table (rules = "regions")
	regions_heading = { ja = "文化圏で変わるもの", en = "What the cultural region changes" },
	col_region_what = { ja = "変わるもの", en = "What" },
	col_region_diff = { ja = "文化圏の違い", en = "Difference" },
	-- this year's values the features work with (J-12; view.lua values)
	-- (the graph's scale and values, the town table's experience)
	value_index = { ja = "×{1}", en = "x{1}" },
	-- (the era and region table's share of the modern level, before the
	-- difficulty value it multiplies)
	value_sensitivity = { ja = "今年の住民の公害の感度（現代の水準に対する割合）", en = "Residents' pollution sensitivity this year (share of the modern level)" },
	value_sensitivity_cell = { ja = "{1}・{2}年代: {3}", en = "{1}, {2}s: {3}" },
	value_sensitivity_cell_noregion = { ja = "{1}年代: {2}", en = "{1}s: {2}" },
	value_express = { ja = "特急料金の基準", en = "Express fare thresholds" },
	value_express_cell = { ja = "特急 {1} km/h・急行 {2} km/h", en = "limited express {1} km/h, express {2} km/h" },
	value_express_year = { ja = "特急 {1} km/h・急行 {2} km/h（{3}年の判定）", en = "limited express {1} km/h, express {2} km/h (rated {3})" },
	-- from 1981 (express_fare's super tier open): {1} super, {2} limited,
	-- {3} express, {4} the year rated
	value_express_cell_super = { ja = "超特急 {1} km/h・特急 {2} km/h・急行 {3} km/h", en = "super express {1} km/h, limited express {2} km/h, express {3} km/h" },
	value_express_year_super = { ja = "超特急 {1} km/h・特急 {2} km/h・急行 {3} km/h（{4}年の判定）", en = "super express {1} km/h, limited express {2} km/h, express {3} km/h (rated {4})" },
	-- the statistics tab (D-20261215-11, D-20261225-02; stats_view.lua):
	-- values and names only. The period's tag ({1} the months; one month a
	-- key of its own: English has no plural there) follows the card's
	-- balance, and under 12 months table 3's titles, joined by stats_titled
	-- ({1} the title, {2} the tag)
	-- the company's records over the tables (extras.lua records)
	stats_records = { ja = "会社の最高記録", en = "Company records" },
	stats_rec_service = { ja = "最高営業速度", en = "Highest average running speed" },
	-- (a tooltip breaks at "\n" only)
	stats_rec_speed_tip = { ja = "この会社の列車が、これまでに実際に出した最高の速度です。", en = "The highest speed any of the company's trains has actually reached." },
	stats_rec_service_tip = { ja = "路線の走行時の平均速度の、これまでの最高です。\n急行・特急・超特急の認定に使う速度と同じです。\n停留所間の直線距離の合計を1周の走行時間で割って毎月測り、\n前の月と均します。\n停車時間は数えません。", en = "The highest average running speed any of the company's lines has reached.\nIt is the speed used to rate expresses, limited expresses and super expresses:\nthe straight-line length between a line's stops over the running time of a lap\n(time at stops not counted),\nmeasured monthly and smoothed with the month before." },
	stats_rec_year = { ja = "{1}年", en = "{1}" },
	stats_t1 = { ja = "輸送手段ごとの収支", en = "Balance by mode" },
	stats_t2 = { ja = "費用の内訳", en = "Cost breakdown" },
	-- the card on top: the grey lines under the income, expenses and balance
	-- ({1} an amount), the income's with subsidies, and AoM's own costs: the
	-- title follows the AoM tag, {1} of the share a whole percent
	stats_prev = { ja = "前の 12 か月 {1}", en = "Previous 12 months: {1}" },
	stats_subsidy_extra = { ja = "ほかに助成金 {1}", en = "Plus subsidies: {1}" },
	stats_aom_costs = { ja = "の費用", en = "added costs" },
	stats_aom_share = { ja = "費用の {1}%", en = "{1}% of expenses" },
	-- table 3's two lists. {1} the lines making a loss, {2} all lines, {3}
	-- the loss together (with its minus); then the title without figures and
	-- the row without such a line
	stats_losing = { ja = "赤字の路線（{1} / {2} 本、計 {3}）", en = "Lines making a loss ({1} of {2}, total {3})" },
	stats_losing_plain = { ja = "赤字の路線", en = "Lines making a loss" },
	stats_losing_none = { ja = "赤字の路線はありません", en = "No lines are making a loss" },
	-- {1}: the lines in that list (5 unless there are fewer; a single one
	-- has the title without figures), then as above
	stats_t3_top = { ja = "収支の高い路線（上位 {1}）", en = "Top {1} lines by balance" },
	stats_top_plain = { ja = "収支の高い路線", en = "Top lines by balance" },
	stats_profit_none = { ja = "黒字の路線はありません", en = "No lines are making a profit" },
	stats_period = { ja = "（直近 {1} か月）", en = "(last {1} months)" },
	stats_period_one = { ja = "（直近 1 か月）", en = "(last month)" },
	stats_titled = { ja = "{1}{2}", en = "{1} {2}" },
	stats_col_income = { ja = "収入", en = "Income" },
	stats_col_expenses = { ja = "費用", en = "Expenses" },
	stats_col_subsidy = { ja = "助成金", en = "Subsidies" },
	stats_col_balance = { ja = "収支", en = "Balance" },
	stats_col_line = { ja = "路線", en = "Line" },
	stats_col_vehicles = { ja = "車両", en = "Vehicles" },
	-- the carriers (table 1's rows, table 3's icons, the filter); the
	-- finance table books trams as ROAD, the lines' icons (stats_line_*)
	-- tell them apart. _other: what has no carrier
	stats_mode_road = { ja = "道路・トラム", en = "Road & tram" },
	stats_line_road = { ja = "道路", en = "Road" },
	stats_line_tram = { ja = "トラム", en = "Tram" },
	stats_mode_rail = { ja = "鉄道", en = "Rail" },
	stats_mode_water = { ja = "船", en = "Water" },
	stats_mode_air = { ja = "飛行機", en = "Air" },
	stats_mode_other = { ja = "産業・倉庫など", en = "Industries, warehouses, etc." },
	stats_total = { ja = "合計", en = "Total" },
	stats_all = { ja = "すべて", en = "All" },
	-- table 2's rows (stats.COST_ROWS)
	stats_cost_running = { ja = "車両の運行費", en = "Vehicle running costs" },
	stats_cost_crew = { ja = "乗務員の固定費", en = "Crew cost" },
	stats_cost_aging = { ja = "経年劣化の上乗せ", en = "Ageing surcharge" },
	stats_cost_vmaint = { ja = "車両の整備費", en = "Vehicle maintenance" },
	stats_cost_infra = { ja = "線路・道路・信号の維持費", en = "Track, road and signal upkeep" },
	stats_cost_stations = { ja = "駅・車庫などの維持費", en = "Station, depot and other upkeep" },
	stats_cost_upgrades = { ja = "産業のアップグレード", en = "Industry upgrades" },
	stats_cost_interest = { ja = "融資利息", en = "Loan interest" },
	-- the grey line under a cost's name: the vehicles now ({1}, can be 1)
	stats_vehicle_count = { ja = "{1} 台", en = "Vehicles: {1}" },
	stats_past_life_count = { ja = "耐用年数を過ぎた車両 {1} 台", en = "Vehicles past their lifespan: {1}" },
	-- the indices' names (the economy tab)
	stats_price = { ja = "物価指数", en = "Price index" },
	stats_wage = { ja = "人件費指数", en = "Wage index" },
	-- table 3's one row while the lines are read / without a line
	stats_pending = { ja = "集計中…", en = "Calculating..." },
	stats_no_lines = { ja = "路線がありません", en = "No lines" },
	-- the line button's tooltip (vanilla's "Open Line Window")
	stats_open_line = { ja = "路線ウィンドウを開く", en = "Open Line Window" },
	-- the crew row's amount tooltip: {1} one vehicle's a year now (an
	-- amount), {2} the vehicles now (of the filter's carrier); "Now" since
	-- the cell is the months' record, not this product
	stats_crew_tip = { ja = "今：1 台 年 {1} × {2} 台", en = "Now: {1} a year each x {2}" },
	-- the same with buses and trucks, trams and the others apart
	-- (D-20261216-09, D-20261216-17: their amounts differ): {1} of _now the
	-- parts; {1} of a part one vehicle's a year, {2} the vehicles; a part
	-- without vehicles left out
	stats_crew_tip_now = { ja = "今：{1}", en = "Now: {1}" },
	stats_crew_tip_road = { ja = "バス・トラック 1 台 年 {1} × {2} 台", en = "buses and trucks {1} a year each x {2}" },
	stats_crew_tip_tram = { ja = "トラム 1 台 年 {1} × {2} 台", en = "trams {1} a year each x {2}" },
	stats_crew_tip_other = { ja = "ほか 1 台 年 {1} × {2} 台", en = "others {1} a year each x {2}" },
	stats_crew_tip_sep = { ja = "、", en = ", " },
}

-- The statistics tab (D-20261215-11): not a rule tab (no background,
-- rules or features; stats_view.lua makes its content), shown with the
-- window itself. view.snapshot puts it right after the tab keyed after
-- (whether that one is shown or not: its place in M.TABS).
M.STATS = { key = "stats", title = { ja = "統計", en = "Statistics" }, after = "economy" }

-- The rule tab that lists feature id and its rule rows about it (needs
-- names it), as { tab = key, rows = { row } }; nil when no tab lists it.
-- For the features' own tests, which check that their rules are told.
function M.rowsOf(id)
	for _, t in ipairs(M.TABS) do
		local listed = false
		for _, it in ipairs(t.features or {}) do if it.id == id then listed = true end end
		if listed then
			local rows = {}
			for _, g in ipairs(t.groups or {}) do
				for _, r in ipairs(g.rows) do
					for _, n in ipairs(r.needs or {}) do if n == id then rows[#rows + 1] = r break end end
				end
			end
			-- the tab where it has rows (cargo_freshness is listed in two)
			if #rows > 0 then return { tab = t.key, rows = rows } end
		end
	end
	return nil
end

-- F.strings key of a welcome page's heading (j nil) or paragraph j
function M.introKey(i, j)
	return "intro_p" .. i .. "_" .. (j and tostring(j) or "heading")
end

-- F.strings key of an approved background paragraph (backgrounds.lua)
-- ("S-B1" -> "bg_s_b1": string keys are lower case words)
function M.bgKey(id)
	return "bg_" .. (tostring(id):lower():gsub("[^%a%d]+", "_"))
end

-- the approved paragraph id, or nil when backgrounds is missing or lacks it
function M.bgText(id, backgrounds)
	local t = type(backgrounds) == "table" and type(backgrounds.TEXTS) == "table" and backgrounds.TEXTS[id] or nil
	if type(t) == "table" and type(t.ja) == "string" and type(t.en) == "string" then return { ja = t.ja, en = t.en } end
	return nil
end

-- every text as one flat { key = { ja, en } } table for F.strings. A rule
-- tab's own background paragraphs are tab_<key>_why<i> (i counting its own
-- only), its background headings tab_<key>_bgsub<i>, its rows
-- tab_<key>_r<n>_cond / _res (n counting through the groups; _tip, _tmpl
-- and _alt where the row has them), its group
-- titles tab_<key>_g<i>, its hints tab_<key>_hint<i>
function M.strings(backgrounds)
	if backgrounds == nil then backgrounds = M.BACKGROUNDS end
	local out = {}
	for k, t in pairs(M.UI) do out[k] = t end
	local function bg(id)
		local t = M.bgText(id, backgrounds)
		if t then out[M.bgKey(id)] = t end
	end
	out["tab_" .. M.INTRO.key] = M.INTRO.title
	out["tab_" .. M.STATS.key] = M.STATS.title
	for i, page in ipairs(M.INTRO.pages) do
		out[M.introKey(i)] = page.heading
		for j, p in ipairs(page.paras) do
			if p.check then
				-- (its texts: hints.lua, through aom_window's F.strings)
			elseif p.bg then bg(p.bg)
			elseif p.sub then out[M.introKey(i, j)] = p.sub
			elseif p.cond then
				out[M.introKey(i, j) .. "_cond"] = p.cond
				out[M.introKey(i, j) .. "_res"] = p.res
			else out[M.introKey(i, j)] = { ja = p.ja, en = p.en } end
		end
	end
	for _, tab in ipairs(M.TABS) do
		local k = "tab_" .. tab.key
		out[k] = tab.title
		out[k .. "_rules"] = tab.rulesTitle
		local own, subs = 0, 0
		for _, p in ipairs(tab.background or {}) do
			if p.bg then bg(p.bg)
			elseif p.sub then
				subs = subs + 1
				out[k .. "_bgsub" .. subs] = { ja = p.sub.ja, en = p.sub.en }
			else
				own = own + 1
				out[k .. "_why" .. own] = { ja = p.ja, en = p.en }
			end
		end
		local n = 0
		for gi, g in ipairs(tab.groups or {}) do
			if g.title then out[k .. "_g" .. gi] = g.title end
			for _, r in ipairs(g.rows) do
				n = n + 1
				out[k .. "_r" .. n .. "_cond"] = r.cond
				out[k .. "_r" .. n .. "_res"] = r.res
				if r.tip then out[k .. "_r" .. n .. "_tip"] = r.tip end
				if r.tmpl then out[k .. "_r" .. n .. "_tmpl"] = r.tmpl end
				-- the line of a setting's value (view.lua): left out here, it
				-- showed in English in every other language and --stale missed it
				local alt = r.option and r.option.alt
				if alt then out[k .. "_r" .. n .. "_alt"] = alt.res end
			end
		end
		for i, h in ipairs(tab.hints or {}) do out[k .. "_hint" .. i] = { ja = h.ja, en = h.en } end
	end
	for key, t in pairs(M.RATING_LOWERS) do out["rating_lowers_" .. key] = t end
	for i, r in ipairs(M.REGION_ROWS) do
		out["region_row" .. i .. "_what"] = r.what
		out["region_row" .. i .. "_diff"] = r.diff
	end
	return out
end

return M
