-- What industry_auto_extend_off's "speed" setting means, for the feature
-- itself and for the features that word their texts after it (the
-- industry window's card): pure Lua, no api.
local M = {}

-- the value of "Same as vanilla": the config is not touched at all, so a
-- value another mod wrote stays (D-20261118-23)
M.VANILLA = "vanilla"

-- extendTimeSpanYears to write, or nil when nothing is to be written (the
-- feature off, "Same as vanilla", or a value that is not a number >= 0).
-- opts: the feature's options ({ enabled, speed }), nil when unknown.
function M.years(opts)
	if type(opts) ~= "table" or opts.enabled ~= true then return nil end
	local v = opts.speed
	if v == M.VANILLA or type(v) ~= "number" or v ~= v or v < 0 then return nil end
	return v
end

-- the automatic extension is stopped (the setting "Stop", feature on)
function M.stopped(opts)
	return M.years(opts) == 0
end

return M
