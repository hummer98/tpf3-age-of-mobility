-- The trade record (decision D-20261115-27): once a calendar month every
-- industry's shipping is read (vanilla's productionRating x min(1,
-- shipped / output)) and the months it reached the threshold, in the last
-- N, are kept in this feature's slice. Nothing in the game changes. The
-- industry upgrades' boost and storage do not ask it any more (they save
-- up the cargo shipped instead, D-20261116-69); other features can, through
-- trade_record/record.lua's hasRecord / months on ctx.peek("trade_record").
--
-- Cost: one pass a month in one update, five engine calls per industry,
-- the ids copied out of the walk first (no engine call inside
-- forEachEntityWithComponent). One log line a month.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local record = require "hummer_age_of_mobility::/features/trade_record/record.lua"

local F = {}

F.id = "trade_record"
F.name = { ja = "産業の取引実績", en = "Industry trade record" }
F.description = {
	ja = "毎月1回、すべての産業の出荷の評価（バニラの「生産の評価 × 出荷量 ÷ 生産量（上限1）」）を読み、閾値以上の月の数を直近の期間で記録する。ゲームの動きは何も変えない。産業のアップグレードの増産の条件には使わない（そちらは取引量）。",
	en = "Once a month every industry's shipping is read (vanilla's \"production rating x shipped / output, at most 1\") and the months at or above a threshold in a recent window are recorded. Nothing in the game changes; the industry upgrades' boost does not use it (it uses the trade volume instead).",
}
F.defaultEnabled = true

F.params = {
	{
		key = "threshold",
		name = { ja = "実績になる評価", en = "Rating that counts" },
		tooltip = {
			ja = "この評価以上の月を実績として数える。バニラの自動拡張は 0.25 で始まり 0.75 で確実になる。0.5 はその中間。",
			en = "Months at or above this rating count. Vanilla's automatic extension starts at 0.25 and is sure at 0.75; 0.5 is halfway.",
		},
		values = {
			{ value = 0.25, ja = "0.25", en = "0.25" },
			{ value = 0.5, ja = "0.5", en = "0.5" },
			{ value = 0.75, ja = "0.75", en = "0.75" },
		},
		default = 2,
	},
	{
		key = "window",
		name = { ja = "数える期間", en = "Window" },
		tooltip = {
			ja = "直近この月数のうち、実績になった月を数える。",
			en = "The months that counted are taken from this many recent months.",
		},
		values = {
			{ value = 6, ja = "6か月", en = "6 months" },
			{ value = 12, ja = "12か月", en = "12 months" },
			{ value = 24, ja = "24か月", en = "24 months" },
		},
		default = 2,
	},
}

local function yearMs()
	local ok, y = pcall(api.util.getDefaultYearDuration)
	y = ok and tonumber(y) or nil
	if y and y > 0 then return y end
	return nil
end

local function monthName(m)
	m = tonumber(m)
	if not m then return "?" end
	return string.format("month %d", m)
end

-- one industry's measure: a number, or false (no output, or a read that
-- failed: counts as a month without trade); fails counts the failures
-- born: { [key] = timeBuilt of the industry's construction } filled on
-- the way (record.pass: an id given again to a new industry)
local function reading(id, tally, born)
	local ok, r = pcall(function()
		local ind = api.engine.getComponent(id, api.type.ComponentType.INDUSTRY)
		if not ind then return false end
		local okC, con = pcall(api.engine.getComponent, ind.construction, api.type.ComponentType.CONSTRUCTION)
		if okC and con and tonumber(con.timeBuilt) then born[tostring(id)] = tonumber(con.timeBuilt) end
		local sl = ind.stockList
		local util = api.engine.util.stock
		local output = util.getCargoOutputPerYear(sl)
		if not tonumber(output) or tonumber(output) <= 0 then
			tally.noOutput = tally.noOutput + 1
			return false
		end
		local v = record.rating(util.getProductionRating(sl), util.getCargoShippedPerYear(sl), output)
		return v == nil and false or v
	end)
	if not ok then
		tally.fails = tally.fails + 1
		tally.err = tally.err or tostring(r)
		return false
	end
	return r
end

-- per worker, only to skip work: the month this worker saw done
local doneMonth = nil

F.gameScript = {
	-- month: the last month read; window: the window it was read with
	-- (record.months needs it); ind: { [tostring(industry)] = flags }
	-- (record.lua); born: { [same key] = its construction's timeBuilt };
	-- last: the month's counts
	stateVersion = 1,
	init = function(_ctx)
		return { ind = {} }
	end,
	update = function(ctx, _dt)
		local now = engine.gameTime()
		local yMs = yearMs()
		if now == nil or yMs == nil then return end
		local month = math.floor(now / (yMs / 12))
		if doneMonth == month then return end
		local s = ctx.state:get()
		-- nothing done here would be written: every update would read all
		-- industries again
		if ctx.state:broken() then return end
		if tonumber(s.month) == month then
			doneMonth = month
			return
		end
		local prevMonth = tonumber(s.month)
		local gap = prevMonth and month - prevMonth or 1
		-- a clock gone back (an older save keeps its own slice, so only an
		-- odd case): one month on
		if gap < 1 then gap = 1 end
		local win = ctx.options.window
		local tally = { fails = 0, noOutput = 0 }
		local ids = engine.entitiesWith(api.type.ComponentType.INDUSTRY)
		local readings = {}
		local born = {}
		for _, id in ipairs(ids) do readings[tostring(id)] = reading(id, tally, born) end
		local before = 0
		for _ in pairs(type(s.ind) == "table" and s.ind or {}) do before = before + 1 end
		local ind, st, kept = record.pass(s.ind, readings, gap, win, ctx.options.threshold, s.born, born)
		local withRecord = 0
		for key in pairs(ind) do
			if record.hasRecord({ ind = ind, window = win }, key) then withRecord = withRecord + 1 end
		end
		s.month, s.window, s.ind, s.born = month, win, ind, kept
		s.last = { industries = #ids, read = st.read, hits = st.hits, kept = st.kept, record = withRecord }
		ctx.state:set(s)
		doneMonth = month
		ctx.log.info(string.format("%s: industries %d, rated %d (no output %d, failed %d), at or above %.2f %d, on record %d (was %d), with %d+ of %d months %d%s",
			monthName(month), #ids, st.read, tally.noOutput, tally.fails, ctx.options.threshold, st.hits, st.kept, before,
			record.DEFAULT_MIN_MONTHS, win, withRecord, gap > 1 and (", " .. (gap - 1) .. " month(s) not read before this") or ""))
		ctx.log.over("industries failed", tally.fails, 0, "first error: " .. tostring(tally.err))
	end,
	-- the record goes: switched on again, it starts from nothing (months
	-- off were not read)
	onDisable = function(ctx)
		ctx.state:set({ ind = {} })
		doneMonth = nil
	end,
}

return F
