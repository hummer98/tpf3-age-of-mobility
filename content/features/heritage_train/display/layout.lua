-- Where the display's vehicles and track go. No game call in here.
--
-- A rail vehicle's .mdl has x along the track, y across it and z = 0 at the
-- top of the rail, with bogies and wheels at their places at rest: one
-- transform for the whole model is enough. In a train two vehicles meet
-- where their metadata.extent boxes end (the shop's train length is the sum
-- of those); boundingInfo also holds the smoke and the light cones.
local M = {}

-- a vehicle whose length nobody could read
local UNKNOWN = { -10, 10 }

M.TRACK_DIR = "::/infrastructure/track/standard/"
local PIECES = { 16, 8, 4, 2 }
-- the pieces have the sleepers' underside at 0.293 and the rail's top at 0.53
M.TRACK_Z = -0.28
M.RAIL_TOP = 0.53 + M.TRACK_Z

M.HALF_DEPTH = 4.5 -- m, from the track's middle to the site's front and back
local TRACK_OVER, SITE_OVER = 1, 2 -- m past the train, past the track

local function usable(e)
	local a, b = type(e) == "table" and tonumber(e.min), type(e) == "table" and tonumber(e.max)
	-- b - a < 200 also throws out nan and inf
	if a and b and b - a > 1 and b - a < 200 then return a, b end
	return UNKNOWN[1], UNKNOWN[2]
end

-- vehicles: { { model, turned (its -x end in front) }, ... } from the front
-- (+x) backwards; known: { [model] = { min, max } }. Returns the same list
-- with each one's x, the train centred on 0, and the train's length.
function M.train(vehicles, known)
	local out, length = {}, 0
	for i, v in ipairs(vehicles) do
		local a, b = usable(known and known[v.model])
		out[i] = { model = v.model, turned = v.turned == true, min = a, max = b }
		length = length + b - a
	end
	local front = length / 2
	for _, p in ipairs(out) do
		p.x = p.turned and front + p.min or front - p.max
		front = front - (p.max - p.min)
	end
	return out, length
end

-- the track pieces covering at least this length, around x = 0
function M.track(length)
	local left = math.max(8, 2 * math.ceil((length + 2 * TRACK_OVER) / 2))
	local total, x, out = left, -left / 2, {}
	for _, size in ipairs(PIECES) do
		while left >= size do
			out[#out + 1] = { model = M.TRACK_DIR .. size .. "m_standard.mdl", x = x + size / 2, size = size }
			x, left = x + size, left - size
		end
	end
	return out, total
end

function M.halfWidth(trackLength) return trackLength / 2 + SITE_OVER end

return M
