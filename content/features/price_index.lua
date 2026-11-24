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
--    Every transport vehicle counts, also one stopped or in a depot: the
--    decision does not say, either reading works, kept so for now.
-- 5. Purchases and builds: the purchase price of every vehicle model
--    (D-20261116-54) and its running costs (D-20261124-05) become nominal
--    x the price index, written into the resources right after each load
--    and at each year change (catalogue_price.lua has why and how). The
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
--
-- How the nominal amounts are read: the GUI (main thread) reads vanilla's
-- finance table once a calendar month, on READ_DAY or the first look
-- after it (ledger.lua; the finance util raised
-- std::exception from a game script, 2026-11-15) and sends it to the game
-- script as a script event; the game script compares it with the month
-- before, takes its own bookings out again, and bills (bill.lua). Its own
-- bookings are told by the snapshot they went out after (bill.splitBooked),
-- never by comparing the GUI's game time with the game script's. A carrier
-- the table hands out as another's (TRAM as ROAD, in game 2026-11-16) is
-- read once (ledger.readTable): read twice, each month's surcharge came
-- back as nominal and the bill grew x7.8 a month. bill.jumps holds the
-- surcharge of a month whose nominal jumped x3 all the same. Not at the
-- month's first look: the bookings at a month's start (vanilla's upkeep,
-- vehicle_aging's bill) came before that look in some months and after it
-- in others, so a bill held 0.5 to 1.5 months of them (in game
-- 2026-11-16); read on the same day each month, a bill holds every booking
-- made on a fixed day of the month once. Commands
-- go from update only, without a callback, and not between a build's pre
-- and post event (a command sent from inside a build asserts
-- "!m_betweenChanges", Public Roads 6460963).
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"
local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"
local bill = require "hummer_age_of_mobility::/features/price_index/bill.lua"
local ledger = require "hummer_age_of_mobility::/features/price_index/ledger.lua"
local loadMarker = require "hummer_age_of_mobility::/core/load_marker.lua"
local catalogue = require "hummer_age_of_mobility::/features/price_index/catalogue_price.lua"
local devTests = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"

local F = {}

F.id = "price_index"
F.name = { ja = "物価指数と人件費指数", en = "Price and wage indices" }
F.description = {
	ja = "お金の値打ちを年とともに変えます。物価指数（インフレ「普通」で年1.5%、1900年=1、2020年に約6倍）を運賃・貨物の収入、建物の建設費・維持費（バニラの年代係数の表の代わり）、線路・道路・信号の維持費と車両の運行費・整備費にかけます。車両の購入価格と運行費は、車両の型の値を物価指数に合わせて書き換えます（読み込み時と年が変わるたび）。運行費は、購入画面と車両の窓に出る額のとおりに払います（乗務員の固定費と経年劣化の上乗せは別に請求します）。車両の整備費は、バニラが運行費の値から計算するので、運行費と一緒に上がります。線路・道路・信号の維持費は、毎月、バニラの額との差額を請求します。売却額も今の価格から出るので、古い車両も値上がりした分だけ高く売れます。線路・道路（橋・トンネル・踏切・地形工事を含む）を建設すると、バニラの建設費との差額（建設費 ×（物価指数 − 1））を建設の直後に、バニラの建設費と同じ財務の行へ別の記帳として請求します。建設前のプレビューに出る費用はバニラの額のままです。駅など建物を含む建設（建物を取り壊す建設も）は建物の表で上がるので、差額は請求しません。車両1台ごとに乗務員の固定費（人件費指数、インフレ「普通」で年2.5%）を毎月請求します。建物の表と車両の値は読み込み時に入るので、切り替えたらセーブを読み直してください。" .. priceIndex.EXPLAIN.ja .. "設定の段ごとの年の伸びは " .. priceIndex.levelsText("ja") .. " で、どちらの指数にも同じ割合で効きます。「なし」では物価も賃金も上がりません（建物の年代係数も1のまま）。" .. priceIndex.CHANGE_NOTE.ja,
	en = "Makes money worth less over the years. The price index (1.5% a year at \"Normal\" inflation, 1 in 1900, about 6 in 2020) applies to fares and freight income, construction cost and upkeep of buildings (in place of vanilla's year cost table), and the upkeep of tracks, roads and signals and the running and maintenance costs of vehicles. Vehicle purchase prices and running costs are written into the vehicle models to follow the price index (at load and at each new year), so the running cost shown when buying and in the vehicle window is what is charged (the crew cost and the ageing surcharge come on top). Vehicle maintenance rises along with the running cost, since vanilla works it out from that value. For track, road and signal upkeep, the difference to vanilla's amount is billed monthly. The sale price follows today's price, so an old vehicle also sells for more as prices rise. Building tracks and roads (bridges, tunnels, level crossings and terrain work included) is billed the difference to vanilla's construction cost (the cost x (price index - 1)) right after the build, as an entry of its own in the finance row of vanilla's construction cost. The preview before building shows vanilla's cost. A build with buildings in it, such as a station (or one that pulls buildings down), rises through the building table and gets no difference billed. Each vehicle pays a fixed crew cost every month (wage index, 2.5% a year at \"Normal\" inflation). The building table and the vehicle values are set at load: reload the save after switching. " .. priceIndex.EXPLAIN.en .. " The yearly growth by level: " .. priceIndex.levelsText("en") .. ", the same factor on both indices. At \"None\" neither prices nor wages rise (the buildings' year table stays at 1 too). " .. priceIndex.CHANGE_NOTE.en,
}
F.defaultEnabled = true

-- The default 60,000: about the price of the cheapest 1900 vehicle paid
-- every year; the reference is american_post_coach's purchase price 48,441
-- read in game by price_probe (stdout 2026-11-16 03:26Z, "cost now
-- get{price=48441 ...}").
F.params = {
	{
		key = "fixed_cost",
		name = { ja = "車両1台の固定費（年、1900年の額）", en = "Fixed cost per vehicle (a year, 1900 money)" },
		tooltip = {
			ja = "乗務員の費用。車両1台ごとに、この額 × 人件費指数 を毎月12分の1ずつ請求します（定員に関係なく1台ごと）。初期設定の 60,000 は、1900年の馬車（約48,000）とほぼ同じ額を年に払う目安です。",
			en = "The crew. Each vehicle pays this x the wage index a year, a twelfth each month, whatever its size. The default, 60,000, is close to what a 1900 coach costs (about 48,000), paid every year.",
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
-- GUI -> game script: the month's ledger snapshot
local LEDGER = "price_index.ledger"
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
-- seconds the GUI waits before it sends a month's snapshot again when the
-- game script has not taken it (an unreadable state, a lost command)
local RESEND_SECONDS = 30
-- the day of the month the GUI reads the table on (or at its first look
-- after): well after the bookings at the month's start, which raced the
-- look on the 1st (2026-11-16: aom-long-12m, the February table held
-- vehicle_aging's February bill and vanilla's half month of upkeep, the
-- others did not), and away from mid-month, where vanilla's other half
-- month of track and road upkeep seems to come (its amounts move in steps
-- of half a month; PROBE_BOOKINGS tells the days)
local READ_DAY = 8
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

local function snapshotOk(p)
	return type(p) == "table" and tonumber(p.month) ~= nil and tonumber(p.year) ~= nil
end

-- the snapshot as saved: only what the next bill needs
local function keep(p)
	return { month = tonumber(p.month), year = tonumber(p.year), day = tonumber(p.day), at = tonumber(p.at), read = p.read == true,
		ytd = type(p.ytd) == "table" and p.ytd or {}, years = type(p.years) == "table" and p.years or {},
		alias = type(p.alias) == "table" and next(p.alias) ~= nil and p.alias or nil,
		vehicles = type(p.vehicles) == "table" and p.vehicles or {}, signals = p.signals == true }
end

-- the mod's bookings in the table and those not yet (bill.splitBooked: by
-- the month of the snapshot they were sent after, not by a clock)
local splitBooked = bill.splitBooked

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
	if inc.noBase then return "income: no base yet (the month before has no revenue rows), shares from next month" end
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

-- the days of the month the two tables were read on ("?": an older
-- version's snapshot, or a date without a day)
local function readDays(prev, now)
	local function d(p) return tonumber(p.day) and tostring(math.floor(p.day)) or "?" end
	return "tables read on day " .. d(prev) .. " and day " .. d(now)
end

-- the index the models' running costs carry now (the state's factor of
-- the kind running), for the bill line: the running cost row gets no
-- surcharge, so a write that did not happen (no load stamp, a state that
-- could not be read, a list that failed) shows only here
local function runningText(s)
	local e = type(s.prices) == "table" and type(s.prices.running) == "table" and s.prices.running or nil
	local f = e and tonumber(e.factor) or nil
	if not f then return "running costs in the models: not written yet" end
	return string.format("running costs in the models x %.3f (%s)", f, tostring(e.year or "?"))
end

local function summaryLine(ctx, prev, now, res, P, W, rates, why, builds, running)
	local n = res.nominal
	local upkeep
	if prev.read and now.read then
		local t = res.takenOut or {}
		-- taken out: the mod's own entries found in the rows, so a reader of
		-- the log can check them against the last bill's surcharge + crew.
		-- The running costs: the row less the mod's entries, which holds the
		-- index already (written into the models, 5.), so no surcharge
		-- comes of it; told so
		upkeep = string.format("nominal: track %s, road %s, %svehicle running %s%s, vehicle maintenance %s%s -> surcharge %s%s | own entries taken out: track %s, road %s, %svehicle running %s, vehicle maintenance %s%s",
			money(n.track), money(n.street), n.signal ~= nil and ("signal " .. money(n.signal) .. ", ") or "",
			money(n.vehicle), bill.surcharged("vehicle") and "" or " (indexed in the models, no surcharge)", money(n.vmaint),
			bill.surcharged("vmaint") and "" or " (from the running costs, no surcharge)", money(res.surcharge),
			res.lostYear and (" (no " .. tostring(res.lostYear) .. " column in the table: the rest of that year not billed)") or "",
			money(t.track), money(t.street), t.signal ~= nil and ("signal " .. money(t.signal) .. ", ") or "",
			money(t.vehicle), money(t.vmaint), aliasText(now.alias))
			.. (res.signalNoBase and " (signals: no base yet, billed from next month)" or "")
			.. (res.held and (" (held: " .. money(res.held) .. ")") or "")
	else
		upkeep = "finance table not read (" .. tostring(why or (now.read and "the month before was not read" or "?")) .. "), no surcharge"
	end
	local buildPart = ""
	if type(builds) == "table" and (tonumber(builds.n) or 0) > 0 then
		buildPart = string.format(" | builds since the last bill: %d, charged %s, surcharge %s", builds.n, money(builds.costs), money(builds.surcharge))
	end
	ctx.log.info(string.format("bill %s..%s: price index %.3f, wage index %.3f (%s/%s a year, inflation setting level %s) | %s | %s | fixed: %d vehicles x %s a year x %.3f x %d month(s) = %s | total %s | %s%s | %s",
		monthName(prev.month), monthName(now.month), P, W, priceIndex.percent(rates.price), priceIndex.percent(rates.wage), tostring(rates.level),
		upkeep, running or "-", res.vehicles, money(ctx.options.fixed_cost), W, res.months, money(res.fixed), money(res.surcharge + res.fixed),
		incomePart(res), buildPart, readDays(prev, now)))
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
			ctx.log.warn("ledger snapshot unusable (" .. type(param) .. (type(param) == "table" and (", month " .. tostring(param.month) .. ", year " .. tostring(param.year)) or "") .. "): nothing billed")
		end
		return
	end
	local now = keep(param)
	local prev = s.snap
	if type(prev) == "table" and tonumber(prev.month) == now.month then return end
	if type(prev) ~= "table" or not tonumber(prev.month) or now.month < tonumber(prev.month) then
		-- the first month (or a clock gone back): a starting point only
		-- taken mid-month (a load, switched on): the first bill is part of a
		-- month and no measure for the next (bill.jumps)
		now.start = true
		s.snap, s.bookedLog = now, select(2, splitBooked(s.bookedLog, now.month))
		ctx.state:set(s)
		ctx.log.info("ledger " .. monthName(now.month) .. ": starting point" .. (now.read and "" or (", finance table not read: " .. tostring(param.why))))
		return
	end
	local rates = priceIndex.currentRates()
	-- the indices of the time billed (the older snapshot's year)
	local P = priceIndex.priceAt(prev.year, rates)
	local W = priceIndex.wageAt(prev.year, rates)
	local inTable, later = splitBooked(s.bookedLog, now.month)
	local res = bill.compute(prev, now, inTable, P, W, ctx.options.fixed_cost)
	if not res then return end
	-- the insurance: a kind whose nominal jumped is not billed on this
	-- month (the other kinds and the crew, counted from the vehicles, are)
	local jumped = bill.jumps(s.last, res)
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
		ctx.log.warn(string.format("bill %s..%s: nominal x%d or more against the last bill (%s): their surcharge %s not billed this month; the rows may hold bookings not taken out (report this line and the bill lines before it)",
			monthName(prev.month), monthName(now.month), bill.JUMP_FACTOR, table.concat(parts, ", "), money(held)))
		res.charges, res.held, res.surcharge = kept, held, res.surcharge - held
	end
	-- the check on the bill's time (bill.uneven), against the last whole
	-- bill: a line only when tracks and roads are off by x1.25 or more
	-- (not after a starting point or with a year's rest lost: part of a
	-- month)
	local ratio = prev.read and now.read and not prev.start and not res.lostYear and bill.uneven(s.last, res) or nil
	if ratio then
		ctx.log.info(string.format("bill %s..%s: track and road upkeep x%.2f a month against the last bill (%s..%s), %s; steady unless the network changed (report this line with the bill lines)",
			monthName(prev.month), monthName(now.month), ratio, monthName(s.last.from), monthName(s.last.to), readDays(prev, now)))
	end
	local pending = type(s.pending) == "table" and s.pending or {}
	for _, c in ipairs(res.charges) do pending[#pending + 1] = c end
	s.pending = #pending > 0 and pending or nil
	if now.read then
		s.snap, s.bookedLog = now, later
	else
		-- the upkeep of this month is billed with the next table read: the
		-- old values stay the base, the bookings since then stay counted
		s.snap = { month = now.month, year = prev.year, day = prev.day, at = prev.at, read = prev.read, ytd = prev.ytd,
			years = prev.years, vehicles = now.vehicles, signals = prev.signals }
	end
	-- builds: the build surcharges sent since the last bill, for the log
	local builds = type(s.builds) == "table" and s.builds or nil
	s.builds = nil
	s.last = { from = prev.month, to = now.month, price = P, wage = W, surcharge = res.surcharge, fixed = res.fixed,
		vehicles = res.vehicles, track = res.nominal.track, street = res.nominal.street, vehicle = res.nominal.vehicle,
		vmaint = res.nominal.vmaint, signal = res.nominal.signal, income = res.income and not res.income.noBase and res.income.total or nil,
		-- not a measure for the next bill's insurance: part of a month, or
		-- a year's rest lost, or a table not read
		partial = (prev.start == true or res.lostYear ~= nil or not (prev.read and now.read)) or nil }
	-- the bill line's numbers for the telemetry recorder (s.last has 14
	-- keys, more than the flattened state shows of a table). month = the
	-- game month (game ms / (default year / 12), as the other features'
	-- summaries) the bill starts in, from its snapshot's time: the ledger's
	-- own months (the line's "from".."to", cal_month / cal_to_month) are
	-- calendar keys (year * 12 + month - 1), another scale, which the
	-- recorder would read as a date some 1900 years on (review 2026-11-16)
	local v = {}
	local l = s.last
	for _, k in ipairs({ "price", "wage", "surcharge", "fixed", "vehicles", "income", "track", "street", "vehicle", "vmaint", "signal" }) do
		local x = tonumber(l[k])
		if x ~= nil and x == x then v[k] = x end
	end
	v.held = tonumber(res.held)
	v.partial = l.partial and 1 or 0
	-- the income as this bill read it, by carrier (income_road ...), and
	-- when the two tables were read (the day of the month, the game ms):
	-- the bill reads on its first look on or after the 8th, which at a
	-- high speed is the 9th, so a recorder reading on the 8th itself sums
	-- another day (in game 2026-11-16: road, water and air off, rail equal)
	if type(res.income) == "table" and not res.income.noBase then
		for _, c in ipairs(bill.CARRIERS) do
			local x = tonumber(res.income[c])
			if x ~= nil and x == x then v["income_" .. c:lower()] = x end
		end
	end
	v.read_day_from, v.read_day_to = tonumber(prev.day), tonumber(now.day)
	v.read_at_from, v.read_at_to = tonumber(prev.at), tonumber(now.at)
	v.cal_month, v.cal_to_month = tonumber(prev.month), tonumber(now.month)
	local okY, yMs = pcall(api.util.getDefaultYearDuration)
	yMs = okY and tonumber(yMs) or nil
	local at = tonumber(prev.at)
	-- an older snapshot without its time: no month to file it under
	s.month_summary = (at and yMs and yMs > 0) and { month = math.floor(at / (yMs / 12)), v = v } or nil
	ctx.state:set(s)
	summaryLine(ctx, prev, now, res, P, W, rates, param.why, builds, runningText(s))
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
	local month = type(s.snap) == "table" and tonumber(s.snap.month) or nil
	for _, c in ipairs(list) do
		if not isBuild(c.kind) then
			log[#log + 1] = { key = bill.key(c.carrier, c.kind), amount = tonumber(c.amount) or 0, month = month }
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
		if kind == "vehicle" or kind == "running" then return money(x) end
		return string.format("%.1f", x)
	end
	return string.format(", e.g. %s %s %s -> %s", sample.name, sample.field, v(sample.nominal), v(sample.now))
end

-- One kind's pass. e: what the state says its resources carry (or nil).
-- Returns the new entry (nil: leave the state as it is), the log part
-- (nil: nothing to tell) and whether a write was made.
local function pricePass(ctx, kind, e, stamp, P, year)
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
		ids, why = catalogue.ids(rep, kind)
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
		return { part = string.format("%s %d: %d written%s, %d left%s", spec.label, #ids, r.written,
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

local function cataloguePrices(ctx)
	local t = os.time()
	if priceLook == t then return end
	priceLook = t
	local year = priceIndex.year()
	if not year then return end
	local rates = priceIndex.currentRates()
	local P = priceIndex.priceAt(year, rates)
	if priceSeen and catalogue.same(priceSeen.factor, P) and t >= priceSeen.at and t - priceSeen.at < PRICE_RECHECK_SECONDS then return end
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
	for _, kind in ipairs(catalogue.KINDS) do
		local ok, e, said, w = pcall(pricePass, ctx, kind, type(prices[kind]) == "table" and prices[kind] or nil, stamp, P, year)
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
	priceSeen = { factor = P, at = t }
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

F.gameScript = {
	events = { FARE, LEDGER, PRE_BUILD, POST_BUILD },
	-- snap: the last ledger snapshot billed against (start: a starting
	-- point); bookedLog: the mod's entries since then ({ key, amount,
	-- month = snap.month when sent }; an older version's carry at, a game
	-- time, and count as in the next table); pending: entries to send (a
	-- build's surcharge among them, kind BUILD_*); inBuild: os.time of a
	-- build's pre event without its post yet; preBalances: the balances at
	-- the pre events still open (markBuild); builds: the build surcharges
	-- since the last bill ({ n, costs, surcharge }, for its log line); badWarned: an unusable
	-- snapshot was logged; last: the last bill (partial: no measure for
	-- bill.jumps); prices: per kind of catalogue_price.KINDS what its resources
	-- carry ({ stamp = the load's id, factor = the price index written,
	-- year, carry = the ones a write missed and the factor they still
	-- carry, sample = one written, to tell resources not read again at a
	-- load; kinds vehicle = purchase prices, running = running costs });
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
-- GUI: the month's snapshot
------------------------------------------------------------------------

-- per GUI Lua state, only to skip work: a look every LOOK_SECONDS of the
-- clock, every LOOK_FRAMES frames without one
local look = clock.ticker(LOOK_SECONDS, LOOK_FRAMES)

-- The booking probe (PROBE_BOOKINGS), per GUI Lua state: { from = the
-- month of its first look, year, base = { [kind] = this year's sum over
-- the carriers at the last look }, changes = { text }, more = changes not
-- listed, reads = { the days a snapshot was sent } }; false once logged.
local probe = nil
local PROBE_KINDS = { track = "track", street = "road", signal = "signal", vehicle = "vehicle running", vmaint = "vehicle maintenance" }
local PROBE_ORDER = { "track", "street", "signal", "vehicle", "vmaint" }

local function probeSums(ytd, year)
	local out = {}
	for _, kind in ipairs(PROBE_ORDER) do
		local v = 0
		for _, c in ipairs(bill.CARRIERS) do
			local row = ytd[bill.key(c, kind)]
			v = v + (type(row) == "table" and tonumber(row[bill.yearKey(year)]) or 0)
		end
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
local function probeLook(ctx, month, year, day, sent)
	if not PROBE_BOOKINGS or probe == false or not devTests.on(ctx) then return end
	local ytd
	if sent then
		ytd = sent.read and sent.ytd or nil
	else
		local t0 = perf.now()
		ytd = ledger.readTable(year, month)
		local t1 = t0 and perf.now() or nil
		if t1 then ctx.log.over("ledger probe read ms", math.floor((t1 - t0) / 100 + 0.5) / 10, SLOW_READ_MS, "month " .. monthName(month)) end
	end
	if probe == nil then
		probe = { from = month, year = year, base = ytd and probeSums(ytd, year) or nil, changes = {}, more = 0, reads = {} }
		return
	end
	if ytd then
		-- a new year: its column starts from nothing
		if year ~= probe.year then
			probe.year, probe.base = year, probeSums({}, year)
		end
		local now = probeSums(ytd, year)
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

-- The month's snapshot, when it is due: not taken yet, READ_DAY reached
-- (a date without a day: at once, as before), not sent within
-- RESEND_SECONDS. The snapshot when it was sent, else false.
local function sendSnapshot(ctx, t, month, year, day)
	local own = ctx.gameState and ctx.gameState:get() or nil
	local have = type(own) == "table" and type(own.snap) == "table" and tonumber(own.snap.month) or nil
	if have == month then return false end
	-- the same day every month, at the first look on it or after; a load,
	-- a starting point and a month the game script missed wait for it too
	if day and day < READ_DAY then return false end
	local g = ctx.guiState:get()
	if g.sent == month and (t == nil or (g.sentAt and t >= g.sentAt and t - g.sentAt < RESEND_SECONDS)) then return false end
	local t0 = perf.now()
	local snap, why = ledger.snapshot(month, year, day)
	local t1 = t0 and perf.now() or nil
	if t1 then ctx.log.over("ledger read ms", math.floor((t1 - t0) / 100 + 0.5) / 10, SLOW_READ_MS, "month " .. monthName(month)) end
	snap.why = why
	local ok, err = pcall(function()
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "hummer_age_of_mobility", LEDGER, snap))
	end)
	if not ok then
		ctx.log.warn("ledger not sent: " .. tostring(err))
		return false
	end
	g.sent, g.sentAt = month, t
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
		local okP, errP = pcall(probeLook, ctx, month, year, day, sent)
		if not okP then
			probe = false
			ctx.log.warn("ledger probe stopped: " .. tostring(errP))
		end
	end,
}

return F
