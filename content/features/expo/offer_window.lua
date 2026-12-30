-- The big events' offers, a window of each kind's: the heritage train's
-- petition's (heritage_train/petition_window.lua) with the offer in it
-- (papers.lua offer). Loaded by aom_window/window.script.lua.
local kinds = require "hummer_age_of_mobility::/features/expo/kinds.lua"
local papers = require "hummer_age_of_mobility::/features/expo/papers.lua"
local window = require "hummer_age_of_mobility::/features/heritage_train/petition_window.lua"

local M = {}

-- a kind's window for petition_window.lua's new
function M.spec(k)
	return {
		events = papers, name = k.id .. " offer", tag = "expo", recipe = "AoM_Offer_" .. k.id, id = "hummer_age_of_mobility.aom_offer_" .. k.id,
		kind = k.id, first = kinds.LIST[1].id,
		how = { keep = "accept", force = "decline" },
		payload = function(how) return { how = how } end,
	}
end

-- { { kind, window } }, in the kinds' order; depsOf(k): each one's deps
function M.all(depsOf)
	local out = {}
	for i, k in ipairs(kinds.LIST) do out[i] = { kind = k.id, window = window.new(depsOf(k), M.spec(k)) } end
	return out
end

return M
