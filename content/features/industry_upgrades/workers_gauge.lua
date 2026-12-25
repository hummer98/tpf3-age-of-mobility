-- The workers' row of vanilla's "Boosters" card as one AoM gauge, at a
-- raw industry with the boost through workers and food (D-20261214-05,
-- the display's decision: 「1. A 2. A」; the mock of 2026-12-14). Vanilla's
-- row (industry_react_util.WorkplacesBoosterRow) measures the arrivals
-- against half the person capacity, which there is the boost's full
-- number, not vanilla's bonus: since the boost counts by the head (the
-- bonus from 10, the boost by the workers over 10, raw_boost.lua) it
-- showed "18/20", grey, while bonus and boost both worked. The gauge
-- shows the three numbers at once: the arrivals of the capacity
-- ("15/40"), a bar 0..capacity with a mark at 10 and one at the level's
-- full number, green from 10 arrivals, and right the productivity AoM's
-- workers script set, - 1 (read, not computed again: what the window shows
-- is what was sent, D4). Every other industry, the PERKS window's row
-- and an industry that cannot be read keep vanilla's row.
-- Put in as booster_rows.lua hides the cargo rows: the row's recipe
-- replaced in react's recipeReplace (react looks it up on every call),
-- another mod's replacement kept as the one called for every other row,
-- a second load not wrapping twice, and a base not as expected leaving
-- vanilla's row with one log line.
-- The arrivals: the workers script's lastVisitors, read as vanilla's row
-- and world.workers read them (industry_productivity_util.getVisitors):
-- the number raw_boost.productivity was given (workers_script.lua
-- update: #newLastVisitors, the same list it stores).
-- Pure but for M.readout (the remote tool's read-only eval,
-- D-20261130-15): the engine's calls come through deps.
local rawBoost = require "hummer_age_of_mobility::/features/industry_upgrades/raw_boost.lua"
local workersScript = require "hummer_age_of_mobility::/features/industry_upgrades/workers_script.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"

local M = {}

M.PREFIX = "[AgeOfMobility] industry_upgrades: "
-- the marker on base's industry_react_util: a second load of the GUI
-- script does not wrap twice
M.MARK = "__aomRawWorkersGauge"
-- our cell's recipe: a plain recipe (RegisterRecipe), not a wrapper of
-- builtin.Row. A wrapper adds an entry to react's recipeMetas with Row as
-- its inner recipe (react.lua 259-260), and booster_rows.rowId and
-- Industry Upgrades (patch.script.lua cargoBoosterRowId) both find
-- CargoBoosterRow as the one such entry besides WorkplacesBoosterRow:
-- a second one fails them ("2 candidates"). The row itself is made on the
-- spot by the replacement, as vanilla's wrapper makes it. No "_": base's
-- stylesheet parser cuts a name there (tests/core/css_selector_test.lua)
M.RECIPE = "AoMRawWorkersCell"
-- the cells, in vanilla's order
M.PARTS = { "count", "bar", "factor", "tick" }
-- the classes of workers_gauge.css.lua
M.GAUGE_CLASS = "aom-raw-workers-gauge"
M.BAR_CLASS = "aom-raw-workers-bar"
-- vanilla's row's parts (industry_react_util.tl 617-763)
M.ICONS = {
	person = "::/gui/entity_window/icons/symbol_person.tga",
	industry = "::/gui/entity_window/icons/building_industry.tga",
	tick = "::/gui/entity_window/icons/circle_check.tga",
}

-- n / capacity, kept in 0..1 (ProgressBar asks it: builtin.d.tl)
local function share(n, capacity)
	return math.max(0, math.min(1, n / capacity))
end

-- "+150%": vanilla's row writes "+" .. toStringPercentPrecision(x, 0); pct
-- the rounded percent. fmt(pct): the game's number (nil: plain digits)
local function percentLabel(pct, fmt)
	local s
	if fmt then
		local ok, v = pcall(fmt, pct)
		if ok and type(v) == "string" and v ~= "" then s = v end
	end
	s = s or number.percent(pct, text.language())
	return pct >= 0 and ("+" .. s) or s
end

-- What the row shows, from the four numbers it reads: arrived (the
-- workers script's arrivals), capacity (PERSON_CAPACITY), step (the
-- boost's level) and productivity (the stock list's modifier). fmt: as
-- percentLabel. nil when one cannot be read (vanilla's row then).
-- { arrived, capacity, step, free (10), full (the level's N), count
-- ("15/40"), value (0..1), thresholds ({ 10, N } of the capacity),
-- boosted (arrived >= 10: green, the tick), productivity, percent
-- (rounded (productivity - 1) x 100), label ("+150%") }
function M.model(arrived, capacity, step, productivity, fmt)
	local n, cap, p = tonumber(arrived), tonumber(capacity), tonumber(productivity)
	local full = rawBoost.fullWorkers(step)
	if not n or not cap or cap ~= cap or cap <= 0 or not p or p ~= p or not full then return nil end
	n = math.max(0, math.floor(n))
	local free = rawBoost.FOOD_FREE_WORKERS
	local pct = math.floor((p - 1) * 100 + 0.5)
	return {
		arrived = n, capacity = cap, step = step, free = free, full = full,
		count = tostring(n) .. "/" .. tostring(cap),
		value = share(n, cap),
		thresholds = { share(free, cap), share(full, cap) },
		boosted = n >= free,
		productivity = p,
		percent = pct,
		label = percentLabel(pct, fmt),
	}
end

-- the tooltip's lines ({1}/{2} the count, {3} vanilla's bonus, {4} the
-- boost in full); text: the key's text, fill: core/text.lua fill
function M.tooltip(m, text, fill)
	if type(m) ~= "table" or type(text) ~= "string" then return nil end
	return fill(text, m.arrived, m.capacity, m.free, m.full)
end

-- The row's model of an industry, read: nil (and why) for every industry
-- not a raw one with U6's boost (workers_script.rawBoostOf, the same
-- read the workers script decides by) or with a number missing. d: { api,
-- productivity (industry_productivity_util) }; fmt: as M.model. Raises
-- when the engine does: callers guard.
function M.read(d, entity, fmt)
	local rb = workersScript.rawBoostOf(d, entity, nil)
	if not rb then return nil, "not a raw industry with the boost" end
	local api = d.api
	local pc = api.engine.getComponent(entity, api.type.ComponentType.PERSON_CAPACITY)
	local sl = api.engine.getComponent(entity, api.type.ComponentType.STOCK_LIST)
	local visitors = d.productivity.getVisitors(entity)
	local cap = pc and tonumber(pc.capacity) or nil
	local p = sl and sl.modifiers and tonumber(sl.modifiers.productivity) or nil
	local m = M.model(type(visitors) == "table" and #visitors or nil, cap, rb.step, p, fmt)
	if not m then return nil, "unreadable: capacity " .. tostring(cap) .. ", productivity " .. tostring(p) end
	return m
end

-- a failing read is said once per GUI state (a cache, not game state)
local readFailed = false
function M.reset() readFailed = false end

-- M.read made safe: nil for a failure, said once (the replacement then
-- gives vanilla's row; a row already drawn keeps its last model)
function M.safeRead(d, entity, fmt, say)
	local ok, m = pcall(M.read, d, entity, fmt)
	if ok then return m end
	if not readFailed and say then
		readFailed = true
		pcall(say, M.PREFIX .. "workers row: industry unreadable (vanilla's row, or the last values where the gauge is drawn): " .. tostring(m))
	end
	return nil
end

-- One cell's content of a model: part one of M.PARTS. Under a Component
-- of class "boosted" from 10 arrivals (vanilla puts the class on the
-- cell; ours is inside the cell, read from the cell's own state, so it is
-- not left behind until the card renders again), so base's booster-widget
-- rules colour the %, its icon and the tick (entity_window.css.lua: an
-- ancestor's class); the person and the count stay white as vanilla's.
-- The bar is our own ProgressBar (vanilla's ProgressDisplay takes no
-- thresholds), coloured by workers_gauge.css.lua. b: builtin; parts:
-- base's IconAndLabelWidget and IconLabelIndicator (nil: plain widgets);
-- texts: { tip, workers (vanilla's "Workers") }. m nil: an empty layout.
-- The root a layout: a recipe's root must be one (react_transform's
-- "Recipe child must be a layout").
function M.cell(b, parts, m, part, texts)
	local H = b.type.Orientation.Horizontal
	if type(m) ~= "table" then return b.BoxLayout{ orientation = H, children = {} } end
	parts, texts = parts or {}, texts or {}
	local child
	if part == "count" then
		if parts.IconAndLabelWidget then
			child = parts.IconAndLabelWidget{
				icon = M.ICONS.person, iconTooltip = texts.workers,
				count = m.count, countTooltip = texts.tip,
			}
		else
			child = b.BoxLayout{ orientation = H, children = {
				b.ImageView{ meta = { tooltip = texts.workers }, path = M.ICONS.person },
				b.TextView{ meta = { class = "font-scale-body", tooltip = texts.tip }, text = m.count },
			} }
		end
	elseif part == "bar" then
		-- vanilla's boxes around its bar (WorkplacesBoosterProgressBar >
		-- entity_window_util.ProgressDisplay, entity_window_util.tl 1811-):
		-- a vertical BoxLayout, then the ProgressDisplay recipe's component
		-- (base's rule "!booster-widget R::ProgressDisplay": size -1, 8 right
		-- of the bar, entity_window.css.lua 541-544), its BoxLayout and a
		-- FloatingLayout holding the bar. Ours a classed Component in the
		-- ProgressDisplay's place: a class on a bare BoxLayout takes no
		-- padding (tf3_gui_modding_notes.md), and the bar straight in a
		-- BoxLayout ran up to 12 px further right than vanilla's (e2e
		-- 2026-12-15)
		child = b.BoxLayout{ orientation = b.type.Orientation.Vertical, children = {
			b.Component{
				meta = { class = M.GAUGE_CLASS },
				layout = b.BoxLayout{ orientation = b.type.Orientation.Horizontal, children = {
					b.FloatingLayout{ children = {
						b.FloatingLayoutChild{
							v = -1, h = -1,
							item = b.ProgressBar{
								meta = { class = M.BAR_CLASS .. ", font-scale-annotation", tooltip = texts.tip },
								value = m.value,
								thresholds = { m.thresholds[1], m.thresholds[2] },
							},
						},
					} },
				} },
			},
		} }
	elseif part == "factor" then
		if parts.IconLabelIndicator then
			child = parts.IconLabelIndicator{ meta = { class = "boost-factor-indicator" }, iconPath = M.ICONS.industry, label = m.label }
		else
			child = b.BoxLayout{ meta = { class = "boost-factor-indicator" }, orientation = H, children = {
				b.ImageView{ path = M.ICONS.industry },
				b.TextView{ text = m.label },
			} }
		end
	elseif part == "tick" then
		child = b.ImageView{ meta = { class = "boost-tick-icon" }, path = M.ICONS.tick }
	else
		return b.BoxLayout{ orientation = H, children = {} }
	end
	return b.BoxLayout{ orientation = H, children = {
		b.Component{
			meta = { class = m.boosted and "boosted" or "" },
			layout = b.BoxLayout{ orientation = H, children = { child } },
		},
	} }
end

-- The row, made where vanilla's wrapper makes its own (the replacement,
-- in the booster card's render): vanilla's four cells, each holding our
-- cell recipe (cell: a function of { entity, part }) for its part.
function M.row(b, cell, entity)
	local cells = {}
	for i, part in ipairs(M.PARTS) do
		cells[i] = b.Component{
			layout = b.BoxLayout{ orientation = b.type.Orientation.Horizontal, children = { cell({ entity = entity, part = part }) } },
		}
	end
	return b.Row{ cells = cells }
end

-- Our cell's recipe body. deps: { builtin, parts, useStepState (base's
-- engine_react_util.useStepState), readDeps, fmt, texts(m) -> { tip,
-- workers }, say }. Each cell reads on every step as vanilla's row parts
-- read theirs (useStepState); a read that fails keeps the last model, so
-- the cell does not drop out under a failing step.
function M.render(deps)
	return function(params)
		local entity = type(params) == "table" and (params.entity or params.entityId) or nil
		local part = type(params) == "table" and params.part or nil
		local st = deps.useStepState(function(old)
			return M.safeRead(deps.readDeps, entity, deps.fmt, deps.say) or old
		end)
		local m = st:old()
		return M.cell(deps.builtin, deps.parts, m, part, m and deps.texts and deps.texts(m) or nil)
	end
end

-- deps: { react, builtin, industryReactUtil, internals (react's _react),
-- cell (our cell recipe: a function of { entity, part }), readDeps, fmt,
-- say }. True when put in now, false when it was already; raises when
-- base is not as expected (nothing put in then).
function M.replaceRow(deps)
	local util = deps.industryReactUtil
	if type(util) ~= "table" or util.WorkplacesBoosterRow == nil then error("WorkplacesBoosterRow not found", 0) end
	if util[M.MARK] then return false end
	local internals = deps.internals
	if type(internals) ~= "table" or type(internals.recipeReplace) ~= "table" or type(internals.originalRecipeFn) ~= "table" then
		error("react internals not available", 0)
	end
	local id = deps.react and deps.react.GetRecipeId and deps.react.GetRecipeId(util.WorkplacesBoosterRow)
	if not id then error("WorkplacesBoosterRow has no recipe id", 0) end
	-- another mod's replacement stays the one every other row gets
	local prev = internals.recipeReplace[id] or internals.originalRecipeFn[id]
	if type(prev) ~= "function" then error("WorkplacesBoosterRow has no recipe function", 0) end
	local cell, b = deps.cell, deps.builtin
	if type(cell) ~= "function" then error("no gauge cell recipe", 0) end
	-- every part the row is made of on the spot (outside any guard, in the
	-- booster card's render): a base without one keeps vanilla's row
	if type(b) ~= "table" or b.Row == nil or b.Component == nil or b.BoxLayout == nil then error("builtin.Row, Component or BoxLayout not found", 0) end
	if type(b.type) ~= "table" or type(b.type.Orientation) ~= "table" or b.type.Orientation.Horizontal == nil then error("builtin.type.Orientation not found", 0) end
	local readDeps, fmt, say = deps.readDeps, deps.fmt, deps.say
	util[M.MARK] = true
	internals.recipeReplace[id] = function(params, ...)
		-- (the PERKS window's row names the subconstruction of a building
		-- with a construction behind it, perk.tl 69-82: no boost of ours in
		-- its params, step 0, vanilla's)
		if type(params) == "table" and params.entity ~= nil and M.safeRead(readDeps, params.entity, fmt, say) then
			return M.row(b, cell, params.entity)
		end
		return prev(params, ...)
	end
	return true
end

-- Puts the row in; a failure is one line (vanilla's row stays). Returns
-- whether it went in now.
function M.install(deps, say)
	local ok, res = pcall(M.replaceRow, deps)
	if not ok then
		pcall(say, M.PREFIX .. "workers row left as vanilla's: " .. tostring(res))
		return false
	end
	if res then pcall(say, M.PREFIX .. "workers row of the boosted raw industries replaced by the gauge") end
	return res == true
end

-- For the remote tool's read-only eval (D-20261130-15; GUI state):
--   eval 'return require("hummer_age_of_mobility::/features/industry_upgrades/workers_gauge.lua").readout(<industry>)'
-- { model (what the row shows now, read; nil: vanilla's row), why (when
-- nil) }. Reads only. In the e2e of 2026-12-15, 9 reads from the eval
-- after the row was drawn never returned the model drawn (shown), and
-- loading base's react util from it logged 3 ERRORs ("Missing builtin
-- recipeId ... WithComponentParams") on every call; why is not settled.
-- So readout returns only what it reads itself (model, why), and does not
-- load the react util: whether the row went in is the install's log line.
-- The arrivals' util (industries/, no GUI) loads without the ERRORs.
function M.readout(entity)
	local out = {}
	local ok, m, why = pcall(function()
		return M.read({ api = api, productivity = ug_require("::/industries/industry_productivity_util.tl") }, entity, M.gameFmt)
	end)
	if ok then out.model, out.why = m, why else out.why = tostring(m) end
	return out
end

-- the game's percent, as vanilla's row writes it
function M.gameFmt(pct)
	return api.util.toStringPercentPrecision(pct / 100, 0)
end

return M
