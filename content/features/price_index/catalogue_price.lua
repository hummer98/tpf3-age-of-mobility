-- The catalogue prices of price_index: what vehicles cost to buy
-- (D-20261116-54) and to run (D-20261124-05) follows the price index,
-- written into the resources the engine prices from. The shop, the
-- payment, the residual value and the sale price then agree; no
-- maintenance-contract bill for a difference.
-- Tracks, roads, bridges, tunnels and level crossings (D-20261116-55) are
-- not written here: their cost is read-only at run time ("cannot write to
-- read only member 'cost'", every one of 90 street and track templates, 9
-- bridges, 6 tunnels and 10 crossings, in game 2026-11-16), so their
-- builds are billed the difference after the build instead
-- (price_index.lua, 5.).
--
-- What the price probe showed in game (2026-11-16, price_probe_1):
-- - modelRep.get(id).metadata.cost written from a game script changes the
--   resource of the process: every worker and the GUI see the new value,
--   and a purchase through the GUI paid it (96882 -> 193764, spent 193764;
--   the shop, getDepreciatedValue and the sale price followed).
-- - Each load reads the resources again: the price is nominal right after
--   a load (with vanilla's difficulty scales already in: post_run_util
--   applyCostScale runs at postRunFn).
-- - Every worker has its own Lua state, so a nominal remembered in one is
--   not seen by the others, and a worker that took a written price for the
--   nominal would scale it twice.
-- Hence what a load's resources carry is kept in the feature's state, per
-- kind, as { stamp = the load's id (core/load_marker.lua), factor = the
-- index last written }: a stamp other than this load's means the resources
-- are as loaded (nominal); this load's stamp means they are nominal x
-- factor, and the nominal is the value read divided by it. Writes are
-- absolute (nominal x index), never "x the change", so writing again with
-- the same index changes nothing. No per-resource table in the state: the
-- state is copied on every get, and there are hundreds of models.
--
-- The kinds and their fields (vehicle: the one vanilla's applyCostScale
-- scales with the difficulty, post_run_util.tl):
-- - vehicle: modelRep, models with metadata.transportVehicle,
--   metadata.cost. price -1 leaves the price to the engine, which
--   multiplies priceScale in (model_metadata_util.addCostMetadata fills
--   price from the running cost x 6 x priceScale at load, so a -1 left at
--   run time is a model that step skipped); vanilla multiplies priceScale
--   then and price otherwise, and so does this. A price of 0 (free) or
--   another negative value is left alone.
-- - running: modelRep, the same models, metadata.maintenance.runningCosts
--   (D-20261124-05: what a vehicle costs to run a year follows the index
--   like what it costs to buy, so the shop, the vehicle window and the
--   payment agree; bill.lua no longer surcharges the running cost row).
--   Written in game 2026-11-24 (16,147 -> 32,294): the GUI saw it,
--   getRunningCost gave it and the month's bill doubled; a load reads the
--   nominal again. Vanilla fills runningCosts at load (addCostMetadata,
--   round(...) when it is -1) and ship_rework sets it there too (a
--   loadModel modifier), so what this reads at run time as the nominal is
--   theirs, and the index goes on it once. 0 (free) and a negative value
--   (-1 left by a model that step skipped) are left alone.
-- Station modules (moduleRep) are not among them: stations are buildings,
-- priced by the year table (price_index.lua, 2.).
local M = {}

local function round(v) return math.floor(v + 0.5) end

local function factorOf(applied)
	applied = tonumber(applied) or 1
	if applied <= 0 then applied = 1 end
	return applied
end

-- A vehicle model's cost as loaded, from the cost read now ({ price,
-- priceScale }) and the factor the resources carry (1: as loaded).
-- { field = "price" | "priceScale", value } or nil for a cost this does
-- not touch.
function M.nominalOf(cost, applied)
	if cost == nil then return nil end
	applied = factorOf(applied)
	local p = tonumber(cost.price)
	if p == nil then return nil end
	if p > 0 then
		-- the written price is round(nominal x factor); with factor >= 1
		-- dividing and rounding gives the integer nominal back exactly
		return { field = "price", value = applied == 1 and p or round(p / applied) }
	end
	if p == -1 then
		return { field = "priceScale", value = (tonumber(cost.priceScale) or 1) / applied }
	end
	return nil
end

-- A vehicle model's running costs as loaded ({ field = "runningCosts",
-- value } or nil for one this does not touch), from runningCosts read now
-- and the factor the resources carry. The same arithmetic as the price.
function M.runningNominalOf(maint, applied)
	if maint == nil then return nil end
	applied = factorOf(applied)
	local r = tonumber(maint.runningCosts)
	if r == nil or r <= 0 then return nil end
	return { field = "runningCosts", value = applied == 1 and r or round(r / applied) }
end

-- The kinds in log order. rep: the api.res repository; holder(obj): the
-- object carrying the fields (nil: not this kind's); read(holder): the
-- fields nominalOf needs, copied out of the engine object; integer: the
-- fields the engine keeps as integers.
M.KINDS = { "vehicle", "running" }
M.SPEC = {
	vehicle = {
		rep = "modelRep", label = "vehicle models",
		holder = function(obj)
			local md = obj.metadata
			if md == nil or md.transportVehicle == nil then return nil end
			return md.cost
		end,
		read = function(h) return { price = h.price, priceScale = h.priceScale } end,
		nominalOf = M.nominalOf,
		integer = { price = true },
	},
	running = {
		rep = "modelRep", label = "vehicle running costs",
		holder = function(obj)
			local md = obj.metadata
			if md == nil or md.transportVehicle == nil then return nil end
			return md.maintenance
		end,
		read = function(h) return { runningCosts = h.runningCosts } end,
		nominalOf = M.runningNominalOf,
		integer = { runningCosts = true },
	},
}

-- Two index values as equal: the state may hand a number back not quite
-- bit for bit, and a miss would rewrite everything every few seconds
function M.same(a, b)
	a, b = tonumber(a), tonumber(b)
	if a == nil or b == nil then return false end
	return math.abs(a - b) <= 1e-9 * math.max(math.abs(a), math.abs(b), 1)
end

-- The value to write for a nominal at the index P (an integer where the
-- engine keeps one).
function M.target(spec, nominal, P)
	if spec.integer[nominal.field] then return round(nominal.value * P) end
	return nominal.value * P
end

-- The ids of the kind's resources, sorted; getAll is copied before
-- anything is asked of the engine.
local function idsOf(rep, spec, includeInvisible)
	local ok, ids = pcall(function()
		local all
		if includeInvisible then
			local okAll, a = pcall(rep.getAll, true)
			if okAll and type(a) == "table" then all = a end
		end
		if all == nil then all = rep.getAll() end
		-- a userdata map: pairs raises in 5.2 and walks nothing in LuaJIT
		if type(all) ~= "table" then error("getAll gave a " .. type(all), 0) end
		local out = {}
		for id in pairs(all) do out[#out + 1] = id end
		return out
	end)
	if not ok then return nil, "getAll failed: " .. tostring(ids) end
	table.sort(ids, function(a, b)
		if type(a) == "number" and type(b) == "number" then return a < b end
		return tostring(a) < tostring(b)
	end)
	local out = {}
	for _, id in ipairs(ids) do
		local okH, h = pcall(function() return spec.holder(rep.get(id)) end)
		if okH and h ~= nil then out[#out + 1] = id end
	end
	return out
end

-- The ids of a kind's resources, nil + why when none can be listed.
-- Invisible ones count too: one made visible later would otherwise carry
-- the nominal while the state says the factor. getAll(true) is not how
-- vanilla calls it (post_run_util passes nothing), so an empty list is
-- tried again without the argument.
function M.ids(rep, kind)
	local spec = M.SPEC[kind]
	if rep == nil then return nil, "no " .. spec.rep .. " here" end
	local out, why = idsOf(rep, spec, true)
	if out and #out > 0 then return out end
	local out2, why2 = idsOf(rep, spec, false)
	if out2 and #out2 > 0 then return out2 end
	if out == nil and out2 == nil then return nil, why or why2 end
	return nil, "none among them"
end

-- Writes nominal x P to every resource of ids, the resources carrying
-- applied now, except those in carry ({ [tostring(id)] = the factor that
-- one carries }: the ones a write missed before). Returns { written,
-- byScale, left, failed, firstErr, carry, sample = { id, field, nominal,
-- now } } (sample: the first one written, for vehicles one with a price if
-- any, for the log; carry: the ones this write missed, with the factor
-- they still carry, nil when none, so the next write reads their nominal
-- back right).
function M.apply(rep, kind, ids, applied, P, carry)
	local spec = M.SPEC[kind]
	local r = { written = 0, byScale = 0, left = 0, failed = 0 }
	carry = type(carry) == "table" and carry or {}
	for _, id in ipairs(ids) do
		local key = tostring(id)
		local has = tonumber(carry[key]) or applied
		local ok, res = pcall(function()
			local h = spec.holder(rep.get(id))
			local nom = h ~= nil and spec.nominalOf(spec.read(h), has) or nil
			if nom == nil then return nil end
			local v = M.target(spec, nom, P)
			h[nom.field] = v
			return { field = nom.field, nominal = nom.value, now = v }
		end)
		if not ok then
			r.failed = r.failed + 1
			r.firstErr = r.firstErr or tostring(res)
			-- not written: it keeps what it had
			if not M.same(has, P) then
				r.carry = r.carry or {}
				r.carry[key] = has
			end
		elseif res == nil then
			r.left = r.left + 1
		else
			r.written = r.written + 1
			if res.field == "priceScale" then r.byScale = r.byScale + 1 end
			-- the sample must differ from its nominal, or it cannot tell a
			-- write that survived a load (a road's integer cost often rounds
			-- back to itself at an early index); then a model with its own
			-- price shows the index best
			res.score = (M.same(res.now, res.nominal) and 0 or 2) + (res.field == "priceScale" and 0 or 1)
			if r.sample == nil or res.score > r.sample.score then
				res.id = id
				r.sample = res
			end
		end
	end
	if r.sample then r.sample.score = nil end
	return r
end

-- Whether the resources still carry an earlier write although the load
-- stamp is new (a load that did not read them again): the resource of
-- sample ({ id, name, field, nominal, now }, kept from the last write)
-- still holds the written value, which is not its nominal. Only a guard,
-- and only for the same save loaded again: another save's state has
-- another sample value. The resources are read again at each load as far
-- as the price probe saw, and vanilla's applyCostScale at each postRunFn
-- would pile up its difficulty scale otherwise.
function M.stillWritten(rep, kind, sample)
	local spec = M.SPEC[kind]
	if type(sample) ~= "table" or rep == nil or spec == nil then return false end
	if M.same(sample.now, sample.nominal) then return false end
	local ok, v = pcall(function()
		if sample.name ~= nil and tostring(rep.getName(sample.id)) ~= tostring(sample.name) then return nil end
		return spec.holder(rep.get(sample.id))[sample.field]
	end)
	return ok and v ~= nil and M.same(v, sample.now)
end

return M
