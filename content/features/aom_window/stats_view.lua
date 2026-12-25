-- The statistics tab (D-20261215-11) as plain data for the screen: the
-- card and the tables of stats.build (stats_live.snapshot) in words and amounts,
-- in the player's language. Pure (no api, no react): view.lua puts it in
-- the window's snapshot, stats_ui.lua lays it out, and what the screen
-- got goes to stats_live.setShown (M.shown) for the readout.
--
-- Only values and names (D-20261126-22): the mechanics are explained on the
-- economy tab, not here. The texts are aom-text's draft,
-- in tabs.UI as stats_*.
local stats = require "hummer_age_of_mobility::/features/aom_window/stats.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"

local M = {}

-- the tab's key (a test view opens it with { tab = "stats" })
M.TAB = "stats"
-- the filter's option for every carrier (stats.ALL)
M.ALL = stats.ALL
-- a carrier's name (table 1's rows, the filter); table 1's rows without a
-- carrier (stats.GENERAL, stats.INTEREST, stats.SUBSIDY)
M.MODE_KEY = { ROAD = "stats_mode_road", RAIL = "stats_mode_rail", WATER = "stats_mode_water", AIR = "stats_mode_air" }
M.ROW_KEY = { [stats.GENERAL] = "stats_mode_other", [stats.INTEREST] = "stats_cost_interest", [stats.SUBSIDY] = "stats_col_subsidy" }
-- a line's carrier in the tooltip of table 3's icon: a line is a road's or
-- a tram's, which table 1 cannot tell apart
M.LINE_KEY = { ROAD = "stats_line_road", TRAM = "stats_line_tram", RAIL = "stats_mode_rail", WATER = "stats_mode_water", AIR = "stats_mode_air" }
-- table 3's icon of a line's carrier: base's vehicle icons as its layer
-- filter pairs them (gui/layers/layer_hud_filter.tl)
M.MODE_ICON = {
	ROAD = "::/gui/layers/icons/filter/vehicle_bus.tga", TRAM = "::/gui/layers/icons/filter/vehicle_tram.tga",
	RAIL = "::/gui/layers/icons/filter/vehicle_train.tga", WATER = "::/gui/layers/icons/filter/vehicle_ship.tga",
	AIR = "::/gui/layers/icons/filter/vehicle_airplane.tga",
}
-- the languages that share a set of table 3's column widths (M.lineSize)
M.SIZE_SHARED = { zh_CN = "zh", zh_TW = "zh" }
-- The languages whose line of the 12 months before breaks before its
-- amount: it can pass the card's width there, and the game wraps between
-- a sign and a "$" ("Vorige 12 maanden: −" over "$95,8 mln" read as a
-- profit, 2026-12-25). Elsewhere it fits, or a figure follows the sign and
-- keeps it. Here, not in the texts: a translation has as many lines as the
-- English (tools/locale.lua)
M.PREV_BREAK = { en = true, it = true, nl = true, pt_BR = true }
-- table 2's rows by stats.COST_ROWS key
M.COST_KEY = {
	running = "stats_cost_running", crew = "stats_cost_crew", aging = "stats_cost_aging", vmaint = "stats_cost_vmaint",
	infra = "stats_cost_infra", stations = "stats_cost_stations", upgrades = "stats_cost_upgrades", interest = "stats_cost_interest",
}
-- Table 1's columns after the mode's name, in order: each a field of
-- stats.table1's rows and how it is written. The subsidies (the SUBSIDY
-- rows, in the balance; decided 2026-12-16) only when a row
-- has one (stats.table1 hasSubsidy): with it table 1 takes a wider column
-- of the page and table 2 a narrower (window.css.lua ST.SPLIT). Only the balance is coloured by its sign.
M.T1_COLUMNS = {
	{ field = "income", head = "stats_col_income" },
	{ field = "cost", head = "stats_col_expenses" },
	{ field = "subsidy", head = "stats_col_subsidy", ifAny = true },
	{ field = "balance", head = "stats_col_balance", signed = true },
}

local pctText

local function fill(s, ...)
	local args = { ... }
	return (tostring(s):gsub("{(%d)}", function(i) return tostring(args[tonumber(i)] or "") end))
end

local function num(v)
	v = tonumber(v)
	if v == nil or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

-- the colour class of a signed amount (base's Positive / Negative,
-- window.css.lua aom-stat-pos / -neg): 0 counts as positive, as the mock
function M.signClass(v)
	v = num(v)
	if v == nil then return nil end
	return v < 0 and "neg" or "pos"
end

-- a bar's length 0..1 from a fraction (a negative one by its size)
local function barOf(v)
	v = num(v)
	if v == nil then return nil end
	return math.max(0, math.min(1, math.abs(v)))
end

-- The period's tag after a title: "（直近 N か月）" for N months (12 once
-- a year is there), English's one month its own key (no plural); nil for
-- none (the values are "-" then). The card's balance always carries it,
-- table 3's titles only for N < 12 (aom-design's review)
function M.periodTag(n, ui)
	n = num(n) or 0
	if n <= 0 then return nil end
	n = math.min(math.floor(n), stats.MONTHS)
	if n == 1 then return ui("stats_period_one") end
	return fill(ui("stats_period"), n)
end

-- a share in whole percent, a negative one (a cost given back) with the
-- tab's minus sign as its amounts (stats.money), in lang
pctText = function(v, lang)
	v = num(v) or 0
	return (v < 0 and "\226\136\146" or "") .. number.percent(math.abs(v), lang)
end

local function titled(title, tag, ui)
	if not tag then return title end
	return fill(ui("stats_titled"), title, tag)
end

-- The crew row's tooltip (table 2) from its parts (stats.crewParts):
-- buses and trucks, trams and the others, each "a year each x count", in
-- that order, the part without vehicles left out (D-20261216-09,
-- D-20261216-17: their amounts differ). One part only (no two factors
-- mixed in the filter): the one amount's words, as before. nil without an
-- amount (price_index off).
local CREW_TIP = { road = "stats_crew_tip_road", tram = "stats_crew_tip_tram", other = "stats_crew_tip_other" }
function M.crewTip(r, money, ui)
	local function count(v) return math.floor(v + 0.5) end
	local got = {}
	for _, p in ipairs(type(r.parts) == "table" and r.parts or {}) do
		if type(p) == "table" and CREW_TIP[p.group] and num(p.vehicles) and num(p.perVehicleYear) then got[p.group] = p end
	end
	local shown = {}
	for _, k in ipairs(stats.CREW_GROUPS) do
		if got[k] then shown[#shown + 1] = { key = CREW_TIP[k], p = got[k] } end
	end
	if #shown == 1 then
		return fill(ui("stats_crew_tip"), money(shown[1].p.perVehicleYear), count(shown[1].p.vehicles))
	end
	if #shown > 1 then
		local s = {}
		for i, x in ipairs(shown) do s[i] = fill(ui(x.key), money(x.p.perVehicleYear), count(x.p.vehicles)) end
		return fill(ui("stats_crew_tip_now"), table.concat(s, ui("stats_crew_tip_sep")))
	end
	if num(r.perVehicleYear) and num(r.vehicles) then
		return fill(ui("stats_crew_tip"), money(r.perVehicleYear), count(r.vehicles))
	end
	return nil
end

-- the class suffix of table 3's column widths for a language
-- (window.css.lua ST.T3_LANG: a set each, as the headers and the units
-- differ widely)
function M.lineSize(lang)
	local size = M.SIZE_SHARED[lang] or l10n.KNOWN[lang] and lang or "en"
	return (size:lower():gsub("_", "-"))
end

-- The tab's model. snap: stats_live.snapshot (stats.build's shape; nil
-- before the first read: every value "-", table 3 calculating); lang: one
-- of l10n.LANGS (stats.money); ui(key): the text of tabs.UI[key] in the
-- player's language. Returns
--   { n, period (the tag or nil), dash, openTip,
--     card = { [option] = { { key ("balance", "income", "cost", "aom"),
--       title, badge (the AoM tag before the title), value, cls, sub, extra
--       (the grey lines under the value, nil: none) } x 4 } },
--     t1 = { title, header, subsidy (its column shown), legend = { income,
--       cost } (words), rows = { { carrier, name, cells = { text }, cls = {
--       [i] = "pos" | "neg" }, incomeBar, costBar (0..1, nil: none) } }, total = { the
--       same without bars } },
--     options = { { key, label } } (M.ALL first, then the carriers with a value),
--     t2 = { [option] = { title, message (instead of rows), rows = { { key,
--       name, note, aom, amount, share, bar, tip } } } },
--     t3 = { [option] = { status ("pending", "none", "empty", "failed",
--       "ready"), header, class (its columns' widths), lists = { { which = "losing" | "top", title,
--       message (instead of rows), rows = { { id, name, icon, mode,
--       vehicles, income, cost, balance, balanceCls, small = { income,
--       cost, balance } (true: that amount a font step smaller, or it
--       passes its column: stats.lineMoney) } } } x 2 } } } }
function M.model(snap, lang, ui)
	snap = type(snap) == "table" and snap or nil
	local function money(v, plus) return stats.money(v, lang, plus) end
	local dash = ui("dash")
	local n = snap and type(snap.period) == "table" and num(snap.period.n) or 0
	local tag = M.periodTag(n, ui)
	-- table 3's titles: the tag only while the period is short of a year
	local t3tag = n < stats.MONTHS and tag or nil
	local out = { n = n, period = tag, dash = dash, openTip = ui("stats_open_line"), card = {}, t2 = {}, t3 = {} }
	local function modeName(c)
		local key = M.MODE_KEY[c] or M.ROW_KEY[c]
		return key and ui(key) or tostring(c or dash)
	end
	local function whole(v) return number.whole(math.floor(v + 0.5), lang) end

	-- table 1
	local t1src = snap and type(snap.t1) == "table" and snap.t1 or nil
	-- the columns shown: the subsidies only when a row has one
	local subsidy = t1src ~= nil and t1src.hasSubsidy == true and n > 0
	local columns = {}
	for _, c in ipairs(M.T1_COLUMNS) do
		if not c.ifAny or subsidy then columns[#columns + 1] = c end
	end
	local header = { "" }
	for _, c in ipairs(columns) do header[#header + 1] = ui(c.head) end
	local t1 = { title = ui("stats_t1"), header = header, legend = { income = ui("stats_col_income"), cost = ui("stats_col_expenses") },
		rows = {}, subsidy = subsidy }
	local function t1row(src, name)
		local row = { name = name, cells = {}, cls = {} }
		local none = not src or src.none == true or n <= 0
		for i, c in ipairs(columns) do
			local v = (not none) and num(src[c.field]) or nil
			row.cells[i] = v and money(v, c.signed) or dash
			if v and c.signed then row.cls[i] = M.signClass(v) end
		end
		return row
	end
	for _, r in ipairs(n > 0 and t1src and type(t1src.rows) == "table" and t1src.rows or {}) do
		if type(r) == "table" and r.carrier ~= nil then
			local row = t1row(r, modeName(r.carrier))
			row.carrier, row.incomeBar, row.costBar = r.carrier, barOf(r.incomeBar), barOf(r.costBar)
			t1.rows[#t1.rows + 1] = row
		end
	end
	t1.total = t1row(t1src and type(t1src.total) == "table" and t1src.total or nil, ui("stats_total"))
	out.t1 = t1

	-- the filter: every carrier, then those with a value (stats.build)
	out.options = { { key = M.ALL, label = ui("stats_all") } }
	for _, o in ipairs(snap and type(snap.options) == "table" and snap.options or {}) do
		if o ~= M.ALL then out.options[#out.options + 1] = { key = o, label = modeName(o) } end
	end

	-- the card on top
	local prevText = ui("stats_prev")
	if M.PREV_BREAK[lang] then prevText = prevText:gsub(" +{1}", "\n{1}") end
	local function card(src)
		if type(src) ~= "table" or src.none == true or n <= 0 then src = {} end
		local prev = type(src.prev) == "table" and src.prev or {}
		local function item(key, title, plus)
			local v, p = num(src[key]), num(prev[key])
			return { key = key, title = title, value = v and money(v, plus) or dash, sub = p and fill(prevText, money(p, plus)) or nil }
		end
		local balance = item("balance", titled(ui("stats_col_balance"), tag, ui), true)
		balance.cls = M.signClass(src.balance)
		local income = item("income", ui("stats_col_income"))
		-- the balance = income - expenses + subsidies: said where there are any
		if (num(src.subsidy) or 0) ~= 0 then income.extra = fill(ui("stats_subsidy_extra"), money(src.subsidy)) end
		local aom = item("aom", ui("stats_aom_costs"))
		aom.badge = true
		aom.sub = num(src.aomPct) and fill(ui("stats_aom_share"), whole(src.aomPct)) or nil
		return { balance, income, item("cost", ui("stats_col_expenses")), aom }
	end

	-- the card, tables 2 and 3 for each option
	local t3header = { ui("stats_col_line"), "", ui("stats_col_vehicles"), ui("stats_col_income"),
		ui("stats_col_expenses"), ui("stats_col_balance"), "" }
	for _, o in ipairs(out.options) do
		local key = o.key
		out.card[key] = card(snap and type(snap.card) == "table" and snap.card[key] or nil)

		local src = snap and type(snap.t2) == "table" and snap.t2[key] or nil
		local t2 = { title = ui("stats_t2"), rows = {} }
		if src and src.none ~= true and n > 0 then
			for _, r in ipairs(type(src.rows) == "table" and src.rows or {}) do
				if type(r) ~= "table" then r = {} end
				local row = { key = r.key, name = M.COST_KEY[r.key] and ui(M.COST_KEY[r.key]) or tostring(r.key), aom = r.aom == true,
					amount = money(r.amount), share = pctText(r.pct, lang), bar = barOf(r.bar) or 0 }
				if r.key == "crew" then
					row.tip = M.crewTip(r, money, ui)
					if num(r.vehicles) then row.note = fill(ui("stats_vehicle_count"), whole(r.vehicles)) end
				elseif r.key == "aging" and num(r.pastLife) then
					row.note = fill(ui("stats_past_life_count"), whole(r.pastLife))
				end
				t2.rows[#t2.rows + 1] = row
			end
		end
		if #t2.rows == 0 then t2.message = dash end
		out.t2[key] = t2

		local s3 = snap and type(snap.t3) == "table" and snap.t3[key] or nil
		local t3 = { header = t3header, class = M.lineSize(lang), lists = {} }
		local function list(which, rows, title, message)
			local l = { which = which, title = titled(title, t3tag, ui), rows = {} }
			for _, r in ipairs(rows) do
				if type(r) ~= "table" then r = {} end
				local small = {}
				local function amount(key, plus)
					local s
					s, small[key] = stats.lineMoney(r[key], lang, plus)
					return s
				end
				l.rows[#l.rows + 1] = { id = r.id, name = tostring(r.name or dash), icon = M.MODE_ICON[r.carrier],
					mode = M.LINE_KEY[r.carrier] and ui(M.LINE_KEY[r.carrier]) or nil, vehicles = whole(num(r.vehicles) or 0),
					income = amount("income"), cost = amount("cost"), balance = amount("balance", true), balanceCls = M.signClass(r.balance), small = small }
			end
			if #l.rows == 0 then l.message = message end
			t3.lists[#t3.lists + 1] = l
		end
		-- without figures: both lists with their plain titles and one message
		local function plain(status, message)
			t3.status = status
			list("losing", {}, ui("stats_losing_plain"), message)
			list("top", {}, ui("stats_top_plain"), message)
		end
		if n <= 0 and snap then
			-- no whole month yet: nothing to rank (the values are "-")
			plain("none", dash)
		elseif not s3 or s3.status == "pending" then
			plain("pending", ui("stats_pending"))
		elseif s3.status == "failed" then
			-- every line's balance unreadable: no figures to rank
			plain("failed", dash)
		elseif s3.status ~= "ready" then
			-- no line with a vehicle (in the filter)
			plain("empty", ui("stats_no_lines"))
		else
			t3.status = "ready"
			local losing, top = s3.losing or {}, s3.top or {}
			list("losing", losing, #losing > 0
				and fill(ui("stats_losing"), whole(num(s3.losingCount) or #losing), whole(num(s3.count) or 0), money(s3.losingTotal))
				or ui("stats_losing_plain"), ui("stats_losing_none"))
			list("top", top, #top > 0 and fill(ui("stats_t3_top"), #top) or ui("stats_top_plain"), ui("stats_profit_none"))
		end
		out.t3[key] = t3
	end
	return out
end

-- the option shown for filter: filter when the model has it, else M.ALL
-- (a carrier whose values went away, or nothing chosen)
function M.filterOf(model, filter)
	for _, o in ipairs(type(model) == "table" and model.options or {}) do
		if o.key == filter then return filter end
	end
	return M.ALL
end

-- What the screen draws of model with filter chosen (stats_live.setShown):
-- table 1, and the card and tables 2 and 3 of that option
function M.shown(model, filter)
	if type(model) ~= "table" then return nil end
	local f = M.filterOf(model, filter)
	return { filter = f, n = model.n, period = model.period, card = model.card[f], t1 = model.t1, t2 = model.t2[f], t3 = model.t3[f],
		options = model.options }
end

return M
