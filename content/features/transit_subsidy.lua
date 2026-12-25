-- Public transport subsidy (decision D-20261117-04, left to the
-- coordinator): every month a share of what the passenger lines' vehicles
-- cost (buses, trams, passenger trains, ships and planes) comes back as a
-- subsidy. Freight is left out: AoM's regional theme is what passengers
-- expect (motorisation), and subsidising freight as well would shift the
-- whole balance. The share depends on the region and the decade
-- (rates.lua, provisional, x0 .. x2 by the setting) and moves over 5 years
-- when the region changes (era_and_region's region.mix).
--
-- Why a refund of running costs (the decision's grounds): a surcharge on
-- fares would give most to the lines that earn most, the opposite of a
-- subsidy; a grant on construction is paid once and stays for good
-- (D-20261115-29). A refund works only while the lines run, and eases the
-- late game's costs, which the price index makes heavy, by region.
--
-- How, on price_index's monthly flow (price_index.lua has the details):
-- 1. The GUI reads vanilla's finance table once a calendar month, on
--    READ_DAY or the first look after it (price_index/ledger.lua), keeps
--    the vehicle running cost and vehicle maintenance rows, weighs the
--    fleet per carrier (fleet.lua: the passengers' part of each carrier)
--    and sends it to the game script as a script event of its own.
-- 2. The game script takes what each carrier's two rows spent since the
--    month before (model.lua: vanilla's costs and every AoM booking in
--    those rows: price_index's crew cost, vehicle_aging's ageing bill;
--    the price index is in vanilla's amounts, D-20261124-05), the
--    passengers' share of it, x the rate, and books that from update as a positive SUBSIDY journal entry of the carrier (the
--    finance window's subsidy row). Vanilla's own subsidies are not
--    touched.
-- 3. No double counting: the subsidy goes to a row neither this nor
--    price_index reads (ledger.kindOf reads the maintenance and revenue
--    rows only), so it never enters price_index's own entries taken out
--    nor next month's nominal, and a carrier whose rows the table hands
--    out as another's (TRAM as ROAD, 2026-11-16) is read once, its
--    vehicles weighed in with the other's.
-- Commands go from update only, without a callback, and not between a
-- build's pre and post event (price_index.lua).
local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local billRing = require "hummer_age_of_mobility::/core/bill_ring.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"
local ledger = require "hummer_age_of_mobility::/features/price_index/ledger.lua"
local bill = require "hummer_age_of_mobility::/features/price_index/bill.lua"
local model = require "hummer_age_of_mobility::/features/transit_subsidy/model.lua"
local fleet = require "hummer_age_of_mobility::/features/transit_subsidy/fleet.lua"
local rates = require "hummer_age_of_mobility::/features/transit_subsidy/rates.lua"

local F = {}

F.id = "transit_subsidy"
F.name = { ja = "公共交通への補助", en = "Public transport subsidy" }
F.description = {
	ja = "旅客を運ぶ路線（バス・トラム・旅客列車・旅客船・旅客機）の車両の費用の一部を、毎月、補助金として払い戻します。対象は車両の運行費・整備費（物価指数・人件費指数で上がった分を含む）と、乗務員の固定費・経年劣化の上乗せで、貨物は対象外です。割合は文化圏と年代で決まり（欧州：1960年代10%・1970年代25%・1980年代から40%、北米：1970年代から20%、日本：1970年代から5%、それより前は0%）、設定の倍率をかけます。文化圏を途中で変えたときは5年かけて移ります。財務では助成金の行に入り、バニラの助成金には触りません。割合が変わる10年には時代紹介に1行出ます。",
	en = "Every month a share of what the vehicles of passenger lines (buses, trams, passenger trains, ships and planes) cost comes back as a subsidy: vehicles' running and maintenance costs (with what the price and wage indices add) plus the fixed (crew) cost and ageing surcharge. Freight gets none. The share depends on the cultural region and the decade (Europe: 10% in the 1960s, 25% in the 1970s, 40% from the 1980s; North America: 20% from the 1970s; Japan: 5% from the 1970s; 0% before), times the setting's factor, and moves over 5 years when the cultural region is changed. It shows in the finance window's subsidy row; vanilla's subsidies are not touched. A decade where the share changes gets a line in its era introduction.",
}
-- Off and not offered in the settings or the AoM window (D-20261126-21:
-- 「複雑な話をしているわりに効果がみえにくそうだなと思うので、AoMウィンドウ
-- での言及も外して、デフォルトオフ（設定変更もできなくてOK)」). The code
-- stays: with hidden (core/registry.lua) the game hands no param for it,
-- so it reads as off and none of its hooks run.
F.defaultEnabled = false
F.hidden = true
-- the era introduction's subsidy line, for the translation files (rates.lua)
F.runtimeStrings = rates.runtimeStrings()

F.params = {
	{
		key = "mult",
		name = { ja = "補助の割合の倍率", en = "Subsidy share factor" },
		tooltip = {
			ja = "文化圏と年代の割合にかける倍率。×0 で補助なし。",
			en = "Multiplies the share set by cultural region and decade. x0: no subsidy.",
		},
		values = {
			{ value = 0, ja = "×0", en = "x0" },
			{ value = 0.5, ja = "×0.5", en = "x0.5" },
			{ value = 1, ja = "×1", en = "x1" },
			{ value = 2, ja = "×2", en = "x2" },
		},
		default = 3,
	},
}

-- GUI -> game script: the month's snapshot
local LEDGER = "transit_subsidy.ledger"
local PRE_BUILD = "onPreBuildProposal"
local POST_BUILD = "onPostBuildProposal"

-- as price_index.lua: the read day, the resend wait, the build hold, the
-- GUI's look interval
local READ_DAY = 8
local RESEND_SECONDS = 30
local BUILD_HOLD_SECONDS = 30
local LOOK_SECONDS = 2
local LOOK_FRAMES = 120
-- the GUI's read of the table and the fleet: a line when it takes longer
-- (ms, core/perf.lua's clock: the GUI's clock stays the same all frame)
local SLOW_READ_MS = 50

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

------------------------------------------------------------------------
-- game script
------------------------------------------------------------------------

-- one subsidy entry (amount positive: money in); false + why when not sent
local function book(c)
	return pcall(function()
		local J = api.type.JournalEntry
		local entry = J.new()
		entry.amount = c.amount
		entry.time = -1
		entry.category.type = J.Type.SUBSIDY
		entry.category.carrier = J.Carrier[c.carrier]
		-- no callback: not allowed from a game script's update
		api.cmd.sendCommand(api.cmd.makeJournalBookAssetCmd(api.engine.util.getPlayer(), entry, api.type.Vec3f.new(0, 0, 0)))
	end)
end

local function snapshotOk(p)
	return type(p) == "table" and tonumber(p.month) ~= nil and tonumber(p.year) ~= nil
end

-- the snapshot as saved: only what the next month needs
local function keep(p)
	return { month = tonumber(p.month), year = tonumber(p.year), day = tonumber(p.day), at = tonumber(p.at), read = p.read == true,
		total = model.vehicleRows(p.total),
		alias = type(p.alias) == "table" and next(p.alias) ~= nil and p.alias or nil,
		weights = type(p.weights) == "table" and p.weights or {} }
end

local function pct(v) return string.format("%.1f%%", 100 * (tonumber(v) or 0)) end

local function summaryLine(ctx, prev, now, res, base, mult, why)
	local per = {}
	for _, c in ipairs(res.carriers) do
		per[#per + 1] = string.format("%s %s x %s = %s -> %s", c.carrier, money(c.spent), pct(c.share), money(c.cost), money(c.amount))
	end
	local body
	if res.read then
		body = string.format("vehicle rows spent %s, passengers' part %s%s -> subsidy %s",
			money(res.spent), money(res.cost), #per > 0 and (" (" .. table.concat(per, "; ") .. ")") or "", money(res.amount))
	else
		body = "finance table not read (" .. tostring(why or (now.read and "the month before was not read" or "?")) .. "), no subsidy"
	end
	ctx.log.info(string.format("subsidy %s..%s: rate %s (table %s x %s) | %s | %d of %d vehicles carry passengers on a line",
		monthName(prev.month), monthName(now.month), pct(base * mult), pct(base), tostring(mult), body, res.passVehicles, res.vehicles))
end

-- The month's numbers for the telemetry recorder (as price_index's
-- month_summary: month = the game month of the older snapshot's time).
local function monthSummary(prev, now, res, base, mult)
	local v = { rate = base * mult, rate_table = base, mult = mult, spent = res.spent, cost = res.cost, subsidy = res.amount,
		-- the months the rows were read over: from the last table read
		-- (prev.base, a month whose table was not read in between)
		months = now.month - (tonumber(prev.base) or tonumber(prev.month) or now.month), vehicles = res.vehicles, pass_vehicles = res.passVehicles, read = res.read and 1 or 0,
		cal_month = tonumber(prev.month), cal_to_month = tonumber(now.month) }
	for _, c in ipairs(res.carriers) do
		local k = c.carrier:lower()
		v["spent_" .. k], v["cost_" .. k], v["subsidy_" .. k], v["share_" .. k] = c.spent, c.cost, c.amount, c.share
	end
	for k, x in pairs(v) do
		if type(x) ~= "number" or x ~= x then v[k] = nil end
	end
	local okY, yMs = pcall(api.util.getDefaultYearDuration)
	yMs = okY and tonumber(yMs) or nil
	local at = tonumber(prev.at)
	return (at and yMs and yMs > 0) and { month = math.floor(at / (yMs / 12)), v = v } or nil
end

local function takeLedger(ctx, param)
	local s = ctx.state:get()
	-- nothing set here would be written: the GUI sends it again
	if ctx.state:broken() then return end
	if not snapshotOk(param) then
		if not s.badWarned then
			s.badWarned = true
			ctx.state:set(s)
			ctx.log.warn("ledger snapshot unusable (" .. type(param) .. "): no subsidy")
		end
		return
	end
	local now = keep(param)
	local prev = s.snap
	if type(prev) == "table" and tonumber(prev.month) == now.month then return end
	-- an older version's snapshot has year columns and no total: nothing to
	-- compare with
	if type(prev) ~= "table" or type(prev.total) ~= "table" or not tonumber(prev.month) or now.month < tonumber(prev.month) then
		s.snap = now
		ctx.state:set(s)
		ctx.log.info("ledger " .. monthName(now.month) .. ": starting point" .. (now.read and "" or (", finance table not read: " .. tostring(param.why))))
		return
	end
	-- the rate of the time paid for (the older snapshot's month, as
	-- price_index takes the index of the billed time): its decade, and a
	-- region switch blended by the month (year + month / 12), so the share
	-- moves month by month over the 5 years, not in yearly steps
	local base = rates.rate(ctx.peek("era_and_region"), prev.month / 12)
	local mult = tonumber(ctx.options.mult) or 1
	local res = model.compute(prev, now, base * mult)
	if not res then return end
	if mult > 0 then
		local pending = type(s.pending) == "table" and s.pending or {}
		for _, c in ipairs(res.carriers) do
			if c.amount > 0 then pending[#pending + 1] = { carrier = c.carrier, amount = c.amount } end
		end
		s.pending = #pending > 0 and pending or nil
	end
	if now.read then
		s.snap = now
	else
		-- this month's costs come with the next table read: the old rows stay
		-- the base, the fleet is today's
		s.snap = { month = now.month, year = prev.year, day = prev.day, at = prev.at, read = prev.read, total = prev.total,
			alias = prev.alias, weights = now.weights, base = tonumber(prev.base) or tonumber(prev.month) }
	end
	s.last = { from = prev.month, to = now.month, rate = base * mult, subsidy = res.amount, cost = res.cost }
	s.month_summary = monthSummary(prev, now, res, base, mult)
	ctx.state:set(s)
	summaryLine(ctx, prev, now, res, base, mult, param.why)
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
		ctx.log.warn("a build's pre event came without its post: subsidy held back " .. BUILD_HOLD_SECONDS .. " s, now sent")
		s.inBuild = nil
	end
	local list = s.pending
	-- out of the state in the same hook that sends it (price_index: a lost
	-- entry is less harm than a doubled one)
	s.pending = nil
	ctx.state:set(s)
	local failed, firstErr = 0, nil
	for _, c in ipairs(list) do
		local ok, err = book(c)
		if not ok then
			failed = failed + 1
			firstErr = firstErr or err
		else
			-- an income: positive, as booked (core/bill_ring.lua)
			billRing.note(ctx, c.carrier, "subsidy", tonumber(c.amount))
		end
	end
	if failed > 0 then
		ctx.log.warn(string.format("%d of %d subsidy entries not sent: %s", failed, #list, tostring(firstErr)))
	end
end

local function init(_ctx)
	return {}
end

F.gameScript = {
	events = { LEDGER, PRE_BUILD, POST_BUILD },
	-- snap: the last snapshot (model.lua's shape); pending: subsidy entries
	-- to send ({ carrier, amount }); inBuild: os.time of a build's pre event
	-- without its post yet; last: the last month's subsidy (for the log
	-- and the window); month_summary: its numbers for the telemetry;
	-- badWarned: an unusable snapshot was logged
	stateVersion = 1,
	init = init,
	update = function(ctx, _dt)
		bookPending(ctx)
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if name == LEDGER then
			takeLedger(ctx, param)
		elseif name == PRE_BUILD or name == POST_BUILD then
			markBuild(ctx, name)
		end
		return nil
	end,
	-- what was booked stays in the journal; what was not sent and the
	-- starting point go (switched on again, it starts afresh)
	onDisable = function(ctx)
		ctx.state:set(init(ctx))
		lastLook = nil
	end,
}

------------------------------------------------------------------------
-- GUI: the month's snapshot
------------------------------------------------------------------------

-- per GUI Lua state, only to skip work: a look every LOOK_SECONDS of the
-- clock, every LOOK_FRAMES frames without one
local look = clock.ticker(LOOK_SECONDS, LOOK_FRAMES)

-- one vehicle's crew cost a year in today's money by carrier, as
-- price_index bills it (core crewYear: buses and trucks x0.4, trams x0.7,
-- D-20261216-17); empty while it is off (no crew in the weights)
local function crewYearBy(ctx)
	if ctx.isOn("price_index") ~= true then return {} end
	local o = ctx.optionsOf("price_index")
	local fixed, wage = tonumber(o and o.fixed_cost) or 0, priceIndex.wage(ctx)
	local out = {}
	for _, c in ipairs(bill.CARRIERS) do out[c] = priceIndex.crewYear(fixed, wage, c) end
	return out
end

local function sendSnapshot(ctx, t, month, year, day)
	local own = ctx.gameState and ctx.gameState:get() or nil
	local have = type(own) == "table" and type(own.snap) == "table" and tonumber(own.snap.month) or nil
	if have == month then return end
	if day and day < READ_DAY then return end
	local g = ctx.guiState:get()
	if g.sent == month and (t == nil or (g.sentAt and t >= g.sentAt and t - g.sentAt < RESEND_SECONDS)) then return end
	local t0 = perf.now()
	local total, why, alias = ledger.readTable()
	local weights, rcFail = fleet.weights(crewYearBy(ctx))
	local t1 = t0 and perf.now() or nil
	if t1 then ctx.log.over("ledger and fleet read ms", math.floor((t1 - t0) / 100 + 0.5) / 10, SLOW_READ_MS, "month " .. monthName(month)) end
	local snap = { month = month, year = year, day = day, at = engine.gameTime(), read = total ~= nil,
		total = model.vehicleRows(total), alias = alias, weights = weights, why = why, rcFail = rcFail }
	local ok, err = pcall(function()
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "hummer_age_of_mobility", LEDGER, snap))
	end)
	if not ok then
		ctx.log.warn("ledger not sent: " .. tostring(err))
		return
	end
	if rcFail > 0 and g.rcWarned ~= month then
		g.rcWarned = month
		ctx.log.warn(string.format("running cost unreadable for %d vehicles (weighed by the crew cost only)", rcFail))
	end
	g.sent, g.sentAt = month, t
	ctx.guiState:set(g)
end

F.gui = {
	update = function(ctx)
		local due, t = look()
		if not due then return end
		local month, year, day = ledger.date()
		if not month then return end
		sendSnapshot(ctx, t, month, year, day)
	end,
}

return F
