-- Where an attracted industry may stand (the spec's 3.4): a band around
-- the town, out of the pollution next door and not far off in the hills.
--   inner limit: M.INNER metres from every town's buildings, the
--     neighbours' too (pollution is felt by any home nearby: AoM's
--     exposure rating, D-20261115-82, is what makes the distance count);
--   outer limit: nearer the town's own buildings than any other town's, in
--     the first round only (job.lua: the second keeps the inner limit
--     alone). Not a fixed distance (D-20261211-07): the 1,500 m it had
--     been missed vanilla's spots of 2.1-2.2 km twenty times over in a
--     test game, and what the player is told is "on the edge of the town", i.e.
--     the town's industry rather than a neighbour's, however far vanilla
--     puts it.
-- Measured from the buildings, not the centre, so a bigger town pushes the
-- band out by itself; a town whose buildings cannot be read counts by its
-- centre. A provisional number (the spec: 400 m from where a point
-- source's pollution has faded, with room for a boost's x12), to be tuned
-- in a test game.
-- Pure: the points come in ({ [town] = { { x, y }, ... } }).
local M = {}

M.INNER = 400

local function num(v)
	v = tonumber(v)
	if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

-- the squared distance from (x, y) to the nearest of points, nil for none
local function nearest2(x, y, points)
	local best = nil
	for _, p in ipairs(type(points) == "table" and points or {}) do
		local px, py = num(p.x or p[1]), num(p.y or p[2])
		if px and py then
			local d = (px - x) ^ 2 + (py - y) ^ 2
			if not best or d < best then best = d end
		end
	end
	return best
end
M._nearest2 = nearest2

-- "in", "near" (inside the inner limit of some town) or "far" (another
-- town's buildings as near as the town's or nearer, when outer is on; the
-- name kept from the old fixed outer limit, as the job's counts and the
-- log carry it). points: every town's buildings; town: the town's key in
-- points; outer: false drops the outer limit. A spot that cannot be read
-- is "near" (never built on blindly). A town without a point is no limit
-- (neither near nor far: nothing to measure from), so a map whose
-- buildings cannot be read at all builds as vanilla placed it.
-- A tie goes to "far": the town's must be strictly nearer, so a spot
-- halfway between two towns is nobody's edge.
function M.judge(x, y, points, town, outer, inner)
	x, y = num(x), num(y)
	if not x or not y then return "near" end
	inner = num(inner) or M.INNER
	local all = type(points) == "table" and points or {}
	for _, list in pairs(all) do
		local d = nearest2(x, y, list)
		if d and d < inner * inner then return "near" end
	end
	if outer ~= false then
		local own = nearest2(x, y, all[town])
		if own then
			for key, list in pairs(all) do
				if key ~= town then
					local d = nearest2(x, y, list)
					if d and d <= own then return "far" end
				end
			end
		end
	end
	return "in"
end

-- the metres to the nearest of the town's points and to any town's (for
-- the log), each nil when there is none
function M.distances(x, y, points, town)
	x, y = num(x), num(y)
	if not x or not y then return nil, nil end
	local own = nearest2(x, y, type(points) == "table" and points[town] or nil)
	local any = nil
	for _, list in pairs(type(points) == "table" and points or {}) do
		local d = nearest2(x, y, list)
		if d and (not any or d < any) then any = d end
	end
	return own and math.sqrt(own) or nil, any and math.sqrt(any) or nil
end

return M
