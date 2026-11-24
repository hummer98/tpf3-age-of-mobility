-- Pure Lua (no api) part of prosperity_xp: how a town's monthly reading of
-- its cargo supply becomes "steadily delivered" cargo types, the count of
-- them, and the experience multiplier. The feature file does the engine
-- reads; every number that decides the bonus lives here.
local M = {}

------------------------------------------------------------------------
-- tuning (provisional, D-20261116-63: "about x1.5 at most")
------------------------------------------------------------------------

M.TUNING = {
	-- the bonus counts from this town level on: base stops adding demand
	-- stages at Lv11 and late_level_demands adds them from Lv12
	-- (D-20261115-48), so Lv12 is where "more kinds of cargo" begins to
	-- mean late-game prosperity
	fromLevel = 12,
	-- months of readings a cargo type needs to count as steadily delivered:
	-- one reading is a snapshot of the town buildings' supply, which a
	-- single train load can fill for a few weeks; three months in a row
	-- tell a regular service from a one-off
	months = 3,
	-- ... with some supply in each of them (a month at 0 means nothing
	-- arrived for a while) and on average at least this share of the
	-- demand (vanilla's own ratings use supply / demand the same way, so a
	-- half-served type is "delivered", a token delivery is not)
	minShare = 0.5,
	-- every demanded type steadily delivered gives this multiplier; it
	-- rises in proportion to the share of types delivered
	maxMultiplier = 1.5,
}

------------------------------------------------------------------------
-- one month's reading
------------------------------------------------------------------------

-- Supply / demand per cargo type of one town, from the land uses' lists of
-- base's town_util.getCargoSupplyDemandsLandUse ({ cargoTypeId, supply,
-- demand }). A type demanded by more than one land use is one type: its
-- supply and demand are added up. Types without demand (no building takes
-- it yet) and the passenger cargo (skip) are left out: neither can be
-- "delivered". Returns { [tostring(id)] = share 0..1 }.
function M.shares(lists, skip)
	local supply, demand = {}, {}
	for _, list in ipairs(type(lists) == "table" and lists or {}) do
		for _, e in ipairs(type(list) == "table" and list or {}) do
			local id = type(e) == "table" and e.cargoTypeId
			local d = type(e) == "table" and tonumber(e.demand) or nil
			if id ~= nil and d and d > 0 and (skip == nil or tostring(id) ~= tostring(skip)) then
				local k = tostring(id)
				supply[k] = (supply[k] or 0) + math.max(0, tonumber(e.supply) or 0)
				demand[k] = (demand[k] or 0) + d
			end
		end
	end
	local out = {}
	-- two decimals: the whole save is one table copied on every state
	-- round trip of any feature, and the rule needs no more
	for k, d in pairs(demand) do out[k] = math.floor(math.min(1, supply[k] / d) * 100 + 0.5) / 100 end
	return out
end

-- The history of a town: { [cargo key] = { share, ... } } newest last, at
-- most `months` readings. A type the town no longer demands drops out; a
-- new one starts with this reading. Returns a new table.
function M.push(hist, shares, tuning)
	tuning = tuning or M.TUNING
	hist = type(hist) == "table" and hist or {}
	local out = {}
	for k, v in pairs(type(shares) == "table" and shares or {}) do
		local list = {}
		for _, x in ipairs(type(hist[k]) == "table" and hist[k] or {}) do list[#list + 1] = tonumber(x) or 0 end
		list[#list + 1] = tonumber(v) or 0
		while #list > tuning.months do table.remove(list, 1) end
		out[k] = list
	end
	return out
end

-- Whether one type's readings count as steadily delivered.
function M.stable(list, tuning)
	tuning = tuning or M.TUNING
	if type(list) ~= "table" or #list < tuning.months then return false end
	local sum = 0
	for i = #list - tuning.months + 1, #list do
		local v = tonumber(list[i]) or 0
		if v <= 0 then return false end
		sum = sum + v
	end
	return sum / tuning.months >= tuning.minShare - 1e-9
end

-- have (steadily delivered), need (demanded) and the keys of the types not
-- steadily delivered, sorted by their latest share (the least served
-- first), then key
function M.count(hist, tuning)
	local have, need, missing = 0, 0, {}
	for k, list in pairs(type(hist) == "table" and hist or {}) do
		need = need + 1
		if M.stable(list, tuning) then have = have + 1 else missing[#missing + 1] = k end
	end
	local function last(k)
		local l = hist[k]
		return tonumber(l[#l]) or 0
	end
	table.sort(missing, function(a, b)
		if last(a) ~= last(b) then return last(a) < last(b) end
		return a < b
	end)
	return have, need, missing
end

-- x1 .. maxMultiplier in proportion to have / need; x1 below fromLevel,
-- with nothing demanded, or without a level
function M.multiplier(level, have, need, tuning)
	tuning = tuning or M.TUNING
	level, have, need = tonumber(level), tonumber(have) or 0, tonumber(need) or 0
	if not level or level < tuning.fromLevel or need <= 0 then return 1 end
	local x = math.max(0, math.min(1, have / need))
	return 1 + (tuning.maxMultiplier - 1) * x
end

------------------------------------------------------------------------
-- combined with passenger_speed_xp
------------------------------------------------------------------------

-- What prosperity adds to a town's experience multiplier (0 = nothing),
-- from prosperity_xp's saved slice. The two bonuses add up, they do not
-- multiply (D-20261116-63): x1.5 speed and x1.5 prosperity give x2.0.
function M.extra(slice, town)
	if type(slice) ~= "table" or type(slice.towns) ~= "table" then return 0 end
	local t = slice.towns[tostring(town)]
	local m = type(t) == "table" and tonumber(t.mult) or nil
	if not m or m <= 1 then return 0 end
	return m - 1
end

-- speed's multiplier of one class with prosperity's extra added
function M.combine(speedMult, extra)
	return (tonumber(speedMult) or 1) + math.max(0, tonumber(extra) or 0)
end

return M
