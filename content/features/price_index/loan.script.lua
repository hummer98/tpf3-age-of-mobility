-- The base's loan game script (game_mechanics/finance/loan.gs) while
-- price_index is on: vanilla's update and handleEvent, called with this
-- Lua state's loan_util wrapped so the offers they make follow the price
-- index (loans.lua; pointed here by the loadGameScript modifier,
-- loans.patch). The work is in loans.lua, which the tests call too.
local loans = require "hummer_age_of_mobility::/features/price_index/loans.lua"

-- .script.lua resources export through data(); a trailing return is ignored
function data()
	return {
		update = function(userParams, state, dt)
			return loans.update(userParams, state, dt)
		end,
		handleEvent = function(userParams, state, src, id, name, param)
			return loans.handleEvent(userParams, state, src, id, name, param)
		end,
	}
end
