-- Industry upgrades (D-20261116-51): an upgrade is fitted to the industry
-- itself, picked in its window (the "Pollution control", "Output boost"
-- and "Storage" cards) and built in by a
-- rebuild that adds input stocks and a rule for its cargo (or, for storage,
-- enlarges the stocks). Three kinds (industry_upgrades/kinds.lua):
-- pollution control, the output boost (boost.lua: a vanilla booster,
-- D-20261115-55) and storage (storage.lua: no cargo, a fitting of two years'
-- upkeep, D-20261115-44, D-20261118-15); the boost is taken only once the
-- player has carried enough away from the industry (D-20261116-69:
-- industry_upgrades/bank.lua, saved in this feature's slice), pollution
-- control (D-20261115-28) and storage (D-20261118-15) without. One rebuild
-- at a time per industry.
-- Pollution control (industry_upgrades/pollution.lua): era steps, more cargo
-- types the later the era (D-20261115-28), working only while the cargo is
-- consumed (D-20261115-43), money for the fitting and the upkeep only, back
-- to vanilla when the cargo runs out (D-20261115-29). Its factor goes to
-- emission_factors (factors.set into this feature's slice), so it scales the
-- vanilla pollution and noise (D-20261116-49). Vanilla boosters of raw
-- industries are not touched (D-20261116-50): their stocks and rules stay,
-- only padded with zeros for the new stocks as the engine requires.
--
-- How it fits together:
--   load      loadConstruction wraps every industry's updateScript
--             (industry_upgrades/wrap.lua); construction.script.lua adds the
--             step's stocks and booster rule (recipe.lua) when the
--             construction's param says so
--   window    card.res.lua / card.script.lua (react) ask gui.handleEvent
--             (EV_READ) for the card's model (view.lua) and send EV_APPLY as
--             a command; rows.res.lua / rows.script.lua keep our booster
--             rules out of vanilla's Boosters card and production boost
--             (booster_rows.lua, D-20261119-01), the cards show them
--   game      handleEvent queues the rebuild; update sends it (no callback,
--             not while a build is going on), confirms it (the same
--             construction with the new step, or a new one with the same
--             seed), charges the fitting cost then, keeps the factors of the
--             fitted industries up to date and charges the upkeep monthly
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local billRing = require "hummer_age_of_mobility::/core/bill_ring.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"
local factors = require "hummer_age_of_mobility::/features/emission_factors/factors.lua"
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"
local choice = require "hummer_age_of_mobility::/features/industry_upgrades/choice.lua"
local kinds = require "hummer_age_of_mobility::/features/industry_upgrades/kinds.lua"
local recipe = require "hummer_age_of_mobility::/features/industry_upgrades/recipe.lua"
local storage = require "hummer_age_of_mobility::/features/industry_upgrades/storage.lua"
local bank = require "hummer_age_of_mobility::/features/industry_upgrades/bank.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local rawBoost = require "hummer_age_of_mobility::/features/industry_upgrades/raw_boost.lua"
local workersScript = require "hummer_age_of_mobility::/features/industry_upgrades/workers_script.lua"
local wrap = require "hummer_age_of_mobility::/features/industry_upgrades/wrap.lua"
local world = require "hummer_age_of_mobility::/features/industry_upgrades/world.lua"
local view = require "hummer_age_of_mobility::/features/industry_upgrades/view.lua"
local stockTest = require "hummer_age_of_mobility::/features/industry_upgrades/stock_test.lua"
local devTests = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"
local autoExtend = require "hummer_age_of_mobility::/features/industry_auto_extend_off/speed.lua"
local logs = require "hummer_age_of_mobility::/core/log.lua"

local F = {}

F.id = "industry_upgrades"
F.name = { ja = "産業のアップグレード（公害対策・増産・在庫）", en = "Upgrades (pollution control, boost, storage)" }
-- aom-text's wording of 2026-11-20 (D-20261120-26, M.other's), U6's: a raw
-- industry's boost through workers and food (raw_boost.lua), aom-text's
-- M.u6 for its sentences (food and workers both, D-20261120-26's addition
-- of 2026-11-21), put as the code works (provisional, aom-text).
F.description = {
	ja = "産業ウィンドウの「公害対策」「増産」「在庫の増強」のセクションから、産業に公害対策・増産・在庫の増強を付けられる（産業の建て替え）。公害対策は、レベルごとの貨物を消費している間だけ公害と騒音を下げる（貨物は、候補の順で、そのマップにある産業が作る最初の1つ。その産業が扱う貨物と、増産の貨物は除く。レベルが進むほど種類が増える。加工産業と原料産業で貨物が違う）。加工産業の増産はバニラのブースターと同じく、工場の種類ごとの貨物（レベル1〜4 はレンガ・セメント・板・砂・化学物質のどれかで、レベル3・4 は石炭も、レベル5 からは燃料・道具・機械など、レベル7 は車両なども）を消費している間だけ生産を上げ、公害も増える（レベル1で ×1.75 からレベル7で ×12）。工場が自分で扱う貨物は求めない。要る貨物は導入するときに決まり、レベルを上げても変わらない（その貨物を作る産業がマップから無くなったときだけ、ほかの候補に替わる）。原料産業の増産は労働者の定員を増やし、食料（そのマップの気候で手に入り、その産業が作らないもののどれか1つ）を消費している間だけ、増えた分の生産が効く（取引量は要らない）。直近2年に路線で着いた労働者が10人いればバニラの労働者のボーナスが付き、10人を超えた人数に応じて増産が効き、レベルごとの人数（レベル1で15人）で最大になる。公害も人数に応じて増え、その人数で加工産業と同じ倍率になる。食料だけが途切れればバニラの労働者のボーナスだけが残り、労働者が10人に届かなければどちらも効かない。在庫の増強は貨物も取引量も要らずに在庫を増やす。加工産業の増産は、その産業の取引量が貯まってから受け付ける（取引量 = 出荷した産物の個数。レベル1は生産能力の0.5年分の個数で、レベルが上がるほど多くなり、レベル7は21年分を使う）。貨物が途切れればバニラに戻るだけ。費用は設置と毎月の維持費（在庫の増強の設置費は、そのレベルの維持費の2年分）。在庫の増強と増産の額は産業の生産能力に、公害対策の維持費は産業の公害の大きさに比例する（バニラの運賃と公害の単価から）。原料産業がもともと持つバニラのブースターも、そのまま効く。公害の係数がオフだと公害対策は付けられない。この機能をオフにすると、付けたものは外され（建て替え）、係数も消える。公害対策はレベル1から入れ、その年までに出たレベルまで上げられ、入れた対策は時代が進んでも残る。公害対策・増産・在庫の増強は1回に1レベルずつ。増産の取引量は必要取引量（次のレベルに要る量）までしかたまらず、次のレベルが出る年まではたまらない。上げると使い、上げた後の取引で次の分をためる。",
	en = "The industry window's \"Pollution control\", \"Output boost\" and \"Storage\" sections fit pollution control, an output boost or bigger storage to the industry (the industry is rebuilt). Pollution control lowers pollution and noise only while it consumes its level's cargo (the first of the candidates, in order, that an industry on the map makes, leaving out the cargo the industry uses or makes and the boost's cargo; the higher the level, the more cargo types; processing and raw industries take different cargo). At a processing industry the boost works like a vanilla booster: production rises only while it consumes the cargo of its kind of works (levels 1-4 one of bricks, cement, planks, sand or chemicals, with coal too at levels 3-4; from level 5 fuel, tools, machines and the like, at level 7 vehicles and the like too), and pollution rises too (x1.75 at level 1 up to x12 at level 7). A works is never asked for a cargo it already uses or makes. The cargo is chosen when it is fitted and stays as the levels go up, unless no industry on the map makes it any more and another candidate is made. At a raw industry the boost raises the number of workers it takes, and the extra output comes only while it consumes food (any one of the foods the map's climate has that it does not make) (no trade volume needed); with 10 workers arriving by line in the last two years vanilla\'s worker bonus is given, and the boost grows with the number over 10, full at a number by level (15 at level 1). Pollution rises with the workers too, up to a processing industry's factor. When only the food runs out, vanilla\'s worker bonus is all that stays; with fewer than 10 workers, neither works. Storage enlarges the stocks with neither cargo nor trade volume. A processing industry's boost is taken only once its trade volume is high enough: what you ship, counted as items (0.5 years of its vanilla production capacity for the 1st level, more for each level after, 21 for the 7th), and a level up spends it. When the cargo runs out the industry is back to vanilla. It costs a fitting and a monthly upkeep (storage's fitting: two years of the level's upkeep). Storage's and the boost's money follow the industry's capacity, pollution control's upkeep its pollution (from vanilla's freight fare and a price per unit of pollution). The vanilla boosters raw industries are built with work as before. Without pollution factors on, no pollution control can be fitted. With this feature switched off, the upgrades are removed (rebuild) and their factors cleared. Pollution control is fitted at level 1 and can be raised up to the highest level out by the current year, and a fitted measure stays as the years pass. Pollution control, the boost and storage all go up one level at a time; the boost's trade volume builds up only to the required trade volume (what the next level needs) and only once the next level is out; a level up spends it, and the trade after it saves for the next.",
}
F.defaultEnabled = true

F.strings = view.strings()
-- the levels' names, shown at run time (the era introduction's upgrade
-- line, the AoM window's level tables): their keys in the translation
-- files, "step_<kind>_<i>" (era_and_region texts.lua stepNameKey)
-- Group A's boost names (aName) and the raw industries' pollution
-- control and boost names (rawName) as "step_boost_a_<i>" and
-- "step_<kind>_raw_<i>" (the era introduction's A names, the AoM
-- window's tables by group)
F.runtimeStrings = {}
for _, k in ipairs({ pollution, boost }) do
	for i, st in ipairs(k.STEPS) do
		F.runtimeStrings["step_" .. k.ID .. "_" .. i] = { ja = st.name.ja, en = st.name.en }
		if type(st.aName) == "table" then F.runtimeStrings["step_" .. k.ID .. "_a_" .. i] = { ja = st.aName.ja, en = st.aName.en } end
		if type(st.rawName) == "table" then F.runtimeStrings["step_" .. k.ID .. "_raw_" .. i] = { ja = st.rawName.ja, en = st.rawName.en } end
	end
end

-- group: the industry's (groups.lua), for the steps' names by group
-- (view.stepKey: the raw industries' pollution control and boost, group
-- A's boost)
-- and the boost's tooltip (view.boostHowKey: a raw industry's has its
-- own; the processing one names the first and last level's pollution,
-- from boost.lua)
local function texts(lang, group)
	local function get(key) return text.get(F.id, key, F.strings[key], lang) end
	local out = {}
	for _, kind in ipairs(kinds.LIST) do
		local steps = {}
		for i in ipairs(kind.STEPS) do steps[i] = get(view.stepKey(i, kind, group)) end
		local keys = view.KEYS[kind.ID]
		local tip = get(keys.how)
		if kind.ID == boost.ID then
			if group == groups.RAW then
				-- the raw text: {1} {2} the first and last level's capacity, {3}
				-- vanilla's, {4} {5} the pollution factors as the works', {6} {7}
				-- the arrivals vanilla's and level 1's capacity want (so a
				-- provisional number changing keeps the text right)
				tip = view.fill(get(view.boostHowKey(true)), rawBoost.CAPACITY[1], rawBoost.CAPACITY[#rawBoost.CAPACITY], rawBoost.VANILLA_CAPACITY,
					view.number(boost.pollution(1), lang), view.number(boost.pollution(#boost.STEPS), lang),
					rawBoost.workersNeeded(rawBoost.VANILLA_CAPACITY), rawBoost.workersNeeded(rawBoost.CAPACITY[1]))
			else
				tip = view.fill(get(view.boostHowKey(false)), view.number(boost.pollution(1), lang), view.number(boost.pollution(#boost.STEPS), lang))
			end
		end
		out[kind.ID] = { name = get(keys.heading), tooltip = tip, none = get("none"), steps = steps }
	end
	return out
end

-- per Lua state: one line for the first wrapped industry, then a count
local wrappedLogged = setmetatable({}, { __mode = "k" })
local factorsOffLogged = setmetatable({}, { __mode = "k" })

F.modifiers = {
	-- vanilla's workers script, keeping as many arrivals as an industry has
	-- places (workers_script.lua: the raw boost's capacity over 40 would
	-- otherwise never get its worker bonus)
	loadGameScript = function(fileName, script, ctx)
		-- the development test tools' switch handed to the script (its
		-- params: the test arrivals' first way to read it, workers_script.lua
		-- M.devRead)
		local out, what, ref = workersScript.patch(fileName, script, ctx.isOn(devTests.ID) == true)
		if what == "wrapped" then
			ctx.log.info("wrapped " .. tostring(fileName) .. ": update and handleEvent -> " .. workersScript.OWN.update:gsub("@update$", ""))
		elseif what == "foreign" then
			ctx.log.warn("not wrapped " .. tostring(fileName) .. ": another mod's script " .. tostring(ref) ..
				" (its arrivals are kept as that script does: above 40 places the worker bonus may never come)")
		end
		return out
	end,
	loadConstruction = function(fileName, data, ctx)
		-- Without pollution factors pollution control's booster would only
		-- lift vanilla's emission step (nothing takes it back out): then it
		-- is not built in (and no measure can be fitted); the boost and
		-- storage do not need the factors
		local noPollution = ctx.isOn("emission_factors") ~= true
		if noPollution and type(data) == "table" and data.isIndustry and not factorsOffLogged[ctx] then
			factorsOffLogged[ctx] = true
			ctx.log.info("pollution control not built in: \"Pollution factors\" (emission_factors) is off or missing, so a measure could only add pollution (boost and storage still are)")
		end
		-- the construction menu names the steps by the industry's group
		-- (the original's own stocks and rules, as wrap.run tells it)
		local group
		if type(data) == "table" and data.isIndustry then
			local slc
			pcall(function() slc = data.updateScript.params.stockListConfig end)
			slc = type(slc) == "table" and slc or {}
			group = groups.of(fileName, slc.stocks, slc.rules, recipe.isInputStock)
		end
		local what, info = wrap.patchCon(fileName, data, texts(text.language(), group), { noPollution = noPollution or nil })
		if what == "wrapped" then
			local n = math.max(0, wrappedLogged[ctx] or 0) + 1
			wrappedLogged[ctx] = n
			if n == 1 then ctx.log.info("wrapped " .. tostring(fileName) .. ": updateScript -> " .. wrap.WRAPPER .. " (original " .. tostring(info) .. "; further industries are wrapped without a line)") end
		elseif what == nil and info ~= "not an industry" then
			ctx.log.info("not wrapped " .. tostring(fileName) .. ": " .. tostring(info))
		end
		return data
	end,
}

------------------------------------------------------------------------
-- game script
------------------------------------------------------------------------

local PRE_BUILD = "onPreBuildProposal"
local POST_BUILD = "onPostBuildProposal"
-- seconds a build's pre event may hold our rebuilds back (a failed build
-- may send no post)
local BUILD_HOLD_SECONDS = 30
-- seconds a sent rebuild may take to show before it is given up (nothing
-- charged)
local CONFIRM_SECONDS = 60
-- per worker: seconds between two looks of update (it runs every tick) and
-- between two refreshes of the factors
local LOOK_SECONDS = 1
local FACTOR_SECONDS = 5

-- per worker, only to skip work
local lastLook, lastFactors = nil, nil

local function key(e) return tostring(e) end

local function kindOf(id) return kinds.BY_ID[id or pollution.ID] end

-- group: the industry's (industryGroup), so the log names the step as the
-- card does (view.stepKey): a raw industry's pollution control and boost
-- have names of their own (rawName), group A's boost too (aName)
local function stepName(kind, step, group, lang)
	local s = kind and kind.STEPS[step] or nil
	if not s then return "none" end
	local name = s.name
	if group == groups.RAW and type(s.rawName) == "table" then name = s.rawName
	elseif group == groups.A and type(s.aName) == "table" then name = s.aName end
	return name[lang or "en"] or name.en
end

local function monthOf(now)
	local ok, yMs = pcall(api.util.getDefaultYearDuration)
	yMs = ok and tonumber(yMs) or nil
	if not now or not yMs or yMs <= 0 then return nil end
	return math.floor(now / (yMs / 12))
end

local function init(_ctx)
	return { emissionFactors = {}, known = {}, jobs = {}, bank = {} }
end

-- the slice's tables, whatever an older save left
local function tables(s)
	s.emissionFactors = type(s.emissionFactors) == "table" and s.emissionFactors or {}
	s.known = type(s.known) == "table" and s.known or {}
	s.jobs = type(s.jobs) == "table" and s.jobs or {}
	s.bank = type(s.bank) == "table" and s.bank or {}
	return s
end

-- The upgrades' events for the telemetry recorder, which reads them once a
-- game month (its aom_event records, as industry_closure's): every request
-- taken or refused and every rebuild's result. A request and its result
-- are two events, and industries are often upgraded in a row, so more are
-- kept than industry_closure's 16; `n` goes up by one with no gap (s.seq),
-- so the recorder can count what a month pushed out.
local RECENT_MAX = 48

-- "pollution 0->1", a refusal's code after it
local function eventResult(kind, from, to, why)
	local r = tostring(kind) .. " " .. tostring(from) .. "->" .. tostring(to)
	return why and (r .. ": " .. why) or r
end

-- adds ev ({ k, by, e, c, kind, from, to, ... }) numbered and timed; its n
local function note(s, ev)
	s.seq = (tonumber(s.seq) or 0) + 1
	ev.n = s.seq
	ev.t = engine.gameTime()
	ev.month = monthOf(ev.t)
	if ev.kind and ev.r == nil then ev.r = eventResult(ev.kind, ev.from, ev.to, ev.k == "refuse" and ev.why or nil) end
	local recent = type(s.recent) == "table" and s.recent or {}
	recent[#recent + 1] = ev
	while #recent > RECENT_MAX do table.remove(recent, 1) end
	s.recent = recent
	return ev.n
end

-- a rebuild's result for its job (by and ask from the job's request; a
-- job queued before the events was the player's)
local function noteResult(s, k, job, kindId, extra)
	local ev = { k = k, by = job.by or "player", ask = tonumber(job.askN), kind = kindId,
		from = tonumber(job.from) or 0, to = job.step, name = job.name }
	for key2, v in pairs(extra or {}) do ev[key2] = v end
	return note(s, ev)
end

-- a known entry's steps (an entry saved before the boost and storage has
-- pollution control's step only)
local function stepsOf(k)
	if type(k) ~= "table" then return {} end
	if type(k.steps) == "table" then return k.steps end
	return { [pollution.ID] = tonumber(k.step) or 0 }
end

local function knownEntry(r)
	return { industry = r.industry, step = r.step, steps = r.steps, seed = r.seed, fileName = r.fileName, name = r.name, closing = r.closing or nil }
end

-- The fitted industries from a full scan (any step > 0). Returns the new
-- table and the scan.
local function rescan()
	local known = {}
	local list = world.scan()
	for _, r in ipairs(list) do
		if kinds.any(r.steps) then known[key(r.construction)] = knownEntry(r) end
	end
	return known, list
end

-- whether a kind's step is built into the running industry (live: world
-- live, res: world.resource): the rule, or the bigger stocks
local function builtIn(kind, live, res)
	if type(live) ~= "table" then return false end
	if kind.ID == pollution.ID then return live.ours ~= nil end
	if kind.ID == storage.ID then return storage.fitted(res and res.stocks, live.all) end
	return live.boost ~= nil
end

-- The factors of the fitted industries, from their running booster (world
-- live, recipe.factor). Writes them into s with factors.set, and beside
-- them (factors.SWAP_KEY) f itself for the industries where only ours runs,
-- which emission_factors hands the vanilla update with our booster step
-- hidden (swap.lua); returns whether s changed and how many work.
local function refreshFactors(s, now)
	local want, working = {}, 0
	local swapWant = {}
	for _, k in pairs(s.known) do
		local e = tonumber(k.industry)
		local steps = stepsOf(k)
		local step = tonumber(steps[pollution.ID]) or 0
		-- the boost's level sets its pollution too (D-20261117-51), so an
		-- industry with the boost alone gets a factor as well
		local boostStep = tonumber(steps[boost.ID]) or 0
		if e and (step > 0 or boostStep > 0) and engine.exists(e) then
			local live = world.live(e, now)
			local res = world.resource(k.fileName)
			local f, swapF, only
			if live then f, swapF, only = recipe.factor(step, res and res.levels, live, boostStep, res and res.noiseLevels) end
			if f then
				want[key(e)] = f
				working = working + 1
				if only then swapWant[key(e)] = swapF end
			end
		end
	end
	local changed = false
	for e in pairs(s.emissionFactors) do
		if want[e] == nil and factors.set(s, e, nil) then changed = true end
	end
	for e, f in pairs(want) do
		if factors.set(s, e, f) then changed = true end
	end
	if s.working ~= working then
		s.working = working
		changed = true
	end
	-- none and empty alike: an empty table may not come back from the save
	local old = type(s[factors.SWAP_KEY]) == "table" and s[factors.SWAP_KEY] or {}
	local same = true
	for e, f in pairs(swapWant) do if old[e] ~= f then same = false end end
	for e in pairs(old) do if swapWant[e] == nil then same = false end end
	if not same then
		s[factors.SWAP_KEY] = next(swapWant) ~= nil and swapWant or nil
		changed = true
	end
	return changed, working
end

local function count(t)
	local n = 0
	for _ in pairs(type(t) == "table" and t or {}) do n = n + 1 end
	return n
end

-- What the money is reckoned from (D-20261116-74, pollution.capacityOf):
-- the capacity of the industry as built (its stock list's production
-- rules), else the resource's, and vanilla's pollution while producing:
-- the resource's emission levels (the 2nd entry) plus, for a raw industry,
-- its fields' (emissionConfig.field's 2nd entry x the fields built, 0 when
-- they cannot be read): the fields are part of the industry's pollution
local function factsOf(industry, res)
	local cap = industry and world.capacity(industry) or nil
	if not cap or cap <= 0 then cap = res and recipe.productionPerYear(res.rules) or nil end
	local lv = res and res.levels or nil
	local p = lv and tonumber(lv[2]) or nil
	local fl = res and res.fieldLevels or nil
	local per = fl and tonumber(fl[2]) or nil
	if p and per and per > 0 and industry then p = p + per * world.fields(industry) end
	return { capacity = cap, pollution = p }
end

-- the group an industry is asked as (groups.lua): by the stem of its
-- construction file, another mod's by its resource's stocks and rules
-- (the construction script tells it from the original script, wrap.run:
-- the same stem for every industry the table knows)
local function industryGroup(r)
	local res = type(r) == "table" and r.resource or nil
	res = type(res) == "table" and res or {}
	return (groups.of(type(r) == "table" and r.fileName or nil, res.stocks, res.rules, recipe.isInputStock))
end

-- whether a kind asks the trade volume of this industry: the gated kinds,
-- but a raw industry's boost (U6, raw_boost.gated: workers and food, no
-- trade volume while raw_boost.GATED is off). An older save's raw boost
-- (the bridge) changes level only into U6's, so it is told the same.
local function gatedFor(kind, r)
	if not kind.GATED then return false end
	if kind.ID == boost.ID then return rawBoost.gated(industryGroup(r)) end
	return true
end

-- The month's shipping into the bank (every industry of the scan, months
-- since the last pass), the bank's entries carried over rebuilds. Returns
-- how many industries earned something.
-- the gated kinds' steps of an industry, for bank.cap. A level of a
-- later year is no level to save for (D-20261119-11): the trade volume
-- builds up only once the next level is out, so a new technology still
-- asks for years of trade after it comes instead of finding the bank full.
-- A year that cannot be read limits nothing (and cuts nothing: an older
-- save's bank is not thrown away on a failed read)
local function capSteps(r, year)
	local out = {}
	for _, kind in ipairs(kinds.LIST) do
		if gatedFor(kind, r) then
			local max = #kind.STEPS
			if year then max = math.min(max, kind.unlocked(year)) end
			out[#out + 1] = { step = tonumber((r.steps or {})[kind.ID]) or 0, max = max }
		end
	end
	return out
end

-- the year the gated kinds' next level comes, while none is out yet
-- (nil: one is out, or every kind is at its top). For the log
local function lockedUntil(r, year)
	if not year then return nil end
	local y
	for _, kind in ipairs(kinds.LIST) do
		if gatedFor(kind, r) then
			local step = tonumber((r.steps or {})[kind.ID]) or 0
			if step < #kind.STEPS then
				if year and kind.unlocked(year) > step then return nil end
				local s = kind.STEPS[step + 1]
				if s and (not y or s.year < y) then y = s.year end
			end
		end
	end
	return y
end

local function saveUp(s, list, months, log)
	local busy = {}
	for ck in pairs(s.jobs) do busy[ck] = true end
	bank.carry(s.bank, list, busy)
	local n = 0
	if months <= 0 then return n end
	local year = world.year()
	for _, r in ipairs(list) do
		-- nothing of it asks the trade volume (a raw industry's boost, U6):
		-- its bank is neither filled nor cut (kept as an older save left it)
		local steps = capSteps(r, year)
		if #steps > 0 then
			local res = r.resource
			-- the industry's own capacity (its built rules: fields it could
			-- not place shrink them), else the construction resource's
			local cap = factsOf(r.industry, res).capacity or 0
			-- all that is shipped counts, what a boost or the workers' bonus
			-- adds too (D-20261218-07; bank.lua)
			local shipped = world.shipped(r.industry)
			-- saved up to what the next level needs at most (D-20261116-81),
			-- nothing while that level is not out yet (D-20261119-11); an older
			-- save over it is cut once, said in the log. A bank saved before
			-- the next level came is cut too, as storage's was when it left the
			-- bank: kept, it would let that level be taken the moment it comes,
			-- the very thing the gate is for
			local most = bank.cap(steps)
			local cut = bank.clamp(s.bank, r.construction, most)
			if cut > 1e-9 and log then
				local comes = lockedUntil(r, year)
				local why = comes and ("over, the next level not out before " .. comes) or "over what the next level needs"
				log(string.format("trade volume of %s (construction %s) cut to %.2f years (%.2f %s, an older save)", tostring(r.name), tostring(r.construction), most, cut, why))
			end
			local years = math.min(bank.credit(shipped, cap, months), math.max(0, most - bank.years(s.bank, r.construction)))
			if years > 0 then
				bank.add(s.bank, r.construction, years, r.seed)
				n = n + 1
			end
		end
	end
	return n
end

local function monthly(ctx, s, month)
	local first = s.month == nil
	local gap = first and 0 or math.max(0, month - (tonumber(s.month) or month))
	s.month = month
	local list
	s.known, list = rescan()
	local saving = saveUp(s, list, gap, function(m) ctx.log.info(m) end)
	local n, byStep, upkeep, boosting = 0, {}, 0, 0
	for _, kind in ipairs(kinds.LIST) do byStep[kind.ID] = {} end
	local index = priceIndex.value(ctx)
	local factorsOn = ctx.isOn("emission_factors") == true
	local now = engine.gameTime()
	for ck, k in pairs(s.known) do
		n = n + 1
		local steps = stepsOf(k)
		-- upkeep only for an upgrade that is built in (input switched off,
		-- or a rebuild that added nothing: no rule, no upkeep)
		local live = world.live(tonumber(k.industry), now)
		local res = world.resource(k.fileName)
		if live and live.boostRunning then boosting = boosting + 1 end
		for _, kind in ipairs(kinds.LIST) do
			local step = tonumber(steps[kind.ID]) or 0
			if step > 0 then
				byStep[kind.ID][step] = (byStep[kind.ID][step] or 0) + 1
				if not k.closing and builtIn(kind, live, res) then
					local facts = factsOf(tonumber(k.industry), res)
					-- a booster of before: its old level's upkeep until rebuilt
					if kind.ID == boost.ID and live and live.boostLegacy then
						upkeep = upkeep + boost.legacyUpkeep(live.boostLegacy, index, facts)
					else
						upkeep = upkeep + kind.upkeep(step, index, facts)
					end
				end
			end
		end
		-- pollution factors switched off: pollution control's booster would
		-- only add pollution, so the measure comes out (a rebuild, no cost)
		if not factorsOn and (tonumber(steps[pollution.ID]) or 0) > 0 and not s.jobs[ck] then
			s.jobs[ck] = { kind = pollution.ID, step = 0, from = steps[pollution.ID], seed = k.seed, cost = 0, name = k.name, industry = k.industry, by = "auto" }
			s.jobs[ck].askN = note(s, { k = "ask", by = "auto", why = "factors_off", e = tonumber(k.industry), c = tonumber(ck), kind = pollution.ID,
				from = tonumber(steps[pollution.ID]) or 0, to = 0, cost = 0, name = k.name })
			ctx.log.info("pollution factors off: the measure of " .. tostring(k.name) .. " (construction " .. ck .. ") is removed")
		end
	end
	local booked, wasBooked = "none", false
	if upkeep > 0 and not first then
		local ok, err = world.book(-upkeep)
		wasBooked = ok and true or false
		-- no carrier: the finance table's general rows (core/bill_ring.lua)
		if ok then billRing.note(ctx, nil, "upgrades", -upkeep) end
		booked = ok and view.money(upkeep) or ("not booked: " .. tostring(err))
	end
	-- the month line's numbers for the telemetry recorder (the flattened
	-- state shows only the size of known / bank): fitted, steps, upkeep,
	-- and the bank's total years, which the line does not have
	local v = { fitted = n, working = tonumber(s.working) or 0, rebuilds = count(s.jobs), upkeep = upkeep,
		booked = wasBooked and 1 or 0, boosts = boosting, saving = saving, bank = count(s.bank) }
	local years = 0
	for _, e in pairs(type(s.bank) == "table" and s.bank or {}) do
		years = years + (type(e) == "table" and tonumber(e.years) or 0)
	end
	v.bank_years = years
	for _, kind in ipairs(kinds.LIST) do
		local fitted = 0
		for i, c in pairs(byStep[kind.ID]) do
			fitted = fitted + c
			if c > 0 then v[kind.ID .. "_s" .. i] = c end
		end
		v[kind.ID .. "_n"] = fitted
	end
	s.month_summary = { month = month, v = v }
	local parts = {}
	for _, kind in ipairs(kinds.LIST) do
		local steps = {}
		for i in ipairs(kind.STEPS) do
			if byStep[kind.ID][i] then steps[#steps + 1] = i .. ":" .. byStep[kind.ID][i] end
		end
		-- pollution control's as before ("steps ..."), the others by name
		if #steps > 0 then parts[#parts + 1] = (kind.ID == pollution.ID and "steps " or (kind.ID .. " ")) .. table.concat(steps, " ") end
	end
	ctx.log.info(string.format("month %d-%02d: fitted industries %d%s, working %d, rebuilds waiting %d, upkeep %s, boosts running %d, shipping saved for %d (bank %d)",
		math.floor(month / 12), month % 12 + 1, n, #parts > 0 and (" (" .. table.concat(parts, "; ") .. ")") or "",
		tonumber(s.working) or 0, count(s.jobs), booked, boosting, saving, count(s.bank)))
end

-- the construction a job is about, after its rebuild: the same one with the
-- new step, or (the engine made a new one) the one with the same seed
local function confirmed(job, con, list)
	local id = job.kind or pollution.ID
	local function done(r) return r and (tonumber((r.steps or {})[id]) or 0) == job.step end
	local r = world.readConstruction(con)
	if done(r) then return r end
	if r or job.seed == nil then return nil end
	for _, x in ipairs(list or select(2, rescan()) or {}) do
		if x.seed == job.seed and done(x) then return x end
	end
	return nil
end

local function holding(s, t)
	if not s.inBuild then return false end
	local since = tonumber(s.inBuild)
	if since and t >= since and t - since < BUILD_HOLD_SECONDS then return true end
	s.inBuild = nil
	return false
end

-- One look at the queue: confirm or give up sent rebuilds, send at most one
-- new one. Returns whether s changed.
local function jobs(ctx, s, t)
	local changed = false
	local sent = false
	local list
	for ck, job in pairs(s.jobs) do
		local con = tonumber(ck)
		local kind = type(job) == "table" and kindOf(job.kind) or nil
		if not kind or not con then
			s.jobs[ck] = nil
			changed = true
		elseif job.sentAt then
			if not list and not engine.exists(con) then list = select(2, rescan()) end
			local r = confirmed(job, con, list)
			if r then
				local cost = tonumber(job.cost) or 0
				local paid = "no cost"
				-- the param says the step, but the wrapper may have added
				-- nothing (no cargo left, too many stocks): no fitting cost
				local live = job.step > 0 and world.live(r.industry, engine.gameTime()) or nil
				local added = true
				local booked, notBooked, used, cutYears = 0, nil, nil, nil
				if job.step > 0 and not builtIn(kind, live, r.resource) then
					cost = 0
					added = false
					paid = "upgrade not added by the rebuild (see the wrapper's line), no cost"
					ctx.log.warn("rebuilt " .. tostring(job.name) .. " with " .. kind.ID .. " step " .. job.step .. " but without its stocks and rule")
				end
				if cost > 0 then
					local ok, err = world.book(-cost)
					paid = ok and ("cost " .. view.money(cost)) or ("cost not booked: " .. tostring(err))
					if ok then
						booked = cost
						billRing.note(ctx, nil, "upgrades", -cost)
					else
						notBooked = "not_booked"
					end
				end
				-- the bank goes with the industry (a new construction: the
				-- one found by its seed), the step up spends what it needs
				bank.move(s.bank, ck, r.construction)
				local spent = ""
				if added and gatedFor(kind, r) and job.step > (tonumber(job.from) or 0) then
					local need = bank.need(job.from, job.step)
					bank.add(s.bank, r.construction, -need, r.seed)
					spent = string.format(", %.2f years of shipping spent (%.2f left)", need, bank.years(s.bank, r.construction))
					used = need
				elseif added and gatedFor(kind, r) and job.step < (tonumber(job.from) or 0) then
					-- a level down lowers the cap (D-20261116-81): cut here, said
					-- with the rebuild, so the monthly cut is only older saves'
					local most = bank.cap(capSteps(r, world.year()))
					local cut = bank.clamp(s.bank, r.construction, most)
					if cut > 1e-9 then
						spent = string.format(", trade volume cut to %.2f years with the level down (%.2f over)", most, cut)
						cutYears = cut
					end
				end
				paid = paid .. spent
				ctx.log.info(string.format("rebuilt %s: %s step %d -> %d (construction %s -> %s, industry %s -> %s), %s",
					tostring(job.name), kind.ID, tonumber(job.from) or 0, job.step, ck, tostring(r.construction),
					tostring(job.industry), tostring(r.industry), paid))
				local e, e0 = tonumber(r.industry), tonumber(job.industry)
				noteResult(s, added and "built" or "noeffect", job, kind.ID, { e = e, e0 = e0 ~= e and e0 or nil,
					c = tonumber(r.construction), cost = booked, why = notBooked, used = used, cut = cutYears, name = r.name or job.name })
				s.known[ck] = nil
				if kinds.any(r.steps) then s.known[key(r.construction)] = knownEntry(r) end
				s.jobs[ck] = nil
				lastFactors = nil
				changed = true
			elseif t - (tonumber(job.sentAt) or t) >= CONFIRM_SECONDS or t < (tonumber(job.sentAt) or t) then
				ctx.log.warn(string.format("rebuild of %s (construction %s, %s step %d -> %d) not seen after %d s: given up, nothing charged",
					tostring(job.name), ck, kind.ID, tonumber(job.from) or 0, job.step, CONFIRM_SECONDS))
				noteResult(s, "gaveup", job, kind.ID, { e = tonumber(job.industry), c = con })
				s.jobs[ck] = nil
				changed = true
			end
		elseif not sent and not holding(s, t) and not (type(s.stockTest) == "table" and tonumber(s.stockTest.construction) == con) then
			-- (a stock test's rebuild of the same construction goes first:
			-- a second one at once would carry the params of before it)
			sent = true
			-- the chosen cargo goes with it, every key (choice.lua); a job
			-- queued before U2 carries pollution control's first slot only
			-- (job.choice), sent under its new key; the rest is chosen by
			-- the construction script
			local extra = type(job.choices) == "table" and job.choices or nil
			if not extra and type(job.choice) == "string" then extra = { [choice.SLOT_KEYS[1]] = job.choice } end
			local ok, err = world.rebuild(con, { [kind.ID] = job.step }, extra)
			if ok then
				job.sentAt = t
				ctx.log.info(string.format("rebuild sent: %s (construction %s): %s step %d -> %d", tostring(job.name), ck, kind.ID, tonumber(job.from) or 0, job.step))
			else
				ctx.log.warn(string.format("rebuild of %s (construction %s) not sent: %s", tostring(job.name), ck, tostring(err)))
				noteResult(s, "unsent", job, kind.ID, { e = tonumber(job.industry), c = con })
				s.jobs[ck] = nil
			end
			changed = true
		end
	end
	return changed
end

-- the industry the upgrades' cargo is told by (recipe.plan, groups.lua):
-- the original script the wrapper calls and the construction file, as the
-- construction script has them (wrap.run: own.original, own.con)
local function industryOf(r)
	local res = r and r.resource or nil
	return { original = type(res) == "table" and res.original or nil, con = r and r.fileName or nil }
end

-- the industry's rules as its rebuild builds them (recipe.sizedRules: the
-- resource's, with vanilla's consumptionFactor from its params.sizeFactor),
-- so the cargo a plan asks is what the rebuild asks. From the params, not
-- the running stock list: a raw industry's terminateConstructionHook
-- shrinks those rules by its fields after the update the rebuild plans on.
local function rulesOf(r)
	local res = r and r.resource or nil
	return recipe.sizedRules(type(res) == "table" and res.rules or nil, r and r.params or nil)
end

-- the steps a rebuild would build: the industry's with one kind's set,
-- pollution control's left out while it is not built in (factors off)
local function targetSteps(r, kind, step, factorsOn)
	local out = {}
	for id, v in pairs(r.steps or {}) do out[id] = v end
	out[kind.ID] = step
	if not factorsOn then out[pollution.ID] = nil end
	return out
end


-- whether some industry on the map makes cargo c (a resource name), as
-- choice.resolve asks it; nil (cannot be told) when makers (world.makers)
-- is unreadable. A cargo the climate does not have has no id: not made.
local function madeBy(makers)
	if type(makers) ~= "table" then return nil end
	return function(c)
		local id = world.cargoId(c)
		return id ~= nil and makers[id] == true
	end
end

-- whether a cargo (a short name) is one of the map's economy: the only
-- candidates the game script chooses, so the first free one asked while
-- none is made is one of the map's climate. A cargo of another climate
-- still has a type (only hidden, world.cargoVisible), and a stock of it
-- ends the game (create_proposal_data.cpp:1047, 2026-11-26)
local function typed(k) return world.cargoVisible(pollution.cargo(k)) end

-- The cargo the running industry's fitted upgrades were built with, by
-- kind: { [kind id] = { short names } } from world.live (pollution
-- control's rule's stocks, the boost's), a kind left out when it is not
-- fitted, not built in or its stocks cannot be read. An older save's
-- (D-20261120-26 U8: built before the groups, by the key of before) may
-- differ from what its next rebuild builds; what the industry really
-- takes is this, not the plan.
local function builtCargo(steps, live)
	local out = {}
	if type(live) ~= "table" then return out end
	for _, x in ipairs({ { pollution.ID, live.ours ~= nil, live.stocks }, { boost.ID, live.boost ~= nil, live.boostStocks } }) do
		local id, built, stocks = x[1], x[2], x[3]
		if built and (tonumber(type(steps) == "table" and steps[id] or nil) or 0) > 0 and type(stocks) == "table" and #stocks > 0 then
			local list = {}
			for _, st in ipairs(stocks) do
				local name = world.cargoResName(st.cargo)
				if name then list[#list + 1] = pollution.short(name) end
			end
			if #list > 0 then out[id] = list end
		end
	end
	return out
end

-- Whether an industry's params hold none of the choice's keys
-- (choice.KEYS): a construction no rebuild of ours has touched since
-- D-20261120-26's U2, an older save's (every rebuild of ours writes every
-- key, choice.NONE for nothing kept).
local function olderSave(r)
	local p = type(r) == "table" and type(r.params) == "table" and r.params or {}
	for _, k in ipairs(choice.KEYS) do
		if p[k] ~= nil then return false end
	end
	return true
end

-- An older save's pollution control kept as it was built (D-20261120-26,
-- the choice 「古い貨物のまま残す」): the cargo of its stocks (builtCargo),
-- slot by slot in the order they were built, as the slots' memory (the
-- order of before put a replaced cargo last, so a slot may hold another
-- slot's cargo of then: the cargo stays all the same, only which slot a
-- later level up chooses again may differ), so a
-- rebuild of the boost does not move it onto the new tables (and a cargo
-- nobody makes then cannot hold the boost's level up back, D-20261117-43).
-- Only fitting the measure again (taking it out first: the keys cleared
-- with it) chooses by the new tables; a level up keeps it as any kept
-- cargo. nil when the params hold keys (ours chose already), pollution
-- control is not fitted or its stocks cannot be read; a cargo without a
-- type in this game left out (chosen afresh).
local function legacySlots(r, built)
	local steps = type(r) == "table" and r.steps or nil
	if (tonumber(type(steps) == "table" and steps[pollution.ID] or nil) or 0) == 0 or not olderSave(r) then return nil end
	local list = type(built) == "table" and built[pollution.ID] or nil
	if type(list) ~= "table" or #list == 0 then return nil end
	local out = {}
	for k = 1, math.min(#list, #choice.SLOT_KEYS) do
		if typed(list[k]) then out[k] = list[k] end
	end
	return next(out) and out or nil
end

-- The params a rebuild to kind's step carries for the chosen cargo
-- (choice.lua, D-20261120-26 U2): every key, the boost's building
-- material and pollution control's slots, chosen on the map. What the
-- construction keeps stays (a rebuild for another kind, the card's look at
-- it, never changes what was fitted); what it lacks (a slot a step up
-- adds, an upgrade fitted now, an older save's building material) is
-- chosen now. A level up
-- of kind (pollution control's or the boost's next level)
-- keeps its cargo too, the supply already running, but chooses again the
-- one no industry on the map makes any more (its delivery has stopped
-- anyway); removing an upgrade forgets its choice (choice.NONE), and an
-- upgrade not fitted keeps none.
-- getMakers: returns world.makers' set. Returns the params for
-- recipe.plan (the choice and the group, pollution.GROUP_KEY: only the
-- choice is sent with a rebuild), the
-- resolve's result and what the construction kept before (choice.kept).
-- The card counts what the map makes from a count up to 30 s old (its
-- cache, in the GUI state), the request afresh: right after a refinery is
-- built the two may choose differently; the request's is the one built
-- and logged.
-- An older save without the keys: its pollution control keeps the cargo
-- it was built with (built: builtCargo of the running industry,
-- legacySlots); its boost, never chosen from memory but by its level's
-- list, takes the new lists' cargo at its next rebuild (the card says so,
-- renew).
local function choiceParams(r, kind, step, getMakers, built)
	local group = industryGroup(r)
	local res = r.resource or {}
	local steps = r.steps or {}
	local bStep = kind.ID == boost.ID and step or (tonumber(steps[boost.ID]) or 0)
	local pStep = kind.ID == pollution.ID and step or (tonumber(steps[pollution.ID]) or 0)
	local before = choice.kept(r.params)
	local kept = choice.kept(r.params)
	-- (for the log: how a raw industry's boost was built, raw_boost.mode)
	local fitted = tonumber(steps[boost.ID]) or 0
	before.rawMode = fitted > 0 and rawBoost.mode(r.params, fitted, fitted) or nil
	-- only a fitted upgrade's choice is kept: one left in the params by a
	-- rebuild that took the upgrade out without ours (the feature switched
	-- off) is chosen afresh when it is fitted again
	if (tonumber(steps[boost.ID]) or 0) == 0 then kept.material = nil end
	if (tonumber(steps[pollution.ID]) or 0) == 0 then kept.slots = {} end
	local old = legacySlots(r, built)
	if old then
		kept.slots, before.slots = {}, {}
		for k, v in pairs(old) do kept.slots[k], before.slots[k] = v, v end
	end
	local made = madeBy(getMakers and getMakers() or nil)
	local ind = industryOf(r)
	local listGroup = boost.groupOf(res.stocks, { industry = ind, stocks = res.stocks, rules = res.rules })
	-- a raw industry's boost: through workers and food (U6), or an older
	-- save's bridge kept while its level stays (raw_boost.mode)
	local rawMode = listGroup == groups.RAW and rawBoost.mode(r.params, bStep, tonumber(steps[boost.ID]) or 0) or nil
	local function resolve()
		local x = choice.resolve({ group = group, listGroup = listGroup, workers = rawMode == rawBoost.WORKERS,
			stocks = res.stocks, kept = kept, boost = bStep, pollution = pStep, made = made, allowed = typed, legacy = old ~= nil })
		x.rawMode = rawMode
		-- a raw industry's foods: those the map shows (raw_boost.FOODS_KEY),
		-- sent with the rebuild for the construction script, which takes
		-- every food without it
		if listGroup == groups.RAW then x.foods = rawBoost.foodsValue(typed) end
		return x
	end
	local dropped = {}
	if made and step > (tonumber(steps[kind.ID]) or 0) then
		if kind.ID == boost.ID and kept.material and not made(pollution.cargo(kept.material)) then
			dropped.material, kept.material = kept.material, nil
		end
		if kind.ID == pollution.ID then
			for k, v in pairs(kept.slots) do
				if not made(pollution.cargo(v)) then dropped[k], kept.slots[k] = v, nil end
			end
		end
	end
	local picked = resolve()
	-- chosen again only for one that is made: with none made either, the
	-- kept one stays (a level up is not refused for an unmade replacement)
	if next(dropped) then
		local back = false
		if dropped.material and (picked.material == nil or picked.unmade[picked.material]) then kept.material, back = dropped.material, true end
		for k, v in pairs(dropped) do
			if k ~= "material" and (picked.slots[k] == nil or picked.unmade[picked.slots[k]]) then kept.slots[k], back = v, true end
		end
		if back then picked = resolve() end
	end
	local out = choice.params(picked)
	out[pollution.GROUP_KEY] = group
	return out, picked, before
end

-- "material bricks (kept), slot 1 sand (chosen now)" for the request's log
local function choiceLine(picked, before)
	local parts = {}
	local function say(what, v, was)
		if type(v) == "string" then parts[#parts + 1] = what .. " " .. v .. (v == was and " (kept)" or " (chosen now)") end
	end
	say("material", picked.material, before.material)
	for k = 1, #choice.SLOT_KEYS do say("slot " .. k, picked.slots[k], before.slots[k]) end
	-- a raw industry's boost: how it is built, and a move off the bridge
	if type(picked.rawMode) == "string" then
		local was = before.rawMode
		parts[#parts + 1] = "raw boost " .. picked.rawMode .. ((was and was ~= picked.rawMode) and (" (was " .. was .. ")") or "")
	end
	return table.concat(parts, ", ")
end

-- the names of the cargo of needs (recipe.needs) no industry on the map
-- makes (makers: world.makers; nil, unreadable: none held back). A cargo
-- with no type in this game, or one the map's economy hides, is made by no
-- one either (a hidden one is refused before this: planWhy, hiddenIn).
-- Needs of an "or" (any: a raw industry's food, raw_boost.lua) hold
-- nothing back while any one of them is made: only when none is, all of
-- them are named.
local function unmade(needs, makers)
	local out = {}
	if type(makers) ~= "table" then return out end
	local anyOut, anyMade = {}, false
	for _, n in ipairs(needs or {}) do
		local id = world.cargoId(n.cargo)
		local name
		if id == nil then
			name = pollution.short(n.cargo)
		elseif not makers[id] then
			name = world.cargoName(n.cargo)
		end
		if n.any then
			if name then anyOut[#anyOut + 1] = name else anyMade = true end
		elseif name then
			out[#out + 1] = name
		end
	end
	if not anyMade then
		for _, x in ipairs(anyOut) do out[#out + 1] = x end
	end
	return out
end

-- a plan (recipe.plan) with each built kind's needs as the industry was
-- built (builtCargo): what it takes now, for newNeeds
local function asBuilt(plan, built)
	local out = {}
	for id, p in pairs(type(plan) == "table" and plan or {}) do out[id] = p end
	for id, list in pairs(type(built) == "table" and built or {}) do
		local needs = {}
		for i, k in ipairs(list) do needs[i] = { cargo = pollution.cargo(k) } end
		out[id] = { needs = needs }
	end
	return out
end

-- the short names of needs (recipe.needs) as a set
local function needSet(needs)
	local out = {}
	for _, n in ipairs(type(needs) == "table" and needs or {}) do
		local k = n.cargo and pollution.short(n.cargo)
		if k then out[k] = true end
	end
	return out
end

-- The cargo of list (short names) that needs does not ask, as the card
-- names them: what a level up no longer takes (the boost's fifth level
-- replaces every cargo of the fourth, D-20261120-26), or what an older
-- save's stocks hold that its next rebuild drops
local function notIn(list, needs)
	local want, out = needSet(needs), {}
	for _, k in ipairs(type(list) == "table" and list or {}) do
		if not want[k] then out[#out + 1] = world.cargoName(pollution.cargo(k)) end
	end
	return out
end

-- whether the built cargo (short names) is not what needs asks (as sets)
local function differs(list, needs)
	local want, have = needSet(needs), {}
	for _, k in ipairs(type(list) == "table" and list or {}) do
		have[k] = true
		if not want[k] then return true end
	end
	for k in pairs(want) do if not have[k] then return true end end
	return false
end

-- What a step would newly ask of the map (D-20261117-43): its own cargo,
-- and the cargo another kind fitted would switch to (two kinds asking the
-- same cargo, the later built takes a replacement: recipe.plan). plan: the
-- step's recipe.plan; current: the plan as the industry is now (asBuilt:
-- an older save's stocks as they were built, so a kind that its rebuild
-- moves to the new tables' cargo counts as asking it)
local function newNeeds(plan, kind, current)
	local out = {}
	for _, n in ipairs(plan[kind.ID] and plan[kind.ID].needs or {}) do out[#out + 1] = n end
	for id, p in pairs(plan) do
		if id ~= kind.ID then
			local was = {}
			for _, n in ipairs(current[id] and current[id].needs or {}) do was[pollution.short(n.cargo)] = true end
			for _, n in ipairs(p.needs or {}) do
				if not was[pollution.short(n.cargo)] then out[#out + 1] = n end
			end
		end
	end
	return out
end

-- The short names of the cargo a plan (recipe.plan, every kind) would
-- stock that the map's economy hides (world.cargoVisible). The engine
-- asserts on such a stock when the rebuild's proposal is made and the game
-- ends (create_proposal_data.cpp:1047, IsVisible: a subarctic crop farm's
-- vegetables on 2026-11-26), which no pcall here catches; so a step that
-- would build one is refused before it is sent, and not offered.
local function hiddenIn(plan)
	local out, seen = {}, {}
	for _, kind in ipairs(kinds.APPLY) do
		local p = type(plan) == "table" and plan[kind.ID] or nil
		for _, n in ipairs(p and p.needs or {}) do
			local k = n.cargo and pollution.short(n.cargo)
			if k and not seen[k] and not world.cargoVisible(n.cargo) then
				seen[k] = true
				out[#out + 1] = k
			end
		end
	end
	return out
end

-- why a step cannot be built on this industry (recipe.plan over every
-- kind it would then have), nil when it can
local function planWhy(r, kind, step, factorsOn, choice)
	local res = r.resource or {}
	local plan = recipe.plan(res.stocks, rulesOf(r), targetSteps(r, kind, step, factorsOn), choice, industryOf(r))
	local own = plan[kind.ID]
	if own and own.why then
		if own.why == "no cargo" then return "no cargo left to ask for" end
		return own.why
	end
	for _, k in ipairs(kinds.APPLY) do
		local p = plan[k.ID]
		if p and p.why then return k.ID .. " would not fit any more: " .. p.why end
	end
	local hidden = hiddenIn(plan)
	if #hidden > 0 then return "its rebuild would stock a cargo this map's economy does not have (" .. table.concat(hidden, ", ") .. "): the game would end" end
	return nil
end

-- The shipping gate (D-20261116-69): { ok, have, need } for a step up
-- from `from` to `to` (years of shipping saved, years needed)
local function gate(s, con, from, to)
	local have, need = bank.years(s and s.bank, con), bank.need(from, to)
	return { ok = have + 1e-9 >= need, have = have, need = need }
end

-- A request from the card: { construction, kind, step }. Checked here
-- again (the card may be stale): the construction is an industry we
-- wrapped, its input is on (kinds that need it), the step is available
-- this year, the shipping bank pays for it (gated kinds, a step up), and
-- the rebuild can build it.
local function request(ctx, param)
	if type(param) ~= "table" then return end
	local kind = kinds.BY_ID[param.kind or pollution.ID]
	local con, step = tonumber(param.construction), tonumber(param.step)
	if not kind or not con or not step or step % 1 ~= 0 or step < 0 or step > #kind.STEPS then
		ctx.log.warn("request ignored, bad parameters: construction " .. tostring(param.construction) .. " kind " .. tostring(param.kind) .. " step " .. tostring(param.step))
		return
	end
	local s = ctx.state:get()
	if ctx.state:broken() then return end
	tables(s)
	local r = world.readConstruction(con)
	local job = s.jobs[key(con)]
	local factorsOn = ctx.isOn("emission_factors") == true
	local current = r and (tonumber((r.steps or {})[kind.ID]) or 0) or 0
	-- what the map makes (D-20261117-43, -56): counted afresh, once,
	-- requests are rare
	local makers, makersErr, counted = nil, nil, false
	local function getMakers()
		if not counted then
			counted = true
			makers, makersErr = world.makers()
		end
		return makers
	end
	-- the cargo the fitted upgrades were built with (an older save's
	-- pollution control keeps it, legacySlots; U8), read once
	local built, read = nil, false
	local function getBuilt()
		if not read then
			read = true
			local okL, live = pcall(world.live, r.industry, engine.gameTime())
			built = builtCargo(r.steps, okL and live or nil)
			-- an older save's pollution control whose stocks cannot be read
			-- loses its memory here (chosen by the new tables): said once
			if (tonumber(r.steps and r.steps[pollution.ID]) or 0) > 0 and olderSave(r) and not built[pollution.ID] then
				ctx.log.warn("construction " .. tostring(con) .. ": an older save's pollution control stocks could not be read (" .. tostring(okL and "none" or live) .. "): its cargo is chosen by the new tables")
			end
		end
		return built
	end
	local chosen, picked, before = {}, nil, nil
	-- code: the refusal's for its event (one for each line's why)
	local why, code
	if job and job.sentAt then
		why, code = "its rebuild is under way", "under_way"
	elseif job and (job.kind or pollution.ID) ~= kind.ID then
		why, code = "another upgrade (" .. tostring(job.kind or pollution.ID) .. ") waits for its rebuild", "other_waiting"
	elseif type(s.stockTest) == "table" and tonumber(s.stockTest.construction) == con then
		-- two rebuilds of one construction at once: the later one would
		-- carry the params of before the first
		why, code = "the stock test's rebuild is under way", "stock_test"
	elseif kind.NEEDS_FACTORS and not factorsOn then
		why, code = "pollution factors are off", "factors_off"
	elseif not r then
		why, code = "no such industry", "gone"
	elseif not r.wrapped then
		why, code = "industry not wrapped (" .. tostring(r.fileName) .. ")", "not_wrapped"
	elseif kind.NEEDS_INPUT and r.inputOff and step > 0 then
		why, code = "its input is off", "input_off"
	elseif step == current and not job then
		why, code = "already fitted", "already"
	elseif step > kind.unlocked(world.year()) then
		why, code = "step " .. step .. " not available before " .. tostring(kind.STEPS[step].year), "not_yet"
	elseif kind.ONE_STEP and step > current + 1 then
		why, code = "one step at a time (fitted " .. current .. ")", "one_step"
	elseif gatedFor(kind, r) and step > current and not gate(s, con, current, step).ok then
		local g = gate(s, con, current, step)
		why, code = string.format("not enough shipped: %.2f of %.2f years", g.have, g.need), "trade_volume"
	elseif step > 0 then
		chosen, picked, before = choiceParams(r, kind, step, getMakers, getBuilt())
		why = planWhy(r, kind, step, factorsOn, chosen)
		code = why and "plan" or nil
	end
	-- a step up asking a cargo no industry on the map makes yet: it could
	-- not work (D-20261117-43)
	if not why and step > current then
		local res = r.resource or {}
		local plan = recipe.plan(res.stocks, rulesOf(r), targetSteps(r, kind, step, factorsOn), chosen, industryOf(r))
		local now = recipe.plan(res.stocks, rulesOf(r), targetSteps(r, kind, current, factorsOn), choiceParams(r, kind, current, getMakers, getBuilt()), industryOf(r))
		-- as the industry was built (an older save's stocks, U8)
		now = asBuilt(now, getBuilt())
		getMakers()
		if not makers then ctx.log.warn("what the map makes could not be counted (" .. tostring(makersErr) .. "): " .. kind.ID .. " step " .. step .. " not held back for it") end
		local missing = unmade(newNeeds(plan, kind, now), makers)
		if #missing > 0 then why, code = "no industry on the map makes " .. table.concat(missing, ", "), "unmade" end
	end
	-- a refusal is the player's event too (the card may be stale); only
	-- the event is written, nothing else of the slice
	local function refuse(c, extra)
		local ev = { k = "refuse", by = "player", why = c, e = r and tonumber(r.industry) or nil, c = con, kind = kind.ID,
			from = current, to = step, name = r and r.name or nil }
		for k2, v in pairs(extra or {}) do ev[k2] = v end
		note(s, ev)
		ctx.state:set(s)
	end
	if why then
		ctx.log.warn("request ignored: construction " .. con .. " " .. kind.ID .. " step " .. step .. ": " .. why)
		refuse(code, code == "plan" and { whyText = string.sub(tostring(why), 1, 120) } or nil)
		return
	end
	local cost = step > current and kind.cost(step, priceIndex.value(ctx), factsOf(r.industry, r.resource)) or 0
	-- not without the money (the card greys it, but may be stale); the
	-- cost is billed after the rebuild, so this is checked before it.
	-- Unreadable money (false) or none to limit (nil): let it through
	local balance = cost > 0 and world.balance() or nil
	if type(balance) == "number" and balance < cost then
		ctx.log.warn(string.format("request ignored: construction %s %s step %d: not enough money (balance %s, cost %s)",
			tostring(con), kind.ID, step, view.money(balance), view.money(cost)))
		refuse("poor", { cost = cost })
		return
	end
	-- removing (step 0) chooses nothing: its rebuild keeps the params
	-- but for the step, the choice cleared with the kind's step (choice.NONE)
	if not picked then
		chosen, picked, before = choiceParams(r, kind, step, getMakers, r and getBuilt() or nil)
	end
	local line = choiceLine(picked, before)
	-- a job not sent yet is replaced (the same kind: another kind is
	-- refused above): said with the ask, with the ask it replaces (that
	-- one gets no result)
	local replaced = job and not job.sentAt and tonumber(job.step) or nil
	local askN = note(s, { k = "ask", by = "player", e = tonumber(r.industry), c = con, kind = kind.ID, from = current, to = step,
		cost = cost, replaced = replaced, replacedAsk = replaced and tonumber(job.askN) or nil, name = r.name })
	s.jobs[key(con)] = { kind = kind.ID, step = step, from = current, seed = r.seed, cost = cost, name = r.name, industry = r.industry,
		choices = choice.params(picked), by = "player", askN = askN }
	ctx.state:set(s)
	ctx.log.info(string.format("requested %s (construction %s): %s step %d -> %d (%s), fitting cost %s%s",
		tostring(r.name), con, kind.ID, current, step, stepName(kind, step, industryGroup(r)), view.money(cost),
		line ~= "" and (", cargo: " .. line) or ""))
end

local function markBuild(ctx, name)
	local s = ctx.state:get()
	if ctx.state:broken() then return end
	if name == PRE_BUILD then
		s.inBuild = os.time()
	else
		if not s.inBuild then return end
		s.inBuild = nil
	end
	ctx.state:set(s)
end

------------------------------------------------------------------------
-- the stock limit test (stock_test.lua, D-20261117-54): sent by hand
------------------------------------------------------------------------

local function stockSay(msg) logs.say("stock_test: " .. msg) end

-- the cargo some industry on the map makes, as resource names by id (the
-- game's other cargo, after the upgrades' eight: stock_test.candidates)
-- (written as the upgrades write theirs, pollution.cargo, and kept only
-- when that finds the same id: the engine's name may differ in its prefix
-- or extension, and a name the construction cannot resolve would look
-- like the stock limit)
local function madeNames()
	local makers = world.makers() or {}
	local ids = {}
	for id in pairs(makers) do ids[#ids + 1] = id end
	table.sort(ids)
	local out = {}
	for _, id in ipairs(ids) do
		local name = world.cargoResName(id)
		local c = name and pollution.cargo(pollution.short(name)) or nil
		if c and world.cargoId(c) == id then out[#out + 1] = c end
	end
	return out
end

-- { industry = entity, stocks = n } or { industry = entity, reset = true }
-- (one = true: one booster for all the added stocks); queued here, sent by
-- update, the same way as the upgrades' rebuilds, but outside their queue
-- and recipe.MAX_STOCKS. Kept in the slice (s.stockTest), as the jobs are:
-- the event and update may come in different workers
local function stockRequest(ctx, param)
	if type(param) ~= "table" then return stockSay("ignored: no parameters") end
	local s = ctx.state:get()
	if ctx.state:broken() then return stockSay("ignored: the state cannot be read") end
	tables(s)
	local stockJob = type(s.stockTest) == "table" and s.stockTest or nil
	local ind = tonumber(param.industry)
	local r = ind and world.read(ind) or nil
	local why
	local total = param.reset == true and 0 or tonumber(param.stocks)
	if not ind then
		why = "no industry given"
	elseif not r then
		why = "no such industry " .. tostring(param.industry)
	elseif stockJob then
		why = "the test rebuild of construction " .. tostring(stockJob.construction) .. " is under way"
	elseif not r.wrapped then
		why = "industry not wrapped (" .. tostring(r.fileName) .. ")"
	elseif total == nil or total ~= total or total % 1 ~= 0 or total < 0 or total > stockTest.MAX_TOTAL or (total == 0 and param.reset ~= true) then
		why = "bad stocks " .. tostring(param.stocks) .. " (1 to " .. stockTest.MAX_TOTAL .. ", or reset = true)"
	elseif total > 0 and r.inputOff then
		why = "its input is off"
	elseif s.jobs[key(r.construction)] then
		why = "an upgrade waits for its rebuild"
	end
	if why then return stockSay("ignored: " .. why) end
	local sl = world.stockList(r.industry)
	local before = sl and #sl.stocks or nil
	local cargo = total > 0 and stockTest.candidates(madeNames(), world.passengerName()) or nil
	-- a mark the construction did not carry yet: a small count (params may
	-- not hold a clock's value exactly)
	local run = stockTest.run(r.params) % 1000 + 1
	s.stockTest = { construction = r.construction, industry = r.industry, seed = r.seed, name = r.name, total = total, run = run,
		before = before, one = param.one == true, extra = stockTest.params(total, cargo, param.one == true, run) }
	-- the chosen cargo goes with it too: an industry fitted before the
	-- choice existed gets one here, as with the upgrades' own rebuilds
	-- (choiceParams; only the choice's keys: the rest is for the plan)
	local okL, live = pcall(world.live, r.industry, engine.gameTime())
	local chosen = choiceParams(r, pollution, tonumber(r.steps and r.steps[pollution.ID]) or 0, world.makers,
		builtCargo(r.steps, okL and live or nil))
	for _, k in ipairs(choice.KEYS) do s.stockTest.extra[k] = chosen[k] end
	ctx.state:set(s)
	stockSay(string.format("requested %s (construction %s, industry %s): %s (now %s stocks)%s",
		tostring(r.name), tostring(r.construction), tostring(r.industry),
		total > 0 and (total .. " stocks" .. (param.one == true and ", one rule" or "")) or "reset", tostring(before),
		cargo and (", " .. #cargo .. " cargo offered: " .. stockTest.names(cargo)) or ""))
end

-- the test's stocks of a running stock list: the input stocks its boosters
-- consume, as resource names
local function testStocks(sl)
	local used, rules = {}, 0
	for _, rule in ipairs(sl.rules) do
		if stockTest.isOurs(rule) then
			rules = rules + 1
			for j, n in ipairs(type(rule.input) == "table" and rule.input[1] or {}) do
				if (tonumber(n) or 0) > 0 then used[j] = true end
			end
		end
	end
	local enum
	pcall(function() enum = api.type.enum.StockListType.InputStock end)
	local names, pos = {}, 0
	for _, st in ipairs(sl.stocks) do
		if recipe.isInputStock(st, enum) then
			pos = pos + 1
			if used[pos] then names[#names + 1] = world.cargoResName(st.cargoType) or tostring(st.cargoType) end
		end
	end
	return names, rules
end

-- One look at the test: send it, or confirm it (the same construction with
-- the test's total in its params, or a new one with the same seed), or
-- give it up. Returns whether s changed.
local function stockLook(s, t)
	local job = s.stockTest
	if type(job) ~= "table" or type(job.extra) ~= "table" or not tonumber(job.construction) then
		s.stockTest = nil
		return true
	end
	if not job.sentAt then
		if holding(s, t) then return false end
		local ok, err = world.rebuild(job.construction, {}, job.extra)
		if not ok then
			s.stockTest = nil
			stockSay("rebuild of " .. tostring(job.name) .. " (construction " .. tostring(job.construction) .. ") not sent: " .. tostring(err))
			return true
		end
		job.sentAt = t
		return true
	end
	local function done(r) return r and stockTest.run(r.params) == job.run end
	local r = world.readConstruction(job.construction)
	if not done(r) and not r and job.seed ~= nil then
		r = nil
		for _, x in ipairs(select(2, rescan()) or {}) do
			if x.seed == job.seed and done(x) then r = x end
		end
	end
	if done(r) then
		s.stockTest = nil
		local sl = world.stockList(r.industry)
		local ids = string.format("construction %s -> %s, industry %s -> %s", tostring(job.construction), tostring(r.construction),
			tostring(job.industry), tostring(r.industry))
		if not sl then
			stockSay("rebuilt " .. tostring(job.name) .. " (" .. ids .. "): rebuild ok, but its stock list cannot be read")
		else
			local names, rules = testStocks(sl)
			local short = {}
			for i, c in ipairs(names) do short[i] = pollution.short(c) end
			local wanted = job.total > 0 and (" (wanted " .. job.total .. ", before " .. tostring(job.before) .. ")") or (" (reset, before " .. tostring(job.before) .. ")")
			local miss = job.total > 0 and #sl.stocks < job.total and "; SHORT of the total, see the wrapper's stock_test line" or ""
			stockSay(string.format("rebuilt %s (%s): rebuild ok, %d stocks%s, test stocks %d: %s; %d rules, %d test boosters (boostFactor %s)%s",
				tostring(job.name), ids, #sl.stocks, wanted, #names, #short > 0 and table.concat(short, ", ") or "none",
				#sl.rules, rules, tostring(stockTest.BOOST), miss))
		end
		-- the upgrades follow the industry to a new construction, as after
		-- their own rebuilds
		local ck = key(job.construction)
		if ck ~= key(r.construction) then
			bank.move(s.bank, ck, r.construction)
			s.known[ck] = nil
			if kinds.any(r.steps) then s.known[key(r.construction)] = knownEntry(r) end
			lastFactors = nil
		end
		return true
	end
	if t - job.sentAt >= CONFIRM_SECONDS or t < job.sentAt then
		s.stockTest = nil
		stockSay(string.format("rebuild of %s (construction %s, %s) not seen after %d s: rejected (a collision, or the engine refused it) or the game is paused",
			tostring(job.name), tostring(job.construction), job.total > 0 and (job.total .. " stocks") or "reset", CONFIRM_SECONDS))
		return true
	end
	return false
end

-- every kind at none (switching off)
local function noSteps()
	local out = {}
	for _, kind in ipairs(kinds.LIST) do out[kind.ID] = 0 end
	return out
end

F.gameScript = {
	-- EV_APPLY comes from the card as a command; EV_READ is a GUI event
	-- (fireGuiScriptEvent), which reaches guiHandleEvent only when the name
	-- is subscribed on the engine side (aom_window, Dashboard Export)
	events = { view.EV_APPLY, view.EV_READ, PRE_BUILD, POST_BUILD, stockTest.EV },
	stateVersion = 1,
	-- emissionFactors: { [industry] = f } for emission_factors (factors.KEY);
	-- swapFactors: { [industry] = f } where only ours runs (factors.SWAP_KEY);
	-- known: { [construction] = { industry, step (pollution control's),
	-- steps ({ [kind id] = step }), seed, fileName, name, closing } } the
	-- fitted industries (a full scan monthly, and after each rebuild); jobs:
	-- { [construction] = { kind (nil: pollution, older saves), step, from,
	-- seed, cost, name, industry, sentAt (os.time) } } rebuilds asked for,
	-- one per industry; month: the last monthly pass; working: how many
	-- fitted measures work; inBuild: os.time of a build's pre event without
	-- its post; stockTest: the stock limit test's rebuild (stockRequest),
	-- one at a time; recent: the last RECENT_MAX events (note), seq: the
	-- events numbered so far (both kept through a switch-off); a job's by
	-- and askN: who asked, and its ask event's n
	init = init,
	update = function(ctx, _dt)
		local t = os.time()
		if lastLook and t >= lastLook and t - lastLook < LOOK_SECONDS then return end
		lastLook = t
		local now = engine.gameTime()
		local month = monthOf(now)
		if not month then return end
		local s = ctx.state:get()
		if ctx.state:broken() then return end
		tables(s)
		local changed = false
		if s.month ~= month then
			monthly(ctx, s, month)
			lastFactors = nil
			changed = true
		end
		if next(s.jobs) ~= nil and jobs(ctx, s, t) then changed = true end
		if s.stockTest ~= nil and stockLook(s, t) then changed = true end
		if not lastFactors or t < lastFactors or t - lastFactors >= FACTOR_SECONDS then
			lastFactors = t
			if refreshFactors(s, now) then changed = true end
		end
		if changed then ctx.state:set(s) end
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if name == view.EV_APPLY then
			request(ctx, param)
		elseif name == PRE_BUILD or name == POST_BUILD then
			markBuild(ctx, name)
		elseif name == stockTest.EV then
			-- a test sent by hand: only with the development test tools on
			if devTests.on(ctx) then stockRequest(ctx, param) else devTests.refuse(name) end
		end
		return nil
	end,
	-- Switched off (the wrap is gone with the load that switched it off):
	-- every fitted industry is rebuilt, which gives it its vanilla stocks and
	-- rules back (every kind's param set to none for a later switch-on), and
	-- the factors go (emission_factors reads this slice).
	onDisable = function(ctx)
		local s = tables(ctx.state:get())
		-- an unreadable state would look like nothing fitted: fail, so the
		-- core tries again (up to 5 times)
		if ctx.state:broken() then error("state unreadable: the fitted industries are not known yet") end
		-- every fitted industry now (the monthly list may miss one placed
		-- or rebuilt since)
		local known, list = rescan()
		for ck in pairs(s.jobs) do known[ck] = known[ck] or true end
		-- the stock test's stocks come out too (an industry with only those)
		local tested = {}
		for _, r in ipairs(list or {}) do
			if stockTest.total(r.params) > 0 then
				known[key(r.construction)] = known[key(r.construction)] or true
				tested[key(r.construction)] = stockTest.params(0, nil, false, stockTest.run(r.params) % 1000 + 1)
			end
		end
		-- a raw industry's productivity of AoM's workers script (the bonus x
		-- the boost, or 1.0 while its arrivals fell short of half the larger
		-- capacity, workers_script.lua) would stay with vanilla's script,
		-- which writes it only at an arrival or when the oldest expires: set
		-- now to what vanilla counts at the capacity the rebuild gives back
		-- (world.personCapacity, as industryutil reads it; else vanilla's 20)
		local okD, deps = pcall(workersScript.deps)
		local restored, notSet = 0, 0
		if okD then
			local now = engine.gameTime()
			for _, r in ipairs(list or {}) do
				if (tonumber((r.steps or {})[boost.ID]) or 0) > 0 and rawBoost.builds(groups.RAW, r.params) then
					local cap = world.personCapacity(r.params, r.resource) or rawBoost.VANILLA_CAPACITY
					local okR, did = pcall(workersScript.backToVanilla, deps, r.industry, cap, now)
					if okR and did then restored = restored + 1 elseif not okR then notSet = notSet + 1 end
				end
			end
		else
			ctx.log.info("switched off: the raw industries' worker bonus not set back (" .. tostring(deps) .. "): vanilla's sets it at their next arrival")
		end
		if notSet > 0 then
			ctx.log.info("switched off: " .. notSet .. " raw industries' worker bonus not set back: vanilla's sets it at their next arrival")
		end
		local n, failed = 0, 0
		for ck in pairs(known) do
			local con = tonumber(ck)
			if con and engine.exists(con) then
				local ok = world.rebuild(con, noSteps(), tested[ck])
				if ok then n = n + 1 else failed = failed + 1 end
			end
		end
		ctx.log.info("switched off: " .. n .. " fitted industries rebuilt without their upgrades" ..
			(failed > 0 and (", " .. failed .. " could not be") or "") .. "; factors cleared" ..
			(restored > 0 and ("; " .. restored .. " raw industries' worker bonus back to vanilla's") or ""))
		lastLook, lastFactors = nil, nil
		-- the shipping saved stays (it is the player's, D-20261116-69)
		local fresh = init(ctx)
		fresh.bank = s.bank
		-- the events and their numbers too: numbered afresh after a
		-- switch-on, they would take the numbers of the ones before
		fresh.recent, fresh.seq = s.recent, s.seq
		-- dropped: the rebuilds asked for that go without a result
		note(fresh, { k = "off", by = "auto", count = n, failed = failed, dropped = count(s.jobs) })
		ctx.state:set(fresh)
	end,
}

------------------------------------------------------------------------
-- GUI: the card's model
------------------------------------------------------------------------

local TICK_SECONDS = 2
local TICK_FRAMES = 120
-- per GUI Lua state: the TICK (by the clock; by frames, the first and
-- every TICK_FRAMES-th, where it cannot be read), and one line for a
-- failing read (the card reads every 2 s)
local tick, cardFailLogged = clock.ticker(TICK_SECONDS, TICK_FRAMES, { firstFrame = true }), false

local function namedNeeds(needs)
	local out = {}
	for i, n in ipairs(needs or {}) do out[i] = { name = world.cargoName(n.cargo), icon = world.cargoIcon(n.cargo), perYear = n.perYear } end
	return out
end

-- the card's count of what the map makes (D-20261117-43): kept for
-- MAKERS_SECONDS of application time (the cards read every 2 s, and the
-- count walks every industry), whatever card reads it; by MAKERS_READS
-- reads where the time cannot be read
local MAKERS_SECONDS, MAKERS_READS = 30, 15
local makersCache = { at = nil, reads = 0, set = nil, counted = false }
local function cardMakers()
	local c, now = makersCache, clock.now()
	local stale
	if not c.counted then
		stale = true
	elseif now and c.at then
		stale = now < c.at or now - c.at >= MAKERS_SECONDS
	else
		stale = c.reads >= MAKERS_READS
	end
	if stale then
		c.at, c.reads, c.set, c.counted = now, 0, world.makers(), true
	end
	c.reads = c.reads + 1
	return c.set
end

-- what the card shows for one industry (view.model input); main thread
local function cardData(ctx, industry)
	local r = world.read(industry)
	if not r then return { status = "gone" } end
	if not r.wrapped then return { status = "not_wrapped" } end
	local factorsOn = ctx.isOn("emission_factors") == true
	local index = priceIndex.value(ctx)
	local res = r.resource or {}
	local gs = ctx.gameState and ctx.gameState:get() or nil
	local job = gs and type(gs.jobs) == "table" and gs.jobs[key(r.construction)] or nil
	-- the money: a fitting it cannot pay is shown greyed (the closure
	-- card's way), and the request is refused again in the game script
	local d = { status = "ok", construction = r.construction, sections = {}, balance = world.balance(), factorsOn = factorsOn,
		-- the steps' names by it (the raw industries' pollution control)
		group = industryGroup(r),
		pending = job and { kind = job.kind or pollution.ID, step = job.step } or nil,
		-- the card's line says the extension is stopped: only with "Stop"
		noAutoExtend = autoExtend.stopped(ctx.optionsOf and ctx.optionsOf("industry_auto_extend_off") or nil) }
	local live = kinds.any(r.steps) and (world.live(industry, engine.gameTime()) or {}) or {}
	-- the cargo the fitted upgrades were built with (an older save's may
	-- not be the new tables', D-20261120-26 U8)
	local built = builtCargo(r.steps, live)
	local makers = cardMakers()
	local function getMakers() return makers end
	local year = world.year()
	local facts = factsOf(industry, res)
	-- a raw industry's boost (U6): through workers and food, or an older
	-- save's bridge until its level changes (raw_boost.mode)
	local rawGroup = boost.groupOf(res.stocks, { industry = industryOf(r), stocks = res.stocks, rules = res.rules }) == groups.RAW
	d.raw = rawGroup or nil
	for _, kind in ipairs(kinds.LIST) do
		local step = tonumber(r.steps[kind.ID]) or 0
		local sec = { kind = kind.ID, status = "ok", step = step, options = {} }
		d.sections[#d.sections + 1] = sec
		if kind.NEEDS_FACTORS and not factorsOn then
			sec.status = "factors_off"
		elseif kind.NEEDS_INPUT and r.inputOff then
			sec.status = "input_off"
		else
			if step > 0 then
				-- the effect against vanilla, as the options show it (the
				-- factor handed to emission_factors also takes pollution
				-- control's booster step back out)
				local ownStocks, running, missing
				if kind.ID == pollution.ID then
					ownStocks, running, missing = live.stocks, live.running == true, live.ours == nil
				elseif kind.ID == storage.ID then
					local fitted = storage.fitted(res.stocks, live.all)
					ownStocks, running, missing = {}, fitted, not fitted
				else
					ownStocks, running, missing = live.boostStocks, live.boostRunning == true, live.boost == nil
				end
				local stocks, shown = {}, {}
				for i, st in ipairs(ownStocks or {}) do
					local name, icon = world.cargoName(st.cargo), world.cargoIcon(st.cargo)
					-- the lot x its rule's cycles (world.live: a raw industry's
					-- food runs a rule of its own rate), else x recipe.RATE
					local per = tonumber(st.perYear) or (tonumber(st.lot) or 0) * recipe.RATE
					-- the lot tells the card a stock too low for a cycle
					stocks[i] = { name = name, icon = icon, count = st.count, capacity = st.capacity, lot = st.lot, perYear = per }
					shown[i] = { name = name, icon = icon, perYear = per }
				end
				sec.live = { running = running, effect = kind.effect(step), stocks = stocks, missing = missing }
				-- a raw industry's boost: AoM's multiplied bonus seen (world.live;
				-- false kept as false, not lost to an and/or)
				if kind.ID == boost.ID and live.boostFood then sec.live.applied = live.boostApplied end
				-- what the built rule asks (the real amounts), else the estimate
				local plan = recipe.plan(res.stocks, rulesOf(r), targetSteps(r, kind, step, factorsOn), choiceParams(r, kind, step, getMakers, built), industryOf(r))[kind.ID]
				sec.needs = #shown > 0 and shown or namedNeeds(plan and plan.needs)
				-- built with other cargo than its next rebuild builds (an older
				-- save, built before the groups): it runs on what it has until
				-- then, and the card says what it will take (U8). Only an older
				-- save's (no choice key yet): its boost takes the new lists at
				-- any rebuild of ours; its pollution control keeps its cargo
				-- (legacySlots) unless the boost's level now asks one of them
				-- (a machine works' chemicals), then any rebuild chooses that
				-- slot again. A construction ours rebuilt builds what its keys
				-- say, so the note's "earlier version" could not be true there.
				if olderSave(r) and built[kind.ID] and plan and not plan.why and differs(built[kind.ID], plan.needs) then
					sec.renew = { names = {} }
					for _, n in ipairs(namedNeeds(plan.needs)) do sec.renew.names[#sec.renew.names + 1] = n.name end
				end
				sec.upkeep = (kind.ID == boost.ID and live.boostLegacy) and boost.legacyUpkeep(live.boostLegacy, index, facts) or kind.upkeep(step, index, facts)
				if kind.ID == boost.ID and rawGroup then
					if rawBoost.mode(r.params, step, step) == rawBoost.BRIDGE then
						-- the bridge's cargo until the level changes (an older save)
						sec.bridge = true
					else
						-- the food is an "or": the card says any one feeds it
						sec.any = true
					end
				end
			end
			-- a raw industry's workers as vanilla's bonus counts them (the
			-- boost's card): now, and what the bonus wants of the capacity
			if kind.ID == boost.ID and rawGroup then
				local w = world.workers(industry) or {}
				sec.workers = { capacity = w.capacity, visitors = w.visitors, need = rawBoost.workersNeeded(w.capacity) }
			end
			if gatedFor(kind, r) then
				-- the next step's need (what the card shows); every option
				-- is checked on its own below
				sec.gate = gate(gs, r.construction, step, step + 1)
				sec.gate.last = step >= #kind.STEPS
				-- the card shows the bank as cargo with it (D-20261116-82)
				sec.gate.capacity = facts.capacity
				-- the next level not out yet: nothing is saved until its year
				-- (D-20261119-11, saveUp), the card says from when
				local nxt = kind.STEPS[step + 1]
				if year and nxt and kind.unlocked(year) <= step then
					sec.gate.from = nxt.year
					-- an older save not cut yet (the cut is at the month): shown
					-- as the month will leave it, not full beside "from 1920"
					sec.gate.have = math.min(sec.gate.have, bank.cap(capSteps(r, year)))
					sec.gate.ok = sec.gate.have + 1e-9 >= sec.gate.need
				end
			end
			local top = kind.unlocked(year)
			-- one level up at a time, any level down (D-20261116-69; pollution
			-- control too since D-20261201-11)
			local function offered(i)
				if i == step then return false end
				if kind.ONE_STEP then return i < step or i == step + 1 end
				return true
			end
			local now = asBuilt(recipe.plan(res.stocks, rulesOf(r), targetSteps(r, kind, step, factorsOn), choiceParams(r, kind, step, getMakers, built), industryOf(r)), built)
			for i = 1, top do
				if offered(i) then
					-- pollution control's first steps: the cargo the rebuild
					-- would choose now (the request chooses it the same way)
					local plan = recipe.plan(res.stocks, rulesOf(r), targetSteps(r, kind, i, factorsOn), choiceParams(r, kind, i, getMakers, built), industryOf(r))
					-- a level left with no cargo at all (every candidate the
					-- industry's own or the other upgrade's): shown, not
					-- offered, with why (D-20261120-26 U2); any other misfit
					-- (too many stocks) left out as before
					local fits, noCargo = true, false
					for id, p in pairs(plan) do
						if p.why == "no cargo" and id == kind.ID then
							noCargo = true
						elseif p.why then
							fits = false
						end
					end
					-- a level whose rebuild would stock a cargo the map hides
					-- (hiddenIn: it would end the game) is not offered
					if fits and #hiddenIn(plan) > 0 then fits = false end
					if fits then
						local needs = plan[kind.ID] and plan[kind.ID].needs
						local g = (gatedFor(kind, r) and i > step) and gate(gs, r.construction, step, i) or nil
						sec.options[#sec.options + 1] = { step = i, open = g == nil or g.ok, need = g and g.need, have = g and g.have,
							cost = i > step and kind.cost(i, index, facts) or 0,
							upkeep = kind.upkeep(i, index, facts), needs = namedNeeds(needs), noCargo = noCargo or nil,
							-- a raw industry's level through workers and food: its
							-- person capacity, any one food (U6)
							capacity = (kind.ID == boost.ID and rawGroup and needs and needs[1] and needs[1].any) and rawBoost.capacity(i) or nil,
							any = (needs and needs[1] and needs[1].any) or nil,
							-- a step up asking a cargo nobody makes yet (D-20261117-43)
							unmade = i > step and unmade(newNeeds(plan, kind, now), makers) or {},
							-- the cargo the industry takes now that this level no longer
							-- asks (the boost's fifth level replaces the fourth's, U9)
							dropped = (i > step and built[kind.ID] and not noCargo) and notIn(built[kind.ID], needs) or nil }
					end
				end
			end
			if top < #kind.STEPS then sec.locked = top + 1 end
		end
	end
	return d
end

F.gui = {
	update = function(_ctx)
		if not tick() then return end
		if api and api.gui and api.gui.fireReactEvent then pcall(api.gui.fireReactEvent, view.EV_TICK, {}) end
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if name ~= view.EV_READ then return nil end
		local lang = text.language()
		local function tr(k) return text.get(F.id, k, F.strings[k], lang) end
		local industry = type(param) == "table" and tonumber(param.industry) or nil
		local ok, d = pcall(cardData, ctx, industry)
		if not ok then
			if not cardFailLogged then ctx.log.warn("card data failed (once per GUI state): " .. tostring(d)) end
			cardFailLogged = true
			d = { status = "gone" }
		end
		return view.model(d, tr, lang)
	end,
}

return F
