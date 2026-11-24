-- updateScript of the vanilla emissions game script once emission_factors'
-- loadGameScript modifier has run (wrap.lua M.patch). The work is in
-- wrap.lua M.update, which the tests call too.
local wrap = require "hummer_age_of_mobility::/features/emission_factors/wrap.lua"

function data()
	return {
		update = function(userParams, state, dt)
			return wrap.update(userParams, state, dt)
		end,
	}
end
