-- Placing the heritage train's display: which displays stand on the map,
-- which a build proposal would add, and whether one more may be built.
-- Reads of the game only, each one guarded; nothing is sent.
--
-- One display a game: the build menu's item is greyed but while one is due
-- (place_tool.lua), but between the click and the greyed item there are a
-- few frames, and another tool may copy a building. So every proposal with a
-- display in it is asked about (M.answer), as vanilla's company script
-- answers for its permits (company.script.tl 558).
local choice = require "hummer_age_of_mobility::/features/heritage_train/display/choice.lua"
local recovery = require "hummer_age_of_mobility::/features/heritage_train/display/recovery.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"

local M = {}

M.CREATE, M.PREPARE, M.APPLY = "builder.proposalCreate", "builder.proposalPrepareForApply", "builder.proposalApply"

-- vanilla's key of a building's town_growth metadata (town_growth_metadata.tl),
-- which the display has: only such buildings are walked
local METADATA = "town_growth"
-- real seconds a click holds the next one off when its end is not heard of
M.HOLD_SECONDS = 10

-- The displays on the map, the lowest id first; nil when they cannot be
-- listed
function M.displays()
	local out = {}
	local ok = pcall(function()
		api.engine.system.streetConnectorSystem.forEachConstructionWithMetadata(METADATA, false, true, function(entity, con)
			-- called by the engine: an error must not leave it
			pcall(function()
				if recovery.ours(con.fileName) then out[#out + 1] = entity end
			end)
		end)
	end)
	if not ok then return nil end
	table.sort(out)
	return out
end

-- what the params of a building or of a proposal's say of the vehicles, as
-- plain values: { lead, car, turned }; nil without a leading vehicle
function M.vehicles(params)
	local ok, lead = pcall(function() return params[choice.LEAD] end)
	if not ok or type(lead) ~= "string" or lead == "" then return nil end
	local car = choice.vehicles(params)[2]
	return { lead = lead, car = car and car.model or nil, turned = car ~= nil and car.turned }
end

-- the same of a display that stands
function M.built(entity)
	local ok, params = pcall(function() return api.engine.getComponent(entity, api.type.ComponentType.CONSTRUCTION).params end)
	return ok and M.vehicles(params) or nil
end

local function text(v)
	if not v then return "no vehicles" end
	return v.lead .. (v.car and " + " .. v.car .. (v.turned and " (turned)" or "") or "")
end
M.text = text

-- The displays a proposal adds: { n, vehicles (the first one's, M.vehicles),
-- replaces (it takes one away too: that one is rebuilt) }; nil when there is
-- none, or it cannot be read
function M.read(proposal)
	local n, vehicles = 0, nil
	pcall(function()
		local list = proposal.toAdd_native
		for i = 1, list:size() do
			local e = list:at(i)
			if recovery.ours(e.fileName) then
				n = n + 1
				if n == 1 then
					local ok, params = pcall(function() return e.params end)
					vehicles = ok and M.vehicles(params) or nil
					if not vehicles then
						ok, params = pcall(function() return e.construction.params end)
						vehicles = ok and M.vehicles(params) or nil
					end
				end
			end
		end
	end)
	if n == 0 then return nil end
	local replaces = false
	pcall(function()
		for i = 1, #proposal.toRemove do
			if recovery.look(proposal.toRemove[i]) == "there" then replaces = true end
		end
	end)
	return { n = n, vehicles = vehicles, replaces = replaces }
end

-- of onPostBuildProposal's param ({ proposal, ... }): whether it added a
-- display, whether it took anything away
function M.changes(param)
	local ok, proposal = pcall(function() return param[1] end)
	if not ok or proposal == nil then return false, false end
	local okR, n = pcall(function() return #proposal.toRemove end)
	return M.read(proposal) ~= nil, okR and n > 0
end

------------------------------------------------------------------------
-- the GUI script's: one Lua state
------------------------------------------------------------------------

-- the clock at the click whose building is not there yet
local clickAt = nil

-- Why no display can be placed now: the key of its text; nil when one can.
-- Any click while another is under way is a second one, in the same frame
-- too: one click brings one PREPARE (measured 2026-12-28 and -29, build
-- 40464)
function M.refusal(phase)
	if phase == "placed" then return "tip_placed" end
	if phase ~= "place" then return "tip_none" end
	if clickAt then
		local now = clock.now()
		if now and now >= clickAt and now - clickAt < M.HOLD_SECONDS then return "tip_placed" end
		clickAt = nil
	end
	-- built, but the game script has not seen it yet
	local there = M.displays()
	if there and #there > 0 then return "tip_placed" end
	return nil
end

-- What the readout shows of the last proposal with a display: kept in the
-- table core/perf.lua shares over the scripts of one Lua state. Logged when
-- it is another than before, not at every move of the mouse.
-- counts: how often each event came since this Lua state began, for what a
-- click brings and whether a refused one is built all the same (apply)
local said = nil
local function none() return { create = 0, prepare = 0, prepareCritical = 0, prepareRefused = 0, apply = 0 } end
local counts = none()
local function note(found, why, name, critical)
	local kind = name == M.CREATE and "create" or name == M.APPLY and "apply" or critical and "prepareCritical" or "prepare"
	counts[kind] = counts[kind] + 1
	if name == M.PREPARE and why then counts.prepareRefused = counts.prepareRefused + 1 end
	local seen = { event = name, vehicles = found.vehicles, refused = why, counts = counts }
	perf.shared().heritageProposal = seen
	local line = text(found.vehicles) .. (why and ", refused: " .. why or "")
	if line == said then return end
	said = line
	pcall(type(log) == "table" and log.message or print, "[AgeOfMobility] heritage_train: a proposal has a display with " .. line)
end
function M.lastProposal() return perf.shared().heritageProposal end

-- The answer to a builder's event (param: { proposal, its data }); phase():
-- the feature's, words(): the texts by key; both only asked when a display is in it.
function M.answer(name, param, phase, words)
	if type(param) ~= "table" and type(param) ~= "userdata" then return nil end
	local okP, proposal, data = pcall(function() return param[1], param[2] end)
	local found = okP and M.read(proposal) or nil
	if not found then return nil end
	-- applied: it stands (M.displays sees it) or it failed
	if name == M.APPLY then
		clickAt = nil
		note(found, nil, name)
		return nil
	end
	-- One built anew is no second one, unless as two. Asked at the click too
	-- (PREPARE): a second click may come without a proposal made after the
	-- first
	local why = not found.replaces and M.refusal(phase()) or found.n > 1 and "tip_placed" or nil
	local okC, critical = pcall(function() return data.errorState.critical end)
	critical = okC and critical == true
	-- one that cannot be built starts nothing, and ends nothing either: the
	-- click before it may still be under way
	if name == M.PREPARE and not why and not critical then clickAt = clock.now() end
	note(found, why, name, critical)
	if not why then return nil end
	return { errorMessages = { [words()[why]] = true }, skipRender = true }
end

function M._reset() clickAt, said, counts = nil, nil, none() end

return M
