-- The woodland maintenance buildings' layout (woodland.script.lua builds
-- it): a 75 m square, the vanilla building in its middle, trees all round
-- and one path to the road or track (decision D-20261227-06). Pure Lua, no
-- game API, nothing random: the same kind always gives the same trees, so
-- a building that is built again (or rebuilt by the game) keeps its look.
-- M.summary(kind, climate) says it in one line, for a look from outside.
--
-- Axes as in the vanilla scripts: the building at the origin, the road or
-- track along the -y side. The site is laid round the building, so the
-- building, its radius and the vanilla numbers all keep their coordinates;
-- only the snapPoint moves out to the site's front edge.
local M = {}

M.SIDE = 75           -- the site, m; the building in its middle

-- Trees, their ground and collider start this far behind the site's front
-- edge. The road or track runs along that edge; without the setback the 75 m
-- front would touch a road that bends even slightly towards the site. Only
-- the path crosses the strip.
M.FRONT_SETBACK = 3
M.PATH = { -2, 2 }    -- x of the path from the front edge to the building
M.GAP = 0.2           -- between the building's collider and the green's: parts of one construction that overlap refuse each other

-- pad: the vanilla building's own ground face = its collider's footprint
-- (<kind>_maint_station.script.lua "static", build 40464)
M.KINDS = {
	road = { pad = { -12.5, -14.99915, 13.8, 11.05 } },
	rail = { pad = { -15.5, -5.7, 14.3, 7.05 } },
}

-- r: the farthest the model's bounding box reaches from its trunk along x or
-- y, not to the box's corners; from the .mdl files, build 40464
-- The temperate ones; the other climates have M.MIXES.
M.TREES = {
	{ id = "eu_lnd_01", r = 5.70 },
	{ id = "sct_pn_01", r = 4.92 },
	{ id = "brleaf_05", r = 8.62 },
	{ id = "brleaf_08", r = 4.57 },
	{ id = "confr_02", r = 5.41 },
	{ id = "brleaf_02", r = 8.52 },
	{ id = "shgl_oak_01", r = 3.41 },
	{ id = "sgr_mpl_01", r = 6.92 },
}
M.SHRUBS = {
	{ id = "hzl_01", r = 2.43 },
	{ id = "bsh_02", r = 2.80 },
	{ id = "hdg_01", r = 1.92 },
	{ id = "bshgr_01", r = 1.77 },
}

-- The other climates' models: trees that grow there in vanilla, so each
-- has its climate's <climate>.clima; all have the metadata.tree that gives
-- a model its -0.1 pollution. The mark is for the look. Base sets a tree
-- of other climates invisible (modelRep.setVisible, base/mod.script.tl),
-- but that is not known to hide it as a part of a building: shgl_oak_01,
-- whose only category is "", is drawn in the temperate wood. weight: how
-- often one is taken among those that fit a spot. Every list has a slim
-- tree that fits every spot.
M.MIXES = {
	-- tall conifers and broadleaves, lower broadleaves between them
	subarctic = {
		trees = {
			{ id = "confr_02", r = 5.41, weight = 6 },
			{ id = "brleaf_05", r = 8.63, weight = 3 },
			{ id = "brleaf_08", r = 4.57, weight = 2 },
			{ id = "brleaf_07", r = 4.15, weight = 2 },
			{ id = "apple_01", r = 2.88, weight = 0.25 },
		},
		shrubs = {
			{ id = "hzl_01", r = 2.43, weight = 2 },
			{ id = "bsh_03", r = 1.85, weight = 2 },
			{ id = "bsh_04", r = 1.39, weight = 2 },
		},
	},
	-- broadleaves first, about a third palms
	tropical = {
		trees = {
			{ id = "brleaf_04", r = 5.42, weight = 4 },
			{ id = "krn_stwt_01", r = 5.87, weight = 4 },
			{ id = "brleaf_07", r = 4.15, weight = 2 },
			{ id = "pc_tr_01", r = 3.38, weight = 1.5 },
			{ id = "dt_plm_01", r = 5.80, weight = 2 },
			{ id = "plmt_01", r = 4.52, weight = 1.5 },
			{ id = "smpl_plm_01", r = 4.13, weight = 1 },
			{ id = "ch_f_plm_01", r = 2.49, weight = 0.5 },
		},
		shrubs = {
			{ id = "bsh_01", r = 2.25, weight = 3 },
			{ id = "crl_plm_01", r = 1.76, weight = 1.5 },
			{ id = "bn_plt_01", r = 1.41, weight = 1.5 },
		},
	},
	-- conifers, low scrub, a few cacti. confr_04 is the only slim tree
	dry = {
		trees = {
			{ id = "confr_03", r = 9.41, weight = 3 },
			{ id = "confr_05", r = 5.81, weight = 4 },
			{ id = "confr_04", r = 2.81, weight = 0.5 },
		},
		shrubs = {
			{ id = "bsh_02", r = 2.80, weight = 3 },
			{ id = "bsh_03", r = 1.85, weight = 3 },
			{ id = "sbrsh_01", r = 1.31, weight = 3 },
			{ id = "confr_06", r = 2.78, weight = 2 },
			{ id = "bshgr_01", r = 1.77, weight = 1 },
			{ id = "cts_01", r = 1.45, weight = 0.7 },
			{ id = "cts_02", r = 1.25, weight = 0.7 },
		},
	},
}

-- The climate a resource name stands for ("::/climates/dry/dry.clima" ->
-- "dry") and true; "temperate" and false for one with no trees here (a
-- mod's climate) or none at all.
function M.climateOf(ref)
	local stem = type(ref) == "string" and ref:match("([^/:]+)$") or ""
	stem = stem:lower():gsub("%.lua$", ""):gsub("%.clima$", "")
	if stem == "temperate" or M.MIXES[stem] then return stem, true end
	return "temperate", false
end

function M.modelIds(climate)
	local out, mix = {}, M.MIXES[climate]
	for _, list in ipairs(mix and { mix.trees, mix.shrubs } or { M.TREES, M.SHRUBS }) do
		for _, t in ipairs(list) do out[#out + 1] = t.id end
	end
	return out
end

function M.modelRef(id) return "::/assets/vegetation/trees/" .. id .. "/" .. id .. ".mdl" end

-- { x0, y0, x1, y1 }, all of them
function M.site(kind)
	local pad, h = M.KINDS[kind].pad, M.SIDE / 2
	local cx, cy = (pad[1] + pad[3]) / 2, (pad[2] + pad[4]) / 2
	return { cx - h, cy - h, cx + h, cy + h }
end

-- how far (along y) the snapPoint moves, so that the site's front edge stands
-- to the road where the vanilla building's front stood
function M.snapShift(kind) return M.site(kind)[2] - M.KINDS[kind].pad[2] end

-- The green's rectangles; they share edges but never overlap. margin: kept
-- free round the building's pad (0 if not given).
function M.areas(kind, margin)
	local m, p, s, path = margin or 0, M.KINDS[kind].pad, M.site(kind), M.PATH
	local pad = { p[1] - m, p[2] - m, p[3] + m, p[4] + m }
	local front = s[2] + M.FRONT_SETBACK
	return {
		{ ground = "wood", s[1], front, pad[1], s[4] },
		{ ground = "wood", pad[3], front, s[3], s[4] },
		{ ground = "wood", pad[1], pad[4], pad[3], s[4] },
		{ ground = "wood", pad[1], front, path[1], pad[2] },
		{ ground = "wood", path[2], front, pad[3], pad[2] },
		{ ground = "path", path[1], s[2], path[2], pad[2] },
	}
end

-- four blocks round the building (left, right, behind, in front)
function M.blocks(kind)
	local pad, s, g = M.KINDS[kind].pad, M.site(kind), M.GAP
	local front = s[2] + M.FRONT_SETBACK
	return {
		{ s[1], front, pad[1] - g, s[4] },
		{ pad[3] + g, front, s[3], s[4] },
		{ pad[1] - g, pad[4] + g, pad[3] + g, s[4] },
		{ pad[1] - g, front, pad[3] + g, pad[2] - g },
	}
end

-- Park-Miller: exact in doubles, own state (math.random is shared with the
-- vanilla script and would move the trees)
local function generator(seed)
	local s = seed
	return function()
		s = (s * 16807) % 2147483647
		return s / 2147483647
	end
end

-- Does a circle keep inside the site, behind the setback line, off the
-- building and off the path?
local function fits(kind, x, y, r)
	local pad, s, path = M.KINDS[kind].pad, M.site(kind), M.PATH
	if x - r < s[1] or x + r > s[3] or y + r > s[4] or y - r < s[2] + M.FRONT_SETBACK then return false end
	if y - r < pad[2] and x + r > path[1] and x - r < path[2] then return false end
	return x + r <= pad[1] or x - r >= pad[3] or y - r >= pad[4] or y + r <= pad[2]
end
M.fits = fits

-- the first model of the list, from a random start, that fits at a random size
local function pick(kind, list, x, y, rnd)
	local start, scale, turn = math.floor(rnd() * #list), 0.85 + 0.25 * rnd(), rnd() * 2 * math.pi
	for i = 0, #list - 1 do
		local t = list[(start + i) % #list + 1]
		if fits(kind, x, y, t.r * scale) then
			return { id = t.id, x = x, y = y, scale = scale, turn = turn, r = t.r * scale }
		end
	end
	return nil
end

local ROWS = 11       -- each way; about 6.3 m apart
local INSET = 5       -- of the outermost trunks from the site's edge (at the front: from the setback line)
local SEEDS = { road = 20261227, rail = 12262027 }

-- Another climate's models on the temperate plants' spots, sizes and turns
-- (the same number of trees takes in the same pollution): one whose crown
-- fits there at that size, by weight. Changes plants.
local function swap(kind, mix, plants)
	local rnd = generator(SEEDS[kind] + 9) -- 9: no gap between the crowns from any side (tests)
	for _, p in ipairs(plants) do
		local fitting, sum = {}, 0
		for _, t in ipairs(p.shrub and mix.shrubs or mix.trees) do
			if fits(kind, p.x, p.y, t.r * p.scale) then
				fitting[#fitting + 1] = t
				sum = sum + t.weight
			end
		end
		local left, chosen = rnd() * sum, nil
		for _, t in ipairs(fitting) do
			chosen = t
			left = left - t.weight
			if left < 0 then break end
		end
		p.id, p.r = chosen.id, chosen.r * p.scale
	end
	return plants
end

-- { { id, x, y, scale, turn, r, shrub } }: trees on a jittered grid over the
-- whole site but the building and the path, every other row shifted a little so
-- that no gap runs straight through; shrubs in the middle of four trees.
-- climate: a key of M.MIXES; anything else (nil too) gives the temperate ones.
function M.plants(kind, climate)
	local rnd, s = generator(SEEDS[kind]), M.site(kind)
	local x0, y0 = s[1] + INSET, s[2] + M.FRONT_SETBACK + INSET
	local dx, dy = (s[3] - INSET - x0) / (ROWS - 1), (s[4] - INSET - y0) / (ROWS - 1)
	local out = {}
	local function add(p, shrub)
		if p then
			p.shrub = shrub
			out[#out + 1] = p
		end
		return p
	end
	for j = 0, ROWS - 1 do
		local shift = (j % 2 == 0) and -1 or 1
		for i = 0, ROWS - 1 do
			local x, y = x0 + i * dx, y0 + j * dy
			local jx, jy = shift + (rnd() - 0.5) * 1.6, (rnd() - 0.5) * 1.6
			-- where the shifted spot is too tight, the grid's own; then a shrub
			local _ = add(pick(kind, M.TREES, x + jx, y + jy, rnd), false)
				or add(pick(kind, M.TREES, x, y, rnd), false)
				or add(pick(kind, M.SHRUBS, x, y, rnd), true)
			if i < ROWS - 1 and j < ROWS - 1 and rnd() < 0.5 then
				add(pick(kind, M.SHRUBS, x + dx / 2, y + dy / 2, rnd), true)
			end
		end
	end
	local mix = M.MIXES[climate]
	return mix and swap(kind, mix, out) or out
end

-- one line of text (see the top)
function M.summary(kind, climate)
	local s, trees, shrubs, ids = M.site(kind), 0, 0, {}
	for _, p in ipairs(M.plants(kind, climate)) do
		if p.shrub then shrubs = shrubs + 1 else trees = trees + 1 end
		ids[p.id] = (ids[p.id] or 0) + 1
	end
	local list = {}
	for _, id in ipairs(M.modelIds(climate)) do list[#list + 1] = id .. "=" .. (ids[id] or 0) end
	return string.format("%s layout: site %gx%g m x[%.2f,%.2f] y[%.2f,%.2f], snap y %+.2f, path x[%g,%g], %s, trees %d, shrubs %d (%s)",
		kind, s[3] - s[1], s[4] - s[2], s[1], s[3], s[2], s[4], M.snapShift(kind), M.PATH[1], M.PATH[2], M.MIXES[climate] and climate or "temperate", trees, shrubs, table.concat(list, " "))
end

return M
