-- The names of the vehicles whose sale ends, for the era popup's rows
-- (view.lua vehicleRows / vehicleLines) in the languages beyond ja and en.
-- era_vehicle_models.lua carries each name in ja and en; another language's
-- comes from its translation file under a run-time key made from the
-- English name, so the generated file needs no key of its own. Pure Lua.
local text = require "hummer_age_of_mobility::/core/text.lua"

local M = {}

-- aom_window's run-time texts
M.ID = "aom_window"
M.META = "hummer_age_of_mobility::/features/aom_window/era_vehicle_models.lua"

-- the key of a name: "vehicle_" and its letters and digits, the rest as
-- single "_" (registry.NAME_PATTERN: no "__", none at the end)
function M.key(en)
	local s = tostring(en):lower():gsub("[^a-z0-9]+", "_"):gsub("^_", ""):gsub("_$", "")
	return "vehicle_" .. s
end

-- the name of a sale end's entry ({ ja, en }) in lang
function M.pick(e, lang)
	return text.runtime(M.ID, M.key(e.en), e, lang)
end

-- every name as { key = { ja, en } } for the feature's F.runtimeStrings;
-- meta: era_vehicle_models.lua's table (tests), else the file ({} when it
-- cannot be read: the window then has no such rows either). Two vehicles
-- of one English name share their key; of their Japanese names the one that
-- is not the English is kept (era_vehicles.lua falls back to the English
-- for the second).
function M.runtimeStrings(meta)
	if meta == nil then
		local ok, t = pcall(require, M.META)
		meta = ok and t or nil
	end
	local out = {}
	for _, m in pairs(type(meta) == "table" and meta or {}) do
		for _, e in ipairs(type(m) == "table" and type(m.ends) == "table" and m.ends or {}) do
			if type(e) == "table" and type(e.ja) == "string" and type(e.en) == "string" then
				local k = M.key(e.en)
				local had = out[k]
				if not had or had.ja == had.en or (e.ja ~= e.en and e.ja < had.ja) then out[k] = { ja = e.ja, en = e.en } end
			end
		end
	end
	return out
end

return M
