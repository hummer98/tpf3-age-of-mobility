-- Strawberries' demand handed to industry_unlock's command while that
-- feature is on (design 4.1): makeTownUpdateCargoNeedsCmd replaces a
-- town's whole needs, so strawberries' command and industry_unlock's in one
-- month would lose one of the two. Strawberries then records what it wants
-- in its own slice (s.needsEdits), and industry_unlock carries it in the
-- one command a town gets a month. No api here.
--
-- The record: s.needsEdits = { [tostring(town)] = { c = cargo id, add =
-- true | false } } (one per town: strawberries only ever adds or takes off
-- its own cargo). Strawberries drops an edit once the town's needs show it
-- (M.clearTaken), and reads its towns' needs with the edits laid over
-- (M.overlay), so it does not decide again while the command is on its way.
local M = {}

M.ID = "industry_unlock"

-- whether the demand goes through industry_unlock (ctx: strawberries')
function M.routed(ctx)
	return type(ctx) == "table" and type(ctx.isOn) == "function" and ctx.isOn(M.ID) == true
end

-- the edits of strawberries' slice (a copy from ctx.peek, or nil): always
-- a table
function M.edits(slice)
	if type(slice) ~= "table" or type(slice.needsEdits) ~= "table" then return {} end
	local out = {}
	for k, e in pairs(slice.needsEdits) do
		if type(e) == "table" and tonumber(e.c) then out[tostring(k)] = { c = tonumber(e.c), add = e.add == true } end
	end
	return out
end

-- records an edit in strawberries' slice s
function M.record(s, town, cargo, add)
	s.needsEdits = type(s.needsEdits) == "table" and s.needsEdits or {}
	s.needsEdits[tostring(town)] = { c = cargo, add = add == true }
end

local function contains(needs, id)
	for k = 1, 3 do
		for _, x in ipairs(type(needs) == "table" and type(needs[k]) == "table" and needs[k] or {}) do
			if x == id then return true end
		end
	end
	return false
end

-- whether a town's needs ({{ids}} per district) already show the edit
function M.taken(needs, e)
	if type(e) ~= "table" then return true end
	return contains(needs, e.c) == (e.add == true)
end

-- needs with the edit laid over (a copy; commercial district 2 for an add)
function M.overlay(needs, e)
	local out = {}
	for k = 1, 3 do
		out[k] = {}
		for _, id in ipairs(type(needs) == "table" and type(needs[k]) == "table" and needs[k] or {}) do
			if not (type(e) == "table" and e.add ~= true and id == e.c) then out[k][#out[k] + 1] = id end
		end
	end
	if type(e) == "table" and e.add == true and not contains(out, e.c) then out[2][#out[2] + 1] = e.c end
	return out
end

-- drops the edits the towns' needs show (needsOf(town) -> needs or nil);
-- true when something was dropped
function M.clearTaken(s, needsOf)
	if type(s.needsEdits) ~= "table" then return false end
	local changed = false
	for k, e in pairs(s.needsEdits) do
		local needs = needsOf(tonumber(k))
		if needs == nil or M.taken(needs, e) then
			s.needsEdits[k] = nil
			changed = true
		end
	end
	if next(s.needsEdits) == nil then s.needsEdits = nil end
	return changed
end

return M
