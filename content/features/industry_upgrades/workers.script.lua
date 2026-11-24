-- The base's workers game script (industries/industry_workers.gs) while
-- industry_upgrades is on: vanilla's, keeping as many arrivals as the
-- person capacity (workers_script.lua; pointed here by the loadGameScript
-- modifier, workers_script.patch).
local workers = require "hummer_age_of_mobility::/features/industry_upgrades/workers_script.lua"

-- .script.lua resources export through data(); a trailing return is ignored
function data()
	return {
		update = function(userParams, state, dt)
			return workers.update(userParams, state, dt)
		end,
		handleEvent = function(userParams, state, src, id, name, param)
			return workers.handleEvent(userParams, state, src, id, name, param)
		end,
	}
end
