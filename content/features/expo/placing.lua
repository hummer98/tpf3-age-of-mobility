-- Placing a hall: why the build menu's item cannot be used, and the answer
-- to every build proposal with a hall in it (as heritage_train/placing.lua,
-- which has the reasons for the shape): between the click and the greyed
-- item there are a few frames, and another tool may copy a building. Reads
-- of the game only. The GUI script's: one Lua state.
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"
local kinds = require "hummer_age_of_mobility::/features/expo/kinds.lua"
local world = require "hummer_age_of_mobility::/features/expo/world.lua"

local M = {}

M.CREATE, M.PREPARE, M.APPLY = "builder.proposalCreate", "builder.proposalPrepareForApply", "builder.proposalApply"

-- real seconds a click holds the next one off when its end is not heard of
M.HOLD_SECONDS = 10

local OVER = { open = "tip_over", closed = "tip_over", cancelled = "tip_cancelled" }

-- the clock at the click whose building is not there yet, by kind
local clickAt = {}

-- Why no hall can be placed now, whatever the spot: the reason's text key
-- (words.lua key); nil when one can. rec: the kind's record
function M.refusal(k, rec)
	local phase = rec and rec.phase
	local there = world.halls(k)
	if phase == "open" and there and #there > 0 then return "tip_placed" end
	if OVER[phase] then return OVER[phase] end
	if phase ~= "prep" then return "tip_not_accepted" end
	if there and #there > 0 then return "tip_placed" end
	local at = clickAt[k.id]
	if at then
		local now = clock.now()
		if now and now >= at and now - at < M.HOLD_SECONDS then return "tip_placed" end
		clickAt[k.id] = nil
	end
	return nil
end

-- The halls a proposal adds: { kind, n, town (the one the first would count
-- for), replaces (it takes one away too: that one is rebuilt) }; nil without
-- one
function M.read(proposal)
	local found
	pcall(function()
		local list = proposal.toAdd_native
		for i = 1, list:size() do
			local e = list:at(i)
			local k = kinds.ofFile(e.fileName)
			if k and not found then
				found = { kind = k, n = 1, town = world.closestTown(e.transf), replaces = false }
			elseif k and k == found.kind then
				found.n = found.n + 1
			end
		end
	end)
	if not found then return nil end
	pcall(function()
		for i = 1, #proposal.toRemove do
			if world.look(found.kind, proposal.toRemove[i]) == "there" then found.replaces = true end
		end
	end)
	return found
end

-- What the readout shows of the last proposal with a hall, kept in the table
-- core/perf.lua shares over the scripts of one Lua state. counts: how often
-- each event came, and how often one was refused
local counts = {}
local function note(found, name, why, critical)
	counts[name] = (counts[name] or 0) + 1
	if why then counts.refused = (counts.refused or 0) + 1 end
	perf.shared().expoProposal = { kind = found.kind.id, town = found.town, event = name, refused = why, critical = critical, counts = counts }
end
function M.lastProposal() return perf.shared().expoProposal end

-- The answer to a builder's event (param: { proposal, its data }). recOf(k):
-- the kind's record; text(k, key, town): the reason in words; both only
-- asked when a hall is in it
function M.answer(name, param, recOf, text)
	if type(param) ~= "table" and type(param) ~= "userdata" then return nil end
	local okP, proposal, data = pcall(function() return param[1], param[2] end)
	local found = okP and M.read(proposal) or nil
	if not found then return nil end
	local k = found.kind
	if name == M.APPLY then
		clickAt[k.id] = nil
		note(found, name)
		return nil
	end
	local rec, why = recOf(k), nil
	if found.n > 1 then
		why = "tip_placed"
	elseif not found.replaces then
		why = M.refusal(k, rec)
		-- (a place that cannot be told is let through: the hall would then
		-- not count, which its row shows)
		if not why and found.town ~= nil and found.town ~= rec.town then why = "tip_wrong_town" end
	end
	local okC, critical = pcall(function() return data.errorState.critical end)
	critical = okC and critical == true
	if name == M.PREPARE and not why and not critical then clickAt[k.id] = clock.now() end
	note(found, name, why, critical)
	if not why then return nil end
	-- The wrong spot stays drawn, in red, for the player to move it on; where
	-- none can be built at all nothing is drawn
	return { errorMessages = { [text(k, why, rec and rec.townName)] = true }, skipRender = why ~= "tip_wrong_town" }
end

function M._reset() clickAt, counts = {}, {} end

return M
