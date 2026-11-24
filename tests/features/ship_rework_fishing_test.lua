-- ship_rework part (4): the fishing grounds' piers take small ships only;
-- the offshore oil rig and every other construction stay as they came, and
-- with the feature off nothing changes.
local T = ...

local f = T.feature("ship_rework")
local fishing = require "hummer_age_of_mobility::/features/ship_rework/fishing.lua"

-- the file names the game hands loadConstruction (stdout.txt of the
-- 2026-11-22 ship probe: "::/industries/fishing_grounds/fishing_grounds.con.lua")
local FISH = "::/industries/fishing_grounds/fishing_grounds.con.lua"
local FISH_CON = "::/industries/fishing_grounds/fishing_grounds.con"
local OIL = "::/industries/oil_platform/oil_platform.con.lua"

-- base build 40444, base/content/industries/fishing_grounds.zip,
-- fishing_grounds/fishing_grounds.con.lua: its terminalConfig as written,
-- in the updateScript the way the file builds it (other params left out)
local function fishingCon()
	local terminalConfig = {
		terminals = {
			{ name = "output", mode = { "SHIP" ,"SMALL_SHIP" }, terminal = { "PERSON", "CARGO" } },
			{ name = "input", mode = { "SHIP" ,"SMALL_SHIP" }, terminal = { "PERSON", "CARGO" } },
		},
	}
	return {
		isIndustry = true,
		placementTag = "fishing_grounds",
		updateScript = {
			fileName = "fishing_grounds.script@updateFn",
			params = { snappingWater = true, terminalConfig = terminalConfig, miscConfig = {} },
		},
	}
end

-- base/content/industries/oil_platform.zip, oil_platform/oil_platform.con.lua
local function oilCon()
	local terminalConfig = {
		terminals = {
			{ name = "input", mode = { "SHIP" ,"SMALL_SHIP" }, terminal = { "PERSON", "CARGO" },},
			{ name = "output", mode = { "SHIP" ,"SMALL_SHIP" }, terminal = { "PERSON", "CARGO"}, },
		},
		terminals2 = {
			{ name = "helipad", mode = { "HELICOPTER" }, terminal = { "PERSON", "CARGO" }},
		},
	}
	return {
		isIndustry = true,
		updateScript = { fileName = "oil_platform.script@updateFn", params = { snappingWater = true, terminalConfig = terminalConfig } },
	}
end

local function terms(data, key)
	return data.updateScript.params.terminalConfig[key or "terminals"]
end

local function has(mode, m)
	if mode == m then return true end
	if type(mode) ~= "table" then return false end
	for _, v in ipairs(mode) do if v == m then return true end end
	return false
end

local function same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	for k, v in pairs(a) do if not same(v, b[k]) then return false end end
	for k in pairs(b) do if a[k] == nil then return false end end
	return true
end

local function logCtx()
	local lines = {}
	return { log = { info = function(l) lines[#lines + 1] = l end, warn = function(l) lines[#lines + 1] = "W " .. l end } }, lines
end

local function install(raw)
	local w = T.mock.world()
	w.modParams = raw or {}
	T.dispatch.installModifiers({ f }, T.options({ f }, raw or {}), addModifier)
	return w
end

T.test("fishing: the fishing grounds' piers lose SHIP and keep SMALL_SHIP (.con.lua and .con)", function()
	for _, name in ipairs({ FISH, FISH_CON, "hummer_x::/industries/fishing_grounds/fishing_grounds.con.lua",
		"industries/fishing_grounds/fishing_grounds.con" }) do
		local d = fishingCon()
		local ctx, lines = logCtx()
		T.eq(fishing.loadConstruction(name, d, ctx), d, name)
		for i, term in ipairs(terms(d)) do
			T.eq(has(term.mode, "SHIP"), false, name .. " terminal " .. i .. " SHIP")
			T.eq(has(term.mode, "SMALL_SHIP"), true, name .. " terminal " .. i .. " SMALL_SHIP")
			T.eq(#term.mode, 1, name .. " terminal " .. i)
			T.eq(type(term.mode), "table")
			T.eq(same(term.terminal, { "PERSON", "CARGO" }), true, "the terminal's cargo kinds stay")
		end
		T.eq(terms(d)[1].name, "output"); T.eq(terms(d)[2].name, "input")
		T.eq(d.updateScript.fileName, "fishing_grounds.script@updateFn")
		T.eq(d.updateScript.params.snappingWater, true)
		T.eq(#lines, 1, name .. " one log line")
		T.truthy(lines[1]:find("2 pier", 1, true), lines[1])
	end
end)

T.test("fishing: one log line per file and ctx; a second pass changes nothing more", function()
	local ctx, lines = logCtx()
	local d = fishingCon()
	fishing.loadConstruction(FISH, d, ctx)
	fishing.loadConstruction(FISH, fishingCon(), ctx)
	T.eq(#lines, 1)
	-- already small only: nothing to change, no line
	local ctx2, lines2 = logCtx()
	fishing.loadConstruction(FISH, d, ctx2)
	T.eq(#lines2, 0)
	T.eq(same(terms(d)[1].mode, { "SMALL_SHIP" }), true)
	-- no ctx or no log: still patched
	local d2 = fishingCon()
	fishing.loadConstruction(FISH, d2, nil)
	T.eq(same(terms(d2)[2].mode, { "SMALL_SHIP" }), true)
end)

T.test("fishing: the offshore oil rig and other constructions stay as they came", function()
	local ctx, lines = logCtx()
	local oil, ref = oilCon(), oilCon()
	T.eq(fishing.loadConstruction(OIL, oil, ctx), oil)
	T.eq(same(oil, ref), true, "oil rig unchanged")
	-- names close to the fishing grounds' but not its file
	for _, name in ipairs({ "::/industries/fishing_grounds/fishing_grounds_v2.con.lua",
		"::/industries/fishing_grounds/fishing_grounds.con.lua.bak", "::/industries/fishing_grounds/fishing_grounds.cons",
		"::/other_industries/fishing_grounds/fishing_grounds.con", "::/industries/fishing_grounds/fishing_grounds.script.lua",
		"::/industries/oil_platform/oil_platform.con" }) do
		local d = fishingCon()
		T.eq(fishing.loadConstruction(name, d, ctx), d, name)
		T.eq(same(d, fishingCon()), true, name .. " unchanged")
	end
	T.eq(#lines, 0)
	-- not a string, odd data: as it came, no error; the fishing grounds'
	-- file without ship terminals warns once
	local ctxOdd, oddLines = logCtx()
	local d = fishingCon()
	T.eq(fishing.loadConstruction(nil, d, ctxOdd), d)
	T.eq(fishing.loadConstruction(42, d, ctxOdd), d)
	T.eq(same(d, fishingCon()), true)
	T.eq(fishing.loadConstruction(FISH, nil, ctxOdd), nil)
	local empty = {}
	T.eq(fishing.loadConstruction(FISH, empty, ctxOdd), empty)
	T.eq(next(empty), nil)
	local u = T.mock.userdata({})
	T.eq(fishing.loadConstruction(FISH, u, ctxOdd), u)
	local noTerms = { updateScript = { params = { terminalConfig = { terminals = "x" } } } }
	T.eq(fishing.loadConstruction(FISH, noTerms, ctxOdd), noTerms)
	local odd = { updateScript = { params = { terminalConfig = { terminals = { "x", { mode = 5 }, {} } } } } }
	fishing.loadConstruction(FISH, odd, ctxOdd)
	T.eq(odd.updateScript.params.terminalConfig.terminals[2].mode, 5)
	T.eq(odd.updateScript.params.terminalConfig.terminals[3].mode, nil)
	T.eq(#oddLines, 1, "one warning for the file")
	T.truthy(oddLines[1]:find("^W .*left as it is"), oddLines[1])
	-- a cycle in the terminal list
	local cyc = fishingCon()
	cyc.updateScript.params.terminalConfig.terminals[3] = cyc.updateScript.params.terminalConfig
	fishing.loadConstruction(FISH, cyc, ctx)
	T.eq(same(terms(cyc)[1].mode, { "SMALL_SHIP" }), true)
	T.eq(#lines, 1, "the cycle's two piers logged")
end)

T.test("fishing: a mode as a string, without big ships, with other modes, shared tables", function()
	T.eq(fishing.smallOnly("SHIP"), "SMALL_SHIP")
	T.eq(fishing.smallOnly("SMALL_SHIP"), nil)
	T.eq(fishing.smallOnly("TRUCK"), nil)
	T.eq(fishing.smallOnly(nil), nil)
	T.eq(fishing.smallOnly({}), nil)
	T.eq(fishing.smallOnly({ "SMALL_SHIP" }), nil)
	T.eq(fishing.smallOnly({ "HELICOPTER" }), nil)
	T.eq(same(fishing.smallOnly({ "SHIP" }), { "SMALL_SHIP" }), true, "big only: small instead")
	T.eq(same(fishing.smallOnly({ "SHIP", "SHIP", "SMALL_SHIP" }), { "SMALL_SHIP" }), true)
	T.eq(same(fishing.smallOnly({ "HELICOPTER", "SHIP", "SMALL_SHIP" }), { "HELICOPTER", "SMALL_SHIP" }), true, "other modes stay")
	-- the file with string modes and a second list
	local d = fishingCon()
	terms(d)[1].mode = "SHIP"
	terms(d)[2].mode = "SMALL_SHIP"
	d.updateScript.params.terminalConfig.terminals2 = { { name = "helipad", mode = { "HELICOPTER" } }, { name = "x", mode = { "SHIP" } } }
	fishing.loadConstruction(FISH_CON, d, nil)
	T.eq(terms(d)[1].mode, "SMALL_SHIP")
	T.eq(terms(d)[2].mode, "SMALL_SHIP")
	T.eq(same(terms(d, "terminals2")[1].mode, { "HELICOPTER" }), true)
	T.eq(same(terms(d, "terminals2")[2].mode, { "SHIP" }) , false)
	T.eq(same(terms(d, "terminals2")[2].mode, { "SMALL_SHIP" }), true)
	-- one mode table shared with another construction: that one keeps it
	local shared = { "SHIP", "SMALL_SHIP" }
	local fish = fishingCon()
	terms(fish)[1].mode = shared
	fishing.loadConstruction(FISH, fish, nil)
	T.eq(same(shared, { "SHIP", "SMALL_SHIP" }), true)
	T.eq(same(terms(fish)[1].mode, { "SMALL_SHIP" }), true)
end)

T.test("fishing: after industry_upgrades' wrap.patchCon, the wrapped params reach the piers", function()
	local wrap = require "hummer_age_of_mobility::/features/industry_upgrades/wrap.lua"
	local d = fishingCon()
	local what = wrap.patchCon(FISH, d, {})
	T.eq(what, "wrapped")
	T.truthy(d.updateScript.fileName ~= "fishing_grounds.script@updateFn", "wrapped")
	fishing.loadConstruction(FISH, d, nil)
	local tc = d.updateScript.params.terminalConfig
	T.eq(same(tc.terminals[1].mode, { "SMALL_SHIP" }), true)
	T.eq(same(tc.terminals[2].mode, { "SMALL_SHIP" }), true)
end)

T.test("fishing: through the feature's modifier; off leaves the fishing grounds vanilla's", function()
	-- on (initial setting)
	local w = install()
	local d = fishingCon()
	T.eq(w.applyModifiers("loadConstruction", FISH, d), d)
	T.eq(same(terms(d)[1].mode, { "SMALL_SHIP" }), true)
	T.eq(same(terms(d)[2].mode, { "SMALL_SHIP" }), true)
	T.eq(w.logsWith("fishing_grounds.con.lua: 2 pier(s) for small ships only"), 1)
	local oil = oilCon()
	w.applyModifiers("loadConstruction", OIL, oil)
	T.eq(same(oil, oilCon()), true)
	-- after industry_upgrades' wrap: params copied shallowly, the same
	-- terminalConfig
	local wrapped = fishingCon()
	local tc = wrapped.updateScript.params.terminalConfig
	wrapped.updateScript = { fileName = "x.script@runFn", params = { terminalConfig = tc, marker = {} } }
	w.applyModifiers("loadConstruction", FISH, wrapped)
	T.eq(same(tc.terminals[1].mode, { "SMALL_SHIP" }), true)
	-- off
	local w2 = install({ ship_rework = 1 })
	local off = fishingCon()
	T.eq(w2.applyModifiers("loadConstruction", FISH, off), off)
	T.eq(same(off, fishingCon()), true, "off: unchanged")
	T.eq(w2.logsWith("pier"), 0)
end)
