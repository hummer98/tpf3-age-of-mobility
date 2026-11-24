-- Features taken out of the mod that wrote something into the save. A save
-- made while one was on still lists it in core.on, but the feature list no
-- longer has it, so its onDisable would never run and what it wrote would
-- stay for good. The core runs these undo hooks once for such a save (see
-- bookkeeping in core/dispatch.lua), then drops the feature's slice.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local logs = require "hummer_age_of_mobility::/core/log.lua"

local M = {}

-- Sending the event without a sensitivity stores nil for this one rating,
-- so the difficulty value applies again (towns.script.tl).
-- resetTownRatingSensitivity is not used: it drops the town's whole table,
-- other ratings' sensitivities (exposure_pollution_rating's) with it.
local function restore(town, rating)
	return pcall(function()
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "Towns", "setTownRatingSensitivity",
			{ townEntity = town, rating = rating, sensitivity = nil }))
	end)
end

-- onDisable of a feature that set rating's sensitivity to 0 per town and
-- recorded each town in s.towns. On success it logs one line: success is
-- otherwise silent, and only this line tells that an old save's towns got
-- their difficulty value back (it runs once per save, then the slice goes).
-- s.restored carries the count across the core's retries. "Restored" is
-- "the command was queued": the engine runs it later, unseen from here.
local function townRatingUndo(id, rating)
	return function(ctx)
		-- a slice that is not a table (a broken save) has nothing to undo
		local s = ctx.state:get()
		local towns = type(s) == "table" and type(s.towns) == "table" and s.towns or {}
		local restored = type(s) == "table" and tonumber(s.restored) or 0
		local failed, firstErr = 0, nil
		for key in pairs(towns) do
			local town = tonumber(key)
			if town == nil or not engine.exists(town) then
				towns[key] = nil
			else
				local ok, err = restore(town, rating)
				if ok then
					towns[key] = nil
					restored = restored + 1
				else
					failed = failed + 1
					firstErr = firstErr or err
				end
			end
		end
		ctx.state:set({ towns = towns, restored = restored })
		if failed > 0 then
			-- the core retries; restored towns are already out
			error(failed .. " towns not restored: " .. tostring(firstErr))
		end
		logs.say("retired " .. id .. ": " .. restored .. " towns restored")
	end
end

M.list = {
	-- delivery_rating_off (removed 2026-11-17, decision D-20261117-08: the
	-- vanilla late-delivery rating is left alone)
	{
		id = "delivery_rating_off",
		gameScript = { stateVersion = 1, onDisable = townRatingUndo("delivery_rating_off", "cargo_delivery") },
	},
	-- people_happiness_off (removed 2026-11-17, decision D-20261117-24: the
	-- vanilla resident happiness rating is left alone; passenger_speed_xp
	-- rewards fast trips, so the delay and waiting penalty need not go)
	{
		id = "people_happiness_off",
		gameScript = { stateVersion = 1, onDisable = townRatingUndo("people_happiness_off", "people_happiness") },
	},
	-- prospection_cooldown (removed 2026-11-19, decision D-20261119-07:
	-- vanilla's prospecting is gone, raw industries are attracted like the
	-- others). Its slice held bills not sent yet, the last bills sent and
	-- the odds of prospections under way; nothing of it is in the world.
	-- Bills not sent are dropped, as its own onDisable did: a prospection
	-- started a moment before the save stays free rather than billed by a
	-- feature that is gone. A prospection under way is left to vanilla's
	-- company script, which runs it on from its saved state at vanilla's
	-- chance (its permit key stays: prospection_cooldown/keys).
	{
		id = "prospection_cooldown",
		gameScript = {
			stateVersion = 1,
			onDisable = function(ctx)
				local s = ctx.state:get()
				local q = type(s) == "table" and type(s.queue) == "table" and #s.queue or 0
				ctx.state:set({})
				logs.say("retired prospection_cooldown: " .. q .. " bills not sent dropped")
			end,
		},
	},
}

return M
