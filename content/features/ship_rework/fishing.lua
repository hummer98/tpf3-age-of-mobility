-- Ship rework, part (4): the fishing grounds' piers take small ships only
-- (D-20261123-20, its specification section 3; measured on 2026-11-21: with
-- SHIP taken out of the terminals' mode, big ships are turned away with "No
-- path for big ships." and small ones load as before). Offshore oil rigs
-- (oil_platform.con) stay as they are. Pure Lua (no api).
--
-- Interface (ship_rework.lua's loadConstruction modifier, for every
-- construction while the feature is on):
--   M.loadConstruction(fileName, data, ctx) -> data
--     fileName  the construction's file name (the game hands base's as
--               "::/industries/fishing_grounds/fishing_grounds.con.lua";
--               a name ending in ".con" is taken too)
--     data      its data table; the terminals are in
--               data.updateScript.params.terminalConfig.terminals[i].mode
--     ctx       the feature's ctx (ctx.log: one line per patched file)
--   Returns data (patched in place, or untouched for any other file).
-- Runs after industry_upgrades' loadConstruction (index order), which wraps
-- the industries' updateScript; its params are a shallow copy, so
-- terminalConfig is still the same table.
--
-- How it reaches the piers (base build 40444, industries/industryutil.lua):
-- the updateFn (makeIndustryUpdateFn) gives each terminal's lanes and its
-- transportModes the terminal's mode from these params, so the change shows
-- wherever the updateFn builds a fishing ground after load. A ground built
-- before (in a save) keeps the piers it was built with (measured 2026-11-22,
-- r12 B5).
-- Still to check in game: that the fishing grounds a new map starts with
-- get the change too (measured so far: grounds placed after loading).
local M = {}

-- base file, or a mod's replacement under the same path. Checked to the end
-- so that a differently named construction (..._v2.con) is left alone.
M.CON_PATTERN = "industries/fishing_grounds/fishing_grounds%.con"

M.BIG, M.SMALL = "SHIP", "SMALL_SHIP"

-- the terminal lists industryutil builds piers from
M.LISTS = { "terminals", "terminals2" }

function M.isFishingGroundsCon(fileName)
	if type(fileName) ~= "string" then return false end
	local s, e = fileName:find(M.CON_PATTERN)
	if not s then return false end
	-- "industries" starts the path or follows a "/" or the "::" of a mod's
	-- prefix: no other_industries/...
	local before = s > 1 and fileName:sub(s - 1, s - 1) or ""
	if before ~= "" and before ~= "/" and before ~= ":" then return false end
	local rest = fileName:sub(e + 1)
	return rest == "" or rest == ".lua"
end

-- A terminal's mode without SHIP and with SMALL_SHIP, or nil when SHIP is
-- not in it (a mode without big ships is left as it is). The mode keeps its
-- form (a string stays a string) and its other entries; a new table, so a
-- mode table another construction shares is not changed with it.
function M.smallOnly(mode)
	if mode == M.BIG then return M.SMALL end
	if type(mode) ~= "table" then return nil end
	local out, big, small = {}, false, false
	for _, m in ipairs(mode) do
		if m == M.BIG then
			big = true
		else
			if m == M.SMALL then small = true end
			out[#out + 1] = m
		end
	end
	if not big then return nil end
	if not small then out[#out + 1] = M.SMALL end
	return out
end

local function takesSmall(mode)
	if mode == M.SMALL then return true end
	if type(mode) ~= "table" then return false end
	for _, m in ipairs(mode) do
		if m == M.SMALL then return true end
	end
	return false
end

local function terminalConfigOf(data)
	if type(data) ~= "table" then return nil end
	local ok, tc = pcall(function() return data.updateScript.params.terminalConfig end)
	if ok and type(tc) == "table" then return tc end
	return nil
end

-- per ctx (one per install and Lua state): files already logged; weak
local logged = setmetatable({}, { __mode = "k" })

local function logOnce(ctx, fileName, line, warn)
	if type(ctx) ~= "table" or type(ctx.log) ~= "table" then return end
	local s = logged[ctx]
	if not s then
		s = {}
		logged[ctx] = s
	end
	if s[fileName] then return end
	s[fileName] = true
	if warn then ctx.log.warn(line) else ctx.log.info(line) end
end

-- Changes the terminals in place. Returns how many terminals were changed
-- and how many take small ships after it (0 and 0: nothing found to change,
-- a replacement of the file built otherwise).
function M.patch(data)
	local tc = terminalConfigOf(data)
	if not tc then return 0, 0 end
	local n, small = 0, 0
	for _, key in ipairs(M.LISTS) do
		local list = tc[key]
		if type(list) == "table" then
			for _, term in ipairs(list) do
				if type(term) == "table" then
					local mode = M.smallOnly(term.mode)
					if mode ~= nil then
						term.mode = mode
						n = n + 1
					end
					if takesSmall(term.mode) then small = small + 1 end
				end
			end
		end
	end
	return n, small
end

function M.loadConstruction(fileName, data, ctx)
	if not M.isFishingGroundsCon(fileName) then return data end
	local n, small = M.patch(data)
	if n > 0 then
		logOnce(ctx, fileName, fileName .. ": " .. n .. " pier(s) for small ships only (SHIP taken out)")
	elseif small == 0 and type(data) == "table" then
		-- a replacement of the file without these terminals: say that the
		-- grounds were left as they are, so a missing change shows in the log
		logOnce(ctx, fileName, fileName .. ": no ship terminals in updateScript.params.terminalConfig, left as it is", true)
	end
	return data
end

return M
