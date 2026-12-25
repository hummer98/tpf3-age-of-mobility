-- The price index and the wage index at work (decisions D-20261115-41,
-- -42, -85, D-20261116-08/09): the indices themselves are in the core
-- (core/price_index.lua, 1 while this feature is off), this feature puts
-- them on the money.
--
-- 1. Income: fares follow the price index (D-20261115-42). city_flat_fare
--    already multiplies every passenger ride by priceIndex.value; while it
--    is off, this feature answers the passengers itself. Freight is
--    income too (D-20261115-41) and nobody else scales it: OnCalcTicketPrice
--    with id TransportVehicleSystem gets { [0] = index } ([0] is "for all",
--    company_growth.script).
-- 2. Buildings: base's year cost table (baseConfig.treeCostYearMultipliers,
--    1900 1.0 ... 2020 6.0, construction cost and upkeep of constructions
--    with costsYearProgression) becomes the price index, one entry a year.
--    Only preRunFn can write the base config (core/dispatch.lua runPreRun).
-- 3. Tracks and roads have no year factor in vanilla (vehicles neither,
--    whose values are written instead, 5.): every month the mod bills nominal x (price index - 1) for their upkeep and
--    for signal upkeep (D-20261116-55), in the same finance rows
--    (makeJournalBookAssetCmd, MAINTENANCE / INFRASTRUCTURE / TRACK,
--    STREET or SIGNAL, per carrier). The vehicles' running costs are not
--    billed so (D-20261124-05): their index is written into the models
--    (5., kind running), so the MAINTENANCE / VEHICLE row is nominal x
--    index already and gets no surcharge (bill.BILL_RUNNING); nor is their
--    maintenance, which vanilla works out from the running costs (its row
--    moved x P with them in game, bill.BILL_VMAINT). Purchases
--    are never billed (acquisition, construction and subsidy rows):
--    vehicles are bought at indexed prices, builds of tracks and roads
--    get their own surcharge (5.). Buildings without
--    costsYearProgression are left as vanilla has them.
--    bill.BILL_SIGNALS switches signals out again.
-- 4. A fixed cost per vehicle, the crew: fixed_cost a year (base-year
--    money) x the wage index, billed monthly in the vehicle running cost
--    row. Per vehicle, not per seat (D-20261116-08): a long train has one
--    crew, so big vehicles and full loads pay off as wages outgrow fares.
--    Buses and trucks (carrier ROAD) pay x0.4 and trams x0.7
--    (D-20261216-09, the player: "one amount whatever the kind is a bit
--    rough"; the factors D-20261216-17; core/price_index.lua CREW_FACTOR):
--    a road vehicle has a driver, a train or a ship a crew.
--    Every transport vehicle counts, also one stopped or in a depot: the
--    decision does not say, either reading works, kept so for now.
-- 5. Purchases and builds: the purchase price of every vehicle model
--    (D-20261116-54) and its running costs (D-20261124-05) become nominal
--    x the price index, written into the resources right after each load
--    and at each year change (catalogue_price.lua has why and how); the
--    running costs of the railway's passenger cars x (0.4 x price index +
--    0.6 x wage index) instead (D-20261201-13, kind running_pass). The
--    shop, the payment, the residual value and the sale price follow it,
--    so an old vehicle sells at today's price less its depreciation; the
--    running costs the shop and the vehicle window show are what the
--    engine charges. Switched off, nothing is written; the resources are
--    nominal again from the next load (until then the running costs stay
--    indexed and are paid so every month, the price only at a purchase).
--    Tracks, roads, bridges, tunnels and level crossings (D-20261116-55)
--    cannot be written so: their cost is read-only at run time (every one
--    failed, in game 2026-11-16). A build of streets or tracks is billed
--    what it charged x (index - 1) after it (onPostBuildProposal's
--    param[2].costs, as Public Roads 6460963 refunds from it), in the row
--    vanilla books it in (CONSTRUCTION / STREET or TRACK), only when the
--    build moved the player's balance (not a town's, the AI's or the
--    mod's own). The preview and the build's own line stay nominal; the difference is a line of its
--    own. A build with constructions in it (a station, a depot) is left as
--    it is: the year table prices those already (2.), and the build's
--    cost cannot be split.
-- 6. The bank's loan offers (D-20261216-03): a new offer is vanilla's 1900
--    amount x the price index, through a loadGameScript modifier on the
--    base's loan game script (price_index/loans.lua). Rates, durations and
--    loans already taken are vanilla's.
--
-- How the nominal amounts are read: the GUI (main thread) reads vanilla's
-- finance table, everything since the company began in one column
-- (ledger.lua; the finance util raised
-- std::exception from a game script, 2026-11-15) and sends it to the game
-- script as a script event; the game script compares it with the table read
-- before, takes its own bookings out again, and bills (bill.lua): once a
-- month of the game's clock, at the first look after 7 days of it
-- (bill.dueMonth), the upkeep and the crew together. Not the calendar's
-- month (D-20261225-01): the calendar has its own speed (a slider, 0 to 4)
-- which fares, running costs and upkeep do not follow, so a crew billed by
-- the calendar weighed four times as much against them at 4, a quarter at
-- 0.25 and nothing at 0. At speed 1 the two months are the same but for a
-- few days. The indices stay the calendar year's. The crew's last month
-- billed is kept apart from the table the upkeep is counted from: a table
-- that cannot be read holds back the upkeep only. The mod's own
-- bookings are told by the number of the snapshot they went out after
-- (bill.splitBooked), and no snapshot is read while a bill's entries are
-- still to be sent. A carrier
-- the table hands out as another's (TRAM as ROAD, in game 2026-11-16) is
-- read once (ledger.readTable): read twice, each month's surcharge came
-- back as nominal and the bill grew x7.8 a month. bill.jumps holds the
-- surcharge of a bill whose nominal jumped x3 all the same. The month's
-- read is not at its first look: the bookings at a month's start
-- (vehicle_aging's bill) came before that look in some months and after it
-- in others (in game
-- 2026-11-16); 7 days in, a bill holds every booking made at a month's
-- start once. Vanilla books its upkeep every 15 days of the game's clock,
-- a little more than twice a month, so a bill may hold one more of them.
-- Commands
-- go from update only, without a callback, and not between a build's pre
-- and post event (a command sent from inside a build asserts
-- "!m_betweenChanges", Public Roads 6460963).
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local billRing = require "hummer_age_of_mobility::/core/bill_ring.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"
local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"
local bill = require "hummer_age_of_mobility::/features/price_index/bill.lua"
local ledger = require "hummer_age_of_mobility::/features/price_index/ledger.lua"
local loadMarker = require "hummer_age_of_mobility::/core/load_marker.lua"
local catalogue = require "hummer_age_of_mobility::/features/price_index/catalogue_price.lua"
local devTests = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"
local loans = require "hummer_age_of_mobility::/features/price_index/loans.lua"

local F = {}

F.id = "price_index"
F.name = { ja = "物価指数と人件費指数", en = "Price and wage indices" }
-- D-20261201-13: the rail passenger cars' share on the wage index
-- (catalogue.RAIL_PASS_WAGE_SHARE) is joined into the description with .., as the levels are, from
-- catalogue.wageSharePercent() (price_index/catalogue_price.lua), so the
-- text follows the model (aom-text's sentence)
F.description = {
	ja = "お金の値打ちを年とともに変えます。物価指数（インフレ「普通」で年1.5%、1900年=1、2020年に約6倍）を運賃・貨物の収入、建物の建設費・維持費（バニラの年代係数の表の代わり）、線路・道路・信号の維持費と車両の運行費・整備費にかけます。車両の購入価格と運行費は、車両の型の値を物価指数に合わせて書き換えます（読み込み時と年が変わるたび）。運行費は、購入画面と車両ウィンドウに出る額のとおりに払います（乗務員の固定費と経年劣化の上乗せは別に請求します）。車両の整備費は、バニラが運行費の値から計算するので、運行費と一緒に上がります。旅客を乗せる客車と動力分散方式車両（ライトレールを除く）では、運行費の" .. catalogue.wageSharePercent() .. "%が、物価指数の代わりに人件費指数で上がります。線路・道路・信号の維持費は、毎月、バニラの額との差額を請求します。売却額も今の価格から出るので、古い車両も値上がりした分だけ高く売れます。線路・道路（橋・トンネル・踏切・地形工事を含む）を建設すると、バニラの建設費との差額（建設費 ×（物価指数 − 1））を建設の直後に、バニラの建設費と同じ財務の行へ別の記帳として請求します。建設前のプレビューに出る費用はバニラの額のままです。駅など建物を含む建設（建物を取り壊す建設も）は建物の表で上がるので、差額は請求しません。車両1台ごとに乗務員の固定費（人件費指数、インフレ「普通」で年2.5%）を毎月請求します。バス・トラックは0.4倍、トラムは0.7倍です。銀行の融資のオファーの額（融資総額）も、物価指数に合わせて上がります（1900年の額 × 物価指数）。収入の多い会社では、4種類のオファーを1つずつ合わせた額が、直近12か月の運賃・貨物の収入のおよそ" .. loans.incomeSharePercent() .. "%になるまで引き上げます。" .. priceIndex.EXPLAIN.ja .. "設定の段ごとの年の伸びは " .. priceIndex.levelsText("ja") .. " で、どちらの指数にも同じ割合で効きます。「なし」では物価も賃金も上がりません（建物の年代係数も1のまま）。",
	en = "Makes money worth less over the years. The price index (1.5% a year at \"Normal\" inflation, 1 in 1900, about 6 in 2020) applies to fares and freight income, construction cost and upkeep of buildings (in place of vanilla's year cost table), and the upkeep of tracks, roads and signals and the running and maintenance costs of vehicles. Vehicle purchase prices and running costs are written into the vehicle models to follow the price index (at load and at each new year), so the running cost shown when buying and in the vehicle window is what is charged (the crew cost and the ageing surcharge come on top). Vehicle maintenance rises along with the running cost, since vanilla works it out from that value. For passenger wagons and multiple-unit cars that carry passengers (not light rail), " .. catalogue.wageSharePercent() .. "% of the running cost follows the wage index instead of the price index. For track, road and signal upkeep, the difference to vanilla's amount is billed monthly. The sale price follows today's price, so an old vehicle also sells for more as prices rise. Building tracks and roads (bridges, tunnels, level crossings and terrain work included) is billed the difference to vanilla's construction cost (the cost x (price index - 1)) right after the build, as an entry of its own in the finance row of vanilla's construction cost. The preview before building shows vanilla's cost. A build with buildings in it, such as a station (or one that pulls buildings down), rises through the building table and gets no difference billed. Each vehicle pays a fixed crew cost every month (wage index, 2.5% a year at \"Normal\" inflation); buses and trucks pay x0.4, trams x0.7. The bank's loan offers also rise with the price index (the 1900 amount x the index). For a company with a large income, the offers are raised so that one of each of the four kinds would add up to about " .. loans.incomeSharePercent() .. "% of the last 12 months' fare and freight income. " .. priceIndex.EXPLAIN.en .. " The yearly growth by level: " .. priceIndex.levelsText("en") .. ", the same factor on both indices. At \"None\" neither prices nor wages rise (the buildings' year table stays at 1 too).",
}
F.defaultEnabled = true

-- The default 60,000: about the price of the cheapest 1900 vehicle paid
-- every year; the reference is american_post_coach's purchase price 48,441
-- read in game by price_probe (stdout 2026-11-16 03:26Z, "cost now
-- get{price=48441 ...}"). Since D-20261216-09 buses and trucks (the
-- coach included) pay less (x0.4, D-20261216-17), so the setting's
-- tooltip no longer cites it.
F.params = {
	{
		key = "fixed_cost",
		name = { ja = "車両1台の固定費（年、1900年の額）", en = "Fixed cost per vehicle (a year, 1900 money)" },
		tooltip = {
			ja = "乗務員の費用。車両1台ごとに、この額 × 人件費指数 を毎月12分の1ずつ請求します（定員に関係なく1台ごと）。バス・トラックは0.4倍、トラムは0.7倍です。",
			en = "The crew. Each vehicle pays this x the wage index a year, a twelfth each month, whatever its size. Buses and trucks pay x0.4, trams x0.7.",
		},
		values = {
			{ value = 0, ja = "なし", en = "None" },
			{ value = 30000, ja = "30,000", en = "30,000" },
			{ value = 60000, ja = "60,000", en = "60,000" },
			{ value = 120000, ja = "120,000", en = "120,000" },
			{ value = 240000, ja = "240,000", en = "240,000" },
		},
		default = 3,
	},
}

local FARE = "OnCalcTicketPrice"
local PASSENGERS = "SimEntityAtVehicleSystem"
local FREIGHT = "TransportVehicleSystem"
-- GUI -> game script: a ledger snapshot
local LEDGER = "price_index.ledger"
-- GUI -> game script: the date of the first look at an older version's
-- state (carryOver)
local CARRY_OVER = "price_index.carry_over"
local PRE_BUILD = "onPreBuildProposal"
local POST_BUILD = "onPostBuildProposal"
-- the kinds of a build's surcharge in the pending list (5.): booked in
-- CONSTRUCTION / STREET or TRACK, never in the bookings log (the monthly
-- bill reads maintenance rows only)
local BUILD_STREET = bill.BUILD_STREET
local BUILD_TRACK = bill.BUILD_TRACK

-- real seconds a build's pre event may hold the bookings back: a pre
-- without its post (a failed build) must not stop them for good. Seconds,
-- not updates: the updates come from many workers, each counting its own
local BUILD_HOLD_SECONDS = 30
-- seconds the GUI waits before it sends a snapshot again when the
-- game script has not taken it (an unreadable state, a lost command)
local RESEND_SECONDS = 30
-- the booking probe, for the next check in game: from the load until the
-- read of the month after next, every look reads the table and the days
-- on which the maintenance rows moved go into one line. A test: only with
-- the development test tools on (dev_tests). Take it out once the days
-- are known.
local PROBE_BOOKINGS = true
-- at most this many changes in the probe's line
local PROBE_MAX = 24
-- seconds between two looks of the GUI (gui.update runs every frame)
local LOOK_SECONDS = 2
local LOOK_FRAMES = 120
-- the GUI's read of the finance table and the vehicles: a line when it
-- takes longer (ms, core/perf.lua's clock: the GUI's clock stays the same
-- all frame)
local SLOW_READ_MS = 50
-- seconds a worker trusts its last look at the catalogue prices before it
-- reads the load marker and the state again (a worker that lived on into
-- the next load finds that load's stamp within this; any worker new to the
-- load writes at once, so the prices are nominal for at most this long
-- only if no new worker updates in between)
local PRICE_RECHECK_SECONDS = 10
-- one kind's price scan: a line when it takes longer (s, os.time steps)
local SLOW_SCAN_S = 1

------------------------------------------------------------------------
-- load time: the buildings' year table
------------------------------------------------------------------------

function F.preRunFn(ctx, baseConfig, baseParams)
	local rates = priceIndex.rates(priceIndex.level({ [""] = baseParams }))
	baseConfig.treeCostYearMultipliers = priceIndex.yearTable(rates)
	ctx.log.info(string.format("building year table = price index (%d..%d, %s a year, inflation setting level %s): 1920 %.2f, 1960 %.2f, 2020 %.2f",
		priceIndex.TABLE_FROM, priceIndex.TABLE_TO, priceIndex.percent(rates.price), tostring(rates.level),
		priceIndex.priceAt(1920, rates), priceIndex.priceAt(1960, rates), priceIndex.priceAt(2020, rates)))
end

------------------------------------------------------------------------
-- game script
------------------------------------------------------------------------

local function money(v)
	v = math.floor((tonumber(v) or 0) + 0.5)
	local s = tostring(math.abs(v))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then out = out:sub(2) end
	return (v < 0 and "-" or "") .. out
end

local function monthName(m)
	m = tonumber(m)
	if not m then return "?" end
	return string.format("%d-%02d", math.floor(m / 12), m % 12 + 1)
end

-- one journal entry; false + why when it could not be sent
local function book(charge)
	return pcall(function()
		local J = api.type.JournalEntry
		local entry = J.new()
		entry.amount = charge.amount
		entry.time = -1
		entry.category.type = J.Type.MAINTENANCE
		if charge.kind == BUILD_STREET or charge.kind == BUILD_TRACK then
			-- a build's surcharge (5.): the row vanilla books the build in
			entry.category.type = J.Type.CONSTRUCTION
			entry.category.construction = charge.kind == BUILD_TRACK and J.Construction.TRACK or J.Construction.STREET
		elseif charge.kind == "vehicle" then
			entry.category.maintenance = J.Maintenance.VEHICLE
		elseif charge.kind == "vmaint" then
			entry.category.maintenance = J.Maintenance.VEHICLE_MAINTENANCE
		elseif charge.kind == "signal" then
			entry.category.maintenance = J.Maintenance.INFRASTRUCTURE
			entry.category.construction = J.Construction.SIGNAL
		else
			entry.category.maintenance = J.Maintenance.INFRASTRUCTURE
			entry.category.construction = charge.kind == "track" and J.Construction.TRACK or J.Construction.STREET
		end
		entry.category.carrier = J.Carrier[charge.carrier]
		-- no callback: not allowed from a game script's update
		api.cmd.sendCommand(api.cmd.makeJournalBookAssetCmd(api.engine.util.getPlayer(), entry, api.type.Vec3f.new(0, 0, 0)))
	end)
end

local function isBuild(kind) return kind == BUILD_STREET or kind == BUILD_TRACK end

-- a charge's kind in the bill ring (core/bill_ring.lua): the crew is the
-- fixed part of the vehicle row; nil for a build's surcharge (an
-- investment, left out of the ring)
local function ringKind(c)
	if isBuild(c.kind) then return nil end
	if c.kind == "vehicle" then return c.fixed and "crew" or "running" end
	return c.kind
end

local function snapshotOk(p)
	return type(p) == "table" and tonumber(p.n) ~= nil and tonumber(p.month) ~= nil and tonumber(p.year) ~= nil and tonumber(p.at) ~= nil
end

-- the snapshot as saved: only what the next bill needs
local function keep(p)
	return { n = tonumber(p.n), month = tonumber(p.month), year = tonumber(p.year), day = tonumber(p.day), at = tonumber(p.at),
		total = type(p.total) == "table" and p.total or {},
		alias = type(p.alias) == "table" and next(p.alias) ~= nil and p.alias or nil }
end

-- The state's base for the upkeep: the last snapshot read, nil without one
-- and for an older version's (year columns, no total: the first table read
-- is a starting point then).
local function baseOf(s)
	return type(s.snap) == "table" and type(s.snap.total) == "table" and s.snap or nil
end

-- ms of a month of the game's clock
local function clockMonth() return billRing.monthMs() or bill.MONTH_MS end

-- The calendar month an older version billed the crew up to, by the
-- calendar (one that read year columns kept it as its snapshot's month);
-- nil for a state of this version and for one before its starting point.
local function calendarBilled(s)
	if tonumber(s.billedTo) then return nil end
	return tonumber(s.crewMonth) or (type(s.snap) == "table" and tonumber(s.snap.month)) or nil
end

-- An older version's state goes on by the game's clock (bill.carryOver),
-- worked out once, at the first look: later the calendar may have run at
-- another speed, and its date would no longer say when the last bill was.
-- Neither its last bill nor the first one here measures the next
-- (bill.jumps): the time between them may be anything from half a month to
-- one and a half.
local function carryOver(ctx, s, at, month, day)
	local old = calendarBilled(s)
	s.billedTo = bill.carryOver(old, at, month, day, clockMonth())
	s.crewMonth, s.triedAt, s.carried = old, nil, true
	s.snap = baseOf(s)
	if type(s.last) == "table" then s.last.partial = true end
	ctx.log.info(string.format("ledger %s: an older version's save, crew billed up to %s = month %d of the game's clock",
		monthName(month), monthName(old), s.billedTo))
end

-- whether the clock went back behind what the state was billed at. One
-- month under billedTo is not: a state carried over may be that far ahead
-- for a few days
local function wentBack(s, at, due)
	local base, billed = baseOf(s), tonumber(s.billedTo)
	return (base and tonumber(base.at) and at < base.at) or (billed and due < billed - 1) or false
end

-- whether entries of a bill are still to be sent (a build's surcharge is in
-- no row the table is read for)
local function billPending(s)
	for _, c in ipairs(type(s.pending) == "table" and s.pending or {}) do
		if not isBuild(c.kind) then return true end
	end
	return false
end

-- the mod's bookings in the table and those not yet (bill.splitBooked)
local splitBooked = bill.splitBooked

-- a bill's calendar months, one that starts and ends in the same (the
-- calendar standing still or slow) named once
local function monthRange(from, to)
	return monthName(from) .. (from ~= to and (".." .. monthName(to)) or "")
end

local function percent(part, whole)
	if not whole or whole <= 0 then return "-" end
	return string.format("%.1f%%", 100 * part / whole)
end

-- What came in over the billed time against what the mod billed, for
-- measuring the late-game economy in a test game (decision 2026-11-16:
-- measure first). Nominal, from vanilla's revenue rows: one per
-- carrier, so passengers and cargo come together (the finance table has
-- no split between them).
local function incomePart(res)
	local inc = res.income
	if not inc then return "income: table not read" end
	local per = {}
	for _, c in ipairs(bill.CARRIERS) do
		if inc[c] then per[#per + 1] = c .. " " .. money(inc[c]) end
	end
	return string.format("income: total %s%s (passengers and cargo together, the table has no split) | surcharge/income %s, fixed/income %s",
		money(inc.total), #per > 0 and (" = " .. table.concat(per, ", ")) or "", percent(res.surcharge, inc.total), percent(res.fixed, inc.total))
end

local function aliasText(alias)
	if type(alias) ~= "table" or next(alias) == nil then return "" end
	local parts = {}
	for _, c in ipairs(bill.CARRIERS) do
		if alias[c] then parts[#parts + 1] = c .. " = " .. tostring(alias[c]) end
	end
	return " (rows read once: " .. table.concat(parts, ", ") .. ", billed under the latter)"
end

-- the days of the month the two tables were read on ("?": a date without a
-- day, or no table before)
local function readDays(prev, now)
	local function d(p) return tonumber(p.day) and tostring(math.floor(p.day)) or "?" end
	return "tables read on day " .. d(prev) .. " and day " .. d(now)
end

-- the rail passenger cars' numbers for the bill (catalogue section below)
local railPassNumbers

-- the index the models' running costs carry now (the state's factor of
-- the kinds running and running_pass), for the bill line: the running cost
-- row gets no surcharge, so a write that did not happen (no load stamp, a
-- state that could not be read, a list that failed) shows only here. rp:
-- railPassNumbers' result (nil: not read)
local function runningText(s, rp)
	local function kindText(kind)
		local e = type(s.prices) == "table" and type(s.prices[kind]) == "table" and s.prices[kind] or nil
		local f = e and tonumber(e.factor) or nil
		if not f then return nil end
		return string.format("x %.3f (%s)", f, tostring(e.year or "?"))
	end
	local other, pass = kindText("running"), kindText("running_pass")
	local out = other and ("running costs in the models " .. other) or "running costs in the models: not written yet"
	out = out .. ", rail passenger cars " .. (pass or "not written yet")
	if type(rp) == "table" then
		out = out .. string.format(": %d cars (%d in a depot)%s", rp.n, rp.depot,
			rp.extra and (", about " .. money(rp.extra) .. " a month over the price index alone (vehicles out of a depot, maintenance not in it)") or "")
	end
	return out
end

-- the crew's part of the bill line: the vehicles by carrier with their
-- crew factor (D-20261216-09, D-20261216-17), so a reader can work the
-- amount out: "fixed: 9 vehicles (ROAD 4 x 0.4, RAIL 3 x 1, TRAM 2 x 0.7)
-- = 6 vehicle-equivalents x 60,000 a year x 1.448 x 1 month(s) = 43,440"
-- (each carrier rounded on
-- its own, so the total may differ from the product by a unit a carrier)
local function fixedPart(ctx, res, W)
	local parts, equiv = {}, 0
	local by = type(res.vehiclesBy) == "table" and res.vehiclesBy or {}
	for _, c in ipairs(bill.CARRIERS) do
		local n = tonumber(by[c])
		if n and n > 0 then
			local f = priceIndex.crewFactor(c)
			equiv = equiv + n * f
			parts[#parts + 1] = string.format("%s %d x %s", c, n, tostring(f))
		end
	end
	-- %g: the factors are tuned in test play (0.4 + 0.7 ... is not exact
	-- in binary) and must not print a float's tail in the sum
	return string.format("fixed: %d vehicles%s = %g vehicle-equivalents x %s a year x %.3f x %d month(s) = %s",
		res.vehicles, #parts > 0 and (" (" .. table.concat(parts, ", ") .. ")") or "", equiv,
		money(ctx.options.fixed_cost), W, res.months, money(res.fixed))
end

-- from: the calendar month the bill starts in; billed, due: the months of
-- the game's clock the crew was and is billed up to
local function summaryLine(ctx, from, prev, now, billed, due, res, P, W, rates, why, builds, running)
	local n = res.nominal
	local upkeep
	if res.read then
		local t = res.takenOut or {}
		-- taken out: the mod's own entries found in the rows, so a reader of
		-- the log can check them against the last bill's surcharge + crew.
		-- The running costs: the row less the mod's entries, which holds the
		-- index already (written into the models, 5.), so no surcharge
		-- comes of it; told so
		upkeep = string.format("nominal: track %s, road %s, %svehicle running %s%s, vehicle maintenance %s%s -> surcharge %s | own entries taken out: track %s, road %s, %svehicle running %s, vehicle maintenance %s%s",
			money(n.track), money(n.street), n.signal ~= nil and ("signal " .. money(n.signal) .. ", ") or "",
			money(n.vehicle), bill.surcharged("vehicle") and "" or " (indexed in the models, no surcharge)", money(n.vmaint),
			bill.surcharged("vmaint") and "" or " (from the running costs, no surcharge)", money(res.surcharge),
			money(t.track), money(t.street), t.signal ~= nil and ("signal " .. money(t.signal) .. ", ") or "",
			money(t.vehicle), money(t.vmaint), aliasText(now.alias))
			.. (res.held and (" (held: " .. money(res.held) .. ")") or "")
	else
		upkeep = "finance table not read (" .. tostring(why or "?") .. "), no surcharge"
	end
	local buildPart = ""
	if type(builds) == "table" and (tonumber(builds.n) or 0) > 0 then
		buildPart = string.format(" | builds since the last bill: %d, charged %s, surcharge %s", builds.n, money(builds.costs), money(builds.surcharge))
	end
	ctx.log.info(string.format("bill %s: price index %.3f, wage index %.3f (%s/%s a year, inflation setting level %s) | %s | %s | %s | total %s | %s%s | %s | %d month(s) of the game's clock (%d..%d)",
		monthRange(from, now.month), P, W, priceIndex.percent(rates.price), priceIndex.percent(rates.wage), tostring(rates.level),
		upkeep, running or "-", fixedPart(ctx, res, W), money(res.surcharge + res.fixed),
		incomePart(res), buildPart, readDays(prev or {}, now), due - billed, billed, due))
end

local function takeLedger(ctx, param)
	local s = ctx.state:get()
	-- nothing set here would be written: the GUI sends it again
	if ctx.state:broken() then return end
	if not snapshotOk(param) then
		-- once per save: the GUI sends it again every RESEND_SECONDS, and
		-- without a line nobody would see that no bill ever comes
		if not s.badWarned then
			s.badWarned = true
			ctx.state:set(s)
			ctx.log.warn("ledger snapshot unusable (" .. type(param) .. (type(param) == "table" and (", number " .. tostring(param.n) .. ", month " .. tostring(param.month) .. ", year " .. tostring(param.year) .. ", at " .. tostring(param.at)) or "") .. "): nothing billed")
		end
		return
	end
	local n, month, at = tonumber(param.n), tonumber(param.month), tonumber(param.at)
	-- a snapshot sent again after the first one arrived: done with
	if n <= (tonumber(s.seq) or 0) then return end
	local now = { month = month, day = tonumber(param.day), at = at, read = param.read == true, total = param.total,
		alias = param.alias, vehicles = param.vehicles }
	-- normally done by the GUI's first look already
	if calendarBilled(s) then
		carryOver(ctx, s, at, month, now.day)
		ctx.state:set(s)
	end
	local monthMs = clockMonth()
	local due = bill.dueMonth(at, monthMs)
	local prev, billed, from, why = baseOf(s), tonumber(s.billedTo), tonumber(s.crewMonth), param.why
	-- a clock gone back: afresh
	if wentBack(s, at, due) then prev, billed = nil, nil end
	-- the GUI sends none before the next month is due
	if billed and due <= billed then return end
	-- the state for the next snapshot, whatever is billed on this one: a
	-- table not read leaves the older one the base (its upkeep comes with the
	-- next one read), but is not tried again before the next is due
	local inTable, later = splitBooked(s.bookedLog, n)
	local carried = s.carried == true
	s.seq, s.billedTo, s.crewMonth, s.carried = n, due, month, nil
	if now.read then
		s.snap, s.bookedLog = keep(param), later
		-- taken mid-month (a load, switched on): the first bill is part of a
		-- month and no measure for the next (bill.jumps)
		s.snap.start = prev == nil or nil
	elseif not prev then
		s.snap = nil
	end
	if not billed then
		-- nothing to bill against: a starting point only
		ctx.state:set(s)
		ctx.log.info("ledger " .. monthName(month) .. ": starting point" .. (now.read and "" or (", finance table not read: " .. tostring(why))))
		return
	end
	if now.read and not prev then why = "no table read before to compare with" end
	local rates = priceIndex.currentRates()
	-- the indices of the time billed: the older table's year for the upkeep,
	-- the calendar year at the last bill for the crew
	local P = priceIndex.priceAt(prev and prev.year or math.floor(from / 12), rates)
	local W = priceIndex.wageAt(math.floor(from / 12), rates)
	local res = bill.compute(prev, now, inTable, P, W, ctx.options.fixed_cost, priceIndex.crewFactor, due - billed)
	local span = bill.span(prev and prev.at, at, monthMs)
	-- the insurance: a kind whose nominal jumped is not billed on this
	-- month (the other kinds and the crew, counted from the vehicles, are)
	local jumped = bill.jumps(s.last, res, span)
	if #jumped > 0 then
		local hold, parts = {}, {}
		for _, j in ipairs(jumped) do
			hold[j.kind] = true
			parts[#parts + 1] = string.format("%s %s -> %s a month", j.kind, money(j.before), money(j.now))
		end
		local kept, held = {}, 0
		for _, c in ipairs(res.charges) do
			if not c.fixed and hold[c.kind] then held = held - c.amount else kept[#kept + 1] = c end
		end
		ctx.log.warn(string.format("bill %s: nominal x%d or more against the last bill (%s): their surcharge %s not billed this month; the rows may hold bookings not taken out (report this line and the bill lines before it)",
			monthRange(from, month), bill.JUMP_FACTOR, table.concat(parts, ", "), money(held)))
		res.charges, res.held, res.surcharge = kept, held, res.surcharge - held
	end
	-- the check on the bill's time (bill.uneven), against the last whole
	-- bill: a line only when tracks and roads are off by x1.25 or more
	-- (not after a starting point: part of a month)
	local ratio = res.read and not prev.start and bill.uneven(s.last, res, span) or nil
	if ratio then
		ctx.log.info(string.format("bill %s: track and road upkeep x%.2f a month against the last bill (%s), %s; steady unless the network changed (report this line with the bill lines)",
			monthRange(from, month), ratio, monthRange(s.last.from, s.last.to), readDays(prev, now)))
	end
	local pending = type(s.pending) == "table" and s.pending or {}
	for _, c in ipairs(res.charges) do pending[#pending + 1] = c end
	s.pending = #pending > 0 and pending or nil
	-- builds: the build surcharges sent since the last bill, for the log
	local builds = type(s.builds) == "table" and s.builds or nil
	s.builds = nil
	-- from, to: calendar months; months: of the game's clock
	s.last = { from = from, to = month, months = res.months, span = span, price = P, wage = W, surcharge = res.surcharge, fixed = res.fixed,
		vehicles = res.vehicles, track = res.nominal.track, street = res.nominal.street, vehicle = res.nominal.vehicle,
		vmaint = res.nominal.vmaint, signal = res.nominal.signal, income = res.income and res.income.total or nil,
		-- not a measure for the next bill's insurance: part of a month, or a
		-- table not read, or the first after an older version's
		partial = (not res.read or prev.start == true or carried) or nil }
	-- the bill line's numbers for the telemetry recorder (s.last has more
	-- keys than the flattened state shows of a table). month = the
	-- game month (game ms / (default year / 12), as the other features'
	-- summaries) the bill starts in, from its older table's time.
	-- game_month / game_to_month: the months of the game's clock the crew
	-- was billed up to before and is now (bill.dueMonth), what the bill goes
	-- by. cal_month / cal_to_month: the calendar months at the bill before
	-- and at this one (the same twice, or some left out, at another calendar
	-- speed than 1); they are calendar keys (year * 12 + month - 1), another
	-- scale, which the recorder would read as a date some 1900 years on
	-- (review 2026-11-16)
	local v = {}
	local l = s.last
	for _, k in ipairs({ "price", "wage", "surcharge", "fixed", "vehicles", "income", "track", "street", "vehicle", "vmaint", "signal" }) do
		local x = tonumber(l[k])
		if x ~= nil and x == x then v[k] = x end
	end
	v.held = tonumber(res.held)
	v.partial = l.partial and 1 or 0
	-- the crew by carrier (D-20261216-09: ROAD's and TRAM's at their
	-- factors, crew_factor_road and crew_factor_tram), so the telemetry can share the crew out to lines of each carrier: fixed_road,
	-- vehicles_road ... for carriers with a vehicle; the months and the
	-- setting the bill used, so the amounts can be worked out again
	for _, c in ipairs(bill.CARRIERS) do
		local n = tonumber(res.vehiclesBy and res.vehiclesBy[c])
		if n and n > 0 then
			v["vehicles_" .. c:lower()] = n
			v["fixed_" .. c:lower()] = tonumber(res.fixedBy and res.fixedBy[c]) or 0
		end
	end
	v.crew_factor_road = priceIndex.crewFactor("ROAD")
	v.crew_factor_tram = priceIndex.crewFactor("TRAM")
	v.months = tonumber(res.months)
	v.fixed_cost = tonumber(ctx.options.fixed_cost)
	-- the income as this bill read it, by carrier (income_road ...), and
	-- when the two tables were read (the day of the month, the game ms): a
	-- recorder reading at another time sums other days (in game 2026-11-16:
	-- road, water and air off, rail equal)
	if type(res.income) == "table" then
		for _, c in ipairs(bill.CARRIERS) do
			local x = tonumber(res.income[c])
			if x ~= nil and x == x then v["income_" .. c:lower()] = x end
		end
	end
	v.read_day_from, v.read_day_to = prev and prev.day, now.day
	v.read_at_from, v.read_at_to = prev and prev.at, now.at
	v.cal_month, v.cal_to_month = from, month
	v.game_month, v.game_to_month = billed, due
	-- the rail passenger cars (D-20261201-13): the factors the models carry
	-- (factor_other: every other vehicle's running costs), the cars the
	-- company has and the month's extra over the price index alone, an
	-- estimate from those cars' running costs (not the maintenance row,
	-- not the cars in a depot); flat numbers for the telemetry recorder
	local okR, rp = pcall(railPassNumbers, s)
	if not okR then rp = nil end
	if type(rp) == "table" then
		v.factor_rail_pass, v.factor_other = rp.factorPass, rp.factorOther
		v.rail_pass_n, v.rail_pass_extra = rp.n, rp.extra
	end
	-- no older table: no month to file it under
	s.month_summary = prev and prev.at and { month = math.floor(prev.at / monthMs), v = v } or nil
	ctx.state:set(s)
	summaryLine(ctx, from, prev, now, billed, due, res, P, W, rates, why, builds, runningText(s, rp))
end

local function field(o, k)
	if o == nil then return nil end
	local ok, v = pcall(function() return o[k] end)
	return ok and v or nil
end

local function balance()
	local ok, b = pcall(function() return api.engine.util.finance.getPlayersBalance(api.engine.util.getPlayer()) end)
	return ok and tonumber(b) or nil
end

-- A build of streets or tracks (5.): what it charged x (index - 1), queued
-- for update (no command between a build's pre and post event). The
-- charged amount is param[2].costs, which Public Roads found to be what
-- the build took from the balance. The balance is read before (the pre
-- event's, `before`) and after: a build that left it as it was is not the
-- player's (the mod's own farms and closures, towns, industries, the AI:
-- in game 2026-11-17 hundreds of "went down by 0") and is not billed,
-- even with streets in it; a billed build whose balance went down by
-- other than its costs is told in the log. Neither balance readable
-- (infinite money): billed on the costs, nothing told. A post with no
-- pre's balance kept (`hasPre` false: its pre dropped, or came while the
-- state could not be read) while the balance can be read is not billed:
-- whose build it was cannot be told, and a bill for a town's street is
-- the worse error.
local function billBuild(ctx, s, param, before, hasPre)
	local costs = tonumber(field(field(param, 2), "costs"))
	if not costs or costs <= 0 then return false end
	local after = balance()
	if not hasPre and after then return false end
	if before and after and math.abs(before - after) <= 1 then return false end
	local kind = bill.buildKind(param)
	if not kind then return false end
	local P = priceIndex.value(ctx)
	local extra = bill.round(costs * (P - 1))
	if extra <= 0 then return false end
	if before and after and math.abs((before - after) - costs) > 1 then
		ctx.log.warn(string.format("build: charged %s by the build's costs, the balance went down by %s (surcharge %s on the costs)",
			money(costs), money(before - after), money(extra)))
	end
	local pending = type(s.pending) == "table" and s.pending or {}
	pending[#pending + 1] = { carrier = kind == BUILD_TRACK and "RAIL" or "ROAD", kind = kind, amount = -extra }
	s.pending = pending
	local b = type(s.builds) == "table" and s.builds or { n = 0, costs = 0, surcharge = 0 }
	b.n, b.costs, b.surcharge = (tonumber(b.n) or 0) + 1, (tonumber(b.costs) or 0) + costs, (tonumber(b.surcharge) or 0) + extra
	s.builds = b
	return true
end

-- The balances at the pre events still open, last on top ({ at = os.time,
-- balance }): a post is told by the pre just before it, so a build inside
-- another's pre and post (a script's, were the engine to apply it there)
-- reads its own balance and the outer one keeps its own, less the inner
-- one's change (moved along at the inner post). A single value
-- would hand the outer post the inner pre's balance, after the inner
-- charge: a player's build would read as one that left the balance as it
-- was. Builds that overlap without nesting (pre A, pre B, post A) are not
-- told apart: the engine applies one command at a time. A pre whose post
-- never came is dropped after BUILD_HOLD_SECONDS (as inBuild), and at
-- most PRE_BALANCES_MAX are kept.
local PRE_BALANCES_MAX = 8

local function openPres(s, t)
	local list = {}
	if type(s.preBalances) == "table" then
		for _, e in ipairs(s.preBalances) do
			local at = type(e) == "table" and tonumber(e.at) or nil
			if at and t >= at and t - at < BUILD_HOLD_SECONDS then list[#list + 1] = e end
		end
	end
	return list
end

local function markBuild(ctx, name, param)
	local s = ctx.state:get()
	if ctx.state:broken() then return end
	local t = os.time()
	local pres = openPres(s, t)
	-- an older version's single value: never read (its pre's post is gone),
	-- taken out at the first build event
	local old = s.preBalance ~= nil
	s.preBalance = nil
	if name == PRE_BUILD then
		s.inBuild = t
		pres[#pres + 1] = { at = t, balance = balance() }
		while #pres > PRE_BALANCES_MAX do table.remove(pres, 1) end
		s.preBalances = pres
	else
		local top = table.remove(pres)
		local before = top and tonumber(top.balance) or nil
		local billed = billBuild(ctx, s, param, before, top ~= nil)
		-- the outer build's balance window holds this one's charge: moved by
		-- it, so the outer post sees only its own (a town's street around
		-- the player's track is not billed off the track's charge)
		local outer = pres[#pres]
		local after = before and outer and tonumber(outer.balance) and balance() or nil
		if after then outer.balance = tonumber(outer.balance) + (after - before) end
		if not s.inBuild and not billed and not top and not old then return end
		s.preBalances = #pres > 0 and pres or nil
		-- still inside an outer build: hold the bookings until its post, from
		-- the oldest pre still open (a pre whose post never came holds them
		-- BUILD_HOLD_SECONDS from itself, not from each later build)
		s.inBuild = #pres > 0 and (tonumber(pres[1].at) or t) or nil
	end
	ctx.state:set(s)
end

-- per worker, only to skip work: one look at the state a second
local lastLook = nil

local function bookPending(ctx)
	local t = os.time()
	if lastLook == t then return end
	lastLook = t
	local s = ctx.state:get()
	if ctx.state:broken() then return end
	if type(s.pending) ~= "table" or #s.pending == 0 then return end
	if s.inBuild then
		local since = tonumber(s.inBuild)
		if since and t >= since and t - since < BUILD_HOLD_SECONDS then return end
		ctx.log.warn("a build's pre event came without its post: bookings held back " .. BUILD_HOLD_SECONDS .. " s, now sent")
		s.inBuild = nil
	end
	local list = s.pending
	local log = type(s.bookedLog) == "table" and s.bookedLog or {}
	-- tagged with the snapshot they go out after (bill.splitBooked): the
	-- next snapshot's table holds them. Not the game time: in game every
	-- entry stayed in the table's nominal (2026-11-16), and a clock of the
	-- game script against the GUI's is a guess either way
	local n = tonumber(s.seq) or 0
	for _, c in ipairs(list) do
		if not isBuild(c.kind) then
			log[#log + 1] = { key = bill.key(c.carrier, c.kind), amount = tonumber(c.amount) or 0, n = n }
		end
	end
	-- the list is taken out of the state in the same hook that sends it: the
	-- core writes the state when the hook returns (after the sends), so a
	-- send that raises does not keep the list for a resend every second (a
	-- lost entry is less harm than a doubled one); a hook that raises before
	-- the write leaves the list, and it is sent again
	s.pending, s.bookedLog = nil, log
	ctx.state:set(s)
	local failed = 0
	local firstErr
	for _, c in ipairs(list) do
		local ok, err = book(c)
		if not ok then
			failed = failed + 1
			firstErr = firstErr or err
		else
			local kind = ringKind(c)
			if kind then billRing.note(ctx, c.carrier, kind, tonumber(c.amount)) end
		end
	end
	if failed > 0 then
		ctx.log.warn(string.format("%d of %d journal entries not sent: %s", failed, #list, tostring(firstErr)))
	end
end

------------------------------------------------------------------------
-- catalogue prices (5.)
------------------------------------------------------------------------

-- id of this load (core/load_marker.lua), nil when it cannot be read
local function loadStamp()
	local ok, m = pcall(loadMarker.read)
	return ok and type(m) == "table" and m.stamp ~= nil and tostring(m.stamp) or nil
end

local function resName(rep, id)
	local ok, n = pcall(rep.getName, id)
	return ok and n ~= nil and tostring(n) or tostring(id)
end

-- per worker, only to skip work: the second of the last look; the index
-- this worker last found written in every kind and when; the ids of a
-- load per kind ({ [kind] = { stamp, ids } }); whether the missing marker
-- was logged; per kind the load whose resources could not be listed
local priceLook, priceSeen, priceIds, stampWarned, priceFailed = nil, nil, {}, false, {}
-- per worker: the last fault of each kind logged
local kindFault = {}

local function sampleText(kind, sample)
	if not sample then return "" end
	local function v(x)
		if sample.field == "priceScale" then return string.format("%.3f", x) end
		if kind == "vehicle" or kind == "running" or kind == "running_pass" then return money(x) end
		return string.format("%.1f", x)
	end
	return string.format(", e.g. %s %s %s -> %s", sample.name, sample.field, v(sample.nominal), v(sample.now))
end

-- One kind's pass. e: what the state says its resources carry (or nil);
-- P: the kind's factor this year (spec.factor: the price index, for the
-- rail passenger cars' running costs the price and wage indices mixed);
-- seen: this look's scan of the models, shared by the kinds (catalogue.ids).
-- Returns the new entry (nil: leave the state as it is), the log part
-- (nil: nothing to tell) and whether a write was made.
local function pricePass(ctx, kind, e, stamp, P, year, seen)
	local spec = catalogue.SPEC[kind]
	local rep = api and api.res and api.res[spec.rep]
	local thisLoad = e ~= nil and e.stamp == stamp
	local known = thisLoad
	local changed = nil
	if e ~= nil and not thisLoad and catalogue.stillWritten(rep, kind, e.sample) then
		-- a new stamp over resources that kept the last write: taking them
		-- for nominal would scale them twice. Recorded at once: true
		-- whatever happens below, and the line is not repeated by every
		-- look until a write succeeds
		known = true
		ctx.log.warn(string.format("%s: new load %s but %s still holds the written %s: the resources were not read again, taken as x %.3f",
			spec.label, stamp, tostring(e.sample.name), tostring(e.sample.now), tonumber(e.factor) or 1))
		changed = {}
		for k, v in pairs(e) do changed[k] = v end
		changed.stamp = stamp
		e = changed
	end
	local applied = known and tonumber(e.factor) or 1
	local carry = known and type(e.carry) == "table" and next(e.carry) ~= nil and e.carry or nil
	if catalogue.same(applied, P) and carry == nil then
		-- as loaded and the index is 1 (1900 or before): nothing to write
		if not known then return { stamp = stamp, factor = P, year = year }, nil, false end
		return changed, nil, false
	end
	-- what a write of this load missed is tried again at the next year or
	-- load, not at every look: a resource that cannot be written now will
	-- not be writable ten seconds later either
	if thisLoad and tonumber(e.tried) == year then return changed, nil, false end
	local cache = priceIds[kind]
	local ids = cache and cache.stamp == stamp and cache.ids or nil
	if not ids then
		if priceFailed[kind] == stamp then return changed, nil, false end
		local why
		ids, why = catalogue.ids(rep, kind, seen)
		if not ids then
			-- once per worker and load: a repository that cannot be listed
			-- will not be listable a second later either
			priceFailed[kind] = stamp
			ctx.log.warn(spec.label .. ": not listed (" .. tostring(why) .. "), prices left as they are")
			return changed, nil, false
		end
		priceIds[kind] = { stamp = stamp, ids = ids }
	end
	local t0 = os.time()
	local r = catalogue.apply(rep, kind, ids, applied, P, carry)
	-- the entry first: from here on nothing may stop it reaching the state,
	-- or the next look would take the written values for nominal
	local entry
	if r.written == 0 and r.failed > 0 then
		-- nothing written: the resources carry what they did
		entry = known and { stamp = stamp, factor = applied, year = e.year, carry = e.carry, sample = e.sample, tried = year }
			or { stamp = stamp, factor = 1, year = year, tried = year }
	else
		-- carry: the few a write missed (normally none), so the state stays
		-- small
		entry = { stamp = stamp, factor = P, year = year, carry = r.carry, sample = r.sample, tried = year }
	end
	local okLog, said = pcall(function()
		local sample = r.sample
		if sample then sample.name = resName(rep, sample.id) end
		if r.failed > 0 then
			ctx.log.warn(string.format("%s: %d of %d not written (tried again at the next year or load): %s", spec.label, r.failed, #ids, tostring(r.firstErr)))
		end
		ctx.log.over(kind .. " price scan s", os.time() - t0, SLOW_SCAN_S, #ids .. " " .. spec.label)
		-- a kind written with another factor than the price index says it
		local label = spec.factor == catalogue.SPEC.vehicle.factor and spec.label
			or string.format("%s x %.3f", spec.label, P)
		return { part = string.format("%s %d: %d written%s, %d left%s", label, #ids, r.written,
			r.byScale > 0 and (" (" .. r.byScale .. " by priceScale)") or "", r.left, sampleText(kind, sample)),
			from = known and applied or nil }
	end)
	return entry, okLog and said or { part = spec.label .. ": written, log failed: " .. tostring(said) }, r.written > 0
end

local function catalogueState(s)
	local p = type(s.prices) == "table" and s.prices or {}
	-- the vehicles' entry of the first version (one kind only, as vp)
	if p.vehicle == nil and type(s.vp) == "table" then p.vehicle = s.vp end
	return p
end

-- The rail passenger cars' numbers for the bill (D-20261201-13): the
-- factors the models carry under this load (factorPass, factorOther; nil
-- when not written under it), the cars the company has (n, depot: of them
-- in a depot) and extra, the month's running costs over the price index
-- alone ((factorPass - factorOther) x their nominal / 12, cars out of a
-- depot; nil without both factors). nil when the vehicles cannot be read.
railPassNumbers = function(s)
	local prices = catalogueState(s)
	local stamp = loadStamp()
	local function factorOf(kind)
		local e = prices[kind]
		if stamp == nil or type(e) ~= "table" or e.stamp ~= stamp then return nil end
		return tonumber(e.factor)
	end
	local fp, fo = factorOf("running_pass"), factorOf("running")
	local rep = api and api.res and api.res.modelRep
	-- the resources carry fp under this load, nominal otherwise
	local f = catalogue.fleet(rep, fp or 1)
	if f == nil then return nil end
	local extra = (fp and fo) and bill.round(f.nominal * (fp - fo) / 12) or nil
	return { factorPass = fp, factorOther = fo, n = f.n, depot = f.depot, extra = extra }
end

local function cataloguePrices(ctx)
	local t = os.time()
	if priceLook == t then return end
	priceLook = t
	local year = priceIndex.year()
	if not year then return end
	local rates = priceIndex.currentRates()
	local P = priceIndex.priceAt(year, rates)
	-- the wage index too: the rail passenger cars' running costs follow it
	-- in part (D-20261201-13)
	local W = priceIndex.wageAt(year, rates)
	if priceSeen and catalogue.same(priceSeen.factor, P) and catalogue.same(priceSeen.wage, W)
		and t >= priceSeen.at and t - priceSeen.at < PRICE_RECHECK_SECONDS then return end
	-- without the load's id nobody can tell nominal resources from written
	-- ones: writing then could scale a price twice
	local stamp = loadStamp()
	if not stamp then
		if not stampWarned then
			stampWarned = true
			ctx.log.warn("catalogue prices: the load marker has no stamp (see the load-time line), prices left as they are")
		end
		return
	end
	local s = ctx.state:get()
	-- what is written must be recorded, or the next look scales it again
	if ctx.state:broken() then return end
	local prices = catalogueState(s)
	local parts, dirty, wrote, nominal, from = {}, false, false, false, nil
	local seen = {}
	for _, kind in ipairs(catalogue.KINDS) do
		local ok, e, said, w = pcall(pricePass, ctx, kind, type(prices[kind]) == "table" and prices[kind] or nil, stamp,
			catalogue.SPEC[kind].factor(P, W), year, seen)
		if not ok then
			-- one kind's fault keeps the others going; the state of that kind
			-- stays, so its next look tries again (one line per worker while
			-- the fault stays the same)
			local msg = tostring(e)
			if kindFault[kind] ~= msg then
				kindFault[kind] = msg
				ctx.log.warn("catalogue prices: " .. kind .. " failed: " .. msg)
			end
		else
			kindFault[kind] = nil
			if e ~= nil then prices[kind], dirty = e, true end
			if said then
				parts[#parts + 1] = said.part
				from = from or said.from
			elseif e ~= nil and not w and e.sample == nil and catalogue.same(e.factor, 1) then
				nominal = true
			end
			wrote = wrote or w
		end
	end
	-- the first version's vp goes once it is read as prices.vehicle
	if dirty or s.vp ~= nil then
		s.prices, s.vp = prices, nil
		ctx.state:set(s)
	end
	priceSeen = { factor = P, wage = W, at = t }
	if #parts > 0 then
		ctx.log.info(string.format("catalogue prices %d (%s): price index %.3f (%s a year) | %s",
			year, from and ("from " .. string.format("%.3f", from)) or "after load", P, priceIndex.percent(rates.price), table.concat(parts, " | ")))
	elseif nominal and not wrote then
		ctx.log.info(string.format("catalogue prices %d: price index %.3f, prices nominal", year, P))
	end
end

-- in its own pcall: it shares the update hook with the monthly bookings,
-- and a fault here must not count against those (the core stops a hook
-- after a few failures). A line per worker when the fault is a new one
-- and when it is over, not one a second.
local priceFault = nil
local function cataloguePricesGuarded(ctx)
	local ok, err = pcall(cataloguePrices, ctx)
	if not ok then
		err = tostring(err)
		if priceFault ~= err then
			priceFault = err
			ctx.log.warn("catalogue prices failed (tried again every second): " .. err)
		end
	elseif priceFault ~= nil then
		priceFault = nil
		ctx.log.info("catalogue prices: working again")
	end
end

local function fare(ctx, id)
	if id ~= PASSENGERS and id ~= FREIGHT then return nil end
	-- city_flat_fare prices every passenger ride with the index already
	if id == PASSENGERS and ctx.isOn("city_flat_fare") == true then return nil end
	local P = priceIndex.value(ctx)
	if P == 1 then return nil end
	return { [0] = P }
end

local function init(_ctx)
	return {}
end

-- 6. The bank's loan offers (D-20261216-03): vanilla's loan game script
-- runs through price_index/loan.script.lua, which scales each new offer to
-- vanilla's 1900 amount x the price index (price_index/loans.lua has why
-- and how). Only while on: switched off, loan.gs stays vanilla's.
F.modifiers = {
	loadGameScript = function(fileName, script, ctx)
		local out, what, info = loans.patch(fileName, script, loans.loadCheck)
		if what == "wrapped" then
			ctx.log.info("wrapped " .. tostring(fileName) .. ": update and handleEvent -> " .. loans.OWN.update:gsub("@update$", "") .. " (loan offers follow the price index)")
		elseif what == "foreign" then
			ctx.log.warn("not wrapped " .. tostring(fileName) .. ": another mod's script " .. tostring(info) .. " (loan offers left as that script makes them)")
		elseif what == "unresolved" then
			ctx.log.warn("not wrapped " .. tostring(fileName) .. ": " .. tostring(info) .. " (loan offers left as vanilla makes them)")
		end
		return out
	end,
}

F.gameScript = {
	events = { FARE, LEDGER, CARRY_OVER, PRE_BUILD, POST_BUILD },
	-- snap: the last ledger snapshot whose table was read, the base of the
	-- next upkeep bill (keep; start: a starting point); seq: the number of
	-- the last snapshot taken, read or not; billedTo: the last month of the
	-- game's clock the crew was billed up to (bill.dueMonth); crewMonth: the
	-- calendar month at that bill, whose year's wages the next one goes by;
	-- carried: an older version's state, no bill since (carryOver);
	-- bookedLog: the mod's entries since snap ({ key, amount,
	-- n = seq when sent }; an older version's carry month or at, and count
	-- as in the next table); pending: entries to send (a
	-- build's surcharge among them, kind BUILD_*); inBuild: os.time of a
	-- build's pre event without its post yet; preBalances: the balances at
	-- the pre events still open (markBuild); builds: the build surcharges
	-- since the last bill ({ n, costs, surcharge }, for its log line); badWarned: an unusable
	-- snapshot was logged; last: the last bill (partial: no measure for
	-- bill.jumps); prices: per kind of catalogue_price.KINDS what its resources
	-- carry ({ stamp = the load's id, factor = the price index written,
	-- year, carry = the ones a write missed and the factor they still
	-- carry, sample = one written, to tell resources not read again at a
	-- load; kinds vehicle = purchase prices, running = running costs,
	-- running_pass = the rail passenger cars' running costs, written with
	-- 0.4 x price index + 0.6 x wage index, D-20261201-13);
	-- vp: the vehicles' entry as the first version kept it (read
	-- as prices.vehicle, dropped at the next write)
	stateVersion = 1,
	init = init,
	update = function(ctx, _dt)
		bookPending(ctx)
		cataloguePricesGuarded(ctx)
	end,
	handleEvent = function(ctx, _src, id, name, param)
		if name == FARE then return fare(ctx, id) end
		if name == LEDGER then
			takeLedger(ctx, param)
		elseif name == CARRY_OVER then
			local s = ctx.state:get()
			-- sent again, or a state it cannot be written to: nothing to do
			if ctx.state:broken() or not calendarBilled(s) or type(param) ~= "table" or not tonumber(param.at) or not tonumber(param.month) then return nil end
			carryOver(ctx, s, tonumber(param.at), tonumber(param.month), tonumber(param.day))
			ctx.state:set(s)
		elseif name == PRE_BUILD or name == POST_BUILD then
			markBuild(ctx, name, param)
		end
		return nil
	end,
	-- the bookings are in the journal for good; what was not sent yet and
	-- the starting point go (switched on again, billing starts afresh).
	-- prices stays: the prices written stay in the resources until the
	-- next load, and switched on again within this load the nominal must be
	-- read back through the factor
	onDisable = function(ctx)
		local old = ctx.state:get()
		local s = init(ctx)
		s.prices, s.vp = old.prices, old.vp
		ctx.state:set(s)
		lastLook = nil
		priceLook, priceSeen = nil, nil
	end,
}

------------------------------------------------------------------------
-- GUI: the snapshots
------------------------------------------------------------------------

-- per GUI Lua state, only to skip work: a look every LOOK_SECONDS of the
-- clock, every LOOK_FRAMES frames without one
local look = clock.ticker(LOOK_SECONDS, LOOK_FRAMES)

-- The booking probe (PROBE_BOOKINGS), per GUI Lua state: { from = the
-- month of its first look, base = { [kind] = the sum over
-- the carriers at the last look }, changes = { text }, more = changes not
-- listed, reads = { the days a snapshot was sent } }; false once logged.
local probe = nil
local PROBE_KINDS = { track = "track", street = "road", signal = "signal", vehicle = "vehicle running", vmaint = "vehicle maintenance" }
local PROBE_ORDER = { "track", "street", "signal", "vehicle", "vmaint" }

local function probeSums(total)
	local out = {}
	for _, kind in ipairs(PROBE_ORDER) do
		local v = 0
		for _, c in ipairs(bill.CARRIERS) do v = v + (tonumber(total[bill.key(c, kind)]) or 0) end
		out[kind] = v
	end
	return out
end

local function dayName(month, day)
	return monthName(month) .. "-" .. (day and string.format("%02d", math.floor(day)) or "??")
end

-- one look of the probe: what moved since the last look, by day; one line
-- once the table of the month after next was read (a whole month and two
-- month starts seen)
-- sent: the snapshot sent at this look (its table is reused, not read
-- again)
local function probeLook(ctx, month, day, sent)
	if not PROBE_BOOKINGS or probe == false or not devTests.on(ctx) then return end
	local total
	if sent then
		total = sent.read and sent.total or nil
	else
		local t0 = perf.now()
		total = ledger.readTable()
		local t1 = t0 and perf.now() or nil
		if t1 then ctx.log.over("ledger probe read ms", math.floor((t1 - t0) / 100 + 0.5) / 10, SLOW_READ_MS, "month " .. monthName(month)) end
	end
	if probe == nil then
		probe = { from = month, base = total and probeSums(total) or nil, changes = {}, more = 0, reads = {} }
		return
	end
	if total then
		local now = probeSums(total)
		if probe.base then
			local parts = {}
			for _, kind in ipairs(PROBE_ORDER) do
				local d = now[kind] - (probe.base[kind] or 0)
				if d ~= 0 then parts[#parts + 1] = PROBE_KINDS[kind] .. " " .. money(d) end
			end
			if #parts > 0 then
				if #probe.changes < PROBE_MAX then
					probe.changes[#probe.changes + 1] = dayName(month, day) .. " " .. table.concat(parts, ", ")
				else
					probe.more = probe.more + 1
				end
			end
		end
		probe.base = now
	end
	-- a resend of the same month is listed once (its first day)
	if sent and probe.readMonth ~= month then
		probe.readMonth = month
		probe.reads[#probe.reads + 1] = dayName(month, day)
	end
	-- given up when no snapshot gets sent (it would read every look for
	-- good)
	if (sent and month >= probe.from + 2) or month >= probe.from + 4 then
		ctx.log.info(string.format("ledger probe (from the load, the table at every look, own entries included): %s%s | snapshots sent %s",
			#probe.changes > 0 and table.concat(probe.changes, "; ") or "no change",
			probe.more > 0 and (" (+" .. probe.more .. " more)") or "", table.concat(probe.reads, ", ")))
		probe = false
	end
end

-- an event for the game script; whether it was sent
local function sendEvent(ctx, name, param)
	local ok, err = pcall(function()
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "hummer_age_of_mobility", name, param))
	end)
	if not ok then ctx.log.warn("ledger not sent: " .. tostring(err)) end
	return ok
end

-- whether something sent at `sent` is still given time to arrive
local function waiting(t, sent)
	return t == nil or (sent and t >= sent and t - sent < RESEND_SECONDS) or false
end

-- A snapshot, when a month of the game's clock is due (see the top of the
-- file), no entry of the last bill is still to be sent, and it was not sent
-- within RESEND_SECONDS. The snapshot when it was sent, else false.
local function sendSnapshot(ctx, t, month, year, day)
	local own = ctx.gameState and ctx.gameState:get() or nil
	if type(own) ~= "table" then own = {} end
	local at = engine.gameTime()
	if not at then return false end
	local g = ctx.guiState:get()
	if calendarBilled(own) then
		if not (g.carried and waiting(t, g.carriedAt)) and sendEvent(ctx, CARRY_OVER, { at = at, month = month, day = day }) then
			g.carried, g.carriedAt = true, t
			ctx.guiState:set(g)
		end
		return false
	end
	-- its entries would be in no table yet, or in this one: not told apart
	if billPending(own) then return false end
	local monthMs = clockMonth()
	local due, billed = bill.dueMonth(at, monthMs), tonumber(own.billedTo)
	if billed and not wentBack(own, at, due) then
		if due <= billed then return false end
	elseif due ~= math.floor(at / monthMs) then
		-- a starting point waits for the 7 days too: a month's crew would be
		-- due right after it
		return false
	end
	local n = (tonumber(own.seq) or 0) + 1
	-- (another month asks anew at once, as it always did: the game script
	-- takes one of a number only)
	if g.sent == n and g.sentDue == due and waiting(t, g.sentAt) then return false end
	local t0 = perf.now()
	local snap, why = ledger.snapshot(n, month, year, day)
	local t1 = t0 and perf.now() or nil
	if t1 then ctx.log.over("ledger read ms", math.floor((t1 - t0) / 100 + 0.5) / 10, SLOW_READ_MS, "month " .. monthName(month)) end
	snap.why = why
	if not sendEvent(ctx, LEDGER, snap) then return false end
	g.sent, g.sentDue, g.sentAt = n, due, t
	ctx.guiState:set(g)
	return snap
end

F.gui = {
	update = function(ctx)
		local due, t = look()
		if not due then return end
		local month, year, day = ledger.date()
		if not month then return end
		local sent = sendSnapshot(ctx, t, month, year, day)
		-- a fault in the probe stops the probe, never the snapshots
		local okP, errP = pcall(probeLook, ctx, month, day, sent)
		if not okP then
			probe = false
			ctx.log.warn("ledger probe stopped: " .. tostring(errP))
		end
	end,
}

return F
