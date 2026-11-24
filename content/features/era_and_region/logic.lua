-- The game script work of era_and_region, apart from the feature file so
-- the tests can reach it (a feature file may only return the known fields).
local region = require "hummer_age_of_mobility::/features/era_and_region/region.lua"
local texts = require "hummer_age_of_mobility::/features/era_and_region/texts.lua"
local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"

local M = {}

M.NOTICE_TYPE = "hummer_age_of_mobility::/features/era_and_region/notice.script"
-- game ms a notice stays in the popup area (it stays in the log after);
-- the base game's notification_util.defaultAutoDismissDurationMs
M.NOTICE_SHOW_MS = 60000
-- game ms between two looks at the state in one worker: the year changes
-- once a game year, and each look copies the whole saved table
M.CHECK_EVERY_MS = 1000

-- Per worker, only to skip work: the game time of the last look. A load (or
-- another worker) is caught because the time then jumps back, jumps ahead
-- past the window, or this is still empty.
local lastLook = nil
-- the kinds of "unreadable" already logged in this worker (raised, shape,
-- ...): one line each, so an early "not ready" does not hide the shape
local waitLogged = {}

-- true when update should look at the state now (and remembers now)
function M.due(now)
	if now ~= nil and lastLook ~= nil and now >= lastLook and now - lastLook < M.CHECK_EVERY_MS then return false end
	lastLook = now
	return true
end

function M.resetCache() lastLook, waitLogged = nil, {} end

function M.year()
	if not (api and api.engine and api.engine.util and api.engine.util.getYear) then return nil end
	local ok, y = pcall(api.engine.util.getYear)
	return ok and tonumber(y) or nil
end

-- the "notices" setting as one of "window", "off", "both",
-- "notification"; the booleans of the old Show / Hide switch (a ctx made by
-- hand) read as "window" and "off"
function M.noticeMode(options)
	local v
	if type(options) == "table" then v = options.notices end
	if v == false or v == "off" then return "off" end
	if v == "both" or v == "notification" then return v end
	return "window"
end

-- params.param: a key per notice, as vanilla's own notifications carry one.
-- Vanilla only hands params back to notice.script; UI Overhaul's
-- notification ridge groups by type + param, so without it every decade
-- and region notice would stack under one icon.
function M.groupParam(params)
	if params.kind == "era" then return "era" .. tostring(params.decade) end
	if params.kind == "change" then return "change:" .. tostring(params.to) end
	return tostring(params.kind)
end

function M.notify(ctx, params)
	params.param = M.groupParam(params)
	local ok, err = pcall(function()
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "Notifications", "add", {
			type = M.NOTICE_TYPE,
			params = params,
			autoDismissDuration = M.NOTICE_SHOW_MS,
		}))
	end)
	-- the log line is the fallback when the notification cannot be sent;
	-- one line per notice (a few per game decade)
	ctx.log.info("notice " .. tostring(params.kind) .. " " .. tostring(params.region or params.to) ..
		(params.decade and (" " .. params.decade .. "s") or "") .. (ok and "" or (" not sent: " .. tostring(err))))
	return ok
end

-- First record, and a changed setting at a later load. s: the slice (changed
-- in place); y: the game year. Returns true when s changed.
-- nil configDict (unreadable) under "auto": try again later rather than
-- record Europe for a map that may be American.
function M.decideRegion(ctx, s, y)
	local setting = ctx.options.region or "auto"
	if region.valid(s.region) and s.setting == setting then return false end
	local cd, how, kind = region.readConfigDict()
	if setting == "auto" and cd == nil then
		-- once per worker, so "nothing happens" in game has a line to find,
		-- with what came back so the shape can be fixed from the log alone
		kind = tostring(kind)
		if not waitLogged[kind] then
			waitLogged[kind] = true
			ctx.log.warn("config dict unreadable (" .. tostring(how) .. "): region not recorded yet (auto), retrying")
		end
		return false
	end
	local r, source = region.resolve(setting, cd)
	if not region.valid(s.region) then
		s.region, s.setting, s.recordedYear = r, setting, y
		ctx.log.info("region = " .. r .. " (" .. setting .. ", " .. source .. "), recorded in " .. tostring(y) ..
			(cd and (" (dict read as " .. tostring(how) .. ")") or ""))
		-- the region explanation, once per save: the record is made only once
		if M.noticeMode(ctx.options) ~= "off" then M.notify(ctx, { kind = "region", region = r }) end
		return true
	end
	local old = s.region
	s.setting = setting
	if r == old then
		ctx.log.info("setting now " .. setting .. ", region stays " .. old)
		return true
	end
	-- Back to the region a running switch came from: keep the blend
	-- continuous by starting the reverse switch where the old one stood.
	-- To a third region: start over from the old target (the blend jumps;
	-- holding three regions is not worth it).
	local _, mixFrom, t = region.mix(s, y)
	if mixFrom == r and t < 1 then
		s.from, s.region, s.switchYear = old, r, y - (1 - t) * region.TRANSITION_YEARS
	else
		s.from, s.region, s.switchYear = old, r, y
	end
	ctx.log.info("region " .. old .. " -> " .. r .. " (" .. setting .. ", " .. source .. "), over " ..
		region.TRANSITION_YEARS .. " years from " .. tostring(y))
	M.notify(ctx, { kind = "change", from = old, to = r, year = y, years = region.TRANSITION_YEARS })
	return true
end

-- One introduction per new decade: the first look notices only when the year is
-- a round one (a game started in 1900 gets the 1900s), later any decade
-- above the last one, so a skipped year (1909 -> 1911) still gets exactly
-- one notice and a reload in 1910 none.
function M.checkDecade(ctx, s, y)
	-- no region yet (name list unreadable so far): the notice would name
	-- the wrong one, so the decade waits with the record
	if not region.valid(s.region) then return false end
	local d = region.decade(y)
	if not d then return false end
	local last = tonumber(s.decade)
	if last ~= nil and d <= last then return false end
	s.decade = d
	-- outside the written decades nothing is shown: the 2030s text again
	-- in the 2040s would be wrong, not merely old
	local due = (last ~= nil or y % 10 == 0) and d >= texts.FIRST_DECADE and d <= texts.LAST_DECADE
	if due then
		local mode = M.noticeMode(ctx.options)
		-- without the window (aom_window off) a window intro would be shown
		-- nowhere: it goes out as a notification instead
		if ctx.isOn and ctx.isOn("aom_window") ~= true and (mode == "window" or mode == "both") then mode = "notification" end
		local r = region.current(s)
		-- an older decade left unread must not open the window after the
		-- player chose notifications or nothing
		s.pending = nil
		-- for the AoM window (aom_window): the newest decade not yet shown;
		-- the window keeps what it has shown in its own slice, so a load
		-- does not open it twice
		if mode == "window" or mode == "both" then s.pending = { decade = d, region = r } end
		if mode == "both" or mode == "notification" then
			-- transit_subsidy's line only while it pays, at its setting's
			-- factor (sent along: the notice's GUI side reads no settings)
			local subsidy = false
			if ctx.isOn and ctx.isOn("transit_subsidy") == true then
				local o = ctx.optionsOf and ctx.optionsOf("transit_subsidy") or nil
				subsidy = type(o) == "table" and tonumber(o.mult) or 1
			end
			-- the expected speed lines only while passenger_speed_xp rates
			-- with them (off or not in the index: nothing to announce)
			local speeds = not ctx.isOn or ctx.isOn("passenger_speed_xp") == true
			-- the emission steps only while vehicle_emissions sets them
			local emissions = not ctx.isOn or ctx.isOn("vehicle_emissions") == true
			-- express_fare's threshold lines likewise, only while it rates
			local express = ctx.isOn and ctx.isOn("express_fare") == true or false
			-- the pollution sensitivity line only while
			-- exposure_pollution_rating rates with the table, the pollution
			-- control lines only while a measure can be fitted
			-- (industry_upgrades builds it in only with emission_factors on)
			local sensitivity = ctx.isOn and ctx.isOn("exposure_pollution_rating") == true or false
			local controls = ctx.isOn and ctx.isOn("industry_upgrades") == true and ctx.isOn("emission_factors") == true or false
			-- the boost's levels in the same lines (no emission_factors
			-- needed), the clean building line while those features add them
			local boosts = ctx.isOn and ctx.isOn("industry_upgrades") == true or false
			local cleanMaintenance = ctx.isOn and ctx.isOn("clean_maintenance") == true or false
			local cleanDepot = ctx.isOn and ctx.isOn("clean_depot") == true or false
			-- the factor as set when sent: the notice's GUI side may draw
			-- where the game API is restricted
			-- (the one express_fare rated with, else the setting)
			local coef = nil
			if express then
				local es = ctx.peek and ctx.peek("express_fare")
				coef = type(es) == "table" and type(es.th) == "table" and tonumber(es.th.coef) or nil
				if not coef then
					local ok, ef = pcall(require, "hummer_age_of_mobility::/features/express_fare/model.lua")
					coef = ok and type(ef) == "table" and ef.currentCoef() or nil
				end
			end
			-- the inflation setting as the indices read it, in the save's
			-- first introduction only and while price_index applies them
			-- (texts.inflationLines; 0: unreadable, told as normal)
			local inflation = nil
			if ctx.isOn and ctx.isOn("price_index") == true and d == texts.inflationDecade(s.recordedYear) then
				inflation = priceIndex.currentRates().level or 0
			end
			-- the save's first introduction states the express threshold even
			-- where it does not change (under its floor it changes late)
			local expressFirst = express and d == texts.inflationDecade(s.recordedYear) or nil
			M.notify(ctx, { kind = "era", region = r, decade = d, speeds = speeds, emissions = emissions,
				sensitivity = sensitivity, controls = controls, boosts = boosts, cleanMaintenance = cleanMaintenance,
				cleanDepot = cleanDepot, express = express, expressCoef = coef, expressFirst = expressFirst,
				subsidy = subsidy, inflation = inflation })
		end
	end
	return true
end

-- the transition is over: drop it so readers stop blending
function M.settle(s, y)
	if s.from == nil then return false end
	local _, from = region.mix(s, y)
	if from ~= s.region then return false end
	s.from, s.switchYear = nil, nil
	return true
end

return M
