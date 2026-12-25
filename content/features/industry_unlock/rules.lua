-- Pure logic of industry_unlock (D-20261129-02 and its
-- design, 4th edition): the
-- town pyramid's height, which cargo it unlocks, and what goes into the
-- towns' demand slots. No api here: the feature file reads the engine and
-- hands plain tables in, so the tests call these alone.
--
-- The numbers are the design's provisional ones ("まずは仮の値で試します",
-- its chapter 6), all in M.CONFIG so that a test play can change them in
-- one place.
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"

local M = {}

M.COMMERCIAL = "COMMERCIAL"
M.INDUSTRIAL = "INDUSTRIAL"
-- index of a land use's district in a town's cargoNeeds (residential,
-- commercial, industrial: cmd.d.tl TownUpdateCargoNeedsCommandData)
M.SLOT = { COMMERCIAL = 2, INDUSTRIAL = 3 }
M.LAND_USES = { M.COMMERCIAL, M.INDUSTRIAL }

M.CONFIG = {
	-- the towns looked at: the top share of them, rounded up, at most
	-- maxTowns (design 2.1: "上位 8 割（端数切り上げ）、ただし 8 町まで")
	share = 0.8,
	maxTowns = 8,
	-- the levels the 1st .. 8th town need for each height (design 2.1, the
	-- table is the rule: no formula)
	heights = {
		[5] = { 5, 4, 3, 2, 1, 1, 1, 1 },
		[6] = { 6, 5, 4, 3, 2, 1, 1, 1 },
		[7] = { 7, 6, 5, 4, 3, 2, 1, 1 },
		[8] = { 8, 7, 6, 5, 4, 3, 2, 1 },
		[9] = { 9, 8, 7, 6, 5, 4, 3, 2 },
		[10] = { 10, 9, 8, 7, 6, 5, 5, 4 },
		[11] = { 11, 10, 9, 8, 8, 7, 6, 5 },
		[12] = { 12, 11, 10, 10, 9, 8, 7, 6 },
	},
	-- the AoM tier (industry_upgrades/groups.lua TIERS) each height unlocks
	-- (design 2.2: tier 2 from 5, tier 3 from 8, vehicles at 12, the same
	-- in every climate; a height whose tier has nothing left unlocks nothing)
	tierAt = { [5] = 2, [6] = 2, [7] = 2, [8] = 3, [9] = 3, [10] = 3, [11] = 3, [12] = 4 },
	-- cargo of this tier and up is in the unlock table; below it, the
	-- cargo a game starts with (tier 0-1)
	firstTier = 2,
}
M.FIRST = 5
M.LAST = 12

-- The version of CONFIG's numbers (heights, tierAt, share, maxTowns), so
-- the telemetry tells records made with another table apart (month_summary
-- v.heights_v). Bump it whenever a number above changes: a test pins the
-- numbers to this version.
M.CONFIG_VERSION = 1

-- CONFIG's numbers as one line ("share 0.8 max 8; 5=5,4,...; tier 5=2,...")
function M.configText()
	local parts = { string.format("share %s max %s", tostring(M.CONFIG.share), tostring(M.CONFIG.maxTowns)) }
	for h = M.FIRST, M.LAST do
		parts[#parts + 1] = tostring(h) .. "=" .. table.concat(M.CONFIG.heights[h] or {}, ",")
	end
	local tiers = {}
	for h = M.FIRST, M.LAST do tiers[#tiers + 1] = tostring(h) .. "=" .. tostring(M.CONFIG.tierAt[h]) end
	parts[#parts + 1] = "tier " .. table.concat(tiers, ",")
	return table.concat(parts, "; ")
end

-- The experience a town needs to be at level L, as base's
-- town_cargo_util.getLevelAndFraction counts it (each level costs scaling
-- times the one before, the first baseExp): baseExp x (scaling^(L-1) - 1)
-- / (scaling - 1), rounded up. Level 1 needs 0. nil for bad input.
function M.expFor(level, baseExp, scaling)
	level, baseExp, scaling = tonumber(level), tonumber(baseExp), tonumber(scaling)
	if not level or not baseExp or not scaling or baseExp <= 0 or scaling <= 1 then return nil end
	level = math.floor(level)
	if level <= 1 then return 0 end
	return math.ceil(baseExp * (scaling ^ (level - 1) - 1) / (scaling - 1) - 1e-6)
end

-- base 40444 economy/placementparamsutil.lua getDefaultTownLevels2CargoInfos:
-- the levels a demand slot opens at, per land use. The Lv0 stage is the
-- one left to vanilla (design 2.3); the others move to AoM's table (4.1)
M.BASE_STAGES = {
	COMMERCIAL = { 0, 5, 9 },
	INDUSTRIAL = { 0, 7, 11 },
}

------------------------------------------------------------------------
-- load time
------------------------------------------------------------------------

local function stageText(levels)
	local parts = {}
	local keys = {}
	for l in pairs(levels) do if type(l) == "number" then keys[#keys + 1] = l end end
	table.sort(keys)
	for _, l in ipairs(keys) do
		for _, info in ipairs(type(levels[l]) == "table" and levels[l] or {}) do
			local lu = type(info) == "table" and info.landUseType
			parts[#parts + 1] = tostring(l) .. "=" .. ((lu == "COMMERCIAL" or lu == 1) and "COM" or (lu == "INDUSTRIAL" or lu == 2) and "IND" or tostring(lu))
		end
	end
	return #parts > 0 and table.concat(parts, ",") or "none"
end

-- vanilla keeps only its Lv0 stage; returns the stages taken off as text
function M.trim(data)
	if type(data) ~= "table" or type(data.townLevels2CargoInfos) ~= "table" then return nil end
	local levels = data.townLevels2CargoInfos
	local gone = {}
	for l in pairs(levels) do
		if l ~= 0 then gone[l] = levels[l] end
	end
	for l in pairs(gone) do levels[l] = nil end
	return stageText(gone)
end

------------------------------------------------------------------------
-- the pyramid
------------------------------------------------------------------------

-- how many of n towns are looked at
function M.considered(n)
	n = math.floor(tonumber(n) or 0)
	if n <= 0 then return 0 end
	return math.min(M.CONFIG.maxTowns, math.ceil(n * M.CONFIG.share - 1e-9))
end

-- towns ({ id, level, ... }) highest level first (equal levels by id, so
-- the order is the same in every worker); a copy
function M.ranked(towns)
	local out = {}
	for _, t in ipairs(type(towns) == "table" and towns or {}) do
		if type(t) == "table" then out[#out + 1] = t end
	end
	table.sort(out, function(a, b)
		local la, lb = tonumber(a.level) or 0, tonumber(b.level) or 0
		if la ~= lb then return la > lb end
		return (tonumber(a.id) or 0) < (tonumber(b.id) or 0)
	end)
	return out
end

-- whether the ranked towns build height h
function M.builds(ranked, h)
	local req = M.CONFIG.heights[h]
	local k = M.considered(#ranked)
	if not req or k == 0 then return false end
	for i = 1, k do
		if (tonumber(ranked[i].level) or 0) < req[i] then return false end
	end
	return true
end

-- the height the towns build now (0 below the first row of the table)
function M.height(towns)
	local ranked = M.ranked(towns)
	for h = M.LAST, M.FIRST, -1 do
		if M.builds(ranked, h) then return h end
	end
	return 0
end

-- The rows of height h for the AoM window: { rank, need, id, name, level,
-- short (levels missing, 0 when there) } for the towns looked at
function M.rows(towns, h)
	local req = M.CONFIG.heights[h]
	if not req then return {} end
	local ranked = M.ranked(towns)
	local out = {}
	for i = 1, M.considered(#ranked) do
		local t = ranked[i]
		local level = tonumber(t.level) or 0
		out[#out + 1] = { rank = i, need = req[i], id = t.id, name = t.name, level = level, short = math.max(0, req[i] - level) }
	end
	return out
end

-- The town that last met height h's condition, for the notice (design 3:
-- "最後に条件を満たした町"): among the towns looked at, one whose level rose
-- since the last look (prev: { [tostring(id)] = level }) and stands exactly
-- at its row's level; then one that rose; then one exactly at its level;
-- else the top town. Within a kind the lowest rank (the base of the
-- pyramid is what a player grows last). Returns the town table or nil.
function M.trigger(towns, h, prev)
	local req = M.CONFIG.heights[h]
	local ranked = M.ranked(towns)
	local k = M.considered(#ranked)
	if not req or k == 0 then return nil end
	prev = type(prev) == "table" and prev or {}
	local best, bestScore = nil, -1
	for i = 1, k do
		local t = ranked[i]
		local level = tonumber(t.level) or 0
		local before = tonumber(prev[tostring(t.id)])
		local rose = before ~= nil and before < level
		local exact = level == req[i]
		local score = (rose and 2 or 0) + (exact and 1 or 0)
		if score >= bestScore and score > 0 then best, bestScore = t, score end
	end
	return best or ranked[1]
end

------------------------------------------------------------------------
-- cargo
------------------------------------------------------------------------

-- a catalog entry: { id, key, lu, tier, available } (key: the cargo's
-- category, "tools"; lu: M.COMMERCIAL / M.INDUSTRIAL; available: false for
-- fish nobody produces, as vanilla's own pick leaves it out)
function M.isTarget(e)
	return type(e) == "table" and tonumber(e.tier) ~= nil and e.tier >= M.CONFIG.firstTier
end

-- the order within a tier: by key, so it is the same in every game
local function before(a, b)
	if (a.tier or 0) ~= (b.tier or 0) then return (a.tier or 0) < (b.tier or 0) end
	return tostring(a.key) < tostring(b.key)
end

-- the catalog's entries by id and by key, and the targets in order
function M.index(catalog)
	local byId, byKey, targets = {}, {}, {}
	for _, e in ipairs(type(catalog) == "table" and catalog or {}) do
		if type(e) == "table" and e.id ~= nil and e.key ~= nil then
			byId[e.id] = e
			byKey[e.key] = byKey[e.key] or e
			if M.isTarget(e) then targets[#targets + 1] = e end
		end
	end
	table.sort(targets, before)
	return byId, byKey, targets
end

-- whether every target is unlocked (unlocked: { [key] = truthy }) or the
-- last height is done (a cargo another mod added past the table's heights
-- never comes up, and the slots must not wait for it)
function M.allDone(targets, unlocked, done)
	if (tonumber(done) or 0) >= M.LAST then return true end
	for _, e in ipairs(targets or {}) do
		if not (unlocked and unlocked[e.key]) then return false end
	end
	return true
end

-- the targets of tier not unlocked yet, in order
function M.left(targets, unlocked, tier)
	local out = {}
	for _, e in ipairs(targets or {}) do
		if e.tier == tier and not (unlocked and unlocked[e.key]) then out[#out + 1] = e end
	end
	return out
end

-- The next unlock the window tells of: { h, entries, soon } with h the
-- first height after done whose tier still has cargo, entries that cargo,
-- soon true when the pyramid stands that high already (it comes next
-- month); nil when nothing is left
function M.nextUnlock(targets, unlocked, done, height)
	for h = math.max(M.FIRST, (tonumber(done) or 0) + 1), M.LAST do
		local left = M.left(targets, unlocked, M.CONFIG.tierAt[h])
		if #left > 0 then return { h = h, entries = left, soon = h <= (tonumber(height) or 0) } end
	end
	return nil
end

------------------------------------------------------------------------
-- slots
------------------------------------------------------------------------

-- the stage levels per land use: the base's past Lv0 and Lv0, with
-- late_level_demands' (its plan.apply on the same table it changed at
-- load) when it is on. late: { first, step, last } or nil; counts: the
-- climate's cargo categories per land use ({ COMMERCIAL = n, ... }).
function M.stages(late, counts, plan)
	local out = { COMMERCIAL = {}, INDUSTRIAL = {} }
	for lu, list in pairs(M.BASE_STAGES) do
		for _, l in ipairs(list) do out[lu][#out[lu] + 1] = l end
	end
	if type(late) == "table" and type(plan) == "table" and type(counts) == "table" then
		local levels = {}
		for lu, list in pairs(M.BASE_STAGES) do
			for _, l in ipairs(list) do
				levels[l] = levels[l] or {}
				levels[l][#levels[l] + 1] = { landUseType = lu }
			end
		end
		local cats = {}
		for _, lu in ipairs(M.LAND_USES) do
			for i = 1, tonumber(counts[lu]) or 0 do cats[lu .. i] = { landUses = { lu } } end
		end
		local added = plan.apply({ townLevels2CargoInfos = levels, cargoCategories = cats }, late.first, late.step, late.last)
		for _, a in ipairs(added or {}) do
			if out[a.landUse] then out[a.landUse][#out[a.landUse] + 1] = a.level end
		end
	end
	for _, list in pairs(out) do table.sort(list) end
	return out
end

-- the slots a town of level has for a land use
function M.slots(stages, lu, level)
	local n = 0
	level = tonumber(level) or 0
	for _, l in ipairs(stages and stages[lu] or {}) do
		if l <= level then n = n + 1 end
	end
	return n
end

-- the Lv0 slots of a land use (vanilla's own)
local function base0(stages, lu)
	local n = 0
	for _, l in ipairs(stages and stages[lu] or {}) do
		if l == 0 then n = n + 1 end
	end
	return n
end

local function has(list, id)
	for _, x in ipairs(list) do if x == id then return true end end
	return false
end

local function copyNeeds(needs)
	local out = {}
	for k = 1, 3 do
		out[k] = {}
		local d = type(needs) == "table" and needs[k] or nil
		for _, id in ipairs(type(d) == "table" and d or {}) do out[k][#out[k] + 1] = id end
	end
	return out
end

local function sameNeeds(a, b)
	for k = 1, 3 do
		if #a[k] ~= #b[k] then return false end
		for i = 1, #a[k] do if a[k][i] ~= b[k][i] then return false end end
	end
	return true
end

-- Whether a town takes cargo into a land use's slots past Lv0 now: not
-- while its Lv0 slot is still empty (vanilla fills that one with a cargo
-- the game starts with, design 2.3; a cargo of ours there would take its
-- place), unless every target is unlocked (then any cargo goes in)
local function fillable(stages, lu, list, level, done)
	if not done and #list < base0(stages, lu) then return 0 end
	return math.max(0, M.slots(stages, lu, level) - #list)
end

-- the free slots per land use over all towns (the unlock's choice of land
-- use, design 2.2), needs as planned (pre-unlock cargo taken off)
function M.freeSlots(towns, stages, done)
	local free = { COMMERCIAL = 0, INDUSTRIAL = 0 }
	for _, t in ipairs(towns or {}) do
		local needs = t.plan or t.needs
		for _, lu in ipairs(M.LAND_USES) do
			free[lu] = free[lu] + fillable(stages, lu, needs and needs[M.SLOT[lu]] or {}, t.level, done)
		end
	end
	return free
end

-- The unlock of one height: the first entry of tier's cargo left, of the
-- land use with more free slots (design 2.2; equal: the first in order).
-- nil when the tier has nothing left (no unlock at that height).
function M.pick(left, free)
	if #left == 0 then return nil end
	local fc, fi = tonumber(free and free.COMMERCIAL) or 0, tonumber(free and free.INDUSTRIAL) or 0
	local want = fc > fi and M.COMMERCIAL or fi > fc and M.INDUSTRIAL or nil
	if want then
		for _, e in ipairs(left) do if e.lu == want then return e end end
	end
	return left[1]
end

-- The month's needs (design 2.3 and 4.1), for every town not in skip:
--   1. a target cargo not unlocked comes off (vanilla's Lv0 stage may give
--      one, town_growth.script.tl 255-305);
--   2. edits (strawberries', { [tostring(town)] = { c = id, add = bool } })
--      go in: one command per town carries everything;
--   3. new (the entry unlocked this month) goes to every town with a free
--      slot of its land use first;
--   4. the other free slots take the unlocked cargo the town lacks that the
--      fewest towns demand (once all is unlocked, the cargo of the start
--      too; equal: in order);
--   5. an unlocked cargo no town demands goes to the highest town (the
--      borrowed slot: the unlock must make a demand, design 2.3).
-- in: { towns = { { id, level, needs } }, catalog, stages, unlocked, done
-- (all unlocked: M.allDone), new (entry or nil), edits, skip = {
-- [tostring(id)] = true } }. Returns { [tostring(id)] = { town, needs,
-- added = {ids}, removed = {ids} } } for the towns whose needs change, and
-- the towns that borrowed ({ [tostring(id)] = { ids } }).
function M.plan(input)
	local byId, _, targets = M.index(input.catalog)
	local unlocked = input.unlocked or {}
	local stages = input.stages or M.stages()
	local skip = input.skip or {}
	local edits = input.edits or {}
	local done = input.done == true
	local towns = M.ranked(input.towns)
	-- step 1 and 2, and the demand counts
	local count = {}
	for _, t in ipairs(towns) do
		local new = copyNeeds(t.needs)
		if not skip[tostring(t.id)] then
			for k = 1, 3 do
				for i = #new[k], 1, -1 do
					local e = byId[new[k][i]]
					if M.isTarget(e) and not unlocked[e.key] then table.remove(new[k], i) end
				end
			end
			local ed = edits[tostring(t.id)]
			if type(ed) == "table" and ed.c ~= nil then
				if ed.add then
					local slot = new[M.SLOT.COMMERCIAL]
					if not has(new[1], ed.c) and not has(slot, ed.c) and not has(new[3], ed.c) then slot[#slot + 1] = ed.c end
				else
					for k = 1, 3 do
						for i = #new[k], 1, -1 do if new[k][i] == ed.c then table.remove(new[k], i) end end
					end
				end
			end
		end
		t.plan = new
		for k = 1, 3 do
			for _, id in ipairs(new[k]) do count[id] = (count[id] or 0) + 1 end
		end
	end
	-- the candidates per land use: unlocked targets, and the start's cargo
	-- once everything is unlocked
	local cands = { COMMERCIAL = {}, INDUSTRIAL = {} }
	for _, e in ipairs(input.catalog or {}) do
		if type(e) == "table" and cands[e.lu] and e.available ~= false then
			if (M.isTarget(e) and unlocked[e.key]) or (done and not M.isTarget(e)) then
				cands[e.lu][#cands[e.lu] + 1] = e
			end
		end
	end
	-- the unlocked cargo before the start's (the new content is the point)
	for _, list in pairs(cands) do
		table.sort(list, function(a, b)
			local ta, tb = M.isTarget(a), M.isTarget(b)
			if ta ~= tb then return ta end
			return before(a, b)
		end)
	end
	local new = input.new
	-- step 3: the new cargo first, to every town with room
	if type(new) == "table" and cands[new.lu] then
		for _, t in ipairs(towns) do
			if not skip[tostring(t.id)] then
				local list = t.plan[M.SLOT[new.lu]]
				if fillable(stages, new.lu, list, t.level, done) > 0 and not has(list, new.id) then
					list[#list + 1] = new.id
					count[new.id] = (count[new.id] or 0) + 1
				end
			end
		end
	end
	-- step 4
	for _, t in ipairs(towns) do
		if not skip[tostring(t.id)] then
			for _, lu in ipairs(M.LAND_USES) do
				local list = t.plan[M.SLOT[lu]]
				for _ = 1, fillable(stages, lu, list, t.level, done) do
					local best = nil
					for _, e in ipairs(cands[lu]) do
						if not has(list, e.id) and (best == nil or (count[e.id] or 0) < (count[best.id] or 0)) then best = e end
					end
					if not best then break end
					list[#list + 1] = best.id
					count[best.id] = (count[best.id] or 0) + 1
				end
			end
		end
	end
	-- step 5
	local borrowed = {}
	for _, e in ipairs(targets) do
		if unlocked[e.key] and e.available ~= false and (count[e.id] or 0) == 0 and M.SLOT[e.lu] then
			for _, t in ipairs(towns) do
				if not skip[tostring(t.id)] then
					local list = t.plan[M.SLOT[e.lu]]
					list[#list + 1] = e.id
					count[e.id] = 1
					local key = tostring(t.id)
					borrowed[key] = borrowed[key] or {}
					borrowed[key][#borrowed[key] + 1] = e.id
					break
				end
			end
		end
	end
	local out = {}
	for _, t in ipairs(towns) do
		local old = copyNeeds(t.needs)
		if not skip[tostring(t.id)] and not sameNeeds(old, t.plan) then
			local added, removed = {}, {}
			for k = 1, 3 do
				for _, id in ipairs(t.plan[k]) do if not has(old[k], id) then added[#added + 1] = id end end
				for _, id in ipairs(old[k]) do if not has(t.plan[k], id) then removed[#removed + 1] = id end end
			end
			out[tostring(t.id)] = { town = t.id, needs = t.plan, added = added, removed = removed }
		end
		t.plan = nil
	end
	return out, borrowed
end

------------------------------------------------------------------------
-- the month's step of the record
------------------------------------------------------------------------

-- The record brought up to this month's towns: s.height (the highest
-- reached, never lower, design 2.1), s.done (the last height whose unlock
-- was handled; FIRST - 1 at the start), s.unlocked ({ [key] = true }).
-- At most one cargo a month (design 2.2: "1 か月に 1 品目ずつ"); a height
-- whose tier has nothing left is passed in the same month. towns as
-- M.plan's (needs as read); stages, catalog as there.
-- Returns the unlock { entry, h, town (the trigger, or nil when it waited
-- a month or more: the notice then names no town), level } or nil.
-- s.levels (the levels of the last look) is brought up to date.
function M.step(s, towns, catalog, stages)
	local _, _, targets = M.index(catalog)
	s.unlocked = type(s.unlocked) == "table" and s.unlocked or {}
	local old = math.max(tonumber(s.height) or 0, 0)
	local now = M.height(towns)
	-- the levels of the last look: the notice's town is one that rose
	local prev = s.levels
	s.height = math.max(now, old)
	local levels = {}
	for _, t in ipairs(towns or {}) do levels[tostring(t.id)] = tonumber(t.level) or 0 end
	s.levels = levels
	s.done = math.max(tonumber(s.done) or (M.FIRST - 1), M.FIRST - 1)
	local unlock = nil
	while s.done < math.min(s.height, M.LAST) do
		local h = s.done + 1
		s.done = h
		local left = M.left(targets, s.unlocked, M.CONFIG.tierAt[h])
		if #left > 0 then
			-- the land use with room: counted on the needs without the cargo
			-- that would come off (M.plan step 1)
			local planned = {}
			local byId = M.index(catalog)
			for _, t in ipairs(towns or {}) do
				local n = copyNeeds(t.needs)
				for k = 1, 3 do
					for i = #n[k], 1, -1 do
						local e = byId[n[k][i]]
						if M.isTarget(e) and not s.unlocked[e.key] then table.remove(n[k], i) end
					end
				end
				planned[#planned + 1] = { level = t.level, plan = n }
			end
			local e = M.pick(left, M.freeSlots(planned, stages, false))
			s.unlocked[e.key] = true
			unlock = { entry = e, h = h }
			-- a height reached this month names its town (also when the
			-- heights below it this month had nothing to unlock); one
			-- reached before and waiting names none, and so does a town
			-- that did not level up since the last look (the trigger's
			-- fallback, the first town): "reached level N" would be untrue
			if h > old and h <= now then
				local t = M.trigger(towns, h, prev)
				local before = t and type(prev) == "table" and tonumber(prev[tostring(t.id)]) or nil
				if t and before and before < (tonumber(t.level) or 0) then
					unlock.town, unlock.name, unlock.level = t.id, t.name, tonumber(t.level)
				end
			end
			break
		end
	end
	return unlock, targets
end

-- the tier's short names, for logs
function M.keys(entries)
	local out = {}
	for _, e in ipairs(entries or {}) do out[#out + 1] = tostring(e.key) end
	return table.concat(out, ",")
end

-- a cargo's AoM tier by its category or resource name; nil when unknown
function M.tierOf(category, resName)
	local t = type(category) == "string" and groups.TIERS[category] or nil
	if t == nil then t = groups.tier(resName) end
	return t
end

return M
