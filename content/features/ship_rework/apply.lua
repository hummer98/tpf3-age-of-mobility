-- Ship rework: the loadModel modifier (D-20261123-20). For every water
-- vehicle, vanilla's, the official mods' and other mods' alike, in this
-- order:
--   1. stats.apply   capacities, speed, loadSpeed, availability
--                    (table.lua's ships only)
--   2. cargo.apply   what the ship may carry (table.lua's ships only),
--                    then notes.apply: the description of a ship whose
--                    role changed
--   3. cost          runningCostScale from cost.lua, on the values after 1-2;
--                    a ship not in the table keeps its author's scale as a
--                    factor (author's x ours), a listed one has none
--   4. recost        runningCosts set to -1, and the price too for a listed
--                    ship, and base's addCostMetadata called again, so they
--                    follow the new capacity, speed and scale. A ship not in
--                    the table keeps its author's price: nothing of what is
--                    priced (capacity, speed) changed, and an author may
--                    have set the price by hand
-- (unlisted ships: aom-design's answers of 2026-11-23 to the
-- specification's open points)
-- Why 4: base prices the models before the mods' modifiers run, so a scale
-- written by a modifier alone changes nothing; with the two reset to -1,
-- base's own function prices the ship again. Measured 2026-11-23 with
-- aom-probe's ship probe, crash_dump/logs/stdout-20261123T025954Z.txt (an
-- earlier copy of the same run, stdout-20261123T015623Z.txt, has rotated
-- out): its copy "B3 shipprobe_b3_recost_half (mod+cost)" of
-- votrans_universal, whose loadModel halved the speed and called base's
-- addCostMetadata after the reset, logged "load changes: waterVehicle.
-- topSpeed 9.1667 -> 4.5833; priced again with the base's addCostMetadata
-- (::/base/model_metadata_util.lua)" and in the game's repository
-- (postRun) "price 362100 ... runningCosts 60350", base's formula for the
-- new speed (also aom_e2e_20261121/r12/fleet.txt line 11: price 362100 in
-- the store). Its twin with the speed written in the .mdl file itself
-- (shipprobe_b3_speed_half) gave the same; the one changed by a modifier
-- without the reset (shipprobe_b3_modspeed_half) kept 724206 and 120701.
-- base's model_metadata_util: price = round(mc x 6 x priceScale)
-- when price < 0, runningCosts = round(mc x runningCostScale) when
-- runningCosts < 0. priceScale is left as it is.
local tbl = require "hummer_age_of_mobility::/features/ship_rework/table.lua"
local cost = require "hummer_age_of_mobility::/features/ship_rework/cost.lua"
local stats = require "hummer_age_of_mobility::/features/ship_rework/stats.lua"
local cargo = require "hummer_age_of_mobility::/features/ship_rework/cargo.lua"
local notes = require "hummer_age_of_mobility::/features/ship_rework/notes.lua"
local lifespansModel = require "hummer_age_of_mobility::/features/vehicle_lifespans/model.lua"

local M = {}

-- "/base/..." is how base names it from inside the base; from a mod "/" may
-- mean the mod's own folder, so the namespaced name goes first
M.BASE_MODULES = { "::/base/model_metadata_util.lua", "/base/model_metadata_util.lua" }

-- per Lua state: base's module once found, or why it was not
local baseModule, baseWhy = nil, nil

-- base's model_metadata_util, or nil and why not
function M.base()
	if baseModule then return baseModule end
	if baseWhy then return nil, baseWhy end
	local why = {}
	for _, name in ipairs(M.BASE_MODULES) do
		local ok, r = pcall(require, name)
		if ok and type(r) == "table" and type(r.addCostMetadata) == "function" then
			baseModule = r
			return r
		end
		why[#why + 1] = name .. ": " .. (ok and "no addCostMetadata" or tostring(r))
	end
	baseWhy = table.concat(why, "; ")
	return nil, baseWhy
end

-- forget the module (tests, which hand in a fake one)
function M.resetBase()
	baseModule, baseWhy = nil, nil
end

-- per ctx (one per install and Lua state): files already logged, whether
-- the missing base module was logged, and per file the scale this
-- modifier wrote on an unlisted ship with the author's under it; weak
local logged = setmetatable({}, { __mode = "k" })

local function seen(ctx)
	local s = logged[ctx]
	if not s then
		s = { files = {}, scales = {} }
		logged[ctx] = s
	end
	return s
end

-- per maintenance table: the same record, for the very table handed in
-- again (by another install, too); weak
local wroteOn = setmetatable({}, { __mode = "k" })

-- the author's scale of an unlisted ship, its scale being what it is now:
-- a second pass on data this modifier already wrote finds its own value
-- there and takes the author's from the record, so author x ours is not
-- multiplied by ours again (2 -> 4 for hovercraft_ap1_88's like). Kept
-- here rather than under a private key in the data, which the game would
-- read as a field of the model.
local function authorScaleOf(s, key, maint, now)
	local rec = wroteOn[maint] or s.scales[key]
	-- near, not equal: the game keeps the values as float32 (a topSpeed of
	-- 4.5833 came back as 4.583300113678 in aom-probe's log), so data that
	-- went through the engine and back may differ in the last digits
	if rec and type(now) == "number" and type(rec.written) == "number"
			and math.abs(now - rec.written) <= 1e-6 * math.max(1, math.abs(rec.written)) then
		return rec.author
	end
	return type(now) == "number" and now or nil
end

-- two runningCostScales alike as base reads them (none is 1); km/h read
-- back from m/s leaves the formula a hair off 1 (30 / 3.6 x 3.6)
local function sameScale(a, b)
	if a == nil then a = 1 end
	if b == nil then b = 1 end
	if type(a) ~= "number" or type(b) ~= "number" then return a == b end
	return math.abs(a - b) <= 1e-9
end

local function num(v)
	if type(v) ~= "number" then return tostring(v) end
	if v == math.floor(v) then return string.format("%d", v) end
	return string.format("%.3f", v)
end

-- what the log line compares, read from the data as it stands
local function snapshot(data)
	local md = data.metadata
	local tv = md.transportVehicle
	local c = type(md.cost) == "table" and md.cost or {}
	local m = type(md.maintenance) == "table" and md.maintenance or {}
	local kmh = cost.topSpeedKmh(md)
	return {
		capacity = cost.shownCapacity(tv),
		kmh = kmh and math.floor(kmh * 10 + 0.5) / 10 or nil,
		loadSpeed = tv.loadSpeed,
		price = c.price,
		runningCosts = m.runningCosts,
		scale = m.runningCostScale,
	}
end

local function pair(name, a, b)
	if a == b then return name .. " " .. num(a) end
	return name .. " " .. num(a) .. " -> " .. num(b)
end

-- one part (stats, cargo) in a pcall: an error there must not skip the
-- pricing, which has to follow whatever the part changed before it failed
local function step(name, fn, fileName, data, row, ctx, all)
	local ok, changes = pcall(fn, fileName, data, row, ctx)
	if not ok then
		all[#all + 1] = name .. " failed: " .. tostring(changes)
		return false
	end
	for _, c in ipairs(type(changes) == "table" and changes or {}) do all[#all + 1] = tostring(c) end
	return true
end

-- 4: price the ship again with base's function; keepPrice leaves the price
-- as it is (only the running costs are worked out again). True when it gave
-- a price and running costs; otherwise the three values are put back as
-- they were (a -1 left behind would reach the game unpriced) and the reason
-- returned.
local function recost(fileName, data, base, keepPrice)
	local md = data.metadata
	if not keepPrice then md.cost.price = -1 end
	md.maintenance.runningCosts = -1
	local ok, err = pcall(base.addCostMetadata, fileName, data)
	if not ok then return false, "addCostMetadata failed: " .. tostring(err) end
	local p, r = tonumber(md.cost.price), tonumber(md.maintenance.runningCosts)
	if not (p and p >= 0 and r and r >= 0) then
		return false, "addCostMetadata left price " .. tostring(md.cost.price) .. ", runningCosts " .. tostring(md.maintenance.runningCosts)
	end
	return true
end

-- the loadModel modifier; returns data
function M.loadModel(fileName, data, ctx)
	local md = type(data) == "table" and data.metadata or nil
	if type(md) ~= "table" or type(md.waterVehicle) ~= "table" or type(md.transportVehicle) ~= "table" then return data end
	-- base's addCostMetadata prices nothing without both tables; a water
	-- model without them is no ship for sale, left alone
	if type(md.cost) ~= "table" or type(md.maintenance) ~= "table" then return data end
	-- base's stand-ins for a missing model are left alone (as
	-- vehicle_lifespans and vehicle_emissions do)
	if lifespansModel.isPlaceholder(fileName) then return data end
	local s = seen(ctx)
	-- without base's function nothing could be priced again: the ship stays
	-- as it was, all of it (new capacities at the old price would be wrong)
	local base, why = M.base()
	if not base then
		if not s.noBase then
			s.noBase = true
			ctx.log.warn("base's model_metadata_util not found (" .. tostring(why) .. "): ships left as they are (first: " .. tostring(fileName) .. ")")
		end
		return data
	end
	local before = snapshot(data)
	local oldPrice, oldRunning, oldScale = md.cost.price, md.maintenance.runningCosts, md.maintenance.runningCostScale
	local row = tbl.rowOf(fileName)
	local key = tostring(fileName)
	local changes = {}
	-- 1, 2 (both change table.lua's ships only)
	local statsOk = step("stats", stats.apply, fileName, data, row, ctx, changes)
	local cargoOk = step("cargo", cargo.apply, fileName, data, row, ctx, changes)
	local partsOk = statsOk and cargoOk
	-- the description says what the ship's role became (notes.lua). Each
	-- sentence needs the part that makes it true (notes.NEEDS): what a ship
	-- carries needs cargo, the speed in port needs stats. So a failed stats
	-- leaves the container ships' "goods only" in place, and a failed cargo
	-- the general ships' "slow in port"
	-- wrapped: notes.apply takes done, not ctx, as its fourth argument
	local done = { stats = statsOk, cargo = cargoOk }
	partsOk = step("notes", function(f, d, r) return notes.apply(f, d, r, done) end, fileName, data, row, ctx, changes)
		and partsOk
	-- 3
	local scale, sf, zf, from = cost.ofModel(fileName, data)
	-- an unlisted ship's author may have set a scale (a dear ship, a cheap
	-- one): it stays as a factor rather than being replaced
	local authorScale = not row and authorScaleOf(s, key, md.maintenance, oldScale) or nil
	md.maintenance.runningCostScale = authorScale and authorScale * scale or scale
	-- the record of what was there before, put back on a failure: the
	-- scale goes back to it, so must the record (else the next pass would
	-- take a scale of ours for the author's)
	local prevByTable, prevByFile = wroteOn[md.maintenance], s.scales[key]
	if not row then
		local rec = { author = authorScale, written = md.maintenance.runningCostScale }
		wroteOn[md.maintenance], s.scales[key] = rec, rec
	end
	-- 4
	local ok, err = recost(fileName, data, base, not row)
	-- only the cost values go back: base's function was found, so a failure
	-- here is one model's data, not the base missing; stats' and cargo's
	-- changes stay, at the old price, and the warning says so
	if not ok then
		md.cost.price, md.maintenance.runningCosts, md.maintenance.runningCostScale = oldPrice, oldRunning, oldScale
		wroteOn[md.maintenance], s.scales[key] = prevByTable, prevByFile
	end
	if s.files[key] then return data end
	local after = snapshot(data)
	-- an unlisted ship that came out as it was (slow, small, its author's
	-- running costs already the formula's) is no news: logged only when a
	-- value changed, a part said something, or something went wrong
	local same = before.capacity == after.capacity and before.kmh == after.kmh and before.loadSpeed == after.loadSpeed
		and sameScale(before.scale, after.scale) and before.price == after.price
		and before.runningCosts == after.runningCosts
	if ok and partsOk and not row and same and #changes == 0 then return data end
	s.files[key] = true
	local kind = row and (row.official and "official" or "listed") or "unlisted"
	local line = string.format("%s (%s): %s, %s, %s, %s (speed %.2f x size %.2f%s%s), %s, %s",
		key, kind,
		pair("capacity", before.capacity, after.capacity),
		pair("km/h", before.kmh, after.kmh),
		pair("loadSpeed", before.loadSpeed, after.loadSpeed),
		pair("runningCostScale", before.scale, after.scale),
		sf, zf, authorScale and string.format(" x author's %.3f", authorScale) or "",
		from.planing and ", planing" or (from.passengersOnly and ", passengers only" or ""),
		pair("price", before.price, after.price),
		pair("runningCosts", before.runningCosts, after.runningCosts))
	if #changes > 0 then line = line .. "; " .. table.concat(changes, ", ") end
	if ok and partsOk then ctx.log.info(line)
	elseif ok then ctx.log.warn(line)
	else ctx.log.warn(line .. "; NOT priced again, cost values put back: " .. tostring(err)) end
	-- another mod's ship whose running costs come out free or ten times what
	-- its author had: the formula may not fit it, so it is named for a look
	-- (aom-design asked to hear of such ships). The 10x includes a ship its
	-- author had at 0 that now costs something.
	if ok and not row then
		local new, old = tonumber(md.maintenance.runningCosts), tonumber(oldRunning)
		if new ~= old and (new == 0 or (old and old >= 0 and new >= 10 * old)) then
			ctx.log.warn(key .. " (unlisted): runningCosts " .. num(old) .. " -> " .. num(new)
				.. ", check this ship (0, or 10x or more)")
		end
	end
	return data
end

return M
