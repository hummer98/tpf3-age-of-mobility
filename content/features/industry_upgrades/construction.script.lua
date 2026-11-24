-- The updateScript every industry construction points at while
-- industry_upgrades is on (the loadConstruction modifier, wrap.patchCon):
-- the original script, then the upgrade's stocks and rule (wrap.run).
local wrap = require "hummer_age_of_mobility::/features/industry_upgrades/wrap.lua"

-- .script.lua resources export through data(); a trailing return is ignored
function data()
	return {
		updateFn = function(capture, params)
			return wrap.run(capture, params)
		end,
	}
end
