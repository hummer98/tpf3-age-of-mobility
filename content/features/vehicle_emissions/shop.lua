-- AoM's noise and pollution values in vanilla's vehicle shop
-- (D-20261130-14): the detail table's noise and pollution rows
-- (vehicle_store_window.tl VehicleStatsTable) read "<rating> <value>", e.g.
-- "Good 34", where vanilla shows the rating only. The ratings and bars
-- follow the score apply.lua writes from the same values; this adds the
-- number they stand for, so two trams of one rating can be told apart.
--
-- The value: what the vehicle emits at top speed and 30% of its power,
-- idle + speed + power x 0.3 (the engine emits idle + speed x (v / vmax) +
-- power x the share of its power in use, mechanics probe G1); for a train
-- the sum of its parts, as the engine adds what each vehicle emits.
-- Read from the model's metadata.emissions as the shop has it
-- (vehicle_store_util.makeSingleVehicle: api.res.modelRep), the values the
-- loadModel modifier wrote, with the setting's scale and bulk dust in.
--
-- How it goes in (nothing of base replaced, every part in a guard):
--   vehicle data  vehicle_store_util.collectVehicleData is wrapped: the
--                 data of a vehicle or a train gets the two sums (KEY).
--   rows          vehicle_store_util.makeVehicleProgressBarRow is wrapped:
--                 a noise or pollution row (told by its icon) made while
--                 the detail table renders gets the number after vanilla's
--                 rating; every other caller's rows stay as they are.
--   detail table  VehicleStatsTable is local to its file. react gives
--                 recipe ids in the order recipes are registered, so it is
--                 found from the file's exported recipes: VehicleStoreTable
--                 (vehicle_store_table.tl, required just before) + 5, with
--                 VehicleStoreWindow - VehicleStoreTable = 27 as the check
--                 that the file is as read (two other mods find it the same
--                 way: skorrax_better_vehicle_stats, deadeye_vehicle_power_
--                 tooltip). Its execution is wrapped to say which vehicle
--                 data is being rendered; a recipe there whose params are
--                 not the table's (no vehicleData and ranges) changes
--                 nothing and is said once in the log. A replacement
--                 another mod put in before is wrapped too.
-- In the comparison of two trains only the shown train's value is given
-- (the table's vehicleData); the bars keep vanilla's comparison.
-- With the feature off nothing goes in: the values are vanilla's, and so
-- is the shop. Pure: base's modules and react's internals come as
-- arguments.
local M = {}

M.PREFIX = "[AgeOfMobility] vehicle_emissions: "
-- a marker on base's patched module: a second prepare in one GUI state
-- does not wrap twice
M.MARK = "__aomShopEmissions"
-- the field of vehicle data carrying { noise =, pollution = }
M.KEY = "__aomEmissions"
-- the share of power in use for the value (D-20261130-14: top speed, 30%
-- of the power)
M.POWER_SHARE = 0.3
M.METRICS = { "noise", "pollution" }
-- the rows' icons (vehicle_store_window.tl VehicleStatsTable)
M.ICONS = {
	["::/gui/line_vehicle_mgmt/icons/symbol_noise.tga"] = "noise",
	["::/gui/line_vehicle_mgmt/icons/symbol_pollution.tga"] = "pollution",
}
-- recipe positions in vanilla's sources (build 40439 and later, read
-- 2026-11-30): VehicleStatsTable is the 5th recipe registered after
-- VehicleStoreTable, VehicleStoreWindow the 27th
M.STATS_AFTER_TABLE = 5
M.WINDOW_AFTER_TABLE = 27

-- one component of emissions (a table or the engine's userdata), nil when
-- it cannot be read or is not a number
local function num(t, k)
	local ok, v = pcall(function() return t[k] end)
	v = ok and tonumber(v) or nil
	if v and v == v then return v end
	return nil
end

-- the value of one vehicle's metric (emissions = metadata.emissions): idle
-- + speed + power x POWER_SHARE; nil when a part of it cannot be read
function M.partValue(emissions, metric)
	if emissions == nil then return nil end
	local ok, e = pcall(function() return emissions[metric] end)
	if not ok or e == nil then return nil end
	local idle, speed, power = num(e, "idle"), num(e, "speed"), num(e, "power")
	if not idle or not speed or not power then return nil end
	return idle + speed + power * M.POWER_SHARE
end

-- { noise =, pollution = } of vehicles (vehicle_store_util's Vehicle list,
-- each with .emissions): the sums over the parts. A metric that one part
-- cannot give is left out (a sum without it would read too low); nil when
-- neither can be told, or for no vehicles.
function M.values(vehicles)
	if type(vehicles) ~= "table" or vehicles[1] == nil then return nil end
	local out, any = {}, false
	for _, m in ipairs(M.METRICS) do
		local sum = 0
		for _, v in ipairs(vehicles) do
			local x = type(v) == "table" and M.partValue(v.emissions, m) or nil
			if not x then
				sum = nil
				break
			end
			sum = sum + x
		end
		if sum then
			out[m] = sum
			any = true
		end
	end
	return any and out or nil
end

-- The row's text: vanilla's rating, a space and the value as a whole
-- number in the player's format (formatInt: lang_util.formatInt, as base's
-- vehicle window writes noise and pollution); the rating alone without a
-- value. A formatter that fails gives the plain digits.
function M.label(rating, value, formatInt)
	value = tonumber(value)
	if not value or value ~= value or value == math.huge or value == -math.huge then return rating end
	local n = math.floor(value + 0.5)
	local s = nil
	if formatInt then
		local ok, r = pcall(formatInt, n)
		if ok and type(r) == "string" then s = r end
	end
	s = s or string.format("%d", n)
	if type(rating) ~= "string" or rating == "" then return s end
	return rating .. " " .. s
end

-- whether a recipe's first param is VehicleStatsTable's
function M.isStatsParam(p)
	return type(p) == "table" and type(p.vehicleData) == "table" and type(p.ranges) == "table"
		and p.ranges.noiseScoreRange ~= nil
end

-- the vehicle data the detail table is rendering now (set while its recipe
-- runs), nil outside it
local current = nil
function M.current() return current end

-- the text of a row for the data rendered now: the label when the row is
-- noise or pollution and the data has the value, else text as it came
function M.rowText(icon, text, formatInt)
	local metric = M.ICONS[icon]
	if not metric or type(current) ~= "table" then return text end
	local v = current[M.KEY]
	v = type(v) == "table" and v[metric] or nil
	if v == nil then return text end
	return M.label(text, v, formatInt)
end

-- deps: { util (vehicle_store_util) }. True when put in now.
function M.wrapData(deps)
	local util = deps.util
	local collect = util.collectVehicleData
	if type(collect) ~= "function" then error("vehicle_store_util.collectVehicleData not found", 0) end
	util.collectVehicleData = function(vehicles, ...)
		local data = collect(vehicles, ...)
		if type(data) == "table" then
			local ok, v = pcall(M.values, vehicles)
			if ok and v then data[M.KEY] = v end
		end
		return data
	end
	return true
end

-- deps: { util, formatInt }. As wrapData.
function M.wrapRows(deps)
	local util, formatInt = deps.util, deps.formatInt
	local row = util.makeVehicleProgressBarRow
	if type(row) ~= "function" then error("vehicle_store_util.makeVehicleProgressBarRow not found", 0) end
	util.makeVehicleProgressBarRow = function(icon, tooltip, percentage, text, ...)
		local ok, t = pcall(M.rowText, icon, text, formatInt)
		return row(icon, tooltip, percentage, ok and t or text, ...)
	end
	return true
end

-- VehicleStatsTable's recipe id (see the head of the file)
function M.statsId(react, storeTable, storeWindow)
	local tableId = react.GetRecipeId(storeTable)
	local windowId = type(storeWindow) == "table" and storeWindow.VehicleStoreWindow and react.GetRecipeId(storeWindow.VehicleStoreWindow) or nil
	if not tableId or not windowId then error("VehicleStoreTable or VehicleStoreWindow not found", 0) end
	if windowId - tableId ~= M.WINDOW_AFTER_TABLE then
		error("recipes not where vanilla's files put them (window - table = " .. tostring(windowId - tableId) .. ")", 0)
	end
	return tableId + M.STATS_AFTER_TABLE
end

-- deps: { react, storeTable, storeWindow, internals (react's _react), say }.
-- As wrapData; raises when the recipe cannot be found.
function M.hookTable(deps)
	local internals = deps.internals
	if type(internals) ~= "table" or type(internals.recipes) ~= "table" then error("react internals not available", 0) end
	local id = M.statsId(deps.react, deps.storeTable, deps.storeWindow)
	local ids = { id }
	-- another mod's replacement makes its own nodes: its execution is
	-- wrapped as well
	local rep = type(internals.recipeReplace) == "table" and internals.recipeReplace[id] or nil
	if rep ~= nil then
		local ok, rid = pcall(deps.react.GetRecipeId, rep)
		if ok and rid and rid ~= id then ids[#ids + 1] = rid end
	end
	local say = deps.say
	for _, rid in ipairs(ids) do
		local exec = internals.recipes[rid]
		if type(exec) ~= "function" then error("recipe " .. tostring(rid) .. " has no execution", 0) end
		local warned = false
		internals.recipes[rid] = function(ctx, cppProps, ...)
			local okP, p = pcall(function() return cppProps.props[1] end)
			p = okP and p or nil
			local prev = current
			if M.isStatsParam(p) then
				current = p.vehicleData
			else
				current = nil
				if not warned and p ~= nil then
					warned = true
					if say then pcall(say, M.PREFIX .. "recipe " .. tostring(rid) .. " is not the shop's detail table, its rows left as vanilla's") end
				end
			end
			local function finish(ok, ...)
				current = prev
				if not ok then error((...), 0) end
				return ...
			end
			return finish(pcall(exec, ctx, cppProps, ...))
		end
	end
	return true
end

M.PARTS = {
	{ name = "vehicle data", install = M.wrapData },
	{ name = "rows", install = M.wrapRows },
	{ name = "detail table", install = M.hookTable },
}

-- Puts every part in, unless deps.enabled is false (the feature off) or
-- it is in already; a part that fails is left out with a line (without
-- the table's hook the rows stay vanilla's: no data is being rendered).
-- say(line): the log. Returns the names put in.
function M.install(deps, say)
	local done = {}
	if type(deps) ~= "table" or deps.enabled == false then return done end
	local util = deps.util
	if type(util) ~= "table" then
		pcall(say, M.PREFIX .. "shop left as vanilla's: vehicle_store_util not loaded")
		return done
	end
	if util[M.MARK] then return done end
	util[M.MARK] = true
	deps.say = deps.say or say
	for _, part in ipairs(M.PARTS) do
		local ok, res = pcall(part.install, deps)
		if not ok then
			pcall(say, M.PREFIX .. "shop's " .. part.name .. " left as vanilla's: " .. tostring(res))
		elseif res then
			done[#done + 1] = part.name
		end
	end
	if #done > 0 then pcall(say, M.PREFIX .. "noise and pollution values in the shop: " .. table.concat(done, ", ")) end
	return done
end

-- Whether the feature is on in the settings raw (api.engine.config
-- .getModParams()[MOD_ID]); nil when that cannot be told. f: the feature
-- (vehicle_emissions.lua), registry: core/registry.lua.
function M.enabledFrom(registry, f, raw)
	local ok, opts = pcall(registry.options, { f }, type(raw) == "table" and raw or {})
	if not ok or type(opts) ~= "table" or type(opts[f.id]) ~= "table" then return nil end
	return opts[f.id].enabled == true
end

return M
