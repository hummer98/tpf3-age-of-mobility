-- cargo_base_fare: every freight item pays a base charge F (1900 money)
-- once, on top of vanilla's distance price: [i] = 1 + F / basePrice[i]
-- (D-20261216-05). The price index and the fresh surcharge come on top
-- through the core's combine and foldFare.
local T = ...

local f = T.feature("cargo_base_fare")
local fare = require "hummer_age_of_mobility::/features/cargo_base_fare/fare.lua"
local dispatch = require "hummer_age_of_mobility::/core/dispatch.lua"
local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"

local EVENT = "OnCalcTicketPrice"
local FREIGHT = "TransportVehicleSystem"
local PAX = "SimEntityAtVehicleSystem"
local MONTH = 1e6
local SEC = 1000

-- town 1 (building 101), industry 500 (its stock list is itself here),
-- a warehouse-like stock list 600 (neither)
local function world()
	local w = T.mock.world()
	api.util.getDefaultYearDuration = function() return 12 * MONTH end
	w.gameTime = 10 * MONTH + 1
	w.add(1, "TOWN", { developmentActive = true })
	w.add(101, "TOWN_BUILDING", { town = 1 })
	w.add(500, "INDUSTRY", {})
	w.add(600, "CONSTRUCTION", {})
	-- component reads other than the game clock
	w.compReads = 0
	local getComponent = api.engine.getComponent
	api.engine.getComponent = function(e, t)
		if t ~= api.type.ComponentType.GAME_TIME then w.compReads = w.compReads + 1 end
		return getComponent(e, t)
	end
	w.nextSim = 20000
	w.modParams = {}
	return w
end

local function item(w, basePrice, stock, sim)
	if sim == nil then
		w.nextSim = w.nextSim + 1
		sim = w.nextSim
	end
	return { vehicleEntity = 70, lineEntity = 900, simEntity = sim, stockListEntity = stock or 500, basePrice = basePrice, distance = nil }
end

-- a new worker's Lua state: the feature file's module locals start empty
local function worker(w) return (T.worker("cargo_base_fare", w)) end

local function event(s, w, list, id)
	return s.handleEvent(nil, w.state, "", id or FREIGHT, EVENT, list)
end

local function slice(w) return w.state.data.f.cargo_base_fare end

-- the fare paid for an item with the answer r at i
local function paid(x, r, i) return x.basePrice * ((r and r[i]) or 1) end

-- os.time stubbed to clock.t while fn runs (the buffer's write period)
local function atClock(clock, fn)
	local old = os.time
	os.time = function(x) if x ~= nil then return old(x) end return clock.t end
	local ok, err = pcall(fn)
	os.time = old
	if not ok then error(err, 0) end
end

local function closeMonth(w, s)
	w.gameTime = w.gameTime + MONTH
	;(s or worker(w)).update(nil, w.state, 1)
end

------------------------------------------------------------------------
-- U6 settings
------------------------------------------------------------------------

T.test("U6 settings: on by default, the amount 0.25 / 0.5 (default) / 1 km = F 950 / 1,900 / 3,800", function()
	local o = T.options({ f }, {}).cargo_base_fare
	T.eq(o.enabled, true)
	T.eq(o.amount, 1900)
	T.eq(fare.DEFAULT_F, 1900)
	T.eq(T.options({ f }, { cargo_base_fare__amount = 1 }).cargo_base_fare.amount, 950)
	T.eq(T.options({ f }, { cargo_base_fare__amount = 3 }).cargo_base_fare.amount, 3800)
	T.eq(f.name.ja, "貨物の基本料金"); T.eq(f.name.en, "Cargo base charge")
	local p = f.params[1]
	T.eq(p.key, "amount")
	T.eq(p.name.ja, "基本料金（km 換算）"); T.eq(p.name.en, "Base charge (in km)")
	T.eq(#p.values, 3)
	for i, label in ipairs({ "0.25 km", "0.5 km", "1 km" }) do
		T.eq(p.values[i].ja, label); T.eq(p.values[i].en, label)
		-- F is the distance's worth at vanilla's 3.8 $/m
		T.near(p.values[i].value, fare.RATE * ({ 250, 500, 1000 })[i], 1e-9)
	end
	-- the player texts (D-20261216-05): checked word for word in "texts" below
	T.truthy(type(f.description) == "table" and f.description.ja and f.description.en, "description")
	T.truthy(type(p.tooltip) == "table" and p.tooltip.ja and p.tooltip.en, "tooltip")
end)

-- the approved texts (D-20261216-05, 2026-12-16; 「足す」 written 「追加」
-- by D-20261208-05),
-- and the texts the base charge made wrong: the fresh surcharge's row and
-- the upkeep's "2 km" fare, which leaves the base charge out
T.test("texts: the description, the tooltip, the economy tab's row and list, the fresh row, vanilla's fare in the upkeep", function()
	T.eq(f.description.ja, "貨物の運賃に、1個ごとの基本料金を追加します。運賃は「基本料金 ＋ 距離に比例するバニラの運賃」になります。基本料金は、貨物が届け先（町でも産業でも）に着いたときに付き、品目によらず同じ額です（初期設定は1900年の額で1,900、バニラの運賃のおよそ 0.5 km 分。物価指数が掛かります）。倉庫で積み替えても1個につき1回です。")
	T.eq(f.description.en, "Adds a base charge per item to cargo fares, so a fare is the base charge plus vanilla's distance price. The charge is added when the item reaches its destination, a town or an industry, and is the same for every cargo type (by default 1,900 in 1900 money, about vanilla's fare for 0.5 km; the price index applies). Cargo that goes through a warehouse still gets it only once.")
	local p = f.params[1]
	T.eq(p.tooltip.ja, "貨物1個の基本料金です。0.5 km は1900年の額で1,900（バニラの貨物の運賃のおよそ 0.5 km 分）で、0.25 km・1 km はその半分・2倍です。物価指数が掛かります。")
	T.eq(p.tooltip.en, "The base charge per item of cargo: 0.5 km is 1,900 in 1900 money (about vanilla's cargo fare for 0.5 km); 0.25 km and 1 km are half and twice that. The price index applies.")

	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	local told = tabs.rowsOf("cargo_base_fare")
	T.truthy(told, "listed in a tab's features")
	T.eq(told.tab, "economy")
	T.eq(#told.rows, 1)
	local r = told.rows[1]
	T.eq(r.cond.ja, "貨物の運賃")
	T.eq(r.cond.en, "Cargo fares")
	T.eq(r.res.ja, "距離に比例する運賃に、1個ごとの基本料金（{1}分）が加わります。倉庫で積み替えても、基本料金は1回です")
	T.eq(r.res.en, "A base charge for each item, worth {1} of distance, is added to the fare by distance. Even through a warehouse, the base charge is paid once")
	T.eq(r.option[1], "cargo_base_fare"); T.eq(r.option[2], "amount")
	-- in the fares group, right before the fresh surcharge's row
	local eco
	for _, t in ipairs(tabs.TABS) do if t.key == "economy" then eco = t end end
	local fares = eco.groups[2]
	T.eq(fares.title.ja, "運賃")
	local at
	for i, row in ipairs(fares.rows) do if row == r then at = i end end
	T.truthy(at, "in the fares group")
	T.eq(fares.rows[at + 1].needs[1], "cargo_freshness")
	local fresh = fares.rows[at + 1]
	T.eq(fresh.res.ja, "積み込んでから町に届くまでが短いほど、運賃が高くなります（最大{1}）。くわしくは「町の成長」のタブにあります")
	T.eq(fresh.res.en, "The sooner perishable cargo reaches a town after loading, the higher the fare (up to {1}). See the \"Town growth\" tab for details")
	-- the economy tab's list: after city_flat_fare, before cargo_freshness
	local ids = {}
	for _, it in ipairs(eco.features) do ids[#ids + 1] = it.id end
	T.truthy(table.concat(ids, " "):find("city_flat_fare cargo_base_fare cargo_freshness", 1, true), table.concat(ids, " "))
	-- the background paragraph under the fares heading
	local bg = tabs.BACKGROUNDS.TEXTS["E-B9"]
	T.eq(bg.ja, "貨物の運賃が運んだ距離に比例するだけだと、近い産業どうしの貨物は、増産の維持費にも届かないことがありました。そこで、貨物1個ごとに基本料金を追加し、近場の運賃を底上げしました。")
	T.eq(bg.en, "If cargo fares only grew with distance, freight between nearby industries could fall short even of a boost's upkeep. So each item of cargo pays a base charge, which lifts the fares of short hauls.")
	T.eq(tabs.BACKGROUNDS.TAB["E-B9"], "economy")
	local b3, b9
	for i, b in ipairs(eco.background) do
		if b.bg == "E-B3" then b3 = i end
		if b.bg == "E-B9" then b9 = i; T.eq(b.needs[1], "cargo_base_fare"); T.eq(#b.needs, 1) end
	end
	T.eq(b9, b3 + 1, "E-B9 right after E-B3")

	-- vanilla's fare in the upkeep: the boost's row in the pollution tab and
	-- the storage's text in the industry window, no bare "運賃の4割" left
	local function src(rel)
		local fh = assert(io.open(T.root .. "/" .. rel))
		local s = fh:read("*a")
		fh:close()
		return s
	end
	local tabsSrc, viewSrc = src("content/features/aom_window/tabs.lua"), src("content/features/industry_upgrades/view.lua")
	T.truthy(tabsSrc:find("維持費は、増えた産物をバニラの運賃で2 km運んだ収入の4割です", 1, true), "tabs ja")
	T.truthy(tabsSrc:find("The upkeep is 40% of what the extra output would earn carried 2 km at vanilla's fare", 1, true), "tabs en")
	T.truthy(viewSrc:find("能力の5%分の産物を2 km運ぶバニラの運賃の4割", 1, true), "storage ja")
	T.truthy(viewSrc:find("40% of vanilla's fare of 5% of it carried 2 km", 1, true), "storage en")
	T.truthy(viewSrc:find("増えた産物を2 km運んだときのバニラの運賃の4割", 1, true), "boost ja")
	T.truthy(viewSrc:find("40% of vanilla's fare of the extra output carried 2 km", 1, true), "boost en")
	T.eq(tabsSrc:find("運ぶ運賃の4割", 1, true), nil); T.eq(viewSrc:find("運ぶ運賃の4割", 1, true), nil)
	T.eq(viewSrc:find("運んだときの運賃の4割", 1, true), nil)
	T.eq(tabsSrc:find("40% of the fare of", 1, true), nil); T.eq(viewSrc:find("40% of the fare of", 1, true), nil)
end)

T.test("U6 settings: the generated mod.json and strings.json carry the switch and the amount", function()
	local function read(name)
		local fh = assert(io.open(T.root .. "/" .. name))
		local s = fh:read("*a")
		fh:close()
		return s
	end
	local modJson, strings = read("mod.json"), read("strings.json")
	T.truthy(modJson:find('"key": "cargo_base_fare"', 1, true), "on/off in mod.json")
	T.truthy(modJson:find('"key": "cargo_base_fare__amount"', 1, true), "amount in mod.json")
	T.truthy(strings:find("貨物の基本料金", 1, true), "ja name")
	T.truthy(strings:find("Cargo base charge", 1, true), "en name")
	T.truthy(strings:find("基本料金（km 換算）", 1, true), "ja amount")
	T.truthy(strings:find("Base charge (in km)", 1, true), "en amount")
end)

------------------------------------------------------------------------
-- U1 the formula
------------------------------------------------------------------------

T.test("U1 formula: basePrice 1,140 / 3,800 / 19,000 pay 3,040 / 5,700 / 20,900", function()
	local w = world()
	local list = { item(w, 1140), item(w, 3800), item(w, 19000) }
	local r = event(worker(w), w, list)
	T.near(r[1], 1 + 1900 / 1140, 1e-12)
	T.near(paid(list[1], r, 1), 3040, 1e-9)
	T.near(paid(list[2], r, 2), 5700, 1e-9)
	T.near(paid(list[3], r, 3), 20900, 1e-9)
	T.eq(r[0], nil, "no price index of its own")
end)

T.test("U1 formula: 1 km is F 3,800, 0.25 km is F 950", function()
	local w = world()
	w.modParams = { cargo_base_fare__amount = 3 }
	local x = item(w, 1140)
	T.near(paid(x, event(worker(w), w, { x }), 1), 1140 + 3800, 1e-9)
	w.modParams = { cargo_base_fare__amount = 1 }
	x = item(w, 1140)
	T.near(paid(x, event(worker(w), w, { x }), 1), 1140 + 950, 1e-9)
	-- the pure function
	T.near(fare.multiplier(1140, 3800), 1 + 3800 / 1140, 1e-12)
end)

T.test("U1 formula: the same charge to a town building, an industry, anything else and no stock list", function()
	local w = world()
	local list = { item(w, 2000, 101), item(w, 2000, 500), item(w, 2000, 600), item(w, 2000, -1), item(w, 2000, false) }
	local r = event(worker(w), w, list)
	for i, x in ipairs(list) do T.near(paid(x, r, i), 3900, 1e-9, "item " .. i) end
end)

------------------------------------------------------------------------
-- U2 edge cases
------------------------------------------------------------------------

T.test("U2 edges: basePrice nil, 0, negative, not a number, nan, inf: x1 (no answer)", function()
	local w = world()
	local list = { item(w, nil), item(w, 0), item(w, -5), item(w, "x"), item(w, 0 / 0), item(w, math.huge), item(w, {}) }
	T.eq(event(worker(w), w, list), nil, "nothing to answer")
	-- mixed: only the good item answered
	local r = event(worker(w), w, { item(w, nil), item(w, 1900) })
	T.eq(r[1], nil); T.near(r[2], 2, 1e-12)
	T.eq(fare.multiplier(nil, 1900), nil); T.eq(fare.multiplier(1900, 0), nil); T.eq(fare.multiplier(1900, nil), nil)
	-- a denormal basePrice would give inf: no answer
	T.eq(fare.multiplier(1e-320, 1900), nil)
end)

T.test("U2 edges: basePrice 1 gives x1901 and is counted as extreme", function()
	local w = world()
	local s = worker(w)
	local r = event(s, w, { item(w, 1), item(w, 1900) })
	T.near(r[1], 1901, 1e-9)
	atClock({ t = os.time() + 60 }, function() event(s, w, {}) end)
	T.eq(slice(w).cur.extreme, 1)
	T.near(slice(w).cur.mulMax, 1901, 1e-9)
end)

T.test("U2 edges: nil param, empty list, userdata list, items with nil fields", function()
	local w = world()
	local s = worker(w)
	T.eq(event(s, w, nil), nil)
	T.eq(event(s, w, {}), nil)
	local ud = T.mock.userdata({ item(w, 1900), item(w, 3800) })
	local r = event(s, w, ud)
	T.near(r[1], 2, 1e-12); T.near(r[2], 1.5, 1e-12)
	r = event(s, w, { {}, item(w, 950) })
	T.eq(r[1], nil); T.near(r[2], 3, 1e-12)
	-- an engine list whose entry cannot be read
	local bad = setmetatable({}, { __index = function() error("gone") end })
	r = event(s, w, { item(w, 1900), bad, item(w, 1900) })
	T.near(r[1], 2, 1e-12); T.eq(r[2], nil); T.near(r[3], 2, 1e-12)
end)

T.test("U2 edges: passengers and other events are not answered", function()
	local w = world()
	local s = worker(w)
	T.eq(event(s, w, { item(w, 1900) }, PAX), nil)
	T.eq(s.handleEvent(nil, w.state, "", FREIGHT, "OnSomethingElse", { item(w, 1900) }), nil)
end)

------------------------------------------------------------------------
-- U3 with the other features, through the core's combine and foldFare
------------------------------------------------------------------------

-- cargo_freshness's world: meat (900 s, tier 1) delivered fresh to town
-- building 101, its demand open
local function freshWorld()
	local w = world()
	api.res.cargoTypeRep = { get = function(id)
		if id ~= 1 then error("no cargo " .. tostring(id)) end
		return { name = "meat", timeToDeliverInSeconds = 900, category = "meat" }
	end }
	api.res.getBaseConfig = function() return { economyId = "temperate" } end
	api.res.economyRep = { find = function() return 7 end, get = function() return { cargoCategories = { meat = { tier = 1 } } } end }
	api.engine.util.stock = { getAdjustedDeliveryTime = function() return 900 end }
	api.engine.system.townBuildingSystem.getCargoSupplyAndLimit = function() return { [1] = { 0, 1000 } } end
	w.genericRep({ { "::/game_mechanics/towns/town_growth_config.res", { expPerCargoItemToTown = 10 } } })
	w.modules["/game_mechanics/towns/town_util.tl"] = { getXpFactor = function() return 1 end }
	return w
end

-- a meat item with all of its deadline left (x1.3 by cargo_freshness)
local function meat(w, basePrice, stock)
	w.nextSim = w.nextSim + 1
	w.add(w.nextSim, "SIM_CARGO", { cargoType = 1, startTime = w.gameTime, pickupTime = w.gameTime, deliveryExtensionDuration = 0 })
	return { vehicleEntity = 70, lineEntity = 900, simEntity = w.nextSim, stockListEntity = stock or 101, basePrice = basePrice }
end

T.test("U3 with the fresh surcharge: the combined multiplier is (1 + F / basePrice) x 1.3", function()
	local w = freshWorld()
	local s = T.worker({ "cargo_freshness", "cargo_base_fare" }, w)
	local list = { meat(w, 1140), meat(w, 3800, 500), item(w, 3800, 101) }
	local r = event(s, w, list)
	T.near(r[1], (1 + 1900 / 1140) * 1.3, 1e-9, "fresh to a town: both")
	T.near(paid(list[1], r, 1), (1140 + 1900) * 1.3, 1e-6, "the charge gets the surcharge too")
	T.near(r[2], 1 + 1900 / 3800, 1e-9, "to an industry: the charge alone")
	T.near(r[3], 1 + 1900 / 3800, 1e-9, "not perishable: the charge alone")
end)

T.test("U3 with the price index P: the charge is F x P, the whole fare (basePrice + F) x P", function()
	local w = freshWorld()
	w.year = 1950
	priceIndex._resetForTests()
	local P = 1.015 ^ 50
	local s = T.worker({ "price_index", "cargo_freshness", "cargo_base_fare" }, w)
	local list = { item(w, 1140, 500), item(w, 19000, 600), item(w, nil, 500), meat(w, 1140) }
	local r = event(s, w, list)
	T.eq(r[0], nil, "the index is folded into the items")
	-- the charge: what the item pays over vanilla's price x P
	T.near(paid(list[1], r, 1) - list[1].basePrice * P, 1900 * P, 1e-6)
	T.near(paid(list[1], r, 1), (1140 + 1900) * P, 1e-6)
	T.near(paid(list[2], r, 2), (19000 + 1900) * P, 1e-6)
	T.near(r[3], P, 1e-12, "no basePrice: the index alone")
	T.near(r[4], (1 + 1900 / 1140) * 1.3 * P, 1e-9, "all three")
	-- the same through the core's functions by hand
	local own = event(worker(w), w, { item(w, 1140, 500) })
	local folded = dispatch.foldFare(dispatch.combine({ [0] = P }, own, true), { 1 })
	T.near(folded[1], (1 + 1900 / 1140) * P, 1e-12)
	T.eq(folded[0], nil)
	priceIndex._resetForTests()
end)

------------------------------------------------------------------------
-- U4 off
------------------------------------------------------------------------

T.test("U4 off: no answer, vanilla's fare (with the price index alone)", function()
	local w = world()
	w.modParams = { cargo_base_fare = 1 }
	local s = worker(w)
	T.eq(event(s, w, { item(w, 1140), item(w, 3800) }), nil)
	w.year = 1950
	priceIndex._resetForTests()
	local s2 = T.worker({ "price_index", "cargo_base_fare" }, w)
	local r = event(s2, w, { item(w, 1140) })
	T.near(r[0], 1.015 ^ 50, 1e-12, "price_index's own [0], no [i]")
	T.eq(r[1], nil)
	priceIndex._resetForTests()
end)

T.test("U4 off: onDisable starts the counts over", function()
	local w = world()
	local s = worker(w)
	s.update(nil, w.state, 1)
	event(s, w, { item(w, 1900) })
	atClock({ t = os.time() + 60 }, function() event(s, w, {}) end)
	T.eq(slice(w).cur.items, 1)
	w.modParams = { cargo_base_fare = 1 }
	worker(w).update(nil, w.state, 1)
	T.eq(slice(w).cur.items, 0)
	T.eq(slice(w).total.items, 0)
end)

------------------------------------------------------------------------
-- the counts (the readout and the month line read them)
------------------------------------------------------------------------

T.test("counts: events, items, charged, charge sum in 1900 money, receivers' kinds", function()
	local w = world()
	local s = worker(w)
	s.update(nil, w.state, 1)
	event(s, w, { item(w, 1140, 101), item(w, 3800, 500) })
	atClock({ t = os.time() + 60 }, function() event(s, w, { item(w, nil, 600), item(w, 1900, -1) }) end)
	local c = slice(w).cur
	T.eq(c.events, 2); T.eq(c.items, 4); T.eq(c.charged, 3); T.eq(c.noBase, 1)
	T.near(c.charge, 3 * 1900, 1e-9)
	T.eq(c.town, 1); T.eq(c.industry, 1); T.eq(c.other, 1); T.eq(c.noStock, 1)
	T.eq(slice(w).total.items, 4)
end)

T.test("counts: the receiver's kind is read once per stock list and worker", function()
	local w = world()
	local s = worker(w)
	event(s, w, { item(w, 1900, 101) })
	local after = w.compReads
	for _ = 1, 5 do event(s, w, { item(w, 1900, 101), item(w, 1900, 500), item(w, 1900, 600) }) end
	-- 500: TOWN_BUILDING then INDUSTRY; 600: both, once each
	T.eq(w.compReads - after, 4)
	local before = w.compReads
	for _ = 1, 5 do event(s, w, { item(w, 1900, 101), item(w, 1900, 500), item(w, 1900, 600) }) end
	T.eq(w.compReads, before, "all cached")
end)

T.test("counts: an item that comes twice is counted, in one buffer and across workers", function()
	local w = world()
	local s1 = worker(w)
	s1.update(nil, w.state, 1)
	-- the same simEntity twice in one worker's buffer
	event(s1, w, { item(w, 1900, 600, 777), item(w, 1900, 600, 778) })
	event(s1, w, { item(w, 1900, 101, 777) })
	atClock({ t = os.time() + 60 }, function() event(s1, w, {}) end)
	T.eq(slice(w).cur.repeats, 1)
	-- another worker, later: the warehouse's item reaches the town
	local s2 = worker(w)
	atClock({ t = os.time() + 120 }, function()
		event(s2, w, { item(w, 1900, 101, 778), item(w, 1900, 101, 779) })
		atClock({ t = os.time() + 60 }, function() event(s2, w, {}) end)
	end)
	T.eq(slice(w).cur.repeats, 2)
	T.eq(#slice(w).seen, 3)
end)

T.test("counts: the state keeps at most SEEN_MAX simEntities and RECENT items", function()
	local w = world()
	local s = worker(w)
	local list = {}
	for i = 1, fare.SEEN_MAX + 50 do list[i] = item(w, 1900) end
	event(s, w, list)
	atClock({ t = os.time() + 60 }, function() event(s, w, {}) end)
	T.eq(#slice(w).seen, fare.SEEN_MAX)
	T.eq(slice(w).seen[fare.SEEN_MAX], tostring(w.nextSim), "the newest kept")
	T.eq(#slice(w).recent, fare.RECENT)
	T.eq(slice(w).recent[fare.RECENT].sim, w.nextSim, "oldest first, the last item last")
end)

T.test("recent: simEntity, stock list, line, basePrice, multiplier, receiver and time of the last items", function()
	local w = world()
	local s = worker(w)
	event(s, w, { item(w, 1140, 101, 501), item(w, nil, 600, 502) })
	atClock({ t = os.time() + 60 }, function() event(s, w, {}) end)
	local r = slice(w).recent
	T.eq(#r, 2)
	T.eq(r[1].sim, 501); T.eq(r[1].sl, 101); T.eq(r[1].line, 900); T.eq(r[1].base, 1140)
	T.near(r[1].mul, 1 + 1900 / 1140, 1e-12); T.eq(r[1].dest, "town"); T.eq(r[1].t, w.gameTime)
	T.eq(r[2].sim, 502); T.eq(r[2].base, nil); T.eq(r[2].mul, 1); T.eq(r[2].dest, "other")
end)

T.test("buffer: written at FLUSH_ITEMS items, at the write period, and by a month change", function()
	local w = world()
	local s = worker(w)
	s.update(nil, w.state, 1)
	local list = {}
	for i = 1, 499 do list[i] = item(w, 1900) end
	event(s, w, list)
	T.eq(slice(w).cur.items, 0, "buffered")
	event(s, w, { item(w, 1900) })
	T.eq(slice(w).cur.items, 500, "written at 500")
	event(s, w, { item(w, 1900) })
	T.eq(slice(w).cur.items, 500)
	-- the month closes: the update writes this worker's buffer first
	closeMonth(w, s)
	T.eq(slice(w).month_summary.v.items, 501)
	T.eq(slice(w).cur.items, 0)
end)

------------------------------------------------------------------------
-- the month line
------------------------------------------------------------------------

T.test("month line: one line with the counts; none for a month without items", function()
	local w = world()
	local s = worker(w)
	s.update(nil, w.state, 1)
	closeMonth(w, s)
	T.eq(w.logsWith("cargo_base_fare: month"), 0, "no items: no line")
	T.eq(slice(w).month_summary.v.items, 0, "the summary is there all the same")
	event(s, w, { item(w, 1140, 101), item(w, 1, 500), item(w, nil, 600) })
	closeMonth(w, s)
	T.eq(w.logsWith("cargo_base_fare: month"), 1)
	T.eq(w.logsWith("items 3 (charged 2, no basePrice 1) | base charge +3800 (1900 money, F now 1900)"), 1)
	T.eq(w.logsWith("over x100 1"), 1)
	T.eq(w.logsWith("to town buildings 1, industries 1, other 1, no stock list 0"), 1)
	local v = slice(w).month_summary.v
	T.eq(v.charged, 2); T.near(v.charge, 3800, 1e-9)
	T.near(v.mulAvg, ((1 + 1900 / 1140) + 1901) / 2, 1e-9)
	-- the next month without items: no line
	closeMonth(w, s)
	T.eq(w.logsWith("cargo_base_fare: month"), 1)
end)

T.test("month line: a worker's buffer of a closed month goes into the open month, counted late", function()
	local w = world()
	local s1 = worker(w)
	s1.update(nil, w.state, 1)
	event(s1, w, { item(w, 1900) })
	-- another worker closes the month; s1 still holds its buffer
	closeMonth(w)
	atClock({ t = os.time() + 60 }, function() s1.update(nil, w.state, 1) end)
	T.eq(slice(w).cur.items, 1)
	T.eq(slice(w).cur.lateItems, 1)
end)

T.test("state unreadable: answers still go, nothing written, no failure", function()
	local w = world()
	w.state.get = function() error("unreadable") end
	local s = worker(w)
	local r = event(s, w, { item(w, 1900) })
	T.near(r[1], 2, 1e-12)
	s.update(nil, w.state, 1)
	atClock({ t = os.time() + 60 }, function()
		r = event(s, w, { item(w, 3800) })
		s.update(nil, w.state, 1)
	end)
	T.near(r[1], 1.5, 1e-12)
	T.eq(w.state.data, nil, "nothing written")
end)

T.test("another save in the same Lua state: the old buffer is dropped, not counted in", function()
	local w = world()
	local s = worker(w)
	s.update(nil, w.state, 1)
	event(s, w, { item(w, 1900) })
	-- a new save: another token
	local sl = slice(w)
	sl.token = "other"
	atClock({ t = os.time() + 60 }, function() event(s, w, { item(w, 1900) }) end)
	T.eq(slice(w).cur.items, 0)
end)

------------------------------------------------------------------------
-- perf: the handler's time is kept under this feature's id
------------------------------------------------------------------------

T.test("perf: core/perf.lua times the fare handler under cargo_base_fare", function()
	local w = world()
	perf._reset()
	local now = { us = 1000 }
	perf._setClock(function() now.us = now.us + 3; return now.us end)
	perf._monthKeyFn = function() return 10 end
	local feature = T.feature("cargo_base_fare")
	local s = dispatch.script({ feature }, function()
		local o = T.options({ feature }, {})
		o.perf_meter = { enabled = true, detail = false }
		return o, true
	end)
	s.handleEvent(nil, w.state, "", FREIGHT, EVENT, { item(w, 1900) })
	s.handleEvent(nil, w.state, "", FREIGHT, EVENT, { item(w, 1900) })
	local e = perf.shared().cur.b.cargo_base_fare["event:OnCalcTicketPrice"]
	T.eq(e.n, 2)
	T.truthy(e.us > 0 and e.max > 0)
	perf._reset()
	perf._monthKeyFn = nil
	perf._setClock(nil)
end)

------------------------------------------------------------------------
-- U5 the read-only readout (D-20261130-15)
------------------------------------------------------------------------

-- the game script's saved state as the engine's GAME_SCRIPT component
local function asGameScript(w)
	api.engine.system.gameScriptSystem = { getEntityForGameScript = function(name)
		T.eq(name, "hummer_age_of_mobility::/age_of_mobility.gs"); return 700 end }
	w.add(700, "GAME_SCRIPT", { state = w.state:get() })
end

T.test("U5 readout: settings, F, the month's and total counts, the last items with simEntity; nothing sent or written", function()
	local readout = require "hummer_age_of_mobility::/features/cargo_base_fare/readout.lua"
	local w = world()
	local s = worker(w)
	s.update(nil, w.state, 1)
	event(s, w, { item(w, 1140, 101, 801), item(w, 3800, 600, 802) })
	event(s, w, { item(w, 1140, 101, 801) })
	atClock({ t = os.time() + 60 }, function() event(s, w, {}) end)
	asGameScript(w)
	local sentBefore, stateBefore = #w.sent, T.mock.deepcopy and T.mock.deepcopy(w.state.data) or nil
	local r = readout.inspect()
	T.eq(#w.sent, sentBefore, "nothing sent")
	if stateBefore then T.eq(T.mock.deepcopy(w.state.data).f.cargo_base_fare.cur.items, stateBefore.f.cargo_base_fare.cur.items) end
	T.eq(r.state, nil); T.eq(r.params, nil)
	T.eq(r.on, true); T.eq(r.F, 1900); T.near(r.km, 0.5, 1e-12)
	T.eq(r.cur.events, 3); T.eq(r.cur.items, 3); T.eq(r.cur.charged, 3)
	T.near(r.cur.charge, 3 * 1900, 1e-9)
	T.eq(r.cur.town, 2); T.eq(r.cur.other, 1); T.eq(r.cur.repeats, 1)
	T.near(r.cur.mulAvg, ((1 + 1900 / 1140) * 2 + 1.5) / 3, 1e-9)
	T.eq(r.total.items, 3)
	T.eq(r.seen, 2)
	T.eq(#r.recent, 3)
	T.eq(r.recent[1].sim, 801); T.eq(r.recent[1].dest, "town"); T.eq(r.recent[1].base, 1140)
	T.near(r.recent[1].charge, 1900, 1e-9, "base x (mul - 1) = F")
	T.eq(r.recent[2].sim, 802); T.near(r.recent[2].charge, 1900, 1e-9)
	T.eq(r.recent[3].sim, 801, "the same item again, kept with its simEntity")
	-- the closed month
	closeMonth(w, s)
	asGameScript(w)
	r = readout.inspect()
	T.eq(r.summary.v.items, 3); T.eq(r.cur.items, 0)
	-- setting 1 km
	w.modParams = { cargo_base_fare__amount = 3 }
	T.eq(readout.inspect().F, 3800)
end)

T.test("U5 readout: the fare handler's perf months of this feature and cargo_freshness", function()
	local readout = require "hummer_age_of_mobility::/features/cargo_base_fare/readout.lua"
	local w = world()
	worker(w).update(nil, w.state, 1)
	w.state.data.core.perf = { months = { [10] = { w = 1, b = {
		cargo_base_fare = { ["event:OnCalcTicketPrice"] = { n = 4, us = 40, max = 15 } },
		cargo_freshness = { ["event:OnCalcTicketPrice"] = { n = 4, us = 400, max = 150 } },
		price_index = { ["event:OnCalcTicketPrice"] = { n = 4, us = 4, max = 1 } } } } } }
	asGameScript(w)
	local p = readout.inspect().perf[10]
	T.eq(p.cargo_base_fare.n, 4); T.eq(p.cargo_base_fare.max, 15)
	T.eq(p.cargo_freshness.us, 400)
	T.eq(p.price_index, nil)
end)

T.test("U5 readout: no state, no params, an engine that fails: why, no error", function()
	local readout = require "hummer_age_of_mobility::/features/cargo_base_fare/readout.lua"
	local w = world()
	api.engine.system.gameScriptSystem = nil
	local r = readout.inspect()
	T.truthy(r.state:find("not read", 1, true))
	T.eq(r.F, 1900)
	w.paramsFail = true
	r = readout.inspect()
	T.eq(r.params, "params unreadable"); T.eq(r.F, nil)
	-- a state without the feature's slice
	w.paramsFail = false
	api.engine.system.gameScriptSystem = { getEntityForGameScript = function() return 700 end }
	w.add(700, "GAME_SCRIPT", { state = { f = {} } })
	T.eq(readout.inspect().state, "no cargo_base_fare slice")
end)
