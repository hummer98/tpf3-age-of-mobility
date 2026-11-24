-- The GUI side of booster_rows.lua (rows.res.lua): base's modules are read
-- here, inside the guard, so a base without one leaves the industry window
-- as vanilla made it (one line in the log). No recipe of our own is
-- registered: the row's recipe is base's, wrapped in react's replacement
-- table, and the boost a wrap of base's function.
local rows = require "hummer_age_of_mobility::/features/industry_upgrades/booster_rows.lua"

local function say(line)
	local f = log and log.message or print
	f(line)
end

local function stockListOf(entity)
	return api.engine.getComponent(entity, api.type.ComponentType.STOCK_LIST)
end

local function prepare(_replacementApi)
	local ok, err = pcall(function()
		local deps = {
			react = ug_require "::/gui/main/react.lua",
			builtin = ug_require "::/gui/main/builtin.lua",
			industryReactUtil = ug_require "::/gui/entity_window/industry_react_util.tl",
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
end

function data()
	return { prepare = prepare }
end
