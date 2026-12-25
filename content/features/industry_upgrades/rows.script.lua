-- The GUI side of booster_rows.lua and workers_gauge.lua (rows.res.lua):
-- base's modules are read here, inside the guard, so a base without one
-- leaves the industry window as vanilla made it (one line in the log).
-- The booster rows register no recipe of their own: the row's recipe is
-- base's, wrapped in react's replacement table, and the boost a wrap of
-- base's function. The workers' gauge registers one recipe, its cells'
-- (a plain one: no wrapper of builtin.Row, which would be a second
-- candidate where booster_rows.rowId and Industry Upgrades look for
-- CargoBoosterRow), and its row, made on the spot, is put in for
-- vanilla's at the boosted raw industries only.
local rows = require "hummer_age_of_mobility::/features/industry_upgrades/booster_rows.lua"
local gauge = require "hummer_age_of_mobility::/features/industry_upgrades/workers_gauge.lua"
local view = require "hummer_age_of_mobility::/features/industry_upgrades/view.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"

local function say(line)
	local f = log and log.message or print
	f(line)
end

local function stockListOf(entity)
	return api.engine.getComponent(entity, api.type.ComponentType.STOCK_LIST)
end

-- a base part read on its own: a base without it gives plain widgets
local function part(m, name)
	if type(m) == "table" and m[name] ~= nil then return guard.defer(m[name]) end
	return nil
end

-- the gauge's tooltip in the player's language, vanilla's "Workers"
local function texts(m)
	local k = "workers_gauge_tip"
	return {
		tip = gauge.tooltip(m, text.get("industry_upgrades", k, view.STRINGS[k], text.language()), text.fill),
		workers = view.vanilla("Workers", "Workers"),
	}
end

-- our cells' recipe and the replacement of vanilla's row
local function installGauge(react, builtin, industryReactUtil)
	-- a second prepare in the same GUI state: in already, no second recipe
	-- of the same name
	if type(industryReactUtil) == "table" and industryReactUtil[gauge.MARK] then return false end
	local engineReactUtil = ug_require "::/gui/main/engine_react_util.tl"
	local readDeps = { api = api, productivity = ug_require "::/industries/industry_productivity_util.tl" }
	local b = guard.builder(builtin)
	local body = gauge.render({
		builtin = b,
		parts = {
			IconAndLabelWidget = part(industryReactUtil, "IconAndLabelWidget"),
			IconLabelIndicator = part(ug_require "::/gui/main/gui_react_util.tl", "IconLabelIndicator"),
		},
		useStepState = engineReactUtil.useStepState,
		readDeps = readDeps,
		fmt = gauge.gameFmt,
		texts = texts,
		say = say,
	})
	-- guarded (core/plugin_guard.lua): an error leaves an empty cell, not
	-- a window that cannot open. A plain recipe, not a wrapper of
	-- builtin.Row (workers_gauge.lua M.RECIPE: no entry in recipeMetas)
	local cell = react.RegisterRecipe(gauge.RECIPE, guard.render(gauge.RECIPE, "industry", body, function()
		return b.BoxLayout{ orientation = builtin.type.Orientation.Horizontal, children = {} }
	end))
	return gauge.install({
		react = react,
		builtin = builtin,
		industryReactUtil = industryReactUtil,
		internals = _react,
		cell = cell,
		readDeps = readDeps,
		fmt = gauge.gameFmt,
		say = say,
	}, say)
end

local function prepare(_replacementApi)
	local react, builtin, industryReactUtil
	local ok, err = pcall(function()
		react = ug_require "::/gui/main/react.lua"
		builtin = ug_require "::/gui/main/builtin.lua"
		industryReactUtil = ug_require "::/gui/entity_window/industry_react_util.tl"
		local deps = {
			react = react,
			builtin = builtin,
			industryReactUtil = industryReactUtil,
			-- registers CargoBoosterRow
			industryEow = ug_require "::/gui/entity_window/industry/industry_eow.script.tl",
			industryUtil = ug_require "::/gui/main/industry_util.tl",
			internals = _react,
			stockListOf = stockListOf,
			say = say,
		}
		rows.install(deps, say)
	end)
	if not ok then say(rows.PREFIX .. "upgrades left in vanilla's industry window: " .. tostring(err)) end
	-- on its own: the cargo rows' failure does not keep the gauge out, nor
	-- the other way round
	local okG, errG = pcall(installGauge, react, builtin, industryReactUtil)
	if not okG then say(gauge.PREFIX .. "workers row left as vanilla's: " .. tostring(errG)) end
end

function data()
	return { prepare = prepare }
end
