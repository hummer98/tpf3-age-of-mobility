-- The GUI side of shop.lua (shop.res.lua): base's modules are read here,
-- inside the guard, so a base without one leaves the shop as vanilla made
-- it (one line in the log). No recipe of our own is registered: base's
-- functions are wrapped and the detail table's execution.
local shop = require "hummer_age_of_mobility::/features/vehicle_emissions/shop.lua"
local registry = require "hummer_age_of_mobility::/core/registry.lua"

local FEATURE = "vehicle_emissions"

local function say(line)
	local f = log and log.message or print
	f(line)
end

-- the feature's switch as the core reads it (the GUI runs outside the
-- feature's hooks); nil when it cannot be read, and then the shop shows
-- the values (they are what the models carry either way)
local function enabled()
	local okF, f = pcall(require, registry.modulePath(FEATURE))
	if not okF or type(f) ~= "table" then return nil end
	local okP, all = pcall(function() return api.engine.config.getModParams() end)
	local raw = okP and type(all) == "table" and all[registry.MOD_ID] or {}
	return shop.enabledFrom(registry, f, raw)
end

local function prepare(_replacementApi)
	local ok, err = pcall(function()
		local langUtil = ug_require "::/scripts/lang_util.tl"
		local deps = {
			enabled = enabled(),
			react = ug_require "::/gui/main/react.lua",
			util = ug_require "::/gui/line_vehicle_mgmt/vehicle_store_util.tl",
			-- registered just before the window's recipes (see shop.lua)
			storeTable = ug_require "::/gui/line_vehicle_mgmt/vehicle_store_table.tl",
			storeWindow = ug_require "::/gui/line_vehicle_mgmt/vehicle_store_window.tl",
			internals = _react,
			formatInt = langUtil and langUtil.formatInt,
			say = say,
		}
		shop.install(deps, say)
	end)
	if not ok then say(shop.PREFIX .. "shop left as vanilla's: " .. tostring(err)) end
end

function data()
	return { prepare = prepare }
end
